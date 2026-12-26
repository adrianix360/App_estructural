-- mod/compuer.lua - Compuertas articuladas: plana, curva y en L. Momentos positivos en sentido antihorario.
local U = require("core.unid")
local H = require("core.hidro")
local N = U.N
local L = {}
local pi, sin, cos, rad = math.pi, math.sin, math.cos, math.rad
local function op(n, k) return function(c) return c[k or "op"] == n end end

L[1] = { id = "GA1", nom = "Compuerta plana articulada", sub = "fuerza para sostenerla, bisagra y nivel que la abre",
  ayuda = "El líquido principal está a la izquierda. θ es el ángulo de la compuerta desde la horizontal derecha hasta su extremo superior: menos de 90° se inclina a la derecha y más de 90°, sobre el líquido. Los niveles se miden desde el extremo inferior. P positiva empuja contra el líquido. Para el nivel que la abre, busque h1 con P = 0.",
  campos = { { id = "L", etq = "Longitud L", dim = "L", pos = true }, { id = "b", etq = "Ancho b", dim = "L", pos = true }, { id = "th", sim = "θ", etq = "Ángulo θ", dim = "ang", def = 90, min = 1, max = 179 }, { id = "bi", etq = "Bisagra", tipo = "opcion", ops = { "Extremo superior", "Extremo inferior", "Intermedia" } }, { id = "x", etq = "Bisagra desde el extremo inferior", dim = "L", pos = true, si = op(3, "bi") },
    { id = "h1", etq = "Nivel izquierdo h1", dim = "L", neg = true }, { id = "S1", etq = "S izquierda", dim = "S", def = 1, pos = true }, { id = "pg", etq = "Gas a la izquierda pg", dim = "p", def = 0, neg = true }, { id = "h2", etq = "Nivel derecho h2", dim = "L", def = 0, neg = true }, { id = "S2", etq = "S derecha", dim = "S", def = 1, pos = true },
    { id = "W", etq = "Peso de la compuerta W", dim = "F", def = 0, min = 0 }, { id = "di", etq = "Dirección de P", tipo = "opcion", ops = { "Normal a la compuerta", "Horizontal", "Vertical" } }, { id = "d", etq = "P desde la bisagra (extremo si vacío)", dim = "L", opc = true, pos = true, noinc = true } },
  sal = { { id = "P", etq = "Fuerza P", dim = "F", neg = true }, { id = "RO", etq = "Reacción en la bisagra", dim = "F" } },
  ejemplos = { { nom = "Bisagra arriba, agua a la izquierda", c = { L = 2, b = 1.5, th = 90, bi = 1, h1 = 3 } }, { nom = "Inclinada con bisagra abajo y peso", c = { L = 3, b = 2, th = 60, bi = 2, h1 = 2, W = 12 } }, { nom = "Nivel que la abre", c = { L = 3.5, b = 1, th = 130, bi = 2, W = 15 }, inc = { "h1", "P", 0 } }, { nom = "Agua a los dos lados", c = { L = 2.4, b = 1.2, th = 90, bi = 1, h1 = 3, h2 = 1.2 } } },
  calc = function(c, R, u)
    local a = rad(c.th); local ca, sa = cos(a), sin(a)
    local s0 = c.bi == 1 and c.L or c.bi == 2 and 0 or c.x
    if s0 > c.L then return R:error("La bisagra intermedia debe quedar dentro de la compuerta") end
    -- fuerza y momento de un lado: s desde el extremo inferior
    local f = H.forma(1, c.b, c.L)
    local function lado(h, S, pg) local l = H.lado(h, pg, u.gw, S); local F, Ms = H.placa(l, f, c.L * sa, sa); return l, F, F ~= 0 and c.L - Ms / F or 0 end
    local l1, F1, q1 = lado(c.h1, c.S1, c.pg); local l2, F2, q2 = lado(c.h2, c.S2, 0)
    -- normal que empuja el liquido izquierdo: (sen, -cos); el momento de n·F en s es -(s - s0)·F
    local M1, M2 = -(q1 - s0) * F1, (q2 - s0) * F2
    local MW = -(c.L / 2 - s0) * ca * c.W
    local dP = c.d or (c.bi == 1 and c.L or c.bi == 2 and c.L or math.max(s0, c.L - s0))
    local sg = (c.bi == 1 or c.bi == 3 and s0 >= c.L - s0) and -1 or 1       -- P va hacia el extremo mas lejano
    local rx, rz = sg * dP * ca, sg * dP * sa
    local px, pz
    if c.di == 1 then px, pz = -sa, ca elseif c.di == 2 then px, pz = -1, 0 else px, pz = 0, 1 end
    local br = rx * pz - rz * px
    if math.abs(br) < 1e-9 * c.L then return R:error("Con esa dirección P no da momento respecto a la bisagra") end
    local P = -(M1 + M2 + MW) / br
    R:paso("Empuje de la izquierda"); R:form("F1 = b·∫p·ds"); R:sus("F1 = " .. N(F1) .. " " .. u.F .. ", a " .. N(q1) .. " " .. u.L .. " del extremo inferior")
    if c.h2 > 0 then R:paso("Empuje de la derecha"); R:sus("F2 = " .. N(F2) .. " " .. u.F .. ", a " .. N(q2) .. " " .. u.L .. " del extremo inferior") end
    R:paso("Momentos respecto a la bisagra"); R:teo("Positivos en sentido antihorario."); R:sus("MF1 = " .. N(F1) .. "·" .. N(math.abs(q1 - s0)) .. "   con signo " .. N(M1) .. " " .. u.par); if c.h2 > 0 then R:sus("MF2 = " .. N(M2) .. " " .. u.par) end
    if c.W > 0 then R:sus("MW = " .. N(c.W) .. "·" .. N(math.abs((c.L / 2 - s0) * ca)) .. "   con signo " .. N(MW) .. " " .. u.par) end
    R:paso("Fuerza P"); R:form("ΣM = 0: MF1 + MF2 + MW + P·brazo = 0"); R:sus("P = " .. N(math.abs(M1 + M2 + MW)) .. "/" .. N(math.abs(br)) .. "   P = " .. N(P) .. " " .. u.F)
    local Rx, Rz = -(F1 * sa - F2 * sa + P * px), -(-F1 * ca + F2 * ca - c.W + P * pz)
    local RO = math.sqrt(Rx ^ 2 + Rz ^ 2)
    R:paso("Reacción en la bisagra"); R:form("ΣFx = 0   ΣFz = 0"); R:sus("Rx = " .. N(Rx) .. " " .. u.F .. "   Rz = " .. N(Rz) .. " " .. u.F); R:sus("R = " .. N(RO) .. " " .. u.F)
    R:seccion("Resultados"); R:dato("P", P, u.F, math.abs(P) < 1e-9 * (math.abs(F1) + c.W + 1e-9) and "en equilibrio sin P" or P > 0 and "contra el líquido izquierdo" or "en sentido contrario al dibujado"); R:dato("F1", F1, u.F, "a " .. N(q1) .. " " .. u.L .. " del extremo inferior"); if c.h2 > 0 then R:dato("F2", F2, u.F, "a " .. N(q2) .. " " .. u.L .. " del extremo inferior") end
    R:dato("Rx", Rx, u.F, "+ derecha"); R:dato("Rz", Rz, u.F, "+ arriba"); R:dato("R", RO, u.F, "reacción en la bisagra")
    R.v.P, R.v.RO, R.v.F1, R.v.F2, R.v.q1, R.v.q2, R.v.s0, R.v.l1, R.v.l2, R.v.rx, R.v.rz, R.v.px, R.v.pz, R.v.Rx, R.v.Rz = P, RO, F1, F2, q1, q2, s0, l1, l2, rx, rz, px, pz, Rx, Rz
    R.titular = "P = " .. N(P, 4) .. " " .. u.F .. "   R = " .. N(RO, 4) .. " " .. u.F
  end,
  fig = function(F, c, v, u)
    local a = rad(c.th); local ca, sa, l = cos(a), sin(a), c.L
    local function X(z) return z / sa * ca end
    local w = l * 0.9
    if c.h1 > 0 then F:capas(v.l1, 0, math.min(0, l * ca) - w, X, 1, 0); F:niv(math.min(0, l * ca) - w * 0.7, c.h1); F:cota(math.min(0, l * ca) - w, 0, math.min(0, l * ca) - w, c.h1, "h1 " .. F.S(c.h1) .. " " .. u.L, 9) end
    if c.h2 > 0 then F:capas(v.l2, 0, X, math.max(0, l * ca) + w, 1, 0); F:niv(math.max(0, l * ca) + w * 0.7, c.h2); F:cota(math.max(0, l * ca) + w, 0, math.max(0, l * ca) + w, c.h2, "h2 " .. F.S(c.h2) .. " " .. u.L, -9) end
    F:lin({ math.min(0, l * ca) - w, 0, math.max(0, l * ca) + w, 0 }, "fina"); if c.h1 > l * sa then F:lin({ l * ca, l * sa, l * ca, c.h1 * 1.05 }, "fina") end
    local pm = math.max(math.abs(H.p(v.l1, 0)), 1e-12); local p = { 0, 0 }
    if v.F1 ~= 0 then for i = 0, 16 do local s = l * i / 16; local q = H.p(v.l1, s * sa) / pm * l * 0.25; p[#p + 1] = s * ca - q * sa; p[#p + 1] = s * sa + q * ca end; p[#p + 1] = l * ca; p[#p + 1] = l * sa; F:pol(p, "prisma") end
    F:lin({ 0, 0, l * ca, l * sa }, "muro")
    if v.F1 ~= 0 then F:fl(v.q1 * ca, v.q1 * sa, c.th - 90, "F1 " .. F.S(v.F1), "rojo") end; if v.F2 ~= 0 then F:fl(v.q2 * ca, v.q2 * sa, c.th + 90, "F2 " .. F.S(v.F2), "rojo") end
    if c.W > 0 then F:fl(l / 2 * ca, l / 2 * sa, -90, "W " .. F.S(c.W), "verde") end
    local ox, oz = v.s0 * ca, v.s0 * sa
    if math.abs(v.P) > 1e-6 then F:fl(ox + v.rx, oz + v.rz, math.deg(math.atan2(v.pz, v.px)) + (v.P < 0 and 180 or 0), "P " .. F.S(math.abs(v.P)), "naranja", true) end
    F:pt(ox, oz, "O", true); F:txt(l * ca / 2, 0, "L " .. F.S(l) .. "  b " .. F.S(c.b) .. " " .. u.L .. "  θ " .. F.S(c.th) .. "°", "gris", "c", 0, 13); F.uni = u.L; F.mb = 34
  end }

-- cuartos con el liquido a la izquierda: t1 extremo, t2 extremo, fuera, altura del centro sobre el punto bajo
local Q = { { 180, 270, true, 1 }, { 90, 180, true, 0 }, { 270, 360, false, 1 }, { 0, 90, false, 0 } }
L[2] = { id = "GA2", nom = "Compuerta curva articulada", sub = "cuarto de círculo con bisagra en un extremo", ayuda = "El líquido está a la izquierda y su nivel se mide desde el punto más bajo de la compuerta. P se aplica en el otro extremo; positiva va hacia la izquierda, hacia arriba o hacia afuera del arco según la dirección elegida.",
  campos = { { id = "o", etq = "Posición", tipo = "opcion", ops = { "Convexa, el líquido por debajo", "Convexa, el líquido por encima", "Cóncava, el líquido por encima", "Cóncava, el líquido por debajo" }, def = 2 }, { id = "r", sim = "R", etq = "Radio R", dim = "L", pos = true }, { id = "b", etq = "Ancho b", dim = "L", pos = true }, { id = "bi", etq = "Bisagra", tipo = "opcion", ops = { "Extremo superior", "Extremo inferior" }, def = 2 },
    { id = "h", etq = "Nivel del líquido h", dim = "L", pos = true }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true }, { id = "pg", etq = "Presión del gas pg", dim = "p", def = 0, neg = true }, { id = "W", etq = "Peso de la compuerta W", dim = "F", def = 0, min = 0 }, { id = "di", etq = "Dirección de P", tipo = "opcion", ops = { "Horizontal", "Vertical" } } },
  sal = { { id = "P", etq = "Fuerza P", dim = "F", neg = true }, { id = "RO", etq = "Reacción en la bisagra", dim = "F" } },
  ejemplos = { { nom = "Convexa con bisagra abajo", c = { o = 2, r = 2, b = 2.5, bi = 2, h = 2 } }, { nom = "Convexa, agua por debajo", c = { o = 1, r = 1.8, b = 2, bi = 2, h = 3 } }, { nom = "Cóncava con peso", c = { o = 3, r = 1.5, b = 2, bi = 2, h = 1.5, W = 8 } }, { nom = "Nivel que la abre", c = { o = 1, r = 1.8, b = 2, bi = 1, W = 60, di = 2 }, inc = { "h", "P", 0 } } },
  calc = function(c, R, u)
    local q = Q[c.o]; local r = c.r
    local zc = q[4] * r                                    -- centro (0, zc); el punto bajo esta en z = 0
    local l = H.lado(c.h, c.pg, u.gw, c.S)
    local t1, t2 = rad(q[1]), rad(q[2])
    local FH, FV = H.arco(l, 0, zc, r, t1, t2, q[3], c.b)
    local ax, az, bx, bz = r * cos(t1), zc + r * sin(t1), r * cos(t2), zc + r * sin(t2)
    if az < bz then ax, az, bx, bz = bx, bz, ax, az end    -- a: extremo superior
    local ox, oz, ex, ez = ax, az, bx, bz
    if c.bi == 2 then ox, oz, ex, ez = bx, bz, ax, az end
    local tm = (t1 + t2) / 2; local rg = r * sin(pi / 4) / (pi / 4)
    local gx = rg * cos(tm)
    local MF = -ox * FV - (zc - oz) * FH                    -- la resultante pasa por el centro
    local MW = -(gx - ox) * c.W
    local px, pz = c.di == 1 and -1 or 0, c.di == 2 and 1 or 0
    local br = (ex - ox) * pz - (ez - oz) * px
    local P = -(MF + MW) / br
    R:paso("Fuerzas del líquido"); R:teo("Componentes sobre el arco; la resultante pasa por el centro del círculo."); R:sus("FH = " .. N(FH) .. " " .. u.F .. "   (+ derecha)"); R:sus("FV = " .. N(FV) .. " " .. u.F .. "   (+ arriba)")
    R:paso("Momentos respecto a la bisagra"); R:form("MF = −xO·FV − (zC − zO)·FH"); R:sus("MF = −(" .. N(ox) .. ")·" .. N(FV) .. " − (" .. N(zc - oz) .. ")·" .. N(FH) .. " = " .. N(MF) .. " " .. u.par)
    if c.W > 0 then R:teo("El centro de gravedad del arco está a 2·√2·R/π del centro."); R:sus("MW = −" .. N(c.W) .. "·(" .. N(gx - ox) .. ") = " .. N(MW) .. " " .. u.par) end
    R:paso("Fuerza P en el otro extremo"); R:form("MF + MW + P·brazo = 0"); R:sus("P = −(" .. N(MF + MW) .. ")/(" .. N(br) .. ") = " .. N(P) .. " " .. u.F)
    local Rx, Rz = -(FH + P * px), -(FV - c.W + P * pz); local RO = math.sqrt(Rx ^ 2 + Rz ^ 2)
    R:paso("Reacción en la bisagra"); R:sus("Rx = " .. N(Rx) .. " " .. u.F .. "   Rz = " .. N(Rz) .. " " .. u.F)
    R:seccion("Resultados"); R:dato("P", P, u.F, c.di == 1 and "+ izquierda" or "+ arriba"); R:dato("FH", FH, u.F, "+ derecha"); R:dato("FV", FV, u.F, "+ arriba"); R:dato("F", math.sqrt(FH ^ 2 + FV ^ 2), u.F, "resultante del líquido"); R:dato("Rx", Rx, u.F, "bisagra, + derecha"); R:dato("Rz", Rz, u.F, "bisagra, + arriba"); R:dato("R", RO, u.F, "reacción en la bisagra")
    R.v.P, R.v.RO, R.v.FH, R.v.FV = P, RO, FH, FV; R.v.g = { q = q, zc = zc, l = l, t1 = t1, t2 = t2, ox = ox, oz = oz, ex = ex, ez = ez, gx = gx, gz = zc + rg * sin(tm) }
    R.titular = "P = " .. N(P, 4) .. " " .. u.F .. "   R = " .. N(RO, 4) .. " " .. u.F
  end,
  fig = function(F, c, v, u)
    local g, r, o = v.g, c.r, c.o; local zc = g.zc
    local function X(z)
      local q = math.max(-1, math.min(1, (z - zc) / r)); local x = math.sqrt(1 - q * q) * r
      if o == 1 then return z > zc and -r or -x elseif o == 2 then return z > zc + r and 0 or -x elseif o == 3 then return z > zc and r or x else return z > zc + r and 0 or x end
    end
    F:capas(g.l, 0, -r * 2, X, 20, c.pg ~= 0 and r * 0.3 or 0); F:lin({ -r * 2, 0, r * 1.2, 0 }, "fina"); F:lin(H.pts_arco(0, zc, r, g.t1, g.t2, 18), "muro")
    F:niv(-r * 1.6, c.h); F:cota(-r * 2, 0, -r * 2, c.h, "h " .. F.S(c.h) .. " " .. u.L, 9)
    local m = (g.t1 + g.t2) / 2; local s = g.q[3] and -1 or 1; local fa = math.atan2(v.FV, v.FH)
    F:fl(s * r * cos(fa), zc + s * r * sin(fa), math.deg(fa), "F " .. F.S(math.sqrt(v.FH ^ 2 + v.FV ^ 2)), "rojo"); if c.W > 0 then F:fl(g.gx, g.gz, -90, "W " .. F.S(c.W), "verde") end
    if math.abs(v.P) > 1e-6 then F:fl(g.ex, g.ez, (c.di == 1 and 180 or 90) + (v.P < 0 and 180 or 0), "P " .. F.S(math.abs(v.P)), "naranja") end
    F:pt(g.ox, g.oz, "O", true); F:pt(0, zc); F:txt(0, 0, "R " .. F.S(r) .. "  b " .. F.S(c.b) .. " " .. u.L, "gris", "c", 0, 13); F.uni = u.L; F.mr = 56; F.mb = 34
  end }

