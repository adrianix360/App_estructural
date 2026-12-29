-- Pruebas de web/fuente/union.lua. Desde la raíz del repo, después de construir.py: lua5.1 web/fuente/pruebas/union.lua
-- Carga los dos motores que usa Estructural en la web, cada uno aparte, y compara sus resultados.
MEDIR = function(s, t) return #s * t * 0.5 end
local function leer(p) local f = assert(io.open(p)); local s = f:read("*a"); f:close(); return s end
assert(loadstring(leer("web/fuente/comun.lua")))()
local JD, JC = JSON.dec, JSON.cod
local function motor(p)
  local e = setmetatable({}, { __index = function(_, k) return k ~= "API" and _G[k] or nil end })
  e._G = e
  e.package = { preload = {}, loaded = {} }
  e.require = function(n) if e.package.loaded[n] == nil then e.package.loaded[n] = assert(e.package.preload[n], n)(n) or true end return e.package.loaded[n] end
  local f = assert(loadstring(JD(leer(p)).lua, p))
  setfenv(f, e)()
  local function api(n, ...)
    local r = JD(e.LLAMAR(n, JC({ n = select("#", ...), ["1"] = (...), ["2"] = select(2, ...), ["3"] = select(3, ...) })))
    if r.mal then error(n .. ": " .. tostring(r.mal), 2) end
    return r.ok
  end
  return api, e
end
local P, ep = motor("web/estructural/motor.json")
local Q, eq = motor("web/estructural/metodos.json")
local E, A, H, M = ep.require("ui.estado"), ep.require("core.motor"), ep.require("ui.herramientas"), ep.require("core.modelo")
local n, mal, visto = 0, 0, {}
local function ok(c, s) n = n + 1; if not c then mal = mal + 1; print("  MAL: " .. s) end return c end
P("medida", 600, 400, 50)

