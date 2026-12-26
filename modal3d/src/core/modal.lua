-- core/modal.lua - Modos de vibracion con masa diagonal (concentrada en nudos y diafragmas).
--   MO.modos(an, n, paso) -> mod | nil, err
--     mod = { w2, T, f, phi[k] (vector de ecuaciones, phi^t M phi = 1), G[k] = {gx, gy, gz}, pm[k] = {%x, %y, %rz},
--             M (diagonal), tot = {mx, my, mz}, metodo, sturm = true | false }
-- Hasta 45 masas activas: condensacion exacta por flexibilidad. Mas: iteracion en subespacios.
local P = require("core.perfil")
local MZ = require("core.matriz")
local A = require("core.analisis")
local MO = {}
local sqrt, abs, pi = math.sqrt, math.abs, math.pi

-- Masa por ecuacion. mz = true: tambien vertical
function MO.masa(an, mz)
  local M = {}
  for i = 1, an.n do M[i] = 0 end
  local vert = mz or an.m.tipo == "XY"
  for n, e in pairs(an.mn) do
    local g = an.gdl[n]
    if g then
      for d = 1, vert and 3 or 2 do if type(g[d]) == "number" and g[d] > 0 then M[g[d]] = M[g[d]] + e end end
    end
  end
  for k = 1, #an.dia do
    local d, g = an.dia[k], an.gd[k]
    M[g[1]], M[g[2]], M[g[3]] = d.M, d.M, d.I
    if vert and d.M > 0 then
      local s = 1 / #d.nudos                     -- vertical: a partes iguales en los nudos del piso
      for q = 1, #d.nudos do local e = an.gdl[d.nudos[q]][3]; if e ~= 0 then M[e] = M[e] + d.M * s end end
    end
  end
  return M
end

-- Vector de influencia: movimiento rigido unitario del suelo en d (1, 2, 3)
function MO.influencia(an, d)
  local r = {}
  for i = 1, an.n do r[i] = 0 end
  for n = 1, #an.m.nudos do
    local g = an.gdl[n]
    if g and type(g[d]) == "number" and g[d] > 0 then r[g[d]] = 1 end
  end
  if d < 3 then for k = 1, #an.gd do r[an.gd[k][d]] = 1 end end
  return r
end

local function sturm(an, s2, paso)
  local K = A.ensamble(an, an.op_modal, paso)
  for i = 1, an.n do if an.M[i] ~= 0 then P.sumar(K, i, i, -s2 * an.M[i]) end end
  return P.factorizar(K, paso)
end

