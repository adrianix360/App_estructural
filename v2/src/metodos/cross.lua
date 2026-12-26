-- metodos/cross.lua: memoria del metodo de Hardy Cross (contrato: docs/memoria.md §8 y §9).
-- Sin interfaz. Todo en unidades internas; se multiplica por u.F al mostrar.
local LG = require("core.largo")
local N = require("metodos.nudos")
local PD = require("metodos.pendiente")
local Bs = PD.base

local R = { id = "cross", nombre = "Hardy Cross" }

local abs, max, floor = math.abs, math.max, math.floor
local num, par, limpio = Bs.num, Bs.par, Bs.limpio
local H, Pf, Ec, Tab, add = Bs.H, Bs.Pf, Bs.Ec, Bs.Tab, Bs.add
local concat = table.concat

local MAX_CICLOS = 200

R.aplica = N.aplica

function R.opciones(modelo, res, op) return { N.opcion_precision(op) } end

---------------------------------------------------------------------- calculo
-- Distribucion simultanea (Jacobi). ini[e] = {M1, M2}, Ma[i] = momento aplicado al nudo i.
-- Devuelve { ini, D = {ciclo -> [e][x]}, T = {...}, nc, M, ok }.
local function distribuir(P, ini, con_momento, tol)
  local ref = 0
  for e = 1, #P.el do ref = max(ref, abs(ini[e][1]), abs(ini[e][2])) end
  local Mr = {}
  for k, nd in ipairs(P.nudos) do
    Mr[k] = 0
    if con_momento then ref = max(ref, abs(nd.M)) end
  end
  local r = { ini = ini, D = {}, T = {}, nc = 0, ok = true, ref = ref }
  local M = {}
  for e = 1, #P.el do M[e] = { ini[e][1], ini[e][2] } end
  r.M = M
  local lim = tol * ref
  local function ceros()
    local t = {}
    for e = 1, #P.el do t[e] = { 0, 0 } end
    return t
  end
  local pend
  while true do
    local desq, hay = {}, false
    for k, nd in ipairs(P.nudos) do
      local s = Mr[k] - (con_momento and nd.M or 0)
      for _, x in ipairs(nd.barras) do s = s + M[x.e][x.ext] + (pend and pend[x.e][x.ext] or 0) end
      desq[k] = s
      if abs(s) > 1e-9 * ref then hay = true end
    end
    if not hay and not pend then break end
    if r.nc >= MAX_CICLOS then r.ok = false; break end
    -- el transporte pendiente entra ahora que habra otra distribucion
    if pend then
      r.T[r.nc] = pend
      for e = 1, #P.el do M[e][1], M[e][2] = M[e][1] + pend[e][1], M[e][2] + pend[e][2] end
    end
    local D, T, mayor = ceros(), ceros(), 0
    for k, nd in ipairs(P.nudos) do
      for _, x in ipairs(nd.barras) do
        local d = -x.a / nd.suma * desq[k]
        D[x.e][x.ext] = d
        T[x.e][3 - x.ext] = P.el[x.e].c / x.a * d
        mayor = max(mayor, abs(d))
      end
      Mr[k] = Mr[k] - nd.kr / nd.suma * desq[k]
    end
    for e = 1, #P.el do M[e][1], M[e][2] = M[e][1] + D[e][1], M[e][2] + D[e][2] end
    r.nc = r.nc + 1
    r.D[r.nc] = D
    if mayor < lim or mayor <= 1e-12 * ref then break end
    pend = T
  end
  return r
end

