-- core/modulos.lua - Registro de modulos, sus datos y el calculo.
-- Un modulo: { id, nom, sub, sis = { sistemas de unidades }, campos = {..}, tablas = {..}, calc = fn(c, R, u, t), ejemplos = {..} }
--   campo = { id, sim, etq, dim, tipo = "num"|"opcion", def, ops = {..}, si = fn(c), opc = true si puede quedar vacio }
--   tabla = { id, tit, cols = { { id, etq, dim, opc } }, filas = { etiquetas } (fijas) | nada (crece sola), fila = "Lata", si = fn(c) }
local U = require("core.unid")
local Res = require("core.res")
local M = { fam = {}, por = {}, datos = {} }

M.fam = {
  { nom = "Fases del suelo", sub = "humedad, Gs, vacíos, Dr", mods = {} },
  { nom = "Granulometría", sub = "tamizado, curva, mezclas", mods = {} },
  { nom = "Plasticidad", sub = "límites y contracción", mods = {} },
  { nom = "Clasificación", sub = "SUCS y AASHTO", mods = {} },
  { nom = "Compactación", sub = "Proctor, campo, tierras", mods = {} },
  { nom = "Agua en suelos", sub = "k, flujo, sifonamiento", mods = {} },
  { nom = "Esfuerzos", sub = "perfil y fondo", mods = {} },
}
local ARCH = { "fases", "granulo", "plastico", "clasifica", "compacta", "agua", "esfuerzo" }
for f, a in ipairs(ARCH) do
  for _, m in ipairs(require("mod." .. a)) do
    m.fam = f; m.campos = m.campos or {}; m.tablas = m.tablas or {}
    M.fam[f].mods[#M.fam[f].mods + 1] = m
    M.por[m.id] = m
  end
end

function M.nuevo(m) return { u = m.sis[1], c = {}, t = {} } end
function M.d(id)
  local d = M.datos[id]
  if not d then d = M.nuevo(M.por[id]); M.datos[id] = d end
  return d
end
function M.vacio(id)
  local d = M.datos[id]
  if not d then return true end
  local m = M.por[id]
  for _, f in ipairs(m.campos) do if d.c[f.id] ~= nil and f.tipo ~= "opcion" and d.c[f.id] ~= f.def then return false end end
  for _, t in pairs(d.t) do for _, r in pairs(t) do if next(r) then return false end end end
  return true
end
-- valores con los de omision puestos
function M.valores(m, d)
  local c = {}
  for _, f in ipairs(m.campos) do
    local v = d.c[f.id]
    if v == nil then v = f.def end
    if f.tipo == "opcion" and v == nil then v = 1 end
    c[f.id] = v
  end
  return c
end
function M.cambiar_unidades(m, d, a)
  local de = d.u
  if de == a then return end
  for _, f in ipairs(m.campos) do
    if f.dim and type(d.c[f.id]) == "number" and f.tipo ~= "opcion" then d.c[f.id] = U.conv(d.c[f.id], f.dim, de, a) end
  end
  for _, t in ipairs(m.tablas) do
    for _, r in pairs(d.t[t.id] or {}) do
      for _, k in ipairs(t.cols) do if k.dim and r[k.id] then r[k.id] = U.conv(r[k.id], k.dim, de, a) end end
    end
  end
  d.u = a
end

-- objeto de unidades que reciben los modulos: u.gw, u.r (ρ o γ), u.masa, u.dens... (textos)
function M.unidades(id)
  local s = U.get(id)
  local u = { id = id, gw = U.agua(id), r = s.r, m = s.m }
  for _, k in ipairs({ "masa", "vol", "dens", "lon", "area", "esf", "k", "q" }) do u[k] = U.txt(id, k) end
  function u.a(v, dim, sis) return U.conv(v, dim, id, sis) end
  return u
end

function M.calcular(id)
  local m, d = M.por[id], M.d(id)
  local c, u = M.valores(m, d), M.unidades(d.u)
  local R = Res.nuevo(u)
  for _, f in ipairs(m.campos) do
    if f.si and not f.si(c) then c[f.id] = nil
    elseif f.tipo ~= "opcion" then
      local v = c[f.id]
      if v == nil then if not f.opc then R:falta(f.etq) end
      elseif f.min and v < f.min or f.max and v > f.max or f.pos and v <= 0 then
        R:error(f.etq .. ": " .. (f.pos and "debe ser mayor que 0" or "debe estar entre " .. U.N(f.min or 0) .. " y " .. (f.max and U.N(f.max) or "más")))
      end
    end
  end
  local t = {}
  for _, tb in ipairs(m.tablas) do
    if not tb.si or tb.si(c) then
      local out, src = {}, d.t[tb.id] or {}
      local n = tb.filas and #tb.filas or 0
      for i in pairs(src) do n = math.max(n, i) end
      for i = 1, n do
        local r = src[i]
        if r and next(r) then
          local q, hay = { i = i }, false
          for _, k in ipairs(tb.cols) do
            if not k.si or k.si(c) then
              q[k.id] = r[k.id]
              if r[k.id] ~= nil then hay = true end
            end
          end
          if hay then
            for _, k in ipairs(tb.cols) do
              if (not k.si or k.si(c)) and q[k.id] == nil and not k.opc then
                R:falta((tb.filas and tb.filas[i] or (tb.fila or "Fila") .. " " .. i) .. ": " .. k.etq)
              elseif q[k.id] and (k.pos and q[k.id] <= 0 or not k.neg and q[k.id] < 0) then
                R:error((tb.filas and tb.filas[i] or (tb.fila or "Fila") .. " " .. i) .. ": " .. k.etq .. " no puede ser " .. U.N(q[k.id]))
              end
            end
            out[#out + 1] = q
          end
        end
      end
      if #out < (tb.min or 1) then R:falta(tb.tit .. ": al menos " .. (tb.min or 1) .. " " .. (tb.que or "fila(s)")) end
      t[tb.id] = out
    end
  end
  if (#R.faltan == 0 or m.parcial) and not R.mal then m.calc(c, R, u, t, M) end
  if R.titular then R.titular = Res.sep(R.titular) end
  return R
end

local function copia(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = copia(v) end
  return c
end
M.copia = copia
function M.cargar_ejemplo(id, k)
  local m = M.por[id]
  local e = m.ejemplos[k]
  local d = { u = e.u or m.sis[1], c = copia(e.c or {}), t = {}, ej = e.nom }
  for tid, filas in pairs(e.t or {}) do
    local tb
    for _, x in ipairs(m.tablas) do if x.id == tid then tb = x end end
    local out = {}
    for i, f in pairs(filas) do
      local r = {}
      if type(f) == "number" then r[tb.cols[1].id] = f
      else for j, k2 in ipairs(tb.cols) do if f[j] then r[k2.id] = f[j] end end end
      out[i] = r
    end
    d.t[tid] = out
  end
  M.datos[id] = d
end
return M
