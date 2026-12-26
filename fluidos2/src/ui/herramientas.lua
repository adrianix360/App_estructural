-- ui/herramientas.lua - Pantalla de dibujo: menús, teclas, edición del sistema y vista de resultados.
local E = require("ui.estado")
local Z = require("ui.lienzo")
local D = require("ui.dialogo")
local W = require("ui.visor")
local T = require("ui.tema")
local U = require("ui.unidades")
local M = require("core.modelo")
local S = require("core.diseno")
local X = require("core.modulos")
local A = require("ui.app")
local Pn = require("ui.paneles")
local H = { tool = "sel", pts = {}, msg = nil, modo = "lienzo", bib = {} }
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local col = T.col
local SW, SH = 318, 212
local BARRA, PIE, LADO = 16, 15, 18

function H.size(w, h)
  SW, SH = w, h
  Z.x0, Z.y0, Z.w, Z.h = 0, BARRA, w - LADO, h - BARRA - PIE
  D.size(w, h); W.size(w, h)
end
local function aviso(s) H.msg = s; E.pintar() end
H.aviso, Pn.aviso = aviso, aviso
local aplicar = Pn.aplicar

-- ------------------------------------------------------------ cálculo y vista de resultados
function H.modelar() Z.r = nil; E.pintar() end
function H.con_analisis(fn)
  if E.r then return fn() end
  if #E.m.tramos == 0 then return aviso("Dibuje primero el sistema (B: tubo) o abra un ejemplo") end
  E.lanzar("Calculando", E.f_analisis, function() fn() end)
end
function H.ver()
  H.tool, H.pts = "sel", {}
  Z.r = Z.r or { t = H.mt or "Q", n = H.mn or "H" }
  E.pintar()
end
function H.calcular()
  local nuevo = not E.r
  H.con_analisis(function()
    H.ver()
    if not nuevo then return end
    local _, ok = S.restricciones(E.mr, E.r)
    if #E.r.av > 0 then aviso(E.r.av[1]) elseif not ok then aviso("No se cumple alguna restricción: vea las tablas (T)")
    elseif #(E.r.inc or {}) > 0 then local q = E.r.inc[1]; aviso(Pn.nom_q(q[1]) .. " = " .. U.t(({ H = "long", z = "long", q = "caudal", pg = "pres", D = "diam", L = "long", qr = "caudal", P = "pot" })[q[1].c] or q[1].c == "ru" and E.m.op.ley < 4 and "rug" or nil, q[2], 5) .. (#E.r.inc > 1 and "  y " .. #E.r.inc - 1 .. " más (T)" or "")) end
  end)
end
function H.magnitud(t) H.mt = t; H.con_analisis(function() H.ver(); Z.r.t = t end) end
function H.nodal(n) H.mn = n; H.con_analisis(function() H.ver(); Z.r.n = n end) end
local function res(fn) return function() H.con_analisis(function() H.ver(); fn() end) end end

-- ------------------------------------------------------------ dibujo
local function enganchar(x, y)                              -- nudo { x, y, n }, tubo { x, y, nil, k } o rejilla
  local t, id = Z.tocar(x, y)
  if t == "n" then local o = E.m.nudos[id]; return { o.x, o.y, id } end
  local wx, wy = Z.inv(x, y)
  if t == "t" and E.m.tramos[id].t == "tubo" then
    local q = E.m.tramos[id]
    local a, b = E.m.nudos[q.i], E.m.nudos[q.j]
    local d = (b.x - a.x) ^ 2 + (b.y - a.y) ^ 2
    local f = max(0.05, min(0.95, floor(((wx - a.x) * (b.x - a.x) + (wy - a.y) * (b.y - a.y)) / d * 20 + 0.5) / 20))
    return { a.x + f * (b.x - a.x), a.y + f * (b.y - a.y), nil, id }
  end
  local h = Z.cam.s >= 30 and 0.5 or Z.cam.s < 6 and 2 or 1
  local gx, gy = floor(wx / h + 0.5) * h, floor(wy / h + 0.5) * h
  for n, o in ipairs(E.m.nudos) do if abs(o.x - gx) + abs(o.y - gy) < 1e-6 then return { gx, gy, n } end end
  return { gx, gy }
end
local function nudo_en(p, t)                                -- id del nudo del punto; lo crea si no está
  if p[3] then return p[3] end
  if p[4] then return M.partir(E.m, p[4], p[1], p[2]) end
  return M.nudo(E.m, p[1], p[2], t or "N")
