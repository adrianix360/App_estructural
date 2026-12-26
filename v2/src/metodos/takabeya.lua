-- metodos/takabeya.lua: memoria del metodo de Takabeya (contrato: docs/memoria.md §8 y §10).
-- Sin interfaz. Todo en unidades internas; se multiplica por u.F al mostrar.
-- Incognitas: φi = 2·K0·θi (K0 = menor EI/L) y, por cada Δk, ψ'k = f[k]·Δk con f[k] = −6·K0·ψ de una
-- barra de referencia; en las demas ψ'ij = Σ r[k]·ψ'k. Si ninguna barra gira con Δk, f[k] = 1 (la incognita
-- es Δk en m).
local LG = require("core.largo")
local N = require("metodos.nudos")
local PD = require("metodos.pendiente")
local Bs = PD.base

local R = { id = "takabeya", nombre = "Takabeya" }

local abs, max = math.abs, math.max
local floor = math.floor
local num, par, limpio = Bs.num, Bs.par, Bs.limpio
local H, Pf, Ec, Tab, add = Bs.H, Bs.Pf, Bs.Ec, Bs.Tab, Bs.add
local concat = table.concat

local MAX_CICLOS = 200

R.aplica = N.aplica

function R.opciones(modelo, res, op) return { N.opcion_precision(op) } end

---------------------------------------------------------------------- calculo
local function resolver(A, b, m)
  local Ac, bc = {}, {}
  for i = 1, m do
    bc[i], Ac[i] = b[i], {}
    for j = 1, m do Ac[i][j] = A[i][j] end
  end
  return assert(N.resolver_lineal(Ac, bc, m), "sistema singular")
end

local function ceros(n)
  local t = {}
  for i = 1, n do t[i] = 0 end
  return t
end

-- K0, k, barra de referencia de cada Δ y proporciones r.
local function factores(S)
  local P = S.P
  local m = P.m
  local K0, eref
  for e, el in ipairs(P.el) do
    if not (el.ri and el.rj) and (not K0 or el.EI / el.L < K0 * (1 - 1e-9)) then K0, eref = el.EI / el.L, e end
  end
  S.K0, S.eref = K0, eref
  S.k = {}
  for e, el in ipairs(P.el) do S.k[e] = (el.ri and el.rj) and 0 or el.EI / el.L / K0 end

  S.ref_d, S.f, S.r = {}, {}, {}
  for e = 1, #P.el do S.r[e] = ceros(m) end
  for d = 1, m do
    local mayor = 0
    for _, el in ipairs(P.el) do mayor = max(mayor, abs(el.psi[d])) end
    local ref
    if mayor > 1e-12 then
      -- la de mayor ψ, de preferencia una que tenga momentos por Δ
      for paso = 1, 2 do
        local top = 0
        for e, el in ipairs(P.el) do
          local sirve = paso == 2 or el.s[1][d] ~= 0 or el.s[2][d] ~= 0
          if sirve and abs(el.psi[d]) > top * (1 + 1e-9) then ref, top = e, abs(el.psi[d]) end
        end
        if ref then break end
      end
    end
    S.ref_d[d] = ref
    S.f[d] = ref and -6 * K0 * P.el[ref].psi[d] or 1
    if ref then
      for e, el in ipairs(P.el) do
        if not (el.ri and el.rj) then S.r[e][d] = limpio(el.psi[d] / P.el[ref].psi[d], 1) end
      end
    end
  end
end

-- Momentos de extremo para φ y Δ dados.
local function momentos(S, phi, D, sin_C)
  local P = S.P
  local M, dos = {}, 2 * S.K0
  for e, el in ipairs(P.el) do
    local ki, kj = S.idx[el.ni], S.idx[el.nj]
    local fi, fj = ki and phi[ki] or 0, kj and phi[kj] or 0
    local v = { (el.a[1] * fi + el.c * fj) / dos, (el.a[2] * fj + el.c * fi) / dos }
    for x = 1, 2 do
      if not sin_C then v[x] = v[x] + el.C[x] end
      for d = 1, P.m do v[x] = v[x] + el.s[x][d] * D[d] end
    end
    M[e] = v
  end
  return M
end