L[3] = { id = "GA3", nom = "Compuerta en L", sub = "brazo vertical y horizontal, nivel que la abre", ayuda = "La bisagra O está en la esquina. El brazo vertical sube desde O y el horizontal va hacia la izquierda, con el líquido encima. Al subir el nivel la fuerza horizontal vence al agua sobre el brazo horizontal y la compuerta se abre. Para hallar ese nivel busque h con P = 0.",
  campos = { { id = "L1", etq = "Brazo vertical L1", dim = "L", pos = true }, { id = "L2", etq = "Brazo horizontal L2", dim = "L", pos = true }, { id = "b", etq = "Ancho b", dim = "L", pos = true, def = 1 }, { id = "h", etq = "Nivel sobre la bisagra h", dim = "L", pos = true }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true }, { id = "ab", etq = "Bajo el brazo horizontal", tipo = "opcion", ops = { "Aire", "Líquido a presión (sin efecto neto)" } }, { id = "W", etq = "Peso de la compuerta W", dim = "F", def = 0, min = 0 }, { id = "xg", etq = "W a la izquierda de O", dim = "L", def = 0, neg = true, si = function(c) return c.W and c.W > 0 end } },
  sal = { { id = "P", etq = "Fuerza P arriba", dim = "F", neg = true }, { id = "RO", etq = "Reacción en la bisagra", dim = "F" } },
  ejemplos = { { nom = "Nivel que la abre", c = { L1 = 4, L2 = 1.5, b = 1 }, inc = { "h", "P", 0 } }, { nom = "Fuerza para mantenerla cerrada", c = { L1 = 3, L2 = 1, b = 1.5, h = 2.8, W = 5, xg = 0.3 } } },
  calc = function(c, R, u)
    local g = c.S * u.gw
    local l = H.lado(c.h, 0, u.gw, c.S)
    local F1, Ms = H.placa(l, H.forma(1, c.b, c.L1), c.L1, 1)
    local y1 = F1 ~= 0 and c.L1 - Ms / F1 or 0
    local F2 = c.ab == 1 and g * c.h * c.L2 * c.b or 0
    local M1, M2, MW = F1 * y1, F2 * c.L2 / 2, c.W * (c.xg or 0)
    local P = (M1 - M2 - MW) / c.L1
    R:paso("Brazo vertical")
    if c.h <= c.L1 then R:form("F1 = γ·h²·b/2   a h/3 de O"); R:sus("F1 = " .. N(g) .. "·" .. N(c.h) .. "²·" .. N(c.b) .. "/2 = " .. N(F1) .. " " .. u.F .. ", a " .. N(y1) .. " " .. u.L)
    else R:form("F1 = γ·(h − L1/2)·L1·b"); R:sus("F1 = " .. N(g) .. "·" .. N(c.h - c.L1 / 2) .. "·" .. N(c.L1) .. "·" .. N(c.b) .. " = " .. N(F1) .. " " .. u.F .. ", a " .. N(y1) .. " " .. u.L) end
    R:paso("Brazo horizontal"); if c.ab == 1 then R:form("F2 = γ·h·L2·b   a L2/2 de O"); R:sus("F2 = " .. N(g) .. "·" .. N(c.h) .. "·" .. N(c.L2) .. "·" .. N(c.b) .. " = " .. N(F2) .. " " .. u.F) else R:sus("La misma presión actúa arriba y abajo: F2 = 0") end
    R:paso("Momentos respecto a O"); R:form("P·L1 = F1·y1 − F2·L2/2 − W·xg"); R:sus("P·" .. N(c.L1) .. " = " .. N(M1) .. " − " .. N(M2) .. " − " .. N(MW)); R:sus("P = " .. N(P) .. " " .. u.F)
    if c.W == 0 and c.ab == 1 and c.h <= c.L1 then R:teo("Sin peso, el equilibrio se da con h = √3·L2 = " .. N(math.sqrt(3) * c.L2) .. " " .. u.L .. ".") end
    local Rx, Rz = P - F1, F2 + c.W; local RO = math.sqrt(Rx ^ 2 + Rz ^ 2)
    R:paso("Reacción en la bisagra"); R:sus("Rx = " .. N(Rx) .. "   Rz = " .. N(Rz) .. " " .. u.F .. "   (sin el apoyo del piso)")
    R:seccion("Resultados"); local cero = math.abs(P) < 1e-6 * (F1 + 1e-9)
    R:dato("P", P, u.F, cero and "a punto de abrirse" or P > 0 and "hacia la izquierda, para cerrarla" or "no hace falta: se cierra sola"); R:dato("F1", F1, u.F, "a " .. N(y1) .. " " .. u.L .. " sobre O"); R:dato("F2", F2, u.F, "a " .. N(c.L2 / 2) .. " " .. u.L .. " de O"); R:dato("R", RO, u.F, "reacción en la bisagra"); R:dato("M abre", M1, u.par); R:dato("M cierra", M2 + MW, u.par)
    if not cero then R:revisar(P < 0, P < 0 and "Se mantiene cerrada sola" or "Se abre si no se aplica P") end
    R.v.P, R.v.RO, R.v.F1, R.v.F2, R.v.y1, R.v.l = P, RO, F1, F2, y1, l; R.titular = "P = " .. N(cero and 0 or P, 4) .. " " .. u.F .. "   F1 = " .. N(F1, 4) .. " " .. u.F
  end,
  fig = function(F, c, v, u)
    local w = math.max(c.L2 * 1.6, c.L1 * 0.7)
    F:capas(v.l, 0, -w, 0, 1, 0); F:lin({ -w, math.max(c.h, c.L1), -w, 0, -c.L2, 0 }, "fina"); F:lin({ -c.L2, 0, 0, 0, 0, c.L1 }, "muro"); if c.h > c.L1 then F:lin({ 0, c.L1, 0, c.h * 1.05 }, "fina") end
    F:fl(0, v.y1, 0, "F1 " .. F.S(v.F1), "rojo"); if v.F2 > 0 then F:fl(-c.L2 / 2, 0, -90, "F2 " .. F.S(v.F2), "rojo") end; if math.abs(v.P) > 1e-6 * v.F1 then F:fl(0, c.L1, v.P > 0 and 180 or 0, "P " .. F.S(math.abs(v.P)), "naranja", true) end
    if c.W > 0 then F:fl(-c.xg, c.L1 * 0.4, -90, "W " .. F.S(c.W), "verde") end
    F:pt(0, 0, "O", true); F:niv(-w * 0.75, c.h); F:cota(-w, 0, -w, c.h, "h " .. F.S(c.h) .. " " .. u.L, 9); F:cota(0, 0, 0, c.L1, "L1 " .. F.S(c.L1) .. " " .. u.L, -40); F:txt(-w * 0.75, c.h * 0.25, "S " .. F.S(c.S)); F:txt(-c.L2, 0, "L2 " .. F.S(c.L2) .. " " .. u.L, "gris", "c", 0, 12); F.uni = u.L; F.mr = 80; F.mb = 42
  end }
return L
