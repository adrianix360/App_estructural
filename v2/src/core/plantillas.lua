-- core/plantillas.lua - Geometria de las plantillas (viga, portico, cercha, arco). Sin interfaz.
--   T.lista = { {id=, nombre=, campos={ {id=, etq=, tipo="lista"|"num"|"opcion", valor=, opciones=, cant=} }} }
--   T.generar(id, valores, props) -> modelo | nil, motivo
--      valores[campo] = texto (lista) | numero en unidades internas (num) | indice (opcion); falta => valor
--      props = { E=, A=, I= } (unidades internas)
--   T.leer_lista(texto, nombre) -> { n1, n2, ... } | nil, motivo
--   T.desvio(valores) -> m : separacion maxima entre la poligonal del arco y la curva
local S = require("core.solver")
local LG = require("core.largo")

local T = {}

local floor, abs, sqrt, min, max = math.floor, math.abs, math.sqrt, math.min, math.max
local sin, cos, asin = math.sin, math.cos, math.asin

T.MAX_NODOS = 80          -- tope absoluto de una plantilla
T.MAX_ITEMS = 20          -- elementos de una lista
T.MAX_TRAMOS, T.MAX_PANELES = 16, 16
local MIN_L, MAX_L = 0.01, 1000

local AP_EXT = { "Articulado", "Rodillo", "Empotrado", "Libre" }

T.lista = {
  { id = "viga", nombre = "Viga", campos = {
    { id = "luces", etq = "Luces (m)", tipo = "lista", valor = "5, 6, 5" },
    { id = "ini", etq = "Apoyo inicial", tipo = "opcion", opciones = AP_EXT, valor = 1 },
    { id = "int", etq = "Interiores", tipo = "opcion", opciones = { "Rodillo", "Articulado", "Empotrado" }, valor = 1 },
    { id = "fin", etq = "Apoyo final", tipo = "opcion", opciones = AP_EXT, valor = 2 },
    { id = "vi", etq = "Volado izq.", tipo = "num", cant = "long", valor = 0 },
    { id = "vd", etq = "Volado der.", tipo = "num", cant = "long", valor = 0 },
    { id = "w", etq = "w", tipo = "num", cant = "dist" },
  } },
  { id = "portico", nombre = "Pórtico", campos = {
    { id = "vanos", etq = "Vanos (m)", tipo = "lista", valor = "6, 6" },
    { id = "pisos", etq = "Pisos (m)", tipo = "lista", valor = "3.5, 3" },
    { id = "base", etq = "Base", tipo = "opcion", opciones = { "Empotrada", "Articulada" }, valor = 1 },
    { id = "w", etq = "w vigas", tipo = "num", cant = "dist" },
  } },
  { id = "cercha", nombre = "Cercha", campos = {
    { id = "tipo", etq = "Tipo", tipo = "opcion", valor = 1,
      opciones = { "Pratt", "Howe", "Warren", "Warren+mont." } },
    { id = "cordon", etq = "Cordón sup.", tipo = "opcion", opciones = { "Plano", "Dos aguas" }, valor = 1 },
    { id = "luz", etq = "Luz (m)", tipo = "num", cant = "long", valor = 12 },
    { id = "alt", etq = "Altura (m)", tipo = "num", cant = "long", valor = 2 },
    { id = "alt0", etq = "H extremos", tipo = "num", cant = "long", valor = 0 },
    { id = "n", etq = "Paneles", tipo = "num", valor = 6 },
    { id = "carga", etq = "Cargado", tipo = "opcion", opciones = { "Inferior", "Superior" }, valor = 1 },
    { id = "w", etq = "w", tipo = "num", cant = "dist" },
  } },
  { id = "arco", nombre = "Arco", campos = {
    { id = "forma", etq = "Forma", tipo = "opcion", opciones = { "Parabólico", "Circular" }, valor = 1 },
    { id = "luz", etq = "Luz (m)", tipo = "num", cant = "long", valor = 12 },
    { id = "flecha", etq = "Flecha (m)", tipo = "num", cant = "long", valor = 3 },
    { id = "n", etq = "Tramos", tipo = "num", valor = 8 },
    { id = "ap", etq = "Apoyos", tipo = "opcion", valor = 2,
      opciones = { "Empotrado", "Biarticulado", "Triarticulado" } },
    { id = "w", etq = "w horiz.", tipo = "num", cant = "dist" },
  } },
}

