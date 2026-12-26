-- ui/resultados.lua - Modo resultados: reacciones, diagramas N/V/M, deformada, valor al apuntar,
-- tabla, ecuaciones y leyenda. Se activa con "Resolver" (tecla r) y se re-resuelve solo tras
-- cada cambio del modelo (estructuras <= 20 nodos).
--
-- Contrato con la UI de modelado (herramientas.lua / dibujo.lua):
--   R.resolver(S, modelo) -> ok, msg    resuelve y ENTRA en modo resultados (si no lo estaba)
--   R.invalidar()          tras cualquier cambio del modelo: descarta caches y re-resuelve si hay modo
--   R.limpiar()            borra los resultados y vuelve a modo modelado
--   R.activo() -> bool     hay resultados vigentes en modo resultados
--   R.pintar(gc, V, m, PR) dibuja sobre el lienzo (PR = primitivas de ui.dibujo)
--   R.estado() -> texto    texto de la barra de estado (valor al apuntar o ayuda de la vista)
--   R.mouse(x, y) -> texto valor al apuntar sobre una barra/nodo (o nil); fija R.cur
--   R.modo = nil | "reac" | "N" | "V" | "M" | "def" | "tabla" | "ecs" | "mem"
--        nil = pestana Estructura; "mem" = pestana Memoria (la pinta ui.memoria); el resto, Diagramas
--   R.ultimo = ultima vista de diagrama (nunca "mem")
--   R.clasif_texto() -> texto corto de clasificacion (tambien en modo modelado)
-- Cache: las muestras de cada campo se guardan por resultado en COORDENADAS DE BARRA (x local,
-- valor); la camara solo interviene al pintar (sin crear tablas), asi paneo/zoom no recalculan.
local ED = require("ui.modelo_ed")
local CALC = require("core.calculo")
local V0 = require("ui.vista")
local D = require("ui.dialogo")
local E = require("core.esfuerzos")
local CAS = require("ui.cas")
local U = require("ui.unidades")
local PL = require("core.poly")

local R = {}

local floor, abs, sqrt, min, max, log10 = math.floor, math.abs, math.sqrt, math.min, math.max, math.log10
local format = string.format

R.res = nil
R.err = nil
R.mec = nil                         -- { clasif, inestable = true } tras fallar con MECANISMO
R.al_bloquear = nil                 -- callback: se pidio un diagrama de una estructura inestable
R.modo = nil
R.cur = nil
R.S = nil
R.kd = { N = 1, V = 1, M = 1 }     -- multiplicador de escala de cada diagrama
R.def_f = nil                       -- factor de deformada fijado por el usuario (nil = automatico)
R.def_real = false                  -- deformada real (factor 1)
R.eb = 1                            -- barra activa (ecuaciones y cursor por teclado)
R.scroll = 0
R.ultimo = "reac"
R.ver = 0                           -- sube con cada resolucion
R.on_modo = nil                     -- callback(antes, ahora) (lo fija herramientas.lua)
R.barra_sel = nil                   -- funcion() -> indice de barra seleccionada o nil
R.MAX_NODOS = 20

local cache = {}
local cl_ok, cl_val, cl_txt = false, nil, ""

local VISTAS = { "reac", "N", "V", "M", "def", "tabla", "ecs" }
local NOMBRE = { reac = "Reacciones", N = "Axial N", V = "Cortante V", M = "Momento M",
                 def = "Deformada", tabla = "Tabla", ecs = "Ecuaciones" }
local function unid(campo)
  if campo == "M" then return U.etiqueta("momento") end
  return U.etiqueta("fuerza")
end
local function conv(campo, v)
  if campo == "M" then return v * U.factor("momento") end
  return v * U.factor("fuerza")
end
local COL = {
  N = { 140, 50, 190 }, V = { 215, 30, 30 }, M = { 20, 70, 225 },
  def = { 0, 150, 60 }, reac = { 205, 0, 165 },
}
local TINTE = { N = { 214, 184, 232 }, V = { 244, 176, 176 }, M = { 172, 194, 248 } }

-- ------------------------------------------------------------------ numeros
-- Cifras significativas sin notacion cientifica; |v| < 1e-6 se muestra 0 (ver ui.unidades).
local num = U.num
R.num = num

local function exp_txt(v)
  if abs(v) < 1e-300 then return "0" end
  return format("%.1e", v)
end

-- escalon "agradable" 1-2-5 mas cercano / siguiente / anterior
local function nice(v)
  if v <= 0 then return 1 end
  local e = floor(log10(v))
  local m = v / 10 ^ e
  local n
  if m < 1.5 then n = 1 elseif m < 3.5 then n = 2 elseif m < 7.5 then n = 5 else n = 10 end
  return n * 10 ^ e
end
local function nice_up(v)
  local e = floor(log10(v) + 1e-9)
  local m = v / 10 ^ e
  local n
  if m < 1.5 then n = 2 elseif m < 3.5 then n = 5 else n = 10 end
  return n * 10 ^ e
end
local function nice_down(v)
  local e = floor(log10(v) + 1e-9)
  local m = v / 10 ^ e
  local n
  if m > 6 then n = 5 elseif m > 3 then n = 2 elseif m > 1.5 then n = 1 else n = 0.5 end
  return n * 10 ^ e
end

-- factor y etiqueta de desplazamiento y giro; con EI relativo los valores son ×1/EI
function R.unid_desp()
  if R.res and R.res.rel then return U.rel("desp"), "/EI", U.rel("giro"), "/EI" end
  return U.factor("desp"), U.etiqueta("desp"), U.factor("giro"), U.etiqueta("giro")
end

-- ----------------------------------------------------------- clasificacion
local function solver()
  if R.S then return R.S end
  local ok, S = pcall(require, "core.solver")
  if ok and type(S) == "table" then R.S = S end
  return R.S
end

function R.clasif()
  if cl_ok then return cl_val end
  cl_ok = true
  cl_val, cl_txt = nil, ""
  local m = ED.m
  if #m.nodos == 0 or #m.barras == 0 then
    R.cl_ver = (R.cl_ver or 0) + 1
    return nil
  end
  if #m.nodos > R.MAX_NODOS then
    cl_txt = "Mas de " .. R.MAX_NODOS .. " nodos"
    R.cl_ver = (R.cl_ver or 0) + 1
    return nil
  end
  local S = solver()
  local mc = ED.calculo(m)
  if mc.error then
    cl_txt = "Revise EI relativo"
  elseif S then
    local ok, cl = pcall(S.clasificar, mc)
    if ok and type(cl) == "table" then
      cl_val = cl
      if cl.tipo == "isostatica" then cl_txt = "Isostatica"
      elseif cl.tipo == "hiperestatica" then cl_txt = "Hiperestatica g=" .. (cl.grado or 0)
      else
        local msg = cl.msg or "estructura inestable"
        if msg:sub(1, 9) == "Inestable" then cl_txt = msg else cl_txt = "Inestable: " .. msg end
      end
    end
  end
  R.cl_ver = (R.cl_ver or 0) + 1
  return cl_val
end
R.cl_ver = 0

function R.clasif_texto()
  R.clasif()
  return cl_txt
end

-- ---------------------------------------------------------------- errores
local function traducir(err)
  if type(err) ~= "table" then return tostring(err or "No se pudo resolver") end
  local c, msg = err.cod, err.msg or "No se pudo resolver"
  if c == "SIN_NODOS" then return "No hay nodos: crea una barra con la herramienta Barra (B)" end
  if c == "SIN_APOYOS" then return "Falta un apoyo: la estructura es inestable. Usa Apoyo (A) sobre un nodo" end
  if c == "LONG_CERO" then return msg .. ": mueve o borra uno de sus nodos" end
  if c == "NODO_SUELTO" then return msg .. ": conectalo con una barra o borralo" end
  if c == "MECANISMO" then return msg .. ". Agrega apoyos o barras" end
  if c == "SINGULAR" then return msg .. ". Revisa apoyos y rotulas" end
  if c == "DATO" then return msg .. ". Corrigelo con ENTER sobre la barra" end
  return msg
end

-- -------------------------------------------------------------------- modo
local function limpiar_caches()
  cache = {}
  R.cur = nil
  R.tab_rows = nil
  R.ecs = nil
end

local function set_modo(m)
  local antes = R.modo
  if m ~= antes then
    R.scroll = 0
    R.cur = nil
  end
  R.modo = m
  if m and m ~= "mem" then R.ultimo = m end
  if R.on_modo and antes ~= m and (antes == nil or m == nil) then R.on_modo(antes, m) end
end

local function mensaje_ok(res)
  local cl = R.clasif_texto()
  local t = "Resuelto"
  if cl ~= "" then t = t .. ": " .. cl end
  local eq = res.equilibrio
  if eq and eq.rel and eq.rel > 1e-6 then
    t = t .. " (aviso: residuo de equilibrio " .. exp_txt(eq.rel) .. ")"
  end
  return t
end

local punto_barra, punto_nodo

local function resolver_interno(S, modelo)
  R.S = S or R.S
  R.mec = nil
  local s = R.S or solver()
  if not s then
    limpiar_caches()
    R.res, R.err = nil, "Solver no disponible"
    return false, R.err
  end
  local c = R.cur
  local cb, cx, cn, cs
  if c then cb, cx, cn, cs = c.e, c.x, c.nodo, c.src end
  local mc = ED.calculo(modelo)
  local ok, res, err = pcall(s.resolver, mc)
  limpiar_caches()
  R.ver = R.ver + 1
  if not ok then
    R.res, R.err = nil, "Error interno al resolver: " .. tostring(res)
    return false, R.err
  end
  if not res then
    R.res, R.err = nil, CALC.nombrar(traducir(err), mc)
    if type(err) == "table" and err.cod == "MECANISMO" then
      local okc, cl = pcall(s.clasificar, mc)
      R.mec = { clasif = okc and cl or nil, inestable = true }
    end
    return false, R.err
  end
  res.rel = mc.rel
  res.timo, res.sin_V = mc.hay_V, mc.sin_V and true or nil
  res = CALC.vista(res, mc)      -- sin bielas; res.full = completo (lo usa la Memoria)
  R.res, R.err = res, nil
  if R.eb > #modelo.barras then R.eb = max(1, #modelo.barras) end
  -- conserva el punto apuntado si sigue existiendo
  if cb and res.barras[cb] then punto_barra(cb, cx, cs)
  elseif cn and res.d[cn] then punto_nodo(cn, cs) end
  return true, mensaje_ok(res)
end

-- Resuelve y entra en modo resultados. En caso de error y sin modo previo, NO entra.
function R.resolver(S, modelo)
  local ok, msg = resolver_interno(S, modelo)
  if ok then
    if not R.modo then
      set_modo(R.ultimo or "reac")
      if R.barra_sel then
        local e = R.barra_sel()
        if e and modelo.barras[e] then R.eb = e end
      end
    end
  end
  return ok, msg
end

