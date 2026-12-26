-- core/analisis.lua - Analisis estatico 3D: numeracion, diafragmas, ensamble, casos y esfuerzos.
-- Unidades: kN, m, t (masa), s. El modelo se describe en docs/arquitectura.md.
--   A.preparar(m) -> an | nil, err        numera, reparte cargas y masas
--   A.rigidez(an, op, paso) -> true | nil, err     op = { N = {axial por barra}, cuerda = bool } para P-Delta
--   A.resolver(m, paso) -> an | nil, err  todo lo estatico (con P-Delta si m.pd.on)
--   A.estado(an, caso | {f1, f2, ...}) -> est    caso o combinacion {factor por caso}
--   A.desp(an, est, n) -> {ux, uy, uz, rx, ry, rz}
--   A.barra(an, est, e) -> { fe, cargas, L, bi, bj }   A.esf(rb, x) -> N, V2, V3, T, M2, M3  (x flexible)
--   A.lamina(an, est, l, r, s) -> F11.. V23
--   A.reacciones(an, est) -> { [n] = {fx, fy, fz, mx, my, mz} }
-- err = { msg = "...", nudo = n, barra = e }
local P = require("core.perfil")
local B = require("core.barra")
local LM = require("core.lamina")
local A = { G = 9.81 }

local abs, sqrt, floor = math.abs, math.sqrt, math.floor
local NGDL = { "ux", "uy", "uz", "rx", "ry", "rz" }
A.NGDL = NGDL

-- GDL que no existen en cada tipo de modelo
local FUERA = { ["3D"] = {}, XZ = { [2] = true, [4] = true, [6] = true }, XY = { [1] = true, [2] = true, [6] = true } }

-- ------------------------------------------------------------ secciones
-- Propiedades de una seccion. h a lo largo del eje 2, b a lo largo del 3.
function A.seccion(s)
  local f, b, h, tf, tw = s.forma, s.b, s.h, s.tf, s.tw
  if f == "rect" then
    local x, y = math.max(b, h), math.min(b, h)
    local J = x * y ^ 3 * (1 / 3 - 0.21 * y / x * (1 - y ^ 4 / (12 * x ^ 4)))
    return { A = b * h, I3 = b * h ^ 3 / 12, I2 = h * b ^ 3 / 12, J = J, As2 = b * h * 5 / 6, As3 = b * h * 5 / 6 }
  elseif f == "circ" then
    local r = h / 2
    local a, i = math.pi * r * r, math.pi * r ^ 4 / 4
    return { A = a, I3 = i, I2 = i, J = 2 * i, As2 = 0.9 * a, As3 = 0.9 * a }
  elseif f == "tubo" then
    local r, q = h / 2, h / 2 - tw
    local a, i = math.pi * (r * r - q * q), math.pi * (r ^ 4 - q ^ 4) / 4
    return { A = a, I3 = i, I2 = i, J = 2 * i, As2 = a / 2, As3 = a / 2 }
  elseif f == "cajon" then
    local bi, hi = b - 2 * tw, h - 2 * tf
    local bm, hm = b - tw, h - tf
    return { A = b * h - bi * hi, I3 = (b * h ^ 3 - bi * hi ^ 3) / 12, I2 = (h * b ^ 3 - hi * bi ^ 3) / 12,
             J = 2 * bm * bm * hm * hm / (bm / tf + hm / tw), As2 = 2 * h * tw, As3 = 2 * b * tf }
  elseif f == "I" then
    local hi = h - 2 * tf
    return { A = 2 * b * tf + hi * tw, I3 = (b * h ^ 3 - (b - tw) * hi ^ 3) / 12,
             I2 = (2 * tf * b ^ 3 + hi * tw ^ 3) / 12, J = (2 * b * tf ^ 3 + (h - tf) * tw ^ 3) / 3,
             As2 = h * tw, As3 = 5 / 3 * b * tf }
  end
  return { A = s.A, I3 = s.I3, I2 = s.I2, J = s.J, As2 = s.As2, As3 = s.As3 }
end

local function err(msg, t)
  t = t or {}
  t.msg = msg
  return nil, t
end

-- ---------------------------------------------------------- preparacion
local function propiedades(m, an)
  local s = {}
  for i = 1, #m.secs do
    local o = A.seccion(m.secs[i])
    local mt = m.mats[m.secs[i].mat]
    if not mt then return err("La sección " .. m.secs[i].nom .. " no tiene material") end
    if not (mt.E > 0) or mt.nu <= -1 or mt.nu > 0.5 then return err("Material " .. mt.nom .. ": revise E y ν") end
    if not (o.A and o.A > 0 and o.I3 >= 0 and o.I2 >= 0 and o.J >= 0) then
      return err("Sección " .. m.secs[i].nom .. ": dimensiones no válidas")
    end
    o.E, o.G, o.pe = mt.E, mt.E / (2 * (1 + mt.nu)), mt.g
    if m.sin_cortante then o.As2, o.As3 = nil, nil end
    s[i] = o
  end
  an.secs = s
  return true
end

local EJES = { X = { 1, 0, 0 }, Y = { 0, 1, 0 }, Z = { 0, 0, 1 }, G = { 0, 0, -1 } }
-- vector unitario de la carga en ejes locales de la barra
local function direccion(d, R)
  local g = EJES[d]
  if not g then local v = { 0, 0, 0 }; v[tonumber(d)] = 1; return v end
  return { R[1][1] * g[1] + R[1][2] * g[2] + R[1][3] * g[3], R[2][1] * g[1] + R[2][2] * g[2] + R[2][3] * g[3],
           R[3][1] * g[1] + R[3][2] * g[2] + R[3][3] * g[3] }
