-- mod/captacion.lua - Bocatoma de barraje fijo, estabilidad del barraje y desarenador.
local U = require("core.unid")
local H = require("core.hidr")
local N = U.N
local L = {}
local max, min, sqrt, pi = math.max, math.min, math.sqrt, math.pi
local function r3(v) return tonumber(string.format("%.4f", v)) end

-- C de descarga del perfil Creager (SI) segun P/Ho, curva del USBR para la carga de diseno
local PH = { 0, 1.704, 0.1, 1.87, 0.2, 1.97, 0.3, 2.03, 0.4, 2.07, 0.5, 2.10, 0.6, 2.12, 0.8, 2.14, 1, 2.153, 1.5, 2.17, 2, 2.175, 3, 2.18 }
local function c_usbr(r)
  if r >= 3 then return 2.18 end
  for i = 1, #PH - 3, 2 do if r <= PH[i + 2] then return PH[i + 1] + (PH[i + 3] - PH[i + 1]) * (r - PH[i]) / (PH[i + 2] - PH[i]) end end
end
-- perfil Creager: x del paramento hasta altura p sobre el pie; devuelve puntos {x, y} desde la cara aguas arriba
local function creager(P, Hd)
  local p = {}
  for i = 0, 4 do
    local x = -0.27 * Hd * (1 - i / 4)
    local s = x + 0.27 * Hd
    p[#p + 1] = { x, P - (0.724 * s ^ 1.85 / Hd ^ 0.85 + 0.126 * Hd - 0.4315 * Hd ^ 0.375 * s ^ 0.625) }
  end
  p[5] = { 0, P }
  local X = (2 * Hd ^ 0.85 * P) ^ (1 / 1.85)
  for i = 1, 12 do local x = X * i / 12; p[#p + 1] = { x, P - x ^ 1.85 / (2 * Hd ^ 0.85) } end
  local o = 0.27 * Hd
  for _, q in ipairs(p) do q[1] = q[1] + o end
  return p, X + o
end
L.creager = creager
-- suelos de la fundacion: nombre, Lane, Bligh
local SU = { { "Limo o arena muy fina", 8.5, 18 }, { "Arena fina", 7, 15 }, { "Arena media", 6, 13 }, { "Arena gruesa", 5, 12 }, { "Grava y arena", 3.5, 9 }, { "Bolones, grava y arena", 2.5, 6 }, { "Arcilla media", 2, 6 }, { "Arcilla dura", 1.8, 5 } }
local SN = {}; for i, s in ipairs(SU) do SN[i] = s[1] end

L[1] = { id = "CA1", nom = "Bocatoma de barraje fijo", sub = "ventana, barraje, resalto, poza, filtración y enrocado",
  ayuda = "La altura del barraje puede quedar vacía: se toma umbral de la ventana + alto de la ventana + 0.20 m. La compuerta de limpia, si queda vacía, se toma como un décimo del ancho del río, y el pilar como un cuarto de la compuerta. En avenida se cuenta solo el barraje; la compuerta de limpia queda como seguridad.",
  campos = { { id = "b", etq = "Ancho del río", dim = "m", pos = true }, { id = "qm", etq = "Caudal de avenida", dim = "m³/s", pos = true }, { id = "s", etq = "Pendiente del río", dim = "m/m", pos = true, max = 0.2 }, { id = "n", etq = "n de Manning del río", pos = true, def = 0.04 },
    { id = "qc", etq = "Caudal de captación", dim = "m³/s", pos = true }, { id = "po", etq = "Umbral de la ventana", dim = "m", pos = true }, { id = "hv", etq = "Alto de la ventana", dim = "m", pos = true }, { id = "sb", etq = "Separación de barrotes", dim = "cm", pos = true, def = 7.5 }, { id = "eb", etq = "Espesor de barrotes", dim = "cm", min = 0, def = 1.27 },
    { id = "p", etq = "Altura del barraje P", dim = "m", pos = true, opc = true }, { id = "lc", etq = "Compuerta de limpia", dim = "m", min = 0, opc = true }, { id = "pi", etq = "Espesor del pilar", dim = "m", min = 0, opc = true }, { id = "ka", etq = "Contracción del estribo Ka", min = 0, max = 0.5, def = 0.1 }, { id = "kp", etq = "Contracción del pilar Kp", min = 0, max = 0.5, def = 0.01 },
    { id = "mc", etq = "Coeficiente C", tipo = "opcion", ops = { "USBR, según P/Ho", "Rehbock, cresta redonda", "Escrito" } }, { id = "c", etq = "C del barraje", pos = true, max = 2.3, si = function(c) return c.mc == 3 end }, { id = "r", etq = "Radio de la cresta", dim = "m", pos = true, si = function(c) return c.mc == 2 end },
    { id = "hd", etq = "Carga deseada (opcional)", dim = "m", pos = true, opc = true }, { id = "fi", etq = "Coef. de velocidad al pie", pos = true, max = 1, def = 1 }, { id = "tp", etq = "Poza", tipo = "opcion", ops = H.POZAS }, { id = "rp", etq = "Profundidad de la poza", dim = "m", min = 0, opc = true },
    { id = "su", etq = "Suelo de fundación", tipo = "opcion", ops = SN }, { id = "ld", etq = "Solado delantero", dim = "m", min = 0, def = 3 }, { id = "ln", etq = "Suma de dentellones", dim = "m", min = 0, def = 4 }, { id = "gc", etq = "Peso unitario concreto", dim = "kN/m³", pos = true, def = 24 } },
  ejemplos = { { nom = "Río de 18 m con avenida de 85 m³/s", c = { b = 18, qm = 85, s = 0.009, n = 0.04, qc = 0.9, po = 0.9, hv = 0.45, sb = 7.5, eb = 1.27, ka = 0.1, kp = 0.01, mc = 1, fi = 1, tp = 1, su = 5, ld = 4, ln = 5, gc = 24 } },
    { nom = "Barraje alto con poza USBR III", c = { b = 15, qm = 60, s = 0.012, n = 0.045, qc = 0.8, po = 3.6, hv = 0.4, sb = 7.5, eb = 1.27, ka = 0.1, kp = 0.01, mc = 1, fi = 1, tp = 4, su = 6, ld = 5, ln = 10, gc = 24 } } },
  calc = function(c, R)
    local g = U.g
    R:cap("Ventana de captación")
    local lv = c.qc / (1.84 * c.hv ^ 1.5)
    R:c("Lv", lv, "m", "Ancho neto de la ventana, como vertedero", "Qc/(1.84 hv^1.5)", "#/(1.84 · #^1.5)", c.qc, c.hv)
    local nb = math.ceil(lv / (c.sb / 100) - 1e-9) - 1
    local lt = lv + nb * c.eb / 100
    R:c("nb", nb, "", "Barrotes", "Lv/s − 1, hacia arriba", "#/# − 1", lv, c.sb / 100)
    R:c("Lt", lt, "m", "Ancho total con barrotes", "Lv + nb eb", "# + # · #", lv, nb, c.eb / 100)
    local P = c.p or H.arriba(c.po + c.hv + 0.2, 0.05)
    if c.p then R:c("P", P, "m", "Altura del barraje") else R:c("P", P, "m", "Altura del barraje", "umbral + hv + 0.20, a múltiplos de 0.05", "# + # + 0.20", c.po, c.hv) end
    R:cap("Barraje en avenida")
    local lc = c.lc or H.arriba(c.b / 10, 0.1)
    local pil = c.pi or max(0.3, H.arriba(lc / 4, 0.05))
    if lc == 0 then pil = c.pi or 0 end
    local lb = c.b - lc - pil
    if lb <= 0 then return R:error("La compuerta y el pilar ocupan todo el ancho del río") end
    R:c("Lc", lc, "m", "Ancho de la compuerta de limpia", not c.lc and "B/10" or nil); R:c("ep", pil, "m", "Espesor del pilar", not c.pi and "Lc/4 ≥ 0.30" or nil)
    R:c("Lb", lb, "m", "Longitud del aliviadero", "B − Lc − ep", "# − # − #", c.b, lc, pil)
    local kk = c.ka + (pil > 0 and c.kp or c.ka)
    local function C(h)
      if c.mc == 3 then return c.c end
      if c.mc == 2 then local x = 5 - c.r / h; return 2 / 3 * sqrt(2 * g) * (0.312 + sqrt(max(0, 0.30 - 0.01 * x * x)) + 0.09 * h / P) end
      return c_usbr(P / h)
    end
    local ho = H.raiz(function(h) return C(h) * max(0, lb - kk * h) * h ^ 1.5 - c.qm end, 1e-3, min(20, 0.6 * lb / max(kk, 1e-6)))
    if not ho then return R:error("El barraje no puede pasar la avenida: revise el ancho y el caudal") end
    local le, Co = lb - kk * ho, C(ho)
    R:teo("Se busca la carga total Ho que cumple Q = C Le Ho^1.5, con Le y C según esa misma carga.")
    if c.mc == 2 then R:c("C", Co, "", "Coeficiente de descarga (Rehbock)", "(2/3)√(2g) [0.312 + √(0.30 − 0.01(5 − r/h)²) + 0.09 h/P]", "2.953 · [0.312 + √(0.30 − 0.01 · (5 − #/#)²) + 0.09 · #/#]", c.r, ho, ho, P)
    else R:c("C", Co, "", "Coeficiente de descarga", c.mc == 1 and "curva del USBR con P/Ho" or nil, c.mc == 1 and "con #/#" or nil, P, ho) end
    R:c("Le", le, "m", "Longitud efectiva", "Lb − (Ka + Kp) Ho", "# − # · #", lb, kk, ho)
    R:c("Ho", ho, "m", "Carga total sobre la cresta", "[Q/(C Le)]^(2/3)", "[#/(# · #)]^(2/3)", c.qm, Co, le)
    -- tirante sobre la cresta aguas arriba
    local h = H.raiz(function(y) return y + (c.qm / (c.b * (P + y))) ^ 2 / 2 / g - ho end, 0, ho) or ho
    R:c("h", h, "m", "Lámina sobre la cresta, sin la velocidad", "Ho − va²/(2g)", "# − #", ho, ho - h)
    if c.hd then
      local x = c.qm / (C(c.hd) * c.hd ^ 1.5) + kk * c.hd
      R:c("Lb'", x, "m", "Longitud del aliviadero para la carga deseada", "Q/(C Hd^1.5) + (Ka + Kp) Hd", "#/(# · #^1.5) + # · #", c.qm, C(c.hd), c.hd, kk, c.hd)
    end
    local ac = P + h - c.po - c.hv / 2
    R:c("Qv", 0.6 * lv * c.hv * sqrt(2 * g * ac), "m³/s", "Entrada por la ventana en avenida, sin cerrar la compuerta", "0.6 Lv hv √(2g Hc)", "0.6 · # · # · √(# · #)", lv, c.hv, 2 * g, ac)
    R:cap("Resalto y poza")
    local q = c.qm / le
    local yn = H.yn(c.qm, c.b, 0, c.n, c.s)
    R:c("yn", yn, "m", "Tirante del río aguas abajo (Manning)", "de Q = A Rh^(2/3) √S/n")
    R:c("q", q, "m²/s", "Caudal unitario", "Q/Le", "#/#", c.qm, le)
    local yc = (q * q / g) ^ (1 / 3)
    R:c("yc", yc, "m", "Tirante crítico", "(q²/g)^(1/3)", "(#²/#)^(1/3)", q, g)
    local rp, y1, v1, F, y2, tn, fy, lp, fl = c.rp or 0
    for _ = 1, 60 do
      y1 = H.y1(P + ho + rp, q, c.fi); if not y1 then return R:error("No hay flujo rápido al pie: el barraje es muy bajo para esa avenida") end
      v1 = q / y1; F = v1 / sqrt(g * y1); y2 = H.y2(y1, F)
      tn, fy, lp, fl = H.poza(c.tp, F, v1, y1, y2)
      if c.rp then break end
      local r = max(0, fy * y2 - yn)
      if math.abs(r - rp) < 1e-7 then break end
      rp = (r + rp) / 2
    end
    if not c.rp and rp > 0 then
      rp = H.arriba(rp, 0.05)
      y1 = H.y1(P + ho + rp, q, c.fi); v1 = q / y1; F = v1 / sqrt(g * y1); y2 = H.y2(y1, F); tn, fy, lp, fl = H.poza(c.tp, F, v1, y1, y2)
    end
    R:c("r", rp, "m", "Profundidad de la poza", not c.rp and N(fy) .. " y2 − yn, a múltiplos de 0.05" or nil)
    R:c("y1", y1, "m", "Tirante al pie", "de P + Ho + r = y1 + q²/(2g φ² y1²)", "de # + # + # = y1 + #²/(# · #² · y1²)", P, ho, rp, q, 2 * g, c.fi)
    R:c("v1", v1, "m/s", "Velocidad al pie", "q/y1", "#/#", q, y1)
    R:c("F1", F, "", "Número de Froude al pie", "v1/√(g y1)", "#/√(# · #)", v1, g, y1)
    R:c("y2", y2, "m", "Tirante conjugado", "(y1/2)(√(1 + 8 F1²) − 1)", "(#/2) · (√(1 + 8 · #²) − 1)", y1, F)
    if lp > 0 then R:c("Lp", lp, "m", "Longitud de la poza, " .. tn, fl) else R:nota("Froude menor que 1.7: no hace falta poza.") end
    local Ay = c.b * y2
    R:c("S'", (c.qm * c.n / (Ay * (Ay / (c.b + 2 * y2)) ^ (2 / 3))) ^ 2, "m/m", "Pendiente del río con la que yn = y2 (resalto al pie)", "[Q n/(A Rh^(2/3))]²  con y = y2")
    R:cap("Filtración y solados")
    local su, _, X = SU[c.su], creager(P, ho)
    local Lh = c.ld + X + lp
    local hw = P + rp
    R:c("Lh", Lh, "m", "Longitud horizontal de contacto", "solado + base + poza", "# + # + #", c.ld, X, lp)
    R:c("LwL", Lh / 3 + c.ln, "m", "Longitud de Lane", "Lh/3 + Σ Lv", "#/3 + #", Lh, c.ln)
    R:c("Lane", su[2] * hw, "m", "Requerida por Lane", "CL (P + r)", "# · #", su[2], hw)
    R:c("LwB", Lh + c.ln, "m", "Longitud de Bligh", "Lh + Σ Lv", "# + #", Lh, c.ln)
    R:c("Bligh", su[3] * hw, "m", "Requerida por Bligh", "CB (P + r)", "# · #", su[3], hw)
    local tot = Lh + c.ln
    local hr = hw * (1 - (c.ld + X + c.ln / 2) / tot)
    local esp = 4 / 3 * hr * U.gw() / (c.gc - U.gw())
    R:c("hx", hr, "m", "Subpresión al inicio de la poza", "(P + r)(1 − Lx/L)", "# · (1 − #/#)", hw, c.ld + X + c.ln / 2, tot)
    R:c("t", esp, "m", "Espesor de la losa de la poza", "(4/3) hx γ/(γc − γ)", "(4/3) · # · #/(# − #)", hr, U.gw(), c.gc, U.gw())
    local ls = 0.67 * su[3] * sqrt(P * q)
    R:c("Le'", max(0, ls - lp), "m", "Largo del enrocado de salida (Bligh)", "0.67 CB √(P q) − Lp ≥ 0", "0.67 · # · √(# · #) − #", su[3], P, q, lp)
    R:c("te", 0.6 * sqrt(q) * (P / g) ^ 0.25, "m", "Espesor del enrocado", "0.6 √q (P/g)^(1/4)", "0.6 · √# · (#/#)^(1/4)", q, P, g)
    R:revisar(yn + rp >= fy * y2 - 1e-6, "El resalto queda dentro de la poza (yn + r ≥ " .. (fy == 1 and "" or N(fy) .. " ") .. "y2)")
    R:revisar(Lh / 3 + c.ln >= su[2] * hw, "Filtración según Lane")
    R:revisar(Lh + c.ln >= su[3] * hw and true or nil, "Filtración según Bligh" .. (Lh + c.ln >= su[3] * hw and "" or " (más exigente; no se cumple, manda Lane)"))
    if c.tp == 4 then R:revisar(F >= 4.5 and v1 <= 18, "USBR III válida: F1 ≥ 4.5 y v1 ≤ 18 m/s") elseif c.tp == 3 then R:revisar(F >= 4.5, "USBR II válida: F1 ≥ 4.5") elseif c.tp == 5 then R:revisar(F >= 2.5 and F <= 4.5, "USBR IV válida: F1 de 2.5 a 4.5") end
    R:revisar(P >= c.po + c.hv, "La cresta tapa la ventana de captación")
    R.titular = "Ho = " .. N(ho, 4) .. " m, poza de " .. N(lp, 4) .. " m, " .. N(rp, 3) .. " m de profundidad"
    R.est = { p = r3(P), hd = r3(ho), h = r3(h) }
    -- dibujo
    local pc = creager(P, ho)
    local x0, xe = -max(3, 1.2 * P), X + max(lp, 2)
    local xf = xe + max(3, 0.25 * (xe - x0))
    local d = {}
    local cv, ag, sup = { 0, -0.6 }, { x0, 0, 0, 0 }, { x0, P + h }
    for _, p in ipairs(pc) do cv[#cv + 1] = p[1]; cv[#cv + 1] = p[2]; ag[#ag + 1] = p[1]; ag[#ag + 1] = max(p[2], -rp) end
    if rp > 0 then ag[#ag + 1] = X; ag[#ag + 1] = -rp end
    for _, v in ipairs({ X, -rp, xe, -rp, xe, 0, xe + 0.4, 0, xe + 0.4, -rp - 0.6, 0, -rp - 0.6 }) do cv[#cv + 1] = v end
    sup[#sup + 1] = -0.5 * ho; sup[#sup + 1] = P + h * 0.97
    for i = 5, #pc do local w = (i - 5) / (#pc - 5); sup[#sup + 1] = pc[i][1] + 0.3 * yc * w; sup[#sup + 1] = pc[i][2] + yc * (1 - w) ^ 1.3 * 0.95 + (y1 - 0) * w end
    local xr = X + (lp > 0 and 0.55 * lp or 1)
    for _, v in ipairs({ X + 0.4 * yc, -rp + y1, X + 0.08 * (xe - X) + 0.4 * yc, -rp + y1, xr, max(yn, y2 - rp) * 0.9, xe, max(yn, 0.01), xf, yn }) do sup[#sup + 1] = v end
    for _, v in ipairs({ xe, -rp, xe, 0, xf, 0 }) do ag[#ag + 1] = v end
    for i = #sup - 1, 1, -2 do ag[#ag + 1] = sup[i]; ag[#ag + 1] = sup[i + 1] end
    d[1] = { "terr", { x0, 0, 0, 0, 0, -rp - 1.2, x0, -rp - 1.2 } }; d[2] = { "terr", { 0, -rp - 0.6, xe + 0.4, -rp - 0.6, xe + 0.4, 0, xf, 0, xf, -rp - 1.2, 0, -rp - 1.2 } }
    d[3] = { "agua", ag }; d[4] = { "conc", cv }; d[5] = { "lin", "azul", sup }
    d[6] = { "lin", "verde", { x0, P + ho, 0.27 * ho, P + ho, X, P + ho, xr, yn + (c.qm / (c.b * yn)) ^ 2 / 2 / g, xf, yn + (c.qm / (c.b * yn)) ^ 2 / 2 / g }, true, nom = "Energía" }
    d[7] = { "cv", x0 * 0.6, 0, P, "P " .. N(P, 3) }
    if lp > 0 then d[8] = { "ch", X, xe, -rp - 1, "Lp " .. N(lp, 4) } end
    R:grafico{ nom = "Barraje y poza", dib = d, dato = "Ho " .. N(ho, 4) .. "  y1 " .. N(y1, 4) .. "  y2 " .. N(y2, 4) .. " m  F1 " .. N(F, 4) }
  end }

-- ------------------------------------------------------------- estabilidad
local CON = { "Agua en la cresta", "En avenida" }
L[2] = { id = "CA2", nom = "Estabilidad del barraje", sub = "vuelco, deslizamiento, tercio central y presión",
  ayuda = "Por metro de ancho: perfil Creager con la cara de aguas arriba vertical, sobre una cimentación rectangular que puede sobresalir aguas abajo. Momentos respecto al pie de aguas abajo. Del lado seguro no se cuenta el agua ni el suelo aguas abajo. T trae P y la carga de la bocatoma.",
  traer_aviso = "Primero escriba sus datos en Bocatoma de barraje fijo.", traer_de = "bocatoma",
  traer = function(M, d) if M.vacio("CA1") then return 0 end; local r = M.calcular("CA1").est; if not r then return 0 end; d.c.p, d.c.hd, d.c.h = r.p, r.hd, r.h; return 1 end,
  campos = { { id = "p", etq = "Altura del barraje P", dim = "m", pos = true }, { id = "hd", etq = "Carga de diseño Hd", dim = "m", pos = true }, { id = "co", etq = "Condición", tipo = "opcion", ops = CON }, { id = "h", etq = "Lámina sobre la cresta", dim = "m", pos = true, si = function(c) return c.co == 2 end },
    { id = "e", etq = "Espesor de cimentación", dim = "m", min = 0, def = 1 }, { id = "la", etq = "Base extra aguas abajo", dim = "m", min = 0, def = 0 }, { id = "gc", etq = "Peso unitario concreto", dim = "kN/m³", pos = true, def = 24 }, { id = "hs", etq = "Altura de sedimentos", dim = "m", min = 0, opc = true }, { id = "gs", etq = "Peso sumergido sedim.", dim = "kN/m³", min = 0, def = 10 }, { id = "fs", etq = "Fricción sedimentos φ", dim = "°", min = 0, max = 45, def = 30 },
    { id = "cs", etq = "Factor de subpresión", min = 0, max = 1, def = 0.5 }, { id = "kh", etq = "Sismo horizontal kh", min = 0, max = 0.6, def = 0 }, { id = "mu", etq = "Fricción con el suelo μ", pos = true, max = 1, def = 0.6 }, { id = "qa", etq = "Presión admisible", dim = "kPa", pos = true, def = 200 } },
  ejemplos = { { nom = "Barraje de 4.2 m con sismo", c = { p = 4.2, hd = 1.9, co = 1, e = 1.4, la = 5.5, gc = 24, gs = 10, fs = 30, cs = 0.6, kh = 0.12, mu = 0.7, qa = 250 } }, { nom = "Barraje bajo en avenida", c = { p = 1.6, hd = 1.75, co = 2, h = 1.6, e = 1.2, la = 5, gc = 24, hs = 1, gs = 9, fs = 28, cs = 0.5, kh = 0, mu = 0.6, qa = 150 } } },
  calc = function(c, R)
    local gw, P = U.gw(), c.p
    local pc, X = creager(P, c.hd)
    R:cap("Geometría")
    R:c("X", X, "m", "Largo del perfil Creager", "0.27 Hd + (2 Hd^0.85 P)^(1/1.85)", "0.27 · # + (2 · #^0.85 · #)^(1/1.85)", c.hd, c.hd, P)
    local B = X + c.la
    R:c("B", B, "m", "Base", "X + extra", "# + #", X, c.la)
    -- area y centroide por el metodo de las coordenadas
    local pol = { { 0, 0 } }; for _, p in ipairs(pc) do pol[#pol + 1] = p end
    local A, Mx, My = 0, 0, 0
    for i = 1, #pol do
      local a, b = pol[i], pol[i % #pol + 1]
      local k = a[1] * b[2] - b[1] * a[2]
      A, Mx, My = A + k / 2, Mx + (a[1] + b[1]) * k / 6, My + (a[2] + b[2]) * k / 6
    end
    local xc, yc = Mx / A, My / A; A = math.abs(A)
    R:c("A1", A, "m²", "Área del perfil", "por coordenadas del perfil")
    local hs = c.hs or P
    if hs > P + 1e-9 then return R:error("Los sedimentos no pueden pasar de la cresta") end
    local ho = c.co == 2 and c.h or 0
    local w1, w2 = c.gc * A, c.gc * B * c.e
    local h1 = P + c.e
    local su = c.cs * gw * (h1 + ho) * B / 2
    local ew = gw * h1 * h1 / 2 + gw * ho * h1
    local yw = (gw * h1 ^ 3 / 6 + gw * ho * h1 ^ 2 / 2) / ew
    local ka = math.tan(pi / 4 - c.fs * pi / 360) ^ 2
    local es = c.gs * hs * hs / 2 * ka
    local W = w1 + w2
    local ys = (w1 * (c.e + yc) + w2 * c.e / 2) / W
    local si = c.kh * W
    local ed = 7 / 12 * c.kh * gw * h1 * h1
    R:cap("Fuerzas por metro de ancho")
    R:c("W1", w1, "kN", "Peso del perfil", "γc A1", "# · #", c.gc, A); R:c("W2", w2, "kN", "Peso de la cimentación", "γc B e", "# · # · #", c.gc, B, c.e)
    R:c("Sp", su, "kN", "Subpresión, triangular", "c γ (P + e + h) B/2", "# · # · # · #/2", c.cs, gw, h1 + ho, B)
    if ho > 0 then R:c("Ew", ew, "kN", "Empuje del agua", "γ (P + e)²/2 + γ h (P + e)", "# · #²/2 + # · # · #", gw, h1, gw, ho, h1) else R:c("Ew", ew, "kN", "Empuje del agua", "γ (P + e)²/2", "# · #²/2", gw, h1) end
    R:c("Es", es, "kN", "Empuje de los sedimentos", "γs hs²/2 · tan²(45° − φ/2)", "# · #²/2 · #", c.gs, hs, ka)
    if c.kh > 0 then R:c("Sh", si, "kN", "Sismo sobre el concreto", "kh (W1 + W2)", "# · #", c.kh, W); R:c("Ed", ed, "kN", "Agua en sismo (Westergaard)", "(7/12) kh γ (P + e)²", "(7/12) · # · # · #²", c.kh, gw, h1) end
    R:cap("Momentos respecto al pie")
    local x1, x2, x3 = B - xc, B / 2, 2 * B / 3
    local F = { { "W1", w1, x1, 1 }, { "W2", w2, x2, 1 }, { "Sp", su, x3, -1 }, { "Ew", ew, yw, -1 }, { "Es", es, c.e + hs / 3, -1 } }
    if c.kh > 0 then F[#F + 1] = { "Sh", si, ys, -1 }; F[#F + 1] = { "Ed", ed, 0.4 * h1, -1 } end
    local mr, ma, fil = 0, 0, {}
    for i, f in ipairs(F) do local m = f[2] * f[3]; if f[4] > 0 then mr = mr + m else ma = ma + m end; fil[i] = { f[1], N(f[2], 5), N(f[3], 4), N(m * f[4], 5) } end
    local cab = { "Fuerza", "kN", "brazo m", "M kN·m" }
    R:tabla(cab, fil); R:mtabla(cab, fil)
    local V, Hh = W - su, ew + es + si + ed
    R:c("ΣV", V, "kN", "Suma vertical", "W1 + W2 − Sp", "# + # − #", w1, w2, su); R:c("ΣH", Hh, "kN", "Suma horizontal", "Ew + Es" .. (c.kh > 0 and " + Sh + Ed" or ""))
    R:c("Mr", mr, "kN·m", "Momento resistente"); R:c("Ma", ma, "kN·m", "Momento actuante")
    if V <= 0 then return R:error("La subpresión es mayor que el peso: el barraje flota") end
    R:cap("Seguridad")
    local fv, fd = mr / ma, c.mu * V / Hh
    R:c("FSv", fv, "", "Seguridad al vuelco", "Mr/Ma", "#/#", mr, ma); R:c("FSd", fd, "", "Seguridad al deslizamiento", "μ ΣV/ΣH", "# · #/#", c.mu, V, Hh)
    local xr = (mr - ma) / V; local ex = B / 2 - xr
    R:c("x", xr, "m", "Resultante desde el pie", "(Mr − Ma)/ΣV", "(# − #)/#", mr, ma, V); R:c("ec", ex, "m", "Excentricidad", "B/2 − x", "#/2 − #", B, xr)
    local s1, s2
    if math.abs(ex) <= B / 6 then s1, s2 = V / B * (1 + 6 * ex / B), V / B * (1 - 6 * ex / B); R:c("σ1", s1, "kPa", "Presión en el pie de aguas abajo", "ΣV/B (1 + 6 ec/B)", "#/# · (1 + 6 · #/#)", V, B, ex, B); R:c("σ2", s2, "kPa", "Presión aguas arriba", "ΣV/B (1 − 6 ec/B)", "#/# · (1 − 6 · #/#)", V, B, ex, B)
    elseif xr > 0 then s1 = 2 * V / (3 * min(xr, B - xr)); R:c("σ1", s1, "kPa", "Presión máxima, con base parcial", "2 ΣV/(3x)", "2 · #/(3 · #)", V, min(xr, B - xr)) end
    local l = c.kh > 0 and 1.2 or 1.5
    local cs = c.kh > 0 and " (con sismo)" or ""
    R:revisar(fv >= l, "Vuelco: FS = " .. N(fv, 3) .. " ≥ " .. l .. cs); R:revisar(fd >= l, "Deslizamiento: FS = " .. N(fd, 3) .. " ≥ " .. l .. cs)
    R:revisar(math.abs(ex) <= B / 6, "Resultante en el tercio central: |ec| = " .. N(math.abs(ex), 3) .. " ≤ B/6 = " .. N(B / 6, 3) .. " m")
    R:revisar(s1 ~= nil and max(s1, s2 or 0) <= c.qa, "Presión en el suelo" .. (s1 and " " .. N(max(s1, s2 or 0), 4) or "") .. " ≤ " .. N(c.qa) .. " kPa")
    R.titular = "FS al vuelco " .. N(fv, 3) .. ", al deslizamiento " .. N(fd, 3)
    local cv = {}; for _, p in ipairs(pc) do cv[#cv + 1] = p[1]; cv[#cv + 1] = p[2] end
    for _, v in ipairs({ B, 0, B, -c.e, 0, -c.e }) do cv[#cv + 1] = v end
    local x0 = -0.6 * B
    local d = { { "terr", { x0, 0, 0, 0, 0, -c.e, B, -c.e, B, 0, 1.3 * B, 0, 1.3 * B, -c.e - 0.6, x0, -c.e - 0.6 } }, { "agua", { x0, 0, 0, 0, 0, P, 0, P + ho, x0, P + ho } }, { "conc", cv } }
    if hs > 0 then d[4] = { "rell", { x0, 0, 0, 0, 0, hs, x0, hs * 0.8 } } end
    d[#d + 1] = { "fle", x0 * 0.7, yw - c.e, 0, yw - c.e }; d[#d + 1] = { "fle", xc, yc + 0.25 * P, xc, yc - 0.25 * P }; d[#d + 1] = { "txt", xc + 0.1 * B, yc + 0.1 * P, "W1" }; d[#d + 1] = { "fle", B - x3, -c.e - 0.6, B - x3, -0.1 * c.e }
    d[#d + 1] = { "txt", xr < B and B - xr or 0, -c.e * 0.5, "R", "rojo" }; d[#d + 1] = { "ch", 0, B, -c.e - 0.6, "B " .. N(B, 4) }
    R:grafico{ nom = "Barraje y fuerzas", dib = d, dato = "FSv " .. N(fv, 3) .. "   FSd " .. N(fd, 3) .. "   ec " .. N(ex, 3) .. " m", ley = { agua = "Agua", conc = "Concreto", rell = "Sedimentos" } }
  end }

-- ------------------------------------------------------------- desarenador
-- velocidad de caida de Arkhangelski, cm/s, segun el diametro en mm
local AR = { 0.05, 0.178, 0.1, 0.692, 0.15, 1.56, 0.2, 2.16, 0.25, 2.7, 0.3, 3.24, 0.35, 3.78, 0.4, 4.32, 0.45, 4.86, 0.5, 5.4, 0.55, 5.94, 0.6, 6.48, 0.7, 7.32, 0.8, 8.07, 1, 9.44, 2, 15.29, 3, 19.25, 5, 24.9 }
local function arkh(d) for i = 1, #AR - 3, 2 do if d >= AR[i] and d <= AR[i + 2] then return AR[i + 1] + (AR[i + 3] - AR[i + 1]) * (d - AR[i]) / (AR[i + 2] - AR[i]) end end end
L.arkh = arkh
L[3] = { id = "CA3", nom = "Desarenador", sub = "de lavado intermitente: cámara, transiciones y vertedero",
  ayuda = "w es la velocidad de caída de la partícula. La velocidad horizontal puede quedar vacía: se usa la de Camp, v = a √d. K agranda la longitud por la turbulencia; vacío, se toma 1.25 con v ≤ 0.2 m/s, 1.5 con 0.3 y 2 con 0.5.",
  campos = { { id = "q", etq = "Caudal", dim = "m³/s", pos = true }, { id = "d", etq = "Diámetro de partícula", dim = "mm", pos = true, min = 0.05, max = 5 }, { id = "mw", etq = "Fórmula de w", tipo = "opcion", ops = { "Arkhangelski", "Stokes", "Ferguson-Church", "Escrita" } }, { id = "w", etq = "w", dim = "cm/s", pos = true, si = function(c) return c.mw == 4 end },
    { id = "t", etq = "Temperatura del agua", dim = "°C", min = 0, max = 40, def = 20, si = function(c) return c.mw == 2 or c.mw == 3 end }, { id = "gs", etq = "Densidad relativa", min = 1.1, max = 5, def = 2.65, si = function(c) return c.mw == 2 or c.mw == 3 end },
    { id = "nn", etq = "Número de naves", min = 1, max = 6, def = 1 }, { id = "h", etq = "Tirante de la cámara", dim = "m", pos = true }, { id = "v", etq = "Velocidad horizontal", dim = "m/s", pos = true, opc = true }, { id = "k", etq = "Coeficiente K", pos = true, opc = true }, { id = "bc", etq = "Espejo del canal", dim = "m", pos = true }, { id = "an", etq = "Ángulo de transición", dim = "°", pos = true, max = 45, def = 12.5 },
    { id = "hv", etq = "Carga en el vertedero", dim = "m", pos = true, def = 0.25 }, { id = "cv", etq = "C del vertedero", pos = true, def = 2 }, { id = "cs", etq = "Sedimento en el agua", dim = "kg/m³", min = 0, def = 1 }, { id = "ps", etq = "Densidad del depósito", dim = "t/m³", pos = true, def = 1.6 }, { id = "tl", etq = "Horas entre lavados", dim = "h", pos = true, def = 12 } },
  ejemplos = { { nom = "Caudal de 0.9 m³/s, arena de 0.3 mm", c = { q = 0.9, d = 0.3, mw = 1, nn = 1, h = 1.6, bc = 1.4, an = 12.5, hv = 0.25, cv = 2, cs = 1, ps = 1.6, tl = 12 } }, { nom = "Dos naves para 3 m³/s", c = { q = 3, d = 0.2, mw = 3, t = 24, gs = 2.65, nn = 2, h = 2.4, bc = 2.6, an = 12.5, hv = 0.25, cv = 2, cs = 0.8, ps = 1.6, tl = 24 } } },
  calc = function(c, R)
    local g, nn = U.g, math.floor(c.nn)
    local Q = c.q / nn
    R:cap("Velocidades")
    local a = c.d < 0.1 and 51 or c.d <= 1 and 44 or 36
    local v = c.v
    if v then R:c("v", v, "m/s", "Velocidad horizontal") else v = a * sqrt(c.d) / 100; R:c("v", v, "m/s", "Velocidad horizontal (Camp)", "a √d/100", "# · √#/100", a, c.d) end
    local w
    local nu = 1.79e-6 / (1 + 0.03368 * (c.t or 20) + 0.00021 * (c.t or 20) ^ 2)
    local D = c.d / 1000
    if c.mw == 1 then w = arkh(c.d) / 100; R:c("w", w * 100, "cm/s", "Velocidad de caída, tabla de Arkhangelski", "tabla, con d = " .. N(c.d) .. " mm")
    elseif c.mw == 2 then w = (c.gs - 1) * g * D * D / (18 * nu); R:c("w", w * 100, "cm/s", "Velocidad de caída (Stokes)", "(s − 1) g d²/(18 ν)", "100 · (# − 1) · # · #²/(18 · #)", c.gs, g, D, nu)
    elseif c.mw == 3 then w = (c.gs - 1) * g * D * D / (18 * nu + sqrt(0.75 * (c.gs - 1) * g * D ^ 3)); R:c("w", w * 100, "cm/s", "Velocidad de caída (Ferguson y Church)", "(s − 1) g d²/[18 ν + √(0.75 (s − 1) g d³)]", "100 · (# − 1) · # · #²/[18 · # + √(0.75 · (# − 1) · # · #³)]", c.gs, g, D, nu, c.gs, g, D)
    else w = c.w / 100; R:c("w", c.w, "cm/s", "Velocidad de caída") end
    R:cap("Cámara" .. (nn > 1 and " (cada una de " .. nn .. " naves)" or ""))
    if nn > 1 then R:c("Qn", Q, "m³/s", "Caudal por nave", "Q/n", "#/#", c.q, nn) end
    local B = Q / (c.h * v)
    R:c("B", B, "m", "Ancho", "Q/(h v)", "#/(# · #)", Q, c.h, v)
    local K = c.k
    if not K then K = v <= 0.2 and 1.25 or v <= 0.3 and 1.25 + 2.5 * (v - 0.2) or min(2, 1.5 + 2.5 * (v - 0.3)) end
    R:c("K", K, "", "Coeficiente de seguridad", not c.k and "según la velocidad horizontal" or nil)
    local Lg = K * c.h * v / w
    R:c("L", Lg, "m", "Longitud", "K h v/w", "# · # · #/#", K, c.h, v, w)
    local ts, th = c.h / w, Lg / v
    R:c("ts", ts, "s", "Tiempo de sedimentación", "h/w", "#/#", c.h, w); R:c("th", th, "s", "Tiempo de paso", "L/v", "#/#", Lg, v)
    R:c("Vc", Lg * B * c.h, "m³", "Volumen de agua en la cámara", "L B h", "# · # · #", Lg, B, c.h)
    local BT = B * nn
    local lt = max(0, (BT - c.bc) / (2 * math.tan(c.an * pi / 180)))
    R:c("Lt", lt, "m", "Longitud de cada transición", "(B" .. (nn > 1 and " n" or "") .. " − T)/(2 tan θ)", "(# − #)/(2 tan #°)", BT, c.bc, c.an)
    R:cap("Salida y lavado")
    local lv = Q / (c.cv * c.hv ^ 1.5); local vv = Q / (lv * c.hv)
    R:c("Lv", lv, "m", "Longitud del vertedero de salida", "Q/(C hv^1.5)", "#/(# · #^1.5)", Q, c.cv, c.hv); R:c("vv", vv, "m/s", "Velocidad sobre el vertedero", "Q/(Lv hv)", "#/(# · #)", Q, lv, c.hv)
    if lv > B then R:nota("El vertedero es más largo que la cámara: hágalo en curva u oblicuo. En arco de círculo tangente al muro, con el otro extremo a " .. N(B, 3) .. " m, sale del radio y el ángulo que dan " .. N(lv, 4) .. " m.") end
    local vs = Q * c.cs * c.tl * 3600 / (c.ps * 1000)
    R:c("Vs", vs, "m³", "Depósito entre lavados", "Q Cs t/ρs", "# · # · # · 3600/#", Q, c.cs, c.tl, c.ps * 1000); R:c("hd", vs / (Lg * B), "m", "Altura media del depósito", "Vs/(L B)", "#/(# · #)", vs, Lg, B)
    R:revisar(v <= 0.5, "Velocidad horizontal baja: v ≤ 0.5 m/s"); R:revisar(v <= a * sqrt(c.d) / 100 + 1e-9, "No arrastra las partículas (v ≤ velocidad de Camp)"); R:revisar(th >= ts - 1e-9, "La partícula alcanza a caer: tiempo de paso ≥ sedimentación")
    R:revisar(vv <= 1 + 1e-9, "Velocidad sobre el vertedero ≤ 1 m/s"); R:revisar(BT >= c.bc, "La cámara es más ancha que el canal"); R:revisar(Lg / B >= 3 and true or nil, "Relación L/B = " .. N(Lg / B, 3) .. (Lg / B >= 3 and " (alargada, bien)" or " (conviene 3 o más: baje el ancho)"))
    if c.mw == 2 then local re = w * D / nu; R:revisar(re <= 1, "Stokes vale con Reynolds ≤ 1 (aquí " .. N(re, 3) .. ")") end
    R.titular = (nn > 1 and nn .. " naves de " or "Cámara de ") .. N(B, 4) .. " × " .. N(Lg, 4) .. " m"
    local T, b = BT / 2, c.bc / 2
    local x1, x2, x3 = lt, lt + Lg, 2 * lt + Lg
    local e = 0.12 * x3
    local d = { { "agua", { -e, -b, 0, -b, x1, -T, x2, -T, x3, -b, x3 + e, -b, x3 + e, b, x3, b, x2, T, x1, T, 0, b, -e, b } }, { "lin", "gris", { -e, b, 0, b, x1, T, x2, T, x3, b, x3 + e, b } }, { "lin", "gris", { -e, -b, 0, -b, x1, -T, x2, -T, x3, -b, x3 + e, -b } }, { "fle", -e, 0, lt * 0.8, 0 },
      { "ch", x1, x2, -T - 0.05 * x3, "L " .. N(Lg, 4) }, { "cv", x3 + e * 1.3, -T, T, "B " .. N(BT, 4) } }
    for k = 1, nn - 1 do local y = -T + k * B; d[#d + 1] = { "lin", "gris", { x1, y, x2, y } } end
    R:grafico{ nom = "Planta", dib = d, plano = true, dato = "Vista en planta, a escala   Lt " .. N(lt, 4) .. " m" }
    local yb = -vs / (Lg * B) * 1.5
    R:grafico{ nom = "Perfil", dib = { { "conc", { 0, 0, x1, 0, x1, yb - 0.3, x2, yb - 0.6, x2, c.h - c.hv, x2 + 0.3, c.h - c.hv, x2 + 0.3, yb - 0.9, x1 - 0.2, yb - 0.6, x1 - 0.2, -0.3, 0, -0.3 } }, { "rell", { x1, yb - 0.3, x2, yb - 0.6, x2, yb * 0.3, x1, 0 } }, { "agua", { 0, 0, x1, 0, x2, yb * 0.3, x2, c.h - c.hv, x2 + 0.3, c.h - c.hv, x2 + 0.3, c.h - 0.4 * c.hv, x2, c.h, 0, c.h } }, { "lin", "azul", { 0, c.h, x2, c.h, x2 + 0.3, c.h - 0.4 * c.hv } } }, ley = { agua = "Agua", rell = "Depósito" }, der = 20 }
  end }
return L
