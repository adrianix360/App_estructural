-- mod/es1.lua - Incremento de esfuerzo vertical por cargas en la superficie.
local M = require("core.mate")
local E = require("core.esf")
local G = require("ui.graf")
local U = require("ui.unidades")
local max, min, abs, floor = math.max, math.min, math.abs, math.floor
local function cq(f) local t = f and f.t or 6; return t == 1 and "fuerza" or t == 2 and "flin" or "pres" end
local usa_l = { [5] = 1, [6] = 1, [8] = 1 }
local MET = { "Boussinesq", "Westergaard", "2:1" }

local function cargas(d)
  local C = {}
  for i, f in ipairs(d.c) do
    local c = { t = f.t, q = f.q, x = f.x, y = f.y, b = f.b, l = f.l }
    M.exige(c.t <= 2 or c.t == 9 or c.b > 0 or c.t == 4 and c.b ~= 0, "Carga " .. i .. ": B debe ser mayor que 0.")
    M.exige(not usa_l[c.t] or c.l > 0 or c.t == 5 and c.l == 0, "Carga " .. i .. ": L debe ser mayor que 0.")
    if c.t == 8 then M.exige(c.l < c.b, "Carga " .. i .. ": el diámetro interior L debe ser menor que B.") end
    if c.t == 9 then
      M.exige(#d.p >= 3, "El polígono necesita al menos 3 vértices.")
      c.P = {}
      for _, v in ipairs(d.p) do c.P[#c.P + 1] = v.x; c.P[#c.P + 1] = v.y end
      M.exige(E.area(c.P) > 0, "El polígono no encierra área.")
    end
    C[i] = c
  end
  return C
end
-- límites en x (o en y) de una carga
local function borde(c, eje)
  if c.t == 9 then
    local a, b = 1 / 0, -1 / 0
    for i = eje == "y" and 2 or 1, #c.P, 2 do a, b = min(a, c.P[i]), max(b, c.P[i]) end
    return a, b
  end
  local o, w = c[eje], abs(c.b) / 2
  if c.t <= 2 then w = 0 elseif c.t == 5 then w = c.b / 2 + c.l elseif eje == "y" and c.t == 6 then w = c.l / 2 end
  return o - w, o + w
end
local function limites(C, eje)
  local a, b = 1 / 0, -1 / 0
  for _, c in ipairs(C) do
    if eje == "x" or (c.t ~= 2 and c.t ~= 3 and c.t ~= 4 and c.t ~= 5) then local p, q = borde(c, eje); a, b = min(a, p), max(b, q) end
  end
  if a > b then return -1, 1 end
  return a, b
end
local function dib_cargas(g, C, k)
  k = k or 1
  for _, c in ipairs(C) do
    local a, b = borde(c, "x")
    if c.t <= 2 then g:flechap(g:px(c.x), g:py(0) - floor(22 * k), g:px(c.x), g:py(0) - 1, G.NARANJA, 5)
    elseif c.t == 4 then g:reparto(a, b, 0, c.b > 0 and 0 or 14 * k, c.b > 0 and 14 * k or 0)
    elseif c.t == 5 then g:reparto(a, c.x - c.b / 2, 0, 0, 14 * k); g:reparto(c.x - c.b / 2, c.x + c.b / 2, 0, 14 * k); g:reparto(c.x + c.b / 2, b, 0, 14 * k, 0)
    elseif c.t == 8 then g:reparto(a, c.x - c.l / 2, 0, 12 * k); g:reparto(c.x + c.l / 2, b, 0, 12 * k)
    else g:reparto(a, b, 0, 12 * k) end
  end
end
local function planta(g, C)
  for _, c in ipairs(C) do
    if c.t == 1 then g:punto(c.x, c.y, G.NARANJA)
    elseif c.t == 2 then g:linea({ c.x, -1e3, c.x, 1e3 }, G.NARANJA, true)
    elseif c.t <= 5 then local a, b = borde(c, "x"); g:linea({ a, -1e3, a, 1e3 }, G.NARANJA); g:linea({ b, -1e3, b, 1e3 }, G.NARANJA)
    elseif c.t == 6 then g:rect(c.x - c.b / 2, c.y - c.l / 2, c.x + c.b / 2, c.y + c.l / 2, nil, G.NARANJA)
    elseif c.t <= 8 then g:circ(c.x, c.y, c.b / 2, G.NARANJA); if c.t == 8 then g:circ(c.x, c.y, c.l / 2, G.NARANJA) end
    else g:pol(c.P, nil, G.NARANJA) end
  end
end
local NIV = { 0.9, 0.8, 0.6, 0.4, 0.2, 0.1, 0.05 }
local COL = { { 150, 10, 30 }, { 190, 30, 30 }, { 215, 70, 30 }, { 225, 110, 20 }, { 200, 140, 20 }, { 90, 150, 90 }, { 40, 110, 190 } }
local function iso(g, B, y)
  for i, q in ipairs(NIV) do
    g:segmentos(B.S[i], COL[i])
    if #B.S[i] > 0 then
      -- etiqueta en el punto más bajo de la curva
      local p, m = 1, 1 / 0
      for k = 1, #B.S[i], 2 do if B.S[i][k + 1] < m then m, p = B.S[i][k + 1], k end end
      if y or i % 2 == 0 then g:letra(7); g:txt(U.num(q), B.S[i][p], m, COL[i], "c", 0, y and -10 or -5); g:letra(9) end
    end
  end
end

return {
  cod = "ES1", nom = "Incremento de esfuerzos", que = "Δσz de varias cargas",
  datos = {
    { "met", "Método", MET, 1 },
    { "nu", "Poisson ν", nil, 0, min = 0, max = 0.49, si = function(d) return d.met == 2 end, desc = "ν del suelo; Westergaard clásico usa 0" },
    { "c", "Cargas", max = 8, tabla = {
      { "t", "Tipo", E.TIPOS, 6, an = 104 },
      { "q", "q, P", cq, 100, desc = "Presión q; en puntual P y en lineal carga por metro" },
      { "x", "x", "long", 0, desc = "Centro de la carga" }, { "y", "y", "long", 0, desc = "Centro (franjas y línea: infinitas en y)" },
      { "b", "B", "long", 2, desc = "Ancho, diámetro exterior o corona. Triangular: B negativo invierte", usa = function(f) return f.t > 2 and f.t ~= 9 end },
      { "l", "L", "long", 3, desc = "Largo; talud del terraplén; diámetro interior del anillo", usa = function(f) return usa_l[f.t] end } },
      filas = { { 6, 150, 0, 0, 2, 3 }, { 6, 200, 4, 0, 2, 2 } } },
    { "p", "Vértices del polígono", max = 20, tabla = { { "x", "x", "long", 0 }, { "y", "y", "long", 0 } }, filas = { { 0, 0 }, { 4, 0 }, { 4, 2 }, { 2, 2 }, { 2, 4 }, { 0, 4 } },
      si = function(d) for _, f in ipairs(d.c) do if f.t == 9 then return true end end end },
    { "x", "Punto x", "long", 0 }, { "y", "Punto y", "long", 0 }, { "z", "Punto z", "long", 2, pos = true, desc = "Profundidad del punto" },
    { "z1", "Estrato, techo", "long", 2, min = 0, desc = "Para el promedio de Δσz en un estrato" }, { "z2", "Estrato, base", "long", 4, min = 0 },
    { "zm", "Prof. del gráfico", "long", 8, pos = true },
  },
  modelo = function(g, d)
    local C = cargas(d)
    local a, b = limites(C, "x")
    a, b = min(a, d.x), max(b, d.x)
    local m = max(1, 0.25 * (b - a))
    g:mundo(a - m, b + m, -d.zm, 0, { 2, 2, 30, 2 })
    g:rect(a - 1e3, -d.zm - 1e3, b + 1e3, 0, G.SUELO[1])
    g:rect(a - 1e3, -d.z2, b + 1e3, -d.z1, G.SUELO[2])
    g:terreno(a - 1e3, b + 1e3, 0)
    dib_cargas(g, C)
    g:raya(d.x, 0, d.x, -d.z); g:punto(d.x, -d.z, G.ROJO)
    g:txt("(" .. U.n("long", d.x) .. "; " .. U.n("long", d.z) .. ")", d.x, -d.z, G.ROJO, "i", 5)
  end,
  calc = function(d, r, paso)
    M.exige(d.z2 > d.z1, "La base del estrato debe estar por debajo del techo.")
    local C, met = cargas(d), d.met
    E.poisson(d.nu)
    r:tit("Método de " .. MET[met])
    if met == 1 then
      r:txt("Semiespacio elástico, homogéneo e isótropo. Punto (x, y, z) = (" .. U.n("long", d.x) .. ", " .. U.n("long", d.y) .. ", " .. U.n("long", d.z) .. ") " .. U.et("long") .. ".")
    elseif met == 2 then r:ec("η", "√((1 - 2ν)/(2 - 2ν))", "√((1 - 2·" .. U.num(d.nu) .. ")/(2 - 2·" .. U.num(d.nu) .. "))", math.sqrt((1 - 2 * d.nu) / (2 - 2 * d.nu)))
    else r:txt("La carga se reparte con pendiente 2 vertical a 1 horizontal; fuera del área repartida el incremento es 0.") end
    local tot, F = 0, {}
    local n, z = function(v) return U.n("long", v) end, d.z
    for i, c in ipairs(C) do
      local s = E.uno(c, d.x, d.y, z, met)
      local dx, dy = d.x - c.x, d.y - c.y
      tot = tot + s
      F[i] = { i, E.TIPOS[c.t], U.n(cq(c), c.q), U.n("pres", s), U.num(c.t > 2 and c.q ~= 0 and s / c.q or 0) }
      if c.t <= 2 then F[i][5] = "-" end
      local nom = "Δσ" .. i
      local q = U.n(cq(c), c.q)
      r:txt("Carga " .. i .. ": " .. E.TIPOS[c.t] .. ".")
      if met == 3 then
        local fm = ({ "P/z²", "q/z", "q·B/(B + z)", "q·B/2/(B + z)", "q(B + L)/(B + 2L + z)", "q·B·L/((B + z)(L + z))", "q·D²/(D + z)²", "q(D² - d²)/(D + z)²", "q·A/(√A + z)²" })[c.t]
        r:ec(nom, fm, s == 0 and "punto fuera del área repartida" or "q = " .. q .. ", z = " .. n(z), s, "pres")
      elseif c.t == 1 then
        local rr = math.sqrt(dx * dx + dy * dy)
        r:ec("r", "√(Δx² + Δy²)", nil, rr, "long")
        r:ec(nom, met == 1 and "3P/(2πz²)·1/(1 + (r/z)²)^2.5" or "P/(2πz²)·η/(η² + (r/z)²)^1.5", (met == 1 and "3·" or "") .. q .. "/(2π·" .. n(z) .. "²) · f(" .. U.num(rr / z) .. ")", s, "pres")
      elseif c.t == 2 then r:ec(nom, met == 1 and "2q/(πz)·1/(1 + (x/z)²)²" or "q/(πz)·η/(η² + (x/z)²)", (met == 1 and "2·" or "") .. q .. "/(π·" .. n(z) .. ") · f(" .. U.num(dx / z) .. ")", s, "pres")
      elseif c.t <= 5 then
        r:txt("Franja: se integra la solución de la carga lineal en el ancho; x = " .. n(dx) .. " desde el centro.")
        if c.t == 3 and met == 1 then
          local b1, b2 = math.atan((dx + c.b / 2) / z), math.atan((dx - c.b / 2) / z)
          r:ec("β", "atan((x + B/2)/z) - atan((x - B/2)/z)", nil, b1 - b2)
          r:ec("δ", "atan((x - B/2)/z)", nil, b2)
          r:ec(nom, "q/π·[β + sen β·cos(β + 2δ)]", q .. "/π·[" .. U.num(b1 - b2) .. " + " .. U.num(math.sin(b1 - b2) * math.cos(b1 + b2)) .. "]", s, "pres")
        else r:ec(nom, "q·I", q .. "·" .. U.num(s / c.q), s, "pres") end
      elseif c.t == 6 then
        local T, si = {}, { c.b / 2 - dx, c.b / 2 + dx }
        local sl = { c.l / 2 - dy, c.l / 2 + dy }
        local I = 0
        for a = 1, 2 do for b = 1, 2 do
          local v = E.esquina(si[a], sl[b], z, met); I = I + v
          T[#T + 1] = { #T + 1, U.num(si[a] / z), U.num(sl[b] / z), U.num(v) }
        end end
        r:txt("Se superponen 4 rectángulos con esquina común sobre el punto (m = b/z, n = l/z; negativo si se resta).")
        r:tabla({ "N.º", "m", "n", "I" }, T, "m")
        r:ec(nom, "q·ΣI", q .. "·" .. U.num(I), s, "pres")
      elseif c.t == 7 and dx == 0 and dy == 0 and met == 1 then
        r:ec(nom, "q[1 - 1/(1 + (R/z)²)^1.5]", q .. "·[1 - 1/(1 + (" .. n(c.b / 2) .. "/" .. n(z) .. ")²)^1.5]", s, "pres")
      else
        r:txt("Se integra el anillo elemental sobre el contorno del área.")
        r:ec(nom, "q·I", q .. "·" .. U.num(c.q ~= 0 and s / c.q or 0), s, "pres")
      end
      paso(0.02)
    end
    r:tit("Superposición")
    r:ec("Δσz", "ΣΔσi", nil, tot, "pres")
    r:titular("Δσz = " .. U.t("pres", tot))
    r:sec("Punto de evaluación")
    r:dato("Δσz", tot, "pres", "suma de " .. #C .. (#C == 1 and " carga" or " cargas"))
    r:tabla({ "N.º", "Tipo", "q, P", "Δσz (" .. U.et("pres") .. ")", "I" }, F, "r")
    -- estrato
    local zt, zb, zc = d.z1, d.z2, (d.z1 + d.z2) / 2
    local function f(z) return E.total(C, d.x, d.y, max(z, 1e-4), met) end
    local st, sm, sb = f(zt), f(zc), f(zb)
    local prom = (st + 4 * sm + sb) / 6
    local exa = M.simpson(f, zt, zb, 20) / (zb - zt)
    r:tit("Promedio en el estrato")
    r:ec("Δσprom", "(Δσt + 4Δσm + Δσb)/6", "(" .. U.n("pres", st) .. " + 4·" .. U.n("pres", sm) .. " + " .. U.n("pres", sb) .. ")/6", prom, "pres")
    r:sec("Promedio en el estrato")
    r:dato("Δσprom", prom, "pres", "Simpson, 3 puntos")
    r:dato("Integrado", exa, "pres", "20 intervalos")
    -- perfil
    local zs, ss, T = {}, {}, {}
    for i = 1, 40 do zs[i] = d.zm * i / 40; ss[i] = f(zs[i]); if i % 4 == 0 then T[#T + 1] = { U.n("long", zs[i]), U.n("pres", ss[i]) } end end
    paso(0.1)
    r:sec("Perfil bajo el punto")
    r:tabla({ "z (" .. U.et("long") .. ")", "Δσz (" .. U.et("pres") .. ")" }, T, "r")
    -- mallas de bulbos y planta, relativas a la mayor presión de contacto
    local qr = 0
    for _, c in ipairs(C) do if c.t > 2 then qr = max(qr, abs(c.q)) end end
    if qr == 0 then for _, c in ipairs(C) do qr = max(qr, abs(E.uno(c, c.x, c.y, d.zm / 4, met))) end end
    if qr == 0 then qr = 1 end
    local function malla(x0, x1, y0, y1, nx, ny, fn, a0, a1)
      local V, S = {}, {}
      for j = 1, ny do
        V[j] = {}
        for i = 1, nx do V[j][i] = fn(x0 + (x1 - x0) * (i - 1) / (nx - 1), y0 + (y1 - y0) * (j - 1) / (ny - 1)) / qr end
        paso(a0 + (a1 - a0) * j / ny)
      end
      for i, q in ipairs(NIV) do S[i] = G.isolineas(V, x0, (x1 - x0) / (nx - 1), y0, (y1 - y0) / (ny - 1), q) end
      return { S = S, x0 = x0, x1 = x1, y0 = y0, y1 = y1 }
    end
    local a, b = limites(C, "x")
    local m = max(0.8 * d.zm, 0.3 * (b - a))
    local bul = malla(a - m, b + m, -d.zm, -d.zm / 200, 37, 27, function(x, y) return E.total(C, x, d.y, -y, met) end, 0.1, 0.6)
    local ya, yb = limites(C, "y")
    local my = max(1.5 * d.z, 0.2 * (yb - ya))
    local mx = max(1.5 * d.z, 0.2 * (b - a))
    local pla = malla(a - mx, b + mx, ya - my, yb + my, 33, 27, function(x, y) return E.total(C, x, y, d.z, met) end, 0.6, 1)
    r.v = { C = C, zs = zs, ss = ss, bul = bul, pla = pla, qr = qr, prom = prom }
  end,
  vistas = {
    { "Bulbos de presión Δσz/q", function(g, d, v)
      local B = v.bul
      g:mundo(B.x0, B.x1, B.y0, 0, { 2, 2, 20, 2 })
      g:rect(B.x0 - 1e3, B.y0 - 1e3, B.x1 + 1e3, 0, { 247, 247, 252 })
      g:terreno(B.x0 - 1e3, B.x1 + 1e3, 0); dib_cargas(g, v.C)
      iso(g, B)
      g:raya(d.x, 0, d.x, B.y0); g:punto(d.x, -d.z)
      g:letra(7); g:txtp("q = " .. U.t("pres", v.qr) .. ", sección y = " .. U.t("long", d.y), g.x + 4, g.y + 1, G.GRIS)
    end },
    { "Planta: Δσz/q a la profundidad z", function(g, d, v)
      local B = v.pla
      g:mundo(B.x0, B.x1, B.y0, B.y1, { 2, 2, 12, 2 })
      planta(g, v.C); iso(g, B); g:punto(d.x, d.y)
      g:letra(7); g:txtp("z = " .. U.t("long", d.z) .. ", q = " .. U.t("pres", v.qr), g.x + 4, g.y + 1, G.GRIS)
    end },
    { "Perfil de Δσz", function(g, d, v)
      local x, y = {}, {}
      for i = 1, #v.zs do x[i], y[i] = U.val("pres", v.ss[i]), U.val("long", v.zs[i]) end
      g:xy({ s = { { x = x, y = y } }, inv = true, x0 = 0, y0 = 0, ex = "Δσz (" .. U.et("pres") .. ")", ey = "z (" .. U.et("long") .. ")", nx = "Δσz", ny = "z" })
    end },
  },
}
