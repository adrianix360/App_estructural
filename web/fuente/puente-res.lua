-- puente-res.lua - Expone a la página los módulos de las apps Suelos, Fluidos I e Irrigaciones (core/ y mod/ sin cambios).
-- APP = { id, nom } lo pone construir.py.
local M, U, Res = require("core.modulos"), require("core.unid"), require("core.res")
local E = { r = {} }
local N = U.N
local hayfig, FIG = pcall(require, "ui.figura")                -- Fluidos I: figuras a escala
local haydib, DIB = pcall(require, "ui.grafico")               -- Irrigaciones: perfiles, plantas y barras
local G0 = U.g0 and "g0" or "g"
local function uni(dim, u) return dim and (U.txt and U.txt(u, dim) or U.base and U.base(u, dim)) or "" end

-- los textos hablan de teclas de la calculadora; aquí hay botones
local TECLAS = { { " con la tecla T", " con el botón Traer datos" }, { "T trae ", "El botón Traer datos trae " }, { "en ese dato pulse U y elija la unidad", "elija la unidad a la derecha del dato" },
  { "Flechas a los lados: ", "Columnas: " }, { " Izquierda y derecha: columnas", "" } }
local function sin_teclas(s)
  if s then for _, q in ipairs(TECLAS) do s = s:gsub(q[1], q[2]) end end
  return s
end
function API.inicio()
  local F = {}
  for i, f in ipairs(M.fam) do
    F[i] = { nom = f.nom, sub = f.sub, mods = {} }
    for k, m in ipairs(f.mods) do F[i].mods[k] = { id = m.id, nom = m.nom, sub = m.sub } end
  end
  return { fam = F }
