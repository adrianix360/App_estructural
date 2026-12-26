-- core/reg.lua - Registro del cálculo: resultados, memoria paso a paso y comprobaciones.
local U = require("ui.unidades")
local R = {}
R.__index = R
function R.nuevo() return setmetatable({ res = {}, mem = {}, chk = {}, v = {} }, R) end
-- memoria
function R:tit(s) self.mem[#self.mem + 1] = { t = s } end
function R:txt(s) self.mem[#self.mem + 1] = s end
-- ecuación: nombre = fórmula = sustitución = valor
function R:ec(nom, form, sust, v, cant, sig)
  local val = v ~= nil and U.t(cant, v, sig) or nil
  self.mem[#self.mem + 1] = { ec = nom, f = form, s = sust, v = val }
end
-- resultado principal (primera pestaña de resultados)
function R:sec(s) self.res[#self.res + 1] = { t = s } end
function R:dato(nom, v, cant, nota, sig) self.res[#self.res + 1] = { k = nom, v = type(v) == "string" and v or U.t(cant, v, sig), n = nota } end
function R:nota(s) self.res[#self.res + 1] = s end
-- tabla en resultados ("r"), memoria ("m") o ambas (sin destino)
function R:tabla(cab, filas, dest)
  local b = { cab = cab, filas = filas }
  if dest ~= "m" then self.res[#self.res + 1] = b end
  if dest ~= "r" then self.mem[#self.mem + 1] = b end
end
function R:cumple(txt, ok) self.chk[#self.chk + 1] = { txt, ok and true or false } end
-- resultado que aparece como titular en la pantalla
function R:titular(s) self.cab = s end
return R
