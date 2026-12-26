platform.apiLevel = '2.4'

-- main.lua - Punto de entrada de App Estructural v2.8 (TI-Nspire CX II CAS).
-- Autor: Adrián Castro Ramírez.
-- Solo cablea los eventos on.* hacia ui.herramientas / ui.dialogo, dibuja con ui.dibujo y
-- guarda/restaura el documento. La logica vive en src/ui/*.lua.
local ED = require("ui.modelo_ed")
local V = require("ui.vista")
local D = require("ui.dialogo")
local P = require("ui.dibujo")
local H = require("ui.herramientas")
local U = require("ui.unidades")
local Res = require("ui.resultados")
local Mem = require("ui.memoria")
local T = require("ui.tema")
local I = require("ui.idioma")

H.init()

local function redraw()
  if platform and platform.window then platform.window:invalidate() end
end

local function tamano()
  local w, h = 318, 212
  local ok, a, b = pcall(function() return platform.window:width(), platform.window:height() end)
  if ok and type(a) == "number" and type(b) == "number" and a > 50 and b > 50 then w, h = a, b end
  return w, h
end

local function aplicar_tamano(w, h)
  P.size(w, h)
  H.resize(w, h)
end

local function registrar_menu()
  if not (toolpalette and toolpalette.register) then return end
  local ej = {}
  for i = 1, #ED.ejemplos do
    local nom = ED.ejemplos[i]
    ej[#ej + 1] = { "Ejemplo: " .. nom, function() H.ejemplo(nom) end }
  end
  local archivo = { "Archivo", { "Nuevo", H.nuevo_menu }, { "Plantillas...", H.plantillas } }
  for i = 1, #ej do archivo[#archivo + 1] = ej[i] end
  archivo[#archivo + 1] = { "Guardar como...", H.guardar_como }
  archivo[#archivo + 1] = { "Abrir...", H.abrir }
  archivo[#archivo + 1] = { "Borrar guardado...", H.borrar_guardado }
  local menu = {
    archivo,
    { "Herramientas",
      { "Seleccionar / mover (S)", function() H.set_tool("sel") end },
      { "Nodo (N)", function() H.set_tool("nodo") end },
      { "Barra (B)", function() H.set_tool("barra") end },
      { "Marco / Cercha (K)", H.alternar_modo },
      { "Apoyo (A)", function() H.set_tool("apoyo") end },
      { "Carga (C)", function() H.set_tool("carga") end },
      { "Resolver (R)", H.resolver },
      { "Coordenadas exactas (X)", H.dialogo_coordenadas },
      { "Deshacer (U)", H.deshacer },
      { "Rehacer (Y)", H.rehacer } },
    { "Vista",
      { "Estructura (1)", function() H.ir("est") end },
      { "Diagramas (2)", function() H.ir("dia") end },
      { "Memoria (3)", function() H.ir("mem") end },
      { "Encuadrar (E)", H.encuadrar },
      { "Acercar (+)", function() H.zoom(1.4) end },
      { "Alejar (-)", function() H.zoom(1 / 1.4) end },
      { "Deformada real / ampliada (0)", H.toggle_def },
      { "Buscar x... (W)", H.buscar_x } },
    { "Ajustes",
      { "Unidades... (Q)", H.menu_unidades },
      { "Tema claro / oscuro...", H.menu_tema },
      { "Idioma / Language", H.menu_idioma },
      { "Rejilla (G)", H.toggle_rejilla },
      { "Grilla X Y...", H.grilla },
      { "Cortante (Timoshenko)...", H.menu_cortante },
      { "Snap... (J)", H.menu_snap },
      { "E, A, I y tipo de barra (P)", H.props_globales },
      { "Convertir todo a cercha", function() H.convertir_todo("cercha") end },
      { "Convertir todo a marco", function() H.convertir_todo("portico") end } },
    { "Ayuda",
      { "Guia rapida (H)", H.ayuda },
      { "Leyenda de signos (L)", H.leyenda },
      { "Acerca de", H.acerca } },
  }
  if I.en then                  -- solo se traduce lo que se ve
    for _, grupo in ipairs(menu) do
      grupo[1] = I.t(grupo[1])
      for i = 2, #grupo do grupo[i][1] = I.t(grupo[i][1]) end
    end
  end
  toolpalette.register(menu)
end
H.al_cambiar_idioma = registrar_menu

function on.construction()
  local w, h = tamano()
  aplicar_tamano(w, h)
  V.encuadrar(ED.m)
  registrar_menu()
  if #ED.m.nodos == 0 then H.preguntar_inicio() end
  redraw()
end

function on.resize(w, h)
  aplicar_tamano(w, h)
  if #ED.m.nodos == 0 then V.encuadrar(ED.m) end
  redraw()
end

function on.paint(gc)
  if I.en then gc = I.gc(gc) end     -- traduce lo que entra a pantalla
  P.pintar(gc, H)
  D.pintar(gc)
end

-- ------------------------------------------------------------------ raton
function on.mouseDown(x, y)
  if D.mouseDown(x, y) then return end
  H.mouseDown(x, y)
end

function on.mouseUp(x, y)
  if D.activo() then return end
  H.mouseUp(x, y)
end

function on.mouseMove(x, y)
  if D.mouseMove(x, y) then return end
  H.mouseMove(x, y)
end

function on.grabDown(x, y)
  if D.activo() then return end
  H.grabDown()
end

-- ----------------------------------------------------------------- teclado
function on.charIn(c)
  if D.charIn(c) then return end
  H.charIn(c)
end

function on.arrowKey(k)
  if D.arrow(k) then return end
  H.arrow(k)
end

function on.enterKey()
  if D.enter() then return end
  H.enter()
end

function on.escapeKey()
  if D.esc() then return end
  H.esc()
end

function on.backspaceKey()
  if D.backspace() then return end
  H.del()
end

function on.deleteKey()
  if D.backspace() then return end
  H.del()
end

function on.tabKey()
  if D.tab() then return end
  H.tab()
end

-- ------------------------------------------------------------- persistencia
function on.save()
  local t = ED.exportar()
  t.cfg = { rejilla = V.rejilla, snap_i = V.snap_i, grilla_on = V.grilla_on, tool = H.tool_prev or H.tool, s = V.s, ox = V.ox, oy = V.oy,
            unidades = U.actual, def_real = Res.def_real and true or false, auto = V.auto and true or false,
            metodo = Mem.id_metodo(), tema = T.oscuro and "oscuro" or "claro", idioma = I.en and "en" or "es" }
  return t
end

function on.restore(t)
  if type(t) ~= "table" then return end
  H.salir_resultados()          -- el documento siempre se reabre en la pestana Estructura
  Mem.reiniciar()
  ED.importar(t)
  H.sel, H.barra_a, H.cadena_sucia, H.pend, H.sug_hecho = nil, nil, false, nil, false
  -- el selector de arranque (modelo vacio) sobra si el documento trae un modelo
  if H.dialogo_inicio and D.activo() == H.dialogo_inicio and (#ED.m.nodos > 0 or ED.m.grilla) then D.cerrar() end
  local c = t.cfg
  T.poner(type(c) == "table" and c.tema == "oscuro")     -- un documento sin tema abre en claro
  local en = type(c) == "table" and c.idioma == "en"      -- y sin idioma, en espanol
  if en ~= I.en then I.poner(en); registrar_menu() end
  if type(c) == "table" then
    if type(c.unidades) == "string" then U.set(c.unidades) end
    if type(c.def_real) == "boolean" then Res.def_real = c.def_real end
    if type(c.metodo) == "string" then Mem.fijar_metodo(c.metodo) end
    Res.unidades_cambiaron()
    if type(c.rejilla) == "boolean" then V.rejilla = c.rejilla end
    if type(c.snap_i) == "number" and V.pasos[c.snap_i] then V.snap_i = c.snap_i end
    if type(c.grilla_on) == "boolean" then V.grilla_on = c.grilla_on end
    if c.tool == "sel" or c.tool == "nodo" or c.tool == "barra" or c.tool == "apoyo" or c.tool == "carga" then
      H.tool = c.tool
    end
    if type(c.s) == "number" and type(c.ox) == "number" and type(c.oy) == "number" and c.s >= V.S_MIN and c.s <= V.S_MAX then
      V.s, V.ox, V.oy = c.s, c.ox, c.oy
      V.auto = (c.auto == true)
    else
      V.encuadrar(ED.m)
    end
  else
    V.encuadrar(ED.m)
  end
  redraw()
end
