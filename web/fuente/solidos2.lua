-- solidos2.lua - Plantillas «Mecánica del Sólido II»: el puente de cartón del proyecto del curso IC-0610 (UCR).
-- Los 15 tipos de armadura son los de Ressler (2001), Designing and Building File-Folder Bridges, sección 1.
-- Requisitos del enunciado: longitud 700 ± 50 mm, altura 150 ± 10 mm, paneles inferiores de 100 ± 10 mm y
-- cuatro cargas P/4 en los nodos inferiores del centro. Se carga en Estructural después de union.lua.
--   SOLIDOS2.generar(id, v) -> modelo | motivo     v = { n, a (mm), h (mm), h1 (mm), p (kgf), e (mm), E (MPa) }
--   SOLIDOS2.tipos[i] = { id, nombre, paneles posibles, altura del primer nodo superior }
local E, H, U, M = require("ui.estado"), require("ui.herramientas"), require("ui.unidades"), require("core.modelo")
local floor, min, max = math.floor, math.min, math.max
local GRUPO, KGF, MM = "Mecánica del Sólido II", 9.80665e-3, 1e-3

local tipos = {
  { "pratt", "Pratt", { 6, 7, 8 } }, { "howe", "Howe", { 6, 7, 8 } }, { "warren", "Warren", { 6, 7, 8 } },
  { "warrenv", "Warren con montantes", { 6, 8 } }, { "parker", "Parker", { 6, 7, 8 }, 95 }, { "camel", "Camelback", { 6, 7, 8 }, 95 },
  { "bow", "Bowstring", { 6, 7, 8 } }, { "k", "Armadura K", { 6, 7, 8 }, 95 }, { "waddell", "Waddell «A»", { 6, 8 } },
  { "fink", "Fink", { 8 } }, { "pratt2", "Pratt de doble intersección", { 6, 7, 8 } }, { "warren2", "Warren de doble intersección", { 6, 7, 8 } },
  { "celosia", "Celosía", { 6, 7, 8 } }, { "balt", "Baltimore", { 6, 8 } }, { "penn", "Pennsylvania", { 8 }, 110 },
}

-- ------------------------------------------------------------ geometría: i va de 0 a n; medidas en metros
local G = {}
local function lazo(s, f) for i = 1, s.n - 1 do f(i) end end
-- cuerda superior de 1 a n-1 con postes inclinados en las puntas; alt(i) = altura del nodo i
local function arriba(s, alt)
  lazo(s, function(i) s.T[i] = s.nodo(i, alt(i)) end)
  s.b(s.B[0], s.T[1]); s.b(s.T[s.n - 1], s.B[s.n])
  for i = 2, s.n - 1 do s.b(s.T[i - 1], s.T[i]) end
end
local function plano(s) arriba(s, function() return s.h end) end
local function montantes(s) lazo(s, function(i) s.b(s.B[i], s.T[i]) end) end
-- diagonales de los paneles interiores hacia el centro (baja: Pratt; si no, Howe); el panel central lleva las dos
local function diagonales(s, baja)
  for i = 1, s.n - 2 do
    local q = 2 * i + 1 - s.n                       -- < 0 a la izquierda, 0 en el panel central
    if q == 0 or (q < 0) == baja then s.b(s.T[i], s.B[i + 1]) end
    if q == 0 or (q > 0) == baja then s.b(s.B[i], s.T[i + 1]) end
  end
end
-- parábola que pasa por el primer nodo superior (h1 en la posición i0) y llega a h en el centro
local function curva(s, h1, i0)
  local c, k = s.n / 2, floor(s.n / 2)
  local t = (c - k) ^ 2
  return function(i) return s.h - (s.h - h1) * ((c - i) ^ 2 - t) / ((c - i0) ^ 2 - t) end
end
function G.pratt(s) plano(s); montantes(s); diagonales(s, true) end
function G.howe(s) plano(s); montantes(s); diagonales(s, false) end
function G.parker(s) arriba(s, curva(s, s.h1, 1)); montantes(s); diagonales(s, true) end
function G.camel(s)                                 -- cinco pendientes: dos postes, dos tramos inclinados y uno plano
  local k = s.n > 6 and 3 or 2
  arriba(s, function(i) return s.h1 + (s.h - s.h1) * (min(i, s.n - i, k) - 1) / (k - 1) end)
  montantes(s); diagonales(s, true)
end
function G.bow(s)                                   -- la cuerda superior nace en los apoyos; aspas en los paneles interiores
  arriba(s, curva(s, 0, 0)); montantes(s)
  for i = 1, s.n - 2 do s.b(s.T[i], s.B[i + 1]); s.b(s.B[i], s.T[i + 1]) end
end
function G.warren(s)
  for i = 1, s.n do s.T[i] = s.nodo(i - 0.5, s.h); s.b(s.B[i - 1], s.T[i]); s.b(s.T[i], s.B[i]) end
  for i = 2, s.n do s.b(s.T[i - 1], s.T[i]) end
