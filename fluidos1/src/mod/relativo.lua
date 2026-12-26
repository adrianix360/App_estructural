-- mod/relativo.lua - Equilibrio relativo: aceleracion lineal y rotacion.
local U = require("core.unid")
local H = require("core.hidro")
local N = U.N
local L = {}
local pi = math.pi

L[1] = { id = "RE1", nom = "Tanque con aceleración", sub = "inclinación, derrame y fuerzas en las paredes", ayuda = "Tanque abierto que acelera hacia la derecha: el líquido sube en la pared trasera (izquierda). La aceleración vertical es positiva hacia arriba.",
  campos = { { id = "L", etq = "Largo del tanque L", dim = "L", pos = true }, { id = "H", etq = "Altura del tanque H", dim = "L", pos = true }, { id = "b", etq = "Ancho b", dim = "L", pos = true }, { id = "h", sim = "h0", etq = "Nivel en reposo h0", dim = "L", pos = true }, { id = "ax", etq = "Aceleración horizontal ax", dim = "a", min = 0 }, { id = "az", etq = "Aceleración vertical az", dim = "a", def = 0, neg = true, noinc = true }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true } },
  sal = { { id = "zt", etq = "Nivel atrás", dim = "L" }, { id = "Vd", etq = "Volumen derramado", dim = "V" }, { id = "F1", etq = "Fuerza en la pared trasera", dim = "F" } },
  ejemplos = { { nom = "Cisterna sin derrame", c = { L = 5, H = 2, b = 2.2, h = 1.4, ax = 1.8 } }, { nom = "Con derrame", c = { L = 5, H = 1.8, b = 2, h = 1.5, ax = 3.5 } }, { nom = "Aceleración que llega al borde", c = { L = 5, H = 2, b = 2.2, h = 1.4 }, inc = { "ax", "zt", 2 } } },
  calc = function(c, R, u)
    if c.h > c.H then return R:error("El nivel en reposo pasa la altura del tanque") end
    local ge = u.g + c.az
    if ge <= 0 then return R:error("Con esa aceleración vertical el líquido no pesa sobre el fondo") end
    local m = c.ax / ge; local dl = c.L * m
    local z1, z2, caso, lx = c.h + dl / 2, c.h - dl / 2, 1, c.L
    R:paso("Inclinación de la superficie"); R:form("tan β = ax/(g + az)"); R:sus("tan β = " .. N(c.ax) .. "/" .. N(ge) .. " = " .. N(m) .. "   β = " .. N(math.deg(math.atan(m))) .. "°")
    R:paso("Niveles"); R:teo("El volumen se conserva mientras no haya derrame; la superficie gira alrededor del centro."); R:form("z = h0 ± L·tan β/2"); R:sus("atrás " .. N(z1) .. "   adelante " .. N(z2) .. " " .. u.L)
    local Vol = c.L * c.h * c.b
    if z2 < 0 then z1 = math.sqrt(2 * c.L * c.h * m); z2 = 0; lx = z1 / m; caso = 2; R:teo("El fondo queda seco adelante: el líquido forma un triángulo de igual área."); R:form("z1 = √(2·L·h0·tan β)"); R:sus("z1 = " .. N(z1) .. " " .. u.L .. "   largo mojado = " .. N(lx) .. " " .. u.L) end
    local Vf = Vol
    if z1 > c.H + 1e-9 then
      z1 = c.H; z2 = c.H - dl; lx = c.L; caso = 3
      if z2 < 0 then z2 = 0; lx = c.H / m end
      Vf = (z1 + z2) / 2 * lx * c.b
      R:paso("Derrame"); R:teo("El líquido pasa el borde trasero: la superficie queda a la altura H atrás."); R:sus("adelante: " .. N(z2) .. " " .. u.L .. "   largo mojado = " .. N(lx) .. " " .. u.L); R:sus("Vd = " .. N(Vol) .. " − " .. N(Vf) .. " = " .. N(Vol - Vf) .. " " .. u.V)
    end
    local g = c.S * u.gw * ge / u.g
    local F1, F2, Fb = g * z1 ^ 2 / 2 * c.b, g * z2 ^ 2 / 2 * c.b, g * Vf
    R:paso("Fuerzas"); R:teo("La presión crece hacia abajo con γ' = γ·(g + az)/g."); R:form("F = γ'·z²·b/2   Ffondo = γ'·V"); R:sus("γ' = " .. N(g) .. " " .. u.gam); R:sus("atrás: F1 = " .. N(F1) .. " " .. u.F); R:sus("adelante: F2 = " .. N(F2) .. " " .. u.F); R:sus("fondo: Fb = " .. N(Fb) .. " " .. u.F); R:sus("F1 − F2 = " .. N(F1 - F2) .. " = masa·ax")
    R:seccion("Resultados"); R:dato("β", math.deg(math.atan(m)), "°", "inclinación de la superficie"); R:dato("z1", z1, u.L, "nivel atrás"); R:dato("z2", z2, u.L, "nivel adelante"); if lx < c.L - 1e-9 then R:dato("x", lx, u.L, "largo mojado del fondo") end; R:dato("Vd", Vol - Vf, u.V, "volumen derramado"); R:dato("F1", F1, u.F, "pared trasera, a z1/3"); R:dato("F2", F2, u.F, "pared delantera, a z2/3"); R:dato("Fb", Fb, u.F, "fondo"); R:dato("pmax", g * z1, u.p, "esquina trasera")
    R:dato("ax lím", (c.h >= c.H / 2 and 2 * (c.H - c.h) / c.L or c.H ^ 2 / (2 * c.L * c.h)) * ge, u.ac, "aceleración sin derrame")
    R:revisar(caso ~= 3, caso == 3 and "Se derrama " .. N((Vol - Vf) / Vol * 100, 3) .. " % del líquido" or "No hay derrame")
    R.v.zt, R.v.Vd, R.v.F1, R.v.z2, R.v.lx, R.v.F2, R.v.Fb, R.v.be = z1, Vol - Vf, F1, z2, lx, F2, Fb, math.deg(math.atan(m)); R.titular = "β = " .. N(R.v.be, 4) .. "°   atrás " .. N(z1, 4) .. "   adelante " .. N(z2, 4) .. " " .. u.L
  end,
  fig = function(F, c, v, u)
    local p = { 0, 0, v.lx, 0 }; if v.z2 > 0 then p[5] = c.L; p[6] = v.z2 end; p[#p + 1] = 0; p[#p + 1] = v.zt
    F:pol(p, F.liq(c.S)); F:lin({ 0, v.zt, v.lx, v.z2 }, "azul"); F:lin({ 0, c.h, c.L, c.h }, "raya"); F:lin({ 0, c.H, 0, 0, c.L, 0, c.L, c.H }, "muro")
    F:fl(0, v.zt / 3, 180, "F1 " .. F.S(v.F1), "rojo", false, 24); if v.z2 > 0 then F:fl(c.L, v.z2 / 3, 0, "F2 " .. F.S(v.F2), "rojo", false, 24) end; F:fl(c.L * 0.45, 0, -90, "Fb " .. F.S(v.Fb) .. " " .. u.F, "rojo", false, 26); F:fl(c.L * 0.42, c.H, 0, "ax " .. F.S(c.ax) .. " " .. u.ac, "azul"); F:cota(c.L, 0, c.L, c.H, "H " .. F.S(c.H) .. " " .. u.L, -10)
    F:txt(c.L * 0.6, c.h, "h0 " .. F.S(c.h) .. "  β " .. F.S(v.be) .. "°", "gris", "c", 0, -8); F:txt(c.L * 0.8, 0, "L " .. F.S(c.L) .. " " .. u.L, "gris", "c", 0, 12); F.uni = u.L; F.ml = 66; F.mr = 60; F.mb = 36; F.mt = 28
  end }

