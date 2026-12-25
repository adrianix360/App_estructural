-- metodos/areamom.lua: memoria del metodo de area-momento (teoremas de Mohr) en vigas horizontales.
-- Contrato: docs/memoria.md §1, §2, §13 y §13.3. La base comun esta en metodos/viga.lua.
-- Curvatura f = M/EI + κ (1/m): sus areas son giros (rad) y sus momentos de area, flechas (m).
-- Giros y flechas salen solo de las areas y de los apoyos; rigidez solo se usa al comprobar.
--
-- Los "tramos" de aqui son los de Vg cortados ademas en cada nodo. El borde i es el extremo
-- derecho del tramo i (borde 0 = x 0). Un "segmento" es lo que queda entre rotulas internas: en el
-- θ y v son continuos y basta hallar θ y v en su extremo izquierdo I.
local P = require("core.poly")
local LA = require("core.linalg")
local Vg = require("metodos.viga")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"
local base = require("metodos.fuerzas").base

local R = { id = "areamom", nombre = "Área-momento" }

local abs, max, min = math.abs, math.max, math.min
local concat, format = table.concat, string.format
local num, limpio = base.num, base.limpio
local H, Pf, Ec, Tab, add = base.H, base.Pf, base.Ec, base.Tab, base.add

---------------------------------------------------------------------- textos
local function f7(v) return v == 0 and "0" or format("%.7g", v) end
local function p7(v) local s = f7(v); return v < 0 and ("(" .. s .. ")") or s end

