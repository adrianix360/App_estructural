-- ui/unidades.lua - Unidades de presentación. Los datos y los cálculos van siempre en kN, m, kPa, días y grados.
--   U.set(i)         1 kN-m   2 t-m   3 kg/cm²   4 lb-ft
--   U.val(cant, v)   interna -> presentación     U.int(cant, v)  presentación -> interna
--   U.et(cant)       etiqueta ("" si no tiene)   U.n(cant, v, sig)  número   U.t(cant, v, sig)  número con unidad
--   U.gw()           peso unitario del agua (kN/m³) que corresponde al sistema
local U = { i = 1, actual = "1", nombres = { "kN, m, kPa", "t, m, t/m²", "kg, m, kg/cm²", "lb, ft, psf" } }
local abs, floor, log10 = math.abs, math.floor, math.log10
local G, LB, FT = 9.80665, 0.0044482216152605, 0.3048
local PSF = LB / (FT * FT)

-- cant = { por sistema: {factor, etiqueta} }
local C = {
  fuerza = { { 1, "kN" }, { 1 / G, "t" }, { 1000 / G, "kg" }, { 1 / LB, "lb" } },
  flin = { { 1, "kN/m" }, { 1 / G, "t/m" }, { 1000 / G, "kg/m" }, { FT / LB, "lb/ft" } },
  long = { { 1, "m" }, { 1, "m" }, { 1, "m" }, { 1 / FT, "ft" } },
  area = { { 1, "m²" }, { 1, "m²" }, { 1, "m²" }, { 1 / FT ^ 2, "ft²" } },
  peso = { { 1, "kN/m³" }, { 1 / G, "t/m³" }, { 1 / G, "g/cm³" }, { FT ^ 3 / LB, "pcf" } },
  pres = { { 1, "kPa" }, { 1 / G, "t/m²" }, { 0.1 / G, "kg/cm²" }, { 1 / PSF, "psf" } },
  mod = { { 0.001, "MPa" }, { 1 / G, "t/m²" }, { 0.1 / G, "kg/cm²" }, { 1 / PSF / 144, "psi" } },
  mom = { { 1, "kN·m" }, { 1 / G, "t·m" }, { 1000 / G, "kg·m" }, { 1 / (LB * FT), "lb·ft" } },
  moml = { { 1, "kN·m/m" }, { 1 / G, "t·m/m" }, { 1000 / G, "kg·m/m" }, { 1 / LB, "lb·ft/ft" } },
  desp = { { 1000, "mm" }, { 100, "cm" }, { 100, "cm" }, { 1 / 0.0254, "in" } },
  lab = { { 1000, "mm" }, { 1000, "mm" }, { 1000, "mm" }, { 1 / 0.0254, "in" } },
  alab = { { 1e4, "cm²" }, { 1e4, "cm²" }, { 1e4, "cm²" }, { 1 / 0.0254 ^ 2, "in²" } },
  flab = { { 1000, "N" }, { 1000 / G, "kg" }, { 1000 / G, "kg" }, { 1 / LB, "lb" } },
  mv = { { 1, "m²/kN" }, { G, "m²/t" }, { 10 * G, "cm²/kg" }, { PSF, "ft²/lb" } },
  -- interna: m²/día y m/día
  cv = { { 1e4 / 86400, "cm²/s" }, { 1e4 / 86400, "cm²/s" }, { 1e4 / 86400, "cm²/s" }, { 1 / FT ^ 2, "ft²/día" } },
  perm = { { 100 / 86400, "cm/s" }, { 100 / 86400, "cm/s" }, { 100 / 86400, "cm/s" }, { 1 / FT, "ft/día" } },
  ang = { { 1, "°" }, { 1, "°" }, { 1, "°" }, { 1, "°" } },
  dia = { { 1, "días" }, { 1, "días" }, { 1, "días" }, { 1, "días" } },
  ano = { { 1, "años" }, { 1, "años" }, { 1, "años" }, { 1, "años" } },
  min = { { 1, "min" }, { 1, "min" }, { 1, "min" }, { 1, "min" } },
  pct = { { 1, "%" }, { 1, "%" }, { 1, "%" }, { 1, "%" } },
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
function U.gw() return U.i == 1 and 9.81 or U.i == 4 and 62.4 * LB / FT ^ 3 or G end

-- número con cifras significativas; notación con exponente solo si es muy chico o muy grande
function U.num(v, sig)
  if type(v) ~= "number" then return tostring(v) end
  if v ~= v then return "-" end
  if v == math.huge then return "∞" elseif v == -math.huge then return "-∞" end
  sig = sig or 4
  local a = abs(v)
  if a < 1e-12 then return "0" end
  if a >= 1e7 or a < 1e-3 then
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