end
local NOMT = { bomba = "Bomba", turbina = "Turbina", valvula = "Válvula" }
-- máquina dentro de un tubo: lo parte en dos y conserva su longitud y sus accesorios
local function insertar(k, x, y, tipo, o)
  local m = E.m
  local t = m.tramos[k]
  local a, b = m.nudos[t.i], m.nudos[t.j]
  local L, d = t.L, ((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2) ^ 0.5
  local ux, uy, e = (b.x - a.x) / d, (b.y - a.y) / d, min(1, d / 6)
  local s = max(e * 1.2, min(d - e * 1.2, (x - a.x) * ux + (y - a.y) * uy))
  local n2 = M.partir(m, k, a.x + ux * (s + e), a.y + uy * (s + e))
  local n1 = M.partir(m, k, a.x + ux * (s - e), a.y + uy * (s - e))
  local me = #m.tramos                                       -- pieza que ocupa la máquina
  local q = m.tramos[me]
  local r, z = L / (L - q.L), m.nudos[n1].z
  for _, c in ipairs(q.ac) do c.s = 1; t.ac[#t.ac + 1] = c end
  t.qr = t.qr + q.qr; M.K(t)
  local a1, a2 = m.nudos[n1], m.nudos[n2]
  a2.z, a1.nom, a2.nom = z, a2.nom, a1.nom
  M.borrar(m, {}, { [me] = true })
  for _, c in ipairs({ k, me - 1 }) do local w = m.tramos[c]; for _, v in ipairs(w.v) do v[1] = v[1] * r end; w.L = w.L * r end
  return M.tramo(m, n1, n2, tipo, o)
end
local function poner(p)
  local t = H.tool
  if t == "nudo" or t == "tanque" then
    if t == "nudo" and p[3] then return aviso("Ya hay un nudo ahí") end
    local n
    aplicar(function() n = nudo_en(p, t == "tanque" and H.tipo or "N"); if t == "tanque" then Pn.convertir(E.m, n, H.tipo) end end)
    E.sin_sel(); E.sel.n[n] = true
    return aviso(Pn.nn(n) .. ": ENTER cambia sus datos")
  end
  if t == "mover" then
    local q = H.pts[1]
    if not q then if p[3] then H.pts[1] = p else aviso("Haga clic en el nudo que va a mover") end return end
    H.pts = {}
    if p[3] then return aviso("Ya hay un nudo ahí") end
    return aplicar(function() local o = E.m.nudos[q[3]]; o.x, o.y = p[1], p[2] end)
  end
  local maq = t ~= "tubo"
  if maq and #H.pts == 0 and p[4] then
    local k
    aplicar(function() k = insertar(p[4], p[1], p[2], t, H.def) end)
    E.sin_sel(); E.sel.t[k] = true; H.tool = "sel"
    return aviso(NOMT[t] .. " " .. E.m.tramos[k].nom .. " puesta en el tubo: ENTER cambia sus datos")
  end
  local q = H.pts[1]
  if not q then H.pts[1] = p; return end
  if q[3] and q[3] == p[3] or abs(q[1] - p[1]) + abs(q[2] - p[2]) < 1e-6 then return end
  local k, b
  aplicar(function()
    local a = nudo_en(q)
    if p[4] and q[4] == p[4] then p = { p[1], p[2], nil, select(2, Z.tocar(Z.p(p[1], p[2]))) } end   -- el tubo ya se partió
    b = nudo_en(p)
    k = M.tramo(E.m, a, b, t, maq and H.def or H.ult)
  end)
  E.sin_sel(); E.sel.t[k] = true
  if maq then H.pts, H.tool = {}, "sel"; aviso(NOMT[t] .. " " .. E.m.tramos[k].nom .. ": ENTER cambia sus datos")
  else local o = E.m.nudos[b]; H.pts = o.t == "N" and { { o.x, o.y, b } } or {}; aviso("Tubo " .. E.m.tramos[k].nom .. " listo. Siga, o ESC y ENTER para sus datos") end
end
local function resumen()
  local t, n, k = E.cuantos()
  if t == 1 then
    if n == 1 then return Pn.nn(E.lista("n")[1]) .. "  (ENTER: datos)" end
    local q = E.m.tramos[E.lista("t")[1]]
    return ({ tubo = "Tubo", bomba = "Bomba", turbina = "Turbina", valvula = "Válvula" })[q.t] .. " " .. q.nom .. "  (ENTER: datos)"
  end
  return t == 0 and "Nada seleccionado" or (n > 0 and n .. " nudo(s)" or "") .. (n > 0 and k > 0 and ", " or "") .. (k > 0 and k .. " tramo(s)" or "")
end
function H.set_tool(t, tipo, def)
  if Z.r then H.modelar() end
  H.tool, H.pts, H.msg, H.tipo, H.def = t, {}, nil, tipo, def
  E.pintar()
end
function H.tanques()
  local O = { "T", "P", "L", "R" }
  D.menu({ titulo = "Poner", items = { "Tanque o embalse", "Tanque presurizado", "Nivel libre o chimenea", "Cámara rompe presión" }, elegir = function(i) H.set_tool("tanque", O[i]) end })
end
function H.maquinas()
  D.menu({ titulo = "Poner", items = { "Bomba", "Turbina", "Válvula con pérdida K", "Válvula antirretorno", "Reductora de presión", "Control de caudal" }, elegir = function(i)
    if i <= 2 then H.set_tool(i == 1 and "bomba" or "turbina") else H.set_tool("valvula", nil, { tv = i - 2, K = i == 3 and 5 or i == 4 and 2.5 or 0 }) end
  end })
end
function H.menu_sel()
  D.menu({ titulo = "Seleccionar", items = { "Todo", "Todos los tubos", "Todos los nudos", "Tanques y descargas", "Bombas, turbinas y válvulas", "Nada" }, elegir = function(i)
    if Z.r then H.modelar() end
    E.sin_sel()
    for k, t in ipairs(E.m.tramos) do if i == 1 or i == 2 and t.t == "tubo" or i == 5 and t.t ~= "tubo" then E.sel.t[k] = true end end
    for n, o in ipairs(E.m.nudos) do if i == 1 or i == 3 and o.t == "N" or i == 4 and o.t ~= "N" then E.sel.n[n] = true end end
    aviso(resumen())
  end })
end
function H.borrar()
  if Z.r then H.modelar() end
  if E.cuantos() == 0 then return aviso("Seleccione qué borrar") end
  aplicar(function() M.borrar(E.m, E.copia(E.sel.n), E.copia(E.sel.t)); E.sin_sel() end, "Borrado (U deshace)")
end
local function editar(fn) return function() if Z.r then H.modelar() end; fn() end end
function H.invertir()
  local l = E.lista("t")
  if #l == 0 then return aviso("Seleccione tramos") end
  aplicar(function() for _, k in ipairs(l) do M.invertir(E.m.tramos[k]) end end, "Sentido invertido")
end
function H.cerrar()
  local l = E.lista("t")
  if #l == 0 then return aviso("Seleccione tramos") end
  local c = not E.m.tramos[l[1]].cer
  aplicar(function() for _, k in ipairs(l) do E.m.tramos[k].cer = c or nil end end, c and "Cerrado: no pasa agua" or "Abierto")
end

-- ------------------------------------------------------------ archivo, vista y herramientas
local function abrir(m) H.modelar(); E.abrir(m); H.tool, H.pts, H.ult = "sel", {}, nil; Z.encuadrar() end
function H.nuevo() local o, c = E.m.op, E.m.com; local m = M.nuevo(); m.op, m.com = E.copia(o), E.copia(c); abrir(m); H.set_tool("tubo") end
function H.ejemplos()
  local it = {}
  for i, e in ipairs(M.ej) do it[i] = e[1] end
  D.menu({ titulo = "Ejemplos", items = it, ancho = 290, elegir = function(i) abrir(M.ejemplo(i)) end })
end
function H.guardar()
  D.form({ titulo = "Guardar en la biblioteca", campos = { { id = "n", etq = "Nombre", tipo = "texto", valor = E.m.nom, largo = 30 } }, aceptar = function(v)
    if v.n == "" then return "Escriba un nombre" end
    E.m.nom = v.n
    local p = #H.bib + 1
    for i, b in ipairs(H.bib) do if b.nom == v.n then p = i end end
    H.bib[p] = E.copia(E.m)
    if document and document.markChanged then document.markChanged() end
    D.aviso("Sistema guardado. Guarde el documento (ctrl S) para conservarlo.")
  end })
end
local function biblioteca(tit, fn)
  if #H.bib == 0 then return aviso("La biblioteca está vacía") end
  local it = {}
  for i, b in ipairs(H.bib) do it[i] = b.nom end
  D.menu({ titulo = tit, items = it, elegir = fn })
end
function H.abrir() biblioteca("Abrir", function(i) abrir(M.completar(E.copia(H.bib[i]))) end) end
function H.borrar_bib() biblioteca("Borrar de la biblioteca", function(i) table.remove(H.bib, i); if document and document.markChanged then document.markChanged() end end) end
function H.unidades()
  local it = {}
  for i, s in ipairs(U.nombres) do it[i] = s end
  it[5] = "Combinar unidades..."
  local function listo() W.cerrar(); A.cambio_unidades(); if document and document.markChanged then document.markChanged() end; E.pintar() end
  D.menu({ titulo = "Unidades", items = it, sel = U.i > 0 and U.i or 5, ancho = 280, elegir = function(i)
    if i < 5 then U.set(i); return listo() end
    local c = {}
    for k, g in ipairs(U.MAG) do local o = {}; for j, u in ipairs(g[3]) do o[j] = u[1] end; c[k] = { id = k, etq = g[2], tipo = "opcion", opciones = o, valor = U.sel[k] } end
    D.form({ titulo = "Una unidad por magnitud", campos = c, aceptar = function(v) U.poner(v); listo() end })
  end })
end
A.menu_unidades = H.unidades
function H.tema() T.poner(not T.oscuro); if document and document.markChanged then document.markChanged() end; E.pintar() end
function H.modulos() H.modo = "herr"; E.pintar() end
function H.modulo(id) A.abrir(id); H.modulos() end
A.cerrar = function() H.modo = "lienzo"; E.pintar() end
function H.guia()
  D.texto("Guía rápida", { "1. Dibuje: B tubo, K tanque, D descarga,", "   M máquina o válvula, N nudo.", "   Un clic en un tubo lo parte o mete ahí", "   la bomba. ESC termina el trazo.", "2. Clic selecciona; ENTER abre los datos.",
    "   Las distancias del dibujo no cuentan:", "   valen la longitud y las cotas escritas.", "3. R calcula. Con resultados: Q, V, H, F y E", "   cambian lo que se ve en los tubos, P la", "   carga o la presión. Clic: detalle.", "4. L perfil con línea de energía, T tablas,", "   G gradiente, X procedimiento.",
    "5. Para hallar un nivel o un diámetro:", "   selecciónelo, I (incógnita); luego el", "   tramo o nudo con el dato, C (condición).", "J abre las herramientas (canales, golpe de", "ariete, Moody...). U deshace, ESC vuelve." })
end
function H.opciones() if Z.r then H.modelar() end; Pn.opciones() end
H.menus = {
  { "Archivo", { { "Nuevo", H.nuevo }, { "Ejemplos...", H.ejemplos, "0" }, { "Guardar en biblioteca...", H.guardar }, { "Abrir de biblioteca...", H.abrir }, { "Borrar de biblioteca...", H.borrar_bib }, { "Guía rápida", H.guia }, { "Acerca de", A.acerca } } },
  { "Dibujar", { { "Seleccionar", function() H.set_tool("sel") end, "S" }, { "Selección por ventana", function() H.set_tool("vent") end, "W" }, { "Seleccionar por tipo...", H.menu_sel }, { "Tubo", function() H.set_tool("tubo") end, "B" }, { "Nudo", function() H.set_tool("nudo") end, "N" }, { "Tanque...", H.tanques, "K" },
    { "Descarga libre", function() H.set_tool("tanque", "D") end, "D" }, { "Bomba, turbina o válvula...", H.maquinas, "M" }, { "Mover nudo", function() H.set_tool("mover") end }, { "Borrar selección", H.borrar }, { "Deshacer", function() if not E.deshacer() then aviso("Nada que deshacer") end end, "U" }, { "Rehacer", function() if not E.rehacer() then aviso("Nada que rehacer") end end, "Y" } } },
  { "Definir", { { "Datos de la selección...", editar(Pn.editar), "ENTER" }, { "Accesorios (K)...", editar(Pn.accesorios), "A" }, { "Vértices del perfil...", editar(Pn.vertices) }, { "Cambiar tipo de nudo...", editar(Pn.tipo_nudo) }, { "Invertir sentido", editar(H.invertir) }, { "Abrir o cerrar tramo", editar(H.cerrar) }, { "Fórmula, agua y altitud...", H.opciones, "O" } } },
  { "Condic.", { { "Incógnita...", editar(Pn.incognita), "I" }, { "Condición...", editar(Pn.condicion), "C" }, { "Restricción...", editar(Pn.restriccion) }, { "Ver, cambiar o quitar...", editar(Pn.lista), "Z" }, { "Pasar lo hallado a datos", Pn.pasar }, { "Diámetros comerciales...", editar(Pn.comerciales) }, { "Diseñar con comerciales", editar(Pn.disenar) }, { "Escenarios...", editar(Pn.escenarios) }, { "Barrido de un dato...", editar(Pn.barrido) } } },
  { "Análisis", { { "Calcular", H.calcular, "R" }, { "Procedimiento", res(Pn.procedimiento), "X" }, { "Gradiente (matrices)", res(Pn.gradiente), "G" }, { "Hardy Cross", res(Pn.hardy) }, { "Cornish (nudos)", res(Pn.cornish) }, { "Tablas y avisos", res(function() Pn.tablas() end), "T" }, { "Perfil y líneas de energía", res(function() Pn.perfil() end), "L" }, { "Perfil entre dos nudos...", res(Pn.extremos) },
    { "Moody del sistema", res(Pn.moody) }, { "Presión mínima y cavitación", res(Pn.minimos) } } },
  { "Ver", { { "Caudal", function() H.magnitud("Q") end }, { "Velocidad", function() H.magnitud("V") end }, { "Pérdida", function() H.magnitud("h") end }, { "Factor f", function() H.magnitud("f") end }, { "Reynolds", function() H.magnitud("Re") end }, { "Carga H en nudos", function() H.nodal("H") end }, { "Presión en nudos", function() H.nodal("p") end },
    { "Datos en el dibujo sí / no", function() Z.v.datos = not Z.v.datos; H.modelar() end }, { "Encuadrar", Z.encuadrar, "5" }, { "Unidades...", H.unidades }, { "Tema claro / oscuro", H.tema } } },
  { "Herram.", { { "Todas...", H.modulos, "J" } } },
}
for i, f in ipairs(X.fam) do
  H.menus[7][2][i + 1] = { f[1] .. "...", function()
    local it = {}
    for k = 2, #f do it[k - 1] = X.m[f[k]].nom end
    D.menu({ titulo = f[1], items = it, elegir = function(k) H.modulo(f[k + 1]) end })
  end }
end
local TEC = {}
for _, g in ipairs(H.menus) do for _, q in ipairs(g[2]) do if q[3] and #q[3] == 1 then TEC[q[3]:lower()] = q[2] end end end
local TECR = { q = function() H.magnitud("Q") end, v = function() H.magnitud("V") end, h = function() H.magnitud("h") end, f = function() H.magnitud("f") end, e = function() H.magnitud("Re") end, p = function() H.nodal(Z.r.n == "H" and "p" or "H") end }
H.TEC, H.TECR = TEC, TECR
local ICO = { { "S", "sel" }, { "W", "vent" }, { "B", "tubo" }, { "N", "nudo" }, { "K", "tanque" }, { "D", "tanque" }, { "M", "maq" } }
local ICOR = { { "Q", "Q" }, { "V", "V" }, { "H", "h" }, { "F", "f" }, { "E", "Re" }, { "P", "p" } }

-- ------------------------------------------------------------ pintar
local function pinta_menu(gc)
  local it = H.menus[H.menu][2]
  gc:setFont("sansserif", "r", 9)
  local w = 60
  for i = 1, #it do w = max(w, gc:getStringWidth(it[i][1]) + (it[i][3] and 34 or 14)) end
  local x = max(0, min(H.mx[H.menu][1], SW - w - 2))
  local fh = min(15, floor((SH - BARRA - 4) / #it))
  H.mrect = { x, BARRA, w, fh }
  col(gc, 120, 120, 135); gc:fillRect(x + 2, BARRA + 2, w, fh * #it + 2)
  col(gc, 255, 255, 255); gc:fillRect(x, BARRA, w, fh * #it + 2)
  for i = 1, #it do
    local y = BARRA + 1 + (i - 1) * fh
    if i == H.mi then col(gc, 0, 90, 190); gc:fillRect(x, y, w, fh); T.fijo(gc, 255, 255, 255) else col(gc, 20, 20, 20) end
    gc:drawString(it[i][1], x + 6, y, "top")
    if it[i][3] then
      if i ~= H.mi then col(gc, 140, 140, 152) end
      gc:drawString(it[i][3], x + w - gc:getStringWidth(it[i][3]) - 5, y, "top")
    end
  end
  col(gc, 0, 70, 140); gc:drawRect(x, BARRA, w, fh * #it + 2)
end
local function boton(gc, y, s, act)
  if act then col(gc, 0, 90, 190) else col(gc, 255, 255, 255) end
  gc:fillRect(SW - LADO + 1, y, 16, 16)
  col(gc, 150, 155, 170); gc:drawRect(SW - LADO + 1, y, 16, 16)
  if act then T.fijo(gc, 255, 255, 255) else col(gc, 0, 70, 140) end
  gc:setFont("sansserif", "b", 9); gc:drawString(s, SW - LADO + 5, y + 1, "top")
end


local function leyenda(gc)
  local r = Z.r
  local mt = Z.MT[r.t]
  local a, b = Z.rango(r.t)
  local s = mt[1] .. (mt[2] and " (" .. U.et(mt[2]) .. ")" or "") .. "    Nudos: " .. Z.MN[r.n][1] .. " (" .. U.et(Z.MN[r.n][2]) .. ")"
  gc:setFont("sansserif", "r", 9)
  col(gc, 255, 255, 255); gc:fillRect(0, BARRA, max(gc:getStringWidth(s) + 8, 190), 24)
  col(gc, 0, 80, 160); gc:drawString(s, 4, BARRA, "top")
  gc:setFont("sansserif", "r", 7)
  if a <= b then
    local x = 4
    local t = U.n(mt[2], a, 3)
    col(gc, 55, 55, 68); gc:drawString(t, x, BARRA + 13, "top"); x = x + gc:getStringWidth(t) + 4
    for i = 0, 4 do local c = Z.color(i, 0, 4); col(gc, c[1], c[2], c[3]); gc:fillRect(x, BARRA + 16, 16, 5); x = x + 16 end
    col(gc, 55, 55, 68); gc:drawString(U.n(mt[2], b, 3), x + 4, BARRA + 13, "top")
  end
end
function H.pintar(gc)
  if H.modo == "herr" then return A.pintar(gc) end
  if W.activo() then W.pintar(gc); H.espera(gc); D.pintar(gc); return end
  Z.pintar(gc)
  if not Z.r and H.tool ~= "sel" then
    for i = 1, #H.pts do local x, y = Z.p(H.pts[i][1], H.pts[i][2]); col(gc, 0, 105, 230); gc:drawRect(x - 4, y - 4, 8, 8) end
    if H.hov then
      local hx, hy = H.hov[5] or 0, H.hov[6] or 0
      if not H.hov[5] then hx, hy = Z.p(H.hov[1], H.hov[2]) end
      col(gc, 225, 100, 0)
      if #H.pts > 0 then
        local x, y = Z.p(H.pts[1][1], H.pts[1][2])
        if H.tool == "vent" then gc:drawRect(min(x, hx), min(y, hy), abs(hx - x), abs(hy - y)) else gc:drawLine(x, y, hx, hy) end
      end
      if H.tool ~= "vent" then gc:drawArc(hx - 5, hy - 5, 10, 10, 0, 360) end
    end
  end
  if Z.r and E.r then leyenda(gc)
  elseif #E.m.nudos == 0 then gc:setFont("sansserif", "r", 9); col(gc, 90, 90, 110); gc:drawString("Dibuje un tubo con dos clics, o abra un ejemplo (0)", 14, BARRA + 4, "top") end
  col(gc, 0, 70, 140); gc:fillRect(0, 0, SW, BARRA)
  gc:setFont("sansserif", "r", 9)
  H.mx = {}
  local x, anc, tot = 2, {}, 0
  for k = 1, #H.menus do anc[k] = gc:getStringWidth(H.menus[k][1]); tot = tot + anc[k] end
  local sep = max(2, floor((SW - 4 - tot) / #H.menus))
  for k = 1, #H.menus do
    H.mx[k] = { x, anc[k] + sep }
    if k == H.menu then T.fijo(gc, 90, 150, 235); gc:fillRect(x, 0, anc[k] + sep, BARRA) end
    T.fijo(gc, 255, 255, 255); gc:drawString(H.menus[k][1], x + floor(sep / 2), 1, "top")
    x = x + anc[k] + sep
  end
  col(gc, 236, 238, 244); gc:fillRect(SW - LADO, BARRA, LADO, SH - BARRA)
  for i, q in ipairs(Z.r and ICOR or ICO) do
    local a = q[2]
    local act
    if Z.r then act = Z.r.t == a or a == "p" and Z.r.n == "p"
    elseif a == "maq" then act = NOMT[H.tool] ~= nil
    else act = H.tool == a and (a ~= "tanque" or (q[1] == "D") == (H.tipo == "D")) end
    boton(gc, BARRA + 3 + (i - 1) * 18, q[1], act)
  end
  for i, s in ipairs({ "+", "-", "R" }) do boton(gc, SH - 54 + (i - 1) * 18, s) end
  col(gc, 226, 229, 236); gc:fillRect(0, SH - PIE, SW - LADO, PIE)
  local s = H.msg
  if not s then
    if Z.r then s = "Clic: detalle  L: perfil  T: tablas  ESC: editar"
    elseif H.hov and H.hov[4] and NOMT[H.tool] and #H.pts == 0 then s = "Clic: poner en el tubo " .. E.m.tramos[H.hov[4]].nom
    elseif H.tool == "tubo" then s = #H.pts == 0 and "Tubo: haga clic donde empieza" or "Tubo: haga clic donde termina. ESC corta"
    elseif H.tool == "nudo" then s = "Nudo: haga clic donde va"
    elseif H.tool == "tanque" then s = Pn.TIPN[H.tipo] .. ": haga clic donde va"
    elseif H.tool == "mover" then s = #H.pts == 0 and "Mover: haga clic en el nudo" or "Mover: haga clic en el lugar nuevo"
    elseif H.tool == "vent" then s = #H.pts == 0 and "Ventana: primera esquina" or "Ventana: esquina opuesta"
    elseif NOMT[H.tool] then s = NOMT[H.tool] .. (#H.pts == 0 and ": clic en un tubo, o en su entrada" or ": clic en su salida")
    else s = E.cuantos() > 0 and resumen() or #E.m.nudos == 0 and "B: dibujar tubo   0: ejemplos" or E.m.nom .. ".  R: calcular" end
  end
  gc:setFont("sansserif", "r", 9); col(gc, 55, 55, 68)
  local an = SW - LADO - 8
  if gc:getStringWidth(s) > an then gc:setFont("sansserif", "r", 7) end
  while #s > 1 and gc:getStringWidth(s) > an do s = s:gsub("[^\128-\191][\128-\191]*$", "") end
  gc:drawString(s, 4, SH - PIE + 1, "top")
  H.espera(gc)
  if H.menu then pinta_menu(gc) end
  D.pintar(gc)
end
function H.espera(gc)
  if not E.tarea then return end
  col(gc, 247, 247, 252); gc:fillRect(60, 84, 190, 44); col(gc, 0, 70, 140); gc:drawRect(60, 84, 190, 44)
  gc:setFont("sansserif", "r", 9); gc:drawString(E.tarea.txt .. "...", 68, 88, "top")
  col(gc, 200, 204, 215); gc:fillRect(68, 104, 174, 6)
  col(gc, 0, 90, 190); gc:fillRect(68, 104, floor(174 * max(0, min(1, E.avance or 0))), 6)
  gc:setFont("sansserif", "r", 7); col(gc, 55, 55, 68); gc:drawString("ESC cancela", 68, 113, "top")
end

-- ------------------------------------------------------------ eventos
local function usar_menu(i)
  local it = H.menus[H.menu][2][i]
  H.menu = nil
  if it then H.msg = nil; it[2]() end
  E.pintar()
end
local function en_menu(x) for k = 1, #(H.mx or {}) do if x >= H.mx[k][1] and x < H.mx[k][1] + H.mx[k][2] then return k end end end
function H.mouseDown(x, y)
  if E.tarea then return end
  H.msg = nil
  if y < BARRA then
    local k = en_menu(x)
    H.menu, H.mi = k ~= H.menu and k or nil, 1
    return E.pintar()
  end
  if H.menu then
    local r = H.mrect
    if r and x >= r[1] and x < r[1] + r[3] and y >= r[2] then
      local i = floor((y - r[2] - 1) / r[4]) + 1
      if H.menus[H.menu][2][i] then return usar_menu(i) end
    end
    H.menu = nil
    return E.pintar()
  end
  if x >= SW - LADO then
    if y >= SH - 54 then H.charIn(({ "+", "-", "r" })[min(3, floor((y - SH + 54) / 18) + 1)])
    else local q = (Z.r and ICOR or ICO)[floor((y - BARRA - 3) / 18) + 1]; if q then H.charIn(q[1]:lower()) end end
    return
  end
  if y >= SH - PIE then return E.pintar() end
  if Z.r then
    local t, id = Z.tocar(x, y)
    if t == "n" then Pn.nudo(id) elseif t == "t" then Pn.tramo(id) end
    return E.pintar()
  end
  if H.tool == "sel" then
    local t, id = Z.tocar(x, y)
    if t then E.sel[t][id] = not E.sel[t][id] or nil else E.sin_sel() end
  elseif H.tool == "vent" then
    local wx, wy = Z.inv(x, y)
    if #H.pts == 0 then H.pts = { { wx, wy } }
    else
      local q = H.pts[1]
      local x0, x1, y0, y1 = min(wx, q[1]), max(wx, q[1]), min(wy, q[2]), max(wy, q[2])
      local den = {}
      for n, o in ipairs(E.m.nudos) do if o.x >= x0 and o.x <= x1 and o.y >= y0 and o.y <= y1 then den[n], E.sel.n[n] = true, true end end
      for k, b in ipairs(E.m.tramos) do if den[b.i] and den[b.j] then E.sel.t[k] = true end end
      H.pts, H.tool = {}, "sel"
      aviso(resumen())
    end
  else poner(enganchar(x, y)) end
  E.pintar()
end
function H.mouseMove(x, y)
  if E.tarea then return end
  if H.menu then
    local r = H.mrect
    if y < BARRA then local k = en_menu(x); if k and k ~= H.menu then H.menu, H.mi = k, 1; E.pintar() end
    elseif r and x >= r[1] and x < r[1] + r[3] then local i = floor((y - r[2] - 1) / r[4]) + 1; if H.menus[H.menu][2][i] and i ~= H.mi then H.mi = i; E.pintar() end end
    return
  end
  if Z.r or H.tool == "sel" then H.hov = nil; return end
  if y < BARRA or y > SH - PIE or x > SW - LADO then if H.hov then H.hov = nil; E.pintar() end return end
  local h
  if H.tool == "vent" then h = { 0, 0, nil, nil, x, y } else h = enganchar(x, y) end
  local o = H.hov
  if not o or h[1] ~= o[1] or h[2] ~= o[2] or h[5] ~= o[5] or h[6] ~= o[6] then H.hov = h; E.pintar() end
end
function H.charIn(ch)
  if E.tarea then return end
  H.menu, H.msg = nil, nil
  ch = ch:lower()
  if ch == "+" then Z.zoom(1.25) elseif ch == "-" or ch == "\226\136\146" then Z.zoom(0.8)
  else local f = Z.r and TECR[ch] or TEC[ch]; if f then f() end end
  E.pintar()
end
function H.arrow(k)
  if E.tarea then return end
  if H.menu then
    local n = #H.menus[H.menu][2]
    if k == "up" then H.mi = (H.mi - 2) % n + 1 elseif k == "down" then H.mi = H.mi % n + 1
    else H.menu, H.mi = (H.menu - 1 + (k == "right" and 1 or -1)) % #H.menus + 1, 1 end
  else local d = { left = { 20, 0 }, right = { -20, 0 }, up = { 0, 20 }, down = { 0, -20 } }; Z.mover(d[k][1], d[k][2]) end
  E.pintar()
end
function H.enter()
  if E.tarea then return end
  H.msg = nil
  if H.menu then return usar_menu(H.mi) end
  if Z.r then Pn.tablas() else Pn.editar() end
end
function H.esc()
  if E.tarea then E.cancelar(); timer.stop()
  elseif H.menu then H.menu = nil
  elseif Z.r then H.modelar()
  elseif #H.pts > 0 then H.pts = {}
  elseif H.tool ~= "sel" then H.tool = "sel"
  else E.sin_sel() end
  H.msg, H.hov = nil, nil
  E.pintar()
end
function H.tab()
  if E.tarea then return end
  if Z.r then for i, q in ipairs(Z.OT) do if q == Z.r.t then return H.magnitud(Z.OT[i % #Z.OT + 1]) end end end
  local L = {}                                               -- sin ratón: pasa por los elementos
  for n in ipairs(E.m.nudos) do L[#L + 1] = { "n", n } end
  for k in ipairs(E.m.tramos) do L[#L + 1] = { "t", k } end
  if #L == 0 then return end
  local p = 0
  for i, q in ipairs(L) do if E.sel[q[1]][q[2]] then p = i end end
  E.sin_sel(); p = L[p % #L + 1]; E.sel[p[1]][p[2]] = true
  H.msg = nil
  E.pintar()
end
function H.del() if not E.tarea then H.borrar() end end
function H.contexto() if not E.tarea then H.menu, H.mi = not H.menu and 1 or nil, 1; E.pintar() end end
function H.timer() if E.tarea then E.seguir() end; if not E.tarea then timer.stop() end end

E.al_cambiar = function() Z.r = nil end
E.al_error = function(e)
  if e.nudo or e.tramo then E.sin_sel() end
  if e.nudo then E.sel.n[e.nudo] = true end
  if e.tramo then E.sel.t[e.tramo] = true end
  D.aviso(e.msg, "No se calculó")
end
return H
