-- metodos/castigliano.lua: memoria de Castigliano, segundo teorema (trabajo minimo)
-- (contrato: docs/memoria.md §1, §2, §5 y §12). Sin interfaz: devuelve capitulos y bloques.
-- Redundantes, estados y solucion salen de metodos/fuerzas.lua (R.base). Aqui se arman M(x) y
-- N(x) en funcion de X, las derivadas de la energia barra por barra y la energia total.
local LG = require("core.largo")
local F = require("metodos.fuerzas")
local Elem = require("core.elemento")
local P = require("core.poly")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"

local Fb = F.base
local num, par, limpio, integral = Fb.num, Fb.par, Fb.limpio, Fb.integral
local add, H, Pf, Ec, Tab = Fb.add, Fb.H, Fb.Pf, Fb.Ec, Fb.Tab
local DET_G, TOL = Fb.DET_G, Fb.TOL

local abs, max, sqrt = math.abs, math.max, math.sqrt
local concat = table.concat

local R = { id = "castigliano", nombre = "Castigliano (trabajo mínimo)" }
R.cortante = true
R.aplica, R.opciones = F.aplica, F.opciones

local APOYO = { "ux", "uy", "rz" }
local KRES = { "kx", "ky", "kr" }
local ASENT = { "dx", "dy", "drz" }
local NOMGDL = { "u", "v", "θ" }

---------------------------------------------------------------------- barras
local function es_cercha(C, e) return C.modelo.barras[e].tipo == "cercha" end
-- ¿Se cuenta N en la energia de la barra?
local function cuenta_N(C, e)
  local g = C.eq.geo[e]
  return (g.ri and g.rj) or not C.solo_m
end

local function cuenta_V(C, e) return C.modelo.barras[e].GAs ~= nil and not C.sin_V end

local function rigideces(C, e)
  local Em, Am, Im = Elem.props(C.modelo.barras[e], C.eq.geo[e].L)
  return Em * Im, Em * Am
end

-- m_k y n_k: un solo polinomio en toda la barra (estado sin cargas).
local function unit(C, k, e, campo) return C.est[k].tr[e][1][campo] end

-- Deformaciones termicas impuestas de la barra: axial y curvatura.
local function termicas(C, e)
  local eps, kap, hay = 0, 0, false
  for _, q in ipairs(C.modelo.barras[e].cargas or {}) do
    if q.t == "T" then
      local a, b = Elem.termica(q)
      eps, kap, hay = eps + a, kap + b, true
    end
  end
  return eps, kap, hay
end

local function asentamiento(C, k)
  local x = C.inc[C.red[k]]
  if x.tipo ~= "r" then return 0 end
  local ap = C.modelo.nodos[x.nodo].apoyo
  if not ap[APOYO[x.k]] then return 0 end
  return ap[ASENT[x.k]] or 0
end

-- ¿Hay temperatura o apoyos que asientan? (entonces se minimiza U*)
local function complementaria(C)
  for e = 1, C.eq.nb do
    local eps, kap = termicas(C, e)
    if eps ~= 0 or kap ~= 0 then return true end
  end
  for i = 1, C.eq.nn do
    local ap = C.modelo.nodos[i].apoyo
    for d = 1, 3 do
      if C.eq.colr[i][d] > 0 and ap[APOYO[d]] and (ap[ASENT[d]] or 0) ~= 0 then return true end
    end
  end
  return false
end

---------------------------------------------------------------------- energia
-- U (o U*) con las redundantes X, en unidades internas. Devuelve el total y las partes.
local function energia(C, X)
  local eq, g = C.eq, C.g
  local t = { barras = {}, resortes = 0, termico = 0, asent = 0 }
  local total = 0
  for e = 1, eq.nb do
    local EI, EA = rigideces(C, e)
    local eps, kap = termicas(C, e)
    local um, un, ut, uv = 0, 0, 0, 0
    for _, tr in ipairs(C.est[0].tr[e]) do
      local M, N = tr.M, tr.N
      if cuenta_V(C, e) then
        local V = tr.V
        for k = 1, g do V = P.add(V, P.scale(unit(C, k, e, "V"), X[k])) end
        uv = uv + integral(V, V, tr.x0, tr.x1) / (2 * C.modelo.barras[e].GAs)
      end
      for k = 1, g do
        M = P.add(M, P.scale(unit(C, k, e, "M"), X[k]))
        N = P.add(N, P.scale(unit(C, k, e, "N"), X[k]))
      end
      if not es_cercha(C, e) then um = um + integral(M, M, tr.x0, tr.x1) / (2 * EI) end
      if cuenta_N(C, e) then un = un + integral(N, N, tr.x0, tr.x1) / (2 * EA) end
      if not es_cercha(C, e) then ut = ut + integral(M, { kap }, tr.x0, tr.x1) end
      ut = ut + integral(N, { eps }, tr.x0, tr.x1)
    end
    t.barras[e] = { um, un, uv }
    t.termico = t.termico + ut
    total = total + um + un + ut + uv
  end
  for i = 1, eq.nn do
    local ap = C.modelo.nodos[i].apoyo
    for d = 1, 3 do
      local col = eq.colr[i][d]
      if col > 0 then
        local r = C.est[0].q[col]
        for k = 1, g do r = r + X[k] * C.est[k].q[col] end
        if not ap[APOYO[d]] then
          local u = r * r / (2 * ap[KRES[d]])
          t.resortes = t.resortes + u
          total = total + u
        else
          local u = -r * (ap[ASENT[d]] or 0)
          t.asent = t.asent + u
          total = total + u
        end
      end
    end
  end
  return total, t
