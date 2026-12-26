-- tests/test_macaulay.lua: memoria del metodo de Macaulay (src/metodos/macaulay.lua).
-- La referencia es rigidez (S.resolver y core.esfuerzos).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_macaulay.lua
local S = require("core.solver")
local E = require("core.esfuerzos")
local R = require("metodos.macaulay")
local abs, max = math.abs, math.max

local total, fallos = 0, 0
local function cierto(nombre, cond, detalle)
  total = total + 1
  if not cond then
    fallos = fallos + 1
    if fallos <= 40 then print("  FALLA " .. nombre .. (detalle and (" (" .. tostring(detalle) .. ")") or "")) end
  end
end
local function cerca(nombre, v, e, tol, esc)
  if type(v) ~= "number" then return cierto(nombre, false, "no es numero: " .. tostring(v)) end
  local den = max(abs(e), esc or 0, 1e-12)
  cierto(nombre, abs(v - e) <= (tol or 1e-6) * den, "obtenido " .. v .. " esperado " .. e)
end

local U1 = { F = 1, uF = "kN", uM = "kN·m", E = 1e-6, uE = "GPa", A = 1e4, uA = "cm²", I = 1e8, uI = "cm4",
  D = 1000, uD = "mm" }
local UN = { F = 1000, uF = "N", uM = "N·m", E = 1000, uE = "Pa", A = 1, uA = "m²", I = 1, uI = "m4",
  D = 1, uD = "m" }

---------------------------------------------------------------------- esquema
local function texto_ok(nombre, s)
  local bien = type(s) == "string" and s ~= ""
  if bien and s ~= "-" then
    local l = " " .. s:lower() .. " "
    bien = not (l:find("[^%a]nan[^%a]") or l:find("[^%a]inf[^%a]") or l:find("%-0[^%.%de]")
      or l:find("%-0$") or l:find("−0[^%.%d]"))
  end
  cierto(nombre .. ": texto valido", bien, s)
end

