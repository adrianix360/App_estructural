-- tests/test_henneberg.lua: matriz de equilibrio y Henneberg (metodos/henneberg.lua).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_henneberg.lua
local S = require("core.solver")
local LA = require("core.linalg")
local ED = require("ui.modelo_ed")
local C = require("metodos.cercha")
local R = require("metodos.henneberg")
local CC = require("casos_cercha")
local CN = require("casos_nudos")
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
    elseif b.t == "mat" then
      texto_ok(nombre, b.s)
      texto_ok(nombre, b.u)
      for _, c in ipairs(b.fil) do texto_ok(nombre, c) end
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

---------------------------------------------------------------------- equilibrio propio
local function largo(m, b)
  local a, c = m.nodos[b.ni], m.nodos[b.nj]
  local dx, dy = c.x - a.x, c.y - a.y
  local L = sqrt(dx * dx + dy * dy)
  return L, dx / L, dy / L
end

local function es_cercha(m)
  for _, b in ipairs(m.barras) do
    if not (b.tipo == "cercha" or (b.rot_i and b.rot_j)) then return false end
  end
  return true
end

-- B·q + P = 0 sin usar la matriz: fuerzas sobre cada nudo a partir de N, Mi, Mj y reacciones
local function equilibrio(nombre, m, res, doc, esc)
  local q = {}
  for k, et in ipairs(doc.col) do q[et] = doc.q[k] end
  local P = nodales(m)
  local F = {}
  for i, n in ipairs(m.nodos) do F[i] = { P[i][1], P[i][2], (n.carga or {}).mz or 0 } end
  local cercha = es_cercha(m)
  for e, b in ipairs(m.barras) do
    local L, c, s = largo(m, b)
    local N, Mi, Mj = q["N" .. e], q["Mi" .. e] or 0, q["Mj" .. e] or 0
    cierto(nombre .. ": N en q " .. e, N ~= nil)
    N = N or 0
    local V = (Mi + Mj) / L
    -- fuerzas locales del nudo sobre la barra, cambiadas de signo
    for _, x in ipairs({ { b.ni, -N, V, Mi }, { b.nj, N, -V, Mj } }) do
      local f = F[x[1]]
      f[1] = f[1] - (x[2] * c - x[3] * s)
      f[2] = f[2] - (x[2] * s + x[3] * c)
      f[3] = f[3] - x[4]
    end
  end
  for i = 1, #m.nodos do
    local ap = m.nodos[i].apoyo or {}
    local rx, ry, rm = q["Rx" .. i] or 0, q["Ry" .. i] or 0, q["M" .. i] or 0
    cerca(nombre .. ": ΣFx " .. i, F[i][1] + rx, 0, 1e-6, esc)
    cerca(nombre .. ": ΣFy " .. i, F[i][2] + ry, 0, 1e-6, esc)
    local gira = not cercha
    if gira then
      -- sin giro comun (todo articulado) no hay ecuacion de momentos
      local hay = ap.rz or (ap.kr or 0) > 0
      for _, b in ipairs(m.barras) do
        if (b.ni == i and not (b.rot_i or b.tipo == "cercha"))
          or (b.nj == i and not (b.rot_j or b.tipo == "cercha")) then hay = true end
      end
      if hay then cerca(nombre .. ": ΣM " .. i, F[i][3] + rm, 0, 1e-6, esc) end
    end
    local r = res.reac[i]
    for _, x in ipairs({ { "Rx", "rx" }, { "Ry", "ry" }, { "M", "mz" } }) do
      if q[x[1] .. i] then cerca(nombre .. ": " .. x[1] .. i, q[x[1] .. i], r and r[x[2]] or 0, 1e-6, esc) end
    end
  end
end

