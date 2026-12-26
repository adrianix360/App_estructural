-- Recorre la interfaz con la calculadora simulada (build/app.lua). CAPTURAS=dir guarda pantallas en JSON.
local T = require("util")
local mock = dofile("tests/mock_nspire.lua")
mock.load_app("build/app.lua")
local dir = os.getenv("CAPTURAS")
local function foto(n) mock.paint(); if dir then mock.dump_ops(dir .. "/" .. n .. ".json") end end
local function correr() local k = 0; while mock.timer_running and k < 5000 do mock.tick(); k = k + 1 end; T.ok(k < 5000, "el cálculo termina") end
local function tecla(...) for _, k in ipairs({ ... }) do mock.key(k) end end
local function ve(s, msg) mock.paint(); return T.ok(mock.has_text(s), msg or ("se ve '" .. s .. "'")) end
local function escribir(s) for c in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do mock.key(c) end end
local function estado() return mock.save().m end
local function menu(k, nombre)
  mock.paint()
  local t
  for _, s in ipairs(mock.screen_text()) do if s.y < 3 and s.text == ({ "Archivo", "Definir", "Dibujar", "Asignar", "Analizar", "Mostrar" })[k] then t = s end end
  if not T.ok(t, "barra de menús para " .. nombre) then return end
  mock.click(t.x + 2, 5); mock.paint()
  local q
  for _, s in ipairs(mock.screen_text()) do if s.text == nombre and s.y >= 16 then q = s end end
  if T.ok(q, "menú " .. nombre) then mock.click(q.x + 2, q.y + 4) end
end
local function plantilla(i) menu(1, "Plantillas y ejemplos..."); mock.key(tostring(i)); if i < 7 then mock.key("enter") end; mock.paint() end
local function eje(s) for _, t in ipairs(mock.screen_text()) do if t.text == s and (s:match("%a") and t.y < 60 or s:match("%d") and t.x < 75) and t.y > 16 then return t end end; T.ok(false, "eje " .. s); return { x = 0, y = 0 } end
local function px(s) return eje(s).x + 2 end
local function py(s) return eje(s).y + 5 end

