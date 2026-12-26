-- metodos/dobleint.lua: memoria del metodo de la doble integracion (vigas horizontales).
-- Contrato: docs/memoria.md §1, §2, §5, §13 y §13.1. La base comun esta en metodos/viga.lua.
-- EI·v'' = M(x) + EI·κ por tramo; v hacia arriba, θ antihorario, x desde el extremo izquierdo.
local LG = require("core.largo")
local P = require("core.poly")
local Vg = require("metodos.viga")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"
local base = require("metodos.fuerzas").base

local R = { id = "dobleint", nombre = "Doble integración" }

local abs, max = math.abs, math.max
local concat, format = table.concat, string.format
local num, par, limpio = base.num, base.par, base.limpio
local H, Pf, Ec, Tab, add = base.H, base.Pf, base.Ec, base.Tab, base.add

local MAX_CAS = 12

---------------------------------------------------------------------- textos
-- "EI" si es unico; si no, el de cada tramo: "EI2".
local function nEI(C, t) return C.V.EI and "EI" or ("EI" .. t) end
local function suf(C, t) return #C.V.tramos > 1 and tostring(t) or "" end

local function titulo_tramo(C, t)
  local tr = C.V.tramos[t]
  return "Tramo " .. t .. ": x de " .. num(tr.x0) .. " a " .. num(tr.x1) .. " " .. LG.u
end

-- polinomio en unidades visibles (p en unidades internas de fuerza)
local function poli(C, p, esc)
  local q, L = {}, C.V.L
  for i = 1, #p do
    q[i] = abs(p[i]) * L ^ (i - 1) <= 1e-9 * esc and 0 or p[i] * C.u.F
  end
  return Vg.poli(q, L)
end

-- constantes y segundos miembros: con mas cifras, para que la cuenta a mano cierre
local function num7(v) return v == 0 and "0" or format("%.7g", v) end

---------------------------------------------------------------------- calculo
local function calcular(V, u)
  local K = Vg.constantes(V)
  local C = { V = V, K = K, u = u }
  C.escM, C.escT, C.escV = Vg.escalas(V)
  C.Cn, C.Dn = {}, {}
  C.th, C.v = {}, {} -- EI·θ y EI·v de cada tramo, con sus constantes
  for t = 1, K.n do
    C.Cn[t], C.Dn[t] = limpio(K.C[t], C.escT), limpio(K.D[t], C.escV)
    C.th[t] = P.add(K.F[t], { C.Cn[t] })
    C.v[t] = P.add(K.H[t], { C.Dn[t], C.Cn[t] })
  end
  for _, c in ipairs(K.conds) do C.hiper = C.hiper or not c.usada end

  -- puntos de la viga (dos lados en una rotula interna)
  local val = {}
  local function valor(nombre, t, x, lado)
    local EI = V.tramos[t].EI
    val[#val + 1] = { nombre = nombre, x = x, lado = lado, t = t,
      th = limpio(Vg.th(V, K, t, x), C.escT / EI), v = limpio(Vg.v(V, K, t, x), C.escV / EI) }
  end
  local tol = 1e-9 * V.L
  for k, p in ipairs(V.puntos) do
    local ti, td
    for t, tr in ipairs(V.tramos) do
      if tr.x0 < p.x - tol and p.x <= tr.x1 + tol then ti = t end
      if tr.x0 <= p.x + tol and p.x < tr.x1 - tol then td = t end
    end
    if ti and td and not (p.izq and p.der) then
      valor(Vg.nombre_punto(V, k, "izq"), ti, p.x, "izq")
      valor(Vg.nombre_punto(V, k, "der"), td, p.x, "der")
    else
      valor(Vg.nombre_punto(V, k), td or ti, p.x)
    end
  end
  C.val = val

  -- flecha maxima: mayor |v|; a igualdad, el punto con θ = 0
  local ex = Vg.extremos(V, K)
  local vmax = 0
  for _, q in ipairs(ex) do vmax = max(vmax, abs(q.v)) end
  local esc = 0
  for _, tr in ipairs(V.tramos) do esc = max(esc, C.escV / tr.EI) end
  if vmax > 1e-9 * esc then
    for _, q in ipairs(ex) do
      if abs(q.v) >= vmax * (1 - 1e-9) and (not C.max or (C.max.borde and not q.borde)) then C.max = q end
    end
  end
  return C
