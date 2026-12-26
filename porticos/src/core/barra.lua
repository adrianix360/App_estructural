-- core/barra.lua - Elemento de portico plano: 6 GDL (u, v, giro en i y en j), ejes locales x' de i a j, y' a 90 grados
-- antihorario. Rigidez con o sin deformacion por cortante, extremos con resorte o libres, y brazos rigidos.
-- Esfuerzos: N + traccion; V = dM/dx; M + tracciona la cara -y' (la inferior en vigas).
local Po = require("core.poly")
local B = {}
local abs = math.abs

-- p = { EA, EI, GA (nil = sin cortante) }, L flexible
function B.k(p, L)
  local f = p.GA and 12 * p.EI / (p.GA * L * L) or 0
  local a, e = p.EA / L, p.EI / ((1 + f) * L ^ 3)
  local b, c, d, g = 12 * e, 6 * e * L, (4 + f) * e * L * L, (2 - f) * e * L * L
  return { { a, 0, 0, -a, 0, 0 }, { 0, b, c, 0, -b, c }, { 0, c, d, 0, -c, g },
           { -a, 0, 0, a, 0, 0 }, { 0, -b, -c, 0, b, -c }, { 0, c, g, 0, -c, d } }
end
-- Rigidez geometrica con axial N (traccion +)
function B.kg(N, L)
  local a, b, c, d = 1.2 * N / L, N / 10, 2 * N * L / 15, -N * L / 30
  return { { 0, 0, 0, 0, 0, 0 }, { 0, a, b, 0, -a, b }, { 0, b, c, 0, -b, d },
           { 0, 0, 0, 0, 0, 0 }, { 0, -a, -b, 0, a, -b }, { 0, b, d, 0, -b, c } }
end
function B.suma(a, b) for i = 1, 6 do for j = 1, 6 do a[i][j] = a[i][j] + b[i][j] end end return a end