function R.invalidar()
  cl_ok = false
  R.tab_rows, R.ecs = nil, nil
  R.mec = nil
  if R.modo then
    local m = ED.m
    if #m.nodos > R.MAX_NODOS then
      limpiar_caches()
      R.res, R.err = nil, "Mas de " .. R.MAX_NODOS .. " nodos: pulsa R para recalcular"
    elseif #m.nodos == 0 or #m.barras == 0 then
      limpiar_caches()
      R.res, R.err = nil, "No hay barras: crea una con la herramienta Barra (B)"
    else
      resolver_interno(R.S, m)
    end
  else
    cache = {}
    R.res = nil
    R.cur = nil
  end
end

function R.limpiar()
  R.res, R.err, R.mec = nil, nil, nil
  limpiar_caches()
  set_modo(nil)
end

-- Unica entrada sin resultados: la Memoria de una estructura inestable (tras R.resolver fallido)
function R.entrar_mem()
  if R.mec and not R.modo then set_modo("mem") end
end

function R.activo()
  return R.modo ~= nil and R.res ~= nil
end

function R.pantalla_completa()
  return R.modo == "tabla" or R.modo == "ecs" or (R.modo == "mem" and (R.res or R.mec) ~= nil)
end

function R.set_vista(v)
  if not R.modo then return end
  -- desde la Memoria de una inestable no se entra a los diagramas
  if R.modo == "mem" and R.mec and v ~= "mem" then
    if R.al_bloquear then R.al_bloquear() end
    return
  end
  if v == "ecs" and R.barra_sel then
    local e = R.barra_sel()
    if e and ED.m.barras[e] then R.eb = e end
  end
  if v ~= R.modo then
    local antes = R.modo
    R.scroll = 0
    R.cur = nil
    R.modo = v
    if v ~= "mem" then R.ultimo = v end
    R.ecs = nil
    -- entrar o salir de Memoria cambia la barra de herramientas
    if R.on_modo and (antes == "mem" or v == "mem") then R.on_modo(antes, v) end
  end
end

-- Deformada real (factor 1) o ampliada (factor automatico, ajustable con +/-)
function R.fijar_def(real)
  R.def_real = real and true or false
  if not R.def_real then R.def_f = nil end
end

function R.toggle_def()
  R.fijar_def(not R.def_real)
end

-- Tras cambiar el sistema de unidades: todo texto en cache se rehace
function R.unidades_cambiaron()
  cache = {}
  R.tab_rows, R.ecs = nil, nil
  R.ver = R.ver + 1
  local c = R.cur
  if c and R.res then
    if c.e then punto_barra(c.e, c.x, c.src, c.bus)
    elseif c.nodo then punto_nodo(c.nodo, c.src) end
  end
end

-- barra activa: la del cursor o las ecuaciones; si no, la seleccionada al modelar
function R.barra_activa()
  local c = R.cur
  local e = (c and c.e) or (R.modo ~= "ecs" and R.barra_sel and R.barra_sel()) or R.eb
  if not (R.res and R.res.barras[e]) then e = 1 end
  return e
end

-- "Buscar x": abre la vista de la magnitud y deja el cursor en el resultado elegido
function R.ir_a(campo, it, valor, tol)
  if not (R.res and R.res.barras[it.e]) then return end
  R.set_vista((campo == "th" or campo == "y") and "def" or campo)
  local x = it.x or (it.x0 + it.x1) / 2
  punto_barra(it.e, x, "tecla", { campo = campo, valor = valor, tol = tol, tipo = it.tipo,
    lado = it.lado, x0 = it.x0, x1 = it.x1, de = it.de, a = it.a })
end

function R.siguiente(dir)
  local k = 1
  for i = 1, #VISTAS do if VISTAS[i] == R.modo then k = i end end
  k = (k - 1 + (dir or 1)) % #VISTAS + 1
  R.set_vista(VISTAS[k])
end

-- --------------------------------------------------------------- geometria
local function barra_cerca(px, py, tol)
  local res = R.res
  if not res then return nil end
  local S = V0.s
  local best, bd, bx = nil, tol, 0
  for e = 1, #res.barras do
    local rb = res.barras[e]
    local x1, y1 = V0.a_pantalla(rb.xi, rb.yi)
    local dx, dy = rb.c * S * rb.L, -rb.s * S * rb.L
    local l2 = dx * dx + dy * dy
    if l2 > 0 then
      local t = ((px - x1) * dx + (py - y1) * dy) / l2
      if t < 0 then t = 0 elseif t > 1 then t = 1 end
      local qx, qy = x1 + t * dx, y1 + t * dy
      local d = sqrt((px - qx) ^ 2 + (py - qy) ^ 2)
      if d <= bd then best, bd, bx = e, d, t * rb.L end
    end
  end
  return best, bx
end

local function nodo_cerca(px, py, tol)
  local m = ED.m
  local best, bd = nil, tol * tol
  for i = 1, #m.nodos do
    local sx, sy = V0.a_pantalla(m.nodos[i].x, m.nodos[i].y)
    local d = (sx - px) ^ 2 + (sy - py) ^ 2
    if d <= bd then best, bd = i, d end
  end
  return best
end

-- ------------------------------------------------------------ valor puntual
-- bus: punto elegido en "Buscar x" { campo, valor (interno), tol, tipo, lado, x0, x1, de, a }
function punto_barra(e, x, src, bus)
  local res = R.res
  local rb = res and res.barras[e]
  if not rb then return nil end
  if x < 0 then x = 0 elseif x > rb.L then x = rb.L end
  local N, Vv, M, th, v, u = E.eval(res, e, x)
  if bus and bus.lado == "izq" then
    for _, t in ipairs(rb.tramos) do
      if abs(t.x1 - x) <= 1e-7 * rb.L then
        N, Vv, M = PL.eval(t.N, x), PL.eval(t.V, x), PL.eval(t.M, x)
        th, v, u = PL.eval(t.th, x), PL.eval(t.y, x), PL.eval(t.u, x)
        break
      end
    end
  end
  if bus then
    -- el campo buscado muestra exactamente el valor (en un salto, el punto del tramo vertical)
    local val = { N = N, V = Vv, M = M, th = th, y = v }
    if bus.tipo == "salto" or abs(val[bus.campo] - bus.valor) <= bus.tol then val[bus.campo] = bus.valor end
    N, Vv, M, th, v = val.N, val.V, val.M, val.th, val.y
  end
  local ux = rb.c * u - rb.s * v
  local uy = rb.s * u + rb.c * v
  local d = sqrt(ux * ux + uy * uy)
  local c = R.cur
  if not c then c = {}; R.cur = c end
  c.e, c.nodo, c.x, c.src, c.bus = e, nil, x, src, bus
  c.N, c.V, c.M, c.th, c.v, c.u, c.ux, c.uy = N, Vv, M, th, v, u, ux, uy
  local uL = U.etiqueta("long")
  local kF, kM = U.factor("fuerza"), U.factor("momento")
  local uF, uM = U.etiqueta("fuerza"), U.etiqueta("momento")
  local kD, uD = R.unid_desp()
  local sN, sV, sM = num(N * kF), num(Vv * kF), num(M * kM)
  local sd = num(d * kD)
  local extra
  if bus then
    local nom, k, un = bus.campo, kF, uF
    if nom == "M" then k, un = kM, uM
    elseif nom == "th" then nom, k, un = "θ", res.rel and U.rel("giro") or U.factor("giro"), res.rel and "×1/EI" or U.etiqueta("giro")
    elseif nom == "y" then k, un = res.rel and U.rel("desp") or U.factor("desp"), res.rel and "×1/EI" or U.etiqueta("desp") end
    local sb = num(bus.valor * k, 6)
    if bus.tipo == "salto" then
      local s = num(bus.de * k) .. " a " .. num(bus.a * k)
      extra = "Salto de " .. nom .. ": de " .. s .. " " .. un
      local par = num(bus.de * k) .. "/" .. num(bus.a * k)
      if nom == "N" then sN = par elseif nom == "V" then sV = par else sM = par end
    elseif bus.tipo == "intervalo" then
      extra = nom .. "=" .. sb .. " " .. un .. " de x=" .. U.len(bus.x0) .. " a " .. U.len(bus.x1)
    else
      extra = nom .. (bus.campo == "y" and " local" or "") .. "=" .. sb .. " " .. un
        .. (bus.lado and (" (lado " .. bus.lado .. ".)") or ("  x/L=" .. num(x / rb.L, 3)))
    end
  end
  c.l1 = "Barra " .. e .. "  x=" .. U.len(x, 3) .. " " .. uL
  c.l2 = "N=" .. sN .. "  V=" .. sV .. " " .. uF
  c.l3 = "M=" .. sM .. " " .. uM
  c.l4 = "δ=" .. sd .. " " .. uD .. " (" .. num(ux * kD) .. "; " .. num(uy * kD) .. ")"
  c.l5 = extra
  c.txt = "B" .. e .. " x=" .. U.len(x, 3) .. " " .. uL .. " | " .. (extra and (extra .. " | ") or "") .. "N=" .. sN .. " V=" .. sV .. " " .. uF .. " M=" .. sM
    .. " " .. uM .. " | δ=" .. sd .. " " .. uD
  R.eb = e
  return c.txt
end

function punto_nodo(i, src)
  local res = R.res
  local d = res and res.d[i]
  if not d then return nil end
  local c = R.cur
  if not c then c = {}; R.cur = c end
  c.e, c.x, c.nodo, c.src = nil, nil, i, src
  local kF, kM = U.factor("fuerza"), U.factor("momento")
  local uF, uM = U.etiqueta("fuerza"), U.etiqueta("momento")
  local kD, uD, kG, uG = R.unid_desp()
  c.l1 = "Nodo " .. i
  c.l2 = "ux=" .. num(d.ux * kD) .. "  uy=" .. num(d.uy * kD) .. " " .. uD
  c.l3 = d.rz and ("rz=" .. num(d.rz * kG) .. " " .. uG) or "rz: nudo articulado"
  local rc = res.reac[i]
  if rc then
    c.l4 = "Rx=" .. num(rc.rx * kF) .. " Ry=" .. num(rc.ry * kF) .. " " .. uF
    c.l5 = (rc.mz and abs(rc.mz) > 1e-6) and ("Mz=" .. num(rc.mz * kM) .. " " .. uM) or nil
    if rc.R then c.l5 = "R=" .. num(rc.R * kF) .. " " .. uF .. " (plano " .. num(rc.ang) .. "°)" end
  else
    c.l4, c.l5 = nil, nil
  end
  c.txt = "Nodo " .. i .. " | ux=" .. num(d.ux * kD) .. " uy=" .. num(d.uy * kD) .. " " .. uD
    .. (d.rz and (" rz=" .. num(d.rz * kG) .. " " .. uG) or "")
    .. (rc and rc.R and (" | R=" .. num(rc.R * kF)) or "")
    .. (rc and (" | Rx=" .. num(rc.rx * kF) .. " Ry=" .. num(rc.ry * kF) .. " " .. uF) or "")
  return c.txt
end

