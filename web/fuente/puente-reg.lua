-- puente-reg.lua - Expone a la página los módulos de las apps Canales, Suelos II y Fluidos II (core/ y mod/ sin cambios).
-- APP = { id, nom } lo pone construir.py.
local X, R, U, G = require("core.modulos"), require("core.reg"), require("ui.unidades"), require("ui.graf")
local haysecc, S = pcall(require, "core.secc")
X.ejemplo = X.ejemplo or function(m) return X.defecto(m) end
X.nombres = X.nombres or function() return { "Ejemplo resuelto" } end
local E = { d = {}, falta = {}, r = {}, ult = nil }        -- datos, celdas vacías, resultados y último módulo con sección

local function datos(id) if not E.d[id] then E.d[id] = X.defecto(X.m[id]) end; return E.d[id] end
local function sucio(id) E.r[id] = nil end
local function cant(c, f) if type(c[3]) == "function" then return c[3](f) end; return c[3] end
local function hueco(id, k) return E.falta[id] and E.falta[id][k] end
local function num(q, v) return v and U.n(q, v, 7) end
local function campo(c, f, clave, id)
  local q = cant(c, f)
  local o = { id = c[1], etq = c[2], desc = c.desc }
  if c.usa and not c.usa(f) then o.tipo, o.v, o.no = "num", "", true; return o end      -- celda que no aplica en esa fila
  if type(q) == "table" then o.tipo, o.ops, o.v, o.gal = "op", q, f[c[1]], c.galeria
  else
    o.tipo, o.u, o.v = "num", U.et(q), not hueco(id, clave) and num(q, f[c[1]]) or ""
    o.pos, o.min, o.max = c.pos, c.min and U.val(q, c.min), c.max and U.val(q, c.max)
    o.neg = not c.pos and not (c.min and c.min >= 0)
    if c.valores then
      o.valores = LISTA.de()
      for i, z in ipairs(c.valores) do o.valores[i] = { n = z[1], v = U.n(q, z[2]) } end
    end
  end
  return o
end
function API.inicio()
  local F = {}
  for i, f in ipairs(X.fam) do
    local g = { nom = f[1], mods = {} }
    for k = 2, #f do local m = X.m[f[k]]; g.mods[k - 1] = { id = f[k], nom = m.nom, sub = m.que } end
    F[i] = g
  end
  return { fam = F, unidades = { ops = U.nombres, v = U.i } }