end
local function esc(v, k) return { v[1] * k, v[2] * k, v[3] * k } end

-- Agrega una carga local a la barra b en el caso c. Lo que cae en un brazo rigido va directo al nudo.
local function carga_barra(b, c, q)
  local g = b.cg[c]
  if not g then g = { lis = {}, rig = nil }; b.cg[c] = g end
  local L, x0, x1 = b.L, b.bi, b.L - b.bj
  local function al_nudo(a, p, m)       -- fuerza p y momento m en a, dentro de un brazo
    g.rig = g.rig or { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
    local o, d = 0, a
    if a > x0 + 1e-9 then o, d = 6, a - L end
    local r = g.rig
    for i = 1, 3 do r[o + i] = r[o + i] + p[i]; if m then r[o + 3 + i] = r[o + 3 + i] + m[i] end end
    r[o + 5] = r[o + 5] - p[3] * d; r[o + 6] = r[o + 6] + p[2] * d
  end
  if q.t == "w" then
    local function val(x)
      local r, v = (q.b > q.a) and (x - q.a) / (q.b - q.a) or 0, {}
      for i = 1, 3 do v[i] = q.q1[i] + (q.q2[i] - q.q1[i]) * r end
      return v
    end
    local function rigido(a, e)
      if e <= a + 1e-9 then return end
      local u, v, l = val(a), val(e), e - a
      for i = 1, 3 do                    -- resultante exacta por componente, en su centroide
        local R = (u[i] + v[i]) / 2 * l
        if R ~= 0 then
          local z = { 0, 0, 0 }; z[i] = R
          al_nudo(a + l * (u[i] + 2 * v[i]) / (3 * (u[i] + v[i])), z)
        end
      end
    end
    rigido(math.max(q.a, 0), math.min(q.b, x0))
    rigido(math.max(q.a, x1), math.min(q.b, L))
    local a, e = math.max(q.a, x0), math.min(q.b, x1)
    if e > a + 1e-9 then
      g.lis[#g.lis + 1] = { t = "w", a = a - x0, b = e - x0, q1 = val(a), q2 = val(e) }
    end
  elseif q.a <= x0 and x0 > 0 or q.a >= x1 and b.bj > 0 then
    if q.t == "P" then al_nudo(q.a, q.p) else al_nudo(q.a, { 0, 0, 0 }, q.m) end
  elseif q.t == "P" then g.lis[#g.lis + 1] = { t = "P", a = q.a - x0, p = q.p }
  else g.lis[#g.lis + 1] = { t = "M", a = q.a - x0, m = q.m } end
end

-- Barras que cubren el lado p-q: { {b, s0, s1, sentido} } en distancia desde p
local function barras_lado(an, p, q)
  local dx, dy, dz = q[1] - p[1], q[2] - p[2], q[3] - p[3]
  local L = sqrt(dx * dx + dy * dy + dz * dz)
  dx, dy, dz = dx / L, dy / L, dz / L
  local function pos(n)
    local x, y, z = n[1] - p[1], n[2] - p[2], n[3] - p[3]
    local s = x * dx + y * dy + z * dz
    local e = abs(x - s * dx) + abs(y - s * dy) + abs(z - s * dz)
    if e < 1e-3 then return s end
  end
  local r, cub = {}, 0
  for i = 1, #an.barras do
    local b = an.barras[i]
    local a = pos(an.m.nudos[b.i])
    local c = a and pos(an.m.nudos[b.j])
    if c then
      local s0, s1 = math.max(0, math.min(a, c)), math.min(L, math.max(a, c))
      if s1 > s0 + 1e-6 then r[#r + 1] = { b, a, c, s0, s1 }; cub = cub + s1 - s0 end
    end
  end
  return r, L, cub > L - 1e-3
end

-- Reparte q (por area, sentido local dl) de una losa a las barras de sus lados.
-- modo "2" = dos sentidos (45 grados), "1x"/"1y" = un sentido (las barras paralelas a ese eje no reciben)
local function repartir(an, l, c, q, g)
  local m, pts = an.m, l.p
  local lados = {}
  for k = 1, 4 do
    local r, L, ok = barras_lado(an, pts[k], pts[k % 4 + 1])
    lados[k] = { r, L, ok }
  end
  local rect = abs(l.area - lados[1][2] * lados[2][2]) < 1e-3 * l.area
    and abs(lados[1][2] - lados[3][2]) < 1e-3 * lados[1][2]
  local carga = {}
  if rect then
    local a, b = lados[1][2], lados[2][2]
    local modo, d1 = m.laminas[l.id].rep or "2", abs(pts[2][1] - pts[1][1]) / a > 0.7
    local solo = modo ~= "2" and (((modo == "1x") == d1) and 1 or 2)      -- lados que reciben (1-3 o 2-4)
    for k = 1, 4 do
      local par_, L, o = (k - 1) % 2 + 1, a, b
      if par_ == 2 then L, o = b, a end
      if solo then carga[k] = solo ~= par_ and { 0, o / 2, L, o / 2 } or {}
      elseif L <= o then carga[k] = { 0, 0, L / 2, L / 2, L, 0 }
      else carga[k] = { 0, 0, o / 2, o / 2, L - o / 2, o / 2, L, 0 } end
    end
  else
    local per = 0
    for k = 1, 4 do per = per + lados[k][2] end
    for k = 1, 4 do carga[k] = { 0, l.area / per, lados[k][2], l.area / per } end
  end
  for k = 1, 4 do
    local cr, ld = carga[k], lados[k]
    if #cr > 0 then
      local function en(s)
        for i = 1, #cr - 3, 2 do
          if s <= cr[i + 2] + 1e-9 then return cr[i + 1] + (cr[i + 3] - cr[i + 1]) * (s - cr[i]) / (cr[i + 2] - cr[i]) end
        end
        return cr[#cr]
      end
      if ld[3] then
        for i = 1, #ld[1] do
          local t = ld[1][i]
          local b, a0, a1 = t[1], t[2], t[3]
          local d = { b.R[1][1] * g[1] + b.R[1][2] * g[2] + b.R[1][3] * g[3],
            b.R[2][1] * g[1] + b.R[2][2] * g[2] + b.R[2][3] * g[3], b.R[3][1] * g[1] + b.R[3][2] * g[2] + b.R[3][3] * g[3] }
          local cor = { t[4], t[5] }
          for z = 3, #cr - 3, 2 do if cr[z] > t[4] + 1e-6 and cr[z] < t[5] - 1e-6 then cor[#cor + 1] = cr[z] end end
          table.sort(cor)
          for z = 1, #cor - 1 do
            local s0, s1 = cor[z], cor[z + 1]
            local w0, w1 = q * en(s0), q * en(s1)
            local x0, x1 = abs(s0 - a0), abs(s1 - a0)
            if a1 < a0 then x0, x1, w0, w1 = x1, x0, w1, w0 end
            carga_barra(b, c, { t = "w", a = x0, b = x1, q1 = esc(d, w0), q2 = esc(d, w1) })
          end
        end
      else                               -- lado sin barras: a los dos nudos
        local R = 0
        for i = 1, #cr - 3, 2 do R = R + (cr[i + 1] + cr[i + 3]) / 2 * (cr[i + 2] - cr[i]) end
        for z = 0, 1 do
          local n = l.n[(k - 1 + z) % 4 + 1]
          local f = an.fn[c][n] or { 0, 0, 0, 0, 0, 0 }
          for i = 1, 3 do f[i] = f[i] + q * R / 2 * g[i] end
          an.fn[c][n] = f
        end
      end
    end
  end
end

-- masa: M, centroide y su inercia propia, sobre los nudos ns con pesos ws
local function masa(an, M, x, y, I, ns, ws)
  if M == 0 then return end
  local d = an.dn[ns[1]]
  for i = 2, #ns do if an.dn[ns[i]] ~= d then d = nil end end
  an.masa_tot = an.masa_tot + M
  if d then
    local q = an.dia[d].lis
    q[#q + 1] = { M, x, y, I }
    return
  end
  for i = 1, #ns do
    local n, e = ns[i], M * ws[i]
    d = an.dn[n]
    if d then local q = an.dia[d].lis; q[#q + 1] = { e, an.m.nudos[n][1], an.m.nudos[n][2], 0 }
    else an.mn[n] = (an.mn[n] or 0) + e end
  end
end

function A.preparar(m)
  if #m.nudos == 0 or (#m.barras == 0 and #m.laminas == 0) then return err("No hay estructura que analizar") end
  m.tipo = m.tipo or "3D"
  local an = { m = m, barras = {}, laminas = {}, fn = {}, mn = {}, masa_tot = 0, dia = {}, dn = {} }
  local ok, e = propiedades(m, an)
  if not ok then return nil, e end
  local nc, usado, fuera = #m.casos, {}, FUERA[m.tipo or "3D"]
  for c = 1, nc do an.fn[c] = {} end
  -- barras
  for i = 1, #m.barras do
    local o = m.barras[i]
    local s = an.secs[o.s or 1]
    if not s then return err("La barra " .. i .. " no tiene sección", { barra = i }) end
    local L, R = B.ejes(m.nudos[o.i], m.nudos[o.j], o.ang)
    if L == 0 then return err("La barra " .. i .. " tiene longitud cero", { barra = i }) end
    local bi, bj = o.bi or 0, o.bj or 0
    if o.cer then bi, bj = 0, 0 end
    if bi < 0 or bj < 0 or bi + bj > 0.9 * L then return err("Brazos rígidos demasiado largos en la barra " .. i, { barra = i }) end
    local lib = {}
    if o.ri and not o.cer then lib[1], lib[2] = 6, 5 end
    if o.rj and not o.cer then lib[#lib + 1] = 12; lib[#lib + 1] = 11 end
    an.barras[i] = { id = i, i = o.i, j = o.j, L = L, R = R, bi = bi, bj = bj, Lf = L - bi - bj, p = s,
                     cer = o.cer, lib = lib, cg = {} }
    usado[o.i], usado[o.j] = true, true
  end
  -- laminas
  for i = 1, #m.laminas do
    local o = m.laminas[i]
    local esp = m.esps[o.e or 1]
    local mt = m.mats[esp.mat]
    local p = {}
    for k = 1, 4 do p[k] = m.nudos[o.n[k]] end
    local R, xy, area, c, al = LM.ejes(p)
    if not R or area < 1e-6 then return err("La lámina " .. i .. " no tiene área", { lamina = i }) end
    if al > 0.05 * sqrt(area) then return err("Los nudos de la lámina " .. i .. " no están en un plano", { lamina = i }) end
    an.laminas[i] = { id = i, n = o.n, p = p, R = R, xy = xy, area = area, c = c, mem = o.mem, pe = mt.g,
                      pr = { E = mt.E, nu = mt.nu, t = esp.t, tf = esp.tf } }
    if not o.mem then for k = 1, 4 do usado[o.n[k]] = true end end
  end
  an.usado = usado
  -- portico plano con pisos rigidos: todos los nudos del piso comparten ux
  if m.tipo == "XZ" then
    an.comp, an.comp_piso = {}, {}
    for q = 1, #m.pisos do
      if m.pisos[q].d then
        for n = 1, #m.nudos do
          local o = m.nudos[n]
          if usado[n] and abs(o[3] - m.pisos[q].z) < 1e-3 and not (o.ap and o.ap[1] == 1) then an.comp[n] = q end
        end
      end
    end
  end
  -- diafragmas rigidos
  if m.tipo == "3D" then
    for q = 1, #m.pisos do
      local ps = m.pisos[q]
      if ps.d then
        local d = { piso = q, z = ps.z, nudos = {}, lis = {} }
        for n = 1, #m.nudos do
          local o = m.nudos[n]
          local a = o.ap
          if usado[n] and abs(o[3] - ps.z) < 1e-3 and not (a and (a[1] == 1 or a[2] == 1 or a[6] == 1)) then
            d.nudos[#d.nudos + 1] = n
          end
        end
        if #d.nudos > 1 then
          an.dia[#an.dia + 1] = d
          for k = 1, #d.nudos do an.dn[d.nudos[k]] = #an.dia end
        end
      end
    end
  end
  -- cargas y masas por caso
  local fm = m.masa or {}
  for c = 1, nc do
    local pp, km = m.casos[c].pp or 0, (fm[c] or 0) / A.G
    if pp ~= 0 then
      for i = 1, #an.barras do
        local b = an.barras[i]
        local w = b.p.pe * b.p.A * pp
        if w ~= 0 then
          local d = direccion("G", b.R)
          carga_barra(b, c, { t = "w", a = 0, b = b.L, q1 = esc(d, w), q2 = esc(d, w) })
          local a, e = m.nudos[b.i], m.nudos[b.j]
          local h2 = (a[1] - e[1]) ^ 2 + (a[2] - e[2]) ^ 2
          masa(an, w * b.L * km, (a[1] + e[1]) / 2, (a[2] + e[2]) / 2, w * b.L * km * h2 / 12, { b.i, b.j }, { 0.5, 0.5 })
        end
      end
    end
    local function losa(l, q, dir, qz)              -- q por area; qz = gradiente hidrostatico {z0}
      local g = dir == "N" and l.R[3] or EJES[dir]
      if l.mem and not qz then repartir(an, l, c, q, g)
      else
        -- presion en cada nudo; reparto consistente aproximado con 2x2 puntos
        local v = {}
        for k = 1, 4 do v[k] = qz and q * math.max(0, qz - l.p[k][3]) or q end
        local med = (v[1] + v[2] + v[3] + v[4]) / 4
        for k = 1, 4 do
          local n = l.n[k]
          local f = an.fn[c][n] or { 0, 0, 0, 0, 0, 0 }
          local r = l.area / 36 * (4 * v[k] + 2 * v[k % 4 + 1] + 2 * v[(k + 2) % 4 + 1] + v[(k + 1) % 4 + 1])
          if med == 0 then r = 0 end
          for d = 1, 3 do f[d] = f[d] + r * g[d] end
          an.fn[c][n] = f
        end
      end
      if not qz and km ~= 0 and g[3] < -0.5 then
        local M = -q * g[3] * l.area * km
        local Ix = 0
        for k = 1, 4 do
          local a, e = l.p[k], l.p[k % 4 + 1]
          Ix = Ix + ((a[1] - e[1]) ^ 2 + (a[2] - e[2]) ^ 2) / 24     -- rectangulo: (a^2+b^2)/12
        end
        masa(an, M, l.c[1], l.c[2], M * Ix, l.n, { 0.25, 0.25, 0.25, 0.25 })
      end
    end
    if pp ~= 0 then
      for i = 1, #an.laminas do
        local l = an.laminas[i]
        if l.pe > 0 then losa(l, l.pe * l.pr.t * pp, "G") end
      end
    end
    for i = 1, #m.ca do
      local q = m.ca[i]
      if q.c == c then losa(an.laminas[q.l], q.q, q.dir or "G", q.z0) end
    end
    for i = 1, #m.cb do
      local q = m.cb[i]
      if q.c == c then
        local b = an.barras[q.b]
        local d = direccion(q.dir or "G", b.R)
        local a = math.min(q.a or 0, b.L)
        local e = m.nudos[b.i]
        local f = m.nudos[b.j]
        local function en(x) return e[1] + (f[1] - e[1]) * x / b.L, e[2] + (f[2] - e[2]) * x / b.L end
        local gz = EJES[q.dir or "G"] and EJES[q.dir or "G"][3] or 0
        if q.t == "w" then
          local z = math.min(q.z or b.L, b.L)
          local w1, w2 = q.w1, q.w2 or q.w1
          carga_barra(b, c, { t = "w", a = a, b = z, q1 = esc(d, w1), q2 = esc(d, w2) })
          local R = (w1 + w2) / 2 * (z - a)
          if R * gz < 0 and km ~= 0 then
            local xc = a + (z - a) * (w1 + 2 * w2) / (3 * (w1 + w2))
            local x, y = en(xc)
            local h2 = ((e[1] - f[1]) ^ 2 + (e[2] - f[2]) ^ 2) * ((z - a) / b.L) ^ 2
            masa(an, -R * gz * km, x, y, -R * gz * km * h2 / 12, { b.i, b.j }, { 1 - xc / b.L, xc / b.L })
          end
        elseif q.t == "P" then
          carga_barra(b, c, { t = "P", a = a, p = esc(d, q.w1) })
          if q.w1 * gz < 0 then local x, y = en(a); masa(an, -q.w1 * gz * km, x, y, 0, { b.i, b.j }, { 1 - a / b.L, a / b.L }) end
        else carga_barra(b, c, { t = "M", a = a, m = esc(d, q.w1) }) end
      end
    end
    for i = 1, #m.cn do
      local q = m.cn[i]
      if q.c == c then
        local f = an.fn[c][q.n] or { 0, 0, 0, 0, 0, 0 }
        for d = 1, 6 do f[d] = f[d] + (q.f[d] or 0) end
        an.fn[c][q.n] = f
        if (q.f[3] or 0) < 0 then masa(an, -q.f[3] * km, m.nudos[q.n][1], m.nudos[q.n][2], 0, { q.n }, { 1 }) end
      end
    end
  end
  for n = 1, #m.nudos do
    local e = m.nudos[n].m
    if e and e > 0 then masa(an, e, m.nudos[n][1], m.nudos[n][2], 0, { n }, { 1 }) end
  end
  -- centro de masa e inercia de cada diafragma
  for q = 1, #an.dia do
    local d = an.dia[q]
    local M, x, y = 0, 0, 0
    for k = 1, #d.lis do local t = d.lis[k]; M, x, y = M + t[1], x + t[1] * t[2], y + t[1] * t[3] end
    if M > 0 then x, y = x / M, y / M
    else
      for k = 1, #d.nudos do local n = m.nudos[d.nudos[k]]; x, y = x + n[1] / #d.nudos, y + n[2] / #d.nudos end
    end
    local I = 0
    for k = 1, #d.lis do local t = d.lis[k]; I = I + t[4] + t[1] * ((t[2] - x) ^ 2 + (t[3] - y) ^ 2) end
    d.M, d.I, d.x, d.y = M, I, x, y
  end
  -- numeracion: se prueba el orden por cada eje y se toma el de menor costo
  local mejor
  for _, w in ipairs({ { 3, 1, 2 }, { 3, 2, 1 }, { 1, 2, 3 }, { 2, 1, 3 }, { 1, 3, 2 } }) do
    if not (#an.dia > 0 and w[1] ~= 3) then
      local t = A.numerar(an, w, fuera)
      if t.n == 0 then return err("Todos los nudos están restringidos") end
      if not mejor or t.costo < mejor.costo then mejor = t end
    end
  end
  an.gdl, an.n, an.top, an.gd, an.costo, an.comp_piso = mejor.gdl, mejor.n, mejor.top, mejor.gd, mejor.costo, mejor.ec
  return an
end

-- gdl[n][d] = 0 (fijo) | ecuacion | {ec, coef, ec, coef}
function A.numerar(an, w, fuera)
  local m, ord = an.m, {}
  for n = 1, #m.nudos do if an.usado[n] then ord[#ord + 1] = n end end
  table.sort(ord, function(p, q)
    local a, b = m.nudos[p], m.nudos[q]
    for k = 1, 3 do
      local u, v = a[w[k]], b[w[k]]
      if abs(u - v) > 1e-6 then return u < v end
    end
    return p < q
  end)
  local gdl, ne, falta = {}, 0, {}
  local comp, ec = an.comp or {}, {}
  for q = 1, #an.dia do falta[q] = #an.dia[q].nudos end
  local gd = {}
  for k = 1, #ord do
    local n = ord[k]
    local g, a, dq = {}, m.nudos[n].ap, an.dn[n]
    for d = 1, 6 do
      if fuera[d] or (a and a[d] == 1) then g[d] = 0
      elseif dq and (d <= 2 or d == 6) then g[d] = false
      elseif d == 1 and comp[n] then
        if not ec[comp[n]] then ne = ne + 1; ec[comp[n]] = ne end
        g[d] = ec[comp[n]]
      else ne = ne + 1; g[d] = ne end
    end
    gdl[n] = g
    if dq then
      falta[dq] = falta[dq] - 1
      if falta[dq] == 0 then gd[dq] = { ne + 1, ne + 2, ne + 3 }; ne = ne + 3 end
    end
  end
  for q = 1, #an.dia do
    local d, e = an.dia[q], gd[q]
    for k = 1, #d.nudos do
      local n = d.nudos[k]
      local x, y, g = m.nudos[n][1] - d.x, m.nudos[n][2] - d.y, gdl[n]
      g[1], g[2], g[6] = { e[1], 1, e[3], -y }, { e[2], 1, e[3], x }, e[3]
    end
  end
  local top = {}
  for i = 1, ne do top[i] = i end
  local function une(ns)
    local mi, l = 1 / 0, {}
    for k = 1, #ns do
      for d = 1, 6 do
        local g = gdl[ns[k]][d]
        if type(g) == "table" then l[#l + 1] = g[1]; l[#l + 1] = g[3]
        elseif g > 0 then l[#l + 1] = g end
      end
    end
    for k = 1, #l do if l[k] < mi then mi = l[k] end end
    for k = 1, #l do if mi < top[l[k]] then top[l[k]] = mi end end
  end
  for i = 1, #an.barras do une({ an.barras[i].i, an.barras[i].j }) end
  for i = 1, #an.laminas do if not an.laminas[i].mem then une(an.laminas[i].n) end end
  for n = 1, #m.nudos do if gdl[n] and m.nudos[n].kr then une({ n }) end end
  local costo = 0
  for i = 1, ne do costo = costo + (i - top[i] + 1) ^ 2 end
  return { gdl = gdl, n = ne, top = top, gd = gd, costo = costo, ec = ec }
end

-- lista de {ecuacion, coef} de los GDL de unos nudos
local function lista(an, ns)
  local l, k = {}, 0
  for i = 1, #ns do
    local g = an.gdl[ns[i]]
    for d = 1, 6 do k = k + 1; l[k] = g[d] end
  end
  return l
end

local function ensamblar(K, k, l)
  local c, top, n = K.c, K.top, #l
  for i = 1, n do
    local a, f = l[i], k[i]
    if a ~= 0 then
      if type(a) == "number" then
        for j = 1, n do
          local b = l[j]
          if b ~= 0 then
            local v = f[j]
            if v ~= 0 then
              if type(b) == "number" then
                if a <= b then local z = a - top[b] + 1; c[b][z] = c[b][z] + v end
              else
                for q = 1, 3, 2 do
                  local e = b[q]
                  if a <= e then local z = a - top[e] + 1; c[e][z] = c[e][z] + v * b[q + 1] end
                end
              end
            end
          end
        end
      else
        for j = 1, n do
          local b, v = l[j], f[j]
          if b ~= 0 and v ~= 0 then
            for p = 1, 3, 2 do
              local e1, v1 = a[p], v * a[p + 1]
              if type(b) == "number" then
                if e1 <= b then local z = e1 - top[b] + 1; c[b][z] = c[b][z] + v1 end
              else
                for q = 1, 3, 2 do
                  local e = b[q]
                  if e1 <= e then local z = e1 - top[e] + 1; c[e][z] = c[e][z] + v1 * b[q + 1] end
                end
              end
            end
          end
        end
      end
    end
  end
end

-- Rigidez de una lamina en globales, reutilizando las que son iguales
local function k_lamina(an, l)
  an.kl = an.kl or {}
  local s = { l.pr.t, l.pr.tf or 0, l.pr.E, l.pr.nu }
  for i = 1, 8 do s[#s + 1] = floor(l.xy[i] * 1e5 + 0.5) end
  local cl = table.concat(s, ";")
  local t = an.kl[cl]
  if not t then
    local k, Q = LM.k_local(l.pr, l.xy)
    t = { k = k, Q = Q, g = {} }
    an.kl[cl] = t
  end
  l.Q = t.Q
  local r = {}
  for i = 1, 3 do for j = 1, 3 do r[#r + 1] = floor(l.R[i][j] * 1e6 + 0.5) end end
  r = table.concat(r, ";")
  if not t.g[r] then t.g[r] = LM.girar(t.k, l.R) end
  return t.g[r], t.k
end
A.k_lamina = k_lamina

function A.k_barra(an, b, op)
  local k = B.k_local(b.p, b.Lf, b.cer)
  local N = op and op.N and op.N[b.id]
  if N and N ~= 0 then
    local g = B.kg_local(N, b.Lf, b.cer, op.cuerda)
    for i = 1, 12 do for j = 1, 12 do k[i][j] = k[i][j] + g[i][j] end end
  end
  b.rec = B.liberar(k, b.lib)
  b.k = {}
  for i = 1, 12 do local f = {}; for j = 1, 12 do f[j] = k[i][j] end; b.k[i] = f end
  B.a_nudo(k, b.bi, b.bj)
  return B.girar(k, b.R)
end

function A.ensamble(an, op, paso)
  local m, K = an.m, P.crear(an.n, an.top)
  local tot = #an.barras + #an.laminas
  for i = 1, #an.barras do
    local b = an.barras[i]
    ensamblar(K, A.k_barra(an, b, op), lista(an, { b.i, b.j }))
    if paso and i % 10 == 0 then paso(i / tot) end
  end
  for i = 1, #an.laminas do
    local l = an.laminas[i]
    if not l.mem then
      ensamblar(K, k_lamina(an, l), lista(an, l.n))
      if paso then paso((#an.barras + i) / tot) end
    end
  end
  for n = 1, #m.nudos do
    local r = m.nudos[n].kr
    if r and an.gdl[n] then
      local k = {}
      for i = 1, 6 do k[i] = { 0, 0, 0, 0, 0, 0 }; k[i][i] = r[i] or 0 end
      ensamblar(K, k, lista(an, { n }))
    end
  end
  return K
end

-- nombre del GDL de una ecuacion
function A.de_ecuacion(an, q)
  for n = 1, #an.m.nudos do
    local g = an.gdl[n]
    if g then for d = 1, 6 do if g[d] == q then return n, d end end end
  end
  for k = 1, #an.gd do
    for d = 1, 3 do if an.gd[k][d] == q then return nil, d == 3 and 6 or d, k end end
  end
end

local function inestable(an, q)
  local n, d, k = A.de_ecuacion(an, q)
  if k then
    return err("Estructura inestable: el piso " .. an.dia[k].piso .. " se mueve en " .. NGDL[d] .. ". Revise apoyos y rótulas.")
  end
  return err("Estructura inestable: el nudo " .. n .. " se mueve en " .. NGDL[d] .. ". Revise apoyos y rótulas.", { nudo = n })
end

function A.rigidez(an, op, paso)
  local K = A.ensamble(an, op, paso)
  local nneg, q = P.factorizar(K, paso)
  if not nneg then return inestable(an, q) end
  if nneg > 0 then
    if op and op.N then return err("La estructura pandea con ese estado de gravedad (P-Delta)") end
    return err("Estructura inestable: la rigidez no es positiva. Revise los datos.")
  end
  an.K = K
  return true
end

function A.sumar(an, F, n, f)
  local g = an.gdl[n]
  if not g then return end
  for d = 1, 6 do
    local e, v = g[d], f[d]
    if v ~= 0 and e ~= 0 then
      if type(e) == "number" then F[e] = F[e] + v
      else F[e[1]] = F[e[1]] + v * e[2]; F[e[3]] = F[e[3]] + v * e[4] end
    end
  end
end

-- Vector de cargas de un caso
function A.vector(an, c)
  local F = {}
  for i = 1, an.n do F[i] = 0 end
  for n, f in pairs(an.fn[c]) do A.sumar(an, F, n, f) end
  for i = 1, #an.barras do
    local b = an.barras[i]
    local g = b.cg[c]
    if g then
      local f = B.nodales(g.lis, b.p, b.Lf, b.cer)
      g.fr = B.liberar_f(b.rec, f)
      g.f = {}
      for k = 1, 12 do g.f[k] = f[k] end
      B.f_nudo(f, b.bi, b.bj)
      if g.rig then for k = 1, 12 do f[k] = f[k] + g.rig[k] end end
      f = B.vec_global(f, b.R)
      A.sumar(an, F, b.i, f)
      A.sumar(an, F, b.j, { f[7], f[8], f[9], f[10], f[11], f[12] })
    end
  end
  return F
end

function A.casos(an, paso)
  an.U, an.F = {}, {}
  for c = 1, #an.m.casos do
    local F = A.vector(an, c)
    local u, mx = {}, 0
    for i = 1, an.n do u[i] = F[i]; if abs(F[i]) > mx then mx = abs(F[i]) end end
    for i = 1, an.n do
      if an.K.nulo[i] and abs(F[i]) > 1e-9 * (1 + mx) then return inestable(an, i) end
    end
    an.F[c] = F
    an.U[c] = P.resolver(an.K, u)
    if paso then paso(c / #an.m.casos) end
  end
  return true
end

function A.resolver(m, paso)
  local an, e = A.preparar(m)
  if not an then return nil, e end
  local ok
  ok, e = A.rigidez(an, nil, paso)
  if not ok then return nil, e end
  ok, e = A.casos(an, paso)
  if not ok then return nil, e end
  if m.pd and m.pd.on then
    ok, e = A.pdelta(an, m.pd, paso)
    if not ok then return nil, e end
  end
  return an
end

-- P-Delta: rigidez geometrica con los axiales del estado de gravedad (pd.f = factor por caso)
function A.pdelta(an, pd, paso)
  local antes
  for it = 1, 8 do
    local est, N, dif, mx = A.estado(an, pd.f), {}, 0, 0
    for i = 1, #an.barras do
      local rb = A.barra(an, est, i)
      N[i] = (A.esf(rb, 0) + A.esf(rb, rb.L)) / 2
      if abs(N[i]) > mx then mx = abs(N[i]) end
      if antes then dif = math.max(dif, abs(N[i] - antes[i])) end
    end
    an.pd_it = it
    if antes and dif <= 1e-4 * mx then break end
    antes = N
    local ok, e = A.rigidez(an, { N = N, cuerda = pd.cuerda }, paso)
    if not ok then return nil, e end
    ok, e = A.casos(an, paso)
    if not ok then return nil, e end
  end
  an.pd_N = antes
  return true
end

-- ------------------------------------------------------------ resultados
function A.estado(an, c)
  if type(c) == "number" then
    local f = {}
    for i = 1, #an.m.casos do f[i] = i == c and 1 or 0 end
    return { u = an.U[c], f = f }
  end
  local u = {}
  for i = 1, an.n do
    local s = 0
    for k = 1, #an.U do s = s + (c[k] or 0) * an.U[k][i] end
    u[i] = s
  end
  return { u = u, f = c }
end

function A.desp(an, est, n)
  local g, u, r = an.gdl[n], est.u, { 0, 0, 0, 0, 0, 0 }
  if not g then return r end
  for d = 1, 6 do
    local e = g[d]
    if e ~= 0 then
      if type(e) == "number" then r[d] = u[e] else r[d] = u[e[1]] * e[2] + u[e[3]] * e[4] end
    end
  end
  return r
end

function A.barra(an, est, i)
  local b = an.barras[i]
  local p, q = A.desp(an, est, b.i), A.desp(an, est, b.j)
  for d = 1, 6 do p[6 + d] = q[d] end
  local u = B.vec_local(p, b.R)
  B.a_extremo(u, b.bi, b.bj)
  local fe, k, lis, fr = {}, b.k, {}, {}
  for r = 1, 12 do
    local s, f = 0, k[r]
    for j = 1, 12 do s = s + f[j] * u[j] end
    fe[r] = s
  end
  for q2 = 1, #b.rec do fr[q2] = 0 end
  for c, g in pairs(b.cg) do
    local w = est.f[c] or 0
    if w ~= 0 and g.f then
      for r = 1, 12 do fe[r] = fe[r] - w * g.f[r] end
      for q2 = 1, #fr do fr[q2] = fr[q2] + w * g.fr[q2] end
      for z = 1, #g.lis do
        local o = g.lis[z]
        if o.t == "w" then lis[#lis + 1] = { t = "w", a = o.a, b = o.b, q1 = esc(o.q1, w), q2 = esc(o.q2, w) }
        elseif o.t == "P" then lis[#lis + 1] = { t = "P", a = o.a, p = esc(o.p, w) }
        else lis[#lis + 1] = { t = "M", a = o.a, m = esc(o.m, w) } end
      end
    end
  end
  B.recuperar(b.rec, u, fr)
  return { fe = fe, u = u, cargas = lis, L = b.Lf, bi = b.bi, bj = b.bj, b = b }
end

function A.esf(rb, x, izq) return B.esfuerzos(rb.fe, rb.cargas, x, izq) end

function A.lamina(an, est, i, r, s)
  local l = an.laminas[i]
  if l.mem then return nil end
  local u = {}
  for k = 1, 4 do
    local d = A.desp(an, est, l.n[k])
    for j = 0, 3, 3 do
      for e = 1, 3 do u[6 * k - 6 + j + e] = l.R[e][1] * d[j + 1] + l.R[e][2] * d[j + 2] + l.R[e][3] * d[j + 3] end
    end
  end
  return LM.esfuerzos(l.pr, l.xy, l.Q, u, r or 0, s or 0)
end

-- Puntos de la deformada: ns tramos por barra. Devuelve { {x, y, z, dx, dy, dz}, ... } (sin escala).
-- El desplazamiento transversal sale de integrar M/EI dos veces y ajustar la recta a los extremos.
function A.deformada(an, est, i, ns)
  local rb = A.barra(an, est, i)
  local b, u, L, r = rb.b, rb.u, rb.L, {}
  local o, R, p = an.m.nudos[b.i], b.R, b.p
  local v, w, tv, tw, c3, c2 = { [0] = 0 }, { [0] = 0 }, 0, 0
  local h = L / ns
  if not b.cer then
    local _, _, _, _, m2, m3 = A.esf(rb, 0)
    for k = 1, ns do
      local _, _, _, _, a2, a3 = A.esf(rb, h * (k - 0.5))
      local _, _, _, _, b2, b3 = A.esf(rb, h * k, true)
      c3, c2 = p.E * p.I3, p.E * p.I2
      -- Simpson en el tramo: giro e integral del giro
      v[k] = v[k - 1] + tv * h + (m3 + 2 * a3) / 6 * h * h / c3
      w[k] = w[k - 1] + tw * h + (m2 + 2 * a2) / 6 * h * h / c2
      tv = tv + (m3 + 4 * a3 + b3) / 6 * h / c3
      tw = tw + (m2 + 4 * a2 + b2) / 6 * h / c2
      m2, m3 = b2, b3
    end
  else for k = 1, ns do v[k], w[k] = 0, 0 end end
  for k = 0, ns do
    local s = k / ns
    local a = u[1] + (u[7] - u[1]) * s
    local d2 = v[k] - v[ns] * s + u[2] + (u[8] - u[2]) * s
    local d3 = w[k] - w[ns] * s + u[3] + (u[9] - u[3]) * s
    local x, t = b.bi + L * s, {}
    for q = 1, 3 do
      t[q] = o[q] + R[1][q] * x
      t[q + 3] = a * R[1][q] + d2 * R[2][q] + d3 * R[3][q]
    end
    r[k + 1] = t
  end
  return r
end

-- Fuerzas que los elementos ejercen sobre los nudos cambiadas de signo = lo que falta por equilibrar
function A.reacciones(an, est)
  local m, R = an.m, {}
  for n = 1, #m.nudos do
    local o = m.nudos[n]
    local hay = o.kr
    if o.ap then for d = 1, 6 do hay = hay or o.ap[d] == 1 end end
    if hay and an.usado[n] then R[n] = { 0, 0, 0, 0, 0, 0 } end
  end
  local function mas(n, f, k)
    local r = R[n]
    if r then for d = 1, 6 do r[d] = r[d] + (f[k + d] or 0) end end
  end
  for i = 1, #an.barras do
    local b = an.barras[i]
    if R[b.i] or R[b.j] then
      local rb = A.barra(an, est, i)
      local f = {}
      for k = 1, 12 do f[k] = rb.fe[k] end
      B.f_nudo(f, b.bi, b.bj)
      for c, g in pairs(b.cg) do
        local w = est.f[c] or 0
        if g.rig and w ~= 0 then for k = 1, 12 do f[k] = f[k] - w * g.rig[k] end end
      end
      f = B.vec_global(f, b.R)
      mas(b.i, f, 0); mas(b.j, f, 6)
    end
  end
  for i = 1, #an.laminas do
    local l = an.laminas[i]
    if not l.mem and (R[l.n[1]] or R[l.n[2]] or R[l.n[3]] or R[l.n[4]]) then
      local k, u, f = k_lamina(an, l), {}, {}
      for q = 1, 4 do local d = A.desp(an, est, l.n[q]); for e = 1, 6 do u[6 * q - 6 + e] = d[e] end end
      for r = 1, 24 do
        local s, z = 0, k[r]
        for j = 1, 24 do s = s + z[j] * u[j] end
        f[r] = s
      end
      for q = 1, 4 do mas(l.n[q], f, 6 * q - 6) end
    end
  end
  for c = 1, #m.casos do
    local w = est.f[c] or 0
    if w ~= 0 then
      for n, f in pairs(an.fn[c]) do
        local r = R[n]
        if r then for d = 1, 6 do r[d] = r[d] - w * f[d] end end
      end
    end
  end
  return R
end

return A
