-- puente-taller.lua - Lo que comparten las apps de dibujo (Pórticos, Modal 3D y Redes de tuberías) con su página.
-- La lógica de edición, los formularios y los resultados son los de la app; la página solo los muestra con botones, diálogos y tablas propias.
-- Cada acción devuelve el estado completo: herramienta, selección, resultado visible, diálogo o panel abierto y dibujo.
local E, Z, D, W = require("ui.estado"), require("ui.lienzo"), require("ui.dialogo"), require("ui.visor")
local H, U, M, Pn = require("ui.herramientas"), require("ui.unidades"), require("core.modelo"), require("ui.paneles")
local C = APP.id == "modal3d" and require("ui.camara") or nil
local floor, min, max, abs = math.floor, math.min, math.max, math.abs
local RED = APP.id == "redes"
local T2 = RED and "t" or "b"                     -- clave de barras o tramos en la selección
PIZARRA.TAM = { [7] = 9.4, [9] = 11.5, [10] = 12.5, [11] = 13.5, [12] = 14.5 }
timer.getMilliSecCounter = function() return os.clock() * 1000 end
Pn.wd = 330
D.aviso = function(msg, tit) return D.texto(tit or "Aviso", { msg }) end
E.pintar = E.pintar or function() end

local ids, nid = setmetatable({}, { __mode = "k" }), 0
local function id(t) if not ids[t] then nid = nid + 1; ids[t] = nid end return ids[t] end

