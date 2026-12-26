-- mod/bernou.lua - Continuidad, energia, medidores, orificios y vaciado.
local U = require("core.unid")
local H = require("core.hidro")
local N = U.N
local L = {}
local pi, sin, cos, rad, sqrt = math.pi, math.sin, math.cos, math.rad, math.sqrt
local function op(n, k) return function(c) return c[k or "op"] == n end end
local function area(D) return pi * D * D / 4 end

L[1] = { id = "BE1", nom = "Continuidad en un nudo", sub = "caudales, velocidades y un ramal desconocido", ayuda = "En cada ramal escriba dos de los tres datos (D, V, Q), o solo D si es el ramal que se busca. Puede haber un solo ramal sin caudal ni velocidad.",
  tablas = { { id = "e", tit = "Entradas", fila = "E", que = "entrada", pie = "Entradas: D y V, o D y Q. Solo D si se busca", cols = { { id = "D", etq = "D", dim = "L", ud = "mm", pos = true }, { id = "V", etq = "V", dim = "vel", opc = true }, { id = "Q", etq = "Q", dim = "Q", ud = "L/s", opc = true } } }, { id = "s", tit = "Salidas", fila = "S", que = "salida", pie = "Salidas: D y V, o D y Q. Solo D si se busca", cols = { { id = "D", etq = "D", dim = "L", ud = "mm", pos = true }, { id = "V", etq = "V", dim = "vel", opc = true }, { id = "Q", etq = "Q", dim = "Q", ud = "L/s", opc = true } } } },
  ejemplos = { { nom = "Una entrada y dos salidas", c = {}, t = { e = { { 150, 2 } }, s = { { 100, nil, 20 }, { 75 } } } }, { nom = "Reducción", c = {}, t = { e = { { 200, 1.5 } }, s = { { 100 } } } } },
  calc = function(c, R, u, t)
    local falta, bal = nil, 0
    R:paso("Caudal de cada ramal"); R:form("Q = V·π·D²/4")
    for k, T in ipairs({ t.e, t.s }) do for _, f in ipairs(T) do
      local n = (k == 1 and "E" or "S") .. f.i; f.n = n; f.A = area(f.D)
      if f.V and f.Q then if math.abs(f.V * f.A - f.Q) > 0.01 * math.max(f.Q, 1e-12) then return R:error(n .. ": D, V y Q no concuerdan; deje vacío uno") end
      elseif f.V then f.Q = f.V * f.A; R:sus(n .. ": Q = " .. N(f.V) .. "·π·" .. N(f.D) .. "²/4 = " .. N(f.Q) .. " " .. u.Q)
      elseif f.Q then f.V = f.Q / f.A; R:sus(n .. ": V = " .. N(f.Q) .. "/" .. N(f.A) .. " = " .. N(f.V) .. " " .. u.vel)
      elseif falta then return R:falta(n .. ": V o Q (solo puede faltar un ramal)")
      else falta = f; f.k = k end
      if f.Q then bal = bal + (k == 1 and f.Q or -f.Q) end
    end end
    R:paso("Continuidad"); R:form("Σ Qentra = Σ Qsale")
    if falta then
      local q = falta.k == 1 and -bal or bal
      falta.Q = q; falta.V = q / falta.A; R:sus("Q" .. falta.n .. " = " .. N(q) .. " " .. u.Q); R:sus("V" .. falta.n .. " = " .. N(q) .. "/" .. N(falta.A) .. " = " .. N(falta.V) .. " " .. u.vel)
      if q < 0 then R:revisar(false, falta.n .. " va en sentido contrario al supuesto") end
      R.titular = "Q" .. falta.n .. " = " .. N(u.a(q, "Q", "L/s"), 4) .. " L/s   V" .. falta.n .. " = " .. N(falta.V, 4) .. " " .. u.vel
    else R:sus("diferencia = " .. N(bal) .. " " .. u.Q); local q = 0; for _, f in ipairs(t.e) do q = q + f.Q end; R:revisar(math.abs(bal) < 0.005 * q, "Los caudales " .. (math.abs(bal) < 0.005 * q and "cierran" or "no cierran: diferencia " .. N(bal, 4) .. " " .. u.Q)); R.titular = "diferencia = " .. N(bal, 4) .. " " .. u.Q end
    local filas = {}
    for _, T in ipairs({ t.e, t.s }) do for _, f in ipairs(T) do filas[#filas + 1] = { f.n, N(f.D), N(f.V), N(f.Q), N(u.a(f.Q, "Q", "L/s")) } end end
    R:seccion("Ramales"); R:tabla({ "", "D (" .. u.L .. ")", "V (" .. u.vel .. ")", "Q (" .. u.Q .. ")", "L/s" }, filas); R.v.t = t
  end,
  fig = function(F, c, v, u)
    for k, T in ipairs({ v.t.e, v.t.s }) do
      local n = #T; local s = k == 1 and -1 or 1
      for i, f in ipairs(T) do
        local a = n == 1 and 0 or (i - 1) / (n - 1) * 80 - 40; local x, y = s * 3 * cos(rad(a)), -3 * sin(rad(a)); local nx, ny = -y / 3 * 0.25, x / 3 * 0.25
        F:pol({ nx, ny, x + nx, y + ny, x - nx, y - ny, -nx, -ny }, "agua"); F:lin({ nx, ny, x + nx, y + ny }); F:lin({ -nx, -ny, x - nx, y - ny })
        F:fl(x * 0.45, y * 0.45, k == 1 and math.deg(math.atan2(-y, -x)) or math.deg(math.atan2(y, x)), nil, "azul", false, 28); F:txt(x, y, f.n .. " " .. F.S(u.a(f.Q, "Q", "L/s")) .. " L/s", "rojo", k == 1 and "d" or "i", 7 * s, -6); F:txt(x, y, F.S(f.V) .. " " .. u.vel, "gris", k == 1 and "d" or "i", 7 * s, 7)
      end
    end
    F:pt(0, 0)
  end }

L[2] = { id = "BE2", nom = "Ecuación de la energía", sub = "dos secciones, bomba o turbina, pérdidas", ayuda = "Calcula la presión en 2. Para hallar otro dato (Q, z, D, altura de la bomba...) elíjalo en «Hallar» y escriba la presión en 2; en un chorro libre o en la superficie de un depósito abierto es 0.",
  campos = { { id = "t1", etq = "Sección 1", tipo = "opcion", ops = { "Tubería", "Superficie de un depósito" } }, { id = "p1", etq = "Presión p1", dim = "p", def = 0, neg = true }, { id = "z1", etq = "Cota z1", dim = "L", def = 0, neg = true }, { id = "D1", etq = "Diámetro D1", dim = "L", ud = "mm", pos = true, si = op(1, "t1") },
    { id = "t2", etq = "Sección 2", tipo = "opcion", ops = { "Tubería o chorro", "Superficie de un depósito" } }, { id = "z2", etq = "Cota z2", dim = "L", def = 0, neg = true }, { id = "D2", etq = "Diámetro D2", dim = "L", ud = "mm", pos = true, si = op(1, "t2") }, { id = "Q", etq = "Caudal Q", dim = "Q", ud = "L/s", pos = true }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true },
    { id = "hL", etq = "Pérdida hL", dim = "L", def = 0, min = 0 }, { id = "K", etq = "Pérdida extra K·V²/2g", def = 0, min = 0 }, { id = "mq", etq = "Máquina", tipo = "opcion", ops = { "Ninguna", "Bomba", "Turbina" } }, { id = "Hm", etq = "Altura de la máquina Hm", dim = "L", min = 0, si = function(c) return c.mq > 1 end }, { id = "et", sim = "η", etq = "Eficiencia η (%)", def = 100, min = 1, max = 100, si = function(c) return c.mq > 1 end, noinc = true } },
  sal = { { id = "p2", etq = "Presión p2", dim = "p", neg = true }, { id = "P", etq = "Potencia en el eje", dim = "pot", ud = "kW", si = function(c) return c.mq > 1 end } },
  ejemplos = { { nom = "Tobera al aire: presión en 1", c = { t1 = 1, z1 = 0, D1 = 75, t2 = 1, z2 = 8, D2 = 40, Q = 12, hL = 1.5 }, inc = { "p1", "p2", 0 } }, { nom = "Presión en 2 de una reducción", c = { t1 = 1, p1 = 200, z1 = 5, D1 = 200, t2 = 1, z2 = 3, D2 = 125, Q = 60, hL = 0.8 } }, { nom = "Bomba entre dos depósitos", c = { t1 = 2, z1 = 2, t2 = 2, z2 = 25, Q = 40, hL = 4, mq = 2, et = 72 }, inc = { "Hm", "p2", 0 } }, { nom = "Turbina de un embalse", c = { t1 = 2, z1 = 60, t2 = 1, z2 = 5, D2 = 600, Q = 1200, hL = 3, mq = 3, et = 85 }, inc = { "Hm", "p2", 0 } }, { nom = "Caudal que sale de un depósito", c = { t1 = 2, z1 = 10, t2 = 1, z2 = 2, D2 = 100, K = 3 }, inc = { "Q", "p2", 0 } } },
  calc = function(c, R, u)
    local g, dg = c.S * u.gw, 2 * u.g
    local V1, V2 = c.t1 == 1 and c.Q / area(c.D1) or 0, c.t2 == 1 and c.Q / area(c.D2) or 0
    R:paso("Velocidades"); R:form("V = Q/A")
    if c.t1 == 1 then R:sus("V1 = " .. N(c.Q) .. "/" .. N(area(c.D1)) .. " = " .. N(V1) .. " " .. u.vel) else R:sus("V1 ≈ 0 en la superficie del depósito") end
    if c.t2 == 1 then R:sus("V2 = " .. N(c.Q) .. "/" .. N(area(c.D2)) .. " = " .. N(V2) .. " " .. u.vel) else R:sus("V2 ≈ 0 en la superficie del depósito") end
    local vk = c.t2 == 1 and V2 or V1
    local hk = c.K * vk * vk / dg; local h = c.hL + hk
    local Hm = c.mq > 1 and c.Hm or 0; local sg = c.mq == 3 and -1 or 1
    local E1 = c.p1 / g + c.z1 + V1 * V1 / dg
    local E2 = E1 + sg * Hm - h
    local p2 = (E2 - c.z2 - V2 * V2 / dg) * g
    R:paso("Energía en 1"); R:form("E1 = p1/γ + z1 + V1²/(2·g)"); R:sus("E1 = " .. N(c.p1 / g) .. " + " .. N(c.z1) .. " + " .. N(V1 * V1 / dg) .. " = " .. N(E1) .. " " .. u.L)
    R:paso("Energía en 2"); if c.K > 0 then R:sus("K·V²/(2·g) = " .. N(c.K) .. "·" .. N(vk * vk / dg) .. " = " .. N(hk) .. " " .. u.L) end
    R:form("E2 = E1" .. (c.mq == 2 and " + HB" or c.mq == 3 and " − HT" or "") .. " − hL"); R:sus("E2 = " .. N(E1) .. (c.mq > 1 and (c.mq == 2 and " + " or " − ") .. N(Hm) or "") .. " − " .. N(h) .. " = " .. N(E2) .. " " .. u.L)
    R:paso("Presión en 2"); R:form("p2 = γ·(E2 − z2 − V2²/(2·g))"); R:sus("p2 = " .. N(g) .. "·(" .. N(E2) .. " − " .. N(c.z2) .. " − " .. N(V2 * V2 / dg) .. ") = " .. N(p2) .. " " .. u.p)
    local cero = math.abs(p2) < 1e-6 * g * (math.abs(E1) + math.abs(c.z2) + 1)
    if cero then p2 = 0 end
    R:seccion("Resultados"); R:dato("p2", p2, u.p, "presión en 2"); R:dato("V1", V1, u.vel); R:dato("V2", V2, u.vel); R:dato("E1", E1, u.L, "energía en 1"); R:dato("E2", E2, u.L, "energía en 2"); R:dato("hL", h, u.L, "pérdida total"); R:dato("Qm", g / u.g * c.Q * (u.id == "kn" and 1000 or u.id == "n" and 1 or u.id == "tec" and U.g0 or 14.594), "kg/s", "caudal en masa")
    if c.mq > 1 then
      local Ph = g * c.Q * Hm; local P = c.mq == 2 and Ph / (c.et / 100) or Ph * c.et / 100
      R:paso("Potencia"); R:form(c.mq == 2 and "P = γ·Q·HB/η" or "P = γ·Q·HT·η"); R:sus("P = " .. N(g) .. "·" .. N(c.Q) .. "·" .. N(Hm) .. (c.mq == 2 and "/" or "·") .. N(c.et / 100) .. " = " .. N(P) .. " " .. u.pot)
      R:dato("Hm", Hm, u.L, c.mq == 2 and "altura de la bomba" or "altura de la turbina"); R:dato("P", u.a(P, "pot", "kW"), "kW", c.mq == 2 and "potencia que pide la bomba" or "potencia que entrega"); R:dato("", u.a(P, "pot", "HP"), "HP"); R.v.P = P
    end
    if p2 / g < -10.33 * (u.id == "ing" and 3.2808 or 1) then R:revisar(false, "p2 menor que el vacío absoluto: no es posible") end
    if c.p1 / g < -10.33 * (u.id == "ing" and 3.2808 or 1) then R:revisar(false, "p1 menor que el vacío absoluto: no es posible") end
    R.v.p2, R.v.V1, R.v.V2, R.v.E1, R.v.E2, R.v.h, R.v.g, R.v.Hm = p2, V1, V2, E1, E2, h, g, sg * Hm
    R.titular = "p2 = " .. N(p2, 4) .. " " .. u.p .. "   V2 = " .. N(V2, 4) .. " " .. u.vel .. (R.v.P and "   P = " .. N(u.a(R.v.P, "pot", "kW"), 4) .. " kW" or "")
  end,
  fig = function(F, c, v, u)
    local dg = 2 * u.g
    local ea, eb = v.E1, v.E2; local la, lb = c.p1 / v.g + c.z1, v.p2 / v.g + c.z2
    local lo, hi = math.min(c.z1, c.z2, la, lb), math.max(c.z1, c.z2, ea, eb, la, lb, ea + math.max(0, v.Hm))
    local r = math.max(hi - lo, 1e-3); local w = r * 1.6; local e = r * 0.025
    local xm = w / 2
    F:lin({ -w * 0.1, lo - r * 0.05, w * 1.1, lo - r * 0.05 }, "raya")
    local function dep(x, z) F:rec(x - w * 0.14, z - r * 0.2, x + w * 0.14, z, "agua"); F:lin({ x - w * 0.14, z + r * 0.06, x - w * 0.14, z - r * 0.2, x + w * 0.14, z - r * 0.2, x + w * 0.14, z + r * 0.06 }); F:niv(x, z) end
    local za, zb = c.t1 == 2 and c.z1 - r * 0.15 or c.z1, c.t2 == 2 and c.z2 - r * 0.15 or c.z2
    F:pol({ 0, za - e, w, zb - e, w, zb + e, 0, za + e }, "agua"); F:lin({ 0, za - e, w, zb - e }); F:lin({ 0, za + e, w, zb + e })
    if c.t1 == 2 then dep(0, c.z1) else F:pt(0, c.z1, nil) end; if c.t2 == 2 then dep(w, c.z2) else F:pt(w, c.z2, nil) end
    -- la perdida se reparte a lo largo; la maquina, en el medio
    local em = ea - v.h / 2
    F:lin({ 0, ea, xm, em, xm, em + v.Hm, w, eb }, "azulr"); F:lin({ 0, la, xm, la - v.h / 2 - (v.V2 ^ 2 - v.V1 ^ 2) / dg / 2, xm, lb + v.h / 2 + (v.V2 ^ 2 - v.V1 ^ 2) / dg / 2, w, lb }, "raya")
    F:txt(0, ea, "LE " .. F.S(ea), "azul", "d", -4); F:txt(w, eb, "LE " .. F.S(eb), "azul", "i", 4); F:txt(0, la, "LP " .. F.S(la), "gris", "d", -4); F:txt(w, lb, "LP " .. F.S(lb), "gris", "i", 4); F:txt(0, c.z1, "1  z " .. F.S(c.z1), "negro", "d", -6, 4); F:txt(w, c.z2, "2  z " .. F.S(c.z2), "negro", "i", 6, 4)
    if c.mq > 1 then local zm = (za + zb) / 2; F:pol(H.pts_arco(xm, zm, r * 0.07, 0, 2 * pi, 16), "blanco", true); F:txt(xm, zm, c.mq == 2 and "B" or "T") end
    F:txt(xm, (za + zb) / 2, "Q " .. F.S(u.a(c.Q, "Q", "L/s")) .. " L/s", "azul", "c", 0, 18); F.ml = 66; F.mr = 66
  end }

