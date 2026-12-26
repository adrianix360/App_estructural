-- ui/app.lua - Pantallas: inicio (familias), lista de modulos, modulo (Datos, Resultados, Grafico, Memoria),
-- e informe. Todo se maneja con flechas, ENTER, TAB, ESC o el touchpad.
local M = require("core.modulos")
local U = require("core.unid")
local T = require("ui.tema")
local D = require("ui.dialogo")
local G = require("ui.grafico")
local V = require("ui.figura")
local N = U.N
local A = { pant = "inicio", foco = 1, teoria = true }
local floor, min, max = math.floor, math.min, math.max
local W, H = 318, 212
local VER = "1.0"

local function pintar() if platform and platform.window then platform.window:invalidate() end end
A.repintar = pintar
local function cambio() if document and document.markChanged then document.markChanged() end end
function A.size(w, h) W, H = w, h; D.size(w, h); A.lin = nil end

-- ------------------------------------------------------------- texto
local function font(gc, e, t) gc:setFont("sansserif", e, t) end
local function corta(gc, s, w)
  if gc:getStringWidth(s) <= w then return s end
  while #s > 1 and gc:getStringWidth(s .. "..") > w do s = s:gsub("[%z\1-\127\194-\244][\128-\191]*$", "") end
  return s .. ".."
