-- mod/ca2.lua - Tirantes alternos y conjugados, resalto y grada.
local M = require("core.mate")
local C = require("core.canal")
local U = require("ui.unidades")
local G = require("ui.graf")
local S = require("mod.ca1").S
return {
  cod = "CA2", nom = "Alternos, resalto y grada", que = "Energía y fuerza específica desde un tirante",
  datos = S.une(S.datos(1), { { "Q", "Caudal", "caudal", 8, pos = true }, { "y", "Tirante conocido", "long", 0.4, pos = true }, { "dz", "Grada Δz", "long", 0.1, desc = "+ sube el fondo, - baja; 0 si no hay" } }),
  modelo = function(g, d, v) S.dibuja(g, d, v and { { v.y2, "conj.", G.ROJO }, { d.y, "y", G.AZUL } } or { { d.y, "y", G.AZUL } }) end,
  calc = function(d, r)
    M.exige(d.t ~= 4 or d.y < d.D, "El tirante debe ser menor que el diámetro.")
    local yc = M.exige(C.critico(d, d.Q), "El caudal no cabe en la sección.")
    local A = C.geo(d, d.y); local V = d.Q / A
    local Fr, E, F = C.Fr(d, d.Q, d.y), C.E(d, d.Q, d.y), C.M(d, d.Q, d.y)
    r:ec("V", "Q/A", nil, V, "vel"); r:ec("Fr", "V/√(g·A/T)", nil, Fr); r:ec("yc", "Q²·T/(g·A³) = 1", nil, yc, "long"); r:ec("E", "y + V²/2g", nil, E, "long"); r:ec("M", "Q²/(g·A) + ȳ·A", nil, F, "vol")
    local ya = C.alterno(d, d.Q, d.y); local y2 = C.conjugado(d, d.Q, d.y)
    M.exige(y2 and ya, "El tirante conjugado no cabe en el conducto.")
    r:tit("Misma energía"); r:ec("y alterno", "E(y) = E", nil, ya, "long"); r:tit("Misma fuerza específica: resalto"); if d.t == 1 then r:txt("Rectangular: y2 = (y1/2)·[√(1 + 8·Fr1²) - 1].") end; r:ec("y conjugado", "M(y) = M", nil, y2, "long")
    local a, b = math.min(d.y, y2), math.max(d.y, y2); local dE, F1 = C.E(d, d.Q, a) - C.E(d, d.Q, b), C.Fr(d, d.Q, a)
    r:ec("ΔE", "E1 - E2", nil, dE, "long")
    r:sec("Tirante dado"); r:dato("Fr", Fr, nil, Fr < 1 and "subcrítico" or "supercrítico"); r:dato("yc", yc, "long"); r:dato("E", E, "long"); r:dato("y alterno", ya, "long")
    r:sec("Resalto"); r:dato("y1", a, "long"); r:dato("y2", b, "long"); r:dato("Fr1", F1, nil, F1 < 1.7 and "ondular" or F1 < 2.5 and "débil" or F1 < 4.5 and "oscilante" or F1 < 9 and "estable" or "fuerte"); r:dato("ΔE", dE, "long"); r:dato("Potencia disipada", 9.79 * d.Q * dE, "pot"); r:dato("Longitud", 6.9 * (b - a), "long", "6.9·(y2 - y1)"); r:dato("Eficiencia E2/E1", 100 * C.E(d, d.Q, b) / C.E(d, d.Q, a), "pct")
    local yg
    if d.dz ~= 0 then
      local E2, Em = E - d.dz, C.E(d, d.Q, yc)
      r:tit("Grada"); r:ec("E2", "E1 - Δz", nil, E2, "long"); r:sec("Sobre la grada")
      if E2 < Em then r:nota("La grada es más alta que la máxima (" .. U.t("long", E - Em) .. "): hay flujo crítico sobre ella y el agua se represa."); yg = yc
      else
        local function f(u) return C.E(d, d.Q, u) - E2 end
        if d.y > yc then local h = 2 * math.max(yc, E2); if d.t == 4 then h = d.D * 0.999 end; yg = M.raiz(f, yc, h, 80) else local l = yc / 2; while f(l) < 0 do l = l / 2 end; yg = M.raiz(f, l, yc, 80) end
        yg = yg or yc
        r:ec("y2", "E(y2) = E2, mismo régimen", nil, yg, "long"); r:dato("y2", yg, "long"); r:dato("Cambio del nivel", yg + d.dz - d.y, "long")
      end
      r:dato("Δz máxima", E - Em, "long", "sin represar")
    end
    r:titular("y2 = " .. U.t("long", y2)); r.v = { yc = yc, ya = ya, y2 = y2, E = E, F = F, yg = yg }
  end,
  vistas = { { "Energía específica", function(g, d, v) local x, y = {}, {}; local hi = d.t == 4 and d.D * 0.98 or 1.3 * math.max(v.ya, d.y, v.y2); local lo = math.min(v.ya, d.y, v.yc * 0.5) * 0.95; for i = 0, 60 do local q = lo + (hi - lo) * (i / 60) ^ 1.6; x[i + 1], y[i + 1] = U.val("long", C.E(d, d.Q, q)), U.val("long", q) end
      g:xy({ s = { { x = x, y = y } }, y0 = 0, x0 = 0, marcas = { { U.val("long", v.E), U.val("long", d.y), "y" }, { U.val("long", v.E), U.val("long", v.ya), "alterno" }, { U.val("long", C.E(d, d.Q, v.yc)), U.val("long", v.yc), "yc" } }, ex = "E (" .. U.et("long") .. ")", ey = "y (" .. U.et("long") .. ")", nx = "E", ny = "y" }) end },
    { "Fuerza específica", function(g, d, v) local x, y = {}, {}; local hi = d.t == 4 and d.D * 0.98 or 1.3 * math.max(d.y, v.y2); local lo = math.min(d.y, v.y2) * 0.9; for i = 0, 60 do local q = lo + (hi - lo) * i / 60; x[i + 1], y[i + 1] = U.val("vol", C.M(d, d.Q, q)), U.val("long", q) end
      g:xy({ s = { { x = x, y = y } }, y0 = 0, marcas = { { U.val("vol", v.F), U.val("long", d.y), "y" }, { U.val("vol", v.F), U.val("long", v.y2), "conjugado" } }, ex = "M (" .. U.et("vol") .. ")", ey = "y (" .. U.et("long") .. ")", nx = "M", ny = "y" }) end } },
}