L[3] = { id = "BE3", nom = "Venturímetro", sub = "caudal desde el manómetro o la diferencia de presión",
  campos = { { id = "op", etq = "Lectura", tipo = "opcion", ops = { "Manómetro diferencial", "Diferencia de presión Δp" } }, { id = "D", sim = "D1", etq = "Diámetro de la tubería D1", dim = "L", ud = "mm", pos = true }, { id = "d", sim = "d2", etq = "Diámetro de la garganta d2", dim = "L", ud = "mm", pos = true }, { id = "h", etq = "Lectura h", dim = "L", ud = "cm", pos = true, si = op(1) }, { id = "Sm", etq = "S del líquido manométrico", dim = "S", def = 13.6, pos = true, si = op(1) }, { id = "dp", sim = "Δp", etq = "Diferencia de presión Δp", dim = "p", pos = true, si = op(2) }, { id = "dz", sim = "Δz", etq = "Garganta más alta que 1, Δz", dim = "L", def = 0, neg = true, noinc = true, si = op(2) }, { id = "C", etq = "Coeficiente C", def = 0.98, min = 0.3, max = 1 }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true } },
  sal = { { id = "Q", etq = "Caudal Q", dim = "Q", ud = "L/s" } },
  ejemplos = { { nom = "Venturi con mercurio", c = { op = 1, D = 200, d = 100, h = 18, Sm = 13.6, C = 0.98 } }, { nom = "Con manómetros, en vertical", c = { op = 2, D = 150, d = 75, dp = 35, dz = 0.6, C = 0.97, S = 0.9 } }, { nom = "Lectura para 60 L/s", c = { op = 1, D = 200, d = 100, C = 0.98 }, inc = { "h", "Q", 60 } } },
  calc = function(c, R, u)
    if c.d >= c.D then return R:error("La garganta debe ser menor que la tubería") end
    local g = c.S * u.gw; local dh
    R:paso("Diferencia de altura piezométrica"); 
    if c.op == 1 then if c.Sm == c.S then return R:error("Los dos líquidos tienen la misma densidad") end; dh = c.h * math.abs(c.Sm / c.S - 1); R:form("Δh = h·(Sm/S − 1)"); R:sus("Δh = " .. N(c.h) .. "·(" .. N(c.Sm) .. "/" .. N(c.S) .. " − 1) = " .. N(dh) .. " " .. u.L)
    else dh = c.dp / g - c.dz; R:form("Δh = Δp/γ − Δz"); R:sus("Δh = " .. N(c.dp) .. "/" .. N(g) .. " − " .. N(c.dz) .. " = " .. N(dh) .. " " .. u.L); if dh <= 0 then return R:error("Con esos datos no hay flujo de 1 hacia la garganta") end end
    local A2, b = area(c.d), c.d / c.D
    local Vt = sqrt(2 * u.g * dh / (1 - b ^ 4)); local Q = c.C * A2 * Vt
    R:paso("Caudal"); R:teo("Bernoulli y continuidad entre la tubería y la garganta, corregidos con C."); R:form("Q = C·A2·√(2·g·Δh/(1 − (d2/D1)⁴))"); R:sus("Q = " .. N(c.C) .. "·" .. N(A2) .. "·√(2·" .. N(u.g) .. "·" .. N(dh) .. "/(1 − " .. N(b) .. "⁴)) = " .. N(Q) .. " " .. u.Q)
    local V1, V2 = Q / area(c.D), Q / A2
    R:seccion("Resultados"); R:dato("Q", Q, u.Q, "caudal real"); R:dato("", u.a(Q, "Q", "L/s"), "L/s"); R:dato("Qi", Q / c.C, u.Q, "caudal ideal"); R:dato("V1", V1, u.vel, "en la tubería"); R:dato("V2", V2, u.vel, "en la garganta"); R:dato("Δh", dh, u.L, "piezométrica"); R:dato("p1 − p2", (dh + (c.dz or 0)) * g, u.p); R:dato("β", b, "", "d2/D1")
    R.v.Q, R.v.V1, R.v.V2 = Q, V1, V2; R.titular = "Q = " .. N(u.a(Q, "Q", "L/s"), 4) .. " L/s   V2 = " .. N(V2, 4) .. " " .. u.vel
  end,
  fig = function(F, c, v, u)
    local b = math.max(0.2, c.d / c.D)
    local up = { 0, 1, 3, 1, 4.2, b, 5.2, b, 8, 1, 10, 1 }; local p = {}; for i = 1, 12 do p[i] = up[i] end; for i = 11, 1, -2 do p[#p + 1] = up[i]; p[#p + 1] = -up[i + 1] end
    F:pol(p, F.liq(c.S)); F:lin(up, "muro"); local dn = {}; for i = 1, 12, 2 do dn[i] = up[i]; dn[i + 1] = -up[i + 1] end; F:lin(dn, "muro")
    if c.op == 1 then
      F:rec(2, -4.6, 2.25, -1, F.liq(c.S), true); F:rec(4.6, -4.6, 4.85, -b, F.liq(c.S), true); F:rec(2, -4.85, 4.85, -4.6, F.liq(c.Sm), true); F:rec(2, -4.6, 2.25, -4.1, F.liq(c.Sm), true); F:rec(4.6, -4.6, 4.85, -2.6, F.liq(c.Sm), true); F:cota(4.85, -4.1, 4.85, -2.6, "h " .. F.S(c.h) .. " " .. u.L, -12); F:lin({ 2.25, -4.1, 4.85, -4.1 }, "raya"); F:txt(2, -3, "Sm " .. F.S(c.Sm), "negro", "d", -5)
    else F:txt(4.6, -b, "Δp " .. F.S(c.dp) .. " " .. u.p, "negro", "c", 0, 24) end
    F:fl(0.6, 0, 0, "V1 " .. F.S(v.V1) .. " " .. u.vel, "azul", false, 24); F:txt(1.5, 1, "D1 " .. F.S(c.D) .. " " .. u.L, "gris", "c", 0, -10); F:txt(4.7, 1, "d2 " .. F.S(c.d) .. " " .. u.L, "gris", "c", 0, -10); F:txt(8.6, 0, "V2 " .. F.S(v.V2) .. " " .. u.vel, "azul"); F.ml = 16; F.mr = 16
  end }

