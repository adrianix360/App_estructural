-- metodos/virtual.lua: memoria del trabajo virtual (carga unitaria)
-- (contrato: docs/memoria.md §1, §2, §5 y §14). Sin interfaz: devuelve capitulos y bloques.
-- Punto, estado virtual y aportes salen de metodos/punto.lua; M(x) y N(x) reales, de res.
local LG = require("core.largo")
local Pt = require("metodos.punto")
local F = require("metodos.fuerzas")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"

local Fb = F.base
local num, par, limpio = Fb.num, Fb.par, Fb.limpio
local add, H, Pf, Ec, Tab = Fb.add, Fb.H, Fb.Pf, Fb.Ec, Fb.Tab
local TOL = Fb.TOL

local abs, max = math.abs, math.max
local concat = table.concat

local R = { id = "virtual", nombre = "Trabajo virtual" }
R.cortante = true
R.opciones = Pt.opciones

local MAX_DET = 8 -- con mas barras solo se detallan las que aportan
local SENTIDO = { { "a la derecha", "a la izquierda" }, { "hacia arriba", "hacia abajo" },
  { "antihorario", "horario" } }
local UNIT = { "en +X (a la derecha)", "en +Y (hacia arriba)", "antihorario" }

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
  -- presentacion del desplazamiento buscado
  local giro = C.pt.k == 3
  C.fd, C.ud = giro and 1 or u.D, giro and "rad" or u.uD
  C.simb = giro and "θ" or "δ"
  C.uno = "1 " .. (giro and u.uM or u.uF)
  -- escalas del ruido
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
  return C
end

local function titulo_barra(C, e)
  local b = C.modelo.barras[e]
  return "Barra " .. e .. " (" .. b.ni .. "-" .. b.nj .. ")"
end

