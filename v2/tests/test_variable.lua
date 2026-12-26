-- test_variable.lua - Seccion variable: contra integracion numerica fina, convergencia, cargas,
-- barras al reves e inclinadas, deshacer, biblioteca, metodos y dialogo.
-- Uso: desde la raiz, tras `python -I tools/build.py --no-tns`. PNG en build/png/var_NN_*.png
local mock = dofile("tests/mock_nspire.lua")
local env = mock.load_app("build/app.lua")

local fails, checks = 0, 0
local function check(cond, msg)
  checks = checks + 1
  if not cond then
    fails = fails + 1
    if fails <= 60 then print("FALLO: " .. tostring(msg)) end
  end
end
local function eq(a, b, msg) check(a == b, (msg or "eq") .. ": esperado " .. tostring(b) .. ", obtenido " .. tostring(a)) end
local function near(a, b, msg, tol)
  tol = tol or 1e-9
  check(type(a) == "number" and math.abs(a - b) <= tol * math.max(1, math.abs(b)),
    (msg or "near") .. ": esperado " .. tostring(b) .. ", obtenido " .. tostring(a))
end
-- error relativo (b ~= 0)
local function rel(a, b, tol, msg)
  check(math.abs(a / b - 1) <= tol, msg .. ": " .. string.format("%.4f%% > %.4f%%", 100 * math.abs(a / b - 1), 100 * tol))
end

local ED = env.require("ui.modelo_ed")
local V = env.require("ui.vista")
local D = env.require("ui.dialogo")
local H = env.require("ui.herramientas")
local Res = env.require("ui.resultados")
local Mem = env.require("ui.memoria")
local U = env.require("ui.unidades")
local S = env.require("core.solver")
local VAR = env.require("core.variable")
local VD = env.require("ui.variable")

local function key(k) mock.key(k) end
local function typed(s) for c in s:gmatch(".") do mock.key(c) end end
key("escape")

local E, b = 2e8, 0.3
local RECT = { b = b }
local function datos(t)
  local d = { sec = "rect", dims = RECT, forma = "lineal", modo = "todo", n = 8, Lc = 1.5 }
  for k, v in pairs(t) do d[k] = v end
  return d
end

local function nuevo_m(nodos, barras, extra)
  local m = ED.nuevo()
  for _, n in ipairs(nodos) do ED.agregar_nodo(m, n[1], n[2]) end
  for _, q in ipairs(barras) do
    local e = ED.agregar_barra(m, q[1], q[2], ED.PROPS_DEFECTO)
    for k, v in pairs(q) do if type(k) == "string" then m.barras[e][k] = v end end
  end
  if extra then extra(m) end
  return m
end
local function w(m, e, q) assert(ED.agregar_carga_barra(m, e, { t = "w", a = 0, b = ED.longitud(m, e), w1 = q, w2 = q, dir = "GY" })) end
local function ap(m, i, t) ED.set_apoyo_tipo(m, i, t) end
local function carga(m, e, c) assert(ED.agregar_carga_barra(m, e, c)) end
local function resolver(m)
  local res, err = S.resolver(ED.calculo(m))
  if not res then error("no resuelve: " .. err.msg, 2) end
  return res
end
local function variar(m, e, d)
  local info, msg = ED.seccion_variable(m, e, d)
  if not info then error("seccion_variable: " .. tostring(msg), 2) end
  return info
end

-- ------------------------------------------- solucion exacta independiente
-- canto escrito aqui aparte del modulo; Simpson fino por trozos
local function simpson(f, a, c, n)
  local h = (c - a) / n
  local s = f(a) + f(c)
  for i = 1, n - 1 do s = s + f(a + i * h) * ((i % 2 == 1) and 4 or 2) end
  return s * h / 3
end
local function integrar(f, puntos)
  local s = 0
  for i = 1, #puntos - 1 do
    if puntos[i + 1] - puntos[i] > 1e-12 then s = s + simpson(f, puntos[i], puntos[i + 1], 2000) end
  end
  return s
end
local L = 6
local function lineal(x) return 0.9 - 0.6 * x / L end
local function parab(x) return 0.4 + 0.6 * (x / L) ^ 2 end
local function cart(f, hi, hj, hc, Lc)
  return function(x)
    if x < Lc then return hc + (hi - hc) * f(1 - x / Lc) end
    if x > L - Lc then return hc + (hj - hc) * f(1 - (L - x) / Lc) end
    return hc
  end
