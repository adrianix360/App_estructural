-- mod/manome.lua - Presion en un punto y manometria.
local U = require("core.unid")
local H = require("core.hidro")
local N = U.N
local L = {}
local pi, sin, cos, rad = math.pi, math.sin, math.cos, math.rad
local function op(n, k) return function(c) return c[k or "op"] == n end end
local function nop(n, k) return function(c) return c[k or "op"] ~= n end end

L[1] = { id = "MA1", nom = "Presión en un tanque con capas", sub = "gas, líquidos y presión absoluta", ayuda = "Escriba las capas de arriba hacia abajo.",
  campos = { { id = "pg", etq = "Presión del gas pg", dim = "p", def = 0, neg = true }, { id = "z", etq = "Profundidad del punto z", dim = "L", min = 0 }, { id = "at", sim = "patm", etq = "Presión atmosférica patm", dim = "p", def = 101325, pos = true } },
  tablas = { { id = "e", tit = "Capas", fila = "Capa", que = "capa", pie = "De arriba hacia abajo: espesor y densidad relativa", cols = { { id = "h", etq = "Espesor", dim = "L", pos = true }, { id = "S", etq = "S", pos = true } } } },
  sal = { { id = "p", etq = "Presión manométrica p", dim = "p", neg = true } },
  ejemplos = { { nom = "Tanque con gas, aceite y agua", c = { pg = 30, z = 4 }, t = { e = { { 1.5, 0.82 }, { 3, 1 } } } }, { nom = "Presión del gas buscada", c = { z = 2.5 }, inc = { "pg", "p", 45 }, t = { e = { { 1, 0.85 }, { 2, 1 } } } } },
  calc = function(c, R, u, t)
    local tot = 0; for _, e in ipairs(t.e) do tot = tot + e.h end
    if c.z > tot + 1e-9 then return R:error("El punto está más abajo que el fondo (" .. N(tot) .. " " .. u.L .. ")") end
    R:paso("Presión en el punto"); R:teo("Cada capa suma γ·h, con el espesor que queda sobre el punto."); R:form("p = pg + Σ γi·hi")
    local p, d = c.pg, 0
    local filas, pts = {}, { p, 0 }
    local pf = c.pg
    for _, e in ipairs(t.e) do
      local h = math.max(0, math.min(e.h, c.z - d)); local g = e.S * u.gw
      if h > 0 then R:sus("capa " .. e.i .. ": " .. N(g) .. "·" .. N(h) .. " = " .. N(g * h) .. " " .. u.p); p = p + g * h end
      d = d + e.h; pf = pf + g * e.h; pts[#pts + 1] = pf; pts[#pts + 1] = d
      filas[#filas + 1] = { "capa " .. e.i, N(g), N(d), N(pf) }
    end
    R:sus("p = " .. N(c.pg) .. " + " .. N(p - c.pg) .. " = " .. N(p) .. " " .. u.p)
    R:seccion("Presión en el punto"); R:dato("p", p, u.p, "manométrica"); R:dato("pabs", p + c.at, u.p, "absoluta, p + patm"); R:dato("p/γw", p / u.gw, u.L, "metros de agua equivalentes")
    if u.id == "ing" then R:dato("p", p / 144, "psi") end
    R:seccion("Al pie de cada capa"); R:tabla({ "", "γ", "prof.", "p" }, filas)
    R.v.p, R.v.tot = p, tot; R.titular = "p = " .. N(p, 4) .. " " .. u.p .. "   absoluta " .. N(p + c.at, 4) .. " " .. u.p
    if U.mudo then return end
    local a, b = 0, 0; for i = 1, #pts, 2 do a = math.min(a, pts[i]); b = math.max(b, pts[i]) end
    R.graf[1] = { nom = "Presión con la profundidad", x = { min = a, max = b * 1.08, tit = "p (" .. u.p .. ")" }, y = { min = 0, max = tot, inv = true, tit = "z (" .. u.L .. ")" }, series = { { pts = pts, col = "azul", nom = "p" } }, guias = { { p, c.z } }, lee = { "p", u.p, "z", u.L } }
  end,
  fig = function(F, c, v, u, t)
    local z, tot, w = 0, v.tot, v.tot * 1.3
    F:rec(0, 0, w, tot * 0.2, "gas"); F:txt(w / 2, tot * 0.1, "gas " .. F.S(c.pg) .. " " .. u.p)
    for _, e in ipairs(t.e) do F:rec(0, -z - e.h, w, -z, F.liq(e.S)); F:lin({ 0, -z, w, -z }, "azul"); F:txt(w * 0.3, -z - e.h / 2, "S " .. F.S(e.S)); F:cota(0, -z - e.h, 0, -z, F.S(e.h) .. " " .. u.L, 10); z = z + e.h end
    F:lin({ 0, tot * 0.2, 0, -tot, w, -tot, w, tot * 0.2, 0, tot * 0.2 }, "muro"); F:pt(w * 0.65, -c.z, "p " .. F.S(v.p)); F:cota(w, -c.z, w, 0, "z " .. F.S(c.z) .. " " .. u.L, -10); F.uni = u.L
  end }

L[2] = { id = "MA2", nom = "Cadena manométrica", sub = "piezómetro, tubo en U, diferencial, gases",
  ayuda = "Recorra el manómetro de A hacia B. En cada tramo escriba cuánto baja (positivo) o sube (negativo) y la densidad relativa del fluido. Los tramos horizontales no cuentan.",
  campos = { { id = "op", etq = "Hallar en la cadena", tipo = "opcion", ops = { "Presión en B", "Presión en A", "Diferencia pA − pB", "Desnivel de un tramo", "Densidad S de un tramo" } },
    { id = "pi", etq = "Pistón con peso en A", tipo = "opcion", ops = { "No", "Sí" }, si = function(c) return c.op == 1 or c.op >= 4 end }, { id = "W", etq = "Peso o fuerza W", dim = "F", min = 0, si = function(c) return c.pi == 2 and (c.op == 1 or c.op >= 4) end }, { id = "D", etq = "Diámetro del pistón D", dim = "L", ud = "cm", pos = true, si = function(c) return c.pi == 2 and (c.op == 1 or c.op >= 4) end },
    { id = "pA", etq = "Presión en A", dim = "p", def = 0, neg = true, si = function(c) return (c.op == 1 or c.op >= 4) and c.pi ~= 2 end }, { id = "pB", etq = "Presión en B", dim = "p", def = 0, neg = true, si = function(c) return c.op == 2 or c.op >= 4 end },
    { id = "k", etq = "Tramo buscado (número)", min = 1, max = 20, si = function(c) return c.op >= 4 end } },
  tablas = { { id = "t", tit = "Tramos", fila = "T", que = "tramo", pie = "Δz: baja +, sube −. Deje vacío lo que busca", cols = { { id = "h", etq = "Δz", dim = "L", neg = true, opc = true }, { id = "S", etq = "S", opc = true } } } },
  ejemplos = { { nom = "Tubo en U abierto con mercurio", c = { op = 2, pB = 0 }, t = { t = { { 0.6, 1 }, { -0.35, 13.6 } } } }, { nom = "Diferencial entre dos tuberías", c = { op = 3 }, t = { t = { { 0.8, 1 }, { 0.25, 13.6 }, { -0.45, 0.85 } } } }, { nom = "Desnivel de mercurio", c = { op = 4, pA = 40, pB = 0, k = 2 }, t = { t = { { 0.5, 1 }, { nil, 13.6 } } } }, { nom = "Pistón con peso", c = { op = 1, pi = 2, W = 0.8, D = 20 }, t = { t = { { 0.9, 0.85 }, { -0.4, 13.6 } } } } },
  calc = function(c, R, u, t)
    local T, gw = t.t, u.gw
    local pA = c.pA or 0
    for _, e in ipairs(T) do
      local b = c.op >= 4 and e.i == c.k
      if not e.h and not (b and c.op == 4) then return R:falta("T " .. e.i .. ": Δz") end
      if not e.S and not (b and c.op == 5) then return R:falta("T " .. e.i .. ": S") end
    end
    if c.pi == 2 and c.W then local A = pi * c.D ^ 2 / 4; pA = c.W / A; R:paso("Presión bajo el pistón"); R:form("pA = W/A"); R:sus("A = π·" .. N(c.D) .. "²/4 = " .. N(A) .. " " .. u.A); R:sus("pA = " .. N(c.W) .. "/" .. N(A) .. " = " .. N(pA) .. " " .. u.p) end
    local s, txt = 0, {}
    for _, e in ipairs(T) do if not (c.op >= 4 and e.i == c.k) then s = s + e.h * e.S * gw end end
    local x
    if c.op >= 4 then
      local e; for _, q in ipairs(T) do if q.i == c.k then e = q end end
      if not e then return R:error("El tramo buscado no está en la tabla") end
      local falta = c.pB - pA - s
      if c.op == 4 then x = falta / (e.S * gw); e.h = x else
        if e.h == 0 then return R:error("El tramo buscado no puede tener Δz = 0") end
        x = falta / (e.h * gw); e.S = x
        if x < 0 then return R:error("La densidad sale negativa: revise el sentido (+ baja, − sube)") end
      end
      s = s + falta
    end
    if c.op == 2 then pA = c.pB - s end
    local pB = pA + s
    for i, e in ipairs(T) do txt[i] = (e.h < 0 and "− " or i > 1 and "+ " or "") .. N(math.abs(e.h)) .. "·" .. N(e.S * gw) end
    R:paso("Ecuación de la cadena"); R:teo("Desde A: al bajar la presión aumenta γ·Δz y al subir disminuye."); R:form("pA + Σ γi·Δzi = pB"); R:sus("Σ γi·Δzi = " .. table.concat(txt, " ") .. " = " .. N(s) .. " " .. u.p)
    R:seccion("Resultados")
    if c.op == 1 then R:sus("pB = " .. N(pA) .. " + " .. N(s) .. " = " .. N(pB) .. " " .. u.p); R:dato("pB", pB, u.p, "presión en B"); R.titular = "pB = " .. N(pB, 4) .. " " .. u.p
    elseif c.op == 2 then R:sus("pA = " .. N(pB) .. " − (" .. N(s) .. ") = " .. N(pA) .. " " .. u.p); R:dato("pA", pA, u.p, "presión en A"); R.titular = "pA = " .. N(pA, 4) .. " " .. u.p
    elseif c.op == 3 then R:sus("pA − pB = " .. N(-s) .. " " .. u.p); R:dato("pA − pB", -s, u.p, "diferencia"); R.titular = "pA − pB = " .. N(-s, 4) .. " " .. u.p; pA = 0
    elseif c.op == 4 then R:sus("Δz" .. c.k .. " = " .. N(x) .. " " .. u.L); R:dato("Δz" .. c.k, x, u.L, x < 0 and "el tramo sube" or "el tramo baja"); R.titular = "Δz" .. c.k .. " = " .. N(x, 4) .. " " .. u.L
    else R:sus("S" .. c.k .. " = " .. N(x)); R:dato("S" .. c.k, x, "", "densidad relativa"); R.titular = "S" .. c.k .. " = " .. N(x, 4) end
    if u.id == "ing" and c.op <= 3 then R:dato("", (c.op == 1 and pB or c.op == 2 and pA or -s) / 144, "psi") end
    if c.op ~= 3 then R:dato("pA − pB", pA - pB, u.p) end
    local p, z, filas = pA, 0, { { "A", "0", N(pA) } }
    local lo, hi, S = math.min(0, pA), math.max(0, pA), { { pts = { 0, 0, 0, pA }, col = "azul" } }
    for i, e in ipairs(T) do
      p = p + e.h * e.S * gw; z = z - e.h; lo, hi = math.min(lo, p), math.max(hi, p)
      filas[#filas + 1] = { i == #T and "B" or tostring(i), N(z), N(p) }; S[#S + 1] = { pts = { i, 0, i, p }, col = i == #T and "rojo" or "azul" }
    end
    R:seccion("Presión en cada nudo" .. (c.op == 3 and " (respecto a A)" or "")); R:tabla({ "nudo", "cota", "p" }, filas); R:mtabla({ "nudo", "cota", "p" }, filas)
    for _, f in ipairs(filas) do if tonumber(f[3]) and c.op ~= 3 and u.a(tonumber(f[3]), "p", "kPa") < -101.3 then R:revisar(false, "Nudo " .. f[1] .. ": presión menor que el vacío absoluto") end end
    R.v.pA, R.v.pB, R.v.T = pA, pB, T
    if U.mudo then return end
    local tx = { { 0, lo + (hi - lo) * 0.06, "A" } }; tx[2] = { #T, lo + (hi - lo) * 0.06, "B" }
    R.graf[1] = { nom = "Presión en cada nudo", x = { min = -0.5, max = #T + 0.5, tit = "nudo (0 = A)" }, y = { min = lo, max = hi + (hi - lo) * 0.1 + 1e-9, tit = "p (" .. u.p .. ")" }, series = S, textos = tx }
  end,
  fig = function(F, c, v, u)
    -- cada tramo es una columna; los horizontales unen columnas vecinas
    local x, z, zs = 0, 0, {}
    local hm = 0
    for _, e in ipairs(v.T) do hm = math.max(hm, math.abs(e.h)) end
    local w = hm * 1.1; local a = hm * 0.05
    F:rec(-w * 0.9, -hm * 0.25, -w * 0.3, hm * 0.25, F.liq(v.T[1].S), true); F:lin({ -w * 0.3, 0, 0, 0 }, "fina"); F:txt(-w * 0.6, 0, "A")
    for i, e in ipairs(v.T) do
      local q = F.liq(e.S)
      if e.h ~= 0 then F:rec(x - a, z - e.h, x + a, z, q, true) end
      F:cota(x + a, z, x + a, z - e.h, F.S(math.abs(e.h)) .. " " .. u.L, e.h > 0 and 9 or -9)
      F:txt(x, z - e.h / 2, "S " .. F.S(e.S), "gris", "d", -6)
      z = z - e.h
      if i < #v.T then F:rec(x - a, z - a, x + w + a, z + a, F.liq((e.h > 0 and v.T[i + 1] or e).S)); F:lin({ x - a, z - a, x + w + a, z - a }, "fina"); x = x + w end
    end
    F:pt(x, z, "B"); if c.pi == 2 and c.W then F:fl(-w * 0.6, hm * 0.25, -90, "W " .. F.S(c.W) .. " " .. u.F, "rojo", true, 26) end
    F.uni = u.L
  end }

L[3] = { id = "MA3", nom = "Tubo en U con volumen añadido", sub = "desnivel y desplazamiento de cada rama",
  campos = { { id = "V", etq = "Volumen añadido V", dim = "V", ud = "cm³", pos = true }, { id = "S", etq = "S del líquido añadido", dim = "S", pos = true }, { id = "Sm", etq = "S del líquido del tubo", dim = "S", def = 1, pos = true }, { id = "D1", etq = "Diámetro de la rama D1", dim = "L", ud = "mm", pos = true }, { id = "D2", etq = "Diámetro otra rama D2", dim = "L", ud = "mm", pos = true, opc = true, noinc = true } },
  sal = { { id = "H", etq = "Desnivel H entre superficies", dim = "L", ud = "cm", neg = true }, { id = "x2", etq = "Ascenso en la otra rama", dim = "L", ud = "cm" } },
  ejemplos = { { nom = "Aceite sobre agua", c = { V = 5, S = 0.82, Sm = 1, D1 = 8 } }, { nom = "Agua sobre mercurio, ramas distintas", c = { V = 60, S = 1, Sm = 13.6, D1 = 20, D2 = 8 } }, { nom = "Volumen para un ascenso", c = { S = 0.82, Sm = 1, D1 = 8 }, inc = { "V", "x2", 3 } } },
  calc = function(c, R, u)
    if c.S >= c.Sm then return R:error("El líquido añadido debe ser menos denso que el del tubo") end
    local A1 = pi * c.D1 ^ 2 / 4; local A2 = c.D2 and pi * c.D2 ^ 2 / 4 or A1
    local h = c.V / A1; local d = c.S * h / c.Sm
    local x2 = d * A1 / (A1 + A2); local x1 = d - x2
    R:paso("Columna añadida"); R:form("ha = V/A1"); R:sus("A1 = π·" .. N(c.D1) .. "²/4 = " .. N(A1) .. " " .. u.A); R:sus("ha = " .. N(c.V) .. "/" .. N(A1) .. " = " .. N(h) .. " " .. u.L)
    R:paso("Equilibrio de presiones"); R:teo("En la superficie de contacto la presión es igual en las dos ramas."); R:form("Δ = S·ha/Sm"); R:sus("Δ = " .. N(c.S) .. "·" .. N(h) .. "/" .. N(c.Sm) .. " = " .. N(d) .. " " .. u.L)
    R:paso("Desplazamiento de cada rama"); R:teo("El volumen que baja en una rama sube en la otra."); R:form("x1·A1 = x2·A2   x1 + x2 = Δ"); R:sus("x2 = Δ·A1/(A1 + A2) = " .. N(x2) .. " " .. u.L); R:sus("x1 = Δ − x2 = " .. N(x1) .. " " .. u.L)
    local Hh = h - d
    R:paso("Desnivel entre superficies"); R:form("H = ha − Δ"); R:sus("H = " .. N(h) .. " − " .. N(d) .. " = " .. N(Hh) .. " " .. u.L)
    R:seccion("Resultados"); R:dato("ha", h, u.L, "columna añadida"); R:dato("Δ", d, u.L, "desnivel del líquido del tubo"); R:dato("H", Hh, u.L, "entre superficies libres"); R:dato("x1", x1, u.L, "baja la rama 1"); R:dato("x2", x2, u.L, "sube la rama 2")
    R.v.H, R.v.x2, R.v.x1, R.v.h, R.v.d = Hh, x2, x1, h, d; R.titular = "H = " .. N(Hh, 4) .. " " .. u.L .. "   sube " .. N(x2, 4) .. " " .. u.L
  end,
  fig = function(F, c, v, u)
    local h = v.h; local a = h * 0.07; local w = h * 0.6; local zb = -v.x1 - h * 0.35
    local r2 = c.D2 and math.max(0.4, math.min(2, c.D2 / c.D1)) or 1; local b = a * r2
    F:rec(-a, zb, w + b, zb + 1.6 * a, F.liq(c.Sm)); F:rec(-a, zb, a, -v.x1, F.liq(c.Sm)); F:rec(-a, -v.x1, a, h - v.x1, F.liq(c.S)); F:rec(w - b, zb, w + b, v.x2, F.liq(c.Sm))
    local t = h * 1.12
    F:lin({ -a, t, -a, zb, w + b, zb, w + b, t }, "fina"); F:lin({ a, t, a, zb + 1.6 * a, w - b, zb + 1.6 * a, w - b, t }, "fina"); F:lin({ -a * 3, 0, w + b * 3, 0 }, "raya")
    F:niv(0, h - v.x1); F:niv(w, v.x2); F:cota(-a, -v.x1, -a, h - v.x1, "ha " .. F.S(h) .. " " .. u.L, 12); F:cota(w + b, 0, w + b, v.x2, "x2 " .. F.S(v.x2) .. " " .. u.L, -12); F:cota(w + b, v.x2, w + b, h - v.x1, "H " .. F.S(v.H) .. " " .. u.L, -12)
    F:txt(w / 2, zb, "S " .. F.S(c.S) .. " sobre S " .. F.S(c.Sm), "gris", "c", 0, 12); F.uni = u.L
  end }

L[4] = { id = "MA4", nom = "Manómetro inclinado", sub = "con depósito, y pistón si lo hay",
  campos = { { id = "Lx", sim = "L", etq = "Lectura en el tubo L", dim = "L", ud = "cm", pos = true }, { id = "th", sim = "θ", etq = "Inclinación θ", dim = "ang", min = 0.5, max = 90 }, { id = "S", etq = "S del líquido", dim = "S", pos = true }, { id = "d", etq = "Diámetro del tubo d", dim = "L", ud = "mm", pos = true }, { id = "D", etq = "Diámetro del depósito D", dim = "L", ud = "cm", pos = true } },
  sal = { { id = "p", sim = "Δp", etq = "Diferencia de presión Δp", dim = "p", ud = "Pa" }, { id = "W", etq = "Fuerza equivalente W", dim = "F", ud = "N" } },
  ejemplos = { { nom = "Manómetro de aire a 12°", c = { Lx = 18, th = 12, S = 0.83, d = 5, D = 9 } }, { nom = "Lectura para una presión", c = { th = 12, S = 0.83, d = 5, D = 9 }, inc = { "Lx", "p", 400 } } },
  calc = function(c, R, u)
    local g, r = c.S * u.gw, (c.d / c.D) ^ 2
    local dz, dh = c.Lx * sin(rad(c.th)), c.Lx * r
    local p = g * (dz + dh)
    R:paso("Descenso del depósito"); R:form("Δh = L·(d/D)²"); R:sus("Δh = " .. N(c.Lx) .. "·(" .. N(c.d) .. "/" .. N(c.D) .. ")² = " .. N(dh) .. " " .. u.L)
    R:paso("Diferencia de presión"); R:form("Δp = γ·(L·sen θ + Δh)"); R:sus("γ = " .. N(c.S) .. "·" .. N(u.gw) .. " = " .. N(g) .. " " .. u.gam); R:sus("Δp = " .. N(g) .. "·(" .. N(dz) .. " + " .. N(dh) .. ") = " .. N(p) .. " " .. u.p)
    local A = pi * c.D ^ 2 / 4
    R:seccion("Resultados"); R:dato("Δp", p, u.p, "diferencia de presión"); R:dato("", u.a(p, "p", "Pa"), "Pa"); R:dato("L/Δz", 1 / (sin(rad(c.th)) + r), "", "amplificación de la lectura"); R:dato("error", dh / (dz + dh) * 100, "%", "si no se corrige el depósito"); R:dato("W", p * A, u.F, "peso sobre un pistón de diámetro D")
    R:paso("Fuerza sobre un pistón"); R:form("W = Δp·π·D²/4"); R:sus("W = " .. N(p) .. "·" .. N(A) .. " = " .. N(p * A) .. " " .. u.F)
    R.v.p, R.v.W, R.v.dh, R.v.dz = p, p * A, dh, dz; R.titular = "Δp = " .. N(u.a(p, "p", "Pa"), 4) .. " Pa"
  end,
  fig = function(F, c, v, u)
    local D = 1; local a = rad(c.th); local ca, sa = cos(a), sin(a); local l = 2.4; local e = 0.07; local z0 = 0.9
    F:rec(0, 0, D, z0 - 0.05, F.liq(c.S)); F:lin({ 0, 1.6, 0, 0, D, 0, D, 0.05 }, "muro"); F:lin({ D, 0.25, D, 1.6 }, "muro")
    -- el tubo sale del fondo; el cero esta a la altura inicial del deposito
    local s0 = math.min((z0 - 0.15) / sa, 2.4); local s1 = s0 + l * 0.6
    local function P(s, n) return D + s * ca - n * sa, 0.15 + s * sa + n * ca end
    local x1, y1 = P(0, -e); local x2, y2 = P(s1, -e); local x3, y3 = P(s1, e); local x4, y4 = P(0, e)
    F:pol({ x1, y1, x2, y2, x3, y3, x4, y4 }, F.liq(c.S)); local x5, y5 = P(s1 + 0.5, -e); local x6, y6 = P(s1 + 0.5, e); F:lin({ x1, y1, x5, y5 }); F:lin({ x4, y4, x6, y6 })
    local xa, ya = P(s0, e); local xb, yb = P(s1, e); F:cota(xa, ya, xb, yb, "L " .. F.S(c.Lx) .. " " .. u.L, 12); F:lin({ 0, z0, xa, z0 }, "raya")
    F:fl(D / 2, z0, -90, "p", "rojo", true); F:cota(0, 0, D, 0, "D " .. F.S(c.D) .. " " .. u.L, 9); F:txt(D + 1.6, 0.15, "θ " .. F.S(c.th) .. "°  S " .. F.S(c.S), "gris")
  end }

L[5] = { id = "MA5", nom = "Prensa hidráulica", sub = "émbolos de distinto diámetro y desnivel",
  campos = { { id = "F1", etq = "Fuerza en el émbolo chico F1", dim = "F", pos = true }, { id = "D1", etq = "Diámetro chico D1", dim = "L", ud = "cm", pos = true }, { id = "D2", etq = "Diámetro grande D2", dim = "L", ud = "cm", pos = true }, { id = "h", etq = "Altura del grande sobre el chico", dim = "L", def = 0, neg = true }, { id = "S", etq = "S del líquido", dim = "S", def = 0.85, pos = true }, { id = "r", etq = "Ventaja de la palanca", def = 1, pos = true } },
  sal = { { id = "F2", etq = "Fuerza que levanta F2", dim = "F" } },
  ejemplos = { { nom = "Gato de taller", c = { F1 = 0.25, D1 = 3, D2 = 25, h = 0.5, S = 0.85, r = 1 } }, { nom = "Fuerza para levantar 20 kN", c = { D1 = 3, D2 = 25, S = 0.85, r = 8 }, inc = { "F1", "F2", 20 } } },
  calc = function(c, R, u)
    local A1, A2, g = pi * c.D1 ^ 2 / 4, pi * c.D2 ^ 2 / 4, c.S * u.gw
    local p1 = c.F1 * c.r / A1; local p2 = p1 - g * c.h; local F2 = p2 * A2
    R:paso("Presión bajo el émbolo chico"); R:form("p1 = F1·r/A1"); R:sus("p1 = " .. N(c.F1) .. "·" .. N(c.r) .. "/" .. N(A1) .. " = " .. N(p1) .. " " .. u.p)
    R:paso("Émbolo grande"); R:form("p2 = p1 − γ·h   F2 = p2·A2"); R:sus("p2 = " .. N(p1) .. " − " .. N(g) .. "·" .. N(c.h) .. " = " .. N(p2) .. " " .. u.p); R:sus("F2 = " .. N(p2) .. "·" .. N(A2) .. " = " .. N(F2) .. " " .. u.F)
    R:seccion("Resultados"); R:dato("F2", F2, u.F, "fuerza en el émbolo grande"); R:dato("p1", p1, u.p); R:dato("p2", p2, u.p); R:dato("A2/A1", A2 / A1, "", "relación de áreas"); R.v.F2 = F2; R.titular = "F2 = " .. N(F2, 4) .. " " .. u.F
  end,
  fig = function(F, c, v, u)
    local h = c.h > 0 and 0.6 or c.h < 0 and -0.5 or 0
    F:rec(0, 0, 0.6, 1.6, "aceite"); F:rec(0, 0, 4, 0.4, "aceite"); F:rec(2.2, 0, 4, 1.6 + h, "aceite"); F:lin({ 0, 2.5, 0, 0, 4, 0, 4, 2.5 }, "muro"); F:lin({ 0.6, 2.5, 0.6, 0.4, 2.2, 0.4, 2.2, 2.5 }, "muro")
    F:rec(0, 1.6, 0.6, 1.8, "solido", true); F:rec(2.2, 1.6 + h, 4, 1.8 + h, "solido", true); F:fl(0.3, 1.8, -90, "F1 " .. F.S(c.F1 * c.r) .. " " .. u.F, "rojo", true, 36); F:fl(3.1, 1.8 + h, 90, "F2 " .. F.S(v.F2) .. " " .. u.F, "rojo")
    F:txt(0.3, 0, "D1 " .. F.S(c.D1) .. " " .. u.L, "gris", "c", 0, 11); F:txt(3.1, 0, "D2 " .. F.S(c.D2) .. " " .. u.L, "gris", "c", 0, 11); F:txt(1.4, 0.2, "S " .. F.S(c.S)); if h ~= 0 then F:lin({ 0.6, 1.6, 2.2, 1.6 }, "raya"); F:cota(2.2, 1.6, 2.2, 1.6 + h, "h " .. F.S(c.h) .. " " .. u.L, 9) end
  end }
return L