L[2] = { id = "RE2", nom = "Cilindro en rotación", sub = "paraboloide, derrame, fondo seco y fuerzas",
  campos = { { id = "D", etq = "Diámetro D", dim = "L", pos = true }, { id = "H", etq = "Altura H", dim = "L", pos = true }, { id = "h", sim = "h0", etq = "Nivel en reposo h0", dim = "L", pos = true }, { id = "w", sim = "ω", etq = "Velocidad de giro ω", dim = "w", pos = true }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true } },
  sal = { { id = "ze", etq = "Nivel en el eje", dim = "L", neg = true }, { id = "zp", etq = "Nivel en la pared", dim = "L" }, { id = "Vd", etq = "Volumen derramado", dim = "V", ud = "L" } },
  ejemplos = { { nom = "Sin derrame", c = { D = 0.8, H = 1.5, h = 1, w = 70 } }, { nom = "Con derrame", c = { D = 0.6, H = 1, h = 0.8, w = 140 } }, { nom = "Fondo seco en el centro", c = { D = 0.6, H = 2, h = 0.5, w = 160 } }, { nom = "Giro que descubre el fondo", c = { D = 0.6, H = 2, h = 0.5 }, inc = { "w", "ze", 0 } } },
  calc = function(c, R, u)
    if c.h > c.H then return R:error("El nivel en reposo pasa la altura del cilindro") end
    local r = c.D / 2; local k = c.w ^ 2 / (2 * u.g); local dz = k * r * r
    R:paso("Altura del paraboloide"); R:form("Δz = ω²·R²/(2·g)"); R:sus("Δz = " .. N(c.w) .. "²·" .. N(r) .. "²/(2·" .. N(u.g) .. ") = " .. N(dz) .. " " .. u.L)
    local ze, zp, r0, V0, derr = c.h - dz / 2, c.h + dz / 2, 0, pi * r * r * c.h, false
    R:paso("Niveles"); R:teo("El volumen del paraboloide es la mitad del cilindro que lo contiene: el eje baja lo mismo que sube la pared."); R:sus("eje: " .. N(ze) .. "   pared: " .. N(zp) .. " " .. u.L)
    local V = V0
    if ze < 0 then
      -- V = π·k·(R² − r0²)²/2
      local q = math.sqrt(2 * V0 / (pi * k)); r0 = math.sqrt(math.max(0, r * r - q)); zp = k * q; ze = -k * r0 * r0
      R:teo("El vértice queda bajo el fondo: el centro está seco hasta el radio r0."); R:form("V = π·ω²·(R² − r0²)²/(4·g)"); R:sus("r0 = " .. N(r0) .. " " .. u.L .. "   pared: " .. N(zp) .. " " .. u.L)
    end
    if zp > c.H + 1e-9 then
      derr = true; zp = c.H; ze = c.H - dz; r0 = 0
      if ze < 0 then r0 = math.sqrt(r * r - c.H / k); V = pi * k * (r * r - r0 * r0) ^ 2 / 2 else V = pi * r * r * (c.H - dz / 2) end
      R:paso("Derrame"); R:teo("La pared no alcanza: el líquido queda hasta el borde."); R:sus("eje: " .. N(ze) .. " " .. u.L .. (r0 > 0 and "   radio seco r0 = " .. N(r0) .. " " .. u.L or "")); R:sus("Vd = " .. N(V0) .. " − " .. N(V) .. " = " .. N(V0 - V) .. " " .. u.V)
    end
    local g = c.S * u.gw; local Fb = g * V; local Fp = g * zp ^ 2 / 2 * pi * c.D
    R:paso("Presiones y fuerzas"); R:form("p(r) = γ·(z eje + ω²·r²/(2·g))"); R:sus("p en la esquina = " .. N(g) .. "·" .. N(zp) .. " = " .. N(g * zp) .. " " .. u.p); R:sus("Ffondo = γ·V = " .. N(Fb) .. " " .. u.F)
    R:seccion("Resultados"); R:dato("Δz", dz, u.L, "altura del paraboloide"); R:dato("z eje", ze, u.L, ze < 0 and "bajo el fondo (centro seco)" or "sobre el fondo"); R:dato("z pared", zp, u.L); if r0 > 0 then R:dato("r0", r0, u.L, "radio del fondo seco") end; R:dato("Vd", V0 - V, u.V, "volumen derramado"); R:dato("p centro", math.max(0, g * ze), u.p, "fondo, en el eje"); R:dato("p borde", g * zp, u.p, "fondo, junto a la pared"); R:dato("F fondo", Fb, u.F); R:dato("F pared", Fp, u.F, "empuje total alrededor")
    if c.h >= c.H / 2 then R:dato("ω lím", math.sqrt(4 * u.g * (c.H - c.h)) / r * 30 / pi, "rpm", "giro sin derrame") else R:dato("ω lím", math.sqrt(2 * u.g * c.H / (2 * (c.h / c.H) * r * r)) * 30 / pi, "rpm", "giro sin derrame") end
    R:revisar(not derr, derr and "Se derrama " .. N((V0 - V) / V0 * 100, 3) .. " % del líquido" or "No hay derrame"); R:revisar(r0 == 0, r0 > 0 and "El centro del fondo queda seco" or "El fondo queda cubierto")
    R.v.ze, R.v.zp, R.v.Vd, R.v.k, R.v.r0, R.v.Fb = ze, zp, V0 - V, k, r0, Fb; R.titular = "eje " .. N(ze, 4) .. "   pared " .. N(zp, 4) .. " " .. u.L .. (derr and "   derrame " .. N(V0 - V, 4) .. " " .. u.V or "")
    if U.mudo then return end
    local P = {}; for i = 0, 40 do local x = r * i / 40; P[#P + 1] = x; P[#P + 1] = math.max(0, g * (ze + k * x * x)) end
    R.graf[1] = { nom = "Presión en el fondo", x = { min = 0, max = r, tit = "r (" .. u.L .. ")" }, y = { min = 0, max = g * zp * 1.08, tit = "p (" .. u.p .. ")" }, series = { { pts = P, col = "azul", nom = "p en el fondo" } }, lee = { "r", u.L, "p", u.p } }
  end,
  fig = function(F, c, v, u)
    local r = c.D / 2; local p, s = {}, {}
    local function lado(sg) local q = {}; for i = 0, 14 do local x = v.r0 + (r - v.r0) * i / 14; q[#q + 1] = sg * x; q[#q + 1] = math.max(0, v.ze + v.k * x * x) end; return q end
    for _, sg in ipairs({ -1, 1 }) do local q = lado(sg); F:lin(q, "azul"); q[#q + 1] = sg * r; q[#q + 1] = 0; q[#q + 1] = sg * v.r0; q[#q + 1] = 0; F:pol(q, F.liq(c.S)) end
    F:lin({ -r, c.H, -r, 0, r, 0, r, c.H }, "muro"); F:lin({ -r, c.h, r, c.h }, "raya"); F:lin({ 0, 0, 0, c.H * 1.08 }, "raya"); F:giro(0, c.H * 1.08, F.S(c.w * 30 / pi) .. " rpm")
    F:cota(-r, 0, -r, v.zp, F.S(v.zp) .. " " .. u.L, 10); F:cota(r, 0, r, c.H, "H " .. F.S(c.H) .. " " .. u.L, -10); F:txt(r, c.h, "h0 " .. F.S(c.h), "gris", "i", 15, 14); if v.ze > 0 then F:pt(0, v.ze, F.S(v.ze)) end; F:fl(0, 0, -90, "Ffondo " .. F.S(v.Fb) .. " " .. u.F, "rojo", false, 26); F:txt(-r, 0, "D " .. F.S(c.D) .. " " .. u.L, "gris", "d", -4, 10); F.uni = u.L; F.mb = 36
  end }
return L
