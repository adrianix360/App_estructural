-- core/sismo.lua - Superposicion modal espectral, cortantes, derivas y metodo estatico.
--   S.rho(mod, xi, comb) -> matriz de correlacion     S.combinar(rho, v) -> sqrt(sum rho v v)
--   S.espectral(an, mod, sa, cfg) -> r   sa(T) = Sa/g
--     r[d] (d = 1 X, 2 Y) = { q[k], Vk[k], V, pisos = { {z, h, V, der, u} }, Sa[k], pm }
--   S.esf(r, d, e, x) -> N, V2, V3, T, M2, M3 (maximos, sin signo)
--   S.desp(r, d, n) -> {ux..rz} maximos       S.estado(r, d) -> estado con el signo del modo dominante
--   S.estatico(an, V, xe, d, ecc, k) -> { F = {por piso}, u = ecuaciones, T = periodo de Rayleigh }
local A = require("core.analisis")
local P = require("core.perfil")
local MO = require("core.modal")
local S = {}
local sqrt, abs, max = math.sqrt, math.abs, math.max

function S.rho(mod, xi, comb)
  local R = {}
  for i = 1, mod.n do
    R[i] = {}
    for j = 1, mod.n do
      if i == j then R[i][j] = 1
      elseif comb == "SRSS" then R[i][j] = 0
      else
        local b = mod.w[i] / mod.w[j]
        R[i][j] = 8 * xi * xi * (1 + b) * b ^ 1.5 / ((1 - b * b) ^ 2 + 4 * xi * xi * b * (1 + b) ^ 2)
      end
    end
  end
  return R
end

function S.combinar(R, v)
  local s = 0
  for i = 1, #v do
    local r, a = R[i], v[i]
    if a ~= 0 then for j = 1, #v do s = s + r[j] * a * v[j] end end
  end
  return sqrt(max(s, 0))
end

