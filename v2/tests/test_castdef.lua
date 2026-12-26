-- tests/test_castdef.lua: memoria de Castigliano para deflexiones (src/metodos/castdef.lua).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_castdef.lua
local json = require("json")
local S = require("core.solver")
local Pt = require("metodos.punto")
local R = require("metodos.castdef")
local abs, max, sqrt = math.abs, math.max, math.sqrt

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

---------------------------------------------------------------------- lectura
local function texto(B)
  local t = {}
  for _, b in ipairs(B) do
    if b.s then t[#t + 1] = b.s end
    if b.t == "tab" then for _, f in ipairs(b.filas) do t[#t + 1] = table.concat(f, " | ") end end
  end
  return table.concat(t, "\n")
end
local function tabla(B, cab1)
  for _, b in ipairs(B) do if b.t == "tab" and b.cab[1] == cab1 then return b end end
end
local function tiene(B, s) return texto(B):find(s, 1, true) ~= nil end
local function hay(B, tipo) for _, b in ipairs(B) do if b.t == tipo then return b.s end end end

local TITULOS = { "Datos", "Teorema y fuerza Q", "Esfuerzos con Q", "Derivadas",
  "Integración con Q = 0", "Resultado", "Comprobación" }
local CDR = { "ux", "uy", "rz" }

local function capitulos(nombre, m, res, u, op)
  local ok, doc = pcall(R.generar, m, res, u, op)
  if not ok then cierto(nombre .. ": generar", false, doc) return end
  cierto(nombre .. ": capitulos", doc.metodo == "Castigliano (deflexiones)" and #doc.caps == #TITULOS)
  cierto(nombre .. ": sin sistema", doc.sistema == nil)
  local caps = {}
  for i, c in ipairs(doc.caps) do
    cierto(nombre .. ": titulo", c.titulo == TITULOS[i] and type(c.bloques) == "function")
    local okc, B = pcall(c.bloques)
    if not okc then cierto(nombre .. ": " .. c.titulo, false, B) return end
    esquema(nombre .. "/" .. c.titulo, B)
    for _, b in ipairs(B) do
      local s = b.s or ""
      cierto(nombre .. ": sin combinados", not s:find("\204[\128-\191]") and not s:find("\205[\128-\175]"), s)
      if b.t == "ec" then
        local _, n = s:gsub("=", "")
        cierto(nombre .. ": una igualdad", n <= 1, s)
      end
    end
    caps[i] = B
  end
  return caps
end

-- Reacciones por unidad de Q mostradas en equilibrio con Q = 1.
local function equilibrio_Q(nombre, m, B, pt)
  local t, visto
  for _, b in ipairs(B) do
    if b.t == "h" then visto = b.s == "Reacciones por cada unidad de Q"
    elseif visto and b.t == "tab" then t = b end
  end
  if not t then return cierto(nombre .. ": tabla de Q", false) end
  local fx, fy, mz, mag = 0, 0, 0, 1
  local n = m.nodos[pt.nodo]
  local function suma(nodo, x, y, z)
    fx, fy = fx + x, fy + y
    mz = mz + z + nodo.x * y - nodo.y * x
    mag = mag + abs(z) + abs(nodo.x * y) + abs(nodo.y * x)
  end
  suma(n, pt.k == 1 and 1 or 0, pt.k == 2 and 1 or 0, pt.k == 3 and 1 or 0)
  for _, f in ipairs(t.filas) do
    suma(m.nodos[tonumber(f[1])], tonumber(f[2]) or 0, tonumber(f[3]) or 0, tonumber(f[4]) or 0)
  end
  cierto(nombre .. ": equilibrio con Q", abs(fx) < 2e-3 and abs(fy) < 2e-3 and abs(mz) < 2e-4 * mag,
    fx .. " " .. fy .. " " .. mz)
end

local function evalua(s, x)
  local f = loadstring("local x = ... return " .. s)
  return f and f(x)
end
-- "real + (unit)·Q" -> real, unit
local function partes(s)
  local unit = s:match("^%((.*)%)·Q$")
  if unit then return "0", unit end
  local real, u2 = s:match("^(.-) %+ %((.*)%)·Q$")
  if real then return real, u2 end
  return s, "0"
end
local function valp(p, x)
  local v, mag, q = 0, 0, 1
  for i = 1, #p do v, mag, q = v + p[i] * q, mag + abs(p[i] * q), q * x end
  return v, mag
end

-- M(x) y N(x) con Q: la parte real contra res, la de Q contra el estado unitario y contra
-- las derivadas; en isostaticas, ademas, contra resolver el modelo con la carga puesta.
local function expresiones(nombre, m, res, u, caps, pt, sin_barras)
  local V = Pt.virtual(m, res, pt)
  local tr = Pt.reales(m, res)
  local res2
  if res.clasif.grado == 0 then
    local c = {}
    for k, v in pairs(m) do c[k] = v end
    c.nodos = {}
    for i, nd in ipairs(m.nodos) do c.nodos[i] = nd end
    local nd, carga = {}, {}
    for k, v in pairs(m.nodos[pt.nodo]) do nd[k] = v end
    for k, v in pairs(nd.carga or {}) do carga[k] = v end
    local campo = ({ "fx", "fy", "mz" })[pt.k]
    carga[campo] = (carga[campo] or 0) + 1
    nd.carga, c.nodos[pt.nodo] = carga, nd
    res2 = S.resolver(c)
    Pt.reales(c, res2)
  end
  local esc = 0
  for e = 1, #m.barras do
    for a = 1, 6 do esc = max(esc, abs(res.barras[e].fl[a])) end
  end
  local der, e = {}, nil
  for _, b in ipairs(caps[4]) do
    if b.t == "h" then e = tonumber(b.s:match("^Barra (%d+) "))
    elseif b.t == "ec" and e then
      local c, s = b.s:match("^∂([MN])/∂Q = (.+)$")
      if c then der[e .. c] = s end
    end
  end
  local x0, x1, lineas
  e, lineas = nil, 0
  for _, b in ipairs(caps[3]) do
    if b.t == "h" then e = tonumber(b.s:match("^Barra (%d+) "))
    elseif b.t == "p" then
      local a, c = b.s:match("^Tramo de x = (%S+) a (%S+) m$")
      if a then x0, x1 = tonumber(a), tonumber(c) end
    elseif b.t == "ec" and e then
      local c, s = b.s:match("^([MN])%(x%) = (.+)$")
      if c then
        lineas = lineas + 1
        local real, unit = partes(s)
        local x = (x0 + x1) / 2
        local i
        for k, t in ipairs(tr[e]) do if x > t.x0 and x < t.x1 then i = k end end
        local vr, mr = valp(tr[e][i][c], x)
        local vu, mu = valp(c == "M" and V.m[e] or { V.n[e] }, x)
        local L = V.eq.geo[e].L
        cierto(nombre .. ": parte real " .. b.s, evalua(real, x) ~= nil
          and abs(evalua(real, x) - vr * u.F) <= (2e-3 * mr + 1e-6 * esc * max(1, L)) * u.F, b.s)
        cierto(nombre .. ": parte de Q " .. b.s, evalua(unit, x) ~= nil
          and abs(evalua(unit, x) - vu) <= 2e-3 * mu + 1e-6, b.s)
        cierto(nombre .. ": derivada " .. b.s, der[e .. c] == unit, tostring(der[e .. c]))
        if res2 then
          local v2, m2 = valp(res2.barras[e].tramos[1][c], x)
          for _, t in ipairs(res2.barras[e].tramos) do
            if x > t.x0 and x < t.x1 then v2, m2 = valp(t[c], x) end
          end
          cierto(nombre .. ": Q = 1 resuelto " .. b.s,
            abs(v2 - vr - vu) <= 1e-6 * (m2 + mr + 1), v2 - vr .. " " .. vu)
        end
      end
    end
  end
  -- con mas de 8 barras y ningun aporte no se detalla ninguna
  cierto(nombre .. ": hay expresiones", lineas > 0 or sin_barras)
end

local function resultado(B, simb)
  for _, b in ipairs(B) do
    local v = b.t == "ec" and b.s:match("^" .. simb .. " = (%S+)")
    if v then return tonumber(v) end
  end
end

---------------------------------------------------------------------- revision de un punto
local puntos_revisados, ceros, sin_gdl = 0, 0, 0
local function revisar_punto(nombre, m, res, u, op, i, pt, solo_m)
  local caps = capitulos(nombre, m, res, u, op)
  if not caps then return end
  puntos_revisados = puntos_revisados + 1
  local giro = pt.k == 3
  local f, simb = giro and 1 or u.D, giro and "θ" or "δ"
  local ref = res.d[pt.nodo][CDR[pt.k]] * f
  -- escala: mayor desplazamiento del mismo tipo
  local esc = 0
  for _, d in ipairs(res.d) do
    if giro then esc = max(esc, abs(d.rz or 0)) else esc = max(esc, abs(d.ux), abs(d.uy)) end
  end
  esc = esc * f
  for k, B in ipairs(caps) do
    cierto(nombre .. ": sin mal en " .. TITULOS[k], hay(B, "mal") == nil, hay(B, "mal"))
  end
  cierto(nombre .. ": se nombra el punto", tiene(caps[2], "nodo " .. pt.nodo))
  equilibrio_Q(nombre, m, caps[3], pt)
  expresiones(nombre, m, res, u, caps, pt, #m.barras > 8 and resultado(caps[6], simb) == 0)
  local carga = m.nodos[pt.nodo].carga
  local hayP = ((carga or {})[({ "fx", "fy", "mz" })[pt.k]] or 0) ~= 0
  cierto(nombre .. ": aviso de carga en Q", tiene(caps[2], "Q se suma a ella") == hayP)

  local v = resultado(caps[6], simb)
  cierto(nombre .. ": hay resultado", v ~= nil)
  if not v then return end
  if v == 0 then ceros = ceros + 1 end
  local t = tabla(caps[6], "Aporte")
  local suma, mag, por = 0, 0, {}
  for _, fila in ipairs(t and t.filas or {}) do
    local x = tonumber(fila[2])
    suma, mag = suma + x, mag + abs(x)
    por[fila[1]] = x
  end
  cerca(nombre .. ": los aportes suman el total", suma, v, 2e-4, mag)
  if not solo_m then
    cerca(nombre .. ": contra res.d", v, ref, 1e-4, mag * 2e-4 + esc * 1e-6 + 1e-9)
    cierto(nombre .. ": comprobacion ok", tiene(caps[7], "Los dos métodos coinciden"))
  else
    cierto(nombre .. ": Solo M sin contraste ok", not tiene(caps[7], "Los dos métodos"))
    cierto(nombre .. ": se dice la diferencia", tiene(caps[7], "Diferencia:") or tiene(caps[7], "no cambia"))
    for nom in pairs(por) do
      local e = tonumber(nom:match("^B(%d+) %(N%)$"))
      if e then
        local b = m.barras[e]
        cierto(nombre .. ": N solo en cercha", b.tipo == "cercha" or (b.rot_i and b.rot_j), nom)
      end
    end
  end

  -- derivada numerica de la energia
  local dn
  for _, b in ipairs(caps[7]) do
    local x = b.t == "ec" and b.s:match("^" .. simb .. " = (%S+) %S+$")
    if x then dn = tonumber(x) end
  end
  cierto(nombre .. ": hay derivada numerica", dn ~= nil)
  if dn then cerca(nombre .. ": derivada numerica", dn, v, 2e-4, mag * 2e-4 + esc * 1e-6 + 1e-9) end
  cierto(nombre .. ": derivada ok", tiene(caps[7], "La derivada numérica coincide"))

  -- integrales: cada linea cuadra con su cociente y con la tabla de aportes
  local e, cociente
  for _, b in ipairs(caps[5]) do
    if b.t == "h" then e = b.s:match("^Barra (%d+) ")
    elseif b.t == "ec" and e then
      local tipo, a, d = b.s:match("^" .. simb .. "([MN]) = (%S+)/([%d%.e%+%-]+)$")
      if tipo then
        cociente = tonumber((a:gsub("[%(%)]", ""))) / tonumber(d) * f
      else
        local tp, x = b.s:match("^" .. simb .. "([MN]) = (%S+) %S+$")
        if tp then
          local nom = "B" .. e .. " (" .. tp .. ")"
          cerca(nombre .. ": cociente " .. nom, cociente, tonumber(x), 3e-4, esc * 1e-6)
          cerca(nombre .. ": integral = aporte " .. nom, tonumber(x), por[nom] or 0, 1e-9)
        end
      end
    elseif b.t == "tab" and b.cab[1] == "Barra" then
      for _, fila in ipairs(b.filas) do
        local N, n, L, EA, x = tonumber(fila[2]), tonumber(fila[3]), tonumber(fila[4]), tonumber(fila[5]),
          tonumber(fila[6])
        cerca(nombre .. ": N·n·L/EA " .. fila[1], N * n * L / EA * f, x, 5e-4, esc * 1e-6 + 1e-9)
        cerca(nombre .. ": fila = aporte " .. fila[1], x, por["B" .. fila[1] .. " (N)"] or 0, 1e-9)
      end
    end
  end
  return v, caps
end

-- Todos los puntos de un modelo. Devuelve los valores mostrados por punto.
local function revisar(nombre, m, u, solo_m)
  u = u or U1
  local res, err = S.resolver(m)
  if not res then cierto(nombre .. ": resolver", false, err and err.msg) return end
  local pts = Pt.lista(m, res)
  if #pts == 0 then -- todo empotrado: no hay que buscar
    sin_gdl = sin_gdl + 1
    cierto(nombre .. ": sin GDL no aplica", R.aplica(m, res) == false)
    return
  end
  cierto(nombre .. ": aplica", R.aplica(m, res) == true)
  local ops = R.opciones(m, res)
  cierto(nombre .. ": opciones", #ops == 2 and ops[1].id == "punto" and ops[1].n == 1
    and ops[2].id == "terminos" and #ops[1].items == #pts and ops[2].sel[1] == 1)
  -- la lista contiene justo los GDL libres
  local n = 0
  for i, nd in ipairs(m.nodos) do
    local ap = nd.apoyo or {}
    n = n + (ap.ux and 0 or 1) + (ap.uy and 0 or 1) + ((ap.rz or res.d[i].rz == nil) and 0 or 1)
  end
  cierto(nombre .. ": numero de puntos", n == #pts, n .. "/" .. #pts)
  local val = {}
  for i, pt in ipairs(pts) do
    local op = { punto = { i }, terminos = solo_m and { 2 } or nil }
    val[pt.etq] = revisar_punto(nombre .. " [" .. pt.etq .. "]", m, res, u, op, i, pt, solo_m)
  end
  return val, res, pts
end

local function copia(t)
  if type(t) ~= "table" then return t end
  local r = {}
  for k, v in pairs(t) do r[k] = copia(v) end
  return r
end

-- El mismo modelo con todas las barras dibujadas al reves.
local function al_reves(m)
  local r = copia(m)
  for _, b in ipairs(r.barras) do
    local a, c = r.nodos[b.ni], r.nodos[b.nj]
    local L = sqrt((c.x - a.x) ^ 2 + (c.y - a.y) ^ 2)
    b.ni, b.nj = b.nj, b.ni
    b.rot_i, b.rot_j = b.rot_j, b.rot_i
    for _, q in ipairs(b.cargas or {}) do
      local s = (q.dir == "L" or q.dir == "LX") and -1 or 1
      if q.t == "P" then q.a, q.p = L - q.a, q.p * s
      elseif q.t == "M" then q.a = L - q.a
      elseif q.t == "T" then q.dg = q.dg and -q.dg
      else
        local a1, b1 = q.a or 0, q.b or L
        q.a, q.b = L - b1, L - a1
        q.w1, q.w2 = (q.w2 or q.w1) * s, q.w1 * s
      end
    end
  end
  return r
end

local function completo(nombre, m)
  local v, res = revisar(nombre, m, U1)
  revisar(nombre .. " (N)", m, UN)
  revisar(nombre .. " (Solo M)", m, U1, true)
  local r = revisar(nombre .. " (al reves)", al_reves(m), U1)
  if v and r then
    local esc = 0
    for _, x in pairs(v) do esc = max(esc, abs(x)) end
    for k, x in pairs(v) do cerca(nombre .. ": al reves " .. k, r[k], x, 1e-4, esc * 1e-5) end
  end
  return v, res
end

---------------------------------------------------------------------- casos de archivo y de nudos
print("== casos de tests/casos")
local n_iso, n_hip = 0, 0
for _, nombre in ipairs(json.decode_file("tests/ref/indice.json")) do
  local m = json.decode_file("tests/casos/" .. nombre .. ".json")
  local res = S.resolver(m)
  if res.clasif.grado >= 1 then n_hip = n_hip + 1 else n_iso = n_iso + 1 end
  completo(nombre, m)
end
cierto("hay isostaticas e hiperestaticas", n_iso >= 1 and n_hip >= 8, n_iso .. "/" .. n_hip)

print("== casos de nudos")
local CN = require("casos_nudos")
local orden = {}
for k in pairs(CN.casos) do orden[#orden + 1] = k end
table.sort(orden)
for _, k in ipairs(orden) do completo(k, CN.casos[k]) end

---------------------------------------------------------------------- casos a mano
print("== casos a mano")
local EMP = { ux = true, uy = true, rz = true }
local PIN = { ux = true, uy = true }
local ROD = { uy = true }
local Em, Am, Im = 2e8, 0.01, 1e-4
local EI, EA = Em * Im, Em * Am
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
local function w(v, a, b, v2, dir) return { t = "w", a = a, b = b, w1 = v, w2 = v2 or v, dir = dir } end
local C = { tipo = "cercha" }

do -- libro: voladizo con carga en la punta: δ = PL³/3EI, θ = PL²/2EI
  local m = modelo({ { 0, 0, EMP }, { 4, 0, nil, { fy = -10 } } }, { { 1, 2 } })
  local v = completo("voladizo P", m)
  cerca("δ = PL³/3EI", v["v de nodo 2"], -10 * 4 ^ 3 / (3 * EI) * 1000, 1e-4)
  cerca("θ = PL²/2EI", v["θ de nodo 2"], -10 * 4 ^ 2 / (2 * EI), 1e-4)
  local res = S.resolver(m)
  local c = capitulos("voladizo auto", m, res, U1)
  cierto("automatico: la flecha", tiene(c[2], "desplazamiento v del nodo 2"))
  cierto("isostatica sin primaria", tiene(c[2], "es isostática"))
  cierto("integral de libro", tiene(c[5], "δM = -10.667 mm"), texto(c[5]))
  cierto("Q sobre la carga", tiene(c[2], "Fy = -10 kN") and tiene(c[2], "Q se suma a ella"))
  cierto("expresion con Q", tiene(c[3], "M(x) = 10*x - 40 + (-x + 4)·Q"), texto(c[3]))
  cierto("sentido", tiene(c[6], "hacia abajo"))
end

do -- libro: voladizo con carga uniforme: δ = wL⁴/8EI, θ = wL³/6EI
  local m = modelo({ { 0, 0, EMP }, { 4, 0 } }, { { 1, 2, { cargas = { w(-6, 0, 4) } } } })
  local v = completo("voladizo w", m)
  cerca("wL⁴/8EI", v["v de nodo 2"], -6 * 4 ^ 4 / (8 * EI) * 1000, 1e-4)
  cerca("wL³/6EI", v["θ de nodo 2"], -6 * 4 ^ 3 / (6 * EI), 1e-4)
  local res = S.resolver(m)
  local c = capitulos("voladizo w auto", m, res, U1)
  cierto("sin carga en el punto", not tiene(c[2], "Q se suma"))
  cierto("integral wL⁴/8EI", tiene(c[5], "δM = -9.6 mm"), texto(c[5]))
end

do -- libro: viga simple con carga uniforme: 5wL⁴/384EI
  local m = modelo({ { 0, 0, PIN }, { 3, 0 }, { 6, 0, ROD } },
    { { 1, 2, { cargas = { w(-8, 0, 3) } } }, { 2, 3, { cargas = { w(-8, 0, 3) } } } })
  local v = completo("viga simple w", m)
  cerca("5wL⁴/384EI", v["v de nodo 2"], -5 * 8 * 6 ^ 4 / (384 * EI) * 1000, 1e-4)
  cerca("wL³/24EI", v["θ de nodo 1"], -8 * 6 ^ 3 / (24 * EI), 1e-4)
  cerca("giro nulo al centro", v["θ de nodo 2"], 0, 1e-9, 1)
end

do -- libro: cercha de dos barras, δ = Σ N·n·L/EA
  local m = modelo({ { 0, 0, PIN }, { 8, 0, PIN }, { 4, 3, nil, { fy = -60 } } }, { { 1, 3, C }, { 2, 3, C } })
  local v, res = completo("cercha simple", m)
  cerca("δ de libro", v["v de nodo 3"], -2 * 50 * (5 / 6) * 5 / EA * 1000, 1e-4)
  cierto("cercha sin giros", #Pt.lista(m, res) == 2)
  local c = capitulos("cercha tabla", m, res, U1)
  cierto("tabla de cercha", tabla(c[5], "Barra") ~= nil and #tabla(c[5], "Barra").cab == 6)
  local n = capitulos("cercha N", m, res, UN)
  cierto("cercha en N", tiene(n[2], "en N. Las cargas") and tabla(n[5], "Barra").cab[2] == "N [N]")
end

do -- cercha hiperestatica con temperatura y carga axial repartida
  local nodos = { { 0, 0, PIN }, { 4, 0, PIN }, { 4, 3, nil, { fx = 25, fy = -10 } }, { 0, 3, nil, { fy = -15 } } }
  local m = modelo(nodos, { { 1, 2, C }, { 2, 3, { tipo = "cercha", cargas = { w(-2, 0, 3) } } }, { 3, 4, C },
    { 4, 1, C }, { 1, 3, { tipo = "cercha", cargas = { { t = "T", du = 30 } } } }, { 2, 4, C } })
  local v, res = completo("cercha hiperestatica", m)
  local i
  for k, p in ipairs(Pt.lista(m, res)) do if p.etq == "v de nodo 3" then i = k end end
  local c = capitulos("cercha temp", m, res, U1, { punto = { i } })
  local j
  for k, p in ipairs(Pt.lista(m, res)) do if p.etq == "u de nodo 3" then j = k end end
  local h = capitulos("cercha temp u", m, res, U1, { punto = { j } })
  cierto("termico mostrado", tiene(h[5], "Temperatura") and tiene(h[6], "B5 (Δu)"), texto(h[6]))
  cierto("N medio", tiene(c[5], "valor medio"))
  cierto("primaria y reduccion", tiene(c[2], "∂U*/∂X = 0") and tiene(c[2], "N de barra"))
end

do -- portico hiperestatico
  local m = modelo({ { 0, 0, EMP }, { 0, 4, nil, { fx = 15 } }, { 6, 4 }, { 6, 0, EMP } },
    { { 1, 2 }, { 2, 3, { cargas = { w(-12, 0, 6) } } }, { 3, 4 } })
  local _, res = completo("portico g3", m)
  local c = capitulos("portico auto", m, res, U1)
  cierto("automatico horizontal", tiene(c[2], "desplazamiento u del nodo"), texto(c[2]))
end

do -- resortes (traslacion y giro)
  local m = modelo({ { 0, 0, EMP }, { 4, 0, { ky = 3000 } }, { 8, 0, { uy = true, kr = 900 } } },
    { { 1, 2, { cargas = { w(-9, 0, 4) } } }, { 2, 3, { cargas = { { t = "P", a = 1, p = -12 } } } } })
  local v, res = completo("resortes", m)
  local i
  for k, p in ipairs(Pt.lista(m, res)) do if p.etq == "v de nodo 2" then i = k end end
  local c = capitulos("resortes v2", m, res, U1, { punto = { i } })
  -- el resorte de v2 es redundante: en la primaria r = 0 y no aporta
  cierto("resorte redundante", tiene(c[2], "Ry de nodo 2") and not tiene(c[6], "resorte v2"))
  local s = modelo({ { 0, 0, { ux = true, uy = true, kr = 500 } }, { 3, 0, nil, { fy = -4 } } }, { { 1, 2 } })
  local v2 = completo("resorte de giro isostatico", s)
  cerca("PL³/3EI + PL²/k", v2["v de nodo 2"], -(4 * 27 / (3 * EI) + 4 * 9 / 500) * 1000, 1e-4)
  local rs = S.resolver(s)
  local c2 = capitulos("resorte giro", s, rs, U1)
  cierto("termino de resorte", tiene(c2[5], "R·(∂R/∂Q)/k") and tiene(c2[6], "resorte θ1"), texto(c2[5]))
end

do -- asentamientos, isostatica e hiperestatica
  local m = modelo({ { 0, 0, { ux = true, uy = true, rz = true, dy = -0.004, drz = 0.001 } },
      { 4, 0, { uy = true, dy = -0.01 } }, { 9, 0, { uy = true, dy = -0.002 } } },
    { { 1, 2, { cargas = { w(-5, 0, 4) } } }, { 2, 3 } })
  completo("asentamientos", m)
  local iso = modelo({ { 0, 0, PIN }, { 4, 0 }, { 8, 0, { uy = true, dy = -0.02 } } }, { { 1, 2 }, { 2, 3 } })
  local v, res = completo("asentamiento isostatico", iso)
  cerca("mitad del asentamiento", v["v de nodo 2"], -10, 1e-6)
  local i
  for k, p in ipairs(Pt.lista(iso, res)) do if p.etq == "v de nodo 2" then i = k end end
  cierto("termino de asentamiento",
    tiene(capitulos("asent", iso, res, U1, { punto = { i } })[5], "−(∂R/∂Q)·Δapoyo"))
end

do -- temperatura du y dg
  local m = modelo({ { 0, 0, EMP }, { 0, 4 }, { 6, 4, PIN } },
    { { 1, 2, { cargas = { { t = "T", du = 20, dg = -10, h = 0.3 } } } }, { 2, 3, { cargas = { { t = "T", du = -25 } } } } })
  completo("termica portico", m)
  local vol = modelo({ { 0, 0, EMP }, { 5, 0 } }, { { 1, 2, { cargas = { { t = "T", du = 30, dg = 12, h = 0.4 } } } } })
  local v = completo("termica voladizo", vol)
  cerca("α·Δu·L", v["u de nodo 2"], 1.2e-5 * 30 * 5 * 1000, 1e-4)
  cerca("κL²/2", v["v de nodo 2"], -1.2e-5 * 12 / 0.4 * 25 / 2 * 1000, 1e-4)
end

do -- rotulas, inclinadas y cargas parciales
  local cargas = {
    { t = "P", a = 1, p = -10, dir = "GY" }, { t = "P", a = 2, p = 4, dir = "GX" },
    { t = "P", a = 3, p = -5, dir = "L" }, { t = "P", a = 4, p = 6, dir = "LX" },
    { t = "M", a = 2.5, m = 8 }, w(-4, 1, 4, -9), w(2, 0.5, 4.5, 0, "GX"), w(-3, 0, 5, 3, "L"),
    w(5, 1, 3, 2, "LX"),
  }
  local m = modelo({ { 0, 0, EMP }, { 3, 4, nil, { fx = 5, fy = -2, mz = 1 } }, { 8, 4, PIN } },
    { { 1, 2, { cargas = cargas } }, { 2, 3, { cargas = { w(-6, 1, 3, -2) } } } })
  completo("inclinada", m)
  m.barras[1].rot_j = true
  m.nodos[2].carga = { fx = 5, fy = -2 }
  m.nodos[3].apoyo = EMP
  completo("con rotula", m)
  completo("rotula central", modelo({ { 0, 0, EMP }, { 4, 0 }, { 8, 0, EMP } },
    { { 1, 2, { rot_j = true, cargas = { w(-8, 0, 4) } } }, { 2, 3, { cargas = { { t = "P", a = 1, p = -20 } } } } }))
  -- Gerber isostatica y barra de marco biarticulada con carga
  completo("gerber", modelo({ { 0, 0, EMP }, { 4, 0 }, { 8, 0, ROD } },
    { { 1, 2, { rot_j = true, cargas = { w(-8, 0, 4) } } }, { 2, 3, { cargas = { w(-8, 0, 4) } } } }))
  completo("biarticulada", modelo({ { 0, 0, EMP }, { 4, 0, nil, { fy = -10 } }, { 4, 3, PIN } },
    { { 1, 2 }, { 2, 3, { rot_i = true, rot_j = true, cargas = { w(-4, 0, 3), { t = "T", dg = 9, h = 0.3 } } } } }))
end

do -- mas de 8 barras: las que no aportan no se detallan
  local nodos, barras = { { 0, 0, EMP } }, {}
  for i = 1, 10 do
    nodos[i + 1] = { i, 0 }
    barras[i] = { i, i + 1 }
  end
  nodos[11][4] = { fy = -5 }
  local m = modelo(nodos, barras)
  local res = S.resolver(m)
  local c = capitulos("diez barras", m, res, U1, { punto = { 2 } }) -- v de nodo 2
  cierto("omitidas", tiene(c[3], "no se detallan las barras: 2, 3") and tiene(c[4], "no se detallan")
    and tiene(c[5], "sin aporte: 2, 3") and not tiene(c[3], "Barra 2 (2-3)"))
  cierto("la que aporta", tiene(c[3], "Barra 1 (1-2)") and tiene(c[5], "Barra 1 (1-2)"))
  revisar("diez barras todos", m)
end

---------------------------------------------------------------------- opciones, pereza, aplica
print("== opciones")
do
  local m = modelo({ { 0, 0, EMP }, { 4, 0, nil, { fy = -10 } } }, { { 1, 2 } })
  local res = S.resolver(m)
  for _, sel in ipairs({ { 99 }, { 0 }, { 1, 2 }, { 4 } }) do
    local ops = R.opciones(m, res, { punto = sel })
    cierto("punto invalido: automatico", ops[1].sel[1] == 2, ops[1].sel[1])
    local c = capitulos("invalido", m, res, U1, { punto = sel })
    cierto("punto invalido: aviso", c[2][1].t == "mal" and tiene(c[2], "nodo 2"))
    cerca("punto invalido: resultado", resultado(c[6], "δ"), res.d[2].uy * 1000, 1e-4)
  end
  local c = capitulos("terminos invalidos", m, res, U1, { terminos = { 3 } })
  cierto("terminos invalidos: aviso", c[2][1].t == "mal" and hay(c[7], "ok") ~= nil)
  cierto("terminos invalidos: sel", R.opciones(m, res, { terminos = { 3 } })[2].sel[1] == 1)
  local ops = R.opciones(m, res, { punto = { 3 }, terminos = { 2 } })
  cierto("sel elegida", ops[1].sel[1] == 3 and ops[2].sel[1] == 2)

  local v0, llamadas = Pt.virtual, 0
  Pt.virtual = function(...) llamadas = llamadas + 1; return v0(...) end
  local doc = R.generar(m, res, U1)
  R.opciones(m, res)
  cierto("perezoso", llamadas == 0)
  for _, cp in ipairs(doc.caps) do cp.bloques() end
  cierto("una vez", llamadas == 1, llamadas)
  Pt.virtual = v0

  -- sin tramos en res: se construyen
  local r2 = S.resolver(m)
  r2.barras[1].tramos = nil
  local c2 = capitulos("sin tramos", m, r2, U1)
  cierto("sin tramos: ok", c2 ~= nil and hay(c2[7], "ok") ~= nil)

  local ok, msg = R.aplica(m, nil)
  cierto("aplica sin res", ok == false and type(msg) == "string")
  local fijo = modelo({ { 0, 0, EMP }, { 4, 0, EMP } }, { { 1, 2, { cargas = { w(-5, 0, 4) } } } })
  local rf = S.resolver(fijo)
  ok, msg = R.aplica(fijo, rf)
  cierto("sin GDL libres", ok == false and msg:find("libre") ~= nil)
  cierto("sin GDL: opciones vacias", #R.opciones(fijo, rf) == 0)
end

cierto("muchos puntos", puntos_revisados > 1000, puntos_revisados)
print("puntos revisados: " .. puntos_revisados .. ", de valor nulo: " .. ceros)
print(string.format("== test_castdef: %d comprobaciones, %d fallos", total, fallos))
if fallos > 0 then os.exit(1) end
