-- tests/test_estab.lua: memoria de equilibrio y estabilidad (src/metodos/estab.lua).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_estab.lua
local json = require("json")
local S = require("core.solver")
local LA = require("core.linalg")
local Elem = require("core.elemento")
local ED = require("ui.modelo_ed")
local R = require("metodos.estab")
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

---------------------------------------------------------------------- esquema y lectura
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
local function tabla(B, cab1)
  for _, b in ipairs(B) do if b.t == "tab" and b.cab[1] == cab1 then return b end end
end
-- ultimo "ini = valor"
local function valor(B, ini)
  local r
  for _, b in ipairs(B) do
    if b.t == "ec" and b.s:sub(1, #ini + 3) == ini .. " = " then
      r = tonumber((b.s:sub(#ini + 4):match("^%S+")))
    end
  end
  return r
end

---------------------------------------------------------------------- generar
-- Capitulos como { titulo -> bloques }, con la lista de titulos
local function generar(nombre, m, res, u)
  local llamadas, r0 = 0, Elem.resultante
  Elem.resultante = function(...) llamadas = llamadas + 1; return r0(...) end
  local ok, doc = pcall(R.generar, m, res, u or U1)
  Elem.resultante = r0
  if not ok then cierto(nombre .. ": generar", false, doc) return end
  igual(nombre .. ": perezoso", llamadas, 0)
  cierto(nombre .. ": metodo", doc.metodo == "Equilibrio y estabilidad" and doc.sistema == nil)
  local caps, titulos = {}, {}
  for i, c in ipairs(doc.caps) do
    cierto(nombre .. ": capitulo", type(c.titulo) == "string" and type(c.bloques) == "function")
    local okc, B = pcall(c.bloques)
    if not okc then cierto(nombre .. ": " .. c.titulo, false, B) return end
    esquema(nombre .. "/" .. c.titulo, B)
    caps[c.titulo], titulos[i] = B, c.titulo
  end
  return caps, titulos
end

---------------------------------------------------------------------- verificacion independiente
local CAMPO, KRES = { "ux", "uy", "rz" }, { "kx", "ky", "kr" }
-- El movimiento de la tabla no alarga barras, respeta uniones rigidas y apoyos (sin usar B)
local function verificar_mecanismo(nombre, m, B)
  local t = tabla(B, "Nodo")
  if not t then cierto(nombre .. ": tabla del mecanismo", false) return end
  igual(nombre .. ": una fila por nodo", #t.filas, #m.nodos)
  local u, v, th, may = {}, {}, {}, 0
  for i, f in ipairs(t.filas) do
    u[i], v[i], th[i] = tonumber(f[2]), tonumber(f[3]), tonumber(f[4])
    may = max(may, abs(u[i]), abs(v[i]))
  end
  cerca(nombre .. ": mayor desplazamiento 1", may, 1, 1e-4)
  local tol = 3e-4
  for e, b in ipairs(m.barras) do
    local a, c = m.nodos[b.ni], m.nodos[b.nj]
    local L = sqrt((c.x - a.x) ^ 2 + (c.y - a.y) ^ 2)
    local cs, sn = (c.x - a.x) / L, (c.y - a.y) / L
    local du, dv = u[b.nj] - u[b.ni], v[b.nj] - v[b.ni]
    cierto(nombre .. ": barra " .. e .. " no cambia de longitud", abs(du * cs + dv * sn) <= tol, du * cs + dv * sn)
    local psi = (-sn * du + cs * dv) / L
    if b.tipo ~= "cercha" then
      for _, x in ipairs({ { b.ni, b.rot_i }, { b.nj, b.rot_j } }) do
        if not x[2] then
          cierto(nombre .. ": union rigida barra " .. e, th[x[1]] and abs(th[x[1]] - psi) <= tol, th[x[1]])
        end
      end
    end
  end
  for i, n in ipairs(m.nodos) do
    local ap = n.apoyo or {}
    for d, val in ipairs({ u[i], v[i], th[i] or 0 }) do
      if ap[CAMPO[d]] or (ap[KRES[d]] or 0) > 0 then
        cierto(nombre .. ": apoyo del nodo " .. i .. " " .. CAMPO[d], abs(val) <= tol, val)
      end
    end
  end
  local z = {}
  for i = 1, #m.nodos do z[#z + 1] = u[i]; z[#z + 1] = v[i]; z[#z + 1] = th[i] or 0 end
  return z
end

local function revisar(nombre, m, u)
  u = u or U1
  local cl = S.clasificar(m)
  local eq = S.equilibrio(m)
  if not eq then cierto(nombre .. ": modelo valido", false) return end
  cierto(nombre .. ": aplica sin res", R.aplica(m) == true)
  local res, err = S.resolver(m)
  local estable = cl.tipo ~= "inestable"
  if estable then
    cierto(nombre .. ": resuelve", res ~= nil, err and err.msg)
  else
    cierto(nombre .. ": el solver dice MECANISMO", res == nil and err.cod == "MECANISMO", err and err.cod)
    res = { clasif = cl, inestable = true }
  end
  local caps, tit = generar(nombre, m, res, u)
  if not caps then return end
  local mec, g = eq.n_ec - cl.rango, eq.n_inc - cl.rango
  local conteo = eq.n_inc - eq.n_ec
  igual(nombre .. ": conteo = n_inc - n_ec", valor(caps.Conteo, "g"), conteo)
  local rg = caps.Rango
  igual(nombre .. ": ecuaciones", valor(rg, "ecuaciones"), eq.n_ec)
  igual(nombre .. ": incognitas", valor(rg, "incógnitas"), eq.n_inc)
  igual(nombre .. ": rango", valor(rg, "rango de B"), cl.rango)
  igual(nombre .. ": mecanismos", tonumber(texto(rg):match("mecanismos = ecuaciones − rango = (%d+)")), mec)
  igual(nombre .. ": grado", tonumber(texto(rg):match("g = incógnitas − rango = (%d+)")), g)
  local ge, gi = valor(caps.Apoyos, "g externo = r − 3"), valor(caps.Apoyos, "g interno = g − (r − 3)")
  igual(nombre .. ": externo + interno", ge and gi and ge + gi, conteo)
  local n_mec = math.min(mec, 3)
  igual(nombre .. ": capitulos", #tit, 5 + (estable and 1 or n_mec))
  cierto(nombre .. ": titulos", tit[1] == "Datos" and tit[2] == "Conteo" and tit[3] == "Apoyos"
    and tit[4] == "Rango" and tit[#tit] == "Conclusión")
  local fin = caps["Conclusión"]
  if estable then
    cierto(nombre .. ": conclusion estable", tiene(fin, g == 0 and "Estable e isostática"
      or ("hiperestática de grado " .. g)) and not hay(fin, "mal"))
  else
    cierto(nombre .. ": conclusion inestable", tiene(fin, "Inestable: " .. mec .. " mecanismo"))
    if conteo >= 0 then cierto(nombre .. ": mal distribuida", tiene(rg, "distribuidos"), texto(rg)) end
    local Z = {}
    for k = 1, n_mec do
      local t = mec == 1 and "Mecanismo" or ("Mecanismo " .. k .. " de " .. mec)
      cierto(nombre .. ": hay " .. t, caps[t] ~= nil)
      if caps[t] then
        Z[#Z + 1] = verificar_mecanismo(nombre .. " " .. k, m, caps[t])
        cierto(nombre .. ": sugerencia", tiene(caps[t], "Restringir "))
        -- la sugerencia, aplicada de verdad, baja el numero de mecanismos
        local d, i = texto(caps[t]):match("Restringir (%S+) %b() del nodo (%d+)")
        if d then
          local c = ED.copiar(m)
          local n = c.nodos[tonumber(i)]
          n.apoyo = n.apoyo or {}
          n.apoyo[({ u = "ux", v = "uy" })[d] or "rz"] = true
          local q = S.clasificar(c)
          local quedan = q.n_ec - q.rango
          igual(nombre .. ": la sugerencia quita uno", quedan, mec - 1)
          cierto(nombre .. ": lo dice", tiene(caps[t], quedan == 0 and "queda estable"
            or (quedan == 1 and "queda 1 mecanismo" or "quedan " .. quedan .. " mecanismos")))
        end
      end
    end
    igual(nombre .. ": mecanismos independientes", LA.rank(Z, 1e-3, #Z, #m.nodos * 3), n_mec)
    return caps
  end
  -- equilibrio global contra las reacciones del solver
  local B = caps["Equilibrio global"]
  cierto(nombre .. ": equilibrio ok", hay(B, "ok") ~= nil and not hay(B, "mal"), texto(B))
  local esc = 1e-6
  for _, r in pairs(res.reac) do esc = max(esc, abs(r.rx), abs(r.ry), abs(r.mz)) end
  esc = esc * u.F
  local ult
  for _, b in ipairs(B) do if b.t == "tab" and b.cab[1] == "Fuerza" then ult = b end end
  cierto(nombre .. ": tabla de comprobacion", ult ~= nil)
  local vistas = 0
  for _, f in ipairs(ult and ult.filas or {}) do
    local c, i = f[1]:match("^([RM][xy]?)(%d+)$")
    if c then
      local r = res.reac[tonumber(i)]
      local col = ({ Rx = 2, Ry = 3, M = 4 })[c]
      local v = r[({ Rx = "rx", Ry = "ry", M = "mz" })[c]] * u.F
      vistas = vistas + 1
      if c ~= "M" then cerca(nombre .. ": " .. f[1], tonumber(f[col]), v, 2e-4, esc) end
    end
  end
  local esperadas = 0
  for i = 1, #m.nodos do
    local c = m.nodos[i].carga
    for k = 1, 3 do
      if eq.colr[i][k] > 0 then
        local acopla = k < 3
        for e, b in ipairs(m.barras) do
          if (b.ni == i and not eq.geo[e].ri) or (b.nj == i and not eq.geo[e].rj) then acopla = true end
        end
        if acopla or (c and (c.mz or 0) ~= 0) then esperadas = esperadas + 1 end
      end
    end
  end
  igual(nombre .. ": todas las reacciones", vistas, esperadas)
  local despeja = tiene(B, "salen del equilibrio")
  local rext = ge + 3
  igual(nombre .. ": despeja solo isostatica con r = 3", despeja, g == 0 and rext == 3)
  if despeja then
    local n = 0
    for _, b in ipairs(B) do
      local c, i, v = tostring(b.s):match("^([RM][xy]?)(%d+) = (%S+) ")
      if b.t == "ec" and c then
        local r = res.reac[tonumber(i)]
        cerca(nombre .. ": despejada " .. c .. i, tonumber(v),
          r[({ Rx = "rx", Ry = "ry", M = "mz" })[c]] * u.F, 2e-4, esc)
        n = n + 1
      end
    end
    igual(nombre .. ": tres reacciones despejadas", n, 3)
  end
  return caps
end

---------------------------------------------------------------------- modelos
local EMP = { ux = true, uy = true, rz = true }
local PIN = { ux = true, uy = true }
local ROD = { uy = true }
local Em, Am, Im = 2e8, 0.01, 1e-4
local function modelo(nodos, barras)
  local m = { ver = 1, nodos = {}, barras = {} }
  for i, n in ipairs(nodos) do m.nodos[i] = { x = n[1], y = n[2], apoyo = n[3], carga = n[4] } end
  for i, b in ipairs(barras) do
    local t = { ni = b[1], nj = b[2], tipo = "portico", E = Em, A = Am, I = Im, cargas = {} }
    for k, v in pairs(b[3] or {}) do t[k] = v end
    m.barras[i] = t
  end
  return m
end
local C = { tipo = "cercha" }
local function w(v, a, b, v2, dir) return { t = "w", a = a, b = b, w1 = v, w2 = v2 or v, dir = dir } end

print("== estables: casos, nudos y ejemplos")
for _, nombre in ipairs(json.decode_file("tests/ref/indice.json")) do
  local m = json.decode_file("tests/casos/" .. nombre .. ".json")
  revisar(nombre, m)
  revisar(nombre .. " (N)", m, UN)
end
local CN = require("casos_nudos")
local orden = {}
for k in pairs(CN.casos) do orden[#orden + 1] = k end
table.sort(orden)
for _, k in ipairs(orden) do revisar(k, CN.casos[k]) end
for _, nombre in ipairs(ED.ejemplos) do revisar(nombre, ED.ejemplo(nombre)) end

print("== estables a mano")
do
  local c = revisar("viga simple", modelo({ { 0, 0, PIN }, { 6, 0, ROD } }, { { 1, 2, { cargas = { w(-8, 0, 6) } } } }))
  cierto("viga simple: 24", tiene(c["Equilibrio global"], "Ry1 = 24 kN") and tiene(c["Equilibrio global"], "Ry2 = 24 kN"))
  cierto("viga simple: momento", tiene(c["Equilibrio global"], "ΣM en A: 6·Ry2 − 144 = 0"), texto(c["Equilibrio global"]))
  revisar("voladizo inclinado", modelo({ { 1, 2, EMP }, { 4, 6, nil, { fx = 3, fy = -7, mz = 2 } } },
    { { 1, 2, { cargas = { w(-4, 1, 4, -9, "L"), { t = "P", a = 2, p = 5, dir = "GX" }, { t = "M", a = 1, m = 8 },
      { t = "T", du = 20 } } } } }))
  revisar("resortes", modelo({ { 0, 0, PIN }, { 4, 0, { ky = 3000 } } }, { { 1, 2, { cargas = { w(-9, 0, 4) } } } }))
  local r = revisar("resorte de giro", modelo({ { 0, 0, { ux = true, uy = true, kr = 500 } }, { 3, 0, nil, { fy = -4 } } },
    { { 1, 2 } }))
  cierto("resorte en la tabla", tiene(r.Conteo, "M (res.)") and tiene(r.Conteo, "resorte"))
  -- cercha con un momento en un nudo articulado: no cuenta como reaccion
  local t = modelo({ { 0, 0, EMP, { mz = 5 } }, { 4, 0, ROD }, { 2, 2, nil, { fy = -10 } } },
    { { 1, 2, C }, { 2, 3, C }, { 3, 1, C } })
  local c2 = revisar("cercha con empotrado", t)
  cierto("momento no cuenta", tiene(c2.Conteo, "no cuenta") and tiene(c2.Conteo, "g = 3 + 3 − 2·3"), texto(c2.Conteo))
  revisar("portico con momento en nudo articulado", modelo({ { 0, 0, EMP, { mz = 3 } }, { 4, 0, ROD, { fy = -2 } } },
    { { 1, 2, { rot_i = true } } }))
  revisar("sin cargas", modelo({ { 0, 0, EMP }, { 4, 0 } }, { { 1, 2 } }))
end

print("== portico triarticulado")
for _, caso in ipairs({ { "triarticulado", {}, { rot_j = true } }, { "triarticulado doble", { rot_i = true }, { rot_j = true } } }) do
  local b3 = caso[2]
  local m = modelo({ { 0, 0, PIN }, { 0, 3, nil, { fx = 10 } }, { 3, 4, nil, { fy = -12 } }, { 6, 3 }, { 6, 0, PIN } },
    { { 1, 2 }, { 2, 3, caso[3] }, { 3, 4, b3 }, { 4, 5 } })
  local c = revisar(caso[1], m)
  cierto("externo +1, interno -1", valor(c.Apoyos, "g externo = r − 3") == 1
    and valor(c.Apoyos, "g interno = g − (r − 3)") == -1 and tiene(c.Apoyos, "compensar"))
  cierto("4 reacciones: se comprueba", tiene(c["Equilibrio global"], "rótulas"))
end

print("== inestables")
do
  local c = revisar("dos rodillos", modelo({ { 0, 0, ROD }, { 6, 0, ROD } }, { { 1, 2, { cargas = { w(-8, 0, 6) } } } }))
  cierto("paralelas", tiene(c.Apoyos, "paralelas") and tiene(c.Apoyos, "horizontal"), texto(c.Apoyos))
  cierto("conteo -1", valor(c.Conteo, "g") == -1)
  cierto("se mueven los dos", tiene(c.Mecanismo, "se desplazan: 1, 2"))

  local k = revisar("concurrentes", modelo({ { 1, 2, PIN }, { 7, 2, { ux = true } } }, { { 1, 2 } }))
  cierto("punto comun", tiene(k.Apoyos, "concurrentes") and valor(k.Apoyos, "x") == 1 and valor(k.Apoyos, "y") == 2,
    texto(k.Apoyos))
  cierto("conteo 0 pero inestable", valor(k.Conteo, "g") == 0 and tiene(k.Rango, "mal distribuidos")
    or tiene(k.Rango, "distribuidos"), texto(k.Rango))
  local k2 = revisar("concurrentes fuera de la barra", modelo({ { 0, 0, { ux = true } }, { 6, 0, ROD }, { 6, 3, ROD } },
    { { 1, 2 }, { 2, 3 } }))
  cierto("punto (6,0)", valor(k2.Apoyos, "x") == 6 and valor(k2.Apoyos, "y") == 0, texto(k2.Apoyos))
  local k3 = revisar("paralelas inclinadas por vertical", modelo({ { 0, 0, { ux = true } }, { 0, 3, { ux = true } },
    { 0, 6, { ux = true } } }, { { 1, 2 }, { 2, 3 } }))
  cierto("vertical libre", tiene(k3.Apoyos, "desplazamiento vertical"), texto(k3.Apoyos))

  local s = revisar("cercha sin diagonal", modelo({ { 0, 0, PIN }, { 3, 0, ROD }, { 3, 3, nil, { fx = 5 } }, { 0, 3 } },
    { { 1, 2, C }, { 2, 3, C }, { 3, 4, C }, { 4, 1, C } }))
  cierto("cercha -1", valor(s.Conteo, "g") == -1 and tiene(s.Apoyos, "no son paralelas"))
  cierto("cercha: b + r - 2n", tiene(s.Conteo, "g = 4 + 3 − 2·4"))

  local r = revisar("rotula de mas", modelo({ { 0, 0, PIN }, { 3, 0, nil, { fy = -5 } }, { 6, 0, ROD } },
    { { 1, 2, { rot_j = true } }, { 2, 3 } }))
  cierto("rotula: -1", valor(r.Conteo, "g") == -1 and valor(r.Conteo, "c") == 1)
  cierto("sugiere v del nodo 2", tiene(r.Mecanismo, "Restringir v (vertical) del nodo 2"), texto(r.Mecanismo))

  local d = revisar("cercha mal distribuida", modelo(
    { { 0, 0, PIN }, { 1, 0 }, { 2, 0, ROD }, { 0, 1 }, { 1, 1 }, { 2, 1, nil, { fy = -1 } } },
    { { 1, 2, C }, { 2, 3, C }, { 4, 5, C }, { 5, 6, C }, { 1, 4, C }, { 2, 5, C }, { 3, 6, C }, { 1, 5, C },
      { 2, 4, C } }))
  cierto("conteo 0", valor(d.Conteo, "g") == 0 and tiene(d.Rango, "El conteo da 0 ≥ 0"), texto(d.Rango))
  cierto("sobra en otra parte", tiene(d["Conclusión"], "1 vínculos redundantes"))

  local a = revisar("tres articulaciones alineadas", modelo({ { 0, 0, PIN }, { 3, 0, nil, { fy = -5 } }, { 6, 0, PIN } },
    { { 1, 2, { rot_j = true } }, { 2, 3 } }))
  cierto("alineadas: conteo 0", valor(a.Conteo, "g") == 0 and tiene(a.Rango, "distribuidos"))
  cierto("apoyos bien", tiene(a.Apoyos, "no son paralelas"))

  local dos = revisar("dos mecanismos", modelo({ { 0, 0, PIN }, { 2, 0 }, { 4, 0 }, { 6, 0, ROD } },
    { { 1, 2, { rot_j = true } }, { 2, 3, { rot_j = true } }, { 3, 4 } }))
  cierto("dos capitulos", dos["Mecanismo 1 de 2"] and dos["Mecanismo 2 de 2"])
  local cinco = modelo({ { 0, 0, PIN }, { 1, 0 }, { 2, 1 }, { 3, 0 }, { 4, 1 }, { 5, 0 } },
    { { 1, 2, C }, { 2, 3, C }, { 3, 4, C }, { 4, 5, C }, { 5, 6, C } })
  local q = revisar("cadena", cinco)
  cierto("como mucho tres", q["Mecanismo 3 de 5"] and not q["Mecanismo 4 de 5"]
    and tiene(q["Mecanismo 1 de 5"], "primeros 3"))
  -- un solo apoyo, resorte, y apoyos que solo impiden un movimiento
  local u = revisar("un rodillo", modelo({ { 0, 0, ROD }, { 4, 1 } }, { { 1, 2 } }))
  cierto("solo 1 de 3", tiene(u.Apoyos, "solo impiden 1 de los 3"))
  revisar("resorte solo", modelo({ { 0, 0, { ky = 100 } }, { 4, 0, ROD } }, { { 1, 2 } }))
end

print("== aplica con datos no validos")
do
  local ok, msg = R.aplica(modelo({ { 0, 0 }, { 4, 0 } }, { { 1, 2 } }))
  cierto("sin apoyos", ok == false and type(msg) == "string")
  ok, msg = R.aplica({ nodos = {}, barras = {} })
  cierto("vacio", ok == false and type(msg) == "string")
end

print("== al azar")
do
  math.randomseed(7)
  local APOYOS = { PIN, ROD, { ux = true }, EMP, { ky = 500 }, { kr = 50, ux = true } }
  local n, inest = 0, 0
  for caso = 1, 500 do
    local nx = math.random(2, 4)
    local nodos, barras = {}, {}
    for i = 1, nx do
      for j = 1, 2 do
        nodos[#nodos + 1] = { (i - 1) * 3 + math.random(0, 1), (j - 1) * 3, math.random() < 0.3
          and APOYOS[math.random(#APOYOS)] or nil, { fx = math.random(-5, 5), fy = math.random(-5, 5) } }
      end
    end
    local cercha = math.random() < 0.4
    local function mete(a, b)
      local t = cercha and { tipo = "cercha" } or { rot_i = math.random() < 0.2, rot_j = math.random() < 0.2 }
      barras[#barras + 1] = { a, b, t }
    end
    for i = 1, nx do
      mete(2 * i - 1, 2 * i)
      if i < nx then
        mete(2 * i - 1, 2 * i + 1); mete(2 * i, 2 * i + 2)
        if math.random() < 0.5 then mete(2 * i - 1, 2 * i + 2) end
      end
    end
    local m = modelo(nodos, barras)
    if S.equilibrio(m) then
      n = n + 1
      if S.clasificar(m).tipo == "inestable" then inest = inest + 1 end
      revisar("azar " .. caso, m)
    end
  end
  cierto("azar: hay de los dos", n > 200 and inest > 50 and n - inest > 50, n .. "/" .. inest)
  print("modelos al azar: " .. n .. ", inestables: " .. inest)
end

print(string.format("== test_estab: %d comprobaciones, %d fallos", total, fallos))
if fallos > 0 then os.exit(1) end