-- Extremos liberados: lib = { {gdl, ks} } con ks = 0 (libre) o la rigidez del resorte. Condensa k y devuelve
-- lo necesario para condensar cargas y recuperar el desplazamiento del extremo de la barra.
function B.liberar(k, lib)
  local rec = {}
  for q = 1, #lib do
    local r, ks = lib[q][1], lib[q][2]
    local kr, d = {}, k[r][r] + ks
    for j = 1, 6 do kr[j] = k[r][j] end
    if d > 1e-9 then
      for i = 1, 6 do
        for j = 1, 6 do
          if i ~= r and j ~= r then k[i][j] = k[i][j] - kr[i] * kr[j] / d end
        end
      end
      for j = 1, 6 do if j ~= r then local v = kr[j] * ks / d; k[r][j], k[j][r] = v, v end end
      k[r][r] = ks * kr[r] / d
      rec[#rec + 1] = { r, kr, d, ks }
    end
  end
  return rec
end
function B.liberar_f(rec, f)                -- condensa f y devuelve lo que guarda cada extremo liberado
  local s = {}
  for q = 1, #rec do
    local r, kr, d, ks = rec[q][1], rec[q][2], rec[q][3], rec[q][4]
    local fr = f[r]
    s[q] = fr
    for i = 1, 6 do if i ~= r then f[i] = f[i] - kr[i] * fr / d end end
    f[r] = ks * fr / d
  end
  return s
end
function B.recuperar(rec, u, s)
  for q = #rec, 1, -1 do
    local r, kr, d, ks = rec[q][1], rec[q][2], rec[q][3], rec[q][4]
    local x = s[q] + ks * u[r]
    for j = 1, 6 do if j ~= r then x = x - kr[j] * u[j] end end
    u[r] = x / d
  end
end

-- Brazos rigidos bi, bj: u_extremo = H u_nudo
function B.a_nudo(k, bi, bj)
  if bi == 0 and bj == 0 then return end
  for i = 1, 6 do k[i][3] = k[i][3] + bi * k[i][2]; k[i][6] = k[i][6] - bj * k[i][5] end
  for j = 1, 6 do k[3][j] = k[3][j] + bi * k[2][j]; k[6][j] = k[6][j] - bj * k[5][j] end
end
function B.f_nudo(f, bi, bj) f[3] = f[3] + bi * f[2]; f[6] = f[6] - bj * f[5] end
function B.a_extremo(u, bi, bj) u[2] = u[2] + bi * u[3]; u[5] = u[5] - bj * u[6] end

-- Giros: gi y gj = { cos, sen } del angulo entre los ejes del nudo y los de la barra
function B.T(gi, gj)
  return { { gi[1], gi[2], 0, 0, 0, 0 }, { -gi[2], gi[1], 0, 0, 0, 0 }, { 0, 0, 1, 0, 0, 0 },
           { 0, 0, 0, gj[1], gj[2], 0 }, { 0, 0, 0, -gj[2], gj[1], 0 }, { 0, 0, 0, 0, 0, 1 } }
end
function B.girar(k, T)                      -- T^t k T
  local a, r = {}, {}
  for i = 1, 6 do
    a[i] = {}
    for j = 1, 6 do local s = 0; for q = 1, 6 do s = s + k[i][q] * T[q][j] end; a[i][j] = s end
  end
  for i = 1, 6 do
    r[i] = {}
    for j = 1, 6 do local s = 0; for q = 1, 6 do s = s + T[q][i] * a[q][j] end; r[i][j] = s end
  end
  return r
end
function B.Tu(T, u) local r = {}; for i = 1, 6 do local s = 0; for j = 1, 6 do s = s + T[i][j] * u[j] end; r[i] = s end return r end
function B.Ttf(T, f) local r = {}; for j = 1, 6 do local s = 0; for i = 1, 6 do s = s + T[i][j] * f[i] end; r[j] = s end return r end

-- ------------------------------------------------------------------ cargas
local function puntual(f, px, py, a, L, ph)
  local s = a / L
  f[1], f[4] = f[1] + px * (1 - s), f[4] + px * s
  if py ~= 0 then
    local d, s2, s3 = py / (1 + ph), s * s, s * s * s
    f[2] = f[2] + d * (1 - 3 * s2 + 2 * s3 + ph * (1 - s))
    f[5] = f[5] + d * (3 * s2 - 2 * s3 + ph * s)
    f[3] = f[3] + d * L * (s - 2 * s2 + s3 + ph / 2 * (s - s2))
    f[6] = f[6] + d * L * (s3 - s2 - ph / 2 * (s - s2))
  end
end
local function par(f, m, a, L, ph)
  local s = a / L
  local d, s2 = m / (1 + ph), s * s
  f[2] = f[2] + d * 6 / L * (s2 - s)
  f[5] = f[5] - d * 6 / L * (s2 - s)
  f[3] = f[3] + d * (1 - 4 * s + 3 * s2 + ph * (1 - s))
  f[6] = f[6] + d * (3 * s2 - 2 * s + ph * s)
end
-- Gauss de 5 puntos: exacto hasta grado 9 (carga de grado 5 por funcion de forma cubica)
local GX = { -0.906179845938664, -0.538469310105683, 0, 0.538469310105683, 0.906179845938664 }
local GW = { 0.236926885056189, 0.478628670499366, 0.568888888888889, 0.478628670499366, 0.236926885056189 }

-- Fuerzas nodales equivalentes en los extremos flexibles. Piezas medidas desde el nudo i; el tramo flexible va de
-- bi a L - bj. Lo que cae en un brazo rigido pasa directo al nudo (rig).
function B.nodales(pz, b)
  local f, rig = { 0, 0, 0, 0, 0, 0 }, { 0, 0, 0, 0, 0, 0 }
  local p, L, bi, L0 = b.p, b.Lf, b.bi, b.L
  local ph = p.GA and 12 * p.EI / (p.GA * L * L) or 0
  local function pt(x, px, py)
    if x < bi - 1e-12 then rig[1], rig[2], rig[3] = rig[1] + px, rig[2] + py, rig[3] + py * x
    elseif x > bi + L + 1e-12 then rig[4], rig[5], rig[6] = rig[4] + px, rig[5] + py, rig[6] - py * (L0 - x)
    else puntual(f, px, py, x - bi, L, ph) end
  end
  for q = 1, #pz do
    local c = pz[q]
    if c.t == "P" then pt(c.a, c.px, c.py)
    elseif c.t == "M" then
      if c.a < bi - 1e-12 then rig[3] = rig[3] + c.m elseif c.a > bi + L + 1e-12 then rig[6] = rig[6] + c.m
      else par(f, c.m, c.a - bi, L, ph) end
    elseif c.t == "e" then
      local e0, k0 = B.deformacion(c, b)
      f[1], f[4] = f[1] - p.EA * e0, f[4] + p.EA * e0
      f[3], f[6] = f[3] - p.EI * k0, f[6] + p.EI * k0
    else
      local cor = { c.a, c.b }
      if bi > c.a and bi < c.b then table.insert(cor, 2, bi) end
      if bi + L > c.a and bi + L < c.b then table.insert(cor, #cor, bi + L) end
      for z = 1, #cor - 1 do
        local h, m = (cor[z + 1] - cor[z]) / 2, (cor[z + 1] + cor[z]) / 2
        for g = 1, 5 do
          local x, w = m + h * GX[g], GW[g] * h
          pt(x, w * Po.eval(c.qx, x - c.a), w * Po.eval(c.qy, x - c.a))
        end
      end
    end
  end
  return f, rig
end
-- deformacion axial y curvatura impuestas por temperatura o error de fabricacion
function B.deformacion(c, b)
  if c.T then
    local s = c.k or 1
    return s * b.p.al * (c.T.ts + c.T.ti) / 2, s * b.p.al * (c.T.ti - c.T.ts) / b.p.h
  end
  return (c.k or 1) * (c.dl or 0) / b.Lf, (c.k or 1) * (c.kap or 0)
end

-- Diagramas de una barra: fe (fuerzas de extremo locales), ue (desplazamientos del extremo flexible) y piezas.
-- -> lista de tramos { a, b, N, V, M, th, v, u } con polinomios en t = x - a; x desde el nudo i
-- Pd = axial del analisis P-Delta (N·(v - vi) se suma al momento); fk = fuerzas sin la parte geometrica
function B.tramos(b, fe, ue, pz, Pd, fk)
  local L, bi, p = b.Lf, b.bi, b.p
  local cor = { bi, bi + L }
  for q = 1, #pz do
    local c = pz[q]
    if c.t == "w" then cor[#cor + 1] = c.a; cor[#cor + 1] = c.b elseif c.t ~= "e" then cor[#cor + 1] = c.a end
  end
  table.sort(cor)
  local e0, k0 = 0, 0
  for q = 1, #pz do if pz[q].t == "e" then local e, k = B.deformacion(pz[q], b); e0, k0 = e0 + e, k0 + k end end
  local g = fk or fe
  local N, V, M, th, v, u, Mk, Vk = -fe[1], fe[2], -fe[3], ue[3], ue[2], ue[1], -g[3], g[2]
  local out, tol = {}, 1e-9 * b.L
  local usado = {}
  local a = bi
  local function saltos(x)
    for q = 1, #pz do
      local c = pz[q]
      if (c.t == "P" or c.t == "M") and not usado[q] and c.a >= bi - tol and c.a <= x + tol and c.a < bi + L - tol then
        usado[q] = true
        if c.t == "P" then N, V, Vk = N - c.px, V + c.py, Vk + c.py else M, Mk = M - c.m, Mk - c.m end
      end
    end
  end
  saltos(bi)
  for z = 1, #cor do
    local x = cor[z]
    if x > a + tol and x <= bi + L + tol then
      local qx, qy, apr = { 0 }, { 0 }, nil
      for q = 1, #pz do
        local c = pz[q]
        if c.t == "w" and c.a <= a + tol and c.b >= x - tol then
          apr = apr or c.apr
          qx = Po.add(qx, Po.shift(c.qx, a - c.a)); qy = Po.add(qy, Po.shift(c.qy, a - c.a))
        end
      end
      local s = { a = a, b = x, apr = apr }     -- apr: carga no polinómica, aproximada por tramos
      s.N = Po.integ(Po.scale(qx, -1), N)
      s.V = Po.integ(qy, V)
      s.M = Po.integ(s.V, M)
      local kV = Pd and Po.integ(qy, Vk) or s.V
      local kM = Pd and Po.integ(kV, Mk) or s.M
      s.th = Po.integ(Po.add(Po.scale(kM, 1 / p.EI), { k0 }), th)
      local dv = s.th
      if p.GA then dv = Po.sub(dv, Po.scale(kV, 1 / p.GA)) end
      s.v = Po.integ(dv, v)
      s.u = Po.integ(Po.add(Po.scale(s.N, 1 / p.EA), { e0 }), u)
      local l = x - a
      N, V, M = Po.eval(s.N, l), Po.eval(s.V, l), Po.eval(s.M, l)
      if Pd then
        Vk, Mk = Po.eval(kV, l), Po.eval(kM, l)
        -- cubica de Hermite de la barra, corrida al inicio del tramo
        local d = (ue[5] - ue[2]) / L
        local h = { 0, ue[3], (3 * d - 2 * ue[3] - ue[6]) / L, (ue[3] + ue[6] - 2 * d) / (L * L) }
        s.M = Po.add(s.M, Po.scale(Po.shift(h, a - bi), Pd))
      end
      th, v, u = Po.eval(s.th, l), Po.eval(s.v, l), Po.eval(s.u, l)
      out[#out + 1] = s
      a = x
      saltos(x)
    end
  end
  return out
end
return B
