-- metodos/tresmom.lua: memoria de la ecuacion de los tres momentos (vigas continuas).
-- Contrato: docs/memoria.md §1, §2, §5 y §11. Sin interfaz: devuelve capitulos y bloques.
-- Eje X de izquierda a derecha; M positivo tracciona abajo; V = dM/dX (+ m con momento repartido). Un momento antihorario m
-- en el nodo de un apoyo hace M(derecha) = M(izquierda) - m.
-- El modelo no se vuelve a resolver: res solo se usa en la comprobacion.
local LG = require("core.largo")
local Elem = require("core.elemento")
local E = require("core.esfuerzos")
local P = require("core.poly")
local LA = require("core.linalg")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"
local base = require("metodos.fuerzas").base

local R = { id = "tresmom", nombre = "Tres momentos" }

local abs, max = math.abs, math.max
local concat = table.concat
local num, par, limpio = base.num, base.par, base.limpio
local H, Pf, Ec, Tab, Mat, add = base.H, base.Pf, base.Ec, base.Tab, base.Mat, base.add

local TOL = 1e-6      -- tolerancia relativa de las comprobaciones

---------------------------------------------------------------------- geometria
-- Viga continua del modelo: { orden, x, barra, sentido, apoyos, vanos, volI, volD } | nil, motivo
local function analizar(modelo)
  local nodos, barras = modelo.nodos or {}, modelo.barras or {}
  if #barras == 0 then return nil, "No hay barras." end
  local orden = {}
  for i = 1, #nodos do orden[i] = i end
  table.sort(orden, function(a, b) return nodos[a].x < nodos[b].x end)
  local largo = nodos[orden[#orden]].x - nodos[orden[1]].x
  local tol = 1e-6 * max(largo, 1e-9)
  local pos = {}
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

  local apoyos = {}
  for k, i in ipairs(orden) do
    local ap = nodos[i].apoyo
    if ap then
      if (ap.kx or 0) > 0 or (ap.ky or 0) > 0 or (ap.kr or 0) > 0 then
        return nil, "Hay un resorte en el nodo " .. i .. ": no se admite."
      end
      if ap.rz and not ap.uy then
        return nil, "El nodo " .. i .. " impide el giro sin apoyo vertical: no se admite."
      end
      if ap.uy then
        apoyos[#apoyos + 1] = { k = k, nodo = i, x = nodos[i].x, fijo = ap.rz and true or false,
          v = ap.dy or 0, th = ap.rz and ap.drz or 0 }
      end
    end
  end
  if #apoyos == 0 then return nil, "No hay apoyos verticales." end

  -- rotulas: solo en apoyos
  local por_nodo = {}
  for _, a in ipairs(apoyos) do por_nodo[a.nodo] = a end
  for e, b in ipairs(barras) do
    for _, x in ipairs({ { b.ni, b.rot_i, sentido[e] }, { b.nj, b.rot_j, -sentido[e] } }) do
      if x[2] then
        local a = por_nodo[x[1]]
        if not a then
          return nil, "Rótula fuera de un apoyo (nodo " .. x[1] .. "): no se admite."
        end
        -- sentido 1: la barra sale hacia la derecha del nodo
        if x[3] > 0 then a.rot_d = true else a.rot_i = true end
      end
    end
  end

  -- un tramo de la viga entre los nodos de orden k0 y k1
  local function tramo(k0, k1)
    local t = { k0 = k0, k1 = k1, x0 = nodos[orden[k0]].x, ni = orden[k0], nj = orden[k1], barras = {} }
    t.L = nodos[t.nj].x - t.x0
    for k = k0, k1 - 1 do t.barras[#t.barras + 1] = barra[k] end
    return t
  end
  local vanos = {}
  for n = 1, #apoyos - 1 do
    local v = tramo(apoyos[n].k, apoyos[n + 1].k)
    for c, e in ipairs(v.barras) do
      local b = barras[e]
      local EI = b.E * b.I
      if not v.EI then
        v.EI = EI
      elseif abs(EI - v.EI) > 1e-9 * v.EI then
        return nil, "EI cambia sin apoyo en el nodo " .. orden[v.k0 + c - 1] .. ": no se admite."
      end
    end
    vanos[n] = v
  end
  local G = { nodos = nodos, barras = barras, orden = orden, sentido = sentido, apoyos = apoyos, vanos = vanos }
  local primero, ultimo = apoyos[1], apoyos[#apoyos]
  if primero.k > 1 then G.volI = tramo(1, primero.k) end
  if ultimo.k < #orden then G.volD = tramo(ultimo.k, #orden) end

  -- momentos de cada lado del apoyo: cuales son incognitas
  local nx = 0
  for n, a in ipairs(apoyos) do
    local m = nodos[a.nodo].carga and nodos[a.nodo].carga.mz or 0
    a.m = m
    local hay_i, hay_d = vanos[n - 1] ~= nil, vanos[n] ~= nil
    if a.fijo then
      if hay_i and not a.rot_i then nx = nx + 1; a.ui = nx end
      if hay_d and not a.rot_d then nx = nx + 1; a.ud = nx end
    elseif hay_i and hay_d and not a.rot_i and not a.rot_d then
      nx = nx + 1
      a.ui, a.ud = nx, nx
    end
  end
  if nx == 0 then
    return nil, "No hay momentos de apoyo desconocidos: basta con la estática."
  end
  G.nx = nx
  return G
end

---------------------------------------------------------------------- cargas
-- Cargas verticales (+ arriba), momentos y curvaturas termicas del tramo, con x desde su inicio.
local function recoger(G, t, extremos)
  local cargas, kaps, axial = {}, {}, false
  for c, e in ipairs(t.barras) do
    local b = G.barras[e]
    local k = t.k0 + c - 1
    local x0, x1 = G.nodos[G.orden[k]].x, G.nodos[G.orden[k + 1]].x
    local off, L, s = x0 - t.x0, x1 - x0, G.sentido[e]
    local function X(a)
      a = a < 0 and 0 or (a > L and L or a)
      return off + (s > 0 and a or L - a)
    end
    for _, q in ipairs(b.cargas or {}) do
      if q.t == "T" then
        local eps, kap = Elem.termica(q)
        if eps ~= 0 then axial = true end
        if kap ~= 0 then kaps[#kaps + 1] = { x0 = off, x1 = off + L, k = kap * s } end
      elseif q.t == "M" then
        if (q.m or 0) ~= 0 then cargas[#cargas + 1] = { t = "M", a = X(q.a or 0), m = q.m } end
      elseif q.t == "m" then
        -- el sentido de giro no cambia si la barra va al reves; los extremos si
        local a, z = X(q.a or 0), X(q.b or L)
        if s < 0 then a, z = z, a end
        if z - a > 1e-12 and (q.m or 0) ~= 0 then cargas[#cargas + 1] = { t = "m", a = a, b = z, m = q.m } end
      else
        local gx, gy = Elem.dir_global(q.dir, s, 0)
        if q.t == "P" then
          local p = q.p or 0
          if p * gx ~= 0 then axial = true end
          if p * gy ~= 0 then cargas[#cargas + 1] = { t = "P", a = X(q.a or 0), p = p * gy, dir = "GY" } end
        else
          local w1, w2 = q.w1 or 0, q.w2 or q.w1 or 0
          local a, z = X(q.a or 0), X(q.b or L)
          if s < 0 then a, z, w1, w2 = z, a, w2, w1 end
          if z - a > 1e-12 then
            if gx ~= 0 and (w1 ~= 0 or w2 ~= 0) then axial = true end
            if gy ~= 0 and (w1 ~= 0 or w2 ~= 0) then
              cargas[#cargas + 1] = { t = "w", a = a, b = z, w1 = w1 * gy, w2 = w2 * gy, dir = "GY" }
            end
          end
        end
      end
    end
  end
  -- nodos sin apoyo: interiores y, en voladizos, tambien la punta
  local k0, k1 = t.k0 + 1, t.k1 - 1
  if extremos == "I" then k0 = t.k0 elseif extremos == "D" then k1 = t.k1 end
  for k = k0, k1 do
    local n = G.nodos[G.orden[k]]
    local c, a = n.carga or {}, n.x - t.x0
    if (c.fx or 0) ~= 0 then axial = true end
    if (c.fy or 0) ~= 0 then cargas[#cargas + 1] = { t = "P", a = a, p = c.fy, dir = "GY" } end
    if (c.mz or 0) ~= 0 then cargas[#cargas + 1] = { t = "M", a = a, m = c.mz } end
  end
  -- une cargas uniformes iguales y seguidas
  table.sort(cargas, function(a, b) return (a.a or 0) < (b.a or 0) end)
  local i = 1
  while i <= #cargas do
    local q = cargas[i]
    local j = i + 1
    while q.t == "w" and q.w1 == q.w2 and j <= #cargas do
      local r = cargas[j]
      if r.t == "w" and r.w1 == q.w1 and r.w2 == q.w1 and abs(r.a - q.b) <= 1e-9 * t.L then
        q.b = r.b
        table.remove(cargas, j)
      else
        j = j + 1
      end
    end
    i = i + 1
  end
  return cargas, kaps, axial
end

-- M(x) por tramos (core.esfuerzos) de una viga de longitud L con las fuerzas de extremo fl.
local function diagrama(L, cargas, fl)
  local r = { barras = { { L = L, c = 1, s = 0, fl = fl, dl = { 0, 0, 0, 0, 0, 0 } } } }
  E.construir({ barras = { { E = 1, A = 1, I = 1, cargas = cargas } } }, r)
  return r.barras[1].tramos
end

-- Viga simple: M0(x), sus fuerzas de extremo, area A y momento estatico Q = ∫M0·x dx.
local function simple(L, cargas)
  local _, fc = Elem.condensar(Elem.rigidez(1, 1, 1, L),
    Elem.empotramiento({ E = 1, A = 1, I = 1, cargas = cargas }, L, 1, 0), true, true)
  local tr = diagrama(L, cargas, { 0, fc[2], 0, 0, fc[5], 0 })
  local A, Q, mag = 0, 0, 0
  for _, t in ipairs(tr) do
    local a = base.integral({ 1 }, t.M, t.x0, t.x1)
    A = A + a
    mag = mag + abs(a)
    Q = Q + base.integral({ 0, 1 }, t.M, t.x0, t.x1)
  end
  return { tr = tr, fc = fc, A = limpio(A, mag), Q = limpio(Q, mag * L), mag = mag }
end

---------------------------------------------------------------------- calculo
local function calcular(modelo, res, u)
  local G = assert(analizar(modelo))
  local C = { G = G, modelo = modelo, res = res, u = u }
  local axial = false
  for _, b in ipairs(modelo.barras) do
    for _, q in ipairs(b.cargas or {}) do
      if q.t == "T" and (q.du or 0) ~= 0 then axial = true end
    end
  end

  -- vanos: M0 y angulos de viga simple (φi en el apoyo izquierdo, φd en el derecho)
  for n, v in ipairs(G.vanos) do
    local cargas, kaps, ax = recoger(G, v)
    axial = axial or ax
    local s = simple(v.L, cargas)
    local Ti, Td = 0, 0
    for _, k in ipairs(kaps) do
      local td = k.k * (k.x1 * k.x1 - k.x0 * k.x0) / (2 * v.L)
      Td = Td + td
      Ti = Ti + k.k * (k.x1 - k.x0) - td
    end
    v.n, v.cargas, v.kaps, v.M0, v.Ti, v.Td = n, cargas, kaps, s, Ti, Td
    v.phd = s.Q / (v.L * v.EI) + Td
    v.phi = (s.A * v.L - s.Q) / (v.L * v.EI) + Ti
    v.dv = G.apoyos[n + 1].v - G.apoyos[n].v
  end

  -- voladizos: momento y cortante en el apoyo, por estatica
  for _, lado in ipairs({ "I", "D" }) do
    local t = G["vol" .. lado]
    if t then
      local cargas, _, ax = recoger(G, t, lado)
      axial = axial or ax
      local _, Fy, Mo = Elem.resultante({ cargas = cargas }, 0, 0, 1, 0, t.L)
      local esc = 0
      for _, q in ipairs(cargas) do
        esc = esc + (q.t == "M" and abs(q.m) or q.t == "P" and abs(q.p) * t.L
          or q.t == "m" and abs(q.m) * (q.b - q.a)
          or max(abs(q.w1), abs(q.w2)) * (q.b - q.a) * t.L)
      end
      t.cargas, t.Fy, t.Mo = cargas, limpio(Fy, esc / t.L), Mo
      if lado == "I" then
        t.M, t.V = limpio(t.L * Fy - Mo, esc), t.Fy
        t.tr = diagrama(t.L, cargas, { 0, 0, 0, 0, 0, 0 })
      else
        t.M, t.V = limpio(Mo, esc), -t.Fy
        t.tr = diagrama(t.L, cargas, { 0, -Fy, -Mo, 0, 0, 0 })
      end
    end
  end
  C.axial = axial

  -- momentos a cada lado de los apoyos: X[k] + c
  local na = #G.apoyos
  for n, a in ipairs(G.apoyos) do
    local Mvi = n == 1 and G.volI and G.volI.M or 0
    local Mvd = n == na and G.volD and G.volD.M or 0
    local i, d = { c = 0 }, { c = 0 }
    if a.fijo then
      if a.ui then i.k = a.ui elseif n == 1 then i.c = Mvi end
      if a.ud then d.k = a.ud elseif n == na then d.c = Mvd end
    elseif a.ui then
      i.k, d.k, d.c = a.ui, a.ud, -a.m
    elseif n == 1 then
      i.c = Mvi
      d.c = (a.rot_d and 0) or Mvi - a.m
      if na == 1 then d.c = Mvd end
    elseif n == na then
      d.c = Mvd
      i.c = (a.rot_i and 0) or Mvd + a.m
    else
      if a.rot_i then d.c = a.rot_d and 0 or -a.m else i.c = a.m end
    end
    a.Mi, a.Md = i, d
  end

  -- nombres de las incognitas
  C.etq = {}
  for _, a in ipairs(G.apoyos) do
    if a.ui and a.ud and a.ui ~= a.ud then
      C.etq[a.ui], C.etq[a.ud] = "M" .. a.nodo .. "(izq)", "M" .. a.nodo .. "(der)"
    else
      if a.ui then C.etq[a.ui] = "M" .. a.nodo end
      if a.ud then C.etq[a.ud] = "M" .. a.nodo end
    end
  end

  -- ecuaciones
  local igual = true
  for _, v in ipairs(G.vanos) do
    if abs(v.EI - G.vanos[1].EI) > 1e-9 * G.vanos[1].EI then igual = false end
  end
  C.igual = igual
  C.EI = igual and G.vanos[1].EI or nil
  local mult = C.EI or 1
  local ecs = {}
  -- lado izquierdo: Σ (L/EI)·(peso·momento)
  local function ecuacion(n, tipo)
    local a = G.apoyos[n]
    local q = { n = n, tipo = tipo, izq = {}, coef = {}, rhs = 0 }
    local vi, vd = G.vanos[n - 1], G.vanos[n]
    local mag = 0
    local function lado(v, peso, M)
      local f = v.L / v.EI * mult
      q.izq[#q.izq + 1] = { v = v, peso = peso, M = M }
      if M.k then q.coef[M.k] = (q.coef[M.k] or 0) + peso * f end
      q.rhs = q.rhs - peso * f * M.c
      mag = mag + abs(peso * f * M.c)
    end
    local function termino(x)
      q.rhs = q.rhs + x * mult
      mag = mag + abs(x * mult)
    end
    if tipo ~= "d" then -- usa el vano de la izquierda
      lado(vi, 1, G.apoyos[n - 1].Md)
      lado(vi, 2, a.Mi)
      termino(-6 * vi.phd)
      termino(-6 * vi.dv / vi.L)
    end
    if tipo ~= "i" then
      lado(vd, 2, a.Md)
      lado(vd, 1, G.apoyos[n + 1].Mi)
      termino(-6 * vd.phi)
      termino(6 * vd.dv / vd.L)
    end
    if tipo == "i" then termino(6 * a.th) elseif tipo == "d" then termino(-6 * a.th) end
    q.rhs = limpio(q.rhs, mag)
    ecs[#ecs + 1] = q
  end
  for n, a in ipairs(G.apoyos) do
    if a.fijo then
      if a.ui then ecuacion(n, "i") end
      if a.ud then ecuacion(n, "d") end
    elseif a.ui then
      ecuacion(n, "c")
    end
  end
  C.ecs = ecs
  local A, b = {}, {}
  for r, q in ipairs(ecs) do
    A[r] = {}
    for k = 1, G.nx do A[r][k] = q.coef[k] or 0 end
    b[r] = q.rhs
  end
  C.A, C.b = A, b
  C.X = assert(LA.solve(A, b, G.nx))

  -- momentos de apoyo, M(x) y cortantes
  local escM = 1e-6
  for e = 1, #modelo.barras do
    for a = 1, 6 do escM = max(escM, abs(res.barras[e].fl[a])) end
  end
  for _, x in ipairs(C.X) do escM = max(escM, abs(x)) end
  for _, v in ipairs(G.vanos) do escM = max(escM, v.M0.mag / v.L, abs(v.M0.fc[2]), abs(v.M0.fc[5])) end
  C.esc = escM
  local function valor(M) return limpio((M.k and C.X[M.k] or 0) + M.c, escM) end
  for _, a in ipairs(G.apoyos) do a.vi, a.vd = valor(a.Mi), valor(a.Md) end
  for n, v in ipairs(G.vanos) do
    v.Ml, v.Mr = G.apoyos[n].vd, G.apoyos[n + 1].vi
    v.dM = limpio(v.Mr - v.Ml, escM) / v.L
    v.V0i, v.V0d = v.M0.fc[2], -v.M0.fc[5]
    v.Vi, v.Vd = limpio(v.V0i + v.dM, escM), limpio(v.V0d + v.dM, escM)
    v.tr = {}
    for _, t in ipairs(v.M0.tr) do
      v.tr[#v.tr + 1] = { x0 = t.x0, x1 = t.x1, M = P.add(t.M, { v.Ml, v.dM }) }
    end
  end
  for n, a in ipairs(G.apoyos) do
    local der = G.vanos[n] and G.vanos[n].Vi or (G.volD and G.volD.V or 0)
    local izq = G.vanos[n - 1] and G.vanos[n - 1].Vd or (G.volI and G.volI.V or 0)
    local c = G.nodos[a.nodo].carga or {}
    a.Ry = limpio(der - izq - (c.fy or 0), escM)
    a.Rm = a.fijo and limpio(a.vi - a.vd - a.m, escM) or nil
  end
  return C
end

---------------------------------------------------------------------- textos
local function EIf(C, EI) return num(EI * C.u.F) end
local function unEI(C) return C.u.uF .. "·" .. LG.u .. "²" end
local function nom_vano(v) return "Vano " .. v.n .. " (nodos " .. v.ni .. "-" .. v.nj .. ")" end

-- M(x) por tramos, en unidades visibles.
local function polinomios(B, C, nombre, tr, L)
  for _, t in ipairs(tr) do
    local p = {}
    for i = 1, #t.M do p[i] = limpio(t.M[i] * L ^ (i - 1), C.esc) ~= 0 and t.M[i] * C.u.F or 0 end
    Ec(B, "[" .. num(t.x0) .. ", " .. num(t.x1) .. "]: " .. nombre .. " = " .. P.tostring_sig(p, "x", 5, false, L))
  end
end

---------------------------------------------------------------------- 2. vanos y apoyos
local function cap_vanos(C)
  local G, u, F = C.G, C.u, C.u.F
  local B = {}
  Pf(B, "Apoyos y vanos de izquierda a derecha. M positivo tracciona abajo.")
  H(B, "Apoyos")
  local filas = {}
  for n, a in ipairs(G.apoyos) do
    local tipo = a.fijo and "empotrado" or ((n == 1 or n == #G.apoyos) and "extremo" or "intermedio")
    filas[n] = { tostring(a.nodo), num(a.x), tipo, num(a.v), a.fijo and num(a.th) or "-" }
  end
  Tab(B, { "Nodo", "x [" .. LG.u .. "]", "Tipo", "v [" .. LG.u .. "]", "Giro [rad]" }, filas)
  if #G.vanos > 0 then
    H(B, "Vanos")
    filas = {}
    for n, v in ipairs(G.vanos) do
      filas[n] = { tostring(n), v.ni .. "-" .. v.nj, num(v.L), EIf(C, v.EI) }
    end
    Tab(B, { "Vano", "Nodos", "L [" .. LG.u .. "]", "EI [" .. unEI(C) .. "]" }, filas)
    for _, v in ipairs(G.vanos) do
      if #v.barras > 1 then
        Pf(B, "El vano " .. v.n .. " une las barras " .. concat(v.barras, ", ") .. " (mismo EI).")
      end
    end
  end
  for _, lado in ipairs({ "I", "D" }) do
    local t = G["vol" .. lado]
    if t then
      local a = lado == "I" and G.apoyos[1] or G.apoyos[#G.apoyos]
      H(B, "Voladizo " .. (lado == "I" and "izquierdo" or "derecho"))
      Pf(B, "Nodos " .. t.ni .. "-" .. t.nj .. ", L = " .. num(t.L) .. " " .. LG.u .. ". Su momento sale de la estática.")
      Ec(B, "M" .. a.nodo .. " = Σ momentos de las cargas del voladizo = " .. num(t.M * F) .. " " .. u.uM)
      Ec(B, "V junto al apoyo = " .. num(t.V * F) .. " " .. u.uF)
    end
  end
  H(B, "Momentos de apoyo")
  for n, a in ipairs(G.apoyos) do
    local nom = "M" .. a.nodo
    if a.fijo then
      if a.ui then Ec(B, C.etq[a.ui] .. ": incógnita (lado izquierdo)") end
      if a.ud then Ec(B, C.etq[a.ud] .. ": incógnita (lado derecho)") end
      if a.rot_i or a.rot_d then Pf(B, "Rótula en el nodo " .. a.nodo .. ": M = 0 en ese lado.") end
    elseif a.ui then
      Ec(B, nom .. ": incógnita")
      if a.m ~= 0 then
        Pf(B, "Momento en el nodo " .. a.nodo .. ": " .. nom .. " es el valor a la izquierda.")
        Ec(B, nom .. "(der) = " .. nom .. " − " .. par(a.m * F))
      end
    else
      local iz, de = num(a.Mi.c * F), num(a.Md.c * F)
      if iz == de then
        Ec(B, nom .. " = " .. iz .. " " .. u.uM .. " (conocido)")
      else
        if n > 1 or G.volI then Ec(B, nom .. "(izq) = " .. iz .. " " .. u.uM .. " (conocido)") end
        if n < #G.apoyos or G.volD then Ec(B, nom .. "(der) = " .. de .. " " .. u.uM .. " (conocido)") end
      end
      if a.rot_i or a.rot_d then Pf(B, "Hay rótula en el nodo " .. a.nodo .. ".") end
    end
  end
  if C.axial then
    add(B, "p", "Las cargas axiales y Δu no producen M: no se usan en este método.")
  end
  return B
end

---------------------------------------------------------------------- 3. diagramas M0
local function carga_M0(B, C, v, q, i)
  local u, F, L = C.u, C.u.F, v.L
  local s = simple(L, { q })
  local unA = u.uF .. "·" .. LG.u .. "²"
  local completa = q.t == "w" and q.w1 == q.w2 and q.a <= 1e-9 * L and q.b >= L * (1 - 1e-9)
  if completa then
    local w = -q.w1
    Pf(B, "Carga " .. i .. ": uniforme en todo el vano, w = " .. num(w * F) .. " " .. u.uF .. "/" .. LG.u .. " (+ abajo).")
    Ec(B, "A = w·L³/12 = " .. par(w * F) .. "·" .. num(L) .. "³/12 = " .. num(w * L * L * L / 12 * F) .. " " .. unA)
    Ec(B, "a = b = L/2 = " .. num(L / 2) .. " " .. LG.u)
  elseif q.t == "P" then
    local p, d = -q.p, q.a
    local e = L - d
    Pf(B, "Carga " .. i .. ": puntual P = " .. num(p * F) .. " " .. u.uF .. " (+ abajo), a d = "
      .. num(d) .. " " .. LG.u .. " de la izquierda, e = L − d = " .. num(e) .. " " .. LG.u .. ".")
    Ec(B, "A = P·d·e/2 = " .. par(p * F) .. "·" .. num(d) .. "·" .. num(e) .. "/2 = "
      .. num(p * d * e / 2 * F) .. " " .. unA)
    Ec(B, "a = (L + d)/3 = " .. num((L + d) / 3) .. " " .. LG.u)
    Ec(B, "b = (L + e)/3 = " .. num((L + e) / 3) .. " " .. LG.u)
  else
    local que
    if q.t == "m" then
      que = "momento repartido " .. num(q.m * F) .. " " .. u.uM .. "/" .. LG.u .. " (+ antihorario), de " .. num(q.a)
        .. " a " .. num(q.b) .. " " .. LG.u
    elseif q.t == "M" then
      que = "momento " .. num(q.m * F) .. " " .. u.uM .. " (+ antihorario) a " .. num(q.a) .. " " .. LG.u
    else
      que = "distribuida de " .. num(-q.w1 * F) .. " a " .. num(-q.w2 * F) .. " " .. u.uF .. "/m (+ abajo), de "
        .. num(q.a) .. " a " .. num(q.b) .. " " .. LG.u
    end
    Pf(B, "Carga " .. i .. ": " .. que .. ". Por integración:")
    Ec(B, "A = ∫M0 dx = " .. num(s.A * F) .. " " .. unA)
    if s.A ~= 0 and abs(s.A) > 1e-6 * s.mag then
      local a = s.Q / s.A
      Ec(B, "a = ∫M0·x dx / A = " .. num(a) .. " " .. LG.u)
      Ec(B, "b = L − a = " .. num(L - a) .. " " .. LG.u)
    else
      Pf(B, "El área total es nula: se usa el momento del área.")
      Ec(B, "∫M0·x dx = " .. num(s.Q * F) .. " " .. u.uF .. "·" .. LG.u .. "³")
    end
  end
end

local function cap_M0(C)
  local G, u, F = C.G, C.u, C.u.F
  local B = {}
  Pf(B, "M0 = momento de cada vano como viga simple. A es su área; a y b, las distancias del "
    .. "centroide al apoyo izquierdo y derecho.")
  if #G.vanos == 0 then Pf(B, "No hay vanos.") end
  for _, v in ipairs(G.vanos) do
    H(B, nom_vano(v))
    for i, q in ipairs(v.cargas) do carga_M0(B, C, v, q, i) end
    if #v.cargas == 0 then
      Pf(B, "Sin cargas en el vano: M0 = 0.")
    else
      polinomios(B, C, "M0", v.M0.tr, v.L)
      Ec(B, "ΣA·a/L = " .. num(v.M0.Q / v.L * F) .. " " .. u.uF .. "·" .. LG.u .. "²")
      Ec(B, "ΣA·b/L = " .. num((v.M0.A * v.L - v.M0.Q) / v.L * F) .. " " .. u.uF .. "·" .. LG.u .. "²")
    end
    if #v.kaps > 0 then
      Pf(B, "Gradiente: κ = −α·Δg/h (curvatura impuesta).")
      for _, k in ipairs(v.kaps) do
        Ec(B, "κ = " .. num(k.k) .. " 1/" .. LG.u .. " en [" .. num(k.x0) .. ", " .. num(k.x1) .. "]")
      end
      Ec(B, "∫κ·x/L dx = " .. num(v.Td) .. " rad")
      Ec(B, "∫κ·(1 − x/L) dx = " .. num(v.Ti) .. " rad")
    end
    -- angulos que entran en las ecuaciones
    local k = C.EI and C.EI * F or 1
    local n = C.EI and "EI·φ" or "φ"
    local d = C.EI and (" " .. unEI(C)) or " rad"
    Pf(B, "φ1 vale en su apoyo derecho; φ2, en el izquierdo.")
    Ec(B, n .. "1(" .. v.n .. ") = " .. (C.EI and "" or "ΣA·a/(L·EI)" .. (#v.kaps > 0 and " + κ" or "") .. " = ")
      .. num(v.phd * k) .. d)
    Ec(B, n .. "2(" .. v.n .. ") = " .. (C.EI and "" or "ΣA·b/(L·EI)" .. (#v.kaps > 0 and " + κ" or "") .. " = ")
      .. num(v.phi * k) .. d)
  end
  return B
end

---------------------------------------------------------------------- 4. ecuaciones
local function texto_M(C, M)
  local F = C.u.F
  if not M.k then return par(M.c * F) end
  if M.c == 0 then return C.etq[M.k] end
  return "(" .. C.etq[M.k] .. (M.c < 0 and " − " or " + ") .. num(abs(M.c) * F) .. ")"
end

local function texto_f(C, v)
  if C.EI then return num(v.L) end
  return num(v.L) .. "/" .. EIf(C, v.EI)
end

local function sustitucion(C, q)
  local G, F = C.G, C.u.F
  local a = G.apoyos[q.n]
  local vi, vd = G.vanos[q.n - 1], G.vanos[q.n]
  local izq = {}
  local t = q.izq
  if q.tipo == "c" and t[2].M.k == t[3].M.k and t[2].M.c == t[3].M.c then
    izq = { texto_M(C, t[1].M) .. "·" .. texto_f(C, vi),
      "2·" .. texto_M(C, a.Mi) .. "·(" .. texto_f(C, vi) .. " + " .. texto_f(C, vd) .. ")",
      texto_M(C, t[4].M) .. "·" .. texto_f(C, vd) }
  else
    for i, x in ipairs(t) do
      izq[i] = (x.peso == 2 and "2·" or "") .. texto_M(C, x.M) .. "·" .. texto_f(C, x.v)
    end
  end
  local k = C.EI and C.EI * F or 1
  local der = {}
  if q.tipo ~= "d" then der[#der + 1] = "6·" .. par(vi.phd * k) end
  if q.tipo ~= "i" then der[#der + 1] = "6·" .. par(vd.phi * k) end
  local s = concat(izq, " + ") .. " = −" .. concat(der, " − ")
  -- asentamientos y giro impuesto
  local m = C.EI and ("·" .. num(C.EI * F)) or ""
  local function cuerda(v, n)
    return "(" .. num(G.apoyos[n + 1].v) .. " − " .. par(G.apoyos[n].v) .. ")/" .. num(v.L)
  end
  local ci = q.tipo ~= "d" and vi.dv ~= 0
  local cd = q.tipo ~= "i" and vd.dv ~= 0
  local th = q.tipo ~= "c" and a.th ~= 0
  if ci or cd or th then
    local r = ""
    if q.tipo == "c" then
      r = cuerda(vd, q.n) .. " − " .. cuerda(vi, q.n - 1)
    elseif q.tipo == "i" then
      r = par(a.th) .. " − " .. cuerda(vi, q.n - 1)
    else
      r = cuerda(vd, q.n) .. " − " .. par(a.th)
    end
    s = s .. " + 6" .. m .. "·[" .. r .. "]"
  end
  return s
end

local function reducida(C, q)
  local F = C.u.F
  local kA = C.EI and 1 or 1 / F
  local kb = C.EI and F or 1
  local t = {}
  for k = 1, C.G.nx do
    if q.coef[k] then t[#t + 1] = num(q.coef[k] * kA) .. "·" .. C.etq[k] end
  end
  return concat(t, " + ") .. " = " .. num(q.rhs * kb)
end

local function cap_ecs(C)
  local G, u = C.G, C.u
  local B = {}
  H(B, "Fórmula general")
  if C.EI then
    Ec(B, "M(i−1)·L1 + 2·Mi·(L1 + L2) + M(i+1)·L2 = −6·EI·φ1 − 6·EI·φ2 + 6·EI·[Δv2/L2 − Δv1/L1]")
    Pf(B, "Todos los EI son iguales (" .. EIf(C, C.EI) .. " " .. unEI(C) .. "): se multiplica por EI. "
      .. "EI·φ1 = A1·a1/L1 y EI·φ2 = A2·b2/L2.")
  else
    Ec(B, "M(i−1)·L1/EI1 + 2·Mi·(L1/EI1 + L2/EI2) + M(i+1)·L2/EI2 = −6·φ1 − 6·φ2 + 6·[Δv2/L2 − Δv1/L1]")
    Pf(B, "φ1 = A1·a1/(L1·EI1) y φ2 = A2·b2/(L2·EI2), con EI en " .. unEI(C) .. ".")
  end
  Pf(B, "1 = vano a la izquierda, 2 = vano a la derecha; Δv = v derecho − v izquierdo del vano. "
    .. "M en " .. u.uM .. ".")
  local emp = false
  for _, a in ipairs(G.apoyos) do emp = emp or a.fijo end
  if emp then
    Pf(B, "Empotramiento: solo queda un vano y su giro es el del apoyo (θ).")
    Ec(B, C.EI and "izq: (M(i−1) + 2·Mi)·L1 = −6·EI·φ1 + 6·EI·[θ − Δv1/L1]"
      or "izq: (M(i−1) + 2·Mi)·L1/EI1 = −6·φ1 + 6·[θ − Δv1/L1]")
    Ec(B, C.EI and "der: (2·Mi + M(i+1))·L2 = −6·EI·φ2 + 6·EI·[Δv2/L2 − θ]"
      or "der: (2·Mi + M(i+1))·L2/EI2 = −6·φ2 + 6·[Δv2/L2 − θ]")
  end
  for _, q in ipairs(C.ecs) do
    local a = G.apoyos[q.n]
    local lado = q.tipo == "i" and ", lado izquierdo" or (q.tipo == "d" and ", lado derecho" or "")
    H(B, "Apoyo " .. a.nodo .. lado)
    Ec(B, sustitucion(C, q))
    Ec(B, reducida(C, q))
  end
  return B
end

---------------------------------------------------------------------- 5. solucion
local function cap_sol(C)
  local G, u, F = C.G, C.u, C.u.F
  local B = {}
  local A, b = {}, {}
  for i = 1, G.nx do
    A[i] = {}
    for j = 1, G.nx do
      local v = C.EI and C.A[i][j] or C.A[i][j] / F
      A[i][j] = v == 0 and 0 or v
    end
    local v = C.EI and C.b[i] * F or C.b[i]
    b[i] = { v == 0 and 0 or v }
  end
  Pf(B, "Sistema de " .. G.nx .. (G.nx == 1 and " ecuación:" or " ecuaciones:"))
  Mat(B, "A", C.EI and LG.u or "1/(" .. u.uF .. "·" .. LG.u .. ")", C.etq, C.etq, A)
  Mat(B, "b", C.EI and unEI(C) or "rad", C.etq, { "" }, b)
  H(B, "Solución (Gauss)")
  local filas = {}
  for k = 1, G.nx do filas[k] = { C.etq[k], num(limpio(C.X[k], C.esc) * F) } end
  Tab(B, { "M", "Valor [" .. u.uM .. "]" }, filas)
  H(B, "Momentos en los apoyos")
  filas = {}
  for n, a in ipairs(G.apoyos) do
    filas[n] = { tostring(a.nodo), num(a.vi * F), num(a.vd * F) }
  end
  Tab(B, { "Nodo", "M izq", "M der" }, filas)
  Pf(B, "En " .. u.uM .. ". Negativo tracciona arriba.")
  return B
end

---------------------------------------------------------------------- 6. cortantes
local function cap_cort(C)
  local G, u, F = C.G, C.u, C.u.F
  local B = {}
  H(B, "Cortantes por vano")
  Ec(B, "V = V0 + ΔM/L,  ΔM = M der − M izq")
  local filas = {}
  for n, v in ipairs(G.vanos) do
    filas[n] = { tostring(n), num(limpio(v.V0i, C.esc) * F), num(limpio(v.V0d, C.esc) * F),
      num(limpio(v.dM, C.esc) * F), num(v.Vi * F), num(v.Vd * F) }
  end
  if #filas > 0 then
    Tab(B, { "Vano", "V0 izq", "V0 der", "ΔM/L", "V izq", "V der" }, filas)
  end
  Pf(B, "En " .. u.uF .. ". V0 es el cortante de la viga simple.")
  H(B, "Reacciones")
  Ec(B, "Ry = V a la derecha − V a la izquierda − carga en el nodo")
  local rot = false
  filas = {}
  for n, a in ipairs(G.apoyos) do
    filas[n] = { tostring(a.nodo), num(a.Ry * F), a.Rm and num(a.Rm * F) or "-" }
    rot = rot or a.fijo
  end
  Tab(B, { "Nodo", "Ry [" .. u.uF .. "]", "M [" .. u.uM .. "]" }, filas)
  if rot then Ec(B, "M empotramiento = M izq − M der − momento en el nodo") end
  local suma = 0
  for _, a in ipairs(G.apoyos) do suma = suma + a.Ry end
  Ec(B, "ΣRy = " .. num(limpio(suma, C.esc) * F) .. " " .. u.uF)
  Pf(B, "Positivas: hacia arriba y antihorario.")
  return B
end

---------------------------------------------------------------------- 7. M(x)
local function cap_Mx(C)
  local G, u = C.G, C.u
  local B = {}
  Ec(B, "M(x) = M0(x) + M izq·(1 − x/L) + M der·x/L")
  Pf(B, "x en " .. LG.u .. " desde el extremo izquierdo; M en " .. u.uM .. ".")
  if G.volI then
    H(B, "Voladizo izquierdo")
    polinomios(B, C, "M", G.volI.tr, G.volI.L)
  end
  for _, v in ipairs(G.vanos) do
    H(B, nom_vano(v))
    Ec(B, "M izq = " .. num(v.Ml * u.F) .. ", M der = " .. num(v.Mr * u.F))
    polinomios(B, C, "M", v.tr, v.L)
  end
  if G.volD then
    H(B, "Voladizo derecho")
    polinomios(B, C, "M", G.volD.tr, G.volD.L)
  end
  return B
end

---------------------------------------------------------------------- 8. comprobacion
local PUNTOS = { 0.1371, 0.4937, 0.8613 }

local function cap_comprob(C)
  local G, res = C.G, C.res
  local B = {}
  local tol = TOL * C.esc
  H(B, "Contra el método de rigidez")
  -- M y V en puntos interiores de cada barra del tramo
  local function revisar(t, nombre)
    local bien = true
    -- con momento repartido, dM/dx = V − m
    local function mrep(x)
      local s = 0
      for _, q in ipairs(t.cargas or {}) do
        if q.t == "m" and x > q.a and x < q.b then s = s + q.m end
      end
      return s
    end
    for c, e in ipairs(t.barras) do
      local k = t.k0 + c - 1
      local x0, x1 = G.nodos[G.orden[k]].x, G.nodos[G.orden[k + 1]].x
      local L, s = x1 - x0, G.sentido[e]
      for _, f in ipairs(PUNTOS) do
        local x = x0 - t.x0 + f * L
        local tr = t.tr[#t.tr]
        for _, p in ipairs(t.tr) do
          if x < p.x1 then tr = p; break end
        end
        local _, V, M = E.eval(res, e, s > 0 and f * L or (1 - f) * L)
        if abs(P.eval(tr.M, x) - s * M) > tol or abs(P.eval(P.deriv(tr.M), x) + mrep(x) - V) > tol then bien = false end
      end
    end
    add(B, bien and "ok" or "mal", nombre .. (bien and ": M y V coinciden." or ": M o V distintos."))
  end
  if G.volI then revisar(G.volI, "Voladizo izquierdo") end
  for _, v in ipairs(G.vanos) do revisar(v, "Vano " .. v.n) end
  if G.volD then revisar(G.volD, "Voladizo derecho") end
  local rbien = true
  for _, a in ipairs(G.apoyos) do
    local r = res.reac[a.nodo]
    if abs(a.Ry - r.ry) > tol or (a.Rm and abs(a.Rm - r.mz) > tol) then rbien = false end
  end
  add(B, rbien and "ok" or "mal", rbien and "Reacciones iguales." or "Reacciones distintas.")
  Pf(B, "En viga horizontal no hay efecto axial en M: la solución es exacta.")
  return B
end

---------------------------------------------------------------------- API
function R.aplica(modelo, res)
  if not res then return false, "Primero hay que poder resolver la estructura." end
  local G, motivo = analizar(modelo)
  if not G then return false, motivo end
  return true
end

-- Solo arma los titulos; el calculo se hace una vez, al abrir el primer capitulo que lo necesite.
function R.generar(modelo, res, u)
  local C
  local function ctx()
    if not C then C = calcular(modelo, res, u) end
    return C
  end
  local caps = { { titulo = "Datos", bloques = function()
    return Rig.generar(modelo, res, u).caps[1].bloques()
  end } }
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(ctx()) end }
  end
  cap("Vanos y apoyos", cap_vanos)
  cap("Diagrama M0 de cada vano", cap_M0)
  cap("Ecuaciones", cap_ecs)
  cap("Solución", cap_sol)
  cap("Cortantes y reacciones", cap_cort)
  cap("Momento M(x) por vano", cap_Mx)
  cap("Comprobación", cap_comprob)

  local doc = { metodo = R.nombre, caps = caps }
  -- ecuaciones en unidades internas (boton CAS)
  doc.sistema = function()
    local c = ctx()
    local A, b, x, etq, clase = {}, {}, {}, {}, {}
    for i = 1, c.G.nx do
      A[i] = {}
      for j = 1, c.G.nx do A[i][j] = c.A[i][j] end
      b[i], x[i], etq[i], clase[i] = c.b[i], c.X[i], c.etq[i], 2
    end
    return { A = A, b = b, x = x, etq = etq, clase = clase }
  end
  return doc
end

return R
