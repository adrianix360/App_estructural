-- ui/app.lua - Pantallas: inicio (familias y módulos) y módulo (datos, resultados, gráficos, memoria).
local T = require("ui.tema")
local D = require("ui.dialogo")
local U = require("ui.unidades")
local G = require("ui.graf")
local H = require("ui.hoja")
local X = require("core.modulos")
local R = require("core.reg")
local A = { fam = 1, sel = 1, foco = 1, mod = nil, tab = 1, fila = 1, d = {}, r = {}, est = {}, bib = {} }
local floor, max, min = math.floor, math.max, math.min
local SW, SH = 318, 212
local TABS = { "Datos", "Resultados", "Gráficos", "Memoria" }
local Y0 = 34
local zonas = {}
function A.size(w, h) SW, SH = w, h; D.size(w, h); A.hojas() end
local function pinta() platform.window:invalidate() end
A.pinta = pinta
local function copia(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = copia(v) end
  return c
end
local function cambio() if document and document.markChanged then document.markChanged() end end

-- ---------------------------------------------------------------- estado
local function datos() return A.d[A.mod.id] end
local function res() return A.r[A.mod.id] end
local function est()                                   -- vista por módulo: gráfico, zoom, lectura
  local e = A.est[A.mod.id]
  if not e then e = { g = 1, z = { k = 1, dx = 0, dy = 0 } }; A.est[A.mod.id] = e end
  return e
end
function A.hojas() for _, e in pairs(A.est) do e.hr, e.hm = nil, nil end end
local function sucio() A.r[A.mod.id] = nil; A.tarea = nil; local e = est(); e.hr, e.hm = nil, nil; cambio() end
local function visibles()
  local L, d = {}, datos()
  for _, c in ipairs(A.mod.datos) do if not c.si or c.si(d) then L[#L + 1] = c end end
  return L
end
local function cant(c, f) if type(c[3]) == "function" then return c[3](f) end; return c[3] end
local function valor(c, v, f)
  local q = cant(c, f)
  if type(q) == "table" then return q[v] or "?" end
  return U.n(q, v, 6)
end
function A.abrir(id)
  A.mod = X.m[id]
  if not A.d[id] then A.d[id] = X.defecto(A.mod) end
  A.tab, A.fila, A.ed, A.tb = 1, 1, nil, nil
  for i, f in ipairs(X.fam) do for k = 2, #f do if f[k] == id then A.fam, A.sel = i, k - 1 end end end
  A.foco = 2
  pinta()
end
function A.inicio() A.mod, A.ed, A.tb, A.tarea = nil, nil, nil, nil; pinta() end

-- ---------------------------------------------------------------- cálculo por partes
local t0 = 0
local function reloj() return timer and timer.getMilliSecCounter and timer.getMilliSecCounter() or 0 end
local function paso(f)
  A.avance = f or A.avance
  if reloj() - t0 > 80 then coroutine.yield() end
end
local function memoria(m, d, r)                        -- datos + procedimiento + comprobaciones
  local B = { { t = m.cod .. "  " .. m.nom } }
  if r.cab then B[#B + 1] = { k = "Resultado", v = r.cab } end
  B[#B + 1] = "Unidades: " .. U.nombres[U.i] .. "; γw = " .. U.t("peso", U.gw())
  B[#B + 1] = { t = "Datos" }
  for _, c in ipairs(m.datos) do
    if not c.si or c.si(d) then
      if c.tabla then
        local cab, F = {}, {}
        for i, q in ipairs(c.tabla) do local e = type(q[3]) == "string" and U.et(q[3]) or ""; cab[i] = q[2] .. (e ~= "" and " (" .. e .. ")" or "") end
        for i, f in ipairs(d[c[1]]) do
          F[i] = {}
          for k, q in ipairs(c.tabla) do F[i][k] = valor(q, f[q[1]], f) end
        end
        B[#B + 1] = c[2] .. ":"; B[#B + 1] = { cab = cab, filas = F }
      elseif type(c[3]) == "table" then B[#B + 1] = { k = c[2], v = c[3][d[c[1]]] }
      else B[#B + 1] = { k = c[2], v = U.t(c[3], d[c[1]], 6), n = c.desc } end
    end
  end
  for _, b in ipairs(r.mem) do B[#B + 1] = b end
  if #r.chk > 0 then
    B[#B + 1] = { t = "Comprobaciones" }
    for _, c in ipairs(r.chk) do B[#B + 1] = { chk = c[1], ok = c[2] } end
  end
  return B
end
function A.calcular(tab)
  local m = A.mod
  if not m then return end
  if A.ed and not A.fijar() then return end
  if A.r[m.id] then if tab then A.tab = tab end; pinta(); return end
  local d, r = copia(datos()), R.nuevo()
  A.avance = 0
  A.tarea = { id = m.id, co = coroutine.create(function() m.calc(d, r, paso) end), r = r, d = d, tab = tab }
  if timer then timer.start(0.02) end
  pinta()
end
function A.timer()
  local t = A.tarea
  if not t then if timer then timer.stop() end; return end
  t0 = reloj()
  local ok, e = coroutine.resume(t.co)
  if A.tarea ~= t then return end
  if not ok then
    A.tarea = nil
    D.aviso(type(e) == "table" and e.msg or "Error interno: " .. tostring(e), "No se pudo calcular")
  elseif coroutine.status(t.co) == "dead" then
    A.tarea = nil
    t.r.d = t.d
    A.r[t.id] = t.r
    local v = A.est[t.id]; if v then v.hr, v.hm = nil, nil end
    if t.tab then A.tab = t.tab end
  end
  if not A.tarea and timer then timer.stop() end
  pinta()
end

-- ---------------------------------------------------------------- edición
local INI = { ["-"] = 1, ["."] = 1, [","] = 1, ["("] = 1, ["+"] = 1, ["\226\136\146"] = 1, ["\226\136\154"] = 1, ["\207\128"] = 1 }
local function numerico(c) return c:match("^%d$") or INI[c] end
-- celda actual: definición, tabla que la contiene, cantidad
local function celda()
  if A.tb then
    local t = datos()[A.tb.c[1]]
    local f = t[A.tb.f]
    if not f then return end
    local q = A.tb.c.tabla[A.tb.k]
    return q, f, cant(q, f)
  end
  local c = visibles()[A.fila]
  if c and not c.tabla then return c, datos(), c[3] end
  return c
end
local function limites(c, x)
  if c.pos and x <= 0 then return "debe ser mayor que 0" end
  if c.min and x < c.min then return "debe ser al menos " .. U.n(type(c[3]) == "string" and c[3] or nil, c.min) end
  if c.max and x > c.max then return "debe ser a lo sumo " .. U.n(type(c[3]) == "string" and c[3] or nil, c.max) end
end
function A.fijar()
  local c, f, q = celda()
  local s = A.ed
  A.ed = nil
  if not s or not f then return true end
  local x = D.parse_num(s)
  if not x then D.aviso("«" .. s .. "» no es un número válido."); return false end
  x = U.int(q, x)
  local e = limites(c, x)
  if e then D.aviso(c[2] .. ": " .. e .. "."); return false end
  f[c[1]] = x
  sucio()
  return true
end
local function opcion(c, f, q, dir)
  f[c[1]] = (f[c[1]] - 1 + dir) % #q + 1
  sucio()
  A.fila = min(A.fila, #visibles())
end
local function elegir(c, f, q)
  D.menu({ titulo = c[2], items = q, sel = f[c[1]], elegir = function(i) f[c[1]] = i; sucio() end })
end

-- ---------------------------------------------------------------- dibujo
local function txt(gc, s, x, y) gc:drawString(s, floor(x), floor(y), "top") end
local function corta(gc, s, w)
  if gc:getStringWidth(s) <= w then return s end
  while #s > 1 and gc:getStringWidth(s .. "..") > w do s = s:gsub("[%z\1-\127\194-\244][\128-\191]*$", "") end
  return s .. ".."
end
local function zona(x, y, w, h, f) zonas[#zonas + 1] = { x, y, w, h, f } end
local function barra(gc, s, der)
  T.col(gc, 0, 70, 140); gc:fillRect(0, 0, SW, 17)
  T.fijo(gc, 255, 255, 255); gc:setFont("sansserif", "b", 9)
  local n = der and gc:getStringWidth(der) + 10 or 0
  txt(gc, corta(gc, s, SW - 12 - n), 6, 2)
  if der then txt(gc, der, SW - n + 4, 2) end
end
local function pie(gc, s)
  T.col(gc, 226, 229, 236); gc:fillRect(0, SH - 14, SW, 14)
  T.col(gc, 55, 55, 68); gc:setFont("sansserif", "r", 7)
  txt(gc, corta(gc, s, SW - 8), 4, SH - 12)
end
local function pintar_inicio(gc)
  barra(gc, "App Suelos II", U.nombres[U.i])
  local w1 = floor(SW * 0.47)
  for i, f in ipairs(X.fam) do
    local y = 20 + (i - 1) * 24
    if i == A.fam then T.col(gc, 0, 90, 190); gc:fillRect(3, y, w1 - 4, 22); T.fijo(gc, 255, 255, 255)
    else T.col(gc, 236, 238, 244); gc:fillRect(3, y, w1 - 4, 22); T.col(gc, 20, 20, 20) end
    gc:setFont("sansserif", "r", 9); txt(gc, corta(gc, i .. "  " .. f[1], w1 - 12), 8, y + 4)
    zona(3, y, w1 - 4, 22, function() A.fam, A.sel, A.foco = i, 1, 2 end)
  end
  local f = X.fam[A.fam]
  for k = 2, #f do
    local m, y = X.m[f[k]], 20 + (k - 2) * 34
    if k - 1 == A.sel and A.foco == 2 then T.col(gc, 205, 228, 255) else T.col(gc, 255, 255, 255) end
    gc:fillRect(w1 + 3, y, SW - w1 - 6, 32)
    T.col(gc, 150, 155, 170); gc:drawRect(w1 + 3, y, SW - w1 - 6, 32)
    T.col(gc, 0, 80, 160); gc:setFont("sansserif", "b", 9); txt(gc, corta(gc, m.nom, SW - w1 - 14), w1 + 7, y + 2)
    T.col(gc, 90, 90, 110); gc:setFont("sansserif", "r", 7)
    local l = D.ajustar(m.que, (SW - w1 - 14) * 1.28)
    txt(gc, corta(gc, l[1] or "", SW - w1 - 14), w1 + 7, y + 17)
    zona(w1 + 3, y, SW - w1 - 6, 32, function() A.abrir(f[k]) end)
  end
  pie(gc, "ENTER: abrir   1-7: tema   U: unidades   T: oscuro   H: guía")
end

local function pintar_datos(gc)
  local d, L = datos(), visibles()
  local y1, h = Y0, SH - 14 - Y0
  local w = A.mod.modelo and floor(SW * 0.56) or SW
  local nv = floor(h / 15)
  A.fila = max(1, min(A.fila, #L))
  A.arr = A.arr or 1
  if A.fila < A.arr then A.arr = A.fila elseif A.fila > A.arr + nv - 1 then A.arr = A.fila - nv + 1 end
  A.arr = max(1, min(A.arr, max(1, #L - nv + 1)))
  local vw = A.mod.modelo and 72 or 130
  gc:setFont("sansserif", "r", 9)
  for k = 0, nv - 1 do
    local i = A.arr + k
    local c = L[i]
    if not c then break end
    local y = y1 + k * 15
    local act = i == A.fila
    if act then T.col(gc, 205, 228, 255); gc:fillRect(0, y, w - 5, 15) end
    T.col(gc, 20, 20, 20)
    local e = type(c[3]) == "string" and U.et(c[3]) or ""
    local s = c[2] .. (e ~= "" and " (" .. e .. ")" or "")
    if c.tabla then
      txt(gc, corta(gc, c[2], w - vw - 12), 4, y + 1)
      T.col(gc, act and 0 or 225, act and 90 or 225, act and 190 or 232); gc:fillRect(w - vw - 5, y + 1, vw - 2, 13)
      if act then T.fijo(gc, 255, 255, 255) else T.col(gc, 20, 20, 20) end
      txt(gc, #d[c[1]] .. (#d[c[1]] == 1 and " fila  >" or " filas  >"), w - vw, y + 1)
    else
      txt(gc, corta(gc, s, w - vw - 10), 4, y + 1)
      T.col(gc, 255, 255, 255); gc:fillRect(w - vw - 5, y, vw - 2, 14)
      if act then T.col(gc, 0, 90, 190) else T.col(gc, 190, 190, 202) end
      gc:drawRect(w - vw - 5, y, vw - 2, 14)
      T.col(gc, 0, 0, 0)
      local v = act and A.ed and A.ed .. "|" or valor(c, d[c[1]], d)
      if type(c[3]) == "table" and act then v = "<" .. v .. ">" end
      txt(gc, corta(gc, v, vw - 5), w - vw - 2, y + 1)
    end
    zona(0, y, w - 5, 15, function()
      if A.ed and not A.fijar() then return end
      if A.fila == i then
        if c.tabla then A.tb = { c = c, f = 1, k = 1, izq = 1, arr = 1 } elseif type(c[3]) == "table" then elegir(c, d, c[3]) end
      else A.fila = i end
    end)
  end
  if #L > nv then
    local bh = max(10, floor(h * nv / #L))
    T.col(gc, 150, 155, 170); gc:fillRect(w - 4, y1 + floor((h - bh) * (A.arr - 1) / max(1, #L - nv)), 3, bh)
  end
  if A.mod.modelo then
    local g = G.nuevo(gc, w, Y0, SW - w, h)
    g.chico = true; g:letra(7)
    if not pcall(A.mod.modelo, g, d, res() and res().v) then g:txtp("Sin dibujo con estos datos", w + 8, Y0 + 60) end
    g:fin()
  end
  local c = L[A.fila]
  pie(gc, (c and c.desc and c.desc .. ".  " or "") .. (c and c.tabla and "ENTER: abrir tabla   " or c and type(c[3]) == "table" and "izq/der: cambiar   " or "") .. "ENTER o R: calcular   TAB: pestaña")
end
local function pintar_tabla(gc)
  local tb, F = A.tb, datos()[A.tb.c[1]]
  local cols = tb.c.tabla
  T.col(gc, 0, 80, 160); gc:setFont("sansserif", "b", 9); txt(gc, tb.c[2], 5, 19)
  local x, xs, i = 22, {}, tb.izq
  gc:setFont("sansserif", "r", 9)
  local function ancho(c)
    if c.an then return c.an end
    return max(44, gc:getStringWidth(c[2]) + 8, type(c[3]) == "string" and gc:getStringWidth(U.et(c[3])) + 8 or 0)
  end
  if tb.k < tb.izq then tb.izq = tb.k end
  while true do                                         -- que la columna activa quepa
    x, xs = 22, {}
    for k = tb.izq, #cols do local w = ancho(cols[k]); if x + w > SW - 6 then break end; xs[k] = { x, w }; x = x + w end
    if xs[tb.k] or tb.izq >= tb.k then break end
    tb.izq = tb.izq + 1
  end
  T.col(gc, 190, 218, 255); gc:fillRect(2, 34, x - 2, 26)
  T.col(gc, 20, 20, 20)
  for k, q in pairs(xs) do
    txt(gc, cols[k][2], q[1] + 3, 34)
    local e = type(cols[k][3]) == "string" and U.et(cols[k][3]) or type(cols[k][3]) == "function" and U.et(cant(cols[k], F[tb.f] or {})) or ""
    T.col(gc, 90, 90, 110); txt(gc, e, q[1] + 3, 46); T.col(gc, 20, 20, 20)
  end
  local nv = floor((SH - 14 - 62) / 15)
  if tb.f < tb.arr then tb.arr = tb.f elseif tb.f > tb.arr + nv - 1 then tb.arr = tb.f - nv + 1 end
  for r = tb.arr, min(#F, tb.arr + nv - 1) do
    local y = 61 + (r - tb.arr) * 15
    if r % 2 == 0 then T.col(gc, 236, 238, 244) else T.col(gc, 255, 255, 255) end
    gc:fillRect(2, y, x - 2, 15)
    T.col(gc, 120, 120, 132); txt(gc, tostring(r), 5, y + 1)
    for k, q in pairs(xs) do
      local c, act = cols[k], r == tb.f and k == tb.k
      if act then T.col(gc, 205, 228, 255); gc:fillRect(q[1], y, q[2], 15); T.col(gc, 0, 90, 190); gc:drawRect(q[1], y, q[2] - 1, 14) end
      T.col(gc, 20, 20, 20)
      local usa = not c.usa or c.usa(F[r])
      local v = act and A.ed and A.ed .. "|" or usa and valor(c, F[r][c[1]], F[r]) or "-"
      txt(gc, corta(gc, v, q[2] - 5), q[1] + 3, y + 1)
      zona(q[1], y, q[2], 15, function() if A.ed and not A.fijar() then return end; tb.f, tb.k = r, k end)
    end
  end
  if #F == 0 then T.col(gc, 90, 90, 110); txt(gc, "Sin filas. A: agregar una.", 24, 64) end
  local c = cols[tb.k]
  pie(gc, (c.desc and c.desc .. ".  " or "") .. "A: agregar fila   borrar: quitar fila" .. (type(c[3]) == "table" and "   ENTER: elegir" or "") .. "   ESC: volver")
end
local function vistas() return A.mod.vistas end
local function pintar_grafico(gc)
  local e, r = est(), res()
  e.g = max(1, min(e.g, #vistas()))
  local v = vistas()[e.g]
  T.col(gc, 226, 229, 236); gc:fillRect(0, 33, SW, 14)
  gc:setFont("sansserif", "r", 9); T.col(gc, 20, 20, 20)
  txt(gc, corta(gc, e.g .. "/" .. #vistas() .. "  " .. v[1], 175), 5, 33)
  if r.cab then gc:setFont("sansserif", "b", 9); T.col(gc, 20, 120, 40); local s = corta(gc, r.cab, 133); txt(gc, s, SW - 5 - gc:getStringWidth(s), 33) end
  zona(0, 33, SW, 14, function()
    local it = {}
    for i, q in ipairs(vistas()) do it[i] = q[1] end
    D.menu({ titulo = "Gráficos", items = it, sel = e.g, elegir = function(i) e.g = i; e.z = { k = 1, dx = 0, dy = 0 }; e.cur = nil end })
  end)
  local g = G.nuevo(gc, 0, 47, SW, SH - 14 - 47, e.z)
  g.cur = e.cur
  v[2](g, r.d, r.v)
  g:fin()
  zona(0, 47, SW, SH - 61, function(x) e.cur = max(0, min(1, (x - 40) / (SW - 48))) end)
  pie(gc, "arr/ab: gráfico  izq/der: leer  + -: zoom  8246: mover  0: ajustar")
end
local function pintar_modulo(gc)
  local m, r = A.mod, res()
  barra(gc, m.cod .. "  " .. m.nom, A.tarea and "CALCULANDO" or r and "RESUELTO" or "SIN CALCULAR")
  zona(0, 0, 40, 17, A.esc)
  if A.tb then pintar_tabla(gc); return end
  local x = 2
  gc:setFont("sansserif", "r", 9)
  for i, s in ipairs(TABS) do
    local w = gc:getStringWidth(s) + 12
    if i == A.tab then T.col(gc, 0, 90, 190); gc:fillRect(x, 18, w, 14); T.fijo(gc, 255, 255, 255)
    else T.col(gc, 226, 229, 236); gc:fillRect(x, 18, w, 14); T.col(gc, 20, 20, 20) end
    txt(gc, s, x + 6, 18)
    zona(x, 17, w, 16, function() A.ir(i) end)
    x = x + w + 2
  end
  if A.tab == 1 then
    local w = SW - x - 2
    T.col(gc, 0, 140, 50); gc:fillRect(x, 18, w, 14); T.fijo(gc, 255, 255, 255); txt(gc, corta(gc, "Calcular", w - 4), x + 4, 18)
    zona(x, 17, w, 16, function() A.calcular(2) end)
  end
  if A.tab == 1 then pintar_datos(gc); return end
  if not r then return end
  local e = est()
  if A.tab == 3 then pintar_grafico(gc); return end
  local S
  if A.tab == 2 then
    if not e.hr then
      local B = {}
      for _, b in ipairs(r.res) do B[#B + 1] = b end
      if #r.chk > 0 then B[#B + 1] = { t = "Comprobaciones" } end
      for _, c in ipairs(r.chk) do B[#B + 1] = { chk = c[1], ok = c[2] } end
      e.hr = H.nueva(B, SW)
    end
    S = e.hr
  else
    e.hm = e.hm or H.nueva(memoria(m, r.d, r), SW)
    S = e.hm
  end
  A.hoja = S
  H.pintar(gc, S, 0, 33, SW, SH - 14 - 33)
  zona(0, 33, SW, SH - 47, function(_, y) H.mover(S, y > SH / 2 and "down" or "up") end)
  pie(gc, "flechas: desplazar   TAB: pestaña   G: gráficos   ESC: datos")
end
function A.pintar(gc)
  zonas = {}
  T.col(gc, 247, 247, 252); gc:fillRect(0, 0, SW, SH)
  if A.mod then pintar_modulo(gc) else pintar_inicio(gc) end
  if A.tarea then
    local x, y = floor(SW / 2) - 80, floor(SH / 2) - 18
    T.col(gc, 255, 255, 255); gc:fillRect(x, y, 160, 36); T.col(gc, 0, 70, 140); gc:drawRect(x, y, 160, 36)
    gc:setFont("sansserif", "r", 9); T.col(gc, 20, 20, 20); txt(gc, "Calculando...  ESC: cancelar", x + 6, y + 3)
    gc:fillRect(x + 6, y + 22, floor(148 * max(0, min(1, A.avance or 0))), 7)
  end
  D.pintar(gc)
end

-- ---------------------------------------------------------------- órdenes
function A.ir(i)
  if A.ed and not A.fijar() then return end
  if i == 1 then A.tab = 1; pinta() else A.calcular(i) end
end
function A.unidades()
  D.menu({ titulo = "Unidades", items = U.nombres, sel = U.i, elegir = function(i)
    if A.ed and not A.fijar() then return end
    U.set(i); A.r = {}; A.hojas(); A.tab = 1; cambio()
  end })
end
function A.tema() T.poner(not T.oscuro); cambio(); pinta() end
function A.ejemplo() if A.mod then A.d[A.mod.id] = X.defecto(A.mod); A.ed, A.tb, A.fila, A.tab = nil, nil, 1, 1; sucio(); pinta() else D.aviso("Abra primero un módulo.") end end
function A.guardar()
  if not A.mod then D.aviso("Abra primero el módulo del caso."); return end
  if A.ed and not A.fijar() then return end
  D.form({ titulo = "Guardar caso", campos = { { id = "n", etq = "Nombre", tipo = "texto", valor = A.mod.cod .. " caso " .. (#A.bib + 1), largo = 24 } }, aceptar = function(v)
    if v.n == "" then return "Escriba un nombre" end
    A.bib[#A.bib + 1] = { n = v.n, m = A.mod.id, d = copia(datos()) }
    cambio()
    D.aviso("Caso guardado. Guarde el documento (ctrl S) para conservarlo.")
  end })
end
local function lista(tit, f)
  if #A.bib == 0 then D.aviso("No hay casos guardados."); return end
  local it = {}
  for i, b in ipairs(A.bib) do it[i] = b.n .. " (" .. X.m[b.m].cod .. ")" end
  D.menu({ titulo = tit, items = it, elegir = f })
end
function A.casos()
  lista("Abrir caso", function(i) local b = A.bib[i]; A.d[b.m] = X.completar(X.m[b.m], copia(b.d)); A.abrir(b.m); sucio() end)
end
function A.borrar_caso() lista("Borrar caso", function(i) table.remove(A.bib, i); cambio() end) end
function A.guia()
  D.texto("Guía rápida", { "Cada módulo abre con un ejemplo resuelto.", "1. En Datos, escriba el valor y ENTER.", "   En una opción use izquierda y derecha.",
    "   En una tabla, ENTER la abre; A agrega fila.", "2. Calcule con ENTER o R.", "3. TAB pasa por Resultados, Gráficos y", "   Memoria (el procedimiento completo).",
    "Teclas: G gráficos, M memoria, U unidades,", "T tema, E ejemplo, S guardar caso, O abrir.", "Los números aceptan 2*3, 1/3, (, ), ^ y √.", "ESC vuelve a la pantalla anterior." })
end
function A.acerca() D.aviso("App Suelos II v1.0. Mecánica de Suelos II para TI-Nspire CX II CAS. Elaborada por Adrián Castro Ramírez. Resultados de apoyo al estudio: verifíquelos antes de usarlos en un diseño.", "Acerca de") end

-- ---------------------------------------------------------------- eventos
local function letra(c)
  c = c:lower()
  if c == "u" then A.unidades() elseif c == "t" then A.tema() elseif c == "h" then A.guia() elseif c == "o" then A.casos()
  elseif A.mod then
    if c == "r" then A.calcular(2)
    elseif c == "g" then A.ir(3) elseif c == "m" then A.ir(4) elseif c == "d" then A.ir(1)
    elseif c == "e" then A.ejemplo() elseif c == "s" then A.guardar() end
  end
end
function A.charIn(c)
  if A.tarea then return end
  if not A.mod then
    local k = tonumber(c)
    if k and X.fam[k] then A.fam, A.sel, A.foco = k, 1, 2 else letra(c) end
  elseif A.tab == 1 then
    if A.ed then if #A.ed < 24 and (#c > 1 or c:find("[%d%.,%-%+/%*%^%(%)eEsqrtpi]")) then A.ed = A.ed .. c end
    else
      local q, f, u = celda()
      if A.tb and (c == "a" or c == "A") then A.agregar()
      elseif numerico(c) then
        if q and f and type(u) ~= "table" and not q.tabla then A.ed = c
        elseif q and f and type(u) == "table" and u[tonumber(c) or 0] then f[q[1]] = tonumber(c); sucio() end
      elseif c == " " and q and f and type(u) == "table" then opcion(q, f, u, 1)
      elseif not A.tb then letra(c) end
    end
  elseif A.tab == 3 then
    local z = est().z
    if c == "+" or c == "-" or c == "\226\136\146" then local k = c == "+" and 1.25 or 0.8; z.k, z.dx, z.dy = max(0.3, min(20, z.k * k)), z.dx * k, z.dy * k
    elseif c == "8" then z.dy = z.dy + 20 elseif c == "2" then z.dy = z.dy - 20 elseif c == "4" then z.dx = z.dx + 25 elseif c == "6" then z.dx = z.dx - 25
    elseif c == "0" or c == "5" then z.k, z.dx, z.dy = 1, 0, 0; est().cur = nil
    else letra(c) end
  else letra(c) end
  pinta()
end
function A.agregar()
  local t, F = A.tb, datos()[A.tb.c[1]]
  if #F >= (t.c.max or 30) then D.aviso("Esta tabla admite hasta " .. (t.c.max or 30) .. " filas."); return end
  local n = F[t.f] and copia(F[t.f]) or X.fila(t.c, t.c.nueva)
  table.insert(F, min(#F, t.f) + 1, n)
  t.f = #F == 1 and 1 or t.f + 1
  sucio()
end
function A.arrow(k)
  if A.tarea then return end
  if not A.mod then
    local n = #X.fam[A.fam] - 1
    if k == "right" then A.foco = 2 elseif k == "left" then A.foco = 1
    elseif A.foco == 1 then A.fam = (A.fam - 1 + (k == "down" and 1 or -1)) % #X.fam + 1; A.sel = 1
    else A.sel = (A.sel - 1 + (k == "down" and 1 or -1)) % n + 1 end
  elseif A.tb then
    if A.ed and not A.fijar() then return end
    local t, F = A.tb, datos()[A.tb.c[1]]
    if k == "up" then t.f = max(1, t.f - 1) elseif k == "down" then t.f = min(max(1, #F), t.f + 1)
    elseif k == "left" then t.k = max(1, t.k - 1) else t.k = min(#t.c.tabla, t.k + 1) end
  elseif A.tab == 1 then
    if A.ed and not A.fijar() then return end
    local n = #visibles()
    if k == "up" then A.fila = (A.fila - 2) % n + 1 elseif k == "down" then A.fila = A.fila % n + 1
    else local c = visibles()[A.fila]; if type(c[3]) == "table" then opcion(c, datos(), c[3], k == "right" and 1 or -1) end end
  elseif A.tab == 3 then
    local e = est()
    if k == "up" or k == "down" then e.g = (e.g - 1 + (k == "down" and 1 or -1)) % #vistas() + 1; e.cur = nil; e.z = { k = 1, dx = 0, dy = 0 }
    else e.cur = max(0, min(1, (e.cur or 0.5) + (k == "right" and 0.02 or -0.02))) end
  elseif A.hoja then H.mover(A.hoja, k) end
  pinta()
end
function A.enter()
  if A.tarea then return end
  if not A.mod then
    if A.foco == 1 then A.foco = 2 else A.abrir(X.fam[A.fam][A.sel + 1]) end
  elseif A.tb then
    local t, F = A.tb, datos()[A.tb.c[1]]
    local c, f, q = celda()
    if A.ed then
      if A.fijar() then
        if t.k < #t.c.tabla then t.k = t.k + 1 elseif t.f < #F then t.f, t.k = t.f + 1, 1 end
      end
    elseif f and type(q) == "table" then elegir(c, f, q)
    elseif t.k < #t.c.tabla then t.k = t.k + 1 elseif t.f < #F then t.f, t.k = t.f + 1, 1 end
  elseif A.tab == 1 then
    local c = visibles()[A.fila]
    if A.ed then if A.fijar() then A.fila = min(#visibles(), A.fila + 1) end
    elseif c and c.tabla then A.tb = { c = c, f = 1, k = 1, izq = 1, arr = 1 }
    else A.calcular(2) end
  elseif A.tab == 2 then A.ir(3) elseif A.tab == 3 then A.ir(4) end
  pinta()
end
function A.esc()
  if A.tarea then A.tarea = nil; if timer then timer.stop() end
  elseif A.ed then A.ed = nil
  elseif A.tb then A.tb = nil
  elseif A.mod and A.tab > 1 then A.tab = 1
  elseif A.mod then A.inicio()
  elseif A.foco == 2 then A.foco = 1 end
  pinta()
end
function A.tabk()
  if A.tarea then return end
  if not A.mod then A.foco = 3 - A.foco
  elseif A.tb then A.arrow("right"); return
  else A.ir(A.tab % 4 + 1) end
  pinta()
end
function A.borrar()
  if A.tarea or not A.mod or A.tab ~= 1 then return end
  if A.ed then A.ed = A.ed:gsub("[%z\1-\127\194-\244][\128-\191]*$", ""); if A.ed == "" then A.ed = nil end
  elseif A.tb then
    local F = datos()[A.tb.c[1]]
    if #F > (A.tb.c.min or 1) then table.remove(F, A.tb.f); A.tb.f = max(1, min(A.tb.f, #F)); sucio()
    else D.aviso("La tabla necesita al menos " .. (A.tb.c.min or 1) .. (A.tb.c.min == nil and " fila." or " filas.")) end
  end
  pinta()
end
function A.mouseDown(x, y)
  if A.tarea then return end
  for i = #zonas, 1, -1 do
    local z = zonas[i]
    if x >= z[1] and x < z[1] + z[3] and y >= z[2] and y < z[2] + z[4] then z[5](x, y); break end
  end
  pinta()
end

function A.exportar() return { v = 1, d = copia(A.d), bib = copia(A.bib), u = U.i, osc = T.oscuro, mod = A.mod and A.mod.id } end
function A.importar(t)
  if type(t) ~= "table" then return end
  A.d, A.r, A.est, A.bib, A.tarea = {}, {}, {}, {}, nil
  U.set(t.u); T.poner(t.osc)
  for id, g in pairs(type(t.d) == "table" and t.d or {}) do if X.m[id] then A.d[id] = X.completar(X.m[id], g) end end
  for _, b in ipairs(type(t.bib) == "table" and t.bib or {}) do if X.m[b.m] then A.bib[#A.bib + 1] = copia(b) end end
  if t.mod and X.m[t.mod] then A.abrir(t.mod) else A.inicio() end
end
return A