local function subespacio(an, act, n, paso)
  local M, ne = an.M, an.n
  local p = math.min(2 * n, n + 8, #act)
  local X = {}
  -- arranque: masa repartida y luego vectores unitarios separados, con un poco de mezcla determinista
  local sem = 12345
  local function azar() sem = (sem * 16807) % 2147483647; return sem / 2147483647 - 0.5 end
  for k = 1, p do
    local v = {}
    for i = 1, ne do v[i] = 0 end
    for q = 1, #act do
      local i = act[q]
      if k <= 2 then v[i] = M[i] * (((q + k) % 2 == 0) and 1 or 0.2) else v[i] = M[i] * azar() end
    end
    X[k] = v
  end
  local w, antes
  for it = 1, 40 do
    local Kr, Mr, Y = MZ.nueva(p), MZ.nueva(p), {}
    for k = 1, p do
      local y = {}
      for i = 1, ne do y[i] = X[k][i] end
      Y[k] = P.resolver(an.K, y)
      if paso then paso(k / p) end
    end
    for a = 1, p do
      for b = a, p do
        local s, t, xa, ya, yb = 0, 0, X[a], Y[a], Y[b]
        for q = 1, #act do local i = act[q]; s = s + xa[i] * yb[i]; t = t + ya[i] * M[i] * yb[i] end
        Kr[a][b], Kr[b][a], Mr[a][b], Mr[b][a] = s, s, t, t
      end
    end
    -- Kr z = w2 Mr z  ->  con Mr = V d V^t
    local d, V = MZ.jacobi(Mr)
    local S = {}
    for i = 1, p do S[i] = {}; for k = 1, p do S[i][k] = V[i][k] / sqrt(math.max(d[k], 1e-14 * d[p])) end end
    local C = MZ.por(MZ.tras(S), MZ.por(Kr, S))
    for a = 1, p do for b = a + 1, p do local z = (C[a][b] + C[b][a]) / 2; C[a][b], C[b][a] = z, z end end
    local Z
    w, Z = MZ.jacobi(C, paso)
    local Q = MZ.por(S, Z)
    local fin, err = it > 1, 0
    if antes then for k = 1, n do err = math.max(err, abs(w[k] - antes[k]) / abs(w[k])) end end
    fin = fin and err < 1e-8
    local N = {}
    for k = 1, p do
      local v = {}
      if fin then
        for i = 1, ne do local s = 0; for a = 1, p do s = s + Y[a][i] * Q[a][k] end; v[i] = s end
      else
        for i = 1, ne do v[i] = 0 end
        for q = 1, #act do
          local i, s = act[q], 0
          for a = 1, p do s = s + Y[a][i] * Q[a][k] end
          v[i] = s * M[i]
        end
      end
      N[k] = v
    end
    X, antes = N, w
    an.iter = it
    if fin then return w, X end
    if paso then paso(0) end
  end
  return nil
end

function MO.modos(an, n, paso, op)
  op = op or {}
  local M = MO.masa(an, op.mz)
  an.M = M
  if an.pd_N then an.op_modal = { N = an.pd_N, cuerda = an.m.pd.cuerda } end
  local act = {}
  for i = 1, an.n do if M[i] > 1e-9 and not an.K.nulo[i] then act[#act + 1] = i end end
  if #act == 0 then return nil, { msg = "No hay masa: revise la fuente de masa y los pesos" } end
  n = math.min(n, #act)
  local w, F, metodo
  if #act <= 45 and not op.forzar_sub then
    metodo = "condensación exacta"
    local Y, C = {}, MZ.nueva(#act)
    for q = 1, #act do
      local y = {}
      for i = 1, an.n do y[i] = 0 end
      y[act[q]] = 1
      Y[q] = P.resolver(an.K, y)
      if paso then paso(q / #act) end
    end
    for a = 1, #act do
      for b = a, #act do
        local s = (Y[a][act[b]] + Y[b][act[a]]) / 2 * sqrt(M[act[a]] * M[act[b]])
        C[a][b], C[b][a] = s, s
      end
    end
    local l, V = MZ.jacobi(C, paso)
    w, F = {}, {}
    for k = 1, n do
      local c = #act + 1 - k
      if l[c] <= 1e-14 * l[#act] then n = k - 1; break end
      w[k] = 1 / l[c]
      local v = {}
      for i = 1, an.n do
        local s = 0
        for a = 1, #act do s = s + Y[a][i] * sqrt(M[act[a]]) * V[a][c] end
        v[i] = s * w[k]
      end
      F[k] = v
    end
  else
    metodo = "iteración en subespacios"
    w, F = subespacio(an, act, n, paso)
    if not w then return nil, { msg = "Los modos no convergieron. Pida menos modos." } end
  end
  local mod = { w2 = {}, w = {}, T = {}, f = {}, phi = {}, G = {}, pm = {}, M = M, metodo = metodo, act = act }
  local r = { MO.influencia(an, 1), MO.influencia(an, 2), MO.influencia(an, 3) }
  local tot = { 0, 0, 0 }
  for d = 1, 3 do for q = 1, #act do local i = act[q]; tot[d] = tot[d] + M[i] * r[d][i] ^ 2 end end
  mod.tot, mod.r = tot, r
  for k = 1, n do
    local v, s, mx = F[k], 0, 0
    for q = 1, #act do local i = act[q]; s = s + M[i] * v[i] * v[i]; if abs(v[i]) > abs(mx) then mx = v[i] end end
    s = 1 / sqrt(s)
    if mx < 0 then s = -s end
    for i = 1, an.n do v[i] = v[i] * s end
    local g, pm = {}, {}
    for d = 1, 3 do
      local t = 0
      for q = 1, #act do local i = act[q]; t = t + M[i] * v[i] * r[d][i] end
      g[d] = t
      pm[d] = tot[d] > 0 and t * t / tot[d] or 0
    end
    mod.w2[k], mod.w[k] = w[k], sqrt(w[k])
    mod.T[k], mod.f[k] = 2 * pi / sqrt(w[k]), sqrt(w[k]) / (2 * pi)
    mod.phi[k], mod.G[k], mod.pm[k] = v, g, pm
  end
  mod.n = n
  if metodo ~= "condensación exacta" and op.sturm ~= false then
    -- debe haber exactamente n modos por debajo de un poco mas que w_n^2
    local s2 = w[n] * 1.0001
    local c = sturm(an, s2, paso)
    local e = n                       -- un par de modos iguales puede quedar cortado en n
    while w[e + 1] and w[e + 1] <= s2 do e = e + 1 end
    mod.sturm = c == e
    if not mod.sturm then mod.aviso = "Control de Sturm: puede faltar un modo" end
  end
  return mod
end

-- Desplazamientos del modo k como estado (para dibujar o sacar esfuerzos)
function MO.estado(mod, k, esc)
  local u, v = {}, mod.phi[k]
  for i = 1, #v do u[i] = v[i] * (esc or 1) end
  return { u = u, f = {} }
end

return MO
