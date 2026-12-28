-- modal3d-diseno.lua - Solo para la web: excentricidad accidental del sismo espectral, reacciones del sismo
-- y combinaciones de diseño del Código Sísmico de Costa Rica 2010 (art. 6.2.1 y 7.3). No toca modal3d/src.
-- Configuración en E.m.sis: ecc (fracción; nil = 0), p (nil = 0.30), f1 (nil = 0.5), tipos[c] (1 CP, 2 CT, 3 CT de techo, 4 CE, 5 no se usa).
-- Arriba va el cálculo (se prueba con lua5.1); Dis.enganchar() lo conecta con la pantalla.
local A = require("core.analisis")
local S = require("core.sismo")
local P = require("core.perfil")
local abs, max, min = math.abs, math.max, math.min
local Dis = {}
Dis.TIPOS = { "CP", "CT", "CT de techo", "CE (empuje)", "No se usa" }

-- ------------------------------------------------------------ 1. excentricidad accidental
local espectral0, esf0, desp0, estado0 = S.espectral, S.esf, S.desp, S.estado

-- torsor estático de cada dirección: ecc · dimensión perpendicular · fuerza del piso (mismo signo en todos)
local function torsor(r, d, ecc)
  local an, mod, o = r.an, r.mod, r[d]
  local v, Mt, hay = {}, {}, false
  for i = 1, an.n do v[i] = 0 end
  for q = 1, #an.dia do
    local gd, fk = an.gd[q][d], {}
    for k = 1, mod.n do fk[k] = an.M[gd] * mod.phi[k][gd] * o.q[k] * mod.w2[k] end
    local lo, hi, e = 1 / 0, -1 / 0, 3 - d
    for _, n in ipairs(an.dia[q].nudos) do local c = an.m.nudos[n][e]; lo, hi = min(lo, c), max(hi, c) end
    Mt[q] = ecc * (hi - lo) * S.combinar(r.rho, fk)
    v[an.gd[q][3]] = Mt[q]
    hay = hay or Mt[q] ~= 0
  end
  if not hay then return end
  P.resolver(an.K, v)
  o.tor, o.Mt = { u = v, f = {} }, Mt
end

-- derivas y desplazamientos por piso: CQC del par o nudo + |torsor| del mismo, y luego el máximo
local function pisos(r, d)
  local an, mod, o = r.an, r.mod, r[d]
  local uk, ut = {}, {}
  local function u_(n)
    if not uk[n] then
      local t = {}
      for k = 1, mod.n do t[k] = A.desp(an, { u = mod.phi[k] }, n)[d] end
      uk[n], ut[n] = t, A.desp(an, o.tor, n)[d]
    end
    return uk[n], ut[n]
  end
  for i = 1, #r.niv do
    local p, t = r.niv[i], o.pisos[i]
    t.u, t.der = 0, 0
    for _, n in ipairs(p.nudos) do
      local a, ta = u_(n)
      local v = {}
      for k = 1, mod.n do v[k] = a[k] * o.q[k] end
      t.u = max(t.u, S.combinar(r.rho, v) + abs(ta))
    end
    for _, c in ipairs(p.pares) do
      local a, ta = u_(c[1])
      local b, tb = u_(c[2])
      local v = {}
      for k = 1, mod.n do v[k] = (a[k] - b[k]) * o.q[k] end
      t.der = max(t.der, (S.combinar(r.rho, v) + abs(ta - tb)) / p.h)
    end
  end
end

function S.espectral(an, mod, sa, cfg)
  local r = espectral0(an, mod, sa, cfg)
  local ecc = cfg.ecc or 0
  if ecc > 0 and #an.dia > 0 then
    for d = 1, 2 do
      torsor(r, d, ecc)
      if r[d].tor then pisos(r, d) end
    end
  end
  return r
end

local function barra_tor(r, d, e)
  local o = r[d]
  o.tb = o.tb or {}
  if not o.tb[e] then o.tb[e] = A.barra(r.an, o.tor, e) end
  return o.tb[e]
end

function S.esf(r, d, e, x)
  local n, v2, v3, t, m2, m3 = esf0(r, d, e, x)
  if not r[d].tor then return n, v2, v3, t, m2, m3 end
  local o, s, f = { n, v2, v3, t, m2, m3 }, { A.esf(barra_tor(r, d, e), x) }, r[d].f or 1
  for i = 1, 6 do o[i] = o[i] + f * abs(s[i]) end
  return o[1], o[2], o[3], o[4], o[5], o[6]
end

function S.desp(r, d, n)
  local o = desp0(r, d, n)
  if r[d].tor then
    local u, f = A.desp(r.an, r[d].tor, n), r[d].f or 1
    for i = 1, 6 do o[i] = o[i] + f * abs(u[i]) end
  end
  return o
end

function S.estado(r, d)
  local e = estado0(r, d)
  local o = r[d]
  if o.tor then
    local km = 1
    for k = 1, r.mod.n do if abs(o.Vk[k]) > abs(o.Vk[km]) then km = k end end
    for i = 1, r.an.n do
      local s = abs(e.u[i]) + abs(o.tor.u[i]) * (o.f or 1)
      e.u[i] = r.mod.phi[km][i] * o.q[km] < 0 and -s or s
    end
  end
  return e
