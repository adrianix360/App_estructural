-- ui/memoria.lua - Pestana Memoria: muestra el documento de un metodo (docs/memoria.md).
--   M.METODOS          lista de modulos en src/metodos/ (agregar un metodo = una linea)
--   M.pintar(gc, V, PR)   M.arrow(k)   M.tecla(c)   M.invalidar()   M.indice()   M.estado()
--   M.comprobar() -> ok, msg   resuelve K·d = F con el CAS y lo compara (solo por accion de la persona)
-- El capitulo abierto se compone UNA vez en lineas planas (parrafos partidos, matrices en grupos de
-- 6 columnas) y on.paint solo recorre las visibles, sin crear tablas.
local ED = require("ui.modelo_ed")
local D = require("ui.dialogo")
local V0 = require("ui.vista")
local Res = require("ui.resultados")
local U = require("ui.unidades")
local CAS = require("ui.cas")

local M = {}

-- Cada entrada es el nombre de un modulo (o la tabla del metodo, p. ej. en las pruebas)
M.METODOS = {
  "metodos.rigidez",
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

local doc                    -- { res, uver, ent, caps }
local hoja                   -- capitulo compuesto: lineas + cabecera
local titulo_abierto         -- para conservar el capitulo al rehacer el documento
local extra = {}             -- bloques anadidos (comprobacion CAS) por capitulo
local al_final = false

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

local function unidades()
  local f, e = U.factor, U.etiqueta
  return { F = f("fuerza"), uF = e("fuerza"), uM = e("momento"), E = f("E"), uE = e("E"), A = f("A"), uA = e("A"),
           I = f("I"), uI = e("I"), D = f("desp"), uD = e("desp") }
end

local function cap_aviso(tipo, texto)
  return { { titulo = "Memoria", bloques = function() return { { t = tipo, s = texto } } end } }
end

local function generar(ent)
  local met, motivo = cargar(ent)
  if not met then return cap_aviso("mal", motivo) end
  local ok, si, por = pcall(met.aplica, ED.m, Res.res)
  if not ok then return cap_aviso("mal", "Error del método: " .. tostring(si)) end
  if not si then return cap_aviso("p", por or "El método no aplica a este modelo") end
  local ok2, d = pcall(met.generar, ED.m, Res.res, unidades())
  if not ok2 or type(d) ~= "table" or type(d.caps) ~= "table" or #d.caps == 0 then
    return cap_aviso("mal", "No se pudo generar la memoria: " .. tostring(d))
  end
  return d.caps
end

function M.invalidar()
  doc, hoja = nil, nil
  extra = {}
  al_final = false
end

function M.reiniciar()
  M.invalidar()
  M.imet, M.icap, M.scroll, titulo_abierto = 1, 1, 0, nil
end

-- Documento vigente (se rehace si cambiaron los resultados, las unidades o el metodo)
local function vigente()
  if not Res.res then return false end
  local ent = M.METODOS[M.imet]
  if doc and doc.res == Res.res and doc.uver == U.ver and doc.ent == ent then return true end
  M.invalidar()
  doc = { res = Res.res, uver = U.ver, ent = ent, caps = generar(ent) }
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
  redraw()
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
  while L[#L] and #L[#L] == 0 do L[#L] = nil end
  local cuenta = M.icap .. "/" .. #doc.caps
  PR.fuente(gc, "r", 7)
  local wc = gc:getStringWidth(cuenta)
  local wu = 0
  for i = 1, #L do
    if L[i].u then wu = max(wu, gc:getStringWidth(L[i].u)) end
  end
  PR.fuente(gc, "b", 9)
  hoja = { w = w, L = L, cuenta = cuenta, xc = w - 4 - wc, xu = w - 4 - wc - 8,
           titulo = recortar(gc, tostring(cap.titulo), w - 4 - wc - 8 - (wu > 0 and wu + 8 or 0) - 4) }
end

-- ------------------------------------------------------------------- pintar
local function visibles()
  return floor((V0.rect.h - TOP) / LH)
end

function M.pintar(gc, V, PR)
  if not vigente() then return end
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
    PR.setc(gc, l.c)
    local dy = (l.tam == 7) and 1 or 0
    for i = 1, #l, 2 do PR.txt(gc, l[i], R.x + l[i + 1], y + dy, l.tam, "l", l.st) end
  end
  PR.setc(gc, C.gris)
  if M.scroll > 0 then PR.txt(gc, "^", R.x + R.w - 6, R.y + TOP, 7, "c") end
  if M.scroll < maxs then PR.txt(gc, "v", R.x + R.w - 6, R.y + R.h - 10, 7, "c") end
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
  D.menu({ titulo = "Índice de la memoria", items = items, sel = M.icap, ancho = 290,
           elegir = function(k) M.ir_cap(k) end })
end

function M.tecla(c)
  local k = c:lower()
  if k == "i" then M.indice(); return true end
  if k == "x" then return true, M.comprobar() end
  return false
end

local EST = "^v < > capítulo | i índice"
local EST_CAS = "^v < > cap. | i índice | x CAS"
function M.estado()
  return CAS.disponible() and EST_CAS or EST
end

-- ------------------------------------------------------- comprobacion con CAS
local NOMBRE_GDL = { "u", "v", "θ" }

-- Compara la solucion del CAS con res.d; devuelve el bloque y el mensaje corto
local function comparar()
  if not CAS.disponible() then return false, "p", "Comprobación con CAS: el CAS no está disponible." end
  local ok, S = pcall(require, "core.solver")
  if not ok or type(S) ~= "table" then return false, "p", "Comprobación con CAS: solver no disponible." end
  local sis, err = S.sistema(ED.m)
  if not sis then
    return false, "p", "Comprobación con CAS: " .. tostring(err and err.msg or "no hay sistema")
  end
  local nf = sis.nf
  if nf < 1 then
    return false, "p", "Comprobación con CAS: no hay grados de libertad libres, no hay sistema que resolver."
  end
  if nf > M.MAX_GDL_CAS then
    return false, "p", "Comprobación con CAS: el modelo tiene " .. nf .. " GDL libres y solo se usa el CAS hasta "
      .. M.MAX_GDL_CAS .. " (sería muy lento). La solución propia no cambia."
  end
  local x, motivo = CAS.simult(sis.K, sis.F, nf)
  if not x then
    return false, "p", "Comprobación con CAS: no se pudo, " .. motivo .. ". La solución propia no cambia."
  end
  -- tolerancia relativa al mayor valor de cada clase (traslaciones y giros)
  local propio, cas, clase, nombre = {}, {}, {}, {}
  local tope = { 0, 0 }
  for g = 1, sis.ng do
    local f = sis.libre[g]
    if f > 0 then
      local i = floor((g - 1) / 3) + 1
      local k = g - 3 * (i - 1)
      local d = Res.res.d[i]
      local v = (k == 1 and d.ux) or (k == 2 and d.uy) or (d.rz or 0)
      local c = (k == 3) and 2 or 1
      propio[f], cas[f], clase[f], nombre[f] = v, x[f], c, NOMBRE_GDL[k] .. i
      tope[c] = max(tope[c], abs(v), abs(x[f]))
    end
  end
  local peor, fp = 0, 1
  for f = 1, nf do
    local dif = abs(propio[f] - cas[f])
    local rel = (dif <= 1e-12) and 0 or dif / tope[clase[f]]
    if rel > peor then peor, fp = rel, f end
  end
  if peor <= M.TOL_CAS then
    return true, "ok", "CAS (simult): coincide con la solución propia en los " .. nf
      .. " GDL libres (diferencia relativa máx. " .. format("%.1e", peor) .. ")."
  end
  return false, "mal", "CAS (simult): NO coincide. Peor GDL " .. nombre[fp] .. ": propio "
    .. format("%.6g", propio[fp]) .. ", CAS " .. format("%.6g", cas[fp]) .. " (diferencia relativa "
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