local function esquema(nombre, B)
  cierto(nombre .. ": hay bloques", type(B) == "table" and #B > 0)
  for _, b in ipairs(B) do
    if b.t == "h" or b.t == "p" or b.t == "ec" or b.t == "ok" or b.t == "mal" then
      texto_ok(nombre, b.s)
    elseif b.t == "tab" then
      cierto(nombre .. ": columnas", #b.cab >= 1 and #b.cab <= 6)
      for _, c in ipairs(b.cab) do texto_ok(nombre, c) end
      for _, f in ipairs(b.filas) do
        cierto(nombre .. ": largo de fila", #f == #b.cab, #f .. "/" .. #b.cab)
        for _, c in ipairs(f) do texto_ok(nombre, c) end
      end
    elseif b.t == "mat" then
      texto_ok(nombre, b.s); texto_ok(nombre, b.u)
      cierto(nombre .. ": filas de " .. b.s, #b.m == #b.fil)
      for _, f in ipairs(b.m) do
        cierto(nombre .. ": columnas de " .. b.s, #f == #b.col, #f .. "/" .. #b.col)
        for _, v in ipairs(f) do
          cierto(nombre .. ": numero en " .. b.s, type(v) == "number" and v == v and abs(v) < math.huge
            and not (v == 0 and 1 / v < 0), v)
        end
      end
    else
      cierto(nombre .. ": tipo de bloque", false, b.t)
    end
  end
end

local function mat(B, s) for _, b in ipairs(B) do if b.t == "mat" and b.s == s then return b end end end
local function tabla(B, cab1)
  for _, b in ipairs(B) do if b.t == "tab" and b.cab[1] == cab1 then return b end end
end
local function texto(B)
  local t = {}
  for _, b in ipairs(B) do
    if b.s then t[#t + 1] = b.s end
    if b.t == "tab" then for _, f in ipairs(b.filas) do t[#t + 1] = table.concat(f, " | ") end end
  end
  return table.concat(t, "\n")
end

---------------------------------------------------------------------- lectura de textos
local function mac(x, a, n) if x > a then return (x - a) ^ n end return 0 end
local function traducir(s)
  s = s:gsub("<x%-([%d%.]+e?[%+%-]?%d*)>%^(%d)", "m(x,%1,%2)")
  s = s:gsub("<x>%^(%d)", "m(x,0,%1)")
  return (s:gsub("EIα", "EIa"):gsub("−", "-"):gsub("·", "*"))
end
-- evalua una expresion mostrada (con sus corchetes) con las variables de env
local function expr(s, env, x)
  local f = loadstring("return " .. traducir(s))
  if not f then return nil end
  local e = { m = mac, x = x }
  for k, v in pairs(env or {}) do e[k] = v end
  setfenv(f, e)
  local ok, v = pcall(f)
  if ok then return v end
end
-- suma de los valores absolutos de los terminos (escala de la cancelacion)
local function magnitud(s, env, x)
  local mag = 0
  for t in (s .. " + "):gmatch("(.-) [%+%-] ") do mag = mag + abs(expr(t, env, x) or 0) end
  return mag
end

---------------------------------------------------------------------- referencia: rigidez
local function orden_x(m)
  local o = {}
  for i = 1, #m.nodos do o[i] = i end
  table.sort(o, function(a, b) return m.nodos[a].x < m.nodos[b].x end)
  return o
end
-- v, θ, M de la viga en la abscisa X (desde el extremo izquierdo); izq = lado izquierdo de un nodo
local function exacto(m, res, X, izq)
  local o = orden_x(m)
  local X0 = m.nodos[o[1]].x
  X = X + X0
  for e, b in ipairs(m.barras) do
    local x0, x1 = m.nodos[b.ni].x, m.nodos[b.nj].x
    local s = x1 > x0 and 1 or -1
    local a, z = math.min(x0, x1), max(x0, x1)
    if (X > a + 1e-9 and X < z - 1e-9) or (abs(X - a) <= 1e-9 and (not izq or a == X0))
        or (abs(X - z) <= 1e-9 and (izq or z == m.nodos[o[#o]].x)) then
      local d = (X - x0) * s
      d = math.min(max(d, 0), (x1 - x0) * s)
      local _, _, M, th, v = E.eval(res, e, d)
      return v * s, th, s * M
    end
  end
  error("fuera de la viga " .. X)
end

---------------------------------------------------------------------- revision completa
local TITULOS = { "Datos", "Reacciones y cargas", "M(x) en una línea", "Integración", "Condiciones y constantes",
  "Giro y flecha", "Comprobación" }
local max_sobrantes, con_rotulas, con_sistema = 0, 0, 0

local function ec(B, ini)
  for _, b in ipairs(B) do
    if b.t == "ec" and b.s:sub(1, #ini) == ini then return b.s:sub(#ini + 1) end
  end
end

local function revisar(nombre, m, u)
  u = u or U1
  local res, err = S.resolver(m)
  if not res then return cierto(nombre .. ": resolver", false, err and err.msg) end
  local si, por = R.aplica(m, res)
  cierto(nombre .. ": aplica", si == true, por)
  if not si then return end
  local ok, doc = pcall(R.generar, m, res, u)
  if not ok then return cierto(nombre .. ": generar", false, doc) end
  cierto(nombre .. ": capitulos", doc.metodo == "Macaulay" and #doc.caps == 7, #doc.caps)
  local caps = {}
  for i, c in ipairs(doc.caps) do
    cierto(nombre .. ": titulo", c.titulo == TITULOS[i] and type(c.bloques) == "function", c.titulo)
    local okc, B = pcall(c.bloques)
    if not okc then return cierto(nombre .. ": " .. c.titulo, false, B) end
    esquema(nombre .. "/" .. c.titulo, B)
    for _, b in ipairs(B) do cierto(nombre .. ": sin mal", b.t ~= "mal", b.s) end
    caps[i] = B
  end
  local F = u.F
  local o = orden_x(m)
  local X0 = m.nodos[o[1]].x
  local L = m.nodos[o[#o]].x - X0
  local EI = m.barras[1].E * m.barras[1].I

  -- puntos de muestreo: lejos de los nodos y de las cargas (ahi hay saltos)
  local quiebres = {}
  for _, n in ipairs(m.nodos) do quiebres[#quiebres + 1] = n.x - X0 end
  for _, b in ipairs(m.barras) do
    local x0, x1 = m.nodos[b.ni].x - X0, m.nodos[b.nj].x - X0
    local s = x1 > x0 and 1 or -1
    for _, q in ipairs(b.cargas or {}) do
      if q.a then quiebres[#quiebres + 1] = x0 + s * q.a end
      if q.b then quiebres[#quiebres + 1] = x0 + s * q.b end
    end
  end
  local xs = {}
  for k = 0, 96 do
    local x, libre = L * (k + 0.37) / 97, true
    for _, q in ipairs(quiebres) do if abs(x - q) < 1e-3 then libre = false end end
    if libre then xs[#xs + 1] = x end
  end

  local ev, et, eM = 1e-9, 1e-9, 1e-3
  for k = 0, 400 do
    local v, th, M = exacto(m, res, L * k / 400)
    ev, et, eM = max(ev, abs(v)), max(et, abs(th)), max(eM, abs(M))
  end

  -- constantes mostradas
  local env, alfa, nc, nh = {}, {}, 0, 0
  for _, f in ipairs(tabla(caps[5], "Constante").filas) do
    local j = f[1]:match("^α(%d+)$")
    if j then
      alfa[tonumber(j)] = tonumber(f[2])
    else
      env[(f[1]:gsub("α", "a"))] = tonumber(f[2])
      nc = nc + 1
      if f[1]:find("^EIα") then nh = nh + 1 end
    end
  end
  cierto(nombre .. ": constantes", nc == 2 + nh and #alfa == nh, nc)
  if nh > 0 then con_rotulas = con_rotulas + 1 end

  -- rotulas internas del modelo y sus saltos segun la rigidez
  local rot = {}
  for k = 2, #o - 1 do
    local i, rig = o[k], 0
    for _, b in ipairs(m.barras) do
      if (b.ni == i and not b.rot_i) or (b.nj == i and not b.rot_j) then rig = rig + 1 end
    end
    if rig < 2 then rot[#rot + 1] = m.nodos[i].x - X0 end
  end
  cierto(nombre .. ": una α por rótula", nh == #rot, nh .. "/" .. #rot)
  for j, x in ipairs(rot) do
    if alfa[j] then
      local _, ti = exacto(m, res, x, true)
      local _, td = exacto(m, res, x, false)
      cerca(nombre .. ": salto α" .. j, alfa[j], td - ti, 1e-4, et)
      cerca(nombre .. ": EIα" .. j, env["EIa" .. j], (td - ti) * EI * F, 1e-4, et * EI * F)
    end
  end

  -- las expresiones: M(x), integracion (con constantes) y finales
  local sM, sK = ec(caps[3], "M(x) = "), ec(caps[3], "EI·κ(x) = ")
  local th1, v1 = ec(caps[4], "EI·θ = "), ec(caps[4], "EI·v = ")
  local th2, v2 = ec(caps[6], "EI·θ = "), ec(caps[6], "EI·v = ")
  cierto(nombre .. ": expresiones", sM and th1 and v1 and th2 and v2)
  if not (sM and th1 and v1 and th2 and v2) then return end
  cerca(nombre .. ": EI", tonumber((ec(caps[6], "EI = ") or ""):match("^%S+")), EI * F, 1e-4)
  local hay_T = false
  for _, b in ipairs(m.barras) do
    for _, q in ipairs(b.cargas or {}) do if q.t == "T" and (q.dg or 0) ~= 0 then hay_T = true end end
  end
  cierto(nombre .. ": curvatura aparte", (sK ~= nil) == hay_T, sK)
  local malM, malT, malV = 0, 0, 0
  local function mira(nom, a, z, tol, esc)
    if not a or abs(a - z) > tol * max(abs(z), esc) then
      cerca(nombre .. ": " .. nom, a, z, tol, esc)
      return 1
    end
    total = total + 1
    return 0
  end
  for _, x in ipairs(xs) do
    local v, th, M = exacto(m, res, x)
    if malM == 0 then
      malM = mira("M(" .. x .. ") " .. sM, expr(sM, nil, x), M * F, 1e-4, max(eM * F * 0.1, magnitud(sM, nil, x) * 2e-2))
    end
    for _, p in ipairs({ { th2, nil }, { th1, env } }) do
      if malT == 0 then
        local a = expr(p[1], p[2], x)
        malT = mira("θ(" .. x .. ") " .. p[1], a and a / (EI * F), th, 1e-4,
          max(et, magnitud(p[1], p[2], x) / (EI * F) * 2e-2))
      end
    end
    for _, p in ipairs({ { v2, nil }, { v1, env } }) do
      if malV == 0 then
        local a = expr(p[1], p[2], x)
        malV = mira("v(" .. x .. ") " .. p[1], a and a / (EI * F), v, 1e-4,
          max(ev, magnitud(p[1], p[2], x) / (EI * F) * 2e-2))
      end
    end
  end

  -- la tabla de terminos suma lo mismo que la linea de M(x)
  local ttab
  for _, b in ipairs(caps[2]) do
    if b.t == "tab" and b.cab[1] == "a [m]" and not ttab then ttab = b end
  end
  if ttab and ttab.filas[1][2]:sub(1, 1) ~= "T" then
    for _, x in ipairs({ 0.213 * L, 0.587 * L, 0.911 * L }) do
      local s, mag = 0, 0
      for _, f in ipairs(ttab.filas) do
        local t = expr(f[3], nil, x)
        s, mag = s + t, mag + abs(t)
      end
      cerca(nombre .. ": tabla de términos", s, expr(sM, nil, x), 1e-5, max(mag * 0.1, eM * F * 0.1))
    end
  end

  -- condiciones: la ecuacion numerica se cumple y la condicion con las expresiones finales
  local usadas, sobrantes, fase, frase, texto_p = 0, 0, nil, nil, nil
  for _, b in ipairs(caps[5]) do
    if b.t == "h" then
      fase = b.s:find("sobrantes") and "s" or (b.s:find("usadas") and "u" or nil)
    elseif b.t == "p" and b.s:find("^%d+%) ") then
      frase, texto_p = false, b.s
    elseif b.t == "ec" and frase == false then
      frase = b.s
      local c, x1, val = b.s:match("^(.-)%((%S-)%) = (%S+)")
      cierto(nombre .. ": condicion legible", c == "v" or c == "θ", b.s)
      local x = tonumber(x1)
      if c == "v" then
        cerca(nombre .. ": condicion " .. b.s, expr(v2, nil, x) / (EI * F), tonumber(val), 3e-4,
          max(ev, magnitud(v2, nil, x) / (EI * F) * 2e-2))
      elseif c == "θ" then
        local izq = texto_p:find("izquierdo") or (not texto_p:find("derecho") and abs(x - L) < 1e-3)
        local xx = x + (izq and -1e-7 or 1e-7)
        cerca(nombre .. ": condicion " .. b.s .. " " .. texto_p, expr(th2, nil, xx) / (EI * F), tonumber(val), 3e-4,
          max(et, magnitud(th2, nil, xx) / (EI * F) * 2e-2))
      end
    elseif b.t == "ec" and frase then
      local izqd, derd = b.s:match("^(.-) = (.*)$")
      local a, z = expr(izqd, env), tonumber(derd)
      cierto(nombre .. ": ecuacion legible", a and z, b.s)
      if a and z then
        cerca(nombre .. ": ecuacion " .. b.s, a, z, 3e-5, max(magnitud(izqd, env), abs(z), eM * F * 1e-3))
      end
      if fase == "u" then usadas = usadas + 1 else sobrantes = sobrantes + 1 end
      frase = nil
    end
  end
  cierto(nombre .. ": condiciones usadas", usadas == 2 + nh, usadas .. "/" .. (2 + nh))
  max_sobrantes = max(max_sobrantes, sobrantes)
  local noks, notas = 0, 0
  for _, b in ipairs(caps[5]) do
    if b.t == "ok" then
      if b.s:find("^M%(") then notas = notas + 1 else noks = noks + 1 end
    elseif b.t == "p" and b.s:find("momento aplicado junto") then
      notas = notas + 1
    end
  end
  cierto(nombre .. ": ok por sobrante", noks == sobrantes, noks .. "/" .. sobrantes)
  cierto(nombre .. ": M en cada rótula", notas == nh, notas .. "/" .. nh)
  local hiper = texto(caps[2]):find("hiperestática", 1, true) ~= nil
  cierto(nombre .. ": origen de reacciones", hiper == (sobrantes > 0))

  -- reacciones
  for _, f in ipairs(caps[2]) do
    if f.t == "tab" and f.cab[3] and f.cab[3]:find("^Ry") then
      for _, fila in ipairs(f.filas) do
        local i = tonumber(fila[1])
        if fila[3] ~= "-" then cerca(nombre .. ": Ry " .. i, tonumber(fila[3]), res.reac[i].ry * F, 1e-4, eM * F * 1e-2) end
        if fila[4] ~= "-" then cerca(nombre .. ": M " .. i, tonumber(fila[4]), res.reac[i].mz * F, 1e-4, eM * F * 1e-2) end
      end
    end
  end

  -- tabla de nodos
  local tn = tabla(caps[6], "Nodo")
  cierto(nombre .. ": todos los nodos", #tn.filas >= #m.nodos)
  for _, f in ipairs(tn.filas) do
    local i, lado = f[1]:match("^(%d+) ?(%a*)$")
    i = tonumber(i)
    local v, th = exacto(m, res, m.nodos[i].x - X0, lado == "izq")
    cerca(nombre .. ": x nodo " .. f[1], tonumber(f[2]), m.nodos[i].x - X0, 1e-4, L)
    cerca(nombre .. ": θ nodo " .. f[1], tonumber(f[3]), th, 1e-4, et)
    cerca(nombre .. ": v nodo " .. f[1], tonumber(f[4]), v * u.D, 1e-4, ev * u.D)
  end

  -- flecha maxima contra muestreo fino
  local vmax = 0
  for k2 = 0, 4000 do
    local v = exacto(m, res, L * k2 / 4000)
    if abs(v) > abs(vmax) then vmax = v end
  end
  local mostrado, sust, env_EI
  for _, b in ipairs(caps[6]) do
    if b.t == "ec" then
      local a, z = b.s:match("^v máx = (%S+) " .. u.uD .. " en x = (%S+) m$")
      if a then mostrado = { v = tonumber(a) / u.D, x = tonumber(z) } end
      local s = b.s:match("^EI·v = (.*)$")
      if s and not s:find("x", 1, true) then
        if s:find(u.uF, 1, true) then env_EI = tonumber((s:match("^(%S+)"))) else sust = s end
      end
    end
  end
  if mostrado then
    cierto(nombre .. ": flecha maxima >= muestreo", abs(mostrado.v) >= abs(vmax) * (1 - 2e-4),
      mostrado.v .. " " .. vmax)
    cerca(nombre .. ": flecha maxima = muestreo", abs(mostrado.v), abs(vmax), 2e-3, ev)
    local v0 = exacto(m, res, math.min(mostrado.x, L))
    cerca(nombre .. ": flecha en x máx", mostrado.v, v0, 3e-3, ev)
    cierto(nombre .. ": sustitucion", sust and env_EI, sust)
    if sust and env_EI then
      cerca(nombre .. ": sustitucion evaluada " .. sust, expr(sust), env_EI, 2e-4,
        max(abs(env_EI), magnitud(sust) * 2e-2))
    end
  else
    cierto(nombre .. ": sin flecha maxima solo si no hay flecha", abs(vmax) <= 1e-9, vmax)
  end

  local nok = 0
  for _, b in ipairs(caps[7]) do if b.t == "ok" then nok = nok + 1 end end
  cierto(nombre .. ": comprobacion ok", nok == 1, nok)

  -- sistema (unidades internas)
  local n = 2 + nh
  if n <= 12 then
    con_sistema = con_sistema + 1
    local sis = doc.sistema()
    cierto(nombre .. ": sistema", #sis.x == n and #sis.A == n and #sis.b == n)
    for i = 1, n do
      local r, mag = -sis.b[i], abs(sis.b[i])
      for j = 1, n do
        r = r + sis.A[i][j] * sis.x[j]
        mag = mag + abs(sis.A[i][j] * sis.x[j])
      end
      cerca(nombre .. ": sistema fila " .. i, r, 0, 1e-8, max(mag, 1e-3))
    end
    for i = 1, n do
      local etq = i <= 2 and ("C" .. i) or ("EIα" .. (i - 2))
      cierto(nombre .. ": etiqueta", sis.etq[i] == etq, sis.etq[i])
      cierto(nombre .. ": clase", sis.clase[i] == (i == 2 and 2 or 1))
      cerca(nombre .. ": constante " .. etq, env[(etq:gsub("α", "a"))], sis.x[i] * F, 1e-5, eM * F * L * 1e-3)
    end
  else
    cierto(nombre .. ": sin sistema grande", doc.sistema == nil)
  end
  return caps, res, env, mostrado, sM
end

---------------------------------------------------------------------- modelos
local EMP = { ux = true, uy = true, rz = true }
local PIN = { ux = true, uy = true }
local ROD = { uy = true }
local function modelo(nodos, barras)
  local m = { ver = 1, nodos = {}, barras = {} }
  for i, n in ipairs(nodos) do m.nodos[i] = { x = n[1], y = n[2], apoyo = n[3], carga = n[4] } end
  for i, b in ipairs(barras) do
    local t = { ni = b[1], nj = b[2], tipo = "portico", E = 2e8, A = 0.01, I = 1e-4, cargas = {} }
    for k, v in pairs(b[3] or {}) do t[k] = v end
    m.barras[i] = t
  end
  return m
end
local function w(v, a, b, v2, dir) return { t = "w", a = a or 0, b = b, w1 = v, w2 = v2 or v, dir = dir or "GY" } end
local function P(p, a, dir) return { t = "P", a = a, p = p, dir = dir or "GY" } end

local function v_de(caps, nodo)
  for _, f in ipairs(tabla(caps[6], "Nodo").filas) do
    if f[1] == nodo then return tonumber(f[4]), tonumber(f[3]) end
  end
end
local EI = 2e8 * 1e-4

print("== valores de libro")
for _, u in ipairs({ U1, UN }) do
  local s = u == UN and " (N)" or ""
  local m = modelo({ { 0, 0, PIN }, { 6, 0, ROD } }, { { 1, 2, { cargas = { w(-10, 0, 6) } } } })
  local c, _, env, mx, sM = revisar("simple con w" .. s, m, u)
  cerca("flecha 5wL^4/384EI" .. s, mx.v, -5 * 10 * 6 ^ 4 / (384 * EI), 1e-4)
  cerca("x = L/2", mx.x, 3, 1e-4)
  cerca("C1 = -wL^3/24" .. s, env.C1, -10 * 216 / 24 * u.F, 1e-6)
  cerca("C2 = 0", env.C2, 0, 1e-9, 1)
  cierto("w hasta el final: sin segundo término", sM == (u == U1 and "30·<x>^1 - 5·<x>^2"
    or "30000·<x>^1 - 5000·<x>^2"), sM)
  cierto("isostática", texto(c[2]):find("isostática", 1, true))
  cierto("θ = 0", texto(c[6]):find("donde θ = 0", 1, true))

  m = modelo({ { 0, 0, EMP }, { 4, 0, nil, { fy = -12 } } }, { { 1, 2 } })
  local c2, _, _, mx2 = revisar("voladizo P" .. s, m, u)
  cerca("PL^3/3EI" .. s, mx2.v, -12 * 64 / (3 * EI), 1e-4)
  local v, th = v_de(c2, "2")
  cerca("v punta" .. s, v / u.D, -12 * 64 / (3 * EI), 1e-4)
  cerca("θ = -PL^2/2EI" .. s, th, -12 * 16 / (2 * EI), 1e-4)
  cierto("máx en borde", texto(c2[6]):find("borde de tramo", 1, true))
end

print("== casos a mano")
do
  local function linea(nombre, m, esperado)
    local _, _, _, _, sM = revisar(nombre, m)
    revisar(nombre .. " (N)", m, UN)
    cierto(nombre .. ": línea de M", sM == esperado, sM)
  end
  linea("puntual", modelo({ { 0, 0, PIN }, { 6, 0, ROD } }, { { 1, 2, { cargas = { P(-12, 2) } } } }),
    "8·<x>^1 - 12·<x-2>^1")
  linea("uniforme parcial", modelo({ { 0, 0, PIN }, { 8, 0, ROD } }, { { 1, 2, { cargas = { w(-8, 2, 4) } } } }),
    "10·<x>^1 - 4·<x-2>^2 + 4·<x-4>^2")
  -- antihorario: Ry izq = m/L = 2, M = 2x - 12<x-2>^0
  linea("momento", modelo({ { 0, 0, PIN }, { 6, 0, ROD } }, { { 1, 2, { cargas = { { t = "M", a = 2, m = 12 } } } } }),
    "2·<x>^1 - 12·<x-2>^0")
  -- trapecial parcial: W = 27, R2 = (18·3.5 + 9·4)/8 = 12.375, R1 = 14.625
  linea("trapecial", modelo({ { 0, 0, PIN }, { 8, 0, ROD } }, { { 1, 2, { cargas = { w(-6, 2, 5, -12) } } } }),
    "14.625·<x>^1 - 3·<x-2>^2 - 0.3333333·<x-2>^3 + 6·<x-5>^2 + 0.3333333·<x-5>^3")

  -- uniforme igual en dos barras: los terminos del nodo se anulan
  local m = modelo({ { 0, 0, PIN }, { 3, 0 }, { 6, 0, ROD } },
    { { 1, 2, { cargas = { w(-10, 0, 3) } } }, { 2, 3, { cargas = { w(-10, 0, 3) } } } })
  linea("términos unidos", m, "30·<x>^1 - 5·<x>^2")

  m = modelo({ { 0, 0, PIN }, { 6, 0, ROD }, { 8, 0, nil, { fy = -15 } } },
    { { 1, 2, { cargas = { w(-10, 0, 6) } } }, { 2, 3 } })
  revisar("con voladizo", m); revisar("con voladizo (N)", m, UN)

  m = modelo({ { 0, 0, EMP }, { 4, 0 }, { 9, 0, ROD } },
    { { 1, 2, { rot_j = true, cargas = { w(-8, 0, 4) } } }, { 2, 3, { cargas = { P(-20, 2) } } } })
  local c = revisar("Gerber", m); revisar("Gerber (N)", m, UN)
  cierto("dos giros en la rótula", v_de(c, "2 izq") and v_de(c, "2 der"), texto(c[6]))
  cierto("Gerber isostática", texto(c[2]):find("isostática", 1, true))
  cierto("salto en EIθ", ec(c[4], "EI·θ = "):find("EIα1·<x-4>^0", 1, true))
  cierto("salto en EIv", ec(c[4], "EI·v = "):find("EIα1·<x-4>^1", 1, true))

  -- rotula sobre apoyo: dos vigas simples; θ salta de +wL^3/24EI a -wL^3/24EI
  m = modelo({ { 0, 0, PIN }, { 5, 0, ROD }, { 10, 0, ROD } },
    { { 1, 2, { rot_j = true, cargas = { w(-6, 0, 5) } } }, { 2, 3, { rot_i = true, cargas = { w(-6, 0, 5) } } } })
  local _, _, env = revisar("rótula sobre apoyo", m); revisar("rótula sobre apoyo (N)", m, UN)
  cerca("EIα = -wL^3/12", env.EIa1, -6 * 125 / 12, 1e-6)

  -- momento aplicado junto a la rotula
  m = modelo({ { 0, 0, EMP }, { 4, 0 }, { 9, 0, ROD } },
    { { 1, 2, { rot_j = true } }, { 2, 3, { cargas = { { t = "M", a = 0, m = 9 } } } } })
  revisar("momento junto a rótula", m)
  m.barras[2].cargas = {}
  m.nodos[2].carga = { fy = -10, mz = 6 }
  revisar("momento de nodo en rótula", m)

  -- dos rotulas
  m = modelo({ { 0, 0, EMP }, { 3, 0 }, { 6, 0, ROD }, { 8, 0 }, { 12, 0, EMP } },
    { { 1, 2, { rot_j = true } }, { 2, 3, { cargas = { w(-5, 0, 3) } } }, { 3, 4, { rot_j = true } },
      { 4, 5, { cargas = { P(-9, 1) } } } })
  revisar("dos rótulas", m); revisar("dos rótulas (N)", m, UN)

  m = modelo({ { 0, 0, EMP }, { 5, 0, ROD }, { 11, 0, ROD } },
    { { 1, 2, { cargas = { w(-9, 0, 5) } } }, { 2, 3, { cargas = { P(-20, 2) } } } })
  c = revisar("hiperestática", m); revisar("hiperestática (N)", m, UN)
  cierto("sobrantes", texto(c[5]):find("sobrantes", 1, true) and max_sobrantes >= 2)
  cierto("rigidez", texto(c[2]):find("por rigidez", 1, true))

  m.nodos[2].apoyo = { uy = true, dy = -0.01 }
  c = revisar("asentamiento", m); revisar("asentamiento (N)", m, UN)
  cierto("texto asentamiento", texto(c[5]):find("asentamiento", 1, true))
  m.nodos[1].apoyo = { ux = true, uy = true, rz = true, drz = 0.002 }
  c = revisar("giro impuesto", m)
  cierto("texto giro", texto(c[5]):find("giro impuesto", 1, true))

  m = modelo({ { 0, 0, PIN }, { 6, 0, ROD } }, { { 1, 2, { cargas = { { t = "T", dg = 25, h = 0.35 } } } } })
  c = revisar("gradiente", m); revisar("gradiente (N)", m, UN)
  cierto("M sin cargas", ec(c[3], "M(x) = ") == "0", ec(c[3], "M(x) = "))
  cierto("texto κ", texto(c[2]):find("No es un momento", 1, true))
  local _, _, _, mx = revisar("gradiente 2", m)
  cerca("flecha térmica κL²/8", abs(mx.v), 1.2e-5 * 25 / 0.35 * 36 / 8, 1e-4)
  -- gradiente en una sola barra: se resta donde termina
  m = modelo({ { 0, 0, EMP }, { 3, 0 }, { 7, 0, ROD } },
    { { 1, 2, { cargas = { { t = "T", dg = 20, h = 0.3 } } } }, { 2, 3, { cargas = { P(-6, 2) } } } })
  c = revisar("gradiente parcial", m); revisar("gradiente parcial (N)", m, UN)
  cierto("κ termina", ec(c[3], "EI·κ(x) = "):find("<x-3>^0", 1, true), ec(c[3], "EI·κ(x) = "))

  m = modelo({ { 0, 0, EMP }, { 4, 0, { ky = 3000 }, { fy = -10 } } }, { { 1, 2 } })
  c = revisar("resorte", m); revisar("resorte (N)", m, UN)
  cierto("texto resorte", texto(c[5]):find("resorte", 1, true))
  m = modelo({ { 0, 0, { ux = true, uy = true, kr = 5000 } }, { 5, 0, ROD } }, { { 1, 2, { cargas = { w(-6, 0, 5) } } } })
  c = revisar("resorte de giro", m)
  cierto("texto resorte de giro", texto(c[5]):find("resorte de giro", 1, true))

  -- barras al reves y nodos en desorden: misma viga
  local d = modelo({ { 9, 0, ROD }, { 0, 0, PIN }, { 5, 0, ROD } },
    { { 3, 2, { cargas = { w(-6, 1, 4, -2), P(-10, 1), { t = "T", dg = 10, h = 0.3 } } } }, { 1, 3, { cargas = { P(-8, 1) } } } })
  local _, _, a, _, sa = revisar("al revés", d); revisar("al revés (N)", d, UN)
  local e = modelo({ { 0, 0, PIN }, { 5, 0, ROD }, { 9, 0, ROD } },
    { { 1, 2, { cargas = { w(-2, 1, 4, -6), P(-10, 4), { t = "T", dg = -10, h = 0.3 } } } }, { 2, 3, { cargas = { P(-8, 3) } } } })
  local _, _, b, _, sb = revisar("al derecho", e)
  cerca("misma C1", a.C1, b.C1, 1e-6)
  cierto("misma línea de M", sa == sb, sa .. " / " .. sb)

  revisar("sin cargas", modelo({ { 0, 0, EMP }, { 6, 0, ROD } }, { { 1, 2 } }))
  local nodos, barras = {}, {}
  for i = 1, 9 do nodos[i] = { 2 * (i - 1), 0, i == 1 and PIN or ROD } end
  for i = 1, 8 do barras[i] = { i, i + 1, { cargas = { w(-5, 0, 2) } } } end
  local antes = con_sistema
  revisar("8 vanos", modelo(nodos, barras))
  cierto("8 vanos: sistema de 2", con_sistema == antes + 1)
  -- 11 rotulas: 13 incognitas, sin sistema
  nodos, barras = {}, {}
  for i = 1, 13 do nodos[i] = { 2 * (i - 1), 0, i == 1 and EMP or ROD } end
  for i = 1, 12 do barras[i] = { i, i + 1, { rot_i = i > 1 or nil, cargas = { w(-5, 0, 2) } } } end
  antes = con_sistema
  revisar("11 rótulas", modelo(nodos, barras))
  cierto("11 rótulas: sin sistema", con_sistema == antes)
end

print("== vigas al azar")
math.randomseed(7)
local rnd = math.random
-- viga al azar de EI unico: apoyos, resortes, rotulas, asentamientos, cargas de todo tipo, barras al reves
local function azar()
  local nb = rnd(1, 5)
  local ids = {}
  for i = 1, nb + 1 do ids[i] = i end
  for i = nb + 1, 2, -1 do local j = rnd(1, i); ids[i], ids[j] = ids[j], ids[i] end
  local m, x, xs = { nodos = {}, barras = {} }, rnd(-3, 3), {}
  local I = rnd(1, 3) * 1e-4
  for k = 1, nb + 1 do
    local n = { x = x, y = 1.5 }
    local r = rnd()
    if r < 0.2 then n.apoyo = { ux = true, uy = true, rz = true, drz = rnd() < 0.3 and 0.002 or nil }
    elseif r < 0.65 then n.apoyo = { ux = k == 1, uy = true, dy = rnd() < 0.3 and -0.004 or nil }
    elseif r < 0.75 then n.apoyo = { ky = 4000, kr = rnd() < 0.5 and 3000 or nil } end
    if k == 1 then n.apoyo = n.apoyo or {}; n.apoyo.ux = true end
    if rnd() < 0.4 then n.carga = { fy = rnd(-20, 10), mz = rnd(-10, 10) } end
    m.nodos[ids[k]], xs[k] = n, x
    x = x + rnd(2, 6) + rnd(0, 1) / 2
  end
  for k = 1, nb do
    local L, a, b = xs[k + 1] - xs[k], ids[k], ids[k + 1]
    if rnd() < 0.4 then a, b = b, a end
    local c = {}
    if rnd() < 0.6 then c[#c + 1] = { t = "w", a = 0, b = L, w1 = -8, w2 = rnd() < 0.5 and -8 or -3, dir = rnd() < 0.7 and "GY" or "L" } end
    if rnd() < 0.3 then c[#c + 1] = { t = "w", a = L / 4, b = L / 2, w1 = 2, w2 = 9, dir = "GY" } end
    if rnd() < 0.4 then c[#c + 1] = { t = "P", a = L / 3, p = -12, dir = "GY" } end
    if rnd() < 0.2 then c[#c + 1] = { t = "M", a = rnd() < 0.3 and (rnd() < 0.5 and 0 or L) or L / 2, m = 7 } end
    if rnd() < 0.2 then c[#c + 1] = { t = "T", dg = 15, h = 0.3, du = 5 } end
    m.barras[k] = { ni = a, nj = b, E = 2e8, A = 0.01, I = I, cargas = c,
      rot_i = rnd() < 0.15 or nil, rot_j = rnd() < 0.15 or nil }
  end
  return m
end

local hechos, rot0 = 0, con_rotulas
for caso = 1, 700 do
  local m = azar()
  if S.resolver(m) then
    hechos = hechos + 1
    revisar("azar " .. caso, m, hechos % 4 == 0 and UN or U1)
  end
end
print("   " .. hechos .. " vigas revisadas, " .. (con_rotulas - rot0) .. " con rótulas")
cierto("suficientes vigas al azar", hechos >= 200 and con_rotulas - rot0 >= 50, hechos)

print("== no aplica")
do
  local m = modelo({ { 0, 0, EMP }, { 0, 4 }, { 6, 4, PIN } }, { { 1, 2 }, { 2, 3 } })
  local res = S.resolver(m)
  local si, msg = R.aplica(m, res)
  cierto("pórtico", si == false and msg:find("línea horizontal", 1, true), msg)
  si, msg = R.aplica({}, nil)
  cierto("sin res", si == false and type(msg) == "string")
  m = modelo({ { 0, 0, PIN }, { 4, 0, ROD }, { 9, 0, ROD } }, { { 1, 2 }, { 2, 3, { I = 3e-4 } } })
  si, msg = R.aplica(m, S.resolver(m))
  cierto("EI distinto", si == false and msg:find("un solo EI", 1, true) and msg:find("barra 2", 1, true), msg)
  -- mismo producto EI con E e I distintos: si aplica
  m.barras[2].E, m.barras[2].I = 1e8, 2e-4
  cierto("mismo EI", R.aplica(m, S.resolver(m)) == true)
end

print(string.format("== test_macaulay: %d comprobaciones, %d fallos", total, fallos))
if fallos > 0 then os.exit(1) end
