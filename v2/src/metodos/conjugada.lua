-- metodos/conjugada.lua: memoria del metodo de la viga conjugada en vigas horizontales.
-- Contrato: docs/memoria.md §1, §2, §13 y §13.4. Base y cargas elasticas en metodos/viga.lua.
-- La conjugada lleva w' = M/EI + κ (hacia arriba si es positiva): V' = θ y M' = v.
-- Giros y flechas salen solo del equilibrio de la conjugada; rigidez solo se usa al comprobar.
--
-- "Tramo" = pedazo de viga entre nodos o quiebres de carga; el borde i es su extremo derecho (0 = x 0).
-- "Segmento" = lo que queda entre rotulas internas de la viga real (apoyos conjugados): se corta ahi
-- y en cada uno las incognitas son V' y M' en su extremo izquierdo I. En una viga estable siempre hay
-- un orden en el que cada ecuacion tiene una sola incognita (no hace falta un sistema).
local LG = require("core.largo")
local P = require("core.poly")
local Vg = require("metodos.viga")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"
local base = require("metodos.fuerzas").base

local R = { id = "conjugada", nombre = "Viga conjugada" }

local abs, max, min = math.abs, math.max, math.min
local concat = table.concat
local num, limpio = base.num, base.limpio
local f7, p7, suma = Vg.f7, Vg.p7, Vg.suma
local t_de, s_de, t_texto, s_texto, X_de = Vg.t_de, Vg.s_de, Vg.t_texto, Vg.s_texto, Vg.X_de
local H, Pf, Ec, Tab, add = base.H, base.Pf, base.Ec, base.Tab, base.add

