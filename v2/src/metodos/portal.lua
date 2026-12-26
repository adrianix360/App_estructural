-- metodos/portal.lua: metodo del portal para carga horizontal en porticos (docs/memoria.md §19 y
-- §21). Base: metodos/portico.lua. res solo sirve para la comparacion informativa.
local LG = require("core.largo")
local P = require("metodos.portico")
local F = require("metodos.fuerzas")

local Fb = F.base
local num, limpio, par = Fb.num, Fb.limpio, Fb.par
local H, Pf, Ec, Tab = Fb.H, Fb.Pf, Fb.Ec, Fb.Tab

local R = { id = "portal", nombre = "Aproximado: portal" }

local ITEMS = { "Interiores el doble", "Por ancho tributario" }
local USA = { h = true }

function R.aplica(modelo, res)
  if not res then return false, "Primero hay que poder resolver la estructura." end
  local g, motivo = P.leer_lateral(modelo)
  if not g then return false, motivo end
  return true
end

local function eleccion(op)
  local sel = op and op.reparto
  if sel and #sel > 0 then
    if #sel == 1 and ITEMS[sel[1]] then return sel[1] end
    return 1, "La opción elegida no existe. Se usa la automática."
  end
  return 1
end

function R.opciones(modelo, res, op)
  if not R.aplica(modelo, res) then return {} end
  return { { id = "reparto", titulo = "Reparto del cortante", items = ITEMS, n = 1, sel = { (eleccion(op)) } } }
end

---------------------------------------------------------------------- calculo
-- coeficientes de reparto del piso k; con bases mixtas la articulada lleva la mitad
local function coeficientes(g, k, modo)
  local s, emp, art = {}, false, false
  for i = 1, g.nv + 1 do
    if modo == 2 then
      s[i] = ((g.L[i - 1] or 0) + (g.L[i] or 0)) / 2
    else
      s[i] = (i == 1 or i == g.nv + 1) and 1 or 2
    end
    if g.base[i] == "emp" then emp = true else art = true end
  end
  local mixtas = k == 1 and emp and art
  local suma = 0
  for i = 1, g.nv + 1 do
    if mixtas and g.base[i] == "art" then s[i] = s[i] / 2 end
    suma = suma + s[i]
  end
  return s, suma, mixtas
end

local function resolver(g, c, modo)
  local sol = P.nueva(g, c, USA)
  local piso = {}
  for k = g.np, 1, -1 do
    local p = { V = P.cortante(g, c, k), col = {}, viga = {} }
    p.s, p.suma, p.mixtas = coeficientes(g, k, modo)
    piso[k] = p
    -- columnas: cortante y momentos segun la altura de la inflexion
    for i = 1, g.nv + 1 do
      local V, h = p.V * p.s[i] / p.suma, P.h_infl(g, k, i)
      p.col[i] = { Vt = V, Vb = -V, Mb = V * h, Mt = V * (g.H[k] - h), h = h }
    end
    -- nudos de izquierda a derecha: momento y cortante de cada viga
    local izq = 0
    for i = 1, g.nv + 1 do
      local t = p.col[i]
      t.arr = k < g.np and piso[k + 1].col[i] or nil
      t.SM = t.Mt + (t.arr and t.arr.Mb or 0)
      t.mi = i > 1 and izq or nil
      if i <= g.nv then
        izq = -t.SM - izq
        local V = 2 * izq / g.L[i]
        p.viga[i] = { Mi = izq, Md = izq, Vi = V, Vd = -V }
        P.viga(sol, k, i, p.viga[i])
      end
    end
    -- axiales de columnas desde arriba
    for i = 1, g.nv + 1 do
      local t = p.col[i]
      t.Na = t.arr and t.arr.N or 0
      t.vi = i > 1 and p.viga[i - 1].Vd or nil
      t.vd = i <= g.nv and p.viga[i].Vi or nil
      t.N = t.Na - (t.vi or 0) - (t.vd or 0)
      P.col(sol, k, i, t)
    end
    P.axiales(sol, k)
  end
  P.reacciones(sol)
  return sol, piso
end

