-- metodos/castdef.lua: memoria de Castigliano para deflexiones (fuerza ficticia Q)
-- (contrato: docs/memoria.md §1, §2, §5 y §14). Sin interfaz: devuelve capitulos y bloques.
-- Punto, parte de Q (estado unitario en la primaria) y aportes salen de metodos/punto.lua;
-- M(x) y N(x) reales, de res.
local LG = require("core.largo")
local Pt = require("metodos.punto")
local F = require("metodos.fuerzas")
local Elem = require("core.elemento")
local P = require("core.poly")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"

local Fb = F.base
local num, par, limpio, integral = Fb.num, Fb.par, Fb.limpio, Fb.integral
local add, H, Pf, Ec, Tab = Fb.add, Fb.H, Fb.Pf, Fb.Ec, Fb.Tab
local TOL = Fb.TOL

local abs, max, floor, log10 = math.abs, math.max, math.floor, math.log10
local concat = table.concat

local R = { id = "castdef", nombre = "Castigliano (deflexiones)" }
R.cortante = true
R.opciones = Pt.opciones

local MAX_DET = 8 -- con mas barras solo se detallan las que aportan
local SENTIDO = { { "a la derecha", "a la izquierda" }, { "hacia arriba", "hacia abajo" },
  { "antihorario", "horario" } }
local UNIT = { "en +X (a la derecha)", "en +Y (hacia arriba)", "antihorario" }
local APOYO = { "ux", "uy", "rz" }
local KRES = { "kx", "ky", "kr" }
local ASENT = { "dx", "dy", "drz" }
local REAC = { "rx", "ry", "mz" }
local CARGA = { "fx", "fy", "mz" }
local NOMCARGA = { "Fx", "Fy", "M" }
local NOMR = { "Rx", "Ry", "Mz" }

function R.aplica(modelo, res)
  if not res or not res.d then return false, "Primero hay que poder resolver la estructura." end
  if #Pt.lista(modelo, res) == 0 then
    return false, "No hay ningún grado de libertad libre."
  end
  return true
end

---------------------------------------------------------------------- contexto
local function calcular(modelo, res, u, op)
  local pts, i, solo_m, avisos, sin_V = Pt.elegir(modelo, res, op)
  local C = { modelo = modelo, res = res, u = u, avisos = avisos, pt = pts[i], solo_m = solo_m,
    sin_V = sin_V, hayV = Fb.hay_V(modelo) }
  C.V = Pt.virtual(modelo, res, C.pt)
  C.eq = C.V.eq
  C.tr = Pt.reales(modelo, res)
  C.ap, C.ref = Pt.aportes(modelo, res, C.V, C.pt, solo_m, sin_V)
  local total = 0
  for _, a in ipairs(C.ap) do total = total + a.v end
  if abs(total) <= 1e-10 * C.ref then total = 0 end
  C.total = total
  local giro = C.pt.k == 3
  C.fd, C.ud = giro and 1 or u.D, giro and "rad" or u.uD
  C.simb = giro and "θ" or "δ"
  C.fQ, C.uQ = u.F, giro and u.uM or u.uF
  local esc = 1e-6
  for e = 1, C.eq.nb do
    for a = 1, 6 do esc = max(esc, abs(res.barras[e].fl[a])) end
  end
  C.escF = esc
  local ev = 1
  for _, v in ipairs(C.V.q) do ev = max(ev, abs(v)) end
  C.escV = ev
  C.con = {} -- barras que aportan
  for _, a in ipairs(C.ap) do
    if a.e then C.con[a.e] = true end
  end
  -- ¿temperatura o asentamientos? (entonces la energia es la complementaria U*)
  C.comp = false
  for _, b in ipairs(modelo.barras) do
    for _, q in ipairs(b.cargas or {}) do
      if q.t == "T" then C.comp = true end
    end
  end
  for n = 1, C.eq.nn do
    local ap = modelo.nodos[n].apoyo or {}
    for d = 1, 3 do
      if ap[APOYO[d]] and (ap[ASENT[d]] or 0) ~= 0 then C.comp = true end
    end
  end
  return C