---------------------------------------------------------------------- cercha cambiada, por su cuenta
local function reacciones_de(m)
  local t = {}
  for i, n in ipairs(m.nodos) do
    local ap = n.apoyo
    if ap then
      if ap.ux or (ap.kx or 0) > 0 then t[#t + 1] = { i, 1 } end
      if ap.uy or (ap.ky or 0) > 0 then t[#t + 1] = { i, 2 } end
    end
  end
  return t
end

-- resuelve los nudos con las barras dadas y las cargas P; nil si es singular
local function resolver(m, barras, P)
  local r = reacciones_de(m)
  local n = 2 * #m.nodos
  if #barras + #r ~= n then return nil end
  local A = LA.mat(n, n)
  local b = {}
  for e, x in ipairs(barras) do
    local _, c, s = largo(m, x)
    A[2 * x.ni - 1][e], A[2 * x.ni][e] = c, s
    A[2 * x.nj - 1][e], A[2 * x.nj][e] = -c, -s
  end
  for k, x in ipairs(r) do A[2 * x[1] - 2 + x[2]][#barras + k] = 1 end
  if LA.rank(A, 1e-7, n, n) < n then return nil end
  for i = 1, #m.nodos do b[2 * i - 1], b[2 * i] = -P[i][1], -P[i][2] end
  return LA.solve(A, b, n)
end

local function cambiada(m, a, p, q)
  local t = {}
  for e, b in ipairs(m.barras) do t[e] = { ni = b.ni, nj = b.nj } end
  t[a] = { ni = p, nj = q }
  return t
end

local function unidos(m, p, q)
  for _, b in ipairs(m.barras) do
    if (b.ni == p and b.nj == q) or (b.ni == q and b.nj == p) then return true end
  end
  return false
end

-- por fuerza bruta: ¿hay sustituta para a? nudos = debe terminar con el metodo de los nudos
local function hay_sustituta(m, res, a, nudos)
  local cer = C.preparar(m, res, { F = 1 })
  for p = 1, #m.nodos do
    for q = p + 1, #m.nodos do
      if not unidos(m, p, q) then
        local barras = cambiada(m, a, p, q)
        if resolver(m, barras, nodales(m)) then
          if not nudos then return true end
          local c = { nodos = cer.nodos, barras = {}, apoyos = cer.apoyos, esc = cer.esc }
          for e, x in ipairs(barras) do c.barras[e] = C.barra(cer.nodos, x.ni, x.nj, e) end
          local _, quedan = C.progresivo(c)
          if #quedan == 0 then return true, p, q end
        end
      end
    end
  end
  return false
end

local function revisar_henneberg(nombre, m, res, doc, esc)
  local h = doc.h
  local a, p, q = h.a, h.p, h.q
  cierto(nombre .. ": sustituta nueva", p ~= q and not unidos(m, p, q), p .. "-" .. q)
  for _, c in ipairs({ h.c1, h.c2 }) do
    igual(nombre .. ": mismas barras", #c.cer.barras, #m.barras)
    for e, b in ipairs(c.cer.barras) do
      local bien
      if e == a then bien = b.ni == p and b.nj == q
      else bien = b.ni == m.barras[e].ni and b.nj == m.barras[e].nj end
      cierto(nombre .. ": barra cambiada " .. e, bien)
    end
    if not h.restante then igual(nombre .. ": termina nudo a nudo", #c.quedan, 0) end
  end
  local barras = cambiada(m, a, p, q)
  local S1 = resolver(m, barras, nodales(m))
  local U = {}
  for i = 1, #m.nodos do U[i] = { 0, 0 } end
  local x = m.barras[a]
  local _, c, s = largo(m, x)
  U[x.ni] = { c, s }
  U[x.nj] = { -c, -s }
  local s1 = resolver(m, barras, U)
  cierto(nombre .. ": cambiada no singular", S1 ~= nil and s1 ~= nil)
  if not S1 then return end
  for e = 1, #m.barras do
    cerca(nombre .. ": S' " .. e, h.S1[e], S1[e], 1e-6, esc)
    cerca(nombre .. ": s " .. e, h.s[e], s1[e], 1e-6, 1)
  end
  cerca(nombre .. ": X", h.X, -S1[a] / s1[a], 1e-6, esc)
  cerca(nombre .. ": b queda en 0", S1[a] + h.X * s1[a], 0, 1e-6, esc)
  igual(nombre .. ": S(b)", h.Sb, 0)
  local _, di = nodales(m)
  for e = 1, #m.barras do
    local S = e == a and h.X or S1[e] + h.X * s1[e]
    cerca(nombre .. ": S = S' + X·s " .. e, h.S[e], S, 1e-6, esc)
    cerca(nombre .. ": S contra res " .. e, h.S[e], -res.barras[e].fl[1] - di[e], 1e-6, esc)
  end
  for k, r in ipairs(reacciones_de(m)) do
    local v = res.reac[r[1]]
    cerca(nombre .. ": R " .. k, h.Rf[k], r[2] == 1 and v.rx or v.ry, 1e-6, esc)
  end
end

local function escala(res)
  local e = 1
  for _, b in ipairs(res.barras) do
    for a = 1, 6 do e = max(e, abs(b.fl[a])) end
  end
  for _, r in pairs(res.reac) do e = max(e, abs(r.rx), abs(r.ry), abs(r.mz)) end
  return e
end

---------------------------------------------------------------------- un documento
local peor, peor_nom, peor_int, peor_ops = 0, "", 0, 0
local n_restante, n_sin = 0, 0

local function revisar(nombre, m, u, op)
  local res, err = S.resolver(m)
  if not res then cierto(nombre .. ": resuelve", false, err.msg) return end
  local ok, por = R.aplica(m, res)
  cierto(nombre .. ": aplica", ok, por)
  local ops = R.opciones(m, res, op)
  local t0 = os.clock()
  local bien, doc = pcall(R.generar, m, res, u, op)
  if not bien then cierto(nombre .. ": generar", false, doc) return end
  local caps, tit = {}, {}
  for i, c in ipairs(doc.caps) do
    local okc, B = pcall(c.bloques)
    if not okc then cierto(nombre .. ": " .. c.titulo, false, B) return end
    caps[c.titulo], tit[i] = B, c.titulo
  end
  local t = os.clock() - t0
  if t > peor then peor, peor_nom = t, nombre end
  if doc.busqueda then
    peor_int, peor_ops = max(peor_int, doc.busqueda.intentos), max(peor_ops, doc.busqueda.ops)
    cierto(nombre .. ": tope de intentos", doc.busqueda.intentos <= R.MAX_INTENTOS, doc.busqueda.intentos)
  end
  igual(nombre .. ": metodo", doc.metodo, "Matriz de equilibrio y Henneberg")
  for _, k in ipairs(tit) do
    esquema(nombre .. "/" .. k, caps[k] or {})
    for _, b in ipairs(caps[k]) do
      if b.t == "mat" then
        cierto(nombre .. ": matriz etiquetada", #b.m == #b.fil and #b.m > 0)
        for i = 1, #b.m do
          igual(nombre .. ": columnas de matriz", #b.m[i], #b.col)
          cierto(nombre .. ": etiqueta de fila", type(b.fil[i]) == "string")
          for j = 1, #b.col do
            local v = b.m[i][j]
            cierto(nombre .. ": numero", type(v) == "number" and v == v and abs(v) < 1e15)
          end
        end
      end
    end
  end
  cierto(nombre .. ": titulos", tit[1] == "Datos" and tit[2] == "Incógnitas y ecuaciones"
    and tit[3] == "Matriz B y cargas" and tit[#tit] == "Comprobación")
  local g = res.clasif.grado
  igual(nombre .. ": capitulo 4", tit[4], g == 0 and "Solución matricial" or "Rango y grado")
  local comp = caps["Comprobación"]
  cierto(nombre .. ": comprobacion", not hay(comp, "mal") and hay(comp, "ok"), texto(comp))

  local esc = escala(res)
  for _, n in ipairs(m.nodos) do
    local c = n.carga or {}
    esc = max(esc, abs(c.fx or 0), abs(c.fy or 0), abs(c.mz or 0))
  end
  if g == 0 then
    cierto(nombre .. ": q", doc.q ~= nil)
    if doc.q then equilibrio(nombre, m, res, doc, esc) end
    -- valores escritos en las unidades pedidas
    local val = {}
    for k, et in ipairs(doc.col) do val[et] = doc.q[k] * u.F end
    local n = 0
    for _, b in ipairs(caps["Solución matricial"]) do
      if b.t == "tab" then
        for _, f in ipairs(b.filas) do
          n = n + 1
          cerca(nombre .. ": escrito " .. f[1], tonumber(f[2]), val[f[1]], 2e-4, esc * u.F * 1e-3)
          cierto(nombre .. ": unidad", f[3] == u.uF or f[3] == u.uM, f[3])
        end
      end
    end
    igual(nombre .. ": todas las incognitas escritas", n, #doc.col)
  else
    cierto(nombre .. ": por que no se despeja", texto(caps["Rango y grado"]):find("no se puede despejar", 1, true))
    cierto(nombre .. ": sin q ni sistema", doc.q == nil and doc.sistema == nil)
  end
  igual(nombre .. ": sistema solo si n <= 12", doc.sistema ~= nil, g == 0 and #doc.col <= 12)
  if doc.sistema then
    local s = doc.sistema()
    for i = 1, #s.x do
      local sm = -s.b[i]
      for j = 1, #s.x do sm = sm + s.A[i][j] * s.x[j] end
      cerca(nombre .. ": A x = b " .. i, sm, 0, 1e-6, esc)
      cierto(nombre .. ": clase", type(s.etq[i]) == "string" and (s.clase[i] == 1 or s.clase[i] == 2))
    end
  end
  local isost = es_cercha(m) and g == 0
  igual(nombre .. ": sustitucion solo en cercha isostatica", caps["Sustitución"] ~= nil, isost)
  igual(nombre .. ": opcion solo en cercha isostatica", #ops, isost and 1 or 0)
  if doc.h then
    igual(nombre .. ": capitulos Henneberg", #tit, 10)
    revisar_henneberg(nombre, m, res, doc, esc)
    -- tabla de superposicion escrita
    local filas
    for _, b in ipairs(caps["Superposición"]) do if b.t == "tab" then filas = b.filas break end end
    igual(nombre .. ": filas de superposicion", #filas, #m.barras + 1)
    for e = 1, #m.barras do cerca(nombre .. ": S escrita " .. e, tonumber(filas[e][5]), doc.h.S[e] * u.F, 2e-4,
      esc * u.F * 1e-3) end
    igual(nombre .. ": fila b en 0", filas[#filas][5], "0")
    cierto(nombre .. ": X en " .. u.uF, tiene(caps["Fuerza X"], " " .. u.uF))
  end
  return doc, caps, tit, res
end

---------------------------------------------------------------------- pruebas
print("== cerchas, con toda opción de quitar")
local d = {}
for _, k in ipairs(CC.orden) do
  local m = CC.casos[k]
  local doc, caps, _, res = revisar(k, m, U1)
  d[k] = { doc = doc, caps = caps }
  revisar(k .. " (N)", m, UN)
  local ops = R.opciones(m, res)
  igual(k .. ": opcion quitar", ops[1].id, "quitar")
  igual(k .. ": items", #ops[1].items, #m.barras + 1)
  igual(k .. ": automatica", ops[1].items[1], "Automática")
  for i = 1, #ops[1].items do
    local nom = k .. " quitar " .. i
    local dd, cc = revisar(nom, m, i % 2 == 0 and UN or U1, { quitar = { i } })
    igual(nom .. ": sel", R.opciones(m, res, { quitar = { i } })[1].sel[1], i)
    if dd and i > 1 then
      local a = i - 1
      if dd.h then
        igual(nom .. ": quita la pedida", dd.h.a, a)
        if dd.h.restante then n_restante = n_restante + 1 end
        if dd.h.restante then
          cierto(nom .. ": ninguna sustituta termina por nudos", not hay_sustituta(m, res, a, true))
          cierto(nom .. ": lo dice", tiene(cc["Sustitución"], "Ninguna sustituta termina"))
        end
      else
        n_sin = n_sin + 1
        cierto(nom .. ": no habia sustituta", not hay_sustituta(m, res, a, false))
        cierto(nom .. ": lo dice", hay(cc["Sustitución"], "mal") and not cc["Fuerza X"])
      end
    end
  end
  local dd, cc = revisar(k .. " opcion mala", m, U1, { quitar = { 99 } })
  cierto(k .. ": avisa", cc and hay(cc["Sustitución"], "mal"))
  igual(k .. ": mala = automatica", dd and dd.h and dd.h.a, d[k].doc.h and d[k].doc.h.a)
end

print("== particulares")
cierto("hay casos con sistema de nudos y sin sustituta", n_restante > 0 and n_sin > 0, n_restante .. "/" .. n_sin)
for _, k in ipairs({ "compleja", "compleja prisma", "compleja ocho", "fink" }) do
  local h = d[k].doc.h
  cierto(k .. ": Henneberg automatico", h and not h.restante)
end
for _, k in ipairs({ "pratt", "warren", "triarticulada", "dos barras" }) do
  cierto(k .. ": no hace falta", d[k].doc.h == nil and tiene(d[k].caps["Sustitución"], "no hace falta"))
end
do
  local m = CC.casos["dos barras"]
  local res = S.resolver(m)
  local doc = R.generar(m, res, U1, { quitar = { 2 } })
  cierto("dos barras: sin sustituta", doc.h == nil and hay(doc.caps[5].bloques(), "mal"))
  igual("dos barras: sigue la matriz", doc.caps[#doc.caps].titulo, "Comprobación")
end

print("== matriz: marcos y demás (casos_nudos)")
local nombres = {}
for k in pairs(CN.casos) do nombres[#nombres + 1] = k end
table.sort(nombres)
local iso, hip = 0, 0
for _, k in ipairs(nombres) do
  local m = CN.casos[k]
  local res = S.resolver(m)
  if res then
    local doc = revisar("nudos " .. k, m, U1)
    revisar("nudos " .. k .. " (N)", m, UN)
    if doc then
      if res.clasif.grado == 0 then iso = iso + 1 else hip = hip + 1 end
    end
  end
end
cierto("hay de todo", hip > 10, iso .. "/" .. hip)
for _, k in ipairs(ED.ejemplos) do revisar("ejemplo " .. k, ED.ejemplo(k), U1) end
do
  -- marcos isostaticos con cargas en barra
  local W = { t = "w", a = 0, b = 5, w1 = -6, w2 = -10 }
  local function marco(cargas, rot)
    return { ver = 1,
      nodos = { { x = 0, y = 0, apoyo = { ux = true, uy = true } }, { x = 0, y = 4, carga = { fx = 8, fy = 0, mz = 3 } },
        { x = 5, y = 4 }, { x = 5, y = 0, apoyo = { uy = true } } },
      barras = {
        { ni = 1, nj = 2, E = 2e8, A = 0.01, I = 2e-4, cargas = { { t = "P", a = 2, p = 5, dir = "GX" } } },
        { ni = 2, nj = 3, E = 2e8, A = 0.01, I = 2e-4, cargas = cargas, rot_j = rot },
        { ni = 3, nj = 4, E = 2e8, A = 0.01, I = 2e-4, cargas = { { t = "M", a = 1, m = 7 } } } } }
  end
  local doc, caps = revisar("marco isostatico", marco({ W, { t = "P", a = 1, p = 9, dir = "LX" } }), U1)
  cierto("marco: resuelto", doc and doc.q ~= nil)
  cierto("marco: cargas y momentos dichos", tiene(caps["Incógnitas y ecuaciones"], "viga simple"))
  cierto("marco: axial", tiene(caps["Solución matricial"], "carga axial"))
  revisar("marco isostatico (N)", marco({ W, { t = "P", a = 1, p = 9, dir = "LX" } }), UN)
end

print("== cerchas de 20 nudos (búsqueda y tiempo)")
do
  -- al azar: impares, todos los nudos con 3 barras (muy complejas); pares, nucleo compleja
  -- (K3,3) mas 14 nudos agregados con dos barras o partiendo una barra
  math.randomseed(5)
  local n = 0
  for intento = 1, 4000 do
    if n >= 24 then break end
    local nn = 20
    local nodos, barras, usada, deg = {}, {}, {}, {}
    for i = 1, nn do
      local a = 2 * math.pi * i / nn
      nodos[i] = { 10 * math.cos(a) + math.random(-20, 20) / 10, 10 * math.sin(a) + math.random(-20, 20) / 10, nil,
        i % 3 == 0 and { fx = math.random(-9, 9), fy = math.random(-9, 9) } or nil }
      deg[i] = 0
    end
    local function une(p, q)
      if p == q or usada[p .. ":" .. q] then return false end
      usada[p .. ":" .. q], usada[q .. ":" .. p] = true, true
      barras[#barras + 1] = { p, q }
      deg[p], deg[q] = deg[p] + 1, deg[q] + 1
      return true
    end
    if intento % 2 == 1 then
      for i = 1, nn do une(i, i % nn + 1) end
      for v = 1, 2000 do
        if #barras >= 2 * nn - 3 then break end
        local bajos = {}
        for i = 1, nn do if deg[i] < 3 then bajos[#bajos + 1] = i end end
        local p = bajos[1] or math.random(nn)
        local q = (#bajos > 1 and v < 200) and bajos[math.random(2, #bajos)] or math.random(nn)
        une(p, q)
      end
    else
      for _, b in ipairs(CC.casos.compleja.barras) do une(b.ni, b.nj) end
      for i = 7, nn do
        local p = math.random(1, i - 1)
        local q = math.random(1, i - 2)
        if q >= p then q = q + 1 end
        if math.random() < 0.4 then
          local k = math.random(#barras)
          local x, y = barras[k][1], barras[k][2]
          local z
          repeat z = math.random(1, i - 1) until z ~= x and z ~= y
          barras[k] = { x, i }
          usada[x .. ":" .. y], usada[y .. ":" .. x] = nil, nil
          usada[x .. ":" .. i], usada[i .. ":" .. x] = true, true
          une(i, y)
          une(i, z)
        else
          une(i, p)
          une(i, q)
        end
      end
    end
    nodos[1][3], nodos[11][3] = CC.PIN, CC.ROD
    local m = CC.modelo(nodos, barras)
    local res = #barras == 37 and S.clasificar(m).tipo == "isostatica" and S.resolver(m)
    if res and escala(res) < 300 and (intento % 2 == 1) == (n % 2 == 0) then
      n = n + 1
      local doc = revisar("20 nudos " .. n, m, U1)
      if doc then
        print(string.format("  caso %2d: intentos %d, operaciones %d, %s", n, doc.busqueda.intentos,
          doc.busqueda.ops, doc.h and "resuelta" or "sin cambio de una barra"))
      end
      revisar("20 nudos " .. n .. " fija", m, UN, { quitar = { 2 + n } })
    end
  end
  cierto("20 nudos: casos", n >= 24, n)

  -- dos nucleos complejos encadenados: una sola sustitucion no basta
  local m = CC.casos.compleja
  local nodos, barras = {}, {}
  for _, nd in ipairs(m.nodos) do nodos[#nodos + 1] = { nd.x, nd.y, nd.apoyo, nd.carga } end
  for _, b in ipairs(m.barras) do barras[#barras + 1] = { b.ni, b.nj } end
  for _, nd in ipairs(m.nodos) do nodos[#nodos + 1] = { nd.x + 14.3, nd.y + 1.7, nil, nd.carga } end
  for _, b in ipairs(m.barras) do barras[#barras + 1] = { b.ni + 6, b.nj + 6 } end
  barras[#barras + 1] = { 2, 11 }
  barras[#barras + 1] = { 3, 10 }
  barras[#barras + 1] = { 4, 12 }
  local x = CC.modelo(nodos, barras)
  igual("doble: isostatica", S.clasificar(x).tipo, "isostatica")
  local doc, caps = revisar("doble nucleo", x, U1)
  cierto("doble: sin cambio de una barra", doc and doc.h == nil and hay(caps["Sustitución"], "mal"))
  local res = S.resolver(x)
  for a = 1, #x.barras do
    cierto("doble: ninguna con la barra " .. a, not hay_sustituta(x, res, a, true))
  end
  revisar("doble nucleo quitar 1", x, U1, { quitar = { 2 } })
  -- tope: con uno solo se dice
  local tope = R.MAX_INTENTOS
  R.MAX_INTENTOS = 1
  local corto = R.generar(x, res, U1)
  cierto("tope: lo dice", corto.busqueda.intentos <= 1 and tiene(corto.caps[5].bloques(), "tope"))
  R.MAX_INTENTOS = tope
end

print(string.format("peor generar: %.3f s (%s); máx intentos %d, operaciones %d", peor, peor_nom, peor_int, peor_ops))
print(string.format("== test_henneberg: %d comprobaciones, %d fallos", total, fallos))
if fallos > 0 then os.exit(1) end