end
function API.modulo(id)
  local m, d = X.m[id], datos(id)
  local L = LISTA.de()
  for _, c in ipairs(m.datos) do
    if not c.si or c.si(d) then
      if c.tabla then
        local t = { id = c[1], etq = c[2], desc = c.desc, tipo = "tabla", min = c.min or 1, max = c.max or 40, fila = c.nueva and c.nueva.nom or "Fila", cols = {}, filas = LISTA.de() }
        for k, q in ipairs(c.tabla) do t.cols[k] = { etq = q[2], desc = q.desc, u = type(q[3]) == "string" and U.et(q[3]) or "" } end
        for i, f in ipairs(d[c[1]]) do
          t.filas[i] = { c = {} }
          for k, q in ipairs(c.tabla) do t.filas[i].c[k] = campo(q, f, c[1] .. "/" .. i .. "/" .. q[1], id) end
        end
        L[#L + 1] = t
      else L[#L + 1] = campo(c, d, c[1], id) end
    end
  end
  local tiene = false
  for _, c in ipairs(m.datos) do if haysecc and c[1] == "s" and c[3] == S.nombres then tiene = true end end
  local de = tiene and E.ult and E.ult ~= id and X.m[E.ult].nom or nil
  return { id = id, nom = m.nom, sub = m.que, campos = L, ejemplos = X.nombres(m), unidades = { ops = U.nombres, v = U.i }, dibujo = m.modelo and true or false, traer = de }
end
local function def(id, clave)                                  -- "campo" o "tabla/fila/columna"
  local a, i, b = clave:match("^(.-)/(%d+)/(.+)$")
  for _, c in ipairs(X.m[id].datos) do
    if c[1] == (a or clave) then
      if not a then return c, datos(id) end
      local f = datos(id)[a][tonumber(i)]
      for _, q in ipairs(c.tabla) do if q[1] == b then return q, f end end
    end
  end
end
-- v en las unidades que ve la persona; nil deja el dato pendiente
function API.poner(id, clave, v)
  local c, f = def(id, clave)
  sucio(id)
  E.falta[id] = E.falta[id] or {}
  if v == nil then E.falta[id][clave] = c[2]; return end
  E.falta[id][clave] = nil
  local q = cant(c, f)
  f[c[1]] = type(q) == "table" and v or U.int(q, v)
end
function API.fila(id, tabla, op, i)
  sucio(id)
  local c = def(id, tabla)
  local F = datos(id)[tabla]
  if op == "mas" then
    local n = c.nueva
    F[#F + 1] = type(n) == "function" and n(F) or X.fila(c, type(n) == "table" and n or nil)
  elseif op == "menos" then
    table.remove(F, i)
    local h = {}                                               -- las celdas vacías cambian de fila
    for k, e in pairs(E.falta[id] or {}) do
      local a, j, b = k:match("^(.-)/(%d+)/(.+)$"); j = tonumber(j)
      if a ~= tabla then h[k] = e elseif j < i then h[k] = e elseif j > i then h[a .. "/" .. (j - 1) .. "/" .. b] = e end
    end
    E.falta[id] = h
  end
end
function API.ejemplo(id, i) E.d[id] = X.ejemplo(X.m[id], i); E.falta[id] = nil; sucio(id) end
function API.unidades(i) U.set(i); E.r = {} end
function API.traer(id) return X.traer(X.m[id], datos(id), E.d[E.ult]) end

local function bloques(L)
  local B = LISTA.de()
  for _, b in ipairs(L) do
    if type(b) == "string" then B[#B + 1] = { t = "p", s = b }
    elseif b.t then B[#B + 1] = { t = "h", s = b.t }
    elseif b.ec then B[#B + 1] = { t = "ec", nom = b.ec, f = b.f, s = b.s, v = b.v }
    elseif b.cab then B[#B + 1] = { t = "tab", cab = b.cab, filas = LISTA.de(b.filas) }
    elseif b.k then B[#B + 1] = { t = "d", k = b.k, v = b.v, n = b.n } end
  end
  return B
end
local function calcular(id)
  if E.r[id] then return E.r[id] end
  local m = X.m[id]
  local d, r = COPIA(datos(id)), R.nuevo()
  local ok, e = pcall(m.calc, d, r, function() end)
  if not ok then r = { mal = type(e) == "table" and e.msg or "No se pudo calcular con estos datos: revise los valores.", interno = type(e) ~= "table" and tostring(e) or nil } end
  r.d = d
  E.r[id] = r
  if ok and haysecc and d.s then E.ult = id end
  return r
end
function API.calcular(id)
  for _, e in pairs(E.falta[id] or {}) do return { estado = "falta", msg = "Falta un dato: " .. e .. "." } end
  local r, m = calcular(id), X.m[id]
  if r.mal then return { estado = "mal", msg = r.mal, interno = r.interno } end
  local V, C = LISTA.de(), LISTA.de()
  for i, v in ipairs(m.vistas or {}) do V[i] = v[1] end
  for i, c in ipairs(r.chk) do C[i] = { s = c[1], ok = c[2] } end
  return { estado = "ok", titular = r.cab, res = bloques(r.res), mem = bloques(r.mem), comp = C, vistas = V }
end

-- dibujos: los gráficos x-y salen como datos para trazarlos en la página; lo demás, como lista de trazos
local xy = G.xy
local function hex(c) return c and string.format("#%02x%02x%02x", c[1], c[2], c[3]) end
local function dibujar(f, d, v, w, h, chico)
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
function API.vista(id, k, w, h) local r = calcular(id); return dibujar(X.m[id].vistas[k][2], r.d, r.v, w, h) end
function API.dibujo(id, w, h)
  local r = E.r[id]
  return dibujar(X.m[id].modelo, COPIA(datos(id)), r and not r.mal and r.v or nil, w, h, w < 300)
end
-- miniaturas: el dibujo del ejemplo del módulo
function API.mini(id, w, h)
  local m = X.m[id]
  if m.modelo then return dibujar(m.modelo, X.defecto(m), nil, w, h, true) end
  local d, r = X.defecto(m), R.nuevo()
  if pcall(m.calc, d, r, function() end) and m.vistas then return dibujar(m.vistas[1][2], d, r.v, w, h, true) end
end
local MU = { sb = 2, z1 = 1, z2 = 1, sT = 2.6, sY = 1.4, sD = 2, hs = 0.45, eB = 2.8, eH = 1.8, sB = 2.4, hc = 0.5, hp = 0.9, ht = 0.5, bt = 1 }
function API.galeria()                                         -- contornos de las 15 secciones, con agua a media altura
  local L = {}
  for i, nom in ipairs(S.nombres) do
    MU.s = i
    if not MU.sP then for _, c in ipairs(S.campos()) do if c[1] == "sP" then MU.sP = {}; for k, f in ipairs(c.filas) do MU.sP[k] = X.fila(c, f) end end end end
    local s = S.nueva(MU)
    local H = s.ymax or 1.5
    local p = s:puntos(H)
    L[i] = { nom = nom, p = LISTA.de(p), agua = LISTA.de(S.mojado(p, 0.6 * H)), cerrada = s.cerrada and true or false }
  end
  return L
end
function API.guardar() return { app = APP.id, v = 1, u = U.i, d = E.d } end
function API.abrir(t)
  if type(t) ~= "table" or t.app ~= APP.id or type(t.d) ~= "table" then error({ msg = "Este archivo no es de la App " .. APP.nom .. "." }) end
  U.set(t.u); E.d, E.r, E.falta, E.ult = {}, {}, {}, nil
  for id, g in pairs(t.d) do if X.m[id] and type(g) == "table" then E.d[id] = X.completar(X.m[id], g) end end
  return true
end
