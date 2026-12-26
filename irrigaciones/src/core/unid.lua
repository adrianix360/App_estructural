-- core/unid.lua - Unidades (SI) y formato de numeros. La dimension de cada dato es el texto de su unidad.
local U = { g = 9.81, rw = 1000 }
U.sis = { { id = "si", nom = "SI" } }
function U.get(id) if id == "si" then return U.sis[1] end end
function U.txt(_, dim) return dim or "" end
function U.conv(v) return v end
-- peso unitario del agua, kN/m3
function U.gw() return U.rw * U.g / 1000 end

-- numero para mostrar: s cifras significativas, sin ceros de relleno
function U.N(v, s)
  if type(v) ~= "number" then return tostring(v) end
  if v ~= v or v == 1 / 0 or v == -1 / 0 then return "—" end
  s = s or 5
  local a = math.abs(v)
  if a < 1e-12 then return "0" end
  if a >= 1e8 or a < 1e-4 then
    local m, e = string.format("%." .. (math.min(s, 4) - 1) .. "e", v):match("^(.-)e(.+)$")
    if m:find("%.") then m = m:gsub("0+$", ""):gsub("%.$", "") end
    return m .. "e" .. tonumber(e)
  end
  local d = math.min(7, math.max(0, s - 1 - math.floor(math.log(a) / math.log(10) + 1e-12)))
  local t = string.format("%." .. d .. "f", v)
  if t:find("%.") then t = t:gsub("0+$", ""):gsub("%.$", "") end
  return t == "-0" and "0" or t
end
return U
