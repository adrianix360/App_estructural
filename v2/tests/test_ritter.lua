-- tests/test_ritter.lua: metodo de las secciones (metodos/ritter.lua, docs/memoria.md §17).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_ritter.lua
local S = require("core.solver")
local ED = require("ui.modelo_ed")
local R = require("metodos.ritter")
local CC = require("casos_cercha")
local abs, max, sqrt = math.abs, math.max, math.sqrt
local total, fallos = 0, 0
local function cierto(nombre, cond, detalle)
  total = total + 1
  if not cond then
    fallos = fallos + 1
    if fallos <= 60 then print("  FALLA " .. nombre .. (detalle and (" (" .. tostring(detalle) .. ")") or "")) end
  end
end
local function igual(nombre, v, e) cierto(nombre, v == e, "obtenido " .. tostring(v) .. " esperado " .. tostring(e)) end
local function cerca(nombre, v, e, tol, esc)
  if type(v) ~= "number" then return cierto(nombre, false, "no es numero: " .. tostring(v)) end
  cierto(nombre, abs(v - e) <= (tol or 1e-6) * max(abs(e), esc or 0, 1e-12), "obtenido " .. v .. " esperado " .. e)
end

local U1 = { F = 1, uF = "kN", uM = "kN·m", E = 1e-6, uE = "GPa", A = 1e4, uA = "cm²", I = 1e8, uI = "cm4",
  D = 1000, uD = "mm" }
