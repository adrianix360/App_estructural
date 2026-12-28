-- Pruebas de web/fuente/modal3d-vistas.lua sobre el motor ya armado (correr antes construir.py).
-- Desde la raíz del repo: lua5.1 web/fuente/pruebas/vistas.lua
package.path = "modal3d/tests/?.lua;" .. package.path
local T = require("util")
dofile("web/fuente/comun.lua")
local f = assert(io.open("web/modal3d/motor.json", "rb"))
local lua = JSON.dec(f:read("*a")).lua; f:close()
assert(loadstring(lua, "motor"))()
MEDIR = function(s, t) return #s * t * 0.5 end
local E, M, Z, H, C, U = require("ui.estado"), require("core.modelo"), require("ui.lienzo"), require("ui.herramientas"), require("ui.camara"), require("ui.unidades")
API.medida(500, 500)

local CAM = { "modo", "plano", "az", "el", "s", "ox", "oy", "cx", "cy", "cz", "D" }
local function camara() local c = {} for _, k in ipairs(CAM) do c[#c + 1] = tostring(C[k]) end return table.concat(c, " ") end
local function calcula(g, it) local s = API.menu(g, it); while s.tarea do s = API.seguir() end return s end
local function edificio()
  H.modelar()
  E.abrir(M.edificio({ nx = 2, ny = 2, np = 3, lx = 6, ly = 5, h = 3, h1 = 3.5, cm = 3, cv = 2 }))
  H.vista("3D"); API.encuadrar()
end

-- (a) cada ventana con su cámara y su contenido
edificio()
calcula("Result.", "Momento M3")
local r1, c1 = Z.r, camara()
API.dos(true)
T.ok(Z.r == r1 and camara() == c1, "(a) abrir la segunda no mueve la activa")
local o = API.ventana_otra()
T.ok(o and o.L and #o.L > 0 and o.cam.modo == "XY" and o.cont == "Momento 3-3, Caso CP", "(a) la segunda sale en planta con el mismo resultado: " .. tostring(o and o.cont))
T.ok(Z.r == r1 and camara() == c1, "(a) dibujarla no mueve la activa")
T.ok(API.vista_titulo().vista == "Vista 3D", "(a) título 3D")
API.ventana_cambia()
T.ok(C.modo == "XY" and Z.r and Z.r.que == "M3", "(a) al activar, su cámara y su resultado")
T.ok(API.vista_titulo().vista:match("^Planta XY, Z = [%d.]+ m$"), "(a) título de planta: " .. API.vista_titulo().vista)
API.modelar()                                    -- sin deformar en la segunda
T.ok(Z.r == nil and E.an ~= nil, "(a) sin deformar conserva los resultados calculados")
T.ok(API.vista_titulo().cont == "Sin deformar", "(a) título sin deformar")
H.vista("XZ"); API.encuadrar()
local c2 = camara()
T.ok(API.ventana_otra().cont == "Momento 3-3, Caso CP", "(a) la otra sigue con el momento")
API.ventana_cambia()
T.ok(camara() == c1 and Z.r and Z.r.que == "M3", "(a) la primera quedó igual")
API.arrastra(40, 10)
local c3 = camara()
T.ok(c3 ~= c1 and API.ventana_otra().cam.modo == "XZ", "(a) girar la activa")
API.ventana_cambia()
T.ok(camara() == c2, "(a) girar una no cambia la otra")
calcula("Result.", "Axial N")
T.ok(Z.r.que == "N" and API.ventana_otra().cont == "Momento 3-3, Caso CP", "(a) dos diagramas distintos")
local a = API.vista_titulo().cont
T.ok(a == "Axial, Caso CP", "(a) " .. a)
-- la escala automática que lee el panel es la de la ventana activa
local v1 = WEBD.hoy.v
API.ventana_otra()
T.ok(WEBD.hoy.v == v1, "(a) dibujar la otra no cambia la escala leída")

-- (b) el modelo y la selección son comunes; al cambiar el modelo se borran los resultados en las dos
API.sel_todo()
T.ok(E.cuantos() == #E.m.nudos + #E.m.barras + #E.m.laminas, "(b) selección de todo")
API.ventana_cambia()
T.ok(E.cuantos() == #E.m.nudos + #E.m.barras + #E.m.laminas, "(b) la selección es común")
calcula("Result.", "Momento M3"); API.ventana_cambia(); calcula("Result.", "Reacciones")
API.ventana_cambia()
API.menu("Asignar", "Sección..."); API.elige(1)
T.ok(Z.r == nil and E.an == nil, "(b) cambiar el modelo borra los resultados")
T.ok(API.ventana_otra().cont == "Sin deformar", "(b) también en la otra ventana")

-- (c) invertir
edificio()
local total = #E.m.nudos + #E.m.barras + #E.m.laminas
E.sel.n[1], E.sel.b[2] = true, true
API.sel_invertir()
T.ok(E.cuantos() == total - 2 and not E.sel.n[1] and not E.sel.b[2] and E.sel.n[2] and E.sel.b[1], "(c) invertir")
API.sel_invertir()
T.ok(E.cuantos() == 2 and E.sel.n[1] and E.sel.b[2], "(c) invertir dos veces")

-- (d) desbloquear borra resultados sin tocar el modelo ni el deshacer
calcula("Result.", "Deformada")
local ver, atras, m = E.ver, #E.atras, E.m
local s = API.desbloquear()
T.ok(not s.calc and not s.res and E.an == nil and E.ver == ver and #E.atras == atras and E.m == m, "(d) desbloquear")
T.ok(API.ventana_otra().cont == "Sin deformar", "(d) también en la otra")
calcula("Análisis", "Modos de vibración")
T.ok(API.vista_titulo().cont:match("^Deformada, Modo 1, T = "), "(d) título de modo: " .. API.vista_titulo().cont)

-- (e) otro modelo: la segunda ventana se vuelve a encuadrar; archivo abierto, igual
local antes = API.ventana_otra().cam
H.modelar()
E.abrir(M.edificio({ nx = 6, ny = 6, np = 2, lx = 8, ly = 8, h = 3, cm = 3, cv = 2 }))
H.vista("3D"); API.encuadrar()
local d = API.ventana_otra()
T.ok(d.cont == "Sin deformar" and #d.L > 100, "(e) plantilla nueva en las dos")
local g = JSON.dec(JSON.cod(API.guardar()))
API.abrir(g)
T.ok(API.ventana_otra().cont == "Sin deformar", "(e) abrir un archivo")
API.dos(false)
T.ok(API.ventana_otra() == nil, "(e) una sola vista")

-- (f) pórtico plano: la segunda no pide vistas que el modelo no tiene
H.modelar(); E.abrir(M.portico({ nx = 2, np = 2, lx = 6, h = 3, w = 20 })); H.vista("XZ"); API.encuadrar()
API.dos(true)
T.ok(API.ventana_otra().cam.modo == "3D", "(f) plano XZ: la segunda en 3D")
API.dos(false)

-- (g) unidades
local l = API.unidades_lista()
T.ok(#l.todas == 30 and l.fav[1] == "kN-m", "(g) lista de unidades")
T.ok(API.unidades_poner("tf-cm").uni == "tf-cm" and U.actual == "tf-cm", "(g) cambiar unidades")
U.set("kN-m")
T.fin("vistas")