end
function G.warrenv(s)
  plano(s); montantes(s)
  for i = 1, s.n - 2 do if i % 2 == 1 then s.b(s.T[i], s.B[i + 1]) else s.b(s.B[i], s.T[i + 1]) end end
end
function G.k(s)
  local n, f = s.n, curva(s, s.h1, 0)
  for i = 0, n do s.T[i] = s.nodo(i, f(i)); if i > 0 then s.b(s.T[i - 1], s.T[i]) end end
  s.b(s.B[0], s.T[0]); s.b(s.B[n], s.T[n])
  local C = {}
  lazo(s, function(i) C[i] = s.nodo(i, f(i) / 2); s.b(s.B[i], C[i]); s.b(C[i], s.T[i]) end)
  for i = 0, floor(n / 2) - 1 do                    -- la punta de cada K mira al centro
    for _, q in ipairs({ { i, i + 1 }, { n - i, n - i - 1 } }) do s.b(s.B[q[1]], C[q[2]]); s.b(s.T[q[1]], C[q[2]]) end
  end
  if n % 2 == 1 then local i = (n - 1) / 2; s.b(s.T[i], s.B[i + 1]); s.b(s.B[i], s.T[i + 1]) end
end
function G.waddell(s)
  local c = s.n / 2
  arriba(s, function(i) return s.h * min(i, s.n - i) / c end); montantes(s)
  for i = 1, c - 1 do s.b(s.T[i], s.B[i + 1]); s.b(s.T[s.n - i], s.B[s.n - i - 1]) end
end
function G.fink(s)
  for i = 0, 8 do s.T[i] = s.nodo(i, s.h); s.b(s.B[i], s.T[i]); if i > 0 then s.b(s.T[i - 1], s.T[i]) end end
  for i = 1, 4 do s.b(s.T[0], s.B[i]); s.b(s.T[8], s.B[8 - i]) end
  for _, i in ipairs({ 2, 3, 5, 6 }) do s.b(s.T[4], s.B[i]) end
end
function G.pratt2(s)                                -- cada diagonal cruza dos paneles
  local n = s.n
  plano(s); montantes(s)
  s.b(s.T[1], s.B[2]); s.b(s.T[n - 1], s.B[n - 2])
  for i = 1, n - 3 do if i + 2 <= n / 2 + 1 then s.b(s.T[i], s.B[i + 2]); s.b(s.T[n - i], s.B[n - i - 2]) end end
end
function G.warren2(s)
  plano(s); s.b(s.B[1], s.T[1]); s.b(s.B[s.n - 1], s.T[s.n - 1])
  for i = 1, s.n - 2 do s.b(s.T[i], s.B[i + 1]); s.b(s.B[i], s.T[i + 1]) end
end
function G.celosia(s)
  local n = s.n
  plano(s); s.b(s.B[1], s.T[1]); s.b(s.B[n - 1], s.T[n - 1])
  for i = 1, n - 3 do s.b(s.T[i], s.B[i + 2]); s.b(s.B[i], s.T[i + 2]) end
  for _, q in ipairs({ { 1, 2 }, { n - 1, n - 2 } }) do s.b(s.T[q[1]], s.B[q[2]]); s.b(s.B[q[1]], s.T[q[2]]) end
end
-- paneles dobles, cada uno con un nodo a media diagonal del que cuelga el nodo inferior intermedio
local function subdividida(s, h1)
  local n, D = s.n, {}
  for i = 2, n - 2, 2 do s.T[i] = s.nodo(i, (i == 2 or i == n - 2) and h1 or s.h); s.b(s.B[i], s.T[i]); if i > 2 then s.b(s.T[i - 2], s.T[i]) end end
  local function parte(a, b, i) D[i] = D[i] or s.nodo(i, s.y(a) / 2 + s.y(b) / 2); s.b(a, D[i]); s.b(D[i], b) end
  parte(s.B[0], s.T[2], 1); parte(s.T[n - 2], s.B[n], n - 1)
  for i = 2, n - 4, 2 do
    local q = 2 * i + 2 - n
    if q <= 0 then parte(s.T[i], s.B[i + 2], i + 1) end
    if q >= 0 then parte(s.B[i], s.T[i + 2], i + 1) end
  end
  for i = 1, n - 1, 2 do
    s.b(s.B[i], D[i])
    if i == 1 or i == n - 1 then s.b(D[i], s.B[i == 1 and 2 or n - 2])
    elseif 2 * i ~= n then s.b(D[i], s.B[2 * i < n and i - 1 or i + 1]) end
  end
end
function G.balt(s) subdividida(s, s.h) end
function G.penn(s) subdividida(s, s.h1) end

-- ------------------------------------------------------------ modelo
local function cargados(n)                          -- los cuatro del centro; si hay nodo central, queda libre
  local c = floor(n / 2)
  if n % 2 == 1 then return { c - 1, c, c + 1, c + 2 } end
  return { c - 2, c - 1, c + 1, c + 2 }
