-- mod/ch1.lua - Chimenea de equilibrio: oscilación en masa.
local M = require("core.mate")
local F = require("core.fluido")
local U = require("ui.unidades")
local G = require("ui.graf")
return {
  cod = "TR2", nom = "Chimenea de equilibrio", que = "Oscilación del nivel al cerrar o abrir",
  datos = { { "m", "Maniobra", { "Cierre brusco", "Apertura brusca" }, 1 }, { "L", "L del túnel", "long", 2000, pos = true }, { "D", "D del túnel", "long", 2.5, pos = true }, { "Dc", "D de la chimenea", "long", 8, pos = true }, { "Q", "Caudal", "caudal", 10, pos = true }, { "f", "f", nil, 0.015, min = 0 }, { "K", "ΣK local", nil, 0.5, min = 0 } },
  modelo = function(g)
    g:mundo(0, 14, -1, 9); g:rect(0, 3, 3, 7, { 190, 218, 255 }); g:linea({ 0, 8, 0, 3, 9, 3, 12, 0 }, G.NEGRO, true); g:linea({ 3, 8, 3, 4, 7, 4, 7, 9 }, G.NEGRO, true); g:linea({ 9, 9, 9, 4, 12.5, 0.6 }, G.NEGRO, true)
    g:rect(7.1, 3.1, 8.9, 6.2, { 190, 218, 255 }); g:agua(0, 3, 7); g:raya(3, 7, 11, 7); g:cota(10, 6.2, 10, 7, "z")
  end,
  calc = function(d, r, paso)
    local A, As = math.pi * d.D ^ 2 / 4, math.pi * d.Dc ^ 2 / 4
    local V0 = d.Q / A
    local c = (d.f * d.L / d.D + d.K + 1) / 2 / F.g
    r:ec("V", "Q/A", nil, V0, "vel")
    local Z = V0 * math.sqrt(d.L * A / (F.g * As)); local T = 2 * math.pi * math.sqrt(d.L * As / (F.g * A))
    r:tit("Sin fricción"); r:ec("Z*", "V·√(L·A/(g·As))", nil, Z, "long"); r:ec("T", "2π·√(L·As/(g·A))", nil, T, "tiempo")
    r:tit("Con fricción, por integración numérica"); r:txt("dV/dt = -(g/L)·(z + c·V·|V|),  dz/dt = (A·V - Q)/As, con c = (f·L/D + ΣK + 1)/2g y z sobre el nivel del embalse. Runge-Kutta de cuarto orden.")
    r:ec("c·V²", "pérdida en régimen permanente", nil, c * V0 * V0, "long")
    local q = d.m == 1 and 0 or d.Q
    local v, z = d.m == 1 and V0 or 0, d.m == 1 and -c * V0 * V0 or 0
    local n = 600; local h = 3 * T / n
    local X, Y, mx, mn, tx, tn = { 0 }, { z }, z, z, 0, 0
    local function fv(a, b) return -F.g / d.L * (b + c * a * math.abs(a)) end
    local function fz(a) return (A * a - q) / As end
    for i = 1, n do
      local a1, b1 = fv(v, z), fz(v); local a2, b2 = fv(v + h / 2 * a1, z + h / 2 * b1), fz(v + h / 2 * a1)
      local a3, b3 = fv(v + h / 2 * a2, z + h / 2 * b2), fz(v + h / 2 * a2); local a4, b4 = fv(v + h * a3, z + h * b3), fz(v + h * a3)
      v, z = v + h / 6 * (a1 + 2 * a2 + 2 * a3 + a4), z + h / 6 * (b1 + 2 * b2 + 2 * b3 + b4)
      if z > mx then mx, tx = z, i * h end; if z < mn then mn, tn = z, i * h end
      if i % 3 == 0 then X[#X + 1] = i * h; Y[#Y + 1] = z end
      if i % 50 == 0 then paso(i / n) end
    end
    r:sec("Resultado"); r:dato("Subida máxima", mx, "long", "sobre el embalse, t = " .. U.num(tx) .. " s"); r:dato("Bajada máxima", mn, "long", "t = " .. U.num(tn) .. " s"); r:dato("Z* sin fricción", Z, "long"); r:dato("Período", T, "tiempo")
    if d.f > 0 then
      local H = d.L * A / (2 * F.g * c * As); r:nota("Thoma: para una central, la chimenea debe tener As > L·A/(2g·c·H), con H la carga neta. Aquí, estable si H > " .. U.t("long", H) .. ".")
    end
    r:titular("z máx = " .. U.t("long", mx)); r.v = { X = X, Y = Y, mx = mx, mn = mn, Z = Z, T = T }
  end,
  vistas = { { "Nivel en la chimenea", function(g, d, v) local y = {}; for i, h in ipairs(v.Y) do y[i] = U.val("long", h) end; g:xy({ s = { { x = v.X, y = y } }, x0 = 0, ex = "t (s)", ey = "z sobre el embalse (" .. U.et("long") .. ")", nx = "t", ny = "z" }) end } },
}
