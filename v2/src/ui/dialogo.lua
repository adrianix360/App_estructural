-- ui/dialogo.lua - Dialogos modales propios (formularios numericos, menus de lista, texto).
-- Un solo dialogo activo a la vez (D.activo()). main.lua le enruta todos los eventos mientras exista.
--   D.form{ titulo=, campos={ {id=,etq=,tipo="num"|"texto"|"opcion",valor=,opciones={..},min=,max=} },
--           aceptar=function(v) -> nil | "mensaje de error" , cancelar=fn }
--      v[id] = numero | texto | indice de opcion. Num: ENTER aceptar, ESC cancelar, flechas arriba/abajo
--      cambian de campo, izquierda/derecha cambian la opcion, el primer caracter reemplaza el valor.
--      Opcionales: vista=function(gc,x,y,w,h,d) (vista previa a la derecha, o abajo si no cabe; los
--      mensajes los pinta la vista), al_cerrar=function(d) (al cancelar); campo texto: largo=n.
--   D.valores(d) -> v | nil, mensaje, indice   (valores actuales de un formulario)
--   D.menu{ titulo=, items={..}, sel=, elegir=function(i), cancelar=fn, msg="texto" }
--      (digitos 1-9 eligen directo; msg = parrafo opcional sobre las opciones)
--   D.texto(titulo, lineas)   visor con desplazamiento       D.aviso(msg, titulo)   mensaje con ajuste
local D = {}
local U = require("ui.unidades")
local I = require("ui.idioma")

local floor, min, max = math.floor, math.min, math.max

local W, H = 318, 212
local cur = nil
D.lh = 12

local ROWH = 17
local TITH = 17
local BTNH = 20
local ROWV = 15          -- filas de un formulario con vista previa

function D.size(w, h) W, H = w, h; if cur then D.colocar(cur) end end
function D.activo() return cur end
function D.cerrar() cur = nil end

-- ---------------------------------------------------------------- numeros
-- Evaluador de expresiones (descenso recursivo), sin CAS:
--   expr = term {+|- term}   term = signo {*|/ signo}   signo = [+|-] signo | potencia
--   potencia = primario [^ signo]   primario = numero | ( expr ) | sqrt(expr) | pi
local src, pos

