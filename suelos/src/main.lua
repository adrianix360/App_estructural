platform.apiLevel = '2.4'

-- main.lua - App Suelos (TI-Nspire CX II CAS). Autor: Adrián Castro Ramírez.
-- Solo conecta los eventos de la calculadora con ui.dialogo y ui.app.
local M = require("core.modulos")
local A = require("ui.app")
local D = require("ui.dialogo")
local I = require("ui.inicio")

local function menu()
  if not (toolpalette and toolpalette.register) then return end
  local function op(nom, fn) return { nom, function() D.cerrar(); fn(); A.repintar() end } end
  local t = {}
  for i, f in ipairs(M.fam) do
    t[i] = { f.nom }
    for _, m in ipairs(f.mods) do t[i][#t[i] + 1] = op(m.nom, function() A.abrir(m.id) end) end
  end
  t[8] = { "Herramientas", op("Laboratorio de suelos", function() A.estlab = nil; A.ir("lab") end), op("Cargar ejemplo (E)", A.ejemplo), op("Traer datos de otros ensayos (T)", A.traer),
    op("Unidades (U)", A.unidades), op("Informe del módulo (I)", function() if A.pant == "modulo" then A.informe() end end), op("Borrar datos del módulo (X)", A.borrar),
    op("Opciones (O)", A.opciones), op("Ayuda (H)", A.ayuda) }
  toolpalette.register(I.menu(t))
end
local function medir(w, h)
  if not w then w, h = platform.window:width(), platform.window:height() end
  if w < 50 or h < 50 then w, h = 318, 212 end
  A.size(w, h)
end

function on.construction() medir(); menu(); A.repintar() end
function on.resize(w, h) medir(w, h); A.repintar() end
function on.paint(gc) A.pintar(gc) end

-- el dialogo abierto recibe los eventos primero
local function via(nom, fn)
  return function(...)
    if D[nom](...) then return end
    fn(...)
  end
end
on.charIn = via("charIn", A.charIn)
on.arrowKey = via("arrow", A.arrow)
on.enterKey = via("enter", A.enter)
on.escapeKey = via("esc", A.esc)
on.tabKey = via("tab", A.tab)
on.mouseDown = via("mouseDown", A.clic)
on.backspaceKey = via("backspace", A.back)
on.deleteKey = on.backspaceKey
function on.mouseMove(x, y) D.mouseMove(x, y) end

function on.save() return A.guardar() end
function on.restore(t) A.restaurar(t) end

I.instalar(on, "App Suelos")     -- al final: envuelve los eventos ya definidos
