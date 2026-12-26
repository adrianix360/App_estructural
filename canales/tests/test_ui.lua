-- Recorre la interfaz con la calculadora simulada (build/app.lua). CAPTURAS=dir guarda pantallas en JSON.
local T = require("util")
local mock = dofile("tests/mock_nspire.lua")
mock.load_app("build/app.lua")
local X = require("core.modulos")
local dir = os.getenv("CAPTURAS")
local function foto(n) mock.paint(); if dir then mock.dump_ops(dir .. "/" .. n .. ".json") end end
local function correr() local k = 0; while mock.timer_running and k < 20000 do mock.tick(); k = k + 1 end; T.ok(k < 20000, "el cálculo termina") end
local function tecla(...) for _, k in ipairs({ ... }) do mock.key(k) end end
local function escribir(s) for c in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do mock.key(c) end end
local function ve(s, msg) mock.paint(); return T.ok(mock.has_text(s), msg or ("se ve '" .. s .. "'")) end
local function limpio(donde)
  mock.paint()
  for _, s in ipairs({ "No se pudo", "Error interno", "Sin dibujo" }) do T.ok(not mock.has_text(s), donde .. ": aparece '" .. s .. "'") end
  for _, t in ipairs(mock.screen_text()) do T.ok(not (t.text:find("%f[%a]nan%f[%A]") or t.text:find("%f[%a]inf%f[%A]")), donde .. ": " .. t.text) end
end
local function indice(id) for i, f in ipairs(X.fam) do for k = 2, #f do if f[k] == id then return i, k - 1 end end end end
local function abrir(id)
  tecla("esc", "esc", "esc", "esc")
  local i, k = indice(id)
  tecla(tostring(i)); for _ = 2, k do tecla("down") end
  tecla("enter"); mock.paint(); T.ok(mock.save().mod == id, "abre " .. id)
end
local function pestanas(id, fotos)
  tecla("r"); correr(); limpio(id .. " resultados"); if fotos then foto(id .. "_2res") end
  T.ok(mock.has_text("RESUELTO"), id .. " resuelto")
  if not mock.has_text("RESUELTO") then for _, t in ipairs(mock.screen_text()) do print("   ", t.text) end; tecla("enter"); return end
  tecla("down", "down", "right", "up"); mock.paint()
  tecla("g"); for v = 1, #X.m[id].vistas do limpio(id .. " gráfico " .. v); if fotos then foto(id .. "_3g" .. v) end; tecla("right", "left", "+", "8", "0"); mock.paint(); tecla("down") end
  tecla("m"); limpio(id .. " memoria"); if fotos then foto(id .. "_4mem"); tecla("down", "down", "down", "down", "down"); foto(id .. "_4memb") end
  tecla("esc"); limpio(id .. " datos con resultado")
end

foto("00_inicio"); ve("Flujo uniforme")
for i, f in ipairs(X.fam) do for k = 2, #f do abrir(f[k]); foto(f[k] .. "_1dat"); limpio(f[k] .. " datos"); pestanas(f[k], true) end end
local function pon(id, d) local s = mock.save(); s.d = { [id] = d }; s.mod = id; mock.restore(s); mock.paint(); limpio(id .. " datos") end
-- todos los ejemplos, en los tres sistemas de unidades
for u = 1, 3 do
  tecla("esc", "esc", "esc", "esc", "u"); mock.key(tostring(u))
  for id, m in pairs(X.m) do
    for i, n in ipairs(X.nombres(m)) do pon(id, X.ejemplo(m, i)); T.ok(mock.save().u == u, "unidades"); pestanas(id) end
  end
  if u == 3 then abrir("su2"); tecla("r"); correr(); foto("97_ingles") end
end
tecla("esc", "esc", "esc", "esc", "u"); mock.key("1")
-- todas las opciones de todos los módulos: calculan, o la app explica por qué no; nunca un error interno
local EXPLICA = { "caudal", "tirante", "Tirante", "sección", "fondo", "nergía", "pendiente", "lleno", "normal", "crítico", "Use", "control" }
for id, m in pairs(X.m) do
  for _, c in ipairs(m.datos) do
    if type(c[3]) == "table" then
      for o = 1, #c[3] do
        local d = X.defecto(m); d[c[1]] = o
        pon(id, d); tecla("r"); correr(); mock.paint()
        local donde = id .. "." .. c[1] .. " = " .. o
        T.ok(not mock.has_text("Error interno"), donde)
        if mock.has_text("RESUELTO") then tecla("g"); for v = 1, #m.vistas do limpio(donde .. " g" .. v); if c[1] == "s" and id == "su1" and v == 1 then foto("sec_" .. o) end; tecla("down") end; tecla("m"); limpio(donde .. " memoria")
        else local ok = false; for _, e in ipairs(EXPLICA) do ok = ok or mock.has_text(e) end; T.ok(ok and mock.has_text("No se pudo calcular"), donde .. ": explica por qué no calcula"); if os.getenv("VERBOSO") then print(donde); for _, q in ipairs(mock.screen_text()) do if q.y > 60 and q.y < 150 then print("   ", q.text) end end end; tecla("enter") end
      end
    end
  end
end

