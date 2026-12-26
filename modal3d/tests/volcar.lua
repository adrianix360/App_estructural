-- lua tests/volcar.lua caso  -> modelo y resultados en JSON (para compararlos con OpenSees)
package.path = "./?.lua;./tests/?.lua;./src/?.lua;" .. package.path
local A, MO = require("core.analisis"), require("core.modal")
local m = require("casos")[arg[1]]()
local function js(v)
  if type(v) == "number" then return string.format("%.15g", v) end
  if type(v) == "boolean" then return tostring(v) end
  if type(v) == "string" then return '"' .. v .. '"' end
  local t, arr = {}, #v > 0 or next(v) == nil
  if arr then for i = 1, #v do t[i] = js(v[i]) end return "[" .. table.concat(t, ",") .. "]" end
  for k, x in pairs(v) do t[#t + 1] = '"' .. tostring(k) .. '":' .. js(x) end
  return "{" .. table.concat(t, ",") .. "}"
end
local t0 = os.clock()
local an, e = A.resolver(m)
if not an then error(e.msg) end
local t1 = os.clock()
local mod, e2 = MO.modos(an, 6)
local t2 = os.clock()
local o = { tipo = m.tipo, nudos = {}, barras = {}, laminas = {}, dia = {}, mn = {}, F = {}, U = {}, fe = {}, T = mod and mod.T or {} }
for n = 1, #m.nudos do
  local q = m.nudos[n]
  o.nudos[n] = { x = q[1], y = q[2], z = q[3], ap = q.ap or { 0, 0, 0, 0, 0, 0 }, m = an.mn[n] or 0, usado = an.usado[n] or false, dia = an.dn[n] or 0 }
end
for i, b in ipairs(an.barras) do
  local p = b.p
  o.barras[i] = { i = b.i, j = b.j, bi = b.bi, bj = b.bj, cer = b.cer or false, ri = m.barras[i].ri or false, rj = m.barras[i].rj or false,
    A = p.A, E = p.E, G = p.G, J = p.J, I2 = p.I2, I3 = p.I3, As2 = p.As2, As3 = p.As3, R = b.R, c = {} }
  for c = 1, #m.casos do o.barras[i].c[c] = b.cg[c] and b.cg[c].lis or {} end
end
for i, l in ipairs(an.laminas) do if not l.mem then o.laminas[#o.laminas + 1] = { n = l.n, E = l.pr.E, nu = l.pr.nu, t = l.pr.t } end end
for i, d in ipairs(an.dia) do o.dia[i] = { x = d.x, y = d.y, z = d.z, M = d.M, I = d.I, nudos = d.nudos } end
for c = 1, #m.casos do
  local f = {}
  for n = 1, #m.nudos do
    f[n] = an.fn[c][n] or { 0, 0, 0, 0, 0, 0 }
  end
  -- fuerzas de brazos rigidos ya en el nudo
  local B = require("core.barra")
  for _, b in ipairs(an.barras) do
    local g = b.cg[c]
    if g and g.rig then
      local v = B.vec_global(g.rig, b.R)
      for q = 0, 1 do
        local n = q == 0 and b.i or b.j
        local w = {}
        for d = 1, 6 do w[d] = f[n][d] + v[6 * q + d] end
        f[n] = w
      end
    end
  end
  o.F[c] = f
  local est = A.estado(an, c)
  o.U[c], o.fe[c] = {}, {}
  for n = 1, #m.nudos do o.U[c][n] = A.desp(an, est, n) end
  for i = 1, #an.barras do o.fe[c][i] = A.barra(an, est, i).fe end
end
o.t = { t1 - t0, t2 - t1 }
o.n, o.costo, o.metodo, o.sturm = an.n, an.costo, mod and mod.metodo or (e2 and e2.msg), mod and mod.sturm
io.write(js(o))
