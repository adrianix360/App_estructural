-- tests/test_fuerzas.lua: memoria del metodo de las fuerzas (src/metodos/fuerzas.lua).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_fuerzas.lua
local json = require("json")
local S = require("core.solver")
local R = require("metodos.fuerzas")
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

local function mat(B, s) for _, b in ipairs(B) do if b.t == "mat" and b.s == s then return b end end end
local function tablas(B, cab1)
  local t = {}
  for _, b in ipairs(B) do if b.t == "tab" and b.cab[1] == cab1 then t[#t + 1] = b end end
  return t
end
local function texto(B)
  local t = {}
  for _, b in ipairs(B) do
    if b.s then t[#t + 1] = b.s end
    if b.t == "tab" then for _, f in ipairs(b.filas) do t[#t + 1] = table.concat(f, " | ") end end
  end
  return table.concat(t, "\n")
end
local function hay(B, tipo) for _, b in ipairs(B) do if b.t == tipo then return b.s end end end

-- Cholesky: definida positiva
local function defpos(A)
  local n, L = #A, {}
  for i = 1, n do
    L[i] = {}
    for j = 1, i do
      local s = A[i][j]
      for k = 1, j - 1 do s = s - L[i][k] * L[j][k] end
      if i == j then
        if s <= 1e-12 * A[i][i] then return false end
        L[i][i] = sqrt(s)
      else
        L[i][j] = s / L[j][j]
      end
    end
  end
  return true
end

---------------------------------------------------------------------- revision completa
local function revisar(nombre, m, u, op, solo_m)
  u = u or U1
  local res, err = S.resolver(m)
  if not res then return cierto(nombre .. ": resolver", false, err and err.msg) end
  local g = res.clasif.grado
  cierto(nombre .. ": aplica", R.aplica(m, res) == true)
  local ok, doc = pcall(R.generar, m, res, u, op)
  if not ok then return cierto(nombre .. ": generar", false, doc) end
  cierto(nombre .. ": capitulos", doc.metodo == "Método de las fuerzas" and #doc.caps == g + 7, #doc.caps)
  local caps = {}
  for i, c in ipairs(doc.caps) do
    cierto(nombre .. ": titulo perezoso", type(c.titulo) == "string" and type(c.bloques) == "function")
    local okc, B = pcall(c.bloques)
    if not okc then return cierto(nombre .. ": " .. c.titulo, false, B) end
    esquema(nombre .. "/" .. c.titulo, B)
    caps[i] = B
  end
  local ops = R.opciones(m, res, op)
  cierto(nombre .. ": opciones", #ops == 2 and ops[1].id == "red" and ops[1].n == g and #ops[1].sel == g
    and ops[2].id == "terminos" and ops[2].n == 1 and #ops[2].sel == 1)

  local sis = doc.sistema()
  cierto(nombre .. ": sistema", #sis.A == g and #sis.b == g and #sis.x == g and #sis.etq == g and #sis.clase == g)
  for k = 1, g do
    local r, mag = -sis.b[k], abs(sis.b[k])
    for j = 1, g do
      cierto(nombre .. ": δ simetrica", sis.A[k][j] == sis.A[j][k])
      r = r + sis.A[k][j] * sis.x[j]
      mag = mag + abs(sis.A[k][j] * sis.x[j])
    end
    cerca(nombre .. ": δX = -δ0 " .. k, r, 0, 1e-7, mag)
  end
  cierto(nombre .. ": δ definida positiva", defpos(sis.A))

  local e0, flex, comp, sup, chk = caps[3], caps[g + 4], caps[g + 5], caps[g + 6], caps[g + 7]
  local F = u.F
  local nb = #m.barras
  local escF = 1e-6
  for e = 1, nb do for a = 1, 6 do escF = max(escF, abs(res.barras[e].fl[a]) * F) end end
  for _, f in ipairs(tablas(e0, "Barra")[1].filas) do
    for c = 2, #f do escF = max(escF, abs(tonumber(f[c]))) end
  end

  -- matrices mostradas = sistema
  local D, d0 = mat(flex, "δ"), mat(flex, "δ0")
  for k = 1, g do
    for j = 1, g do
      cerca(nombre .. ": δ mostrada", D.m[k][j], sis.A[k][j] / F, 1e-12, sqrt(sis.A[k][k] * sis.A[j][j]) / F * 1e-6)
    end
    cerca(nombre .. ": δ0 mostrada", d0.m[k][1], -sis.b[k], 1e-12)
  end
  -- aportes listados suman el total mostrado
  if g <= 4 then
    local actual, acum, mag
    for _, b in ipairs(flex) do
      if b.t == "h" then
        actual, acum, mag = b.s:match("^δ(%d%d)$"), 0, 0
      elseif actual and b.t == "ec" then
        local v = b.s:match("^.-: ([%-%d%.e]+)$")
        if v then
          acum, mag = acum + tonumber(v), mag + abs(tonumber(v))
        else
          local k, j = tonumber(actual:sub(1, 1)), tonumber(actual:sub(2))
          local ultimo
          for s in b.s:gmatch("= ([%-%d%.e]+)") do ultimo = tonumber(s) end
          local ref = j == 0 and d0.m[k][1] or D.m[k][j]
          cerca(nombre .. ": total δ" .. actual, ultimo, ref, 1e-4, mag * 1e-3)
          cerca(nombre .. ": suma de aportes δ" .. actual, acum, ref, 1e-4, mag)
          actual = nil
        end
      end
    end
  end
  -- X mostrada
  local tx = tablas(comp, "X")[1]
  local X = {}
  for k = 1, g do
    X[k] = tonumber(tx.filas[k][3])
    cerca(nombre .. ": X" .. k .. " mostrada", X[k], sis.x[k] * F, 1e-4, escF * 1e-3)
  end

  -- superposicion mostrada: estado 0 + X·estado k = tabla final (= res si no es Solo M)
  local t0 = tablas(e0, "Barra")[1]
  local tk = {}
  for k = 1, g do tk[k] = tablas(caps[3 + k], "Barra")[1] end
  local fin = tablas(sup, "Barra")[1]
  cierto(nombre .. ": filas finales", #fin.filas == 2 * nb)
  for e = 1, nb do
    local fi, fj = fin.filas[2 * e - 1], fin.filas[2 * e]
    local finales = { tonumber(fi[3]), tonumber(fj[3]), tonumber(fi[5]), tonumber(fj[5]) }
    local cols = { { 2, 2 }, { 3, 2 }, { 4, 3 }, { 5, 4 } } -- columna en estado 0 y en estado k
    for c = 1, 4 do
      local v, mag = tonumber(t0.filas[e][cols[c][1]]), 0
      for k = 1, g do
        local t = X[k] * tonumber(tk[k].filas[e][cols[c][2]])
        v, mag = v + t, max(mag, abs(t))
      end
      cerca(nombre .. ": superposicion B" .. e .. " col " .. c, v, finales[c], 3e-4, max(escF, mag))
    end
    if not solo_m then
      local fl = res.barras[e].fl
      local esp = { -fl[1], fl[2], -fl[3], fl[4], -fl[5], fl[6] }
      local got = { fi[3], fi[4], fi[5], fj[3], fj[4], fj[5] }
      for a = 1, 6 do cerca(nombre .. ": fl barra " .. e, tonumber(got[a]), esp[a] * F, 1e-4, escF * 1e-2) end
    end
  end
  if not solo_m then
    for _, f in ipairs(tablas(sup, "Nodo")[1].filas) do
      local r = res.reac[tonumber(f[1])]
      for d, c in ipairs({ "rx", "ry", "mz" }) do
        if f[d + 1] ~= "-" then cerca(nombre .. ": reaccion " .. c .. f[1], tonumber(f[d + 1]), r[c] * F, 1e-4, escF * 1e-2) end
      end
    end
    local nok = 0
    for _, b in ipairs(chk) do
      cierto(nombre .. ": comprobacion", b.t ~= "mal", b.s)
      if b.t == "ok" then nok = nok + 1 end
    end
    cierto(nombre .. ": numero de ok", nok == nb + 1, nok)
  else
    cierto(nombre .. ": Solo M informativo", not hay(chk, "mal") and texto(chk):find("Diferencia máxima", 1, true))
  end
  return caps, res, ops, sis
end

---------------------------------------------------------------------- casos de archivo
print("== casos de tests/casos")
local n_hip = 0
for _, nombre in ipairs(json.decode_file("tests/ref/indice.json")) do
  local m = json.decode_file("tests/casos/" .. nombre .. ".json")
  local res = S.resolver(m)
  if res.clasif.grado >= 1 then
    n_hip = n_hip + 1
    revisar(nombre, m, U1)
    revisar(nombre .. " (N)", m, UN)
    local ops = R.opciones(m, res, { terminos = { 2 } })
    revisar(nombre .. " (Solo M)", m, U1, { terminos = { 2 } }, ops[2].sel[1] == 2)
  else
    local ok, msg = R.aplica(m, res)
    cierto(nombre .. ": isostatica no aplica", ok == false and msg:find("equilibrio") ~= nil)
  end
end
cierto("hay casos hiperestaticos", n_hip >= 8, n_hip)

---------------------------------------------------------------------- casos a mano
print("== casos a mano")
local EMP = { ux = true, uy = true, rz = true }
local PIN = { ux = true, uy = true }
local ROD = { uy = true }
local function modelo(nodos, barras)
  local m = { ver = 1, nodos = {}, barras = {} }
  for i, n in ipairs(nodos) do m.nodos[i] = { x = n[1], y = n[2], apoyo = n[3], carga = n[4] } end
  for i, b in ipairs(barras) do
    local t = { ni = b[1], nj = b[2], tipo = "portico", E = 2e8, A = 0.01, I = 1e-4, cargas = {} }
    for k, v in pairs(b[3] or {}) do t[k] = v end
    if t.sinI then t.I, t.sinI = nil, nil end
    m.barras[i] = t
  end
  return m
end
local function w(v, a, b, v2, dir) return { t = "w", a = a or 0, b = b, w1 = v, w2 = v2 or v, dir = dir or "GY" } end

local function indice(ops, etq)
  for i, s in ipairs(ops[1].items) do if s == etq then return i end end
  cierto("item " .. etq, false)
end
-- Varias elecciones manuales dan las mismas fuerzas finales
local function manuales(nombre, m, sets)
  local res = S.resolver(m)
  local ops = R.opciones(m, res)
  for _, set in ipairs(sets) do
    local sel = {}
    for k, s in ipairs(set) do sel[k] = indice(ops, s) end
    local n = nombre .. " {" .. table.concat(set, "; ") .. "}"
    local caps, _, o = revisar(n, m, U1, { red = sel })
    cierto(n .. ": se respeta", not hay(caps[2], "mal"), hay(caps[2], "mal"))
    table.sort(sel)
    cierto(n .. ": sel vigente", table.concat(o[1].sel, ",") == table.concat(sel, ","))
    for _, s in ipairs(set) do cierto(n .. ": etiqueta", texto(caps[2]):find(s, 1, true) ~= nil) end
  end
end
local function invalida(nombre, m, set)
  local res = S.resolver(m)
  local ops = R.opciones(m, res)
  local sel = {}
  for k, s in ipairs(set) do sel[k] = indice(ops, s) end
  local caps, _, o = revisar(nombre, m, U1, { red = sel })
  cierto(nombre .. ": mal", hay(caps[2], "mal") ~= nil)
  cierto(nombre .. ": vuelve a la automatica", table.concat(o[1].sel, ",") == table.concat(ops[1].sel, ","))
end
local function reaccion_final(caps, nodo, col)
  for _, f in ipairs(tablas(caps[#caps - 1], "Nodo")[1].filas) do
    if tonumber(f[1]) == nodo then return tonumber(f[col + 1]) end
  end
end

do -- empotrada-apoyada: R = 3wL/8
  local m = modelo({ { 0, 0, EMP }, { 6, 0, ROD } }, { { 1, 2, { cargas = { w(-10, 0, 6) } } } })
  local caps = revisar("apoyada-empotrada", m)
  cerca("R = 3wL/8", reaccion_final(caps, 2, 2), 22.5, 1e-4)
  cierto("redundante Ry2", texto(caps[2]):find("se quita el apoyo vertical del nodo 2", 1, true) ~= nil)
  revisar("apoyada-empotrada (N)", m, UN)
  local c2, _, o, sis = revisar("apoyada-empotrada Solo M", m, U1, { terminos = { 2 } }, true)
  cierto("Solo M vigente", o[2].sel[1] == 2)
  cerca("Solo M: X = 3wL/8", sis.x[1], 22.5, 1e-12)
  cerca("δ11 = L³/3EI", sis.A[1][1], 216 / (3 * 2e4), 1e-12)
  cerca("δ10 = -wL⁴/8EI", -sis.b[1], -10 * 1296 / (8 * 2e4), 1e-12)
  manuales("apoyada-empotrada", m, { { "M de nodo 1" }, { "M en i de barra 1" }, { "Ry de nodo 1" },
    { "Ry de nodo 2" } })
  invalida("apoyada-empotrada Rx", m, { "Rx de nodo 1" })
  invalida("apoyada-empotrada N", m, { "N de barra 1" })
  invalida("apoyada-empotrada de mas", m, { "Ry de nodo 2", "Ry de nodo 1" })
  -- escalado: δ interna no depende de las unidades
  local res = S.resolver(m)
  local a, b = R.generar(m, res, U1), R.generar(m, res, UN)
  local x, y = mat(a.caps[5].bloques(), "δ"), mat(b.caps[5].bloques(), "δ")
  cerca("escala δ", y.m[1][1], x.m[1][1] / 1000, 1e-12)
  cerca("escala sistema", b.sistema().x[1], a.sistema().x[1], 1e-12)
end

do -- dos tramos: R central = 5wL/4
  local m = modelo({ { 0, 0, PIN }, { 5, 0, ROD }, { 10, 0, ROD } },
    { { 1, 2, { cargas = { w(-8, 0, 5) } } }, { 2, 3, { cargas = { w(-8, 0, 5) } } } })
  local caps = revisar("continua", m)
  cerca("R = 5wL/4", reaccion_final(caps, 2, 2), 50, 1e-4)
  cierto("continua: apoyo intermedio", texto(caps[2]):find("apoyo vertical del nodo 2", 1, true) ~= nil)
  manuales("continua", m, { { "Ry de nodo 1" }, { "Ry de nodo 3" }, { "M en j de barra 1" }, { "M en i de barra 2" } })
end

local bif = modelo({ { 0, 0, EMP }, { 8, 0, EMP } }, { { 1, 2, { cargas = { { t = "P", a = 3, p = -20 } } } } })
do
  local caps = revisar("biempotrada P", bif)
  cerca("M_i = Pab²/L²", reaccion_final(caps, 1, 3), 20 * 3 * 25 / 64, 1e-4)
  manuales("biempotrada", bif, { { "Rx de nodo 1", "Ry de nodo 1", "M de nodo 1" },
    { "N de barra 1", "M en i de barra 1", "M en j de barra 1" },
    { "Rx de nodo 2", "M de nodo 1", "M de nodo 2" } })
  invalida("biempotrada: dos axiales", bif, { "Rx de nodo 1", "Rx de nodo 2", "M de nodo 1" })
  -- Solo M singular: se avisa y usa M y N
  local c2, _, o = revisar("biempotrada Solo M", bif, U1, { terminos = { 2 } })
  cierto("Solo M singular: aviso", hay(c2[#c2 - 3], "mal") ~= nil)
  cierto("Solo M singular: sel", o[2].sel[1] == 1)
end

local portal = modelo({ { 0, 0, EMP }, { 0, 4, nil, { fx = 15 } }, { 6, 4 }, { 6, 0, EMP } },
  { { 1, 2 }, { 2, 3, { cargas = { w(-12, 0, 6) } } }, { 3, 4 } })
revisar("portico g=3", portal)
revisar("portico (N)", portal, UN)
revisar("portico Solo M", portal, U1, { terminos = { 2 } }, true)
manuales("portico", portal, {
  { "M de nodo 1", "M de nodo 4", "M en i de barra 2" },
  { "Rx de nodo 4", "Ry de nodo 4", "M de nodo 4" },
  { "M en i de barra 2", "M en j de barra 2", "N de barra 2" },
})

do -- dos pisos g=6
  local m = modelo({ { 0, 0, EMP }, { 5, 0, EMP }, { 0, 3, nil, { fx = 10 } }, { 5, 3 }, { 0, 6, nil, { fx = 20 } }, { 5, 6 } },
    { { 1, 3 }, { 2, 4 }, { 3, 4, { cargas = { w(-15, 0, 5) } } }, { 3, 5 }, { 4, 6 },
      { 5, 6, { cargas = { w(-10, 0, 5) } } } })
  local caps = revisar("dos pisos", m)
  cierto("g=6: un ejemplo", texto(caps[10]):find("se muestra un ejemplo", 1, true) ~= nil)
  revisar("dos pisos (N)", m, UN)
end

do -- cercha con redundancia interna y externa
  local C = { tipo = "cercha", sinI = true }
  local nodos = { { 0, 0, PIN }, { 4, 0, ROD }, { 4, 3, nil, { fx = 25, fy = -10 } }, { 0, 3, nil, { fy = -15 } } }
  local barras = { { 1, 2, C }, { 2, 3, C }, { 3, 4, C }, { 4, 1, C }, { 1, 3, C }, { 2, 4, C } }
  local m = modelo(nodos, barras)
  local caps = revisar("cercha interna", m)
  cierto("se corta", texto(caps[2]):find("se corta la barra 6", 1, true) ~= nil)
  revisar("cercha interna Solo M", m, U1, { terminos = { 2 } }, true)
  manuales("cercha interna", m, { { "N de barra 1" }, { "N de barra 5" } })
  nodos[2][3] = PIN
  m = modelo(nodos, barras)
  revisar("cercha externa e interna", m)
  manuales("cercha ext", m, { { "Rx de nodo 2", "N de barra 5" }, { "N de barra 1", "N de barra 6" } })
end

do -- asentamientos en redundante y no redundante
  local m = modelo({ { 0, 0, { ux = true, uy = true, rz = true, dy = -0.004, drz = 0.001 } },
      { 4, 0, { uy = true, dy = -0.01 } }, { 9, 0, { uy = true, dy = -0.002 } } },
    { { 1, 2, { cargas = { w(-5, 0, 4) } } }, { 2, 3 } })
  revisar("asentamientos", m)
  revisar("asentamientos (N)", m, UN)
  manuales("asentamientos", m, { { "Ry de nodo 2", "Ry de nodo 3" }, { "Ry de nodo 1", "M de nodo 1" },
    { "M en j de barra 1", "M de nodo 1" } })
end

do -- resorte redundante y no redundante
  local m = modelo({ { 0, 0, EMP }, { 4, 0, { ky = 3000 } }, { 8, 0, { uy = true, kr = 900 } } },
    { { 1, 2, { cargas = { w(-9, 0, 4) } } }, { 2, 3, { cargas = { { t = "P", a = 1, p = -12 } } } } })
  local caps = revisar("resortes", m)
  revisar("resortes (N)", m, UN)
  manuales("resortes", m, {
    { "Ry de nodo 2", "Ry de nodo 3", "M de nodo 3" }, -- resorte redundante
    { "M de nodo 1", "M en i de barra 2", "M de nodo 3" }, -- resortes en la primaria
  })
  local ops = R.opciones(m, S.resolver(m))
  local c = revisar("resorte redundante", m, U1, { red = { indice(ops, "Ry de nodo 2"),
    indice(ops, "M de nodo 3"), indice(ops, "Ry de nodo 3") } })
  cierto("se quita el resorte", texto(c[2]):find("se quita el resorte vertical del nodo 2", 1, true) ~= nil)
end

do -- termica du y dg
  local m = modelo({ { 0, 0, EMP }, { 6, 0, EMP } },
    { { 1, 2, { cargas = { { t = "T", du = 30, dg = 12, h = 0.4 } } } } })
  local caps = revisar("termica biempotrada", m)
  cerca("N = -EA α Δu", tonumber(tablas(caps[#caps - 1], "Barra")[1].filas[1][3]), -2e6 * 1.2e-5 * 30, 1e-4)
  revisar("termica (N)", m, UN)
  local p = modelo({ { 0, 0, EMP }, { 0, 4 }, { 6, 4, PIN } },
    { { 1, 2, { cargas = { { t = "T", du = 20, dg = -10, h = 0.3 } } } }, { 2, 3, { cargas = { { t = "T", du = -25 } } } } })
  revisar("termica en portico", p)
  revisar("termica en portico Solo M", p, U1, { terminos = { 2 } }, true)
end

do -- rotulas, inclinadas y cargas trapezoidales parciales
  local cargas = {
    { t = "P", a = 1, p = -10, dir = "GY" }, { t = "P", a = 2, p = 4, dir = "GX" },
    { t = "P", a = 3, p = -5, dir = "L" }, { t = "P", a = 4, p = 6, dir = "LX" },
    { t = "M", a = 2.5, m = 8 }, w(-4, 1, 4, -9), w(2, 0.5, 4.5, 0, "GX"), w(-3, 0, 5, 3, "L"),
    w(5, 1, 3, 2, "LX"),
  }
  local m = modelo({ { 0, 0, EMP }, { 3, 4, nil, { fx = 5, fy = -2, mz = 1 } }, { 8, 4, PIN } },
    { { 1, 2, { cargas = cargas } }, { 2, 3, { cargas = { w(-6, 1, 3, -2) } } } })
  revisar("inclinada", m)
  revisar("inclinada (N)", m, UN)
  manuales("inclinada", m, { { "N de barra 1", "M en i de barra 2" }, { "Rx de nodo 3", "M de nodo 1" } })
  local c = revisar("inclinada N redundante", m, U1, { red = { indice(R.opciones(m, S.resolver(m)), "N de barra 1"),
    indice(R.opciones(m, S.resolver(m)), "M de nodo 1") } })
  cierto("aviso de carga axial", texto(c[2]):find("carga axial", 1, true) ~= nil)
  m.barras[1].rot_j = true
  m.nodos[2].carga = { fx = 5, fy = -2 }
  m.nodos[3].apoyo = EMP
  revisar("con rotula", m)
  m = modelo({ { 0, 0, EMP }, { 4, 0 }, { 8, 0, EMP } },
    { { 1, 2, { rot_j = true, cargas = { w(-8, 0, 4) } } }, { 2, 3, { cargas = { { t = "P", a = 1, p = -20 } } } } })
  revisar("rotula central", m)
end

do
  local ok, msg = R.aplica({}, nil)
  cierto("aplica sin res", ok == false and type(msg) == "string")
  cierto("grado excesivo", R.aplica({}, { clasif = { grado = 13 } }) == false)
  cierto("opciones de isostatica", #R.opciones({}, { clasif = { grado = 0 } }) == 0)
end

print(string.format("== test_fuerzas: %d comprobaciones, %d fallos", total, fallos))
if fallos > 0 then os.exit(1) end
