-- mod/po1.lua - Abastecimiento: población, caudales de diseño y almacenamiento (norma AyA 2017-281).
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local MET = { "Aritmético", "Geométrico", "Wappaus", "Tasa escrita" }
local DOT = { 200, 250, 300, 250 }
local function proy(d, met, C, t)
  local a, b = C[1], C[#C]
  local dt = b.a - a.a
  if met == 1 then return b.p + (b.p - a.p) / dt * (t - b.a) end
  if met == 2 then return b.p * (b.p / a.p) ^ ((t - b.a) / dt) end
  if met == 3 then local i = 200 * (b.p - a.p) / (dt * (b.p + a.p)); local x = i * (t - a.a); if x >= 190 then return nil end; return a.p * (200 + x) / (200 - x) end
  return b.p * (1 + d.r / 100) ^ (t - b.a)
end
return {
  proy = proy, cod = "AB1", nom = "Población y caudales", que = "Proyección, QPD, QMD, QMH y tanque, norma AyA",
  datos = { { "c", "Censos", tabla = { { "a", "Año", nil, 2011, desc = "Año del censo" }, { "p", "Población", "hab", 5000, pos = true } }, filas = { { 2000, 3850 }, { 2011, 4920 }, { 2022, 5760 } }, max = 12 }, { "m", "Método", MET, 2 }, { "r", "Tasa anual", "pct", 1.5, min = -10, max = 15, si = function(d) return d.m == 4 end },
    { "a0", "Año inicial", nil, 2027 }, { "n", "Período", "ano", 25, pos = true, max = 100, desc = "AyA: 25 años en conducción y tanque, 20 en distribución" },
    { "z", "Zona", { "Rural", "Urbana", "Costera", "Metropolitana", "Otra" }, 2, desc = "Dotación bruta AyA: 200, 250, 300 y 250 L/hab/día" }, { "d", "Dotación", "dot", 250, pos = true, si = function(d) return d.z == 5 end }, { "f1", "FMD", nil, 1.2, pos = true, desc = "Factor máximo diario, AyA 4.4" }, { "f2", "FMH", nil, 1.8, pos = true, desc = "Factor máximo horario, AyA 4.4: QMH = FMH·QMD" },
    { "vr", "Regulación", "pct", 14, min = 0, desc = "AyA 4.9.2: 14% del volumen promedio diario" }, { "vi", "Interrupciones", "hora", 4, min = 0, desc = "AyA 4.9.2: al menos 4 h del promedio diario" }, { "qi", "Q de incendio", "caudal", 0, min = 0, desc = "Lo fija el Cuerpo de Bomberos" }, { "ti", "Duración incendio", "hora", 2, min = 0 } },
  modelo = function(g, d)
    g:mundo(0, 10, -1, 9); g:rect(3, 5.3, 7, 7.5, { 190, 218, 255 }); g:linea({ 3, 8, 3, 5, 7, 5, 7, 8 }, G.NEGRO, true); g:linea({ 3.5, 5, 2.8, 1 }, G.NEGRO); g:linea({ 6.5, 5, 7.2, 1 }, G.NEGRO); g:linea({ 5, 5, 5, 0.4, 9, 0.4 }, G.AZUL, true)
    for _, x in ipairs({ 0.3, 8 }) do g:rect(x, 1, x + 1.6, 2.4, { 224, 196, 150 }, G.NEGRO); g:pol({ x - 0.2, 2.4, x + 1.8, 2.4, x + 0.8, 3.4 }, G.ROJO) end; g:linea({ 0, 1, 10, 1 })
  end,
  calc = function(d, r)
    local C = {}
    for i, f in ipairs(d.c) do C[i] = f end
    table.sort(C, function(a, b) return a.a < b.a end)
    M.exige(#C >= 2 or d.m == 4, "Escriba al menos dos censos.")
    for i = 2, #C do M.exige(C[i].a > C[i - 1].a, "Hay dos censos del mismo año.") end
    local tf = d.a0 + d.n
    local a, b = C[1], C[#C]
    r:tit("Población")
    if d.m == 1 then r:ec("k", "(P2 - P1)/(t2 - t1)", "(" .. b.p .. " - " .. a.p .. ")/(" .. b.a .. " - " .. a.a .. ")", (b.p - a.p) / (b.a - a.a)); r:txt("P = P2 + k·(t - t2)")
    elseif d.m == 2 then r:ec("r", "(P2/P1)^(1/(t2 - t1)) - 1", nil, 100 * ((b.p / a.p) ^ (1 / (b.a - a.a)) - 1), "pct"); r:txt("P = P2·(1 + r)^(t - t2)")
    elseif d.m == 3 then r:ec("i", "200·(P2 - P1)/[(t2 - t1)·(P2 + P1)]", nil, 200 * (b.p - a.p) / ((b.a - a.a) * (b.p + a.p)), "pct"); r:txt("P = P1·[200 + i(t - t1)]/[200 - i(t - t1)]")
    else r:txt("P = P2·(1 + r)^(t - t2), con r = " .. U.num(d.r) .. "%") end
    r:txt("P1 y P2 son el primer y el último censo.")
    local P = M.exige(proy(d, d.m, C, tf), "Wappaus no sirve para ese plazo: el producto i·t llega a 200.")
    M.exige(P > 0, "La población proyectada no es positiva.")
    P = math.ceil(P - 1e-6)
    r:ec("P(" .. U.num(tf, 6) .. ")", "población de diseño", nil, P, "hab", 7)
    local dt = DOT[d.z] or d.d
    local q = P * dt / 1000 / 86400
    r:tit("Caudales"); r:ec("QPD", "P·dotación/86400", P .. "·" .. U.num(dt) .. "/86400", q, "caudal")
    local qd, qh = d.f1 * q, d.f1 * d.f2 * q
    r:ec("QMD", "FMD·QPD", U.num(d.f1) .. "·" .. U.n("caudal", q), qd, "caudal"); r:ec("QMH", "FMH·QMD", U.num(d.f2) .. "·" .. U.n("caudal", qd), qh, "caudal")
    local v = q * 86400
    local v1, v2, v3 = d.vr / 100 * v, d.vi * 3600 * q, d.qi * d.ti * 3600
    r:tit("Almacenamiento"); r:ec("V diario", "QPD·86400", nil, v, "vol"); r:ec("V regulación", U.num(d.vr) .. "% del V diario", nil, v1, "vol"); r:ec("V interrupciones", "QPD·" .. U.num(d.vi) .. " h", nil, v2, "vol"); if v3 > 0 then r:ec("V incendio", "Qi·ti", nil, v3, "vol") end; r:ec("V total", "suma", nil, v1 + v2 + v3, "vol")
    r:sec("En " .. U.num(tf, 6)); r:dato("Población", P, "hab", MET[d.m]:lower(), 7); r:dato("Dotación", dt, "dot"); r:dato("QPD", q, "caudal", "promedio diario"); r:dato("QMD", qd, "caudal", "conducción, producción"); r:dato("QMH", qh, "caudal", "distribución")
    r:sec("Tanque"); r:dato("Regulación", v1, "vol"); r:dato("Interrupciones", v2, "vol"); r:dato("Incendio", v3, "vol"); r:dato("Total", v1 + v2 + v3, "vol")
    if d.qi == 0 then r:nota("Falta el caudal de incendio: consúltelo en la normativa del Cuerpo de Bomberos.") end
    local T = {}
    for i = 0, 5 do local t = d.a0 + d.n * i / 5; T[i + 1] = { U.num(t, 5) }; for k = 1, 4 do local p = (#C >= 2 or k == 4) and proy(d, k, C, t); T[i + 1][k + 1] = p and p > 0 and U.num(math.ceil(p), 7) or "-" end end
    r:tabla({ "Año", "Aritm.", "Geom.", "Wappaus", "Tasa" }, T)
    r:titular("QMD = " .. U.t("caudal", qd)); r.v = { P = P, q = q, qd = qd, qh = qh, V = v1 + v2 + v3, C = C, tf = tf }
  end,
  vistas = { { "Población", function(g, d, v)
    local s = {}
    for k = 1, 4 do
      if #v.C >= 2 or k == 4 then
        local x, y = {}, {}
        for i = 0, 30 do local t = v.C[#v.C].a + (v.tf - v.C[#v.C].a) * i / 30; local p = proy(d, k, v.C, t); if p and p > 0 then x[#x + 1], y[#y + 1] = t, p end end
        if #x > 1 then s[#s + 1] = { x = x, y = y, nom = ({ "aritm.", "geom.", "Wapp.", "tasa" })[k], raya = k ~= d.m }; if k == d.m then s.l = #s end end
      end
    end
    local x, y = {}, {}
    for i, c in ipairs(v.C) do x[i], y[i] = c.a, c.p end
    s[#s + 1] = { x = x, y = y, pts = true, linea = false, c = G.NEGRO, nom = "censos" }
    g:xy({ s = s, lee = s.l, marcas = { { v.tf, v.P, U.num(v.P, 7) } }, ex = "Año", ey = "Hab.", nx = "año", ny = "P" })
  end } },
}
