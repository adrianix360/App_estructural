-- metodos/estab.lua: memoria de equilibrio y estabilidad (contrato: docs/memoria.md §1, §2 y §15).
-- Vale tambien para estructuras inestables (inestables = true): no necesita res. Con res (estable)
-- solo se usan sus reacciones para comprobar. Todo sale de la matriz de equilibrio S.equilibrio.
local LG = require("core.largo")
local S = require("core.solver")
local Elem = require("core.elemento")
local LA = require("core.linalg")
local F = require("metodos.fuerzas")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"

local Fb = F.base
local num, par, limpio = Fb.num, Fb.par, Fb.limpio
local add, H, Pf, Ec, Tab = Fb.add, Fb.H, Fb.Pf, Fb.Ec, Fb.Tab

local abs, max, sqrt = math.abs, math.max, math.sqrt
local concat = table.concat

local R = { id = "estab", nombre = "Equilibrio y estabilidad", inestables = true }
R.cortante = true

local TOL_RANGO = 1e-9 -- la misma que usa el solver al clasificar
local MAX_MEC = 3
local CAMPO = { "ux", "uy", "rz" }
local REAC = { "Rx", "Ry", "M" }
local DESP = { "u (horizontal)", "v (vertical)", "θ (giro)" }

function R.aplica(modelo)
  local eq, err = S.equilibrio(modelo)
  if not eq then return false, err.msg end
  return true
end