-- Valor al apuntar (sin clic): R.cur sigue al raton sobre barras y nodos
function R.mouse(x, y)
  if not (R.modo and R.res) then return nil end
  if R.pantalla_completa() then return nil end
  local R0 = V0.rect
  if not (x >= R0.x and x < R0.x + R0.w and y >= R0.y and y < R0.y + R0.h) then
    if R.cur and R.cur.src == "mouse" then R.cur = nil end
    return nil
  end
  local i = nodo_cerca(x, y, 7)
  if i then return punto_nodo(i, "mouse") end
  local e, bx = barra_cerca(x, y, 8)
  if e then return punto_barra(e, bx, "mouse") end
  if R.cur and R.cur.src == "mouse" then R.cur = nil end
  return nil
end

-- Clic (valor "al tocar"): el punto queda fijo hasta moverse a otra barra o ESC
function R.clic(x, y)
  if not (R.modo and R.res) or R.pantalla_completa() then return end
  local i = nodo_cerca(x, y, 7)
  if i then punto_nodo(i, "clic"); return end
  local e, bx = barra_cerca(x, y, 8)
  if e then punto_barra(e, bx, "clic") end
end

-- Flechas en vistas con lienzo: izquierda/derecha avanzan por la barra, arriba/abajo cambian de barra
local function mover_cursor(k)
  local res = R.res
  local nb = #res.barras
  local c = R.cur
  if not (c and c.e) then
    local e = R.eb
    if R.barra_sel then
      local s = R.barra_sel()
      if s and res.barras[s] then e = s end
    end
    if not res.barras[e] then e = 1 end
    punto_barra(e, res.barras[e].L / 2, "tecla")
    return
  end
  local e, x = c.e, c.x
  local L = res.barras[e].L
  if k == "left" or k == "right" then
    x = x + ((k == "right") and 1 or -1) * L / 20
    if x < -1e-9 then
      if e > 1 then e = e - 1; x = res.barras[e].L else x = 0 end
    elseif x > L + 1e-9 then
      if e < nb then e = e + 1; x = 0 else x = L end
    end
  else
    local f = x / L
    e = e + ((k == "down") and 1 or -1)
    if e < 1 then e = nb elseif e > nb then e = 1 end
    x = f * res.barras[e].L
  end
  punto_barra(e, x, "tecla")
end

-- ------------------------------------------------------------ cache: diagramas
-- Por campo (N, V, M): muestras por barra en coordenadas de barra, maximo global, 1/maxabs (inv) y la lista
-- plana de candidatos a etiqueta ya ORDENADA (maximo y minimo globales primero, luego prioridad 1 =
-- maximo |val| de cada barra, luego prioridad 2 = demas extremos; dentro de cada grupo |val| descendente).
-- La altura en pantalla (px por unidad) depende de la camara y se calcula al pintar (kpx_de).
local PRIO_MIN = 0.02            -- se descartan etiquetas con |val| < 2 % del maximo
local MAX_ETQ = 12               -- tope de etiquetas de diagrama
local L_CORTA = 40               -- barras de menos de 40 px solo llevan su etiqueta principal

local function cmp_cand(a, b)
  if a.g ~= b.g then return a.g end
  if a.prio ~= b.prio then return a.prio < b.prio end
  local va, vb = abs(a.val), abs(b.val)
  if va ~= vb then return va > vb end
  if a.e ~= b.e then return a.e < b.e end
  return a.x < b.x
end

