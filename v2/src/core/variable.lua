-- core/variable.lua: sección variable como barras prismáticas (docs/modelado.md §6). Sin interfaz.
--   d = { sec = "rect"|"i"|"t"|"tubor"|"circ"|"directa", dims = {b=, bf=, tf=, tw=, t=} (m),
--         hi, hj, hc (canto en i, en j y central, m; en "directa": inercias, m4),
--         forma = "lineal"|"parab", modo = "todo"|"ci"|"cj"|"dos", Lc (largo de cartela, m), n }
--   V.valor(d, x, L) -> canto (o I) a x m del nodo i
--   V.validar(d, L) -> true | nil, motivo
--   V.tramos(d, L) -> { {a, b, A, I, h}, ... }, peso      (A y h nil en "directa")
--   V.exacta(d, L), V.rigidez(tramos, L) -> {kii, kjj, kij, mi, mj} (E = 1, carga uniforme 1)
--   V.error(d, L) -> diferencia relativa estimada entre los n tramos y la barra real (con n y 2n)
local C = require("core.catalogo")

local V = {}

local abs, max, min, floor = math.abs, math.max, math.min, math.floor

V.NMIN, V.NMAX, V.N_DEFECTO = 2, 16, 8
V.MINSEG = 1e-3

-- ------------------------------------------------------------- variacion
local function ley(forma, r) if forma == "parab" then return r * r end return r end

-- valor de la magnitud que varia (canto, o I^(1/3) en "directa": inercia de un canto equivalente)
local function magnitud(d, x, L)
  local hi, hj, hc = d.hi, d.hj, d.hc
  if d.sec == "directa" then
    hi, hj = hi ^ (1 / 3), hj ^ (1 / 3)
    if hc then hc = hc ^ (1 / 3) end
  end
  local modo, f = d.modo or "todo", d.forma
  if modo == "todo" then
    if f == "parab" then       -- tangente horizontal en el extremo menos alto
      if hi <= hj then return hi + (hj - hi) * (x / L) ^ 2 end
      return hj + (hi - hj) * (1 - x / L) ^ 2
    end
    return hi + (hj - hi) * x / L
  end
  local Lc = d.Lc
  if modo == "ci" then
    if x < Lc then return hj + (hi - hj) * ley(f, 1 - x / Lc) end
    return hj
  elseif modo == "cj" then
    if x > L - Lc then return hi + (hj - hi) * ley(f, 1 - (L - x) / Lc) end
    return hi
  end
  if x < Lc then return hc + (hi - hc) * ley(f, 1 - x / Lc) end
  if x > L - Lc then return hc + (hj - hc) * ley(f, 1 - (L - x) / Lc) end
  return hc
end

function V.valor(d, x, L)
  local v = magnitud(d, x, L)
  if d.sec == "directa" then return v * v * v end
  return v
end

local function medidas(d, h)
  local q = {}
  for k, v in pairs(d.dims or {}) do q[k] = v end
  if d.sec == "circ" then q.d = h else q.h = h end
  return q
end

-- A, I, h de la seccion a x
local function propiedades(d, x, L)
  if d.sec == "directa" then return nil, V.valor(d, x, L), nil end
  local h = magnitud(d, x, L)
  local s = C.generar(d.sec, medidas(d, h))
  return s.A, s.I, h
end

local function positivo(v) return type(v) == "number" and v == v and v > 0 and v < 1e6 end

