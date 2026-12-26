-- mod/propied.lua - Propiedades de los fluidos: densidad, viscosidad, capilaridad y compresibilidad.
local U = require("core.unid")
local N = U.N
local L = {}
local pi, sin, cos, rad = math.pi, math.sin, math.cos, math.rad
local function op(n, k) return function(c) return c[k or "op"] == n end end
local function nop(n, k) return function(c) return c[k or "op"] ~= n end end
local VISC = { "n", "tec", "ing" }

L[1] = { id = "PR1", nom = "Propiedades del fluido", sub = "ρ, γ, S, μ y ν en todas las unidades", sis = { "n", "kn", "tec", "ing" },
  ayuda = "La densidad se puede escribir como S, kg/m³, kN/m³ o lb/pie³: en ese dato pulse U y elija la unidad.",
  campos = { { id = "op", etq = "Se conoce", tipo = "opcion", ops = { "Densidad (S, ρ o γ)", "Peso y volumen" } },
    { id = "S", etq = "Densidad relativa S", dim = "S", pos = true, si = op(1) },
    { id = "W", etq = "Peso W", dim = "F", pos = true, si = op(2) }, { id = "V", etq = "Volumen V", dim = "V", ud = "L", pos = true, si = op(2) },
    { id = "vi", etq = "Viscosidad", tipo = "opcion", ops = { "No se usa", "Dinámica μ", "Cinemática ν" } },
    { id = "mu", sim = "μ", etq = "Viscosidad dinámica μ", dim = "mu", pos = true, si = op(2, "vi") }, { id = "nu", sim = "ν", etq = "Viscosidad cinemática ν", dim = "nu", pos = true, si = op(3, "vi") } },
  sal = { { id = "S", etq = "S", dim = "S" }, { id = "gam", sim = "γ", etq = "Peso específico γ", dim = "gam" }, { id = "mu", sim = "μ", etq = "Viscosidad μ", dim = "mu", si = nop(1, "vi") }, { id = "nu", sim = "ν", etq = "Viscosidad ν", dim = "nu", si = nop(1, "vi") } },
  ejemplos = { { nom = "Aceite SAE 30", c = { op = 1, S = 0.89, vi = 2, mu = 0.29 } }, { nom = "Recipiente pesado", c = { op = 2, W = 46.6, V = 5, vi = 3, nu = 8.5e-5 } } },
  calc = function(c, R, u)
    local S, g
    R:paso("Peso específico y densidad")
    if c.op == 1 then S = c.S; g = S * u.gw; R:form("γ = S·γagua"); R:sus("γ = " .. N(S) .. "·" .. N(u.gw) .. " = " .. N(g) .. " " .. u.gam)
    else g = c.W / c.V; S = g / u.gw; R:form("γ = W/V   S = γ/γagua"); R:sus("γ = " .. N(c.W) .. "/" .. N(c.V) .. " = " .. N(g) .. " " .. u.gam); R:sus("S = " .. N(g) .. "/" .. N(u.gw) .. " = " .. N(S)) end
    local r = S * 1000
    R:form("ρ = S·ρagua"); R:sus("ρ = " .. N(S) .. "·1000 = " .. N(r) .. " kg/m³")
    R:seccion("Densidad"); R:dato("S", S, "", "densidad relativa"); R:dato("ρ", r, "kg/m³", "densidad"); R:dato("ρ", S * 1.94, "slug/pie³")
    for _, q in ipairs({ "kN/m³", "kgf/m³", "lb/pie³" }) do R:dato("γ", q == "kN/m³" and S * U.g0 or q == "kgf/m³" and r or S * 62.4, q, q == "kN/m³" and "peso específico" or nil) end
    R:dato("v", 1 / r, "m³/kg", "volumen específico")
    R.v.S, R.v.gam = S, g
    R.titular = "S = " .. N(S, 4) .. "   γ = " .. N(g, 4) .. " " .. u.gam
    if c.vi > 1 then
      local rho = g / u.g
      local mu = c.vi == 2 and c.mu or c.nu * rho; local nu = mu / rho
      R:paso("Viscosidad"); R:teo("ν es la viscosidad dinámica dividida entre la densidad ρ = γ/g.")
      if c.vi == 2 then R:form("ν = μ·g/γ"); R:sus("ν = " .. N(mu) .. "·" .. N(u.g) .. "/" .. N(g) .. " = " .. N(nu) .. " " .. u.nu)
      else R:form("μ = ν·γ/g"); R:sus("μ = " .. N(nu) .. "·" .. N(g) .. "/" .. N(u.g) .. " = " .. N(mu) .. " " .. u.mu) end
      R:seccion("Viscosidad dinámica"); for i, q in ipairs({ "Pa·s", "cP", "P", "kgf·s/m²", "lb·s/pie²" }) do R:dato(i == 1 and "μ" or "", u.a(mu, "mu", q), q) end
      R:seccion("Viscosidad cinemática"); for i, q in ipairs({ "m²/s", "cSt", "St", "pie²/s" }) do R:dato(i == 1 and "ν" or "", u.a(nu, "nu", q), q) end
      R.v.mu, R.v.nu = mu, nu
      R.titular = R.titular .. "   μ = " .. N(u.a(mu, "mu", "cP"), 4) .. " cP"
    end
  end }

