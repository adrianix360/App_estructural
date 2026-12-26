-- metodos/viga.lua: base comun de los metodos de deflexion en vigas (doble integracion, Macaulay,
-- area-momento, viga conjugada). Contrato: docs/memoria.md §13. No es un metodo: no va en METODOS.
-- Coordenada x: desde el extremo izquierdo de la viga. v positiva hacia arriba, giro antihorario,
-- M positivo tracciona abajo. Unidades internas (kN, m, rad).
local LG = require("core.largo")
local P = require("core.poly")
local Elem = require("core.elemento")
local E = require("core.esfuerzos")
local LA = require("core.linalg")
local base = require("metodos.fuerzas").base

local Vg = {}
local abs, max = math.abs, math.max

---------------------------------------------------------------------- geometria
-- Viga horizontal seguida: { orden = nodos de izq a der, barra[k] = barra entre orden[k] y orden[k+1],
-- sentido[e] = 1 | -1 (dibujada al reves) } o nil, motivo.
function Vg.geometria(modelo)
  local nodos, barras = modelo.nodos or {}, modelo.barras or {}
  if #barras == 0 then return nil, "No hay barras." end
  local orden = {}
  for i = 1, #nodos do orden[i] = i end
  table.sort(orden, function(a, b) return nodos[a].x < nodos[b].x end)
  local largo = nodos[orden[#orden]].x - nodos[orden[1]].x
  local tol, pos = 1e-6 * max(largo, 1e-9), {}
  for k, i in ipairs(orden) do
    pos[i] = k
    if abs(nodos[i].y - nodos[orden[1]].y) > tol then
      return nil, "Solo vigas: todas las barras deben estar en una línea horizontal."
    end
  end
  local barra, sentido = {}, {}
  for e, b in ipairs(barras) do
    if b.tipo == "cercha" then return nil, "La barra " .. e .. " es de cercha: debe ser de marco." end
    local i, j = pos[b.ni], pos[b.nj]
    local k = i < j and i or j
    if abs(i - j) ~= 1 or barra[k] then
      return nil, "Las barras no forman una viga seguida (se saltan nodos o se enciman)."
    end
    barra[k], sentido[e] = e, i < j and 1 or -1
  end
  for k = 1, #orden - 1 do
    if not barra[k] then return nil, "La viga está cortada: falta una barra entre dos nodos." end
  end
  return { orden = orden, barra = barra, sentido = sentido, xi = nodos[orden[1]].x, L = largo }
end

---------------------------------------------------------------------- viga resuelta
-- p(x local) de una barra que empieza en xa y mide L -> polinomio en x de la viga.
local function a_viga(p, xa, L, s, signo)
  local q
  if s > 0 then q = P.shift(p, -xa)
  else
    -- x local = (xa + L) − x
    q = P.shift(p, xa + L)
    for i = 2, #q, 2 do q[i] = -q[i] end
  end
  return signo == -1 and P.scale(q, -1) or q
end

local function iguales(p, q, x0, x1, esc)
  for k = 0, 4 do
    local x = x0 + (x1 - x0) * k / 4
    if abs(P.eval(p, x) - P.eval(q, x)) > 1e-9 * esc then return false end
  end
  return true
end

-- V = { G, L, EI (o nil si cambia), esc = mayor |M|,
--   puntos[k] = { nodo, x, izq, der (la barra de ese lado esta unida con rigidez al nodo),
--                 v = flecha conocida | nil, th = giro conocido | nil, resorte, apoyo },
--   tramos[t] = { x0, x1, M, V (polinomios en x), EI, kap, corte = "nodo" | "carga" al final } }
function Vg.preparar(modelo, res)
  local G = assert(Vg.geometria(modelo))
  if not res.barras[1].tramos then E.construir(modelo, res) end
  local V = { G = G, L = G.L, puntos = {}, tramos = {}, esc = 1e-9, modelo = modelo, res = res }
  local nodos, barras = modelo.nodos, modelo.barras
  for k, i in ipairs(G.orden) do
    local p = { nodo = i, x = nodos[i].x - G.xi, izq = false, der = false }
    local function union(e)
      if not e then return nil end
      local b = barras[e]
      return not ((b.ni == i and b.rot_i) or (b.nj == i and b.rot_j))
    end
    p.izq, p.der = union(G.barra[k - 1]), union(G.barra[k])
    local ap = nodos[i].apoyo
    if ap then
      p.apoyo = ap.uy or ap.rz or (ap.ky or 0) > 0 or (ap.kr or 0) > 0
      local r = res.reac[i]
      if ap.uy then p.v = ap.dy or 0
      elseif (ap.ky or 0) > 0 then p.v, p.resorte = -r.ry / ap.ky, true end
      if ap.rz then p.th = ap.drz or 0
      elseif (ap.kr or 0) > 0 and (p.izq or p.der) then p.th, p.resorte_giro = -r.mz / ap.kr, true end
    end
    V.puntos[k] = p
  end
  local EI
  for k = 1, #G.orden - 1 do
    local e = G.barra[k]
    local b, rb, s = barras[e], res.barras[e], G.sentido[e]
    local Em, _, Im = Elem.props(b, rb.L)
    local kap = 0
    for _, q in ipairs(b.cargas or {}) do
      if q.t == "T" then local _, kk = Elem.termica(q); kap = kap + kk * s end
    end
    local xa, tr = V.puntos[k].x, {}
    for n, t in ipairs(rb.tramos) do
      local x0, x1 = t.x0, t.x1
      if s < 0 then x0, x1 = rb.L - t.x1, rb.L - t.x0 end
      if x1 - x0 > 1e-9 * rb.L then
        tr[#tr + 1] = { x0 = xa + x0, x1 = xa + x1, M = a_viga(t.M, xa, rb.L, s, s), V = a_viga(t.V, xa, rb.L, s, 1),
          EI = Em * Im, kap = kap, corte = "carga" }
      end
    end
    if s < 0 then
      local n = #tr
      for a = 1, math.floor(n / 2) do tr[a], tr[n + 1 - a] = tr[n + 1 - a], tr[a] end
    end
    tr[#tr].corte = "nodo"
    for _, t in ipairs(tr) do
      for a = 0, 4 do V.esc = max(V.esc, abs(P.eval(t.M, t.x0 + (t.x1 - t.x0) * a / 4))) end
      V.tramos[#V.tramos + 1] = t
    end
    tr[#tr].punto = k + 1                  -- nodo (indice de puntos) en el extremo derecho del tramo
    if EI == nil then EI = Em * Im elseif EI and abs(EI - Em * Im) > 1e-9 * EI then EI = false end
  end
  V.EI = EI or nil
  -- une tramos seguidos con el mismo M(x) si nada los separa
  local T, out = V.tramos, {}
  for _, t in ipairs(T) do
    local u = out[#out]
    local p = u and u.punto and V.puntos[u.punto]
    local separa = p and (p.v or p.th or not p.izq or not p.der)
    if u and not separa and u.EI == t.EI and u.kap == t.kap and iguales(u.M, t.M, u.x0, t.x1, V.esc) then
      u.x1, u.corte, u.punto = t.x1, t.corte, t.punto
    else
      out[#out + 1] = t
    end
  end
  V.tramos = out
  for _, t in ipairs(out) do
    -- ruido de los coeficientes frente a la escala de M en la viga
    for i = 1, #t.M do if abs(t.M[i]) * V.L ^ (i - 1) <= 1e-9 * V.esc then t.M[i] = 0 end end
    t.M = P.trim(t.M) or t.M
  end
  return V
end

---------------------------------------------------------------------- constantes de integracion
-- EI·θ = F(x) + C,  EI·v = H(x) + C·x + D  en cada tramo (F = ∫(M + EI·κ)dx, H = ∫F dx).
-- Devuelve K = { n, F[t], H[t], C[t], D[t],
--   conds = { {tipo = "v"|"th"|"cv"|"cth", punto | x, t (y t2), fila, b, usada} , ... }, A, b, x }
-- Las 2n condiciones usadas son las primeras independientes; las demas (hiperestatica) deben cumplirse solas.
-- Incognitas en el orden C1, D1, C2, D2, ... Las filas estan multiplicadas por el EI del tramo t.
function Vg.constantes(V)
  local T = V.tramos
  local n = #T
  local K = { n = n, F = {}, H = {}, C = {}, D = {}, conds = {}, A = {}, b = {} }
  for t, tr in ipairs(T) do
    K.F[t] = P.integ(P.add(tr.M, { tr.EI * tr.kap }), 0)
    K.H[t] = P.integ(K.F[t], 0)
  end
  local function nueva(c)
    c.fila = {}
    for j = 1, 2 * n do c.fila[j] = 0 end
    K.conds[#K.conds + 1] = c
    return c
  end
  local function cond_v(t, x, v, punto)
    local c = nueva({ tipo = "v", t = t, x = x, val = v, punto = punto })
    c.fila[2 * t - 1], c.fila[2 * t] = x, 1
    c.b = T[t].EI * v - P.eval(K.H[t], x)
  end
  local function cond_th(t, x, th, punto)
    local c = nueva({ tipo = "th", t = t, x = x, val = th, punto = punto })
    c.fila[2 * t - 1] = 1
    c.b = T[t].EI * th - P.eval(K.F[t], x)
  end
  -- tramos que tocan cada punto
  for k, p in ipairs(V.puntos) do
    local ti, td
    for t, tr in ipairs(T) do
      if abs(tr.x1 - p.x) <= 1e-9 * V.L then ti = t end
      if abs(tr.x0 - p.x) <= 1e-9 * V.L then td = t end
    end
    p.ti, p.td = ti, td
    if p.th then
      if ti and p.izq then cond_th(ti, p.x, p.th, k) elseif td and p.der then cond_th(td, p.x, p.th, k) end
    end
    if p.v and (ti or td) then cond_v(ti or td, p.x, p.v, k) end
  end
  for t = 1, n - 1 do
    local x, r = T[t].x1, T[t].EI / T[t + 1].EI
    local p
    for k, q in ipairs(V.puntos) do if abs(q.x - x) <= 1e-9 * V.L then p = k end end
    local pt = p and V.puntos[p]
    local c = nueva({ tipo = "cv", t = t, t2 = t + 1, x = x, punto = p })
    c.fila[2 * t - 1], c.fila[2 * t], c.fila[2 * t + 1], c.fila[2 * t + 2] = x, 1, -r * x, -r
    c.b = r * P.eval(K.H[t + 1], x) - P.eval(K.H[t], x)
    if not pt or (pt.izq and pt.der) then
      c = nueva({ tipo = "cth", t = t, t2 = t + 1, x = x, punto = p })
      c.fila[2 * t - 1], c.fila[2 * t + 1] = 1, -r
      c.b = r * P.eval(K.F[t + 1], x) - P.eval(K.F[t], x)
    end
  end
  -- primeras independientes
  local base, nb = {}, 0
  for _, c in ipairs(K.conds) do
    if nb < 2 * n then
      local v, m0 = {}, 0
      for j = 1, 2 * n do
        v[j] = c.fila[j] * (j % 2 == 1 and 1 or V.L)   -- C y D/L comparables
        m0 = max(m0, abs(v[j]))
      end
      for _, u in ipairs(base) do
        local f = v[u.p] / u.v[u.p]
        if f ~= 0 then for j = 1, 2 * n do v[j] = v[j] - f * u.v[j] end; v[u.p] = 0 end
      end
      local p, pv = nil, 1e-9 * m0
      for j = 1, 2 * n do if abs(v[j]) > pv then p, pv = j, abs(v[j]) end end
      if p then
        nb = nb + 1
        base[nb], c.usada = { v = v, p = p }, true
        K.A[nb], K.b[nb] = c.fila, c.b
      end
    end
  end
  assert(nb == 2 * n, "Las condiciones no fijan las constantes.")
  local A = {}
  for i = 1, 2 * n do
    A[i] = {}
    for j = 1, 2 * n do A[i][j] = K.A[i][j] * (j % 2 == 1 and 1 or V.L) end
  end
  K.x = assert(LA.solve(A, K.b, 2 * n, false))
  for t = 1, n do
    K.x[2 * t] = K.x[2 * t] * V.L
    K.C[t], K.D[t] = K.x[2 * t - 1], K.x[2 * t]
  end
  return K
end

-- Giro y flecha del tramo t en x.
function Vg.th(V, K, t, x) return (P.eval(K.F[t], x) + K.C[t]) / V.tramos[t].EI end
function Vg.v(V, K, t, x) return (P.eval(K.H[t], x) + K.C[t] * x + K.D[t]) / V.tramos[t].EI end

-- Extremos relativos de v (θ = 0) dentro de los tramos y valores en los bordes; { {t, x, v, borde}, ... }
function Vg.extremos(V, K)
  local out = {}
  for t, tr in ipairs(V.tramos) do
    out[#out + 1] = { t = t, x = tr.x0, v = Vg.v(V, K, t, tr.x0), borde = true }
    local p = P.add(K.F[t], { K.C[t] })
    for _, x in ipairs(P.roots_in(p, tr.x0, tr.x1) or {}) do
      out[#out + 1] = { t = t, x = x, v = Vg.v(V, K, t, x) }
    end
    out[#out + 1] = { t = t, x = tr.x1, v = Vg.v(V, K, t, tr.x1), borde = true }
  end
  return out
end

-- Valores exactos del nucleo (deformada de rigidez) en el x de la viga: v, θ (lado derecho si hay salto).
function Vg.exacto(V, x)
  local k = #V.puntos - 1
  for j = 1, #V.puntos - 1 do if x < V.puntos[j + 1].x then k = j; break end end
  local e = V.G.barra[k]
  local L, s = V.res.barras[e].L, V.G.sentido[e]
  local a = x - V.puntos[k].x
  local _, _, _, th, v = E.eval(V.res, e, s > 0 and a or L - a)
  return v * s, th
end

---------------------------------------------------------------------- textos comunes
-- Escalas para quitar ruido: M de la viga (con curvatura, asentamientos y giros impuestos), EI·θ y EI·v.
function Vg.escalas(V)
  local L, M = V.L, V.esc
  for _, t in ipairs(V.tramos) do M = max(M, abs(t.EI * t.kap)) end
  for _, p in ipairs(V.puntos) do
    local t = V.tramos[1]
    M = max(M, t.EI * abs(p.v or 0) / (L * L), t.EI * abs(p.th or 0) / L)
  end
  return M, M * L, M * L * L
end

-- Polinomio en x como texto, con espacios entre terminos para que la interfaz pueda partirlo.
function Vg.poli(p, xref)
  local s = P.tostring_sig(p, "x", 7, false, xref)
  s = s:gsub("([^eE^(])([%+%-])", "%1 %2 "):gsub("%*", "·")
  return s
end

-- Numero del nodo del modelo en el punto k de la viga; lado = "izq" | "der" en una rotula.
function Vg.nombre_punto(V, k, lado)
  return tostring(V.puntos[k].nodo) .. (lado and (" " .. lado) or "")
end

-- Reacciones usadas en la flexion y de donde salen (hiper = sobran condiciones).
function Vg.bloques_reacciones(B, V, hiper, u)
  local F, num, limpio = u.F, base.num, base.limpio
  base.H(B, "Reacciones usadas")
  if hiper then
    base.Pf(B, "Viga hiperestática: el equilibrio no basta. Las reacciones vienen de resolverla por rigidez.")
  else
    base.Pf(B, "Viga isostática: las reacciones salen del equilibrio (ΣFy = 0 y ΣM = 0).")
  end
  local filas = {}
  for k, p in ipairs(V.puntos) do
    local ap = V.modelo.nodos[p.nodo].apoyo
    if p.apoyo and ap then
      local r = V.res.reac[p.nodo]
      local hay_v = ap.uy or (ap.ky or 0) > 0
      local hay_m = ap.rz or (ap.kr or 0) > 0
      filas[#filas + 1] = { Vg.nombre_punto(V, k), num(p.x),
        hay_v and num(limpio(r.ry, V.esc / V.L) * F) or "-",
        hay_m and num(limpio(r.mz, V.esc) * F) or "-" }
    end
  end
  base.Tab(B, { "Nodo", "x [" .. LG.u .. "]", "Ry [" .. u.uF .. "]", "M [" .. u.uM .. "]" }, filas)
  base.Pf(B, "Positivas: hacia arriba y antihorario.")
end

-- Flecha y giro exactos; lado "izq": extremo derecho de la barra anterior al nodo.
local function exacto_lado(V, x, lado)
  if lado == "izq" then
    for k = 2, #V.puntos do
      if abs(V.puntos[k].x - x) <= 1e-9 * V.L then
        local e = V.G.barra[k - 1]
        local s = V.G.sentido[e]
        local _, _, _, th, v = E.eval(V.res, e, s > 0 and V.res.barras[e].L or 0)
        return v * s, th
      end
    end
  end
  return Vg.exacto(V, x)
end

-- Capitulo Comprobacion comun. valores = { {nombre, x, v, th, lado = "izq"|nil}, ... } del metodo.
function Vg.cap_comprobacion(V, K, valores, u)
  local num, limpio = base.num, base.limpio
  local B = {}
  local ref, ev, et = {}, 0, 0
  for i, q in ipairs(valores) do
    local v, th = exacto_lado(V, q.x, q.lado)
    ref[i] = { v = v, th = th }
    ev, et = max(ev, abs(v)), max(et, abs(th))
  end
  -- escala minima: si todo es nulo, el redondeo no cuenta como diferencia
  local _, eth, ev0 = Vg.escalas(V)
  local EI = V.tramos[1].EI
  ev, et = max(ev, 1e-6 * ev0 / EI), max(et, 1e-6 * eth / EI)
  base.H(B, "Contra el método de rigidez")
  local ft, fv, malos = {}, {}, {}
  for i, q in ipairs(valores) do
    local r = ref[i]
    ft[i] = { q.nombre, num(q.x), num(limpio(q.th, et)), num(limpio(r.th, et)) }
    fv[i] = { q.nombre, num(q.x), num(limpio(q.v, ev) * u.D), num(limpio(r.v, ev) * u.D) }
    if abs(q.v - r.v) > 1e-6 * ev or abs(q.th - r.th) > 1e-6 * et then malos[#malos + 1] = q.nombre end
  end
  base.Pf(B, "Giros θ [rad]:")
  base.Tab(B, { "Punto", "x [" .. LG.u .. "]", "Método", "Rigidez" }, ft)
  base.Pf(B, "Flechas v [" .. u.uD .. "]:")
  base.Tab(B, { "Punto", "x [" .. LG.u .. "]", "Método", "Rigidez" }, fv)
  if #malos == 0 then
    base.add(B, "ok", "Flechas y giros coinciden.")
  else
    base.add(B, "mal", "No coincide en: " .. table.concat(malos, ", ") .. ".")
  end
  return B
end

---------------------------------------------------------------------- areas de M/EI
-- Comunes a area-momento y viga conjugada. C = { V, u }; las "areas" son las cargas elasticas.
local min, concat, format = math.min, table.concat, string.format
local num, limpio = base.num, base.limpio

function Vg.f7(v) return v == 0 and "0" or format("%.7g", v) end
function Vg.p7(v) local s = Vg.f7(v); return v < 0 and ("(" .. s .. ")") or s end

-- lista de { coeficiente, factor ("" si es un numero) } -> "a·f - b·g + c"
function Vg.suma(lista)
  local s = {}
  for _, t in ipairs(lista) do
    local v, f = t[1], t[2]
    if v ~= 0 then
      local m = Vg.f7(abs(v))
      local x = f == "" and m or (m .. f)
      if #s == 0 then s[1] = (v < 0 and "-" or "") .. x
      else s[#s + 1] = (v < 0 and " - " or " + ") .. x end
    end
  end
  return #s == 0 and "0" or concat(s)
end

-- numeros separados por " + "
function Vg.sumandos(t)
  local s = {}
  for i, v in ipairs(t) do s[i] = Vg.p7(v) end
  return concat(s, " + ")
end

function Vg.X_de(C, i) return i == 0 and 0 or C.T[i].x1 end

-- c[i] = coeficiente de s^(i-1) de M (unidades visibles), s = x - x0.
local function pieza(C, tr, x0, x1)
  local V, F = C.V, C.u.F
  local q = P.shift(tr.M, x0)
  local t = { x0 = x0, x1 = x1, h = x1 - x0, EI = tr.EI, kap = tr.kap, Mx = tr.M, c = {}, f = {} }
  for i = 1, #q do
    local v = abs(q[i]) * V.L ^ (i - 1) <= 1e-9 * C.escM and 0 or q[i]
    t.c[i] = v * F
    t.f[i] = v / tr.EI
  end
  t.f[1] = (t.f[1] or 0) + tr.kap
  local h, S, Q = t.h, 0, 0
  for i = 1, #t.f do
    S = S + t.f[i] * h ^ i / i
    Q = Q + t.f[i] * h ^ (i + 1) / (i + 1)
  end
  t.S, t.Q = limpio(S, C.escT), limpio(Q, C.escV)
  -- area casi nula con momento de area: el centroide no sirve (se va al infinito)
  t.directo = t.Q ~= 0 and abs(t.S) * h <= 0.01 * abs(t.Q)
  if t.S ~= 0 and not t.directo then t.xc = x0 + t.Q / t.S end
  return t
end

-- Corta los tramos de Vg en cada nodo. Deja C.T (el borde i es el extremo derecho del tramo i; el 0 es
-- x = 0), C.pt[borde] = punto de V (con .borde y .k), las escalas escM, escT, escV y EImin.
function Vg.areas(C)
  local V = C.V
  C.T, C.pt = {}, {}
  local M = Vg.escalas(V)
  local EImin, tol = math.huge, 1e-9 * V.L
  for _, t in ipairs(V.tramos) do EImin = min(EImin, t.EI) end
  C.escM, C.escT, C.escV = M, M * V.L / EImin, M * V.L * V.L / EImin

  for _, tr in ipairs(V.tramos) do
    local x0 = tr.x0
    for _, p in ipairs(V.puntos) do
      if p.x > x0 + tol and p.x < tr.x1 - tol then
        C.T[#C.T + 1] = pieza(C, tr, x0, p.x)
        x0 = p.x
      end
    end
    C.T[#C.T + 1] = pieza(C, tr, x0, tr.x1)
  end
  for i = 0, #C.T do
    for k, p in ipairs(V.puntos) do
      if abs(p.x - Vg.X_de(C, i)) <= tol then C.pt[i], p.borde, p.k = p, i, k end
    end
  end
  C.EImin = EImin
end

-- momento del area de los tramos i+1..j respecto a x = X
function Vg.t_de(C, i, j, X)
  local r = 0
  for k = i + 1, j do
    local t = C.T[k]
    r = r + t.S * (X - t.x0) - t.Q
  end
  return r
end

function Vg.s_de(C, i, j)
  local r = 0
  for k = i + 1, j do r = r + C.T[k].S end
  return r
end

-- el mismo t escrito: un sumando por tramo, respecto al borde j
function Vg.t_texto(C, i, j)
  local out, X = {}, C.T[j].x1
  for k = i + 1, j do
    local t = C.T[k]
    if t.directo then
      out[#out + 1] = "(" .. Vg.p7(t.S) .. "·(" .. Vg.f7(X) .. " − " .. Vg.f7(t.x0) .. ") − " .. Vg.p7(t.Q) .. ")"
    elseif t.xc then
      out[#out + 1] = Vg.p7(t.S) .. "·(" .. Vg.f7(X) .. " − " .. Vg.p7(t.xc) .. ")"
    end
  end
  return #out == 0 and "0" or concat(out, " + ")
end

function Vg.s_texto(C, i, j)
  local t = {}
  for k = i + 1, j do t[#t + 1] = C.T[k].S end
  return #t == 0 and "0" or Vg.sumandos(t)
end

function Vg.aplica(modelo, res)
  if not res then return false, "Primero hay que poder resolver la estructura." end
  local G, motivo = Vg.geometria(modelo)
  if not G then return false, motivo end
  return true
end

return Vg
