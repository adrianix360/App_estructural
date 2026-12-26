-- mod/flota.lua - Empuje, flotacion y estabilidad.
local U = require("core.unid")
local H = require("core.hidro")
local N = U.N
local L = {}
local pi = math.pi
local function op(n, k) return function(c) return c[k or "op"] == n end end

-- volumen, momento de volumen y ancho de flotacion bajo la altura y (desde el fondo del cuerpo)
local function cuerpo(c)
  local q = { h = c.h }
  if c.f == 1 then q.A = function() return c.b * c.l end; q.I = function() return c.l * c.b ^ 3 / 12 end; q.I2 = function() return c.b * c.l ^ 3 / 12 end; q.w = function() return c.b end; q.G = c.h / 2
  elseif c.f == 2 then local A = pi * c.D ^ 2 / 4; q.A = function() return A end; q.I = function() return pi * c.D ^ 4 / 64 end; q.I2 = q.I; q.w = function() return c.D end; q.G = c.h / 2
  elseif c.f == 3 then q.h = c.D; q.w = function(y) return 2 * math.sqrt(math.max(0, y * (c.D - y))) end; q.A = function(y) return q.w(y) * c.l end; q.I = function(y) return c.l * q.w(y) ^ 3 / 12 end; q.I2 = function(y) return q.w(y) * c.l ^ 3 / 12 end; q.G = c.D / 2
  else local up = c.f == 5; q.w = function(y) return up and c.D * (1 - y / c.h) or c.D * y / c.h end; q.A = function(y) return pi * q.w(y) ^ 2 / 4 end; q.I = function(y) return pi * q.w(y) ^ 4 / 64 end; q.I2 = q.I; q.G = up and c.h / 4 or 3 * c.h / 4 end
  local function int(a, b)
    if b <= a then return 0, 0 end
    if c.f <= 2 then local A = q.A(); return A * (b - a), A * (b * b - a * a) / 2 end
    if c.f >= 4 then -- area = k·s², con s medido desde el vertice
      local k = pi * (c.D / c.h) ^ 2 / 4; local s1, s2 = c.f == 5 and c.h - b or a, c.f == 5 and c.h - a or b
      local v, m = k * (s2 ^ 3 - s1 ^ 3) / 3, k * (s2 ^ 4 - s1 ^ 4) / 4
      return v, c.f == 5 and c.h * v - m or m
    end
    if c.f == 3 then local r = c.D / 2; local t1, t2 = math.acos(1 - a / r), math.acos(math.max(-1, 1 - b / r)); return H.gauss(function(t) local y = r * (1 - math.cos(t)); local s = q.A(y) * r * math.sin(t); return s, s * y end, t1, t2) end
    return H.gauss(function(y) local s = q.A(y); return s, s * y end, a, b)
  end
  q.int = int
  return q
end

