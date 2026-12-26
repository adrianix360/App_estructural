-- ui/variable.lua - Dialogo "Sección variable" con perfil de la barra. Geometria en core/variable.
--   VD.abrir(e)        menu del tipo de seccion y formulario; crea en un paso de deshacer y llama
--                      VD.al_crear(e, info) (lo pone ui.herramientas)
--   VD.memoria         ultimos valores (sesion, internos)
local ED = require("ui.modelo_ed")
local D = require("ui.dialogo")
local U = require("ui.unidades")
local Res = require("ui.resultados")
local C = require("core.catalogo")
local V = require("core.variable")

local VD = {}

local floor, max = math.floor, math.max

VD.memoria = {}
local FORMAS, FORMA_TXT = { "lineal", "parab" }, { "Lineal", "Parábola" }
local MODOS, MODO_TXT = { "todo", "ci", "cj", "dos" }, { "Toda", "Cartela en i", "Cartela en j", "2 cartelas" }
local DIRECTA = { id = "directa", nombre = "Solo inercias (I)", corto = "Inercia", dims = {} }

local function indice(t, v) for i = 1, #t do if t[i] == v then return i end end return 1 end

-- dimensiones fijas (todas menos la que varia)
local function fijas(def)
  local t = {}
  for i = 1, #def.dims do
    local k = def.dims[i][1]
    if k ~= "h" and not (def.id == "circ" and k == "d") then t[#t + 1] = def.dims[i] end
  end
  return t
end

-- formulario (pantalla) -> datos de core
local function datos(def, rel, v)
  local cant = (def.id ~= "directa") and "canto" or ((not rel) and "I" or nil)
  local function ai(x) if cant then return U.a_interna(cant, x) end return x end
  local d = { sec = def.id, dims = {}, forma = FORMAS[v.forma], modo = MODOS[v.modo],
              hi = ai(v.hi), hj = ai(v.hj), hc = ai(v.hc), Lc = U.a_interna("long", v.Lc), n = v.n }
  local f = fijas(def)
  for i = 1, #f do d.dims[f[i][1]] = U.a_interna("canto", v[f[i][1]]) end
  -- nombre de los tramos: tipo y cantos de i a j
  local function txt(x) return U.num(x, 3) end
  local medio = (d.modo == "dos") and ("-" .. txt(v.hc)) or ""
  d.nombre = def.corto .. " " .. txt(v.hi) .. medio .. "-" .. txt(v.hj)
  return d
end

local col = require("ui.tema").col

-- alzado: cara superior recta, inferior segun el canto; lineas = cortes de los tramos
local function perfil(gc, d, L, cortes, x, y, w, h)
  local x0, aw = x + 8, w - 16
  local alto = max(12, h - 16)
  local function canto(s)
    local v = V.valor(d, s, L)
    if d.sec == "directa" then v = v ^ (1 / 3) end
    return v
  end
  local M, vals, hm = 48, {}, 0
  for i = 0, M do vals[i] = canto(L * i / M); hm = max(hm, vals[i]) end
  local k = math.min(alto, 46) / hm
  local top = y + 13
  local function px(s) return floor(x0 + aw * s / L + 0.5) end
  local p = { px(0), top, px(L), top }
  for i = M, 0, -1 do p[#p + 1] = px(L * i / M); p[#p + 1] = floor(top + vals[i] * k + 0.5) end
  p[#p + 1], p[#p + 2] = px(0), top
  col(gc, 185, 195, 215); gc:fillPolygon(p)
  col(gc, 20, 40, 90); gc:setPen("thin", "smooth"); gc:drawPolyLine(p)
  if cortes then
    col(gc, 200, 0, 0)
    for i = 2, #cortes - 1 do
      local s = cortes[i]
      gc:drawLine(px(s), top, px(s), floor(top + canto(s) * k + 0.5))
    end
  end
  gc:setFont("sansserif", "r", 7); col(gc, 30, 30, 50)
  gc:drawString("i", x + 3, y + 1, "top")
  gc:drawString("j", x + w - 6, y + 1, "top")
end

local function formulario(e, def, mem)
  local m = ED.m
  local b = m.barras[e]
  if not b then return end
  local L = ED.longitud(m, e)
  local directa = def.id == "directa"
  local rel = b.rel and true or false
  local cant = (not directa) and "canto" or ((not rel) and "I" or nil)
  local uni = cant and U.etiqueta(cant) or "×EI"
  local q = mem or D.vigente(VD.memoria[def.id])
  local function ui(x) if cant then return U.de_interna(cant, x) end return x end
  -- por omision: en j lo que tiene la barra, en i el doble de canto (8 veces la inercia)
  local base = directa and (rel and b.EI or b.I) or b.h
  if not base then
    base = 0.3
    for i = 1, #def.dims do
      local k = def.dims[i][1]
      if k == "h" or (def.id == "circ" and k == "d") then base = def.dims[i][3] end
    end
    base = U.canto_def(base)
  end
  local doble = directa and 8 or 2
  -- cantos y cartela por omision en numeros redondos (kN-m, N-m y tf-m quedan como estaban)
  local hi = base * doble
  if not directa and not U.viejo() then
    hi = U.a_interna("canto", floor(U.de_interna("canto", hi) + 0.5))
  end
  local paso = U.lu == "in" and 1 or (U.lu == "ft" and 2) or 100
  local Lc = floor(U.de_interna("long", L) / 4 * paso + 0.5) / paso
  local V0 = directa and "I" or (def.id == "circ" and "d" or "h")
  local campos = {
    { id = "modo", etq = "Alcance", tipo = "opcion", opciones = MODO_TXT, valor = indice(MODOS, q.modo) },
    { id = "forma", etq = "Variación", tipo = "opcion", opciones = FORMA_TXT, valor = indice(FORMAS, q.forma) },
    { id = "hi", etq = V0 .. " en i " .. uni, valor = ui(q.hi or hi) },
    { id = "hj", etq = V0 .. " en j " .. uni, valor = ui(q.hj or base) },
    { id = "hc", etq = V0 .. " centro " .. uni, valor = ui(q.hc or base) },
    { id = "Lc", etq = "Cartela (" .. U.etiqueta("long") .. ")",
      valor = q.Lc and U.de_interna("long", math.min(q.Lc, L / 2)) or Lc },
    { id = "n", etq = "Tramos (2-16)", valor = q.n or V.N_DEFECTO },
  }
  local f = fijas(def)
  for i = 1, #f do
    local k = f[i]
    campos[#campos + 1] = { id = k[1], etq = k[2] .. " " .. U.etiqueta("canto"),
                            valor = U.de_interna("canto", q.dims and q.dims[k[1]] or U.canto_def(k[3])) }
  end

  local firma, c_d, c_msg, c_cortes, c_pie
  local function calcular(dlg)
    local k = { U.ver }
    for i = 1, #dlg.campos do
      local c = dlg.campos[i]
      k[#k + 1] = (c.tipo == "opcion") and c.opt or c.buf
    end
    k = table.concat(k, "|")
    if k == firma then return end
    firma, c_d, c_msg, c_cortes, c_pie = k, nil, nil, nil, nil
    local v, msg = D.valores(dlg)
    if not v then c_msg = msg; return end
    local d = datos(def, rel, v)
    local ok, err = V.validar(d, L)
    if not ok then c_msg = err; return end
    local tramos = V.tramos(d, L)
    c_d, c_cortes = d, V.cortes(d, L)
    local total = #ED.m.nodos + d.n - 1
    local er = 100 * V.error(d, L, tramos)
    local l = { "Quedarán " .. total .. " nodos" .. (total > Res.MAX_NODOS and "" or " (máx. " .. Res.MAX_NODOS .. ")") }
    if total > Res.MAX_NODOS then l[#l + 1] = "Más de " .. Res.MAX_NODOS .. ": pulse R" end
    l[#l + 1] = "Aproximado: " .. d.n .. " tramos"
    l[#l + 1] = "prismáticos. Error de"
    l[#l + 1] = "rigidez " .. (er < 0.1 and "< 0.1 %" or ("≈ " .. U.num(er, 2) .. " %"))
    if directa then l[#l + 1] = "Perfil: canto equiv." end
    c_pie = l
  end

  local function vista(gc, x, y, w, h, dlg)
    calcular(dlg)
    col(gc, 255, 255, 255); gc:fillRect(x, y, w, h)
    col(gc, 150, 150, 160); gc:setPen("thin", "smooth"); gc:drawRect(x, y, w, h)
    local msg = c_msg or dlg.msg
    if msg then
      gc:setFont("sansserif", "r", 9); col(gc, 190, 0, 0)
      local l = D.ajustar(msg, w - 6)
      for i = 1, #l do gc:drawString(l[i], x + 4, y + 4 + (i - 1) * 12, "top") end
      return
    end
    local hp = #c_pie * 11 + 2
    perfil(gc, c_d, L, c_cortes, x, y, w, h - hp)
    gc:setFont("sansserif", "r", 7); col(gc, 60, 60, 80)
    for i = 1, #c_pie do gc:drawString(c_pie[i], x + 4, y + h - hp + (i - 1) * 11, "top") end
  end

  local function crear(d)
    local info
    local ok, msg = ED.hacer(function(mm)
      local r, err = ED.seccion_variable(mm, e, d)
      if not r then return nil, err end
      info = r
      return true
    end)
    if not ok then return msg end
    if VD.al_crear then VD.al_crear(e, info) end
    return nil
  end

  D.form({
    titulo = "Barra " .. e .. " variable: " .. def.corto .. " (L=" .. U.len(L, 4) .. " " .. U.etiqueta("long") .. ")",
    campos = campos,
    vista = vista,
    aceptar = function(v, dlg)
      local d = datos(def, rel, v)
      local msg = ED.motivo_variable(ED.m.barras[e], directa)
      if msg then return msg end
      local ok, err = V.validar(d, L)
      if not ok then return err end
      D.memorizar(dlg, d, q)
      VD.memoria[def.id] = d
      local total = #ED.m.nodos + d.n - 1
      if total > Res.MAX_NODOS then
        D.menu({
          titulo = "Modelo grande",
          msg = "Quedarán " .. total .. " nodos. Con más de " .. Res.MAX_NODOS
            .. " no se recalcula solo: pulse R para resolver.",
          items = { "Crear de todos modos", "Volver" },
          ancho = 270,
          elegir = function(k)
            if k == 1 then
              local err2 = crear(d)
              if err2 then D.aviso(err2) end
            else formulario(e, def, d) end
          end,
          cancelar = function() formulario(e, def, d) end,
        })
        return nil
      end
      return crear(d)
    end,
  })
end

function VD.abrir(e)
  local b = ED.m.barras[e]
  local msg = ED.motivo_variable(b, true)
  if msg then D.aviso(msg, "Sección variable"); return end
  local defs, items = {}, {}
  if not b.rel then
    for _, id in ipairs({ "rect", "i", "t", "tubor", "circ" }) do
      local def = C.seccion(id)
      defs[#defs + 1], items[#items + 1] = def, def.nombre
    end
  end
  defs[#defs + 1], items[#items + 1] = DIRECTA, DIRECTA.nombre
  D.menu({
    titulo = "Sección variable: barra " .. e,
    items = items,
    ancho = 230,
    elegir = function(k) formulario(e, defs[k], nil) end,
  })
end

return VD
