-- metodos/fuerzas.lua: memoria de calculo del metodo de las fuerzas (flexibilidad)
-- (contrato: docs/memoria.md §1, §2, §5 y §6). Sin interfaz: devuelve capitulos y bloques.
-- Incognitas = columnas de S.equilibrio. M(x) y N(x) salen de core.esfuerzos; las integrales,
-- de core.poly. El modelo no se vuelve a resolver: res solo se usa para comparar.
local LG = require("core.largo")
local S = require("core.solver")
local Elem = require("core.elemento")
local E = require("core.esfuerzos")
local P = require("core.poly")
local LA = require("core.linalg")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"

local R = { id = "fuerzas", nombre = "Método de las fuerzas" }
R.cortante = true

local abs, floor, max, sqrt, log10 = math.abs, math.floor, math.max, math.sqrt, math.log10
local format, concat = string.format, table.concat

local TOL = 1e-6      -- tolerancia relativa de las comprobaciones
local RUIDO = 1e-9    -- |v| <= RUIDO*escala se muestra 0
local MAX_G = 12      -- grado maximo admitido
local DET_G = 4       -- con mas redundantes no se detalla cada δ
-- Con cortante hay un tercer caso: sin V (indice 3). El 1 lo cuenta todo.
local ITEMS_TERM = { "M y N", "Solo M" }
local ITEMS_V = { "M, N y V", "Solo M", "M y N (sin V)" }
local function hay_V(modelo)
  for _, b in ipairs(modelo.barras) do
    if b.GAs then return true end
  end
  return false
end

---------------------------------------------------------------------- formato
-- (mismas reglas que rigidez.lua, donde son locales)
local function num(v)
  if v ~= v or v == math.huge or v == -math.huge then return "?" end
  if v == 0 then return "0" end
  local a = abs(v)
  if a < 1e-3 or a >= 999999.5 then
    local m, ex = format("%.4e", v):match("^(.-)e(.*)$")
    m = m:gsub("0+$", ""):gsub("%.$", "")
    return m .. "e" .. tostring(tonumber(ex))
  end
  local dec = max(0, 4 - floor(log10(a)))
  local s = format("%." .. dec .. "f", v)
  if dec > 0 then s = s:gsub("0+$", ""):gsub("%.$", "") end
  return s
end

local function limpio(v, esc)
  if abs(v) <= RUIDO * esc then return 0 end
  return v
end

local function par(v)
  local s = num(v)
  if s:sub(1, 1) == "-" then return "(" .. s .. ")" end
  return s
end

