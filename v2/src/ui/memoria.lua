-- ui/memoria.lua - Pestana Memoria: muestra el documento de un metodo (docs/memoria.md).
--   M.METODOS          lista de modulos en src/metodos/ (agregar un metodo = una linea)
--   M.pintar(gc, V, PR)   M.arrow(k)   M.tecla(c)   M.invalidar()   M.indice()   M.estado()
--   M.comprobar() -> ok, msg   resuelve el sistema del metodo (doc.sistema) con el CAS y lo compara
--                              (solo por accion de la persona)
--   M.menu_metodo()  M.menu_opciones()  M.hay_opciones()  M.disponibles()  M.modelo_cambiado()
--   M.id_metodo()  M.fijar_metodo(id)   (para on.save / on.restore)
--   M.al_cambiar_barra   callback: cambio algo que afecta a la barra de herramientas
-- El capitulo abierto se compone UNA vez en lineas planas (parrafos partidos, matrices en grupos de
-- 6 columnas) y on.paint solo recorre las visibles, sin crear tablas.
local ED = require("ui.modelo_ed")
local D = require("ui.dialogo")
local I = require("ui.idioma")
local V0 = require("ui.vista")
local Res = require("ui.resultados")
local U = require("ui.unidades")
local CAS = require("ui.cas")
local LG = require("core.largo")
local S = require("core.solver")

local M = {}

-- Cada entrada es el nombre de un modulo (o la tabla del metodo, p. ej. en las pruebas)
M.METODOS = {
  "metodos.rigidez",
  "metodos.fuerzas",
  "metodos.pendiente",
  "metodos.cross",
  "metodos.kani",
  "metodos.takabeya",
  "metodos.tresmom",
  "metodos.castigliano",
  "metodos.dobleint",
  "metodos.macaulay",
  "metodos.areamom",
  "metodos.conjugada",
  "metodos.virtual",
  "metodos.energia",
  "metodos.castdef",
  "metodos.estab",
  "metodos.nudoscer",
  "metodos.ritter",
  "metodos.henneberg",
  "metodos.aprvert",
  "metodos.portal",
  "metodos.voladizo",
  "metodos.influencia",
  "metodos.holgura",
  "metodos.seccion",
  "metodos.cortante",
  "metodos.letras",             -- extra (met.extra)
}
M.imet = 1
M.icap = 1
M.scroll = 0
M.MAX_GDL_CAS = 12
-- evalStr contesta con las cifras del documento (6 si es "Flotante 6"): mas precision daria falsos "NO coincide"
M.TOL_CAS = 2e-5

local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local format = string.format

local LH, TOP = 12, 15       -- alto de linea y de la cabecera
local GRUPO = 6              -- columnas por grupo de matriz
local GR_ALTO, GR_LIN = 90, 8    -- alto de la grafica y lineas que ocupa

local doc                    -- { res, uver, ent, caps }
local hoja                   -- capitulo compuesto: lineas + cabecera
local titulo_abierto         -- para conservar el capitulo al rehacer el documento
local extra = {}             -- bloques anadidos (comprobacion CAS) por capitulo
local al_final = false
local ops = {}               -- ops[id de metodo] = { [id de opcion] = {indices} }
local ver_modelo = 0         -- un menu abierto sobre otro modelo se descarta

local function redraw()
  if platform and platform.window then platform.window:invalidate() end
end

-- ------------------------------------------------------------------ metodos
local function cargar(ent)
  if type(ent) == "table" then return ent end
  if ent == nil then return nil, "No hay métodos de memoria" end
  local ok, r = pcall(require, ent)
  if ok and type(r) == "table" then return r end
  return nil, "Método no disponible: " .. tostring(ent)
end

function M.nombre_metodo(i)
  local met = cargar(M.METODOS[i])
  return met and met.nombre or tostring(M.METODOS[i])
end

-- Identificador estable de una entrada de METODOS ("metodos.fuerzas" -> "fuerzas")
local function id_de(ent)
  if type(ent) == "table" then return ent.id or ent.nombre end
  return ent and tostring(ent):match("([^.]+)$")
end

function M.id_metodo()
  return id_de(M.METODOS[M.imet])
end

