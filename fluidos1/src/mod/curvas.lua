-- mod/curvas.lua - Fuerzas sobre superficies curvas y cuerpos entre compartimentos.
local U = require("core.unid")
local H = require("core.hidro")
local N = U.N
local L = {}
local pi, sin, cos, rad = math.pi, math.sin, math.cos, math.rad
local FL = { { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true }, { id = "pg", etq = "Presión del gas pg", dim = "p", def = 0, neg = true }, { id = "e1", etq = "Capa superior: espesor e1", dim = "L", opc = true, min = 0, noinc = true }, { id = "S1", etq = "Capa superior: S1", dim = "S", opc = true, pos = true, noinc = true, si = function(c) return c.e1 and c.e1 > 0 end } }
local SAL = { { id = "FHa", sim = "FH", etq = "Fuerza horizontal FH", dim = "F" }, { id = "FVa", sim = "FV", etq = "Fuerza vertical FV", dim = "F" }, { id = "F", etq = "Resultante F", dim = "F" } }
local function junta(...) local r = {}; for _, t in ipairs({ ... }) do for _, x in ipairs(t) do r[#r + 1] = x end end; return r end

-- calculo comun: a = { zc, r, t1, t2, fuera } con la superficie libre en z = 0
local function arco(c, R, u, a)
  if c.e1 and c.e1 > 0 and not c.S1 then return R:falta("Capa superior: S1") end
  local l = H.lado(0, c.pg, u.gw, c.S, c.e1, c.S1)
  local fx, fz, q = H.arco(l, 0, a.zc, a.r, a.t1, a.t2, a.fuera, c.b)
  local F = math.sqrt(fx * fx + fz * fz)
  if F < 1e-12 then return R:error("El líquido no toca la superficie con estos datos") end
  local z1, z2 = a.zc + a.r * sin(a.t1), a.zc + a.r * sin(a.t2)
  R:paso("Componente horizontal"); R:teo("Es la fuerza sobre la proyección vertical de la superficie.")
  if math.abs(z1 - z2) < 1e-9 * a.r then R:sus("Los extremos están a la misma altura: FH = 0")
  else
    local zt, zi = math.min(0, math.max(z1, z2)), math.min(z1, z2)
    local pt, pb = H.p(l, zt), H.p(l, zi)
    if #H.cortes(zi, math.max(z1, z2), H.cotas(l)) == 2 then
      R:form("FH = pcg·Aproy"); R:sus("pcg = (" .. N(pt) .. " + " .. N(pb) .. ")/2 = " .. N((pt + pb) / 2) .. " " .. u.p); R:sus("Aproy = " .. N(math.abs(z1 - z2)) .. "·" .. N(c.b) .. " = " .. N(math.abs(z1 - z2) * c.b) .. " " .. u.A)
    else R:form("FH = b·∫p·dz"); R:sus("presión de " .. N(pt) .. " a " .. N(pb) .. " " .. u.p .. ", con cambio de fluido en medio") end
    R:sus("FH = " .. N(math.abs(fx)) .. " " .. u.F .. (fx >= 0 and " hacia la derecha" or " hacia la izquierda"))
  end
  R:paso("Componente vertical"); R:teo("Es el peso real o imaginario de los líquidos entre la superficie curva y el nivel libre, más el gas sobre el área horizontal.")
  local dx = math.abs(a.r * (cos(a.t2) - cos(a.t1)))
  R:form("FV = pg·Ah + Σ γi·Vi")
  if c.pg ~= 0 then R:sus("pg·Ah = " .. N(math.abs(fz) - 0 == 0 and 0 or c.pg * dx * c.b) .. " " .. u.F) end
  for i, v in ipairs(q.vol) do R:sus("V" .. i .. " = " .. N(math.abs(v)) .. " " .. u.V .. "   γ·V = " .. N(l.cap[i][2] * math.abs(v)) .. " " .. u.F) end
  R:sus("FV = " .. N(math.abs(fz)) .. " " .. u.F .. (fz >= 0 and " hacia arriba" or " hacia abajo"))
  R:paso("Resultante"); R:form("F = √(FH² + FV²)   α = atan(FV/FH)"); local al = math.deg(math.atan2(fz, fx))
  R:sus("F = √(" .. N(math.abs(fx)) .. "² + " .. N(math.abs(fz)) .. "²) = " .. N(F) .. " " .. u.F); R:sus("α = " .. N(al) .. "°   (desde la horizontal derecha)"); R:teo("Cada presión es normal al arco, así que la resultante pasa por el centro.")
  local ux, uz = fx / F, fz / F
  local s = a.fuera and -1 or 1
  R:seccion("Resultados"); R:dato("FH", math.abs(fx), u.F, math.abs(fx) < 1e-9 and "" or fx > 0 and "hacia la derecha" or "hacia la izquierda"); R:dato("FV", math.abs(fz), u.F, math.abs(fz) < 1e-9 and "" or fz > 0 and "hacia arriba" or "hacia abajo"); R:dato("F", F, u.F, "resultante"); R:dato("α", al, "°", "ángulo de la resultante")
  if q.zH and math.abs(fx) > 1e-9 * F then R:dato("hH", -q.zH, u.L, "profundidad de FH") end
  if q.xV and math.abs(fz) > 1e-9 * F then R:dato("xV", q.xV, u.L, "FV desde el centro del arco (+ derecha)") end
  R:dato("p1", H.p(l, z1), u.p, "en un extremo"); R:dato("p2", H.p(l, z2), u.p, "en el otro extremo")
  R.v.FH, R.v.FV, R.v.FHa, R.v.FVa, R.v.F, R.v.l, R.v.a, R.v.al = fx, fz, math.abs(fx), math.abs(fz), F, l, a, al
  R.v.px, R.v.pz = s * a.r * ux, a.zc + s * a.r * uz
  R.titular = "FH = " .. N(math.abs(fx), 4) .. "   FV = " .. N(math.abs(fz), 4) .. " " .. u.F .. "   F = " .. N(F, 4)
end
-- figura comun; xl y xr limitan el liquido
local function dibujo(F, c, v, u, xl, xr, zb, n)
  local a, l = v.a, v.l
  F:capas(l, zb, xl, xr, n or 14, l.pg ~= 0 and a.r * 0.35 or 0)
  local pm = 1e-12
  for i = 0, 20 do pm = math.max(pm, math.abs(H.p(l, a.zc + a.r * sin(a.t1 + (a.t2 - a.t1) * i / 20)))) end
  local p = H.pts_arco(0, a.zc, a.r, a.t1, a.t2, 20)
  local s = a.fuera and 1 or -1
  for i = 20, 0, -1 do local t = a.t1 + (a.t2 - a.t1) * i / 20; local q = a.r + s * H.p(l, a.zc + a.r * sin(t)) / pm * a.r * 0.3; p[#p + 1] = q * cos(t); p[#p + 1] = a.zc + q * sin(t) end
  F:pol(p, "prisma"); F:lin(H.pts_arco(0, a.zc, a.r, a.t1, a.t2, 20), "muro"); F:pt(0, a.zc)
  local px, pz = v.px, v.pz
  if v.FHa > 1e-6 * v.F then F:fl(px, pz, v.FH > 0 and 0 or 180, "FH " .. F.S(v.FHa), "rojo") end
  if v.FVa > 1e-6 * v.F then F:fl(px, pz, v.FV > 0 and 90 or -90, "FV " .. F.S(v.FVa), "rojo") end
  F.uni = u.L
end
-- los cuatro cuartos de circulo con el liquido a la izquierda: { t1, t2, fuera, zc desde el punto bajo }
local CUARTO = { { 180, 270, true, 1 }, { 90, 180, true, 0 }, { 270, 360, false, 1 }, { 0, 90, false, 0 } }

L[1] = { id = "CU1", nom = "Cuarto de círculo", sub = "cuatro posiciones, con gas y dos líquidos",
  ayuda = "El líquido siempre está a la izquierda. Convexo: la curva entra en el líquido. La profundidad se mide hasta el punto más bajo de la curva.",
  campos = junta({ { id = "o", etq = "Posición", tipo = "opcion", ops = { "Convexo, el líquido por debajo", "Convexo, el líquido por encima", "Cóncavo, el líquido por encima", "Cóncavo, el líquido por debajo" }, def = 2 }, { id = "r", sim = "R", etq = "Radio R", dim = "L", pos = true }, { id = "b", etq = "Ancho b", dim = "L", pos = true }, { id = "h", etq = "Profundidad al punto más bajo", dim = "L", pos = true } }, FL), sal = SAL,
  ejemplos = { { nom = "Convexo bajo agua", c = { o = 2, r = 1.8, b = 3, h = 3.2 } }, { nom = "Con aire a presión y aceite", c = { o = 2, r = 2, b = 3, h = 3.5, S = 1, pg = 18, e1 = 2, S1 = 0.85 } }, { nom = "Cóncavo, agua por encima", c = { o = 3, r = 1.5, b = 2, h = 2.5 } }, { nom = "Convexo con agua por debajo", c = { o = 1, r = 2, b = 4, h = 2 } }, { nom = "Cóncavo con agua por debajo", c = { o = 4, r = 1.2, b = 2, h = 3 } } },
  calc = function(c, R, u) local q = CUARTO[c.o]; arco(c, R, u, { zc = -c.h + q[4] * c.r, r = c.r, t1 = rad(q[1]), t2 = rad(q[2]), fuera = q[3] }) end,
  fig = function(F, c, v, u)
    local r, zc, o = c.r, v.a.zc, c.o
    local zb = -c.h - r * 0.4
    local function X(z)
      local q = math.max(-1, math.min(1, (z - zc) / r)); local x = math.sqrt(1 - q * q) * r
      if o == 1 then return z < zc - r and 0 or z > zc and -r or -x elseif o == 2 then return z > zc + r and 0 or z < zc and -r or -x
      elseif o == 3 then return z > zc and r or z < zc - r and 0 or x else return z < zc and r or z > zc + r and 0 or x end
    end
    if o == 3 or o == 2 then zb = -c.h end
    dibujo(F, c, v, u, -r * 2.2, X, zb, 22)
    if o == 1 then F:lin({ 0, zc - r, 0, zb }, "muro"); if c.h > r then F:lin({ -r, zc, -r, r * 0.2 }, "muro") end elseif o == 2 then F:lin({ -r * 2.2, zb, -r, zb }, "muro"); F:lin({ 0, zc + r, 0, r * 0.2 }, "muro")
    elseif o == 3 then F:lin({ -r * 2.2, zb, 0, zb }, "muro"); F:lin({ r, zc, r, r * 0.2 }, "muro") else F:lin({ r, zc, r, zb }, "muro"); F:lin({ 0, zc + r, 0, r * 0.2 }, "muro") end
    F:niv(-r * 1.8, 0); F:cota(-r * 2.2, -c.h, -r * 2.2, 0, "h " .. F.S(c.h) .. " " .. u.L, 10); F:txt(r * 0.5, zc, "R " .. F.S(r) .. "  b " .. F.S(c.b) .. " " .. u.L, "gris", "i", 14, (o == 1 or o == 3) and 12 or -4); F:txt(-r * 1.6, -c.h + r * 0.3, "S " .. F.S(c.S))
    F.mr = 60
  end }

L[2] = { id = "CU2", nom = "Semicilindro", sub = "fondo, cúpula, pared cóncava o convexa", ayuda = "La profundidad se mide hasta el centro del círculo.",
  campos = junta({ { id = "o", etq = "Posición", tipo = "opcion", ops = { "Fondo curvo hacia abajo", "Cúpula sobre el piso", "Pared cóncava al líquido", "Pared convexa al líquido" } }, { id = "r", sim = "R", etq = "Radio R", dim = "L", pos = true }, { id = "b", etq = "Ancho b", dim = "L", pos = true }, { id = "h", etq = "Profundidad al centro", dim = "L", min = 0 } }, FL), sal = SAL,
  ejemplos = { { nom = "Fondo semicircular", c = { o = 1, r = 1.2, b = 3, h = 2 } }, { nom = "Cúpula sumergida", c = { o = 2, r = 1.5, b = 4, h = 4 } }, { nom = "Pared convexa", c = { o = 4, r = 1, b = 2, h = 1.6 } }, { nom = "Pared cóncava con gas", c = { o = 3, r = 1, b = 2, h = 1.5, pg = 20 } } },
  calc = function(c, R, u) local q = ({ { 180, 360, false }, { 0, 180, true }, { -90, 90, false }, { 90, 270, true } })[c.o]; arco(c, R, u, { zc = -c.h, r = c.r, t1 = rad(q[1]), t2 = rad(q[2]), fuera = q[3] }) end,
  fig = function(F, c, v, u)
    local r, h, o = c.r, c.h, c.o
    local function hx(z) local q = (z + h) / r; return q > -1 and q < 1 and math.sqrt(1 - q * q) * r or 0 end
    if o == 1 then dibujo(F, c, v, u, function(z) return z >= -h and -r * 2 or -hx(z) end, function(z) return z >= -h and r * 2 or hx(z) end, -h - r, 24); F:lin({ -r * 2, r * 0.2, -r * 2, -h, -r, -h }, "muro"); F:lin({ r, -h, r * 2, -h, r * 2, r * 0.2 }, "muro")
    elseif o == 2 then
      dibujo(F, c, v, u, -r * 2, r * 2, -h, 1); F:pol(H.pts_arco(0, -h, r, 0, pi, 20), "blanco"); F:lin(H.pts_arco(0, -h, r, 0, pi, 20), "muro"); F:lin({ -r * 2, r * 0.2, -r * 2, -h, r * 2, -h, r * 2, r * 0.2 }, "muro")
    elseif o == 3 then dibujo(F, c, v, u, -r * 2, hx, -h - r, 24); F:lin({ 0, -h + r, 0, math.max(0, -h + r) + r * 0.2 }, "muro"); F:lin({ -r * 2, -h - r, 0, -h - r }, "muro")
    else dibujo(F, c, v, u, -r * 2.6, function(z) return -hx(z) end, -h - r, 24); F:lin({ 0, -h + r, 0, math.max(0, -h + r) + r * 0.2 }, "muro"); F:lin({ -r * 2.6, -h - r, 0, -h - r }, "muro") end
    local x = o == 4 and -r * 2.6 or -r * 2
    F:niv(x * 0.8, 0); if h > 0 then F:cota(x, -h, x, 0, "h " .. F.S(h) .. " " .. u.L, 10) end; F:txt(o <= 2 and r * 1.5 or r * 0.4, -h, "R " .. F.S(r) .. " " .. u.L, "gris", o <= 2 and "c" or "i", o <= 2 and 0 or 34, o == 1 and 12 or -10); F:txt(x * 0.75, -h * 0.5 - (o > 2 and r * 0.5 or 0), "S " .. F.S(c.S)); F.mr = 56
  end }

L[3] = { id = "CU3", nom = "Compuerta radial", sub = "sector circular con el pivote en el centro", ayuda = "Los ángulos se miden desde la horizontal derecha del pivote; con el agua a la izquierda, 180° es el punto a la altura del pivote. El nivel se mide desde el pivote hacia arriba.",
  campos = junta({ { id = "r", sim = "R", etq = "Radio R", dim = "L", pos = true }, { id = "b", etq = "Ancho b", dim = "L", pos = true }, { id = "t1", sim = "θ1", etq = "Ángulo superior θ1", dim = "ang", min = 90, max = 270, def = 150 }, { id = "t2", sim = "θ2", etq = "Ángulo inferior θ2", dim = "ang", min = 90, max = 270, def = 210 }, { id = "zs", sim = "z", etq = "Nivel sobre el pivote", dim = "L", neg = true, def = 0 } }, { FL[1], FL[3], FL[4] }), sal = SAL,
  ejemplos = { { nom = "Nivel a la altura del pivote", c = { r = 5, b = 3, t1 = 145, t2 = 215, zs = 0 } }, { nom = "Nivel sobre el pivote", c = { r = 6, b = 8, t1 = 150, t2 = 205, zs = 2 } }, { nom = "Nivel para una fuerza dada", c = { r = 5, b = 3, t1 = 145, t2 = 215 }, inc = { "zs", "FHa", 200 } } },
  calc = function(c, R, u)
    if c.t2 <= c.t1 then return R:error("El ángulo inferior debe ser mayor que el superior") end
    c.pg = 0
    arco(c, R, u, { zc = -c.zs, r = c.r, t1 = rad(c.t1), t2 = rad(c.t2), fuera = true })
    if not R.mal and #R.faltan == 0 then R:revisar(c.zs <= c.r * sin(rad(c.t1)) + 1e-9, "El agua no pasa sobre la compuerta"); R:revisar(true, "La resultante pasa por el pivote: el agua no da momento") end
  end,
  fig = function(F, c, v, u)
    local r, zc = c.r, v.a.zc
    local zb = zc + r * sin(rad(c.t2))
    local function X(z) local q = math.max(-1, math.min(1, (z - zc) / r)); return -math.sqrt(1 - q * q) * r end
    dibujo(F, c, v, u, -r * 1.6, X, zb, 20)
    local x1, z1, x2, z2 = r * cos(rad(c.t1)), zc + r * sin(rad(c.t1)), r * cos(rad(c.t2)), zb
    F:lin({ 0, zc, x1, z1 }, "fina"); F:lin({ 0, zc, x2, z2 }, "fina"); F:lin({ -r * 1.6, zb, 0, zb }, "muro"); F:niv(-r * 1.4, 0)
    F:txt(-r * 0.35, zc, "R " .. F.S(r) .. "  b " .. F.S(c.b) .. " " .. u.L, "gris", "c", 0, -26); F:txt(x1, z1, "θ1 " .. F.S(c.t1) .. "°", "gris", "c", 0, -10); F:txt(x2, z2, "θ2 " .. F.S(c.t2) .. "°", "gris", "c", 0, 12)
  end }

-- presion de un compartimento sobre la cota z del cuerpo: gas + capa superior + liquido, con el nivel ys sobre la referencia
local function comp(c, k, gw)
  return H.lado(c["y" .. k], c["p" .. k], gw, c["S" .. k], c["e" .. k], c["T" .. k])
end
local function campos_comp(k, nom, gas, capa)
  local t = { { id = "y" .. k, sim = "h" .. k, etq = nom .. ": nivel h" .. k, dim = "L", neg = true }, { id = "S" .. k, etq = nom .. ": S", dim = "S", def = 1, pos = true } }
  if gas then t[#t + 1] = { id = "p" .. k, sim = "pg" .. k, etq = nom .. ": gas pg" .. k, dim = "p", def = 0, neg = true } end
  if capa then t[#t + 1] = { id = "e" .. k, etq = nom .. ": capa sup. e", dim = "L", opc = true, min = 0, noinc = true }; t[#t + 1] = { id = "T" .. k, etq = nom .. ": S de esa capa", dim = "S", opc = true, pos = true, noinc = true, si = function(c) return c["e" .. k] and c["e" .. k] > 0 end } end
  return t
end
local function faltan_capas(c, R, n) for k = 1, n do if c["e" .. k] and c["e" .. k] > 0 and not c["T" .. k] then R:falta("Compartimento " .. k .. ": S de la capa superior"); return true end end end

L[4] = { id = "CU4", nom = "Prisma entre compartimentos", sub = "triángulo con tres fluidos distintos", ayuda = "El prisma ABC se apoya en el piso (AB) y su vértice C toca la pared que separa los dos lados. Los niveles se miden desde el piso. El de abajo es el nivel al que subiría su líquido en un tubo.",
  campos = junta({ { id = "B", sim = "AB", etq = "Base AB", dim = "L", pos = true }, { id = "H", etq = "Altura de C", dim = "L", pos = true }, { id = "xc", etq = "C desde A (medio si vacío)", dim = "L", opc = true, min = 0, noinc = true }, { id = "L", etq = "Largo del prisma L", dim = "L", pos = true } }, campos_comp(1, "Izq.", true, true), campos_comp(2, "Der.", true, true), campos_comp(3, "Abajo")),
  sal = { { id = "FV", etq = "Fuerza vertical (+ arriba)", dim = "F", neg = true }, { id = "FH", etq = "Fuerza horizontal (+ derecha)", dim = "F", neg = true } },
  ejemplos = { { nom = "Tres compartimentos", c = { B = 1.2, H = 0.8, L = 1, y1 = 2, S1 = 1, p1 = 5, e1 = 0.6, T1 = 0.82, y2 = 1.5, S2 = 1, y3 = 2.6, S3 = 1 } }, { nom = "Nivel inferior que lo levanta", c = { B = 1.2, H = 0.8, L = 1, y1 = 2, y2 = 1.5 }, inc = { "y3", "FV", 0 } } },
  calc = function(c, R, u)
    if faltan_capas(c, R, 2) then return end
    local xc = c.xc or c.B / 2
    if xc > c.B then return R:error("C debe quedar entre A y B") end
    if c.y1 < c.H or c.y2 < c.H then return R:error("Los niveles de los lados deben cubrir el vértice C") end
    local l1, l2 = comp(c, 1, u.gw), comp(c, 2, u.gw)
    local g3 = c.S3 * u.gw; local p3 = g3 * c.y3
    local function cara(l, w) -- fuerza por largo: integra p en la altura; horizontal dz, vertical dx = w/H dz
      local I, C = 0, H.cortes(0, c.H, H.cotas(l)); for i = 1, #C - 1 do I = I + H.gauss(function(z) return H.p(l, z) end, C[i], C[i + 1]) end
      return I * c.L, I * c.L * w / c.H
    end
    local h1, v1 = cara(l1, xc); local h2, v2 = cara(l2, c.B - xc); local v3 = p3 * c.B * c.L
    local FH, FV = h1 - h2, v3 - v1 - v2
    R:paso("Cara izquierda AC"); R:teo("En cada cara, FH = L·∫p·dz y FV = FH·(proyección horizontal/altura)."); R:sus("FH1 = " .. N(h1) .. " " .. u.F .. " hacia la derecha"); R:sus("FV1 = " .. N(h1) .. "·" .. N(xc) .. "/" .. N(c.H) .. " = " .. N(v1) .. " " .. u.F .. " hacia abajo")
    R:paso("Cara derecha BC"); R:sus("FH2 = " .. N(h2) .. " " .. u.F .. " hacia la izquierda"); R:sus("FV2 = " .. N(h2) .. "·" .. N(c.B - xc) .. "/" .. N(c.H) .. " = " .. N(v2) .. " " .. u.F .. " hacia abajo")
    R:paso("Base AB"); R:form("FV3 = γ3·h3·AB·L"); R:sus("FV3 = " .. N(g3) .. "·" .. N(c.y3) .. "·" .. N(c.B) .. "·" .. N(c.L) .. " = " .. N(v3) .. " " .. u.F .. " hacia arriba")
    R:paso("Fuerza neta"); R:form("FH = FH1 − FH2   FV = FV3 − FV1 − FV2"); R:sus("FH = " .. N(FH) .. " " .. u.F); R:sus("FV = " .. N(FV) .. " " .. u.F)
    local F = math.sqrt(FH ^ 2 + FV ^ 2)
    R:seccion("Fuerza neta"); R:dato("FV", FV, u.F, FV >= 0 and "hacia arriba" or "hacia abajo"); R:dato("FH", FH, u.F, FH >= 0 and "hacia la derecha" or "hacia la izquierda"); R:dato("F", F, u.F, "resultante"); if F > 0 then R:dato("α", math.deg(math.atan2(FV, FH)), "°") end
    R:seccion("Por cara"); R:tabla({ "cara", "FH", "FV" }, { { "AC", N(h1), N(-v1) }, { "BC", N(-h2), N(-v2) }, { "AB", "0", N(v3) } })
    R.v.FH, R.v.FV, R.v.xc, R.v.l1, R.v.l2 = FH, FV, xc, l1, l2; R.titular = "FV = " .. N(FV, 4) .. "   FH = " .. N(FH, 4) .. " " .. u.F
  end,
  fig = function(F, c, v, u)
    local w, xc = c.B * 1.3, v.xc
    F:rec(xc - w, -c.H * 0.8, xc + w, 0, F.liq(c.S3)); F:capas(v.l1, 0, xc - w, xc, 1, c.p1 ~= 0 and c.H * 0.6 or 0); F:capas(v.l2, 0, xc, xc + w, 1, c.p2 ~= 0 and c.H * 0.6 or 0)
    F:lin({ xc - w, 0, 0, 0 }, "muro"); F:lin({ c.B, 0, xc + w, 0 }, "muro"); F:lin({ xc, c.H, xc, math.max(c.y1, c.y2) * 1.1 }, "muro"); F:pol({ 0, 0, c.B, 0, xc, c.H }, "solido", true)
    F:niv(xc - w * 0.8, c.y1); F:niv(xc + w * 0.8, c.y2); F:cota(xc - w, 0, xc - w, c.y1, "h1 " .. F.S(c.y1) .. " " .. u.L, 9); F:cota(xc + w, 0, xc + w, c.y2, "h2 " .. F.S(c.y2) .. " " .. u.L, -9)
    F:txt(xc - w * 0.6, -c.H * 0.4, "h3 " .. F.S(c.y3) .. " " .. u.L); if v.FV ~= 0 then F:fl(xc, c.H * 0.35, v.FV > 0 and 90 or -90, "FV " .. F.S(v.FV), "rojo") end; if v.FH ~= 0 then F:fl(xc, c.H * 0.35, v.FH > 0 and 0 or 180, "FH " .. F.S(v.FH), "rojo") end
    F:cota(0, 0, c.B, 0, "AB " .. F.S(c.B) .. " " .. u.L, 9); F.uni = u.L
  end }

L[5] = { id = "CU5", nom = "Esfera entre compartimentos", sub = "cuatro fluidos, uno en cada cuarto", ayuda = "La esfera tapa el cruce de una pared y una losa. Los niveles se miden desde el centro. Los de abajo son los niveles a los que subiría su líquido en un tubo.",
  campos = junta({ { id = "r", sim = "R", etq = "Radio de la esfera R", dim = "L", pos = true } }, campos_comp(1, "Arriba izq.", true, true), campos_comp(2, "Arriba der.", true, true), campos_comp(3, "Abajo izq."), campos_comp(4, "Abajo der.")),
  sal = { { id = "FV", etq = "Fuerza vertical (+ arriba)", dim = "F", neg = true }, { id = "FH", etq = "Fuerza horizontal (+ derecha)", dim = "F", neg = true } },
  ejemplos = { { nom = "Esfera con cuatro líquidos", c = { r = 0.4, y1 = 1.2, S1 = 1, p1 = 4, y2 = 1.6, S2 = 1, e2 = 0.8, T2 = 0.8, y3 = 2, S3 = 1, y4 = 1.7, S4 = 0.8 } }, { nom = "Nivel que la deja en equilibrio", c = { r = 0.4, y1 = 1.2, y2 = 1.6, y4 = 1.7, S4 = 0.8 }, inc = { "y3", "FV", 0 } } },
  calc = function(c, R, u)
    if faltan_capas(c, R, 2) then return end
    if c.y1 < c.r or c.y2 < c.r then return R:error("Los niveles de arriba deben cubrir la esfera") end
    local r = c.r
    R:paso("Fuerza en cada cuarto de esfera"); R:teo("Horizontal: presión sobre medio círculo vertical, ∫p·√(R² − z²)·dz. Vertical: presión sobre medio círculo horizontal, π·∫p·z·dz.")
    local filas, FH, FV, S = {}, 0, 0, {}
    local nom = { "arriba izq.", "arriba der.", "abajo izq.", "abajo der." }
    for k = 1, 4 do
      local l = k <= 2 and comp(c, k, u.gw)
      if k > 2 then local g, y = c["S" .. k] * u.gw, c["y" .. k]; l = { zs = y, pg = 0, cap = { { 0, g } }, S = { c["S" .. k] } }; if y < 0 then return R:error("El nivel de " .. nom[k] .. " debe estar sobre el centro") end end
      local za, zb = k <= 2 and 0 or -r, k <= 2 and r or 0
      local C, h, v = H.cortes(za, zb, H.cotas(l)), 0, 0
      for i = 1, #C - 1 do
        local a, b = H.gauss(function(t) local z = r * sin(t); local p = H.p(l, z); return p * 2 * r * r * cos(t) ^ 2, pi * p * math.abs(z) * r * cos(t) end, math.asin(C[i] / r), math.asin(C[i + 1] / r))
        h = h + a; v = v + b
      end
      local sh, sv = (k == 1 or k == 3) and 1 or -1, k <= 2 and -1 or 1
      FH = FH + sh * h; FV = FV + sv * v; S[k] = l
      filas[k] = { nom[k], N(H.p(l, 0)), N(sh * h), N(sv * v) }
      R:sus(nom[k] .. ": FH = " .. N(sh * h) .. "   FV = " .. N(sv * v) .. " " .. u.F)
    end
    R:paso("Fuerza neta"); R:sus("FH = " .. N(FH) .. " " .. u.F); R:sus("FV = " .. N(FV) .. " " .. u.F)
    local F = math.sqrt(FH ^ 2 + FV ^ 2)
    R:seccion("Fuerza neta"); R:dato("FV", FV, u.F, FV >= 0 and "hacia arriba" or "hacia abajo"); R:dato("FH", FH, u.F, FH >= 0 and "hacia la derecha" or "hacia la izquierda"); R:dato("F", F, u.F, "resultante, pasa por el centro")
    R:seccion("Por cuarto de esfera"); R:tabla({ "", "p centro", "FH", "FV" }, filas)
    R.v.FH, R.v.FV, R.v.L = FH, FV, S; R.titular = "FV = " .. N(FV, 4) .. "   FH = " .. N(FH, 4) .. " " .. u.F
  end,
  fig = function(F, c, v, u)
    local r = c.r; local w = r * 3.2
    F:capas(v.L[1], 0, -w, 0, 1, c.p1 ~= 0 and r or 0); F:capas(v.L[2], 0, 0, w, 1, c.p2 ~= 0 and r or 0); F:rec(-w, -r * 1.8, 0, 0, F.liq(c.S3)); F:rec(0, -r * 1.8, w, 0, F.liq(c.S4))
    F:lin({ -w, 0, w, 0 }, "muro"); F:lin({ 0, -r * 1.8, 0, math.max(c.y1, c.y2) * 1.08 }, "muro"); F:pol(H.pts_arco(0, 0, r, 0, 2 * pi, 28), "solido", true)
    F:niv(-w * 0.8, c.y1); F:niv(w * 0.8, c.y2); F:cota(-w, 0, -w, c.y1, "h1 " .. F.S(c.y1) .. " " .. u.L, 9); F:cota(w, 0, w, c.y2, "h2 " .. F.S(c.y2) .. " " .. u.L, -9); F:txt(-w * 0.62, -r * 1.2, "h3 " .. F.S(c.y3) .. " " .. u.L); F:txt(w * 0.62, -r * 1.2, "h4 " .. F.S(c.y4) .. " " .. u.L)
    if v.FV ~= 0 then F:fl(0, 0, v.FV > 0 and 90 or -90, "FV " .. F.S(v.FV), "rojo") end; if v.FH ~= 0 then F:fl(0, 0, v.FH > 0 and 0 or 180, "FH " .. F.S(v.FH), "rojo") end; F.uni = u.L
  end }
return L
