-- modal3d-tablas.lua - Solo para la web: edición del modelo por tablas y ventana de información de un nodo o barra.
-- No toca modal3d/src. API.tabla(id, solo) entrega una tabla; API.tabla_aplicar(id, filas, sello) revisa todo y, solo si no hay
-- errores, aplica los cambios como una sola operación que se puede deshacer. API.objeto y API.info sirven para el clic derecho.
-- filas = { { k = fila del modelo (nil = nueva), v = { columna = valor }, borrar = true } }. Solo cambia lo que difiere de lo
-- que la tabla mostró: una celda sin tocar conserva el valor interno exacto.
local E, Z, H, U, D = require("ui.estado"), require("ui.lienzo"), require("ui.herramientas"), require("ui.unidades"), require("ui.dialogo")
local Pn, C = require("ui.paneles"), require("ui.camara")
local M, A, S, B, LM = require("core.modelo"), require("core.analisis"), require("core.sismo"), require("core.barra"), require("core.lamina")
local abs, sqrt, floor = math.abs, math.sqrt, math.floor
local fmt = string.format

local VACIO = {}                                    -- celda en blanco
local GDL = { "ux", "uy", "uz", "rx", "ry", "rz" }
local FORMA = { "rect", "circ", "I", "cajon", "tubo", "gen" }
local FORMAN = { "Rectangular", "Circular", "Perfil I", "Cajón", "Tubo circular", "Por propiedades" }
local TCARGA, TCARGAN = { "w", "P", "M" }, { "Repartida", "Puntual", "Momento" }
local UCARGA = { w = "dist", P = "fuerza", M = "momento" }
local DIR = { "G", "X", "Y", "Z", "1", "2", "3" }
local DIRN = { "Gravedad (abajo +)", "X global", "Y global", "Z global (arriba +)", "1 local", "2 local", "3 local" }

-- ------------------------------------------------------------ valores
local function txt(v)                               -- número tal como se muestra
  if v == nil then return "" end
  if abs(v) < 1e-12 then return "0" end
  return (fmt("%.10g", v))
end
local function ver(cant, v) if v == nil then return "" end return txt(cant and v * U.factor(cant) or v) end
local function interno(cant, v) return cant and U.a_interna(cant, v) or v end
-- acepta coma o punto decimal y separadores de miles: "1 234,5", "1.234,5", "1,234.5"
local function numero(s)
  if type(s) == "number" then return s == s and abs(s) < 1e15 and s or nil end
  s = tostring(s):gsub("\194\160", ""):gsub("\226\128\175", ""):gsub("%s", ""):gsub("\226\136\146", "-")
  local _, comas = s:gsub(",", "")
  local _, puntos = s:gsub("%.", "")
  if comas > 0 and puntos > 0 then
    if s:match(".*()%,") > s:match(".*()%.") then s = s:gsub("%.", ""):gsub(",", ".") else s = s:gsub(",", "") end
  elseif comas > 1 then s = s:gsub(",", "")
  elseif comas == 1 then s = s:gsub(",", ".")
  elseif puntos > 1 then s = s:gsub("%.", "") end
  local v = s ~= "" and D.parse_num(s) or nil
  if v and v == v and abs(v) < 1e15 then return v end
end
local function minus(s) return (tostring(s):lower():gsub("\195\141", "\195\173")) end
local SI = { ["sí"] = true, si = true, x = true, ["1"] = true, ["true"] = true, verdadero = true, no = false, ["0"] = false, [""] = false, ["false"] = false, falso = false }
-- texto de una celda -> valor; devuelve nil y el mensaje si no se entiende
local function leer(col, s)
  if col.tipo == "num" then
    if s == nil or tostring(s):match("^%s*$") then return VACIO end
    local v = numero(s)
    if not v then return nil, "«" .. tostring(s) .. "» no es un número" end
    return v
  elseif col.tipo == "opcion" then
    if type(s) == "number" then if col.ops[s] then return s end
    else
      local q = minus(s):match("^%s*(.-)%s*$")
      for i, o in ipairs(col.ops) do if minus(o) == q then return i end end
      for i, o in ipairs(col.ops) do if minus(o:match("^(.-)%s*%(") or o) == q then return i end end
    end
    return nil, "No existe «" .. tostring(s) .. "» en " .. col.n:lower()
  elseif col.tipo == "si" then
    if type(s) == "boolean" then return s end
    local v = SI[minus(s):match("^%s*(.-)%s*$")]
    if v == nil then return nil, "Escriba sí o no" end
    return v
  end
  return (tostring(s):match("^%s*(.-)%s*$"))
end

local function col(id, n, tipo, u, mas)
  local c = { id = id, n = n, tipo = tipo, u = u }
  for k, v in pairs(mas or {}) do c[k] = v end
  return c
end
local function fijo(id, n, u) return col(id, n, "fijo", u) end
local function num(id, n, cant, mas)
  local c = col(id, n, "num", cant and U.etiqueta(cant) or nil, mas)
  c.cant = cant
  return c
end
local function opcion(id, n, ops, mas) local c = col(id, n, "opcion", nil, mas); c.ops = LISTA.de(ops); return c end
local function nombres(t) local r = {}; for i = 1, #t do r[i] = t[i].nom end return r end
local function largo(m, i, j)
  local p, q = m.nudos[i], m.nudos[j]
  return sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2)
end
local function copia_plana(t) local r = {}; for k, v in pairs(t) do r[k] = v end return r end
local function entero_en(v, n) return type(v) == "number" and v == floor(v) and v >= 1 and v <= n end

-- corre la función de borrado de la app sobre la copia del modelo, sin crear pasos de deshacer propios
local function borrar_def(m, campo, i)
  local m0, g, c = E.m, E.guardar_paso, E.cambio
  E.m, E.guardar_paso, E.cambio = m, function() end, function() end
  local ok, e = pcall(Pn.borrar_de, m[campo], i)
  E.m, E.guardar_paso, E.cambio = m0, g, c
  if not ok then error(e, 0) end
end

