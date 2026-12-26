-- metodos/rigidez.lua: memoria de calculo del metodo de la rigidez matricial
-- (contrato: docs/memoria.md §1-§3). Sin interfaz: devuelve capitulos y bloques.
-- Los numeros salen de S.sistema, core.elemento y res; el modelo no se vuelve a resolver.
local LG = require("core.largo")
local S = require("core.solver")
local Elem = require("core.elemento")
local E = require("core.esfuerzos")

local R = { id = "rigidez", nombre = "Rigidez matricial" }
R.cortante = true

local abs, floor, max, log10 = math.abs, math.floor, math.max, math.log10
local format, concat = string.format, table.concat

local GDL = { "u", "v", "θ" }
local LOCAL = { "ui", "vi", "θi", "uj", "vj", "θj" }
local TOL = 1e-6      -- tolerancia relativa de las comprobaciones
local RUIDO = 1e-9    -- |v| <= RUIDO*escala se muestra 0
local MAX_K = 30      -- tamaño maximo de K que se muestra completa

---------------------------------------------------------------------- formato
-- 5 cifras significativas, sin ceros de cola; cientifica si |v| < 1e-3 o >= 1e6.
local function num(v)
  if v ~= v or v == math.huge or v == -math.huge then return "?" end
  if v == 0 then return "0" end
  local a = abs(v)
  if a < 1e-3 or a >= 999999.5 then
    local m, ex = format("%.4e", v):match("^(.-)e(.*)$")
    m = m:gsub("0+$", ""):gsub("%.$", "")
    return m .. "e" .. tostring(tonumber(ex))
  end
  local dec = max(0, 4 - floor(log10(a)))
  local s = format("%." .. dec .. "f", v)
  if dec > 0 then s = s:gsub("0+$", ""):gsub("%.$", "") end
  return s
end

local function limpio(v, esc)
  if abs(v) <= RUIDO * esc then return 0 end
  return v
end

-- Numero entre parentesis si es negativo (para sustituciones).
local function par(v)
  local s = num(v)
  if s:sub(1, 1) == "-" then return "(" .. s .. ")" end
  return s
end

local function maxabs(t, esc)
  esc = esc or 0
  for i = 1, #t do
    local v = t[i]
    if type(v) == "table" then esc = maxabs(v, esc)
    elseif abs(v) > esc then esc = abs(v) end
  end
  return esc
end

