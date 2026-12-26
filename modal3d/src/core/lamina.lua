-- core/lamina.lua - Lamina plana de cuatro nudos (24 GDL).
-- Membrana: Q4 con modos incompatibles (QM6) y giro normal ligado a la rotacion del plano.
-- Flexion: Mindlin con cortante interpolado (MITC4).
-- Ejes locales: 3 = normal; en laminas verticales 2 = +Z global (1 horizontal); en horizontales 1 = +X.
-- GDL por nudo: u1 u2 u3 r1 r2 r3.
local M = {}
local sqrt, abs = math.sqrt, math.abs

local function cruz(a, b)
  return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end
local function uni(a)
  local m = sqrt(a[1] * a[1] + a[2] * a[2] + a[3] * a[3])
  if m < 1e-12 then return nil end
  return { a[1] / m, a[2] / m, a[3] / m }
end

-- p = 4 puntos {x,y,z}. Devuelve R (filas 1,2,3), xy locales {x1,y1,..}, area, centro, alabeo
function M.ejes(p)
  local d1 = { p[3][1] - p[1][1], p[3][2] - p[1][2], p[3][3] - p[1][3] }
  local d2 = { p[4][1] - p[2][1], p[4][2] - p[2][2], p[4][3] - p[2][3] }
  local n = uni(cruz(d1, d2))
  if not n then return nil end
  local e1
  if abs(n[3]) > 0.999 then e1 = uni({ 1 - n[1] * n[1], -n[1] * n[2], -n[1] * n[3] })
  else e1 = uni(cruz({ 0, 0, 1 }, n)) end
  local e2 = cruz(n, e1)
  local c = { 0, 0, 0 }
  for i = 1, 4 do for d = 1, 3 do c[d] = c[d] + p[i][d] / 4 end end
  local xy, alab = {}, 0
  for i = 1, 4 do
    local a, b, h = 0, 0, 0
    for d = 1, 3 do
      local q = p[i][d] - c[d]
      a, b, h = a + q * e1[d], b + q * e2[d], h + q * n[d]
    end
    xy[2 * i - 1], xy[2 * i] = a, b
    if abs(h) > alab then alab = abs(h) end
  end
  local area = 0.5 * abs((xy[5] - xy[1]) * (xy[8] - xy[4]) - (xy[7] - xy[3]) * (xy[6] - xy[2]))
  return { e1, e2, n }, xy, area, c, alab
end

local XI, ETA = { -1, 1, 1, -1 }, { -1, -1, 1, 1 }
local GG = 1 / sqrt(3)

-- derivadas de las funciones de forma en (r, s): N, Nx, Ny, det, inversa del jacobiano
local function forma(xy, r, s)
  local N, a, b, c, d, dr, ds = {}, 0, 0, 0, 0, {}, {}
  for i = 1, 4 do
    N[i] = (1 + XI[i] * r) * (1 + ETA[i] * s) / 4
    dr[i], ds[i] = XI[i] * (1 + ETA[i] * s) / 4, ETA[i] * (1 + XI[i] * r) / 4
    a, b = a + dr[i] * xy[2 * i - 1], b + dr[i] * xy[2 * i]
    c, d = c + ds[i] * xy[2 * i - 1], d + ds[i] * xy[2 * i]
  end
  local det = a * d - b * c
  local Nx, Ny = {}, {}
  for i = 1, 4 do
    Nx[i] = (d * dr[i] - b * ds[i]) / det
    Ny[i] = (a * ds[i] - c * dr[i]) / det
  end
  return N, Nx, Ny, det, a, b, c, d
end

