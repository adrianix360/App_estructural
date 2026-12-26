-- test_buscar.lua - "Buscar x": fórmulas cerradas, muestreo fino, tres unidades, cursor y diálogo.
-- Uso: desde la raíz, tras `python -I tools/build.py --no-tns`. PNG en build/png/bus_NN_*.png
local mock = dofile("tests/mock_nspire.lua")
local env = mock.load_app("build/app.lua")

local fails, checks = 0, 0
local function check(cond, msg)
  checks = checks + 1
  if not cond then
    fails = fails + 1
    if fails <= 40 then print("FALLO: " .. tostring(msg)) end
  end
end
local function eq(a, b, msg) check(a == b, (msg or "eq") .. ": esperado " .. tostring(b) .. ", obtenido " .. tostring(a)) end
local function near(a, b, msg, tol)
  tol = tol or 1e-8
  check(type(a) == "number" and math.abs(a - b) <= tol * math.max(1, math.abs(b)),
    (msg or "near") .. ": esperado " .. tostring(b) .. ", obtenido " .. tostring(a))
end

local ED = env.require("ui.modelo_ed")
local D = env.require("ui.dialogo")
local H = env.require("ui.herramientas")
local Res = env.require("ui.resultados")
local U = env.require("ui.unidades")
local S = env.require("core.solver")
local P = env.require("core.poly")
local CALC = env.require("core.calculo")
local T = env.require("core.plantillas")
local B = env.require("core.buscar")
local UB = env.require("ui.buscar")
mock.key("escape")

-- ------------------------------------------------------------------ modelos
local function nuevo(nodos, barras, extra)
  local m = ED.nuevo()
  for _, n in ipairs(nodos) do ED.agregar_nodo(m, n[1], n[2]) end
  for _, q in ipairs(barras) do
    local e = ED.agregar_barra(m, q[1], q[2], ED.PROPS_DEFECTO)
    for k, v in pairs(q) do if type(k) == "string" then m.barras[e][k] = v end end
  end
  if extra then extra(m) end
  return m
end
local function carga(m, e, c) local ok, msg = ED.agregar_carga_barra(m, e, c); assert(ok, msg) end
local function w(m, e, q) carga(m, e, { t = "w", a = 0, b = ED.longitud(m, e), w1 = q, w2 = q, dir = "GY" }) end
local function ap(m, i, t) ED.set_apoyo_tipo(m, i, t) end
local function resolver(m)
  local mc = ED.calculo(m)
  assert(not mc.error, mc.error)
  local res, err = S.resolver(mc)
  assert(res, err and err.msg)
  res.rel = mc.rel
  return CALC.vista(res, mc)
end
local function viga(L, hacer)
  return nuevo({ { 0, 0 }, { L, 0 } }, { { 1, 2 } }, function(m)
    ap(m, 1, "articulado"); ap(m, 2, "rodilloX"); if hacer then hacer(m) end
  end)
end