function V.validar(d, L)
  if d.sec ~= "directa" and not C.seccion(d.sec) then return nil, "Sección desconocida" end
  if d.forma ~= "lineal" and d.forma ~= "parab" then return nil, "Variación desconocida" end
  local modo = d.modo or "todo"
  if modo ~= "todo" and modo ~= "ci" and modo ~= "cj" and modo ~= "dos" then return nil, "Alcance desconocido" end
  local n = d.n
  if not (type(n) == "number" and n == floor(n) and n >= V.NMIN and n <= V.NMAX) then
    return nil, "Tramos: un entero de " .. V.NMIN .. " a " .. V.NMAX
  end
  local vals = { d.hi, d.hj }
  if modo == "dos" then vals[3] = d.hc end
  for i = 1, (modo == "dos") and 3 or 2 do
    if not positivo(vals[i]) then
      return nil, d.sec == "directa" and "Las inercias deben ser mayores que 0" or "Los cantos deben ser mayores que 0"
    end
  end
  if modo ~= "todo" then
    if not positivo(d.Lc) then return nil, "El largo de cartela debe ser mayor que 0" end
    if d.Lc > L * (1 + 1e-9) then return nil, "La cartela es más larga que la barra" end
    if modo == "dos" then
      if 2 * d.Lc > L * (1 + 1e-9) then return nil, "Dos cartelas: largo máximo L/2" end
      if n < 3 and L - 2 * d.Lc > 1e-6 then return nil, "Se necesitan al menos 3 tramos" end
    end
  end
  if d.sec ~= "directa" then
    for i = 1, (modo == "dos") and 3 or 2 do
      local s, msg = C.generar(d.sec, medidas(d, vals[i]))
      if not s then return nil, msg end
    end
  end
  return true
end

-- --------------------------------------------------------------- cortes
local GX = { -0.906179845938664, -0.538469310105683, 0, 0.538469310105683, 0.906179845938664 }
local GW = { 0.236926885056189, 0.478628670499366, 0.568888888888889, 0.478628670499366, 0.236926885056189 }

local function gauss(a, b, partes, fn)
  local paso = (b - a) / partes
  for p = 0, partes - 1 do
    local m, r = a + (p + 0.5) * paso, paso / 2
    for k = 1, 5 do fn(m + r * GX[k], r * GW[k]) end
  end
end

