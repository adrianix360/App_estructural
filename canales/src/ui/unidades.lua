-- ui/unidades.lua - Unidades de presentación. Los datos y los cálculos van siempre en m, s, kN y kPa.
--   U.set(i)         1 SI (m, m³/s)   2 laboratorio (cm, L/s)   3 inglés (ft, cfs)
--   U.val(cant, v)   interna -> presentación     U.int(cant, v)  presentación -> interna
--   U.et(cant)       etiqueta ("" si no tiene)   U.n(cant, v, sig)  número   U.t(cant, v, sig)  número con unidad
--   U.g(), U.gw()    gravedad (m/s²) y peso unitario del agua (kN/m³)
local U = { i = 1, actual = "1", nombres = { "SI: m, m³/s", "Laboratorio: cm, L/s", "Inglés: ft, ft³/s" } }
local abs, floor, log10 = math.abs, math.floor, math.log10
local FT, LB = 0.3048, 0.0044482216152605
local C = {
  tir = { { 1, "m" }, { 100, "cm" }, { 1 / FT, "ft" } },
  long = { { 1, "m" }, { 1, "m" }, { 1 / FT, "ft" } },
  area = { { 1, "m²" }, { 1e4, "cm²" }, { 1 / FT ^ 2, "ft²" } },
  prim = { { 1, "m³" }, { 1e6, "cm³" }, { 1 / FT ^ 3, "ft³" } },
  q = { { 1, "m³/s" }, { 1000, "L/s" }, { 1 / FT ^ 3, "ft³/s" } },
  qu = { { 1, "m²/s" }, { 1000, "L/s/m" }, { 1 / FT ^ 2, "ft²/s" } },
  vel = { { 1, "m/s" }, { 100, "cm/s" }, { 1 / FT, "ft/s" } },
  chezy = { { 1, "m½/s" }, { 1, "m½/s" }, { FT ^ -0.5, "ft½/s" } },
  cort = { { 1000, "Pa" }, { 1000, "Pa" }, { FT ^ 2 / LB, "lb/ft²" } },
  fuerza = { { 1, "kN" }, { 1000, "N" }, { 1 / LB, "lb" } },
  pot = { { 1, "kW" }, { 1000, "W" }, { 1 / 0.745699872, "hp" } },
  pres = { { 1, "kPa" }, { 1, "kPa" }, { FT ^ 2 / LB / 144, "psi" } },
  visc = { { 1e6, "mm²/s" }, { 1e6, "mm²/s" }, { 1e5 / FT ^ 2, "ft²/s·1e-5" } },
  rug = { { 1000, "mm" }, { 1000, "mm" }, { 1 / FT, "ft" } },
  ang = { { 1, "°" }, { 1, "°" }, { 1, "°" } },
  pct = { { 1, "%" }, { 1, "%" }, { 1, "%" } },
  tiem = { { 1, "s" }, { 1, "s" }, { 1, "s" } },
}
function U.set(i)
  i = tonumber(i)
  if i and U.nombres[i] then U.i, U.actual = i, tostring(i); return true end
  return false
end
function U.viejo() return true end
local function f(c) return c and C[c] and C[c][U.i][1] or 1 end
function U.val(c, v) return v * f(c) end
function U.int(c, v) return v / f(c) end
function U.et(c) return c and C[c] and C[c][U.i][2] or "" end
function U.g() return U.i == 3 and 32.2 * FT or 9.81 end
function U.gw() return U.i == 3 and 62.4 * LB / FT ^ 3 or 9.81 end
function U.serie(c, L) local t, k = {}, f(c); for i, v in ipairs(L) do t[i] = v * k end; return t end

-- número con cifras significativas; notación con exponente solo si es muy chico o muy grande
function U.num(v, sig)
  if type(v) ~= "number" then return tostring(v) end
  if v ~= v then return "-" end
  if v == math.huge then return "∞" elseif v == -math.huge then return "-∞" end
  sig = sig or 5
  local a = abs(v)
  if a < 1e-12 then return "0" end
  if a >= 1e7 or a < 1e-4 then
    return (string.format("%." .. (sig - 1) .. "e", v):gsub("%.?0*e", "e"):gsub("e%+0*", "e"):gsub("e%-0*", "e-"))
  end
  local d = sig - 1 - floor(log10(a) + 1e-12)
  if d < 0 then d = 0 end
  local s = string.format("%." .. d .. "f", v)
  if s:find(".", 1, true) then s = s:gsub("0+$", ""):gsub("%.$", "") end
  return s == "-0" and "0" or s
end
function U.n(c, v, sig) return U.num(type(v) == "number" and v * f(c) or v, sig) end
function U.t(c, v, sig)
  local e = U.et(c)
  if e == "" then return U.n(c, v, sig) end
  return U.n(c, v, sig) .. ((e == "°" or e == "%") and "" or " ") .. e
end
return U
