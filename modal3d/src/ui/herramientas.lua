-- ui/herramientas.lua - Menus, herramientas de dibujo, asignaciones y vista de resultados.
local C = require("ui.camara")
local E = require("ui.estado")
local Z = require("ui.lienzo")
local D = require("ui.dialogo")
local W = require("ui.visor")
local T = require("ui.tema")
local U = require("ui.unidades")
local M = require("core.modelo")
local Pn = require("ui.paneles")
local H = { tool = "sel", menu = nil, pts = {}, msg = nil, x = 0, y = 0 }
local floor, abs, max, min, sqrt = math.floor, math.abs, math.max, math.min, math.sqrt
local col = T.col
local SW, SH = 318, 212
local BARRA, PIE, LADO = 16, 15, 18

function H.size(w, h)
  SW, SH = w, h
  C.x0, C.y0, C.w, C.h = 0, BARRA, w - LADO, h - BARRA - PIE
  D.size(w, h); W.size(w, h)
end

local function aviso(s) H.msg = s; E.pintar() end
H.aviso = aviso
local function K(c, v) return v * U.factor(c) end          -- a presentacion
local function I(c, v) return U.a_interna(c, v) end
local function et(s, c) return s .. " (" .. U.etiqueta(c) .. ")" end

-- ------------------------------------------------------------ vista
function H.encuadrar() C.encuadrar(E.m); E.pintar() end
local function planos()                -- cotas o ejes de la vista plana actual
  local m, r = E.m, {}
  if C.modo == "XY" then r[1] = 0; for i = 1, #m.pisos do r[#r + 1] = m.pisos[i].z end
  else local e = C.modo == "XZ" and m.ejes.y or m.ejes.x; for i = 1, #e do r[i] = e[i] end end
  if #r == 0 then r[1] = 0 end
  return r
