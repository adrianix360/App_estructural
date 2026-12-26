-- ui/unidades.lua - Unidades de presentacion (docs/interfaz.md §2).
-- El modelo SIEMPRE esta en kN, m, rad (E en kN/m2, A en m2, I en m4). Este modulo solo convierte
-- lo que se ve y lo que se teclea. Sistema = "fuerza-longitud" (30 combinaciones).
--   U.actual  "kN-m", "kip-ft"...   U.fu, U.lu  partes    U.ver  sube con cada cambio de sistema
--   U.set(nombre) -> bool      U.siguiente() -> nombre (favoritos: U.sistemas)
--   U.factor(cant)             presentacion = interna * factor
--   U.de_interna(cant, v)      U.a_interna(cant, v)           U.etiqueta(cant) -> "kN", "kN/m", ...
--   U.num(v, sig)              numero con cifras significativas (sin notacion cientifica)
--   U.txt(cant, v, sig)        "45 kN·m"                      U.defecto(cant) valor tipico para formularios
--   U.len(v, sig)              longitud interna (m) -> numero en la longitud elegida (sin unidad)
--   U.redondo(x) / U.canto_def(x)   medida interna "redonda" en el sistema, cerca de x m
--   U.viejo()                  true en kN-m, N-m y tf-m (sus textos no cambian)
-- cant: fuerza, long, dist, momento, mdist (momento repartido), E, A, I, desp, giro, temp, alfa, canto, rig (fuerza/long), rigrot.
local U = {}

local floor, abs, log10 = math.floor, math.abs, math.log10
local format = string.format

local TF = 9.80665                       -- 1 tf = 9.80665 kN
local LBF = 4.4482216152605              -- 1 lbf = 4.4482216152605 N
U.TF = TF
U.fuerzas = { "kN", "N", "tf", "kgf", "lbf", "kip" }
U.longitudes = { "mm", "cm", "m", "in", "ft" }
U.sistemas = { "kN-m", "N-m", "tf-m", "kip-ft" }     -- favoritos (Q)

-- unidades por kN y por m
local F = { N = 1000, kN = 1, kgf = 1000 / TF, tf = 1 / TF, lbf = 1000 / LBF, kip = 1 / LBF }
local L = { mm = 1000, cm = 100, m = 1, ["in"] = 1 / 0.0254, ft = 1 / 0.3048 }
-- medida "redonda": unidades de longitud que se ofrecen por cada metro
local R = { mm = 1000, cm = 100, m = 1, ["in"] = 40, ft = 3 }

-- cant = { factor de interna a presentacion, etiqueta }. E depende de la fuerza; seccion,
-- desplazamientos y temperatura, de si la longitud es inglesa (in, ft).
local function tabla(f, l)
  local ff, ll = F[f], L[l]
  local T = {
    fuerza = { ff, f }, long = { ll, l }, dist = { ff / ll, f .. "/" .. l }, momento = { ff * ll, f .. "·" .. l },
    mdist = { ff, f .. "·" .. l .. "/" .. l }, rig = { ff / ll, f .. "/" .. l }, rigrot = { ff * ll, f .. "·" .. l .. "/rad" },
  }
  T.pres = { ff / ll / ll, f .. "/" .. l .. "²" }
  T.peso = { ff / ll / ll / ll, f .. "/" .. l .. "³" }
  T.masa = { ff / ll, f .. "·s²/" .. l }
  if f == "kgf" or f == "tf" then T.E = { 1000 / TF / 1e4, "kgf/cm²" }
  elseif f == "lbf" then T.E = { ff * 0.0254 * 0.0254, "psi" }
  elseif f == "kip" then T.E = { ff * 0.0254 * 0.0254, "ksi" }
  else T.E = { 1e-6, "GPa" } end
  if l == "in" or l == "ft" then
    local i = L["in"]
    T.A, T.I = { i * i, "in²" }, { i * i * i * i, "in4" }
    T.desp, T.canto = { i, "in" }, { i, "in" }
    T.temp, T.alfa = { 1.8, "°F" }, { 1e6 / 1.8, "1e-6/°F" }
  else
    T.A, T.I = { 1e4, "cm²" }, { 1e8, "cm4" }
    T.desp, T.canto = { 1000, "mm" }, { 100, "cm" }
    T.temp, T.alfa = { 1, "°C" }, { 1e6, "1e-6/°C" }
  end
  T.giro = { 1000, "mrad" }
  if f == "N" and l == "m" then          -- SI puro
    T.E, T.A, T.I = { 1000, "Pa" }, { 1, "m²" }, { 1, "m4" }
    T.desp, T.canto, T.giro = { 1, "m" }, { 1, "m" }, { 1, "rad" }
  end
  return T
end

U.ver = 0
local cur

function U.set(nombre)
  if type(nombre) ~= "string" then return false end
  local f, l = nombre:match("^(%a+)%-(%a+)$")
  if not (F[f] and L[l]) then return false end
  if nombre ~= U.actual then
    U.actual, U.fu, U.lu = nombre, f, l
    cur = tabla(f, l)
    U.ver = U.ver + 1
  end
  return true
end

U.set("kN-m")
U.ver = 0

function U.indice()
  for i = 1, #U.sistemas do if U.sistemas[i] == U.actual then return i end end
  return 0
end

function U.siguiente()
  U.set(U.sistemas[U.indice() % #U.sistemas + 1])
  return U.actual
end

-- EI relativo: el valor calculado en kN y m pasa a la longitud elegida (y·EI ~ L³, θ·EI ~ L²)
function U.rel(cant) return cur.long[1] ^ (cant == "desp" and 3 or 2) end

function U.viejo(n)
  n = n or U.actual
  return n == "kN-m" or n == "N-m" or n == "tf-m"
end

function U.factor(cant) return cur[cant][1] end
function U.etiqueta(cant) return cur[cant][2] end
function U.de_interna(cant, v) return v * cur[cant][1] end
function U.a_interna(cant, v) return v / cur[cant][1] end

-- 10 kN (o kN/m, kN·m) en la unidad elegida, redondeado a 1, 2 o 5
function U.defecto(cant)
  if not (cant == "fuerza" or cant == "dist" or cant == "momento" or cant == "mdist") then return 1 end
  local v = 10 * cur[cant][1]
  local p = 10 ^ floor(log10(v))
  local m = v / p
  if m < 1.5 then return p elseif m < 3.2 then return 2 * p elseif m < 7.1 then return 5 * p end
  return 10 * p
end

function U.redondo(x) return x * R[U.lu] / cur.long[1] end
function U.canto_def(x)
  if cur.canto[2] == "in" then return x * 40 / cur.canto[1] end
  return x
end

-- Cifras significativas sin notacion cientifica; |v| < 1e-6 se muestra 0.
function U.num(v, sig)
  if v ~= v then return "nan" end
  local a = abs(v)
  if a < 1e-6 then return "0" end
  sig = sig or 4
  local d = sig - 1 - floor(log10(a) + 1e-12)
  if d < 0 then d = 0 elseif d > 8 then d = 8 end
  local s = format("%." .. d .. "f", v)
  if s:find(".", 1, true) then
    s = s:gsub("0+$", "")
    s = s:gsub("%.$", "")
  end
  if s == "-0" then s = "0" end
  return s
end

-- valor interno -> "45 kN·m" en el sistema actual
function U.txt(cant, v, sig)
  return U.num(v * cur[cant][1], sig) .. " " .. cur[cant][2]
end

function U.len(v, sig) return U.num(v * cur.long[1], sig) end

return U
