-- core/res.lua - Resultado de un modulo: secciones, comprobaciones, memoria y graficos.
local U = require("core.unid")
local N = U.N
local R = {}
R.__index = R
-- varias expresiones en un mismo texto se escriben con espacios de separacion; en pantalla quedan con punto y coma
local function sep(s) return (s:gsub("%s%s+%(", " ("):gsub("([;,:])%s%s+", "%1 "):gsub("%s%s+", "; ")) end
R.sep = sep

function R.nuevo(u) return setmetatable({ u = u, sec = {}, comp = {}, mem = {}, graf = {}, faltan = {}, n = 0, v = {} }, R) end

-- resultados
function R:seccion(t) self.sec[#self.sec + 1] = { t = t }; return self end
function R:dato(sim, val, uni, desc, cifras)
  self.sec[#self.sec + 1] = { sim = sim, val = type(val) == "number" and N(val, cifras) or tostring(val), uni = uni or "", desc = desc }
  self.n = self.n + 1
end
function R:tabla(cab, filas, an) self.sec[#self.sec + 1] = { cab = cab, filas = filas, an = an } end
function R:nota(s) self.sec[#self.sec + 1] = { nota = s } end
-- c = true cumple, false no cumple, nil no evaluado
function R:revisar(c, txt) self.comp[#self.comp + 1] = { c = c, txt = txt } end

-- memoria
function R:paso(t) self.np = (self.np or 0) + 1; self.mem[#self.mem + 1] = { k = "paso", s = "PASO " .. self.np .. " · " .. t } end
function R:teo(s) self.mem[#self.mem + 1] = { k = "teo", s = s } end        -- explicacion (se oculta en la memoria breve)
function R:form(s) self.mem[#self.mem + 1] = { k = "form", s = sep(s) } end      -- ecuacion con simbolos
function R:sus(s) self.mem[#self.mem + 1] = { k = "sus", s = sep(s) } end        -- sustitucion con numeros
function R:mtabla(cab, filas) self.mem[#self.mem + 1] = { k = "tabla", cab = cab, filas = filas } end

-- estado
function R:falta(s) self.faltan[#self.faltan + 1] = s end
function R:error(s) self.mal = self.mal or s end
function R:estado()
  if self.mal then return "INCOMPATIBLE" end
  if #self.faltan > 0 then return "FALTA DATO" end
  return "RESUELTO"
end
return R
