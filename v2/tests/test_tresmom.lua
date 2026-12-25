-- tests/test_tresmom.lua: memoria de la ecuacion de los tres momentos (src/metodos/tresmom.lua).
-- La referencia es rigidez (S.resolver): en una viga horizontal M no depende del efecto axial.
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_tresmom.lua
local S = require("core.solver")
local E = require("core.esfuerzos")
local R = require("metodos.tresmom")
local abs, max = math.abs, math.max

local total, fallos = 0, 0
local function cierto(nombre, cond, detalle)
  total = total + 1
  if not cond then
    fallos = fallos + 1
    print("  FALLA " .. nombre .. (detalle and (" (" .. tostring(detalle) .. ")") or ""))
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
local function expr(s, val)
  s = s:gsub("−", "-"):gsub("·", "*"):gsub("%[", "("):gsub("%]", ")")
  s = s:gsub("M(%d+)%((%a%a%a)%)", function(n, l) return "(" .. tostring(val["M" .. n .. "(" .. l .. ")"]) .. ")" end)
  s = s:gsub("M(%d+)", function(n) return "(" .. string.format("%.17g", val["M" .. n] or 0 / 0) .. ")" end)
  local f = loadstring("return " .. s)
  if f then return f() end
end
-- polinomio "a*x^2-b*x+c" en x
local function poli(s, x)
  s = s:gsub("e%-", "E_"):gsub("e%+", "E")
  local v, mag = 0, 0
  for signo, t in ("+" .. s):gsub("^%+%-", "-"):gmatch("([%+%-])([^%+%-]+)") do
    local c, k
    if t:find("x", 1, true) then
      c = t:match("^(.-)%*x") or "1"
      k = tonumber(t:match("x%^(%d+)")) or 1
    else
      c, k = t, 0
    end
    local w = tonumber((c:gsub("E_", "e-"):gsub("E", "e+"))) * x ^ k
    v = v + (signo == "-" and -w or w)
    mag = mag + abs(w)
  end
  return v, mag
end

---------------------------------------------------------------------- referencia: rigidez
local function referencia(m, res)
  local orden = {}
  for i = 1, #m.nodos do orden[i] = i end
  table.sort(orden, function(a, b) return m.nodos[a].x < m.nodos[b].x end)
  local der, izq = {}, {} -- barra a la derecha / izquierda de cada nodo
  for e, b in ipairs(m.barras) do
    local a, z = b.ni, b.nj
    local inv = m.nodos[a].x > m.nodos[z].x
    if inv then a, z = z, a end
    local fl = res.barras[e].fl
    der[a] = { e = e, inv = inv, z = z, M = inv and -fl[6] or -fl[3], V = inv and -fl[5] or fl[2] }
    izq[z] = { e = e, inv = inv, M = inv and fl[3] or fl[6], V = inv and fl[2] or -fl[5] }
  end
  return orden, der, izq
end
-- M en la abscisa global X
local function M_en(m, res, X)
  for e, b in ipairs(m.barras) do
    local x0, x1 = m.nodos[b.ni].x, m.nodos[b.nj].x
    local s = x1 > x0 and 1 or -1
    local d = (X - x0) * s
    if d >= 0 and d <= (x1 - x0) * s then
      local _, _, M = E.eval(res, e, d)
      return s * M
    end
  end
end

