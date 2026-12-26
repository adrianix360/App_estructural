-- core/modulos.lua - Familias y módulos, valores por omisión, ejemplos resueltos y paso de datos entre módulos.
local S = require("core.secc")
local X = {}
X.fam = {
  { "Flujo uniforme", "su1", "su2", "su3" },
  { "Energía y resalto", "en1", "en2", "en3", "en4", "en5" },
  { "Diseño de canales", "di1", "di2" },
  { "Flujo variado", "fg1", "fg2", "fg3", "fg4", "fg5", "fg6" },
  { "Obras hidráulicas", "ob1", "ob2", "ob3", "ob4", "ob5" },
  { "Aforos y conducción", "af1", "af2", "af3", "af4" },
  { "Laboratorio", "la1" },
}
X.m = {}
for _, a in ipairs({ "uniforme", "energia", "diseno", "variado", "obras", "aforo", "modelos" }) do
  for id, m in pairs(require("mod." .. a)) do m.id = id; m.cod = id:upper(); X.m[id] = m end
end
function X.fila(t, v)                -- fila nueva de una tabla: v = valores en orden, o los de omisión
  local r = {}
  for i, c in ipairs(t.tabla) do r[c[1]] = v and v[i] or (not v or v[i] == nil) and c[4] or nil end
  return r
end
local function tabla(c, F) local t = {}; for i, f in ipairs(F) do t[i] = X.fila(c, f) end; return t end
function X.defecto(m)
  local d = {}
  for _, c in ipairs(m.datos) do if c.tabla then d[c[1]] = tabla(c, c.filas) else d[c[1]] = c[4] end end
  return d
end
-- ejemplos: 1 es el del módulo; m.ej = { {nombre, {cambios}} }
function X.ejemplo(m, i)
  local d = X.defecto(m)
  local e = i > 1 and m.ej and m.ej[i - 1]
  if e then
    for _, c in ipairs(m.datos) do local v = e[2][c[1]]; if v ~= nil then d[c[1]] = c.tabla and tabla(c, v) or v end end
  end
  return d
end
function X.nombres(m) local t = { m.ej0 or "Ejemplo del módulo" }; for i, e in ipairs(m.ej or {}) do t[i + 1] = e[1] end; return t end
-- completa datos guardados con otra versión de la app: conserva lo que tenga el tipo esperado
function X.completar(m, g)
  local d = X.defecto(m)
  if type(g) ~= "table" then return d end
  for _, c in ipairs(m.datos) do
    local v = g[c[1]]
    if c.tabla then
      if type(v) == "table" and (#v > 0 or c.min == 0) then
        d[c[1]] = {}
        for i = 1, #v do
          local f = X.fila(c)
          for _, q in ipairs(c.tabla) do if type(v[i]) == "table" and type(v[i][q[1]]) == type(q[4]) then f[q[1]] = v[i][q[1]] end end
          d[c[1]][i] = f
        end
      end
    elseif type(v) == "number" and (type(c[3]) ~= "table" or c[3][v]) then d[c[1]] = v end
  end
  return d
end
-- pasa la sección y los datos de flujo de un módulo a otro; dice si pudo
function X.traer(m, d, de)
  local tiene = {}
  for _, c in ipairs(m.datos) do tiene[c[1]] = c end
  if not (tiene.s and de and de.s and tiene.s[3] == S.nombres) then return false end
  for _, k in ipairs(S.claves) do
    local v = de[k]
    if tiene[k] and v ~= nil then
      if type(v) == "table" then local t = {}; for i, f in ipairs(v) do t[i] = {}; for a, b in pairs(f) do t[i][a] = b end end; v = t end
      d[k] = v
    end
  end
  return true
end
return X
