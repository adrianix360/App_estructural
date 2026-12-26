-- core/unid.lua - Sistemas de unidades coherentes (fuerza, longitud, tiempo) y unidades de cada dato.
-- Cada dato se escribe en la unidad que quiera la persona; el calculo se hace en la unidad base del sistema.
local U = { g0 = 9.81 }
local KGF, LB, FT = 9.80665, 4.4482216152605, 0.3048

U.sis = {
  { id = "kn", nom = "SI: kN, m, kPa", F = 1000, L = 1 },
  { id = "n", nom = "SI: N, m, Pa", F = 1, L = 1 },
  { id = "tec", nom = "Técnico: kgf, m, kgf/m²", F = KGF, L = 1 },
  { id = "ing", nom = "Inglés: lb, pie, lb/pie²", F = LB, L = FT },
}
local IND = {}
for i, s in ipairs(U.sis) do IND[s.id] = i end
function U.get(id) return U.sis[IND[id]] end

-- unidad base de cada dimension en { kn, n, tec, ing }
local BASE = {
  F = { "kN", "N", "kgf", "lb" }, L = { "m", "m", "m", "pie" }, A = { "m²", "m²", "m²", "pie²" }, V = { "m³", "m³", "m³", "pie³" },
  p = { "kPa", "Pa", "kgf/m²", "lb/pie²" }, gam = { "kN/m³", "N/m³", "kgf/m³", "lb/pie³" }, Q = { "m³/s", "m³/s", "m³/s", "pie³/s" },
  vel = { "m/s", "m/s", "m/s", "pie/s" }, a = { "m/s²", "m/s²", "m/s²", "pie/s²" }, mu = { "kPa·s", "Pa·s", "kgf·s/m²", "lb·s/pie²" },
  nu = { "m²/s", "m²/s", "m²/s", "pie²/s" }, par = { "kN·m", "N·m", "kgf·m", "lb·pie" }, pot = { "kW", "W", "kgf·m/s", "lb·pie/s" },
  sig = { "kN/m", "N/m", "kgf/m", "lb/pie" }, w = { "rad/s", "rad/s", "rad/s", "rad/s" }, t = { "s", "s", "s", "s" },
  S = { "S", "S", "S", "S" }, ang = { "°", "°", "°", "°" }, temp = { "°C", "°C", "°C", "°C" }, pct = { "%", "%", "%", "%" },
}
-- unidades disponibles, con su factor a N, m y s (las densidades, a densidad relativa)
U.uds = {
  F = { { "N", 1 }, { "kN", 1000 }, { "kgf", KGF }, { "tf", 1000 * KGF }, { "lb", LB }, { "kip", 1000 * LB } },
  L = { { "m", 1 }, { "cm", 0.01 }, { "mm", 0.001 }, { "pie", FT }, { "pulg", FT / 12 } },
  A = { { "m²", 1 }, { "cm²", 1e-4 }, { "mm²", 1e-6 }, { "pie²", FT ^ 2 }, { "pulg²", FT ^ 2 / 144 } },
  V = { { "m³", 1 }, { "L", 1e-3 }, { "cm³", 1e-6 }, { "pie³", FT ^ 3 }, { "gal", 3.785411784e-3 } },
  p = { { "Pa", 1 }, { "kPa", 1000 }, { "MPa", 1e6 }, { "bar", 1e5 }, { "atm", 101325 }, { "kgf/m²", KGF }, { "kgf/cm²", KGF * 1e4 }, { "mca", 1000 * KGF }, { "mmHg", 133.322 }, { "psi", LB / FT ^ 2 * 144 }, { "lb/pie²", LB / FT ^ 2 } },
  gam = { { "N/m³", 1 }, { "kN/m³", 1000 }, { "kgf/m³", KGF }, { "lb/pie³", LB / FT ^ 3 } },
  Q = { { "m³/s", 1 }, { "L/s", 1e-3 }, { "L/min", 1e-3 / 60 }, { "m³/h", 1 / 3600 }, { "pie³/s", FT ^ 3 }, { "gpm", 3.785411784e-3 / 60 } },
  vel = { { "m/s", 1 }, { "cm/s", 0.01 }, { "km/h", 1 / 3.6 }, { "pie/s", FT } },
  a = { { "m/s²", 1 }, { "pie/s²", FT } },
  mu = { { "Pa·s", 1 }, { "kPa·s", 1000 }, { "cP", 1e-3 }, { "P", 0.1 }, { "kgf·s/m²", KGF }, { "lb·s/pie²", LB / FT ^ 2 } },
  nu = { { "m²/s", 1 }, { "cSt", 1e-6 }, { "St", 1e-4 }, { "pie²/s", FT ^ 2 } },
  par = { { "N·m", 1 }, { "kN·m", 1000 }, { "kgf·m", KGF }, { "lb·pie", LB * FT } },
  pot = { { "W", 1 }, { "kW", 1000 }, { "HP", 745.69987 }, { "CV", 75 * KGF }, { "kgf·m/s", KGF }, { "lb·pie/s", LB * FT } },
  sig = { { "N/m", 1 }, { "kN/m", 1000 }, { "kgf/m", KGF }, { "lb/pie", LB / FT } },
  w = { { "rad/s", 1 }, { "rpm", math.pi / 30 } }, t = { { "s", 1 }, { "min", 60 }, { "h", 3600 } },
  S = { { "S", 1 }, { "kN/m³", 1 / 9.81 }, { "kg/m³", 1 / 1000 }, { "g/cm³", 1 }, { "lb/pie³", 1 / 62.4 } },
}
local ING = { mm = "pulg", cm = "pulg", ["cm³"] = "pie³", ["cm²"] = "pulg²", kPa = "psi", min = "min", kW = "HP" }

