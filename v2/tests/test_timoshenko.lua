-- test_timoshenko.lua - Deformacion por cortante (Timoshenko): formas cerradas, solucion
-- independiente (metodo de las fuerzas con integrales numericas de M, N y V escrito aqui),
-- cargas, memoria, guardado e interfaz. Uso: desde la raiz, tras `python -I tools/build.py --no-tns`.
-- PNG en build/png/cor_NN_*.png
local mock = dofile("tests/mock_nspire.lua")
local env = mock.load_app("build/app.lua")

local fails, checks = 0, 0
local function check(cond, msg)
  checks = checks + 1
  if not cond then
    fails = fails + 1
    if fails <= 60 then print("FALLO: " .. tostring(msg)) end
  end
end
local function eq(a, b, msg) check(a == b, (msg or "eq") .. ": esperado " .. tostring(b) .. ", obtenido " .. tostring(a)) end
local function near(a, b, msg, tol, piso)
  tol = tol or 1e-9
  check(type(a) == "number" and math.abs(a - b) <= tol * math.max(piso or 1e-12, math.abs(b)),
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
local CAT = env.require("core.catalogo")

local function key(k) mock.key(k) end
key("escape")

local abs, max, min, sqrt = math.abs, math.max, math.min, math.sqrt

-- ------------------------------------------------------------------ modelos
local EC, AC = 25e6, 0.3 * 0.6
local IC = 0.3 * 0.6 ^ 3 / 12
local CONC = { E = EC, A = AC, I = IC, tipo = "portico", mat = "Concreto 28", sec = "Rect 30x60 cm" }
local NU, KAPPA = 0.2, 5 / 6
local G = EC / (2 * (1 + NU))
local GAS = G * KAPPA * AC

local function nuevo_m(nodos, barras, extra, props, sin)
  local m = ED.nuevo()
  for _, n in ipairs(nodos) do ED.agregar_nodo(m, n[1], n[2]) end
  for _, q in ipairs(barras) do
    local e = ED.agregar_barra(m, q[1], q[2], props or CONC)
    for k, v in pairs(q) do if type(k) == "string" then m.barras[e][k] = v end end
  end
  if extra then extra(m) end
  if not sin then m.cortante = true end
  return m
end
local function w(m, e, q) assert(ED.agregar_carga_barra(m, e, { t = "w", a = 0, b = ED.longitud(m, e), w1 = q, w2 = q, dir = "GY" })) end
local function ap(m, i, t) ED.set_apoyo_tipo(m, i, t) end
local function carga(m, e, c) assert(ED.agregar_carga_barra(m, e, c)) end
local function resolver(m)
  ED.cambio()
  local res, err = S.resolver(ED.calculo(m))
  if not res then error("no resuelve: " .. err.msg, 2) end
  return res
end

-- ------------------------------------------------------- formas cerradas
print("-- formas cerradas")
local function cerradas(L, P, q)
  local EI = EC * IC
  local m = nuevo_m({ { 0, 0 }, { L, 0 } }, { { 1, 2 } }, function(mm)
    ap(mm, 1, "empotrado"); ED.set_carga_nodo(mm, 2, 0, -P, 0) end)
  local r = resolver(m)
  near(-r.d[2].uy, P * L ^ 3 / (3 * EI) + P * L / GAS, "voladizo L=" .. L)
  near(-r.d[2].rz, P * L ^ 2 / (2 * EI), "voladizo: giro de la seccion sin cortante")
  -- viga simple, en una barra (interior) y en dos (nodo central)
  m = nuevo_m({ { 0, 0 }, { L, 0 } }, { { 1, 2 } }, function(mm) ap(mm, 1, "articulado"); ap(mm, 2, "rodilloX"); w(mm, 1, -q) end)
  r = resolver(m)
  local ds = 5 * q * L ^ 4 / (384 * EI) + q * L ^ 2 / (8 * GAS)
  local _, _, _, _, v = E.eval(r, 1, L / 2)
  near(-v, ds, "simple L=" .. L)
  near(r.reac[1].ry, q * L / 2, "simple: reaccion")
  assert(ED.dividir_barra(m, 1, L / 2))
  r = resolver(m)
  near(-r.d[3].uy, ds, "simple dividida L=" .. L)
  -- biempotrada
  m = nuevo_m({ { 0, 0 }, { L, 0 } }, { { 1, 2 } }, function(mm) ap(mm, 1, "empotrado"); ap(mm, 2, "empotrado"); w(mm, 1, -q) end)
  r = resolver(m)
  near(r.reac[1].mz, q * L * L / 12, "biempotrada: M")
  local _, _, M2, _, v2 = E.eval(r, 1, L / 2)
  near(M2, q * L * L / 24, "biempotrada: M centro")
  near(-v2, q * L ^ 4 / (384 * EI) + q * L ^ 2 / (8 * GAS), "biempotrada: flecha")
  -- empotrada-articulada: R del apoyo simple = (3qL/8)(1 + 4s)/(1 + 3s), s = EI/(GAs L^2)
  local s = EI / (GAS * L * L)
  for _, rot in ipairs({ false, true }) do
    m = nuevo_m({ { 0, 0 }, { L, 0 } }, { { 1, 2, rot_j = rot } }, function(mm)
      ap(mm, 1, "empotrado"); ap(mm, 2, rot and "empotrado" or "rodilloX"); w(mm, 1, -q) end)
    r = resolver(m)
    local R = q * L * (L ^ 2 / (8 * EI) + 1 / (2 * GAS)) / (L ^ 2 / (3 * EI) + 1 / GAS)
    near(R, 3 * q * L / 8 * (1 + 4 * s) / (1 + 3 * s), "formula")
    near(r.reac[2].ry, R, "empotrada-articulada" .. (rot and " (rotula)" or ""))
    near(r.reac[1].mz, q * L * L / 2 - R * L, "empotrada-articulada: M")
  end
end
cerradas(5, 40, 12)
cerradas(1.2, 40, 12)

-- ------------------------------------------------- solucion independiente
-- Cadena de barras 1-2-...-n. Primaria: voladizo empotrado en el nodo 1; incognitas: las reacciones
-- de los demas apoyos (y el giro del nodo 1 si no esta empotrado). N, V, M salen de la estatica de
-- lo que queda mas alla de la seccion y las flexibilidades de integrales numericas.
local GX = { -0.906179845938664, -0.538469310105683, 0, 0.538469310105683, 0.906179845938664 }
local GW = { 0.236926885056189, 0.478628670499366, 0.568888888888889, 0.478628670499366, 0.236926885056189 }
local function gauss(a, b, fn)
  if b - a < 1e-12 then return end
  local m, r = (a + b) / 2, (b - a) / 2
  for k = 1, 5 do fn(m + r * GX[k], r * GW[k]) end
end

-- def = { pts = { {x,y}, ... }, sec = { {EI, EA, GAs}, ... } (por tramo), cargas = { {k, t, ...} },
--         nodales = { {i, fx, fy, mz} }, apoyos = { [i] = {ux, uy, rz} } }
-- Las cargas van en x medido desde el nodo k hacia k+1; GX/GY en ejes globales.
local function independiente(def)
  local pts, n = def.pts, #def.pts
  local seg, s0 = {}, 0
  for k = 1, n - 1 do
    local dx, dy = pts[k + 1][1] - pts[k][1], pts[k + 1][2] - pts[k][2]
    local L = sqrt(dx * dx + dy * dy)
    seg[k] = { L = L, c = dx / L, s = dy / L, s0 = s0, x = pts[k][1], y = pts[k][2] }
    s0 = s0 + L
  end
  -- acciones puntuales {s, x, y, fx, fy, m} y repartidas {k, a, b, q(x) -> fx, fy, m}
  local function punto(k, x, fx, fy, m)
    local g = seg[k]
    return { s = g.s0 + x, x = g.x + g.c * x, y = g.y + g.s * x, fx = fx, fy = fy, m = m or 0 }
  end
  local puntuales, repartidas, termicas = {}, {}, {}
  local function dir_de(g, d)
    if d == "GX" then return 1, 0 elseif d == "L" then return -g.s, g.c elseif d == "LX" then return g.c, g.s end
    return 0, 1
  end
  for _, q in ipairs(def.cargas or {}) do
    local k, g = q.k, seg[q.k]
    if q.t == "P" then
      local gx, gy = dir_de(g, q.dir)
      puntuales[#puntuales + 1] = punto(k, q.a, q.p * gx, q.p * gy)
    elseif q.t == "Pi" then
      puntuales[#puntuales + 1] = punto(k, q.a, q.p * math.cos(math.rad(q.ang)), q.p * math.sin(math.rad(q.ang)))
    elseif q.t == "M" then
      puntuales[#puntuales + 1] = punto(k, q.a, 0, 0, q.m)
    elseif q.t == "w" or q.t == "wp" then
      local gx, gy, f
      if q.t == "w" then gx, gy = dir_de(g, q.dir); f = 1
      elseif q.proy == "H" then gx, gy, f = 0, 1, abs(g.c)
      else gx, gy, f = 1, 0, abs(g.s) end
      repartidas[#repartidas + 1] = { k = k, a = q.a, b = q.b, q = function(x)
        local v = f * (q.w1 + (q.w2 - q.w1) * (x - q.a) / (q.b - q.a))
        return v * gx, v * gy, 0
      end }
    elseif q.t == "m" then
      repartidas[#repartidas + 1] = { k = k, a = q.a, b = q.b, q = function() return 0, 0, q.m end }
    elseif q.t == "T" then
      termicas[#termicas + 1] = { k = k, eps = 1.2e-5 * (q.du or 0), kap = -1.2e-5 * (q.dg or 0) / (q.h or 1) }
    elseif q.t == "err" then
      termicas[#termicas + 1] = { k = k, eps = q.d / g.L, kap = 0 }
    end
  end
  for _, q in ipairs(def.nodales or {}) do
    local i = q[1]
    local k, x = i, 0
    if i == n then k, x = n - 1, seg[n - 1].L end
    puntuales[#puntuales + 1] = punto(k, x, q[2], q[3], q[4])
  end

  -- N, V, M en la seccion (tramo k, x) de un sistema de acciones
  local function esfuerzos(sis, k, x)
    local g = seg[k]
    local s, px, py = g.s0 + x, g.x + g.c * x, g.y + g.s * x
    local fx, fy, mo = 0, 0, 0
    for _, p in ipairs(sis.p) do
      if p.s > s + 1e-10 then
        fx, fy = fx + p.fx, fy + p.fy
        mo = mo + (p.x - px) * p.fy - (p.y - py) * p.fx + p.m
      end
    end
    for _, r in ipairs(sis.r) do
      local h = seg[r.k]
      if r.k >= k then
        gauss(r.k == k and max(r.a, x) or r.a, r.b, function(u, wt)
          local qx, qy, qm = r.q(u)
          local X, Y = h.x + h.c * u, h.y + h.s * u
          fx, fy = fx + wt * qx, fy + wt * qy
          mo = mo + wt * ((X - px) * qy - (Y - py) * qx + qm)
        end)
      end
    end
    return fx * g.c + fy * g.s, -(-fx * g.s + fy * g.c), mo
  end
  -- cortes por tramo donde los esfuerzos cambian de ley
  local function cortes(k)
    local t = { 0, seg[k].L }
    for _, q in ipairs(def.cargas or {}) do
      if q.k == k and q.a then t[#t + 1] = q.a end
      if q.k == k and q.b then t[#t + 1] = q.b end
    end
    table.sort(t)
    return t
  end
  local function trabajo(virt, real, con_termica)
    local tot = 0
    for k = 1, n - 1 do
      local c, sc = cortes(k), def.sec[k]
      for i = 1, #c - 1 do
        gauss(c[i], c[i + 1], function(x, wt)
          local a, b, d = esfuerzos(virt, k, x)
          local e, f, h = esfuerzos(real, k, x)
          tot = tot + wt * (d * h / sc[1] + a * e / sc[2] + b * f / sc[3])
          if con_termica then
            for _, t in ipairs(termicas) do
              if t.k == k then tot = tot + wt * (a * t.eps + d * t.kap) end
            end
          end
        end)
      end
    end
    return tot
  end
  local function unit(i, d)
    local k, x = i, 0
    if i == n then k, x = n - 1, seg[n - 1].L end
    return { p = { punto(k, x, d == 1 and 1 or 0, d == 2 and 1 or 0, d == 3 and 1 or 0) }, r = {} }
  end
  local carga0 = { p = puntuales, r = repartidas }
  local X = {}
  for i = 2, n do
    local a = def.apoyos[i]
    if a then
      for d = 1, 3 do if a[d] then X[#X + 1] = { i = i, d = d, sis = unit(i, d) } end end
    end
  end
  local libre = not def.apoyos[1][3]
  local nx = #X + (libre and 1 or 0)
  local A, b = {}, {}
  -- desplazamiento en el nodo i (gdl d) por giro 1 del nodo 1
  local function rigido(i, d)
    if d == 3 then return 1 end
    if d == 1 then return -(pts[i][2] - pts[1][2]) end
    return pts[i][1] - pts[1][1]
  end
  -- momento de reaccion del empotramiento ficticio
  local function M1(sis) local _, _, m = esfuerzos(sis, 1, 0)
    for _, p in ipairs(sis.p) do
      if p.s <= 1e-10 then m = m + p.m end
    end
    return m
  end
  for r = 1, #X do
    A[r] = {}
    for c = 1, #X do A[r][c] = trabajo(X[r].sis, X[c].sis) end
    if libre then A[r][nx] = rigido(X[r].i, X[r].d) end
    b[r] = -trabajo(X[r].sis, carga0, true)
  end
  if libre then
    A[nx] = {}
    for c = 1, #X do A[nx][c] = M1(X[c].sis) end
    A[nx][nx] = 0
    b[nx] = -M1(carga0)
  end
  for c = 1, nx do
    local p = c
    for r = c + 1, nx do if abs(A[r][c]) > abs(A[p][c]) then p = r end end
    A[c], A[p], b[c], b[p] = A[p], A[c], b[p], b[c]
    for r = c + 1, nx do
      local f = A[r][c] / A[c][c]
      for j = c, nx do A[r][j] = A[r][j] - f * A[c][j] end
      b[r] = b[r] - f * b[c]
    end
  end
  local sol = {}
  for r = nx, 1, -1 do
    local v = b[r]
    for j = r + 1, nx do v = v - A[r][j] * sol[j] end
    sol[r] = v / A[r][r]
  end
  -- acciones totales y desplazamientos
  local total = { p = {}, r = repartidas }
  for _, p in ipairs(puntuales) do total.p[#total.p + 1] = p end
  local reac = {}
  for r, x in ipairs(X) do
    local u = x.sis.p[1]
    total.p[#total.p + 1] = { s = u.s, x = u.x, y = u.y, fx = u.fx * sol[r], fy = u.fy * sol[r], m = u.m * sol[r] }
    reac[x.i] = reac[x.i] or { 0, 0, 0 }
    reac[x.i][x.d] = sol[r]
  end
  local th1 = libre and sol[nx] or 0
  local function desp(i, d) return trabajo(unit(i, d), total, true) + th1 * rigido(i, d) end
  return { reac = reac, desp = desp, esf = function(k, x) return esfuerzos(total, k, x) end, seg = seg }
end

-- modelo de la app a partir de la misma definicion; rev[k] = barra k dibujada al reves
local APOYO = { empotrado = { true, true, true }, articulado = { true, true, false }, rodilloX = { false, true, false } }
local function armar(def, rev, sin)
  rev = rev or {}
  local barras, ap_t = {}, {}
  for k = 1, #def.pts - 1 do barras[k] = rev[k] and { k + 1, k } or { k, k + 1 } end
  local m = nuevo_m(def.pts, barras, function(mm)
    for i, t in pairs(def.tipos) do ap(mm, i, t) end
    for _, q in ipairs(def.nodales or {}) do ED.set_carga_nodo(mm, q[1], q[2], q[3], q[4]) end
    for _, q in ipairs(def.cargas or {}) do
      local c = {}
      for k, v in pairs(q) do if k ~= "k" then c[k] = v end end
      if rev[q.k] then
        local L = ED.longitud(mm, q.k)
        if c.t == "w" or c.t == "wp" then c.a, c.b, c.w1, c.w2 = L - q.b, L - q.a, q.w2, q.w1
        elseif c.t == "m" then c.a, c.b = L - q.b, L - q.a
        elseif c.a then c.a = L - q.a end
        -- los ejes locales giran 180: cambian de signo L, LX y el gradiente
        if c.dir == "L" or c.dir == "LX" then
          if c.p then c.p = -c.p end
          if c.w1 then c.w1, c.w2 = -c.w1, -c.w2 end
        end
        if c.t == "T" then c.dg = -(c.dg or 0) end
      end
      carga(mm, q.k, c)
    end
  end, nil, sin)
  return m
end

local function comparar(nom, def, rev)
  def.apoyos, def.sec = {}, def.sec or {}
  for i, t in pairs(def.tipos) do def.apoyos[i] = APOYO[t] end
  for k = 1, #def.pts - 1 do def.sec[k] = def.sec[k] or { EC * IC, EC * AC, GAS } end
  local x = independiente(def)
  local m = armar(def, rev)
  local r = resolver(m)
  local esc, dmax = 1, 0
  for _, q in pairs(x.reac) do esc = max(esc, abs(q[1]), abs(q[2]), abs(q[3])) end
  for i = 1, #def.pts do dmax = max(dmax, abs(r.d[i].ux), abs(r.d[i].uy)) end
  for i, q in pairs(x.reac) do
    local a = def.apoyos[i]
    for d, c in ipairs({ "rx", "ry", "mz" }) do
      if a[d] then near(r.reac[i][c], q[d], nom .. " reaccion " .. c .. i, 1e-7, esc) end
    end
  end
  for i = 2, #def.pts do
    local a = def.apoyos[i] or {}
    for d, c in ipairs({ "ux", "uy", "rz" }) do
      if not a[d] and r.d[i][c] then near(r.d[i][c], x.desp(i, d), nom .. " desplazamiento " .. c .. i, 1e-7, max(dmax, 1e-6)) end
    end
  end
  -- diagramas dentro de las barras
  for k = 1, #def.pts - 1 do
    local L = x.seg[k].L
    for _, f in ipairs({ 0.13, 0.5, 0.87 }) do
      local N, Vx, M = x.esf(k, f * L)
      local n2, v2, m2 = E.eval(r, k, rev and rev[k] and (1 - f) * L or f * L)
      local sg = (rev and rev[k]) and -1 or 1
      near(n2, N, nom .. " N" .. k, 1e-6, esc)
      near(v2, Vx, nom .. " V" .. k, 1e-6, esc)
      near(m2 * sg, M, nom .. " M" .. k, 1e-6, esc * 3)
    end
  end
  check(r.equilibrio.rel < 1e-9, nom .. ": equilibrio " .. tostring(r.equilibrio.rel))
  for e = 1, #m.barras do
    local vf = r.barras[e].verif
    check(vf.v < 1e-9 + 1e-7 * dmax and vf.th < 1e-7 and vf.u < 1e-9 + 1e-7 * dmax, nom .. ": continuidad B" .. e)
  end
  -- subdividir no cambia nada
  local m2 = ED.copiar(m)
  local ne = #m2.barras
  for e = 1, ne do assert(ED.dividir_barra(m2, e, 0.37 * ED.longitud(m2, e))) end
  local r2 = resolver(m2)
  for i = 1, #def.pts do
    near(r2.d[i].ux, r.d[i].ux, nom .. " dividida ux" .. i, 1e-7, max(dmax, 1e-6))
    near(r2.d[i].uy, r.d[i].uy, nom .. " dividida uy" .. i, 1e-7, max(dmax, 1e-6))
  end
  for i, q in pairs(r.reac) do near(r2.reac[i].mz, q.mz, nom .. " dividida mz" .. i, 1e-7, esc) end
  return r
end

print("-- contra el metodo de las fuerzas independiente")
do
  -- todas las cargas sobre una barra inclinada
  local todas = {
    { t = "P", a = 0.7, p = -20, dir = "GY" }, { t = "P", a = 1.9, p = 8, dir = "GX" },
    { t = "P", a = 1.1, p = -6, dir = "L" }, { t = "P", a = 2.0, p = 5, dir = "LX" },
    { t = "Pi", a = 1.3, p = 9, ang = -70 }, { t = "M", a = 0.9, m = 14 }, { t = "m", a = 0.4, b = 2.1, m = -7 },
    { t = "w", a = 0.3, b = 2.2, w1 = -5, w2 = -18, dir = "GY" }, { t = "w", a = 0, b = 2.5, w1 = 3, w2 = 3, dir = "L" },
    { t = "wp", a = 0, b = 2.5, w1 = -4, w2 = -4, proy = "H" }, { t = "wp", a = 0.5, b = 2, w1 = 2, w2 = 6, proy = "V" },
    { t = "T", du = 25, dg = 18, h = 0.6 }, { t = "err", d = 0.001 },
  }
  local tipos = { "empotrado", "articulado", "rodilloX" }
  for n, c in ipairs(todas) do
    local q = {}
    for k, v in pairs(c) do q[k] = v end
    q.k = 1
    for _, par in ipairs({ { tipos[1], tipos[1] }, { tipos[1], tipos[3] }, { tipos[2], tipos[2] } }) do
      local nom = "carga " .. n .. " " .. c.t .. " " .. par[1] .. "/" .. par[2]
      for _, rev in ipairs({ {}, { true } }) do
        comparar(nom .. (rev[1] and " al reves" or ""),
          { pts = { { 0, 0 }, { 2, 1.5 } }, tipos = { par[1], par[2] }, cargas = { q } }, rev)
      end
    end
  end
  -- viga de dos tramos
  local viga = { pts = { { 0, 0 }, { 2.5, 0 }, { 4.5, 0 } }, tipos = { "articulado", "rodilloX", "rodilloX" },
    cargas = { { k = 1, t = "w", a = 0, b = 2.5, w1 = -30, w2 = -30, dir = "GY" },
      { k = 2, t = "P", a = 0.6, p = -45, dir = "GY" }, { k = 2, t = "M", a = 1.4, m = 12 } } }
  local r = comparar("dos tramos", viga)
  comparar("dos tramos al reves", viga, { false, true })
  -- portico con una columna inclinada
  local port = { pts = { { 0, 0 }, { 0.5, 2 }, { 3.5, 2 }, { 3.5, 0 } }, tipos = { "empotrado", [4] = "empotrado" },
    nodales = { { 2, 30, -10, 0 }, { 3, 0, -20, 15 } },
    cargas = { { k = 2, t = "w", a = 0, b = 3, w1 = -25, w2 = -25, dir = "GY" },
      { k = 1, t = "P", a = 1, p = -12, dir = "L" }, { k = 3, t = "T", du = 15, dg = -10, h = 0.6 } } }
  comparar("portico", port)
  comparar("portico al reves", port, { true, false, true })
  port.tipos = { "articulado", [4] = "articulado" }
  comparar("portico articulado", port, { false, true })
end

-- ------------------------------------------- apagada, esbeltas y cortas
print("-- opcion apagada, esbeltas y cortas")
do
  local function portico(Lx, h, sin)
    return nuevo_m({ { 0, 0 }, { 0, h }, { Lx, h }, { Lx, 0 } }, { { 1, 2 }, { 2, 3 }, { 3, 4 } }, function(mm)
      ap(mm, 1, "empotrado"); ap(mm, 4, "articulado"); w(mm, 2, -20); ED.set_carga_nodo(mm, 2, 15, 0, 0)
    end, nil, sin)
  end
  local off = portico(6, 4, true)
  check(ED.calculo(off) == off, "apagada: el modelo de calculo es el mismo")
  local a = resolver(off)
  local on = portico(6, 4, true); ED.set_cortante(on, true); ED.set_cortante(on, false)
  eq(on.cortante, nil, "encender y apagar")
  local b = resolver(on)
  for i = 1, 4 do eq(b.d[i].ux, a.d[i].ux, "apagada ux"); eq(b.d[i].uy, a.d[i].uy, "apagada uy") end
  local function dif(Lx, h)
    local x, y = resolver(portico(Lx, h, true)), resolver(portico(Lx, h))
    return abs(y.d[2].ux / x.d[2].ux - 1)
  end
  check(dif(60, 40) < 2e-3, "esbelta casi igual " .. dif(60, 40))
  check(dif(1.5, 1) > 0.15, "corta distinta " .. dif(1.5, 1))
  local function flecha(L, sin)
    local m = nuevo_m({ { 0, 0 }, { L, 0 } }, { { 1, 2 } }, function(mm)
      ap(mm, 1, "empotrado"); ED.set_carga_nodo(mm, 2, 0, -10, 0) end, nil, sin)
    return resolver(m).d[2].uy
  end
  -- relacion teorica: 3EI/(GAs L^2)
  near(flecha(30) / flecha(30, true) - 1, 3 * EC * IC / (GAS * 900), "esbelta", 1e-6)
  near(flecha(0.6) / flecha(0.6, true) - 1, 3 * EC * IC / (GAS * 0.36), "corta", 1e-9)
  -- cercha, resorte y rigida: sin cortante
  local m = nuevo_m({ { 0, 0 }, { 3, 0 }, { 3, 2 } }, { { 1, 2, tipo = "cercha" }, { 2, 3, tipo = "rigida" },
    { 1, 3, tipo = "resorte", k = 500 } }, function(mm) ap(mm, 1, "empotrado"); ap(mm, 2, "articulado") end)
  local mc = ED.calculo(m)
  for e = 1, 3 do eq(mc.barras[e].GAs, nil, "sin cortante en la barra " .. e) end
  -- EI relativo
  m = nuevo_m({ { 0, 0 }, { 6, 0 } }, { { 1, 2, rel = true, EI = 1 } }, function(mm) ap(mm, 1, "empotrado"); w(mm, 1, -5) end)
  mc = ED.calculo(m)
  check(mc.sin_V and not mc.hay_V and not mc.barras[1].GAs, "EI relativo: sin cortante y se avisa")
  near(-resolver(m).d[2].uy, 5 * 6 ^ 4 / 8, "EI relativo igual que antes", 1e-6)
end

-- ----------------------------------------------- kappa, nu, G y seccion variable
print("-- datos de cortante y seccion variable")
do
  local function cor(t) t.E = t.E or 200e6; return CAT.cortante_de(t) end
  near(cor({}).k, 5 / 6, "kappa por omision"); near(cor({}).G, 200e6 / 2.6, "G acero")
  near(cor({ mat = "Concreto 21", E = 2e7 }).G, 2e7 / 2.4, "G concreto")
  near(cor({ mat = "Aluminio" }).nu, 0.33, "nu aluminio")
  near(cor({ mat = "Madera", E = 11e6 }).G, 11e6 / 16, "G madera")
  near(cor({ nu = 0.25 }).G, 200e6 / 2.5, "nu escrito"); near(cor({ G = 5e6 }).G, 5e6, "G escrito")
  near(cor({ kappa = 0.4, ks = 0.5 }).k, 0.4, "kappa escrito"); near(cor({ ks = 0.5 }).k, 0.5, "kappa de la seccion")
  near(cor({ sec = "Circ 30 cm" }).k, 0.9, "circular")
  near(cor({ sec = "Tubo 20x0.8 cm" }).k, 0.5, "tubo")
  local p = CAT.generar("i", { h = 0.3, bf = 0.15, tf = 0.012, tw = 0.008 })
  near(cor({ sec = "I 30x15x1.2x0.8 cm" }).k, 0.008 * 0.3 / p.A, "perfil I: alma/A")
  near(cor({ sec = "I 300x150x12x8 mm" }).k, 0.008 * 0.3 / p.A, "perfil I en mm")
  local p2 = CAT.generar("tubor", { b = 0.15, h = 0.25, t = 0.008 })
  near(cor({ sec = "Caja 15x25x0.8 cm" }).k, 2 * 0.008 * 0.25 / p2.A, "caja")
  -- seccion variable: cada tramo con su kappa y su As, contra la solucion independiente
  local m = nuevo_m({ { 0, 0 }, { 3, 0 } }, { { 1, 2 } }, function(mm) ap(mm, 1, "empotrado"); ap(mm, 2, "rodilloX"); w(mm, 1, -40) end,
    { E = 200e6, A = 0.01, I = 1e-4, tipo = "portico", mat = "Acero" })
  assert(ED.seccion_variable(m, 1, { sec = "i", dims = { bf = 0.15, tf = 0.012, tw = 0.008 }, hi = 0.6, hj = 0.3,
    forma = "lineal", modo = "todo", n = 4 }))
  local mc = ED.calculo(m)
  local def = { pts = { { 0, 0 } }, sec = {}, tipos = {}, cargas = {} }
  local x = 0
  for k = 1, 4 do
    local e, orden = nil, nil
    for i, b in ipairs(m.barras) do if b.sec:find("^" .. k .. "/4") then e = i end end
    local b = m.barras[e]
    local s = CAT.generar("i", { h = b.h, bf = 0.15, tf = 0.012, tw = 0.008 })
    near(b.ks, 0.008 * b.h / s.A, "kappa del tramo " .. k)
    near(mc.barras[e].GAs, 200e6 / 2.6 * b.ks * b.A, "GAs del tramo " .. k)
    local L = ED.longitud(m, e)
    x = x + L
    def.pts[k + 1] = { x, 0 }
    def.sec[k] = { 200e6 * b.I, 200e6 * b.A, mc.barras[e].GAs }
    def.cargas[k] = { k = k, t = "w", a = 0, b = L, w1 = -40, w2 = -40, dir = "GY" }
  end
  def.apoyos = { APOYO.empotrado, [5] = APOYO.rodilloX }
  local ind = independiente(def)
  local r = resolver(m)
  near(r.reac[2].ry, ind.reac[5][2], "seccion variable: reaccion", 1e-7)
  local _, _, M0 = ind.esf(1, 0)
  near(r.reac[1].mz, -M0, "seccion variable: M", 1e-7)
end

-- ------------------------------------------------------------------ metodos
print("-- memoria: los 27 metodos con cortante")
eq(#Mem.METODOS, 27, "26 metodos y el extra")
local INCLUYE = { rigidez = 1, fuerzas = 1, virtual = 1, castigliano = 1, castdef = 1, energia = 1, influencia = 1,
  holgura = 1, seccion = 1, cortante = 1, estab = 1 }
local NULO = { nudoscer = 1, ritter = 1, henneberg = 1 }
local aplicados = {}
local function textos(doc)
  local t = {}
  for _, cap in ipairs(doc.caps) do
    t[#t + 1] = "# " .. cap.titulo
    for _, q in ipairs(cap.bloques()) do
      if q.s then t[#t + 1] = q.s end
      for _, f in ipairs(q.filas or {}) do t[#t + 1] = table.concat(f, "|") end
    end
  end
  return t
end
local function cargar_modelo(m)
  ED.hacer(function() ED.m = m; return true end)
  ED.reiniciar_historial()
  Res.limpiar(); Mem.reiniciar()
  local ok, msg = Res.resolver(S, ED.m)
  return ok, msg
end
local function probar(nombre, m)
  local off = ED.copiar(m); off.cortante = nil
  -- textos sin cortante, para comparar los metodos que no lo incluyen
  local base = {}
  check(cargar_modelo(off), nombre .. " apagada resuelve")
  for i, ent in ipairs(Mem.METODOS) do
    Mem.elegir_metodo(i); base[i] = textos(Mem.documento())
  end
  local ok, msg = cargar_modelo(m)
  check(ok, nombre .. ": resuelve (" .. tostring(msg) .. ")")
  local hay = ED.calculo(ED.m).hay_V
  local t = {}
  for i, ent in ipairs(Mem.METODOS) do
    local id = ent:match("[^.]+$")
    local met = env.require(ent)
    Mem.elegir_metodo(i)
    local doc = Mem.documento()
    check(doc and #doc.caps > 0, nombre .. " " .. id .. ": documento")
    local aplica = true
    for k, cap in ipairs(doc.caps) do
      local okB, B = pcall(cap.bloques)
      check(okB, nombre .. " " .. id .. " cap " .. k .. ": " .. tostring(B))
      if okB then
        for _, q in ipairs(B) do
          check(not (q.s and q.s:find("NO coincide", 1, true)), nombre .. " " .. id .. ": " .. tostring(q.s))
          check(q.t ~= "mal" or id == "holgura" or id == "estab",
            nombre .. " " .. id .. " cap '" .. cap.titulo .. "': " .. tostring(q.s))
          if q.s and (q.s:find("Error al", 1, true) or q.s:find("No se pudo generar", 1, true)) then
            check(false, nombre .. " " .. id .. ": " .. q.s)
          end
        end
      end
    end
    aplica = #doc.caps > 1
    if aplica then
      t[#t + 1] = id
      aplicados[id] = true
      if hay then
        local x = textos(doc)
        local nota = INCLUYE[id] and "Con cortante (Timoshenko)." or NULO[id] and "El cortante no cambia este método."
          or "Este método no incluye cortante: va sin él."
        eq(x[2], nota, nombre .. " " .. id .. ": indicio")
        if not INCLUYE[id] and not NULO[id] then
          table.remove(x, 2)
          eq(table.concat(x, "\n"), table.concat(base[i], "\n"), nombre .. " " .. id .. ": igual que sin cortante")
        end
      end
    end
    -- opciones de terminos (Solo M, sin V): sin errores ni "mal"
    if aplica and (id == "fuerzas" or id == "castigliano" or id == "virtual" or id == "castdef") then
      for _, k in ipairs(hay and { 2, 3 } or { 2 }) do
        local mc = ED.calculo(ED.m)
        local d2 = met.generar(mc, Res.res.full or Res.res, { F = 1, uF = "kN", uM = "kN·m", E = 1e-6, uE = "GPa",
          A = 1e4, uA = "cm²", I = 1e8, uI = "cm4", D = 1000, uD = "mm" }, { terminos = { k } })
        local sin_solo_m = false -- aviso previo de la app: con "Solo M" la matriz es singular
        for _, cap in ipairs(d2.caps) do
          for _, q in ipairs(cap.bloques()) do
            local singular = k == 2 and q.s and q.s:find("matriz δ es singular", 1, true)
            if singular then sin_solo_m = true end
            check(q.t ~= "mal" or singular, nombre .. " " .. id .. " terminos " .. k .. ": " .. tostring(q.s))
          end
        end
        local op = met.opciones(mc, Res.res.full or Res.res, { terminos = { k } })
        local ult = op[#op]
        eq(#ult.items, hay and 3 or 2, id .. ": items de terminos")
        if hay then eq(ult.sel[1], sin_solo_m and 1 or k, id .. ": terminos elegidos") end
      end
    end
  end
  print("   " .. nombre .. ": " .. table.concat(t, " "))
end
local function marco(nx, ny)
  return nuevo_m({ { 0, 0 }, { 0, 2 }, { 3, 2 }, { 3, 0 } }, { { 1, 2 }, { 2, 3 }, { 3, 4 } }, function(mm)
    ap(mm, 1, "empotrado"); ap(mm, 4, "empotrado"); ED.set_carga_nodo(mm, 2, 30, 0, 0); w(mm, 2, -25)
  end)
end
probar("portico", marco())
probar("viga continua", nuevo_m({ { 0, 0 }, { 2, 0 }, { 5, 0 } }, { { 1, 2 }, { 2, 3 } }, function(mm)
  ap(mm, 1, "empotrado"); ap(mm, 2, "rodilloX"); ap(mm, 3, "rodilloX"); w(mm, 1, -30)
  carga(mm, 2, { t = "P", a = 1, p = -40, dir = "GY" }) end))
probar("isostatica", nuevo_m({ { 0, 0 }, { 2, 0 }, { 3, 0 } }, { { 1, 2 }, { 2, 3 } }, function(mm)
  ap(mm, 1, "articulado"); ap(mm, 2, "rodilloX"); w(mm, 1, -30); ED.set_carga_nodo(mm, 3, 0, -20, 0) end))
probar("resorte y asentamiento", nuevo_m({ { 0, 0 }, { 2, 0 }, { 4, 0 } }, { { 1, 2 }, { 2, 3, rot_i = true } }, function(mm)
  ap(mm, 1, "empotrado"); ED.set_resorte(mm, 2, 0, 5000, 0); ap(mm, 3, "empotrado")
  ED.set_asentamiento(mm, 3, 0, -0.002, 0); w(mm, 1, -30)
  carga(mm, 2, { t = "T", du = 10, dg = 20, h = 0.6 }); carga(mm, 2, { t = "M", a = 0.8, m = 20 }) end))
probar("cercha", nuevo_m({ { 0, 0 }, { 4, 0 }, { 2, 2 } }, { { 1, 2 }, { 2, 3 }, { 1, 3 } }, function(mm)
  ap(mm, 1, "articulado"); ap(mm, 2, "rodilloX"); ED.set_carga_nodo(mm, 3, 10, -20, 0)
  ED.convertir_todo(mm, "cercha") end))
do
  local T = env.require("core.plantillas")
  local m = T.generar("portico", { vanos = "4, 4", pisos = "3, 3", base = 1, w = 20 }, CONC)
  if m then
    for i, n in ipairs(m.nodos) do if n.x == 0 and n.y > 0 then ED.set_carga_nodo(m, i, 25, 0, 0) end end
    m.cortante = true
    probar("dos pisos", m)
    for i, n in ipairs(m.nodos) do n.carga = nil end
    probar("dos pisos, solo vertical", m)
  end
end
do
  local faltan = {}
  for _, ent in ipairs(Mem.METODOS) do
    local id = ent:match("[^.]+$")
    if not aplicados[id] then faltan[#faltan + 1] = id end
  end
  print("   sin aplicar en ningun modelo: " .. table.concat(faltan, " "))
  for _, id in ipairs({ "rigidez", "fuerzas", "virtual", "castigliano", "castdef", "energia", "pendiente", "cross",
    "tresmom", "dobleint", "conjugada", "influencia", "holgura", "seccion", "cortante" }) do
    check(aplicados[id], id .. " no se probo")
  end
end

-- ------------------------------------------- guardar, deshacer, biblioteca
print("-- guardar, deshacer y biblioteca")
do
  local m = marco(); m.cortante = nil
  m.barras[2].kappa, m.barras[2].nu, m.barras[3].G = 0.7, 0.25, 9e6
  cargar_modelo(m)
  H.salir_resultados()
  local u0 = resolver(ED.m).d[2].ux
  H.set_cortante(true)
  eq(ED.m.cortante, true, "encendida"); eq(ED.n_undo(), 1, "una accion")
  local u1 = resolver(ED.m).d[2].ux
  check(u1 > u0 * 1.02, "cambia el resultado")
  ED.deshacer(); eq(ED.m.cortante, nil, "deshacer"); ED.rehacer(); eq(ED.m.cortante, true, "rehacer")
  check(ED.guardar_como("cortante"), "guardar")
  H.set_cortante(false)
  check(ED.abrir("cortante"), "abrir")
  eq(ED.m.cortante, true, "biblioteca: opcion"); eq(ED.m.barras[2].kappa, 0.7, "kappa"); eq(ED.m.barras[2].nu, 0.25, "nu")
  eq(ED.m.barras[3].G, 9e6, "G")
  local sv = mock.save(); H.nuevo(); eq(ED.m.cortante, nil, "modelo nuevo apagada"); mock.restore(sv)
  eq(ED.m.cortante, true, "documento")
  near(resolver(ED.m).d[2].ux, u1, "documento: mismo resultado")
end

-- ----------------------------------------------------------------- interfaz
print("-- interfaz")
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
  dentro(name)
  nfoto = nfoto + 1
  local n = string.format("cor_%02d_%s", nfoto, name)
  mock.paint()
  mock.dump_ops("build/png/" .. n .. ".json")
  mock.render_png(n)
end
while D.activo() do key("escape") end
U.set("kN-m")
do
  local m = marco(); m.cortante = nil
  H.salir_resultados(); Res.limpiar(); Mem.reiniciar()
  ED.hacer(function() ED.m = m; return true end)
  ED.reiniciar_historial()
  V.encuadrar(ED.m)
  H.menu_cortante(); check(D.activo() and shown("[x] Sin"), "menu con marca"); foto("menu_apagada"); key("2")
  eq(ED.m.cortante, true, "menu enciende")
  H.menu_cortante(); check(shown("[x] Con"), "marca en Con"); foto("menu_encendida"); key("escape")
  H.sel = { t = "barra", i = 2 }; H.set_tool("sel"); H.sel = { t = "barra", i = 2 }; H.editar()
  local d = D.activo()
  local ids = {}
  for i, f in ipairs(d.campos) do ids[f.id] = i end
  check(ids.kc and ids.nu and ids.G, "campos de cortante")
  d.idx = ids.G; D.asegurar_visible(d)
  check(shown("κ cortante (0=0.833)") and shown("ν Poisson (0=0.2)"), "valores automaticos a la vista")
  foto("dialogo_barra")
  d.idx = ids.kc; d.campos[ids.kc].fresh = true; D.asegurar_visible(d)
  for c in ("0.7"):gmatch(".") do key(c) end
  key("enter")
  eq(ED.m.barras[2].kappa, 0.7, "kappa del dialogo"); eq(ED.m.barras[2].nu, nil, "nu automatico")
  H.editar(); d = D.activo()
  for i, f in ipairs(d.campos) do if f.id == "kc" then d.idx = i; f.fresh = true end end
  for c in ("3"):gmatch(".") do key(c) end
  key("enter"); check(D.activo(), "kappa > 1 no se acepta"); D.asegurar_visible(D.activo()); foto("dialogo_error"); key("escape")
  H.set_cortante(false); H.sel = { t = "barra", i = 2 }; H.editar()
  local hay = false
  for _, f in ipairs(D.activo().campos) do if f.id == "kc" then hay = true end end
  check(not hay, "apagada: sin campos"); key("escape")
  H.set_cortante(true)
  H.resolver(); check(Res.res and Res.res.timo, "resuelve con marca")
  H.msg = nil
  key("r"); check(shown("Timoshenko"), "reacciones: indicio"); foto("reacciones")
  key("m"); check(shown("Timoshenko"), "M: indicio"); foto("diagrama_m")
  key("d"); foto("deformada")
  key("t"); check(shown("Timoshenko"), "tabla: indicio"); foto("tabla")
  key("e"); foto("ecuaciones")
  key("3")
  local function cap(id, titulo, nombre, abajo)
    Mem.fijar_metodo(id)
    local doc = Mem.documento()
    for k, c in ipairs(doc.caps) do if c.titulo == titulo then Mem.ir_cap(k) end end
    eq(select(3, Mem.capitulo()), titulo, id .. " capitulo")
    mock.paint()
    for _ = 1, abajo or 0 do key("down") end
    foto(nombre)
  end
  cap("rigidez", "Datos", "rig_datos", 14)
  cap("rigidez", "Barra 2 (2-3)", "rig_barra")
  cap("rigidez", "Barra 2 (2-3)", "rig_empotramiento", 22)
  cap("fuerzas", "Flexibilidades", "fuerzas_flex")
  cap("castigliano", "Energía total", "cast_total")
  cap("virtual", "Integrales", "virtual_int", 14)
  cap("energia", "Resumen", "energia_resumen")
  cap("castdef", "Integración con Q = 0", "castdef", 12)
  cap("cross", "Datos", "cross_aviso")
  Mem.fijar_metodo("fuerzas"); Mem.menu_opciones(); key("2"); foto("fuerzas_terminos"); key("escape")
  H.salir_resultados()
  ED.hacer(function(mm) mm.barras[1].rel, mm.barras[1].EI = true, 1; mm.barras[2].rel, mm.barras[2].EI = true, 1
    mm.barras[3].rel, mm.barras[3].EI = true, 1; return true end)
  H.set_cortante(false); H.set_cortante(true); check(shown("EI relativo"), "aviso EI relativo"); foto("ei_relativo")
end
H.ayuda()
local hay = false
for _, l in ipairs(D.activo().lineas) do if l:find("CORTANTE", 1, true) then hay = true end end
check(hay, "ayuda")
key("escape")

print(("== test_timoshenko: %d comprobaciones, %d fallo(s)"):format(checks, fails))
os.exit(fails == 0 and 0 or 1)