L[4] = { id = "BE4", nom = "Tubo de Pitot", sub = "velocidad desde la lectura, y caudal",
  campos = { { id = "op", etq = "Lectura", tipo = "opcion", ops = { "Manómetro diferencial", "Altura de líquido o carga", "Diferencia de presión Δp" } }, { id = "h", etq = "Lectura h", dim = "L", ud = "cm", pos = true, si = function(c) return c.op < 3 end }, { id = "Sm", etq = "S del líquido manométrico", dim = "S", def = 13.6, pos = true, si = op(1) }, { id = "dp", sim = "Δp", etq = "Diferencia de presión Δp", dim = "p", pos = true, si = op(3) }, { id = "S", etq = "S del fluido", dim = "S", def = 1, pos = true }, { id = "C", etq = "Coeficiente C", def = 1, min = 0.5, max = 1.1 }, { id = "D", etq = "Diámetro del ducto D", dim = "L", ud = "mm", opc = true, pos = true, noinc = true }, { id = "k", etq = "V media/V medida", def = 1, min = 0.3, max = 1, noinc = true, si = function(c) return c.D end } },
  sal = { { id = "V", etq = "Velocidad V", dim = "vel" } },
  ejemplos = { { nom = "Pitot en una tubería de agua", c = { op = 1, h = 6, Sm = 13.6, C = 0.98, D = 200, k = 0.82 } }, { nom = "Avión o ducto de aire", c = { op = 1, h = 4, Sm = 0.82, S = 0.001225 } }, { nom = "Lectura para 3 m/s", c = { op = 2 }, inc = { "h", "V", 3 } } },
  calc = function(c, R, u)
    local g = c.S * u.gw; local dh
    R:paso("Altura de velocidad")
    if c.op == 1 then dh = c.h * math.abs(c.Sm / c.S - 1); R:form("Δh = h·(Sm/S − 1)"); R:sus("Δh = " .. N(c.h) .. "·(" .. N(c.Sm) .. "/" .. N(c.S) .. " − 1) = " .. N(dh) .. " " .. u.L) elseif c.op == 2 then dh = c.h; R:sus("Δh = h = " .. N(dh) .. " " .. u.L) else dh = c.dp / g; R:form("Δh = Δp/γ"); R:sus("Δh = " .. N(c.dp) .. "/" .. N(g) .. " = " .. N(dh) .. " " .. u.L) end
    local V = c.C * sqrt(2 * u.g * dh)
    R:paso("Velocidad"); R:teo("En la punta del tubo el fluido se detiene y su energía cinética pasa a presión."); R:form("V = C·√(2·g·Δh)"); R:sus("V = " .. N(c.C) .. "·√(2·" .. N(u.g) .. "·" .. N(dh) .. ") = " .. N(V) .. " " .. u.vel)
    R:seccion("Resultados"); R:dato("V", V, u.vel, "velocidad en el punto"); R:dato("Δh", dh, u.L, "altura de velocidad"); R:dato("Δp", dh * g, u.p, "presión dinámica")
    if c.D then local Q = V * c.k * area(c.D); R:paso("Caudal"); R:form("Q = k·V·π·D²/4"); R:sus("Q = " .. N(c.k) .. "·" .. N(V) .. "·" .. N(area(c.D)) .. " = " .. N(Q) .. " " .. u.Q); R:dato("Q", Q, u.Q, "caudal"); R:dato("", u.a(Q, "Q", "L/s"), "L/s"); R.titular = "V = " .. N(V, 4) .. " " .. u.vel .. "   Q = " .. N(u.a(Q, "Q", "L/s"), 4) .. " L/s"
    else R.titular = "V = " .. N(V, 4) .. " " .. u.vel end
    R.v.V, R.v.dh = V, dh
  end,
  fig = function(F, c, v, u)
    F:rec(0, 0, 8, 2, F.liq(c.S)); F:lin({ 0, 0, 8, 0 }, "muro"); F:lin({ 0, 2, 8, 2 }, "muro"); F:lin({ 4, 1, 5, 1, 5, 4.4 }, "muro"); F:lin({ 3, 2, 3, 4.4 }, "muro"); F:fl(0.6, 1, 0, "V " .. F.S(v.V) .. " " .. u.vel, "azul"); F:pt(4, 1)
    F:lin({ 2.8, 3, 5.6, 3 }, "raya"); F:cota(5.2, 3, 5.2, 4, c.op < 3 and "h " .. F.S(c.h) .. " " .. u.L or "Δp " .. F.S(c.dp) .. " " .. u.p, -14); F:txt(3, 4.4, "estática", "gris", "c", 0, -8); F:txt(5, 4.4, "total", "gris", "c", 0, -8); F:txt(6.6, 0.4, "S " .. F.S(c.S))
  end }