L[1] = { id = "FL1", nom = "Cuerpo flotante", sub = "calado y estabilidad (GM), una o dos capas", ayuda = "La estabilidad se revisa alrededor del eje más débil. GM positivo: el cuerpo vuelve a su posición. Si no escribe la altura del centro de gravedad se toma el del cuerpo homogéneo.",
  campos = { { id = "f", etq = "Forma", tipo = "opcion", ops = { "Prisma b × l", "Cilindro vertical", "Cilindro acostado", "Cono, vértice abajo", "Cono, vértice arriba" } }, { id = "b", etq = "Ancho b", dim = "L", pos = true, si = op(1, "f") }, { id = "D", etq = "Diámetro D", dim = "L", pos = true, si = function(c) return c.f > 1 end }, { id = "l", etq = "Largo l", dim = "L", pos = true, si = function(c) return c.f == 1 or c.f == 3 end }, { id = "h", etq = "Altura h", dim = "L", pos = true, si = function(c) return c.f ~= 3 end },
    { id = "pe", etq = "Peso", tipo = "opcion", ops = { "Con densidad S", "Con peso W" } }, { id = "Sc", etq = "S del cuerpo", dim = "S", pos = true, si = op(1, "pe") }, { id = "W", etq = "Peso W", dim = "F", pos = true, si = op(2, "pe") }, { id = "KG", etq = "Altura de G sobre la base", dim = "L", opc = true, pos = true, noinc = true }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true }, { id = "e1", etq = "Capa superior: espesor e1", dim = "L", opc = true, min = 0, noinc = true }, { id = "S1", etq = "Capa superior: S1", dim = "S", opc = true, pos = true, noinc = true, si = function(c) return c.e1 and c.e1 > 0 end } },
  sal = { { id = "d", etq = "Calado d", dim = "L" }, { id = "GM", etq = "Altura metacéntrica GM", dim = "L", neg = true } },
  ejemplos = { { nom = "Barcaza rectangular", c = { f = 1, b = 6, l = 14, h = 2.5, pe = 2, W = 950, KG = 1.4 } }, { nom = "Bloque entre aceite y agua", c = { f = 1, b = 0.6, l = 1, h = 0.4, pe = 1, Sc = 0.9, e1 = 0.15, S1 = 0.8 } }, { nom = "Cilindro vertical de madera", c = { f = 2, D = 0.5, h = 0.6, pe = 1, Sc = 0.7 } }, { nom = "Tronco acostado", c = { f = 3, D = 0.4, l = 3, pe = 1, Sc = 0.65 } }, { nom = "Cono con vértice abajo", c = { f = 4, D = 1, h = 0.8, pe = 1, Sc = 0.6 } }, { nom = "Peso para un calado dado", c = { f = 1, b = 6, l = 14, h = 2.5, pe = 2 }, inc = { "W", "d", 1.5 } } },
  calc = function(c, R, u)
    if c.e1 and c.e1 > 0 and not c.S1 then return R:falta("Capa superior: S1") end
    local q = cuerpo(c); local g2 = c.S * u.gw; local e1 = c.e1 or 0; local g1 = e1 > 0 and c.S1 * u.gw or 0
    if e1 > 0 and c.S1 >= c.S then return R:error("La capa superior debe ser menos densa que la de abajo") end
    local V = q.int(0, q.h)
    local W = c.pe == 1 and c.Sc * u.gw * V or c.W
    local G = c.KG or q.G
    -- empuje con el fondo a la profundidad d
    local function emp(d)
      local yi, ys = math.max(0, math.min(q.h, d - e1)), math.min(q.h, d)
      local v2, m2 = q.int(0, yi); local v1, m1 = 0, 0
      if e1 > 0 then v1, m1 = q.int(yi, ys) end
      return g2 * v2 + g1 * v1, v2, v1, m2, m1, yi, ys
    end
    local tope = q.h + e1
    R:paso("Peso del cuerpo")
    if c.pe == 1 then R:form("W = Sc·γagua·V"); R:sus("V = " .. N(V) .. " " .. u.V); R:sus("W = " .. N(c.Sc) .. "·" .. N(u.gw) .. "·" .. N(V) .. " = " .. N(W) .. " " .. u.F) else R:sus("W = " .. N(W) .. " " .. u.F) end
    if emp(tope) < W then
      return R:error("El cuerpo se hunde: pesa " .. N(W, 4) .. " " .. u.F .. " y el empuje máximo es " .. N((emp(tope)), 4) .. " " .. u.F)
    end
    local a, b = 0, tope
    for _ = 1, 60 do local m = (a + b) / 2; if emp(m) < W then a = m else b = m end; if b - a <= 1e-15 * tope then break end end
    local d = (a + b) / 2
    local _, v2, v1, m2, m1, yi, ys = emp(d)
    R:paso("Calado"); R:teo("El cuerpo flota cuando el empuje de los líquidos desplazados iguala a su peso.")
    if e1 > 0 then R:form("W = γ1·V1 + γ2·V2"); R:sus(N(g1) .. "·" .. N(v1) .. " + " .. N(g2) .. "·" .. N(v2) .. " = " .. N(W) .. " " .. u.F) else R:form("W = γ·Vsum"); R:sus("Vsum = " .. N(W) .. "/" .. N(g2) .. " = " .. N(W / g2) .. " " .. u.V) end
    R:sus("d = " .. N(d) .. " " .. u.L)
    local KB = (g2 * m2 + g1 * m1) / W
    -- inercia de cada superficie por el cambio de peso especifico que hay en ella
    local function mom(I) local s = 0; if ys < q.h - 1e-12 and d <= q.h then s = s + (e1 > 0 and yi < d and g1 or g2) * I(ys) end; if e1 > 0 and yi > 0 and yi < q.h then s = s + (g2 - g1) * I(yi) end; return s end
    local ia, ib = mom(q.I), mom(q.I2)
    local BM = math.min(ia, ib) / W; local GM = KB + BM - G
    R:paso("Estabilidad"); R:form("KB = Σ γi·Vi·yi/W"); R:sus("KB = " .. N(KB) .. " " .. u.L); R:form(e1 > 0 and "BM = Σ Δγ·I/W" or "BM = I/Vsum")
    if e1 > 0 then R:teo("Cada superficie cuenta con el cambio de peso específico: γ1 en la libre y γ2 − γ1 en la de contacto.") end
    R:sus("BM = " .. N(math.min(ia, ib)) .. "/" .. N(W) .. " = " .. N(BM) .. " " .. u.L); R:form("GM = KB + BM − KG"); R:sus("GM = " .. N(KB) .. " + " .. N(BM) .. " − " .. N(G) .. " = " .. N(GM) .. " " .. u.L)
    R:seccion("Resultados"); R:dato("d", d, u.L, "calado, desde la superficie"); if d > q.h then R:nota("Queda entero dentro del líquido, apoyado en la capa de abajo.") else R:dato("h − d", q.h - d, u.L, "parte que sobresale") end
    R:dato("W", W, u.F, "peso, igual al empuje"); R:dato("KB", KB, u.L, "centro de empuje sobre la base"); R:dato("KG", G, u.L, "centro de gravedad sobre la base"); R:dato("BM", BM, u.L, "radio metacéntrico"); R:dato("GM", GM, u.L, GM > 0 and "estable" or "inestable")
    R:revisar(GM > 0, GM > 1e-9 and "Estable: M está sobre G" or math.abs(GM) <= 1e-9 and "Equilibrio indiferente" or "Inestable: M está bajo G"); R:revisar(d < q.h, d < q.h and "Sobresale del líquido" or "Totalmente sumergido")
    R.v.d, R.v.GM, R.v.KB, R.v.KG, R.v.q, R.v.W = d, GM, KB, G, q, W; R.titular = "d = " .. N(d, 4) .. " " .. u.L .. "   GM = " .. N(GM, 4) .. " " .. u.L
  end,
  fig = function(F, c, v, u)
    local q, d = v.q, v.d; local wm = c.f == 1 and c.b or c.D
    local w = wm * 0.95; local e1 = c.e1 or 0
    local zb = -math.max(d, e1) - q.h * 0.4
    local l = H.lado(0, 0, 1, c.S, e1, c.S1)
    F:capas(l, zb, -w, w, 1, 0); F:lin({ -w, q.h * 0.3, -w, zb, w, zb, w, q.h * 0.3 }, "muro")
    local p = {}; local n = c.f == 3 and 20 or 1
    for i = 0, n do local y = c.f == 3 and q.h * (1 - math.cos(pi * i / n)) / 2 or q.h * i / n; p[#p + 1] = q.w(y) / 2; p[#p + 1] = y - d end
    for i = n, 0, -1 do local y = c.f == 3 and q.h * (1 - math.cos(pi * i / n)) / 2 or q.h * i / n; p[#p + 1] = -q.w(y) / 2; p[#p + 1] = y - d end
    F:pol(p, "solido", true); F:lin({ -wm / 2, 0, wm / 2, 0 }, "raya"); F:niv(w * 0.8, 0)
    F:pt(0, v.KG - d, "G"); F:pt(0, v.KB - d, "B"); F:pt(0, v.KG + v.GM - d, "M", true)
    F:cota(-w, -d, -w, 0, "d " .. F.S(d) .. " " .. u.L, 10); F:cota(w, -d, w, q.h - d, "h " .. F.S(q.h) .. " " .. u.L, -10); F:txt(0, zb, (c.f == 1 and "b " or "D ") .. F.S(wm) .. " " .. u.L .. "   S " .. F.S(c.S), "gris", "c", 0, 12); F.uni = u.L; F.mb = 32
  end }

L[2] = { id = "FL2", nom = "Peso aparente (Arquímedes)", sub = "volumen y densidad con dinamómetro",
  campos = { { id = "Wa", etq = "Peso en el aire", dim = "F", ud = "N", pos = true }, { id = "Ws", etq = "Peso sumergido", dim = "F", ud = "N", neg = true }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true } }, sis = { "n", "kn", "tec", "ing" },
  sal = { { id = "Sc", etq = "S del cuerpo", dim = "S" }, { id = "V", etq = "Volumen V", dim = "V", ud = "L" } },
  ejemplos = { { nom = "Piedra pesada en agua", c = { Wa = 52, Ws = 32.5 } }, { nom = "Lectura al sumergirla en aceite", c = { Wa = 52, S = 0.85 }, inc = { "Ws", "Sc", 2.67 } }, { nom = "Densidad del líquido", c = { Wa = 52, Ws = 30 }, inc = { "S", "V", 1.988 } } },
  calc = function(c, R, u)
    if c.Ws >= c.Wa then return R:error("El peso sumergido debe ser menor que el peso en el aire") end
    local E, g = c.Wa - c.Ws, c.S * u.gw; local V = E / g; local gc = c.Wa / V
    R:paso("Empuje"); R:form("E = Waire − Wsum"); R:sus("E = " .. N(c.Wa) .. " − " .. N(c.Ws) .. " = " .. N(E) .. " " .. u.F); R:paso("Volumen y densidad"); R:form("V = E/γ   γc = Waire/V"); R:sus("V = " .. N(E) .. "/" .. N(g) .. " = " .. N(V) .. " " .. u.V); R:sus("γc = " .. N(gc) .. " " .. u.gam .. "   Sc = " .. N(gc / u.gw))
    R:seccion("Resultados"); R:dato("V", V, u.V, "volumen del cuerpo"); R:dato("", u.a(V, "V", "cm³"), "cm³"); R:dato("Sc", gc / u.gw, "", "densidad relativa"); R:dato("γc", gc, u.gam, "peso específico"); R:dato("E", E, u.F, "empuje")
    if c.Ws < 0 then R:nota("Peso sumergido negativo: el cuerpo flota y hay que empujarlo hacia abajo.") end
    R.v.V, R.v.Sc, R.v.E = V, gc / u.gw, E; R.titular = "V = " .. N(u.a(V, "V", "cm³"), 4) .. " cm³   Sc = " .. N(gc / u.gw, 4)
  end,
  fig = function(F, c, v, u)
    F:rec(0, 0, 5, 3, F.liq(c.S)); F:lin({ 0, 3.6, 0, 0, 5, 0, 5, 3.6 }, "muro"); F:lin({ 0, 3, 5, 3 }, "azul"); F:niv(0.8, 3); F:rec(1.9, 0.9, 3.1, 1.9, "solido", true); F:lin({ 2.5, 1.9, 2.5, 4 }, "fina"); F:rec(2.2, 4, 2.8, 4.6, "solido", true); F:txt(2.8, 4.3, "Wsum " .. F.S(c.Ws) .. " " .. u.F, "negro", "i", 6)
    F:fl(2.5, 1.4, -90, "Wa " .. F.S(c.Wa), "rojo", false, 38); F:fl(2.2, 1.4, 90, nil, "rojo", false, 34); F:txt(1.9, 2.1, "E " .. F.S(v.E), "rojo", "d", -4); F:txt(0.8, 0.5, "S " .. F.S(c.S))
  end }

