-- ui/estado.lua - Modelo abierto, seleccion, deshacer, y calculos por partes (para no congelar la pantalla).
local M = require("core.modelo")
local A = require("core.motor")
local E = { m = M.nuevo(), sel = { n = {}, b = {} }, an = nil, atras = {}, adelante = {}, ver = 0 }

local function copia(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = copia(v) end
  return c
end
E.copia = copia
function E.pintar() if platform and platform.window then platform.window:invalidate() end end

function E.sin_sel() E.sel = { n = {}, b = {} } end
function E.lista(t)
  local r = {}
  for k in pairs(E.sel[t]) do r[#r + 1] = k end
  table.sort(r)
  return r
end
function E.cuantos()
  local a, b = #E.lista("n"), #E.lista("b")
  return a + b, a, b
end

-- El modelo cambio: los resultados dejan de valer
function E.cambio()
  E.an, E.tarea, E.ests = nil, nil, nil
  E.ver = E.ver + 1
  if E.al_cambiar then E.al_cambiar() end
  if document and document.markChanged then document.markChanged() end
  E.pintar()
end
function E.guardar_paso()                     -- llamar antes de modificar
  E.atras[#E.atras + 1] = copia(E.m)
  if #E.atras > 15 then table.remove(E.atras, 1) end
  E.adelante = {}
end
local function mover(de, a)
  if #de == 0 then return false end
  a[#a + 1] = E.m
  E.m = table.remove(de)
  E.sin_sel(); E.cambio()
  return true
end
function E.deshacer() return mover(E.atras, E.adelante) end
function E.rehacer() return mover(E.adelante, E.atras) end
function E.abrir(m) E.guardar_paso(); E.m = m; E.sin_sel(); E.cambio() end

-- ------------------------------------------------------------ calculo por partes
local function reloj() return timer and timer.getMilliSecCounter and timer.getMilliSecCounter() or 0 end
local t0 = 0
function E.paso(f)
  if f then E.avance = f end
  if coroutine.running() and reloj() - t0 > 80 then coroutine.yield() end
end
-- fn corre como corrutina; al terminar bien llama a despues(resultado)
function E.lanzar(txt, fn, despues)
  E.tarea = { co = coroutine.create(fn), txt = txt, despues = despues }
  E.avance, E.error = 0, nil
  if timer then timer.start(0.02) end
  E.pintar()
end
function E.seguir()
  local t = E.tarea
  if not t then return false end
  t0 = reloj()
  local ok, r, e = coroutine.resume(t.co)
  if E.tarea ~= t then return true end
  if not ok then
    E.tarea = nil
    E.error = { msg = "Error interno: " .. tostring(r) }
    if E.al_error then E.al_error(E.error) end
  elseif coroutine.status(t.co) == "dead" then
    E.tarea = nil
    if not r then
      E.error = e or { msg = "No se pudo calcular" }
      if E.al_error then E.al_error(E.error) end
    elseif t.despues then t.despues(r) end
  end
  E.pintar()
  return true
end
function E.cancelar() E.tarea = nil; E.pintar() end

function E.f_analisis()                       -- se llama dentro de la corrutina
  if not E.an then
    local an, e = A.resolver(E.m, E.paso)
    if not an then return nil, e end
    E.an, E.ests = an, {}
  end
  return E.an
end
-- estado del caso o combinacion c (1..casos, y despues las combinaciones)
function E.est(c)
  if not E.ests[c] then
    local n = #E.m.casos
    E.ests[c] = A.estado(E.an, c <= n and c or E.m.combos[c - n].f)
  end
  return E.ests[c]
end
function E.nombre(c)
  local m = E.m
  if c <= #m.casos then return m.casos[c].nom end
  local q = m.combos[c - #m.casos]
  return q and q.nom or "?"
end

function E.exportar() return { m = copia(E.m), v = 1 } end
function E.importar(t)
  if type(t) == "table" and type(t.m) == "table" and type(t.m.nudos) == "table" then
    E.m = copia(t.m)
    E.atras, E.adelante = {}, {}
    E.sin_sel()
    E.an, E.ests, E.tarea = nil, nil, nil
    E.ver = E.ver + 1
    return true
  end
end
return E
