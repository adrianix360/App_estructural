-- core/vibra.lua - Un grado de libertad, edificio de corte, acelerogramas y tiempo-historia modal.
--   V.paso(w, xi, dt) -> coeficientes exactos (carga lineal por tramos, Nigam-Jennings)
--   V.integrar(w, xi, dt, a, u0, v0) -> u, v     para u'' + 2 xi w u' + w^2 u = a(t)
--   V.un_gdl{ m, k, xi, u0, v0, carga, P0, wf, td, dt, tf, ag } -> { t, u, v, a, p, w, wd, T, ... }
--   V.corte(ms, ks) -> { M, K, T, w, phi, G, Me }    V.calidad(ag, dt) -> { pga, tpga, arias, d595, pgv }
--   V.historia(an, mod, ag, dt, xi, d) -> h ; V.piso(h, i, que) -> serie ; V.maximos(h)
local A = require("core.analisis")
local MZ = require("core.matriz")
local V = {}
local sqrt, exp, sin, cos, abs, pi, floor = math.sqrt, math.exp, math.sin, math.cos, math.abs, math.pi, math.floor

function V.paso(w, xi, dt)
  local wd = w * sqrt(1 - xi * xi)
  local E, s, c = exp(-xi * w * dt), sin(wd * dt), cos(wd * dt)
  local w2 = w * w
  local g = { E, s, c, wd }
  -- respuesta exacta por superposicion: homogenea + particular de a0 + b t
  return { w = w, xi = xi, dt = dt, wd = wd, E = E, s = s, c = c, w2 = w2, g = g }
end

local function avanzar(p, u, v, a0, a1)
  local b = (a1 - a0) / p.dt
  -- particular: up = (a0 + b t)/w2 - 2 xi b / w^3
  local k0 = a0 / p.w2 - 2 * p.xi * b / (p.w2 * p.w)
  local k1 = b / p.w2
  local A1 = u - k0
  local B1 = (v - k1 + p.xi * p.w * A1) / p.wd
  local un = p.E * (A1 * p.c + B1 * p.s) + k0 + k1 * p.dt
  local vn = p.E * ((B1 * p.wd - p.xi * p.w * A1) * p.c - (A1 * p.wd + p.xi * p.w * B1) * p.s) + k1
  return un, vn
end

function V.integrar(w, xi, dt, a, u0, v0)
  local p = V.paso(w, xi, dt)
  local U, W = { u0 or 0 }, { v0 or 0 }
  for i = 2, #a do U[i], W[i] = avanzar(p, U[i - 1], W[i - 1], a[i - 1], a[i]) end
  return U, W
end

-- carga: 1 libre, 2 armonica, 3 escalon, 4 pulso rectangular, 5 pulso triangular, 6 medio seno, 7 acelerograma
V.cargas = { "Vibración libre", "Armónica P0·sen(wt)", "Escalón", "Pulso rectangular", "Pulso triangular", "Medio seno", "Acelerograma" }
function V.fuerza(c, t)
  local q = c.carga
  if q == 2 then return c.P0 * sin(c.wf * t) end
  if q == 3 then return c.P0 end
  if q == 4 then return t <= c.td + 1e-9 and c.P0 or 0 end
  if q == 5 then return t < c.td and c.P0 * (1 - t / c.td) or 0 end
  if q == 6 then return t < c.td and c.P0 * sin(pi * t / c.td) or 0 end
  return 0
end