-- edición de datos, galería, tablas y validación
mock.load_app("build/app.lua"); X = require("core.modulos")
abrir("su2"); tecla("down", "enter"); foto("90_galeria"); ve("Ovoide 3x2"); tecla("right", "down", "down", "up", "enter"); T.ok(mock.save().d.su2.s == 8, "galería con flechas: " .. mock.save().d.su2.s)
tecla("enter"); tecla("esc"); T.ok(mock.save().d.su2.s == 8, "ESC sale de la galería"); tecla("enter"); mock.paint(); mock.click(40, 40); mock.paint(); mock.click(40, 40); T.ok(mock.save().d.su2.s == 1, "galería con el ratón")
tecla("right"); T.ok(mock.save().d.su2.s == 2, "sección con flechas"); tecla("down"); escribir("2*1.5"); foto("91_editando"); tecla("enter"); T.ok(mock.save().d.su2.sb == 3, "expresión 2*1.5")
tecla("up"); escribir("0"); tecla("enter"); ve("mayor que 0"); tecla("enter"); T.ok(mock.save().d.su2.sb == 3, "fuera de rango no cambia")
escribir("5"); tecla("backspace", "backspace"); T.ok(mock.save().d.su2.sb == 3, "borrar cancela la edición"); escribir("3"); tecla("esc")
tecla("down", "down", "down", "down", "down", "v"); foto("92_valores"); ve("Mampostería"); mock.key("3"); T.ok(mock.save().d.su2.n == 0.013, "n de la tabla: " .. mock.save().d.su2.n)
abrir("en1"); tecla("c"); mock.paint(); tecla("enter"); abrir("su2"); tecla("r"); correr(); abrir("en1"); tecla("c"); ve("Se trajeron"); tecla("enter"); T.ok(mock.save().d.en1.sb == 3 and mock.save().d.en1.n == 0.013, "traer la sección")
tecla("e"); ve("Ejemplos"); mock.key("5"); T.ok(mock.save().d.en1.s == 15, "ejemplo 5"); tecla("down"); for _ = 1, 1 do tecla("down") end; tecla("enter"); foto("93_puntos"); ve("Banco")
T.ok(#mock.save().d.en1.sP == 8, "8 puntos"); tecla("a"); T.ok(#mock.save().d.en1.sP == 9, "agregar fila"); escribir("1"); tecla("enter"); T.ok(mock.save().d.en1.sP[2].x == 1, "escribir en la celda"); tecla("backspace"); T.ok(#mock.save().d.en1.sP == 8, "quitar fila")
for _ = 1, 6 do tecla("right"); mock.paint() end; foto("94_puntos_der"); tecla("esc")
tecla("esc", "esc", "e"); foto("95_ejemplos"); ve("Ejemplos resueltos"); tecla("down", "down", "enter"); T.ok(mock.save().d.su1.s == 7, "ejemplo desde el inicio")
-- ratón
abrir("en4"); mock.paint()
for _, t in ipairs(mock.screen_text()) do if t.text == "Calcular" then mock.click(t.x + 3, t.y + 5) end end; correr(); ve("RESUELTO", "botón Calcular")
for _, n in ipairs({ "Memoria", "Gráficos", "Datos" }) do mock.paint(); for _, t in ipairs(mock.screen_text()) do if t.text == n and t.y < 30 then mock.click(t.x + 2, t.y + 4); break end end; correr(); mock.paint() end
mock.click(20, 60); mock.click(150, 100); mock.paint(); tecla("g"); correr(); mock.paint(); mock.click(100, 38); ve("Fuerza específica"); mock.key("2"); mock.click(200, 120); mock.paint()
-- cancelar un cálculo largo
abrir("ob2"); tecla("r"); T.ok(mock.timer_running, "calculando"); tecla("esc"); T.ok(not mock.timer_running, "ESC cancela"); ve("SIN CALCULAR")
-- guardar, abrir, ejemplo, tema, menú de la calculadora
abrir("ob5"); escribir("7"); tecla("enter", "s", "enter", "enter"); T.ok(#mock.save().bib == 1, "caso guardado"); tecla("e"); T.ok(mock.save().d.ob5.Q == 6, "volver al ejemplo")
tecla("o"); mock.key("1"); T.ok(mock.save().d.ob5.Q == 7, "abrir caso"); tecla("t"); pestanas("ob5"); tecla("g"); correr(); foto("98_oscuro"); T.ok(mock.save().osc, "tema oscuro")
local s = mock.save(); mock.load_app("build/app.lua"); mock.restore(s); T.ok(mock.save().d.ob5.Q == 7 and #mock.save().bib == 1, "restaurado"); mock.paint()
mock.restore({ d = { su2 = { sb = "x", s = 7, sP = {} }, viejo = {} }, u = 9 }); T.ok(mock.save().d.su2.sb == 1.5 and mock.save().d.su2.s == 7 and #mock.save().d.su2.sP == 8, "documento dañado: completa lo que falta")
for _, m in ipairs(mock.toolpalette_menu) do for i = 2, #m do m[i][2](); correr(); mock.paint(); tecla("esc", "esc") end end
tecla("esc", "esc", "esc", "h"); foto("99_guia")
T.fin("test_ui")
