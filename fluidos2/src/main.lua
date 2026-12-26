platform.apiLevel = '2.4'

-- main.lua - App Fluidos II (TI-Nspire CX II CAS). Autor: Adrián Castro Ramírez.
-- Conecta los eventos con el diálogo, el visor y la pantalla activa: el dibujo (ui.herramientas) o las herramientas (ui.app).
local E = require("ui.estado")
local Z = require("ui.lienzo")
local D = require("ui.dialogo")
local W = require("ui.visor")
local H = require("ui.herramientas")
local A = require("ui.app")
local X = require("core.modulos")
local U = require("ui.unidades")
local T = require("ui.tema")
local I = require("ui.inicio")

local function menu()
  if not (toolpalette and toolpalette.register) then return end
  local function op(f) return function() if E.tarea or A.tarea then return end; W.cerrar(); D.cerrar(); H.modo = "lienzo"; f(); E.pintar() end end
  local t = {}
  for k = 1, #H.menus - 1 do
    local m = { H.menus[k][1] == "Condic." and "Condiciones" or H.menus[k][1] }
    for i, it in ipairs(H.menus[k][2]) do m[i + 1] = { it[1] .. (it[3] and " (" .. it[3] .. ")" or ""), op(it[2]) } end
    t[k] = m
  end
  local m = { "Herramientas" }
  for _, f in ipairs(X.fam) do for k = 2, #f do m[#m + 1] = { X.m[f[k]].nom, op(function() H.modulo(f[k]) end) } end end
  t[#t + 1] = m
  toolpalette.register(I.menu(t))
end
local function medir(w, h)
  if not w then w, h = platform.window:width(), platform.window:height() end
  if w < 50 or h < 50 then w, h = 318, 212 end
  H.size(w, h); A.size(w, h)
end
function on.construction() medir(); menu(); Z.encuadrar(); E.pintar() end
function on.resize(w, h) medir(w, h); Z.encuadrar(); E.pintar() end
function on.paint(gc) H.pintar(gc) end
function on.timer() if A.tarea then A.timer() else H.timer() end end

-- Prioridad: diálogo, panel, pantalla activa
local function via(nom, def, mod)
  return function(...)
    if D[nom] and D[nom](...) then return end
    if H.modo == "herr" then return mod(...) end
    if W[nom] and W[nom](...) then E.pintar(); return end
    def(...)
  end
end
on.charIn = via("charIn", H.charIn, A.charIn)
on.arrowKey = via("arrow", H.arrow, A.arrow)
on.enterKey = via("enter", H.enter, A.enter)
on.escapeKey = via("esc", H.esc, A.esc)
on.tabKey = via("tab", H.tab, A.tabk)
on.mouseDown = via("mouseDown", H.mouseDown, A.mouseDown)
on.backspaceKey = via("backspace", H.del, A.borrar)
on.deleteKey = on.backspaceKey
function on.mouseMove(x, y)
  if D.mouseMove(x, y) or W.activo() or H.modo == "herr" then return end
  H.mouseMove(x, y)
end
function on.contextMenu() if not D.activo() and not W.activo() and H.modo ~= "herr" then H.contexto() end end

function on.save()
  local t = E.exportar()
  t.bib, t.herr = E.copia(H.bib), A.exportar()
  t.cfg = { u = E.copia(U.sel), osc = T.oscuro, datos = Z.v.datos, modo = H.modo }
  return t
end
function on.restore(t)
  if type(t) ~= "table" then return end
  local c = type(t.cfg) == "table" and t.cfg or {}
  if type(c.u) == "table" then U.poner(c.u) end
  T.poner(c.osc)
  if c.datos ~= nil then Z.v.datos = c.datos end
  A.importar(t.herr)
  H.bib = {}
  for _, b in ipairs(type(t.bib) == "table" and t.bib or {}) do H.bib[#H.bib + 1] = E.copia(b) end
  E.importar(t)
  Z.r = nil
  H.modo = c.modo == "herr" and "herr" or "lienzo"
  Z.encuadrar(); E.pintar()
end
function on.returnKey() if not I.activa then on.enterKey() end end

I.instalar(on, "App Fluidos II")               -- al final: envuelve los eventos ya definidos
