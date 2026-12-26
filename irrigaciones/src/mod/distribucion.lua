-- mod/distribucion.lua - Aliviadero lateral, toma lateral con compuerta, partidor y toma parcelaria.
local U = require("core.unid")
local H = require("core.hidr")
local C = require("mod.conduccion")
local N = U.N
local L = {}
local max, min, sqrt, pi, abs = math.max, math.min, math.sqrt, math.pi, math.abs
local canal, junta, flujo = C.canal, C.junta, C.flujo

-- ------------------------------------------------------------- aliviadero lateral
-- recorre el vertedero de aguas abajo (Q2) hacia arriba (Q1) con energia constante. Devuelve longitud y perfil {x, y, Q}
local function lateral(Q1, Q2, b, z, p, cd, E)
  local g, n = U.g, 40
  local yc1
  local function y(Q) local yc = H.yc(Q, b, z); if H.E(Q, b, z, yc) > E then return nil end; return H.raiz(function(v) return H.E(Q, b, z, v) - E end, yc, E) end
  local pts, x = {}, 0
  local ya = y(Q2); if not ya then return nil, "energía" end
  if ya <= p then return nil, "cresta" end
  pts[1] = { 0, ya, Q2 }
  for i = 1, n do
    local Q = Q2 + (Q1 - Q2) * i / n
    local yb = y(Q); if not yb then return nil, "energía" end
    if yb <= p + 1e-6 then return nil, "cresta" end
    -- caudal por metro en los extremos del tramo, promedio
    x = x + (Q1 - Q2) / n / (cd * ((ya - p) ^ 1.5 + (yb - p) ^ 1.5) / 2)
    pts[i + 1] = { x, yb, Q }; ya = yb
  end
  return x, pts
