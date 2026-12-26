-- test_unidades.lua - Los 30 sistemas fuerza-longitud (docs/interfaz.md §2).
-- Desde la raiz, tras `python3 -I tools/build.py --no-tns` (lo hace tools/run_tests.sh).
local mock = dofile("tests/mock_nspire.lua")
local env = mock.load_app("build/app.lua")
local json = require("json")

local fails, checks = 0, 0
local function check(cond, msg)
  checks = checks + 1
  if not cond then
    fails = fails + 1
    if fails <= 60 then print("FALLO: " .. tostring(msg)) end
  end
end
local function eq(a, b, msg) check(a == b, (msg or "eq") .. ": esperado " .. tostring(b) .. ", obtenido " .. tostring(a)) end
local function cerca(a, b, tol, msg, esc)
  local d = math.max(math.abs(a), math.abs(b), esc or 0, 1e-12)
  check(math.abs(a - b) <= tol * d, (msg or "cerca") .. ": " .. tostring(a) .. " / " .. tostring(b))
end

local ED, H = env.require("ui.modelo_ed"), env.require("ui.herramientas")
local R, U = env.require("ui.resultados"), env.require("ui.unidades")
local M, D, V = env.require("ui.memoria"), env.require("ui.dialogo"), env.require("ui.vista")
local GR, VD = env.require("ui.grilla"), env.require("ui.variable")
local CAT, PL = env.require("ui.catalogo"), env.require("ui.plantillas")
local LG, S = env.require("core.largo"), env.require("core.solver")

