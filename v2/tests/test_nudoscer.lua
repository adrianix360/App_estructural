-- tests/test_nudoscer.lua: base de cerchas (metodos/cercha.lua) y metodo de los nudos.
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_nudoscer.lua
local json = require("json")
local S = require("core.solver")
local Elem = require("core.elemento")
local ED = require("ui.modelo_ed")
local C = require("metodos.cercha")
local R = require("metodos.nudoscer")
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

-- fuerzas de barras y reacciones en el nudo n, desde el modelo
local function en_nudo(m, cer, n)
  local t = {}
  for e, b in ipairs(m.barras) do
    local o = b.ni == n and b.nj or (b.nj == n and b.ni) or nil
    if o then
      local dx, dy = m.nodos[o].x - m.nodos[n].x, m.nodos[o].y - m.nodos[n].y
      local L = sqrt(dx * dx + dy * dy)
      t[#t + 1] = { key = "N" .. e, cx = dx / L, cy = dy / L }
    end
  end
  for a, ap in ipairs(cer.apoyos) do
    if ap.nodo == n then t[#t + 1] = { key = "R" .. a, cx = ap.dir == 1 and 1 or 0, cy = ap.dir == 2 and 1 or 0 } end
  end
  return t
end

local function escala(res)
  local e = 1
  for _, b in ipairs(res.barras) do e = max(e, abs(b.fl[1]), abs(b.fl[4])) end
  for _, r in pairs(res.reac) do e = max(e, abs(r.rx), abs(r.ry)) end
  return e
end

local function revisar_progreso(nombre, m, res, cer, inicio)
  local P = nodales(m)
  local esc = escala(res)
  for i = 1, #m.nodos do
    cerca(nombre .. ": px " .. i, cer.nodos[i].px, P[i][1], 1e-6, esc)
    cerca(nombre .. ": py " .. i, cer.nodos[i].py, P[i][2], 1e-6, esc)
  end
  local pasos, quedan, N, Rr = C.progresivo(cer, { inicio = inicio })
  local conocidas = {}
  local q = C.reacciones(cer)
  igual(nombre .. ": reacciones globales solo con r = 3", q ~= nil, #cer.apoyos == 3)
  if q then for a = 1, 3 do conocidas["R" .. a] = q[a] end end
  local function suma(n, val)
    local sx, sy = P[n][1], P[n][2]
    for _, f in ipairs(en_nudo(m, cer, n)) do
      local v = val[f.key]
      if not v then return nil end
      sx, sy = sx + f.cx * v, sy + f.cy * v
    end
    return sx, sy
  end
  for k, p in ipairs(pasos) do
    local nom = nombre .. " paso " .. k
    local desc = {}
    for _, f in ipairs(en_nudo(m, cer, p.nodo)) do
      if not conocidas[f.key] then desc[#desc + 1] = f end
    end
    cierto(nom .. ": 1 o 2 incognitas", #desc == 1 or #desc == 2, #desc)
    igual(nom .. ": son las del paso", #p.incog, #desc)
    if #desc == 2 then
      cierto(nom .. ": no colineales", abs(desc[1].cx * desc[2].cy - desc[1].cy * desc[2].cx) > 1e-9)
    end
    for e, v in pairs(p.N) do cierto(nom .. ": N nueva", not conocidas["N" .. e]); conocidas["N" .. e] = v end
    for a, v in pairs(p.reac) do cierto(nom .. ": R nueva", not conocidas["R" .. a]); conocidas["R" .. a] = v end
    local sx, sy = suma(p.nodo, conocidas)
    cierto(nom .. ": nudo completo", sx ~= nil)
    if sx then cerca(nom .. ": ΣFx", sx, 0, 1e-6, esc); cerca(nom .. ": ΣFy", sy, 0, 1e-6, esc) end
  end
  if inicio then igual(nombre .. ": empieza en el nudo pedido", pasos[1] and pasos[1].nodo, inicio) end
  -- al detenerse ningun nudo tiene 1 o 2 incognitas no colineales
  for n = 1, #m.nodos do
    local desc = {}
    for _, f in ipairs(en_nudo(m, cer, n)) do if not conocidas[f.key] then desc[#desc + 1] = f end end
    cierto(nombre .. ": no quedaba nudo util " .. n, not (#desc == 1
      or (#desc == 2 and abs(desc[1].cx * desc[2].cy - desc[1].cy * desc[2].cx) > 1e-9)), #desc)
  end
  local sis
  if #quedan > 0 then
    sis = C.restante(cer, N, Rr)
    cierto(nombre .. ": sistema", sis ~= nil)
    igual(nombre .. ": sistema cuadrado", #sis.A, #sis.inc)
  end
  local val = {}
  for e = 1, #m.barras do val["N" .. e] = N[e] end
  for a = 1, #cer.apoyos do val["R" .. a] = Rr[a] end
  for n = 1, #m.nodos do
    local sx, sy = suma(n, val)
    cierto(nombre .. ": todo resuelto " .. n, sx ~= nil)
    if sx then cerca(nombre .. ": nudo " .. n .. " x", sx, 0, 1e-6, esc); cerca(nombre .. ": nudo " .. n .. " y", sy, 0, 1e-6, esc) end
  end
  return pasos, quedan, N, Rr, sis
end

-- "0.6·N1 − N2 + 5 = 0" evaluada con los valores mostrados
local function evaluar(s, val)
  local izq = s:match("^(.-) = 0$")
  if not izq then return nil end
  izq = izq:gsub("−", "-"):gsub("·", "*")
  local mag = 1
  izq = izq:gsub("[NR][xy]?%d+", function(k) return "(" .. (val[k] or "nil") .. ")" end)
  for x in izq:gmatch("%d+%.?%d*") do mag = max(mag, tonumber(x)) end
  local f = loadstring("return " .. izq)
  return f and f(), mag
end

local function generar(nombre, m, res, u, op)
  local ok, doc = pcall(R.generar, m, res, u, op)
  if not ok then cierto(nombre .. ": generar", false, doc) return end
  igual(nombre .. ": metodo", doc.metodo, "Método de los nudos")
  local caps, tit = {}, {}
  for i, c in ipairs(doc.caps) do
    cierto(nombre .. ": capitulo", type(c.titulo) == "string" and type(c.bloques) == "function")
    local okc, B = pcall(c.bloques)
    if not okc then cierto(nombre .. ": " .. c.titulo, false, B) return end
    esquema(nombre .. "/" .. c.titulo, B)
    caps[c.titulo], tit[i] = B, c.titulo
  end
  return caps, tit, doc
end

local function revisar(nombre, m, u, op)
  u = u or U1
  local res, err = S.resolver(m)
  if not res then cierto(nombre .. ": resuelve", false, err.msg) return end
  local ok, por = R.aplica(m, res)
  cierto(nombre .. ": aplica", ok, por)
  if not ok then return end
  local esc = escala(res)
  local cer = C.preparar(m, res, u)
  local ops = R.opciones(m, res, op)
  local inicio
  if op and ops[1] then inicio = tonumber(ops[1].items[ops[1].sel[1]]:match("%d+")) end
  local pasos, quedan, N, Rr, sis = revisar_progreso(nombre, m, res, cer, inicio)

  -- contra rigidez
  local _, di, dj = nodales(m)
  for e, b in ipairs(m.barras) do
    local ni, nj = C.extremos(cer, e, N)
    cerca(nombre .. ": Ni " .. e, ni, -res.barras[e].fl[1], 1e-6, esc)
    cerca(nombre .. ": Nj " .. e, nj, res.barras[e].fl[4], 1e-6, esc)
    cerca(nombre .. ": di " .. e, cer.barras[e].di, di[e], 1e-6, esc)
    cerca(nombre .. ": dj " .. e, cer.barras[e].dj, dj[e], 1e-6, esc)
  end
  for a, ap in ipairs(cer.apoyos) do
    local r = res.reac[ap.nodo]
    cerca(nombre .. ": " .. ap.sim, Rr[a], ap.dir == 1 and r.rx or r.ry, 1e-6, esc)
  end
  -- barras cero: las reglas solo senalan barras con N nodal nula
  for _, z in ipairs(C.barras_cero(cer)) do cerca(nombre .. ": barra cero " .. z.barra, N[z.barra], 0, 1e-7, esc) end

  local caps, tit, doc = generar(nombre, m, res, u, op)
  if not caps then return end
  igual(nombre .. ": capitulos", #tit, 5 + #pasos + (#quedan > 0 and 1 or 0))
  cierto(nombre .. ": titulos", tit[1] == "Datos" and tit[2] == "Reacciones" and tit[3] == "Barras de fuerza cero"
    and tit[#tit - 1] == "Resumen" and tit[#tit] == "Comprobación")
  for k, p in ipairs(pasos) do igual(nombre .. ": orden " .. k, tit[3 + k], "Nudo " .. p.nodo) end
  cierto(nombre .. ": comprobacion ok", not hay(caps["Comprobación"], "mal") and hay(caps["Comprobación"], "ok"),
    texto(caps["Comprobación"]))
  -- valores y ecuaciones escritos
  local val = {}
  for e = 1, #m.barras do val["N" .. e] = N[e] * u.F end
  for a, ap in ipairs(cer.apoyos) do val[ap.sim] = Rr[a] * u.F end
  local function revisar_cap(t, B, esperadas)
    local vistas = 0
    for _, b in ipairs(B) do
      if b.t == "ec" then
        local sim, v, resto = b.s:match("^([NR][xy]?%d+) = (%S+) " .. u.uF .. "(.*)$")
        if sim then
          vistas = vistas + 1
          cerca(nombre .. " " .. t .. ": " .. sim, tonumber(v), val[sim], 2e-4, esc * u.F * 1e-3)
          if sim:sub(1, 1) == "N" then
            local x = val[sim]
            local tc = abs(x) <= 1e-7 * esc * u.F and "" or (x > 0 and " (T)" or " (C)")
            igual(nombre .. " " .. t .. ": T/C " .. sim, resto, tc)
          end
        end
        local ec = b.s:match("^ΣF[xy]: (.*)$") or b.s:match("^ΣM: (.*)$") or b.s:match("^→ (.*)$")
          or (t == "Nudos restantes" and b.s:find(" = 0$") and b.s)
        if ec then
          local r, mag = evaluar(ec, val)
          cierto(nombre .. " " .. t .. ": ecuacion " .. ec, r and abs(r) <= 1e-3 * max(mag, esc * u.F), r)
        end
      end
    end
    igual(nombre .. " " .. t .. ": resultados escritos", vistas, esperadas)
  end
  for k, p in ipairs(pasos) do revisar_cap(tit[3 + k], caps[tit[3 + k]], #p.incog) end
  if sis then revisar_cap("Nudos restantes", caps["Nudos restantes"], #sis.inc) end
  local rc = caps.Reacciones
  if #cer.apoyos == 3 then revisar_cap("Reacciones", rc, 3)
  else cierto(nombre .. ": r > 3 explicado", tiene(rc, "incógnitas en sus nudos")) end

  local n = sis and #sis.inc
  igual(nombre .. ": sistema solo si se detiene y n <= 12", doc.sistema ~= nil, n ~= nil and n <= 12)
  if doc.sistema then
    local s = doc.sistema()
    igual(nombre .. ": tamano", #s.A, n)
    for i = 1, n do
      local sm = -s.b[i]
      for j = 1, n do sm = sm + s.A[i][j] * s.x[j] end
      cerca(nombre .. ": A x = b " .. i, sm, 0, 1e-6, esc)
      cierto(nombre .. ": etiqueta", type(s.etq[i]) == "string" and s.clase[i] == 1)
    end
  end
  return caps, pasos, quedan, cer, N
end

print("== casos de cercha")
local datos = {}
for _, k in ipairs(CC.orden) do
  local m = CC.casos[k]
  local cl = S.clasificar(m)
  igual(k .. ": isostatica", cl.tipo, "isostatica")
  local caps, pasos, quedan, cer, N = revisar(k, m)
  datos[k] = { caps = caps, pasos = pasos, quedan = quedan, cer = cer, N = N }
  revisar(k .. " (N)", m, UN)
  -- toda opcion de inicio
  local res = S.resolver(m)
  local ops = res and R.opciones(m, res) or {}
  if ops[1] then
    igual(k .. ": opcion inicio", ops[1].id, "inicio")
    for i = 1, #ops[1].items do
      local _, p = revisar(k .. " inicio " .. i, m, U1, { inicio = { i } })
      cierto(k .. ": empieza en " .. ops[1].items[i], p and ops[1].items[i] == "Nudo " .. p[1].nodo)
    end
    local c2 = revisar(k .. " inicio malo", m, U1, { inicio = { 99 } })
    cierto(k .. ": avisa del nudo malo", c2 and hay(c2["Nudo " .. datos[k].pasos[1].nodo], "mal"))
  end
end

print("== particulares")
for _, k in ipairs({ "pratt", "howe", "warren", "voladizo", "al reves", "barras cero", "triarticulada" }) do
  igual(k .. ": solo nudos", #datos[k].quedan, 0)
end
cierto("fink se detiene", #datos.fink.quedan > 0 and #datos.fink.pasos >= 2)
cierto("compleja: ningun nudo", #datos.compleja.pasos == 0 and #datos.compleja.quedan == 6)
cierto("compleja: lo dice", tiene(datos.compleja.caps["Nudos restantes"], "compuesta o compleja"))
igual("compleja: sin opciones", #R.opciones(CC.casos.compleja, S.resolver(CC.casos.compleja)), 0)
igual("compleja: sistema de 9", #R.generar(CC.casos.compleja, S.resolver(CC.casos.compleja), U1).sistema().x, 9)
cierto("fink grande: sin sistema", R.generar(CC.casos.fink, S.resolver(CC.casos.fink), U1).sistema == nil)
cierto("triarticulada r = 4", #datos.triarticulada.cer.apoyos == 4)
igual("dos barras: nudo libre primero", datos["dos barras"].pasos[1].nodo, 3)
igual("dos barras: tres pasos", #datos["dos barras"].pasos, 3)
do
  local d = datos["barras cero"]
  local l = C.barras_cero(d.cer)
  local z = {}
  for _, x in ipairs(l) do z[x.barra] = x.regla end
  igual("cero: barra 6 (3 barras)", z[6], 3)
  igual("cero: barra 10 (2 barras)", z[10], 2)
  igual("cero: barra 11 (2 barras)", z[11], 2)
  cierto("cero: capitulo", tiene(d.caps["Barras de fuerza cero"], "N6 = 0"))
  cierto("resumen con T y C", tiene(d.caps.Resumen, "| T") and tiene(d.caps.Resumen, "| C")
    and tiene(d.caps.Resumen, "| 0"))
  cierto("cargas en barras explicadas", tiene(datos["cargas en barras"].caps.Datos, "viga simple")
    and tiene(datos["cargas en barras"].caps.Datos, "no es constante")
    and tiene(datos["cargas en barras"].caps.Datos, "Temperatura"))
  cierto("asentamientos", tiene(datos.asentamiento.caps.Datos, "Asentamientos"))
  cierto("resortes", tiene(datos.resortes.caps.Datos, "resorte"))
  cierto("momento en apoyo", tiene(datos["triangulo empotrado"].caps.Datos, "momento aplicado"))
end

print("== casos del repositorio y ejemplos")
local n_cer = 0
for _, nombre in ipairs(json.decode_file("tests/ref/indice.json")) do
  local m = json.decode_file("tests/casos/" .. nombre .. ".json")
  local res = S.resolver(m)
  local ok, por = R.aplica(m, res)
  if ok then n_cer = n_cer + 1; revisar(nombre, m)
  else cierto(nombre .. ": motivo", type(por) == "string") end
end
cierto("hay cerchas en los casos", n_cer >= 2, n_cer)
do
  local m = ED.ejemplo("Cercha"); revisar("ejemplo Cercha", m)
  m = ED.ejemplo("Portal")
  local ok, por = R.aplica(m, S.resolver(m))
  cierto("portico no aplica", not ok and por:find("cerchas"), por)
  local x = CC.modelo({ { 0, 0, CC.PIN }, { 4, 0, CC.PIN }, { 2, 2, nil, { fy = -1 } } },
    { { 1, 2 }, { 2, 3 }, { 3, 1 } })
  ok, por = R.aplica(x, S.resolver(x))
  cierto("hiperestatica no aplica", not ok and por:find("no basta"), por)
  cierto("sin res", R.aplica(x, nil) == false)
  igual("sin opciones si no aplica", #R.opciones(x, S.resolver(x)), 0)
end

print("== al azar")
do
  math.randomseed(11)
  local n, det = 0, 0
  for caso = 1, 300 do
    local nn = math.random(3, 8)
    local nodos, barras = {}, {}
    for i = 1, nn do
      nodos[i] = { i * 2 + math.random(-10, 10) / 10, math.random(-30, 30) / 10, nil,
        math.random() < 0.5 and { fx = math.random(-9, 9), fy = math.random(-9, 9) } or nil }
    end
    barras[1] = { 1, 2 }
    for i = 3, nn do
      if caso % 2 == 0 and i > 3 then
        -- paso de Henneberg II: se parte una barra y se une a un tercer nudo
        local k = math.random(#barras)
        local a, b = barras[k][1], barras[k][2]
        local c
        repeat c = math.random(1, i - 1) until c ~= a and c ~= b
        barras[k] = { a, i }
        barras[#barras + 1] = { i, b }
        barras[#barras + 1] = { i, c }
      else
        local a = math.random(1, i - 1)
        local b = math.random(1, i - 2)
        if b >= a then b = b + 1 end
        barras[#barras + 1] = { a, i }
        barras[#barras + 1] = { i, b }
      end
    end
    nodos[1][3] = CC.PIN
    nodos[math.random(2, nn)][3] = math.random() < 0.8 and CC.ROD or { ux = true }
    local m = CC.modelo(nodos, barras)
    local cl = S.clasificar(m)
    if cl.tipo == "isostatica" then
      local res = S.resolver(m)
      -- se descartan geometrias casi inestables
      if res and escala(res) < 500 then
        n = n + 1
        local _, _, quedan = revisar("azar " .. caso, m)
        if quedan and #quedan > 0 then det = det + 1 end
      end
    end
  end
  cierto("azar: suficientes", n > 150 and det > 0, n .. "/" .. det)
  print("cerchas al azar: " .. n .. ", detenidas: " .. det)
end

print(string.format("== test_nudoscer: %d comprobaciones, %d fallos", total, fallos))
if fallos > 0 then os.exit(1) end
