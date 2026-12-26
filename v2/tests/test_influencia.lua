-- tests/test_influencia.lua: lineas de influencia (metodos/influencia.lua, docs/memoria.md §23, §24).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_influencia.lua
local S = require("core.solver")
local E = require("core.esfuerzos")
local P = require("core.poly")
local ED = require("ui.modelo_ed")
local R = require("metodos.influencia")
local CC = require("casos_cercha")
local abs, max, min, sqrt = math.abs, math.max, math.min, math.sqrt
local total, fallos = 0, 0
local function cierto(nombre, cond, detalle)
  total = total + 1
  if not cond then
    fallos = fallos + 1
    if fallos <= 60 then print("  FALLA " .. nombre .. (detalle and (" (" .. tostring(detalle) .. ")") or "")) end
  end
end
local function igual(nombre, v, e) cierto(nombre, v == e, "obtenido " .. tostring(v) .. " esperado " .. tostring(e)) end
local function cerca(nombre, v, e, tol)
  cierto(nombre, type(v) == "number" and abs(v - e) <= (tol or 1e-7) * max(1, abs(e)),
    "obtenido " .. tostring(v) .. " esperado " .. tostring(e))
end

local U1 = { F = 1, uF = "kN", uM = "kN·m", E = 1e-6, uE = "GPa", A = 1e4, uA = "cm²", I = 1e8, uI = "cm4",
  D = 1000, uD = "mm" }
local UN = { F = 1000, uF = "N", uM = "N·m", E = 1000, uE = "Pa", A = 1, uA = "m²", I = 1, uI = "m4",
  D = 1, uD = "m" }

---------------------------------------------------------------------- modelos
local Em, Am, Im = 2e8, 0.006, 8e-5
local PIN, ROD, EMP = { ux = true, uy = true }, { uy = true }, { ux = true, uy = true, rz = true }
-- nodos = { {x, y, apoyo, carga} }, barras = { {ni, nj, {extras}} }
local function modelo(nodos, barras)
  local m = { ver = 1, nodos = {}, barras = {} }
  for i, n in ipairs(nodos) do m.nodos[i] = { x = n[1], y = n[2], apoyo = n[3], carga = n[4] } end
  for i, b in ipairs(barras) do
    local t = { ni = b[1], nj = b[2], tipo = "marco", E = Em, A = Am, I = Im, cargas = {} }
    for k, v in pairs(b[3] or {}) do t[k] = v end
    m.barras[i] = t
  end
  return m
end

local casos = {
  simple = modelo({ { 0, 0, PIN }, { 8, 0, ROD } }, { { 1, 2 } }),
  ["al reves"] = modelo({ { 0, 0, PIN }, { 8, 0, ROD } }, { { 2, 1 } }),
  voladizo = modelo({ { 0, 0, EMP }, { 5, 0 } }, { { 1, 2 } }),
  ["dos vanos"] = modelo({ { 0, 0, PIN }, { 6, 0, ROD }, { 12, 0, ROD } }, { { 1, 2 }, { 2, 3 } }),
  ["tres vanos"] = modelo({ { 0, 0, PIN }, { 4, 0, ROD }, { 10, 0, ROD }, { 15, 0, ROD } },
    { { 1, 2 }, { 3, 2, { I = 2 * Im } }, { 3, 4 } }),
  gerber = modelo({ { 0, 0, PIN }, { 6, 0, ROD }, { 8, 0 }, { 12, 0, ROD } },
    { { 1, 2 }, { 2, 3 }, { 3, 4, { rot_i = true } } }),
  ["gerber empotrada"] = modelo({ { 0, 0, EMP }, { 4, 0 }, { 9, 0, ROD }, { 14, 0, ROD } },
    { { 1, 2, { rot_j = true } }, { 2, 3 }, { 4, 3 } }),
  resortes = modelo({ { 0, 0, { ux = true, ky = 4000, kr = 3000 } }, { 5, 0, { ky = 2000 } },
    { 11, 0, { uy = true, dy = -0.01 }, { fx = 0, fy = -30, mz = 4 } } },
    { { 1, 2, { cargas = { { t = "T", du = 20, dg = 15, h = 0.3 } } } },
      { 2, 3, { cargas = { { t = "w", a = 0, b = 6, w1 = -5, w2 = -5 } } } } }),
  portico = modelo({ { 0, 0, EMP }, { 0, 4 }, { 6, 4 }, { 6, 0, PIN }, { 11, 4 }, { 11, 1, EMP } },
    { { 1, 2 }, { 2, 3 }, { 4, 3 }, { 3, 5 }, { 6, 5 } }),
  inclinado = modelo({ { 0, 0, PIN }, { 2, 3 }, { 7, 3 }, { 10, 0, EMP }, { 10, 3 } },
    { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 3, 5 } }),
  triarticulado = modelo({ { 0, 0, PIN }, { 0, 4 }, { 4, 4 }, { 8, 4 }, { 8, 0, PIN } },
    { { 1, 2 }, { 2, 3, { rot_j = true } }, { 3, 4 }, { 5, 4 } }),
}
local orden = { "simple", "al reves", "voladizo", "dos vanos", "tres vanos", "gerber", "gerber empotrada",
  "resortes", "portico", "inclinado", "triarticulado" }
