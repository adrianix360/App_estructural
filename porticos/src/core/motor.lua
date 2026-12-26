-- core/motor.lua - Analisis de porticos planos por el metodo de la rigidez (kN, m, rad).
--   A.resolver(m, paso) -> an | nil, { msg, nudo, barra }
--   A.estado(an, c) -> est      c = caso, o lista de factores por caso
--   A.barra(an, est, k) -> { tr = tramos, fe, ue, un }      A.reacciones(an, est)      A.resortes(an, est)
--   A.valor(rb, que, x, izq)    A.extremos(rb, que)         A.critico(an, f)  factor de carga critica
-- Cada nudo tiene 3 GDL en sus propios ejes, girados `ang` grados si el apoyo esta inclinado.
local P = require("core.perfil")
local B = require("core.barra")
local C = require("core.cargas")
local S = require("core.seccion")
local Po = require("core.poly")
local A = {}
local abs, sqrt, cos, sin, pi, max = math.abs, math.sqrt, math.cos, math.sin, math.pi, math.max
local RIG = 1e5                               -- EA de una barra inextensible = RIG veces la suya
local GD = { "ux", "uy", "giro" }

local function nada() end

-- datos de calculo de cada barra
function A.prop(m, b)
  local s = m.secs[b.s]
  local t, e = S.props(s), m.mats[s.mat]
  local G = e.E / (2 * (1 + e.nu))
  return { EA = e.E * t.A * (b.inx and RIG or 1), EI = e.E * t.I, GA = m.op.cort and t.Av and G * t.Av or nil, E = e.E, A = t.A, I = t.I,
           Av = t.Av, G = G, al = e.al or 0, h = t.h, w = (e.g or 0) * t.A }