-- cortante MITC4 en (r, s): dos filas de 12 (w, r1, r2 por nudo). g = grad w + giro (gx = w,x + r2; gy = w,y - r1)
local function b_cortante(xy, r, s, a, b, c, d, det)
  -- en los puntos medios de los lados: g_rs (derivada natural)
  local function lado(i, j)      -- (w_j - w_i)/2 + media de giros por la tangente/2
    local f = {}
    for k = 1, 12 do f[k] = 0 end
    local tx, ty = (xy[2 * j - 1] - xy[2 * i - 1]) / 2, (xy[2 * j] - xy[2 * i]) / 2
    f[3 * i - 2], f[3 * j - 2] = -0.5, 0.5
    f[3 * i - 1], f[3 * j - 1] = -ty / 2, -ty / 2
    f[3 * i], f[3 * j] = tx / 2, tx / 2
    return f
  end
  local A, C, D_, B_ = lado(1, 2), lado(4, 3), lado(2, 3), lado(1, 4)
  local gx, gy = {}, {}
  for k = 1, 12 do
    local gr = (1 - s) / 2 * A[k] + (1 + s) / 2 * C[k]
    local gs = (1 - r) / 2 * B_[k] + (1 + r) / 2 * D_[k]
    gx[k] = (d * gr - b * gs) / det
    gy[k] = (a * gs - c * gr) / det
  end
  return gx, gy
end

