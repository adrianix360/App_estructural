-- test_propiedades.lua - Propiedades de barra (grupo F): catalogo, barra rigida, barra resorte y
-- EI relativo. Uso: desde la raiz, tras `python -I tools/build.py --no-tns`. PNG en build/png/prop_NN_*.png
local mock = dofile("tests/mock_nspire.lua")
local env = mock.load_app("build/app.lua")

local fails, checks = 0, 0
local function check(cond, msg)
  checks = checks + 1
  if not cond then
    fails = fails + 1
    print("FALLO: " .. tostring(msg))
  end
end
local function eq(a, b, msg) check(a == b, (msg or "eq") .. ": esperado " .. tostring(b) .. ", obtenido " .. tostring(a)) end
local function near(a, b, msg, tol)
  tol = tol or 1e-9
  check(type(a) == "number" and math.abs(a - b) <= tol * math.max(1, math.abs(b)),
    (msg or "near") .. ": esperado " .. tostring(b) .. ", obtenido " .. tostring(a))
end

local ED = env.require("ui.modelo_ed")
local V = env.require("ui.vista")
local D = env.require("ui.dialogo")
local H = env.require("ui.herramientas")
local Res = env.require("ui.resultados")
local Mem = env.require("ui.memoria")
local U = env.require("ui.unidades")
local S = env.require("core.solver")
local C = env.require("core.catalogo")

local pi = math.pi

-- ---------------------------------------------- catalogo contra integracion numerica
print("-- catalogo")
do
  -- ancho macizo a la altura y (desde la cara inferior), escrito aqui aparte del modulo
  local function cuerda(r, y) local d = r * r - (y - r) ^ 2; return d > 0 and 2 * math.sqrt(d) or 0 end
  local casos = {
    { "rect", { b = 0.2, h = 0.45 }, 0.45, function() return 0.2 end },
    { "circ", { d = 0.3 }, 0.3, function(y) return cuerda(0.15, y) end },
    { "tubo", { d = 0.3, t = 0.02 }, 0.3, function(y)
      local di = (y > 0.02 and y < 0.28) and cuerda(0.13, y - 0.02) or 0
      return cuerda(0.15, y) - di end },
    { "tubor", { b = 0.15, h = 0.25, t = 0.01 }, 0.25, function(y)
      return (y < 0.01 or y > 0.24) and 0.15 or 0.02 end },
    { "i", { h = 0.3, bf = 0.15, tf = 0.012, tw = 0.008 }, 0.3, function(y)
      return (y < 0.012 or y > 0.288) and 0.15 or 0.008 end },
    { "t", { h = 0.3, bf = 0.2, tf = 0.05, tw = 0.08 }, 0.3, function(y) return (y > 0.25) and 0.2 or 0.08 end },
  }
  for _, c in ipairs(casos) do
    local id, d, h, w = c[1], c[2], c[3], c[4]
    local n = 200000
    local A, Sy, I = 0, 0, 0
    local dy = h / n
    for k = 1, n do local y = (k - 0.5) * dy; local a = w(y) * dy; A = A + a; Sy = Sy + a * y end
    local yc = Sy / A
    for k = 1, n do local y = (k - 0.5) * dy; I = I + w(y) * dy * (y - yc) ^ 2 end
    local p = C.generar(id, d)
    near(p.A, A, id .. " A", 1e-6); near(p.yc, yc, id .. " yc", 1e-6); near(p.I, I, id .. " I", 1e-7)
    check(math.abs(p.A / A - 1) < 2e-5 and math.abs(p.I / I - 1) < 2e-5, id .. " error relativo A, I")
    near(p.h, h, id .. " h")
  end
  check(C.generar("tubo", { d = 0.1, t = 0.06 }) == nil, "tubo con pared imposible")
  check(C.generar("rect", { b = 0, h = 1 }) == nil, "medida cero")
  for _, m in ipairs(C.materiales) do
    if m.id == "c28" then near(m.E, 4700 * math.sqrt(28) * 1000, "E concreto 28") end
  end
end

