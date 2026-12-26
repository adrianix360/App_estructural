-- tests/casos.lua - Modelos que se comparan con OpenSees.
local M = require("core.modelo")
local T = {}
function T.portico() local m = M.portico({ nv = 2, np = 3, l = 6, h1 = 3.5, h = 3, w = 20, f = 15, ap = 1 }); m.casos[1].pp = 1; return m end
function T.portico_cortante() local m = T.portico(); m.op.cort = true; return m end
function T.viga() return M.viga({ nv = 3, l = 5, w = 12, ap = 1 }) end
function T.armadura() return M.armadura({ tipo = "pratt", n = 6, l = 2, h = 2, p = 10 }) end
function T.nave() return M.nave({ l = 15, h = 5, f = 2, w = 6, v = 4, ap = 2 }) end
function T.mixto() return M.mixto({ l = 8, h = 3, w = 10 }) end
function T.ejercicio() return M.ejercicio() end
function T.semirrigido()                      -- resortes en extremos, entre nudos y a tierra; funciones de carga
  local m = M.portico({ nv = 1, np = 1, l = 6, h1 = 4, h = 3, w = 0, f = 20, ap = 1 })
  m.barras[3].li, m.barras[3].lj = { nil, nil, 9000 }, { nil, 5e4, 0 }
  m.barras[1].bj = 0.25
  m.res = { { i = 1, j = 4, kx = 3000, ky = 0, kg = 0 } }
  m.nudos[3].ap, m.nudos[3].kr = { 0, 1, 0 }, { 4000, 0, 7000 }
  m.cb = { { c = 1, b = 3, t = "f", dir = "G", fn = "sen", q0 = 18, n = 1 }, { c = 1, b = 1, t = "f", dir = "X", fn = "lib", ex = "3+2x^2-exp(x/4)", a = 1, z = 3.5 } }
  return m
end
return T
