-- metodos/henneberg.lua: matriz de equilibrio B·q = −P y metodo de Henneberg (sustitucion de
-- barras) en cerchas complejas (docs/memoria.md §1, §2, §5, §16 y §18).
-- Cercha pura: B se arma con metodos/cercha.lua (2 filas por nudo). Lo demas: S.equilibrio, con las
-- cargas de barra como viga simple (igual que en fuerzas.lua). res solo sirve para comparar.
local LG = require("core.largo")
local S = require("core.solver")
local Elem = require("core.elemento")
local LA = require("core.linalg")
local C = require("metodos.cercha")
local F = require("metodos.fuerzas")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"

local Fb = F.base
local num, par, limpio = Fb.num, Fb.par, Fb.limpio
local add, H, Pf, Ec, Tab, Mat = Fb.add, Fb.H, Fb.Pf, Fb.Ec, Fb.Tab, Fb.Mat

local abs, max, sqrt = math.abs, math.max, math.sqrt
local concat, sort = table.concat, table.sort

local R = { id = "henneberg", nombre = "Matriz de equilibrio y Henneberg" }
R.cortante = "nulo"

local MAX_SIS = 12
local MAX_COL = 30
-- tope de la busqueda: cada intento es un recorrido nudo a nudo (unas 400 operaciones con 20 nudos)
R.MAX_INTENTOS = 1500
local COL = 1e-9   -- seno minimo entre dos direcciones (como en cercha.lua)
local REG = 1e-7   -- la sustituta debe alargarse en el mecanismo de la cercha sin la barra a

function R.aplica(modelo, res)
  if not res or not res.clasif then return false, "Primero hay que poder resolver la estructura." end
  local eq, err = S.equilibrio(modelo)
  if not eq then return false, err.msg end
  return true
end

---------------------------------------------------------------------- matriz
local function es_cercha(eq)
  for e = 1, eq.nb do
    if not (eq.geo[e].ri and eq.geo[e].rj) then return false end
  end
  return true
end

local function matriz_cercha(cer)
  local nn, nb = #cer.nodos, #cer.barras
  local n_ec, n_inc = 2 * nn, nb + #cer.apoyos
  local A = LA.mat(n_ec, n_inc)
  for e, b in ipairs(cer.barras) do
    A[2 * b.ni - 1][e], A[2 * b.ni][e] = b.c, b.s
    A[2 * b.nj - 1][e], A[2 * b.nj][e] = -b.c, -b.s
  end
  local col, fil, clase, p = {}, {}, {}, {}
  for e, b in ipairs(cer.barras) do col[e], clase[e] = "N" .. b.id, 1 end
  for a, ap in ipairs(cer.apoyos) do
    A[2 * ap.nodo - 2 + ap.dir][nb + a] = 1
    col[nb + a], clase[nb + a] = ap.sim, 1
  end
  for i, n in ipairs(cer.nodos) do
    fil[2 * i - 1], fil[2 * i] = "ΣFx" .. i, "ΣFy" .. i
    p[2 * i - 1], p[2 * i] = n.px, n.py
  end
  return { A = A, p = p, n_ec = n_ec, n_inc = n_inc, fil = fil, col = col, clase = clase }
end

