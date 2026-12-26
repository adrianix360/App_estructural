-- core/barra.lua - Elemento barra 3D (12 GDL): Timoshenko, brazos rigidos, rotulas, P-Delta.
-- Ejes locales (como en los programas de edificios): 1 = de i a j; en columnas (verticales) 2 = +X global,
-- en las demas 2 = hacia arriba; 3 = 1 x 2. El angulo `ang` (grados) gira 2 y 3 alrededor de 1.
-- Seccion: h a lo largo de 2, b a lo largo de 3. I3 = flexion principal (b h^3/12), I2 = la otra.
-- GDL locales: 1-3 u1 u2 u3, 4-6 r1 r2 r3 en i; 7-12 igual en j.
-- Esfuerzos: N + traccion; V = dM/dx; M3 + tracciona la cara -2 (abajo en vigas); M2 + tracciona la cara -3.
local B = {}
local sqrt, abs, cos, sin, pi = math.sqrt, math.abs, math.cos, math.sin, math.pi

-- Geometria: L y matriz R (filas = ejes locales en globales)
function B.ejes(a, b, ang)
  local x, y, z = b[1] - a[1], b[2] - a[2], b[3] - a[3]
  local L = sqrt(x * x + y * y + z * z)
  if L < 1e-9 then return 0 end
  x, y, z = x / L, y / L, z / L
  local ux, uy, uz
  if x * x + y * y < 1e-6 then ux, uy, uz = 1, 0, 0 else ux, uy, uz = 0, 0, 1 end
  local p = ux * x + uy * y + uz * z            -- eje 2 = referencia menos su parte en 1
  ux, uy, uz = ux - p * x, uy - p * y, uz - p * z
  local m = sqrt(ux * ux + uy * uy + uz * uz)
  ux, uy, uz = ux / m, uy / m, uz / m
  local wx, wy, wz = y * uz - z * uy, z * ux - x * uz, x * uy - y * ux
  if ang and ang ~= 0 then
    local c, s = cos(ang * pi / 180), sin(ang * pi / 180)
    ux, uy, uz, wx, wy, wz = c * ux + s * wx, c * uy + s * wy, c * uz + s * wz,
      c * wx - s * ux, c * wy - s * uy, c * wz - s * uz
  end
  return L, { { x, y, z }, { ux, uy, uz }, { wx, wy, wz } }
end

local function cero()
  local k = {}
  for i = 1, 12 do k[i] = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } end
  return k
end

local function phi(EI, GAs, L) return (GAs and GAs > 0) and 12 * EI / (GAs * L * L) or 0 end

-- Rigidez de flexion en un plano. g = {vi, ti, vj, tj}; s = +1 (plano 1-2) o -1 (plano 1-3)
local function flexion(k, g, EI, f, L, s)
  local a = EI / ((1 + f) * L * L * L)
  local a12, a6 = 12 * a, 6 * a * L * s
  local a4, a2 = (4 + f) * a * L * L, (2 - f) * a * L * L
  local i, t, j, r = g[1], g[2], g[3], g[4]
  k[i][i], k[j][j], k[i][j], k[j][i] = a12, a12, -a12, -a12
  k[i][t], k[t][i], k[i][r], k[r][i] = a6, a6, a6, a6
  k[j][t], k[t][j], k[j][r], k[r][j] = -a6, -a6, -a6, -a6
  k[t][t], k[r][r], k[t][r], k[r][t] = a4, a4, a2, a2
end
local G3, G2 = { 2, 6, 8, 12 }, { 3, 5, 9, 11 }
B.G3, B.G2 = G3, G2

-- p = { E, G, A, I2, I3, J, As2, As3 } y longitud flexible L
function B.k_local(p, L, cercha)
  local k = cero()
  local ea = p.E * p.A / L
  k[1][1], k[7][7], k[1][7], k[7][1] = ea, ea, -ea, -ea
  if cercha then return k end
  local gj = p.G * p.J / L
  k[4][4], k[10][10], k[4][10], k[10][4] = gj, gj, -gj, -gj
  flexion(k, G3, p.E * p.I3, phi(p.E * p.I3, p.As2 and p.G * p.As2, L), L, 1)
  flexion(k, G2, p.E * p.I2, phi(p.E * p.I2, p.As3 and p.G * p.As3, L), L, -1)
  return k
end

-- Rigidez geometrica con axial N (traccion +). cuerda = true: solo P/L (P-Delta grande)
function B.kg_local(N, L, cercha, cuerda)
  local k = cero()
  if cercha or cuerda then
    local a = N / L
    for d = 2, 3 do k[d][d], k[d + 6][d + 6], k[d][d + 6], k[d + 6][d] = a, a, -a, -a end
    return k
  end
  local a, b, c, d = 1.2 * N / L, N / 10, 2 * N * L / 15, -N * L / 30
  for q = 1, 2 do
    local g, s = q == 1 and G3 or G2, q == 1 and 1 or -1
    local i, t, j, r = g[1], g[2], g[3], g[4]
    k[i][i], k[j][j], k[i][j], k[j][i] = a, a, -a, -a
    k[i][t], k[t][i], k[i][r], k[r][i] = s * b, s * b, s * b, s * b
    k[j][t], k[t][j], k[j][r], k[r][j] = -s * b, -s * b, -s * b, -s * b
    k[t][t], k[r][r], k[t][r], k[r][t] = c, c, d, d
  end
  return k
