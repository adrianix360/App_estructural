-- lua tests/volcar.lua caso  -> modelo y resultados en JSON (para compararlos con OpenSees)
package.path = "./?.lua;./tests/?.lua;./src/?.lua;" .. package.path
local A = require("core.motor")
local C = require("core.cargas")
local Po = require("core.poly")
local m = require("casos")[arg[1]]()
local function js(v)
  if type(v) == "number" then return string.format("%.15g", v) end
  if type(v) ~= "table" then return type(v) == "string" and '"' .. v .. '"' or tostring(v) end
  local t = {}
  if #v > 0 or next(v) == nil then for i = 1, #v do t[i] = js(v[i]) end return "[" .. table.concat(t, ",") .. "]" end
  for k, x in pairs(v) do t[#t + 1] = '"' .. tostring(k) .. '":' .. js(x) end
  return "{" .. table.concat(t, ",") .. "}"
end
local an, e = A.resolver(m)
if not an then error(e.msg) end
local o = { nudos = {}, barras = {}, res = {}, casos = {} }
for n = 1, #m.nudos do
  local q = m.nudos[n]
  o.nudos[n] = { x = q.x, y = q.y, ap = q.ap or { 0, 0, 0 }, ang = q.ang or 0, kr = q.kr or { 0, 0, 0 }, ka = q.ka or 0 }
end
for k, b in ipairs(an.barras) do
  local p = b.p
  local l = {}
  for q = 1, #b.lib do l[q] = { b.lib[q][1], b.lib[q][2] } end
  o.barras[k] = { i = b.i, j = b.j, bi = b.bi, bj = b.bj, EA = p.EA, EI = p.EI, GA = p.GA or 0, lib = l, al = p.al, h = p.h }
end
for q, r in ipairs(an.res) do o.res[q] = { i = r.i, j = r.j, kx = r.kx or 0, ky = r.ky or 0, kg = r.kg or 0, t = r.t } end
for c = 1, #m.casos do
  local est = A.estado(an, c)
  local w = { fn = {}, as = {}, u = {}, M = {}, carga = {}, T = {} }
  for n = 1, #m.nudos do w.fn[n] = an.fn[c][n] or { 0, 0, 0 }; w.as[n] = an.up[c][n] or { 0, 0, 0 }; w.u[n] = A.desp(an, est, n) end
  for k, b in ipairs(an.barras) do
    -- cargas como muchas puntuales por franjas: integracion independiente de la app
    local t = {}
    for _, p in ipairs(b.cg[c].pz) do
      if p.t == "w" then
        local ns = p.apr and 60 or 400
        for i = 1, ns do local h = (p.b - p.a) / ns; local z = h * (i - 0.5); t[#t + 1] = { p.a + z, Po.eval(p.qx, z) * h, Po.eval(p.qy, z) * h, 0 } end
      elseif p.t == "P" then t[#t + 1] = { p.a, p.px, p.py, 0 }
      elseif p.t == "M" then t[#t + 1] = { p.a, 0, 0, p.m }
      else w.T[#w.T + 1] = { k, p.T.ts, p.T.ti } end
    end
    w.carga[k] = t
    local r, v = A.barra(an, est, k), {}
    for i = 0, 10 do local x = b.bi + b.Lf * i / 10 + (i == 0 and 1e-7 or i == 10 and -1e-7 or 1e-7); v[i + 1] = { x, A.valor(r, "N", x), A.valor(r, "V", x), A.valor(r, "M", x) } end
    w.M[k] = v
  end
  o.casos[c] = w
end
io.write(js(o))
