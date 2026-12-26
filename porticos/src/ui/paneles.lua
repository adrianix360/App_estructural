-- ui/paneles.lua - Definiciones (materiales, secciones, casos...) y pantallas de resultados (tablas, detalle, memoria).
local E = require("ui.estado")
local Z = require("ui.lienzo")
local D = require("ui.dialogo")
local W = require("ui.visor")
local T = require("ui.tema")
local U = require("ui.unidades")
local A = require("core.motor")
local I = require("core.influencia")
local M = require("core.modelo")
local S = require("core.seccion")
local R = require("core.memoria")
local Po = require("core.poly")
local Pn = {}
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local col = T.col
local num = W.num

local function K(c, v) return v * U.factor(c) end
local function In(c, v) return U.a_interna(c, v) end
local function et(s, c) return s .. " (" .. U.etiqueta(c) .. ")" end
Pn.K, Pn.In, Pn.et = K, In, et
local aviso = function(s) Pn.aviso(s) end
local function aplicar(fn, txt) E.guardar_paso(); fn(); E.cambio(); if txt then aviso(txt) end end

local function lista(titulo, t, crear, editar, usado)
  local it = {}
  for i = 1, #t do it[i] = t[i].nom end
  it[#it + 1] = "+ Nuevo..."
  D.menu({ titulo = titulo, items = it, elegir = function(i)
    if i > #t then return crear() end
    D.menu({ titulo = t[i].nom, items = { "Editar", "Duplicar", "Borrar" }, elegir = function(q)
      if q == 1 then editar(i)
      elseif q == 2 then aplicar(function() local c = E.copia(t[i]); c.nom = c.nom .. "*"; t[#t + 1] = c end); lista(titulo, t, crear, editar, usado)
      else
        local s = #t == 1 and "Debe quedar al menos uno" or usado and usado(i)
        if s then return D.aviso("No se borró: " .. s) end
        aplicar(function() table.remove(t, i); if usado then usado(i, true) end end, "Borrado")
      end
    end })
  end })
end

-- ------------------------------------------------------------ definiciones
local function form_mat(i)
  local o = i and E.m.mats[i] or { nom = "Material", E = 200e6, nu = 0.3, g = 77, al = 1.2e-5 }
  D.form({ titulo = "Material", campos = { { id = "nom", etq = "Nombre", tipo = "texto", valor = o.nom, largo = 16 }, { id = "E", etq = et("E", "E"), valor = K("E", o.E), min = 1e-9 }, { id = "nu", etq = "Poisson ν", valor = o.nu, min = 0, max = 0.49 },
    { id = "g", etq = et("Peso específico", "peso"), valor = K("peso", o.g), min = 0 }, { id = "al", etq = et("Dilatación α", "alfa"), valor = K("alfa", o.al or 0), min = 0 } }, aceptar = function(v)
      aplicar(function() E.m.mats[i or #E.m.mats + 1] = { nom = v.nom, E = In("E", v.E), nu = v.nu, g = In("peso", v.g), al = In("alfa", v.al) } end)
    end })
end
function Pn.materiales()
  lista("Materiales", E.m.mats, function()
    D.menu({ titulo = "Material nuevo", items = { "Concreto, desde f'c", "Acero", "Aluminio", "Madera", "Otro" }, elegir = function(q)
      if q == 1 then
        D.form({ titulo = "Concreto: E = 4700·√f'c (MPa)", campos = { { id = "f", etq = "f'c (kgf/cm²)", valor = 280, min = 50 } }, aceptar = function(v)
          aplicar(function() E.m.mats[#E.m.mats + 1] = { nom = "Concreto " .. D.fmt_num(v.f), E = 4700e3 * math.sqrt(v.f * 0.0980665), nu = 0.2, g = 24, al = 1e-5 } end, "Material agregado")
        end })
      elseif q == 5 then form_mat()
      else
        local P = { nil, { nom = "Acero", E = 200e6, nu = 0.3, g = 77, al = 1.2e-5 }, { nom = "Aluminio", E = 70e6, nu = 0.33, g = 27, al = 2.3e-5 }, { nom = "Madera", E = 10e6, nu = 0.3, g = 6, al = 5e-6 } }
        aplicar(function() E.m.mats[#E.m.mats + 1] = P[q] end, P[q].nom .. " agregado")
      end
    end })
  end, form_mat, function(i, quitar)
    for _, s in ipairs(E.m.secs) do
      if quitar then if s.mat > i then s.mat = s.mat - 1 end elseif s.mat == i then return "lo usa la sección " .. s.nom end
    end
  end)
end

local function dibujar_seccion(gc, s, x, y, w, h)
  if s.forma == "datos" then return end
  local b, a = s.b, s.h
  if s.forma == "circ" or s.forma == "tubo" then b = s.h end
  if s.gir then b, a = a, b end
  local e = min((w - 12) / b, (h - 12) / a)
  local x0, y0 = x + floor((w - b * e) / 2), y + floor((h - a * e) / 2)
  local function rect(px, py, pw, ph) local q = floor; if s.gir then px, py, pw, ph = py, px, ph, pw end; gc:fillRect(q(x0 + px * e), q(y0 + py * e), max(1, q(pw * e)), max(1, q(ph * e))) end
  col(gc, 172, 194, 248)
  if s.forma == "circ" or s.forma == "tubo" then
    gc:fillArc(x0, y0, floor(b * e), floor(b * e), 0, 360)
    if s.forma == "tubo" then local q = floor(s.tw * e) + 1; col(gc, 247, 247, 252); gc:fillArc(x0 + q, y0 + q, floor(b * e) - 2 * q, floor(b * e) - 2 * q, 0, 360) end
    return
  end
  local H = s.h
  if s.forma == "cajon" then rect(0, 0, s.b, s.tf); rect(0, H - s.tf, s.b, s.tf); rect(0, 0, s.tw, H); rect(s.b - s.tw, 0, s.tw, H); return end
  local cen = (s.forma == "I" or s.forma == "T" or s.forma == "rect") and s.b / 2 or 0
  for _, p in ipairs(S.partes(s)) do rect(p[3] - p[1] / 2 + cen, H - p[4] - p[2] / 2, p[1], p[2]) end
end

local function form_sec(i, forma)
  local o = i and E.m.secs[i] or { nom = S.nombres[forma], forma = forma, b = 0.2, h = 0.3, tf = 0.012, tw = 0.008, mat = 1, A = 0.01, I = 1e-4, Av = 0 }
  forma = o.forma
  local it = {}
  for k = 1, #E.m.mats do it[k] = E.m.mats[k].nom end
  local c = { { id = "nom", etq = "Nombre", tipo = "texto", valor = o.nom, largo = 16 }, { id = "mat", etq = "Material", tipo = "opcion", opciones = it, valor = o.mat } }
  local function lg(id, e) c[#c + 1] = { id = id, etq = et(e, "canto"), valor = K("canto", U.canto_def(o[id] or 0.01)), min = 1e-6 } end
  if forma == "datos" then
    c[3] = { id = "A", etq = et("Área A", "A"), valor = K("A", o.A), min = 1e-9 }; c[4] = { id = "I", etq = et("Inercia I", "I"), valor = K("I", o.I), min = 1e-12 }
    c[5] = { id = "Av", etq = et("A cortante", "A"), valor = K("A", o.Av or 0), min = 0 }; lg("h", "Altura h")
  elseif forma == "circ" or forma == "tubo" then lg("h", "Diámetro"); if forma == "tubo" then lg("tw", "Espesor") end
  else
    lg("b", "Ancho b"); lg("h", "Altura h")
    if forma ~= "rect" then lg("tf", "Esp. de ala"); lg("tw", "Esp. de alma") end
    c[#c + 1] = { id = "g", etq = "Girada 90°", tipo = "opcion", opciones = { "no", "sí" }, valor = o.gir and 2 or 1 }
  end
  local function armar(v)
    local s = { nom = v.nom, forma = forma, mat = v.mat, gir = v.g == 2 or nil }
    for _, k in ipairs({ "b", "h", "tf", "tw" }) do s[k] = v[k] and In("canto", v[k]) or nil end
    s.b = s.b or s.h
    if forma == "tubo" then s.tf = s.tw end
    if forma == "datos" then s.A, s.I, s.Av = In("A", v.A), In("I", v.I), In("A", v.Av) end
    return s
  end
  D.form({ titulo = "Sección " .. S.nombres[forma], campos = c, vista = function(gc, x, y, w, h, d)
    local v = D.valores(d)
    gc:setFont("sansserif", "r", 7)
    local err = d.msg
    if v then
      local s = armar(v)
      err = err or S.revisar(s)
      if not err then
        dibujar_seccion(gc, s, x, y, w, h - 24)
        local p = S.props(s)
        col(gc, 20, 20, 20)
        gc:drawString("A = " .. num(K("A", p.A)) .. " " .. U.etiqueta("A"), x + 4, y + h - 22, "top")
        gc:drawString("I = " .. num(K("I", p.I)) .. " " .. U.etiqueta("I"), x + 4, y + h - 12, "top")
      end
    end
    if err then col(gc, 190, 0, 0); for k, l in ipairs(D.ajustar(err, w * 1.2)) do gc:drawString(l, x + 2, y + 10 * k, "top") end end
  end, aceptar = function(v)
    local s = armar(v)
    local e = S.revisar(s)
    if e then return e end
    aplicar(function() E.m.secs[i or #E.m.secs + 1] = s end, "Sección " .. s.nom)
  end })
end
function Pn.secciones()
  lista("Secciones", E.m.secs, function()
    local it = {}
    for i, f in ipairs(S.formas) do it[i] = S.nombres[f] end
    D.menu({ titulo = "Forma", items = it, elegir = function(q) form_sec(nil, S.formas[q]) end })
  end, form_sec, function(i, quitar)
    for k, b in ipairs(E.m.barras) do
      if quitar then if b.s > i then b.s = b.s - 1 end elseif b.s == i then return "la usa la barra " .. k end
    end
  end)
end

local function form_caso(i)
  local o = i and E.m.casos[i] or { nom = "C" .. #E.m.casos + 1, tipo = "otro", pp = 0 }
  local t = 1
  for k = 1, #M.TIPOS do if M.TIPOS[k] == o.tipo then t = k end end
  D.form({ titulo = "Caso de carga", campos = { { id = "nom", etq = "Nombre", tipo = "texto", valor = o.nom, largo = 10 }, { id = "t", etq = "Tipo", tipo = "opcion", opciones = M.TIPON, valor = t },
    { id = "pp", etq = "Factor de peso propio", valor = o.pp or 0 } }, aceptar = function(v)
      if v.nom == "" then return "Escriba un nombre" end
      aplicar(function()
        E.m.casos[i or #E.m.casos + 1] = { nom = v.nom, tipo = M.TIPOS[v.t], pp = v.pp }
        if not i then for _, c in ipairs(E.m.combos) do c.f[#E.m.casos] = 0 end; E.m.op.pd.f[#E.m.casos] = 0 end
      end)
    end })
end
function Pn.casos()
  lista("Casos de carga", E.m.casos, function() if #E.m.casos >= 10 then return D.aviso("Máximo 10 casos") end; form_caso() end, form_caso, function(i, quitar)
    if quitar then
      for _, n in ipairs({ "cn", "cb", "as" }) do
        local r = {}
        for _, q in ipairs(E.m[n]) do if q.c ~= i then if q.c > i then q.c = q.c - 1 end; r[#r + 1] = q end end
        E.m[n] = r
      end
      for _, c in ipairs(E.m.combos) do table.remove(c.f, i) end
      table.remove(E.m.op.pd.f, i)
      Z.caso = 1
    end
  end)
end
local function form_combo(i)
  local o = i and E.m.combos[i] or { nom = "Comb " .. #E.m.combos + 1, f = {} }
  local c = { { id = "nom", etq = "Nombre", tipo = "texto", valor = o.nom, largo = 22 } }
  for k = 1, #E.m.casos do c[k + 1] = { id = k, etq = "Factor de " .. E.m.casos[k].nom, valor = o.f[k] or 0 } end
  D.form({ titulo = "Combinación", campos = c, aceptar = function(v)
    local f = {}
    for k = 1, #E.m.casos do f[k] = v[k] end
    aplicar(function() E.m.combos[i or #E.m.combos + 1] = { nom = v.nom, f = f } end)
  end })
end
function Pn.combos() lista("Combinaciones", E.m.combos, form_combo, form_combo) end
function Pn.generar()
  D.form({ titulo = "Generar combinaciones (reemplaza)", campos = { { id = "n", etq = "Norma", tipo = "opcion", opciones = { "Costa Rica 2010", "ASCE 7-22" }, valor = 1 }, { id = "f", etq = "Factor de CT con CS o V", valor = 0.5, min = 0, max = 1 } },
    aceptar = function(v)
      local r = M.generar_combos(E.m, v.n == 1 and "CR" or "ASCE", v.f)
      if #r == 0 then return "Asigne el tipo de cada caso (Casos de carga)" end
      aplicar(function() E.m.combos = r end, #r .. " combinaciones, según el tipo de cada caso")
    end })
end

local function leer_ejes(s)                    -- "3x5 4" = tres vanos de 5 y uno de 4
  local r = { 0 }
  for p in s:gsub(",", "."):gmatch("%S+") do
    local n, l = p:match("^(%d+)[xX*]([%d%.]+)$")
    n, l = tonumber(n or 1), tonumber(l or p)
    if not l or l <= 0 or n < 1 or n > 40 then return end
    for _ = 1, n do r[#r + 1] = r[#r] + In("long", l) end
  end
  return r
end
local function escribir_ejes(t)
  local s, i = "", 2
  while i <= #t do
    local d, n = t[i] - t[i - 1], 1
    while t[i + 1] and abs(t[i + 1] - t[i] - d) < 1e-6 do n, i = n + 1, i + 1 end
    s = s .. (s == "" and "" or " ") .. (n > 1 and n .. "x" or "") .. U.len(d, 6)
    i = i + 1
  end
  return s
end
function Pn.ejes()
  D.form({ titulo = "Ejes y rejilla", campos = { { id = "x", etq = "Vanos (3x5 4)", tipo = "texto", valor = escribir_ejes(E.m.ejes.x), largo = 40 }, { id = "y", etq = "Alturas (4 2x3)", tipo = "texto", valor = escribir_ejes(E.m.ejes.y), largo = 40 },
    { id = "p", etq = et("Paso de la rejilla", "long"), valor = K("long", E.m.paso), min = 1e-3 } }, aceptar = function(v)
      local x, y = leer_ejes(v.x), leer_ejes(v.y)
      if not x or not y then return "Escriba las separaciones: 3x5 4" end
      aplicar(function() E.m.ejes, E.m.paso = { x = x, y = y }, In("long", v.p) end)
      Z.encuadrar()
    end })
end

function Pn.opciones()
  D.form({ titulo = "Opciones de análisis", campos = { { id = "c", etq = "Deformación por cortante", tipo = "opcion", opciones = { "no", "sí" }, valor = E.m.op.cort and 2 or 1 },
    { id = "s", etq = "Signo de M en columnas", tipo = "opcion", opciones = { "SAP2000", "de libro" }, valor = E.m.op.sap and 1 or 2 } }, aceptar = function(v)
      aplicar(function() E.m.op.cort, E.m.op.sap = v.c == 2, v.s == 1 end)
    end })
end
function Pn.pdelta(H)
  local c = { { id = "on", etq = "P-Delta", tipo = "opcion", opciones = { "no", "sí" }, valor = E.m.op.pd.on and 2 or 1 } }
  for k = 1, #E.m.casos do c[k + 1] = { id = k, etq = "Factor de " .. E.m.casos[k].nom, valor = E.m.op.pd.f[k] or 0 } end
  c[#c + 1] = { id = "cr", etq = "Calcular carga crítica", tipo = "opcion", opciones = { "no", "sí" }, valor = 1 }
  D.form({ titulo = "Segundo orden (cargas que dan el axial)", campos = c, aceptar = function(v)
    local f = {}
    for k = 1, #E.m.casos do f[k] = v[k] end
    aplicar(function() E.m.op.pd = { on = v.on == 2, f = f } end, v.on == 2 and "P-Delta activo: R para calcular" or "P-Delta desactivado")
    if v.cr == 2 then
      local m = E.copia(E.m)
      m.op.pd.on = false
      E.lanzar("Carga crítica", function()
        for k = 1, #m.barras do if not m.barras[k].biela and (m.barras[k].bi or 0) + (m.barras[k].bj or 0) == 0 then M.dividir(m, k, 4) end end
        local an, e = A.resolver(m, E.paso)
        if not an then return nil, e end
        local l, s = A.critico(an, f, E.paso)
        return { l, s }
      end, function(r)
        D.texto("Pandeo elástico", r[1] and { "Factor de carga crítica: λ = " .. num(r[1]), "", "Las cargas elegidas, multiplicadas por λ, llevan", "a la estructura al pandeo en su plano.", "Barras divididas en 4 para el cálculo; no incluye", "pandeo local ni fuera del plano." } or { r[2] })
      end)
    end
  end })
end

-- ------------------------------------------------------------ tablas
function Pn.unid() return { f = U.factor("fuerza"), l = U.factor("long"), fu = U.etiqueta("fuerza"), lu = U.etiqueta("long") } end
function Pn.tablas(c)
  local an, est, m = E.an, E.est(c), E.m
  local pie = E.nombre(c) .. "   TAB: tabla   flechas: desplazar   ESC: cerrar"
  W.abrir({ titulo = "Tablas - " .. E.nombre(c), pie = pie, pest = {
    { nom = "Reacciones", bloques = function()
      local a, r, s = { cab = { "Nudo", "Rx", "Ry", "M" }, filas = {} }, A.reacciones(an, est), { 0, 0 }
      for n = 1, #m.nudos do if r[n] then a.filas[#a.filas + 1] = { n, K("fuerza", r[n][1]), K("fuerza", r[n][2]), K("momento", r[n][3]) }; s[1], s[2] = s[1] + r[n][1], s[2] + r[n][2] end end
      local t = { "En " .. U.etiqueta("fuerza") .. " y " .. U.etiqueta("momento") .. ", ejes globales.", a }
      local b = { cab = { "Resorte", "F1", "F2", "M" }, filas = {} }
      for _, q in ipairs(A.resortes(an, est)) do
        local l = q.l or q
        b.filas[#b.filas + 1] = { q.n and "N" .. q.n or "N" .. q.i .. "-N" .. q.j, K("fuerza", l[1]), K("fuerza", l[2]), K("momento", l[3]) }
        if q.n then s[1], s[2] = s[1] + q[1], s[2] + q[2] end
      end
      if #b.filas > 0 then t[#t + 1] = "Resortes, en sus propios ejes:"; t[#t + 1] = b end
      local e = 1e-9 * max(A.escala(an, est), 1)
      t[#t + 1] = "Suma de reacciones: ΣRx = " .. num(abs(s[1]) < e and 0 or K("fuerza", s[1])) .. "   ΣRy = " .. num(abs(s[2]) < e and 0 or K("fuerza", s[2]))
      return t
    end },
    { nom = "Nudos", bloques = function()
      local a = { cab = { "Nudo", "ux", "uy", "giro" }, filas = {} }
      for n = 1, #m.nudos do if an.usado[n] then local u = A.desp(an, est, n); a.filas[#a.filas + 1] = { n, K("desp", u[1]), K("desp", u[2]), K("giro", u[3]) } end end
      return { "En " .. U.etiqueta("desp") .. " y " .. U.etiqueta("giro") .. ".", a }
    end },
    { nom = "Extremos", bloques = function()
      local a = { cab = { "Barra", "Nudo", "N", "V", "M" }, filas = {} }
      for k = 1, #an.barras do
        local r, b, g = A.barra(an, est, k), an.barras[k], A.signo(an, k)
        for q = 0, 1 do
          local x = q == 0 and b.bi or b.bi + b.Lf
          a.filas[#a.filas + 1] = { q == 0 and k or "", q == 0 and b.i or b.j, K("fuerza", A.valor(r, "N", x, q == 1)), K("fuerza", g * A.valor(r, "V", x, q == 1)), K("momento", g * A.valor(r, "M", x, q == 1)) }
        end
      end
      return { "En " .. U.etiqueta("fuerza") .. " y " .. U.etiqueta("momento") .. ".", a }
    end },
    { nom = "Máximos", bloques = function()
      local a = { cab = { "Barra", "", "máx", "x", "mín", "x" }, filas = {} }
      for k = 1, #an.barras do
        local r, g = A.barra(an, est, k), A.signo(an, k)
        for _, q in ipairs({ "N", "V", "M" }) do
          local e, s, u = A.extremos(r, q), q == "N" and 1 or g, Z.CANT[q]
          if s < 0 then e = { -e[3], e[4], -e[1], e[2] } end
          a.filas[#a.filas + 1] = { q == "N" and k or "", q, K(u, e[1]), K("long", e[2]), K(u, e[3]), K("long", e[4]) }
        end
      end
      return { "x desde el nudo i, en " .. U.lu .. ".", a }
    end },
  } })
end

-- ------------------------------------------------------------ detalle de barra
function Pn.detalle(k, c, x)
  local an, est = E.an, E.est(c)
  local b, r, g = an.barras[k], A.barra(an, est, k), A.signo(an, k)
  local x0, x1 = b.bi, b.bi + b.Lf
  local px = max(x0, min(x1, x or (x0 + x1) / 2))
  local FIL = { { "N", "fuerza", 1 }, { "V", "fuerza", g }, { "M", "momento", g }, { "v", "desp", 1 } }
  local function pinta(gc, X, Y, w, h)
    local gx, gw, hh = X + 6, floor(w * 0.56), floor(h / 4)
    for i, q in ipairs(FIL) do
      local y = Y + (i - 1) * hh
      local e = A.extremos(r, q[1])
      local lo, hi = min(0, e[3]), max(0, e[1])
      if hi - lo < 1e-12 then hi = lo + 1 end
      -- M se dibuja del lado traccionado (positivo hacia abajo)
      local inv = q[1] == "M"
      local ar, al = y + 13, hh - 17
      local function py(v) local f = (v - lo) / (hi - lo); if not inv then f = 1 - f end; return floor(ar + f * al + 0.5) end
      local function pxx(z) return floor(gx + (z - x0) / b.Lf * gw + 0.5) end
      gc:setFont("sansserif", "b", 7); col(gc, 55, 55, 68)
      gc:drawString(({ N = "Axial N", V = "Cortante V", M = "Momento M", v = "Deflexión Δ" })[q[1]] .. " (" .. U.etiqueta(q[2]) .. ")", gx, y + 1, "top")
      local z0 = py(0)
      local pts = {}
      for z = 1, #r.tr do
        local s = r.tr[z]
        local n = #s[q[1]] <= 2 and 1 or 14
        for j = 0, n do local t = (s.b - s.a) * j / n; pts[#pts + 1] = pxx(s.a + t); pts[#pts + 1] = py(Po.eval(s[q[1]], t)) end
      end
      if q[1] ~= "v" then
        for a = gx, gx + gw, 4 do
          local zz = x0 + (a - gx) / gw * b.Lf
          local v = A.valor(r, q[1], zz)
          if v * q[3] >= 0 then col(gc, 172, 194, 248) else col(gc, 244, 176, 176) end
          gc:drawLine(a, z0, a, py(v))
        end
      end
      col(gc, 20, 20, 32); gc:drawLine(gx, z0, gx + gw, z0)
      if q[1] == "v" then col(gc, 205, 0, 165) else col(gc, 20, 70, 225) end
      gc:drawPolyLine(pts)
      col(gc, 225, 100, 0); gc:drawLine(pxx(px), ar - 1, pxx(px), ar + al + 1)
    end
    local tx, y = gx + gw + 12, Y + 2
    gc:setFont("sansserif", "r", 9)
    local function l(s, r1, g1, b1) col(gc, r1 or 20, g1 or 20, b1 or 20); gc:drawString(s, tx, y, "top"); y = y + 13 end
    l("x = " .. U.len(px, 4) .. " " .. U.lu, 0, 80, 160)
    l("N = " .. num(K("fuerza", A.valor(r, "N", px))))
    l("V = " .. num(g * K("fuerza", A.valor(r, "V", px))))
    l("M = " .. num(g * K("momento", A.valor(r, "M", px))))
    l("Δ = " .. num(K("desp", A.valor(r, "v", px))) .. " " .. U.etiqueta("desp"))
    l("θ = " .. num(K("giro", A.valor(r, "th", px))) .. " " .. U.etiqueta("giro"))
    local e = A.extremos(r, "M")
    if g < 0 then e = { -e[3], e[4], -e[1], e[2] } end
    y = y + 3
    l("M máx " .. num(K("momento", e[1])), 20, 70, 225); l("  en x = " .. U.len(e[2], 4))
    l("M mín " .. num(K("momento", e[3])), 215, 30, 30); l("  en x = " .. U.len(e[4], 4))
  end
  local function mover(d) px = max(x0, min(x1, px + d)) end
  local u = Pn.unid()
  local d
  d = W.abrir({ titulo = "Barra " .. k .. " (N" .. b.i .. " a N" .. b.j .. ") - " .. E.nombre(c), tecla = function(ch)
    if ch == "+" or ch == "-" then
      Pn.detalle((k - 1 + (ch == "+" and 1 or -1)) % #an.barras + 1, c)
      return true
    elseif ch == "x" then
      D.form({ titulo = "Leer en un punto", campos = { { id = "x", etq = et("x desde i", "long"), valor = K("long", px), min = K("long", x0) - 1e-9, max = K("long", x1) + 1e-9 } }, aceptar = function(v) px = max(x0, min(x1, In("long", v.x))) end })
      return true
    end
  end, pest = {
    { nom = "Diagramas", pinta = pinta, pie = "izq/der: mover   x: escribir x   + y -: otra barra   TAB: ver más",
      flecha = function(q) if q == "right" then mover(b.Lf / 50) elseif q == "left" then mover(-b.Lf / 50) elseif q == "up" then mover(b.Lf) else mover(-b.Lf) end end,
      clic = function(X) local gw = floor(318 * 0.56); if X < gw + 14 then px = max(x0, min(x1, x0 + (X - 6) / gw * b.Lf)) end end },
    { nom = "Notables", bloques = function()
      local xs = {}
      local function pon(z, t) for _, q in ipairs(xs) do if abs(q[1] - z) < 1e-6 then if not q[2]:find(t, 1, true) then q[2] = q[2] .. ", " .. t end; return end end; xs[#xs + 1] = { z, t } end
      pon(x0, "inicio"); pon(x1, "fin")
      for _, s in ipairs(r.tr) do
        if s.a > x0 + 1e-6 and not s.apr then pon(s.a, "carga") end
        local l = s.b - s.a
        for _, q in ipairs({ { "V", "V = 0" }, { "M", "M = 0" }, { "th", "θ = 0" } }) do
          for _, t in ipairs(Po.roots_in(s[q[1]], 0, l)) do if t > 1e-6 and t < l - 1e-6 then pon(s.a + t, q[2]) end end
        end
        if #s.M > 2 then for _, t in ipairs(Po.roots_in(Po.deriv(s.M), 0, l)) do if t > 1e-6 and t < l - 1e-6 then pon(s.a + t, "M extremo") end end end
      end
      table.sort(xs, function(p, q) return p[1] < q[1] end)
      local a = { cab = { "x", "Punto", "N", "V", "M", "Δ" }, filas = {} }
      for i, q in ipairs(xs) do
        local iz = i == #xs
        a.filas[i] = { U.len(q[1], 5), q[2], K("fuerza", A.valor(r, "N", q[1], iz)), g * K("fuerza", A.valor(r, "V", q[1], iz)), g * K("momento", A.valor(r, "M", q[1], iz)), K("desp", A.valor(r, "v", q[1], iz)) }
      end
      return { a, "En una carga puntual se da el valor a su derecha." }
    end },
    { nom = "Ecuaciones", bloques = function()
      local t = { "x en " .. u.lu .. " desde N" .. b.i .. ". Fuerzas en " .. u.fu .. ", momentos en " .. u.fu .. "·" .. u.lu .. ", θ en rad, Δ en " .. u.lu .. "." }
      for _, l in ipairs(R.tramos(an, est, k, u, true)) do t[#t + 1] = l end
      return t
    end },
    { nom = "Tabulador", bloques = function()
      local a = { cab = { "x", "N", "V", "M", "θ", "Δ" }, filas = {} }
      for i = 0, 20 do
        local z = x0 + b.Lf * i / 20
        a.filas[i + 1] = { U.len(z, 5), K("fuerza", A.valor(r, "N", z)), g * K("fuerza", A.valor(r, "V", z)), g * K("momento", A.valor(r, "M", z)), K("giro", A.valor(r, "th", z)), K("desp", A.valor(r, "v", z)) }
      end
      return { "θ en " .. U.etiqueta("giro") .. ", Δ en " .. U.etiqueta("desp") .. ". Δ va en el eje y' de la barra.", a }
    end },
  } })
  return d
end

-- ------------------------------------------------------------ ficha de un nudo
function Pn.nudo(n, c)
  local an, est, m = E.an, E.est(c), E.m
  W.abrir({ titulo = "Nudo " .. n .. " - " .. E.nombre(c), pest = {
    { nom = "Nudo", bloques = function()
      local u, o = A.desp(an, est, n), m.nudos[n]
      local t = { "Posición: " .. U.len(o.x, 5) .. ", " .. U.len(o.y, 5) .. " " .. U.lu,
        { t = "Desplazamientos" }, "ux = " .. num(K("desp", u[1])) .. " " .. U.etiqueta("desp") .. "   uy = " .. num(K("desp", u[2])) .. " " .. U.etiqueta("desp"),
        "giro = " .. num(K("giro", u[3])) .. " " .. U.etiqueta("giro") }
      local r = A.reacciones(an, est)[n]
      if r then
        t[#t + 1] = { t = "Reacción" }
        t[#t + 1] = "Rx = " .. num(K("fuerza", r[1])) .. "   Ry = " .. num(K("fuerza", r[2])) .. " " .. U.etiqueta("fuerza")
        t[#t + 1] = "M = " .. num(K("momento", r[3])) .. " " .. U.etiqueta("momento")
        if (o.ang or 0) ~= 0 then t[#t + 1] = "Apoyo a " .. num(o.ang) .. "°:  Rx' = " .. num(K("fuerza", r.l[1])) .. "   Ry' = " .. num(K("fuerza", r.l[2])) end
      end
      for _, q in ipairs(A.resortes(an, est)) do
        if q.n == n then
          t[#t + 1] = { t = "Resorte" }
          t[#t + 1] = "k1 = " .. num(K("rig", o.kr[1])) .. "   k2 = " .. num(K("rig", o.kr[2])) .. " " .. U.etiqueta("rig") .. "   kθ = " .. num(K("rigrot", o.kr[3])) .. " " .. U.etiqueta("rigrot")
          t[#t + 1] = "Fx = " .. num(K("fuerza", q[1])) .. "   Fy = " .. num(K("fuerza", q[2])) .. "   M = " .. num(K("momento", q[3]))
        end
      end
      local a = { cab = { "Barra", "Fx", "Fy", "M" }, filas = {} }
      for k = 1, #an.barras do
        local b = an.barras[k]
        if b.i == n or b.j == n then
          local q, e = A.barra(an, est, k), b.i == n and 0 or 3
          local f = { q.fe[e + 1], q.fe[e + 2], q.fe[e + 3] }
          a.filas[#a.filas + 1] = { k, -K("fuerza", f[1] * b.c - f[2] * b.s), -K("fuerza", f[1] * b.s + f[2] * b.c), -K("momento", f[3]) }
        end
      end
      t[#t + 1] = { t = "Lo que cada barra le hace al nudo" }
      t[#t + 1] = a
      return t
    end } } })
end

-- ------------------------------------------------------------ memoria de calculo
function Pn.memoria(c)
  local an, est, m = E.an, E.est(c), E.m
  local m1                                      -- modelo con las cargas de la combinacion en un solo caso, para las figuras
  local function modelo_figura()
    if m1 then return m1 end
    m1 = E.copia(m)
    for _, t in ipairs({ "cn", "cb", "as" }) do
      local r = {}
      for _, q in ipairs(m1[t]) do
        local f = est.f[q.c]
        if f ~= 0 then
          q.c = 1
          for _, z in ipairs({ "w1", "w2", "p", "m", "q0", "ts", "ti", "dl", "kap" }) do if q[z] then q[z] = q[z] * f end end
          if q.k then for i = 1, 4 do q.k[i] = q.k[i] * f end end
          if q.kq then q.kq = q.kq / f end
          for _, z in ipairs({ "f", "d" }) do if q[z] then for i = 1, 3 do q[z][i] = (q[z][i] or 0) * f end end end
          r[#r + 1] = q
        end
      end
      m1[t] = r
    end
    return m1
  end
  local function F(op)
    return function(gc, x, y, w)
      if op.barra then                         -- una sola barra, horizontal, con sus cargas en ejes locales
        local b, o = an.barras[op.barra], modelo_figura()
        local q = M.nuevo()
        q.nudos = { { x = 0, y = 0 }, { x = b.L, y = 0 } }
        q.secs, q.mats, q.casos = m.secs, m.mats, m.casos
        q.barras = { { i = 1, j = 2, s = m.barras[op.barra].s, bi = m.barras[op.barra].bi, bj = m.barras[op.barra].bj, li = m.barras[op.barra].li, lj = m.barras[op.barra].lj } }
        local ang = math.atan2(b.s, b.c) * 180 / math.pi
        for _, z in ipairs(o.cb) do
          if z.b == op.barra then
            local n = E.copia(z)
            n.b = 1
            local d = z.dir or "G"
            if d == "G" then n.dir, n.ang = "A", -90 - ang elseif d == "X" then n.dir, n.ang = "A", -ang elseif d == "Y" then n.dir, n.ang = "A", 90 - ang elseif d == "A" then n.ang = (z.ang or 0) - ang end
            if z.t == "w" and z.proy then n.proy = nil; local k = select(3, require("core.cargas").direccion(z, b.c, b.s)); n.w1 = z.w1 * k; if z.w2 then n.w2 = z.w2 * k end end
            q.cb[#q.cb + 1] = n
          end
        end
        Z.figura(gc, q, x, y, w, 62, { cargas = 1, marg = 26 })
      else
        Z.figura(gc, op.comb and modelo_figura() or m, x, y, w, op.que and 142 or 128, { cargas = op.cargas, numeros = op.numeros, gdl = op.gdl, libres = op.libres, que = op.que, an = an, est = est })
      end
    end
  end
  local cap = R.capitulos(an, est, Pn.unid(), E.nombre(c), F)
  local d
  d = W.abrir({ titulo = "Método de rigidez - " .. E.nombre(c), pest = cap, pie = "TAB: siguiente   i: índice   flechas: desplazar   ESC: cerrar", tecla = function(ch)
    if ch == "i" or ch == "I" then
      local it = {}
      for i = 1, #cap do it[i] = cap[i].nom:gsub("^%d+ ", "") end
      D.menu({ titulo = "Capítulos", items = it, sel = d.sel, elegir = function(q) d.sel, d.top, d.izq = q, 0, 0 end })
      return true
    end
  end })
end

-- ------------------------------------------------------------ lineas de influencia y cargas moviles
function Pn.carril()
  local l = E.lista("b")
  if #l == 0 then return aviso("Seleccione las barras del carril") end
  aplicar(function() E.m.carril = l end, "Carril de " .. #l .. " barras")
end
local function form_tren(i)
  local o = i and E.m.trenes[i] or { nom = "Tren " .. #E.m.trenes + 1, ej = { 50, 100 }, d = { 4 }, im = 0, w = 0, g = 1 }
  local c = { { id = "nom", etq = "Nombre", tipo = "texto", valor = o.nom, largo = 14 } }
  local function escribe(t, u) local s = {}; for k = 1, #t do s[k] = D.fmt_num(K(u, t[k])) end return table.concat(s, " ") end
  if not o.hl then
    c[2] = { id = "ej", etq = et("Ejes P1 P2..", "fuerza"), tipo = "texto", valor = escribe(o.ej, "fuerza"), largo = 60 }
    c[3] = { id = "d", etq = et("Distancias", "long"), tipo = "texto", valor = escribe(o.d, "long"), largo = 60 }
  end
  c[#c + 1] = { id = "w", etq = et("Carga de carril", "dist"), valor = K("dist", o.w), min = 0 }
  c[#c + 1] = { id = "im", etq = "Impacto en ejes (%)", valor = o.im * 100, min = 0, max = 200 }
  if o.hl then c[#c + 1] = { id = "pm", etq = "Presencia múltiple", valor = o.pm or 1, min = 0.1, max = 2 } end
  c[#c + 1] = { id = "g", etq = "Factor de distribución", valor = o.g or 1, min = 0.01 }
  D.form({ titulo = o.hl and "Vehículo HL-93" or "Tren de cargas", campos = c, aceptar = function(v)
    local n = { nom = v.nom, hl = o.hl, w = In("dist", v.w), im = v.im / 100, pm = v.pm, g = v.g }
    if not o.hl then
      local function lee(s, u) local t = {}; for p in s:gsub(",", "."):gmatch("%S+") do local x = D.parse_num(p); if not x or x <= 0 then return end; t[#t + 1] = In(u, x) end return t end
      n.ej, n.d = lee(v.ej, "fuerza"), lee(v.d, "long")
      if not n.ej or not n.d or #n.ej == 0 or #n.ej > 12 then return "Escriba los valores separados por espacios" end
      if #n.d ~= #n.ej - 1 then return "Faltan o sobran distancias: van " .. #n.ej - 1 end
    end
    aplicar(function() E.m.trenes[i or #E.m.trenes + 1] = n end)
  end })
end
function Pn.trenes()
  lista("Trenes de carga", E.m.trenes, form_tren, form_tren, function(_, quitar) if quitar then E.m.tren = 1 end end)
end

local EF = { "Reacción Ry", "Reacción Rx", "Momento de apoyo", "Momento M", "Cortante V", "Axial N" }
local function rec()
  local c = I.camino(E.an, M.camino(E.m))
  return #c > 0 and c
end
-- pide el efecto y llama a fn(li, camino, nombre, unidad)
local function pedir_efecto(tit, extra, fn)
  local an, m = E.an, E.m
  local cam = rec()
  if not cam then return D.aviso("Defina el carril: seleccione sus barras y use Definir, Carril") end
  local b0 = E.lista("b")[1] or Pn.ub or cam[max(1, floor(#cam / 2 + 0.5))].b
  if not an.barras[b0] then b0 = cam[1].b end
  local n0 = E.lista("n")[1]
  if not (n0 and m.nudos[n0].ap) then n0 = nil; for n = 1, #m.nudos do if m.nudos[n].ap and an.usado[n] then n0 = n0 or n end end end
  local c = { { id = "e", etq = "Efecto", tipo = "opcion", opciones = EF, valor = E.lista("n")[1] and 1 or Pn.ue or 4 }, { id = "b", etq = "Barra (N, V, M)", valor = b0, min = 1, max = #an.barras },
    { id = "p", etq = "Sección x / L", valor = Pn.up or 0.5, min = 0, max = 1 }, { id = "n", etq = "Nudo (reacción)", valor = n0, min = 1, max = #m.nudos } }
  for i = 1, #extra do c[#c + 1] = extra[i] end
  D.form({ titulo = tit, campos = c, aceptar = function(v)
    local ef, u, nom
    if v.e <= 3 then
      local n = floor(v.n)
      if not (m.nudos[n].ap and m.nudos[n].ap[1] + m.nudos[n].ap[2] + m.nudos[n].ap[3] > 0) then return "El nudo " .. n .. " no tiene apoyo" end
      local d = v.e == 1 and 2 or v.e == 2 and 1 or 3
      ef, u, nom = { t = "R", n = n, d = d }, d == 3 and "momento" or "fuerza", ({ "Rx", "Ry", "M" })[d] .. " en N" .. n
    else
      local b = an.barras[floor(v.b)]
      local q = ({ "M", "V", "N" })[v.e - 3]
      local x = b.bi + v.p * b.Lf
      ef = { t = q, b = b.id, x = x, izq = v.p >= 1, sg = q ~= "N" and A.signo(an, b.id) or 1 }
      u, nom = q == "M" and "momento" or "fuerza", q .. " en B" .. b.id .. ", x = " .. U.len(x, 4) .. " " .. U.lu
    end
    Pn.ue, Pn.ub, Pn.up = v.e, floor(v.b), v.p
    fn(cam, ef, nom, u, v)
  end })
end
function Pn.influencia(H)
  H.con_analisis(function()
    pedir_efecto("Línea de influencia", {}, function(cam, ef, nom, u)
      E.lanzar("Línea de influencia", function() return I.linea(E.an, cam, ef) end, function(li)
        H.poner({ que = "li", li = li, cam = cam, s = li.max >= -li.min and li.smax or li.smin, nom = nom, u = u, fe = U.factor(u) / U.factor("fuerza") })
      end)
    end)
  end)
end
function Pn.tabla_li(r)
  local li = r.li
  local fe, ul = r.fe, U.factor("long")
  W.abrir({ titulo = "Influencia de " .. r.nom, pest = { { nom = "Ordenadas", bloques = function()
    local a = { cab = { "s", "Barra", "x", "η" }, filas = {} }
    for i = 1, #li.tr do
      local t = li.tr[i]
      local s0 = 0
      for q = 1, #r.cam do if r.cam[q].b == t.k then s0 = r.cam[q].s0 end end
      local n = max(2, floor(10 * (t.b - t.a) / (li.L / #r.cam) + 0.5))
      for j = (i > 1 and t.k == li.tr[i - 1].k and ({ N = 0, V = 0 })[li.ef.t] == nil) and 1 or 0, n do
        local x = (t.b - t.a) * j / n
        a.filas[#a.filas + 1] = { U.len(t.a + x, 5), t.k, U.len(t.a + x - s0, 5), fe * Po.eval(t.p, x) }
      end
    end
    return { "Máximo η = " .. num(fe * li.max) .. " en s = " .. U.len(li.smax, 4) .. " " .. U.lu, "Mínimo η = " .. num(fe * li.min) .. " en s = " .. U.len(li.smin, 4) .. " " .. U.lu,
      "Área positiva = " .. num(fe * ul * li.Ap) .. "   Área negativa = " .. num(fe * ul * li.An), "s: distancia recorrida; x: desde el inicio de la barra.", a }
  end } } })
end

function Pn.movil(H)
  H.con_analisis(function()
    local it = {}
    for i = 1, #E.m.trenes do it[i] = E.m.trenes[i].nom end
    pedir_efecto("Carga móvil", { { id = "t", etq = "Tren", tipo = "opcion", opciones = it, valor = min(E.m.tren or 1, #it) }, { id = "s", etq = "Buscar", tipo = "opcion", opciones = { "máximo", "mínimo" }, valor = Pn.us or 1 } }, function(cam, ef, nom, u, v)
      E.m.tren, Pn.us = v.t, v.s
      local tr = E.m.trenes[v.t]
      E.lanzar("Posición más desfavorable", function()
        local li = I.linea(E.an, cam, ef)
        return { li, I.peor(li, tr, v.s == 1 and 1 or -1, ef.t == "M") }
      end, function(q)
        H.poner({ que = "tren", li = q[1], cam = cam, p = q[2], s = q[2].s, tr = tr, nom = nom, u = u, sig = v.s == 1 and 1 or -1, fe = U.factor(u) / U.factor("fuerza") })
      end)
    end)
  end)
end
function Pn.desglose(r)
  local p, li, u = r.p, r.li, r.u
  W.abrir({ titulo = (r.sig > 0 and "Máximo de " or "Mínimo de ") .. r.nom, pest = { { nom = "Desglose", bloques = function()
    local det = {}
    I.suma(li, p.veh, p.d, p.s, p.sen, r.sig, det)
    local a = { cab = { "Eje", "P", "s", "η", "P·η" }, filas = {} }
    for i, e in ipairs(det) do a.filas[i] = { i, K("fuerza", e[1]), U.len(e[2], 5), r.fe * e[3], e[4] and K(u, e[1] * e[3]) or "no suma" } end
    local s = r.sig > 0 and "positiva" or "negativa"
    local pl = p.im > 0 and " · (1 + " .. num(p.im) .. ")" or ""
    return { "Vehículo: " .. p.veh.nom .. (p.sen > 0 and ", avanza a la derecha" or ", avanza a la izquierda"), a,
      "Σ P·η = " .. num(K(u, p.P)) .. " " .. U.etiqueta(u),
      r.tr.w > 0 and "Carril: " .. num(K("dist", r.tr.w)) .. " " .. U.etiqueta("dist") .. " por el área " .. s .. " = " .. num(K(u, p.W)) .. " " .. U.etiqueta(u) or "Sin carga de carril.",
      "Total = " .. (p.factor ~= 1 and num(p.factor) .. " · " or "") .. (p.k ~= 1 and num(p.k) .. " · " or "") .. "[ " .. num(K(u, p.P)) .. pl .. " + " .. num(K(u, p.W)) .. " ]",
      { t = "= " .. num(K(u, p.v)) .. " " .. U.etiqueta(u) },
      r.tr.hl and "HL-93: se toma el mayor entre camión (4.3 a 9 m entre ejes traseros) y tándem; en momento negativo, también 90 % de dos camiones a 15 m o más. El impacto no se aplica al carril y los ejes que alivian no se suman." or "Tren propio: todos los ejes que estén sobre el carril suman." }
  end } } })
end

function Pn.env_movil(H)
  H.con_analisis(function()
    local cam = rec()
    if not cam then return D.aviso("Defina el carril: seleccione sus barras y use Definir, Carril") end
    local it = {}
    for i = 1, #E.m.trenes do it[i] = E.m.trenes[i].nom end
    D.form({ titulo = "Envolvente móvil", campos = { { id = "q", etq = "Efecto", tipo = "opcion", opciones = { "Momento M", "Cortante V", "Axial N" }, valor = 1 }, { id = "t", etq = "Tren", tipo = "opcion", opciones = it, valor = min(E.m.tren or 1, #it) },
      { id = "n", etq = "Partes por barra", valor = 10, min = 2, max = 20 }, { id = "b", etq = "Barras", tipo = "opcion", opciones = { "las del carril", "todas" }, valor = 1 } }, aceptar = function(v)
        local q, bs = ({ "M", "V", "N" })[v.q], {}
        if v.b == 1 then for i = 1, #cam do bs[i] = cam[i].b end else for i = 1, #E.an.barras do bs[i] = i end end
        E.m.tren = v.t
        E.lanzar("Envolvente móvil", function() return I.envolvente(E.an, cam, bs, q, E.m.trenes[v.t], floor(v.n), E.paso) end, function(env)
          H.poner({ que = "env", env = env, campo = q, tit = "Envolvente móvil de " .. q .. " - " .. it[v.t] })
        end)
      end })
  end)
end
function Pn.env_combos(H)
  if #E.m.combos == 0 then return aviso("No hay combinaciones") end
  D.form({ titulo = "Envolvente", campos = { { id = "q", etq = "Efecto", tipo = "opcion", opciones = { "Momento M", "Cortante V", "Axial N" }, valor = 1 }, { id = "d", etq = "De", tipo = "opcion", opciones = { "combinaciones", "casos", "todo" }, valor = 1 } }, aceptar = function(v)
    H.con_analisis(function()
      local q, l, n = ({ "M", "V", "N" })[v.q], {}, #E.m.casos
      if v.d ~= 1 then for c = 1, n do l[#l + 1] = c end end
      if v.d ~= 2 then for c = 1, #E.m.combos do l[#l + 1] = n + c end end
      E.lanzar("Envolvente", function()
        local es = {}
        for i = 1, #l do es[i] = E.est(l[i]) end
        return I.envolvente_est(E.an, es, q, 16, E.paso)
      end, function(env) H.poner({ que = "env", env = env, campo = q, lista = l, tit = "Envolvente de " .. q }) end)
    end)
  end })
end
function Pn.tabla_env(r)
  local env, u = r.env, Z.CANT[r.campo]
  W.abrir({ titulo = r.tit, pest = { { nom = r.campo .. " (" .. U.etiqueta(u) .. ")", bloques = function()
    local a = { cab = { "Barra", "x", "máx", r.lista and "comb." or "", "mín", r.lista and "comb." or "" }, filas = {} }
    for k = 1, #E.an.barras do
      if env[k] then
        local g = r.campo ~= "N" and A.signo(E.an, k) or 1
        for i, t in ipairs(env[k]) do
          local mx, mn, c1, c2 = t[2], t[3], t[4], t[5]
          if g < 0 then mx, mn, c1, c2 = -mn, -mx, c2, c1 end
          a.filas[#a.filas + 1] = { i == 1 and k or "", U.len(t[1], 4), K(u, mx), r.lista and E.nombre(r.lista[c1]) or "", K(u, mn), r.lista and E.nombre(r.lista[c2]) or "" }
        end
      end
    end
    return { a }
  end } } })
end
return Pn