---------------------------------------------------------------------- bloques
local function add(B, t, s) B[#B + 1] = { t = t, s = s } end
local function H(B, s) add(B, "h", s) end
local function Pf(B, s) add(B, "p", s) end
local function Ec(B, s) add(B, "ec", s) end
local function Tab(B, cab, filas) B[#B + 1] = { t = "tab", cab = cab, filas = filas } end

-- Matriz (o vector si m es un arreglo de numeros) multiplicada por 'f' y sin ruido.
local function Mat(B, s, u, fil, col, m, f)
  f = f or 1
  local esc = maxabs(m) * abs(f)
  local out = {}
  for i = 1, #m do
    local fila = m[i]
    if type(fila) ~= "table" then fila = { fila } end
    local r = {}
    for j = 1, #fila do r[j] = limpio(fila[j] * f, esc) end
    out[i] = r
  end
  B[#B + 1] = { t = "mat", s = s, u = u, fil = fil, col = col or { "" }, m = out }
end

---------------------------------------------------------------------- contexto
-- Datos comunes de los capitulos; se calculan al abrir el primero.
local function contexto(modelo, res, u)
  local C
  return function()
    if C then return C end
    local sis = assert(S.sistema(modelo))
    C = { modelo = modelo, res = res, u = u, sis = sis, el = {} }
    -- escala de fuerzas (interna) para descartar el ruido numerico
    local esc = 0
    for e = 1, sis.nb do
      local g = sis.geo[e]
      esc = maxabs(res.barras[e].fl, esc)
      esc = maxabs(Elem.empotramiento(modelo.barras[e], g.L, g.c, g.s), esc)
    end
    esc = maxabs(sis.carga, esc)
    for _, r in pairs(res.reac) do esc = maxabs({ r.rx, r.ry, r.mz }, esc) end
    C.escF = max(esc, 1e-6)
    return C
  end
end

local function etq(g)
  local nodo = floor((g - 1) / 3) + 1
  return GDL[g - 3 * (nodo - 1)] .. nodo
end

local function gdl_barra(b)
  local bi, bj = 3 * (b.ni - 1), 3 * (b.nj - 1)
  return { bi + 1, bi + 2, bi + 3, bj + 1, bj + 2, bj + 3 }
end

local function tiene_I(b) return b.I ~= nil and b.I > 0 end

-- Matrices de la barra e, todas del nucleo.
local function elemento(C, e)
  local el = C.el[e]
  if el then return el end
  local b, g = C.modelo.barras[e], C.sis.geo[e]
  local Em, Am, Im = Elem.props(b, g.L)
  local phi = Elem.phi(b, g.L)
  local k = Elem.rigidez(Em, Am, Im, g.L, phi)
  local f0 = Elem.empotramiento(b, g.L, g.c, g.s)
  local kc, fc = Elem.condensar(k, f0, g.ri, g.rj)
  local kg, fg = Elem.transformar(kc, fc, g.c, g.s)
  el = { b = b, g = g, phi = phi, E = Em, A = Am, I = Im, k = k, f0 = f0, kc = kc, fc = fc, kg = kg, fg = fg,
    idx = gdl_barra(b) }
  C.el[e] = el
  return el
end

local function etiquetas_barra(idx)
  local t = {}
  for a = 1, 6 do t[a] = etq(idx[a]) end
  return t
end

---------------------------------------------------------------------- cargas
-- Sentido de un valor con signo segun la direccion de la carga.
local function sentido(dir, v)
  if dir == "GX" then return v >= 0 and "hacia la derecha" or "hacia la izquierda" end
  if dir == "L" then return v >= 0 and "perpendicular (+y local)" or "perpendicular (−y local)" end
  if dir == "LX" then return v >= 0 and "axial, hacia j" or "axial, hacia i" end
  return v >= 0 and "hacia arriba" or "hacia abajo"
end

local POSITIVO = { GY = "hacia arriba", GX = "hacia la derecha", L = "+y local", LX = "hacia j" }

local function texto_carga(q, L, u)
  if q.t == "P" then
    local p = q.p or 0
    return "Puntual P = " .. num(abs(p) * u.F) .. " " .. u.uF .. " " .. sentido(q.dir, p)
      .. ", a = " .. num(q.a or 0) .. " " .. LG.u .. " desde i."
  elseif q.t == "M" then
    local m = q.m or 0
    return "Momento M = " .. num(abs(m) * u.F) .. " " .. u.uM .. " "
      .. (m >= 0 and "antihorario" or "horario") .. ", a = " .. num(q.a or 0) .. " " .. LG.u .. " desde i."
  elseif q.t == "m" then
    local m = q.m or 0
    return "Momento repartido m = " .. num(abs(m) * u.F) .. " " .. u.uM .. "/" .. LG.u .. " "
      .. (m >= 0 and "antihorario" or "horario") .. ", de x = " .. num(q.a or 0) .. " a " .. num(q.b or L)
      .. " " .. LG.u .. "."
  elseif q.t == "w" then
    local a, b = q.a or 0, q.b or L
    local w1, w2 = q.w1 or 0, q.w2 or q.w1 or 0
    local tramo
    if a <= 1e-9 * L and b >= L * (1 - 1e-9) then tramo = ", en toda la barra."
    else tramo = ", de x = " .. num(a) .. " a " .. num(b) .. " " .. LG.u .. "." end
    local un = " " .. u.uF .. "/" .. LG.u .. " "
    if abs(w1 - w2) <= 1e-12 * max(abs(w1), abs(w2)) then
      return "Distribuida uniforme w = " .. num(abs(w1) * u.F) .. un .. sentido(q.dir, w1) .. tramo
    end
    local tipo = (w1 == 0 or w2 == 0) and "triangular" or "trapezoidal"
    if w1 * w2 >= 0 then
      return "Distribuida " .. tipo .. " w de " .. num(abs(w1) * u.F) .. " a " .. num(abs(w2) * u.F)
        .. un .. sentido(q.dir, w1 + w2) .. tramo
    end
    return "Distribuida lineal w de " .. num(w1 * u.F) .. " a " .. num(w2 * u.F) .. un
      .. "(+ " .. POSITIVO[q.dir or "GY"] .. ")" .. tramo
  end
  if q.err then
    return "Deformación impuesta ε = δ/L = " .. num(q.du) .. " (error de fabricación)."
  end
  local t = {}
  if (q.du or 0) ~= 0 or (q.dg or 0) == 0 then
    t[1] = "Δu = " .. num(q.du or 0) .. " " .. LG.T .. " (uniforme)"
  end
  if (q.dg or 0) ~= 0 then
    t[#t + 1] = "Δg = " .. num(q.dg) .. " " .. LG.T .. " (gradiente), h = " .. num(q.h) .. " " .. LG.u
  end
  return "Térmica: " .. concat(t, ", ") .. ", α = " .. num(q.alfa or 1.2e-5) .. " 1/" .. LG.T .. "."
end

---------------------------------------------------------------------- 1. datos
local function cap_datos(C)
  local modelo, sis, u = C.modelo, C.sis, C.u
  local B = {}
  H(B, "Nodos")
  local filas = {}
  for i, n in ipairs(modelo.nodos) do filas[i] = { tostring(i), num(n.x), num(n.y) } end
  Tab(B, { "Nodo", "x [" .. LG.u .. "]", "y [" .. LG.u .. "]" }, filas)

  H(B, "Barras: geometría")
  filas = {}
  local f2, rot = {}, {}
  for e, b in ipairs(modelo.barras) do
    local g = sis.geo[e]
    filas[e] = { tostring(e), b.ni .. "-" .. b.nj, num(g.L), num(limpio(g.c, 1)), num(limpio(g.s, 1)),
      b.tipo == "cercha" and "cercha" or "marco" }
    f2[e] = { tostring(e), num(b.E * u.E), num(b.A * u.A), tiene_I(b) and num(b.I * u.I) or "-",
      (g.ri and g.rj) and "i, j" or (g.ri and "i") or (g.rj and "j") or "no" }
  end
  Tab(B, { "Barra", "i-j", "L [" .. LG.u .. "]", "cos", "sen", "Tipo" }, filas)
  H(B, "Barras: sección y rótulas")
  Tab(B, { "Barra", "E [" .. u.uE .. "]", "A [" .. u.uA .. "]", "I [" .. u.uI .. "]", "Rótulas" }, f2)

  local fV = {}
  for e, b in ipairs(modelo.barras) do
    if b.GAs then
      local cor = b.cor
      fV[#fV + 1] = { tostring(e), num(cor.k), cor.nu and num(cor.nu) or "-", num(cor.G * u.E),
        num(cor.k * b.A * u.A), num(Elem.phi(b, sis.geo[e].L)) }
    end
  end
  if #fV > 0 then
    H(B, "Barras: cortante")
    Tab(B, { "Barra", "κ", "ν", "G [" .. u.uE .. "]", "As [" .. u.uA .. "]", "φ" }, fV)
    Pf(B, "As = κ·A, G = E/(2(1+ν)), φ = 12EI/(G·As·L²).")
  end

  H(B, "Apoyos")
  filas = {}
  local notas = {}
  for i, n in ipairs(modelo.nodos) do
    local ap = n.apoyo
    if ap then
      local fila, hay = { tostring(i) }, false
      for k = 1, 3 do
        local g = 3 * (i - 1) + k
        if sis.tg[g] == 2 then
          fila[k + 1] = "fijo"; hay = true
          if sis.presc[g] ~= 0 then
            notas[#notas + 1] = "Asentamiento: " .. etq(g) .. " = " .. num(sis.presc[g])
              .. (k == 3 and " rad." or " " .. LG.u .. ".")
          end
        elseif sis.kres[g] > 0 then
          fila[k + 1] = "resorte"; hay = true
          notas[#notas + 1] = "Resorte en " .. etq(g) .. ": k = " .. num(sis.kres[g] * u.F) .. " "
            .. (k == 3 and (u.uM .. "/rad.") or (u.uF .. "/" .. LG.u .. "."))
        else
          fila[k + 1] = "libre"
        end
      end
      if hay then filas[#filas + 1] = fila end
    end
  end
  Tab(B, { "Nodo", "u (X)", "v (Y)", "θ" }, filas)
  for i = 1, #notas do Pf(B, notas[i]) end

  H(B, "Cargas en nodos")
  filas = {}
  for i = 1, sis.nn do
    local b0 = 3 * (i - 1)
    local fx, fy, mz = sis.carga[b0 + 1], sis.carga[b0 + 2], sis.carga[b0 + 3]
    if fx ~= 0 or fy ~= 0 or mz ~= 0 then
      filas[#filas + 1] = { tostring(i), num(fx * u.F), num(fy * u.F), num(mz * u.F) }
    end
  end
  if #filas > 0 then
    Tab(B, { "Nodo", "Fx [" .. u.uF .. "]", "Fy [" .. u.uF .. "]", "M [" .. u.uM .. "]" }, filas)
    Pf(B, "Signos: X a la derecha, Y hacia arriba, momento antihorario positivo.")
  else
    Pf(B, "No hay cargas en los nodos.")
  end

  H(B, "Cargas en barras")
  local hay = false
  for e, b in ipairs(modelo.barras) do
    for _, q in ipairs(b.cargas or {}) do
      hay = true
      Pf(B, "Barra " .. e .. ": " .. texto_carga(q, sis.geo[e].L, u))
    end
  end
  if not hay then Pf(B, "No hay cargas en las barras.") end
  return B
end

---------------------------------------------------------------------- 2. GDL
local function cap_gdl(C)
  local sis, res = C.sis, C.res
  local cl = res.clasif
  local B = {}
  H(B, "Clasificación")
  if cl.grado == 0 then
    Pf(B, "Estructura isostática.")
  else
    Pf(B, "Estructura hiperestática de grado " .. cl.grado .. ".")
  end
  Ec(B, "incógnitas de fuerza = " .. cl.n_inc)
  Ec(B, "rango de equilibrio = " .. cl.rango)
  Ec(B, "grado = " .. cl.n_inc .. " − " .. cl.rango .. " = " .. cl.grado)

  H(B, "Numeración de grados de libertad")
  Pf(B, "Por nodo: u (según X), v (según Y) y θ (giro antihorario). Los libres se numeran en orden de nodo.")
  local filas, incog, con, elim = {}, {}, {}, false
  for i = 1, sis.nn do
    local fila = { tostring(i) }
    for k = 1, 3 do
      local g = 3 * (i - 1) + k
      if sis.tg[g] == 1 then
        fila[k + 1] = tostring(sis.libre[g])
        incog[#incog + 1] = etq(g)
      elseif sis.tg[g] == 2 then
        fila[k + 1] = "fijo"
        con[#con + 1] = etq(g) .. " = " .. num(sis.presc[g])
      else
        fila[k + 1] = "articulado"
        elim = true
      end
    end
    filas[i] = fila
  end
  Tab(B, { "Nodo", "u", "v", "θ" }, filas)
  if elim then
    Pf(B, "Articulado: a ese nodo no llega rigidez de giro, así que θ se elimina del sistema.")
  end

  H(B, "Conocido")
  if #con > 0 then Ec(B, concat(con, ",  ")) else Pf(B, "Ningún desplazamiento está restringido.") end
  Pf(B, "También se conocen las cargas en los GDL libres.")
  H(B, "Se busca")
  if sis.nf > 0 then
    Pf(B, "Los " .. sis.nf .. " desplazamientos libres: " .. concat(incog, ", ") .. ".")
  else
    Pf(B, "No hay desplazamientos desconocidos: todos los GDL están restringidos o eliminados.")
  end
  Pf(B, "Luego, las fuerzas de barra y las reacciones.")
  return B
end

---------------------------------------------------------------------- 3. barra
local function cap_barra(C, e)
  local u = C.u
  local el = elemento(C, e)
  local b, g = el.b, el.g
  local L, c, s = g.L, g.c, g.s
  local F = u.F
  local ni, nj = C.modelo.nodos[b.ni], C.modelo.nodos[b.nj]
  local dx, dy = nj.x - ni.x, nj.y - ni.y
  local bi = g.ri and g.rj -- biarticulada: solo rigidez axial
  local uk, uf = u.uF .. ", " .. LG.u, u.uF .. ", " .. u.uM
  local B = {}

  H(B, "Geometría")
  Pf(B, "Nodo i = " .. b.ni .. ", nodo j = " .. b.nj .. ". El eje x local va de i a j.")
  Ec(B, "L = √(" .. par(dx) .. "² + " .. par(dy) .. "²) = " .. num(L) .. " " .. LG.u)
  Ec(B, "cos α = " .. par(dx) .. "/" .. num(L) .. " = " .. num(limpio(c, 1)))
  Ec(B, "sen α = " .. par(dy) .. "/" .. num(L) .. " = " .. num(limpio(s, 1)))

  H(B, "Términos de rigidez")
  local EA, EI = el.E * el.A * F, el.E * el.I * F
  Ec(B, "EA = " .. num(EA) .. " " .. u.uF)
  if not bi then Ec(B, "EI = " .. num(EI) .. " " .. u.uF .. "·" .. LG.u .. "²") end
  Ec(B, "EA/L = " .. num(EA) .. "/" .. num(L) .. " = " .. num(EA / L) .. " " .. u.uF .. "/" .. LG.u)
  local phi = el.phi
  if not bi and b.GAs then
    local GAs = b.GAs * F
    Ec(B, "G·As = " .. num(GAs) .. " " .. u.uF)
    Ec(B, "φ = 12EI/(G·As·L²) = 12·" .. num(EI) .. "/(" .. num(GAs) .. "·" .. num(L) .. "²) = " .. num(phi))
    local p1 = "/(1 + " .. num(phi) .. ")"
    Ec(B, "12EI/((1+φ)L³) = 12·" .. num(EI) .. "/" .. num(L) .. "³" .. p1 .. " = "
      .. num(12 * EI / L ^ 3 / (1 + phi)) .. " " .. u.uF .. "/" .. LG.u)
    Ec(B, "6EI/((1+φ)L²) = 6·" .. num(EI) .. "/" .. num(L) .. "²" .. p1 .. " = "
      .. num(6 * EI / L ^ 2 / (1 + phi)) .. " " .. u.uF)
    Ec(B, "(4+φ)EI/((1+φ)L) = (4 + " .. num(phi) .. ")·" .. num(EI) .. "/" .. num(L) .. p1 .. " = "
      .. num((4 + phi) * EI / L / (1 + phi)) .. " " .. u.uM)
    Ec(B, "(2−φ)EI/((1+φ)L) = (2 − " .. num(phi) .. ")·" .. num(EI) .. "/" .. num(L) .. p1 .. " = "
      .. num((2 - phi) * EI / L / (1 + phi)) .. " " .. u.uM)
  elseif not bi then
    Ec(B, "12EI/L³ = 12·" .. num(EI) .. "/" .. num(L) .. "³ = " .. num(12 * EI / L ^ 3) .. " " .. u.uF .. "/" .. LG.u)
    Ec(B, "6EI/L² = 6·" .. num(EI) .. "/" .. num(L) .. "² = " .. num(6 * EI / L ^ 2) .. " " .. u.uF)
    Ec(B, "4EI/L = 4·" .. num(EI) .. "/" .. num(L) .. " = " .. num(4 * EI / L) .. " " .. u.uM)
    Ec(B, "2EI/L = 2·" .. num(EI) .. "/" .. num(L) .. " = " .. num(2 * EI / L) .. " " .. u.uM)
  end

  -- cargas y empotramiento
  local cargas = b.cargas or {}
  if #cargas > 0 then
    H(B, "Cargas de la barra")
    for _, q in ipairs(cargas) do
      Pf(B, texto_carga(q, L, u))
      if q.t == "w" and (q.a or 0) <= 1e-9 * L and (q.b or L) >= L * (1 - 1e-9)
        and (q.w2 or q.w1) == q.w1 then
        local kx, ky = Elem.comp_local(q.dir, c, s)
        local wx, wy = limpio(q.w1 * kx * F, abs(q.w1 * F)), limpio(q.w1 * ky * F, abs(q.w1 * F))
        if wy ~= 0 then
          local a = abs(wy)
          Ec(B, "w perpendicular = " .. num(wy) .. " " .. u.uF .. "/" .. LG.u)
          if not bi then
            Ec(B, "|V0| = wL/2 = " .. num(a) .. "·" .. num(L) .. "/2 = " .. num(a * L / 2))
            Ec(B, "|M0| = wL²/12 = " .. num(a) .. "·" .. num(L) .. "²/12 = " .. num(a * L * L / 12))
          end
        end
        if wx ~= 0 then
          Ec(B, "w axial = " .. num(wx) .. " " .. u.uF .. "/" .. LG.u)
          Ec(B, "|N0| = wL/2 = " .. num(abs(wx)) .. "·" .. num(L) .. "/2 = " .. num(abs(wx) * L / 2))
        end
      elseif q.t == "T" then
        local eps, kap = Elem.termica(q)
        if eps ~= 0 then
          Ec(B, (q.err and "ε = δ/L = " or "ε = α·Δu = ") .. num(eps))
          Ec(B, "N0 = EA·ε = " .. num(EA * eps) .. " " .. u.uF)
        end
        if kap ~= 0 then
          Ec(B, "κ = −α·Δg/h = " .. num(kap) .. " 1/" .. LG.u)
          if not bi then Ec(B, "M0 = EI·κ = " .. num(EI * kap) .. " " .. u.uM) end
        end
      end
    end
  end

  if b.GAs and not bi and #cargas > 0 then
    H(B, "Empotramiento con cortante")
    local sv = {}
    for k, v in pairs(b) do sv[k] = v end
    sv.GAs = nil
    local f00 = Elem.empotramiento(sv, L, c, s)
    local esc = max(maxabs(f00), maxabs(el.f0), 1e-9)
    local a0, b0 = limpio(-f00[3], esc), limpio(f00[6], esc)
    local Mt = Elem.momento_aplicado(b, L)
    Pf(B, "M'i, M'j: momentos en los extremos sin cortante (positivo tracciona −y local). Mt: momento "
      .. "aplicado en la barra.")
    Ec(B, "M'i = " .. num(a0 * F) .. ",  M'j = " .. num(b0 * F) .. ",  Mt = " .. num(Mt * F) .. " " .. u.uM)
    Ec(B, "Mi = (M'i + φ/2·(M'i + M'j + Mt))/(1 + φ)")
    Ec(B, "Mi = (" .. par(a0 * F) .. " + " .. num(phi / 2) .. "·" .. par((a0 + b0 + Mt) * F) .. ")/(1 + "
      .. num(phi) .. ") = " .. num(limpio(-el.f0[3], esc) * F) .. " " .. u.uM)
    Ec(B, "Mj = M'i + M'j − Mi = " .. num(limpio(el.f0[6], esc) * F) .. " " .. u.uM)
    Pf(B, "Los cortantes salen del equilibrio con esos momentos.")
  end

  -- matrices locales
  H(B, "Sistema local")
  if bi then
    Pf(B, "Barra articulada en ambos extremos: solo tiene rigidez axial (±EA/L).")
    Mat(B, "k local", uk, LOCAL, LOCAL, el.kc, F)
    if #cargas > 0 then
      Pf(B, "Las cargas transversales pasan a los extremos como en una viga simple; momentos nulos.")
    else
      Pf(B, "Sin cargas en la barra: f0 = 0.")
    end
    Mat(B, "f0 local", uf, LOCAL, nil, el.fc, F)
  else
    Mat(B, "k local", uk, LOCAL, LOCAL, el.k, F)
    if #cargas == 0 then Pf(B, "Sin cargas en la barra: f0 = 0.") end
    Mat(B, "f0 local", uf, LOCAL, nil, el.f0, F)
    if g.ri or g.rj then
      local r = g.ri and "θi" or "θj"
      H(B, "Condensación de la rótula")
      Pf(B, "Hay rótula en " .. (g.ri and "i" or "j") .. ": el momento en " .. r
        .. " es 0 y ese giro se condensa (r = " .. r .. ").")
      Ec(B, "k* = k − k(:,r)·k(r,:)/k(r,r)")
      Ec(B, "f0* = f0 − k(:,r)·f0(r)/k(r,r)")
      Mat(B, "k condensada", uk, LOCAL, LOCAL, el.kc, F)
      Mat(B, "f0 condensado", uf, LOCAL, nil, el.fc, F)
    end
  end

  H(B, "Transformación a ejes globales")
  local T = {
    { c, s, 0, 0, 0, 0 }, { -s, c, 0, 0, 0, 0 }, { 0, 0, 1, 0, 0, 0 },
    { 0, 0, 0, c, s, 0 }, { 0, 0, 0, -s, c, 0 }, { 0, 0, 0, 0, 0, 1 },
  }
  local glob = etiquetas_barra(el.idx)
  Mat(B, "T", "-", LOCAL, glob, T)
  Ec(B, "k global = T^T·k·T")
  Ec(B, "f0 global = T^T·f0")
  Pf(B, "T^T es la transpuesta de T.")
  local filas = {}
  for a = 1, 6 do
    local gg = el.idx[a]
    local t = C.sis.tg[gg]
    filas[a] = { LOCAL[a], glob[a], t == 1 and tostring(C.sis.libre[gg]) or (t == 2 and "fijo" or "articulado") }
  end
  Tab(B, { "Local", "Global", "N° GDL" }, filas)
  Mat(B, "k global", uk, glob, glob, el.kg, F)
  Mat(B, "f0 global", uf, glob, nil, el.fg, F)
  return B
end

---------------------------------------------------------------------- 4. ensamblaje
local function cap_ensamblaje(C)
  local sis, u, F = C.sis, C.u, C.u.F
  local B = {}
  local nf = sis.nf
  if nf == 0 then
    Pf(B, "No hay GDL libres: no se ensambla K ni F. No hay desplazamientos desconocidos.")
    return B
  end
  -- aportes por GDL libre
  local aporta, f0s = {}, {}
  for f = 1, nf do aporta[f], f0s[f] = {}, 0 end
  for e = 1, sis.nb do
    local el = elemento(C, e)
    local esc = maxabs(el.kg)
    for a = 1, 6 do
      local f = sis.libre[el.idx[a]]
      if f > 0 then
        f0s[f] = f0s[f] + el.fg[a]
        if abs(el.kg[a][a]) > RUIDO * esc or abs(el.fg[a]) > RUIDO * C.escF then
          aporta[f][#aporta[f] + 1] = "B" .. e
        end
      end
    end
  end

  H(B, "Aportes a cada GDL")
  Pf(B, "Cada término de k global se suma en la fila y columna de su GDL.")
  local filas, lab = {}, {}
  for f = 1, nf do
    local g = sis.inv[f]
    lab[f] = etq(g)
    local t = aporta[f]
    if sis.kres[g] > 0 then t[#t + 1] = "resorte" end
    local s = concat(t, ", ", 1, math.min(#t, 5))
    if #t > 5 then s = s .. ", ..." end
    filas[f] = { lab[f], tostring(f), s == "" and "ninguno" or s }
  end
  Tab(B, { "GDL", "N°", "Aportan" }, filas)
  for f = 1, nf do
    local g = sis.inv[f]
    if sis.kres[g] > 0 then
      Ec(B, "K(" .. f .. "," .. f .. ") incluye resorte " .. num(sis.kres[g] * F))
    end
  end

  H(B, "Matriz de rigidez K")
  if nf <= MAX_K then
    Mat(B, "K", u.uF .. ", " .. LG.u, lab, lab, sis.K, F)
  else
    Pf(B, "K es de " .. nf .. "×" .. nf .. ": es muy grande para mostrarla completa (máximo " .. MAX_K .. ").")
  end

  H(B, "Vector de cargas F")
  Ec(B, "F = P − F0 − Kls·ds")
  Pf(B, "P: cargas nodales. F0: suma de f0 global. Kls·ds: efecto de los asentamientos.")
  local esc = C.escF
  esc = maxabs(sis.F, maxabs(f0s, esc))
  filas = {}
  for f = 1, nf do
    local P = sis.carga[sis.inv[f]]
    -- -Kls*ds = F - P + F0 (lo ensambla el solver)
    local asn = sis.F[f] - P + f0s[f]
    filas[f] = { lab[f], num(limpio(P, esc) * F), num(limpio(-f0s[f], esc) * F),
      num(limpio(asn, esc) * F), num(limpio(sis.F[f], esc) * F) }
  end
  Tab(B, { "GDL", "P", "−F0", "−Kls·ds", "F" }, filas)
  Pf(B, "Unidades: " .. u.uF .. " en u, v; " .. u.uM .. " en θ.")
  local Fv = {}
  for f = 1, nf do Fv[f] = limpio(sis.F[f], esc) end
  Mat(B, "F", u.uF .. ", " .. u.uM, lab, nil, Fv, F)
  return B
end

---------------------------------------------------------------------- 5. desplazamientos
local function desp(res, g)
  local nodo = floor((g - 1) / 3) + 1
  local d = res.d[nodo]
  local k = g - 3 * (nodo - 1)
  if k == 1 then return d.ux elseif k == 2 then return d.uy end
  return d.rz
end

local function cap_desplazamientos(C)
  local sis, res, u = C.sis, C.res, C.u
  local B = {}
  local nf = sis.nf
  local escT, escR = 0, 0
  for i = 1, sis.nn do
    local d = res.d[i]
    escT = max(escT, abs(d.ux), abs(d.uy))
    escR = max(escR, abs(d.rz or 0))
  end
  local esc = max(escT, escR)
  if nf > 0 then
    H(B, "Solución del sistema")
    Ec(B, "K·d = F")
    Pf(B, "Se resuelve por eliminación de Gauss.")
    local m, lab = {}, {}
    for f = 1, nf do
      local g = sis.inv[f]
      lab[f] = etq(g)
      -- solo se anula el ruido muy por debajo del mayor desplazamiento
      m[f] = { limpio(desp(res, g), esc * 1e-3) }
    end
    B[#B + 1] = { t = "mat", s = "d", u = LG.u .. ", rad", fil = lab, col = { "" }, m = m }
  else
    Pf(B, "No hay desplazamientos desconocidos: todos son conocidos (apoyos).")
  end
  H(B, "Desplazamientos de los nodos")
  local filas = {}
  for i = 1, sis.nn do
    local d = res.d[i]
    local ux, uy = limpio(d.ux, esc), limpio(d.uy, esc)
    filas[i] = { tostring(i), num(ux * u.D), num(uy * u.D),
      d.rz and num(limpio(d.rz, esc)) or "-" }
  end
  Tab(B, { "Nodo", "u [" .. u.uD .. "]", "v [" .. u.uD .. "]", "θ [rad]" }, filas)
  Pf(B, "u positivo a la derecha, v hacia arriba, θ antihorario. Un guion indica giro articulado.")
  return B
end

---------------------------------------------------------------------- 6. fuerzas de barra
local function cap_fuerzas(C)
  local sis, res, u, F = C.sis, C.res, C.u, C.u.F
  local B = {}
  Ec(B, "d local = T·d global")
  Ec(B, "f = k·d + f0")
  Pf(B, "f son las fuerzas que los nodos ejercen sobre la barra. N positivo es tracción; M positivo tracciona la cara −y local.")
  local escd = 0
  for e = 1, sis.nb do escd = maxabs(res.barras[e].dl, escd) end
  for e = 1, sis.nb do
    local b, g, rb = C.modelo.barras[e], sis.geo[e], res.barras[e]
    H(B, "Barra " .. e .. " (" .. b.ni .. "-" .. b.nj .. ")")
    local dl = {}
    for a = 1, 6 do dl[a] = { limpio(rb.dl[a], escd) } end
    if (g.ri or g.rj) then
      if tiene_I(b) then
        Pf(B, "El giro en la rótula es el propio de la barra (recuperado).")
      else
        dl[3], dl[6] = { 0 }, { 0 }
        Pf(B, "Barra sin I: los giros de extremo no intervienen (se anotan 0).")
      end
    end
    B[#B + 1] = { t = "mat", s = "d local", u = LG.u .. ", rad", fil = LOCAL, col = { "" }, m = dl }
    local fl = {}
    for a = 1, 6 do fl[a] = limpio(rb.fl[a], C.escF) end
    Mat(B, "f = k·d + f0", u.uF .. ", " .. u.uM, LOCAL, nil, fl, F)
    local filas = {}
    for k, x in ipairs({ 0, rb.L }) do
      local N, V, M = E.eval(res, e, x)
      filas[k] = { k == 1 and ("i (" .. b.ni .. ")") or ("j (" .. b.nj .. ")"),
        num(limpio(N, C.escF) * F), num(limpio(V, C.escF) * F), num(limpio(M, C.escF) * F) }
    end
    Tab(B, { "Extremo", "N [" .. u.uF .. "]", "V [" .. u.uF .. "]", "M [" .. u.uM .. "]" }, filas)
  end
  return B
end

---------------------------------------------------------------------- 7. reacciones
local function cap_reacciones(C)
  local sis, res, u, F = C.sis, C.res, C.u, C.u.F
  local B = {}
  Ec(B, "R = Σ(f global de barras) − carga nodal")
  Ec(B, "Resorte: R = −k·d")
  local suma = {} -- suma[g] = terminos de las barras que llegan al GDL g
  for e = 1, sis.nb do
    local rb = res.barras[e]
    local fg = Elem.a_global(rb.fl, rb.c, rb.s)
    local idx = gdl_barra(C.modelo.barras[e])
    for a = 1, 6 do
      local g = idx[a]
      suma[g] = suma[g] or {}
      suma[g][#suma[g] + 1] = fg[a]
    end
  end
  local NOM = { "Rx", "Ry", "M" }
  local filas = {}
  for i = 1, sis.nn do
    local r = res.reac[i]
    if r then
      H(B, "Nodo " .. i)
      local val = { r.rx, r.ry, r.mz }
      local fila = { tostring(i) }
      for k = 1, 3 do
        local g = 3 * (i - 1) + k
        local un = k == 3 and u.uM or u.uF
        local rot = NOM[k] .. i
        local v = limpio(val[k], C.escF) * F
        if sis.tg[g] == 2 then
          local t = {}
          for n, x in ipairs(suma[g] or {}) do t[n] = par(limpio(x, C.escF) * F) end
          local s = concat(t, " + ")
          if sis.carga[g] ~= 0 then s = s .. " − " .. par(sis.carga[g] * F) end
          if #t > 1 or sis.carga[g] ~= 0 then s = s .. " = " .. num(v) else s = num(v) end
          Ec(B, rot .. " = " .. s .. " " .. un)
          fila[k + 1] = num(v)
        elseif sis.kres[g] > 0 then
          Ec(B, rot .. " = −" .. num(sis.kres[g] * F) .. "·" .. par(desp(res, g)) .. " = " .. num(v) .. " " .. un)
          fila[k + 1] = num(v)
        else
          fila[k + 1] = "-"
        end
      end
      filas[#filas + 1] = fila
    end
  end
  H(B, "Resumen de reacciones")
  Tab(B, { "Nodo", "Rx [" .. u.uF .. "]", "Ry [" .. u.uF .. "]", "M [" .. u.uM .. "]" }, filas)
  Pf(B, "Positivas: a la derecha, hacia arriba y antihorario.")
  return B
end

---------------------------------------------------------------------- 8. comprobacion
-- Error del extremo j (res.barras[e].verif) frente a la magnitud de u, v, θ en toda la barra.
-- No se usa verif.rel: con θ nulo en extremos y centro divide ruido entre ruido.
local function continuidad(res, e)
  local rb = res.barras[e]
  local sv, sth, su = 0, 0, 0
  for k = 0, 8 do
    local _, _, _, th, v, ux = E.eval(res, e, rb.L * k / 8)
    sv, sth, su = max(sv, abs(v)), max(sth, abs(th)), max(su, abs(ux))
  end
  sth = max(sth, sv / rb.L)
  -- piso absoluto de 1e-12 (m, rad) para barras que no se mueven
  local rel = max(rb.verif.v / max(sv, 1e-6), rb.verif.th / max(sth, 1e-6), rb.verif.u / max(su, 1e-6))
  return rel <= TOL, rel
end

local function cap_comprobacion(C)
  local sis, res, u, F = C.sis, C.res, C.u, C.u.F
  local B = {}
  local function juicio(ok, s) add(B, ok and "ok" or "mal", s) end

  H(B, "Sistema K·d = F")
  if sis.nf > 0 then
    local peor, esc = 0, max(1, maxabs(sis.F))
    for f = 1, sis.nf do
      local sm, mag = -sis.F[f], 0
      for j = 1, sis.nf do
        local t = sis.K[f][j] * desp(res, sis.inv[j])
        sm = sm + t
        mag = mag + abs(t)
      end
      peor = max(peor, abs(sm))
      esc = max(esc, mag)
    end
    juicio(peor <= TOL * esc, "máx|K·d − F| = " .. num(limpio(peor, esc) * F))
  else
    juicio(true, "No hay incógnitas: no hay residuo que revisar.")
  end

  H(B, "Equilibrio global")
  Pf(B, "Cargas más reacciones. Momentos respecto al origen (0, 0).")
  local sF, sM = 1, 1
  for i, n in ipairs(C.modelo.nodos) do
    local b0 = 3 * (i - 1)
    local r = res.reac[i]
    local fx, fy, mz = abs(sis.carga[b0 + 1]), abs(sis.carga[b0 + 2]), abs(sis.carga[b0 + 3])
    if r then fx, fy, mz = fx + abs(r.rx), fy + abs(r.ry), mz + abs(r.mz) end
    sF = sF + fx + fy
    sM = sM + mz + abs(n.x) * fy + abs(n.y) * fx
  end
  for e = 1, sis.nb do
    local rb, g = res.barras[e], sis.geo[e]
    local _, _, _, sf, sm = Elem.resultante(C.modelo.barras[e], rb.xi, rb.yi, g.c, g.s, g.L)
    sF, sM = sF + sf, sM + sm
  end
  local eq = res.equilibrio
  local function linea(nom, v, esc, un)
    juicio(abs(v) <= TOL * esc, nom .. " = " .. num(limpio(v, esc) * F) .. " " .. un)
  end
  linea("ΣFx", eq.fx, sF, u.uF)
  linea("ΣFy", eq.fy, sF, u.uF)
  linea("ΣM", eq.m, sM, u.uM)

  H(B, "Continuidad de cada barra")
  Pf(B, "Al integrar desde i se debe llegar a u, v y θ del extremo j.")
  for e = 1, sis.nb do
    local ok, rel = continuidad(res, e)
    juicio(ok, "Barra " .. e .. (ok and ": cumple." or (": error relativo " .. num(rel))))
  end
  return B
end

---------------------------------------------------------------------- API
function R.aplica(modelo, res)
  if not res then return false, "Primero hay que poder resolver la estructura." end
  return true
end

-- Solo arma los titulos; cada capitulo se compone al llamar a bloques().
function R.generar(modelo, res, u)
  local ctx = contexto(modelo, res, u)
  local caps = {}
  local function cap(titulo, fn, arg)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(ctx(), arg) end }
  end
  cap("Datos", cap_datos)
  cap("Grados de libertad", cap_gdl)
  for e, b in ipairs(modelo.barras) do
    cap("Barra " .. e .. " (" .. b.ni .. "-" .. b.nj .. ")", cap_barra, e)
  end
  cap("Ensamblaje", cap_ensamblaje)
  cap("Desplazamientos", cap_desplazamientos)
  cap("Fuerzas de barra", cap_fuerzas)
  cap("Reacciones", cap_reacciones)
  cap("Comprobación", cap_comprobacion)
  -- sistema que resuelve el metodo, en unidades internas (boton CAS)
  local function sistema()
    local C = ctx()
    local sis = C.sis
    local x, lab, clase = {}, {}, {}
    for f = 1, sis.nf do
      local g = sis.inv[f]
      x[f] = desp(C.res, g) or 0
      lab[f] = etq(g)
      clase[f] = (g % 3 == 0) and 2 or 1      -- 1 traslaciones, 2 giros
    end
    return { A = sis.K, b = sis.F, x = x, etq = lab, clase = clase,
             nombre = "K·d = F", incognitas = "GDL libres", vacio = "grados de libertad libres" }
  end
  return { metodo = R.nombre, caps = caps, sistema = sistema }
end

return R