end

---------------------------------------------------------------------- derivadas
-- Aportes a ∂U/∂Xk: { {nom, c = {coef de X1..Xg}, k0}, ... } (sin el asentamiento propio).
local function aportes(C, k)
  local eq, g = C.eq, C.g
  local t = {}
  local function fila(nom)
    local f = { nom = nom, c = {}, k0 = 0 }
    for j = 1, g do f.c[j] = 0 end
    return f
  end
  local function mete(f)
    local hay = f.k0 ~= 0
    for j = 1, g do hay = hay or f.c[j] ~= 0 end
    if hay then t[#t + 1] = f end
  end
  for e = 1, eq.nb do
    local EI, EA = rigideces(C, e)
    local L = eq.geo[e].L
    local mk, nk = unit(C, k, e, "M"), unit(C, k, e, "N")
    if not es_cercha(C, e) then
      local f = fila("B" .. e .. " (M)")
      for j = 1, g do f.c[j] = integral(mk, unit(C, j, e, "M"), 0, L) / EI end
      for _, tr in ipairs(C.est[0].tr[e]) do f.k0 = f.k0 + integral(mk, tr.M, tr.x0, tr.x1) / EI end
      mete(f)
    end
    if cuenta_N(C, e) then
      local f = fila("B" .. e .. " (N)")
      for j = 1, g do f.c[j] = integral(nk, unit(C, j, e, "N"), 0, L) / EA end
      for _, tr in ipairs(C.est[0].tr[e]) do f.k0 = f.k0 + integral(nk, tr.N, tr.x0, tr.x1) / EA end
      mete(f)
    end
    if cuenta_V(C, e) then
      local f = fila("B" .. e .. " (V)")
      local vk, GAs = unit(C, k, e, "V"), C.modelo.barras[e].GAs
      for j = 1, g do f.c[j] = integral(vk, unit(C, j, e, "V"), 0, L) / GAs end
      for _, tr in ipairs(C.est[0].tr[e]) do f.k0 = f.k0 + integral(vk, tr.V, tr.x0, tr.x1) / GAs end
      mete(f)
    end
    local eps, kap = termicas(C, e)
    local f = fila("B" .. e .. " (Δu)")
    f.k0 = integral(nk, { eps }, 0, L)
    mete(f)
    if not es_cercha(C, e) then
      f = fila("B" .. e .. " (Δg)")
      f.k0 = integral(mk, { kap }, 0, L)
      mete(f)
    end
  end
  local propia = C.inc[C.red[k]].col
  for i = 1, eq.nn do
    local ap = C.modelo.nodos[i].apoyo
    for d = 1, 3 do
      local col = eq.colr[i][d]
      if col > 0 then
        local rk = C.est[k].q[col]
        if not ap[APOYO[d]] then
          local f = fila("resorte " .. NOMGDL[d] .. i)
          for j = 1, g do f.c[j] = rk * C.est[j].q[col] / ap[KRES[d]] end
          f.k0 = rk * C.est[0].q[col] / ap[KRES[d]]
          mete(f)
        elseif col ~= propia then
          local f = fila("asent. " .. NOMGDL[d] .. i)
          f.k0 = -rk * (ap[ASENT[d]] or 0)
          mete(f)
        end
      end
    end
  end
  return t
end

---------------------------------------------------------------------- textos
-- Polinomio en x sin ruido y con espacios (para que la linea se pueda partir); nil si es cero.
local function poli(p, L, esc, f)
  local q, nz = {}, false
  for i = 1, #p do
    q[i] = limpio(p[i] * L ^ (i - 1), esc) ~= 0 and p[i] * f or 0
    if q[i] ~= 0 then nz = true end
  end
  if not nz then return nil end
  return (P.tostring_sig(q, "x", 4, false, L):gsub("([%dx])([%+%-])", "%1 %2 "))
end

-- Escala del ruido de un estado unitario (campo M o N).
local function escala_unit(C, k, campo)
  local esc = 1
  for e = 1, C.eq.nb do
    local p, L = unit(C, k, e, campo), C.eq.geo[e].L
    esc = max(esc, abs(P.eval(p, 0)), abs(P.eval(p, L)))
  end
  return esc
end

-- "a·X1 + b·X2 + c" con los terminos que no son ruido
local function lineal(C, k, c, k0, mag0)
  local t = {}
  for j = 1, C.g do
    if abs(c[j]) > 1e-10 * sqrt(C.D[k][k] * C.D[j][j]) then
      t[#t + 1] = par(c[j] / C.u.F) .. "·X" .. j
    end
  end
  if abs(k0) > 1e-10 * mag0 then t[#t + 1] = par(k0) end
  if #t == 0 then return "0" end
  return concat(t, " + ")
end

---------------------------------------------------------------------- capitulos
local function cap_energia(C)
  local B = {}
  if C.mal_term then
    add(B, "mal", "Con \"Solo M\" la matriz δ es singular (alguna redundante no produce flexión). "
      .. "Se usa \"M y N\".")
  end
  H(B, "Energía de deformación")
  local V = C.hayV and not C.sin_V
  Ec(B, "U = Σ∫M²/(2·EI) dx + Σ∫N²/(2·EA) dx + ΣR²/(2·k)" .. (V and " + Σ∫V²/(2·G·As) dx" or ""))
  Pf(B, "R y k son la fuerza y la rigidez de cada resorte.")
  Pf(B, C.solo_m and ("Solo M: en las barras de marco se desprecia N" .. (C.hayV and " y V" or "")
      .. "; las de cercha usan N.")
    or C.sin_V and "M y N: se desprecia el cortante."
    or V and "M, N y V: flexión, axial y cortante."
    or "M y N: se cuentan la flexión y la deformación axial.")
  Pf(B, (V and "M, N y V" or "M y N") .. " dependen de las redundantes:")
  Ec(B, "M(x) = M0(x) + Σ mk(x)·Xk")
  Ec(B, "N(x) = N0(x) + Σ nk(x)·Xk")
  if V then Ec(B, "V(x) = V0(x) + Σ vk·Xk") end
  Pf(B, "Entonces ∂M/∂Xk = mk(x) y ∂N/∂Xk = nk(x)" .. (V and ", ∂V/∂Xk = vk." or "."))
  H(B, "Condición de trabajo mínimo")
  if complementaria(C) then
    Pf(B, "Con temperatura o asentamientos se minimiza la energía complementaria total U*:")
    Ec(B, "U* = U + Σ∫(M·κ + N·α·Δu) dx − ΣR·Δapoyo")
    Ec(B, "κ = −α·Δg/h")
    Pf(B, "Los términos añadidos son lineales en X: la deformación térmica libre y el trabajo "
      .. "de las reacciones en los apoyos que se mueven.")
    Ec(B, "∂U*/∂Xk = 0")
    Pf(B, "Equivale a ∂U/∂Xk (con esos términos) = Δk, el asentamiento del apoyo de Xk.")
  else
    Ec(B, "∂U/∂Xk = Δk = 0")
    Pf(B, "El desplazamiento en cada redundante es nulo.")
  end
  Ec(B, "∂U/∂Xk = Σ∫M·(∂M/∂Xk)/EI dx + Σ∫N·(∂N/∂Xk)/EA dx + ΣR·(∂R/∂Xk)/k"
    .. (V and " + Σ∫V·(∂V/∂Xk)/(G·As) dx" or ""))
  return B
end

local function cap_barra(C, e)
  local eq, u, g = C.eq, C.u, C.g
  local L = eq.geo[e].L
  local B = {}
  local hayM, hayN, hayV = false, false, false
  local mk, nk, vk = {}, {}, {}
  for k = 1, g do
    if not es_cercha(C, e) then
      mk[k] = poli(unit(C, k, e, "M"), L, escala_unit(C, k, "M"), 1)
      hayM = hayM or mk[k] ~= nil
    end
    if cuenta_N(C, e) then
      nk[k] = poli(unit(C, k, e, "N"), L, escala_unit(C, k, "N"), 1)
      hayN = hayN or nk[k] ~= nil
    end
    if cuenta_V(C, e) then
      vk[k] = poli(unit(C, k, e, "V"), L, escala_unit(C, k, "V"), 1)
      hayV = hayV or vk[k] ~= nil
    end
  end
  local tramos = {}
  for t, tr in ipairs(C.est[0].tr[e]) do
    local M0 = not es_cercha(C, e) and poli(tr.M, L, C.escF, u.F) or nil
    local N0 = cuenta_N(C, e) and poli(tr.N, L, C.escF, u.F) or nil
    local V0 = cuenta_V(C, e) and poli(tr.V, L, C.escF, u.F) or nil
    hayM, hayN, hayV = hayM or M0 ~= nil, hayN or N0 ~= nil, hayV or V0 ~= nil
    tramos[t] = { tr.x0, tr.x1, M0, N0, V0 }
  end
  if not hayM and not hayN and not hayV then
    Pf(B, "Sin M ni N que cuenten: no depende de X.")
    return B
  end
  Pf(B, "x en " .. LG.u .. " desde el nodo i; M en " .. u.uM .. " (+ tracciona la cara −y local) y N en "
    .. u.uF .. " (tracción +).")
  if C.solo_m and not cuenta_N(C, e) then Pf(B, "N se desprecia (Solo M).") end

  local function expr(base, coef)
    local s = {}
    if base then s[1] = base end
    for k = 1, g do
      if coef[k] then s[#s + 1] = "(" .. coef[k] .. ")·X" .. k end
    end
    if #s == 0 then return "0" end
    return concat(s, " + ")
  end
  for _, t in ipairs(tramos) do
    H(B, "Tramo de x = " .. num(t[1]) .. " a " .. num(t[2]))
    if hayM then Ec(B, "M(x) = " .. expr(t[3], mk)) end
    if hayN then Ec(B, "N(x) = " .. expr(t[4], nk)) end
    if hayV then Ec(B, "V(x) = " .. expr(t[5], vk)) end
  end
  H(B, "Derivadas")
  local alguna = false
  for k = 1, g do
    if mk[k] then Ec(B, "∂M/∂X" .. k .. " = " .. mk[k]); alguna = true end
    if nk[k] then Ec(B, "∂N/∂X" .. k .. " = " .. nk[k]); alguna = true end
    if vk[k] then Ec(B, "∂V/∂X" .. k .. " = " .. vk[k]); alguna = true end
  end
  if not alguna then Pf(B, "Esta barra no depende de ninguna X.") end
  return B
end

local function cap_deriv(C)
  local g, u = C.g, C.u
  local B = {}
  Pf(B, "Cada término es una integral exacta de polinomios, lineal en X.")
  if g > DET_G then
    Pf(B, "Con g = " .. g .. " se detalla ∂U/∂X1; del resto, solo la ecuación final.")
  end
  for k = 1, g do
    local un = C.inc[C.red[k]].momento and "rad" or LG.u
    local Dk = asentamiento(C, k)
    H(B, "∂U/∂X" .. k .. " (" .. C.inc[C.red[k]].etq .. ")")
    if g <= DET_G or k == 1 then
      local t = aportes(C, k)
      local c, k0, mag = {}, 0, abs(Dk)
      for j = 1, g do c[j] = 0 end
      for _, f in ipairs(t) do
        for j = 1, g do c[j] = c[j] + f.c[j] end
        k0, mag = k0 + f.k0, mag + abs(f.k0)
      end
      for _, f in ipairs(t) do
        local s = lineal(C, k, f.c, f.k0, mag)
        if s ~= "0" then Ec(B, f.nom .. ": " .. s) end
      end
      Ec(B, "Σ: ∂U/∂X" .. k .. " = " .. lineal(C, k, c, k0, mag))
      if Dk ~= 0 then
        Pf(B, "Es igual al asentamiento del apoyo de X" .. k .. ":")
        Ec(B, "Δ" .. k .. " = " .. num(Dk) .. " " .. un)
      end
    end
    Ec(B, "Ec. " .. k .. ": " .. lineal(C, k, C.D[k], C.d0[k], abs(C.d0[k])) .. " = 0")
  end
  Pf(B, "Cada ecuación está en " .. LG.u .. " o rad, con las X en " .. u.uF .. " o " .. u.uM .. ".")
  return B
end

local function cap_sistema(C)
  local B = Fb.cap_compat(C)
  table.insert(B, 1, { t = "p", s = "Las ecuaciones ∂U/∂Xk forman el sistema δ·X = −δ0." })
  return B
end

local function cap_total(C)
  local u, f = C.u, C.u.F
  local total, t = energia(C, C.X)
  local B = {}
  local un = u.uF .. "·" .. LG.u
  local comp = complementaria(C)
  -- ruido: relativo a la suma de las partes
  local mag = abs(t.resortes) + abs(t.termico) + abs(t.asent)
  for _, x in ipairs(t.barras) do mag = mag + x[1] + x[2] + x[3] end
  local function v(x) return num(limpio(x, mag) * f) end
  Pf(B, "Con los valores de X ya resueltos, en " .. un .. ":")
  local V = C.hayV and not C.sin_V
  Ec(B, "U barra = ∫M²/(2·EI) dx + ∫N²/(2·EA) dx" .. (V and " + ∫V²/(2·G·As) dx" or ""))
  local filas, U = {}, t.resortes
  for e, x in ipairs(t.barras) do
    local tot = x[1] + x[2] + x[3]
    if V then filas[e] = { tostring(e), v(x[1]), v(x[2]), v(x[3]), v(tot) }
    else filas[e] = { tostring(e), v(x[1]), v(x[2]), v(tot) } end
    U = U + tot
  end
  if V then Tab(B, { "Barra", "U (M)", "U (N)", "U (V)", "U barra" }, filas)
  else Tab(B, { "Barra", "U (M)", "U (N)", "U barra" }, filas) end
  if t.resortes ~= 0 then Ec(B, "U resortes = " .. v(t.resortes) .. " " .. un) end
  Ec(B, "U = " .. v(U) .. " " .. un)
  if comp then
    H(B, "Energía complementaria total")
    Pf(B, "Es la que se minimiza: a U se le suman los términos lineales en X.")
    Ec(B, "térmicos: Σ∫(M·κ + N·α·Δu) dx = " .. v(t.termico) .. " " .. un)
    Ec(B, "apoyos: −ΣR·Δapoyo = " .. v(t.asent) .. " " .. un)
    Ec(B, "U* = " .. v(total) .. " " .. un)
  end
  return B
end

local function cap_comprob(C)
  local g = C.g
  local B = Fb.cap_comprob(C)
  local comp = complementaria(C)
  local nom = comp and "∂U*/∂X" or "∂U/∂X"
  H(B, "Mínimo de la energía")
  Pf(B, "Se recalcula la energía con Xk + h y Xk − h:")
  local U = comp and "U*" or "U"
  Ec(B, nom .. "k = [" .. U .. "(Xk + h) − " .. U .. "(Xk − h)]/(2·h)")
  for k = 1, g do
    local h = 0.1 * max(abs(C.X[k]), C.escF)
    local X = {}
    for j = 1, g do X[j] = C.X[j] end
    X[k] = C.X[k] + h
    local a = energia(C, X)
    X[k] = C.X[k] - h
    local d = (a - energia(C, X)) / (2 * h)
    local ref = abs(C.d0[k])
    for j = 1, g do ref = ref + abs(C.D[k][j] * C.X[j]) end
    ref = max(ref, C.D[k][k] * C.escF * 1e-3)
    local un = C.inc[C.red[k]].momento and "rad" or LG.u
    local bien = abs(d) <= TOL * ref
    add(B, bien and "ok" or "mal", nom .. k .. " = " .. num(limpio(d, ref)) .. " " .. un
      .. (bien and " (nula)." or " (no es nula)."))
  end
  return B
end

---------------------------------------------------------------------- API
-- Solo arma los titulos; el contexto se calcula al abrir el primer capitulo que lo necesite.
function R.generar(modelo, res, u, op)
  local C
  local function ctx()
    if not C then C = Fb.calcular(modelo, res, u, op) end
    return C
  end
  local caps = {}
  local function cap(titulo, fn, arg)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(ctx(), arg) end }
  end
  caps[1] = { titulo = "Datos", bloques = function()
    return Rig.generar(modelo, res, u).caps[1].bloques()
  end }
  cap("Grado y redundantes", Fb.cap_grado)
  cap("Energía y condición", cap_energia)
  for e, b in ipairs(modelo.barras) do
    cap("Barra " .. e .. " (" .. b.ni .. "-" .. b.nj .. ")", cap_barra, e)
  end
  cap("Derivadas ∂U/∂X", cap_deriv)
  cap("Sistema y solución", cap_sistema)
  cap("Fuerzas y reacciones", Fb.cap_superp)
  cap("Energía total", cap_total)
  cap("Comprobación", cap_comprob)

  local doc = { metodo = R.nombre, caps = caps }
  -- el mismo sistema δ·X = −δ0 del metodo de las fuerzas (boton CAS)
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
