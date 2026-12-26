-- core/memoria.lua - Procedimiento paso a paso. Cada funcion devuelve capitulos { nom, bloques = fn }.
--   R.matricial(an, est, e)    metodo de la rigidez con la barra e como ejemplo
--   R.modal(an, mod)           R.sismo(an, mod, r, cfg, fd)     R.lateral(ed)
--   R.gdl(c, r)                R.corte(c)
-- Los bloques son los de ui/visor.lua. Unidades: kN, m, t, s (se avisa en el primer capitulo).
local A = require("core.analisis")
local B = require("core.barra")
local R = {}
local min, abs = math.min, math.abs
local f = string.format
local function n4(v)
  if abs(v) < 1e-10 then return "0" end
  if abs(v) >= 1e5 or (v ~= 0 and abs(v) < 1e-3) then return (f("%.3e", v)) end
  return (f("%.4f", v):gsub("0+$", ""):gsub("%.$", ""))
end
R.n4 = n4
local LOC = { "u1i", "u2i", "u3i", "r1i", "r2i", "r3i", "u1j", "u2j", "u3j", "r1j", "r2j", "r3j" }
R.LOC = LOC

local function nombres(an)            -- nombre de cada ecuacion
  local t = {}
  for n = 1, #an.m.nudos do
    local g = an.gdl[n]
    if g then for d = 1, 6 do if type(g[d]) == "number" and g[d] > 0 and not t[g[d]] then t[g[d]] = "N" .. n .. A.NGDL[d] end end end
  end
  for k = 1, #an.gd do
    local p = an.dia[k].piso
    t[an.gd[k][1]], t[an.gd[k][2]], t[an.gd[k][3]] = "P" .. p .. "Ux", "P" .. p .. "Uy", "P" .. p .. "Rz"
  end
  return t
end
R.nombres = nombres

