-- test_cargas.lua - Cargas (grupo F, docs/modelado.md §4): inclinada, por proyeccion, error de
-- fabricacion y momento repartido. Desde la raiz, tras `python -I tools/build.py --no-tns`.
-- PNG en build/png/car_NN_*.png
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
local E = env.require("core.esfuerzos")
local CALC = env.require("core.calculo")

local rad, sin, cos, abs, sqrt = math.rad, math.sin, math.cos, math.abs, math.sqrt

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
local function ap(m, i, t) assert(ED.set_apoyo_tipo(m, i, t)) end
local function carga(m, e, c) local ok, msg = ED.agregar_carga_barra(m, e, c); assert(ok, msg) end
local function w(m, e, q) carga(m, e, { t = "w", a = 0, b = ED.longitud(m, e), w1 = q, w2 = q, dir = "GY" }) end
local function mrep(m, e, v, a, b) carga(m, e, { t = "m", a = a or 0, b = b or ED.longitud(m, e), m = v }) end
local function resolver(m)
  local mc = ED.calculo(m)
  local res, err = S.resolver(mc)
  if not res then error("no resuelve: " .. err.msg, 2) end
  return res, mc
end
local function igual_res(a, b, msg, tol)
  tol = tol or 1e-9
  for i = 1, #a.d do
    near(a.d[i].ux, b.d[i].ux, msg .. " ux" .. i, tol); near(a.d[i].uy, b.d[i].uy, msg .. " uy" .. i, tol)
  end
  for e = 1, #a.barras do
    for k = 1, 6 do near(a.barras[e].fl[k], b.barras[e].fl[k], msg .. " fl" .. e .. "." .. k, tol) end
    for _, f in ipairs({ 0.13, 0.5, 0.81 }) do
      local x = f * a.barras[e].L
      local p, q = { E.eval(a, e, x) }, { E.eval(b, e, x) }
      for k = 1, 6 do near(p[k], q[k], msg .. " eval" .. e .. " " .. k, tol) end
    end
  end
end

