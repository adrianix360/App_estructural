-- metodos/aprvert.lua: metodo aproximado para cargas verticales en porticos (docs/memoria.md §19
-- y §20). Base: metodos/portico.lua. res solo sirve para la comparacion informativa.
local LG = require("core.largo")
local P = require("metodos.portico")
local F = require("metodos.fuerzas")

local Fb = F.base
local num, limpio, par = Fb.num, Fb.limpio, Fb.par
local add, H, Pf, Ec, Tab = Fb.add, Fb.H, Fb.Pf, Fb.Ec, Fb.Tab

local abs = math.abs

local R = { id = "aprvert", nombre = "Aproximado: cargas verticales" }

local A = { 0.1, 0.15, 0.21 } -- punto de inflexion, fraccion de L
local ITEMS = { "0.1·L", "0.15·L", "0.21·L (empotrada)" }
local USA = { w = true, fy = true }

local function preparar(modelo)
  local g, motivo = P.leer(modelo)
  if not g then return nil, motivo end
  local c = P.cargas(modelo, g)
  local o = c.otras[1]
  if o then
    return nil, "Viga (barra " .. o.barra .. ") con " .. o.que .. ": solo carga vertical uniforme en todo el vano."
  end
  for k = 1, g.np do
    for j = 1, g.nv do
      if c.w[k][j] ~= 0 then return g, c end
    end
  end
  return nil, "Ninguna viga tiene carga vertical uniforme."
end

function R.aplica(modelo, res)
  if not res then return false, "Primero hay que poder resolver la estructura." end
  local g, motivo = preparar(modelo)
  if not g then return false, motivo end
  return true
end

local function eleccion(op)
  local sel = op and op.a
  if sel and #sel > 0 then
    if #sel == 1 and A[sel[1]] then return sel[1] end
    return 1, "La opción elegida no existe. Se usa 0.1·L."
  end
  return 1
end

function R.opciones(modelo, res, op)
  if not R.aplica(modelo, res) then return {} end
  return { { id = "a", titulo = "Punto de inflexión", items = ITEMS, n = 1, sel = { (eleccion(op)) } } }
end

---------------------------------------------------------------------- calculo
-- rigidez relativa de la columna (piso k, eje i): I/L, con 3/4 si su base es articulada
local function rigidez(g, k, i)
  local b = g.modelo.barras[g.col[k][i]]
  local r = b.I / g.H[k]
  if k == 1 and g.base[i] == "art" then r = 0.75 * r end
  return r
end

local function resolver(g, c, a)
  local sol = P.nueva(g, c, USA)
  -- vigas: inflexiones a a·L de cada extremo
  local viga = {}
  for k = 1, g.np do
    viga[k] = {}
    for j = 1, g.nv do
      local w, L = sol.w[k][j], g.L[j]
      local m = w * a * L * (L - a * L) / 2
      viga[k][j] = { Mi = m, Md = -m, Vi = w * L / 2, Vd = w * L / 2, N = 0, Mneg = m,
        Mpos = w * (L - 2 * a * L) ^ 2 / 8, w = w, L = L }
      P.viga(sol, k, j, viga[k][j])
    end
  end
  -- nudos: los momentos de las vigas pasan a las columnas de arriba y abajo
  local col, nudo = {}, {}
  for k = 1, g.np do col[k], nudo[k] = {}, {} end
  for k = 1, g.np do
    for i = 1, g.nv + 1 do col[k][i] = {} end
  end
  for k = 1, g.np do
    for i = 1, g.nv + 1 do
      local izq = i > 1 and viga[k][i - 1].Md or nil
      local der = i <= g.nv and viga[k][i].Mi or nil
      local x = { izq = izq, der = der, sv = (izq or 0) + (der or 0) }
      x.kb = rigidez(g, k, i)
      x.ka = k < g.np and rigidez(g, k + 1, i) or 0
      x.Mb = -x.sv * x.kb / (x.kb + x.ka) -- extremo superior de la columna de abajo
      col[k][i].Mt = x.Mb
      if k < g.np then
        x.Ma = -x.sv * x.ka / (x.kb + x.ka) -- extremo inferior de la columna de arriba
        col[k + 1][i].Mb = x.Ma
      end
      nudo[k][i] = x
    end
  end
  for i = 1, g.nv + 1 do
    col[1][i].Mb = g.base[i] == "emp" and col[1][i].Mt / 2 or 0
  end
  -- columnas: cortante por sus momentos y axial acumulado desde arriba
  for k = g.np, 1, -1 do
    for i = 1, g.nv + 1 do
      local t = col[k][i]
      t.Vt = (t.Mb + t.Mt) / g.H[k]
      t.Vb = -t.Vt
      t.arriba = k < g.np and col[k + 1][i].N or 0
      t.vi = i > 1 and viga[k][i - 1].Vd or nil
      t.vd = i <= g.nv and viga[k][i].Vi or nil
      t.Py = sol.P[k][i].fy
      t.N = t.arriba - (t.vi or 0) - (t.vd or 0) + t.Py
      P.col(sol, k, i, t)
    end
  end
  P.reacciones(sol)
  return sol, viga, col, nudo
