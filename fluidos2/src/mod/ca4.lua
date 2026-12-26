-- mod/ca4.lua - Vertedores y compuerta plana: caudal o carga.
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local TIP = { "Rectangular", "Triangular", "Cipolletti", "Cresta ancha", "Cimacio", "Compuerta plana" }
local g2 = math.sqrt(2 * 9.81)
return {
  cod = "CA4", nom = "Vertedores y compuerta", que = "Q con la carga, o la carga para un Q",
  datos = { { "t", "Tipo", TIP, 1 }, { "m", "Se busca", { "Caudal", "Carga" }, 1 }, { "L", "Longitud de cresta", "long", 2, pos = true, si = function(d) return d.t ~= 2 end }, { "th", "Ángulo del vértice", "ang", 90, pos = true, max = 170, si = function(d) return d.t == 2 end }, { "n", "Contracciones", { "0", "1", "2" }, 1, si = function(d) return d.t == 1 end },
    { "h", "Carga h", "long", 0.35, pos = true, si = function(d) return d.m == 1 end, desc = "Sobre la cresta; en la compuerta, tirante aguas arriba" }, { "Q", "Caudal", "caudal", 0.8, pos = true, si = function(d) return d.m == 2 end }, { "P", "Altura de cresta", "long", 1, pos = true, si = function(d) return d.t ~= 6 end }, { "a", "Abertura", "long", 0.2, pos = true, si = function(d) return d.t == 6 end },
    { "C", "Coef. (0: típico)", nil, 0, min = 0, desc = "Cd; en cimacio, C (2.18 típico, m^½/s)" }, { "B", "Ancho del canal", "long", 3, pos = true, si = function(d) return d.t ~= 6 and d.t ~= 2 and d.t ~= 3 end, desc = "Para la velocidad de llegada" }, { "va", "Velocidad llegada", { "No", "Sí" }, 1, si = function(d) return d.t == 1 or d.t == 4 or d.t == 5 end } },
  modelo = function(g, d)
    g:mundo(0, 12, -1, 8)
    if d.t == 6 then g:rect(0, 0, 5, 5.5, { 190, 218, 255 }); g:rect(5.3, 0, 12, 0.8, { 190, 218, 255 }); g:rect(5, 1.2, 5.3, 7, G.GRIS); g:linea({ 0, 0, 12, 0 }, G.NEGRO, true); g:agua(0, 5, 5.5); g:cota(2, 0, 2, 5.5, "h"); g:txt("a", 5.6, 0.9)
    else
      g:pol(d.t == 4 and { 5, 0, 5, 3.5, 9, 3.5, 9, 0 } or d.t == 5 and { 5, 0, 5, 3, 5.6, 3.5, 6.6, 3.2, 8.5, 0.5, 9, 0 } or { 5, 0, 5, 3.5, 5.4, 3, 5.4, 0 }, G.CONC, G.NEGRO); g:rect(0, 0, 4.95, 5.2, { 190, 218, 255 }); g:agua(0, 4.9, 5.2); g:raya(2, 3.5, 5, 3.5); g:cota(2.5, 3.5, 2.5, 5.2, "h"); g:cota(1, 0, 1, 3.5, "P"); g:linea({ 0, 0, 12, 0 }, G.NEGRO, true)
      local p = {}; for i = 0, 8 do p[#p + 1] = 5 + (d.t == 4 and 4 or 0) + i * 0.35; p[#p + 1] = 4.6 - 0.065 * i * i end; if d.t < 4 then g:linea(p, G.AZUL, true) end
    end
  end,
  calc = function(d, r)
    local function cd(h)
      if d.C > 0 then return d.C end
      if d.t == 1 then return d.n == 1 and 0.611 + 0.075 * h / d.P or 0.623 elseif d.t == 2 then return 0.585 elseif d.t == 3 then return 0.63 elseif d.t == 4 then return 0.85 elseif d.t == 5 then return 2.18 end
      return 0.61 / math.sqrt(1 + 0.61 * d.a / h)
    end
    local function q0(h, H)                                  -- h carga estática, H con velocidad de llegada
      local C = cd(h)
      if d.t == 1 then return 2 / 3 * C * g2 * math.max(0, d.L - 0.1 * (d.n - 1) * h) * (H ^ 1.5 - (H - h) ^ 1.5)
      elseif d.t == 2 then return 8 / 15 * C * g2 * math.tan(math.rad(d.th / 2)) * h ^ 2.5
      elseif d.t == 3 then return 2 / 3 * C * g2 * d.L * h ^ 1.5
      elseif d.t == 4 then return C * 1.705 * d.L * H ^ 1.5
      elseif d.t == 5 then return C * d.L * H ^ 1.5 end
      return C * d.L * d.a * math.sqrt(2 * 9.81 * h)
    end
    local lle = d.va == 2 and (d.t == 1 or d.t == 4 or d.t == 5)
    local function q(h)
      local v = q0(h, h)
      if lle then for _ = 1, 30 do local V = v / (d.B * (h + d.P)); v = q0(h, h + V * V / 19.62) end end
      return v
    end
    if d.t ~= 6 and d.t ~= 2 and d.t ~= 3 then M.exige(d.L <= d.B + 1e-9, "La cresta no puede ser más larga que el ancho del canal.") end
    local h, Q = d.h, d.Q
    if d.m == 1 then M.exige(d.t ~= 6 or h > d.a, "El tirante debe ser mayor que la abertura."); Q = q(h)
    else local lo, hi = d.t == 6 and d.a or 1e-6, 1; while q(hi) < Q do hi = 2 * hi; M.exige(hi < 1000, "No hay carga que dé ese caudal.") end; M.exige(q(lo) < Q, "Ese caudal pasa sin tocar la compuerta."); h = M.raiz(function(x) return q(x) - Q end, lo, hi, 70) end
    r:txt(({ "Q = (2/3)·Cd·√(2g)·(L - 0.1·n·h)·h^1.5. Sin contracciones, Cd = 0.611 + 0.075·h/P (Rehbock); con ellas, 0.623 (Francis).", "Q = (8/15)·Cd·√(2g)·tan(θ/2)·h^2.5.", "Q = (2/3)·Cd·√(2g)·L·h^1.5, con taludes 1H:4V y Cd = 0.63 (Q = 1.86·L·h^1.5).", "Q = Cd·1.705·L·H^1.5.", "Q = C·L·H^1.5.", "Q = Cd·L·a·√(2g·h), con Cd = Cc/√(1 + Cc·a/h) y Cc = 0.61. Descarga libre." })[d.t])
    local C = cd(h); r:ec(d.t == 5 and "C" or "Cd", d.C > 0 and "dato" or "típico", nil, C)
    if lle then local V = Q / (d.B * (h + d.P)); r:ec("V llegada", "Q/(B·(h + P))", nil, V, "vel"); r:ec("H", "h + V²/2g", nil, h + V * V / 19.62, "long") end
    if d.m == 1 then r:ec("Q", "de la fórmula", nil, Q, "caudal") else r:ec("h", "raíz de Q(h)", nil, h, "long") end
    r:sec("Resultado"); r:dato("Q", Q, "caudal", nil, 5); r:dato(d.t == 6 and "Tirante h" or "Carga h", h, "long", nil, 5); r:dato(d.t == 5 and "C" or "Cd", C)
    if d.t == 1 and h / d.P > 5 then r:nota("h/P es mayor que 5: fuera del rango de Rehbock.") end; if d.t ~= 6 and h < 0.03 then r:nota("Con menos de 3 cm de carga la lámina puede pegarse a la cresta.") end
    if d.t == 6 then
      local y1 = 0.61 * d.a; local qq = Q / d.L; local F1 = qq / y1 / math.sqrt(9.81 * y1); local y2 = y1 / 2 * (math.sqrt(1 + 8 * F1 * F1) - 1)
      r:tit("Aguas abajo"); r:ec("y1", "Cc·a", nil, y1, "long"); r:ec("Fr1", "V1/√(g·y1)", nil, F1); r:ec("y2", "(y1/2)·[√(1 + 8Fr1²) - 1]", nil, y2, "long"); r:sec("Resalto aguas abajo"); r:dato("Vena contraída", y1, "long"); r:dato("Fr1", F1); r:dato("y conjugado", y2, "long", "si el nivel es mayor, se ahoga"); r:dato("ΔE", (y2 - y1) ^ 3 / (4 * y1 * y2), "long")
    end
    r:titular(d.m == 1 and "Q = " .. U.t("caudal", Q) or "h = " .. U.t("long", h)); r.v = { q = q, h = h, Q = Q }
  end,
  vistas = { { "Curva de descarga", function(g, d, v) local x, y = {}, {}; local lo = d.t == 6 and d.a or 0; for i = 0, 40 do local h = lo + (2 * v.h - lo) * i / 40; y[i + 1] = U.val("long", h); x[i + 1] = U.val("caudal", h > 0 and v.q(h) or 0) end; g:xy({ s = { { x = x, y = y } }, x0 = 0, y0 = 0, marcas = { { U.val("caudal", v.Q), U.val("long", v.h), "actual" } }, ex = "Q (" .. U.et("caudal") .. ")", ey = "h (" .. U.et("long") .. ")", nx = "Q", ny = "h" }) end } },
}