-- ------------------------------------------------------------------ modelos
local function nuevo_m(nodos, barras, extra)
  local m = ED.nuevo()
  for _, n in ipairs(nodos) do ED.agregar_nodo(m, n[1], n[2]) end
  for _, b in ipairs(barras) do
    local e = ED.agregar_barra(m, b[1], b[2], ED.PROPS_DEFECTO)
    for k, v in pairs(b) do if type(k) == "string" then m.barras[e][k] = v end end
  end
  if extra then extra(m) end
  return m
end
local function w(m, e, q) assert(ED.agregar_carga_barra(m, e, { t = "w", a = 0, b = ED.longitud(m, e), w1 = q, w2 = q, dir = "GY" })) end
local function ap(m, i, t) ED.set_apoyo_tipo(m, i, t) end
local function resolver(m)
  local res, err = S.resolver(ED.calculo(m))
  if not res then error("no resuelve: " .. err.msg, 2) end
  return res
end

-- portico con la viga de tipo dado
local function portico(viga, col)
  return nuevo_m({ { 0, 0 }, { 0, 3 }, { 5, 3 }, { 5, 0 } },
    { { 1, 2 }, { 2, 3 }, { 3, 4 } }, function(m)
      for k, v in pairs(viga or {}) do m.barras[2][k] = v end
      for k, v in pairs(col or {}) do m.barras[1][k] = v; m.barras[3][k] = v end
      ap(m, 1, "empotrado"); ap(m, 4, "empotrado")
      ED.set_carga_nodo(m, 2, 20, 0, 0); w(m, 2, -12)
    end)
end