foto("00_inicio")
-- dibujar a mano un portico
menu(1, "Nuevo"); foto("01_nuevo")
T.ok(#estado().nudos == 0, "modelo nuevo")
local xa, xb, y1, y2 = px("A"), px("B"), py("1"), py("2")
mock.click(xa, y1); mock.move(xa, y2); foto("02_dibujando"); mock.click(xa, y2); mock.click(xb, y2); mock.click(xb, y1); tecla("esc", "esc")
local m = estado()
T.ok(#m.nudos == 4 and #m.barras == 3, "pórtico dibujado: " .. #m.nudos .. " nudos, " .. #m.barras .. " barras")
T.ok(m.barras[1].s == 2 and m.barras[2].s == 1, "sección de columna y de viga")
menu(3, "Seleccionar por tipo..."); mock.key("7"); T.ok(true)
tecla("p"); foto("03_apoyos"); mock.key("1"); T.ok(estado().nudos[1].ap[3] == 1, "empotrado")
tecla("p"); mock.key("9"); T.ok(not estado().nudos[1].ap, "quitar apoyo")
tecla("esc", "e"); mock.paint()
xa, xb, y1, y2 = px("A"), px("B"), py("1"), py("2")
mock.click(xa, y1); mock.click(xb, y1); tecla("p"); mock.key("1"); tecla("esc")
T.ok(estado().nudos[1].ap and estado().nudos[4].ap and not estado().nudos[2].ap, "apoyo con clic en los nudos")
mock.click(math.floor((xa + xb) / 2), y2); foto("04_sel"); ve("Barra 2")
tecla("c"); foto("05_carga_menu"); mock.key("1"); tecla("down"); escribir("25"); foto("06_carga"); tecla("enter")
m = estado(); T.ok(#m.cb == 1 and m.cb[1].w1 == 25 and m.cb[1].b == 2, "carga uniforme en la viga")
foto("07_cargado")
tecla("m"); correr(); foto("08_M"); ve("Momento M")
-- teorico: portico empotrado simetrico con rigideces conocidas -> comparado en test_nucleo; aqui solo que se vea
mock.click(math.floor((xa + xb) / 2), y2); foto("09_detalle"); ve("Barra 2")
for i = 1, 3 do tecla("tab"); foto("09_detalle" .. i) end; tecla("esc"); mock.click(xa, y1); foto("10_nudo"); ve("Nudo 1"); tecla("esc", "esc")
-- cargas de todos los tipos
tecla("esc"); mock.click(math.floor((xa + xb) / 2), y2)
tecla("tab"); ve("CT")
local n0 = #estado().cb
tecla("c"); mock.key("2"); foto("11_trapecio"); tecla("enter")
tecla("c"); mock.key("3"); tecla("enter"); tecla("c"); mock.key("4"); tecla("enter")
for i = 1, 6 do tecla("c"); mock.key("5"); mock.key(tostring(i)); if i == 6 then foto("12_funcion") end; tecla("enter") end
tecla("c"); mock.key("6"); tecla("enter"); tecla("c"); mock.key("7"); tecla("enter")
T.ok(#estado().cb == n0 + 11, "11 cargas nuevas: " .. #estado().cb - n0)
foto("13_cargas"); tecla("m"); correr(); mock.paint(); tecla("esc")
tecla("c"); mock.key("8"); T.ok(#estado().cb == n0, "quitar cargas del caso"); tecla("u"); T.ok(#estado().cb == n0 + 11, "deshacer"); tecla("y"); T.ok(#estado().cb == n0, "rehacer")
-- carga en nudo, resorte, asentamiento, rotula
tecla("esc"); mock.click(xa, y2); tecla("c"); mock.key("1"); tecla("down"); escribir("30"); tecla("enter"); T.ok(estado().cn[1].f[1] == 30 and estado().cn[1].c == 2, "carga en nudo")
tecla("c"); mock.key("2"); foto("14_P_angulo"); tecla("enter"); T.ok(math.abs(estado().cn[1].f[1] - 30) < 1e-9, "P y ángulo conserva la carga")
menu(4, "Resorte a tierra..."); escribir("5000"); tecla("enter"); T.ok(estado().nudos[2].kr[1] == 5000, "resorte")
menu(4, "Rótula en el nudo..."); mock.key("2"); T.ok(estado().barras[2].li[3] == 0, "nudo articulado"); menu(4, "Rótula en el nudo..."); mock.key("3"); foto("15_salvo"); mock.key("2")
tecla("esc"); mock.click(xb, y1); menu(4, "Asentamiento..."); tecla("down", "down"); escribir("-10"); tecla("enter"); T.ok(#estado().as == 1 and math.abs(estado().as[1].d[2] + 0.01) < 1e-9, "asentamiento 10 mm")
tecla("p"); mock.key("8"); escribir("30"); tecla("enter"); T.ok(estado().nudos[4].ang == 30, "apoyo inclinado")
mock.click(xa, y1); menu(4, "Resorte entre 2 nudos..."); tecla("enter"); T.ok(#estado().res == 1, "resorte entre nudos")
foto("16_asignado"); tecla("f"); correr(); foto("17_reacciones"); tecla("esc", "esc")
-- barras: extremos, brazos, seccion, dividir, copiar
mock.click(math.floor((xa + xb) / 2), y2); tecla("l"); foto("18_extremos"); tecla("down", "right", "right"); tecla("enter"); foto("18_rigidez"); escribir("8000"); tecla("enter")
T.ok(estado().barras[2].li[3] == 8000, "extremo semirrígido")
menu(4, "Brazos rígidos, EA ∞..."); escribir("0.2"); tecla("enter"); T.ok(estado().barras[2].bi == 0.2, "brazo rígido")
tecla("q"); mock.key("2"); T.ok(estado().barras[2].s == 2, "asignar sección")
menu(3, "Dividir barras..."); tecla("enter"); T.ok(#estado().barras == 4, "dividir")
tecla("m"); correr(); ve("Momento M"); foto("19_varios"); tecla("esc")
menu(3, "Seleccionar por tipo..."); mock.key("1"); menu(3, "Copiar..."); escribir("5"); foto("20_copiar"); tecla("enter"); T.ok(#estado().barras == 7, "copiar: " .. #estado().barras)
tecla("u"); tecla("w"); mock.click(xa - 12, y2 - 12); mock.move(xb + 12, y2 + 12); foto("21_ventana"); mock.click(xb + 12, y2 + 12); foto("22_ventana2")
tecla("delete"); T.ok(#estado().barras == 0, "borrar"); tecla("u")
menu(3, "Coordenadas exactas..."); escribir("2.5"); tecla("down"); escribir("7"); tecla("enter"); m = estado(); T.ok(m.nudos[#m.nudos].y == 7, "nudo exacto")
-- error claro
tecla("m"); correr(); mock.paint(); tecla("enter", "esc", "esc"); menu(1, "Nuevo"); tecla("m"); ve("Dibuje primero")
mock.click(xa, y1); mock.click(xb, y1); tecla("m"); correr(); ve("No se calculó"); foto("23_error"); tecla("enter")
-- plantillas: todas calculan, con todas las vistas
for i, n in ipairs({ "portico", "viga", "armadura", "nave", "puente", "mixto", "ejercicio" }) do
  if i < 7 then menu(1, "Plantillas y ejemplos..."); mock.key(tostring(i)); foto("30_" .. n .. "_a"); tecla("enter") else plantilla(7) end
  foto("30_" .. n .. "_b")
  for _, k in ipairs({ "d", "n", "v", "m", "f" }) do tecla(k); correr(); foto("30_" .. n .. "_" .. k) end
  T.ok(not mock.has_text("No se calculó"), n .. " calcula")
  tecla("tab", "tab"); foto("30_" .. n .. "_f_comb")
  tecla("d", " "); T.ok(mock.timer_running, "animación"); for _ = 1, 5 do mock.tick(); mock.paint() end; tecla(" ")
  tecla("t"); for t = 1, 4 do foto("31_" .. n .. "_t" .. t); tecla("tab") end; tecla("esc")
  tecla("g"); correr()
  for t = 1, 16 do foto("32_" .. n .. "_g" .. t); if t % 4 == 0 then tecla("down", "right", "up", "left") end; tecla("tab") end
  tecla("i"); mock.paint(); tecla("esc", "esc", "esc")
end
-- opciones y P-Delta
plantilla(1); menu(5, "Opciones..."); tecla("right", "down", "right"); foto("40_opciones"); tecla("enter"); T.ok(estado().op.cort and not estado().op.sap, "opciones")
tecla("m"); correr(); foto("41_libro"); tecla("esc")
menu(5, "P-Delta y carga crítica..."); foto("42_pdelta"); tecla("right", "down", "down", "down", "right"); tecla("enter"); correr(); foto("43_critica"); ve("λ"); tecla("esc")
T.ok(estado().op.pd.on, "P-Delta activo"); tecla("m"); correr(); foto("44_pdelta_M"); tecla("g"); correr(); for t = 1, 16 do mock.paint(); tecla("tab") end; tecla("esc", "esc")
-- influencia y carga movil
plantilla(5); tecla("i"); correr(); foto("50_li_form"); tecla("enter"); correr(); foto("51_li"); ve("η"); tecla("right", "right", "left"); mock.paint(); tecla("enter"); foto("52_li_tabla"); tecla("esc")
tecla("o"); foto("53_movil_form"); tecla("enter"); correr(); foto("54_movil"); ve("Σ P"); tecla("right"); mock.paint(); tecla("enter"); foto("55_desglose"); ve("Total"); tecla("esc")
tecla("i"); tecla("left"); mock.paint(); tecla("enter"); correr(); mock.paint(); tecla("esc")
menu(5, "Envolvente móvil..."); foto("56_env_form"); tecla("enter"); correr(); foto("57_env_movil"); tecla("enter"); foto("58_env_tabla"); tecla("esc", "esc")
plantilla(1); menu(5, "Envolvente de comb...."); tecla("enter"); correr(); foto("59_env_comb"); tecla("enter"); foto("60_env_comb_tabla"); tecla("esc", "esc")
-- definiciones
for i, d in ipairs({ "Ejes y rejilla...", "Materiales...", "Secciones...", "Casos de carga...", "Combinaciones...", "Generar combinaciones...", "Trenes de carga..." }) do menu(2, d); foto("70_def" .. i); tecla("esc") end
menu(2, "Ejes y rejilla..."); escribir("3x4 5"); tecla("enter"); T.ok(#estado().ejes.x == 5 and estado().ejes.x[5] == 17, "ejes 3x4 5")
menu(2, "Secciones..."); mock.key("4"); mock.key("4"); foto("71_seccion"); tecla("enter"); T.ok(#estado().secs == 4, "sección nueva")
menu(2, "Secciones..."); mock.key("1"); mock.key("3"); ve("No se borró"); tecla("enter")
menu(2, "Materiales..."); mock.key("3"); mock.key("1"); tecla("enter"); T.ok(math.abs(estado().mats[3].E / 24.63e6 - 1) < 1e-3, "concreto 280")
menu(2, "Casos de carga..."); mock.key("3"); escribir("CS"); tecla("down", "right", "right", "right", "right"); foto("72_caso"); tecla("enter"); T.ok(estado().casos[3].tipo == "CS", "caso de sismo: " .. tostring(estado().casos[3].tipo))
menu(2, "Generar combinaciones..."); tecla("enter"); T.ok(#estado().combos == 6, "6 combinaciones de Costa Rica: " .. #estado().combos)
menu(2, "Combinaciones..."); mock.key("3"); mock.key("1"); foto("73_combo"); tecla("enter")
menu(2, "Trenes de carga..."); mock.key("2"); mock.key("1"); foto("74_tren"); tecla("enter")
menu(2, "Casos de carga..."); mock.key("3"); mock.key("3"); T.ok(#estado().casos == 2 and #estado().combos[1].f == 2, "borrar caso")
-- vistas
for _, d in ipairs({ "Números", "Nombres de sección", "Cargas", "Ejes y cotas", "Valores", "Encuadrar" }) do menu(6, d); foto("75_" .. d:gsub("%W", "")) end
tecla("m"); correr(); foto("76_limpio"); tecla("*", "*", "/"); mock.paint(); tecla("+", "+", "-", "left", "up"); foto("77_zoom"); tecla("esc")
menu(6, "Cargas"); menu(6, "Ejes y cotas"); menu(6, "Valores"); menu(6, "Nombres de sección")
-- barra lateral y raton
plantilla(1); for i = 0, 5 do mock.click(308, 26 + 19 * i); correr(); mock.paint(); tecla("esc", "esc", "esc") end
for i = 0, 2 do mock.click(308, 162 + 19 * i); mock.paint() end
-- guardar, restaurar, unidades y tema
menu(1, "Guardar como..."); tecla("enter"); local s = mock.save(); T.ok(#s.bib == 1, "biblioteca")
for i = 1, 7 do menu(1, "Unidades..."); mock.key(tostring(i)); tecla("m"); correr(); foto("80_u" .. i); tecla("t"); mock.paint(); tecla("esc", "g"); correr(); tecla("tab", "tab", "tab"); foto("81_u" .. i); tecla("esc", "esc") end
menu(1, "Unidades..."); mock.key("8"); mock.key("2"); menu(1, "Tema claro / oscuro"); tecla("m"); correr(); foto("82_oscuro"); T.ok(mock.save().cfg.osc, "tema oscuro")
tecla("t"); foto("83_oscuro_tabla"); tecla("esc")
mock.load_app("build/app.lua"); mock.restore(s); mock.paint(); T.ok(#estado().nudos == #s.m.nudos, "restaurado")
menu(1, "Abrir..."); mock.key("1"); T.ok(#estado().barras == #s.m.barras, "abrir guardado")
menu(1, "Guía rápida"); foto("84_guia"); tecla("esc"); menu(1, "Acerca de"); foto("85_acerca"); tecla("esc")
T.fin("test_ui")
