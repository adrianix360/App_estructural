-- Recorre la interfaz con la calculadora simulada (build/app.lua). CAPTURAS=dir guarda pantallas en JSON.
local T = require("util")
local mock = dofile("tests/mock_nspire.lua")
local env = mock.load_app("build/app.lua")
local dir = os.getenv("CAPTURAS")
local function foto(n) mock.paint(); if dir then mock.dump_ops(dir .. "/" .. n .. ".json") end end
local function correr() local k = 0; while mock.timer_running and k < 3000 do mock.tick(); k = k + 1 end return k end
local function tecla(...) for _, k in ipairs({ ... }) do mock.key(k) end end
local function ve(s, msg) mock.paint(); T.ok(mock.has_text(s), msg or ("se ve '" .. s .. "'")) end
local function escribir(s) for c in s:gmatch(".") do mock.key(c) end end
-- menu k (1..6), opcion i, con el raton
local function menu(k, nombre)
  mock.paint()
  local _, t = mock.has_text(({ "Archivo", "Modelo", "Asignar", "Ver", "Análisis", "Result." })[k])
  mock.click(t.x + 2, 5); mock.paint()
  local hay, q
  for _, s in ipairs(mock.screen_text()) do if s.text == nombre and s.y >= 16 then hay, q = true, s end end
  T.ok(hay, "menú " .. nombre)
  if hay then mock.click(q.x + 2, q.y + 4) end
end
local function plantilla(i) menu(1, "Plantillas..."); mock.key(tostring(i)); mock.key("enter") end
local function estado() return mock.save().m end

