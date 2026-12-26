-- metodos/punto.lua: base comun de los metodos de energia que piden un punto y una direccion
-- (contrato: docs/memoria.md §5 y §14). No es un metodo (no va en METODOS). Sin interfaz.
-- Aqui: lista de puntos, eleccion automatica, opciones, estado con carga unitaria en una
-- primaria isostatica y aportes de cada barra, resorte, temperatura y asentamiento.
local S = require("core.solver")
local Elem = require("core.elemento")
local E = require("core.esfuerzos")
local P = require("core.poly")
local LA = require("core.linalg")
local F = require("metodos.fuerzas")

local abs, max = math.abs, math.max
local integral = F.base.integral

local M = {}

local CAMPO = { "ux", "uy", "rz" }
local KRES = { "kx", "ky", "kr" }
local ASENT = { "dx", "dy", "drz" }
M.NOMGDL = { "u", "v", "θ" }
M.TERMINOS = { "M y N", "Solo M" }

---------------------------------------------------------------------- puntos
-- { {nodo, k = 1|2|3, etq, valor}, ... }: todo grado de libertad no restringido (con resorte si);
-- el giro, solo si el nodo tiene giro propio.
function M.lista(modelo, res)
  local t = {}
  for i, n in ipairs(modelo.nodos) do
    local ap = n.apoyo or {}
    for k = 1, 3 do
      local v = res.d[i][CAMPO[k]]
      if not ap[CAMPO[k]] and v ~= nil then
        t[#t + 1] = { nodo = i, k = k, etq = M.NOMGDL[k] .. " de nodo " .. i, valor = v }
      end
    end
  end
  return t
end

-- Automatico: la flecha v mayor; si las v son despreciables frente a u (menos del 10 %), la u
-- mayor; sin traslaciones, el giro mayor. En empates, el primero.
function M.automatico(pts)
  local mejor, val = {}, { 0, 0, 0 }
  for i, p in ipairs(pts) do
    local a = abs(p.valor)
    if not mejor[p.k] or a > val[p.k] * (1 + 1e-9) then mejor[p.k], val[p.k] = i, a end
  end
  if mejor[2] and val[2] > 1e-12 and val[2] >= 0.1 * val[1] then return mejor[2] end
  if mejor[1] and val[1] > 1e-12 then return mejor[1] end
  if mejor[2] and val[2] > 1e-12 then return mejor[2] end
  return mejor[3] or 1
end

-- Lo vigente. Devuelve pts, indice, solo_m, avisos (textos de lo elegido que no sirve) y sin_V
-- (con cortante: true si no se cuenta V).
function M.elegir(modelo, res, op)
  local pts = M.lista(modelo, res)
  local avisos = {}
  local i
  local sel = op and op.punto
  if sel and #sel > 0 then
    if #sel == 1 and pts[sel[1]] then
      i = sel[1]
    else
      avisos[#avisos + 1] = "El punto elegido no sirve. Se usa la elección automática."
    end
  end
  i = i or M.automatico(pts)
  local solo_m, sin_V = false, false
  local hayV = F.base.hay_V(modelo)
  sel = op and op.terminos
  if sel and #sel > 0 then
    if #sel == 1 and (hayV and F.base.ITEMS_V or M.TERMINOS)[sel[1]] then
      solo_m = sel[1] == 2
      sin_V = hayV and sel[1] ~= 1
    else
      avisos[#avisos + 1] = "Los términos elegidos no sirven. Se usa \"M y N\"."
    end
  end
  return pts, i, solo_m, avisos, sin_V
end

function M.opciones(modelo, res, op)
  if not res then return {} end
  local pts, i, solo_m, _, sin_V = M.elegir(modelo, res, op)
  if #pts == 0 then return {} end
  local terminos = {}
  for k, s in ipairs(F.base.hay_V(modelo) and F.base.ITEMS_V or M.TERMINOS) do terminos[k] = s end
  local items = {}
  for k, p in ipairs(pts) do items[k] = p.etq end
  return {
    { id = "punto", titulo = "Punto y dirección", items = items, n = 1, sel = { i } },
    { id = "terminos", titulo = "Términos", items = terminos, n = 1,
      sel = { solo_m and 2 or sin_V and 3 or 1 } },
  }
end

---------------------------------------------------------------------- estado virtual
-- Carga unitaria (1 en la direccion positiva) en el punto pt de la primaria isostatica.
-- V = { eq, red, q (incognitas), m[e] = {c0, c1} (m(x) en toda la barra), n[e] }; el cortante
-- virtual es v = m[e][2]
function M.virtual(modelo, res, pt)
  local eq = assert(S.equilibrio(modelo))
  local red = res.clasif.grado > 0 and F.base.automaticas(modelo, eq) or {}
  local quitada = {}
  for _, r in ipairs(red) do quitada[r.col] = true end
  local basicas = {}
  for c = 1, eq.n_inc do
    if not quitada[c] then basicas[#basicas + 1] = c end
  end
  local n = eq.n_ec
  assert(#basicas == n, "La primaria no es isostática.")
  local Bp, b = {}, {}
  for f = 1, n do
    Bp[f] = {}
    for k = 1, n do Bp[f][k] = eq.B[f][basicas[k]] end
    b[f] = 0
  end
  b[eq.fila[pt.nodo][pt.k]] = -1
  local x = assert(LA.solve(Bp, b, n))
  local mx = 1
  for k = 1, n do mx = max(mx, abs(x[k])) end
  local q = {}
  for c = 1, eq.n_inc do q[c] = 0 end
  for k = 1, n do q[basicas[k]] = abs(x[k]) > 1e-11 * mx and x[k] or 0 end
  local V = { eq = eq, red = red, q = q, m = {}, n = {} }
  for e = 1, eq.nb do
    local cb, L = eq.colb[e], eq.geo[e].L
    local Mi = cb[2] > 0 and q[cb[2]] or 0
    local Mj = cb[3] > 0 and q[cb[3]] or 0
    V.n[e] = q[cb[1]]
    V.m[e] = { Mi ~= 0 and -Mi or 0, (Mi + Mj) / L }
  end
  return V
end

-- Tramos N(x), M(x) reales de todas las barras (los de res; se construyen si faltan).
function M.reales(modelo, res)
  if res.barras[1] and not res.barras[1].tramos then E.construir(modelo, res) end
  local t = {}
  for e = 1, #modelo.barras do t[e] = res.barras[e].tramos end
  return t
end

-- Barra articulada en los dos extremos (cercha): solo cuenta N.
function M.es_cercha(V, e)
  local g = V.eq.geo[e]
  return g.ri and g.rj
end

---------------------------------------------------------------------- aportes
-- Terminos del trabajo interno, en unidades internas (por carga unitaria: m o rad):
--   { tipo = "M"|"N"|"V"|"du"|"dg", e, nom, v, num, den, tramos = {{x0, x1, val}} }
--   { tipo = "resorte", nodo, k, nom, v, R, r, rigidez }
--   { tipo = "asent", nodo, k, nom, v, r, D }
-- num = ∫M·m dx, ∫N·n dx o ∫V·v dx; den = EI, EA o GAs. No se devuelven los terminos nulos.
function M.aportes(modelo, res, V, pt, solo_m, sin_V)
  local eq = V.eq
  local tr = M.reales(modelo, res)
  local t = {}
  for e, b in ipairs(modelo.barras) do
    local g = eq.geo[e]
    local Em, Am, Im = Elem.props(b, g.L)
    local bi = M.es_cercha(V, e)
    local m, n = V.m[e], { V.n[e] }
    local function barra(tipo, campo, mu, den, sufijo)
      local a = { tipo = tipo, e = e, nom = "B" .. e .. " " .. sufijo, den = den, tramos = {} }
      local total, mag = 0, 0
      for _, x in ipairs(tr[e]) do
        local v = integral(mu, x[campo], x.x0, x.x1)
        total, mag = total + v, mag + abs(v)
        a.tramos[#a.tramos + 1] = { x.x0, x.x1, v }
      end
      if abs(total) <= 1e-12 * mag then total = 0 end
      a.num, a.v = total, total / den
      t[#t + 1] = a
    end
    if not bi and (m[1] ~= 0 or m[2] ~= 0) then barra("M", "M", m, Em * Im, "(M)") end
    if (bi or not solo_m) and n[1] ~= 0 then barra("N", "N", n, Em * Am, "(N)") end
    if b.GAs and not sin_V and m[2] ~= 0 then barra("V", "V", { m[2] }, b.GAs, "(V)") end
    local eps, kap = 0, 0
    for _, q in ipairs(b.cargas or {}) do
      if q.t == "T" then
        local a, c = Elem.termica(q)
        eps, kap = eps + a, kap + c
      end
    end
    if eps ~= 0 and n[1] ~= 0 then
      t[#t + 1] = { tipo = "du", e = e, nom = "B" .. e .. " (Δu)", eps = eps, v = n[1] * eps * g.L }
    end
    if kap ~= 0 and not bi and (m[1] ~= 0 or m[2] ~= 0) then
      local num = integral(m, { 1 }, 0, g.L)
      t[#t + 1] = { tipo = "dg", e = e, nom = "B" .. e .. " (Δg)", kap = kap, num = num, v = kap * num }
    end
  end
  for i = 1, eq.nn do
    local ap = modelo.nodos[i].apoyo
    for d = 1, 3 do
      local col = eq.colr[i][d]
      local r = col > 0 and V.q[col] or 0
      if r ~= 0 then
        local nom = M.NOMGDL[d] .. i
        if not ap[CAMPO[d]] then
          local R = res.reac[i] and res.reac[i][({ "rx", "ry", "mz" })[d]] or 0
          local k = ap[KRES[d]]
          t[#t + 1] = { tipo = "resorte", nodo = i, k = d, nom = "resorte " .. nom, R = R, r = r,
            rigidez = k, v = r * R / k }
        elseif (ap[ASENT[d]] or 0) ~= 0 then
          t[#t + 1] = { tipo = "asent", nodo = i, k = d, nom = "asent. " .. nom, r = r,
            D = ap[ASENT[d]], v = -r * ap[ASENT[d]] }
        end
      end
    end
  end
  -- ruido frente al mayor desplazamiento del mismo tipo
  local ref = 0
  for _, d in ipairs(res.d) do
    if pt.k == 3 then ref = max(ref, abs(d.rz or 0))
    else ref = max(ref, abs(d.ux), abs(d.uy)) end
  end
  for _, a in ipairs(t) do ref = max(ref, abs(a.v)) end
  local r = {}
  for _, a in ipairs(t) do
    if abs(a.v) > 1e-10 * ref then r[#r + 1] = a end
  end
  return r, ref
end

---------------------------------------------------------------------- texto
-- Polinomio en x (m desde el nodo i), limpio de ruido y factor f, con espacios para partir.
function M.poli(p, L, esc, f)
  local q, nz = {}, false
  for i = 1, #p do
    q[i] = abs(p[i] * L ^ (i - 1)) > 1e-9 * esc and p[i] * f or 0
    if q[i] ~= 0 then nz = true end
  end
  if not nz then return "0" end
  return (P.tostring_sig(q, "x", 4, false, L):gsub("([%dx])([%+%-])", "%1 %2 "))
end

return M
