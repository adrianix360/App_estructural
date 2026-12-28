-- puente-estructural.lua - Expone a la página el editor, el solver y los métodos de la App Estructural (sin cambios).
local ED, U, Res, Mem = require("ui.modelo_ed"), require("ui.unidades"), require("ui.resultados"), require("ui.memoria")
local S, Esf, CALC, CAT, T = require("core.solver"), require("core.esfuerzos"), require("core.calculo"), require("core.catalogo"), require("core.plantillas")
local CANT = { "fuerza", "long", "dist", "momento", "E", "A", "I", "desp", "giro", "temp", "canto", "rig", "rigrot", "alfa" }
local abs = math.abs
ED.m = ED.nuevo()

local function falla(ok, msg) if not ok then error({ msg = msg or "No se pudo hacer ese cambio" }) end; return ok end
local function unidades()
  local t = { nom = U.actual }
  for _, c in ipairs(CANT) do t[c] = { f = U.factor(c), u = U.etiqueta(c) } end
  return t
end
local function modelo()
  local m = ED.m
  local N, B = LISTA.de(), LISTA.de()
  for i, n in ipairs(m.nodos) do N[i] = { x = n.x, y = n.y, tipo = ED.apoyo_tipo(n.apoyo), apoyo = n.apoyo, carga = n.carga } end
  for e, b in ipairs(m.barras) do
    local q = COPIA(b); q.L = ED.longitud(m, e); q.cargas = LISTA.de(q.cargas); B[e] = q
  end
  return { nodos = N, barras = B }
end
function API.estado() return { m = modelo(), uni = unidades(), des = ED.puede_deshacer(), reh = ED.puede_rehacer(), props = ED.props } end
function API.inicio()
  local M, Q = {}, {}
  for i, m in ipairs(CAT.materiales) do M[i] = { id = m.id, nom = m.nombre, E = m.E } end
  for i, s in ipairs(CAT.secciones) do Q[i] = { id = s.id, nom = s.nombre, dims = {} }; for k, d in ipairs(s.dims) do Q[i].dims[k] = { id = d[1], etq = d[2], v = d[3] } end end
  return { materiales = M, secciones = Q, plantillas = T.lista, ejemplos = ED.ejemplos, fuerzas = U.fuerzas, longitudes = U.longitudes, fu = U.fu, lu = U.lu }
end
function API.unidades(n) falla(U.set(n), "Unidades desconocidas"); Mem.modelo_cambiado() end

-- ---------------------------------------------------------------- edición: cada función se aplica con deshacer
local OP = {}
local function en_barra(m, x, y)                               -- barra que pasa por (x, y), y su distancia desde i
  for e, b in ipairs(m.barras) do
    local p, q, L = m.nodos[b.ni], m.nodos[b.nj], ED.longitud(m, e)
    local t = ((x - p.x) * (q.x - p.x) + (y - p.y) * (q.y - p.y)) / L
    local d = abs((x - p.x) * (q.y - p.y) - (y - p.y) * (q.x - p.x)) / L
    if d < 1e-6 and t > 1e-3 and t < L - 1e-3 then return e, t end
  end
end
local function nodo_en(m, x, y)
  local i = ED.nodo_cerca(m, x, y, 1e-6)
  if i then return i end
  local e, a = en_barra(m, x, y)
  if e and m.barras[e].tipo ~= "resorte" then return (falla(ED.dividir_barra(m, e, a))) end
  local n, c = ED.agregar_nodo(m, x, y)
  falla(n, c)
  return n
end
function OP.barra(m, x1, y1, x2, y2, tipo)
  local i, j = nodo_en(m, x1, y1), nodo_en(m, x2, y2)
  if i == j then error({ msg = "La barra necesita dos puntos distintos" }) end
  local p = COPIA(ED.props); p.tipo = tipo or "portico"
  local e, msg = ED.agregar_barra(m, i, j, p)
  falla(e, msg)
