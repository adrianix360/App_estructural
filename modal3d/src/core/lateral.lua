-- core/lateral.lua - Rigidez lateral por porticos planos (metodo de los tres GDL por piso).
--   L.porticos(m) -> { {dir = "X"|"Y", pos, m = modelo plano} }
--   L.condensar(pt) -> KL (pisos x pisos) | nil, err     por flexibilidad: F = u por carga unitaria, KL = F^-1
--   L.edificio(m, an) -> { p = porticos, K (3N), F = K^-1, cm = {{x, y, M, I}}, cr = {{x, y}}, T, phi, T3 }
-- Orden de la matriz: Ux1..UxN, Uy1..UyN, Rz1..RzN, en el centro de masa de cada piso.
local A = require("core.analisis")
local P = require("core.perfil")
local MZ = require("core.matriz")
local L = {}
local abs, sqrt = math.abs, math.sqrt

local function copia(t) local c = {}; for k, v in pairs(t) do c[k] = v end return c end

function L.porticos(m)
  local r = {}
  for d = 1, 2 do
    local o, hechos = 3 - d, {}                 -- plano: coordenada o constante
    for k = 1, #m.barras do
      local b = m.barras[k]
      local p, q = m.nudos[b.i], m.nudos[b.j]
      if abs(p[3] - q[3]) > 1e-3 and abs(p[o] - q[o]) < 1e-3 then hechos[math.floor(p[o] * 1000 + 0.5)] = true end
    end
    for k = 1, #m.laminas do
      local l = m.laminas[k]
      local v = m.nudos[l.n[1]][o]
      if not l.mem and abs(m.nudos[l.n[2]][o] - v) + abs(m.nudos[l.n[3]][o] - v) < 1e-3 then hechos[math.floor(v * 1000 + 0.5)] = true end
    end
    local ps = {}
    for v in pairs(hechos) do ps[#ps + 1] = v / 1000 end
    table.sort(ps)
    for i = 1, #ps do
      local s = { ver = 1, tipo = "XZ", mats = m.mats, secs = m.secs, esps = m.esps, nudos = {}, barras = {}, laminas = {},
                  casos = {}, cn = {}, cb = {}, ca = {}, combos = {}, masa = {}, ejes = m.ejes, pisos = {}, sin_cortante = m.sin_cortante }
      for z = 1, #m.pisos do s.pisos[z] = { z = m.pisos[z].z, d = true } end
      local mapa = {}
      local function nudo(n)
        if not mapa[n] then
          local e = m.nudos[n]
          s.nudos[#s.nudos + 1] = { e[d], 0, e[3], ap = e.ap and { e.ap[d], 1, e.ap[3], 1, e.ap[6 - d], 1 },
            kr = e.kr and { e.kr[d], 0, e.kr[3], 0, e.kr[6 - d], 0 } }
          mapa[n] = #s.nudos
        end
        return mapa[n]
      end
      local vert = false
      for k = 1, #m.barras do
        local b = m.barras[k]
        if abs(m.nudos[b.i][o] - ps[i]) < 1e-3 and abs(m.nudos[b.j][o] - ps[i]) < 1e-3 then
          local c = copia(b)
          c.i, c.j = nudo(b.i), nudo(b.j)
          if d == 2 and abs(m.nudos[b.i][1] - m.nudos[b.j][1]) + abs(m.nudos[b.i][2] - m.nudos[b.j][2]) < 1e-3 then
            c.ang = (c.ang or 0) + 90            -- la columna conserva su orientacion respecto al portico
          end
          s.barras[#s.barras + 1] = c
        end
      end
      for k = 1, #m.laminas do
        local l, si = m.laminas[k], not m.laminas[k].mem
        for z = 1, 4 do si = si and abs(m.nudos[l.n[z]][o] - ps[i]) < 1e-3 end
        if si then s.laminas[#s.laminas + 1] = { n = { nudo(l.n[1]), nudo(l.n[2]), nudo(l.n[3]), nudo(l.n[4]) }, e = l.e } end
      end
      r[#r + 1] = { dir = d == 1 and "X" or "Y", d = d, pos = ps[i], m = s }
    end
  end
  return r
end

function L.condensar(pt)
  local an, e = A.preparar(pt.m)
  if not an then return nil, e end
  local ok
  ok, e = A.rigidez(an)
  if not ok then return nil, e end
  local id, F = {}, {}
  for i = 1, #pt.m.pisos do if an.comp_piso[i] then id[#id + 1] = i end end
  for a = 1, #id do
    local u = {}
    for i = 1, an.n do u[i] = 0 end
    u[an.comp_piso[id[a]]] = 1
    P.resolver(an.K, u)
    F[a] = {}
    for b = 1, #id do F[a][b] = u[an.comp_piso[id[b]]] end
  end
  pt.pisos, pt.F, pt.n = id, F, an.n
  pt.KL = #id > 0 and MZ.inversa(F)
  return pt.KL
end

local function periodos(F, M)
  local n, C = #F, {}
  for i = 1, n do C[i] = {}; for j = 1, n do C[i][j] = sqrt(M[i]) * F[i][j] * sqrt(M[j]) end end
  local l, V = MZ.jacobi(C)
  local T, X = {}, {}
  for k = 1, n do
    local q = n + 1 - k
    T[k] = 2 * math.pi * sqrt(math.max(l[q], 0))
    X[k] = {}
    for i = 1, n do X[k][i] = M[i] > 0 and V[i][q] / sqrt(M[i]) or 0 end
  end
  return T, X
end
L.periodos = periodos

function L.edificio(m, an)
  if #an.dia == 0 then return nil, { msg = "Hace falta al menos un piso con diafragma rígido" } end
  local ps, N = L.porticos(m), #m.pisos
  local cm, de = {}, {}
  for q = 1, #an.dia do local d = an.dia[q]; de[d.piso] = q end
  for i = 1, N do
    local d = de[i] and an.dia[de[i]]
    if not d then return nil, { msg = "Todos los pisos deben tener diafragma rígido" } end
    cm[i] = { x = d.x, y = d.y, M = d.M, I = d.I, z = d.z }
  end
  local K = MZ.nueva(3 * N)
  for q = 1, #ps do
    local p = ps[q]
    local ok, e = L.condensar(p)
    if not ok then return nil, e or { msg = "El pórtico " .. p.dir .. " " .. p.pos .. " no se pudo condensar" } end
    -- u portico = Ux - (y - yc) Rz   o   Uy + (x - xc) Rz
    local function br(i) if p.d == 1 then return -(p.pos - cm[i].y) end return p.pos - cm[i].x end
    for a = 1, #p.pisos do
      for b = 1, #p.pisos do
        local i, j, k = p.pisos[a], p.pisos[b], p.KL[a][b]
        local u, v, c, e2 = (p.d - 1) * N + i, (p.d - 1) * N + j, br(i), br(j)
        K[u][v] = K[u][v] + k
        K[u][2 * N + j] = K[u][2 * N + j] + k * e2
        K[2 * N + i][v] = K[2 * N + i][v] + k * c
        K[2 * N + i][2 * N + j] = K[2 * N + i][2 * N + j] + k * c * e2
      end
    end
  end
  local F = MZ.inversa(K)
  if not F then return nil, { msg = "Faltan pórticos resistentes en una dirección" } end
  local r = { p = ps, K = K, F = F, cm = cm, cr = {}, N = N }
  local M = {}
  for i = 1, N do
    local z = 2 * N + i
    r.cr[i] = { x = cm[i].x - F[z][N + i] / F[z][z], y = cm[i].y + F[z][i] / F[z][z] }
    M[i], M[N + i], M[z] = cm[i].M, cm[i].M, cm[i].I
  end
  r.M = M
  r.T, r.phi = periodos(F, M)
  -- la misma flexibilidad, sacada del modelo 3D completo
  local F3, ec = {}, {}
  for g = 1, 3 do for i = 1, N do ec[(g - 1) * N + i] = an.gd[de[i]][g] end end
  for a = 1, 3 * N do
    local u = {}
    for i = 1, an.n do u[i] = 0 end
    u[ec[a]] = 1
    P.resolver(an.K, u)
    F3[a] = {}
    for b = 1, 3 * N do F3[a][b] = u[ec[b]] end
  end
  r.F3 = F3
  r.T3 = periodos(F3, M)
  return r
end

return L
