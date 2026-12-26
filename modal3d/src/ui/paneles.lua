-- ui/paneles.lua - Dialogos de definicion y paneles de resultados.
local E = require("ui.estado")
local Z = require("ui.lienzo")
local C = require("ui.camara")
local D = require("ui.dialogo")
local W = require("ui.visor")
local U = require("ui.unidades")
local A = require("core.analisis")
local S = require("core.sismo")
local N = require("core.norma")
local V = require("core.vibra")
local L = require("core.lateral")
local R = require("core.memoria")
local M = require("core.modelo")
local P = {}
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local function K(c, v) return v * U.factor(c) end
local function I(c, v) return U.a_interna(c, v) end
local function et(s, c) return s .. " (" .. U.etiqueta(c) .. ")" end
local function cabu(s, c) return s .. " " .. U.etiqueta(c) end
local function num(id, e, v, a, b) return { id = id, etq = e, valor = v, min = a, max = b } end
local function opc(id, e, o, v) return { id = id, etq = e, tipo = "opcion", opciones = o, valor = v or 1 } end
local function txt(id, e, v) return { id = id, etq = e, tipo = "texto", valor = v, largo = 16 } end
local function cambiar(fn) E.guardar_paso(); fn(); E.cambio() end
local function nq(c, v, s) return U.num(v * U.factor(c), s or 4) end

function P.unidades() W.refrescar(); E.pintar() end

