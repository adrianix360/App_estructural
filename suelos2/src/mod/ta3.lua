-- mod/ta3.lua - Dovelas con superficie circular y búsqueda del círculo crítico.
local M = require("core.mate")
local T = require("core.talud")
local U = require("ui.unidades")
local G = require("ui.graf")
local max, min, abs, floor, tan, sqrt, RAD = math.max, math.min, math.abs, math.floor, math.tan, math.sqrt, M.RAD
local function modelo(d)
  local m = { X = {}, Y = {}, e = {}, gw = U.gw(), kh = d.kh }
  if d.geo == 1 then
    local L, an = d.H / tan(d.b * RAD), 1.6
    m.X = { -an * d.H - 0.5 * L, 0, L, L + an * d.H + 0.5 * L }; m.Y = { 0, 0, d.H, d.H }
  else
    for i, p in ipairs(d.p) do m.X[i], m.Y[i] = p.x, p.y; M.exige(i == 1 or p.x > m.X[i - 1], "Los puntos de la superficie deben ir con x creciente (punto " .. i .. ").") end
  end
  for i, e in ipairs(d.e) do m.e[i] = { yi = e.yi, yd = e.yd, g = e.g, gs = e.gs, c = e.c, f = e.f } end
  if d.ag == 2 then
    m.ax, m.ay = {}, {}
    for i, p in ipairs(d.w) do m.ax[i], m.ay[i] = p.x, p.y; M.exige(i == 1 or p.x > m.ax[i - 1], "Los puntos del agua deben ir con x creciente.") end
  elseif d.ag == 3 then m.ru = d.ru end
  if d.q > 0 then M.exige(d.q2 > d.q1, "La sobrecarga necesita x2 mayor que x1."); m.q, m.q1, m.q2 = d.q, d.q1, d.q2 end
  -- pie y corona: puntos con la mayor pendiente entre extremos
  local lo, hi = 1, 1
  for i = 1, #m.X do if m.Y[i] < m.Y[lo] then lo = i end; if m.Y[i] > m.Y[hi] then hi = i end end
  M.exige(m.Y[hi] > m.Y[lo], "La superficie es plana: no hay talud.")
  local s = m.X[hi] > m.X[lo] and 1 or -1
  local i = lo; while m.Y[i + s] and m.Y[i + s] <= m.Y[lo] + 1e-9 do i = i + s end; lo = i
  local j = hi; while m.Y[j - s] and m.Y[j - s] >= m.Y[hi] - 1e-9 do j = j - s end; hi = j
  m.pie, m.cor, m.dir = { m.X[lo], m.Y[lo] }, { m.X[hi], m.Y[hi] }, s
  m.h = m.Y[hi] - m.Y[lo]
  return T.preparar(m)