local function puntos(r)
  local t = {}
  for _, it in ipairs(r.items) do
    t[#t + 1] = it.tipo == "intervalo" and ("I" .. it.e) or (it.tipo == "salto" and ("S" .. it.e) or ("P" .. it.e))
  end
  return table.concat(t, " ")
end

-- ------------------------------------------------------------ fórmulas cerradas
do
  local L, q = 6, 10
  local m = viga(L, function(mm) w(mm, 1, -q) end)
  local res = resolver(m)
  local EI = m.barras[1].E * m.barras[1].I
  local Mmax = q * L * L / 8
  for _, v in ipairs({ 5, 20, 33.3, 44.999 }) do
    local r = B.buscar(res, "M", v)
    local d = math.sqrt(L * L / 4 - 2 * v / q)
    eq(puntos(r), "P1 P1", "M=" .. v)
    near(r.items[1].x, L / 2 - d, "M x1 " .. v)
    near(r.items[2].x, L / 2 + d, "M x2 " .. v)
  end
  local r = B.buscar(res, "M", Mmax)
  eq(puntos(r), "P1", "M máximo: un solo punto"); near(r.items[1].x, L / 2, "x del máximo", 1e-4)
  r = B.buscar(res, "M", 0)
  eq(puntos(r), "P1 P1", "M=0 en los apoyos"); near(r.items[1].x, 0, "M=0 i"); near(r.items[2].x, L, "M=0 j")
  r = B.buscar(res, "V", 0)
  eq(puntos(r), "P1", "V=0"); near(r.items[1].x, L / 2, "V=0 en L/2")
  r = B.buscar(res, "V", q * L / 2)
  eq(puntos(r), "P1", "V=wL/2"); near(r.items[1].x, 0, "en el apoyo i")
  r = B.buscar(res, "M", 100)
  eq(#r.items, 0, "sin solución"); near(r.min, 0, "rango min"); near(r.max, Mmax, "rango max")
  r = B.buscar(res, "N", 0)
  eq(puntos(r), "I1", "N=0 en toda la viga"); near(r.items[1].x1, L, "intervalo completo")
  r = B.buscar(res, "th", 0)
  eq(puntos(r), "P1", "θ=0"); near(r.items[1].x, L / 2, "θ=0 en L/2")
  local function yc(x) return -q * x * (L ^ 3 - 2 * L * x * x + x ^ 3) / (24 * EI) end
  r = B.buscar(res, "y", yc(1.3))
  eq(puntos(r), "P1 P1", "y"); near(r.items[1].x, 1.3, "y x1"); near(r.items[2].x, L - 1.3, "y x2")
  r = B.buscar(res, "y", 0)
  eq(puntos(r), "P1 P1", "y=0 en apoyos")
end

do -- salto de V y tramos constantes
  local L, F = 8, 12
  local res = resolver(viga(L, function(m) carga(m, 1, { t = "P", a = 4, p = -F, dir = "GY" }) end))
  local r = B.buscar(res, "V", 0)
  eq(puntos(r), "S1", "salto por cero"); near(r.items[1].x, 4, "x salto"); near(r.items[1].de, 6, "de"); near(r.items[1].a, -6, "a")
  r = B.buscar(res, "V", 2)
  eq(puntos(r), "S1", "salto por 2")
  r = B.buscar(res, "V", 6)
  eq(puntos(r), "I1", "V constante"); near(r.items[1].x0, 0, "x0"); near(r.items[1].x1, 4, "x1")
  r = B.buscar(res, "M", F * L / 4)
  eq(puntos(r), "P1", "M pico: un punto, sin repetir"); near(r.items[1].x, 4, "x pico")
  -- dos cargas simétricas: V = 0 y M = P a en el tramo central; con una carga nula en medio, un solo intervalo
  res = resolver(viga(9, function(m)
    carga(m, 1, { t = "P", a = 3, p = -F, dir = "GY" }); carga(m, 1, { t = "P", a = 6, p = -F, dir = "GY" })
    carga(m, 1, { t = "P", a = 4.5, p = 3, dir = "GX" })   -- solo parte el tramo
  end))
  r = B.buscar(res, "V", 0)
  eq(puntos(r), "I1", "V=0 unido"); near(r.items[1].x0, 3, "x0"); near(r.items[1].x1, 6, "x1")
  r = B.buscar(res, "M", F * 3)
  eq(puntos(r), "I1", "M constante"); near(r.items[1].x0, 3, "x0"); near(r.items[1].x1, 6, "x1")
  -- momento puntual: salto de M
  res = resolver(viga(6, function(m) carga(m, 1, { t = "M", a = 2, m = 30 }) end))
  local jl, jr = 30 / 6 * 2, 30 / 6 * 2 - 30
  r = B.buscar(res, "M", 0)
  local salto
  for _, it in ipairs(r.items) do if it.tipo == "salto" then salto = it end end
  check(salto, "salto de M"); near(salto.x, 2, "x"); near(salto.de, jl, "M izq"); near(salto.a, jr, "M der")
  r = B.buscar(res, "M", jl)
  eq(puntos(r), "P1", "solo el lado izquierdo"); eq(r.items[1].lado, "izq", "lado")
  r = B.buscar(res, "M", jr)
  local der
  for _, it in ipairs(r.items) do if it.lado == "der" then der = it end end
  check(der, "lado derecho"); near(der.x, 2, "x der")
end

-- ------------------------------------------------------- muchos modelos
local modelos = {}
local function add(nombre, m) modelos[#modelos + 1] = { nombre, m } end
for _, n in ipairs(ED.ejemplos) do add(n, ED.ejemplo(n)) end
for _, def in ipairs(T.lista) do
  local m = T.generar(def.id, { w = -10 }, { E = 2e8, A = 0.01, I = 1e-4 })
  if m then add("plantilla " .. def.id, m) end
end
add("cargas ricas", nuevo({ { 0, 0 }, { 5, 0 }, { 9, 2 } }, { { 1, 2 }, { 2, 3 } }, function(m)
  ap(m, 1, "empotrado"); ap(m, 3, "articulado")
  carga(m, 1, { t = "w", a = 1, b = 4, w1 = -4, w2 = -15, dir = "GY" })
  carga(m, 1, { t = "Pi", a = 2, p = 18, ang = -60 })
  carga(m, 1, { t = "m", a = 0.5, b = 3, m = 6 })
  carga(m, 2, { t = "wp", a = 0, b = ED.longitud(m, 2), w1 = -7, w2 = -3, proy = "H" })
  carga(m, 2, { t = "M", a = 2, m = -14 })
  carga(m, 2, { t = "err", d = 0.002 })
end))
add("térmica y asiento", nuevo({ { 0, 0 }, { 4, 0 }, { 9, 0 } }, { { 1, 2 }, { 2, 3 } }, function(m)
  ap(m, 1, "empotrado"); ap(m, 2, "rodilloX"); ap(m, 3, "rodilloX")
  carga(m, 1, { t = "T", du = 20, dg = 30, alfa = 1.2e-5, h = 0.3 }); w(m, 2, -9)
  ED.set_asentamiento(m, 2, 0, -0.01, 0)
end))
add("biela y resorte", nuevo({ { 0, 0 }, { 4, 0 }, { 4, 3 }, { 0, -2 } },
  { { 1, 2 }, { 1, 3, tipo = "cercha" }, { 4, 2, tipo = "resorte", k = 500 } }, function(m)
  ap(m, 1, "articulado"); ap(m, 3, "articulado"); ap(m, 4, "articulado")
  w(m, 1, -12); ED.set_carga_nodo(m, 2, 0, -5, 0)
end))
add("rótula y rígida", nuevo({ { 0, 0 }, { 3, 0 }, { 4, 0 }, { 8, 0 } },
  { { 1, 2, rot_j = true }, { 2, 3, tipo = "rigida" }, { 3, 4 } }, function(m)
  ap(m, 1, "empotrado"); ap(m, 4, "empotrado"); w(m, 1, -5); w(m, 3, -8)
end))
add("rodillo inclinado", nuevo({ { 0, 0 }, { 6, 0 } }, { { 1, 2 } }, function(m)
  ap(m, 1, "articulado"); m.nodos[2].apoyo = { ang = 30 }
  w(m, 1, -10)
end))
add("cortante", nuevo({ { 0, 0 }, { 2, 0 } }, { { 1, 2 } }, function(m)
  ap(m, 1, "empotrado"); w(m, 1, -40); m.cortante = true
end))
add("EI relativo", viga(6, function(m) m.barras[1].rel, m.barras[1].EI = true, 2; w(m, 1, -10) end))

local function lado_eval(tr, campo, x, lado)
  for k, t in ipairs(tr) do
    if lado == "izq" then
      if math.abs(t.x1 - x) < 1e-6 then return P.eval(t[campo], x) end
    elseif x < t.x1 or k == #tr then return P.eval(t[campo], x) end
  end
end

local total_items, total_cruces = 0, 0
local function verificar(nombre, res, campo, v)
  local r = B.buscar(res, campo, v)
  local tag = nombre .. " " .. campo .. "=" .. string.format("%.6g", v)
  local margen = 50 * r.tol + 1e-7 * (math.abs(r.max - r.min))
  total_items = total_items + #r.items
  -- cada respuesta es cierta
  for i, it in ipairs(r.items) do
    local tr = res.barras[it.e].tramos
    if it.tipo == "punto" then
      near(lado_eval(tr, campo, it.x, it.lado), v, tag .. " punto B" .. it.e .. " x=" .. it.x,
        math.max(margen / math.max(1, math.abs(v)), 1e-7))
    elseif it.tipo == "salto" then
      check((it.de - v) * (it.a - v) < 0, tag .. " salto que cruza")
    else
      for j = 0, 10 do
        local x = it.x0 + (it.x1 - it.x0) * (j + 0.5) / 11
        check(math.abs(lado_eval(tr, campo, x) - v) <= margen, tag .. " intervalo")
      end
    end
    local o = r.items[i + 1]
    if o and o.e == it.e then
      local a, b = it.x or it.x1, o.x or o.x0
      check(b - a > 1e-7 * it.L or (it.lado == "izq" and o.lado == "der"), tag .. " repetido B" .. it.e .. " x=" .. a)
    end
  end
  -- nada se escapa: todo cruce del muestreo fino está cubierto
  local function cubierto(e, a, b)
    for _, it in ipairs(r.items) do
      if it.e == e then
        local x0, x1 = it.x or it.x0, it.x or it.x1
        if x1 >= a - 1e-9 and x0 <= b + 1e-9 then return true end
      end
    end
    return false
  end
  for e = 1, #res.barras do
    local ant, xa
    for _, t in ipairs(res.barras[e].tramos) do
      for j = 0, 400 do
        local x = t.x0 + (t.x1 - t.x0) * j / 400
        local f = P.eval(t[campo], x) - v
        check(f + v >= r.min - margen and f + v <= r.max + margen, tag .. " rango")
        if math.abs(f) > margen then
          if ant and (ant < 0) ~= (f < 0) then
            total_cruces = total_cruces + 1
            check(cubierto(e, xa, x), tag .. " cruce perdido B" .. e .. " entre " .. xa .. " y " .. x)
          end
          ant, xa = f, x
        end
      end
    end
  end
  return r
end

local CAMPOS = { "N", "V", "M", "th", "y" }
for _, mm in ipairs(modelos) do
  local ok, res = pcall(resolver, mm[2])
  check(ok, mm[1] .. " resuelve: " .. tostring(res))
  if ok then
    for _, campo in ipairs(CAMPOS) do
      local r = B.buscar(res, campo, 1e30)
      eq(#r.items, 0, mm[1] .. " fuera de rango")
      for _, f in ipairs({ 0.03, 0.27, 0.5, 0.81, 0.999 }) do
        verificar(mm[1], res, campo, r.min + f * (r.max - r.min))
      end
      verificar(mm[1], res, campo, 0)
      verificar(mm[1], res, campo, r.max)
      verificar(mm[1], res, campo, r.min)
      check(#B.buscar(res, campo, r.max).items > 0, mm[1] .. " " .. campo .. ": el máximo se encuentra")
      check(#B.buscar(res, campo, r.min).items > 0, mm[1] .. " " .. campo .. ": el mínimo se encuentra")
    end
    local r = B.buscar(res, "M", 0, { #res.barras })
    for _, it in ipairs(r.items) do eq(it.e, #res.barras, mm[1] .. " alcance") end
  end
end
print("modelos: " .. #modelos .. ", respuestas: " .. total_items .. ", cruces comprobados: " .. total_cruces)

-- ------------------------------------------------- interfaz: unidades y cursor
local function foto(nombre)
  mock.paint()
  mock.dump_ops("build/png/" .. nombre .. ".json")
  mock.render_png(nombre)
end
local function textos()
  local t = {}
  for _, s in ipairs(mock.screen_text(mock.paint())) do t[#t + 1] = s.text end
  return table.concat(t, "|")
end
local function cargar(m)
  H.salir_resultados()
  if D.activo() then D.cerrar() end
  local t = ED.exportar()
  ED.importar({ modelo = m, ver = t.ver, nodos = m.nodos, barras = m.barras, cortante = m.cortante })
  ED.cambio()
  H.sel, H.sug_hecho = nil, true
  H.encuadrar()
end
local function elegir(i)
  for _ = 2, i do mock.key("down") end
  mock.key("enter")
end

local KD = { N = "fuerza", V = "fuerza", M = "momento", th = "giro", y = "desp" }
local elegidos = 0
local ui_modelos = { modelos[1][2], modelos[3][2], modelos[4][2], modelos[5][2] }
for _, mm in ipairs(modelos) do
  if mm[1] == "cargas ricas" or mm[1] == "biela y resorte" or mm[1] == "EI relativo" or mm[1] == "cortante" then
    ui_modelos[#ui_modelos + 1] = mm[2]
  end
end
for _, unid in ipairs({ "kN-m", "N-m", "tf-m" }) do
  U.set(unid); Res.unidades_cambiaron()
  for im, m in ipairs(ui_modelos) do
    cargar(m)
    mock.key("2")
    check(Res.res, unid .. " modelo " .. im .. " resuelto")
    if D.activo() then D.cerrar() end
    for _, campo in ipairs(CAMPOS) do
      local k = (Res.res.rel and (campo == "th" or campo == "y")) and 1 or U.factor(KD[campo])
      local rr = B.buscar(Res.res, campo, 1e30)
      for _, f in ipairs({ 0.4, 1, false }) do
        -- valor tecleado: el que se ve (6 cifras) o 0; f = 1 usa el máximo exacto
        local v = f and (rr.min + f * (rr.max - rr.min)) * k or 0
        if f == 0.4 then v = tonumber(string.format("%.6g", v)) end
        Res.set_vista("reac")
        local r = UB.buscar(campo, v)
        local n = #r.items
        for i = 1, math.min(n, 6) do
          if i > 1 then UB.buscar(campo, v) end
          check(D.activo() and D.activo().kind == "menu", "lista abierta")
          elegir(i)
          local it, c = r.items[i], Res.cur
          check(c and c.e == it.e, unid .. " cursor en la barra " .. it.e)
          if c then
            elegidos = elegidos + 1
            local x = it.x or (it.x0 + it.x1) / 2
            near(c.x, x, "cursor x")
            eq(Res.modo, (campo == "th" or campo == "y") and "def" or campo, "vista")
            local cv = c[campo == "y" and "v" or campo]
            near(cv * k, v, unid .. " " .. campo .. " valor en el cursor, modelo " .. im, 1e-6)
            check(c.l5 and c.txt:find(c.l5, 1, true), "línea del buscado: " .. tostring(c.l5))
          end
        end
        if n == 0 then D.cerrar() end
      end
    end
  end
end
print("resultados elegidos en la interfaz: " .. elegidos)

-- cambiar de unidades conserva el punto y reescribe el texto; moverlo lo quita
U.set("kN-m"); Res.unidades_cambiaron()
cargar(ED.ejemplo("Viga apoyada")); mock.key("2")
UB.buscar("M", 20); elegir(1)
check(Res.cur.l5:find("M=20 kN·m", 1, true), "texto kN: " .. tostring(Res.cur.l5))
U.set("N-m"); Res.unidades_cambiaron()
check(Res.cur.l5:find("M=20000 N·m", 1, true), "texto N: " .. tostring(Res.cur.l5))
U.set("kN-m"); Res.unidades_cambiaron()
mock.key("right"); eq(Res.cur.l5, nil, "al mover el cursor se quita la línea")

-- ------------------------------------------------------- diálogo y teclas
cargar(ED.ejemplo("Viga apoyada")); mock.key("2"); mock.key("m")
mock.key("w")
check(D.activo() and D.activo().kind == "form", "w abre el diálogo")
eq(D.valores(D.activo()).campo, 3, "magnitud por omisión = vista M")
eq(D.valores(D.activo()).valor, 0, "valor 0 por omisión")
mock.key("down"); mock.key("2"); mock.key("0")
foto("bus_01_dialogo")
mock.key("enter")
check(D.activo() and D.activo().kind == "menu", "lista tras aceptar")
eq(#D.activo().items, 2, "dos x")
check(D.activo().items[1]:find("x/L=", 1, true) and D.activo().items[1]:find("M=20", 1, true), D.activo().items[1])
foto("bus_02_lista")
mock.key("enter")
check(textos():find("M=20 kN·m", 1, true), "recuadro con el valor")
foto("bus_03_cursor_M")

-- alcance: barra activa
cargar(ED.ejemplo("Viga continua")); mock.key("2"); mock.key("m"); mock.key("down")
local activa = Res.barra_activa()
mock.key("w"); mock.key("down"); mock.key("down"); mock.key("right"); mock.key("enter")
check(D.activo() and D.activo().kind == "menu", "lista con alcance de una barra")
for _, t in ipairs(D.activo().items) do check(t:find("B" .. activa .. "  ", 1, true), "solo la barra activa: " .. t) end
D.cerrar()
cargar(ED.ejemplo("Viga apoyada")); mock.key("2"); mock.key("m")

-- sin botón (la barra de Diagramas no cambia); desde el menú dentro de Diagramas
mock.key("v")
for _, b in ipairs(H.botones) do check(b.x + b.w <= 318, "botón dentro de la pantalla: " .. b.id) end
H.buscar_x()
check(D.activo() and D.activo().kind == "form", "el menú abre el diálogo")
mock.key("enter"); mock.key("enter")
eq(Res.cur and Res.cur.e, 1, "V=0 elegido")
foto("bus_04_cursor_V")
UB.buscar("M", 100)
check(D.activo().kind == "texto", "sin solución: aviso")
check(table.concat(D.activo().lineas, " "):find("va de 0 a 45 kN·m", 1, true), "rango: " .. table.concat(D.activo().lineas, " "))
foto("bus_05_sin_solucion")
D.cerrar()
UB.buscar("y", -5); foto("bus_06_lista_y"); elegir(1); foto("bus_07_cursor_y")

cargar(ui_modelos[5]); mock.key("2"); if D.activo() then D.cerrar() end
UB.buscar("N", 0); foto("bus_08_lista_intervalos"); D.cerrar()
cargar(viga(8, function(m) carga(m, 1, { t = "P", a = 4, p = -12, dir = "GY" }) end)); mock.key("2")
UB.buscar("V", 0); foto("bus_09_lista_salto"); elegir(1); foto("bus_10_cursor_salto")
UB.buscar("V", 6); elegir(1); foto("bus_11_cursor_intervalo")
cargar(ED.ejemplo("Cercha")); mock.key("2"); if D.activo() then D.cerrar() end
UB.buscar("N", 0); if D.activo().kind == "menu" then elegir(1) end
D.cerrar()

-- lista larga con desplazamiento
local pisos = T.generar("portico", { w = -10 }, { E = 2e8, A = 0.01, I = 1e-4 })
cargar(pisos); mock.key("2"); if D.activo() then D.cerrar() end
local r = UB.buscar("M", 0)
local d = D.activo()
check(#d.items > d.vis, "lista más larga que la pantalla: " .. #d.items)
for _ = 2, #d.items do mock.key("down") end
foto("bus_12_lista_larga")
mock.key("enter")
eq(Res.cur.e, r.items[#r.items].e, "último resultado elegible")

-- desde modelar (menú), desde la memoria, vacío e inestable
cargar(ED.ejemplo("Voladizo"))
H.buscar_x()
check(D.activo() and D.activo().kind == "form" and Res.modo, "menú desde modelar: resuelve y pregunta")
mock.key("escape"); check(not D.activo(), "ESC cierra")
mock.key("3"); H.buscar_x(); check(D.activo() and Res.modo ~= "mem", "desde Memoria pasa a Diagramas"); D.cerrar()
cargar(ED.nuevo())
H.buscar_x()
check(D.activo() and table.concat(D.activo().lineas, " "):find("No se puede buscar", 1, true), "vacío: aviso")
D.cerrar()
cargar(nuevo({ { 0, 0 }, { 5, 0 } }, { { 1, 2 } }, function(m) ap(m, 1, "articulado"); w(m, 1, -5) end))
H.buscar_x()
check(D.activo() and table.concat(D.activo().lineas, " "):find("No se puede buscar", 1, true), "inestable: aviso")
foto("bus_13_inestable")
D.cerrar()
-- dentro de Diagramas, si la estructura deja de resolver
cargar(ED.ejemplo("Voladizo")); mock.key("2")
ED.hacer(function(m) ED.set_apoyo_tipo(m, 1, "libre"); return true end)
mock.key("w")
check(D.activo() and D.activo().kind == "texto", "sin resultados dentro de Diagramas: aviso")
D.cerrar()

-- máximo redondeado como se ve en pantalla: cuenta como el máximo
cargar(viga(7.3, function(m) w(m, 1, -11.7) end)); mock.key("2")
do
  local U = env.require("ui.unidades")
  local mx = 11.7 * 7.3 ^ 2 / 8
  local r = UB.buscar("M", tonumber(U.num(mx)))
  check(#r.items >= 1, "máximo redondeado: lo encuentra")
  near(r.items[1].x, 3.65, "máximo redondeado: x", 1e-2)
  D.cerrar()
  r = UB.buscar("M", mx * 1.01)
  eq(#r.items, 0, "por encima del máximo: nada")
  D.cerrar()
end

H.salir_resultados()
H.ayuda()
check(table.concat(D.activo().lineas, " "):find("W: buscar x", 1, true), "línea en la ayuda")
D.cerrar()

print(string.format("test_buscar: %d comprobaciones, %d fallos", checks, fails))
if fails > 0 then os.exit(1) end
