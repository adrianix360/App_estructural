-- tests/test_cortante.lua: condicion de cortante de piso (metodos/cortante.lua, docs/memoria.md §27).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_cortante.lua
local S = require("core.solver")
local E = require("core.esfuerzos")
local Elem = require("core.elemento")
local R = require("metodos.cortante")
local CN = require("casos_nudos")
local CP = require("casos_portico")
local CC = require("casos_cercha")
local abs, max, min = math.abs, math.max, math.min
local total, fallos = 0, 0
local function cierto(nombre, cond, detalle)
  total = total + 1
  if not cond then
    fallos = fallos + 1
    if fallos <= 60 then print("  FALLA " .. nombre .. (detalle and (" (" .. tostring(detalle) .. ")") or "")) end
  end
end
local function igual(nombre, v, e) cierto(nombre, v == e, "obtenido " .. tostring(v) .. " esperado " .. tostring(e)) end
local function cerca(nombre, v, e, tol, esc)
  cierto(nombre, type(v) == "number" and abs(v - e) <= (tol or 1e-6) * max(abs(e), esc or 1),
    "obtenido " .. tostring(v) .. " esperado " .. tostring(e))
end
local U1, UN = CN.U1, CN.UN

---------------------------------------------------------------------- modelos
local N, B, FIJO, ART, ROD = CN.N, CN.B, CN.FIJO, CN.ART, CN.ROD
local function M(nodos, barras) return { nodos = nodos, barras = barras } end
local function w(a, b, w1, w2, dir) return { t = "w", a = a, b = b, w1 = w1, w2 = w2, dir = dir } end
local function P(a, p, dir) return { t = "P", a = a, p = p, dir = dir } end
local function marco(o)
  o = o or {}
  local m = M({ N(0, 0, o.a1 or FIJO), N(0, 4, o.ap2, o.c2), N(6, o.h3 or 4, o.ap3, o.c3), N(6, 0, o.a4 or FIJO) },
    { B(1, 2, o.col1), B(2, 3, o.viga), B(4, 3, o.col2) })
  for _, b in ipairs(o.extra or {}) do m.barras[#m.barras + 1] = b end
  return m
end
local todas = { w(0.5, 3, -5, -12, "GX"), w(1, 4, 4, 4, "L"), w(0, 2.5, 3, -6, "LX"), w(1.5, 3.5, -7, -7),
  P(1, 9, "GX"), P(3, -5, "L"), P(2.5, -8), P(3.2, 4, "LX"), { t = "M", a = 1, m = 11 },
  { t = "M", a = 3, m = -7 }, { t = "T", du = 20, dg = 15, h = 0.3 } }
local function al_reves(m)
  -- invierte las barras sin cambiar las cargas fisicas
  local t = M(m.nodos, {})
  for e, b in ipairs(m.barras) do
    local a, z = m.nodos[b.ni], m.nodos[b.nj]
    local L = math.sqrt((z.x - a.x) ^ 2 + (z.y - a.y) ^ 2)
    local c = {}
    for k, v in pairs(b) do c[k] = v end
    c.ni, c.nj, c.rot_i, c.rot_j, c.cargas = b.nj, b.ni, b.rot_j, b.rot_i, {}
    for i, q in ipairs(b.cargas or {}) do
      local r = {}
      for k, v in pairs(q) do r[k] = v end
      if q.t == "P" then r.a = L - q.a
      elseif q.t == "M" then r.a = L - q.a
      elseif q.t == "w" then
        local bb = q.b or L
        r.a, r.b, r.w1, r.w2 = L - bb, L - (q.a or 0), q.w2 or q.w1, q.w1
      end
      if (q.dir == "L" or q.dir == "LX") then
        if q.t == "P" then r.p = -q.p elseif q.t == "w" then r.w1, r.w2 = -r.w1, -r.w2 end
      end
      if q.t == "T" and q.dg then r.dg = -q.dg end
      c.cargas[i] = r
    end
    t.barras[e] = c
  end
  return t
end

local propios = {
  col_cargada = marco({ col1 = { cargas = todas }, col2 = { cargas = todas }, c2 = { fx = 20 } }),
  puntual_en_corte = marco({ col1 = { cargas = { P(2, 30, "GX"), P(2, -8) } } }),
  mixtas = marco({ a4 = ART, c2 = { fx = 20 }, col1 = { cargas = { w(0, 4, 5, 5, "GX") } } }),
  inclinada = M({ N(0, 0, FIJO), N(1.5, 4, nil, { fx = 18, fy = -20 }), N(6, 4), N(7, 0, ART) },
    { B(1, 2, { cargas = todas }), B(2, 3, { cargas = { w(0, 4.5, -10, -10), P(1, 6, "GX") } }),
      B(4, 3, { cargas = todas }) }),
  diagonal_cercha = marco({ c2 = { fx = 30 }, extra = { B(1, 3, { tipo = "cercha", cargas = { P(3, -4), P(5, 3, "GX") } }) } }),
  diagonal_rigida = marco({ c2 = { fx = 30 }, extra = { B(4, 2, { cargas = { w(0, 7, -3, -3) } }) } }),
  apoyo_arriba = marco({ ap3 = { ux = true }, c2 = { fx = 25 }, col1 = { cargas = { w(0, 4, 6, 6, "GX") } } }),
  apoyo_fijo_arriba = M({ N(0, 0, FIJO), N(0, 3, nil, { fx = 10 }), N(0, 6), N(5, 6, ART), N(5, 3), N(5, 0, ART) },
    { B(1, 2), B(2, 3), B(3, 4, { cargas = { w(0, 5, -8, -8) } }), B(5, 4), B(6, 5), B(2, 5) }),
  resorte_arriba = marco({ ap3 = { kx = 1500 }, c2 = { fx = 20 } }),
  dos_niveles = M({ N(0, 0, FIJO), N(0, 6, nil, { fx = 12 }), N(5, 6), N(5, 3, nil, { fx = 7 }), N(5, 0, FIJO),
      N(9, 0, ART), N(9, 3) },
    { B(1, 2, { cargas = { w(1, 5, 4, 4, "GX"), P(1.5, 8, "GX"), P(4.5, -6, "GX") } }), B(2, 3), B(4, 3), B(5, 4),
      B(6, 7), B(4, 7, { cargas = { w(0, 4, -5, -5), P(2, 5, "GX") } }) }),
  asentamiento = marco({ a4 = { ux = true, uy = true, rz = true, dx = 0.008, dy = -0.012 } }),
  rotulas = marco({ c2 = { fx = 15 }, viga = { rot_i = true, rot_j = true, cargas = { w(0, 6, -6, -6) } } }),
  voladizo_vertical = M({ N(0, 0, FIJO), N(0, 5) }, { B(1, 2, { cargas = { P(3, 10, "GX"), P(5, -4) } }) }),
  dos_marcos = M({ N(0, 0, FIJO), N(0, 3, nil, { fx = 4 }), N(8, 5, FIJO), N(8, 8, nil, { fx = 9 }) },
    { B(1, 2), B(3, 4) }),
}
local casos, orden = {}, {}
local function mete(k, m) casos[k] = m; orden[#orden + 1] = k end
for k, m in pairs(propios) do mete("p " .. k, m); mete("p " .. k .. " al reves", al_reves(m)) end
for k, m in pairs(CN.casos) do mete("n " .. k, m) end
for k, m in pairs(CC.casos) do mete("c " .. k, m) end
for k, m in pairs(CP.casos) do
  mete("m " .. k, m)
  for _, t in ipairs(CP.tipos) do mete("m " .. k .. " " .. t, CP.lateral(m, t)) end
end
table.sort(orden)

---------------------------------------------------------------------- esquema
local function texto_ok(nombre, s)
  local bien = type(s) == "string" and s ~= ""
  if bien and s ~= "-" then
    local l = " " .. s:lower() .. " "
    bien = not (l:find("[^%a]nan[^%a]") or l:find("[^%a]inf[^%a]") or l:find("%-0[^%.%de]")
      or l:find("%-0$") or l:find("−0[^%.%d]") or l:find("?", 1, true))
  end
  cierto(nombre .. ": texto valido", bien, s)
  cierto(nombre .. ": sin combinados", not tostring(s):find("\204[\128-\191]")
    and not tostring(s):find("\205[\128-\175]"), s)
end
local function esquema(nombre, Bl)
  cierto(nombre .. ": hay bloques", type(Bl) == "table" and #Bl > 0)
  for _, b in ipairs(Bl) do
    if b.t == "h" or b.t == "p" or b.t == "ec" or b.t == "ok" or b.t == "mal" then
      texto_ok(nombre, b.s)
    elseif b.t == "tab" then
      cierto(nombre .. ": columnas", #b.cab >= 1 and #b.cab <= 6)
      for _, c in ipairs(b.cab) do texto_ok(nombre, c) end
      for _, f in ipairs(b.filas) do
        igual(nombre .. ": largo de fila", #f, #b.cab)
        for _, c in ipairs(f) do texto_ok(nombre, c) end
      end
    elseif b.t ~= "mat" then
      cierto(nombre .. ": tipo de bloque", false, b.t)
    end
  end
end
local function texto(Bl)
  local t = {}
  for _, b in ipairs(Bl) do
    if b.s then t[#t + 1] = b.s end
    if b.t == "tab" then for _, f in ipairs(b.filas) do t[#t + 1] = table.concat(f, " | ") end end
  end
  return table.concat(t, "\n")
end
local function documento(nombre, m, res, u)
  local d = R.generar(m, res, u)
  local t = {}
  for i, c in ipairs(d.caps) do
    local ok, Bl = pcall(c.bloques)
    cierto(nombre .. " " .. c.titulo .. ": se compone", ok, Bl)
    if ok then
      esquema(nombre .. " " .. c.titulo, Bl)
      t[c.titulo] = Bl
      for _, b in ipairs(Bl) do cierto(nombre .. " " .. c.titulo .. ": sin mal", b.t ~= "mal", b.s) end
    end
  end
  return t, d
end

---------------------------------------------------------------------- referencia propia
-- fuerza horizontal de las cargas de la barra en la parte con y < ym (integracion numerica)
local function cargas_abajo(m, res, e, ym)
  local b, rb = m.barras[e], res.barras[e]
  local yi = m.nodos[b.ni].y
  local s, L = 0, rb.L
  for _, q in ipairs(b.cargas or {}) do
    if q.t == "P" then
      local gx = Elem.dir_global(q.dir, rb.c, rb.s)
      if yi + q.a * rb.s <= ym + 1e-9 then s = s + q.p * gx end
    elseif q.t == "w" then
      local gx = Elem.dir_global(q.dir, rb.c, rb.s)
      local a, bb = q.a or 0, q.b or L
      local n = 20000
      local h = (bb - a) / n
      -- punto del corte, para partir el intervalo exactamente
      local function int(x0, x1)
        local xm = (x0 + x1) / 2
        return (q.w1 + (q.w2 - q.w1) * (xm - a) / (bb - a)) * (x1 - x0) * gx
      end
      if abs(rb.s) < 1e-12 then
        if yi < ym then s = s + int(a, bb) end
      else
        local sc = (ym - yi) / rb.s
        local x0, x1 = a, bb
        if rb.s > 0 then x1 = min(bb, sc) else x0 = max(a, sc) end
        if x1 > x0 then s = s + int(x0, x1) end
      end
    end
  end
  return s
end
local function suma_abajo(m, res, ym)
  local s = 0
  for i, n in ipairs(m.nodos) do
    if n.y < ym then
      s = s + (n.carga and n.carga.fx or 0) + (res.reac[i] and res.reac[i].rx or 0)
    end
  end
  for e in ipairs(m.barras) do s = s + cargas_abajo(m, res, e, ym) end
  return s
end

local resueltos, pisos_vistos, inclinadas, largas = 0, 0, 0, 0
for _, nombre in ipairs(orden) do
  local m = casos[nombre]
  local res, err = S.resolver(m)
  cierto(nombre .. ": resuelve", res, err and err.msg)
  local aplica = res and R.aplica(m, res)
  if res and aplica then
    resueltos = resueltos + 1
    local C = R.base.calcular(m, res, U1)
    local t, d = documento(nombre, m, res, U1)
    igual(nombre .. ": capitulos", #d.caps, #C.pisos + 4)
    -- niveles propios
    local ys = {}
    for _, n in ipairs(m.nodos) do ys[#ys + 1] = n.y end
    table.sort(ys)
    local niv = {}
    for _, y in ipairs(ys) do if not niv[1] or y - niv[#niv] > 1e-6 then niv[#niv + 1] = y end end
    local k = 0
    for i = 1, #niv - 1 do
      local ym = (niv[i] + niv[i + 1]) / 2
      local cols = {}
      for e, b in ipairs(m.barras) do
        local a, z = m.nodos[b.ni].y, m.nodos[b.nj].y
        if min(a, z) < ym and max(a, z) > ym then cols[#cols + 1] = e end
      end
      if #cols > 0 then
        k = k + 1
        pisos_vistos = pisos_vistos + 1
        local p = C.pisos[k]
        local id = nombre .. " piso " .. i
        cierto(id .. ": existe", p)
        igual(id .. ": barras", table.concat(cols, ","), table.concat(p.cols, ","))
        local SH = -suma_abajo(m, res, ym)
        cerca(id .. " SH", p.SH, SH, 2e-6, C.esc)
        local SQ = 0
        for j, K in ipairs(p.K) do
          local e = K.e
          local b, rb = m.barras[e], res.barras[e]
          local yi = m.nodos[b.ni].y
          local s = (ym - yi) / rb.s
          -- lado de arriba del corte
          s = s + (rb.s > 0 and 1e-8 or -1e-8)
          local Nn, V = E.eval(res, e, s)
          local Fx = Nn * rb.c + V * rb.s
          local Q = rb.s > 0 and Fx or -Fx
          cerca(id .. " barra " .. e .. " Q", K.Q, Q, 1e-5, C.esc)
          cerca(id .. " barra " .. e .. " V", K.V, V, 1e-5, C.esc)
          cerca(id .. " barra " .. e .. " N", K.N, Nn, 1e-5, C.esc)
          SQ = SQ + Q
          if not K.vertical then inclinadas = inclinadas + 1 end
          -- deriva
          local na, nb = m.nodos[K.na], m.nodos[K.nb]
          if abs(na.y - niv[i]) < 1e-6 and abs(nb.y - niv[i + 1]) < 1e-6 then
            cerca(id .. " barra " .. e .. " D", K.D, res.d[K.nb].ux - res.d[K.na].ux, 1e-9, C.escd)
          else
            largas = largas + 1
          end
          if abs(na.y - niv[i]) < 1e-6 then cerca(id .. " ua", K.ua, res.d[K.na].ux, 1e-9, C.escd) end
          if abs(nb.y - niv[i + 1]) < 1e-6 then cerca(id .. " ub", K.ub, res.d[K.nb].ux, 1e-9, C.escd) end
        end
        cerca(id .. " SQ = SH", SQ, SH, 1e-5, C.esc)
        cerca(id .. " SQ", p.SQ, SH, 2e-6, C.esc)
        local Bl = t["Piso " .. p.n]
        cierto(id .. ": capitulo", Bl)
        local tx = texto(Bl or {})
        cierto(id .. ": se cumple", tx:find("Se cumple ΣV = ΣH", 1, true))
        -- el numero escrito
        local v
        for s in tx:gmatch("ΣH = [^\n]-kN") do v = tonumber((s:match("([%-%d%.e]+) kN$"))) end
        cerca(id .. ": ΣH escrito", v, abs(SH) < 1e-8 * C.esc and 0 or SH, 1e-3, max(1e-3, abs(SH)))
      end
    end
    igual(nombre .. ": pisos", #C.pisos, k)
    -- columnas largas: la suma de derivas es la del total
    for e, b in ipairs(m.barras) do
      local suma, hay, K0 = 0, 0
      for _, p in ipairs(C.pisos) do
        for _, K in ipairs(p.K) do if K.e == e then suma, hay, K0 = suma + K.D, hay + 1, K end end
      end
      if hay > 0 then cerca(nombre .. " barra " .. e .. " deriva total", suma, res.d[K0.nb].ux - res.d[K0.na].ux, 1e-6, C.escd) end
    end
  end
end
cierto("casos resueltos", resueltos > 60, resueltos)
cierto("hubo inclinadas", inclinadas > 20, inclinadas)
cierto("hubo columnas de varios pisos", largas > 0, largas)

---------------------------------------------------------------------- casos puntuales
do -- portico simple con carga lateral: forma clasica y deriva
  local m = marco({ c2 = { fx = 20 } })
  local res = assert(S.resolver(m))
  local C = R.base.calcular(m, res, U1)
  cerca("ΣH = 20", C.pisos[1].SH, 20); cerca("ΣV = 20", C.pisos[1].SQ, 20)
  cierto("se desplaza", C.pisos[1].movil)
  local t = documento("simple", m, res, U1)
  local p = texto(t["Piso 1"])
  cierto("forma clasica", p:find("ΣV = Σ[(Mi + Mj)/L ± carga]", 1, true))
  cierto("con numeros", p:find("ΣV = (", 1, true) and p:find(")/4 + (", 1, true), p)
  cierto("sin axial", not p:find("N =", 1, true))
  cierto("kN", p:find("ΣH = 20 kN", 1, true), p)
  local n = texto(documento("simple N", m, res, UN)["Piso 1"])
  cierto("N", n:find("ΣH = 20000 N", 1, true), n)
  cierto("N·m", n:find("N·m", 1, true))
  cierto("deriva en mm", texto(t["Deriva de piso"]):find("mm", 1, true))
end
do -- el axial solo aparece en inclinadas
  local m = propios.inclinada
  local t = documento("incl", m, assert(S.resolver(m)), U1)
  cierto("con axial", texto(t["Piso 1"]):find("Vh = V·vert + N·horiz", 1, true))
end
do -- sin desplazamiento lateral
  for _, k in ipairs({ "diagonal_cercha", "apoyo_arriba" }) do
    local m = propios[k]
    local res = assert(S.resolver(m))
    local C = R.base.calcular(m, res, U1)
    cierto(k .. ": no se desplaza", not C.pisos[1].movil)
    cierto(k .. ": lo dice", texto(documento(k, m, res, U1)["Pisos"]):find("no hace falta", 1, true))
  end
  for _, k in ipairs({ "resorte_arriba", "mixtas", "inclinada", "rotulas" }) do
    local m = propios[k]
    cierto(k .. ": se desplaza", R.base.calcular(m, assert(S.resolver(m)), U1).pisos[1].movil)
  end
end
do -- apoyo y resorte arriba cuentan en ΣH
  local m = propios.resorte_arriba
  local t = documento("resorte", m, assert(S.resolver(m)), U1)
  cierto("resorte listado", texto(t["Piso 1"]):find("Resorte del nodo 3", 1, true))
  m = propios.apoyo_arriba
  t = documento("apoyo", m, assert(S.resolver(m)), U1)
  cierto("apoyo listado", texto(t["Piso 1"]):find("Apoyo del nodo 3", 1, true))
end
do -- no aplica
  local m = CN.casos.continua2
  local ok, motivo = R.aplica(m, assert(S.resolver(m)))
  cierto("viga no aplica", ok == false and type(motivo) == "string", motivo)
  cierto("sin res no aplica", R.aplica(marco(), nil) == false)
  local previo, llamadas = S.resolver, 0
  local res = assert(S.resolver(propios.mixtas))
  S.resolver = function(...) llamadas = llamadas + 1; return previo(...) end
  documento("sin resolver", propios.mixtas, res, U1)
  S.resolver = previo
  igual("no vuelve a resolver", llamadas, 0)
end

print(string.format("== test_cortante: %d comprobaciones, %d fallo(s) (%d casos, %d pisos)", total, fallos,
  resueltos, pisos_vistos))
os.exit(fallos == 0 and 0 or 1)