end
local function num(x) return (string.format("%.4g", x)) end
local function generar(id, v)
  local t
  for _, q in ipairs(tipos) do if q[1] == id then t = q end end
  local n, a, h = v.n, v.a, v.h
  local lo, hi = max(90, 650 / n), min(110, 750 / n)
  if a < lo - 1e-6 or a > hi + 1e-6 then
    return "Con " .. n .. " paneles, cada uno debe medir entre " .. num(math.ceil(lo * 10 - 1e-6) / 10) .. " y " .. num(floor(hi * 10 + 1e-6) / 10) .. " mm para que el puente mida entre 650 y 750 mm"
  end
  if h < 140 - 1e-6 or h > 160 + 1e-6 then return "La altura debe estar entre 140 y 160 mm" end
  if t[4] and (v.h1 < 20 or v.h1 > h) then return "La altura del primer nodo superior debe estar entre 20 mm y la altura del puente" end
  local m = M.nuevo()
  m.nom = "Puente " .. t[2]
  m.mats = { { nom = "Cartón", E = (v.E or CARTON.E) * 1e3, nu = 0.3, g = 7, al = 1e-5 } }
  m.secs = { { nom = "Barra de cartón", forma = "datos", A = 12e-6, I = 2e-10, h = 0.01, mat = 1 } }
  m.casos = { { nom = "Carga P", tipo = "CT", pp = 0 } }
  m.combos = {}
  m.op.pd.f = { 1 }
  m.paso = 0.01
  local s = { n = n, h = h * MM, h1 = t[4] and v.h1 * MM, B = {}, T = {} }
  function s.nodo(i, y) return M.nudo(m, i * a * MM, y) end
  function s.y(k) return m.nudos[k].y end
  function s.b(i, j) M.barra(m, i, j, 1, { biela = true }) end
  local x = {}
  for i = 0, n do s.B[i] = s.nodo(i, 0); x[i + 1] = i * a * MM; if i > 0 then s.b(s.B[i - 1], s.B[i]) end end
  G[id](s)
  m.nudos[s.B[0]].ap, m.nudos[s.B[n]].ap = { 1, 1, 0 }, { 0, 1, 0 }
  for _, i in ipairs(cargados(n)) do m.cn[#m.cn + 1] = { c = 1, n = s.B[i], f = { 0, -(v.p == 0 and 1 or v.p) * KGF / 4, 0 } } end
  m.carton = CARTON.nuevo(); m.carton.e = v.e or m.carton.e
  local mal = CARTON.repartir(m, 1, { tubo = CARTON.tubo["10x10"], tira = { t = "tiras", a = 3, n = 2 } })   -- tubos a compresión y tiras a tensión
  if mal then return mal end
  if v.p == 0 then m.cn = {} end
  m.ejes = { x = x, y = { 0, s.h } }
  m.uni = "kgf-mm"
  return m
end
SOLIDOS2 = { tipos = tipos, generar = generar, grupo = GRUPO }

-- el puente se abre en kgf y mm, las unidades del enunciado
local abrir = E.abrir
function E.abrir(m)
  if m.uni then U.set(m.uni); m.uni = nil end
  return abrir(m)
end

for _, t in ipairs(tipos) do
  local id, P = t[1], t[3]
  H.plantillas[#H.plantillas + 1] = { GRUPO .. ": " .. t[2], function()
    local ops, r = {}, {}
    local n = P[1]
    for i, x in ipairs(P) do ops[i] = tostring(x); if x == 7 or P[#P] == 8 and #P < 3 then n = x end end
    if #P > 1 then local k = 1; for i, x in ipairs(P) do if x == n then k = i end end; r[1] = { id = "n", etq = "Paneles de abajo", tipo = "opcion", opciones = ops, valor = k } end
    r[#r + 1] = { id = "a", etq = "Largo de cada panel (mm)", valor = n == 8 and 90 or 100, min = 1 }
    r[#r + 1] = { id = "h", etq = "Altura del puente (mm)", valor = 150, min = 1 }
    if t[4] then r[#r + 1] = { id = "h1", etq = "Altura del primer nodo superior (mm)", valor = t[4], min = 1 } end
    r[#r + 1] = { id = "p", etq = "P en una armadura (kgf)", valor = 1, min = 0 }
    r[#r + 1] = { id = "e", etq = "Espesor de la lámina (mm)", valor = CARTON.e, min = 0.01, max = 2 }
    r[#r + 1] = { id = "E", etq = "Módulo de elasticidad E (MPa)", valor = CARTON.E, min = 1, max = 1e6 }
    return r
  end, function(v)
    return generar(id, { n = P[v.n or 1], a = v.a, h = v.h, h1 = v.h1, p = v.p, e = v.e, E = v.E })
  end }
end