end
local function ver(f, c) return not f.si or f.si(c) end
function API.modulo(id)
  local m, d = M.por[id], M.d(id)
  local c, L = M.valores(m, d), LISTA.de()
  for _, f in ipairs(M.campos and M.campos(m, d) or m.campos) do
    if M.campos or ver(f, c) then
      local v = d.c[f.id]; if v == nil then v = M.defecto and M.defecto(f, d) or f.def end
      if f.tipo == "opcion" then
        local no
        if M.valida then for i = 1, #f.ops do if not M.valida(m, d, f, i) then no = no or {}; no[tostring(i)] = true end end end
        L[#L + 1] = { id = f.id, etq = f.etq, tipo = "op", ops = f.ops, v = v or 1, no = no }
      else
        local us, un
        if M.unidad and f.dim then un = M.unidad(f, d); if U.uds[f.dim] and #U.uds[f.dim] > 1 then us = {}; for i, q in ipairs(U.uds[f.dim]) do us[i] = q[1] end end end
        L[#L + 1] = { id = f.id, etq = f.etq, desc = f.desc, tipo = "num", u = un or uni(f.dim, d.u), us = us, v = v and N(v, 7) or "",
          pos = f.pos, min = f.min, max = f.max, neg = f.neg or f.min and f.min < 0 or false, opc = f.opc or false }
      end
    end
  end
  for _, t in ipairs(m.tablas) do
    if ver(t, c) then
      local o = { id = t.id, etq = t.tit, tipo = "tabla", desc = sin_teclas(t.pie), fila = t.fila or "Fila", fijas = t.filas and true or false, min = t.min or 1, max = 30, cols = LISTA.de(), filas = LISTA.de() }
      local cols = {}
      for _, q in ipairs(t.cols) do
        if ver(q, c) then
          cols[#cols + 1] = q
          local e2 = q.etq2 and c.op == 2
          o.cols[#cols] = { etq = e2 and q.etq2 or q.etq, u = q.dim and not e2 and (U.inicial and U.inicial(q, d.u) or uni(q.dim, d.u)) or "" }
        end
      end
      local src, n = d.t[t.id] or {}, t.filas and #t.filas or 0
      if not t.filas then
        for i in pairs(src) do n = math.max(n, i) end
        n = math.max(n, (d.nf or {})[t.id] or 0, t.min or 1, 1)
      end
      for i = 1, n do
        local r = src[i] or {}
        o.filas[i] = { etq = t.filas and t.filas[i] or nil, c = {} }
        for k, q in ipairs(cols) do o.filas[i].c[k] = { id = q.id, tipo = "num", v = r[q.id] and N(r[q.id], 7) or "", pos = q.pos, neg = q.neg, opc = q.opc or t.filas and true or false } end
      end
      L[#L + 1] = o
    end
  end
  local ej, ops, iu = {}, {}, 1
  for i, e in ipairs(m.ejemplos) do ej[i] = e.nom end
  for i, s in ipairs(m.sis) do ops[i] = U.get(s).nom; if s == d.u then iu = i end end
  return { id = id, nom = m.nom, sub = m.sub, campos = L, ejemplos = ej, unidades = { ops = ops, v = iu }, ayuda = sin_teclas(m.ayuda), ej = d.ej, dibujo = hayfig and M.guia and true or false, vacio = M.vacio(id), traer = m.traer and (m.traer_de or "los ensayos resueltos") or nil, aviso = m.traer_aviso }
end
function API.poner(id, clave, v)
  local d = M.d(id)
  E.r = {}
  local a, i, b = clave:match("^(.-)/(%d+)/(.+)$")
  if not a then d.c[clave] = v
  else
    i = tonumber(i)
    d.t[a] = d.t[a] or {}
    local r = d.t[a][i] or {}
    r[b] = v; d.t[a][i] = next(r) and r or nil
    d.nf = d.nf or {}; d.nf[a] = math.max(d.nf[a] or 0, i)
  end
end
function API.fila(id, tabla, op, i)
  E.r = {}
  local d = M.d(id)
  local n = 0
  for _, c in ipairs(API.modulo(id).campos) do if c.id == tabla and c.tipo == "tabla" then n = #c.filas end end
  d.nf = d.nf or {}
  if op == "mas" then d.nf[tabla] = n + 1
  else
    local s = d.t[tabla] or {}
    for k = i, n do s[k] = s[k + 1] end
    d.t[tabla] = s; d.nf[tabla] = n - 1
  end
end
function API.ejemplo(id, i) M.cargar_ejemplo(id, i); E.r = {} end
function API.borrar(id) local u = M.d(id).u; M.datos[id] = nil; M.d(id).u = u; E.r = {} end
function API.unidades(i, id) local m = M.por[id]; M.cambiar_unidades(m, M.d(id), m.sis[i]); E.r = {} end
-- unidad de un solo dato (Fluidos I)
function API.unidad(id, campo, nueva)
  local m, d = M.por[id], M.d(id)
  E.r = {}
  for _, f in ipairs(M.campos(m, d)) do if f.id == campo then M.cambiar_unidad(f, d, nueva) end end
end
function API.traer(id) E.r = {}; return M.por[id].traer(M, M.d(id)) > 0 end

local function calcular(id)
  if E.r[id] then return E.r[id] end
  local ok, r = pcall(M.calcular, id)
  if not ok then local e = r; r = Res.nuevo(M.unidades and M.unidades(M.d(id).u)); r:error("No se pudo calcular con estos datos: revise los valores"); r.interno = tostring(e) end
  E.r[id] = r
  return r
end
local function bloques(R)
  local B, Q, C = LISTA.de(), LISTA.de(), LISTA.de()
  for _, s in ipairs(R.sec) do
    if s.t then B[#B + 1] = { t = "h", s = s.t } elseif s.nota then B[#B + 1] = { t = "p", s = s.nota }
    elseif s.cab then B[#B + 1] = { t = "tab", cab = s.cab, filas = LISTA.de(s.filas) }
    else B[#B + 1] = { t = "d", k = s.sim, v = s.val .. (s.uni ~= "" and " " .. s.uni or ""), n = s.desc } end
  end
  for i, m in ipairs(R.mem) do
    if m.k == "paso" then Q[i] = { t = "h", s = (m.s:gsub("^PASO (%d+) · ", "Paso %1. "):gsub("^(%d+%. )", "Paso %1")) } elseif m.k == "tabla" then Q[i] = { t = "tab", cab = m.cab, filas = LISTA.de(m.filas) } else Q[i] = { t = m.k, s = m.s } end
  end
  for i, c in ipairs(R.comp) do C[i] = { s = c.txt, ok = c.c } end
  return B, Q, C
end
function API.calcular(id)
  local R = calcular(id)
  if R.mal then return { estado = "mal", msg = R.mal, interno = R.interno } end
  if #R.faltan > 0 then return { estado = "falta", msg = "Falta: " .. table.concat(R.faltan, "; ") .. ".", n = #R.faltan } end
  local B, Q, C = bloques(R)
  local V = LISTA.de()
  for i, g in ipairs(R.graf) do V[i] = g.nom end
  return { estado = "ok", titular = R.titular, sugerir = R.sugerir, res = B, mem = Q, comp = C, vistas = V }
end
local COL = { azul = "#1446e1", rojo = "#d71e1e", negro = "#141414", verde = "#008c32", gris = "#787884", cafe = "#a06e32", morado = "#8c32be" }
-- lo que se dibuja con las funciones de la calculadora, como lista de trazos
local function trazos(V, g, w, h, ...)
  local p = PIZARRA.nueva()
  local ok, e = pcall(V.pintar, p, COPIA(g), 0, 0, w, h, ...)
  if not ok then return { t = "nada", s = "No hay dibujo con estos datos.", interno = tostring(e) } end
  return { t = "dib", w = w, h = h, L = p.L }
end
local function grafico(g, w, h)
  if not g then return end
  w, h = w or 480, h or 300
  if g.fig and hayfig then return trazos(FIG, g, w, h) end
  if (g.dib or g.barras) and haydib then return trazos(DIB, g, w, h) end
  if g.fases then
    local f = COPIA(g.fases); f.t = "fases"; f.lado = LISTA.de(f.lado)
    return f
  end
  local s = LISTA.de()
  local function xy(p) local x, y = LISTA.de(), LISTA.de(); for i = 1, #p, 2 do x[#x + 1] = p[i]; y[#y + 1] = p[i + 1] end; return x, y end
  for i, q in ipairs(g.series) do local x, y = xy(q.pts); s[i] = { x = x, y = y, c = COL[q.col] or COL.azul, nom = q.nom, pts = q.puntos, linea = not q.solo, raya = q.raya, relleno = q.relleno, grande = q.grande } end
  local M = LISTA.de()
  for i, q in ipairs(g.guias or {}) do M[i] = { x = q[1], y = q[2], s = q[3], c = COL.rojo, guia = true } end
  local o = { t = "xy", s = s, marcas = M, x0 = g.x.min, x1 = g.x.max, y0 = g.y.min, y1 = g.y.max, logx = g.x.log, inv = g.y.inv, ex = g.x.tit, ey = g.y.tit, lee = g.principal, texto = g.texto, nf = g.nf }
  if g.lee then o.nx, o.ux, o.ny, o.uy = g.lee[1], g.lee[2], g.lee[3], g.lee[4] end
  if g.banda then local ax, ay = xy(g.banda[1]); local bx, by = xy(g.banda[2]); o.banda = { ax = ax, ay = ay, bx = bx, by = by, nom = g.banda.nom } end
  o.horiz = LISTA.de(g.horiz); o.zonas = LISTA.de(g.zonas); o.estratos = LISTA.de(g.estratos)
  o.textos = LISTA.de()
  for i, q in ipairs(g.textos or {}) do o.textos[i] = { x = q[1], y = q[2], s = q[3], c = COL[q[4]] or "#5a5a6e" } end
  return o
end
function API.vista(id, k, w, h) return grafico(calcular(id).graf[k], w, h) end
-- figura junto a los datos: la del problema y, mientras falten datos, la del primer ejemplo como guía
function API.dibujo(id, w, h)
  local r = calcular(id)
  local g = not r.mal and #r.faltan == 0 and r.graf[1]
  if g and g.fig then return trazos(FIG, g, w, h) end
  g = M.guia and M.guia(id)
  if g and g.fig then return trazos(FIG, g, w, h, "Guía: figura de un ejemplo") end
  return { t = "nada" }
end
function API.guardar()                                         -- las filas vacías de una tabla se guardan como null
  local o = {}
  for id, d in pairs(M.datos) do
    local q = { u = d.u, uf = d.uf, c = d.c, nf = d.nf, ej = d.ej, t = {} }
    for k, F in pairs(d.t) do local n = 0; for i in pairs(F) do n = math.max(n, i) end; local L = LISTA.de({ n = n }); for i = 1, n do L[i] = F[i] end; q.t[k] = L end
    o[id] = q
  end
  return { app = APP.id, v = 1, datos = o, g = U[G0], rw = U.rw }
end
function API.abrir(t)
  if type(t) ~= "table" or t.app ~= APP.id or type(t.datos) ~= "table" then error({ msg = "Este archivo no es de la App " .. APP.nom .. "." }) end
  for k in pairs(M.datos) do M.datos[k] = nil end
  E.r = {}
  for id, d in pairs(t.datos) do
    if M.por[id] and type(d) == "table" and type(d.c) == "table" and type(d.t) == "table" and U.get(d.u) then M.datos[id] = d end
  end
  return true
end
-- para exportar: el mismo cálculo escrito con más cifras (los textos siguen saliendo de API.calcular)
function API.preciso(id)
  local r = E.r[id]
  E.r[id], U.cifras = nil, 11
  local ok, v = pcall(API.calcular, id)
  E.r[id], U.cifras = r, nil
  if not ok then error(v, 0) end
  return v
end
