-- core/unid.lua - Sistemas de unidades. Cada sistema es coherente (masa/volumen = densidad), asi que los modulos
-- calculan directamente en las unidades que ve la persona y la memoria sustituye los mismos numeros que ella escribio.
local U = { g = 9.81, rw = 1000 }

local LB, FT = 0.45359237, 0.3048
-- factores a kg, m, kPa y s
U.sis = {
  { id = "lab", nom = "Laboratorio: g, cm³, g/cm³", r = "ρ", m = "M",
    masa = { "g", 1e-3 }, vol = { "cm³", 1e-6 }, dens = { "g/cm³", 1000 }, lon = { "cm", 0.01 }, area = { "cm²", 1e-4 },
    esf = { "kPa", 1 }, k = { "cm/s", 0.01 }, q = { "cm³/s", 1e-6 } },
  { id = "kn", nom = "SI en pesos: kN, m³, kN/m³", r = "γ", m = "W",
    masa = { "kN" }, vol = { "m³", 1 }, dens = { "kN/m³" }, lon = { "m", 1 }, area = { "m²", 1 },
    esf = { "kPa", 1 }, k = { "m/s", 1 }, q = { "m³/s", 1 } },
  { id = "kg", nom = "SI en masas: kg, m³, kg/m³", r = "ρ", m = "M",
    masa = { "kg", 1 }, vol = { "m³", 1 }, dens = { "kg/m³", 1 }, lon = { "m", 1 }, area = { "m²", 1 },
    esf = { "kPa", 1 }, k = { "m/s", 1 }, q = { "m³/s", 1 } },
  { id = "t", nom = "Toneladas: t, m³, t/m³", r = "γ", m = "W",
    masa = { "t", 1000 }, vol = { "m³", 1 }, dens = { "t/m³", 1000 }, lon = { "m", 1 }, area = { "m²", 1 },
    esf = { "t/m²" }, k = { "m/s", 1 }, q = { "m³/s", 1 } },
  { id = "ing", nom = "Inglesas: lb, ft³, pcf", r = "γ", m = "W",
    masa = { "lb", LB }, vol = { "ft³", FT ^ 3 }, dens = { "pcf", LB / FT ^ 3 }, lon = { "ft", FT }, area = { "ft²", FT ^ 2 },
    esf = { "psf" }, k = { "ft/s", FT }, q = { "ft³/s", FT ^ 3 } },
}
local IND = {}
for i, s in ipairs(U.sis) do IND[s.id] = i end
local FIJAS = { pct = "%", mm = "mm", nada = "", temp = "°C", tiempo = "s", nm = "N/m", km = "km" }

function U.get(id) return U.sis[IND[id]] end
-- factor de la dimension al sistema base; los pesos dependen de g
function U.factor(id, dim)
  local s = U.get(id)
  if FIJAS[dim] or not s[dim] then return 1 end
  if s[dim][2] then return s[dim][2] end
  if id == "kn" then return 1000 / U.g end                -- kN y kN/m3 a kg y kg/m3
  if id == "t" then return U.g end                        -- t/m2 a kPa
  return LB * 9.80665 / FT ^ 2 / 1000                     -- psf a kPa
end
function U.txt(id, dim) return FIJAS[dim] or (U.get(id)[dim] or { "" })[1] end
function U.conv(v, dim, de, a) if de == a then return v end; return v * U.factor(de, dim) / U.factor(a, dim) end
-- densidad (o peso unitario) del agua en el sistema
function U.agua(id) return U.rw / U.factor(id, "dens") end

-- numero para mostrar: s cifras significativas, sin ceros de relleno
function U.N(v, s)
  if type(v) ~= "number" then return tostring(v) end
  if v ~= v or v == 1 / 0 or v == -1 / 0 then return "—" end
  s = s or 5
  local a = math.abs(v)
  if a < 1e-14 then return "0" end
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