end

-- ------------------------------------------------------------ 2. reacciones del sismo
function Dis.reac_sismo(r, d)
  local o = r[d]
  if o.reac then return o.reac end
  local mod, por = r.mod, {}
  r.rk = r.rk or {}
  for k = 1, mod.n do
    r.rk[k] = r.rk[k] or A.reacciones(r.an, { u = mod.phi[k], f = {} })
    for n, f in pairs(r.rk[k]) do
      por[n] = por[n] or { {}, {}, {}, {}, {}, {} }
      for i = 1, 6 do por[n][i][k] = f[i] * o.q[k] end
    end
  end
  local t = o.tor and A.reacciones(r.an, o.tor)
  local R = {}
  for n, v in pairs(por) do
    R[n] = {}
    for i = 1, 6 do R[n][i] = (S.combinar(r.rho, v[i]) + (t and abs(t[n][i]) or 0)) * (o.f or 1) end
  end
  o.reac = R
  return R
end

-- ------------------------------------------------------------ 3. combinaciones de diseño
function Dis.p(m) return m.sis.p or 0.30 end
function Dis.f1(m) return m.sis.f1 or 0.5 end

function Dis.tipo(m, c)
  local t = m.sis.tipos and m.sis.tipos[c]
  if t then return t end
  local q = m.casos[c]
  if (q.nom or ""):upper():match("^EMP") then return 4 end
  if c == 1 or (q.pp or 0) ~= 0 then return 1 end
  if c == 2 then return 2 end
  return 5
end
function Dis.fijar_tipos(m)
  local t = {}
  for c = 1, #m.casos do t[c] = Dis.tipo(m, c) end
  m.sis.tipos = t
  return t
end

-- factores por grupo: CP, CT, CT de techo, CE
local function tabla(m)
  local f1 = Dis.f1(m)
  return { { "6-1", { 1.4, 0, 0, 0 } }, { "6-2", { 1.2, 1.6, 1.6, 1.6 } },
           { "6-3", { 1.05, f1, 0, 1 }, true }, { "6-4", { 0.95, 0, 0, 1 }, true } }
