-- core/modelo.lua - Datos del modelo, edicion y plantillas. Unidades: kN, m, rad (angulos de apoyo en grados).
-- Las barras se guardan siempre de izquierda a derecha, o de abajo hacia arriba si son verticales: asi el signo
-- de los diagramas no depende del sentido en que se dibujaron.
local M = {}
local abs, sqrt, floor = math.abs, math.sqrt, math.floor

function M.nuevo()
  return {
    ver = 1, nom = "Sin nombre",
    mats = { { nom = "Concreto 210", E = 21.7e6, nu = 0.2, g = 24, al = 1e-5 }, { nom = "Acero", E = 200e6, nu = 0.3, g = 77, al = 1.2e-5 } },
    secs = { { nom = "V30x50", forma = "rect", b = 0.3, h = 0.5, mat = 1 }, { nom = "C40x40", forma = "rect", b = 0.4, h = 0.4, mat = 1 },
             { nom = "Tubo 100x6", forma = "tubo", b = 0.1, h = 0.1, tf = 0.006, tw = 0.006, mat = 2 } },
    nudos = {}, barras = {}, res = {},
    casos = { { nom = "CP", tipo = "CP", pp = 0 }, { nom = "CT", tipo = "CT", pp = 0 } },
    cn = {}, cb = {}, as = {},
    combos = { { nom = "1.4CP", f = { 1.4, 0 } }, { nom = "1.2CP+1.6CT", f = { 1.2, 1.6 } } },
    ejes = { x = { 0, 5, 10 }, y = { 0, 3, 6 } }, paso = 0.5,
    op = { cort = false, sap = true, pd = { on = false, f = { 1, 1 } } },
    carril = {}, tren = 1,
    trenes = { { nom = "HL-93", hl = true, im = 0.33, w = 9.3, pm = 1, g = 1 },
               { nom = "Camión propio", ej = { 50, 100, 100 }, d = { 4, 4 }, im = 0, w = 0, g = 1 } },
  }
end

function M.nudo_en(m, x, y)
  for n = 1, #m.nudos do local o = m.nudos[n]; if abs(o.x - x) < 1e-4 and abs(o.y - y) < 1e-4 then return n end end
