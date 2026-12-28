-- comun.lua - Lo que comparten los puentes entre los motores de cálculo (Lua) y la página: JSON, pizarra y registro de módulos.
-- JSON.cod(v) texto; JSON.dec(s) valor. Una tabla con [1] (o marcada con LISTA) se escribe como arreglo.
JSON, LISTA = {}, {}
local ESC = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
local fmt, concat = string.format, table.concat
function LISTA.de(t) return setmetatable(t or {}, LISTA) end
local function cod(v, o)
  local t = type(v)
  if t == "string" then o[#o + 1] = '"' .. v:gsub('[%z\1-\31"\\]', function(c) return ESC[c] or fmt("\\u%04x", c:byte()) end) .. '"'
  elseif t == "number" then o[#o + 1] = (v ~= v or v == 1 / 0 or v == -1 / 0) and "null" or fmt("%.17g", v)
  elseif t == "boolean" then o[#o + 1] = v and "true" or "false"
  elseif t == "table" then
    if getmetatable(v) == LISTA or v[1] ~= nil then
      local n = v.n and getmetatable(v) == LISTA and v.n or #v
      o[#o + 1] = "["
      for i = 1, n do if i > 1 then o[#o + 1] = "," end; cod(v[i], o) end
      o[#o + 1] = "]"
    else
      o[#o + 1] = "{"
      local p = true
      for k, x in pairs(v) do
        if type(x) ~= "function" then
          if not p then o[#o + 1] = "," end; p = false
          cod(tostring(k), o); o[#o + 1] = ":"; cod(x, o)
        end
      end
      o[#o + 1] = "}"
    end
  else o[#o + 1] = "null" end
end
function JSON.cod(v) local o = {}; cod(v, o); return concat(o) end
local UN = { n = "\n", r = "\r", t = "\t", b = "\b", f = "\f", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
local function utf(c)
  if c < 128 then return string.char(c) elseif c < 2048 then return string.char(192 + math.floor(c / 64), 128 + c % 64) end
  return string.char(224 + math.floor(c / 4096), 128 + math.floor(c / 64) % 64, 128 + c % 64)
end
function JSON.dec(s)
  local i = 1
  local function sal() i = s:find("%S", i) or #s + 1 end
  local val
  local function texto()
    local p, o = i + 1, {}
    while true do
      local a = s:find('["\\]', p)
      if not a then error("JSON") end
      o[#o + 1] = s:sub(p, a - 1)
      if s:sub(a, a) == '"' then i = a + 1; return concat(o) end
      local c = s:sub(a + 1, a + 1)
      if c == "u" then o[#o + 1] = utf(tonumber(s:sub(a + 2, a + 5), 16)); p = a + 6 else o[#o + 1] = UN[c] or error("JSON"); p = a + 2 end
    end
  end
  function val()
    sal()
    local c = s:sub(i, i)
    if c == '"' then return texto()
    elseif c == "{" then
      local t = {}; i = i + 1; sal()
      if s:sub(i, i) == "}" then i = i + 1; return t end
      while true do
        sal(); local k = texto(); sal(); i = i + 1
        t[tonumber(k) or k] = val(); sal()
        local d = s:sub(i, i); i = i + 1
        if d == "}" then return t elseif d ~= "," then error("JSON") end
      end
    elseif c == "[" then
      local t, n = {}, 0; i = i + 1; sal()
      if s:sub(i, i) == "]" then i = i + 1; return t end
      while true do
        n = n + 1; t[n] = val(); sal()
        local d = s:sub(i, i); i = i + 1
        if d == "]" then return t elseif d ~= "," then error("JSON") end
      end
    elseif s:sub(i, i + 3) == "true" then i = i + 4; return true
    elseif s:sub(i, i + 4) == "false" then i = i + 5; return false
    elseif s:sub(i, i + 3) == "null" then i = i + 4; return nil end
    local a, b = s:find("^-?[%d%.eE%+%-]+", i)
    if not a then error("JSON") end
    i = b + 1
    return tonumber(s:sub(a, b))
  end
  return val()
end

-- Pizarra: recibe las mismas llamadas de dibujo que la pantalla de la calculadora y las guarda como lista para trazarlas en SVG.
-- MEDIR(texto, tam, negrita) -> ancho lo pone la página.
PIZARRA = { TAM = { [7] = 11, [9] = 12.5, [10] = 13, [11] = 14, [12] = 15 } }
PIZARRA.__index = PIZARRA
function PIZARRA.nueva() return setmetatable({ L = LISTA.de(), c = "#000000", t = 12.5, b = false, g = 1, r = false }, PIZARRA) end
function PIZARRA:setColorRGB(r, g, b)
  if not g then r, g, b = math.floor(r / 65536) % 256, math.floor(r / 256) % 256, r % 256 end
  self.c = fmt("#%02x%02x%02x", r, g, b)
end
function PIZARRA:setFont(_, e, t) self.t, self.b = PIZARRA.TAM[t] or t * 1.2, e == "b" or e == "bi" end
function PIZARRA:setPen(g, r) self.g, self.r = g == "thin" and 1 or g == "medium" and 2 or 3, r ~= "smooth" and r ~= nil end
function PIZARRA:getStringWidth(s) return MEDIR(s, self.t, self.b) end
function PIZARRA:getStringHeight() return self.t * 1.25 end
function PIZARRA:clipRect(op, x, y, w, h) self.L[#self.L + 1] = op == "set" and { "k", x, y, w, h } or { "k" } end
local function redondo(p) local q = LISTA.de(); for i = 1, #p do q[i] = math.floor(p[i] * 100 + 0.5) / 100 end; return q end
local function linea(s, p, cierra) s.L[#s.L + 1] = { "l", redondo(p), s.c, s.g, s.r, cierra or false } end
function PIZARRA:drawLine(a, b, c, d) linea(self, { a, b, c, d }) end
function PIZARRA:drawPolyLine(p) linea(self, p) end
function PIZARRA:drawRect(x, y, w, h) linea(self, { x, y, x + w, y, x + w, y + h, x, y + h }, true) end
function PIZARRA:fillPolygon(p) self.L[#self.L + 1] = { "f", redondo(p), self.c } end
function PIZARRA:fillRect(x, y, w, h) self:fillPolygon({ x, y, x + w, y, x + w, y + h, x, y + h }) end
local function arco(x, y, w, h, a, b)
  local p, n = {}, math.max(6, math.ceil(math.abs(b) / 8))
  for i = 0, n do local t = math.rad(a + b * i / n); p[#p + 1] = x + w / 2 + w / 2 * math.cos(t); p[#p + 1] = y + h / 2 - h / 2 * math.sin(t) end
  return p
end
function PIZARRA:drawArc(x, y, w, h, a, b) linea(self, arco(x, y, w, h, a, b)) end
function PIZARRA:fillArc(x, y, w, h, a, b) local p = arco(x, y, w, h, a, b); p[#p + 1] = x + w / 2; p[#p + 1] = y + h / 2; self:fillPolygon(p) end
function PIZARRA:drawString(s, x, y, donde)
  local base = donde == "top" and y + self.t * 0.98 or donde == "middle" and y + self.t * 0.35 or y
  self.L[#self.L + 1] = { "t", s, x, base, self.c, self.t, self.b }
end

local function hex(c) return c and string.format("#%02x%02x%02x", c[1], c[2], c[3]) end
-- lo que un módulo dibuja con ui/graf: datos de un gráfico x-y, o la lista de trazos si es otro dibujo
function DIBUJAR(G, f, d, v, w, h, chico)
  local xy = G.xy
  local p = PIZARRA.nueva()
  local g = G.nuevo(p, 0, 0, w, h); g.chico = chico
  local o
  function g:xy(q) o = q; o.n0 = #p.L + 1; xy(self, q); o.n1 = #p.L end
  local ok, e = pcall(f, g, d, v)
  if not ok then return { t = "nada", s = "No hay dibujo con estos datos.", interno = tostring(e) } end
  if o and o.n1 >= #p.L - 1 and o.n0 <= 4 and not o.igual then
    local s = LISTA.de()
    local function lg(v) return v and o.ty and 10 ^ v or v end             -- con eje logarítmico, y viene en log10
    local function lista(t) if not o.ty then return LISTA.de(t) end; local r = LISTA.de({ n = t.n }); for i, v in pairs(t) do if type(i) == "number" then r[i] = lg(v) end end; return r end
    for i, q in ipairs(o.s) do s[i] = { x = LISTA.de(q.x), y = lista(q.y), c = hex(q.c or G.SERIES[(i - 1) % 6 + 1]), nom = q.nom, pts = q.pts, linea = q.linea, raya = q.raya, fuera = q.fuera } end
    local M = LISTA.de()
    for i, q in ipairs(o.marcas or {}) do M[i] = { x = q[1], y = lg(q[2]), s = q[3], c = hex(q[4] or G.ROJO) } end
    return { t = "xy", s = s, marcas = M, x0 = o.x0, x1 = o.x1, y0 = lg(o.y0), y1 = lg(o.y1), logx = o.logx, logy = o.ty and true or nil, inv = o.inv, ex = o.ex, ey = o.ey, nx = o.nx, ny = o.ny, lee = o.lee }
  end
  return { t = "dib", w = w, h = h, L = p.L }
end

-- La página llama LLAMAR(nombre, argumentos en JSON) y recibe JSON { ok = valor } o { mal = mensaje }.
API = {}
function LLAMAR(nom, arg)
  local a = JSON.dec(arg)
  local ok, r = pcall(API[nom], unpack(a, 1, a.n or 12))
  if ok then return JSON.cod({ ok = r == nil and false or r }) end
  return JSON.cod({ mal = type(r) == "table" and r.msg or tostring(r) })
end
function COPIA(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = COPIA(v) end
  return c
end
-- la calculadora trae estos nombres; aquí no hacen nada
platform = { apiLevel = "2.4", hw = function() return 7 end, isColorDisplay = function() return true end,
  window = { width = function() return 318 end, height = function() return 212 end, invalidate = function() end } }
timer = { getMilliSecCounter = function() return 0 end, start = function() end, stop = function() end }
on, var, document = {}, { recall = function() end, store = function() end, list = function() return {} end }, { markChanged = function() end }

-- Tablas para exportar: local L, hoja = HOJAS(); local fila = hoja(nombre, encabezados, nota); fila(v1, v2, ...)
function HOJAS()
  local L = LISTA.de()
  return L, function(nom, cab, nota)
    local t = { nom = nom, cab = LISTA.de(cab), filas = LISTA.de(), nota = nota }
    L[#L + 1] = t
    return function(...) t.filas[#t.filas + 1] = LISTA.de({ n = select("#", ...), ... }) end
  end
end
-- corre f hasta el final aunque ceda el turno entre partes (los análisis largos lo hacen)
function DE_UNA(f)
  local co = coroutine.create(f)
  local ok, a, b
  repeat ok, a, b = coroutine.resume(co) until not ok or coroutine.status(co) == "dead"
  if not ok then error(a, 0) end
  return a, b
end