-- Barras que se detallan y aviso de las omitidas.
local function detalladas(B, C)
  local t, fuera = {}, {}
  for e = 1, C.eq.nb do
    if C.eq.nb <= MAX_DET or C.con[e] then t[#t + 1] = e else fuera[#fuera + 1] = tostring(e) end
  end
  if #fuera > 0 then Pf(B, "No aportan y no se detallan las barras: " .. concat(fuera, ", ") .. ".") end
  return t
end

-- Tabla de reacciones; las reales salen de res.reac, las virtuales de q.
local function reacciones(B, C, q, f, esc)
  Fb.tabla_reac(B, { eq = C.eq, u = C.u }, q, f, esc)
  Pf(B, "Positivas: a la derecha, arriba y antihorario.")
end

---------------------------------------------------------------------- 2. punto
local function cap_punto(C)
  local u, pt = C.u, C.pt
  local B = {}
  for _, s in ipairs(C.avisos) do add(B, "mal", s) end
  H(B, "Qué se busca")
  Pf(B, "El " .. (pt.k == 3 and "giro θ" or ("desplazamiento " .. Pt.NOMGDL[pt.k])) .. " del nodo "
    .. pt.nodo .. ".")
  H(B, "Carga unitaria")
  Pf(B, "Se quitan las cargas y se pone " .. (pt.k == 3 and "un momento de " or "una fuerza de ")
    .. C.uno .. " " .. UNIT[pt.k] .. " en el nodo " .. pt.nodo .. ".")
  local conV = C.hayV and not C.sin_V
  Ec(B, "1·" .. C.simb .. " + Σr·Δapoyo = Σ∫M·m/(EI) dx + Σ∫N·n/(EA) dx + ΣR·r/k + Σ∫(n·α·Δu + m·κ) dx"
    .. (conV and " + Σ∫V·v/(G·As) dx" or ""))
  Pf(B, "M, N, R: reales. m, n, r: por la carga unitaria. Δapoyo: asentamiento. κ = −α·Δg/h.")
  if conV then Pf(B, "V y v: cortante real y virtual (v = dm/dx). As = κ·A.") end
  Pf(B, C.solo_m and ("Solo M: en las barras de marco se desprecia N" .. (C.hayV and " y V" or "")
      .. "; las de cercha usan N.")
    or C.sin_V and "M y N: se desprecia el cortante."
    or conV and "M, N y V: flexión, axial y cortante."
    or "M y N: se cuentan la flexión y la deformación axial.")
  H(B, "Estructura para la carga unitaria")
  if #C.V.red == 0 then
    Pf(B, "La estructura es isostática: m, n y r salen solo del equilibrio.")
    return B
  end
  Pf(B, "Es hiperestática de grado " .. C.res.clasif.grado .. ". La carga unitaria se aplica a una "
    .. "primaria isostática, sin estas redundantes:")
  for k, r in ipairs(C.V.red) do Pf(B, k .. ". " .. r.etq) end
  Pf(B, "Una reacción quitada es un apoyo o resorte que se suelta; un M, una rótula; un N, un corte.")
  add(B, "ok", "La primaria es estable e isostática.")
  H(B, "Por qué vale")
  Pf(B, "Teorema de reducción: M y N reales (de la estructura completa) ya dan deformaciones "
    .. "compatibles. El trabajo virtual admite cualquier m, n en equilibrio con la carga unitaria, "
    .. "también el de una primaria.")
  return B
end

---------------------------------------------------------------------- 3 y 4. esfuerzos
local function cap_reales(C)
  local u, eq, res = C.u, C.eq, C.res
  local B = {}
  if C.res.clasif.grado > 0 then
    Pf(B, "Los reales son los de la estructura completa, ya resuelta (rigidez).")
  else
    Pf(B, "Son los de la estructura con sus cargas.")
  end
  H(B, "Reacciones reales")
  local q = {}
  for i = 1, eq.nn do
    for d = 1, 3 do
      local col = eq.colr[i][d]
      if col > 0 then q[col] = res.reac[i] and res.reac[i][({ "rx", "ry", "mz" })[d]] or 0 end
    end
  end
  reacciones(B, C, q, u.F, C.escF)
  Pf(B, "x en " .. LG.u .. " desde el nodo i; M en " .. u.uM .. " (+ tracciona la cara −y local) y N en "
    .. u.uF .. " (tracción +).")
  for _, e in ipairs(detalladas(B, C)) do
    local L = eq.geo[e].L
    H(B, titulo_barra(C, e))
    for _, tr in ipairs(C.tr[e]) do
      Pf(B, "Tramo de x = " .. num(tr.x0) .. " a " .. num(tr.x1) .. " " .. LG.u)
      if not Pt.es_cercha(C.V, e) then Ec(B, "M(x) = " .. Pt.poli(tr.M, L, C.escF, u.F)) end
      Ec(B, "N(x) = " .. Pt.poli(tr.N, L, C.escF, u.F))
      if C.modelo.barras[e].GAs and not C.sin_V then Ec(B, "V(x) = " .. Pt.poli(tr.V, L, C.escF, u.F)) end
    end
  end
  return B
end

local function cap_virtuales(C)
  local u, eq, V = C.u, C.eq, C.V
  local B = {}
  Pf(B, "Carga de " .. C.uno .. " en " .. C.pt.etq .. (#V.red > 0 and ", sobre la primaria." or "."))
  H(B, "Reacciones virtuales")
  reacciones(B, C, V.q, 1, C.escV)
  Pf(B, "x en " .. LG.u .. " desde el nodo i; m en " .. u.uM .. " y n en " .. u.uF .. ".")
  for _, e in ipairs(detalladas(B, C)) do
    local L = eq.geo[e].L
    H(B, titulo_barra(C, e))
    if not Pt.es_cercha(V, e) then Ec(B, "m(x) = " .. Pt.poli(V.m[e], L, C.escV, 1)) end
    Ec(B, "n(x) = " .. Pt.poli({ V.n[e] }, L, C.escV, 1))
    if C.modelo.barras[e].GAs and not C.sin_V then
      Ec(B, "v(x) = " .. Pt.poli({ V.m[e][2] }, L, C.escV, 1))
    end
  end
  return B
end

---------------------------------------------------------------------- 5. integrales
local function valor(C, a) return num(a.v * C.fd) .. " " .. C.ud end

-- Flexion o axial de una barra de marco.
local function detalle_barra(B, C, a)
  local u, f = C.u, C.u.F
  local M, V = a.tipo == "M", a.tipo == "V"
  local int = M and "∫M·m dx" or V and "∫V·v dx" or "∫N·n dx"
  local rig = M and "EI" or V and "G·As" or "EA"
  Pf(B, M and "Flexión:" or V and "Cortante:" or "Deformación axial:")
  Ec(B, rig .. " = " .. num(a.den * f) .. " " .. u.uF .. (M and "·" .. LG.u .. "²" or ""))
  for _, t in ipairs(a.tramos) do
    Ec(B, int .. " de " .. num(t[1]) .. " a " .. num(t[2]) .. ": " .. num(t[3] * f))
  end
  if #a.tramos > 1 then Ec(B, "Σ" .. int .. " = " .. num(a.num * f)) end
  local s = C.simb .. a.tipo
  Ec(B, s .. " = " .. par(a.num * f) .. "/(1·" .. num(a.den * f) .. ")")
  Ec(B, s .. " = " .. valor(C, a))
end

local function cap_integrales(C)
  local u, f, eq, V = C.u, C.u.F, C.eq, C.V
  local B = {}
  Pf(B, "Integrales exactas de polinomios, por tramo. El 1 que divide es la carga unitaria de "
    .. C.uno .. ".")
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
      Pf(B, C.solo_m and "Sin aporte: m = 0 o la integral es nula (N se desprecia)."
        or "Sin aporte: m y n nulos o integrales nulas.")
    else
      fuera[#fuera + 1] = tostring(e)
    end
  end
  if #fuera > 0 then Pf(B, "Barras de marco sin aporte: " .. concat(fuera, ", ") .. ".") end
  if #cerchas > 0 then
    H(B, "Barras de cercha")
    Pf(B, "n es constante: ∫N·n dx/EA = N·n·L/EA.")
    local filas, variable = {}, false
    for _, e in ipairs(cerchas) do
      local L = eq.geo[e].L
      local a = por[e] and por[e].N
      local area, lo, hi = 0, nil, nil
      for _, tr in ipairs(C.tr[e]) do
        area = area + Fb.integral(tr.N, { 1 }, tr.x0, tr.x1)
        for _, x in ipairs({ tr.x0, tr.x1 }) do
          local v, p = 0, 1
          for i = 1, #tr.N do v = v + tr.N[i] * p; p = p * x end
          lo, hi = math.min(lo or v, v), max(hi or v, v)
        end
      end
      variable = variable or hi - lo > 1e-9 * C.escF
      local b = C.modelo.barras[e]
      filas[#filas + 1] = { tostring(e), num(limpio(area / L, C.escF) * f),
        num(limpio(V.n[e], C.escV)), num(L), num(b.E * b.A * f), num(a and a.v * C.fd or 0) }
    end
    Tab(B, { "Barra", "N [" .. u.uF .. "]", "n [" .. u.uF .. "]", "L [m]", "EA [" .. u.uF .. "]",
      "N·n·L/EA [" .. C.ud .. "]" }, filas)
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
        Pf(B, "Barra " .. a.e .. ", uniforme: n·(α·Δu)·L")
        Ec(B, "α·Δu = " .. num(a.eps))
        Ec(B, s .. " = " .. par(V.n[a.e]) .. "·" .. par(a.eps) .. "·" .. num(L) .. "/1")
      else
        Pf(B, "Barra " .. a.e .. ", gradiente: κ·∫m dx")
        Ec(B, "κ = " .. num(a.kap) .. " 1/" .. LG.u)
        Ec(B, "∫m dx = " .. num(a.num))
        Ec(B, s .. " = " .. par(a.kap) .. "·" .. par(a.num) .. "/1")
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
      Pf(B, "Resorte " .. Pt.NOMGDL[a.k] .. " del nodo " .. a.nodo .. ": R·r/k")
      Ec(B, "R = " .. num(a.R * f) .. " " .. (giro and u.uM or u.uF))
      Ec(B, "r = " .. num(a.r))
      Ec(B, "k = " .. num(a.rigidez * f) .. " " .. uk)
      Ec(B, C.simb .. "k = " .. par(a.R * f) .. "·" .. par(a.r) .. "/(1·" .. num(a.rigidez * f) .. ")")
      Ec(B, C.simb .. "k = " .. valor(C, a))
    end
  end
  tit = false
  for _, a in ipairs(C.ap) do
    if a.tipo == "asent" then
      if not tit then H(B, "Asentamientos"); tit = true end
      local un = a.k == 3 and "rad" or LG.u
      Pf(B, "Apoyo " .. Pt.NOMGDL[a.k] .. " del nodo " .. a.nodo .. ": −r·Δapoyo")
      Ec(B, "r = " .. num(a.r))
      Ec(B, "Δapoyo = " .. num(a.D) .. " " .. un)
      Ec(B, C.simb .. "a = −" .. par(a.r) .. "·" .. par(a.D) .. "/1")
      Ec(B, C.simb .. "a = " .. valor(C, a))
    end
  end
  if #C.ap == 0 then Pf(B, "Ningún término aporta.") end
  return B
end

---------------------------------------------------------------------- 6 y 7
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
  local v = C.total * C.fd
  Ec(B, C.simb .. " = " .. num(v) .. " " .. C.ud)
  if C.total == 0 then
    Pf(B, C.pt.etq .. ": es nulo.")
  else
    local pos = C.total > 0
    Pf(B, C.pt.etq .. ": " .. (pos and "positivo, en el mismo sentido" or "negativo, en sentido contrario")
      .. " de la carga unitaria (" .. SENTIDO[C.pt.k][pos and 1 or 2] .. ").")
  end
  return B
end

local function cap_comprob(C)
  local d = C.res.d[C.pt.nodo][({ "ux", "uy", "rz" })[C.pt.k]]
  local B = {}
  H(B, "Contra el método de rigidez")
  Ec(B, "rigidez: " .. C.simb .. " = " .. num(limpio(d, C.ref) * C.fd) .. " " .. C.ud)
  Ec(B, "trabajo virtual: " .. C.simb .. " = " .. num(C.total * C.fd) .. " " .. C.ud)
  local mag = 0
  for _, a in ipairs(C.ap) do mag = mag + abs(a.v) end
  local dif = abs(C.total - d)
  local bien = dif <= TOL * max(abs(d), mag, C.ref * 1e-3)
  if C.solo_m or C.sin_V then
    Pf(B, C.solo_m and "Con \"Solo M\" se desprecia la deformación axial de los marcos; rigidez sí la incluye."
      or "Sin V se desprecia el cortante; rigidez sí lo incluye.")
    if bien then
      Pf(B, "Aquí no cambia el resultado.")
    elseif abs(d) > 1e-9 * C.ref then
      Pf(B, "Diferencia: " .. num(dif * C.fd) .. " " .. C.ud .. " (" .. num(100 * dif / abs(d))
        .. " % del valor de rigidez).")
    else
      Pf(B, "Diferencia: " .. num(dif * C.fd) .. " " .. C.ud .. ".")
    end
  else
    add(B, bien and "ok" or "mal", bien and "Los dos métodos coinciden." or "Los dos métodos difieren.")
  end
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
  cap("Punto y carga unitaria", cap_punto)
  cap("Esfuerzos reales", cap_reales)
  cap("Esfuerzos virtuales", cap_virtuales)
  cap("Integrales", cap_integrales)
  cap("Resultado", cap_resultado)
  cap("Comprobación", cap_comprob)
  return { metodo = R.nombre, caps = caps }
end

return R