-- trozos de la barra: { a, b, var }
local function piezas(d, L)
  local modo, Lc = d.modo or "todo", d.Lc
  local t = {}
  local function add(a, b, var) if b - a > 1e-6 then t[#t + 1] = { a = a, b = b, var = var } end end
  if modo == "todo" then add(0, L, true)
  elseif modo == "ci" then add(0, min(Lc, L), true); add(min(Lc, L), L, false)
  elseif modo == "cj" then add(0, max(0, L - Lc), false); add(max(0, L - Lc), L, true)
  else
    local a, b = min(Lc, L / 2), max(L - Lc, L / 2)
    add(0, a, true); add(a, b, false); add(b, L, true)
  end
  return t
end

-- Posiciones de los n + 1 cortes. Los extremos de cartela son cortes; el trozo prismatico usa 1
-- tramo (2 si hace falta para que dos cartelas tengan los mismos). Dentro de lo que varia, tramos
-- mas cortos donde el canto es menor (reparto igual de la integral de 1/sqrt(canto)).
function V.cortes(d, L)
  local ps, n = piezas(d, L), d.n
  local nv, const = 0, nil
  for i = 1, #ps do
    if ps[i].var then nv = nv + 1 else const = ps[i] end
  end
  local resto = n
  if const then
    const.n = (nv == 2 and (n - 1) % 2 == 1 and n >= 4) and 2 or 1
    resto = n - const.n
  end
  local k = 0
  for i = 1, #ps do
    local p = ps[i]
    if p.var then
      k = k + 1
      p.n = (nv == 1) and resto or ((k == 1) and math.ceil(resto / 2) or floor(resto / 2))
    end
  end
  local cortes = { 0 }
  for i = 1, #ps do
    local p = ps[i]
    if p.var then
      local M, xs, acc = 160, { p.a }, { 0 }
      local dx = (p.b - p.a) / M
      for q = 1, M do
        local h = magnitud(d, p.a + (q - 0.5) * dx, L)
        if d.sec == "directa" then h = max(h, 1e-30) end
        xs[q + 1], acc[q + 1] = p.a + q * dx, acc[q] + dx / math.sqrt(h)
      end
      local q = 1
      for j = 1, p.n - 1 do
        local t = acc[M + 1] * j / p.n
        while acc[q + 1] < t do q = q + 1 end
        cortes[#cortes + 1] = xs[q] + dx * (t - acc[q]) / (acc[q + 1] - acc[q])
      end
    else
      for j = 1, p.n - 1 do cortes[#cortes + 1] = p.a + (p.b - p.a) * j / p.n end
    end
    cortes[#cortes + 1] = p.b
  end
  return cortes
end

-- -------------------------------------------------------------- rigidez
-- integrales de x^k/I y del momento isostatico de w = 1 por los giros unitarios
local function acumular(S, x, w, inv, L)
  local v = w * inv
  S[1] = S[1] + v
  S[2] = S[2] + v * x
  S[3] = S[3] + v * x * x
  local m0 = x * (L - x) / 2
  S[4] = S[4] + v * m0 * (1 - x / L)
  S[5] = S[5] + v * m0 * x / L
end

local function factores(S, L)
  local f11 = S[1] - 2 * S[2] / L + S[3] / (L * L)
  local f22 = S[3] / (L * L)
  local f12 = S[2] / L - S[3] / (L * L)
  local det = f11 * f22 - f12 * f12
  local kii, kjj, kij = f22 / det, f11 / det, f12 / det
  return { kii = kii, kjj = kjj, kij = kij, mi = kii * S[4] - kij * S[5], mj = kij * S[4] - kjj * S[5],
           -- voladizo empotrado en i: giro por M, giro y flecha por P en j
           tm = S[1], tp = L * S[1] - S[2], vp = L * L * S[1] - 2 * L * S[2] + S[3] }
end

-- barra prismatica por tramos (exacto)
function V.rigidez(tramos, L)
  local S = { 0, 0, 0, 0, 0 }
  for i = 1, #tramos do
    local t = tramos[i]
    gauss(t.a, t.b, 1, function(x, w) acumular(S, x, w, 1 / t.I, L) end)
  end
  return factores(S, L)
end

-- barra de seccion continua (integracion numerica)
function V.exacta(d, L)
  local S = { 0, 0, 0, 0, 0 }
  local ps = piezas(d, L)
  for i = 1, #ps do
    gauss(ps[i].a, ps[i].b, ps[i].var and 12 or 1, function(x, w)
      local _, I = propiedades(d, x, L)
      acumular(S, x, w, 1 / I, L)
    end)
  end
  return factores(S, L)
end

local CLAVES = { "kii", "kjj", "kij", "mi", "mj", "tm", "tp", "vp" }
function V.diferencia(a, b)
  local e = 0
  for i = 1, #CLAVES do
    local k = CLAVES[i]
    e = max(e, abs(a[k] - b[k]) / abs(b[k]))
  end
  return e
end

-- Tramos prismaticos. A: media de 1/A (exacta en axial); h: media de 1/h (curvatura termica).
-- I = media^peso · armonica^(1 - peso), con el peso comun que mejor reproduce la rigidez y el
-- empotramiento de la barra continua (entre la media de I y la media de 1/I).
function V.tramos(d, L)
  local x = V.cortes(d, L)
  local t = {}
  for i = 1, #x - 1 do
    local a, b = x[i], x[i + 1]
    local sI, sF, sA, sh = 0, 0, 0, 0
    gauss(a, b, 4, function(u, w)
      local A, I, h = propiedades(d, u, L)
      sI, sF = sI + w * I, sF + w / I
      if A then sA, sh = sA + w / A, sh + w / h end
    end)
    local l = b - a
    t[i] = { a = a, b = b, media = sI / l, armonica = l / sF }
    if d.sec ~= "directa" then
      t[i].A, t[i].h = l / sA, l / sh
      t[i].ks = C.kappa(d.sec, medidas(d, t[i].h))
    end
  end
  local exacta = V.exacta(d, L)
  local function poner(p)
    for i = 1, #t do t[i].I = t[i].media ^ p * t[i].armonica ^ (1 - p) end
  end
  local mejor, peso = math.huge, 0
  for k = -40, 40 do
    local p = k / 20
    poner(p)
    local e = V.diferencia(V.rigidez(t, L), exacta)
    if e < mejor - 1e-12 then mejor, peso = e, p end
  end
  poner(peso)
  return t, peso
end

-- Error estimado al duplicar los tramos: el error baja como 1/n², asi que el de n es 4/3 de la
-- diferencia entre n y 2n
function V.error(d, L, tramos)
  local doble = {}
  for k, v in pairs(d) do doble[k] = v end
  doble.n = 2 * d.n
  local a = V.rigidez(tramos or V.tramos(d, L), L)
  local b = V.rigidez(V.tramos(doble, L), L)
  return 4 / 3 * V.diferencia(a, b)
end

return V
