-- core/buscar.lua: "¿dónde N, V, M, θ o y vale tanto?" sobre los tramos polinómicos (docs/interfaz.md §1).
-- Función pura: no toca res.
--   B.buscar(res, campo, valor, barras) -> { items, min, max, tol }
--     campo "N"|"V"|"M"|"th"|"y"; valor en unidades internas; barras = lista de índices (nil = todas).
--     items (por barra y x): { e, L, tipo = "punto", x, lado = nil|"izq"|"der" }  (lado: solo en un salto)
--                            { e, L, tipo = "salto", x, de, a }                  (cruza el valor)
--                            { e, L, tipo = "intervalo", x0, x1 }                (constante = valor)
local P = require("core.poly")

local B = {}
local abs, max = math.abs, math.max

local TOL = 1e-9          -- relativa a la escala del campo
local TX = 1e-7           -- abscisas iguales, relativa a L

-- Escala de cada campo para las tolerancias: el ruido de un campo nulo se mide contra los demás.
local function escala(res, campo)
  local m = { N = 0, V = 0, M = 0, th = 0, y = 0, u = 0 }
  local Lmax = 0
  for e = 1, #res.barras do
    local rb = res.barras[e]
    Lmax = max(Lmax, rb.L)
    for k = 1, #rb.tramos do
      local t = rb.tramos[k]
      for i = 0, 2 do
        local x = t.x0 + (t.x1 - t.x0) * i / 2
        for c, v in pairs(m) do m[c] = max(v, abs(P.eval(t[c], x))) end
      end
    end
  end
  if Lmax == 0 then Lmax = 1 end
  if campo == "N" or campo == "V" then return max(m.N, m.V, m.M / Lmax) end
  if campo == "M" then return max(m.M, m.N * Lmax, m.V * Lmax) end
  if campo == "th" then return max(m.th, m.y / Lmax, m.u / Lmax) end
  return max(m.y, m.u, m.th * Lmax)
end

local function biseccion(q, a, b, fa)
  local r = P.roots_in(q, a, b)
  if r[1] then return r[1] end
  for _ = 1, 80 do
    local x = 0.5 * (a + b)
    local f = P.eval(q, x)
    if f == 0 then return x end
    if (f < 0) == (fa < 0) then a, fa = x, f else b = x end
  end
  return 0.5 * (a + b)
end

-- Un tramo: ¿constante igual al valor?, abscisas interiores y extremos del campo.
local function tramo(t, campo, valor, tol, rango)
  local p = t[campo]
  local q = P.sub(p, { valor })
  local x0, x1 = t.x0, t.x1
  local pts = { x0 }
  local cp = P.roots_in(P.deriv(q), x0, x1)
  for i = 1, #cp do
    if cp[i] > x0 and cp[i] < x1 then pts[#pts + 1] = cp[i] end
  end
  pts[#pts + 1] = x1
  local f, plano = {}, true
  for i = 1, #pts do
    local v = P.eval(p, pts[i])
    if v < rango.min then rango.min = v end
    if v > rango.max then rango.max = v end
    f[i] = P.eval(q, pts[i])
    if abs(f[i]) > tol then plano = false end
  end
  if plano then
    for i = 1, 3 do
      if abs(P.eval(q, x0 + (x1 - x0) * i / 4)) > tol then plano = false end
    end
  end
  if plano then return true end
  local raices = {}
  local i = 1
  while i <= #pts do
    if abs(f[i]) <= tol then
      -- varios puntos seguidos dentro de la tolerancia son una sola solución
      local j, m = i, i
      while j < #pts and abs(f[j + 1]) <= tol do
        j = j + 1
        if abs(f[j]) < abs(f[m]) then m = j end
      end
      if i > 1 and j < #pts then raices[#raices + 1] = pts[m] end
      i = j + 1
    else
      if i < #pts and abs(f[i + 1]) > tol and (f[i] < 0) ~= (f[i + 1] < 0) then
        raices[#raices + 1] = biseccion(q, pts[i], pts[i + 1], f[i])
      end
      i = i + 1
    end
  end
  return false, raices
end

local function barra(res, e, campo, valor, tol, rango, out)
  local rb = res.barras[e]
  local tr, L = rb.tramos, rb.L
  local tx = TX * L
  local n = #tr
  local plano, raices = {}, {}
  for k = 1, n do plano[k], raices[k] = tramo(tr[k], campo, valor, tol, rango) end
  local lista = {}
  local function punto(x, lado) lista[#lista + 1] = { e = e, L = L, tipo = "punto", x = x, lado = lado } end

  -- quiebres (incluidos los extremos de la barra): aquí se decide lado, salto y repetidos
  local marcas = {}
  for k = 0, n do
    local x = (k == 0) and tr[1].x0 or tr[k].x1
    local vl, vr, ml, mr
    if k > 0 then vl = P.eval(tr[k][campo], x); ml = abs(vl - valor) <= tol end
    if k < n then vr = P.eval(tr[k + 1][campo], x); mr = abs(vr - valor) <= tol end
    local pl, pr = k > 0 and plano[k], k < n and plano[k + 1]
    local antes = #lista
    if vl and vr and abs(vl - vr) > tol then
      if ml and not pl then punto(x, "izq") end
      if mr and not pr then punto(x, "der") end
      if not ml and not mr and (vl - valor < 0) ~= (vr - valor < 0) then
        lista[#lista + 1] = { e = e, L = L, tipo = "salto", x = x, de = vl, a = vr }
      end
    elseif (ml or mr) and not pl and not pr then
      punto(x)
    end
    if #lista > antes or pl or pr then marcas[#marcas + 1] = x end
  end

  for k = 1, n do
    if plano[k] then
      local ult = lista.ult
      if ult and tr[k].x0 - ult.x1 <= tx then ult.x1 = tr[k].x1
      else
        lista.ult = { e = e, L = L, tipo = "intervalo", x0 = tr[k].x0, x1 = tr[k].x1 }
        lista[#lista + 1] = lista.ult
      end
    else
      for _, x in ipairs(raices[k]) do
        local ya = false
        for i = 1, #marcas do
          if abs(marcas[i] - x) <= tx then ya = true end
        end
        if not ya then punto(x); marcas[#marcas + 1] = x end
      end
    end
  end

  table.sort(lista, function(a, b)
    local xa, xb = a.x or a.x0, b.x or b.x0
    if xa ~= xb then return xa < xb end
    return a.lado == "izq" and b.lado ~= "izq"
  end)
  for i = 1, #lista do out[#out + 1] = lista[i] end
end

function B.buscar(res, campo, valor, barras)
  if not barras then
    barras = {}
    for e = 1, #res.barras do barras[e] = e end
  end
  local ruido = TOL * escala(res, campo) + 1e-12           -- lo que vale un campo nulo
  local tol = max(ruido, TOL * abs(valor))
  local rango = { min = math.huge, max = -math.huge }
  local items = {}
  for _, e in ipairs(barras) do barra(res, e, campo, valor, tol, rango, items) end
  if abs(rango.min) <= ruido then rango.min = 0 end
  if abs(rango.max) <= ruido then rango.max = 0 end
  return { items = items, min = rango.min, max = rango.max, tol = tol }
end

return B