function R.matricial(an, est, e)
  local m, no = an.m, nombres(an)
  local b = an.barras[e]
  local cap = {}
  local function c(nom, fn) cap[#cap + 1] = { nom = nom, bloques = fn } end
  c("1 Datos", function()
    local t = { { t = "Método de la rigidez" }, "Unidades de esta memoria: kN, m, rad.",
      #m.nudos .. " nudos, " .. #m.barras .. " barras, " .. #m.laminas .. " láminas, " .. #an.dia .. " pisos rígidos.",
      "Incógnitas (ecuaciones): " .. an.n .. ".  Sistema: Kff · u = F.", { t = "Grados de libertad por nudo" } }
    local g = { cab = { "Nudo", "ux", "uy", "uz", "rx", "ry", "rz" }, filas = {} }
    for n = 1, min(#m.nudos, 60) do
      local q = an.gdl[n]
      if q then
        local r = { n }
        for d = 1, 6 do r[d + 1] = type(q[d]) == "table" and "piso" or q[d] == 0 and "-" or tostring(q[d]) end
        g.filas[#g.filas + 1] = r
      end
    end
    t[#t + 1] = g
    if #an.dia > 0 then t[#t + 1] = "piso: ux = Ux - (y - yc)·Rz ;  uy = Uy + (x - xc)·Rz ;  rz = Rz." end
    return t
  end)
  if b then
    c("2 k local", function()
      local p = b.p
      local t = { { t = "Barra " .. e .. " (nudos " .. b.i .. " a " .. b.j .. ")" },
        "L = " .. n4(b.L) .. " m   longitud flexible L' = " .. n4(b.Lf) .. " m",
        "E = " .. n4(p.E) .. "   G = " .. n4(p.G) .. " kN/m²", "A = " .. n4(p.A) .. "   J = " .. n4(p.J),
        "I3 = " .. n4(p.I3) .. "   I2 = " .. n4(p.I2),
        "EA/L = " .. n4(p.E * p.A / b.Lf) .. "    GJ/L = " .. n4(p.G * p.J / b.Lf) }
      if not b.cer then
        local f3 = p.As2 and 12 * p.E * p.I3 / (p.G * p.As2 * b.Lf ^ 2) or 0
        t[#t + 1] = "Cortante: Φ3 = 12·E·I3/(G·As2·L'²) = " .. n4(f3)
        t[#t + 1] = "12·E·I3/((1+Φ3)·L'³) = " .. n4(12 * p.E * p.I3 / ((1 + f3) * b.Lf ^ 3))
        t[#t + 1] = "(4+Φ3)·E·I3/((1+Φ3)·L') = " .. n4((4 + f3) * p.E * p.I3 / ((1 + f3) * b.Lf))
      end
      t[#t + 1] = { mat = b.k, f = LOC, c = LOC, nom = "k" }
      if #b.lib > 0 then t[#t + 1] = "k ya condensada por las rótulas: k = krr - krl · kll⁻¹ · klr." end
      return t
    end)
    c("3 Giro", function()
      return { { t = "Matriz de giro (ejes locales en globales)" }, { mat = b.R, f = { "1", "2", "3" }, c = { "X", "Y", "Z" }, nom = "R" },
        "k global = Tᵗ · k · T, con R repetida en los cuatro bloques de T.",
        (b.bi > 0 or b.bj > 0) and "Incluye los brazos rígidos: bi = " .. n4(b.bi) .. " m, bj = " .. n4(b.bj) .. " m." or "Sin brazos rígidos.",
        { mat = A.k_barra(an, b, an.pd_N and { N = an.pd_N, cuerda = m.pd.cuerda }), f = { "uxi", "uyi", "uzi", "rxi", "ryi", "rzi", "uxj", "uyj", "uzj", "rxj", "ryj", "rzj" },
          c = { "uxi", "uyi", "uzi", "rxi", "ryi", "rzi", "uxj", "uyj", "uzj", "rxj", "ryj", "rzj" }, nom = "K" } }
    end)
  end
  c("4 Kff", function()
    local K = A.ensamble(an, an.pd_N and { N = an.pd_N, cuerda = m.pd.cuerda })
    local n = min(an.n, 24)
    local X, nm = {}, {}
    for i = 1, n do
      nm[i], X[i] = no[i] or tostring(i), {}
      for j = 1, n do
        local a, z = min(i, j), math.max(i, j)
        X[i][j] = a >= K.top[z] and K.c[z][a - K.top[z] + 1] or 0
      end
    end
    return { { t = "Ensamble de Kff" }, "Kff = Σ Tᵗ·k·T de " .. an.n .. " x " .. an.n .. (n < an.n and "; se muestran las primeras " .. n .. "." or "."), { mat = X, f = nm, c = nm, nom = "Kff" } }
  end)
  c("5 Cargas", function()
    local t = {}
    if b then
      local fe = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
      for q, g in pairs(b.cg) do local w = est.f[q] or 0; if g.f then for i = 1, 12 do fe[i] = fe[i] + w * g.f[i] end end end
      local x = {}
      for i = 1, 12 do x[i] = { LOC[i], n4(fe[i]) } end
      t = { { t = "Cargas nodales equivalentes, barra " .. e }, { cab = { "gdl", "f eq." }, filas = x } }
    end
    local F = {}
    for i = 1, min(an.n, 120) do
      local s = 0
      for q = 1, #an.F do s = s + (est.f[q] or 0) * an.F[q][i] end
      F[i] = { i, no[i] or "", n4(s), n4(est.u[i]) }
    end
    t[#t + 1] = { t = "Vector F y solución u" }
    t[#t + 1] = "u = Kff⁻¹ · F, por factorización L·D·Lᵗ en perfil."
    t[#t + 1] = { cab = { "Ec.", "GDL", "F", "u" }, filas = F }
    return t
  end)
  if b then
    c("6 Barra", function()
      local rb = A.barra(an, est, e)
      local x = {}
      for i = 1, 12 do x[i] = { LOC[i], n4(rb.u[i]), n4(rb.fe[i]) } end
      local t = { { t = "Fuerzas de extremo, barra " .. e }, "f = k · u - f eq.  (ejes locales)", { cab = { "gdl", "u local", "f" }, filas = x }, { t = "Esfuerzos a lo largo" } }
      local y = {}
      for s = 0, 10 do local q = rb.L * s / 10; local N, V2, V3, T, M2, M3 = A.esf(rb, q); y[s + 1] = { n4(q), n4(N), n4(V2), n4(V3), n4(T), n4(M2), n4(M3) } end
      t[#t + 1] = { cab = { "x", "N", "V2", "V3", "T", "M2", "M3" }, filas = y }
      return t
    end)
  end
  c("7 Reacciones", function()
    local x, s = {}, { 0, 0, 0 }
    local r = A.reacciones(an, est)
    for n = 1, #m.nudos do
      if r[n] then
        local q = { n }
        for d = 1, 6 do q[d + 1] = n4(abs(r[n][d]) < 1e-7 and 0 or r[n][d]) end
        for d = 1, 3 do s[d] = s[d] + r[n][d] end
        x[#x + 1] = q
      end
    end
    x[#x + 1] = { "Σ", n4(abs(s[1]) < 1e-7 and 0 or s[1]), n4(abs(s[2]) < 1e-7 and 0 or s[2]), n4(s[3]), "", "", "" }
    return { { t = "Reacciones" }, { cab = { "Nudo", "Rx", "Ry", "Rz", "Mx", "My", "Mz" }, filas = x } }
  end)
  return cap
end

function R.modal(an, mod)
  local cap = {}
  cap[1] = { nom = "1 Masa", bloques = function()
    local t = { { t = "Masa sísmica" }, "Fuente: Σ factor · caso, solo cargas hacia abajo, dividida entre g = 9.81.", "Masa total M = " .. n4(an.masa_tot) .. " kN·s²/m (todos los nudos);  peso = " .. n4(an.masa_tot * A.G) .. " kN." }
    if #an.dia > 0 then
      local x = {}
      for k = 1, #an.dia do local d = an.dia[k]; x[k] = { "P" .. d.piso, n4(d.z), n4(d.M), n4(d.x), n4(d.y), n4(d.I) } end
      t[#t + 1] = { cab = { "Piso", "z", "M", "xc", "yc", "Icm" }, filas = x }
      t[#t + 1] = "Icm = Σ (I propia + m·d²) respecto al centro de masa."
    end
    return t
  end }
  cap[2] = { nom = "2 Modos", bloques = function()
    local x, s = {}, { 0, 0 }
    for k = 1, mod.n do
      s[1], s[2] = s[1] + mod.pm[k][1], s[2] + mod.pm[k][2]
      x[k] = { k, n4(mod.w2[k]), n4(mod.w[k]), n4(mod.T[k]), n4(mod.f[k]), f("%.2f", 100 * mod.pm[k][1]), f("%.2f", 100 * s[1]), f("%.2f", 100 * mod.pm[k][2]), f("%.2f", 100 * s[2]) }
    end
    return { { t = "(K - w²·M)·φ = 0" }, "Solución: " .. mod.metodo .. (mod.sturm and "; el control de Sturm confirma que no falta ningún modo." or "."),
      "T = 2π/w.  Masa efectiva = (φᵗ·M·r)² / (φᵗ·M·φ), en % del total.", { cab = { "Modo", "w²", "w", "T (s)", "f (Hz)", "%X", "ΣX", "%Y", "ΣY" }, filas = x } }
  end }
  cap[3] = { nom = "3 Formas", bloques = function()
    local t = { { t = "Formas modales (φᵗ·M·φ = 1)" } }
    local nk = min(mod.n, 6)
    local cab, x = { "GDL" }, {}
    for k = 1, nk do cab[k + 1] = "φ" .. k end
    local no = nombres(an)
    for q = 1, min(#mod.act, 60) do
      local i = mod.act[q]
      local r = { no[i] or i }
      for k = 1, nk do r[k + 1] = n4(mod.phi[k][i]) end
      x[q] = r
    end
    t[2] = { cab = cab, filas = x }
    x = {}
    for k = 1, mod.n do x[k] = { k, n4(mod.G[k][1]), n4(mod.G[k][2]) } end
    t[3] = { t = "Factores de participación Γ = φᵗ·M·r" }
    t[4] = { cab = { "Modo", "Γx", "Γy" }, filas = x }
    return t
  end }
  return cap
end

function R.sismo(an, mod, r, cfg, fd, txt)
  local cap = R.modal(an, mod)
  cap[#cap + 1] = { nom = "4 Espectro", bloques = function()
    local x = {}
    for k = 1, mod.n do x[k] = { k, n4(mod.T[k]), n4(r[1].Sa[k]), n4(r[1].q[k]), n4(r[1].Vk[k]), n4(r[2].q[k]), n4(r[2].Vk[k]) } end
    local t = { { t = "Respuesta de cada modo" } }
    for _, s in ipairs(txt) do t[#t + 1] = s end
    t[#t + 1] = "q = Γ·Sa·g / w² ;   V modal = Γ²·Sa·g"
    t[#t + 1] = { cab = { "Modo", "T", "Sa/g", "qx", "Vx (kN)", "qy", "Vy (kN)" }, filas = x }
    return t
  end }
  cap[#cap + 1] = { nom = "5 Combinación", bloques = function()
    local n = min(mod.n, 12)
    local M_ = {}
    for i = 1, n do M_[i] = {}; for j = 1, n do M_[i][j] = r.rho[i][j] end end
    return { { t = cfg.comb == "SRSS" and "SRSS: R = √(Σ Ri²)" or "CQC: R = √(Σi Σj ρij·Ri·Rj)" },
      cfg.comb == "SRSS" and "Para modos bien separados." or "ρij = 8ξ²(1+β)β^1.5 / ((1-β²)² + 4ξ²β(1+β)²),  β = wi/wj,  ξ = " .. n4(cfg.xi),
      { mat = M_, nom = "ρ" },
      "Vx = " .. n4(r[1].V) .. " kN = " .. n4(100 * r[1].V / math.max(r[1].W, 1e-9)) .. " % de W", "Vy = " .. n4(r[2].V) .. " kN = " .. n4(100 * r[2].V / math.max(r[2].W, 1e-9)) .. " % de W",
      (r[1].f > 1 or r[2].f > 1) and "Escalado al cortante mínimo: fx = " .. n4(r[1].f) .. ", fy = " .. n4(r[2].f) or "No hubo que escalar por cortante mínimo.",
      f("Masa efectiva considerada: X %.1f %%, Y %.1f %% (se pide 90 %%).", 100 * r[1].pm, 100 * r[2].pm) }
  end }
  cap[#cap + 1] = { nom = "6 Pisos", bloques = function()
    local t = {}
    for d = 1, 2 do
      local x = {}
      for i, p in ipairs(r[d].pisos) do x[i] = { "P" .. i, n4(p.V), n4(1000 * p.u), n4(p.der), n4(p.der * fd) } end
      t[#t + 1] = { t = "Dirección " .. (d == 1 and "X" or "Y") }
      t[#t + 1] = { cab = { "Piso", "V (kN)", "u (mm)", "Δe/h", "Δi/h" }, filas = x }
    end
    t[#t + 1] = "Δe/h: deriva elástica, combinada modo a modo. Δi/h = " .. n4(fd) .. " · Δe/h."
    return t
  end }
  return cap
end

function R.lateral(ed)
  local cap, N = {}, ed.N
  local pn, g3 = {}, {}
  for i = 1, N do pn[i] = "P" .. i; g3[i], g3[N + i], g3[2 * N + i] = "Ux" .. i, "Uy" .. i, "Rz" .. i end
  cap[1] = { nom = "1 Pórticos", bloques = function()
    local t = { "Cada pórtico plano se condensa a un GDL por piso: se aplica una fuerza unitaria en cada piso (columnas de F) y KL = F⁻¹. Unidades: kN y m." }
    for _, p in ipairs(ed.p) do
      t[#t + 1] = { t = "Pórtico " .. p.dir .. ", " .. (p.d == 1 and "y" or "x") .. " = " .. n4(p.pos) .. " m (" .. p.n .. " ecuaciones)" }
      local q = {}
      for i = 1, #p.pisos do q[i] = "P" .. p.pisos[i] end
      t[#t + 1] = { mat = p.KL, f = q, c = q, nom = "KL" }
    end
    return t
  end }
  cap[2] = { nom = "2 K edificio", bloques = function()
    return { { t = "K = Σ Aᵗ · KL · A" }, "Pórtico X:  u = Ux - (y - yc)·Rz.   Pórtico Y:  u = Uy + (x - xc)·Rz.", { mat = ed.K, f = g3, c = g3, nom = "K" } }
  end }
  cap[3] = { nom = "3 Centros", bloques = function()
    local x = {}
    for i = 1, N do local c, r = ed.cm[i], ed.cr[i]; x[i] = { "P" .. i, n4(c.x), n4(c.y), n4(r.x), n4(r.y), n4(r.x - c.x), n4(r.y - c.y) } end
    return { { t = "Centro de masa y de rigidez" }, "El centro de rigidez es el punto del piso donde una fuerza no produce giro de ese piso (con la flexibilidad K⁻¹).", { cab = { "Piso", "xm", "ym", "xr", "yr", "ex", "ey" }, filas = x } }
  end }
  cap[4] = { nom = "4 Modos", bloques = function()
    local x, y = {}, {}
    for i = 1, N do local c = ed.cm[i]; x[i] = { "P" .. i, n4(c.M), n4(c.I) } end
    for k = 1, 3 * N do y[k] = { k, n4(ed.T[k]), n4(ed.T3[k]), f("%.2f", abs(ed.T[k] / ed.T3[k] - 1) < 5e-5 and 0 or 100 * (ed.T[k] / ed.T3[k] - 1)) } end
    return { { t = "Masas por piso" }, { cab = { "Piso", "M", "Icm" }, filas = x }, { t = "Periodos: pórticos planos y modelo 3D" }, { cab = { "Modo", "T pórticos", "T 3D", "dif. %" }, filas = y },
      "La diferencia viene de lo que el método plano no ve: columnas compartidas por dos pórticos y torsión de vigas." }
  end }
  return cap
end

function R.gdl(c, r)
  return { { nom = "Procedimiento", bloques = function()
    local t = { { t = "Un grado de libertad" }, "m = " .. n4(c.m) .. " kN·s²/m    k = " .. n4(c.k) .. " kN/m    ξ = " .. n4(c.xi),
      "w = √(k/m) = " .. n4(r.w) .. " rad/s", "T = 2π/w = " .. n4(r.T) .. " s     f = 1/T = " .. n4(1 / r.T) .. " Hz",
      "wd = w·√(1-ξ²) = " .. n4(r.wd) .. " rad/s     Td = " .. n4(r.Td) .. " s",
      "c = 2·ξ·m·w = " .. n4(2 * c.xi * c.m * r.w) .. " kN·s/m     c crítico = " .. n4(2 * c.m * r.w), { t = "Ecuación" }, "m·u'' + c·u' + k·u = p(t),  u(0) = " .. n4(c.u0) .. " m,  u'(0) = " .. n4(c.v0) .. " m/s" }
    if c.carga == 1 then
      local B1 = (c.v0 + c.xi * r.w * c.u0) / r.wd
      t[#t + 1] = "u(t) = e^(-ξwt)·[A·cos(wd·t) + B·sen(wd·t)]"
      t[#t + 1] = "A = u0 = " .. n4(c.u0) .. "    B = (v0 + ξ·w·u0)/wd = " .. n4(B1)
      t[#t + 1] = "Amplitud ρ = √(A² + B²) = " .. n4(math.sqrt(c.u0 ^ 2 + B1 ^ 2)) .. " m"
      t[#t + 1] = "Decremento logarítmico δ = 2πξ/√(1-ξ²) = " .. n4(2 * math.pi * c.xi / math.sqrt(1 - c.xi ^ 2))
    elseif c.carga == 2 then
      t[#t + 1] = "p(t) = P0·sen(wf·t),  P0 = " .. n4(c.P0) .. " kN,  wf = " .. n4(c.wf) .. " rad/s"
      t[#t + 1] = "β = wf/w = " .. n4(r.beta) .. "     u est. = P0/k = " .. n4(r.ust) .. " m"
      t[#t + 1] = "Amplificación Rd = 1/√((1-β²)² + (2ξβ)²) = " .. n4(r.Rd)
      t[#t + 1] = "Amplitud permanente = Rd·u est. = " .. n4(r.Rd * r.ust) .. " m"
    elseif c.carga < 7 then
      t[#t + 1] = "P0 = " .. n4(c.P0) .. " kN    u est. = P0/k = " .. n4(r.ust) .. " m" .. (c.carga > 3 and "    td = " .. n4(c.td) .. " s,  td/T = " .. n4(c.td / r.T) or "")
    else t[#t + 1] = "p(t) = -m·ag(t), con el acelerograma cargado." end
    local V = require("core.vibra")
    local u, i = V.maximo(r.u)
    t[#t + 1] = { t = "Resultado" }
    t[#t + 1] = "La carga se toma lineal en cada Δt y la solución de cada tramo es exacta."
    t[#t + 1] = "|u| máx = " .. n4(abs(u)) .. " m en t = " .. n4((i - 1) * r.dt) .. " s"
    t[#t + 1] = "Fuerza máxima en el resorte = k·|u| = " .. n4(c.k * abs(u)) .. " kN"
    if r.ust and r.ust ~= 0 and c.carga > 1 and c.carga < 7 then t[#t + 1] = "Factor dinámico = |u| máx / u est. = " .. n4(abs(u / r.ust)) end
    return t
  end } }
end

function R.corte(c)
  local p = {}
  for i = 1, c.n do p[i] = "P" .. i end
  return { { nom = "M y K", bloques = function()
      return { { t = "Edificio de corte (vigas rígidas)" }, "kii = ki + k(i+1);  ki,i+1 = -k(i+1).", { mat = c.M, f = p, c = p, nom = "M" }, { mat = c.K, f = p, c = p, nom = "K" }, "det(K - w²·M) = 0" }
    end }, { nom = "Modos", bloques = function()
      local x, s = {}, 0
      for k = 1, c.n do s = s + c.Me[k]; x[k] = { k, n4(c.w[k] ^ 2), n4(c.w[k]), n4(c.T[k]), n4(c.G[k]), f("%.2f", 100 * c.Me[k] / c.mt), f("%.2f", 100 * s / c.mt) } end
      local F, m = {}, {}
      for i = 1, c.n do F[i] = {}; for k = 1, c.n do F[i][k] = c.phi[k][i] end; m[i] = "φ" .. i end
      return { { cab = { "Modo", "w²", "w", "T (s)", "Γ", "% masa", "Σ" }, filas = x }, { t = "Formas modales (último piso = 1)" }, { mat = F, f = p, c = m, nom = "φ" }, "Γ = Σ m·φ / Σ m·φ² ;  masa efectiva = (Σ m·φ)² / Σ m·φ²" }
    end } }
end

return R