-- Rigidez local 24x24. p = { E, nu, t, tf (espesor de flexion, opcional) }
-- Devuelve tambien Kai (para esfuerzos): los modos internos a = -Q u
function M.k_local(p, xy)
  local E, nu, t, tb = p.E, p.nu, p.t, p.tf or p.t
  local G = E / (2 * (1 + nu))
  local cm = E * t / (1 - nu * nu)
  local m33 = G * t
  local cb = E * tb ^ 3 / (12 * (1 - nu * nu))
  local b33 = G * tb ^ 3 / 12
  local ks = 5 / 6 * G * tb
  local K = {}
  for i = 1, 24 do local f = {}; for j = 1, 24 do f[j] = 0 end; K[i] = f end
  local Kua, Kaa = {}, {}
  for i = 1, 12 do Kua[i] = { 0, 0, 0, 0 } end          -- 1-8: u, v; 9-12: giro normal
  for i = 1, 4 do Kaa[i] = { 0, 0, 0, 0 } end
  local _, _, _, det0, a0, b0, c0, d0 = forma(xy, 0, 0)
  for gi = 1, 4 do
    local r, s = XI[gi] * GG, ETA[gi] * GG
    local N, Nx, Ny, det, a, b, c, d = forma(xy, r, s)
    -- membrana
    for i = 1, 4 do
      for j = 1, 4 do
        local xx, yy, xy_, yx = Nx[i] * Nx[j] * det, Ny[i] * Ny[j] * det, Nx[i] * Ny[j] * det, Ny[i] * Nx[j] * det
        local p1, q1 = 6 * i - 5, 6 * j - 5
        K[p1][q1] = K[p1][q1] + cm * xx + m33 * yy
        K[p1 + 1][q1 + 1] = K[p1 + 1][q1 + 1] + cm * yy + m33 * xx
        K[p1][q1 + 1] = K[p1][q1 + 1] + cm * nu * xy_ + m33 * yx
        K[p1 + 1][q1] = K[p1 + 1][q1] + cm * nu * yx + m33 * xy_
        -- flexion: kx = r2,x ; ky = -r1,y ; kxy = r2,y - r1,x
        local r1, r2, s1, s2 = p1 + 3, p1 + 4, q1 + 3, q1 + 4
        K[r2][s2] = K[r2][s2] + cb * xx + b33 * yy
        K[r1][s1] = K[r1][s1] + cb * yy + b33 * xx
        K[r2][s1] = K[r2][s1] - cb * nu * xy_ - b33 * yx
        K[r1][s2] = K[r1][s2] - cb * nu * yx - b33 * xy_
      end
    end
    -- modos incompatibles P1 = 1-r^2, P2 = 1-s^2 con el jacobiano del centro
    local e = det0 / det
    local px = { d0 * (-2 * r) / det0 * e, -b0 * (-2 * s) / det0 * e }
    local py = { -c0 * (-2 * r) / det0 * e, a0 * (-2 * s) / det0 * e }
    for q = 1, 2 do
      for i = 1, 4 do
        local u, v = 2 * i - 1, 2 * i
        Kua[u][2 * q - 1] = Kua[u][2 * q - 1] + (cm * Nx[i] * px[q] + m33 * Ny[i] * py[q]) * det
        Kua[u][2 * q] = Kua[u][2 * q] + (cm * nu * Nx[i] * py[q] + m33 * Ny[i] * px[q]) * det
        Kua[v][2 * q - 1] = Kua[v][2 * q - 1] + (cm * nu * Ny[i] * px[q] + m33 * Nx[i] * py[q]) * det
        Kua[v][2 * q] = Kua[v][2 * q] + (cm * Ny[i] * py[q] + m33 * Nx[i] * px[q]) * det
      end
      for h = 1, 2 do
        Kaa[2 * q - 1][2 * h - 1] = Kaa[2 * q - 1][2 * h - 1] + (cm * px[q] * px[h] + m33 * py[q] * py[h]) * det
        Kaa[2 * q][2 * h] = Kaa[2 * q][2 * h] + (cm * py[q] * py[h] + m33 * px[q] * px[h]) * det
        Kaa[2 * q - 1][2 * h] = Kaa[2 * q - 1][2 * h] + (cm * nu * px[q] * py[h] + m33 * py[q] * px[h]) * det
        Kaa[2 * q][2 * h - 1] = Kaa[2 * q][2 * h - 1] + (cm * nu * py[q] * px[h] + m33 * px[q] * py[h]) * det
      end
    end
    -- giro normal: r3 - (v,x - u,y)/2, contando tambien los modos incompatibles
    local ga = { py[1] / 2, -px[1] / 2, py[2] / 2, -px[2] / 2 }
    local g = {}
    for i = 1, 4 do g[3 * i - 2], g[3 * i - 1], g[3 * i] = Ny[i] / 2, -Nx[i] / 2, N[i] end
    local gd = m33 * det
    for i = 1, 12 do
      local pi_ = 6 * math.floor((i - 1) / 3) + ((i - 1) % 3 == 2 and 6 or (i - 1) % 3 + 1)
      for j = 1, 12 do
        local pj = 6 * math.floor((j - 1) / 3) + ((j - 1) % 3 == 2 and 6 or (j - 1) % 3 + 1)
        K[pi_][pj] = K[pi_][pj] + gd * g[i] * g[j]
      end
      local q = (i - 1) % 3 == 2 and 8 + i / 3 or 2 * math.floor((i - 1) / 3) + (i - 1) % 3 + 1
      for h = 1, 4 do Kua[q][h] = Kua[q][h] + gd * g[i] * ga[h] end
    end
    for i = 1, 4 do for j = 1, 4 do Kaa[i][j] = Kaa[i][j] + gd * ga[i] * ga[j] end end
    -- cortante
    local gx, gy = b_cortante(xy, r, s, a, b, c, d, det)
    for i = 1, 12 do
      local pi_ = 6 * math.floor((i - 1) / 3) + 3 + (i - 1) % 3
      for j = 1, 12 do
        local pj = 6 * math.floor((j - 1) / 3) + 3 + (j - 1) % 3
        K[pi_][pj] = K[pi_][pj] + ks * det * (gx[i] * gx[j] + gy[i] * gy[j])
      end
    end
  end
  -- condensar los modos internos
  local Ki = require("core.matriz").inversa(Kaa)
  local Q = {}
  for i = 1, 4 do
    local f = {}
    for j = 1, 12 do
      local s = 0
      for k = 1, 4 do s = s + Ki[i][k] * Kua[j][k] end
      f[j] = s
    end
    Q[i] = f
  end
  local pos = { 1, 2, 7, 8, 13, 14, 19, 20, 6, 12, 18, 24 }
  for i = 1, 12 do
    for j = 1, 12 do
      local s = 0
      for k = 1, 4 do s = s + Kua[i][k] * Q[k][j] end
      K[pos[i]][pos[j]] = K[pos[i]][pos[j]] - s
    end
  end
  return K, Q
