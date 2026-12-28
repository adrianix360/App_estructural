-- modal3d-vistas.lua - Solo para la web: dos ventanas de dibujo, bloqueo del modelo, selección de todo e inversión y unidades.
-- No toca modal3d/src. La app tiene una sola cámara (ui.camara) y un solo resultado visible (Z.r): aquí se guardan los de la
-- ventana que no está activa y se intercambian al activarla o al dibujarla. El modelo y la selección son comunes.
local E, Z, H, C, U = require("ui.estado"), require("ui.lienzo"), require("ui.herramientas"), require("ui.camara"), require("ui.unidades")
local Pn, W = require("ui.paneles"), require("ui.visor")
local fmt = string.format

local CAM = { "modo", "plano", "az", "el", "s", "ox", "oy", "cx", "cy", "cz", "D" }
local V = { otra = nil, nuevo = false }

local function foto()
  local c = {}
  for _, k in ipairs(CAM) do c[k] = C[k] end
  return { cam = c, r = Z.r }
end
local function poner(v)
  for _, k in ipairs(CAM) do C[k] = v.cam[k] end
  C.prep()
  Z.r = v.r
end
local function detener()                            -- la animación es de la ventana que se deja
  H.anim = nil
  if timer then timer.stop() end
  if Z.r then Z.r.fase = nil end
end

-- ------------------------------------------------------------ lo que cambia el modelo vale para las dos ventanas
local al_cambiar, abrir, importar = E.al_cambiar, E.abrir, E.importar
E.al_cambiar = function()
  if al_cambiar then al_cambiar() end
  if V.otra then V.otra.r = nil end
end
E.abrir = function(m) abrir(m); V.nuevo = true end  -- modelo reemplazado: la otra ventana se vuelve a encuadrar
E.importar = function(t)
  local ok = importar(t)
  if ok then V.nuevo = true; if V.otra then V.otra.r = nil end end
  return ok
end

local function modo_valido(m)
  local t = E.m.tipo
  if m == "3D" or t == "3D" then return m end
  return t                                          -- plano XZ o parrilla XY: la única vista plana
end

-- ------------------------------------------------------------ título de la vista
local COMP = { def = "Deformada", N = "Axial", T = "Torsión", V2 = "Cortante 2-2", V3 = "Cortante 3-3", M2 = "Momento 2-2", M3 = "Momento 3-3", reac = "Reacciones" }
local function nombre_vista()
  local m = C.modo
  if m == "3D" then return "Vista 3D" end
  local eje = m == "XY" and "Z" or m == "XZ" and "Y" or "X"
  return (m == "XY" and "Planta XY" or "Elevación " .. m) .. ", " .. eje .. " = " .. U.len(C.plano, 4) .. " " .. U.lu
end
local function contenido()
  local r = Z.r
  if not r then return "Sin deformar" end
  local que = r.que == "lam" and "Láminas " .. tostring(Z.COMP[r.comp or 0]) or COMP[r.que] or tostring(r.que)
  local de
  if FUENTES then local L, k = FUENTES.lista(r); if L and k then de = L[k] end end
  if not de then
    if r.fuente == "modo" then de = E.mod and fmt("Modo %d, T = %.4g s", r.k, E.mod.T[r.k]) or "Modo " .. r.k
    elseif r.fuente == "est" then de = "Sismo estático " .. (r.d == 1 and "X" or "Y")
    elseif r.fuente == "th" then de = "Tiempo-historia " .. ((E.th and E.th.d) == 2 and "Y" or "X")
    else de = "" end
  end
  return que .. (de ~= "" and ", " .. de or "")
end
function API.vista_titulo() return { vista = nombre_vista(), cont = contenido() } end

