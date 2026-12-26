-- mod/im1.lua - Línea de impulsión: diámetro económico y potencia.
local M = require("core.mate")
local F = require("core.fluido")
local U = require("ui.unidades")
local G = require("ui.graf")
return {
  cod = "BO1", nom = "Línea de impulsión", que = "Bresse y diámetro comercial más económico",
  datos = { { "Q", "Caudal", "caudal", 0.04, pos = true, desc = "Caudal de bombeo" }, { "h", "Horas al día", "hora", 16, pos = true, max = 24 }, { "K", "K de Bresse", nil, 1.2, pos = true, desc = "Entre 0.7 y 1.6" }, { "L", "Longitud", "long", 900, pos = true }, { "Hg", "Desnivel", "long", 45, min = 0 }, { "pf", "Presión llegada", "long", 2, min = 0 },
    { "C", "C Hazen-W.", nil, 130, pos = true }, { "k", "ΣK local", nil, 8, min = 0 }, { "n", "Eficiencia", "pct", 72, pos = true, max = 100 }, { "ta", "Tarifa", "kwh", 0.13, min = 0, desc = "Costo de la energía; use la moneda que quiera" }, { "i", "Interés anual", "pct", 8, min = 0 }, { "a", "Vida útil", "ano", 20, pos = true, desc = "AyA: bombas 10 a 15 años, conducción 25" },
    { "t", "Tubería: D y costo", tabla = { { "D", "D", "diam", 0.2, pos = true }, { "c", "Costo/m", "dinero", 40, min = 0 } }, filas = { { 0.1, 14 }, { 0.15, 26 }, { 0.2, 40 }, { 0.25, 56 }, { 0.3, 74 }, { 0.35, 93 }, { 0.4, 114 } }, max = 15 } },
  modelo = function(g)
    g:mundo(0, 12, -1, 9); g:rect(0, 0, 3, 1.5, { 190, 218, 255 }); g:linea({ 0, 2, 0, 0, 3, 0, 3, 2 }, G.NEGRO, true); g:rect(9, 6, 12, 7.5, { 190, 218, 255 }); g:linea({ 9, 8, 9, 6, 12, 6, 12, 8 }, G.NEGRO, true)
    g:linea({ 2, 0.8, 2, 2.6, 4, 2.6, 8, 7.8, 9.5, 7.8 }, G.GRIS, true); g:circ(4, 2.6, 0.7, G.ROJO, { 255, 255, 255 }); g:txt("B", 4, 2.6, G.ROJO, "c"); g:cota(11, 1.5, 11, 6, "Hg"); g:raya(3, 1.5, 11, 1.5)
  end,
  calc = function(d, r)
    local X = d.h / 24
    local D1 = d.K * math.sqrt(d.Q); local D2 = 1.3 * X ^ 0.25 * math.sqrt(d.Q)
    r:tit("Prediseño"); r:ec("D (Bresse)", "K·√Q", U.num(d.K) .. "·√" .. U.num(d.Q) .. " (m³/s)", D1, "diam"); r:ec("D (Bresse, bombeo parcial)", "1.3·X^(1/4)·√Q, X = horas/24", "X = " .. U.num(X), D2, "diam")
    local i = d.i / 100
    local fr = i > 0 and i * (1 + i) ^ d.a / ((1 + i) ^ d.a - 1) or 1 / d.a
    r:tit("Costo anual"); r:txt("Costo anual = FRC·costo de tubería + energía. H = Hg + hf + hL + presión de llegada. P = γ·Q·H/η."); r:ec("FRC", "i(1+i)^n/((1+i)^n - 1)", nil, fr)
    local T, mj, x, y, a, b = {}, nil, {}, {}, {}, {}
    local F2 = {}
    for k, f in ipairs(d.t) do F2[k] = f end
    table.sort(F2, function(p, q) return p.D < q.D end)
    for k, f in ipairs(F2) do
      local V = 4 * d.Q / (math.pi * f.D ^ 2)
      local hf = 10.674 * d.L * d.Q ^ 1.852 / (d.C ^ 1.852 * f.D ^ 4.871)
      local hl = d.k * V * V / 2 / F.g
      local H = d.Hg + hf + hl + d.pf
      local P = 9.79 * d.Q * H / (d.n / 100)
      local ce, ct = P * d.h * 365 * d.ta, fr * f.c * d.L
      local o = { D = f.D, V = V, hf = hf, hl = hl, H = H, P = P, ce = ce, ct = ct, c = ce + ct }
      if not mj or o.c < mj.c then mj = o end
      T[k] = { U.n("diam", f.D), U.n("vel", V, 3), U.n("long", hf + hl), U.n("long", H), U.n("pot", P), U.num(ct, 5), U.num(ce, 5), U.num(o.c, 5) }
      x[k], y[k], a[k], b[k] = U.val("diam", f.D), o.c, ct, ce
    end
    r:tabla({ "D (" .. U.et("diam") .. ")", "V", "Pérdidas", "H (" .. U.et("long") .. ")", "P (" .. U.et("pot") .. ")", "Tubería/año", "Energía/año", "Total/año" }, T)
    r:sec("Más económico de la lista"); r:dato("D", mj.D, "diam"); r:dato("V", mj.V, "vel"); r:dato("hf", mj.hf, "long"); r:dato("hL", mj.hl, "long"); r:dato("Altura de bombeo", mj.H, "long"); r:dato("Potencia al eje", mj.P, "pot"); r:dato("Costo anual", mj.c, nil, nil, 6)
    r:sec("Prediseño"); r:dato("D de Bresse", D1, "diam"); r:dato("D bombeo parcial", D2, "diam")
    r:cumple("velocidad de 0.60 a 5.0 m/s en conducción (AyA 4.10): V = " .. U.t("vel", mj.V), mj.V >= 0.6 and mj.V <= 5)
    if mj.D == F2[1].D or mj.D == F2[#F2].D then r:nota("El óptimo quedó en un extremo de la lista: agregue más diámetros.") end
    r:titular("D = " .. U.t("diam", mj.D)); r.v = { x = x, y = y, a = a, b = b, m = mj }
  end,
  vistas = { { "Costo anual por diámetro", function(g, d, v) g:xy({ s = { { x = v.x, y = v.y, nom = "total", pts = true }, { x = v.x, y = v.a, nom = "tubería" }, { x = v.x, y = v.b, nom = "energía" } }, marcas = { { U.val("diam", v.m.D), v.m.c, "mínimo" } }, y0 = 0, ex = "D (" .. U.et("diam") .. ")", ey = "Costo/año", nx = "D", ny = "costo" }) end } },
}
