-- metodos/ritter.lua: metodo de las secciones (Ritter) en cerchas (docs/memoria.md §1, §2, §5, §16 y §17).
-- Base: metodos/cercha.lua. N de la barra buscada sale de UNA ecuacion de la parte aislada; res solo
-- sirve para comparar. El equilibrio de nudos se usa para elegir la barra automatica, para las
-- reacciones si r > 3 y para las barras del corte que no salen con una sola ecuacion.
local LG = require("core.largo")
local C = require("metodos.cercha")
local F = require("metodos.fuerzas")

local Fb = F.base
local num, limpio, par = Fb.num, Fb.limpio, Fb.par
local add, H, Pf, Ec, Tab = Fb.add, Fb.H, Fb.Pf, Fb.Ec, Fb.Tab

local abs, max, sqrt = math.abs, math.max, math.sqrt
local concat, sort = table.concat, table.sort

local R = { id = "ritter", nombre = "Secciones (Ritter)" }
R.cortante = "nulo"

local MAX_CORTES = 8
local TOL = 1e-7 -- rango de las rectas de accion

R.aplica = C.aplica

---------------------------------------------------------------------- geometria
-- direccion de la barra e saliendo de su extremo n, y el otro extremo
local function sale(cer, e, n)
  local b = cer.barras[e]
  if b.ni == n then return b.c, b.s, b.nj end
  return -b.c, -b.s, b.ni
end

local function geometria(cer)
  local gx, gy, tam = 0, 0, 0
  for _, n in ipairs(cer.nodos) do gx, gy = gx + n.x, gy + n.y end
  gx, gy = gx / #cer.nodos, gy / #cer.nodos
  for _, n in ipairs(cer.nodos) do tam = max(tam, abs(n.x - gx), abs(n.y - gy)) end
  return gx, gy, tam > 0 and tam or 1
end

-- recta de accion de la barra como (Fx, Fy, M/tam)
local function recta(cer, e, gx, gy, tam)
  local b = cer.barras[e]
  local n = cer.nodos[b.ni]
  return { b.c, b.s, ((n.x - gx) * b.s - (n.y - gy) * b.c) / tam }
end

