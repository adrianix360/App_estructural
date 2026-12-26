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
T.ok(mock.has_text("Riego en parcela"), "grupos en el inicio")
for f = 1, 5 do mock.key(tostring(f)); ver("grupo " .. f); if f == 4 then foto("02_grupo") end; mock.key("esc") end
local function resuelto() return mock.has_text("CUMPLE") or mock.has_text("RESUELTO") end

local PE = { "Datos", "Resultados", "Gráfico", "Memoria" }
local MODS = {}
for f = 1, 5 do for i = 2, #mock.toolpalette_menu[f] do MODS[#MODS + 1] = mock.toolpalette_menu[f][i][1] end end
T.ok(#MODS == 21, "21 módulos en el menú")
for n, nom in ipairs(MODS) do
  item(nom); ver(nom .. " abre"); T.ok(resuelto(), nom .. ": abre con un ejemplo resuelto")
  mock.key("x"); ver(nom .. " vacío"); T.ok(mock.has_text("FALTA DATO"), nom .. ": vacío pide datos")
  for p = 2, 4 do mock.key("tab"); ver(nom .. " vacío " .. PE[p]) end
  mock.key("tab"); mock.key("e"); mock.paint()
  local ne = 0
  for _, t in ipairs(mock.screen_text()) do if t.text:match("^%d  ") then ne = ne + 1 end end
  mock.key("esc")
  for e = 1, math.max(1, ne) do
    mock.key("e"); mock.key(tostring(e)); mock.paint(); if mock.has_text("Sí, reemplazar") then mock.key("1") end; ver(nom .. " ej " .. e .. " Datos"); T.ok(resuelto(), nom .. " ej " .. e .. ": resuelto")
    foto(string.format("m%02d_%d_1", n, e))
    for p = 2, 4 do
      mock.key("tab"); ver(nom .. " ej " .. e .. " " .. PE[p]); foto(string.format("m%02d_%d_%d", n, e, p))
      if p == 3 then
        for k = 2, 4 do mock.key("down"); ver(nom .. " gráfico " .. k); foto(string.format("m%02d_%d_3_%d", n, e, k)) end
        for _ = 1, 8 do mock.key("right") end; ver(nom .. " cursor"); for _ = 1, 3 do mock.key("+") end; mock.key("left"); ver(nom .. " zoom"); for _ = 1, 4 do mock.key("-") end
      else for _ = 1, 30 do mock.key("down"); ver(nom .. " Memoria/Result baja") end end
    end
    mock.key("tab")
    for _ = 1, 45 do mock.key("down"); ver(nom .. " fila") end
    for _ = 1, 14 do mock.key("right"); ver(nom .. " columna") end
    for _ = 1, 14 do mock.key("left") end; for _ = 1, 50 do mock.key("up") end
  end
  -- cada opcion de cada campo se puede dibujar sin errores
  mock.key("i"); ver("Informe " .. nom); if n == 5 then foto("informe") end
  for _ = 1, 20 do mock.key("down"); ver("Informe " .. nom) end; mock.key("esc")
end
-- opciones: con el ejemplo cargado, cada opcion pinta datos, resultados, grafico y memoria
for _, nom in ipairs(MODS) do
  item(nom); mock.key("e"); mock.key("1"); mock.paint(); if mock.has_text("Sí, reemplazar") then mock.key("1") end
  for fila = 1, 40 do
    for _ = 1, 4 do mock.key("right"); for p = 1, 4 do ver(nom .. " opción " .. fila .. " " .. PE[p]); mock.key("tab") end; T.ok(not mock.has_text("No se pudo calcular"), nom .. ": calcula con todas las opciones") end
    mock.key("down")
  end
end
-- escribir datos a mano: toma parcelaria, orificio
mock.load_app("build/app.lua"); item("Partidor proporcional"); for _, k in ipairs({ "1", ".", "0", "enter", "0", ".", "5", "enter" }) do mock.key(k) end
mock.key("tab"); mock.paint(); T.ok(mock.has_text("b1 = 0.7 m"), "reparto con datos escritos a mano")
-- proyecto e informe con datos propios
item("Proyecto e informe"); ver("proyecto"); foto("proyecto"); T.ok(mock.has_text("Partidor proporcional"), "el proyecto lista lo escrito"); mock.key("i"); ver("Informe del proyecto"); T.ok(mock.has_text("INFORME DEL PROYECTO"), "informe del proyecto"); mock.key("esc"); mock.key("esc")
-- error de escritura y ESC
item("Caída vertical"); mock.key("3"); mock.key("+"); mock.key("enter"); mock.paint(); T.ok(mock.has_text("no es un número"), "avisa número mal escrito"); mock.key("esc")
-- traer datos
item("Agua en el suelo"); mock.key("down"); for _, k in ipairs({ "0", ".", "7", "enter" }) do mock.key(k) end
for _, nom in ipairs({ "Riego por surcos y melgas", "Riego por aspersión", "Riego por goteo" }) do item(nom); mock.key("t"); ver(nom .. " traído"); T.ok(mock.has_text("Datos tomados"), nom .. ": trae el suelo") end
item("Evapotranspiración ETo"); mock.key("down"); for _, k in ipairs({ "1", "0", "enter" }) do mock.key(k) end; item("Demanda de agua"); mock.key("t"); ver("demanda traída"); T.ok(mock.has_text("Datos tomados"), "demanda trae la ETo")
item("Balance y embalse"); mock.key("t"); ver("balance traído"); T.ok(mock.has_text("Datos tomados"), "balance trae la demanda")
item("Bocatoma de barraje fijo"); for _, k in ipairs({ "1", "6", "enter" }) do mock.key(k) end; item("Estabilidad del barraje"); mock.key("t"); ver("estabilidad traída"); T.ok(mock.has_text("Datos tomados"), "estabilidad trae la bocatoma")
-- raton
mock.load_app("build/app.lua"); mock.click(200, 30); mock.paint(); T.ok(mock.has_text("Riego por goteo"), "clic en grupo"); mock.click(100, 30); mock.paint(); T.ok(mock.has_text("Agua en el suelo"), "clic en módulo")
for p = 1, 4 do mock.click(20 + p * 62 - 62, 27); ver("clic pestaña"); mock.click(150, 100); ver("clic adentro") end
mock.click(8, 8); mock.paint(); T.ok(mock.has_text("Riego por goteo"), "clic en volver")
-- tema oscuro, ayuda, guardar y restaurar
mock.key("o"); ver("opciones"); mock.key("right"); mock.key("enter"); item("Rápida con poza"); mock.key("2"); mock.key("enter"); for p = 1, 4 do ver("oscuro"); foto("osc_" .. p); mock.key("tab") end
mock.key("h"); ver("ayuda"); foto("ayuda"); mock.key("esc")
local s = mock.save(); mock.load_app("build/app.lua"); mock.restore(s); item("Proyecto e informe"); mock.paint(); T.ok(mock.has_text("Rápida con poza"), "datos guardados en el documento")
mock.restore({}); ver("restaurar vacío")
T.fin("test_ui")
