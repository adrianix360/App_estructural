-- metodos/macaulay.lua: memoria del metodo de Macaulay (vigas horizontales con EI unico).
-- Contrato: docs/memoria.md §1, §2, §5, §13 y §13.2. La base comun esta en metodos/viga.lua.
-- Una sola expresion para toda la viga: <x-a>^n vale (x-a)^n si x > a y 0 si no (se escribe en
-- ASCII porque la calculadora no asegura los corchetes angulares). Incognitas: C1, C2 y EI·α de
-- cada rotula interna (salto de giro).
local LG = require("core.largo")
local P = require("core.poly")
local Elem = require("core.elemento")
local LA = require("core.linalg")
local Vg = require("metodos.viga")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"
local base = require("metodos.fuerzas").base

local R = { id = "macaulay", nombre = "Macaulay" }

local abs, max = math.abs, math.max
local concat, format = table.concat, string.format
local num, par, limpio = base.num, base.par, base.limpio
local H, Pf, Ec, Tab, add = base.H, base.Pf, base.Ec, base.Tab, base.add

local MAX_CAS = 12

---------------------------------------------------------------------- textos
local function num7(v) return v == 0 and "0" or format("%.7g", v) end

-- <x-a>^n; con a = 0 se escribe <x>^n
local function base_cor(a) return a == 0 and "<x>" or ("<x-" .. num7(a) .. ">") end
local function cor(a, n) return base_cor(a) .. "^" .. n end

