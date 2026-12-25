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
function N.finales(P, M)
  local mom = {}
  for e2, e in ipairs(P.info.mapa) do mom[e] = { M[e2][1], M[e2][2] } end
  for _, q in ipairs(P.info.quitadas) do
    local b = P.C.modelo.barras[q.e]
    mom[q.e] = q.raiz == b.ni and { q.Mraiz, q.Mpunta } or { q.Mpunta, q.Mraiz }
  end
  return Bs.con_momentos(P.C, mom)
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

return N
