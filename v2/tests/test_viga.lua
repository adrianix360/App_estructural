-- tests/test_viga.lua: base de los metodos de deflexion en vigas (src/metodos/viga.lua).
local S = require("core.solver")
local E = require("core.esfuerzos")
local P = require("core.poly")
local Vg = require("metodos.viga")
local abs, max = math.abs, math.max
local total, fallos = 0, 0
local function cierto(n, c, d) total = total + 1; if not c then fallos = fallos + 1; if fallos < 30 then print("  FALLA " .. n .. " " .. tostring(d)) end end end

math.randomseed(7)
local rnd = math.random
-- viga al azar: apoyos, resortes, rotulas, asentamientos, cargas de todo tipo, barras al reves
local function azar()
  local nb = rnd(1, 5)
  local ids = {}
  for i = 1, nb + 1 do ids[i] = i end
  for i = nb + 1, 2, -1 do local j = rnd(1, i); ids[i], ids[j] = ids[j], ids[i] end
  local m, x, xs = { nodos = {}, barras = {} }, rnd(-3, 3), {}
  local igual = rnd() < 0.5
  for k = 1, nb + 1 do
    local n = { x = x, y = 1.5 }
    local r = rnd()
    if r < 0.2 then n.apoyo = { ux = true, uy = true, rz = true, drz = rnd() < 0.3 and 0.002 or nil }
    elseif r < 0.65 then n.apoyo = { ux = k == 1, uy = true, dy = rnd() < 0.3 and -0.004 or nil }
    elseif r < 0.75 then n.apoyo = { ky = 4000, kr = rnd() < 0.5 and 3000 or nil } end
    if k == 1 then n.apoyo = n.apoyo or {}; n.apoyo.ux = true end
    if rnd() < 0.4 then n.carga = { fy = rnd(-20, 10), mz = rnd(-10, 10) } end
    m.nodos[ids[k]], xs[k] = n, x
    x = x + rnd(2, 6) + rnd(0, 1) / 2
  end
  for k = 1, nb do
    local L, a, b = xs[k + 1] - xs[k], ids[k], ids[k + 1]
    if rnd() < 0.4 then a, b = b, a end
    local c = {}
    if rnd() < 0.6 then c[#c + 1] = { t = "w", a = 0, b = L, w1 = -8, w2 = rnd() < 0.5 and -8 or -3, dir = rnd() < 0.7 and "GY" or "L" } end
    if rnd() < 0.3 then c[#c + 1] = { t = "w", a = L / 4, b = L / 2, w1 = 2, w2 = 9, dir = "GY" } end
    if rnd() < 0.4 then c[#c + 1] = { t = "P", a = L / 3, p = -12, dir = "GY" } end
    if rnd() < 0.2 then c[#c + 1] = { t = "M", a = L / 2, m = 7 } end
    if rnd() < 0.2 then c[#c + 1] = { t = "T", dg = 15, h = 0.3, du = 5 } end
    m.barras[k] = { ni = a, nj = b, E = 2e8, A = 0.01, I = igual and 1e-4 or rnd(1, 3) * 1e-4, cargas = c,
      rot_i = rnd() < 0.12 or nil, rot_j = rnd() < 0.12 or nil }
  end
  return m
end

local n_ok, sobran = 0, 0
for caso = 1, 1500 do
  local m = azar()
  local res = S.resolver(m)
  if res then
    n_ok = n_ok + 1
    cierto("aplica", Vg.aplica(m, res))
    local ok, V = pcall(Vg.preparar, m, res)
    cierto("preparar " .. caso, ok, V)
    local okk, K = pcall(function() return ok and Vg.constantes(V) end)
    cierto("constantes " .. caso, okk, K)
    if ok and okk then
      local ev, et = 1e-7, 1e-7
      for t, tr in ipairs(V.tramos) do
        for k = 0, 4 do local v, th = Vg.exacto(V, tr.x0 + (tr.x1 - tr.x0) * k / 4); ev, et = max(ev, abs(v)), max(et, abs(th)) end
      end
      for t, tr in ipairs(V.tramos) do
        for k = 1, 9 do
          local x = tr.x0 + (tr.x1 - tr.x0) * k / 10
          local v, th = Vg.exacto(V, x)
          cierto("v " .. caso, abs(Vg.v(V, K, t, x) - v) <= 1e-6 * ev, Vg.v(V, K, t, x) .. " " .. v)
          cierto("th " .. caso, abs(Vg.th(V, K, t, x) - th) <= 1e-6 * et, Vg.th(V, K, t, x) .. " " .. th)
        end
      end
      for _, c in ipairs(K.conds) do
        if not c.usada then
          sobran = sobran + 1
          local s, mag = -c.b, abs(c.b)
          for j = 1, 2 * K.n do s = s + c.fila[j] * K.x[j]; mag = max(mag, abs(c.fila[j] * K.x[j])) end
          cierto("condicion sobrante " .. caso, abs(s) <= 1e-6 * mag + 1e-7, s)
        end
      end
      for _, q in ipairs(Vg.extremos(V, K)) do cierto("extremo", abs(q.v) <= ev * 1.5) end
    end
  end
end
cierto("bastantes casos", n_ok > 400 and sobran > 200, n_ok .. " " .. sobran)
print(string.format("== test_viga: %d vigas, %d comprobaciones, %d fallos", n_ok, total, fallos))
os.exit(fallos == 0 and 0 or 1)
