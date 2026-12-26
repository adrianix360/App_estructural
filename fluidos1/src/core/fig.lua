-- core/fig.lua - Lista de trazos de una figura en coordenadas reales (x a la derecha, z hacia arriba).
-- ui/figura.lua la dibuja a escala; flechas, cotas y textos tienen tamano fijo en pantalla.
local F = {}
F.__index = F
function F.nueva() return setmetatable({ ops = {} }, F) end
local function add(f, o) f.ops[#f.ops + 1] = o; return f end
-- color del liquido segun su densidad relativa
function F.liq(S) return S < 0.05 and "gas" or S < 0.97 and "aceite" or S <= 1.06 and "agua" or S < 6 and "denso" or "merc" end
function F:pol(p, est, borde) return add(self, { k = "pol", p = p, e = est, b = borde }) end   -- poligono relleno
function F:lin(p, est) return add(self, { k = "lin", p = p, e = est or "fina" }) end           -- fina, muro, raya, azul, naranja
function F:rec(x1, z1, x2, z2, est, borde) return self:pol({ x1, z1, x2, z1, x2, z2, x1, z2 }, est, borde) end
function F:niv(x, z) return add(self, { k = "niv", x = x, z = z }) end
-- flecha en (x, z) hacia el angulo a (grados). llega = true: la punta queda en el punto
function F:fl(x, z, a, txt, col, llega, largo) return add(self, { k = "fl", x = x, z = z, a = a, t = txt, c = col or "rojo", l = llega, n = largo }) end
function F:cota(x1, z1, x2, z2, txt, off) return add(self, { k = "cota", x1 = x1, z1 = z1, x2 = x2, z2 = z2, t = txt, o = off or 14 }) end
function F:txt(x, z, s, col, an, dx, dy) return add(self, { k = "txt", x = x, z = z, s = s, c = col, an = an or "c", dx = dx or 0, dy = dy or 0 }) end
function F:pt(x, z, s, hueco) return add(self, { k = "pt", x = x, z = z, s = s, h = hueco }) end
function F:giro(x, z, txt) return add(self, { k = "giro", x = x, z = z, t = txt }) end
-- liquidos de un lado entre dos contornos: xl(z) y xr(z), desde la cota zb hasta la superficie
function F:capas(l, zb, xl, xr, n, gas)
  local H = require("core.hidro")
  local C = H.cotas(l)
  if type(xl) == "number" then local v = xl; xl = function() return v end end
  if type(xr) == "number" then local v = xr; xr = function() return v end end
  local function banda(a, b, est)
    if b - a <= 0 then return end
    local p, q = {}, {}
    n = n or 1
    for i = 0, n do local z = a + (b - a) * i / n; p[#p + 1] = xr(z); p[#p + 1] = z end
    for i = n, 0, -1 do local z = a + (b - a) * i / n; p[#p + 1] = xl(z); p[#p + 1] = z end
    self:pol(p, est)
  end
  for i = 1, #C do
    local b = C[i]; local a = i < #C and math.max(zb, C[i + 1]) or zb
    banda(a, b, F.liq(l.S[i]))
    if i > 1 and b > zb then self:lin({ xl(b), b, xr(b), b }, "raya") end
  end
  if l.zs > zb then
    if gas and gas > 0 then banda(l.zs, l.zs + gas, "gas") end
    self:lin({ xl(l.zs), l.zs, xr(l.zs), l.zs }, "azul")
  end
  return self
end
return F