local UN = { F = 1000, uF = "N", uM = "N·m", E = 1000, uE = "Pa", A = 1, uA = "m²", I = 1, uI = "m4",
  D = 1, uD = "m" }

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
  cierto(nombre .. ": sin combinados", not tostring(s):find("\204[\128-\191]")
    and not tostring(s):find("\205[\128-\175]"), s)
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
        igual(nombre .. ": largo de fila", #f, #b.cab)
        for _, c in ipairs(f) do texto_ok(nombre, c) end
      end
    else
      cierto(nombre .. ": tipo de bloque", false, b.t)
    end
  end
end
local function texto(B)
  local t = {}
  for _, b in ipairs(B) do
    if b.s then t[#t + 1] = b.s end
    if b.t == "tab" then for _, f in ipairs(b.filas) do t[#t + 1] = table.concat(f, " | ") end end
  end
  return table.concat(t, "\n")
end
local function tiene(B, s) return texto(B):find(s, 1, true) ~= nil end
local function hay(B, tipo) for _, b in ipairs(B) do if b.t == tipo then return b.s end end end

---------------------------------------------------------------------- cargas nodales, por su cuenta
-- Integracion propia (punto medio) de cada carga de barra: viga simple entre sus dos nudos.
local function nodales(m)
  local P = {}
  for i, n in ipairs(m.nodos) do P[i] = { (n.carga or {}).fx or 0, (n.carga or {}).fy or 0 } end
  local di, dj = {}, {}
  for e, b in ipairs(m.barras) do
    local a, c = m.nodos[b.ni], m.nodos[b.nj]
    local L = sqrt((c.x - a.x) ^ 2 + (c.y - a.y) ^ 2)
    local cs, sn = (c.x - a.x) / L, (c.y - a.y) / L
    local ai, aj, ti, tj = 0, 0, 0, 0 -- axial y transversal a cada nudo
    local function puntual(x, gx, gy)
      local fa, ft = gx * cs + gy * sn, -gx * sn + gy * cs
      ai, aj = ai + fa * (1 - x / L), aj + fa * x / L
      ti, tj = ti + ft * (1 - x / L), tj + ft * x / L
    end
    for _, q in ipairs(b.cargas or {}) do
      local gx, gy = 0, 1
      if q.dir == "GX" then gx, gy = 1, 0 elseif q.dir == "L" then gx, gy = -sn, cs
      elseif q.dir == "LX" then gx, gy = cs, sn end
      if q.t == "P" then puntual(q.a, q.p * gx, q.p * gy)
      elseif q.t == "M" then ti, tj = ti - q.m / L, tj + q.m / L -- par F·L = m
      elseif q.t == "w" then
        local n = 2000
        local h = (q.b - q.a) / n
        for k = 1, n do
          local x = q.a + (k - 0.5) * h
          local v = q.w1 + (q.w2 - q.w1) * (x - q.a) / (q.b - q.a)
          puntual(x, v * h * gx, v * h * gy)
        end
      end
    end
    P[b.ni][1], P[b.ni][2] = P[b.ni][1] + ai * cs - ti * sn, P[b.ni][2] + ai * sn + ti * cs
    P[b.nj][1], P[b.nj][2] = P[b.nj][1] + aj * cs - tj * sn, P[b.nj][2] + aj * sn + tj * cs
    di[e], dj[e] = ai, -aj
  end
  return P, di, dj
end

local function escala(res)
  local e = 1
  for _, b in ipairs(res.barras) do e = max(e, abs(b.fl[1]), abs(b.fl[4])) end
  for _, r in pairs(res.reac) do e = max(e, abs(r.rx), abs(r.ry)) end
  return e
end

-- todo lo que se compara sale del modelo y de res, no de metodos/cercha.lua
local function referencia(m, res)
  local P, di, dj = nodales(m)
  local X = { P = P, di = di, dj = dj, N = {}, F = {}, esc = escala(res) }
  for e = 1, #m.barras do X.N[e] = -res.barras[e].fl[1] - di[e] end
  for i, n in ipairs(m.nodos) do
    local ap, r = n.apoyo, res.reac[i]
    local rx, ry = 0, 0
    if ap and r then
      if ap.ux or (ap.kx or 0) > 0 then rx = r.rx end
      if ap.uy or (ap.ky or 0) > 0 then ry = r.ry end
    end
    X.F[i] = { P[i][1] + rx, P[i][2] + ry }
    X.esc = max(X.esc, abs(P[i][1]), abs(P[i][2]))
  end
  X.tam = 1
  for _, a in ipairs(m.nodos) do
    for _, b in ipairs(m.nodos) do X.tam = max(X.tam, abs(a.x - b.x), abs(a.y - b.y)) end
  end
  return X
end

local function dirb(m, e)
  local b = m.barras[e]
  local a, c = m.nodos[b.ni], m.nodos[b.nj]
  local L = sqrt((c.x - a.x) ^ 2 + (c.y - a.y) ^ 2)
  return (c.x - a.x) / L, (c.y - a.y) / L, a, c
end

local function generar(nombre, m, res, u, op)
  local ok, doc = pcall(R.generar, m, res, u, op)
  if not ok then cierto(nombre .. ": generar", false, doc) return end
  igual(nombre .. ": metodo", doc.metodo, "Secciones (Ritter)")
  cierto(nombre .. ": sin sistema", doc.sistema == nil)
  local caps, tit = {}, {}
  for i, c in ipairs(doc.caps) do
    local okc, B = pcall(c.bloques)
    if not okc then cierto(nombre .. ": " .. c.titulo, false, B) return end
    esquema(nombre .. "/" .. c.titulo, B)
    caps[c.titulo], tit[i] = B, c.titulo
  end
  return caps, tit
end

local function lista(s)
  local t = {}
  for x in s:gmatch("%d+") do t[#t + 1] = tonumber(x) end
  return t
end

local function linea(B, patron)
  for _, b in ipairs(B) do
    if b.s then
      local a, c = b.s:match(patron)
      if a then return a, c end
    end
  end
end

local function leer_corte(B)
  local c = linea(B, "^Cortadas: (.*)$")
  if not c then return nil end
  return lista(c), lista(linea(B, "^Aislada: nudos (.*)$")), lista(linea(B, "^Resto: nudos (.*)$"))
end

local function evaluar(s, val)
  local izq = s:match("^(.-) = 0$")
  if not izq then return nil end
  izq = izq:gsub("−", "-"):gsub("·", "*")
  local mag = 1
  for x in izq:gsub("N%d+", ""):gmatch("%d+%.?%d*[e]?%-?%d*") do mag = max(mag, abs(tonumber(x) or 0)) end
  izq = izq:gsub("N%d+", function(k) return "(" .. (val[k] or "nil") .. ")" end)
  local f = loadstring("return " .. izq)
  return f and f(), mag
end

-- las ecuaciones unicas escritas en un capitulo (una por barra j)
local function revisar_ecuaciones(nom, m, X, u, B, cortadas, barras)
  local val = {}
  for e = 1, #m.barras do val["N" .. e] = X.N[e] * u.F end
  local k, O, w, ec = 0, nil, nil, 0
  for _, b in ipairs(B) do
    local s = b.s or ""
    local ox, oy = s:match("^O = .-%((%S+), (%S+)%) m$")
    if ox then O = { tonumber(ox), tonumber(oy) } end
    local wx, wy = s:match("^w = %((%S+), (%S+)%)$")
    if wx then w = { tonumber(wx), tonumber(wy) } end
    local eq = s:match("^ΣM en O: (.*)$") or s:match("^ΣF[xy]: (.*)$") or s:match("^ΣF en w: (.*)$")
    if eq then
      k = k + 1
      local j = barras[k]
      local simbolos = 0
      for sim in eq:gmatch("N%d+") do
        simbolos = simbolos + 1
        igual(nom .. ": solo la barra buscada", sim, "N" .. j)
      end
      igual(nom .. ": aparece una vez " .. j, simbolos, 1)
      local r, mag = evaluar(eq, val)
      cierto(nom .. ": ecuacion " .. eq, r and abs(r) <= 1e-3 * max(mag, X.esc * u.F), r)
      -- las otras barras cortadas no entran en la ecuacion, sea cual sea su fuerza
      for _, o in ipairs(cortadas) do
        if o ~= j then
          local cs, sn, a = dirb(m, o)
          if s:match("^ΣM") then
            local d = (a.x - O[1]) * sn - (a.y - O[2]) * cs
            cierto(nom .. ": barra " .. o .. " pasa por O", abs(d) <= 1e-3 * max(X.tam, abs(O[1]), abs(O[2])), d)
          else
            cierto(nom .. ": barra " .. o .. " perpendicular a w", abs(cs * w[1] + sn * w[2]) <= 1e-3)
          end
        end
      end
      -- coeficiente de la barra buscada, calculado aparte
      local cs, sn = dirb(m, j)
      local coef
      local c1 = eq:match("^(.-)N%d+"):gsub("−", "-"):gsub("·", "")
      coef = c1 == "" and 1 or c1 == "-" and -1 or tonumber((c1:gsub(" ", "")))
      cierto(nom .. ": coeficiente no nulo", coef and abs(coef) > 1e-6, c1)
      if not s:match("^ΣM") and coef then
        cerca(nom .. ": coeficiente", abs(coef), abs(cs * w[1] + sn * w[2]), 1e-3, 1)
      end
    end
    local j, v, resto = s:match("^N(%d+) = (%S+) " .. u.uF .. "(.*)$")
    if j then
      ec = ec + 1
      j = tonumber(j)
      cerca(nom .. ": N" .. j, tonumber(v), val["N" .. j], 2e-4, X.esc * u.F * 1e-3)
      local x = val["N" .. j]
      igual(nom .. ": T/C " .. j, resto, abs(x) <= 1e-7 * X.esc * u.F and "" or (x > 0 and " (T)" or " (C)"))
    end
  end
  igual(nom .. ": ecuaciones", k, #barras)
  igual(nom .. ": resultados", ec, #barras)
end

local function revisar(nombre, m, res, u, e, k)
  local X = referencia(m, res)
  local op = { barra = { e }, corte = { k } }
  local caps, tit = generar(nombre, m, res, u, op)
  if not caps then return end
  igual(nombre .. ": capitulo 1", tit[1], "Datos")
  igual(nombre .. ": capitulo 2", tit[2], "Reacciones")
  igual(nombre .. ": capitulo 3", tit[3], "Corte")
  cierto(nombre .. ": barra pedida", tiene(caps.Corte, "Barra buscada: " .. e .. " "))
  local cortadas, aislada, resto = leer_corte(caps.Corte)
  if not cortadas then cierto(nombre .. ": corte", false) return end

  -- quitar las barras cortadas separa la cercha en los dos grupos
  local lado, nl = {}, 0
  for _, n in ipairs(aislada) do cierto(nombre .. ": nudo repetido", not lado[n]); lado[n] = 1; nl = nl + 1 end
  for _, n in ipairs(resto) do cierto(nombre .. ": nudo repetido", not lado[n]); lado[n] = 2; nl = nl + 1 end
  igual(nombre .. ": todos los nudos", nl, #m.nodos)
  cierto(nombre .. ": grupos no vacios", #aislada > 0 and #resto > 0)
  local es = {}
  for _, j in ipairs(cortadas) do es[j] = true end
  cierto(nombre .. ": la buscada se corta", es[e])
  for j, b in ipairs(m.barras) do
    igual(nombre .. ": barra " .. j .. " cortada", es[j] == true, lado[b.ni] ~= lado[b.nj])
  end

  -- la parte aislada con esas fuerzas esta en equilibrio
  local sx, sy, sm = 0, 0, 0
  local function suma(n, fx, fy)
    sx, sy, sm = sx + fx, sy + fy, sm + m.nodos[n].x * fy - m.nodos[n].y * fx
  end
  for _, n in ipairs(aislada) do suma(n, X.F[n][1], X.F[n][2]) end
  for _, j in ipairs(cortadas) do
    local b = m.barras[j]
    local cs, sn = dirb(m, j)
    if lado[b.ni] == 1 then suma(b.ni, cs * X.N[j], sn * X.N[j])
    else suma(b.nj, -cs * X.N[j], -sn * X.N[j]) end
  end
  cerca(nombre .. ": ΣFx", sx, 0, 1e-6, X.esc)
  cerca(nombre .. ": ΣFy", sy, 0, 1e-6, X.esc)
  cerca(nombre .. ": ΣM", sm, 0, 1e-6, X.esc * X.tam)

  local tec = "Ecuación de N" .. e
  igual(nombre .. ": capitulo 4", tit[4], "Parte aislada")
  igual(nombre .. ": capitulo 5", tit[5], tec)
  revisar_ecuaciones(nombre, m, X, u, caps[tec], cortadas, { e })
  local n = #cortadas
  igual(nombre .. ": otras barras", caps["Otras barras del corte"] ~= nil, n == 2 or n == 3)
  if caps["Otras barras del corte"] then
    local otras = {}
    for _, j in ipairs(cortadas) do
      if j ~= e and linea(caps["Otras barras del corte"], "^N(" .. j .. ") = ") then otras[#otras + 1] = j end
    end
    if n == 3 and #otras < 2 then print("  aviso " .. nombre .. ": alguna otra barra sin ecuacion propia") end
    revisar_ecuaciones(nombre .. " otras", m, X, u, caps["Otras barras del corte"], cortadas, otras)
  end
  local c = caps["Comprobación"]
  local oks = 0
  for _, b in ipairs(c) do if b.t == "ok" then oks = oks + 1 end end
  cierto(nombre .. ": comprobacion", oks == 2 and not hay(c, "mal"), texto(c))
  -- N escrita contra res
  local filas
  for _, b in ipairs(c) do if b.t == "tab" then filas = b.filas end end
  igual(nombre .. ": filas", #filas, n)
  for _, f in ipairs(filas) do
    local j = tonumber(f[1])
    local ni = -res.barras[j].fl[1]
    cerca(nombre .. ": tabla N" .. j, tonumber(f[2]), ni * u.F, 2e-4, X.esc * u.F * 1e-3)
  end
  return caps, cortadas
end

-- Existe alguna particion de nudos (recta o no) que despeje la barra e?
local function separable_de_algun_modo(m, e)
  local nn = #m.nodos
  local function vec(j)
    local cs, sn, a = dirb(m, j)
    return { cs, sn, (a.x * sn - a.y * cs) / 10 }
  end
  local function rango(l)
    local base = {}
    for _, v in ipairs(l) do
      local w = { v[1], v[2], v[3] }
      for _, q in ipairs(base) do
        local p = w[1] * q[1] + w[2] * q[2] + w[3] * q[3]
        for k = 1, 3 do w[k] = w[k] - p * q[k] end
      end
      local d = sqrt(w[1] ^ 2 + w[2] ^ 2 + w[3] ^ 2)
      if d > 1e-7 then base[#base + 1] = { w[1] / d, w[2] / d, w[3] / d } end
    end
    return #base
  end
  local b = m.barras[e]
  for mask = 0, 2 ^ nn - 1 do
    local function en(n) return math.floor(mask / 2 ^ (n - 1)) % 2 end
    if en(b.ni) == 1 and en(b.nj) == 0 then
      local otras = {}
      for j, x in ipairs(m.barras) do if j ~= e and en(x.ni) ~= en(x.nj) then otras[#otras + 1] = vec(j) end end
      local r = rango(otras)
      otras[#otras + 1] = vec(e)
      if rango(otras) > r then return true end
    end
  end
  return false
end

local function opciones(m, res, op)
  local t = {}
  for _, o in ipairs(R.opciones(m, res, op)) do t[o.id] = o end
  return t
end

print("== casos de cercha: toda barra y todo corte")
local n_barras, n_cortes, sin = 0, 0, {}
local nombres = { unpack(CC.orden) }
local modelos = {}
for _, k in ipairs(nombres) do modelos[k] = CC.casos[k] end
nombres[#nombres + 1] = "ejemplo Cercha"
modelos["ejemplo Cercha"] = ED.ejemplo("Cercha")
for _, nombre in ipairs(nombres) do
  local m = modelos[nombre]
  local res = S.resolver(m)
  local ok, por = R.aplica(m, res)
  cierto(nombre .. ": aplica", ok, por)
  local X = referencia(m, res)
  local nb, con, tipico = #m.barras, {}, {}
  local lista_sin = {}
  for e = 1, nb do
    n_barras = n_barras + 1
    local ops = opciones(m, res, { barra = { e } })
    igual(nombre .. ": items de barra", #ops.barra.items, nb)
    igual(nombre .. ": barra vigente", ops.barra.sel[1], e)
    if ops.corte then
      con[e] = true
      local items = ops.corte.items
      cierto(nombre .. ": hasta 8 cortes", #items >= 1 and #items <= 8)
      igual(nombre .. ": corte automatico", ops.corte.sel[1], 1)
      local vistos = {}
      for k = 1, #items do
        n_cortes = n_cortes + 1
        local nom = nombre .. " barra " .. e .. " corte " .. k
        cierto(nom .. ": item unico", not vistos[items[k]]); vistos[items[k]] = true
        igual(nom .. ": vigente", opciones(m, res, { barra = { e }, corte = { k } }).corte.sel[1], k)
        local _, cortadas = revisar(nom, m, res, U1, e, k)
        if cortadas and k == 1 and #cortadas == 3 then
          local veces, punta = {}, false
          for _, c in ipairs(cortadas) do
            for _, n in ipairs({ m.barras[c].ni, m.barras[c].nj }) do
              veces[n] = (veces[n] or 0) + 1
              if veces[n] == 3 then punta = true end
            end
          end
          if not punta then tipico[e] = true end
        end
        if cortadas then
          igual(nom .. ": item", items[k], (#cortadas == 1 and "Barra " or "Barras ") .. table.concat(cortadas, ", "))
        end
        revisar(nom .. " (N)", m, res, UN, e, k)
      end
    else
      lista_sin[#lista_sin + 1] = e
      local caps, tit = generar(nombre .. " barra " .. e, m, res, U1, { barra = { e } })
      igual(nombre .. ": sin corte, capitulos", #tit, 3)
      cierto(nombre .. ": sin corte, remite a nudos", hay(caps.Corte, "mal") and tiene(caps.Corte, "Método de los nudos"))
    end
  end
  -- automatica: la de mayor |N| con un corte de 3 barras que no rodea un solo nudo; si no hay, con corte
  local auto = opciones(m, res).barra.sel[1]
  for e = 1, nb do
    if (next(tipico) and tipico or con)[e] then cierto(nombre .. ": automatica es la mayor", abs(X.N[auto]) >= abs(X.N[e]) - 1e-6 * X.esc, auto .. "/" .. e) end
  end
  cierto(nombre .. ": automatica con corte", con[auto] or next(con) == nil)
  if #lista_sin > 0 then
    local de_otro = {}
    for _, e in ipairs(lista_sin) do
      if separable_de_algun_modo(m, e) then de_otro[#de_otro + 1] = e end
    end
    sin[#sin + 1] = nombre .. ": " .. table.concat(lista_sin, ",") .. " (con un corte no recto: "
      .. (#de_otro > 0 and table.concat(de_otro, ",") or "ninguna") .. ")"
  end
end
print("barras: " .. n_barras .. ", cortes revisados: " .. n_cortes)
print("sin corte -> " .. (#sin > 0 and table.concat(sin, "; ") or "ninguna"))

print("== opciones inválidas y avisos")
do
  local m = CC.casos.pratt
  local res = S.resolver(m)
  local nb = #m.barras
  local auto = opciones(m, res).barra.sel[1]
  for _, mala in ipairs({ { 99 }, { 0 }, { 1, 2 } }) do
    local caps = generar("barra mala", m, res, U1, { barra = mala })
    cierto("barra mala avisa", caps.Corte[1].t == "mal")
    cierto("barra mala: automática", tiene(caps.Corte, "Barra buscada: " .. auto .. " "))
    igual("barra mala: vigente", opciones(m, res, { barra = mala }).barra.sel[1], auto)
  end
  cierto("barra vacía: automática sin aviso", generar("vacia", m, res, U1, { barra = {} }).Corte[1].t ~= "mal")
  for e = 1, nb do
    for _, malo in ipairs({ { 99 }, { 0 }, {}, { 1, 2 } }) do
      local op = { barra = { e }, corte = malo }
      local caps = generar("corte malo", m, res, U1, op)
      cierto("corte malo sin error", not hay(caps.Corte, "mal") or not opciones(m, res, op).corte)
      if opciones(m, res, op).corte then igual("corte malo: automático", opciones(m, res, op).corte.sel[1], 1) end
    end
  end
  igual("sin opciones si no aplica", #R.opciones(ED.ejemplo("Portal"), S.resolver(ED.ejemplo("Portal"))), 0)
  cierto("pórtico no aplica", R.aplica(ED.ejemplo("Portal"), S.resolver(ED.ejemplo("Portal"))) == false)

  local function caps_de(k, op)
    local x = CC.casos[k]
    return generar(k, x, S.resolver(x), U1, op)
  end
  local t = caps_de("triarticulada")
  cierto("r > 3 lo dice", tiene(t.Reacciones, "sistema de nudos"))
  cierto("r = 3 equilibrio global", tiene(caps_de("pratt").Reacciones, "Equilibrio de toda la cercha"))
  local c = caps_de("cargas en barras", { barra = { 1 } })
  cierto("carga en barra cortada lo dice", tiene(c["Ecuación de N1"], "lleva carga"))
  local d = caps_de("cargas en barras", { barra = { 4 } })
  cierto("carga axial: N en i y en j", tiene(d["Ecuación de N4"], "en i = ") and tiene(d["Ecuación de N4"], "en j = "))
end

print("== caso de libro (Hibbeler, ej. 6-5)")
do
  -- A(0,0) B(4,0) C(8,0) D(12,0) G(4,3) E(8,3); en E, 400 N hacia la derecha y 1200 N hacia abajo
  local m = CC.modelo({ { 0, 0, CC.PIN }, { 4, 0 }, { 8, 0 }, { 12, 0, CC.ROD },
    { 4, 3 }, { 8, 3, nil, { fx = 0.4, fy = -1.2 } } },
    { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 1, 5 }, { 5, 2 }, { 5, 3 }, { 5, 6 }, { 6, 3 }, { 6, 4 } })
  local res = S.resolver(m)
  local esperado = { [2] = "0.8 kN (T)", [7] = "-0.8 kN (C)", [6] = "0.5 kN (T)" }
  for e, v in pairs(esperado) do
    local hallado = false
    for k, item in ipairs(opciones(m, res, { barra = { e } }).corte.items) do
      if item == "Barras 2, 6, 7" then
        hallado = true
        local caps = revisar("libro " .. e, m, res, U1, e, k)
        cierto("libro: N" .. e .. " = " .. v, tiene(caps["Ecuación de N" .. e], "N" .. e .. " = " .. v),
          texto(caps["Ecuación de N" .. e]))
      end
    end
    cierto("libro: corte 2, 6, 7 ofrecido", hallado)
  end
  local k
  for i, item in ipairs(opciones(m, res, { barra = { 2 } }).corte.items) do
    if item == "Barras 2, 6, 7" then k = i end
  end
  local caps = generar("libro", m, res, U1, { barra = { 2 }, corte = { k } })
  cierto("libro: momentos en G", tiene(caps["Ecuación de N2"], "O = nudo 5"))
end

print(string.format("== test_ritter: %d comprobaciones, %d fallos", total, fallos))
if fallos > 0 then os.exit(1) end