---------------------------------------------------------------------- capitulos
local function cap_hipotesis(X)
  local lineas = P.hip_lateral()
  if X.modo == 2 then
    lineas[#lineas + 1] = "Cortante de cada columna según su ancho tributario (media luz a cada lado)."
  else
    lineas[#lineas + 1] = "Cada vano es un portal: las columnas interiores llevan el doble de cortante que las exteriores."
  end
  local _, _, mixtas = coeficientes(X.sol.g, 1, X.modo)
  if mixtas then
    lineas[#lineas + 1] = "Bases mixtas: en el piso 1 la columna articulada lleva la mitad del coeficiente."
    lineas[#lineas + 1] = "Así las vigas mantienen M = 0 a media luz."
  end
  local B = P.cap_hipotesis(X.sol, lineas)
  if X.aviso then table.insert(B, 1, { t = "mal", s = X.aviso }) end
  return B
end

local function cap_piso(X, k)
  local sol, g, u, B = X.sol, X.sol.g, X.u, {}
  local p, f = X.piso[k], u.F
  local ef, em = P.esc(sol)
  local function v(x) return num(limpio(x, ef) * f) end
  local function m(x) return num(limpio(x, em) * f) end
  local function pv(x) return par(limpio(x, ef) * f) end
  local function pm(x) return par(limpio(x, em) * f) end

  P.ec_cortante(B, sol, k, u)
  H(B, "Cortante de las columnas")
  Pf(B, "V = ΣV·coef/Σcoef")
  local filas = {}
  for i = 1, g.nv + 1 do
    filas[i] = { tostring(i), num(p.s[i]), v(p.col[i].Vt) }
  end
  filas[#filas + 1] = { "Σ", num(p.suma), v(p.V) }
  Tab(B, { "Eje", "coef", "V [" .. u.uF .. "]" }, filas)

  H(B, "Momentos de columna")
  Pf(B, "Sobre el extremo de la barra, antihorario +, en " .. u.uM .. ".")
  Pf(B, "h = altura del punto M = 0.")
  for i = 1, g.nv + 1 do
    local t = p.col[i]
    Ec(B, "Eje " .. i .. ": h = " .. num(t.h) .. " " .. LG.u)
    Ec(B, "M arriba = " .. pv(t.Vt) .. "·" .. num(g.H[k] - t.h) .. " = " .. m(t.Mt))
    Ec(B, "M abajo = " .. pv(t.Vt) .. "·" .. num(t.h) .. " = " .. m(t.Mb))
  end

  H(B, "Nudos, de izquierda a derecha")
  Pf(B, "ΣM del nudo = 0 da la viga de la derecha. Sus dos extremos tienen el mismo M.")
  Pf(B, "V = 2·M/L en el extremo izquierdo (+ arriba); en el derecho, −V.")
  for i = 1, g.nv + 1 do
    local t = p.col[i]
    H(B, "Eje " .. i .. " (nodo " .. g.nodo[k][i] .. ")")
    if t.arr then
      Ec(B, "ΣMc = " .. pm(t.Mt) .. " + " .. pm(t.arr.Mb) .. " = " .. m(t.SM))
    else
      Ec(B, "ΣMc = " .. m(t.SM))
    end
    if i <= g.nv then
      local b = p.viga[i]
      local menos = limpio(t.SM, em) == 0 and "0" or "−" .. pm(t.SM)
      Ec(B, "M viga = " .. menos .. (t.mi and (" − " .. pm(t.mi)) or "") .. " = " .. m(b.Mi))
      Ec(B, "V viga = 2·" .. pm(b.Mi) .. "/" .. num(g.L[i]) .. " = " .. v(b.Vi) .. " " .. u.uF)
    else
      Ec(B, "ΣM = " .. pm(t.SM) .. " + " .. pm(t.mi) .. " = 0")
    end
  end

  H(B, "N de columnas")
  Pf(B, "N = N de arriba − V de las vigas del nudo. + tracción.")
  for i = 1, g.nv + 1 do
    local t = p.col[i]
    local s = "N = " .. pv(t.Na)
    if t.vi then s = s .. " − " .. pv(t.vi) end
    if t.vd then s = s .. " − " .. pv(t.vd) end
    Ec(B, "Eje " .. i .. ": " .. s .. " = " .. v(t.N) .. " " .. u.uF)
  end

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