end
local function r1(r) return r end
local function r2(r) return r * r end
local CASOS = {
  { "lineal 3:1", datos({ hi = 0.9, hj = 0.3 }), lineal, { 0, L }, 0.037 },
  { "parabolico", datos({ hi = 0.4, hj = 1.0, forma = "parab" }), parab, { 0, L }, 0.010 },
  { "dos cartelas rectas", datos({ hi = 0.8, hj = 0.8, hc = 0.4, modo = "dos", Lc = 1.8 }),
    cart(r1, 0.8, 0.8, 0.4, 1.8), { 0, 1.8, L - 1.8, L }, 0.011 },
  { "dos cartelas parabolicas", datos({ hi = 0.8, hj = 0.7, hc = 0.4, modo = "dos", Lc = 1.8, forma = "parab" }),
    cart(r2, 0.8, 0.7, 0.4, 1.8), { 0, 1.8, L - 1.8, L }, 0.009 },
  { "cartela en i", datos({ hi = 0.8, hj = 0.4, modo = "ci", Lc = 1.5 }),
    function(x) if x < 1.5 then return 0.4 + 0.4 * (1 - x / 1.5) end return 0.4 end, { 0, 1.5, L }, 0.0035 },
  { "cartela en j", datos({ hi = 0.4, hj = 0.8, modo = "cj", Lc = 2.4 }),
    function(x) if x > 3.6 then return 0.4 + 0.4 * (x - 3.6) / 2.4 end return 0.4 end, { 0, 3.6, L }, 0.0035 },
}

-- integrales de la barra continua
local function exacta(h, pts)
  local function I(x) return b * h(x) ^ 3 / 12 end
  local function J(f) return integrar(function(x) return f(x) / (E * I(x)) end, pts) end
  local f11 = J(function(x) return (1 - x / L) ^ 2 end)
  local f22 = J(function(x) return (x / L) ^ 2 end)
  local f12 = J(function(x) return (1 - x / L) * x / L end)
  local det = f11 * f22 - f12 * f12
  local q = { kii = f22 / det, kjj = f11 / det, kij = f12 / det }
  local g1 = J(function(x) return x * (L - x) / 2 * (1 - x / L) end)
  local g2 = J(function(x) return x * (L - x) / 2 * x / L end)
  q.mi, q.mj = q.kii * g1 - q.kij * g2, q.kij * g1 - q.kjj * g2
  -- voladizo empotrado en i: P abajo en j
  q.vP = J(function(x) return (L - x) ^ 2 end)
  q.tP = J(function(x) return L - x end)
  q.tM = J(function() return 1 end)
  return q
end

local function viga(d, hacer)
  local m = nuevo_m({ { 0, 0 }, { L, 0 } }, { { 1, 2, E = E } }, hacer)
  variar(m, 1, d)
  return m
end

-- resultados del solver sobre la barra dividida
local function medir(d)
  local q = {}
  local function emp(m) ap(m, 1, "empotrado"); ap(m, 2, "empotrado") end
  local m = viga(d, function(mm) emp(mm); ED.set_asentamiento(mm, 1, 0, 0, 1) end)
  local r = resolver(m); q.kii, q.kij = r.reac[1].mz, r.reac[2].mz
  m = viga(d, function(mm) emp(mm); ED.set_asentamiento(mm, 2, 0, 0, 1) end)
  r = resolver(m); q.kjj = r.reac[2].mz
  rel(r.reac[1].mz, q.kij, 1e-7, "reciprocidad")
  m = viga(d, function(mm) emp(mm); w(mm, 1, -1) end)
  r = resolver(m); q.mi, q.mj = r.reac[1].mz, -r.reac[2].mz
  q.mj = -math.abs(q.mj)
  m = viga(d, function(mm) ap(mm, 1, "empotrado"); ED.set_carga_nodo(mm, 2, 0, -1, 0) end)
  r = resolver(m); q.vP, q.tP = -r.d[2].uy, -r.d[2].rz
  m = viga(d, function(mm) ap(mm, 1, "empotrado"); ED.set_carga_nodo(mm, 2, 0, 0, 1) end)
  r = resolver(m); q.tM = r.d[2].rz
  return q
end

