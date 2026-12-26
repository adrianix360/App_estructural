-- test_apoyos.lua - Apoyos (grupo F, docs/modelado.md §3): guias y rodillo inclinado.
-- Desde la raiz, tras `python -I tools/build.py --no-tns`. PNG en build/png/apo_NN_*.png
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
local CALC = env.require("core.calculo")
local LA = env.require("core.linalg")

local rad, sin, cos, abs, max = math.rad, math.sin, math.cos, math.abs, math.max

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
local function ap(m, i, t) assert(ED.set_apoyo_tipo(m, i, t)) end
local function inc(m, i, ang, dn)
  assert(ED.set_rodillo_inclinado(m, i, ang))
  if dn then
    if m.nodos[i].apoyo.ang then assert(ED.set_asentamiento_inclinado(m, i, dn))
    else error("sin angulo") end
  end
end
local function resolver(m)
  local mc = ED.calculo(m)
  local res, err = S.resolver(mc)
  if not res then error("no resuelve: " .. err.msg, 2) end
  return CALC.vista(res, mc), res, mc
end

-- ------------------------------------------------------------------- guias
print("-- guias (casos de libro)")
do
  local E, I, L, h = 200e6, 1e-4, 6, 4
  local EI = E * I
  -- empotrada-guiada con carga uniforme: MA = wL²/3, MB = wL²/6, δ = wL⁴/24EI
  local m = nuevo_m({ { 0, 0 }, { L, 0 } }, { { 1, 2 } }, function(mm)
    ap(mm, 1, "empotrado"); ap(mm, 2, "guiaY"); w(mm, 1, -10)
  end)
  eq(ED.apoyo_tipo(m.nodos[2].apoyo), "guiaY", "tipo guia vertical")
  local r = resolver(m)
  near(r.d[2].uy, -10 * L ^ 4 / (24 * EI), "guia vertical: flecha", 1e-9)
  near(r.d[2].rz, 0, "guia: sin giro"); near(r.d[2].ux, 0, "guia vertical: sin ux")
  near(abs(r.reac[1].mz), 10 * L ^ 2 / 3, "MA = wL2/3", 1e-9)
  near(abs(r.reac[2].mz), 10 * L ^ 2 / 6, "MB = wL2/6", 1e-9)
  near(r.reac[1].ry, 10 * L, "Ry = wL"); near(r.reac[2].ry, 0, "la guia no toma fuerza vertical")
  -- carga puntual en el extremo guiado: δ = PL³/12EI, M = PL/2
  m = nuevo_m({ { 0, 0 }, { L, 0 } }, { { 1, 2 } }, function(mm)
    ap(mm, 1, "empotrado"); ap(mm, 2, "guiaY"); ED.set_carga_nodo(mm, 2, 0, -12, 0)
  end)
  r = resolver(m)
  near(r.d[2].uy, -12 * L ^ 3 / (12 * EI), "δ = PL3/12EI", 1e-9)
  near(abs(r.reac[2].mz), 12 * L / 2, "M = PL/2", 1e-9)
  -- columna con guia horizontal arriba: δ = Hh³/12EI
  m = nuevo_m({ { 0, 0 }, { 0, h } }, { { 1, 2 } }, function(mm)
    ap(mm, 1, "empotrado"); ap(mm, 2, "guiaX"); ED.set_carga_nodo(mm, 2, 15, 0, 0)
  end)
  eq(ED.apoyo_tipo(m.nodos[2].apoyo), "guiaX", "tipo guia horizontal")
  r = resolver(m)
  near(r.d[2].ux, 15 * h ^ 3 / (12 * EI), "guia horizontal: δ", 1e-9)
  near(r.d[2].uy, 0, "guia horizontal: sin uy"); near(r.d[2].rz, 0, "guia horizontal: sin giro")
  near(abs(r.reac[1].mz), 15 * h / 2, "base M = Hh/2", 1e-9)
  near(abs(r.reac[2].mz), 15 * h / 2, "guia M = Hh/2", 1e-9)
end

