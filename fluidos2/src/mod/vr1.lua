-- mod/vr1.lua - Volumen de regulación con la curva de consumo de 24 horas.
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local PAT = { 0.35, 0.3, 0.3, 0.35, 0.6, 1.05, 1.5, 1.6, 1.45, 1.35, 1.3, 1.35, 1.4, 1.2, 1.05, 1, 1.05, 1.25, 1.4, 1.3, 1.05, 0.8, 0.6, 0.4 }
local fil = {}
for i = 1, 24 do fil[i] = { PAT[i] } end
return {
  cod = "AB2", nom = "Volumen de regulación", que = "Curva de masas con suministro continuo o por bombeo",
  datos = { { "Q", "Q promedio diario", "caudal", 0.02, pos = true }, { "c", "Consumo por hora", tabla = { { "k", "Q/Qprom", nil, 1, min = 0, desc = "Fila 1: de 0 a 1 h; fila 24: de 23 a 24 h" } }, filas = fil, min = 24, max = 24, desc = "Curva de muestra: cámbiela por la medida" }, { "m", "Suministro", { "24 horas", "Por horas" }, 1 }, { "h1", "Desde la hora", "hora", 5, min = 0, max = 23, si = function(d) return d.m == 2 end }, { "h2", "Hasta la hora", "hora", 21, pos = true, max = 24, si = function(d) return d.m == 2 end } },
  modelo = function(g, d) g:mundo(0, 24, -3, 15, { 6, 6, 14, 14 }); for i, f in ipairs(d.c) do g:rect(i - 1, 0, i - 0.1, f.k * 7, { 90, 150, 235 }) end; g:linea({ 0, 7, 24, 7 }, G.ROJO); g:letra(7); g:txt("Q/Qprom por hora", 12, 14, G.NEGRO, "c"); g:txt("0", 0, 0, G.NEGRO, "i", 0, 2); g:txt("24 h", 24, 0, G.NEGRO, "d", 0, 2) end,
  calc = function(d, r)
    local s = 0
    for _, f in ipairs(d.c) do s = s + f.k end
    M.exige(s > 0, "Escriba el consumo por hora.")
    M.exige(d.m == 1 or d.h2 > d.h1, "La hora final debe ser mayor que la inicial.")
    if math.abs(s - 24) > 0.01 then r:txt("Los coeficientes suman " .. U.num(s) .. "; se ajustan para que el promedio sea 1.") end
    local V = d.Q * 3600
    local ac, as, T, mx, mn, hx, hn, X, A, B, D = 0, 0, {}, 0, 0, 0, 0, { 0 }, { 0 }, { 0 }, { 0 }
    local dur = d.m == 1 and 24 or d.h2 - d.h1
    r:ec("Q de suministro", d.m == 1 and "QPD" or "QPD·24/horas", nil, d.Q * 24 / dur, "caudal")
    for i, f in ipairs(d.c) do
      local c = f.k * 24 / s * V
      local q = d.m == 1 and V or math.max(0, math.min(i, d.h2) - math.max(i - 1, d.h1)) / dur * 24 * V
      ac, as = ac + c, as + q
      local z = as - ac
      if z > mx then mx, hx = z, i end; if z < mn then mn, hn = z, i end
      T[i] = { i, U.n("vol", c), U.n("vol", q), U.n("vol", ac), U.n("vol", as), U.n("vol", z) }
      X[i + 1], A[i + 1], B[i + 1], D[i + 1] = i, U.val("vol", ac), U.val("vol", as), U.val("vol", z)
    end
    r:txt("Diferencia acumulada = suministro - consumo. El volumen es la mayor menos la menor.")
    r:tabla({ "Hora", "Consumo", "Suministro", "Σ consumo", "Σ sumin.", "Dif. (" .. U.et("vol") .. ")" }, T)
    local v = mx - mn
    r:ec("V", "máx - mín", U.n("vol", mx) .. " - (" .. U.n("vol", mn) .. ")", v, "vol")
    r:sec("Resultado"); r:dato("V de regulación", v, "vol"); r:dato("Del volumen diario", 100 * v / (24 * V), "pct"); r:dato("Lleno a las", hx, "hora"); r:dato("Vacío a las", hn, "hora"); r:dato("Volumen inicial", -mn, "vol", "a las 0 h"); r:dato("Norma AyA (14%)", 0.14 * 24 * V, "vol", "si no hay curva medida")
    r:titular("V = " .. U.t("vol", v)); r.v = { X = X, A = A, B = B, D = D, v = v }
  end,
  vistas = { { "Curva de masas", function(g, d, v) g:xy({ s = { { x = v.X, y = v.A, nom = "consumo" }, { x = v.X, y = v.B, nom = "suministro" } }, x0 = 0, x1 = 24, y0 = 0, ex = "Hora", ey = "V (" .. U.et("vol") .. ")", nx = "h", ny = "V" }) end }, { "Diferencia acumulada", function(g, d, v) g:xy({ s = { { x = v.X, y = v.D } }, x0 = 0, x1 = 24, ex = "Hora", ey = "Dif. (" .. U.et("vol") .. ")", nx = "h", ny = "dif" }) end } },
}
