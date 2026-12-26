-- mod/ca1.lua - Flujo uniforme, tirante crítico y energía específica.
local M = require("core.mate")
local C = require("core.canal")
local U = require("ui.unidades")
local G = require("ui.graf")
local S = {}
function S.datos(t) return { { "t", "Sección", C.TIPOS, t or 2 }, { "b", "Base", "long", 2, pos = true, si = function(d) return d.t < 3 end }, { "z", "Talud z (H:V)", nil, 1.5, min = 0, si = function(d) return d.t == 2 or d.t == 3 end }, { "D", "Diámetro", "long", 1.5, pos = true, si = function(d) return d.t == 4 end } } end
function S.une(a, b) local r = {}; for _, x in ipairs(a) do r[#r + 1] = x end; for _, x in ipairs(b) do r[#r + 1] = x end; return r end
function S.dibuja(g, d, ys)                                 -- ys = { { y, nombre, color } }
  local ym = 0
  for _, q in ipairs(ys) do ym = math.max(ym, q[1]) end
  local H = d.t == 4 and d.D or math.max(ym * 1.25, 0.3 * (d.t == 3 and 1 or d.b))
  local b, z = d.t == 3 and 0 or d.t == 4 and d.D or d.b, (d.t == 1 or d.t == 4) and 0 or d.z
  local w = b / 2 + z * H
  g:mundo(-w, w, 0, H, { 8, 34, 16, 16 })
  local a = ys[1] and math.min(ys[1][1], H) or H / 2
  if d.t == 4 then
    local p, th = {}, math.acos(math.max(-1, 1 - 2 * a / d.D))
    for i = 0, 20 do local q = -math.pi / 2 - th + 2 * th * i / 20; p[#p + 1] = d.D / 2 * math.cos(q); p[#p + 1] = d.D / 2 + d.D / 2 * math.sin(q) end
    g:pol(p, { 190, 218, 255 }); g:circ(0, d.D / 2, d.D / 2, G.NEGRO)
  else g:pol({ -b / 2, 0, b / 2, 0, b / 2 + z * a, a, -b / 2 - z * a, a }, { 190, 218, 255 }); g:linea({ -w, H, -b / 2, 0, b / 2, 0, w, H }, G.NEGRO, true) end
  g:letra(7)
  for i, q in ipairs(ys) do local x = d.t == 4 and math.sqrt(math.max(0, q[1] * (d.D - q[1]))) or b / 2 + z * q[1]; if q[1] <= H then g:linea({ -x, q[1], x, q[1] }, q[3]); g:txt(q[2], x, q[1], q[3], "i", 3, i % 2 == 0 and -10 or -3) end end
end
return {
  S = S, cod = "CA1", nom = "Flujo uniforme y crítico", que = "yn, Q, S o n; yc, energía y Froude",
  datos = S.une({ { "m", "Se busca", { "Tirante normal", "Caudal", "Pendiente", "Coeficiente" }, 1 }, { "me", "Fórmula", { "Manning", "Chézy" }, 1 } }, S.une(S.datos(), { { "Q", "Caudal", "caudal", 6, pos = true, si = function(d) return d.m ~= 2 end }, { "S", "Pendiente S0", nil, 0.001, pos = true, max = 1, si = function(d) return d.m ~= 3 end }, { "n", "n de Manning", nil, 0.015, pos = true, si = function(d) return d.m ~= 4 and d.me == 1 end }, { "C", "C de Chézy", nil, 60, pos = true, desc = "En m^½/s", si = function(d) return d.m ~= 4 and d.me == 2 end }, { "y", "Tirante", "long", 1.2, pos = true, si = function(d) return d.m ~= 1 end } })),
  modelo = function(g, d, v) S.dibuja(g, d, v and { { v.y, "yn", G.AZUL }, { v.yc, "yc", G.ROJO } } or { { d.m ~= 1 and d.y or d.t == 4 and d.D * 0.6 or 1, "y", G.AZUL } }) end,
  calc = function(d, r)
    local Q, s, k, y = d.Q, d.S, d.me == 1 and d.n or d.C, d.y
    if d.m ~= 1 then M.exige(d.t ~= 4 or y < d.D, "El tirante debe ser menor que el diámetro.") end
    r:txt(d.me == 1 and "Manning: Q = (1/n)·A·R^(2/3)·S^(1/2), en m y s." or "Chézy: Q = C·A·√(R·S).")
    if d.m == 1 then y = M.exige(C.normal(d, Q, s, k, d.me), "Ese caudal no cabe en la sección con flujo libre."); r:ec("yn", "raíz de Q(y) = " .. U.t("caudal", Q), nil, y, "long")
    elseif d.m == 2 then Q = C.Qn(d, y, s, k, d.me); r:ec("Q", "de la fórmula", nil, Q, "caudal")
    elseif d.m == 3 then s = C.Sf(d, Q, y, k, d.me); r:ec("S0", d.me == 1 and "[Q·n/(A·R^(2/3))]²" or "[Q/(C·A·√R)]²", nil, s)
    else local A, P = C.geo(d, y); local R = A / P; k = d.me == 1 and A * R ^ (2 / 3) * math.sqrt(s) / Q or Q / (A * math.sqrt(R * s)); r:ec(d.me == 1 and "n" or "C", d.me == 1 and "A·R^(2/3)·S^(1/2)/Q" or "Q/(A·√(R·S))", nil, k) end
    local A, P, T = C.geo(d, y)
    r:ec("A", ({ "b·y", "(b + z·y)·y", "z·y²", "D²/8·(θ - sen θ)" })[d.t], nil, A, "area"); r:ec("P", "perímetro mojado", nil, P, "long"); r:ec("R", "A/P", nil, A / P, "long"); r:ec("T", "ancho superficial", nil, T, "long")
    local V, Fr, yc = Q / A, C.Fr(d, Q, y), M.exige(C.critico(d, Q), "No se halló el tirante crítico.")
    r:ec("V", "Q/A", nil, V, "vel"); r:ec("Fr", "V/√(g·A/T)", nil, Fr); r:tit("Tirante crítico"); r:ec("yc", "Q²·T/(g·A³) = 1", nil, yc, "long")
    local Sc = C.Sf(d, Q, yc, k, d.me); r:ec("Sc", "pendiente con yn = yc", nil, Sc)
    local E = y + V * V / 2 / 9.81; r:ec("E", "y + V²/2g", nil, E, "long"); r:ec("Emín", "en yc", nil, C.E(d, Q, yc), "long")
    r:sec("Resultado"); if d.m == 1 then r:dato("yn", y, "long", nil, 5) elseif d.m == 2 then r:dato("Q", Q, "caudal", nil, 5) elseif d.m == 3 then r:dato("S0", s, nil, nil, 5) else r:dato(d.me == 1 and "n" or "C", k, nil, nil, 5) end
    r:dato("yc", yc, "long"); r:dato("Fr", Fr, nil, Fr < 0.99 and "subcrítico" or Fr > 1.01 and "supercrítico" or "crítico"); r:dato("V", V, "vel"); r:dato("Sc", Sc, nil, s < Sc and "pendiente suave" or "pendiente fuerte")
    r:sec("Sección"); r:dato("A", A, "area"); r:dato("P", P, "long"); r:dato("R", A / P, "long"); r:dato("T", T, "long"); r:dato("E", E, "long"); r:dato("Emín", C.E(d, Q, yc), "long"); r:dato("Corte medio γ·R·S", 9.79 * A / P * s, "esf")
    r:titular(d.m == 1 and "yn = " .. U.t("long", y) or d.m == 2 and "Q = " .. U.t("caudal", Q) or d.m == 3 and "S0 = " .. U.num(s) or (d.me == 1 and "n = " or "C = ") .. U.num(k)); r.v = { y = y, yc = yc, Q = Q, E = E, s = s, k = k, Fr = Fr }
  end,
  vistas = { { "Sección", function(g, d, v) S.dibuja(g, d, { { v.y, "yn", G.AZUL }, { v.yc, "yc", G.ROJO } }) end }, { "Energía específica", function(g, d, v)
    local x, y = {}, {}
    local hi = d.t == 4 and d.D * 0.98 or 3 * math.max(v.yc, v.y)
    for i = 0, 60 do local q = v.yc * 0.35 + (hi - v.yc * 0.35) * (i / 60) ^ 1.6; x[i + 1], y[i + 1] = U.val("long", C.E(d, v.Q, q)), U.val("long", q) end
    g:xy({ s = { { x = x, y = y } }, y0 = 0, x0 = 0, marcas = { { U.val("long", v.E), U.val("long", v.y), "yn" }, { U.val("long", C.E(d, v.Q, v.yc)), U.val("long", v.yc), "yc" } }, ex = "E (" .. U.et("long") .. ")", ey = "y (" .. U.et("long") .. ")", nx = "E", ny = "y" }) end },
    { "Caudal según el tirante", function(g, d, v) local x, y = {}, {}; local hi = d.t == 4 and d.D * 0.999 or 2 * v.y; for i = 1, 50 do local q = hi * i / 50; y[i] = U.val("long", q); x[i] = U.val("caudal", C.Qn(d, q, v.s, v.k, d.me)) end; g:xy({ s = { { x = x, y = y } }, x0 = 0, y0 = 0, marcas = { { U.val("caudal", v.Q), U.val("long", v.y), "actual" } }, ex = "Q (" .. U.et("caudal") .. ")", ey = "y (" .. U.et("long") .. ")", nx = "Q", ny = "y" }) end } },
}