-- q de rigidez en el orden de las columnas
local function q_rigidez_cercha(cer, res)
  local q = {}
  for e, b in ipairs(cer.barras) do q[e] = -res.barras[b.id].fl[1] - b.di end
  for a, ap in ipairs(cer.apoyos) do
    local r = res.reac[ap.nodo]
    q[#cer.barras + a] = r and (ap.dir == 1 and r.rx or r.ry) or 0
  end
  return q
end

local function matriz_general(modelo, res, eq)
  local M = { A = eq.B, n_ec = eq.n_ec, n_inc = eq.n_inc, fil = {}, col = {}, clase = {}, p = {},
    axial = {} }
  local NOMF, NOMR = { "ΣFx", "ΣFy", "ΣM" }, { "Rx", "Ry", "M" }
  local qr = {}
  for f = 1, eq.n_ec do M.p[f] = 0 end
  for i, n in ipairs(modelo.nodos) do
    local c = n.carga or {}
    local val = { c.fx or 0, c.fy or 0, c.mz or 0 }
    for d = 1, 3 do
      local f = eq.fila[i][d]
      if f > 0 then M.fil[f], M.p[f] = NOMF[d] .. i, val[d] end
      local k = eq.colr[i][d]
      if k > 0 then
        M.col[k], M.clase[k] = NOMR[d] .. i, d == 3 and 2 or 1
        local r = res.reac[i]
        qr[k] = r and r[({ "rx", "ry", "mz" })[d]] or 0
      end
    end
  end
  for e, b in ipairs(modelo.barras) do
    local g, cb = eq.geo[e], eq.colb[e]
    local cargas = {}
    for _, q in ipairs(b.cargas or {}) do
      if q.t ~= "T" then cargas[#cargas + 1] = q end
    end
    local Em, Am, Im = Elem.props(b, g.L)
    local _, fc = Elem.condensar(Elem.rigidez(Em, Am, Im, g.L),
      Elem.empotramiento({ E = b.E, A = b.A, I = b.I, cargas = cargas }, g.L, g.c, g.s), true, true)
    if #cargas > 0 then M.cargas = true end
    -- fuerzas de la viga simple sobre los nudos = −fc
    local fg = Elem.a_global(fc, g.c, g.s)
    for d = 1, 3 do
      local fi, fj = eq.fila[b.ni][d], eq.fila[b.nj][d]
      if fi > 0 then M.p[fi] = M.p[fi] - fg[d] end
      if fj > 0 then M.p[fj] = M.p[fj] - fg[d + 3] end
    end
    local fl = res.barras[e].fl
    M.col[cb[1]], M.clase[cb[1]], qr[cb[1]] = "N" .. e, 1, fc[1] - fl[1]
    if cb[2] > 0 then M.col[cb[2]], M.clase[cb[2]], qr[cb[2]] = "Mi" .. e, 2, fl[3] - fc[3] end
    if cb[3] > 0 then M.col[cb[3]], M.clase[cb[3]], qr[cb[3]] = "Mj" .. e, 2, fl[6] - fc[6] end
    if abs(fc[1]) > 0 or abs(fc[4]) > 0 then
      M.axial[#M.axial + 1] = { e = e, col = cb[1], di = -fc[1], dj = fc[4] }
    end
  end
  return M, qr
end

local function determinante(A, n)
  local M = {}
  for i = 1, n do
    M[i] = {}
    for j = 1, n do M[i][j] = A[i][j] end
  end
  local det = 1
  for k = 1, n do
    local p = k
    for i = k + 1, n do if abs(M[i][k]) > abs(M[p][k]) then p = i end end
    if p ~= k then M[p], M[k], det = M[k], M[p], -det end
    local piv = M[k][k]
    det = det * piv
    if piv == 0 then return 0 end
    for i = k + 1, n do
      local f = M[i][k] / piv
      if f ~= 0 then
        for j = k, n do M[i][j] = M[i][j] - f * M[k][j] end
      end
    end
  end
  return det
end

---------------------------------------------------------------------- busqueda
-- Recorrido nudo a nudo solo con la geometria (lo mismo que C.progresivo, sin fuerzas ni tablas
-- nuevas). Incognitas 1..nu: barras y, si r ~= 3, reacciones; nu + 1: la barra sustituta.
local function preparar_busqueda(cer)
  local P = { nn = #cer.nodos, ni = {}, nj = {}, cx = {}, cy = {}, inc = {}, hecho = {}, cuenta = {},
    marca = 0, intentos = 0, ops = 0 }
  for n = 1, P.nn do P.inc[n] = {} end
  local function mete(ni, nj, cx, cy)
    local k = #P.ni + 1
    P.ni[k], P.nj[k], P.cx[k], P.cy[k] = ni, nj, cx, cy
    local l = P.inc[ni]; l[#l + 1] = k
    if nj > 0 then l = P.inc[nj]; l[#l + 1] = k end
  end
  for _, b in ipairs(cer.barras) do mete(b.ni, b.nj, b.c, b.s) end
  if #cer.apoyos ~= 3 then
    for _, ap in ipairs(cer.apoyos) do
      mete(ap.nodo, 0, ap.dir == 1 and 1 or 0, ap.dir == 2 and 1 or 0)
    end
  end
  P.nu = #P.ni
  return P
end

-- ¿se resuelve todo al quitar la barra a y, si p, poner la barra p-q de direccion (bx, by)?
local function recorre(P, a, p, q, bx, by)
  P.intentos, P.marca = P.intentos + 1, P.marca + 1
  local m, hecho, cuenta, inc = P.marca, P.hecho, P.cuenta, P.inc
  local nb = P.nu + 1
  local quedan = P.nu - 1
  for n = 1, P.nn do cuenta[n] = #inc[n] end
  hecho[a] = m
  cuenta[P.ni[a]] = cuenta[P.ni[a]] - 1
  cuenta[P.nj[a]] = cuenta[P.nj[a]] - 1
  if p then
    P.ni[nb], P.nj[nb], P.cx[nb], P.cy[nb] = p, q, bx, by
    cuenta[p], cuenta[q] = cuenta[p] + 1, cuenta[q] + 1
    quedan = quedan + 1
  end
  local pila, t = {}, 0
  for n = P.nn, 1, -1 do t = t + 1; pila[t] = n end
  local ops = P.nn * 2
  while t > 0 do
    local n = pila[t]
    pila[t], t = nil, t - 1
    local c = cuenta[n]
    if c == 1 or c == 2 then
      local u, v
      local l = inc[n]
      for i = 1, #l do
        ops = ops + 1
        local k = l[i]
        if hecho[k] ~= m then
          if u then v = k else u = k end
        end
      end
      if p and hecho[nb] ~= m and (p == n or q == n) then
        if u then v = nb else u = nb end
      end
      if c == 1 or abs(P.cx[u] * P.cy[v] - P.cy[u] * P.cx[v]) > COL then
        for i = 1, c do
          local k = i == 1 and u or v
          hecho[k] = m
          quedan = quedan - 1
          local o = P.ni[k] == n and P.nj[k] or P.ni[k]
          if o > 0 then
            cuenta[o] = cuenta[o] - 1
            t = t + 1; pila[t] = o
          end
          ops = ops + 4
        end
        cuenta[n] = 0
      end
    end
  end
  P.ops = P.ops + ops
  return quedan == 0
end

-- pares de nudos no unidos, primero los que tocan nudos sin resolver y los mas cortos
local function pares(cer, sin, solo_sin)
  local unido = {}
  for _, b in ipairs(cer.barras) do
    unido[b.ni .. ":" .. b.nj], unido[b.nj .. ":" .. b.ni] = true, true
  end
  local l = {}
  for p = 1, #cer.nodos do
    for q = p + 1, #cer.nodos do
      local t = (sin[p] or sin[q]) and 0 or 1
      local a, b = cer.nodos[p], cer.nodos[q]
      local d = (b.x - a.x) ^ 2 + (b.y - a.y) ^ 2
      if not unido[p .. ":" .. q] and d > 1e-18 and (t == 0 or not solo_sin) then
        local L = sqrt(d)
        l[#l + 1] = { p = p, q = q, t = t, L = L, c = (b.x - a.x) / L, s = (b.y - a.y) / L }
      end
    end
  end
  sort(l, function(x, y)
    if x.t ~= y.t then return x.t < y.t end
    if abs(x.L - y.L) > 1e-9 then return x.L < y.L end
    if x.p ~= y.p then return x.p < y.p end
    return x.q < y.q
  end)
  return l
end

-- z con zᵀ·B = 1 en la columna a y 0 en las demas: el movimiento que queda libre al quitar a
local function mecanismo(M, a)
  local T, e = {}, {}
  for c = 1, M.n_inc do
    T[c] = {}
    for f = 1, M.n_ec do T[c][f] = M.A[f][c] end
    e[c] = c == a and 1 or 0
  end
  local z = LA.solve(T, e, M.n_ec, true)
  if not z then return nil end
  local mx = 0
  for f = 1, M.n_ec do mx = max(mx, abs(z[f])) end
  return z, mx
end

local function regular(z, mx, b)
  local v = (z[2 * b.p - 1] - z[2 * b.q - 1]) * b.c + (z[2 * b.p] - z[2 * b.q]) * b.s
  return abs(v) > REG * mx
end

-- -> {a, b, restante} | nil, "tope" | "ninguna". fija = barra elegida por la persona.
local function buscar(cer, M, quedan, fija)
  local P = preparar_busqueda(cer)
  local sin = {}
  for _, n in ipairs(quedan) do sin[n] = true end
  local lb = pares(cer, sin, not fija and #quedan > 0)
  local la = { fija }
  if not fija then
    for e, b in ipairs(cer.barras) do
      if sin[b.ni] or sin[b.nj] then la[#la + 1] = e end
    end
  end
  local st = { pares = #lb, quitables = #la }
  local function fin(sol, por)
    st.intentos, st.ops = P.intentos, P.ops
    return sol, por, st
  end
  for _, a in ipairs(la) do
    if P.intentos >= R.MAX_INTENTOS then return fin(nil, "tope") end
    -- si sin la barra a no se avanza hasta el final, ninguna sustituta lo arregla
    if recorre(P, a) then
      local z, mx = mecanismo(M, a)
      for _, b in ipairs(z and lb or {}) do
        if regular(z, mx, b) then
          if P.intentos >= R.MAX_INTENTOS then return fin(nil, "tope") end
          if recorre(P, a, b.p, b.q, b.c, b.s) then return fin({ a = a, b = b }) end
        end
      end
    end
  end
  if fija then
    local z, mx = mecanismo(M, fija)
    for _, b in ipairs(z and lb or {}) do
      if regular(z, mx, b) then return fin({ a = fija, b = b, restante = true }) end
    end
  end
  return fin(nil, "ninguna")
end

---------------------------------------------------------------------- Henneberg
local function resolver_cercha(cer)
  local pasos, quedan, N, Rg = C.progresivo(cer)
  local sis
  if #quedan > 0 then
    sis = C.restante(cer, N, Rg)
    if not sis then return nil end
  end
  return { cer = cer, pasos = pasos, quedan = quedan, sis = sis, N = N, R = Rg }
end

local function sustituir(cer, sol)
  local a, b = sol.a, sol.b
  local nueva = C.barra(cer.nodos, b.p, b.q, #cer.barras + 1)
  local function copia(nodos, esc)
    local c = { nodos = nodos, barras = {}, apoyos = cer.apoyos, cargas = {}, u = cer.u, esc = esc }
    for e, x in ipairs(cer.barras) do
      c.barras[e] = C.barra(nodos, x.ni, x.nj, x.id)
    end
    c.barras[a] = nueva
    return c
  end
  local nodos = {}
  for i, n in ipairs(cer.nodos) do nodos[i] = { x = n.x, y = n.y, px = 0, py = 0 } end
  local x = cer.barras[a]
  nodos[x.ni].px, nodos[x.ni].py = limpio(x.c, 1), limpio(x.s, 1)
  nodos[x.nj].px, nodos[x.nj].py = limpio(-x.c, 1), limpio(-x.s, 1)
  local c1, c2 = resolver_cercha(copia(cer.nodos, cer.esc)), resolver_cercha(copia(nodos, 1))
  if not (c1 and c2) or abs(c2.N[a]) < 1e-9 then return nil end
  local h = { a = a, p = b.p, q = b.q, restante = sol.restante, nueva = nueva, c1 = c1, c2 = c2,
    S1 = c1.N, s = c2.N, R1 = c1.R, r = c2.R, S = {}, Rf = {} }
  h.X = limpio(-h.S1[a] / h.s[a], cer.esc)
  local esc = max(cer.esc, abs(h.X))
  for e = 1, #cer.barras do
    h.S[e] = e == a and h.X or limpio(h.S1[e] + h.X * h.s[e], esc)
  end
  for k = 1, #cer.apoyos do h.Rf[k] = limpio(h.R1[k] + h.X * h.r[k], esc) end
  h.Sb = limpio(h.S1[a] + h.X * h.s[a], esc)
  return h
end

---------------------------------------------------------------------- contexto
local function contexto(modelo, res, u, op)
  local eq = assert(S.equilibrio(modelo))
  local X = { modelo = modelo, res = res, u = u, g = res.clasif.grado }
  if es_cercha(eq) then
    local cer = C.preparar(modelo, res, u)
    X.cer = cer
    X.M = matriz_cercha(cer)
    X.qr = q_rigidez_cercha(cer, res)
  else
    X.M, X.qr = matriz_general(modelo, res, eq)
  end
  local M = X.M
  local esc = 1e-6
  for _, v in ipairs(M.p) do esc = max(esc, abs(v)) end
  for _, v in ipairs(X.qr) do esc = max(esc, abs(v)) end
  X.esc = esc
  if X.g == 0 and M.n_ec == M.n_inc then
    local b = {}
    for f = 1, M.n_ec do b[f] = -M.p[f] end
    X.b = b
    X.q = LA.solve(M.A, b, M.n_ec)
    if X.q then
      for k = 1, M.n_inc do X.q[k] = limpio(X.q[k], esc) end
    end
  end

  X.isost = X.cer ~= nil and X.g == 0 and X.q ~= nil
  local sel = op and op.quitar
  if not X.isost then return X end
  local cer = X.cer
  local fija
  if sel and #sel > 0 then
    local k = #sel == 1 and sel[1]
    if k and k >= 2 and cer.barras[k - 1] then fija = k - 1
    elseif k ~= 1 then X.aviso = "La barra elegida no existe. Se usa la automática." end
  end
  local _, quedan = C.progresivo(cer)
  X.quedan, X.fija = quedan, fija
  if #quedan == 0 and not fija then return X end
  local sol, por, st = buscar(cer, X.M, quedan, fija)
  X.busqueda = st
  if sol then X.h = sustituir(cer, sol) end
  if not X.h then X.falla = por or "ninguna" end
  return X
end

function R.opciones(modelo, res, op)
  if not (R.aplica(modelo, res) and C.aplica(modelo, res)) then return {} end
  local items = { "Automática" }
  for e, b in ipairs(modelo.barras) do items[e + 1] = "Barra " .. e .. " (" .. b.ni .. "-" .. b.nj .. ")" end
  local k = op and op.quitar and op.quitar[1]
  if not (k and items[k]) then k = 1 end
  return { { id = "quitar", titulo = "Barra que se quita", items = items, n = 1, sel = { k } } }
end

---------------------------------------------------------------------- capitulos: matriz
local function cap_datos(X)
  if X.isost then return C.cap_datos(X.cer) end
  return Rig.generar(X.modelo, X.res, X.u).caps[1].bloques()
end

local function cap_incognitas(X)
  local M, B = X.M, {}
  H(B, "Ecuaciones (equilibrio de cada nudo)")
  if X.cer then
    Pf(B, "Cercha: 2 por nudo, ΣFx y ΣFy.")
    H(B, "Incógnitas")
    Pf(B, "N de cada barra (+ tracción) y las reacciones.")
  else
    Pf(B, "ΣFx, ΣFy y ΣM en cada nudo. Sin ΣM donde todo es articulado.")
    H(B, "Incógnitas")
    Pf(B, "N, Mi y Mj de cada barra (sin los articulados) y las reacciones.")
    Pf(B, "Cargas de barra: como viga simple. Mi, Mj: momentos de extremo.")
  end
  Ec(B, "ecuaciones = " .. M.n_ec)
  Ec(B, "incógnitas = " .. M.n_inc)
  Ec(B, "g = incógnitas − ecuaciones = " .. (M.n_inc - M.n_ec))
  Pf(B, "Sistema: B·q + P = 0, o sea B·q = −P.")
  return B
end

local function cap_matriz(X)
  local M, B = X.M, {}
  local u, f = X.u, X.u.F
  if M.n_inc <= MAX_COL then
    Pf(B, "Cada columna: lo que una incógnita unitaria hace sobre los nudos.")
    local A = {}
    for i = 1, M.n_ec do
      A[i] = {}
      for j = 1, M.n_inc do A[i][j] = limpio(M.A[i][j], 1) end
    end
    Mat(B, "B", X.cer and "sin unidad" or "sin unidad; 1/" .. LG.u .. ": Mi, Mj en ΣF", M.fil, M.col, A)
  else
    Pf(B, "B tiene " .. M.n_inc .. " columnas: no se muestra (máximo " .. MAX_COL .. ").")
  end
  local P = {}
  for i = 1, M.n_ec do P[i] = { limpio(M.p[i], X.esc) * f } end
  Mat(B, "P (cargas en los nudos)", X.cer and u.uF or (u.uF .. ", " .. u.uM), M.fil, { "" }, P)
  Pf(B, "Positivas: derecha, arriba y antihorario.")
  return B
end

local function cap_solucion(X)
  local M, B = X.M, {}
  local u, f = X.u, X.u.F
  if not X.q then
    add(B, "mal", "det(B) es casi 0: no se puede despejar q.")
    return B
  end
  Ec(B, "det(B) = " .. num(determinante(M.A, M.n_ec)))
  add(B, "ok", "det(B) ≠ 0: la solución es única.")
  Pf(B, "q = −B⁻¹·P, por eliminación de Gauss.")
  local filas = {}
  for k = 1, M.n_inc do
    filas[k] = { M.col[k], num(X.q[k] * f), M.clase[k] == 2 and u.uM or u.uF }
  end
  Tab(B, { "Incógnita", "Valor", "Unidad" }, filas)
  local axial = M.axial
  if X.cer then
    axial = {}
    for e, b in ipairs(X.cer.barras) do
      if b.di ~= 0 or b.dj ~= 0 then axial[#axial + 1] = { e = e, col = e, di = b.di, dj = b.dj } end
    end
  end
  if #axial > 0 then
    H(B, "Barras con carga axial")
    Pf(B, "A la incógnita se le suma la parte de la carga:")
    for _, a in ipairs(axial) do
      Ec(B, "barra " .. a.e .. ": N en i = " .. num(limpio(X.q[a.col] + a.di, X.esc) * f) .. " " .. u.uF)
      Ec(B, "barra " .. a.e .. ": N en j = " .. num(limpio(X.q[a.col] + a.dj, X.esc) * f) .. " " .. u.uF)
    end
  end
  if M.n_inc <= MAX_SIS then Pf(B, "Se puede comprobar con el CAS (tecla x).") end
  return B
end

local function cap_rango(X)
  local M, B = X.M, {}
  local rango = LA.rank(M.A, 1e-9, M.n_ec, M.n_inc)
  local g = M.n_inc - rango
  Ec(B, "ecuaciones = " .. M.n_ec)
  Ec(B, "incógnitas = " .. M.n_inc)
  Ec(B, "rango de B = " .. rango)
  Ec(B, "grado = incógnitas − rango = " .. g)
  Pf(B, "Hiperestática de grado " .. g .. ": no se puede despejar q.")
  Pf(B, "B no es cuadrada: hay infinitas q que cumplen B·q = −P.")
  Pf(B, "Faltan " .. g .. (g == 1 and " ecuación" or " ecuaciones")
    .. " de compatibilidad (deformaciones): use el Método de las fuerzas o Rigidez.")
  return B
end

---------------------------------------------------------------------- capitulos: Henneberg
local function nombre_barra(X, e) return X.cer.barras[e].ni .. "-" .. X.cer.barras[e].nj end

local function cap_sustitucion(X)
  local cer, h, B = X.cer, X.h, {}
  if X.aviso then add(B, "mal", X.aviso) end
  if #X.quedan == 0 then
    Pf(B, "El método de los nudos resuelve toda la cercha: Henneberg no hace falta.")
    if not X.fija then
      Pf(B, "Para verlo igual, elija la barra en Opciones (o).")
      return B
    end
  else
    Pf(B, "Cercha compuesta o compleja: el método de los nudos se detiene.")
    Ec(B, "Sin resolver: nudos " .. concat(X.quedan, ", "))
  end
  if not h then
    if X.fija then
      add(B, "mal", "Ninguna barra sustituta sirve al quitar la barra " .. X.fija .. ".")
    elseif X.falla == "tope" then
      add(B, "mal", "La búsqueda llegó al tope de " .. R.MAX_INTENTOS .. " intentos.")
    else
      add(B, "mal", "No hay un cambio de una sola barra que se resuelva nudo a nudo.")
    end
    Pf(B, "Queda la solución por la matriz de equilibrio.")
    if not X.fija then Pf(B, "Puede probar con una barra en Opciones (o).") end
    return B
  end
  local nueva = h.nueva.id
  H(B, "Cambio de barras")
  Ec(B, "se quita a = barra " .. h.a .. " (" .. nombre_barra(X, h.a) .. ")")
  Ec(B, "se pone b = barra " .. nueva .. "* (" .. h.p .. "-" .. h.q .. ")")
  Ec(B, "barras = " .. #cer.barras .. ", las mismas")
  if h.restante then
    Pf(B, "Ninguna sustituta termina nudo a nudo: la cercha cambiada se resuelve con sus ecuaciones de nudo a la vez.")
  end
  H(B, "Idea")
  Pf(B, "En la cercha cambiada, a se reemplaza por sus fuerzas X en sus dos nudos.")
  Ec(B, "S = S′ + X·s")
  Pf(B, "S′: con las cargas. s: con un par unitario (a tracción) en los extremos de a.")
  Pf(B, "La barra b no existe en la real: S(b) = 0.")
  return B
end

-- tabla de una cercha cambiada: orden de solucion, N y reacciones
local function tabla_cambiada(B, X, c, titulo, factor, uni)
  local cer, h = X.cer, X.h
  if #c.pasos > 0 then
    H(B, "Orden nudo a nudo")
    for _, p in ipairs(c.pasos) do
      local t = {}
      for _, f in ipairs(p.incog) do
        local s = C.sim(c.cer, f)
        t[#t + 1] = (f.tipo == "N" and f.i == h.a) and (s .. "*") or s
      end
      Pf(B, "Nudo " .. p.nodo .. ": " .. concat(t, ", "))
    end
  end
  if c.sis then
    Pf(B, "Las demás salen juntas de " .. #c.sis.inc .. " ecuaciones de nudo.")
  end
  H(B, "Barras")
  local filas = {}
  for e, b in ipairs(c.cer.barras) do
    local v = limpio(c.N[e], c.cer.esc)
    filas[e] = { tostring(b.id) .. (e == h.a and "*" or ""), b.ni .. "-" .. b.nj, num(v * factor),
      C.tc(c.cer, v) }
  end
  Tab(B, { "Barra", "i-j", titulo .. uni, "T/C" }, filas)
  Pf(B, "* barra sustituta b.")
  H(B, "Reacciones")
  filas = {}
  for k, ap in ipairs(cer.apoyos) do
    filas[k] = { ap.sim, num(limpio(c.R[k], c.cer.esc) * factor) }
  end
  Tab(B, { "Reacción", "Valor" .. uni }, filas)
end

local function cap_cargas(X)
  local B = {}
  Pf(B, "Cercha cambiada con las cargas reales: fuerzas S′.")
  tabla_cambiada(B, X, X.h.c1, "S′", X.u.F, " [" .. X.u.uF .. "]")
  return B
end

local function cap_par(X)
  local cer, h, B = X.cer, X.h, {}
  local a = cer.barras[h.a]
  Pf(B, "Cercha cambiada sin cargas, con dos fuerzas de 1 que tiran de los nudos de a (como N = 1).")
  Ec(B, "nudo " .. a.ni .. ": (" .. num(limpio(a.c, 1)) .. ", " .. num(limpio(a.s, 1)) .. ")")
  Ec(B, "nudo " .. a.nj .. ": (" .. num(limpio(-a.c, 1)) .. ", " .. num(limpio(-a.s, 1)) .. ")")
  Pf(B, "s no tiene unidad: es fuerza por unidad de X.")
  tabla_cambiada(B, X, h.c2, "s", 1, "")
  return B
end

local function cap_x(X)
  local h, B = X.h, {}
  local u, f = X.u, X.u.F
  local s1, s = limpio(h.S1[h.a], X.cer.esc), limpio(h.s[h.a], 1)
  Pf(B, "La barra sustituta b debe quedar sin fuerza:")
  Ec(B, "S′(b) + X·s(b) = 0")
  Ec(B, num(s1 * f) .. " + X·" .. par(s) .. " = 0")
  Ec(B, "X = −S′(b) / s(b)")
  if s1 == 0 then
    Ec(B, "S′(b) = 0, así que X = 0 " .. u.uF)
  else
    Ec(B, "X = −" .. par(s1 * f) .. " / " .. par(s) .. " = " .. num(h.X * f) .. " " .. u.uF)
  end
  Pf(B, "X es la fuerza N de la barra quitada (" .. h.a .. ").")
  return B
end

local function cap_superp(X)
  local cer, h, B = X.cer, X.h, {}
  local u, f = X.u, X.u.F
  Ec(B, "S = S′ + X·s,   X = " .. num(h.X * f) .. " " .. u.uF)
  H(B, "Barras [" .. u.uF .. "]")
  local filas = {}
  for e, b in ipairs(cer.barras) do
    local s1, s = e == h.a and 0 or h.S1[e], e == h.a and 1 or h.s[e]
    filas[#filas + 1] = { tostring(b.id), nombre_barra(X, e), num(limpio(s1, cer.esc) * f),
      num(limpio(s, 1)), num(h.S[e] * f), C.tc(cer, h.S[e]) }
  end
  filas[#filas + 1] = { h.nueva.id .. "*", h.p .. "-" .. h.q, num(limpio(h.S1[h.a], cer.esc) * f),
    num(limpio(h.s[h.a], 1)), num(h.Sb * f), C.tc(cer, h.Sb) }
  Tab(B, { "Barra", "i-j", "S′", "s", "S", "T/C" }, filas)
  Pf(B, "Barra " .. h.a .. " (a): S′ = 0, s = 1. " .. h.nueva.id .. "* (b): queda en 0.")
  H(B, "Reacciones [" .. u.uF .. "]")
  filas = {}
  for k, ap in ipairs(cer.apoyos) do
    filas[k] = { ap.sim, num(limpio(h.R1[k], cer.esc) * f), num(limpio(h.r[k], 1)), num(h.Rf[k] * f) }
  end
  Tab(B, { "Reacción", "R′", "r", "R" }, filas)
  local primera = true
  for e, b in ipairs(cer.barras) do
    if b.di ~= 0 or b.dj ~= 0 then
      if primera then
        H(B, "Barras con carga axial")
        primera = false
      end
      local ni, nj = C.extremos(cer, e, h.S)
      Ec(B, "barra " .. b.id .. ": N en i = " .. C.valor(cer, ni) .. " " .. u.uF)
      Ec(B, "barra " .. b.id .. ": N en j = " .. C.valor(cer, nj) .. " " .. u.uF)
    end
  end
  return B
end

---------------------------------------------------------------------- comprobacion
local function cap_comprob(X)
  local M, B = X.M, {}
  local u, f = X.u, X.u.F
  local q = X.q or X.qr
  H(B, "Equilibrio B·q + P = 0")
  if not X.q then Pf(B, "Con las fuerzas del método de rigidez.") end
  local peor, mag = 0, X.esc
  for i = 1, M.n_ec do
    local s = M.p[i]
    for j = 1, M.n_inc do s = s + M.A[i][j] * q[j] end
    peor = max(peor, abs(s))
  end
  Ec(B, "máx |B·q + P| = " .. num(limpio(peor, 100 * mag) * f))
  local bien = peor <= 1e-6 * mag
  add(B, bien and "ok" or "mal", bien and "Todos los nudos están en equilibrio." or "Hay nudos sin equilibrio.")

  if X.h then
    local cer, h = X.cer, X.h
    H(B, "Henneberg")
    Ec(B, "S(b) = S′(b) + X·s(b) = " .. num(h.Sb * f) .. " " .. u.uF)
    add(B, h.Sb == 0 and "ok" or "mal", h.Sb == 0 and "La barra sustituta queda en 0."
      or "La barra sustituta no queda en 0.")
    local tol = 1e-6 * max(mag, abs(h.X))
    local nudos, iguales = true, true
    for n = 1, #cer.nodos do
      local sx, sy = C.residuo(cer, n, h.S, h.Rf)
      if abs(sx) > tol or abs(sy) > tol then nudos = false end
    end
    add(B, nudos and "ok" or "mal", nudos and "S y R equilibran la cercha real."
      or "S y R no equilibran la cercha real.")
    for e = 1, #cer.barras do
      if abs(h.S[e] - q[e]) > 1e-5 * max(mag, abs(q[e])) then iguales = false end
    end
    add(B, iguales and "ok" or "mal", iguales and "Henneberg coincide con la matriz."
      or "Henneberg no coincide con la matriz.")
  end

  H(B, "Contra rigidez")
  local igual = true
  local v = X.h and X.h.S or q
  for k = 1, M.n_inc do
    local x = (X.h and k <= #X.h.S) and v[k] or q[k]
    if abs(x - X.qr[k]) > 1e-5 * max(mag, abs(X.qr[k])) then igual = false end
  end
  if X.cer then
    local filas = {}
    for e, b in ipairs(X.cer.barras) do
      filas[e] = { tostring(b.id), num(limpio(v[e], mag) * f), num(limpio(X.qr[e], mag) * f) }
    end
    Tab(B, { "Barra", X.h and "N Henneberg" or X.q and "N matriz" or "N", "N rigidez" }, filas)
    Pf(B, "N sin la carga de la barra, en " .. u.uF .. ".")
  end
  add(B, igual and "ok" or "mal", igual and "Fuerzas y reacciones coinciden con rigidez."
    or "No coinciden con rigidez.")
  return B
end

---------------------------------------------------------------------- API
function R.generar(modelo, res, u, op)
  local X = contexto(modelo, res, u, op)
  local caps = {}
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(X) end }
  end
  cap("Datos", cap_datos)
  cap("Incógnitas y ecuaciones", cap_incognitas)
  cap("Matriz B y cargas", cap_matriz)
  if X.g == 0 then cap("Solución matricial", cap_solucion) else cap("Rango y grado", cap_rango) end
  if X.isost then
    cap("Sustitución", cap_sustitucion)
    if X.h then
      cap("Cercha cambiada", cap_cargas)
      cap("Par unitario", cap_par)
      cap("Fuerza X", cap_x)
      cap("Superposición", cap_superp)
    end
  end
  cap("Comprobación", cap_comprob)

  -- datos del calculo (para las pruebas; la interfaz no los usa)
  local doc = { metodo = R.nombre, caps = caps, h = X.h, busqueda = X.busqueda, q = X.q, col = X.M.col }
  local M = X.M
  if X.q and M.n_inc <= MAX_SIS then
    doc.sistema = function()
      local A, b, x, etq, clase = {}, {}, {}, {}, {}
      for i = 1, M.n_inc do
        A[i] = {}
        for j = 1, M.n_inc do A[i][j] = M.A[i][j] end
        b[i], x[i], etq[i], clase[i] = X.b[i], X.q[i], M.col[i], M.clase[i]
      end
      return { A = A, b = b, x = x, etq = etq, clase = clase, nombre = "B·q = −P" }
    end
  end
  return doc
end

return R
