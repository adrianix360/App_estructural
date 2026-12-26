-- ui/estado.lua - Sistema abierto (E.m), solución (E.r, con el modelo resuelto E.mr), selección, deshacer y cálculos por partes.
local M = require("core.modelo")
local A = require("core.diseno")
local E = { m = M.nuevo(), sel = { n = {}, t = {} }, r = nil, atras = {}, adelante = {}, ver = 0 }

local function copia(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = copia(v) end
  return c
end
E.copia = copia
function E.pintar() if platform and platform.window then platform.window:invalidate() end end

function E.sin_sel() E.sel = { n = {}, t = {} } end
function E.lista(t)
  local r = {}
  for k in pairs(E.sel[t]) do r[#r + 1] = k end
  table.sort(r)
  return r
end
function E.cuantos()
  local a, b = #E.lista("n"), #E.lista("t")
  return a + b, a, b
end

-- El modelo cambio: los resultados dejan de valer
function E.cambio()
  E.r, E.mr, E.tarea = nil, nil, nil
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
  if not E.r then
    local r, mr = A.resolver(E.m, E.paso)
    if not r then return nil, mr end
    E.r, E.mr = r, mr
  end
  return E.r
end
function E.exportar() return { m = copia(E.m), v = 1 } end
function E.importar(t)
  if type(t) == "table" and type(t.m) == "table" and type(t.m.nudos) == "table" and type(t.m.tramos) == "table" and type(t.m.op) == "table" then
    E.m = M.completar(copia(t.m))
    E.atras, E.adelante = {}, {}
    E.sin_sel()
    E.r, E.mr, E.tarea = nil, nil, nil
    E.ver = E.ver + 1
    return true
  end
end
return E
