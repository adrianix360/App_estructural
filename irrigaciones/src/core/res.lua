-- core/res.lua - Resultado de un modulo: secciones, comprobaciones, memoria y graficos.
local U = require("core.unid")
local N = U.N
local R = {}
R.__index = R

function R.nuevo() return setmetatable({ sec = {}, comp = {}, mem = {}, graf = {}, faltan = {}, n = 0 }, R) end

-- abre un capitulo en los resultados y en la memoria
function R:cap(t) self:seccion(t); self:paso(t) end
-- calculo: resultado y memoria a la vez.
--   form: lado derecho con simbolos; sus: el mismo con # en el lugar de cada numero, seguido de los numeros.
--   sin desc queda solo en la memoria; con sim = nil no se escribe nada. Devuelve el valor.
function R:c(sim, val, uni, desc, form, sus, ...)
  if desc then self:dato(sim, val, uni, desc) end
  local v = (type(val) == "number" and N(val) or tostring(val)) .. (uni and uni ~= "" and " " .. uni or "")
  if form then
    self:form(sim .. " = " .. form)
    if sus then
      local a, i = { ... }, 0
      v = sus:gsub("#", function() i = i + 1; return a[i] and N(a[i]) or "?" end) .. " = " .. v
    end
    self:sus(sim .. " = " .. v)
  else self:sus((desc and desc .. ": " or "") .. sim .. " = " .. v) end
  return val
end

-- resultados
function R:seccion(t) self.sec[#self.sec + 1] = { t = t } end
function R:dato(sim, val, uni, desc, cifras)
  self.sec[#self.sec + 1] = { sim = sim, val = type(val) == "number" and N(val, cifras) or tostring(val), uni = uni or "", desc = desc }
  self.n = self.n + 1
end
function R:tabla(cab, filas) self.sec[#self.sec + 1] = { cab = cab, filas = filas } end
function R:nota(s) self.sec[#self.sec + 1] = { nota = s } end
-- c = true cumple, false no cumple, nil solo informa
function R:revisar(c, txt) self.comp[#self.comp + 1] = { c = c, txt = txt } end

-- memoria
function R:paso(t) self.np = (self.np or 0) + 1; self.mem[#self.mem + 1] = { k = "paso", s = self.np .. ". " .. t } end
function R:teo(s) self.mem[#self.mem + 1] = { k = "teo", s = s } end        -- explicacion (se oculta en la memoria breve)
function R:form(s) self.mem[#self.mem + 1] = { k = "form", s = s } end      -- ecuacion con simbolos
function R:sus(s) self.mem[#self.mem + 1] = { k = "sus", s = s } end        -- sustitucion con numeros
function R:mtabla(cab, filas) self.mem[#self.mem + 1] = { k = "tabla", cab = cab, filas = filas } end
function R:grafico(g) self.graf[#self.graf + 1] = g end

-- estado
function R:falta(s) self.faltan[#self.faltan + 1] = s end
function R:error(s) self.mal = self.mal or s end
function R:estado()
  if self.mal then return "REVISAR DATOS" end
  if #self.faltan > 0 then return "FALTA DATO" end
  local hay = false
  for _, c in ipairs(self.comp) do if c.c == false then return "NO CUMPLE" elseif c.c then hay = true end end
  return hay and "CUMPLE" or "RESUELTO"
end
return R
