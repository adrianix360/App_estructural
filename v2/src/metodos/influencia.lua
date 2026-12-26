-- metodos/influencia.lua: lineas de influencia (docs/memoria.md §1, §2, §5, §23 y §24).
-- Carga unitaria hacia abajo que recorre una cadena de barras horizontales. Con UNA solucion
-- K·z = c (c: coeficientes de la respuesta respecto a los desplazamientos), la ordenada es
--   r(a) = r0(a) - Σ z_local·fc(a)
-- fc = empotramiento condensado de la carga unitaria en la barra cargada; r0 = parte de la respuesta
-- con d = 0. Polinomio de grado <= 3 en cada barra (partido en la seccion).
local LG = require("core.largo")
local S = require("core.solver")
local Elem = require("core.elemento")
local E = require("core.esfuerzos")
local P = require("core.poly")
local LA = require("core.linalg")
local F = require("metodos.fuerzas")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"

local Fb = F.base
local num, limpio = Fb.num, Fb.limpio
local add, H, Pf, Ec, Tab = Fb.add, Fb.H, Fb.Pf, Fb.Ec, Fb.Tab

local abs, max, min = math.abs, math.max, math.min
local concat, sort = table.concat, table.sort

local R = { id = "influencia", nombre = "Líneas de influencia" }
R.cortante = true

local NGDL = { "u", "v", "θ" }
local APO = { { "ux", "kx", "Rx", "rx" }, { "uy", "ky", "Ry", "ry" }, { "rz", "kr", "M", "mz" } }

---------------------------------------------------------------------- caminos
local function horizontal(modelo, e)
  local b = modelo.barras[e]
  local a, c = modelo.nodos[b.ni], modelo.nodos[b.nj]
  local dx, dy = c.x - a.x, c.y - a.y
  return abs(dy) <= 1e-7 * abs(dx) and abs(dx) > 1e-9
end

