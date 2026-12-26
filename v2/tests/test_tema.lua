-- test_tema.lua - Tema oscuro (docs/interfaz.md §3): claro intacto, un solo modulo pinta colores,
-- contraste medido contra lo realmente pintado debajo, cambio, guardado y valores por omision.
-- Desde la raiz, tras `python3 -I tools/build.py --no-tns` (lo hace tools/run_tests.sh).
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
local function eq(a, b, msg) check(a == b, msg .. ": esperado " .. tostring(b) .. ", obtenido " .. tostring(a)) end

local ED, H = env.require("ui.modelo_ed"), env.require("ui.herramientas")
local R, U = env.require("ui.resultados"), env.require("ui.unidades")
local M, D = env.require("ui.memoria"), env.require("ui.dialogo")
local T = env.require("ui.tema")
local GR, VD = env.require("ui.grilla"), env.require("ui.variable")
local CAT, PL = env.require("ui.catalogo"), env.require("ui.plantillas")

local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max
local W, HH = mock.W, mock.H
local function key(k) mock.key(k) end
local function cerrar() for _ = 1, 6 do if D.activo() then key("escape") end end end

print("-- un solo modulo llama a setColorRGB")
local p = io.popen("grep -rl setColorRGB src")
local quien = p:read("*a"); p:close()
eq(quien, "src/ui/tema.lua\n", "archivos con setColorRGB")

print("-- en claro el color pasa tal cual")
local ultimo
local gc = { setColorRGB = function(_, r, g, b) ultimo = r * 65536 + g * 256 + b end }
for k = 0, 16777215, 4099 do
  T.col(gc, floor(k / 65536), floor(k / 256) % 256, k % 256)
  if ultimo ~= k then check(false, "claro altera " .. k); break end
end
check(true, "claro")

-- ------------------------------------------------------------------ contraste
local function lum(c)
  local function f(v)
    v = v / 255
    if v <= 0.03928 then return v / 12.92 end
    return ((v + 0.055) / 1.055) ^ 2.4
  end
  return 0.2126 * f(c[1]) + 0.7152 * f(c[2]) + 0.0722 * f(c[3])
end
local function razon(a, b)
  local x, y = lum(a), lum(b)
  if x < y then x, y = y, x end
  return (x + 0.05) / (y + 0.05)
end
local function clave(c) return c[1] .. "," .. c[2] .. "," .. c[3] end

-- colores oscuros que no son texto ni linea de informacion
local REJILLA = "40,43,53"        -- rejilla: tenue a proposito
local RELLENO = "30,52,88"        -- area bajo la curva de la Memoria: se pinta a lineas, es fondo

local fondo = {}       -- todo relleno (para el texto)
local sup = {}         -- solo superficies: las lineas cruzan puntas de flecha y nudos sin problema
local function punto(x, y, capa)
  if x < 0 or y < 0 or x >= W or y >= HH then return nil end
  return (capa or fondo)[y * W + x]
end
local function caja(x, y, w, h, c, marca)
  for j = max(0, y), min(HH, y + h) - 1 do
    for i = max(0, x), min(W, x + w) - 1 do
      fondo[j * W + i] = c
      if not marca then sup[j * W + i] = c end
    end
  end
