-- ui/buscar.lua: diálogo y lista de resultados de "Buscar x" (docs/interfaz.md §1).
--   UB.abrir()   requiere resultados vigentes (lo comprueba H.buscar_x)
local B = require("core.buscar")
local D = require("ui.dialogo")
local Res = require("ui.resultados")
local U = require("ui.unidades")

local UB = {}

local CAMPOS = { "N", "V", "M", "th", "y" }
local NOMBRE = { N = "N", V = "V", M = "M", th = "θ", y = "y" }
local CANT = { N = "fuerza", V = "fuerza", M = "momento", th = "giro", y = "desp" }
local TITULO = "Buscar x"

-- factor (interna -> pantalla) y unidad de un campo; con EI relativo θ e y son ×1/EI
local function unidad(campo)
  if Res.res.rel and (campo == "th" or campo == "y") then return U.rel(CANT[campo]), "×1/EI" end
  return U.factor(CANT[campo]), U.etiqueta(CANT[campo])
end

local function linea(it, campo, v)
  local k = unidad(campo)
  local L = it.L
  local s, uL = "B" .. it.e .. "  x=", U.etiqueta("long")
  if it.tipo == "intervalo" then
    return "B" .. it.e .. "  x de " .. U.len(it.x0) .. " a " .. U.len(it.x1) .. " " .. U.etiqueta("long") .. "  "
      .. NOMBRE[campo] .. "=" .. v .. " (constante)"
  end
  s = s .. U.len(it.x) .. " " .. uL .. "  x/L=" .. U.num(it.x / L, 3) .. "  "
  if it.tipo == "salto" then
    return s .. "salto: de " .. U.num(it.de * k) .. " a " .. U.num(it.a * k)
  end
  s = s .. NOMBRE[campo] .. "=" .. v
  if it.lado then s = s .. " (" .. it.lado .. ".)" end
  return s
end

-- valor en unidades actuales; barra = nil busca en todas
function UB.buscar(campo, valor, barra)
  local k, u = unidad(campo)
  local interno = valor / k
  local r = B.buscar(Res.res, campo, interno, barra and { barra } or nil)
  local v = U.num(valor, 6)
  local que = NOMBRE[campo] .. " = " .. v .. " " .. u
  if #r.items == 0 then
    -- el máximo o el mínimo escrito como se ve en pantalla (redondeado) cuenta como ese extremo
    for _, ext in ipairs({ r.max, r.min }) do
      if #r.items == 0 and U.num(ext * k) == U.num(valor) then
        interno = ext
        r = B.buscar(Res.res, campo, ext, barra and { barra } or nil)
        v = U.num(ext * k, 6)
        que = NOMBRE[campo] .. " = " .. v .. " " .. u
      end
    end
  end
  if #r.items == 0 then
    local donde = barra and ("En la barra " .. barra) or "En todas las barras"
    D.aviso("No hay ningún x con " .. que .. ".\n" .. donde .. ", " .. NOMBRE[campo] .. " va de "
      .. U.num(r.min * k, 6) .. " a " .. U.num(r.max * k, 6) .. " " .. u .. ".", TITULO)
    return r
  end
  local items = {}
  for i = 1, #r.items do items[i] = linea(r.items[i], campo, v) end
  local n = #items
  D.menu({
    titulo = que .. "  (" .. n .. (n == 1 and " resultado)" or " resultados)"),
    items = items,
    ancho = 310,
    elegir = function(i)
      if Res.res then Res.ir_a(campo, r.items[i], interno, r.tol) end
    end,
  })
  return r
end

function UB.abrir()
  local activa = Res.barra_activa()
  local etqs, sel = {}, 3
  for i = 1, #CAMPOS do
    local _, u = unidad(CAMPOS[i])
    etqs[i] = NOMBRE[CAMPOS[i]] .. (CAMPOS[i] == "y" and " local" or "") .. " (" .. u .. ")"
    if CAMPOS[i] == Res.modo then sel = i end
  end
  if Res.modo == "def" then sel = 5 end
  D.form({
    titulo = TITULO .. ": ¿dónde vale tanto?",
    campos = {
      { id = "campo", etq = "Magnitud", tipo = "opcion", opciones = etqs, valor = sel },
      { id = "valor", etq = "Valor", valor = 0 },
      { id = "alc", etq = "Alcance", tipo = "opcion", valor = 1,
        opciones = { "Todas las barras", "Barra " .. activa } },
    },
    aceptar = function(d)
      if not Res.res then return "No hay resultados" end
      UB.buscar(CAMPOS[d.campo], d.valor, d.alc == 2 and activa or nil)
    end,
  })
end

return UB
