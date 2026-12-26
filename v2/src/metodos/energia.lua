-- metodos/energia.lua: memoria de la energia de deformacion y del teorema de Clapeyron
-- (contrato: docs/memoria.md §1, §2 y §14). Sin interfaz: devuelve capitulos y bloques.
-- M(x), N(x) y la deformada salen de res; el modelo no se vuelve a resolver.
--
-- Trabajo externo en su forma general (trabajos virtuales con el estado real como virtual):
--   ΣP·δ + ΣR·Δapoyo = ∫(N·u' + M·v'') dx + ΣR²/k (resortes), con u' = N/EA + α·Δu y v'' = M/EI + κ,
-- de donde  U = ½ΣP·δ + ½ΣR·Δapoyo − ½∫(N·α·Δu + M·κ) dx.
local LG = require("core.largo")
local S = require("core.solver")
local Elem = require("core.elemento")
local P = require("core.poly")
local F = require("metodos.fuerzas")
local Pt = require("metodos.punto")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"

local Fb = F.base
local num, par, limpio, integral = Fb.num, Fb.par, Fb.limpio, Fb.integral
local add, H, Pf, Ec, Tab = Fb.add, Fb.H, Fb.Pf, Fb.Ec, Fb.Tab
local TOL = Fb.TOL

local abs, max = math.abs, math.max

local R = { id = "energia", nombre = "Energía de deformación" }
R.cortante = true

local MAX_DET = 8 -- con mas barras solo se detalla la de mayor energia
local CAMPO = { "ux", "uy", "rz" }
local CARGA = { "fx", "fy", "mz" }
local REAC = { "rx", "ry", "mz" }
local KRES = { "kx", "ky", "kr" }
local ASENT = { "dx", "dy", "drz" }

function R.aplica(modelo, res)
  if not res or not res.d then return false, "Primero hay que poder resolver la estructura." end
  return true
end

---------------------------------------------------------------------- contexto
local function deformaciones(b)
  local eps, kap, hay = 0, 0, false
  for _, q in ipairs(b.cargas or {}) do
    if q.t == "T" then
      local e, k = Elem.termica(q)
      eps, kap, hay = eps + e, kap + k, true
    end
  end
  return eps, kap, hay
end

-- Energia de cada barra: integrales exactas de M² y N² por tramo.
local function barras(C)
  local t = {}
  for e, b in ipairs(C.modelo.barras) do
    local g = C.eq.geo[e]
    local Em, Am, Im = Elem.props(b, g.L)
    local x = { L = g.L, EI = Em * Im, EA = Em * Am, GAs = b.GAs, tramos = {}, iM = 0, iN = 0, iV = 0 }
    local lo, hi, area, hayM = nil, nil, 0, false
    for _, tr in ipairs(C.tr[e]) do
      local a = { x0 = tr.x0, x1 = tr.x1, M = tr.M, N = tr.N,
        iM = integral(tr.M, tr.M, tr.x0, tr.x1), iN = integral(tr.N, tr.N, tr.x0, tr.x1) }
      x.tramos[#x.tramos + 1] = a
      x.iM, x.iN = x.iM + a.iM, x.iN + a.iN
      if b.GAs then
        a.V, a.iV = tr.V, integral(tr.V, tr.V, tr.x0, tr.x1)
        x.iV = x.iV + a.iV
      end
      area = area + integral(tr.N, { 1 }, tr.x0, tr.x1)
      for _, s in ipairs({ 0, 0.5, 1 }) do
        local p = tr.x0 + s * (tr.x1 - tr.x0)
        local n = P.eval(tr.N, p)
        lo, hi = math.min(lo or n, n), max(hi or n, n)
        if abs(P.eval(tr.M, p)) > 1e-9 * C.escF * max(1, g.L) then hayM = true end
      end
    end
    x.hayM = hayM
    x.Nm = limpio(area / g.L, C.escF)
    x.hayN = max(abs(lo), abs(hi)) > 1e-9 * C.escF
    x.cte = hi - lo <= 1e-9 * C.escF
    x.UM = hayM and x.iM / (2 * x.EI) or 0
    x.UN = x.hayN and x.iN / (2 * x.EA) or 0
    x.hayV = b.GAs ~= nil and x.iV > 1e-18 * C.escF ^ 2 * g.L
    x.UV = x.hayV and x.iV / (2 * b.GAs) or 0
    x.U = x.UM + x.UN + x.UV
    x.tabla = g.ri and g.rj and not hayM and not x.hayV and x.cte -- cercha: N²·L/(2·EA)
    t[e] = x
  end
  return t
end

local function resortes(C)
  local t = {}
  for i, n in ipairs(C.modelo.nodos) do
    local ap = n.apoyo or {}
    for d = 1, 3 do
      if not ap[CAMPO[d]] and (ap[KRES[d]] or 0) > 0 then
        local r = C.res.reac[i] and C.res.reac[i][REAC[d]] or 0
        r = limpio(r, C.escF)
        t[#t + 1] = { nodo = i, k = d, R = r, rig = ap[KRES[d]], U = r * r / (2 * ap[KRES[d]]) }
      end
    end
  end
  return t
end

-- Aportes al trabajo externo (unidades internas): { grupo, nom, formula, v, sust }
-- v ya lleva el ½; sust es la sustitucion con los numeros visibles.
local function trabajo(C)
  local t = {}
  local function mete(grupo, nom, formula, v, sust)
    t[#t + 1] = { grupo = grupo, nom = nom, formula = formula, v = v, sust = sust }
  end
  local f = C.u.F
  local function medio(x, y) return "0.5·" .. par(x * f) .. "·" .. par(y) end

  for i, n in ipairs(C.modelo.nodos) do
    local c = n.carga or {}
    for d = 1, 3 do
      local p = c[CARGA[d]] or 0
      if p ~= 0 then
        local x = limpio(C.res.d[i][CAMPO[d]] or 0, C.escD)
        mete("nodo", "N" .. i .. " " .. ({ "Fx·u", "Fy·v", "M·θ" })[d],
          d == 3 and "½·M·θ" or "½·P·δ", 0.5 * p * x, medio(p, x))
      end
    end
  end

  for e, b in ipairs(C.modelo.barras) do
    local g = C.eq.geo[e]
    local rb = C.tr[e]
    local function en(a) -- tramo que contiene a
      for _, tr in ipairs(rb) do if a < tr.x1 then return tr end end
      return rb[#rb]
    end
    for k, q in ipairs(b.cargas or {}) do
      local nom = "B" .. e .. " c" .. k
      local a = math.min(max(q.a or 0, 0), g.L)
      if q.t == "P" then
        local kx, ky = Elem.comp_local(q.dir, g.c, g.s)
        for _, c in ipairs({ { kx, "u", "axial" }, { ky, "y", "transv." } }) do
          local p = (q.p or 0) * c[1]
          if abs(c[1]) > 1e-12 and p ~= 0 then
            local d = limpio(P.eval(en(a)[c[2]], a), C.escD)
            mete("barra", nom .. " P " .. c[3], "½·P·" .. (c[2] == "u" and "u" or "v")
              .. " en x = " .. num(a) .. " " .. LG.u, 0.5 * p * d, medio(p, d))
          end
        end
      elseif q.t == "M" then
        local m = q.m or 0
        if m ~= 0 then
          local th = limpio(P.eval(en(a).th, a), C.escD)
          mete("barra", nom .. " M·θ", "½·M·θ en x = " .. num(a) .. " " .. LG.u, 0.5 * m * th, medio(m, th))
        end
      elseif q.t == "m" then
        local bb = math.min(max(q.b or g.L, 0), g.L)
        local m, s = q.m or 0, 0
        for _, tr in ipairs(rb) do
          local x0, x1 = max(tr.x0, a), math.min(tr.x1, bb)
          if x1 > x0 then s = s + integral({ m }, tr.th, x0, x1) end
        end
        s = limpio(s, C.escD * abs(m) * (bb - a))
        if m ~= 0 then
          mete("barra", nom .. " m·θ", "½∫m·θ dx de " .. num(a) .. " a " .. num(bb) .. " " .. LG.u, 0.5 * s,
            "0.5·" .. par(s * f))
        end
      elseif q.t == "w" then
        local bb = math.min(max(q.b or g.L, 0), g.L)
        local l = bb - a
        if l > 1e-12 then
          local kx, ky = Elem.comp_local(q.dir, g.c, g.s)
          local w1, w2 = q.w1 or 0, q.w2 or q.w1 or 0
          for _, c in ipairs({ { kx, "u", "u", "axial" }, { ky, "y", "v", "transv." } }) do
            local c1, c2 = w1 * c[1], w2 * c[1]
            if abs(c[1]) > 1e-12 and (c1 ~= 0 or c2 ~= 0) then
              local m = (c2 - c1) / l
              local w = { c1 - m * a, m }
              local s = 0
              for _, tr in ipairs(rb) do
                local x0, x1 = max(tr.x0, a), math.min(tr.x1, bb)
                if x1 > x0 then s = s + integral(w, tr[c[2]], x0, x1) end
              end
              s = limpio(s, C.escD * max(abs(c1), abs(c2)) * l)
              mete("barra", nom .. " w " .. c[4], "½∫w·" .. c[3] .. " dx de " .. num(a) .. " a "
                .. num(bb) .. " " .. LG.u, 0.5 * s, "0.5·" .. par(s * f))
            end
          end
        end
      end
    end
  end

  for i, n in ipairs(C.modelo.nodos) do
    local ap = n.apoyo or {}
    for d = 1, 3 do
      local D = ap[CAMPO[d]] and ap[ASENT[d]] or 0
      if D ~= 0 then
        local r = limpio(C.res.reac[i] and C.res.reac[i][REAC[d]] or 0, C.escF)
        mete("asent", "asent. " .. Pt.NOMGDL[d] .. i, "½·R·Δapoyo", 0.5 * r * D, medio(r, D))
      end
    end
  end

  for e, b in ipairs(C.modelo.barras) do
    local eps, kap = deformaciones(b)
    local L = C.eq.geo[e].L
    for _, c in ipairs({ { eps, "N", "−½∫N·α·Δu dx", "α·Δu", "Δu" },
        { kap, "M", "−½∫M·κ dx", "κ", "Δg" } }) do
      if c[1] ~= 0 then
        local s = 0
        for _, tr in ipairs(C.tr[e]) do s = s + integral(tr[c[2]], { 1 }, tr.x0, tr.x1) end
        s = limpio(s, C.escF * L)
        mete("temp", "B" .. e .. " (" .. c[5] .. ")", c[3], -0.5 * c[1] * s,
          "−0.5·" .. par(c[1]) .. "·" .. par(s * f))
      end
    end
  end
  return t
end

local function calcular(modelo, res, u)
  local C = { modelo = modelo, res = res, u = u, eq = assert(S.equilibrio(modelo)) }
  C.tr = Pt.reales(modelo, res)
  local escF, escD = 1e-6, 0
  for e = 1, C.eq.nb do
    for a = 1, 6 do escF = max(escF, abs(res.barras[e].fl[a])) end
    -- las fuerzas termicas tambien fijan la escala del redondeo (dilatacion libre: N = 0)
    local bar = modelo.barras[e]
    local Em, Am, Im = Elem.props(bar, C.eq.geo[e].L)
    local eps, kap = deformaciones(bar)
    escF = max(escF, abs(Em * Am * eps), abs(Em * Im * kap))
  end
  for _, d in ipairs(res.d) do escD = max(escD, abs(d.ux), abs(d.uy), abs(d.rz or 0)) end
  C.escF, C.escD = escF, max(escD, 1e-9)

  C.barras = barras(C)
  C.res_k = resortes(C)
  C.W = trabajo(C)

  -- energia de referencia: por debajo de 1e-20 veces esto, todo es ruido de redondeo
  local ref = 0
  for e, b in ipairs(modelo.barras) do
    local x = C.barras[e]
    local eps, kap, hay = deformaciones(b)
    if hay then C.temp = true end
    ref = ref + x.EA / x.L * C.escD ^ 2 + x.EA * x.L * eps ^ 2 + x.EI * x.L * kap ^ 2
    if x.GAs then C.hayV = true end
  end
  for _, n in ipairs(modelo.nodos) do
    local ap = n.apoyo or {}
    for d = 1, 3 do
      if ap[CAMPO[d]] and (ap[ASENT[d]] or 0) ~= 0 then C.asent = true end
    end
  end
  C.piso = 1e-20 * ref

  local U, Ur, W, mag = 0, 0, 0, 0
  for _, x in ipairs(C.barras) do U = U + x.U end
  for _, r in ipairs(C.res_k) do Ur = Ur + r.U end
  for _, a in ipairs(C.W) do W, mag = W + a.v, mag + abs(a.v) end
  C.Ub, C.Ur, C.U = U, Ur, U + Ur
  C.total_W = W
  C.mag = max(mag, C.U)
  return C
end

-- valor en la unidad visible, sin ruido
local function en(C, v)
  if abs(v) <= max(C.piso, 1e-14 * C.mag) then return 0 end
  return v * C.u.F
end
local function unidad(C) return C.u.uF .. "·" .. LG.u end

local function titulo_barra(C, e)
  local b = C.modelo.barras[e]
  return "Barra " .. e .. " (" .. b.ni .. "-" .. b.nj .. ")"
end

---------------------------------------------------------------------- 2. formulas
local function cap_formulas(C)
  local B = {}
  H(B, "Energía de deformación")
  Ec(B, "U = Σ∫M²/(2·EI) dx + Σ∫N²/(2·EA) dx + ΣR²/(2·k)" .. (C.hayV and " + Σ∫V²/(2·G·As) dx" or ""))
  Pf(B, "M: momento; N: axial; R: fuerza o momento del resorte; k: su rigidez.")
  if C.hayV then Pf(B, "V: cortante; As = κ·A, área de cortante.") end
  Pf(B, "Si N es constante en la barra:")
  Ec(B, "U(N) = N²·L/(2·EA)")
  Pf(B, C.hayV and "Con cortante (Timoshenko)." or "Se desprecia la energía de cortante (Euler-Bernoulli).")
  H(B, "Teorema de Clapeyron")
  Pf(B, "Con material lineal y cargas que crecen poco a poco, el trabajo externo W se guarda como U:")
  Ec(B, "W = ½ΣP·δ + ½ΣM·θ + ½∫w·q dx")
  Pf(B, "q es u (carga axial) o v (transversal). Los apoyos fijos no trabajan.")
  if C.temp or C.asent then
    Pf(B, "Aquí hay " .. (C.temp and "temperatura" or "")
      .. ((C.temp and C.asent) and " y " or "") .. (C.asent and "asentamientos" or "")
      .. ": Clapeyron no vale tal cual. Se usa su forma general (ver Trabajo externo).")
  end
  return B
end

---------------------------------------------------------------------- 3. por barra
local function detalle(B, C, e)
  local x, f = C.barras[e], C.u.F
  H(B, titulo_barra(C, e))
  Ec(B, "L = " .. num(x.L) .. " " .. LG.u)
  if not x.hayM and not x.hayN and not x.hayV then
    Pf(B, "Sin M ni N: no almacena energía.")
    return
  end
  for _, t in ipairs(x.tramos) do
    Pf(B, "Tramo de x = " .. num(t.x0) .. " a " .. num(t.x1) .. " " .. LG.u)
    if x.hayM then
      Ec(B, "M(x) = " .. Pt.poli(t.M, x.L, C.escF, f))
      Ec(B, "∫M² dx = " .. num(limpio(t.iM, x.iM) * f * f))
    end
    if x.hayN then
      Ec(B, "N(x) = " .. Pt.poli(t.N, x.L, C.escF, f))
      if not x.cte then Ec(B, "∫N² dx = " .. num(limpio(t.iN, x.iN) * f * f)) end
    end
  end
  if x.hayM then
    Pf(B, "Flexión:")
    if #x.tramos > 1 then Ec(B, "Σ∫M² dx = " .. num(x.iM * f * f)) end
    Ec(B, "EI = " .. num(x.EI * f) .. " " .. C.u.uF .. "·" .. LG.u .. "²")
    Ec(B, "U(M) = " .. num(x.iM * f * f) .. "/(2·" .. num(x.EI * f) .. ")")
    Ec(B, "U(M) = " .. num(en(C, x.UM)) .. " " .. unidad(C))
  else
    Pf(B, "M = 0 en toda la barra.")
  end
  if x.hayN then
    Pf(B, "Axial:")
    Ec(B, "EA = " .. num(x.EA * f) .. " " .. C.u.uF)
    if x.cte then
      Ec(B, "U(N) = " .. par(x.Nm * f) .. "²·" .. num(x.L) .. "/(2·" .. num(x.EA * f) .. ")")
    else
      if #x.tramos > 1 then Ec(B, "Σ∫N² dx = " .. num(x.iN * f * f)) end
      Ec(B, "U(N) = " .. num(x.iN * f * f) .. "/(2·" .. num(x.EA * f) .. ")")
    end
    Ec(B, "U(N) = " .. num(en(C, x.UN)) .. " " .. unidad(C))
  else
    Pf(B, "N = 0 en toda la barra.")
  end
  if x.hayV then
    Pf(B, "Cortante:")
    for _, t in ipairs(x.tramos) do
      Ec(B, "V(x) = " .. Pt.poli(t.V, x.L, C.escF, f))
      Ec(B, "∫V² dx de " .. num(t.x0) .. " a " .. num(t.x1) .. ": " .. num(limpio(t.iV, x.iV) * f * f))
    end
    if #x.tramos > 1 then Ec(B, "Σ∫V² dx = " .. num(x.iV * f * f)) end
    Ec(B, "G·As = " .. num(x.GAs * f) .. " " .. C.u.uF)
    Ec(B, "U(V) = " .. num(x.iV * f * f) .. "/(2·" .. num(x.GAs * f) .. ")")
    Ec(B, "U(V) = " .. num(en(C, x.UV)) .. " " .. unidad(C))
  end
end

local function tabla_cerchas(B, C, lista)
  if #lista == 0 then return end
  local f = C.u.F
  H(B, "Barras de cercha")
  Pf(B, "N constante y M = 0:")
  Ec(B, "U = N²·L/(2·EA)")
  local filas = {}
  for i, e in ipairs(lista) do
    local x = C.barras[e]
    filas[i] = { tostring(e), num(x.Nm * f), num(x.L), num(x.EA * f), num(en(C, x.U)) }
  end
  Tab(B, { "Barra", "N [" .. C.u.uF .. "]", "L [" .. LG.u .. "]", "EA [" .. C.u.uF .. "]",
    "U [" .. unidad(C) .. "]" }, filas)
end

local function cap_barras(C)
  local B = {}
  local f = C.u.F
  Pf(B, "x en " .. LG.u .. " desde el nodo i; M en " .. C.u.uM .. " y N en " .. C.u.uF
    .. " (tracción +). Integrales exactas.")
  local cerchas, otras = {}, {}
  for e, x in ipairs(C.barras) do
    local t = x.tabla and cerchas or otras
    t[#t + 1] = e
  end
  if C.eq.nb <= MAX_DET then
    for _, e in ipairs(otras) do detalle(B, C, e) end
    tabla_cerchas(B, C, cerchas)
    return B
  end
  tabla_cerchas(B, C, cerchas)
  if #otras > 0 then
    H(B, "Otras barras")
    local filas = {}
    for i, e in ipairs(otras) do
      local x = C.barras[e]
      filas[i] = { tostring(e), num(x.hayM and x.iM * f * f or 0), num(en(C, x.UM)),
        num(en(C, x.UN)), C.hayV and num(en(C, x.UV)) or nil }
    end
    Tab(B, { "Barra", "∫M² dx", "U(M)", "U(N)", C.hayV and "U(V)" or nil }, filas)
  end
  local may = 1
  for e, x in ipairs(C.barras) do
    if x.U > C.barras[may].U * (1 + 1e-9) then may = e end
  end
  Pf(B, "Con más de " .. MAX_DET .. " barras se detalla solo la de mayor energía.")
  detalle(B, C, may)
  return B
end

---------------------------------------------------------------------- 4. resumen
local function cap_resumen(C)
  local B = {}
  Pf(B, "Energías en " .. unidad(C) .. ".")
  local total = en(C, C.U)
  local function pct(v)
    if total == 0 then return "0" end
    return string.format("%.1f", 100 * en(C, v) / total)
  end
  local filas = {}
  for e, x in ipairs(C.barras) do
    if C.hayV then
      filas[e] = { tostring(e), num(en(C, x.UM)), num(en(C, x.UN)), num(en(C, x.UV)), num(en(C, x.U)),
        pct(x.U) }
    else
      filas[e] = { tostring(e), num(en(C, x.UM)), num(en(C, x.UN)), num(en(C, x.U)), pct(x.U) }
    end
  end
  if C.hayV then Tab(B, { "Barra", "U(M)", "U(N)", "U(V)", "Total", "%" }, filas)
  else Tab(B, { "Barra", "U(M)", "U(N)", "Total", "% del total" }, filas) end
  Ec(B, "U barras = " .. num(en(C, C.Ub)) .. " " .. unidad(C))
  if #C.res_k > 0 then
    H(B, "Resortes")
    local f = C.u.F
    for _, r in ipairs(C.res_k) do
      local giro = r.k == 3
      Pf(B, "Resorte " .. Pt.NOMGDL[r.k] .. " del nodo " .. r.nodo .. ": R²/(2·k)")
      Ec(B, "R = " .. num(r.R * f) .. " " .. (giro and C.u.uM or C.u.uF))
      Ec(B, "k = " .. num(r.rig * f) .. " " .. (giro and (C.u.uM .. "/rad") or (C.u.uF .. "/" .. LG.u)))
      Ec(B, "U = " .. par(r.R * f) .. "²/(2·" .. num(r.rig * f) .. ")")
      Ec(B, "U = " .. num(en(C, r.U)) .. " " .. unidad(C))
    end
    Ec(B, "U resortes = " .. num(en(C, C.Ur)) .. " " .. unidad(C) .. " (" .. pct(C.Ur) .. " %)")
  end
  H(B, "Energía total")
  Ec(B, "U = " .. num(total) .. " " .. unidad(C))
  return B
end

---------------------------------------------------------------------- 5. trabajo externo
local function cap_trabajo(C)
  local B = {}
  if C.temp or C.asent then
    Pf(B, "Clapeyron no vale tal cual. Con los trabajos virtuales, usando como virtual el propio "
      .. "estado real, queda:")
    Ec(B, "U = ½ΣP·δ" .. (C.asent and " + ½ΣR·Δapoyo" or "")
      .. (C.temp and " − ½∫(N·α·Δu + M·κ) dx" or ""))
    if C.asent then Pf(B, "R·Δapoyo: trabajo de la reacción en el apoyo que se mueve.") end
    if C.temp then
      Pf(B, "La barra se deforma por N, M y temperatura; solo N y M guardan energía. κ = −α·Δg/h.")
    end
    Pf(B, "W es el lado derecho.")
  else
    Pf(B, "W es el trabajo de las cargas; cada una crece de 0 a su valor, de ahí el ½.")
  end
  Pf(B, "Fuerzas en " .. C.u.uF .. ", momentos en " .. C.u.uM .. ", desplazamientos en " .. LG.u .. " y giros "
    .. "en rad. u y v son ejes locales de la barra. Signo + si van en el mismo sentido.")
  local grupos = { { "nodo", "Cargas en nodos" }, { "barra", "Cargas en barras" },
    { "asent", "Asentamientos" }, { "temp", "Temperatura" } }
  for _, g in ipairs(grupos) do
    local tit = false
    for _, a in ipairs(C.W) do
      if a.grupo == g[1] then
        if not tit then H(B, g[2]); tit = true end
        Pf(B, a.nom .. ": " .. a.formula)
        Ec(B, "W = " .. a.sust)
        Ec(B, "W = " .. num(en(C, a.v)) .. " " .. unidad(C))
      end
    end
  end
  H(B, "Suma")
  if #C.W == 0 then
    Pf(B, "No hay cargas que hagan trabajo.")
  else
    local filas = {}
    for i, a in ipairs(C.W) do filas[i] = { a.nom, num(en(C, a.v)) } end
    Tab(B, { "Aporte", "W [" .. unidad(C) .. "]" }, filas)
  end
  Ec(B, "W = " .. num(en(C, C.total_W)) .. " " .. unidad(C))
  return B
end

---------------------------------------------------------------------- 6. comprobacion
local function cap_comprob(C)
  local B = {}
  H(B, "Energía y trabajo")
  Ec(B, "U = " .. num(en(C, C.U)) .. " " .. unidad(C))
  Ec(B, "W = " .. num(en(C, C.total_W)) .. " " .. unidad(C))
  local bien = abs(C.U - C.total_W) <= TOL * C.mag + C.piso
  add(B, bien and "ok" or "mal", bien and "U = W: se cumple." or "U y W difieren.")
  if C.U <= C.piso then
    Pf(B, "La estructura no almacena energía: se mueve o dilata libremente, o no tiene cargas.")
  end
  return B
end

---------------------------------------------------------------------- API
-- Solo arma los titulos; el contexto se calcula una vez, al abrir el primer capitulo que lo pida.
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
  cap("Fórmulas", cap_formulas)
  cap("Energía por barra", cap_barras)
  cap("Resumen", cap_resumen)
  cap("Trabajo externo", cap_trabajo)
  cap("Comprobación", cap_comprob)
  return { metodo = R.nombre, caps = caps }
end

return R