-- ------------------------------------------------------- solucion exacta
-- Giro de ejes en el nodo del rodillo: q = Tᵀ u con ejes (t, n); se impone q_n = dn.
local function exacta(m, rodillos)
  local sin_ap = ED.copiar(m)
  for _, q in ipairs(rodillos) do sin_ap.nodos[q.i].apoyo = nil end
  local base = CALC.traducir(sin_ap)
  local sis = assert(S.sistema(base))
  local n = sis.nf
  local T = LA.mat(n, n)
  for i = 1, n do T[i][i] = 1 end
  local fijo, val = {}, {}
  for _, q in ipairs(rodillos) do
    local fx, fy = sis.libre[3 * q.i - 2], sis.libre[3 * q.i - 1]
    assert(fx > 0 and fy > 0)
    local c, s = cos(rad(q.ang)), sin(rad(q.ang))
    -- columnas: t = (c, s) en fx, n = (-s, c) en fy
    T[fx][fx], T[fy][fx] = c, s
    T[fx][fy], T[fy][fy] = -s, c
    fijo[fy], val[fy] = true, q.dn or 0
  end
  local KT, K2, F2 = LA.mat(n, n), LA.mat(n, n), {}
  for i = 1, n do
    for j = 1, n do
      local v = 0
      for k = 1, n do v = v + sis.K[i][k] * T[k][j] end
      KT[i][j] = v
    end
  end
  for i = 1, n do
    F2[i] = 0
    for k = 1, n do F2[i] = F2[i] + T[k][i] * sis.F[k] end
    for j = 1, n do
      local v = 0
      for k = 1, n do v = v + T[k][i] * KT[k][j] end
      K2[i][j] = v
    end
  end
  local libres = {}
  for i = 1, n do if not fijo[i] then libres[#libres + 1] = i end end
  local A, b = LA.mat(#libres, #libres), {}
  for a, i in ipairs(libres) do
    b[a] = F2[i]
    for j, v in pairs(val) do b[a] = b[a] - K2[i][j] * v end
    for c, j in ipairs(libres) do A[a][c] = K2[i][j] end
  end
  local x = assert(LA.solve(A, b, #libres))
  local q = {}
  for a, i in ipairs(libres) do q[i] = x[a] end
  for j, v in pairs(val) do q[j] = v end
  local u = {}
  for i = 1, n do
    u[i] = 0
    for k = 1, n do u[i] = u[i] + T[i][k] * q[k] end
  end
  local out = { d = {}, R = {} }
  for i = 1, sis.nn do
    local d = {}
    for k = 1, 3 do
      local g = 3 * (i - 1) + k
      d[k] = sis.libre[g] > 0 and u[sis.libre[g]] or (sis.tg[g] == 2 and sis.presc[g] or 0)
    end
    out.d[i] = d
  end
  -- reaccion del rodillo: residuo K u - F en la direccion n
  for _, r in ipairs(rodillos) do
    local fy = sis.libre[3 * r.i - 1]
    local v = -F2[fy]
    for j = 1, n do v = v + K2[fy][j] * q[j] end
    out.R[r.i] = v
  end
  return out
end

local function comparar(nombre, m, rodillos)
  local ex = exacta(m, rodillos)
  local ok, r = pcall(resolver, m)
  if not ok then check(false, nombre .. ": " .. tostring(r)); return 0 end
  local dmax, rmax = 0, 0
  for i = 1, #m.nodos do for k = 1, 3 do dmax = max(dmax, abs(ex.d[i][k])) end end
  for _, v in pairs(ex.R) do rmax = max(rmax, abs(v)) end
  for i, rc in pairs(r.reac) do rmax = max(rmax, abs(rc.rx), abs(rc.ry)) end
  local peor = 0
  for i = 1, #m.nodos do
    local d = r.d[i]
    local v = { d.ux, d.uy, d.rz }
    for k = 1, 3 do if v[k] then peor = max(peor, abs(v[k] - ex.d[i][k]) / max(dmax, 1e-30)) end end
  end
  for _, q in ipairs(rodillos) do
    local rc = r.reac[q.i]
    check(rc and rc.R, nombre .. ": R en el nodo " .. q.i)
    if rc and rc.R then
      peor = max(peor, abs(rc.R - ex.R[q.i]) / max(rmax, 1e-30))
      near(rc.rx, -rc.R * sin(rad(q.ang)), nombre .. " Rx", 1e-9)
      near(rc.ry, rc.R * cos(rad(q.ang)), nombre .. " Ry", 1e-9)
    end
  end
  check(peor < 1e-6, nombre .. ": error relativo " .. string.format("%.2e", peor))
  check(#r.d == #m.nodos and #r.barras == #m.barras, nombre .. ": la vista no enseña la biela")
  check(r.equilibrio.rel < 1e-6, nombre .. ": equilibrio " .. tostring(r.equilibrio.rel))
  return peor
end

local ANG = { 5, 30, 45, 60, 89, -30, 120, 0.05 }
local function viga(L, props)
  return function()
    return nuevo_m({ { 0, 0 }, { L, 0 } }, { { 1, 2 } }, function(m)
      for k, v in pairs(props or {}) do m.barras[1][k] = v end
      ap(m, 1, "articulado"); w(m, 1, -10); ED.set_carga_nodo(m, 2, 3, 0, 4)
    end), { 2 }
  end
end
local MODELOS = {
  { "viga", viga(6) },
  { "viga larga y esbelta", viga(30, { I = 1e-6 }) },
  { "viga corta y robusta", viga(0.4, { I = 0.01, A = 0.2 }) },
  { "continua", function()
    return nuevo_m({ { 0, 0 }, { 5, 0 }, { 9, 0 } }, { { 1, 2 }, { 2, 3 } }, function(m)
      ap(m, 1, "empotrado"); ap(m, 3, "rodilloX"); w(m, 1, -10); w(m, 2, -6)
    end), { 2 }
  end },
  { "portico", function()
    return nuevo_m({ { 0, 0 }, { 0, 3 }, { 5, 3 }, { 5, 0 } }, { { 1, 2 }, { 2, 3 }, { 3, 4 } }, function(m)
      ap(m, 1, "empotrado"); ED.set_carga_nodo(m, 2, 20, 0, 0); w(m, 2, -12)
    end), { 4 }
  end },
  { "portico con dos rodillos", function()
    return nuevo_m({ { 0, 0 }, { 0, 3 }, { 5, 3 }, { 5, 0 } }, { { 1, 2 }, { 2, 3 }, { 3, 4 } }, function(m)
      ap(m, 1, "articulado"); ED.set_carga_nodo(m, 2, 20, 0, 0); w(m, 2, -12)
    end), { 4, 3 }
  end },
  { "cercha", function()
    return nuevo_m({ { 0, 0 }, { 4, 0 }, { 2, 2 } },
      { { 1, 2, tipo = "cercha" }, { 2, 3, tipo = "cercha" }, { 1, 3, tipo = "cercha" } }, function(m)
        ap(m, 1, "articulado"); ED.set_carga_nodo(m, 3, 5, -10, 0)
      end), { 2 }
  end },
  { "rigida", viga(6, { tipo = "rigida" }) },
  { "EI relativo", viga(6, { rel = true, EI = 2 }) },
  { "con resorte", function()
    return nuevo_m({ { 0, 0 }, { 4, 0 }, { 4, -2 } }, { { 1, 2 }, { 3, 2, tipo = "resorte", k = 1500 } },
      function(m) ap(m, 1, "articulado"); ap(m, 3, "articulado"); w(m, 1, -10) end), { 2 }
  end },
}

print("-- rodillo inclinado contra la solucion exacta")
do
  local peor = 0
  for _, c in ipairs(MODELOS) do
    for _, a in ipairs(ANG) do
      local m, nodos = c[2]()
      local rod = {}
      for k, i in ipairs(nodos) do
        local ang = (k == 1) and a or -20
        inc(m, i, ang)
        rod[k] = { i = i, ang = m.nodos[i].apoyo.ang }
      end
      -- la segunda reaccion con dos rodillos: el portico de 2 rodillos debe ser estable
      peor = max(peor, comparar(c[1] .. " " .. a, m, rod))
    end
    -- asentamiento perpendicular al plano
    if c[1] ~= "EI relativo" then
      local m, nodos = c[2]()
      inc(m, nodos[1], 35, -0.01)
      local rod = { { i = nodos[1], ang = 35, dn = -0.01 } }
      if nodos[2] then inc(m, nodos[2], -20); rod[2] = { i = nodos[2], ang = -20 } end
      peor = max(peor, comparar(c[1] .. " con asentamiento", m, rod))
    end
  end
  print(string.format("   peor error relativo: %.1e", peor))
end

print("-- estatica, 0 y 90 grados, avisos")
do
  -- viga biapoyada con P central: Ry = P/2, Rx = -Ry tan a
  local m = nuevo_m({ { 0, 0 }, { 3, 0 }, { 6, 0 } }, { { 1, 2 }, { 2, 3 } }, function(mm)
    ap(mm, 1, "articulado"); ED.set_carga_nodo(mm, 2, 0, -10, 0); inc(mm, 3, 30)
  end)
  local r = resolver(m)
  near(r.reac[3].ry, 5, "Ry = P/2", 1e-9); near(r.reac[3].rx, -5 * math.tan(rad(30)), "Rx", 1e-9)
  near(r.reac[1].rx, -r.reac[3].rx, "Rx del fijo", 1e-9)
  eq(S.clasificar(ED.calculo(m)).grado, 0, "grado igual que con rodillo")
  eq(S.clasificar(ED.calculo(m)).tipo, "isostatica", "isostatica")
  -- 0 y 90: igual que el rodillo normal y el de pared, tambien guardando el angulo
  for _, c in ipairs({ { 0, "rodilloX" }, { 90, "rodilloY" }, { 180, "rodilloX" }, { -90, "rodilloY" } }) do
    local function p() return nuevo_m({ { 0, 0 }, { 0, 3 }, { 5, 3 }, { 5, 0 } }, { { 1, 2 }, { 2, 3 }, { 3, 4 } },
      function(mm) ap(mm, 1, "empotrado"); ED.set_carga_nodo(mm, 2, 20, 0, 0); w(mm, 2, -12) end) end
    local a, b = p(), p()
    inc(a, 4, c[1]); ap(b, 4, c[2])
    eq(ED.apoyo_tipo(a.nodos[4].apoyo), c[2], "angulo " .. c[1])
    local cr = p()
    cr.nodos[4].apoyo = { ang = c[1], dn = 0 }          -- guardado con angulo
    local rb, rc = resolver(b), resolver(cr)
    check(not ED.calculo(cr).bielas and #ED.calculo(cr).barras == 3, "sin biela a " .. c[1])
    for i = 1, 4 do
      for _, k in ipairs({ "ux", "uy", "rz" }) do near(rc.d[i][k], rb.d[i][k], "d " .. c[1], 1e-12) end
    end
    near(rc.reac[4].rx, rb.reac[4].rx, "rx " .. c[1], 1e-12); near(rc.reac[4].ry, rb.reac[4].ry, "ry " .. c[1], 1e-12)
  end
  -- EI relativo con asentamiento: aviso
  local mr = nuevo_m({ { 0, 0 }, { 6, 0 } }, { { 1, 2, rel = true, EI = 1 } }, function(mm)
    ap(mm, 1, "articulado"); inc(mm, 2, 30, -0.01)
  end)
  local res, err = S.resolver(ED.calculo(mr))
  check(not res and err.msg:find("asentamientos"), "EI relativo + asentamiento: aviso")
  -- mezcla
  mr = nuevo_m({ { 0, 0 }, { 6, 0 }, { 9, 0 } }, { { 1, 2, rel = true, EI = 1 }, { 2, 3 } }, function(mm)
    ap(mm, 1, "empotrado"); inc(mm, 3, 30)
  end)
  res, err = S.resolver(ED.calculo(mr))
  check(not res and err.msg:find("No mezcle"), "mezcla: aviso")
  -- mecanismo: el aviso no nombra la biela ni su nodo
  local mm = nuevo_m({ { 0, 0 }, { 6, 0 } }, { { 1, 2 } }, function(x) inc(x, 2, 30) end)
  local mc = ED.calculo(mm)
  res, err = S.resolver(mc)
  check(not res, "solo un rodillo: mecanismo")
  local msg = CALC.nombrar(err.msg, mc)
  check(not msg:find("odo 3") and not msg:find("arra 2"), "aviso sin biela: " .. msg)
  -- nodo suelto con rodillo inclinado: se dice que esta suelto
  mm = nuevo_m({ { 0, 0 }, { 6, 0 }, { 8, 0 } }, { { 1, 2 } }, function(x) ap(x, 1, "empotrado"); inc(x, 3, 30) end)
  res, err = S.resolver(ED.calculo(mm))
  check(not res and err.cod == "NODO_SUELTO" and err.nodo == 3, "nodo suelto: " .. tostring(err and err.msg))
end

-- --------------------------------------------------------------- persistencia
print("-- persistencia")
do
  local m = nuevo_m({ { 0, 0 }, { 6, 0 } }, { { 1, 2 } }, function(mm)
    ap(mm, 1, "guiaY"); inc(mm, 2, 30, -0.004); w(mm, 1, -5)
  end)
  local n = ED.normalizar(ED.serializar(m))
  eq(n.nodos[2].apoyo.ang, 30, "normalizar: angulo"); eq(n.nodos[2].apoyo.dn, -0.004, "normalizar: dn")
  eq(ED.apoyo_tipo(n.nodos[1].apoyo), "guiaY", "normalizar: guia")
  ED.hacer(function() ED.m = m; return true end)
  ED.guardar_como("apo"); ED.hacer(function(mm) return ED.set_rodillo_inclinado(mm, 2, 45) end)
  ED.abrir("apo"); eq(ED.m.nodos[2].apoyo.ang, 30, "biblioteca")
  ED.deshacer(); eq(ED.m.nodos[2].apoyo.ang, 45, "deshacer")
  ED.hacer(function(mm) return ED.dividir_barra(mm, 1, 2) and true end)
  eq(ED.m.nodos[2].apoyo.ang, 45, "dividir conserva el rodillo")
  eq(ED.apoyo_tipo(ED.m.nodos[1].apoyo), "guiaY", "dividir conserva la guia")
  ED.importar(ED.exportar())
  eq(ED.m.nodos[2].apoyo.ang, 45, "documento")
  local viejo = ED.normalizar({ nodos = { { x = 0, y = 0, apoyo = { uy = true } }, { x = 1, y = 0 } },
    barras = { { ni = 1, nj = 2 } } })
  eq(ED.apoyo_tipo(viejo.nodos[1].apoyo), "rodilloX", "modelo viejo"); eq(viejo.nodos[1].apoyo.ang, nil, "sin angulo")
end

-- ------------------------------------------------------------- memoria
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
        if okA and si and k == 1 and mc.bielas then
          local q = mc.bielas[1]
          check(B[1].s == "Barra " .. q.barra .. " y nodo " .. q.base .. ": biela del rodillo inclinado del nodo "
            .. q.nodo .. ".", nombre .. " " .. id .. ": linea de la biela: " .. tostring(B[1].s))
        end
        if okA and not si and mc.bielas then
          check(B[1].s:find("^Con rodillo inclinado"), nombre .. " " .. id .. ": motivo: " .. tostring(B[1].s))
          motivos[id] = B[1].s
        end
      end
    end
    if okA and si then
      si_hay[id] = true; usados[id] = true
      if type(met.opciones) == "function" then
        local okO, l = pcall(met.opciones, mc, full, nil, { F = 1, uF = "kN", uM = "kN·m", D = 1000, uD = "mm",
          E = 1, A = 1, I = 1, uE = "", uA = "", uI = "" })
        check(okO, nombre .. " " .. id .. ": opciones " .. tostring(l))
      end
    end
  end
  mock.paint()
  return si_hay, motivos
end

local todos_motivos = {}
local function probar(nombre, m, minimo)
  local si, mot = memoria(nombre, m)
  local t = {}
  for k in pairs(si) do t[#t + 1] = k end
  table.sort(t)
  print("   " .. nombre .. ": " .. table.concat(t, " "))
  check(#t >= (minimo or 3), nombre .. ": pocos metodos aplican (" .. #t .. ")")
  for k, v in pairs(mot or {}) do todos_motivos[nombre .. "/" .. k] = v end
  return si
end

for _, c in ipairs(MODELOS) do
  local m, nodos = c[2]()
  inc(m, nodos[1], 30)
  if nodos[2] then inc(m, nodos[2], -20) end
  probar(c[1] .. " inclinado", m)
end
do
  local m, nodos = MODELOS[4][2]()
  inc(m, nodos[1], 40, -0.005)
  probar("continua inclinada con asentamiento", m)
end
local function guiada(extra)
  return nuevo_m({ { 0, 0 }, { 6, 0 } }, { { 1, 2 } }, function(m)
    ap(m, 1, "empotrado"); ap(m, 2, "guiaY"); w(m, 1, -10); if extra then extra(m) end
  end)
end
probar("viga guiada", guiada())
probar("viga guiada P", nuevo_m({ { 0, 0 }, { 6, 0 } }, { { 1, 2 } }, function(m)
  ap(m, 1, "empotrado"); ap(m, 2, "guiaY"); ED.set_carga_nodo(m, 2, 0, -10, 0) end))
probar("continua guiada", nuevo_m({ { 0, 0 }, { 5, 0 }, { 9, 0 } }, { { 1, 2 }, { 2, 3 } }, function(m)
  ap(m, 1, "articulado"); ap(m, 2, "rodilloX"); ap(m, 3, "guiaY"); w(m, 1, -10); w(m, 2, -6) end))
probar("guiada al inicio", nuevo_m({ { 0, 0 }, { 5, 0 } }, { { 1, 2 } }, function(m)
  ap(m, 1, "guiaY"); ap(m, 2, "articulado"); w(m, 1, -10) end))
probar("portico con guia horizontal", nuevo_m({ { 0, 0 }, { 0, 3 }, { 5, 3 }, { 5, 0 } },
  { { 1, 2 }, { 2, 3 }, { 3, 4 } }, function(m)
    ap(m, 1, "empotrado"); ap(m, 4, "empotrado"); ap(m, 3, "guiaX"); ED.set_carga_nodo(m, 2, 20, 0, 0); w(m, 2, -12)
  end))
probar("portico con base guiada", nuevo_m({ { 0, 0 }, { 0, 3 }, { 5, 3 }, { 5, 0 } },
  { { 1, 2 }, { 2, 3 }, { 3, 4 } }, function(m)
    ap(m, 1, "empotrado"); ap(m, 4, "guiaX"); ED.set_carga_nodo(m, 2, 20, 0, 0); w(m, 2, -12)
  end))
probar("columna con guia", nuevo_m({ { 0, 0 }, { 0, 4 } }, { { 1, 2 } }, function(m)
  ap(m, 1, "empotrado"); ap(m, 2, "guiaX"); ED.set_carga_nodo(m, 2, 15, 0, 0) end))
do
  local t = {}
  for k in pairs(usados) do t[#t + 1] = k end
  table.sort(t)
  print("   metodos ejercitados (" .. #t .. "/" .. #Mem.METODOS .. "): " .. table.concat(t, " "))
end
if os.getenv("VER_MOTIVOS") then for k, v in pairs(todos_motivos) do print(k, v) end end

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
local nfoto = 0
local function png(name)
  nfoto = nfoto + 1
  mock.paint()
  local n = string.format("apo_%02d_%s", nfoto, name)
  mock.dump_ops("build/png/" .. n .. ".json")
  mock.render_png(n)
end
local function foto(name) dentro(name); png(name) end
local function abajo(n) for _ = 1, n do key("down") end end

Res.limpiar(); Mem.reiniciar(); U.set("kN-m")
while D.activo() do key("escape") end
local function escena()
  local m = nuevo_m({ { 0, 0 }, { 4, 0 }, { 8, 0 } }, { { 1, 2 }, { 2, 3 } }, function(mm)
    ap(mm, 1, "articulado"); w(mm, 1, -10); w(mm, 2, -10)
  end)
  ED.hacer(function() ED.m = m; return true end)
  V.encuadrar(ED.m)
end
escena()
H.set_tool("apoyo"); clic(8, 0); foto("menu_apoyo")
abajo(7); foto("menu_apoyo_abajo"); key("enter")
check(shown("Ángulo"), "formulario del angulo"); foto("form_angulo")
typed("30"); key("enter")
eq(ED.m.nodos[3].apoyo.ang, 30, "rodillo inclinado desde el menu")
foto("rodillo_30")
clic(8, 0); key("6"); check(shown("perpendicular"), "asentamiento del inclinado"); foto("form_asent"); key("escape")
-- guias desde el menu
clic(4, 0); abajo(8); key("enter")
eq(ED.apoyo_tipo(ED.m.nodos[2].apoyo), "guiaX", "guia horizontal desde el menu"); foto("guia_horizontal")
ED.deshacer()

H.set_tool("sel"); H.resolver()
check(Res.res and #Res.res.barras == 2 and #Res.res.d == 3 and Res.res.full and #Res.res.full.barras == 3,
  "vista sin biela")
check(shown("R=") and shown("Rx="), "reaccion R y componentes"); foto("reacciones")
clic(8, 0); check(shown("plano 30"), "cursor en el nodo del rodillo"); foto("cursor_nodo")
key("escape")
for _, v in ipairs({ "n", "v", "m", "d" }) do key(v); foto("vista_" .. v) end
key("right"); for _ = 1, 30 do key("right") end
check(Res.cur and Res.cur.e <= 2, "el cursor no entra en la biela")
key("escape"); key("t"); foto("tabla"); for _ = 1, 8 do key("down") end; foto("tabla_abajo")
for _, row in ipairs(Res.tab_rows) do
  check(not (row.k == "c" and (tostring(row.c[1]) == "4" or tostring(row.c[1]):find("^3 %("))), "tabla sin biela")
end
key("e"); key("right"); key("right"); foto("ecuaciones"); check(Res.eb <= 2, "ecuaciones sin biela")
H.ir("mem"); Mem.fijar_metodo("rigidez"); check(shown("biela del rodillo"), "Datos: biela"); foto("memoria_datos")
-- las opciones no ofrecen la biela ni su nodo
do
  local mc = ED.calculo(ED.m)
  for _, id in ipairs({ "seccion", "influencia", "virtual", "nudoscer", "henneberg" }) do
    if Mem.fijar_metodo(id) and Mem.menu_opciones() then
      local d = D.activo()
      for _, it in ipairs(d.items) do
        check(not it:find("Barra 3 %(") and not it:find("nodo 4"), id .. ": opcion con biela: " .. it)
      end
      while D.activo() do key("escape") end
    end
  end
end
Mem.fijar_metodo("tresmom"); foto("memoria_no_aplica")
Res.limpiar()

-- rodillos y guias en pantalla, en varias posiciones
local m = nuevo_m({ { 0, 0 }, { 0, 3 }, { 5, 3 }, { 5, 0 }, { 8, 3 } }, { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 3, 5 } },
  function(mm) ap(mm, 1, "guiaX"); inc(mm, 4, -35); ap(mm, 5, "guiaY"); inc(mm, 2, 60)
    w(mm, 2, -8); ED.set_carga_nodo(mm, 2, 10, 0, 0) end)
ED.hacer(function() ED.m = m; return true end); V.encuadrar(ED.m); H.set_tool("sel")
foto("simbolos")
H.resolver(); check(Res.res ~= nil, "simbolos resueltos"); key("r"); foto("dos_rodillos_reac")
key("d"); foto("dos_rodillos_def")
Res.limpiar()

print(checks .. " comprobaciones, " .. fails .. " fallos")
if fails > 0 then os.exit(1) end
