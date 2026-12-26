-- ui/herramientas.lua - Menus, dibujo, asignaciones y vista de resultados.
local E = require("ui.estado")
local Z = require("ui.lienzo")
local D = require("ui.dialogo")
local W = require("ui.visor")
local T = require("ui.tema")
local U = require("ui.unidades")
local M = require("core.modelo")
local C = require("core.cargas")
local X = require("core.expr")
local Pn = require("ui.paneles")
local H = { tool = "sel", pts = {}, msg = nil }
local floor, abs, max, min, sqrt = math.floor, math.abs, math.max, math.min, math.sqrt
local col = T.col
local SW, SH = 318, 212
local BARRA, PIE, LADO = 16, 15, 18
local K, In, et = Pn.K, Pn.In, Pn.et

function H.size(w, h)
  SW, SH = w, h
  Z.x0, Z.y0, Z.w, Z.h = 0, BARRA, w - LADO, h - BARRA - PIE
  D.size(w, h); W.size(w, h)
end
local function aviso(s) H.msg = s; E.pintar() end
H.aviso, Pn.aviso = aviso, aviso
local function aplicar(fn, txt) E.guardar_paso(); fn(); E.cambio(); if txt then aviso(txt) end end

-- ------------------------------------------------------------ resultados
function H.modelar()
  Z.r, H.anim = nil, nil
  if timer then timer.stop() end
  E.pintar()
end
function H.poner(r) H.tool, H.pts, H.anim = "sel", {}, nil; Z.r = r; H.msg = nil; E.pintar() end
function H.con_analisis(fn)
  if E.an then return fn() end
  if #E.m.barras == 0 then return aviso("Dibuje primero la estructura") end
  E.lanzar("Calculando", E.f_analisis, function()
    if E.m.op.pd.on then aviso("P-Delta: " .. (E.an.pd_it or 0) .. " iteraciones") end
    fn()
  end)
end
function H.c() return Z.r and Z.r.c or H.cr or Z.caso end        -- caso o combinacion que se ve
function H.resultado(que)
  H.con_analisis(function()
    local c = H.c()
    if c > #E.m.casos + #E.m.combos then c = 1 end
    H.cr = c
    H.poner({ que = que, c = c, f = Z.r and Z.r.c and Z.r.f or 1 })
  end)