-- ------------------------------------------------------------ dibujo
local AW, AH = 300, 180                            -- lienzo en unidades de dibujo
local ARR = 16                                     -- la app reserva arriba la barra de menús
local function marca(gc)                           -- puntos ya puestos y lugar al que se ajusta el cursor
  if Z.r or H.tool == "sel" then return end
  local function p(q) if C then return C.p(q[1], q[2], q[3]) end return Z.p(q[1], q[2]) end
  gc:setPen("medium", "smooth")
  local hx, hy
  if H.hov then
    local a, b = C and 4 or RED and 5 or 4, C and 5 or RED and 6 or 5
    if H.hov[a] then hx, hy = H.hov[a], H.hov[b] else hx, hy = p(H.hov) end
  end
  gc:setColorRGB(225, 100, 0)
  if hx and #H.pts > 0 then
    local x, y = p(H.pts[#H.pts])
    if H.tool == "vent" then gc:drawRect(min(x, hx), min(y, hy), abs(hx - x), abs(hy - y)) else gc:drawLine(x, y, hx, hy) end
  end
  if hx and H.tool ~= "vent" then gc:drawArc(hx - 6, hy - 6, 12, 12, 0, 360) end
  gc:setColorRGB(0, 105, 230)
  for i = 1, #H.pts do local x, y = p(H.pts[i]); gc:fillArc(x - 4, y - 4, 8, 8, 0, 360) end
end
local resumen
local function dibujo()
  local gc = PIZARRA.nueva()
  local r = Z.pintar(gc, H)
  resumen = type(r) == "string" and r or nil
  if type(r) == "number" then resumen = nil end
  marca(gc)
  if APP.id == "porticos" and not Z.r and Z.v.ejes then   -- puntos de la cuadrícula a la que se ajusta el trazo
    local p = E.m.paso
    while p * Z.cam.s < 11 do p = p * 2 end
    local x0, y0 = Z.inv(0, ARR + AH); local x1, y1 = Z.inv(AW, ARR)
    local q = {}
    for i = math.ceil(x0 / p), floor(x1 / p) do for j = math.ceil(y0 / p), floor(y1 / p) do q[#q + 1] = i * p; q[#q + 1] = j * p end end
    if #q < 9000 then local pt = LISTA.de(); for i = 1, #q, 2 do local x, y = Z.p(q[i], q[i + 1]); pt[i], pt[i + 1] = floor(x * 10) / 10, floor(y * 10) / 10 end; table.insert(gc.L, 2, { "p", pt, "#c3ccd4" }) end
  end
  return gc.L
end

-- ------------------------------------------------------------ estado para la página
local function lista(t) local r = LISTA.de(); for i = 1, #t do r[i] = t[i] end return r end
local function dlg()
  local d = D.activo()
  if not d then return end
  local r = { id = id(d), tipo = d.kind, titulo = d.titulo, msg = d.msg, vista = d.vista and true or nil }
  if d.kind == "menu" then r.items, r.sel = lista(d.items), d.sel
  elseif d.kind == "form" then
    r.campos = LISTA.de()
    for i, f in ipairs(d.campos) do r.campos[i] = { id = tostring(f.id), etq = f.etq, tipo = f.tipo, val = f.buf, opt = f.opt, ops = f.opciones and lista(f.opciones), largo = f.largo, min = f.min } end
  else r.lineas = lista(d.lineas) end
  return r
end
local function vis()
  local w = W.activo()
  if not w then return end
  local r = { id = id(w), titulo = w.titulo, sel = w.sel, enter = w.al_enter and true or nil, tecla = w.tecla and true or nil, pest = LISTA.de() }
  for i, p in ipairs(w.pest) do r.pest[i] = p.nom end
  return r
end
local function casos()
  local r = LISTA.de()
  if RED then return r end
  for i = 1, #E.m.casos do r[i] = E.m.casos[i].nom end
  return r
end
local function fuentes(r)                           -- lo que se puede elegir para el resultado visible
  if FUENTES then local L, k = FUENTES.lista(r); if L then return L, k end end   -- lista propia de la app
  local L, k = LISTA.de(), nil
  if r.c and (not C or r.fuente == "caso") then
    for i = 1, #E.m.casos do L[i] = "Caso " .. E.m.casos[i].nom end
    for i = 1, #E.m.combos do L[#L + 1] = E.m.combos[i].nom end
    k = r.c
  elseif r.fuente == "modo" then
    for i = 1, E.mod.n do L[i] = string.format("Modo %d: T = %.4g s", i, E.mod.T[i]) end
    k = r.k
  elseif r.fuente == "sismo" or r.fuente == "est" then
    L[1], L[2] = "Sismo en X", E.m.tipo ~= "XZ" and "Sismo en Y" or nil
    k = r.d
  end
  return L, k
end
-- lo que la página muestra en "Diagrama": forma, valores y escala, en las unidades elegidas
local function cantidad(que) return que ~= "def" and (C and Z.UNI or Z.CANT)[que] or nil end
local function por_unidad(que) local c = cantidad(que); return c and U.factor(c) / U.factor("long") or 1 end
local function diagr()
  local r = Z.r
  if RED or not r then return end
  local que = r.que == "env" and r.campo or r.que
  if que ~= "def" and not cantidad(que) then return end
  local k, c = WEBD.clave(que, r), cantidad(que)
  local v = WEBD.hoy.k == k and WEBD.hoy.v or nil
  return { que = que, forma = WEBD.forma, val = WEBD.val, sombra = WEBD.sombra, fija = WEBD.esc[k] and true or false, v = v and v * por_unidad(que),
    u = c and k == que and U.etiqueta(c) or "", ul = U.lu, tam = r.f or 1 }
end
local function resultado()
  local r = Z.r
  if not r then return end
  local q = { que = r.que or r.t, fuente = r.fuente, f = r.f or 1, nodal = r.n, campo = r.campo }
  if RED then
    if not E.r then return end
    local mt = Z.MT[r.t]
    local a, b = Z.rango(r.t)
    q.tit = mt[1] .. (mt[2] and " (" .. U.et(mt[2]) .. ")" or "") .. " en los tramos, " .. (r.n == "p" and "presión" or "carga") .. " en los nudos"
    if a <= b then q.lo, q.hi, q.col = U.n(mt[2], a, 3), U.n(mt[2], b, 3), LISTA.de(); for i = 0, 4 do local c = Z.color(i, 0, 4); q.col[i + 1] = string.format("#%02x%02x%02x", c[1], c[2], c[3]) end end
    return q
  end
  if E.an or r.que == "env" then q.tit, q.sub = H.titulo() end
  if C then
    q.sub = resumen
    if r.fuente == "modo" then local p = E.mod.pm[r.k]; q.sub = string.format("Masa efectiva: X %.1f %%, Y %.1f %%", 100 * p[1], 100 * p[2]) end
    if r.que == "lam" then q.comp = r.comp end
  end
  q.fuentes, q.k = fuentes(r)
  q.dia = diagr()
  return q
end
local function cual()                               -- descripción de lo seleccionado
  local t = E.cuantos()
  if t ~= 1 then return end
  local n, k = E.lista("n")[1], E.lista(T2)[1]
  local m = E.m
  if RED then
    if n then return { "Nudo " .. m.nudos[n].nom, Pn.TIPN[m.nudos[n].t] } end
    local q = m.tramos[k]
    return { ({ tubo = "Tubo ", bomba = "Bomba ", turbina = "Turbina ", valvula = "Válvula " })[q.t] .. q.nom, q.t == "tubo" and "L = " .. U.t("long", q.L) .. ", D = " .. U.t("diam", q.D) or "" }
  end
  if n then
    local o = m.nudos[n]
    return { "Nudo " .. n, C and "(" .. U.len(o[1], 4) .. ", " .. U.len(o[2], 4) .. ", " .. U.len(o[3], 4) .. ") " .. U.lu or "(" .. U.len(o.x, 4) .. ", " .. U.len(o.y, 4) .. ") " .. U.lu }
  elseif k then
    local b = m.barras[k]
    local L
    if C then local p, q = m.nudos[b.i], m.nudos[b.j]; L = math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2) else L = M.L(m, k) end
    return { "Barra " .. k, m.secs[b.s].nom .. ", L = " .. U.len(L, 4) .. " " .. U.lu }
  end
  local l = E.lista("l")[1]
  return { (m.laminas[l].mem and "Losa " or "Lámina ") .. l, m.esps[m.laminas[l].e].nom }
end
local function est()
  local m = E.m
  local _, n, b, l = E.cuantos()
  local s = { nom = m.nom, ver = E.ver, tool = H.tool, pts = #H.pts, msg = H.msg, nn = #m.nudos, nb = #(m.tramos or m.barras), nl = m.laminas and #m.laminas, sel = { n = n, b = b, l = l or 0, cual = cual() },
    casos = casos(), caso = Z.caso, des = #E.atras > 0, reh = #E.adelante > 0, res = resultado(), calc = (E.an or E.r) and true or false, dlg = dlg(), vis = vis(), v = COPIA(Z.v), anim = H.anim and true or nil }
  if E.tarea then s.tarea = { txt = E.tarea.txt, av = max(0, min(1, E.avance or 0)) } end
  if RED then s.sub, s.inc, s.cond, s.uni = H.tipo, #m.inc, #m.cond, U.i > 0 and U.nombres[U.i] or "Combinadas"
  else s.uni = U.actual; s.sub = H.biela and "biela" or nil; s.carton = m.carton and true or nil end
  if C then
    s.sub, s.modo, s.plano, s.tipo, s.az = H.cer and "cer" or nil, C.modo, H.nombre_vista(), m.tipo, C.az
    if E.th then s.th = { dt = E.th.dt, n = E.th.n } end
  end
  return s
end
local function trabaja(ms)
  local t = os.clock()
  while E.tarea and (os.clock() - t) * 1000 < ms do E.seguir() end
end
local function sale(ms) trabaja(ms or 150); local L = dibujo(); local s = est(); s.L = L; return s end

-- ------------------------------------------------------------ acciones
local ABAJO = 0                                     -- franja que tapan los botones de la página
if C then                                           -- todo encuadre, también el de la app al abrir un modelo, deja libres el rótulo y los botones
  local enc = C.encuadrar
  function C.encuadrar(m)
    local x0, w, y0, h = C.x0, C.w, C.y0, C.h
    if C.modo ~= "3D" and AW > 250 then C.x0, C.w = x0 + 24, w - 48 end   -- lugar para los valores de las columnas de los bordes
    local techo = AW < 330 and AH > 190 and ABAJO > 0 and (C.modo == "3D" and 16 or 30) or 0       -- en el teléfono, el rótulo va arriba del dibujo
    C.y0, C.h = y0 + 14 + techo, h - 10 - techo - ABAJO
    enc(m)
    C.x0, C.w, C.y0, C.h = x0, w, y0, h
  end
end
local function encuadra()
  if C then H.size(AW + 18, AH + 31); C.encuadrar(E.m); return end
  local baja = RED and 24 or Z.r and AW < 600 and 20 or 0   -- en el teléfono el rótulo tapaba el valor más alto
  H.size(AW + 18, AH + 31 - ABAJO - baja)
  Z.encuadrar(); Z.mover(0, baja)
  H.size(AW + 18, AH + 31)
end
local puesto
function API.medida(w, h, ab)
  AW, AH, ABAJO = w, h, ab or 0
  H.size(w + 18, h + 31)
  if not puesto and w > 50 then puesto = true; encuadra() end
  return sale()
end
function API.encuadrar(ab) ABAJO = ab or ABAJO; encuadra(); return sale() end
function API.menu(g, it)
  if E.tarea then return sale() end
  for _, q in ipairs(H.menus) do
    if q[1] == g then for _, o in ipairs(q[2]) do if o[1] == it then W.cerrar(); D.cerrar(); H.msg = nil; o[2](); return sale() end end end
  end
  error("No existe la opción " .. g .. ", " .. it)
end
function API.menus() local r = {}; for _, q in ipairs(H.menus) do r[q[1]] = LISTA.de(); for i, o in ipairs(q[2]) do r[q[1]][i] = o[1] end end return r end
function API.toque(x, y, dedo)
  H.hov = nil
  local function va(a, b) H.mouseDown(a, b + ARR); if C then H.mouseUp() end end
  if not (Z.r or H.tool == "sel") then va(x, y); return sale() end
  local antes, r0 = COPIA(E.sel), Z.r
  local function nada() return not (W.activo() or D.activo()) and (r0 and true or E.cuantos() == 0) end
  va(x, y)
  if dedo and nada() and not (r0 and r0.li) then                 -- con el dedo se busca también alrededor
    for _, q in ipairs({ { 6, 1 }, { 11, 2 } }) do
      for i = 0, 7 do
        if nada() then E.sel = COPIA(antes); va(x + q[1] * math.cos(i * math.pi / 4), y + q[1] * math.sin(i * math.pi / 4)) end
      end
    end
  end
  return sale()
end
function API.donde(n) local o = E.m.nudos[n]; local x, y; if C then x, y = C.p(o[1], o[2], o[3]) else x, y = Z.p(o.x, o.y) end return { x = x, y = y - ARR } end
function API.cursor(x, y)
  local a = H.hov
  H.mouseMove(x, y + ARR)
  if H.hov == a then return end
  return { L = dibujo(), en = H.hov and not C and H.tool ~= "vent" and not RED and "(" .. U.len(H.hov[1], 5) .. ", " .. U.len(H.hov[2], 5) .. ") " .. U.lu or C and H.hov and "(" .. U.len(H.hov[1], 4) .. ", " .. U.len(H.hov[2], 4) .. ", " .. U.len(H.hov[3], 4) .. ") " .. U.lu or nil }
end
function API.suelta() H.pts, H.hov = {}, nil; return sale() end
function API.sel_nada() E.sin_sel(); H.msg = nil; return sale() end
function API.modelar() H.modelar(); H.tool, H.pts = "sel", {}; return sale() end
function API.arrastra(dx, dy) if C and C.modo == "3D" then C.girar(-dx * 0.7, dy * 0.7) elseif C then C.mover(dx, dy) else Z.mover(dx, dy) end return { L = dibujo() } end
function API.mueve(dx, dy) if C then C.mover(dx, dy) else Z.mover(dx, dy) end return { L = dibujo() } end
function API.zoom(f, x, y)
  x, y = x or AW / 2, (y or AH / 2) + ARR
  if C then C.zoom(f, x, y)
  else
    local c = Z.cam
    local s = max(0.5, min(20000, c.s * f)); f = s / c.s
    c.s, c.ox, c.oy = s, x + (c.ox - x) * f, y + (c.oy - y) * f
  end
  return { L = dibujo() }
end
function API.vista(m) H.vista(m); return sale() end
function API.plano(s) H.plano(s); return sale() end
function API.seguir() return sale(90) end
function API.cancelar() E.cancelar(); return sale() end
function API.caso(i)                                -- caso que se carga, o fuente del resultado visible
  local r = Z.r
  if r and FUENTES and FUENTES.elegir(i) then return sale() end
  if r and C and r.fuente ~= "caso" then
    local q = COPIA(r); q.fase = nil
    if r.fuente == "modo" then q.k = i else q.d = i end
    H.ver_res(q)
  elseif r and not r.c then return sale()
  else H.elegir_caso(); local d = D.activo(); if d then d.sel = i; D.enter() end end
  H.msg = nil
  return sale()
end
function API.escala(f) if Z.r then Z.r.f = max(0.05, min(40, f)) end local L = dibujo(); return { L = L, dia = diagr() } end
-- t = { forma, val, sombra } o { fija = true|false } o { v = escala fija, en las unidades que se ven }
function API.diagrama(t)
  for _, k in ipairs({ "forma", "val", "sombra" }) do if t[k] ~= nil then WEBD[k] = t[k] end end
  if t.val ~= nil and not C then Z.v.val = t.val end
  local r = Z.r
  local que = r and (r.que == "env" and r.campo or r.que)
  if que and (t.fija ~= nil or t.v) then
    local k, p = WEBD.clave(que, r), por_unidad(que)
    if t.fija == false then WEBD.esc[k] = nil
    else
      local v = t.v or WEBD.hoy.k == k and WEBD.hoy.v * p or nil
      if v and v > 0 and v < 1 / 0 then
        if not t.v then local b = 10 ^ (floor(math.log10(v)) - 1); v = floor(v / b + 0.5) * b end      -- parte del tamaño que se ve, con dos cifras
        WEBD.esc[k] = v / p
      end
    end
  end
  return sale()
end
function API.cuadro(t)                              -- animación: t en milisegundos
  local r = Z.r
  if not r or r.que ~= "def" then return end
  if r.fuente == "th" then r.i = floor(t / 1000 / E.th.dt) % E.th.n + 1; return { L = dibujo(), t = (r.i - 1) * E.th.dt } end
  r.fase = math.cos(2 * math.pi * t / 1900)
  return { L = dibujo() }
end
function API.quieto() if Z.r then Z.r.fase = nil; H.anim = nil end return sale() end
function API.lugar(s) if Z.r and Z.r.li then Z.r.s = max(0, min(Z.r.li.L, s * Z.r.li.L)) end return sale() end
function API.detalle_res() H.enter(); return sale() end

-- ------------------------------------------------------------ diálogos
local function llenar(v)
  local d = D.activo()
  if not d or d.kind ~= "form" then return end
  for i, f in ipairs(d.campos) do
    local x = v[i]
    if x ~= nil then if f.tipo == "opcion" then f.opt = max(1, min(#f.opciones, x)) else f.buf = tostring(x); f.fresh = false end end
  end
  d.msg = nil
  return d
end
function API.elige(i) local d = D.activo(); if d and d.kind == "menu" then d.sel = i; H.msg = nil; D.enter() end return sale() end
function API.acepta(v) if llenar(v) then H.msg = nil; D.enter() end return sale() end
function API.cierra() if D.activo() then D.esc() end return sale() end
function API.previa(v, w, h)
  local d = llenar(v)
  if not d or not d.vista then return end
  local gc = PIZARRA.nueva()
  local ok = pcall(d.vista, gc, 0, 0, w, h, d)
  return ok and { t = "dib", w = w, h = h, L = gc.L } or nil
end

-- ------------------------------------------------------------ panel de resultados
local num = W.num
local function txt(v) return type(v) == "number" and num(v) or tostring(v == nil and "" or v) end
local function bloques(L)
  local r = LISTA.de()
  for i = 1, table.maxn(L) do
    local b = L[i]
    if not b then
    elseif type(b) == "string" then if b ~= "" then r[#r + 1] = { t = "p", s = b } end
    elseif b.fig then local gc = PIZARRA.nueva(); b.fig(gc, 4, 0, 322); r[#r + 1] = { t = "dib", w = 330, h = b.h, L = gc.L }
    elseif b.t then r[#r + 1] = { t = "h", s = b.t }
    elseif b.mat then
      local m = { t = "tab", mat = true, cab = LISTA.de({ b.nom or "" }), filas = LISTA.de() }
      for j = 1, #b.mat[1] do m.cab[j + 1] = b.c and tostring(b.c[j]) or tostring(j) end
      for q = 1, #b.mat do
        local f = LISTA.de({ b.f and tostring(b.f[q]) or tostring(q) })
        for j = 1, #b.mat[q] do f[j + 1] = txt(b.mat[q][j]) end
        m.filas[q] = f
      end
      r[#r + 1] = m
    elseif b.cab then
      local m = { t = "tab", cab = LISTA.de(), filas = LISTA.de(), mal = LISTA.de() }
      for j = 1, #b.cab do m.cab[j] = tostring(b.cab[j]) end
      for q = 1, #b.filas do
        local f = LISTA.de()
        for j = 1, #b.cab do f[j] = txt(b.filas[q][j]) end
        m.filas[q] = f
        if b.filas[q].mal then m.mal[#m.mal + 1] = q - 1 end
      end
      r[#r + 1] = m
    end
  end
  return r
end
local function serie(g)
  local n, k = #g.y, g.k or 1
  local x, y = LISTA.de(), LISTA.de()
  local function px(i) return g.xs and g.xs[i] or (i - 1) * g.dx end
  if n > 1600 then                                  -- mínimo y máximo por tramo, para no perder picos
    local c = 700
    for q = 0, c - 1 do
      local a, b = floor(q * n / c) + 1, floor((q + 1) * n / c)
      local i0, i1 = a, a
      for i = a, b do if g.y[i] < g.y[i0] then i0 = i end; if g.y[i] > g.y[i1] then i1 = i end end
      if i0 > i1 then i0, i1 = i1, i0 end
      x[#x + 1], y[#y + 1] = px(i0), g.y[i0] * k
      if i1 ~= i0 then x[#x + 1], y[#y + 1] = px(i1), g.y[i1] * k end
    end
  else for i = 1, n do x[i], y[i] = px(i), g.y[i] * k end end
  local M2 = LISTA.de()
  for i, q in ipairs(g.marcas or {}) do M2[i] = { x = q[1], y = q[2] * k, s = q[3] or "", c = "#c0262d" } end
  local s = LISTA.de({ { x = x, y = y, c = "#2f6fd6" } })
  if g.y2 then                                      -- envolvente: curvas de máximos y mínimos
    local y2 = LISTA.de()
    for i = 1, n do y2[i] = g.y2[i] * k end
    s[1].nom, s[2] = "máx", { x = x, y = y2, c = "#c0262d", nom = "mín" }
  end
  return { t = "xy", s = s, marcas = M2, ex = g.ex, ey = g.ey }
end
function API.pestana(k)
  local w = W.activo()
  if not w then return end
  w.sel = max(1, min(#w.pest, k)); w.top, w.izq = 0, 0
  local p = w.pest[w.sel]
  if p.web then return { graf = DIBUJAR(require("ui.graf"), p.web, nil, nil, 640, 380) } end
  if p.pinta then
    local gc = PIZARRA.nueva()
    p.pinta(gc, 0, 0, 330, 210)
    return { graf = { t = "dib", w = 330, h = 210, L = gc.L }, toca = p.clic and true or nil }
  end
  if p.graf then p.g = p.g or p.graf(); return { graf = serie(p.g) } end
  return { L = bloques(p.bloques()) }
end
function API.toca_panel(x, y) local w = W.activo(); local p = w and w.pest[w.sel]; if p and p.clic then p.clic(x, y) end return w and API.pestana(w.sel) end
function API.mueve_panel(k) local w = W.activo(); local p = w and w.pest[w.sel]; if p and p.flecha then p.flecha(k) end return w and API.pestana(w.sel) end
function API.tecla_panel(c) W.charIn(c); return sale() end
function API.entra_panel() W.enter(); return sale() end
function API.cierra_panel() W.cerrar(); return sale() end

-- ------------------------------------------------------------ plantillas y ejemplos, con su miniatura
local function plantillas()
  local r = LISTA.de()
  if RED then for i, e in ipairs(M.ej) do r[i] = e[1] end else for i, p in ipairs(H.plantillas) do r[i] = p[1] end end
  return r
end
function API.plantilla(i)
  D.cerrar(); W.cerrar(); H.msg = nil
  if RED then H.modelar(); E.abrir(M.ejemplo(i)); H.tool, H.pts, H.ult = "sel", {}, nil; encuadra(); return sale() end
  if C then H.plantillas[i][2]() else H.menu_plantillas(); D.activo().sel = i; D.enter() end
  return sale()
end
function API.mini(i, w, h)
  local m0, abrir, atras, adel, sel, r0, caso, ver, v, msg = E.m, E.abrir, E.atras, E.adelante, E.sel, Z.r, Z.caso, E.ver, Z.v, H.msg
  local cam, w0, h0, a0 = COPIA(C or Z.cam), AW, AH, ABAJO
  local gc = PIZARRA.nueva()
  local ok, e = pcall(function()
    E.abrir = function(m) E.m = m end
    E.sel, Z.r, Z.caso, Z.v = { n = {}, b = {}, l = {}, t = {} }, nil, 1, { num = false, cargas = not C, ejes = false, sec = false, val = false, ray = true, datos = false, rej = false, cont = true }
    AW, AH, ABAJO = w, h, 0
    H.size(w + 18, h + 31)
    if RED then E.m = M.ejemplo(i)
    elseif C then H.plantillas[i][2](); if D.activo() then D.enter() end
    else local p = H.plantillas[i]; if p[2] then local d = D.form({ campos = p[2]() }); E.m = p[3](D.valores(d)) else E.m = p[3]() end end
    D.cerrar()
    if E.m.uni then E.m.cn = {} end                 -- puentes a escala: la carga, igual en todos, no cabe en la miniatura
    if C then E.ver = E.ver + 1e6; C.modo = E.m.tipo == "XZ" and "XZ" or "3D"; if C.modo == "XZ" then C.plano = 0 end; C.prep() end
    encuadra()
    if not C then local c = Z.cam; local f = 1.45; c.ox, c.oy, c.s = w / 2 + (c.ox - w / 2) * f, ARR + h / 2 + (c.oy - ARR - h / 2) * f, c.s * f 
    else                                            -- que el modelo llene la miniatura y quede centrado
      for _ = 1, 3 do
        local x0, x1, y0, y1 = 1 / 0, -1 / 0, 1 / 0, -1 / 0
        for _, o in ipairs(E.m.nudos) do local x, y = C.p(o[1], o[2], o[3]); x0, x1, y0, y1 = min(x0, x), max(x1, x), min(y0, y), max(y1, y) end
        local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        C.mover(w / 2 - cx, ARR + h / 2 - 2 - cy)
        C.zoom(min((w - 32) / max(x1 - x0, 1), (h - 26) / max(y1 - y0, 1)), w / 2, ARR + h / 2 - 2)
      end
    end
    Z.pintar(gc, H)
  end)
  E.m, E.abrir, E.atras, E.adelante, E.sel, Z.r, Z.caso, E.ver, Z.v, H.msg = m0, abrir, atras, adel, sel, r0, caso, ver, v, msg
  for k, x in pairs(cam) do (C or Z.cam)[k] = x end
  D.cerrar()
  AW, AH, ABAJO = w0, h0, a0
  H.size(w0 + 18, h0 + 31)
  if C then C.prep() end
  E.tarea = nil
  if not ok then error(e) end
  return { t = "dib", w = w, h = h, L = gc.L }
end

-- ------------------------------------------------------------ archivo
local function llano(t)                             -- las listas con huecos se guardan con sus índices
  if type(t) ~= "table" then return t end
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  local r, arr = {}, n == #t
  for k, v in pairs(t) do r[arr and k or tostring(k)] = llano(v) end
  return r
end
function API.guardar()
  local t = llano(E.exportar())
  t.app = APP.id
  t.cfg = { u = RED and COPIA(U.sel) or U.actual, v = COPIA(Z.v), caso = Z.caso }
  if not RED then t.cfg.dia = { forma = WEBD.forma, val = WEBD.val, sombra = WEBD.sombra, esc = COPIA(WEBD.esc) } end
  if C then t.cfg.modo, t.cfg.plano, t.cfg.az, t.cfg.el = C.modo, C.plano, C.az, C.el end
  return t
end
function API.abrir(t)
  if type(t) ~= "table" or t.app ~= APP.id or not E.importar(t) then error({ msg = "Este archivo no es de la App " .. APP.nom .. "." }) end
  Z.r, H.tool, H.pts, H.msg = nil, "sel", {}, nil
  D.cerrar(); W.cerrar()
  local c = type(t.cfg) == "table" and t.cfg or {}
  if RED then if type(c.u) == "table" then U.poner(c.u) end elseif c.u then U.set(c.u) end
  for k, v in pairs(c.v or {}) do Z.v[k] = v end
  if not RED and type(c.dia) == "table" then
    for _, k in ipairs({ "forma", "val", "sombra" }) do if c.dia[k] ~= nil then WEBD[k] = c.dia[k] end end
    WEBD.esc = {}
    for k, v in pairs(type(c.dia.esc) == "table" and c.dia.esc or {}) do if type(v) == "number" and v > 0 then WEBD.esc[k] = v end end
  end
  if APP.id == "porticos" then WEBD.val = Z.v.val end
  Z.caso = not RED and c.caso and E.m.casos[c.caso] and c.caso or 1
  if C then if Z.olvidar then Z.olvidar() end; C.modo, C.plano, C.az, C.el = c.modo or "3D", c.plano or 0, c.az or -55, c.el or 25; C.prep() end
  encuadra()
  return sale()
end
function API.inicio() return { plantillas = plantillas(), comp = C and lista({ Z.COMP[0], unpack(Z.COMP) }) or nil } end