-- Ecuaciones de cortante: Σ A[d][k]·Δk + Σ Fi[d][j]·φj + V0[d] = 0, y ψ' = y0 + Σ τ·φ.
local function ecuaciones_delta(S)
  local P = S.P
  local m, n = P.m, #P.nudos
  local A = {}
  for d = 1, m do A[d] = {} end
  local cero = ceros(n)
  for k = 1, m do
    local D = ceros(m)
    D[k] = 1
    local Mk = momentos(S, cero, D, true)
    for d = 1, m do A[d][k] = N.cortante(P, d, Mk, D, false) end
  end
  S.A = A
  local M0 = momentos(S, cero, ceros(m))
  S.V0, S.Fi = {}, {}
  for d = 1, m do
    S.V0[d] = N.cortante(P, d, M0, ceros(m), true)
    S.Fi[d] = {}
  end
  for j = 1, n do
    local phi = ceros(n)
    phi[j] = 1
    local Mj = momentos(S, phi, ceros(m), true)
    for d = 1, m do S.Fi[d][j] = N.cortante(P, d, Mj, ceros(m), false) end
  end
  local inv = {}
  for d = 1, m do
    local b = ceros(m)
    b[d] = 1
    inv[d] = resolver(A, b, m)
  end
  S.y0, S.tau = {}, {}
  for k = 1, m do
    local v, mag = 0, 0
    for d = 1, m do
      local t = S.f[k] * inv[d][k] * S.V0[d]
      v, mag = v - t, mag + abs(t)
    end
    S.y0[k] = limpio(v, mag)
    S.tau[k] = {}
    for j = 1, n do
      v, mag = 0, 0
      for d = 1, m do
        local t = S.f[k] * inv[d][k] * S.Fi[d][j]
        v, mag = v - t, mag + abs(t)
      end
      S.tau[k][j] = limpio(v, mag)
    end
  end
end

local function psi_barra(S, e, y)
  local v = 0
  for d = 1, S.P.m do v = v + S.r[e][d] * y[d] end
  return v
end

-- Terminos de la ecuacion del nudo k: {e, ext, x, g = γ, far = nudo que suma φ, beta, delta}
local function terminos_nudo(S)
  local P = S.P
  S.rho, S.phi0, S.sc, S.term = {}, {}, {}, {}
  for k, nd in ipairs(P.nudos) do
    local rho = nd.suma / (2 * S.K0)
    local sc, t = 0, {}
    for _, x in ipairs(nd.barras) do
      local el = P.el[x.e]
      sc = sc + el.C[x.ext]
      if x.a > 0 then
        t[#t + 1] = { e = x.e, x = x.ext, g = S.k[x.e] / rho, normal = el.c ~= 0,
          far = S.idx[x.ext == 1 and el.nj or el.ni],
          delta = limpio((x.a + el.c) * el.L / (6 * el.EI), 1) }
      end
    end
    S.rho[k], S.sc[k], S.term[k] = rho, sc, t
    S.phi0[k] = -(sc - nd.M) / rho
  end
end

-- Gauss-Seidel: φ nudo por nudo y despues todos los Δ juntos.
local function iterar(S, tol)
  local P = S.P
  local m, n, ne = P.m, #P.nudos, #P.el
  local phi, D, y = ceros(n), ceros(m), ceros(m)
  S.hist, S.ej, S.nc, S.ok = {}, {}, 0, false
  local M, ref = {}, 0
  local ant = momentos(S, phi, D)
  while S.nc < MAX_CICLOS do
    S.nc = S.nc + 1
    local cambio = 0
    for k in ipairs(P.nudos) do
      local v = S.phi0[k]
      local val = {}
      for j, t in ipairs(S.term[k]) do
        local fj = t.normal and t.far and phi[t.far] or 0
        local ps = psi_barra(S, t.e, y)
        val[j] = { fj, ps }
        v = v - t.g * (fj + t.delta * ps)
      end
      if k == 1 and S.nc <= 2 then S.ej[S.nc] = { val = val, phi = v } end
      phi[k] = v
    end
    if m > 0 then
      local M0 = momentos(S, phi, ceros(m))
      local menos = {}
      for d = 1, m do menos[d] = -N.cortante(P, d, M0, ceros(m), true) end
      D = resolver(S.A, menos, m)
      for d = 1, m do y[d] = S.f[d] * D[d] end
    end
    local fi, ps = {}, {}
    for k = 1, n do fi[k] = phi[k] end
    for d = 1, m do ps[d] = y[d] end
    S.hist[S.nc] = { phi = fi, y = ps }
    M = momentos(S, phi, D)
    ref = 0
    for e = 1, ne do
      for x = 1, 2 do
        cambio = max(cambio, abs(M[e][x] - ant[e][x]))
        ref = max(ref, abs(M[e][x]))
      end
    end
    ant = M
    local desq = 0
    for k, nd in ipairs(P.nudos) do
      local s = nd.kr * phi[k] / (2 * S.K0) - nd.M
      for _, x in ipairs(nd.barras) do s = s + M[x.e][x.ext] end
      desq = max(desq, abs(s))
      ref = max(ref, abs(nd.M))
    end
    local lim = max(tol * ref, 1e-12 * P.R.esc)
    if cambio <= lim and desq <= lim then S.ok = true; break end
  end
  S.M, S.D, S.phi, S.y, S.ref = M, D, phi, y, ref