function T.buscar(id)
  for i = 1, #T.lista do
    if T.lista[i].id == id then return T.lista[i] end
  end
  return nil
end

local function num(v) return type(v) == "number" and v == v and v > -math.huge and v < math.huge end
local function fmt(v) return (string.format("%.4g", v)) end

-- ------------------------------------------------------------------ listas
local function decimal(s)
  if s:match("^%d+%.?%d*$") or s:match("^%.%d+$") then return tonumber(s) end
  return nil
end

-- "5, 6 5" separados por coma, punto y coma o espacio (decimales con punto); "3@5" = 5, 5, 5
-- los numeros del texto van en la longitud vigente (LG); devuelve metros
local function med(m) return fmt(m * LG.f) .. " " .. LG.u end
function T.leer_lista(texto, nombre)
  nombre = nombre or "Lista"
  if type(texto) == "number" then texto = fmt(texto) end
  if type(texto) ~= "string" then return nil, nombre .. ": escriba las medidas" end
  texto = texto:gsub("%s*@%s*", "@")
  local out = {}
  for item in texto:gmatch("[^,;%s]+") do
    local rep, val = 1, item
    local a, b = item:match("^([^@]*)@(.*)$")
    if a then
      rep, val = decimal(a), b
      if not rep or rep < 1 or rep ~= floor(rep) then
        return nil, nombre .. ": en '" .. item .. "' va un entero antes de @ (3@5)"
      end
    elseif item:find("[xX*]") then
      return nil, nombre .. ": para repetir use @ (3@5)"
    end
    if val:sub(1, 1) == "-" or val:sub(1, 3) == "\226\136\146" then
      return nil, nombre .. ": las medidas deben ser positivas"
    end
    local v = decimal(val)
    if not v then return nil, nombre .. ": '" .. item .. "' no es un número" end
    v = v / LG.f
    if v < MIN_L * (1 - 1e-9) then return nil, nombre .. ": cada medida debe ser al menos " .. med(MIN_L) end
    if v > MAX_L * (1 + 1e-9) then return nil, nombre .. ": cada medida debe ser como máximo " .. med(MAX_L) end
    if #out + rep > T.MAX_ITEMS then return nil, nombre .. ": máximo " .. T.MAX_ITEMS .. " medidas" end
    for _ = 1, rep do out[#out + 1] = v end
  end
  if #out == 0 then return nil, nombre .. ": escriba al menos una medida" end
  return out
end

-- ------------------------------------------------------------- construccion
local function nodo(m, x, y)
  m.nodos[#m.nodos + 1] = { x = x, y = y }
  return #m.nodos
end

local function barra(m, p, i, j, tipo)
  local b = { ni = i, nj = j, tipo = tipo or "portico", E = p.E, A = p.A, I = p.I,
              rot_i = false, rot_j = false, cargas = {},
              rel = p.rel, EI = p.EI, sec = p.sec, h = p.h, mat = p.mat }
  m.barras[#m.barras + 1] = b
  return b
end

local function apoyo(m, i, ux, uy, rz)
  m.nodos[i].apoyo = { ux = ux, uy = uy, rz = rz, kx = 0, ky = 0, kr = 0, dx = 0, dy = 0, drz = 0 }
end
local function empotrado(m, i) apoyo(m, i, true, true, true) end
local function articulado(m, i) apoyo(m, i, true, true, false) end
local function rodillo(m, i) apoyo(m, i, false, true, false) end

-- carga uniforme hacia abajo (w > 0) por unidad de longitud de barra
local function uniforme(b, L, w)
  if w ~= 0 then b.cargas[#b.cargas + 1] = { t = "w", a = 0, b = L, w1 = -w, w2 = -w, dir = "GY" } end
end

local function campo_num(v, id, nombre)
  local x = v[id]
  if not num(x) then return nil, nombre .. ": escriba un número" end
  return x
end

local function longitud(v, id, nombre)
  local x, msg = campo_num(v, id, nombre)
  if not x then return nil, msg end
  if x < MIN_L or x > MAX_L then return nil, nombre .. " debe estar entre " .. med(MIN_L) .. " y " .. med(MAX_L) end
  return x
end

local function entero(v, id, nombre, lo, hi)
  local x = v[id]
  if not num(x) or x ~= floor(x) or x < lo or x > hi then
    return nil, nombre .. ": entero de " .. lo .. " a " .. hi
  end
  return x
end

local G = {}

function G.viga(v, p)
  local luces, msg = T.leer_lista(v.luces, "Luces")
  if not luces then return nil, msg end
  local vi, vd = v.vi, v.vd
  if not (num(vi) and num(vd)) or vi < 0 or vd < 0 then return nil, "Los volados deben ser 0 o positivos" end
  if (vi > 0 and vi < MIN_L) or (vd > 0 and vd < MIN_L) or vi > MAX_L or vd > MAX_L then
    return nil, "Volado fuera de rango (" .. med(MIN_L) .. " a " .. med(MAX_L) .. ")"
  end
  local tramos = {}
  if vi > 0 then tramos[1] = vi end
  for i = 1, #luces do tramos[#tramos + 1] = luces[i] end
  if vd > 0 then tramos[#tramos + 1] = vd end

  local m = { ver = 1, nodos = {}, barras = {} }
  local x = 0
  nodo(m, 0, 0)
  for i = 1, #tramos do
    x = x + tramos[i]
    nodo(m, x, 0)
    uniforme(barra(m, p, i, i + 1), tramos[i], v.w)
  end
  local a = (vi > 0) and 2 or 1                 -- nodos de apoyo extremos
  local z = a + #luces
  local ext = { [1] = articulado, [2] = rodillo, [3] = empotrado }
  local interior = { [1] = rodillo, [2] = articulado, [3] = empotrado }
  if ext[v.ini] then ext[v.ini](m, a) end
  if ext[v.fin] then ext[v.fin](m, z) end
  for i = a + 1, z - 1 do interior[v.int](m, i) end

  local fija_x, n_uy, giro = false, 0, false
  for i = 1, #m.nodos do
    local ap = m.nodos[i].apoyo
    if ap then
      if ap.ux then fija_x = true end
      if ap.uy then n_uy = n_uy + 1 end
      if ap.rz then giro = true end
    end
  end
  if n_uy == 0 then return nil, "Inestable: la viga no tiene apoyos" end
  if not fija_x then return nil, "Inestable: falta un apoyo articulado o empotrado (fija en X)" end
  if n_uy < 2 and not giro then return nil, "Inestable: con un solo apoyo debe ser empotrado" end
  return m
end

function G.portico(v, p)
  local vanos, msg = T.leer_lista(v.vanos, "Vanos")
  if not vanos then return nil, msg end
  local pisos
  pisos, msg = T.leer_lista(v.pisos, "Pisos")
  if not pisos then return nil, msg end
  local nx, ny = #vanos + 1, #pisos + 1
  if nx * ny > T.MAX_NODOS then
    return nil, "Demasiados nodos (" .. nx * ny .. "): máximo " .. T.MAX_NODOS
  end
  local m = { ver = 1, nodos = {}, barras = {} }
  local y = 0
  for j = 1, ny do                              -- por niveles, de izquierda a derecha
    local x = 0
    for i = 1, nx do
      nodo(m, x, y)
      x = x + (vanos[i] or 0)
    end
    y = y + (pisos[j] or 0)
  end
  local function id(i, j) return (j - 1) * nx + i end
  for j = 2, ny do
    for i = 1, nx do barra(m, p, id(i, j - 1), id(i, j)) end
    for i = 1, nx - 1 do uniforme(barra(m, p, id(i, j), id(i + 1, j)), vanos[i], v.w) end
  end
  for i = 1, nx do
    if v.base == 2 then articulado(m, i) else empotrado(m, i) end
  end
  return m
end

-- Cargas nodales de una carga uniforme w (por m horizontal) sobre los nodos `ids` (ordenados en x)
local function cargar_cordon(m, ids, w)
  if w == 0 then return end
  for k = 1, #ids do
    local n = m.nodos[ids[k]]
    local a = ids[k - 1] and m.nodos[ids[k - 1]].x or n.x
    local c = ids[k + 1] and m.nodos[ids[k + 1]].x or n.x
    n.carga = { fx = 0, fy = -w * (c - a) / 2, mz = 0 }
  end
end

function G.cercha(v, p)
  local L, msg = longitud(v, "luz", "La luz")
  if not L then return nil, msg end
  local h
  h, msg = longitud(v, "alt", "La altura")
  if not h then return nil, msg end
  local warren = v.tipo == 3 or v.tipo == 4
  local n
  n, msg = entero(v, "n", "Paneles", 2, T.MAX_PANELES)
  if not n then return nil, msg end
  if not warren and n % 2 ~= 0 then return nil, "Pratt y Howe piden un número par de paneles" end
  local aguas = v.cordon == 2
  local h0 = h
  if aguas then
    if warren then return nil, "Warren solo con cordón superior plano" end
    h0 = v.alt0
    if not num(h0) or h0 < 0 then return nil, "H extremos debe ser 0 o positiva" end
    if h0 > 0 and h0 < MIN_L then return nil, "H extremos: 0 o al menos " .. med(MIN_L) end
    if h0 > h then return nil, "H extremos no puede pasar la altura central" end
  end

  local m = { ver = 1, nodos = {}, barras = {} }
  local a = L / n
  local function b(i, j) barra(m, p, i, j, "cercha") end
  local inf, sup = {}, {}           -- inf[i], sup[i] por posicion i (puede faltar sup en los extremos)
  local cinf, csup = {}, {}         -- cordones en orden de x
  if warren then
    for i = 0, n do
      inf[i] = nodo(m, i * a, 0)
      cinf[#cinf + 1] = inf[i]
      if v.tipo == 4 and i < n then cinf[#cinf + 1] = nodo(m, (i + 0.5) * a, 0) end
    end
    for i = 1, n do sup[i] = nodo(m, (i - 0.5) * a, h); csup[#csup + 1] = sup[i] end
    for k = 1, #cinf - 1 do b(cinf[k], cinf[k + 1]) end
    for i = 1, n - 1 do b(sup[i], sup[i + 1]) end
    for i = 1, n do
      b(inf[i - 1], sup[i]); b(sup[i], inf[i])
      if v.tipo == 4 then b(cinf[2 * i], sup[i]) end
    end
  else
    local half = n / 2
    -- con cordon plano, o que llega a cero, los extremos no llevan montante
    local i0 = (aguas and h0 > 0) and 0 or 1
    for i = 0, n do inf[i] = nodo(m, i * a, 0); cinf[#cinf + 1] = inf[i] end
    for i = i0, n - i0 do
      sup[i] = nodo(m, i * a, h0 + (h - h0) * min(i, n - i) / half)
      csup[#csup + 1] = sup[i]
    end
    for i = 0, n - 1 do b(inf[i], inf[i + 1]) end
    if i0 == 1 then b(inf[0], sup[1]); b(sup[n - 1], inf[n]) end
    for i = i0, n - i0 - 1 do b(sup[i], sup[i + 1]) end
    for i = i0, n - i0 do b(inf[i], sup[i]) end
    -- Diagonales: la orientacion de cada panel sale del signo del momento, respecto del cruce de los
    -- cordones, de lo que queda a la izquierda del corte (carga hacia abajo): Pratt = traccion.
    for i = i0, half - 1 do
      local baja = true           -- de sup[i] a inf[i+1], hacia el centro
      if h > h0 then baja = h0 * half * ((n - 1) / 2 - i) >= (h - h0) * i * (i + 1) / 2 end
      if v.tipo == 2 then baja = not baja end
      local j = n - i             -- panel simetrico
      if baja then b(sup[i], inf[i + 1]); b(sup[j], inf[j - 1])
      else b(inf[i], sup[i + 1]); b(inf[j], sup[j - 1]) end
    end
  end
  articulado(m, inf[0])
  rodillo(m, inf[n])
  local ids = cinf
  if v.carga == 2 then
    ids = {}
    if m.nodos[csup[1]].x > 1e-9 then ids[1] = inf[0] end
    for k = 1, #csup do ids[#ids + 1] = csup[k] end
    if m.nodos[csup[#csup]].x < L - 1e-9 then ids[#ids + 1] = inf[n] end
  end
  cargar_cordon(m, ids, v.w)
  return m
end

local function datos_arco(v)
  local L, msg = longitud(v, "luz", "La luz")
  if not L then return nil, msg end
  local f
  f, msg = longitud(v, "flecha", "La flecha")
  if not f then return nil, msg end
  local n
  n, msg = entero(v, "n", "Tramos", 2, T.MAX_TRAMOS)
  if not n then return nil, msg end
  if v.forma == 2 and f > L / 2 + 1e-9 then return nil, "Arco circular: la flecha no pasa de media luz" end
  if f > 5 * L then return nil, "La flecha no puede pasar de 5 veces la luz" end
  return L, f, n
end

function T.desvio(v)
  local L, f, n = datos_arco(v)
  if not L then return nil end
  if v.forma == 2 then
    local R = (L * L / 4 + f * f) / (2 * f)
    local t = asin(min(1, L / 2 / R))
    return R * (1 - cos(t / n))
  end
  return f / (n * n)
end

function G.arco(v, p)
  local L, f, n = datos_arco(v)
  if not L then return nil, f end
  if v.ap == 3 and n % 2 ~= 0 then return nil, "Triarticulado: use tramos pares (rótula en la clave)" end
  local m = { ver = 1, nodos = {}, barras = {} }
  local R, t
  if v.forma == 2 then
    R = (L * L / 4 + f * f) / (2 * f)
    t = asin(min(1, L / 2 / R))
    if f > R then t = math.pi - t end
  end
  for i = 0, n do
    local x, y
    if i == 0 then x, y = 0, 0
    elseif i == n then x, y = L, 0
    elseif v.forma == 2 then
      local ang = -t + 2 * t * i / n
      x, y = L / 2 + R * sin(ang), R * cos(ang) - (R - f)
    else
      x = L * i / n
      y = 4 * f * x * (L - x) / (L * L)
    end
    nodo(m, x, y)
  end
  for i = 1, n do
    local a, c = m.nodos[i], m.nodos[i + 1]
    local dx, dy = c.x - a.x, c.y - a.y
    local len = sqrt(dx * dx + dy * dy)
    local br = barra(m, p, i, i + 1)
    -- w por metro horizontal -> por metro de barra: w*|cos|
    uniforme(br, len, v.w * abs(dx) / len)
  end
  if v.ap == 1 then empotrado(m, 1); empotrado(m, n + 1)
  else articulado(m, 1); articulado(m, n + 1) end
  if v.ap == 3 then
    m.barras[n / 2].rot_j = true
    m.barras[n / 2 + 1].rot_i = true
  end
  return m
end

local P_DEF = { E = 2e8, A = 0.01, I = 1e-4 }

function T.generar(id, valores, props)
  local def = T.buscar(id)
  if not def then return nil, "Plantilla desconocida" end
  local v = {}
  for i = 1, #def.campos do
    local c = def.campos[i]
    local x = valores and valores[c.id]
    if x == nil then x = c.valor or 0 end
    if c.tipo == "opcion" and not c.opciones[x] then return nil, c.etq .. ": opción no válida" end
    v[c.id] = x
  end
  if not num(v.w) or abs(v.w) > 1e7 then return nil, "La carga debe ser un número razonable" end
  local m, msg = G[id](v, props or P_DEF)
  if not m then return nil, msg end
  if #m.nodos > T.MAX_NODOS then return nil, "Demasiados nodos: máximo " .. T.MAX_NODOS end
  -- red de seguridad para combinaciones de apoyos de la viga (las demas son estables por construccion)
  if id == "viga" then
    local cl = S.clasificar(m)
    if cl.tipo == "inestable" then return nil, "Inestable con esos apoyos" end
  end
  return m
end

return T
