-- Pruebas de web/fuente/modal3d-tablas.lua sobre el motor ya armado (correr antes construir.py).
-- Desde la raíz del repo: lua5.1 web/fuente/pruebas/tablas.lua
package.path = "modal3d/tests/?.lua;" .. package.path
local T = require("util")
dofile("web/fuente/comun.lua")
local f = assert(io.open("web/modal3d/motor.json", "rb"))
local lua = JSON.dec(f:read("*a")).lua; f:close()
assert(loadstring(lua, "motor"))()
MEDIR = function(s, t) return #s * t * 0.5 end
local E, U, M, A, Z, H, D, W = require("ui.estado"), require("ui.unidades"), require("core.modelo"), require("core.analisis"), require("ui.lienzo"), require("ui.herramientas"), require("ui.dialogo"), require("ui.visor")
local abs = math.abs
API.medida(900, 600)

local function igual(a, b, tol)
  if type(a) == "number" and type(b) == "number" then return a == b or abs(a - b) <= (tol or 0) * math.max(1, abs(a), abs(b)) end
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for k, v in pairs(a) do if not igual(v, b[k], tol) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
local function edificio()
  local m = M.edificio({ nx = 2, ny = 2, np = 3, lx = 6, ly = 5, h = 3, h1 = 3.5, cm = 3, cv = 2 })
  m.cn[1] = { c = 1, n = 12, f = { 1 / 3, 0, -10 / 7, 0, 0, 0 } }
  m.cb[1] = { c = 1, b = 10, t = "w", dir = "G", w1 = 100 / 7 }
  m.cb[2] = { c = 2, b = 11, t = "P", w1 = 5, a = 1 / 3 }
  H.modelar(); E.abrir(m); E.atras, E.adelante = {}, {}
  return m
end
local function fila(tb, k) for _, q in ipairs(tb.filas) do if q.k == k then local v = {}; for c, x in pairs(q.v) do v[c] = x end return { k = k, v = v } end end end
local function aplica(id, filas) return API.tabla_aplicar(id, filas) end
local function cambia(id, k, col, val)
  local q = assert(fila(API.tabla(id), k)); q.v[col] = val
  return aplica(id, { q })
end
local function resultados(m)
  local an = assert(A.resolver(E.copia(m)))
  local r = {}
  for c = 1, #m.casos do local est = A.estado(an, c); for n = 1, #m.nudos do r[#r + 1] = A.desp(an, est, n) end; r[#r + 1] = A.reacciones(an, est) end
  return r
end
local function mismo(a, b, msg) T.ok(igual(a, b, 1e-9), msg .. ": modelo"); T.ok(igual(resultados(a), resultados(b), 1e-7), msg .. ": resultados del análisis") end
local function todas()
  local ids = {}
  for i, q in ipairs(API.tablas()) do ids[i] = q.id end
  return ids
end

