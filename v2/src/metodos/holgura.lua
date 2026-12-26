-- metodos/holgura.lua: cierre de holgura (docs/memoria.md §1, §2, §5, §23 y §25). Sin interfaz.
-- Un tope que solo trabaja cuando el nodo recorre la holgura h. Con s = +1 | -1 (sentido del tope):
--   delta = s·d0 (avance libre hacia el tope), f = flexibilidad en el punto,
--   cierra si delta >= h > 0 o delta > h = 0;  R = (delta − h)/f, opuesta a s.
-- El modelo no se modifica: la fuerza unitaria y la comprobacion se resuelven sobre copias.
local S = require("core.solver")
local F = require("metodos.fuerzas")
local Pt = require("metodos.punto")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"

local Fb = F.base
local num, limpio = Fb.num, Fb.limpio
local add, H, Pf, Ec, Tab = Fb.add, Fb.H, Fb.Pf, Fb.Ec, Fb.Tab

local abs, max, floor, log10 = math.abs, math.max, math.floor, math.log10

local R = { id = "holgura", nombre = "Cierre de holgura" }
R.cortante = true

local CAMPO = { "ux", "uy" }
local KRES = { "kx", "ky" }
local ASENT = { "dx", "dy" }
local DESP = { "u", "v" }
local SENT = { { "a la derecha", "a la izquierda" }, { "hacia arriba", "hacia abajo" } }
local ITEMS = { { "A la derecha", "A la izquierda" }, { "Hacia arriba", "Hacia abajo" } }
local REAC = { "rx", "ry", "mz" }
local NOMR = { "Rx", "Ry", "M" }
local U0 = { D = 1000, uD = "mm" }
local CERO = 1e-12 -- desplazamiento (m) que se toma como nulo