print("-- contra la solucion exacta (8 tramos) y convergencia")
for _, c in ipairs(CASOS) do
  local nom, d, h, pts, tol = c[1], c[2], c[3], c[4], c[5]
  local ex = exacta(h, pts)
  -- el canto del modulo es el escrito aqui
  for i = 0, 60 do near(VAR.valor(d, L * i / 60, L), h(L * i / 60), nom .. ": canto", 1e-9) end
  local med = medir(d)
  local peor = 0
  for _, k in ipairs({ "kii", "kjj", "kij", "mi", "mj" }) do
    rel(med[k], ex[k], tol, nom .. " " .. k)
    peor = math.max(peor, math.abs(med[k] / ex[k] - 1))
  end
  for _, k in ipairs({ "vP", "tP", "tM" }) do rel(med[k], ex[k], tol, nom .. " voladizo " .. k) end
  -- la estimacion del dialogo frente al error real
  local est = VAR.error(d, L)
  check(est > 0.7 * peor and est < 1.5 * peor, nom .. string.format(": estimado %.4f%% real %.4f%%", 100 * est, 100 * peor))
  -- convergencia
  local e = {}
  for _, n in ipairs({ 4, 8, 16 }) do
    local dn = datos(d); dn.n = n
    local t = VAR.tramos(dn, L)
    eq(#t, n, nom .. ": " .. n .. " tramos")
    local r = VAR.rigidez(t, L)
    e[n] = VAR.diferencia(r, VAR.exacta(dn, L))
  end
  check(e[8] < e[4] / 2 and e[16] < e[8] / 2.5, nom .. string.format(": converge %.3g %.3g %.3g", e[4], e[8], e[16]))
  print(string.format("   %-26s n=4 %.3f%%  n=8 %.3f%%  n=16 %.3f%%  (solver %.3f%%)", nom,
    100 * e[4], 100 * e[8], 100 * e[16], 100 * peor))
end

-- ------------------------------------------- referencias de libro y formas cerradas
print("-- referencias")
do
  -- prismatica: k = 4, transporte 0.5, empotramiento wL²/12 (tablas de vigas acarteladas, r = 0)
  local d = datos({ hi = 0.5, hj = 0.5, hc = 0.5, modo = "dos", Lc = 1.2 })
  local Ic = b * 0.5 ^ 3 / 12
  local q = medir(d)
  near(q.kii * L / (E * Ic), 4, "k prismatica", 1e-7); near(q.kij / q.kii, 0.5, "transporte", 1e-7)
  near(q.mi / L ^ 2, 1 / 12, "empotramiento", 1e-7); near(VAR.error(d, L), 0, "prismatica: error 0", 1e-7)
  -- canto lineal hi -> r·hi: ∫dx/I = L (r+1)/(2 r² I_i)
  for _, r in ipairs({ 0.5, 2, 3 }) do
    local dl = datos({ hi = 0.4, hj = 0.4 * r, n = 16 })
    local teo = L * (r + 1) / (2 * r * r * b * 0.4 ^ 3 / 12 * E)
    rel(medir(dl).tM, teo, 0.0095, "forma cerrada r=" .. r)
  end
  -- acartelada simetrica: mas rigida que la prismatica del centro, mas transporte y empotramiento
  local ant
  for _, hi in ipairs({ 0.5, 0.65, 0.8, 1.0 }) do
    local t = medir(datos({ hi = hi, hj = hi, hc = 0.5, modo = "dos", Lc = 1.2 }))
    local v = { t.kii * L / (E * Ic), t.kij / t.kii, t.mi / L ^ 2 }
    near(t.kii, t.kjj, "simetrica", 1e-6); near(t.mi, -t.mj, "simetrica: empotramiento", 1e-6)
    if ant then check(v[1] > ant[1] and v[2] > ant[2] and v[3] > ant[3], "crece con la cartela " .. hi) end
    ant = v
  end
end

-- ------------------------------------------------------------- solo inercias
print("-- solo inercias y EI relativo")
do
  local d = { sec = "directa", hi = 8e-4, hj = 1e-4, forma = "lineal", modo = "todo", n = 8 }
  near(VAR.valor(d, 0, L), 8e-4, "I en i"); near(VAR.valor(d, L, L), 1e-4, "I en j")
  near(VAR.valor(d, L / 2, L), 3.375e-4, "canto equivalente lineal")
  local m = nuevo_m({ { 0, 0 }, { L, 0 } }, { { 1, 2 } }, function(mm)
    ap(mm, 1, "empotrado"); ED.set_carga_nodo(mm, 2, 0, -10, 0) end)
  local A = m.barras[1].A
  variar(m, 1, d)
  for e = 1, 8 do eq(m.barras[e].A, A, "A no cambia"); eq(m.barras[e].h, nil, "sin canto") end
  check(m.barras[1].I > m.barras[8].I, "I baja hacia j")
  local ex = 10 * integrar(function(x) return (L - x) ^ 2 / (200e6 * VAR.valor(d, x, L)) end, { 0, L })
  rel(-resolver(m).d[2].uy, ex, 0.025, "flecha con solo inercias")
  local mr = nuevo_m({ { 0, 0 }, { L, 0 } }, { { 1, 2, rel = true, EI = 1 } }, function(mm)
    ap(mm, 1, "empotrado"); ED.set_carga_nodo(mm, 2, 0, -10, 0) end)
  local mal, msg = ED.seccion_variable(mr, 1, datos({ hi = 0.6, hj = 0.3 }))
  check(not mal and msg:find("Solo inercias"), "EI relativo + seccion: " .. tostring(msg))
  eq(#mr.barras, 1, "sin tocar")
  variar(mr, 1, { sec = "directa", hi = 8, hj = 1, forma = "lineal", modo = "todo", n = 8 })
  check(mr.barras[1].rel and mr.barras[1].EI > mr.barras[8].EI, "EI relativo por tramo")
  local rr = resolver(mr)
  rel(-rr.d[2].uy, 10 * integrar(function(x)
    return (L - x) ^ 2 / VAR.valor({ sec = "directa", hi = 8, hj = 1, forma = "lineal" }, x, L) end, { 0, L }), 0.025,
    "flecha ×1/EI")
end

-- ------------------------------------------------------------------ motivos
print("-- motivos")
do
  local d = datos({ hi = 0.6, hj = 0.3 })
  local function motivo(t, dd, patron)
    local m = nuevo_m({ { 0, 0 }, { 6, 0 } }, { { 1, 2 } })
    for k, v in pairs(t) do m.barras[1][k] = v end
    local r, msg = ED.seccion_variable(m, 1, dd or d)
    check(not r and msg and msg:find(patron, 1, true), patron .. ": " .. tostring(msg))
    eq(#m.barras, 1, patron .. ": sin tocar"); eq(#m.nodos, 2, patron .. ": nodos")
  end
  motivo({ tipo = "cercha" }, nil, "Cercha")
  motivo({ tipo = "resorte", k = 100 }, nil, "resorte")
  motivo({ tipo = "rigida" }, nil, "rígida")
  motivo({}, datos({ hi = 0.6, hj = 0.3, n = 1 }), "Tramos")
  motivo({}, datos({ hi = 0.6, hj = 0.3, n = 17 }), "Tramos")
  motivo({}, datos({ hi = 0.6, hj = 0.3, n = 2.5 }), "Tramos")
  motivo({}, datos({ hi = 0, hj = 0.3 }), "cantos")
  motivo({}, datos({ hi = 0.6, hj = 0.3, modo = "ci", Lc = 7 }), "más larga")
  motivo({}, datos({ hi = 0.6, hj = 0.3, hc = 0.3, modo = "dos", Lc = 4 }), "L/2")
  motivo({}, datos({ hi = 0.6, hj = 0.6, hc = 0.3, modo = "dos", n = 2 }), "al menos 3")
  motivo({}, { sec = "i", dims = { bf = 0.2, tf = 0.2, tw = 0.01 }, hi = 0.6, hj = 0.3, forma = "lineal", n = 4 }, "alas")
  local m = nuevo_m({ { 0, 0 }, { 6, 0 }, { 3, 0 } }, { { 1, 2 } })
  local r, msg = ED.seccion_variable(m, 1, datos({ hi = 0.6, hj = 0.6, modo = "todo" }))
  check(not r and msg:find("nodo 3"), "nodo sobre la barra: " .. tostring(msg))
  eq(#m.barras, 1, "sin tocar")
end

-- ------------------------------------------- cargas, numeracion, al reves, inclinada
print("-- cargas")
-- barra inclinada isostatica con todas las cargas; rev = dibujada de j a i
local function con_cargas(rev)
  local nodos = { { 1, 1 }, { 5, 4 } }
  local m = nuevo_m(nodos, { rev and { 2, 1 } or { 1, 2 } }, function(mm)
    ap(mm, 1, "articulado"); ap(mm, 2, "rodilloX")
    local function a(x) return rev and 5 - x or x end
    local function tramo(c, x0, x1, w1, w2)
      if rev then c.a, c.b, c.w1, c.w2 = 5 - x1, 5 - x0, w2, w1 else c.a, c.b, c.w1, c.w2 = x0, x1, w1, w2 end
      carga(mm, 1, c)
    end
    carga(mm, 1, { t = "P", a = a(1.3), p = -7, dir = "GY" })
    carga(mm, 1, { t = "P", a = a(2.5), p = 4, dir = "GX" })          -- cae en un corte
    carga(mm, 1, { t = "Pi", a = a(3.1), p = 6, ang = -60 })
    carga(mm, 1, { t = "M", a = a(1.25), m = 9 })                     -- cae en un corte
    carga(mm, 1, { t = "M", a = a(4.1), m = -3 })
    tramo({ t = "w", dir = "GY" }, 0.4, 4.6, -3, -8)
    tramo({ t = "wp", proy = "H" }, 0, 5, -2, -2)
    tramo({ t = "wp", proy = "V" }, 1, 3, 1, 2)
    carga(mm, 1, { t = "m", a = rev and 5 - 3.7 or 0.7, b = rev and 5 - 0.7 or 3.7, m = 2 })
  end)
  return m
end
-- resultantes (fx, fy, momento en el origen) de todas las cargas del modelo de calculo
local function resultante(m)
  local Elem = env.require("core.elemento")
  local mc = ED.calculo(m)
  local fx, fy, mo = 0, 0, 0
  for _, q in ipairs(mc.barras) do
    local p, r = mc.nodos[q.ni], mc.nodos[q.nj]
    local l = math.sqrt((r.x - p.x) ^ 2 + (r.y - p.y) ^ 2)
    local a, c, d = Elem.resultante(q, p.x, p.y, (r.x - p.x) / l, (r.y - p.y) / l, l)
    fx, fy, mo = fx + a, fy + c, mo + d
  end
  for _, n in ipairs(mc.nodos) do
    local c = n.carga
    if c then fx, fy, mo = fx + c.fx, fy + c.fy, mo + c.mz + n.x * c.fy - n.y * c.fx end
  end
  return fx, fy, mo
end
do
  local DI = datos({ hi = 0.7, hj = 0.35, n = 4 })
  -- cartelas: cortes en 1.25, 2.5 y 3.75 con dos cartelas de L/4
  local DJ = datos({ hi = 0.7, hj = 0.7, hc = 0.35, modo = "dos", Lc = 1.25, n = 4 })
  for _, d in ipairs({ DI, DJ }) do
    for _, rev in ipairs({ false, true }) do
      local m0 = con_cargas(rev)
      local m = ED.copiar(m0)
      local info = variar(m, 1, d)
      local x0 = { resultante(m0) }
      local x1 = { resultante(m) }
      for i = 1, 3 do near(x1[i], x0[i], "resultante " .. i, 1e-9) end
      local a, c = resolver(m0), resolver(m)
      for i = 1, 2 do
        near(c.reac[i].rx, a.reac[i].rx, "rx isostatica", 1e-7); near(c.reac[i].ry, a.reac[i].ry, "ry isostatica", 1e-7)
      end
      -- numeracion: la barra queda en el tramo de i; lo nuevo al final y en orden hacia j
      eq(table.concat(info.barras, ","), "1,2,3,4", "barras"); eq(table.concat(info.nodos, ","), "3,4,5", "nodos")
      eq(m.barras[1].ni, m0.barras[1].ni, "nodo i"); eq(m.barras[4].nj, m0.barras[1].nj, "nodo j")
      for k = 1, 3 do eq(m.barras[k].nj, m.barras[k + 1].ni, "encadenadas") end
      check(ED.normalizar(m) and #ED.normalizar(m).barras[2].cargas == #m.barras[2].cargas, "cargas validas")
    end
    -- al reves: con hi y hj (y el sentido de la cartela) cambiados da lo mismo
    local r = datos(d); r.hi, r.hj = d.hj, d.hi
    local m1, m2 = con_cargas(false), con_cargas(true)
    variar(m1, 1, d); variar(m2, 1, r)
    local a, c = resolver(m1), resolver(m2)
    near(c.d[2].ux, a.d[2].ux, "al reves: ux del rodillo", 1e-7)
    for k = 3, 5 do
      near(c.d[8 - k].ux, a.d[k].ux, "al reves: ux " .. k, 1e-6); near(c.d[8 - k].uy, a.d[k].uy, "al reves: uy " .. k, 1e-6)
    end
  end
  -- inclinada: la misma barra girada da los mismos desplazamientos girados
  local c, s = 0.6, 0.8
  local function vol(x, y, fx, fy)
    local m = nuevo_m({ { 0, 0 }, { x, y } }, { { 1, 2 } }, function(mm)
      ap(mm, 1, "empotrado"); ED.set_carga_nodo(mm, 2, fx, fy, 0)
      carga(mm, 1, { t = "w", a = 0, b = 5, w1 = -4, w2 = -4, dir = "L" }) end)
    variar(m, 1, datos({ hi = 0.6, hj = 0.3 }))
    return resolver(m).d[2]
  end
  local h, i = vol(5, 0, 3, -10), vol(3, 4, 3 * c + 10 * s, 3 * s - 10 * c)
  near(i.ux, c * h.ux - s * h.uy, "inclinada ux", 1e-7); near(i.uy, s * h.ux + c * h.uy, "inclinada uy", 1e-7)
  -- rotulas de extremo, temperatura con gradiente y error de fabricacion
  local m = nuevo_m({ { 0, 0 }, { 6, 0 } }, { { 1, 2, rot_i = true, rot_j = true } }, function(mm)
    ap(mm, 1, "empotrado"); ap(mm, 2, "empotrado")
    carga(mm, 1, { t = "T", du = 20, dg = 15, h = 0.5 }); carga(mm, 1, { t = "err", d = 0.003 }) end)
  variar(m, 1, datos({ hi = 0.6, hj = 0.3, n = 4 }))
  check(m.barras[1].rot_i and not m.barras[1].rot_j and m.barras[4].rot_j and not m.barras[4].rot_i, "rotulas")
  check(not m.barras[2].rot_i and not m.barras[2].rot_j, "tramos interiores rigidos")
  local err = 0
  for k, q in ipairs(m.barras) do
    for _, cg in ipairs(q.cargas) do
      if cg.t == "T" then eq(cg.h, q.h, "gradiente con el canto del tramo") else err = err + cg.d end
    end
    eq(q.sec, k .. "/4 Var", "nombre de tramo")
  end
  near(err, 0.003, "error de fabricacion repartido")
  -- res.equilibrio.rel no sirve aqui (solo hay fuerzas axiales en y = 0): residuo frente a la reaccion
  local r = resolver(m)
  local esc = math.abs(r.reac[1].rx)
  local q = r.equilibrio
  check(esc > 100 and math.abs(q.fx) + math.abs(q.fy) + math.abs(q.m) < 1e-9 * esc, "equilibrio con T y err")
end

-- --------------------------------------------------- deshacer y biblioteca
print("-- deshacer y biblioteca")
do
  local m = nuevo_m({ { 0, 0 }, { 6, 0 } }, { { 1, 2 } }, function(mm) ap(mm, 1, "empotrado"); w(mm, 1, -5) end)
  ED.hacer(function() ED.m = m; return true end)
  ED.reiniciar_historial()
  check(ED.hacer(function(mm) return ED.seccion_variable(mm, 1, datos({ hi = 0.6, hj = 0.3 })) and true end), "hacer")
  eq(#ED.m.barras, 8, "8 tramos"); eq(ED.n_undo(), 1, "una accion")
  local h3 = ED.m.barras[3].h
  ED.deshacer(); eq(#ED.m.barras, 1, "deshacer"); eq(#ED.m.nodos, 2, "deshacer nodos")
  ED.rehacer(); eq(#ED.m.barras, 8, "rehacer")
  check(ED.guardar_como("var"), "guardar")
  ED.deshacer()
  check(ED.abrir("var"), "abrir")
  eq(#ED.m.barras, 8, "biblioteca"); eq(ED.m.barras[3].h, h3, "canto"); eq(ED.m.barras[3].sec, "3/8 Var", "nombre")
  local sv = mock.save(); H.nuevo(); mock.restore(sv)
  eq(#ED.m.barras, 8, "documento")
end

-- ------------------------------------------------------------------ metodos
print("-- memoria: todos los metodos en un portico con cartelas")
do
  local function portico()
    local m = nuevo_m({ { 0, 0 }, { 0, 3 }, { 6, 3 }, { 6, 0 } }, { { 1, 2 }, { 2, 3 }, { 3, 4 } }, function(mm)
      ap(mm, 1, "empotrado"); ap(mm, 4, "empotrado"); ED.set_carga_nodo(mm, 2, 20, 0, 0); w(mm, 2, -12)
    end)
    variar(m, 2, datos({ hi = 0.6, hj = 0.6, hc = 0.35, modo = "dos", n = 6, forma = "parab" }))
    return m
  end
  local function probar(nombre, m)
    ED.hacer(function() ED.m = m; return true end)
    ED.reiniciar_historial()
    Res.limpiar(); Mem.reiniciar()
    local ok, msg = Res.resolver(S, ED.m)
    check(ok, nombre .. ": resuelve (" .. tostring(msg) .. ")")
    if not ok then return end
    local mc = ED.calculo(ED.m)
    local full = Res.res.full or Res.res
    local t = {}
    for i, ent in ipairs(Mem.METODOS) do
      local id = ent:match("[^.]+$")
      local met = env.require(ent)
      local okA, si = pcall(met.aplica, mc, full)
      check(okA, nombre .. " " .. id .. ": aplica sin error " .. tostring(si))
      Mem.elegir_metodo(i)
      local doc = Mem.documento()
      check(doc and #doc.caps > 0, nombre .. " " .. id .. ": documento")
      for k, cap in ipairs(doc.caps) do
        local okB, B = pcall(cap.bloques)
        check(okB, nombre .. " " .. id .. " cap " .. k .. ": " .. tostring(B))
        if okB then
          for _, q in ipairs(B) do
            check(q.t ~= "mal", nombre .. " " .. id .. " cap '" .. cap.titulo .. "': " .. tostring(q.s))
          end
        end
      end
      if okA and si then t[#t + 1] = id end
    end
    print("   " .. nombre .. " (" .. #ED.m.nodos .. " nodos): " .. table.concat(t, " "))
    check(#t >= 5, nombre .. ": pocos metodos aplican")
  end
  probar("portico", portico())
  local m = portico()
  variar(m, 1, datos({ hi = 0.3, hj = 0.5, n = 2 })); variar(m, 3, datos({ hi = 0.5, hj = 0.3, n = 2 }))
  probar("portico y columnas", m)
  probar("viga acartelada", viga(datos({ hi = 0.8, hj = 0.8, hc = 0.4, modo = "dos", n = 4 }),
    function(mm) ap(mm, 1, "articulado"); ap(mm, 2, "rodilloX"); w(mm, 1, -10) end))
end

-- ----------------------------------------------------------------- interfaz
print("-- interfaz")
local function shown(s) mock.paint(); return (mock.has_text(s)) end
local function px(x) return math.floor(V.ox + x * V.s + 0.5) end
local function py(y) return math.floor(V.oy - y * V.s + 0.5) end
local function dentro(label)
  mock.paint()
  for _, t in ipairs(mock.screen_text()) do
    check(t.x >= 0 and t.x + t.w <= mock.W + 2 and t.y >= 0 and t.y + t.h <= mock.H + 2,
      label .. ": texto fuera de pantalla '" .. t.text .. "'")
  end
end
local nfoto = 0
local function foto(name)
  dentro(name)
  nfoto = nfoto + 1
  local n = string.format("var_%02d_%s", nfoto, name)
  mock.paint()
  mock.dump_ops("build/png/" .. n .. ".json")
  mock.render_png(n)
end
local function poner(id, s)
  local d = D.activo()
  for i, f in ipairs(d.campos) do
    if f.id == id then
      d.idx = i; f.fresh = true; D.asegurar_visible(d)
      if f.tipo == "opcion" then for _ = 1, #f.opciones do if f.opt ~= s then key("right") end end
      else typed(s) end
      return
    end
  end
  error("sin campo " .. id)
end
local function editar_barra(x, y)
  H.set_tool("sel")
  mock.move(px(x), py(y)); mock.click(px(x), py(y)); key("enter")
end
local function a_variable()
  for i, f in ipairs(D.activo().campos) do if f.id == "sec" then D.activo().idx = i; D.asegurar_visible(D.activo()) end end
  key("right"); key("right"); foto("barra_dialogo"); key("enter")
end

while D.activo() do key("escape") end
Res.limpiar(); Mem.reiniciar(); U.set("kN-m")
local function escena()
  local m = nuevo_m({ { 0, 0 }, { 0, 3 }, { 6, 3 }, { 6, 0 } }, { { 1, 2 }, { 2, 3 }, { 3, 4 } }, function(mm)
    ap(mm, 1, "empotrado"); ap(mm, 4, "empotrado"); ED.set_carga_nodo(mm, 2, 20, 0, 0); w(mm, 2, -12) end)
  H.salir_resultados()
  ED.hacer(function() ED.m = m; return true end)
  ED.reiniciar_historial()
  V.encuadrar(ED.m)
end
escena()
editar_barra(3, 3)
a_variable()
check(D.activo() and D.activo().kind == "menu" and #D.activo().items == 6, "menu de secciones")
foto("menu")
key("1")
check(D.activo() and D.activo().vista, "formulario con vista previa")
check(shown("Quedarán 11 nodos") and shown("Aproximado: 8 tramos") and shown("rigidez"), "aviso y error")
foto("rect_omision")
poner("modo", 4); poner("hi", "70"); poner("hj", "70"); poner("hc", "40"); poner("Lc", "1.5"); poner("forma", 2)
check(shown("rigidez"), "dos cartelas"); foto("dos_cartelas")
poner("Lc", "4"); check(shown("L/2"), "motivo en la vista"); foto("error")
key("enter"); check(D.activo() and #ED.m.barras == 3, "no acepta con error")
poner("Lc", "1.5")
local u0 = ED.n_undo()
key("enter")
check(D.activo() == nil, "acepta")
eq(#ED.m.barras, 10, "10 barras")
check(ED.n_undo() <= u0 + 2, "deshacer")
check(shown("8 tramos (U deshace)"), "aviso")
eq(ED.m.barras[2].sec, "1/8 Rect 70-40-70", "nombre del tramo")
near(ED.m.barras[2].I, ED.m.barras[10].I, "simetrica", 1e-9)
V.encuadrar(ED.m); H.msg = nil; foto("creada")
do
  local n = 0
  for _, t in ipairs(mock.screen_text()) do if t.text == "-12 kN/m" then n = n + 1 end end
  eq(n, 1, "la carga de la barra dividida se rotula una vez")
end
key("u"); eq(#ED.m.barras, 3, "U deshace toda la division"); eq(#ED.m.nodos, 4, "nodos")
key("y"); eq(#ED.m.barras, 10, "Y rehace")
editar_barra(2.3, 3); key("up"); check(shown("Rect 70-40-70"), "el dialogo del tramo muestra el nombre"); foto("tramo_dialogo"); key("escape")
H.resolver(); check(Res.res, "resuelve"); H.msg = nil; foto("momentos")
key("m"); foto("diagrama_m"); key("d"); foto("deformada"); H.salir_resultados()

-- mas de 20 nodos: confirma; "Volver" conserva lo escrito
escena()
editar_barra(3, 3); a_variable(); key("2")
poner("n", "16"); poner("hi", "60"); poner("modo", 2)
check(shown("Quedarán 19 nodos"), "19 nodos"); foto("perfil_i")
key("enter"); eq(#ED.m.barras, 18, "16 tramos")
editar_barra(0, 1.5); a_variable(); key("1")
poner("n", "4"); check(shown("pulse R"), "mas de 20: aviso en vivo"); foto("tope")
key("enter"); check(D.activo() and D.activo().kind == "menu", "pide confirmar"); foto("confirmar")
key("2"); check(D.activo() and D.activo().vista, "volver al formulario")
for _, f in ipairs(D.activo().campos) do if f.id == "n" then eq(f.buf, "4", "conserva n") end end
key("enter"); key("1"); eq(#ED.m.barras, 21, "crea de todos modos")

-- solo inercias, circular, unidades tf-m y motivos
U.set("tf-m")
escena()
editar_barra(3, 3); a_variable(); key("6")
check(shown("Perfil: canto equiv."), "solo inercias"); foto("inercias")
key("escape"); eq(#ED.m.barras, 3, "cancelar no cambia")
editar_barra(3, 3); a_variable(); key("5")
poner("forma", 2); foto("circular"); key("escape")
U.set("kN-m")
ED.hacer(function(mm) mm.barras[2].rel, mm.barras[2].EI = true, 2; return true end)
editar_barra(3, 3); a_variable()
eq(#D.activo().items, 1, "EI relativo: solo inercias"); key("1")
check(shown("×EI"), "unidades ×EI"); foto("ei_relativo"); key("escape")
ED.hacer(function(mm) mm.barras[2].rel, mm.barras[2].EI, mm.barras[2].tipo = nil, nil, "cercha"; return true end)
VD.abrir(2); check(shown("Cercha: solo axial"), "motivo cercha"); foto("cercha"); key("escape")
H.ayuda()
local hay = false
for _, l in ipairs(D.activo().lineas) do if l:find("CARTELAS", 1, true) then hay = true end end
check(hay, "ayuda")
key("escape")

print(("== test_variable: %d comprobaciones, %d fallo(s)"):format(checks, fails))
os.exit(fails == 0 and 0 or 1)
