-- metodos/voladizo.lua: metodo del voladizo para carga horizontal en porticos (docs/memoria.md §19 y
-- §21). Base: metodos/portico.lua. res solo sirve para la comparacion informativa.
-- En cada piso N = λ·A·d (d = distancia al centroide de las areas de las columnas) y de ahi salen,
-- por equilibrio de nudos, las vigas y las columnas. λ sale de ΣM de lo que queda sobre las
-- inflexiones, contando los cortantes de columna: si las inflexiones estan a la misma altura no
-- aportan (formula clasica); con bases mixtas si, y como V = p·λ + q, λ sigue saliendo directo.
-- Asi ΣV del piso cierra solo, con las mismas hipotesis.
local LG = require("core.largo")
local P = require("metodos.portico")
local F = require("metodos.fuerzas")
local Elem = require("core.elemento")

local Fb = F.base
local num, limpio, par = Fb.num, Fb.limpio, Fb.par
local H, Pf, Ec, Tab = Fb.H, Fb.Pf, Fb.Ec, Fb.Tab

local abs = math.abs

local R = { id = "voladizo", nombre = "Aproximado: voladizo" }

local ITEMS = { "Reales", "Iguales" }
local USA = { h = true }

function R.aplica(modelo, res)
  if not res then return false, "Primero hay que poder resolver la estructura." end
  local g, motivo = P.leer_lateral(modelo)
  if not g then return false, motivo end
  return true
end

local function eleccion(op)
  local sel = op and op.areas
  if sel and #sel > 0 then
    if #sel == 1 and ITEMS[sel[1]] then return sel[1] end
    return 1, "La opción elegida no existe. Se usa la automática."
  end
  return 1
end

function R.opciones(modelo, res, op)
  if not R.aplica(modelo, res) then return {} end
  return { { id = "areas", titulo = "Áreas de las columnas", items = ITEMS, n = 1, sel = { (eleccion(op)) } } }
end

---------------------------------------------------------------------- calculo
local function area(g, k, i)
  local e = g.col[k][i]
  local _, A = Elem.props(g.modelo.barras[e], g.H[k])
  return A
end

-- Vigas y columnas del piso a partir de los axiales λ·A·d. arr = piso de arriba (o nil)
local function cadena(g, k, p, arr, lam)
  local t = { N = {}, viga = {}, col = {} }
  local V = 0
  for i = 1, g.nv + 1 do
    t.N[i] = lam * p.A[i] * p.d[i]
    if i <= g.nv then
      V = V + (arr and arr.col[i].N or 0) - t.N[i]
      local M = V * g.L[i] / 2
      t.viga[i] = { Mi = M, Md = M, Vi = V, Vd = -V }
    end
  end
  for i = 1, g.nv + 1 do
    local c = { N = t.N[i], h = p.h[i], Ma = arr and arr.col[i].Mb or 0,
      mi = i > 1 and t.viga[i - 1].Md or nil, md = i <= g.nv and t.viga[i].Mi or nil }
    c.Mt = -(c.mi or 0) - (c.md or 0) - c.Ma
    c.Vt = c.Mt / (g.H[k] - c.h)
    c.Vb, c.Mb = -c.Vt, c.Vt * c.h
    t.col[i] = c
  end
  return t
end

local function resolver(g, c, modo)
  local sol = P.nueva(g, c, USA)
  local piso = {}
  for k = g.np, 1, -1 do
    local p = { V = P.cortante(g, c, k), A = {}, d = {}, h = {}, SA = 0, SAx = 0, I = 0 }
    piso[k] = p
    for i = 1, g.nv + 1 do
      p.A[i] = modo == 2 and 1 or area(g, k, i)
      p.h[i] = P.h_infl(g, k, i)
      p.SA, p.SAx = p.SA + p.A[i], p.SAx + p.A[i] * (g.x[i] - g.x[1])
      if p.h[i] ~= p.h[1] then p.mixtas = true end
    end
    p.xc = p.SAx / p.SA
    for i = 1, g.nv + 1 do
      p.d[i] = g.x[i] - g.x[1] - p.xc
      p.I = p.I + p.A[i] * p.d[i] ^ 2
    end
    -- momento de las cargas de arriba respecto a la altura h0 del corte
    p.h0 = p.mixtas and g.H[k] / 2 or p.h[1]
    p.M0 = 0
    for n = k, g.np do p.M0 = p.M0 + c.Fx[n] * (g.y[n] - g.y[k - 1] - p.h0) end
    local arr = piso[k + 1]
    local num_, den = -p.M0, p.I
    if p.mixtas then
      local a, b = cadena(g, k, p, arr, 0), cadena(g, k, p, arr, 1)
      p.p, p.q = {}, {}
      for i = 1, g.nv + 1 do
        p.q[i] = a.col[i].Vt
        p.p[i] = b.col[i].Vt - a.col[i].Vt
        num_ = num_ + p.q[i] * (p.h[i] - p.h0)
        den = den - p.p[i] * (p.h[i] - p.h0)
      end
    end
    p.num, p.den = num_, den
    p.lam = num_ / den
    local t = cadena(g, k, p, arr, p.lam)
    p.col, p.viga = t.col, t.viga
    for j = 1, g.nv do P.viga(sol, k, j, p.viga[j]) end
    for i = 1, g.nv + 1 do P.col(sol, k, i, p.col[i]) end
    P.axiales(sol, k)
  end
  P.reacciones(sol)
  return sol, piso
