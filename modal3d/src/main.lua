platform.apiLevel = '2.4'

-- main.lua - App Modal 3D (TI-Nspire CX II CAS). Autor: Adrián Castro Ramírez.
-- Solo conecta los eventos de la calculadora con ui.herramientas, ui.visor y ui.dialogo.
local E = require("ui.estado")
local C = require("ui.camara")
local Z = require("ui.lienzo")
local D = require("ui.dialogo")
local W = require("ui.visor")
local H = require("ui.herramientas")
local U = require("ui.unidades")
local T = require("ui.tema")
local I = require("ui.inicio")

local function menu()
  if not (toolpalette and toolpalette.register) then return end
  local t = {}
  for k = 1, #H.menus do
    local m = { H.menus[k][1] }
    for i = 1, #H.menus[k][2] do
      local it = H.menus[k][2][i]
      m[i + 1] = { it[1] .. (it[3] and " (" .. it[3] .. ")" or ""), function() if W.activo() then W.cerrar() end; D.cerrar(); it[2](); E.pintar() end }
    end
    t[k] = m
  end
  toolpalette.register(I.menu(t))
end

local function medir(w, h)
  if not w then w, h = platform.window:width(), platform.window:height() end
  if w < 50 or h < 50 then w, h = 318, 212 end
  H.size(w, h)
end

function on.construction() medir(); menu(); C.encuadrar(E.m); E.pintar() end
function on.resize(w, h) medir(w, h); C.encuadrar(E.m); E.pintar() end
function on.paint(gc) H.pintar(gc) end
function on.timer() H.timer() end

-- Prioridad: dialogo, panel, lienzo
local function via(nom, def)
  return function(...)
    if D[nom] and D[nom](...) then return end
    if W[nom] and W[nom](...) then E.pintar(); return end
    if def then def(...) end
  end
end
on.charIn = via("charIn", H.charIn)
on.arrowKey = via("arrow", H.arrow)
on.enterKey = via("enter", H.enter)
on.escapeKey = via("esc", H.esc)
on.tabKey = via("tab", H.tab)
on.mouseDown = via("mouseDown", H.mouseDown)
on.backspaceKey = via("backspace", H.del)
on.deleteKey = on.backspaceKey
function on.mouseMove(x, y)
  if D.mouseMove(x, y) or W.activo() then return end
  H.mouseMove(x, y)
end
function on.mouseUp() if not D.activo() and not W.activo() then H.mouseUp() end end
function on.grabDown() if not D.activo() and not W.activo() then H.grabDown() end end
function on.contextMenu() if not D.activo() and not W.activo() then H.contexto() end end

function on.save()
  local t = E.exportar()
  t.bib = E.copia(H.bib)
  t.cfg = { u = U.actual, osc = T.oscuro, modo = C.modo, plano = C.plano, az = C.az, el = C.el, v = E.copia(Z.v), caso = Z.caso }
  return t
end
function on.restore(t)
  if not E.importar(t) then return end
  Z.r = nil; Z.olvidar()
  H.bib = type(t.bib) == "table" and E.copia(t.bib) or {}
  local c = t.cfg
  if type(c) == "table" then
    U.set(c.u); T.poner(c.osc)
    C.modo, C.plano, C.az, C.el = c.modo or "3D", c.plano or 0, c.az or -55, c.el or 25
    for k, v in pairs(c.v or {}) do Z.v[k] = v end
    Z.caso = c.caso or 1
  end
  C.prep(); C.encuadrar(E.m); E.pintar()
end

I.instalar(on, "App Modal 3D")     -- al final: envuelve los eventos ya definidos