---------------------------------------------------------------------- bloques
local function add(B, t, s) B[#B + 1] = { t = t, s = s } end
local function H(B, s) add(B, "h", s) end
local function Pf(B, s) add(B, "p", s) end
local function Ec(B, s) add(B, "ec", s) end
local function Tab(B, cab, filas) B[#B + 1] = { t = "tab", cab = cab, filas = filas } end
local function Mat(B, s, u, fil, col, m) B[#B + 1] = { t = "mat", s = s, u = u, fil = fil, col = col, m = m } end

---------------------------------------------------------------------- incognitas
-- Lista de incognitas en el orden de los items: reacciones de fuerza, reacciones de momento,
-- momentos de extremo y axiales.
local function incognitas(modelo, eq)
  local t = {}
  local function mete(x) t[#t + 1] = x end
  for i = 1, eq.nn do
    for k = 1, 2 do
      local col = eq.colr[i][k]
      if col > 0 then mete({ col = col, tipo = "r", nodo = i, k = k, etq = (k == 1 and "Rx" or "Ry") .. " de nodo " .. i }) end
    end
  end
  for i = 1, eq.nn do
    local col = eq.colr[i][3]
    if col > 0 then mete({ col = col, tipo = "r", nodo = i, k = 3, momento = true, etq = "M de nodo " .. i }) end
  end
  for e = 1, eq.nb do
    for k = 2, 3 do
      local col = eq.colb[e][k]
      if col > 0 then
        local ex = k == 2 and "i" or "j"
        mete({ col = col, tipo = "m", barra = e, ext = ex, momento = true, etq = "M en " .. ex .. " de barra " .. e })
      end
    end
  end
  for e = 1, eq.nb do
    mete({ col = eq.colb[e][1], tipo = "n", barra = e, etq = "N de barra " .. e })
  end
  return t
end

-- Orden en que se intenta liberar: en cada grupo primero la ultima; en las reacciones, antes los
-- nodos intermedios (dos barras o mas), que en una viga continua son los apoyos interiores.
local function prioridad(modelo, inc)
  local deg = {}
  for _, b in ipairs(modelo.barras) do
    deg[b.ni] = (deg[b.ni] or 0) + 1
    deg[b.nj] = (deg[b.nj] or 0) + 1
  end
  local orden = {}
  local function grupo(cond)
    for i = #inc, 1, -1 do
      if cond(inc[i]) then orden[#orden + 1] = i end
    end
  end
  grupo(function(x) return x.tipo == "r" and x.k < 3 and deg[x.nodo] >= 2 end)
  grupo(function(x) return x.tipo == "r" and x.k < 3 and deg[x.nodo] < 2 end)
  grupo(function(x) return x.tipo == "r" and x.k == 3 and deg[x.nodo] >= 2 end)
  grupo(function(x) return x.tipo == "r" and x.k == 3 and deg[x.nodo] < 2 end)
  grupo(function(x) return x.tipo == "m" end)
  grupo(function(x) return x.tipo == "n" end)
  return orden
end

-- Conserva, en el orden dado, las columnas independientes. Devuelve conservada[item] y cuantas.
local function independientes(eq, inc, lista)
  local n = eq.n_ec
  local base, usada, nb = {}, {}, 0
  for _, i in ipairs(lista) do
    if nb == n then break end
    local col, v, mx = inc[i].col, {}, 0
    for f = 1, n do v[f] = eq.B[f][col]; mx = max(mx, abs(v[f])) end
    if mx > 0 then
      for f = 1, n do v[f] = v[f] / mx end
      for k = 1, nb do
        local bk = base[k]
        local fac = v[bk.p] / bk.v[bk.p]
        if fac ~= 0 then
          for f = 1, n do v[f] = v[f] - fac * bk.v[f] end
          v[bk.p] = 0
        end
      end
      local p, pv = 0, 1e-9
      for f = 1, n do
        if abs(v[f]) > pv then p, pv = f, abs(v[f]) end
      end
      if p > 0 then
        nb = nb + 1
        base[nb] = { v = v, p = p }
        usada[i] = true
      end
    end
  end
  return usada, nb
end

-- Redundantes vigentes (indices de item, ordenados) y si la eleccion pedida no sirvio.
local function redundantes(modelo, eq, inc, op)
  local g = eq.n_inc - eq.n_ec
  local pedido = op and op.red
  if pedido and #pedido > 0 then
    local es, n = {}, 0
    for _, i in ipairs(pedido) do
      if inc[i] and not es[i] then es[i] = true; n = n + 1 end
    end
    if n == g and #pedido == g then
      local resto = {}
      for i = 1, #inc do
        if not es[i] then resto[#resto + 1] = i end
      end
      local _, r = independientes(eq, inc, resto)
      if r == eq.n_ec then
        local red = {}
        for i = 1, #inc do if es[i] then red[#red + 1] = i end end
        return red, false
      end
    end
  end
  local orden, rev = prioridad(modelo, inc), {}
  for i = #orden, 1, -1 do rev[#rev + 1] = orden[i] end
  local usada = independientes(eq, inc, rev)
  local red = {}
  for i = 1, #inc do if not usada[i] then red[#red + 1] = i end end
  return red, pedido ~= nil and #pedido > 0
end

---------------------------------------------------------------------- estados
-- Fuerzas de extremo locales de la barra e a partir de las incognitas q (mas f de viga simple).
local function extremos(eq, e, q, f)
  local cb, L = eq.colb[e], eq.geo[e].L
  local N = q[cb[1]]
  local Mi = cb[2] > 0 and q[cb[2]] or 0
  local Mj = cb[3] > 0 and q[cb[3]] or 0
  local V = (Mi + Mj) / L
  local fl = { -N, V, Mi, N, -V, Mj }
  if f then for a = 1, 6 do fl[a] = fl[a] + f[a] end end
  return fl
end

-- N(x), M(x) por tramos de todas las barras (core.esfuerzos).
local function diagramas(modelo, eq, fl, cargas)
  local m, r = { barras = {} }, { barras = {} }
  for e, b in ipairs(modelo.barras) do
    local g = eq.geo[e]
    m.barras[e] = { E = b.E, A = b.A, I = b.I, GAs = b.GAs, cargas = cargas and cargas[e] or {} }
    r.barras[e] = { L = g.L, c = g.c, s = g.s, fl = fl[e], dl = { 0, 0, 0, 0, 0, 0 } }
  end
  E.construir(m, r)
  local t = {}
  for e = 1, eq.nb do t[e] = r.barras[e].tramos end
  return t
end

local function resolver_estado(C, col, rhs)
  local eq = C.eq
  local b = {}
  for f = 1, eq.n_ec do b[f] = col and -eq.B[f][col] or rhs[f] end
  local x = assert(LA.solve(C.Bp, b, eq.n_ec))
  local q = {}
  for c = 1, eq.n_inc do q[c] = 0 end
  local mx = 1
  for k = 1, eq.n_ec do mx = max(mx, abs(x[k])) end
  for k = 1, eq.n_ec do
    q[C.basicas[k]] = abs(x[k]) > 1e-12 * mx and x[k] or 0
  end
  if col then q[col] = 1 end
  return q
end

---------------------------------------------------------------------- flexibilidades
local function integral(a, b, x0, x1)
  local p = P.integ(P.mul(a, b))
  return P.eval(p, x1) - P.eval(p, x0)
end

local NOMGDL = { "u", "v", "θ" }

-- Aportes a δkj (j >= 1) o a δk0 (j = 0), en unidades internas: { {nombre, valor}, ... }.
-- solo_m: en las barras de marco no se cuenta N.
local function aportes(C, k, j, solo_m)
  local modelo, eq = C.modelo, C.eq
  local sk, sj = C.est[k], C.est[j]
  local t = {}
  local function mete(nom, v)
    if v ~= 0 then t[#t + 1] = { nom, v } end
  end
  for e, b in ipairs(modelo.barras) do
    local g = eq.geo[e]
    local bi = g.ri and g.rj
    local Em, Am, Im = Elem.props(b, g.L)
    local m = { -sk.fl[e][3], sk.fl[e][2] }
    local n = { -sk.fl[e][1] }
    local axial = bi or not solo_m
    if not bi then
      local v = 0
      for _, tr in ipairs(sj.tr[e]) do v = v + integral(m, tr.M, tr.x0, tr.x1) end
      mete("B" .. e .. " (M)", v / (Em * Im))
    end
    if axial and n[1] ~= 0 then
      local v = 0
      for _, tr in ipairs(sj.tr[e]) do v = v + integral(n, tr.N, tr.x0, tr.x1) end
      mete("B" .. e .. " (N)", v / (Em * Am))
    end
    -- cortante: vk es constante (estado sin cargas)
    local vk = { sk.fl[e][2] }
    if b.GAs and not C.sin_V and vk[1] ~= 0 then
      local v = 0
      for _, tr in ipairs(sj.tr[e]) do v = v + integral(vk, tr.V, tr.x0, tr.x1) end
      mete("B" .. e .. " (V)", v / b.GAs)
    end
    if j == 0 then
      local du, dg = 0, 0
      for _, q in ipairs(b.cargas or {}) do
        if q.t == "T" then
          local eps, kap = Elem.termica(q)
          du = du + n[1] * eps * g.L
          if not bi then dg = dg + integral(m, { kap }, 0, g.L) end
        end
      end
      mete("B" .. e .. " (Δu)", du)
      mete("B" .. e .. " (Δg)", dg)
    end
  end
  for i = 1, eq.nn do
    local ap = modelo.nodos[i].apoyo
    for d = 1, 3 do
      local col = eq.colr[i][d]
      if col > 0 then
        local fijo = ap[({ "ux", "uy", "rz" })[d]]
        local rk = sk.q[col]
        if not fijo then
          mete("resorte " .. NOMGDL[d] .. i, rk * sj.q[col] / ap[({ "kx", "ky", "kr" })[d]])
        elseif j == 0 then
          mete("asent. " .. NOMGDL[d] .. i, -rk * (ap[({ "dx", "dy", "drz" })[d]] or 0))
        end
      end
    end
  end
  return t
end

local function suma(t)
  local s, a = 0, 0
  for _, x in ipairs(t) do s = s + x[2]; a = a + abs(x[2]) end
  return s, a
end

-- δ, δ0 y X. Devuelve nil si δ es singular.
local function compatibilidad(C, solo_m)
  local g = C.g
  local D, d0 = {}, {}
  for k = 1, g do D[k] = {} end
  for k = 1, g do
    for j = k, g do
      local v = suma(aportes(C, k, j, solo_m))
      D[k][j], D[j][k] = v, v
    end
    local v, a = suma(aportes(C, k, 0, solo_m))
    d0[k] = limpio(v, a)
  end
  local esc = {}
  for k = 1, g do
    if D[k][k] <= 0 then return nil end
    if solo_m and D[k][k] <= 1e-12 * suma(aportes(C, k, k, false)) then return nil end
    esc[k] = 1 / sqrt(D[k][k])
  end
  local A, b = {}, {}
  for k = 1, g do
    A[k] = {}
    for j = 1, g do
      D[k][j] = limpio(D[k][j], 1 / (esc[k] * esc[j]))
      A[k][j] = D[k][j] * esc[k] * esc[j]
    end
    b[k] = -d0[k] * esc[k]
  end
  local y = LA.solve(A, b, g)
  if not y then return nil end
  local X = {}
  for k = 1, g do X[k] = y[k] * esc[k] end
  return D, d0, X
end

---------------------------------------------------------------------- contexto
local function calcular(modelo, res, u, op)
  local eq = assert(S.equilibrio(modelo))
  local inc = incognitas(modelo, eq)
  local red, mala = redundantes(modelo, eq, inc, op)
  local C = { modelo = modelo, res = res, u = u, eq = eq, inc = inc, red = red, g = #red,
    mal_red = mala, est = {} }

  -- matriz primaria
  local quitada = {}
  for k = 1, C.g do quitada[inc[red[k]].col] = true end
  local basicas = {}
  for c = 1, eq.n_inc do
    if not quitada[c] then basicas[#basicas + 1] = c end
  end
  C.basicas = basicas
  local Bp = {}
  for f = 1, eq.n_ec do
    Bp[f] = {}
    for k = 1, eq.n_ec do Bp[f][k] = eq.B[f][basicas[k]] end
  end
  C.Bp = Bp

  -- estado 0: cargas de barra como viga simple (la temperatura no da fuerzas aqui)
  local cargas, fs, rhs = {}, {}, {}
  for f = 1, eq.n_ec do rhs[f] = 0 end
  for i, n in ipairs(modelo.nodos) do
    local c = n.carga or {}
    local val = { c.fx or 0, c.fy or 0, c.mz or 0 }
    for d = 1, 3 do
      local f = eq.fila[i][d]
      if f > 0 then rhs[f] = -val[d] end
    end
  end
  for e, b in ipairs(modelo.barras) do
    local g = eq.geo[e]
    local cg = {}
    for _, q in ipairs(b.cargas or {}) do
      if q.t ~= "T" then cg[#cg + 1] = q end
    end
    cargas[e] = cg
    local Em, Am, Im = Elem.props(b, g.L)
    local _, fc = Elem.condensar(Elem.rigidez(Em, Am, Im, g.L),
      Elem.empotramiento({ E = b.E, A = b.A, I = b.I, cargas = cg }, g.L, g.c, g.s), true, true)
    fs[e] = fc
    local fg = Elem.a_global(fc, g.c, g.s)
    for d = 1, 3 do
      local fi, fj = eq.fila[b.ni][d], eq.fila[b.nj][d]
      if fi > 0 then rhs[fi] = rhs[fi] + fg[d] end
      if fj > 0 then rhs[fj] = rhs[fj] + fg[d + 3] end
    end
  end
  C.cargas = cargas
  local function estado(q, f, cg)
    local fl = {}
    for e = 1, eq.nb do fl[e] = extremos(eq, e, q, f and f[e]) end
    return { q = q, fl = fl, tr = diagramas(modelo, eq, fl, cg) }
  end
  C.est[0] = estado(resolver_estado(C, nil, rhs), fs, cargas)
  for k = 1, C.g do C.est[k] = estado(resolver_estado(C, inc[red[k]].col)) end

  -- compatibilidad
  local term = op and op.terminos and op.terminos[1]
  C.hayV = hay_V(modelo)
  C.solo_m = term == 2
  C.sin_V = C.hayV and (term == 2 or term == 3) or false
  local D, d0, X
  if C.solo_m then
    D, d0, X = compatibilidad(C, true)
    if not D then C.solo_m, C.sin_V, C.mal_term = false, false, true end
  end
  if not D then D, d0, X = compatibilidad(C, false) end
  assert(D, "La matriz de flexibilidad es singular.")
  C.D, C.d0, C.X = D, d0, X

  -- superposicion
  local q, fl = {}, {}
  for c = 1, eq.n_inc do
    local v = C.est[0].q[c]
    for k = 1, C.g do v = v + X[k] * C.est[k].q[c] end
    q[c] = v
  end
  for e = 1, eq.nb do
    fl[e] = {}
    for a = 1, 6 do
      local v = C.est[0].fl[e][a]
      for k = 1, C.g do v = v + X[k] * C.est[k].fl[e][a] end
      fl[e][a] = v
    end
  end
  C.q, C.fl = q, fl

  -- escala de fuerzas para descartar el ruido
  local esc = 1e-6
  for e = 1, eq.nb do
    for a = 1, 6 do esc = max(esc, abs(res.barras[e].fl[a]), abs(C.est[0].fl[e][a])) end
  end
  for _, v in ipairs(rhs) do esc = max(esc, abs(v)) end
  C.escF = esc
  return C
end

---------------------------------------------------------------------- utilidades de capitulo
local function unX(C, k) return C.inc[C.red[k]].momento and C.u.uM or C.u.uF end
local function undesp(C, k) return C.inc[C.red[k]].momento and "rad" or LG.u end
local function etqX(C)
  local t = {}
  for k = 1, C.g do t[k] = "X" .. k end
  return t
end

-- Tabla de reacciones de un vector q; f = factor, esc = escala del ruido.
local function tabla_reac(B, C, q, f, esc)
  local eq, u = C.eq, C.u
  local filas = {}
  for i = 1, eq.nn do
    local fila, hay = { tostring(i) }, false
    for d = 1, 3 do
      local col = eq.colr[i][d]
      if col > 0 then
        hay = true
        fila[d + 1] = num(limpio(q[col], esc) * f)
      else
        fila[d + 1] = "-"
      end
    end
    if hay then filas[#filas + 1] = fila end
  end
  Tab(B, { "Nodo", "Rx [" .. u.uF .. "]", "Ry [" .. u.uF .. "]", "M [" .. u.uM .. "]" }, filas)
end

---------------------------------------------------------------------- 2. grado y redundantes
local function quitar(C, x)
  if x.tipo == "n" then return "se corta la barra " .. x.barra .. " (se libera su N)" end
  if x.tipo == "m" then
    return "se coloca una rótula en el extremo " .. x.ext .. " de la barra " .. x.barra
  end
  local ap = C.modelo.nodos[x.nodo].apoyo
  local nombre = ({ "horizontal", "vertical", "de giro" })[x.k]
  if not ap[({ "ux", "uy", "rz" })[x.k]] then
    return "se quita el resorte " .. nombre .. " del nodo " .. x.nodo
  end
  if x.k == 3 then return "se quita la restricción de giro del nodo " .. x.nodo end
  return "se quita el apoyo " .. nombre .. " del nodo " .. x.nodo
end

local function cap_grado(C)
  local eq = C.eq
  local B = {}
  if C.mal_red then
    add(B, "mal", "Las redundantes elegidas no sirven (la primaria sería un mecanismo o no son "
      .. C.g .. "). Se usa la elección automática.")
  end
  H(B, "Grado de hiperestaticidad")
  Ec(B, "incógnitas de fuerza = " .. eq.n_inc)
  Ec(B, "ecuaciones de equilibrio = " .. eq.n_ec)
  Ec(B, "g = " .. eq.n_inc .. " − " .. eq.n_ec .. " = " .. C.g)
  Pf(B, "Incógnitas: N y momentos de extremo de cada barra, y las reacciones.")
  H(B, "Redundantes y estructura primaria")
  for k = 1, C.g do
    local x = C.inc[C.red[k]]
    Pf(B, "X" .. k .. " = " .. x.etq .. ": " .. quitar(C, x) .. ".")
    if x.tipo == "n" then
      for _, q in ipairs(C.cargas[x.barra]) do
        local kx = Elem.comp_local(q.dir, eq.geo[x.barra].c, eq.geo[x.barra].s)
        if q.t ~= "M" and q.t ~= "m" and abs(kx) > 1e-9 then
          Pf(B, "La barra " .. x.barra .. " tiene carga axial: X" .. k
            .. " es su N sin la parte de la carga repartida como viga simple.")
          break
        end
      end
    end
  end
  H(B, "Estabilidad de la primaria")
  Pf(B, "Sin las redundantes quedan " .. #C.basicas .. " incógnitas y " .. eq.n_ec
    .. " ecuaciones independientes.")
  add(B, "ok", "La estructura primaria es estable e isostática.")
  Pf(B, "Sentido positivo de X: reacciones a la derecha, arriba y antihorario; N a tracción; "
    .. "momentos de extremo antihorarios sobre la barra.")
  return B
end

---------------------------------------------------------------------- 3. estados
local function cap_estado0(C)
  local u, F, eq = C.u, C.u.F, C.eq
  local s, esc = C.est[0], C.escF
  local B = {}
  Pf(B, "Estructura primaria con las cargas y X = 0. Las barras cargadas pasan sus cargas a los "
    .. "nodos como vigas simples.")
  H(B, "Fuerzas de extremo")
  local filas = {}
  for e = 1, eq.nb do
    local f = s.fl[e]
    filas[e] = { tostring(e), num(limpio(-f[1], esc) * F), num(limpio(f[4], esc) * F),
      num(limpio(-f[3], esc) * F), num(limpio(f[6], esc) * F) }
  end
  Tab(B, { "Barra", "N(i)", "N(j)", "M(i)", "M(j)" }, filas)
  Pf(B, "N en " .. u.uF .. " (tracción +), M en " .. u.uM .. " (+ tracciona la cara −y local).")
  H(B, "Reacciones")
  tabla_reac(B, C, s.q, F, esc)
  H(B, "Momento M0(x)")
  Pf(B, "x en " .. LG.u .. " desde el nodo i; M0 en " .. u.uM .. ".")
  local hay = false
  for e = 1, eq.nb do
    local L = eq.geo[e].L
    for _, tr in ipairs(s.tr[e]) do
      local p, nz = {}, false
      for i = 1, #tr.M do
        p[i] = limpio(tr.M[i] * L ^ (i - 1), esc) ~= 0 and tr.M[i] * F or 0
        if p[i] ~= 0 then nz = true end
      end
      if nz then
        local txt = P.tostring_sig(p, "x", 4, false, L)
        if #txt <= 60 then
          hay = true
          Ec(B, "B" .. e .. " [" .. num(tr.x0) .. ", " .. num(tr.x1) .. "]: M0 = " .. txt)
        end
      end
    end
  end
  if not hay then Pf(B, "No hay ecuaciones de M0 que mostrar.") end
  if C.hayV then
    H(B, "Cortante V0(x)")
    Pf(B, "x en " .. LG.u .. " desde el nodo i; V0 en " .. u.uF .. ".")
    for e = 1, eq.nb do
      local L = eq.geo[e].L
      for _, tr in ipairs(s.tr[e]) do
        local p, nz = {}, false
        for i = 1, #tr.V do
          p[i] = limpio(tr.V[i] * L ^ (i - 1), esc) ~= 0 and tr.V[i] * F or 0
          if p[i] ~= 0 then nz = true end
        end
        local txt = nz and P.tostring_sig(p, "x", 4, false, L)
        if txt and #txt <= 60 then
          Ec(B, "B" .. e .. " [" .. num(tr.x0) .. ", " .. num(tr.x1) .. "]: V0 = " .. txt)
        end
      end
    end
  end
  return B
end

local function cap_estadok(C, k)
  local u, eq = C.u, C.eq
  local s = C.est[k]
  local B = {}
  local x = C.inc[C.red[k]]
  Pf(B, "Primaria sin cargas y con X" .. k .. " = 1 " .. unX(C, k) .. " (" .. x.etq .. ").")
  local esc = 1
  for _, v in ipairs(s.q) do esc = max(esc, abs(v)) end
  H(B, "Fuerzas de extremo")
  local filas = {}
  for e = 1, eq.nb do
    local f = s.fl[e]
    filas[e] = { tostring(e), num(limpio(-f[1], esc)), num(limpio(-f[3], esc)), num(limpio(f[6], esc)) }
    if C.hayV then filas[e][5] = num(limpio(f[2], esc)) end
  end
  Tab(B, { "Barra", "n" .. k, "m" .. k .. "(i)", "m" .. k .. "(j)", C.hayV and ("v" .. k) or nil }, filas)
  Pf(B, "Valores en " .. u.uF .. " y " .. u.uM .. " por X" .. k .. " = 1 " .. unX(C, k)
    .. ". Entre i y j, m" .. k .. " varía linealmente.")
  H(B, "Reacciones")
  tabla_reac(B, C, s.q, 1, esc)
  return B
end

---------------------------------------------------------------------- 4. flexibilidades
-- Un δkj (j >= 0) con sus aportes, en unidades de presentacion.
local function detalle(B, C, k, j)
  local div = j == 0 and 1 or C.u.F
  local t = aportes(C, k, j, C.solo_m)
  local total, mag = suma(t)
  if j > 0 then mag = sqrt(C.D[k][k] * C.D[j][j]) end
  local nom = "δ" .. k .. j
  H(B, nom)
  local partes = {}
  for _, x in ipairs(t) do
    if abs(x[2]) > 1e-10 * mag then
      Ec(B, x[1] .. ": " .. num(x[2] / div))
      partes[#partes + 1] = par(x[2] / div)
    end
  end
  local v = num(limpio(total, mag) / div)
  local un = undesp(C, k) .. (j > 0 and ("/" .. unX(C, j)) or "")
  if #partes > 1 then
    Ec(B, nom .. " = " .. concat(partes, " + ") .. " = " .. v .. " " .. un)
  else
    Ec(B, nom .. " = " .. v .. " " .. un)
  end
end

local function matriz_D(C)
  local m = {}
  for k = 1, C.g do
    m[k] = {}
    for j = 1, C.g do m[k][j] = C.D[k][j] / C.u.F end
  end
  return m
end

local function vector(v, f)
  local m = {}
  for k = 1, #v do m[k] = { v[k] == 0 and 0 or v[k] * f } end
  return m
end

local function cap_flex(C)
  local g = C.g
  local B = {}
  if C.mal_term then
    add(B, "mal", "Con \"Solo M\" la matriz δ es singular (alguna redundante no produce flexión). "
      .. "Se usa \"M y N\".")
  end
  Pf(B, C.solo_m and ("Solo M: en las barras de marco se desprecia N" .. (C.hayV and " y V" or "")
      .. "; las de cercha usan N.")
    or C.sin_V and "M y N: se desprecia el cortante."
    or C.hayV and "M, N y V: flexión, axial y cortante."
    or "M y N: se cuentan la flexión y la deformación axial.")
  local V = C.hayV and not C.sin_V
  Ec(B, "δkj = Σ∫mk·mj/EI dx + Σnk·nj·L/EA + Σrk·rj/kres" .. (V and " + Σ∫vk·vj/(G·As) dx" or ""))
  Ec(B, "δk0 = Σ∫mk·M0/EI dx + Σ∫nk·N0/EA dx + Σrk·R0/kres + Σ∫(nk·α·Δu + mk·κ)dx − Σrk·Δapoyo"
    .. (V and " + Σ∫vk·V0/(G·As) dx" or ""))
  Pf(B, "Las integrales de polinomios son exactas. Solo se listan los aportes no nulos.")
  if g <= DET_G then
    for k = 1, g do
      for j = k, g do detalle(B, C, k, j) end
      detalle(B, C, k, 0)
    end
  else
    Pf(B, "Con g = " .. g .. " no se detalla cada término: se muestra un ejemplo.")
    detalle(B, C, 1, 1)
    detalle(B, C, 1, 0)
  end
  H(B, "Matriz δ y vector δ0")
  Mat(B, "δ", LG.u .. ", rad por unidad de X", etqX(C), etqX(C), matriz_D(C))
  Mat(B, "δ0", LG.u .. ", rad", etqX(C), { "" }, vector(C.d0, 1))
  return B
end

---------------------------------------------------------------------- 5. compatibilidad
local function cap_compat(C)
  local g, u, F = C.g, C.u, C.u.F
  local B = {}
  Pf(B, "El desplazamiento en cada redundante de la primaria debe ser el real:")
  Ec(B, "δ·X = −δ0")
  Mat(B, "δ", LG.u .. ", rad por unidad de X", etqX(C), etqX(C), matriz_D(C))
  Mat(B, "−δ0", LG.u .. ", rad", etqX(C), { "" }, vector(C.d0, -1))
  if g <= DET_G then
    H(B, "Ecuaciones")
    for k = 1, g do
      local t = {}
      for j = 1, g do
        if C.D[k][j] ~= 0 then t[#t + 1] = par(C.D[k][j] / F) .. "·X" .. j end
      end
      Ec(B, concat(t, " + ") .. " = " .. num(C.d0[k] == 0 and 0 or -C.d0[k]))
    end
  end
  H(B, "Solución")
  Pf(B, "Se resuelve por eliminación de Gauss.")
  local filas = {}
  for k = 1, g do
    filas[k] = { "X" .. k, C.inc[C.red[k]].etq, num(limpio(C.X[k], C.escF) * F), unX(C, k) }
  end
  Tab(B, { "X", "Incógnita", "Valor", "Unidad" }, filas)
  return B
end

---------------------------------------------------------------------- 6. superposicion
local function cap_superp(C)
  local g, u, F, eq = C.g, C.u, C.u.F, C.eq
  local esc = C.escF
  local B = {}
  Ec(B, "efecto = estado 0 + Σ Xk·estado k")
  if g <= DET_G and eq.nb <= 8 then
    H(B, "Momentos de extremo")
    for e = 1, eq.nb do
      local geo = eq.geo[e]
      for _, x in ipairs({ { "i", 3, -1, geo.ri }, { "j", 6, 1, geo.rj } }) do
        if not x[4] then
          local a, sig = x[2], x[3]
          local t = { num(limpio(sig * C.est[0].fl[e][a], esc) * F) }
          for k = 1, g do
            local m = limpio(sig * C.est[k].fl[e][a], 1)
            if m ~= 0 then t[#t + 1] = par(limpio(C.X[k], esc) * F) .. "·" .. par(m) end
          end
          local v = num(limpio(sig * C.fl[e][a], esc) * F)
          local s = concat(t, " + ")
          if #t > 1 then s = s .. " = " .. v else s = v end
          Ec(B, "B" .. e .. " M(" .. x[1] .. ") = " .. s)
        end
      end
    end
  end
  H(B, "Fuerzas de extremo")
  local filas = {}
  for e = 1, eq.nb do
    local f = C.fl[e]
    local function v(x) return num(limpio(x, esc) * F) end
    filas[#filas + 1] = { tostring(e), "i", v(-f[1]), v(f[2]), v(-f[3]) }
    filas[#filas + 1] = { tostring(e), "j", v(f[4]), v(-f[5]), v(f[6]) }
  end
  Tab(B, { "Barra", "Ext.", "N [" .. u.uF .. "]", "V [" .. u.uF .. "]", "M [" .. u.uM .. "]" }, filas)
  H(B, "Reacciones")
  tabla_reac(B, C, C.q, F, esc)
  Pf(B, "Positivas: a la derecha, hacia arriba y antihorario.")
  return B
end

---------------------------------------------------------------------- 7. comprobacion
local function cap_comprob(C)
  local eq, res = C.eq, C.res
  local B = {}
  -- diferencias separadas en fuerzas (1) y momentos (2)
  local dif, ref = { 0, 0 }, { 0, 0 }
  local function cotejar(tipo, a, b)
    dif[tipo] = max(dif[tipo], abs(a - b))
    ref[tipo] = max(ref[tipo], abs(b))
    return abs(a - b) <= TOL * C.escF
  end
  local bien, rbien = {}, true
  for e = 1, eq.nb do
    bien[e] = true
    for a = 1, 6 do
      if not cotejar((a % 3 == 0) and 2 or 1, C.fl[e][a], res.barras[e].fl[a]) then bien[e] = false end
    end
  end
  for i = 1, eq.nn do
    local r = res.reac[i]
    for d = 1, 3 do
      local col = eq.colr[i][d]
      if col > 0 then
        local v = r and r[({ "rx", "ry", "mz" })[d]] or 0
        if not cotejar(d == 3 and 2 or 1, C.q[col], v) then rbien = false end
      end
    end
  end
  H(B, "Contra el método de rigidez")
  if C.solo_m or C.sin_V then
    local pct = 0
    for t = 1, 2 do
      if dif[t] > TOL * C.escF then pct = max(pct, 100 * dif[t] / max(ref[t], 1e-6 * C.escF)) end
    end
    Pf(B, C.solo_m and "Con \"Solo M\" se desprecia la deformación axial de los marcos; rigidez sí la incluye."
      or "Sin V se desprecia el cortante; rigidez sí lo incluye.")
    Pf(B, "Diferencia máxima: " .. num(pct) .. " % del mayor valor de su tipo (fuerza o momento).")
  else
    for e = 1, eq.nb do
      add(B, bien[e] and "ok" or "mal",
        "Barra " .. e .. (bien[e] and ": fuerzas de extremo iguales." or ": fuerzas de extremo distintas."))
    end
    add(B, rbien and "ok" or "mal", rbien and "Reacciones iguales." or "Reacciones distintas.")
  end
  return B
end

-- Redundantes automaticas: { {col = columna de S.equilibrio, etq}, ... }
local function automaticas(modelo, eq)
  local inc, t = incognitas(modelo, eq), {}
  for k, i in ipairs((redundantes(modelo, eq, inc))) do t[k] = inc[i] end
  return t
end

-- Lo usan castigliano.lua (docs/memoria.md §12) y punto.lua (§14)
R.base = {
  automaticas = automaticas,
  num = num, par = par, limpio = limpio, H = H, Pf = Pf, Ec = Ec, Tab = Tab, Mat = Mat, add = add,
  calcular = calcular, integral = integral, unX = unX, etqX = etqX, tabla_reac = tabla_reac,
  cap_grado = cap_grado, cap_compat = cap_compat, cap_superp = cap_superp, cap_comprob = cap_comprob,
  MAX_G = MAX_G, DET_G = DET_G, TOL = TOL, RUIDO = RUIDO, hay_V = hay_V, ITEMS_V = ITEMS_V,
}

---------------------------------------------------------------------- API
function R.aplica(modelo, res)
  if not res then return false, "Primero hay que poder resolver la estructura." end
  local g = res.clasif.grado
  if g < 1 then return false, "La estructura es isostática: basta con el equilibrio." end
  if g > MAX_G then return false, "Grado " .. g .. ": este método admite hasta " .. MAX_G .. "." end
  return true
end

function R.opciones(modelo, res, op)
  if not R.aplica(modelo, res) then return {} end
  local eq = assert(S.equilibrio(modelo))
  local inc = incognitas(modelo, eq)
  local red = redundantes(modelo, eq, inc, op)
  local items = {}
  for i, x in ipairs(inc) do items[i] = x.etq end
  local term = 1
  local conV = hay_V(modelo)
  local pedido = op and op.terminos and op.terminos[1]
  if pedido == 3 and conV then term = 3
  elseif pedido == 2 then
    -- solo aqui hace falta calcular, para saber si "Solo M" sirve
    local u = { F = 1 }
    if calcular(modelo, res, u, op).solo_m then term = 2 end
  end
  local items_t = {}
  for i, s in ipairs(conV and ITEMS_V or ITEMS_TERM) do items_t[i] = s end
  return {
    { id = "red", titulo = "Redundantes", items = items, n = #red, sel = red },
    { id = "terminos", titulo = "Términos", items = items_t, n = 1, sel = { term } },
  }
end

local function cap_datos(C)
  return Rig.generar(C.modelo, C.res, C.u).caps[1].bloques()
end

-- Solo arma los titulos; el contexto se calcula al abrir el primer capitulo que lo necesite.
function R.generar(modelo, res, u, op)
  local C
  local function ctx()
    if not C then C = calcular(modelo, res, u, op) end
    return C
  end
  local caps = {}
  local function cap(titulo, fn, arg)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(ctx(), arg) end }
  end
  caps[1] = { titulo = "Datos", bloques = function()
    return cap_datos({ modelo = modelo, res = res, u = u })
  end }
  cap("Grado y redundantes", cap_grado)
  cap("Estado 0 (cargas)", cap_estado0)
  for k = 1, res.clasif.grado do cap("Estado X" .. k .. " = 1", cap_estadok, k) end
  cap("Flexibilidades", cap_flex)
  cap("Compatibilidad y solución", cap_compat)
  cap("Superposición", cap_superp)
  cap("Comprobación", cap_comprob)

  local doc = { metodo = R.nombre, caps = caps }
  -- sistema δ·X = −δ0 en unidades internas (boton CAS)
  doc.sistema = function()
    local c = ctx()
    local A, b, x, etq, clase = {}, {}, {}, {}, {}
    for k = 1, c.g do
      A[k] = {}
      for j = 1, c.g do A[k][j] = c.D[k][j] end
      b[k] = c.d0[k] == 0 and 0 or -c.d0[k]
      x[k] = c.X[k]
      etq[k] = "X" .. k
      clase[k] = c.inc[c.red[k]].momento and 2 or 1
    end
    return { A = A, b = b, x = x, etq = etq, clase = clase }
  end
  return doc
end

return R
