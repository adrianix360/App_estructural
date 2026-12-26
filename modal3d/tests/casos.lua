-- tests/casos.lua - Modelos de prueba, compartidos con tools/ref_opensees.py (via volcar.lua)
local M = require("core.modelo")
local C = {}
function C.edificio() return M.edificio({ nx = 2, ny = 2, np = 3, lx = 6, ly = 5, h = 3, h1 = 3.5, cm = 3, cv = 2 }) end
function C.edificio_l()              -- asimetrico: sin una esquina, con brazos rigidos y rotulas
  local m = C.edificio(); m.sin_cortante = true
  local s = {}
  for n = 1, #m.nudos do local o = m.nudos[n]; if o[1] > 11 and o[2] > 9 and o[3] > 3.6 then s[n] = true end end
  M.borrar(m, nil, nil, s, true)
  for k = 1, #m.barras do
    local b = m.barras[k]
    if b.s == 1 then b.bi, b.bj = 0.2, 0.2 end
  end
  m.barras[#m.barras].ri = true
  m.cb[1] = { c = 1, b = 40, t = "w", dir = "G", a = 1, z = 4, w1 = 5, w2 = 12 }
  m.cb[2] = { c = 2, b = 41, t = "P", dir = "G", a = 2, w1 = 30 }
  m.cb[3] = { c = 2, b = 30, t = "M", dir = "3", a = 1.5, w1 = 12 }
  return m
end
function C.muros() return M.edificio({ nx = 2, ny = 1, np = 3, lx = 5, ly = 5, h = 3, cm = 3, cv = 2, muros = 1 }) end
function C.portico() return M.portico({ nx = 2, np = 2, lx = 6, h = 3, w = 20 }) end
function C.armadura() return M.armadura({ n = 6, l = 2, h = 2, p = 10 }) end
function C.parrilla() return M.parrilla({ nx = 3, ny = 3, lx = 2, ly = 2.5, p = 20 }) end
function C.muro() return M.muro({ l = 4, h = 3, t = 0.25, nx = 4, nz = 4, k = 6 }) end
function C.nave() return M.nave({ l = 12, h = 5, f = 1.5, n = 6, s = 5, nm = 3, w = 1 }) end
function C.torre() return M.torre({ a = 3, b = 1.2, h = 2.5, n = 5, w = 2 }) end
return C