end

local function titulo_barra(C, e)
  local b = C.modelo.barras[e]
  return "Barra " .. e .. " (" .. b.ni .. "-" .. b.nj .. ")"
end

-- ¿Se cuenta N en la energia de la barra?
local function cuenta_N(C, e) return Pt.es_cercha(C.V, e) or not C.solo_m end

local function cuenta_V(C, e) return C.modelo.barras[e].GAs ~= nil and not C.sin_V end

-- Barras que se detallan y aviso de las omitidas.
local function detalladas(B, C)
  local t, fuera = {}, {}
  for e = 1, C.eq.nb do
    if C.eq.nb <= MAX_DET or C.con[e] then t[#t + 1] = e else fuera[#fuera + 1] = tostring(e) end
  end
  if #fuera > 0 then Pf(B, "No aportan y no se detallan las barras: " .. concat(fuera, ", ") .. ".") end
  return t
end

-- Textos m(x) y n(x) (por Q = 1) de una barra.
local function txt_m(C, e) return Pt.poli(C.V.m[e], C.eq.geo[e].L, C.escV, 1) end
local function txt_n(C, e) return Pt.poli({ C.V.n[e] }, C.eq.geo[e].L, C.escV, 1) end
local function txt_v(C, e) return Pt.poli({ C.V.m[e][2] }, C.eq.geo[e].L, C.escV, 1) end

-- "real + (unit)·Q" sin los terminos nulos.
local function con_Q(real, unit)
  if unit == "0" then return real end
  local q = "(" .. unit .. ")·Q"
  if real == "0" then return q end
  return real .. " + " .. q
end

-- Resortes y apoyos que asientan cargados por Q (R y r = ∂R/∂Q en unidades internas).
local function apoyos_Q(C)
  local t = {}
  for n = 1, C.eq.nn do
    local ap = C.modelo.nodos[n].apoyo or {}
    for d = 1, 3 do
      local col = C.eq.colr[n][d]
      local r = col > 0 and C.V.q[col] or 0
      if r ~= 0 and (not ap[APOYO[d]] or (ap[ASENT[d]] or 0) ~= 0) then
        t[#t + 1] = { nodo = n, d = d, r = r, R = C.res.reac[n] and C.res.reac[n][REAC[d]] or 0 }
      end
    end
  end
  return t
end

---------------------------------------------------------------------- 2. teorema y Q
local function cap_teorema(C)
  local pt = C.pt
  local B = {}
  for _, s in ipairs(C.avisos) do add(B, "mal", s) end
  H(B, "Qué se busca")
  Pf(B, "El " .. (pt.k == 3 and "giro θ" or ("desplazamiento " .. Pt.NOMGDL[pt.k])) .. " del nodo "
    .. pt.nodo .. ".")
  H(B, "Teorema de Castigliano")
  Ec(B, C.simb .. " = ∂U/∂Q")
  Pf(B, "La derivada se evalúa con Q = 0.")
  local conV = C.hayV and not C.sin_V
  Ec(B, "U = Σ∫M²/(2·EI) dx + Σ∫N²/(2·EA) dx + ΣR²/(2·k)" .. (conV and " + Σ∫V²/(2·G·As) dx" or ""))
  if C.comp then
    Pf(B, "Con temperatura o asentamientos se deriva la energía complementaria U*:")
    Ec(B, "U* = U + Σ∫(M·κ + N·α·Δu) dx − ΣR·Δapoyo")
    Pf(B, "κ = −α·Δg/h. Δapoyo: asentamiento.")
  end
  Pf(B, C.solo_m and ("Solo M: en las barras de marco se desprecia N" .. (C.hayV and " y V" or "")
      .. "; las de cercha usan N.")
    or C.sin_V and "M y N: se desprecia el cortante."
    or conV and "M, N y V: flexión, axial y cortante."
    or "M y N: se cuentan la flexión y la deformación axial.")
  H(B, "Fuerza ficticia Q")
  Pf(B, "Se agrega " .. (pt.k == 3 and "un momento Q " or "una fuerza Q ") .. UNIT[pt.k]
    .. " en el nodo " .. pt.nodo .. ", en " .. C.uQ .. ". Las cargas reales se mantienen.")
  local carga = C.modelo.nodos[pt.nodo].carga
  local p = carga and carga[CARGA[pt.k]] or 0
  if p ~= 0 then
    Pf(B, "Ahí ya actúa la carga real " .. NOMCARGA[pt.k] .. " = " .. num(p * C.fQ) .. " " .. C.uQ
      .. ". Q se suma a ella.")
    Pf(B, "Derivar respecto a esa P (con el mismo sentido positivo que Q) da lo mismo.")
  end
  if #C.V.red == 0 then
    Pf(B, "La estructura es isostática: la parte de Q sale solo del equilibrio.")
    return B
  end
  H(B, "Hiperestática de grado " .. C.res.clasif.grado)
  Pf(B, "La parte de Q se toma en una primaria isostática: las redundantes X no contribuyen "
    .. "porque " .. (C.comp and "∂U*/∂X = 0." or "∂U/∂X = 0."))
  Pf(B, "Redundantes quitadas para Q:")
  for k, r in ipairs(C.V.red) do Pf(B, k .. ". " .. r.etq) end
  add(B, "ok", "La primaria es estable e isostática.")
  return B
end

---------------------------------------------------------------------- 3. esfuerzos con Q
local function cap_esfuerzos(C)
  local u, eq, res = C.u, C.eq, C.res
  local B = {}
  if res.clasif.grado > 0 then
    Pf(B, "Parte real: la estructura completa, ya resuelta (rigidez). Parte de Q: la primaria.")
  else
    Pf(B, "Parte real: las cargas. Parte de Q: la carga Q sola.")
  end
  H(B, "Reacciones reales (Q = 0)")
  local q = {}
  for i = 1, eq.nn do
    for d = 1, 3 do
      local col = eq.colr[i][d]
      if col > 0 then q[col] = res.reac[i] and res.reac[i][REAC[d]] or 0 end
    end
  end
  Fb.tabla_reac(B, { eq = eq, u = u }, q, u.F, C.escF)
  H(B, "Reacciones por cada unidad de Q")
  Fb.tabla_reac(B, { eq = eq, u = u }, C.V.q, 1, C.escV)
  Pf(B, "Positivas: a la derecha, arriba y antihorario.")
  local ap = apoyos_Q(C)
  if #ap > 0 then
    H(B, "Resortes y asentamientos con Q")
    for _, a in ipairs(ap) do
      Ec(B, NOMR[a.d] .. a.nodo .. " = " .. con_Q(num(limpio(a.R, C.escF) * u.F), num(a.r)))
    end
  end
  Pf(B, "x en " .. LG.u .. " desde el nodo i; M en " .. u.uM .. " (+ tracciona la cara −y local) y N en "
    .. u.uF .. " (tracción +). Q en " .. C.uQ .. ".")
  for _, e in ipairs(detalladas(B, C)) do
    local L = eq.geo[e].L
    H(B, titulo_barra(C, e))
    if C.solo_m and not cuenta_N(C, e) then Pf(B, "N se desprecia (Solo M).") end
    for _, tr in ipairs(C.tr[e]) do
      Pf(B, "Tramo de x = " .. num(tr.x0) .. " a " .. num(tr.x1) .. " " .. LG.u)
      if not Pt.es_cercha(C.V, e) then
        Ec(B, "M(x) = " .. con_Q(Pt.poli(tr.M, L, C.escF, u.F), txt_m(C, e)))
      end
      if cuenta_N(C, e) then
        Ec(B, "N(x) = " .. con_Q(Pt.poli(tr.N, L, C.escF, u.F), txt_n(C, e)))
      end
      if cuenta_V(C, e) then
        Ec(B, "V(x) = " .. con_Q(Pt.poli(tr.V, L, C.escF, u.F), txt_v(C, e)))
      end
    end
  end
  return B
end

---------------------------------------------------------------------- 4. derivadas
local function cap_derivadas(C)
  local B = {}
  Pf(B, "Al derivar respecto a Q queda lo que multiplica a Q.")
  Ec(B, "∂M/∂Q = m(x)")
  Ec(B, "∂N/∂Q = n(x)")
  Pf(B, "x en " .. LG.u .. " desde el nodo i.")
  for _, e in ipairs(detalladas(B, C)) do
    H(B, titulo_barra(C, e))
    if not Pt.es_cercha(C.V, e) then Ec(B, "∂M/∂Q = " .. txt_m(C, e)) end
    if cuenta_N(C, e) then Ec(B, "∂N/∂Q = " .. txt_n(C, e)) else Pf(B, "N se desprecia (Solo M).") end
    if cuenta_V(C, e) then Ec(B, "∂V/∂Q = " .. txt_v(C, e)) end
  end
  local ap = apoyos_Q(C)
  if #ap > 0 then
    H(B, "Resortes y asentamientos")
    for _, a in ipairs(ap) do Ec(B, "∂" .. NOMR[a.d] .. a.nodo .. "/∂Q = " .. num(a.r)) end
  end
  return B
end

---------------------------------------------------------------------- 5. integracion
local function valor(C, a) return num(a.v * C.fd) .. " " .. C.ud end

local function detalle_barra(B, C, a)
  local u, f = C.u, C.u.F
  local M, V = a.tipo == "M", a.tipo == "V"
  local int = M and "∫M·(∂M/∂Q) dx" or V and "∫V·(∂V/∂Q) dx" or "∫N·(∂N/∂Q) dx"
  local rig = M and "EI" or V and "G·As" or "EA"
  Pf(B, M and "Flexión:" or V and "Cortante:" or "Deformación axial:")
  Ec(B, rig .. " = " .. num(a.den * f) .. " " .. u.uF .. (M and "·" .. LG.u .. "²" or ""))
  for _, t in ipairs(a.tramos) do
    Ec(B, int .. " de " .. num(t[1]) .. " a " .. num(t[2]) .. ": " .. num(t[3] * f))
  end
  if #a.tramos > 1 then Ec(B, "Σ" .. int .. " = " .. num(a.num * f)) end
  local s = C.simb .. a.tipo
  Ec(B, s .. " = " .. par(a.num * f) .. "/" .. num(a.den * f))
  Ec(B, s .. " = " .. valor(C, a))
end

local function cap_integracion(C)
  local u, f, eq, V = C.u, C.u.F, C.eq, C.V
  local B = {}
  Pf(B, "Después de derivar se pone Q = 0: M y N son los reales.")
  Ec(B, C.simb .. " = Σ∫M·(∂M/∂Q)/EI dx + Σ∫N·(∂N/∂Q)/EA dx + ...")
  Pf(B, "Integrales exactas de polinomios, por tramo.")
  local por = {}
  for _, a in ipairs(C.ap) do
    if a.e then
      por[a.e] = por[a.e] or {}
      por[a.e][a.tipo] = a
    end
  end
  local cerchas, fuera = {}, {}
  for e = 1, eq.nb do
    local x = por[e] or {}
    if Pt.es_cercha(V, e) then
      cerchas[#cerchas + 1] = e
    elseif x.M or x.N or x.V then
      H(B, titulo_barra(C, e))
      if x.M then detalle_barra(B, C, x.M) end
      if x.N then detalle_barra(B, C, x.N) end
      if x.V then detalle_barra(B, C, x.V) end
      if C.solo_m then Pf(B, "N se desprecia (Solo M).") end
    elseif eq.nb <= MAX_DET then
      H(B, titulo_barra(C, e))
      Pf(B, C.solo_m and "Sin aporte: ∂M/∂Q = 0 o integral nula (N se desprecia)."
        or "Sin aporte: derivadas nulas o integrales nulas.")
    else
      fuera[#fuera + 1] = tostring(e)
    end
  end
  if #fuera > 0 then Pf(B, "Barras de marco sin aporte: " .. concat(fuera, ", ") .. ".") end
  if #cerchas > 0 then
    H(B, "Barras de cercha")
    Pf(B, "∂N/∂Q es constante: aporte = N·(∂N/∂Q)·L/EA.")
    local filas, variable = {}, false
    for _, e in ipairs(cerchas) do
      local L = eq.geo[e].L
      local a = por[e] and por[e].N
      local area, lo, hi = 0, nil, nil
      for _, tr in ipairs(C.tr[e]) do
        area = area + integral(tr.N, { 1 }, tr.x0, tr.x1)
        for _, x in ipairs({ tr.x0, tr.x1 }) do
          local v = P.eval(tr.N, x)
          lo, hi = math.min(lo or v, v), max(hi or v, v)
        end
      end
      variable = variable or hi - lo > 1e-9 * C.escF
      local b = C.modelo.barras[e]
      filas[#filas + 1] = { tostring(e), num(limpio(area / L, C.escF) * f),
        num(limpio(V.n[e], C.escV)), num(L), num(b.E * b.A * f), num(a and a.v * C.fd or 0) }
    end
    Tab(B, { "Barra", "N [" .. u.uF .. "]", "∂N/∂Q", "L [" .. LG.u .. "]", "EA [" .. u.uF .. "]",
      "Aporte [" .. C.ud .. "]" }, filas)
    if variable then
      Pf(B, "Con carga axial repartida o intermedia, N es el valor medio en la barra (∫N dx/L).")
    end
  end
  local tit = false
  for _, a in ipairs(C.ap) do
    if a.tipo == "du" or a.tipo == "dg" then
      if not tit then H(B, "Temperatura"); tit = true end
      local s = C.simb .. (a.tipo == "du" and "Δu" or "Δg")
      if a.tipo == "du" then
        local L = eq.geo[a.e].L
        Pf(B, "Barra " .. a.e .. ", uniforme: (∂N/∂Q)·(α·Δu)·L")
        Ec(B, "α·Δu = " .. num(a.eps))
        Ec(B, s .. " = " .. par(V.n[a.e]) .. "·" .. par(a.eps) .. "·" .. num(L))
      else
        Pf(B, "Barra " .. a.e .. ", gradiente: κ·∫(∂M/∂Q) dx")
        Ec(B, "κ = " .. num(a.kap) .. " 1/" .. LG.u)
        Ec(B, "∫(∂M/∂Q) dx = " .. num(a.num))
        Ec(B, s .. " = " .. par(a.kap) .. "·" .. par(a.num))
      end
      Ec(B, s .. " = " .. valor(C, a))
    end
  end
  tit = false
  for _, a in ipairs(C.ap) do
    if a.tipo == "resorte" then
      if not tit then H(B, "Resortes"); tit = true end
      local giro = a.k == 3
      local uk = giro and (u.uM .. "/rad") or (u.uF .. "/" .. LG.u)
      Pf(B, "Resorte " .. Pt.NOMGDL[a.k] .. " del nodo " .. a.nodo .. ": R·(∂R/∂Q)/k")
      Ec(B, "R = " .. num(a.R * f) .. " " .. (giro and u.uM or u.uF))
      Ec(B, "∂R/∂Q = " .. num(a.r))
      Ec(B, "k = " .. num(a.rigidez * f) .. " " .. uk)
      Ec(B, C.simb .. "k = " .. par(a.R * f) .. "·" .. par(a.r) .. "/" .. num(a.rigidez * f))
      Ec(B, C.simb .. "k = " .. valor(C, a))
    end
  end
  tit = false
  for _, a in ipairs(C.ap) do
    if a.tipo == "asent" then
      if not tit then H(B, "Asentamientos"); tit = true end
      local un = a.k == 3 and "rad" or LG.u
      Pf(B, "Apoyo " .. Pt.NOMGDL[a.k] .. " del nodo " .. a.nodo .. ": −(∂R/∂Q)·Δapoyo")
      Ec(B, "∂R/∂Q = " .. num(a.r))
      Ec(B, "Δapoyo = " .. num(a.D) .. " " .. un)
      Ec(B, C.simb .. "a = −" .. par(a.r) .. "·" .. par(a.D))
      Ec(B, C.simb .. "a = " .. valor(C, a))
    end
  end
  if #C.ap == 0 then Pf(B, "Ningún término aporta.") end
  return B
end

---------------------------------------------------------------------- 6. resultado
local function cap_resultado(C)
  local B = {}
  if #C.ap > 0 then
    Pf(B, "Suma de los aportes:")
    local filas = {}
    for i, a in ipairs(C.ap) do filas[i] = { a.nom, num(a.v * C.fd) } end
    Tab(B, { "Aporte", "Valor [" .. C.ud .. "]" }, filas)
  else
    Pf(B, "Ningún término aporta.")
  end
  Ec(B, C.simb .. " = " .. num(C.total * C.fd) .. " " .. C.ud)
  if C.total == 0 then
    Pf(B, C.pt.etq .. ": es nulo.")
  else
    local pos = C.total > 0
    Pf(B, C.pt.etq .. ": " .. (pos and "positivo, en el mismo sentido" or "negativo, en sentido contrario")
      .. " de Q (" .. SENTIDO[C.pt.k][pos and 1 or 2] .. ").")
  end
  return B
end

---------------------------------------------------------------------- 7. comprobacion
-- U (o U*) con la fuerza Q, en unidades internas.
local function energia(C, Q)
  local eq, V = C.eq, C.V
  local U = 0
  for e, b in ipairs(C.modelo.barras) do
    local Em, Am, Im = Elem.props(b, eq.geo[e].L)
    local eps, kap = 0, 0
    for _, q in ipairs(b.cargas or {}) do
      if q.t == "T" then
        local a, c = Elem.termica(q)
        eps, kap = eps + a, kap + c
      end
    end
    for _, tr in ipairs(C.tr[e]) do
      local N = P.add(tr.N, { Q * V.n[e] })
      if not Pt.es_cercha(V, e) then
        local M = P.add(tr.M, P.scale(V.m[e], Q))
        U = U + integral(M, M, tr.x0, tr.x1) / (2 * Em * Im) + integral(M, { kap }, tr.x0, tr.x1)
      end
      if cuenta_N(C, e) then U = U + integral(N, N, tr.x0, tr.x1) / (2 * Em * Am) end
      if cuenta_V(C, e) then
        local Q_V = P.add(tr.V, { Q * V.m[e][2] })
        U = U + integral(Q_V, Q_V, tr.x0, tr.x1) / (2 * b.GAs)
      end
      U = U + integral(N, { eps }, tr.x0, tr.x1)
    end
  end
  for n = 1, eq.nn do
    local ap = C.modelo.nodos[n].apoyo or {}
    for d = 1, 3 do
      local col = eq.colr[n][d]
      if col > 0 then
        local r = (C.res.reac[n] and C.res.reac[n][REAC[d]] or 0) + Q * V.q[col]
        if not ap[APOYO[d]] then
          U = U + r * r / (2 * ap[KRES[d]])
        else
          U = U - r * (ap[ASENT[d]] or 0)
        end
      end
    end
  end
  return U
end

local function cap_comprob(C)
  local u = C.u
  local d = C.res.d[C.pt.nodo][({ "ux", "uy", "rz" })[C.pt.k]]
  local B = {}
  H(B, "Contra el método de rigidez")
  Ec(B, "rigidez: " .. C.simb .. " = " .. num(limpio(d, C.ref) * C.fd) .. " " .. C.ud)
  Ec(B, "Castigliano: " .. C.simb .. " = " .. num(C.total * C.fd) .. " " .. C.ud)
  local mag = 0
  for _, a in ipairs(C.ap) do mag = mag + abs(a.v) end
  local tol = TOL * max(abs(d), mag, C.ref * 1e-3)
  local dif = abs(C.total - d)
  if C.solo_m or C.sin_V then
    Pf(B, C.solo_m and "Con \"Solo M\" se desprecia la deformación axial de los marcos; rigidez sí la incluye."
      or "Sin V se desprecia el cortante; rigidez sí lo incluye.")
    if dif <= tol then
      Pf(B, "Aquí no cambia el resultado.")
    elseif abs(d) > 1e-9 * C.ref then
      Pf(B, "Diferencia: " .. num(dif * C.fd) .. " " .. C.ud .. " (" .. num(100 * dif / abs(d))
        .. " % del valor de rigidez).")
    else
      Pf(B, "Diferencia: " .. num(dif * C.fd) .. " " .. C.ud .. ".")
    end
  else
    add(B, dif <= tol and "ok" or "mal",
      dif <= tol and "Los dos métodos coinciden." or "Los dos métodos difieren.")
  end

  H(B, "Derivada numérica de la energía")
  local U = C.comp and "U*" or "U"
  Pf(B, "Se calcula " .. U .. " con Q = h y con Q = −h:")
  local hv = 10 ^ floor(log10(max(C.escF * C.fQ, 1e-6))) -- h redondo en la unidad visible
  local h = hv / C.fQ
  local a, b = energia(C, h), energia(C, -h)
  local der = (a - b) / (2 * h)
  local ruido = 1e-11 * (abs(a) + abs(b)) / h
  if abs(der) <= max(ruido, 1e-10 * C.ref) then der = 0 end
  local uU = " " .. u.uF .. "·" .. LG.u
  Ec(B, "h = " .. num(hv) .. " " .. C.uQ)
  Ec(B, U .. "(h) = " .. num(a * u.F) .. uU)
  Ec(B, U .. "(−h) = " .. num(b * u.F) .. uU)
  Ec(B, C.simb .. " = [" .. U .. "(h) − " .. U .. "(−h)]/(2·h)")
  Ec(B, C.simb .. " = " .. num(der * C.fd) .. " " .. C.ud)
  local bien = abs(der - C.total) <= tol + ruido
  add(B, bien and "ok" or "mal", bien and "La derivada numérica coincide."
    or "La derivada numérica difiere.")
  return B
end

---------------------------------------------------------------------- API
-- Solo arma los titulos; el contexto se calcula una vez, al abrir el primer capitulo que lo pida.
function R.generar(modelo, res, u, op)
  local C
  local function ctx()
    if not C then C = calcular(modelo, res, u, op) end
    return C
  end
  local caps = { { titulo = "Datos", bloques = function()
    return Rig.generar(modelo, res, u).caps[1].bloques()
  end } }
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(ctx()) end }
  end
  cap("Teorema y fuerza Q", cap_teorema)
  cap("Esfuerzos con Q", cap_esfuerzos)
  cap("Derivadas", cap_derivadas)
  cap("Integración con Q = 0", cap_integracion)
  cap("Resultado", cap_resultado)
  cap("Comprobación", cap_comprob)
  return { metodo = R.nombre, caps = caps }
end

return R