end
function Dis.combos(m)
  local hay, r, visto = {}, {}, {}
  for c = 1, #m.casos do hay[Dis.tipo(m, c)] = true end
  if not (hay[1] or hay[2] or hay[3] or hay[4]) then return r end
  for _, q in ipairs(tabla(m)) do
    local g, sis = q[2], q[3] and m.tipo ~= "XY" or false
    local f, alguno = {}, false
    for c = 1, #m.casos do f[c] = g[Dis.tipo(m, c)] or 0; alguno = alguno or f[c] ~= 0 end
    local ter = {}
    local function pon(v, s) ter[#ter + 1] = string.format("%g", v) .. s end
    if hay[1] and g[1] ~= 0 then pon(g[1], "CP") end
    if (hay[2] and g[2] ~= 0) or (hay[3] and g[3] ~= 0) then pon(hay[2] and g[2] ~= 0 and g[2] or g[3], "CT") end
    local nom = table.concat(ter, " + ")
    if sis then nom = nom == "" and "±CS" or nom .. " ± CS" end
    if hay[4] and g[4] ~= 0 then nom = nom .. (nom == "" and "" or " + ") .. (g[4] == 1 and "CE" or string.format("%gCE", g[4])) end
    local clave = table.concat(f, ",") .. (sis and "s" or "")
    if (alguno or sis) and not visto[clave] then
      visto[clave] = true
      r[#r + 1] = { num = q[1], nom = nom, f = f, sis = sis }
    end
  end
  return r
end
function Dis.nombre(m, k)
  local c = Dis.combos(m)[k]
  return c and c.nom or "Envolvente de diseño"
end
local function lista(m, k)                          -- combinaciones que entran en k (nc + 1 = envolvente)
  local c = Dis.combos(m)
  return c[k] and { c[k] } or c
end
function Dis.necesita_sismo(m, k)
  for _, c in ipairs(lista(m, k)) do if c.sis then return true end end
  return false
end

-- CS = max(EX + p EY, p EX + EY); en un pórtico plano XZ, CS = EX
function Dis.cs(m, ex, ey)
  if m.tipo == "XZ" then return ex end
  local p = Dis.p(m)
  return max(ex + p * ey, p * ex + ey)
end

local function junta(hi, lo, i, g, cs)
  local a, b = g + cs, g - cs
  if not hi[i] or a > hi[i] then hi[i] = a end
  if not lo[i] or b < lo[i] then lo[i] = b end
end

local function estado(an, c)
  local k = table.concat(c.f, ",")
  an.disG = an.disG or {}
  an.disG[k] = an.disG[k] or A.estado(an, c.f)
  return an.disG[k]
end

-- estaciones de una barra: ns tramos más los saltos de las cargas puntuales
function Dis.estaciones(an, i, ns)
  an.disX = an.disX or {}
  local clave = i .. "/" .. ns
  if an.disX[clave] then return an.disX[clave] end
  local b, t, xs = an.barras[i], {}, {}
  for s = 0, ns do t[#t + 1] = b.Lf * s / ns end
  for _, g in pairs(b.cg) do
    for _, c in ipairs(g.lis) do if c.t ~= "w" then t[#t + 1] = c.a; t[#t + 1] = c.a + 1e-6 end end
  end
  table.sort(t)
  for s = 1, #t do if not xs[#xs] or t[s] - xs[#xs] > 1e-9 then xs[#xs + 1] = t[s] end end
  an.disX[clave] = xs
  return xs
end

local function cs_barra(an, sis, m, i, xs)
  sis.csb = sis.csb or {}
  if not sis.csb[xs] then
    local r = {}
    for s = 1, #xs do
      local ex = { S.esf(sis, 1, i, xs[s]) }
      local ey = m.tipo ~= "XZ" and { S.esf(sis, 2, i, xs[s]) }
      r[s] = {}
      for q = 1, 6 do r[s][q] = Dis.cs(m, ex[q], ey and ey[q] or 0) end
    end
    sis.csb[xs] = r
  end
  return sis.csb[xs]
end

-- máximos y mínimos de una barra en las estaciones xs: hi[s][q], lo[s][q]
function Dis.barra(an, sis, m, k, i, xs)
  local hi, lo = {}, {}
  for s = 1, #xs do hi[s], lo[s] = {}, {} end
  for _, c in ipairs(lista(m, k)) do
    local rb = A.barra(an, estado(an, c), i)
    local cs = c.sis and cs_barra(an, sis, m, i, xs)
    for s = 1, #xs do
      local e = { A.esf(rb, xs[s], s < #xs and xs[s + 1] - xs[s] < 2e-6) }
      for q = 1, 6 do junta(hi[s], lo[s], q, e[q], cs and cs[s][q] or 0) end
    end
  end
  return hi, lo
end

function Dis.desp(an, sis, m, k, n)
  local hi, lo = {}, {}
  for _, c in ipairs(lista(m, k)) do
    local g = A.desp(an, estado(an, c), n)
    local ex, ey
    if c.sis then ex = S.desp(sis, 1, n); ey = m.tipo ~= "XZ" and S.desp(sis, 2, n) end
    for i = 1, 6 do junta(hi, lo, i, g[i], ex and Dis.cs(m, ex[i], ey and ey[i] or 0) or 0) end
  end
  return hi, lo
end

-- { [nudo] = { max = {6}, min = {6} } }
function Dis.reacciones(an, sis, m, k)
  local R = {}
  for _, c in ipairs(lista(m, k)) do
    local g = A.reacciones(an, estado(an, c))
    local ex, ey
    if c.sis then ex = Dis.reac_sismo(sis, 1); ey = m.tipo ~= "XZ" and Dis.reac_sismo(sis, 2) end
    for n, f in pairs(g) do
      R[n] = R[n] or { max = {}, min = {} }
      for i = 1, 6 do junta(R[n].max, R[n].min, i, f[i], ex and Dis.cs(m, ex[n][i], ey and ey[n][i] or 0) or 0) end
    end
  end
  return R
end

-- art. 7.5.2 d: la masa efectiva de los modos usados debe llegar a 90 %
function Dis.faltan_modos(sis, m)
  if not sis or m.tipo == "XY" then return end
  local t = {}
  for d = 1, m.tipo == "XZ" and 1 or 2 do
    if sis[d].W > 0 and sis[d].pm < 0.9 then t[#t + 1] = string.format("%s %.1f %%", d == 1 and "X" or "Y", 100 * sis[d].pm) end
  end
  if t[1] then return "Faltan modos: masa efectiva " .. table.concat(t, ", ") .. " (se pide 90 %)" end
end

-- ------------------------------------------------------------ 4 a 6. pantalla
function Dis.enganchar()
  local E, Z, D, W = require("ui.estado"), require("ui.lienzo"), require("ui.dialogo"), require("ui.visor")
  local H, Pn, U, C, T = require("ui.herramientas"), require("ui.paneles"), require("ui.unidades"), require("ui.camara"), require("ui.tema")
  local R = require("core.memoria")
  local floor, sqrt, col = math.floor, math.sqrt, T.col
  local function nq(c, v, s) return U.num(v * U.factor(c), s or 4) end
  local function limpio(v) return abs(v) < 1e-7 and 0 or v end
  local NOM = { "N", "V2", "V3", "T", "M2", "M3" }
  local UN = { "fuerza", "fuerza", "fuerza", "momento", "momento", "momento" }
  local TIT = { def = "Deformada", N = "Axial N", V2 = "Cortante V2", V3 = "Cortante V3", T = "Torsión T", M2 = "Momento M2", M3 = "Momento M3", reac = "Reacciones" }
  local COL = { N = { 140, 50, 190, 214, 184, 232 }, V2 = { 215, 30, 30, 244, 176, 176 }, V3 = { 215, 30, 30, 244, 176, 176 },
                T = { 0, 150, 60, 172, 220, 190 }, M2 = { 20, 70, 225, 172, 194, 248 }, M3 = { 20, 70, 225, 172, 194, 248 } }
  local function nsis(d) return "Sismo " .. (d == 1 and "X" or "Y") end

  -- diagramas: d.b[i] = { v = máximos, v2 = mínimos, x = estaciones }
  local paso = function() end
  local diagrama0 = Z.diagrama
  function Z.diagrama(r)
    if r.que == "_base" then return { abs = 0 } end
    if r.fuente ~= "dis" then return diagrama0(r) end
    local an, q = E.an, Z.CAMPOS[r.que]
    an.disD = an.disD or {}
    local clave = r.que .. "/" .. r.k
    if an.disD[clave] then return an.disD[clave] end
    local d = { b = {}, max = 0, min = 0, abs = 0 }
    local ns = #an.barras > 150 and 4 or 8
    for i = 1, #an.barras do
      local xs = Dis.estaciones(an, i, ns)
      local hi, lo = Dis.barra(an, E.sis, E.m, r.k, i, xs)
      local v, v2 = {}, {}
      for s = 1, #xs do
        v[s], v2[s] = hi[s][q], lo[s][q]
        if v[s] > d.max then d.max = v[s]; d.imax = { i, xs[s] } end
        if v2[s] < d.min then d.min = v2[s]; d.imin = { i, xs[s] } end
      end
      d.b[i] = { v = v, v2 = v2, x = xs }
      paso()
    end
    d.abs = max(d.max, -d.min)
    an.disD[clave] = d
    return d
  end
  local function reac_dis(k)
    local an = E.an
    an.disR = an.disR or {}
    an.disR[k] = an.disR[k] or Dis.reacciones(an, E.sis, E.m, k)
    return an.disR[k]
  end

  local preparar0 = Z.preparar
  function Z.preparar(r, p)
    if r.fuente == "dis" then
      if r.que == "def" or r.que == "lam" then
        local por = r.que == "def" and "La deformada de diseño no tiene un solo signo" or "Las láminas no tienen combinación con sismo"
        r.k = nil
        if E.sis and r.que == "def" then r.fuente, r.d = "sismo", 1 else r.fuente, r.c = "caso", Z.caso end
        H.aviso(por .. ": se muestra " .. (r.fuente == "sismo" and "Sismo X" or "el caso " .. E.m.casos[r.c].nom))
        return preparar0(r, p)
      end
      if r.que == "reac" then reac_dis(r.k) else paso = p; Z.diagrama(r); paso = function() end end
      return
    end
    if r.fuente == "sismo" and r.que == "reac" then Dis.reac_sismo(E.sis, r.d) end
    return preparar0(r, p)
  end

  local ocupado
  local function texto(gc, s, x, y)
    local w = gc:getStringWidth(s)
    for _, d in ipairs({ { 0, 0 }, { 0, -9 }, { 0, 9 }, { -w - 6, 0 } }) do
      local a, b, ok = x + d[1], y + d[2], true
      for _, o in ipairs(ocupado) do
        if a < o[1] + o[3] and a + w > o[1] and b < o[2] + 9 and b + 9 > o[2] then ok = false; break end
      end
      if ok then
        if #ocupado < 120 then ocupado[#ocupado + 1] = { a, b, w } end
        gc:drawString(s, a, b, "top")
        return
      end
    end
  end

  local function pinta_dis(gc)
    local r, an = Z.r, E.an
    local d = Z.diagrama(r)
    if d.abs < 1e-9 then return "todo cero" end
    local a0, a1 = { 1 / 0, 1 / 0, 1 / 0 }, { -1 / 0, -1 / 0, -1 / 0 }
    for n = 1, #E.m.nudos do for q = 1, 3 do local v = E.m.nudos[n][q]; a0[q], a1[q] = min(a0[q], v), max(a1[q], v) end end
    local esc = 0.11 * sqrt((a1[1] - a0[1]) ^ 2 + (a1[2] - a0[2]) ^ 2 + (a1[3] - a0[3]) ^ 2) * r.f / d.abs
    local ax, sg = 2, 1                              -- momentos del lado traccionado
    if r.que == "M3" then sg = -1 elseif r.que == "M2" then ax, sg = 3, -1 elseif r.que == "V3" then ax = 3 end
    local c = COL[r.que]
    local vis, et = {}, { {}, {} }              -- etiquetas de máximos y de mínimos aparte
    for i = 1, #an.barras do if Z.visible({ an.barras[i].i, an.barras[i].j }) then vis[#vis + 1] = i end end
    for _, i in ipairs(vis) do
      local b, t = an.barras[i], d.b[i]
      local o, R_ = E.m.nudos[b.i], b.R
      local a = R_[ax]
      if C.modo ~= "3D" then
        local n = C.modo == "XY" and 3 or C.modo == "XZ" and 2 or 1
        if abs(a[n]) > 0.7 then a = R_[5 - ax] end
      end
      local base = {}
      for s = 1, #t.x do
        local x = b.bi + t.x[s]
        base[2 * s - 1], base[2 * s] = C.p(o[1] + R_[1][1] * x, o[2] + R_[1][2] * x, o[3] + R_[1][3] * x)
      end
      for z_, serie in ipairs({ t.v, t.v2 }) do
        local e_ = et[z_]
        local pl = {}
        for s = 1, #serie do
          local x, v = b.bi + t.x[s], serie[s] * esc * sg
          pl[2 * s - 1], pl[2 * s] = C.p(o[1] + R_[1][1] * x + a[1] * v, o[2] + R_[1][2] * x + a[2] * v, o[3] + R_[1][3] * x + a[3] * v)
        end
        if #vis <= 90 then
          col(gc, c[4], c[5], c[6])
          for s = 1, #serie - 1 do
            local p1, p2, q1, q2 = base[2 * s - 1], base[2 * s], base[2 * s + 1], base[2 * s + 2]
            if serie[s] * serie[s + 1] >= 0 then
              gc:fillPolygon({ p1, p2, pl[2 * s - 1], pl[2 * s], pl[2 * s + 1], pl[2 * s + 2], q1, q2, p1, p2 })
            else
              local z = serie[s] / (serie[s] - serie[s + 1])
              local c1, c2 = p1 + (q1 - p1) * z, p2 + (q2 - p2) * z
              gc:fillPolygon({ p1, p2, pl[2 * s - 1], pl[2 * s], c1, c2, p1, p2 })
              gc:fillPolygon({ q1, q2, pl[2 * s + 1], pl[2 * s + 2], c1, c2, q1, q2 })
            end
          end
        end
        col(gc, c[1], c[2], c[3])
        gc:drawPolyLine(pl)
        gc:drawLine(base[1], base[2], pl[1], pl[2])
        gc:drawLine(base[#base - 1], base[#base], pl[#pl - 1], pl[#pl])
        local ex = 1
        for s = 2, #serie do if abs(serie[s]) > abs(serie[ex]) then ex = s end end
        for _, s in ipairs({ 1, ex, #serie }) do
          if abs(serie[s]) > 0.03 * d.abs then e_[#e_ + 1] = { abs(serie[s]), serie[s], pl[2 * s - 1], pl[2 * s] } end
        end
      end
    end
    gc:setFont("sansserif", "r", 7); col(gc, 20, 20, 32)
    local visto = {}
    for _, lista_ in ipairs(et) do
      table.sort(lista_, function(a, b) return a[1] > b[1] end)
      local k = 0
      for _, e in ipairs(lista_) do
        local s = U.num(e[2] * U.factor(Z.UNI[r.que]), 3)
        local cl = floor(e[3]) .. "," .. floor(e[4]) .. s
        if not visto[cl] then
          visto[cl] = true
          k = k + 1
          texto(gc, s, e[3] + 2, e[4] - 8)
        end
        if k >= (#vis > 25 and 4 or 16) then break end
      end
    end
    return "máx " .. U.num(d.max * U.factor(Z.UNI[r.que]), 4) .. "  mín " .. U.num(d.min * U.factor(Z.UNI[r.que]), 4) .. " " .. U.etiqueta(Z.UNI[r.que])
  end

  local function flecha(gc, x, y, arriba)
    local a, b = arriba and y + 26 or y + 11, arriba and y + 11 or y + 26
    gc:drawLine(x, a, x, b)
    gc:fillPolygon({ x, b, x - 2.5, b + (arriba and 5 or -5), x + 2.5, b + (arriba and 5 or -5), x, b })
  end
  local function pinta_reac(gc)
    local r, dis = Z.r, Z.r.fuente == "dis"
    local R_ = dis and reac_dis(r.k) or Dis.reac_sismo(E.sis, r.d)
    gc:setFont("sansserif", "r", 7)
    for n = 1, #E.m.nudos do
      local f = R_[n]
      if f and Z.visible({ n }) then
        local o = E.m.nudos[n]
        local x, y = C.p(o[1], o[2], o[3])
        local hi, lo = dis and f.max or f, dis and f.min
        col(gc, 205, 0, 165)
        if abs(hi[3]) > 1e-6 then flecha(gc, x, y, hi[3] > 0) end
        local yy = y + 14
        local function linea(nom, i, uni)
          if dis then
            texto(gc, nom .. " máx " .. nq(uni, limpio(hi[i])), x + 4, yy)
            texto(gc, nom .. " mín " .. nq(uni, limpio(lo[i])), x + 4, yy + 9)
            yy = yy + 18
          else texto(gc, nom .. " " .. nq(uni, limpio(hi[i])), x + 4, yy); yy = yy + 9 end
        end
        linea("Rz", 3, "fuerza")
        if C.modo == "XZ" or C.modo == "YZ" then
          linea("H", C.modo == "XZ" and 1 or 2, "fuerza")
          linea("M", C.modo == "XZ" and 5 or 4, "momento")
        end
      end
    end
    if dis then return "Máximos y mínimos de diseño" end
    local o = E.sis[r.d]
    return "Máximos, sin signo. Cortante basal V = " .. U.txt("fuerza", o.V * (o.f or 1), 4)
  end

  local pintar0 = Z.pintar
  function Z.pintar(gc, h)
    local r = Z.r
    if not (r and r.que ~= "def" and r.que ~= "lam" and (r.fuente == "dis" or r.fuente == "sismo" and r.que == "reac")) then return pintar0(gc, h) end
    local que = r.que
    r.que = "_base"                                  -- la app pinta solo la estructura; el resultado va encima
    local ok, e = pcall(pintar0, gc, h)
    r.que = que
    if not ok then error(e, 0) end
    ocupado = {}
    local txt = (que == "reac" and pinta_reac or pinta_dis)(gc)
    local falta = r.fuente == "dis" and Dis.necesita_sismo(E.m, r.k) and Dis.faltan_modos(E.sis, E.m)
    return falta and txt .. ". " .. falta or txt
  end

  local titulo0 = H.titulo
  function H.titulo()
    local r = Z.r
    if r and r.fuente == "dis" then return TIT[r.que] .. " - " .. Dis.nombre(E.m, r.k) end
    return titulo0()
  end

  local resultado0 = H.resultado
  function H.resultado(que)
    local r = Z.r
    if que == "reac" and r and (r.fuente == "sismo" or r.fuente == "dis") then
      local n = E.copia(r)
      n.que, n.fase = que, nil
      return H.ver_res(n)
    end
    return resultado0(que)
  end

  -- tablas de sismo y de diseño
  local function notas(k)
    local m, c = E.m, E.m.sis
    local t = { "Código Sísmico de Costa Rica 2010 (rev. 2014), artículo 6.2.1:" }
    for _, q in ipairs(Dis.combos(m)) do t[#t + 1] = "[" .. q.num .. "] " .. q.nom end
    t[#t + 1] = m.tipo == "XZ" and "Pórtico plano: CS = EX." or Dis.p(m) == 0 and "p = 0, direcciones por separado: CS = máx(EX, EY)."
      or "CS = máx(EX + p·EY, p·EX + EY), p = " .. U.num(Dis.p(m)) .. " (artículo 7.3)."
    t[#t + 1] = "Cada esfuerzo, reacción y desplazamiento se combina por separado: máximo G + CS, mínimo G − CS; G es la parte sin sismo" .. (m.pd and m.pd.on and " (con P-Delta)." or ".")
    t[#t + 1] = "Excentricidad accidental e = " .. U.num(c.ecc or 0) .. ";  f1 = " .. U.num(Dis.f1(m)) .. " (0 en CT de techo);  fR = 1."
    local tp = {}
    for i = 1, #m.casos do tp[i] = m.casos[i].nom .. " = " .. Dis.TIPOS[Dis.tipo(m, i)] end
    t[#t + 1] = "Casos: " .. table.concat(tp, ";  ") .. "."
    if #E.an.laminas > 0 then t[#t + 1] = "Las láminas no tienen combinación con sismo." end
    if Dis.necesita_sismo(m, k) then t[#t + 1] = Dis.faltan_modos(E.sis, m) or "Masa efectiva de los modos usados: 90 % o más (artículo 7.5.2 d)." end
    return t
  end

  local tablas0 = Pn.tablas
  function Pn.tablas(h)
    local r = Z.r
    if not (r and (r.fuente == "sismo" or r.fuente == "dis")) then return tablas0(h) end
    local an, m, dis = E.an, E.m, r.fuente == "dis"
    local d, k = r.d, r.k
    local falta = Dis.faltan_modos(E.sis, m)
    if dis and not Dis.necesita_sismo(m, k) then falta = nil end
    local que = dis and "Máximos y mínimos" or "Máximos, sin signo"
    -- agrega las filas de un elemento: una (sismo) o dos (máx y mín)
    local function filas(x, cab, hi, lo, uni)
      local f = {}
      for i, v in ipairs(cab) do f[i] = v end
      if lo then f[#f + 1] = "máx" end
      for i = 1, #hi do f[#f + 1] = nq(uni(i), limpio(hi[i])) end
      x[#x + 1] = f
      if lo then
        local g = {}
        for i = 1, #cab do g[i] = "" end
        g[#g + 1] = "mín"
        for i = 1, #lo do g[#g + 1] = nq(uni(i), limpio(lo[i])) end
        x[#x + 1] = g
      end
    end
    local function cab(a, b)
      local t = {}
      for _, v in ipairs(a) do t[#t + 1] = v end
      if dis then t[#t + 1] = "" end
      for _, v in ipairs(b) do t[#t + 1] = v end
      return t
    end
    local function pie(t) if falta then t[#t + 1] = falta end return t end
    local pest = { { nom = "Desplaz.", bloques = function()
        local x = {}
        for n = 1, #m.nudos do
          local hi, lo
          if dis then hi, lo = Dis.desp(an, E.sis, m, k, n) else hi = S.desp(E.sis, d, n) end
          filas(x, { n }, hi, lo, function(i) return i < 4 and "desp" or "giro" end)
        end
        return pie({ que .. ". Desplazamientos en " .. U.etiqueta("desp") .. " y giros en " .. U.etiqueta("giro") .. " (elásticos).", { cab = cab({ "Nudo" }, { "ux", "uy", "uz", "rx", "ry", "rz" }), filas = x } })
      end }, { nom = "Reacciones", bloques = function()
        local x = {}
        local R_ = dis and reac_dis(k) or Dis.reac_sismo(E.sis, d)
        for n = 1, #m.nudos do
          if R_[n] then filas(x, { n }, dis and R_[n].max or R_[n], dis and R_[n].min, function(i) return i < 4 and "fuerza" or "momento" end) end
        end
        local t = { que .. ". Fuerzas en " .. U.etiqueta("fuerza") .. " y momentos en " .. U.etiqueta("momento") .. "; no se suman entre nudos.", { cab = cab({ "Nudo" }, { "Rx", "Ry", "Rz", "Mx", "My", "Mz" }), filas = x } }
        if not dis then t[#t + 1] = "Cortante basal V = " .. U.txt("fuerza", E.sis[d].V * (E.sis[d].f or 1), 5) end
        return pie(t)
      end }, { nom = "Barras", bloques = function()
        local x = {}
        for i = 1, #an.barras do
          local b = an.barras[i]
          local xs = { 0, b.Lf / 2, b.Lf }
          local hi, lo
          if dis then hi, lo = Dis.barra(an, E.sis, m, k, i, xs) end
          for s = 1, 3 do
            filas(x, { s == 1 and i or "", nq("long", xs[s] + b.bi, 3) }, dis and hi[s] or { S.esf(E.sis, d, i, xs[s]) }, dis and lo[s], function(q) return UN[q] end)
          end
        end
        return pie({ que .. ". Inicio, centro y final de cada barra (" .. U.etiqueta("fuerza") .. ", " .. U.etiqueta("momento") .. ").", { cab = cab({ "Barra", "x" }, NOM), filas = x } })
      end } }
    if dis then pest[#pest + 1] = { nom = "Combinaciones", bloques = function() return notas(k) end }
    elseif E.mod then pest[#pest + 1] = { nom = "Modos", bloques = R.modal(an, E.mod)[2].bloques } end
    W.abrir({ titulo = "Tablas - " .. (dis and Dis.nombre(m, k) or nsis(d)), pest = pest })
  end

  local barra0 = Pn.barra
  function Pn.barra(h, i, t)
    local r = Z.r
    if not (r and r.fuente == "dis") then return barra0(h, i, t) end
    local an, m, k = E.an, E.m, r.k
    local b = an.barras[i]
    local xs = Dis.estaciones(an, i, 40)
    local hi, lo = Dis.barra(an, E.sis, m, k, i, xs)
    local pest, sel = { { nom = "Resumen", bloques = function()
      local z = {}
      for s = 0, 10 do z[s + 1] = b.Lf * s / 10 end
      local a, c = Dis.barra(an, E.sis, m, k, i, z)
      local x = {}
      for s = 1, 11 do
        local f, g = { nq("long", z[s] + b.bi), "máx" }, { "", "mín" }
        for q = 1, 6 do f[q + 2], g[q + 2] = nq(UN[q], limpio(a[s][q])), nq(UN[q], limpio(c[s][q])) end
        x[#x + 1], x[#x + 2] = f, g
      end
      return { m.secs[m.barras[i].s].nom .. ", nodos " .. b.i .. " a " .. b.j .. ", L = " .. U.txt("long", b.L), "En " .. U.etiqueta("fuerza") .. " y " .. U.etiqueta("momento") .. "; x desde el nodo " .. b.i, { cab = { "x", "", "N", "V2", "V3", "T", "M2", "M3" }, filas = x } }
    end } }, 1
    for q = 1, 6 do
      pest[q + 1] = { nom = NOM[q], graf = function()
        local y, y2 = {}, {}
        for s = 1, #xs do y[s], y2[s] = hi[s][q], lo[s][q] end
        local cur = 1
        for s = 1, #xs do if xs[s] <= (t or 0) * b.Lf then cur = s end end
        return { xs = xs, y = y, y2 = y2, ex = "x (m)", ey = NOM[q] .. " (" .. U.etiqueta(UN[q]) .. ")", k = U.factor(UN[q]), cur = cur }
      end }
      if r.que == NOM[q] then sel = q + 1 end
    end
    W.abrir({ titulo = "Barra " .. i, pest = pest, sel = sel })
  end

  -- borrar un caso: los tipos siguen a sus casos
  local borrar0 = Pn.borrar_de
  function Pn.borrar_de(t, i)
    if t ~= E.m.casos then return borrar0(t, i) end
    local n = #t
    Dis.fijar_tipos(E.m)
    borrar0(t, i)
    if #E.m.casos < n then table.remove(E.m.sis.tipos, i) end
  end

  -- formulario
  local function formulario()
    local m = E.m
    if m.tipo == "XY" then return D.aviso("Una parrilla no tiene sismo horizontal: no hay combinaciones con sismo.") end
    local c = m.sis
    local campos = {
      { id = "e", etq = "Excentricidad accidental e (fracción)", valor = c.ecc or 0, min = 0, max = 0.3 },
      { id = "p", etq = "Parte p de la otra dirección (0 = separadas)", valor = Dis.p(m), min = 0, max = 1 },
      { id = "f1", etq = "f1 de la CT con sismo", tipo = "opcion", opciones = { "0.5", "1.0 (bodegas, reunión pública, parqueos)" }, valor = Dis.f1(m) == 1 and 2 or 1 } }
    for i = 1, #m.casos do campos[#campos + 1] = { id = "t" .. i, etq = "Tipo de " .. m.casos[i].nom, tipo = "opcion", opciones = Dis.TIPOS, valor = Dis.tipo(m, i) } end
    D.form({ titulo = "Combinaciones con sismo", campos = campos, aceptar = function(v)
      local tp, cp = {}, false
      for i = 1, #m.casos do tp[i] = v["t" .. i]; cp = cp or tp[i] == 1 end
      if not cp then return "Al menos un caso debe ser CP" end
      E.guardar_paso()
      c.ecc, c.p, c.f1, c.tipos = v.e > 0 and v.e or nil, v.p, v.f1 == 2 and 1 or 0.5, tp
      E.cambio()
      H.aviso("Combinaciones con sismo guardadas")
    end })
  end

  -- cambiar a una fuente de sismo o de diseño, con los modos calculados
  local function ver(q)
    E.lanzar("Análisis", E.f_sismo, function() H.ver_res(q) end)
  end
  local function envolvente()
    if E.m.tipo == "XY" then return H.aviso("Una parrilla no tiene sismo: no hay envolvente de diseño") end
    if #E.m.barras + #E.m.laminas == 0 then return H.aviso("Dibuje primero la estructura") end
    local nc = #Dis.combos(E.m)
    if nc == 0 then return H.aviso("Indique el tipo de cada caso en Combinaciones con sismo") end
    ver({ que = #E.m.barras > 0 and "M3" or "reac", fuente = "dis", k = nc + 1 })
  end
  for _, g in ipairs(H.menus) do
    if g[1] == "Modelo" then g[2][#g[2] + 1] = { "Combinaciones con sismo...", formulario }
    elseif g[1] == "Result." then g[2][#g[2] + 1] = { "Envolvente de diseño", envolvente } end
  end

  -- lista única de resultados de la página (la usa puente-taller.lua)
  local function opciones()
    local m, o = E.m, {}
    for i = 1, #m.casos do o[#o + 1] = { "Caso " .. m.casos[i].nom, "caso", i } end
    for i = 1, #m.combos do o[#o + 1] = { m.combos[i].nom, "caso", #m.casos + i } end
    if m.tipo ~= "XY" then
      o[#o + 1] = { "Sismo X", "sismo", 1 }
      if m.tipo ~= "XZ" then o[#o + 1] = { "Sismo Y", "sismo", 2 } end
      local c = Dis.combos(m)
      for k = 1, #c do if c[k].sis then o[#o + 1] = { c[k].nom, "dis", k } end end
      if #c > 0 then o[#o + 1] = { "Envolvente de diseño", "dis", #c + 1 } end
    end
    return o
  end
  local function propia(r) return r.fuente == "caso" or r.fuente == "sismo" or r.fuente == "dis" end
  FUENTES = {
    lista = function(r)
      if not propia(r) then return end
      local L, k = LISTA.de(), nil
      local act = r.fuente == "caso" and r.c or r.fuente == "sismo" and r.d or r.k
      for i, o in ipairs(opciones()) do
        L[i] = o[1]
        if o[2] == r.fuente and o[3] == act then k = i end
      end
      return L, k
    end,
    elegir = function(i)
      local r, o = Z.r, opciones()[i]
      if not (r and o and propia(r)) then return false end
      local q = { que = r.que, fuente = o[2], f = r.f, comp = r.comp }
      q[o[2] == "caso" and "c" or o[2] == "sismo" and "d" or "k"] = o[3]
      H.msg = nil
      if o[2] == "caso" then
        if o[3] <= #E.m.casos then Z.caso = o[3] end
        H.ver_res(q)
      else
        if q.que == "lam" or q.que == "def" and o[2] == "dis" then
          H.aviso(q.que == "lam" and "Las láminas no se combinan con sismo: se muestran las barras" or "La envolvente no tiene una sola deformada: se muestra Momento M3")
          q.que = "M3"
        end
        if #E.m.barras == 0 and Z.CAMPOS[q.que] then q.que = "reac" end
        ver(q)
      end
      return true
    end,
  }
end

if APP and APP.id == "modal3d" then Dis.enganchar() end
return Dis