-- agrega v a la base ortonormal; true si era independiente
local function ampliar(base, v)
  local w = { v[1], v[2], v[3] }
  for _, q in ipairs(base) do
    local p = w[1] * q[1] + w[2] * q[2] + w[3] * q[3]
    for k = 1, 3 do w[k] = w[k] - p * q[k] end
  end
  local m = sqrt(w[1] ^ 2 + w[2] ^ 2 + w[3] ^ 2)
  if m <= TOL then return false end
  base[#base + 1] = { w[1] / m, w[2] / m, w[3] / m }
  return true
end

-- rango de las otras barras cortadas, si la barra e es independiente de ellas; si no, nil
local function separable(cer, lista, e)
  local gx, gy, tam = geometria(cer)
  local base = {}
  for _, k in ipairs(lista) do
    if k ~= e then ampliar(base, recta(cer, k, gx, gy, tam)) end
  end
  local rango = #base
  if not ampliar(base, recta(cer, e, gx, gy, tam)) then return nil end
  return rango
end

---------------------------------------------------------------------- cortes
local function conexo(cer, lado, val)
  local inicio, total = nil, 0
  for n = 1, #cer.nodos do
    if lado[n] == val then inicio, total = inicio or n, total + 1 end
  end
  local visto, pila, k = { [inicio] = true }, { inicio }, 1
  while #pila > 0 do
    local n = table.remove(pila)
    for _, b in ipairs(cer.barras) do
      local o = b.ni == n and b.nj or (b.nj == n and b.ni) or nil
      if o and lado[o] == val and not visto[o] then
        visto[o] = true
        pila[#pila + 1], k = o, k + 1
      end
    end
  end
  return k == total
end

-- fuerzas exteriores (cargas y reacciones) de cada lado
local function cuenta(cer, lado, val)
  local f, n = 0, 0
  for i, nd in ipairs(cer.nodos) do
    if lado[i] == val then
      n = n + 1
      if nd.px ~= 0 or nd.py ~= 0 then f = f + 1 end
    end
  end
  for _, ap in ipairs(cer.apoyos) do
    if lado[ap.nodo] == val then f = f + 1 end
  end
  return f, n
end

local function corte_de(cer, e, lado)
  local lista = {}
  for k, b in ipairs(cer.barras) do
    if lado[b.ni] ~= lado[b.nj] then lista[#lista + 1] = k end
  end
  if not separable(cer, lista, e) then return nil end
  -- lado aislado (true en lado): el de menos fuerzas; a igualdad, el de menos nudos
  local f1, n1 = cuenta(cer, lado, true)
  local f2, n2 = cuenta(cer, lado, false)
  local aisla = true
  if f2 < f1 or (f2 == f1 and n2 < n1) then aisla = false end
  local t = { barras = lista, en = {}, aislada = {}, resto = {} }
  for i = 1, #cer.nodos do
    t.en[i] = lado[i] == aisla
    local l = t.en[i] and t.aislada or t.resto
    l[#l + 1] = i
  end
  t.clase = #lista <= 3 and 1 or 2
  t.partido = (conexo(cer, lado, true) and conexo(cer, lado, false)) and 0 or 1
  t.punta = (n1 >= 2 and n2 >= 2) and 0 or 1
  t.fuerzas = math.min(f1, f2)
  return t
end

local function antes(a, b)
  for _, k in ipairs({ "clase", "partido", "punta" }) do
    if a[k] ~= b[k] then return a[k] < b[k] end
  end
  if #a.barras ~= #b.barras then return #a.barras < #b.barras end
  if a.fuerzas ~= b.fuerzas then return a.fuerzas < b.fuerzas end
  for i = 1, #a.barras do
    if a.barras[i] ~= b.barras[i] then return a.barras[i] < b.barras[i] end
  end
  return false
end

-- Rectas por 1/4, 1/2 y 3/4 de la barra, apenas a un lado u otro de cada nodo (hasta 8 cortes)
local function cortes(cer, e)
  local b = cer.barras[e]
  local a = cer.nodos[b.ni]
  local nn = #cer.nodos
  local l, visto = {}, {}
  for _, t in ipairs({ 0.5, 0.25, 0.75 }) do
    local px, py = a.x + t * b.L * b.c, a.y + t * b.L * b.s
    local vx, vy, r, libre = {}, {}, {}, true
    for m, nd in ipairs(cer.nodos) do
      vx[m], vy[m] = nd.x - px, nd.y - py
      r[m] = sqrt(vx[m] ^ 2 + vy[m] ^ 2)
      if r[m] <= 1e-9 * b.L then libre = false end
    end
    for n = 1, libre and nn or 0 do
      for giro = -1, 1, 2 do
        local lado, clave = {}, {}
        for m = 1, nn do
          local z = vx[n] * vy[m] - vy[n] * vx[m]
          if abs(z) <= 1e-9 * r[n] * r[m] then z = -giro * (vx[n] * vx[m] + vy[n] * vy[m]) end
          lado[m] = z > 0
        end
        for m = 1, nn do clave[m] = lado[m] == lado[b.ni] and "1" or "0" end
        clave = concat(clave)
        if not visto[clave] then
          visto[clave] = true
          if lado[b.ni] ~= lado[b.nj] then l[#l + 1] = corte_de(cer, e, lado) end
        end
      end
    end
  end
  sort(l, antes)
  for i = #l, MAX_CORTES + 1, -1 do l[i] = nil end
  return l
end

---------------------------------------------------------------------- eleccion
-- solucion completa por nudos (N sin la parte de carga de barra, y reacciones)
local function por_nudos(cer)
  local _, quedan, N, Rg = C.progresivo(cer)
  if #quedan > 0 then assert(C.restante(cer, N, Rg), "sistema de nudos singular") end
  return N, Rg
end

-- la de mayor |N| con un corte tipico (3 barras y al menos 2 nudos a cada lado: con uno solo es el
-- metodo de los nudos); si ninguna lo tiene, la de mayor |N| con cualquier corte
local function automatica(cer, N)
  local orden = {}
  for e = 1, #cer.barras do orden[e] = e end
  sort(orden, function(i, j)
    local a, b = abs(N[i]), abs(N[j])
    if abs(a - b) > 1e-9 * cer.esc then return a > b end
    return i < j
  end)
  local e1, l1
  for _, e in ipairs(orden) do
    local l = cortes(cer, e)
    local c = l[1]
    if c and #c.barras == 3 and c.partido + c.punta == 0 then return e, l, true end
    if c and not e1 then e1, l1 = e, l end
  end
  return e1 or orden[1], l1 or {}
end

local function elegir(cer, N, op)
  local X = { cer = cer }
  local sel = op and op.barra
  if sel and #sel > 0 then
    if #sel == 1 and cer.barras[sel[1]] then
      X.e = sel[1]
      X.cortes = cortes(cer, X.e)
    else
      X.aviso = "La barra elegida no existe. Se usa la automática."
    end
  end
  if not X.e then
    X.auto = true
    X.e, X.cortes, X.tipico = automatica(cer, N)
  end
  -- un corte que ya no existe (cambio la barra) pasa al automatico, sin aviso
  local c = op and op.corte
  X.k = (c and #c == 1 and X.cortes[c[1]]) and c[1] or 1
  X.corte = X.cortes[X.k]
  return X
end

local function lista_barras(cer, l)
  local t = {}
  for i, e in ipairs(l) do t[i] = tostring(cer.barras[e].id) end
  return (#l == 1 and "Barra " or "Barras ") .. concat(t, ", ")
end

function R.opciones(modelo, res, op)
  if not R.aplica(modelo, res) then return {} end
  local cer = C.preparar(modelo, res, { F = 1 })
  local X = elegir(cer, (por_nudos(cer)), op)
  local items = {}
  for e, b in ipairs(cer.barras) do items[e] = "Barra " .. b.id .. " (" .. b.ni .. "-" .. b.nj .. ")" end
  local t = { { id = "barra", titulo = "Barra buscada", items = items, n = 1, sel = { X.e } } }
  if #X.cortes > 0 then
    local ic = {}
    for k, c in ipairs(X.cortes) do ic[k] = lista_barras(cer, c.barras) end
    t[2] = { id = "corte", titulo = "Corte", items = ic, n = 1, sel = { X.k } }
  end
  return t
end

---------------------------------------------------------------------- ecuacion unica
-- Cargas y reacciones de los nudos con X.corte.en[n] == dentro
local function exteriores(X, dentro)
  local cer, t = X.cer, {}
  for i, nd in ipairs(cer.nodos) do
    if X.corte.en[i] == dentro and (nd.px ~= 0 or nd.py ~= 0) then
      t[#t + 1] = { nom = "P" .. i, nodo = i, fx = nd.px, fy = nd.py }
    end
  end
  for a, ap in ipairs(cer.apoyos) do
    if X.corte.en[ap.nodo] == dentro then
      t[#t + 1] = { nom = ap.sim, nodo = ap.nodo, fx = ap.dir == 1 and X.R[a] or 0,
        fy = ap.dir == 2 and X.R[a] or 0 }
    end
  end
  return t
end

local function nudo_en(cer, k)
  local b = cer.barras[k]
  return b, cer.nodos[b.ni]
end

-- Ecuacion de la parte aislada en la que de las barras cortadas solo entra e:
--   tipo "M": momentos respecto a (ox, oy);  tipo "F": fuerzas en la direccion (wx, wy)
--   coef·N + cte = 0
local function ecuacion(X, e)
  local cer, corte = X.cer, X.corte
  local rango = separable(cer, corte.barras, e)
  if not rango then return nil end
  local otras = {}
  for _, k in ipairs(corte.barras) do if k ~= e then otras[#otras + 1] = k end end
  local b = cer.barras[e]
  local nodo = corte.en[b.ni] and b.ni or b.nj
  local ux, uy = sale(cer, e, nodo)
  local q = { e = e, nodo = nodo, ux = ux, uy = uy, otras = otras, rango = rango }

  local function fuerza(wx, wy)
    if wy < -TOL or (abs(wy) <= TOL and wx < 0) then wx, wy = -wx, -wy end
    q.tipo, q.wx, q.wy = "F", limpio(wx, 1), limpio(wy, 1)
  end
  local function momento(ox, oy)
    local _, _, tam = geometria(cer)
    q.tipo, q.ox, q.oy = "M", limpio(ox, tam), limpio(oy, tam)
    for i, nd in ipairs(cer.nodos) do
      if abs(nd.x - ox) <= 1e-7 * tam and abs(nd.y - oy) <= 1e-7 * tam then
        q.centro, q.ox, q.oy = i, nd.x, nd.y
        break
      end
    end
  end

  if rango == 0 then
    q.tipo, q.wx, q.wy = "F", limpio(ux, 1), limpio(uy, 1)
  else
    local p, m, mejor = cer.barras[otras[1]], nil, TOL
    for i = 1, #otras do
      for j = i + 1, #otras do
        local a, c = cer.barras[otras[i]], cer.barras[otras[j]]
        local z = abs(a.c * c.s - a.s * c.c)
        if z > mejor then p, m, mejor = a, c, z end
      end
    end
    if m then -- concurrentes
      local A, B = cer.nodos[p.ni], cer.nodos[m.ni]
      local t = ((B.x - A.x) * m.s - (B.y - A.y) * m.c) / (p.c * m.s - p.s * m.c)
      momento(A.x + t * p.c, A.y + t * p.s)
    elseif abs(-p.s * ux + p.c * uy) > TOL then -- paralelas
      fuerza(-p.s, p.c)
    else -- una sola recta, paralela a la buscada: momentos en un punto suyo
      local _, A = nudo_en(cer, otras[1])
      momento(A.x, A.y)
    end
  end

  local function aporte(f)
    if q.tipo == "M" then
      local n = cer.nodos[f.nodo]
      return (n.x - q.ox) * f.fy - (n.y - q.oy) * f.fx
    end
    return q.wx * f.fx + q.wy * f.fy
  end
  local _, _, tam = geometria(cer)
  local esc = cer.esc * (q.tipo == "M" and tam or 1)
  q.coef = limpio(aporte({ nodo = nodo, fx = ux, fy = uy }), q.tipo == "M" and tam or 1)
  q.terminos, q.cte = {}, 0
  for _, f in ipairs(exteriores(X, true)) do
    local v = limpio(aporte(f), esc)
    q.terminos[#q.terminos + 1] = { f = f, v = v }
    q.cte = q.cte + v
  end
  q.cte = limpio(q.cte, 10 * esc)
  q.N = limpio(-q.cte / q.coef, cer.esc)
  return q
end

local function etiqueta(cer, e) return "N" .. cer.barras[e].id end

local function nombre_tc(cer, v)
  local t = C.tc(cer, v)
  return t == "T" and " (T)" or t == "C" and " (C)" or ""
end

local function escribir(B, X, q)
  local cer, u = X.cer, X.cer.u
  local f = u.F
  local N = etiqueta(cer, q.e)
  local suma
  if q.tipo == "M" then
    if q.otras[1] then
      Pf(B, #q.otras == 1 and "La otra barra cortada pasa por O: no entra."
        or "Las otras barras cortadas pasan por O: no entran.")
    end
    Ec(B, q.centro and ("O = nudo " .. q.centro .. ": (" .. num(q.ox) .. ", " .. num(q.oy) .. ") " .. LG.u)
      or ("O = (" .. num(q.ox) .. ", " .. num(q.oy) .. ") " .. LG.u))
    Pf(B, "Antihorario positivo. M = (x−xO)·Fy − (y−yO)·Fx.")
    suma = "ΣM en O: "
  else
    if q.rango == 0 then
      Pf(B, "Solo se corta esta barra: suma de fuerzas en su dirección w.")
    else
      Pf(B, #q.otras == 1 and "Suma de fuerzas en la dirección w, a 90° de la otra barra cortada: ella no entra."
        or "Suma de fuerzas en la dirección w, a 90° de las otras cortadas (paralelas): ellas no entran.")
    end
    Ec(B, "w = (" .. num(q.wx) .. ", " .. num(q.wy) .. ")")
    suma = (q.wx == 0 and "ΣFy: ") or (q.wy == 0 and "ΣFx: ") or "ΣF en w: "
  end
  local uni = q.tipo == "M" and u.uM or u.uF

  H(B, "Coeficiente de " .. N)
  local n = cer.nodos[q.nodo]
  if q.tipo == "M" then
    Ec(B, "brazo = (" .. num(limpio(n.x - q.ox, 1)) .. ")·" .. par(limpio(q.uy, 1)) .. " − ("
      .. num(limpio(n.y - q.oy, 1)) .. ")·" .. par(limpio(q.ux, 1)) .. " = " .. num(q.coef) .. " " .. LG.u)
  else
    Ec(B, "w·(cos, sen) = " .. num(q.coef))
  end

  H(B, "Cargas y reacciones [" .. uni .. "]")
  local t = { { q.coef, N } }
  for _, x in ipairs(q.terminos) do
    local p = cer.nodos[x.f.nodo]
    local s
    if q.tipo == "M" then
      s = "(" .. num(limpio(p.x - q.ox, 1)) .. ")·" .. par(x.f.fy * f) .. " − ("
        .. num(limpio(p.y - q.oy, 1)) .. ")·" .. par(x.f.fx * f)
    else
      s = par(q.wx) .. "·" .. par(x.f.fx * f) .. " + " .. par(q.wy) .. "·" .. par(x.f.fy * f)
    end
    Ec(B, x.f.nom .. ": " .. s .. " = " .. num(x.v * f))
    t[#t + 1] = { x.v * f }
  end
  if #q.terminos == 0 then Pf(B, "La parte aislada no tiene cargas ni reacciones.") end

  H(B, "Ecuación")
  Ec(B, suma .. C.ecuacion(t))
  local n = 0
  for _, x in ipairs(q.terminos) do if x.v ~= 0 then n = n + 1 end end
  if n > 1 then Ec(B, "→ " .. C.ecuacion({ { q.coef, N }, { q.cte * f } })) end
  Ec(B, N .. " = " .. C.valor(cer, q.N) .. " " .. u.uF .. nombre_tc(cer, q.N))
end

-- aviso de carga sobre la barra e (N no es la misma en los dos extremos)
local function carga_barra(B, X, e, v)
  local cer = X.cer
  local b = cer.barras[e]
  local hay = false
  for _, c in ipairs(cer.cargas) do hay = hay or c.barra == e end
  if not hay then return end
  Pf(B, "La barra " .. b.id .. " lleva carga: se usa repartida a sus nudos.")
  if b.di ~= 0 or b.dj ~= 0 then
    Pf(B, "Con su parte axial, N en cada extremo es:")
    for k, d in ipairs({ b.di, b.dj }) do
      local x = limpio(v + d, cer.esc)
      Ec(B, "en " .. (k == 1 and "i" or "j") .. " = " .. C.valor(cer, x) .. " " .. cer.u.uF .. nombre_tc(cer, x))
    end
  end
end

---------------------------------------------------------------------- capitulos
local function cap_reacciones(X)
  local cer = X.cer
  if C.reacciones(cer) then return C.cap_reacciones(cer) end
  local B, u = {}, cer.u
  Pf(B, "Hay " .. #cer.apoyos .. " reacciones y el equilibrio global da solo 3 ecuaciones.")
  Pf(B, "Se toman del sistema de nudos (ver Método de los nudos).")
  for a, ap in ipairs(cer.apoyos) do Ec(B, ap.sim .. " = " .. C.valor(cer, X.R[a]) .. " " .. u.uF) end
  Pf(B, "Positivas: X hacia la derecha, Y hacia arriba.")
  return B
end

local function cap_corte(X)
  local cer, B = X.cer, {}
  local b = cer.barras[X.e]
  if X.aviso then add(B, "mal", X.aviso) end
  Pf(B, "Barra buscada: " .. b.id .. " (nudos " .. b.ni .. "-" .. b.nj .. ").")
  if X.auto then
    Pf(B, X.tipico and "Automática: la de mayor |N| con un corte de 3 barras."
      or X.corte and "Automática: la de mayor |N| que tiene corte." or "Ninguna barra tiene un corte simple.")
  end
  if not X.corte then
    add(B, "mal", "La barra " .. b.id .. " no tiene un corte simple.")
    Pf(B, "Ninguna recta de las probadas deja una ecuación que solo contenga " .. etiqueta(cer, X.e) .. ".")
    Pf(B, "Use el Método de los nudos.")
    return B
  end
  local c = X.corte
  local t = {}
  for i, e in ipairs(c.barras) do t[i] = tostring(cer.barras[e].id) end
  Ec(B, "Cortadas: " .. concat(t, ", "))
  Ec(B, "Aislada: nudos " .. concat(c.aislada, ", "))
  Ec(B, "Resto: nudos " .. concat(c.resto, ", "))
  Pf(B, "Se aísla el lado con menos cargas y reacciones.")
  if c.clase == 2 then
    Pf(B, "Corta más de 3 barras: sirve porque las otras son concurrentes o paralelas.")
  end
  if #X.cortes > 1 then Pf(B, "Hay " .. #X.cortes .. " cortes para elegir (Opciones, o).") end
  return B
end

local function cap_parte(X)
  local cer, B = X.cer, {}
  local u, f = cer.u, cer.u.F
  H(B, "Cargas y reacciones [" .. u.uF .. "]")
  local filas = {}
  for _, x in ipairs(exteriores(X, true)) do
    local n = cer.nodos[x.nodo]
    filas[#filas + 1] = { x.nom, tostring(x.nodo), num(n.x), num(n.y), num(x.fx * f), num(x.fy * f) }
  end
  if #filas > 0 then
    Tab(B, { "Fuerza", "Nudo", "x [" .. LG.u .. "]", "y [" .. LG.u .. "]", "Fx", "Fy" }, filas)
    Pf(B, "P: carga del nudo. R: reacción.")
  else
    Pf(B, "La parte aislada no tiene cargas ni reacciones.")
  end
  H(B, "Barras cortadas (a tracción)")
  filas = {}
  for i, e in ipairs(X.corte.barras) do
    local b = cer.barras[e]
    local nodo = X.corte.en[b.ni] and b.ni or b.nj
    local cx, cy = sale(cer, e, nodo)
    local n = cer.nodos[nodo]
    filas[i] = { etiqueta(cer, e), tostring(nodo), num(n.x), num(n.y), num(limpio(cx, 1)), num(limpio(cy, 1)) }
  end
  Tab(B, { "Barra", "Nudo", "x [" .. LG.u .. "]", "y [" .. LG.u .. "]", "cos", "sen" }, filas)
  Pf(B, "Cada N tira de su nudo hacia la parte quitada. + tracción, − compresión.")
  return B
end

local function cap_ecuacion(X)
  local B = {}
  escribir(B, X, X.q)
  carga_barra(B, X, X.e, X.q.N)
  return B
end

local function cap_otras(X)
  local cer, B = X.cer, {}
  for _, e in ipairs(X.corte.barras) do
    if e ~= X.e then
      H(B, "Barra " .. cer.barras[e].id)
      local q = ecuacion(X, e)
      if q then
        escribir(B, X, q)
        carga_barra(B, X, e, q.N)
      else
        Pf(B, "No sale con una sola ecuación de esta parte.")
      end
    end
  end
  return B
end

local function cap_comprob(X)
  local cer, res, B = X.cer, X.res, {}
  local u, f = cer.u, cer.u.F
  local _, _, tam = geometria(cer)
  H(B, "Equilibrio de la otra parte")
  local A = cer.nodos[X.corte.resto[1]]
  Pf(B, "Momentos respecto al nudo " .. X.corte.resto[1] .. ".")
  local fz = exteriores(X, false)
  local nudos = false
  local valores = {}
  for _, e in ipairs(X.corte.barras) do
    local q = ecuacion(X, e)
    local v = q and q.N
    if not v then v, nudos = X.N[e], true end
    valores[e] = v
    local b = cer.barras[e]
    local nodo = X.corte.en[b.ni] and b.nj or b.ni
    local cx, cy = sale(cer, e, nodo)
    fz[#fz + 1] = { nodo = nodo, fx = cx * v, fy = cy * v }
  end
  if nudos then Pf(B, "Las N que no salen del corte se toman del método de los nudos.") end
  local s, mag = { 0, 0, 0 }, { 0, 0, 0 }
  for _, x in ipairs(fz) do
    local n = cer.nodos[x.nodo]
    local v = { x.fx, x.fy, (n.x - A.x) * x.fy - (n.y - A.y) * x.fx }
    for k = 1, 3 do s[k], mag[k] = s[k] + v[k], max(mag[k], abs(v[k])) end
  end
  local bien = true
  for k, nom in ipairs({ "ΣFx", "ΣFy", "ΣM" }) do
    local esc = k == 3 and cer.esc * tam or cer.esc
    local v = abs(s[k]) <= 1e-6 * max(esc, mag[k]) and 0 or s[k]
    bien = bien and v == 0
    Ec(B, nom .. " = " .. num(v * f) .. " " .. (k == 3 and u.uM or u.uF))
  end
  add(B, bien and "ok" or "mal", bien and "La otra parte está en equilibrio." or "La otra parte no cierra.")

  H(B, "Contra rigidez")
  local filas, igual = {}, true
  for i, e in ipairs(X.corte.barras) do
    local b = cer.barras[e]
    local rb = res.barras[b.id]
    local ni = limpio(valores[e] + b.di, cer.esc)
    local nj = limpio(valores[e] + b.dj, cer.esc)
    local ri, rj = limpio(-rb.fl[1], cer.esc), limpio(rb.fl[4], cer.esc)
    local t = 1e-5 * max(cer.esc, abs(ri), abs(rj))
    if abs(ni - ri) > t or abs(nj - rj) > t then igual = false end
    filas[i] = { tostring(b.id), C.valor(cer, ni), num(abs(ri) <= 1e-5 * cer.esc and 0 or ri * f) }
  end
  Tab(B, { "Barra", "N sección", "N rigidez" }, filas)
  Pf(B, "N en el extremo i, en " .. u.uF .. ".")
  add(B, igual and "ok" or "mal", igual and "Coincide con rigidez." or "No coincide con rigidez.")
  return B
end

---------------------------------------------------------------------- API
function R.generar(modelo, res, u, op)
  local cer = C.preparar(modelo, res, u)
  local N, Rg = por_nudos(cer)
  local X = elegir(cer, N, op)
  X.res, X.N, X.R = res, N, C.reacciones(cer) or Rg
  if X.corte then X.q = assert(ecuacion(X, X.e)) end

  local caps = {}
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(X) end }
  end
  cap("Datos", function() return C.cap_datos(cer) end)
  cap("Reacciones", cap_reacciones)
  cap("Corte", cap_corte)
  if X.corte then
    cap("Parte aislada", cap_parte)
    cap("Ecuación de " .. etiqueta(cer, X.e), cap_ecuacion)
    local n = #X.corte.barras
    if n == 2 or n == 3 then cap("Otras barras del corte", cap_otras) end
    cap("Comprobación", cap_comprob)
  end
  return { metodo = R.nombre, caps = caps }
end

return R