foto("00_inicio")
-- dibujar a mano un portico en elevacion
menu(1, "Nuevo..."); mock.key("1"); foto("01_nuevo")
T.ok(#estado().nudos == 0, "modelo nuevo")
menu(4, "Elevación XZ"); tecla("b"); mock.paint()
local function punto(txt) for _, s in ipairs(mock.screen_text()) do if s.text == txt then return s end end end
local a, b, z0, z1 = punto("A"), punto("B"), punto("Base"), punto("P1")
local xa, xb, y0, y1 = a.x + 3, b.x + 3, z0.y + 5, z1.y + 5
mock.click(xa, y0); mock.click(xa, y1); mock.click(xb, y1); mock.click(xb, y0); tecla("esc")
T.ok(#estado().nudos == 4 and #estado().barras == 3, "pórtico dibujado: " .. #estado().nudos .. " nudos")
T.ok(estado().barras[1].s == 2 and estado().barras[2].s == 1, "columna y viga con su sección")
mock.move(xa, y0); foto("02_dibujo")
tecla("esc", "s"); menu(3, "Seleccionar por tipo..."); mock.key("6"); tecla("p"); mock.key("1")
T.ok(estado().nudos[1].ap[4] == 1, "empotrado")
tecla("esc", "w"); mock.key("4"); tecla("c"); mock.key("1"); tecla("down", "down"); escribir("25"); tecla("enter")
T.ok(#estado().cb == 1 and estado().cb[1].w1 == 25, "carga en la viga")
foto("03_cargado")
tecla("m"); correr(); foto("04_M"); ve("Momento M3 - CP")
tecla("u"); tecla("esc"); T.ok(true, "u")
-- plantillas: todas calculan, con todas las vistas
local N = { "edificio", "portico", "armadura", "parrilla", "muro", "nave", "torre" }
T.ok(not estado().barras[1].cer, "B dibuja marco")
for i, n in ipairs(N) do
  plantilla(i); foto("1" .. i .. "_" .. n)
  tecla("r"); correr(); ve("Deformada"); foto("1" .. i .. "_" .. n .. "_def")
  for _, k in ipairs({ "n", "v", "m", "t", "f" }) do tecla(k); correr(); mock.paint() end
  tecla("tab"); correr(); tecla("tab"); correr(); mock.paint()
  tecla("m"); correr(); foto("1" .. i .. "_" .. n .. "_M")
  tecla("o"); correr(); ve("Modo 1"); foto("1" .. i .. "_" .. n .. "_modo")
  tecla(" "); T.ok(mock.timer_running, "animación"); for _ = 1, 5 do mock.tick(); mock.paint() end; tecla(" ")
  if n ~= "parrilla" then tecla("z"); correr(); ve("Sismo X"); tecla("m"); correr(); mock.paint(); tecla("v"); correr(); mock.paint() end
  tecla("esc", "x"); mock.paint(); tecla("x")
end
plantilla(5); tecla("l"); mock.key("6"); correr(); foto("20_muro_M22"); ve("M22")
tecla("l"); mock.key("1"); correr(); foto("21_muro_u")
plantilla(3); tecla("r"); correr(); tecla("n"); correr(); foto("22_armadura_N")
plantilla(2); menu(6, "Tablas..."); correr(); foto("23_tablas"); tecla("tab", "tab"); foto("24_tablas_b"); tecla("esc")
menu(6, "Procedimiento..."); mock.key("1"); correr()
for i = 1, 7 do mock.key(tostring(i)); foto("25_proc" .. i) end
tecla("down", "right", "up", "left", "esc")
plantilla(1); tecla("x"); foto("30_extruido"); tecla("x")
for _, v in ipairs({ "Planta", "Elevación XZ", "Elevación YZ", "Vista 3D" }) do menu(4, v); foto("31_" .. v:gsub("%W", "")) end
menu(6, "Pisos: derivas, V..."); correr(); foto("32_derivas"); tecla("tab", "tab"); foto("33_cortantes"); tecla("tab"); foto("34_modos"); tecla("esc")
menu(5, "Sismo estático..."); tecla("enter"); correr(); foto("35_estatico"); tecla("enter"); correr(); foto("36_estatico_def"); tecla("esc")
menu(5, "Rigidez lateral"); correr(); foto("37_lateral"); for _ = 1, 3 do tecla("tab"); mock.paint() end; foto("38_lateral4"); tecla("esc")
menu(5, "Tiempo-historia..."); mock.key("1"); tecla("enter", "enter"); correr(); foto("39_th")
for _ = 1, 4 do tecla("tab"); mock.paint() end; foto("40_th_max"); tecla("tab"); mock.paint()
tecla("enter"); mock.key("4"); for _ = 1, 10 do mock.tick(); mock.paint() end; foto("41_th_anim"); ve("t ="); tecla("esc", "esc")
menu(6, "Procedimiento..."); mock.key("3"); correr(); for i = 1, 6 do mock.key(tostring(i)); foto("42_sismo" .. i) end; tecla("esc")
menu(5, "Vibraciones (1 GDL)..."); tecla("enter"); foto("43_gdl"); for _ = 1, 5 do tecla("tab"); mock.paint() end; foto("44_gdl_proc"); tecla("esc")
menu(5, "Edificio de corte..."); tecla("enter", "enter"); foto("45_corte"); tecla("tab"); foto("46_corte_modos"); tecla("esc")
menu(5, "Espectro y norma..."); foto("47_norma"); mock.key("1"); foto("47b_costa_rica"); tecla("enter"); T.ok(estado().sis.norma == "CSCR", "norma Costa Rica")
menu(5, "Espectro y norma..."); mock.key("4"); foto("48_espectro"); tecla("tab"); mock.paint(); tecla("esc")
menu(5, "P-Delta..."); foto("49_pdelta"); tecla("down", "down", "right", "enter"); tecla("r"); correr(); foto("50_pdelta"); T.ok(estado().pd.on, "P-Delta activo"); tecla("esc")
-- losa dividida, copiar, dividir, borrar, deshacer
local n0 = #estado().nudos
tecla("w"); mock.key("1"); menu(3, "Borrar"); T.ok(#estado().nudos == 0, "borrar todo"); tecla("u"); T.ok(#estado().nudos == n0, "deshacer")
tecla("w"); mock.key("1"); menu(3, "Copiar..."); tecla("down", "down"); escribir("9.5"); tecla("enter"); T.ok(#estado().nudos == n0 + 27, "copiar hacia arriba: " .. #estado().nudos); tecla("u")
menu(4, "Elevación XZ"); tecla("a"); mock.paint()
do local p, q, z, w = punto("A"), punto("B"), punto("Base"), punto("P1"); mock.click(math.floor((p.x + q.x) / 2), math.floor((z.y + w.y) / 2 + 5)) end
local l = estado().laminas; T.ok(not l[#l].mem, "muro con un clic"); foto("51_muro_clic")
tecla("s", "w"); mock.key("9"); menu(3, "Dividir..."); tecla("enter"); T.ok(#estado().laminas == #l + 15, "muro dividido"); tecla("r"); correr(); ve("Deformada"); foto("52_muro_dividido")
-- definiciones
for _, d in ipairs({ "Ejes y pisos...", "Materiales...", "Secciones...", "Espesores...", "Casos de carga...", "Combinaciones...", "Masa sísmica..." }) do menu(2, d); foto("60_" .. d:gsub("%W", "")); tecla("esc") end
menu(2, "Secciones..."); mock.key("3"); mock.key("3"); foto("61_I"); tecla("enter"); T.ok(estado().secs[3].forma == "I", "sección I nueva")
menu(2, "Ejes y pisos..."); escribir("3x4 15"); tecla("enter"); T.ok(#estado().ejes.x == 5 and estado().ejes.x[5] == 15, "ejes 3x4 15")
menu(2, "Secciones..."); mock.key("1"); mock.key("3"); ve("No se borró"); tecla("enter")
-- error claro si falta apoyo
menu(1, "Nuevo..."); mock.key("2"); tecla("b"); mock.paint()
do local p, q, z = punto("A"), punto("B"), punto("Base"); mock.click(p.x + 3, z.y + 5); mock.click(q.x + 3, z.y + 5) end
tecla("r"); correr(); ve("No se calculó"); foto("62_error"); tecla("enter")
-- guardar, restaurar, unidades y tema
plantilla(1); menu(1, "Guardar como..."); tecla("enter"); local s = mock.save()
T.ok(#s.bib == 1, "biblioteca")
menu(1, "Unidades..."); mock.key("2"); menu(1, "Tema claro / oscuro"); tecla("m"); correr(); foto("70_oscuro"); T.ok(mock.save().cfg.u == "tf-m", "tf-m")
env = mock.load_app("build/app.lua"); mock.restore(s); mock.paint(); T.ok(#estado().nudos == #s.m.nudos, "restaurado")
menu(1, "Guía rápida"); foto("71_guia"); tecla("esc"); menu(1, "Acerca de"); foto("72_acerca"); tecla("esc")
-- clic en una barra con resultados
plantilla(2); tecla("m"); correr(); mock.paint()
do local p, q, w = punto("A"), punto("B"), punto("P1"); mock.click(math.floor((p.x + q.x) / 2), w.y + 5) end
foto("73_barra"); ve("Barra")
T.fin("test_ui")
