-- mod/np1.lua - NPSH y leyes de semejanza de una bomba.
local M = require("core.mate")
local F = require("core.fluido")
local U = require("ui.unidades")
local G = require("ui.graf")
return {
  cod = "BO2", nom = "NPSH y semejanza", que = "Cavitación en la succión, cambio de velocidad y rodete",
  datos = { { "Q", "Caudal", "caudal", 0.04, pos = true }, { "H", "Altura", "long", 50, pos = true }, { "P", "Potencia", "pot", 28, pos = true }, { "z", "Bomba sobre el agua", "long", 3, desc = "Negativo si la bomba está sumergida" }, { "hs", "Pérdidas succión", "long", 0.8, min = 0 }, { "nr", "NPSH requerido", "long", 3.5, min = 0 }, { "alt", "Altitud", "long", 1170, min = -400, max = 8000, desc = "San José: 1170 m" }, { "T", "Agua a", "temp", 20, min = 0, max = 100 },
    { "n1", "Velocidad N1", "rpm", 1750, pos = true }, { "n2", "Velocidad N2", "rpm", 1450, pos = true }, { "d", "D2/D1 rodete", nil, 1, pos = true, max = 3 } },
  modelo = function(g, d)
    g:mundo(0, 10, -3, 7); g:rect(0, -2, 6, 1, { 190, 218, 255 }); g:linea({ 0, 2, 0, -2, 6, -2, 6, 2 }, G.NEGRO, true); g:agua(0, 6, 1); g:linea({ 3, -1, 3, 4, 6.4, 4 }, G.GRIS, true); g:circ(7, 4, 0.8, G.ROJO, { 255, 255, 255 }); g:txt("B", 7, 4, G.ROJO, "c"); g:cota(8.5, 1, 8.5, 4, "z")
  end,
  calc = function(d, r)
    local ag = F.agua(d.T); local pa = F.patm(d.alt)
    r:tit("NPSH disponible"); r:ec("patm", "101.325·(1 - 2.25577e-5·altitud)^5.2559", nil, pa, "pres"); r:ec("pv", "a " .. U.num(d.T) .. " °C", nil, ag.pv, "pres")
    local nd = (pa - ag.pv) / ag.gam - d.z - d.hs
    r:ec("NPSHd", "(patm - pv)/γ - z - hs", nil, nd, "long")
    local zm = (pa - ag.pv) / ag.gam - d.hs - d.nr
    r:ec("z máxima", "(patm - pv)/γ - hs - NPSHr", nil, zm, "long")
    local k, e = d.n2 / d.n1, d.d
    r:tit("Semejanza"); r:ec("Q2", "Q1·(N2/N1)·(D2/D1)³", nil, d.Q * k * e ^ 3, "caudal"); r:ec("H2", "H1·(N2/N1)²·(D2/D1)²", nil, d.H * k ^ 2 * e ^ 2, "long"); r:ec("P2", "P1·(N2/N1)³·(D2/D1)⁵", nil, d.P * k ^ 3 * e ^ 5, "pot")
    local ns = d.n1 * math.sqrt(d.Q) / d.H ^ 0.75
    r:ec("ns", "N·√Q/H^(3/4)", "con m³/s y m", ns)
    r:sec("Succión"); r:dato("NPSH disponible", nd, "long"); r:dato("NPSH requerido", d.nr, "long"); r:dato("z máxima", zm, "long", "sin margen"); r:sec("Con N2 y D2"); r:dato("Q2", d.Q * k * e ^ 3, "caudal"); r:dato("H2", d.H * k * k * e * e, "long"); r:dato("P2", d.P * k ^ 3 * e ^ 5, "pot")
    r:sec("Otros"); r:dato("Eficiencia", 100 * ag.gam * d.Q * d.H / d.P, "pct"); r:dato("ns", ns, nil, ns < 40 and "radial" or ns < 160 and "mixta" or "axial")
    r:cumple("NPSH disponible mayor que el requerido", nd > d.nr); r:titular("NPSHd = " .. U.t("long", nd)); r.v = { nd = nd, zm = zm, Q2 = d.Q * k * e ^ 3, H2 = d.H * k * k * e * e }
  end,
  vistas = { { "NPSH según la altura de la bomba", function(g, d, v) local x, a, b = {}, {}, {}; for i = 0, 20 do local z = -2 + (math.max(v.zm, d.z) + 4) * i / 20; x[i + 1] = U.val("long", z); a[i + 1] = U.val("long", v.nd + d.z - z); b[i + 1] = U.val("long", d.nr) end
    g:xy({ s = { { x = x, y = a, nom = "disponible" }, { x = x, y = b, nom = "requerido" } }, marcas = { { U.val("long", d.z), U.val("long", v.nd), "actual" } }, ex = "z de la bomba (" .. U.et("long") .. ")", ey = "NPSH (" .. U.et("long") .. ")", nx = "z", ny = "NPSH" }) end } },
}