function U.base(id, dim) local b = BASE[dim]; return b and b[IND[id]] or "" end
function U.factor(dim, nom)
  for _, q in ipairs(U.uds[dim] or {}) do if q[1] == nom then return q[2] end end
  return 1
end
-- factor de la unidad base del sistema
function U.fb(id, dim) return U.factor(dim, U.base(id, dim)) end
-- unidad con que arranca un campo en un sistema (f.ud: preferida en metrico; f.udi: en ingles)
function U.inicial(f, id)
  if not f.dim then return "" end
  if id == "ing" then return f.udi or ING[f.ud] or (f.dim == "p" and "psi") or (f.dim == "w" and "rpm") or U.base(id, f.dim) end
  return f.ud or (f.dim == "w" and "rpm") or U.base(id, f.dim)
end
function U.gw(id) return id == "kn" and U.g0 or id == "n" and 1000 * U.g0 or id == "tec" and 1000 or 62.4 end
function U.g(id) return id == "ing" and 32.2 or U.g0 end

-- numero para mostrar: s cifras significativas, sin ceros de relleno. En mudo (buscando una incognita) no escribe nada.
function U.N(v, s)
  if U.mudo then return "\1" end
  if type(v) ~= "number" then return tostring(v) end
  if v ~= v or v == 1 / 0 or v == -1 / 0 then return "—" end
  s = s or 5
  local a = math.abs(v)
  if a < 1e-10 then return "0" end
  if a >= 1e8 or a < 1e-3 then
    local m, e = string.format("%." .. (math.min(s, 4) - 1) .. "e", v):match("^(.-)e(.+)$")
    if m:find("%.") then m = m:gsub("0+$", ""):gsub("%.$", "") end
    return m .. "e" .. tonumber(e)
  end
  local d = math.max(0, s - 1 - math.floor(math.log(a) / math.log(10) + 1e-12))
  local t = string.format("%." .. d .. "f", v)
  if t:find("%.") then t = t:gsub("0+$", ""):gsub("%.$", "") end
  return t == "-0" and "0" or t
end
return U
