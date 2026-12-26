-- ui/estado.lua - Modelo abierto, seleccion, deshacer, y analisis por partes (para no congelar la pantalla).
local M = require("core.modelo")
local A = require("core.analisis")
local MO = require("core.modal")
local S = require("core.sismo")
local N = require("core.norma")
local E = { m = M.nuevo("3D"), sel = { n = {}, b = {}, l = {} }, an = nil, mod = nil, sis = nil, atras = {}, adelante = {}, ver = 0 }

local function copia(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = copia(v) end
  return c
end
E.copia = copia

function E.pintar() if platform and platform.window then platform.window:invalidate() end end

function E.sin_sel() E.sel = { n = {}, b = {}, l = {} } end
function E.lista(t)
  local r = {}
  for k in pairs(E.sel[t]) do r[#r + 1] = k end
  table.sort(r)
  return r
end
function E.cuantos()
  local a, b, c = #E.lista("n"), #E.lista("b"), #E.lista("l")
  return a + b + c, a, b, c
end

-- El modelo cambio: los resultados dejan de valer
function E.cambio()
  E.an, E.mod, E.sis, E.th, E.lat, E.tarea = nil, nil, nil, nil, nil, nil
  E.ver = E.ver + 1
  if E.al_cambiar then E.al_cambiar() end
  if document and document.markChanged then document.markChanged() end
  E.pintar()
end
-- Llamar antes de modificar
function E.guardar_paso()
  E.atras[#E.atras + 1] = copia(E.m)
  if #E.atras > 12 then table.remove(E.atras, 1) end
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
function E.abrir(m)
  E.guardar_paso()
  E.m = m
  m.sis = m.sis or N.nueva()
  E.sin_sel(); E.cambio()
end
E.m.sis = N.nueva()

-- ------------------------------------------------------------ analisis por partes
local function reloj() return timer and timer.getMilliSecCounter and timer.getMilliSecCounter() or 0 end
local t0 = 0
local function paso(f)
  if f then E.avance = f end
  if coroutine.running() and reloj() - t0 > 80 then coroutine.yield() end
end
E.paso = paso

-- fn corre como corrutina; al terminar bien llama a despues()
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
    if r == nil or r == false then
      E.error = e or { msg = "No se pudo calcular" }
      if E.al_error then E.al_error(E.error) end
    elseif t.despues then t.despues(r) end
  end
  E.pintar()
  return true
end
function E.cancelar() E.tarea = nil; E.pintar() end

-- Cada nivel calcula lo que falte. Se llaman dentro de la corrutina.
function E.f_estatico()
  if not E.an then
    local an, e = A.resolver(E.m, paso)
    if not an then return nil, e end
    E.an = an
  end
  return E.an
end
function E.f_modal()
  local an, e = E.f_estatico()
  if not an then return nil, e end
  if not E.mod then
    if E.tarea then E.tarea.txt = "Modos de vibración" end
    local mod
    mod, e = MO.modos(an, E.m.sis.nm or 12, paso, { mz = E.m.sis.mz })
    if not mod then return nil, e end
    E.mod = mod
  end
  return E.mod
end
function E.sa()
  local c = E.m.sis
  if c.norma == "CSCR" then return N.espectro(c) end
  return function(T) return N.interpolar(c.tabla, T) end
end
function E.f_sismo()
  local mod, e = E.f_modal()
  if not mod then return nil, e end
  if not E.sis then
    if E.tarea then E.tarea.txt = "Superposición espectral" end
    local c = E.m.sis
    local r = S.espectral(E.an, mod, E.sa(), c)
    for d = 1, 2 do
      local o = r[d]
      local W = mod.tot[d] * A.G
      o.W, o.f = W, 1
      if W > 0 and (c.vmin or 0) > 0 and o.V < c.vmin * W then o.f = c.vmin * W / o.V end
      for _, p in ipairs(o.pisos) do p.V, p.u, p.der = p.V * o.f, p.u * o.f, p.der * o.f end
      paso()
    end
    E.sis = r
  end
  return E.sis
end

-- factor que lleva la deriva elastica a la inelastica
function E.fd()
  local c = E.m.sis
  if c.norma == "CSCR" then return N.datos(c, #E.m.pisos).fd end
  return c.fd or 1
end
function E.lim()
  local c = E.m.sis
  return c.norma == "CSCR" and N.datos(c, #E.m.pisos).lim or c.lim
end

function E.exportar() return { m = copia(E.m), v = 1 } end
function E.importar(t)
  if type(t) == "table" and type(t.m) == "table" and type(t.m.nudos) == "table" then
    E.m = copia(t.m)
    E.m.sis = E.m.sis or N.nueva()
    E.atras, E.adelante = {}, {}
    E.sin_sel()
    E.an, E.mod, E.sis, E.th, E.lat = nil, nil, nil, nil, nil
    E.ver = E.ver + 1
    return true
  end
end
return E