local function calcular(modelo, u, tol)
  local P = N.preparar(modelo, u)
  local S = { P = P, tol = tol }
  local ini = {}
  for e, el in ipairs(P.el) do ini[e] = { el.C[1], el.C[2] } end
  S.c0 = distribuir(P, ini, true, tol)
  S.k = {}
  for k = 1, P.m do
    local top = 0
    for _, el in ipairs(P.el) do top = max(top, abs(el.s[1][k]), abs(el.s[2][k])) end
    local db = top > 0 and (100 / u.F) / top or 0.001
    local ik = {}
    for e, el in ipairs(P.el) do ik[e] = { el.s[1][k] * db, el.s[2][k] * db } end
    local c = distribuir(P, ik, false, tol)
    c.db = db
    S.k[k] = c
  end
  -- superposicion: cortante(M0 + Σ xk·Mk) = 0
  local m, cero, A, b = P.m, {}, {}, {}
  for k = 1, m do cero[k] = 0 end
  for d = 1, m do
    A[d] = {}
    b[d] = -N.cortante(P, d, S.c0.M, cero, true)
    for k = 1, m do
      local D = {}
      for j = 1, m do D[j] = j == k and S.k[k].db or 0 end
      A[d][k] = N.cortante(P, d, S.k[k].M, D, false)
    end
  end
  S.A, S.b = A, b
  local x = {}
  if m > 0 then
    local Ac, bc = {}, {}
    for d = 1, m do
      bc[d] = b[d]
      Ac[d] = {}
      for k = 1, m do Ac[d][k] = A[d][k] end
    end
    x = assert(N.resolver_lineal(Ac, bc, m), "sistema singular")
  end
  S.x = x
  local M, D = {}, {}
  for e = 1, #P.el do
    local v = { S.c0.M[e][1], S.c0.M[e][2] }
    for k = 1, m do
      v[1], v[2] = v[1] + x[k] * S.k[k].M[e][1], v[2] + x[k] * S.k[k].M[e][2]
    end
    M[e] = v
  end
  for k = 1, m do D[k] = x[k] * S.k[k].db end
  S.M, S.D = M, D
  S.F = N.finales(P, M, tol)
  return S
end

