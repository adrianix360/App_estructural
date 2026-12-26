-- metodos/nudos.lua: base numerica comun de Cross, Kani y Takabeya (contrato: docs/memoria.md §8).
-- No es un metodo: no va en METODOS. Todo en unidades internas (kN, m, rad).
local LA = require("core.linalg")
local PD = require("metodos.pendiente")
local Bs = PD.base

local N = {}
local abs, max = math.abs, math.max

---------------------------------------------------------------------- preparacion
-- P = { C, R, info, m, nudos, simple, el }
--   C     contexto exacto del modelo completo (pendiente-deflexion)
--   R     contexto del modelo sin voladizos; R.nodo y R.barra dan los numeros originales
--   m     cantidad de desplazamientos independientes Δ
--   nudos { {i, kr, M, barras = { {e, ext = 1|2, a}, ... }, suma}, ... } nudos cuyo giro se itera (i de R)
--   simple[i] = momento aplicado: extremo simple (una sola barra), que se resuelve por condensacion
--   el[e] momentos de extremo de la barra e de R:
--         M1 = C[1] + a[1]·θi + c·θj + Σ s[1][k]·Δk
--         M2 = C[2] + a[2]·θj + c·θi + Σ s[2][k]·Δk
--         (C incluye empotramiento, asentamientos y giros impuestos; psi = [Δ] de la barra)
function N.preparar(modelo, u)
  local red, info = Bs.reducir(modelo)
  local C = Bs.contexto(modelo, nil, u)()
  local R = #info.quitadas == 0 and C or Bs.contexto(red, nil, u, info)()
  local K, sis = R.K, R.sis
  local P = { C = C, R = R, info = info, m = K.m, u = u, nudos = {}, simple = {}, el = {} }

  local barras = {}
  for i = 1, sis.nn do barras[i] = {} end
  for e, b in ipairs(red.barras) do
    local x = R.el[e]
    local g = x.g
    local ki, kj = K.idth[b.ni], K.idth[b.nj]
    local el = { e = e, ni = b.ni, nj = b.nj, ri = g.ri, rj = g.rj, L = g.L, EI = x.EI, c = 0,
      C = { x.Mi.c, x.Mj.c }, a = { 0, 0 }, s = { {}, {} }, psi = {} }
    -- rigideces de la barra (no dependen de que el giro sea incognita)
    if not g.ri then el.a[1] = x.kc[3][3] end
    if not g.rj then el.a[2] = x.kc[6][6] end
    if not (g.ri or g.rj) then el.c = x.kc[3][6] end
    for k = 1, K.m do
      el.s[1][k], el.s[2][k] = x.Mi[K.nth + k], x.Mj[K.nth + k]
      el.psi[k] = x.psi[K.nth + k]
    end
    el.libre = { ki ~= nil and not g.ri, kj ~= nil and not g.rj }
    P.el[e] = el
    if not g.ri then barras[b.ni][#barras[b.ni] + 1] = { e = e, ext = 1 } end
    if not g.rj then barras[b.nj][#barras[b.nj] + 1] = { e = e, ext = 2 } end
  end

  for _, i in ipairs(K.th) do
    local bs = barras[i]
    local M, kr = sis.carga[3 * i], sis.kres[3 * i]
    if #bs == 1 and kr == 0 then
      -- extremo simple: M conocido; se elimina θ de la barra
      local el, x = P.el[bs[1].e], bs[1].ext
      local y = 3 - x
      local ax, r = el.a[x], el.c / el.a[x]
      el.C[y] = el.C[y] + r * (M - el.C[x])
      el.a[y] = el.a[y] - el.c * r
      if abs(el.a[y]) < 1e-9 * ax then el.a[y] = 0 end
      for k = 1, K.m do
        el.s[y][k] = el.s[y][k] - r * el.s[x][k]
        if abs(el.s[y][k]) < 1e-9 * ax / el.L then el.s[y][k] = 0 end
        el.s[x][k] = 0
      end
      el.C[x], el.a[x], el.c = M, 0, 0
      el.simple = el.simple or {}
      el.simple[x] = true
      P.simple[i] = M
    else
      P.nudos[#P.nudos + 1] = { i = i, kr = kr, M = M, barras = bs }
    end
  end
  for _, nd in ipairs(P.nudos) do
    nd.suma = nd.kr
    for _, x in ipairs(nd.barras) do
      x.a = P.el[x.e].a[x.ext]
      nd.suma = nd.suma + x.a
    end
  end
  return P
end

---------------------------------------------------------------------- ecuaciones de Δ
-- Ecuacion de cortante d (trabajo virtual del mecanismo Δd = 1) con momentos M[e] = {M1, M2} y
-- desplazamientos D[k]. con_cargas = false deja solo la parte de momentos y resortes. Vale 0 en equilibrio.
function N.cortante(P, d, M, D, con_cargas)
  local ec, nth = P.R.ecs[P.R.K.nth + d], P.R.K.nth
  local v = 0
  for _, t in ipairs(ec.terminos) do
    if t.tipo == "barra" then v = v - t.psik * (M[t.e][1] + M[t.e][2])
    elseif t.tipo == "resorte" then
      if con_cargas ~= false then v = v + t.x.c end
      for k = 1, P.m do v = v + t.x[nth + k] * (D and D[k] or 0) end
    elseif con_cargas ~= false then v = v + t.x.c end
  end
  return v
end

---------------------------------------------------------------------- resultados
-- Momentos de extremo del modelo completo a partir de M[e] del reducido, con V, N y reacciones.
-- Devuelve un contexto apto para PD.base.cap_extremos.
-- tol: precision de la iteracion; los valores menores que tol × escala se muestran como 0.
function N.finales(P, M, tol)
  local mom = {}
  for e2, e in ipairs(P.info.mapa) do mom[e] = { M[e2][1], M[e2][2] } end
  for _, q in ipairs(P.info.quitadas) do
    local b = P.C.modelo.barras[q.e]
    mom[q.e] = q.raiz == b.ni and { q.Mraiz, q.Mpunta } or { q.Mpunta, q.Mraiz }
  end
  local F = Bs.con_momentos(P.C, mom)
  F.corte = tol
  return F
end

-- Mayor diferencia de momentos contra pendiente-deflexion (exacta con la misma hipotesis) y el mayor momento.
function N.diferencia(P, F)
  local dif, ref = 0, 0
  for e, el in ipairs(P.C.el) do
    dif = max(dif, abs(el.mij - F.el[e].mij), abs(el.mji - F.el[e].mji))
    ref = max(ref, abs(el.mij), abs(el.mji))
  end
  return dif, ref
end

-- Escala de momentos para tolerancias y ruido.
function N.escala(P)
  local e = 1e-6
  for _, el in ipairs(P.el) do e = max(e, abs(el.C[1]), abs(el.C[2])) end
  for _, nd in ipairs(P.nudos) do e = max(e, abs(nd.M)) end
  return max(e, 1e-9 * P.R.esc)
end

function N.resolver_lineal(A, b, n) return LA.solve(A, b, n, false) end

---------------------------------------------------------------------- aplicabilidad y precision
function N.aplica(modelo, res)
  local ok, motivo = PD.aplica(modelo, res)
  if not ok then return false, motivo end
  local red = Bs.reducir(modelo)
  local K = Bs.cinematica(red)
  if not K then return false, "Las barras no cumplen las condiciones del método. Use Rigidez." end
  if K.n == 0 then return false, "Ningún nudo gira ni se desplaza: los momentos son los de empotramiento." end
  return true
end

N.PRECISION = { 1e-3, 1e-4, 1e-6 }
N.ITEMS_PRECISION = { "0.1 % del mayor momento", "0.01 % del mayor momento", "Máxima (1e-6)" }
function N.precision(op) return op and op.prec and op.prec[1] or 2 end
function N.opcion_precision(op)
  return { id = "prec", titulo = "Precisión de la iteración", items = N.ITEMS_PRECISION, n = 1, sel = { N.precision(op) } }
end

---------------------------------------------------------------------- capitulos comunes
local floor, log10, format = math.floor, math.log10, string.format

-- Capitulo Voladizos (solo si hubo reduccion): lo que cada voladizo pasa a su nudo de arranque.
function N.cap_voladizos(P)
  local C, u = P.C, P.u
  local F, B = u.F, {}
  local function v(x) return Bs.num(Bs.limpio(x, C.esc) * F) end
  Bs.Pf(B, "Un voladizo es isostático: se quita y sus cargas pasan al nudo de arranque. Fuerzas en "
    .. u.uF .. " y momentos en " .. u.uM .. ", antihorarios positivos.")
  local filas = {}
  for k, q in ipairs(P.info.quitadas) do
    filas[k] = { tostring(q.e), tostring(q.raiz), v(q.fx), v(q.fy), v(q.mz) }
  end
  Bs.Tab(B, { "Barra", "Nudo", "Fx", "Fy", "M" }, filas)
  Bs.H(B, "Momento en el arranque")
  Bs.Pf(B, "Por equilibrio del voladizo, el momento en su extremo es el opuesto del que entrega al nudo.")
  for _, q in ipairs(P.info.quitadas) do
    Bs.Ec(B, Bs.nom_m(C, q.raiz, q.punta) .. " = " .. v(q.Mraiz))
  end
  return B
end

-- Tabla de iteracion con un encabezado por extremo; se parte en grupos de 5 extremos (6 columnas).
-- op = { primera = "Paso", cabs = {..}, inicio = { {etq, vals}, .. }, nc = ciclos,
--        ciclo = function(k) -> { {etq, vals}, .. }, fin = { {etq, vals}, .. }, fmt = function(v),
--        sumar = true si el renglon de los ciclos omitidos da su suma (tablas de incrementos) }
-- Un valor de vals puede ser numero o texto. Con mas de 12 ciclos: los 9 primeros y los 2 ultimos.
function N.tabla_ciclos(B, op)
  local n, nc = #op.cabs, op.nc or 0
  if n == 0 then return end
  local filas, omit = {}, nc > 12
  local function poner(l) for _, f in ipairs(l or {}) do filas[#filas + 1] = f end end
  poner(op.inicio)
  local k = 1
  while k <= nc do
    if omit and k == 10 then
      local vals = {}
      for j = 1, n do vals[j] = op.sumar and 0 or "…" end
      if op.sumar then
        for c = 10, nc - 2 do
          for _, f in ipairs(op.ciclo(c)) do
            for j = 1, n do vals[j] = vals[j] + f[2][j] end
          end
        end
      end
      filas[#filas + 1] = { "10-" .. (nc - 2), vals }
      k = nc - 1
    else
      poner(op.ciclo(k))
      k = k + 1
    end
  end
  poner(op.fin)
  for g = 1, n, 5 do
    local ult = math.min(n, g + 4)
    local cab, t = { op.primera or "Paso" }, {}
    for j = g, ult do cab[#cab + 1] = op.cabs[j] end
    for r, f in ipairs(filas) do
      local fila = { f[1] }
      for j = g, ult do
        local x = f[2][j]
        fila[#fila + 1] = type(x) == "number" and op.fmt(x) or x
      end
      t[r] = fila
    end
    Bs.Tab(B, cab, t)
  end
  if omit then
    Bs.Pf(B, "Se omiten los ciclos 10 a " .. (nc - 2) .. (op.sumar and "; ese renglón es su suma." or "."))
  end
end

-- Formato de tabla: decimales comunes segun la escala (unas 5 cifras), sin ruido ni "-0".
function N.formato(esc)
  local dec = esc > 0 and math.min(8, max(0, 4 - floor(log10(esc)))) or 2
  return function(x)
    if abs(x) <= Bs.RUIDO * esc then return "0" end
    local s = format("%." .. dec .. "f", x)
    if dec > 0 then s = s:gsub("0+$", ""):gsub("%.$", "") end
    if s == "-0" then s = "0" end
    return s
  end
end

-- Capitulo Comprobacion. F = N.finales(P, M), M momentos del modelo reducido, D desplazamientos Δ,
-- res del solver, tol tolerancia relativa de la iteracion.
function N.cap_comprobacion(P, F, M, D, res, tol)
  local u, B = P.u, {}
  local uF, sis, modelo = u.F, F.sis, F.modelo
  local function juicio(ok, s) Bs.add(B, ok and "ok" or "mal", s) end
  local dif, ref = N.diferencia(P, F)
  if ref <= Bs.RUIDO * F.esc then ref = N.escala(P) end
  local lim = 20 * tol * ref
  local function v(x, esc) return Bs.num(Bs.limpio(x, esc) * uF) end

  Bs.H(B, "Equilibrio de nudos")
  local hay = false
  for i = 1, sis.nn do
    if sis.tg[3 * i] == 1 then
      hay = true
      local s = sis.kres[3 * i] * F.d[3 * i] - sis.carga[3 * i]
      for e, b in ipairs(modelo.barras) do
        if b.ni == i then s = s + F.el[e].mij end
        if b.nj == i then s = s + F.el[e].mji end
      end
      juicio(abs(s) <= lim, "Nudo " .. i .. ": ΣM = " .. v(s, ref) .. " " .. u.uM)
    end
  end
  if not hay then Bs.Pf(B, "No hay nudos con giro libre.") end

  if P.m > 0 then
    Bs.H(B, "Cortante de cada Δ")
    for d = 1, P.m do
      local psi = 0
      for e = 1, #P.el do psi = max(psi, abs(P.el[e].psi[d])) end
      local esc = ref * (psi > 0 and psi or 1)
      local r = N.cortante(P, d, M, D, true)
      juicio(abs(r) <= 20 * tol * esc, "Δ" .. d .. ": residuo = " .. v(r, esc) .. " " .. u.uF)
    end
  end

  Bs.H(B, "Contra pendiente-deflexión")
  local pct = 100 * dif / ref
  if pct < 1e-4 then pct = 0 end
  juicio(dif <= lim, "Diferencia máxima: " .. Bs.num(pct) .. " % del mayor momento.")

  Bs.H(B, "Contra rigidez")
  local d2, r2 = 0, 0
  for e = 1, sis.nb do
    local fl, el = res.barras[e].fl, F.el[e]
    d2 = max(d2, abs(el.mij - fl[3]), abs(el.mji - fl[6]))
    r2 = max(r2, abs(fl[3]), abs(fl[6]))
  end
  if r2 <= Bs.RUIDO * F.esc then
    Bs.Pf(B, "Rigidez da momentos nulos; diferencia máxima: " .. v(d2, F.esc) .. " " .. u.uM .. ".")
  else
    local p2 = 100 * d2 / r2
    if p2 < 1e-4 then p2 = 0 end
    Bs.Pf(B, "Diferencia máxima: " .. Bs.num(p2) .. " %. Rigidez sí considera la deformación axial.")
  end
  return B
end

return N
