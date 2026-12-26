-- test_grilla.lua - Grilla X Y: listas, posiciones, dialogo, dibujo, snap, deshacer y biblioteca.
-- Uso: desde la raiz, tras `python -I tools/build.py --no-tns`. PNG en build/png/gri_NN_*.png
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
  check(type(a) == "number" and math.abs(a - b) <= (tol or 1e-9),
    (msg or "near") .. ": esperado " .. tostring(b) .. ", obtenido " .. tostring(a))
end

local ED = env.require("ui.modelo_ed")
local V = env.require("ui.vista")
local D = env.require("ui.dialogo")
local H = env.require("ui.herramientas")
local GR = env.require("ui.grilla")
local R = env.require("ui.resultados")

local function key(k) mock.key(k) end
local function typed(s) for c in s:gmatch(".") do mock.key(c) end end
local function shown(s) mock.paint(); return (mock.has_text(s)) end
local function px(x) return math.floor(V.ox + x * V.s + 0.5) end
local function py(y) return math.floor(V.oy - y * V.s + 0.5) end
local function mover(x, y, dx, dy) mock.move(px(x) + (dx or 0), py(y) + (dy or 0)) end
local function clic(x, y, dx, dy)
  mover(x, y, dx, dy); mock.click(px(x) + (dx or 0), py(y) + (dy or 0))
end
local function dentro(label)
  mock.paint()
  for _, t in ipairs(mock.screen_text()) do
    local ok = t.x >= 0 and t.x + t.w <= mock.W + 2 and t.y >= 0 and t.y + t.h <= mock.H + 2
    check(ok, label .. ": texto fuera de pantalla '" .. t.text .. "' x=" .. t.x .. " w=" .. t.w .. " y=" .. t.y)
  end
end
local function png(name)
  mock.paint()
  mock.dump_ops("build/png/" .. name .. ".json")
  mock.render_png(name)
end
local function menu_item(menu, item)
  for _, m in ipairs(mock.toolpalette_menu) do
    if m[1] == menu then
      for i = 2, #m do if m[i][1] == item then return m[i][2] end end
    end
  end
  error("sin menu " .. menu .. " > " .. item)
end
local function campo(id)
  for _, f in ipairs(D.activo().campos) do if f.id == id then return f end end
end
local function poner(id, s)
  local d = D.activo()
  for i, f in ipairs(d.campos) do
    if f.id == id then d.idx = i; f.fresh = true; D.asegurar_visible(d) end
  end
  typed(s)
end

key("escape")

-- ------------------------------------------------------- listas y posiciones
print("-- posiciones")
do
  local m = ED.nuevo()
  check(ED.set_grilla(m, { 5, 5, 4 }, { 3, 2.8 }, -1, 0.5), "set_grilla")
  local g = m.grilla
  eq(table.concat(g.x, "|"), "-1|4|9|13", "posiciones X")
  eq(table.concat(g.y, "|"), "0.5|3.5|6.3", "posiciones Y")
  eq(g.x0, -1, "x0"); eq(g.y0, 0.5, "y0")
  eq(GR.texto(g.x), "2@5, 4", "texto X")
  eq(GR.texto(g.y), "3, 2.8", "texto Y")
  check(not ED.set_grilla(m, { 20000 }, { 3 }, 0, 0), "fuera de rango")
  check(not ED.set_grilla(m, { -1 }, { 3 }, 0, 0), "separacion negativa")
  eq(ED.eje_x(1), "A", "eje A"); eq(ED.eje_x(21), "U", "eje U"); eq(ED.eje_y(3), "3", "eje 3")
  -- normalizar: copia, sin compartir tablas, y descarta grillas corruptas
  local n = ED.normalizar(m)
  eq(table.concat(n.grilla.x, "|"), "-1|4|9|13", "normalizar conserva")
  check(n.grilla.x ~= g.x, "normalizar copia")
  for i, mala in ipairs({ 5, {}, { x = { 0, 1 } }, { x = { 1, 0 }, y = { 0 } }, { x = {}, y = { 0 } },
                          { x = { "a" }, y = { 0 } }, { x = { 0, 0 / 0 }, y = { 0 } } }) do
    local r = ED.normalizar({ nodos = {}, barras = {}, grilla = mala })
    check(r and r.grilla == nil, "grilla corrupta " .. i)
  end
  check(ED.normalizar({ nodos = {}, barras = {} }).grilla == nil, "modelo viejo sin grilla")
end

