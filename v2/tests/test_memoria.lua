-- test_memoria.lua - Pestanas, pestana Memoria, comprobacion con CAS y expresiones en los campos.
-- Uso: desde la raiz, tras `python -I tools/build.py --no-tns` (lo hace tools/run_tests.sh).
local mock = dofile("tests/mock_nspire.lua")
local env = mock.load_app("build/app.lua")

local fails, checks = 0, 0
local function check(cond, msg)
  checks = checks + 1
  if not cond then
    fails = fails + 1
    if fails <= 40 then print("FALLO: " .. tostring(msg)) end
  end
end
local function eq(a, b, msg)
  check(a == b, (msg or "eq") .. ": esperado " .. tostring(b) .. ", obtenido " .. tostring(a))
end

local ED = env.require("ui.modelo_ed")
local V = env.require("ui.vista")
local D = env.require("ui.dialogo")
local H = env.require("ui.herramientas")
local R = env.require("ui.resultados")
local U = env.require("ui.unidades")
local M = env.require("ui.memoria")
local CAS = env.require("ui.cas")

local function key(k) mock.key(k) end
local function shown(s) mock.paint(); return (mock.has_text(s)) end
local pngs = 0
local function png(name)
  mock.paint()
  mock.dump_ops("build/png/" .. name .. ".json")
  mock.render_png(name)
  pngs = pngs + 1
end
-- todo texto dentro de la pantalla y ningun par de textos solapados
local function limpio(label)
  mock.paint()
  local t = mock.screen_text()
  for i = 1, #t do
    local a = t[i]
    check(a.x >= 0 and a.y >= 0 and a.x + a.w <= mock.W and a.y + a.h <= mock.H + 1,
      label .. ": fuera de pantalla '" .. a.text .. "' x=" .. a.x .. " w=" .. a.w .. " y=" .. a.y)
    for j = i + 1, #t do
      local b = t[j]
      -- alto visible del texto ~ tamano de letra (la caja del mock incluye el interlineado)
      check(not (a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.size and b.y < a.y + a.size),
        label .. ": solape '" .. a.text .. "' / '" .. b.text .. "' en y=" .. a.y)
    end
  end
end
-- recorre el capitulo entero revisando cada pantalla
local function recorrer(label)
  M.scroll = 0
  local previo = -1
  local n = 0
  while M.scroll ~= previo and n < 400 do
    previo = M.scroll
    limpio(label .. " s=" .. M.scroll)
    for _ = 1, 9 do key("down") end
    mock.paint()
    n = n + 1
  end
  M.scroll = 0
end
local function pestana(id)
  for _, t in ipairs(H.pestanas) do
    if t.id == id then mock.click(t.x + 4, 5) end
  end
end
local function boton(id)
  for _, b in ipairs(H.botones) do if b.id == id then return b end end
end
local function clic_boton(id)
  local b = assert(boton(id), "falta el boton " .. id)
  mock.click(b.x + 3, b.y + 3)
end

key("escape")           -- selector de arranque

-- ------------------------------------------------------------------ pestanas
print("-- pestanas")
eq(H.TAB_H, 14, "alto de pestanas"); eq(H.TB_H, 36, "alto total"); eq(V.rect.y, 36, "el lienzo empieza en 36")
eq(H.pestana(), "est", "arranca en Estructura")
for _, s in ipairs({ "Estructura", "Diagramas", "Memoria", "kN-m" }) do check(shown(s), "fila de pestanas: " .. s) end
limpio("Estructura vacia")
-- con error se queda en Estructura
key("2"); eq(R.modo, nil, "sin barras no entra en Diagramas"); check(shown("Crea al menos una barra"), "mensaje igual que R")
key("3"); eq(R.modo, nil, "sin barras no entra en Memoria"); check(shown("Crea al menos una barra"), "mensaje en Memoria")
H.nuevo(); ED.hacer(function(m) ED.agregar_nodo(m, 0, 0); ED.agregar_nodo(m, 4, 0); ED.agregar_barra(m, 1, 2); return true end)
pestana("mem"); eq(R.modo, nil, "sin apoyos se queda en Estructura"); check(shown("Falta un apoyo"), "explica el error")

H.ejemplo("Viga apoyada")
key("2"); eq(R.modo, "reac", "2 entra en Diagramas"); eq(H.pestana(), "dia")
key("m"); eq(R.modo, "M")
key("3"); eq(R.modo, "mem", "3 entra en Memoria"); eq(R.ultimo, "M", "la ultima vista sigue siendo M")
key("2"); eq(R.modo, "M", "Diagramas recupera la ultima vista")
key("1"); eq(R.modo, nil, "1 vuelve a Estructura")
key("3"); eq(R.modo, "mem", "Memoria desde Estructura resuelve"); check(R.res ~= nil and R.ultimo == "M")
key("1"); key("2"); eq(R.modo, "M")
pestana("est"); eq(R.modo, nil, "clic en Estructura")
pestana("mem"); eq(R.modo, "mem", "clic en Memoria")
pestana("dia"); eq(R.modo, "M", "clic en Diagramas")
key("3"); key("r"); eq(R.modo, "reac", "R desde Memoria va a Diagramas")
key("1"); key("3"); H.resolver(); eq(R.modo, "reac", "Resolver desde Memoria va a Diagramas")
do
  local visto = {}
  for _ = 1, 14 do key("tab"); visto[R.modo] = true end
  check(not visto.mem and visto.ecs and visto.tabla, "TAB en Diagramas recorre solo los diagramas")