end
local function liberaciones(b)
  local r = {}
  local function pon(l, d0)
    if l then for d = 1, 3 do if l[d] then r[#r + 1] = { d0 + d, l[d] } end end end
  end
  pon(b.li, 0); pon(b.lj, 3)
  if b.biela then
    local h = {}
    for q = 1, #r do h[r[q][1]] = true end
    if not h[3] then r[#r + 1] = { 3, 0 } end
    if not h[6] then r[#r + 1] = { 6, 0 } end
  end
  return r
end
A.liberaciones = liberaciones
local function giro(m, n) return m.nudos[n].ap and (m.nudos[n].ang or 0) * pi / 180 or 0 end

-- numera nudos a lo largo de la direccion mas larga, para un perfil angosto
local function numerar(an)
  local m, o = an.m, {}
  local x0, x1, y0, y1 = 1 / 0, -1 / 0, 1 / 0, -1 / 0
  for n = 1, #m.nudos do
    local q = m.nudos[n]
    x0, x1, y0, y1 = math.min(x0, q.x), max(x1, q.x), math.min(y0, q.y), max(y1, q.y)
    o[n] = n
  end
  local a, b = "x", "y"
  if y1 - y0 > x1 - x0 then a, b = "y", "x" end
  table.sort(o, function(p, q)
    local u, v = m.nudos[p], m.nudos[q]
    if abs(u[a] - v[a]) > 1e-6 then return u[a] < v[a] end
    if abs(u[b] - v[b]) > 1e-6 then return u[b] < v[b] end
    return p < q
  end)
  local n = 0
  an.gdl, an.duenio = {}, {}
  for i = 1, #o do
    local q = o[i]
    local ap, g = m.nudos[q].ap, { 0, 0, 0 }
    if an.usado[q] then
      for d = 1, 3 do if not ap or ap[d] ~= 1 then n = n + 1; g[d] = n; an.duenio[n] = { q, d } end end
    end
    an.gdl[q] = g
  end
  an.n = n
end

local function k_barra(an, b, N)              -- en los ejes de los nudos; rec para recuperar
  local k = B.k(b.p, b.Lf)
  if N and N ~= 0 then B.suma(k, B.kg(N, b.Lf)) end
  local rec = B.liberar(k, b.lib)
  B.a_nudo(k, b.bi, b.bj)
  return k, rec
end
local function k_resorte(r)                   -- resorte entre dos nudos, en ejes globales
  local c, s = cos(r.t), sin(r.t)
  local a = { { c, s, 0 }, { -s, c, 0 }, { 0, 0, 1 } }
  local v, k = { r.kx or 0, r.ky or 0, r.kg or 0 }, {}
  for i = 1, 6 do
    k[i] = {}
    for j = 1, 6 do
      local p, q, z = (i - 1) % 3 + 1, (j - 1) % 3 + 1, 0
      for h = 1, 3 do z = z + a[h][p] * v[h] * a[h][q] end
      k[i][j] = (i > 3) == (j > 3) and z or -z
    end
  end
  return k
end
local function k_apoyo(o)                     -- resorte a tierra, en ejes globales
  local t, v = (o.ka or 0) * pi / 180, o.kr
  local c, s = cos(t), sin(t)
  return { { c * c * v[1] + s * s * v[2], c * s * (v[1] - v[2]), 0 }, { c * s * (v[1] - v[2]), s * s * v[1] + c * c * v[2], 0 }, { 0, 0, v[3] } }
end
A.k_apoyo = k_apoyo
local function a_ejes3(k, t)                  -- R k R^t con R = giro de ejes
  local c, s = cos(t), sin(t)
  local R = { { c, s, 0 }, { -s, c, 0 }, { 0, 0, 1 } }
  local r = {}
  for i = 1, 3 do
    r[i] = {}
    for j = 1, 3 do
      local z = 0
      for p = 1, 3 do for q = 1, 3 do z = z + R[i][p] * k[p][q] * R[j][q] end end
      r[i][j] = z
    end
  end
  return r
end
local function rot(t, x, y) local c, s = cos(t), sin(t); return c * x + s * y, -s * x + c * y end

-- matriz en perfil; an.Npd = axiales del analisis P-Delta; kgeo = {N} para sumar solo la geometrica con factor
local function ensamblar(an, N, paso)
  local n, top = an.n, {}
  for i = 1, n do top[i] = i end
  local function perfil(g)
    local mn = n + 1
    for i = 1, #g do if g[i] > 0 and g[i] < mn then mn = g[i] end end
    for i = 1, #g do if g[i] > 0 and mn < top[g[i]] then top[g[i]] = mn end end
  end
  local els = {}
  for q = 1, #an.barras do local b = an.barras[q]; els[#els + 1] = b.g; perfil(b.g) end
  for q = 1, #an.res do perfil(an.res[q].g) end
  for q = 1, #an.m.nudos do perfil(an.gdl[q]) end
  local K = P.crear(n, top)
  local function meter(k, g, m)
    for i = 1, m do
      if g[i] > 0 then for j = i, m do if g[j] > 0 and k[i][j] ~= 0 then P.sumar(K, g[i], g[j], k[i][j]) end end end
    end
  end
  for q = 1, #an.barras do
    local b = an.barras[q]
    local k, rec = k_barra(an, b, N and N[q])
    b.k, b.rec = k, rec
    b.kg = B.girar(k, b.T)
    meter(b.kg, b.g, 6)
    if q % 20 == 0 then paso(0.1) end
  end
  for q = 1, #an.res do meter(an.res[q].kn, an.res[q].g, 6) end
  for q = 1, #an.m.nudos do
    local o = an.m.nudos[q]
    if o.kr and an.usado[q] then meter(a_ejes3(k_apoyo(o), giro(an.m, q)), an.gdl[q], 3) end
  end
  return K
end

local function inestable(an, eq)
  local d = an.duenio[eq]
  return { msg = "La estructura es inestable: el nudo " .. d[1] .. " se puede " .. (d[2] == 3 and "girar" or "mover en " .. (d[2] == 1 and "X" or "Y")) ..
    ". Revise apoyos, rótulas y diagonales.", nudo = d[1] }
end

-- vector de cargas y desplazamientos impuestos de un caso
local function cargas_caso(an, c)
  local m, F = an.m, {}
  for i = 1, an.n do F[i] = 0 end
  local fn, up = {}, {}                       -- cargas directas por nudo (globales) y desplazamientos impuestos (ejes del nudo)
  for q = 1, #m.cn do
    local w = m.cn[q]
    if w.c == c then
      local v = fn[w.n] or { 0, 0, 0 }
      for d = 1, 3 do v[d] = v[d] + (w.f[d] or 0) end
      fn[w.n] = v
    end
  end
  for q = 1, #m.as do
    local w = m.as[q]
    if w.c == c then
      local ap, v = m.nudos[w.n].ap, up[w.n] or { 0, 0, 0 }
      if ap then for d = 1, 3 do if ap[d] == 1 then v[d] = v[d] + (w.d[d] or 0) end end; up[w.n] = v end
    end
  end
  for n, v in pairs(fn) do
    if an.usado[n] then
      local x, y = rot(giro(m, n), v[1], v[2])
      local z, g = { x, y, v[3] }, an.gdl[n]
      for d = 1, 3 do if g[d] > 0 then F[g[d]] = F[g[d]] + z[d] end end
    end
  end
  for q = 1, #an.barras do
    local b = an.barras[q]
    local pz = {}
    if b.cb then for z = 1, #b.cb do if b.cb[z].c == c then C.piezas(pz, b.cb[z], b.L, b.c, b.s) end end end
    local pp = m.casos[c].pp or 0
    if pp ~= 0 and b.p.w > 0 then C.piezas(pz, { t = "w", w1 = pp * b.p.w, dir = "G" }, b.L, b.c, b.s) end
    local h = { pz = pz }
    if #pz > 0 then
      local f, rig = B.nodales(pz, b)
      h.f0 = f
      local fc = {}
      for i = 1, 6 do fc[i] = f[i] end
      h.s = B.liberar_f(b.rec, fc)
      B.f_nudo(fc, b.bi, b.bj)
      for i = 1, 6 do fc[i] = fc[i] + rig[i] end
      h.fn = fc                               -- equivalente en los nudos, ejes locales
      local g = B.Ttf(b.T, fc)
      for i = 1, 6 do if b.g[i] > 0 then F[b.g[i]] = F[b.g[i]] + g[i] end end
    end
    b.cg[c] = h
    local ui, uj = up[b.i], up[b.j]
    if ui or uj then
      local u = { 0, 0, 0, 0, 0, 0 }
      for d = 1, 3 do u[d] = ui and ui[d] or 0; u[d + 3] = uj and uj[d] or 0 end
      for i = 1, 6 do
        if b.g[i] > 0 then local s = 0; for j = 1, 6 do s = s + b.kg[i][j] * u[j] end; F[b.g[i]] = F[b.g[i]] - s end
      end
    end
  end
  for q = 1, #an.res do
    local r = an.res[q]
    local ui, uj = up[r.i], up[r.j]
    if ui or uj then
      for i = 1, 6 do
        if r.g[i] > 0 then
          local s = 0
          for j = 1, 3 do s = s + r.kn[i][j] * (ui and ui[j] or 0) + r.kn[i][j + 3] * (uj and uj[j] or 0) end
          F[r.g[i]] = F[r.g[i]] - s
        end
      end
    end
  end
  for n, v in pairs(up) do                    -- resorte y asentamiento en el mismo nudo
    local o, g = m.nudos[n], an.gdl[n]
    if o.kr then
      local k = a_ejes3(k_apoyo(o), giro(m, n))
      for i = 1, 3 do if g[i] > 0 then for j = 1, 3 do F[g[i]] = F[g[i]] - k[i][j] * v[j] end end end
    end
  end
  an.fn[c], an.up[c] = fn, up
  return F
end

local function resolver_F(an, F, up)          -- desplazamientos por nudo, en los ejes del nudo
  local x, u = {}, {}
  for i = 1, an.n do x[i] = F[i] end
  if an.n > 0 then P.resolver(an.K, x) end
  for n = 1, #an.m.nudos do
    local g, v = an.gdl[n], {}
    for d = 1, 3 do v[d] = g[d] > 0 and x[g[d]] or up and up[n] and up[n][d] or 0 end
    u[n] = v
  end
  return u
end
A.resolver_F = resolver_F

local function factorizar(an, N, paso)
  an.K = ensamblar(an, N, paso)
  local neg, eq = P.factorizar(an.K, function(f) paso(0.1 + 0.6 * f) end)
  if not neg then return nil, inestable(an, eq) end
  return neg
end

function A.resolver(m, paso)
  paso = paso or nada
  if #m.barras == 0 then return nil, { msg = "No hay barras" } end
  local an = { m = m, barras = {}, res = {}, usado = {}, fn = {}, up = {}, U = {}, F = {} }
  local lista = {}
  for q = 1, #m.cb do local w = m.cb[q]; lista[w.b] = lista[w.b] or {}; table.insert(lista[w.b], w) end
  for k = 1, #m.barras do
    local o = m.barras[k]
    local a, b = m.nudos[o.i], m.nudos[o.j]
    local dx, dy = b.x - a.x, b.y - a.y
    local L = sqrt(dx * dx + dy * dy)
    if L < 1e-6 then return nil, { msg = "La barra " .. k .. " tiene longitud cero", barra = k } end
    local bi, bj = o.bi or 0, o.bj or 0
    if L - bi - bj < 0.01 * L then return nil, { msg = "Los brazos rígidos no caben en la barra " .. k, barra = k } end
    an.usado[o.i], an.usado[o.j] = true, true
    an.barras[k] = { id = k, i = o.i, j = o.j, L = L, Lf = L - bi - bj, bi = bi, bj = bj, c = dx / L, s = dy / L,
      p = A.prop(m, o), lib = liberaciones(o), cb = lista[k], cg = {}, biela = o.biela, vert = abs(dx) < 1e-6 * L }
  end
  local ap = false
  for q = 1, #m.res do local r = m.res[q]; an.usado[r.i], an.usado[r.j] = true, true end
  for n = 1, #m.nudos do local o = m.nudos[n]; if an.usado[n] and (o.ap or o.kr) then ap = true end end
  if not ap then return nil, { msg = "Faltan apoyos: asigne al menos uno (tecla P)" } end
  numerar(an)
  for k = 1, #an.barras do
    local b = an.barras[k]
    local t = {}
    for q, n in ipairs({ b.i, b.j }) do local g = giro(m, n); t[q] = { b.c * cos(g) + b.s * sin(g), b.s * cos(g) - b.c * sin(g) } end
    b.T = B.T(t[1], t[2])
    local a, z = an.gdl[b.i], an.gdl[b.j]
    b.g = { a[1], a[2], a[3], z[1], z[2], z[3] }
  end
  for q = 1, #m.res do
    local r = m.res[q]
    local a, b = m.nudos[r.i], m.nudos[r.j]
    local x = { i = r.i, j = r.j, kx = r.kx, ky = r.ky, kg = r.kg, t = r.ang and r.ang * pi / 180 or math.atan2(b.y - a.y, b.x - a.x) }
    x.kgl = k_resorte(x)
    local gi, gj = giro(m, r.i), giro(m, r.j)     -- de los ejes de los nudos a globales
    x.T = B.T({ cos(gi), -sin(gi) }, { cos(gj), -sin(gj) })
    x.kn = B.girar(x.kgl, x.T)
    local u, v = an.gdl[r.i], an.gdl[r.j]
    x.g = { u[1], u[2], u[3], v[1], v[2], v[3] }
    an.res[q] = x
  end
  local neg, e = factorizar(an, nil, paso)
  if not neg then return nil, e end
  if neg > 0 then return nil, { msg = "La matriz de rigidez no es positiva: revise las rigideces" } end
  local function casos()
    for c = 1, #m.casos do
      an.F[c] = cargas_caso(an, c)
      for i = 1, an.n do
        if an.K.nulo[i] and abs(an.F[c][i]) > 1e-9 then return inestable(an, i) end
      end
      an.U[c] = resolver_F(an, an.F[c], an.up[c])
      paso(0.7 + 0.3 * c / #m.casos)
    end
  end
  e = casos()
  if e then return nil, e end
  local pd = m.op.pd
  if pd and pd.on then                        -- segundo orden con los axiales de la combinacion elegida
    local ant
    for it = 1, 25 do
      local est, N, mx, dif = A.estado(an, pd.f), {}, 0, 0
      for k = 1, #an.barras do
        local r = A.barra(an, est, k)
        N[k] = (A.valor(r, "N", an.barras[k].bi) + A.valor(r, "N", an.barras[k].bi + an.barras[k].Lf, true)) / 2
        mx = max(mx, abs(N[k])); if ant then dif = max(dif, abs(N[k] - ant[k])) end
      end
      if ant and dif <= 1e-6 * max(mx, 1e-9) then break end
      if it == 25 then return nil, { msg = "P-Delta no converge: la carga está cerca de la crítica" } end
      ant, an.Npd, an.pd_it = N, N, it
      neg, e = factorizar(an, N, paso)
      if not neg or neg > 0 then return nil, { msg = "Pandeo: con estas cargas la estructura es inestable (P-Delta)" } end
      e = casos()
      if e then return nil, e end
    end
  end
  -- grado de hiperestaticidad
  local r, nn, lib = 0, 0, 0
  local cuenta, art = {}, {}
  for k = 1, #an.barras do
    local b = an.barras[k]
    for q = 1, #b.lib do if b.lib[q][2] == 0 then lib = lib + 1 end end
    for q = 0, 1 do
      local n, h = q == 0 and b.i or b.j, false
      for z = 1, #b.lib do if b.lib[z][1] == 3 + 3 * q and b.lib[z][2] == 0 then h = true end end
      cuenta[n] = (cuenta[n] or 0) + 1; if h then art[n] = (art[n] or 0) + 1 end
    end
  end
  for q = 1, #an.res do local x = an.res[q]; for _, k in ipairs({ x.kx or 0, x.ky or 0, x.kg or 0 }) do if k > 0 then r = r + 1 end end end
  for n = 1, #m.nudos do
    if an.usado[n] then
      local o = m.nudos[n]
      nn = nn + 1
      if o.ap then r = r + o.ap[1] + o.ap[2] + o.ap[3] end
      if o.kr then for d = 1, 3 do if o.kr[d] > 0 then r = r + 1 end end end
      if cuenta[n] and art[n] == cuenta[n] and not (o.ap and o.ap[3] == 1) then lib = lib - 1 end
    end
  end
  an.r, an.lib, an.nn = r, lib, nn
  an.hiper = 3 * #an.barras + r - 3 * nn - lib
  return an
end

-- ------------------------------------------------------------ estados
function A.estado(an, c)
  local f = {}
  if type(c) == "number" then for q = 1, #an.m.casos do f[q] = q == c and 1 or 0 end
  else for q = 1, #an.m.casos do f[q] = c[q] or 0 end end
  local e = { f = f, u = {}, r = {} }
  for n = 1, #an.m.nudos do
    local v = { 0, 0, 0 }
    for q = 1, #f do if f[q] ~= 0 then local w = an.U[q][n]; for d = 1, 3 do v[d] = v[d] + f[q] * w[d] end end end
    e.u[n] = v
  end
  return e
end
-- desplazamientos globales de un nudo
function A.desp(an, est, n)
  local v = est.u[n]
  local x, y = rot(-giro(an.m, n), v[1], v[2])
  return { x, y, v[3] }
end

-- estado de una barra con desplazamientos de nudo un (6, ejes de los nudos) y cargas { h, factor }
local function recuperar(an, b, un, hs)
  local u = B.Tu(b.T, un)
  local ue = { u[1], u[2], u[3], u[4], u[5], u[6] }
  B.a_extremo(ue, b.bi, b.bj)
  local s, f0, pz = {}, { 0, 0, 0, 0, 0, 0 }, {}
  for q = 1, #b.rec do s[q] = 0 end
  for z = 1, #hs do
    local h, w = hs[z][1], hs[z][2]
    if h.f0 then
      for i = 1, 6 do f0[i] = f0[i] + w * h.f0[i] end
      for q = 1, #b.rec do s[q] = s[q] + w * h.s[q] end
      for i = 1, #h.pz do
        local p = h.pz[i]
        if w ~= 1 then
          if p.t == "w" then p = { t = "w", apr = p.apr, a = p.a, b = p.b, qx = Po.scale(p.qx, w), qy = Po.scale(p.qy, w) }
          elseif p.t == "P" then p = { t = "P", a = p.a, px = w * p.px, py = w * p.py }
          elseif p.t == "M" then p = { t = "M", a = p.a, m = w * p.m }
          else p = { t = "e", T = p.T, dl = p.dl, kap = p.kap, k = w } end
        end
        pz[#pz + 1] = p
      end
    end
  end
  B.recuperar(b.rec, ue, s)
  local N = an.Npd and an.Npd[b.id]
  local k, fe = B.k(b.p, b.Lf), {}
  for i = 1, 6 do local z = -f0[i]; for j = 1, 6 do z = z + k[i][j] * ue[j] end; fe[i] = z end
  local fk = fe
  if N then
    local kg = B.kg(N, b.Lf)
    fe = {}
    for i = 1, 6 do local z = fk[i]; for j = 1, 6 do z = z + kg[i][j] * ue[j] end; fe[i] = z end
  end
  for q = 1, #b.lib do if b.lib[q][2] == 0 then fe[b.lib[q][1]] = 0 end end
  return { b = b, ue = ue, un = u, fe = fe, fk = N and fk, N = N, pz = pz, f0 = f0 }
end
A.recuperar = recuperar

local CLAVES = { "N", "V", "M", "th", "v", "u" }
function A.barra(an, est, k)
  local r = est.r[k]
  if r then return r end
  local b, hs = an.barras[k], {}
  local ui, uj = est.u[b.i], est.u[b.j]
  for q = 1, #est.f do if est.f[q] ~= 0 then hs[#hs + 1] = { b.cg[q], est.f[q] } end end
  r = recuperar(an, b, { ui[1], ui[2], ui[3], uj[1], uj[2], uj[3] }, hs)
  -- limpia el ruido numerico: escala de fuerzas de la barra y del modelo
  local fz = 0
  for i = 1, 6 do local e = (i % 3 == 0) and 1 / b.L or 1; fz = max(fz, abs(r.fe[i]) * e, abs(r.f0[i]) * e) end
  fz = max(fz, 1e-3 * A.escala(an, est))
  for i = 1, 6 do if abs(r.fe[i]) < 1e-9 * fz * ((i % 3 == 0) and b.L or 1) then r.fe[i] = 0 end end
  r.tr = B.tramos(b, r.fe, r.ue, r.pz, r.N, r.fk)
  for _, s in ipairs(r.tr) do
    local l = s.b - s.a
    for q = 1, 3 do
      local p, e = s[CLAVES[q]], 1e-9 * fz * (q == 3 and b.L or 1)
      for i = 1, #p do if abs(p[i]) * l ^ (i - 1) < e then p[i] = 0 end end
      Po.trim(p)
    end
  end
  est.r[k] = r
  return r
end
function A.escala(an, est)                    -- mayor fuerza aplicada, para distinguir ceros
  if est.esc then return est.esc end
  local e = 0
  for q = 1, #est.f do
    if est.f[q] ~= 0 then
      for i = 1, an.n do if an.duenio[i][2] ~= 3 then e = max(e, abs(est.f[q] * an.F[q][i])) end end
    end
  end
  est.esc = e
  return e
end

-- valor de N, V, M, th, v o u en x (desde el nudo i); izq = valor a la izquierda de un salto
function A.valor(r, que, x, izq)
  local t, tol = r.tr, 1e-9 * r.b.L
  for i = 1, #t do
    local s = t[i]
    if x < s.b - tol or i == #t or (izq and x <= s.b + tol) then
      return Po.eval(s[que], max(0, math.min(x, s.b) - s.a))
    end
  end
end
-- { max, xmax, min, xmin }
function A.extremos(r, que)
  if r["e" .. que] then return r["e" .. que] end
  local e = { -1 / 0, 0, 1 / 0, 0 }
  for i = 1, #r.tr do
    local s = r.tr[i]
    local l = s.b - s.a
    local function ver(t)
      local v = Po.eval(s[que], t)
      if e[1] == -1 / 0 or v > e[1] + 1e-9 * abs(e[1]) then e[1], e[2] = v, s.a + t end
      if e[3] == 1 / 0 or v < e[3] - 1e-9 * abs(e[3]) then e[3], e[4] = v, s.a + t end
    end
    ver(0); ver(l)
    if #s[que] > 2 then for _, t in ipairs(Po.roots_in(Po.deriv(s[que]), 0, l)) do ver(t) end end
  end
  r["e" .. que] = e
  return e
end

-- reacciones de los apoyos: r[n] = { Rx, Ry, M } globales; las locales (ejes del apoyo) en r[n].l
function A.reacciones(an, est)
  if est.reac then return est.reac end
  local m, S0, R = an.m, {}, {}
  for n = 1, #m.nudos do S0[n] = { 0, 0, 0 } end
  local function suma(n, v, k) for d = 1, 3 do S0[n][d] = S0[n][d] + v[d + k] end end
  for k = 1, #an.barras do
    local b = an.barras[k]
    local u = { est.u[b.i][1], est.u[b.i][2], est.u[b.i][3], est.u[b.j][1], est.u[b.j][2], est.u[b.j][3] }
    local f = {}
    for i = 1, 6 do local s = 0; for j = 1, 6 do s = s + b.kg[i][j] * u[j] end; f[i] = s end
    for q = 1, #est.f do
      local h = b.cg[q]
      if est.f[q] ~= 0 and h.fn then local g = B.Ttf(b.T, h.fn); for i = 1, 6 do f[i] = f[i] - est.f[q] * g[i] end end
    end
    suma(b.i, f, 0); suma(b.j, f, 3)
  end
  for k = 1, #an.res do
    local x = an.res[k]
    local ui, uj, f = est.u[x.i], est.u[x.j], {}
    for i = 1, 6 do local s = 0; for j = 1, 3 do s = s + x.kn[i][j] * ui[j] + x.kn[i][j + 3] * uj[j] end; f[i] = s end
    suma(x.i, f, 0); suma(x.j, f, 3)
  end
  local e = max(A.escala(an, est), 1e-9)
  for n = 1, #m.nudos do
    local o = m.nudos[n]
    if o.ap and an.usado[n] then
      local t = giro(m, n)
      local p = { 0, 0, 0 }
      for q = 1, #est.f do
        local w = an.fn[q] and an.fn[q][n]
        if est.f[q] ~= 0 and w then for d = 1, 3 do p[d] = p[d] + est.f[q] * w[d] end end
      end
      local px, py = rot(t, p[1], p[2])
      local l = { S0[n][1] - px, S0[n][2] - py, S0[n][3] - p[3] }
      if o.kr then local k = a_ejes3(k_apoyo(o), t); for i = 1, 3 do for j = 1, 3 do l[i] = l[i] + k[i][j] * est.u[n][j] end end end
      for d = 1, 3 do if o.ap[d] ~= 1 or abs(l[d]) < 1e-9 * e then l[d] = 0 end end
      local x, y = rot(-t, l[1], l[2])
      if abs(x) < 1e-9 * e then x = 0 end
      if abs(y) < 1e-9 * e then y = 0 end
      R[n] = { x, y, l[3], l = l }
    end
  end
  est.reac = R
  return R
end
-- fuerza de cada resorte: a tierra { n, Rx, Ry, M, k = {Rx', Ry', M} } y entre nudos { i, j, fx, fy, m } (ejes del resorte)
function A.resortes(an, est)
  local t = {}
  for n = 1, #an.m.nudos do
    local o = an.m.nudos[n]
    if o.kr and an.usado[n] then
      local k, u, f = k_apoyo(o), A.desp(an, est, n), {}
      for i = 1, 3 do f[i] = -(k[i][1] * u[1] + k[i][2] * u[2] + k[i][3] * u[3]) end
      local x, y = rot((o.ka or 0) * pi / 180, f[1], f[2])
      t[#t + 1] = { n = n, f[1], f[2], f[3], l = { x, y, f[3] } }
    end
  end
  for q = 1, #an.res do
    local r = an.res[q]
    local a, b = A.desp(an, est, r.i), A.desp(an, est, r.j)
    local dx, dy = rot(r.t, b[1] - a[1], b[2] - a[2])
    t[#t + 1] = { i = r.i, j = r.j, q = q, dx * (r.kx or 0), dy * (r.ky or 0), (b[3] - a[3]) * (r.kg or 0) }
  end
  return t
end
-- suma de fuerzas aplicadas, reacciones y resortes: comprobacion de equilibrio {Fx, Fy, M respecto al origen}
function A.equilibrio(an, est)
  local m, ap, re = an.m, { 0, 0, 0 }, { 0, 0, 0 }
  local function pon(t, n, x, y, z) local o = m.nudos[n]; t[1], t[2], t[3] = t[1] + x, t[2] + y, t[3] + z + o.x * y - o.y * x end
  for q = 1, #est.f do
    local w = est.f[q]
    if w ~= 0 then
      for n, f in pairs(an.fn[q]) do if an.usado[n] then pon(ap, n, w * f[1], w * f[2], w * f[3]) end end
      for k = 1, #an.barras do
        local b = an.barras[k]
        local f = b.cg[q].fn
        if f then
          pon(ap, b.i, w * (f[1] * b.c - f[2] * b.s), w * (f[1] * b.s + f[2] * b.c), w * f[3])
          pon(ap, b.j, w * (f[4] * b.c - f[5] * b.s), w * (f[4] * b.s + f[5] * b.c), w * f[6])
        end
      end
    end
  end
  for n, r in pairs(A.reacciones(an, est)) do pon(re, n, r[1], r[2], r[3]) end
  for _, r in ipairs(A.resortes(an, est)) do if r.n then pon(re, r.n, r[1], r[2], r[3]) end end
  return ap, re
end

-- Factor por el que hay que multiplicar las cargas f para llegar al pandeo elastico (biseccion con la cuenta de Sturm)
-- Conviene un modelo con las barras divididas. -> lambda | nil, mensaje
function A.critico(an, f, paso)
  paso = paso or nada
  local est, N, hay = A.estado(an, f), {}, false
  for k = 1, #an.barras do
    local r = A.barra(an, est, k)
    N[k] = (A.valor(r, "N", an.barras[k].bi) + A.valor(r, "N", an.barras[k].bi + an.barras[k].Lf, true)) / 2
    if N[k] < 0 then hay = true end
  end
  if not hay then return nil, "Ninguna barra está en compresión" end
  local guardar = {}
  for k = 1, #an.barras do local b = an.barras[k]; guardar[k] = { b.k, b.rec, b.kg } end
  local function negativos(l)
    local W = {}
    for k = 1, #N do W[k] = l * N[k] end
    local K = ensamblar(an, W, nada)
    return P.factorizar(K) or 1
  end
  local lo, hi, it = 0, 1, 0
  while negativos(hi) == 0 do lo = hi; hi = hi * 2; it = it + 1; paso(0.3); if it > 40 then break end end
  local r
  if it > 40 then r = nil
  else
    if it == 0 then while negativos(hi / 2) > 0 and it < 40 do hi = hi / 2; it = it + 1 end; lo = hi / 2 end
    for i = 1, 40 do
      local md = (lo + hi) / 2
      if negativos(md) == 0 then lo = md else hi = md end
      paso(0.3 + 0.7 * i / 40)
      if hi - lo < 1e-7 * hi then break end
    end
    r = (lo + hi) / 2
  end
  for k = 1, #an.barras do local b, g = an.barras[k], guardar[k]; b.k, b.rec, b.kg = g[1], g[2], g[3] end
  if not r then return nil, "Sin pandeo elástico para estas cargas" end
  return r
end
-- signo con que se muestran V y M: en columnas, el del M3 de SAP2000 (+ tracciona la cara izquierda) si op.sap
function A.signo(an, k) return an.m.op.sap and an.barras[k].vert and -1 or 1 end
A.GD, A.giro, A.rot = GD, giro, rot
return A
