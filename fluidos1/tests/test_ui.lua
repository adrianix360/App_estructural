-- Recorre todas las pantallas: cada modulo con cada ejemplo, en sus cuatro pestanas, con sus graficos y unidades.
local mock = dofile("tests/mock_nspire.lua")
local T = require("util")
local CAP = os.getenv("CAPTURAS")
local function foto(n) if CAP then mock.dump_ops(CAP .. "/" .. n .. ".json") end end
local function ver(que)
  local ok, e = pcall(mock.paint)
  T.ok(ok, que .. ": " .. tostring(e))
  if ok then for _, t in ipairs(mock.screen_text()) do
    T.ok(not t.text:find("[^%.]%.%.$"), que .. ": texto cortado «" .. t.text .. "»")
    if t.x < 318 and t.x + t.w > 0 and t.y >= 0 and t.y < 212 and not (que:find("Memoria") or que:find("Result") or que:find("Informe") or que:find("zoom")) then
      T.ok(t.x >= 0 and t.x + t.w <= mock.W + 1, que .. ": se sale «" .. t.text .. "»") end
  end end
end
-- textos encimados en una figura
local function encimados(que)
  local L = {}
  for _, t in ipairs(mock.screen_text()) do if t.y > 50 and t.y < 190 then L[#L + 1] = t end end
  for i = 1, #L do for j = i + 1, #L do local a, b = L[i], L[j]
    T.ok(a.text == b.text or not (a.x < b.x + b.w - 3 and b.x < a.x + a.w - 3 and a.y < b.y + 8 and b.y < a.y + 8), que .. ": se enciman «" .. a.text .. "» y «" .. b.text .. "»") end end
end
local function item(nom) for _, m in ipairs(mock.toolpalette_menu) do for i = 2, #m do if m[i][1] == nom then return m[i][2]() end end end error("menu: " .. nom) end

mock.load_app("build/app.lua")
ver("inicio"); foto("01_inicio")
T.ok(mock.has_text("Manometría"), "familias en el inicio")
for f = 1, 10 do mock.key(tostring(f % 10)); ver("familia " .. f); if f == 9 then foto("02_familia") end; mock.key("esc"); mock.paint(); T.ok(mock.has_text("Manometría"), "vuelve al inicio desde " .. f) end

local PE = { "Datos", "Resultados", "Figura", "Memoria" }
local MODS = {}
for f = 1, 10 do for i = 2, #mock.toolpalette_menu[f] do MODS[#MODS + 1] = mock.toolpalette_menu[f][i][1] end end
T.ok(#MODS == 40, "40 módulos en el menú")
local desde, hasta = tonumber(os.getenv("DESDE") or 1), tonumber(os.getenv("HASTA") or #MODS)
for n = desde, hasta do
  local nom = MODS[n]
  item(nom); ver(nom .. " vacío")
  for p = 2, 4 do mock.key("tab"); ver(nom .. " vacío " .. PE[p]); if n == 14 and p == 3 then foto("guia") end end
  mock.key("tab")
  mock.key("e"); mock.paint()
  local ne = 0
  for _, t in ipairs(mock.screen_text()) do if t.text:match("^%d  ") then ne = ne + 1 end end
  mock.key("esc"); T.ok(ne > 0, nom .. ": tiene ejemplos")
  for e = 1, ne do
    mock.key("e"); mock.key(tostring(e)); ver(nom .. " ej " .. e .. " Datos")
    T.ok(mock.has_text("RESUELTO"), nom .. " ej " .. e .. ": resuelto")
    foto(string.format("m%02d_%d_1", n, e))
    for p = 2, 4 do
      mock.key("tab"); ver(nom .. " ej " .. e .. " " .. PE[p]); foto(string.format("m%02d_%d_%d", n, e, p))
      if p == 3 then
        if not mock.has_text("no tiene figura") and not nom:find("Compresib") then encimados(nom .. " ej " .. e .. " figura") end
        mock.key("+"); mock.key("+"); for _, k in ipairs({ "left", "up", "right", "down" }) do mock.key(k); ver(nom .. " zoom") end; for _ = 1, 3 do mock.key("-") end; ver(nom .. " sin acercar")
        mock.key("down"); ver(nom .. " otro gráfico"); foto(string.format("g%02d_%d", n, e)); for _ = 1, 8 do mock.key("right") end; ver(nom .. " cursor"); mock.key("down"); ver(nom .. " tercer gráfico"); mock.key("up"); mock.key("up")
      else for _ = 1, 12 do mock.key("down"); ver(nom .. " Memoria/Result baja") end end
    end
    mock.key("tab")
    for _ = 1, 30 do mock.key("down"); ver(nom .. " fila") end
    for _ = 1, 40 do mock.key("up") end
    for _ = 1, 4 do mock.key("right"); ver(nom .. " unidades"); T.ok(mock.has_text("RESUELTO"), nom .. ": resuelto al cambiar unidades"); mock.key("tab"); mock.key("tab"); ver(nom .. " figura en otras unidades"); mock.key("tab"); mock.key("tab") end
  end
  mock.key("i"); ver("Informe " .. nom); if n == 14 then foto("informe") end
  for _ = 1, 20 do mock.key("down"); ver("Informe " .. nom) end; mock.key("esc")
end
if desde == 1 then
  -- escribir a mano: compuerta vertical con bisagra arriba
  mock.load_app("build/app.lua"); item("Fondo o escotilla"); mock.paint()
  local function escribe(s) for ch in s:gmatch(".") do mock.key(ch) end mock.key("enter") end
  mock.key("down"); mock.key("right"); mock.key("down"); escribe("0.5*2"); mock.paint(); T.ok(mock.has_text("FALTA DATO"), "falta la profundidad"); escribe("2")
  mock.paint(); T.ok(mock.has_text("RESUELTO"), "escrito a mano: resuelto"); mock.key("tab"); mock.paint(); T.ok(mock.has_text("15.41 kN"), "F = 15.41 kN")
  -- unidad de un dato: la profundidad de m a cm
  mock.key("tab"); mock.key("tab"); mock.key("tab"); for _ = 1, 20 do mock.key("up") end; for _ = 1, 4 do mock.key("down") end
  mock.key("u"); ver("menú de unidades"); foto("unidad"); mock.key("2"); mock.paint(); T.ok(mock.has_text("200") and mock.has_text("cm"), "2 m pasan a 200 cm"); mock.key("tab"); mock.paint(); T.ok(mock.has_text("15.41 kN"), "el resultado no cambia")
  -- incognita: profundidad para F = 30 kN
  for _ = 1, 3 do mock.key("tab") end; for _ = 1, 20 do mock.key("up") end; mock.key("down"); mock.key("enter"); ver("menú Hallar"); foto("hallar"); mock.key("3"); mock.paint(); T.ok(mock.has_text("FALTA DATO"), "pide el resultado conocido")
  for _ = 1, 2 do mock.key("down") end; escribe("30"); mock.paint(); foto("incognita"); T.ok(mock.has_text("RESUELTO"), "incógnita resuelta"); mock.key("tab"); mock.paint(); T.ok(mock.has_text("3.8937 m"), "profundidad 3.8937 m"); foto("incognita_res")
  mock.key("esc"); mock.key("esc")
  -- error de escritura y ESC
  item("Prensa hidráulica"); mock.key("down"); mock.key("down"); mock.key("3"); mock.key("+"); mock.key("enter"); mock.paint(); T.ok(mock.has_text("no es un número"), "avisa número mal escrito"); mock.key("esc")
  -- raton
  mock.load_app("build/app.lua"); mock.click(200, 30); mock.paint(); T.ok(mock.has_text("Manometría"), "clic en familia"); mock.click(100, 60); mock.paint(); T.ok(mock.has_text("Cadena manométrica"), "clic en módulo")
  for p = 1, 4 do mock.click(20 + p * 62 - 62, 27); ver("clic pestaña"); mock.click(150, 100); ver("clic adentro") end
  mock.click(8, 8); mock.paint(); T.ok(mock.has_text("Manómetro inclinado"), "clic en volver")
  -- opciones, tema oscuro, ayuda, guardar y restaurar
  mock.key("o"); ver("opciones"); mock.key("right"); mock.key("enter"); item("Compuerta inclinada"); mock.key("e"); mock.key("1"); for p = 1, 4 do ver("oscuro"); foto("osc_" .. p); mock.key("tab") end
  mock.key("h"); ver("ayuda"); foto("ayuda"); mock.key("esc")
  local s = mock.save(); mock.load_app("build/app.lua"); mock.restore(s); item("Compuerta inclinada"); mock.key("tab"); mock.paint(); T.ok(mock.has_text("RESUELTO"), "datos guardados en el documento")
  mock.restore({}); ver("restaurar vacío")
end
T.fin("test_ui " .. desde .. " a " .. hasta)