-- lista con Agregar al final
local function lista(titulo, t, desc, editar, sin_borrar)
  local it = {}
  for i = 1, #t do it[i] = desc(t[i], i) end
  it[#it + 1] = "+ Agregar"
  D.menu({ titulo = titulo, items = it, ancho = 280, elegir = function(i)
    if i > #t then return editar(nil) end
    if sin_borrar then return editar(i) end
    D.menu({ titulo = t[i].nom or titulo, items = { "Editar", "Duplicar", "Borrar" }, elegir = function(k)
      if k == 1 then editar(i)
      elseif k == 2 then cambiar(function() local c = E.copia(t[i]); if c.nom then c.nom = c.nom .. "b" end; t[#t + 1] = c end)
      else P.borrar_de(t, i) end
    end })
  end })
end
-- Borra una definicion si no se usa, y corre los indices
function P.borrar_de(t, i)
  local m, uso = E.m, 0
  local function corre(l, c) for _, q in ipairs(l) do if q[c] == i then uso = uso + 1 end end end
  if t == m.secs then corre(m.barras, "s") elseif t == m.esps then corre(m.laminas, "e") elseif t == m.mats then corre(m.secs, "mat"); corre(m.esps, "mat") end
  if uso > 0 then return D.aviso("Se usa en " .. uso .. " elemento(s). Cámbielos primero.", "No se borró") end
  if #t == 1 and t ~= m.combos then return D.aviso("Debe quedar al menos uno.", "No se borró") end
  cambiar(function()
    local function baja(l, c) for _, q in ipairs(l) do if q[c] and q[c] > i then q[c] = q[c] - 1 end end end
    if t == m.secs then baja(m.barras, "s") elseif t == m.esps then baja(m.laminas, "e") elseif t == m.mats then baja(m.secs, "mat"); baja(m.esps, "mat")
    elseif t == m.casos then
      for _, k in ipairs({ "cn", "cb", "ca" }) do
        local r = {}
        for _, q in ipairs(m[k]) do if q.c ~= i then if q.c > i then q.c = q.c - 1 end; r[#r + 1] = q end end
        m[k] = r
      end
      for _, q in ipairs(m.combos) do table.remove(q.f, i) end
      table.remove(m.masa, i); table.remove(m.pd.f, i)
    end
    table.remove(t, i)
  end)
end

function P.materiales()
  local t = E.m.mats
  lista("Materiales", t, function(q) return q.nom .. "   E = " .. nq("E", q.E) .. " " .. U.etiqueta("E") end, function(i)
    local o = i and t[i] or { nom = "Material " .. #t + 1, E = 2e7, nu = 0.2, g = 24 }
    local c = { txt("nom", "Nombre", o.nom), num("E", et("E", "E"), K("E", o.E), 1e-9), num("nu", "Poisson ν", o.nu, 0, 0.499), num("g", et("Peso γ", "peso"), K("peso", o.g), 0),
      num("fc", "o f'c (kgf/cm², 0 = no)", 0, 0) }
    D.form({ titulo = "Material", campos = c, aceptar = function(v)
      local En = I("E", v.E)
      if v.fc > 0 then En = 15100 * math.sqrt(v.fc) * 98.0665 end       -- E = 15100 raiz(f'c) kgf/cm2
      cambiar(function() t[i or #t + 1] = { nom = v.nom, E = En, nu = v.nu, g = I("peso", v.g) } end)
    end })
  end)
end

local FOR = { "rect", "circ", "I", "cajon", "tubo", "gen" }
local FORN = { "Rectangular", "Circular", "Perfil I", "Cajón", "Tubo circular", "Por propiedades" }
function P.secciones()
  local t = E.m.secs
  lista("Secciones", t, function(q) return q.nom .. "  (" .. E.m.mats[q.mat].nom .. ")" end, function(i)
    local function pedir(k)
      local o = i and t[i].forma == FOR[k] and t[i] or { nom = i and t[i].nom or "Sección " .. #t + 1, b = 0.3, h = 0.5, tf = 0.012, tw = 0.008, mat = 1, A = 0.1, I3 = 1e-3, I2 = 1e-3, J = 1e-3 }
      local mt = {}
      for q = 1, #E.m.mats do mt[q] = E.m.mats[q].nom end
      local c = { txt("nom", "Nombre", o.nom), opc("mat", "Material", mt, o.mat) }
      local function lg(id, e, def) c[#c + 1] = num(id, et(e, "canto"), K("canto", o[id] or def), 1e-6) end
      if k == 1 then lg("b", "Base b"); lg("h", "Peralte h")
      elseif k == 2 then lg("h", "Diámetro")
      elseif k == 5 then lg("h", "Diámetro"); lg("tw", "Espesor")
      elseif k == 6 then
        c[#c + 1] = num("A", et("A", "A"), K("A", o.A), 1e-9)
        for _, q in ipairs({ "I3", "I2", "J" }) do c[#c + 1] = num(q, et(q == "I3" and "I3 (principal)" or q, "I"), K("I", o[q]), 0) end
      else lg("b", "Ancho b"); lg("h", "Peralte h"); lg("tf", "Espesor de ala"); lg("tw", "Espesor de alma") end
      D.form({ titulo = FORN[k], campos = c, aceptar = function(v)
        local s = { nom = v.nom, mat = v.mat, forma = FOR[k] }
        for _, q in ipairs({ "b", "h", "tf", "tw" }) do if v[q] then s[q] = I("canto", v[q]) end end
        if k == 2 or k == 5 then s.b = s.h end
        if k == 6 then s.A = I("A", v.A); for _, q in ipairs({ "I3", "I2", "J" }) do s[q] = I("I", v[q]) end end
        if (k == 3 or k == 4) and (s.h <= 2 * s.tf or s.b <= s.tw * (k == 4 and 2 or 1)) or k == 5 and s.h <= 2 * s.tw then return "Los espesores no caben en la sección" end
        cambiar(function() t[i or #t + 1] = s end)
      end })
    end
    local k0 = 1
    if i then for q = 1, 6 do if FOR[q] == t[i].forma then k0 = q end end end
    D.menu({ titulo = "Forma de la sección", items = FORN, sel = k0, elegir = pedir })
  end)
end

function P.espesores()
  local t = E.m.esps
  lista("Espesores de losas y muros", t, function(q) return q.nom .. "   t = " .. nq("canto", q.t) .. " " .. U.etiqueta("canto") end, function(i)
    local o, mt = i and t[i] or { nom = "Lámina " .. #t + 1, t = 0.2, mat = 1 }, {}
    for q = 1, #E.m.mats do mt[q] = E.m.mats[q].nom end
    D.form({ titulo = "Espesor", campos = { txt("nom", "Nombre", o.nom), num("t", et("Espesor", "canto"), K("canto", o.t), 1e-6), opc("mat", "Material", mt, o.mat) }, aceptar = function(v)
      cambiar(function() t[i or #t + 1] = { nom = v.nom, t = I("canto", v.t), mat = v.mat } end)
    end })
  end)
end

function P.casos()
  local t = E.m.casos
  lista("Casos de carga", t, function(q) return q.nom .. ((q.pp or 0) ~= 0 and "   peso propio x " .. U.num(q.pp) or "") end, function(i)
    local o = i and t[i] or { nom = "Caso " .. #t + 1, pp = 0 }
    D.form({ titulo = "Caso de carga", campos = { txt("nom", "Nombre", o.nom), num("pp", "Factor de peso propio", o.pp or 0) }, aceptar = function(v)
      cambiar(function()
        t[i or #t + 1] = { nom = v.nom, pp = v.pp }
        if not i then for _, q in ipairs(E.m.combos) do q.f[#t] = 0 end; E.m.masa[#t] = 0; E.m.pd.f[#t] = 0 end
      end)
    end })
  end)
end

local function factores(titulo, f, nombre, fin, extra)
  local c = {}
  if nombre then c[1] = txt("nom", "Nombre", nombre) end
  for i = 1, #E.m.casos do c[#c + 1] = num(i, "Factor de " .. E.m.casos[i].nom, f[i] or 0) end
  for _, q in ipairs(extra or {}) do c[#c + 1] = q end
  D.form({ titulo = titulo, campos = c, aceptar = function(v)
    local r = {}
    for i = 1, #E.m.casos do r[i] = v[i] end
    return fin(r, v)
  end })
end
function P.combos()
  local t = E.m.combos
  local it = {}
  for i = 1, #t do
    local s = {}
    for k = 1, #E.m.casos do if (t[i].f[k] or 0) ~= 0 then s[#s + 1] = U.num(t[i].f[k]) .. " " .. E.m.casos[k].nom end end
    it[i] = t[i].nom .. ": " .. table.concat(s, " + ")
  end
  it[#it + 1] = "+ Agregar"
  it[#it + 1] = "Generar 1.4CP y 1.2CP + 1.6CT"
  D.menu({ titulo = "Combinaciones", items = it, ancho = 300, elegir = function(i)
    if i == #it then
      return cambiar(function()
        local a, b = {}, {}
        for k = 1, #E.m.casos do local pp = (E.m.casos[k].pp or 0) ~= 0 or k == 1; a[k], b[k] = pp and 1.4 or 0, pp and 1.2 or (k == 2 and 1.6 or 0) end
        E.m.combos = { { nom = "1.4CP", f = a }, { nom = "1.2CP+1.6CT", f = b } }
      end)
    end
    local function editar() factores("Combinación", t[i] and t[i].f or {}, t[i] and t[i].nom or "Comb " .. i, function(f, v) cambiar(function() t[i] = { nom = v.nom, f = f } end) end) end
    if not t[i] then return editar() end
    D.menu({ titulo = t[i].nom, items = { "Editar", "Borrar" }, elegir = function(k) if k == 1 then editar() else P.borrar_de(t, i) end end })
  end })
end
function P.masa()
  factores("Peso sísmico W = Σ factor · caso", E.m.masa, nil, function(f, v) cambiar(function() E.m.masa = f; E.m.sis.mz = v.mz == 2 or nil end) end,
    { opc("mz", "Masa vertical", { "no", "sí" }, E.m.sis.mz and 2 or 1) })
end
function P.pdelta()
  local p = E.m.pd
  factores("P-Delta: estado de gravedad", p.f, nil, function(f, v) cambiar(function() E.m.pd = { on = v.on == 2, f = f, cuerda = v.c == 2 } end) end,
    { opc("on", "Análisis", { "Lineal", "P-Delta" }, p.on and 2 or 1), opc("c", "Matriz geométrica", { "Consistente", "Cuerda (P/L)" }, p.cuerda and 2 or 1) })
end
function P.opciones()
  local m = E.m
  D.form({ titulo = "Opciones de cálculo", campos = { num("nm", "Número de modos", m.sis.nm or 12, 1, 30), opc("sc", "Deformación por cortante", { "Sí (Timoshenko)", "No (Euler)" }, m.sin_cortante and 2 or 1),
    opc("t", "Tipo de modelo", { "3D", "Plano XZ", "Parrilla XY" }, m.tipo == "XZ" and 2 or m.tipo == "XY" and 3 or 1) }, aceptar = function(v)
    cambiar(function() m.sis.nm = floor(v.nm); m.sin_cortante = v.sc == 2 or nil; m.tipo = ({ "3D", "XZ", "XY" })[v.t] end)
  end })
end

-- ejes "0, 5, 10" o "3x5" (3 vanos de 5)
local function leer_ejes(s)
  local r, x = {}, 0
  s = s:gsub(";", " "):gsub(",%s", " ")
  for p in s:gmatch("%S+") do
    local n, l = p:match("^(%d+)[xX*](.+)$")
    if n then
      l = D.parse_num(l)
      if not l or l <= 0 then return nil end
      if #r == 0 then r[1] = 0 end
      x = r[#r]
      for _ = 1, min(tonumber(n), 30) do x = x + l; r[#r + 1] = x end
    else
      local v = D.parse_num(p)
      if not v then return nil end
      r[#r + 1] = v
    end
  end
  if #r == 0 or #r > 40 then return nil end
  table.sort(r)
  for i = 1, #r do r[i] = I("long", r[i]) end
  return r
end
P.leer_ejes = leer_ejes
function P.ejes(H)
  local m = E.m
  local function s(t) local r = {}; for i = 1, #t do r[i] = nq("long", t[i], 5) end return table.concat(r, " ") end
  local z, d = {}, false
  for i = 1, #m.pisos do z[i] = m.pisos[i].z; d = d or m.pisos[i].d end
  local function tx(id, e, v) return { id = id, etq = et(e, "long"), tipo = "texto", valor = v, largo = 60 } end
  D.form({ titulo = "Ejes y pisos (ej.: 0 5 10  o  3x5)", campos = { tx("x", "Ejes X", s(m.ejes.x)), tx("y", "Ejes Y", s(m.ejes.y)), tx("z", "Cotas de pisos", s(z)), opc("d", "Pisos rígidos", { "no", "sí" }, d and 2 or 1) }, aceptar = function(v)
    local x, y, zz = leer_ejes(v.x), leer_ejes(v.y), v.z:match("%S") and leer_ejes(v.z) or {}
    if not x or not y or not zz then return "Escriba números separados por espacios" end
    local pi = {}
    for i = 1, #zz do if zz[i] > 1e-6 then pi[#pi + 1] = { z = zz[i], d = v.d == 2 } end end
    cambiar(function() m.ejes, m.pisos = { x = x, y = y }, pi end)
    H.encuadrar()
  end })
end

-- ------------------------------------------------------------ norma y sismo
local function texto_norma()
  local c = E.m.sis
  if c.norma == "CSCR" then
    local d = N.datos(c, #E.m.pisos)
    return { "Código Sísmico de Costa Rica 2010 (rev. 2014):", "Zona " .. N.zonas[c.zona] .. ", sitio " .. N.sitios[c.sitio] .. ": aef = " .. d.aef .. " g;  I = " .. d.I .. ";  tipo " .. N.sistemas[c.sistema or 1][1]:lower() .. ": μ = " .. c.mu .. ", SR = " .. d.SR,
      "C = aef · I · FED / SR [5-1], con FED de la tabla E." .. (c.zona - 1) * 4 + c.sitio .. " según T y μ.", "Deriva: Δi = α · μ · SR · Δe, α = " .. d.alfa .. "; límite Δi/h = " .. d.lim .. " (tabla 7.2)." }
  end
  return { "Espectro propio, interpolado en la tabla T - Sa/g." }
end
local function tabla_espectro()
  D.menu({ titulo = "Tabla T - Sa/g", items = { "Ver y editar puntos...", "Plataforma y ramas...", "Leer de listas t y sa" }, elegir = function(k)
    local c = E.m.sis
    if k == 1 then
      local ca = {}
      for i = 1, 12 do local q = c.tabla[i]; ca[2 * i - 1] = txt(2 * i - 1, "T" .. i .. " (s)", q and U.num(q[1]) or ""); ca[2 * i] = txt(2 * i, "Sa" .. i .. " / g", q and U.num(q[2]) or "") end
      D.form({ titulo = "Puntos del espectro (vacío = no se usa)", campos = ca, aceptar = function(v)
        local t = {}
        for i = 1, 12 do
          local a, b = D.parse_num(v[2 * i - 1]), D.parse_num(v[2 * i])
          if a and b then t[#t + 1] = { a, b } elseif a or b then return "Falta T o Sa en el punto " .. i end
        end
        if #t < 2 then return "Hacen falta al menos dos puntos" end
        for i = 1, #t do if t[i][1] < 0 or t[i][2] <= 0 or (i > 1 and t[i][1] <= t[i - 1][1]) then return "T debe crecer y Sa ser positiva" end end
        cambiar(function() c.tabla, c.norma = t, "tabla" end)
      end })
    elseif k == 2 then
      D.form({ titulo = "Sa = a0 a Sa máx, plataforma, 1/T y 1/T²", campos = { num("a", "Sa/g en T = 0", 0.4, 1e-6), num("s", "Sa/g de la plataforma", 1, 1e-6), num("t0", "T0 (s)", 0.12, 1e-3), num("ts", "Ts (s)", 0.6, 1e-3), num("tl", "TL (s)", 4, 1e-2), num("r", "Dividir entre R", 1, 1e-3) }, aceptar = function(v)
        if not (v.t0 < v.ts and v.ts < v.tl) then return "Debe cumplirse T0 < Ts < TL" end
        local t = { { 0, v.a / v.r }, { v.t0, v.s / v.r }, { v.ts, v.s / v.r } }
        for i = 1, 10 do local T = v.ts * (v.tl / v.ts) ^ (i / 10); t[#t + 1] = { T, v.s * v.ts / T / v.r } end
        for i = 1, 4 do local T = v.tl * (1 + i / 2); t[#t + 1] = { T, v.s * v.ts * v.tl / T ^ 2 / v.r } end
        cambiar(function() c.tabla, c.norma = t, "tabla" end)
      end })
    else
      local ok, a, b = pcall(function() return var.recall("t"), var.recall("sa") end)
      if not ok or type(a) ~= "table" or type(b) ~= "table" or #a ~= #b or #a < 2 then return D.aviso("Defina en este problema las listas t y sa, del mismo tamaño (T en segundos, Sa en g).", "No se leyó") end
      local t = {}
      for i = 1, #a do
        if type(a[i]) ~= "number" or type(b[i]) ~= "number" or (i > 1 and a[i] <= a[i - 1]) then return D.aviso("Las listas deben ser numéricas y t creciente.", "No se leyó") end
        t[i] = { a[i], b[i] }
      end
      cambiar(function() c.tabla, c.norma = t, "tabla" end)
    end
  end })
end
function P.ver_espectro()
  local sa, y = E.sa(), {}
  for i = 0, 200 do y[i + 1] = sa(i * 0.015) end
  local ma = {}
  if E.mod then for k = 1, min(3, E.mod.n) do if E.mod.T[k] < 3 then ma[k] = { E.mod.T[k], sa(E.mod.T[k]), "T" .. k } end end end
  W.abrir({ titulo = "Espectro de diseño", pest = { { nom = "Gráfica", graf = function() return { dx = 0.015, y = y, ex = "T (s)", ey = "Sa / g", marcas = ma } end },
    { nom = "Tabla", bloques = function()
      local t, x = texto_norma(), {}
      for i = 0, 40 do local T = i <= 20 and i * 0.05 or 1 + (i - 20) * 0.1; x[i + 1] = { U.num(T), U.num(sa(T), 4) } end
      t[#t + 1] = { cab = { "T (s)", "Sa / g" }, filas = x }
      return t
    end } } })
end
function P.norma()
  local c = E.m.sis
  local it = { "Código Sísmico de Costa Rica 2010...", "Espectro propio T - Sa/g...", "Combinación modal y derivas...", "Ver el espectro" }
  D.menu({ titulo = "Espectro: " .. (c.norma == "CSCR" and "Costa Rica 2010" or "propio"), items = it, ancho = 280, elegir = function(i)
    if i == 1 then
      local mu, us, si, k = {}, {}, {}, 1
      for q, v in ipairs(N.sistemas) do si[q] = "Tipo " .. v[1]:lower() end
      for q, v in ipairs(N.mus) do mu[q] = tostring(v); if v == c.mu then k = q end end
      for q, v in ipairs(N.usos) do us[q] = v[1] .. ", I = " .. v[2] end
      D.form({ titulo = "Costa Rica 2010 (rev. 2014)", campos = { opc("z", "Zona sísmica", N.zonas, c.zona), opc("s", "Sitio", N.sitios, c.sitio), opc("t", "Sistema", si, c.sistema or 1), opc("m", "Ductilidad global μ", mu, k), opc("u", "Categoría", us, c.uso) },
        aceptar = function(v)
          local mx = N.sistemas[v.t].mu
          if N.mus[v.m] > mx then return "Tabla 4.3: μ máxima " .. mx .. " para este sistema" end
          cambiar(function() c.norma, c.zona, c.sitio, c.sistema, c.mu, c.uso = "CSCR", v.z, v.s, v.t, N.mus[v.m], v.u end)
        end })
    elseif i == 2 then tabla_espectro()
    elseif i == 3 then
      D.form({ titulo = "Combinación modal y derivas", campos = { opc("co", "Combinación", { "CQC", "SRSS" }, c.comb == "SRSS" and 2 or 1), num("xi", "Amortiguamiento ξ", c.xi, 0, 0.5), num("nm", "Número de modos", c.nm, 1, 30), num("vm", "V mínimo / W (0 = no)", c.vmin, 0, 1), num("fd", "Factor de deriva (espectro propio)", c.fd, 0), num("li", "Límite de deriva (espectro propio)", c.lim, 1e-5) },
        aceptar = function(v) cambiar(function() c.comb, c.xi, c.nm, c.vmin, c.fd, c.lim = v.co == 2 and "SRSS" or "CQC", v.xi, floor(v.nm), v.vm, v.fd, v.li end) end })
    else P.ver_espectro() end
  end })
end

local function filas_pisos(ps, fd, lim)
  local x = {}
  for i = #ps, 1, -1 do
    local p = ps[i]
    local mal = p.der * fd > lim
    x[#x + 1] = { "P" .. i, nq("long", p.h), nq("desp", p.u), string.format("%.5f", p.der), string.format("%.5f", p.der * fd), mal and "NO" or "cumple", mal = mal }
  end
  return { cab = { "Piso", cabu("h", "long"), cabu("u", "desp"), "Δe/h", "Δi/h", "límite " .. U.num(lim) }, filas = x }
end
function P.pisos(H)
  if E.m.tipo == "XY" then return D.aviso("Una parrilla no tiene pisos.") end
  E.lanzar("Análisis", E.f_sismo, function(r)
    local c, fd = E.m.sis, E.fd()
    local function der(d) return function()
      if #r[d].pisos == 0 then return { "Defina los pisos en Modelo, Ejes y pisos." } end
      return { filas_pisos(r[d].pisos, fd, E.lim()), "Δi/h = " .. U.num(fd) .. " · Δe/h. " .. (c.norma == "CSCR" and "Límite de la tabla 7.2." or "El límite se cambia en Espectro y norma.") }
    end end
    local function pe(d) return { nom = "Derivas " .. (d == 1 and "X" or "Y"), bloques = der(d) } end
    local pes = { pe(1) }
    if E.m.tipo == "3D" then pes[2] = pe(2) end
    pes[#pes + 1] = { nom = "Cortantes", bloques = function()
      local x = {}
      for i = #r.niv, 1, -1 do x[#x + 1] = { "P" .. i, nq("fuerza", r[1].pisos[i].V), nq("fuerza", r[2].pisos[i].V) } end
      return { { cab = { "Piso", cabu("Vx", "fuerza"), cabu("Vy", "fuerza") }, filas = x },
        "Peso de los pisos W = " .. U.txt("fuerza", r[1].W, 5), "Vx basal = " .. U.txt("fuerza", r[1].V * r[1].f, 5) .. string.format("  (%.2f %% de W)", 100 * r[1].V * r[1].f / r[1].W),
        r[2].W > 0 and "Vy basal = " .. U.txt("fuerza", r[2].V * r[2].f, 5) .. string.format("  (%.2f %% de W)", 100 * r[2].V * r[2].f / r[2].W) or "",
        (r[1].f > 1 or r[2].f > 1) and "Escalado al cortante mínimo: x " .. U.num(r[1].f) .. " y x " .. U.num(r[2].f) or "" }
    end }
    pes[#pes + 1] = { nom = "Modos", bloques = R.modal(E.an, E.mod)[2].bloques }
    W.abrir({ titulo = "Sismo espectral por pisos", pest = pes })
  end)
end

function P.estatico(H)
  if E.m.tipo == "XY" then return D.aviso("Una parrilla no tiene sismo horizontal.") end
  D.form({ titulo = "Sismo estático equivalente", campos = { num("C", "C = V/W (0 = del espectro)", 0, 0, 5), num("T", "T para el espectro (0 = Rayleigh)", 0, 0), num("e", "Excentricidad accidental", 0.05, 0, 0.5), num("k", "Exponente de la altura", 1, 0.5, 2) }, aceptar = function(v)
    E.lanzar("Análisis", E.f_estatico, function(an)
      E.estat, E.estat_d = {}, v
      local x = {}
      for d = 1, E.m.tipo == "3D" and 2 or 1 do
        local s = S.estatico(an, 1, d, 0, v.k)
        if not s then return D.aviso("No hay masa sobre la base: revise la masa sísmica.", "No se calculó") end
        local W_ = 0
        for i = 1, #s.W do W_ = W_ + s.W[i] end
        local T = v.T > 0 and v.T or s.T
        local Cs = v.C > 0 and v.C or E.sa()(T)
        E.estat[d] = S.estatico(an, Cs * W_, d, v.e, v.k)
        x[d] = { C = Cs, T = T, W = W_ }
      end
      local pes = {}
      for d = 1, #E.estat do
        pes[d] = { nom = "Dirección " .. (d == 1 and "X" or "Y"), bloques = function()
          local q, y, w = E.estat[d], {}, x[d]
          for i = #q.pisos, 1, -1 do y[#y + 1] = { "P" .. i, nq("fuerza", q.W[i]), nq("long", q.pisos[i].z), nq("fuerza", q.F[i]), nq("fuerza", q.pisos[i].V) } end
          return { "T = " .. U.num(w.T) .. " s    C = " .. U.num(w.C) .. "    W = " .. U.txt("fuerza", w.W, 5), "V = C·W = " .. U.txt("fuerza", w.C * w.W, 5) .. ";   Fi = V·Wi·hi^k / Σ Wj·hj^k",
            { cab = { "Piso", cabu("W", "fuerza"), cabu("z", "long"), cabu("F", "fuerza"), cabu("V", "fuerza") }, filas = y }, filas_pisos(q.pisos, E.fd(), E.lim()), "ENTER: ver la deformada y los diagramas" }
        end }
      end
      W.abrir({ titulo = "Sismo estático", pest = pes, al_enter = function() local d = W.activo().sel; W.cerrar(); H.ver_res({ que = "def", fuente = "est", d = d }) end })
    end)
  end })
end

function P.lateral(H)
  if E.m.tipo ~= "3D" then return D.aviso("La rigidez lateral se calcula en modelos 3D con pisos rígidos.") end
  E.lanzar("Rigidez lateral", function()
    local an, e = E.f_estatico()
    if not an then return nil, e end
    an.M = an.M or require("core.modal").masa(an)
    return L.edificio(E.m, an)
  end, function(ed) W.abrir({ titulo = "Rigidez lateral del edificio", pest = R.lateral(ed) }) end)
end

-- ------------------------------------------------------------ vibraciones
local ag
function P.acelerograma(fin)
  D.menu({ titulo = "Acelerograma", items = { "Registro artificial...", "Leer la lista ag...", ag and "Usar el cargado: " .. ag.nom or "(no hay uno cargado)" }, ancho = 280, elegir = function(i)
    if i == 3 then if ag then fin(ag) end return end
    if i == 1 then
      D.form({ titulo = "Registro artificial (no es un sismo real)", campos = { num("p", "PGA (g)", 0.3, 1e-4, 5), num("d", "Duración (s)", 12, 1, 60), num("t", "Δt (s)", 0.02, 0.002, 0.1) }, aceptar = function(v)
        if v.d / v.t > 3000 then return "Más de 3000 puntos: aumente Δt" end
        ag = V.sintetico(v.p, v.d, v.t); fin(ag)
      end })
    else
      D.form({ titulo = "Lista ag de este problema", campos = { num("t", "Δt (s)", 0.02, 1e-4, 1), opc("u", "Unidad", { "g", "m/s²", "cm/s² (gal)" }), num("e", "Factor de escala", 1) }, aceptar = function(v)
        local ok, a = pcall(function() return var.recall("ag") end)
        if not ok or type(a) ~= "table" or #a < 3 then return "No hay una lista ag en este problema" end
        if #a > 4000 then return "La lista tiene más de 4000 puntos" end
        local r, f = {}, v.e / ({ 1, 9.81, 981 })[v.u]
        for k = 1, #a do if type(a[k]) ~= "number" then return "La lista ag tiene valores no numéricos" end; r[k] = a[k] * f end
        ag = { a = r, dt = v.t, nom = "lista ag" }; fin(ag)
      end })
    end
  end })
end
local function bloque_calidad(g)
  local q = V.calidad(g)
  return { { t = "Control del registro (" .. g.nom .. ")" }, q.n .. " puntos, Δt = " .. U.num(g.dt) .. " s, duración " .. U.num(q.dur) .. " s", "PGA = " .. U.num(q.pga) .. " g en t = " .. U.num(q.tpga) .. " s", "PGV = " .. U.num(100 * q.pgv) .. " cm/s;  velocidad final = " .. U.num(100 * q.vf) .. " cm/s",
    "Intensidad de Arias = π/(2g)·∫a²dt = " .. U.num(q.arias) .. " m/s", "Duración significativa D5-95 = " .. U.num(q.d595) .. " s (de " .. U.num(q.t5) .. " a " .. U.num(q.t95) .. " s)",
    abs(q.vf) > 0.2 * q.pgv and "Aviso: la velocidad final no vuelve a cero; conviene corregir la línea base." or "" }
end

function P.historia(H)
  if E.m.tipo == "XY" then return D.aviso("Una parrilla no tiene sismo horizontal.") end
  P.acelerograma(function(g)
    D.form({ titulo = "Tiempo-historia modal", campos = { opc("d", "Dirección", E.m.tipo == "3D" and { "X", "Y" } or { "X" }), num("xi", "Amortiguamiento ξ", E.m.sis.xi, 0, 0.5) }, aceptar = function(v)
      E.lanzar("Tiempo-historia", function()
        local mod, e = E.f_modal()
        if not mod then return nil, e end
        E.th = V.historia(E.an, mod, g, v.xi, v.d, E.paso)
        return E.th
      end, function(h) P.ver_historia(H) end)
    end })
  end)
end
function P.ver_historia(H)
  local h = E.th
  local np = #h.niv
  if np == 0 then return D.aviso("Defina los pisos en Modelo, Ejes y pisos.") end
  P.piso_th = min(P.piso_th or np, np)
  local i = P.piso_th
  local function g(que, e, u, k) return function() return { dx = h.dt, y = V.piso(h, i, que), ex = "t (s)", ey = e, k = k or U.factor(u) } end end
  local pest = { { nom = "Suelo", graf = function() return { dx = h.dt, y = h.g.a, ex = "t (s)", ey = "ag (g)" } end },
    { nom = "u", graf = g("u", "Desplazamiento P" .. i .. " (" .. U.etiqueta("desp") .. ")", "desp") }, { nom = "Deriva", graf = g("der", "Deriva P" .. i .. " (Δ/h)", nil, 1) },
    { nom = "V", graf = g("V", "Cortante P" .. i .. " (" .. U.etiqueta("fuerza") .. ")", "fuerza") }, { nom = "a", graf = g("a", "Aceleración absoluta P" .. i .. " (g)", nil, 1) },
    { nom = "Máximos", bloques = function()
      local x = {}
      for p = np, 1, -1 do
        local r = { "P" .. p }
        for _, q in ipairs({ { "u", "desp" }, { "der" }, { "V", "fuerza" }, { "a" } }) do
          local m, k = V.maximo(V.piso(h, p, q[1]))
          r[#r + 1] = q[1] == "der" and string.format("%.5f", abs(m)) or U.num(abs(m) * (q[2] and U.factor(q[2]) or 1), 4)
          r[#r + 1] = U.num((k - 1) * h.dt, 4)
        end
        x[#x + 1] = r
      end
      return { { cab = { "Piso", cabu("u", "desp"), "t", "Δ/h", "t", cabu("V", "fuerza"), "t", "a (g)", "t" }, filas = x }, h.mod.n .. " modos, " .. h.n .. " pasos, ξ = " .. U.num(h.xi) .. ". Integración exacta por modo.", h.aviso and "Aviso: " .. h.aviso or "" }
    end }, { nom = "Registro", bloques = function() return bloque_calidad(h.g) end } }
  W.abrir({ titulo = "Tiempo-historia " .. (h.d == 1 and "X" or "Y") .. ", piso " .. i, pest = pest, sel = 2, pie = "TAB: pestaña  ENTER: otro piso o animar  izq/der: leer valor  ESC", al_enter = function()
    local it = {}
    for p = 1, np do it[p] = "Piso " .. p end
    it[np + 1] = "Animar el edificio"
    local s = W.activo().sel
    D.menu({ titulo = "Ver", items = it, sel = i, elegir = function(k)
      if k <= np then P.piso_th = k; P.ver_historia(H); W.activo().sel = s
      else
        W.cerrar()
        H.salto = max(1, floor(0.08 / h.dt))
        H.animar_th()
      end
    end })
  end })
end

function P.gdl()
  local o = P.gdl_o or { m = 10, k = 1000, xi = 0.05, u0 = 0.01, v0 = 0, carga = 1, P0 = 10, wf = 8, td = 0.5, dt = 0.01, tf = 5 }
  D.form({ titulo = "Vibración de 1 GDL (kN, m, s)", campos = { num("m", "Masa m (kN·s²/m)", o.m, 1e-9), num("k", "Rigidez k (kN/m)", o.k, 1e-9), num("xi", "Amortiguamiento ξ", o.xi, 0, 0.99), num("u0", "u inicial (m)", o.u0), num("v0", "v inicial (m/s)", o.v0), opc("carga", "Carga", V.cargas, o.carga), num("P0", "P0 (kN)", o.P0), num("wf", "wf (rad/s)", o.wf, 0), num("td", "Duración del pulso (s)", o.td, 1e-4), num("dt", "Δt (s)", o.dt, 1e-5), num("tf", "Tiempo total (s)", o.tf, 1e-3) }, aceptar = function(v)
    local function ver()
      local r, e = V.un_gdl(v)
      if not r then return e end
      P.gdl_o = v
      local function g(t, e2, k) return function() return { dx = r.dt, y = t, ex = "t (s)", ey = e2, k = k } end end
      local pest = { { nom = "u(t)", graf = g(r.u, "u (mm)", 1000) }, { nom = "v(t)", graf = g(r.v, "v (m/s)") }, { nom = "a(t)", graf = g(r.a, "a (m/s²)") }, { nom = "p(t)", graf = g(r.p, "p (kN)") },
        { nom = "Tabla", bloques = function()
          local x, s = {}, max(1, floor(#r.u / 100))
          for i = 1, #r.u, s do x[#x + 1] = { U.num((i - 1) * r.dt), U.num(r.p[i]), string.format("%.6f", r.u[i]), U.num(r.v[i]), U.num(r.a[i]) } end
          return { { cab = { "t", "p", "u (m)", "v", "a" }, filas = x } }
        end }, R.gdl(v, r)[1] }
      W.abrir({ titulo = "Vibraciones, 1 GDL", pest = pest })
    end
    if v.carga == 7 then P.acelerograma(function(g) v.ag = g; ver() end) return end
    return ver()
  end })
end
function P.corte()
  D.form({ titulo = "Edificio de corte (kN, m, s)", campos = { num("n", "Pisos", P.corte_n or 3, 1, 10) }, aceptar = function(v)
    local n = floor(v.n)
    local c, o = {}, P.corte_o or {}
    for i = 1, n do c[2 * i - 1] = num(2 * i - 1, "m" .. i .. " (kN·s²/m)", o[2 * i - 1] or 50, 1e-9); c[2 * i] = num(2 * i, "k" .. i .. " (kN/m)", o[2 * i] or 50000, 1e-9) end
    D.form({ titulo = "Masas y rigideces, de abajo hacia arriba", campos = c, aceptar = function(w)
      P.corte_n, P.corte_o = n, w
      local ms, ks = {}, {}
      for i = 1, n do ms[i], ks[i] = w[2 * i - 1], w[2 * i] end
      W.abrir({ titulo = "Edificio de corte", pest = R.corte(V.corte(ms, ks)) })
    end })
  end })
end

-- ------------------------------------------------------------ tablas
function P.tablas(H)
  local n = #E.m.casos + #E.m.combos
  H.con_analisis(function()
    local c = min(Z.r and Z.r.c or Z.caso, n)
    local est = Z.estado({ fuente = "caso", c = c })
    local an, m = E.an, E.m
    local pest = { { nom = "Desplaz.", bloques = function()
        local x = {}
        for i = 1, #m.nudos do
          local u = A.desp(an, est, i)
          x[i] = { i, nq("desp", u[1]), nq("desp", u[2]), nq("desp", u[3]), nq("giro", u[4]), nq("giro", u[5]), nq("giro", u[6]) }
        end
        return { "Desplazamientos en " .. U.etiqueta("desp") .. " y giros en " .. U.etiqueta("giro"), { cab = { "Nudo", "ux", "uy", "uz", "rx", "ry", "rz" }, filas = x } }
      end }, { nom = "Reacciones", bloques = function()
        local x, r, s = {}, A.reacciones(an, est), { 0, 0, 0 }
        for i = 1, #m.nudos do
          if r[i] then
            local q = { i }
            for d = 1, 6 do q[d + 1] = nq(d < 4 and "fuerza" or "momento", abs(r[i][d]) < 1e-7 and 0 or r[i][d]) end
            for d = 1, 3 do s[d] = s[d] + r[i][d] end
            x[#x + 1] = q
          end
        end
        for d = 1, 3 do if abs(s[d]) < 1e-7 then s[d] = 0 end end
        x[#x + 1] = { "Suma", nq("fuerza", s[1]), nq("fuerza", s[2]), nq("fuerza", s[3]) }
        return { "Fuerzas en " .. U.etiqueta("fuerza") .. " y momentos en " .. U.etiqueta("momento"), { cab = { "Nudo", "Rx", "Ry", "Rz", "Mx", "My", "Mz" }, filas = x } }
      end }, { nom = "Barras", bloques = function()
        local x = {}
        for i = 1, #an.barras do
          local rb = A.barra(an, est, i)
          for k, q in ipairs({ 0, rb.L / 2, rb.L }) do
            local e = { A.esf(rb, q, k == 3) }
            x[#x + 1] = { k == 1 and i or "", nq("long", q + rb.bi, 3), nq("fuerza", e[1]), nq("fuerza", e[2]), nq("fuerza", e[3]), nq("momento", e[4]), nq("momento", e[5]), nq("momento", e[6]) }
          end
        end
        return { "Inicio, centro y final de cada barra (" .. U.etiqueta("fuerza") .. ", " .. U.etiqueta("momento") .. ")", { cab = { "Barra", "x", "N", "V2", "V3", "T", "M2", "M3" }, filas = x } }
      end } }
    local hay
    for i = 1, #an.laminas do hay = hay or not an.laminas[i].mem end
    if hay then
      pest[4] = { nom = "Láminas", bloques = function()
        local x = {}
        for i = 1, #an.laminas do
          local s = A.lamina(an, est, i, 0, 0)
          if s then local q = { i }; for d = 1, 8 do q[d + 1] = nq(Z.uni_lam(d), s[d]) end; x[#x + 1] = q end
        end
        return { "En el centro: F y V en " .. U.etiqueta("dist") .. ", M en " .. U.etiqueta("mdist"), { cab = { "Lám.", "F11", "F22", "F12", "M11", "M22", "M12", "V13", "V23" }, filas = x } }
      end }
    end
    if E.mod then pest[#pest + 1] = { nom = "Modos", bloques = R.modal(an, E.mod)[2].bloques } end
    W.abrir({ titulo = "Tablas - " .. Z.nombre_caso(c), pest = pest })
  end)
end

function P.procedimiento(H)
  D.menu({ titulo = "Procedimiento paso a paso", items = { "Método de la rigidez", "Análisis modal", "Sismo espectral", "Rigidez lateral por pórticos" }, elegir = function(i)
    if i == 4 then return P.lateral(H) end
    if i == 1 then
      local e = E.lista("b")[1] or 1
      return H.con_analisis(function()
        W.abrir({ titulo = "Rigidez - " .. Z.nombre_caso(Z.r and Z.r.c or Z.caso), pest = R.matricial(E.an, Z.estado({ fuente = "caso", c = Z.r and Z.r.c or Z.caso }), e) })
      end)
    end
    if E.m.tipo == "XY" and i == 3 then return D.aviso("Una parrilla no tiene sismo horizontal.") end
    E.lanzar("Análisis", i == 2 and E.f_modal or E.f_sismo, function()
      W.abrir({ titulo = i == 2 and "Análisis modal" or "Sismo espectral", pest = i == 2 and R.modal(E.an, E.mod) or R.sismo(E.an, E.mod, E.sis, E.m.sis, E.fd(), texto_norma()) })
    end)
  end })
end

-- clic sobre una barra con resultados
function P.barra(H, i, t)
  local r = Z.r
  local an = E.an
  if not an then return end
  local b = an.barras[i]
  local est = r.fuente ~= "sismo" and Z.estado(r)
  local rb = est and A.barra(an, est, i)
  local function esf(x) if rb then return { A.esf(rb, x) } end return { S.esf(E.sis, r.d, i, x) } end
  local NOM = { "N", "V2", "V3", "T", "M2", "M3" }
  local UN = { "fuerza", "fuerza", "fuerza", "momento", "momento", "momento" }
  local xs, val = {}, { {}, {}, {}, {}, {}, {} }
  for k = 0, 40 do xs[k + 1] = b.Lf * k / 40 end
  for k = 1, 41 do local e = esf(xs[k]); for q = 1, 6 do val[q][k] = e[q] end end
  local pest, sel = { { nom = "Resumen", bloques = function()
    local x = {}
    for k = 0, 10 do local z = b.Lf * k / 10; local e = esf(z); local f = { nq("long", z + b.bi) }; for q = 1, 6 do f[q + 1] = nq(UN[q], e[q]) end; x[k + 1] = f end
    return { E.m.secs[E.m.barras[i].s].nom .. ", nudos " .. b.i .. " a " .. b.j .. ", L = " .. U.txt("long", b.L), "En " .. U.etiqueta("fuerza") .. " y " .. U.etiqueta("momento") .. "; x desde el nudo " .. b.i, { cab = { "x", "N", "V2", "V3", "T", "M2", "M3" }, filas = x } }
  end } }, 1
  for q = 1, 6 do
    pest[q + 1] = { nom = NOM[q], graf = function() return { dx = b.Lf / 40, y = val[q], ex = "x (m)", ey = NOM[q] .. " (" .. U.etiqueta(UN[q]) .. ")", k = U.factor(UN[q]), cur = floor((t or 0) * 40) + 1 } end }
    if r.que == NOM[q] then sel = q + 1 end
  end
  W.abrir({ titulo = "Barra " .. i, pest = pest, sel = sel })
end
function P.lamina(H, i)
  if Z.r.fuente == "sismo" then return end
  local s = A.lamina(E.an, Z.estado(Z.r), i, 0, 0)
  if not s then return end
  local l = { "En el centro de la lámina " .. i .. ":" }
  for d = 1, 8 do l[d + 1] = Z.COMP[d] .. " = " .. U.txt(Z.uni_lam(d), s[d]) end
  D.texto("Lámina " .. i, l)
end

return P