end
L.lateral = lateral
L[1] = { id = "DI1", nom = "Aliviadero lateral", sub = "longitud de la cresta y perfil del agua",
  ayuda = "Energía constante a lo largo de la cresta (De Marchi), flujo subcrítico: el control está aguas abajo, donde el canal lleva el caudal que sigue con su tirante normal. El agua sube hacia aguas abajo. La cresta debe quedar por debajo del agua en todo el largo.",
  campos = junta({ { id = "q", etq = "Caudal que llega Q1", dim = "m³/s", pos = true }, { id = "q2", etq = "Caudal que sigue Q2", dim = "m³/s", pos = true } }, { canal("c", "") }, { { id = "p", etq = "Altura de la cresta", dim = "m", pos = true }, { id = "cd", etq = "C del vertedero", pos = true, max = 2.3, def = 1.84 }, { id = "la", etq = "Vertedero en", tipo = "opcion", ops = { "Un lado", "Los dos lados" } }, { id = "bl", etq = "Bordo libre", dim = "m", min = 0, def = 0.2 } }),
  ejemplos = { { nom = "Evacuar 0.3 de 1.5 m³/s", c = { q = 1.5, q2 = 1.2, cb = 1.2, cz = 1, cn = 0.015, cs = 0.0005, p = 0.66, cd = 1.84, la = 1, bl = 0.2 } }, { nom = "Canal rectangular, dos lados", c = { q = 0.9, q2 = 0.6, cb = 1.1, cz = 0, cn = 0.014, cs = 0.0008, p = 0.47, cd = 1.8, la = 2 } } },
  calc = function(c, R)
    if c.q2 >= c.q then return R:error("El caudal que sigue debe ser menor que el que llega") end
    local Qv = c.q - c.q2
    R:cap("Canal"); local a = H.canal(c.q, c.cb, c.cz, c.cn, c.cs); R:c("yn1", a.y, "m", "Tirante normal con Q1", "de Manning"); local k = flujo(R, c, "c", "con Q2", "n2", c.q2)
    R:c("F2", k.F, "", "Número de Froude con Q2", "v/√(g A/T)", "#/√(# · #/#)", k.v, U.g, k.A, k.T)
    if k.F >= 1 then return R:error("El canal es supercrítico con Q2: este método es para flujo subcrítico") end
    R:cap("Aliviadero"); R:c("Qv", Qv, "m³/s", "Caudal por evacuar", "Q1 − Q2", "# − #", c.q, c.q2)
    if k.y <= c.p then return R:error("La cresta (" .. N(c.p) .. " m) está por encima del agua con Q2 (" .. N(k.y, 4) .. " m)") end
    local cd = c.cd * (c.la == 2 and 2 or 1)
    local x, pt = lateral(c.q, c.q2, c.cb, c.cz, c.p, cd, k.E)
    if not x then return R:error(pt == "cresta" and "Al inicio el agua queda por debajo de la cresta: baje la cresta" or "La energía no alcanza para pasar Q1: el flujo se vuelve crítico al inicio") end
    R:teo("Con E constante, el tirante de cada caudal sale de E = y + Q²/(2g A²). Cada tramo deja salir ΔQ, y su largo es ΔQ/[C (y − p)^1.5]. Se suman 40 tramos desde aguas abajo.")
    R:form("ΔL = ΔQ/[C (y − p)^1.5]")
    local n = #pt; local h1, h2 = pt[n][2] - c.p, k.y - c.p
    R:c("y1", pt[n][2], "m", "Tirante al inicio de la cresta", "de E = y + Q1²/(2g A²)"); R:c("h1", h1, "m", "Carga al inicio", "y1 − p", "# − #", pt[n][2], c.p); R:c("h2", h2, "m", "Carga al final", "yn2 − p", "# − #", k.y, c.p)
    R:c("L", x, "m", "Longitud de la cresta" .. (c.la == 2 and ", en cada lado" or ""), "Σ ΔL")
    local hm = (h1 + h2) / 2; local lf = Qv / (cd * hm ^ 1.5); R:c("Lf", lf, "m", "Comparación con la carga media (Forchheimer)", "Qv/(C hm^1.5)", "#/(# · #^1.5)", Qv, cd, hm)
    local A1, _, T1 = H.sec(c.cb, c.cz, pt[n][2]); local F1 = c.q / A1 / sqrt(U.g * A1 / T1); R:c("F1", F1, "", "Número de Froude al inicio", "v/√(g A/T)")
    R:c("Hm", k.y + c.bl, "m", "Altura del muro opuesto", "yn2 + BL", "# + #", k.y, c.bl)
    local fil = {}; for i = n, 1, -5 do fil[#fil + 1] = { N(x - pt[i][1], 4), N(pt[i][2], 4), N(pt[i][2] - c.p, 4), N(pt[i][3], 4) } end
    R:tabla({ "x m", "y m", "h m", "Q m³/s" }, fil); R:mtabla({ "x m", "y m", "h m", "Q m³/s" }, fil)
    R:revisar(F1 < 0.9, "Flujo subcrítico en toda la cresta"); R:revisar(h1 >= 0.02, "Carga al inicio de al menos 2 cm"); R:revisar(x <= 30 or nil, x <= 30 and "Longitud razonable" or "Muy larga: baje la cresta o use los dos lados")
    R.titular = "Cresta de " .. N(x, 4) .. " m para evacuar " .. N(Qv, 4) .. " m³/s"
    local e = 0.25 * x; local ag, su = { -e, 0, x + e, 0, x + e, k.y }, { -e, pt[n][2] }
    for i = 1, n, 4 do ag[#ag + 1] = x - pt[i][1]; ag[#ag + 1] = pt[i][2] end; ag[#ag + 1] = -e; ag[#ag + 1] = pt[n][2]
    for i = n, 1, -4 do su[#su + 1] = x - pt[i][1]; su[#su + 1] = pt[i][2] end; su[#su + 1] = x + e; su[#su + 1] = k.y
    R:grafico{ nom = "Perfil en el canal", dato = "Qv " .. N(Qv, 4) .. " m³/s   h1 " .. N(h1, 3) .. "   h2 " .. N(h2, 3) .. " m", dib = { { "terr", { -e, 0, x + e, 0, x + e, -0.12 * k.y, -e, -0.12 * k.y } }, { "agua", ag }, { "lin", "azul", su }, { "lin", "negro", { 0, 0, 0, c.p, x, c.p, x, 0 }, nom = "Cresta" }, { "lin", "verde", { -e, k.E, x + e, k.E }, true, nom = "Energía" }, { "ch", 0, x, c.p / 2, "L " .. N(x, 4) } } }
    local p1 = {}; for i = n, 1, -1 do p1[#p1 + 1] = x - pt[i][1]; p1[#p1 + 1] = pt[i][3] end
    R:grafico{ nom = "Caudal en el canal", x = { min = 0, max = x, tit = "distancia, m" }, y = { min = 0, max = c.q * 1.1, tit = "Q, m³/s" }, lee = { "x", "m", "Q", "m³/s" }, series = { { nom = "Q en el canal", col = "azul", pts = p1 } } }
  end }

-- ------------------------------------------------------------- toma lateral con compuerta y tubo
L[2] = { id = "DI2", nom = "Toma lateral con tubo", sub = "compuerta, diámetro, pérdidas y cotas",
  ayuda = "Toma de un canal secundario con compuerta y tubo lleno (criterio USBR). El borde superior del tubo a la entrada queda 1.78 hv + 0.0762 m por debajo del agua. SLAC: superficie del agua en el canal; SLAL: en el lateral.",
  campos = junta({ { id = "q0", etq = "Caudal del canal", dim = "m³/s", pos = true } }, { canal("c", "") }, { { id = "ct", etq = "Cota del fondo del canal", dim = "m", neg = true, def = 100 }, { id = "q", etq = "Caudal de la toma", dim = "m³/s", pos = true } }, { canal("l", " lat.") },
    { { id = "v", etq = "Velocidad en el tubo", dim = "m/s", pos = true, def = 1.07 }, { id = "d", etq = "Diámetro", dim = "m", pos = true, opc = true }, { id = "lg", etq = "Longitud del tubo", dim = "m", pos = true }, { id = "n", etq = "n del tubo", pos = true, def = 0.013 }, { id = "ke", etq = "Ke entrada", min = 0, def = 0.5 }, { id = "ks", etq = "Ks salida", min = 0, def = 1 }, { id = "ca", etq = "Cota del agua exigida", dim = "m", neg = true, opc = true } }),
  ejemplos = { { nom = "Toma de 0.6 m³/s", c = { q0 = 2.5, cb = 1.2, cz = 1, cn = 0.015, cs = 0.0008, ct = 100, q = 0.6, lb = 0.7, lz = 1, ln = 0.015, ls = 0.0008, v = 1.07, lg = 6, n = 0.013, ke = 0.5, ks = 1 } }, { nom = "Toma pequeña con cota exigida", c = { q0 = 1, cb = 1, cz = 1, cn = 0.025, cs = 0.0008, ct = 312.4, q = 0.15, lb = 0.4, lz = 1, ln = 0.025, ls = 0.001, v = 1, lg = 8, ca = 313 } } },
  calc = function(c, R)
    local g = U.g
    if c.q >= c.q0 then return R:error("La toma lleva más caudal que el canal") end
    R:cap("Canales"); local a = flujo(R, c, "c", "principal", "", c.q0); local k = flujo(R, c, "l", "lateral", "l", c.q)
    R:cap("Tubo"); local D, pu = c.d
    if not D then local x = sqrt(4 * c.q / (pi * c.v)); R:c("Dreq", x, "m", "Diámetro requerido", "√[4Q/(π v)]", "√[4 · #/(π · #)]", c.q, c.v); D, pu = H.comercial(x) end
    R:c("D", D, "m", "Diámetro adoptado" .. (pu and " (" .. pu .. '")' or ""))
    local v = 4 * c.q / (pi * D * D); local hv = v * v / 2 / g
    R:c("v", v, "m/s", "Velocidad", "4Q/(π D²)", "4 · #/(π · #²)", c.q, D); R:c("hv", hv, "m", "Carga de velocidad", "v²/(2g)", "#²/#", v, 2 * g)
    local he, hf, hs = c.ke * hv, H.mann_t(c.q, D, c.n) * c.lg, c.ks * hv; local dh = he + hf + hs
    R:c("he", he, "m", "Entrada", "Ke hv", "# · #", c.ke, hv); R:c("hf", hf, "m", "Fricción", "10.294 n² Q² L/D^(16/3)", "10.294 · #² · #² · #/#^(16/3)", c.n, c.q, c.lg, D); R:c("hs", hs, "m", "Salida", "Ks hv", "# · #", c.ks, hv); R:c("Δh", dh, "m", "Carga total necesaria", "he + hf + hs", "# + # + #", he, hf, hs)
    R:cap("Cotas y caja")
    local sc = c.ct + a.y; local sl = sc - dh; local zt = sc - 1.78 * hv - 0.0762
    R:c("SLAC", sc, "m", "Agua en el canal principal", "cota + y", "# + #", c.ct, a.y); R:c("SLAL", sl, "m", "Agua en el lateral", "SLAC − Δh", "# − #", sc, dh); R:c("Zt", zt, "m", "Corona del tubo a la entrada", "SLAC − 1.78 hv − 0.0762", "# − 1.78 · # − 0.0762", sc, hv); R:c("Zf", zt - D, "m", "Fondo del tubo a la entrada", "Zt − D", "# − #", zt, D); R:c("Zl", sl - k.y, "m", "Fondo del canal lateral", "SLAL − yl", "# − #", sl, k.y)
    R:c("Bc", D + 0.305, "m", "Ancho de la caja de entrada", "D + 0.305", "# + 0.305", D); R:c("Lt", max(1.525, abs(k.T - D - 0.305) / 2 / math.tan(12.5 * pi / 180)), "m", "Transición de salida", "|T − (D + 0.305)|/(2 tan 12.5°) ≥ 1.525")
    R:revisar(v <= 1.53, "Velocidad en el tubo ≤ 1.53 m/s, salida sin disipador"); R:revisar(a.F < 1 and k.F < 1, "Los dos canales tienen flujo subcrítico"); if c.ca then R:revisar(sl >= c.ca, "El agua llega a la cota exigida: " .. N(sl, 7) .. " ≥ " .. N(c.ca, 7)) end
    R:revisar(zt - D >= c.ct or nil, zt - D >= c.ct and "El tubo queda por encima del fondo del canal" or "El tubo baja del fondo del canal: hace falta una caja de entrada")
    R.titular = "Tubo de " .. N(D, 4) .. " m" .. (pu and " (" .. pu .. '")' or "") .. ", Δh = " .. N(dh, 3) .. " m"
    local zf = min(zt - D, sl + 0.0 - D); local zi = zt - D; local tp = sc + 0.35
    local e = 0.25 * c.lg; local Ltt = 1.525; local x2 = c.lg + Ltt; local xf = x2 + e; local x0 = -a.y * c.cz - c.cb * 0.6 - 0.4; local zo = min(zi, sl - D)
    local low = min(zi, zo, c.ct, sl - k.y) - 0.3
    R:grafico{ nom = "Perfil de la toma", dato = "v " .. N(v, 4) .. " m/s   SLAC " .. N(sc, 7) .. "   SLAL " .. N(sl, 7), dib = { { "terr", { x0, tp, x0, low, xf, low, xf, sl - k.y, x2, sl - k.y, c.lg, zo, 0, zi, -0.4, zi, -0.4, c.ct, x0, c.ct } }, { "agua", { x0, c.ct, -0.4, c.ct, -0.4, zi, 0, zi, 0, sc, x0, sc } }, { "agua", { 0, zi, c.lg, zo, c.lg, zo + D, 0, zi + D } }, { "agua", { c.lg, zo, x2, sl - k.y, xf, sl - k.y, xf, sl, c.lg, sl } }, { "rell", { 0, zi + D, c.lg, zo + D, c.lg, tp, 0, tp } }, { "lin", "azul", { x0, sc, 0, sc } }, { "lin", "azul", { c.lg, sl, xf, sl } }, { "lin", "negro", { 0, zi + D, 0, tp + 0.25 }, nom = "Compuerta" }, { "lin", "verde", { x0, sc, 0, sc, 0, sc - he, c.lg, sl + hs, xf, sl }, true, nom = "Energía" } } }
  end }

-- ------------------------------------------------------------- partidor
L[3] = { id = "DI3", nom = "Partidor proporcional", sub = "reparto por ancho con sección crítica en el umbral",
  ayuda = "El umbral crea flujo crítico, así el reparto depende solo del ancho de cada ramal y no de lo que pase aguas abajo. Se usa la mayor de dos alturas: la que fuerza el crítico y la que mantiene la descarga libre (tirante aguas abajo sobre el umbral ≤ k H).",
  campos = junta({ { id = "q", etq = "Caudal que llega", dim = "m³/s", pos = true }, { id = "q1", etq = "Caudal del ramal 1", dim = "m³/s", pos = true } }, { canal("c", "") }, { { id = "b", etq = "Ancho total de la cresta", dim = "m", pos = true, opc = true } }, { canal("e", " ramal 1") }, { canal("f", " ramal 2") }, { { id = "k", etq = "Sumergencia límite k", pos = true, max = 0.95, def = 0.8 }, { id = "p", etq = "Umbral adoptado", dim = "m", min = 0, opc = true }, { id = "bl", etq = "Bordo libre", dim = "m", min = 0, def = 0.2 } }),
  ejemplos = { { nom = "Repartir 0.9 m³/s en 0.55 y 0.35", c = { q = 0.9, q1 = 0.55, cb = 1.4, cz = 0, cn = 0.015, cs = 0.0008, eb = 0.9, ez = 0, en = 0.015, es = 0.001, fb = 0.7, fz = 0, fn = 0.015, fs = 0.001, k = 0.8, bl = 0.2 } }, { nom = "Partes iguales, canales trapezoidales", c = { q = 1.2, q1 = 0.6, cb = 1, cz = 1, cn = 0.015, cs = 0.0008, b = 1.5, eb = 0.6, ez = 1, en = 0.015, es = 0.001, fb = 0.6, fz = 1, fn = 0.015, fs = 0.001 } } },
  calc = function(c, R)
    local g = U.g
    if c.q1 >= c.q then return R:error("El ramal 1 no puede llevar más que el caudal que llega") end
    local q2 = c.q - c.q1
    R:cap("Canales"); local a = flujo(R, c, "c", "de llegada", "n"); local e1, e2 = flujo(R, c, "e", "del ramal 1", "1", c.q1), flujo(R, c, "f", "del ramal 2", "2", q2)
    R:cap("Reparto"); local B = c.b or c.cb
    R:c("B", B, "m", "Ancho total de la cresta"); R:c("b1", B * c.q1 / c.q, "m", "Ancho del ramal 1", "B Q1/Q", "# · #/#", B, c.q1, c.q); R:c("b2", B * q2 / c.q, "m", "Ancho del ramal 2", "B Q2/Q", "# · #/#", B, q2, c.q); R:c("%1", c.q1 / c.q * 100, "%", "Parte del ramal 1", "Q1/Q", "#/#", c.q1, c.q)
    R:cap("Umbral")
    local q = c.q / B; local yc = (q * q / g) ^ (1 / 3); local h = 1.5 * yc
    R:c("q", q, "m²/s", "Caudal unitario", "Q/B", "#/#", c.q, B); R:c("yc", yc, "m", "Tirante crítico sobre la cresta", "(q²/g)^(1/3)", "(#²/#)^(1/3)", q, g); R:c("H", h, "m", "Energía sobre la cresta", "1.5 yc", "1.5 · #", yc)
    local pc, ps = a.E - h, max(e1.y, e2.y) - c.k * h
    R:c("pc", pc, "m", "Umbral mínimo para el crítico", "En − H", "# − #", a.E, h); R:c("ps", ps, "m", "Umbral mínimo para descarga libre", "máx(y1, y2) − k H", "# − # · #", max(e1.y, e2.y), c.k, h)
    local pm = max(0, pc, ps); local p = c.p or H.arriba(pm, 0.01); R:c("p", p, "m", "Umbral adoptado", not c.p and "el mayor, a múltiplos de 0.01" or nil)
    local E = p + h; local ya = H.raiz(function(y) return H.E(c.q, c.cb, c.cz, y) - E end, a.yc, E + 1) or a.y
    R:c("ya", ya, "m", "Tirante aguas arriba del umbral", "de p + H = y + v²/(2g)", "de # + # = y + v²/(2g)", p, h); R:c("Δy", ya - a.y, "m", "Remanso sobre el tirante normal", "ya − yn", "# − #", ya, a.y); R:c("Lc", 3 * h, "m", "Longitud de la cresta", "3 H", "3 · #", h); R:c("Hm", ya + c.bl, "m", "Altura de los muros", "ya + BL", "# + #", ya, c.bl)
    R:revisar(p >= pc - 1e-9, "Hay sección crítica sobre el umbral"); R:revisar(p >= ps - 1e-9, "Descarga libre en los dos ramales"); R:revisar(min(c.q1, q2) / c.q >= 0.1 or nil, min(c.q1, q2) / c.q >= 0.1 and "Cada ramal lleva al menos 10 %" or "Un ramal lleva menos de 10 %: el reparto pierde precisión"); R:revisar(a.F < 1, "Canal de llegada subcrítico")
    R.titular = "b1 = " .. N(B * c.q1 / c.q, 4) .. " m, b2 = " .. N(B * q2 / c.q, 4) .. " m, umbral de " .. N(p, 3) .. " m"
    local b1 = B * c.q1 / c.q; local l = 3 * h; local y0 = B - b1; local u = B * 0.9
    local d = { { "agua", { -1.5 * B, 0, l, 0, l + 1.5 * B, -u, l + 1.5 * B + 0.4 * y0, -u + y0, l + 0.25 * B, y0, l + 1.5 * B + 0.4 * b1, B + u - b1, l + 1.5 * B, B + u, l, B, -1.5 * B, B } }, { "umbral", { 0, 0, l, 0, l, B, 0, B } }, { "lin", "negro", { l * 0.5, y0, l + 0.25 * B, y0 } }, { "fle", -1.3 * B, B / 2, -0.3 * B, B / 2 }, { "fle", l + 0.5 * B, y0 + 0.62 * b1 + 0.12 * B, l + 1.3 * B, B + 0.55 * u - 0.3 * b1 }, { "fle", l + 0.5 * B, 0.4 * y0 - 0.12 * B, l + 1.3 * B, -0.62 * u + 0.4 * y0 }, { "txt", l + 1.75 * B, B + u * 0.8, "1" }, { "txt", l + 1.75 * B, -u * 0.8, "2" } }
    R:grafico{ nom = "Planta", dib = d, plano = true, der = 50, dato = "Q1 " .. N(c.q1, 4) .. "   Q2 " .. N(q2, 4) .. " m³/s   p " .. N(p, 3) .. " m" }
    local ym = max(e1.y, e2.y); local x0, xf = -4 * h, l + 4 * h
    R:grafico{ nom = "Perfil por el umbral", dato = "yc " .. N(yc, 4) .. "   H " .. N(h, 4) .. "   ya " .. N(ya, 4) .. " m", dib = { { "terr", { x0, 0, xf, 0, xf, -0.12 * ya, x0, -0.12 * ya } }, { "agua", { x0, 0, xf, 0, xf, ym, l + 1.5 * h, ym, l + 0.4 * h, min(ym, p + 0.6 * yc), l, p + yc * 0.8, l * 0.6, p + yc, 0, p + 1.25 * yc, -h, ya, x0, ya } }, { "umbral", { 0, 0, l, 0, l, p, 0, p } }, { "lin", "azul", { x0, ya, -h, ya, 0, p + 1.25 * yc, l * 0.6, p + yc, l, p + yc * 0.8, l + 0.4 * h, min(ym, p + 0.6 * yc), l + 1.5 * h, ym, xf, ym } }, { "lin", "rojo", { 0, p + yc, l, p + yc }, true, nom = "Crítico" }, { "lin", "verde", { x0, E, l, E, l + 1.5 * h, min(E, max(e1.E, e2.E)), xf, min(E, max(e1.E, e2.E)) }, true, nom = "Energía" } } }
  end }

-- ------------------------------------------------------------- toma parcelaria
local ver = function(c) return c.ti == 3 end
local ori = function(c) return c.ti ~= 3 end
local function gasto(c, a, b, h)       -- caudal; a abertura, b ancho, h carga
  local g = U.g
  if c.ti == 3 then
    local q = c.cv * b * h ^ 1.5
    if c.de == 2 then q = q * max(0, 1 - (max(0, c.y2 - c.p) / h) ^ 1.5) ^ 0.385 end
    return q
  end
  local k = c.de == 2 and h - c.y2 or c.ti == 1 and h - c.cc * a or h - a / 2
  return k > 0 and c.cd * a * b * sqrt(2 * g * k) or 0
end
L[4] = { id = "DI4", nom = "Toma parcelaria", sub = "compuerta, orificio o vertedero, libre o sumergido",
  ayuda = "Deje vacío solo el dato que busca, según «Hallar». Compuerta: abertura en el fondo del canal. Orificio: abertura con el agua por encima; la carga se mide desde el borde inferior. Vertedero: la carga se mide desde la cresta. Con área y lámina calcula el tiempo de riego.",
  campos = { { id = "ti", etq = "Tipo", tipo = "opcion", ops = { "Compuerta de fondo", "Orificio", "Vertedero" } }, { id = "de", etq = "Descarga", tipo = "opcion", ops = { "Libre", "Sumergida" } }, { id = "ha", etq = "Hallar", tipo = "opcion", ops = { "Ancho", "Abertura o carga", "Caudal" } },
    { id = "q", etq = "Caudal", dim = "L/s", pos = true, si = function(c) return c.ha ~= 3 end }, { id = "b", etq = "Ancho", dim = "m", pos = true, si = function(c) return c.ha ~= 1 end }, { id = "a", etq = "Abertura", dim = "m", pos = true, si = function(c) return ori(c) and c.ha ~= 2 end }, { id = "h", etq = "Carga aguas arriba", dim = "m", pos = true, si = function(c) return ori(c) or c.ha ~= 2 end },
    { id = "p", etq = "Altura de la cresta", dim = "m", min = 0, def = 0, si = function(c) return ver(c) and c.de == 2 end }, { id = "y2", etq = "Tirante aguas abajo", dim = "m", pos = true, si = function(c) return c.de == 2 end }, { id = "cd", etq = "Coeficiente Cd", pos = true, max = 1, def = 0.6, si = ori }, { id = "cc", etq = "Contracción Cc", pos = true, max = 1, def = 0.61, si = function(c) return c.ti == 1 and c.de == 1 end }, { id = "cv", etq = "C del vertedero", pos = true, max = 2.3, def = 1.84, si = ver },
    { id = "ar", etq = "Área de la parcela", dim = "ha", pos = true, opc = true }, { id = "lb", etq = "Lámina bruta", dim = "mm", pos = true, opc = true } },
  ejemplos = { { nom = "Abertura de una compuerta para 60 L/s", c = { ti = 1, de = 1, ha = 2, q = 60, b = 0.5, h = 0.55, cd = 0.6, cc = 0.61, ar = 1.5, lb = 70 } }, { nom = "Orificio sumergido", c = { ti = 2, de = 2, ha = 3, b = 0.4, a = 0.2, h = 0.7, y2 = 0.5, cd = 0.6 } }, { nom = "Ancho de un vertedero sumergido", c = { ti = 3, de = 2, ha = 1, q = 80, h = 0.25, p = 0.4, y2 = 0.5, cv = 1.84, ar = 2, lb = 80 } } },
  calc = function(c, R)
    local a, b, h, Q = c.a, c.b, c.h, c.q and c.q / 1000
    R:cap("Cálculo de la toma")
    if c.de == 2 then
      if ori(c) and c.y2 >= c.h then return R:error("El agua de abajo está tan alta como la de arriba: no hay flujo") end
      if ori(c) and a and c.y2 < a then return R:error("Con descarga sumergida, el tirante aguas abajo debe cubrir la abertura") end
      if ver(c) and h and c.y2 - c.p >= h then return R:error("El agua de abajo está tan alta como la de arriba: no hay flujo") end
    end
    local f, k
    if ver(c) then f = "C b h^1.5" .. (c.de == 2 and " [1 − ((y2 − p)/h)^1.5]^0.385" or "") else f = "Cd b a √[2g " .. (c.de == 2 and "(h − y2)" or c.ti == 1 and "(h − Cc a)" or "(h − a/2)") .. "]" end
    if c.ha == 1 then b = Q / gasto(c, a, 1, h)
    elseif c.ha == 2 then
      if ver(c) then local lo = c.de == 2 and max(1e-4, c.y2 - c.p) or 1e-4; h = H.raiz(function(x) return gasto(c, nil, b, x) - Q end, lo + 1e-6, 10) else
        -- el caudal crece con la abertura hasta un maximo: se busca en la rama util
        local tope = c.de == 2 and c.y2 or c.ti == 1 and min(h, 2 / 3 * h / c.cc) or 2 * h / 3
        a = H.raiz(function(x) return gasto(c, x, b, h) - Q end, 1e-5, tope) end
      if not (ver(c) and h or ori(c) and a) then return R:error("Con ese ancho y esa carga no pasa el caudal: agrande el ancho") end
    else Q = gasto(c, a, b, h) end
    R:form("Q = " .. f)
    if ver(c) and c.de == 2 then R:c("fs", max(0, 1 - (max(0, c.y2 - c.p) / h) ^ 1.5) ^ 0.385, "", "Reducción por sumergencia (Villemonte)", "[1 − ((y2 − p)/h)^1.5]^0.385", "[1 − ((# − #)/#)^1.5]^0.385", c.y2, c.p, h) end
    if ori(c) then k = c.de == 2 and h - c.y2 or c.ti == 1 and h - c.cc * a or h - a / 2; R:c("Hc", k, "m", "Carga que mueve el agua", c.de == 2 and "h − y2" or c.ti == 1 and "h − Cc a" or "h − a/2") end
    if c.ha == 1 then R:c("b", b, "m", "Ancho", "Q/(Q por metro de ancho)", "#/#", Q, Q / b) elseif c.ha == 2 then if ver(c) then R:c("h", h, "m", "Carga sobre la cresta", "la que cumple la fórmula de Q") else R:c("a", a, "m", "Abertura", "la que cumple la fórmula de Q") end end
    if ver(c) then R:c("Q", Q * 1000, "L/s", "Caudal", c.ha == 3 and f or nil) else R:c("Q", Q * 1000, "L/s", "Caudal", "Cd b a √(2g Hc)", "1000 · # · # · # · √(# · #)", c.cd, b, a, 2 * U.g, k); R:c("v", Q / (a * b), "m/s", "Velocidad en la abertura", "Q/(a b)", "#/(# · #)", Q, a, b) end
    if c.ar and c.lb then local V = 10 * c.lb * c.ar; R:cap("Riego de la parcela"); R:c("V", V, "m³", "Volumen por riego", "10 Lb A", "10 · # · #", c.lb, c.ar); R:c("T", V / Q / 3600, "h", "Tiempo de riego", "V/(3600 Q)", "#/(3600 · #)", V, Q) end
    if ori(c) and c.de == 1 then R:revisar(c.ti == 2 and h >= 1.5 * a or c.ti == 1 and a <= 2 / 3 * h, "El agua cubre bien la abertura, trabaja como orificio") end
    if ver(c) and c.de == 2 then R:revisar((c.y2 - c.p) / h <= 0.8, "Sumergencia (y2 − p)/h ≤ 0.8") end
    if ori(c) then R:revisar(Q / (a * b) <= 3, "Velocidad en la abertura ≤ 3 m/s") end
    R.titular = c.ha == 1 and "Ancho de " .. N(b, 4) .. " m" or c.ha == 2 and (ver(c) and "Carga de " .. N(h, 4) or "Abertura de " .. N(a, 4)) .. " m" or "Pasan " .. N(Q * 1000, 4) .. " L/s"
    -- dibujo
    local w = ver(c) and h * 4 or h * 2.2; local P = ver(c) and (c.de == 2 and c.p or 1.2 * h) or 0; local z0 = c.ti == 2 and 0.25 * h or 0
    local ya = P + h + z0; local yb = c.de == 2 and c.y2 + z0 or ver(c) and 0.35 * h or c.ti == 1 and c.cc * a or 0.4 * a
    local d = { { "terr", { -w, 0, w, 0, w, -0.12 * ya, -w, -0.12 * ya } }, { "agua", { -w, 0, 0, 0, 0, ya, -w, ya } } }
    local e = 0.04 * w
    if ver(c) then d[#d + 1] = { "agua", { 0, 0, w, 0, w, yb, 0.35 * w, yb, 0.2 * w, max(yb, P * 0.5), e, P + 0.7 * h, 0, ya } }; d[#d + 1] = { "conc", { 0, 0, e, 0, e, P, 0, P } }; if P > 0 then d[#d + 1] = { "cv", -0.6 * w, 0, P, "p " .. N(P, 3) } end; d[#d + 1] = { "cv", -0.6 * w, P, ya, "h " .. N(h, 3) }
    else
      d[#d + 1] = { "agua", c.ti == 2 and c.de == 1 and { 0, z0, 0, z0 + a, 0.25 * w, z0 * 0.6 + a, 0.5 * w, yb, w, yb, w, 0, 0.4 * w, 0, 0.2 * w, z0 * 0.6 } or { 0, 0, w, 0, w, yb, 0, c.de == 2 and yb or a } }
      d[#d + 1] = { "conc", { 0, z0 + a, e, z0 + a, e, ya * 1.15, 0, ya * 1.15 } }; if z0 > 0 then d[#d + 1] = { "conc", { 0, 0, e, 0, e, z0, 0, z0 } } end
      d[#d + 1] = { "cv", 0.12 * w, z0, z0 + a, "a " .. N(a, 3) }; d[#d + 1] = { "cv", -0.6 * w, z0, ya, "h " .. N(h, 3) }; if c.de == 2 then d[#d + 1] = { "cv", 0.7 * w, z0, yb, "y2 " .. N(c.y2, 3) } end
    end
    R:grafico{ nom = "Perfil", dib = d, dato = "Q " .. N(Q * 1000, 4) .. " L/s   b " .. N(b, 4) .. " m" }
  end }
return L