end
local function partir(gc, s, w)
  local out, l = {}, ""
  for p in s:gmatch("%S+") do
    local q = l == "" and p or l .. " " .. p
    if gc:getStringWidth(q) <= w then l = q
    else
      if l ~= "" then out[#out + 1] = l end
      -- una palabra mas ancha que la pantalla se corta
      while gc:getStringWidth(p) > w do
        local a = p
        while gc:getStringWidth(a) > w do a = a:gsub("[%z\1-\127\194-\244][\128-\191]*$", "") end
        if a == "" then break end
        out[#out + 1] = a; p = p:sub(#a + 1)
      end
      l = p
    end
  end
  if l ~= "" or #out == 0 then out[#out + 1] = l end
  return out
end

-- ------------------------------------------------------------- estado del modulo abierto
local PEST = { "Datos", "Resultados", "Figura", "Memoria" }
local function mod() return M.por[A.id] end
local function dat() return M.d(A.id) end
local function res()
  if not A.R then
    local ok, r = pcall(M.calcular, A.id)
    if not ok then
      A.fallo = r
      r = require("core.res").nuevo(M.unidades(dat().u)); r:error("No se pudo calcular con estos datos: revise los valores")
    end
    A.R = r
  end
  return A.R
end
A.res = res
local function sucio() A.R, A.lin, A.fil = nil, nil, nil; A.buf = nil; cambio() end

-- filas de la pestana Datos: campos y tablas en una sola lista
local function filas()
  if A.fil then return A.fil end
  local m, d = mod(), dat()
  local C, c = M.campos(m, d)
  local L = { { k = "uni" } }
  for _, f in ipairs(C) do L[#L + 1] = { k = "campo", f = f } end
  for _, t in ipairs(m.tablas) do
    if not t.si or t.si(c) then
      local cols = {}
      for _, q in ipairs(t.cols) do if not q.si or q.si(c) then cols[#cols + 1] = q end end
      L[#L + 1] = { k = "cab", t = t, cols = cols, c = c }
      local n = t.filas and #t.filas or 0
      if not t.filas then
        for i, r in pairs(d.t[t.id] or {}) do if next(r) then n = max(n, i) end end
        n = min(n + 1, 30)
      end
      for i = 1, n do L[#L + 1] = { k = "fila", t = t, cols = cols, i = i } end
    end
  end
  A.fil = L
  return L
end
local function celda() local l = filas()[A.fi]; if l and l.k == "fila" then return l, l.cols[min(A.co, #l.cols)] end; return l end
local function valor(l, q)
  local d = dat()
  if l.k == "campo" then local v = d.c[l.f.id]; if v == nil then v = M.defecto(l.f, d) end; return v end
  if l.k == "fila" then local r = (d.t[l.t.id] or {})[l.i]; return r and r[q.id] end
end
local function poner(l, q, v)
  local d = dat()
  if l.k == "campo" then d.c[l.f.id] = v
  elseif l.k == "fila" then
    d.t[l.t.id] = d.t[l.t.id] or {}
    local r = d.t[l.t.id][l.i] or {}
    r[q.id] = v; d.t[l.t.id][l.i] = next(r) and r or nil
  end
end
-- acepta lo escrito; false si no es un numero
local function aceptar()
  if not A.buf then return true end
  local l, q = celda()
  local s = A.buf
  if s:gsub("%s", "") == "" then poner(l, q, nil); sucio(); return true end
  local v = D.parse_num(s)
  if not v then A.msg = "«" .. s .. "» no es un número válido"; pintar(); return false end
  local fq = q or l.f
  if v < 0 and not fq.neg and not (fq.min and fq.min < 0) then A.msg = "Este dato no puede ser negativo"; pintar(); return false end
  poner(l, q, v); dat().ej = nil; sucio()
  return true
end

local function visible() -- mantiene la fila activa a la vista
  local alto = floor((H - 53) / 16)
  if A.fi < A.top then A.top = A.fi end
  if A.fi > A.top + alto - 1 then A.top = A.fi - alto + 1 end
  if A.fi <= 3 and A.fi <= alto then A.top = 1 end
end
local function mover(d)
  if not aceptar() then return end
  local L = filas()
  local i = A.fi
  repeat i = i + d until not L[i] or L[i].k ~= "cab"
  if L[i] then A.fi = i end
  visible(); A.msg = nil; pintar()
end

-- ------------------------------------------------------------- navegacion
function A.abrir(id)
  if not aceptar() then return end
  A.volver = A.pant ~= "modulo" and A.pant or A.volver
  A.id, A.pant, A.pe, A.fi, A.co, A.top, A.buf, A.msg = id, "modulo", 1, 2, 1, 1, nil, nil
  A.R, A.lin, A.fil, A.guia, A.y, A.gi = nil, nil, nil, nil, 0, 1
  local L = filas(); if L[2] and L[2].k == "cab" then A.fi = 3 end
  pintar()
end
function A.ir(p) A.pant, A.foco, A.lin, A.y, A.msg, A.buf = p, 1, nil, 0, nil, nil; pintar() end
local function pestana(k)
  if not aceptar() then return end
  A.pe = (k - 1) % 4 + 1; A.lin, A.y, A.msg = nil, 0, nil; pintar()
end
A.pestana = pestana
local function lista()
  if A.pant == "inicio" then return 10 end
  if A.pant == "familia" then return #M.fam[A.fam].mods end
end
local function elegir(i)
  if A.pant == "inicio" then
    A.fam = i; if #M.fam[i].mods == 1 then A.abrir(M.fam[i].mods[1].id) else A.ir("familia") end
  elseif A.pant == "familia" then local m = M.fam[A.fam].mods[i]; if m then A.abrir(m.id) end end
end

-- ------------------------------------------------------------- acciones
function A.opciones()
  D.form{ titulo = "Opciones", campos = {
    { id = "osc", etq = "Tema", tipo = "opcion", valor = T.oscuro and 2 or 1, opciones = { "Claro", "Oscuro" } },
    { id = "teo", etq = "Memoria", tipo = "opcion", valor = A.teoria and 1 or 2, opciones = { "Con explicación", "Breve" } },
    { id = "g", etq = "Gravedad g (m/s²)", valor = U.g0, min = 9, max = 11 } },
    aceptar = function(v) T.poner(v.osc == 2); A.teoria = v.teo == 1; U.g0 = v.g; A.R, A.lin = nil, nil; cambio(); pintar() end }
end
-- unidades de todo el modulo
function A.sistema()
  if A.pant ~= "modulo" or not aceptar() then return end
  local m, it, sel = mod(), {}, 1
  for i, s in ipairs(m.sis) do it[i] = U.get(s).nom; if s == dat().u then sel = i end end
  D.menu{ titulo = "Unidades (los datos se convierten)", items = it, sel = sel, ancho = 270, elegir = function(i) M.cambiar_unidades(m, dat(), m.sis[i]); sucio(); pintar() end }
end
-- unidad del dato activo; en la fila de unidades o en una tabla, las de todo el modulo
function A.unidades()
  if A.pant ~= "modulo" or not aceptar() then return end
  local l = A.pe == 1 and filas()[A.fi]
  local f = l and l.k == "campo" and l.f
  local L = f and f.dim and f.tipo ~= "opcion" and U.uds[f.dim]
  if not L then return A.sistema() end
  local it, sel, act = {}, 1, M.unidad(f, dat())
  for i, q in ipairs(L) do it[i] = q[1]; if q[1] == act then sel = i end end
  it[#it + 1] = "Cambiar las de todo el módulo"
  D.menu{ titulo = f.etq, items = it, sel = sel, ancho = 270, elegir = function(i)
    if not L[i] then return A.sistema() end
    M.cambiar_unidad(f, dat(), L[i][1]); sucio(); pintar() end }
end
local function con_permiso(txt, fn)
  if M.vacio(A.id) or dat().ej then return fn() end
  D.menu{ titulo = txt, msg = "Se reemplazan los datos que escribió en este módulo.", items = { "Sí, reemplazar", "No, dejarlos" }, sel = 2, elegir = function(i) if i == 1 then fn() end end }
end
function A.ejemplo()
  if A.pant ~= "modulo" then return end
  A.buf = nil
  local it = {}
  for i, e in ipairs(mod().ejemplos) do it[i] = e.nom end
  D.menu{ titulo = "Ejemplos", items = it, ancho = 290, elegir = function(i)
    con_permiso("Cargar ejemplo", function() M.cargar_ejemplo(A.id, i); sucio(); A.fi, A.co, A.top = 1, 1, 1; mover(1); pintar() end) end }
end
function A.borrar()
  if A.pant ~= "modulo" then return end
  A.buf = nil
  con_permiso("Borrar los datos", function() local u = dat().u; M.datos[A.id] = nil; dat().u = u; sucio(); A.fi, A.co, A.top = 1, 1, 1; mover(1); pintar() end)
end
function A.ayuda()
  local m = A.pant == "modulo" and mod()
  local l = {}
  local function p(s) for _, x in ipairs(D.ajustar(s, 270)) do l[#l + 1] = x end end
  if m and m.ayuda then p(m.ayuda); l[#l + 1] = "" end
  p("ENTER: aceptar y pasar al siguiente dato"); p("TAB: Datos, Resultados, Gráfico, Memoria"); p("Flechas: moverse; en una opción, izquierda y derecha la cambian")
  p("En los datos puede escribir operaciones: 3*2.65, 18.5/9.81, √(2)"); p("BORRAR: vaciar el dato"); p("ESC: volver")
  l[#l + 1] = ""
  p("Hallar: elija qué dato busca. Ese dato sale de la lista y en su lugar se escribe el resultado que ya se conoce.")
  p("U: unidad del dato activo (kPa, psi, mca, L/s...) o de todo el módulo. El número se convierte.")
  p("Letras: E ejemplo, U unidades, X borrar datos, I informe, O opciones, H ayuda")
  p("Figura: arriba y abajo pasan a los gráficos; + y − acercan, y con la figura acercada las flechas la mueven. En un gráfico, izquierda y derecha leen la curva.")
  l[#l + 1] = ""
  p("Los datos con * son obligatorios. El estado dice RESUELTO, FALTA DATO o INCOMPATIBLE.")
  D.texto("Ayuda, App Fluidos I " .. VER, l)
end

-- ------------------------------------------------------------- contenido con desplazamiento
-- bloques: { tit } { sim, val, uni, desc } { cab, filas } { par, est }
local function b_res(R)
  local B = {}
  local e = R:estado()
  B[1] = { estado = e, txt = R.mal or #R.faltan > 0 and "Falta " .. table.concat(R.faltan, "; ") .. "." or R.titular or "" }
  if R.sugerir then B[#B + 1] = { par = R.sugerir, est = "verde" } end
  if not R.mal then
    for _, s in ipairs(R.sec) do
      if s.t then B[#B + 1] = { tit = s.t } elseif s.nota then B[#B + 1] = { par = s.nota, est = "gris" } else B[#B + 1] = s end
    end
    if #R.comp > 0 then B[#B + 1] = { tit = "Comprobaciones" }; for _, c in ipairs(R.comp) do B[#B + 1] = { comp = c } end end
  end
  return B
end
local function b_mem(R, B)
  if #R.mem == 0 or R.mal then B[#B + 1] = { par = R.mal or "La memoria aparece cuando el módulo tenga los datos necesarios.", est = "gris" } end
  if R.mal then return end
  for _, m in ipairs(R.mem) do
    if m.k == "paso" then B[#B + 1] = { tit = m.s, linea = true } elseif m.k == "teo" then if A.teoria then B[#B + 1] = { par = m.s, est = "gris" } end
    elseif m.k == "form" then B[#B + 1] = { par = m.s, est = "form" } elseif m.k == "sus" then B[#B + 1] = { par = m.s, est = "sus" } else B[#B + 1] = m end
  end
end
local function b_datos(id, B)
  local m, d = M.por[id], M.d(id)
  local C, c = M.campos(m, d)
  for _, f in ipairs(C) do
    local v = d.c[f.id]; if v == nil then v = M.defecto(f, d) end
    if f.tipo == "opcion" then v = f.ops[v or 1] end
    if v ~= nil then B[#B + 1] = { sim = "", ancho = true, val = type(v) == "number" and N(v) or v, uni = f.dim and M.unidad(f, d) or "", desc = f.etq } end
  end
  for _, t in ipairs(m.tablas) do
    if not t.si or t.si(c) then
      local cab, fil = { "" }, {}
      for _, q in ipairs(t.cols) do if not q.si or q.si(c) then cab[#cab + 1] = q.etq end end
      local ks = {}
      for i in pairs(d.t[t.id] or {}) do ks[#ks + 1] = i end
      table.sort(ks)
      for _, i in ipairs(ks) do
        local r = { t.filas and t.filas[i]:match("^(.-)  ") or (t.fila or "Fila") .. " " .. i }
        for _, q in ipairs(t.cols) do if not q.si or q.si(c) then local v = d.t[t.id][i][q.id]; r[#r + 1] = v and N(v) or "" end end
        fil[#fil + 1] = r
      end
      if #fil > 0 then B[#B + 1] = { cab = cab, filas = fil } end
    end
  end
end
function A.informe()
  if not aceptar() then return end
  local m, R, B = mod(), res(), {}
  B[1] = { centro = "MEMORIA DE CÁLCULO" }
  B[2] = { centro2 = m.nom, desc = R:estado() .. (R.titular and not R.mal and " · " .. R.titular or "") }
  B[3] = { tit = "1. DATOS", linea = true }; b_datos(A.id, B)
  B[#B + 1] = { tit = "2. PROCEDIMIENTO", linea = true }; b_mem(R, B)
  B[#B + 1] = { tit = "3. RESULTADOS", linea = true }; for _, b in ipairs(b_res(R)) do B[#B + 1] = b end
  A.vinf = A.pant; A.pant = "informe"; A.binf = B; A.lin, A.y, A.xo = nil, 0, 0; pintar()
end

-- acomoda los bloques en lineas con su altura (necesita gc para medir)
local ESTI = { gris = { 90, 90, 110 }, verde = { 0, 140, 50 }, form = { 0, 80, 160 }, sus = { 20, 20, 20 } }
local function armar(gc, B, w)
  local L, y = {}, 2
  local function pon(l, h) l.y, l.h = y, h; L[#L + 1] = l; y = y + h end
  for _, b in ipairs(B) do
    if b.estado then
      font(gc, "b", 9); local t = partir(gc, b.txt, w - 14)
      pon({ k = "estado", e = b.estado, t = t }, 19 + #t * 13)
    elseif b.centro then pon({ k = "centro", s = b.centro }, 20)
    elseif b.centro2 then y = y + 6; pon({ k = "centro2", s = b.centro2, d = b.desc }, 32)
    elseif b.tit then y = y + 4; font(gc, "b", 9); local t = partir(gc, b.tit, w - 12); for i, s in ipairs(t) do pon({ k = "tit", s = s, linea = b.linea and i == #t }, i == #t and 15 or 13) end
    elseif b.par then
      font(gc, "r", 9)
      local ind = b.est == "sus" and 12 or 4
      local t = partir(gc, b.par, w - ind - 8)
      for i, s in ipairs(t) do pon({ k = "par", s = s, est = b.est, x = ind + (i > 1 and b.est == "sus" and 8 or 0) }, 13) end
    elseif b.comp then
      font(gc, "r", 9); for i, s in ipairs(partir(gc, b.comp.txt, w - 24)) do pon({ k = "comp", s = s, c = b.comp.c, pri = i == 1 }, 13) end
    elseif b.val then
      font(gc, "r", 9)
      local v = b.val .. (b.uni ~= "" and " " .. b.uni or "")
      if b.ancho then pon({ k = "ancho", v = v, d = b.desc, x2 = min(184, w - 10 - gc:getStringWidth(v)) }, 13)
      else
        local x1 = 66
        local x2 = max(170, x1 + gc:getStringWidth(v) + 8)
        local d = b.desc and partir(gc, b.desc, w - x2 - 4) or {}
        if x2 > 235 or #d > 2 then pon({ k = "dato", s = b.sim, v = v }, 13); for _, s in ipairs(partir(gc, b.desc or "", w - x1 - 6)) do if s ~= "" then pon({ k = "dato", s = "", v = "", d = s, x2 = x1 }, 13) end end
        else pon({ k = "dato", s = b.sim, v = v, d = d[1], x2 = x2 }, 13); if d[2] then pon({ k = "dato", s = "", v = "", d = d[2], x2 = x2 }, 13) end end
      end
    elseif b.cab then
      font(gc, "r", 9)
      local x, an = { 4 }, 0
      for c = 1, #b.cab do
        local m = gc:getStringWidth(b.cab[c])
        for _, f in ipairs(b.filas) do m = max(m, gc:getStringWidth(tostring(f[c] or ""))) end
        x[c + 1] = x[c] + m + 9
      end
      an = x[#x]
      local ex = max(0, min(14, floor((w - 6 - an) / #b.cab)))       -- reparte lo que sobra
      for c = 2, #x do x[c] = x[c] + ex * (c - 1) end
      y = y + 2
      pon({ k = "fila", f = b.cab, x = x, cab = true }, 14)
      for i, f in ipairs(b.filas) do pon({ k = "fila", f = f, x = x, par = i % 2 == 0, mal = f.mal }, 13) end
      L.an = max(L.an or 0, x[#x])
      y = y + 3
    end
  end
  L.alto = y + 4
  return L
end
local CE = { RESUELTO = { 0, 140, 50 }, ["FALTA DATO"] = { 225, 100, 0 }, INCOMPATIBLE = { 200, 0, 0 } }
local function dibujar(gc, L, y0, h)
  A.vis = h
  A.y = max(0, min(A.y, max(0, L.alto - h)))
  A.xo = max(0, min(A.xo or 0, max(0, (L.an or 0) - W + 8)))
  gc:clipRect("set", 0, y0, W, h)
  for i = 1, #L do
    local l = L[i]
    local y = y0 + l.y - A.y
    if y + l.h > y0 and y < y0 + h then
      if l.k == "estado" then
        local c = CE[l.e]
        T.col(gc, 236, 238, 244); gc:fillRect(4, y, W - 12, l.h - 3); T.fijo(gc, c[1], c[2], c[3]); gc:fillRect(4, y, 4, l.h - 3)
        font(gc, "b", 9); T.fijo(gc, c[1], c[2], c[3]); gc:drawString(l.e, 13, y + 2, "top")
        T.col(gc, 20, 20, 20); for k, s in ipairs(l.t) do gc:drawString(s, 13, y + 2 + k * 13, "top") end
      elseif l.k == "centro" then font(gc, "b", 12); T.col(gc, 0, 80, 160); gc:drawString(l.s, floor((W - gc:getStringWidth(l.s)) / 2), y, "top")
      elseif l.k == "centro2" then
        T.col(gc, 0, 70, 140); gc:fillRect(4, y, W - 12, 2); font(gc, "b", 10); T.col(gc, 20, 20, 20); gc:drawString(l.s, 6, y + 3, "top")
        font(gc, "r", 9); T.col(gc, 90, 90, 110); local s = l.d; while gc:getStringWidth(s) > W - 16 and s:find(";") do s = s:gsub(";[^;]*$", "") end; gc:drawString(corta(gc, s, W - 16), 6, y + 17, "top")
      elseif l.k == "tit" then font(gc, "b", 9); T.col(gc, 0, 80, 160); gc:drawString(l.s, 4, y, "top"); if l.linea then gc:drawLine(4, y + 13, W - 9, y + 13) end
      elseif l.k == "par" then
        local c = ESTI[l.est]
        if l.est == "form" then T.col(gc, 225, 235, 250); gc:fillRect(4, y, W - 12, 13); T.col(gc, 0, 90, 190); gc:fillRect(4, y, 2, 13) end
        font(gc, "r", 9); T.col(gc, c[1], c[2], c[3]); gc:drawString(l.s, l.x + (l.est == "form" and 5 or 0), y, "top")
      elseif l.k == "comp" then
        if l.pri then
          if l.c == true then T.col(gc, 0, 140, 50); gc:setPen("medium", "smooth"); gc:drawPolyLine({ 6, y + 7, 9, y + 10, 14, y + 3 }); gc:setPen("thin", "smooth")
          elseif l.c == false then T.col(gc, 200, 0, 0); gc:setPen("medium", "smooth"); gc:drawLine(6, y + 3, 13, y + 10); gc:drawLine(6, y + 10, 13, y + 3); gc:setPen("thin", "smooth")
          else T.col(gc, 120, 120, 132); gc:drawRect(6, y + 3, 7, 7) end
        end
        font(gc, "r", 9); if l.c == false then T.col(gc, 200, 0, 0) else T.col(gc, 20, 20, 20) end; gc:drawString(l.s, 19, y, "top")
      elseif l.k == "ancho" then font(gc, "r", 9); T.col(gc, 90, 90, 110); gc:drawString(corta(gc, l.d, l.x2 - 12), 6, y, "top"); T.col(gc, 20, 20, 20); gc:drawString(l.v, l.x2, y, "top")
      elseif l.k == "dato" then
        font(gc, "b", 9); T.col(gc, 20, 20, 20); if l.s ~= "" then gc:drawString(corta(gc, l.s, 60), 5, y, "top") end
        font(gc, "r", 9); T.col(gc, 0, 80, 160); gc:drawString(l.v, 66, y, "top")
        if l.d then T.col(gc, 90, 90, 110); gc:drawString(l.d, l.x2, y, "top") end
      elseif l.k == "fila" then
        local o = -A.xo
        if l.cab then T.col(gc, 190, 218, 255) elseif l.par then T.col(gc, 236, 238, 244) else T.col(gc, 255, 255, 255) end
        gc:fillRect(max(0, 2 + o), y, min(W, l.x[#l.x] + o) - max(0, 2 + o), l.h)
        font(gc, "r", 9); if l.mal then T.col(gc, 200, 0, 0) else T.col(gc, 20, 20, 20) end
        for c = 1, #l.f do
          local s = tostring(l.f[c] or "")
          local der = c > 1 and l.x[c + 1] - 5 - gc:getStringWidth(s) or l.x[c]
          if s ~= "" then gc:drawString(s, der + o, y, "top") end
        end
      end
    end
  end
  gc:clipRect("reset")
  if L.alto > h then local bh = max(14, floor(h * h / L.alto)); T.col(gc, 150, 155, 170); gc:fillRect(W - 4, y0 + floor((h - bh) * A.y / (L.alto - h)), 3, bh) end
end

-- ------------------------------------------------------------- pintar
local function cabecera(gc, tit, est)
  T.col(gc, 247, 247, 252); gc:fillRect(0, 0, W, H)
  T.col(gc, 0, 70, 140); gc:fillRect(0, 0, W, 19)
  T.fijo(gc, 255, 255, 255)
  local x = 7
  if A.pant ~= "inicio" then gc:setPen("medium", "smooth"); gc:drawPolyLine({ 11, 5, 6, 9, 11, 14 }); gc:setPen("thin", "smooth"); x = 18 end
  local w = 0
  if est then
    font(gc, "b", 7); w = gc:getStringWidth(est) + 10
    local c = CE[est]; T.fijo(gc, c[1], c[2], c[3]); gc:fillRect(W - w - 4, 3, w, 13); T.fijo(gc, 255, 255, 255); gc:drawString(est, W - w + 1, 4, "top"); w = w + 6
  end
  font(gc, "b", 10); gc:drawString(corta(gc, tit, W - x - w - 4), x, 2, "top")
end
local function pie(gc, s, mal)
  T.col(gc, 226, 229, 236); gc:fillRect(0, H - 14, W, 14)
  font(gc, "r", 7); if mal then T.col(gc, 200, 0, 0) else T.col(gc, 55, 55, 68) end
  gc:drawString(corta(gc, s, W - 8), 5, H - 13, "top")
end
local function tarjeta(gc, x, y, w, h, act)
  if act then T.col(gc, 205, 228, 255) else T.col(gc, 255, 255, 255) end
  gc:fillRect(x, y, w, h)
  if act then T.col(gc, 0, 90, 190) else T.col(gc, 200, 204, 215) end
  gc:drawRect(x, y, w, h)
end
-- iconos de 20 x 20: cada familia es una lista de trazos { tipo, color, puntos }
local CI = { a = { 172, 200, 248 }, n = { 20, 20, 20 }, r = { 200, 0, 60 }, b = { 0, 90, 200 }, g = { 205, 208, 216 }, o = { 246, 214, 160 } }
local ICONO = {
  { { "p", "a", 10, 1, 16, 11, 15, 16, 10, 19, 5, 16, 4, 11 } },
  { { "p", "a", 3, 8, 6, 8, 6, 15, 14, 15, 14, 4, 17, 4, 17, 18, 3, 18 }, { "l", "n", 3, 1, 3, 18, 17, 18, 17, 1 }, { "l", "n", 6, 1, 6, 15, 14, 15, 14, 1 } },
  { { "p", "a", 1, 4, 11, 4, 11, 19, 1, 19 }, { "p", "o", 11, 4, 11, 19, 4, 19 }, { "m", "n", 11, 1, 11, 19 }, { "l", "r", 11, 14, 19, 14 }, { "p", "r", 19, 14, 15, 11, 15, 17 } },
  { { "p", "a", 1, 3, 17, 3, 11, 6, 7, 11, 6, 19, 1, 19 }, { "m", "n", 17, 3, 11, 6, 7, 11, 6, 19 }, { "l", "r", 9, 9, 18, 17 } },
  { { "p", "a", 1, 6, 9, 6, 14, 19, 1, 19 }, { "m", "n", 7, 1, 14, 19 }, { "p", "n", 5, 0, 9, 0, 9, 4, 5, 4 } },
  { { "p", "a", 1, 5, 8, 5, 8, 19, 1, 19 }, { "p", "g", 8, 2, 11, 2, 19, 19, 8, 19 }, { "l", "n", 8, 2, 11, 2, 19, 19, 8, 19, 8, 2 } },
  { { "p", "a", 1, 9, 19, 9, 19, 19, 1, 19 }, { "p", "g", 6, 4, 14, 4, 14, 14, 6, 14 }, { "l", "n", 6, 4, 14, 4, 14, 14, 6, 14, 6, 4 }, { "l", "b", 1, 9, 6, 9 }, { "l", "b", 14, 9, 19, 9 } },
  { { "p", "a", 2, 4, 18, 14, 18, 19, 2, 19 }, { "l", "n", 2, 1, 2, 19, 18, 19, 18, 1 }, { "l", "b", 2, 4, 18, 14 } },
  { { "p", "a", 0, 4, 6, 4, 9, 8, 12, 8, 19, 4, 19, 16, 12, 12, 9, 12, 6, 16, 0, 16 }, { "l", "n", 0, 4, 6, 4, 9, 8, 12, 8, 19, 4 }, { "l", "n", 0, 16, 6, 16, 9, 12, 12, 12, 19, 16 } },
  { { "p", "a", 0, 8, 12, 8, 12, 2, 15, 2, 15, 18, 12, 18, 12, 12, 0, 12 }, { "m", "n", 16, 1, 16, 19 }, { "l", "b", 2, 10, 9, 10 } },
}
local function icono(gc, k, x, y)
  for _, q in ipairs(ICONO[k]) do
    local p = {}
    for i = 3, #q, 2 do p[#p + 1] = x + q[i]; p[#p + 1] = y + q[i + 1] end
    local c = CI[q[2]]; T.col(gc, c[1], c[2], c[3])
    if q[1] == "p" then gc:fillPolygon(p) else gc:setPen(q[1] == "m" and "medium" or "thin", "smooth"); gc:drawPolyLine(p) end
  end
  gc:setPen("thin", "smooth")
end
local function p_inicio(gc)
  cabecera(gc, "App Fluidos I")
  local h = floor((H - 19 - 14 - 4) / 5)
  local w = floor((W - 9) / 2)
  for i = 1, 10 do
    local x, y = 3 + ((i - 1) % 2) * (w + 3), 21 + floor((i - 1) / 2) * h
    tarjeta(gc, x, y, w, h - 3, i == A.foco)
    icono(gc, i, x + 6, y + floor((h - 23) / 2))
    local f = M.fam[i]
    font(gc, "b", 9); T.col(gc, 20, 20, 20); gc:drawString(corta(gc, f.corto or f.nom, w - 34), x + 32, y + 3, "top")
    font(gc, "r", 7); T.col(gc, 90, 90, 110); gc:drawString(corta(gc, f.sub, w - 34), x + 32, y + 17, "top")
  end
  pie(gc, "Flechas y ENTER, o un clic   O: opciones   H: ayuda")
end
local function p_lista(gc, tit, items)
  cabecera(gc, tit)
  local n = #items
  local h = min(30, floor((H - 36) / n))
  if n > 7 then h = floor((H - 36) / 6) * 2 / 2 end
  A.lh = h
  local vis = floor((H - 36) / h)
  A.lt = max(1, min(A.lt or 1, max(1, n - vis + 1)))
  if A.foco < A.lt then A.lt = A.foco elseif A.foco > A.lt + vis - 1 then A.lt = A.foco - vis + 1 end
  A.lv = vis
  for k = 0, min(vis, n) - 1 do
    local i = A.lt + k
    local it = items[i]
    if not it then break end
    local y = 21 + k * h
    tarjeta(gc, 3, y, W - 10, h - 3, i == A.foco)
    font(gc, "b", 9); T.col(gc, 20, 20, 20); gc:drawString(i .. "  " .. it[1], 9, y + 1, "top")
    font(gc, "r", 7); T.col(gc, 90, 90, 110); gc:drawString(corta(gc, it[2], W - 30), 22, y + 14, "top")
    if it[3] then font(gc, "b", 7); local c = CE[it[3]] or { 120, 120, 132 }; T.fijo(gc, c[1], c[2], c[3]); gc:drawString(it[3], W - 14 - gc:getStringWidth(it[3]), y + 2, "top") end
  end
  if n > vis then local bh = floor((H - 36) * vis / n); T.col(gc, 150, 155, 170); gc:fillRect(W - 4, 21 + floor((H - 36 - bh) * (A.lt - 1) / (n - vis)), 3, bh) end
end
local function p_datos(gc)
  local L, d = filas(), dat()
  local y0, rh = 37, 16
  local vis = floor((H - 53) / rh)
  A.vf = vis; A.bx = {}
  for k = 0, vis - 1 do
    local n = A.top + k
    local l = L[n]
    if not l then break end
    local y, act = y0 + k * rh, n == A.fi
    if l.k == "uni" or l.k == "campo" then
      if act then T.col(gc, 205, 228, 255); gc:fillRect(2, y, W - 8, rh) end
      font(gc, "r", 9)
      local f = l.f
      local v, uni, opc
      if l.k == "uni" then v, opc = U.get(d.u).nom, true
      else
        v = valor(l); opc = f.tipo == "opcion"
        if opc then v = f.ops[v or 1] else v = v and N(v, 7) or ""; uni = f.dim and M.unidad(f, d) end
      end
      T.col(gc, 20, 20, 20)
      local etq = l.k == "uni" and "Unidades" or f.etq .. ((opc or f.opc or f.def) and "" or " *")
      local bx = opc and (l.k == "campo" and l.f.id == "_inc" and 60 or 122) or 184
      if l.k == "uni" then bx = 74
      elseif opc and bx == 122 then
        local an, le = 0, gc:getStringWidth(etq) + 12
        for _, s in ipairs(f.ops) do an = max(an, gc:getStringWidth(s)) end
        bx = max(le, min(122, W - 32 - an))
      end
      A.bx[n] = bx
      gc:drawString(corta(gc, etq, bx - 9), 5, y + 1, "top")
      local bw = opc and W - 10 - bx or min(80, W - 14 - bx - (uni and gc:getStringWidth(uni) or 0))
      T.col(gc, 255, 255, 255); gc:fillRect(bx, y + 1, bw, rh - 3); if act then T.col(gc, 0, 90, 190) else T.col(gc, 190, 190, 202) end; gc:drawRect(bx, y + 1, bw, rh - 3)
      if act and A.buf then v = A.buf .. "|"; while gc:getStringWidth(v) > bw - 5 do v = v:gsub("^[%z\1-\127\194-\244][\128-\191]*", "") end end
      T.col(gc, 0, 0, 0)
      if opc then gc:drawString(corta(gc, v, bw - 22), bx + 11, y + 1, "top"); T.col(gc, 0, 90, 190); gc:fillPolygon({ bx + 7, y + 4, bx + 7, y + 11, bx + 3, y + 7 }); gc:fillPolygon({ bx + bw - 7, y + 4, bx + bw - 7, y + 11, bx + bw - 3, y + 7 })
      else
        local c = 7; while not (act and A.buf) and c > 4 and gc:getStringWidth(v) > bw - 6 do c = c - 1; v = N(valor(l), c) end
        gc:drawString(corta(gc, v, bw - 4), bx + 4, y + 1, "top") end
      if uni then T.col(gc, 90, 90, 110); gc:drawString(uni, bx + bw + 4, y + 1, "top") end
    elseif l.k == "cab" then
      T.col(gc, 190, 218, 255); gc:fillRect(2, y, W - 8, rh - 1)
      font(gc, "b", 9); T.col(gc, 0, 70, 140); 
      local cw = floor((W - 88) / #l.cols)
      gc:drawString(corta(gc, l.t.tit, #l.cols > 0 and 72 or W), 5, y + 1, "top")
      font(gc, "r", 7)
      for c, q in ipairs(l.cols) do
        local e = q.etq
        local un = q.dim and U.inicial(q, d.u) or ""
        if un ~= "" then e = e .. " " .. un end
        gc:drawString(corta(gc, e, cw - 2), 80 + (c - 1) * cw, y + 3, "top")
      end
    else
      local cw = floor((W - 88) / #l.cols)
      font(gc, "r", 9); T.col(gc, 20, 20, 20)
      gc:drawString(corta(gc, l.t.filas and l.t.filas[l.i] or (l.t.fila or "Fila") .. " " .. l.i, 72), 5, y + 1, "top")
      for c, q in ipairs(l.cols) do
        local x = 80 + (c - 1) * cw
        local ac = act and c == min(A.co, #l.cols)
        if ac then T.col(gc, 205, 228, 255) else T.col(gc, 255, 255, 255) end
        gc:fillRect(x, y, cw - 1, rh - 1); if ac then T.col(gc, 0, 90, 190) else T.col(gc, 190, 190, 202) end; gc:drawRect(x, y, cw - 1, rh - 1)
        local v = valor(l, q); v = v and N(v, 7) or ""
        if ac and A.buf then v = A.buf .. "|"; while gc:getStringWidth(v) > cw - 5 do v = v:gsub("^[%z\1-\127\194-\244][\128-\191]*", "") end end
        T.col(gc, 0, 0, 0); gc:drawString(corta(gc, v, cw - 4), x + 3, y + 1, "top")
      end
    end
  end
  if #L > vis then local h = H - 53; local bh = max(12, floor(h * vis / #L)); T.col(gc, 150, 155, 170); gc:fillRect(W - 4, y0 + floor((h - bh) * (A.top - 1) / max(1, #L - vis)), 3, bh) end
end
local function p_modulo(gc)
  local R = res()
  cabecera(gc, mod().nom, R:estado())
  local x = 3
  A.px = {}
  for i, s in ipairs(PEST) do
    font(gc, i == A.pe and "b" or "r", 9)
    local w = gc:getStringWidth(s) + 12
    A.px[i] = { x, w }
    if i == A.pe then T.col(gc, 0, 90, 190); gc:fillRect(x, 20, w, 15); T.fijo(gc, 255, 255, 255) else T.col(gc, 226, 229, 236); gc:fillRect(x, 20, w, 15); T.col(gc, 20, 20, 20) end
    gc:drawString(s, x + 6, 20, "top"); x = x + w + 2
  end
  local y0, h = 37, H - 37 - 15
  if A.pe == 1 then
    p_datos(gc)
    local l = celda()
    pie(gc, A.msg or l.k == "uni" and "ENTER: elegir unidades   TAB: resultados" or l.k == "campo" and l.f.tipo == "opcion" and "Izquierda y derecha: cambiar   TAB: resultados" or l.k == "fila" and l.t.pie or dat().ej and "Ejemplo: " .. dat().ej .. "   TAB: resultados"
      or "* obligatorio   TAB: resultados   E: ejemplo   H: ayuda", A.msg and A.buf)
  elseif A.pe == 3 then
    local g = R.graf[A.gi] or R.graf[1]
    if not g or R.mal then
      if not A.guia then A.guia = { M.guia(A.id) } end
      local q = A.guia[1]
      if q and q.fig then V.pintar(gc, q, 0, y0, W, h, R.mal and "Figura de guía (datos incompatibles)" or "Figura de guía: faltan datos"); pie(gc, "Con los datos del ejemplo 1   TAB: memoria")
      else font(gc, "r", 9); T.col(gc, 90, 90, 110); local s = not R.mal and #R.faltan == 0 and "Este módulo no tiene figura." or "La figura sale cuando esté resuelto."; gc:drawString(s, floor((W - gc:getStringWidth(s)) / 2), 100, "top"); pie(gc, "TAB: memoria") end
    else
      if g.fig then V.pintar(gc, g, 0, y0, W, h) else G.pintar(gc, g, 0, y0, W, h) end
      pie(gc, g.nom .. (#R.graf > 1 and " (" .. (R.graf[A.gi] and A.gi or 1) .. " de " .. #R.graf .. ")   arr/ab: otro" or "") .. (g.fig and "   + −: acercar" or "   izq/der: leer"))
    end
  else
    if not A.lin then
      local B = {}
      if A.pe == 2 then B = b_res(R) else b_mem(R, B) end
      A.lin = armar(gc, B, W)
    end
    dibujar(gc, A.lin, y0, h)
    pie(gc, A.pe == 2 and "Arriba y abajo: desplazar   TAB: figura   I: informe" or "Arriba y abajo: desplazar   I: informe completo   TAB: datos")
  end
end
function A.pintar(gc)
  if A.pant == "inicio" then p_inicio(gc)
  elseif A.pant == "familia" then
    local it = {}
    for i, m in ipairs(M.fam[A.fam].mods) do it[i] = { m.nom, m.sub, not M.vacio(m.id) and "con datos" or nil } end
    p_lista(gc, M.fam[A.fam].nom, it); pie(gc, "ENTER: abrir   ESC: volver")
  elseif A.pant == "modulo" then p_modulo(gc)
  else
    cabecera(gc, "Informe")
    if not A.lin then A.lin = armar(gc, A.binf, W) end
    dibujar(gc, A.lin, 20, H - 35); pie(gc, "Flechas: desplazar   espacio: otra página   ESC: volver")
  end
  D.pintar(gc)
end

-- ------------------------------------------------------------- eventos
local function opcion(l, d)
  if l.k == "uni" then
    local m = mod(); local i = 1
    for k, s in ipairs(m.sis) do if s == dat().u then i = k end end
    M.cambiar_unidades(m, dat(), m.sis[(i - 1 + d) % #m.sis + 1])
  else
    local f, i = l.f, valor(l) or 1
    repeat i = (i - 1 + d) % #f.ops + 1 until M.valida(mod(), dat(), f, i)
    dat().c[f.id] = i; dat().ej = nil
    if f.id == "_inc" or f.id == "_sal" then dat().c._val = nil; if dat().uf then dat().uf._val = nil end end
  end
  sucio(); pintar()
end
function A.arrow(k)
  local v = k == "up" and -1 or k == "down" and 1 or 0
  local h = k == "left" and -1 or k == "right" and 1 or 0
  if A.pant == "inicio" then
    local f = A.foco + v * 2 + h
    if f >= 1 and f <= 10 then A.foco = f end
  elseif A.pant == "familia"  then
    if h == -1 then return A.esc() end
    A.foco = max(1, min(lista(), A.foco + v + h * 0))
  elseif A.pant == "informe" then A.y = A.y + v * 39; A.xo = (A.xo or 0) + h * 60
  elseif A.pe == 1 then
    if v ~= 0 then return mover(v) end
    local l = celda()
    if l.k == "uni" or l.k == "campo" and l.f.tipo == "opcion" then return opcion(l, h) end
    if l.k == "fila" and aceptar() then A.co = max(1, min(#l.cols, min(A.co, #l.cols) + h)); A.msg = nil end
  elseif A.pe == 3 then
    local R = res()
    local g = R.graf[A.gi]
    if g and g.fig and V.mover(g, h, v) then return pintar() end
    if v ~= 0 then A.gi = max(1, min(max(1, #R.graf), A.gi + v)) elseif g and not g.fig then G.mover(g, h) end
  else A.y = A.y + v * 39; A.xo = (A.xo or 0) + h * 60 end
  pintar()
end
function A.enter()
  if A.pant == "inicio" or A.pant == "familia"  then return elegir(A.foco) end
  if A.pant == "modulo" then
    if A.pe ~= 1 then return pestana(A.pe + 1) end
    local l = celda()
    if l.k == "uni" then return A.unidades() end
    if l.k == "campo" and l.f.tipo == "opcion" then
      if #l.f.ops > 4 or l.f.id == "_inc" then
        local it, id, sel = {}, {}, 1
        for i, o in ipairs(l.f.ops) do if M.valida(mod(), dat(), l.f, i) then it[#it + 1] = o; id[#id + 1] = i; if i == (valor(l) or 1) then sel = #it end end end
        return D.menu{ titulo = l.f.etq, items = it, sel = sel, ancho = 270, elegir = function(i)
          local d = dat(); if l.f.id == "_inc" and d.c._inc ~= id[i] then d.c._val = nil; if d.uf then d.uf._val = nil end end
          d.c[l.f.id] = id[i]; d.ej = nil; sucio(); pintar() end }
      end
      return mover(1)
    end
    if l.k == "fila" and not l.t.filas and A.co < #l.cols then if aceptar() then A.co = A.co + 1; A.msg = nil; pintar() end return end
    local ult = A.fi == #filas()
    if l.k == "fila" and not l.t.filas then
      local vacia = not A.buf and not (dat().t[l.t.id] or {})[l.i]
      if not aceptar() then return end
      if vacia and ult then return pestana(2) end
      A.co = 1; return mover(1)
    end
    if ult then return pestana(2) end
    mover(1)
  elseif A.pant == "informe" then A.y = A.y + 150; pintar() end
end
function A.esc()
  if A.pant == "modulo" then
    if A.buf then A.buf, A.msg = nil, nil; return pintar() end
    local id = A.id
    A.fam = mod().fam
    if #M.fam[A.fam].mods == 1 then local f = A.fam; A.ir("inicio"); A.foco = f; return pintar() end
    A.ir("familia"); for i, m in ipairs(M.fam[A.fam].mods) do if m.id == id then A.foco = i end end
  elseif A.pant == "informe" then A.pant = A.vinf; A.lin, A.y, A.binf = nil, 0, nil; pintar()
  elseif A.pant ~= "inicio" then local f = A.fam; A.ir("inicio"); A.foco = f; pintar() end
end
function A.tab()
  if A.pant == "modulo" then return pestana(A.pe + 1) end
  local n = lista(); if n then A.foco = A.foco % n + 1; pintar() end
end
function A.back()
  if A.pant ~= "modulo" or A.pe ~= 1 then return end
  local l, q = celda()
  if l.k == "uni" or l.k == "campo" and l.f.tipo == "opcion" then return end
  if A.buf then A.buf = A.buf:gsub("[%z\1-\127\194-\244][\128-\191]*$", "") else A.buf = "" end
  A.msg = nil; pintar()
end
local LETRA = { e = A.ejemplo, u = A.unidades, x = A.borrar, o = A.opciones, h = A.ayuda, i = function() if A.pant == "modulo" then A.informe() end end }
local SIM = { ["\226\136\146"] = "-", ["\207\128"] = "\207\128", ["\226\136\154"] = "\226\136\154", ["\226\136\154("] = "\226\136\154(", ["\194\178"] = "\194\178", ["\239\128\128"] = "e" }
function A.charIn(c)
  if A.pant == "modulo" and A.pe == 1 then
    local l = celda()
    local t = SIM[c] or #c == 1 and ("0123456789.,-+/*^()"):find(c, 1, true) and c or (c == "e" or c == "E") and A.buf and A.buf:find("%d$") and "e"
    if t and (l.k == "fila" or l.k == "campo" and l.f.tipo ~= "opcion") then
      if #(A.buf or "") < 24 then A.buf = (A.buf or "") .. t end
      A.msg = nil; return pintar()
    end
    if c == " " and l.k ~= "fila" and (l.k == "uni" or l.f.tipo == "opcion") then return opcion(l, 1) end
  end
  if A.pant == "modulo" and A.pe == 3 and (c == "+" or c == "-" or c == "\226\136\146") then local R = res(); local g = R.graf[A.gi]; if g then (g.fig and V or G).zoom(g, c == "+" and 1 or -1); pintar() end return end
  if c == " " and (A.pant == "informe" or A.pant == "modulo") then A.y = (A.y or 0) + (A.vis or 100) - 13; return pintar() end
  local n = tonumber(c)
  if n == 0 and A.pant == "inicio" then n = 10 end
  if n and lista() then if n >= 1 and n <= lista() then elegir(n) end return end
  local f = LETRA[c:lower()]
  if f and not A.buf then f() end
end
function A.clic(x, y)
  if y < 19 then
    if x < 40 then return A.esc() end
    return
  end
  if A.pant == "inicio" then
    local h, w = floor((H - 37) / 5), floor((W - 9) / 2)
    local r, c = floor((y - 21) / h), x > w + 4 and 1 or 0
    if r >= 0 and r < 5 then A.foco = r * 2 + c + 1; elegir(A.foco) end
  elseif A.pant == "familia"  then
    local i = (A.lt or 1) + floor((y - 21) / (A.lh or 30))
    if y >= 21 and y < H - 14 and i <= lista() then A.foco = i; elegir(i) end
  elseif A.pant == "modulo" and y < 36 then
    for i, p in ipairs(A.px or {}) do if x >= p[1] and x < p[1] + p[2] then return pestana(i) end end
  elseif A.pant == "modulo" and A.pe == 1 then
    local n = A.top + floor((y - 37) / 16)
    local l = filas()[n]
    if not l or l.k == "cab" or y >= H - 14 or not aceptar() then return end
    l = filas()[n] or l
    local igual = A.fi == n
    A.fi, A.msg = n, nil
    if l.k == "fila" then A.co = max(1, min(#l.cols, floor((x - 80) / floor((W - 88) / #l.cols)) + 1))
    elseif l.k == "uni" then if x > 74 then return A.sistema() end
    elseif l.f.tipo == "opcion" and x > (A.bx and A.bx[A.fi] or 122) then
      if #l.f.ops > 4 or l.f.id == "_inc" then return A.enter() end
      return opcion(l, x < (A.bx and A.bx[A.fi] or 122) + 18 and -1 or 1)
    end
    if l.k == "campo" and l.f.dim and l.f.tipo ~= "opcion" and x > 266 then visible(); return A.unidades() end
    visible(); pintar()
  elseif A.pant == "modulo" and A.pe == 3 then
    local g = res().graf[A.gi]
    if g and not g.fig then g.cur = max(0, min(1, (x - 40) / (W - 50))); pintar() end
  elseif A.pant == "modulo" or A.pant == "informe" then A.y = max(0, A.y + (y > H / 2 and 78 or -78)); pintar() end
end

-- ------------------------------------------------------------- documento
function A.guardar()
  return { v = 1, datos = M.copia(M.datos), cfg = { osc = T.oscuro, teo = A.teoria, g = U.g0 } }
end
function A.restaurar(t)
  if type(t) ~= "table" then return end
  M.datos = {}
  for id, d in pairs(type(t.datos) == "table" and t.datos or {}) do
    local m = M.por[id]
    if m and type(d) == "table" and type(d.c) == "table" and type(d.t) == "table" and U.get(d.u) then M.datos[id] = M.copia(d); M.datos[id].uf = M.datos[id].uf or {} end
  end
  local c = t.cfg or {}
  T.poner(c.osc); if c.teo ~= nil then A.teoria = c.teo end
  U.g0 = c.g or 9.81
  A.R, A.lin, A.fil = nil, nil, nil
  pintar()
end
return A