end

---------------------------------------------------------------------- capitulos
local function cap_hipotesis(X)
  local B = P.cap_hipotesis(X.sol, {
    "Método aproximado: cada viga se calcula aparte, con dos puntos de inflexión y N = 0.",
    "Inflexión a a·L de cada extremo, con a = " .. num(X.a) .. ".",
    "Tramo central (simplemente apoyado de luz L − 2a·L): M+ = w·(L−2a·L)²/8.",
    "Extremos: M− = w·(a·L)·(L − a·L)/2 y V = w·L/2.",
    "En cada nudo, los momentos de las vigas se reparten entre las columnas según I/L (base articulada: 3/4·I/L).",
    "Base empotrada: M = mitad del momento de arriba. Base articulada: M = 0.",
    "N de columnas: cortantes de vigas y cargas de nodos, de arriba hacia abajo.",
  })
  if X.aviso then table.insert(B, 1, { t = "mal", s = X.aviso }) end
  local E, igual = nil, true
  for _, b in ipairs(X.sol.g.modelo.barras) do
    E = E or b.E
    if abs(b.E - E) > 1e-9 * E then igual = false end
  end
  if not igual then Pf(B, "Ojo: hay E distintos y el reparto usa solo I/L.") end
  return B
end

local function cap_vigas(X, k)
  local sol, g, u, B = X.sol, X.sol.g, X.u, {}
  local f = u.F
  local _, em = P.esc(sol)
  local a = X.a
  Pf(B, "a = " .. num(a) .. ". Momentos en valor y signo de viga: + tracciona abajo.")
  Pf(B, "M− = " .. num(a * (1 - a) / 2) .. "·w·L², M+ = " .. num((1 - 2 * a) ^ 2 / 8) .. "·w·L².")
  for j = 1, g.nv do
    local t = X.viga[k][j]
    H(B, "Vano " .. j .. " (barra " .. g.viga[k][j] .. ")")
    if t.w == 0 then
      Pf(B, "Sin carga: M = 0 y V = 0.")
    else
      local d = a * t.L
      Ec(B, "w = " .. num(t.w * f) .. " " .. u.uF .. "/" .. LG.u .. ", L = " .. num(t.L) .. " " .. LG.u)
      Ec(B, "a·L = " .. num(d) .. " " .. LG.u)
      Ec(B, "M+ = " .. par(t.w * f) .. "·(" .. num(t.L) .. " − 2·" .. num(d) .. ")²/8 = "
        .. num(limpio(t.Mpos, em) * f) .. " " .. u.uM)
      Ec(B, "M extremos = −" .. par(t.w * f) .. "·" .. num(d) .. "·(" .. num(t.L) .. " − " .. num(d) .. ")/2 = "
        .. num(limpio(-t.Mneg, em) * f) .. " " .. u.uM)
      Ec(B, "V = " .. par(t.w * f) .. "·" .. num(t.L) .. "/2 = " .. num(t.Vi * f) .. " " .. u.uF)
    end
  end
  return B
end

