-- tests/test_castigliano.lua: memoria de Castigliano (src/metodos/castigliano.lua).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_castigliano.lua
local json = require("json")
local S = require("core.solver")
local R = require("metodos.castigliano")
local FZ = require("metodos.fuerzas")
local Elem = require("core.elemento")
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

---------------------------------------------------------------------- energia independiente
-- U* por cuadratura de Gauss de 4 puntos sobre los diagramas de rigidez (res).
local GX = { -0.8611363115940526, -0.3399810435848563, 0.3399810435848563, 0.8611363115940526 }
local GW = { 0.3478548451374538, 0.6521451548625461, 0.6521451548625461, 0.3478548451374538 }
local function ev(p, x)
  local v = 0
  for i = #p, 1, -1 do v = v * x + p[i] end
  return v
end
local function energia_num(m, res)
  local U = 0
  for e, b in ipairs(m.barras) do
    local L = res.barras[e].L
    local Em, Am, Im = Elem.props(b, L)
    local eps, kap = 0, 0
    for _, q in ipairs(b.cargas or {}) do
      if q.t == "T" then local a, c = Elem.termica(q); eps, kap = eps + a, kap + c end
    end
    for _, tr in ipairs(res.barras[e].tramos) do
      local h = (tr.x1 - tr.x0) / 2
      for i = 1, 4 do
        local x = tr.x0 + h * (1 + GX[i])
        local M, N = ev(tr.M, x), ev(tr.N, x)
        local f = N * N / (2 * Em * Am) + N * eps
        if b.tipo ~= "cercha" then f = f + M * M / (2 * Em * Im) + M * kap end
        U = U + GW[i] * h * f
      end
    end
  end
  for i, n in ipairs(m.nodos) do
    local ap, r = n.apoyo or {}, res.reac[i]
    if r then
      for d, c in ipairs({ "rx", "ry", "mz" }) do
        local v = r[c] or 0
        if ap[({ "ux", "uy", "rz" })[d]] then
          U = U - v * (ap[({ "dx", "dy", "drz" })[d]] or 0)
        else
          local k = ap[({ "kx", "ky", "kr" })[d]]
          if k and k > 0 then U = U + v * v / (2 * k) end
        end
      end
    end
  end
  return U
end
-- ½ΣP·d si solo hay cargas nodales (sin cargas de barra ni asentamientos); si no, nil.
local function trabajo_externo(m, res)
  for _, b in ipairs(m.barras) do
    if b.cargas and #b.cargas > 0 then return nil end
  end
  local W = 0
  for i, n in ipairs(m.nodos) do
    for _, c in ipairs({ "dx", "dy", "drz" }) do
      if n.apoyo and (n.apoyo[c] or 0) ~= 0 then return nil end
    end
    local q = n.carga
    if q then
      local d = res.d[i]
      W = W + ((q.fx or 0) * d.ux + (q.fy or 0) * d.uy + (q.mz or 0) * (d.rz or 0)) / 2
    end
  end
  return W
end

-- "a·X1 + (-b)·X2 + c" -> coeficientes y constante
local function lineal(s, g)
  local c, k0 = {}, 0
  for j = 1, g do c[j] = 0 end
  if s ~= "0" then
    for t in (s .. " + "):gmatch("(.-) %+ ") do
      local v, j = t:match("^(.-)·X(%d+)$")
      local txt = (v or t):gsub("[%(%)]", "")
      local x = tonumber(txt)
      if not x then cierto("termino lineal", false, s) x = 0 end
      if j then c[tonumber(j)] = c[tonumber(j)] + x else k0 = k0 + x end
    end
  end
  return c, k0
end