local function mira(t)
  if src:sub(pos, pos + #t - 1) == t then pos = pos + #t; return true end
  return false
end

local expr, signo

local function primario()
  if mira("(") then
    local v = expr()
    if not v or not mira(")") then return nil end
    return v
  end
  if mira("sqrt") or mira("\226\136\154") then
    if src:sub(pos, pos) ~= "(" then return nil end
    local v = primario()
    if not v or v < 0 then return nil end
    return math.sqrt(v)
  end
  if mira("pi") or mira("\207\128") then return math.pi end
  local t = src:match("^%d+%.?%d*", pos) or src:match("^%.%d+", pos)
  if not t then return nil end
  pos = pos + #t
  local ex = src:match("^[eE][+-]?%d+", pos)
  if ex then pos = pos + #ex; t = t .. ex end
  return tonumber(t)
end

local function potencia()
  local v = primario()
  if not v then return nil end
  if mira("\194\178") then v = v * v end      -- tecla x² de la calculadora
  if mira("^") then
    local e = signo()
    if not e then return nil end
    v = v ^ e
  end
  return v
end

function signo()
  if mira("-") then
    local v = signo()
    return v and -v
  end
  if mira("+") then return signo() end
  return potencia()
end

local function term()
  local v = signo()
  while v do
    if mira("*") then
      local b = signo()
      v = b and v * b
    elseif mira("/") then
      local b = signo()
      if not b or b == 0 then return nil end
      v = v / b
    else break end
  end
  return v
end

function expr()
  local v = term()
  while v do
    if mira("+") then
      local b = term()
      v = b and v + b
    elseif mira("-") then
      local b = term()
      v = b and v - b
    else break end
  end
  return v
end

local function parse_num(s)
  if type(s) ~= "string" then return nil end
  s = s:gsub("\226\136\146", "-"):gsub(",", "."):gsub("%s", "")
  if s == "" then return nil end
  src, pos = s, 1
  local v = expr()
  if pos <= #src then v = nil end
  if v and (v ~= v or v == math.huge or v == -math.huge) then return nil end
  return v
end
D.parse_num = parse_num

local function fmt_num(v)
  if type(v) ~= "number" then return "" end
  local s = string.format("%.6g", v)
  if s:find("e", 1, true) then return s end
  return s
end
D.fmt_num = fmt_num

-- Ajuste de texto por numero de caracteres (aprox. 6.2 px por caracter a 9 pt)
function D.ajustar(texto, ancho_px)
  local n = floor(ancho_px / 6.2)
  local out = {}
  texto = I.t(texto)          -- antes de partir en lineas
  for parte in (texto .. "\n"):gmatch("(.-)\n") do
    local linea = ""
    for palabra in parte:gmatch("%S+") do
      if linea == "" then linea = palabra
      elseif #linea + 1 + #palabra <= n then linea = linea .. " " .. palabra
      else out[#out + 1] = linea; linea = palabra end
    end
    out[#out + 1] = linea
  end
  return out
end

-- -------------------------------------------------------------- geometria
function D.colocar(d)
  local bw
  d.rh = ROWH
  if d.kind == "form" and d.vista then
    bw = min(W - 6, 312)
    d.rh = ROWV
    d.lado = bw >= 260
    d.fw = d.lado and floor(bw * 0.58) or bw
    local vis = min(#d.campos, floor((H - TITH - BTNH - 12 - (d.lado and 0 or 60)) / ROWV))
    if vis < 1 then vis = 1 end
    d.vis = vis
    if d.lado then d.bh = TITH + max(vis * ROWV, 140) + BTNH + 8
    else d.bh = H - 4 end
  elseif d.kind == "form" then
    d.fw = nil
    bw = min(W - 8, 292)
    local reservado = TITH + 14 + BTNH + 8
    local vis = min(#d.campos, floor((H - reservado - 6) / ROWH))
    if vis < 1 then vis = 1 end
    d.vis = vis
    d.bh = TITH + vis * ROWH + 14 + BTNH + 6
  elseif d.kind == "menu" then
    bw = min(W - 8, d.ancho or 250)
    d.mlin, d.mh = nil, 0
    if d.msg then
      d.mlin = D.ajustar(d.msg, bw - 16)
      d.mh = #d.mlin * 12 + 6
    end
    local vis = min(#d.items, floor((H - TITH - 14 - d.mh) / ROWH))
    d.vis = vis
    d.bh = TITH + d.mh + vis * ROWH + 8
  else
    bw = min(W - 8, 286)
    local vis = min(#d.lineas, floor((H - TITH - BTNH - 16) / 12))
    d.vis = vis
    d.bh = TITH + vis * 12 + BTNH + 10
  end
  d.bw = bw
  d.bx = floor((W - bw) / 2)
  d.by = max(2, floor((H - d.bh) / 2))
end

local function abrir(d)
  cur = d
  D.colocar(d)
  if platform and platform.window then platform.window:invalidate() end
  return d
end

-- --------------------------------------------------------------- creacion
function D.form(spec)
  local d = { kind = "form", titulo = spec.titulo or "", campos = {}, idx = 1, top = 1,
              aceptar = spec.aceptar, cancelar = spec.cancelar, msg = nil,
              vista = spec.vista, al_cerrar = spec.al_cerrar }
  for i, c in ipairs(spec.campos) do
    local f = { id = c.id, etq = c.etq, tipo = c.tipo or "num", opciones = c.opciones,
                min = c.min, max = c.max, largo = c.largo, fresh = true }
    if f.tipo == "opcion" then f.opt = c.valor or 1
    elseif f.tipo == "texto" then f.buf = c.valor or ""
    else
      f.buf = fmt_num(c.valor)
      if type(c.valor) == "number" then f.buf0, f.val0 = f.buf, c.valor end
    end
    d.campos[i] = f
  end
  return abrir(d)
end

function D.menu(spec)
  local d = { kind = "menu", titulo = spec.titulo or "", items = spec.items, sel = spec.sel or 1,
              top = 1, elegir = spec.elegir, ancho = spec.ancho, txt = {}, cancelar = spec.cancelar,
              msg = spec.msg, crudo = spec.crudo }
  for i, it in ipairs(d.items) do
    d.txt[i] = (i <= 9) and (i .. "  " .. it) or ("    " .. it)
  end
  abrir(d)
  D.asegurar_visible(d)
  return d
end

function D.texto(titulo, lineas)
  return abrir({ kind = "texto", titulo = titulo or "", lineas = lineas, top = 1 })
end

function D.aviso(msg, titulo)
  local l = D.ajustar(msg, 270)
  return abrir({ kind = "texto", titulo = titulo or "Aviso", lineas = l, top = 1, corto = true })
end

function D.asegurar_visible(d)
  local n = (d.kind == "menu") and #d.items or #d.campos
  local sel = (d.kind == "menu") and d.sel or d.idx
  if sel < d.top then d.top = sel end
  if sel > d.top + d.vis - 1 then d.top = sel - d.vis + 1 end
  if d.top < 1 then d.top = 1 end
end

-- ----------------------------------------------------------------- cierre
local function cerrar_con(d, ok)
  if cur == d then cur = nil end
  if not ok and d.al_cerrar then d.al_cerrar(d) end
  if not ok and d.cancelar then d.cancelar() end
  if platform and platform.window then platform.window:invalidate() end
end

function D.valores(d)
  local v = {}
  for i, f in ipairs(d.campos) do
    if f.tipo == "opcion" then v[f.id] = f.opt
    elseif f.tipo == "texto" then v[f.id] = f.buf
    elseif f.buf == f.buf0 then
      -- sin tocar: el valor exacto, no el redondeado a 6 cifras (convertir unidades ida y vuelta)
      v[f.id] = f.val0
    else
      local x = parse_num(f.buf)
      if not x then return nil, "'" .. f.etq .. "' no es un numero valido", i end
      if f.min and x < f.min then return nil, "'" .. f.etq .. "' debe ser >= " .. fmt_num(f.min), i end
      if f.max and x > f.max then return nil, "'" .. f.etq .. "' debe ser <= " .. fmt_num(f.max), i end
      v[f.id] = x
    end
  end
  return v
end

-- true si el campo numerico id sigue como se abrio
function D.sin_tocar(d, id)
  for _, f in ipairs(d.campos) do
    if f.id == id then return f.buf0 ~= nil and f.buf == f.buf0 end
  end
  return false
end

-- Memoria de formularios: lo aceptado sin tocar (por omision) no pasa a un sistema donde dejaria de ser
-- redondo (entre kN-m, N-m y tf-m si pasa). rec = lo que se recuerda; previo = D.vigente(...)
function D.memorizar(d, rec, previo)
  local om = {}
  for _, f in ipairs(d.campos) do
    local antes = previo[f.id] or previo.dims and previo.dims[f.id]
    if D.sin_tocar(d, f.id) and (antes == nil or previo.om and previo.om[f.id]) then om[f.id] = true end
  end
  rec.om, rec.sis = om, U.actual
end

function D.vigente(mem)
  if not (mem and mem.om) or mem.sis == U.actual or U.viejo() and U.viejo(mem.sis) then return mem or {} end
  local r, dims = {}, {}
  for k, x in pairs(mem) do if not mem.om[k] then r[k] = x end end
  for k, x in pairs(mem.dims or {}) do if not mem.om[k] then dims[k] = x end end
  r.dims = dims
  return r
end

local function aceptar_form(d)
  local v, msg, i = D.valores(d)
  if not v then
    d.idx = i; D.asegurar_visible(d)
    d.msg = msg
    return
  end
  cur = nil
  local err = d.aceptar and d.aceptar(v, d)
  if err then
    if cur == nil then cur = d end
    d.msg = err
  end
  if platform and platform.window then platform.window:invalidate() end
end

-- ----------------------------------------------------------------- eventos
-- Todas devuelven true si hay dialogo (el evento queda consumido).
local function cambiar_opcion(f, delta)
  local n = #f.opciones
  f.opt = (f.opt - 1 + delta) % n + 1
end

local NUMCH = "0123456789.,-+/eE*^()sqrtpi"
-- simbolos de varios bytes que envian las teclas de la calculadora
local NUMSIM = { ["\226\136\146"] = "-", ["\207\128"] = "\207\128", ["\226\136\154"] = "\226\136\154",
                 ["\226\136\154("] = "\226\136\154(", ["\194\178"] = "\194\178" }
local NUMMAX = 20

function D.charIn(c)
  local d = cur
  if not d then return false end
  if d.kind == "menu" then
    local k = tonumber(c)
    if k and k >= 1 and k <= 9 and k <= #d.items then
      cur = nil
      if d.elegir then d.elegir(k) end
      if platform and platform.window then platform.window:invalidate() end
    end
  elseif d.kind == "form" then
    local f = d.campos[d.idx]
    if f.tipo == "num" then
      local t = NUMSIM[c] or (#c == 1 and NUMCH:find(c, 1, true) and c)
      if t then
        if f.fresh then f.buf = ""; f.fresh = false end
        if #f.buf + #t <= NUMMAX then f.buf = f.buf .. t end
        d.msg = nil
      end
    elseif f.tipo == "texto" then
      if f.fresh then f.buf = ""; f.fresh = false end
      if #f.buf < (f.largo or 14) and (#c > 1 or c:byte() >= 32) then f.buf = f.buf .. c end
      d.msg = nil
    elseif c == " " then cambiar_opcion(f, 1); d.msg = nil end
  end
  if platform and platform.window then platform.window:invalidate() end
  return true
end

function D.arrow(k)
  local d = cur
  if not d then return false end
  if d.kind == "form" then
    local n = #d.campos
    if k == "up" then d.idx = (d.idx - 2) % n + 1
    elseif k == "down" then d.idx = d.idx % n + 1
    else
      local f = d.campos[d.idx]
      if f.tipo == "opcion" then cambiar_opcion(f, k == "right" and 1 or -1); d.msg = nil end
    end
    D.asegurar_visible(d)
  elseif d.kind == "menu" then
    local n = #d.items
    if k == "up" then d.sel = (d.sel - 2) % n + 1
    elseif k == "down" then d.sel = d.sel % n + 1 end
    D.asegurar_visible(d)
  else
    if k == "up" then d.top = max(1, d.top - 1)
    elseif k == "down" then d.top = max(1, min(#d.lineas - d.vis + 1, d.top + 1)) end
  end
  if platform and platform.window then platform.window:invalidate() end
  return true
end

function D.tab()
  local d = cur
  if not d then return false end
  if d.kind == "form" then d.idx = d.idx % #d.campos + 1; D.asegurar_visible(d) end
  if platform and platform.window then platform.window:invalidate() end
  return true
end

function D.enter()
  local d = cur
  if not d then return false end
  if d.kind == "form" then aceptar_form(d)
  elseif d.kind == "menu" then
    local i = d.sel
    cur = nil
    if d.elegir then d.elegir(i) end
    if platform and platform.window then platform.window:invalidate() end
  else cerrar_con(d, true) end
  return true
end

function D.esc()
  local d = cur
  if not d then return false end
  cerrar_con(d, false)
  return true
end

function D.backspace()
  local d = cur
  if not d then return false end
  if d.kind == "form" then
    local f = d.campos[d.idx]
    if f.tipo ~= "opcion" then
      if f.fresh then f.buf = ""; f.fresh = false
      else f.buf = f.buf:gsub("[%z\1-\127\194-\244][\128-\191]*$", "") end
      d.msg = nil
    end
  end
  if platform and platform.window then platform.window:invalidate() end
  return true
end

-- Posiciones de botones del formulario
local function botones(d)
  local y = d.by + d.bh - BTNH - 4
  local bw = floor((d.bw - 24) / 2)
  return d.bx + 8, y, bw, d.bx + 16 + bw, bw   -- x1, y, w, x2, w
end

local function dentro(x, y, rx, ry, rw, rh)
  return x >= rx and x < rx + rw and y >= ry and y < ry + rh
end

function D.mouseDown(x, y)
  local d = cur
  if not d then return false end
  if d.kind == "form" then
    local x1, by, bw, x2 = botones(d)
    if dentro(x, y, x1, by, bw, BTNH) then aceptar_form(d); return true end
    if dentro(x, y, x2, by, bw, BTNH) then cerrar_con(d, false); return true end
    local fw = d.fw or d.bw
    for k = 0, d.vis - 1 do
      local i = d.top + k
      local ry = d.by + TITH + k * d.rh
      if i <= #d.campos and dentro(x, y, d.bx, ry, fw, d.rh) then
        d.idx = i
        local f = d.campos[i]
        if f.tipo == "opcion" and x > d.bx + floor(fw * 0.45) then cambiar_opcion(f, 1); d.msg = nil end
        break
      end
    end
  elseif d.kind == "menu" then
    for k = 0, d.vis - 1 do
      local i = d.top + k
      local ry = d.by + TITH + d.mh + k * ROWH
      if i <= #d.items and dentro(x, y, d.bx, ry, d.bw, ROWH) then
        cur = nil
        if d.elegir then d.elegir(i) end
        break
      end
    end
  else
    local bx = d.bx + floor(d.bw / 2) - 40
    local by = d.by + d.bh - BTNH - 4
    if dentro(x, y, bx, by, 80, BTNH) then cerrar_con(d, true) end
  end
  if platform and platform.window then platform.window:invalidate() end
  return true
end

function D.mouseMove(x, y)
  local d = cur
  if not d then return false end
  if d.kind == "menu" then
    for k = 0, d.vis - 1 do
      local i = d.top + k
      local ry = d.by + TITH + d.mh + k * ROWH
      if i <= #d.items and dentro(x, y, d.bx, ry, d.bw, ROWH) then
        if d.sel ~= i then
          d.sel = i
          if platform and platform.window then platform.window:invalidate() end
        end
        break
      end
    end
  end
  return true
end

-- ------------------------------------------------------------------ dibujo
local T = require("ui.tema")
local col = T.col
local function font(gc, style, size)
  gc:setFont("sansserif", style, size)
end

local function recortar(gc, s, ancho)
  if not I.crudo then s = I.t(s) end
  if gc:getStringWidth(s) <= ancho then return s end
  while #s > 1 and gc:getStringWidth(s .. "..") > ancho do s = s:sub(1, #s - 1) end
  return s .. ".."
end

local function marco(gc, d)
  col(gc, 120, 120, 135); gc:fillRect(d.bx + 3, d.by + 3, d.bw, d.bh)
  col(gc, 247, 247, 252); gc:fillRect(d.bx, d.by, d.bw, d.bh)
  col(gc, 0, 70, 140); gc:fillRect(d.bx, d.by, d.bw, TITH)
  gc:setPen("thin", "smooth")
  gc:drawRect(d.bx, d.by, d.bw, d.bh)
  font(gc, "b", 9); T.fijo(gc, 255, 255, 255)
  gc:drawString(recortar(gc, d.titulo, d.bw - 12), d.bx + 6, d.by + 2, "top")
end

local function boton(gc, x, y, w, texto, principal)
  if principal then col(gc, 0, 90, 190) else col(gc, 225, 225, 232) end
  gc:fillRect(x, y, w, BTNH)
  col(gc, 0, 70, 140); gc:drawRect(x, y, w, BTNH)
  if principal then T.fijo(gc, 255, 255, 255) else col(gc, 20, 20, 20) end
  font(gc, "r", 9)
  gc:drawString(texto, x + floor((w - gc:getStringWidth(texto)) / 2), y + 4, "top")
end

local function flecha_scroll(gc, x, y, arriba)
  col(gc, 90, 90, 110)
  if arriba then gc:fillPolygon({ x, y + 4, x + 8, y + 4, x + 4, y })
  else gc:fillPolygon({ x, y, x + 8, y, x + 4, y + 4 }) end
end

function D.pintar(gc)
  local d = cur
  if not d then return end
  marco(gc, d)
  if d.kind == "form" then
    local fw, rh = d.fw or d.bw, d.rh
    local vx = d.bx + floor(fw * 0.46)
    local vw = d.bx + fw - (d.vista and 3 or 8) - vx
    for k = 0, d.vis - 1 do
      local i = d.top + k
      local f = d.campos[i]
      if not f then break end
      local ry = d.by + TITH + k * rh
      if i == d.idx then col(gc, 205, 228, 255); gc:fillRect(d.bx + 1, ry, fw - 2, rh) end
      font(gc, "r", 9); col(gc, 20, 20, 20)
      gc:drawString(recortar(gc, f.etq, vx - d.bx - (d.vista and 3 or 8)), d.bx + (d.vista and 3 or 6),
        ry + (d.vista and 1 or 2), "top")
      col(gc, 255, 255, 255); gc:fillRect(vx, ry + 1, vw, rh - 3)
      if i == d.idx then col(gc, 0, 90, 190) else col(gc, 150, 150, 160) end
      gc:drawRect(vx, ry + 1, vw, rh - 3)
      col(gc, 0, 0, 0)
      local t
      if f.tipo == "opcion" then
        t = d.vista and ("<" .. f.opciones[f.opt] .. ">") or ("< " .. f.opciones[f.opt] .. " >")
      else t = f.buf .. ((i == d.idx and not f.fresh) and "|" or "") end
      I.crudo = f.tipo == "texto"       -- lo que escribe el usuario no se traduce
      -- al escribir un texto largo se ve el final
      if f.tipo == "texto" and i == d.idx and not f.fresh then
        while #t > 1 and gc:getStringWidth(t) > vw - 6 do t = t:gsub("^.[\128-\191]*", "") end
      end
      t = recortar(gc, t, vw - (d.vista and 2 or 6))
      if f.tipo ~= "opcion" and i == d.idx and f.fresh then
        -- valor "seleccionado": se reemplaza al teclear
        col(gc, 0, 90, 190); gc:fillRect(vx + 2, ry + 3, min(vw - 4, gc:getStringWidth(t) + 2), rh - 7)
        T.fijo(gc, 255, 255, 255)
      end
      gc:drawString(t, vx + (d.vista and 2 or 3), ry + (d.vista and 1 or 2), "top")
      I.crudo = false
    end
    local xs = d.bx + fw - 12
    if d.top > 1 then flecha_scroll(gc, xs, d.by + TITH + 1, true) end
    if d.top + d.vis - 1 < #d.campos then
      flecha_scroll(gc, xs, d.by + TITH + d.vis * rh - 5, false)
    end
    if d.vista then
      if d.lado then d.vista(gc, d.bx + fw, d.by + TITH + 2, d.bw - fw - 3, d.bh - TITH - BTNH - 9, d)
      else
        d.vista(gc, d.bx + 3, d.by + TITH + d.vis * rh + 2, d.bw - 6,
          d.bh - TITH - d.vis * rh - BTNH - 9, d)
      end
    elseif d.msg then
      font(gc, "r", 9); col(gc, 190, 0, 0)
      gc:drawString(recortar(gc, d.msg, d.bw - 12), d.bx + 6, d.by + TITH + d.vis * rh + 1, "top")
    end
    local x1, by, bw, x2 = botones(d)
    boton(gc, x1, by, bw, "Aceptar (ENTER)", true)
    boton(gc, x2, by, bw, "Cancelar (ESC)", false)
  elseif d.kind == "menu" then
    if d.mlin then
      font(gc, "r", 9); col(gc, 20, 20, 20)
      for k = 1, #d.mlin do gc:drawString(d.mlin[k], d.bx + 8, d.by + TITH + 3 + (k - 1) * 12, "top") end
    end
    for k = 0, d.vis - 1 do
      local i = d.top + k
      local it = d.txt[i]
      if not it then break end
      local ry = d.by + TITH + d.mh + k * ROWH
      if i == d.sel then
        col(gc, 0, 90, 190); gc:fillRect(d.bx + 2, ry, d.bw - 4, ROWH); T.fijo(gc, 255, 255, 255)
      else col(gc, 20, 20, 20) end
      font(gc, "r", 9)
      I.crudo = d.crudo
      gc:drawString(recortar(gc, it, d.bw - 14), d.bx + 8, ry + 2, "top")
      I.crudo = false
    end
    if d.top > 1 then flecha_scroll(gc, d.bx + d.bw - 12, d.by + TITH + d.mh + 1, true) end
    if d.top + d.vis - 1 < #d.items then
      flecha_scroll(gc, d.bx + d.bw - 12, d.by + TITH + d.mh + d.vis * ROWH - 5, false)
    end
  else
    font(gc, "r", 9); col(gc, 20, 20, 20)
    for k = 0, d.vis - 1 do
      local l = d.lineas[d.top + k]
      if not l then break end
      gc:drawString(l, d.bx + 8, d.by + TITH + 3 + k * 12, "top")
    end
    if d.top > 1 then flecha_scroll(gc, d.bx + d.bw - 12, d.by + TITH + 1, true) end
    if d.top + d.vis - 1 < #d.lineas then
      flecha_scroll(gc, d.bx + d.bw - 12, d.by + d.bh - BTNH - 12, false)
    end
    boton(gc, d.bx + floor(d.bw / 2) - 40, d.by + d.bh - BTNH - 4, 80, "OK (ENTER)", true)
  end
end

return D
