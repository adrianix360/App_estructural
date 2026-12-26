-- core/modelo.lua - Datos del sistema dibujado, edición y ejemplos.
--   nudo  = { x, y, nom, t, z, H, q, pg, d, cd }   t: N nudo, T tanque, P presurizado, L nivel constante o chimenea,
--           R cámara rompe presión, D descarga libre (d: boquilla, 0 = extremo del tubo)
--   tramo = { t = "tubo"|"bomba"|"turbina"|"valvula", i, j, nom, ... }   (x, y son solo del dibujo)
--   tubo: L D e f C n, ac = { { nom, K, s, n } }, qr gasto en ruta, v = { { s, z } } vértices, cer
local M = {}
local copia = require("core.mate").copia
M.copia = copia
M.LETRAS = { T = true, P = true, L = true, R = true, D = true }

function M.nuevo()
  return { nom = "Sistema nuevo", nudos = {}, tramos = {}, inc = {}, cond = {}, res = {}, esc = {},
    op = { ley = 1, T = 20, alt = 0, v0 = 1 },
    com = { { 0.05, 5 }, { 0.075, 9 }, { 0.1, 14 }, { 0.15, 26 }, { 0.2, 40 }, { 0.25, 56 }, { 0.3, 74 }, { 0.35, 93 }, { 0.4, 114 }, { 0.45, 136 }, { 0.5, 159 }, { 0.6, 209 } } }