---------------------------------------------------------------------- revision completa
local nodales, numericos = 0, 0
local function revisar(nombre, m, u, op, solo_m)
  u = u or U1
  local res, err = S.resolver(m)
  if not res then return cierto(nombre .. ": resolver", false, err and err.msg) end
  local g, nb, F = res.clasif.grado, #m.barras, u.F
  cierto(nombre .. ": aplica", R.aplica(m, res) == true)
  local ok, doc = pcall(R.generar, m, res, u, op)
  if not ok then return cierto(nombre .. ": generar", false, doc) end
  cierto(nombre .. ": capitulos", doc.metodo == "Castigliano (trabajo mínimo)" and #doc.caps == nb + 8, #doc.caps)
  local caps = {}
  for i, c in ipairs(doc.caps) do
    cierto(nombre .. ": titulo perezoso", type(c.titulo) == "string" and type(c.bloques) == "function")
    local okc, B = pcall(c.bloques)
    if not okc then return cierto(nombre .. ": " .. c.titulo, false, B) end
    esquema(nombre .. "/" .. c.titulo, B)
    for _, b in ipairs(B) do
      for _, s in ipairs({ b.s }) do
        cierto(nombre .. ": sin combinados", not s:find("\204[\128-\191]") and not s:find("\205[\128-\175]"), s)
      end
    end
    caps[i] = B
  end
  local der, sisB, sup, tot, chk = caps[nb + 4], caps[nb + 5], caps[nb + 6], caps[nb + 7], caps[nb + 8]
  local ops = R.opciones(m, res, op)
  cierto(nombre .. ": opciones", #ops == 2 and ops[1].n == g and ops[2].n == 1)

  -- sistema igual al de fuerzas
  local sis = doc.sistema()
  local ref = FZ.generar(m, res, u, op).sistema()
  cierto(nombre .. ": tamaño", #sis.A == g and #sis.x == g)
  for k = 1, g do
    cierto(nombre .. ": sistema b/x", sis.b[k] == ref.b[k] and sis.x[k] == ref.x[k] and sis.clase[k] == ref.clase[k])
    for j = 1, g do cierto(nombre .. ": sistema A", sis.A[k][j] == ref.A[k][j]) end
  end

  -- derivadas mostradas: cada ecuacion y la suma de sus aportes
  local k, c, k0, mag, D, eqs, detallados = nil, nil, 0, nil, 0, 0, 0
  for _, b in ipairs(der) do
    if b.t == "h" then
      k = tonumber(b.s:match("^∂U/∂X(%d+)"))
      c, k0, mag, D = {}, 0, {}, 0
      for j = 1, g do c[j], mag[j] = 0, 0 end
      mag[0] = 0
    elseif k and b.t == "ec" then
      local final = b.s:match("^Ec%. %d+: (.*) = 0$")
      local total_k = b.s:match("^Σ: ∂U/∂X%d+ = (.*)$")
      local delta = b.s:match("^Δ%d+ = (%S+)")
      if final then
        eqs = eqs + 1
        local ce, ke = lineal(final, g)
        for j = 1, g do
          cerca(nombre .. ": coef " .. k .. j, ce[j], sis.A[k][j] / F, 1e-4,
            sqrt(sis.A[k][k] * sis.A[j][j]) / F * 1e-5)
        end
        cerca(nombre .. ": const " .. k, ke, -sis.b[k], 1e-4, mag[0] * 1e-4 + 1e-12)
        if next(c) and mag.hay then
          detallados = detallados + 1
          for j = 1, g do
            cerca(nombre .. ": suma coef " .. k .. j, c[j], ce[j], 3e-4,
              max(mag[j], sqrt(sis.A[k][k] * sis.A[j][j]) / F * 1e-5))
          end
          cerca(nombre .. ": suma const " .. k, k0 - D, ke, 3e-4, mag[0] + abs(D) + 1e-12)
        end
      elseif total_k then
        local ct, kt = lineal(total_k, g)
        for j = 1, g do
          cerca(nombre .. ": Σ coef " .. k .. j, c[j], ct[j], 3e-4, max(mag[j], 1e-12))
        end
        cerca(nombre .. ": Σ const " .. k, k0, kt, 3e-4, mag[0] + 1e-12)
      elseif delta then
        D = tonumber(delta)
      else
        local s = b.s:match("^.-: (.*)$")
        if s then
          mag.hay = true
          local ci, ki = lineal(s, g)
          for j = 1, g do c[j], mag[j] = c[j] + ci[j], mag[j] + abs(ci[j]) end
          k0, mag[0] = k0 + ki, mag[0] + abs(ki)
        end
      end
    end
  end
  cierto(nombre .. ": g ecuaciones", eqs == g, eqs)
  cierto(nombre .. ": detalle", detallados == (g <= 4 and g or 1), detallados)

  -- X y fuerzas finales contra S.resolver
  local escF = 1e-6
  for e = 1, nb do for a = 1, 6 do escF = max(escF, abs(res.barras[e].fl[a]) * F) end end
  local tx = tablas(sisB, "X")[1]
  for i = 1, g do cerca(nombre .. ": X" .. i, tonumber(tx.filas[i][3]), sis.x[i] * F, 1e-4, escF * 1e-3) end
  local fin = tablas(sup, "Barra")[1]
  if not solo_m then
    for e = 1, nb do
      local fi, fj, fl = fin.filas[2 * e - 1], fin.filas[2 * e], res.barras[e].fl
      local esp = { -fl[1], fl[2], -fl[3], fl[4], -fl[5], fl[6] }
      local got = { fi[3], fi[4], fi[5], fj[3], fj[4], fj[5] }
      for a = 1, 6 do cerca(nombre .. ": fl barra " .. e, tonumber(got[a]), esp[a] * F, 1e-4, escF * 1e-2) end
    end
  end

  -- energia total mostrada
  local final, U
  for _, b in ipairs(tot) do
    if b.t == "ec" then
      local v = b.s:match("^U = (%S+)") or b.s:match("^U%* = (%S+)")
      if v then final = tonumber(v); if not U then U = final end end
    end
  end
  cierto(nombre .. ": hay energia", final ~= nil)
  local suma = 0
  for _, f in ipairs(tablas(tot, "Barra")[1].filas) do
    cerca(nombre .. ": U barra", tonumber(f[4]), tonumber(f[2]) + tonumber(f[3]), 3e-4, 1e-12)
    suma = suma + tonumber(f[4])
  end
  for _, b in ipairs(tot) do
    local v = b.t == "ec" and b.s:match("^U resortes = (%S+)")
    if v then suma = suma + tonumber(v) end
  end
  cerca(nombre .. ": suma de U", suma, U, 3e-4, 1e-12)
  if not solo_m and final then
    local W = trabajo_externo(m, res)
    if W and W ~= 0 then
      nodales = nodales + 1
      cerca(nombre .. ": U = ½ΣP·d", final, W * F, 1e-4)
    end
    numericos = numericos + 1
    local Un = energia_num(m, res) * F
    cerca(nombre .. ": energia numerica", final, Un, 1e-4, abs(U) * 1e-3 + 1e-12)
  end

  -- comprobacion
  local nok, nder = 0, 0
  for _, b in ipairs(chk) do
    cierto(nombre .. ": comprobacion", b.t ~= "mal", b.s)
    if b.t == "ok" then
      nok = nok + 1
      if b.s:find("∂U", 1, true) then nder = nder + 1 end
    end
  end
  cierto(nombre .. ": derivada nula", nder == g, nder)
  cierto(nombre .. ": numero de ok", nok == (solo_m and g or nb + 1 + g), nok)
  return caps, res, ops, sis, final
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
  for _, f in ipairs(tablas(caps[#caps - 2], "Nodo")[1].filas) do
    if tonumber(f[1]) == nodo then return tonumber(f[col + 1]) end
  end
end

do -- libro: empotrada-apoyada, w uniforme: X = 3wL/8 y U = w²L⁵/640EI
  local m = modelo({ { 0, 0, EMP }, { 6, 0, ROD } }, { { 1, 2, { cargas = { w(-10, 0, 6) } } } })
  local caps, _, _, sis, U = revisar("libro", m)
  cerca("X = 3wL/8", sis.x[1], 22.5, 1e-12)
  cerca("U = w²L⁵/640EI", U, 100 * 6 ^ 5 / (640 * 2e4), 1e-4)
  local t = texto(caps[4])
  cierto("libro: M = M0 + X1·m1", t:find("M(x) = -5*x^2 + 60*x - 180 + (-x + 6)·X1", 1, true) ~= nil, t)
  cierto("libro: dM/dX1", t:find("∂M/∂X1 = -x + 6", 1, true) ~= nil, t)
  cierto("libro: sin N", not t:find("N(x)", 1, true))
  local _, _, _, _, UNn = revisar("libro (N)", m, UN)
  cerca("libro: U en N·m", UNn, U * 1000, 1e-4)
  revisar("libro Solo M", m, U1, { terminos = { 2 } }, true)
  manuales("libro", m, { { "M de nodo 1" }, { "M en i de barra 1" }, { "Ry de nodo 1" }, { "Ry de nodo 2" } })
  invalida("libro Rx", m, { "Rx de nodo 1" })
end

do -- viga continua
  local m = modelo({ { 0, 0, PIN }, { 5, 0, ROD }, { 10, 0, ROD } },
    { { 1, 2, { cargas = { w(-8, 0, 5) } } }, { 2, 3, { cargas = { w(-8, 0, 5) } } } })
  revisar("continua", m)
  manuales("continua", m, { { "Ry de nodo 1" }, { "M en j de barra 1" } })
end

do -- barra sin M ni N, y cargas solo nodales
  local m = modelo({ { 0, 0, EMP }, { 4, 0 }, { 8, 0, EMP }, { 10, 0 } },
    { { 1, 2 }, { 2, 3 }, { 3, 4 } })
  m.nodos[2].carga = { fy = -20, mz = 3 }
  local caps = revisar("nodales", m)
  cierto("barra inerte", texto(caps[6]):find("Sin M ni N", 1, true) ~= nil, texto(caps[6]))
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
  cierto("Solo M singular: aviso", hay(c2[3], "mal") ~= nil)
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
  cierto("g=6: un ejemplo", texto(caps[10]):find("solo la ecuación final", 1, true) ~= nil)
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
  local c = revisar("asentamientos U*", m)
  cierto("se explica U*", texto(c[3]):find("complementaria", 1, true) ~= nil)
  cierto("igual al asentamiento", texto(c[#c - 4]):find("asentamiento del apoyo de X", 1, true) ~= nil)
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
  cerca("N = -EA α Δu", tonumber(tablas(caps[#caps - 2], "Barra")[1].filas[1][3]), -2e6 * 1.2e-5 * 30, 1e-4)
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

cierto("energia contra trabajo externo", nodales >= 4, nodales)
cierto("energia numerica", numericos >= 20, numericos)
print(string.format("== test_castigliano: %d comprobaciones, %d fallos", total, fallos))
if fallos > 0 then os.exit(1) end
