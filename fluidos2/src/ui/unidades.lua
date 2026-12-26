-- ui/unidades.lua - Unidades de presentación. Por dentro todo va en m, s, kPa, kW, kg.
--   U.set(i)          sistema rápido 1..4            U.poner(t)  una unidad por magnitud (índices)
--   U.val(cant, v)    interna -> presentación        U.int(cant, v)  presentación -> interna
--   U.et(cant)        etiqueta                       U.n(cant, v, sig)  número   U.t(cant, v, sig)  con unidad
local U = { i = 1, actual = "1", ver = 0 }
local abs, floor, log10 = math.abs, math.floor, math.log10
local FT = 0.3048
U.nombres = { "SI: L/s, m, kPa, kW", "SI: m³/s, m, kPa, kW", "Técnico: L/s, m, kgf/cm², CV", "Inglés: ft³/s, ft, psi, hp" }
-- magnitudes que se eligen: { nombre, { { etiqueta, factor } } }
U.MAG = {
  { "caudal", "Caudal", { { "L/s", 1000 }, { "m³/s", 1 }, { "m³/h", 3600 }, { "L/min", 60000 }, { "ft³/s", 1 / FT ^ 3 }, { "gal/min", 15850.323 } } },
  { "long", "Longitud y carga", { { "m", 1 }, { "ft", 1 / FT } } },
  { "diam", "Diámetro", { { "mm", 1000 }, { "cm", 100 }, { "m", 1 }, { "in", 1 / 0.0254 }, { "ft", 1 / FT } } },
  { "pres", "Presión", { { "kPa", 1 }, { "m.c.a.", 1 / 9.81 }, { "kgf/cm²", 1 / 98.0665 }, { "bar", 0.01 }, { "psi", 1 / 6.894757 } } },
  { "pot", "Potencia", { { "kW", 1 }, { "CV", 1 / 0.73549875 }, { "hp", 1 / 0.74569987 }, { "W", 1000 } } },
}
local PRE = { { 1, 1, 1, 1, 1 }, { 2, 1, 1, 1, 1 }, { 1, 1, 1, 3, 2 }, { 5, 2, 4, 5, 3 } }
local C = {}
function U.poner(t)
  U.sel = {}
  for i, g in ipairs(U.MAG) do
    local k = tonumber(t[i]) or 1
    if not g[3][k] then k = 1 end
    U.sel[i] = k
    C[g[1]] = { g[3][k][2], g[3][k][1] }
  end
  local ing = U.sel[2] == 2
  local f, l = ing and 1 / FT or 1, ing and "ft" or "m"
  C.vel = { f, l .. "/s" }; C.area = { f * f, l .. "²" }; C.vol = { f ^ 3, l .. "³" }; C.cunit = { f * f, l .. "²/s" }
  C.fesp = { f * f, l .. "³/" .. l }
  C.rug = ing and { 1000 * f, "0.001 ft" } or { 1000, "mm" }
  C.corto = ing and { 1 / 0.0254, "in" } or { 1000, "mm" }
  C.modE = ing and { 1 / 6.894757e6, "10^6 psi" } or { 1e-6, "GPa" }
  C.esf = ing and { 20.885434, "lb/ft²" } or { 1000, "Pa" }
  C.nu = ing and { 1e5 * f * f, "·1e-5 ft²/s" } or { 1e6, "cSt" }
  U.ver = U.ver + 1
  U.i, U.actual = 0, table.concat(U.sel, "-")
  for i, p in ipairs(PRE) do if table.concat(p, "-") == U.actual then U.i = i end end
end
C.tiempo, C.hora, C.min, C.ano = { 1, "s" }, { 1, "h" }, { 1, "min" }, { 1, "años" }
C.pct, C.ang, C.temp, C.hab, C.dot, C.dinero = { 1, "%" }, { 1, "°" }, { 1, "°C" }, { 1, "hab" }, { 1, "L/hab/día" }, { 1, "" }
C.gam, C.rho, C.visc, C.rpm = { 1, "kN/m³" }, { 1, "kg/m³" }, { 1000, "mPa·s" }, { 1, "rpm" }
C.kwh = { 1, "$/kWh" }
function U.set(i) i = tonumber(i); if i and PRE[i] then U.poner(PRE[i]); return true end return false end
function U.nombre() return U.i > 0 and U.nombres[U.i]:gsub("^.-: ", "") or C.caudal[2] .. ", " .. C.long[2] .. ", " .. C.pres[2] .. ", " .. C.pot[2] end
function U.viejo() return true end
U.poner(PRE[1])

local function f(c) return c and C[c] and C[c][1] or 1 end
function U.val(c, v) return v * f(c) end
function U.int(c, v) return v / f(c) end
function U.et(c) return c and C[c] and C[c][2] or "" end
-- número con cifras significativas; con exponente solo si es muy chico o muy grande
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