end
function M.K(t) local s = 0; for _, a in ipairs(t.ac or {}) do s = s + a.K * (a.n or 1) end; t.K = s; return s end
local function libre(L, s) for _, o in ipairs(L) do if o.nom == s then return false end end return true end
function M.nudo(m, x, y, t, o)
  t = t or "N"
  local n = { x = x, y = y, t = t, z = 0, H = 100, q = 0, pg = 0, d = 0, cd = 0.98 }
  if t == "T" or t == "P" or t == "R" then n.z = 95 end
  if t == "P" then n.pg = 100 end
  local i = 1
  if M.LETRAS[t] then
    while i <= 26 and not libre(m.nudos, string.char(64 + i)) do i = i + 1 end
    if i <= 26 then n.nom = string.char(64 + i) end
  end
  if not n.nom then i = 1; while not libre(m.nudos, tostring(i)) do i = i + 1 end; n.nom = tostring(i) end
  for k, v in pairs(o or {}) do n[k] = v end
  m.nudos[#m.nudos + 1] = n
  return #m.nudos
end
M.DEF = {
  tubo = { L = 300, D = 0.2, e = 0.000045, f = 0.02, C = 130, n = 0.011, K = 0, qr = 0 },
  bomba = { mod = 1, pt = { { 0.05, 30, 0 } }, P = 20, eta = 0.75, Hb = 20, w = 1, ns = 1, np = 1 },
  turbina = { mod = 1, P = 10, eta = 0.8, Ht = 10 },
  valvula = { tv = 1, D = 0.2, K = 5, p = 200, Q = 0.02 },
}
function M.tramo(m, i, j, t, o)
  t = t or "tubo"
  local b = copia(M.DEF[t])
  b.t, b.i, b.j = t, i, j
  if t == "tubo" then b.ac, b.v = {}, {} end
  local c, p = 1, ({ tubo = "", bomba = "B", turbina = "T", valvula = "V" })[t]
  while not libre(m.tramos, p .. c) do c = c + 1 end
  b.nom = p .. c
  for k, v in pairs(o or {}) do b[k] = copia(v) end
  if t == "tubo" then M.K(b) end
  m.tramos[#m.tramos + 1] = b
  return #m.tramos
end
function M.borrar(m, sn, st)                                -- conjuntos { [id] = true }
  for k, t in ipairs(m.tramos) do if sn[t.i] or sn[t.j] then st[k] = true end end
  local mn, mt, N, T = {}, {}, {}, {}
  for n, o in ipairs(m.nudos) do if not sn[n] then N[#N + 1] = o; mn[n] = #N end end
  for k, t in ipairs(m.tramos) do if not st[k] then t.i, t.j = mn[t.i], mn[t.j]; T[#T + 1] = t; mt[k] = #T end end
  m.nudos, m.tramos = N, T
  local DN = { H = true, p = true, dH = true }
  local function limpia(L, f) local r = {}; for _, q in ipairs(L) do if f(q) then r[#r + 1] = q end end return r end
  local function ref(q) local s = DN[q.k] and mn or mt; if q.id == 0 then return true end; q.id = s[q.id]; if q.id2 then q.id2 = s[q.id2]; if not q.id2 then return false end end return q.id ~= nil end
  m.inc = limpia(m.inc, function(q) q.id = (q.o == "n" and mn or mt)[q.id]; return q.id ~= nil end)
  m.cond, m.res = limpia(m.cond, ref), limpia(m.res, ref)
end
function M.partir(m, k, x, y)                               -- nudo nuevo dentro de un tubo: lo divide según el dibujo
  local t = m.tramos[k]
  local a, b = m.nudos[t.i], m.nudos[t.j]
  local d = (b.x - a.x) ^ 2 + (b.y - a.y) ^ 2
  local f = d > 0 and math.max(0.02, math.min(0.98, ((x - a.x) * (b.x - a.x) + (y - a.y) * (b.y - a.y)) / d)) or 0.5
  local n = M.nudo(m, x, y, "N", { z = a.z + (b.z - a.z) * f })
  local L, qr, u = t.L, t.qr or 0, {}
  for c, v in pairs(t) do if c ~= "i" and c ~= "j" and c ~= "t" and c ~= "nom" then u[c] = copia(v) end end
  u.L, u.qr, u.v, u.ac = L * (1 - f), qr * (1 - f), {}, {}
  local v1, a1 = {}, {}
  for _, p in ipairs(t.v) do if p[1] < L * f then v1[#v1 + 1] = p else u.v[#u.v + 1] = { p[1] - L * f, p[2] } end end
  for _, c in ipairs(t.ac) do if c.s <= f then c.s = c.s / f; a1[#a1 + 1] = c else c.s = (c.s - f) / (1 - f); u.ac[#u.ac + 1] = c end end
  M.tramo(m, n, t.j, "tubo", u)
  t.j, t.L, t.qr, t.v, t.ac = n, L * f, qr * f, v1, a1
  M.K(t)
  return n
end
function M.invertir(t)
  t.i, t.j = t.j, t.i
  if t.t == "tubo" then
    local v = {}
    for i = #t.v, 1, -1 do v[#v + 1] = { t.L - t.v[i][1], t.v[i][2] } end
    t.v = v
    for _, a in ipairs(t.ac) do a.s = 1 - a.s end
  end
end
-- completa datos de documentos de otra versión
function M.completar(g)
  local m = M.nuevo()
  for k, v in pairs(m) do if type(g[k]) ~= type(v) then g[k] = v end end
  for k, v in pairs(m.op) do if type(g.op[k]) ~= type(v) then g.op[k] = v end end
  for _, t in ipairs(g.tramos) do for k, v in pairs(M.DEF[t.t] or {}) do if t[k] == nil then t[k] = copia(v) end end; if t.t == "tubo" then t.ac, t.v = t.ac or {}, t.v or {}; M.K(t) end end
  return g
end

-- ------------------------------------------------------------ ejemplos (dibujo en unidades de rejilla)
local ENT, SAL = { nom = "Entrada de borde recto", K = 0.5, s = 0, n = 1 }, { nom = "Salida a un tanque", K = 1, s = 1, n = 1 }
M.ej = {
  { "Dos tanques con pérdidas locales", function(m)
    local a, b = M.nudo(m, 0, 6, "T", { H = 120, z = 116 }), M.nudo(m, 12, 1, "T", { H = 100, z = 97 })
    M.tramo(m, a, b, "tubo", { L = 850, D = 0.25, e = 0.00015, ac = { ENT, { nom = "Codo 90° estándar", K = 0.9, s = 0.4, n = 2 }, { nom = "Válvula de globo abierta", K = 10, s = 0.7, n = 1 }, SAL } })
  end },
  { "Tres tanques y un nudo", function(m)
    m.op.ley = 5
    local a, b, c = M.nudo(m, 0, 8, "T", { H = 80, z = 77 }), M.nudo(m, 12, 7, "T", { H = 65, z = 62 }), M.nudo(m, 12, 0, "T", { H = 40, z = 37 })
    local n = M.nudo(m, 6, 4, "N", { z = 30 })
    M.tramo(m, a, n, "tubo", { L = 900, D = 0.35, C = 120 }); M.tramo(m, n, b, "tubo", { L = 600, D = 0.25, C = 120 }); M.tramo(m, n, c, "tubo", { L = 1100, D = 0.3, C = 120 })
  end },
  { "Cuatro tanques: hallar dos niveles", function(m)
    m.op.ley = 4
    local a, b, c, d = M.nudo(m, 0, 1, "T", { H = 100, z = 95 }), M.nudo(m, 0, 7, "T", { H = 106, z = 101 }), M.nudo(m, 14, 7, "T", { H = 108, z = 100 }), M.nudo(m, 14, 1, "T", { H = 107, z = 100 })
    local p, q = M.nudo(m, 4, 4, "N", { z = 85 }), M.nudo(m, 10, 4, "N", { z = 85 })
    M.tramo(m, a, p, "tubo", { L = 250, D = 0.45, f = 0.024 }); M.tramo(m, b, p, "tubo", { L = 400, D = 0.3, f = 0.024 }); M.tramo(m, p, q, "tubo", { L = 700, D = 0.4, f = 0.024 })
    M.tramo(m, q, c, "tubo", { L = 350, D = 0.35, f = 0.024 }); M.tramo(m, q, d, "tubo", { L = 450, D = 0.35, f = 0.024 })
    m.inc = { { o = "n", id = c, c = "H" }, { o = "n", id = d, c = "H" } }
    m.cond = { { k = "Q", id = 1, v = 0.25, s = -1 }, { k = "dH", id = c, id2 = d, v = 0.5 } }
  end },
  { "Red de dos mallas (Hazen-Williams)", function(m)
    m.op.ley = 5
    local t = M.nudo(m, 0, 7, "T", { H = 60, z = 56 })
    local n = {}
    for i, p in ipairs({ { 4, 7, 20, 0 }, { 9, 7, 18, 0.03 }, { 14, 7, 16, 0.025 }, { 4, 1, 17, 0.02 }, { 9, 1, 15, 0.035 }, { 14, 1, 14, 0.02 } }) do n[i] = M.nudo(m, p[1], p[2], "N", { z = p[3], q = p[4] }) end
    for _, p in ipairs({ { t, n[1], 300, 0.4 }, { n[1], n[2], 400, 0.3 }, { n[2], n[3], 400, 0.2 }, { n[1], n[4], 350, 0.25 }, { n[2], n[5], 350, 0.2 }, { n[3], n[6], 350, 0.15 }, { n[4], n[5], 400, 0.2 }, { n[5], n[6], 400, 0.15 } }) do
      M.tramo(m, p[1], p[2], "tubo", { L = p[3], D = p[4], C = 130 })
    end
  end },
  { "Serie y paralelo", function(m)
    m.op.ley = 5
    local a, b = M.nudo(m, 0, 6, "T", { H = 50, z = 47 }), M.nudo(m, 15, 3, "T", { H = 28, z = 25 })
    local p, q = M.nudo(m, 4, 4, "N", { z = 20 }), M.nudo(m, 11, 4, "N", { z = 18 })
    local r = M.nudo(m, 7.5, 7, "N", { z = 19 })
    M.tramo(m, a, p, "tubo", { L = 500, D = 0.4 }); M.tramo(m, p, q, "tubo", { L = 600, D = 0.25 }); M.tramo(m, p, r, "tubo", { L = 350, D = 0.2 }); M.tramo(m, r, q, "tubo", { L = 350, D = 0.2 }); M.tramo(m, q, b, "tubo", { L = 450, D = 0.35 })
  end },
  { "Bombeo entre tanques", function(m)
    local a, b = M.nudo(m, 0, 1, "T", { H = 10, z = 7 }), M.nudo(m, 14, 7, "T", { H = 42, z = 39 })
    local p, q = M.nudo(m, 4, 1, "N", { z = 11 }), M.nudo(m, 7, 1, "N", { z = 11 })
    M.tramo(m, a, p, "tubo", { L = 12, D = 0.25, e = 0.00015, ac = { { nom = "Válvula de pie con colador", K = 2.5, s = 0, n = 1 }, { nom = "Codo 90° estándar", K = 0.9, s = 0.5, n = 1 } } })
    M.tramo(m, p, q, "bomba", { mod = 1, pt = { { 0, 58, 0 }, { 0.04, 54, 0.68 }, { 0.08, 43, 0.8 }, { 0.12, 24, 0.66 } } })
    M.tramo(m, q, b, "tubo", { L = 900, D = 0.25, e = 0.00015, ac = { { nom = "Válvula de retención", K = 2.5, s = 0.02, n = 1 }, { nom = "Codo 45°", K = 0.42, s = 0.5, n = 3 }, SAL } })
  end },
  { "Sifón: presión mínima en la cumbre", function(m)
    local a, b = M.nudo(m, 0, 5, "T", { H = 50, z = 48 }), M.nudo(m, 12, 1, "D", { z = 40 })
    M.tramo(m, a, b, "tubo", { L = 60, D = 0.2, e = 0.0001, ac = { ENT, { nom = "Codo 90° estándar", K = 0.9, s = 1 / 3, n = 2 } }, v = { { 20, 54 } } })
  end },
  { "Ramales: diámetros para caudales dados", function(m)
    local a = M.nudo(m, 0, 6, "T", { H = 75, z = 72 })
    local p, q = M.nudo(m, 5, 5, "N", { z = 50 }), M.nudo(m, 10, 5, "N", { z = 48 })
    local c, d, e = M.nudo(m, 5, 1, "T", { H = 60, z = 57 }), M.nudo(m, 10, 1, "T", { H = 52, z = 49 }), M.nudo(m, 15, 5, "T", { H = 55, z = 52 })
    M.tramo(m, a, p, "tubo", { L = 500, D = 0.35 }); M.tramo(m, p, q, "tubo", { L = 400, D = 0.3 }); M.tramo(m, p, c, "tubo", { L = 300, D = 0.2 }); M.tramo(m, q, d, "tubo", { L = 350, D = 0.2 }); M.tramo(m, q, e, "tubo", { L = 450, D = 0.2 })
    m.inc = { { o = "t", id = 3, c = "D" }, { o = "t", id = 4, c = "D" }, { o = "t", id = 5, c = "D" } }
    m.cond = { { k = "Q", id = 3, v = 0.04, s = 1 }, { k = "Q", id = 4, v = 0.03, s = 1 }, { k = "Q", id = 5, v = 0.025, s = 1 } }
  end },
  { "Reductora, gasto en ruta y boquilla", function(m)
    local a = M.nudo(m, 0, 7, "T", { H = 150, z = 147 })
    local p, q, r = M.nudo(m, 4, 5, "N", { z = 80 }), M.nudo(m, 7, 5, "N", { z = 80 }), M.nudo(m, 11, 5, "N", { z = 75, q = 0.01 })
    local d = M.nudo(m, 15, 2, "D", { z = 70, d = 0.05 })
    M.tramo(m, a, p, "tubo", { L = 800, D = 0.2 }); M.tramo(m, p, q, "valvula", { tv = 3, D = 0.2, K = 0, p = 300 })
    M.tramo(m, q, r, "tubo", { L = 600, D = 0.2, qr = 0.012 }); M.tramo(m, r, d, "tubo", { L = 200, D = 0.1 })
  end },
  { "Turbina entre dos embalses", function(m)
    local a, b = M.nudo(m, 0, 7, "T", { H = 210, z = 204 }), M.nudo(m, 14, 1, "T", { H = 150, z = 147 })
    local p, q = M.nudo(m, 7, 2, "N", { z = 146 }), M.nudo(m, 10, 2, "N", { z = 146 })
    M.tramo(m, a, p, "tubo", { L = 700, D = 0.6, e = 0.0002, ac = { ENT } }); M.tramo(m, p, q, "turbina", { mod = 1, P = 300, eta = 0.85 }); M.tramo(m, q, b, "tubo", { L = 40, D = 0.6, e = 0.0002, ac = { SAL } })
  end },
}
function M.ejemplo(i) local m = M.nuevo(); m.nom = M.ej[i][1]; M.ej[i][2](m); return m end
return M