for _, n in ipairs({ "pratt", "howe", "warren", "al reves", "cargas en barras", "resortes", "voladizo" }) do
  casos["cercha " .. n] = CC.casos[n]
  orden[#orden + 1] = "cercha " .. n
end

local function resolver(nombre, m)
  local res, err = S.resolver(m)
  cierto(nombre .. ": resuelve", res ~= nil, err and err.msg)
  return res
end

---------------------------------------------------------------------- referencia propia
-- el modelo sin sus cargas ni asentamientos, con las cargas dadas en las barras
local function con_cargas(m, cargas)
  local t = { ver = m.ver, nodos = {}, barras = {} }
  for i, n in ipairs(m.nodos) do
    local ap
    if n.apoyo then ap = ED.copiar(n.apoyo); ap.dx, ap.dy, ap.drz = nil, nil, nil end
    t.nodos[i] = { x = n.x, y = n.y, apoyo = ap }
  end
  for e, b in ipairs(m.barras) do
    local c = ED.copiar(b)
    c.cargas = cargas[e] or {}
    t.barras[e] = c
  end
  return assert(S.resolver(t))
end
local function largo(m, e)
  local b = m.barras[e]
  local a, c = m.nodos[b.ni], m.nodos[b.nj]
  return sqrt((c.x - a.x) ^ 2 + (c.y - a.y) ^ 2)
end
local COMP = { "rx", "ry", "mz" }
local function leer(res, C)
  local r = C.r
  if r.tipo == "R" then return res.reac[r.nodo][COMP[r.k]] end
  local N, V, M = E.eval(res, C.barra, C.x or largo(C.modelo, C.barra) / 2)
  if r.tipo == "N" then return N elseif r.tipo == "V" then return V end
  return M
end

local FRAC = { 0, 0.07, 0.2, 0.31, 0.5, 0.68, 0.8, 0.93, 1 }
-- ordenadas y polinomios contra la solucion completa; devuelve cuantas
local function barrido(nombre, m, C)
  local n = 0
  for _, t in ipairs(C.tramos) do
    local L = largo(m, t.e)
    for _, f in ipairs(FRAC) do
      local a = t.a0 + f * (t.a1 - t.a0)
      local ar = a
      if C.r.sec and t.e == C.barra and abs(a - C.x) <= 1e-9 * L then
        ar = t.izq and a - 1e-7 * L or a + 1e-7 * L
      end
      local ref = leer(con_cargas(m, { [t.e] = { { t = "P", a = ar, p = -1 } } }), C)
      local o = R.base.ordenada(C, t.e, ar, t.izq)
      if abs(o - ref) > 1e-6 * max(1, abs(ref)) then
        cerca(nombre .. " ordenada a=" .. a .. " barra " .. t.e, o, ref, 1e-6)
        return n
      end
      local p = P.eval(t.p, ar)
      if abs(p - ref) > 1e-6 * max(1, abs(ref)) then
        cerca(nombre .. " polinomio a=" .. a .. " barra " .. t.e, p, ref, 1e-6)
        return n
      end
      n = n + 1
    end
  end
  cierto(nombre .. ": barrido", true)
  return n
end

-- areas contra una carga repartida de 1 kN/m: en todo el camino y solo en las zonas + y -
local function areas(nombre, m, C)
  local A = R.base.analizar(C)
  local function cargar(zonas)
    local q = {}
    for _, e in ipairs(C.camino.barras) do
      local b = m.barras[e]
      local xi, xj = m.nodos[b.ni].x - C.camino.x0, m.nodos[b.nj].x - C.camino.x0
      local L, c = abs(xj - xi), xj > xi and 1 or -1
      for _, z in ipairs(zonas) do
        local u, v = max(z[1], min(xi, xj)), min(z[2], max(xi, xj))
        if v - u > 1e-9 then
          local a1, a2 = (u - xi) * c, (v - xi) * c
          q[e] = q[e] or {}
          q[e][#q[e] + 1] = { t = "w", a = max(0, min(a1, a2)), b = min(L, max(a1, a2)), w1 = -1, w2 = -1 }
        end
      end
    end
    return leer(con_cargas(m, q), C)
  end
  local X1 = C.camino.x1 - C.camino.x0
  -- con la seccion sobre un tramo cargado, V salta en la seccion: E.eval la toma bien
  cerca(nombre .. " area total", A.pos + A.neg, cargar({ { 0, X1 } }), 1e-6)
  cerca(nombre .. " area +", A.pos, cargar(A.zpos), 1e-5)
  cerca(nombre .. " area -", A.neg, cargar(A.zneg), 1e-5)
  -- maximo y minimo: ningun valor de la linea los supera
  for _, t in ipairs(C.tramos) do
    for i = 0, 40 do
      local v = P.eval(t.p, t.a0 + (t.a1 - t.a0) * i / 40)
      if v > A.max.v + 1e-7 or v < A.min.v - 1e-7 then
        cierto(nombre .. ": extremos", false, v .. " fuera de " .. A.min.v .. ".." .. A.max.v)
        return
      end
    end
  end
end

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
local function finito(v) return type(v) == "number" and v == v and abs(v) < math.huge end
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
    elseif b.t == "graf" then
      texto_ok(nombre, b.s)
      cierto(nombre .. ": graf puntos", #b.x >= 2 and #b.x == #b.y)
      local bien = true
      for i = 1, #b.x do
        bien = bien and finito(b.x[i]) and finito(b.y[i]) and (i == 1 or b.x[i] >= b.x[i - 1] - 1e-9)
      end
      cierto(nombre .. ": graf ordenada en x y finita", bien)
      for _, k in ipairs(b.marcas) do
        cierto(nombre .. ": marca", finito(k[1]) and finito(k[2]))
        texto_ok(nombre, k[3])
      end
      for _, x in ipairs(b.cortes) do cierto(nombre .. ": corte", finito(x)) end
    else
      cierto(nombre .. ": tipo de bloque", false, b.t)
    end
  end
end
local function documento(nombre, m, res, u, op)
  local d = R.generar(m, res, u or U1, op)
  igual(nombre .. ": capitulos", #d.caps, 7)
  local t = {}
  for _, c in ipairs(d.caps) do
    local ok, B = pcall(c.bloques)
    cierto(nombre .. " " .. c.titulo .. ": se compone", ok, B)
    if ok then
      esquema(nombre .. " " .. c.titulo, B)
      t[c.titulo] = B
    end
  end
  return t, d
end
local function texto(B)
  local t = {}
  for _, b in ipairs(B) do
    if b.s then t[#t + 1] = b.s end
    if b.t == "tab" then for _, f in ipairs(b.filas) do t[#t + 1] = table.concat(f, " | ") end end
  end
  return table.concat(t, "\n")
end
local function hay(B, tipo) for _, b in ipairs(B) do if b.t == tipo then return b end end end

local function opcion(l, id)
  for _, o in ipairs(l) do if o.id == id then return o end end
end

---------------------------------------------------------------------- todo contra la solucion completa
local ordenadas = 0
for _, nombre in ipairs(orden) do
  local m = casos[nombre]
  local res = resolver(nombre, m)
  cierto(nombre .. ": aplica", R.aplica(m, res))
  local l = R.opciones(m, res)
  local ncam = opcion(l, "camino") and #opcion(l, "camino").items or 1
  for ic = 1, ncam do
    local base = { camino = { ic } }
    local items = opcion(R.opciones(m, res, base), "respuesta").items
    for k, etq in ipairs(items) do
      local ops = { { camino = { ic }, respuesta = { k } } }
      if etq:find("secci") then
        ops = {}
        for e = 1, #m.barras do
          local L = largo(m, e)
          for _, f in ipairs({ 0, 0.35, 0.5, 1 }) do
            ops[#ops + 1] = { camino = { ic }, respuesta = { k }, barra = { e }, x = { f * L } }
          end
        end
      end
      for i, op in ipairs(ops) do
        local C = R.base.calcular(m, res, U1, op)
        local n = nombre .. " c" .. ic .. " " .. etq .. (op.barra and (" b" .. op.barra[1] .. " x=" .. op.x[1]) or "")
        igual(n .. ": sin avisos", #C.avisos, 0)
        ordenadas = ordenadas + barrido(n, m, C)
        -- areas: en secciones extremas de barra, V y N no son limpias para E.eval
        local interior = not op.x or (op.x[1] > 0 and op.x[1] < largo(m, op.barra[1]))
        if interior then areas(n, m, C) end
        if i % 7 == 1 then documento(n, m, res, U1, op) end
      end
    end
  end
  documento(nombre .. " auto", m, res, U1)
  documento(nombre .. " auto N", m, res, UN)
end
print("   ordenadas contrastadas: " .. ordenadas)

---------------------------------------------------------------------- casos de libro
local function linea(nombre, op)
  local m = casos[nombre]
  local C = R.base.calcular(m, resolver(nombre, m), U1, op)
  -- valor en la abscisa X del camino (lado = "izq" | "der" en un salto)
  return function(X, lado)
    local v
    for _, t in ipairs(C.tramos) do
      local x0, x1 = t.xi + t.c * t.a0, t.xi + t.c * t.a1
      local lo, hi = min(x0, x1), max(x0, x1)
      if X >= lo - 1e-9 and X <= hi + 1e-9 then
        v = P.eval(t.p, (X - t.xi) / t.c)
        if lado ~= "der" then break end
      end
    end
    return v
  end, C
end
local function indice(nombre, etq)
  local m = casos[nombre]
  for k, s in ipairs(opcion(R.opciones(m, S.resolver(m)), "respuesta").items) do
    if s == etq then return k end
  end
  error("no hay " .. etq .. " en " .. nombre)
end
local function op_de(nombre, etq, barra, x)
  return { respuesta = { indice(nombre, etq) }, barra = barra and { barra }, x = x and { x } }
end

do -- viga simple L = 8, seccion en a = 3
  local L, a = 8, 3
  local RA = linea("simple", op_de("simple", "Ry de nodo 1"))
  local RB = linea("simple", op_de("simple", "Ry de nodo 2"))
  local V = linea("simple", op_de("simple", "V en la sección", 1, a))
  local M, C = linea("simple", op_de("simple", "M en la sección", 1, a))
  for _, X in ipairs({ 0, 1, 2.9, 3.1, 5, 8 }) do
    cerca("simple RA " .. X, RA(X), 1 - X / L)
    cerca("simple RB " .. X, RB(X), X / L)
    cerca("simple V " .. X, V(X), X < a and -X / L or 1 - X / L)
    cerca("simple M " .. X, M(X), X < a and X * (L - a) / L or a * (L - X) / L)
  end
  local A = R.base.analizar(C)
  cerca("simple M max = a·b/L", A.max.v, a * (L - a) / L)
  cerca("simple M max en a", A.max.X, a)
  cerca("simple area M = a·b/2", A.pos, a * (L - a) / 2)
  cerca("salto de V", V(a, "der") - V(a, "izq"), 1)
  cerca("V izq de la seccion", V(a, "izq"), -a / L)
  cerca("V der de la seccion", V(a, "der"), 1 - a / L)
  -- al reves: M cambia de signo (cara -y local arriba), V no
  local Mr = linea("al reves", op_de("al reves", "M en la sección", 1, L - a))
  local Vr = linea("al reves", op_de("al reves", "V en la sección", 1, L - a))
  cerca("al reves M", Mr(a), -a * (L - a) / L)
  cerca("al reves salto V", Vr(a, "der") - Vr(a, "izq"), 1)
  cerca("al reves V", Vr(6), 1 - 6 / L)
end

do -- voladizo L = 5
  local RA = linea("voladizo", op_de("voladizo", "Ry de nodo 1"))
  local MA = linea("voladizo", op_de("voladizo", "M de nodo 1"))
  local V = linea("voladizo", op_de("voladizo", "V en la sección", 1, 2))
  local M, C = linea("voladizo", op_de("voladizo", "M en la sección", 1, 2))
  for _, X in ipairs({ 0, 1, 1.9, 2.1, 4, 5 }) do
    cerca("voladizo R " .. X, RA(X), 1)
    cerca("voladizo MA " .. X, MA(X), X)
    cerca("voladizo V " .. X, V(X), X > 2 and 1 or 0)
    cerca("voladizo M " .. X, M(X), X > 2 and -(X - 2) or 0)
  end
  cerca("voladizo area M", R.base.analizar(C).neg, -4.5)
end

do -- dos vanos iguales L = 6
  local L = 6
  local RA = linea("dos vanos", op_de("dos vanos", "Ry de nodo 1"))
  local RB = linea("dos vanos", op_de("dos vanos", "Ry de nodo 2"))
  local MB = linea("dos vanos", op_de("dos vanos", "M en la sección", 1, L))
  local _, C = linea("dos vanos", op_de("dos vanos", "Ry de nodo 2"))
  for _, k in ipairs({ 0.1, 0.25, 0.5, 0.577, 0.9 }) do
    local X = k * L
    cerca("2 vanos RB " .. k, RB(X), (3 * k - k ^ 3) / 2)
    cerca("2 vanos RB sim " .. k, RB(2 * L - X), (3 * k - k ^ 3) / 2)
    cerca("2 vanos RA " .. k, RA(X), 1 - 1.25 * k + 0.25 * k ^ 3)
    cerca("2 vanos RA vano 2 " .. k, RA(L + X), -k * (1 - k) * (2 - k) / 4)
    cerca("2 vanos MB " .. k, MB(X), -L * k * (1 - k * k) / 4)
  end
  cerca("2 vanos area RB = 1.25 L", R.base.analizar(C).pos, 1.25 * L)
end

do -- Gerber: apoyos en 0, 6 y 12, rotula en 8
  local RB = linea("gerber", op_de("gerber", "Ry de nodo 2"))
  local RD = linea("gerber", op_de("gerber", "Ry de nodo 4"))
  local MB, C = linea("gerber", op_de("gerber", "M en la sección", 1, 6))
  local Mc = linea("gerber", op_de("gerber", "M en la sección", 2, 2))
  for _, X in ipairs({ 0, 3, 6, 7, 8, 9, 11, 12 }) do
    cerca("gerber RD " .. X, RD(X), X > 8 and (X - 8) / 4 or 0)
    cerca("gerber RB " .. X, RB(X), X <= 8 and X / 6 or 8 / 6 * (12 - X) / 4)
    local mb = 0
    if X > 6 then mb = X <= 8 and -(X - 6) or -2 * (12 - X) / 4 end
    cerca("gerber MB " .. X, MB(X), mb)
    cerca("gerber M en la rotula " .. X, Mc(X), 0)
  end
  cerca("gerber MB min", R.base.analizar(C).min.v, -2)
  cerca("gerber MB min en la rotula", R.base.analizar(C).min.X, 8)
end

do -- cerchas: Pratt de 4 paneles de 3 m y alto 4
  local m = casos["cercha pratt"]
  local res = resolver("pratt", m)
  local l = R.opciones(m, res)
  igual("pratt: dos cordones", #opcion(l, "camino").items, 2)
  cierto("pratt: automatico el inferior", opcion(l, "camino").items[1]:find("y = 0", 1, true))
  cierto("pratt: sin x ni barra", not opcion(l, "x") and not opcion(l, "barra"))
  -- cordon superior 6-7 (barra 5): momento respecto al nudo 3 (x = 6)
  local N5 = linea("cercha pratt", op_de("cercha pratt", "N de barra 5"))
  cerca("pratt N5 en x=6", N5(6), -6 * 6 / 12 / 4)
  cerca("pratt N5 en x=3", N5(3), -3 * 6 / 12 / 4)
  cerca("pratt N5 lineal entre nudos", N5(4.5), (N5(3) + N5(6)) / 2)
  -- el montante 4-8 (barra 11) se carga por el cordon superior: camino 2
  local sup = op_de("cercha pratt", "Ry de nodo 1")
  sup.camino = { 2 }
  local RA, C = linea("cercha pratt", sup)
  igual("pratt: cordon superior", C.camino.y, 4)
  cerca("pratt RA cordon superior", RA(0), 1 - 3 / 12)
  cerca("pratt RA cordon superior fin", RA(6), 1 - 9 / 12)
end

---------------------------------------------------------------------- opciones, avisos, textos
do
  local m = casos.portico
  local res = resolver("portico", m)
  local l = R.opciones(m, res)
  igual("portico: un camino", opcion(l, "camino"), nil)
  local o = opcion(l, "x")
  igual("x numerica", o.tipo, "num")
  igual("x unidad", o.unidad, "m")
  cerca("x automatica", o.valor, 3)
  cerca("x max", o.max, 6)
  igual("x min", o.min, 0)
  igual("barra automatica", opcion(l, "barra").sel[1], 2)
  igual("respuesta automatica", opcion(l, "respuesta").items[opcion(l, "respuesta").sel[1]], "M en la sección")
  l = R.opciones(m, res, { respuesta = { 1 } })
  igual("reaccion: sin x", opcion(l, "x"), nil)
  igual("reaccion: sin barra", opcion(l, "barra"), nil)
  for _, caso in ipairs({ { respuesta = { 99 } }, { camino = { 4 } }, { barra = { 77 } }, { x = { -1 } },
      { x = { 6.5 } }, { respuesta = { 1, 2 } }, { barra = { 1.5 } } }) do
    local C = R.base.calcular(m, res, U1, caso)
    igual("invalido: un aviso", #C.avisos, 1)
    cerca("invalido: x automatica", C.x, 3)
    local t = documento("invalido", m, res, U1, caso)
    cierto("invalido: bloque mal", hay(t["Qué se busca"], "mal"))
  end
  -- x valida de otra barra mas larga que la nueva: se avisa
  local C = R.base.calcular(m, res, U1, { barra = { 1 }, x = { 5 } })
  cerca("x larga para la columna", C.x, 2)
  -- columna (no esta en el camino): sin salto de V
  C = R.base.calcular(m, res, U1, op_de("portico", "V en la sección", 1, 1))
  cierto("columna: tramos sin partir", #C.tramos == 2)

  -- generar no calcula hasta abrir un capitulo
  local previo = S.sistema
  local llamadas = 0
  S.sistema = function(...) llamadas = llamadas + 1; return previo(...) end
  local d = R.generar(m, res, U1)
  d.caps[1].bloques()
  igual("memoria perezosa", llamadas, 1) -- solo la del capitulo Datos
  llamadas = 0
  for k = 2, #d.caps do d.caps[k].bloques() end
  igual("una sola solucion para todo", llamadas, 1)
  S.sistema = previo

  local s = d.sistema()
  igual("sistema n", #s.b, S.sistema(m).nf)
  local bien = true
  for i = 1, #s.b do
    local v = 0
    for j = 1, #s.b do v = v + s.A[i][j] * s.x[j] end
    bien = bien and abs(v - s.b[i]) <= 1e-6 * max(1, abs(s.b[i]))
  end
  cierto("sistema K·z = c", bien)

  local t = documento("portico textos", m, res, U1)
  cierto("comprobacion ok", hay(t["Comprobación"], "ok") and not hay(t["Comprobación"], "mal"))
  cierto("grafica", hay(t["Gráfica"], "graf"))
  cierto("cargas fuera", texto(t["Qué se busca"]):find("no entran en la línea", 1, true))
  igual("cortes en los apoyos", #hay(t["Gráfica"], "graf").cortes, 0)

  -- kN y N: mismas ordenadas, otras etiquetas
  local tn = documento("portico N", m, res, UN)
  igual("N: misma tabla", texto(tn["Ordenadas"]), texto(t["Ordenadas"]))
  cierto("N: etiqueta", texto(tn["Uso"]):find("N·m", 1, true))
  cierto("kN: etiqueta", texto(t["Uso"]):find("kN·m", 1, true))
  cierto("N: la carga es 1 N", texto(tn["Qué se busca"]):find("1 N hacia abajo", 1, true))
end

do -- las cargas, la temperatura y los asentamientos del modelo no cambian la linea
  local m = casos.resortes
  local limpio = ED.copiar(m)
  limpio.nodos[3].carga, limpio.nodos[3].apoyo = nil, { uy = true }
  for _, b in ipairs(limpio.barras) do b.cargas = {} end
  local a = documento("con cargas", m, resolver("con cargas", m), U1)
  local b = documento("sin cargas", limpio, resolver("sin cargas", limpio), U1)
  igual("cargas del modelo no entran", texto(a["Ordenadas"]), texto(b["Ordenadas"]))
  local c = documento("continua cortes", casos["tres vanos"], resolver("tv", casos["tres vanos"]), U1)
  igual("cortes en los 4 apoyos", #hay(c["Gráfica"], "graf").cortes, 4)
end

do -- no aplica
  local m = modelo({ { 0, 0, EMP }, { 0, 4 } }, { { 1, 2 } })
  local si, por = R.aplica(m, resolver("poste", m))
  cierto("sin horizontales no aplica", si == false and por ~= nil)
  igual("sin opciones", #R.opciones(m, S.resolver(m)), 0)
  cierto("sin res no aplica", R.aplica(casos.simple, nil) == false)
end

print(string.format("== test_influencia: %d comprobaciones, %d fallo(s)", total, fallos))
os.exit(fallos == 0 and 0 or 1)