-- Pisos ordenados con su altura, nudos y pares verticales (arriba, abajo)
function S.niveles(an)
  local m, zs = an.m, {}
  for i = 1, #m.pisos do zs[i] = m.pisos[i].z end
  table.sort(zs)
  local base = 1 / 0
  for n = 1, #m.nudos do if an.usado[n] and m.nudos[n][3] < base then base = m.nudos[n][3] end end
  local L = { base = base }
  for i = 1, #zs do
    if zs[i] > base + 1e-3 then
      local p = { z = zs[i], h = zs[i] - (L[#L] and L[#L].z or base), pares = {}, nudos = {} }
      for n = 1, #m.nudos do
        local o = m.nudos[n]
        if an.usado[n] and abs(o[3] - p.z) < 1e-3 then
          p.nudos[#p.nudos + 1] = n
          for q = 1, #m.nudos do
            local e = m.nudos[q]
            if an.usado[q] and abs(e[3] - (p.z - p.h)) < 1e-3 and abs(e[1] - o[1]) < 1e-3 and abs(e[2] - o[2]) < 1e-3 then
              p.pares[#p.pares + 1] = { n, q }
            end
          end
        end
      end
      if #p.nudos > 0 then L[#L + 1] = p end
    end
  end
  return L
end

-- masa en la direccion d y cota de cada ecuacion con masa: { {ec, z} }
local function cotas(an, d)
  local r, visto = {}, {}
  for n = 1, #an.m.nudos do
    local g = an.gdl[n]
    if g and type(g[d]) == "number" and g[d] > 0 and an.M[g[d]] > 0 and not visto[g[d]] then
      visto[g[d]] = true
      r[#r + 1] = { g[d], an.m.nudos[n][3] }
    end
  end
  for k = 1, #an.dia do if d < 3 then r[#r + 1] = { an.gd[k][d], an.dia[k].z } end end
  return r
end
S.cotas = cotas

function S.espectral(an, mod, sa, cfg)
  local r = { an = an, mod = mod, rho = S.rho(mod, cfg.xi or 0.05, cfg.comb), niv = S.niveles(an), cfg = cfg }
  for d = 1, 2 do
    local o = { q = {}, Vk = {}, Sa = {}, pisos = {}, pm = 0 }
    for k = 1, mod.n do
      local a = sa(mod.T[k])
      o.Sa[k] = a
      o.q[k] = mod.G[k][d] * a * A.G / mod.w2[k]
      o.Vk[k] = mod.G[k][d] ^ 2 * a * A.G
      o.pm = o.pm + mod.pm[k][d]
    end
    o.V = S.combinar(r.rho, o.Vk)
    local cz = cotas(an, d)
    for i = 1, #r.niv do
      local p, v = r.niv[i], {}
      for k = 1, mod.n do
        local s, f = 0, mod.phi[k]
        for q = 1, #cz do if cz[q][2] > p.z - 1e-3 then s = s + an.M[cz[q][1]] * f[cz[q][1]] end end
        v[k] = s * o.q[k] * mod.w2[k]
      end
      o.pisos[i] = { z = p.z, h = p.h, V = S.combinar(r.rho, v), der = 0, u = 0 }
    end
    r[d] = o
  end
  -- modos en los nudos de los pisos
  local uk = {}
  local function u_(n, d)
    local t = uk[n]
    if not t then
      t = { {}, {} }
      for k = 1, mod.n do
        local u = A.desp(an, { u = mod.phi[k] }, n)
        t[1][k], t[2][k] = u[1], u[2]
      end
      uk[n] = t
    end
    return t[d]
  end
  for d = 1, 2 do
    for i = 1, #r.niv do
      local p, o = r.niv[i], r[d].pisos[i]
      for q = 1, #p.nudos do
        local v, a = {}, u_(p.nudos[q], d)
        for k = 1, mod.n do v[k] = a[k] * r[d].q[k] end
        o.u = max(o.u, S.combinar(r.rho, v))
      end
      for q = 1, #p.pares do
        local v, a, b = {}, u_(p.pares[q][1], d), u_(p.pares[q][2], d)
        for k = 1, mod.n do v[k] = (a[k] - b[k]) * r[d].q[k] end
        o.der = max(o.der, S.combinar(r.rho, v) / p.h)
      end
    end
  end
  return r
end

-- Fuerzas de extremo por modo de una barra (se guardan)
local function modales(r, e)
  r.fe = r.fe or {}
  if not r.fe[e] then
    local t = {}
    for k = 1, r.mod.n do t[k] = A.barra(r.an, { u = r.mod.phi[k], f = {} }, e) end
    r.fe[e] = t
  end
  return r.fe[e]
end

function S.esf(r, d, e, x)
  local t, v = modales(r, e), { {}, {}, {}, {}, {}, {} }
  local f = r[d].f or 1
  for k = 1, r.mod.n do
    local s = { A.esf(t[k], x) }
    for i = 1, 6 do v[i][k] = s[i] * r[d].q[k] * f end
  end
  local o = {}
  for i = 1, 6 do o[i] = S.combinar(r.rho, v[i]) end
  return o[1], o[2], o[3], o[4], o[5], o[6]
end

function S.desp(r, d, n)
  local v, o = { {}, {}, {}, {}, {}, {} }, {}
  for k = 1, r.mod.n do
    local u = A.desp(r.an, { u = r.mod.phi[k] }, n)
    for i = 1, 6 do v[i][k] = u[i] * r[d].q[k] * (r[d].f or 1) end
  end
  for i = 1, 6 do o[i] = S.combinar(r.rho, v[i]) end
  return o
end

function S.estado(r, d)
  local km, u = 1, {}
  for k = 1, r.mod.n do if abs(r[d].Vk[k]) > abs(r[d].Vk[km]) then km = k end end
  for i = 1, r.an.n do
    local v = {}
    for k = 1, r.mod.n do v[k] = r.mod.phi[k][i] * r[d].q[k] end
    local s = S.combinar(r.rho, v) * (r[d].f or 1)
    u[i] = v[km] < 0 and -s or s
  end
  return { u = u, f = {} }
end

-- Metodo estatico: V repartido con Wi hi^k, excentricidad e (fraccion de la dimension del piso)
function S.estatico(an, V, d, ecc, k)
  if not an.M then an.M = MO.masa(an) end
  k = k or 1
  local cz, niv, s = cotas(an, d), S.niveles(an), 0
  local u, R = {}, { F = {}, W = {}, niv = niv }
  for i = 1, an.n do u[i] = 0 end
  local w = {}
  for q = 1, #cz do w[q] = an.M[cz[q][1]] * max(cz[q][2] - niv.base, 0) ^ k; s = s + w[q] end
  if s == 0 then return nil end
  for i = 1, #niv do R.F[i], R.W[i] = 0, 0 end
  for q = 1, #cz do
    local e, f = cz[q][1], V * w[q] / s
    u[e] = u[e] + f
    for i = 1, #niv do
      if cz[q][2] > niv[i].z - niv[i].h + 1e-3 and cz[q][2] <= niv[i].z + 1e-3 then
        R.F[i] = R.F[i] + f; R.W[i] = R.W[i] + an.M[e] * A.G
      end
    end
  end
  if ecc and ecc ~= 0 then
    for q = 1, #an.dia do
      local lo, hi, o = 1 / 0, -1 / 0, 3 - d
      for i = 1, #an.dia[q].nudos do local v = an.m.nudos[an.dia[q].nudos[i]][o]; lo, hi = math.min(lo, v), max(hi, v) end
      local e = ecc * (hi - lo)
      u[an.gd[q][3]] = u[an.gd[q][3]] + u[an.gd[q][d]] * e * (d == 1 and -1 or 1)
    end
  end
  local f = {}
  for i = 1, an.n do f[i] = u[i] end
  P.resolver(an.K, u)
  local a, b = 0, 0
  for q = 1, #cz do local e = cz[q][1]; a = a + an.M[e] * u[e] ^ 2; b = b + f[e] * u[e] end
  R.T = 2 * math.pi * sqrt(a / b)            -- Rayleigh
  R.est = { u = u, f = {} }
  R.pisos = {}
  for i = 1, #niv do
    local t = { z = niv[i].z, h = niv[i].h, u = 0, der = 0, V = 0 }
    for j = i, #niv do t.V = t.V + R.F[j] end
    for q = 1, #niv[i].nudos do t.u = max(t.u, abs(A.desp(an, R.est, niv[i].nudos[q])[d])) end
    for q = 1, #niv[i].pares do
      local c = niv[i].pares[q]
      t.der = max(t.der, abs(A.desp(an, R.est, c[1])[d] - A.desp(an, R.est, c[2])[d]) / t.h)
    end
    R.pisos[i] = t
  end
  return R
end

return S