-- lista de { coeficiente, factor ("" si es un numero) } -> "a·f - b·g + c"
local function suma(lista)
  local s = {}
  for _, t in ipairs(lista) do
    local v, f = t[1], t[2]
    if v ~= 0 then
      local m = num7(abs(v))
      local x = f == "" and m or (m == "1" and f or (m .. "·" .. f))
      if #s == 0 then s[1] = (v < 0 and "-" or "") .. x
      else s[#s + 1] = (v < 0 and " - " or " + ") .. x end
    end
  end
  return #s == 0 and "0" or concat(s)
end

-- polinomio en x en unidades visibles
local function poli(C, p, esc)
  local q, L = {}, C.V.L
  for i = 1, #p do
    q[i] = abs(p[i]) * L ^ (i - 1) <= 1e-9 * esc and 0 or p[i] * C.u.F
  end
  return Vg.poli(q, L)
end

---------------------------------------------------------------------- terminos
-- Rotulas internas: indices de puntos (un salto de giro en cada una).
local function rotulas(V)
  local out = {}
  for k = 2, #V.puntos - 1 do
    local p = V.puntos[k]
    if not (p.izq and p.der) then out[#out + 1] = k end
  end
  return out
end

-- Terminos c<x-a>^n de M(x) (C.filas, con su origen) y de EI·κ(x) (C.filasT), sin unir.
-- Lo que esta en x = L no se escribe: nunca actua.
local function recoger(C)
  local V, G, modelo, res = C.V, C.V.G, C.V.modelo, C.V.res
  local L, tol = V.L, 1e-9 * V.L
  C.filas, C.filasT = {}, {}
  local function mete(lista, a, n, c, origen, esc)
    if a >= L - tol or abs(c) * L ^ n <= 1e-9 * esc then return end
    if a < tol then a = 0 end
    lista[#lista + 1] = { a = a, n = n, c = c, origen = origen }
  end
  local function M(a, n, c, origen) mete(C.filas, a, n, c, origen, C.escM) end
  for k, p in ipairs(V.puntos) do
    local r, ap = res.reac[p.nodo], modelo.nodos[p.nodo].apoyo
    if r and ap then
      if ap.uy or (ap.ky or 0) > 0 then M(p.x, 1, r.ry, "Ry nodo " .. p.nodo) end
      if ap.rz or (ap.kr or 0) > 0 then M(p.x, 0, -r.mz, "M reac. nodo " .. p.nodo) end
    end
    local c = modelo.nodos[p.nodo].carga
    if c then
      M(p.x, 1, c.fy or 0, "Fy nodo " .. p.nodo)
      M(p.x, 0, -(c.mz or 0), "M nodo " .. p.nodo)
    end
    local e = G.barra[k]
    if e then
      local b, s = modelo.barras[e], G.sentido[e]
      local xa, lb = p.x, V.puntos[k + 1].x - p.x
      local function X(a)
        a = a < 0 and 0 or (a > lb and lb or a)
        return xa + (s > 0 and a or lb - a)
      end
      local kap = 0
      for _, q in ipairs(b.cargas or {}) do
        if q.t == "T" then
          local _, kk = Elem.termica(q)
          kap = kap + kk * s
        elseif q.t == "M" then
          M(X(q.a or 0), 0, -(q.m or 0), "M barra " .. e)
        elseif q.t == "m" then
          local a, z = X(q.a or 0), X(q.b or lb)
          if s < 0 then a, z = z, a end
          if z - a > 1e-12 then
            M(a, 1, -(q.m or 0), "m barra " .. e)
            M(z, 1, q.m or 0, "fin m barra " .. e)
          end
        else
          local _, gy = Elem.dir_global(q.dir, s, 0)
          if q.t == "P" then
            M(X(q.a or 0), 1, (q.p or 0) * gy, "P barra " .. e)
          else
            local w1, w2 = q.w1 or 0, q.w2 or q.w1 or 0
            local a, z = X(q.a or 0), X(q.b or lb)
            if s < 0 then a, z, w1, w2 = z, a, w2, w1 end
            w1, w2 = w1 * gy, w2 * gy
            if z - a > 1e-12 then
              local m = (w2 - w1) / (z - a)
              M(a, 2, w1 / 2, "w barra " .. e)
              M(a, 3, m / 6, "w barra " .. e)
              M(z, 2, -w2 / 2, "fin w barra " .. e)
              M(z, 3, -m / 6, "fin w barra " .. e)
            end
          end
        end
      end
      if kap ~= 0 then
        mete(C.filasT, xa, 0, V.EI * kap, "T barra " .. e, C.escM)
        mete(C.filasT, xa + lb, 0, -V.EI * kap, "fin T barra " .. e, C.escM)
      end
    end
  end
  local function orden(a, b)
    if abs(a.a - b.a) > tol then return a.a < b.a end
    return a.n < b.n
  end
  table.sort(C.filas, orden)
  table.sort(C.filasT, orden)
  -- une los terminos iguales en el mismo punto
  local function unir(filas)
    local out, mag = {}, {}
    for _, f in ipairs(filas) do
      local u
      for _, t in ipairs(out) do
        if t.n == f.n and abs(t.a - f.a) <= tol then u = t; break end
      end
      if u then u.c, mag[u] = u.c + f.c, mag[u] + abs(f.c)
      else
        u = { a = f.a, n = f.n, c = f.c }
        out[#out + 1], mag[u] = u, abs(f.c)
      end
    end
    local r = {}
    for _, t in ipairs(out) do
      if abs(t.c) > 1e-9 * mag[t] and abs(t.c) * L ^ t.n > 1e-9 * C.escM then r[#r + 1] = t end
    end
    return r
  end
  C.tm, C.tt = unir(C.filas), unir(C.filasT)
  -- integrales: EI·θ y EI·v de las cargas y la curvatura
  C.ti, C.tii = {}, {}
  local todos = {}
  for _, t in ipairs(C.tm) do todos[#todos + 1] = t end
  for _, t in ipairs(C.tt) do todos[#todos + 1] = t end
  table.sort(todos, orden)
  for _, t in ipairs(todos) do
    local function sumar(lista, n, c)
      for _, u in ipairs(lista) do
        if u.n == n and abs(u.a - t.a) <= tol then u.c = u.c + c; return end
      end
      lista[#lista + 1] = { a = t.a, n = n, c = c }
    end
    sumar(C.ti, t.n + 1, t.c / (t.n + 1))
    sumar(C.tii, t.n + 2, t.c / ((t.n + 1) * (t.n + 2)))
  end
end

local function evalM(lista, x)
  local s = 0
  for _, t in ipairs(lista) do
    if x > t.a then s = s + t.c * (x - t.a) ^ t.n end
  end
  return s
end

-- expresion con corchetes, en unidades visibles
local function terminos(C, lista, extra)
  local l = {}
  for _, t in ipairs(lista) do l[#l + 1] = { t.c * C.u.F, cor(t.a, t.n) } end
  for _, t in ipairs(extra or {}) do l[#l + 1] = t end
  return suma(l)
end

-- polinomio en x de los terminos con a < xm
local function expandir(lista, xm)
  local p = { 0 }
  for _, t in ipairs(lista) do
    if t.a < xm then
      local q = {}
      for i = 1, t.n do q[i] = 0 end
      q[t.n + 1] = t.c
      p = P.add(p, P.shift(q, -t.a))
    end
  end
  return p
end

---------------------------------------------------------------------- condiciones
-- Incognitas: 1 = C1, 2 = C2, 2+j = EI·α de la rotula j. Las filas van multiplicadas por EI.
local function resolver(C)
  local V = C.V
  local tol, nh = 1e-9 * V.L, #C.rot
  local n = 2 + nh
  C.n, C.conds = n, {}
  for k, p in ipairs(V.puntos) do
    local function nueva(tipo, val, lado)
      local c = { tipo = tipo, x = p.x, val = val, punto = k, lado = lado, fila = {} }
      if tipo == "v" then
        c.fila[1], c.fila[2] = p.x, 1
        for j = 1, nh do c.fila[2 + j] = max(p.x - V.puntos[C.rot[j]].x, 0) end
        c.b = V.EI * val - evalM(C.tii, p.x)
      else
        c.fila[1], c.fila[2] = 1, 0
        for j = 1, nh do
          local a = V.puntos[C.rot[j]].x
          c.fila[2 + j] = (a < p.x - tol or (lado == "der" and abs(a - p.x) <= tol)) and 1 or 0
        end
        c.b = V.EI * val - evalM(C.ti, p.x)
      end
      C.conds[#C.conds + 1] = c
    end
    if p.th then
      if k > 1 and p.izq then nueva("th", p.th, "izq")
      elseif k < #V.puntos and p.der then nueva("th", p.th, "der") end
    end
    if p.v then nueva("v", p.v) end
  end
  -- primeras independientes
  local function escala(j) return j == 2 and V.L or 1 end
  local piv, A, b = {}, {}, {}
  for _, c in ipairs(C.conds) do
    if #piv < n then
      local v, m0 = {}, 0
      for j = 1, n do
        v[j] = c.fila[j] * escala(j)
        m0 = max(m0, abs(v[j]))
      end
      for _, u in ipairs(piv) do
        local f = v[u.p] / u.v[u.p]
        if f ~= 0 then for j = 1, n do v[j] = v[j] - f * u.v[j] end; v[u.p] = 0 end
      end
      local p, pv = nil, 1e-9 * m0
      for j = 1, n do if abs(v[j]) > pv then p, pv = j, abs(v[j]) end end
      if p then
        piv[#piv + 1], c.usada = { v = v, p = p }, true
        A[#A + 1], b[#b + 1] = c.fila, c.b
      end
    end
  end
  assert(#piv == n, "Las condiciones no fijan las constantes.")
  local S = {}
  for i = 1, n do
    S[i] = {}
    for j = 1, n do S[i][j] = A[i][j] * escala(j) end
  end
  local x = assert(LA.solve(S, b, n, false))
  for j = 1, n do x[j] = x[j] * escala(j) end
  C.A, C.b, C.x = A, b, x
end

---------------------------------------------------------------------- calculo
local function calcular(V, rot, u)
  local C = { V = V, u = u, rot = rot }
  C.escM, C.escT, C.escV = Vg.escalas(V)
  recoger(C)
  resolver(C)
  C.C1, C.C2 = limpio(C.x[1], C.escT), limpio(C.x[2], C.escV)
  C.al = {} -- EI·α
  for j = 1, #rot do C.al[j] = limpio(C.x[2 + j], C.escT) end
  -- polinomios por tramo (la forma que usa viga.lua)
  local K = { F = {}, H = {}, C = {}, D = {} }
  for t, tr in ipairs(V.tramos) do
    local xm = 0.5 * (tr.x0 + tr.x1)
    K.F[t], K.H[t] = expandir(C.ti, xm), expandir(C.tii, xm)
    K.C[t], K.D[t] = C.C1, C.C2
    for j, k in ipairs(rot) do
      local a = V.puntos[k].x
      if a < xm then K.C[t], K.D[t] = K.C[t] + C.al[j], K.D[t] - C.al[j] * a end
    end
  end
  C.K = K
  for _, c in ipairs(C.conds) do C.hiper = C.hiper or not c.usada end

  -- puntos de la viga (dos lados en una rotula interna)
  local val, EI = {}, V.EI
  local function valor(nombre, t, x, lado)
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
  if vmax > 1e-9 * C.escV / EI then
    for _, q in ipairs(ex) do
      if abs(q.v) >= vmax * (1 - 1e-9) and (not C.max or (C.max.borde and not q.borde)) then C.max = q end
    end
  end
  return C
end

---------------------------------------------------------------------- 2. reacciones y cargas
local function tabla_terminos(C, B, filas)
  local out = {}
  for i, f in ipairs(filas) do
    out[i] = { num(f.a), f.origen, suma({ { f.c * C.u.F, cor(f.a, f.n) } }) }
  end
  Tab(B, { "a [" .. LG.u .. "]", "Origen", "Término" }, out)
end

local function cap_cargas(C)
  local V, u = C.V, C.u
  local B = {}
  Vg.bloques_reacciones(B, V, C.hiper, u)
  H(B, "Términos de M(x)")
  Pf(B, "<x-a>^n vale (x-a)^n si x > a, y 0 si no.")
  Pf(B, "< > son los corchetes de Macaulay; <x> es con a = 0.")
  Pf(B, "Puntual: <>^1. Momento: <>^0 (antihorario resta). w uniforme: <>^2 y se resta donde termina. Trapecial: además <>^3.")
  Pf(B, "x desde el extremo izquierdo. Lo que está en x = L no se escribe: nunca actúa.")
  if #C.filas > 0 then tabla_terminos(C, B, C.filas)
  else Pf(B, "No hay fuerzas ni momentos: M(x) = 0.") end
  if #C.filasT > 0 then
    H(B, "Gradiente térmico")
    Pf(B, "No es un momento: es una curvatura κ = −α·Δg/h. Se anota como EI·κ para sumarla a M al integrar.")
    tabla_terminos(C, B, C.filasT)
  end
  return B
end

---------------------------------------------------------------------- 3. M(x) en una linea
local function cap_M(C)
  local V, u = C.V, C.u
  local B = {}
  Pf(B, "Una sola expresión vale en toda la viga (se unen los términos iguales). M en " .. u.uM
    .. ", positivo si tracciona abajo.")
  Ec(B, "M(x) = " .. terminos(C, C.tm))
  if #C.tt > 0 then
    Pf(B, "Curvatura térmica, aparte (no es momento):")
    Ec(B, "EI·κ(x) = " .. terminos(C, C.tt))
  end
  local bien = true
  for _, tr in ipairs(V.tramos) do
    for _, f in ipairs({ 0.02, 0.27, 0.5, 0.73, 0.98 }) do
      local x = tr.x0 + f * (tr.x1 - tr.x0)
      if abs(evalM(C.tm, x) - P.eval(tr.M, x)) > 1e-7 * C.escM
          or abs(evalM(C.tt, x) - V.EI * tr.kap) > 1e-7 * C.escM then bien = false end
    end
  end
  add(B, bien and "ok" or "mal", bien and "Coincide con M(x) por equilibrio en cada tramo."
    or "No coincide con M(x) por tramos.")
  return B
end

---------------------------------------------------------------------- 4. integracion
-- terminos de los saltos: n = 0 en EI·θ, 1 en EI·v
local function saltos(C, n, valores)
  local out = {}
  for j, k in ipairs(C.rot) do
    local c = cor(C.V.puntos[k].x, n)
    if valores then out[#out + 1] = { C.al[j] * C.u.F, c }
    else out[#out + 1] = { 1, "EIα" .. j .. "·" .. c } end
  end
  return out
end

local function cap_integ(C)
  local V, u = C.V, C.u
  local B = {}
  Pf(B, "Se integra dos veces sin abrir los corchetes: ∫<x-a>^n dx = <x-a>^(n+1)/(n+1).")
  Ec(B, "EI·v'' = M(x)" .. (#C.tt > 0 and " + EI·κ(x)" or ""))
  Ec(B, "EI = " .. num(V.EI * u.F) .. " " .. u.uF .. "·" .. LG.u .. "²")
  for j, k in ipairs(C.rot) do
    local p = V.puntos[k]
    Pf(B, "Rótula en x = " .. num(p.x) .. " " .. LG.u .. " (nodo " .. p.nodo .. "): el giro salta α" .. j
      .. ". Se agrega EIα" .. j .. " desde ahí.")
  end
  local et = saltos(C, 0)
  table.insert(et, 1, { 1, "C1" })
  local ev = saltos(C, 1)
  table.insert(ev, 1, { 1, "C1·x" })
  table.insert(ev, 2, { 1, "C2" })
  Ec(B, "EI·θ = " .. terminos(C, C.ti, et))
  Ec(B, "EI·v = " .. terminos(C, C.tii, ev))
  Pf(B, "EI·θ en " .. u.uF .. "·" .. LG.u .. "², EI·v en " .. u.uF .. "·" .. LG.u .. "³.")
  return B
end

---------------------------------------------------------------------- 5. condiciones y constantes
local function nombre_inc(j) return j <= 2 and ("C" .. j) or ("EIα" .. (j - 2)) end

local function lineal(C, c)
  local l, v, mag = {}, 0, 0
  for j = 1, C.n do
    local a = c.fila[j]
    if abs(a) > 1e-12 then
      l[#l + 1] = { a, nombre_inc(j) }
      local val = j == 1 and C.C1 or (j == 2 and C.C2 or C.al[j - 2])
      v, mag = v + a * val, mag + abs(a * val)
    end
  end
  return suma(l), v, mag
end

local function frase(C, c)
  local p = C.V.puntos[c.punto]
  local x, nodo = "(" .. num(c.x) .. ")", " en el nodo " .. p.nodo
  if c.tipo == "v" then
    local que = p.resorte and "resorte: v = −R/k" or (c.val ~= 0 and "asentamiento" or "apoyo")
    return "v" .. x .. " = " .. num(c.val) .. " " .. LG.u, que .. nodo
  end
  local que = p.resorte_giro and "resorte de giro: θ = −M/k" or (c.val ~= 0 and "giro impuesto" or "empotramiento")
  if not (p.izq and p.der) and c.punto > 1 and c.punto < #C.V.puntos then
    nodo = nodo .. (c.lado == "izq" and ", lado izquierdo" or ", lado derecho")
  end
  return "θ" .. x .. " = " .. num(c.val) .. " rad", que .. nodo
end

local function cap_conds(C)
  local V, u, F = C.V, C.u, C.u.F
  local B = {}
  Pf(B, "Cada condición se reemplaza en EI·θ o EI·v (solo actúan los corchetes con x > a). Hay " .. C.n
    .. " incógnitas.")
  local i, sobran = 0, {}
  local function escribir(c)
    i = i + 1
    local f, que = frase(C, c)
    Pf(B, i .. ") " .. que .. ":")
    Ec(B, f)
    local s, v, mag = lineal(C, c)
    Ec(B, s .. " = " .. num7(limpio(c.b, c.tipo == "th" and C.escT or C.escV) * F))
    return v, mag
  end
  H(B, "Condiciones usadas")
  for _, c in ipairs(C.conds) do
    if c.usada then escribir(c) else sobran[#sobran + 1] = c end
  end
  if #sobran > 0 then
    H(B, "Condiciones sobrantes (verificación)")
    Pf(B, "Con las reacciones de rigidez deben cumplirse solas con las constantes halladas.")
    for _, c in ipairs(sobran) do
      local v, mag = escribir(c)
      local esc = c.tipo == "th" and C.escT or C.escV
      local bien = abs(v - c.b) <= 1e-6 * max(mag, abs(c.b)) + 1e-8 * esc
      add(B, bien and "ok" or "mal", "Lado izquierdo = " .. num7(limpio(v, esc) * F)
        .. (bien and ": se cumple." or ": no se cumple."))
    end
  end
  if #C.rot > 0 then
    H(B, "Momento en las rótulas")
    Pf(B, "M = 0 en la rótula ya se cumple con las reacciones; no da otra ecuación.")
    for _, k in ipairs(C.rot) do
      local p = V.puntos[k]
      -- del lado liberado de la rotula
      local d = 1e-9 * V.L
      local M = limpio(evalM(C.tm, p.izq and p.x + d or p.x - d), 1e2 * C.escM)
      if M == 0 then add(B, "ok", "M(" .. num(p.x) .. ") = 0 en el nodo " .. p.nodo .. ".")
      else Pf(B, "Nodo " .. p.nodo .. ": hay un momento aplicado junto a la rótula.") end
    end
  end
  H(B, "Constantes")
  local filas = { { "C1", num7(C.C1 * F), u.uF .. "·" .. LG.u .. "²" }, { "C2", num7(C.C2 * F), u.uF .. "·" .. LG.u .. "³" } }
  for j = 1, #C.rot do
    filas[#filas + 1] = { "EIα" .. j, num7(C.al[j] * F), u.uF .. "·" .. LG.u .. "²" }
    filas[#filas + 1] = { "α" .. j, num7(C.al[j] / V.EI), "rad" }
  end
  Tab(B, { "Constante", "Valor", "Unidad" }, filas)
  Pf(B, "Con x desde el extremo izquierdo: C1 = EI·θ y C2 = EI·v del primer tramo en x = 0.")
  return B
end

---------------------------------------------------------------------- 6. giro y flecha
-- EI·v en x con los corchetes activos sustituidos
local function sustituir(C, x)
  local F, xs = C.u.F, num7(x)
  local tol = 1e-9 * C.V.L
  local l = {}
  local function cor_x(a, n)
    if a == 0 then return xs .. "^" .. n end
    return "(" .. xs .. "-" .. num7(a) .. ")^" .. n
  end
  for _, t in ipairs(C.tii) do
    if t.a < x - tol then l[#l + 1] = { t.c * F, cor_x(t.a, t.n) } end
  end
  if x ~= 0 then l[#l + 1] = { C.C1 * F, xs } end
  l[#l + 1] = { C.C2 * F, "" }
  for j, k in ipairs(C.rot) do
    local a = C.V.puntos[k].x
    if a < x - tol then l[#l + 1] = { C.al[j] * F, cor_x(a, 1) } end
  end
  return suma(l)
end

local function activos(C, x)
  local tol, pts, out = 1e-9 * C.V.L, {}, {}
  for _, t in ipairs(C.tii) do pts[#pts + 1] = t.a end
  for _, k in ipairs(C.rot) do pts[#pts + 1] = C.V.puntos[k].x end
  table.sort(pts)
  for _, a in ipairs(pts) do
    if a < x - tol and (not out.a or a - out.a > tol) then
      out.a = a
      out[#out + 1] = base_cor(a)
    end
  end
  return #out == 0 and "ninguno" or concat(out, ", ")
end

local function cap_final(C)
  local V, u, F = C.V, C.u, C.u.F
  local B = {}
  local et = saltos(C, 0, true)
  table.insert(et, 1, { C.C1 * F, "" })
  local ev = saltos(C, 1, true)
  table.insert(ev, 1, { C.C1 * F, "x" })
  table.insert(ev, 2, { C.C2 * F, "" })
  Pf(B, "θ en rad: se divide EI·θ entre EI. v en " .. LG.u .. ": se divide EI·v entre EI.")
  Ec(B, "EI = " .. num(V.EI * F) .. " " .. u.uF .. "·" .. LG.u .. "²")
  Ec(B, "EI·θ = " .. terminos(C, C.ti, et))
  Ec(B, "EI·v = " .. terminos(C, C.tii, ev))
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
  local tr = V.tramos[m.t]
  local x = abs(m.x) <= 1e-9 * V.L and 0 or m.x
  if m.borde then
    Pf(B, "La mayor |v| está en x = " .. num(x) .. " " .. LG.u .. ", un borde de tramo donde θ no es cero.")
  else
    Pf(B, "La mayor |v| está donde θ = 0, entre x = " .. num(tr.x0) .. " y " .. num(tr.x1) .. " " .. LG.u .. ".")
  end
  Pf(B, "Corchetes activos en x = " .. num(x) .. ": " .. activos(C, x) .. ". Los demás valen 0.")
  if not m.borde then
    Pf(B, "Abriendo los activos queda:")
    Ec(B, poli(C, P.add(C.K.F[m.t], { C.K.C[m.t] }), C.escT) .. " = 0")
    Ec(B, "x = " .. num(x) .. " " .. LG.u)
  end
  Pf(B, "Se sustituye en EI·v:")
  Ec(B, "EI·v = " .. sustituir(C, x))
  Ec(B, "EI·v = " .. num(m.v * V.EI * F) .. " " .. u.uF .. "·" .. LG.u .. "³")
  Ec(B, "v máx = " .. num(m.v * V.EI * F) .. "/" .. par(V.EI * F) .. " = " .. num(m.v) .. " " .. LG.u)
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
function R.aplica(modelo, res)
  local si, motivo = Vg.aplica(modelo, res)
  if not si then return false, motivo end
  local G = Vg.geometria(modelo)
  local EI
  for e, b in ipairs(modelo.barras) do
    local Em, _, Im = Elem.props(b, abs(modelo.nodos[b.nj].x - modelo.nodos[b.ni].x))
    if EI and abs(EI - Em * Im) > 1e-9 * EI then
      return false, "Macaulay pide un solo EI y cambia en la barra " .. e .. ". Use doble integración."
    end
    EI = EI or Em * Im
  end
  return G ~= nil
end

-- La viga se prepara ya (hace falta el numero de rotulas para saber si hay doc.sistema);
-- las constantes, una sola vez y al abrir el primer capitulo que las use.
function R.generar(modelo, res, u)
  local V = Vg.preparar(modelo, res)
  local rot = rotulas(V)
  local C
  local function ctx()
    if not C then C = calcular(V, rot, u) end
    return C
  end
  local caps = { { titulo = "Datos", bloques = function()
    return Rig.generar(modelo, res, u).caps[1].bloques()
  end } }
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(ctx()) end }
  end
  cap("Reacciones y cargas", cap_cargas)
  cap("M(x) en una línea", cap_M)
  cap("Integración", cap_integ)
  cap("Condiciones y constantes", cap_conds)
  cap("Giro y flecha", cap_final)
  cap("Comprobación", cap_comprob)

  local doc = { metodo = R.nombre, caps = caps }
  local n = 2 + #rot
  if n <= MAX_CAS then
    -- ecuaciones en unidades internas (boton CAS)
    doc.sistema = function()
      local c = ctx()
      local A, b, x, etq, clase = {}, {}, {}, {}, {}
      for i = 1, n do
        A[i] = {}
        for j = 1, n do A[i][j] = c.A[i][j] end
        b[i], x[i] = c.b[i], c.x[i]
        etq[i] = nombre_inc(i)
        clase[i] = i == 2 and 2 or 1
      end
      return { A = A, b = b, x = x, etq = etq, clase = clase }
    end
  end
  return doc
end

return R
