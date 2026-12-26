platform.apiLevel = '2.4'

-- main.lua - App Canales (TI-Nspire CX II CAS). Autor: Adrián Castro Ramírez.
-- Solo conecta los eventos de la calculadora con ui.dialogo y ui.app.
local A = require("ui.app")
local D = require("ui.dialogo")
local X = require("core.modulos")
local I = require("ui.inicio")

local function menu()
  if not (toolpalette and toolpalette.register) then return end
  local function op(f) return function() D.cerrar(); if not A.tarea then f() end; A.pinta() end end
  local t = { { "Archivo", { "Inicio", op(A.inicio) }, { "Guardar caso... (S)", op(A.guardar) }, { "Abrir caso... (O)", op(A.casos) },
    { "Borrar caso...", op(A.borrar_caso) }, { "Ejemplos resueltos... (E)", op(A.ejemplo) }, { "Traer sección y flujo (C)", op(A.traer) } } }
  for _, f in ipairs(X.fam) do
    local m = { f[1] }
    for k = 2, #f do m[k] = { X.m[f[k]].nom, op(function() A.abrir(f[k]) end) } end
    t[#t + 1] = m
  end
  t[#t + 1] = { "Ver y ayuda", { "Calcular (R)", op(function() A.calcular(2) end) }, { "Unidades... (U)", op(A.unidades) }, { "Tema claro / oscuro (T)", op(A.tema) },
    { "Guía rápida (H)", op(A.guia) }, { "Acerca de", op(A.acerca) } }
  toolpalette.register(I.menu(t))
end
local function medir(w, h)
  if not w then w, h = platform.window:width(), platform.window:height() end
  if w < 50 or h < 50 then w, h = 318, 212 end
  A.size(w, h)
end
function on.construction() medir(); menu(); A.pinta() end
function on.resize(w, h) medir(w, h); A.pinta() end
function on.paint(gc) A.pintar(gc) end
function on.timer() A.timer() end
local function via(nom, f)                     -- el diálogo abierto recibe primero
  return function(...) if D[nom] and D[nom](...) then return end; f(...) end
end
on.charIn = via("charIn", A.charIn)
on.arrowKey = via("arrow", A.arrow)
on.enterKey = via("enter", A.enter)
on.escapeKey = via("esc", A.esc)
on.tabKey = via("tab", A.tabk)
on.backspaceKey = via("backspace", A.borrar)
on.deleteKey = on.backspaceKey
on.mouseDown = via("mouseDown", A.mouseDown)
function on.mouseMove(x, y) D.mouseMove(x, y) end
function on.save() return A.exportar() end
function on.restore(t) A.importar(t) end

function on.returnKey() if not I.activa then on.enterKey() end end
I.instalar(on, "App Canales")                -- al final: envuelve los eventos ya definidos