-- ------------------------------------------------------------------ rigida
print("-- barra rigida")
do
  local m = portico({ tipo = "rigida" })
  local mc = ED.calculo(m)
  check(mc ~= m, "rigida: se traduce")
  eq(#mc.barras, 3, "mismas barras"); eq(mc.barras[2].tipo, "portico", "rigida -> marco")
  near(mc.barras[2].A, 1e4 * 0.01, "A = 1e4 x"); near(mc.barras[2].I, 1e4 * 1e-4, "I = 1e4 x")
  eq(m.barras[2].tipo, "rigida", "el original no cambia")
  check(ED.calculo(m) == mc, "cache")
  ED.cambio()
  check(ED.calculo(m) ~= mc, "cache se invalida con el cambio")
  local p = portico(); check(ED.calculo(p) == p, "sin barras especiales: la misma tabla")
  local res = resolver(m)
  local grande = resolver(portico({ A = 1e3, I = 10 }))
  for i = 1, 4 do
    for _, k in ipairs({ "ux", "uy", "rz" }) do
      check(math.abs(res.d[i][k] - grande.d[i][k]) < 2e-3 * math.abs(grande.d[2].ux) + 1e-9, "rigida vs A,I grandes " .. i .. k)
    end
  end
  -- cuerpo rigido: mismo giro en los extremos, sin acortamiento y flecha = giro x L
  local a, b = res.d[2], res.d[3]
  -- comparado con lo que se deforma la estructura (deriva ux y giro de deriva ux/3)
  local esc = math.abs(a.ux)
  check(math.abs(a.rz - b.rz) < 2e-3 * esc / 3, "giros iguales")
  check(math.abs(b.ux - a.ux) < 1e-3 * esc, "no se acorta")
  check(math.abs((b.uy - a.uy) - a.rz * 5) < 2e-3 * esc / 3 * 5, "uy_j - uy_i = θ·L")
  check(res.equilibrio.rel < 1e-8, "equilibrio")
  -- barra rigida inclinada en voladizo desde un resorte de giro: gira como cuerpo rigido
  local v = nuevo_m({ { 0, 0 }, { 3, 4 } }, { { 1, 2, tipo = "rigida" } }, function(mm)
    mm.nodos[1].apoyo = { ux = true, uy = true, rz = false, kx = 0, ky = 0, kr = 1000, dx = 0, dy = 0, drz = 0 }
    ED.set_carga_nodo(mm, 2, 0, -10, 0)
  end)
  local r = resolver(v)
  local th = -10 * 3 / 1000
  near(r.d[2].rz, th, "giro = M/kr", 1e-3); near(r.d[2].ux, -th * 4, "ux cuerpo rigido", 1e-3)
  near(r.d[2].uy, th * 3, "uy cuerpo rigido", 1e-3)
end

-- ------------------------------------------------------------------ resorte
print("-- barra resorte")
do
  local m = nuevo_m({ { 0, 0 }, { 0, 2 } }, { { 1, 2, tipo = "resorte", k = 400 } }, function(mm)
    ap(mm, 1, "articulado"); ap(mm, 2, "rodilloY")
    ED.set_carga_nodo(mm, 2, 0, -10, 0)
  end)
  local mc = ED.calculo(m)
  eq(mc.barras[1].tipo, "cercha", "resorte -> biarticulada")
  near(mc.barras[1].E * mc.barras[1].A, 400 * 2, "E·A = k·L")
  local r = resolver(m)
  near(r.d[2].uy, -10 / 400, "δ = P/k")
  local ok, msg = ED.agregar_carga_barra(m, 1, { t = "w", a = 0, b = 2, w1 = -1, w2 = -1, dir = "GY" })
  check(not ok and msg:find("resorte"), "resorte sin cargas de barra: " .. tostring(msg))
  check(not ED.validar_carga(m, 1, { t = "T", du = 10, dg = 0 }), "ni termica")
  -- voladizo apoyado en resorte: barra resorte contra apoyo elastico ky
  local function viga() return nuevo_m({ { 0, 0 }, { 4, 0 } }, { { 1, 2 } }, function(mm) ap(mm, 1, "empotrado"); w(mm, 1, -10) end) end
  local a = viga()
  ED.set_resorte(a, 2, 0, 1500, 0)
  local b = viga()
  ED.agregar_nodo(b, 4, -1.5)
  local e = ED.agregar_barra(b, 3, 2, ED.PROPS_DEFECTO)
  b.barras[e].tipo, b.barras[e].k = "resorte", 1500
  ap(b, 3, "articulado")
  local ra, rb = resolver(a), resolver(b)
  near(rb.d[2].uy, ra.d[2].uy, "resorte vs apoyo ky: flecha", 1e-9)
  near(rb.reac[3].ry, ra.reac[2].ry, "resorte vs apoyo ky: fuerza", 1e-9)
  near(rb.reac[3].ry, -1500 * rb.d[2].uy, "F = k·δ", 1e-9)
  -- dividir: dos resortes en serie equivalentes
  ED.dividir_barra(b, e, 0.5)
  local k1, k2 = b.barras[e].k, b.barras[#b.barras].k
  near(1 / (1 / k1 + 1 / k2), 1500, "serie equivalente")
  eq(b.barras[#b.barras].tipo, "resorte", "sigue siendo resorte")
end

-- ------------------------------------------------------------------ EI relativo
print("-- EI relativo")
do
  local rel = portico({ rel = true, EI = 2 }, { rel = true, EI = 1 })
  local mc = ED.calculo(rel)
  check(mc.rel and not mc.error, "modelo relativo")
  near(mc.barras[2].E * mc.barras[2].I, 2, "EI = n")
  near(mc.barras[2].E * mc.barras[2].A, 1e4 * 2 / 25, "EA = 1e4·EI/L²")
  local EI0 = 2e4
  local real = portico({ E = EI0, I = 2, A = 1e4 * 2 / 25 }, { E = EI0, I = 1, A = 1e4 / 9 })
  local a, b = resolver(rel), resolver(real)
  for i = 2, 3 do
    for _, k in ipairs({ "ux", "uy", "rz" }) do near(a.d[i][k], b.d[i][k] * EI0, "d rel = d real x EI " .. i .. k, 1e-7) end
  end
  for e = 1, 3 do
    for j = 1, 6 do near(a.barras[e].fl[j], b.barras[e].fl[j], "mismas fuerzas " .. e .. "/" .. j, 1e-7) end
  end
  -- mezcla, asentamientos, temperatura: aviso
  local mez = portico({ rel = true, EI = 2 })
  local r, err = S.resolver(ED.calculo(mez))
  check(not r and err.msg:find("No mezcle"), "mezcla: aviso")
  local as = portico({ rel = true, EI = 1 }, { rel = true, EI = 1 })
  ED.set_asentamiento(as, 1, 0, -0.01, 0)
  r, err = S.resolver(ED.calculo(as))
  check(not r and err.msg:find("asentamientos"), "asentamiento con EI relativo: aviso")
  ED.hacer(function() ED.m = mez; return true end)
  local ok, msg = Res.resolver(S, ED.m)
  check(not ok and msg:find("No mezcle"), "aviso al resolver desde la interfaz")
  Res.limpiar()
end

-- -------------------------------------------- guardar, abrir, deshacer, dividir
print("-- persistencia")
do
  local m = portico({ tipo = "rigida" }, { rel = true, EI = 3, sec = "Rect 20x40 cm", h = 0.4, mat = "Acero" })
  m.barras[3].tipo, m.barras[3].k = "resorte", 900
  m.barras[3].cargas = {}
  local n = ED.normalizar(ED.serializar(m))
  eq(n.barras[2].tipo, "rigida", "normalizar: rigida"); eq(n.barras[3].tipo, "resorte", "normalizar: resorte")
  eq(n.barras[3].k, 900, "k"); eq(n.barras[1].EI, 3, "EI"); eq(n.barras[1].rel, true, "rel")
  eq(n.barras[1].sec, "Rect 20x40 cm", "sec"); eq(n.barras[1].h, 0.4, "h"); eq(n.barras[1].mat, "Acero", "mat")
  local viejo = ED.normalizar({ nodos = { { x = 0, y = 0 }, { x = 1, y = 0 } }, barras = { { ni = 1, nj = 2 } } })
  eq(viejo.barras[1].tipo, "portico", "modelo viejo"); eq(viejo.barras[1].rel, nil, "sin rel")
  ED.hacer(function() ED.m = m; return true end)
  ED.guardar_como("esp"); ED.hacer(function(mm) mm.barras[1].EI = 9; return true end)
  ED.abrir("esp"); eq(ED.m.barras[1].EI, 3, "biblioteca")
  ED.deshacer(); eq(ED.m.barras[1].EI, 9, "deshacer")
  ED.hacer(function(mm) return ED.dividir_barra(mm, 1, 1) and true end)
  eq(ED.m.barras[#ED.m.barras].EI, 9, "dividir conserva EI"); eq(ED.m.barras[#ED.m.barras].sec, "Rect 20x40 cm", "dividir conserva sec")
  ED.convertir_todo(ED.m, "cercha")
  eq(ED.m.barras[2].tipo, "rigida", "convertir todo respeta la rigida")
  ED.props.rel, ED.props.EI = true, 4
  ED.importar(ED.exportar())
  eq(ED.props.EI, 4, "props guardadas"); eq(ED.props.rel, true, "props rel")
  ED.props.rel, ED.props.EI = nil, nil
  local T = env.require("core.plantillas")
  local def = T.buscar("viga")
  local val = {}
  for _, c in ipairs(def.campos) do val[c.id] = c.valor end
  local g = T.generar("viga", val, { E = 1, A = 1, I = 1, rel = true, EI = 2, h = 0.3 })
  check(g and g.barras[1].EI == 2 and g.barras[1].h == 0.3, "plantillas copian los campos")
end

-- ------------------------------------------------------------- memoria
print("-- memoria: todos los metodos")
local function textos(v, out)
  if type(v) == "string" then out[#out + 1] = v
  elseif type(v) == "table" then for _, x in pairs(v) do textos(x, out) end end
  return out
end
local usados = {}
local function memoria(nombre, m, rel)
  ED.hacer(function() ED.m = m; return true end)
  ED.reiniciar_historial()
  Res.limpiar(); Mem.reiniciar()
  local ok, msg = Res.resolver(S, ED.m)
  check(ok, nombre .. ": resuelve (" .. tostring(msg) .. ")")
  if not ok then return end
  local n = 0
  local mc = ED.calculo(ED.m)
  for i, ent in ipairs(Mem.METODOS) do
    local met = env.require(ent)
    local okA, si = pcall(met.aplica, mc, Res.res)
    check(okA, nombre .. " " .. ent .. ": aplica sin error " .. tostring(si))
    if okA and si then
      n = n + 1
      usados[ent] = true
      Mem.elegir_metodo(i)
      local doc = Mem.documento()
      for k, cap in ipairs(doc.caps) do
        local okB, B = pcall(cap.bloques)
        check(okB, nombre .. " " .. ent .. " cap " .. k .. ": " .. tostring(B))
        if okB then
          for _, b in ipairs(B) do
            check(b.t ~= "mal", nombre .. " " .. ent .. " cap '" .. cap.titulo .. "': " .. tostring(b.s))
            if rel then
              for _, s in ipairs(textos(b, {})) do
                check(not (s:find("%f[%a]rad%f[%A]") and not s:find("1 rad")) and not s:find("%f[%a]mm%f[%A]"),
                  nombre .. " " .. ent .. ": unidad sin /EI: " .. s)
                if os.getenv("VER_REL") and s:find("%d m%f[%A]") then print(ent, s) end
              end
            end
          end
        end
      end
    end
  end
  check(n >= 3, nombre .. ": pocos metodos aplican (" .. n .. ")")
  mock.paint()
end

local function continua(extra1, extra2)
  return nuevo_m({ { 0, 0 }, { 5, 0 }, { 9, 0 } }, { { 1, 2 }, { 2, 3 } }, function(m)
    for k, v in pairs(extra1 or {}) do m.barras[1][k] = v end
    for k, v in pairs(extra2 or {}) do m.barras[2][k] = v end
    ap(m, 1, "empotrado"); ap(m, 2, "rodilloX"); ap(m, 3, "rodilloX")
    w(m, 1, -10); w(m, 2, -6)
  end)
end
local function voladizo_rigido()
  return nuevo_m({ { 0, 0 }, { 3, 0 }, { 4, 0 } }, { { 1, 2 }, { 2, 3, tipo = "rigida" } }, function(m)
    ap(m, 1, "empotrado"); ED.set_carga_nodo(m, 3, 0, -10, 0)
  end)
end
local function viga_resorte(rel)
  local e = rel and { rel = true, EI = 1 } or {}
  return nuevo_m({ { 0, 0 }, { 4, 0 }, { 4, -2 } }, { { 1, 2, rel = e.rel, EI = e.EI }, { 3, 2, tipo = "resorte", k = rel and 0.2 or 1500 } },
    function(m) ap(m, 1, "empotrado"); ap(m, 3, "articulado"); w(m, 1, -10) end)
end
local function cercha(t)
  return nuevo_m({ { 0, 0 }, { 4, 0 }, { 2, 2 } },
    { { 1, 2, tipo = "cercha" }, { 2, 3, tipo = "cercha" }, { 1, 3, tipo = "cercha" } }, function(m)
      for k, v in pairs(t) do m.barras[2][k] = v end
      ap(m, 1, "articulado"); ap(m, 2, "rodilloX"); ED.set_carga_nodo(m, 3, 5, -10, 0)
    end)
end
memoria("continua rigida", continua(nil, { tipo = "rigida" }))
memoria("voladizo rigido", voladizo_rigido())
memoria("portico viga rigida", portico({ tipo = "rigida" }))
memoria("viga sobre resorte", viga_resorte())
memoria("cercha con resorte", cercha({ tipo = "resorte", k = 2000 }))
memoria("cercha con rigida", cercha({ tipo = "rigida", rot_i = true, rot_j = true }))
memoria("continua EI rel", continua({ rel = true, EI = 2 }, { rel = true, EI = 1 }), true)
memoria("portico EI rel", portico({ rel = true, EI = 2 }, { rel = true, EI = 1 }), true)
memoria("voladizo EI rel", nuevo_m({ { 0, 0 }, { 3, 0 } }, { { 1, 2, rel = true, EI = 1 } },
  function(m) ap(m, 1, "empotrado"); ED.set_carga_nodo(m, 2, 0, -10, 0) end), true)
memoria("viga resorte EI rel", viga_resorte(true), true)
do
  local t = {}
  for k in pairs(usados) do t[#t + 1] = k:match("[^.]+$") end
  table.sort(t)
  print("metodos ejercitados (" .. #t .. "/" .. #Mem.METODOS .. "): " .. table.concat(t, " "))
end

-- ------------------------------------------------------------- interfaz
print("-- interfaz")
local function key(k) mock.key(k) end
local function typed(s) for c in s:gmatch(".") do mock.key(c) end end
local function shown(s) mock.paint(); return (mock.has_text(s)) end
local function px(x) return math.floor(V.ox + x * V.s + 0.5) end
local function py(y) return math.floor(V.oy - y * V.s + 0.5) end
local function clic(x, y) mock.move(px(x), py(y)); mock.click(px(x), py(y)) end
local function dentro(label)
  mock.paint()
  for _, t in ipairs(mock.screen_text()) do
    check(t.x >= 0 and t.x + t.w <= mock.W + 2 and t.y >= 0 and t.y + t.h <= mock.H + 2,
      label .. ": texto fuera de pantalla '" .. t.text .. "'")
  end
end
local function png(name)
  mock.paint()
  mock.dump_ops("build/png/" .. name .. ".json")
  mock.render_png(name)
end
local function abajo(n) for _ = 1, n do key("down") end end

Res.limpiar(); Mem.reiniciar(); U.set("kN-m")
while D.activo() do key("escape") end
local function escena()
  local m = portico({ tipo = "rigida" })
  ED.agregar_nodo(m, 8, 3); ED.agregar_nodo(m, 8, 0)
  local e = ED.agregar_barra(m, 3, 5, ED.PROPS_DEFECTO)
  local r = ED.agregar_barra(m, 6, 5, ED.PROPS_DEFECTO)
  m.barras[r].tipo, m.barras[r].k = "resorte", 3000
  w(m, e, -8)
  ap(m, 6, "articulado")
  ED.hacer(function() ED.m = m; return true end)
  H.set_tool("sel"); V.encuadrar(ED.m)
end
escena()
dentro("modelo"); png("prop_01_modelo_rigida_resorte")

-- dialogo de barra: crear resorte y rigida cambiando el tipo
ED.hacer(function() ED.m = portico(); return true end); V.encuadrar(ED.m); H.set_tool("sel")
clic(2.5, 3); key("enter")
check(shown("Tipo"), "dialogo de barra")
abajo(3); key("right"); key("right"); key("enter")
eq(ED.m.barras[2].tipo, "rigida", "tipo Rígida desde el dialogo")
clic(0, 1.5); key("enter")
abajo(3); key("left"); png("prop_02_dialogo_tipo_resorte")
abajo(5); typed("2500"); key("enter")
eq(ED.m.barras[1].tipo, "resorte", "tipo Resorte"); near(ED.m.barras[1].k, 2500, "k del dialogo")
clic(0, 1.5); key("enter"); dentro("dialogo resorte"); png("prop_03_dialogo_resorte"); key("escape")
H.sel = { t = "barra", i = 1 }; H.menu_carga_barra(1)
check(D.activo() == nil and shown("no admite cargas"), "cargas en resorte: aviso")
png("prop_04_aviso_resorte")
-- resorte sobre barra con cargas: se avisa
H.sel = { t = "barra", i = 2 }; H.set_tool("sel"); clic(2.5, 3); key("enter")
abajo(3); key("right"); abajo(5); typed("100"); key("enter")
check(D.activo() ~= nil and shown("sin cargas de barra"), "resorte con cargas: error en el dialogo")
dentro("error resorte"); png("prop_05_error_resorte_cargas"); key("escape")
ED.deshacer(); eq(ED.m.barras[1].tipo, "portico", "deshacer el resorte")

-- catalogo desde el dialogo de la barra
clic(2.5, 3); key("enter"); abajo(9); key("right"); key("enter")
check(shown("tipo de sección"), "menu del catalogo")
dentro("menu catalogo"); png("prop_06_catalogo_tipos")
key("5")
check(shown("Perfil I") and shown("Material"), "formulario de seccion I")
dentro("catalogo I"); png("prop_07_catalogo_I")
key("enter")
local b = ED.m.barras[2]
local p = C.generar("i", { h = 0.3, bf = 0.15, tf = 0.012, tw = 0.008 })
near(b.A, p.A, "A del catalogo"); near(b.I, p.I, "I del catalogo"); near(b.h, 0.3, "h guardado")
near(b.E, 200e6, "E acero"); eq(b.mat, "Acero", "material")
eq(b.sec, "I 30x15x1.2x0.8 cm", "nombre de la seccion")
-- el canto h se propone en la carga termica
H.sel = { t = "barra", i = 2 }
for i, id in ipairs({ "rect", "circ", "tubo", "tubor", "t" }) do
  local CAT = env.require("ui.catalogo")
  CAT.abrir(b, function() end)
  key(tostring((id == "t") and 6 or i))
  dentro("catalogo " .. id); png("prop_" .. string.format("%02d", 7 + i) .. "_catalogo_" .. id)
  key("escape")
end
-- medidas imposibles: motivo en la vista y no crea
do
  local CAT = env.require("ui.catalogo")
  local aplicado = false
  CAT.abrir(b, function() aplicado = true end)
  key("3"); abajo(3); typed("50"); key("enter")
  check(D.activo() ~= nil and not aplicado and shown("menor que"), "tubo imposible")
  dentro("catalogo error"); png("prop_13_catalogo_error")
  key("escape")
end

-- propiedades globales: catalogo y EI relativo
ED.hacer(function() ED.m = portico(); return true end); V.encuadrar(ED.m)
key("p"); check(shown("Propiedades globales"), "globales")
abajo(4); key("right"); abajo(2); key("right"); key("enter")
key("1"); dentro("catalogo global"); abajo(1); typed("25"); key("enter")
near(ED.props.E, 25e6, "E escrito a mano (GPa)"); near(ED.props.A, 0.08, "A rect 20x40")
near(ED.m.barras[1].I, 0.2 * 0.4 ^ 3 / 12, "aplicado a todas"); eq(ED.m.barras[3].sec, "Rect 20x40 cm", "sec a todas")
key("p"); abajo(4); key("right"); abajo(1); typed("1"); png("prop_14_globales_EI"); key("enter")
eq(ED.m.barras[2].rel, true, "EI relativo global"); eq(ED.m.barras[2].EI, 1, "n = 1")
ED.props.rel, ED.props.EI, ED.props.sec, ED.props.h, ED.props.mat = nil, nil, nil, nil, nil
ED.props.E, ED.props.A, ED.props.I = 200e6, 0.01, 1e-4

-- resultados con EI relativo: rotulos /EI
V.encuadrar(ED.m)
H.resolver()
check(Res.res and Res.res.rel, "resuelto en EI relativo")
key("d"); check(shown("/EI"), "deformada rotulada /EI"); check(not mock.has_text("Real"), "sin selector Real")
dentro("deformada"); png("prop_15_deformada_EI")
key("right"); check(shown("/EI"), "valor apuntado /EI"); for _, t in ipairs(mock.screen_text()) do check(not t.text:find("%f[%a]mm%f[%A]"), "sin mm: " .. t.text) end
png("prop_16_valor_EI")
key("escape"); key("t"); check(shown("ux [/EI]") and shown("rz [/EI]"), "tabla /EI"); dentro("tabla"); png("prop_17_tabla_EI")
key("e"); check(shown("/EI"), "ecuaciones /EI"); png("prop_18_ecs_EI")
H.ir("mem"); dentro("memoria"); png("prop_19_memoria_EI")
Mem.fijar_metodo("rigidez"); Mem.ir_cap(5); key("down"); key("down"); key("down"); png("prop_20_memoria_desp_EI")
Res.limpiar()

-- resultados con rigida y resorte
escena(); H.resolver()
check(Res.res ~= nil, "escena resuelta")
for i, v in ipairs({ "n", "m", "d" }) do
  key(v); dentro("vista " .. v); png("prop_" .. (20 + i) .. "_" .. v)
end
H.ir("mem"); png("prop_24_memoria_datos"); Res.limpiar()

-- mezcla: aviso en pantalla
ED.hacer(function() ED.m = portico({ rel = true, EI = 2 }); return true end); V.encuadrar(ED.m)
H.resolver(); dentro("mezcla"); png("prop_25_aviso_mezcla")
check(D.activo() ~= nil and shown("No mezcle"), "aviso de mezcla visible")
key("escape")

print(checks .. " comprobaciones, " .. fails .. " fallos")
if fails > 0 then os.exit(1) end