end

-- Giros de los nudos del modelo sin voladizos (incluye los extremos simples, que no se iteran).
local function giros(S)
  local P = S.P
  local K, sis = P.R.K, P.R.sis
  local q = {}
  for j = 1, K.n do q[j] = 0 end
  for k, nd in ipairs(P.nudos) do q[K.idth[nd.i]] = S.phi[k] / (2 * S.K0) end
  for d = 1, P.m do q[K.nth + d] = S.D[d] end
  -- extremos simples: M del extremo = expresion de pendiente-deflexion de su barra
  local cuales, A, b = {}, {}, {}
  for i = 1, sis.nn do
    if P.simple[i] then cuales[#cuales + 1] = i end
  end
  for r, i in ipairs(cuales) do
    local lin
    for e, el in ipairs(P.el) do
      if el.ni == i and not el.ri then lin = P.R.el[e].Mi end
      if el.nj == i and not el.rj then lin = P.R.el[e].Mj end
    end
    b[r] = P.simple[i] - Bs.valor(lin, q)
    A[r] = {}
    for c, j in ipairs(cuales) do A[r][c] = lin[K.idth[j]] end
  end
  if #cuales > 0 then
    local x = resolver(A, b, #cuales)
    for r, i in ipairs(cuales) do q[K.idth[i]] = x[r] end
  end
  S.th = {}
  for i = 1, sis.nn do
    if K.idth[i] then S.th[i] = q[K.idth[i]] end
  end
end

local function calcular(modelo, u, tol)
  local P = N.preparar(modelo, u)
  local S = { P = P, tol = tol, idx = {} }
  for k, nd in ipairs(P.nudos) do S.idx[nd.i] = k end
  factores(S)
  terminos_nudo(S)
  if P.m > 0 then ecuaciones_delta(S) end
  iterar(S, tol)
  giros(S)
  S.F = N.finales(P, S.M, tol)
  return S
end

---------------------------------------------------------------------- texto
local function nombres(P, e)
  local el = P.el[e]
  return { Bs.nom_m(P.R, el.ni, el.nj):sub(2), Bs.nom_m(P.R, el.nj, el.ni):sub(2) }
end

local function nudo(P, k) return P.R.nodo[P.nudos[k].i] end

local function nombre_delta(P, k)
  local g = P.R.K.dg[k]
  local i = floor((g - 1) / 3) + 1
  return (g - 3 * (i - 1) == 1 and "u" or "v") .. P.R.nodo[i]
end

local function nom_y(S, d) return (S.ref_d[d] and "ψ'" or "Δ") .. d end

-- Factor de presentacion de la incognita d (ψ' es un momento; Δ va en m).
local function esc_y(S, d) return S.ref_d[d] and S.P.u.F or 1 end

-- { {coef, etiqueta|nil}, ... } -> "12 − 0.5·φ2"
local function suma_texto(ts)
  local s
  for _, t in ipairs(ts) do
    local v, et = t[1], t[2]
    if v ~= 0 then
      local n = num(abs(v))
      if et then n = (n == "1") and et or (n .. "·" .. et) end
      if not s then s = (v < 0 and "−" or "") .. n
      else s = s .. (v < 0 and " − " or " + ") .. n end
    end
  end
  return s or "0"
end

local function tiene_psi(S, e)
  for d = 1, S.P.m do
    if S.r[e][d] ~= 0 then return true end
  end
  return false
end

---------------------------------------------------------------------- capitulos
-- Explica los momentos iniciales C que no son el empotramiento puro.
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
    local nom = nombres(P, e)
    for x = 1, 2 do
      local fem = x0.fc[x * 3]
      if rig[x] and abs(base[x] - fem) > 1e-7 * esc then
        Ec(B, "C" .. nom[x] .. " por apoyos (asentamiento o giro): " .. v(fem) .. " + " .. w(base[x] - fem)
          .. " = " .. v(base[x]))
      end
    end
    for x = 1, 2 do
      local y = 3 - x
      if el.simple and el.simple[x] and not el.simple[y] and rig[y] then
        local t = x0.kc[3][6] / x0.kc[x * 3][x * 3]
        if t ~= 0 and abs(el.C[y] - base[y]) > 1e-9 * esc then
          Pf(B, "El extremo " .. nom[x] .. " es simple: su momento vale " .. v(el.C[x]) .. " y se corrige el otro.")
          Ec(B, "C" .. nom[y] .. " = " .. v(base[y]) .. " + (" .. v(el.C[x]) .. " − " .. w(base[x]) .. ")·"
            .. num(t) .. " = " .. v(el.C[y]))
        end
      end
    end
  end
end

local function cap_delta(B, S)
  local P, u = S.P, S.P.u
  local F, m, n = u.F, P.m, #P.nudos
  H(B, "Desplazamientos en momento ψ'")
  Ec(B, "ψ' = −6·E·K0·ψ   (E·K0 = " .. num(S.K0 * F) .. " " .. u.uF .. "·" .. LG.u .. ")")
  Pf(B, "ψ: rotación de la cuerda. Lo que imponen los apoyos ya está en C.")
  for d = 1, m do
    local e = S.ref_d[d]
    if e then
      local psi = P.el[e].psi[d]
      Ec(B, "ψ'" .. d .. " = −6·" .. num(S.K0 * F) .. "·" .. par(psi) .. "·Δ" .. d .. " = "
        .. num(S.f[d] * F) .. "·Δ" .. d)
      Pf(B, "Δ" .. d .. " = " .. nombre_delta(P, d) .. ". Barra de referencia: " .. P.R.barra[e]
        .. ", ψ = " .. num(psi) .. "·Δ" .. d .. ".")
    else
      Pf(B, "Ninguna barra gira con Δ" .. d .. " (" .. nombre_delta(P, d) .. "): la incógnita es Δ" .. d .. " en " .. LG.u .. ".")
    end
  end
  Pf(B, "En cada barra ψ'ij = Σ r·ψ', con r = ψij/ψ de la referencia. Con una sola Δ y columnas iguales, r = 1.")
  for e = 1, #P.el do
    if tiene_psi(S, e) then
      local ts = {}
      for d = 1, m do ts[d] = { S.r[e][d], "ψ'" .. d } end
      Ec(B, "ψ'" .. nombres(P, e)[1] .. " = " .. suma_texto(ts))
    end
  end

  H(B, "Ecuaciones de Δ")
  Ec(B, "−Σ(Mij+Mji)·ψ − Σcargas·δ + Σresortes = 0")
  Pf(B, "Al sustituir cada M queda, en " .. u.uF .. " (el término libre es el cortante con φ = 0 y ψ' = 0):")
  for d = 1, m do
    local escA = 0
    for k = 1, m do escA = max(escA, abs(S.A[d][k] / S.f[k])) end
    local ts = {}
    for k = 1, m do ts[#ts + 1] = { limpio(S.A[d][k] / S.f[k], escA) * F / esc_y(S, k), nom_y(S, k) } end
    for j = 1, n do ts[#ts + 1] = { limpio(S.Fi[d][j], escA), "φ" .. nudo(P, j) } end
    ts[#ts + 1] = { limpio(S.V0[d], 1e-3 * P.R.esc) * F }
    Ec(B, "Δ" .. d .. ": " .. suma_texto(ts) .. " = 0")
  end
  Pf(B, m > 1 and "Se despejan juntas:" or "Se despeja:")
  for k = 1, m do
    local f = esc_y(S, k)
    local ts = { { limpio(S.y0[k] * f, 1e-6) } }
    for j = 1, n do ts[#ts + 1] = { S.tau[k][j] * f / F, "φ" .. nudo(P, j) } end
    Ec(B, nom_y(S, k) .. " = " .. suma_texto(ts))
  end
end

local function cap_factores(S)
  local P, u = S.P, S.P.u
  local F, B = u.F, {}
  H(B, "Momentos iniciales C")
  Pf(B, "C: momento de empotramiento de cada extremo, en " .. u.uM .. ", antihorario positivo.")
  ajustes(B, S)
  local filas = {}
  for e, el in ipairs(P.el) do
    local nom = nombres(P, e)
    for x = 1, 2 do
      if not (x == 1 and el.ri or x == 2 and el.rj) then
        filas[#filas + 1] = { nom[x], num(limpio(el.C[x], N.escala(P)) * F) }
      end
    end
  end
  Tab(B, { "Extremo", "C" }, filas)

  H(B, "Rigideces relativas k")
  Ec(B, "K = EI/L,  k = K/K0")
  Pf(B, "K0 = menor EI/L = " .. num(S.K0 * F) .. " " .. u.uF .. "·" .. LG.u .. " (barra " .. P.R.barra[S.eref] .. ").")
  filas = {}
  for e, el in ipairs(P.el) do
    if S.k[e] > 0 then
      filas[#filas + 1] = { tostring(P.R.barra[e]), nombres(P, e)[1], num(el.EI / el.L * F), num(S.k[e]) }
    end
  end
  Tab(B, { "Barra", "i-j", "EI/L", "k" }, filas)

  H(B, "Factores de cada nudo")
  Ec(B, "φi = 2·E·K0·θi")
  Ec(B, "ρi = Σ2k,  γij = k/ρi,  φ⁰i = −(ΣC − M aplicado)/ρi")
  Pf(B, "Si el otro extremo es articulado o simple, la barra suma 1.5k en ρ. Un resorte de giro suma kr/(2EK0).")
  local resumen, gamas = {}, {}
  for k, nd in ipairs(P.nudos) do
    local i = nudo(P, k)
    H(B, "Nudo " .. i)
    local ts = {}
    for _, t in ipairs(S.term[k]) do
      ts[#ts + 1] = (t.normal and "2·" or "1.5·") .. num(S.k[t.e])
    end
    if nd.kr > 0 then ts[#ts + 1] = num(nd.kr * F) .. "/(2·" .. num(S.K0 * F) .. ")" end
    Ec(B, "ρ" .. i .. " = " .. concat(ts, " + ") .. " = " .. num(S.rho[k]))
    for _, t in ipairs(S.term[k]) do
      local nom = nombres(P, t.e)[t.x]
      Ec(B, "γ" .. nom .. " = " .. num(S.k[t.e]) .. "/" .. num(S.rho[k]) .. " = " .. num(t.g))
      gamas[#gamas + 1] = { tostring(i), nom, num(S.k[t.e]), num(t.g) }
    end
    local cs = {}
    for j, x in ipairs(nd.barras) do cs[j] = par(limpio(P.el[x.e].C[x.ext], N.escala(P)) * F) end
    local p0 = limpio(S.phi0[k], N.escala(P)) * F
    Ec(B, "φ⁰" .. i .. " = −(" .. concat(cs, " + ")
      .. (nd.M ~= 0 and (" − " .. par(nd.M * F)) or "") .. ")/" .. num(S.rho[k]) .. " = " .. num(p0))
    resumen[#resumen + 1] = { tostring(i), num(S.rho[k]), num(p0) }
  end
  if #resumen > 0 then
    H(B, "Resumen")
    Tab(B, { "Nudo", "ρ", "φ⁰" }, resumen)
    if #gamas > 0 then Tab(B, { "Nudo", "Extremo", "k", "γ" }, gamas) end
  else
    Pf(B, "No hay nudos con giro que iterar.")
  end

  if P.m > 0 then cap_delta(B, S) end
  return B
end

-- Sustitucion del primer nudo en el ciclo nc.
local function ejemplo(B, S, nc)
  local P, u = S.P, S.P.u
  local F = u.F
  local ej = S.ej[nc]
  if not ej or #P.nudos == 0 then return end
  local i = nudo(P, 1)
  local esc = max(N.escala(P), S.ref)
  local function v(x) return num(limpio(x, esc) * F) end
  local function w(x) return par(limpio(x, esc) * F) end
  H(B, "Ciclo " .. nc .. ", nudo " .. i)
  local s = v(S.phi0[1])
  for j, t in ipairs(S.term[1]) do
    local ts = {}
    if t.normal then ts[1] = w(ej.val[j][1]) end
    if tiene_psi(S, t.e) then
      ts[#ts + 1] = (t.delta == 1 and "" or (num(t.delta) .. "·")) .. w(ej.val[j][2])
    end
    if #ts > 0 then s = s .. " − " .. num(t.g) .. "·(" .. concat(ts, " + ") .. ")" end
  end
  Ec(B, "φ" .. i .. " = " .. s .. " = " .. v(ej.phi))
end

local function cap_iteracion(S)
  local P, u = S.P, S.P.u
  local F, B = u.F, {}
  local m, n = P.m, #P.nudos
  if not S.ok then
    add(B, "mal", "No converge en " .. MAX_CICLOS .. " ciclos: los momentos son aproximados.")
  end
  Pf(B, "Cada nudo usa de inmediato los últimos valores:")
  Ec(B, "φi = φ⁰i − Σγij·(φj + ψ'ij)")
  Pf(B, "φj = 0 en un apoyo que fija el giro. Con el otro extremo articulado o simple el término es γij·0.5·ψ'ij.")
  if m > 0 then
    Pf(B, "Se empieza con ψ' = 0. Al final de cada ciclo se calculan los ψ' con los φ nuevos.")
  end
  ejemplo(B, S, 1)
  ejemplo(B, S, 2)

  local fmt = N.formato(max(S.ref, N.escala(P)) * F)
  local cabs, ini = {}, {}
  for k = 1, n do
    cabs[k] = "φ" .. nudo(P, k)
    ini[k] = S.phi0[k] * F
  end
  for d = 1, m do
    cabs[n + d] = nom_y(S, d)
    ini[n + d] = S.ref_d[d] and 0 or "0"
  end
  if #cabs > 0 then
    H(B, "Ciclos (en " .. u.uM .. ")")
    N.tabla_ciclos(B, {
      primera = "Ciclo", cabs = cabs, nc = S.nc, sumar = false, fmt = fmt,
      inicio = n > 0 and { { "φ⁰", ini } } or nil,
      ciclo = function(c)
        local vals = {}
        for k = 1, n do vals[k] = S.hist[c].phi[k] * F end
        for d = 1, m do
          local y = S.hist[c].y[d]
          vals[n + d] = S.ref_d[d] and y * F or num(y)
        end
        return { { tostring(c), vals } }
      end,
    })
    for d = 1, m do
      if not S.ref_d[d] then Pf(B, "Δ" .. d .. " está en " .. LG.u .. ".") end
    end
  else
    Pf(B, "No hay incógnitas que iterar.")
  end
  Pf(B, (S.ok and "Converge en " or "Se detiene en ") .. S.nc .. (S.nc == 1 and " ciclo." or " ciclos."))
  return B
end

local function cap_momentos(S)
  local P, u = S.P, S.P.u
  local F, B = u.F, {}
  local esc = max(S.ref, N.escala(P))
  local function v(x) return num(limpio(x, esc) * F) end
  local function w(x) return par(limpio(x, esc) * F) end
  Ec(B, "Mij = k·(2φi + φj + ψ'ij) + C")
  Pf(B, "Con el otro extremo articulado o simple:")
  Ec(B, "Mij = k·(1.5φi + 0.5ψ'ij) + C")
  Pf(B, "Con los valores del último ciclo, en " .. u.uM .. ".")
  local escy = 0
  for d = 1, P.m do
    if S.ref_d[d] then escy = max(escy, abs(S.y[d])) end
  end
  for e, el in ipairs(P.el) do
    local nom = nombres(P, e)
    H(B, "Barra " .. P.R.barra[e])
    local ps = psi_barra(S, e, S.y)
    if tiene_psi(S, e) then
      local ts, hay = {}, P.m > 1
      for d = 1, P.m do
        if S.r[e][d] ~= 0 then
          if abs(S.r[e][d] - 1) > 1e-9 then hay = true end
          ts[#ts + 1] = par(S.r[e][d]) .. "·" .. par(limpio(S.y[d], escy) * F)
        end
      end
      if hay then Ec(B, "ψ'" .. nom[1] .. " = " .. concat(ts, " + ") .. " = " .. v(ps)) end
    end
    for x = 1, 2 do
      if x == 1 and el.ri or x == 2 and el.rj then
        Ec(B, "M" .. nom[x] .. " = 0 (rótula)")
      elseif el.simple and el.simple[x] then
        Ec(B, "M" .. nom[x] .. " = " .. v(el.C[x]) .. " (extremo simple)")
      else
        local ki, kj = S.idx[x == 1 and el.ni or el.nj], S.idx[x == 1 and el.nj or el.ni]
        local normal = el.c ~= 0
        local delta = limpio((el.a[x] + el.c) * el.L / (6 * el.EI), 1)
        local ts = { (normal and "2·" or "1.5·") .. w(ki and S.phi[ki] or 0) }
        if normal then ts[#ts + 1] = w(kj and S.phi[kj] or 0) end
        if tiene_psi(S, e) then ts[#ts + 1] = (delta == 1 and "" or (num(delta) .. "·")) .. w(ps) end
        Ec(B, "M" .. nom[x] .. " = " .. num(S.k[e]) .. "·(" .. concat(ts, " + ") .. ") + " .. w(el.C[x])
          .. " = " .. v(S.M[e][x]))
      end
    end
  end
  return B
end

local function cap_reales(S)
  local P, u = S.P, S.P.u
  local F, B = u.F, {}
  local sis = P.R.sis
  H(B, "Giros")
  Ec(B, "θi = φi/(2·E·K0)")
  local esc = 0
  for i = 1, sis.nn do esc = max(esc, abs(S.th[i] or 0)) end
  local hay = false
  for i = 1, sis.nn do
    local n = P.R.nodo[i]
    if S.th[i] then
      hay = true
      local k = S.idx[i]
      local t = num(limpio(S.th[i], esc)) .. " rad"
      if k then
        Ec(B, "θ" .. n .. " = " .. num(limpio(S.phi[k], max(N.escala(P), S.ref)) * F) .. "/(2·"
          .. num(S.K0 * F) .. ") = " .. t)
      else
        Ec(B, "θ" .. n .. " = " .. t .. " (extremo simple)")
      end
    elseif sis.tg[3 * i] == 2 then
      hay = true
      Ec(B, "θ" .. n .. " = " .. num(sis.presc[3 * i]) .. " rad (apoyo)")
    end
  end
  if not hay then Pf(B, "No hay giros que calcular.") end
  if next(P.simple) then
    Pf(B, "En un extremo simple, θ sale de la ecuación de su barra con el momento conocido.")
  end

  if P.m > 0 then
    H(B, "Desplazamientos")
    local escD = 0
    for d = 1, P.m do escD = max(escD, abs(S.D[d])) end
    for d = 1, P.m do
      local x = limpio(S.D[d], escD)
      local s = "Δ" .. d .. " (" .. nombre_delta(P, d) .. ") = "
      if S.ref_d[d] then
        s = s .. num(limpio(S.y[d], abs(S.f[d]) * escD) * F) .. "/" .. par(S.f[d] * F) .. " = "
      end
      Ec(B, s .. num(x) .. " " .. LG.u .. " = " .. num(x * u.D) .. " " .. u.uD)
    end
  end
  if #P.info.quitadas > 0 then Pf(B, "Los extremos de los voladizos no se calculan aquí.") end
  return B
end

---------------------------------------------------------------------- API
function R.generar(modelo, res, u, op)
  local tol = N.PRECISION[N.precision(op)]
  local red, info = Bs.reducir(modelo)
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
  cap("Factores", cap_factores)
  cap("Iteración", cap_iteracion)
  cap("Momentos", cap_momentos)
  cap("Giros y desplazamientos", cap_reales)
  cap("Momentos y cortantes", function(s) return Bs.cap_extremos(s.F) end)
  cap("Comprobación", function(s) return N.cap_comprobacion(s.P, s.F, s.M, s.D, res, tol) end)
  return { metodo = R.nombre, caps = caps }
end

return R