L[2] = { id = "PR2", nom = "Esfuerzo cortante y perfil", sub = "ley de Newton con perfil lineal o parabólico", sis = VISC,
  campos = { { id = "op", etq = "Perfil u(y)", tipo = "opcion", ops = { "Lineal (película)", "Parabólico, umax en y = h", "Parabólico entre dos placas" } },
    { id = "mu", sim = "μ", etq = "Viscosidad μ", dim = "mu", pos = true }, { id = "um", sim = "umax", etq = "Velocidad máxima umax", dim = "vel", pos = true }, { id = "h", etq = "Espesor h", dim = "L", ud = "mm", pos = true },
    { id = "y", etq = "Punto a calcular, y", dim = "L", ud = "mm", def = 0, min = 0 }, { id = "A", etq = "Área de la pared A", dim = "A", pos = true, opc = true, noinc = true } },
  sal = { { id = "tau", sim = "τ", etq = "Esfuerzo τ en y", dim = "p", ud = "Pa" } },
  ejemplos = { { nom = "Canal con perfil parabólico", c = { op = 2, mu = 0.0012, um = 1.4, h = 120, y = 30, A = 2 } }, { nom = "Película delgada", c = { op = 1, mu = 0.25, um = 0.6, h = 1.5 } }, { nom = "Flujo entre dos placas", c = { op = 3, mu = 0.38, um = 2, h = 10, y = 2 } } },
  calc = function(c, R, u)
    if c.y > c.h then return R:error("El punto y debe estar entre 0 y h") end
    local h, um = c.h, c.um
    local function vel(y) return c.op == 1 and um * y / h or c.op == 2 and um * (2 * y / h - y * y / h / h) or 4 * um * (y / h - y * y / h / h) end
    local function du(y) return c.op == 1 and um / h or c.op == 2 and 2 * um / h * (1 - y / h) or 4 * um / h * (1 - 2 * y / h) end
    local t0, ty = c.mu * du(0), c.mu * du(c.y)
    R:paso("Gradiente de velocidad"); R:form(({ "du/dy = umax/h", "du/dy = 2·umax/h·(1 − y/h)", "du/dy = 4·umax/h·(1 − 2·y/h)" })[c.op])
    R:sus("en y = 0: du/dy = " .. N(du(0)) .. " 1/s"); R:sus("en y = " .. N(c.y) .. ": du/dy = " .. N(du(c.y)) .. " 1/s")
    R:paso("Esfuerzo cortante"); R:form("τ = μ·du/dy"); R:sus("τ0 = " .. N(c.mu) .. "·" .. N(du(0)) .. " = " .. N(t0) .. " " .. u.p); R:sus("τ = " .. N(c.mu) .. "·" .. N(du(c.y)) .. " = " .. N(ty) .. " " .. u.p)
    R:seccion("Resultados"); R:dato("τ0", t0, u.p, "en la pared"); R:dato("τ", ty, u.p, "en y"); R:dato("u", vel(c.y), u.vel, "velocidad en y")
    if c.A then R:dato("F", t0 * c.A, u.F, "arrastre en la pared, τ0·A"); R:sus("F = " .. N(t0) .. "·" .. N(c.A) .. " = " .. N(t0 * c.A) .. " " .. u.F) end
    R.v.tau, R.v.vel = ty, vel; R.titular = "τ pared = " .. N(t0, 4) .. " " .. u.p .. "   τ(y) = " .. N(ty, 4) .. " " .. u.p
    if U.mudo then return end
    local a, b = {}, {}
    for i = 0, 40 do local y = h * i / 40; a[#a + 1] = c.mu * du(y); a[#a + 1] = y; b[#b + 1] = vel(y); b[#b + 1] = y end
    R.graf[1] = { nom = "Esfuerzo cortante", x = { min = math.min(0, c.mu * du(h)), max = t0 * 1.05, tit = "τ (" .. u.p .. ")" }, y = { min = 0, max = h, tit = "y (" .. u.L .. ")" }, series = { { pts = a, col = "rojo", nom = "τ" } }, lee = { "τ", u.p, "y", u.L } }
    R.graf[2] = { nom = "Velocidad", x = { min = 0, max = um * 1.05, tit = "u (" .. u.vel .. ")" }, y = { min = 0, max = h, tit = "y (" .. u.L .. ")" }, series = { { pts = b, col = "azul", nom = "u" } }, lee = { "u", u.vel, "y", u.L } }
  end,
  fig = function(F, c, v, u)
    F:rec(0, 0, 3, 1.4, "aceite"); F:lin({ -0.1, 0, 3.1, 0 }, "muro")
    local z = 1.4
    if c.op ~= 2 then F:lin({ -0.1, z, 3.1, z }, "muro") end
    local p = {}
    for i = 0, 20 do local y = c.h * i / 20; p[#p + 1] = 0.6 + 1.8 * v.vel(y) / c.um; p[#p + 1] = z * i / 20 end
    F:lin({ 0.6, 0, 0.6, z }, "fina"); F:lin(p, "azul")
    for i = 1, 4 do local y = c.h * i / 5; F:lin({ 0.6, z * i / 5, 0.6 + 1.8 * v.vel(y) / c.um, z * i / 5 }, "azul") end
    F:cota(3, 0, 3, z, "h " .. F.S(c.h) .. " " .. u.L, -10); F:txt(1.6, z, "umax " .. F.S(c.um) .. " " .. u.vel, "azul", "c", 0, -9); F:txt(1.5, 0, "μ " .. F.S(c.mu) .. " " .. u.mu, "gris", "c", 0, 12)
    F:lin({ 0.4, z * c.y / c.h, 0.6, z * c.y / c.h }, "naranja"); F:txt(0.4, z * c.y / c.h, "y", "naranja", "d")
  end }

L[3] = { id = "PR3", nom = "Placa sobre película", sub = "horizontal, inclinada o entre dos películas", sis = VISC,
  campos = { { id = "op", etq = "Caso", tipo = "opcion", ops = { "Placa horizontal con fuerza F", "Desliza por su peso", "Placa entre dos películas" } },
    { id = "A", etq = "Área de contacto A", dim = "A", pos = true }, { id = "mu", sim = "μ", etq = "Viscosidad μ", dim = "mu", pos = true }, { id = "e", etq = "Espesor de película e", dim = "L", ud = "mm", pos = true },
    { id = "mu2", sim = "μ2", etq = "Viscosidad inferior μ2", dim = "mu", pos = true, si = op(3) }, { id = "e2", etq = "Espesor inferior e2", dim = "L", ud = "mm", pos = true, si = op(3) },
    { id = "th", sim = "θ", etq = "Inclinación θ", dim = "ang", min = 0.1, max = 90, si = op(2) }, { id = "W", etq = "Peso W", dim = "F", pos = true, si = op(2) },
    { id = "V", etq = "Velocidad V", dim = "vel", pos = true, si = nop(2) } },
  sal = { { id = "F", etq = "Fuerza F", dim = "F", si = nop(2) }, { id = "V", etq = "Velocidad V", dim = "vel", si = op(2) } },
  ejemplos = { { nom = "Bloque que baja por un plano", c = { op = 2, A = 0.15, mu = 0.21, e = 0.3, th = 25, W = 180 } }, { nom = "Fuerza para arrastrar una placa", c = { op = 1, A = 0.4, mu = 0.1, e = 0.8, V = 0.5 } }, { nom = "Placa entre dos aceites", c = { op = 3, A = 0.25, mu = 0.12, e = 2, mu2 = 0.35, e2 = 5, V = 0.4 } },
    { nom = "Hallar μ con la velocidad", c = { op = 2, A = 0.15, e = 0.3, th = 25, W = 180 }, inc = { "mu", "V", 1.2 } } },
  calc = function(c, R, u)
    local V, F, t = c.V
    if c.op == 2 then
      F = c.W * sin(rad(c.th)); V = F * c.e / (c.mu * c.A); t = F / c.A
      R:paso("Equilibrio a velocidad constante"); R:teo("Al deslizar sin acelerar, la componente del peso a lo largo del plano iguala al arrastre viscoso."); R:form("W·sen θ = τ·A"); R:sus("τ·A = " .. N(c.W) .. "·sen " .. N(c.th) .. "° = " .. N(F) .. " " .. u.F); R:sus("τ = " .. N(F) .. "/" .. N(c.A) .. " = " .. N(t) .. " " .. u.p)
      R:paso("Velocidad"); R:form("τ = μ·V/e   V = τ·e/μ"); R:sus("V = " .. N(t) .. "·" .. N(c.e) .. "/" .. N(c.mu) .. " = " .. N(V) .. " " .. u.vel)
      R:seccion("Resultados"); R:dato("V", V, u.vel, "velocidad de deslizamiento"); R:dato("τ", t, u.p, "esfuerzo cortante"); R:dato("τ·A", F, u.F, "arrastre"); R:dato("N", c.W * cos(rad(c.th)), u.F, "fuerza normal")
      R.titular = "V = " .. N(V, 4) .. " " .. u.vel
    else
      t = c.mu * V / c.e; local F1 = t * c.A; F = F1
      R:paso("Esfuerzo cortante"); R:form("τ = μ·V/e"); R:sus("τ = " .. N(c.mu) .. "·" .. N(V) .. "/" .. N(c.e) .. " = " .. N(t) .. " " .. u.p)
      R:seccion("Resultados"); R:dato("τ", t, u.p, c.op == 3 and "arriba" or "esfuerzo cortante")
      if c.op == 3 then
        local t2 = c.mu2 * V / c.e2; F = (t + t2) * c.A
        R:sus("τ2 = " .. N(c.mu2) .. "·" .. N(V) .. "/" .. N(c.e2) .. " = " .. N(t2) .. " " .. u.p); R:dato("τ2", t2, u.p, "abajo")
        R:paso("Fuerza"); R:form("F = (τ + τ2)·A"); R:sus("F = (" .. N(t) .. " + " .. N(t2) .. ")·" .. N(c.A) .. " = " .. N(F) .. " " .. u.F)
      else R:paso("Fuerza"); R:form("F = τ·A"); R:sus("F = " .. N(t) .. "·" .. N(c.A) .. " = " .. N(F) .. " " .. u.F) end
      R:dato("F", F, u.F, "fuerza para mover la placa"); R:dato("P", F * V, u.pot, "potencia, F·V")
      R.titular = "F = " .. N(F, 4) .. " " .. u.F
    end
    R.v.F, R.v.V = F, V
  end,
  fig = function(F, c, v, u)
    local S = F.S
    F.mt = 44
    if c.op == 2 then
      local a = -rad(math.min(c.th, 60)); local ca, sa = cos(a), sin(a)
      local function P(x, y) return x * ca - y * sa, x * sa + y * ca end
      local function caja(x1, y1, x2, y2, e, b) local p = {}; for _, q in ipairs({ { x1, y1 }, { x2, y1 }, { x2, y2 }, { x1, y2 } }) do local x, y = P(q[1], q[2]); p[#p + 1] = x; p[#p + 1] = y end; F:pol(p, e, b) end
      caja(-3, -0.8, 3, -0.4, "suelo"); caja(-3, -0.4, 3, 0, "aceite"); caja(-1.2, 0, 1.2, 0.9, "solido", true)
      local gx, gy = P(0, 0.45); F:fl(gx, gy, -90, "W " .. S(c.W) .. " " .. u.F, "rojo"); local x, y = P(-1.2, 0.1); F:fl(x, y, 180 - math.min(c.th, 60), "τ·A " .. S(v.F) .. " " .. u.F, "rojo")
      x, y = P(1.2, 0.45); F:fl(x, y, -math.min(c.th, 60), "V " .. S(v.V) .. " " .. u.vel, "azul"); x, y = P(-2.4, -0.8); F:txt(x, y, "θ " .. S(c.th) .. "°   μ " .. S(c.mu) .. " " .. u.mu, "gris", "c", 10, 26)
      x, y = P(2.6, -0.2); F:txt(x, y, "e", "negro")
    else
      local z = c.op == 3 and 0 or -0.8
      if c.op == 3 then F:rec(0, 1.2, 5, 1.9, "aceite"); F:lin({ 0, 1.9, 5, 1.9 }, "muro") end
      F:rec(0, z, 5, 0.8, c.op == 3 and "denso" or "aceite"); F:lin({ 0, z, 5, z }, "muro"); F:rec(1, 0.8, 4, 1.2, "solido", true)
      F:fl(4, 1, 0, "F " .. S(v.F) .. " " .. u.F, "rojo"); F:txt(2.5, 1, "V " .. S(c.V) .. " " .. u.vel, "azul")
      if c.op == 3 then F:txt(2.5, 1.55, "μ " .. S(c.mu) .. "  e " .. S(c.e) .. " " .. u.L); F:txt(2.5, 0.4, "μ2 " .. S(c.mu2) .. "  e2 " .. S(c.e2) .. " " .. u.L) else F:txt(2.5, 0, "μ " .. S(c.mu) .. " " .. u.mu .. "  e " .. S(c.e) .. " " .. u.L) end
    end
  end }

L[4] = { id = "PR4", nom = "Eje en cojinete", sub = "par y potencia al girar, o fuerza al deslizar", sis = VISC,
  campos = { { id = "op", etq = "Movimiento", tipo = "opcion", ops = { "Giro", "Deslizamiento a lo largo" } }, { id = "D", etq = "Diámetro del eje D", dim = "L", ud = "mm", pos = true }, { id = "L", etq = "Longitud del cojinete L", dim = "L", ud = "mm", pos = true },
    { id = "e", etq = "Holgura radial e", dim = "L", ud = "mm", pos = true }, { id = "mu", sim = "μ", etq = "Viscosidad μ", dim = "mu", pos = true }, { id = "w", sim = "ω", etq = "Velocidad de giro ω", dim = "w", pos = true, si = op(1) }, { id = "V", etq = "Velocidad V", dim = "vel", pos = true, si = op(2) } },
  sal = { { id = "T", etq = "Par T", dim = "par", si = op(1) }, { id = "P", etq = "Potencia P", dim = "pot" }, { id = "F", etq = "Fuerza F", dim = "F" } },
  ejemplos = { { nom = "Eje de 60 mm a 1200 rpm", c = { op = 1, D = 60, L = 120, e = 0.08, mu = 0.06, w = 1200 } }, { nom = "Émbolo que desliza", c = { op = 2, D = 80, L = 150, e = 0.1, mu = 0.2, V = 0.7 } }, { nom = "Hallar la holgura", c = { op = 1, D = 60, L = 120, mu = 0.06, w = 1200 }, inc = { "e", "P", 180 } } },
  calc = function(c, R, u)
    local V = c.V
    local A = pi * c.D * c.L
    if c.op == 1 then V = c.w * c.D / 2; R:paso("Velocidad en la superficie"); R:form("V = ω·D/2"); R:sus("V = " .. N(c.w) .. "·" .. N(c.D) .. "/2 = " .. N(V) .. " " .. u.vel) end
    local t = c.mu * V / c.e; local F = t * A
    R:paso("Arrastre viscoso"); R:form("τ = μ·V/e   A = π·D·L   F = τ·A"); R:sus("τ = " .. N(c.mu) .. "·" .. N(V) .. "/" .. N(c.e) .. " = " .. N(t) .. " " .. u.p); R:sus("A = π·" .. N(c.D) .. "·" .. N(c.L) .. " = " .. N(A) .. " " .. u.A); R:sus("F = " .. N(t) .. "·" .. N(A) .. " = " .. N(F) .. " " .. u.F)
    local P = F * V
    R:seccion("Resultados"); R:dato("V", V, u.vel, "en la superficie del eje"); R:dato("τ", t, u.p, "esfuerzo cortante"); R:dato("F", F, u.F, "arrastre")
    R:paso(c.op == 1 and "Par y potencia" or "Potencia")
    if c.op == 1 then local T = F * c.D / 2; R.v.T = T; R:form("T = F·D/2   P = T·ω"); R:sus("T = " .. N(F) .. "·" .. N(c.D) .. "/2 = " .. N(T) .. " " .. u.par); R:sus("P = " .. N(T) .. "·" .. N(c.w) .. " = " .. N(P) .. " " .. u.pot); R:dato("T", T, u.par, "par resistente"); R.titular = "T = " .. N(T, 4) .. " " .. u.par .. "   P = " .. N(P, 4) .. " " .. u.pot
    else R:form("P = F·V"); R:sus("P = " .. N(F) .. "·" .. N(V) .. " = " .. N(P) .. " " .. u.pot); R.titular = "F = " .. N(F, 4) .. " " .. u.F .. "   P = " .. N(P, 4) .. " " .. u.pot end
    R:dato("P", P, u.pot, "potencia perdida"); R:dato("", u.a(P, "pot", "HP"), "HP")
    R.v.F, R.v.P = F, P
  end,
  fig = function(F, c, v, u)
    local S = F.S
    local d, l = c.D / 2, c.L
    local e, g = d * 0.12, d * 0.4
    F:rec(0, d, l, d + e, "aceite"); F:rec(0, -d - e, l, -d, "aceite"); F:rec(0, d + e, l, d + e + g, "solido", true); F:rec(0, -d - e - g, l, -d - e, "solido", true)
    F:rec(-l * 0.25, -d, l * 1.25, d, "blanco", true); F:lin({ -l * 0.3, 0, l * 1.3, 0 }, "raya")
    F:cota(0, -d - e - g, l, -d - e - g, "L " .. S(l) .. " " .. u.L, -9); F:cota(-l * 0.25, -d, -l * 0.25, d, "D " .. S(c.D) .. " " .. u.L, 10); F:txt(l / 2, d + e + g, "e " .. S(c.e) .. " " .. u.L, "negro", "c", 0, -9); F.mb = 36
    if c.op == 1 then F:giro(l * 1.12, 0, S(c.w * 30 / pi) .. " rpm") else F:fl(l * 1.25, 0, 0, "V " .. S(c.V) .. " " .. u.vel, "azul") end
    F:txt(l / 2, d * 0.45, "μ " .. S(c.mu) .. " " .. u.mu, "gris"); F.uni = u.L
  end }

L[5] = { id = "PR5", nom = "Viscosímetros", sub = "cilindros, disco, cono en vaso cónico, cono y placa", sis = VISC,
  campos = { { id = "op", etq = "Tipo", tipo = "opcion", ops = { "Cilindros concéntricos", "Disco giratorio", "Cono en vaso cónico", "Cono y placa" } },
    { id = "R", etq = "Radio que gira R", dim = "L", ud = "cm", pos = true }, { id = "H", etq = "Altura mojada H", dim = "L", ud = "cm", pos = true, si = op(1) }, { id = "e", etq = "Holgura e", dim = "L", ud = "mm", pos = true, si = nop(4) },
    { id = "fo", etq = "Fondo", tipo = "opcion", ops = { "No se considera", "Con holgura a" }, si = op(1) }, { id = "a", etq = "Holgura del fondo a", dim = "L", ud = "mm", pos = true, si = function(c) return c.op == 1 and c.fo == 2 end },
    { id = "ca", etq = "Caras mojadas", tipo = "opcion", ops = { "Una", "Dos" }, si = op(2) }, { id = "g", sim = "L", etq = "Generatriz del cono L", dim = "L", ud = "cm", pos = true, si = op(3) }, { id = "fi", sim = "φ", etq = "Ángulo cono y placa φ", dim = "ang", min = 0.05, max = 15, si = op(4) },
    { id = "w", sim = "ω", etq = "Velocidad de giro ω", dim = "w", pos = true }, { id = "T", etq = "Par medido T", dim = "par", pos = true } },
  sal = { { id = "mu", sim = "μ", etq = "Viscosidad μ", dim = "mu" }, { id = "P", etq = "Potencia P", dim = "pot" } },
  ejemplos = { { nom = "Cilindros concéntricos con fondo", c = { op = 1, R = 6, H = 25, e = 1.5, fo = 2, a = 4, w = 90, T = 0.8 } }, { nom = "Disco sobre película", c = { op = 2, R = 10, e = 1, ca = 1, w = 120, T = 0.6 } }, { nom = "Cono en vaso cónico", c = { op = 3, R = 5, g = 9, e = 1, w = 300, T = 0.9 } }, { nom = "Cono y placa", c = { op = 4, R = 2.5, fi = 1.5, w = 60, T = 0.002 } },
    { nom = "Par para una μ conocida", c = { op = 2, R = 10, e = 1, ca = 1, w = 120 }, inc = { "T", "mu", 0.29 } } },
  calc = function(c, R, u)
    -- T = μ·ω·K
    local K, w = nil, c.w
    R:paso("Constante del aparato"); R:teo("En cada anillo dT = r·τ·dA, con τ = μ·ω·r/e. Al integrar queda T = μ·ω·K.")
    if c.op == 1 then
      K = 2 * pi * c.R ^ 3 * c.H / c.e; R:form("Klateral = 2·π·R³·H/e"); R:sus("Klateral = 2·π·" .. N(c.R) .. "³·" .. N(c.H) .. "/" .. N(c.e) .. " = " .. N(K) .. " " .. u.V)
      if c.fo == 2 then local k2 = pi * c.R ^ 4 / (2 * c.a); K = K + k2; R:form("Kfondo = π·R⁴/(2·a)"); R:sus("Kfondo = π·" .. N(c.R) .. "⁴/(2·" .. N(c.a) .. ") = " .. N(k2) .. " " .. u.V) end
    elseif c.op == 2 then K = c.ca * pi * c.R ^ 4 / (2 * c.e); R:form("K = " .. (c.ca == 2 and "2·" or "") .. "π·R⁴/(2·e)"); R:sus("K = " .. (c.ca == 2 and "2·" or "") .. "π·" .. N(c.R) .. "⁴/(2·" .. N(c.e) .. ") = " .. N(K) .. " " .. u.V)
    elseif c.op == 3 then
      if c.g <= c.R then return R:error("La generatriz L debe ser mayor que el radio R") end
      K = pi * c.R ^ 3 * c.g / (2 * c.e); R:form("K = π·R³·L/(2·e)"); R:sus("K = π·" .. N(c.R) .. "³·" .. N(c.g) .. "/(2·" .. N(c.e) .. ") = " .. N(K) .. " " .. u.V)
    else K = 2 * pi * c.R ^ 3 / (3 * rad(c.fi)); R:form("K = 2·π·R³/(3·φ)   (φ en radianes)"); R:sus("K = 2·π·" .. N(c.R) .. "³/(3·" .. N(rad(c.fi)) .. ") = " .. N(K) .. " " .. u.V) end
    local mu = c.T / (w * K)
    R:paso("Viscosidad"); R:form("μ = T/(ω·K)"); R:sus("μ = " .. N(c.T) .. "/(" .. N(w) .. "·" .. N(K) .. ") = " .. N(mu) .. " " .. u.mu)
    R:seccion("Resultados"); R:dato("μ", mu, u.mu, "viscosidad dinámica"); R:dato("", u.a(mu, "mu", "cP"), "cP"); R:dato("P", c.T * w, u.pot, "potencia, T·ω"); R:dato("K", K, u.V, "constante del aparato")
    R.v.mu, R.v.P = mu, c.T * w; R.titular = "μ = " .. N(mu, 4) .. " " .. u.mu .. "   P = " .. N(c.T * w, 4) .. " " .. u.pot
  end,
  fig = function(F, c, v, u)
    local S = F.S
    if c.op == 1 then
      F:rec(-1.3, -0.3, 1.3, 2, "aceite"); F:lin({ -1.3, 2.3, -1.3, -0.3, 1.3, -0.3, 1.3, 2.3 }, "muro"); F:rec(-1, 0, 1, 2.2, "solido", true); F:lin({ 0, 2.2, 0, 2.9 }, "muro"); F:giro(0, 2.7, "ω " .. S(c.w * 30 / pi) .. " rpm")
      F:cota(1.3, 0, 1.3, 2, "H " .. S(c.H) .. " " .. u.L, -12); F:txt(-1.3, 1, "e " .. S(c.e) .. " " .. u.L, "negro", "d", -6); if c.fo == 2 then F:txt(0, -0.3, "a " .. S(c.a) .. " " .. u.L, "negro", "c", 0, 10) end; F:txt(0, 1.6, "R " .. S(c.R) .. " " .. u.L, "gris")
    elseif c.op == 2 then
      F:rec(-2, 0, 2, 0.4, "aceite"); if c.ca == 2 then F:rec(-2, 0.7, 2, 1.1, "aceite"); F:lin({ -2, 1.1, 2, 1.1 }, "muro") end
      F:lin({ -2, 0, 2, 0 }, "muro"); F:rec(-2, 0.4, 2, 0.7, "solido", true); F:lin({ 0, 0.7, 0, 1.9 }, "muro"); F:giro(0, 1.7, "ω " .. S(c.w * 30 / pi) .. " rpm"); F:cota(0, 0, 2, 0, "R " .. S(c.R) .. " " .. u.L, 9); F:txt(-2, 0.2, "e " .. S(c.e) .. " " .. u.L, "negro", "d", -5)
    elseif c.op == 3 then
      local h = math.sqrt(c.g ^ 2 - c.R ^ 2) / c.R
      F:pol({ -1.2, h, 0, -0.2 * h, 1.2, h }, "aceite"); F:lin({ -1.2, h, 0, -0.2 * h, 1.2, h }, "muro"); F:pol({ -1, h, 0, 0, 1, h }, "solido", true); F:lin({ 0, h, 0, h + 0.7 }, "muro"); F:giro(0, h + 0.5, "ω " .. S(c.w * 30 / pi) .. " rpm")
      F:cota(1.2, h, 0, -0.2 * h, "L " .. S(c.g) .. " " .. u.L, -12); F:txt(-0.7, h * 0.4, "e " .. S(c.e) .. " " .. u.L, "negro", "d", -6); F:txt(0, h * 0.8, "R " .. S(c.R) .. " " .. u.L, "gris")
    else F:pol({ 0, 0, -2, 0.4, -2, 0, 2, 0, 2, 0.4 }, "aceite"); F:lin({ -2.3, 0, 2.3, 0 }, "muro"); F:pol({ 0, 0, 2, 0.4, 2, 0.7, -2, 0.7, -2, 0.4 }, "solido", true); F:lin({ 0, 0.7, 0, 1.8 }, "muro"); F:giro(0, 1.6, "ω " .. S(c.w * 30 / pi) .. " rpm"); F:txt(2, 0.2, "φ " .. S(c.fi) .. "°", "negro", "i", 5); F:txt(0, 0, "R " .. S(c.R) .. " " .. u.L, "gris", "c", 0, 13) end
    F:txt(0, c.op == 3 and 0 or c.op == 1 and -0.3 or 0, "T " .. S(c.T) .. " " .. u.par, "rojo", "c", 0, 26); F.mb = 36
  end }

L[6] = { id = "PR6", nom = "Capilaridad y tensión", sub = "tubo, placas, gota, burbuja y chorro", sis = VISC,
  campos = { { id = "op", etq = "Caso", tipo = "opcion", ops = { "Tubo", "Dos placas paralelas", "Gota", "Burbuja de jabón", "Chorro cilíndrico" } }, { id = "d", etq = "Diámetro o separación d", dim = "L", ud = "mm", pos = true }, { id = "sg", sim = "σ", etq = "Tensión superficial σ", dim = "sig", def = 0.0728, pos = true },
    { id = "al", sim = "θ", etq = "Ángulo de contacto θ", dim = "ang", def = 0, min = 0, max = 180, si = function(c) return c.op <= 2 end }, { id = "S", etq = "Densidad relativa S", dim = "S", def = 1, pos = true, si = function(c) return c.op <= 2 end } },
  sal = { { id = "h", etq = "Ascenso h", dim = "L", ud = "mm", neg = true, si = function(c) return c.op <= 2 end }, { id = "p", sim = "Δp", etq = "Sobrepresión Δp", dim = "p", si = function(c) return c.op > 2 end } },
  ejemplos = { { nom = "Agua en un tubo de 1.5 mm", c = { op = 1, d = 1.5, sg = 0.0728, al = 0, S = 1 } }, { nom = "Mercurio en un tubo", c = { op = 1, d = 2, sg = 0.485, al = 140, S = 13.6 } }, { nom = "Gota de agua", c = { op = 3, d = 0.5 } }, { nom = "Diámetro para un ascenso dado", c = { op = 1 }, inc = { "d", "h", 5 } } },
  calc = function(c, R, u)
    if c.op <= 2 then
      local g = c.S * u.gw; local k = c.op == 1 and 4 or 2
      local h = k * c.sg * cos(rad(c.al)) / (g * c.d)
      R:paso("Equilibrio de la columna"); R:teo("La tensión superficial a lo largo del contacto sostiene el peso de la columna. Si θ pasa de 90° el nivel baja.")
      R:form("h = " .. k .. "·σ·cos θ/(γ·d)"); R:sus("γ = " .. N(c.S) .. "·" .. N(u.gw) .. " = " .. N(g) .. " " .. u.gam); R:sus("h = " .. k .. "·" .. N(c.sg) .. "·cos " .. N(c.al) .. "°/(" .. N(g) .. "·" .. N(c.d) .. ") = " .. N(h) .. " " .. u.L)
      R:seccion("Resultados"); R:dato("h", h, u.L, h < 0 and "descenso" or "ascenso"); R:dato("", u.a(h, "L", "mm"), "mm"); R:dato("p", -g * h, u.p, "presión bajo el menisco")
      R.v.h = h; R.titular = "h = " .. N(u.a(h, "L", "mm"), 4) .. " mm"
    else
      local k = ({ 0, 0, 4, 8, 2 })[c.op]
      local p = k * c.sg / c.d
      R:paso("Equilibrio de la superficie"); R:teo(c.op == 4 and "La burbuja tiene dos caras, por eso el efecto es doble." or "La presión interior equilibra la tensión en el borde del corte.")
      R:form("Δp = " .. k .. "·σ/d"); R:sus("Δp = " .. k .. "·" .. N(c.sg) .. "/" .. N(c.d) .. " = " .. N(p) .. " " .. u.p)
      R:seccion("Resultados"); R:dato("Δp", p, u.p, "sobre la presión exterior"); R.v.p = p; R.titular = "Δp = " .. N(p, 4) .. " " .. u.p
    end
  end,
  fig = function(F, c, v, u)
    local S = F.S
    if c.op <= 2 then
      local h = v.h >= 0 and 1.5 or -0.9; local q = F.liq(c.S)
      F:rec(0, 0, 5, 1.6, q); F:lin({ 0, 2.2, 0, 0, 5, 0, 5, 2.2 }, "muro"); F:lin({ 0, 1.6, 5, 1.6 }, "azul"); F:rec(2.2, 0.4, 2.8, 3.6, "blanco"); F:rec(2.2, 0.4, 2.8, 1.6 + h, q); F:lin({ 2.2, 0.4, 2.2, 3.6 }, "muro"); F:lin({ 2.8, 0.4, 2.8, 3.6 }, "muro")
      F:niv(1, 1.6); F:cota(2.8, 1.6, 2.8, 1.6 + h, "h " .. S(u.a(v.h, "L", "mm")) .. " mm", h > 0 and -16 or 16); F:txt(2.5, 3.6, "d " .. S(u.a(c.d, "L", "mm")) .. " mm", "gris", "c", 0, -9); F:txt(1, 0.7, "S " .. S(c.S)); F:txt(2.5, 0, "σ " .. S(c.sg) .. " " .. u.sig, "gris", "c", 0, 11)
    else F:pol(require("core.hidro").pts_arco(0, 0, 1, 0, 2 * pi, 30), c.op == 4 and "gas" or "agua", true); F:cota(-1, 0, 1, 0, "", 0); F:txt(0, 0, "d " .. S(u.a(c.d, "L", "mm")) .. " mm", "negro", "c", 0, -8); for a = 45, 315, 90 do F:fl(0.7 * cos(rad(a)), 0.7 * sin(rad(a)), a, a == 45 and "Δp" or nil, "rojo", false, 24) end end
  end }

L[7] = { id = "PR7", nom = "Compresibilidad y gases", sub = "módulo de elasticidad, cambio de volumen, gas ideal", sis = { "kn", "n", "tec", "ing" },
  campos = { { id = "op", etq = "Caso", tipo = "opcion", ops = { "Líquido: Δp y cambio de volumen", "Gas ideal: densidad", "Gas: compresión" } }, { id = "E", etq = "Módulo volumétrico E", dim = "p", ud = "MPa", def = 2.2e9, pos = true, si = op(1) }, { id = "V", etq = "Volumen inicial V", dim = "V", pos = true, def = 1, si = nop(2) },
    { id = "dp", sim = "Δp", etq = "Aumento de presión Δp", dim = "p", ud = "MPa", neg = true, si = op(1) }, { id = "pa", sim = "p1", etq = "Presión absoluta p1", dim = "p", pos = true, si = nop(1) }, { id = "T", etq = "Temperatura", dim = "temp", def = 20, neg = true, min = -200, max = 2000, si = op(2) }, { id = "Rg", sim = "R", etq = "Constante R (J/kg·K)", def = 287, pos = true, si = op(2) },
    { id = "k", etq = "Exponente (1 isotérmico)", def = 1.4, min = 1, max = 2, si = op(3) }, { id = "p2", etq = "Presión absoluta p2", dim = "p", pos = true, si = op(3) } },
  sal = { { id = "dV", sim = "ΔV", etq = "Cambio de volumen ΔV", dim = "V", ud = "L", neg = true, si = nop(2) }, { id = "rho", sim = "ρ", etq = "Densidad ρ (kg/m³)", si = op(2) } },
  ejemplos = { { nom = "Agua a gran presión", c = { op = 1, E = 2200, V = 2, dp = 15 } }, { nom = "Aire a 25 °C", c = { op = 2, pa = 101.325, T = 25 } }, { nom = "Aire comprimido", c = { op = 3, V = 0.5, pa = 101.3, k = 1.4, p2 = 600 } } },
  calc = function(c, R, u)
    if c.op == 1 then
      local dV = -c.V * c.dp / c.E
      R:paso("Cambio de volumen"); R:form("E = −Δp/(ΔV/V)   ΔV = −V·Δp/E"); R:sus("ΔV = −" .. N(c.V) .. "·" .. N(c.dp) .. "/" .. N(c.E) .. " = " .. N(dV) .. " " .. u.V)
      R:seccion("Resultados"); R:dato("ΔV", dV, u.V, "cambio de volumen"); R:dato("ΔV/V", dV / c.V * 100, "%"); R:dato("Vf", c.V + dV, u.V, "volumen final"); R:dato("ρf/ρ", c.V / (c.V + dV), "", "aumento de densidad")
      R.v.dV = dV; R.titular = "ΔV = " .. N(dV, 4) .. " " .. u.V .. " (" .. N(dV / c.V * 100, 3) .. " %)"
    elseif c.op == 2 then
      local p = u.a(c.pa, "p", "Pa"); local TK = c.T + 273.15; local r = p / (c.Rg * TK)
      R:paso("Ecuación del gas ideal"); R:form("ρ = p/(R·T)"); R:sus("ρ = " .. N(p) .. " Pa/(" .. N(c.Rg) .. "·" .. N(TK) .. " K) = " .. N(r) .. " kg/m³")
      R:seccion("Resultados"); R:dato("ρ", r, "kg/m³", "densidad"); R:dato("γ", r * U.g0, "N/m³", "peso específico"); R:dato("S", r / 1000, "", "respecto al agua"); R:dato("E", c.pa, u.p, "módulo isotérmico, igual a p"); R:dato("E", 1.4 * c.pa, u.p, "adiabático con k = 1.4")
      R.v.rho = r; R.titular = "ρ = " .. N(r, 4) .. " kg/m³"
    else
      local V2 = c.V * (c.pa / c.p2) ^ (1 / c.k)
      R:paso("Volumen final"); R:form("p1·V1^k = p2·V2^k"); R:sus("V2 = " .. N(c.V) .. "·(" .. N(c.pa) .. "/" .. N(c.p2) .. ")^(1/" .. N(c.k) .. ") = " .. N(V2) .. " " .. u.V)
      R:seccion("Resultados"); R:dato("V2", V2, u.V, "volumen final"); R:dato("ΔV", V2 - c.V, u.V); R:dato("T2/T1", (c.p2 / c.pa) ^ (1 - 1 / c.k), "", "temperaturas absolutas"); R:dato("ρ2/ρ1", c.V / V2, "")
      R.v.dV = V2 - c.V; R.titular = "V2 = " .. N(V2, 4) .. " " .. u.V
    end
  end }
return L