-- ------------------------------------------------------------ tablas
local T, ORDEN = {}, { "nodos", "barras", "apoyos", "cargas_n", "cargas_b", "secciones", "materiales", "casos" }

-- nodos -------------------------------------------------------
T.nodos = { n = "Coordenadas de los nodos", agregar = true, borrar = true, sel = "n",
  total = function(m) return #m.nudos end,
  ayuda = function() return "X, Y, Z: coordenadas del nodo (Z es la altura). Borrar un nodo borra sus barras y losas, y los nodos que queden sueltos; los demás se renumeran. Un nodo nuevo sobre una barra la divide." end,
  cols = function(m)
    local y = m.tipo == "XZ" and fijo("y", "Y", U.etiqueta("long")) or num("y", "Y", "long")
    local z = m.tipo == "XY" and fijo("z", "Z", U.etiqueta("long")) or num("z", "Z", "long")
    return { fijo("id", "Nodo"), num("x", "X", "long"), y, z }
  end,
  fila = function(m, k) local o = m.nudos[k]; return { id = k, x = ver("long", o[1]), y = ver("long", o[2]), z = ver("long", o[3]) } end,
  nueva = function(m) return { y = m.tipo == "XZ" and "0" or "", z = m.tipo == "XY" and "0" or "", x = "" } end,
  aplicar = function(x)
    local m, movidos = x.m, {}
    local EJE = { "x", "y", "z" }
    for _, q in ipairs(x.cambios) do
      for d = 1, 3 do
        local v = q.c[EJE[d]]
        if v == VACIO then x.err(q.i, EJE[d], "Falta el valor")
        elseif v then m.nudos[q.k][d] = interno("long", v); movidos[q.k] = q end
      end
    end
    local fuera = {}
    for _, q in ipairs(x.borrar) do fuera[q.k] = true end
    local nuevos = {}
    for _, q in ipairs(x.nuevas) do
      local p = {}
      for d = 1, 3 do
        local v = q.c[EJE[d]]
        if (d == 2 and m.tipo == "XZ") or (d == 3 and m.tipo == "XY") then p[d] = 0
        elseif v == nil or v == VACIO then x.err(q.i, EJE[d], "Falta el valor")
        else p[d] = interno("long", v) end
      end
      if p[1] and p[2] and p[3] then nuevos[#nuevos + 1] = { q = q, p = p } end
    end
    local function igual(a, b) return abs(a[1] - b[1]) < 1e-4 and abs(a[2] - b[2]) < 1e-4 and abs(a[3] - b[3]) < 1e-4 end
    local function col_de(q) for _, c in ipairs(EJE) do if q.c[c] then return c end end return "x" end
    for k, q in pairs(movidos) do
      if not fuera[k] then
        for n = 1, #m.nudos do
          if n ~= k and not fuera[n] and igual(m.nudos[k], m.nudos[n]) then x.err(q.i, col_de(q), "Queda en el mismo punto que el nodo " .. n); break end
        end
      end
    end
    for a, o in ipairs(nuevos) do
      for n = 1, #m.nudos do
        if not fuera[n] and igual(o.p, m.nudos[n]) then x.err(o.q.i, "x", "Ya existe el nodo " .. n .. " en ese punto"); break end
      end
      for b = 1, a - 1 do if igual(o.p, nuevos[b].p) then x.err(o.q.i, "x", "Repite el punto de otra fila nueva"); break end end
    end
    if x.hay() then return end
    -- las barras y láminas de los nodos movidos deben seguir siendo válidas
    for i, b in ipairs(m.barras) do
      local q = movidos[b.i] or movidos[b.j]
      if q and not fuera[b.i] and not fuera[b.j] then
        local L = largo(m, b.i, b.j)
        if L < 1e-6 then x.err(q.i, col_de(q), "La barra " .. i .. " queda con longitud cero")
        elseif not b.cer and (b.bi or 0) + (b.bj or 0) > 0.9 * L then x.err(q.i, col_de(q), "Los brazos rígidos no caben en la barra " .. i) end
      end
    end
    for i, l in ipairs(m.laminas) do
      local q, p, hay = nil, {}, false
      for k = 1, 4 do q = q or movidos[l.n[k]]; p[k] = m.nudos[l.n[k]]; hay = hay or fuera[l.n[k]] end
      if q and not hay then
        local R, _, area, _, al = LM.ejes(p)
        if not R or area < 1e-6 then x.err(q.i, col_de(q), "La lámina " .. i .. " queda sin área")
        elseif al > 0.05 * sqrt(area) then x.err(q.i, col_de(q), "Los nodos de la lámina " .. i .. " dejan de estar en un plano") end
      end
    end
    if x.hay() then return end
    if next(fuera) then M.borrar(m, {}, {}, copia_plana(fuera), true) end
    for _, o in ipairs(nuevos) do M.partir_en(m, M.nudo(m, o.p[1], o.p[2], o.p[3])) end
  end }

-- barras ------------------------------------------------------
T.barras = { n = "Conectividad de las barras", agregar = true, borrar = true, sel = "b",
  total = function(m) return #m.barras end,
  ayuda = function() return "Nodo I y nodo J: extremos de la barra. Tipo: Marco (flexión) o Armadura (solo axial). Rótula: extremo que no pasa momento. Brazo: tramo rígido en el extremo. Giro: ángulo de la sección alrededor de la barra, en grados." end,
  cols = function(m)
    return { fijo("id", "Barra"), num("i", "Nodo I"), num("j", "Nodo J"), opcion("s", "Sección", nombres(m.secs)), opcion("t", "Tipo", { "Marco", "Armadura" }),
      col("ri", "Rótula en I", "si"), col("rj", "Rótula en J", "si"), num("bi", "Brazo en I", "long"), num("bj", "Brazo en J", "long"), num("ang", "Giro"), fijo("L", "Longitud", U.etiqueta("long")) }
  end,
  fila = function(m, k)
    local b = m.barras[k]
    return { id = k, i = txt(b.i), j = txt(b.j), s = b.s, t = b.cer and 2 or 1, ri = b.ri and true or false, rj = b.rj and true or false,
      bi = ver("long", b.bi or 0), bj = ver("long", b.bj or 0), ang = txt(b.ang or 0), L = ver("long", largo(m, b.i, b.j)) }
  end,
  nueva = function() return { i = "", j = "", s = 1, t = 1, ri = false, rj = false, bi = "0", bj = "0", ang = "0" } end,
  aplicar = function(x)
    local m, tocadas = x.m, {}
    local fuera = {}
    for _, q in ipairs(x.borrar) do fuera[q.k] = true end
    local function poner(q, b)
      local c = q.c
      for _, e in ipairs({ "i", "j" }) do
        if c[e] == VACIO then x.err(q.i, e, "Falta el nodo")
        elseif c[e] then
          if not entero_en(c[e], #m.nudos) then x.err(q.i, e, "No existe el nodo " .. txt(c[e])) else b[e] = c[e] end
        end
      end
      if c.s then b.s = c.s end
      if c.t then b.cer = c.t == 2 or nil end
      if c.ri ~= nil then b.ri = c.ri or nil end
      if c.rj ~= nil then b.rj = c.rj or nil end
      for _, e in ipairs({ "bi", "bj" }) do
        if c[e] == VACIO then b[e] = nil
        elseif c[e] then
          if c[e] < 0 then x.err(q.i, e, "No puede ser negativo") else b[e] = c[e] > 0 and interno("long", c[e]) or nil end
        end
      end
      if c.ang == VACIO then b.ang = nil elseif c.ang then b.ang = c.ang ~= 0 and c.ang or nil end
    end
    local function revisar(q, b, k)
      if not (b.i and b.j) then return end
      local donde = q.c.j and "j" or "i"
      if b.i == b.j then return x.err(q.i, donde, "Los dos extremos son el mismo nodo") end
      for n, o in pairs(m.barras) do
        if n ~= k and not fuera[n] and (o.i == b.i and o.j == b.j or o.i == b.j and o.j == b.i) then return x.err(q.i, donde, "Ya existe la barra " .. n .. " entre esos nodos") end
      end
      local L = largo(m, b.i, b.j)
      if L < 1e-6 then return x.err(q.i, donde, "La barra queda con longitud cero") end
      if not b.cer and (b.bi or 0) + (b.bj or 0) > 0.9 * L then x.err(q.i, q.c.bj and "bj" or "bi", "Los brazos rígidos no caben en la barra") end
    end
    for _, q in ipairs(x.cambios) do poner(q, m.barras[q.k]); tocadas[#tocadas + 1] = { q, m.barras[q.k], q.k } end
    for _, q in ipairs(x.nuevas) do
      local b = { s = 1 }
      poner(q, b)
      for _, e in ipairs({ "i", "j" }) do if q.c[e] == nil then x.err(q.i, e, "Falta el nodo") end end
      if b.i and b.j then m.barras[#m.barras + 1] = b; tocadas[#tocadas + 1] = { q, b, #m.barras } end
    end
    for _, t in ipairs(tocadas) do revisar(t[1], t[2], t[3]) end
    if x.hay() then return end
    if next(fuera) then M.borrar(m, copia_plana(fuera), {}, {}, true) end
  end }

-- apoyos ------------------------------------------------------
local function con_resortes(m) for _, o in ipairs(m.nudos) do if o.kr then return true end end return false end
T.apoyos = { n = "Apoyos de los nodos", sel = "n",
  total = function(m) return #m.nudos end,
  ayuda = function(m)
    return "Marque lo restringido: UX, UY, UZ = desplazamiento en X, Y, Z; RX, RY, RZ = giro alrededor de X, Y, Z. Z es la altura del nodo." ..
      (con_resortes(m) and " kUX a kRZ: rigidez del resorte en esa dirección." or "")
  end,
  cols = function(m)
    local c = { fijo("id", "Nodo"), fijo("z", "Z", U.etiqueta("long")) }
    for d = 1, 6 do c[#c + 1] = col(GDL[d], GDL[d]:upper(), "si") end
    if con_resortes(m) then for d = 1, 6 do c[#c + 1] = num("k" .. GDL[d], "k" .. GDL[d]:upper(), d < 4 and "rig" or "rigrot") end end
    return c
  end,
  fila = function(m, k)
    local o = m.nudos[k]
    local v = { id = k, z = ver("long", o[3]) }
    local res = con_resortes(m)
    for d = 1, 6 do
      v[GDL[d]] = o.ap and o.ap[d] == 1 or false
      if res then v["k" .. GDL[d]] = ver(d < 4 and "rig" or "rigrot", o.kr and o.kr[d] or 0) end
    end
    return v
  end,
  aplicar = function(x)
    for _, q in ipairs(x.cambios) do
      local o, a, ka, s, t, sr, tr = x.m.nudos[q.k], {}, {}, false, false, 0, false
      for d = 1, 6 do
        a[d], ka[d] = o.ap and o.ap[d] or 0, o.kr and o.kr[d] or 0
        local v, w = q.c[GDL[d]], q.c["k" .. GDL[d]]
        if v ~= nil then a[d] = v and 1 or 0; t = true end
        if w then
          tr = true
          if w == VACIO then ka[d] = 0
          elseif w < 0 then x.err(q.i, "k" .. GDL[d], "No puede ser negativo")
          else ka[d] = interno(d < 4 and "rig" or "rigrot", w) end
        end
        s, sr = s or a[d] == 1, sr + ka[d]
      end
      if t then o.ap = s and a or nil end
      if tr then o.kr = sr > 0 and ka or nil end
    end
  end }

-- cargas en nodos ---------------------------------------------
local FC = { "fx", "fy", "fz", "mx", "my", "mz" }
local function quitar(t, borrar)
  local fuera, r = {}, {}
  for _, q in ipairs(borrar) do fuera[q.k] = true end
  for i = 1, #t do if not fuera[i] then r[#r + 1] = t[i] end end
  return r
end
T.cargas_n = { n = "Cargas en los nodos", agregar = true, borrar = true, sel = "n", campo = "n",
  total = function(m) return #m.cn end,
  ayuda = function() return "FX, FY, FZ: fuerza en X, Y, Z (FZ positiva hacia arriba). MX, MY, MZ: momento alrededor de X, Y, Z. El caso dice a qué carga pertenece: CP = carga permanente, CT = carga temporal." end,
  cols = function(m)
    local c = { num("n", "Nodo"), opcion("c", "Caso", nombres(m.casos)) }
    for d = 1, 6 do c[#c + 1] = num(FC[d], FC[d]:upper(), d < 4 and "fuerza" or "momento") end
    return c
  end,
  fila = function(m, k)
    local q = m.cn[k]
    local v = { n = txt(q.n), c = q.c }
    for d = 1, 6 do v[FC[d]] = ver(d < 4 and "fuerza" or "momento", q.f[d] or 0) end
    return v
  end,
  nueva = function() return { n = "", c = Z.caso, fx = "0", fy = "0", fz = "0", mx = "0", my = "0", mz = "0" } end,
  aplicar = function(x)
    local m = x.m
    local function poner(q, o)
      local c = q.c
      if c.n == VACIO then x.err(q.i, "n", "Falta el nodo")
      elseif c.n then
        if not entero_en(c.n, #m.nudos) then x.err(q.i, "n", "No existe el nodo " .. txt(c.n)) else o.n = c.n end
      end
      if c.c then o.c = c.c end
      local s = 0
      for d = 1, 6 do
        local v = c[FC[d]]
        if v then o.f[d] = v == VACIO and 0 or interno(d < 4 and "fuerza" or "momento", v) end
        s = s + abs(o.f[d] or 0)
      end
      if s == 0 then x.err(q.i, "fz", "La carga está en cero: borre la fila") end
    end
    for _, q in ipairs(x.cambios) do poner(q, m.cn[q.k]) end
    for _, q in ipairs(x.nuevas) do
      local o = { c = Z.caso, f = { 0, 0, 0, 0, 0, 0 } }
      poner(q, o)
      if q.c.n == nil then x.err(q.i, "n", "Falta el nodo") end
      m.cn[#m.cn + 1] = o
    end
    if x.hay() then return end
    m.cn = quitar(m.cn, x.borrar)
  end }

-- cargas en barras --------------------------------------------
local function indice(t, v) for i = 1, #t do if t[i] == v then return i end end return 1 end
T.cargas_b = { n = "Cargas en las barras", agregar = true, borrar = true, sel = "b", campo = "b",
  total = function(m) return #m.cb end,
  ayuda = function()
    return "Valor en " .. U.etiqueta("dist") .. " (repartida), " .. U.etiqueta("fuerza") .. " (puntual) o " .. U.etiqueta("momento") .. " (momento). «Desde» y «Hasta» se miden desde el nodo I; en blanco, el valor final es igual al inicial y «Hasta» es el final. Gravedad es positiva hacia abajo; 1, 2, 3 son los ejes de la barra. CP = carga permanente, CT = carga temporal."
  end,
  cols = function(m)
    local w = { col = "t", en = LISTA.de({ 1 }) }
    return { num("b", "Barra"), opcion("c", "Caso", nombres(m.casos)), opcion("t", "Tipo", TCARGAN), opcion("dir", "Dirección", DIRN),
      col("w1", "Valor inicial", "num", "según tipo"), col("w2", "Valor final", "num", "según tipo", { aplica = w }),
      num("a", "Desde", "long"), num("z", "Hasta", "long", { aplica = w }), fijo("u", "Unidad") }
  end,
  fila = function(m, k)
    local q = m.cb[k]
    local u, w = UCARGA[q.t], q.t == "w"
    return { b = txt(q.b), c = q.c, t = indice(TCARGA, q.t), dir = indice(DIR, tostring(q.dir or "G")), w1 = ver(u, q.w1),
      w2 = w and ver(u, q.w2) or "", a = ver("long", q.a or 0), z = w and ver("long", q.z) or "", u = U.etiqueta(u) }
  end,
  nueva = function() return { b = "", c = Z.caso, t = 1, dir = 1, w1 = "", w2 = "", a = "0", z = "" } end,
  aplicar = function(x)
    local m = x.m
    local function poner(q, o, nueva)
      local c = q.c
      if c.b == VACIO then x.err(q.i, "b", "Falta la barra")
      elseif c.b then
        if not entero_en(c.b, #m.barras) then x.err(q.i, "b", "No existe la barra " .. txt(c.b)) else o.b = c.b end
      end
      if c.c then o.c = c.c end
      if c.dir then o.dir = DIR[c.dir] end
      local antes = o.t
      if c.t then o.t = TCARGA[c.t] end
      local u = UCARGA[o.t]
      -- al cambiar de tipo, los números que se ven pasan a la unidad del tipo nuevo
      if not nueva and o.t ~= antes then
        local v = x.orig(q.k)
        if c.w1 == nil then c.w1 = numero(v.w1) end
        if c.w2 == nil and o.t == "w" then c.w2 = numero(v.w2) end
      end
      if c.w1 == VACIO then x.err(q.i, "w1", "Falta el valor") elseif c.w1 then o.w1 = interno(u, c.w1) end
      if o.t ~= "w" then o.w2, o.z = nil, nil
      else
        if c.w2 == VACIO then o.w2 = nil elseif c.w2 then o.w2 = interno(u, c.w2) end
        if c.z == VACIO then o.z = nil elseif c.z then o.z = interno("long", c.z) end
      end
      if c.a == VACIO then o.a = nil elseif c.a then o.a = interno("long", c.a) end
      if nueva and o.t == "w" and o.a == 0 then o.a = nil end       -- como al agregarla en la app
      local b = o.b and m.barras[o.b]
      if not b or not o.w1 then return end
      if o.w1 == 0 and (o.w2 or o.w1) == 0 then x.err(q.i, "w1", "La carga está en cero: borre la fila") end
      local L = largo(m, b.i, b.j)
      local tol = L * 1e-6
      if o.a and (o.a < 0 or o.a > L + tol) then x.err(q.i, "a", "Debe estar entre 0 y " .. U.num(L * U.factor("long"), 6)) end
      if o.a and o.a > L then o.a = L end
      if o.z then
        if o.z > L + tol or o.z <= (o.a or 0) then x.err(q.i, "z", "Debe ser mayor que «Desde» y no pasar de " .. U.num(L * U.factor("long"), 6)) end
        if o.z > L then o.z = L end
      end
    end
    for _, q in ipairs(x.cambios) do poner(q, m.cb[q.k]) end
    for _, q in ipairs(x.nuevas) do
      local o = { c = Z.caso, t = "w", dir = "G" }
      poner(q, o, true)
      if q.c.b == nil then x.err(q.i, "b", "Falta la barra") end
      if q.c.w1 == nil then x.err(q.i, "w1", "Falta el valor") end
      m.cb[#m.cb + 1] = o
    end
    if x.hay() then return end
    m.cb = quitar(m.cb, x.borrar)
  end }

-- secciones, materiales y casos ---------------------------------
local function nombre(x, q, o)
  if q.c.nom == nil then return end
  if q.c.nom == "" then x.err(q.i, "nom", "Escriba un nombre") else o.nom = q.c.nom:sub(1, 60) end
end
-- borra definiciones de atrás para adelante con la función de la app, que corre los índices
local function borrar_varios(x, campo, usos)
  local q = {}
  for _, f in ipairs(x.borrar) do
    local n = usos and usos(f.k) or 0
    if n > 0 then x.err(f.i, "nom", "Se usa en " .. n .. " elemento(s). Cámbielos primero") else q[#q + 1] = f end
  end
  if #q > 0 and #q >= #x.m[campo] then x.err(q[1].i, "nom", "Debe quedar al menos uno") end
  if x.hay() then return end
  table.sort(q, function(a, b) return a.k > b.k end)
  for _, f in ipairs(q) do borrar_def(x.m, campo, f.k) end
end
local function cuenta(t, campo, k) local n = 0; for _, o in ipairs(t) do if o[campo] == k then n = n + 1 end end return n end

local DIMS = { rect = { "b", "h" }, circ = { "h" }, I = { "b", "h", "tf", "tw" }, cajon = { "b", "h", "tf", "tw" }, tubo = { "h", "tw" }, gen = { "A", "I3", "I2", "J" } }
local CANT = { b = "canto", h = "canto", tf = "canto", tw = "canto", A = "A", I3 = "I", I2 = "I", J = "I" }
local function aplica_a(k)
  local r = LISTA.de()
  for i, f in ipairs(FORMA) do for _, d in ipairs(DIMS[f]) do if d == k then r[#r + 1] = i end end end
  return { col = "forma", en = r }
end
T.secciones = { n = "Secciones", agregar = true, borrar = true, sel = "s",
  total = function(m) return #m.secs end,
  ayuda = function() return "b = ancho; h = peralte o diámetro; tf = espesor del ala; tw = espesor del alma o de la pared. A = área; I3 = inercia principal; I2 = la otra; J = constante de torsión. Se calculan solas, salvo en «Por propiedades»." end,
  cols = function(m)
    local c = { fijo("id", "N.º"), col("nom", "Nombre", "texto"), opcion("mat", "Material", nombres(m.mats)), opcion("forma", "Forma", FORMAN) }
    for _, k in ipairs({ "b", "h", "tf", "tw", "A", "I3", "I2", "J" }) do c[#c + 1] = num(k, k, CANT[k], { aplica = aplica_a(k) }) end
    return c
  end,
  fila = function(m, k)
    local s = m.secs[k]
    local f = indice(FORMA, s.forma)
    local conocida = FORMA[f] == s.forma
    local v = { id = k, nom = s.nom, mat = s.mat, forma = conocida and f or "" }
    local p = A.seccion(s)
    for _, d in ipairs(conocida and DIMS[s.forma] or {}) do v[d] = ver(CANT[d], s[d]) end
    if s.forma ~= "gen" then                        -- calculadas y de solo lectura: con menos cifras
      for _, d in ipairs({ "A", "I3", "I2", "J" }) do v[d] = fmt("%.6g", p[d] * U.factor(CANT[d])) end
    end
    return v
  end,
  nueva = function(m) return { nom = "Sección " .. #m.secs + 1, mat = 1, forma = 1 } end,
  aplicar = function(x)
    local m = x.m
    local function poner(q, o)
      local c = q.c
      nombre(x, q, o)
      if c.mat then o.mat = c.mat end
      local forma = c.forma and FORMA[c.forma] or o.forma
      local dims = DIMS[forma]
      if not dims then return end
      local cambia = c.forma ~= nil and forma ~= o.forma
      for _, d in ipairs(dims) do if c[d] ~= nil then cambia = true end end
      if not cambia then return end
      local p = o.forma and A.seccion(o) or {}
      local s = { nom = o.nom, mat = o.mat, forma = forma }
      local mal = false
      for _, d in ipairs(dims) do
        local v = c[d]
        if v == VACIO then x.err(q.i, d, "Falta el valor"); mal = true
        elseif v then
          if v <= 0 and not (d == "I3" or d == "I2" or d == "J") or v < 0 then x.err(q.i, d, "Debe ser mayor que cero"); mal = true
          else s[d] = interno(CANT[d], v) end
        else
          s[d] = o[d] or forma == "gen" and p[d] or nil
          if not s[d] then x.err(q.i, d, "Falta el valor"); mal = true end
        end
      end
      if mal then return end
      if forma == "circ" or forma == "tubo" then s.b = s.h end
      if forma == "gen" then s.As2, s.As3 = o.As2, o.As3 end
      if (forma == "I" or forma == "cajon") and (s.h <= 2 * s.tf or s.b <= s.tw * (forma == "cajon" and 2 or 1)) or forma == "tubo" and s.h <= 2 * s.tw then
        return x.err(q.i, "tw", "Los espesores no caben en la sección")
      end
      for k in pairs(o) do o[k] = nil end
      for k, v in pairs(s) do o[k] = v end
    end
    for _, q in ipairs(x.cambios) do poner(q, m.secs[q.k]) end
    for _, q in ipairs(x.nuevas) do
      local o = { nom = "Sección " .. #m.secs + 1, mat = 1 }
      if not q.c.forma then q.c.forma = 1 end
      poner(q, o)
      m.secs[#m.secs + 1] = o
    end
    if x.hay() then return end
    borrar_varios(x, "secs", function(k) return cuenta(m.barras, "s", k) end)
  end }

T.materiales = { n = "Materiales", agregar = true, borrar = true,
  total = function(m) return #m.mats end,
  ayuda = function() return "E = módulo de elasticidad; ν = coeficiente de Poisson; γ = peso específico (peso por unidad de volumen)." end,
  cols = function() return { fijo("id", "N.º"), col("nom", "Nombre", "texto"), num("E", "E", "E"), num("nu", "ν"), num("g", "γ", "peso") } end,
  fila = function(m, k) local o = m.mats[k]; return { id = k, nom = o.nom, E = ver("E", o.E), nu = txt(o.nu), g = ver("peso", o.g) } end,
  nueva = function(m) return { nom = "Material " .. #m.mats + 1, E = ver("E", 2e7), nu = "0.2", g = ver("peso", 24) } end,
  aplicar = function(x)
    local m = x.m
    local function poner(q, o)
      local c = q.c
      nombre(x, q, o)
      for _, e in ipairs({ "E", "nu", "g" }) do
        local v = c[e]
        if v == VACIO then x.err(q.i, e, "Falta el valor")
        elseif v then
          if e == "E" and v <= 0 then x.err(q.i, e, "Debe ser mayor que cero")
          elseif e == "nu" and (v < 0 or v > 0.499) then x.err(q.i, e, "Debe estar entre 0 y 0,499")
          elseif v < 0 then x.err(q.i, e, "No puede ser negativo")
          else o[e] = e == "nu" and v or interno(e == "E" and "E" or "peso", v) end
        end
      end
    end
    for _, q in ipairs(x.cambios) do poner(q, m.mats[q.k]) end
    for _, q in ipairs(x.nuevas) do
      local o = { nom = "Material " .. #m.mats + 1, E = 2e7, nu = 0.2, g = 24 }
      poner(q, o)
      m.mats[#m.mats + 1] = o
    end
    if x.hay() then return end
    borrar_varios(x, "mats", function(k) return cuenta(m.secs, "mat", k) + cuenta(m.esps, "mat", k) end)
  end }

T.casos = { n = "Casos de carga", agregar = true, borrar = true,
  total = function(m) return #m.casos end,
  ayuda = function() return "Peso propio: factor por el que se multiplica el peso de la estructura en ese caso (0 = no se incluye). CP = carga permanente, CT = carga temporal. Borrar un caso borra sus cargas." end,
  cols = function() return { fijo("id", "N.º"), col("nom", "Nombre", "texto"), num("pp", "Peso propio") } end,
  fila = function(m, k) local o = m.casos[k]; return { id = k, nom = o.nom, pp = txt(o.pp or 0) } end,
  nueva = function(m) return { nom = "Caso " .. #m.casos + 1, pp = "0" } end,
  aplicar = function(x)
    local m = x.m
    local function poner(q, o)
      nombre(x, q, o)
      if q.c.pp == VACIO then o.pp = 0 elseif q.c.pp then o.pp = q.c.pp end
    end
    for _, q in ipairs(x.cambios) do poner(q, m.casos[q.k]) end
    for _, q in ipairs(x.nuevas) do
      local o = { nom = "Caso " .. #m.casos + 1, pp = 0 }
      poner(q, o)
      local n = #m.casos + 1
      m.casos[n] = o                                -- como al agregar un caso en la app
      for _, c in ipairs(m.combos) do c.f[n] = 0 end
      m.masa[n], m.pd.f[n] = 0, 0
    end
    if x.hay() then return end
    borrar_varios(x, "casos")
  end }

-- ------------------------------------------------------------ interfaz con la página
local function sello() return E.ver .. "/" .. U.actual end

-- filas del modelo que corresponden a lo seleccionado en el dibujo (nil = la tabla no se filtra)
local function filtro(t)
  if not t.sel then return end
  local m, r = E.m, {}
  if t.sel == "s" then
    if #E.lista("b") == 0 then return end
    for _, k in ipairs(E.lista("b")) do r[m.barras[k].s] = true end
    return r
  end
  if #E.lista(t.sel) == 0 then return end
  if t.campo then
    for i, q in ipairs(t.campo == "n" and m.cn or m.cb) do if E.sel[t.sel][q[t.campo]] then r[i] = true end end
  else for _, k in ipairs(E.lista(t.sel)) do r[k] = true end end
  return r
end

function API.tablas()
  local r = LISTA.de()
  for i, id in ipairs(ORDEN) do r[i] = { id = id, n = T[id].n, filas = T[id].total(E.m) } end
  return r
end
function API.tabla(id, solo)
  local t, m = T[id], E.m
  local f = filtro(t)
  local filas = LISTA.de()
  for k = 1, t.total(m) do
    if not (solo and f) or f[k] then filas[#filas + 1] = { k = k, v = t.fila(m, k) } end
  end
  return { id = id, n = t.n, cols = LISTA.de(t.cols(m)), filas = filas, ayuda = t.ayuda(m), agregar = t.agregar or false, borrar = t.borrar or false,
    nueva = t.nueva and t.nueva(m) or nil, filtrable = f ~= nil, sello = sello() }
end

local function igual(a, b)
  if type(a) ~= "table" then return a == b end
  if type(b) ~= "table" then return false end
  for k, v in pairs(a) do if not igual(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

function API.tabla_aplicar(id, filas, marca)
  local t, errores = T[id], LISTA.de()
  local function err(i, c, msg) errores[#errores + 1] = { fila = i, col = c, msg = msg } end
  local function falla() return { errores = errores } end
  if marca and marca ~= sello() then err(0, "", "El modelo cambió mientras la tabla estaba abierta. Vuelva a abrirla."); return falla() end
  local cols, total = t.cols(E.m), t.total(E.m)
  local x = { m = E.copia(E.m), cambios = {}, nuevas = {}, borrar = {}, err = err, hay = function() return #errores > 0 end,
    orig = function(k) return t.fila(E.m, k) end }
  local ya = {}
  for i = 1, #filas do
    local q = filas[i]
    local k, v = q.k, q.v or {}
    if k ~= nil and (not entero_en(k, total) or ya[k]) then err(i, "", "Fila desconocida o repetida")
    elseif q.borrar then
      if not t.borrar then err(i, "", "En esta tabla no se borran filas")
      elseif k then ya[k] = true; x.borrar[#x.borrar + 1] = { i = i, k = k } end
    elseif not k and not t.agregar then err(i, "", "En esta tabla no se agregan filas")
    else
      local antes = k and t.fila(E.m, k) or nil
      local def = not k and t.nueva(E.m) or {}
      if k then ya[k] = true end
      local c, valor, cambia = {}, {}, false
      for _, co in ipairs(cols) do
        if co.tipo ~= "fijo" then
          local aplica = true
          if co.aplica then
            local d = valor[co.aplica.col]
            aplica = false
            for _, n in ipairs(co.aplica.en) do if n == d then aplica = true end end
          end
          local s = v[co.id]
          if s == nil then s = def[co.id] end
          if co.aplica == nil and antes then valor[co.id] = antes[co.id] end
          if aplica and s ~= nil then
            local n, e = leer(co, s)
            if antes and s == antes[co.id] then                              -- tal como se mostró
            elseif n == nil then err(i, co.id, e)
            elseif not antes then
              valor[co.id], c[co.id] = n, n
            else
              valor[co.id] = n
              local o = leer(co, antes[co.id])
              if n ~= o then c[co.id] = n; cambia = true end
            end
          end
        end
      end
      if not k then x.nuevas[#x.nuevas + 1] = { i = i, c = c }
      elseif cambia then x.cambios[#x.cambios + 1] = { i = i, k = k, c = c } end
    end
  end
  if #errores == 0 then t.aplicar(x) end
  if #errores > 0 then return falla() end
  if not igual(x.m, E.m) then
    H.modelar()
    E.guardar_paso()
    E.m = x.m
    if #x.borrar > 0 then E.sin_sel() end
    H.msg = nil
    E.cambio()
  end
  return API.suelta and API.suelta() or { ok = true }
end

-- ------------------------------------------------------------ información del objeto (clic derecho)
local ARR = 16                                      -- franja de menús de la app (igual que en puente-taller.lua)
-- nodo o barra bajo el punto, buscado con el mismo toque de la app; la selección y la vista quedan como estaban
function API.objeto(x, y, dedo)
  local sel, tool, msg, r, hov, pts, menu = E.sel, H.tool, H.msg, Z.r, H.hov, H.pts, H.menu
  local tarea = E.tarea
  if tarea then return false end
  local function va(a, b)
    E.sin_sel(); H.tool, Z.r, H.menu = "sel", nil, nil
    H.mouseDown(a, b + ARR); H.mouseUp()
    local n, k = E.lista("n")[1], E.lista("b")[1]
    if n then return { t = "nodo", k = n } end
    if k then return { t = "barra", k = k } end
  end
  local o = va(x, y)
  if dedo then
    for _, q in ipairs({ { 6, 1 }, { 11, 2 } }) do
      for i = 0, 7 do o = o or va(x + q[1] * math.cos(i * math.pi / 4), y + q[1] * math.sin(i * math.pi / 4)) end
    end
  end
  E.sel, H.tool, H.msg, Z.r, H.hov, H.pts, H.menu = sel, tool, msg, r, hov, pts, menu
  return o or false
end

local function cant(c, v, s) return U.num(abs(v * U.factor(c)) < 1e-7 and 0 or v * U.factor(c), s or 4) end
local function con_u(c, v) return cant(c, v, 5) .. " " .. U.etiqueta(c) end
local function fila(t, e, v) t[#t + 1] = { e, v } end
local function lista6(noms, v, uni, hi)
  local r = LISTA.de()
  for d = 1, 6 do fila(r, noms[d], cant(uni(d), v[d]) .. (hi and " / " .. cant(uni(d), hi[d]) or "") .. " " .. U.etiqueta(uni(d))) end
  return r
end
local function udesp(d) return d < 4 and "desp" or "giro" end
local function ufza(d) return d < 4 and "fuerza" or "momento" end

local function titulo_resultado(r)
  if r.fuente == "caso" then return Z.nombre_caso(r.c) end
  if r.fuente == "modo" then return "modo " .. r.k .. " (forma sin escala real)" end
  if r.fuente == "sismo" then return "sismo " .. (r.d == 1 and "X" or "Y") .. " (máximos, sin signo)" end
  if r.fuente == "est" then return "sismo estático " .. (r.d == 1 and "X" or "Y") end
  if r.fuente == "th" then return fmt("t = %.2f s", (r.i - 1) * E.th.dt) end
  return "diseño (máximo / mínimo)"
end
local function resultado_nodo(n)
  local r, an, m = Z.r, E.an, E.m
  if not (r and an) then return end
  local out = { tit = "Resultados: " .. titulo_resultado(r), bloques = LISTA.de() }
  local function bloque(t, f) out.bloques[#out.bloques + 1] = { tit = t, datos = f } end
  local D_ = { "UX", "UY", "UZ", "RX", "RY", "RZ" }
  local R_ = { "Fuerza X", "Fuerza Y", "Fuerza Z", "Momento X", "Momento Y", "Momento Z" }
  if r.fuente == "dis" then
    local Dis = require("web.modal3d-diseno")
    local hi, lo = Dis.desp(an, E.sis, m, r.k, n)
    bloque("Desplazamientos (máximo / mínimo)", lista6(D_, hi, udesp, lo))
    local re = Dis.reacciones(an, E.sis, m, r.k)[n]
    if re then bloque("Reacción (máximo / mínimo)", lista6(R_, re.max, ufza, re.min)) end
  elseif r.fuente == "sismo" then
    bloque("Desplazamientos", lista6(D_, S.desp(E.sis, r.d, n), udesp))
    local re = require("web.modal3d-diseno").reac_sismo(E.sis, r.d)[n]
    if re then bloque("Reacción", lista6(R_, re, ufza)) end
  else
    local est = Z.estado(r)
    bloque("Desplazamientos", lista6(D_, A.desp(an, est, n), udesp))
    if r.fuente ~= "modo" then
      local re = A.reacciones(an, est)[n]
      if re then bloque("Reacción", lista6(R_, re, ufza)) end
    end
  end
  return out
end

local function losas_con(m, i, j)                   -- ¿la barra es borde de una losa o lámina con carga por área?
  for _, q in ipairs(m.ca) do
    local l, h = m.laminas[q.l], 0
    for k = 1, 4 do if l.n[k] == i or l.n[k] == j then h = h + 1 end end
    if h == 2 then return true end
  end
end

function API.info(t, k)
  local m = E.m
  local d, cargas = LISTA.de(), LISTA.de()
  local r = { t = t, k = k, datos = d, cargas = cargas, acciones = LISTA.de() }
  local function accion(n, i, it) r.acciones[#r.acciones + 1] = { n = n, i = i, m = LISTA.de({ "Asignar", it }) } end
  if t == "nodo" then
    local o = m.nudos[k]
    r.tit = "Nodo " .. k
    fila(d, "Coordenadas X, Y, Z", cant("long", o[1], 6) .. ", " .. cant("long", o[2], 6) .. ", " .. cant("long", o[3], 6) .. " " .. U.etiqueta("long"))
    local ap = {}
    for g = 1, 6 do if o.ap and o.ap[g] == 1 then ap[#ap + 1] = GDL[g]:upper() end end
    fila(d, "Apoyo", #ap == 0 and (o.kr and "Elástico" or "Libre") or #ap == 6 and "Empotrado (UX UY UZ RX RY RZ)" or "Restringido: " .. table.concat(ap, " "))
    if o.kr then
      for g = 1, 6 do if o.kr[g] ~= 0 then fila(d, "Resorte " .. GDL[g]:upper(), con_u(g < 4 and "rig" or "rigrot", o.kr[g])) end end
    end
    fila(d, "Peso adicional para la masa", o.m and con_u("fuerza", o.m * 9.81) or "No tiene")
    local bs = {}
    for i, b in ipairs(m.barras) do if b.i == k or b.j == k then bs[#bs + 1] = i end end
    fila(d, "Barras que llegan", #bs > 0 and table.concat(bs, ", ") or "Ninguna")
    local NOM = { "FX", "FY", "FZ", "MX", "MY", "MZ" }
    for _, q in ipairs(m.cn) do
      if q.n == k then
        local s = {}
        for g = 1, 6 do if (q.f[g] or 0) ~= 0 then s[#s + 1] = NOM[g] .. " = " .. con_u(ufza(g), q.f[g]) end end
        cargas[#cargas + 1] = m.casos[q.c].nom .. ": " .. table.concat(s, ", ")
      end
    end
    r.res = resultado_nodo(k)
    accion("Apoyo", "apoyo", "Apoyos...")
    accion("Carga en el nodo", "carga", "Carga en nudos...")
    accion("Peso adicional", "mas", "Peso en nudos...")
  else
    local b = m.barras[k]
    local s = m.secs[b.s]
    r.tit = "Barra " .. k
    fila(d, "Nodos", "I = " .. b.i .. ", J = " .. b.j)
    fila(d, "Longitud", con_u("long", largo(m, b.i, b.j)))
    fila(d, "Sección", s.nom)
    fila(d, "Material", m.mats[s.mat].nom)
    fila(d, "Tipo", b.cer and "Armadura (solo axial)" or "Marco (flexión)")
    if not b.cer then
      if b.ri or b.rj then fila(d, "Rótulas", b.ri and b.rj and "En I y en J" or b.ri and "En I" or "En J") end
      if b.bi or b.bj then fila(d, "Brazos rígidos", "I: " .. con_u("long", b.bi or 0) .. ", J: " .. con_u("long", b.bj or 0)) end
    end
    if b.ang then fila(d, "Giro de la sección", txt(b.ang) .. "°") end
    for _, q in ipairs(m.cb) do
      if q.b == k then
        local u = UCARGA[q.t]
        local txt_ = m.casos[q.c].nom .. ": " .. TCARGAN[indice(TCARGA, q.t)]:lower() .. ", " .. DIRN[indice(DIR, tostring(q.dir or "G"))] .. ", " .. con_u(u, q.w1)
        if q.t == "w" then
          if q.w2 and q.w2 ~= q.w1 then txt_ = txt_ .. " a " .. con_u(u, q.w2) end
          if (q.a or 0) > 0 or q.z then txt_ = txt_ .. ", de " .. con_u("long", q.a or 0) .. " a " .. (q.z and con_u("long", q.z) or "el final") end
        else txt_ = txt_ .. " a " .. con_u("long", q.a or 0) end
        cargas[#cargas + 1] = txt_
      end
    end
    for _, c in ipairs(m.casos) do if (c.pp or 0) ~= 0 then cargas[#cargas + 1] = c.nom .. ": además, el peso propio" end end
    if losas_con(m, b.i, b.j) then cargas[#cargas + 1] = "También recibe carga de las losas vecinas (vea «Carga por área»)." end
    r.esfuerzos = Z.r and E.an and true or false
    if r.esfuerzos then r.res = { tit = "Resultado visible: " .. titulo_resultado(Z.r), bloques = LISTA.de() } end
    accion("Carga en la barra", "carga", "Carga en barras...")
    accion("Sección", "seccion", "Sección...")
    accion("Rótulas y brazos", "biela", "Conexiones, brazos...")
  end
  return r
end
function API.elegir_objeto(t, k)                    -- antes de abrir una de las ediciones de la app
  E.sin_sel()
  E.sel[t == "nodo" and "n" or "b"][k] = true
  H.msg = nil
  return API.suelta()
end
function API.esfuerzos(k)                           -- el panel de la barra que la app muestra en resultados
  if Z.r and E.an then Pn.barra(H, k, 0.5) end
  return API.suelta()
end