end
-- conserva las cargas repartidas en todo el largo cuando la barra cambia de tamaño
local function mover(m, i, x, y)
  local todas = {}
  for e, b in ipairs(m.barras) do
    if b.ni == i or b.nj == i then
      local L = ED.longitud(m, e)
      for _, c in ipairs(b.cargas) do todas[#todas + 1] = { e = e, c = c, L = L, fin = c.b and abs(c.b - L) < 1e-6 or c.a and not c.b and abs(c.a - L) < 1e-6 } end
    end
  end
  falla(ED.mover_nodo(m, i, x, y))
  for _, q in ipairs(todas) do
    local L = ED.longitud(m, q.e)
    if q.fin then if q.c.b then q.c.b = L else q.c.a = L end end
  end
  ED.ajustar_todas(m)
end
OP.mover = mover
function OP.apoyo(m, i, t, ang) if t == "inclinado" then falla(ED.set_rodillo_inclinado(m, i, ang or 30)) else falla(ED.set_apoyo_tipo(m, i, t)) end end
function OP.resorte(m, i, a, b, c) falla(ED.set_resorte(m, i, a, b, c)) end
function OP.asiento(m, i, a, b, c) if m.nodos[i].apoyo and m.nodos[i].apoyo.ang then falla(ED.set_asentamiento_inclinado(m, i, b)) else falla(ED.set_asentamiento(m, i, a, b, c)) end end
function OP.carga_nodo(m, i, fx, fy, mz) falla(ED.set_carga_nodo(m, i, fx, fy, mz)) end
function OP.sumar_nodo(m, i, fx, fy, mz) local c = m.nodos[i].carga or { fx = 0, fy = 0, mz = 0 }; falla(ED.set_carga_nodo(m, i, c.fx + fx, c.fy + fy, c.mz + mz)) end
function OP.carga_barra(m, e, c) if c.b == nil and (c.t == "w" or c.t == "wp") then c.a, c.b = 0, ED.longitud(m, e) end; falla(ED.agregar_carga_barra(m, e, c)) end
function OP.cambiar_carga(m, e, k, c) falla(ED.reemplazar_carga_barra(m, e, k, c)) end
function OP.quitar_carga(m, e, k) falla(ED.borrar_carga_barra(m, e, k)) end
function OP.borrar_nodo(m, i) falla(ED.borrar_nodo(m, i)) end
function OP.borrar_barra(m, e)
  local b = m.barras[e]
  falla(ED.borrar_barra(m, e))
  local L = { b.ni, b.nj }; table.sort(L)                       -- los nudos que quedan sueltos y sin nada se van con ella
  for k = 2, 1, -1 do
    local i, n, usa = L[k], m.nodos[L[k]], false
    for _, q in ipairs(m.barras) do if q.ni == i or q.nj == i then usa = true end end
    if not usa and not n.apoyo and not n.carga then ED.borrar_nodo(m, i) end
  end
end
function OP.dividir(m, e, a) falla(ED.dividir_barra(m, e, a)) end
function OP.tipo(m, e, t)
  local b = m.barras[e]
  if t == "cercha" and #b.cargas > 0 then error({ msg = "Quite primero las cargas de la barra: en una cercha van en los nodos" }) end
  b.tipo = t; if t == "cercha" then b.rot_i, b.rot_j = false, false end
end
function OP.tipo_todas(m, t) ED.convertir_todo(m, t) end
function OP.rotula(m, e, a, si) m.barras[e][a == "i" and "rot_i" or "rot_j"] = si end
-- p = { E, A, I, h, sec, mat, ... }; e = 0 cambia todas y las que se dibujen después
function OP.seccion(m, e, p)
  local q = { E = p.E, A = p.A, I = p.I, h = p.h, sec = p.sec, mat = p.mat }
  if not (q.E and q.E > 0 and q.A and q.A > 0 and q.I and q.I > 0) then error({ msg = "E, A e I deben ser mayores que 0" }) end
  if e == 0 then for _, b in ipairs(m.barras) do ED.aplicar_props(b, q) end; ED.aplicar_props(ED.props, q) else ED.aplicar_props(m.barras[e], q) end
end
function API.op(nom, ...)
  local a, n = { ... }, select("#", ...)
  local err
  local ok, msg = ED.hacer(function(m)
    local k, e = pcall(OP[nom], m, unpack(a, 1, n))
    if not k then return nil, type(e) == "table" and e.msg or tostring(e) end
    return true
  end)
  if not ok then error({ msg = msg }) end
  Mem.modelo_cambiado()
end
function API.deshacer() ED.deshacer(); Mem.modelo_cambiado() end
function API.rehacer() ED.rehacer(); Mem.modelo_cambiado() end
function API.vaciar() ED.reemplazar(ED.nuevo()); Mem.modelo_cambiado() end
function API.ejemplo(nom) ED.reemplazar(falla(ED.ejemplo(nom))); Mem.modelo_cambiado() end
function API.plantilla(id, v)
  local p = COPIA(ED.props); p.tipo = nil
  local m, msg = T.generar(id, v, p)
  falla(m, msg)
  local n; n, msg = ED.normalizar(m)
  ED.reemplazar(falla(n, msg)); Mem.modelo_cambiado()
end
function API.previa(id, v)                                     -- la plantilla sin aplicarla, para el dibujo
  local m, msg = T.generar(id, v, ED.props)
  falla(m, msg)
  local antes = ED.m; ED.m = m
  local r = modelo(); ED.m = antes
  return r
end
function API.seccion(id, d) local s, msg = CAT.generar(id, d); falla(s, msg); local a, b = CAT.contorno(id, d); s.ext, s.int = a and LISTA.de(a), b and LISTA.de(b); return s end

-- ---------------------------------------------------------------- solución
function API.resolver()
  Res.res, Res.mec = nil, nil
  local m = ED.m
  if #m.barras == 0 then return { estado = "vacio" } end
  local mc = ED.calculo(m)
  local ok, res, err = pcall(S.resolver, mc)
  if not ok then return { estado = "mal", msg = "No se pudo resolver: " .. tostring(res) } end
  if not res then
    local msg = CALC.nombrar(type(err) == "table" and err.msg or tostring(err), mc)
    if err.cod == "MECANISMO" then Res.mec = { clasif = S.clasificar(mc), inestable = true } end
    return { estado = "mal", mecanismo = err.cod == "MECANISMO", msg = msg, nodo = err.nodo, barra = err.barra }
  end
  res.rel = mc.rel
  res = CALC.vista(res, mc)
  Res.res = res
  local D, R, B = LISTA.de(), LISTA.de(), LISTA.de()
  for i in ipairs(m.nodos) do
    D[i] = res.d[i]
    local r = res.reac[i]
    if r then R[#R + 1] = { nodo = i, rx = r.rx, ry = r.ry, mz = r.mz } end
  end
  for e in ipairs(m.barras) do
    local b = res.barras[e]
    local q = { L = b.L, c = b.c, s = b.s }
    for _, k in ipairs({ "N", "V", "M" }) do
      local ex = LISTA.de()
      for i, x in ipairs(Esf.extremos(res, e, k)) do ex[i] = { x = x.x, v = x.val } end
      q[k] = { p = LISTA.de(Esf.muestras(res, e, k, 40)), ex = ex }
    end
    local d = LISTA.de()
    for i = 0, 24 do local x = b.L * i / 24; local _, _, _, _, v, u = Esf.eval(res, e, x); d[#d + 1] = x; d[#d + 1] = b.c * u - b.s * v; d[#d + 1] = b.s * u + b.c * v end
    q.d = d
    B[e] = q
  end
  return { estado = "ok", tipo = res.clasif.tipo, grado = res.clasif.grado, msg = res.clasif.msg, d = D, reac = R, barras = B, equilibrio = res.equilibrio.rel }
end
function API.en(e, x) local N, V, M, th, y, u = Esf.eval(Res.res, e, x); return { N = N, V = V, M = M, giro = th, v = y, u = u } end

-- ---------------------------------------------------------------- métodos paso a paso
function API.metodos()
  local L = LISTA.de()
  for _, i in ipairs(Mem.disponibles()) do
    local met, si, por = Mem.web.metodo(i)
    L[#L + 1] = { i = i, id = met.id, nom = met.nombre, ok = si, por = por, extra = met.extra or false }
  end
  return L
end
function API.documento(i)
  if Mem.imet ~= i then Mem.elegir_metodo(i) end
  local d = Mem.documento()
  if not d then return { caps = LISTA.de(), ops = LISTA.de() } end
  local c = LISTA.de()
  for k, q in ipairs(d.caps) do c[k] = q.titulo end
  local O = LISTA.de()
  for k, o in ipairs(Mem.web.opciones()) do
    O[k] = { id = o.id, titulo = o.titulo, tipo = o.tipo or "lista", n = o.n or 1, valor = o.valor, unidad = o.unidad, min = o.min, max = o.max, factor = o.factor, items = LISTA.de(o.items), sel = LISTA.de(o.sel) }
  end
  return { caps = c, ops = O }
end
-- los textos nombran teclas de la calculadora: aquí las opciones están arriba del procedimiento
local function sin_teclas(s)
  return (s:gsub("%s*Se puede comprobar con el CAS %(tecla x%)%.", ""):gsub("%(Opciones, o%)", "en las opciones de arriba"):gsub("[Ee]n Opciones %(o%)", "en las opciones de arriba"))
end
function API.capitulo(k)
  local L = LISTA.de()
  for i, b in ipairs(Mem.documento().caps[k].bloques()) do
    if b.t == "mat" then
      L[i] = { t = "mat", s = b.s, u = b.u, fil = LISTA.de(b.fil), col = LISTA.de(b.col), m = LISTA.de() }
      for r, f in ipairs(b.m) do L[i].m[r] = LISTA.de(f) end
    elseif b.t == "tab" then L[i] = { t = "tab", cab = LISTA.de(b.cab), filas = LISTA.de(b.filas) }
    elseif b.t == "graf" then L[i] = { t = "graf", s = b.s, x = LISTA.de(b.x), y = LISTA.de(b.y), ux = b.ux, uy = b.uy, marcas = LISTA.de(b.marcas), cortes = LISTA.de(b.cortes) }
    else L[i] = { t = (b.t == "h" or b.t == "ec" or b.t == "ok" or b.t == "mal") and b.t or "p", s = type(b.s) == "string" and sin_teclas(b.s) or b.s } end
  end
  return L
end
function API.opcion(id, v) Mem.web.fijar(id, v) end

function API.guardar() return { app = "estructural", v = 1, u = U.actual, modelo = ED.serializar(), props = ED.props } end
function API.abrir(t)
  if type(t) ~= "table" or t.app ~= "estructural" then error({ msg = "Este archivo no es de la App Estructural." }) end
  local m, msg = ED.normalizar(t.modelo)
  falla(m, msg)
  U.set(t.u)
  ED.importar({ modelo = t.modelo, props = t.props }); Mem.modelo_cambiado(); Mem.invalidar()
  return true
end

-- ---------------------------------------------------------------- tablas para exportar (n = partes en que se lee cada barra)
function API.exportar(n)
  local P = require("core.poly")
  local L, hoja = HOJAS()
  local m, r = ED.m, API.resolver()
  local function K(c, v) return v and v * U.factor(c) end
  local function e(s, c) return s .. " (" .. U.etiqueta(c) .. ")" end
  local AP = { libre = "Sin apoyo", articulado = "Articulado", rodilloX = "Rodillo", rodilloY = "Rodillo en pared", empotrado = "Empotrado", guiaX = "Guía horizontal", guiaY = "Guía vertical", inclinado = "Rodillo inclinado", resorte = "Resorte", otro = "Otro" }
  local TB = { portico = "Marco", cercha = "Cercha", rigida = "Rígida", resorte = "Resorte" }
  local f = hoja("Nodos", { "Nodo", e("X", "long"), e("Y", "long"), "Apoyo", "Ángulo (°)", e("kx", "rig"), e("ky", "rig"), e("k giro", "rigrot"), e("Asentamiento X", "desp"), e("Asentamiento Y", "desp"), e("Giro impuesto", "giro") }, "Coordenadas y apoyos")
  for i, q in ipairs(m.nodos) do
    local a = q.apoyo or {}
    f(i, K("long", q.x), K("long", q.y), AP[ED.apoyo_tipo(q.apoyo)], a.ang, K("rig", a.kx), K("rig", a.ky), K("rigrot", a.kr), K("desp", a.dx), K("desp", a.dy or a.dn), K("giro", a.drz))
  end
  f = hoja("Barras", { "Barra", "Nodo i", "Nodo j", e("Longitud", "long"), "Tipo", e("E", "E"), e("A", "A"), e("I", "I"), "Rótula en i", "Rótula en j" }, "Conectividad y propiedades")
  for i, b in ipairs(m.barras) do f(i, b.ni, b.nj, K("long", ED.longitud(m, i)), TB[b.tipo] or b.tipo, K("E", b.E), K("A", b.A), K("I", b.I), b.rot_i and "Sí" or "No", b.rot_j and "Sí" or "No") end
  f = hoja("Cargas en nodos", { "Nodo", e("FX", "fuerza"), e("FY", "fuerza"), e("M", "momento") }, "Fuerzas positivas a la derecha y hacia arriba; momento positivo antihorario")
  for i, q in ipairs(m.nodos) do local c = q.carga; if c then f(i, K("fuerza", c.fx), K("fuerza", c.fy), K("momento", c.mz)) end end
  f = hoja("Cargas en barras", { "Barra", "Tipo", "Dirección", e("Desde", "long"), e("Hasta", "long"), "Valor inicial", "Valor final", "Unidad" }, "Posiciones medidas desde el nodo i")
  local DI = { GX = "Global X", GY = "Global Y", L = "Perpendicular a la barra", LX = "A lo largo de la barra" }
  for i, b in ipairs(m.barras) do
    for _, c in ipairs(b.cargas or {}) do
      local a, z = K("long", c.a), K("long", c.b)
      if c.t == "P" then f(i, "Fuerza", DI[c.dir], a, nil, K("fuerza", c.p), nil, U.etiqueta("fuerza"))
      elseif c.t == "Pi" then f(i, "Fuerza inclinada", string.format("%.6g° desde X", c.ang), a, nil, K("fuerza", c.p), nil, U.etiqueta("fuerza"))
      elseif c.t == "M" then f(i, "Momento", "Antihorario", a, nil, K("momento", c.m), nil, U.etiqueta("momento"))
      elseif c.t == "w" then f(i, "Repartida", DI[c.dir], a, z, K("dist", c.w1), K("dist", c.w2), U.etiqueta("dist"))
      elseif c.t == "wp" then f(i, "Repartida por proyección", c.proy == "H" and "Hacia abajo, por largo horizontal" or "Hacia la derecha, por largo vertical", a, z, K("dist", c.w1), K("dist", c.w2), U.etiqueta("dist"))
      elseif c.t == "m" then f(i, "Momento repartido", "Antihorario", a, z, K("fuerza", c.m), K("fuerza", c.m), U.etiqueta("momento") .. "/" .. U.lu)
      elseif c.t == "T" then
        local al = string.format("α = %.6g 1/°C", c.alfa or 1.2e-5)
        f(i, "Temperatura uniforme", al, nil, nil, K("temp", c.du), nil, U.etiqueta("temp"))
        if (c.dg or 0) ~= 0 then f(i, "Diferencia de temperatura entre caras", al .. (c.h and string.format(", peralte %.6g %s", K("long", c.h), U.lu) or ""), nil, nil, K("temp", c.dg), nil, U.etiqueta("temp")) end
      elseif c.t == "err" then f(i, "Error de fabricación", "A lo largo de la barra", nil, nil, K("desp", c.d), nil, U.etiqueta("desp")) end
    end
  end
  if r.estado ~= "ok" then return { hojas = L, falta = r.estado == "mal" and r.msg or nil, uni = U.actual } end
  local res = Res.res
  local kd, kg, ed, eg = U.factor("desp"), U.factor("giro"), U.etiqueta("desp"), U.etiqueta("giro")
  if res.rel then kd, kg, ed, eg = U.rel("desp"), U.rel("giro"), "×1/EI", "×1/EI" end
  f = hoja("Desplazamientos", { "Nodo", "UX (" .. ed .. ")", "UY (" .. ed .. ")", "Giro (" .. eg .. ")" }, "Ejes globales; giro positivo antihorario")
  for i in ipairs(m.nodos) do local d = res.d[i]; if d then f(i, d.ux * kd, d.uy * kd, d.rz and d.rz * kg) end end
  f = hoja("Reacciones", { "Nodo", e("RX", "fuerza"), e("RY", "fuerza"), e("M", "momento") }, "Ejes globales; momento positivo antihorario")
  for i in ipairs(m.nodos) do local q = res.reac[i]; if q then f(i, K("fuerza", q.rx), K("fuerza", q.ry), K("momento", q.mz)) end end
  f = hoja("Esfuerzos en barras", { "Barra", e("x", "long"), e("N", "fuerza"), e("V", "fuerza"), e("M", "momento"), "Desplaz. axial (" .. ed .. ")", "Deflexión (" .. ed .. ")", "Giro (" .. eg .. ")" }, "x desde el nodo i. N positiva en tensión. Donde hay una carga puntual salen dos filas: antes y después. Desplazamientos en ejes de la barra")
  for i in ipairs(m.barras) do
    local b = res.barras[i]
    for t, q in ipairs(b.tramos) do
      local X = { q.x0 }
      for k = 0, n do local x = b.L * k / n; if x > q.x0 + 1e-9 * b.L and x < q.x1 - 1e-9 * b.L then X[#X + 1] = x end end
      X[#X + 1] = q.x1
      local sig = b.tramos[t + 1]
      for k, x in ipairs(X) do
        local N, V, M = P.eval(q.N, x), P.eval(q.V, x), P.eval(q.M, x)
        local igual = false                                       -- el final de un tramo se repite solo si hay un salto
        if sig and k == #X then
          local tol = 1e-9 * (abs(N) + abs(V) + abs(M)) + 1e-9
          igual = abs(P.eval(sig.N, x) - N) < tol and abs(P.eval(sig.V, x) - V) < tol and abs(P.eval(sig.M, x) - M) < tol
        end
        if not igual then f(i, K("long", x), K("fuerza", N), K("fuerza", V), K("momento", M), P.eval(q.u, x) * kd, P.eval(q.y, x) * kd, P.eval(q.th, x) * kg) end
      end
    end
  end
  f = hoja("Máximos por barra", { "Barra", "Esfuerzo", "Máximo", e("x del máximo", "long"), "Mínimo", e("x del mínimo", "long"), "Unidad" }, "Valores extremos exactos de N, V y M")
  for i in ipairs(m.barras) do
    for _, k in ipairs({ "N", "V", "M" }) do
      local a, z
      for _, q in ipairs(Esf.extremos(res, i, k)) do if not a or q.val > a.val then a = q end; if not z or q.val < z.val then z = q end end
      local c = k == "M" and "momento" or "fuerza"
      if a then f(i, k, K(c, a.val), K("long", a.x), K(c, z.val), K("long", z.x), U.etiqueta(c)) end
    end
  end
  return { hojas = L, uni = U.actual }
end