end
local function dibujar(g, m, d, v, o)
  o = o or {}
  local n = #m.X
  local y0, y1 = min(m.pie[2] - 0.6 * m.h, v and v.C and v.C.yc - v.C.R - 0.1 * m.h or 1 / 0), m.cor[2] + 0.1 * m.h
  if v and (o.centro or o.mapa) then for _, q in ipairs(v.mapa) do y1 = max(y1, q[2] + 0.1 * m.h) end; y1 = max(y1, min(v.C.yc + 0.1 * m.h, m.cor[2] + 3 * m.h)) end
  local x0, x1 = m.X[1], m.X[n]
  if v then local a, b = v.L[1].x, v.L[#v.L].x; x0, x1 = max(x0, a - 0.7 * m.h), min(x1, b + 0.7 * m.h) end
  g:mundo(x0, x1, y0, y1, { 2, 2, d.q > 0 and 14 or 4, 2 })
  local N, base = 48, y0 - 99 * m.h
  for i = 1, #m.e do                                     -- cada estrato tapa lo que queda debajo de la base anterior
    local p = {}
    for k = 0, N do
      local x = m.X[1] + (m.X[n] - m.X[1]) * k / N
      local y = T.ysup(m, x)
      if i > 1 then for q = 1, i - 1 do y = min(y, T.ybase(m, q, x)) end end
      p[#p + 1] = x; p[#p + 1] = y
    end
    p[#p + 1] = m.X[n]; p[#p + 1] = base; p[#p + 1] = m.X[1]; p[#p + 1] = base
    g:pol(p, G.SUELO[(i - 1) % 6 + 1])
  end
  local s = {}
  for i = 1, n do s[2 * i - 1], s[2 * i] = m.X[i], m.Y[i] end
  g:linea(s, G.NEGRO)
  if m.ax then local a = {}; for i = 1, #m.ax do a[2 * i - 1], a[2 * i] = m.ax[i], m.ay[i] end; g:linea(a, G.AGUA, true) end
  if d.q > 0 and d.q2 > d.q1 then for k = 0, 6 do local x = d.q1 + (d.q2 - d.q1) * k / 6; local X, Y = g:px(x), g:py(T.ysup(m, x)); g:flechap(X, Y - 11, X, Y - 1, G.NARANJA, 3) end end
  if v and v.C then
    local C, a = v.C, {}
    if o.dovelas then
      for _, q in ipairs(v.L) do local x = q.x - q.b / 2; local yb = C.yc - sqrt(max(0, C.R ^ 2 - (x - C.xc) ^ 2)); g:linea({ x, yb, x, T.ysup(m, x) }, { 190, 90, 80 }) end
    end
    local xa, xb = v.L[1].x - v.L[1].b / 2, v.L[#v.L].x + v.L[1].b / 2
    for k = 0, 40 do local x = xa + (xb - xa) * k / 40; a[#a + 1] = x; a[#a + 1] = C.yc - sqrt(max(0, C.R ^ 2 - (x - C.xc) ^ 2)) end
    g:linea(a, G.ROJO, true)
    if o.centro then g:raya(C.xc, C.yc, xa, a[2], G.ROJO); g:raya(C.xc, C.yc, xb, a[#a], G.ROJO); g:punto(C.xc, C.yc); g:txt("FS = " .. U.num(v.F, 3), C.xc, C.yc, G.ROJO, "i", 5) end
  end
end
local function num(t) return U.num(t) end
return {
  geometria = modelo,
  cod = "TA3", nom = "Dovelas: superficie circular", que = "Bishop, Fellenius, Janbu, búsqueda",
  datos = {
    { "met", "Método", T.MET, 1 },
    { "geo", "Talud", { "Simple: H y β", "Por puntos" }, 1 },
    { "H", "Altura H", "long", 10, pos = true, desc = "Pie en (0, 0); sube hacia la derecha", si = function(d) return d.geo == 1 end }, { "b", "Talud β", "ang", 26.565, pos = true, max = 85, si = function(d) return d.geo == 1 end },
    { "p", "Superficie", min = 2, max = 15, si = function(d) return d.geo == 2 end, tabla = { { "x", "x", "long", 0 }, { "y", "y", "long", 0 } }, filas = { { -15, 0 }, { 0, 0 }, { 10, 6 }, { 14, 6 }, { 22, 11 }, { 40, 11 } } },
    { "e", "Estratos", max = 8, tabla = { { "yi", "Base izq.", "long", -5, desc = "Cota de la base en el extremo izquierdo; en el último estrato no se usa" }, { "yd", "Base der.", "long", -5, desc = "Cota de la base en el extremo derecho" },
      { "g", "γ", "peso", 18, pos = true }, { "gs", "γsat", "peso", 20, pos = true }, { "c", "c'", "pres", 10, min = 0 }, { "f", "φ'", "ang", 25, min = 0, max = 60 } }, filas = { { 0, 2, 18, 19.5, 5, 28 }, { -10, -10, 18.5, 20, 15, 22 } } },
    { "ag", "Agua", { "Sin agua", "Línea por puntos", "Coeficiente ru" }, 2 },
    { "w", "Línea de agua", min = 2, max = 12, si = function(d) return d.ag == 2 end, tabla = { { "x", "x", "long", 0 }, { "y", "y", "long", 0 } }, filas = { { -30, 0 }, { 0, 0 }, { 12, 4 }, { 45, 7 } } },
    { "ru", "ru", nil, 0.2, min = 0, max = 0.9, si = function(d) return d.ag == 3 end },
    { "q", "Sobrecarga", "pres", 0, min = 0 }, { "q1", "q desde x", "long", 21, si = function(d) return d.q > 0 end }, { "q2", "q hasta x", "long", 30, si = function(d) return d.q > 0 end },
    { "kh", "Sismo kh", nil, 0, min = 0, max = 0.6 },
    { "ci", "Círculo", { "Búsqueda", "Dado" }, 1 },
    { "xc", "Centro x", "long", 5, si = function(d) return d.ci == 2 end }, { "yc", "Centro y", "long", 18, si = function(d) return d.ci == 2 end }, { "R", "Radio", "long", 19, pos = true, si = function(d) return d.ci == 2 end },
    { "po", "Círculos", { "Por el pie", "Varios radios" }, 2, si = function(d) return d.ci == 1 end },
    { "ng", "Centros por lado", nil, 9, min = 3, max = 20, si = function(d) return d.ci == 1 end, desc = "Rejilla de n x n centros; luego se afina" },
    { "pm", "Prof. máxima", "long", 6, min = 0, si = function(d) return d.ci == 1 and d.po == 2 end, desc = "Bajo el pie: hasta dónde bajan los círculos" },
    { "hm", "Espesor mínimo", "long", 1, min = 0, si = function(d) return d.ci == 1 end, desc = "Descarta fallas superficiales" },
    { "zo", "Zona de centros", { "Automática", "Dada" }, 1, si = function(d) return d.ci == 1 end },
    { "x0", "Centros x mín.", "long", -5, si = function(d) return d.ci == 1 and d.zo == 2 end }, { "x1", "Centros x máx.", "long", 20, si = function(d) return d.ci == 1 and d.zo == 2 end },
    { "y0", "Centros y mín.", "long", 11, si = function(d) return d.ci == 1 and d.zo == 2 end }, { "y1", "Centros y máx.", "long", 35, si = function(d) return d.ci == 1 and d.zo == 2 end },
    { "n", "Dovelas", nil, 30, min = 5, max = 60 },
    { "FS", "FS mínimo", nil, 1.5, pos = true },
  },
  modelo = function(g, d, v) dibujar(g, modelo(d), d, v, { centro = false }) end,
  calc = function(d, r, paso)
    local m = modelo(d)
    local n, C, mapa = floor(d.n + 0.5), nil, {}
    if d.ci == 2 then C = { xc = d.xc, yc = d.yc, R = d.R }
    else
      local ng, h = floor(d.ng + 0.5), m.h
      local a, b = m.pie[1], m.cor[1]
      local w = abs(b - a)
      local o = { nx = ng, ny = ng, met = d.met, n = min(n, 20), hmin = d.hm, afinar = true }
      if d.zo == 2 then M.exige(d.x1 > d.x0 and d.y1 > d.y0, "La zona de centros está vacía."); o.x0, o.x1, o.y0, o.y1 = d.x0, d.x1, d.y0, d.y1
      else
        o.x0, o.x1 = min(a, b) - (m.dir > 0 and 0.35 or 0.25) * max(w, h), max(a, b) + (m.dir > 0 and 0.25 or 0.35) * max(w, h)
        o.y0, o.y1 = m.cor[2] + 0.05 * h, m.cor[2] + 2.2 * max(h, 0.6 * w)
      end
      o.radios = function(x, y)
        local L = { sqrt((x - a) ^ 2 + (y - m.pie[2]) ^ 2) }
        if d.po == 2 then
          local nr = 6
          for k = 0, nr do L[#L + 1] = y - (m.pie[2] + 0.35 * h - (0.35 * h + d.pm) * k / nr) end
          for k = #L, 1, -1 do if y - L[k] < m.pie[2] - d.pm - 1e-6 then table.remove(L, k) end end
        end
        return L
      end
      C, mapa = T.buscar(m, o, paso)
      M.exige(C, "Ningún círculo de la búsqueda corta el talud con los límites dados.")
    end
    local L, sg = T.dovelas(m, C.xc, C.yc, C.R, n)
    M.exige(L, "El círculo no corta el terreno.")
    local FF, f0 = {}, nil
    for k = 1, 3 do local x, y = T.fs(m, L, sg, C.xc, C.yc, C.R, k); FF[k] = x; f0 = y or f0 end
    local F = M.exige(FF[d.met], "El método no converge en este círculo, o el círculo no tiende a deslizar.")
    paso(0.97)
    local p, l, fl = function(v) return U.n("pres", v) end, function(v) return U.n("long", v) end, function(v) return U.n("flin", v) end
    r:tit("Círculo " .. (d.ci == 1 and "crítico" or "dado"))
    if d.ci == 1 then r:txt("Mínimo entre " .. #mapa .. " centros válidos de la rejilla, afinado alrededor del mejor con " .. T.MET[d.met] .. ".") end
    r:ec("Centro", "(" .. l(C.xc) .. ", " .. l(C.yc) .. ") " .. U.et("long")); r:ec("R", "radio", nil, C.R, "long")
    local A, Tm, Sd, Sr, Sf = {}, {}, 0, 0, 0
    for i, q in ipairs(L) do
      local s = q.s * sg
      local al = math.asin(q.s * sg) / RAD
      local ma = q.k + s * q.t / F
      local re = q.c * q.b + max(0, q.W - q.u * q.b) * q.t
      Sd = Sd + (d.met == 3 and q.W * s / q.k + m.kh * q.Ws or q.W * s + m.kh * q.Ws * (C.yc - q.yg) / C.R)
      local num1 = d.met == 2 and q.c * q.b / q.k + max(0, q.W * q.k - q.u * q.b / q.k - m.kh * q.Ws * s) * q.t or re / max(0.15, ma) / (d.met == 3 and q.k or 1)
      Sr = Sr + num1
      A[i] = { i, l(q.x), l(q.b), U.num(al), fl(q.W), p(q.u), p(q.c), U.num(q.f) }
      Tm[i] = { i, fl(q.W), U.num(al), p(q.u), fl(q.W * s), d.met == 2 and "-" or U.num(ma), fl(num1) }
    end
    r:tit("Dovelas")
    r:txt("W = Σγ·h·b" .. (m.q and " + q·b" or "") .. "; α en la base; " .. (m.ru and "u = ru·W/b" or "u = γw por la altura vertical hasta la línea de agua") .. ".")
    r:tabla({ "N.º", "W", "α (°)", "u", "W sen α", "mα", "Resist." }, Tm, "m")
    r:tit(T.MET[d.met])
    if d.met == 1 then r:ec("FS", "Σ[(c'b + (W - ub)tan φ')/mα]/Σ(W sen α)"); r:ec("mα", "cos α + sen α·tan φ'/FS")
    elseif d.met == 2 then r:ec("FS", "Σ[c'l + (W cos α - ul)tan φ']/Σ(W sen α)")
    else r:ec("FS", "f0·Σ[(c'b + (W - ub)tan φ')/(cos α·mα)]/Σ(W tan α)"); r:ec("f0", "1 + b1[d/L - 1.4(d/L)²]", nil, f0) end
    if m.kh > 0 then r:txt("Sismo: kh·W en el centro de cada dovela, sumado a la acción.") end
    r:ec("Resistente", "Σ", nil, Sr, "flin"); r:ec("Actuante", "Σ", nil, Sd, "flin"); r:ec("FS", (d.met == 3 and U.num(f0) .. "·" or "") .. fl(Sr) .. "/" .. fl(Sd), d.met ~= 2 and "iterado hasta converger" or nil, F)
    r:sec(T.MET[d.met]); r:dato("FS", F, nil, d.ci == 1 and "mínimo de la búsqueda" or "círculo dado"); r:dato("Centro", l(C.xc) .. " ; " .. l(C.yc) .. " " .. U.et("long")); r:dato("R", C.R, "long")
    r:sec("Los tres métodos en este círculo")
    for _, k in ipairs({ 1, 2, 3 }) do r:dato(T.MET[k], FF[k] or "no converge") end
    r:sec("Dovelas"); r:tabla({ "N.º", "x (" .. U.et("long") .. ")", "b", "α (°)", "W (" .. U.et("flin") .. ")", "u (" .. U.et("pres") .. ")", "c'", "φ' (°)" }, A, "r")
    r:cumple("FS = " .. U.num(F, 3) .. " ≥ " .. U.num(d.FS), F >= d.FS)
    r:titular("FS = " .. U.num(F))
    r.v = { m = m, C = C, L = L, F = F, FF = FF, mapa = mapa }
  end,
  vistas = {
    { "Círculo y dovelas", function(g, d, v) dibujar(g, v.m, d, v, { dovelas = true, centro = true }) end },
    { "Mapa de seguridad", function(g, d, v)
      dibujar(g, v.m, d, v, { mapa = true })
      if #v.mapa == 0 then g:txtp("Solo con búsqueda de círculos.", g.x + 6, g.y + 4); return end
      local COL = { { 215, 30, 30 }, { 225, 100, 0 }, { 210, 170, 0 }, { 0, 140, 50 }, { 20, 70, 225 } }
      for _, q in ipairs(v.mapa) do
        local k = q[3] / v.F
        g:punto(q[1], q[2], COL[k < 1.05 and 1 or k < 1.15 and 2 or k < 1.35 and 3 or k < 1.8 and 4 or 5], 2)
      end
      g:punto(v.C.xc, v.C.yc, G.NEGRO, 3)
      g:letra(7)
      for i, s in ipairs({ "1.05", "1.15", "1.35", "1.8", "más" }) do g:txtp((i < 5 and "< " or "") .. s .. (i < 5 and " FSmín" or ""), g.x + 5, g.y + 2 + (i - 1) * 10, COL[i]) end
    end },
    { "Presión de poros y resistencia", function(g, d, v)
      local x, u, t = {}, {}, {}
      for i, q in ipairs(v.L) do
        x[i], u[i] = U.val("long", q.x), U.val("pres", q.u)
        t[i] = U.val("pres", (q.c + max(0, q.W / q.b - q.u) * q.t) / v.F)
      end
      g:xy({ s = { { x = x, y = u, c = G.AGUA, nom = "u en la base" }, { x = x, y = t, c = G.ROJO, nom = "τ movilizada aprox." } }, y0 = 0, ex = "x (" .. U.et("long") .. ")", ey = U.et("pres"), nx = "x", ny = "u" })
    end },
    { "Comparación de métodos", function(g, d, v)
      local m = 0
      for k = 1, 3 do m = max(m, v.FF[k] or 0) end
      for k = 1, 3 do
        local y = g.y + 16 + (k - 1) * 38
        g:txtp(T.MET[k], g.x + 8, y); g:col(k == d.met and G.AZUL or { 150, 180, 220 })
        local w = floor((g.w - 70) * (v.FF[k] or 0) / m)
        g.gc:fillRect(g.x + 8, y + 13, w, 14); g:txtp(v.FF[k] and U.num(v.FF[k]) or "-", g.x + 12 + w, y + 13)
      end
    end },
  },
}
