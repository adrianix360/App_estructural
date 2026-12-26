-- Pantalla de inicio: contenido, cierre con ESC, a los 5 s o con el menu, y entradas bloqueadas.
local mock = dofile("tests/mock_nspire.lua")
local n, mal = 0, 0
local function ok(c, msg) n = n + 1; if not c then mal = mal + 1; print("  MAL: " .. msg) end end
local NOMBRE, AUTOR = "App Irrigaciones", "Adrián Castro Ramírez"
local function abrir() mock.load_app("build/app.lua", { inicio = true }); mock.paint() end
local function visible() mock.paint(); return mock.has_text(AUTOR) and mock.has_text("ESC para continuar") end

abrir()
ok(visible() and mock.has_text(NOMBRE), "muestra nombre y autor")
ok(mock.timer_running and mock.timer_period == 5, "temporizador de 5 s")
local logo = 0
for _, op in ipairs(mock.last_ops) do
  if op[1] == "fillRect" and op.color[1] == 217 and op.color[2] == 119 and op.color[3] == 87 then logo = logo + 1 end
end
ok(logo > 50, "logo de Claude dibujado")
for _, t in ipairs(mock.screen_text()) do ok(t.x >= 0 and t.x + t.w <= mock.W and t.y + t.h <= mock.H, "cabe: " .. t.text) end
if os.getenv("CAPTURAS") then mock.dump_ops(os.getenv("CAPTURAS") .. "/00_inicio.json") end

for _, k in ipairs({ "enter", "tab", "backspace", "delete", "up", "b", "menu" }) do mock.key(k) end
mock.click(100, 100); mock.move(50, 50); mock.grab()
ok(visible(), "otras teclas y el raton no la cierran")
mock.key("esc")
ok(not visible(), "ESC la cierra")
ok(not mock.timer_running, "ESC detiene el temporizador")
mock.tick(); ok(not visible(), "no vuelve a salir")
mock.load_app("build/app.lua"); mock.paint(); local igual = #mock.last_ops
abrir(); for _, k in ipairs({ "enter", "b" }) do mock.key(k) end; mock.click(100, 100); mock.key("esc"); mock.paint()
ok(#mock.last_ops == igual, "lo pulsado durante el inicio no llega a la app")

abrir(); mock.tick()
ok(not visible() and not mock.timer_running, "se cierra sola con el temporizador")

abrir()
local s = mock.save(); mock.restore(s)
ok(visible(), "sigue a la vista al restaurar un documento"); mock.key("esc"); ok(not visible(), "y se cierra")

abrir()
local function primera(t) for i = 1, #t do local v = t[i]
  if type(v) == "function" then return v elseif type(v) == "table" then local f = primera(v); if f then return f end end end end
primera(mock.toolpalette_menu)()
ok(not visible(), "elegir una opcion del menu la cierra")
print(string.format("test_inicio: %d comprobaciones, %d mal", n, mal))
os.exit(mal == 0 and 0 or 1)