-- Extremos que forman las columnas de las tablas: sin rotulas ni extremos simples sin momento.
local function extremos(P)
  local t = {}
  for i = 1, P.R.sis.nn do
    for e, el in ipairs(P.el) do
      for x = 1, 2 do
        local n = x == 1 and el.ni or el.nj
        local j = x == 1 and el.nj or el.ni
        local rot = (x == 1 and el.ri) or (x == 2 and el.rj)
        if n == i and not rot and not (el.simple and el.simple[x] and el.C[x] == 0) then
          t[#t + 1] = { e = e, x = x, nom = Bs.nom_m(P.R, i, j) }
        end
      end
    end
  end
  return t
end

local function fila(ext, etq, M, f)
  local v = {}
  for j, q in ipairs(ext) do v[j] = M[q.e][q.x] * f end
  return { etq, v }
end

---------------------------------------------------------------------- capitulos
local function cap_factores(S)
  local P, u = S.P, S.P.u
  local F, B = u.F, {}
  Pf(B, "Rigidez K = 4EI/L, o 3EI/L si el otro extremo es articulado o simple. Factor de distribución "
    .. "FD = K/ΣK del nudo. Transporte: 1/2, o 0 hacia una articulación o un extremo simple.")
  Pf(B, "K en " .. u.uF .. "·" .. LG.u .. ".")
  local filas = {}
  for _, nd in ipairs(P.nudos) do
    local i = P.R.nodo[nd.i]
    H(B, "Nudo " .. i)
    local sumandos = {}
    for _, x in ipairs(nd.barras) do
      local el = P.el[x.e]
      local j = x.ext == 1 and el.nj or el.ni
      local nom = Bs.nom_m(P.R, nd.i, j):sub(2)
      local n = floor(x.a * el.L / el.EI + 0.5)
      Ec(B, "K" .. nom .. " = " .. n .. "EI/L = " .. n .. "·" .. num(el.EI * F) .. "/" .. num(el.L)
        .. " = " .. num(x.a * F))
      sumandos[#sumandos + 1] = num(x.a * F)
    end
    if nd.kr > 0 then
      Ec(B, "Resorte de giro: kr = " .. num(nd.kr * F))
      sumandos[#sumandos + 1] = num(nd.kr * F)
    end
    Ec(B, "ΣK = " .. concat(sumandos, " + ") .. " = " .. num(nd.suma * F))
    for _, x in ipairs(nd.barras) do
      local el = P.el[x.e]
      local j = x.ext == 1 and el.nj or el.ni
      local nom = Bs.nom_m(P.R, nd.i, j):sub(2)
      local fd = x.a / nd.suma
      Ec(B, "FD" .. nom .. " = " .. num(x.a * F) .. "/" .. num(nd.suma * F) .. " = " .. num(fd))
      filas[#filas + 1] = { tostring(i), Bs.nom_m(P.R, nd.i, j), num(x.a * F), num(fd), num(el.c / x.a) }
    end
    if nd.kr > 0 then
      filas[#filas + 1] = { tostring(i), "resorte", num(nd.kr * F), num(nd.kr / nd.suma), "-" }
    end
  end
  if #filas > 0 then
    H(B, "Resumen")
    Tab(B, { "Nudo", "Extremo", "K", "FD", "Transp." }, filas)
  else
    Pf(B, "No hay nudos que distribuir: los momentos iniciales ya son los finales.")
  end
  return B
end

-- Tabla clasica de un caso: FD, momentos iniciales, ciclos y suma.
local function tabla_caso(B, S, c, etq_ini)
  local P, u = S.P, S.P.u
  local F = u.F
  if not c.ok then
    add(B, "mal", "No converge en " .. MAX_CICLOS .. " ciclos: los momentos son aproximados.")
  end
  local ext = extremos(P)
  if #ext == 0 then
    Pf(B, "No hay momentos de extremo que distribuir.")
    return
  end
  local suma = {}
  for _, nd in ipairs(P.nudos) do
    for _, x in ipairs(nd.barras) do suma[x.e * 2 + x.ext] = x.a / nd.suma end
  end
  local cabs, fd = {}, {}
  for j, q in ipairs(ext) do
    cabs[j] = q.nom
    local el = P.el[q.e]
    fd[j] = (el.simple and el.simple[q.x]) and "-" or num(suma[q.e * 2 + q.x] or 0)
  end
  if c.nc == 0 then Pf(B, "Los nudos ya están equilibrados: no hay que distribuir.") end
  N.tabla_ciclos(B, {
    cabs = cabs, nc = c.nc, sumar = true, fmt = N.formato(max(c.ref * F, 1e-6)),
    inicio = { { "FD", fd }, fila(ext, etq_ini, c.ini, F) },
    ciclo = function(k)
      local t = { fila(ext, "D" .. k, c.D[k], F) }
      if c.T[k] then t[2] = fila(ext, "T" .. k, c.T[k], F) end
      return t
    end,
    fin = { fila(ext, "Suma", c.M, F) },
  })
  if c.nc > 0 then
    Pf(B, "D: distribución; T: transporte. Se termina al distribuir, en " .. c.nc
      .. (c.nc == 1 and " ciclo." or " ciclos."))
  end
end

-- Explica los momentos iniciales que no son el empotramiento puro.
local function ajustes(B, S)
  local P, u = S.P, S.P.u
  local F = u.F
  local esc = N.escala(P)
  local function v(x) return num(limpio(x, esc) * F) end
  local function w(x) return par(limpio(x, esc) * F) end
  for e, el in ipairs(P.el) do
    local x0 = P.R.el[e]
    local base = { x0.Mi.c, x0.Mj.c }
    local rig = { not el.ri, not el.rj }
    local nom = { Bs.nom_m(P.R, el.ni, el.nj), Bs.nom_m(P.R, el.nj, el.ni) }
    for x = 1, 2 do
      local fem = x0.fc[x * 3]
      if rig[x] and abs(base[x] - fem) > 1e-7 * esc then
        Ec(B, nom[x] .. " por apoyos (asentamiento o giro): " .. v(fem) .. " + " .. w(base[x] - fem)
          .. " = " .. v(base[x]))
      end
    end
    for x = 1, 2 do
      local y = 3 - x
      if el.simple and el.simple[x] and not el.simple[y] and rig[y] then
        local t = x0.kc[3][6] / x0.kc[x * 3][x * 3]
        if t ~= 0 and abs(el.C[y] - base[y]) > 1e-9 * esc then
          Pf(B, "El extremo " .. nom[x] .. " es simple: su momento vale " .. v(el.C[x]) .. " y se corrige el otro.")
          Ec(B, nom[y] .. " = " .. v(base[y]) .. " + (" .. v(el.C[x]) .. " − " .. w(base[x]) .. ")·"
            .. num(t) .. " = " .. v(el.C[y]))
        end
      end
    end
  end
end

local function cap_cero(S)
  local P, u = S.P, S.P.u
  local B = {}
  if P.m > 0 then
    Pf(B, "Caso 0: se impide el desplazamiento (Δ = 0) y se distribuyen las cargas. En " .. u.uM .. ".")
  else
    Pf(B, "Los nudos no se desplazan. Se distribuye el desequilibrio de cada nudo, todos a la vez. En "
      .. u.uM .. ".")
  end
  Pf(B, "Fila FEM: momentos de empotramiento con los ajustes que siguen.")
  ajustes(B, S)
  for _, nd in ipairs(P.nudos) do
    if nd.M ~= 0 then
      Pf(B, "Nudo " .. P.R.nodo[nd.i] .. ": momento aplicado " .. num(nd.M * u.F) .. " " .. u.uM
        .. "; los momentos del nudo deben sumar ese valor.")
    end
  end
  tabla_caso(B, S, S.c0, "FEM")
  return B
end

local function nombre_delta(P, k)
  local g = P.R.K.dg[k]
  local i = floor((g - 1) / 3) + 1
  return (g - 3 * (i - 1) == 1 and "u" or "v") .. P.R.nodo[i]
end

local function cap_delta(S, k)
  local P, u = S.P, S.P.u
  local F, B = u.F, {}
  local c = S.k[k]
  Pf(B, "Caso " .. k .. ": se impone Δ" .. k .. " (" .. nombre_delta(P, k) .. ") sin girar los nudos ni poner "
    .. "cargas. Se elige Δ' para que el mayor momento sea 100 " .. u.uM .. ".")
  Ec(B, "Δ' = " .. num(c.db) .. " " .. LG.u)
  Pf(B, "Momentos iniciales: −6EIψ/L, o −3EIψ/L con el otro extremo articulado o simple.")
  for e, el in ipairs(P.el) do
    local psi = el.psi[k] * c.db
    if el.psi[k] ~= 0 then
      Ec(B, "Barra " .. P.R.barra[e] .. ": ψ = " .. num(el.psi[k]) .. "·Δ' = " .. num(psi))
      local hecho
      for x = 1, 2 do
        local m = c.ini[e][x]
        if m ~= 0 and not hecho then
          local n = floor(-m * el.L / (el.EI * psi) + 0.5)
          local nom = { Bs.nom_m(P.R, el.ni, el.nj), Bs.nom_m(P.R, el.nj, el.ni) }
          local s = nom[x]
          if x == 1 and c.ini[e][2] ~= 0 and abs(c.ini[e][2] - m) <= 1e-9 * abs(m) then
            s, hecho = s .. " = " .. nom[2], true
          end
          Ec(B, s .. " = −" .. n .. "·" .. num(el.EI * F) .. "·" .. par(psi) .. "/" .. num(el.L)
            .. " = " .. num(m * F))
        end
      end
    end
  end
  tabla_caso(B, S, c, "Inicial")
  return B
end

local function cap_correccion(S)
  local P, u = S.P, S.P.u
  local F, B = u.F, {}
  local m, nth = P.m, P.R.K.nth
  Pf(B, "M = M0 + Σ xk·Mk. Los factores xk salen de anular la ecuación de cortante de cada Δ "
    .. "(trabajo virtual, en " .. u.uF .. "):")
  Ec(B, "V = −Σ(Mij+Mji)·ψ − Σcargas·δ + Σresortes = 0")
  local escV = 1e-6
  for d = 1, m do
    escV = max(escV, abs(S.b[d]))
    for k = 1, m do escV = max(escV, abs(S.A[d][k])) end
  end
  local function v(x) return num(limpio(x, escV) * F) end
  for d = 1, m do
    H(B, "Cortante de Δ" .. d)
    local ec = P.R.ecs[nth + d]
    for j = 0, m do
      local c = j == 0 and S.c0 or S.k[j]
      local escM = max(c.ref, 1e-6)
      Ec(B, "Caso " .. j .. ":")
      local otros = 0
      for _, t in ipairs(ec.terminos) do
        if t.tipo == "barra" then
          local a, b = limpio(c.M[t.e][1], escM), limpio(c.M[t.e][2], escM)
          Ec(B, "−(" .. num(a * F) .. " + " .. par(b * F) .. ")·" .. par(t.psik) .. " = "
            .. v(-t.psik * (c.M[t.e][1] + c.M[t.e][2])))
        else
          if j == 0 then otros = otros + t.x.c end
          if t.tipo == "resorte" and j > 0 then otros = otros + t.x[nth + j] * c.db end
        end
      end
      if abs(otros) > 1e-9 * escV then Ec(B, "Cargas y resortes: " .. v(otros)) end
      Ec(B, "V" .. j .. " = " .. v(j == 0 and -S.b[d] or S.A[d][j]))
    end
    local s = v(-S.b[d])
    for k = 1, m do
      local a = limpio(S.A[d][k], escV) * F
      if a ~= 0 then s = s .. (a < 0 and " − " or " + ") .. num(abs(a)) .. "·x" .. k end
    end
    Ec(B, s .. " = 0")
  end
  H(B, "Factores")
  local escx = 0
  for k = 1, m do escx = max(escx, abs(S.x[k])) end
  for k = 1, m do
    local x = limpio(S.x[k], escx)
    Ec(B, "x" .. k .. " = " .. num(x))
    Ec(B, "Δ" .. k .. " = x" .. k .. "·Δ' = " .. num(x) .. "·" .. num(S.k[k].db) .. " = " .. num(x * S.k[k].db)
      .. " " .. LG.u .. " = " .. num(x * S.k[k].db * u.D) .. " " .. u.uD)
  end

  H(B, "Superposición")
  local ext = extremos(P)
  local cabs = {}
  for j, q in ipairs(ext) do cabs[j] = q.nom end
  local filas = { fila(ext, "M0", S.c0.M, F) }
  for k = 1, m do filas[k + 1] = fila(ext, "x" .. k .. "·M" .. k, S.k[k].M, S.x[k] * F) end
  N.tabla_ciclos(B, { primera = "Caso", cabs = cabs, inicio = filas, fin = { fila(ext, "M", S.M, F) },
    fmt = N.formato(max(N.escala(P) * F, S.F.esc * F)) })
  Pf(B, "En " .. u.uM .. ".")
  return B
end

---------------------------------------------------------------------- API
function R.generar(modelo, res, u, op)
  local tol = N.PRECISION[N.precision(op)]
  local red, info = Bs.reducir(modelo)
  local m = assert(Bs.cinematica(red)).m
  local S
  local function calc()
    S = S or calcular(modelo, u, tol)
    return S
  end
  local caps = {}
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(calc()) end }
  end
  cap("Datos", function(s) return Bs.cap_datos(s.P.C) end)
  if #info.quitadas > 0 then cap("Voladizos", function(s) return N.cap_voladizos(s.P) end) end
  cap("Empotramiento", function(s) return Bs.cap_fem(s.P.R) end)
  cap("Factores de distribución", cap_factores)
  cap(m > 0 and "Distribución sin desplazamiento" or "Distribución", cap_cero)
  for k = 1, m do
    cap("Desplazamiento Δ" .. k, function(s) return cap_delta(s, k) end)
  end
  if m > 0 then cap("Corrección por desplazamiento", cap_correccion) end
  cap("Momentos y cortantes", function(s) return Bs.cap_extremos(s.F) end)
  cap("Comprobación", function(s) return N.cap_comprobacion(s.P, s.F, s.M, s.D, res, tol) end)
  local doc = { metodo = R.nombre, caps = caps }
  if m > 0 then
    doc.sistema = function()
      local s = calc()
      local A, b, x, etq, clase = {}, {}, {}, {}, {}
      for i = 1, m do
        A[i] = {}
        for j = 1, m do A[i][j] = s.A[i][j] end
        b[i], x[i], etq[i], clase[i] = s.b[i], s.x[i], "x" .. i, 1
      end
      return { A = A, b = b, x = x, etq = etq, clase = clase, incognitas = "factores x" }
    end
  end
  return doc
end

return R
