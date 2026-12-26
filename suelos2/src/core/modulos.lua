-- core/modulos.lua - Familias y módulos, y valores por omisión de sus datos.
local X = {}
X.fam = {
  { "Esfuerzos", "es1" },
  { "Consolidación", "co1", "co2", "co3", "co4", "co5" },
  { "Resistencia", "rc1", "rc2", "rc3", "rc4", "rc5" },
  { "Empujes y muros", "em1", "em2" },
  { "Taludes", "ta1", "ta2", "ta3", "ta4" },
  { "Zapatas", "cp1" },
  { "Pilotes", "pi1", "pi2" },
}
X.m = {}
for _, f in ipairs(X.fam) do
  for i = 2, #f do local m = require("mod." .. f[i]); m.id = f[i]; X.m[f[i]] = m end
end
function X.fila(t, v)                -- fila nueva de una tabla: v = valores en orden, o los de omisión
  local r = {}
  for i, c in ipairs(t.tabla) do r[c[1]] = v and v[i] or (not v or v[i] == nil) and c[4] or nil end
  return r
end
function X.defecto(m)
  local d = {}
  for _, c in ipairs(m.datos) do
    if c.tabla then
      d[c[1]] = {}
      for i, f in ipairs(c.filas) do d[c[1]][i] = X.fila(c, f) end
    else d[c[1]] = c[4] end
  end
  return d
end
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
return X