end
function H.siguiente(s)
  local r = Z.r
  if not r then Z.caso = (Z.caso - 1 + s) % #E.m.casos + 1
  elseif r.c then r.c = (r.c - 1 + s) % (#E.m.casos + #E.m.combos) + 1; H.cr, r.fase = r.c, nil
  elseif r.que == "tren" then H.tren_a((r.kp or 0) + s) end
  E.pintar()
end
function H.elegir_caso()
  local m, it = E.m, {}
  if Z.r and not Z.r.c then return end
  for i = 1, #m.casos do it[i] = "Caso " .. m.casos[i].nom end
  if Z.r then for i = 1, #m.combos do it[#it + 1] = m.combos[i].nom end end
  D.menu({ titulo = "Caso de carga", items = it, sel = H.c(), elegir = function(i) if Z.r then Z.r.c, H.cr = i, i else Z.caso = i end end })
end
function H.animar()
  if not (Z.r and Z.r.que == "def") then return end
  H.anim = not H.anim
  if H.anim then H.fase = 0; timer.start(0.08) else Z.r.fase = nil; timer.stop() end
  E.pintar()
end
-- mover la carga unitaria o el tren
function H.mover_carga(s)
  local r = Z.r
  r.s = max(0, min(r.li.L + (r.que == "tren" and 40 or 0), r.s + s))
  if r.que == "tren" then r.s = max(-40, r.s) end
end
function H.tren_a() Z.r.s = Z.r.p.s end

-- ------------------------------------------------------------ dibujo
-- punto al que se engancha el cursor: nudo, cruce de ejes, barra o rejilla
local function enganchar(x, y)
  local m, b, bd = E.m, nil, 81
  local function ver(px, py, n, peso)
    local a, c = Z.p(px, py)
    local d = (a - x) ^ 2 + (c - y) ^ 2 + (peso or 0)
    if d < bd then b, bd = { px, py, n }, d end
  end
  for n = 1, #m.nudos do ver(m.nudos[n].x, m.nudos[n].y, n, -20) end
  for _, ex in ipairs(m.ejes.x) do for _, ey in ipairs(m.ejes.y) do ver(ex, ey) end end
  if b then return b end
  local wx, wy = Z.inv(x, y)
  local h = m.paso
  while h * Z.cam.s < 4 do h = h * 2 end
  local gx, gy = floor(wx / h + 0.5) * h, floor(wy / h + 0.5) * h
  -- sobre una barra: el punto de la barra en la rejilla mas cercana
  for k = 1, #m.barras do
    local p, q = m.nudos[m.barras[k].i], m.nudos[m.barras[k].j]
    local L = M.L(m, k)
    local c, s = (q.x - p.x) / L, (q.y - p.y) / L
    local t, d = (wx - p.x) * c + (wy - p.y) * s, abs(-(wx - p.x) * s + (wy - p.y) * c)
    if t > 0 and t < L and d * Z.cam.s < 6 then
      t = floor(t / h + 0.5) * h
      if t > 1e-6 and t < L - 1e-6 then return { p.x + c * t, p.y + s * t } end
    end
  end
  return { gx, gy }
end
local function poner_barra(p)
  local q = H.pts[1]
  if not q then H.pts[1] = p; return end
  if abs(q[1] - p[1]) + abs(q[2] - p[2]) < 1e-6 then return end
  local ya
  E.guardar_paso()
  local a, b = M.nudo(E.m, q[1], q[2]), M.nudo(E.m, p[1], p[2])
  M.partir_en(E.m, a); M.partir_en(E.m, b)
  local vert = abs(q[1] - p[1]) < 1e-6
  local n = #E.m.secs
  local s = H.biela and (H.sec_biela or min(3, n)) or vert and (H.sec_col or min(2, n)) or (H.sec_viga or 1)
  local k
  k, ya = M.barra(E.m, a, b, min(s, n), H.biela and { biela = true } or nil)
  if not ya then                              -- nudos ya dibujados sobre la barra nueva: queda partida
    for z = 1, #E.m.nudos do if z ~= a and z ~= b then M.partir_en(E.m, z) end end
  end
  H.pts = { p }
  E.cambio()
  if ya then aviso("Esa barra ya existe") end
end

-- elemento bajo el cursor: "n", id  |  "b", id, x
local function tocar(x, y)
  local m, bn, bd = E.m, nil, 50
  for n = 1, #m.nudos do
    local a, c = Z.p(m.nudos[n].x, m.nudos[n].y)
    local d = (a - x) ^ 2 + (c - y) ^ 2
    if d < bd then bn, bd = n, d end
  end
  if bn then return "n", bn end
  local bb, bx
  bd = 7
  for k = 1, #m.barras do
    local p, q = m.nudos[m.barras[k].i], m.nudos[m.barras[k].j]
    local x1, y1 = Z.p(p.x, p.y); local x2, y2 = Z.p(q.x, q.y)
    local dx, dy = x2 - x1, y2 - y1
    local l2 = dx * dx + dy * dy
    if l2 > 0 then
      local t = max(0, min(1, ((x - x1) * dx + (y - y1) * dy) / l2))
      local d = sqrt((x - x1 - t * dx) ^ 2 + (y - y1 - t * dy) ^ 2)
      if d < bd then bb, bd, bx = k, d, t * M.L(m, k) end
    end
  end
  if bb then return "b", bb, bx end
end

local function resumen_sel()
  local t, n, b = E.cuantos()
  return t == 0 and "Nada seleccionado" or (n > 0 and n .. (n == 1 and " nudo" or " nudos") or "") .. (n > 0 and b > 0 and ", " or "") .. (b > 0 and b .. (b == 1 and " barra" or " barras") or "")
end
local function sel_por(fb, fn)
  if Z.r then H.modelar() end
  E.sin_sel()
  local m = E.m
  for k = 1, #m.barras do local b = m.barras[k]; if fb and fb(b, m.nudos[b.i], m.nudos[b.j]) then E.sel.b[k] = true end end
  for n = 1, #m.nudos do if fn and fn(m.nudos[n]) then E.sel.n[n] = true end end
  aviso(resumen_sel())
end
local si = function() return true end
function H.menu_sel()
  D.menu({ titulo = "Seleccionar", items = { "Todo", "Nada", "Columnas", "Vigas y barras inclinadas", "Bielas", "Nudos con apoyo", "Todos los nudos", "Por sección..." }, elegir = function(i)
    local vert = function(_, a, b) return abs(a.x - b.x) < 1e-6 end
    if i == 1 then sel_por(si, si) elseif i == 2 then sel_por()
    elseif i == 3 then sel_por(vert) elseif i == 4 then sel_por(function(b, p, q) return not vert(b, p, q) and not b.biela end)
    elseif i == 5 then sel_por(function(b) return b.biela end) elseif i == 6 then sel_por(nil, function(o) return o.ap end)
    elseif i == 7 then sel_por(nil, si)
    else
      local it = {}
      for k = 1, #E.m.secs do it[k] = E.m.secs[k].nom end
      D.menu({ titulo = "Sección", items = it, elegir = function(k) sel_por(function(b) return b.s == k end) end })
    end
  end })
end
local function con(t, fn)
  if Z.r then H.modelar() end
  local l = E.lista(t)
  if #l == 0 then return aviso(t == "n" and "Seleccione primero nudos (clic en ellos)" or "Seleccione primero barras (clic en ellas)") end
  fn(l)
end
function H.set_tool(t)
  if Z.r then H.modelar() end
  H.tool, H.pts, H.msg = t, {}, nil
  E.pintar()
end

-- ------------------------------------------------------------ asignar a nudos
function H.apoyos()
  con("n", function(l)
    D.menu({ titulo = "Apoyo en " .. #l .. " nudo(s)", items = { "Empotrado", "Articulado (fijo)", "Rodillo (impide y)", "Rodillo (impide x)", "Guiado (libre en x)", "Guiado (libre en y)", "Impide solo el giro", "Girar el apoyo...", "Quitar apoyo" }, elegir = function(i)
      local P = { { 1, 1, 1 }, { 1, 1, 0 }, { 0, 1, 0 }, { 1, 0, 0 }, { 0, 1, 1 }, { 1, 0, 1 }, { 0, 0, 1 } }
      if P[i] then aplicar(function() for _, n in ipairs(l) do E.m.nudos[n].ap = E.copia(P[i]) end end, "Apoyo asignado")
      elseif i == 8 then
        if not E.m.nudos[l[1]].ap then return aviso("Asigne primero el apoyo") end
        D.form({ titulo = "Apoyo inclinado", campos = { { id = "a", etq = "Giro (°, antihorario)", valor = E.m.nudos[l[1]].ang or 0, min = -360, max = 360 } }, aceptar = function(v)
          aplicar(function() for _, n in ipairs(l) do E.m.nudos[n].ang = v.a ~= 0 and v.a or nil end end)
        end })
      else
        aplicar(function()
          local s, r = {}, {}
          for _, n in ipairs(l) do E.m.nudos[n].ap, E.m.nudos[n].ang = nil, nil; s[n] = true end
          for _, q in ipairs(E.m.as) do if not s[q.n] then r[#r + 1] = q end end
          E.m.as = r
        end, "Apoyo quitado")
      end
    end })
  end)
end
function H.resorte()
  con("n", function(l)
    local o = E.m.nudos[l[1]]
    local k = o.kr or { 0, 0, 0 }
    D.form({ titulo = "Resorte a tierra (0 = quitar)", campos = { { id = 1, etq = et("k en su eje 1", "rig"), valor = K("rig", k[1]), min = 0 }, { id = 2, etq = et("k en su eje 2", "rig"), valor = K("rig", k[2]), min = 0 },
      { id = 3, etq = et("k de giro", "rigrot"), valor = K("rigrot", k[3]), min = 0 }, { id = "a", etq = "Ángulo del eje 1 (°)", valor = o.ka or 0, min = -360, max = 360 } }, aceptar = function(v)
        local r = { In("rig", v[1]), In("rig", v[2]), In("rigrot", v[3]) }
        aplicar(function() for _, n in ipairs(l) do local q = E.m.nudos[n]; q.kr = r[1] + r[2] + r[3] > 0 and E.copia(r) or nil; q.ka = q.kr and v.a or nil end end)
      end })
  end)
end
local function caso_op() local it = {}; for i = 1, #E.m.casos do it[i] = E.m.casos[i].nom end; return { id = "c", etq = "Caso", tipo = "opcion", opciones = it, valor = Z.caso } end
function H.asentamiento()
  con("n", function(l)
    for _, n in ipairs(l) do if not E.m.nudos[n].ap then return aviso("El nudo " .. n .. " no tiene apoyo") end end
    local d = { 0, 0, 0 }
    for _, q in ipairs(E.m.as) do if q.n == l[1] and q.c == Z.caso then d = q.d end end
    D.form({ titulo = "Asentamiento (en ejes del apoyo)", campos = { caso_op(), { id = 1, etq = et("Δx", "desp"), valor = K("desp", d[1]) }, { id = 2, etq = et("Δy (+ arriba)", "desp"), valor = K("desp", d[2]) }, { id = 3, etq = "Giro (rad)", valor = d[3] } }, aceptar = function(v)
      aplicar(function()
        local s, r = {}, {}
        for _, n in ipairs(l) do s[n] = true end
        for _, q in ipairs(E.m.as) do if not (q.c == v.c and s[q.n]) then r[#r + 1] = q end end
        if abs(v[1]) + abs(v[2]) + abs(v[3]) > 0 then for _, n in ipairs(l) do r[#r + 1] = { c = v.c, n = n, d = { In("desp", v[1]), In("desp", v[2]), v[3] } } end end
        E.m.as, Z.caso = r, v.c
      end, "Solo actúa en las direcciones que el apoyo impide")
    end })
  end)
end
function H.resorte2()
  con("n", function(l)
    if #l ~= 2 then return aviso("Seleccione exactamente dos nudos") end
    local k, o
    for q, r in ipairs(E.m.res) do if r.i == l[1] and r.j == l[2] then k, o = q, r end end
    o = o or { kx = 1000, ky = 0, kg = 0 }
    D.form({ titulo = "Resorte entre N" .. l[1] .. " y N" .. l[2] .. " (0 = quitar)", campos = { { id = "x", etq = et("k a lo largo", "rig"), valor = K("rig", o.kx), min = 0 }, { id = "y", etq = et("k transversal", "rig"), valor = K("rig", o.ky), min = 0 },
      { id = "g", etq = et("k de giro", "rigrot"), valor = K("rigrot", o.kg), min = 0 } }, aceptar = function(v)
        aplicar(function()
          if k then table.remove(E.m.res, k) end
          if v.x + v.y + v.g > 0 then E.m.res[#E.m.res + 1] = { i = l[1], j = l[2], kx = In("rig", v.x), ky = In("rig", v.y), kg = In("rigrot", v.g) } end
        end)
      end })
  end)
end
function H.rotula_nudo()
  con("n", function(l)
    D.menu({ titulo = "Nudo: unión de las barras", items = { "Rígido", "Articulado (todas las barras)", "Articulado, salvo una barra..." }, elegir = function(i)
      if i < 3 then aplicar(function() for _, n in ipairs(l) do M.nudo_rotula(E.m, n, nil, i == 1) end end, i == 1 and "Nudo rígido" or "Nudo articulado")
      else
        local it, id, n = {}, {}, l[1]
        for k, b in ipairs(E.m.barras) do if b.i == n or b.j == n then id[#id + 1] = k; it[#it + 1] = "Barra " .. k .. " (N" .. b.i .. "-N" .. b.j .. ")" end end
        if #id == 0 then return aviso("Ese nudo no tiene barras") end
        D.menu({ titulo = "Barra que queda rígida en N" .. n, items = it, elegir = function(q) aplicar(function() M.nudo_rotula(E.m, n, id[q]) end) end })
      end
    end })
  end)
end
function H.carga_nudo()
  con("n", function(l)
    local f = { 0, 0, 0 }
    for _, q in ipairs(E.m.cn) do if q.c == Z.caso and q.n == l[1] then f = q.f end end
    D.menu({ titulo = "Carga en " .. #l .. " nudo(s)", items = { "Fx, Fy y M", "P con ángulo", "Quitar las del caso actual" }, elegir = function(i)
      local function poner(c, x, y, m)
        aplicar(function()
          local s, r = {}, {}
          for _, n in ipairs(l) do s[n] = true end
          for _, q in ipairs(E.m.cn) do if not (q.c == c and s[q.n]) then r[#r + 1] = q end end
          if abs(x) + abs(y) + abs(m) > 0 then for _, n in ipairs(l) do r[#r + 1] = { c = c, n = n, f = { x, y, m } } end end
          E.m.cn, Z.caso = r, c
        end)
      end
      if i == 1 then
        D.form({ titulo = "Carga en nudo (reemplaza)", campos = { caso_op(), { id = "x", etq = et("Fx (+ derecha)", "fuerza"), valor = K("fuerza", f[1]) }, { id = "y", etq = et("Fy (+ arriba)", "fuerza"), valor = K("fuerza", f[2]) }, { id = "m", etq = et("M antihorario", "momento"), valor = K("momento", f[3]) } },
          aceptar = function(v) poner(v.c, In("fuerza", v.x), In("fuerza", v.y), In("momento", v.m)) end })
      elseif i == 2 then
        local p = sqrt(f[1] ^ 2 + f[2] ^ 2)
        D.form({ titulo = "P y ángulo desde +X", campos = { caso_op(), { id = "p", etq = et("P", "fuerza"), valor = K("fuerza", p) }, { id = "a", etq = "Ángulo (°)", valor = p > 0 and math.atan2(f[2], f[1]) * 180 / math.pi or -90 }, { id = "m", etq = et("M antihorario", "momento"), valor = K("momento", f[3]) } },
          aceptar = function(v) local a = v.a * math.pi / 180; local q = In("fuerza", v.p); local x, y = q * math.cos(a), q * math.sin(a); if abs(x) < 1e-12 * abs(q) then x = 0 end; if abs(y) < 1e-12 * abs(q) then y = 0 end; poner(v.c, x, y, In("momento", v.m)) end })
      else poner(Z.caso, 0, 0, 0) end
    end })
  end)
end

-- ------------------------------------------------------------ asignar a barras
local DIR = { "G", "X", "Y", "x", "y", "A" }
local DIRN = { "Gravedad (abajo)", "X global", "Y global", "x' (a lo largo)", "y' (perpendicular)", "Con ángulo" }
local function cd(o) local d = 1; for i = 1, #DIR do if DIR[i] == (o or "G") then d = i end end; return { id = "d", etq = "Dirección", tipo = "opcion", opciones = DIRN, valor = d } end
local function ca(o) return { id = "ang", etq = "Ángulo (°, desde +X)", valor = o or -90 } end
local function largo_min(l) local L = 1 / 0; for _, k in ipairs(l) do L = min(L, M.L(E.m, k)) end return L end
local function agregar(l, c, q) aplicar(function() for _, k in ipairs(l) do local w = E.copia(q); w.b, w.c = k, c; E.m.cb[#E.m.cb + 1] = w end; Z.caso = c end, "Carga agregada en " .. #l .. " barra(s)") end
function H.quitar_cargas(l)
  aplicar(function()
    local s, r = {}, {}
    for _, k in ipairs(l) do s[k] = true end
    for _, q in ipairs(E.m.cb) do if not (q.c == Z.caso and s[q.b]) then r[#r + 1] = q end end
    E.m.cb = r
  end, "Cargas de " .. E.m.casos[Z.caso].nom .. " quitadas")
end
function H.carga_barra()
  con("b", function(l)
    local L = largo_min(l)
    D.menu({ titulo = "Carga en " .. #l .. " barra(s)", items = { "Uniforme en toda la barra", "Parcial o trapezoidal", "Puntual", "Momento", "Funcional (parábola, seno, f(x)...)", "Temperatura", "Error de fabricación", "Quitar las del caso actual" }, elegir = function(i)
      if i == 1 then
        D.form({ titulo = "Carga uniforme", campos = { caso_op(), { id = "w", etq = et("w", "dist"), valor = U.defecto("dist") }, cd(), ca(), { id = "p", etq = "Por longitud", tipo = "opcion", opciones = { "de la barra", "proyectada" }, valor = 1 } }, aceptar = function(v)
          agregar(l, v.c, { t = "w", w1 = In("dist", v.w), dir = DIR[v.d], ang = v.d == 6 and v.ang or nil, proy = v.p == 2 or nil })
        end })
      elseif i == 2 then
        D.form({ titulo = "Carga trapezoidal", campos = { caso_op(), { id = "w1", etq = et("w al inicio", "dist"), valor = U.defecto("dist") }, { id = "w2", etq = et("w al final", "dist"), valor = 0 }, { id = "a", etq = et("Desde x =", "long"), valor = 0, min = 0 }, { id = "z", etq = et("Hasta x =", "long"), valor = K("long", L), min = 0 },
          cd(), ca(), { id = "p", etq = "Por longitud", tipo = "opcion", opciones = { "de la barra", "proyectada" }, valor = 1 } }, aceptar = function(v)
            local a, z = In("long", v.a), In("long", v.z)
            if z > L + 1e-6 or a >= z then return "Debe ser 0 <= inicio < fin <= " .. U.len(L, 4) end
            agregar(l, v.c, { t = "w", w1 = In("dist", v.w1), w2 = In("dist", v.w2), a = a, z = z < L - 1e-9 and z or nil, dir = DIR[v.d], ang = v.d == 6 and v.ang or nil, proy = v.p == 2 or nil })
          end })
      elseif i == 3 then
        D.form({ titulo = "Carga puntual", campos = { caso_op(), { id = "p", etq = et("P", "fuerza"), valor = U.defecto("fuerza") }, { id = "a", etq = et("En x =", "long"), valor = K("long", L / 2), min = 0 }, cd(), ca() }, aceptar = function(v)
          local a = In("long", v.a)
          if a > L + 1e-6 then return "x debe ser <= " .. U.len(L, 4) end
          agregar(l, v.c, { t = "P", p = In("fuerza", v.p), a = a, dir = DIR[v.d], ang = v.d == 6 and v.ang or nil })
        end })
      elseif i == 4 then
        D.form({ titulo = "Momento en la barra", campos = { caso_op(), { id = "m", etq = et("M antihorario", "momento"), valor = U.defecto("momento") }, { id = "a", etq = et("En x =", "long"), valor = K("long", L / 2), min = 0 } }, aceptar = function(v)
          local a = In("long", v.a)
          if a > L + 1e-6 then return "x debe ser <= " .. U.len(L, 4) end
          agregar(l, v.c, { t = "M", m = In("momento", v.m), a = a })
        end })
      elseif i == 5 then H.carga_funcion(l, L)
      elseif i == 6 then
        D.form({ titulo = "Cambio de temperatura", campos = { caso_op(), { id = "s", etq = et("Cara superior", "temp"), valor = K("temp", 20) }, { id = "i", etq = et("Cara inferior", "temp"), valor = K("temp", 20) } }, aceptar = function(v)
          agregar(l, v.c, { t = "T", ts = In("temp", v.s), ti = In("temp", v.i) })
        end })
      elseif i == 7 then
        D.form({ titulo = "Error de fabricación", campos = { caso_op(), { id = "d", etq = et("Alargamiento ΔL", "desp"), valor = K("desp", 0.005) }, { id = "k", etq = "Curvatura (1/" .. U.lu .. ")", valor = 0 } }, aceptar = function(v)
          agregar(l, v.c, { t = "E", dl = In("desp", v.d), kap = v.k * U.factor("long") })
        end })
      else H.quitar_cargas(l) end
    end })
  end)
end
function H.carga_funcion(l, L)
  local F = { "par", "sen", "cos", "exp", "pol", "lib" }
  D.menu({ titulo = "Forma de la carga (t desde su inicio)", items = { "Parábola: máximo q0 al centro", "Seno: q0·sen(n·π·t/l)", "Coseno: q0·cos(n·π·t/2l)", "Exponencial: q0·e^(-n·t/l)", "Polinomio: c0 + c1·t + c2·t² + c3·t³", "Escribir f(x)" }, ancho = 290, elegir = function(q)
    local c = { caso_op() }
    if q <= 4 then
      c[2] = { id = "q0", etq = et("q0", "dist"), valor = U.defecto("dist") }
      if q > 1 then c[3] = { id = "n", etq = "n", valor = 1, min = 0.01, max = 6 } end
    elseif q == 5 then for i = 0, 3 do c[i + 2] = { id = "c" .. i, etq = "c" .. i .. " (" .. U.etiqueta("dist") .. (i > 0 and "/" .. U.lu .. (i > 1 and i or "") or "") .. ")", valor = i == 0 and U.defecto("dist") or 0 } end
    else c[2] = { id = "ex", etq = "q(x) en " .. U.etiqueta("dist"), tipo = "texto", valor = "10*sin(pi*x/" .. U.len(L, 4) .. ")", largo = 60 } end
    c[#c + 1] = { id = "a", etq = et("Desde x =", "long"), valor = 0, min = 0 }
    c[#c + 1] = { id = "z", etq = et("Hasta x =", "long"), valor = K("long", L), min = 0 }
    c[#c + 1] = cd(); c[#c + 1] = ca()
    D.form({ titulo = "Carga funcional", campos = c, aceptar = function(v)
      local a, z = In("long", v.a), min(L, In("long", v.z))
      if a >= z then return "El inicio debe ser menor que el fin" end
      local w = { t = "f", fn = F[q], a = a, z = z, dir = DIR[v.d], ang = v.d == 6 and v.ang or nil }
      if q <= 4 then w.q0, w.n = In("dist", v.q0), v.n or 1
      elseif q == 5 then w.k = {}; for i = 0, 3 do w.k[i + 1] = In("dist", v["c" .. i]) * U.factor("long") ^ i end
      else
        local f, e = X.compilar(v.ex)
        if not f then return e end
        w.ex, w.kl, w.kq = v.ex, U.factor("long"), U.factor("dist")
        for i = 0, 8 do local y = C.funcion(w, z - a)((z - a) * i / 8); if y ~= y or abs(y) == 1 / 0 then return "La función no tiene valor en todo el tramo" end end
      end
      agregar(l, v.c, w)
    end })
  end })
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
function H.liberaciones()
  con("b", function(l)
    local o = E.m.barras[l[1]]
    local OP = { "rígido", "libre", "resorte" }
    local c = { { id = "t", etq = "Tipo de barra", tipo = "opcion", opciones = { "Pórtico", "Biela (solo axial)" }, valor = o.biela and 2 or 1 } }
    local N = { "Axial", "Cortante", "Momento" }
    for q, e in ipairs({ "li", "lj" }) do
      for d = 3, 1, -1 do
        local v = o[e] and o[e][d]
        c[#c + 1] = { id = e .. d, etq = N[d] .. (q == 1 and " en inicio" or " en fin"), tipo = "opcion", opciones = OP, valor = not v and 1 or v == 0 and 2 or 3 }
      end
    end
    D.form({ titulo = "Extremos de " .. #l .. " barra(s)", campos = c, aceptar = function(v)
      local pend, res = {}, { {}, {} }
      for q, e in ipairs({ "li", "lj" }) do
        for d = 1, 3 do
          local s = v[e .. d]
          if s == 2 then res[q][d] = 0 elseif s == 3 then pend[#pend + 1] = { q, d } end
        end
      end
      local function listo()
        aplicar(function()
          for _, k in ipairs(l) do
            local b = E.m.barras[k]
            b.biela = v.t == 2 or nil
            b.li, b.lj = next(res[1]) and E.copia(res[1]) or nil, next(res[2]) and E.copia(res[2]) or nil
          end
        end)
      end
      if #pend == 0 then return listo() end
      local f = {}
      for i, p in ipairs(pend) do
        local u = p[2] == 3 and "rigrot" or "rig"
        local ant = o[p[1] == 1 and "li" or "lj"]
        f[i] = { id = i, etq = ({ "kN", "kV", "kM" })[p[2]] .. (p[1] == 1 and " inicio" or " fin") .. " (" .. U.etiqueta(u) .. ")", valor = K(u, ant and ant[p[2]] and ant[p[2]] > 0 and ant[p[2]] or 10000), min = 1e-9 }
      end
      D.form({ titulo = "Rigidez de los extremos", campos = f, aceptar = function(w)
        for i, p in ipairs(pend) do res[p[1]][p[2]] = In(p[2] == 3 and "rigrot" or "rig", w[i]) end
        listo()
      end })
    end })
  end)
end
function H.brazos()
  con("b", function(l)
    local o, L = E.m.barras[l[1]], largo_min(l)
    D.form({ titulo = "Brazos rígidos", campos = { { id = "i", etq = et("En el inicio", "long"), valor = K("long", o.bi or 0), min = 0 }, { id = "j", etq = et("En el fin", "long"), valor = K("long", o.bj or 0), min = 0 },
      { id = "x", etq = "Inextensible (EA ∞)", tipo = "opcion", opciones = { "no", "sí" }, valor = o.inx and 2 or 1 } }, aceptar = function(v)
        local a, b = In("long", v.i), In("long", v.j)
        if a + b > 0.95 * L then return "No caben en la barra" end
        aplicar(function() for _, k in ipairs(l) do local q = E.m.barras[k]; q.bi, q.bj, q.inx = a > 0 and a or nil, b > 0 and b or nil, v.x == 2 or nil end end)
      end })
  end)
end

-- ------------------------------------------------------------ editar
function H.borrar()
  if Z.r then return end
  if E.cuantos() == 0 then return aviso("Seleccione qué borrar") end
  aplicar(function() M.borrar(E.m, E.copia(E.sel.b), E.copia(E.sel.n), true); E.sin_sel() end, "Borrado (U deshace)")
end
function H.dividir()
  con("b", function(l)
    D.form({ titulo = "Dividir " .. #l .. " barra(s)", campos = { { id = "m", etq = "Cómo", tipo = "opcion", opciones = { "partes iguales", "en un punto" }, valor = 1 }, { id = "n", etq = "Partes", valor = 2, min = 2, max = 20 }, { id = "x", etq = et("Punto: x desde el inicio", "long"), valor = K("long", largo_min(l) / 2), min = 0 },
      { id = "r", etq = "En el punto, poner", tipo = "opcion", opciones = { "nudo rígido", "rótula" }, valor = 1 } }, aceptar = function(v)
        local x = In("long", v.x)
        if v.m == 2 and x >= largo_min(l) - 1e-4 or v.m == 2 and x < 1e-4 then return "El punto debe quedar dentro de la barra" end
        aplicar(function()
          for _, k in ipairs(l) do
            if v.m == 1 then M.dividir(E.m, k, floor(v.n))
            else
              local b = E.m.barras[k]
              local p, q, L = E.m.nudos[b.i], E.m.nudos[b.j], M.L(E.m, k)
              E.m.nudos[#E.m.nudos + 1] = { x = p.x + (q.x - p.x) * x / L, y = p.y + (q.y - p.y) * x / L }
              M.partir_barra(E.m, k, x, #E.m.nudos)
              if v.r == 2 then M.nudo_rotula(E.m, #E.m.nudos) end
            end
          end
          E.sin_sel()
        end, "Dividido: las cargas se repartieron")
      end })
  end)
end
function H.replicar()
  local t = E.cuantos()
  if t == 0 or Z.r then return aviso("Seleccione qué copiar") end
  D.form({ titulo = "Copiar la selección", campos = { { id = "x", etq = et("dx", "long"), valor = K("long", E.m.ejes.x[2] or 5) }, { id = "y", etq = et("dy", "long"), valor = 0 }, { id = "n", etq = "Copias", valor = 1, min = 1, max = 20 } }, aceptar = function(v)
    if v.x == 0 and v.y == 0 then return "Indique un desplazamiento" end
    aplicar(function()
      local m = E.m
      local lb, ln, cb, cn = E.lista("b"), E.lista("n"), E.copia(m.cb), E.copia(m.cn)
      for c = 1, floor(v.n) do
        local dx, dy = c * In("long", v.x), c * In("long", v.y)
        for _, k in ipairs(lb) do
          local b, e = m.barras[k], {}
          for q, w in pairs(b) do if q ~= "i" and q ~= "j" and q ~= "s" then e[q] = E.copia(w) end end
          local p, q = m.nudos[b.i], m.nudos[b.j]
          local id, ya = M.barra(m, M.nudo(m, p.x + dx, p.y + dy), M.nudo(m, q.x + dx, q.y + dy), b.s, e)
          if not ya then for _, w in ipairs(cb) do if w.b == k then local z = E.copia(w); z.b = id; m.cb[#m.cb + 1] = z end end end
        end
        for _, n in ipairs(ln) do
          local o = m.nudos[n]
          local id = M.nudo(m, o.x + dx, o.y + dy)
          local q = m.nudos[id]
          q.ap, q.ang, q.kr, q.ka = E.copia(o.ap), o.ang, E.copia(o.kr), o.ka
          for _, w in ipairs(cn) do if w.n == n then local z = E.copia(w); z.n = id; m.cn[#m.cn + 1] = z end end
        end
      end
    end, "Copiado")
  end })
end
function H.nudo_exacto()
  if Z.r then H.modelar() end
  local l = E.lista("n")
  local mover = H.tool ~= "barra" and #l == 1
  local o = mover and { E.m.nudos[l[1]].x, E.m.nudos[l[1]].y } or H.pts[1] or { 0, 0 }
  D.form({ titulo = mover and "Mover el nudo " .. l[1] or H.tool == "barra" and #H.pts > 0 and "Siguiente nudo de la barra" or "Nudo por coordenadas", campos = { { id = "x", etq = et("X", "long"), valor = K("long", o[1]) }, { id = "y", etq = et("Y", "long"), valor = K("long", o[2]) } }, aceptar = function(v)
    local x, y = In("long", v.x), In("long", v.y)
    if mover then
      local n = M.nudo_en(E.m, x, y)
      if n and n ~= l[1] then return "Ya hay un nudo ahí" end
      aplicar(function() E.m.nudos[l[1]].x, E.m.nudos[l[1]].y = x, y; M.orientar(E.m) end)
    elseif H.tool == "barra" then poner_barra({ x, y })
    else aplicar(function() local n = M.nudo(E.m, x, y); M.partir_en(E.m, n) end, "Nudo agregado") end
  end })
end

-- ------------------------------------------------------------ archivo
local function abrir(m) H.modelar(); E.abrir(m); Z.caso, H.cr = 1, nil; H.tool, H.pts = "sel", {}; Z.encuadrar() end
local function lg(id, e, v) return { id = id, etq = et(e, "long"), valor = K("long", v), min = 1e-3 } end
local function en(id, e, v, a, b) return { id = id, etq = e, valor = v, min = a, max = b } end
local function ds(id, e, v) return { id = id, etq = et(e, "dist"), valor = K("dist", v) } end
local AP = { "empotrado", "articulado" }
H.plantillas = {
  { "Pórtico", function() return { en("nv", "Vanos", 2, 1, 8), en("np", "Pisos", 2, 1, 10), lg("l", "Luz", 6), lg("h1", "Piso 1", 3.5), lg("h", "Demás", 3), ds("w", "w", 20), { id = "f", etq = et("F lat.", "fuerza"), valor = K("fuerza", 0) }, { id = "ap", etq = "Bases", tipo = "opcion", opciones = AP } } end,
    function(v) return M.portico({ nv = floor(v.nv), np = floor(v.np), l = In("long", v.l), h1 = In("long", v.h1), h = In("long", v.h), w = In("dist", v.w), f = In("fuerza", v.f), ap = v.ap }) end },
  { "Viga continua", function() return { en("nv", "Vanos", 3, 1, 10), lg("l", "Luz", 5), ds("w", "w", 10), { id = "ap", etq = "Izquierda", tipo = "opcion", opciones = { "empotrado", "articulado", "rodillo" }, valor = 2 } } end,
    function(v) return M.viga({ nv = floor(v.nv), l = In("long", v.l), w = In("dist", v.w), ap = v.ap }) end },
  { "Armadura", function() return { { id = "t", etq = "Tipo", tipo = "opcion", opciones = { "Pratt", "Howe", "Warren" } }, en("n", "Paneles", 6, 2, 16), lg("l", "Panel", 2), lg("h", "Peralte", 2), { id = "p", etq = et("P/nudo", "fuerza"), valor = K("fuerza", 10) } } end,
    function(v)
      if v.n % 2 ~= 0 then return "Use un número par de paneles" end
      return M.armadura({ tipo = ({ "pratt", "howe", "warren" })[v.t], n = v.n, l = In("long", v.l), h = In("long", v.h), p = In("fuerza", v.p) })
    end },
  { "Nave a dos aguas", function() return { lg("l", "Luz", 15), lg("h", "Columna", 5), lg("f", "Flecha", 2), ds("w", "w", 6), ds("v", "Viento", 4), { id = "ap", etq = "Bases", tipo = "opcion", opciones = AP } } end,
    function(v) return M.nave({ l = In("long", v.l), h = In("long", v.h), f = In("long", v.f), w = In("dist", v.w), v = In("dist", v.v), ap = v.ap }) end },
  { "Puente continuo", function() return { en("n", "Vanos", 3, 1, 5), lg("a", "L ext.", 20), lg("b", "L int.", 25) } end,
    function(v) local l = {}; for i = 1, floor(v.n) do l[i] = In("long", (i == 1 or i == floor(v.n)) and v.a or v.b) end return M.puente({ l = l }) end },
  { "Viga con tirantes (mixta)", function() return { lg("l", "Largo", 8), lg("h", "Altura", 3), ds("w", "w", 10) } end,
    function(v) return M.mixto({ l = In("long", v.l), h = In("long", v.h), w = In("dist", v.w) }) end },
  { "Ejercicio completo (ejemplo)", nil, function() return M.ejercicio() end },
}
function H.menu_plantillas()
  local it = {}
  for i, p in ipairs(H.plantillas) do it[i] = p[1] end
  D.menu({ titulo = "Plantillas", items = it, elegir = function(i)
    local p = H.plantillas[i]
    if not p[2] then abrir(p[3]()); return aviso("Apoyo inclinado, resorte, rótula, brazo y más") end
    D.form({ titulo = p[1], campos = p[2](), aceptar = function(v)
      local m = p[3](v)
      if type(m) == "string" then return m end
      abrir(m)
      aviso(#m.nudos .. " nudos, " .. #m.barras .. " barras")
    end, vista = function(gc, x, y, w, h, d)
      local v = D.valores(d)
      local m = v and p[3](v)
      col(gc, 255, 255, 255); gc:fillRect(x + 2, y + 2, w - 4, h - 4)
      col(gc, 150, 155, 170); gc:drawRect(x + 2, y + 2, w - 4, h - 4)
      local e = d.msg or type(m) == "string" and m
      if type(m) == "table" then Z.figura(gc, m, x + 2, y + 2, w - 4, h - 4, { marg = 14 }) end
      if e then gc:setFont("sansserif", "r", 7); col(gc, 190, 0, 0); for k, s in ipairs(D.ajustar(e, w * 1.2)) do gc:drawString(s, x + 5, y + 10 * k - 4, "top") end end
    end })
  end })
end
function H.nuevo()
  abrir(M.nuevo())
  H.biela = false
  H.set_tool("barra")
end
H.bib = {}                                    -- modelos guardados dentro del documento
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
    if borrar then table.remove(H.bib, i); aviso("Borrado") else abrir(E.copia(H.bib[i])) end
  end })
end
function H.menu_unidades()
  local fav, n = { "kN-m", "tf-m", "kgf-m", "kgf-cm", "N-mm", "kip-ft", "kip-in" }, {}
  for _, f in ipairs(U.fuerzas) do for _, l in ipairs(U.longitudes) do n[#n + 1] = f .. "-" .. l end end
  local it = E.copia(fav)
  it[#it + 1] = "Otra..."
  D.menu({ titulo = "Unidades (ahora " .. U.actual .. ")", items = it, elegir = function(i)
    if fav[i] then U.set(fav[i]); aviso("Unidades: " .. fav[i]) else D.menu({ titulo = "Unidades", items = n, elegir = function(k) U.set(n[k]) end }) end
    if Z.r and Z.r.fe then Z.r.fe = U.factor(Z.r.u) / U.factor("fuerza") end
  end })
end
H.AYUDA = {
  "DIBUJAR", "B barra   K biela (solo axial)   J nudo", "Clic en la rejilla o en un nudo; ESC corta la cadena.", "A: coordenadas exactas (con un nudo seleccionado, lo mueve).",
  "S seleccionar con clic   W ventana (dos esquinas)", "supr borra   U deshace   Y rehace", "",
  "VISTA", "flechas: mover   + y -: acercar y alejar   E encuadrar", "",
  "ASIGNAR (a lo seleccionado)", "P apoyo   C carga   Q sección   L extremos libres", "TAB: cambia el caso que se está cargando", "",
  "RESULTADOS", "R calcula   D deformada   N, V, M   F reacciones", "TAB: caso o combinación   * y /: escala del diagrama", "Clic en una barra: detalle y ecuaciones.", "Clic en un nudo: desplazamientos y reacciones.", "T tablas   G método de rigidez paso a paso",
  "I línea de influencia   O carga móvil", "En ellas, izq/der mueven la carga y ENTER da la tabla.", "ESC: volver a dibujar", "",
  "SIGNOS", "N + tracción.  V = dM/dx.", "M + tracciona la cara inferior de las vigas y la cara", "izquierda de las columnas, como el M3 de SAP2000.", "En Analizar, Opciones se cambia al signo de libro", "(+ a la derecha en columnas).",
  "M se dibuja siempre del lado traccionado.", "x va del nudo izquierdo al derecho; en columnas, de", "abajo hacia arriba.", "Giros y momentos en nudos: antihorario +.",
}
function H.acerca()
  D.texto("Acerca de", { "App Pórticos v1.0.1", "Autor: Adrián Castro Ramírez", "", "Pórticos, vigas y armaduras planas por el método", "de la rigidez, con el procedimiento paso a paso.", "",
    "Supuestos: material lineal y elástico, y", "desplazamientos pequeños (salvo P-Delta).", "No diseña secciones.", "", "Los resultados deben revisarse con criterio", "profesional antes de usarse." })
end

-- ------------------------------------------------------------ menus
local function op(t, f, k) return { t, f, k } end
local function alterna(c) return function() Z.v[c] = not Z.v[c]; if c == "sec" then Z.v.num = false elseif c == "num" then Z.v.sec = false end; E.pintar() end end
local function con_caso(fn) return function() H.con_analisis(function() local c = H.c(); fn(c) end) end end
H.menus = {
  { "Archivo", { op("Nuevo", H.nuevo), op("Plantillas y ejemplos...", H.menu_plantillas), op("Guardar como...", H.guardar_como), op("Abrir...", function() H.abrir_guardado() end), op("Borrar guardado...", function() H.abrir_guardado(true) end),
    op("Unidades...", H.menu_unidades), op("Tema claro / oscuro", function() T.poner(not T.oscuro); E.pintar() end), op("Guía rápida", function() D.texto("Guía rápida", H.AYUDA) end, "H"), op("Acerca de", H.acerca) } },
  { "Definir", { op("Ejes y rejilla...", Pn.ejes), op("Materiales...", Pn.materiales), op("Secciones...", Pn.secciones), op("Casos de carga...", Pn.casos), op("Combinaciones...", Pn.combos), op("Generar combinaciones...", Pn.generar),
    op("Carril = barras elegidas", Pn.carril), op("Trenes de carga...", Pn.trenes) } },
  { "Dibujar", { op("Seleccionar", function() H.set_tool("sel") end, "S"), op("Seleccionar con ventana", function() H.set_tool("vent") end, "W"), op("Seleccionar por tipo...", H.menu_sel), op("Barra", function() H.biela = false; H.set_tool("barra") end, "B"),
    op("Biela", function() H.biela = true; H.set_tool("barra") end, "K"), op("Nudo", function() H.set_tool("nudo") end, "J"), op("Coordenadas exactas...", H.nudo_exacto, "A"), op("Dividir barras...", H.dividir), op("Copiar...", H.replicar), op("Borrar selección", H.borrar, "supr"),
    op("Deshacer", function() if not E.deshacer() then aviso("Nada que deshacer") end end, "U"), op("Rehacer", function() if not E.rehacer() then aviso("Nada que rehacer") end end, "Y") } },
  { "Asignar", { op("Apoyo...", H.apoyos, "P"), op("Resorte a tierra...", H.resorte), op("Asentamiento...", H.asentamiento), op("Resorte entre 2 nudos...", H.resorte2), op("Rótula en el nudo...", H.rotula_nudo), op("Carga en nudos...", H.carga_nudo),
    op("Carga en barras...", H.carga_barra, "C"), op("Sección...", H.asignar_seccion, "Q"), op("Extremos: rótulas, bielas...", H.liberaciones, "L"), op("Brazos rígidos, EA ∞...", H.brazos) } },
  { "Analizar", { op("Calcular", function() H.resultado(H.ult or "M") end, "R"), op("Opciones...", Pn.opciones), op("P-Delta y carga crítica...", function() Pn.pdelta(H) end), op("Método paso a paso", con_caso(Pn.memoria), "G"), op("Línea de influencia...", function() Pn.influencia(H) end, "I"),
    op("Carga móvil...", function() Pn.movil(H) end, "O"), op("Envolvente móvil...", function() Pn.env_movil(H) end), op("Envolvente de comb....", function() Pn.env_combos(H) end) } },
  { "Mostrar", { op("Deformada", function() H.resultado("def") end, "D"), op("Axial N", function() H.resultado("N") end, "N"), op("Cortante V", function() H.resultado("V") end, "V"), op("Momento M", function() H.resultado("M") end, "M"), op("Reacciones", function() H.resultado("reac") end, "F"),
    op("Tablas", con_caso(Pn.tablas), "T"), op("Caso...", H.elegir_caso), op("Encuadrar", function() Z.encuadrar(); E.pintar() end, "E"), op("Números", alterna("num")), op("Nombres de sección", alterna("sec")), op("Cargas", alterna("cargas")), op("Ejes y cotas", alterna("ejes")), op("Valores", alterna("val")) } },
}

-- ------------------------------------------------------------ pintar
local ICO = { { "S", "sel" }, { "B", "barra" }, { "K", "biela" }, { "P" }, { "C" }, { "R" } }
local ICOR = { { "D", "def" }, { "N", "N" }, { "V", "V" }, { "M", "M" }, { "F", "reac" }, { "T" } }
local TIT = { def = "Deformada", N = "Axial N", V = "Cortante V", M = "Momento M", reac = "Reacciones" }

local function titulo()
  local r = Z.r
  if r.que == "env" then
    local u = Z.CANT[r.campo]
    return r.tit .. " (" .. U.etiqueta(u) .. ")", "máx " .. U.txt(u, r.env.max) .. "   mín " .. U.txt(u, r.env.min) .. "   ENTER: tabla"
  elseif r.que == "li" then
    return "Línea de influencia: " .. r.nom, "s = " .. U.len(r.s, 4) .. " " .. U.lu .. "   η = " .. U.num(r.fe * require("core.influencia").eta(r.li, r.s), 4) .. (r.u == "momento" and " " .. U.lu or "") .. "   izq/der: mover   ENTER: tabla"
  elseif r.que == "tren" then
    local det = {}
    local s = require("core.influencia").suma(r.li, r.p.veh, r.p.d, r.s, r.p.sen, r.sig, det)
    return r.p.veh.nom .. ": " .. r.nom, "Σ P·η = " .. U.txt(r.u, s) .. "   " .. (r.sig > 0 and "máx" or "mín") .. " total = " .. U.txt(r.u, r.p.v) .. "   ENTER: desglose"
  end
  local s = TIT[r.que] .. " - " .. E.nombre(r.c)
  if Z.CANT[r.que] and E.an then
    local e, u = Z.maximo(E.an, E.est(r.c), r.que), Z.CANT[r.que]
    return s .. " (" .. U.etiqueta(u) .. ")", "máx " .. U.num(K(u, e.max), 5) .. (e.bmax and " (B" .. e.bmax .. ")" or "") .. "   mín " .. U.num(K(u, e.min), 5) .. (e.bmin and " (B" .. e.bmin .. ")" or "")
  end
  local d = r.que == "def" and E.an and E.est(r.c).def
  if d and d.b then return s, "desplazamiento máximo " .. U.txt("desp", d.max) .. " en B" .. d.b .. ", x = " .. U.len(d.x, 4) .. " " .. U.lu end
  return s .. (r.que == "reac" and " (" .. U.etiqueta("fuerza") .. ", " .. U.etiqueta("momento") .. ")" or "")
end

local function pinta_menu(gc)
  local it = H.menus[H.menu][2]
  gc:setFont("sansserif", "r", 9)
  local w = 60
  for i = 1, #it do w = max(w, gc:getStringWidth(it[i][1]) + (it[i][3] and 34 or 14)) end
  local x = max(0, min(H.mx[H.menu][1], SW - w - 2))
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
local function boton(gc, y, s, act)
  if act then col(gc, 0, 90, 190) else col(gc, 255, 255, 255) end
  gc:fillRect(SW - LADO + 1, y, 16, 16)
  col(gc, 150, 155, 170); gc:drawRect(SW - LADO + 1, y, 16, 16)
  if act then T.fijo(gc, 255, 255, 255) else col(gc, 0, 70, 140) end
  gc:setFont("sansserif", "b", 9); gc:drawString(s, SW - LADO + 5, y + 1, "top")
end

function H.pintar(gc)
  if W.activo() then W.pintar(gc); D.pintar(gc); return end
  Z.pintar(gc)
  if not Z.r and H.tool ~= "sel" then
    for i = 1, #H.pts do local x, y = Z.p(H.pts[i][1], H.pts[i][2]); col(gc, 0, 105, 230); gc:drawRect(x - 3, y - 3, 6, 6) end
    if H.hov then
      local hx, hy = H.hov[4] or 0, H.hov[5] or 0
      if not H.hov[4] then hx, hy = Z.p(H.hov[1], H.hov[2]) end
      col(gc, 225, 100, 0)
      if #H.pts > 0 then
        local x, y = Z.p(H.pts[1][1], H.pts[1][2])
        if H.tool == "vent" then gc:drawRect(min(x, hx), min(y, hy), abs(hx - x), abs(hy - y)) else gc:drawLine(x, y, hx, hy) end
      end
      if H.tool ~= "vent" then gc:drawArc(hx - 5, hy - 5, 10, 10, 0, 360) end
    end
  end
  gc:setFont("sansserif", "r", 9)
  if Z.r and (E.an or Z.r.que == "env") then
    local a, b = titulo()
    col(gc, 255, 255, 255); gc:fillRect(0, BARRA, max(gc:getStringWidth(a), b and 240 or 0) + 6, b and 24 or 14)
    col(gc, 0, 80, 160); gc:drawString(a, 4, BARRA, "top")
    if b then gc:setFont("sansserif", "r", 7); col(gc, 55, 55, 68); gc:drawString(b, 4, BARRA + 13, "top") end
  elseif #E.m.nudos == 0 then
    col(gc, 90, 90, 110); gc:drawString("Archivo, Plantillas... o dibuje sobre la rejilla (B)", 14, BARRA + 4, "top")
  end
  -- barra de menus
  col(gc, 0, 70, 140); gc:fillRect(0, 0, SW, BARRA)
  gc:setFont("sansserif", "r", 9)
  H.mx = {}
  local x, anc, tot = 2, {}, 0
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
    local a = L[i][2]
    local act = Z.r and Z.r.que == a or not Z.r and (a == "sel" and H.tool == "sel" or H.tool == "barra" and a == (H.biela and "biela" or "barra"))
    boton(gc, BARRA + 3 + (i - 1) * 19, L[i][1], act)
  end
  for i, s in ipairs({ "+", "-", "E" }) do boton(gc, SH - 57 + (i - 1) * 19, s) end
  -- pie
  col(gc, 226, 229, 236); gc:fillRect(0, SH - PIE, SW - LADO, PIE)
  gc:setFont("sansserif", "r", 9)
  local c = Z.r and (Z.r.c and E.nombre(Z.r.c) or U.actual) or E.nombre(Z.caso)
  while #c > 1 and gc:getStringWidth(c) > 110 do c = c:gsub("[^\128-\191][\128-\191]*$", "") end
  col(gc, 190, 218, 255); local cw = gc:getStringWidth(c) + 8; gc:fillRect(2, SH - PIE + 1, cw, PIE - 2)
  col(gc, 20, 20, 20); gc:drawString(c, 6, SH - PIE, "top")
  H.xc = cw + 2
  local s = H.msg
  if not s and not Z.r then
    if H.hov and H.tool ~= "sel" and H.tool ~= "vent" then s = U.len(H.hov[1], 5) .. ", " .. U.len(H.hov[2], 5) .. " " .. U.lu .. (H.hov[3] and "  (N" .. H.hov[3] .. ")" or "")
    elseif H.tool == "barra" then s = (H.biela and "Biela: " or "Barra: ") .. (#H.pts == 0 and "primer nudo" or "siguiente nudo, ESC corta")
    elseif H.tool == "nudo" then s = "Nudo: clic donde va"
    elseif H.tool == "vent" then s = #H.pts == 0 and "Ventana: primera esquina" or "Ventana: esquina opuesta"
    else s = E.cuantos() > 0 and resumen_sel() or #E.m.nudos .. " nudos, " .. #E.m.barras .. " barras" end
  elseif not s then
    s = Z.r.que == "def" and "espacio: animar   ESC: dibujar" or Z.r.c and "clic en barra o nudo: detalle" or "ESC: dibujar"
    if E.an and E.an.Npd and Z.r.c then s = "P-Delta   " .. s end
  end
  col(gc, 55, 55, 68)
  local an = SW - LADO - H.xc - 8
  if gc:getStringWidth(s) > an then gc:setFont("sansserif", "r", 7) end
  while #s > 1 and gc:getStringWidth(s) > an do s = s:gsub("[^\128-\191][\128-\191]*$", "") end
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
local function usar_menu(i)
  local it = H.menus[H.menu][2][i]
  H.menu = nil
  if it then H.msg = nil; it[2]() end
  E.pintar()
end
local function en_menu(x)
  for k = 1, #(H.mx or {}) do if x >= H.mx[k][1] and x < H.mx[k][1] + H.mx[k][2] then return k end end
end
function H.mouseDown(x, y)
  if E.tarea then return end
  H.msg = nil
  if y < BARRA then
    local k = en_menu(x)
    H.menu, H.mi = k ~= H.menu and k or nil, 1
    return E.pintar()
  end
  if H.menu then
    local r = H.mrect
    if r and x >= r[1] and x < r[1] + r[3] and y >= r[2] then
      local i = floor((y - r[2] - 1) / r[4]) + 1
      if H.menus[H.menu][2][i] then return usar_menu(i) end
    end
    H.menu = nil
    return E.pintar()
  end
  if x >= SW - LADO then
    if y >= SH - 57 then H.charIn(({ "+", "-", "e" })[min(3, floor((y - SH + 57) / 19) + 1)])
    else local q = (Z.r and ICOR or ICO)[floor((y - BARRA - 3) / 19) + 1]; if q then H.charIn(q[1]:lower()) end end
    return
  end
  if y >= SH - PIE then if x < H.xc then H.elegir_caso() end return end
  if Z.r then
    if Z.r.c then
      local t, id, d = tocar(x, y)
      if t == "n" and E.an.usado[id] then Pn.nudo(id, Z.r.c) elseif t == "b" then Pn.detalle(id, Z.r.c, d) end
    elseif Z.r.que == "li" or Z.r.que == "tren" then
      local wx = Z.inv(x, y)
      local mj, bd
      for i = 0, 200 do local s = Z.r.li.L * i / 200; local a = Z.en_camino(E.an, Z.r.cam, s); if not bd or abs(a - wx) < bd then mj, bd = s, abs(a - wx) end end
      Z.r.s = mj
    end
    return E.pintar()
  end
  if H.tool == "sel" then
    local t, id = tocar(x, y)
    if t then E.sel[t][id] = not E.sel[t][id] or nil; if E.sel[t][id] then local n = E.cuantos(); aviso(n == 1 and (t == "n" and "Nudo " .. id .. "  (" .. U.len(E.m.nudos[id].x, 5) .. ", " .. U.len(E.m.nudos[id].y, 5) .. ")" or "Barra " .. id .. "  " .. E.m.secs[E.m.barras[id].s].nom .. "  L = " .. U.len(M.L(E.m, id), 5)) or resumen_sel()) end
    else E.sin_sel() end
  elseif H.tool == "vent" then
    local wx, wy = Z.inv(x, y)
    if #H.pts == 0 then H.pts = { { wx, wy } }
    else
      local x0, x1, y0, y1 = min(wx, H.pts[1][1]), max(wx, H.pts[1][1]), min(wy, H.pts[1][2]), max(wy, H.pts[1][2])
      local dentro = {}
      for n, o in ipairs(E.m.nudos) do if o.x >= x0 and o.x <= x1 and o.y >= y0 and o.y <= y1 then dentro[n], E.sel.n[n] = true, true end end
      for k, b in ipairs(E.m.barras) do if dentro[b.i] and dentro[b.j] then E.sel.b[k] = true end end
      H.pts, H.tool = {}, "sel"
      aviso(resumen_sel())
    end
  else
    local p = enganchar(x, y)
    if H.tool == "barra" then poner_barra(p)
    else aplicar(function() local n = M.nudo(E.m, p[1], p[2]); M.partir_en(E.m, n) end) end
  end
  E.pintar()
end
function H.mouseMove(x, y)
  if E.tarea then return end
  if H.menu then
    local r = H.mrect
    if y < BARRA then local k = en_menu(x); if k and k ~= H.menu then H.menu, H.mi = k, 1; E.pintar() end
    elseif r and x >= r[1] and x < r[1] + r[3] then local i = floor((y - r[2] - 1) / r[4]) + 1; if H.menus[H.menu][2][i] and i ~= H.mi then H.mi = i; E.pintar() end end
    return
  end
  if Z.r or H.tool == "sel" then H.hov = nil; return end
  if y < BARRA or y > SH - PIE or x > SW - LADO then if H.hov then H.hov = nil; E.pintar() end return end
  local h
  if H.tool == "vent" then h = { 0, 0, nil, x, y } else h = enganchar(x, y) end
  if not H.hov or h[1] ~= H.hov[1] or h[2] ~= H.hov[2] or h[4] ~= H.hov[4] or h[5] ~= H.hov[5] then H.hov = h; E.pintar() end
end

local TEC = { s = { 3, 1 }, w = { 3, 2 }, b = { 3, 4 }, k = { 3, 5 }, j = { 3, 6 }, a = { 3, 7 }, u = { 3, 11 }, y = { 3, 12 }, p = { 4, 1 }, c = { 4, 7 }, q = { 4, 8 }, l = { 4, 9 }, r = { 5, 1 }, g = { 5, 4 }, i = { 5, 5 }, o = { 5, 6 },
  d = { 6, 1 }, n = { 6, 2 }, v = { 6, 3 }, m = { 6, 4 }, f = { 6, 5 }, t = { 6, 6 }, e = { 6, 8 }, h = { 1, 8 } }
function H.charIn(ch)
  if E.tarea then return end
  H.menu, H.msg = nil, nil
  ch = ch:lower()
  if ch == "+" then Z.zoom(1.25) elseif ch == "-" or ch == "\226\136\146" then Z.zoom(0.8)
  elseif (ch == "*" or ch == "/") and Z.r then Z.r.f = max(0.1, min(20, (Z.r.f or 1) * (ch == "*" and 1.3 or 1 / 1.3)))
  elseif ch == " " then H.animar()
  elseif ch == "c" and not Z.r and #E.lista("b") == 0 and #E.lista("n") > 0 then H.carga_nudo()
  else
    local t = TEC[ch]
    if t then
      if t[1] == 6 and t[2] <= 5 then H.ult = ({ "def", "N", "V", "M", "reac" })[t[2]] end
      H.menus[t[1]][2][t[2]][2]()
    end
  end
  E.pintar()
end
function H.arrow(k)
  if E.tarea then return end
  if H.menu then
    local n = #H.menus[H.menu][2]
    if k == "up" then H.mi = (H.mi - 2) % n + 1 elseif k == "down" then H.mi = H.mi % n + 1
    else H.menu, H.mi = (H.menu - 1 + (k == "right" and 1 or -1)) % #H.menus + 1, 1 end
  elseif Z.r and (Z.r.que == "li" or Z.r.que == "tren") and (k == "left" or k == "right") then H.mover_carga((k == "right" and 1 or -1) * Z.r.li.L / 60)
  else local d = { left = { 20, 0 }, right = { -20, 0 }, up = { 0, 20 }, down = { 0, -20 } }; Z.mover(d[k][1], d[k][2]) end
  E.pintar()
end
function H.enter()
  if E.tarea then return end
  if H.menu then return usar_menu(H.mi) end
  local r = Z.r
  if not r then return end
  if r.que == "li" then Pn.tabla_li(r) elseif r.que == "tren" then Pn.desglose(r) elseif r.que == "env" then Pn.tabla_env(r) elseif r.c then Pn.tablas(r.c) end
end
function H.esc()
  if E.tarea then E.cancelar(); timer.stop()
  elseif H.menu then H.menu = nil
  elseif Z.r then H.modelar()
  elseif #H.pts > 0 then H.pts = {}
  elseif H.tool ~= "sel" then H.tool = "sel"
  else E.sin_sel() end
  H.msg = nil
  E.pintar()
end
function H.tab() if not E.tarea then H.siguiente(1) end end
function H.del() if not E.tarea then H.borrar() end end
function H.contexto() H.menu, H.mi = H.menu and nil or 1, 1; E.pintar() end
function H.timer()
  if E.tarea then
    E.seguir()
    if not E.tarea and not H.anim then timer.stop() end
    return
  end
  if H.anim and Z.r and Z.r.que == "def" then H.fase = (H.fase or 0) + 0.35; Z.r.fase = math.sin(H.fase); E.pintar() else timer.stop() end
end

E.al_cambiar = function() Z.r, H.anim = nil, nil end
E.al_error = function(e)
  E.sin_sel()
  if e.nudo then E.sel.n[e.nudo] = true end
  if e.barra then E.sel.b[e.barra] = true end
  Z.r = nil
  D.aviso(e.msg, "No se calculó")
end
return H