---------------------------------------------------------------------- revision completa
local function revisar(nombre, m, u)
  u = u or U1
  local res, err = S.resolver(m)
  if not res then return cierto(nombre .. ": resolver", false, err and err.msg) end
  local si, por = R.aplica(m, res)
  cierto(nombre .. ": aplica", si == true, por)
  if not si then return end
  local ok, doc = pcall(R.generar, m, res, u)
  if not ok then return cierto(nombre .. ": generar", false, doc) end
  cierto(nombre .. ": capitulos", doc.metodo == "Tres momentos" and #doc.caps == 8, #doc.caps)
  local caps = {}
  for i, c in ipairs(doc.caps) do
    cierto(nombre .. ": titulo perezoso", type(c.titulo) == "string" and type(c.bloques) == "function")
    local okc, B = pcall(c.bloques)
    if not okc then return cierto(nombre .. ": " .. c.titulo, false, B) end
    esquema(nombre .. "/" .. c.titulo, B)
    for _, b in ipairs(B) do cierto(nombre .. ": sin mal", b.t ~= "mal", b.s) end
    caps[i] = B
  end
  local F = u.F
  local orden, der, izq = referencia(m, res)
  local escM, escV = 1e-3, 1e-3
  for e = 1, #m.barras do
    local fl = res.barras[e].fl
    escM = max(escM, abs(fl[3]), abs(fl[6]))
    escV = max(escV, abs(fl[2]), abs(fl[5]))
  end
  for _, b in ipairs(m.barras) do
    local L = abs(m.nodos[b.nj].x - m.nodos[b.ni].x)
    for _, q in ipairs(b.cargas or {}) do
      if q.t == "w" then escM = max(escM, max(abs(q.w1), abs(q.w2 or q.w1)) * L * L / 8) end
      if q.t == "P" then escM = max(escM, abs(q.p) * L / 4) end
    end
  end
  escM, escV = escM * F, escV * F

  -- sistema y momentos de apoyo
  local sis = doc.sistema()
  local n = #sis.x
  cierto(nombre .. ": sistema", n >= 1 and #sis.A == n and #sis.b == n and #sis.etq == n and #sis.clase == n)
  local val = {}
  for i = 1, n do
    local r, mag = -sis.b[i], abs(sis.b[i])
    for j = 1, n do
      r = r + sis.A[i][j] * sis.x[j]
      mag = mag + abs(sis.A[i][j] * sis.x[j])
    end
    cerca(nombre .. ": sistema resuelto " .. i, r, 0, 1e-8, mag)
    cierto(nombre .. ": clase", sis.clase[i] == 2)
    val[sis.etq[i]] = sis.x[i] * F
    local num, lado = sis.etq[i]:match("^M(%d+)(.*)$")
    num = tonumber(num)
    -- incognita: el lado izquierdo, salvo "(der)" o un empotramiento cuyo unico vano libre es el derecho
    local d = lado == "(der)"
    if lado == "" and m.nodos[num].apoyo.rz then
      local antes, despues = false, false
      for j, nd in ipairs(m.nodos) do
        if nd.apoyo and nd.apoyo.uy then
          if nd.x < m.nodos[num].x then antes = true elseif nd.x > m.nodos[num].x then despues = true end
        end
      end
      local b = izq[num] and m.barras[izq[num].e]
      local rot = b and ((b.ni == num and b.rot_i) or (b.nj == num and b.rot_j))
      d = despues and (not antes or rot)
    end
    local ref = d and der[num].M or izq[num].M
    cerca(nombre .. ": " .. sis.etq[i] .. " = rigidez", sis.x[i] * F, ref * F, 1e-6, escM)
  end

  -- tabla de soluciones y de momentos en apoyos
  local sol = tabla(caps[5], "M")
  cierto(nombre .. ": filas de solucion", #sol.filas == n)
  for i = 1, n do
    cierto(nombre .. ": etiqueta", sol.filas[i][1] == sis.etq[i])
    cerca(nombre .. ": valor mostrado " .. sis.etq[i], tonumber(sol.filas[i][2]), sis.x[i] * F, 1e-4, escM * 1e-3)
  end
  local apoyos, ant = {}, nil
  for _, f in ipairs(tabla(caps[5], "Nodo").filas) do
    local i = tonumber(f[1])
    apoyos[#apoyos + 1] = i
    cerca(nombre .. ": M izq " .. i, tonumber(f[2]), (izq[i] and izq[i].M or 0) * F, 1e-4, escM * 1e-2)
    if der[i] then cerca(nombre .. ": M der " .. i, tonumber(f[3]), der[i].M * F, 1e-4, escM * 1e-2) end
    cierto(nombre .. ": orden por x", not ant or m.nodos[i].x > m.nodos[ant].x)
    cierto(nombre .. ": es apoyo", m.nodos[i].apoyo and m.nodos[i].apoyo.uy)
    ant = i
  end

  -- ecuaciones: la sustitucion y la reducida se cumplen con los numeros mostrados
  local neq, fase = 0, 0
  for _, b in ipairs(caps[4]) do
    if b.t == "h" and b.s:find("^Apoyo ") then
      fase = 1
    elseif b.t == "ec" and fase == 1 then
      local izqd, derd = b.s:match("^(.-) = (.*)$")
      local a, z = expr(izqd, val), expr(derd, val)
      cierto(nombre .. ": sustitucion legible", a and z, b.s)
      if a and z then
        local mag = 0
        for t in (izqd .. " + "):gmatch("(.-) %+ ") do mag = mag + abs(expr(t, val) or 0) end
        cerca(nombre .. ": sustitucion " .. b.s, a, z, 5e-4, max(mag, abs(z)))
      end
      fase = 2
    elseif b.t == "ec" and fase == 2 then
      neq = neq + 1
      local izqd, derd = b.s:match("^(.-) = (.*)$")
      local v, mag = 0, abs(tonumber(derd))
      for c, nom in (izqd .. " + "):gmatch("(%S-)·(M.-) %+ ") do
        local t = tonumber(c) * val[nom]
        v, mag = v + t, mag + abs(t)
      end
      cerca(nombre .. ": reducida " .. b.s, v, tonumber(derd), 3e-4, mag)
      fase = 0
    end
  end
  cierto(nombre .. ": una ecuacion por incognita", neq == n, neq .. "/" .. n)

  -- cortantes
  local tv = tabla(caps[6], "Vano")
  cierto(nombre .. ": vanos", (tv and #tv.filas or 0) == #apoyos - 1)
  for k = 1, #apoyos - 1 do
    local f = tv.filas[k]
    local v0i, v0d, dm = tonumber(f[2]), tonumber(f[3]), tonumber(f[4])
    local vi, vd = tonumber(f[5]), tonumber(f[6])
    cerca(nombre .. ": V izq " .. k, vi, der[apoyos[k]].V * F, 1e-4, escV * 1e-2)
    cerca(nombre .. ": V der " .. k, vd, izq[apoyos[k + 1]].V * F, 1e-4, escV * 1e-2)
    cerca(nombre .. ": V0 + ΔM/L izq " .. k, v0i + dm, vi, 2e-4, max(abs(v0i), abs(dm), escV * 1e-2))
    cerca(nombre .. ": V0 + ΔM/L der " .. k, v0d + dm, vd, 2e-4, max(abs(v0d), abs(dm), escV * 1e-2))
  end
  -- reacciones
  local tr = tabla(caps[6], "Nodo")
  cierto(nombre .. ": filas de reacciones", #tr.filas == #apoyos)
  for _, f in ipairs(tr.filas) do
    local i = tonumber(f[1])
    cerca(nombre .. ": Ry " .. i, tonumber(f[2]), res.reac[i].ry * F, 1e-4, escV * 1e-2)
    if m.nodos[i].apoyo.rz then
      cerca(nombre .. ": Mz " .. i, tonumber(f[3]), res.reac[i].mz * F, 1e-4, escM * 1e-2)
    else
      cierto(nombre .. ": sin momento " .. i, f[3] == "-")
    end
  end

  -- M(x) mostrado
  local x0, npol, largo = nil, 0, 0
  local x_de = {}
  for _, i in ipairs(orden) do x_de[i] = m.nodos[i].x end
  local nv = 0
  for _, b in ipairs(caps[7]) do
    if b.t == "h" then
      if b.s == "Voladizo izquierdo" then
        x0 = x_de[orden[1]]
      elseif b.s == "Voladizo derecho" then
        x0 = x_de[apoyos[#apoyos]]
      else
        local i = tonumber(b.s:match("%(nodos (%d+)%-"))
        x0 = x_de[i]
        nv = nv + 1
        cierto(nombre .. ": vano en orden", i == apoyos[nv])
      end
    elseif b.t == "ec" then
      local a, z, s = b.s:match("^%[(.-), (.-)%]: M = (.*)$")
      if a then
        a, z = tonumber(a), tonumber(z)
        npol = npol + 1
        largo = largo + z - a
        for _, f in ipairs({ 0.1234, 0.5012, 0.8765 }) do
          local x = a + f * (z - a)
          local v, mag = poli(s, x)
          cerca(nombre .. ": M(x) " .. b.s, v, M_en(m, res, x0 + x) * F, 3e-4, max(mag, escM * 1e-2))
        end
      end
    end
  end
  cerca(nombre .. ": M(x) cubre toda la viga", largo, m.nodos[orden[#orden]].x - m.nodos[orden[1]].x, 1e-4)

  local nok = 0
  for _, b in ipairs(caps[8]) do if b.t == "ok" then nok = nok + 1 end end
  cierto(nombre .. ": ok de comprobacion", nok >= #apoyos, nok)
  return caps, res, sis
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

print("== valores de libro")
do
  local m = modelo({ { 0, 0, PIN }, { 6, 0, ROD }, { 12, 0, ROD } },
    { { 1, 2, { cargas = { w(-10, 0, 6) } } }, { 2, 3, { cargas = { w(-10, 0, 6) } } } })
  local caps, _, sis = revisar("dos vanos", m)
  cerca("M2 = -wL²/8", sis.x[1], -45, 1e-12)
  cierto("nombre M2", sis.etq[1] == "M2")
  cerca("coef 2(L1+L2)", sis.A[1][1], 24, 1e-12)
  cerca("-6Aa/L - 6Ab/L", sis.b[1], -10 * 216 / 2, 1e-12)
  local t = texto(caps[3])
  cierto("fórmula wL³/12", t:find("A = w·L³/12 = 10·6³/12 = 180 kN·m²", 1, true), t)
  local e = texto(caps[4])
  cierto("sustitución", e:find("0·6 + 2·M2·(6 + 6) + 0·6 = −6·90 − 6·90", 1, true), e)
  cierto("reducida", e:find("24·M2 = -1080", 1, true), e)
  revisar("dos vanos (N)", m, UN)
  -- escalado de unidades: el sistema interno no cambia
  local res = S.resolver(m)
  cerca("escala x", R.generar(m, res, UN).sistema().x[1], -45, 1e-12)
  cerca("A en N", mat(R.generar(m, res, UN).caps[5].bloques(), "A").m[1][1], 24, 1e-12)
  cerca("b en N", mat(R.generar(m, res, UN).caps[5].bloques(), "b").m[1][1], -1080000, 1e-12)

  m = modelo({ { 0, 0, PIN }, { 5, 0, ROD }, { 10, 0, ROD }, { 15, 0, ROD } },
    { { 1, 2, { cargas = { w(-8, 0, 5) } } }, { 2, 3, { cargas = { w(-8, 0, 5) } } },
      { 3, 4, { cargas = { w(-8, 0, 5) } } } })
  local _, _, s3 = revisar("tres vanos", m)
  cerca("M2 = -wL²/10", s3.x[1], -20, 1e-12)
  cerca("M3 = -wL²/10", s3.x[2], -20, 1e-12)
  revisar("tres vanos (N)", m, UN)

  m = modelo({ { 0, 0, EMP }, { 6, 0, ROD } }, { { 1, 2, { cargas = { w(-10, 0, 6) } } } })
  local _, _, s1 = revisar("empotrada-articulada", m)
  cerca("M = -wL²/8", s1.x[1], -45, 1e-12)
  revisar("empotrada-articulada (N)", m, UN)
  m.nodos[2].apoyo = EMP
  local _, _, s2 = revisar("biempotrada", m)
  cerca("M1 = -wL²/12", s2.x[1], -30, 1e-12)
  cerca("M2 = -wL²/12", s2.x[2], -30, 1e-12)
  m.barras[1].cargas = { P(-20, 2) }
  local c, _, s4 = revisar("biempotrada puntual", m)
  cerca("M1 = -Pab²/L²", s4.x[1], -20 * 2 * 16 / 36, 1e-12)
  cerca("M2 = -Pa²b/L²", s4.x[2], -20 * 4 * 4 / 36, 1e-12)
  cierto("fórmula puntual", texto(c[3]):find("A = P·d·e/2 = 20·2·4/2 = 80 kN·m²", 1, true), texto(c[3]))
  -- hacia arriba: la fórmula conserva el signo
  m.barras[1].cargas = { w(4, 0, 6) }
  c = revisar("carga hacia arriba", m)
  cierto("w negativa", texto(c[3]):find("A = w·L³/12 = (-4)·6³/12 = -72 kN·m²", 1, true), texto(c[3]))
end

print("== casos a mano")
do -- 3 vanos, EI distintos, asentamientos, momentos nodales, barras al reves, nodos en desorden
  local m = modelo({ { 9, 2, { uy = true, dy = -0.008 } }, { 0, 2, { ux = true, uy = true, dy = -0.002 }, { mz = 12 } },
      { 15, 2, ROD, { mz = -7 } }, { 4, 2, { uy = true, dy = -0.015 }, { mz = 20, fy = -30 } } },
    { { 4, 2, { I = 2e-4, cargas = { P(-25, 1.5, "L"), w(-6, 0.5, 3, -2, "L") } } },
      { 4, 1, { cargas = { w(-12, 0, 5), { t = "M", a = 2, m = 15 }, w(3, 0, 5, 3, "GX"), P(9, 1, "LX") } } },
      { 3, 1, { I = 3e-4, cargas = { P(18, 2, "L"), { t = "T", du = 20, dg = -15, h = 0.4 } } } } })
  local c = revisar("desorden", m)
  revisar("desorden (N)", m, UN)
  cierto("aviso axial", texto(c[2]):find("no producen M", 1, true))
  cierto("M(der)", texto(c[2]):find("M4(der) = M4 − 20", 1, true), texto(c[2]))
  -- barra al revés = misma viga
  local b = m.barras[2]
  local d = modelo({ { 0, 0, PIN }, { 5, 0, ROD }, { 9, 0, ROD } },
    { { 2, 1, { cargas = { w(-6, 1, 4, -2), P(-10, 1), { t = "T", dg = 10, h = 0.3 } } } }, { 3, 2 } })
  local _, _, s = revisar("al revés", d)
  local e = modelo({ { 0, 0, PIN }, { 5, 0, ROD }, { 9, 0, ROD } },
    { { 1, 2, { cargas = { w(-2, 1, 4, -6), P(-10, 4), { t = "T", dg = -10, h = 0.3 } } } }, { 2, 3 } })
  local _, _, s2 = revisar("al derecho", e)
  cerca("misma M2", s.x[1], s2.x[1], 1e-10)
end

local function cinco(extremos)
  local nodos = { { 0, 0, ROD }, { 4, 0, ROD }, { 9, 0, ROD }, { 12, 0, PIN }, { 18, 0, ROD }, { 23, 0, ROD } }
  local barras = {
    { 1, 2, { cargas = { w(-8, 0, 4) } } }, { 2, 3, { I = 2e-4, cargas = { P(-40, 2) } } },
    { 3, 4, { cargas = { w(-5, 0, 3, -11) } } }, { 4, 5, { I = 3e-4, cargas = { w(-9, 1, 4) } } },
    { 5, 6, { cargas = { { t = "M", a = 2, m = 30 } } } } }
  if extremos == "emp" then
    nodos[1][3], nodos[6][3] = EMP, { ux = true, uy = true, rz = true, drz = 0.002, dy = -0.01 }
  end
  return modelo(nodos, barras)
end
revisar("cinco vanos", cinco())
revisar("cinco vanos (N)", cinco(), UN)
revisar("cinco vanos empotrados", cinco("emp"))
revisar("cinco vanos empotrados (N)", cinco("emp"), UN)

do -- voladizos en ambos extremos, con nodos intermedios
  local m = modelo({ { 0, 0, nil, { fy = -10, mz = 5, fx = 3 } }, { 1, 0, nil, { fy = -4, mz = -2 } }, { 2, 0, ROD, { mz = 9 } },
      { 8, 0, PIN }, { 13, 0, ROD }, { 14.5, 0, nil, { fy = -6 } }, { 16, 0, nil, { mz = 8 } } },
    { { 1, 2, { cargas = { w(-3, 0, 1) } } }, { 3, 2, { I = 5e-4, cargas = { P(-7, 0.5) } } },
      { 3, 4, { cargas = { w(-10, 0, 6) } } }, { 4, 5, { cargas = { P(-30, 2) } } },
      { 5, 6, { cargas = { w(-4, 0, 1.5, -1), { t = "T", dg = 20, h = 0.3 } } } },
      { 7, 6, { cargas = { { t = "M", a = 0.5, m = -3 }, P(-2, 1.5) } } } })
  local c = revisar("voladizos", m)
  revisar("voladizos (N)", m, UN)
  cierto("voladizo izquierdo", texto(c[2]):find("Voladizo izquierdo", 1, true))
  m.nodos[3].apoyo, m.nodos[5].apoyo = EMP, EMP
  revisar("voladizos empotrados", m)
end

do -- empotramientos en apoyos interiores
  local m = modelo({ { 0, 0, ROD }, { 5, 0, { ux = true, uy = true, rz = true, drz = -0.003, dy = -0.004 }, { mz = 25 } },
      { 11, 0, ROD }, { 15, 0, ROD } },
    { { 1, 2, { cargas = { w(-9, 0, 5) } } }, { 2, 3, { I = 2e-4, cargas = { P(-20, 2) } } }, { 3, 4 } })
  local c, _, s = revisar("empotrado interior", m)
  revisar("empotrado interior (N)", m, UN)
  cierto("nombres izq/der", s.etq[1] == "M2(izq)" and s.etq[2] == "M2(der)", table.concat(s.etq, " "))
end

do -- nodos intermedios sin apoyo con cargas
  local m = modelo({ { 0, 0, PIN }, { 2, 0, nil, { fy = -15, mz = 10 } }, { 6, 0, ROD }, { 9, 0 }, { 11, 0, { ux = true } },
      { 13, 0, ROD } },
    { { 1, 2, { cargas = { w(-7, 0, 2) } } }, { 3, 2, { cargas = { w(-7, 0, 4) } } }, { 3, 4, { cargas = { P(-12, 1) } } },
      { 4, 5, { cargas = { w(-5, 0, 2, -5, "L") } } }, { 6, 5, { cargas = { { t = "M", a = 0, m = 6 } } } } })
  local c = revisar("nodos intermedios", m)
  revisar("nodos intermedios (N)", m, UN)
  cierto("une barras", texto(c[2]):find("une las barras 1, 2", 1, true), texto(c[2]))
  cierto("uniforme unida", texto(c[3]):find("uniforme en todo el vano, w = 7", 1, true), texto(c[3]))
end

do -- rotulas en apoyos
  local function base()
    return modelo({ { 0, 0, EMP }, { 5, 0, ROD }, { 10, 0, ROD }, { 14, 0, EMP } },
      { { 1, 2, { cargas = { w(-9, 0, 5) } } }, { 2, 3, { cargas = { P(-20, 2) } } },
        { 3, 4, { cargas = { w(-6, 0, 4), { t = "T", dg = 12, h = 0.3 } } } } })
  end
  local m = base()
  m.barras[1].rot_j = true
  m.nodos[2].carga = { mz = 14 }
  local c = revisar("rótula a la izquierda", m)
  cierto("aviso de rótula", texto(c[2]):find("rótula", 1, true))
  m = base()
  m.barras[2].rot_i = true
  m.nodos[2].carga = { mz = 14 }
  revisar("rótula a la derecha", m)
  revisar("rótula a la derecha (N)", m, UN)
  m.barras[1].rot_i = true
  m.barras[3].rot_j = true
  revisar("rótulas en empotramientos", m)
  m = base()
  m.barras[1].rot_j, m.barras[2].rot_i = true, true
  revisar("rótula doble", m)
end

do -- solo gradiente, solo asentamiento, solo momentos
  local m = modelo({ { 0, 0, PIN }, { 4, 0, ROD }, { 10, 0, ROD } },
    { { 1, 2, { cargas = { { t = "T", dg = 25, h = 0.35 } } } }, { 2, 3 } })
  revisar("solo gradiente", m)
  m.barras[1].cargas = {}
  m.nodos[2].apoyo = { uy = true, dy = -0.01 }
  local _, _, s = revisar("solo asentamiento", m)
  cerca("M2 por asentamiento", s.x[1], 6 * 2e4 * (0.01 / 6 + 0.01 / 4) / 20, 1e-10)
  m.nodos[2].apoyo = ROD
  m.nodos[1].carga, m.nodos[3].carga = { mz = 10 }, { mz = -16 }
  revisar("solo momentos en extremos", m)
  -- momento antisimétrico: área nula
  m = modelo({ { 0, 0, EMP }, { 6, 0, ROD } }, { { 1, 2, { cargas = { { t = "M", a = 3, m = 12 } } } } })
  local c = revisar("área nula", m)
  cierto("área nula: aviso", texto(c[3]):find("área total es nula", 1, true), texto(c[3]))
  -- sin ninguna carga
  m = modelo({ { 0, 0, EMP }, { 6, 0, ROD } }, { { 1, 2 } })
  revisar("sin cargas", m)
end

print("== vigas al azar")
do
  local semilla = 12345
  local function azar(n) -- entero en [1, n]
    semilla = (semilla * 16807) % 2147483647
    return semilla % n + 1
  end
  local function si(p) return azar(100) <= p end
  local function val() return (azar(61) - 31) end
  local hechos, saltos = 0, 0
  for caso = 1, 250 do
    local ns = ({ 1, 2, 3, 5 })[azar(4)]
    local nodos, barras = {}, {}
    local x = 0
    local function nodo(apoyo)
      local c
      if si(35) then c = { mz = si(60) and val() or 0, fy = (not apoyo or si(30)) and val() or 0 } end
      nodos[#nodos + 1] = { x, 0, apoyo, c }
    end
    local function apoyo()
      local a = { ux = true, uy = true }
      if si(25) then a.dy = -azar(20) / 1000 end
      if si(18) then a.rz = true; if si(40) then a.drz = (azar(9) - 5) / 1000 end end
      return a
    end
    local function barra(L, I)
      local cg = {}
      for _ = 1, azar(3) - 1 do
        local t = azar(5)
        if t == 1 then cg[#cg + 1] = P(val(), L * (azar(9) - 1) / 8, ({ "GY", "L", "GX" })[azar(3)])
        elseif t == 2 then cg[#cg + 1] = { t = "M", a = L * (azar(9) - 1) / 8, m = val() }
        elseif t == 3 then cg[#cg + 1] = w(val(), 0, L)
        elseif t == 4 then cg[#cg + 1] = w(val(), L * (azar(4) - 1) / 8, L * (4 + azar(4)) / 8, val(), si(30) and "L" or "GY")
        else cg[#cg + 1] = { t = "T", du = si(50) and val() or 0, dg = val(), h = 0.3 } end
      end
      local n = #nodos
      local t = { n - 1, n, { I = I, cargas = cg } }
      if si(45) then t[1], t[2] = n, n - 1 end
      barras[#barras + 1] = t
    end
    local function tramo(I, fin)
      local partes = si(25) and 2 or 1
      for k = 1, partes do
        local L = (azar(10) + 3) / 2
        x = x + L
        nodo(k == partes and fin or nil)
        barra(L, I)
      end
    end
    local function EI() return ({ 1e-4, 1e-4, 2.5e-4, 4e-4 })[azar(4)] end
    local vol = si(30)
    nodo(not vol and apoyo() or nil)
    if vol then tramo(EI(), apoyo()) end
    for _ = 1, ns do tramo(EI(), apoyo()) end
    if si(30) then tramo(EI()) end
    -- nodos en desorden
    local perm = {}
    for i = 1, #nodos do perm[i] = i end
    for i = #nodos, 2, -1 do local j = azar(i); perm[i], perm[j] = perm[j], perm[i] end
    local nn = {}
    for i = 1, #nodos do nn[perm[i]] = nodos[i] end
    for _, b in ipairs(barras) do b[1], b[2] = perm[b[1]], perm[b[2]] end
    local m = modelo(nn, barras)
    -- rotulas en apoyos
    for _, b in ipairs(m.barras) do
      if m.nodos[b.ni].apoyo and si(7) then b.rot_i = true end
      if m.nodos[b.nj].apoyo and si(7) then b.rot_j = true end
    end
    local res = S.resolver(m)
    if res and R.aplica(m, res) then
      hechos = hechos + 1
      revisar("azar " .. caso, m, si(25) and UN or U1)
    else
      saltos = saltos + 1
    end
  end
  print("   " .. hechos .. " vigas revisadas, " .. saltos .. " no aplican")
  cierto("suficientes vigas al azar", hechos >= 150, hechos)
end

print("== no aplica")
do
  local function no(nombre, m, parte)
    local res, err = S.resolver(m)
    if not res then return cierto(nombre .. ": resolver", false, err.msg) end
    local si, msg = R.aplica(m, res)
    cierto(nombre, si == false and type(msg) == "string" and msg:find(parte, 1, true), msg)
  end
  local function dos()
    return modelo({ { 0, 0, PIN }, { 5, 0, ROD }, { 10, 0, ROD } },
      { { 1, 2, { cargas = { w(-8, 0, 5) } } }, { 2, 3 } })
  end
  local m = dos(); m.nodos[3].y = 1
  no("inclinada", m, "línea horizontal")
  no("portico", modelo({ { 0, 0, EMP }, { 0, 4 }, { 6, 4, PIN } }, { { 1, 2 }, { 2, 3 } }), "línea horizontal")
  m = dos(); m.barras[3] = { ni = 1, nj = 3, tipo = "portico", E = 2e8, A = 0.01, I = 1e-4, cargas = {} }
  no("barras encimadas", m, "viga seguida")
  m = modelo({ { 0, 0, EMP }, { 4, 0 }, { 6, 0, EMP }, { 10, 0, ROD } }, { { 1, 2 }, { 3, 4 } })
  no("cortada", m, "cortada")
  m = dos(); m.barras[2].tipo = "cercha"
  no("cercha", m, "cercha")
  m = dos(); m.nodos[3].apoyo = { ky = 500 }
  no("resorte", m, "resorte")
  m = dos(); m.nodos[3].apoyo = { uy = true, kr = 500 }
  no("resorte de giro", m, "resorte")
  m = dos(); m.nodos[3].apoyo = { rz = true }
  no("empotramiento deslizante", m, "sin apoyo vertical")
  m = modelo({ { 0, 0, EMP }, { 4, 0 }, { 8, 0, EMP } }, { { 1, 2, { rot_j = true } }, { 2, 3 } })
  no("rótula en el vano", m, "Rótula fuera de un apoyo")
  m = modelo({ { 0, 0, EMP }, { 4, 0 }, { 8, 0, EMP } }, { { 1, 2 }, { 2, 3, { I = 3e-4 } } })
  no("EI cambia", m, "EI cambia")
  m = modelo({ { 0, 0, PIN }, { 8, 0, ROD } }, { { 1, 2 } })
  no("simplemente apoyada", m, "estática")
  m = modelo({ { 0, 0 }, { 2, 0, PIN }, { 8, 0, ROD }, { 9, 0 } }, { { 1, 2 }, { 2, 3 }, { 3, 4 } })
  no("con voladizos", m, "estática")
  m = modelo({ { 0, 0, EMP }, { 3, 0 } }, { { 1, 2 } })
  no("ménsula", m, "estática")
  local si, msg = R.aplica({}, nil)
  cierto("sin res", si == false and type(msg) == "string")
end

print(string.format("== test_tresmom: %d comprobaciones, %d fallos", total, fallos))
if fallos > 0 then os.exit(1) end
