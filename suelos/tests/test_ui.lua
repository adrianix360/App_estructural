-- Recorre todas las pantallas: cada modulo con cada ejemplo, en sus cuatro pestanas, en los dos temas.
local mock = dofile("tests/mock_nspire.lua")
local T = require("util")
local CAP = os.getenv("CAPTURAS")
local function foto(n) if CAP then mock.dump_ops(CAP .. "/" .. n .. ".json") end end
local function ver(que)
  local ok, e = pcall(mock.paint)
  T.ok(ok, que .. ": " .. tostring(e))
  if ok then for _, t in ipairs(mock.screen_text()) do
    T.ok(not t.text:find("%.%.$"), que .. ": texto cortado «" .. t.text .. "»")
    if t.x < 318 and t.x + t.w > 0 and t.y >= 0 and t.y < 212 and not (que:find("Memoria") or que:find("Result") or que:find("Informe")) then
      T.ok(t.x >= 0 and t.x + t.w <= mock.W + 1, que .. ": se sale «" .. t.text .. "»") end
  end end
end

local function item(nom) for _, m in ipairs(mock.toolpalette_menu) do for i = 2, #m do if m[i][1] == nom then return m[i][2]() end end end error("menu: " .. nom) end

mock.load_app("build/app.lua")
ver("inicio"); foto("01_inicio")
T.ok(mock.has_text("Granulometría"), "familias en el inicio")
for f = 1, 7 do mock.key(tostring(f)); ver("familia " .. f); if f == 6 then foto("02_familia") end; mock.key("esc") end

local PE = { "Datos", "Resultados", "Gráfico", "Memoria" }
local MODS = {}
for f = 1, 7 do for i = 2, #mock.toolpalette_menu[f] do MODS[#MODS + 1] = mock.toolpalette_menu[f][i][1] end end
T.ok(#MODS == 25, "25 módulos en el menú")
for n, nom in ipairs(MODS) do
  item(nom); ver(nom .. " vacío")
  for p = 2, 4 do mock.key("tab"); ver(nom .. " vacío " .. PE[p]) end
  mock.key("tab")
  mock.key("e"); mock.paint()
  local ne = 0
  for _, t in ipairs(mock.screen_text()) do if t.text:match("^%d  ") then ne = ne + 1 end end
  mock.key("esc")
  for e = 1, math.max(1, ne) do
    mock.key("e"); mock.key(tostring(e)); ver(nom .. " ej " .. e .. " Datos")
    T.ok(mock.has_text("RESUELTO"), nom .. " ej " .. e .. ": resuelto")
    foto(string.format("m%02d_%d_1", n, e))
    for p = 2, 4 do
      mock.key("tab"); ver(nom .. " ej " .. e .. " " .. PE[p]); foto(string.format("m%02d_%d_%d", n, e, p))
      if p == 3 then
        for _ = 1, 8 do mock.key("right") end; ver(nom .. " cursor"); for _ = 1, 3 do mock.key("+") end; ver(nom .. " zoom"); mock.key("-"); mock.key("down"); ver(nom .. " otro gráfico")
        if nom == "Límites de Atterberg" then foto("carta") end
      else for _ = 1, 12 do mock.key("down"); ver(nom .. " Memoria/Result baja") end end
    end
    mock.key("tab")
    -- todas las filas y cambio de unidades de ida y vuelta
    for _ = 1, 30 do mock.key("down"); ver(nom .. " fila") end
    for _ = 1, 40 do mock.key("up") end
    for _ = 1, 5 do mock.key("right"); ver(nom .. " unidades"); T.ok(mock.has_text("RESUELTO"), nom .. ": resuelto al cambiar unidades") end
  end
  mock.key("i"); ver("Informe " .. nom); if n == 9 then foto("informe") end
  for _ = 1, 20 do mock.key("down"); ver("Informe " .. nom) end; mock.key("esc")
end
-- escribir datos a mano en humedad
mock.load_app("build/app.lua"); mock.key("1"); mock.key("1")
for _, s in ipairs({ "2", "0", "enter", "1", "2", "0", "enter", "9", "0", "+", "1", "0", "enter" }) do mock.key(s) end
mock.key("tab"); mock.paint(); T.ok(mock.has_text("25 %"), "humedad escrita a mano: 25 %")
mock.key("esc"); mock.key("esc")
-- error de escritura y ESC
mock.key("1"); mock.key("2"); mock.key("3"); mock.key("+"); mock.key("enter"); mock.paint(); T.ok(mock.has_text("no es un número"), "avisa número mal escrito"); mock.key("esc")
-- raton
mock.load_app("build/app.lua"); mock.click(200, 30); mock.paint(); T.ok(mock.has_text("Granulometría"), "clic en familia"); mock.click(100, 30); mock.paint(); T.ok(mock.has_text("Tamizado y curva"), "clic en módulo")
for p = 1, 4 do mock.click(20 + p * 62 - 62, 27); ver("clic pestaña"); mock.click(150, 100); ver("clic adentro") end
mock.click(8, 8); mock.paint(); T.ok(mock.has_text("Mezcla de materiales"), "clic en volver")
-- traer datos
item("Tamizado y curva"); mock.key("e"); mock.key("1"); item("Límites de Atterberg"); mock.key("e"); mock.key("1"); item("SUCS (ASTM D2487)"); mock.key("t"); mock.paint()
T.ok(mock.has_text("RESUELTO"), "SUCS con datos traídos"); foto("traer"); item("AASHTO (M 145)"); mock.key("t"); mock.paint(); T.ok(mock.has_text("RESUELTO"), "AASHTO con datos traídos")
item("Laboratorio de suelos"); ver("laboratorio"); foto("lab"); mock.key("i"); ver("Informe integrado"); foto("integrado"); mock.key("esc")
-- opciones, tema oscuro, ayuda, guardar y restaurar
mock.key("o"); ver("opciones"); mock.key("right"); mock.key("enter"); item("Proctor"); mock.key("e"); mock.key("1"); for p = 1, 4 do ver("oscuro"); foto("osc_" .. p); mock.key("tab") end
mock.key("h"); ver("ayuda"); foto("ayuda"); mock.key("esc")
local s = mock.save(); mock.load_app("build/app.lua"); mock.restore(s); item("Proctor"); mock.key("tab"); mock.paint(); T.ok(mock.has_text("RESUELTO"), "datos guardados en el documento")
mock.restore({}); ver("restaurar vacío")
T.fin("test_ui")