L[5] = { id = "BE5", nom = "Orificios y boquillas", sub = "caudal, velocidad y trayectoria del chorro",
  campos = { { id = "h", etq = "Carga sobre el orificio h", dim = "L", pos = true }, { id = "d", etq = "Diámetro d", dim = "L", ud = "mm", pos = true }, { id = "Cv", etq = "Coef. de velocidad Cv", def = 0.98, min = 0.3, max = 1 }, { id = "Cc", etq = "Coef. de contracción Cc", def = 0.62, min = 0.3, max = 1 }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true }, { id = "pg", etq = "Presión del gas pg", dim = "p", def = 0, neg = true, noinc = true }, { id = "al", sim = "θ", etq = "Ángulo del chorro θ", dim = "ang", def = 0, min = -89, max = 89, noinc = true }, { id = "y", etq = "Altura sobre el piso y", dim = "L", opc = true, min = 0, noinc = true } },
  sal = { { id = "Q", etq = "Caudal Q", dim = "Q", ud = "L/s" }, { id = "V", etq = "Velocidad V", dim = "vel" }, { id = "x", etq = "Alcance x", dim = "L" } },
  ejemplos = { { nom = "Orificio en la pared de un tanque", c = { h = 2.4, d = 40, Cv = 0.98, Cc = 0.62, y = 1.2 } }, { nom = "Boquilla a 40° con aire a presión", c = { h = 1.5, d = 25, Cv = 0.95, Cc = 1, pg = 60, al = 40, y = 1 } }, { nom = "Cv a partir del alcance", c = { h = 2.4, d = 40, Cc = 0.62, y = 1.2 }, inc = { "Cv", "x", 3.3 } } },
  calc = function(c, R, u)
    local g = c.S * u.gw; local ht = c.h + c.pg / g
    if ht <= 0 then return R:error("Con esa presión de gas el líquido no sale") end
    if c.pg ~= 0 then R:paso("Carga total"); R:form("H = h + pg/γ"); R:sus("H = " .. N(c.h) .. " + " .. N(c.pg) .. "/" .. N(g) .. " = " .. N(ht) .. " " .. u.L) end
    local V = c.Cv * sqrt(2 * u.g * ht); local Q = c.Cc * area(c.d) * V
    R:paso("Velocidad del chorro"); R:form("V = Cv·√(2·g·H)"); R:sus("V = " .. N(c.Cv) .. "·√(2·" .. N(u.g) .. "·" .. N(ht) .. ") = " .. N(V) .. " " .. u.vel)
    R:paso("Caudal"); R:form("Q = Cc·A·V   Cd = Cc·Cv"); R:sus("Q = " .. N(c.Cc) .. "·" .. N(area(c.d)) .. "·" .. N(V) .. " = " .. N(Q) .. " " .. u.Q)
    local vx, vz = V * cos(rad(c.al)), V * sin(rad(c.al))
    R:seccion("Resultados"); R:dato("Q", Q, u.Q, "caudal"); R:dato("", u.a(Q, "Q", "L/s"), "L/s"); R:dato("V", V, u.vel, "velocidad del chorro"); R:dato("Cd", c.Cv * c.Cc, "", "coeficiente de descarga"); R:dato("hL", ht * (1 - c.Cv ^ 2), u.L, "pérdida de carga")
    R.v.Q, R.v.V, R.v.vx, R.v.vz = Q, V, vx, vz
    if c.y then
      local t = (vz + sqrt(vz * vz + 2 * u.g * c.y)) / u.g; local x = vx * t
      R:paso("Trayectoria"); if c.al == 0 then R:form("t = √(2·y/g)   x = V·t") else R:form("t = (Vz + √(Vz² + 2·g·y))/g   x = Vx·t") end; R:sus("t = " .. N(t) .. " s   x = " .. N(x) .. " " .. u.L); R:dato("x", x, u.L, "alcance hasta el piso"); R:dato("t", t, "s", "tiempo de vuelo"); if vz > 0 then R:dato("zmáx", vz * vz / (2 * u.g), u.L, "altura sobre la salida") end
      R:dato("V piso", sqrt(vx * vx + vz * vz + 2 * u.g * c.y), u.vel); R.v.x, R.v.t = x, t
    end
    R.titular = "Q = " .. N(u.a(Q, "Q", "L/s"), 4) .. " L/s   V = " .. N(V, 4) .. " " .. u.vel .. (R.v.x and "   x = " .. N(R.v.x, 4) .. " " .. u.L or "")
  end,
  fig = function(F, c, v, u)
    local y = c.y or c.h * 0.4; local w = c.h * 0.8; local q = F.liq(c.S)
    F:rec(-w, -c.h * 0.25, 0, c.h, q); F:lin({ -w, c.h * 1.12, -w, -c.h * 0.25, 0, -c.h * 0.25, 0, -c.h * 0.03 }, "muro"); F:lin({ 0, c.h * 0.03, 0, c.h * 1.12 }, "muro"); F:lin({ -w, c.h, 0, c.h }, "azul"); F:niv(-w / 2, c.h)
    local T = v.t or 0.4 * (v.vx > 0 and c.h / v.vx or 0); local p = {}
    for i = 0, 20 do local t = T * i / 20; p[#p + 1] = v.vx * t; p[#p + 1] = v.vz * t - u.g * t * t / 2 end
    F:lin(p, "azul"); if c.y then F:lin({ -w, -y, v.x * 1.1, -y }, "fina"); F:cota(0, -y, v.x, -y, "x " .. F.S(v.x) .. " " .. u.L, 9); F:cota(v.x * 1.02, -y, v.x * 1.02, 0, "y " .. F.S(c.y) .. " " .. u.L, -10) end
    F:cota(-w, 0, -w, c.h, "h " .. F.S(c.h) .. " " .. u.L, 9); F:fl(0, 0, c.al, "V " .. F.S(v.V) .. " " .. u.vel, "azul", false, 30); F:txt(-w / 2, c.h * 0.4, "S " .. F.S(c.S)); F.uni = u.L
    if c.pg ~= 0 then F:txt(-w / 2, c.h, "gas " .. F.S(c.pg), "gris", "c", 0, -14) end
  end }

