-- Recorre la interfaz con la calculadora simulada (build/app.lua). CAPTURAS=dir guarda pantallas en JSON.
local T = require("util")
local mock = dofile("tests/mock_nspire.lua")
mock.load_app("build/app.lua")
local dir = os.getenv("CAPTURAS")
local vistas = {}
local function cabe(n)                                       -- ningún texto fuera de la pantalla
  for _, t in ipairs(mock.screen_text()) do if t.y < 0 or t.y + 8 > mock.H then return T.ok(false, n .. ": fuera de la pantalla: " .. t.text) end end
end
local function foto(n) mock.paint(); vistas[n] = true; cabe(n); if dir then mock.dump_ops(dir .. "/" .. n .. ".json") end end
local function correr(n)
  local k = 0
  while mock.timer_running and k < 20000 do mock.tick(); k = k + 1 end
  mock.paint()
  if mock.has_text("Error interno") then for _, t in ipairs(mock.screen_text()) do print(t.text) end; T.ok(false, (n or "") .. ": error interno") end
  return T.ok(k < 20000, "el cálculo termina")
end
local function tecla(...) for _, k in ipairs({ ... }) do mock.key(k) end end
local function ve(s, msg) mock.paint(); return T.ok(mock.has_text(s), msg or ("se ve '" .. s .. "'")) end
local function escribir(s) for c in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do mock.key(c) end end
local function estado() return mock.save().m end
local MEN = { "Archivo", "Dibujar", "Definir", "Condic.", "Análisis", "Ver", "Herram." }
local function menu(k, nombre)
  mock.paint()
  local t
  for _, s in ipairs(mock.screen_text()) do if s.y < 3 and s.text == MEN[k] then t = s end end
  if not T.ok(t, "barra de menús para " .. nombre) then return end
  mock.click(t.x + 2, 5); mock.paint()
  local q
  for _, s in ipairs(mock.screen_text()) do if s.text == nombre and s.y >= 16 then q = s end end
  if T.ok(q, "menú " .. nombre) then mock.click(q.x + 2, q.y + 4) end
end
-- toca la opción de un diálogo por su texto (sin número)
local function opcion(s)
  mock.paint()
  local q
  for _, t in ipairs(mock.screen_text()) do if t.text:find(s, 1, true) then q = t end end
  if T.ok(q, "opción " .. s) then mock.click(q.x + 3, q.y + 4) end
end
local function ejemplo(i) menu(1, "Ejemplos..."); for _ = 1, i - 1 do tecla("down") end; tecla("enter"); mock.paint() end
local function texto(s, desde) mock.paint(); for _, t in ipairs(mock.screen_text()) do if t.text == s and t.y > (desde or 16) and t.y < 195 and t.x < 296 then return t end end end
local function cerca(a, b, tol, s) T.cerca(a, b, tol, s) end