-- ------------------------------------------------------------ dos ventanas
-- g = { modo, plano, az, el } recordado de la vez anterior (opcional)
function API.dos(si, g)
  if not si then V.otra = nil; return API.suelta() end
  if not V.otra then
    detener()
    local yo = foto()
    g = type(g) == "table" and g or {}
    Z.r = yo.r and E.copia(yo.r) or nil
    H.vista(modo_valido(g.modo or (C.modo ~= "3D" and "3D" or E.m.tipo == "XZ" and "XZ" or "XY")))
    if type(g.az) == "number" and type(g.el) == "number" then C.az, C.el = g.az, g.el end
    if type(g.plano) == "number" and C.modo == g.modo then C.plano = g.plano end
    C.prep()
    API.encuadrar()
    V.otra, V.nuevo = foto(), false
    poner(yo)
  end
  return API.suelta()
end
-- la ventana guardada pasa a ser la activa
function API.ventana_cambia()
  if not V.otra or E.tarea then return API.suelta() end
  detener()
  local yo = foto()
  poner(V.otra)
  V.otra = yo
  H.msg = nil
  if Z.r then H.tool = "sel" end
  return API.suelta()
end
-- dibujo y título de la ventana que no está activa, sin moverle nada a la activa
-- encuadrar: también vuelve a encuadrarla (cambió el tamaño)
function API.ventana_otra(encuadrar)
  if not V.otra or E.tarea then return end
  local yo, tool, pts, hov, hoy = foto(), H.tool, H.pts, H.hov, WEBD.hoy
  poner(V.otra)
  H.tool, H.pts, H.hov = "sel", {}, nil
  local ok, r = pcall(function()
    if V.nuevo then
      V.nuevo, Z.r = false, nil
      H.vista(modo_valido(C.modo))
      encuadrar = true
    end
    if encuadrar then API.encuadrar() end
    if Z.r and Z.r.fuente == "th" and Z.r.i > E.th.n then Z.r.i = 1 end
    local gc = PIZARRA.nueva()
    local sub = Z.pintar(gc, H)
    if Z.r and Z.r.fuente == "modo" then
      local p = E.mod.pm[Z.r.k]
      sub = fmt("Masa efectiva: X %.1f %%, Y %.1f %%", 100 * p[1], 100 * p[2])
    end
    return { L = gc.L, vista = nombre_vista(), cont = contenido(), sub = type(sub) == "string" and sub or nil,
      cam = { modo = C.modo, plano = C.plano, az = C.az, el = C.el } }
  end)
  V.otra = foto()
  poner(yo)
  H.tool, H.pts, H.hov, WEBD.hoy = tool, pts, hov, hoy
  if not ok then error(r, 0) end
  return r
end

-- ------------------------------------------------------------ bloqueo
-- borra los resultados sin tocar el modelo (como desbloquear en SAP)
function API.desbloquear()
  E.an, E.mod, E.sis, E.th, E.lat, E.estat, E.tarea = nil, nil, nil, nil, nil, nil, nil
  H.modelar()
  H.msg = nil
  Z.olvidar()
  if V.otra then V.otra.r = nil end
  W.cerrar()
  return API.suelta()
end

-- ------------------------------------------------------------ selección
local function elegir(invertir)
  H.modelar()
  H.tool, H.msg = "sel", nil
  local m, antes, s = E.m, E.sel, { n = {}, b = {}, l = {} }
  for t, total in pairs({ n = #m.nudos, b = #m.barras, l = #m.laminas }) do
    for i = 1, total do if not (invertir and antes[t][i]) then s[t][i] = true end end
  end
  E.sel = s
  return API.suelta()
end
function API.sel_todo() return elegir(false) end
function API.sel_invertir() return elegir(true) end

-- ------------------------------------------------------------ unidades
function API.unidades_lista()
  local fav, todas = LISTA.de(), LISTA.de()
  for i, s in ipairs({ "kN-m", "tf-m", "kgf-m", "kgf-cm", "N-mm", "kip-ft", "kip-in" }) do fav[i] = s end
  for _, f in ipairs(U.fuerzas) do for _, l in ipairs(U.longitudes) do todas[#todas + 1] = f .. "-" .. l end end
  return { fav = fav, todas = todas }
end
function API.unidades_poner(s)
  U.set(s)
  Pn.unidades()
  H.msg = nil
  return API.suelta()
end