-- Indices de METODOS cuyo modulo se puede cargar
function M.disponibles()
  local t = {}
  for i = 1, #M.METODOS do
    if cargar(M.METODOS[i]) then t[#t + 1] = i end
  end
  return t
end

-- Resultados para un metodo: Res.res, o Res.mec solo a los que admiten inestables
local function datos(met)
  if Res.res then return Res.res.full or Res.res end      -- con las bielas, como ED.calculo
  return met and met.inestables and Res.mec or nil
end

-- Modelo y resultados para un metodo. Con cortante, los que no lo incluyen (sin met.cortante)
-- reciben el modelo y la solucion SIN cortante, para comparar con lo mismo que calculan.
local sv_res, sv_mc, sv_de
local function en_m(met)
  local mc, res = ED.calculo(ED.m), datos(met)
  if mc.hay_V and not (met and met.cortante) then
    mc = ED.calculo_sv(ED.m)
    if res and Res.res then
      if sv_de ~= Res.res or sv_mc ~= mc then
        sv_de, sv_mc, sv_res = Res.res, mc, require("core.solver").resolver(mc)
      end
      res = sv_res
    end
  end
  return mc, res
end

-- Con EI relativo y resortes (rigidez real) la memoria se queda en m
local function solo_m(mc)
  if not mc.rel or U.lu == "m" then return false end
  for _, n in ipairs(mc.nodos) do
    local a = n.apoyo
    if a and ((a.kx or 0) > 0 or (a.ky or 0) > 0 or (a.kr or 0) > 0) then return true end
  end
  for _, b in ipairs(mc.barras) do
    if b.resorte then return true end
  end
  return false
end
local function fijar_largo(m)
  LG.u, LG.f = m and "m" or U.lu, m and 1 or U.factor("long")
end

-- Lo mismo, con el modelo y la solucion en la longitud y la temperatura elegidas (core.largo)
local es_de, es_mc, es_res, es_ver = nil, nil, {}, nil
local function entradas(met)
  local mc, res = en_m(met)
  if solo_m(mc) then return mc, res end
  if es_de == mc and es_ver == U.ver and res and es_res.de == res then return es_mc, es_res.r end
  local c = LG.modelo(mc)
  if c == mc then return mc, res end
  local r = res
  if res and res ~= Res.mec then r = S.resolver(c) end
  es_de, es_mc, es_res, es_ver = mc, c, { de = res, r = r }, U.ver
  return c, r
end

-- Indicio corto de la opcion de cortante al principio de la memoria
local function nota_cortante(met)
  local mc = ED.calculo(ED.m)
  if mc.sin_V then return mc.sin_V end
  if not mc.hay_V then return nil end
  if met.cortante == "nulo" then return "El cortante no cambia este método." end
  if met.cortante then return "Con cortante (Timoshenko)." end
  return "Este método no incluye cortante: va sin él."
end

-- true | false, motivo   (un metodo que falla cuenta como que no aplica)
local function aplica(met)
  local mc, res = entradas(met)
  if not res and Res.mec then return false, "No aplica: la estructura es inestable." end
  if mc.rel and met.id == "holgura" then
    return false, "Con EI relativo no se admite: la holgura es un desplazamiento real."
  end
  if Res.res and not res then return false, "No se pudo resolver en " .. LG.u .. ": revise las rigideces." end
  local ok, si, por = pcall(met.aplica, mc, res)
  if not ok then return false, "Error del método: " .. tostring(si), true end
  if not si then
    por = por or "El método no aplica a este modelo"
    if mc.bielas then
      local q = mc.bielas[1]
      por = "Con rodillo inclinado (biela: barra " .. q.barra .. ", nodo " .. q.base .. "). " .. por
    end
    return false, por
  end
  return true
end

-- las opciones numericas son longitudes: se guardan en m y el metodo las recibe en la elegida
local function op_de(id)
  local o = id and ops[id]
  if not (o and next(o) ~= nil) then return nil end
  local t = {}
  for k, v in pairs(o) do t[k] = v.largo and { v[1] * LG.f } or v end
  return t
end

-- No ofrece la biela ni su nodo: van al final, asi que quitarlos no mueve los demas indices.
-- Los redundantes se dejan (son la reaccion del rodillo).
local function sin_biela(o, mc)
  if o.id == "red" or not o.items then return end
  local usado = {}
  for _, i in ipairs(o.sel or {}) do usado[i] = true end
  local items = {}
  for i, s in ipairs(o.items) do items[i] = s end
  while #items > 1 and not usado[#items] do
    local s, es = tostring(items[#items]), false
    for _, q in ipairs(mc.bielas) do
      if s:find("^Barra " .. q.barra .. "%f[%D]") or s:find("[Nn]u?do " .. q.base .. "%f[%D]") then es = true end
    end
    if not es then break end
    items[#items] = nil
  end
  o.items = items
end

-- Opciones del metodo vigente: lista (vacia si no tiene, no aplica o falla)
local unidades -- definida abajo
local function lista_opciones()
  local ent = M.METODOS[M.imet]
  local met = cargar(ent)
  if not (datos(met) and met and type(met.opciones) == "function" and aplica(met)) then return {} end
  local mc, res = entradas(met)
  fijar_largo(solo_m(mc))
  local ok, l = pcall(met.opciones, mc, res, op_de(id_de(ent)), unidades())
  local out = {}
  if ok and type(l) == "table" then
    for i = 1, #l do
      local o = l[i]
      if type(o) == "table" and o.id
         and (o.tipo == "num" or (type(o.items) == "table" and #o.items > 0)) then
        out[#out + 1] = o
      end
    end
  end
  local mc = ED.calculo(ED.m)
  if mc.bielas then
    for _, o in ipairs(out) do sin_biela(o, mc) end
  end
  return out
end

function M.hay_opciones()
  return #lista_opciones() > 0
end

local function barra_cambio()
  if M.al_cambiar_barra then M.al_cambiar_barra() end
end

function unidades()
  local f, e = U.factor, U.etiqueta
  local mc = ED.calculo(ED.m)
  local m = solo_m(mc)
  local l = m and 1 or f("long")     -- el modelo del metodo viene en la longitud elegida
  if mc.rel then      -- EI relativo: E = 1, I = multiplo de EI; desplazamientos ×1/EI
    return { F = f("fuerza"), uF = e("fuerza"), uM = m and U.fu .. "·m" or e("momento"), E = 1, uE = "rel.", A = 1, uA = "rel.",
             I = 1, uI = "×EI", D = 1, uD = "/EI" }
  end
  return { F = f("fuerza"), uF = e("fuerza"), uM = m and U.fu .. "·m" or e("momento"), E = f("E") * l * l, uE = e("E"),
           A = f("A") / (l * l), uA = e("A"), I = f("I") / (l * l * l * l), uI = e("I"), D = f("desp") / l, uD = e("desp") }
end

local function cap_aviso(tipo, texto)
  return { caps = { { titulo = "Memoria", bloques = function() return { { t = tipo, s = texto } } end } } }
end

local function linea_biela(q)
  return "Barra " .. q.barra .. " y nodo " .. q.base .. ": biela del rodillo inclinado del nodo " .. q.nodo .. "."
end

-- ------------------------------------------------- de donde salen las cargas basicas
local function n4(cant, v) return U.num(U.de_interna(cant, v), 4) end
local function con_u(cant, v) return n4(cant, v) .. " " .. U.etiqueta(cant) end

local function texto_origen(o)
  local c, s = o.c, nil
  if c.t == "Pi" then
    s = "puntual inclinada " .. con_u("fuerza", c.p) .. " a " .. U.num(c.ang, 4) .. "° de X, a = "
      .. con_u("long", c.a) .. " (componentes X, Y)"
  elseif c.t == "wp" then
    local h = c.proy == "H"
    local sg = h and -1 or 1
    s = "por proyección, " .. n4("dist", sg * c.w1)
    if c.w1 ~= c.w2 then s = s .. " a " .. n4("dist", sg * c.w2) end
    s = s .. " " .. U.etiqueta("dist") .. (" por " .. (U.lu == "m" and "metro" or U.lu)
      .. (h and " horizontal (+ abajo)" or " vertical (+ a la derecha)"))
      .. ", × " .. (h and "|cos|" or "|sen|")
  else
    s = "error de fabricación δ = " .. (c.d > 0 and "+" or "") .. con_u("desp", c.d)
      .. " (se calcula como una temperatura que da ε = δ/L)"
  end
  if o.hasta < o.desde then s = s .. ": no tiene proyección, vale cero" end
  return "Barra " .. o.barra .. ", dato: " .. s .. "."
end

local function lineas_origen(mc)
  local t = {}
  for i, n in ipairs(ED.m.nodos) do
    local c = n.carga
    if c and c.p then
      t[#t + 1] = "Nodo " .. i .. ", dato: P = " .. con_u("fuerza", c.p) .. " a " .. U.num(c.ang, 4)
        .. "° de X: Fx = " .. n4("fuerza", c.fx) .. ", Fy = " .. con_u("fuerza", c.fy) .. "."
    end
  end
  for _, o in ipairs(mc.origen or {}) do t[#t + 1] = texto_origen(o) end
  return t
end

-- ---------------------------------------------------------- EI relativo
-- Los metodos escriben "m" y "rad" en desplazamientos y giros; con EI relativo esos valores son
-- ×1/EI y se rotulan "/EI". Las longitudes siguen en m.
local DESPL = { "^v[%w']*[ %(]", "^M'", "^t[ %(]", "^Δ", "^Q%d", "^Mw ", "^ΣW·", "^δ", "^∂U" }
local function rel_txt(s)
  local u = LG.u
  s = s:gsub(u .. ", rad", "/EI"):gsub("rad, " .. u, "/EI")
  s = s:gsub("%f[%a]" .. u .. " o rad%f[%A]", "/EI")
  s = s:gsub("%f[%a]rad%f[%A]", "/EI")
  s = s:gsub("([vM]'?) %[" .. u .. "%]", "%1 [/EI]"):gsub("nodos %[" .. u .. "%]", "nodos [/EI]")
  s = s:gsub("([vθu]) en " .. u .. "%f[%A]", "%1 en /EI")
  -- EI y EA tambien son multiplos de EI
  local f = U.viejo() and "kN" or U.fu
  s = s:gsub(f .. "·" .. u .. "²", "×EI"):gsub("^(EA.*) " .. f .. "$", "%1 ×EI")
  local desp = false
  for i = 1, #DESPL do
    if s:find(DESPL[i]) then desp = true end
  end
  if desp and not s:find("en x =", 1, true) then
    -- flexibilidades: desplazamiento por unidad de fuerza o momento
    s = s:gsub("(%d) " .. u .. "/(" .. f .. ")", "%1 /EI por %2"):gsub("(%d) " .. u .. "( %()", "%1 /EI%2")
    s = s:gsub("(%d) " .. u .. " = ([^=]*/EI)$", function(d, resto) return d .. " = " .. resto end)
    s = s:gsub("(%d) " .. u .. "$", "%1 /EI"):gsub("(%d) " .. u .. "([%.,;%)])", "%1 /EI%2")
  end
  return s
end

local function rotular(v)
  if type(v) == "string" then return rel_txt(v) end
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do
    if k == "m" then t[k] = x else t[k] = rotular(x) end
  end
  return t
end

local NOTA_REL = "EI relativo: cada barra tiene I = su múltiplo de EI (con E = 1). Desplazamientos y "
  .. "giros valen ×1/EI."

local function relativo(caps)
  for i = 1, #caps do
    local f = caps[i].bloques
    caps[i] = { titulo = caps[i].titulo, bloques = function()
      local B = rotular(f())
      -- las tensiones usarian un area ficticia: se quitan
      for k = #B, 1, -1 do
        if type(B[k].s) == "string" and B[k].s:find("^σ") then table.remove(B, k) end
      end
      if i == 1 then table.insert(B, 1, { t = "p", s = NOTA_REL }) end
      return B
    end }
  end
end

local function generar(ent)
  local met, motivo = cargar(ent)
  if not met then return cap_aviso("mal", motivo) end
  local si, por, fallo = aplica(met)
  local mc, res = entradas(met)
  if not si then
    local d = cap_aviso(fallo and "mal" or "p", por)
    if mc.bielas and not por:find("^Con rodillo inclinado") then
      d.caps[1].bloques = function()
        return { { t = "p", s = linea_biela(mc.bielas[1]) }, { t = fallo and "mal" or "p", s = por } }
      end
    end
    return d
  end
  local m_ = solo_m(mc)
  fijar_largo(m_)
  local ok2, d = pcall(met.generar, mc, res, unidades(), op_de(id_de(ent)))
  if not ok2 or type(d) ~= "table" or type(d.caps) ~= "table" or #d.caps == 0 then
    return cap_aviso("mal", "No se pudo generar la memoria: " .. tostring(d))
  end
  if mc.rel then relativo(d.caps) end
  if m_ then                          -- los bloques se componen despues: con m cada vez
    for i, c in ipairs(d.caps) do
      local f = c.bloques
      d.caps[i] = { titulo = c.titulo, bloques = function()
        fijar_largo(true)
        local B = f()
        fijar_largo(false)
        if i == 1 then
          table.insert(B, 1, { t = "p", s = "EI relativo con resortes: esta memoria va en m." })
        end
        return B
      end }
    end
    fijar_largo(false)
  end
  local nota = nota_cortante(met)
  if nota then
    local f = d.caps[1].bloques
    d.caps[1] = { titulo = d.caps[1].titulo, bloques = function()
      local B = f()
      table.insert(B, 1, { t = "p", s = nota })
      return B
    end }
  end
  local orig = lineas_origen(mc)
  if #orig > 0 then
    local f = d.caps[1].bloques
    d.caps[1] = { titulo = d.caps[1].titulo, bloques = function()
      local B = f()
      for k = #orig, 1, -1 do table.insert(B, 1, { t = "p", s = orig[k] }) end
      return B
    end }
  end
  if mc.bielas then
    local f = d.caps[1].bloques
    d.caps[1] = { titulo = d.caps[1].titulo, bloques = function()
      local B = f()
      for k = #mc.bielas, 1, -1 do
        table.insert(B, 1, { t = "p", s = linea_biela(mc.bielas[k]) })
      end
      return B
    end }
  end
  return d
end

function M.invalidar()
  doc, hoja = nil, nil
  extra = {}
  al_final = false
end

-- El modelo cambio: las elecciones de redundantes, etc. ya no valen
function M.modelo_cambiado()
  ops = {}
  ver_modelo = ver_modelo + 1
end

function M.reiniciar()
  M.modelo_cambiado()
  M.invalidar()
  M.imet, M.icap, M.scroll, titulo_abierto = 1, 1, 0, nil
end

-- Documento vigente (se rehace si cambiaron los resultados, las unidades o el metodo)
local function vigente()
  local base = Res.res or Res.mec
  if not base then return false end
  local ent = M.METODOS[M.imet]
  if doc and doc.res == base and doc.uver == U.ver and doc.ent == ent then return true end
  M.invalidar()
  local d = generar(ent)
  local met = cargar(ent)
  doc = { res = base, uver = U.ver, ent = ent, caps = d.caps, sistema = d.sistema, cas = d.cas,
          metodo = met and met.nombre }
  -- conserva el capitulo si sigue existiendo (por titulo; si no, por posicion)
  local i
  for k = 1, #doc.caps do
    if doc.caps[k].titulo == titulo_abierto then i = k; break end
  end
  if not i then
    i = (M.icap <= #doc.caps) and M.icap or 1
    M.scroll = 0
  end
  M.icap = i
  titulo_abierto = doc.caps[i].titulo
  return true
end

-- documento vigente (para las pruebas)
function M.documento()
  if vigente() then return doc end
end

function M.capitulo()
  if not vigente() then return nil end
  return M.icap, #doc.caps, titulo_abierto
end

function M.ir_cap(k)
  if not vigente() then return end
  local n = #doc.caps
  M.icap = (k - 1) % n + 1
  titulo_abierto = doc.caps[M.icap].titulo
  M.scroll = 0
  al_final = false
  hoja = nil
  redraw()
end

function M.elegir_metodo(k)
  if not M.METODOS[k] then return end
  M.imet, M.icap, M.scroll, titulo_abierto = k, 1, 0, nil
  M.invalidar()
  barra_cambio()
  redraw()
end

function M.fijar_metodo(id)
  for _, i in ipairs(M.disponibles()) do
    if id_de(M.METODOS[i]) == id then M.elegir_metodo(i); return true end
  end
  return false
end

-- -------------------------------------------------------- metodo y opciones
function M.menu_metodo()
  local idx = M.disponibles()
  if #idx == 0 then return end
  local items, sel = {}, 1
  for k, i in ipairs(idx) do
    local met = cargar(M.METODOS[i])
    local nombre = tostring(met.nombre or M.METODOS[i])
    if met.extra then nombre = "Extra: " .. nombre end
    if (Res.res or Res.mec) and not aplica(met) then nombre = nombre .. " (no aplica)" end
    items[k] = nombre
    if i == M.imet then sel = k end
  end
  D.menu({ titulo = "Método de la memoria", items = items, sel = sel, ancho = 270,
           elegir = function(k) M.elegir_metodo(idx[k]) end })
end

-- indices = nil vuelve a la eleccion automatica
local function fijar_opcion(id_op, indices)
  local id = M.id_metodo()
  ops[id] = ops[id] or {}
  ops[id][id_op] = indices
  M.scroll = 0
  M.invalidar()
  redraw()
end

-- Opcion numerica: menu "escribir o automatico" y campo que acepta operaciones
local function menu_numero(o, vigente_aun)
  local unidad = (o.unidad and o.unidad ~= "") and (" " .. o.unidad) or ""
  local function campo()
    if not vigente_aun() then return end
    local lo, hi = o.min, o.max
    -- holgura: el valor que se muestra va redondeado a 6 cifras
    local tol = 1e-5 * max(1, abs(hi or 0), abs(lo or 0))
    D.form({ titulo = tostring(o.titulo),
      campos = { { id = "v", etq = (o.unidad and o.unidad ~= "") and ("Valor [" .. o.unidad .. "]") or "Valor",
                   valor = o.valor } },
      aceptar = function(v)
        if not vigente_aun() then return end
        local x = v.v
        if (lo and x < lo - tol) or (hi and x > hi + tol) then
          if lo and hi then
            return "Debe estar entre " .. D.fmt_num(lo) .. " y " .. D.fmt_num(hi) .. unidad
          end
          return lo and ("Debe ser >= " .. D.fmt_num(lo)) or ("Debe ser <= " .. D.fmt_num(hi))
        end
        if lo and x < lo then x = lo end
        if hi and x > hi then x = hi end
        -- o.factor: lo guardado va en unidades internas
        fijar_opcion(o.id, { (o.factor and x / o.factor or x) / LG.f, largo = true })
      end })
  end
  D.menu({ titulo = tostring(o.titulo), ancho = 270,
           items = { "Escribir (vale " .. D.fmt_num(o.valor) .. unidad .. ")", "Automático" },
           elegir = function(k)
             if k == 1 then campo() elseif vigente_aun() then fijar_opcion(o.id, nil) end
           end })
end

local function menu_opcion(o)
  local ver, idmet = ver_modelo, M.id_metodo()
  local function vigente_aun() return ver == ver_modelo and idmet == M.id_metodo() end
  if o.tipo == "num" then return menu_numero(o, vigente_aun) end
  local n = o.n or 1
  local ni = #o.items
  if n == 1 then
    local items = {}
    for i = 1, ni do items[i] = tostring(o.items[i]) end
    if items[1] ~= "Automática" then items[ni + 1] = "Automático" end
    local propio = ops[idmet] and ops[idmet][o.id]
    D.menu({ titulo = tostring(o.titulo), items = items, ancho = 290,
             sel = (o.sel and o.sel[1]) or (propio and propio[1]) or 1,
             elegir = function(k)
               if vigente_aun() then fijar_opcion(o.id, (k <= ni) and { k } or nil) end
             end })
    return
  end
  -- varios a la vez: se marcan y "Listo" confirma (ESC descarta)
  local marca, cuenta = {}, 0
  for _, i in ipairs(o.sel or {}) do
    if i >= 1 and i <= ni and not marca[i] then marca[i] = true; cuenta = cuenta + 1 end
  end
  local function abrir(pos, top, msg)
    local items = { "Listo", "Automático" }
    for i = 1, ni do items[i + 2] = (marca[i] and "[x] " or "[ ] ") .. tostring(o.items[i]) end
    local d
    d = D.menu({ titulo = tostring(o.titulo) .. " " .. cuenta .. "/" .. n, items = items, sel = pos, msg = msg,
      ancho = 290,
      elegir = function(k)
        if not vigente_aun() then return end
        if k == 1 then
          if cuenta ~= n then
            abrir(1, 1, "Marque exactamente " .. n .. " (lleva " .. cuenta .. ").")
            return
          end
          local t = {}
          for i = 1, ni do if marca[i] then t[#t + 1] = i end end
          fijar_opcion(o.id, t)
        elseif k == 2 then
          fijar_opcion(o.id, nil)
        else
          local i = k - 2
          marca[i] = not marca[i] or nil
          cuenta = cuenta + (marca[i] and 1 or -1)
          abrir(k, d.top)
        end
      end })
    d.top = top or 1
    D.asegurar_visible(d)
  end
  abrir(1)
end

function M.menu_opciones()
  if not vigente() then return end
  local l = lista_opciones()
  if #l == 0 then return false end
  if #l == 1 then menu_opcion(l[1]); return true end
  local items = {}
  for i = 1, #l do items[i] = tostring(l[i].titulo) end
  local ver = ver_modelo
  D.menu({ titulo = "Opciones del método", items = items, ancho = 270,
           elegir = function(k) if ver == ver_modelo then menu_opcion(l[k]) end end })
  return true
end

-- ------------------------------------------------------------------ formato
-- Numero compacto que cabe en `ancho` px: ~5 cifras; notacion cientifica cuando hace falta
local function numero(gc, v, tope, ancho)
  if v ~= v then return "nan" end
  if v == 0 or abs(v) < 1e-9 * tope then return "0" end
  local a = abs(v)
  local s
  for p = 5, 2, -1 do
    if a >= 1e-3 and a < 1e5 then
      s = format("%." .. p .. "g", v)
    else
      s = format("%." .. (p - 1) .. "e", v):gsub("%.?0+e", "e")
    end
    s = s:gsub("e%+0*", "e"):gsub("e%-0*", "e-")
    if gc:getStringWidth(s) <= ancho then break end
  end
  return s
end
M.numero = numero

-- Parte un texto por espacios (y, si una palabra no cabe, por caracteres)
local function partir(gc, s, ancho, ancho_sig)
  local out, linea = {}, ""
  local lim = ancho
  local function cerrar()
    out[#out + 1] = linea
    linea = ""
    lim = ancho_sig or ancho
  end
  for palabra in tostring(s):gmatch("%S+") do
    local cand = (linea == "") and palabra or (linea .. " " .. palabra)
    if gc:getStringWidth(cand) <= lim then
      linea = cand
    else
      if linea ~= "" then cerrar() end
      if gc:getStringWidth(palabra) <= lim then
        linea = palabra
      else
        for ch in palabra:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
          if linea ~= "" and gc:getStringWidth(linea .. ch) > lim then cerrar() end
          linea = linea .. ch
        end
      end
    end
  end
  if linea ~= "" or #out == 0 then out[#out + 1] = linea end
  return out
end

local function recortar(gc, s, ancho)
  if gc:getStringWidth(s) <= ancho then return s end
  while #s > 1 and gc:getStringWidth(s .. "..") > ancho do s = s:gsub("[%z\1-\127\194-\244][\128-\191]*$", "") end
  return s .. ".."
end

-- --------------------------------------------------------------- composicion
-- Linea = { s1, x1, s2, x2, ...; c = color, tam, st, bg, b0, b1, u }
local function linea(L, c, tam, st)
  local l = { c = c, tam = tam or 9, st = st or "r" }
  L[#L + 1] = l
  return l
end

local function pon(l, s, x)
  l[#l + 1] = s
  l[#l + 1] = x
end

local function hueco(L)
  local u = L[#L]
  if u and (#u > 0) then linea(L, u.c) end
end

local function texto(gc, PR, L, s, x, x2, ancho, c, st)
  PR.fuente(gc, st or "r", 9)
  local p = partir(gc, s, ancho - x, ancho - x2)
  for i = 1, #p do pon(linea(L, c, 9, st), p[i], (i == 1) and x or x2) end
end

local function tabla(gc, PR, L, b, ancho)
  local C = PR.C
  local cab, filas = b.cab or {}, b.filas or {}
  local n = #cab
  for i = 1, #filas do n = max(n, #filas[i]) end
  if n == 0 then return end
  local w, tam, total = {}, 9, 0
  for _, t in ipairs({ 9, 7 }) do
    tam, total = t, 0
    for j = 1, n do
      PR.fuente(gc, "b", t)
      local m = gc:getStringWidth(tostring(cab[j] or ""))
      PR.fuente(gc, "r", t)
      for i = 1, #filas do m = max(m, gc:getStringWidth(tostring(filas[i][j] or ""))) end
      w[j] = m + 7
      total = total + w[j]
    end
    if total <= ancho - 4 then break end
  end
  -- ni a 7 pt: se estrechan las columnas mas anchas y sus celdas se parten en varias lineas
  while total > ancho - 4 do
    local k = 1
    for j = 2, n do if w[j] > w[k] then k = j end end
    local d = min(total - (ancho - 4), 4)
    w[k] = w[k] - d
    total = total - d
  end
  local function fila(cels, st, bg)
    PR.fuente(gc, st, tam)
    local partes, alto = {}, 1
    for j = 1, n do
      partes[j] = partir(gc, cels[j] or "", w[j] - 4)
      alto = max(alto, #partes[j])
    end
    for k = 1, alto do
      local l = linea(L, C.texto, tam, st)
      l.bg = bg
      local x = 4
      for j = 1, n do
        local s = partes[j][k]
        if s and s ~= "" then pon(l, s, x) end
        x = x + w[j]
      end
    end
  end
  if #cab > 0 then fila(cab, "b", true) end
  for i = 1, #filas do fila(filas[i], "r", false) end
end

local function matriz(gc, PR, L, b, ancho)
  local C = PR.C
  local m, fil, col = b.m or {}, b.fil or {}, b.col or {}
  local nf = #m
  local nc = #col
  if nc == 0 then
    for i = 1, nf do nc = max(nc, type(m[i]) == "table" and #m[i] or 1) end
  end
  local unidad = (b.u and b.u ~= "") and ("[" .. b.u .. "]") or nil
  local titulo = tostring(b.s or "")
  if unidad then titulo = titulo .. "  " .. unidad end
  if titulo ~= "" then texto(gc, PR, L, titulo, 4, 12, ancho, C.texto, "b") end
  if nf == 0 or nc == 0 then
    pon(linea(L, C.gris), "(matriz vacía)", 12)
    return
  end
  local tope = 0
  for i = 1, nf do
    local r = m[i]
    for j = 1, nc do
      local v = (type(r) == "table") and r[j] or (j == 1 and r) or 0
      if abs(v or 0) > tope and abs(v) < math.huge then tope = abs(v) end
    end
  end
  PR.fuente(gc, "r", 7)
  local lw = 0
  for i = 1, nf do lw = max(lw, gc:getStringWidth(tostring(fil[i] or i))) end
  lw = lw + 5
  local cw = (nc == 1) and 72 or floor((ancho - 8 - lw) / GRUPO)
  local x0 = 4 + lw
  local hay_cab = not (nc == 1 and (col[1] or "") == "")
  for g = 1, nc, GRUPO do
    local fin = min(nc, g + GRUPO - 1)
    if g > 1 then linea(L, C.texto).u = unidad end
    if hay_cab then
      local l = linea(L, C.info, 7, "b")
      l.u = unidad
      PR.fuente(gc, "b", 7)
      for j = g, fin do
        local s = recortar(gc, tostring(col[j] or j), cw - 4)
        pon(l, s, x0 + (j - g + 1) * cw - 3 - gc:getStringWidth(s))
      end
    end
    PR.fuente(gc, "r", 7)
    for i = 1, nf do
      local l = linea(L, C.texto, 7)
      l.u = unidad
      l.b0, l.b1 = x0, x0 + (fin - g + 1) * cw
      pon(l, tostring(fil[i] or i), 4)
      local r = m[i]
      for j = g, fin do
        local v = (type(r) == "table") and r[j] or (j == 1 and r) or 0
        local s = numero(gc, v or 0, tope, cw - 4)
        pon(l, s, x0 + (j - g + 1) * cw - 3 - gc:getStringWidth(s))
      end
    end
  end
  hueco(L)
end

-- Grafica: los pixeles se calculan aqui (relativos al bloque); on.paint solo dibuja
local function grafica(gc, PR, L, b, ancho)
  if b.s and b.s ~= "" then
    hueco(L)
    texto(gc, PR, L, b.s, 4, 4, ancho, PR.C.texto, "b")
  end
  local xs, ys = b.x or {}, b.y or {}
  local n = min(#xs, #ys)
  if n < 2 then return end
  local x0, x1, lo, hi = xs[1], xs[1], 0, 0
  for i = 1, n do
    x0, x1 = min(x0, xs[i]), max(x1, xs[i])
    lo, hi = min(lo, ys[i]), max(hi, ys[i])
  end
  if x1 <= x0 then x1 = x0 + 1 end
  if hi - lo <= 1e-12 then lo, hi = -1, 1 end
  local izq, der, arr, aba = 10, ancho - 6, 12, 68
  local function px(x) return floor(izq + (x - x0) / (x1 - x0) * (der - izq) + 0.5) end
  local function py(y) return floor(aba - (y - lo) / (hi - lo) * (aba - arr) + 0.5) end
  local g = { x0 = izq, x1 = der, y0 = py(0), curva = {}, relleno = {}, cortes = {}, txt = {} }
  for i = 1, n do
    g.curva[2 * i - 1], g.curva[2 * i] = px(xs[i]), py(ys[i])
  end
  for i = 1, n - 1 do
    local a, ya, c, yc = g.curva[2 * i - 1], g.curva[2 * i], g.curva[2 * i + 1], g.curva[2 * i + 2]
    for k = a, c do
      g.relleno[k] = (c == a) and yc or floor(ya + (yc - ya) * (k - a) / (c - a) + 0.5)
    end
  end
  for _, x in ipairs(b.cortes or {}) do g.cortes[#g.cortes + 1] = px(x) end
  PR.fuente(gc, "r", 7)
  local function rotulo(s, x, y)
    local w = gc:getStringWidth(s)
    x = max(2, min(floor(x - w / 2), ancho - w - 2))
    for _, t in ipairs(g.txt) do
      if x < t[2] + t[4] and t[2] < x + w and abs(t[3] - y) < 9 then return end
    end
    g.txt[#g.txt + 1] = { s, x, y, w }
  end
  for _, m in ipairs(b.marcas or {}) do
    local x, y = px(m[1]), py(m[2])
    rotulo(tostring(m[3] or ""), x, (m[2] >= 0) and y - 11 or y + 1)
  end
  local ux = (b.ux and b.ux ~= "") and (" " .. b.ux) or ""
  rotulo(D.fmt_num(x0), izq, GR_ALTO - 10)
  rotulo(D.fmt_num(x1) .. ux, der, GR_ALTO - 10)
  for i = 0, GR_LIN - 1 do
    local l = linea(L, PR.C.info, 7)
    l.gr, l.g = i, g
  end
  linea(L, PR.C.texto)
end

local RELLENO, CORTE = { 208, 226, 250 }, { 190, 190, 202 }

local function pintar_grafica(gc, PR, g, x, y)
  local C = PR.C
  local y0 = y + g.y0
  PR.setc(gc, RELLENO)
  for k = g.x0, g.x1 do
    local v = g.relleno[k]
    if v then gc:drawLine(x + k, y0, x + k, y + v) end
  end
  PR.setc(gc, CORTE)
  for i = 1, #g.cortes do gc:drawLine(x + g.cortes[i], y + 10, x + g.cortes[i], y + 72) end
  PR.setc(gc, C.eje); gc:drawLine(x + g.x0, y0, x + g.x1, y0)
  PR.setc(gc, C.info)
  local c = g.curva
  for i = 1, #c - 3, 2 do gc:drawLine(x + c[i], y + c[i + 1], x + c[i + 2], y + c[i + 3]) end
  PR.setc(gc, C.texto)
  for i = 1, #g.txt do
    local t = g.txt[i]
    PR.txt(gc, t[1], x + t[2], y + t[3], 7, "l")
  end
end

local function bloque(gc, PR, L, b, ancho)
  local C = PR.C
  local t = b.t
  if t == "h" then
    hueco(L)
    texto(gc, PR, L, b.s, 4, 4, ancho, C.info, "b")
  elseif t == "ec" then
    texto(gc, PR, L, b.s, 14, 24, ancho, C.texto)
  elseif t == "tab" then
    tabla(gc, PR, L, b, ancho)
    hueco(L)
  elseif t == "mat" then
    matriz(gc, PR, L, b, ancho)
  elseif t == "graf" then
    grafica(gc, PR, L, b, ancho)
  elseif t == "ok" then
    texto(gc, PR, L, b.s, 4, 12, ancho, C.verde)
  elseif t == "mal" then
    texto(gc, PR, L, b.s, 4, 12, ancho, C.err, "b")
  else
    texto(gc, PR, L, b.s or "", 4, 4, ancho, C.texto)
  end
end

local function componer(gc, PR, w)
  local ancho = w - 10          -- margen derecho para los indicadores de desplazamiento
  local cap = doc.caps[M.icap]
  local ok, bl = pcall(cap.bloques)
  if not ok or type(bl) ~= "table" then
    bl = { { t = "mal", s = "Error al componer el capítulo: " .. tostring(bl) } }
  end
  local L = {}
  for i = 1, #bl do bloque(gc, PR, L, bl[i], ancho) end
  local ex = extra[M.icap]
  if ex then
    hueco(L)
    for i = 1, #ex do bloque(gc, PR, L, ex[i], ancho) end
  end
  while L[#L] and #L[#L] == 0 and not L[#L].gr do L[#L] = nil end
  local cuenta = M.icap .. "/" .. #doc.caps
  PR.fuente(gc, "r", 7)
  local wc = gc:getStringWidth(cuenta)
  local wu = 0
  for i = 1, #L do
    if L[i].u then wu = max(wu, gc:getStringWidth(L[i].u)) end
  end
  local libre = w - 4 - wc - 8 - (wu > 0 and wu + 8 or 0)     -- borde derecho para titulo y metodo
  PR.fuente(gc, "b", 9)
  hoja = { w = w, L = L, cuenta = cuenta, xc = w - 4 - wc, xu = w - 4 - wc - 8,
           titulo = recortar(gc, tostring(cap.titulo), libre - 4) }
  -- el nombre del metodo solo si cabe entero junto al titulo
  if doc.metodo then
    local wt = gc:getStringWidth(hoja.titulo)
    PR.fuente(gc, "r", 7)
    local wm = gc:getStringWidth(doc.metodo)
    if 4 + wt + 10 + wm <= libre then hoja.metodo, hoja.xm = doc.metodo, libre - wm end
  end
end

-- ------------------------------------------------------------------- pintar
local function visibles()
  return floor((V0.rect.h - TOP) / LH)
end

-- La hoja de la Memoria no se traduce (solo los avisos de la grafica)
function M.pintar(gc, V, PR)
  if not vigente() then return end
  I.crudo = true
  local R = V.rect
  local C = PR.C
  if not hoja or hoja.w ~= R.w then componer(gc, PR, R.w) end
  local L = hoja.L
  local n = #L
  local vis = floor((R.h - TOP) / LH)
  local maxs = max(0, n - vis)
  if al_final then M.scroll = maxs; al_final = false end
  if M.scroll > maxs then M.scroll = maxs end
  if M.scroll < 0 then M.scroll = 0 end
  PR.setc(gc, C.fondo); gc:fillRect(R.x, R.y, R.w, R.h)
  PR.setc(gc, C.texto)
  PR.txt(gc, hoja.titulo, R.x + 4, R.y + 1, 9, "l", "b")
  PR.setc(gc, C.etiq)
  PR.txt(gc, hoja.cuenta, R.x + hoja.xc, R.y + 3, 7, "l")
  if hoja.metodo then PR.txt(gc, hoja.metodo, R.x + hoja.xm, R.y + 3, 7, "l") end
  for k = 1, vis do
    local l = L[M.scroll + k]
    if not l then break end
    if l.u then PR.txt(gc, l.u, R.x + hoja.xu, R.y + 3, 7, "r"); break end
  end
  PR.setc(gc, C.tb_borde); gc:drawLine(R.x, R.y + TOP - 2, R.x + R.w - 1, R.y + TOP - 2)
  for k = 1, vis do
    local l = L[M.scroll + k]
    if not l then break end
    local y = R.y + TOP + (k - 1) * LH
    if l.bg then PR.setc(gc, C.sb); gc:fillRect(R.x + 2, y, R.w - 12, LH) end
    if l.b0 then
      PR.setc(gc, C.gris)
      gc:drawLine(l.b0, y, l.b0, y + LH - 1)
      gc:drawLine(l.b1, y, l.b1, y + LH - 1)
    end
    if l.gr then
      -- la grafica no se parte: solo se dibuja entera
      if l.gr == 0 and k + GR_LIN - 1 <= vis then
        pintar_grafica(gc, PR, l.g, R.x, y)
      elseif l.gr == 0 or k == 1 then
        PR.setc(gc, C.gris)
        PR.txt(gc, I.t((l.gr == 0) and "(gráfica: siga bajando)" or "(gráfica: suba para verla)"), R.x + 14, y + 1, 7, "l")
      end
    end
    PR.setc(gc, l.c)
    local dy = (l.tam == 7) and 1 or 0
    for i = 1, #l, 2 do PR.txt(gc, l[i], R.x + l[i + 1], y + dy, l.tam, "l", l.st) end
  end
  PR.setc(gc, C.gris)
  if M.scroll > 0 then PR.txt(gc, "^", R.x + R.w - 6, R.y + TOP, 7, "c") end
  if M.scroll < maxs then PR.txt(gc, "v", R.x + R.w - 6, R.y + R.h - 10, 7, "c") end
  I.crudo = false
end

-- ------------------------------------------------------------------ teclado
function M.arrow(k)
  if not vigente() then return false end
  if k == "up" then
    M.scroll = max(0, M.scroll - 1)
  elseif k == "down" then
    M.scroll = M.scroll + 1
    if hoja then M.scroll = max(0, min(M.scroll, #hoja.L - visibles())) end
  elseif k == "left" then M.ir_cap(M.icap - 1)
  elseif k == "right" then M.ir_cap(M.icap + 1)
  end
  redraw()
  return true
end

function M.indice()
  if not vigente() then return end
  local items = {}
  for i = 1, #doc.caps do items[i] = tostring(doc.caps[i].titulo) end
  D.menu({ titulo = "Índice de la memoria", items = items, sel = M.icap, ancho = 290, crudo = true,
           elegir = function(k) M.ir_cap(k) end })
end

function M.tecla(c)
  local k = c:lower()
  if k == "i" then M.indice(); return true end
  if k == "x" then return true, M.comprobar() end
  if k == "o" then M.menu_opciones(); return true end
  return false
end

local EST = "^v < > capítulo | i índice"
local EST_CAS = "^v < > cap. | i índice | x CAS"
local EST_OPC = "^v < > cap. | i índice | o opc."
local EST_TODO = "<> cap. | i índice | o opc. | x CAS"
local con_opciones = false     -- lo fija la barra de herramientas
function M.fijar_con_opciones(v) con_opciones = v end
function M.estado()
  if CAS.disponible() then return con_opciones and EST_TODO or EST_CAS end
  return con_opciones and EST_OPC or EST
end

-- ------------------------------------------------------- comprobacion con CAS
-- Compara la solucion del CAS con la del sistema del documento; devuelve ok, tipo de bloque y texto
local function comparar()
  local PRE = "Comprobación con CAS: "
  local FIN = " La solución propia no cambia."
  if not CAS.disponible() then return false, "p", PRE .. "el CAS no está disponible." end
  if doc.cas then                       -- el metodo hace su propia comprobacion
    local ok, si, tipo, s = pcall(doc.cas)
    if not ok then return false, "p", PRE .. "no se pudo." .. FIN end
    return si, tipo, s
  end
  if type(doc.sistema) ~= "function" then
    return false, "p", PRE .. "este método no tiene aquí un sistema de ecuaciones que comprobar."
  end
  local ok, sis = pcall(doc.sistema)
  if not ok or type(sis) ~= "table" or type(sis.A) ~= "table" or type(sis.b) ~= "table" or type(sis.x) ~= "table" then
    return false, "p", PRE .. "no se pudo armar el sistema del método." .. FIN
  end
  local met = tostring(doc.metodo or "este método")
  local nombre = sis.nombre or ((met:find("^Método") and "el sistema del " or "el sistema de ") .. met)
  local incognitas = sis.incognitas or "incógnitas"
  local n = #sis.b
  if n < 1 then
    return false, "p", PRE .. "no hay " .. (sis.vacio or incognitas) .. ", no hay sistema que resolver."
  end
  if n > M.MAX_GDL_CAS then
    return false, "p", PRE .. nombre .. " tiene " .. n .. " " .. incognitas .. " y solo se usa el CAS hasta "
      .. M.MAX_GDL_CAS .. " (sería muy lento)." .. FIN
  end
  local x, motivo = CAS.simult(sis.A, sis.b, n)
  if not x then
    return false, "p", PRE .. "no se pudo, " .. motivo .. "." .. FIN
  end
  -- tolerancia relativa al mayor valor de cada clase (traslaciones, giros, fuerzas, momentos)
  local clase, tope = sis.clase or {}, {}
  for i = 1, n do
    local c = clase[i] or 1
    tope[c] = max(tope[c] or 0, abs(sis.x[i] or 0), abs(x[i]))
  end
  local peor, ip = 0, 1
  for i = 1, n do
    local dif = abs((sis.x[i] or 0) - x[i])
    local rel = (dif <= 1e-12) and 0 or dif / tope[clase[i] or 1]
    if rel > peor then peor, ip = rel, i end
  end
  if peor <= M.TOL_CAS then
    return true, "ok", "CAS (simult), " .. nombre .. ": coincide con la solución propia en los " .. n .. " "
      .. incognitas .. " (diferencia relativa máx. " .. format("%.1e", peor) .. ")."
  end
  local etq = sis.etq and sis.etq[ip] or ("X" .. ip)
  return false, "mal", "CAS (simult), " .. nombre .. ": NO coincide. Peor incógnita " .. etq .. ": propio "
    .. format("%.6g", sis.x[ip] or 0) .. ", CAS " .. format("%.6g", x[ip]) .. " (diferencia relativa "
    .. format("%.1e", peor) .. "). Si el documento muestra pocas cifras, suba Mostrar dígitos y repita."
end

function M.comprobar()
  if not vigente() then return false, "No hay resultados que comprobar" end
  local ok, tipo, s = comparar()
  extra[M.icap] = { { t = tipo, s = s } }
  hoja = nil
  al_final = true
  redraw()
  if ok then return true, "CAS: coincide" end
  return false, (tipo == "mal") and "CAS: NO coincide" or "CAS: sin comprobar (ver al final)"
end

return M