-- ------------------------------------------------------------ dibujar a mano: tanque, tubo, nudo, bomba, descarga
foto("01_vacio"); ve("Dibuje un tubo")
tecla("k"); foto("02_tanques"); mock.key("1"); mock.click(60, 60)
T.ok(#estado().nudos == 1 and estado().nudos[1].t == "T" and estado().nudos[1].nom == "A", "tanque A")
tecla("enter"); foto("03_datos_tanque"); tecla("down"); escribir("50"); tecla("down"); escribir("46"); tecla("enter")
T.ok(estado().nudos[1].H == 50 and estado().nudos[1].z == 46, "nivel y fondo escritos")
tecla("b"); mock.click(60, 60); mock.move(170, 110); foto("04_tubo"); mock.click(170, 110); mock.click(250, 150); tecla("esc")
local m = estado()
T.ok(#m.nudos == 3 and #m.tramos == 2 and m.tramos[2].i == m.tramos[1].j, "dos tubos seguidos")
tecla("enter"); foto("05_datos_tubo"); tecla("down"); escribir("250"); tecla("down"); escribir("150"); tecla("enter")
m = estado(); T.ok(m.tramos[2].L == 250 and math.abs(m.tramos[2].D - 0.15) < 1e-12, "longitud y diámetro escritos")
tecla("d"); mock.click(250, 150); T.ok(estado().nudos[3].t == "D", "el extremo pasa a descarga")
tecla("enter", "down"); escribir("30"); tecla("enter")
tecla("esc", "r"); correr(); foto("06_resultado"); ve("Caudal (L/s)")
tecla("esc")
tecla("m"); mock.key("1"); mock.click(115, 86); foto("07_bomba_en_tubo")
m = estado(); T.ok(#m.tramos == 4 and m.tramos[4].t == "bomba", "bomba metida en el tubo")
local suma = 0; for _, t in ipairs(m.tramos) do if t.t == "tubo" then suma = suma + t.L end end
cerca(suma, 550, 1e-9, "la longitud total se conserva")
tecla("enter"); foto("08_bomba"); mock.key("1"); foto("09_puntos"); mock.key("1"); foto("10_punto"); tecla("esc")
tecla("u"); T.ok(#estado().tramos == 2, "deshacer"); tecla("y"); T.ok(#estado().tramos == 4, "rehacer")
tecla("r"); correr(); foto("11_con_bomba"); tecla("esc")
tecla("esc", "w"); mock.click(5, 20); mock.move(290, 190); foto("12_ventana"); mock.click(290, 190); mock.paint(); ve("nudo(s)")
tecla("backspace"); T.ok(#estado().nudos == 0, "borrar todo")

-- ------------------------------------------------------------ los diez ejemplos, todos los análisis
local NA = 10
for i = 1, NA do
  ejemplo(i); foto("ej" .. i .. "_a")
  tecla("r"); correr("ejemplo " .. i); foto("ej" .. i .. "_b")
  T.ok(mock.has_text("Caudal (L/s)"), "resultados del ejemplo " .. i)
  for _ = 1, 5 do tecla("tab"); mock.paint() end
  tecla("p"); mock.paint(); T.ok(mock.has_text("Presión"), "presión en nudos"); tecla("p")
  for _, a in ipairs({ "Procedimiento", "Gradiente (matrices)", "Hardy Cross", "Cornish (nudos)", "Tablas y avisos", "Perfil y líneas de energía", "Moody del sistema", "Presión mínima y cavitación" }) do
    menu(5, a); correr(a); foto("ej" .. i .. "_" .. a:sub(1, 5))
    for k = 1, 4 do tecla("tab", "down", "right", "right", "up"); mock.paint(); if i == 1 or i == 6 or i == 7 then foto("ej" .. i .. "_" .. a:sub(1, 5) .. k) end end
    tecla("esc")
    mock.paint(); if not mock.has_text("Análisis") then tecla("esc") end
    T.ok(mock.has_text("Archivo"), "vuelve al dibujo tras " .. a)
  end
  for n, o in ipairs(estado().nudos) do local t = texto(o.nom); if t then mock.click(t.x + 2, t.y + 1); mock.paint(); tecla("esc"); tecla("r"); correr() end end
end

-- detalle con clic sobre un tramo: bomba
ejemplo(6); tecla("r"); correr(); local t = texto("B1"); T.ok(t, "etiqueta de la bomba"); mock.click(t.x + 5, t.y + 26); foto("20_detalle_bomba"); tecla("tab"); foto("21_curva"); ve("operación"); tecla("esc", "esc")

-- ------------------------------------------------------------ definir
ejemplo(1)
local function sel(nom) tecla("esc", "esc", "esc"); for _ = 1, 40 do tecla("tab"); mock.paint(); for _, q in ipairs(mock.screen_text()) do if q.text:find(nom .. "  (ENTER", 1, true) then return true end end end; T.ok(false, "seleccionar " .. nom) end
sel("Tubo 1"); tecla("a"); foto("30_accesorios"); opcion("Agregar accesorio"); foto("31_lista_acc"); mock.key("5"); foto("32_acc"); tecla("enter"); T.ok(#estado().tramos[1].ac == 5, "accesorio agregado")
opcion("Agregar ensanche"); foto("33_ensanche"); tecla("enter"); T.ok(#estado().tramos[1].ac == 6, "ensanche agregado"); cerca(estado().tramos[1].ac[6].K, (1 - 0.36) ^ 2 / 0.6 ^ 4, 1e-9, "K de Borda")
opcion("Agregar longitud"); tecla("enter"); cerca(estado().tramos[1].ac[7].K, 0.02 * 5 / 0.25, 1e-9, "K de la longitud equivalente"); tecla("down", "down", "down", "enter"); T.ok(estado().tramos[1].K == 0, "sin accesorios")
menu(3, "Vértices del perfil..."); mock.key("1"); foto("34_vertice"); escribir("400"); tecla("down"); escribir("112"); tecla("enter", "esc"); T.ok(#estado().tramos[1].v == 1 and estado().tramos[1].v[1][2] == 112, "vértice")
menu(3, "Invertir sentido"); T.ok(estado().tramos[1].i == 2 and estado().tramos[1].v[1][1] == 450, "sentido invertido")
menu(3, "Abrir o cerrar tramo"); T.ok(estado().tramos[1].cer, "cerrado"); menu(3, "Abrir o cerrar tramo"); T.ok(not estado().tramos[1].cer, "abierto")
tecla("o"); foto("35_opciones"); tecla("right", "enter"); T.ok(estado().op.ley == 2, "Swamee-Jain")
sel("Tanque B"); menu(3, "Cambiar tipo de nudo..."); foto("36_tipo"); mock.key("3"); T.ok(estado().nudos[2].t == "P", "presurizado"); tecla("enter"); foto("37_presurizado"); tecla("esc")
menu(3, "Cambiar tipo de nudo..."); mock.key("1"); T.ok(estado().nudos[2].t == "N" and estado().nudos[2].nom == "1", "pasa a nudo 1")

-- ------------------------------------------------------------ incógnita y condición: D para Q = 100 L/s
ejemplo(1); sel("Tubo 1"); tecla("i"); foto("40_incognita"); mock.key("1"); tecla("c"); foto("41_condicion"); mock.key("1"); escribir("100"); foto("42_valor"); tecla("enter")
foto("43_marcado"); T.ok(#estado().inc == 1 and estado().cond[1].v == 0.1, "incógnita y condición"); ve("D?")
tecla("r"); correr(); foto("44_hallado"); ve("Diámetro de Tubo 1")
tecla("t"); foto("45_tabla_inc"); ve("Valores hallados"); tecla("esc", "x"); tecla("tab"); foto("46_proc_inc"); tecla("esc", "esc")
tecla("z"); foto("47_lista"); mock.key("2"); mock.key("2"); escribir("120"); tecla("enter"); T.ok(math.abs(estado().cond[1].v - 0.12) < 1e-12, "condición cambiada")
tecla("r"); correr(); menu(4, "Pasar lo hallado a datos"); T.ok(#estado().inc == 0 and estado().tramos[1].D > 0.25, "lo hallado queda como dato")
tecla("r"); correr(); tecla("t"); mock.paint(); tecla("esc", "esc")
-- error: incógnita sin condición
ejemplo(1); sel("Tanque A"); tecla("i"); mock.key("1"); tecla("r"); correr(); foto("48_error"); ve("No se calculó"); tecla("esc")

-- ------------------------------------------------------------ restricciones, diseño, escenarios, barrido
ejemplo(4); menu(4, "Restricción..."); foto("50_restriccion"); mock.key("1"); foto("51_presion"); tecla("enter")
T.ok(#estado().res == 1, "restricción"); menu(4, "Diámetros comerciales..."); foto("52_comerciales"); mock.key("2"); foto("53_comercial"); tecla("esc")
menu(4, "Diseñar con comerciales"); correr(); foto("54_diseno"); ve("Costo de tubería"); tecla("enter"); T.ok(estado().tramos[1].D ~= 0.4, "diámetros aplicados")
tecla("r"); correr(); tecla("t"); foto("55_tablas"); tecla("tab", "tab"); foto("56_restricciones"); tecla("esc", "esc")
menu(4, "Escenarios..."); tecla("enter"); tecla("enter"); T.ok(#estado().esc == 1, "escenario guardado")
tecla("u"); T.ok(#estado().esc == 0, "deshacer el escenario"); tecla("y")
sel("Tubo 1"); tecla("enter", "down", "down"); escribir("200"); tecla("enter")
menu(4, "Escenarios..."); foto("57_escenarios"); mock.key("3"); correr(); foto("58_comparar"); ve("Actual"); ve("Escenario 1"); tecla("tab", "tab"); mock.paint(); tecla("esc")
menu(4, "Escenarios..."); mock.key("1"); T.ok(math.abs(estado().tramos[1].D - 0.2) > 1e-9 and #estado().esc == 1, "abre el escenario")
sel("Tubo 1"); menu(4, "Barrido de un dato..."); foto("59_barrido"); mock.key("1"); foto("60_barrido_form"); tecla("enter"); correr(); tecla("right", "right"); foto("61_barrido_graf"); tecla("tab"); foto("62_barrido_tabla"); tecla("esc")

-- ------------------------------------------------------------ biblioteca, unidades, tema, guardar y restaurar
menu(1, "Guardar en biblioteca..."); foto("70_guardar"); tecla("enter", "enter"); T.ok(#mock.save().bib == 1, "biblioteca")
menu(1, "Nuevo"); T.ok(#estado().nudos == 0, "nuevo"); tecla("esc"); menu(1, "Abrir de biblioteca..."); mock.key("1"); T.ok(#estado().nudos == 7, "abierto de la biblioteca")
menu(1, "Guía rápida"); foto("71_guia"); tecla("esc"); menu(1, "Acerca de"); foto("72_acerca"); tecla("esc")
for u = 1, 4 do
  menu(6, "Unidades..."); if u == 1 then foto("73_unidades") end; mock.key(tostring(u)); ejemplo(9); foto("74_u" .. u)
  tecla("r"); correr(); foto("75_u" .. u); tecla("t"); foto("76_u" .. u); tecla("tab"); foto("77_u" .. u); tecla("esc", "l"); foto("78_u" .. u); tecla("esc", "x"); foto("79_u" .. u); tecla("esc", "esc")
end
menu(6, "Unidades..."); mock.key("5"); foto("80_combinar"); tecla("right", "enter"); T.ok(table.concat(mock.save().cfg.u, "-") ~= "5-2-4-5-3", "unidades combinadas")
menu(6, "Unidades..."); mock.key("1")
menu(6, "Tema claro / oscuro"); foto("81_oscuro"); tecla("r"); correr(); foto("82_oscuro_res"); tecla("l"); foto("83_oscuro_perfil"); tecla("esc", "esc")
menu(6, "Tema claro / oscuro"); menu(6, "Datos en el dibujo sí / no"); foto("84_sin_datos"); menu(6, "Datos en el dibujo sí / no")
local g = mock.save(); g.cfg.osc = true; mock.load_app("build/app.lua"); mock.restore(g); foto("85_restaurado")
T.ok(#estado().nudos == 5 and #mock.save().bib == 1 and mock.save().cfg.osc, "documento restaurado")
mock.restore({}); mock.restore({ m = 3, cfg = 2 }); mock.paint(); T.ok(true)
g.cfg.osc = false; mock.restore(g)

-- ------------------------------------------------------------ herramientas: los 16 módulos en 4 sistemas de unidades
local FAM = { 4, 2, 2, 2, 4, 2 }
for u = 1, 4 do
  menu(6, "Unidades..."); mock.key(tostring(u))
  tecla("j"); if u == 1 then foto("90_modulos") end
  for f = 1, #FAM do for q = 1, FAM[f] do
    mock.key(tostring(f)); for _ = 1, q - 1 do tecla("down") end; tecla("enter"); mock.paint()
    T.ok(mock.has_text("Calcular"), "abre el módulo " .. f .. "." .. q)
    local n = "m" .. f .. q .. (u > 1 and "_u" .. u or "")
    foto(n .. "_a"); tecla("r"); correr(n); foto(n .. "_b"); T.ok(mock.has_text("RESUELTO"), "resuelve " .. n)
    tecla("m"); foto(n .. "_c"); tecla("down", "down"); mock.paint()
    tecla("g"); foto(n .. "_d"); for v = 1, 3 do tecla("down", "right"); foto(n .. "_d" .. v) end
    tecla("esc", "esc", "esc"); mock.paint(); if mock.has_text("RESUELTO") then tecla("esc") end
    if not mock.has_text("Herramientas") then T.ok(false, "vuelve a la lista desde " .. n); foto("fallo") end
  end end
  for _ = 1, 3 do mock.paint(); if not mock.has_text("Archivo") then tecla("esc") end end
  ve("Archivo")
end
menu(6, "Unidades..."); mock.key("1")
menu(7, "Canales..."); foto("91_canales"); mock.key("2"); mock.paint(); T.ok(mock.has_text("CA2"), "módulo desde el menú")
g = mock.save(); mock.load_app("build/app.lua"); mock.restore(g); mock.paint(); T.ok(mock.has_text("CA2"), "vuelve al módulo abierto")
tecla("s"); foto("92_guardar_caso"); tecla("enter", "enter", "o"); foto("93_casos"); tecla("esc")
T.fin("test_ui")