end
function M.nudo(m, x, y)
  local n = M.nudo_en(m, x, y)
  if n then return n end
  m.nudos[#m.nudos + 1] = { x = x, y = y }
  return #m.nudos
end
function M.barra_entre(m, i, j)
  for k = 1, #m.barras do local b = m.barras[k]; if b.i == i and b.j == j or b.i == j and b.j == i then return k end end
end
function M.L(m, k)
  local a, b = m.nudos[m.barras[k].i], m.nudos[m.barras[k].j]
  return sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end
local function al_reves(a, b) return b.x < a.x - 1e-6 or abs(a.x - b.x) <= 1e-6 and b.y < a.y end

-- agrega una barra (ya orientada). -> indice, true si ya existia
function M.barra(m, i, j, s, extra)
  if i == j then return end
  local k = M.barra_entre(m, i, j)
  if k then return k, true end
  if al_reves(m.nudos[i], m.nudos[j]) then i, j = j, i end
  local b = { i = i, j = j, s = s or 1 }
  if extra then for q, v in pairs(extra) do b[q] = v end end
  m.barras[#m.barras + 1] = b
  return #m.barras
end
-- tras mover nudos: vuelve a orientar las barras que quedaron al reves y da vuelta a sus cargas
function M.orientar(m)
  for k = 1, #m.barras do
    local b = m.barras[k]
    if al_reves(m.nudos[b.i], m.nudos[b.j]) then
      b.i, b.j, b.li, b.lj, b.bi, b.bj = b.j, b.i, b.lj, b.li, b.bj, b.bi
      local L = M.L(m, k)
      for q = 1, #m.cb do
        local w = m.cb[q]
        if w.b == k then
          if w.t == "w" or w.t == "f" then
            local a, z = w.a or 0, w.z or L
            w.a, w.z = L - z, w.a and w.a > 0 and L - a or nil
            if w.w2 then w.w1, w.w2 = w.w2, w.w1 end
            if w.t == "w" and (w.dir == "x" or w.dir == "y") then w.w1 = -w.w1; if w.w2 then w.w2 = -w.w2 end end
          elseif w.a then
            w.a = L - w.a
            if w.t == "P" and (w.dir == "x" or w.dir == "y") then w.p = -w.p end
          elseif w.t == "T" then w.ts, w.ti = w.ti, w.ts
          elseif w.t == "E" then w.kap = -(w.kap or 0) end
        end
      end
    end
  end
end

-- borra elementos: sb, sn = conjuntos {[id]=true}. Los nudos que quedan sueltos se quitan si `limpiar`.
function M.borrar(m, sb, sn, limpiar)
  sb, sn = sb or {}, sn or {}
  for k = 1, #m.barras do if sn[m.barras[k].i] or sn[m.barras[k].j] then sb[k] = true end end
  if limpiar then
    local us, antes = {}, {}
    for k = 1, #m.barras do local b = m.barras[k]; local t = sb[k] and antes or us; t[b.i], t[b.j] = true, true end
    for k = 1, #m.res do us[m.res[k].i], us[m.res[k].j] = true, true end
    for n in pairs(antes) do if not us[n] then sn[n] = true end end
  end
  local function compactar(t, s)
    local mapa, r = {}, {}
    for k = 1, #t do if not s[k] then r[#r + 1] = t[k]; mapa[k] = #r end end
    return r, mapa
  end
  local mb, mn
  m.barras, mb = compactar(m.barras, sb)
  m.nudos, mn = compactar(m.nudos, sn)
  for k = 1, #m.barras do local b = m.barras[k]; b.i, b.j = mn[b.i], mn[b.j] end
  local r = {}
  for k = 1, #m.res do local o = m.res[k]; if mn[o.i] and mn[o.j] then o.i, o.j = mn[o.i], mn[o.j]; r[#r + 1] = o end end
  m.res = r
  local function cargas(t, campo, mapa)
    local s = {}
    for k = 1, #t do local v = mapa[t[k][campo]]; if v then t[k][campo] = v; s[#s + 1] = t[k] end end
    return s
  end
  m.cn, m.as, m.cb = cargas(m.cn, "n", mn), cargas(m.as, "n", mn), cargas(m.cb, "b", mb)
  local c = {}
  for k = 1, #m.carril do if mb[m.carril[k]] then c[#c + 1] = mb[m.carril[k]] end end
  m.carril = c
end

-- divide la barra k a la distancia a desde i en el nudo n; reparte las cargas. -> indice de la parte nueva
function M.partir_barra(m, k, a, n)
  local b, L = m.barras[k], M.L(m, k)
  if a < 1e-4 or a > L - 1e-4 then return end
  local c = {}
  for z, v in pairs(b) do c[z] = v end
  c.i, c.li, c.bi = n, nil, nil
  b.j, b.lj, b.bj = n, nil, nil
  if b.biela then                             -- una biela partida seria un mecanismo: pasa a barra con rotulas
    b.biela, c.biela = nil, nil
    b.li = b.li or {}; b.li[3] = 0
    c.lj = c.lj or {}; c.lj[3] = 0
  end
  m.barras[#m.barras + 1] = c
  local k2 = #m.barras
  local nuevas = {}
  for i = 1, #m.cb do
    local w = m.cb[i]
    if w.b == k then
      if w.t == "w" then
        local w0, w1 = w.a or 0, w.z or L
        local v2 = w.w2 or w.w1
        if w0 >= a - 1e-9 then w.b, w.a = k2, w0 - a; if w.z then w.z = w1 - a end
        elseif w1 > a then
          local vm = w.w1 + (v2 - w.w1) * (a - w0) / (w1 - w0)
          local o = {}
          for z, v in pairs(w) do o[z] = v end
          o.b, o.a, o.z, o.w1, o.w2 = k2, 0, w.z and w1 - a or nil, vm, v2
          w.z, w.w2 = nil, vm
          nuevas[#nuevas + 1] = o
        end
      elseif w.t == "f" then
        local w0, w1 = w.a or 0, w.z or L
        if w0 >= a - 1e-9 then w.b, w.a, w.z = k2, w0 - a, w1 - a
        elseif w1 > a then                    -- la funcion se parte en trapecios cortos
          local f = require("core.cargas").funcion(w, w1 - w0)
          for q = 0, 15 do
            local s0, s1 = w0 + (w1 - w0) * q / 16, w0 + (w1 - w0) * (q + 1) / 16
            local function tr(x0, x1)
              local en2 = x0 >= a - 1e-9
              -- el trapecio conserva la resultante (Simpson) del pedazo de curva
              local c = (4 * f((x0 + x1) / 2 - w0) - 2 * f(x0 - w0) - 2 * f(x1 - w0)) / 6
              nuevas[#nuevas + 1] = { c = w.c, b = en2 and k2 or k, t = "w", dir = w.dir, ang = w.ang, proy = w.proy, a = x0 - (en2 and a or 0), z = x1 - (en2 and a or 0),
                w1 = f(x0 - w0) + c, w2 = f(x1 - w0) + c }
            end
            if s0 < a - 1e-9 and s1 > a + 1e-9 then tr(s0, a); tr(a, s1) else tr(s0, s1) end
          end
          w.fuera = true
        end
      elseif w.t == "P" or w.t == "M" then
        if w.a >= a then w.b, w.a = k2, w.a - a end
      else                                    -- temperatura y error: a las dos partes
        local o = {}
        for z, v in pairs(w) do o[z] = v end
        o.b = k2
        if w.dl then local d = w.dl; w.dl, o.dl = d * a / L, d * (1 - a / L) end
        nuevas[#nuevas + 1] = o
      end
    end
  end
  local r = {}
  for i = 1, #m.cb do if not m.cb[i].fuera then r[#r + 1] = m.cb[i] end end
  for i = 1, #nuevas do r[#r + 1] = nuevas[i] end
  m.cb = r
  for i = 1, #m.carril do if m.carril[i] == k then table.insert(m.carril, i + 1, k2); break end end
  return k2
end
-- parte las barras que pasan por el nudo n
function M.partir_en(m, n)
  local p, hecho = m.nudos[n], false
  for k = 1, #m.barras do
    local b = m.barras[k]
    if b.i ~= n and b.j ~= n then
      local a, c = m.nudos[b.i], m.nudos[b.j]
      local L = M.L(m, k)
      local s = ((p.x - a.x) * (c.x - a.x) + (p.y - a.y) * (c.y - a.y)) / L
      local d = abs((p.x - a.x) * (c.y - a.y) - (p.y - a.y) * (c.x - a.x)) / L
      if d < 1e-3 and s > 1e-3 and s < L - 1e-3 then M.partir_barra(m, k, s, n); hecho = true end
    end
  end
  return hecho
end
function M.dividir(m, k, n)                   -- en n partes iguales
  local b, L = m.barras[k], M.L(m, k)
  local p, q = m.nudos[b.i], m.nudos[b.j]
  local P, a = {}, k
  for i = 1, n - 1 do m.nudos[#m.nudos + 1] = { x = p.x + (q.x - p.x) * i / n, y = p.y + (q.y - p.y) * i / n }; P[i] = #m.nudos end
  for i = 1, n - 1 do a = M.partir_barra(m, a, L / n, P[i]) end
end

-- rotulas en un nudo: "rigido", "articulado" o la barra que sigue de largo (articulado salvo)
function M.nudo_rotula(m, n, salvo, quitar)
  for k = 1, #m.barras do
    local b = m.barras[k]
    local q = b.i == n and "li" or b.j == n and "lj"
    if q then
      local l = {}
      for d, v in pairs(b[q] or {}) do l[d] = v end
      if not quitar and k ~= salvo then l[3] = 0 else l[3] = nil end
      b[q] = next(l) and l or nil
    end
  end
end

-- barras del carril de cargas moviles: las asignadas, o la fila horizontal mas larga
function M.camino(m)
  local t = {}
  if #m.carril > 0 then for i = 1, #m.carril do t[i] = m.carril[i] end
  else
    local filas = {}
    for k = 1, #m.barras do
      local a, b = m.nudos[m.barras[k].i], m.nudos[m.barras[k].j]
      if abs(a.y - b.y) < 1e-3 then
        local y = floor(a.y * 100 + 0.5)
        filas[y] = filas[y] or { L = 0, y = y }
        filas[y][#filas[y] + 1] = k; filas[y].L = filas[y].L + abs(a.x - b.x)
      end
    end
    local mj
    for _, f in pairs(filas) do if not mj or f.L > mj.L + 1e-6 or abs(f.L - mj.L) <= 1e-6 and f.y > mj.y then mj = f end end
    if mj then for i = 1, #mj do t[i] = mj[i] end end
  end
  table.sort(t, function(p, q)
    local a, b = m.nudos[m.barras[p].i], m.nudos[m.barras[q].i]
    if abs(a.x - b.x) > 1e-6 then return a.x < b.x end
    return a.y < b.y
  end)
  return t
end

-- combinaciones segun el tipo de cada caso
M.TIPOS = { "CP", "CT", "CTT", "CS", "V", "CE", "otro" }
M.TIPON = { "CP permanente", "CT temporal", "CTT de techo", "CS sismo", "V viento", "CE empuje", "Otro" }
function M.generar_combos(m, norma, f1)
  local por = {}
  for c = 1, #m.casos do local t = m.casos[c].tipo or "otro"; por[t] = true end
  local r = {}
  local function pon(d)
    local f, nom, hay = {}, "", false
    for c = 1, #m.casos do
      local v = d[m.casos[c].tipo or "otro"] or 0
      f[c] = v
      if v ~= 0 then
        hay = true
        local s = abs(abs(v) - 1) < 1e-9 and "" or string.format("%g", abs(v))
        nom = nom .. (v < 0 and "-" or nom ~= "" and "+" or "") .. s .. m.casos[c].nom
      end
    end
    if not hay then return end
    for i = 1, #r do
      local ig = true
      for c = 1, #f do if r[i].f[c] ~= f[c] then ig = false end end
      if ig then return end
    end
    r[#r + 1] = { nom = nom, f = f }
  end
  if norma == "CR" then                       -- Codigo Sismico de Costa Rica 2010, art. 6.2 (fR = 1)
    pon({ CP = 1.4 })
    pon({ CP = 1.2, CT = 1.6, CTT = 0.5, CE = 1.6 })
    if por.CTT then pon({ CP = 1.2, CT = f1, CTT = 1.6, CE = 1.6 }) end
    if por.CS then
      for s = 1, -1, -2 do pon({ CP = 1.05, CT = f1, CS = s, CE = 1 }) end
      for s = 1, -1, -2 do pon({ CP = 0.95, CS = s, CE = 1 }) end
    end
  else                                        -- ASCE 7-22, resistencia
    pon({ CP = 1.4 })
    pon({ CP = 1.2, CT = 1.6, CTT = 0.5, CE = 1.6 })
    if por.CTT then pon({ CP = 1.2, CTT = 1.6, CT = f1, CE = 1.6 }) end
    for s = 1, -1, -2 do
      if por.V then pon({ CP = 1.2, V = s, CT = f1, CTT = 0.5, CE = 1.6 }); pon({ CP = 0.9, V = s, CE = 1.6 }) end
      if por.CS then pon({ CP = 1.2, CS = s, CT = f1, CE = 1.6 }); pon({ CP = 0.9, CS = s, CE = 1.6 }) end
    end
  end
  return r
end

-- ------------------------------------------------------------ plantillas
local FIJ = { { 1, 1, 1 }, { 1, 1, 0 }, { 0, 1, 0 } }     -- empotrado, articulado, rodillo
local function apoyo(m, n, t) m.nudos[n].ap = { FIJ[t][1], FIJ[t][2], FIJ[t][3] } end
local function ejes(m, x, y) m.ejes = { x = x, y = y } end

function M.portico(d)                         -- vanos, pisos, luz, altura, w, f, ap
  local m = M.nuevo()
  m.nom = "Pórtico"
  local x, y, N = {}, { 0 }, {}
  for i = 0, d.nv do x[i + 1] = i * d.l end
  for p = 0, d.np do
    y[p + 1] = p == 0 and 0 or d.h1 + (p - 1) * d.h
    N[p] = {}
    for i = 0, d.nv do N[p][i] = M.nudo(m, i * d.l, y[p + 1]) end
  end
  for p = 1, d.np do
    for i = 0, d.nv do M.barra(m, N[p - 1][i], N[p][i], 2) end
    for i = 1, d.nv do
      local b = M.barra(m, N[p][i - 1], N[p][i], 1)
      if d.w ~= 0 then m.cb[#m.cb + 1] = { c = 1, b = b, t = "w", dir = "G", w1 = d.w } end
    end
    if d.f ~= 0 then m.cn[#m.cn + 1] = { c = 2, n = N[p][0], f = { d.f, 0, 0 } } end
  end
  for i = 0, d.nv do apoyo(m, N[0][i], d.ap) end
  ejes(m, x, y)
  return m
end
function M.viga(d)                            -- vanos, luz, w, ap (del extremo izquierdo)
  local m = M.nuevo()
  m.nom = "Viga continua"
  local x = { 0 }
  apoyo(m, M.nudo(m, 0, 0), d.ap)
  for i = 1, d.nv do
    x[i + 1] = i * d.l
    local b = M.barra(m, M.nudo(m, (i - 1) * d.l, 0), M.nudo(m, i * d.l, 0), 1)
    apoyo(m, #m.nudos, 3)
    if d.w ~= 0 then m.cb[#m.cb + 1] = { c = 1, b = b, t = "w", dir = "G", w1 = d.w } end
  end
  if d.ap == 3 then m.nudos[#m.nudos].ap = { 1, 1, 0 } end
  ejes(m, x, { 0 })
  return m
end
function M.armadura(d)                        -- tipo ("pratt", "howe", "warren"), n paneles, l, h, p
  local m = M.nuevo()
  m.nom = "Armadura"
  local a, s, x, c = {}, {}, {}, { biela = true }
  for i = 0, d.n do
    x[i + 1] = i * d.l; a[i] = M.nudo(m, i * d.l, 0)
    if i > 0 and i < d.n then s[i] = M.nudo(m, i * d.l, d.h) end
  end
  for i = 1, d.n do M.barra(m, a[i - 1], a[i], 3, c) end
  for i = 2, d.n - 1 do M.barra(m, s[i - 1], s[i], 3, c) end
  M.barra(m, a[0], s[1], 3, c); M.barra(m, s[d.n - 1], a[d.n], 3, c)
  for i = 1, d.n - 1 do
    M.barra(m, a[i], s[i], 3, c)
    m.cn[#m.cn + 1] = { c = 1, n = a[i], f = { 0, -d.p, 0 } }
    if i < d.n - 1 then
      local izq = i < d.n / 2
      if d.tipo == "warren" then if i % 2 == 1 then M.barra(m, s[i], a[i + 1], 3, c) else M.barra(m, a[i], s[i + 1], 3, c) end
      elseif (d.tipo == "pratt") == izq then M.barra(m, s[i], a[i + 1], 3, c)
      else M.barra(m, a[i], s[i + 1], 3, c) end
    end
  end
  apoyo(m, a[0], 2); apoyo(m, a[d.n], 3)
  ejes(m, x, { 0, d.h })
  return m
end
function M.nave(d)                            -- l, h, f (flecha), w, v, ap
  local m = M.nuevo()
  m.nom = "Nave a dos aguas"
  m.secs[4] = { nom = "W300x200", forma = "I", b = 0.2, h = 0.3, tf = 0.012, tw = 0.008, mat = 2 }
  local a, b, c = M.nudo(m, 0, 0), M.nudo(m, 0, d.h), M.nudo(m, d.l / 2, d.h + d.f)
  local e, g = M.nudo(m, d.l, d.h), M.nudo(m, d.l, 0)
  local k = { M.barra(m, a, b, 4), M.barra(m, b, c, 4), M.barra(m, c, e, 4), M.barra(m, g, e, 4) }
  for i = 2, 3 do if d.w ~= 0 then m.cb[#m.cb + 1] = { c = 1, b = k[i], t = "w", dir = "G", proy = true, w1 = d.w } end end
  if d.v ~= 0 then m.cb[#m.cb + 1] = { c = 2, b = k[1], t = "w", dir = "X", w1 = d.v } end
  apoyo(m, a, d.ap); apoyo(m, g, d.ap)
  ejes(m, { 0, d.l / 2, d.l }, { 0, d.h, d.h + d.f })
  return m
end
function M.puente(d)                          -- luces, para linea de influencia y carga movil
  local m = M.nuevo()
  m.nom = "Puente"
  m.secs[1] = { nom = "Viga T", forma = "T", b = 1.8, h = 1.2, tf = 0.2, tw = 0.4, mat = 1 }
  m.casos[1].pp = 1
  local x, a = { 0 }, 0
  apoyo(m, M.nudo(m, 0, 0), 2)
  for i = 1, #d.l do
    a = a + d.l[i]
    x[i + 1] = a
    m.carril[i] = M.barra(m, #m.nudos, M.nudo(m, a, 0), 1)
    apoyo(m, #m.nudos, 3)
  end
  ejes(m, x, { 0 })
  return m
end
function M.mixto(d)                           -- viga atirantada: barras y bielas
  local m = M.nuevo()
  m.nom = "Viga con tirantes"
  local h, l = d.h, d.l
  local a, b, c, e = M.nudo(m, 0, 0), M.nudo(m, 0, h), M.nudo(m, l / 2, 0), M.nudo(m, l, 0)
  M.barra(m, a, b, 2)
  local v1, v2 = M.barra(m, a, c, 1), M.barra(m, c, e, 1)
  M.barra(m, b, c, 3, { biela = true }); M.barra(m, b, e, 3, { biela = true })
  for _, k in ipairs({ v1, v2 }) do m.cb[#m.cb + 1] = { c = 1, b = k, t = "w", dir = "G", w1 = d.w } end
  apoyo(m, a, 1)
  ejes(m, { 0, l / 2, l }, { 0, h })
  return m
end
function M.ejercicio()                        -- un poco de todo: apoyo inclinado, resorte, rotula, brazo, asentamiento
  local m = M.nuevo()
  m.nom = "Ejercicio completo"
  local n1, n2, n3, n4, n5 = M.nudo(m, 0, 0), M.nudo(m, 0, 4), M.nudo(m, 5, 5.5), M.nudo(m, 10, 4), M.nudo(m, 11, 0)
  local b1, b2, b3, b4 = M.barra(m, n1, n2, 2), M.barra(m, n2, n3, 1), M.barra(m, n3, n4, 1), M.barra(m, n4, n5, 2)
  local b5 = M.barra(m, n2, n4, 3, { biela = true })
  m.barras[b3].li = { nil, nil, 0 }
  m.barras[b2].bi = 0.3
  apoyo(m, n1, 1)
  m.nudos[n5].ap, m.nudos[n5].ang = { 0, 1, 0 }, 30
  m.nudos[n4].kr, m.nudos[n4].ka = { 2000, 0, 0 }, -45
  m.cb = { { c = 1, b = b2, t = "w", dir = "G", w1 = 12 }, { c = 1, b = b3, t = "w", dir = "G", proy = true, a = 1, w1 = 6, w2 = 14 },
    { c = 1, b = b1, t = "f", dir = "X", fn = "par", q0 = 8 }, { c = 1, b = b4, t = "P", dir = "A", ang = 200, a = 2, p = 15 },
    { c = 1, b = b3, t = "M", a = 2.5, m = 10 }, { c = 2, b = b2, t = "T", ts = 20, ti = 5 } }
  m.cn = { { c = 1, n = n3, f = { 10, -20, 0 } } }
  m.as = { { c = 2, n = n1, d = { 0, -0.01, 0.002 } } }
  m.carril = {}
  ejes(m, { 0, 5, 10 }, { 0, 4, 5.5 })
  return m
end
return M