end

-- Condensa los GDL liberados (lib = lista) en k. Devuelve rec, para las cargas y los giros reales.
function B.liberar(k, lib)
  local rec = {}
  for q = 1, #lib do
    local r = lib[q]
    local kr, d = k[r], k[r][r]
    if d > 1e-12 then
      local fila = {}
      for j = 1, 12 do fila[j] = kr[j] / d end
      rec[#rec + 1] = { r, fila, d }
      for i = 1, 12 do
        local a = k[i][r]
        if a ~= 0 then
          local ki = k[i]
          for j = 1, 12 do ki[j] = ki[j] - a * fila[j] end
        end
      end
      for j = 1, 12 do k[r][j] = 0; k[j][r] = 0 end
    end
  end
  return rec
end
-- Las mismas liberaciones en un vector de cargas. Devuelve fr = f[r]/d de cada una.
function B.liberar_f(rec, f)
  local s = {}
  for q = 1, #rec do
    local r, fila, d = rec[q][1], rec[q][2], rec[q][3]
    local fr = f[r]
    s[q] = fr / d
    if fr ~= 0 then for i = 1, 12 do f[i] = f[i] - fila[i] * fr end end
    f[r] = 0
  end
  return s
end

-- Desplazamientos reales de extremo (con los giros liberados), a partir de los del nudo
function B.recuperar(rec, u, s)
  for q = #rec, 1, -1 do
    local r, fila = rec[q][1], rec[q][2]
    local x = s[q]
    for j = 1, 12 do if j ~= r then x = x - fila[j] * u[j] end end
    u[r] = x
  end
end

-- Brazos rigidos: u_extremo = T u_nudo, con bi en i y bj en j. kn = T^t k T, fn = T^t f
-- columnas: giro r3 mueve u2 (+b en i, -b en j); giro r2 mueve u3 (-b en i, +b en j)
local function brazos(bi, bj)
  return { { 2, 6, bi }, { 3, 5, -bi }, { 8, 12, -bj }, { 9, 11, bj } }
end
function B.a_nudo(k, bi, bj)
  if bi == 0 and bj == 0 then return end
  local t = brazos(bi, bj)
  for q = 1, 4 do
    local v, g, c = t[q][1], t[q][2], t[q][3]
    if c ~= 0 then
      for i = 1, 12 do k[i][g] = k[i][g] + c * k[i][v] end
      local kg, kv = k[g], k[v]
      for j = 1, 12 do kg[j] = kg[j] + c * kv[j] end
    end
  end
end
function B.f_nudo(f, bi, bj)
  local t = brazos(bi, bj)
  for q = 1, 4 do local e = t[q]; f[e[2]] = f[e[2]] + e[3] * f[e[1]] end
end
function B.a_extremo(u, bi, bj)
  local t = brazos(bi, bj)
  for q = 1, 4 do local e = t[q]; u[e[1]] = u[e[1]] + e[3] * u[e[2]] end
end

-- k global = R^t k R por bloques de 3
function B.girar(k, R)
  local r11, r12, r13 = R[1][1], R[1][2], R[1][3]
  local r21, r22, r23 = R[2][1], R[2][2], R[2][3]
  local r31, r32, r33 = R[3][1], R[3][2], R[3][3]
  for i = 1, 12 do
    local f = k[i]
    for b = 0, 9, 3 do
      local x, y, z = f[b + 1], f[b + 2], f[b + 3]
      if x ~= 0 or y ~= 0 or z ~= 0 then
        f[b + 1] = x * r11 + y * r21 + z * r31
        f[b + 2] = x * r12 + y * r22 + z * r32
        f[b + 3] = x * r13 + y * r23 + z * r33
      end
    end
  end
  for b = 0, 9, 3 do
    local p, q, s = k[b + 1], k[b + 2], k[b + 3]
    for j = 1, 12 do
      local x, y, z = p[j], q[j], s[j]
      if x ~= 0 or y ~= 0 or z ~= 0 then
        p[j] = x * r11 + y * r21 + z * r31
        q[j] = x * r12 + y * r22 + z * r32
        s[j] = x * r13 + y * r23 + z * r33
      end
    end
  end
  return k
end

function B.vec_global(f, R)
  local g = {}
  for b = 0, 9, 3 do
    for j = 1, 3 do g[b + j] = f[b + 1] * R[1][j] + f[b + 2] * R[2][j] + f[b + 3] * R[3][j] end
  end
  return g
end
function B.vec_local(g, R)
  local f = {}
  for b = 0, 9, 3 do
    for i = 1, 3 do f[b + i] = R[i][1] * g[b + 1] + R[i][2] * g[b + 2] + R[i][3] * g[b + 3] end
  end
  return f
end

-- ------------------------------------------------------------------ cargas
-- Cargas ya en ejes locales, medidas desde el extremo flexible i:
--   { t="w", a, b, q1={3}, q2={3} }   { t="P", a, p={3} }   { t="M", a, m={3} }
-- Suma a f (cargas nodales equivalentes) una puntual P en a
local function puntual(f, p, a, L, f3, f2)
  local s = a / L
  f[1] = f[1] + p[1] * (1 - s); f[7] = f[7] + p[1] * s
  for q = 1, 2 do
    local v = q == 1 and p[2] or p[3]
    if v ~= 0 then
      local ph, g, sg = q == 1 and f3 or f2, q == 1 and G3 or G2, q == 1 and 1 or -1
      local d = v / (1 + ph)
      local s2, s3 = s * s, s * s * s
      f[g[1]] = f[g[1]] + d * (1 - 3 * s2 + 2 * s3 + ph * (1 - s))
      f[g[3]] = f[g[3]] + d * (3 * s2 - 2 * s3 + ph * s)
      f[g[2]] = f[g[2]] + sg * d * L * (s - 2 * s2 + s3 + ph / 2 * (s - s2))
      f[g[4]] = f[g[4]] + sg * d * L * (s3 - s2 - ph / 2 * (s - s2))
    end
  end
end
local function par(f, m, a, L, f3, f2)
  local s = a / L
  f[4] = f[4] + m[1] * (1 - s); f[10] = f[10] + m[1] * s
  for q = 1, 2 do
    local v = q == 1 and m[3] or m[2]
    if v ~= 0 then
      local ph, g, sg = q == 1 and f3 or f2, q == 1 and G3 or G2, q == 1 and 1 or -1
      local d = v / (1 + ph)
      local s2 = s * s
      f[g[1]] = f[g[1]] + sg * d * 6 / L * (s2 - s)
      f[g[3]] = f[g[3]] - sg * d * 6 / L * (s2 - s)
      f[g[2]] = f[g[2]] + d * (1 - 4 * s + 3 * s2 + ph * (1 - s))
      f[g[4]] = f[g[4]] + d * (3 * s2 - 2 * s + ph * s)
    end
  end
end

local GP, GW = { -sqrt(0.6), 0, sqrt(0.6) }, { 5 / 9, 8 / 9, 5 / 9 }
function B.nodales(cargas, p, L, cercha)
  local f = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
  local f3 = phi(p.E * p.I3, p.As2 and p.G * p.As2, L)
  local f2 = phi(p.E * p.I2, p.As3 and p.G * p.As3, L)
  for q = 1, #cargas do
    local c = cargas[q]
    if c.t == "P" then
      if cercha then
        local s = c.a / L
        for d = 1, 3 do f[d] = f[d] + c.p[d] * (1 - s); f[d + 6] = f[d + 6] + c.p[d] * s end
      else puntual(f, c.p, c.a, L, f3, f2) end
    elseif c.t == "M" then
      if not cercha then par(f, c.m, c.a, L, f3, f2) end
    else
      local h, m = (c.b - c.a) / 2, (c.a + c.b) / 2
      for g = 1, 3 do
        local x, w = m + h * GP[g], GW[g] * h
        local r = (x - c.a) / (2 * h)
        local P = {}
        for d = 1, 3 do P[d] = w * (c.q1[d] + (c.q2[d] - c.q1[d]) * r) end
        if cercha then
          local s = x / L
          for d = 1, 3 do f[d] = f[d] + P[d] * (1 - s); f[d + 6] = f[d + 6] + P[d] * s end
        else puntual(f, P, x, L, f3, f2) end
      end
    end
  end
  return f
end

-- Esfuerzos en x (0..L flexible): fe = fuerzas de extremo locales (12). -> N, V2, V3, T, M2, M3
function B.esfuerzos(fe, cargas, x, izq)
  local fx, fy, fz, mx = fe[1], fe[2], fe[3], fe[4]
  local my, mz = fe[5] + fe[3] * x, fe[6] - fe[2] * x      -- momentos de lo que queda a la izquierda, en x
  local tol = izq and -1e-9 or 1e-9
  for q = 1, #cargas do
    local c = cargas[q]
    if c.t == "w" then
      if x > c.a then
        local e = x < c.b and x or c.b
        local l, r = e - c.a, (e - c.a) / (c.b - c.a)
        for d = 1, 3 do
          local q1 = c.q1[d]
          local q2 = q1 + (c.q2[d] - q1) * r
          local R = (q1 + q2) / 2 * l
          if d == 1 then fx = fx + R
          else
            local mom = R * (x - e) + (2 * q1 + q2) / 6 * l * l        -- R por su brazo a x
            if d == 2 then fy = fy + R; mz = mz - mom else fz = fz + R; my = my + mom end
          end
        end
      end
    elseif c.a <= x + tol then
      if c.t == "P" then
        fx, fy, fz = fx + c.p[1], fy + c.p[2], fz + c.p[3]
        mz = mz - c.p[2] * (x - c.a); my = my + c.p[3] * (x - c.a)
      else mx, my, mz = mx + c.m[1], my + c.m[2], mz + c.m[3] end
    end
  end
  return -fx, fy, fz, -mx, my, -mz
end

return B