L[3] = { id = "FL3", nom = "Tapón cónico en un orificio", sub = "fuerza para levantarlo", ayuda = "Tapón cónico con el vértice hacia abajo que tapa un orificio circular en el fondo. Debajo hay aire.",
  campos = { { id = "D", etq = "Diámetro superior D", dim = "L", pos = true }, { id = "d", etq = "Diámetro del orificio d", dim = "L", pos = true }, { id = "h", etq = "Altura del cono h", dim = "L", pos = true }, { id = "ys", etq = "Profundidad del agua", dim = "L", pos = true }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true }, { id = "Sc", etq = "S del tapón", dim = "S", pos = true } },
  sal = { { id = "T", etq = "Fuerza para levantarlo T", dim = "F", neg = true }, { id = "Fz", etq = "Fuerza del líquido (+ arriba)", dim = "F", neg = true } },
  ejemplos = { { nom = "Tapón de concreto", c = { D = 1, d = 0.5, h = 0.9, ys = 2.5, S = 1, Sc = 2.4 } }, { nom = "Profundidad en que se levanta solo", c = { D = 1, d = 0.4, h = 1.2, S = 1, Sc = 0.3 }, inc = { "ys", "T", 0 } } },
  calc = function(c, R, u)
    if c.d >= c.D then return R:error("El orificio debe ser menor que el diámetro superior") end
    local hs = c.h * (1 - c.d / c.D)
    if c.ys < hs then return R:error("El agua debe cubrir el tapón (al menos " .. N(hs, 4) .. " " .. u.L .. ")") end
    local g = c.S * u.gw
    local V = pi * hs / 12 * (c.D ^ 2 + c.D * c.d + c.d ^ 2); local A = pi * c.d ^ 2 / 4
    local Fz = g * V - g * c.ys * A; local W = c.Sc * u.gw * pi * c.D ^ 2 / 12 * c.h
    R:paso("Parte del tapón dentro del agua"); R:form("hs = h·(1 − d/D)"); R:sus("hs = " .. N(hs) .. " " .. u.L); R:form("Vs = π·hs/12·(D² + D·d + d²)"); R:sus("Vs = " .. N(V) .. " " .. u.V)
    R:paso("Fuerza vertical del líquido"); R:teo("Si el orificio también estuviera mojado, la fuerza sería el empuje γ·Vs. Como debajo hay aire, se resta la presión que falta en el orificio."); R:form("FV = γ·Vs − γ·ys·π·d²/4"); R:sus("FV = " .. N(g * V) .. " − " .. N(g * c.ys * A) .. " = " .. N(Fz) .. " " .. u.F)
    R:paso("Fuerza para levantarlo"); R:form("T = W − FV   W = γc·π·D²·h/12"); R:sus("W = " .. N(W) .. " " .. u.F); R:sus("T = " .. N(W) .. " − (" .. N(Fz) .. ") = " .. N(W - Fz) .. " " .. u.F)
    R:seccion("Resultados"); R:dato("T", W - Fz, u.F, "para levantar el tapón"); R:dato("FV", Fz, u.F, Fz >= 0 and "el líquido lo levanta" or "el líquido lo aprieta"); R:dato("W", W, u.F, "peso del tapón"); R:dato("Vs", V, u.V, "volumen en el agua")
    R.v.T, R.v.Fz, R.v.hs, R.v.W = W - Fz, Fz, hs, W; R.titular = "T = " .. N(W - Fz, 4) .. " " .. u.F .. "   FV = " .. N(Fz, 4) .. " " .. u.F
  end,
  fig = function(F, c, v, u)
    local w = c.D * 1.3; local k = v.hs
    F:rec(-w, 0, w, c.ys, F.liq(c.S)); F:lin({ -w, c.ys * 1.1, -w, 0, -c.d / 2, 0 }, "muro"); F:lin({ c.d / 2, 0, w, 0, w, c.ys * 1.1 }, "muro"); F:pol({ -c.D / 2, k, 0, k - c.h, c.D / 2, k }, "solido", true); F:lin({ -w, c.ys, w, c.ys }, "azul"); F:niv(w * 0.7, c.ys)
    F:fl(0, k, 90, "T " .. F.S(v.T) .. " " .. u.F, "rojo"); F:fl(0, k * 0.4, -90, "W " .. F.S(v.W), "verde"); F:cota(-w, 0, -w, c.ys, F.S(c.ys) .. " " .. u.L, 9); F:txt(c.D / 2, k, "D " .. F.S(c.D), "gris", "i", 5); F:txt(-c.d / 2, 0, "d " .. F.S(c.d), "gris", "d", -6, 11); F.uni = u.L
  end }
return L