local function cap_nudos(X, k)
  local sol, g, u, B = X.sol, X.sol.g, X.u, {}
  local f = u.F
  local _, em = P.esc(sol)
  local function m(v) return num(limpio(v, em) * f) end
  local function p(v) return par(limpio(v, em) * f) end
  Pf(B, "Momentos sobre el extremo de cada barra, antihorario +, en " .. u.uM .. ".")
  Pf(B, "Equilibrio del nudo: ΣM columnas = −ΣM vigas.")
  for i = 1, g.nv + 1 do
    local x = X.nudo[k][i]
    H(B, "Eje " .. i .. " (nodo " .. g.nodo[k][i] .. ")")
    if x.izq and x.der then
      Ec(B, "ΣMv = " .. p(x.izq) .. " + " .. p(x.der) .. " = " .. m(x.sv))
    else
      Ec(B, "ΣMv = " .. m(x.sv))
    end
    local art = k == 1 and g.base[i] == "art"
    Ec(B, "k abajo = " .. (art and "3/4·" or "") .. "I/H = " .. num(x.kb * u.I) .. " " .. u.uI .. "/" .. LG.u)
    if k < g.np then
      Ec(B, "k arriba = I/H = " .. num(x.ka * u.I) .. " " .. u.uI .. "/" .. LG.u)
      local suma = num(x.kb * u.I) .. " + " .. num(x.ka * u.I)
      Ec(B, "M col. abajo = " .. p(-x.sv) .. "·" .. num(x.kb * u.I) .. "/(" .. suma .. ") = " .. m(x.Mb))
      Ec(B, "M col. arriba = " .. p(-x.sv) .. "·" .. num(x.ka * u.I) .. "/(" .. suma .. ") = " .. m(x.Ma))
    else
      Ec(B, "M col. abajo = " .. m(x.Mb) .. " (es la única columna)")
    end
  end
  return B
end

local function cap_columnas(X, k)
  local sol, g, u, B = X.sol, X.sol.g, X.u, {}
  local f = u.F
  local ef, em = P.esc(sol)
  local function m(v) return par(limpio(v, em) * f) end
  local function n(v) return par(limpio(v, ef) * f) end
  Pf(B, "Mb, Mt: momentos abajo y arriba (antihorario +). V = (Mb + Mt)/H, fuerza hacia +X arriba.")
  Pf(B, "N = N de arriba − cortantes de vigas + carga Fy del nodo de arriba. + tracción.")
  for i = 1, g.nv + 1 do
    local t = X.col[k][i]
    H(B, "Eje " .. i .. " (barra " .. g.col[k][i] .. ")")
    if k == 1 then
      if g.base[i] == "emp" then
        Ec(B, "Mb = Mt/2 = " .. m(t.Mt) .. "/2 = " .. num(limpio(t.Mb, em) * f) .. " " .. u.uM)
      else
        Ec(B, "Mb = 0 (base articulada)")
      end
    end
    Ec(B, "V = (" .. m(t.Mb) .. " + " .. m(t.Mt) .. ")/" .. num(g.H[k]) .. " = " .. num(limpio(t.Vt, ef) * f)
      .. " " .. u.uF)
    local s = "N = " .. n(t.arriba)
    if t.vi then s = s .. " − " .. n(t.vi) end
    if t.vd then s = s .. " − " .. n(t.vd) end
    Ec(B, s .. " + " .. n(t.Py) .. " = " .. num(limpio(t.N, ef) * f) .. " " .. u.uF)
  end
  return B
end

---------------------------------------------------------------------- API
function R.generar(modelo, res, u, op)
  local g, c = preparar(modelo)
  local k, aviso = eleccion(op)
  local X = { u = u, a = A[k], aviso = aviso }
  X.sol, X.viga, X.col, X.nudo = resolver(g, c, X.a)

  local caps = {}
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = fn }
  end
  cap("Datos", function() return P.cap_datos(X.sol, u) end)
  cap("Hipótesis", function() return cap_hipotesis(X) end)
  for p = g.np, 1, -1 do cap("Vigas del piso " .. p, function() return cap_vigas(X, p) end) end
  for p = g.np, 1, -1 do cap("Nudos del piso " .. p, function() return cap_nudos(X, p) end) end
  for p = g.np, 1, -1 do cap("Columnas del piso " .. p, function() return cap_columnas(X, p) end) end
  cap("Momentos y cortantes", function() return P.cap_tablas(X.sol, u) end)
  cap("Reacciones", function() return P.cap_reacciones(X.sol, u) end)
  cap("Resumen", function() return P.cap_resumen(X.sol, u) end)
  cap("Comprobación", function() return P.cap_comprob(X.sol, res, u, { sinFx = true }) end)
  return { metodo = R.nombre, caps = caps }
end

return R