end
local function poligono(t, c)
  local x0, x1 = 1e9, -1e9
  for i = 1, #t, 2 do x0, x1 = min(x0, t[i]), max(x1, t[i]) end
  local y0, y1 = 1e9, -1e9
  for i = 2, #t, 2 do y0, y1 = min(y0, t[i]), max(y1, t[i]) end
  for y = max(0, y0), min(HH - 1, y1) do
    local xs, n = {}, #t / 2
    for i = 0, n - 1 do
      local ax, ay = t[2 * i + 1], t[2 * i + 2]
      local j = (i + 1) % n
      local bx, by = t[2 * j + 1], t[2 * j + 2]
      if (ay <= y and by > y) or (by <= y and ay > y) then xs[#xs + 1] = ax + (y - ay) * (bx - ax) / (by - ay) end
    end
    table.sort(xs)
    for i = 1, #xs - 1, 2 do caja(ceil(xs[i]), y, floor(xs[i + 1]) - ceil(xs[i]) + 1, 1, c, (x1 - x0) * (y1 - y0) < 600) end
  end
end
local function disco(x, y, w, h, c)
  local cx, cy = x + w / 2, y + h / 2
  for j = floor(y), ceil(y + h) do
    for i = floor(x), ceil(x + w) do
      if ((i - cx) * 2 / w) ^ 2 + ((j - cy) * 2 / h) ^ 2 <= 1 and punto(i, j) then fondo[j * W + i] = c end
    end
  end
end

local malos, peor = {}, { texto = 99, linea = 99 }
local function medir(tipo, c, bg, minimo, donde)
  local r = razon(c, bg)
  if r < peor[tipo] then peor[tipo] = r end
  check(r >= minimo, donde)
  if r < minimo then
    local k = tipo .. " " .. clave(c) .. " sobre " .. clave(bg)
    if not malos[k] then malos[k] = true; print(string.format("   %s = %.2f (%s)", k, r, donde)) end
  end
end

-- una linea se ve si contrasta en la mayor parte de su recorrido
local function linea(c, x1, y1, x2, y2, donde)
  local n = max(1, ceil(max(math.abs(x2 - x1), math.abs(y2 - y1))))
  local bien, total, bg = 0, 0, nil
  for i = 0, n do
    local b = punto(floor(x1 + (x2 - x1) * i / n + 0.5), floor(y1 + (y2 - y1) * i / n + 0.5), sup)
    if b then
      total = total + 1
      if razon(c, b) >= 3 then bien = bien + 1 else bg = b end
    end
  end
  if total > 0 then if bien * 2 >= total then checks = checks + 1 else medir("linea", c, bg, 3, donde) end end
end

local pantallas, textos = 0, 0
local function revisar(donde)
  local ops = mock.paint()
  pantallas = pantallas + 1
  for _, op in ipairs(ops) do
    local n, c = op[1], op.color
    if n == "fillRect" then caja(op[2], op[3], op[4], op[5], c)
    elseif n == "fillPolygon" then poligono(op[2], c)
    elseif n == "fillArc" then disco(op[2], op[3], op[4], op[5], c)
    elseif n == "drawString" then
      textos = textos + 1
      local f = op.font
      local x, y, w, h = op[3], op[4], mock.string_width(op[2], f[2], f[3]), mock.string_height(f[3])
      local cuenta, col, total = {}, {}, 0
      for j = y + 2, y + h - 3 do
        for i = x, x + w - 1 do
          local b = punto(i, j)
          if b then
            local k = clave(b)
            cuenta[k], col[k], total = (cuenta[k] or 0) + 1, b, total + 1
          end
        end
      end
      for k, v in pairs(cuenta) do
        if v >= 0.25 * total then medir("texto", c, col[k], 4.5, donde .. " '" .. op[2] .. "'") end
      end
    elseif clave(c) ~= REJILLA then
      if clave(c) == RELLENO then
        if n == "drawLine" then
          for j = min(op[3], op[5]), max(op[3], op[5]) do caja(op[2], j, 1, 1, c) end
        end
      elseif n == "drawLine" then linea(c, op[2], op[3], op[4], op[5], donde .. " linea")
      elseif n == "drawPolyLine" then
        local t = op[2]
        for i = 1, #t - 3, 2 do linea(c, t[i], t[i + 1], t[i + 2], t[i + 3], donde .. " contorno") end
      elseif n == "drawRect" then
        -- un borde se ve si contrasta con lo de dentro o con lo de fuera
        local x, y, w, h = op[2], op[3], op[4], op[5]
        local mejor, bg = 0, nil
        for _, q in ipairs({ { x + floor(w / 2), y + 1 }, { x + floor(w / 2), y - 1 }, { x + 1, y + floor(h / 2) },
                             { x - 1, y + floor(h / 2) } }) do
          local b = punto(q[1], q[2], sup)
          if b and razon(c, b) > mejor then mejor, bg = razon(c, b), b end
        end
        if bg then medir("linea", c, bg, 3, donde .. " borde") end
      elseif n == "drawArc" then
        local cx, cy = op[2] + op[4] / 2, op[3] + op[5] / 2
        local b = punto(floor(cx), floor(op[3]) - 1, sup) or punto(floor(cx), floor(cy), sup)
        local b2 = punto(floor(cx), floor(cy), sup)
        if b and b2 and razon(c, b2) > razon(c, b) then b = b2 end
        if b then medir("linea", c, b, 3, donde .. " arco") end
      end
    end
  end
end

local function foto(n)
  mock.paint()
  mock.dump_ops("build/png/osc_" .. n .. ".json")
  mock.render_png("osc_" .. n)
end
local function ver(donde, n) revisar(donde); if n then foto(n) end end

local function menu(titulo, item)
  for _, mn in ipairs(mock.toolpalette_menu) do
    if mn[1] == titulo then
      for i = 2, #mn do if mn[i][1]:find(item, 1, true) then return mn[i][2] end end
    end
  end
end

key("escape")
H.set_tool("sel")

print("-- menu Ajustes > Tema, con marca y efecto inmediato")
H.ejemplo("Portal")
local claro = mock.paint()
local marcado = mock.marked_changed
local f = menu("Ajustes", "Tema claro / oscuro")
check(f ~= nil, "Ajustes > Tema claro / oscuro")
f()
check(D.activo() and mock.paint() and mock.has_text("[x] Claro") and mock.has_text("[ ] Oscuro"), "marca en Claro")
key("2")
check(T.oscuro and not D.activo(), "queda en oscuro")
check(mock.marked_changed > marcado, "marca el documento")
local oscuro = mock.paint()
eq(#oscuro, #claro, "mismas operaciones")
local geom, otro = true, 0
for i, op in ipairs(oscuro) do
  local a = claro[i]
  if op[1] ~= "setColorRGB" then
    for j = 1, table.maxn(op) do if type(op[j]) ~= "table" and op[j] ~= a[j] then geom = false end end
    if clave(op.color) ~= clave(a.color) then otro = otro + 1 end
  end
end
check(geom, "solo cambian los colores")
check(otro > 50, "los colores cambian")
eq(clave(oscuro[2].color), "18,20,26", "fondo casi negro")
f()
check(mock.paint() and mock.has_text("[x] Oscuro"), "marca en Oscuro")
key("escape")

print("-- guardar y abrir; no pasa por deshacer")
local doc = mock.save()
eq(doc.cfg.tema, "oscuro", "se guarda")
local nodos = #ED.m.nodos
H.deshacer()
check(T.oscuro, "deshacer no toca el tema")
H.rehacer()
eq(#ED.m.nodos, nodos, "rehacer")
T.poner(false)
mock.restore(doc)
check(T.oscuro, "se restaura oscuro")
doc.cfg.tema = nil
mock.restore(doc)
check(not T.oscuro, "documento viejo abre en claro")
T.poner(true); doc.cfg = nil
mock.restore(doc)
check(not T.oscuro, "documento sin cfg abre en claro")
T.poner(true)
cerrar()

print("-- N, V, M, deformada y reacciones se distinguen")
do
  local cols = { { 200, 135, 255 }, { 255, 105, 105 }, { 90, 165, 255 }, { 70, 210, 125 }, { 255, 90, 230 } }
  for i = 1, #cols do
    for j = i + 1, #cols do
      local d = 0
      for k = 1, 3 do d = d + math.abs(cols[i][k] - cols[j][k]) end
      check(d > 120, "diagramas parecidos " .. i .. " " .. j)
    end
  end
end

print("-- contraste: estructura")
H.nuevo(); cerrar(); ver("vacio", "01_vacio")
H.ejemplo("Portal"); H.set_tool("sel"); ver("portal", "02_estructura")
ED.hacer(function(m) m.barras[2].rot_j = true; return true end)
H.sel = { t = "barra", i = 1 }; ver("barra elegida")
H.sel = { t = "nodo", i = 2 }; ver("nodo elegido")
H.sel = nil
for _, t in ipairs({ "nodo", "barra", "apoyo", "carga" }) do
  H.set_tool(t); mock.move(150, 120); ver("herramienta " .. t)
end
H.set_tool("sel")
for _, ej in ipairs(ED.ejemplos) do H.ejemplo(ej); ver(ej) end
H.ejemplo("Cercha"); ver("cercha", "03_cercha")

print("-- contraste: formularios, menus, ayuda y avisos")
H.ejemplo("Portal")
H.menu_tema(); ver("menu tema", "04_menu_tema"); cerrar()
for _, mn in ipairs(mock.toolpalette_menu) do
  for i = 2, #mn do
    local nom = mn[i][1]
    if not nom:find("Ejemplo") and nom ~= "Nuevo" then
      cerrar(); H.ejemplo("Portal"); mn[i][2]()
      ver("menu " .. nom)
      if D.activo() and D.activo().kind == "texto" then
        for _ = 1, 12 do for _ = 1, 10 do key("down") end; ver("texto " .. nom) end
      end
    end
  end
end
cerrar()
H.ayuda(); ver("ayuda", "05_ayuda"); cerrar()
D.aviso("No se puede crear: la barra ya tiene una sección variable.", "Aviso"); ver("aviso"); cerrar()
H.ejemplo("Portal"); H.sel = { t = "barra", i = 2 }; H.editar(); ver("barra", "06_dialogo_barra")
for _ = 1, 8 do key("down"); ver("barra filas") end
cerrar()
H.sel = { t = "nodo", i = 2 }; H.editar(); ver("nodo"); key("1"); ver("nodo 1"); cerrar()
H.sel = nil
H.set_unidades("kN-m")
GR.abrir(); ver("grilla", "07_grilla_vista")
key("enter"); cerrar(); H.set_tool("sel"); ver("con grilla", "08_grilla")
ED.hacer(ED.quitar_grilla)
for _, id in ipairs({ "rect", "i", "tubo", "tubor" }) do
  for _, s in ipairs(env.require("core.catalogo").secciones) do
    if s.id == id then
      CAT.abrir({}, function() end)
      for k, x in ipairs(env.require("core.catalogo").secciones) do if x.id == id then key(tostring(k)) end end
      ver("catalogo " .. id, id == "i" and "09_catalogo" or nil)
      cerrar()
    end
  end
end
for _, id in ipairs({ "viga", "portico", "cercha", "arco" }) do
  PL.abrir(id); ver("plantilla " .. id, id == "portico" and "10_plantilla" or nil); cerrar()
end
H.ejemplo("Viga apoyada")
VD.abrir(1); ver("variable menu"); key("1"); ver("variable", "11_variable"); cerrar()

print("-- contraste: vistas de Diagramas")
for _, ej in ipairs(ED.ejemplos) do
  cerrar(); H.ejemplo(ej); H.resolver()
  for _, v in ipairs({ "reac", "N", "V", "M", "def", "tabla", "ecs" }) do
    R.set_vista(v)
    local n = nil
    if ej == "Portal" and v == "M" then n = "12_momento" elseif ej == "Cercha" and v == "N" then n = "13_cercha_N"
    elseif ej == "Portal" and v == "def" then n = "14_deformada" end
    ver(ej .. " " .. v, n)
    if v == "tabla" or v == "ecs" then
      for _ = 1, 6 do for _ = 1, 8 do key("down") end; ver(ej .. " " .. v) end
    else
      for _ = 1, 5 do key("right"); ver(ej .. " cursor " .. v) end
      mock.move(100, 100); ver(ej .. " puntero " .. v)
    end
  end
end
cerrar(); H.ejemplo("Viga continua"); H.resolver(); R.set_vista("V")
H.buscar_x(); ver("buscar"); key("enter"); ver("buscar lista", "15_buscar"); key("enter"); ver("buscar cursor"); cerrar()
H.nuevo(); cerrar()
ED.hacer(function(m)
  m.nodos[1] = { x = 0, y = 0 }; m.nodos[2] = { x = 4, y = 0 }
  m.barras[1] = { ni = 1, nj = 2, E = 2e8, A = 0.01, I = 1e-4, tipo = "portico", cargas = {} }
  return true
end)
H.resolver(); R.set_vista("M"); ver("error", "16_error")

print("-- contraste: Memoria de todos los metodos")
local graficas = 0
for _, ej in ipairs({ "Viga continua", "Portal", "Cercha" }) do
  cerrar(); H.ejemplo(ej); H.resolver(); R.set_vista("mem")
  for i = 1, #M.METODOS do
    M.elegir_metodo(i); mock.paint()
    local d = M.documento()
    for c = 1, d and #d.caps or 0 do
      M.ir_cap(c); ver(ej .. " met" .. i .. " cap" .. c)
      if c < 4 then
        for _ = 1, 2 do for _ = 1, 9 do key("down") end; ver(ej .. " met" .. i .. " cap" .. c) end
      end
      local nombre = M.nombre_metodo(i):lower()
      if ej == "Viga continua" and nombre:find("influencia", 1, true) and graficas < 1 then
        for _ = 1, 40 do
          local hay = false
          for _, op in ipairs(mock.paint()) do
            if op[1] == "drawLine" and clave(op.color) == RELLENO then hay = true; break end
          end
          if hay then graficas = 1; ver("influencia", "17_influencia"); break end
          key("down")
        end
      end
    end
  end
  M.elegir_metodo(1); M.ir_cap(2); foto(ej == "Portal" and "18_memoria" or (ej == "Cercha" and "19_memoria_cercha" or "20_memoria_viga"))
  M.indice(); ver("indice"); cerrar()
  M.menu_metodo(); ver("menu metodo"); cerrar()
end
eq(graficas, 1, "se reviso una linea de influencia")
print(string.format("   %d pantallas, %d textos; peor texto %.2f, peor linea %.2f", pantallas, textos,
  peor.texto, peor.linea))

print("-- valores por omision redondos en la unidad activa")
T.poner(false)
local function campos()
  local t = {}
  for _, c in ipairs(D.activo().campos) do t[c.id] = c.buf end
  return t
end
local function variable() cerrar(); VD.abrir(1); key("1"); return campos() end
local function viga() cerrar(); PL.abrir("viga"); return campos() end
H.set_unidades("kN-m"); cerrar(); H.ejemplo("Viga apoyada")
ED.hacer(function(m) m.barras[1].h = 0.4; return true end)
VD.memoria, PL.memoria = {}, {}
local v = variable()
eq(v.hi, "80", "kN-m hi"); eq(v.b, "20", "kN-m b")
key("enter"); H.deshacer()
viga(); key("escape")
cerrar(); H.set_unidades("kN-in")
v = variable()
eq(v.hi, "31", "in: doble del canto, redondo"); eq(v.b, "8", "in: ancho por omision"); eq(v.Lc, "59", "in: cartela")
eq(v.hj, "15.748", "in: el canto de la barra es dato del modelo")
check(tonumber(viga().w) == 0.2, "in: w por omision " .. viga().w)
cerrar(); H.set_unidades("lbf-ft")
eq(viga().w, "500", "ft: w por omision")
-- lo que el usuario teclea si se recuerda y se convierte
cerrar(); H.set_unidades("kN-m")
viga(); D.activo().campos[7].buf = "12"; key("escape")
cerrar(); H.set_unidades("kN-cm")
eq(viga().w, "0.12", "lo tecleado se convierte")
cerrar()

print(string.format("== test_tema: %d comprobaciones, %d fallo(s)", checks, fails))
os.exit(fails == 0 and 0 or 1)