function V.un_gdl(c)
  if not (c.m > 0 and c.k > 0) then return nil, "La masa y la rigidez deben ser positivas" end
  if c.xi < 0 or c.xi >= 1 then return nil, "El amortiguamiento debe estar entre 0 y 1" end
  local w = sqrt(c.k / c.m)
  local r = { w = w, T = 2 * pi / w, wd = w * sqrt(1 - c.xi ^ 2), xi = c.xi, p = {}, a = {}, dt = c.dt }
  r.Td = 2 * pi / r.wd
  local n, f = 0, {}
  if c.carga == 7 then
    r.dt = c.ag.dt
    n = #c.ag.a
    for i = 1, n do f[i] = -c.ag.a[i] * A.G; r.p[i] = f[i] * c.m end
  else
    n = floor(c.tf / c.dt + 0.5) + 1
    if n > 4001 then return nil, "Demasiados pasos: aumente Δt o reduzca la duración" end
    for i = 1, n do r.p[i] = V.fuerza(c, (i - 1) * c.dt); f[i] = r.p[i] / c.m end
  end
  r.u, r.v = V.integrar(w, c.xi, r.dt, f, c.u0, c.v0)
  for i = 1, n do r.a[i] = f[i] - 2 * c.xi * w * r.v[i] - w * w * r.u[i] end
  if c.carga == 2 then
    local b = c.wf / w
    r.beta = b
    r.Rd = 1 / sqrt((1 - b * b) ^ 2 + (2 * c.xi * b) ^ 2)
  end
  r.ust = c.P0 and c.P0 / c.k
  return r
end

function V.maximo(t)
  local k = 1
  for i = 1, #t do if abs(t[i]) > abs(t[k]) then k = i end end
  return t[k], k
end

-- Edificio de corte: ms y ks de abajo hacia arriba
function V.corte(ms, ks)
  local n = #ms
  local K, M = MZ.nueva(n), MZ.nueva(n)
  for i = 1, n do
    M[i][i] = ms[i]
    K[i][i] = ks[i] + (ks[i + 1] or 0)
    if i < n then K[i][i + 1], K[i + 1][i] = -ks[i + 1], -ks[i + 1] end
  end
  local C = {}
  for i = 1, n do C[i] = {}; for j = 1, n do C[i][j] = K[i][j] / sqrt(ms[i] * ms[j]) end end
  local l, X = MZ.jacobi(C)
  local r = { n = n, M = M, K = K, w = {}, T = {}, phi = {}, G = {}, Me = {}, mt = 0 }
  for i = 1, n do r.mt = r.mt + ms[i] end
  for k = 1, n do
    r.w[k] = sqrt(math.max(l[k], 0)); r.T[k] = 2 * pi / r.w[k]
    local f, a, b = {}, 0, 0
    for i = 1, n do f[i] = X[i][k] / sqrt(ms[i]) end
    local s = f[n]                              -- normalizado: ultimo piso = 1
    if abs(s) < 1e-9 then s = V.maximo(f) end
    for i = 1, n do f[i] = f[i] / s; a = a + ms[i] * f[i]; b = b + ms[i] * f[i] ^ 2 end
    r.phi[k], r.G[k], r.Me[k] = f, a / b, a * a / b
  end
  return r
end

-- ------------------------------------------------------- acelerogramas (en g)
-- Registro artificial: suma de senos con envolvente (no es un sismo real)
function V.sintetico(pga, dur, dt)
  local a, n, mx = {}, floor(dur / dt + 0.5) + 1, 0
  local fs = { 0.7, 1.1, 1.6, 2.2, 2.9, 3.7, 4.9, 6.3, 8.1 }
  local am = { 0.5, 0.7, 0.9, 1, 0.9, 0.8, 0.6, 0.4, 0.3 }
  for i = 1, n do
    local t, s = (i - 1) * dt, 0
    for k = 1, #fs do s = s + am[k] * sin(2 * pi * fs[k] * t + 1.7 * k * k) end
    local r = t / dur
    local e = r < 0.15 and (r / 0.15) ^ 2 or (r < 0.45 and 1 or exp(-5 * (r - 0.45)))
    a[i] = s * e
    mx = math.max(mx, abs(a[i]))
  end
  for i = 1, n do a[i] = a[i] * pga / mx end
  a[n] = 0
  return { a = a, dt = dt, nom = "Artificial" }
end