---------------------------------------------------------------------- eleccion
-- traslaciones libres y sin resorte
local function puntos(modelo, res)
  local t = {}
  for _, p in ipairs(Pt.lista(modelo, res)) do
    local ap = modelo.nodos[p.nodo].apoyo
    if p.k < 3 and not (ap and (ap[KRES[p.k]] or 0) > 0) then t[#t + 1] = p end
  end
  return t
end

function R.aplica(modelo, res)
  if not res or not res.d then return false, "Primero hay que poder resolver la estructura." end
  for _, p in ipairs(puntos(modelo, res)) do
    if abs(p.valor) > CERO then return true end
  end
  return false, "Ningún nodo libre se desplaza: no hay holgura que cerrar."
end

-- la mitad del avance, redondeada a una cifra en la unidad que se muestra
local function h_auto(d0, D)
  local v = abs(d0) * D / 2
  if v <= CERO * D then return 0 end
  local p = 10 ^ floor(log10(v))
  return floor(v / p + 0.5) * p / D
end

-- Lo vigente segun op (lo que no sirve pasa a automatico, con aviso). h en m.
local function elegir(modelo, res, u, op)
  u = u or U0
  local X = { avisos = {}, pts = puntos(modelo, res) }
  local function aviso(s) X.avisos[#X.avisos + 1] = s end
  local function uno(id, n, nombre)
    local s = op and op[id]
    if not s or #s == 0 then return nil end
    if #s == 1 and s[1] >= 1 and s[1] <= n and s[1] % 1 == 0 then return s[1] end
    aviso(nombre .. ": la elección no sirve. Se usa la automática.")
  end
  X.ip = uno("punto", #X.pts, "Punto") or Pt.automatico(X.pts)
  local p = X.pts[X.ip]
  local dmax = 0
  for _, d in ipairs(res.d) do dmax = max(dmax, abs(d.ux), abs(d.uy)) end
  X.p, X.nodo, X.k = p, p.nodo, p.k
  X.d0 = abs(p.valor) > max(CERO, 1e-9 * dmax) and p.valor or 0
  local is = uno("sentido", 2, "Sentido") or (X.d0 < 0 and 2 or 1)
  X.is, X.s = is, is == 1 and 1 or -1
  local v = op and op.h
  if v and #v > 0 then
    local h = v[1]
    if #v == 1 and type(h) == "number" and h >= 0 and h < math.huge then
      X.h = h
    else
      aviso("h debe ser un número >= 0. Se usa la automática.")
    end
  end
  X.h = X.h or h_auto(X.d0, u.D)
  X.delta = X.s * X.d0
  local tol = 1e-9 * max(abs(X.delta), X.h)
  X.cierra = X.delta > 0 and X.delta >= X.h - tol
  X.limite = X.cierra and abs(X.delta - X.h) <= tol
  return X
end

function R.opciones(modelo, res, op, u)
  if not R.aplica(modelo, res) then return {} end
  u = u or U0
  local X = elegir(modelo, res, u, op)
  local items = {}
  for i, p in ipairs(X.pts) do items[i] = p.etq end
  return {
    { id = "punto", titulo = "Punto y dirección", items = items, n = 1, sel = { X.ip } },
    { id = "sentido", titulo = "Sentido del tope", items = { ITEMS[X.k][1], ITEMS[X.k][2] }, n = 1,
      sel = { X.is } },
    -- factor: la interfaz guarda op.h = número/factor (m), así no depende de las unidades
    { id = "h", titulo = "Holgura h", tipo = "num", valor = X.h * u.D, unidad = u.uD, min = 0, factor = u.D },
  }
end

---------------------------------------------------------------------- copias
local function copiar(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = copiar(x) end
  return t
end

-- sin cargas, temperatura ni asentamientos, con una fuerza 1 en el punto (sentido positivo)
local function modelo_unitario(modelo, nodo, k)
  local m = copiar(modelo)
  for i, n in ipairs(m.nodos) do
    n.carga = i == nodo and { fx = k == 1 and 1 or 0, fy = k == 2 and 1 or 0, mz = 0 } or nil
    if n.apoyo then n.apoyo.dx, n.apoyo.dy, n.apoyo.drz = nil, nil, nil end
  end
  for _, b in ipairs(m.barras) do b.cargas = {} end
  return m
end

-- con el tope como apoyo rigido asentado s·h
local function modelo_apoyado(modelo, nodo, k, desp)
  local m = copiar(modelo)
  local n = m.nodos[nodo]
  n.apoyo = n.apoyo or {}
  n.apoyo[CAMPO[k]] = true
  n.apoyo[ASENT[k]] = desp
  return m
end

local function calcular(modelo, res, u, op)
  local C = elegir(modelo, res, u, op)
  C.modelo, C.res, C.u = modelo, res, u
  return C
end

-- estado de la fuerza unitaria, flexibilidad, reaccion y superposicion
local function resolver_tope(C)
  if C.r1 then return C end
  C.r1 = assert(S.resolver(modelo_unitario(C.modelo, C.nodo, C.k)))
  C.f = C.r1.d[C.nodo][CAMPO[C.k]]
  C.R = (C.cierra and not C.limite) and (C.delta - C.h) / C.f or 0
  C.F = -C.s * C.R -- fuerza del tope sobre la estructura, con signo de eje
  return C
end

-- {nodo, k, a = sin tope, b = del tope, c = final}
local function reacciones(C)
  local t = {}
  for i, n in ipairs(C.modelo.nodos) do
    local ap = n.apoyo or {}
    for k = 1, 3 do
      local campo, kres = ({ "ux", "uy", "rz" })[k], ({ "kx", "ky", "kr" })[k]
      local tope = i == C.nodo and k == C.k
      if tope or ap[campo] or (ap[kres] or 0) > 0 then
        local a = C.res.reac[i] and C.res.reac[i][REAC[k]] or 0
        local b = C.F * (C.r1.reac[i] and C.r1.reac[i][REAC[k]] or 0)
        if tope then a, b = 0, C.F end
        t[#t + 1] = { nodo = i, k = k, a = a, b = b, c = a + b, tope = tope }
      end
    end
  end
  return t
end

local function es_cercha(b) return b.tipo == "cercha" or (b.rot_i and b.rot_j) end

-- M de extremo (marcos) y N en j (cerchas): {e, comp = 3|6|4, ext, a, b, c}
local function extremos(C)
  local M, N = {}, {}
  for e, b in ipairs(C.modelo.barras) do
    local function fila(t, comp, ext)
      local a, d = C.res.barras[e].fl[comp], C.F * C.r1.barras[e].fl[comp]
      t[#t + 1] = { e = e, comp = comp, ext = ext, a = a, b = d, c = a + d }
    end
    if es_cercha(b) then
      fila(N, 4)
    else
      fila(M, 3, "i")
      fila(M, 6, "j")
    end
  end
  return M, N
end

local function escala(...)
  local m = 0
  for _, l in ipairs({ ... }) do
    for _, x in ipairs(l) do m = max(m, abs(x.a), abs(x.b)) end
  end
  return max(m, 1e-9)
end

---------------------------------------------------------------------- texto
local function des(C, v) return num(v * C.u.D) .. " " .. C.u.uD end
local function fue(C, v) return num(v * C.u.F) .. " " .. C.u.uF end
local function nom_d(C) return DESP[C.k] .. C.nodo end

-- hay temperatura o asentamientos: la fraccion de carga los incluye
local function otras_acciones(modelo)
  for _, b in ipairs(modelo.barras) do
    for _, q in ipairs(b.cargas or {}) do
      if q.t == "T" then return true end
    end
  end
  for _, n in ipairs(modelo.nodos) do
    local ap = n.apoyo
    if ap and ((ap.ux and (ap.dx or 0) ~= 0) or (ap.uy and (ap.dy or 0) ~= 0)
        or (ap.rz and (ap.drz or 0) ~= 0)) then return true end
  end
  return false
end

local function cap_datos(C)
  local B = {}
  for _, s in ipairs(C.avisos) do add(B, "mal", s) end
  H(B, "Tope con holgura")
  Ec(B, "punto: " .. C.p.etq)
  Ec(B, "tope: " .. SENT[C.k][C.is])
  Ec(B, "holgura h = " .. des(C, C.h))
  Pf(B, "El tope no hace nada hasta que el nodo recorre h. Después lo sujeta.")
  Pf(B, "Va en un nodo: si hace falta otro punto, parta la barra.")
  Pf(B, "Se cambian en Opciones (o).")
  for _, b in ipairs(Rig.generar(C.modelo, C.res, C.u).caps[1].bloques()) do B[#B + 1] = b end
  return B
end

local function cap_etapa1(C)
  local B = {}
  H(B, "La estructura sin el tope")
  Pf(B, "Se resuelve con todas sus cargas, como si el tope no existiera.")
  Ec(B, "δ0 = " .. nom_d(C) .. " = " .. des(C, C.d0))
  Pf(B, C.d0 == 0 and "El punto no se mueve en esa dirección."
    or ("El nodo " .. C.nodo .. " se mueve " .. SENT[C.k][C.d0 > 0 and 1 or 2] .. "."))
  local filas = {}
  for i = 1, #C.res.d do
    local d = C.res.d[i]
    filas[i] = { tostring(i), num(limpio(d.ux, 1) * C.u.D), num(limpio(d.uy, 1) * C.u.D) }
  end
  Tab(B, { "Nodo", "u [" .. C.u.uD .. "]", "v [" .. C.u.uD .. "]" }, filas)
  return B
end

local function cap_cierra(C)
  local B = {}
  H(B, "Avance contra holgura")
  Ec(B, "avance hacia el tope = " .. des(C, C.delta))
  Ec(B, "h = " .. des(C, C.h))
  if C.cierra then
    if C.limite then
      add(B, "ok", "Cierra justo: llega al tope con toda la carga.")
    else
      add(B, "ok", "Sí cierra: el avance supera a h.")
    end
    Ec(B, "λ = h/δ0 = " .. num(C.h / C.delta))
    if C.h == 0 then
      Pf(B, "h = 0: el tope trabaja desde el inicio, como un apoyo rígido.")
    else
      Pf(B, "Toca el tope con la fracción λ de la carga. Hasta ahí no hay reacción.")
    end
  else
    add(B, "mal", "No cierra: el tope no llega a trabajar.")
    if C.d0 == 0 then
      Pf(B, "El punto no se mueve en esa dirección.")
    elseif C.delta < 0 then
      Pf(B, "El nodo se mueve " .. SENT[C.k][C.is == 1 and 2 or 1] .. " y el tope está "
        .. SENT[C.k][C.is] .. ": se aleja de él.")
    else
      Ec(B, "faltan h − δ = " .. des(C, C.h - C.delta))
      Ec(B, "λ = h/δ0 = " .. num(C.h / C.delta) .. " > 1")
      Pf(B, "Haría falta λ veces la carga para tocar el tope.")
    end
    H(B, "Resultado")
    Ec(B, "R = 0")
    Pf(B, "La respuesta final es la de la etapa 1.")
  end
  if otras_acciones(C.modelo) then
    Pf(B, "Hay temperatura o asentamientos: λ supone que todo, también ellos, crece en la misma proporción.")
  end
  return B
end

local function cap_flex(C)
  resolver_tope(C)
  local B, u = {}, C.u
  H(B, "Fuerza unitaria en el punto")
  Pf(B, "Sin cargas, temperatura ni asentamientos, se aplica 1 " .. u.uF .. " en " .. nom_d(C) .. ", "
    .. SENT[C.k][1] .. ".")
  Ec(B, "f = " .. num(C.f * u.D / u.F) .. " " .. u.uD .. "/" .. u.uF)
  Pf(B, "f: cuánto se mueve el punto por cada unidad de fuerza en él.")
  return B
end

local function cap_reaccion(C)
  resolver_tope(C)
  local B, u = {}, C.u
  H(B, "Compatibilidad")
  Pf(B, "El nodo queda en h: lo que avanzaría de más lo devuelve el tope.")
  Ec(B, "δ − f·R = h")
  Ec(B, "R = (δ − h)/f")
  Ec(B, "R = (" .. num(C.delta * u.D) .. " − " .. num(C.h * u.D) .. ")/" .. num(C.f * u.D / u.F))
  Ec(B, "R = " .. fue(C, C.R))
  if C.R == 0 then
    Pf(B, "Toca el tope sin apretarlo.")
  else
    Pf(B, "El tope empuja " .. SENT[C.k][C.is == 1 and 2 or 1] .. " sobre el nodo " .. C.nodo .. ".")
  end
  return B
end

local function cap_final(C)
  resolver_tope(C)
  local B, u = {}, C.u
  H(B, "Superposición")
  Ec(B, "final = sin tope + R·(unitario)")
  Pf(B, "El unitario va en sentido contrario al tope.")
  Ec(B, nom_d(C) .. " = " .. des(C, C.d0 + C.F * C.f))
  H(B, "Reacciones")
  local rs = reacciones(C)
  local M, N = extremos(C)
  local ef = escala(rs, N)
  local filas = {}
  for i, r in ipairs(rs) do
    filas[i] = { NOMR[r.k] .. r.nodo .. (r.tope and " (tope)" or ""), num(limpio(r.a, ef) * u.F),
      num(limpio(r.b, ef) * u.F), num(limpio(r.c, ef) * u.F) }
  end
  Tab(B, { "R", "sin tope", "tope", "final" }, filas)
  Pf(B, "Fuerzas en " .. u.uF .. ", momentos en " .. u.uM .. ".")
  if #M > 0 then
    H(B, "M de extremo [" .. u.uM .. "]")
    local em = escala(M)
    filas = {}
    for i, x in ipairs(M) do
      filas[i] = { x.e .. x.ext, num(limpio(x.a, em) * u.F), num(limpio(x.b, em) * u.F),
        num(limpio(x.c, em) * u.F) }
    end
    Tab(B, { "Barra", "sin tope", "tope", "final" }, filas)
    Pf(B, "Momento de la barra sobre el extremo: + antihorario.")
  end
  if #N > 0 then
    H(B, "Fuerza axial N [" .. u.uF .. "]")
    filas = {}
    for i, x in ipairs(N) do
      filas[i] = { tostring(x.e), num(limpio(x.a, ef) * u.F), num(limpio(x.b, ef) * u.F),
        num(limpio(x.c, ef) * u.F) }
    end
    Tab(B, { "Barra", "sin tope", "tope", "final" }, filas)
    Pf(B, "Positiva: tracción.")
  end
  return B
end

local function cap_comprob(C)
  resolver_tope(C)
  local B, u = {}, C.u
  Pf(B, "Se resuelve completa con un apoyo en " .. nom_d(C) .. " asentado h " .. SENT[C.k][C.is] .. ".")
  local w = assert(S.resolver(modelo_apoyado(C.modelo, C.nodo, C.k, C.s * C.h)))
  local rs = reacciones(C)
  local M, N = extremos(C)
  -- un momento nulo se mide contra las fuerzas por el largo de las barras, no contra cero
  local largo = 0
  for _, b in ipairs(C.res.barras) do largo = max(largo, b.L) end
  local ef = escala(rs, N)
  local em = max(escala(M), ef * largo)
  local bien = true
  local function comparar(a, b, esc)
    if abs(a - b) > 1e-6 * esc then bien = false end
  end
  local tope = 0
  for _, r in ipairs(rs) do
    local v = w.reac[r.nodo] and w.reac[r.nodo][REAC[r.k]] or 0
    comparar(r.c, v, ef)
    if r.tope then tope = v end
  end
  for _, x in ipairs(M) do comparar(x.c, w.barras[x.e].fl[x.comp], em) end
  for _, x in ipairs(N) do comparar(x.c, w.barras[x.e].fl[x.comp], ef) end
  local d, dw = C.d0 + C.F * C.f, w.d[C.nodo][CAMPO[C.k]]
  comparar(d, dw, max(abs(C.d0), C.h, 1e-9))
  Tab(B, { "Valor", "etapas", "completa" }, {
    { "R tope [" .. u.uF .. "]", num(limpio(C.F, ef) * u.F), num(limpio(tope, ef) * u.F) },
    { nom_d(C) .. " [" .. u.uD .. "]", num(d * u.D), num(dw * u.D) },
  })
  Pf(B, "También se comparan las demás reacciones y fuerzas de extremo.")
  add(B, bien and "ok" or "mal", bien and "Coincide con la solución completa."
    or "NO coincide con la solución completa.")
  return B
end

---------------------------------------------------------------------- API
function R.generar(modelo, res, u, op)
  local C = calcular(modelo, res, u, op) -- barato: no resuelve nada
  local caps = {}
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(C) end }
  end
  cap("Datos", cap_datos)
  cap("Etapa 1: sin contacto", cap_etapa1)
  cap("¿Cierra?", cap_cierra)
  local doc = { metodo = R.nombre, caps = caps }
  if C.cierra then
    cap("Flexibilidad", cap_flex)
    cap("Reacción", cap_reaccion)
    cap("Etapa final", cap_final)
    cap("Comprobación", cap_comprob)
    -- f·R = δ − h (boton CAS)
    doc.sistema = function()
      resolver_tope(C)
      return { A = { { C.f } }, b = { C.f * C.R }, x = { C.R }, etq = { "R" }, clase = { 1 },
        nombre = "f·R = δ − h", incognitas = "reacciones", vacio = "incógnitas" }
    end
  end
  return doc
end

R.base = { calcular = calcular, resolver_tope = resolver_tope, reacciones = reacciones, extremos = extremos }

return R