-- Cadenas de barras horizontales unidas, la mas larga primero (a igualdad, la mas baja).
-- { {barras (de izquierda a derecha), nodos, x0, x1, y, L} }
local function caminos(modelo)
  local nod = modelo.nodos
  local de = {} -- nodo -> barras horizontales
  local hor = {}
  for e, b in ipairs(modelo.barras) do
    if horizontal(modelo, e) then
      hor[#hor + 1] = e
      for _, n in ipairs({ b.ni, b.nj }) do
        de[n] = de[n] or {}
        de[n][#de[n] + 1] = e
      end
    end
  end
  local visto, out = {}, {}
  for _, e0 in ipairs(hor) do
    if not visto[e0] then
      visto[e0] = true
      local c, pila, ns = { barras = {}, L = 0 }, { e0 }, {}
      while #pila > 0 do
        local e = table.remove(pila)
        local b = modelo.barras[e]
        c.barras[#c.barras + 1] = e
        c.L = c.L + abs(nod[b.nj].x - nod[b.ni].x)
        for _, n in ipairs({ b.ni, b.nj }) do
          ns[n] = true
          for _, k in ipairs(de[n]) do
            if not visto[k] then visto[k] = true; pila[#pila + 1] = k end
          end
        end
      end
      local function izq(k)
        local b = modelo.barras[k]
        return min(nod[b.ni].x, nod[b.nj].x)
      end
      sort(c.barras, function(i, j)
        if izq(i) ~= izq(j) then return izq(i) < izq(j) end
        return i < j
      end)
      c.nodos = {}
      for n = 1, #nod do
        if ns[n] then
          c.nodos[#c.nodos + 1] = n
          c.x0 = min(c.x0 or nod[n].x, nod[n].x)
          c.x1 = max(c.x1 or nod[n].x, nod[n].x)
        end
      end
      c.y = nod[modelo.barras[e0].ni].y
      out[#out + 1] = c
    end
  end
  sort(out, function(a, b)
    if abs(a.L - b.L) > 1e-7 * max(a.L, b.L) then return a.L > b.L end
    if a.y ~= b.y then return a.y < b.y end
    return a.barras[1] < b.barras[1]
  end)
  return out
end

local function es_cercha(modelo)
  for _, b in ipairs(modelo.barras) do
    if not (b.tipo == "cercha" or (b.rot_i and b.rot_j)) then return false end
  end
  return true
end

---------------------------------------------------------------------- respuestas
local function respuestas(modelo, cercha)
  local t = {}
  for i, n in ipairs(modelo.nodos) do
    local ap = n.apoyo
    if ap then
      for k = 1, 3 do
        local d = APO[k]
        if ap[d[1]] or (ap[d[2]] or 0) > 0 then
          t[#t + 1] = { tipo = "R", nodo = i, k = k, etq = d[3] .. " de nodo " .. i }
        end
      end
    end
  end
  if cercha then
    for e = 1, #modelo.barras do t[#t + 1] = { tipo = "N", barra = e, etq = "N de barra " .. e } end
  else
    for _, s in ipairs({ "N", "V", "M" }) do
      t[#t + 1] = { tipo = s, sec = true, etq = s .. " en la sección" }
    end
  end
  return t
end

-- Lo vigente segun op (lo que no sirve pasa a automatico, con aviso)
local function elegir(modelo, res, op)
  local X = { avisos = {}, cercha = es_cercha(modelo), caminos = caminos(modelo) }
  local function uno(id, n, nombre)
    local s = op and op[id]
    if not s or #s == 0 then return nil end
    if #s == 1 and s[1] >= 1 and s[1] <= n and s[1] % 1 == 0 then return s[1] end
    X.avisos[#X.avisos + 1] = nombre .. ": la elección no sirve. Se usa la automática."
  end
  X.ic = uno("camino", #X.caminos, "Camino") or 1
  X.camino = X.caminos[X.ic]
  X.resp = respuestas(modelo, X.cercha)

  local ir = uno("respuesta", #X.resp, "Respuesta")
  if not ir then
    if X.cercha then -- la barra con mayor |N| bajo las cargas del modelo
      local mejor = -1
      for i, r in ipairs(X.resp) do
        if r.tipo == "N" then
          local v = abs(res.barras[r.barra].fl[4])
          if v > mejor * (1 + 1e-9) + 1e-12 then mejor, ir = v, i end
        end
      end
    else
      ir = #X.resp
    end
  end
  X.ir, X.r = ir, X.resp[ir]

  if X.r.sec then
    X.barra = uno("barra", #modelo.barras, "Barra") or X.camino.barras[1]
  else
    X.barra = X.r.barra
  end
  if X.r.sec then
    local b = modelo.barras[X.barra]
    local a, c = modelo.nodos[b.ni], modelo.nodos[b.nj]
    local L = math.sqrt((c.x - a.x) ^ 2 + (c.y - a.y) ^ 2)
    X.L, X.x = L, L / 2
    local s = op and op.x
    if s and #s > 0 then
      local v = s[1]
      if #s == 1 and type(v) == "number" and v >= -1e-9 * L and v <= L * (1 + 1e-9) then
        X.x = max(0, min(L, v))
      else
        X.avisos[#X.avisos + 1] = "x está fuera de la barra. Se usa x = L/2."
      end
    end
  end
  return X
end

function R.aplica(modelo, res)
  if not res or not res.d then return false, "Primero hay que poder resolver la estructura." end
  if #caminos(modelo) == 0 then
    return false, "No hay barras horizontales que recorrer."
  end
  return true
end

local function lista_barras(l)
  local t = {}
  for i, e in ipairs(l) do t[i] = tostring(e) end
  return concat(t, ", ")
end

function R.opciones(modelo, res, op)
  if not R.aplica(modelo, res) then return {} end
  local X = elegir(modelo, res, op)
  local t = {}
  if #X.caminos > 1 then
    local items = {}
    for i, c in ipairs(X.caminos) do
      items[i] = (#c.barras == 1 and "Barra " or "Barras ") .. lista_barras(c.barras) .. " (y = " .. num(c.y) .. ")"
    end
    t[#t + 1] = { id = "camino", titulo = "Camino de la carga", items = items, n = 1, sel = { X.ic } }
  end
  local items = {}
  for i, r in ipairs(X.resp) do items[i] = r.etq end
  t[#t + 1] = { id = "respuesta", titulo = "Respuesta", items = items, n = 1, sel = { X.ir } }
  if X.r.sec then
    local it = {}
    for e, b in ipairs(modelo.barras) do it[e] = "Barra " .. e .. " (" .. b.ni .. "-" .. b.nj .. ")" end
    t[#t + 1] = { id = "barra", titulo = "Barra de la sección", items = it, n = 1, sel = { X.barra } }
    t[#t + 1] = { id = "x", titulo = "x en la sección", tipo = "num", valor = X.x, unidad = LG.u, min = 0, max = X.L }
  end
  return t
end

---------------------------------------------------------------------- calculo
-- Empotramiento condensado de la carga unitaria (hacia abajo) en x = a de la barra e
local function fc_unit(C, e, a)
  local el = C.el[e]
  local b = C.modelo.barras[e]
  local f0 = Elem.empotramiento({ E = b.E, A = b.A, I = b.I, GAs = b.GAs,
    cargas = { { t = "P", a = a, p = -1 } } }, el.L, el.c, el.s)
  local _, fc = Elem.condensar(el.k, f0, el.ri, el.rj)
  return fc
end

-- Ordenada con la carga en x = a de la barra e (del camino). izq: la carga esta a la izquierda
-- de la seccion (a <= x); solo importa en la barra de la seccion.
local function ordenada(C, e, a, izq)
  local r = C.r
  local el = C.el[e]
  local fc = fc_unit(C, e, a)
  local v = 0
  for k = 1, 6 do v = v - el.z[k] * fc[k] end
  if r.tipo == "R" then
    if not r.resorte then
      local fg = Elem.a_global(fc, el.c, el.s)
      local b = C.modelo.barras[e]
      if b.ni == r.nodo then v = v + fg[r.k] end
      if b.nj == r.nodo then v = v + fg[r.k + 3] end
    end
  elseif e == C.barra then
    for k = 1, 6 do v = v + C.h[k] * fc[k] end
    if izq then
      if r.tipo == "N" then v = v + el.s -- -(carga axial local) = -(-sen)
      elseif r.tipo == "V" then v = v - el.c
      elseif r.tipo == "M" then v = v - el.c * (C.x - a) end
    end
  end
  return v
end

local function calcular(modelo, res, u, op)
  local C = elegir(modelo, res, op)
  C.modelo, C.res, C.u = modelo, res, u
  local r = C.r
  local sis = assert(S.sistema(modelo))
  C.sis = sis
  local el = {}
  for e, b in ipairs(modelo.barras) do
    local g = sis.geo[e]
    local Em, Am, Im = Elem.props(b, g.L)
    local k = Elem.rigidez(Em, Am, Im, g.L, Elem.phi(b, g.L))
    local kc = Elem.condensar(k, { 0, 0, 0, 0, 0, 0 }, g.ri, g.rj)
    el[e] = { L = g.L, c = g.c, s = g.s, ri = g.ri, rj = g.rj, k = k, kc = kc,
      g = { 3 * b.ni - 2, 3 * b.ni - 1, 3 * b.ni, 3 * b.nj - 2, 3 * b.nj - 1, 3 * b.nj } }
  end
  C.el = el

  local cz = {}
  for f = 1, sis.nf do cz[f] = 0 end
  local function suma(e, col) -- suma el vector global col (6) de la barra e a c
    for a = 1, 6 do
      local f = sis.libre[el[e].g[a]]
      if f > 0 then cz[f] = cz[f] + col[a] end
    end
  end
  if r.tipo == "R" then
    local g = 3 * (r.nodo - 1) + r.k
    if sis.tg[g] == 1 then
      r.resorte = sis.kres[g]
      cz[sis.libre[g]] = -r.resorte
    else
      for e, b in ipairs(modelo.barras) do
        local kg = Elem.transformar(el[e].kc, { 0, 0, 0, 0, 0, 0 }, el[e].c, el[e].s)
        if b.ni == r.nodo then suma(e, kg[r.k]) end
        if b.nj == r.nodo then suma(e, kg[r.k + 3]) end
      end
    end
  else
    -- respuesta = h·fl (+ termino de la carga)
    local h = { 0, 0, 0, 0, 0, 0 }
    local x = r.sec and C.x or el[C.barra].L / 2
    C.x = x
    if r.tipo == "N" then h[1] = -1
    elseif r.tipo == "V" then h[2] = 1
    else h[2], h[3] = x, -1 end
    C.h = h
    local kc, l = el[C.barra].kc, {}
    for a = 1, 6 do
      local v = 0
      for k = 1, 6 do v = v + kc[a][k] * h[k] end
      l[a] = v
    end
    suma(C.barra, Elem.a_global(l, el[C.barra].c, el[C.barra].s))
  end
  local cmax = 0
  for f = 1, sis.nf do cmax = max(cmax, abs(cz[f])) end
  for f = 1, sis.nf do cz[f] = limpio(cz[f], cmax) end
  C.cz = cz
  local z = {}
  if sis.nf > 0 then z = assert(LA.solve(sis.K, cz, sis.nf), "K singular") end
  C.z = z
  for e = 1, #modelo.barras do
    local zg = {}
    for a = 1, 6 do
      local f = sis.libre[el[e].g[a]]
      zg[a] = f > 0 and z[f] or 0
    end
    el[e].z = Elem.a_local(zg, el[e].c, el[e].s)
  end

  -- unidades de la ordenada (por cada unidad de carga)
  C.momento = r.tipo == "M" or (r.tipo == "R" and r.k == 3)
  C.uo = C.momento and LG.u or ""
  C.uresp = C.momento and u.uM or u.uF
  C.esc = C.momento and max(1, C.camino.L) or 1

  -- tramos del camino
  local X0 = C.camino.x0
  C.tramos = {}
  C.salto = r.tipo == "V" or r.tipo == "N"
  for _, e in ipairs(C.camino.barras) do
    local g = el[e]
    local b = modelo.barras[e]
    local xi = modelo.nodos[b.ni].x - X0
    local partes = { { 0, g.L, false } }
    if r.sec and e == C.barra then
      partes = {}
      if C.x > 1e-9 * g.L then partes[#partes + 1] = { 0, C.x, true } end
      if C.x < g.L * (1 - 1e-9) then partes[#partes + 1] = { C.x, g.L, false } end
    end
    local lista = {}
    for _, q in ipairs(partes) do
      local a0, a1, izq = q[1], q[2], q[3]
      local A, v = {}, {}
      for i = 1, 4 do
        local a = a0 + (a1 - a0) * (i - 1) / 3
        A[i] = { 1, a, a * a, a * a * a }
        v[i] = ordenada(C, e, a, izq)
      end
      local p = assert(LA.solve(A, v, 4))
      for i = 1, 4 do
        if abs(p[i]) * max(1, g.L) ^ (i - 1) <= 1e-9 * C.esc then p[i] = 0 end
      end
      lista[#lista + 1] = { e = e, a0 = a0, a1 = a1, izq = izq, p = P.trim(p), xi = xi, c = g.c }
    end
    if g.c < 0 then -- barra al reves: de izquierda a derecha en X
      for i = #lista, 1, -1 do C.tramos[#C.tramos + 1] = lista[i] end
    else
      for i = 1, #lista do C.tramos[#C.tramos + 1] = lista[i] end
    end
  end
  return C
end

local function X_de(t, a) return t.xi + t.c * a end
local function val(C, t, a) return limpio(P.eval(t.p, a), C.esc) end

-- Extremos, areas y ceros de la linea
local function analizar(C)
  if C.an then return C.an end
  local A = { pos = 0, neg = 0, zpos = {}, zneg = {} }
  local function candidato(t, a)
    local v = val(C, t, a)
    local c = { v = v, t = t, a = a, X = X_de(t, a) }
    if not A.max or v > A.max.v + 1e-9 * C.esc then A.max = c end
    if not A.min or v < A.min.v - 1e-9 * C.esc then A.min = c end
  end
  local function zona(z, x0, x1)
    local u = z[#z]
    if u and abs(u[2] - x0) <= 1e-7 then u[2] = x1 else z[#z + 1] = { x0, x1 } end
  end
  for _, t in ipairs(C.tramos) do
    candidato(t, t.a0)
    if #t.p > 2 then
      for _, a in ipairs(P.roots_in(P.deriv(t.p), t.a0, t.a1)) do candidato(t, a) end
    end
    candidato(t, t.a1)
    local cortes = { t.a0 }
    for _, a in ipairs(P.roots_in(t.p, t.a0, t.a1)) do
      if a > cortes[#cortes] + 1e-7 * C.el[t.e].L and a < t.a1 - 1e-7 * C.el[t.e].L then cortes[#cortes + 1] = a end
    end
    cortes[#cortes + 1] = t.a1
    local I = P.integ(t.p, 0)
    local i0, i1, paso = 1, #cortes - 1, 1
    if t.c < 0 then i0, i1, paso = i1, i0, -1 end
    for i = i0, i1, paso do
      local s0, s1 = cortes[i], cortes[i + 1]
      local area = P.eval(I, s1) - P.eval(I, s0)
      local xa, xb = X_de(t, s0), X_de(t, s1)
      if xa > xb then xa, xb = xb, xa end
      local medio = area / (s1 - s0)
      if medio > 1e-9 * C.esc then A.pos = A.pos + area; zona(A.zpos, xa, xb)
      elseif medio < -1e-9 * C.esc then A.neg = A.neg + area; zona(A.zneg, xa, xb) end
    end
  end
  C.an = A
  return A
end
R.base = { calcular = calcular, ordenada = ordenada, analizar = analizar }

---------------------------------------------------------------------- texto
local function nom_barra(C, e)
  local b = C.modelo.barras[e]
  return "Barra " .. e .. " (" .. b.ni .. "-" .. b.nj .. ")"
end

local function nombre_resp(C)
  local r = C.r
  if r.tipo == "R" then return r.etq end
  if r.sec then return r.tipo .. " en x = " .. num(C.x) .. " " .. LG.u .. ", barra " .. C.barra end
  return r.etq
end

local function conu(v, uni)
  if uni == "" then return num(v) end
  return num(v) .. " " .. uni
end

local function cap_que(C)
  local B, r = {}, C.r
  for _, s in ipairs(C.avisos) do add(B, "mal", s) end
  H(B, "Camino de la carga")
  Pf(B, "Una carga de 1 " .. C.u.uF .. " hacia abajo recorre las barras "
    .. lista_barras(C.camino.barras) .. ".")
  Ec(B, "X va de 0 a " .. num(C.camino.x1 - C.camino.x0) .. " " .. LG.u .. " desde el extremo izquierdo")
  Pf(B, "s se mide en cada barra desde su nodo i.")
  if #C.caminos > 1 then Pf(B, "Hay " .. #C.caminos .. " caminos: se elige en Opciones (o).") end
  if C.cercha then
    Pf(B, "Cercha: entre nudos la carga se reparte a ellos como en una viga simple.")
  end
  H(B, "Respuesta")
  Pf(B, "Se busca " .. nombre_resp(C) .. ".")
  if r.tipo == "R" then
    Pf(B, "Positiva: " .. ({ "a la derecha", "hacia arriba", "antihoraria" })[r.k] .. ".")
    if r.resorte then Pf(B, "Es un resorte: R = −k·d.") end
  elseif r.tipo == "N" then
    Pf(B, "Positiva: tracción.")
  elseif r.tipo == "V" then
    Pf(B, "Positivo: como en el diagrama de cortante de la app.")
  else
    local el = C.el[C.barra]
    if abs(el.s) < 1e-7 then
      Pf(B, "Positivo: tracciona la cara de " .. (el.c > 0 and "abajo" or "arriba (barra dibujada al revés)") .. ".")
    else
      Pf(B, "Positivo: tracciona la cara −y local de la barra.")
    end
  end
  Pf(B, "Las cargas del modelo, la temperatura y los asentamientos no entran en la línea de influencia.")
  return B
end

local function cap_principio(C)
  local B, r, sis = {}, C.r, C.sis
  H(B, "Müller-Breslau")
  Pf(B, "La línea de influencia es la forma que toma el camino al imponer una dislocación unitaria en lo que se busca.")
  if r.tipo == "R" then
    Pf(B, r.k == 3 and "Se suelta el giro del apoyo y se gira 1 rad en el sentido de M."
      or "Se suelta el apoyo y se mueve 1 " .. LG.u .. " en el sentido de la reacción.")
  elseif r.tipo == "N" then
    Pf(B, "Se libera N en la sección y se separan sus caras 1 " .. LG.u .. " a lo largo de la barra.")
  elseif r.tipo == "V" then
    Pf(B, "Se libera V en la sección y una cara desliza 1 " .. LG.u .. " respecto a la otra, sin girar.")
  else
    Pf(B, "Se pone una rótula en la sección y sus caras giran 1 rad entre sí.")
  end
  H(B, "Cálculo con una sola solución")
  Ec(B, "respuesta = R0(s) + zᵀ·F(s)")
  Ec(B, "K·z = c")
  Pf(B, "c: coeficientes de la respuesta respecto a los desplazamientos libres. F(s): cargas nodales "
    .. "equivalentes de la carga unitaria. R0: la respuesta con los nodos fijos.")
  if sis.nf == 0 then
    Pf(B, "No hay desplazamientos libres: la línea es solo R0(s).")
    return B
  end
  Pf(B, "z son los desplazamientos que deja la dislocación (con signo contrario).")
  local filas = {}
  for i = 1, sis.nn do
    for k = 1, 3 do
      local f = sis.libre[3 * (i - 1) + k]
      if f > 0 then
        filas[#filas + 1] = { NGDL[k] .. i, num(C.cz[f]), num(limpio(C.z[f], 1e-3)) }
      end
    end
  end
  Tab(B, { "GDL", "c", "z" }, filas)
  Pf(B, "Unidades internas: kN, " .. LG.u .. ", rad.")
  return B
end

local function cap_ordenadas(C)
  local B = {}
  Pf(B, "η = valor de " .. C.r.etq .. " con la carga unitaria en s"
    .. (C.momento and ", en " .. LG.u .. "." or " (sin unidades)."))
  local hay_cubico = false
  for _, t in ipairs(C.tramos) do hay_cubico = hay_cubico or #t.p > 2 end
  Pf(B, hay_cubico and "En cada tramo es un polinomio cúbico o menor."
    or "En cada tramo es una recta.")
  for _, e in ipairs(C.camino.barras) do
    local L = C.el[e].L
    H(B, nom_barra(C, e))
    local lista = {}
    for _, t in ipairs(C.tramos) do
      if t.e == e then lista[#lista + 1] = t end
    end
    sort(lista, function(a, b) return a.a0 < b.a0 end)
    for _, t in ipairs(lista) do
      local txt = P.tostring_sig(t.p, "s", 4, false, L):gsub("([%ds])([%+%-])", "%1 %2 ")
      if #t.p == 0 or (#t.p == 1 and t.p[1] == 0) then txt = "0" end
      Ec(B, "s de " .. num(t.a0) .. " a " .. num(t.a1) .. ":  η = " .. txt)
    end
    local filas = {}
    local function fila(a, t, marca)
      filas[#filas + 1] = { num(a) .. (marca or ""), num(limpio(X_de(t, a), C.camino.L)), num(val(C, t, a)) }
    end
    local corte = #lista == 2 and lista[1].a1 or nil
    local puesto = false
    local function seccion()
      fila(corte, lista[1], " izq")
      fila(corte, lista[2], " der")
      puesto = true
    end
    for i = 0, 10 do
      local a = L * i / 10
      if corte and not puesto and a >= corte - 1e-9 * L then seccion() end
      if not (corte and abs(a - corte) <= 1e-9 * L) then
        local t = lista[1]
        if corte and a > corte then t = lista[2] end
        fila(a, t)
      end
    end
    Tab(B, { "s [" .. LG.u .. "]", "X [" .. LG.u .. "]", "η" }, filas)
  end
  return B
end

local function cap_grafica(C)
  local B, A = {}, analizar(C)
  local xs, ys = {}, {}
  local function punto(t, a)
    xs[#xs + 1], ys[#ys + 1] = X_de(t, a), val(C, t, a)
  end
  for _, t in ipairs(C.tramos) do
    local n = #t.p > 2 and 16 or 1
    local a0, a1 = t.a0, t.a1
    if t.c < 0 then a0, a1 = a1, a0 end
    for i = 0, n do punto(t, a0 + (a1 - a0) * i / n) end
  end
  local cortes = {}
  for _, n in ipairs(C.camino.nodos) do
    local nd = C.modelo.nodos[n]
    if nd.apoyo then cortes[#cortes + 1] = nd.x - C.camino.x0 end
  end
  local marcas = {}
  if A.max.v > 0 then marcas[#marcas + 1] = { A.max.X, A.max.v, num(A.max.v) } end
  if A.min.v < 0 then marcas[#marcas + 1] = { A.min.X, A.min.v, num(A.min.v) } end
  Pf(B, nombre_resp(C) .. ".")
  B[#B + 1] = { t = "graf", s = "η" .. (C.momento and " [" .. LG.u .. "]" or "") .. " contra X [" .. LG.u .. "]", x = xs, y = ys, ux = LG.u,
    uy = C.uo, marcas = marcas, cortes = cortes }
  Ec(B, "máximo = " .. conu(A.max.v, C.uo) .. " en X = " .. num(A.max.X) .. " " .. LG.u)
  Ec(B, "mínimo = " .. conu(A.min.v, C.uo) .. " en X = " .. num(A.min.X) .. " " .. LG.u)
  Pf(B, "Las líneas verticales son los apoyos del camino.")
  return B
end

local function zonas(z)
  if #z == 0 then return "ninguna" end
  local t = {}
  for i, q in ipairs(z) do t[i] = "X de " .. num(q[1]) .. " a " .. num(q[2]) end
  return concat(t, "; ") .. " " .. LG.u
end

local function cap_uso(C)
  local B, A, u = {}, analizar(C), C.u
  H(B, "Carga puntual de 1 " .. u.uF)
  Ec(B, "máximo: " .. conu(A.max.v, C.uresp) .. " en X = " .. num(A.max.X) .. " " .. LG.u)
  Ec(B, "mínimo: " .. conu(A.min.v, C.uresp) .. " en X = " .. num(A.min.X) .. " " .. LG.u)
  Pf(B, "Con una carga P se multiplica por P. Con varias: Σ Pi·ηi.")
  H(B, "Carga repartida: áreas")
  local ua = C.momento and LG.u .. "²" or LG.u
  Ec(B, "A+ = " .. num(A.pos) .. " " .. ua)
  Ec(B, "A− = " .. num(A.neg) .. " " .. ua)
  Ec(B, "A = A+ + A− = " .. num(limpio(A.pos + A.neg, C.esc * C.camino.L)) .. " " .. ua)
  Pf(B, "Respuesta = w·(área bajo la zona cargada). Con w = 1 " .. u.uF .. "/" .. LG.u .. ":")
  Ec(B, "mayor: " .. num(A.pos) .. " " .. C.uresp)
  Ec(B, "menor: " .. num(A.neg) .. " " .. C.uresp)
  H(B, "Dónde poner la carga repartida")
  Pf(B, "Para el mayor valor: " .. zonas(A.zpos) .. ".")
  Pf(B, "Para el menor valor: " .. zonas(A.zneg) .. ".")
  return B
end

---------------------------------------------------------------------- comprobacion
-- Respuesta con la carga unitaria en x = a de la barra e, resolviendo la estructura completa
local function resolver_con(C, e, a)
  local m = { ver = C.modelo.ver, nodos = {}, barras = {} }
  for i, n in ipairs(C.modelo.nodos) do
    local ap
    if n.apoyo then
      ap = {}
      for k, v in pairs(n.apoyo) do ap[k] = v end
      ap.dx, ap.dy, ap.drz = nil, nil, nil
    end
    m.nodos[i] = { x = n.x, y = n.y, apoyo = ap }
  end
  for k, b in ipairs(C.modelo.barras) do
    local t = {}
    for c, v in pairs(b) do t[c] = v end
    t.cargas = k == e and { { t = "P", a = a, p = -1 } } or {}
    m.barras[k] = t
  end
  local res = assert(S.resolver(m))
  local r = C.r
  if r.tipo == "R" then return res.reac[r.nodo][APO[r.k][4]] end
  local N, V, M = E.eval(res, C.barra, C.x)
  if r.tipo == "N" then return N end
  if r.tipo == "V" then return V end
  return M
end

local function cap_comprob(C)
  local B, A = {}, analizar(C)
  Pf(B, "Se pone la carga unitaria en 4 puntos y se resuelve la estructura completa.")
  local puntos = { { A.max.t, A.max.a, "máximo" }, { A.min.t, A.min.a, "mínimo" } }
  local n = #C.tramos
  local t1, t2 = C.tramos[1], C.tramos[n]
  puntos[3] = { t1, t1.a0 + 0.3 * (t1.a1 - t1.a0), "otro" }
  puntos[4] = { t2, t2.a0 + 0.65 * (t2.a1 - t2.a0), "otro" }
  local filas, bien = {}, true
  for _, q in ipairs(puntos) do
    local t, a = q[1], q[2]
    local L = C.el[t.e].L
    -- en la seccion, apenas hacia el lado del tramo
    if C.r.sec and t.e == C.barra and abs(a - C.x) <= 1e-9 * L then
      a = t.izq and a - 1e-7 * L or a + 1e-7 * L
    end
    local v, w = val(C, t, a), resolver_con(C, t.e, a)
    if abs(v - w) > 1e-5 * max(C.esc, abs(v)) then bien = false end
    filas[#filas + 1] = { q[3], num(limpio(X_de(t, a), C.camino.L)), num(v), num(limpio(w, C.esc)) }
  end
  Tab(B, { "Punto", "X [" .. LG.u .. "]", "línea", "completa" }, filas)
  add(B, bien and "ok" or "mal", bien and "La línea coincide con la solución completa."
    or "La línea NO coincide con la solución completa.")
  return B
end

---------------------------------------------------------------------- API
function R.generar(modelo, res, u, op)
  local C
  local function ctx()
    if not C then C = calcular(modelo, res, u, op) end
    return C
  end
  local caps = {}
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(ctx()) end }
  end
  caps[1] = { titulo = "Datos", bloques = function()
    return Rig.generar(modelo, res, u).caps[1].bloques()
  end }
  cap("Qué se busca", cap_que)
  cap("Principio y dislocación", cap_principio)
  cap("Ordenadas", cap_ordenadas)
  cap("Gráfica", cap_grafica)
  cap("Uso", cap_uso)
  cap("Comprobación", cap_comprob)

  local doc = { metodo = R.nombre, caps = caps }
  -- K·z = c (boton CAS)
  doc.sistema = function()
    local c = ctx()
    local sis, etq, clase = c.sis, {}, {}
    for f = 1, sis.nf do
      local g = sis.inv[f]
      local i = math.floor((g - 1) / 3) + 1
      local k = g - 3 * (i - 1)
      etq[f], clase[f] = NGDL[k] .. i, k == 3 and 2 or 1
    end
    return { A = sis.K, b = c.cz, x = c.z, etq = etq, clase = clase, nombre = "K·z = c",
      incognitas = "GDL libres", vacio = "grados de libertad libres" }
  end
  return doc
end

return R