-- ------------------------------------------------------- inclinada
print("-- puntual inclinada = componentes")
do
  local function base(extra)
    return nuevo_m({ { 0, 0 }, { 4, 3 }, { 9, 3 } }, { { 1, 2 }, { 2, 3 } }, function(m)
      ap(m, 1, "empotrado"); ap(m, 3, "articulado"); extra(m)
    end)
  end
  for _, ang in ipairs({ 30, -60, 90, 180, 225, 0 }) do
    local a = base(function(m) carga(m, 1, { t = "Pi", a = 2, p = 12, ang = ang }) end)
    local b = base(function(m)
      local x, y = 12 * cos(rad(ang)), 12 * sin(rad(ang))
      if abs(x) > 1e-9 then carga(m, 1, { t = "P", a = 2, p = x, dir = "GX" }) end
      if abs(y) > 1e-9 then carga(m, 1, { t = "P", a = 2, p = y, dir = "GY" }) end
    end)
    local ra, mc = resolver(a)
    igual_res(ra, resolver(b), "inclinada " .. ang)
    check(#mc.barras[1].cargas == #b.barras[1].cargas, "sin componentes nulas " .. ang)
  end
  local a = base(function(m) assert(ED.set_carga_nodo_polar(m, 2, 20, -40, 3)) end)
  local b = base(function(m) ED.set_carga_nodo(m, 2, 20 * cos(rad(-40)), 20 * sin(rad(-40)), 3) end)
  igual_res(resolver(a), resolver(b), "nodo P y angulo")
  eq(a.nodos[2].carga.p, 20, "guarda P"); eq(a.nodos[2].carga.ang, -40, "guarda angulo")
  -- editar otra cosa del nodo no pierde P y angulo; cambiar Fx si
  local c = a.nodos[2].carga
  ED.set_carga_nodo(a, 2, c.fx, c.fy, 5)
  eq(a.nodos[2].carga.p, 20, "conserva P al cambiar Mz")
  ED.set_carga_nodo(a, 2, 1, c.fy, 5)
  eq(a.nodos[2].carga.p, nil, "Fx a mano: sin P")
end

-- ------------------------------------------------------- proyeccion
print("-- por proyeccion: resultante exacta")
for _, ang in ipairs({ 0, 17, 45, 73, 90, 120, 160, 200, 300 }) do
  local L = 5
  local c, s = cos(rad(ang)), sin(rad(ang))
  if abs(c) < 1e-12 then c = 0 end
  for _, proy in ipairs({ "H", "V" }) do
    local k = abs(proy == "H" and c or s)
    local m = nuevo_m({ { 1, 2 }, { 1 + L * c, 2 + L * s } }, { { 1, 2 } }, function(mm) ap(mm, 1, "empotrado") end)
    local ok = ED.agregar_carga_barra(m, 1, { t = "wp", a = 1, b = 4, w1 = -6, w2 = -2, proy = proy })
    if k < 1e-9 then
      check(not ok, "proyeccion nula rechazada " .. proy .. ang)
    else
      check(ok, "proyeccion " .. proy .. ang)
      local r = resolver(m)
      local W = (-6 - 2) / 2 * 3 * k
      -- centro del trapecio desde i
      local sc = 1 + 3 * (-6 + 2 * -2) / (3 * (-6 - 2))
      local fx, fy = proy == "V" and W or 0, proy == "H" and W or 0
      near(r.reac[1].rx, -fx, "Rx " .. proy .. ang, 1e-9); near(r.reac[1].ry, -fy, "Ry " .. proy .. ang, 1e-9)
      near(r.reac[1].mz, -(sc * c * fy - sc * s * fx), "Mz " .. proy .. ang, 1e-9)
    end
  end
end
do
  -- la barra se gira hasta quedar vertical: la carga se conserva y vale cero
  local m = nuevo_m({ { 0, 0 }, { 4, 3 } }, { { 1, 2 } }, function(mm)
    ap(mm, 1, "empotrado"); carga(mm, 1, { t = "wp", a = 0, b = 5, w1 = -6, w2 = -6, proy = "H" })
  end)
  ED.mover_nodo(m, 2, 0, 5)
  local r = resolver(m)
  near(r.reac[1].ry, 0, "vertical: carga nula")
  eq(#ED.normalizar(ED.serializar(m)).barras[1].cargas, 1, "vertical: la carga se conserva")
end

-- ------------------------------------------------------- error de fabricacion
print("-- error de fabricacion")
local EA = ED.PROPS_DEFECTO.E * ED.PROPS_DEFECTO.A
local function tres_barras(d)
  return nuevo_m({ { -3, 4 }, { 0, 4 }, { 3, 4 }, { 0, 0 } },
    { { 1, 4, tipo = "cercha" }, { 2, 4, tipo = "cercha" }, { 3, 4, tipo = "cercha" } }, function(m)
      ap(m, 1, "articulado"); ap(m, 2, "articulado"); ap(m, 3, "articulado")
      if d then carga(m, 2, { t = "err", d = d }) end
    end)
end
for _, d in ipairs({ 0.004, -0.002 }) do
  local r = resolver(tres_barras(d))
  -- compatibilidad a mano: (v - d)/4 + 2·0.8²·v/5 = 0, v hacia abajo
  local v = (d / 4) / (1 / 4 + 2 * 0.64 / 5)
  near(r.d[4].uy, -v, "uy " .. d); near(r.d[4].ux, 0, "ux")
  local Nm = EA * (v - d) / 4
  near(r.barras[2].fl[4], Nm, "N central " .. d)
  near(r.barras[1].fl[4], EA * 0.8 * v / 5, "N lateral " .. d)
  near(r.barras[3].fl[4], -Nm / 1.6, "nudo en equilibrio " .. d)
end
do
  -- isostatica: cambia la forma y no hay fuerzas
  local m = nuevo_m({ { 0, 0 }, { 6, 0 } }, { { 1, 2 } }, function(mm)
    ap(mm, 1, "articulado"); ap(mm, 2, "rodilloX"); carga(mm, 1, { t = "err", d = 0.01 })
  end)
  local r, mc = resolver(m)
  near(r.d[2].ux, 0.01, "libre: se alarga δ"); near(r.reac[1].rx, 0, "sin reaccion")
  eq(mc.barras[1].cargas[1].t, "T", "traducido a T")
  -- dividir reparte δ y no cambia la solucion
  local h = tres_barras(0.004)
  local r0 = resolver(h)
  local hh = ED.copiar(h)
  assert(ED.dividir_barra(hh, 2, 1))
  near(hh.barras[2].cargas[1].d, 0.001, "δ tramo i"); near(hh.barras[4].cargas[1].d, 0.003, "δ tramo j")
  eq(hh.barras[2].tipo, "cercha", "sigue cercha")
  -- con EI relativo no se admite
  local mr = nuevo_m({ { 0, 0 }, { 6, 0 } }, { { 1, 2, rel = true, EI = 1 } }, function(mm)
    ap(mm, 1, "empotrado"); carga(mm, 1, { t = "err", d = 0.01 })
  end)
  local res, err = S.resolver(ED.calculo(mr))
  check(not res and err.msg:find("fabricación"), "EI relativo + δ: aviso")
  local _ = r0
end

-- ------------------------------------------------------- momento repartido
print("-- momento repartido")
local EI = ED.PROPS_DEFECTO.E * ED.PROPS_DEFECTO.I
do
  local L, mm0 = 4, 7
  -- voladizo
  local r = resolver(nuevo_m({ { 0, 0 }, { L, 0 } }, { { 1, 2 } }, function(m) ap(m, 1, "empotrado"); mrep(m, 1, mm0) end))
  near(r.reac[1].mz, -mm0 * L, "voladizo M reac"); near(r.reac[1].ry, 0, "voladizo Ry")
  near(r.d[2].uy, mm0 * L ^ 3 / (3 * EI), "voladizo flecha"); near(r.d[2].rz, mm0 * L ^ 2 / (2 * EI), "voladizo giro")
  for _, x in ipairs({ 0, 1.3, 4 }) do
    local _, Vx, Mx = E.eval(r, 1, x)
    near(Vx, 0, "voladizo V"); near(Mx, mm0 * (L - x), "voladizo M(x)")
  end
  -- viga simple y empotrada: V = m, M = 0, sin flecha
  for _, t in ipairs({ { "articulado", "rodilloX" }, { "empotrado", "empotrado" } }) do
    r = resolver(nuevo_m({ { 0, 0 }, { L, 0 } }, { { 1, 2 } }, function(m) ap(m, 1, t[1]); ap(m, 2, t[2]); mrep(m, 1, mm0) end))
    near(r.reac[1].ry, mm0, t[1] .. " RA"); near(r.reac[2].ry, -mm0, t[1] .. " RB")
    for _, x in ipairs({ 0, 1.3, 2, 4 }) do
      local _, Vx, Mx, th, v = E.eval(r, 1, x)
      near(Vx, mm0, t[1] .. " V"); near(Mx, 0, t[1] .. " M"); near(th, 0, t[1] .. " th"); near(v, 0, t[1] .. " v")
    end
  end
end
do
  -- contra 4000 momentos puntuales, tramo parcial, barra inclinada, con rotula
  local casos = {
    { "empotrada-apoyada", { "empotrado", "rodilloX" } }, { "voladizo", { "empotrado" } },
    { "rotula", { "empotrado", "empotrado" }, rot_j = true }, { "apoyada", { "articulado", "rodilloX" } },
  }
  for _, c in ipairs(casos) do
    local function base(extra)
      return nuevo_m({ { 0, 0 }, { 4, 3 } }, { { 1, 2, rot_j = c.rot_j } }, function(m)
        ap(m, 1, c[2][1]); if c[2][2] then ap(m, 2, c[2][2]) end; extra(m)
      end)
    end
    local a, b = 1.2, 3.7
    local r = resolver(base(function(m) mrep(m, 1, -9, a, b) end))
    local n = 4000
    local q = resolver(base(function(m)
      local h = (b - a) / n
      for k = 1, n do carga(m, 1, { t = "M", a = a + (k - 0.5) * h, m = -9 * h }) end
    end))
    for k = 1, 6 do near(r.barras[1].fl[k], q.barras[1].fl[k], c[1] .. " fl" .. k, 1e-6) end
    for _, x in ipairs({ 0, 0.7, 2.00001, 3.1001, 4.4, 5 }) do
      local p1, p2 = { E.eval(r, 1, x) }, { E.eval(q, 1, x) }
      -- M de las puntuales salta de a escalones de m·h
      for k, nom in ipairs({ "N", "V", "M", "th", "v", "u" }) do
        near(p1[k], p2[k], c[1] .. " " .. nom .. " x=" .. x, nom == "M" and 6e-3 or 1e-6)
      end
    end
    check(r.barras[1].verif.rel < 1e-9, c[1] .. " cierra la deformada")
    check(r.equilibrio.rel < 1e-9, c[1] .. " equilibrio")
    -- ecuaciones por tramo: V = dM/dx + m
    for _, t in ipairs(E.ecuaciones(r, 1)) do
      local x = (t.x0 + t.x1) / 2
      local m0 = (x > a and x < b) and -9 or 0
      local dM = (t.M[2] or 0) + 2 * (t.M[3] or 0) * x + 3 * (t.M[4] or 0) * x * x
      local Vx = (t.V[1] or 0) + (t.V[2] or 0) * x
      near(dM, Vx - m0, c[1] .. " dM/dx en " .. x, 1e-9)
    end
  end
end

-- ------------------------------------------------------- persistencia y edicion
print("-- persistencia y edicion")
local function todas(m, e)
  carga(m, e, { t = "Pi", a = 1, p = 10, ang = -30 })
  carga(m, e, { t = "wp", a = 0.5, b = 4.5, w1 = -5, w2 = -8, proy = "H" })
  carga(m, e, { t = "m", a = 1, b = 4, m = 6 })
  carga(m, e, { t = "err", d = 0.003 })
end
do
  local m = nuevo_m({ { 0, 0 }, { 4, 3 } }, { { 1, 2 } }, function(mm)
    ap(mm, 1, "empotrado"); ap(mm, 2, "empotrado"); todas(mm, 1); ED.set_carga_nodo_polar(mm, 2, 8, 45, 0)
  end)
  local n = ED.normalizar(ED.serializar(m))
  eq(#n.barras[1].cargas, 4, "normalizar: cargas"); eq(n.barras[1].cargas[1].ang, -30, "angulo")
  eq(n.barras[1].cargas[2].proy, "H", "proy"); eq(n.barras[1].cargas[3].m, 6, "m"); eq(n.barras[1].cargas[4].d, 0.003, "d")
  eq(n.nodos[2].carga.p, 8, "nodo P"); eq(n.nodos[2].carga.ang, 45, "nodo angulo")
  ED.hacer(function() ED.m = m; return true end)
  ED.guardar_como("car"); ED.hacer(function(mm) mm.barras[1].cargas = {}; return true end)
  ED.abrir("car"); eq(#ED.m.barras[1].cargas, 4, "biblioteca")
  ED.deshacer(); eq(#ED.m.barras[1].cargas, 0, "deshacer"); ED.deshacer(); eq(#ED.m.barras[1].cargas, 4, "deshacer 2")
  ED.importar(ED.exportar()); eq(#ED.m.barras[1].cargas, 4, "documento")
  m = ED.copiar(ED.m)
  -- dividir en un punto: la respuesta no cambia (tambien justo en la puntual)
  for _, a in ipairs({ 2.3, 1 }) do
    local r0 = resolver(m)
    local md = ED.copiar(m)
    assert(ED.dividir_barra(md, 1, a))
    local r1 = resolver(md)
    near(r1.reac[1].rx, r0.reac[1].rx, "dividir rx " .. a, 1e-8); near(r1.reac[1].ry, r0.reac[1].ry, "dividir ry " .. a, 1e-8)
    near(r1.reac[1].mz, r0.reac[1].mz, "dividir mz " .. a, 1e-8)
    local _, _, M0 = E.eval(r0, 1, 3.5)
    local _, _, M1 = E.eval(r1, 2, 3.5 - a)
    near(M1, M0, "dividir M " .. a, 1e-8)
  end
  -- mover un nodo recorta los tramos
  ED.mover_nodo(m, 2, 2.4, 1.8); ED.ajustar_todas(m)
  local cs = m.barras[1].cargas
  near(cs[2].b, 3, "wp recortada"); near(cs[3].b, 3, "m recortado"); eq(cs[4].d, 0.003, "δ igual")
  check(resolver(m), "resuelve tras mover")
  local viejo = ED.normalizar({ nodos = { { x = 0, y = 0, carga = { fx = 1 } }, { x = 1, y = 0 } },
    barras = { { ni = 1, nj = 2, cargas = { { t = "P", a = 0.5, p = -1, dir = "GY" } } } } })
  eq(viejo.nodos[1].carga.p, nil, "modelo viejo"); eq(#viejo.barras[1].cargas, 1, "modelo viejo carga")
  eq(ED.calculo(viejo), viejo, "sin cargas ricas: la misma tabla")
end

-- ------------------------------------------------------- memoria
print("-- memoria: todos los metodos")
local usados = {}
local function memoria(nombre, m)
  ED.hacer(function() ED.m = m; return true end)
  ED.reiniciar_historial()
  Res.limpiar(); Mem.reiniciar()
  local ok, msg = Res.resolver(S, ED.m)
  check(ok, nombre .. ": resuelve (" .. tostring(msg) .. ")")
  if not ok then return {} end
  local mc = ED.calculo(ED.m)
  local full = Res.res.full or Res.res
  local si_hay, motivos = {}, {}
  for i, ent in ipairs(Mem.METODOS) do
    local id = ent:match("[^.]+$")
    local met = env.require(ent)
    local okA, si, por = pcall(met.aplica, mc, full)
    check(okA, nombre .. " " .. id .. ": aplica sin error " .. tostring(si))
    if okA and not si then
      check(type(por) == "string" and #por > 5, nombre .. " " .. id .. ": motivo")
      motivos[id] = por
    end
    Mem.elegir_metodo(i)
    local doc = Mem.documento()
    check(doc and #doc.caps > 0, nombre .. " " .. id .. ": documento")
    for k, cap in ipairs(doc.caps) do
      local okB, B = pcall(cap.bloques)
      check(okB, nombre .. " " .. id .. " cap " .. k .. ": " .. tostring(B))
      if okB then
        for _, b in ipairs(B) do
          check(b.t ~= "mal", nombre .. " " .. id .. " cap '" .. cap.titulo .. "': " .. tostring(b.s))
        end
        if okA and si and k == 1 and mc.origen then
          local hay = false
          for _, b in ipairs(B) do hay = hay or (type(b.s) == "string" and b.s:find(", dato: ") ~= nil) end
          check(hay, nombre .. " " .. id .. ": Datos dice de que carga viene")
        end
      end
    end
    if okA and si then
      si_hay[id] = true; usados[id] = true
    end
  end
  mock.paint()
  local t = {}
  for k in pairs(si_hay) do t[#t + 1] = k end
  table.sort(t)
  print("   " .. nombre .. ": " .. table.concat(t, " "))
  return si_hay, motivos
end
local function aplican(si, nombre, lista)
  for id in lista:gmatch("%S+") do check(si[id], nombre .. ": deberia aplicar " .. id) end
end

local VIGA = "rigidez fuerzas pendiente tresmom castigliano dobleint macaulay areamom conjugada virtual energia castdef estab seccion"
do
  local si = memoria("viga simple m", nuevo_m({ { 0, 0 }, { 6, 0 } }, { { 1, 2 } }, function(m)
    ap(m, 1, "articulado"); ap(m, 2, "rodilloX"); mrep(m, 1, 5, 1, 4); w(m, 1, -8)
  end))
  aplican(si, "viga simple m", "rigidez dobleint macaulay areamom conjugada virtual energia castdef estab seccion")
  local function continua()
    return nuevo_m({ { 0, 0 }, { 5, 0 }, { 9, 0 }, { 11, 0 } }, { { 1, 2 }, { 3, 2 }, { 3, 4 } }, function(m)
      ap(m, 1, "empotrado"); ap(m, 2, "rodilloX"); ap(m, 3, "rodilloX")
      mrep(m, 1, 6, 1, 4); mrep(m, 2, -4, 0.5, 3); mrep(m, 3, 3); w(m, 1, -10)
    end)
  end
  si = memoria("continua m", continua())
  aplican(si, "continua m", VIGA .. " cross kani takabeya")
  si = memoria("solo m", nuevo_m({ { 0, 0 }, { 5, 0 }, { 9, 0 } }, { { 1, 2 }, { 2, 3 } }, function(m)
    ap(m, 1, "articulado"); ap(m, 2, "rodilloX"); ap(m, 3, "empotrado"); mrep(m, 1, 6); mrep(m, 2, 2)
  end))
  aplican(si, "solo m", "rigidez tresmom macaulay dobleint energia")
  si = memoria("voladizo m", nuevo_m({ { 0, 0 }, { 4, 0 } }, { { 1, 2 } }, function(m)
    ap(m, 1, "empotrado"); mrep(m, 1, 5, 0, 3)
  end))
  aplican(si, "voladizo m", "rigidez dobleint macaulay areamom conjugada energia seccion")
  local function portico(extra)
    return nuevo_m({ { 0, 0 }, { 0, 3 }, { 5, 3 }, { 5, 0 } }, { { 1, 2 }, { 2, 3 }, { 3, 4 } }, function(m)
      ap(m, 1, "empotrado"); ap(m, 4, "empotrado"); ED.set_carga_nodo(m, 2, 15, 0, 0); w(m, 2, -10); extra(m)
    end)
  end
  local si2, mot = memoria("portico m", portico(function(m) mrep(m, 1, 4, 0.5, 2); mrep(m, 2, -3) end))
  aplican(si2, "portico m", "rigidez fuerzas pendiente cross kani castigliano virtual energia castdef cortante seccion estab")
  for _, id in ipairs({ "aprvert", "portal", "voladizo" }) do
    check(not si2[id] and (mot[id] or ""):find("Momento repartido"), id .. ": no aplica con momento repartido")
  end
  local polar = portico(function(m) ED.set_carga_nodo_polar(m, 3, 10, 200, 0); carga(m, 1, { t = "Pi", a = 1, p = 8, ang = -20 }) end)
  si = memoria("portico inclinadas", polar)
  aplican(si, "portico inclinadas", "rigidez fuerzas pendiente cortante energia")
  si = memoria("cubierta proyeccion", nuevo_m({ { 0, 0 }, { 0, 3 }, { 4, 5 }, { 8, 3 }, { 8, 0 } },
    { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 5 } }, function(m)
      ap(m, 1, "empotrado"); ap(m, 5, "articulado")
      carga(m, 2, { t = "wp", a = 0, b = ED.longitud(m, 2), w1 = -5, w2 = -5, proy = "H" })
      carga(m, 3, { t = "wp", a = 0.5, b = 3, w1 = -5, w2 = -2, proy = "H" })
      carga(m, 1, { t = "wp", a = 0, b = 3, w1 = 4, w2 = 4, proy = "V" })
    end))
  aplican(si, "cubierta proyeccion", "rigidez fuerzas pendiente energia estab seccion")
  si = memoria("cercha isostatica δ", nuevo_m({ { 0, 0 }, { 4, 0 }, { 2, 2 } },
    { { 1, 2, tipo = "cercha" }, { 2, 3, tipo = "cercha" }, { 1, 3, tipo = "cercha" } }, function(m)
      ap(m, 1, "articulado"); ap(m, 2, "rodilloX"); carga(m, 1, { t = "err", d = 0.005 })
      ED.set_carga_nodo_polar(m, 3, 12, -70, 0)
    end))
  aplican(si, "cercha isostatica δ", "rigidez virtual energia castdef nudoscer ritter henneberg estab holgura")
  si = memoria("cercha hiperestatica δ", tres_barras(0.004))
  aplican(si, "cercha hiperestatica δ", "rigidez fuerzas castigliano virtual energia castdef estab")
  si = memoria("portico δ", portico(function(m) carga(m, 2, { t = "err", d = -0.004 }) end))
  aplican(si, "portico δ", "rigidez fuerzas pendiente castigliano virtual energia castdef")
  si = memoria("cercha m", nuevo_m({ { 0, 0 }, { 4, 0 }, { 2, 2 } },
    { { 1, 2, tipo = "cercha" }, { 2, 3, tipo = "cercha" }, { 1, 3, tipo = "cercha" } }, function(m)
      ap(m, 1, "articulado"); ap(m, 2, "rodilloX"); mrep(m, 2, 5); ED.set_carga_nodo(m, 3, 0, -10, 0)
    end))
  aplican(si, "cercha m", "rigidez nudoscer ritter henneberg estab")
  local t = {}
  for k in pairs(usados) do t[#t + 1] = k end
  print("   metodos ejercitados: " .. #t .. "/" .. #Mem.METODOS)
end

-- ------------------------------------------------------------- interfaz
print("-- interfaz")
local function key(k) mock.key(k) end
local function typed(s) for c in s:gmatch(".") do mock.key(c) end end
local function shown(s) mock.paint(); return (mock.has_text(s)) end
local function dentro(label)
  mock.paint()
  for _, t in ipairs(mock.screen_text()) do
    check(t.x >= 0 and t.x + t.w <= mock.W + 2 and t.y >= 0 and t.y + t.h <= mock.H + 2,
      label .. ": texto fuera de pantalla '" .. t.text .. "'")
  end
end
local nfoto = 0
local function foto(name)
  nfoto = nfoto + 1
  dentro(name)
  local n = string.format("car_%02d_%s", nfoto, name)
  mock.dump_ops("build/png/" .. n .. ".json")
  mock.render_png(n)
end
local function abajo(n) for _ = 1, n do key("down") end end

Res.limpiar(); Mem.reiniciar(); U.set("kN-m")
while D.activo() do key("escape") end
local function escena(nodos, barras, extra)
  local m = nuevo_m(nodos, barras, extra)
  ED.hacer(function() ED.m = m; return true end)
  V.encuadrar(ED.m); H.set_tool("sel")
end
escena({ { 0, 0 }, { 6, 0 } }, { { 1, 2 } }, function(m) ap(m, 1, "empotrado"); ap(m, 2, "rodilloX") end)
H.menu_carga_barra(1); foto("menu_tipos")
abajo(7); foto("menu_tipos_abajo"); while D.activo() do key("escape") end
local function abrir_tipo(k)
  H.menu_carga_barra(1)
  if #ED.m.barras[1].cargas > 0 then key("enter") end
  -- el menu de tipos abre en la opcion 2
  abajo(k - 2); key("enter")
end
for i, t in ipairs({ { 6, "Pi", "form_inclinada" }, { 7, "wp", "form_proyeccion" }, { 8, "m", "form_momento" },
                     { 9, "err", "form_error" } }) do
  abrir_tipo(t[1]); foto(t[3]); key("enter")
  check(not D.activo(), t[3] .. ": acepta los valores por omisión")
  local c = ED.m.barras[1].cargas[i]
  eq(c and c.t, t[2], t[3] .. ": tipo")
end
H.menu_carga_barra(1); foto("lista_cargas")
for _, s in ipairs({ "° a=", "proy. horiz.", "kN·m/m", "Error δ +5 mm" }) do check(shown(s), "lista: " .. s) end
-- editar cada una conserva sus valores
for k = 1, 4 do
  local antes = ED.copiar(ED.m.barras[1].cargas[k])
  while D.activo() do key("escape") end
  H.menu_carga_barra(1); abajo(k); key("enter"); key("enter")
  check(D.activo(), "editor de la carga " .. k); key("enter")
  local c = ED.m.barras[1].cargas[k]
  for campo, v in pairs(antes) do
    if type(v) == "number" then near(c[campo], v, "editar " .. k .. " " .. campo) else eq(c[campo], v, "editar " .. campo) end
  end
end
while D.activo() do key("escape") end
foto("dibujo_una_barra")
-- cada una sola, para ver su dibujo
local function sola(nombre, c, nodos)
  escena(nodos or { { 0, 0 }, { 4, 3 } }, { { 1, 2 } }, function(m) ap(m, 1, "empotrado"); carga(m, 1, c) end)
  foto(nombre)
end
sola("inclinada", { t = "Pi", a = 2.5, p = 10, ang = -60 })
check(shown("10 kN -60°"), "etiqueta inclinada")
sola("nieve", { t = "wp", a = 0, b = 5, w1 = -5, w2 = -5, proy = "H" }); check(shown("hor."), "etiqueta nieve")
sola("viento", { t = "wp", a = 0, b = 5, w1 = 2, w2 = 6, proy = "V" }); check(shown("ver."), "etiqueta viento")
sola("momento_rep", { t = "m", a = 1, b = 4, m = -6 }); check(shown("kN·m/m"), "etiqueta m")
sola("error_larga", { t = "err", d = 0.005 }); check(shown("δ +5 mm"), "etiqueta δ")
sola("error_corta", { t = "err", d = -0.003 }); check(shown("δ -3 mm"), "etiqueta δ corta")
-- nodo con P y angulo
escena({ { 0, 0 }, { 6, 0 } }, { { 1, 2 } }, function(m) ap(m, 1, "empotrado") end)
H.dialogo_carga_nodo(2); foto("form_nodo")
abajo(3); typed("10"); key("down"); typed("-30"); key("enter")
eq(ED.m.nodos[2].carga and ED.m.nodos[2].carga.ang, -30, "nodo: angulo desde el dialogo")
near(ED.m.nodos[2].carga.fx, 10 * cos(rad(30)), "nodo: Fx")
foto("nodo_polar"); check(shown("10 kN -30°"), "etiqueta del nodo")
H.dialogo_carga_nodo(2); check(shown("P 10 kN a -30°"), "describir nodo"); key("enter")
foto("form_nodo_editar"); key("enter"); eq(ED.m.nodos[2].carga.p, 10, "editar sin cambios conserva P")

-- resultados y memoria
escena({ { 0, 0 }, { 0, 3 }, { 4, 4.5 }, { 8, 3 }, { 8, 0 } }, { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 5 } }, function(m)
  ap(m, 1, "empotrado"); ap(m, 5, "articulado")
  carga(m, 2, { t = "wp", a = 0, b = ED.longitud(m, 2), w1 = -5, w2 = -5, proy = "H" })
  mrep(m, 3, 4)
  carga(m, 1, { t = "wp", a = 0, b = 3, w1 = 3, w2 = 3, proy = "V" })
  carga(m, 4, { t = "err", d = 0.004 })
  ED.set_carga_nodo_polar(m, 3, 12, -70, 0)
end)
foto("portico_cargas")
H.resolver(); check(Res.res ~= nil, "portico resuelto")
for _, v in ipairs({ "v", "m" }) do key(v); foto("vista_" .. v) end
key("e"); foto("ecuaciones")
H.ir("mem"); Mem.fijar_metodo("rigidez"); check(shown("dato: "), "Datos: de donde viene"); foto("memoria_datos")
abajo(6); foto("memoria_datos_abajo")
Mem.fijar_metodo("portal"); foto("memoria_no_aplica")
Res.limpiar()
-- otras unidades
U.set("tf-m")
escena({ { 0, 0 }, { 6, 0 } }, { { 1, 2 } }, function(m) ap(m, 1, "empotrado"); mrep(m, 1, 9.80665) end)
foto("unidades_tf"); check(shown("1 tf·m/m"), "momento repartido en tf")
U.set("kN-m")

print(checks .. " comprobaciones, " .. fails .. " fallos")
if fails > 0 then os.exit(1) end
