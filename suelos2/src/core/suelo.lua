-- core/suelo.lua - Perfil de estratos horizontales con nivel freático.
-- L = { {h =, g = γ húmedo, gs = γ saturado}, ... }; nf = profundidad del agua; q = sobrecarga.
local S = {}
-- esfuerzo total, presión de poros y esfuerzo efectivo a la profundidad z (el último estrato se prolonga)
function S.en(L, nf, gw, z, q)
  local s, t = q or 0, 0
  for i, e in ipairs(L) do
    local b = i == #L and math.max(z, t + e.h) or t + e.h
    local a, c = t, math.min(z, b)
    if c > a then
      local seco = math.max(0, math.min(c, nf) - a)
      s = s + seco * e.g + (c - a - seco) * e.gs
    end
    t = b
    if z <= t then break end
  end
  local u = math.max(0, z - nf) * gw
  return s, u, s - u
end
function S.estrato(L, z)
  local t = 0
  for i, e in ipairs(L) do t = t + e.h; if z <= t + 1e-9 or i == #L then return e, i end end
end
function S.alto(L) local t = 0; for _, e in ipairs(L) do t = t + e.h end; return t end
return S