end
key("3"); key("tab"); eq(R.modo, "mem", "TAB no sale de la Memoria")
check(D.activo() ~= nil and shown("Método de la memoria"), "TAB abre el menu de metodos"); key("escape")
key("1")
-- unidades desde la etiqueta
mock.click(H.unidad.x + 5, 5); check(D.activo() ~= nil and shown("Unidades de presentacion"), "clic en la unidad abre el menu")
key("2"); key("enter"); eq(U.actual, "N-m"); check(shown("N-m"), "etiqueta de unidad actualizada"); U.set("kN-m")
-- las teclas 1 2 3 no cambian de pestana con un dialogo abierto
H.menu_unidades(); key("1"); eq(R.modo, nil, "con dialogo, el digito es del dialogo"); key("escape")
-- las barras de herramientas de siempre, solo mas abajo
eq(#H.botones, 11, "11 botones de modelado")
for _, b in ipairs(H.botones) do check(b.y >= H.TAB_H and b.y + b.h <= V.rect.y, "boton bajo las pestanas " .. b.id) end
key("2")
eq(#H.botones, 10, "10 botones de diagramas")
for _, v in ipairs({ "r", "n", "v", "m", "d", "t", "e" }) do key(v); limpio("cabecera y pestanas " .. v) end
key("1")

-- menu de la paleta
do
  local items = {}
  for _, mn in ipairs(mock.toolpalette_menu) do
    for i = 2, #mn do items[mn[i][1]] = mn[i][2] end
  end
  items["Memoria (3)"](); eq(R.modo, "mem", "menu Memoria")
  items["Diagramas (2)"](); check(R.modo ~= nil and R.modo ~= "mem", "menu Diagramas")
  items["Estructura (1)"](); eq(R.modo, nil, "menu Estructura")
end

-- ---------------------------------------------------------- metodo de prueba
print("-- memoria con un metodo de prueba")
local real, todos = M.METODOS[1], M.METODOS
eq(todos[1] == "metodos.rigidez" and todos[2] == "metodos.fuerzas" and todos[3] == "metodos.pendiente", true,
   "lista de metodos")
M.METODOS = { real }          -- las pruebas siguientes usan su propia lista
local generados = 0
local function falso(ncaps)
  return {
    id = "falso", nombre = "Falso",
    aplica = function() return true end,
    generar = function(modelo, res, u)
      local caps = {}
      for k = 1, ncaps do
        caps[k] = { titulo = "Capitulo " .. k, bloques = function()
          generados = generados + 1
          local m, fil, col = {}, {}, {}
          for j = 1, 9 do col[j] = "θ" .. j end
          for i = 1, 9 do
            fil[i] = "u" .. i; m[i] = {}
            for j = 1, 9 do m[i][j] = (i - j) * 12345.6789 end
          end
          m[1][4], m[1][6] = 1e-20, 333333.333
          return {
            { t = "h", s = "Subtitulo " .. k },
            { t = "p", s = "Un parrafo largo que se tiene que partir en varias lineas porque no cabe de ninguna manera "
              .. "en los trescientos dieciocho puntos de ancho. Unidad " .. u.uF },
            { t = "ec", s = "k11 = E·A/L = 200000000*0.01/6 = 333333.33 kN/m + 12·E·I/L^3 = 1111.11 + otrapalabramuylargasinespaciosquenocabeenunalineaniaunqueseaunaecuacion" },
            { t = "tab", cab = { "Nodo", "x [m]", "y [m]", "Apoyo", "Fx [kN]", "Fy [kN]" },
              filas = { { "1", "0", "0", "empotrado con resorte y asentamiento", "1234567.89", "-10" }, { "2", "6", "0", "-", "0", "0" } } },
            { t = "mat", s = "K global", u = u.uF .. ", m", fil = fil, col = col, m = m },
            { t = "mat", s = "F", u = u.uF, fil = { "u1", "v1" }, col = { "" }, m = { { 10 }, { -20.5 } } },
            { t = "ok", s = "Residuo: correcto" }, { t = "mal", s = "Continuidad: revisar" },
          }
        end }
      end
      return { metodo = "Falso", caps = caps }
    end,
  }
end
M.METODOS[1] = falso(23)
H.ejemplo("Viga apoyada")
key("3")
eq(R.modo, "mem")
check(shown("Capitulo 1") and shown("1/23") and shown("Subtitulo 1"), "cabecera con titulo y 1/23")
eq(boton("m_prev") and boton("m_next") and boton("m_ind") and boton("r_volver") and true, true, "barra de la memoria")
CAS.disponible()
check(boton("m_cas") == nil, "sin CAS no hay boton Comprobar CAS")
check(boton("m_met") == nil, "con un metodo no hay boton Metodo")
png("mem_01_inicio")
recorrer("falso")
do
  -- numeros compactos y columnas en grupos de 6
  local visto = {}
  M.scroll = 0
  for _ = 1, 80 do
    mock.paint()
    for _, t in ipairs(mock.screen_text()) do visto[t.text] = t end
    key("down")
  end
  local g7 = { getStringWidth = function(_, t) return mock.string_width(t, "r", 7) end }
  local function fm(v, tope) return M.numero(g7, v, tope or math.abs(v), 43) end
  check(fm(-1.23456789e-7):match("^%-1%.23%d*e%-7$"), "cientifica para pequenos: " .. fm(-1.23456789e-7))
  eq(fm(9.87654321e12), "9.8765e12", "cientifica para grandes")
  eq(fm(1e-8, 100), "0", "|v| < 1e-9 max como 0"); eq(fm(200000), "2e5"); eq(fm(0.0012346), "0.0012346")
  check(visto["3.3333e5"], "cientifica desde 1e5")
  check(visto["-12346"], "cinco cifras")
  check(visto["θ6"] and visto["θ7"] and visto["θ9"], "todas las columnas")
  check(visto["θ7"].x < visto["θ6"].x, "la columna 7 empieza un grupo nuevo")
  check(visto["0"] ~= nil, "valor despreciable como 0")
  check(visto["Residuo: correcto"].color[2] == 140, "ok en verde")
  check(visto["Continuidad: revisar"].color[1] == 190, "mal en rojo")
  M.scroll = 0
end
-- desplazamiento, indicadores y nota de unidades
mock.paint(); check(mock.has_text("v"), "indicador de que hay mas abajo")
key("down"); eq(M.scroll, 1, "abajo desplaza una linea"); key("up"); key("up"); eq(M.scroll, 0, "arriba no baja de 0")
for _ = 1, 14 do key("down") end
check(shown("[kN, m]"), "nota de unidad de la matriz visible en la cabecera"); png("mem_02_matriz")
for _ = 1, 300 do key("down") end
mock.paint()
check(shown("Continuidad: revisar"), "se llega al final")
png("mem_03_final")
local tope = M.scroll
key("up"); eq(M.scroll, tope - 1, "al final, arriba responde a la primera")
-- capitulos
key("right"); eq(M.icap, 2); eq(M.scroll, 0); check(shown("2/23"))
key("left"); key("left"); eq(M.icap, 23, "izquierda desde el primero va al ultimo")
key("right"); eq(M.icap, 1)
clic_boton("m_next"); eq(M.icap, 2, "boton >"); clic_boton("m_prev"); eq(M.icap, 1, "boton <")
-- se compone una sola vez
mock.paint()
local g0 = generados
for _ = 1, 20 do mock.paint(); key("down") end
eq(generados, g0, "pintar y desplazar no vuelve a componer el capitulo")
-- indice
key("i"); check(D.activo() ~= nil and shown("Capitulo 1"), "i abre el indice"); png("mem_04_indice")
key("escape"); eq(R.modo, "mem", "ESC cierra solo el indice")
key("enter"); check(D.activo() ~= nil, "ENTER abre el indice")
key("7"); check(D.activo() == nil, "digito elige"); eq(M.icap, 7)
key("i")
for _ = 1, 14 do key("down") end
check(shown("Capitulo 21"), "el indice se desplaza"); check(not mock.has_text("Capitulo 3 "), "arriba quedo fuera")
key("3"); check(D.activo() == nil, "digito con el indice desplazado"); eq(M.icap, 3); eq(R.modo, "mem")
key("i"); for _ = 1, 9 do key("down") end; key("enter"); eq(M.icap, 12, "flechas + ENTER")
clic_boton("m_ind"); check(D.activo() ~= nil, "boton Indice"); key("escape")

-- teclas que no deben hacer nada raro
local s0, sx = V.s, #ED.m.nodos
key("+"); key("-"); key("f"); key("z"); key("delete"); key("backspace")
eq(V.s, s0, "sin zoom en la memoria"); eq(#ED.m.nodos, sx, "DEL no borra")
mock.click(150, 120); mock.move(100, 100); mock.drag(100, 100, 160, 130); mock.grab()
eq(R.modo, "mem"); eq(V.s, s0); check(D.activo() == nil, "clic en la memoria no abre nada")

-- ------------------------------------------------------------- invalidacion
print("-- invalidacion")
M.ir_cap(5); mock.paint(); g0 = generados
key("q"); eq(U.actual, "N-m"); mock.paint()
check(generados == g0 + 1 and M.icap == 5, "cambio de unidades recompone y conserva el capitulo")
check(shown("Capitulo 5"))
U.set("kN-m"); R.unidades_cambiaron(); mock.paint(); g0 = generados
ED.hacer(function(m) return ED.set_carga_nodo(m, 2, 0, -5, 0) end); mock.paint()
check(generados == g0 + 1 and M.icap == 5 and R.modo == "mem", "cambio de modelo recompone")
g0 = generados
key("u"); mock.paint(); check(generados == g0 + 1 and R.modo == "mem" and R.res, "deshacer en Memoria vuelve a resolver")
key("y"); mock.paint(); check(R.modo == "mem" and R.res, "rehacer en Memoria")
M.METODOS[1] = falso(3); mock.paint(); eq(M.icap, 1, "capitulo que ya no existe: vuelve al primero")
-- estado de error
ED.hacer(function(m) m.nodos[1].apoyo = nil; m.nodos[2].apoyo = nil; return true end)
eq(R.modo, "mem"); check(shown("No se puede resolver") and shown("Falta un apoyo"), "cuadro de error de siempre")
key("down"); key("right"); key("i"); key("enter"); key("x"); check(D.activo() == nil, "en error no hay indice")
png("mem_05_error")
key("u"); key("u"); mock.paint(); check(R.res ~= nil and mock.has_text("Capitulo"), "al corregir vuelve la memoria")
key("escape"); eq(R.modo, nil, "ESC vuelve a Estructura")

-- metodo que no aplica / que falla / que no existe
M.METODOS[1] = { nombre = "No", aplica = function() return false, "Solo sirve para vigas" end, generar = error }
H.ejemplo("Viga apoyada"); key("3"); check(shown("Solo sirve para vigas"), "motivo de aplica"); key("1")
M.METODOS[1] = { nombre = "Roto", aplica = function() return true end, generar = function() error("boom") end }
key("3"); check(shown("No se pudo generar"), "generar que falla"); key("1")
M.METODOS[1] = { nombre = "Roto2", aplica = function() return true end,
  generar = function() return { caps = { { titulo = "X", bloques = function() error("bum") end } } } end }
key("3"); check(shown("Error al componer"), "bloques que falla"); key("1")
M.METODOS[1] = "metodos.no_existe"
key("3"); check(shown("no disponible"), "modulo ausente"); key("1")
-- dos metodos: aparece el boton
M.METODOS[1] = falso(3)
M.METODOS[2] = { nombre = "Otro", aplica = function() return true end,
  generar = function() return { caps = { { titulo = "Otro cap", bloques = function() return {} end } } } end }
mock.set_cas("simult")
key("3"); check(boton("m_met") and boton("m_cas"), "botones Metodo y Comprobar CAS")
limpio("barra con dos metodos"); png("mem_06_dos_metodos")
clic_boton("m_met"); check(D.activo() ~= nil and shown("Otro"), "menu de metodos"); key("2")
check(shown("Otro cap"), "cambia de metodo")
M.METODOS[2] = nil; M.elegir_metodo(1); key("1")
mock.set_cas("off")

-- --------------------------------------------------------------------- CAS
print("-- comprobacion con CAS")
do
  local txt = CAS.texto_simult({ { 2, -1e-5 }, { -3.5, 4e20 } }, { -1, 0.5 }, 2)
  eq(txt, "simult([[2,(-1*10^(-5))][(-3.5),4*10^(20)]],[[(-1)][0.5]])", "texto de simult")
  eq(CAS.simult({ { 1 } }, { 1 }, 1), nil, "sin CAS: nil")
  local function con(respuesta)
    math.evalStr = function() return respuesta end
    local v, por = CAS.simult({ { 1, 0 }, { 0, 1 } }, { 1, 2 }, 2)
    math.evalStr = nil
    return v, por
  end
  for _, s in ipairs({ "[[1][2]]", "[[1],[2]]", "{1, 2}", " [ [1.] [2.E0] ] ", "[[2/2][2\238\128\1280]]" }) do
    local v = con(s)
    check(v and v[1] == 1 and v[2] == 2, "parse " .. s)
  end
  local v = con("[[\226\136\1461.5\238\128\128\226\136\1462][2]]")
  check(v and math.abs(v[1] + 0.015) < 1e-12, "menos U+2212 y E cientifica")
  for _, s in ipairs({ "", "[[x1][x2]]", "simult(...)", "[[1]]", "[[undef][1]]" }) do
    local r, por = con(s)
    check(r == nil and type(por) == "string" and por ~= "", "rechaza '" .. s .. "'")
  end
end
M.METODOS[1] = real
local function ir_final() for _ = 1, 400 do key("down") end; mock.paint() end
local function pantalla()
  mock.paint()
  local t = {}
  for _, x in ipairs(mock.screen_text()) do if x.y >= V.rect.y and x.y < mock.H - 16 then t[#t + 1] = x.text end end
  return table.concat(t, " ")
end
H.ejemplo("Portal")
mock.set_cas("simult")
key("3")
for _ = 1, 60 do mock.paint() end
eq(mock.cas_llamadas, 0, "on.paint nunca llama al CAS")
key("x")
eq(mock.cas_llamadas, 1, "una llamada por pulsacion")
check(mock.cas_ultima:find("^approx%(simult%(%[%["), "expresion enviada")
check(shown("CAS: coincide"), "aviso en la barra de estado")
check(pantalla():find("coincide con la solución propia", 1, true), "el resultado se ve enseguida")
limpio("CAS ok"); png("mem_07_cas_ok")
clic_boton("m_cas"); eq(mock.cas_llamadas, 2, "boton Comprobar CAS")
for _, caso in ipairs({ { "eco", "no numérico" }, { "nil", "no contestó" }, { "error", "dio un error" } }) do
  mock.set_cas(caso[1])
  local ok = pcall(mock.key, "x")
  check(ok, "el CAS " .. caso[1] .. " no revienta")
  check(pantalla():find(caso[2], 1, true), "explica el fallo: " .. caso[1] .. " -> " .. pantalla())
  eq(R.modo, "mem")
  limpio("CAS " .. caso[1])
end
-- respuesta numerica pero distinta
math.evalStr = function()
  local S = env.require("core.solver")
  local n = S.sistema(ED.m).nf
  local t = {}
  for i = 1, n do t[i] = "[1]" end
  return "[" .. table.concat(t) .. "]"
end
key("x")
check(pantalla():find("NO coincide", 1, true), "discrepancia en rojo"); limpio("CAS mal"); png("mem_08_cas_mal")
-- documento con 6 cifras (Flotante 6): el redondeo no se confunde con una discrepancia
do
  local d, S = {}, env.require("core.solver")
  local sis = S.sistema(ED.m)
  for f = 1, sis.nf do
    local g = sis.inv[f]
    local nd = R.res.d[math.floor((g - 1) / 3) + 1]
    d[f] = string.format("[%.5e]", ({ nd.ux, nd.uy, nd.rz })[(g - 1) % 3 + 1]):gsub("e", "\238\128\128")
  end
  local previo = math.evalStr
  math.evalStr = function() return "[" .. table.concat(d) .. "]" end
  key("x")
  check(shown("CAS: coincide"), "6 cifras: coincide")
  math.evalStr = previo
  key("x")
end
-- cambiar el modelo borra la comprobacion
ED.hacer(function(m) return ED.set_carga_nodo(m, 2, 3, 0, 0) end)
ir_final(); check(not pantalla():find("NO coincide", 1, true), "la comprobacion vieja se descarta")
-- mas de 12 GDL
mock.set_cas("simult")
H.nuevo()
ED.hacer(function(m)
  for i = 0, 5 do ED.agregar_nodo(m, i * 2, 0) end
  for i = 1, 5 do ED.agregar_barra(m, i, i + 1) end
  ED.set_apoyo_tipo(m, 1, "empotrado")
  return true
end)
key("3"); eq(R.modo, "mem"); key("x")
eq(mock.cas_llamadas, 0, "nf > 12: no se llama al CAS")
check(pantalla():find("15 GDL libres", 1, true), "explica el limite")
-- nf = 0
H.nuevo()
ED.hacer(function(m)
  ED.agregar_nodo(m, 0, 0); ED.agregar_nodo(m, 4, 0); ED.agregar_barra(m, 1, 2)
  ED.set_apoyo_tipo(m, 1, "empotrado"); ED.set_apoyo_tipo(m, 2, "empotrado")
  return true
end)
key("3"); key("x"); eq(mock.cas_llamadas, 0, "nf = 0: no se llama"); check(pantalla():find("no hay grados de libertad", 1, true))
-- CAS ausente
mock.set_cas("off")
key("1"); H.ejemplo("Portal"); key("3")
check(boton("m_cas") == nil, "sin CAS no hay boton")
key("x"); check(shown("CAS: sin comprobar") and pantalla():find("no está disponible", 1, true), "tecla x sin CAS lo dice")
key("1")

-- -------------------------------------------------------------------- basura
print("-- basura por on.paint")
do
  H.ejemplo("Portal"); key("3")
  for _ = 1, 8 do key("down") end
  mock.paint()
  local noop, w30 = function() end, function() return 30 end
  local nulo = setmetatable({}, { __index = function(_, k)
    if k == "getStringWidth" then return w30 end
    return noop
  end })
  env.on.paint(nulo); env.collectgarbage("collect")
  local m0 = env.collectgarbage("count")
  for _ = 1, 100 do env.on.paint(nulo) end
  local kb = (env.collectgarbage("count") - m0) / 100
  print(string.format("   basura por on.paint (memoria): %.2f KB", kb))
  check(kb < 1.5, "on.paint en Memoria casi no genera basura: " .. kb)
  key("1")
end

-- ------------------------------------------------------------------- guardar
print("-- guardar y restaurar")
H.ejemplo("Portal"); H.set_tool("carga"); key("3")
local doc = mock.save()
eq(doc.cfg.tool, "carga", "se guarda la herramienta de modelado")
mock.restore(doc); eq(R.modo, nil, "restore vuelve a Estructura"); eq(H.tool, "carga")

-- ----------------------------------------------------------------- expresiones
print("-- expresiones")
for s, v in pairs({ ["2*3"] = 6, ["5/2"] = 2.5, ["sqrt(2)"] = math.sqrt(2), ["2^3"] = 8, ["(1+2)*4"] = 12,
    ["-2^2"] = -4, ["2^-1"] = 0.5, ["2^3^2"] = 512, ["pi/2"] = math.pi / 2, ["\207\128*2"] = 2 * math.pi,
    ["1e-3"] = 1e-3, ["2,5*2"] = 5, ["\226\136\1463+1"] = -2, ["--2"] = 2, ["1.5E+2"] = 150, [".5"] = 0.5,
    ["10-2-3"] = 5, ["12/2/3"] = 2, ["\226\136\154(9)"] = 3, ["3\194\178"] = 9, [" 7 "] = 7, ["sqrt(sqrt(16))*2"] = 4 }) do
  local r = D.parse_num(s)
  check(r and math.abs(r - v) < 1e-12, "expresion " .. s .. " = " .. tostring(r))
end
for _, s in ipairs({ "", "1/0", "0/0", "2+", "(2", "2)", "0x10", "nan", "inf", "abc", "1..2", "sqrt(-1)", "sqrt2",
    "2e", "1/(2-2)", "10^1000", "2pi", "*3", "()" }) do
  eq(D.parse_num(s), nil, "no es numero: '" .. s .. "'")
end
do
  local val
  D.form({ titulo = "t", campos = { { id = "a", etq = "a (m)", valor = 1 } }, aceptar = function(v) val = v.a end })
  for _, c in ipairs({ "(", "1", "+", "2", ")", "*", "4", "^", "2", "/", "s", "q", "r", "t", "(", "4", ")" }) do key(c) end
  check(shown("(1+2)*4^2/sqrt(4)|"), "el campo muestra la expresion completa");   for _ = 1, 8 do key("9") end
  mock.paint()
  local ok, t = mock.has_text("(1+2)")
  check(ok and #t.text == 21 and t.x + t.w < 305, "limite de 20 caracteres dentro de la caja")
  png("mem_09_expresion")
  for _ = 1, 3 do key("backspace") end
  key("enter"); eq(val, 24, "ENTER evalua")
  D.form({ titulo = "t", campos = { { id = "a", etq = "a", valor = 1 } }, aceptar = function(v) val = v.a end })
  key("\207\128"); key("backspace"); key("2"); mock.env.on.charIn("\226\136\154("); key("4"); key("enter")
  check(D.activo() ~= nil, "2sqrt sin operador no es valido"); key("escape")
  D.form({ titulo = "t", campos = { { id = "n", etq = "n", tipo = "texto", valor = "" } }, aceptar = function(v) val = v.n end })
  for c in ("abcdefghijklmnopqrst"):gmatch(".") do key(c) end
  key("enter"); eq(#val, 14, "el texto sigue en 14")
end

-- ayuda y leyenda
H.ayuda()
do
  local todo = ""
  for _ = 1, 80 do todo = todo .. pantalla(); key("down") end
  for _, s in ipairs({ "PESTAÑAS", "MEMORIA", "sqrt(2)", "HERRAMIENTAS" }) do check(todo:find(s, 1, true), "ayuda: " .. s) end
  key("escape")
end

-- ------------------------------------------------------------ metodo de verdad
print("-- rigidez real")
M.METODOS[1] = real
M.reiniciar()
if pcall(env.require, "metodos.rigidez") then
  mock.set_cas("simult")
  for _, nombre in ipairs(ED.ejemplos) do
    for _, un in ipairs({ "kN-m", "N-m", "tf-m" }) do
      U.set(un); R.unidades_cambiaron()
      H.ejemplo(nombre); key("3")
      eq(R.modo, "mem", nombre)
      local _, n = M.capitulo()
      check(n and n >= 8, nombre .. ": capitulos " .. tostring(n))
      for k = 1, n or 0 do
        M.ir_cap(k)
        recorrer(nombre .. " " .. un .. " cap " .. k)
        check(not mock.has_text("Error al componer"), nombre .. " cap " .. k)
        if un == "kN-m" and nombre == "Portal" then png(string.format("mem_10_portal_cap%02d", k)) end
      end
      key("x")
      local p = pantalla()
      check(not p:find("NO coincide", 1, true), nombre .. " " .. un .. ": CAS no contradice")
      key("1")
    end
  end
  U.set("kN-m"); R.unidades_cambiaron()
  mock.set_cas("off")
else
  print("   (metodos.rigidez todavia no existe)")
end

-- ------------------------------------------------ metodos, opciones y sistema
print("-- metodo, opciones y sistema")
local visto_op, visto_opc
local sis_x = { 12.5, -40 }
local function con_opciones(lista_n)
  return {
    id = "conop", nombre = "Método de las fuerzas",
    aplica = function() return true end,
    opciones = function(modelo, res, op)
      visto_opc = op
      local out = {}
      for k, n in ipairs(lista_n) do
        local id = (n == 1) and "terminos" or "red"
        local items = (n == 1) and { "M y N", "Solo M" } or { "R1y", "R2y", "R3y", "M de extremo 1-i", "N barra 2" }
        local auto = (n == 1) and { 1 } or { 1, 2, 3 }
        out[k] = { id = id, titulo = (n == 1) and "Términos" or "Redundantes", items = items, n = n,
                   sel = (op and op[id]) or auto }
      end
      return out
    end,
    generar = function(modelo, res, u, op)
      visto_op = op
      return { metodo = "Método de las fuerzas",
        caps = { { titulo = "Compatibilidad y solución", bloques = function() return { { t = "p", s = "δ·X = −δ0" } } end } },
        sistema = function()
          return { A = { { 2, 1 }, { 1, 3 } }, b = { 2 * sis_x[1] + sis_x[2], sis_x[1] + 3 * sis_x[2] },
                   x = { sis_x[1], sis_x[2] }, etq = { "X1", "X2" }, clase = { 3, 4 } }
        end }
    end,
  }
end
local function lista(t) return t and table.concat(t, ",") or "nil" end
local no_aplica = { id = "pend", nombre = "Pendiente-deflexión",
  aplica = function() return false, "No aplica a cerchas puras" end,
  opciones = function() return { { id = "z", titulo = "Z", items = { "a" }, n = 1 } } end, generar = error }

-- todas las combinaciones de la barra de herramientas
local n_png = 11
for _, varios in ipairs({ false, true }) do
  for _, opc in ipairs({ false, true }) do
    for _, cas in ipairs({ false, true }) do
      key("1"); M.reiniciar(); mock.set_cas(cas and "simult" or "off")
      local met = con_opciones(opc and { 3 } or {})
      M.METODOS = varios and { met, no_aplica } or { met }
      H.ejemplo("Portal"); key("3")
      local label = "barra metodo=" .. tostring(varios) .. " opc=" .. tostring(opc) .. " cas=" .. tostring(cas)
      eq(boton("m_met") ~= nil, varios, label .. " Método")
      eq(boton("m_opc") ~= nil, opc, label .. " Opciones")
      eq(boton("m_cas") ~= nil, cas, label .. " CAS")
      local previo = 0
      for _, b in ipairs(H.botones) do
        check(b.x >= previo and b.x + b.w <= mock.W and b.y >= H.TAB_H and b.y + b.h <= V.rect.y, label .. " " .. b.id)
        previo = b.x + b.w
      end
      eq(H.botones[#H.botones].id, "r_volver", label .. " Modelar al final")
      check(shown("Método de las fuerzas"), label .. ": nombre del metodo en la cabecera")
      limpio(label)
      png(string.format("mem_%02d_barra_%d%d%d", n_png, varios and 1 or 0, opc and 1 or 0, cas and 1 or 0))
      n_png = n_png + 1
    end
  end
end

-- metodo que no aplica
mock.set_cas("simult")
key("tab"); check(shown("Pendiente-deflexión (no aplica)"), "marca (no aplica)")
png("mem_19_menu_metodo")
key("2"); check(shown("No aplica a cerchas puras"), "el motivo es el unico capitulo")
eq(select(2, M.capitulo()), 1); eq(boton("m_opc"), nil, "sin Opciones si no aplica")
key("o"); check(D.activo() == nil, "o sin opciones no abre nada")
key("x"); check(pantalla():find("no tiene aquí un sistema", 1, true), "CAS sin sistema"); eq(mock.cas_llamadas, 0)
eq(M.id_metodo(), "pend")
-- un modulo ausente no aparece en el menu
M.METODOS = { "metodos.no_existe", con_opciones({}), no_aplica }; M.elegir_metodo(2)
eq(#M.disponibles(), 2, "modulo ausente fuera del menu")
M.METODOS = { con_opciones({ 3 }), no_aplica }; M.elegir_metodo(1)

-- multiple: marcar, contar, Listo, ESC, Automático
eq(visto_op, nil); mock.paint(); eq(visto_op, nil, "sin eleccion: op = nil")
key("o"); check(D.activo() ~= nil and shown("Redundantes 3/3"), "o abre la lista con contador")
check(shown("[x] R3y") and shown("[ ] M de extremo 1-i") and shown("Listo") and shown("Automático"), "marcas")
png("mem_20_redundantes")
key("3"); check(shown("Redundantes 2/3") and shown("[ ] R1y"), "desmarcar reabre"); eq(D.activo().sel, 3, "misma posicion")
key("1"); check(D.activo() ~= nil and shown("Marque exactamente 3 (lleva 2)."), "Listo con 2 explica y sigue")
png("mem_21_listo_mal")
key("escape"); check(D.activo() == nil and R.modo == "mem", "ESC descarta"); mock.paint(); eq(visto_op, nil)
clic_boton("m_opc"); check(shown("Redundantes 3/3"), "boton Opciones; lo descartado no queda")
key("3"); key("6"); check(shown("Redundantes 3/3") and shown("[x] M de extremo 1-i"))
key("1"); check(D.activo() == nil, "Listo cierra"); mock.paint()
eq(lista(visto_op and visto_op.red), "2,3,4", "op llega a generar")
key("o"); for _ = 1, 4 do key("down") end; key("enter"); eq(D.activo().sel, 5, "flechas + ENTER conservan posicion")
key("escape")
key("o"); key("2"); mock.paint(); eq(visto_op, nil, "Automático borra la eleccion")
-- el menu largo conserva el desplazamiento
do
  local largo = { id = "largo", nombre = "Largo", aplica = function() return true end,
    opciones = function() local it = {}; for i = 1, 30 do it[i] = "R" .. i end
      return { { id = "red", titulo = "Redundantes", items = it, n = 2, sel = { 1, 2 } } } end,
    generar = function() return { caps = { { titulo = "c", bloques = function() return {} end } } } end }
  M.METODOS = { largo }; M.elegir_metodo(1); key("o")
  for _ = 1, 20 do key("down") end
  local top, sel = D.activo().top, D.activo().sel
  key("enter"); check(D.activo().top == top and D.activo().sel == sel and top > 1, "reabre en el mismo sitio")
  key("escape")
  M.METODOS = { con_opciones({ 3 }), no_aplica }; M.elegir_metodo(1)
end

-- las elecciones se guardan por metodo y se borran al cambiar el modelo
key("o"); key("3"); key("6"); key("1")
M.elegir_metodo(2); M.elegir_metodo(1); mock.paint()
eq(lista(visto_op and visto_op.red), "2,3,4", "se conserva al cambiar de metodo")
key("q"); mock.paint(); eq(lista(visto_op and visto_op.red), "2,3,4", "se conserva al cambiar unidades")
U.set("kN-m"); R.unidades_cambiaron()
visto_op = "?"; ED.hacer(function(m) return ED.set_carga_nodo(m, 2, 3, 0, 0) end); mock.paint()
eq(visto_op, nil, "cambio de modelo: vuelve a automatico"); eq(visto_opc, nil)
-- varias opciones: primero se elige cual; n = 1 fija directamente
M.METODOS = { con_opciones({ 3, 1 }) }; M.elegir_metodo(1)
key("o"); check(shown("Opciones del método") and shown("Términos") and shown("Redundantes"), "menu de opciones")
png("mem_22_opciones")
key("2"); check(shown("Solo M") and shown("Automático"), "lista n = 1")
key("2"); check(D.activo() == nil, "n = 1 fija directo"); mock.paint()
eq(lista(visto_op and visto_op.terminos), "2")
key("o"); key("1"); eq(D.activo().sel, 1); key("escape")
key("o"); key("2"); eq(D.activo().sel, 2, "marca lo vigente"); key("3"); mock.paint(); eq(visto_op, nil, "Automático n = 1")

-- CAS sobre un sistema que no es el de rigidez
mock.set_cas("simult"); key("x")
eq(mock.cas_llamadas, 1)
check(mock.cas_ultima:find("simult([[2,1][1,3]]", 1, true), "resuelve el sistema del documento: " .. mock.cas_ultima)
check(shown("CAS: coincide") and pantalla():find("Método de las fuerzas: coincide", 1, true), "nombra el metodo")
limpio("CAS fuerzas"); png("mem_23_cas_fuerzas")
math.evalStr = function() return "[[12.5][-41]]" end
key("x"); check(pantalla():find("NO coincide", 1, true) and pantalla():find("X2", 1, true), "incognita X2")
math.evalStr = nil
mock.set_cas("off")

-- persistencia del metodo
M.METODOS = { real, con_opciones({}) }
key("1"); M.reiniciar(); H.ejemplo("Portal"); key("3"); M.elegir_metodo(2); key("1"); key("3")
eq(M.id_metodo(), "conop", "persiste con el documento abierto")
ED.hacer(function(m) return ED.set_carga_nodo(m, 2, 4, 0, 0) end); eq(M.id_metodo(), "conop", "y al cambiar el modelo")
local guardado = mock.save(); eq(guardado.cfg.metodo, "conop", "cfg.metodo")
M.reiniciar(); mock.restore(guardado)
eq(R.modo, nil, "se reabre en Estructura"); eq(M.id_metodo(), "conop", "metodo restaurado")
guardado.cfg.metodo = nil; mock.restore(guardado); eq(M.id_metodo(), "rigidez", "documento viejo")
guardado.cfg.metodo = "no_existe"; mock.restore(guardado); eq(M.id_metodo(), "rigidez", "metodo desconocido")
guardado.cfg = nil; mock.restore(guardado); eq(M.id_metodo(), "rigidez", "sin cfg")

-- los metodos reales que ya existan
M.METODOS = todos
for _, nombre in ipairs(ED.ejemplos) do
  key("1"); M.reiniciar(); mock.set_cas("simult"); H.ejemplo(nombre); key("3")
  for _, i in ipairs(M.disponibles()) do
    M.elegir_metodo(i); mock.paint()
    local label = nombre .. " " .. tostring(M.id_metodo())
    limpio(label)
    local _, n = M.capitulo()
    for k = 1, n or 0 do
      M.ir_cap(k); recorrer(label .. " cap " .. k)
      check(not mock.has_text("Error al componer"), label .. " cap " .. k)
      if nombre == (({ tresmom = 1, dobleint = 1, macaulay = 1, areamom = 1, conjugada = 1 })[M.id_metodo()] and "Viga continua" or (M.id_metodo() == "nudoscer" or M.id_metodo() == "ritter") and "Cercha" or "Portal") and i > 1 then png(string.format("mem_3%d_%s_cap%02d", i, M.id_metodo(), k)) end
    end
    check(not mock.has_text("No se pudo generar"), label)
    key("x"); check(not pantalla():find("NO coincide", 1, true), label .. ": CAS no contradice")
  end
end
mock.set_cas("off"); key("1")

-- ------------------------------------------------------ cercha compleja (Henneberg)
print("-- memoria de una cercha compleja")
do
  local x = require("casos_cercha").casos.compleja
  M.METODOS = todos
  key("1"); M.reiniciar(); mock.set_cas("simult"); H.nuevo()
  ED.hacer(function(m) m.nodos, m.barras = x.nodos, x.barras; return true end)
  key("3")
  check(M.fijar_metodo("henneberg"), "Henneberg disponible")
  mock.paint()
  local _, n = M.capitulo()
  eq(n, 10, "capitulos de Henneberg")
  for k = 1, n or 0 do
    M.ir_cap(k); recorrer("compleja henneberg cap " .. k)
    check(not mock.has_text("Error al componer"), "compleja henneberg cap " .. k)
    png(string.format("mem_39_henneberg_cap%02d", k))
  end
  check(not mock.has_text("No se pudo generar"), "compleja henneberg")
  mock.set_cas("off"); key("1"); H.nuevo()
end

-- ------------------------------------------------------ portico de 2 vanos y 2 pisos
print("-- memoria de un portico (aproximado: cargas verticales)")
do
  local x = require("casos_portico").casos["2x2"]
  M.METODOS = todos
  key("1"); M.reiniciar(); mock.set_cas("simult"); H.nuevo()
  ED.hacer(function(m) m.nodos, m.barras = x.nodos, x.barras; return true end)
  key("3")
  check(M.fijar_metodo("aprvert"), "Aproximado vertical disponible")
  mock.paint()
  local _, n = M.capitulo()
  eq(n, 12, "capitulos del aproximado")
  for k = 1, n or 0 do
    M.ir_cap(k); recorrer("2x2 aprvert cap " .. k)
    check(not mock.has_text("Error al componer"), "2x2 aprvert cap " .. k)
    png(string.format("mem_39_aprvert_cap%02d", k))
  end
  check(not mock.has_text("No se pudo generar"), "2x2 aprvert")
  mock.set_cas("off"); key("1"); H.nuevo()
end

-- ------------------------------------------------------ portico con carga lateral (portal)
print("-- memoria de un portico (aproximado: portal)")
do
  local C = require("casos_portico")
  local x = C.lateral(C.casos["2x2"], "nodos der")
  M.METODOS = todos
  key("1"); M.reiniciar(); mock.set_cas("simult"); H.nuevo()
  ED.hacer(function(m) m.nodos, m.barras = x.nodos, x.barras; return true end)
  key("3")
  check(M.fijar_metodo("portal"), "Portal disponible")
  mock.paint()
  local _, n = M.capitulo()
  eq(n, 8, "capitulos del portal")
  for k = 1, n or 0 do
    M.ir_cap(k); recorrer("2x2 portal cap " .. k)
    check(not mock.has_text("Error al componer"), "2x2 portal cap " .. k)
    png(string.format("mem_39_portal_cap%02d", k))
  end
  check(not mock.has_text("No se pudo generar"), "2x2 portal")
  mock.set_cas("off"); key("1"); H.nuevo()
end

-- ------------------------------------------------------ portico con carga lateral (voladizo)
print("-- memoria de un portico (aproximado: voladizo)")
do
  local C = require("casos_portico")
  local x = C.lateral(C.casos["2x2"], "nodos der")
  M.METODOS = todos
  key("1"); M.reiniciar(); mock.set_cas("simult"); H.nuevo()
  ED.hacer(function(m) m.nodos, m.barras = x.nodos, x.barras; return true end)
  key("3")
  check(M.fijar_metodo("voladizo"), "Voladizo disponible")
  mock.paint()
  local _, n = M.capitulo()
  eq(n, 8, "capitulos del voladizo")
  for k = 1, n or 0 do
    M.ir_cap(k); recorrer("2x2 voladizo cap " .. k)
    check(not mock.has_text("Error al componer"), "2x2 voladizo cap " .. k)
    png(string.format("mem_39_voladizo_cap%02d", k))
  end
  check(not mock.has_text("No se pudo generar"), "2x2 voladizo")
  mock.set_cas("off"); key("1"); H.nuevo()
end

-- ------------------------------------------------------ estructura inestable
print("-- memoria de una estructura inestable")
do
  local function rodillos()
    H.nuevo()
    ED.hacer(function(m)
      ED.agregar_nodo(m, 0, 0); ED.agregar_nodo(m, 6, 0); ED.agregar_barra(m, 1, 2)
      ED.set_apoyo_tipo(m, 1, "rodilloX"); ED.set_apoyo_tipo(m, 2, "rodilloX")
      ED.set_carga_nodo(m, 2, 0, -10, 0)
      return true
    end)
  end
  local function en_mem(label)
    eq(R.modo, "mem", label .. ": en Memoria")
    check(R.res == nil and R.mec ~= nil and R.mec.inestable and R.mec.clasif.tipo == "inestable", label .. ": Res.mec")
    check(R.pantalla_completa() and not R.activo(), label .. ": pantalla completa")
  end
  M.METODOS = todos
  M.reiniciar(); U.set("kN-m"); rodillos()
  key("2"); eq(R.modo, nil, "Diagramas no entra"); eq(R.res, nil)
  check(shown("Inestable"), "Diagramas explica el error")
  H.resolver(); eq(R.modo, nil, "Resolver no entra")
  key("3"); en_mem("3")
  eq(M.id_metodo(), "estab", "se elige Equilibrio y estabilidad")
  check(shown("Inestable"), "aviso al entrar")
  png("mem_40_inestable_aviso")
  eq(boton("m_opc"), nil, "sin Opciones"); check(boton("m_met") and boton("m_ind"), "barra de Memoria")
  key("down"); check(shown("Equilibrio y estabilidad"), "cabecera con el metodo")
  check(H.texto_estado():find("cap", 1, true), "estado de la Memoria: " .. H.texto_estado())
  local _, n = M.capitulo()
  eq(n, 6, "capitulos de una inestable")
  for k = 1, n do
    M.ir_cap(k); recorrer("inestable cap " .. k)
    check(not mock.has_text("Error al componer"), "inestable cap " .. k)
    png(string.format("mem_41_inestable_cap%d", k))
  end
  M.ir_cap(1); key("right"); eq(M.capitulo(), 2, "flecha cambia de capitulo")
  clic_boton("m_next"); eq(M.capitulo(), 3); clic_boton("m_prev"); eq(M.capitulo(), 2)
  key("down"); key("up"); key("enter"); check(D.activo() ~= nil, "ENTER abre el indice"); key("escape")
  key("i"); check(D.activo() ~= nil, "i abre el indice"); key("escape")
  clic_boton("m_ind"); check(D.activo() ~= nil); key("escape")
  -- ningun camino entra en los diagramas
  for _, c in ipairs({ "2", "r", "n", "v", "m", "d", "t", "e", "f", "z", "+", "-", "0" }) do
    H.msg = nil; key(c); mock.paint(); en_mem("tecla " .. c)
  end
  key("2"); check(shown("Inestable"), "2 explica por que no")
  pestana("dia"); en_mem("pestana Diagramas")
  H.resolver(); en_mem("Resolver desde Memoria")
  H.toggle_def(); en_mem("deformada desde el menu")
  for _, mn in ipairs(mock.toolpalette_menu) do
    for i = 2, #mn do if mn[i][1] == "Diagramas (2)" then mn[i][2]() end end
  end
  en_mem("menu Diagramas")
  -- los demas metodos no aplican
  key("tab"); check(D.activo() ~= nil and shown("(no aplica)"), "menu de metodos"); key("escape")
  for _, i in ipairs(M.disponibles()) do
    M.elegir_metodo(i); mock.paint()
    if M.id_metodo() ~= "estab" then
      check(pantalla():find("la estructura es inestable", 1, true), M.id_metodo() .. ": no aplica")
      eq(select(2, M.capitulo()), 1, M.id_metodo()); eq(boton("m_opc"), nil)
      key("o"); check(D.activo() == nil, "o sin opciones")
      limpio("inestable " .. M.id_metodo())
    end
  end
  -- CAS y unidades
  M.fijar_metodo("estab"); mock.set_cas("simult")
  M.elegir_metodo(M.imet); mock.paint()
  check(boton("m_cas") ~= nil, "boton CAS")
  clic_boton("m_cas"); mock.paint(); en_mem("CAS"); check(shown("CAS: sin comprobar"), "CAS avisa")
  key("x"); key("o"); en_mem("x y o")
  mock.set_cas("off")
  key("q"); mock.paint(); en_mem("cambio de unidades"); M.ir_cap(1); recorrer("inestable otras unidades")
  U.set("kN-m"); R.unidades_cambiaron()
  -- editar hasta que sea estable, deshacer y rehacer
  ED.hacer(function(m) return ED.set_apoyo_tipo(m, 1, "articulado") end); mock.paint()
  eq(R.modo, "mem"); check(R.res ~= nil and R.mec == nil, "estable: hay resultados")
  eq(M.id_metodo(), "estab"); eq(select(2, M.capitulo()), 6)
  check(not mock.has_text("Error al componer"))
  for k = 1, 6 do M.ir_cap(k); recorrer("estable cap " .. k) end
  M.fijar_metodo("rigidez"); mock.paint(); check(select(2, M.capitulo()) >= 8, "rigidez vuelve a aplicar")
  H.deshacer(); mock.paint(); en_mem("deshacer")
  check(pantalla():find("la estructura es inestable", 1, true), "rigidez: no aplica tras deshacer")
  H.rehacer(); mock.paint(); check(R.res ~= nil and R.mec == nil, "rehacer")
  check(select(2, M.capitulo()) >= 8)
  key("2"); eq(R.modo, R.ultimo, "estable: Diagramas entra"); check(R.modo ~= "mem" and R.res ~= nil)
  -- desde Diagramas, al volverse inestable, 3 abre estab
  H.deshacer(); eq(R.res, nil); check(R.mec ~= nil and R.modo == R.ultimo, "diagrama con error")
  mock.paint()
  key("3"); en_mem("desde Diagramas"); eq(M.id_metodo(), "estab", "desde Diagramas elige estab")
  key("escape"); eq(R.modo, nil, "ESC vuelve a Estructura"); eq(R.mec, nil, "se borra Res.mec")
  key("3"); en_mem("otra vez")
  clic_boton("r_volver"); eq(R.modo, nil, "boton Modelar")
  -- guardar y restaurar
  key("3"); local g = mock.save(); eq(g.cfg.metodo, "estab")
  mock.restore(g); eq(R.modo, nil); eq(R.mec, nil); eq(M.id_metodo(), "estab")
  pestana("mem"); en_mem("tras restaurar")
  H.set_tool("sel"); eq(R.modo, nil); ED.hacer(function(m) return ED.set_apoyo_tipo(m, 1, "articulado") end)
  eq(R.mec, nil, "editar en Estructura")
  -- otros errores no abren la Memoria
  H.nuevo(); ED.hacer(function(m) ED.agregar_nodo(m, 0, 0); ED.agregar_nodo(m, 4, 0); ED.agregar_barra(m, 1, 2); return true end)
  key("3"); eq(R.modo, nil, "sin apoyos no entra"); eq(R.mec, nil)
  H.nuevo()
end

-- ------------------------------------------------------ lineas de influencia
print("-- lineas de influencia: opcion numerica y grafica")
do
  M.METODOS = todos
  key("1"); M.reiniciar(); U.set("kN-m"); R.unidades_cambiaron(); mock.set_cas("off"); H.nuevo()
  ED.hacer(function(m)
    for _, x in ipairs({ 0, 5, 11, 16 }) do ED.agregar_nodo(m, x, 0) end
    for i = 1, 3 do ED.agregar_barra(m, i, i + 1, ED.PROPS_DEFECTO) end
    ED.set_apoyo_tipo(m, 1, "articulado")
    for i = 2, 4 do ED.set_apoyo_tipo(m, i, "rodilloX") end
    ED.agregar_carga_barra(m, 2, { t = "w", a = 0, b = 6, w1 = -10, w2 = -10, dir = "GY" })
    return true
  end)
  key("3"); eq(R.modo, "mem", "en Memoria"); eq(D.activo(), nil, "sin dialogos")
  check(M.fijar_metodo("influencia"), "Líneas de influencia disponible")
  mock.paint()
  local _, n = M.capitulo()
  eq(n, 7, "capitulos de influencia")
  local function que() M.ir_cap(2); mock.paint(); return pantalla() end
  check(que():find("x = 2.5 m", 1, true), "x automatica L/2: " .. que())
  -- opcion numerica
  key("o"); check(shown("x en la sección"), "lista de opciones"); key("3")
  check(shown("Escribir (vale 2.5 m)") and shown("Automático"), "menu de la opcion numerica")
  png("mem_38_influencia_opcion")
  key("1"); check(D.activo() ~= nil and shown("Valor [m]"), "campo numerico")
  for _, c in ipairs({ "7", "/", "4" }) do key(c) end
  key("enter"); check(D.activo() == nil, "acepta operaciones")
  check(que():find("x = 1.75 m", 1, true), "x = 7/4: " .. que())
  key("o"); key("3"); key("1")
  for _, c in ipairs({ "9", "*", "2" }) do key(c) end
  key("enter"); check(D.activo() ~= nil and shown("Debe estar entre 0 y 5 m"), "fuera de rango: avisa y no cierra")
  key("escape"); check(que():find("x = 1.75 m", 1, true), "fuera de rango no cambia")
  key("o"); key("3"); key("1"); key("\226\136\146"); key("1"); key("enter")
  check(D.activo() ~= nil and shown("Debe estar entre 0 y 5 m"), "bajo el minimo"); key("escape")
  key("o"); key("3"); key("1"); key("5"); key("enter")
  check(que():find("x = 5 m", 1, true), "el extremo vale")
  key("o"); key("3"); key("2"); check(que():find("x = 2.5 m", 1, true), "Automático la borra")
  -- capitulos y fotos
  for k = 1, n or 0 do
    M.ir_cap(k); recorrer("influencia cap " .. k)
    check(not mock.has_text("Error al componer"), "influencia cap " .. k)
    png(string.format("mem_39_influencia_cap%02d", k))
  end
  check(not mock.has_text("No se pudo generar"), "influencia")
  -- la grafica: entera o nada
  M.ir_cap(5)
  local function lineas_curva()
    mock.paint()
    local c = 0
    for _, o in ipairs(mock.last_ops) do
      if o[1] == "drawLine" then c = c + 1 end
    end
    return c
  end
  check(lineas_curva() > 250, "la grafica se dibuja: " .. lineas_curva())
  check(shown("1.0"), "maximo rotulado")
  local con, sin = 0, 0
  for s = 0, 20 do
    M.scroll = s
    local c = lineas_curva()
    if c > 250 then con = con + 1 else
      sin = sin + 1
      check(c < 20, "nada a medias: " .. c)
    end
  end
  check(con >= 1, "visible en alguna posicion")
  M.scroll = 0
  -- basura al pintar la grafica
  do
    mock.paint()
    local noop, w30 = function() end, function() return 30 end
    local nulo = setmetatable({}, { __index = function(_, k)
      if k == "getStringWidth" then return w30 end
      return noop
    end })
    env.on.paint(nulo); env.collectgarbage("collect")
    local m0 = env.collectgarbage("count")
    for _ = 1, 100 do env.on.paint(nulo) end
    local kb = (env.collectgarbage("count") - m0) / 100
    check(kb < 1.5, "on.paint con grafica casi no genera basura: " .. kb)
  end
  key("1"); H.nuevo()
end

-- ------------------------------------------------------ cierre de holgura
print("-- cierre de holgura: capitulos, opcion h y fotos")
do
  M.METODOS = todos
  key("1"); M.reiniciar(); U.set("kN-m"); R.unidades_cambiaron(); mock.set_cas("off"); H.nuevo()
  ED.hacer(function(m)
    for _, x in ipairs({ 0, 4, 8 }) do ED.agregar_nodo(m, x, 0) end
    for i = 1, 2 do ED.agregar_barra(m, i, i + 1, ED.PROPS_DEFECTO) end
    ED.set_apoyo_tipo(m, 1, "articulado")
    ED.set_apoyo_tipo(m, 3, "rodilloX")
    ED.agregar_carga_barra(m, 1, { t = "w", a = 0, b = 4, w1 = -10, w2 = -10, dir = "GY" })
    ED.agregar_carga_barra(m, 2, { t = "w", a = 0, b = 4, w1 = -10, w2 = -10, dir = "GY" })
    return true
  end)
  key("3"); eq(R.modo, "mem", "en Memoria"); eq(D.activo(), nil, "sin dialogos")
  check(M.fijar_metodo("holgura"), "Cierre de holgura disponible")
  mock.paint()
  local _, n = M.capitulo()
  eq(n, 7, "capitulos de holgura")
  for k = 1, n or 0 do
    M.ir_cap(k); recorrer("holgura cap " .. k)
    check(not mock.has_text("Error al componer"), "holgura cap " .. k)
    png(string.format("mem_39_holgura_cap%02d", k))
  end
  -- h numerica en mm; se guarda en m y no cambia al cambiar de unidades
  local function datos_txt() M.ir_cap(1); mock.paint(); return pantalla() end
  key("o"); check(shown("Holgura h"), "lista de opciones"); key("3")
  check(shown("Escribir (vale"), "menu de h")
  key("1"); check(D.activo() ~= nil and shown("Valor [mm]"), "campo en mm")
  for _, c in ipairs({ "2", "*", "3" }) do key(c) end
  key("enter"); check(D.activo() == nil, "acepta operaciones")
  check(datos_txt():find("h = 6 mm", 1, true), "h = 6 mm: " .. datos_txt())
  U.set("N-m"); R.unidades_cambiaron()
  check(datos_txt():find("h = 0.006 m", 1, true), "h igual en N-m: " .. datos_txt())
  U.set("kN-m"); R.unidades_cambiaron()
  key("o"); key("3"); key("1"); key("9"); key("9"); key("9"); key("enter")
  mock.paint(); eq(select(2, M.capitulo()), 3, "no cierra: 3 capitulos")
  M.ir_cap(3); recorrer("holgura no cierra")
  check(not mock.has_text("Error al componer"), "no cierra")
  key("1"); H.nuevo()
end

-- ------------------------------------------------------ esfuerzos en una seccion
print("-- esfuerzos en una seccion: capitulos y fotos")
do
  M.METODOS = todos
  key("1"); M.reiniciar(); U.set("kN-m"); R.unidades_cambiaron(); mock.set_cas("off"); H.nuevo()
  ED.hacer(function(m)
    ED.agregar_nodo(m, 0, 0); ED.agregar_nodo(m, 6, 0)
    ED.agregar_barra(m, 1, 2, ED.PROPS_DEFECTO)
    ED.set_apoyo_tipo(m, 1, "articulado")
    ED.set_apoyo_tipo(m, 2, "rodilloX")
    ED.agregar_carga_barra(m, 1, { t = "P", a = 2, p = -30, dir = "GY" })
    ED.agregar_carga_barra(m, 1, { t = "w", a = 1, b = 5, w1 = -8, w2 = -8, dir = "GY" })
    return true
  end)
  key("3"); eq(R.modo, "mem", "en Memoria"); eq(D.activo(), nil, "sin dialogos")
  check(M.fijar_metodo("seccion"), "Esfuerzos en una sección disponible")
  mock.paint()
  local _, n = M.capitulo()
  eq(n, 6, "capitulos de seccion")
  for k = 1, n or 0 do
    M.ir_cap(k); recorrer("seccion cap " .. k)
    check(not mock.has_text("Error al componer"), "seccion cap " .. k)
    png(string.format("mem_39_seccion_cap%02d", k))
  end
  key("o"); check(shown("x desde el nodo i"), "lista de opciones"); key("2")
  key("1"); check(D.activo() ~= nil and shown("Valor [m]"), "campo x")
  key("4"); key("enter"); check(D.activo() == nil, "x aceptada")
  M.ir_cap(1); mock.paint()
  check(pantalla():find("x = 4 m", 1, true), "x = 4 m: " .. pantalla())
  key("1"); H.nuevo()
end

-- ------------------------------------------------------ condicion de cortante
print("-- memoria de la condicion de cortante: capitulos y fotos")
do
  local C = require("casos_portico")
  local x = C.lateral(C.casos["2x2"], "nodos der")
  M.METODOS = todos
  key("1"); M.reiniciar(); U.set("kN-m"); R.unidades_cambiaron(); mock.set_cas("off"); H.nuevo()
  ED.hacer(function(m) m.nodos, m.barras = x.nodos, x.barras; return true end)
  key("3")
  check(M.fijar_metodo("cortante"), "Condición de cortante disponible")
  mock.paint()
  local _, n = M.capitulo()
  eq(n, 6, "capitulos de cortante")
  for k = 1, n or 0 do
    M.ir_cap(k); recorrer("2x2 cortante cap " .. k)
    check(not mock.has_text("Error al componer"), "2x2 cortante cap " .. k)
    png(string.format("mem_39_cortante_cap%02d", k))
  end
  check(not mock.has_text("No se pudo generar"), "2x2 cortante")
  key("1"); H.nuevo()
end

check(math.evalStr == nil, "mock limpio")
print(string.format("== test_memoria: %d comprobaciones, %d fallo(s)", checks, fails))
print("PNG en build/png/: " .. pngs)
os.exit(fails == 0 and 0 or 1)