function V.calidad(g)
  local a, dt, G = g.a, g.dt, A.G
  local pga, k = V.maximo(a)
  local I, v, pgv, ac = 0, 0, 0, { 0 }
  for i = 2, #a do
    I = I + (a[i] ^ 2 + a[i] * a[i - 1] + a[i - 1] ^ 2) / 3 * dt
    ac[i] = I
    v = v + (a[i] + a[i - 1]) / 2 * dt * G
    pgv = math.max(pgv, abs(v))
  end
  local t5, t95
  for i = 1, #a do
    if not t5 and ac[i] >= 0.05 * I then t5 = (i - 1) * dt end
    if not t95 and ac[i] >= 0.95 * I then t95 = (i - 1) * dt end
  end
  return { pga = abs(pga), tpga = (k - 1) * dt, arias = pi / 2 * G * I, d595 = (t95 or 0) - (t5 or 0), t5 = t5, t95 = t95,
           pgv = pgv, vf = v, n = #a, dur = (#a - 1) * dt }
end

function V.espectro(g, xi, T)
  local w = 2 * pi / T
  local f = {}
  for i = 1, #g.a do f[i] = -g.a[i] end
  local d = V.integrar(w, xi, g.dt, f)
  return abs((V.maximo(d))) * w * w                   -- Sa/g (pseudo)
end

-- ------------------------------------------------- tiempo-historia modal
function V.historia(an, mod, g, xi, d, paso)
  local h = { an = an, mod = mod, g = g, d = d, q = {}, v = {}, niv = require("core.sismo").niveles(an), dt = g.dt, n = #g.a }
  local f = {}
  for i = 1, h.n do f[i] = -g.a[i] * A.G end
  for k = 1, mod.n do
    if g.dt > mod.T[k] / 2 and abs(mod.pm[k][d]) > 0.01 then h.aviso = "Δt grande para el modo " .. k end
    h.q[k], h.v[k] = V.integrar(mod.w[k], xi, g.dt, f)      -- luego se multiplica por gamma
    if paso then paso(k / mod.n) end
  end
  h.xi, h.f = xi, f
  return h
end

-- serie = suma de c[k] q_k (mas s2[k] v_k si se da)
local function serie(h, c, cv)
  local r = {}
  for i = 1, h.n do
    local s = 0
    for k = 1, h.mod.n do s = s + c[k] * h.q[k][i] + (cv and cv[k] * h.v[k][i] or 0) end
    r[i] = s
  end
  return r
end

-- que = "u", "der", "V", "a" (aceleracion absoluta, en g)
function V.piso(h, i, que)
  local mod, an, d = h.mod, h.an, h.d
  local p, c = h.niv[i], {}
  if que == "V" then
    local cz = require("core.sismo").cotas(an, d)
    for k = 1, mod.n do
      local s = 0
      for q = 1, #cz do if cz[q][2] > p.z - 1e-3 then s = s + an.M[cz[q][1]] * mod.phi[k][cz[q][1]] end end
      c[k] = s * mod.G[k][d] * mod.w2[k]
    end
    return serie(h, c)
  end
  -- nudo que representa al piso: el mas cercano al centro de masa
  local x, y, mejor, bd = 0, 0, nil, 1 / 0
  for q = 1, #p.nudos do local n = an.m.nudos[p.nudos[q]]; x, y = x + n[1] / #p.nudos, y + n[2] / #p.nudos end
  for q = 1, #p.nudos do
    local n = an.m.nudos[p.nudos[q]]
    local e = (n[1] - x) ^ 2 + (n[2] - y) ^ 2
    if e < bd - 1e-9 then mejor, bd = p.nudos[q], e end
  end
  p.rep = mejor
  local b
  if que == "der" then for q = 1, #p.pares do if p.pares[q][1] == mejor then b = p.pares[q][2] end end end
  local cv = que == "a" and {} or nil
  for k = 1, mod.n do
    local s = A.desp(an, { u = mod.phi[k] }, mejor)[d]
    if b then s = s - A.desp(an, { u = mod.phi[k] }, b)[d] end
    s = s * mod.G[k][d]
    if que == "a" then c[k], cv[k] = -s * mod.w2[k] / A.G, -s * 2 * h.xi * mod.w[k] / A.G
    else c[k] = que == "der" and s / p.h or s end
  end
  return serie(h, c, cv)
end

-- estado de toda la estructura en el instante i (para la animacion y los esfuerzos)
function V.estado(h, i)
  local u, an, mod = {}, h.an, h.mod
  for e = 1, an.n do u[e] = 0 end
  for k = 1, mod.n do
    local s, f = mod.G[k][h.d] * h.q[k][i], mod.phi[k]
    for e = 1, an.n do u[e] = u[e] + s * f[e] end
  end
  return { u = u, f = {} }
end

return V
