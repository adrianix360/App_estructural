-- test_idioma.lua - Ingles (docs/interfaz.md §4): espanol intacto, sin restos de espanol en ingles, diccionario
-- sin entradas muertas, numeros y unidades conservados, textos que caben, cambio y guardado.
-- Desde la raiz, tras `python3 -I tools/build.py --no-tns` (lo hace tools/run_tests.sh).
local mock = dofile("tests/mock_nspire.lua")
local recorrer = dofile("tests/recorrido_idioma.lua")

local fails, checks = 0, 0
local function check(cond, msg)
  checks = checks + 1
  if not cond then
    fails = fails + 1
    if fails <= 60 then print("FALLO: " .. tostring(msg)) end
  end
end

-- ------------------------------------------------------------------ espanol
local function firma(ops)
  local t = {}
  for i, op in ipairs(ops) do
    local p = {}
    for j = 1, table.maxn(op) do
      local v = op[j]
      p[j] = type(v) == "table" and table.concat(v, ",") or tostring(v)
    end
    t[i] = table.concat(p, " ") .. "/" .. table.concat(op.color, ",") .. "/" .. table.concat(op.font, ",")
  end
  return table.concat(t, "\n")
end
local antes, truncados_es = {}, 0
local function truncado(ops)
  local n = 0
  for _, t in ipairs(mock.screen_text(ops)) do
    if t.y >= 196 and t.text:sub(-2) == ".." then n = n + 1 end
  end
  return n
