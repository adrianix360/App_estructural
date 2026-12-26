-- mod/presas.lua - Presa de gravedad de seccion trapecial.
local U = require("core.unid")
local N = U.N
local function op(n, k) return function(c) return c[k or "op"] == n end end
return { { id = "DA1", nom = "Presa de gravedad", sub = "volteo, deslizamiento, subpresión y base", sis = { "kn", "tec", "ing", "n" },
  ayuda = "Los taludes son la proyección horizontal por cada unidad de altura (0 es un paramento vertical). El talón está del lado del agua y el pie, aguas abajo. La subpresión va de γ·h1 en el talón a γ·h2 en el pie, reducida con el factor K.",
  campos = { { id = "H", etq = "Altura de la presa H", dim = "L", pos = true }, { id = "c", sim = "bc", etq = "Ancho de la corona bc", dim = "L", min = 0 }, { id = "m1", etq = "Talud aguas arriba (H/V)", def = 0, min = 0, max = 5 }, { id = "m2", etq = "Talud aguas abajo (H/V)", def = 0.7, min = 0, max = 5 }, { id = "Sc", etq = "S del concreto", dim = "S", def = 2.4, pos = true },
    { id = "h1", etq = "Agua arriba h1", dim = "L", pos = true }, { id = "h2", etq = "Agua abajo h2", dim = "L", def = 0, min = 0 }, { id = "S", etq = "S del agua", dim = "S", def = 1, pos = true }, { id = "su", etq = "Subpresión", tipo = "opcion", ops = { "Sí, trapecial", "No" } }, { id = "K", etq = "Factor de subpresión K", def = 1, min = 0, max = 1, si = op(1, "su") }, { id = "mu", sim = "μ", etq = "Fricción en la base μ", def = 0.75, pos = true } },
  sal = { { id = "FSv", etq = "FS al volteo" }, { id = "FSd", etq = "FS al deslizamiento" }, { id = "e", etq = "Excentricidad e", dim = "L", neg = true } },
  ejemplos = { { nom = "Paramento vertical con subpresión", c = { H = 12, c = 3, m1 = 0, m2 = 0.7, Sc = 2.4, h1 = 11, h2 = 0, mu = 0.7 } }, { nom = "Dos taludes y agua abajo", c = { H = 20, c = 4, m1 = 0.1, m2 = 0.75, Sc = 2.4, h1 = 18, h2 = 3, su = 1, K = 0.5, mu = 0.7 } }, { nom = "Corona para FS al volteo de 2", c = { H = 12, m1 = 0, m2 = 0.7, Sc = 2.4, h1 = 11, mu = 0.7 }, inc = { "c", "FSv", 2 } } },
  calc = function(c, R, u)
    if c.h1 > c.H or c.h2 > c.H then return R:error("El agua pasa por encima de la presa") end
    local a1, a2 = c.m1 * c.H, c.m2 * c.H
    local B = a1 + c.c + a2
    if B <= 0 then return R:error("La base mide cero: revise la corona y los taludes") end
    local gc, g = c.Sc * u.gw, c.S * u.gw
    local q = {}                                         -- { nombre, V (+ abajo), H (+ aguas abajo), M estabiliza, M voltea } respecto al pie
    local function pon(n, V, Hh, br, ex) local M = V ~= 0 and V * br or Hh * br; q[#q + 1] = { n, V, Hh, br, M, ex } end
    R:paso("Pesos"); R:teo("Fuerzas por unidad de ancho de presa; brazos medidos desde el pie."); R:form("B = m1·H + bc + m2·H"); R:sus("B = " .. N(a1) .. " + " .. N(c.c) .. " + " .. N(a2) .. " = " .. N(B) .. " " .. u.L)
    if a1 > 0 then pon("W1", gc * a1 * c.H / 2, 0, B - 2 * a1 / 3, N(gc) .. "·" .. N(a1) .. "·" .. N(c.H) .. "/2") end
    if c.c > 0 then pon("W2", gc * c.c * c.H, 0, a2 + c.c / 2, N(gc) .. "·" .. N(c.c) .. "·" .. N(c.H)) end
    if a2 > 0 then pon("W3", gc * a2 * c.H / 2, 0, 2 * a2 / 3, N(gc) .. "·" .. N(a2) .. "·" .. N(c.H) .. "/2") end
    for _, f in ipairs(q) do R:sus(f[1] .. " = " .. f[6] .. " = " .. N(f[2]) .. " " .. u.sig) end
    local n0 = #q
    R:paso("Empujes del agua"); R:form("F = γ·h²/2")
    pon("F1", 0, g * c.h1 ^ 2 / 2, -c.h1 / 3, N(g) .. "·" .. N(c.h1) .. "²/2")
    if a1 > 0 then local w = c.m1 * c.h1; pon("Fv1", g * w * c.h1 / 2, 0, B - w / 3, N(g) .. "·" .. N(w) .. "·" .. N(c.h1) .. "/2") end
    if c.h2 > 0 then
      pon("F2", 0, -g * c.h2 ^ 2 / 2, -c.h2 / 3, N(g) .. "·" .. N(c.h2) .. "²/2")
      if a2 > 0 then local w = c.m2 * c.h2; pon("Fv2", g * w * c.h2 / 2, 0, w / 3, N(g) .. "·" .. N(w) .. "·" .. N(c.h2) .. "/2") end
    end
    if c.su == 1 and c.K > 0 then
      local p1, p2 = c.K * g * c.h1, c.K * g * c.h2
      if p1 ~= p2 then pon("U1", -(p1 - p2) * B / 2, 0, 2 * B / 3, "(" .. N(p1) .. " − " .. N(p2) .. ")·" .. N(B) .. "/2") end
      if p2 > 0 then pon("U2", -p2 * B, 0, B / 2, N(p2) .. "·" .. N(B)) end
    end
    for i = n0 + 1, #q do local f = q[i]; R:sus(f[1] .. " = " .. f[6] .. " = " .. N(math.abs(f[2] + f[3])) .. " " .. u.sig) end
    local SV, SH, ME, MV, filas = 0, 0, 0, 0, {}
    for i, f in ipairs(q) do SV = SV + f[2]; SH = SH + f[3]; if f[5] > 0 then ME = ME + f[5] else MV = MV - f[5] end; filas[i] = { f[1], N(f[2]), N(f[3]), N(math.abs(f[4])), N(f[5]) } end
    local cab = { "", "V (+↓)", "H (+→)", "brazo", "M pie" }
    cab[2], cab[3] = "V", "H"
    R:paso("Suma de fuerzas y momentos"); R:mtabla(cab, filas); R:sus("ΣV = " .. N(SV) .. "   ΣH = " .. N(SH) .. " " .. u.sig); R:sus("M estabiliza = " .. N(ME) .. "   M voltea = " .. N(MV) .. " " .. u.par .. "/" .. u.L)
    if SV <= 0 then return R:error("La presa flota: la subpresión supera al peso") end
    if SH <= 0 then return R:error("No hay empuje neto hacia aguas abajo") end
    local FSv, FSd = ME / MV, c.mu * SV / SH
    R:paso("Factores de seguridad"); R:form("FSv = ΣM estabiliza/ΣM voltea"); R:sus("FSv = " .. N(ME) .. "/" .. N(MV) .. " = " .. N(FSv)); R:form("FSd = μ·ΣV/ΣH"); R:sus("FSd = " .. N(c.mu) .. "·" .. N(SV) .. "/" .. N(SH) .. " = " .. N(FSd))
    local x = (ME - MV) / SV; local e = B / 2 - x
    local sp, st, bc
    R:paso("Presiones en la base"); R:form("x = (ME − MV)/ΣV   e = B/2 − x"); R:sus("x = " .. N(x) .. " " .. u.L .. " desde el pie   e = " .. N(e) .. " " .. u.L)
    if x <= 0 then R:teo("La resultante cae fuera de la base: la presa se vuelca.")
    elseif math.abs(e) <= B / 6 * (1 + 1e-9) then sp, st, bc = SV / B * (1 + 6 * e / B), SV / B * (1 - 6 * e / B), B; R:form("σ = ΣV/B·(1 ± 6·e/B)"); R:sus("σ pie = " .. N(sp) .. "   σ talón = " .. N(st) .. " " .. u.p)
    elseif e > 0 then bc = 3 * x; sp, st = 2 * SV / bc, 0; R:teo("La resultante sale del tercio medio: el talón se despega y la presión es triangular."); R:form("σ pie = 2·ΣV/(3·x)"); R:sus("σ pie = " .. N(sp) .. " " .. u.p)
    else bc = 3 * (B - x); sp, st = 0, 2 * SV / bc; R:form("σ talón = 2·ΣV/(3·(B − x))"); R:sus("σ talón = " .. N(st) .. " " .. u.p) end
    R:seccion("Resultados"); R:dato("FSv", FSv, "", "volteo respecto al pie"); R:dato("FSd", FSd, "", "deslizamiento"); R:dato("B", B, u.L, "ancho de la base"); R:dato("ΣV", SV, u.sig, "vertical neta"); R:dato("ΣH", SH, u.sig, "horizontal neta"); R:dato("x", x, u.L, "resultante, desde el pie"); R:dato("e", e, u.L, "excentricidad")
    if sp then R:dato("σ pie", sp, u.p); R:dato("σ talón", st, u.p) end
    R:seccion("Fuerzas por unidad de ancho"); R:tabla(cab, filas); R:nota("V hacia abajo, H hacia aguas abajo; momentos en el pie, positivos si estabilizan.")
    R:revisar(FSv >= 1.5, "Volteo: FS " .. N(FSv, 3) .. " (mínimo usual 1.5)"); R:revisar(FSd >= 1.5, "Deslizamiento: FS " .. N(FSd, 3) .. " (mínimo usual 1.5)"); R:revisar(math.abs(e) <= B / 6 * (1 + 1e-9), "Resultante en el tercio medio (e ≤ " .. N(B / 6, 3) .. ")")
    R.v.FSv, R.v.FSd, R.v.e, R.v.B, R.v.x, R.v.sp, R.v.st, R.v.bc, R.v.SV, R.v.SH, R.v.F1, R.v.Up = FSv, FSd, e, B, x, sp, st, bc, SV, SH, g * c.h1 ^ 2 / 2, c.su == 1 and c.K * g
    R.titular = "FSv = " .. N(FSv, 3) .. "   FSd = " .. N(FSd, 3) .. "   e = " .. N(e, 3) .. " " .. u.L
  end,
  fig = function(F, c, v, u)
    local B, a1 = v.B, c.m1 * c.H
    local w = c.H * 0.6
    F:pol({ -w, 0, 0, 0, c.m1 * c.h1, c.h1, -w, c.h1 }, "agua"); F:lin({ -w, c.h1, c.m1 * c.h1, c.h1 }, "azul"); F:niv(-w * 0.7, c.h1)
    if c.h2 > 0 then F:pol({ B, 0, B + w, 0, B + w, c.h2, B - c.m2 * c.h2, c.h2 }, "agua"); F:niv(B + w * 0.7, c.h2) end
    F:rec(-w, -c.H * 0.06, B + w, 0, "suelo"); F:pol({ 0, 0, B, 0, a1 + c.c, c.H, a1, c.H }, "solido", true)
    if v.Up then local k = c.H * 0.25 / math.max(c.h1, 1e-9); F:pol({ 0, 0, 0, -c.h1 * k, B, -c.h2 * k, B, 0 }, "prisma"); F:txt(B * 0.3, -c.H * 0.1, "U", "naranja") end
    F:fl(c.m1 * c.h1 / 3, c.h1 / 3, 0, "F1 " .. F.S(v.F1), "rojo", true, 34); F:fl(B - v.x, 0, math.deg(math.atan2(-v.SV, v.SH)), "R", "rojo")
    F:cota(-w, 0, -w, c.h1, "h1 " .. F.S(c.h1) .. " " .. u.L, 9); F:cota(B + (c.h2 > 0 and w or 0), 0, B + (c.h2 > 0 and w or 0), c.H, "H " .. F.S(c.H) .. " " .. u.L, -9); F:txt(a1 + c.c / 2, c.H, "bc " .. F.S(c.c) .. " " .. u.L, "gris", "c", 0, -9); F:txt(B / 2, c.H * 0.12, "B " .. F.S(B) .. " " .. u.L, "gris"); F:txt(B, 0, "pie", "gris", "i", 4, 10); F:txt(0, 0, "talón", "gris", "d", -4, 10); F.uni = u.L
  end } }