-- compara N, V, M y v de los dos motores en el caso o combinación c; abre todos los métodos que aplican
local function comparar(nom, c, completo)
  local r = P("a_metodos", c)
  if not ok(r.d, nom .. ": " .. tostring(r.mal)) then return end
  Q("abrir", r.d)
  local s = Q("resolver")
  if not ok(s.estado == "ok", nom .. ": " .. tostring(s.msg)) then return end
  local m = E.m
  local an, e = A.resolver(m); assert(an, e and e.msg)
  local est = A.estado(an, c <= #m.casos and c or m.combos[c - #m.casos].f)
  local mx, df = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
  for k = 1, #m.barras do
    local L, b = M.L(m, k), A.barra(an, est, k)
    for i = 0, 8 do
      local x = L * (0.0013 + i / 8 * 0.997)
      local v = Q("en", k, x)
      for z, y in ipairs({ v.N - A.valor(b, "N", x), v.V - A.valor(b, "V", x), v.M - A.valor(b, "M", x), v.v - A.valor(b, "v", x) }) do
        mx[z] = math.max(mx[z], math.abs(A.valor(b, ({ "N", "V", "M", "v" })[z], x))); df[z] = math.max(df[z], math.abs(y))
      end
    end
  end
  local f = math.max(mx[1], mx[2], mx[3], 1e-9)
  for z = 1, 4 do ok(df[z] <= 2e-4 * (z < 4 and f or math.max(mx[4], 1e-7)), string.format("%s caso %d, %s: difiere %.3g de %.3g", nom, c, ({ "N", "V", "M", "v" })[z], df[z], mx[z])) end
  local t = 0
  for _, q in ipairs(Q("metodos")) do
    if q.ok then
      t = t + 1
      if completo ~= false then
        local d = Q("documento", q.i)
        for k = 1, #d.caps do
          local o, B = pcall(Q, "capitulo", k)
          if ok(o and #B > 0, nom .. ", " .. q.id .. ", " .. tostring(d.caps[k]) .. ": " .. tostring(not o and B or "vacío")) then
            for _, b in ipairs(B) do if b.t == "mal" then ok(false, nom .. ", " .. q.id .. ": " .. b.s) end end
          end
        end
        visto[q.id] = true
      end
    end
  end
  print(string.format("%-34s caso %d: %d nodos, %d métodos", nom, c, #m.nudos, t))
  return t
end

-- 1. cada plantilla de la app, en sus casos y combinaciones
for i, p in ipairs(H.plantillas) do
  P("plantilla", i)
  if ep.require("ui.dialogo").activo() then P("acepta", {}) end
  local dl = ep.require("ui.dialogo").activo()
  if ok(not dl and E.m.nom ~= "Sin nombre", p[1] .. " no se creó: " .. tostring(dl and dl.msg)) then
    if p[1]:find("Ejercicio") then ok(P("a_metodos", 1).mal, "el ejercicio completo debe explicar por qué no se puede")
    else comparar(p[1], 1); if #E.m.combos > 0 then comparar(p[1], #E.m.casos + 1, false) end end
  end
end
-- las listas de medidas se leen en la unidad elegida: la misma viga en metros y en milímetros
for _, u in ipairs({ "kN-m", "kgf-mm", "kN-cm" }) do
  ep.require("ui.unidades").set(u)
  for i, p in ipairs(H.plantillas) do
    if p[1] == "Viga con tramos distintos" then
      P("plantilla", i); P("acepta", {})
      local x = 0; for _, q in ipairs(E.m.nudos) do x = math.max(x, q.x) end
      ok(E.m.nom == "Viga" and math.abs(x - 16) < 1e-9, "viga con tramos distintos en " .. u .. ": mide " .. x .. " m")
    end
  end
end
ep.require("ui.unidades").set("kN-m")
-- 2. apoyos, extremos y cargas de todo tipo, uno por uno
local function base(f)
  local m = M.portico({ nv = 1, np = 1, l = 6, h1 = 4, h = 3, w = 0, f = 0, ap = 1 })
  m.combos[1] = { nom = "mezcla", f = { 1.4, -0.5 } }
  m.cn = { { c = 1, n = 2, f = { 7, -3, 2 } }, { c = 2, n = 3, f = { 0, -9, 0 } } }
  f(m); M.orientar(m); E.abrir(m)
end
local casos = {
  ["rodillo inclinado"] = function(m) m.nudos[2 + 1].ap = { 0, 1, 0 }; m.nudos[3].ang = 30 end,
  ["rodillo de pared girado"] = function(m) m.nudos[3].ap = { 1, 0, 0 }; m.nudos[3].ang = 25 end,
  ["asentamientos"] = function(m) m.as = { { c = 1, n = 1, d = { 0.01, -0.02, 0.003 } } } end,
  ["apoyo elástico"] = function(m) m.nudos[3].ap = nil; m.nudos[3].kr = { 500, 9000, 300 } end,
  ["rótulas"] = function(m) m.barras[1].lj = { [3] = 0 }; m.barras[2].li = { [3] = 0 } end,
  ["biela"] = function(m) M.barra(m, 1, 4, 3, { biela = true }) end,
  ["biela con peso propio"] = function(m) M.barra(m, 1, 4, 3, { biela = true }); m.casos[1].pp = 1 end,
  ["peso propio"] = function(m) m.casos[1].pp = 1; m.casos[2].pp = 0.5 end,
  ["resorte entre nodos"] = function(m) m.res = { { i = 1, j = 4, kx = 8000, ky = 0, kg = 0 } } end,
  ["inextensible"] = function(m) m.barras[3].inx = true end,
  ["por cortante"] = function(m) m.op.cort = true end,
}
for _, d in ipairs({ "G", "X", "Y", "x", "y", "A" }) do
  for _, pr in ipairs({ false, true }) do
    casos["repartida " .. d .. (pr and " proyectada" or "")] = function(m)
      m.nudos[4].y = 5.5
      for b = 1, 3 do m.cb[#m.cb + 1] = { c = b % 2 + 1, b = b, t = "w", a = 0.5, z = 3, w1 = 4, w2 = 9, dir = d, ang = 200, proy = pr } end
    end
  end
  casos["puntual " .. d] = function(m) m.nudos[4].y = 5.5; for b = 1, 3 do m.cb[#m.cb + 1] = { c = 1, b = b, t = "P", a = 1.2, p = 11, dir = d, ang = 340 } end end
end
casos["momento en la barra"] = function(m) m.cb = { { c = 1, b = 3, t = "M", a = 2, m = 12 }, { c = 2, b = 1, t = "M", a = 1, m = -5 } } end
casos["temperatura"] = function(m) for b = 1, 3 do m.cb[b] = { c = 1, b = b, t = "T", ts = 20, ti = 5 } end end
casos["error de fabricación"] = function(m) m.cb = { { c = 1, b = 3, t = "E", dl = 0.01, kap = 0 } } end
local L = {}; for k in pairs(casos) do L[#L + 1] = k end; table.sort(L)
for _, k in ipairs(L) do base(casos[k]); comparar(k, 1, not k:find("tida ") and not k:find("puntual")); comparar(k, 3, false) end
base(function(m) m.cn = { { c = 1, n = 3, f = { 20, 0, 0 } } } end); comparar("fuerza lateral", 1)
-- la cara de abajo más caliente baja el centro de una viga apoyada: v = -α·Δg·L²/(8h)
do
  local m = M.viga({ nv = 1, l = 6, w = 0, ap = 2 })
  m.cb = { { c = 1, b = 1, t = "T", ts = 0, ti = 20 } }; E.abrir(m); comparar("gradiente térmico", 1)
  local y = -1e-5 * 20 * 36 / 8 / 0.5
  ok(math.abs(Q("en", 1, 3).v - y) < 1e-9, "gradiente térmico: centro " .. Q("en", 1, 3).v .. " y debe ser " .. y)
end
-- 3. lo que los métodos no admiten se dice
for k, f in pairs({ ["semirrígido"] = function(m) m.barras[1].lj = { [3] = 5000 } end, ["brazos"] = function(m) m.barras[3].bi = 0.3 end, ["función"] = function(m) m.cb = { { c = 1, b = 1, t = "f", fn = "par", q0 = 8, dir = "X" } } end,
  ["suelta la fuerza axial"] = function(m) m.barras[1].lj = { [1] = 0 } end, ["no tiene barras"] = function(m) m.nudos[#m.nudos + 1] = { x = 20, y = 20 } end }) do
  base(f); local r = P("a_metodos", 1); ok(r.mal and r.mal:find(k), k .. ": " .. tostring(r.mal))
end
-- 4. archivos de la versión anterior: ida y vuelta con los casos de referencia de v2 y sus ejemplos
local function vuelta(nom, mod)
  Q("abrir", { app = "estructural", v = 1, u = "kN-m", modelo = mod })
  if Q("resolver").estado ~= "ok" then return end
  local g = Q("guardar")
  local a = {}
  for k, b in ipairs(mod.barras) do a[k] = {}; for i = 0, 4 do a[k][i] = Q("en", k, eq.require("ui.modelo_ed").longitud(eq.require("ui.modelo_ed").m, k) * (0.001 + i / 4 * 0.998)) end end
  P("abrir", g)
  local m, h = E.m, 1
  local an, e = A.resolver(m)
  if not ok(an, nom .. ": " .. tostring(e and e.msg)) then return end
  local est, mx, df = A.estado(an, 1), 1e-9, 0
  for k, b in ipairs(mod.barras) do
    if b.tipo ~= "resorte" then
      local z, B = m.barras[h], A.barra(an, est, h)
      local gira = z.i ~= b.ni
      for i = 0, 4 do
        local x = M.L(m, h) * (0.001 + i / 4 * 0.998); if gira then x = M.L(m, h) - x end
        local v = a[k][i]
        for _, q in ipairs({ "N", "V", "M" }) do local y = A.valor(B, q, x); if gira and q == "M" then y = -y end; mx = math.max(mx, math.abs(v[q])); df = math.max(df, math.abs(v[q] - y)) end
      end
      h = h + 1
    end
  end
  ok(df <= 2e-4 * mx, string.format("%s: al abrirlo difiere %.3g de %.3g", nom, df, mx))
  print("archivo anterior: " .. nom)
end
for _, k in ipairs(JD(leer("v2/tests/ref/indice.json"))) do vuelta(k, JD(leer("v2/tests/casos/" .. k .. ".json"))) end
for _, k in ipairs(Q("inicio").ejemplos) do Q("ejemplo", k); vuelta(k, Q("guardar").modelo) end
-- 5. guardar y abrir el formato de hoy
base(casos["asentamientos"]); local g = P("guardar"); local s = P("abrir", g); ok(s.nn == 4 and #E.m.as == 1, "guardar y abrir")
-- 6. todos los métodos salieron completos en alguna estructura
for _, q in ipairs(Q("metodos")) do ok(visto[q.id], "ninguna estructura de prueba usó el método " .. q.id) end
print(string.format("union: %d comprobaciones, %d mal", n, mal))
os.exit(mal == 0 and 0 or 1)