end

---------------------------------------------------------------------- 2. reacciones y tramos
local function cap_tramos(C)
  local V, u, F = C.V, C.u, C.u.F
  local B = {}
  Vg.bloques_reacciones(B, V, C.hiper, u)
  H(B, "Momento flector por tramo")
  Pf(B, "x en " .. LG.u .. " desde el extremo izquierdo. M en " .. u.uM .. ", positivo si tracciona abajo. "
    .. "M(x) sale de cortar la viga en x y sumar momentos de un lado.")
  local filas = {}
  for k = 1, #V.puntos do filas[k] = { Vg.nombre_punto(V, k), num(V.puntos[k].x) } end
  Tab(B, { "Nodo", "x [" .. LG.u .. "]" }, filas)
  for t, tr in ipairs(V.tramos) do
    H(B, titulo_tramo(C, t))
    Ec(B, "M" .. suf(C, t) .. "(x) = " .. poli(C, tr.M, C.escM))
    Ec(B, nEI(C, t) .. " = " .. num(tr.EI * F) .. " " .. u.uF .. "·" .. LG.u .. "²")
  end
  return B
end

---------------------------------------------------------------------- 3. integracion
local function cap_integ(C)
  local V, K, u = C.V, C.K, C.u
  local B = {}
  Pf(B, "En cada tramo se integra dos veces EI·v'' = M(x). Cada integral trae su constante.")
  Ec(B, "EI·θ = ∫M dx + C")
  Ec(B, "EI·v = ∫EI·θ dx + D")
  Pf(B, "EI·θ en " .. u.uF .. "·" .. LG.u .. "², EI·v en " .. u.uF .. "·" .. LG.u .. "³.")
  for t, tr in ipairs(V.tramos) do
    H(B, titulo_tramo(C, t))
    local E = nEI(C, t)
    local k = tr.EI * tr.kap
    if k ~= 0 then
      Pf(B, "Gradiente térmico: se suma la curvatura κ = −α·Δg/h.")
      Ec(B, E .. "·κ = " .. num(k * u.F) .. " " .. u.uM)
      Ec(B, E .. "·v'' = M(x) + " .. E .. "·κ = " .. poli(C, P.add(tr.M, { k }), C.escM))
    else
      Ec(B, E .. "·v'' = " .. poli(C, tr.M, C.escM))
    end
    Ec(B, E .. "·θ = " .. poli(C, K.F[t], C.escT) .. " + C" .. t)
    Ec(B, E .. "·v = " .. poli(C, K.H[t], C.escV) .. " + C" .. t .. "·x + D" .. t)
  end
  return B
end

---------------------------------------------------------------------- 4. condiciones
-- lado izquierdo de la ecuacion en las C y D, y su valor con las constantes halladas
local function lineal(C, c)
  local s, v, mag = "", 0, 0
  for j = 1, 2 * C.K.n do
    local a = c.fila[j]
    if abs(a) > 1e-12 then
      local t = math.floor((j + 1) / 2)
      local nom = (j % 2 == 1 and "C" or "D") .. t
      local m = format("%.7g", abs(a))
      local term = (m == "1" and "" or (m .. "·")) .. nom
      if s == "" then s = (a < 0 and "−" or "") .. term
      else s = s .. (a < 0 and " − " or " + ") .. term end
      local x = a * (j % 2 == 1 and C.Cn[t] or C.Dn[t])
      v, mag = v + x, mag + abs(x)
    end
  end
  return s, v, mag
end

local function segundo(C, c)
  local esc = c.tipo:find("th") and C.escT or C.escV
  return limpio(c.b, esc) * C.u.F
end