end
print("-- espanol: igual antes y despues de pasar por el ingles")
recorrer(mock, false, function(_, ops) antes[#antes + 1] = firma(ops); truncados_es = truncados_es + truncado(ops) end)
local n, distintas = 0, 0
recorrer(mock, "ida", function(tag, ops)
  n = n + 1
  if firma(ops) ~= antes[n] then distintas = distintas + 1; if distintas <= 3 then print("   distinta: " .. tag) end end
end)
check(n == #antes and distintas == 0, "espanol distinto en " .. distintas .. " de " .. n .. "/" .. #antes)

-- ------------------------------------------------------------------- ingles
local PALABRAS = {}
for w in ([[de la el los las del al en es un una con sin por para que se su lo y o no-es barra barras nodo nodos
  nudo nudos carga cargas apoyo apoyos viga vigas marco marcos cercha cerchas rodillo empotrado articulado
  resorte asentamiento momento cortante deformada flecha tramo tramos luz altura ancho canto seccion modelo
  grilla rejilla ajustes archivo ayuda vista guardar abrir borrar nuevo deshacer rehacer resolver unidades
  tema claro oscuro elegir clic tecla toca ahora todas todos aplicar quitar aceptar cancelar aviso error debe
  mayor menor valor valores numero valido falta puede haber hay ningun ninguna mecanismo inestable
  isostatica hiperestatica desde hasta arriba abajo derecha izquierda rigidez metodo memoria tabla
  ecuaciones reacciones desplazamientos equilibrio extremo magnitud alcance si]]):gmatch("%S+") do
  PALABRAS[w] = true
end
PALABRAS["no-es"], PALABRAS.error, PALABRAS.no = nil, nil, nil          -- tambien son ingles
local PERMITIDO = { "Adrián Castro Ramírez", "Español", "Tabla nodo", "Modelo%d+", "'Nodo'", "«", "»" }
local function cortado(s) return s:sub(-2) == ".." and s:sub(-3) ~= "..." end
local function sospecha(s)
  for _, p in ipairs(PERMITIDO) do s = s:gsub(p, "") end
  if s:find("\195[\129\137\141\145\147\154\161\169\173\177\179\186]") or s:find("\194[\161\191]") then
    return "tilde o ñ"
  end
  for w in s:gmatch("[%a]+") do
    if PALABRAS[w:lower()] and #w > 1 and w ~= "DEL" then return "palabra '" .. w .. "'" end     -- DEL: la tecla
  end
end

local UNIDADES = { "kN", "kgf", "tf", "lbf", "kip", "mm", "cm", "ft", "GPa", "ksi", "mrad", "°C", "°F" }
local function medidas(s)
  local t = {}
  for x in s:gmatch("%d+%.?%d*") do t[#t + 1] = (x:gsub("%.$", "")) end
  local palabras = " " .. s:gsub("[%s%(%)%[%]%.,:;=|/·]+", " ") .. " "
  for _, u in ipairs(UNIDADES) do
    local _, k = palabras:gsub(" " .. u .. " ", " " .. u .. " ")
    if k > 0 then t[#t + 1] = u .. k end
  end
  return table.concat(t, " ")
end

local I, usadas, dic
local vistos, solapes, pantallas, truncados_en = {}, {}, 0, 0
local traducciones = 0
local function revisar(tag, ops, en_memoria, env)
  pantallas = pantallas + 1
  local D, Mem = env.require("ui.dialogo"), env.require("ui.memoria")
  if not I then
    I = env.require("ui.idioma")
    usadas, dic = I.usadas, I.dic
    local t = I.t
    I.t = function(s)
      local r = t(s)
      if I.en and r ~= s then
        traducciones = traducciones + 1
        if medidas(s) ~= medidas(r) then check(false, "numeros o unidades: '" .. s .. "' -> '" .. r .. "'") end
      end
      return r
    end
    ops = mock.paint()
  end
  if en_memoria then                 -- la hoja de la Memoria queda en espanol: se revisa sin ella
    local pintar = Mem.pintar
    Mem.pintar = function() end
    ops = mock.paint()
    Mem.pintar = pintar
  end
  truncados_en = truncados_en + truncado(ops)
  local d, desde = D.activo(), nil
  if d then
    for i, op in ipairs(ops) do
      if op[1] == "fillRect" and op[2] == d.bx and op[3] == d.by and op[4] == d.bw and op[5] == d.bh then desde = i end
    end
  end
  local filas = {}
  for i, op in ipairs(ops) do
    if op[1] == "drawString" then
      local s, x, y, f = op[2], op[3], op[4], op.font
      local w = mock.string_width(s, f[2], f[3])
      -- renglones sin traducir a proposito: capitulos de la Memoria y nombres del usuario (menu "crudo")
      if not vistos[s] and not (d and d.crudo and desde and i > desde and x == d.bx + 8) then
        vistos[s] = true
        local por = sospecha(s)
        check(not por, "espanol (" .. tostring(por) .. ") en " .. tag .. ": '" .. s .. "'")
      end
      if desde and i > desde then
        check(x >= d.bx and x + w <= d.bx + d.bw, "fuera del dialogo en " .. tag .. ": '" .. s .. "'")
        check(not cortado(s), "recortado en " .. tag .. ": '" .. s .. "'")
      elseif not d then
        check(x >= 0 and x + w <= mock.W, "fuera de pantalla en " .. tag .. ": '" .. s .. "'")
        if y < 196 then check(not cortado(s), "recortado en " .. tag .. ": '" .. s .. "'") end
        -- columnas y textos del mismo renglon que se pisan (cabeceras, tabla, barra de estado)
        if y >= 196 or env.require("ui.resultados").modo == "tabla" then
          for _, o in ipairs(filas[y] or {}) do
            if x < o[2] - 1 and o[1] < x + w - 1 then solapes[o[3] .. " | " .. s] = tag end
          end
          filas[y] = filas[y] or {}
          table.insert(filas[y], { x, x + w, s })
        end
      end
    end
  end
  -- botones y pestanas
  local H = env.require("ui.herramientas")
  for _, lista in ipairs({ H.botones, H.pestanas }) do
    local estilo = lista == H.pestanas and "b" or "r"       -- la pestana activa va en negrita
    for _, b in ipairs(lista) do
      if b.txt then check(mock.string_width(I.t(b.txt), estilo, 9) <= b.w, "boton: " .. I.t(b.txt)) end
    end
  end
end
print("-- ingles: todas las pantallas sin espanol y sin salirse")
recorrer(mock, true, revisar)
for k, tag in pairs(solapes) do check(false, "se pisan en " .. tag .. ": " .. k) end
check(truncados_en <= truncados_es, "barra de estado recortada " .. truncados_en .. " veces (espanol " .. truncados_es .. ")")

print("-- diccionario: marcadores y entradas sin uso")
local fuentes = {}
local p = io.popen("find src -name '*.lua' ! -name idioma.lua")
for f in p:read("*a"):gmatch("[^\n]+") do
  local fh = assert(io.open(f, "rb")); fuentes[#fuentes + 1] = fh:read("*a"); fh:close()
end
p:close()
fuentes = table.concat(fuentes, "\n")
local function marcas(s) return (s:gsub("[^#{}]", "")) end
local entradas, sin_uso = 0, 0
for k, v in pairs(dic) do
  entradas = entradas + 1
  check(marcas(k) == marcas(v), "marcadores: '" .. k .. "' -> '" .. v .. "'")
  if not usadas[k] then
    sin_uso = sin_uso + 1
    for trozo in k:gmatch("[^#{}\n]+") do
      -- un mensaje armado por piezas ("Más de " .. n .. " nodos" .. ": pulse R") se busca palabra por palabra
      local esta = fuentes:find(trozo, 1, true) ~= nil
      if not esta then
        esta = true
        for w in trozo:gmatch("[%a\128-\255]+") do esta = esta and fuentes:find(w, 1, true) ~= nil end
      end
      if not esta then check(false, "entrada que no esta en el codigo: '" .. k .. "'"); break end
    end
  end
end
local repetidas, ya = {}, {}
for l in assert(io.open("src/ui/idioma.lua", "rb")):read("*a"):gmatch("[^\n]+") do
  local k = l:match("^([^\t]+)\t[^\t]*$")
  if k then if ya[k] then repetidas[#repetidas + 1] = k end; ya[k] = true end
end
check(#repetidas == 0, "claves repetidas: " .. table.concat(repetidas, "; "))

-- ------------------------------------------------- cambio, guardado, omision
print("-- Ajustes > Idioma: marca, efecto inmediato, menu de la calculadora, documento")
local env = mock.load_app("build/app.lua")
local ED, H, D = env.require("ui.modelo_ed"), env.require("ui.herramientas"), env.require("ui.dialogo")
I = env.require("ui.idioma")
local function menu(titulo, item)
  for _, mn in ipairs(mock.toolpalette_menu) do
    if mn[1] == titulo then
      for i = 2, #mn do if mn[i][1] == item then return mn[i][2] end end
    end
  end
end
mock.key("escape"); H.ejemplo("Portal")
check(not I.en, "abre en espanol")
local f = menu("Ajustes", "Idioma / Language")
check(f ~= nil, "Ajustes > Idioma / Language")
f(); mock.paint()
check(mock.has_text("[x] Español") and mock.has_text("[ ] English"), "marca en Español")
local marcado = mock.marked_changed
mock.key("2"); mock.paint()
check(I.en and not D.activo() and mock.has_text("Structure"), "queda en ingles al momento")
check(mock.marked_changed > marcado, "marca el documento")
check(menu("Settings", "Idioma / Language") and menu("File", "Example: Simple beam") and menu("Tools", "Solve (R)"),
  "menu de la calculadora en ingles")
menu("File", "Example: Simple beam")()
check(#ED.m.barras == 1, "el ejemplo en ingles carga el mismo modelo")
menu("Settings", "Idioma / Language")(); mock.paint()
check(mock.has_text("[x] English"), "marca en English"); mock.key("escape")
local doc = mock.save()
check(doc.cfg.idioma == "en", "se guarda")
H.deshacer(); check(I.en, "deshacer no toca el idioma"); H.rehacer()
H.set_idioma(false)
check(menu("Ajustes", "Unidades... (Q)") and mock.save().cfg.idioma == "es", "vuelve al espanol")
mock.restore(doc)
check(I.en and menu("Settings", "Units... (Q)"), "se restaura en ingles, menu incluido")
doc.cfg.idioma = nil
mock.restore(doc)
check(not I.en and menu("Ajustes", "Unidades... (Q)"), "documento viejo abre en espanol")
H.set_idioma(true); doc.cfg = nil; mock.restore(doc)
check(not I.en, "documento sin cfg abre en espanol")

-- ------------------------------------------------------------------- fotos
print("-- fotos build/png/ing_*")
H.set_idioma(true)
local R, M, T = env.require("ui.resultados"), env.require("ui.memoria"), env.require("ui.tema")
local PL, CAT = env.require("ui.plantillas"), env.require("ui.catalogo")
local nf = 0
local function foto(nombre)
  nf = nf + 1
  local n = string.format("ing_%02d_%s", nf, nombre)
  mock.paint(); mock.dump_ops("build/png/" .. n .. ".json"); mock.render_png(n)
end
local function cerrar() for _ = 1, 6 do if D.activo() then mock.key("escape") end end end
H.nuevo(); cerrar(); H.msg = nil; foto("vacio")
H.ejemplo("Portal"); H.set_tool("sel"); H.sel = { t = "barra", i = 2 }; H.msg = nil; foto("portal")
H.editar(); foto("barra"); cerrar()
H.menu_carga_barra(2); foto("cargas"); mock.key("1"); foto("tipos"); cerrar()
H.menu_apoyo(1); foto("apoyo"); cerrar()
H.menu_idioma(); foto("idioma"); cerrar()
PL.abrir("cercha"); foto("plantilla"); cerrar()
CAT.abrir({}, function() end); mock.key("5"); foto("catalogo"); cerrar()
H.ayuda(); foto("ayuda"); cerrar()
H.leyenda(); foto("leyenda"); cerrar()
H.sel = nil; H.resolver(); cerrar(); R.set_vista("M"); H.msg = nil; foto("momento")
R.set_vista("def"); H.msg = nil; foto("deformada")
R.set_vista("tabla"); foto("tabla")
for _ = 1, 12 do mock.key("down") end; foto("tabla_abajo")
R.set_vista("ecs"); foto("ecs")
H.buscar_x(); foto("buscar"); cerrar()
R.set_vista("mem"); H.msg = nil; foto("memoria")
M.menu_metodo(); foto("metodos"); cerrar()
H.ejemplo("Cercha"); H.resolver(); cerrar(); R.set_vista("N"); H.msg = nil; foto("cercha_N")
H.nuevo(); cerrar()
ED.hacer(function(m)
  m.nodos[1] = { x = 0, y = 0 }; m.nodos[2] = { x = 4, y = 0 }
  m.barras[1] = { ni = 1, nj = 2, E = 2e8, A = 0.01, I = 1e-4, tipo = "portico", cargas = {} }
  return true
end)
H.resolver(); R.set_vista("M"); foto("error")

print(string.format("   %d pantallas en ingles, %d textos distintos, %d entradas (%d solo en el codigo)", pantallas,
  (function() local k = 0; for _ in pairs(vistos) do k = k + 1 end; return k end)(), entradas, sin_uso))
print(string.format("== test_idioma: %d comprobaciones, %d fallo(s)", checks, fails))
os.exit(fails == 0 and 0 or 1)