---------------------------------------------------------------------- algebra
-- Base de las soluciones de A·z = 0 (A de m filas y n columnas) y rango de A. Filas normalizadas
-- y pivoteo completo, como LA.rank sobre la traspuesta.
local function nucleo(A, m, n)
  local M, perm = {}, {}
  for i = 1, m do
    local mx = 0
    for j = 1, n do mx = max(mx, abs(A[i][j])) end
    local f = {}
    for j = 1, n do f[j] = mx > 0 and A[i][j] / mx or 0 end
    M[i] = f
  end
  for j = 1, n do perm[j] = j end
  local r = 0
  for k = 1, math.min(m, n) do
    local pi, pj, pv = k, k, 0
    for i = k, m do
      for j = k, n do
        local v = abs(M[i][perm[j]])
        if v > pv then pi, pj, pv = i, j, v end
      end
    end
    if pv <= TOL_RANGO then break end
    M[k], M[pi] = M[pi], M[k]
    perm[k], perm[pj] = perm[pj], perm[k]
    local rk, c = M[k], perm[k]
    for i = 1, m do
      local f = M[i][c]
      if i ~= k and f ~= 0 then
        f = f / rk[c]
        for j = 1, n do M[i][j] = M[i][j] - f * rk[j] end
        M[i][c] = 0
      end
    end
    r = k
  end
  local base = {}
  for l = r + 1, n do
    local z = {}
    for j = 1, n do z[j] = 0 end
    z[perm[l]] = 1
    for k = 1, r do z[perm[k]] = -M[k][perm[l]] / M[k][perm[k]] end
    base[#base + 1] = z
  end
  return base, r
end

local function traspuesta(eq)
  local A = {}
  for c = 1, eq.n_inc do
    local f = {}
    for i = 1, eq.n_ec do f[i] = eq.B[i][c] end
    A[c] = f
  end
  return A
end

---------------------------------------------------------------------- analisis
local function analizar(modelo)
  local eq = assert(S.equilibrio(modelo))
  local a = { eq = eq, nn = eq.nn, nb = eq.nb }
  a.Z, a.rango = nucleo(traspuesta(eq), eq.n_inc, eq.n_ec)
  a.mec = eq.n_ec - a.rango
  a.g = eq.n_inc - a.rango

  local ext, lib, rigido = {}, {}, {}
  for i = 1, eq.nn do ext[i], lib[i] = 0, 0 end
  a.cercha = eq.nb > 0
  for e, b in ipairs(modelo.barras) do
    local g = eq.geo[e]
    if not (g.ri and g.rj) then a.cercha = false end
    for _, x in ipairs({ { b.ni, g.ri }, { b.nj, g.rj } }) do
      ext[x[1]] = ext[x[1]] + 1
      if x[2] then lib[x[1]] = lib[x[1]] + 1 else rigido[x[1]] = true end
    end
  end

  -- reacciones: acopla = actua sobre la estructura como cuerpo rigido (un momento en un nudo
  -- con todas las barras articuladas no lo hace)
  a.reac, a.r, a.rext = {}, 0, 0
  for i = 1, eq.nn do
    local ap = modelo.nodos[i].apoyo
    for k = 1, 3 do
      if eq.colr[i][k] > 0 then
        local x = { nodo = i, k = k, resorte = not ap[CAMPO[k]], acopla = k < 3 or rigido[i] == true,
          sim = REAC[k] .. i }
        a.reac[#a.reac + 1] = x
        if x.acopla then a.rext = a.rext + 1 end
        if not (a.cercha and k == 3) then a.r = a.r + 1 end
      end
    end
  end

  a.c = 0
  if a.cercha then
    a.conteo = eq.nb + a.r - 2 * eq.nn
  else
    for i = 1, eq.nn do a.c = a.c + (eq.elim[i] and ext[i] - 1 or lib[i]) end
    a.conteo = 3 * eq.nb + a.r - 3 * eq.nn - a.c
  end

  -- apoyos solos: matriz 3×r de las reacciones y movimientos de cuerpo rigido que dejan libres
  local o
  for _, x in ipairs(a.reac) do
    if x.acopla then o = modelo.nodos[x.nodo]; a.nodoA = x.nodo; break end
  end
  o = o or modelo.nodos[1]
  a.nodoA = a.nodoA or 1
  local Lr = 0
  for _, n in ipairs(modelo.nodos) do Lr = max(Lr, sqrt((n.x - o.x) ^ 2 + (n.y - o.y) ^ 2)) end
  Lr = Lr > 0 and Lr or 1
  local W = {}
  for _, x in ipairs(a.reac) do
    if x.acopla then
      local n = modelo.nodos[x.nodo]
      W[#W + 1] = x.k == 1 and { 1, 0, -(n.y - o.y) / Lr }
        or x.k == 2 and { 0, 1, (n.x - o.x) / Lr } or { 0, 0, 1 }
    end
  end
  a.libres, a.rango_ap = nucleo(W, #W, 3)
  a.x0, a.y0, a.Lr = o.x, o.y, Lr
  return a
end

local function movimientos(a, fila_z, z)
  local u, v, t = {}, {}, {}
  for i = 1, a.nn do
    u[i], v[i] = z[fila_z[i][1]], z[fila_z[i][2]]
    if fila_z[i][3] > 0 then t[i] = z[fila_z[i][3]] end
  end
  return u, v, t
end

-- Mecanismo k normalizado al mayor desplazamiento (o giro, si nada se traslada).
local function mecanismo(a, k)
  local u, v, t = movimientos(a, a.eq.fila, a.Z[k])
  local mu, mt = 0, 0
  for i = 1, a.nn do
    mu = max(mu, abs(u[i]), abs(v[i]))
    mt = max(mt, abs(t[i] or 0))
  end
  local por_giro = mu <= 1e-7 * mt
  local esc = por_giro and mt or mu
  local signo
  for i = 1, a.nn do
    for _, x in ipairs(por_giro and { t[i] or 0 } or { u[i], v[i] }) do
      if not signo and abs(x) >= esc * (1 - 1e-7) then signo = x < 0 and -1 or 1 end
    end
  end
  local f = (signo or 1) / esc
  for i = 1, a.nn do
    u[i], v[i] = limpio(u[i] * f, 1), limpio(v[i] * f, 1)
    if t[i] then t[i] = limpio(t[i] * f, 1) end
  end
  return { u = u, v = v, t = t, por_giro = por_giro }
end

-- Restringir el mayor movimiento del mecanismo y ver cuantos mecanismos quedan (por el rango).
local function sugerencia(modelo, a, z)
  local nodo, k, mejor = nil, nil, 1e-6
  for i = 1, a.nn do
    for d, x in ipairs(z.por_giro and { 0, 0, z.t[i] or 0 } or { z.u[i], z.v[i] }) do
      if abs(x) > mejor * (1 + 1e-7) then nodo, k, mejor = i, d, abs(x) end
    end
  end
  if not nodo then return nil end
  local m = { nodos = {}, barras = modelo.barras }
  for i, n in ipairs(modelo.nodos) do m.nodos[i] = n end
  local n = modelo.nodos[nodo]
  local ap = {}
  for c, x in pairs(n.apoyo or {}) do ap[c] = x end
  ap[CAMPO[k]] = true
  m.nodos[nodo] = { x = n.x, y = n.y, carga = n.carga, apoyo = ap }
  local eq = assert(S.equilibrio(m))
  return nodo, k, eq.n_ec - LA.rank(eq.B, TOL_RANGO, eq.n_ec, eq.n_inc)
end

---------------------------------------------------------------------- 2. conteo
local function cap_conteo(C)
  local a, B = C.a, {}
  H(B, a.cercha and "Cercha (todas las barras articuladas)" or "Pórtico o viga")
  if a.cercha then
    Ec(B, "g = b + r − 2·n")
    Pf(B, "b: barras; r: reacciones; n: nodos.")
  else
    Ec(B, "g = 3·b + r − 3·n − c")
    Pf(B, "b: barras; r: reacciones; n: nodos; c: extremos liberados (en un nodo articulado de m barras "
      .. "cuentan m − 1).")
  end
  H(B, "Reacciones por apoyo")
  local filas, nres, omitido = {}, false, false
  for i = 1, a.nn do
    local t, r = {}, 0
    for _, x in ipairs(a.reac) do
      if x.nodo == i then
        if a.cercha and x.k == 3 then
          omitido = true
        else
          t[#t + 1] = REAC[x.k] .. (x.resorte and " (res.)" or "")
          r = r + 1
          nres = nres or x.resorte
        end
      end
    end
    if r > 0 then filas[#filas + 1] = { tostring(i), concat(t, ", "), tostring(r) } end
  end
  Tab(B, { "Nodo", "Reacciones", "r" }, filas)
  if nres then Pf(B, "(res.): resorte; cuenta como reacción.") end
  if omitido then Pf(B, "En cercha el momento en un nudo no cuenta.") end
  H(B, "Conteo")
  Ec(B, "b = " .. a.nb)
  Ec(B, "r = " .. a.r)
  Ec(B, "n = " .. a.nn)
  if a.cercha then
    Ec(B, "g = " .. a.nb .. " + " .. a.r .. " − 2·" .. a.nn)
  else
    Ec(B, "c = " .. a.c)
    Ec(B, "g = 3·" .. a.nb .. " + " .. a.r .. " − 3·" .. a.nn .. " − " .. a.c)
  end
  Ec(B, "g = " .. num(a.conteo))
  if a.conteo < 0 then
    Pf(B, "g < 0: faltan vínculos, es inestable.")
  else
    Pf(B, "g ≥ 0 es necesario pero no basta: hay que revisar el rango.")
  end
  return B
end

---------------------------------------------------------------------- 3. apoyos
local function direccion(a, b)
  if abs(b) <= 1e-7 * abs(a) then return "horizontal" end
  if abs(a) <= 1e-7 * abs(b) then return "vertical" end
  local g = math.deg(math.atan(b / a))
  return "a " .. num(g) .. "° de X"
end

local function cap_apoyos(C)
  local a, B = C.a, {}
  local re = a.rext
  local gi = a.conteo - (re - 3)
  H(B, "Grado externo e interno")
  Ec(B, "g externo = r − 3 = " .. num(re - 3))
  Ec(B, "g interno = g − (r − 3) = " .. num(gi))
  if re ~= a.r then Pf(B, "Aquí r = " .. re .. ": no cuentan momentos en nudos articulados.") end
  Pf(B, "Ojo: uno puede compensar al otro. En un pórtico de tres articulaciones es +1 externo y "
    .. "−1 interno, y es estable.")
  H(B, "Disposición de los apoyos")
  Pf(B, "Como cuerpo rígido hay 3 movimientos en el plano. Matriz 3×r de las reacciones:")
  Ec(B, "rango = " .. a.rango_ap)
  if a.rango_ap == 3 then
    add(B, "ok", "Las reacciones no son paralelas ni concurrentes.")
  elseif a.rango_ap == 2 then
    local z = a.libres[1]
    local u, v, w = z[1], z[2], z[3]
    if abs(w) <= 1e-7 * max(abs(u), abs(v)) then
      add(B, "mal", "Reacciones paralelas: nada impide el desplazamiento " .. direccion(u, v) .. ".")
    else
      local x = limpio(a.x0 - v * a.Lr / w, a.Lr)
      local y = limpio(a.y0 + u * a.Lr / w, a.Lr)
      add(B, "mal", "Reacciones concurrentes: pasan por un mismo punto y no impiden girar en torno a él.")
      Ec(B, "x = " .. num(x) .. " " .. LG.u)
      Ec(B, "y = " .. num(y) .. " " .. LG.u)
    end
  else
    add(B, "mal", "Los apoyos solo impiden " .. a.rango_ap .. " de los 3 movimientos.")
  end
  if a.rango_ap == 3 then Pf(B, "Aun así puede haber un mecanismo interno: ver el rango.") end
  return B
end

---------------------------------------------------------------------- 4. rango
local function cap_rango(C)
  local a, B = C.a, {}
  Pf(B, "Equilibrio de todos los nudos: B·q + P = 0, con q = fuerzas de barra y reacciones.")
  Ec(B, "ecuaciones = " .. a.eq.n_ec)
  Ec(B, "incógnitas = " .. a.eq.n_inc)
  Ec(B, "rango de B = " .. a.rango)
  H(B, "Mecanismos y grado")
  Ec(B, "mecanismos = ecuaciones − rango = " .. a.mec)
  Ec(B, "g = incógnitas − rango = " .. a.g)
  if a.mec == 0 then
    add(B, "ok", "No hay mecanismos: el conteo (g = " .. a.conteo .. ") coincide con el rango.")
  else
    H(B, "Por qué el conteo no basta")
    Pf(B, "El conteo solo da la diferencia incógnitas − ecuaciones = g − mecanismos.")
    if a.conteo >= 0 then
      add(B, "mal", "El conteo da " .. a.conteo .. " ≥ 0, pero es inestable: barras o apoyos mal "
        .. "distribuidos.")
    elseif a.g > 0 then
      add(B, "mal", "Faltan vínculos en una parte (" .. a.mec .. ") y sobran en otra (" .. a.g .. ").")
    else
      Pf(B, "Aquí el conteo (" .. a.conteo .. ") ya avisa: faltan vínculos.")
    end
  end
  return B
end

---------------------------------------------------------------------- 5. mecanismos
local function lista(t) return concat(t, ", ") end

local function cap_mecanismo(C, k)
  local a, B = C.a, {}
  local z = mecanismo(a, k)
  Pf(B, "Movimiento posible sin deformar las barras: Bᵀ·z = 0.")
  Pf(B, "Valores relativos (el mayor " .. (z.por_giro and "giro" or "desplazamiento")
    .. " = 1), para movimientos pequeños.")
  if a.mec > 1 then
    Pf(B, "Hay " .. a.mec .. " mecanismos; cualquier combinación de ellos también lo es.")
    if a.mec > MAX_MEC then Pf(B, "Se muestran los primeros " .. MAX_MEC .. ".") end
  end
  local filas, mueve, gira = {}, {}, {}
  for i = 1, a.nn do
    filas[i] = { tostring(i), num(z.u[i]), num(z.v[i]), z.t[i] and num(z.t[i]) or "-" }
    if z.u[i] ~= 0 or z.v[i] ~= 0 then
      mueve[#mueve + 1] = i
    elseif (z.t[i] or 0) ~= 0 then
      gira[#gira + 1] = i
    end
  end
  Tab(B, { "Nodo", "u", "v", "θ" }, filas)
  for i = 1, a.nn do
    if not z.t[i] then Pf(B, "-: nudo articulado, sin giro propio."); break end
  end
  if #mueve > 0 then Pf(B, "Nodos que se desplazan: " .. lista(mueve) .. ".") end
  if #gira > 0 then Pf(B, "Nodos que solo giran: " .. lista(gira) .. ".") end
  local nodo, d, quedan = sugerencia(C.modelo, a, z)
  if nodo then
    H(B, "Sugerencia")
    Pf(B, "Restringir " .. DESP[d] .. " del nodo " .. nodo .. " (el movimiento mayor).")
    if quedan == 0 then
      add(B, "ok", "Con esa restricción el rango es completo: queda estable.")
    else
      Pf(B, "Con esa restricción " .. (quedan == 1 and "queda 1 mecanismo" or
        ("quedan " .. quedan .. " mecanismos")) .. ": hace falta más.")
    end
    Pf(B, "Otra opción: añadir una barra o quitar una rótula que impida ese movimiento.")
  end
  return B
end

---------------------------------------------------------------------- 6. equilibrio global
-- "4·Ry2 − Rx3 + 5 = 0": terminos { coef, simbolo | nil }
local function ecuacion(terminos)
  local s = ""
  for _, t in ipairs(terminos) do
    local c, sim = t[1], t[2]
    if c ~= 0 then
      local signo = c < 0 and "−" or "+"
      local m = abs(c)
      local x = sim and ((abs(m - 1) < 1e-12 and "" or (num(m) .. "·")) .. sim) or num(m)
      if s == "" then s = (c < 0 and "−" or "") .. x
      else s = s .. " " .. signo .. " " .. x end
    end
  end
  return (s == "" and "0" or s) .. " = 0"
end

local function cap_equilibrio(C)
  local a, B = C.a, {}
  local modelo, u, f = C.modelo, C.u, C.u.F
  local A = modelo.nodos[a.nodoA]

  local cargas = {} -- { nom, fx, fy, m (respecto a A) }
  local esc = 1e-9
  local function mete(t, nom, fx, fy, m)
    t[#t + 1] = { nom = nom, fx = fx, fy = fy, m = m }
    esc = max(esc, abs(fx), abs(fy), abs(m))
  end
  for i, n in ipairs(modelo.nodos) do
    local c = n.carga
    if c then
      local fx, fy, mz = c.fx or 0, c.fy or 0, c.mz or 0
      if fx ~= 0 or fy ~= 0 or mz ~= 0 then
        mete(cargas, "Nodo " .. i, fx, fy, mz + (n.x - A.x) * fy - (n.y - A.y) * fx)
      end
    end
  end
  for e, b in ipairs(modelo.barras) do
    local g, n1 = a.eq.geo[e], modelo.nodos[b.ni]
    for k, q in ipairs(b.cargas or {}) do
      if q.t ~= "T" then
        local fx, fy, mo = Elem.resultante({ cargas = { q } }, n1.x, n1.y, g.c, g.s, g.L)
        mete(cargas, "B" .. e .. " carga " .. k, fx, fy, mo - (A.x * fy - A.y * fx))
      end
    end
  end

  local despejar = a.g == 0 and a.rext == 3
  local reac = {} -- reacciones con su valor
  Pf(B, "A = nodo " .. a.nodoA .. ". Positivos: X derecha, Y arriba, M antihorario.")

  -- un momento en un nudo articulado se lo lleva solo su apoyo: es un dato mas
  if despejar then
    for _, x in ipairs(a.reac) do
      local c = modelo.nodos[x.nodo].carga
      if not x.acopla and c and (c.mz or 0) ~= 0 then mete(cargas, "Reacción " .. x.sim, 0, 0, -c.mz) end
    end
  end

  if #cargas > 0 then
    H(B, "Cargas (resultantes)")
    local filas = {}
    for i, c in ipairs(cargas) do
      filas[i] = { c.nom, num(limpio(c.fx, esc) * f), num(limpio(c.fy, esc) * f), num(limpio(c.m, esc) * f) }
    end
    Tab(B, { "Carga", "Fx [" .. u.uF .. "]", "Fy [" .. u.uF .. "]", "M en A [" .. u.uM .. "]" }, filas)
  else
    Pf(B, "No hay cargas.")
  end
  local sx, sy, sm = 0, 0, 0
  for _, c in ipairs(cargas) do sx, sy, sm = sx + c.fx, sy + c.fy, sm + c.m end

  if despejar then
    H(B, "Ecuaciones")
    Pf(B, "Isostática con 3 reacciones: salen del equilibrio global.")
    local inc = {}
    for _, x in ipairs(a.reac) do
      if x.acopla then
        local n = modelo.nodos[x.nodo]
        inc[#inc + 1] = { x = x,
          c = { x.k == 1 and 1 or 0, x.k == 2 and 1 or 0,
            x.k == 1 and -(n.y - A.y) or x.k == 2 and (n.x - A.x) or 1 } }
      end
    end
    local M, b = {}, {}
    local cte = { limpio(sx, esc) * f, limpio(sy, esc) * f, limpio(sm, esc) * f }
    for k, nom in ipairs({ "ΣFx: ", "ΣFy: ", "ΣM en A: " }) do
      local t = {}
      M[k] = {}
      for j = 1, 3 do
        M[k][j] = inc[j].c[k]
        t[#t + 1] = { inc[j].c[k], inc[j].x.sim }
      end
      t[#t + 1] = { cte[k] }
      Ec(B, nom .. ecuacion(t))
    end
    b[1], b[2], b[3] = -sx, -sy, -sm
    local q = assert(LA.solve(M, b, 3))
    H(B, "Reacciones")
    for j = 1, 3 do
      local x, val = inc[j].x, limpio(q[j], esc)
      Ec(B, x.sim .. " = " .. num(val * f) .. " " .. (x.k == 3 and u.uM or u.uF))
      reac[#reac + 1] = { nodo = x.nodo, k = x.k, v = val }
    end
  else
    if a.g > 0 then
      Pf(B, "g = " .. a.g .. ": el equilibrio no basta para hallar las reacciones.")
    else
      Pf(B, "Hay más de 3 reacciones: faltan las ecuaciones de las rótulas.")
    end
    if not (C.res and C.res.reac) then return B end
    Pf(B, "Se comprueban las de la solución (rigidez).")
    for _, x in ipairs(a.reac) do
      local r = C.res.reac[x.nodo]
      if x.acopla and r then
        reac[#reac + 1] = { nodo = x.nodo, k = x.k, v = x.k == 1 and r.rx or x.k == 2 and r.ry or r.mz }
      elseif r then
        local n = modelo.nodos[x.nodo]
        if n.carga and (n.carga.mz or 0) ~= 0 then
          reac[#reac + 1] = { nodo = x.nodo, k = 3, v = r.mz }
        end
      end
    end
  end

  -- suma de todo: cargas y reacciones
  H(B, "Comprobación")
  local filas, tot, mag = {}, { 0, 0, 0 }, { 0, 0, 0 }
  local function fila(nom, v)
    for k = 1, 3 do tot[k], mag[k] = tot[k] + v[k], mag[k] + abs(v[k]) end
    filas[#filas + 1] = { nom, num(limpio(v[1], esc) * f), num(limpio(v[2], esc) * f),
      num(limpio(v[3], esc) * f) }
  end
  for _, r in ipairs(reac) do
    local n = modelo.nodos[r.nodo]
    local v = limpio(r.v, esc)
    local fx, fy = r.k == 1 and v or 0, r.k == 2 and v or 0
    esc = max(esc, abs(v))
    fila(REAC[r.k] .. r.nodo, { fx, fy, (r.k == 3 and v or 0) + (n.x - A.x) * fy - (n.y - A.y) * fx })
  end
  for _, c in ipairs(cargas) do
    fila((c.nom:gsub("^Reacción ", "")), { c.fx, c.fy, c.m })
  end
  local tope = max(mag[1], mag[2], mag[3], esc)
  local bien = true
  for k = 1, 3 do
    if abs(tot[k]) > 1e-6 * tope then bien = false end
    tot[k] = abs(tot[k]) <= 1e-6 * tope and 0 or tot[k]
  end
  filas[#filas + 1] = { "Σ", num(tot[1] * f), num(tot[2] * f), num(tot[3] * f) }
  Tab(B, { "Fuerza", "Fx [" .. u.uF .. "]", "Fy [" .. u.uF .. "]", "M en A [" .. u.uM .. "]" }, filas)
  add(B, bien and "ok" or "mal", bien and "ΣFx = ΣFy = ΣM = 0: hay equilibrio."
    or "Las sumas no dan cero.")
  return B
end

---------------------------------------------------------------------- 7. conclusion
local function cap_conclusion(C)
  local a, B = C.a, {}
  if a.mec == 0 then
    add(B, "ok", a.g == 0 and "Estable e isostática."
      or ("Estable e hiperestática de grado " .. a.g .. "."))
    if a.g == 0 then
      Pf(B, "El equilibrio basta para hallar reacciones y fuerzas internas.")
    else
      Pf(B, "Hacen falta, además del equilibrio, " .. a.g .. " condiciones de compatibilidad.")
    end
  else
    add(B, "mal", "Inestable: " .. a.mec .. (a.mec == 1 and " mecanismo." or " mecanismos."))
    if a.g > 0 then Pf(B, "Además tiene " .. a.g .. " vínculos redundantes en otra parte.") end
    Pf(B, "No tiene equilibrio para cargas cualesquiera: no se calculan reacciones ni diagramas.")
    Pf(B, "Corrija apoyos, barras o rótulas y vuelva a resolver.")
  end
  return B
end

---------------------------------------------------------------------- API
function R.generar(modelo, res, u)
  local C = { modelo = modelo, res = res, u = u, a = analizar(modelo) }
  local caps = { { titulo = "Datos", bloques = function()
    -- el capitulo de rigidez solo mira res para la escala: sirve uno vacio
    local vacio = { barras = {}, reac = {} }
    for e = 1, #modelo.barras do vacio.barras[e] = { fl = {} } end
    return Rig.generar(modelo, vacio, u).caps[1].bloques()
  end } }
  local function cap(titulo, fn, arg)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(C, arg) end }
  end
  cap("Conteo", cap_conteo)
  cap("Apoyos", cap_apoyos)
  cap("Rango", cap_rango)
  local m = C.a.mec
  if m == 0 then
    cap("Equilibrio global", cap_equilibrio)
  else
    for k = 1, math.min(m, MAX_MEC) do
      cap(m == 1 and "Mecanismo" or ("Mecanismo " .. k .. " de " .. m), cap_mecanismo, k)
    end
  end
  cap("Conclusión", cap_conclusion)
  return { metodo = R.nombre, caps = caps }
end

return R