end
function H.vista(v, k)
  C.modo = v
  if v ~= "3D" then local p = planos(); C.plano = p[max(1, min(#p, k or (v == "XY" and #p or 1)))] end
  H.pts = {}
  C.prep(); H.encuadrar()
end
function H.plano(s)
  if C.modo == "3D" then return end
  local p, k = planos(), 1
  for i = 1, #p do if abs(p[i] - C.plano) < abs(p[k] - C.plano) then k = i end end
  C.plano = p[max(1, min(#p, k + s))]
  H.pts = {}; C.prep(); E.pintar()
end
local function nombre_vista()
  if C.modo == "3D" then return "3D" end
  local p = planos()
  for i = 1, #p do
    if abs(p[i] - C.plano) < 1e-3 then
      if C.modo == "XY" then return "Planta " .. (i == 1 and "base" or "P" .. (i - 1)) end
      return "Eje " .. (C.modo == "XZ" and tostring(i) or string.char(64 + i))
    end
  end
  return C.modo
end
local ORD = { ["3D"] = "XY", XY = "XZ", XZ = "YZ", YZ = "3D" }
function H.ciclar_vista()
  if E.m.tipo == "XZ" then H.vista(C.modo == "XZ" and "3D" or "XZ")
  elseif E.m.tipo == "XY" then H.vista(C.modo == "XY" and "3D" or "XY")
  else H.vista(ORD[C.modo]) end
end

-- ------------------------------------------------------------ resultados
function H.modelar()
  Z.r = nil
  if timer then timer.stop() end
  H.anim = nil; E.pintar()
end
local function ver_res(r)
  r.f = r.f or (Z.r and Z.r.f) or 1
  r.comp = r.comp or (Z.r and Z.r.comp) or 0
  H.tool, H.pts, H.anim = "sel", {}, nil
  -- los datos se preparan por partes; mientras, sigue visible el resultado anterior
  E.lanzar("Preparando", function() Z.preparar(r, E.paso); return true end, function() Z.r = r end)
end
H.ver_res = ver_res
function H.con_analisis(fn)
  if E.an then return fn() end
  E.lanzar("Análisis estático", E.f_estatico, function()
    if E.m.pd and E.m.pd.on then aviso("P-Delta: " .. (E.an.pd_it or 0) .. " iteraciones") end
    fn()
  end)
end
function H.resultado(que)
  if #E.m.barras + #E.m.laminas == 0 then return aviso("Dibuje primero la estructura") end
  if #E.m.barras == 0 and Z.CAMPOS[que] then return aviso("Sin barras: use L (láminas)") end
  H.con_analisis(function()
    local r = Z.r or { fuente = "caso", c = Z.caso }
    if que == "reac" and r.fuente == "sismo" then return aviso("Las reacciones se ven por caso o combinación") end
    local n = {}
    for k, v in pairs(r) do n[k] = v end
    n.que, n.fase = que, nil
    ver_res(n)
  end)
end
function H.modal()
  E.lanzar("Análisis", E.f_modal, function()
    ver_res({ que = "def", fuente = "modo", k = 1 })
    if E.mod.aviso then aviso(E.mod.aviso) end
  end)
end
function H.sismo(d)
  if E.m.tipo == "XY" then return aviso("Una parrilla no tiene sismo horizontal") end
  if d == 2 and E.m.tipo == "XZ" then d = 1 end
  E.lanzar("Análisis", E.f_sismo, function() ver_res({ que = "def", fuente = "sismo", d = d or 1 }) end)
end
function H.animar()
  if not (Z.r and Z.r.que == "def") then return end
  H.anim = not H.anim
  if H.anim then H.fase = 0; timer.start(0.08) else Z.r.fase = nil; timer.stop() end
  E.pintar()
end
function H.animar_th()                   -- respuesta del edificio en el tiempo
  -- escala fija con el desplazamiento maximo de toda la historia
  local V, mx = require("core.vibra"), 1e-12
  mx = abs((V.maximo(V.piso(E.th, #E.th.niv, "u"))))
  E.th.umax = mx
  Z.r = { que = "def", fuente = "th", i = 1, d = E.th.d, f = 1, comp = 0 }
  H.tool, H.pts = "sel", {}
  H.anim, H.fase = true, 0
  timer.start(0.08)
end
function H.siguiente(s)                 -- caso, combinacion, modo o direccion siguiente
  local r = Z.r
  if not r then
    Z.caso = (Z.caso - 1 + s) % #E.m.casos + 1
    return E.pintar()
  end
  r = E.copia(r); r.fase = nil
  if r.fuente == "caso" then r.c = (r.c - 1 + s) % (#E.m.casos + #E.m.combos) + 1
  elseif r.fuente == "modo" then r.k = (r.k - 1 + s) % E.mod.n + 1
  elseif r.fuente == "sismo" then if E.m.tipo ~= "XZ" then r.d = 3 - r.d end
  elseif r.fuente == "est" then if E.estat[3 - r.d] then r.d = 3 - r.d end end
  ver_res(r)
end
function H.elegir_caso()
  local m, it = E.m, {}
  for i = 1, #m.casos do it[i] = "Caso " .. m.casos[i].nom end
  if Z.r then for i = 1, #m.combos do it[#it + 1] = "Comb. " .. m.combos[i].nom end end
  D.menu({ titulo = "Caso de carga", items = it, sel = Z.r and Z.r.c or Z.caso, elegir = function(i)
    if Z.r then local q = Z.r.que; ver_res({ que = q, fuente = "caso", c = i }) else Z.caso = i end
    if i <= #m.casos then Z.caso = i end
  end })
end
local function componente()
  local it = {}
  for i = 0, 8 do it[i + 1] = Z.COMP[i] end
  D.menu({ titulo = "Resultado en láminas", items = it, sel = (Z.r and Z.r.comp or 0) + 1, elegir = function(i)
    if Z.r and Z.r.fuente == "sismo" then Z.r = nil end
    H.con_analisis(function()
      local r = Z.r and E.copia(Z.r) or { fuente = "caso", c = Z.caso }
      r.que, r.comp, r.fase = "lam", i - 1, nil
      ver_res(r)
    end)
  end })
end

-- ------------------------------------------------------------ dibujo
-- puntos de la rejilla del modelo (y sus proyecciones, guardadas)
local cand = {}
local function candidatos()
  if cand.c == C.ver and cand.e == E.ver then return cand end
  local m, r, visto = E.m, {}, {}
  local function pon(x, y, z, n)
    if not C.en_plano(x, y, z) then return end
    local k = floor(x * 1000 + 0.5) .. ";" .. floor(y * 1000 + 0.5) .. ";" .. floor(z * 1000 + 0.5)
    if visto[k] then return end
    visto[k] = true
    local px, py, pr = C.p(x, y, z)
    r[#r + 1] = { x, y, z, px, py, pr, n }
  end
  for n = 1, #m.nudos do local o = m.nudos[n]; pon(o[1], o[2], o[3], n) end
  local zs = { 0 }
  if m.tipo ~= "XY" then for i = 1, #m.pisos do zs[#zs + 1] = m.pisos[i].z end end
  local ys = m.tipo == "XZ" and { 0 } or m.ejes.y
  for _, z in ipairs(zs) do for _, y in ipairs(ys) do for _, x in ipairs(m.ejes.x) do pon(x, y, z) end end end
  r.c, r.e = C.ver, E.ver
  cand = r
  return r
end
local function cercano(x, y, rad, solo)
  local c, b, bd = candidatos(), nil, (rad or 12) ^ 2
  for i = 1, #c do
    local p = c[i]
    if not solo or p[7] then
      local e = (p[4] - x) ^ 2 + (p[5] - y) ^ 2
      if e < bd - 4 or (b and abs(e - bd) <= 4 and p[6] > b[6]) then b, bd = p, min(bd, e) end
    end
  end
  return b
end

local function terminar_nudo(n)          -- un nudo nuevo sobre una barra la parte
  M.partir_en(E.m, n)
end
local function poner_barra(p)
  local q = H.pts[1]
  if not q then H.pts[1] = p; return end
  if q[1] == p[1] and q[2] == p[2] and q[3] == p[3] then return end
  E.guardar_paso()
  local a, b = M.nudo(E.m, q[1], q[2], q[3]), M.nudo(E.m, p[1], p[2], p[3])
  terminar_nudo(a); terminar_nudo(b)
  local vert = abs(q[1] - p[1]) + abs(q[2] - p[2]) < 1e-6
  local s = vert and (H.sec_col or min(2, #E.m.secs)) or (H.sec_viga or 1)
  local _, ya = M.barra(E.m, a, b, s, H.cer and { cer = true } or nil)
  H.pts = { p }
  E.cambio()
  if ya then aviso("Esa barra ya existe") end
end
local function losa_o_muro(a, b, c, d)
  E.guardar_paso()
  local n = {}
  for i, p in ipairs({ a, b, c, d }) do n[i] = M.nudo(E.m, p[1], p[2], p[3]) end
  local horiz = abs(a[3] - b[3]) + abs(a[3] - c[3]) < 1e-6
  local mem = horiz and not H.losa_rigida
  local _, ya = M.lamina(E.m, n[1], n[2], n[3], n[4], horiz and (H.esp_losa or 1) or (H.esp_muro or min(2, #E.m.esps)), mem)
  E.cambio()
  aviso(ya and "Esa lámina ya existe" or (mem and "Losa agregada (reparte carga a las vigas)" or "Lámina agregada"))
end
local function celda(x, y)               -- celda de la rejilla bajo el cursor, en vistas planas
  local m = E.m
  local a = (x - C.ox) / C.s
  local b = (C.oy - y) / C.s
  local u, v = (C.modo == "YZ" and C.cy or C.cx) + a, (C.modo == "XY" and C.cy or C.cz) + b
  local eu, ev = C.modo == "YZ" and m.ejes.y or m.ejes.x, m.ejes.y
  if C.modo ~= "XY" then ev = { 0 }; for i = 1, #m.pisos do ev[i + 1] = m.pisos[i].z end end
  local function tr(e, w) for i = 1, #e - 1 do if w > e[i] and w < e[i + 1] then return e[i], e[i + 1] end end end
  local u0, u1 = tr(eu, u)
  local v0, v1 = tr(ev, v)
  if not u0 or not v0 then return end
  local function pt(p, q)
    if C.modo == "XY" then return { p, q, C.plano } elseif C.modo == "XZ" then return { p, C.plano, q } end
    return { C.plano, p, q }
  end
  return pt(u0, v0), pt(u1, v0), pt(u1, v1), pt(u0, v1)
end

local function tocar_sel(x, y)
  local s = E.sel
  local p = cercano(x, y, 7, true)
  if p then s.n[p[7]] = not s.n[p[7]] or nil; return "Nudo " .. p[7] end
  local mejor, bd = nil, 6
  for i = 1, #E.m.barras do
    local b = E.m.barras[i]
    if Z.visible({ b.i, b.j }) then
      local a, c = E.m.nudos[b.i], E.m.nudos[b.j]
      local x1, y1 = C.p(a[1], a[2], a[3]); local x2, y2 = C.p(c[1], c[2], c[3])
      local dx, dy = x2 - x1, y2 - y1
      local l2 = dx * dx + dy * dy
      if l2 > 0 then
        local t = max(0, min(1, ((x - x1) * dx + (y - y1) * dy) / l2))
        local d = sqrt((x - x1 - t * dx) ^ 2 + (y - y1 - t * dy) ^ 2)
        if d < bd then mejor, bd, H.t_barra = i, d, t end
      end
    end
  end
  if mejor then
    if Z.r then return nil, mejor end
    s.b[mejor] = not s.b[mejor] or nil
    return "Barra " .. mejor .. "  " .. E.m.secs[E.m.barras[mejor].s].nom
  end
  if Z.r and Z.r.que ~= "lam" then return end
  local fr
  for i = 1, #E.m.laminas do
    local l = E.m.laminas[i]
    if Z.visible(l.n) then
      local dentro, prof, X, Y = false, 0, {}, {}
      for k = 1, 4 do local o = E.m.nudos[l.n[k]]; local pr; X[k], Y[k], pr = C.p(o[1], o[2], o[3]); prof = prof + pr end
      local j = 4
      for k = 1, 4 do
        if (Y[k] > y) ~= (Y[j] > y) and x < (X[j] - X[k]) * (y - Y[k]) / (Y[j] - Y[k]) + X[k] then dentro = not dentro end
        j = k
      end
      if dentro and (not fr or prof > fr[2]) then fr = { i, prof } end
    end
  end
  if fr then
    if Z.r then return nil, nil, fr[1] end
    s.l[fr[1]] = not s.l[fr[1]] or nil
    return (E.m.laminas[fr[1]].mem and "Losa " or "Lámina ") .. fr[1]
  end
end

-- ------------------------------------------------------------ seleccion y asignaciones
local function sel_por(fn_b, fn_n, fn_l)
  E.sin_sel()
  local m = E.m
  for i = 1, #m.barras do local b = m.barras[i]; if fn_b and Z.visible({ b.i, b.j }) and fn_b(b, m.nudos[b.i], m.nudos[b.j]) then E.sel.b[i] = true end end
  for i = 1, #m.nudos do if fn_n and Z.visible({ i }) and fn_n(m.nudos[i]) then E.sel.n[i] = true end end
  for i = 1, #m.laminas do if fn_l and Z.visible(m.laminas[i].n) and fn_l(m.laminas[i]) then E.sel.l[i] = true end end
  local t, n, b, l = E.cuantos()
  aviso(t .. " seleccionados: " .. n .. " nudos, " .. b .. " barras, " .. l .. " láminas")
end
local si = function() return true end
local function menu_sel()
  D.menu({ titulo = "Seleccionar (en la vista actual)", items = { "Todo", "Nada", "Columnas", "Vigas", "Diagonales", "Nudos de la base", "Nudos", "Losas", "Muros", "Por sección..." },
    elegir = function(i)
      if i == 1 then sel_por(si, si, si) elseif i == 2 then sel_por()
      elseif i == 3 then sel_por(function(_, a, b) return abs(a[1] - b[1]) + abs(a[2] - b[2]) < 1e-3 end)
      elseif i == 4 then sel_por(function(_, a, b) return abs(a[3] - b[3]) < 1e-3 end)
      elseif i == 5 then sel_por(function(_, a, b) return abs(a[3] - b[3]) > 1e-3 and abs(a[1] - b[1]) + abs(a[2] - b[2]) > 1e-3 end)
      elseif i == 6 then sel_por(nil, function(o) return abs(o[3]) < 1e-3 end)
      elseif i == 7 then sel_por(nil, si)
      elseif i == 8 then sel_por(nil, nil, function(l) return l.mem end)
      elseif i == 9 then sel_por(nil, nil, function(l) return not l.mem end)
      else
        local it = {}
        for k = 1, #E.m.secs do it[k] = E.m.secs[k].nom end
        D.menu({ titulo = "Sección", items = it, elegir = function(k) sel_por(function(b) return b.s == k end) end })
      end
    end })
end
H.menu_sel = menu_sel

local QUE = { n = "nudos", b = "barras", l = "láminas o losas" }
local function con(t, fn)
  if Z.r then H.modelar() end
  local l = E.lista(t)
  if #l == 0 then return aviso("Seleccione primero " .. QUE[t]) end
  fn(l)
end
local function aplicar(fn, txt) E.guardar_paso(); fn(); E.cambio(); if txt then aviso(txt) end end

function H.apoyos()
  con("n", function(l)
    D.menu({ titulo = "Apoyo en " .. #l .. " nudo(s)", items = { "Empotrado", "Articulado (fijo)", "Rodillo en X (libre ux)", "Rodillo en Y (libre uy)", "Rodillo (solo uz)", "Por grado de libertad...", "Resortes...", "Quitar apoyo" },
      elegir = function(i)
        local P = { { 1, 1, 1, 1, 1, 1 }, { 1, 1, 1, 0, 0, 0 }, { 0, 1, 1, 0, 0, 0 }, { 1, 0, 1, 0, 0, 0 }, { 0, 0, 1, 0, 0, 0 } }
        local o = E.m.nudos[l[1]]
        if P[i] then aplicar(function() for _, n in ipairs(l) do E.m.nudos[n].ap = E.copia(P[i]) end end, "Apoyo asignado")
        elseif i == 6 then
          local c, no = {}, { "ux", "uy", "uz", "rx", "ry", "rz" }
          for d = 1, 6 do c[d] = { id = d, etq = no[d], tipo = "opcion", opciones = { "libre", "fijo" }, valor = (o.ap and o.ap[d] or 0) + 1 } end
          D.form({ titulo = "Restricciones", campos = c, aceptar = function(v)
            aplicar(function() for _, n in ipairs(l) do local a = {}; for d = 1, 6 do a[d] = v[d] - 1 end; E.m.nudos[n].ap = a end end)
          end })
        elseif i == 7 then
          local c, no = {}, { "kx", "ky", "kz", "krx", "kry", "krz" }
          for d = 1, 6 do local u = d < 4 and "rig" or "rigrot"; c[d] = { id = d, etq = et(no[d], u), valor = K(u, o.kr and o.kr[d] or 0), min = 0 } end
          D.form({ titulo = "Apoyo elástico", campos = c, aceptar = function(v)
            aplicar(function()
              for _, n in ipairs(l) do
                local a, s = {}, 0
                for d = 1, 6 do a[d] = I(d < 4 and "rig" or "rigrot", v[d]); s = s + a[d] end
                E.m.nudos[n].kr = s > 0 and a or nil
              end
            end)
          end })
        else aplicar(function() for _, n in ipairs(l) do E.m.nudos[n].ap, E.m.nudos[n].kr = nil, nil end end) end
      end })
  end)
end

local function caso_op(id) local it = {}; for i = 1, #E.m.casos do it[i] = E.m.casos[i].nom end; return { id = "c", etq = "Caso", tipo = "opcion", opciones = it, valor = Z.caso } end
function H.carga_nudo()
  con("n", function(l)
    local c, no = { caso_op() }, { "Fx", "Fy", "Fz (+ arriba)", "Mx", "My", "Mz" }
    for d = 1, 6 do c[d + 1] = { id = d, etq = et(no[d], d < 4 and "fuerza" or "momento"), valor = 0 } end
    for _, q in ipairs(E.m.cn) do if q.c == Z.caso and q.n == l[1] then for d = 1, 6 do c[d + 1].valor = K(d < 4 and "fuerza" or "momento", q.f[d] or 0) end end end
    D.form({ titulo = "Carga en " .. #l .. " nudo(s) (reemplaza)", campos = c, aceptar = function(v)
      aplicar(function()
        local s, r = {}, {}
        for _, n in ipairs(l) do s[n] = true end
        for _, q in ipairs(E.m.cn) do if not (q.c == v.c and s[q.n]) then r[#r + 1] = q end end
        local z = 0
        for d = 1, 6 do z = z + abs(v[d]) end
        if z > 0 then
          for _, n in ipairs(l) do local f = {}; for d = 1, 6 do f[d] = I(d < 4 and "fuerza" or "momento", v[d]) end; r[#r + 1] = { c = v.c, n = n, f = f } end
        end
        E.m.cn, Z.caso = r, v.c
      end)
    end })
  end)
end
local DIR = { "G", "X", "Y", "Z", "1", "2", "3" }
local DIRN = { "Gravedad (abajo +)", "X global", "Y global", "Z global (arriba +)", "1 local", "2 local", "3 local" }
function H.carga_barra()
  con("b", function(l)
    D.menu({ titulo = "Carga en " .. #l .. " barra(s)", items = { "Distribuida en toda la barra", "Distribuida parcial o trapecial", "Puntual", "Momento puntual", "Borrar las del caso actual" }, elegir = function(i)
      if i == 5 then
        return aplicar(function()
          local s, r = {}, {}
          for _, b in ipairs(l) do s[b] = true end
          for _, q in ipairs(E.m.cb) do if not (q.c == Z.caso and s[q.b]) then r[#r + 1] = q end end
          E.m.cb = r
        end, "Cargas de " .. E.m.casos[Z.caso].nom .. " borradas")
      end
      local u = i <= 2 and "dist" or i == 3 and "fuerza" or "momento"
      local c = { caso_op(), { id = "dir", etq = i == 4 and "Eje del momento" or "Dirección", tipo = "opcion", opciones = DIRN, valor = i == 4 and 7 or 1 },
                  { id = "w1", etq = et(i <= 2 and "w inicial" or i == 3 and "P" or "M", u), valor = U.defecto(u) } }
      if i == 2 then
        c[4] = { id = "w2", etq = et("w final", u), valor = U.defecto(u) }
        c[5] = { id = "a", etq = et("Desde", "long"), valor = 0, min = 0 }
        c[6] = { id = "z", etq = et("Hasta (0 = fin)", "long"), valor = 0, min = 0 }
      elseif i > 2 then
        c[4] = { id = "a", etq = "Posición", valor = 0.5, min = 0 }
        c[5] = { id = "rel", etq = "Medida", tipo = "opcion", opciones = { "fracción de L", U.etiqueta("long") } }
      else c[3].etq = et("w", u) end
      D.form({ titulo = "Carga en barra (se agrega)", campos = c, aceptar = function(v)
        if i > 2 and v.rel == 1 and v.a > 1 then return "La fracción va de 0 a 1" end
        aplicar(function()
          for _, b in ipairs(l) do
            local o = E.m.barras[b]
            local p, q = E.m.nudos[o.i], E.m.nudos[o.j]
            local L = sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2)
            local t = { c = v.c, b = b, t = i <= 2 and "w" or i == 3 and "P" or "M", dir = DIR[v.dir], w1 = I(u, v.w1) }
            if i == 2 then
              t.w2, t.a = I(u, v.w2), min(I("long", v.a), L)
              if v.z > 0 then t.z = max(t.a, min(I("long", v.z), L)) end
            elseif i > 2 then t.a = v.rel == 1 and v.a * L or min(I("long", v.a), L) end
            E.m.cb[#E.m.cb + 1] = t
          end
          Z.caso = v.c
        end)
      end })
    end })
  end)
end
function H.carga_area()
  con("l", function(l)
    D.menu({ titulo = "Carga en " .. #l .. " lámina(s)", items = { "Uniforme", "Empuje triangular (suelo o agua)", "Borrar las del caso actual" }, elegir = function(i)
      if i == 3 then
        return aplicar(function()
          local s, r = {}, {}
          for _, b in ipairs(l) do s[b] = true end
          for _, q in ipairs(E.m.ca) do if not (q.c == Z.caso and s[q.l]) then r[#r + 1] = q end end
          E.m.ca = r
        end, "Cargas borradas")
      end
      local c = { caso_op(), { id = "dir", etq = "Dirección", tipo = "opcion", opciones = { "Gravedad (abajo +)", "X global", "Y global", "Z global (arriba +)", "Normal a la lámina" }, valor = i == 1 and 1 or 5 } }
      if i == 1 then c[3] = { id = "q", etq = et("q", "pres"), valor = 1 }
      else
        c[3] = { id = "q", etq = et("K·γ", "peso"), valor = K("peso", 6) }
        c[4] = { id = "z0", etq = et("Cota sin presión", "long"), valor = K("long", E.m.pisos[#E.m.pisos] and E.m.pisos[#E.m.pisos].z or 3) }
      end
      D.form({ titulo = i == 1 and "Carga por área (se agrega)" or "Empuje q = K·γ·(z0 - z)", campos = c, aceptar = function(v)
        aplicar(function()
          for _, b in ipairs(l) do
            E.m.ca[#E.m.ca + 1] = { c = v.c, l = b, q = I(i == 1 and "pres" or "peso", v.q), dir = ({ "G", "X", "Y", "Z", "N" })[v.dir], z0 = i == 2 and I("long", v.z0) or nil }
          end
          Z.caso = v.c
        end)
      end })
    end })
  end)
end
function H.asignar_seccion()
  con("b", function(l)
    local it = {}
    for k = 1, #E.m.secs do it[k] = E.m.secs[k].nom end
    D.menu({ titulo = "Sección para " .. #l .. " barra(s)", items = it, sel = E.m.barras[l[1]].s, elegir = function(k)
      aplicar(function() for _, b in ipairs(l) do E.m.barras[b].s = k end end, "Sección " .. E.m.secs[k].nom)
    end })
  end)
end
function H.asignar_espesor()
  con("l", function(l)
    local it, o = {}, E.m.laminas[l[1]]
    for k = 1, #E.m.esps do it[k] = E.m.esps[k].nom end
    D.form({ titulo = "Láminas", campos = { { id = "e", etq = "Espesor", tipo = "opcion", opciones = it, valor = o.e },
      { id = "t", etq = "Comportamiento", tipo = "opcion", opciones = { "Lámina (con rigidez)", "Solo reparte carga" }, valor = o.mem and 2 or 1 },
      { id = "r", etq = "Reparto de losa", tipo = "opcion", opciones = { "Dos sentidos", "Un sentido, X", "Un sentido, Y" }, valor = o.rep == "1x" and 2 or o.rep == "1y" and 3 or 1 } },
      aceptar = function(v)
        aplicar(function()
          for _, k in ipairs(l) do local q = E.m.laminas[k]; q.e, q.mem, q.rep = v.e, v.t == 2 or nil, ({ nil, "1x", "1y" })[v.r] end
        end)
      end })
  end)
end
function H.conexiones()
  con("b", function(l)
    local o = E.m.barras[l[1]]
    D.form({ titulo = "Conexiones de " .. #l .. " barra(s)", campos = {
      { id = "t", etq = "Tipo", tipo = "opcion", opciones = { "Marco (flexión)", "Armadura (solo axial)" }, valor = o.cer and 2 or 1 },
      { id = "ri", etq = "Rótula en i", tipo = "opcion", opciones = { "no", "sí" }, valor = o.ri and 2 or 1 },
      { id = "rj", etq = "Rótula en j", tipo = "opcion", opciones = { "no", "sí" }, valor = o.rj and 2 or 1 },
      { id = "bi", etq = et("Brazo rígido en i", "long"), valor = K("long", o.bi or 0), min = 0 },
      { id = "bj", etq = et("Brazo rígido en j", "long"), valor = K("long", o.bj or 0), min = 0 },
      { id = "ang", etq = "Giro de la sección (°)", valor = o.ang or 0 } },
      aceptar = function(v)
        aplicar(function()
          for _, k in ipairs(l) do
            local b = E.m.barras[k]
            b.cer, b.ri, b.rj = v.t == 2 or nil, v.ri == 2 or nil, v.rj == 2 or nil
            b.bi, b.bj, b.ang = v.bi > 0 and I("long", v.bi) or nil, v.bj > 0 and I("long", v.bj) or nil, v.ang ~= 0 and v.ang or nil
          end
        end)
      end })
  end)
end
function H.brazos_auto()                 -- media dimension de la seccion que llega en la otra direccion
  con("b", function(l)
    aplicar(function()
      local m = E.m
      for _, k in ipairs(l) do
        local b = m.barras[k]
        local function mitad(n)
          local mx = 0
          local a, c = m.nudos[b.i], m.nudos[b.j]
          local v = abs(a[3] - c[3]) > 1e-3
          for i = 1, #m.barras do
            local o = m.barras[i]
            if i ~= k and (o.i == n or o.j == n) then
              local v2 = abs(m.nudos[o.i][3] - m.nudos[o.j][3]) > 1e-3
              if v2 ~= v and not o.cer then
                local s = m.secs[o.s]
                if v then mx = max(mx, (s.h or 0) / 2)
                else mx = max(mx, (abs(a[1] - c[1]) > abs(a[2] - c[2]) and (s.h or 0) or (s.b or s.h or 0)) / 2) end
              end
            end
          end
          return mx > 0 and mx or nil
        end
        if not b.cer then b.bi, b.bj = mitad(b.i), mitad(b.j) end
      end
    end, "Brazos rígidos según las secciones")
  end)
end
function H.masa_nudo()
  con("n", function(l)
    D.form({ titulo = "Peso adicional para la masa", campos = { { id = "w", etq = et("Peso por nudo", "fuerza"), valor = K("fuerza", (E.m.nudos[l[1]].m or 0) * 9.81), min = 0 } },
      aceptar = function(v) aplicar(function() for _, n in ipairs(l) do E.m.nudos[n].m = v.w > 0 and I("fuerza", v.w) / 9.81 or nil end end) end })
  end)
end
function H.borrar()
  local t = E.cuantos()
  if t == 0 then return aviso("Seleccione qué borrar") end
  if Z.r then return end
  aplicar(function() M.borrar(E.m, E.copia(E.sel.b), E.copia(E.sel.l), E.copia(E.sel.n), true); E.sin_sel() end, "Borrado (U deshace)")
end
function H.dividir()
  local lb, ll = E.lista("b"), E.lista("l")
  if #lb + #ll == 0 then return aviso("Seleccione barras o láminas") end
  local c = {}
  if #lb > 0 then c[1] = { id = "n", etq = "Partes de cada barra", valor = 2, min = 2, max = 20 } end
  if #ll > 0 then c[#c + 1] = { id = "nx", etq = "Láminas: partes en 1", valor = 4, min = 1, max = 12 }; c[#c + 1] = { id = "ny", etq = "Láminas: partes en 2", valor = 4, min = 1, max = 12 } end
  D.form({ titulo = "Dividir", campos = c, aceptar = function(v)
    aplicar(function()
      for _, k in ipairs(lb) do
        local b, n = E.m.barras[k], floor(v.n)
        local p, q = E.m.nudos[b.i], E.m.nudos[b.j]
        local P, a, L = {}, k, sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2)
        for i = 1, n - 1 do local s = i / n; P[i] = M.nudo(E.m, p[1] + (q[1] - p[1]) * s, p[2] + (q[2] - p[2]) * s, p[3] + (q[3] - p[3]) * s) end
        for i = 1, n - 1 do a = M.partir_barra(E.m, a, L / n, P[i]) end
      end
      for _, k in ipairs(ll) do M.dividir_lamina(E.m, k, floor(v.nx), floor(v.ny)) end
      E.sin_sel()
    end, "Dividido: " .. #E.m.nudos .. " nudos")
  end })
end
function H.replicar()
  local t = E.cuantos()
  if t == 0 then return aviso("Seleccione qué copiar") end
  D.form({ titulo = "Copiar la selección", campos = { { id = "x", etq = et("dx", "long"), valor = 0 }, { id = "y", etq = et("dy", "long"), valor = 0 },
    { id = "z", etq = et("dz", "long"), valor = K("long", E.m.pisos[1] and E.m.pisos[1].z or 3) }, { id = "n", etq = "Copias", valor = 1, min = 1, max = 20 } },
    aceptar = function(v)
      if v.x == 0 and v.y == 0 and v.z == 0 then return "Indique un desplazamiento" end
      aplicar(function()
        local m = E.m
        local lb, ll = E.lista("b"), E.lista("l")
        local cb, ca = E.copia(m.cb), E.copia(m.ca)
        for c = 1, floor(v.n) do
          local function nu(n) local o = m.nudos[n]; return M.nudo(m, o[1] + c * I("long", v.x), o[2] + c * I("long", v.y), o[3] + c * I("long", v.z)) end
          for _, k in ipairs(lb) do
            local b, e = m.barras[k], {}
            for q, w in pairs(b) do if q ~= "i" and q ~= "j" and q ~= "s" then e[q] = w end end
            local id, ya = M.barra(m, nu(b.i), nu(b.j), b.s, e)
            if not ya then for _, q in ipairs(cb) do if q.b == k then local w = E.copia(q); w.b = id; m.cb[#m.cb + 1] = w end end end
          end
          for _, k in ipairs(ll) do
            local a = m.laminas[k]
            local id, ya = M.lamina(m, nu(a.n[1]), nu(a.n[2]), nu(a.n[3]), nu(a.n[4]), a.e, a.mem)
            if not ya then m.laminas[id].rep = a.rep; for _, q in ipairs(ca) do if q.l == k then local w = E.copia(q); w.l = id; m.ca[#m.ca + 1] = w end end end
          end
        end
      end)
    end })
end
function H.nudo_exacto()
  local o = H.pts[1] or { 0, 0, 0 }
  D.form({ titulo = "Nudo por coordenadas", campos = { { id = "x", etq = et("X", "long"), valor = K("long", o[1]) }, { id = "y", etq = et("Y", "long"), valor = K("long", o[2]) }, { id = "z", etq = et("Z", "long"), valor = K("long", o[3]) } },
    aceptar = function(v)
      local p = { I("long", v.x), E.m.tipo == "XZ" and 0 or I("long", v.y), E.m.tipo == "XY" and 0 or I("long", v.z) }
      if H.tool == "barra" and H.pts[1] then poner_barra(p) return end
      aplicar(function() terminar_nudo(M.nudo(E.m, p[1], p[2], p[3])) end, "Nudo " .. #E.m.nudos)
      if H.tool == "barra" then H.pts = { p } end
    end })
end

function H.set_tool(t)
  if Z.r then H.modelar() end
  H.tool, H.pts, H.msg = t, {}, nil
  E.pintar()
end

-- ------------------------------------------------------------ archivo
local function pedir(t, campos, fn)
  D.form({ titulo = t, campos = campos, aceptar = function(v)
    local m = fn(v)
    if type(m) == "string" then return m end
    H.modelar(); E.abrir(m); Z.caso = 1
    H.vista(m.tipo == "XZ" and "XZ" or "3D")
    for c = 1, #m.casos do if #m.barras == 0 and m.casos[c].nom == "EMP" then Z.caso = c end end
    aviso(m.nom .. ": " .. #m.nudos .. " nudos, " .. #m.barras .. " barras")
  end })
end
local function lg(id, e, v) return { id = id, etq = et(e, "long"), valor = K("long", v), min = 1e-3 } end
local function en(id, e, v, a, b) return { id = id, etq = e, valor = v, min = a, max = b } end
H.plantillas = {
  { "Edificio de marcos (y muros)", function()
    pedir("Edificio", { en("nx", "Vanos en X", 2, 1, 6), en("ny", "Vanos en Y", 2, 1, 6), en("np", "Pisos", 3, 1, 12), lg("lx", "Luz en X", 6), lg("ly", "Luz en Y", 5), lg("h1", "Altura del piso 1", 3.5), lg("h", "Altura de los demás", 3),
      { id = "cm", etq = et("Sobrecarga CP", "pres"), valor = K("pres", 3) }, { id = "cv", etq = et("Carga CT", "pres"), valor = K("pres", 2) }, { id = "mu", etq = "Muros en X", tipo = "opcion", opciones = { "ninguno", "un eje", "dos ejes" } } }, function(v)
      return M.edificio({ nx = floor(v.nx), ny = floor(v.ny), np = floor(v.np), lx = I("long", v.lx), ly = I("long", v.ly), h = I("long", v.h), h1 = I("long", v.h1), cm = I("pres", v.cm), cv = I("pres", v.cv), muros = v.mu > 1 and v.mu - 1 or nil })
    end) end },
  { "Pórtico plano", function()
    pedir("Pórtico plano", { en("nx", "Vanos", 2, 1, 8), en("np", "Pisos", 2, 1, 12), lg("lx", "Luz", 6), lg("h", "Altura", 3), { id = "w", etq = et("w en vigas", "dist"), valor = K("dist", 20) } }, function(v)
      return M.portico({ nx = floor(v.nx), np = floor(v.np), lx = I("long", v.lx), h = I("long", v.h), w = I("dist", v.w) })
    end) end },
  { "Armadura plana", function()
    pedir("Armadura plana", { en("n", "Paneles (par)", 6, 2, 20), lg("l", "Largo del panel", 2), lg("h", "Peralte", 2), { id = "p", etq = et("P por nudo", "fuerza"), valor = K("fuerza", 10) } }, function(v)
      if v.n % 2 ~= 0 then return "Use un número par de paneles" end
      return M.armadura({ n = v.n, l = I("long", v.l), h = I("long", v.h), p = I("fuerza", v.p) })
    end) end },
  { "Parrilla", function()
    pedir("Parrilla", { en("nx", "Paneles en X", 3, 1, 8), en("ny", "Paneles en Y", 3, 1, 8), lg("lx", "Separación X", 2), lg("ly", "Separación Y", 2), { id = "p", etq = et("P por nudo", "fuerza"), valor = K("fuerza", 20) } }, function(v)
      return M.parrilla({ nx = floor(v.nx), ny = floor(v.ny), lx = I("long", v.lx), ly = I("long", v.ly), p = I("fuerza", v.p) })
    end) end },
  { "Muro de contención (elementos finitos)", function()
    pedir("Muro de contención", { lg("l", "Largo", 4), lg("h", "Altura", 3), lg("t", "Espesor", 0.25), en("nx", "Partes a lo largo", 4, 1, 12), en("nz", "Partes en altura", 6, 1, 12), { id = "k", etq = et("K·γ del suelo", "peso"), valor = K("peso", 6) } }, function(v)
      return M.muro({ l = I("long", v.l), h = I("long", v.h), t = I("long", v.t), nx = floor(v.nx), nz = floor(v.nz), k = I("peso", v.k) })
    end) end },
  { "Nave industrial", function()
    pedir("Nave industrial", { lg("l", "Luz", 12), lg("h", "Altura de columna", 5), lg("f", "Flecha del techo", 1.5), en("n", "Paneles (par)", 6, 4, 12), en("nm", "Módulos", 3, 1, 8), lg("s", "Separación", 5), { id = "w", etq = et("w en correas", "dist"), valor = K("dist", 1) } }, function(v)
      if v.n % 2 ~= 0 then return "Use un número par de paneles" end
      return M.nave({ l = I("long", v.l), h = I("long", v.h), f = I("long", v.f), n = v.n, nm = floor(v.nm), s = I("long", v.s), w = I("dist", v.w) })
    end) end },
  { "Torre de celosía", function()
    pedir("Torre", { lg("a", "Ancho en la base", 3), lg("b", "Ancho arriba", 1.2), en("n", "Tramos", 5, 1, 15), lg("h", "Altura por tramo", 2.5), { id = "w", etq = et("Fx por nudo", "fuerza"), valor = K("fuerza", 2) } }, function(v)
      return M.torre({ a = I("long", v.a), b = I("long", v.b), n = floor(v.n), h = I("long", v.h), w = I("fuerza", v.w) })
    end) end },
}
function H.menu_plantillas()
  local it = {}
  for i, p in ipairs(H.plantillas) do it[i] = p[1] end
  D.menu({ titulo = "Plantillas", items = it, ancho = 270, elegir = function(i) H.plantillas[i][2]() end })
end
function H.nuevo()
  D.menu({ titulo = "Modelo nuevo", items = { "Edificio o estructura 3D", "Pórtico o armadura plana (XZ)", "Parrilla (XY)", "Desde una plantilla..." }, elegir = function(i)
    if i == 4 then return H.menu_plantillas() end
    local m = M.nuevo(({ "3D", "XZ", "XY" })[i])
    if i == 2 then m.ejes.y = { 0 }; for _, p in ipairs(m.pisos) do p.d = false end elseif i == 3 then m.pisos = {} end
    H.modelar(); E.abrir(m); Z.caso = 1
    H.vista(i == 1 and "XY" or m.tipo)
    H.cer = false; H.set_tool("barra")
  end })
end
-- Biblioteca dentro del documento
H.bib = {}
function H.guardar_como()
  D.form({ titulo = "Guardar en este documento", campos = { { id = "n", etq = "Nombre", tipo = "texto", valor = E.m.nom, largo = 22 } }, aceptar = function(v)
    if v.n == "" then return "Escriba un nombre" end
    E.m.nom = v.n
    local k
    for i = 1, #H.bib do if H.bib[i].nom == v.n then k = i end end
    H.bib[k or #H.bib + 1] = E.copia(E.m)
    if document and document.markChanged then document.markChanged() end
    aviso("Guardado: " .. v.n .. ". Guarde también el documento (ctrl S)")
  end })
end
function H.abrir_guardado(borrar)
  if #H.bib == 0 then return aviso("No hay modelos guardados") end
  local it = {}
  for i = 1, #H.bib do it[i] = H.bib[i].nom end
  D.menu({ titulo = borrar and "Borrar modelo guardado" or "Abrir modelo", items = it, elegir = function(i)
    if borrar then table.remove(H.bib, i); aviso("Borrado")
    else H.modelar(); E.abrir(E.copia(H.bib[i])); Z.caso = 1; H.vista(E.m.tipo == "3D" and "3D" or E.m.tipo) end
  end })
end
function H.menu_unidades()
  local it, n = {}, {}
  for _, f in ipairs(U.fuerzas) do for _, l in ipairs(U.longitudes) do n[#n + 1] = f .. "-" .. l end end
  local fav = { "kN-m", "tf-m", "kgf-m", "kgf-cm", "N-mm", "kip-ft", "kip-in" }
  for i, s in ipairs(fav) do it[i] = s end
  it[#it + 1] = "Otra..."
  D.menu({ titulo = "Unidades", items = it, elegir = function(i)
    if fav[i] then U.set(fav[i]); aviso("Unidades: " .. fav[i])
    else D.menu({ titulo = "Unidades", items = n, elegir = function(k) U.set(n[k]) end }) end
    Pn.unidades()
  end })
end

H.AYUDA = {
  "DIBUJAR", "S seleccionar   B barra   K barra de armadura",
  "A losa o muro   N nudo por coordenadas", "clic en la rejilla o en un nudo; ESC corta la cadena",
  "Losas y muros: en planta o elevación, un clic", "dentro de la celda; en 3D, sus cuatro esquinas.", "",
  "VISTA", "Y cambia 3D, planta, elevaciones", ", y .  plano anterior y siguiente",
  "flechas: girar (3D) o mover   + y -: zoom", "E encuadrar   X secciones reales", "",
  "ASIGNAR (a lo seleccionado)", "P apoyos   C cargas   Q sección   supr borra", "U deshacer   TAB cambia el caso de carga", "",
  "RESULTADOS", "R calcula y muestra la deformada", "N axial  V cortante  M momento  T torsión",
  "D deformada  L láminas  F reacciones", "O modos   Z sismo   TAB: caso, modo o dirección",
  "espacio: animar   * y /: escala del diagrama", "clic en una barra: sus valores   ESC: volver a dibujar", "",
  "SIGNOS", "N + tracción. V = dM/dx.", "M3 + tracciona la cara inferior (cara -2).",
  "El momento se dibuja del lado traccionado.", "Ejes locales: 1 a lo largo; 2 hacia arriba en vigas", "y hacia +X en columnas; 3 = 1 x 2.",
}

-- ------------------------------------------------------------ menus
local function op(t, f, k) return { t, f, k } end
local function alterna(c) return function() Z.v[c] = not Z.v[c]; E.pintar() end end
H.menus = {
  { "Archivo", { op("Nuevo...", H.nuevo), op("Plantillas...", H.menu_plantillas), op("Guardar como...", H.guardar_como), op("Abrir...", function() H.abrir_guardado() end), op("Borrar guardado...", function() H.abrir_guardado(true) end),
    op("Unidades...", H.menu_unidades), op("Tema claro / oscuro", function() T.poner(not T.oscuro); E.pintar() end), op("Guía rápida", function() D.texto("Guía rápida", H.AYUDA) end, "H"), op("Acerca de", function() H.acerca() end) } },
  { "Modelo", { op("Seleccionar", function() H.set_tool("sel") end, "S"), op("Barra", function() H.cer = false; H.set_tool("barra") end, "B"), op("Barra de armadura", function() H.cer = true; H.set_tool("barra") end, "K"), op("Losa o muro", function() H.set_tool("area") end, "A"), op("Nudo exacto...", function() H.nudo_exacto() end, "N"),
    op("Ejes y pisos...", function() Pn.ejes(H) end), op("Materiales...", function() Pn.materiales() end), op("Secciones...", function() Pn.secciones() end), op("Espesores...", function() Pn.espesores() end), op("Casos de carga...", function() Pn.casos() end),
    op("Combinaciones...", function() Pn.combos() end), op("Masa sísmica...", function() Pn.masa() end), op("Deshacer", function() if not E.deshacer() then aviso("Nada que deshacer") end end, "U"), op("Rehacer", function() if not E.rehacer() then aviso("Nada que rehacer") end end) } },
  { "Asignar", { op("Seleccionar por tipo...", menu_sel, "W"), op("Apoyos...", H.apoyos, "P"), op("Carga en nudos...", H.carga_nudo), op("Carga en barras...", H.carga_barra), op("Carga en láminas...", H.carga_area),
    op("Sección...", H.asignar_seccion, "Q"), op("Espesor y tipo...", H.asignar_espesor), op("Conexiones, brazos...", H.conexiones), op("Brazos automáticos", H.brazos_auto), op("Peso en nudos...", H.masa_nudo),
    op("Dividir...", H.dividir), op("Copiar...", H.replicar), op("Borrar", H.borrar, "supr") } },
  { "Ver", { op("Vista 3D", function() H.vista("3D") end), op("Planta", function() H.vista("XY") end), op("Elevación XZ", function() H.vista("XZ") end), op("Elevación YZ", function() H.vista("YZ") end), op("Encuadrar", H.encuadrar, "E"),
    op("Secciones reales", alterna("ext"), "X"), op("Números", alterna("num")), op("Nombre de sección", alterna("sec")), op("Ejes locales", alterna("loc")), op("Cargas", alterna("cargas")), op("Rótulos de ejes", alterna("ejes")), op("Colores en deformada", alterna("cont")) } },
  { "Análisis", { op("Calcular", function() H.resultado("def") end, "R"), op("P-Delta...", function() Pn.pdelta() end), op("Modos de vibración", H.modal, "O"), op("Espectro y norma...", function() Pn.norma() end), op("Sismo espectral", function() H.sismo(1) end, "Z"),
    op("Sismo estático...", function() Pn.estatico(H) end), op("Rigidez lateral", function() Pn.lateral(H) end), op("Tiempo-historia...", function() Pn.historia(H) end), op("Vibraciones (1 GDL)...", function() Pn.gdl() end),
    op("Edificio de corte...", function() Pn.corte() end), op("Opciones de cálculo...", function() Pn.opciones() end) } },
  { "Result.", { op("Deformada", function() H.resultado("def") end, "D"), op("Axial N", function() H.resultado("N") end, "N"), op("Cortante V2", function() H.resultado("V2") end, "V"), op("Cortante V3", function() H.resultado("V3") end), op("Torsión T", function() H.resultado("T") end, "T"),
    op("Momento M3", function() H.resultado("M3") end, "M"), op("Momento M2", function() H.resultado("M2") end), op("Láminas...", componente, "L"), op("Reacciones", function() H.resultado("reac") end, "F"), op("Caso...", H.elegir_caso),
    op("Tablas...", function() Pn.tablas(H) end), op("Pisos: derivas, V...", function() Pn.pisos(H) end), op("Procedimiento...", function() Pn.procedimiento(H) end) } },
}
function H.acerca()
  D.texto("Acerca de", { "App Modal 3D v1.0.1", "Autor: Adrián Castro Ramírez", "", "Análisis matricial y por elementos finitos de", "estructuras 2D y 3D, modos, sismo y vibraciones.", "",
    "Supuestos: material lineal, desplazamientos", "pequeños, masa concentrada, pisos rígidos en su", "plano cuando se indica. Sin diseño de secciones.", "", "Los resultados deben revisarse con criterio", "profesional antes de usarse." })
end

-- ------------------------------------------------------------ pintar
local ICO = { { "S", "sel" }, { "B", "barra" }, { "A", "area" }, { "P", H.apoyos }, { "C", nil }, { "R", nil } }
local ICOR = { { "D", "def" }, { "N", "N" }, { "V", "V2" }, { "M", "M3" }, { "L", "lam" }, { "F", "reac" } }
local TIT = { def = "Deformada", N = "Axial N", V2 = "Cortante V2", V3 = "Cortante V3", T = "Torsión T", M2 = "Momento M2", M3 = "Momento M3", lam = "Láminas", reac = "Reacciones" }

local function titulo_res()
  local r = Z.r
  local s = TIT[r.que]
  if r.que == "lam" then s = Z.COMP[r.comp] end
  if r.fuente == "modo" then return string.format("Modo %d   T = %.4f s   f = %.3f Hz", r.k, E.mod.T[r.k], E.mod.f[r.k]) .. (r.que ~= "def" and "  " .. s or "") end
  if r.fuente == "sismo" then return s .. " - Sismo " .. (r.d == 1 and "X" or "Y") .. (r.que ~= "def" and " (máximos)" or "") end
  if r.fuente == "est" then return s .. " - Sismo estático " .. (r.d == 1 and "X" or "Y") end
  if r.fuente == "th" then return s .. string.format(" - t = %.2f s", (r.i - 1) * E.th.dt) end
  return s .. " - " .. Z.nombre_caso(r.c)
end

local function pinta_menu(gc)
  local k = H.menu
  local it = H.menus[k][2]
  gc:setFont("sansserif", "r", 9)
  local w = 60
  for i = 1, #it do w = max(w, gc:getStringWidth(it[i][1]) + (it[i][3] and 34 or 14)) end
  local x = min(H.mx[k][1], SW - w - 2)
  local fh = min(15, floor((SH - BARRA - 4) / #it))
  H.mrect = { x, BARRA, w, fh }
  col(gc, 120, 120, 135); gc:fillRect(x + 2, BARRA + 2, w, fh * #it + 2)
  col(gc, 255, 255, 255); gc:fillRect(x, BARRA, w, fh * #it + 2)
  for i = 1, #it do
    local y = BARRA + 1 + (i - 1) * fh
    if i == H.mi then col(gc, 0, 90, 190); gc:fillRect(x, y, w, fh); T.fijo(gc, 255, 255, 255) else col(gc, 20, 20, 20) end
    gc:drawString(it[i][1], x + 6, y, "top")
    if it[i][3] then
      if i ~= H.mi then col(gc, 140, 140, 152) end
      gc:drawString(it[i][3], x + w - gc:getStringWidth(it[i][3]) - 5, y, "top")
    end
  end
  col(gc, 0, 70, 140); gc:drawRect(x, BARRA, w, fh * #it + 2)
end

function H.pintar(gc)
  if W.activo() then W.pintar(gc); D.pintar(gc); return end
  local res = Z.pintar(gc, H)
  -- puntos de dibujo
  if not Z.r and H.tool ~= "sel" then
    for i = 1, #H.pts do local x, y = C.p(H.pts[i][1], H.pts[i][2], H.pts[i][3]); col(gc, 0, 105, 230); gc:drawRect(x - 3, y - 3, 6, 6) end
    if H.hov then
      col(gc, 225, 100, 0); gc:drawArc(H.hov[4] - 5, H.hov[5] - 5, 10, 10, 0, 360)
      if #H.pts > 0 then local p = H.pts[#H.pts]; local x, y = C.p(p[1], p[2], p[3]); gc:drawLine(x, y, H.hov[4], H.hov[5]) end
    end
  end
  gc:setFont("sansserif", "r", 9)
  if Z.r then
    local tr = titulo_res()
    col(gc, 255, 255, 255); gc:fillRect(2, BARRA + 1, gc:getStringWidth(tr) + 4, 24)
    col(gc, 0, 80, 160); gc:drawString(tr, 4, BARRA + 1, "top")
    if type(res) == "string" then gc:setFont("sansserif", "r", 7); col(gc, 55, 55, 68); gc:drawString(res, 4, BARRA + 13, "top") end
    if Z.r.fuente == "modo" then
      gc:setFont("sansserif", "r", 7); col(gc, 55, 55, 68)
      local p = E.mod.pm[Z.r.k]
      gc:drawString(string.format("masa efectiva  X %.1f %%   Y %.1f %%", 100 * p[1], 100 * p[2]), 4, BARRA + 13, "top")
    end
  elseif #E.m.nudos == 0 then
    col(gc, 90, 90, 110); gc:drawString("Archivo, Plantillas... o dibuje sobre la rejilla (B)", 14, BARRA + 4, "top")
  end
  -- barra de menus
  col(gc, 0, 70, 140); gc:fillRect(0, 0, SW, BARRA)
  gc:setFont("sansserif", "r", 9)
  H.mx = {}
  local x = 2
  local anc, tot = {}, 0
  for k = 1, #H.menus do anc[k] = gc:getStringWidth(H.menus[k][1]); tot = tot + anc[k] end
  local sep = max(2, floor((SW - 4 - tot) / #H.menus))
  for k = 1, #H.menus do
    H.mx[k] = { x, anc[k] + sep }
    if k == H.menu then T.fijo(gc, 90, 150, 235); gc:fillRect(x, 0, anc[k] + sep, BARRA) end
    T.fijo(gc, 255, 255, 255); gc:drawString(H.menus[k][1], x + floor(sep / 2), 1, "top")
    x = x + anc[k] + sep
  end
  -- barra lateral
  col(gc, 236, 238, 244); gc:fillRect(SW - LADO, BARRA, LADO, SH - BARRA)
  local L = Z.r and ICOR or ICO
  for i = 1, #L do
    local y = BARRA + 3 + (i - 1) * 19
    local act = Z.r and Z.r.que == L[i][2] or not Z.r and H.tool == L[i][2]
    if act then col(gc, 0, 90, 190) else col(gc, 255, 255, 255) end
    gc:fillRect(SW - LADO + 1, y, 16, 16)
    col(gc, 150, 155, 170); gc:drawRect(SW - LADO + 1, y, 16, 16)
    if act then T.fijo(gc, 255, 255, 255) else col(gc, 0, 70, 140) end
    gc:setFont("sansserif", "b", 9); gc:drawString(L[i][1], SW - LADO + 5, y + 1, "top")
  end
  for i, s in ipairs({ "+", "-", "E" }) do
    local y = SH - PIE - 60 + (i - 1) * 19
    col(gc, 226, 229, 236); gc:fillRect(SW - LADO + 1, y, 16, 16)
    col(gc, 150, 155, 170); gc:drawRect(SW - LADO + 1, y, 16, 16)
    col(gc, 20, 20, 20); gc:drawString(s, SW - LADO + 6, y + 1, "top")
  end
  -- pie: vista, caso y mensaje
  col(gc, 226, 229, 236); gc:fillRect(0, SH - PIE, SW - LADO, PIE)
  gc:setFont("sansserif", "r", 9)
  local v = nombre_vista()
  col(gc, 0, 70, 140); gc:drawString(v, 4, SH - PIE, "top")
  local x1 = 4 + gc:getStringWidth(v) + 6
  H.xv = x1
  local c = Z.r and (Z.r.fuente == "caso" and Z.nombre_caso(Z.r.c) or Z.r.fuente == "modo" and "Modo " .. Z.r.k or Z.r.fuente == "th" and "t(s)" or Z.r.d == 1 and "SX" or "SY") or Z.nombre_caso(Z.caso)
  T.col(gc, 190, 218, 255); local cw = gc:getStringWidth(c) + 8; gc:fillRect(x1, SH - PIE + 1, cw, PIE - 2)
  col(gc, 20, 20, 20); gc:drawString(c, x1 + 4, SH - PIE, "top")
  H.xc = x1 + cw
  local s = H.msg
  if not s and not Z.r then
    if H.tool == "barra" then s = (H.cer and "Armadura: " or "Barra: ") .. (#H.pts == 0 and "primer nudo" or "siguiente nudo")
    elseif H.tool == "area" then s = C.modo == "3D" and "Lámina: esquina " .. (#H.pts + 1) .. " de 4" or "Clic dentro de una celda" end
    if H.hov and H.tool ~= "sel" then s = U.len(H.hov[1], 4) .. ", " .. U.len(H.hov[2], 4) .. ", " .. U.len(H.hov[3], 4) .. " " .. U.lu end
    if not s then local t = E.cuantos(); s = t > 0 and t .. (t == 1 and " seleccionado" or " seleccionados") or #E.m.nudos .. " nudos, " .. #E.m.barras .. " barras" end
  elseif not s then s = Z.r.que == "def" and "espacio: animar   ESC: dibujar" or "* y /: escala   ESC: dibujar" end
  col(gc, 55, 55, 68)
  gc:setFont("sansserif", "r", gc:getStringWidth(s) > SW - LADO - H.xc - 8 and 7 or 9)
  while #s > 1 and gc:getStringWidth(s) > SW - LADO - H.xc - 6 do s = s:gsub("[^\128-\191][\128-\191]*$", "") end
  gc:drawString(s, H.xc + 5, SH - PIE + 1, "top")
  if E.tarea then
    col(gc, 247, 247, 252); gc:fillRect(60, 84, 190, 44); col(gc, 0, 70, 140); gc:drawRect(60, 84, 190, 44)
    gc:setFont("sansserif", "r", 9); gc:drawString(E.tarea.txt .. "...", 68, 88, "top")
    col(gc, 200, 204, 215); gc:fillRect(68, 104, 174, 6)
    col(gc, 0, 90, 190); gc:fillRect(68, 104, floor(174 * max(0, min(1, E.avance or 0))), 6)
    gc:setFont("sansserif", "r", 7); col(gc, 55, 55, 68); gc:drawString("ESC cancela", 68, 113, "top")
  end
  if H.menu then pinta_menu(gc) end
  D.pintar(gc)
end

-- ------------------------------------------------------------ eventos
local function abrir_menu(k) H.menu, H.mi = k, 1; E.pintar() end
local function usar_menu(i)
  local it = H.menus[H.menu][2][i]
  H.menu = nil
  if it then H.msg = nil; it[2]() end
  E.pintar()
end
function H.mouseDown(x, y)
  if E.tarea then return end
  H.msg = nil
  if H.menu then
    local r = H.mrect
    if y < BARRA then for k = 1, #H.mx do if x >= H.mx[k][1] and x < H.mx[k][1] + H.mx[k][2] then if k == H.menu then H.menu = nil else abrir_menu(k) end; E.pintar(); return end end end
    if r and x >= r[1] and x < r[1] + r[3] and y >= r[2] then
      local i = floor((y - r[2] - 1) / r[4]) + 1
      if H.menus[H.menu][2][i] then return usar_menu(i) end
    end
    H.menu = nil; E.pintar(); return
  end
  if y < BARRA then
    for k = 1, #(H.mx or {}) do if x >= H.mx[k][1] and x < H.mx[k][1] + H.mx[k][2] then return abrir_menu(k) end end
    return
  end
  if x >= SW - LADO then
    local i = floor((y - BARRA - 3) / 19) + 1
    local k = floor((y - (SH - PIE - 60)) / 19) + 1
    if y >= SH - PIE - 60 then
      if k == 1 then C.zoom(1.25) elseif k == 2 then C.zoom(0.8) else H.encuadrar() end
    elseif Z.r and ICOR[i] then H.charIn(ICOR[i][1]:lower())
    elseif ICO[i] then H.charIn(ICO[i][1]:lower()) end
    return E.pintar()
  end
  if y >= SH - PIE then
    if x < (H.xv or 0) then H.ciclar_vista() elseif x < (H.xc or 0) then if Z.r and Z.r.fuente ~= "caso" then H.siguiente(1) else H.elegir_caso() end end
    return
  end
  H.ini = { x, y, false }
  if Z.r or H.tool == "sel" then
    local s, b, l = tocar_sel(x, y)
    if s then aviso(s); H.ini = nil
    elseif b then Pn.barra(H, b, H.t_barra)
    elseif l then Pn.lamina(H, l) end
    E.pintar()
  elseif H.tool == "barra" then
    local p = cercano(x, y, 14)
    if p then poner_barra(p) else aviso("Haga clic cerca de un punto de la rejilla") end
    E.pintar()
  elseif H.tool == "area" then
    if C.modo ~= "3D" then
      local a, b, c, d = celda(x, y)
      if a then losa_o_muro(a, b, c, d) else aviso("No hay celda de la rejilla ahí") end
    else
      local p = cercano(x, y, 14)
      if p then
        H.pts[#H.pts + 1] = p
        if #H.pts == 4 then local q = H.pts; H.pts = {}; losa_o_muro(q[1], q[2], q[3], q[4]) end
      end
    end
    E.pintar()
  end
end
function H.grabDown() if H.ini then H.ini[3] = true end end
function H.mouseUp() H.ini = nil end
function H.mouseMove(x, y)
  if H.menu then
    local r = H.mrect
    if r and x >= r[1] and x < r[1] + r[3] and y >= r[2] then
      local i = floor((y - r[2] - 1) / r[4]) + 1
      if H.menus[H.menu][2][i] and i ~= H.mi then H.mi = i; E.pintar() end
    end
    return
  end
  if H.ini and (H.tool == "sel" or Z.r) then            -- arrastrar: girar en 3D, mover en 2D
    local dx, dy = x - H.ini[1], y - H.ini[2]
    if abs(dx) + abs(dy) > 3 then
      H.ini[1], H.ini[2] = x, y
      if C.modo == "3D" then C.girar(-dx, dy) else C.mover(dx, dy) end
      E.pintar()
    end
    return
  end
  if not Z.r and H.tool ~= "sel" and y > BARRA and y < SH - PIE and x < SW - LADO then
    local p = (H.tool == "barra" or C.modo == "3D") and cercano(x, y, 14) or nil
    if p ~= H.hov then H.hov = p; E.pintar() end
  end
end
function H.charIn(c)
  if E.tarea then return end
  H.msg = nil
  if H.menu then H.menu = nil end
  local k = c:lower()
  if k == "+" then C.zoom(1.25) elseif k == "-" or c == "\226\136\146" then C.zoom(0.8)
  elseif k == "y" then H.ciclar_vista() elseif k == "," then H.plano(-1) elseif k == "." then H.plano(1)
  elseif k == "e" then H.encuadrar() elseif k == "x" then if Z.r then H.modelar() end; Z.v.ext = not Z.v.ext
  elseif k == "h" then D.texto("Guía rápida", H.AYUDA)
  elseif k == "r" or k == "d" then H.resultado("def")
  elseif k == "o" then H.modal() elseif k == "z" then H.sismo(1)
  elseif k == "m" then H.resultado("M3") elseif k == "v" then H.resultado("V2") elseif k == "t" then H.resultado("T")
  elseif k == "l" then componente() elseif k == "f" then H.resultado("reac")
  elseif k == "n" then if Z.r then H.resultado("N") else H.nudo_exacto() end
  elseif k == " " then H.animar()
  elseif (k == "*" or c == "\195\151") and Z.r then Z.r.f = Z.r.f * 1.4 elseif (k == "/" or c == "\195\183") and Z.r then Z.r.f = Z.r.f / 1.4
  elseif k == "s" then H.set_tool("sel") elseif k == "b" then H.cer = false; H.set_tool("barra") elseif k == "k" then H.cer = true; H.set_tool("barra") elseif k == "a" then H.set_tool("area")
  elseif k == "p" then H.apoyos() elseif k == "q" then H.asignar_seccion() elseif k == "w" then menu_sel()
  elseif k == "u" then if not E.deshacer() then aviso("Nada que deshacer") end
  elseif k == "c" then
    local _, n, b, l = E.cuantos()
    if n > 0 and b + l == 0 then H.carga_nudo() elseif b > 0 then H.carga_barra() elseif l > 0 then H.carga_area() else aviso("Seleccione nudos, barras o láminas") end
  end
  E.pintar()
end
function H.arrow(k)
  if E.tarea then return end
  if H.menu then
    local n = #H.menus[H.menu][2]
    if k == "down" then H.mi = H.mi % n + 1 elseif k == "up" then H.mi = (H.mi - 2) % n + 1
    else H.menu = (H.menu - 1 + (k == "right" and 1 or -1)) % #H.menus + 1; H.mi = 1 end
  elseif C.modo == "3D" then
    if k == "left" then C.girar(-15, 0) elseif k == "right" then C.girar(15, 0) elseif k == "up" then C.girar(0, 10) else C.girar(0, -10) end
  else C.mover(k == "left" and 25 or k == "right" and -25 or 0, k == "up" and 25 or k == "down" and -25 or 0) end
  E.pintar()
end
function H.enter()
  if H.menu then usar_menu(H.mi) end
end
function H.esc()
  if E.tarea then E.cancelar(); return aviso("Cancelado") end
  H.msg = nil
  if H.menu then H.menu = nil
  elseif #H.pts > 0 then H.pts = {}
  elseif H.anim then H.animar()
  elseif Z.r then H.modelar()
  elseif H.tool ~= "sel" then H.tool = "sel"
  else E.sin_sel() end
  E.pintar()
end
function H.tab() if not E.tarea then H.siguiente(1) end end
function H.del() if not Z.r then H.borrar() end end
function H.contexto() if H.menu then H.menu = nil else abrir_menu(1) end; E.pintar() end

function H.timer()
  if E.tarea then
    E.seguir()
    if not E.tarea then
      if H.anim then timer.start(0.08) elseif timer then timer.stop() end
    end
    return
  end
  if H.anim and Z.r and Z.r.que == "def" then
    if Z.r.fuente == "th" then
      Z.r.i = Z.r.i + H.salto
      if Z.r.i > E.th.n then Z.r.i = 1 end
    else H.fase = H.fase + 0.35; Z.r.fase = math.cos(H.fase) end
    E.pintar()
  elseif timer then timer.stop() end
end

E.al_error = function(e)
  if e.nudo then E.sin_sel(); E.sel.n[e.nudo] = true elseif e.barra then E.sin_sel(); E.sel.b[e.barra] = true end
  Z.r = nil
  D.aviso(e.msg, "No se calculó")
end
E.al_cambiar = function() Z.r, H.anim = nil, nil; Z.olvidar(); if Z.caso > #E.m.casos then Z.caso = 1 end end
return H
