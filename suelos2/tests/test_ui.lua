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

foto("00_inicio"); ve("Consolidación")
for i, f in ipairs(X.fam) do for k = 2, #f do abrir(f[k]); foto(f[k] .. "_1dat"); limpio(f[k] .. " datos"); pestanas(f[k], true) end end
-- todas las opciones de todos los módulos calculan sin errores internos; la app explica cuando no hay solución
for id, m in pairs(X.m) do
  for _, c in ipairs(m.datos) do
    if type(c[3]) == "table" then
      for o = 1, #c[3] do
        local s = mock.save()
        s.d = { [id] = X.defecto(m) }; s.d[id][c[1]] = o; s.mod = id
        mock.restore(s); mock.paint(); T.ok(not mock.has_text("Sin dibujo"), id .. "." .. c[1] .. " = " .. o .. ": dibujo")
        tecla("r"); correr(); mock.paint()
        T.ok(not mock.has_text("Error interno"), id .. "." .. c[1] .. " = " .. o)
        if mock.has_text("RESUELTO") then
          tecla("g"); for v = 1, #m.vistas do limpio(id .. "." .. c[1] .. "=" .. o .. " g" .. v); tecla("down") end; tecla("m"); mock.paint()
        else
          local t = ""; for _, q in ipairs(mock.screen_text()) do if q.y > 60 and q.y < 150 then t = t .. " " .. q.text end end
          T.ok(false, id .. "." .. c[1] .. " = " .. o .. " no calcula:" .. t:sub(1, 200)); tecla("enter")
        end
      end
    end
  end
end
-- tipos de carga de ES1 y de sobrecarga de EM1
for o = 1, 9 do local s = mock.save(); s.d = { es1 = X.defecto(X.m.es1) }; s.mod = "es1"; s.d.es1.c[1].t = o; if o == 8 then s.d.es1.c[1].l = 1 end; mock.restore(s); pestanas("es1"); mock.paint(); if o == 5 or o == 9 then tecla("g"); correr(); foto("es1_tipo" .. o) end end
for o = 1, 4 do local s = mock.save(); s.d = { em1 = X.defecto(X.m.em1) }; s.mod = "em1"; s.d.em1.q[1].t = o; s.d.em1.q[1].a = 1; mock.restore(s); pestanas("em1") end

-- edición de datos, tablas y validación
mock.load_app("build/app.lua"); X = require("core.modulos")
abrir("ta1"); tecla("down"); escribir("2*10"); foto("90_editando"); tecla("enter"); T.ok(mock.save().d.ta1.b == 20, "expresión 2*10")
tecla("up"); escribir("999"); tecla("enter"); ve("a lo sumo"); tecla("enter"); T.ok(mock.save().d.ta1.b == 20, "fuera de rango no cambia")
escribir("5"); tecla("backspace", "backspace"); T.ok(mock.save().d.ta1.b == 20, "borrar cancela la edición"); escribir("3"); tecla("esc"); T.ok(mock.save().d.ta1.b == 20, "ESC cancela la edición")
tecla("up", "right"); T.ok(mock.save().d.ta1.a == 3, "opción con flechas"); tecla("1"); T.ok(mock.save().d.ta1.a == 1, "opción con dígito")
abrir("co3"); mock.paint(); tecla("enter"); foto("91_tabla"); ve("Espesor")
T.ok(#mock.save().d.co3.e == 3, "3 estratos"); tecla("a"); T.ok(#mock.save().d.co3.e == 4, "agregar fila"); escribir("2.5"); tecla("enter"); T.ok(mock.save().d.co3.e[2].h == 2.5, "escribir en la celda")
tecla("up"); tecla("backspace"); T.ok(#mock.save().d.co3.e == 3, "quitar fila"); for _ = 1, 9 do tecla("right"); mock.paint() end; foto("92_tabla_der"); tecla("esc")
abrir("es1"); mock.paint(); tecla("down", "enter", "enter"); foto("93_elegir"); mock.key("7"); T.ok(mock.save().d.es1.c[1].t == 7, "tipo de carga por menú"); foto("94_tabla_es1"); tecla("esc")
-- ratón
abrir("cp1"); mock.paint()
for _, t in ipairs(mock.screen_text()) do if t.text == "Calcular" then mock.click(t.x + 3, t.y + 5) end end; correr(); ve("RESUELTO", "botón Calcular")
for _, n in ipairs({ "Memoria", "Gráficos", "Datos" }) do mock.paint(); for _, t in ipairs(mock.screen_text()) do if t.text == n and t.y < 30 then mock.click(t.x + 2, t.y + 4); break end end; correr(); mock.paint() end
mock.click(20, 60); mock.click(150, 100); mock.paint(); tecla("g"); correr(); mock.paint(); mock.click(100, 38); foto("95_menu_graf"); ve("Comparación"); mock.key("2"); mock.click(200, 120); mock.paint()
-- cancelar un cálculo largo
abrir("ta3"); tecla("r"); T.ok(mock.timer_running, "calculando"); foto("96_calculando"); tecla("esc"); T.ok(not mock.timer_running, "ESC cancela"); ve("SIN CALCULAR")
-- mismos resultados en los cuatro sistemas de unidades
for id in pairs(X.m) do
  if id ~= "ta3" and id ~= "ta4" then
    abrir(id); for u = 1, 4 do tecla("u"); mock.key(tostring(u)); limpio(id .. " u" .. u); pestanas(id); if u == 4 and id == "em1" then foto("97_ingles") end end
  end
end
tecla("u"); mock.key("1")
-- guardar, abrir, ejemplo, tema, menú de la calculadora
abrir("rc1"); escribir("77"); tecla("enter", "s", "enter", "enter"); T.ok(#mock.save().bib == 1, "caso guardado"); tecla("e"); T.ok(mock.save().d.rc1.sx == 50, "volver al ejemplo")
tecla("o"); mock.key("1"); T.ok(mock.save().d.rc1.sx == 77, "abrir caso"); tecla("t"); pestanas("rc1"); tecla("g"); correr(); foto("98_oscuro"); T.ok(mock.save().osc, "tema oscuro")
local s = mock.save(); mock.load_app("build/app.lua"); mock.restore(s); T.ok(mock.save().d.rc1.sx == 77 and #mock.save().bib == 1, "restaurado"); mock.paint()
mock.restore({ d = { rc1 = { sx = "x", th = 5 }, viejo = {} }, u = 9 }); T.ok(mock.save().d.rc1.sx == 50 and mock.save().d.rc1.th == 5, "documento dañado: completa lo que falta")
for _, m in ipairs(mock.toolpalette_menu) do for i = 2, #m do m[i][2](); correr(); mock.paint(); tecla("esc", "esc") end end
tecla("esc", "esc", "esc", "h"); foto("99_guia")
T.fin("test_ui")