-- (a) ida y vuelta sin cambios, en varias unidades
for _, u in ipairs({ "kN-m", "tf-cm", "kip-in", "kgf-mm" }) do
  edificio(); U.set(u)
  local antes = E.copia(E.m)
  for _, id in ipairs(todas()) do
    local tb = API.tabla(id)
    local filas = {}
    for i, q in ipairs(tb.filas) do filas[i] = fila(tb, q.k) end
    local r = aplica(id, filas)
    T.ok(not r.errores, "(a) " .. u .. " " .. id .. " sin errores " .. (r.errores and r.errores[1].msg or ""))
    T.ok(igual(antes, E.m), "(a) " .. u .. " " .. id .. " modelo idéntico")
  end
  T.ok(#E.atras == 0, "(a) sin cambios no hay paso de deshacer")
  local q = fila(API.tabla("nodos"), 12)
  q.v.x = tostring(q.v.x):gsub("%.", ",") .. ""
  aplica("nodos", { q })
  T.ok(igual(antes, E.m) and #E.atras == 0, "(a) coma decimal del mismo número no cambia nada")
end
U.set("kN-m")

-- (b) coordenada
do
  local m = edificio()
  local ref = E.copia(m); ref.nudos[12][1] = 6.5
  local r = cambia("nodos", 12, "x", "6,5")
  T.ok(not r.errores and r.L, "(b) devuelve el estado")
  mismo(ref, E.m, "(b) coordenada")
  T.ok(#E.atras == 1, "(b) un solo paso")
  E.deshacer(); T.ok(igual(E.m, m), "(b) deshacer")
end
-- (c) sección asignada, igual que con Asignar, Sección
do
  local m = edificio()
  E.sel.b[1] = true; API.menu("Asignar", "Sección..."); API.elige(1)
  local ref = E.copia(E.m)
  edificio(); E.m = E.copia(m)
  cambia("barras", 1, "s", "V25x50")          -- por nombre, como al pegar
  mismo(ref, E.m, "(c) sección de una barra")
  T.ok(E.m.barras[1].s == 1, "(c) cambió la sección")
end
-- (d) apoyo, igual que con Asignar, Apoyos (articulado)
do
  local m = edificio()
  E.sel.n[1] = true; API.menu("Asignar", "Apoyos..."); API.elige(2)
  local ref = E.copia(E.m)
  edificio()
  local q = fila(API.tabla("apoyos"), 1)
  q.v.rx, q.v.ry, q.v.rz = false, "no", false
  T.ok(not aplica("apoyos", { q }).errores, "(d) sin errores")
  mismo(ref, E.m, "(d) apoyo")
end
-- (e) carga en nodo y en barra, iguales a las de la app, en tf-m
do
  U.set("tf-m")
  local m = edificio()
  Z.caso = 1
  E.sel.n[13] = true; API.menu("Asignar", "Carga en nudos..."); API.acepta({ 1, 2, 0, -3, 0, 0, 0 })
  local ref = E.copia(E.m)
  edificio()
  local r = aplica("cargas_n", { { v = { n = "13", c = 1, fx = "2", fz = "-3" } } })
  T.ok(not r.errores, "(e) carga en nodo sin errores " .. (r.errores and r.errores[1].msg or ""))
  mismo(ref, E.m, "(e) carga en nodo")
  edificio()
  E.sel.b[5] = true; API.menu("Asignar", "Carga en barras..."); API.elige(1); API.acepta({ 1, 1, 1.5 })
  ref = E.copia(E.m)
  edificio()
  r = aplica("cargas_b", { { v = { b = "5", w1 = "1,5" } } })
  T.ok(not r.errores, "(e) carga en barra sin errores " .. (r.errores and r.errores[1].msg or ""))
  mismo(ref, E.m, "(e) carga en barra")
  -- cambiar el tipo: el número visto pasa a la unidad nueva; se quitan valor final y «Hasta»
  edificio()
  T.ok(not cambia("cargas_b", 1, "t", "Puntual").errores, "(e) cambio de tipo")
  T.ok(E.m.cb[1].t == "P" and igual(E.m.cb[1].w1, U.a_interna("fuerza", tonumber(string.format("%.10g", U.de_interna("dist", 100 / 7)))), 1e-12) and not E.m.cb[1].z, "(e) puntual")
  -- borrar una carga
  edificio()
  aplica("cargas_b", { { k = 1, borrar = true } })
  T.ok(#E.m.cb == 1 and E.m.cb[1].t == "P", "(e) borrar carga")
  U.set("kN-m")
end
-- (f) secciones, materiales y casos
do
  local m = edificio()
  T.ok(not cambia("secciones", 1, "h", "60").errores, "(f) peralte")
  local ref = E.copia(m); ref.secs[1] = { nom = "V25x50", forma = "rect", b = 0.25, h = 0.6, mat = 1 }
  mismo(ref, E.m, "(f) sección por dimensiones")
  T.ok(tonumber(fila(API.tabla("secciones"), 1).v.A) == 1500, "(f) área recalculada")
  local q = fila(API.tabla("secciones"), 1); q.v.A = "1"
  local antes = E.copia(E.m); aplica("secciones", { q })
  T.ok(igual(antes, E.m), "(f) lo calculado no se edita")
  q = fila(API.tabla("secciones"), 1); q.v.forma = 6
  T.ok(not aplica("secciones", { q }).errores and E.m.secs[1].forma == "gen" and abs(E.m.secs[1].A - 0.15) < 1e-12, "(f) pasa a «Por propiedades» con las calculadas")
  edificio()
  local r = aplica("secciones", { { k = 2, borrar = true } })
  T.ok(r.errores and r.errores[1].msg:find("Se usa"), "(f) no borra una sección en uso")
  T.ok(not aplica("secciones", { { v = { nom = "C50", forma = "Circular", h = "50" } } }).errores, "(f) sección nueva")
  T.ok(#E.m.secs == 3 and E.m.secs[3].b == 0.5 and E.m.secs[3].mat == 1, "(f) circular")
  edificio()
  T.ok(not cambia("materiales", 1, "E", "25").errores and E.m.mats[1].E == 25e6, "(f) material")
  edificio()
  T.ok(not aplica("casos", { { v = { nom = "V" } } }).errores, "(f) caso nuevo")
  T.ok(#E.m.casos == 3 and E.m.combos[1].f[3] == 0 and E.m.masa[3] == 0 and E.m.pd.f[3] == 0, "(f) combinaciones y masa al día")
  edificio()
  T.ok(not aplica("casos", { { k = 1, borrar = true } }).errores, "(f) borrar caso")
  T.ok(#E.m.casos == 1 and #E.m.cb == 1 and E.m.cb[1].c == 1 and #E.m.combos[1].f == 1 and #E.atras == 1, "(f) cargas y factores corridos")
end
-- (g) errores que no cambian nada
do
  local m = edificio()
  local antes = E.copia(m)
  local function mal(id, filas, col, texto)
    local r = aplica(id, filas)
    local e = r.errores and r.errores[1]
    T.ok(e and (not col or e.col == col) and (not texto or e.msg:find(texto, 1, true)), "(g) " .. id .. " " .. tostring(texto) .. " -> " .. tostring(e and e.msg))
    T.ok(igual(antes, E.m) and #E.atras == 0, "(g) sin cambios")
  end
  local function con(id, k, col, val) local q = fila(API.tabla(id), k); q.v[col] = val; return q end
  local p = fila(API.tabla("nodos"), 1).v
  mal("nodos", { { v = { x = p.x, y = p.y, z = p.z } } }, "x", "Ya existe el nodo 1")
  mal("nodos", { con("nodos", 1, "x", "6") }, "x", "mismo punto")
  mal("nodos", { con("nodos", 1, "x", "abc") }, "x", "no es un número")
  mal("nodos", { con("nodos", 1, "x", "") }, "x", "Falta")
  mal("nodos", { { v = { x = "1", y = "1" } } }, "z", "Falta")
  mal("barras", { con("barras", 1, "j", "999") }, "j", "No existe el nodo")
  mal("barras", { con("barras", 1, "j", API.tabla("barras").filas[1].v.i) }, "j", "mismo nodo")
  mal("barras", { con("barras", 1, "s", "W99") }, "s", "No existe")
  mal("barras", { { v = { i = "1", j = "10" } } }, nil, "Ya existe la barra")
  mal("barras", { con("barras", 1, "bi", "9") }, "bi", "brazos")
  mal("cargas_n", { { v = { n = "500", fz = "1" } } }, "n", "No existe el nodo")
  mal("cargas_n", { { v = { n = "1" } } }, "fz", "cero")
  mal("cargas_b", { con("cargas_b", 2, "a", "99") }, "a", "entre 0")
  mal("materiales", { con("materiales", 1, "nu", "0,7") }, "nu", "0,499")
  mal("secciones", { con("secciones", 1, "h", "-1") }, "h", "mayor")
  -- una fila buena y otra mala: no se aplica ninguna
  mal("nodos", { con("nodos", 12, "x", "6,5"), con("nodos", 13, "y", "x") }, "y")
  local r = API.tabla_aplicar("nodos", { con("nodos", 12, "x", "6,5") }, "0/kN-m")
  T.ok(r.errores and r.errores[1].fila == 0 and igual(antes, E.m), "(g) tabla vieja")
end
-- (h) borrar nodo y barra como la app
do
  edificio()
  E.sel.n[12] = true; E.sel.n[2] = true; API.menu("Asignar", "Borrar")
  local ref = E.copia(E.m)
  local m = edificio()
  T.ok(not aplica("nodos", { { k = 2, borrar = true }, { k = 12, borrar = true } }).errores, "(h) borrar nodos")
  T.ok(igual(ref, E.m) and #E.m.nudos < #m.nudos, "(h) igual que Borrar de la app")
  E.deshacer(); T.ok(igual(E.m, m), "(h) deshacer")
  edificio()
  E.sel.b[3] = true; API.menu("Asignar", "Borrar")
  ref = E.copia(E.m)
  edificio()
  aplica("barras", { { k = 3, borrar = true } })
  T.ok(igual(ref, E.m), "(h) borrar barra igual que la app")
end
-- (i) solo lo seleccionado y nodo nuevo sobre una barra
do
  edificio()
  E.sel.b[10] = true
  T.ok(#API.tabla("barras", true).filas == 1 and #API.tabla("cargas_b", true).filas == 1 and #API.tabla("secciones", true).filas == 1, "(i) filtro")
  T.ok(#API.tabla("nodos", true).filas == #E.m.nudos, "(i) sin nodos elegidos no filtra")
  E.sin_sel()
  local nb = #E.m.barras
  aplica("nodos", { { v = { x = "3", y = "0", z = "3,5" } } })
  T.ok(#E.m.barras == nb + 1, "(i) el nodo nuevo parte la viga")
end
-- (j) clic derecho: busca sin cambiar la selección, e información con y sin resultados
do
  edificio()
  API.encuadrar()
  E.sel.n[3] = true
  local p = API.donde(14)
  local o = API.objeto(p.x, p.y)
  T.ok(o and o.t == "nodo" and o.k == 14, "(j) nodo bajo el cursor")
  local b = E.m.barras[1]
  local a, c = API.donde(b.i), API.donde(b.j)
  o = API.objeto((a.x + c.x) / 2, (a.y + c.y) / 2)
  T.ok(o and o.t == "barra", "(j) barra bajo el cursor")
  T.ok(API.objeto(2, 2) == false, "(j) nada en la esquina")
  T.ok(igual(E.sel, { n = { [3] = true }, b = {}, l = {} }) and H.tool == "sel" and not D.activo() and not W.activo(), "(j) la selección no cambia")
  local i = API.info("nodo", 12)
  T.ok(i.tit == "Nodo 12" and not i.res and #i.cargas == 1, "(j) nodo sin resultados")
  T.ok(not API.info("barra", 10).esfuerzos, "(j) barra sin resultados")
  local function calcula(g, it) local s = API.menu(g, it); while s.tarea do s = API.seguir() end return s end
  calcula("Result.", "Deformada")
  local r = Z.r
  i = API.info("nodo", 1)
  T.ok(i.res and #i.res.bloques == 2, "(j) desplazamientos y reacción")
  o = API.objeto(p.x, p.y)
  T.ok(Z.r == r and not W.activo(), "(j) en resultados no abre paneles al buscar")
  T.ok(API.info("barra", 10).esfuerzos, "(j) barra con resultados")
  T.ok(API.esfuerzos(10).vis.titulo == "Barra 10", "(j) panel de la barra")
  API.cierra_panel()
  calcula("Análisis", "Modos de vibración"); T.ok(#API.info("nodo", 12).res.bloques == 1, "(j) modo: sin reacción")
  calcula("Análisis", "Sismo espectral"); T.ok(#API.info("nodo", 1).res.bloques == 2, "(j) sismo")
  calcula("Result.", "Envolvente de diseño"); T.ok(#API.info("nodo", 1).res.bloques == 2, "(j) envolvente")
  local s = API.elegir_objeto("nodo", 12)
  T.ok(s.sel.n == 1 and E.sel.n[12], "(j) elegir antes de editar")
end
-- (k) muchas filas
do
  H.modelar()
  E.abrir(M.edificio({ nx = 6, ny = 6, np = 12, lx = 6, ly = 5, h = 3, cm = 3, cv = 2 }))
  local t0 = os.clock()
  local tb = API.tabla("barras")
  local q = fila(tb, 100); q.v.s = 1
  aplica("barras", { q })
  print(string.format("(k) %d barras: tabla y aplicar en %.2f s", #tb.filas, os.clock() - t0))
end
T.fin("tablas")