end

---------------------------------------------------------------------- capitulos
local function cap_hipotesis(X)
  local lineas = P.hip_lateral()
  lineas[#lineas + 1] = "El pórtico trabaja como un voladizo vertical empotrado en la base."
  lineas[#lineas + 1] = "N de cada columna: N = λ·A·d, con d = distancia al centroide de las áreas del piso."
  if X.modo == 2 then lineas[#lineas + 1] = "Se toman todas las áreas iguales (A = 1)." end
  if X.piso[1].mixtas then
    lineas[#lineas + 1] = "Bases mixtas: en el piso 1 las inflexiones quedan a distinta altura."
    lineas[#lineas + 1] = "Por eso ΣM del corte incluye los cortantes de las columnas."
  end
  local B = P.cap_hipotesis(X.sol, lineas)
  if X.aviso then table.insert(B, 1, { t = "mal", s = X.aviso }) end
  return B
end

local function cap_piso(X, k)
  local sol, g, u, B = X.sol, X.sol.g, X.u, {}
  local p, f = X.piso[k], u.F
  local fa = X.modo == 2 and 1 or u.A -- factor de area mostrada
  local uA = X.modo == 2 and "" or " " .. u.uA
  local ef, em = P.esc(sol)
  local function v(x) return num(limpio(x, ef) * f) end
  local function m(x) return num(limpio(x, em) * f) end
  local function pv(x) return par(limpio(x, ef) * f) end
  local function pm(x) return par(limpio(x, em) * f) end
  local tam = g.x[g.nv + 1] - g.x[1]
  local function l(x) return num(limpio(x, tam)) end

  P.ec_cortante(B, sol, k, u)

  H(B, "Centroide de las columnas")
  Pf(B, "x desde el eje 1. d = x − xc.")
  local filas = {}
  for i = 1, g.nv + 1 do
    filas[i] = { tostring(i), num(g.x[i] - g.x[1]), num(p.A[i] * fa), l(p.d[i]) }
  end
  Tab(B, { "Eje", "x [" .. LG.u .. "]", X.modo == 2 and "A" or "A [" .. u.uA .. "]", "d [" .. LG.u .. "]" }, filas)
  Ec(B, "xc = ΣA·x/ΣA = " .. num(p.SAx * fa) .. "/" .. num(p.SA * fa) .. " = " .. l(p.xc) .. " " .. LG.u)
  Ec(B, "ΣA·d² = " .. num(p.I * fa) .. (X.modo == 2 and " " .. LG.u .. "²" or uA .. "·" .. LG.u .. "²"))

  H(B, "ΣM sobre las inflexiones")
  Pf(B, "Se corta el piso por los puntos M = 0 y se toma lo de arriba.")
  local h0 = num(p.h0)
  Pf(B, "Momentos respecto a (xc, h0), h0 = " .. h0 .. " " .. LG.u .. " sobre el pie del piso.")
  local t = {}
  for n = g.np, k, -1 do
    t[#t + 1] = pv(sol.c.Fx[n]) .. "·" .. num(g.y[n] - g.y[k - 1] - p.h0)
  end
  Ec(B, "M0 = ΣFx·brazo = " .. table.concat(t, " + ") .. " = " .. m(p.M0) .. " " .. u.uM)
  local ulam = X.modo == 2 and u.uF .. "/" .. LG.u or u.uF .. "/(" .. u.uA .. "·" .. LG.u .. ")"
  local lam = num(p.lam * f / fa) .. " " .. ulam
  if p.mixtas then
    Pf(B, "Los V de columna no pasan por h0:")
    Ec(B, "λ·ΣA·d² = −M0 + ΣV·(h − h0)")
    Pf(B, "Siguiendo los pasos de abajo con N = λ·A·d, cada V queda V = p·λ + q:")
    local arriba, abajo = {}, {}
    for i = 1, g.nv + 1 do
      local pp, q = p.p[i] * fa, limpio(p.q[i], ef) * f
      Ec(B, "Eje " .. i .. " (h = " .. num(p.h[i]) .. "): V = " .. num(pp) .. "·λ + " .. par(q))
      local br = num(p.h[i] - p.h0)
      arriba[i] = par(q) .. "·(" .. br .. ")"
      abajo[i] = par(pp) .. "·(" .. br .. ")"
    end
    Ec(B, "λ = (−M0 + Σq·(h−h0)) / (ΣA·d² − Σp·(h−h0))")
    Ec(B, "Σq·(h−h0) = " .. table.concat(arriba, " + "))
    Ec(B, "Σp·(h−h0) = " .. table.concat(abajo, " + "))
    Ec(B, "λ = " .. num(limpio(p.num, em) * f) .. " / " .. num(p.den * fa) .. " = " .. lam)
  else
    Pf(B, "Los V de columna pasan por h0: no dan momento.")
    local menos = limpio(p.M0, em) == 0 and "0" or "−" .. pm(p.M0)
    Ec(B, "λ = " .. menos .. "/ΣA·d² = " .. menos .. "/" .. num(p.I * fa) .. " = " .. lam)
  end

  H(B, "N de columnas")
  Pf(B, "N = λ·A·d. + tracción.")
  for i = 1, g.nv + 1 do
    Ec(B, "Eje " .. i .. ": N = " .. par(p.lam * f / fa) .. "·" .. num(p.A[i] * fa) .. "·" .. par(limpio(p.d[i], tam))
      .. " = " .. v(p.col[i].N) .. " " .. u.uF)
  end

  local arr = X.piso[k + 1]
  H(B, "Vigas (ΣFy en cada nudo)")
  Pf(B, "V izq = V de la viga anterior + N de arriba − N de abajo (+ arriba).")
  Pf(B, "M = 0 a media luz: M = V·L/2 en los dos extremos (antihorario +).")
  local ant = 0
  for i = 1, g.nv do
    local b = p.viga[i]
    local Na = arr and arr.col[i].N or 0
    Ec(B, "Vano " .. i .. ": V = " .. pv(ant) .. " + " .. pv(Na) .. " − " .. pv(p.col[i].N) .. " = "
      .. v(b.Vi) .. " " .. u.uF)
    Ec(B, "M = " .. pv(b.Vi) .. "·" .. num(g.L[i]) .. "/2 = " .. m(b.Mi) .. " " .. u.uM)
    ant = b.Vi
  end

  H(B, "Columnas (ΣM en cada nudo)")
  Pf(B, "M arriba = −(M de vigas) − M abajo de la columna de encima.")
  Pf(B, "V = M arriba/(H − h); M abajo = V·h. h = altura del punto M = 0.")
  local suma = {}
  for i = 1, g.nv + 1 do
    local c = p.col[i]
    H(B, "Eje " .. i .. " (nodo " .. g.nodo[k][i] .. ")")
    local s = {}
    if c.mi then s[#s + 1] = "− " .. pm(c.mi) end
    if c.md then s[#s + 1] = "− " .. pm(c.md) end
    if arr then s[#s + 1] = "− " .. pm(c.Ma) end
    Ec(B, "M arriba = " .. table.concat(s, " ") .. " = " .. m(c.Mt) .. " " .. u.uM)
    Ec(B, "V = " .. pm(c.Mt) .. "/(" .. num(g.H[k]) .. " − " .. num(c.h) .. ") = " .. v(c.Vt) .. " " .. u.uF)
    Ec(B, "M abajo = " .. pv(c.Vt) .. "·" .. num(c.h) .. " = " .. m(c.Mb) .. " " .. u.uM)
    suma[i] = pv(c.Vt)
  end
  local sv = 0
  for i = 1, g.nv + 1 do sv = sv + p.col[i].Vt end
  H(B, "ΣV del piso")
  Ec(B, "ΣV = " .. table.concat(suma, " + ") .. " = " .. v(sv) .. " " .. u.uF)
  Pf(B, "Debe dar la carga del piso: " .. v(p.V) .. " " .. u.uF .. ".")

  P.ec_axiales(B, sol, k, u)
  return B
end

---------------------------------------------------------------------- API
function R.generar(modelo, res, u, op)
  local g, c = P.leer_lateral(modelo)
  local modo, aviso = eleccion(op)
  local X = { u = u, modo = modo, aviso = aviso }
  X.sol, X.piso = resolver(g, c, modo)

  local caps = {}
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = fn }
  end
  cap("Datos", function() return P.cap_datos(X.sol, u) end)
  cap("Hipótesis", function() return cap_hipotesis(X) end)
  for p = g.np, 1, -1 do cap("Piso " .. p, function() return cap_piso(X, p) end) end
  cap("Momentos y cortantes", function() return P.cap_tablas(X.sol, u) end)
  cap("Reacciones", function() return P.cap_reacciones(X.sol, u) end)
  cap("Resumen", function() return P.cap_resumen(X.sol, u) end)
  cap("Comprobación", function() return P.cap_comprob(X.sol, res, u) end)
  return { metodo = R.nombre, caps = caps }
end

return R
