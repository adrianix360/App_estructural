-- mod/planas.lua - Fuerzas hidrostaticas sobre superficies planas.
local U = require("core.unid")
local H = require("core.hidro")
local N = U.N
local L = {}
local sin, cos, rad = math.sin, math.cos, math.rad
local function op(n, k) return function(c) return c[k or "op"] == n end end

-- lado a partir de una tabla de capas { h, S } que llega hasta el fondo z = 0
local function lado_tabla(T, pg, gw)
  local l = { zs = 0, pg = pg or 0, cap = {}, S = {} }
  for i, e in ipairs(T) do l.zs = l.zs + e.h; l.cap[i] = { e.h, e.S * gw }; l.S[i] = e.S end
  return l
end

L[1] = { id = "PL1", nom = "Pared vertical con capas", sub = "líquidos a uno o a los dos lados, con gas", ayuda = "Escriba las capas de cada lado de arriba hacia abajo; todas llegan al fondo. Si no hay líquido a la derecha, deje esa tabla vacía.",
  campos = { { id = "b", etq = "Ancho de la pared b", dim = "L", pos = true, def = 1 }, { id = "h", etq = "Altura de la pared H", dim = "L", pos = true }, { id = "p1", sim = "pg1", etq = "Gas a la izquierda pg1", dim = "p", def = 0, neg = true }, { id = "p2", sim = "pg2", etq = "Gas a la derecha pg2", dim = "p", def = 0, neg = true } },
  tablas = { { id = "i", tit = "Izquierda", fila = "Capa", que = "capa", pie = "Izquierda, de arriba hacia abajo", cols = { { id = "h", etq = "Espesor", dim = "L", pos = true }, { id = "S", etq = "S", pos = true } } }, { id = "d", tit = "Derecha", fila = "Capa", min = 0, pie = "Derecha, de arriba hacia abajo (puede quedar vacía)", cols = { { id = "h", etq = "Espesor", dim = "L", pos = true }, { id = "S", etq = "S", pos = true } } } },
  sal = { { id = "F", etq = "Fuerza neta F", dim = "F", neg = true }, { id = "F1", etq = "Fuerza izquierda F1", dim = "F" }, { id = "M", etq = "Momento en la base", dim = "par", neg = true } },
  ejemplos = { { nom = "Aceite sobre agua contra agua", c = { b = 2, h = 4 }, t = { i = { { 1.2, 0.85 }, { 2.3, 1 } }, d = { { 1.8, 1 } } } }, { nom = "Tanque cerrado con gas", c = { b = 1.5, h = 3, p1 = 15 }, t = { i = { { 2.4, 1 } } } } },
  calc = function(c, R, u, t)
    local f = H.forma(1, c.b, c.h)
    local V = {}
    for k, T in ipairs({ t.i, t.d }) do
      local l = lado_tabla(T, k == 1 and c.p1 or c.p2, u.gw)
      if l.zs > c.h + 1e-9 then return R:error("El líquido de la " .. (k == 1 and "izquierda" or "derecha") .. " pasa por encima de la pared") end
      local hay = #T > 0 or l.pg ~= 0
      if #T == 0 then l.cap = { { 0, 0 } }; l.S = { 1 } end
      local F, Ms, tr = H.placa(l, f, c.h, 1)
      if not hay then F, Ms = 0, 0 end
      V[k] = { l = l, F = F, z = F ~= 0 and c.h - Ms / F or 0, hay = hay }
      if hay then
        R:paso("Lado " .. (k == 1 and "izquierdo" or "derecho")); R:teo("En cada tramo la presión varía en línea recta: el prisma es un trapecio.")
        R:form("F = (pa + pb)/2·h·b"); local filas = {}
        for i, q in ipairs(tr) do
          R:sus("tramo " .. i .. ": (" .. N(q.pa) .. " + " .. N(q.pb) .. ")/2·" .. N(q.b - q.a) .. "·" .. N(c.b) .. " = " .. N(q.F) .. " " .. u.F)
          filas[i] = { tostring(i), N(c.h - q.a), N(c.h - q.b), N(q.pa), N(q.pb), N(q.F), q.s and N(c.h - q.s) or "—" }
        end
        R:mtabla({ "", "z sup", "z inf", "pa", "pb", "F", "z de F" }, filas); V[k].filas = filas
        R:sus("F" .. k .. " = " .. N(F) .. " " .. u.F .. "   a " .. N(V[k].z) .. " " .. u.L .. " sobre la base")
      end
    end
    local a, b = V[1], V[2]
    local F, M = a.F - b.F, a.F * a.z - b.F * b.z
    R:paso("Fuerza neta y momento en la base"); R:form("F = F1 − F2   M = F1·z1 − F2·z2"); R:sus("F = " .. N(a.F) .. " − " .. N(b.F) .. " = " .. N(F) .. " " .. u.F); R:sus("M = " .. N(a.F) .. "·" .. N(a.z) .. " − " .. N(b.F) .. "·" .. N(b.z) .. " = " .. N(M) .. " " .. u.par)
    R:seccion("Resultados"); R:dato("F1", a.F, u.F, "a " .. N(a.z) .. " " .. u.L .. " de la base"); if b.hay then R:dato("F2", b.F, u.F, "a " .. N(b.z) .. " " .. u.L .. " de la base") end
    R:dato("F", F, u.F, F >= 0 and "neta, hacia la derecha" or "neta, hacia la izquierda"); if math.abs(F) > 1e-9 then R:dato("z", M / F, u.L, "altura de la fuerza neta") end; R:dato("M", M, u.par, "momento en la base")
    R:seccion("Tramos a la izquierda"); if a.filas then R:tabla({ "", "z sup", "z inf", "pa", "pb", "F", "z de F" }, a.filas) end
    if b.filas then R:seccion("Tramos a la derecha"); R:tabla({ "", "z sup", "z inf", "pa", "pb", "F", "z de F" }, b.filas) end
    R.v.F, R.v.F1, R.v.M, R.v.V = F, a.F, M, V
    R.titular = "F1 = " .. N(a.F, 4) .. " " .. u.F .. (b.hay and "   F2 = " .. N(b.F, 4) .. " " .. u.F .. "   F = " .. N(F, 4) or "")
  end,
  fig = function(F, c, v, u)
    local w = c.h * 1.1
    local pm = 0
    for k = 1, 2 do local l = v.V[k].l; for i = 0, 10 do pm = math.max(pm, math.abs(H.p(l, c.h * i / 10))) end end
    for k = 1, 2 do
      local q = v.V[k]; local s = k == 1 and -1 or 1
      if q.hay then
        if q.l.zs > 0 then F:capas(q.l, 0, k == 1 and -w or 0, k == 1 and 0 or w, 1, q.l.pg ~= 0 and c.h - q.l.zs or 0); F:niv(s * w * 0.75, q.l.zs) end
        local p = { 0, 0 }
        for i = 0, 24 do local z = c.h * i / 24; p[#p + 1] = s * H.p(q.l, z) / pm * c.h * 0.45; p[#p + 1] = z end
        p[#p + 1] = 0; p[#p + 1] = c.h; F:pol(p, "prisma")
        local z = 0; for i = #q.l.S, 1, -1 do if q.l.cap[i][1] > 0 then F:txt(s * w * 0.8, z + q.l.cap[i][1] * 0.35, "S " .. F.S(q.l.S[i])); z = z + q.l.cap[i][1] end end
        F:fl(0, q.z, k == 1 and 0 or 180, "F" .. k .. " " .. F.S(q.F), "rojo"); F:cota(s * w, 0, s * w, q.l.zs, F.S(q.l.zs) .. " " .. u.L, k == 1 and 10 or -10)
      end
    end
    F:lin({ -w, 0, w, 0 }, "muro"); F:lin({ 0, 0, 0, c.h }, "muro"); F:txt(0, 0, "ancho b " .. F.S(c.b) .. " " .. u.L, "gris", "c", 0, 12); F.uni = u.L
  end }

local FORMA = { { id = "f", etq = "Forma", tipo = "opcion", ops = H.formas },
  { id = "b", etq = "Ancho b (arriba en el trapecio)", dim = "L", pos = true, si = function(c) return c.f ~= 2 and c.f ~= 5 and c.f ~= 6 end }, { id = "b2", etq = "Ancho inferior b2", dim = "L", pos = true, si = op(7, "f") }, { id = "h", etq = "Alto h (diámetro o radio)", dim = "L", pos = true } }
-- una forma apoyada en el plano de angulo th con el borde superior a la profundidad ys
local function compuerta(c, R, u, th)
  local gw = u.gw
  if c.e1 and c.e1 > 0 and not c.S1 then return R:falta("S de la capa superior") end
  local l = H.lado(0, c.pg, gw, c.S, c.e1, c.S1)
  local f = H.forma(c.f, c.b, c.h, c.b2)
  local sn = sin(rad(th))
  local z0 = -c.ys
  local F, Ms, tr = H.placa(l, f, z0, sn)
  if math.abs(F) < 1e-12 then return R:error("La fuerza es nula con estos datos") end
  local scp = Ms / F
  R:paso("Geometría"); R:form("A = " .. f.fA .. "   Icg = " .. f.fI); R:sus("A = " .. N(f.A) .. " " .. u.A .. "   Icg = " .. N(f.I) .. " " .. u.L .. "⁴"); R:sus("centro de gravedad a " .. N(f.s) .. " " .. u.L .. " del borde superior")
  local hcg = c.ys + f.s * sn
  local pcg = H.p(l, -hcg)
  R:sus("hcg = " .. N(c.ys) .. " + " .. N(f.s) .. "·sen " .. N(th) .. "° = " .. N(hcg) .. " " .. u.L)
  if #tr == 1 and tr[1].k then
    local g = tr[1].g
    R:paso("Fuerza"); R:teo("Toda la superficie está en un mismo líquido: la fuerza es la presión en el centro de gravedad por el área.")
    if l.cap[2] then R:form("pcg = pg + γ1·e1 + γ·(hcg − e1)") else R:form("pcg = pg + γ·hcg") end
    R:sus("pcg = " .. N(pcg) .. " " .. u.p); R:form("F = pcg·A"); R:sus("F = " .. N(pcg) .. "·" .. N(f.A) .. " = " .. N(F) .. " " .. u.F)
    R:paso("Centro de presiones"); R:form("e = γ·sen θ·Icg/F"); R:sus("e = " .. N(g) .. "·" .. N(sn) .. "·" .. N(f.I) .. "/" .. N(F) .. " = " .. N(scp - f.s) .. " " .. u.L); R:sus("scp = " .. N(f.s) .. " + " .. N(scp - f.s) .. " = " .. N(scp) .. " " .. u.L .. " desde el borde superior")
  else
    R:paso("Fuerza por tramos"); R:teo("La superficie cruza un cambio de fluido: se integra F = ∫p·dA en cada tramo."); local filas = {}
    for i, q in ipairs(tr) do filas[i] = { tostring(i), N(q.a), N(q.b), N(q.pa), N(q.pb), N(q.F), q.s and N(q.s) or "—" } end
    R:mtabla({ "", "s1", "s2", "p1", "p2", "F", "s de F" }, filas); R:sus("F = " .. N(F) .. " " .. u.F); R:form("scp = Σ Fi·si/F"); R:sus("scp = " .. N(Ms) .. "/" .. N(F) .. " = " .. N(scp) .. " " .. u.L)
  end
  R:seccion("Resultados"); R:dato("F", F, u.F, "fuerza normal a la superficie"); R:dato("scp", scp, u.L, "centro de presiones, desde el borde superior"); R:dato("hcp", c.ys + scp * sn, u.L, "profundidad del centro de presiones"); R:dato("e", scp - f.s, u.L, "bajo el centro de gravedad")
  R:dato("pcg", pcg, u.p, "presión en el centro de gravedad"); R:dato("A", f.A, u.A); R:dato("Icg", f.I, u.L .. "⁴"); R:dato("p sup", H.p(l, z0), u.p); R:dato("p inf", H.p(l, z0 - f.h * sn), u.p)
  R:revisar(c.ys >= 0, c.ys >= 0 and "Superficie totalmente sumergida" or "Una parte queda sobre el líquido")
  R.v.F, R.v.scp, R.v.hcp, R.v.l, R.v.f, R.v.sn = F, scp, c.ys + scp * sn, l, f, sn
  R.titular = "F = " .. N(F, 4) .. " " .. u.F .. "   hcp = " .. N(c.ys + scp * sn, 4) .. " " .. u.L
end
local function vista(F, f, x, z, k, u) -- vista de frente de la forma, en (x, z) borde superior
  local p, q = {}, {}
  for i = 0, 18 do local s = f.h * (1 - math.cos(math.pi * i / 18)) / 2; local w = f.w(s) / 2; p[#p + 1] = x + w * k; p[#p + 1] = z - s * k end
  for i = 18, 0, -1 do local s = f.h * (1 - math.cos(math.pi * i / 18)) / 2; local w = f.w(s) / 2; p[#p + 1] = x - w * k; p[#p + 1] = z - s * k end
  F:pol(p, "solido", true); F:cota(x, z, x, z - f.h * k, "h " .. F.S(f.h), 0); F:txt(x, z, f.b and "b " .. F.S(f.b) or "", "gris", "c", 0, -9); F:txt(x, z - f.h * k, "de frente", "gris", "c", 0, 9)
end

local FL = { { id = "ys", etq = "Profundidad al borde superior", dim = "L", neg = true }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true }, { id = "pg", etq = "Presión del gas pg", dim = "p", def = 0, neg = true }, { id = "e1", etq = "Capa superior: espesor e1", dim = "L", opc = true, min = 0, noinc = true }, { id = "S1", etq = "Capa superior: S1", dim = "S", opc = true, pos = true, noinc = true, si = function(c) return c.e1 and c.e1 > 0 end } }
local SAL = { { id = "F", etq = "Fuerza F", dim = "F" }, { id = "hcp", etq = "Profundidad de F, hcp", dim = "L" } }
local function junta(...) local r = {}; for _, t in ipairs({ ... }) do for _, x in ipairs(t) do r[#r + 1] = x end end; return r end

L[2] = { id = "PL2", nom = "Compuerta inclinada", sub = "rectángulo, círculo, triángulo, trapecio...", ayuda = "θ se mide desde la horizontal; 90° es una pared vertical. La profundidad del borde superior puede ser negativa si la compuerta sobresale.",
  campos = junta(FORMA, { { id = "th", sim = "θ", etq = "Inclinación θ", dim = "ang", def = 90, min = 1, max = 90 } }, FL), sal = SAL,
  ejemplos = { { nom = "Rectangular a 60°", c = { f = 1, b = 1.5, h = 2.4, th = 60, ys = 1.2 } }, { nom = "Circular vertical", c = { f = 2, h = 1.8, th = 90, ys = 2 } }, { nom = "Triangular a 45°, dos líquidos", c = { f = 4, b = 2, h = 1.8, th = 45, ys = 1, S = 1, e1 = 1.5, S1 = 0.8 } }, { nom = "Semicircular", c = { f = 5, h = 1, th = 90, ys = 1.5 } }, { nom = "Trapecio con aire a presión", c = { f = 7, b = 1, b2 = 2, h = 1.5, th = 70, ys = 0.8, pg = 12 } }, { nom = "Nivel para una fuerza dada", c = { f = 1, b = 1.5, h = 2.4, th = 60 }, inc = { "ys", "F", 120 } } },
  calc = function(c, R, u) compuerta(c, R, u, c.th) end,
  fig = function(F, c, v, u)
    local h, f, l = c.h, v.f, v.l
    local ca, sa = cos(rad(c.th)), v.sn
    local z0 = -c.ys
    -- s hacia abajo por el plano: x = -s·cos, z = z0 - s·sen
    local ex = math.max(h * 0.3, c.ys > 0 and c.ys / sa + h * 0.15 or 0)
    local zb = z0 - (h * 1.3) * sa
    local function X(z) return (z - z0) / sa * ca end
    local top = math.max(0, z0) + h * 0.1
    F:capas(l, zb, -h * 1.3 * ca - h * 1.4, X, 1, l.pg ~= 0 and h * 0.3 or 0)
    F:niv(-h * 0.9 - h * 0.9 * ca, 0); F:lin({ X(zb), zb, 0, z0 - 0 }, "fina"); F:lin({ 0, z0, X(z0 + ex * sa), z0 + ex * sa }, "fina")
    local pm = math.max(math.abs(H.p(l, z0)), math.abs(H.p(l, z0 - h * sa)), 1e-12)
    local p = { 0, z0 }
    for i = 0, 12 do local s = h * i / 12; local q = H.p(l, z0 - s * sa) / pm * h * 0.4; p[#p + 1] = -s * ca - q * sa; p[#p + 1] = z0 - s * sa + q * ca end
    p[#p + 1] = -h * ca; p[#p + 1] = z0 - h * sa; F:pol(p, "prisma"); F:lin({ 0, z0, -h * ca, z0 - h * sa }, "muro")
    local s = v.scp; F:fl(-s * ca, z0 - s * sa, c.th - 90, "F " .. F.S(v.F) .. " " .. u.F, "rojo")
    if c.ys ~= 0 then F:cota(-h * 1.3 * ca - h * 1.4, z0, -h * 1.3 * ca - h * 1.4, 0, "ys " .. F.S(c.ys) .. " " .. u.L, 9) end
    F:txt(-h * 0.8 - h * 1.1 * ca, zb, "S " .. F.S(c.S) .. "   θ " .. F.S(c.th) .. "°", "negro", "c", 0, -8)
    if c.e1 and c.e1 > 0 then F:txt(-h * 0.8 - h * ca, -c.e1 / 2, "S " .. F.S(c.S1) .. " e " .. F.S(c.e1)) end
    vista(F, f, X(top) + h * 1.6, z0 + h * 0.1, 0.8, u); F.uni = u.L
  end }

L[3] = { id = "PL3", nom = "Fondo o escotilla", sub = "superficie horizontal, con gas a presión",
  campos = junta(FORMA, { FL[1], FL[2], FL[3], FL[4], FL[5], { id = "W", etq = "Peso de la tapa W", dim = "F", def = 0, min = 0 } }), sal = { { id = "F", etq = "Fuerza F", dim = "F" }, { id = "T", etq = "Fuerza para levantarla T", dim = "F" } },
  ejemplos = { { nom = "Escotilla circular con gas", c = { f = 2, h = 0.9, ys = 2.5, S = 1, pg = 25, W = 0.4 } }, { nom = "Fondo rectangular con dos líquidos", c = { f = 1, b = 2, h = 3, ys = 2, S = 1, e1 = 0.7, S1 = 0.82 } } },
  calc = function(c, R, u)
    if c.ys <= 0 then return R:error("La profundidad debe ser mayor que 0") end
    if c.e1 and c.e1 > 0 and not c.S1 then return R:falta("Capa superior: S1") end
    local l, f = H.lado(0, c.pg, u.gw, c.S, c.e1, c.S1), H.forma(c.f, c.b, c.h, c.b2)
    local p = H.p(l, -c.ys); local F = p * f.A
    R:paso("Presión en el fondo"); R:teo("En una superficie horizontal la presión es uniforme y la fuerza pasa por el centro de gravedad."); R:form("p = pg + Σ γi·hi"); R:sus("p = " .. N(c.pg) .. " + " .. N(p - c.pg) .. " = " .. N(p) .. " " .. u.p)
    R:paso("Fuerza"); R:form("A = " .. f.fA .. "   F = p·A"); R:sus("F = " .. N(p) .. "·" .. N(f.A) .. " = " .. N(F) .. " " .. u.F); R:sus("T = F + W = " .. N(F + c.W) .. " " .. u.F)
    R:seccion("Resultados"); R:dato("F", F, u.F, "hacia abajo, en el centro de gravedad"); R:dato("p", p, u.p, "presión en el fondo"); R:dato("A", f.A, u.A); R:dato("T", F + c.W, u.F, "para levantar la tapa")
    R.v.F, R.v.T, R.v.l, R.v.f, R.v.p = F, F + c.W, l, f, p; R.titular = "F = " .. N(F, 4) .. " " .. u.F
  end,
  fig = function(F, c, v, u)
    local w = math.max(c.h, c.ys * 0.6) * 1.5; local z = -c.ys
    F:capas(v.l, z, -w, w, 1, v.l.pg ~= 0 and c.ys * 0.3 or 0); if v.l.pg ~= 0 then F:txt(0, c.ys * 0.15, "gas " .. F.S(c.pg) .. " " .. u.p) end
    F:lin({ -w, c.ys * 0.35, -w, z, w, z, w, c.ys * 0.35 }, "muro"); F:rec(-c.h / 2, z, c.h / 2, z + c.ys * 0.25, "prisma"); F:fl(0, z, -90, "F " .. F.S(v.F) .. " " .. u.F, "rojo"); F:lin({ -c.h / 2, z, c.h / 2, z }, "naranja"); F:niv(w * 0.6, 0)
    F:cota(-w, z, -w, 0, "ys " .. F.S(c.ys) .. " " .. u.L, 10); F:txt(-w * 0.6, z * 0.75, "S " .. F.S(c.S)); vista(F, v.f, w + c.h * 1.1, -c.ys * 0.15, 0.8, u); F.mb = 40; F.uni = u.L
  end }
return L