local function frase(C, c)
  local V = C.V
  local x = "(" .. num(c.x) .. ")"
  if c.tipo == "cv" then
    return "v" .. c.t .. x .. " = v" .. c.t2 .. x, "continuidad de la flecha"
  elseif c.tipo == "cth" then
    return "θ" .. c.t .. x .. " = θ" .. c.t2 .. x, "continuidad del giro"
  end
  local p = V.puntos[c.punto]
  local nodo = " en el nodo " .. p.nodo
  if c.tipo == "v" then
    local que = p.resorte and "resorte: v = −R/k" or (c.val ~= 0 and "asentamiento" or "apoyo")
    return "v" .. suf(C, c.t) .. x .. " = " .. num(c.val) .. " " .. LG.u, que .. nodo
  end
  local que = p.resorte_giro and "resorte de giro: θ = −M/k" or (c.val ~= 0 and "giro impuesto" or "empotramiento")
  return "θ" .. suf(C, c.t) .. x .. " = " .. num(c.val) .. " rad", que .. nodo
end

local function cap_conds(C)
  local V, K, F = C.V, C.K, C.u.F
  local B = {}
  Pf(B, "Cada condición se reemplaza en EI·θ o EI·v y queda una ecuación en las constantes. "
    .. "Hacen falta " .. 2 * K.n .. ".")
  if not V.EI then
    Pf(B, "Como EI cambia, en la continuidad se usa r = EI del primer tramo / EI del segundo.")
  end
  local i, sobran = 0, {}
  H(B, "Condiciones usadas")
  local function escribir(c, n)
    local f, que = frase(C, c)
    Pf(B, n .. ") " .. que .. ":")
    Ec(B, f)
    if c.t2 and not V.EI then
      Ec(B, "r = EI" .. c.t .. "/EI" .. c.t2 .. " = " .. format("%.7g", V.tramos[c.t].EI / V.tramos[c.t2].EI))
    end
    local s, v, mag = lineal(C, c)
    Ec(B, s .. " = " .. num7(segundo(C, c)))
    return v, mag
  end
  for _, c in ipairs(K.conds) do
    if c.usada then
      i = i + 1
      escribir(c, i)
    else
      sobran[#sobran + 1] = c
    end
  end
  if #sobran > 0 then
    H(B, "Condiciones sobrantes (verificación)")
    Pf(B, "Con las reacciones de rigidez deben cumplirse solas con las constantes halladas.")
    for _, c in ipairs(sobran) do
      i = i + 1
      local v, mag = escribir(c, i)
      local esc = c.tipo:find("th") and C.escT or C.escV
      local bien = abs(v - c.b) <= 1e-6 * max(mag, abs(c.b)) + 1e-8 * esc
      add(B, bien and "ok" or "mal", "Lado izquierdo = " .. num7(limpio(v, esc) * F)
        .. (bien and ": se cumple." or ": no se cumple."))
    end
  end
  return B
end

---------------------------------------------------------------------- 5. constantes
local function cap_const(C)
  local K, u = C.K, C.u
  local B = {}
  Pf(B, "Se resuelven las " .. 2 * K.n .. " ecuaciones usadas.")
  local filas = {}
  for t = 1, K.n do
    filas[#filas + 1] = { "C" .. t, num7(C.Cn[t] * u.F), u.uF .. "·" .. LG.u .. "²" }
    filas[#filas + 1] = { "D" .. t, num7(C.Dn[t] * u.F), u.uF .. "·" .. LG.u .. "³" }
  end
  Tab(B, { "Constante", "Valor", "Unidad" }, filas)
  Pf(B, "Con x desde el extremo izquierdo: C = EI·θ y D = EI·v del polinomio del tramo en x = 0.")
  return B
end

---------------------------------------------------------------------- 6. giro y flecha
local function cap_final(C)
  local V, u, F = C.V, C.u, C.u.F
  local B = {}
  Pf(B, "θ en rad: se divide EI·θ entre EI. v en " .. LG.u .. ": se divide EI·v entre EI.")
  for t, tr in ipairs(V.tramos) do
    H(B, titulo_tramo(C, t))
    local E = nEI(C, t)
    Ec(B, E .. " = " .. num(tr.EI * F) .. " " .. u.uF .. "·" .. LG.u .. "²")
    Ec(B, E .. "·θ = " .. poli(C, C.th[t], C.escT))
    Ec(B, E .. "·v = " .. poli(C, C.v[t], C.escV))
  end
  H(B, "En los nodos")
  local filas = {}
  for i, q in ipairs(C.val) do filas[i] = { q.nombre, num(q.x), num(q.th), num(q.v * u.D) } end
  Tab(B, { "Nodo", "x [" .. LG.u .. "]", "θ [rad]", "v [" .. u.uD .. "]" }, filas)
  H(B, "Flecha máxima")
  local m = C.max
  if not m then
    Pf(B, "La viga no se desplaza: v = 0.")
    return B
  end
  local t, E = m.t, nEI(C, m.t)
  local x = abs(m.x) <= 1e-9 * V.L and 0 or m.x
  local xs = format("%.7g", x)
  if m.borde then
    Pf(B, "La mayor |v| está en un borde del tramo " .. t .. " (ahí θ no es cero), x = " .. num(x) .. " " .. LG.u .. ".")
  else
    Pf(B, "La mayor |v| está donde θ = 0, en el tramo " .. t .. ":")
    Ec(B, poli(C, C.th[t], C.escT) .. " = 0")
    Ec(B, "x = " .. num(x) .. " " .. LG.u)
  end
  local s = poli(C, C.v[t], C.escV):gsub("x", xs)
  Ec(B, E .. "·v = " .. s)
  Ec(B, E .. "·v = " .. num(m.v * V.tramos[t].EI * F) .. " " .. u.uF .. "·" .. LG.u .. "³")
  Ec(B, "v máx = " .. num(m.v * V.tramos[t].EI * F) .. "/" .. par(V.tramos[t].EI * F) .. " = " .. num(m.v) .. " " .. LG.u)
  Ec(B, "v máx = " .. num(m.v * u.D) .. " " .. u.uD .. " en x = " .. num(x) .. " " .. LG.u)
  Pf(B, m.v < 0 and "Negativa: hacia abajo." or "Positiva: hacia arriba.")
  return B
end

---------------------------------------------------------------------- 7. comprobacion
local function cap_comprob(C)
  local val = {}
  for i, q in ipairs(C.val) do val[i] = q end
  local m = C.max
  if m then
    val[#val + 1] = { nombre = "máx", x = m.x, v = m.v, th = Vg.th(C.V, C.K, m.t, m.x) }
    -- en un salto de giro (rotula) se compara con el lado del tramo
    if abs(m.x - C.V.tramos[m.t].x1) <= 1e-9 * C.V.L then val[#val].lado = "izq" end
  end
  return Vg.cap_comprobacion(C.V, C.K, val, C.u)
end

---------------------------------------------------------------------- API
function R.aplica(modelo, res) return Vg.aplica(modelo, res) end

-- La viga se prepara ya (hace falta el numero de tramos para saber si hay doc.sistema);
-- las constantes, una sola vez y al abrir el primer capitulo que las use.
function R.generar(modelo, res, u)
  local V = Vg.preparar(modelo, res)
  local C
  local function ctx()
    if not C then C = calcular(V, u) end
    return C
  end
  local caps = { { titulo = "Datos", bloques = function()
    return Rig.generar(modelo, res, u).caps[1].bloques()
  end } }
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(ctx()) end }
  end
  cap("Reacciones y tramos", cap_tramos)
  cap("Integración", cap_integ)
  cap("Condiciones", cap_conds)
  cap("Constantes", cap_const)
  cap("Giro y flecha", cap_final)
  cap("Comprobación", cap_comprob)

  local doc = { metodo = R.nombre, caps = caps }
  local n = 2 * #V.tramos
  if n <= MAX_CAS then
    -- ecuaciones en unidades internas (boton CAS)
    doc.sistema = function()
      local c = ctx()
      local A, b, x, etq, clase = {}, {}, {}, {}, {}
      for i = 1, n do
        A[i] = {}
        for j = 1, n do A[i][j] = c.K.A[i][j] end
        b[i], x[i] = c.K.b[i], c.K.x[i]
        etq[i] = (i % 2 == 1 and "C" or "D") .. math.floor((i + 1) / 2)
        clase[i] = i % 2 == 1 and 1 or 2
      end
      return { A = A, b = b, x = x, etq = etq, clase = clase }
    end
  end
  return doc
end

return R