-- ----------------------------------------------------------------- dialogo
print("-- dialogo")
H.nuevo()
menu_item("Ajustes", "Grilla X Y...")()
check(D.activo() and D.activo().vista, "dialogo con vista previa")
eq(#D.activo().campos, 4, "sin grilla no se ofrece Quitar")
dentro("dialogo"); png("gri_01_dialogo")
poner("x", "2@5, 4")
poner("y", "3@3")
eq(campo("x").buf, "2@5, 4", "se escribe la lista")
check(shown("4 x 4 ejes"), "vista previa: ejes")
dentro("dialogo lleno"); png("gri_02_vista")
poner("x", "5, b")
check(shown("no es un"), "vista previa: motivo")
png("gri_03_error")
key("enter")
check(D.activo() ~= nil and ED.m.grilla == nil, "no acepta con error")
poner("x", "2@5, 4")
key("enter")
check(D.activo() == nil, "acepta")
eq(table.concat(ED.m.grilla.x, "|"), "0|5|10|14", "grilla X")
eq(table.concat(ED.m.grilla.y, "|"), "0|3|6|9", "grilla Y")
check(shown("Grilla lista"), "aviso")
-- encuadrar toma en cuenta la grilla aunque no haya nodos
for _, p in ipairs({ { 0, 0 }, { 14, 9 } }) do
  local sx, sy = V.a_pantalla(p[1], p[2])
  check(sx > V.rect.x and sx < V.rect.x + V.rect.w and sy > V.rect.y and sy < V.rect.y + V.rect.h,
    "esquina visible " .. p[1] .. "," .. p[2])
end
H.msg = nil
check(shown("A") and shown("D"), "rotulos A y D")
check(not shown("Modelo vacio"), "sin texto de modelo vacio sobre la grilla")
dentro("grilla vacia"); png("gri_04_grilla")

-- ------------------------------------------------------------------- snap
print("-- snap")
local function prueba_snap(nom)
  local g = ED.m.grilla
  mover(5, 3, 7, -5)
  eq(H.hover.wx, 5, nom .. " x"); eq(H.hover.wy, 3, nom .. " y"); eq(H.hover.eje, "B2", nom .. " eje")
  -- lejos (mas de GTOL px): snap normal
  mover(5, 3, 14, 0)
  check(H.hover.eje == nil, nom .. ": fuera de tolerancia")
  local wx, wy = V.snap(V.a_mundo(px(5) + 14, py(3)))
  near(H.hover.wx, wx, nom .. " snap normal x"); near(H.hover.wy, wy, nom .. " snap normal y")
  eq(#g.x, 4, nom)
end
V.fijar_snap(0.5)
prueba_snap("encuadrado")
H.zoom(2.3); prueba_snap("zoom")
V.pan(-41, 17); prueba_snap("paneo")
V.fijar_snap(0)
prueba_snap("libre")
V.fijar_snap(0.5)
H.encuadrar()
mover(10, 6, 3, 3)
check(shown("cruce C3 | grilla, snap 0.5"), "estado: ejes y snap a grilla")
png("gri_05_cursor")
menu_item("Ajustes", "Snap... (J)")()
check(shown("Pegar a la grilla X Y: s"), "menu de snap")
dentro("menu snap"); png("gri_06_menu")
key("6")
eq(V.grilla_on, false, "desactiva")
mover(10, 6, 7, -5)
check(H.hover.eje == nil and (H.hover.wx ~= 10 or H.hover.wy ~= 6), "desactivado: no pega")
H.msg = nil
check(not shown("grilla, snap"), "estado sin grilla")
menu_item("Ajustes", "Snap... (J)")(); key("6")
eq(V.grilla_on, true, "reactiva")
eq(V.snap_valor(), 0.5, "el paso de snap no cambia")

-- --------------------------------------------------------- crear barras
print("-- barras")
H.set_tool("barra")
local function barras_marco(dx, dy)
  clic(0, 0, dx, dy); clic(0, 3, -dx, dy); clic(5, 3, dx, -dy); clic(5, 0, -dx, -dy)
  key("escape")
end
barras_marco(6, 5)
eq(#ED.m.nodos, 4, "4 nodos"); eq(#ED.m.barras, 3, "3 barras")
for i, p in ipairs({ { 0, 0 }, { 0, 3 }, { 5, 3 }, { 5, 0 } }) do
  local n = ED.m.nodos[i]
  check(n and n.x == p[1] and n.y == p[2], "nodo " .. i .. " exacto en la interseccion")
end
H.encuadrar()
dentro("marco"); png("gri_07_marco")
-- clic a 9,5 px del nodo existente: reutiliza el nodo, sin paso de deshacer
H.set_tool("nodo")
local u0 = ED.n_undo()
clic(0, 3, 7, 7)
eq(#ED.m.nodos, 4, "no duplica"); eq(ED.n_undo(), u0, "sin instantanea")
-- una barra que pasa por la interseccion se divide justo ahi, sin redondear al paso
H.set_tool("sel")
H.grilla()
eq(#D.activo().campos, 5, "con grilla se ofrece Quitar")
eq(campo("x").buf, "2@5, 4", "recupera la lista")
poner("x", "2.2, 2.8")
key("enter")
H.set_tool("nodo")
V.fijar_snap(1)
clic(2.2, 3, 4, 4)
eq(#ED.m.nodos, 5, "divide"); eq(#ED.m.barras, 4, "4 barras")
near(ED.m.nodos[5].x, 2.2, "division en el eje B"); near(ED.m.nodos[5].y, 3, "y")
V.fijar_snap(0.5)
H.deshacer()
eq(#ED.m.nodos, 4, "deshace la division")
-- arrastrar un nodo se pega a la grilla
H.set_tool("sel")
mock.drag(px(5), py(3), px(5) + 6, py(6) + 6, 6)
near(ED.m.nodos[3].x, 5, "arrastre x"); near(ED.m.nodos[3].y, 6, "arrastre y")
H.deshacer()
-- la grilla no cambia el calculo
do
  local m = ED.ejemplo("Portal")
  local S = env.require("core.solver")
  local a = S.resolver(m)
  ED.set_grilla(m, { 6 }, { 4 }, 0, 0)
  local b = S.resolver(ED.calculo(m))
  check(a and b, "resuelve")
  for i = 1, #a.reac do near(b.reac[i].ry, a.reac[i].ry, "reaccion igual " .. i) end
end

-- --------------------------------------------------- deshacer, guardar, quitar
print("-- persistencia")
ED.reiniciar_historial()
H.grilla()
poner("y", "4")
poner("x0", "-2")
key("enter")
eq(table.concat(ED.m.grilla.y, "|"), "0|4", "nueva Y")
eq(ED.m.grilla.x0, -2, "origen")
H.deshacer()
eq(table.concat(ED.m.grilla.y, "|"), "0|3|6|9", "deshacer")
H.rehacer()
eq(table.concat(ED.m.grilla.y, "|"), "0|4", "rehacer")
check(ED.guardar_como("conGrilla"), "guardar")
H.nuevo()
check(ED.m.grilla == nil, "modelo nuevo sin grilla")
check(ED.abrir("conGrilla"), "abrir")
eq(ED.m.grilla and ED.m.grilla.x0, -2, "biblioteca conserva la grilla")
V.grilla_on = false
local sv = mock.save()
V.grilla_on = true
H.nuevo()
mock.restore(sv)
eq(ED.m.grilla and table.concat(ED.m.grilla.y, "|"), "0|4", "on.restore: grilla")
eq(ED.bib[1].modelo.grilla and ED.bib[1].modelo.grilla.x0, -2, "on.restore: biblioteca")
eq(V.grilla_on, false, "on.restore: snap a grilla")
V.grilla_on = true
H.grilla()
key("up")                       -- ultimo campo: Grilla
key("right")
check(shown("Se quitar"), "vista previa de quitar")
png("gri_08_quitar")
key("enter")
check(ED.m.grilla == nil, "quitada")
check(shown("Grilla quitada"), "aviso de quitar")
H.deshacer()
check(ED.m.grilla ~= nil, "deshacer quitar")

-- ------------------------------------------------- casos apretados y vistas
print("-- apretados")
H.nuevo()
H.grilla()
poner("x", "20@1")
poner("y", "20@1")
dentro("muchos ejes"); png("gri_09_densa_dialogo")
key("enter")
H.msg = nil
eq(#ED.m.grilla.x, 21, "21 ejes")
dentro("densa"); png("gri_10_densa")
H.set_unidades("tf-m")
H.ejemplo("Portal")
H.grilla(); poner("x", "6"); poner("y", "4"); key("enter")
H.msg = nil
dentro("portal"); png("gri_11_portal")
H.resolver()
check(R.modo ~= nil, "resuelve con grilla")
H.msg = nil
dentro("resultados"); png("gri_12_resultados")
H.ayuda()
check(D.activo() ~= nil, "ayuda")
local hay = false
for _, l in ipairs(D.activo().lineas) do if l:find("GRILLA X Y", 1, true) then hay = true end end
check(hay, "ayuda menciona la grilla")
key("escape")

print(("== test_grilla: %d comprobaciones, %d fallo(s)"):format(checks, fails))
os.exit(fails == 0 and 0 or 1)