local function cache_diag(campo)
  local c = cache[campo]
  if c then return c end
  local res, m = R.res, ED.calculo(ED.m)
  c = { campo = campo, bars = {}, maxabs = 0, inv = 0, cand = {}, ncand = 0, Lmin = 1e30, Lmax = 0,
        trivial = false, solo_cercha = true, ntruss = 0 }
  local nb = #res.barras
  for e = 1, nb do
    local mu = E.muestras(res, e, campo, 41)
    local n = #mu / 2
    local b = { n = n, xs = {}, vs = {}, ceros = {}, flat = false }
    for i = 1, n do
      local v = mu[2 * i]
      b.xs[i], b.vs[i] = mu[2 * i - 1], v
      if abs(v) > c.maxabs then c.maxabs = abs(v) end
    end
    -- el maximo exacto (puntos criticos) puede quedar entre muestras
    b.ex = E.extremos(res, e, campo)
    for i = 1, #b.ex do
      if abs(b.ex[i].val) > c.maxabs then c.maxabs = abs(b.ex[i].val) end
    end
    local L = res.barras[e].L
    if L < c.Lmin then c.Lmin = L end
    if L > c.Lmax then c.Lmax = L end
    local mb = m.barras[e]
    if not (mb and mb.tipo == "cercha") then c.solo_cercha = false end
    c.bars[e] = b
  end
  if c.Lmin > 1e29 then c.Lmin = 1 end
  if campo ~= "N" then
    -- cercha: M y V son (casi) cero frente a N·L -> se avisa en vez de dibujar ruido
    local cn = cache_diag("N")
    c.trivial = c.maxabs <= 1e-6 * cn.maxabs * c.Lmax
  end
  local cand, nc = c.cand, 0
  if c.maxabs > 1e-9 and not c.trivial then
    c.inv = 1 / c.maxabs
    local tiny = PRIO_MIN * c.maxabs
    for e = 1, nb do
      local b = c.bars[e]
      local L = res.barras[e].L
      local vmin, vmax = 1e300, -1e300
      for i = 1, b.n do
        if b.vs[i] < vmin then vmin = b.vs[i] end
        if b.vs[i] > vmax then vmax = b.vs[i] end
      end
      local mb = m.barras[e]
      if vmax - vmin <= 1e-9 * c.maxabs then
        -- campo constante (N en una cercha): sin diagrama en la vista N; barra coloreada y un valor
        if campo == "N" and mb and mb.tipo == "cercha" then
          b.flat = true
          b.val = vmax
          b.cero = abs(vmax) < 1e-6 * c.maxabs
          b.txt = b.cero and "0" or num(conv(campo, vmax))
          c.ntruss = c.ntruss + 1
        elseif abs(vmax) > tiny then
          nc = nc + 1
          cand[nc] = { e = e, x = L / 2, val = vmax, txt = num(conv(campo, vmax)), prio = 1, g = false }
        end
      else
        -- extremos de la barra: el de mayor |val| es prioridad 1; los demas, prioridad 2
        local ex = b.ex
        local mejor, bv = nil, -1
        for i = 1, #ex do
          if abs(ex[i].val) > bv then mejor, bv = i, abs(ex[i].val) end
        end
        for i = 1, #ex do
          if abs(ex[i].val) >= tiny then
            nc = nc + 1
            cand[nc] = { e = e, x = ex[i].x, val = ex[i].val, txt = num(conv(campo, ex[i].val)),
                         prio = (i == mejor) and 1 or 2, g = false }
          end
        end
      end
      if campo == "V" or campo == "M" then
        local z = E.ceros(res, e, campo)
        for i = 1, #z do
          if z[i] > 1e-6 * L and z[i] < L * (1 - 1e-6) then b.ceros[#b.ceros + 1] = z[i] end
        end
      end
    end
    -- maximo y minimo globales: primero en la lista
    local imax, imin
    for q = 1, nc do
      if not imax or cand[q].val > cand[imax].val then imax = q end
      if not imin or cand[q].val < cand[imin].val then imin = q end
    end
    if imax and cand[imax].val > 0 then cand[imax].g = true end
    if imin and cand[imin].val < 0 then cand[imin].g = true end
    table.sort(cand, cmp_cand)
  end
  c.ncand = nc
  cache[campo] = c
  return c
end

-- Altura maxima del diagrama en pantalla: 30 % de la barra mas corta (en px), entre 6 px y el 12 % del
-- lado menor del lienzo
local function hmax_px(c)
  local R0 = V0.rect
  local h = 0.30 * c.Lmin * V0.s
  local tope = 0.12 * min(R0.w, R0.h)
  if h > tope then h = tope end
  if h < 6 then h = 6 end
  return h
end
-- px por unidad del campo (sin el multiplicador de escala del usuario)
local function kpx_de(c)
  if c.inv == 0 then return 0 end
  return hmax_px(c) * c.inv
end

-- Para las pruebas: altura maxima (px) del diagrama del campo y longitud en px de la barra mas corta
function R.hmax_px(campo)
  if not R.res then return nil end
  local c = cache_diag(campo)
  return hmax_px(c), c.Lmin * V0.s
end

-- ------------------------------------------------------------ cache: deformada
local function cache_def()
  local c = cache.def
  if c then return c end
  local res = R.res
  local nb = #res.barras
  c = { bars = {}, dmax = 0, dmax_e = 1, dmax_x = 0 }
  for e = 1, nb do
    local rb = res.barras[e]
    local n = 40
    local b = { n = n + 1, xs = {}, us = {}, vs = {} }
    for i = 0, n do
      local x = rb.L * i / n
      local _, _, _, _, v, u = E.eval(res, e, x)
      b.xs[i + 1], b.us[i + 1], b.vs[i + 1] = x, u, v
      local ux, uy = rb.c * u - rb.s * v, rb.s * u + rb.c * v
      local d = sqrt(ux * ux + uy * uy)
      if d > c.dmax then c.dmax, c.dmax_e, c.dmax_x = d, e, x end
    end
    -- puntos criticos exactos de la flecha transversal
    local ex = E.extremos(res, e, "v")
    for i = 1, #ex do
      local _, _, _, _, v, u = E.eval(res, e, ex[i].x)
      local ux, uy = rb.c * u - rb.s * v, rb.s * u + rb.c * v
      local d = sqrt(ux * ux + uy * uy)
      if d > c.dmax + 1e-15 then c.dmax, c.dmax_e, c.dmax_x = d, e, ex[i].x end
    end
    c.bars[e] = b
  end
  -- factor automatico: desplazamiento maximo ~12% del lado menor del lienzo con la camara actual
  local R0 = V0.rect
  if c.dmax > 1e-12 then
    c.f_auto = nice(0.12 * min(R0.w, R0.h) / (c.dmax * V0.s))
  else
    c.f_auto = 1
  end
  cache.def = c
  return c
end

local function factor_def()
  if R.def_real and not (R.res and R.res.rel) then return 1 end
  if R.def_f then return R.def_f end
  return cache_def().f_auto
end

-- ---------------------------------------------------------- cache: reacciones
local function cache_reac()
  local c = cache.reac
  if c then return c end
  local res, m = R.res, ED.m
  c = { items = {} }
  local mx = 0
  for i = 1, #m.nodos do
    local rc = res.reac[i]
    if rc then
      if abs(rc.rx) > mx then mx = abs(rc.rx) end
      if abs(rc.ry) > mx then mx = abs(rc.ry) end
      if rc.mz and abs(rc.mz) > mx then mx = abs(rc.mz) end
    end
  end
  local tol = 1e-6 * max(mx, 1e-9) + 1e-9
  for i = 1, #m.nodos do
    local rc = res.reac[i]
    if rc then
      local it = { i = i, vx = 0, vy = 0 }
      if abs(rc.rx) > tol then it.rx = rc.rx; it.trx = "Rx=" .. num(rc.rx * U.factor("fuerza")) .. " " .. U.etiqueta("fuerza") end
      if abs(rc.ry) > tol then it.ry = rc.ry; it.try = "Ry=" .. num(rc.ry * U.factor("fuerza")) .. " " .. U.etiqueta("fuerza") end
      if rc.mz and abs(rc.mz) > tol then it.mz = rc.mz; it.tmz = "Mz=" .. num(rc.mz * U.factor("momento")) .. " " .. U.etiqueta("momento") end
      -- direccion media (mundo) hacia las barras vecinas, para desplazar las flechas al lado libre
      for e = 1, #m.barras do
        local b = m.barras[e]
        local j
        if b.ni == i then j = b.nj elseif b.nj == i then j = b.ni end
        if j then
          local dx, dy = m.nodos[j].x - m.nodos[i].x, m.nodos[j].y - m.nodos[i].y
          local l = sqrt(dx * dx + dy * dy)
          if l > 0 then it.vx = it.vx + dx / l; it.vy = it.vy + dy / l end
        end
      end
      if rc.R and (it.rx or it.ry) then
        -- rodillo inclinado: una sola flecha R con sus componentes escritas
        it.rx, it.ry = nil, nil
        local s = (rc.R < 0) and -1 or 1
        it.ux, it.uy = s * rc.nx, -s * rc.ny                    -- en pantalla
        local kF, uF = U.factor("fuerza"), U.etiqueta("fuerza")
        it.tr = "R=" .. num(rc.R * kF) .. " " .. uF
        it.trc = "Rx=" .. num(rc.rx * kF) .. " Ry=" .. num(rc.ry * kF)
      end
      if it.rx or it.ry or it.mz or it.tr then c.items[#c.items + 1] = it end
    end
  end
  cache.reac = c
  return c
end

-- --------------------------------------------------------------- primitivas
local PRm = nil          -- primitivas de dibujo (se reciben en R.pintar)
local LB, nlb = {}, 0    -- rectangulos de etiquetas ya colocadas (anti-solape)

local function libre(x0, y0, x1, y1)
  for i = 1, nlb, 4 do
    if x0 < LB[i + 2] and x1 > LB[i] and y0 < LB[i + 3] and y1 > LB[i + 1] then return false end
  end
  -- etiquetas del modelo (cargas, numeros de nodo) ya colocadas por ui.dibujo
  if PRm and PRm.ocupado and not PRm.ocupado(x0, y0, x1, y1) then return false end
  return true
end

-- Rectangulos de las etiquetas de valores colocadas en este cuadro (para las pruebas: R.etiquetas())
local EQ, EQT, neq = {}, {}, 0
function R.etiquetas()
  local t = {}
  for i = 1, neq do
    t[i] = { x0 = EQ[4 * i - 3], y0 = EQ[4 * i - 2], x1 = EQ[4 * i - 1], y1 = EQ[4 * i], txt = EQT[i] }
  end
  return t
end
-- cajas de nodo reservadas (+-5 px) en el ultimo cuadro
function R.caja_nodo() return 5 end

-- Etiqueta de 7 pt junto a (cx,cy), preferentemente desplazada en la direccion (ux,uy); si choca con
-- otra ya colocada prueba el lado opuesto, los laterales y distancias mayores. Fondo blanco.
local ORDEN_ALT = { 0, 2, 3, 1 }   -- principal, laterales, opuesto
local LT, LX, LY = {}, {}, {}      -- textos y anclas ya colocados (evita duplicados en nodos compartidos)
local nlt = 0
local function etiqueta(gc, s, cx, cy, ux, uy, col)
  local PR = PRm
  PR.fuente(gc, "r", 7)
  local w = gc:getStringWidth(s)
  local R0 = V0.rect
  for i = 1, nlt do
    if LT[i] == s and abs(LX[i] - cx) < 6 and abs(LY[i] - cy) < 6 then return true end
  end
  for intento = 0, 7 do
    local k = ORDEN_ALT[intento % 4 + 1]
    local dx, dy
    if k == 0 then dx, dy = ux, uy elseif k == 1 then dx, dy = -ux, -uy
    elseif k == 2 then dx, dy = -uy, ux else dx, dy = uy, -ux end
    local off = (abs(dx) * (w / 2 + 4) + abs(dy) * 8) * (intento < 4 and 1 or 1.8)
    local bx = floor(cx + dx * off - w / 2 + 0.5)
    local by = floor(cy + dy * off - 5 + 0.5)
    if bx < R0.x + 2 then bx = R0.x + 2 elseif bx + w > R0.x + R0.w - 2 then bx = R0.x + R0.w - 2 - w end
    if by < R0.y + 1 then by = R0.y + 1 elseif by + 10 > R0.y + R0.h - 1 then by = R0.y + R0.h - 11 end
    if libre(bx - 1, by, bx + w + 1, by + 10) then
      LB[nlb + 1], LB[nlb + 2], LB[nlb + 3], LB[nlb + 4] = bx - 1, by, bx + w + 1, by + 10
      nlb = nlb + 4
      nlt = nlt + 1
      LT[nlt], LX[nlt], LY[nlt] = s, cx, cy
      neq = neq + 1
      EQ[4 * neq - 3], EQ[4 * neq - 2], EQ[4 * neq - 1], EQ[4 * neq], EQT[neq] = bx - 1, by, bx + w + 1, by + 10, s
      PR.setc(gc, PR.C.fondo)
      gc:fillRect(bx - 1, by, w + 2, 10)
      PR.setc(gc, col)
      gc:drawString(s, bx, by, "top")
      return true
    end
  end
  return false
end

-- Etiqueta de valor de un diagrama: solo DOS intentos, a 1x de distancia, del lado de (ux,uy) y del opuesto.
-- Si ambos chocan se descarta (el valor sigue disponible al apuntar). Devuelve true si se dibujo (o si ya
-- habia el mismo texto en el mismo ancla).
local function etiqueta2(gc, s, cx, cy, ux, uy, col)
  local PR = PRm
  PR.fuente(gc, "r", 7)
  local w = gc:getStringWidth(s)
  local R0 = V0.rect
  for i = 1, nlt do
    if LT[i] == s and abs(LX[i] - cx) < 6 and abs(LY[i] - cy) < 6 then return true, true end
  end
  for intento = 0, 1 do
    local sg = (intento == 0) and 1 or -1
    local dx, dy = ux * sg, uy * sg
    local off = abs(dx) * (w / 2 + 4) + abs(dy) * 8
    local bx = floor(cx + dx * off - w / 2 + 0.5)
    local by = floor(cy + dy * off - 5 + 0.5)
    if bx < R0.x + 2 then bx = R0.x + 2 elseif bx + w > R0.x + R0.w - 2 then bx = R0.x + R0.w - 2 - w end
    if by < R0.y + 1 then by = R0.y + 1 elseif by + 10 > R0.y + R0.h - 1 then by = R0.y + R0.h - 11 end
    if libre(bx - 1, by, bx + w + 1, by + 10) then
      LB[nlb + 1], LB[nlb + 2], LB[nlb + 3], LB[nlb + 4] = bx - 1, by, bx + w + 1, by + 10
      nlb = nlb + 4
      nlt = nlt + 1
      LT[nlt], LX[nlt], LY[nlt] = s, cx, cy
      neq = neq + 1
      EQ[4 * neq - 3], EQ[4 * neq - 2], EQ[4 * neq - 1], EQ[4 * neq], EQT[neq] = bx - 1, by, bx + w + 1, by + 10, s
      PR.setc(gc, PR.C.fondo)
      gc:fillRect(bx - 1, by, w + 2, 10)
      PR.setc(gc, col)
      gc:drawString(s, bx, by, "top")
      return true, false
    end
  end
  return false, false
end

-- Dos lineas en un solo bloque (R y sus componentes): abajo, arriba, a los lados, y mas lejos.
-- (ux,uy) es el sentido de la flecha: se prueba primero del lado contrario en vertical.
local function etiqueta_bloque(gc, s1, s2, px, py, uy, col)
  local PR = PRm
  PR.fuente(gc, "r", 7)
  local w = max(gc:getStringWidth(s1), gc:getStringWidth(s2))
  local R0 = V0.rect
  local v = (uy > 0) and -1 or 1
  for _, d in ipairs({ 1, 1.6 }) do
    for _, q in ipairs({ { 0, v }, { -1, v }, { 1, v }, { 0, -v }, { -1, 0 }, { 1, 0 }, { -1, -v }, { 1, -v } }) do
      local bx = floor(px + q[1] * d * (w / 2 + 10) - w / 2 + 0.5)
      local by = floor(py + q[2] * d * 27 - 10 + 0.5)
      if bx < R0.x + 2 then bx = R0.x + 2 elseif bx + w > R0.x + R0.w - 2 then bx = R0.x + R0.w - 2 - w end
      if by < R0.y + 1 then by = R0.y + 1 elseif by + 20 > R0.y + R0.h - 1 then by = R0.y + R0.h - 21 end
      if libre(bx - 1, by, bx + w + 1, by + 20) then
        for k, s in ipairs({ s1, s2 }) do
          local y = by + 10 * (k - 1)
          LB[nlb + 1], LB[nlb + 2], LB[nlb + 3], LB[nlb + 4] = bx - 1, y, bx + w + 1, y + 10
          nlb = nlb + 4
          neq = neq + 1
          EQ[4 * neq - 3], EQ[4 * neq - 2], EQ[4 * neq - 1], EQ[4 * neq], EQT[neq] = bx - 1, y, bx + w + 1, y + 10, s
          PR.setc(gc, PR.C.fondo)
          gc:fillRect(bx - 1, y, w + 2, 10)
          PR.setc(gc, col)
          gc:drawString(s, bx, y, "top")
        end
        return true
      end
    end
  end
  return false
end

local function momento_arco(gc, cx, cy, rad, antihorario)
  local PR = PRm
  local r = PR.r
  gc:drawArc(r(cx - rad), r(cy - rad), r(2 * rad), r(2 * rad), 30, 270)
  local ang, tx, ty, dx, dy
  if antihorario then
    ang = (30 + 270) * math.pi / 180
    tx, ty = cx + rad * math.cos(ang), cy - rad * math.sin(ang)
    dx, dy = -math.sin(ang), -math.cos(ang)
  else
    ang = 30 * math.pi / 180
    tx, ty = cx + rad * math.cos(ang), cy - rad * math.sin(ang)
    dx, dy = math.sin(ang), math.cos(ang)
  end
  PR.punta(gc, tx, ty, dx, dy, 6)
end

-- ---------------------------------------------------------- pintado: reacciones
-- Las flechas salen del nodo en el sentido de la reaccion, desplazadas al lado libre de barras.
local function pintar_reac(gc)
  local PR = PRm
  local c = cache_reac()
  local m = ED.m
  local col = COL.reac
  for k = 1, #c.items do
    local it = c.items[k]
    local nd = m.nodos[it.i]
    local px, py = V0.a_pantalla(nd.x, nd.y)
    local svx, svy = it.vx, -it.vy
    PR.setc(gc, col); PR.pen(gc, "medium")
    if it.rx then
      local dx = it.rx > 0 and 1 or -1
      local ly = (svy > 0) and -7 or ((svy < 0) and 7 or -7)
      local tx, ty = px + dx * 6, py + ly
      local ex = tx + dx * 26
      PR.ln(gc, tx, ty, ex, ty)
      PR.punta(gc, ex, ty, dx, 0, 7)
    end
    if it.ry then
      local dy = it.ry > 0 and -1 or 1
      local lx = (svx > 0) and -7 or ((svx < 0) and 7 or -7)
      local tx, ty = px + lx, py + dy * 6
      local ey = ty + dy * 26
      PR.ln(gc, tx, ty, tx, ey)
      PR.punta(gc, tx, ey, 0, dy, 7)
    end
    if it.tr then
      local tx, ty = px + it.ux * 8, py + it.uy * 8
      local ex, ey = px + it.ux * 36, py + it.uy * 36
      PR.ln(gc, tx, ty, ex, ey)
      PR.punta(gc, ex, ey, it.ux, it.uy, 7)
    end
    if it.mz then
      PR.pen(gc, "thin")
      momento_arco(gc, px, py, 15, it.mz > 0)
    end
    PR.pen(gc, "thin")
  end
  for k = 1, #c.items do
    local it = c.items[k]
    local nd = m.nodos[it.i]
    local px, py = V0.a_pantalla(nd.x, nd.y)
    local svx, svy = it.vx, -it.vy
    if it.rx then
      local dx = it.rx > 0 and 1 or -1
      local ly = (svy > 0) and -7 or ((svy < 0) and 7 or -7)
      etiqueta(gc, it.trx, px + dx * 32, py + ly, dx, 0, col)
    end
    if it.ry then
      local dy = it.ry > 0 and -1 or 1
      local lx = (svx > 0) and -7 or ((svx < 0) and 7 or -7)
      if abs(svy) > 0.5 then
        -- barras verticales en el nodo: la etiqueta va al costado de la flecha, no sobre la barra
        etiqueta(gc, it.try, px + lx, py + dy * 19, (lx < 0) and -1 or 1, 0, col)
      else
        etiqueta(gc, it.try, px + lx, py + dy * 32, 0, dy, col)
      end
    end
    if it.tr then etiqueta_bloque(gc, it.tr, it.trc, px, py, it.uy, col) end
    if it.mz then
      local sx = (svx > 0.3) and -1 or 1
      etiqueta(gc, it.tmz, px + sx * 22, py + 4, sx, 0, col)
    end
  end
end

-- ----------------------------------------------------------- pintado: diagramas
local COL_TRAC, COL_COMP, COL_CERO = { 20, 70, 225 }, { 215, 30, 30 }, { 150, 150, 160 }

local function pintar_diag(gc, campo)
  local PR = PRm
  local res = R.res
  local c = cache_diag(campo)
  local S = V0.s
  local col, tin = COL[campo], TINTE[campo]
  local nb = #res.barras
  local k = kpx_de(c) * R.kd[campo]
  if campo == "M" then k = -k end           -- M del lado traccionado
  if c.inv ~= 0 or c.ntruss > 0 then
    local m_calc = ED.calculo(ED.m)
    for e = 1, nb do
      local rb, b = res.barras[e], c.bars[e]
      local sx0, sy0 = V0.a_pantalla(rb.xi, rb.yi)
      local dx, dy = rb.c * S, -rb.s * S
      local nx, ny = -rb.s, -rb.c
      if b.flat then
        -- barra de cercha en la vista N: sin diagrama; barra gruesa (traccion azul, compresion roja)
        PR.setc(gc, b.cero and COL_CERO or (b.val > 0 and COL_TRAC or COL_COMP))
        PR.pen(gc, "thick")
        local mb = m_calc.barras[e]
        if mb and mb.resorte then PR.zigzag(gc, sx0, sy0, sx0 + dx * rb.L, sy0 + dy * rb.L)
        else PR.ln(gc, sx0, sy0, sx0 + dx * rb.L, sy0 + dy * rb.L) end
        PR.pen(gc, "thin")
      elseif c.inv ~= 0 then
        -- rayado ligero (perpendicular a la barra)
        PR.setc(gc, tin); PR.pen(gc, "thin")
        for i = 1, b.n - 1 do
          local xa, xb = b.xs[i], b.xs[i + 1]
          if xb - xa > 1e-12 then
            local va, vb = b.vs[i] * k, b.vs[i + 1] * k
            local q = floor((xb - xa) * S / 5)
            if q > 10 then q = 10 end
            for j = 0, q do
              local t = j / (q + 1)
              local x = xa + (xb - xa) * t
              local off = va + (vb - va) * t
              if abs(off) >= 1 then
                local bx, by = sx0 + dx * x, sy0 + dy * x
                PR.ln(gc, bx, by, bx + nx * off, by + ny * off)
              end
            end
          end
        end
        -- contorno
        PR.setc(gc, col); PR.pen(gc, "medium")
        local px, py
        for i = 1, b.n do
          local x = b.xs[i]
          local off = b.vs[i] * k
          local qx, qy = sx0 + dx * x + nx * off, sy0 + dy * x + ny * off
          if i == 1 then PR.ln(gc, sx0 + dx * x, sy0 + dy * x, qx, qy)
          else PR.ln(gc, px, py, qx, qy) end
          px, py = qx, qy
          if i == b.n then PR.ln(gc, qx, qy, sx0 + dx * x, sy0 + dy * x) end
        end
        PR.pen(gc, "thin")
        -- ceros (V = 0, M = 0) sobre la barra
        for i = 1, #b.ceros do
          local bx, by = sx0 + dx * b.ceros[i], sy0 + dy * b.ceros[i]
          PR.setc(gc, PR.C.fondo); PR.disco(gc, bx, by, 3)
          PR.setc(gc, col); PR.anillo(gc, bx, by, 3)
          PR.disco(gc, bx, by, 1)
        end
      end
    end
  end
  -- valores de las barras de cercha: uno por barra, centrado a ~7 px sobre la normal (1/2, luego 1/3 y 2/3)
  if c.ntruss > 0 then
    for e = 1, nb do
      local b = c.bars[e]
      if b.flat then
        local rb = res.barras[e]
        local sx0, sy0 = V0.a_pantalla(rb.xi, rb.yi)
        local dx, dy = rb.c * S * rb.L, -rb.s * S * rb.L
        local l = sqrt(dx * dx + dy * dy)
        if l > 1 then
          local nx, ny = -dy / l, dx / l
          if ny > 0 or (ny == 0 and nx < 0) then nx, ny = -nx, -ny end     -- normal hacia arriba en pantalla
          local cc = b.cero and COL_CERO or (b.val > 0 and COL_TRAC or COL_COMP)
          for q = 1, 3 do
            local t = (q == 1) and 0.5 or ((q == 2) and (1 / 3) or (2 / 3))
            if etiqueta2(gc, b.txt, sx0 + dx * t, sy0 + dy * t, nx, ny, cc) then break end
          end
        end
      end
    end
  end
  if c.inv == 0 then return end
  -- etiquetas de valores: lista ordenada (globales, prioridad 1, prioridad 2), tope de 12
  local cur = R.cur
  local puestas = 0
  for q = 1, c.ncand do
    if puestas >= MAX_ETQ then break end
    local lb = c.cand[q]
    local rb = res.barras[lb.e]
    local corta = rb.L * S < L_CORTA
    if lb.g or not (corta and lb.prio ~= 1) then
      if not (cur and cur.e == lb.e and abs(cur.x - lb.x) * S < 14) then
        local sx0, sy0 = V0.a_pantalla(rb.xi, rb.yi)
        local dx, dy = rb.c * S, -rb.s * S
        local nx, ny = -rb.s, -rb.c
        local off = lb.val * k
        local qx, qy = sx0 + dx * lb.x + nx * off, sy0 + dy * lb.x + ny * off
        local sg = (off >= 0) and 1 or -1
        local ok, dup = etiqueta2(gc, lb.txt, qx, qy, nx * sg, ny * sg, col)
        if ok then
          PR.setc(gc, col); PR.disco(gc, qx, qy, 2)
          if not dup then puestas = puestas + 1 end
        end
      end
    end
  end
end

-- ------------------------------------------------------------ pintado: deformada
local function pintar_def(gc)
  local PR = PRm
  local res = R.res
  local c = cache_def()
  local f = factor_def()
  local S = V0.s
  local ox, oy = V0.ox, V0.oy
  PR.setc(gc, COL.def); PR.pen(gc, "medium")
  for e = 1, #res.barras do
    local rb, b = res.barras[e], c.bars[e]
    local cc, ss = rb.c, rb.s
    local px, py
    for i = 1, b.n do
      local x, u, v = b.xs[i], b.us[i], b.vs[i]
      local X = rb.xi + cc * x + f * (cc * u - ss * v)
      local Y = rb.yi + ss * x + f * (ss * u + cc * v)
      local qx, qy = ox + X * S, oy - Y * S
      if i > 1 then PR.ln(gc, px, py, qx, qy) end
      px, py = qx, qy
    end
  end
  PR.pen(gc, "thin")
  local m = ED.m
  for i = 1, #m.nodos do
    local d = res.d[i]
    local nd = m.nodos[i]
    if d then
      PR.disco(gc, ox + (nd.x + f * d.ux) * S, oy - (nd.y + f * d.uy) * S, 2)
    end
  end
  -- punto de desplazamiento maximo
  if c.dmax > 1e-12 then
    local rb = res.barras[c.dmax_e]
    local _, _, _, _, v, u = E.eval(res, c.dmax_e, c.dmax_x)
    local X = rb.xi + rb.c * c.dmax_x + f * (rb.c * u - rb.s * v)
    local Y = rb.yi + rb.s * c.dmax_x + f * (rb.s * u + rb.c * v)
    local qx, qy = ox + X * S, oy - Y * S
    PR.setc(gc, PR.C.fondo); PR.disco(gc, qx, qy, 4)
    PR.setc(gc, COL.def); PR.anillo(gc, qx, qy, 4); PR.disco(gc, qx, qy, 1)
  end
end

-- ------------------------------------------------------------ cursor y recuadro
local function pintar_cursor(gc)
  local c = R.cur
  if not c then return end
  local PR = PRm
  local res = R.res
  local modo = R.modo
  local qxm, qym
  if c.e then
    local rb = res.barras[c.e]
    if not rb then return end
    local S = V0.s
    local sx0, sy0 = V0.a_pantalla(rb.xi, rb.yi)
    local bx, by = sx0 + rb.c * S * c.x, sy0 - rb.s * S * c.x
    qxm, qym = bx, by
    local col = COL[modo] or COL.M
    if modo == "N" or modo == "V" or modo == "M" then
      local cd = cache_diag(modo)
      local val = c[modo] or 0
      local off = val * kpx_de(cd) * R.kd[modo] * ((modo == "M") and -1 or 1)
      if cd.bars[c.e] and cd.bars[c.e].flat then off = 0 end
      local qx, qy = bx - rb.s * off, by - rb.c * off
      qxm, qym = qx, qy
      PR.setc(gc, col); PR.pen(gc, "thin", "dotted")
      PR.ln(gc, bx, by, qx, qy)
      PR.pen(gc, "thin", "smooth")
      PR.setc(gc, PR.C.fondo); PR.disco(gc, qx, qy, 5)
      PR.setc(gc, col); PR.disco(gc, qx, qy, 3); PR.anillo(gc, qx, qy, 5)
      PR.anillo(gc, bx, by, 3)
    elseif modo == "def" then
      local f = factor_def()
      local X = rb.xi + rb.c * c.x + f * c.ux
      local Y = rb.yi + rb.s * c.x + f * c.uy
      local qx, qy = V0.ox + X * S, V0.oy - Y * S
      qxm, qym = qx, qy
      PR.setc(gc, col)
      PR.ln(gc, bx, by, qx, qy)
      PR.setc(gc, PR.C.fondo); PR.disco(gc, qx, qy, 5)
      PR.setc(gc, col); PR.disco(gc, qx, qy, 3); PR.anillo(gc, qx, qy, 5)
    else
      PR.setc(gc, PR.C.info); PR.anillo(gc, bx, by, 5); PR.disco(gc, bx, by, 2)
    end
  elseif c.nodo then
    local nd = ED.m.nodos[c.nodo]
    if nd then
      local qx, qy = V0.a_pantalla(nd.x, nd.y)
      qxm, qym = qx, qy
      PR.setc(gc, PR.C.info); PR.anillo(gc, qx, qy, 8)
    end
  end
  -- recuadro con los valores: en la esquina del lienzo mas alejada del punto apuntado, sin tapar las
  -- etiquetas ya colocadas, la cabecera ni el selector de deformada
  local n = c.l5 and 5 or (c.l4 and 4 or 3)
  PR.fuente(gc, "r", 7)
  local w = gc:getStringWidth(c.l1)
  local t2, t3, t4, t5 = c.l2, c.l3, c.l4, c.l5
  local a = gc:getStringWidth(t2); if a > w then w = a end
  a = gc:getStringWidth(t3); if a > w then w = a end
  if t4 then a = gc:getStringWidth(t4); if a > w then w = a end end
  if t5 then a = gc:getStringWidth(t5); if a > w then w = a end end
  w = w + 8
  local h = n * 10 + 4
  local R0 = V0.rect
  local xs0, xs1 = R0.x + 3, R0.x + R0.w - w - 3
  local ys0, ys1 = R0.y + 2, R0.y + R0.h - h - 14
  local mejor, bx, by, mscore = nil, xs1, ys0, nil
  local cxp, cyp = qxm or (R0.x + R0.w / 2), qym or (R0.y + R0.h / 2)
  for k = 0, 3 do
    local x = (k % 2 == 0) and xs1 or xs0
    local y = (k < 2) and ys0 or ys1
    local solapes = 0
    for i = 1, nlb, 4 do
      if x < LB[i + 2] and x + w > LB[i] and y < LB[i + 3] and y + h > LB[i + 1] then solapes = solapes + 1 end
    end
    -- el cursor no debe quedar bajo el recuadro
    if cxp > x - 8 and cxp < x + w + 8 and cyp > y - 8 and cyp < y + h + 8 then solapes = solapes + 50 end
    local dxm, dym = x + w / 2 - cxp, y + h / 2 - cyp
    local dist = dxm * dxm + dym * dym
    local score = solapes * 1e6 - dist
    if not mscore or score < mscore then mscore, bx, by = score, x, y end
  end
  local cj = R.caja
  cj.x, cj.y, cj.w, cj.h, cj.px, cj.py = bx, by, w, h, cxp, cyp
  PR.setc(gc, PR.C.fondo); gc:fillRect(bx, by, w, h)
  PR.setc(gc, PR.C.tb_borde); gc:drawRect(bx, by, w, h)
  PR.setc(gc, PR.C.texto)
  gc:drawString(c.l1, bx + 4, by + 2, "top")
  gc:drawString(t2, bx + 4, by + 12, "top")
  gc:drawString(t3, bx + 4, by + 22, "top")
  if t4 then gc:drawString(t4, bx + 4, by + 32, "top") end
  if t5 then gc:drawString(t5, bx + 4, by + 42, "top") end
end

R.caja = { x = 0, y = 0, w = 0, h = 0, px = 0, py = 0 }   -- ultimo recuadro de valores (para pruebas)

-- ---------------------------------------------------------- cabecera de la vista
local hk_modo, hk_kd, hk_f, hk_real, hk_ver
local hdr1, hdr2 = "", ""
-- indicio de que el modelo tiene la deformacion por cortante activa
local function marca_V()
  if not R.res then return "" end
  if R.res.sin_V then return " · sin cortante" end
  return R.res.timo and " · Timoshenko" or ""
end

local function preparar_cabecera()
  local modo = R.modo
  local kd = R.kd[modo]
  if hk_modo ~= modo or hk_kd ~= kd or hk_f ~= R.def_f or hk_real ~= R.def_real or hk_ver ~= R.ver then
    hk_modo, hk_kd, hk_f, hk_real, hk_ver = modo, kd, R.def_f, R.def_real, R.ver
    if modo == "N" or modo == "V" or modo == "M" then
      local c = cache_diag(modo)
      hdr1 = NOMBRE[modo] .. " [" .. unid(modo) .. "]"
      if c.trivial then
        hdr2 = (c.solo_cercha and "Cercha: " or "") .. modo .. " = 0 en " .. (c.solo_cercha and "todas las barras" or "toda la estructura")
      elseif c.maxabs <= 1e-9 then hdr2 = modo .. " = 0 en toda la estructura"
      elseif c.ntruss > 0 then hdr2 = "Tracción (+) azul · Compresión (−) rojo"
      else hdr2 = "max " .. num(conv(modo, c.maxabs)) .. " " .. unid(modo) end
    elseif modo == "def" then
      local c = cache_def()
      if R.res.rel then hdr1 = "Deformada /EI x " .. num(factor_def(), 3)
      else hdr1 = "Deformada x " .. num(factor_def(), 3) .. (R.def_real and " (real)" or "") end
      if c.dmax > 1e-12 then
        local kD, uD = R.unid_desp()
        hdr2 = "δmax=" .. num(c.dmax * kD) .. " " .. uD .. " (B" .. c.dmax_e
          .. ", x=" .. U.len(c.dmax_x, 3) .. " " .. U.etiqueta("long") .. ")"
      else
        hdr2 = "sin desplazamientos"
      end
    else
      hdr1 = "Reacciones [" .. U.etiqueta("fuerza") .. ", " .. U.etiqueta("momento") .. "]"
      hdr2 = "flecha = sentido de la reaccion"
    end
    hdr2 = hdr2 .. marca_V()
  end
end

local rect_cabecera
local function cabecera(gc, col)
  local PR = PRm
  local R0 = V0.rect
  -- fondo blanco bajo los textos: ejes y rejilla no los atraviesan
  local x0, y0, x1, y1 = rect_cabecera(gc)
  PR.setc(gc, PR.C.fondo)
  gc:fillRect(x0, y0, x1 - x0, y1 - y0 - 1)
  PR.setc(gc, col)
  PR.txt(gc, hdr1, R0.x + 4, R0.y + 1, 9, "l", "b")
  PR.setc(gc, PR.C.etiq)
  PR.txt(gc, hdr2, R0.x + 4, R0.y + 13, 7, "l")
end

-- Rectangulo de la cabecera (textos de la vista) en las vistas con lienzo: x0, y0, x1, y1
function rect_cabecera(gc)
  preparar_cabecera()
  local R0 = V0.rect
  local PR = PRm
  PR.fuente(gc, "b", 9)
  local w1 = gc:getStringWidth(hdr1)
  PR.fuente(gc, "r", 7)
  local w2 = gc:getStringWidth(hdr2)
  return R0.x + 2, R0.y, R0.x + 8 + max(w1, w2), R0.y + 22
end

-- Para ui.dibujo: zona de la cabecera (rellena Z[1..4]); false si la vista no tiene cabecera de lienzo
function R.zona_cabecera(gc, PR, Z)
  if not (R.modo and R.res) or R.pantalla_completa() then return false end
  PRm = PR
  Z[1], Z[2], Z[3], Z[4] = rect_cabecera(gc)
  return true
end

-- La camara cambio (encuadre): la deformada automatica depende de la escala en pantalla
function R.camara_cambio()
  cache.def = nil
end

-- Selector explicito de deformada: [Real] [Ampliada xN] (arriba a la derecha, clicable)
R.sel_def = { x = 0, y = 0, w = 0, h = 0, xr = 0, wr = 0, xa = 0, wa = 0, activo = false }
local function geometria_selector(gc)
  local PR = PRm
  local R0 = V0.rect
  local sd = R.sel_def
  PR.fuente(gc, "r", 7)
  local ta = "Ampliada x" .. num(R.def_f or cache_def().f_auto, 3)
  sd.ta = ta
  sd.wr = gc:getStringWidth("Real") + 8
  sd.wa = gc:getStringWidth(ta) + 8
  sd.h = 12
  sd.w = sd.wr + sd.wa + 2
  sd.x = R0.x + R0.w - sd.w - 3
  sd.xr = sd.x
  sd.xa = sd.x + sd.wr + 2
  sd.y = R0.y + 2
  sd.activo = true
end

local function pintar_selector(gc)
  local PR = PRm
  local sd = R.sel_def
  for k = 1, 2 do
    local x, w = (k == 1) and sd.xr or sd.xa, (k == 1) and sd.wr or sd.wa
    local on = (k == 1) == R.def_real
    if on then PR.setc(gc, PR.C.tb_act) else PR.setc(gc, PR.C.fondo) end
    gc:fillRect(x, sd.y, w, sd.h)
    if on then PR.setc(gc, PR.C.tb_act_b) else PR.setc(gc, PR.C.tb_borde) end
    gc:drawRect(x, sd.y, w, sd.h)
    PR.setc(gc, on and PR.C.tb_act_b or COL.def)
    PR.txt(gc, (k == 1) and "Real" or sd.ta, x + floor(w / 2), sd.y + 1, 7, "c", on and "b" or "r")
  end
end

-- true si (x,y) cayo en el selector de deformada (y lo aplica)
function R.clic_selector(x, y)
  local sd = R.sel_def
  if R.modo ~= "def" or not R.res or not sd.activo then return false end
  if y < sd.y or y >= sd.y + sd.h then return false end
  if x >= sd.xr and x < sd.xr + sd.wr then R.fijar_def(true); return true end
  if x >= sd.xa and x < sd.xa + sd.wa then R.fijar_def(false); return true end
  return false
end

-- ------------------------------------------------------------ pantalla de error
local function pintar_error(gc)
  local PR = PRm
  local R0 = V0.rect
  local w = min(R0.w - 20, 270)
  local lineas = D.ajustar(R.err or "No se pudo resolver", w - 16)
  local h = 22 + #lineas * 12 + 16
  local x = R0.x + floor((R0.w - w) / 2)
  local y = R0.y + 4        -- arriba: no tapa la estructura
  PR.setc(gc, PR.C.fondo); gc:fillRect(x, y, w, h)
  PR.setc(gc, PR.C.err); PR.pen(gc, "medium"); gc:drawRect(x, y, w, h); PR.pen(gc, "thin")
  PR.txt(gc, "No se puede resolver", x + 8, y + 4, 9, "l", "b")
  PR.setc(gc, PR.C.texto)
  for i = 1, #lineas do PR.txt(gc, lineas[i], x + 8, y + 20 + (i - 1) * 12, 9, "l") end
  PR.setc(gc, PR.C.etiq)
  PR.txt(gc, "Se recalcula solo al corregir. ESC: volver a modelar", x + 8, y + h - 12, 7, "l")
end

-- ------------------------------------------------------------------- tabla
local function construir_tabla()
  local res, m = R.res, ED.m
  R.clasif()
  local rows = {}
  local function t(s, bold) rows[#rows + 1] = { k = "t", s = s, b = bold } end
  local function fila(xs, cells, head, izq) rows[#rows + 1] = { k = "c", xs = xs, c = cells, h = head, izq = izq or 1 } end
  t("Clasificacion: " .. (cl_txt ~= "" and cl_txt or "-"), true)
  local kF, kM = U.factor("fuerza"), U.factor("momento")
  local uF, uM = U.etiqueta("fuerza"), U.etiqueta("momento")
  local kD, uD, kG, uG = R.unid_desp()
  local XN = { 6, 96, 170, 250 }
  t("Desplazamientos nodales", true)
  fila(XN, { "Nodo", "ux [" .. uD .. "]", "uy [" .. uD .. "]", "rz [" .. uG .. "]" }, true)
  for i = 1, #m.nodos do
    local d = res.d[i]
    if d then
      fila(XN, { tostring(i), num(d.ux * kD), num(d.uy * kD), d.rz and num(d.rz * kG) or "-" })
    end
  end
  t("Reacciones", true)
  fila(XN, { "Nodo", "Rx [" .. uF .. "]", "Ry [" .. uF .. "]", "Mz [" .. uM .. "]" }, true)
  local hay = false
  for i = 1, #m.nodos do
    local rc = res.reac[i]
    if rc then
      hay = true
      fila(XN, { tostring(i), num(rc.rx * kF), num(rc.ry * kF), rc.mz and num(rc.mz * kM) or "0" })
    end
  end
  if not hay then t("(sin apoyos)") end
  for i = 1, #m.nodos do
    local rc = res.reac[i]
    if rc and rc.R then
      t("Nodo " .. i .. ": R = " .. num(rc.R * kF) .. " " .. uF .. ", perpendicular al plano de " .. num(rc.ang) .. "°")
    end
  end
  local XB = { 6, 62, 160, 226, 300 }
  t("Esfuerzos en extremos de barra (convencion de la leyenda)", true)
  fila(XB, { "Barra", "Extremo", "N [" .. uF .. "]", "V [" .. uF .. "]", "M [" .. uM .. "]" }, true, 2)
  for e = 1, #res.barras do
    local rb = res.barras[e]
    local N0, V0v, M0 = E.eval(res, e, 0)
    local N1, V1, M1 = E.eval(res, e, rb.L)
    fila(XB, { tostring(e) .. " (" .. rb.ni .. "-" .. rb.nj .. ")", "i  x=0", num(N0 * kF), num(V0v * kF), num(M0 * kM) }, false, 2)
    fila(XB, { "L=" .. U.len(rb.L, 3) .. " " .. U.etiqueta("long"), "j  x=L", num(N1 * kF), num(V1 * kF), num(M1 * kM) }, false, 2)
  end
  local eq = res.equilibrio
  t("Equilibrio global (cargas + reacciones)", true)
  if eq then
    -- los tres sistemas de siempre muestran el residuo interno (kN, kN·m)
    local f, fm, un = 1, 1, "(kN, kN·m)"
    if not U.viejo() then f, fm, un = kF, kM, "(" .. uF .. ", " .. uM .. ")" end
    t("SFx=" .. exp_txt(eq.fx * f) .. "  SFy=" .. exp_txt(eq.fy * f) .. "  SM=" .. exp_txt(eq.m * fm) .. "  " .. un)
    t("Residuo relativo: " .. exp_txt(eq.rel or 0) .. ((eq.rel or 0) < 1e-9 and "  (equilibrio correcto)" or "  (REVISAR)"))
  end
  R.tab_rows = rows
  return rows
end

local function pintar_tabla(gc)
  local PR = PRm
  local R0 = V0.rect
  PR.setc(gc, PR.C.fondo); gc:fillRect(R0.x, R0.y, R0.w, R0.h)
  local rows = R.tab_rows or construir_tabla()
  local y0 = R0.y + 16
  local vis = floor((R0.h - 16) / 10)
  local n = #rows
  local maxs = max(0, n - vis)
  if R.scroll > maxs then R.scroll = maxs end
  if R.scroll < 0 then R.scroll = 0 end
  PR.setc(gc, PR.C.texto)
  PR.txt(gc, "Tabla de resultados" .. (R.res.timo and " · Timoshenko" or ""), R0.x + 4, R0.y + 1, 9, "l", "b")
  PR.setc(gc, PR.C.etiq)
  PR.txt(gc, (R.scroll + 1) .. "-" .. min(n, R.scroll + vis) .. " / " .. n, R0.x + R0.w - 4, R0.y + 3, 7, "r")
  PR.setc(gc, PR.C.tb_borde); gc:drawLine(R0.x, R0.y + 14, R0.x + R0.w - 1, R0.y + 14)
  for k = 1, vis do
    local row = rows[R.scroll + k]
    if not row then break end
    local y = y0 + (k - 1) * 10
    if row.k == "t" then
      PR.setc(gc, row.b and PR.C.info or PR.C.texto)
      PR.txt(gc, row.s, R0.x + 4, y, 7, "l", row.b and "b" or "r")
    else
      if row.h then
        PR.setc(gc, PR.C.sb); gc:fillRect(R0.x, y, R0.w, 10)
      end
      PR.setc(gc, PR.C.texto)
      local xs, c = row.xs, row.c
      local st = row.h and "b" or "r"
      for i = 1, #c do
        if i <= row.izq then PR.txt(gc, c[i], xs[i], y, 7, "l", st)
        else PR.txt(gc, c[i], xs[i], y, 7, "r", st) end
      end
    end
  end
  PR.setc(gc, PR.C.gris)
  if R.scroll > 0 then PR.txt(gc, "^", R0.x + R0.w - 8, R0.y + 15, 7, "c") end
  if R.scroll < maxs then PR.txt(gc, "v", R0.x + R0.w - 8, R0.y + R0.h - 10, 7, "c") end
end

-- ------------------------------------------------------------ ecuaciones
local CAMPOS_ECS = {
  { "V", "V(x)" }, { "M", "M(x)" }, { "th", "θ(x)" }, { "y", "y(x)" }, { "N", "N(x)" },
}

local function construir_ecs()
  local res = R.res
  local e = R.eb
  if e < 1 then e = 1 elseif e > #res.barras then e = #res.barras end
  R.eb = e
  local rb = res.barras[e]
  local eqs = E.ecuaciones(res, e)
  local lines = {}
  local ncas, ntot = 0, 0
  local function add(s, tipo) lines[#lines + 1] = { s = s, t = tipo or "r" } end
  add("Barra " .. e .. "  (nodos " .. rb.ni .. "-" .. rb.nj .. ", L=" .. U.len(rb.L, 4) .. " " .. U.etiqueta("long") .. ")", "h")
  -- x en la longitud elegida (coef. de x^i entre f^i); los coeficientes se escalan para que los valores salgan en las unidades del sistema
  local kF, kM, kD = U.factor("fuerza"), U.factor("momento"), U.factor("desp")
  local kG, f, uL = 1, U.factor("long"), U.etiqueta("long")
  if res.rel then kD, kG = U.rel("desp"), U.rel("giro") end
  local ESC = { V = kF, N = kF, M = kM, th = kG, y = kD }
  for k = 1, #eqs do
    local q = eqs[k]
    add("Tramo " .. k .. ":  " .. U.len(q.x0, 4) .. " <= x <= " .. U.len(q.x1, 4) .. " " .. uL, "s")
    for j = 1, #CAMPOS_ECS do
      local key, nom = CAMPOS_ECS[j][1], CAMPOS_ECS[j][2]
      local p = q[key]
      if ESC[key] ~= 1 then p = PL.scale(p, ESC[key]) end
      if f ~= 1 then
        local c = {}
        for i = 1, #p do c[i] = p[i] / f ^ (i - 1) end
        p = c
      end
      local txt, src = CAS.ecuacion(p, q.x0 * f, q.x1 * f, rb.L * f)
      -- N(x) = 0 (vigas sin carga axial) no aporta: se omite
      if not (key == "N" and txt == "0") then
        ntot = ntot + 1
        if src == "CAS" then ncas = ncas + 1 end
        add(nom .. " = " .. txt, "r")
      end
    end
  end
  local fuente
  if CAS.disponible() then
    if ncas == ntot then fuente = "CAS"
    elseif ncas == 0 then fuente = "propio (CAS sin verificar)"
    else fuente = "CAS " .. ncas .. "/" .. ntot .. ", resto propio" end
  else
    fuente = "propio (CAS no disponible)"
  end
  R.ecs = { e = e, lines = lines, fuente = fuente, vl = nil }
  return R.ecs
end

-- Parte una ecuacion larga en lineas visuales cortando en los signos +/- entre terminos
local function envolver(gc, s, maxw, out, tipo, sangria)
  if gc:getStringWidth(s) <= maxw then out[#out + 1] = { s = s, t = tipo }; return end
  local toks, ini = {}, 1
  for j = 2, #s do
    local ch = s:sub(j, j)
    if ch == "+" or ch == "-" then
      local prev = s:sub(j - 1, j - 1)
      if prev ~= "e" and prev ~= "(" and prev ~= "=" and prev ~= " " then
        toks[#toks + 1] = s:sub(ini, j - 1)
        ini = j
      end
    end
  end
  toks[#toks + 1] = s:sub(ini)
  local linea, nuevo = "", true
  for i = 1, #toks do
    local cand = linea .. toks[i]
    if not nuevo and gc:getStringWidth(cand) > maxw then
      out[#out + 1] = { s = linea, t = tipo }
      linea = sangria .. toks[i]
    else
      linea = cand
      nuevo = false
    end
  end
  if linea ~= "" then out[#out + 1] = { s = linea, t = tipo } end
end

local function pintar_ecs(gc)
  local PR = PRm
  local R0 = V0.rect
  PR.setc(gc, PR.C.fondo); gc:fillRect(R0.x, R0.y, R0.w, R0.h)
  local ecs = R.ecs
  if not ecs or ecs.e ~= R.eb then ecs = construir_ecs() end
  PR.fuente(gc, "r", 9)
  if not ecs.vl then
    local vl = {}
    for i = 1, #ecs.lines do
      local l = ecs.lines[i]
      if l.t == "r" then envolver(gc, l.s, R0.w - 20, vl, "r", "   ")
      else vl[#vl + 1] = { s = l.s, t = l.t } end
    end
    ecs.vl = vl
  end
  local vl = ecs.vl
  local top = R0.y + 31
  local vis = floor((R0.y + R0.h - top) / 12)
  local n = #vl
  local maxs = max(0, n - vis)
  if R.scroll > maxs then R.scroll = maxs end
  if R.scroll < 0 then R.scroll = 0 end
  PR.setc(gc, PR.C.texto)
  PR.txt(gc, "Ecuaciones por tramo" .. (R.res.timo and " · Timoshenko" or ""), R0.x + 4, R0.y + 1, 9, "l", "b")
  PR.setc(gc, PR.C.etiq)
  PR.txt(gc, "Barra " .. R.eb .. "/" .. #R.res.barras .. "  (< > cambia)", R0.x + R0.w - 4, R0.y + 3, 7, "r")
  local uF, uM, uD = U.etiqueta("fuerza"), U.etiqueta("momento"), U.etiqueta("desp")
  local uG = "rad"
  if R.res.rel then uD, uG = "/EI", "/EI" end
  local cab = " | N,V en " .. uF .. " | M en " .. uM .. " | θ en " .. uG .. " | y en " .. uD
  local x_en = "x en " .. U.etiqueta("long")
  PR.fuente(gc, "r", 7)
  local desde = gc:getStringWidth(x_en .. " desde el nodo i" .. cab) <= R0.w - 8 and " desde el nodo i" or ""
  PR.txt(gc, x_en .. desde .. cab, R0.x + 4, R0.y + 13, 7, "l")
  PR.txt(gc, "Motor: " .. ecs.fuente, R0.x + 4, R0.y + 21, 7, "l")
  PR.setc(gc, PR.C.tb_borde); gc:drawLine(R0.x, R0.y + 29, R0.x + R0.w - 1, R0.y + 29)
  for k = 1, vis do
    local l = vl[R.scroll + k]
    if not l then break end
    local y = top + (k - 1) * 12
    if l.t == "h" then
      PR.setc(gc, PR.C.info); PR.txt(gc, l.s, R0.x + 4, y, 9, "l", "b")
    elseif l.t == "s" then
      PR.setc(gc, PR.C.sel); PR.txt(gc, l.s, R0.x + 4, y, 9, "l", "b")
    else
      PR.setc(gc, PR.C.texto); PR.txt(gc, l.s, R0.x + 8, y, 9, "l", "r")
    end
  end
  PR.setc(gc, PR.C.gris)
  if R.scroll > 0 then PR.txt(gc, "^", R0.x + R0.w - 8, R0.y + 31, 7, "c") end
  if R.scroll < maxs then PR.txt(gc, "v", R0.x + R0.w - 8, R0.y + R0.h - 10, 7, "c") end
end

-- ---------------------------------------------------------------- pintar
function R.pintar(gc, V, m, PR)
  if not R.modo then return end
  PRm = PR
  nlb, nlt, neq = 0, 0, 0
  R.sel_def.activo = false
  if R.modo == "mem" and R.mec then return end
  if not R.res then pintar_error(gc); return end
  local modo = R.modo
  if modo == "mem" then return end      -- la memoria la pinta ui.memoria
  if modo ~= "tabla" and modo ~= "ecs" then
    -- zonas reservadas (cabecera y selector): ni etiquetas ni el recuadro de valores las tapan
    LB[1], LB[2], LB[3], LB[4] = rect_cabecera(gc)
    nlb = 4
    if modo == "def" and not R.res.rel then
      geometria_selector(gc)
      local sd = R.sel_def
      LB[5], LB[6], LB[7], LB[8] = sd.x - 1, sd.y - 1, sd.x + sd.w + 1, sd.y + sd.h + 1
      nlb = 8
    end
    -- cada nodo reserva +-5 px: ninguna etiqueta de valor lo tapa
    local mm = ED.m
    for i = 1, #mm.nodos do
      local sx, sy = V0.a_pantalla(mm.nodos[i].x, mm.nodos[i].y)
      LB[nlb + 1], LB[nlb + 2], LB[nlb + 3], LB[nlb + 4] = floor(sx) - 5, floor(sy) - 5, floor(sx) + 5, floor(sy) + 5
      nlb = nlb + 4
    end
  end
  if modo == "reac" then
    pintar_reac(gc)
  elseif modo == "N" or modo == "V" or modo == "M" then
    pintar_diag(gc, modo)
  elseif modo == "def" then
    pintar_def(gc)
  elseif modo == "tabla" then
    pintar_tabla(gc)
    return
  elseif modo == "ecs" then
    pintar_ecs(gc)
    return
  end
  cabecera(gc, COL[modo] or PR.C.texto)
  if modo == "def" and R.sel_def.activo then pintar_selector(gc) end
  pintar_cursor(gc)
end

-- ------------------------------------------------------------ estado / teclas
local ek_modo, ek_kd, ek_f, ek_real, ek_scroll, ek_eb, ek_ver
local est_txt = ""
function R.estado()
  if not R.modo then return nil end
  if not R.res then return R.err or "Sin resultados" end
  local c = R.cur
  if c and c.txt then return c.txt end
  local modo = R.modo
  local kd = R.kd[modo]
  if ek_modo == modo and ek_kd == kd and ek_f == R.def_f and ek_real == R.def_real
     and ek_scroll == R.scroll and ek_eb == R.eb and ek_ver == R.ver then
    return est_txt
  end
  ek_modo, ek_kd, ek_f, ek_real, ek_scroll, ek_eb, ek_ver = modo, kd, R.def_f, R.def_real, R.scroll, R.eb, R.ver
  local t
  if modo == "reac" then
    t = "Reacciones [" .. U.etiqueta("fuerza") .. ", " .. U.etiqueta("momento") .. "] | apunta a barra o nodo"
  elseif modo == "N" or modo == "V" or modo == "M" then
    t = modo .. " [" .. unid(modo) .. "] esc x" .. num(kd, 3) .. " (+/-) | apunta o usa flechas"
  elseif modo == "def" then
    if R.res.rel then t = "Deformada /EI x" .. num(factor_def(), 3) .. " | +/- factor"
    else t = "Deformada " .. (R.def_real and "real" or ("ampliada x" .. num(factor_def(), 3))) .. " | 0 alterna, +/- factor" end
  elseif modo == "tabla" then
    t = "Tabla | flechas desplazan (izq/der: pagina)"
  else
    t = "Ecs barra " .. R.eb .. " | < > cambia barra, ^ v desplaza"
  end
  est_txt = t
  return t
end

function R.leyenda()
  local fuente = {
    "Unidades (menu Ajustes > Unidades): " .. U.actual .. ". Internamente el modelo es kN, m, rad; solo cambia lo que se ve y se teclea.",
    "Ejes: x derecha, y arriba, giro + antihorario. Ejes locales: x de nodo i a j, y local = x girado 90 grados antihorario.",
    "N: + = TRACCION, - = compresion. Se dibuja hacia +y local.",
    "V: suma de fuerzas transversales a la izquierda de la seccion (+ hacia +y local). V = dM/dx.",
    "M: + comprime la fibra +y local (viga horizontal: traccion abajo). El diagrama M se dibuja del lado TRACCIONADO.",
    "Deformada: ampliada por el factor 'x N' o real (escala 1). Selector Real / Ampliada arriba a la derecha, o tecla 0.",
    "Reacciones (magenta): flecha en el sentido de la fuerza que ejerce el apoyo; Mz + antihorario.",
    "Circulos sobre la barra: puntos de V=0 o M=0.",
    "PESTAÑAS: 1 Estructura, 2 Diagramas, 3 Memoria (o clic arriba).",
    "MEMORIA: arriba/abajo desplazan, izq/der cambian de capitulo, i o ENTER abre el indice, TAB elige el metodo, o abre sus opciones (redundantes, etc.), x comprueba con el CAS el sistema del metodo, ESC vuelve a Estructura.",
    "CAMPOS numericos: aceptan operaciones, p. ej. 2*3, 5/2, sqrt(2), 2^3, (1+2)*4, pi.",
    "TECLAS: r Reac, n N, v V, m M, d Deformada, t Tabla, e Ecuaciones, TAB siguiente vista.",
    "w (o menú Vista): Buscar x, dónde N, V, M, θ o y vale un valor dado.",
    "+/- escala del diagrama o factor de la deformada; 0 = deformada real.",
    "Flechas: izq/der mueven el cursor por la barra, arriba/abajo cambian de barra. f encuadrar, z/x zoom. ESC quita el cursor y luego vuelve a modelar.",
  }
  local l = {}
  for i = 1, #fuente do
    local w = D.ajustar(fuente[i], 270)
    for j = 1, #w do l[#l + 1] = w[j] end
  end
  D.texto("Leyenda de signos", l)
end

function R.tecla(c)
  if not R.modo then return false end
  local k = c:lower()
  local v
  if k == "r" then v = "reac" elseif k == "n" then v = "N" elseif k == "v" then v = "V"
  elseif k == "m" then v = "M" elseif k == "d" then v = "def" elseif k == "t" then v = "tabla"
  elseif k == "e" then v = "ecs" end
  if v then
    if not R.res and (k == "r" or #ED.m.nodos <= R.MAX_NODOS) then resolver_interno(R.S, ED.m) end
    R.set_vista(v)
    return true
  end
  if k == "?" or k == "l" then R.leyenda(); return true end
  local modo = R.modo
  if k == "+" or k == "=" or k == "-" or k == "_" or k == "\226\136\146" then
    local mas = (k == "+" or k == "=")
    if modo == "N" or modo == "V" or modo == "M" then
      local f = R.kd[modo]
      R.kd[modo] = mas and min(nice_up(f), 100) or max(nice_down(f), 0.1)
      return true
    elseif modo == "def" and R.res then
      R.def_real = false
      local f = factor_def()
      R.def_f = mas and min(nice_up(f), 1e6) or max(nice_down(f), R.res.rel and 1e-9 or 1)
      return true
    end
    return false
  end
  if k == "0" and modo == "def" and not (R.res and R.res.rel) then
    R.toggle_def()
    return true
  end
  return false
end

function R.arrow(k)
  if not R.modo then return false end
  if not R.res then return true end
  local modo = R.modo
  if modo == "tabla" then
    local vis = floor((V0.rect.h - 16) / 10)
    if k == "up" then R.scroll = R.scroll - 1 elseif k == "down" then R.scroll = R.scroll + 1
    elseif k == "left" then R.scroll = R.scroll - vis else R.scroll = R.scroll + vis end
  elseif modo == "ecs" then
    if k == "up" then R.scroll = R.scroll - 1 elseif k == "down" then R.scroll = R.scroll + 1
    else
      local nb = #R.res.barras
      R.eb = R.eb + ((k == "right") and 1 or -1)
      if R.eb < 1 then R.eb = nb elseif R.eb > nb then R.eb = 1 end
      R.scroll = 0
      R.ecs = nil
    end
  else
    mover_cursor(k)
  end
  if R.scroll < 0 then R.scroll = 0 end
  return true
end

-- ESC: true si consumio la tecla (quito el cursor)
function R.esc()
  if R.cur then R.cur = nil; return true end
  return false
end

return R