---------------------------------------------------------------------- equilibrio
-- V' y M' en el borde i del segmento g (V' del lado del segmento)
local function V_en(C, g, i) return g.V0 + s_de(C, g.a, i) end
local function M_en(C, g, i)
  local X = X_de(C, i)
  return g.M0 + g.V0 * (X - X_de(C, g.a)) + t_de(C, g.a, i, X)
end

-- M' conocidos del segmento: apoyos propios y apoyos conjugados compartidos ya resueltos
local function momentos(C, g)
  local out = {}
  for i = g.a, g.b do
    local p = C.pt[i]
    if p and p.v then out[#out + 1] = { i = i, v = p.v } end
  end
  local n = C.seg[g.n - 1]
  if n and n.V0 and not (C.pt[g.a] and C.pt[g.a].v) then
    table.insert(out, 1, { i = g.a, v = M_en(C, n, g.a), vecino = n })
  end
  n = C.seg[g.n + 1]
  if n and n.V0 and not (C.pt[g.b] and C.pt[g.b].v) then
    out[#out + 1] = { i = g.b, v = n.M0, vecino = n }
  end
  return out
end

local function resolver(C, g)
  local fl = momentos(C, g)
  local e = g.giros[1]
  if e and fl[1] then
    local A = fl[1]
    for _, q in ipairs(fl) do if q.i == e.i then A = q end end
    g.tipo, g.E, g.A = "giro", e, A
    g.V0 = e.th - s_de(C, g.a, e.i)
  elseif #fl >= 2 then
    local A, B = fl[1], fl[#fl]
    g.tipo, g.A, g.B = "dos", A, B
    g.tAB = t_de(C, A.i, B.i, X_de(C, B.i))
    g.VA = (B.v - A.v - g.tAB) / (X_de(C, B.i) - X_de(C, A.i))
    g.V0 = g.VA - s_de(C, g.a, A.i)
  else
    return false
  end
  local XA = X_de(C, g.A.i)
  g.M0 = g.A.v - g.V0 * (XA - X_de(C, g.a)) - t_de(C, g.a, g.A.i, XA)
  local function marca(q)
    if q.vecino then C.usada_rot[min(q.vecino.n, g.n)] = true
    else C.usada_M[g.n .. ":" .. q.i] = true end
  end
  marca(g.A)
  if g.B then marca(g.B) end
  C.orden[#C.orden + 1] = g
  return true
end

---------------------------------------------------------------------- calculo
local function calcular(V, u)
  local C = { V = V, u = u, seg = {}, orden = {}, usada_rot = {}, usada_M = {} }
  Vg.areas(C) -- cargas elasticas
  local n, tol = #C.T, 1e-9 * V.L

  local a = 0
  for i = 1, n do
    local p = C.pt[i]
    if i == n or (p and not (p.izq and p.der)) then
      C.seg[#C.seg + 1] = { n = #C.seg + 1, a = a, b = i, giros = {} }
      a = i
    end
  end
  -- V' conocidos (giros), en el lado unido al nodo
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

  local avanza = true
  while avanza do
    avanza = false
    for _, g in ipairs(C.seg) do
      if not avanza and not g.V0 and resolver(C, g) then avanza = true end
    end
  end
  for _, g in ipairs(C.seg) do assert(g.V0, "Los apoyos no fijan la viga.") end

  -- V' y M' en los nodos (dos lados en una rotula interna) y apoyos conjugados intermedios
  local val, inter = {}, {}
  local function valor(nombre, g, i, lado)
    local EI = (C.T[i + 1] or C.T[i]).EI
    val[#val + 1] = { nombre = nombre, x = X_de(C, i), lado = lado,
      th = limpio(V_en(C, g, i), C.escT * C.EImin / EI), v = limpio(M_en(C, g, i), C.escV) }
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
      local iz = V_en(C, gi, i)
      inter[#inter + 1] = { k = k, i = i, x = X_de(C, i), izq = iz, der = gd.V0,
        R = limpio(gd.V0 - iz, C.escT), M = limpio(gd.M0, C.escV) }
    else
      valor(Vg.nombre_punto(V, k), gd or gi, i)
    end
  end
  C.val, C.inter = val, inter
  local g1, gn = C.seg[1], C.seg[#C.seg]
  C.V0, C.M0 = limpio(g1.V0, C.escT), limpio(g1.M0, C.escV)
  C.VL, C.ML = limpio(V_en(C, gn, n), C.escT), limpio(M_en(C, gn, n), C.escV)

  -- maximo de |M'|: V' = 0 dentro de los tramos, o un borde
  local ex, vmax = {}, 0
  for _, g in ipairs(C.seg) do
    for k = g.a + 1, g.b do
      local t = C.T[k]
      local tha, va = V_en(C, g, k - 1), M_en(C, g, k - 1)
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
      for _, s in ipairs(P.roots_in(P.integ(t.f, limpio(tha, C.escT)), 0, t.h) or {}) do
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
local function nombre(C, i)
  local p = C.pt[i]
  if p then return "nodo " .. p.nodo end
  return "punto x = " .. num(X_de(C, i))
end
local function con_x(C, i)
  return nombre(C, i) .. " (x = " .. num(X_de(C, i)) .. " " .. LG.u .. ")"
end
local function titulo_tramo(C, k)
  local t = C.T[k]
  return "Tramo " .. k .. ": x de " .. num(t.x0) .. " a " .. num(t.x1) .. " " .. LG.u
end
local function titulo_seg(C, g)
  if #C.seg == 1 then return "Toda la viga" end
  return "Segmento " .. g.n .. ": " .. nombre(C, g.a) .. " a " .. nombre(C, g.b)
end

---------------------------------------------------------------------- 2. viga conjugada
-- nodo k: apoyo real, apoyo conjugado y lo que se sabe en la conjugada
local function equivalencia(C, k)
  local V, p = C.V, C.V.puntos[k]
  local ext = k == 1 or k == #V.puntos
  local rot = not ext and not (p.izq and p.der)
  local vk, thk = p.v, (p.izq or p.der) and p.th or nil
  local sabeM = vk and ("M' = " .. f7(limpio(vk, C.escV)))
  local sabeV = thk and ("V' = " .. f7(limpio(thk, C.escT)))
  local real, conj, sabe
  if ext then
    if thk and vk then real, conj, sabe = "empotrado", "libre", sabeV .. ", " .. sabeM
    elseif vk then real, conj, sabe = "articulado", "articulado", sabeM
    elseif thk then real, conj, sabe = "guiado", "guiado", sabeV
    else real, conj, sabe = "libre", "empotrado", "nada" end
  elseif rot then
    if vk then
      real, conj, sabe = "rótula y apoyo", "apoyo simple", sabeM
      if thk then real, sabe = "rótula y empot.", sabeV .. " (un lado), " .. sabeM end
    elseif thk then real, conj, sabe = "rótula guiada", "apoyo interm.", sabeV .. " (un lado)"
    else real, conj, sabe = "rótula", "apoyo interm.", "nada" end
  else
    if thk and vk then real, conj, sabe = "empotrado", "libre", sabeV .. ", " .. sabeM
    elseif vk then real, conj, sabe = "apoyo", "rótula", sabeM
    elseif thk then real, conj, sabe = "guiado", "continuo", sabeV
    else real, conj, sabe = "continuo", "continuo", "nada" end
  end
  local resorte = (p.resorte and vk) or (p.resorte_giro and thk)
  if resorte then real = real .. " (resorte)" end
  return real, conj, sabe
end

local function cap_conj(C)
  local V = C.V
  local B = {}
  Pf(B, "Viga conjugada: del mismo largo, cargada con w' = M/EI (más κ), hacia arriba si es positiva.")
  Ec(B, "dV'/dx = w'")
  Ec(B, "dM'/dx = V'")
  Pf(B, "Su cortante V' es el giro θ de la viga real y su momento M' es la flecha v.")
  H(B, "Equivalencias")
  local filas = {}
  for k in ipairs(V.puntos) do
    local real, conj, sabe = equivalencia(C, k)
    filas[k] = { Vg.nombre_punto(V, k), real, conj, sabe }
  end
  Tab(B, { "Nodo", "Real", "Conjugada", "Se sabe" }, filas)
  Pf(B, "Un apoyo conjugado intermedio da una reacción R': es el salto de giro de la rótula. "
    .. "Una rótula conjugada fija M' = v.")
  -- valores conocidos distintos de cero
  local hay = false
  for k, p in ipairs(V.puntos) do
    local v = p.v and limpio(p.v, C.escV) or 0
    local th = (p.izq or p.der) and p.th and limpio(p.th, C.escT) or 0
    if (v ~= 0 or th ~= 0) and not hay then
      hay = true
      H(B, "Valores impuestos")
    end
    local donde = "Nodo " .. p.nodo .. " (x = " .. num(p.x) .. " " .. LG.u .. "), "
    if v ~= 0 then
      Pf(B, donde .. (p.resorte and "resorte: v = −R/k, con R de la viga real" or "asentamiento")
        .. ". En la conjugada es un momento concentrado conocido:")
      Ec(B, "M' = v = " .. f7(v) .. " " .. LG.u)
    end
    if th ~= 0 then
      Pf(B, donde .. (p.resorte_giro and "resorte de giro: θ = −M/k" or "giro impuesto")
        .. ". En la conjugada es una fuerza concentrada conocida:")
      Ec(B, "V' = θ = " .. f7(th) .. " rad")
    end
  end
  if C.hiper then
    H(B, "Viga real hiperestática")
    Pf(B, "La conjugada tiene menos reacciones que ecuaciones (sola sería inestable), pero la carga "
      .. "M/EI queda en equilibrio por sí sola. Las ecuaciones que sobran se verifican.")
  end
  return B
end

---------------------------------------------------------------------- 3. carga elastica
local function cap_carga(C)
  local V, u, F = C.V, C.u, C.u.F
  local B = {}
  Vg.bloques_reacciones(B, V, C.hiper, u)
  H(B, "Carga elástica w' = M/EI")
  Pf(B, "M en " .. u.uM .. " (positivo si tracciona abajo), EI en " .. u.uF .. "·" .. LG.u .. "². Resultante W en rad; "
    .. "Q es su momento respecto al borde izquierdo a del tramo. x desde el extremo izquierdo; s = x − a.")
  local filas = {}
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
    local ei = f7(t.EI * F)
    Ec(B, "EI" .. k .. " = " .. ei)
    if t.kap ~= 0 then
      Pf(B, "Gradiente térmico: se suma la curvatura κ = −α·Δg/h.")
      Ec(B, "κ" .. k .. " = " .. f7(t.kap) .. " 1/" .. LG.u)
    end
    local bordes = {}
    for n, s in ipairs({ 0, t.h }) do
      local m = 0
      for i = #t.c, 1, -1 do m = m * s + t.c[i] end
      bordes[n] = { num(t.x0 + s), num(limpio(m / (t.EI * F) + t.kap, C.escT / V.L)) }
    end
    Tab(B, { "x [" .. LG.u .. "]", "w' [1/" .. LG.u .. "]" }, bordes)
    local h = f7(t.h)
    Ec(B, "h = " .. h .. " " .. LG.u)
    local function integral(d)
      local s = {}
      for i, c in ipairs(t.c) do
        local n = i + d
        s[#s + 1] = { c, "·" .. h .. (n == 1 and "" or ("^" .. n .. "/" .. n)) }
      end
      local r = "(" .. suma(s) .. ")/" .. ei
      if t.kap ~= 0 then r = r .. " + " .. p7(t.kap) .. "·" .. h .. (d == 0 and "" or "^2/2") end
      return r
    end
    Ec(B, "W" .. k .. " = " .. integral(0))
    Ec(B, "W" .. k .. " = " .. f7(t.S) .. " rad")
    Ec(B, "Q" .. k .. " = " .. integral(1))
    Ec(B, "Q" .. k .. " = " .. f7(t.Q) .. " " .. LG.u)
    if t.xc then
      Pf(B, "Posición de W, desde x = 0:")
      Ec(B, "xc" .. k .. " = " .. f7(t.x0) .. " + " .. p7(t.Q) .. "/" .. p7(t.S) .. " = " .. f7(t.xc) .. " " .. LG.u)
    elseif t.Q ~= 0 then
      Pf(B, "W es casi nula pero hace momento (un par): no se usa posición. Su momento respecto a X es "
        .. "W·(X − a) − Q.")
    else
      Pf(B, "Sin carga elástica en este tramo.")
    end
    filas[k] = { tostring(k), num(t.x0), num(t.x1), num(t.S), t.xc and num(t.xc) or "-" }
  end
  H(B, "Resumen")
  Tab(B, { "Tramo", "de x", "a x", "W [rad]", "xc [" .. LG.u .. "]" }, filas)
  return B
end

---------------------------------------------------------------------- 4. reacciones conjugadas
local function cap_reac(C)
  local V = C.V
  local B = {}
  Pf(B, "Equilibrio de la conjugada. " .. (#C.seg > 1
    and "Se corta en los apoyos conjugados intermedios (rótulas reales). " or "")
    .. "V'I y M'I son la fuerza y el momento en el inicio I" .. (#C.seg > 1 and " de cada segmento." or "."))
  Pf(B, "En un corte: V' = V'I + ΣW y M' = M'I + V'I·(x − xI) + ΣW·(x − xc).")
  local function dato(q, letra)
    local p = C.pt[q.i]
    local que
    if q.vecino then que = "ya hallado con el segmento " .. q.vecino.n
    elseif p.resorte then que = "resorte"
    elseif q.v ~= 0 then que = "asentamiento"
    else que = "apoyo" end
    Pf(B, letra .. ": " .. con_x(C, q.i) .. ", M' conocido (" .. que .. "):")
    Ec(B, "M'" .. letra .. " = " .. f7(limpio(q.v, C.escV)) .. " " .. LG.u)
  end
  local function momento_I(g)
    local q, I = g.A, g.a
    local V0 = limpio(g.V0, C.escT)
    if q.i == I then
      Ec(B, "M'I = M'A = " .. f7(limpio(g.M0, C.escV)) .. " " .. LG.u)
      return
    end
    local XA, XI = X_de(C, q.i), X_de(C, I)
    local t = limpio(t_de(C, I, q.i, XA), C.escV)
    local brazo = "(" .. f7(XA) .. " − " .. f7(XI) .. ")"
    Pf(B, "ΣM' en A, desde I:")
    Ec(B, "ΣW·(xA − xc) = " .. t_texto(C, I, q.i) .. " = " .. f7(t) .. " " .. LG.u)
    Ec(B, f7(limpio(q.v, C.escV)) .. " = M'I + " .. p7(V0) .. "·" .. brazo .. " + " .. p7(t))
    Ec(B, "M'I = " .. p7(limpio(q.v, C.escV)) .. " − " .. p7(V0) .. "·" .. brazo .. " − " .. p7(t)
      .. " = " .. f7(limpio(g.M0, C.escV)) .. " " .. LG.u)
  end
  local function fuerza_I(g, i, v, nom)
    if i == g.a then
      Ec(B, "V'I = V'" .. nom .. " = " .. f7(limpio(g.V0, C.escT)) .. " rad")
      return
    end
    Pf(B, "ΣF' = 0 de I a " .. nom .. ":")
    Ec(B, "V'I = V'" .. nom .. " − ΣW = " .. p7(limpio(v, C.escT)) .. " − (" .. s_texto(C, g.a, i)
      .. ") = " .. f7(limpio(g.V0, C.escT)) .. " rad")
  end
  for n, g in ipairs(C.orden) do
    H(B, titulo_seg(C, g))
    if #C.seg > 1 then Pf(B, "Paso " .. n .. ". I es " .. con_x(C, g.a) .. ".") end
    if g.tipo == "giro" then
      local e, p = g.E, C.pt[g.E.i]
      local que = p.resorte_giro and "resorte de giro" or (e.th ~= 0 and "giro impuesto" or "empotramiento")
      Pf(B, "E: " .. con_x(C, e.i) .. ", V' conocido (" .. que .. "):")
      Ec(B, "V'E = " .. f7(limpio(e.th, C.escT)) .. " rad")
      dato(g.A, "A")
      fuerza_I(g, e.i, e.th, "E")
      momento_I(g)
    else
      local A, Bq = g.A, g.B
      local XA, XB = X_de(C, A.i), X_de(C, Bq.i)
      local vA, vB = limpio(A.v, C.escV), limpio(Bq.v, C.escV)
      local t = limpio(g.tAB, C.escV)
      dato(A, "A")
      dato(Bq, "B")
      Pf(B, "ΣM' en B del trozo A-B. Única incógnita, V'A:")
      Ec(B, "L = xB − xA = " .. f7(XB) .. " − " .. f7(XA) .. " = " .. f7(XB - XA) .. " " .. LG.u)
      Ec(B, "ΣW·(xB − xc) = " .. t_texto(C, A.i, Bq.i) .. " = " .. f7(t) .. " " .. LG.u)
      Ec(B, f7(vB) .. " = " .. p7(vA) .. " + V'A·" .. f7(XB - XA) .. " + " .. p7(t))
      Ec(B, "V'A = (" .. f7(vB) .. " − " .. p7(vA) .. " − " .. p7(t) .. ")/" .. f7(XB - XA)
        .. " = " .. f7(limpio(g.VA, C.escT)) .. " rad")
      fuerza_I(g, A.i, g.VA, "A")
      momento_I(g)
    end
  end

  local n, L = #C.T, V.L
  H(B, "Extremos y apoyos conjugados")
  Pf(B, "Fuerzas positivas hacia arriba. En x = 0 la fuerza es V'(0); en x = L es −V'(L).")
  Ec(B, "F'0 = " .. f7(C.V0) .. " rad")
  Ec(B, "M'0 = " .. f7(C.M0) .. " " .. LG.u)
  for j, q in ipairs(C.inter) do
    Pf(B, "Apoyo conjugado en " .. con_x(C, q.i) .. ": R' = V' der − V' izq (salto de giro).")
    Ec(B, "R'" .. j .. " = " .. p7(limpio(q.der, C.escT)) .. " − " .. p7(limpio(q.izq, C.escT))
      .. " = " .. f7(q.R) .. " rad")
  end
  Ec(B, "F'L = −V'(L) = " .. f7(C.VL == 0 and 0 or -C.VL) .. " rad")
  Ec(B, "M'L = " .. f7(C.ML) .. " " .. LG.u)

  -- reacciones: solo lo que no era dato
  local filas = {}
  local function fila(k, i, fz, mo)
    filas[#filas + 1] = { Vg.nombre_punto(V, k), num(X_de(C, i)), fz and num(fz) or "-", mo and num(mo) or "-" }
  end
  local function extremo(k, i, fz, mo)
    local p = V.puntos[k]
    local f = not ((p.izq or p.der) and p.th) and fz or nil
    local m = not p.v and mo or nil
    if f or m then fila(k, i, f, m) end
  end
  extremo(1, 0, C.V0, C.M0)
  for _, q in ipairs(C.inter) do fila(q.k, q.i, q.R, nil) end
  extremo(#V.puntos, n, -C.VL == 0 and 0 or -C.VL, C.ML)
  H(B, "Reacciones conjugadas")
  if #filas > 0 then
    Tab(B, { "Nodo", "x [" .. LG.u .. "]", "F' [rad]", "M' [" .. LG.u .. "]" }, filas)
  else
    Pf(B, "Ninguna: en la conjugada todo en los extremos era dato.")
  end

  H(B, "Equilibrio de toda la conjugada")
  -- ΣF' y ΣM' respecto a x = L
  local f, m = { C.V0 }, { C.M0, C.V0 * L }
  for _, q in ipairs(C.inter) do
    f[#f + 1] = q.R
    m[#m + 1] = q.R * (L - q.x)
  end
  local W = s_de(C, 0, n)
  f[#f + 1] = W
  f[#f + 1] = -C.VL
  m[#m + 1] = t_de(C, 0, n, L)
  m[#m + 1] = -C.ML
  local function total(t)
    local s, mag = 0, 0
    for _, v in ipairs(t) do s, mag = s + v, mag + abs(v) end
    return s, mag
  end
  local tf = { p7(C.V0) }
  for _, q in ipairs(C.inter) do tf[#tf + 1] = p7(q.R) end
  Pf(B, "ΣF' = F'0 + ΣR' + ΣW + F'L = 0:")
  local tw = s_texto(C, 0, n)
  Ec(B, "ΣF' = " .. concat(tf, " + ") .. " + (" .. tw .. ") + " .. p7(C.VL == 0 and 0 or -C.VL))
  local tm = { p7(C.M0), p7(C.V0) .. "·" .. f7(L) }
  for _, q in ipairs(C.inter) do tm[#tm + 1] = p7(q.R) .. "·(" .. f7(L) .. " − " .. f7(q.x) .. ")" end
  Pf(B, "ΣM' en x = L: M'0 + F'0·L + ΣR'·(L − x) + ΣW·(L − xc) − M'L = 0:")
  Ec(B, "ΣM' = " .. concat(tm, " + ") .. " + (" .. t_texto(C, 0, n) .. ") − " .. p7(C.ML))
  local vf, gf = total(f)
  local vm, gm = total(m)
  local bien = abs(vf) <= 1e-6 * gf + 1e-7 * C.escT and abs(vm) <= 1e-6 * gm + 1e-7 * C.escV
  add(B, bien and "ok" or "mal", bien and "ΣF' = 0 y ΣM' = 0: la conjugada está en equilibrio."
    or "La conjugada no equilibra.")

  -- condiciones que no se usaron para resolver
  local ch = {}
  local function revisa(que, obtenido, debe, esc, ud)
    ch[#ch + 1] = { que = que, a = obtenido, b = debe, esc = esc, ud = ud }
  end
  for _, g in ipairs(C.seg) do
    local sg = #C.seg > 1 and ", segmento " .. g.n or ""
    for i = g.a, g.b do
      local p = C.pt[i]
      if p and p.v and not C.usada_M[g.n .. ":" .. i] then
        revisa("M' en " .. nombre(C, i) .. sg, M_en(C, g, i), p.v, C.escV, " " .. LG.u)
      end
    end
    for _, e in ipairs(g.giros) do
      if not (g.tipo == "giro" and g.E == e) then
        revisa("V' en " .. nombre(C, e.i) .. sg, V_en(C, g, e.i), e.th, C.escT, " rad")
      end
    end
    local h = C.seg[g.n + 1]
    if h and not C.usada_rot[g.n] and not C.pt[g.b].v then
      revisa("M' a ambos lados de " .. nombre(C, g.b), M_en(C, g, g.b), h.M0, C.escV, " " .. LG.u)
    end
  end
  if #ch > 0 then
    H(B, "Condiciones sobrantes (verificación)")
    Pf(B, "No se usaron para resolver: el equilibrio debe cumplirlas solo.")
    for _, c in ipairs(ch) do
      local si = abs(c.a - c.b) <= 1e-6 * max(abs(c.a), abs(c.b)) + 1e-7 * c.esc
      add(B, si and "ok" or "mal", c.que .. ": " .. f7(limpio(c.a, c.esc)) .. c.ud
        .. (si and ", se cumple." or ", debía ser " .. f7(c.b) .. c.ud .. "."))
    end
  end
  return B
end

---------------------------------------------------------------------- 5. giro y flecha
local function maximo(C, B)
  local V, u, F = C.V, C.u, C.u.F
  H(B, "Máximo de |v|")
  local m = C.max
  if not m then
    Pf(B, "La viga no se desplaza: v = 0.")
    return
  end
  local t, k = C.T[m.k], m.k
  local tha, va = limpio(m.tha, C.escT), limpio(m.va, C.escV)
  if m.borde then
    Pf(B, "La mayor |M'| está en un borde del tramo " .. k .. " (ahí V' no es cero), x = " .. num(m.x) .. " " .. LG.u .. ".")
  else
    Pf(B, "M' es máximo donde V' = 0: en el tramo " .. k .. " el cortante V' cambia de signo. "
      .. "Desde su borde A la carga debe sumar −V'A.")
  end
  Ec(B, "V'A = " .. f7(tha) .. " rad")
  Ec(B, "M'A = " .. f7(va) .. " " .. LG.u)
  local ei = f7(t.EI * F)
  -- resultante (d = 0) o su momento respecto a x (d = 1) desde A hasta s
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
  if not m.borde then Ec(B, acumulada("s", 0) .. " = " .. f7(-tha)) end
  local s = f7(m.s)
  Ec(B, "s = " .. s .. " " .. LG.u .. ", x = " .. f7(t.x0) .. " + " .. s .. " = " .. num(m.x) .. " " .. LG.u)
  local S, tm = limpio(m.S, C.escT), limpio(m.t, C.escV)
  Ec(B, "W = " .. acumulada(s, 0) .. " = " .. f7(S) .. " rad")
  Ec(B, "Mw = " .. acumulada(s, 1) .. " = " .. f7(tm) .. " " .. LG.u)
  Ec(B, "M' = M'A + V'A·s + Mw = " .. p7(va) .. " + " .. p7(tha) .. "·" .. s .. " + " .. p7(tm)
    .. " = " .. f7(limpio(m.v, C.escV)) .. " " .. LG.u)
  local x = abs(m.x) <= 1e-9 * V.L and 0 or m.x
  Ec(B, "v máx = " .. num(m.v * u.D) .. " " .. u.uD .. " en x = " .. num(x) .. " " .. LG.u)
  Pf(B, m.v < 0 and "Negativa: hacia abajo." or "Positiva: hacia arriba.")
end

local function cap_giro(C)
  local u = C.u
  local B = {}
  Pf(B, "θ = V' y v = M'. Se avanza de un nodo A al siguiente B con el equilibrio del trozo de conjugada:")
  Ec(B, "V'B = V'A + ΣW")
  Ec(B, "M'B = M'A + V'A·(xB − xA) + ΣW·(xB − xc)")
  for _, g in ipairs(C.seg) do
    H(B, titulo_seg(C, g))
    local th, v = limpio(g.V0, C.escT), limpio(g.M0, C.escV)
    Pf(B, "Inicio A, " .. con_x(C, g.a) .. (g.n > 1 and ", a la derecha del apoyo conjugado:" or ":"))
    Ec(B, "V'A = " .. f7(th) .. " rad")
    Ec(B, "M'A = " .. f7(v) .. " " .. LG.u)
    local j = g.a
    for k = g.a + 1, g.b do
      if C.pt[k] then
        local tm = limpio(t_de(C, j, k, X_de(C, k)), C.escV)
        local thb, vb = limpio(V_en(C, g, k), C.escT), limpio(M_en(C, g, k), C.escV)
        local h = X_de(C, k) - X_de(C, j)
        Pf(B, "B = " .. con_x(C, k) .. ":")
        Ec(B, "V'B = V'A + ΣW = " .. p7(th) .. " + " .. s_texto(C, j, k) .. " = " .. f7(thb) .. " rad")
        Ec(B, "ΣW·(xB − xc) = " .. t_texto(C, j, k) .. " = " .. f7(tm) .. " " .. LG.u)
        Ec(B, "M'B = M'A + V'A·(xB − xA) + ΣW·(xB − xc) = " .. p7(v) .. " + " .. p7(th) .. "·" .. f7(h)
          .. " + " .. p7(tm) .. " = " .. f7(vb) .. " " .. LG.u)
        th, v, j = thb, vb, k
      end
    end
  end
  H(B, "En los nodos")
  local filas = {}
  for i, q in ipairs(C.val) do filas[i] = { q.nombre, num(q.x), num(q.th), num(q.v * u.D) } end
  Tab(B, { "Nodo", "x [" .. LG.u .. "]", "θ [rad]", "v [" .. u.uD .. "]" }, filas)
  maximo(C, B)
  return B
end

---------------------------------------------------------------------- 6. comprobacion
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

-- El equilibrio se resuelve una sola vez, al abrir el primer capitulo que lo use.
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
  cap("Viga conjugada", cap_conj)
  cap("Carga elástica", cap_carga)
  cap("Reacciones conjugadas", cap_reac)
  cap("Giro y flecha", cap_giro)
  cap("Comprobación", cap_comprob)
  return { metodo = R.nombre, caps = caps }
end

return R