L[6] = { id = "BE6", nom = "Vaciado de tanques", sub = "tiempo entre dos niveles, varias formas", ayuda = "h1 y h2 se miden desde el orificio. En dos depósitos comunicados h1 y h2 son las diferencias de nivel.",
  campos = { { id = "f", etq = "Tanque", tipo = "opcion", ops = { "Cilindro vertical", "Prisma rectangular", "Cono o tronco de cono", "Esfera", "Cilindro acostado", "Dos depósitos comunicados" } }, { id = "D", etq = "Diámetro D", dim = "L", pos = true, si = function(c) return c.f == 1 or c.f == 4 or c.f == 5 end }, { id = "a1", sim = "A1", etq = "Área del depósito 1", dim = "A", pos = true, si = op(6, "f") }, { id = "a2", sim = "A2", etq = "Área del depósito 2", dim = "A", pos = true, si = op(6, "f") }, { id = "b", etq = "Ancho b", dim = "L", pos = true, si = op(2, "f") }, { id = "l", etq = "Largo l", dim = "L", pos = true, si = function(c) return c.f == 2 or c.f == 5 end },
    { id = "Db", etq = "Diámetro en el fondo", dim = "L", min = 0, si = op(3, "f") }, { id = "Ds", etq = "Diámetro arriba", dim = "L", min = 0, si = op(3, "f") }, { id = "Ht", etq = "Altura del tanque", dim = "L", pos = true, si = op(3, "f") }, { id = "h1", etq = "Nivel inicial h1", dim = "L", pos = true }, { id = "h2", etq = "Nivel final h2", dim = "L", min = 0 }, { id = "d", etq = "Diámetro del orificio d", dim = "L", ud = "mm", pos = true }, { id = "Cd", etq = "Coeficiente Cd", def = 0.61, min = 0.1, max = 1 }, { id = "Qe", etq = "Caudal que entra", dim = "Q", ud = "L/s", def = 0, min = 0, noinc = true, si = function(c) return c.f < 6 end } },
  sal = { { id = "t", etq = "Tiempo t", dim = "t", ud = "min" } },
  ejemplos = { { nom = "Tanque cilíndrico", c = { f = 1, D = 1.5, h1 = 2, h2 = 0.5, d = 40, Cd = 0.61 } }, { nom = "Tolva cónica", c = { f = 3, Db = 0.2, Ds = 1.8, Ht = 2, h1 = 1.8, h2 = 0, d = 50, Cd = 0.62 } }, { nom = "Esfera llena", c = { f = 4, D = 2, h1 = 2, h2 = 0, d = 50, Cd = 0.6 } }, { nom = "Dos depósitos", c = { f = 6, a1 = 6, a2 = 3, h1 = 2, h2 = 0, d = 150, Cd = 0.6 } }, { nom = "Orificio para vaciar en 5 min", c = { f = 1, D = 1.5, h1 = 2, h2 = 0 }, inc = { "d", "t", 5 } } },
  calc = function(c, R, u)
    if c.h2 >= c.h1 then return R:error("El nivel final debe ser menor que el inicial") end
    local top = (c.f == 4 or c.f == 5) and c.D or c.f == 3 and c.Ht or nil
    if top and c.h1 > top + 1e-9 then return R:error("El nivel inicial pasa la altura del tanque") end
    if c.f == 3 and c.Db == 0 and c.Ds == 0 then return R:error("Los dos diámetros son cero") end
    local a = area(c.d); local k = c.Cd * a * sqrt(2 * u.g)
    local A = ({ function() return area(c.D) end, function() return c.b * c.l end, function(h) return area(c.Db + (c.Ds - c.Db) * h / c.Ht) end, function(h) return pi * h * (c.D - h) end, function(h) return 2 * c.l * sqrt(math.max(0, h * (c.D - h))) end, function() return c.a1 * c.a2 / (c.a1 + c.a2) end })[c.f]
    local Qe = c.Qe or 0
    if Qe > 0 then local he = (Qe / k) ^ 2; if he >= c.h2 then return R:error("Con ese caudal de entrada el nivel no baja de " .. N(he, 4) .. " " .. u.L) end end
    -- dt = A·dh/(k·√h − Qe), con h = s²
    local function tiempo(h)
      local s0, s1, T = sqrt(h), sqrt(c.h1), 0
      local n = Qe > 0 and 8 or c.f == 5 and 6 or 2
      for i = 1, n do T = T + H.gauss(function(s) return A(s * s) * 2 * s / (k * s - Qe) end, s0 + (s1 - s0) * (i - 1) / n, s0 + (s1 - s0) * i / n) end
      return T
    end
    local t = tiempo(c.h2)
    R:paso("Ecuación del vaciado"); R:teo("Lo que sale por el orificio en dt es lo que baja el nivel: A(h)·dh = −Cd·a·√(2·g·h)·dt."); R:form("t = ∫ A(h)·dh/(Cd·a·√(2·g·h)" .. (Qe > 0 and " − Qe" or "") .. ")"); R:sus("a = π·" .. N(c.d) .. "²/4 = " .. N(a) .. " " .. u.A); R:sus("Cd·a·√(2·g) = " .. N(k))
    R:paso("Tiempo")
    if c.f == 6 then R:form("t = 2·Ae·(√h1 − √h2)/(Cd·a·√(2·g))   Ae = A1·A2/(A1 + A2)"); R:sus("Ae = " .. N(A()) .. " " .. u.A)
    elseif c.f <= 2 and Qe == 0 then R:form("t = 2·A·(√h1 − √h2)/(Cd·a·√(2·g))"); R:sus("A = " .. N(A()) .. " " .. u.A)
    elseif c.f == 4 then R:form("A(h) = π·h·(D − h)") elseif c.f == 5 then R:form("A(h) = 2·l·√(h·(D − h))") elseif c.f == 3 then R:form("A(h) = π/4·(Db + (Ds − Db)·h/Ht)²") end
    if (c.f <= 2 and Qe == 0) or c.f == 6 then R:sus("t = 2·" .. N(A()) .. "·(√" .. N(c.h1) .. " − √" .. N(c.h2) .. ")/" .. N(k) .. " = " .. N(t) .. " s") else R:sus("integrando de h2 = " .. N(c.h2) .. " a h1 = " .. N(c.h1) .. ": t = " .. N(t) .. " s") end
    R:seccion("Resultados"); R:dato("t", t, "s", "tiempo"); R:dato("", t / 60, "min"); R:dato("Q1", k * sqrt(c.h1), u.Q, "caudal al inicio"); R:dato("Q2", k * sqrt(c.h2), u.Q, "caudal al final")
    local V = H.gauss(A, c.h2, c.h1); if c.f < 5 then R:dato("V", V, u.V, "volumen entre los dos niveles") end
    R.v.t = t; R.titular = "t = " .. N(t, 4) .. " s = " .. N(t / 60, 4) .. " min"
    if U.mudo then return end
    local P = {}; for i = 0, 24 do local h = c.h1 + (c.h2 - c.h1) * i / 24; P[#P + 1] = i == 0 and 0 or tiempo(h); P[#P + 1] = h end
    R.graf[1] = { nom = "Nivel en el tiempo", x = { min = 0, max = t, tit = "t (s)" }, y = { min = 0, max = c.h1 * 1.05, tit = "h (" .. u.L .. ")" }, series = { { pts = P, col = "azul", nom = "nivel" } }, lee = { "t", "s", "h", u.L } }
  end,
  fig = function(F, c, v, u)
    local h = c.h1
    if c.f == 6 then
      local w = h * 0.7; local z2 = 0.4 * h
      F:rec(0, 0, w, z2 + h, "agua"); F:rec(w * 1.5, 0, w * 2.5, z2, "agua"); F:rec(w, h * 0.08, w * 1.5, h * 0.18, "agua"); F:lin({ 0, z2 + h * 1.1, 0, 0, w, 0, w, h * 0.08, w * 1.5, h * 0.08, w * 1.5, 0, w * 2.5, 0, w * 2.5, z2 + h * 1.1 }, "muro"); F:lin({ w, z2 + h * 1.1, w, h * 0.18, w * 1.5, h * 0.18, w * 1.5, z2 + h * 1.1 }, "muro")
      F:niv(w / 2, z2 + h); F:niv(w * 2, z2); F:cota(w * 2.5, z2, w * 2.5, z2 + h, "h1 " .. F.S(h) .. " " .. u.L, -9); F:txt(w / 2, z2 * 0.6, "A1 " .. F.S(c.a1)); F:txt(w * 2, z2 * 0.5, "A2 " .. F.S(c.a2)); F:txt(w * 1.25, 0, "d " .. F.S(c.d) .. " " .. u.L, "gris", "c", 0, 12); return
    end
    local function w(z) return c.f == 1 and c.D or c.f == 2 and c.b or c.f == 3 and c.Db + (c.Ds - c.Db) * z / c.Ht or 2 * sqrt(math.max(0, z * (c.D - z))) end
    local top = (c.f == 4 or c.f == 5) and c.D or c.f == 3 and c.Ht or h * 1.1
    local function lado(z1, n) local p = {}; for i = 0, n do local z = z1 * (1 - cos(pi * i / n)) / 2; p[#p + 1] = w(z) / 2; p[#p + 1] = z end; for i = n, 0, -1 do local z = z1 * (1 - cos(pi * i / n)) / 2; p[#p + 1] = -w(z) / 2; p[#p + 1] = z end; return p end
    local n = c.f >= 4 and 16 or 1
    F:pol(lado(h, n), "agua"); local p = lado(top, n); p[#p + 1] = p[1]; p[#p + 1] = p[2]; F:lin(p, "fina"); F:lin({ -w(h) / 2, h, w(h) / 2, h }, "azul"); F:niv(0, h); if c.h2 > 0 then F:lin({ -w(c.h2) / 2, c.h2, w(c.h2) / 2, c.h2 }, "raya") end
    local x = math.max(w(h), w(top), w(h / 2)) / 2; F:cota(x, 0, x, h, "h1 " .. F.S(h) .. " " .. u.L, -10); if c.h2 > 0 then F:cota(-x, 0, -x, c.h2, "h2 " .. F.S(c.h2) .. " " .. u.L, 10) end; F:fl(0, 0, -90, "d " .. F.S(c.d) .. " " .. u.L, "azul", false, 22); F.uni = u.L; F.mb = 34
  end }
return L