-- lista de { coeficiente, factor ("" si es un numero) } -> "a·f - b·g + c"
local function suma(lista)
  local s = {}
  for _, t in ipairs(lista) do
    local v, f = t[1], t[2]
    if v ~= 0 then
      local m = f7(abs(v))
      local x = f == "" and m or (m .. f)
      if #s == 0 then s[1] = (v < 0 and "-" or "") .. x
      else s[#s + 1] = (v < 0 and " - " or " + ") .. x end
    end
  end
  return #s == 0 and "0" or concat(s)
end

-- numeros separados por " + "
local function sumandos(t)
  local s = {}
  for i, v in ipairs(t) do s[i] = p7(v) end
  return concat(s, " + ")
end

---------------------------------------------------------------------- tramos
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

-- momento del area de los tramos i+1..j respecto a x = X
local function t_de(C, i, j, X)
  local r = 0
  for k = i + 1, j do
    local t = C.T[k]
    r = r + t.S * (X - t.x0) - t.Q
  end
  return r
end

local function s_de(C, i, j)
  local r = 0
  for k = i + 1, j do r = r + C.T[k].S end
  return r
end

-- el mismo t escrito: un sumando por tramo, respecto al borde j
local function t_texto(C, i, j)
  local out, X = {}, C.T[j].x1
  for k = i + 1, j do
    local t = C.T[k]
    if t.directo then
      out[#out + 1] = "(" .. p7(t.S) .. "·(" .. f7(X) .. " − " .. f7(t.x0) .. ") − " .. p7(t.Q) .. ")"
    elseif t.xc then
      out[#out + 1] = p7(t.S) .. "·(" .. f7(X) .. " − " .. p7(t.xc) .. ")"
    end
  end
  return #out == 0 and "0" or concat(out, " + ")
end

local function s_texto(C, i, j)
  local t = {}
  for k = i + 1, j do t[#t + 1] = C.T[k].S end
  return #t == 0 and "0" or sumandos(t)
end

---------------------------------------------------------------------- referencia
local function X_de(C, i) return i == 0 and 0 or C.T[i].x1 end

-- v y θ en el borde i del segmento g (θ a la derecha de i salvo en el extremo del segmento)
local function th_en(C, g, i) return g.th0 + s_de(C, g.a, i) end
local function v_en(C, g, i)
  local X = X_de(C, i)
  return g.v0 + g.th0 * (X - X_de(C, g.a)) + t_de(C, g.a, i, X)
end

-- flechas conocidas del segmento: apoyos propios y rotulas de vecinos ya resueltos
local function flechas(C, g)
  local out = {}
  for i = g.a, g.b do
    local p = C.pt[i]
    if p and p.v then out[#out + 1] = { i = i, v = p.v } end
  end
  local n = C.seg[g.n - 1]
  if n and n.th0 and not (C.pt[g.a] and C.pt[g.a].v) then
    table.insert(out, 1, { i = g.a, v = v_en(C, n, g.a), vecino = n })
  end
  n = C.seg[g.n + 1]
  if n and n.th0 and not (C.pt[g.b] and C.pt[g.b].v) then
    out[#out + 1] = { i = g.b, v = n.v0, vecino = n }
  end
  return out
end

-- Intenta fijar el segmento; propio = solo con sus apoyos.
local function fijar(C, g, propio)
  local fl = flechas(C, g)
  if propio then
    for k = #fl, 1, -1 do if fl[k].vecino then table.remove(fl, k) end end
  end
  local e = g.giros[1]
  if e and fl[1] then
    local A = fl[1]
    for _, q in ipairs(fl) do if q.i == e.i then A = q end end
    g.tipo, g.E, g.A = "giro", e, A
    g.th0 = e.th - s_de(C, g.a, e.i)
  elseif #fl >= 2 then
    local A, B = fl[1], fl[#fl]
    local tBA = t_de(C, A.i, B.i, X_de(C, B.i))
    g.tipo, g.A, g.B, g.tBA = "dos", A, B, tBA
    g.thA = (B.v - A.v - tBA) / (X_de(C, B.i) - X_de(C, A.i))
    g.th0 = g.thA - s_de(C, g.a, A.i)
  else
    return false
  end
  local A, XA, XI = g.A, X_de(C, g.A.i), X_de(C, g.a)
  g.v0 = A.v - g.th0 * (XA - XI) - t_de(C, g.a, A.i, XA)
  if g.th0 == 0 then g.th0 = 0 end
  A.usada = true
  if g.B then g.B.usada = true end
  local function marca(q)
    if q.vecino then C.usada_rot[min(q.vecino.n, g.n)] = true
    else C.usada_v[g.n .. ":" .. q.i] = true end
  end
  marca(g.A)
  if g.B then marca(g.B) end
  C.orden[#C.orden + 1] = g
  return true
end

-- Segmentos que no se pueden ordenar: un sistema en θ y v del extremo izquierdo de cada uno.
local function sistema(C)
  local pend, col = {}, {}
  for _, g in ipairs(C.seg) do
    if not g.th0 then pend[#pend + 1] = g; col[g.n] = 2 * #pend - 1 end
  end
  if #pend == 0 then return end
  local n, filas = 2 * #pend, {}
  local function fila(b, texto, marcas)
    local f = { b = b, texto = texto, marca = marcas }
    for j = 1, n do f[j] = 0 end
    filas[#filas + 1] = f
    return f
  end
  for _, g in ipairs(pend) do
    local j, XI = col[g.n], X_de(C, g.a)
    for _, e in ipairs(g.giros) do
      fila(e.th - s_de(C, g.a, e.i), nil, nil)[j] = 1
    end
    for _, q in ipairs(flechas(C, g)) do
      local d = X_de(C, q.i) - XI
      local f = fila(q.v - t_de(C, g.a, q.i, X_de(C, q.i)), nil,
        q.vecino and { rot = min(q.vecino.n, g.n) } or { v = g.n .. ":" .. q.i })
      f[j], f[j + 1] = d, 1
    end
    local h = C.seg[g.n + 1]
    if h and col[h.n] then
      local d = X_de(C, g.b) - XI
      local f = fila(-t_de(C, g.a, g.b, X_de(C, g.b)), nil, { rot = g.n })
      f[j], f[j + 1], f[col[h.n] + 1] = d, 1, -1
    end
  end
  -- filas independientes
  local usadas, red, A, b = {}, {}, {}, {}
  for _, f in ipairs(filas) do
    if #A < n then
      local v, m0 = {}, 0
      for j = 1, n do v[j] = f[j]; m0 = max(m0, abs(v[j])) end
      for _, r in ipairs(red) do
        local k = v[r.p] / r.v[r.p]
        if k ~= 0 then for j = 1, n do v[j] = v[j] - k * r.v[j] end; v[r.p] = 0 end
      end
      local p, pv = nil, 1e-9 * m0
      for j = 1, n do if abs(v[j]) > pv then p, pv = j, abs(v[j]) end end
      if p then
        red[#red + 1] = { v = v, p = p }
        A[#A + 1], b[#b + 1] = f, f.b
        usadas[#usadas + 1] = f
      end
    end
  end
  assert(#A == n, "Los apoyos no fijan la viga.")
  local x = assert(LA.solve(A, b, n, false))
  for k, g in ipairs(pend) do
    g.th0, g.v0, g.tipo = x[2 * k - 1], x[2 * k], "sistema"
  end
  for _, f in ipairs(usadas) do
    if f.marca and f.marca.rot then C.usada_rot[f.marca.rot] = true
    elseif f.marca then C.usada_v[f.marca.v] = true end
    local t = {}
    for k, g in ipairs(pend) do
      if f[2 * k - 1] ~= 0 then t[#t + 1] = { f[2 * k - 1], "·θI" .. g.n } end
      if f[2 * k] ~= 0 then t[#t + 1] = { f[2 * k], "·vI" .. g.n } end
    end
    f.texto = suma(t) .. " = " .. f7(limpio(f.b, C.escV))
  end
  C.sis = { pend = pend, filas = usadas }
end

---------------------------------------------------------------------- calculo
local function calcular(V, u)
  local C = { V = V, u = u, T = {}, pt = {}, seg = {}, orden = {}, usada_rot = {}, usada_v = {} }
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
  local n = #C.T
  for i = 0, n do
    for k, p in ipairs(V.puntos) do
      if abs(p.x - X_de(C, i)) <= tol then C.pt[i], p.borde, p.k = p, i, k end
    end
  end

  local a = 0
  for i = 1, n do
    local p = C.pt[i]
    if i == n or (p and not (p.izq and p.der)) then
      C.seg[#C.seg + 1] = { n = #C.seg + 1, a = a, b = i, giros = {} }
      a = i
    end
  end
  -- giros conocidos, en el lado unido al nodo
  local nc = 0
  for _, p in ipairs(V.puntos) do
    if p.v then nc = nc + 1 end
    if p.th then
      for _, g in ipairs(C.seg) do
        local i = p.borde
        if (p.izq and i > g.a and i <= g.b) or (not p.izq and p.der and i >= g.a and i < g.b) then
          g.giros[#g.giros + 1] = { i = i, th = p.th }
          nc = nc + 1
          break
        end
      end
    end
  end
  C.hiper = nc > #C.seg + 1

  if not R.forzar_sistema then -- (solo las pruebas fuerzan el sistema)
    local avanza = true
    while avanza do
      avanza = false
      for _, propio in ipairs({ true, false }) do
        for _, g in ipairs(C.seg) do
          if not avanza and not g.th0 and fijar(C, g, propio) then avanza = true end
        end
      end
    end
  end
  sistema(C)

  -- valores en los nodos (dos lados en una rotula interna)
  local val = {}
  local function valor(nombre, g, i, lado)
    local t = C.T[i + 1] or C.T[i]
    local EI = t.EI
    local thx = th_en(C, g, i)
    val[#val + 1] = { nombre = nombre, x = X_de(C, i), lado = lado,
      th = limpio(thx, C.escT * EImin / EI), v = limpio(v_en(C, g, i), C.escV) }
  end
  for k, p in ipairs(V.puntos) do
    local i, gi, gd = p.borde, nil, nil
    for _, g in ipairs(C.seg) do
      if i > g.a and i <= g.b then gi = g end
      if i >= g.a and i < g.b then gd = g end
    end
    if gi and gd and gi ~= gd then
      valor(Vg.nombre_punto(V, k, "izq"), gi, i, "izq")
      valor(Vg.nombre_punto(V, k, "der"), gd, i, "der")
    else
      valor(Vg.nombre_punto(V, k), gd or gi, i)
    end
  end
  C.val = val

  -- flecha maxima: θ = 0 dentro de los tramos, o un borde
  local ex, vmax = {}, 0
  for _, g in ipairs(C.seg) do
    for k = g.a + 1, g.b do
      local t = C.T[k]
      local tha, va = th_en(C, g, k - 1), v_en(C, g, k - 1)
      local function punto(s, borde)
        local S, tm = 0, 0
        for i = 1, #t.f do
          S = S + t.f[i] * s ^ i / i
          tm = tm + t.f[i] * s ^ (i + 1) / (i * (i + 1))
        end
        local q = { k = k, s = s, x = t.x0 + s, v = va + tha * s + tm, th = tha + S, borde = borde,
          tha = tha, va = va, S = S, t = tm }
        ex[#ex + 1] = q
        vmax = max(vmax, abs(q.v))
      end
      punto(0, true)
      local p = P.integ(t.f, limpio(tha, C.escT))
      for _, s in ipairs(P.roots_in(p, 0, t.h) or {}) do
        if s > tol and s < t.h - tol then punto(s, false) end
      end
      punto(t.h, true)
    end
  end
  if vmax > 1e-9 * C.escV then
    for _, q in ipairs(ex) do
      if abs(q.v) >= vmax * (1 - 1e-9) and (not C.max or (C.max.borde and not q.borde)) then C.max = q end
    end
  end
  return C
end

---------------------------------------------------------------------- textos de puntos
-- nombre de un borde: "nodo 3" o "el punto x = 2"
local function nombre(C, i)
  local p = C.pt[i]
  if p then return "nodo " .. p.nodo end
  return "punto x = " .. num(X_de(C, i))
end
local function con_x(C, i)
  return nombre(C, i) .. (C.pt[i] and (" (x = " .. num(X_de(C, i)) .. " m)") or " m")
end
local function titulo_tramo(C, k)
  local t = C.T[k]
  return "Tramo " .. k .. ": x de " .. num(t.x0) .. " a " .. num(t.x1) .. " m"
end
local function titulo_seg(C, g)
  if #C.seg == 1 then return "Toda la viga" end
  return "Segmento " .. g.n .. ": " .. nombre(C, g.a) .. " a " .. nombre(C, g.b)
end

---------------------------------------------------------------------- 2. diagrama M/EI
local function cap_diagrama(C)
  local V, u, F = C.V, C.u, C.u.F
  local B = {}
  Vg.bloques_reacciones(B, V, C.hiper, u)
  H(B, "Diagrama M/EI")
  Pf(B, "M en " .. u.uM .. " (positivo si tracciona abajo), EI en " .. u.uF .. "·m², M/EI en 1/m. "
    .. "x desde el extremo izquierdo; s = x − a desde el borde izquierdo a del tramo.")
  for k, t in ipairs(C.T) do
    H(B, titulo_tramo(C, k))
    local q = {}
    for i = 1, #t.Mx do
      q[i] = abs(t.Mx[i]) * V.L ^ (i - 1) <= 1e-9 * C.escM and 0 or t.Mx[i] * F
    end
    Ec(B, "M" .. k .. "(x) = " .. Vg.poli(q, V.L))
    local l = {}
    for i, c in ipairs(t.c) do l[i] = { c, i == 1 and "" or (i == 2 and "·s" or "·s^" .. (i - 1)) } end
    Ec(B, "M" .. k .. "(s) = " .. suma(l))
    Ec(B, "EI" .. k .. " = " .. f7(t.EI * F))
    if t.kap ~= 0 then
      Pf(B, "Gradiente térmico: se suma la curvatura κ = −α·Δg/h.")
      Ec(B, "κ" .. k .. " = " .. f7(t.kap) .. " 1/m")
    end
    local filas = {}
    for n, s in ipairs({ 0, t.h }) do
      local m = 0
      for i = #t.c, 1, -1 do m = m * s + t.c[i] end
      m = limpio(m, C.escM * F)
      filas[n] = { num(t.x0 + s), num(m), num(limpio(m / (t.EI * F) + t.kap, C.escT / V.L)) }
    end
    Tab(B, { "x [m]", "M", t.kap ~= 0 and "M/EI + κ" or "M/EI" }, filas)
  end
  return B
end

---------------------------------------------------------------------- 3. areas y centroides
local function cap_areas(C)
  local u, F = C.u, C.u.F
  local B = {}
  Pf(B, "Área S de M/EI (más κ) de cada tramo, en rad, y su momento Q respecto al borde izquierdo, en m. "
    .. "Con M(s) = c0 + c1·s + ...: S = Σ ci·h^(i+1)/(i+1) / EI y Q = Σ ci·h^(i+2)/(i+2) / EI.")
  local filas = {}
  for k, t in ipairs(C.T) do
    H(B, titulo_tramo(C, k))
    local h = f7(t.h)
    Ec(B, "h = " .. h .. " m")
    local function integral(d)
      local l = {}
      for i, c in ipairs(t.c) do
        local n = i + d
        l[#l + 1] = { c, "·" .. h .. (n == 1 and "" or ("^" .. n .. "/" .. n)) }
      end
      local s = "(" .. suma(l) .. ")/" .. f7(t.EI * F)
      if t.kap ~= 0 then
        s = s .. " + " .. p7(t.kap) .. "·" .. h .. (d == 0 and "" or "^2/2")
      end
      return s
    end
    Ec(B, "S" .. k .. " = " .. integral(0))
    Ec(B, "S" .. k .. " = " .. f7(t.S) .. " rad")
    Ec(B, "Q" .. k .. " = " .. integral(1))
    Ec(B, "Q" .. k .. " = " .. f7(t.Q) .. " m")
    if t.xc then
      Pf(B, "Centroide del área, medido desde x = 0:")
      Ec(B, "xc" .. k .. " = " .. f7(t.x0) .. " + " .. p7(t.Q) .. "/" .. p7(t.S) .. " = " .. f7(t.xc) .. " m")
    elseif t.Q ~= 0 then
      Pf(B, "S es casi nula pero hay momento de área: no se usa centroide. Se calcula directo "
        .. "∫(M/EI)(xB − x)dx = S·(xB − a) − Q.")
    else
      Pf(B, "Área y momento nulos: el tramo no curva la viga.")
    end
    filas[k] = { tostring(k), num(t.x0), num(t.x1), num(t.S), t.xc and num(t.xc) or "-" }
  end
  H(B, "Resumen")
  Tab(B, { "Tramo", "de x", "a x", "S [rad]", "xc [m]" }, filas)
  return B
end

---------------------------------------------------------------------- 4. tangente de referencia
local function origen(C, g, q)
  local p = C.pt[q.i]
  if q.vecino then
    return "flecha en la rótula, ya hallada con el segmento " .. q.vecino.n
  end
  if p.resorte then return "resorte: v = −R/k" end
  if q.v ~= 0 then return "asentamiento" end
  return "apoyo"
end

local function cap_ref(C)
  local B = {}
  Pf(B, "Teoremas de área-momento (A a la izquierda de B):")
  Ec(B, "θB = θA + S(AB)")
  Ec(B, "vB = vA + θA·(xB − xA) + t(B/A)")
  Ec(B, "t(B/A) = Σ S·(xB − xc)")
  Pf(B, "t(B/A) es la distancia de B a la tangente en A. Falta el giro de una tangente"
    .. (#C.seg > 1 and " en cada segmento entre rótulas." or "."))
  local function hasta_I(g, A, th, nom)
    -- del punto A se retrocede al extremo izquierdo I
    local I, XA, XI = g.a, X_de(C, A), X_de(C, g.a)
    if A == I then return end
    Pf(B, "Se retrocede al inicio I, " .. con_x(C, I) .. ":")
    Ec(B, "θI = θ" .. nom .. " − S(I" .. nom .. ") = " .. p7(limpio(th, C.escT)) .. " − (" .. s_texto(C, I, A)
      .. ") = " .. f7(limpio(g.th0, C.escT)) .. " rad")
  end
  local function v_inicio(g)
    local q, I = g.A, g.a
    if q.i == I then
      Ec(B, "vI = " .. f7(limpio(q.v, C.escV)) .. " m")
      return
    end
    local XA, XI = X_de(C, q.i), X_de(C, I)
    Pf(B, "vI sale de la flecha conocida en " .. con_x(C, q.i) .. ":")
    Ec(B, "t(A/I) = " .. t_texto(C, I, q.i) .. " = " .. f7(limpio(t_de(C, I, q.i, XA), C.escV)) .. " m")
    Ec(B, "vI = vA − θI·(xA − xI) − t(A/I) = " .. p7(limpio(q.v, C.escV)) .. " − " .. p7(limpio(g.th0, C.escT))
      .. "·(" .. f7(XA) .. " − " .. f7(XI) .. ") − " .. p7(limpio(t_de(C, I, q.i, XA), C.escV))
      .. " = " .. f7(limpio(g.v0, C.escV)) .. " m")
  end
  for n, g in ipairs(C.orden) do
    H(B, titulo_seg(C, g))
    if #C.seg > 1 then Pf(B, "Paso " .. n .. ". I es su inicio, " .. con_x(C, g.a) .. ".") end
    if g.tipo == "giro" then
      local E, p = g.E, C.pt[g.E.i]
      local que = p.resorte_giro and "resorte de giro: θ = −M/k" or (E.th ~= 0 and "giro impuesto" or "empotramiento")
      Pf(B, "Giro conocido en E, " .. con_x(C, E.i) .. " (" .. que .. "):")
      Ec(B, "θE = " .. f7(E.th) .. " rad")
      Pf(B, "Flecha conocida en A, " .. con_x(C, g.A.i) .. " (" .. origen(C, g, g.A) .. "):")
      Ec(B, "vA = " .. f7(limpio(g.A.v, C.escV)) .. " m")
      if E.i == g.a then Ec(B, "θI = θE = " .. f7(E.th) .. " rad")
      else hasta_I(g, E.i, E.th, "E") end
      v_inicio(g)
    else
      local A, Bq = g.A, g.B
      local XA, XB = X_de(C, A.i), X_de(C, Bq.i)
      Pf(B, "A: " .. con_x(C, A.i) .. ", " .. origen(C, g, A) .. ".")
      Ec(B, "vA = " .. f7(limpio(A.v, C.escV)) .. " m")
      Pf(B, "B: " .. con_x(C, Bq.i) .. ", " .. origen(C, g, Bq) .. ".")
      Ec(B, "vB = " .. f7(limpio(Bq.v, C.escV)) .. " m")
      Ec(B, "t(B/A) = " .. t_texto(C, A.i, Bq.i) .. " = " .. f7(limpio(g.tBA, C.escV)) .. " m")
      Ec(B, "L = xB − xA = " .. f7(XB) .. " − " .. f7(XA) .. " = " .. f7(XB - XA) .. " m")
      Ec(B, "θA = ((vB − vA) − t(B/A))/L = ((" .. f7(limpio(Bq.v, C.escV)) .. " − " .. p7(limpio(A.v, C.escV))
        .. ") − " .. p7(limpio(g.tBA, C.escV)) .. ")/" .. f7(XB - XA) .. " = " .. f7(limpio(g.thA, C.escT)) .. " rad")
      if A.i == g.a then Ec(B, "θI = θA = " .. f7(limpio(g.th0, C.escT)) .. " rad")
      else hasta_I(g, A.i, g.thA, "A") end
      v_inicio(g)
    end
  end
  if C.sis then
    H(B, "Sistema de los segmentos")
    Pf(B, "Estos segmentos dependen unos de otros. Incógnitas: θ y v al inicio de cada uno (θI, vI). "
      .. "Cada apoyo y cada rótula da una ecuación:")
    for _, f in ipairs(C.sis.filas) do Ec(B, f.texto) end
    Pf(B, "Solución:")
    for _, g in ipairs(C.sis.pend) do
      Ec(B, "θI" .. g.n .. " = " .. f7(limpio(g.th0, C.escT)) .. " rad")
      Ec(B, "vI" .. g.n .. " = " .. f7(limpio(g.v0, C.escV)) .. " m")
    end
  end
  return B
end

---------------------------------------------------------------------- 5. giros y flechas
local function cap_giros(C)
  local V, u = C.V, C.u
  local B = {}
  Pf(B, "Desde el inicio de cada segmento se avanza de A al punto siguiente B, un tramo a la vez.")
  for _, g in ipairs(C.seg) do
    H(B, titulo_seg(C, g))
    local th, v = limpio(g.th0, C.escT), limpio(g.v0, C.escV)
    if g.n > 1 then
      local a = C.seg[g.n - 1]
      local thi = limpio(th_en(C, a, g.a), C.escT)
      Pf(B, "Rótula en " .. con_x(C, g.a) .. ": la flecha sigue, el giro salta.")
      Ec(B, "Δθ = θ der − θ izq = " .. p7(th) .. " − " .. p7(thi) .. " = " .. f7(limpio(th - thi, C.escT)) .. " rad")
    end
    Pf(B, "Inicio, " .. con_x(C, g.a) .. ":")
    Ec(B, "θA = " .. f7(th) .. " rad")
    Ec(B, "vA = " .. f7(v) .. " m")
    for k = g.a + 1, g.b do
      local t = C.T[k]
      local tb = limpio(t_de(C, k - 1, k, t.x1), C.escV)
      local thb, vb = limpio(th_en(C, g, k), C.escT), limpio(v_en(C, g, k), C.escV)
      Pf(B, "B = " .. con_x(C, k) .. ", tramo " .. k .. ":")
      Ec(B, "θB = θA + S" .. k .. " = " .. p7(th) .. " + " .. p7(t.S) .. " = " .. f7(thb) .. " rad")
      Ec(B, "t(B/A) = " .. t_texto(C, k - 1, k) .. " = " .. f7(tb) .. " m")
      Ec(B, "vB = vA + θA·(xB − xA) + t(B/A) = " .. p7(v) .. " + " .. p7(th) .. "·" .. f7(t.h) .. " + " .. p7(tb)
        .. " = " .. f7(vb) .. " m")
      th, v = thb, vb
    end
  end
  -- apoyos y rotulas que no se usaron para fijar tangentes
  local ch = {}
  local function revisa(que, obtenido, debe, esc, ud)
    ch[#ch + 1] = { que = que, a = obtenido, b = debe, esc = esc, ud = ud }
  end
  for _, g in ipairs(C.seg) do
    for i = g.a, g.b do
      local p = C.pt[i]
      if p and p.v and not C.usada_v[g.n .. ":" .. i] then
        revisa("v en " .. nombre(C, i) .. (#C.seg > 1 and ", segmento " .. g.n or ""), v_en(C, g, i), p.v, C.escV, " m")
      end
    end
    for _, e in ipairs(g.giros) do
      if not (g.tipo == "giro" and g.E == e) then
        revisa("θ en " .. nombre(C, e.i), th_en(C, g, e.i), e.th, C.escT, " rad")
      end
    end
    local h = C.seg[g.n + 1]
    if h and not C.usada_rot[g.n] and not C.pt[g.b].v then
      revisa("v a ambos lados de la rótula, " .. nombre(C, g.b), v_en(C, g, g.b), h.v0, C.escV, " m")
    end
  end
  if #ch > 0 then
    H(B, "Apoyos sobrantes (verificación)")
    Pf(B, "Condiciones que no se usaron: las áreas deben cumplirlas solas.")
    for _, c in ipairs(ch) do
      local bien = abs(c.a - c.b) <= 1e-6 * max(abs(c.a), abs(c.b)) + 1e-7 * c.esc
      add(B, bien and "ok" or "mal", c.que .. ": " .. f7(limpio(c.a, c.esc)) .. c.ud
        .. (bien and ", se cumple." or ", debía ser " .. f7(c.b) .. c.ud .. "."))
    end
  end
  H(B, "En los nodos")
  local filas = {}
  for i, q in ipairs(C.val) do filas[i] = { q.nombre, num(q.x), num(q.th), num(q.v * u.D) } end
  Tab(B, { "Nodo", "x [m]", "θ [rad]", "v [" .. u.uD .. "]" }, filas)
  return B
end

---------------------------------------------------------------------- 6. flecha maxima
local function cap_max(C)
  local V, u, F = C.V, C.u, C.u.F
  local B = {}
  local m = C.max
  if not m then
    Pf(B, "La viga no se desplaza: v = 0.")
    return B
  end
  local t, k = C.T[m.k], m.k
  local tha, va = limpio(m.tha, C.escT), limpio(m.va, C.escV)
  if m.borde then
    Pf(B, "La mayor |v| está en un borde del tramo " .. k .. " (ahí θ no es cero), x = " .. num(m.x) .. " m.")
  else
    Pf(B, "La mayor |v| está donde θ = 0: en el tramo " .. k .. " el giro cambia de signo. "
      .. "Desde su borde A hay que acumular un área igual a −θA.")
  end
  Ec(B, "θA = " .. f7(tha) .. " rad")
  Ec(B, "vA = " .. f7(va) .. " m")
  local ei = f7(t.EI * F)
  -- area (d = 0) o momento de area respecto a x (d = 1) desde A hasta s
  local function acumulada(s, d)
    local l = {}
    for i, c in ipairs(t.c) do
      local n = i + d
      local pot = n == 1 and "" or ("^" .. n)
      local div = d == 0 and i or i * (i + 1)
      l[#l + 1] = { c, "·" .. s .. pot .. (div == 1 and "" or "/" .. div) }
    end
    local r = "(" .. suma(l) .. ")/" .. ei
    if t.kap ~= 0 then r = r .. " + " .. p7(t.kap) .. "·" .. s .. (d == 0 and "" or "^2/2") end
    return r
  end
  if not m.borde then
    Ec(B, acumulada("s", 0) .. " = " .. f7(-tha))
  end
  local s = f7(m.s)
  Ec(B, "s = " .. s .. " m, x = " .. f7(t.x0) .. " + " .. s .. " = " .. num(m.x) .. " m")
  local S, tm = limpio(m.S, C.escT), limpio(m.t, C.escV)
  Ec(B, "S = " .. acumulada(s, 0) .. " = " .. f7(S) .. " rad")
  Ec(B, "t = " .. acumulada(s, 1) .. " = " .. f7(tm) .. " m")
  Ec(B, "v = vA + θA·s + t = " .. p7(va) .. " + " .. p7(tha) .. "·" .. s .. " + " .. p7(tm)
    .. " = " .. f7(limpio(m.v, C.escV)) .. " m")
  local x = abs(m.x) <= 1e-9 * V.L and 0 or m.x
  Ec(B, "v máx = " .. num(m.v * u.D) .. " " .. u.uD .. " en x = " .. num(x) .. " m")
  Pf(B, m.v < 0 and "Negativa: hacia abajo." or "Positiva: hacia arriba.")
  return B
end

---------------------------------------------------------------------- 7. comprobacion
local function cap_comprob(C)
  local val = {}
  for i, q in ipairs(C.val) do val[i] = q end
  local m = C.max
  if m then
    val[#val + 1] = { nombre = "máx", x = m.x, v = m.v, th = m.th }
    -- en un salto de giro (rotula) se compara con el lado del tramo
    if m.borde and m.s > 0 then val[#val].lado = "izq" end
  end
  return Vg.cap_comprobacion(C.V, nil, val, C.u)
end

---------------------------------------------------------------------- API
function R.aplica(modelo, res) return Vg.aplica(modelo, res) end

-- Las areas y las tangentes se calculan una sola vez, al abrir el primer capitulo que las use.
function R.generar(modelo, res, u)
  local C
  local function ctx()
    if not C then C = calcular(Vg.preparar(modelo, res), u) end
    return C
  end
  local caps = { { titulo = "Datos", bloques = function()
    return Rig.generar(modelo, res, u).caps[1].bloques()
  end } }
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(ctx()) end }
  end
  cap("Diagrama M/EI", cap_diagrama)
  cap("Áreas y centroides", cap_areas)
  cap("Tangente de referencia", cap_ref)
  cap("Giros y flechas", cap_giros)
  cap("Flecha máxima", cap_max)
  cap("Comprobación", cap_comprob)
  return { metodo = R.nombre, caps = caps }
end

return R