end

function M.girar(k, R)
  local G = {}
  for i = 1, 24 do
    local f, o = {}, k[i]
    for b = 0, 21, 3 do
      local x, y, z = o[b + 1], o[b + 2], o[b + 3]
      for j = 1, 3 do f[b + j] = x * R[1][j] + y * R[2][j] + z * R[3][j] end
    end
    G[i] = f
  end
  local S = {}
  for b = 0, 21, 3 do
    local p, q, r = G[b + 1], G[b + 2], G[b + 3]
    for i = 1, 3 do
      local f, a, c, d = {}, R[1][i], R[2][i], R[3][i]
      for j = 1, 24 do f[j] = a * p[j] + c * q[j] + d * r[j] end
      S[b + i] = f
    end
  end
  return S
end

-- Esfuerzos en (r, s) con u local (24): F11 F22 F12 (kN/m, + traccion), M11 M22 M12 (kN·m/m, + tracciona
-- la cara -3), V13 V23. M11 = -D(w,11 + nu w,22) con el signo cambiado a "tracciona la cara -3".
function M.esfuerzos(p, xy, Q, u, r, s)
  local E, nu, t, tb = p.E, p.nu, p.t, p.tf or p.t
  local G = E / (2 * (1 + nu))
  local cm, cb = E * t / (1 - nu * nu), E * tb ^ 3 / (12 * (1 - nu * nu))
  local _, Nx, Ny, det, a, b, c, d = forma(xy, r, s)
  local _, _, _, det0, a0, b0, c0, d0 = forma(xy, 0, 0)
  local ex, ey, gxy, kx, ky, kxy = 0, 0, 0, 0, 0, 0
  for i = 1, 4 do
    local o = 6 * i - 6
    ex, ey = ex + Nx[i] * u[o + 1], ey + Ny[i] * u[o + 2]
    gxy = gxy + Ny[i] * u[o + 1] + Nx[i] * u[o + 2]
    kx, ky = kx + Nx[i] * u[o + 5], ky - Ny[i] * u[o + 4]
    kxy = kxy + Ny[i] * u[o + 5] - Nx[i] * u[o + 4]
  end
  local al = {}
  for k = 1, 4 do
    local z = 0
    for i = 1, 4 do z = z - Q[k][2 * i - 1] * u[6 * i - 5] - Q[k][2 * i] * u[6 * i - 4] - Q[k][8 + i] * u[6 * i] end
    al[k] = z
  end
  local px = { -2 * r * d0 / det, 2 * s * b0 / det }
  local py = { 2 * r * c0 / det, -2 * s * a0 / det }
  for q = 1, 2 do
    ex, ey = ex + px[q] * al[2 * q - 1], ey + py[q] * al[2 * q]
    gxy = gxy + py[q] * al[2 * q - 1] + px[q] * al[2 * q]
  end
  local gx, gy = b_cortante(xy, r, s, a, b, c, d, det)
  local v1, v2 = 0, 0
  for i = 1, 12 do
    local x = u[6 * math.floor((i - 1) / 3) + 3 + (i - 1) % 3]
    v1, v2 = v1 + gx[i] * x, v2 + gy[i] * x
  end
  local ks = 5 / 6 * G * tb
  return { cm * (ex + nu * ey), cm * (ey + nu * ex), G * t * gxy,
           -cb * (kx + nu * ky), -cb * (ky + nu * kx), -G * tb ^ 3 / 12 * kxy, ks * v1, ks * v2 }
end

return M