local TODOS = {}
for _, f in ipairs(U.fuerzas) do
  for _, l in ipairs(U.longitudes) do TODOS[#TODOS + 1] = f .. "-" .. l end
end
eq(#TODOS, 30, "30 sistemas")

local function key(k) mock.key(k) end
local function shown(s) mock.paint(); return (mock.has_text(s)) end
local function cerrar() for _ = 1, 6 do if D.activo() then key("escape") end end end
local function poner(sis) cerrar(); H.set_unidades(sis); eq(U.actual, sis, "set " .. sis) end
local function foto(name)
  mock.paint()
  mock.dump_ops("build/png/" .. name .. ".json")
  mock.render_png(name)
end
local function dentro(label)
  mock.paint()
  for _, a in ipairs(mock.screen_text()) do
    check(a.x >= 0 and a.y >= 0 and a.x + a.w <= mock.W and a.y + a.h <= mock.H + 1,
      label .. ": fuera de pantalla '" .. a.text .. "' x=" .. a.x .. " w=" .. a.w)
  end
end
local function cargar(m)
  H.nuevo(); ED.reemplazar(ED.deserializar(ED.copiar(m))); H.encuadrar()
end
local function caso(nombre)
  local fh = assert(io.open("tests/casos/" .. nombre .. ".json"))
  local j = json.decode(fh:read("*a"))
  fh:close()
  return j
end

key("escape")

-- ------------------------------------------------------------------ factores
print("-- factores exactos")
local KN = { N = 0.001, kN = 1, kgf = 0.00980665, tf = 9.80665, lbf = 0.0044482216152605, kip = 4.4482216152605 }
local MT = { mm = 0.001, cm = 0.01, m = 1, ["in"] = 0.0254, ft = 0.3048 }
for _, sis in ipairs(TODOS) do
  poner(sis)
  local f, l = KN[U.fu], MT[U.lu]                   -- kN y m que vale una unidad
  local function vale(cant, x) cerca(U.factor(cant), 1 / x, 1e-12, sis .. " " .. cant) end
  vale("fuerza", f); vale("long", l); vale("dist", f / l); vale("momento", f * l); vale("mdist", f)
  vale("rig", f / l); vale("rigrot", f * l)
  eq(U.etiqueta("momento"), U.fu .. "·" .. U.lu, "etiqueta momento")
  eq(U.etiqueta("dist"), U.fu .. "/" .. U.lu, "etiqueta carga")
  local ingles = U.lu == "in" or U.lu == "ft"
  local puro = sis == "N-m"
  local e = U.etiqueta("E")
  local v = { GPa = 1e6, Pa = 0.001, ["kgf/cm²"] = KN.kgf / 1e-4, psi = KN.lbf / 0.0254 ^ 2, ksi = KN.kip / 0.0254 ^ 2 }
  vale("E", assert(v[e], "E en " .. e))
  if ingles then
    eq(U.etiqueta("A"), "in²", sis); eq(U.etiqueta("I"), "in4", sis); eq(U.etiqueta("temp"), "°F", sis)
    vale("A", 0.0254 ^ 2); vale("I", 0.0254 ^ 4); vale("desp", 0.0254); vale("canto", 0.0254)
    cerca(U.factor("temp"), 1.8, 1e-12, sis .. " temp"); cerca(U.factor("alfa"), 1e6 / 1.8, 1e-12, sis .. " alfa")
  elseif puro then
    vale("A", 1); vale("I", 1); vale("desp", 1); vale("giro", 1)
  else
    vale("A", 1e-4); vale("I", 1e-8); vale("desp", 0.001); vale("canto", 0.01)
    eq(U.etiqueta("temp"), "°C", sis)
  end
  for _, c in ipairs({ "fuerza", "long", "dist", "momento", "mdist", "E", "A", "I", "desp", "giro", "temp", "alfa", "canto", "rig", "rigrot" }) do
    cerca(U.a_interna(c, U.de_interna(c, 12.345)), 12.345, 1e-12, sis .. " ida y vuelta " .. c)
  end
  for _, c in ipairs({ "fuerza", "dist", "momento", "mdist" }) do
    local d = U.defecto(c)
    local mant = d / 10 ^ math.floor(math.log10(d) + 1e-9)
    check(math.abs(mant - 1) < 1e-9 or math.abs(mant - 2) < 1e-9 or math.abs(mant - 5) < 1e-9, sis .. " defecto redondo " .. c .. " " .. d)
    check(d / U.factor(c) > 3 and d / U.factor(c) < 30, sis .. " defecto cerca de 10 " .. c)
  end
end

-- ------------------------------------------------------------------ menu, Q, guardado
print("-- menu, Q y guardado")
poner("kN-m")
for i = 1, 4 do key("q"); eq(U.actual, ({ "N-m", "tf-m", "kip-ft", "kN-m" })[i], "Q " .. i) end
for fi, f in ipairs(U.fuerzas) do
  for li, l in ipairs(U.longitudes) do
    poner("kN-m")
    H.menu_unidades(); key(tostring(fi)); key(tostring(li))
    eq(U.actual, f .. "-" .. l, "menu " .. fi .. "," .. li)
  end
end
poner("kgf-cm")
H.menu_unidades(); eq(D.activo().sel, 4, "fuerza actual marcada"); key("enter")
eq(D.activo().sel, 2, "longitud actual marcada"); foto("uni_01_menu_longitud"); key("escape")
eq(U.actual, "kgf-cm", "ESC no cambia"); cerrar()
H.menu_unidades(); foto("uni_02_menu_fuerza"); dentro("menu fuerza"); cerrar()
key("q"); eq(U.actual, "kN-m", "Q fuera de favoritos vuelve a kN-m")
H.ejemplo("Viga apoyada")
for _, sis in ipairs(TODOS) do
  poner(sis)
  local doc = mock.save()
  poner(sis == "kN-m" and "N-m" or "kN-m")
  mock.restore(doc); cerrar()
  eq(U.actual, sis, "guardado " .. sis)
  local ok, t = mock.has_text(sis, mock.paint())
  check(ok, "boton de unidades " .. sis)
  check(t and t.x + t.w <= mock.W and H.unidad.x <= t.x, sis .. " cabe en el boton")
end
poner("kgf-mm"); foto("uni_03_boton_kgf_mm"); dentro("kgf-mm")
do
  local doc = mock.save()
  doc.cfg.unidades = "tf-m"
  mock.restore(doc); cerrar()
  eq(U.actual, "tf-m", "documento viejo abre")
end

-- ------------------------------------------------------------------ modelo de calculo
local function completo()
  return { ver = 1, nodos = {
    { x = 0, y = 0, apoyo = { ux = true, uy = true, rz = true, dy = -0.004, drz = 0.001 } },
    { x = 0, y = 4, carga = { fx = 12, fy = -7, mz = 5 } },
    { x = 6, y = 4.5, apoyo = { ky = 4000, kr = 900 } },
    { x = 6, y = 0, apoyo = { ux = true, uy = true, dx = 0.002 } },
    { x = 8, y = 4.5, apoyo = { ang = 30, dn = -0.003 } } },
    barras = {
      { ni = 1, nj = 2, E = 2e8, A = 0.01, I = 1e-4, cargas = { { t = "w", a = 0.5, b = 3, w1 = -8, w2 = -3 } } },
      { ni = 2, nj = 3, E = 2e8, A = 0.01, I = 2e-4, cargas = { { t = "P", a = 2, p = -20 }, { t = "M", a = 4, m = 9 },
        { t = "T", du = 25, dg = 12, h = 0.4, alfa = 1.1e-5 } } },
      { ni = 4, nj = 3, E = 2e8, A = 0.01, I = 1e-4, cargas = { { t = "m", a = 0, b = 4, m = 3 } } },
      { ni = 3, nj = 5, E = 2e8, A = 0.01, I = 1e-4, cargas = { { t = "T", err = 0.003 } } } } }
end
local BASE = { completo(), caso("portal_termico"), caso("viga_resorte"), caso("cercha_7barras"), caso("asentamiento_empotrada") }

print("-- misma respuesta fisica en los 30")
for k, modelo in ipairs(BASE) do
  cargar(modelo); poner("kN-m")
  local mc = ED.calculo(ED.m)
  local r0 = S.resolver(mc)
  check(r0, "modelo " .. k .. " resuelve: " .. tostring(select(2, S.resolver(mc))))
  for _, sis in ipairs(r0 and TODOS or {}) do
    poner(sis)
    local c = LG.modelo(ED.calculo(ED.m))
    local r, err = S.resolver(c)
    check(r, sis .. " modelo " .. k .. ": " .. tostring(err))
    if r then
      local f = LG.f
      local umax, rmax = 0, 0
      for i, d in ipairs(r0.d) do umax = math.max(umax, math.abs(d.ux), math.abs(d.uy), math.abs(d.rz or 0)) end
      for _, x in pairs(r0.reac) do rmax = math.max(rmax, math.abs(x.rx), math.abs(x.ry), math.abs(x.mz)) end
      for i, d in ipairs(r0.d) do
        cerca(r.d[i].ux / f, d.ux, 1e-6, sis .. " ux" .. i .. " modelo " .. k, umax)
        cerca(r.d[i].uy / f, d.uy, 1e-6, sis .. " uy" .. i .. " modelo " .. k, umax)
        cerca(r.d[i].rz or 0, d.rz or 0, 1e-6, sis .. " giro" .. i .. " modelo " .. k, umax)
      end
      for i, x in pairs(r0.reac) do
        cerca(r.reac[i].rx, x.rx, 1e-6, sis .. " Rx" .. i .. " modelo " .. k, rmax)
        cerca(r.reac[i].ry, x.ry, 1e-6, sis .. " Ry" .. i .. " modelo " .. k, rmax)
        cerca(r.reac[i].mz / f, x.mz, 1e-6, sis .. " Mz" .. i .. " modelo " .. k, rmax)
      end
    end
  end
end

-- ------------------------------------------------------------------ formularios
print("-- abrir y aceptar cada formulario en los 30 no cambia el modelo")
local function igual(a, b, ruta, msg)
  if type(a) == "table" and type(b) == "table" then
    for k, v in pairs(a) do igual(v, b[k], ruta .. "." .. tostring(k), msg) end
    for k in pairs(b) do if a[k] == nil then check(false, msg .. " sobra " .. ruta .. "." .. tostring(k)) end end
  elseif type(a) == "number" and type(b) == "number" then
    check(math.abs(a - b) <= 2e-5 * math.max(math.abs(a), 1e-9), msg .. " " .. ruta .. ": " .. a .. " -> " .. b)
  else check(a == b, msg .. " " .. ruta .. ": " .. tostring(a) .. " -> " .. tostring(b)) end
end
local function aceptar() for _ = 1, 3 do if D.activo() then key("enter") end end end
local formularios = {
  coordenadas = function() H.dialogo_coordenadas() end,
  carga_nodo = function() H.dialogo_carga_nodo(2); key("1") end,
  nodo = function() H.tool = "sel"; H.sel = { t = "nodo", i = 2 }; H.editar() end,
  barra = function() H.tool = "sel"; H.sel = { t = "barra", i = 2 }; H.editar() end,
  grilla = function() GR.abrir() end,
}
do
  cargar(completo()); poner("kN-m")
  local b = ED.m.barras
  for e = 1, #b do
    for k = 1, #b[e].cargas do
      formularios["carga" .. e .. "_" .. k] = function() H.menu_carga_barra(e); key(tostring(k + 1)); key("1") end
    end
  end
end
local nombres = {}
for n in pairs(formularios) do nombres[#nombres + 1] = n end
table.sort(nombres)
for _, sis in ipairs(TODOS) do
  for _, n in ipairs(nombres) do
    cargar(completo()); poner(sis)
    if n == "grilla" then ED.hacer(function(m) return ED.set_grilla(m, { 5, 6 }, { 3 }, 1, 2) end) end
    local antes = ED.serializar()
    H.sel = nil
    formularios[n]()
    if n ~= "coordenadas" then
      local d = D.activo()
      check(d and d.kind == "form", sis .. " abre " .. n)
      if d and (sis == "kip-ft" or sis == "N-mm") then dentro(sis .. " " .. n) end
      aceptar()
      check(not D.activo(), sis .. " " .. n .. " se acepta: " .. tostring(D.activo() and D.activo().msg))
      igual(antes, ED.serializar(), n, sis)
    end
    cerrar()
  end
end

print("-- lo tecleado llega en la unidad elegida")
for _, sis in ipairs(TODOS) do
  cargar(completo()); poner(sis)
  H.dialogo_carga_nodo(2); key("1")
  local d = D.activo()
  local puestos = {}
  for i, f in ipairs(d.campos) do
    if i <= 3 then f.buf = tostring(i + 1); puestos[f.id] = i + 1 end
  end
  aceptar()
  local c = ED.m.nodos[2].carga
  if puestos.fx then
    cerca(c.fx, U.a_interna("fuerza", puestos.fx), 1e-9, sis .. " Fx")
    cerca(c.mz, U.a_interna("momento", puestos.mz), 1e-9, sis .. " Mz")
  end
  H.tool = "sel"; H.sel = { t = "nodo", i = 2 }; H.editar()
  d = D.activo()
  if d and d.kind == "form" and d.campos[1].id == "x" then
    d.campos[1].buf, d.campos[2].buf = "7", "9"
    aceptar()
    cerca(ED.m.nodos[2].x, U.a_interna("long", 7), 1e-9, sis .. " x nodo")
    cerca(ED.m.nodos[2].y, U.a_interna("long", 9), 1e-9, sis .. " y nodo")
  end
  cerrar()
end

print("-- catalogo, seccion variable, plantillas, grilla y snap en los 30")
for _, sis in ipairs(TODOS) do
  H.ejemplo("Viga apoyada"); poner(sis)
  CAT.abrir(ED.props, function() end); key("1")
  local d = D.activo()
  check(d and d.kind == "form", sis .. " catalogo")
  if d then
    for _, f in ipairs(d.campos) do
      if f.etq:find("^b ") then
        check(f.etq:find("(" .. U.etiqueta("canto") .. ")", 1, true), sis .. " catalogo en " .. f.etq)
        local v = tonumber(f.buf)
        check(v and v / U.factor("canto") >= 0.15 and v / U.factor("canto") <= 0.25, sis .. " base omision " .. f.buf)
        if U.etiqueta("canto") == "in" then eq(v, math.floor(v), sis .. " pulgadas enteras") end
      end
    end
  end
  if sis == "kip-ft" then foto("uni_04_catalogo_kip_ft"); dentro(sis .. " catalogo") end
  cerrar()
  VD.abrir(1); key("1")
  d = D.activo()
  check(d and d.kind == "form", sis .. " seccion variable")
  if sis == "kip-in" then foto("uni_05_variable_kip_in"); dentro(sis .. " variable") end
  aceptar()
  check(not D.activo(), sis .. " seccion variable se acepta: " .. tostring(D.activo() and D.activo().msg))
  cerrar()
  for i = 1, #env.require("core.plantillas").lista do
    H.nuevo()
    PL.menu(); if i <= 9 then key(tostring(i)) else for _ = 2, i do key("down") end; key("enter") end
    d = D.activo()
    check(d and d.kind == "form", sis .. " plantilla " .. i)
    if d and (sis == "kgf-mm" or sis == "lbf-ft") then dentro(sis .. " plantilla " .. i) end
    if i == 1 and sis == "lbf-ft" then foto("uni_06_plantilla_lbf_ft") end
    aceptar()
    if D.activo() and D.activo().kind == "menu" then key("enter") end
    check(not (D.activo() and D.activo().kind == "form"), sis .. " plantilla " .. i .. " se acepta: "
      .. tostring(D.activo() and D.activo().msg))
    cerrar()
    local n = ED.m.nodos
    if #n > 1 then
      local x0, x1 = math.huge, -math.huge
      for k = 1, #n do x0, x1 = math.min(x0, n[k].x), math.max(x1, n[k].x) end
      check(x1 - x0 > 1 and x1 - x0 < 60, sis .. " plantilla " .. i .. " ancho razonable " .. (x1 - x0))
    end
  end
  H.nuevo()
  GR.abrir()
  if sis == "N-in" then foto("uni_07_grilla_N_in") end
  aceptar()
  check(ED.m.grilla, sis .. " grilla por omision: " .. tostring(D.activo() and D.activo().msg))
  if ED.m.grilla then
    local g = ED.m.grilla.x
    check(g[2] - g[1] > 3 and g[2] - g[1] < 7, sis .. " separacion " .. (g[2] - g[1]))
  end
  cerrar()
  for i, p in ipairs(V.lista_pasos()) do
    if p ~= 0 then
      H.set_snap(U.a_interna("long", p))
      local m = V.snap_valor()
      cerca(m, U.a_interna("long", p), 1e-9, sis .. " snap " .. i)
    end
  end
end

-- ------------------------------------------------------------------ memoria
-- sistemas representativos: cada fuerza y cada longitud, los ingleses y los extremos
local REP = { "kN-mm", "N-mm", "N-cm", "kgf-cm", "kgf-mm", "tf-m", "lbf-in", "lbf-ft", "kip-in", "kip-ft" }

local function textos(v, out)
  if type(v) == "string" then out[#out + 1] = v
  elseif type(v) == "table" then
    local ks = {}
    for k in pairs(v) do ks[#ks + 1] = k end
    table.sort(ks, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(ks) do if k ~= "t" and k ~= "m" then textos(v[k], out) end end
  end
end

-- unidades que NO pueden aparecer pegadas a un numero, un "·", "/" o "["
local UNID = { "kN", "N", "kgf", "tf", "lbf", "kip", "mm", "cm", "cm²", "cm4", "m", "m²", "m³", "m4", "in", "in²",
  "in4", "ft", "MPa", "GPa", "Pa", "ksi", "psi", "°C", "°F", "mrad" }
local es_unidad = {}
for _, u in ipairs(UNID) do es_unidad[u] = true end
local function propias()
  local p = { [U.fu] = true, [U.lu] = true, [U.lu .. "²"] = true, [U.lu .. "³"] = true, [U.lu .. "4"] = true }
  for _, c in ipairs({ "E", "A", "I", "desp", "canto", "temp", "giro" }) do
    for w in (U.etiqueta(c):gsub("·", "/")):gmatch("[^/]+") do p[w] = true end
  end
  if U.fu == "kip" then p.ksi = true elseif U.fu == "lbf" then p.psi = true
  elseif U.fu == "N" or U.fu == "kN" then p.MPa, p.GPa = true, true end
  if U.lu ~= "in" and U.lu ~= "ft" then p.MPa = true end
  return p
end
local function ajenas(s, p)
  for _, antes, pal in s:gmatch("()([%d%)] ?[ ·/%[])([%a°²³4]+)") do
    if es_unidad[pal] and not p[pal] and (antes:find("^%d") or antes:find("[·/%[]")) then return pal end
  end
end

-- evalua las igualdades numericas escritas: "a = expr = c unidad"
local function valor(seg)
  local s = seg:gsub("−", "-"):gsub("·", "*"):gsub("×", "*"):gsub("²", "^2"):gsub("³", "^3"):gsub("%[", "("):gsub("%]", ")")
  -- quitar la unidad que sigue al ultimo numero
  s = s:gsub("%s+[%a°][%w°²³%^%*/]*%s*$", ""):gsub("[%.,;:]%s*$", "")
  s = s:gsub("%^%d+%s*$", function(x) return x end)
  if s:find("[^%d%.%+%-%*/%^%(%)%s]") or not s:find("%d") then return nil end
  local f = loadstring("return " .. s)
  if not f then return nil end
  setfenv(f, {})
  local ok, r = pcall(f)
  if not (ok and type(r) == "number" and r == r and math.abs(r) < 1e300) then return nil end
  local mayor = math.abs(r)
  for n in s:gmatch("%d+%.?%d*") do
    if s:find("[%+%-]") then mayor = math.max(mayor, math.abs(tonumber(n))) end
  end
  return r, mayor
end
local function cuentas(s, malas)
  local partes = {}
  for p in (s .. "="):gmatch("([^=]*)=") do partes[#partes + 1] = p end
  local n = 0
  for i = 2, #partes do
    local a, ea = valor(partes[i - 1])
    local b, eb = valor(partes[i])
    -- solo cadenas "... = expr = resultado": la izquierda debe tener una operacion
    if a and b and partes[i - 1]:find("%d%s*[%+%-%*/·×²³]") then
      n = n + 1
      if math.abs(a - b) > 0.02 * math.max(math.abs(a), math.abs(b)) + 2e-3 * math.max(ea, eb) + 2e-3 then
        malas[#malas + 1] = s
      end
    end
  end
  return n
end

local MODELOS = {
  { "viga", function() H.ejemplo("Viga apoyada") end }, { "continua", function() H.ejemplo("Viga continua") end },
  { "voladizo", function() H.ejemplo("Voladizo") end }, { "portico", function() H.ejemplo("Portal") end },
  { "cercha", function() H.ejemplo("Cercha") end },
  { "termico", function() cargar(BASE[2]) end }, { "resorte", function() cargar(BASE[3]) end },
  { "asiento", function() cargar(BASE[5]) end }, { "completo", function() cargar(completo()) end },
}

-- memoria de los 27 metodos: { [clave] = {caps, malos, textos} }
local function memoria()
  local out = {}
  for _, mm in ipairs(MODELOS) do
    cerrar(); mm[2]()
    H.resolver(); R.set_vista("mem")
    for i = 1, #M.METODOS do
      M.elegir_metodo(i); mock.paint()
      local doc = M.documento()
      local x = { caps = 0, malos = {}, txt = {} }
      if doc then
        x.caps = #doc.caps
        for _, c in ipairs(doc.caps) do
          local ok, B = pcall(c.bloques)
          check(ok, U.actual .. " " .. mm[1] .. " met" .. i .. " " .. c.titulo .. ": " .. tostring(B))
          for _, b in ipairs(ok and B or {}) do
            if b.t == "mal" then x.malos[#x.malos + 1] = b.s end
            textos(b, x.txt)
          end
        end
        if doc.sistema then textos(doc.sistema(), x.txt) end
      end
      out[#out + 1] = { clave = mm[1] .. " met" .. i .. " " .. M.nombre_metodo(i), x = x }
    end
    R.set_vista(nil)
  end
  return out
end

print("-- memoria: 27 metodos en sistemas representativos")
eq(#M.METODOS, 27, "26 metodos y el extra")
poner("kN-m")
local base = memoria()
local base_malas = {}
for _, e in ipairs(base) do
  local malas = {}
  for _, s in ipairs(e.x.txt) do cuentas(s, malas) end
  base_malas[e.clave] = #malas
end
local function revisar(sis)
  poner(sis)
  local p = propias()
  local n, total = 0, 0
  for k, e in ipairs(memoria()) do
    local b = base[k].x
    eq(e.x.caps, b.caps, sis .. " " .. e.clave .. " capitulos")
    check(#e.x.malos <= #b.malos, sis .. " " .. e.clave .. " bloque mal: " .. tostring(e.x.malos[1]))
    local malas = {}
    for _, s in ipairs(e.x.txt) do
      local u = ajenas(s, p)
      check(not u, sis .. " " .. e.clave .. " unidad ajena " .. tostring(u) .. ": " .. s)
      total = total + cuentas(s, malas)
      check(not s:find("nan", 1, true) or not s:find("%f[%a]nan%f[%A]"), sis .. " " .. e.clave .. " nan: " .. s)
    end
    check(#malas <= base_malas[e.clave], sis .. " " .. e.clave .. " no cierra: " .. tostring(malas[#malas]))
    n = n + #e.x.txt
  end
  check(n > 500 and total > 100, sis .. " hay texto y cuentas " .. n .. " " .. total)
end
for _, sis in ipairs(REP) do revisar(sis) end

-- ------------------------------------------------------------------ pantallas, CAS y anchos
print("-- diagramas, tabla, ecuaciones, memoria y CAS en pantalla")
local nfoto = 7
local function vistas(sis, modelo, fotos)
  poner(sis); cerrar(); cargar(modelo); H.resolver()
  for _, v in ipairs({ "reac", "M", "def", "tabla", "ecs", "mem" }) do
    R.set_vista(v); dentro(sis .. " " .. v)
    if fotos then nfoto = nfoto + 1; foto(string.format("uni_%02d_%s_%s", nfoto, v, sis:gsub("%-", "_"))) end
  end
  R.set_vista(nil); foto(string.format("uni_%02d_estructura_%s", 40, sis:gsub("%-", "_"))); dentro(sis .. " estructura")
end
vistas("N-mm", completo(), true)
vistas("lbf-in", completo(), true)
vistas("kip-ft", caso("portal_termico"), true)
vistas("kgf-cm", caso("portal_termico"), true)
for _, sis in ipairs(TODOS) do vistas(sis, completo()) end
for _, sis in ipairs({ "N-mm", "kip-in", "kgf-cm" }) do
  poner(sis); H.ejemplo("Portal"); H.resolver(); R.set_vista("mem")
  for _, id in ipairs({ "rigidez", "fuerzas", "pendiente" }) do
    if M.fijar_metodo(id) then
      mock.paint()
      for c = 1, select(2, M.capitulo()) do
        M.ir_cap(c)
        for s = 0, 6 do
          dentro(sis .. " " .. id .. " cap" .. c)
          if id == "rigidez" and s == 0 and sis == "N-mm" then foto(string.format("uni_%02d_mem_rigidez_N_mm", 40 + c)) end
          for _ = 1, 6 do key("down") end
        end
      end
    end
  end
  for _, modo in ipairs({ "calc", "simult" }) do
    mock.set_cas(modo)
    for _, id in ipairs({ "rigidez", "fuerzas", "pendiente", "castigliano" }) do
      if M.fijar_metodo(id) then
        mock.paint()
        local ok, msg = M.comprobar()
        check(ok or msg ~= "CAS: NO coincide", sis .. " " .. id .. " " .. tostring(msg))
      end
    end
  end
  mock.set_cas("off")
end

print(string.format("test_unidades: %d comprobaciones, %d fallos", checks, fails))
os.exit(fails == 0 and 0 or 1)
