-- ui/lienzo.lua - Dibujo de la estructura, cargas y resultados.
--   Z.v = opciones de vista; Z.r = resultado visible (nil al modelar)
--     r = { que = "def"|"N"|"V2"|"V3"|"T"|"M2"|"M3"|"lam"|"reac", fuente = "caso"|"modo"|"sismo"|"est"|"th",
--           c = caso o combinacion, k = modo, d = direccion, f = factor de escala, fase = -1..1, comp = 0..8 }
local C = require("ui.camara")
local E = require("ui.estado")
local T = require("ui.tema")
local U = require("ui.unidades")
local A = require("core.analisis")
local S = require("core.sismo")
local MO = require("core.modal")
local Z = { v = { ext = false, num = false, cargas = true, ejes = true, sec = false, loc = false, cont = true }, r = nil, caso = 1 }
local floor, abs, max, min, sqrt = math.floor, math.abs, math.max, math.min, math.sqrt
local col = T.col

Z.CAMPOS = { N = 1, V2 = 2, V3 = 3, T = 4, M2 = 5, M3 = 6 }
Z.COMP = { [0] = "|u|", "F11", "F22", "F12", "M11", "M22", "M12", "V13", "V23" }

-- azul - celeste - verde - amarillo - rojo
local PAL = { { 40, 70, 200 }, { 0, 165, 215 }, { 60, 180, 75 }, { 245, 200, 30 }, { 215, 40, 40 } }
local function paleta(t)
  t = max(0, min(0.9999, t)) * 4
  local i = floor(t)
  local f, a, b = t - i, PAL[i + 1], PAL[i + 2]
  return floor(a[1] + (b[1] - a[1]) * f), floor(a[2] + (b[2] - a[2]) * f), floor(a[3] + (b[3] - a[3]) * f)
end
Z.paleta = paleta

function Z.nombre_caso(c)
  local m = E.m
  if c <= #m.casos then return m.casos[c].nom end
  local q = m.combos[c - #m.casos]
  return q and q.nom or "?"
end

-- estado de calculo que corresponde al resultado visible
function Z.estado(r)
  r = r or Z.r
  if r.fuente == "modo" then return MO.estado(E.mod, r.k) end
  if r.fuente == "sismo" then return S.estado(E.sis, r.d) end
  if r.fuente == "est" then return E.estat[r.d].est end
  if r.fuente == "th" then return require("core.vibra").estado(E.th, r.i) end
  local n = #E.m.casos
  return A.estado(E.an, r.c <= n and r.c or E.m.combos[r.c - n].f)
end

local function visible(ns)
  if C.modo == "3D" then return true end
  for i = 1, #ns do local o = E.m.nudos[ns[i]]; if not C.en_plano(o[1], o[2], o[3]) then return false end end
  return true
end
Z.visible = visible

local function diagonal()
  local a, b = { 1 / 0, 1 / 0, 1 / 0 }, { -1 / 0, -1 / 0, -1 / 0 }
  for n = 1, #E.m.nudos do for d = 1, 3 do local v = E.m.nudos[n][d]; a[d], b[d] = min(a[d], v), max(b[d], v) end end
  return sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2 + (b[3] - a[3]) ^ 2)
end

-- ------------------------------------------------------------ datos de resultados
local cache, cache0 = {}, {}                   -- el ultimo y el anterior
function Z.olvidar() cache, cache0 = {}, {} end
local function guardado(k)
  local ya = guardado(k)
  if ya then return ya end
  if cache0.k == k then return cache0.d end
end
local function guardar(k, d) cache0, cache = cache, { k = k, d = d }; return d end
local paso = function() end

local function clave(r) return table.concat({ E.ver, r.que == "def" and "def" or r.que, r.fuente, r.c or 0, r.k or 0, r.d or 0, r.i or 0, r.comp or 0 }, "/") end

-- valores de cada barra en NS+1 estaciones
function Z.diagrama(r)
  local k = clave(r)
  local ya = guardado(k)
  if ya then return ya end
  local an, q = E.an, Z.CAMPOS[r.que]
  local d = { b = {}, max = 0, min = 0, abs = 0 }
  local est = r.fuente ~= "sismo" and Z.estado(r)
  local ns = #an.barras > 150 and 4 or 8
  for i = 1, #an.barras do
    local b = an.barras[i]
    local v, xs = {}, {}
    local rb = est and A.barra(an, est, i)
    for s = 0, ns do xs[#xs + 1] = b.Lf * s / ns end
    if rb then                               -- los saltos y picos de las cargas puntuales
      for _, c in ipairs(rb.cargas) do if c.t ~= "w" then xs[#xs + 1] = c.a; xs[#xs + 1] = c.a + 1e-6 end end
      table.sort(xs)
    end
    for s = 1, #xs do
      if rb then v[s] = select(q, A.esf(rb, xs[s], s < #xs and xs[s + 1] - xs[s] < 2e-6)) else v[s] = select(q, S.esf(E.sis, r.d, i, xs[s])) end
      if v[s] > d.max then d.max = v[s]; d.imax = { i, xs[s] } end
      if v[s] < d.min then d.min = v[s]; d.imin = { i, xs[s] } end
    end
    d.b[i] = { v = v, x = xs }
    paso()
  end
  d.abs = max(d.max, -d.min)
  return guardar(k, d)
end

function Z.deformada(r)
  local k = clave(r)
  local ya = guardado(k)
  if ya then return ya end
  local est, d = Z.estado(r), { b = {}, n = {}, max = 0 }
  local ns = #E.an.barras > 100 and 3 or #E.an.barras > 30 and 6 or 10
  for i = 1, #E.an.barras do
    local p = A.deformada(E.an, est, i, ns)
    for s = 1, #p do local t = p[s]; t[7] = sqrt(t[4] ^ 2 + t[5] ^ 2 + t[6] ^ 2); if t[7] > d.max then d.max = t[7] end end
    d.b[i] = p
    paso()
  end
  for n = 1, #E.m.nudos do
    local u = A.desp(E.an, est, n)
    u[7] = sqrt(u[1] ^ 2 + u[2] ^ 2 + u[3] ^ 2)
    if u[7] > d.max then d.max = u[7] end
    d.n[n] = u
  end
  return guardar(k, d)
end

-- esfuerzos de laminas en 2 x 2 puntos
function Z.laminas(r)
  local k = clave(r)
  local ya = guardado(k)
  if ya then return ya end
  local d = { l = {}, max = -1 / 0, min = 1 / 0 }
  local est = Z.estado(r)
  for i = 1, #E.an.laminas do
    local l = E.an.laminas[i]
    if not l.mem then
      local v = {}
      for q = 1, 4 do
        local a, b = (q == 1 or q == 4) and -0.5 or 0.5, q < 3 and -0.5 or 0.5
        if r.comp == 0 then
          local s = 0
          for z = 1, 4 do
            local u = A.desp(E.an, est, l.n[z])
            local ra, sb = (z == 1 or z == 4) and -1 or 1, z < 3 and -1 or 1
            s = s + (1 + ra * a) * (1 + sb * b) / 4 * sqrt(u[1] ^ 2 + u[2] ^ 2 + u[3] ^ 2)
          end
          v[q] = s
        else v[q] = A.lamina(E.an, est, i, a, b)[r.comp] end
        d.max, d.min = max(d.max, v[q]), min(d.min, v[q])
      end
      d.l[i] = v
    end
  end
  return guardar(k, d)
end

function Z.preparar(r, p)
  paso = p
  if r.que == "def" then Z.deformada(r) elseif r.que == "lam" then Z.laminas(r) elseif Z.CAMPOS[r.que] then Z.diagrama(r) end
  paso = function() end
end

-- ------------------------------------------------------------ primitivas
local function linea(gc, a, b)
  local x1, y1 = C.p(a[1], a[2], a[3])
  local x2, y2 = C.p(b[1], b[2], b[3])
  gc:drawLine(x1, y1, x2, y2)
end
local function font(gc, s, e) gc:setFont("sansserif", e or "r", s or 7) end
local ocupado = {}
local function texto(gc, s, x, y)            -- no encima otras etiquetas
  local w = gc:getStringWidth(s)
  for _, d in ipairs({ { 0, 0 }, { 0, -9 }, { 0, 9 }, { -w - 6, 0 } }) do
    local a, b, ok = x + d[1], y + d[2], true
    for i = 1, #ocupado do
      local o = ocupado[i]
      if a < o[1] + o[3] and a + w > o[1] and b < o[2] + 9 and b + 9 > o[2] then ok = false; break end
    end
    if ok then
      if #ocupado < 120 then ocupado[#ocupado + 1] = { a, b, w } end
      gc:drawString(s, a, b, "top")
      return
    end
  end
end
local function flecha(gc, x1, y1, x2, y2)     -- punta en 2
  gc:drawLine(x1, y1, x2, y2)
  local dx, dy = x2 - x1, y2 - y1
  local l = sqrt(dx * dx + dy * dy)
  if l < 4 then return end
  dx, dy = dx / l, dy / l
  gc:fillPolygon({ x2, y2, floor(x2 - 5 * dx - 2.5 * dy), floor(y2 - 5 * dy + 2.5 * dx),
    floor(x2 - 5 * dx + 2.5 * dy), floor(y2 - 5 * dy - 2.5 * dx), x2, y2 })
end

local function rejilla(gc)
  local m = E.m
  local ex, ey, mo = m.ejes.x, m.ejes.y, C.modo
  gc:setPen("thin", "smooth")
  font(gc, 7)
  local function globo(s, x, y, z)
    local px, py = C.p(x, y, z)
    col(gc, 140, 140, 152); gc:drawArc(px - 6, py - 6, 12, 12, 0, 360)
    gc:drawString(s, px - floor(gc:getStringWidth(s) / 2), py - 5, "top")
  end
  local function let(i) return string.char(64 + (i - 1) % 26 + 1) end
  local zs = { 0 }
  for i = 1, #m.pisos do zs[#zs + 1] = m.pisos[i].z end
  local sep = (mo == "3D" and 22 or 14) / C.s
  if mo == "3D" or mo == "XY" then
    local z = mo == "XY" and C.plano or 0
    if #ex > 0 and #ey > 0 then
      for i = 1, #ex do
        col(gc, 200, 204, 215); linea(gc, { ex[i], ey[1], z }, { ex[i], ey[#ey], z })
        if Z.v.ejes then globo(let(i), ex[i], ey[1] - sep, z) end
      end
      for i = 1, #ey do
        col(gc, 200, 204, 215); linea(gc, { ex[1], ey[i], z }, { ex[#ex], ey[i], z })
        if Z.v.ejes then globo(tostring(i), ex[1] - sep, ey[i], z) end
      end
    end
  else
    local e = mo == "XZ" and ex or ey
    local function pt(a, z) if mo == "XZ" then return { a, C.plano, z } end return { C.plano, a, z } end
    if #e > 0 then
      local zt = zs[#zs]
      for i = 1, #e do
        col(gc, 200, 204, 215); linea(gc, pt(e[i], 0), pt(e[i], zt))
        if Z.v.ejes then local p = pt(e[i], zt + sep); globo(mo == "XZ" and let(i) or tostring(i), p[1], p[2], p[3]) end
      end
      for i = 1, #zs do
        col(gc, 200, 204, 215); linea(gc, pt(e[1], zs[i]), pt(e[#e], zs[i]))
        if Z.v.ejes then
          local p = pt(e[#e], zs[i]); local x, y = C.p(p[1], p[2], p[3])
          col(gc, 140, 140, 152); gc:drawString(i == 1 and "Base" or "P" .. (i - 1), x + 5, y - 5, "top")
        end
      end
    end
  end
end

local function apoyo(gc, n, k)
  local o = E.m.nudos[n]
  local a = o.ap
  local x, y = C.p(o[1], o[2], o[3])
  col(gc, 0, 140, 50)
  if o.kr then
    gc:drawPolyLine({ x, y, x - 3, y + 2, x + 3, y + 4, x - 3, y + 6, x + 3, y + 8, x, y + 10 })
    gc:drawLine(x - 5, y + 10, x + 5, y + 10)
  end
  if not a then return end
  local t, r = a[1] + a[2] + a[3], a[4] + a[5] + a[6]
  if t + r == 0 then return end
  if E.m.tipo == "XZ" then t, r = a[1] + a[3] + 1, a[5] * 3 elseif E.m.tipo == "XY" then t, r = a[3] * 3, (a[4] + a[5]) * 1.5 end
  if t == 3 and r >= 3 then
    gc:fillRect(x - 5, y + 1, 11, 3)
    for i = -4, 4, 4 do gc:drawLine(x + i, y + 4, x + i - 3, y + 7) end
  elseif t == 3 then gc:drawPolyLine({ x, y, x - 5, y + 8, x + 5, y + 8, x, y })
  else gc:drawArc(x - 4, y + 1, 8, 8, 0, 360); gc:drawLine(x - 6, y + 10, x + 6, y + 10) end
end

local EJES = { X = { 1, 0, 0 }, Y = { 0, 1, 0 }, Z = { 0, 0, 1 }, G = { 0, 0, -1 } }
local B = require("core.barra")

local function cargas(gc)
  local m, c = E.m, Z.caso
  if c > #m.casos then return end
  local mx = 0
  for _, q in ipairs(m.cn) do if q.c == c then for d = 1, 3 do mx = max(mx, abs(q.f[d])) end end end
  gc:setPen("thin", "smooth"); font(gc, 7)
  local pocas = #m.cn + #m.cb < 40
  local function vector(x, y, z, vx, vy, vz, l, s)       -- flecha que llega al punto
    local px, py = C.p(x, y, z)
    local h = l / C.s
    local qx, qy = C.p(x - vx * h, y - vy * h, z - vz * h)
    if abs(px - qx) + abs(py - qy) > 3 then flecha(gc, qx, qy, px, py)
    else gc:drawArc(px - 3, py - 3, 6, 6, 0, 360); gc:fillRect(px - 1, py - 1, 2, 2) end
    if s then texto(gc, s, qx + 2, qy - 8) end
  end
  for _, q in ipairs(m.cn) do
    if q.c == c and visible({ q.n }) then
      local o, f = m.nudos[q.n], q.f
      col(gc, 225, 100, 0)
      for d = 1, 3 do
        if f[d] ~= 0 then
          local v = { 0, 0, 0 }; v[d] = f[d] > 0 and 1 or -1
          vector(o[1], o[2], o[3], v[1], v[2], v[3], 14 + 8 * abs(f[d]) / mx, pocas and U.num(abs(f[d]) * U.factor("fuerza"), 3))
        end
        if (f[d + 3] or 0) ~= 0 then
          local x, y = C.p(o[1], o[2], o[3])
          gc:drawArc(x - 8, y - 8, 16, 16, 30, 270)
          if pocas then texto(gc, "M" .. ("xyz"):sub(d, d) .. " " .. U.num(f[d + 3] * U.factor("momento"), 3), x + 8, y - 14) end
        end
      end
    end
  end
  for _, q in ipairs(m.cb) do
    local b = m.barras[q.b]
    if q.c == c and visible({ b.i, b.j }) then
      local p, r = m.nudos[b.i], m.nudos[b.j]
      local L, R = B.ejes(p, r, b.ang)
      if L > 0 then
        local v = EJES[q.dir or "G"] or R[tonumber(q.dir)]
        local function pt(x) return p[1] + R[1][1] * x, p[2] + R[1][2] * x, p[3] + R[1][3] * x end
        col(gc, 225, 100, 0)
        if q.t == "w" then
          local a, z = q.a or 0, min(q.z or L, L)
          local w1, w2 = q.w1, q.w2 or q.w1
          local wm = max(abs(w1), abs(w2))
          if wm > 0 then
            local n = pocas and 5 or 2
            local pl = {}
            for i = 0, n do
              local s = i / n
              local w = w1 + (w2 - w1) * s
              local x, y, zz = pt(a + (z - a) * s)
              local px, py = C.p(x, y, zz)
              local h = 13 * w / wm / C.s
              local qx, qy = C.p(x - v[1] * h, y - v[2] * h, zz - v[3] * h)
              pl[#pl + 1] = qx; pl[#pl + 1] = qy
              if abs(px - qx) + abs(py - qy) > 4 then flecha(gc, qx, qy, px, py) end
            end
            gc:drawPolyLine(pl)
            if pocas then
              local i = floor(n / 2) * 2 + 1
              texto(gc, w1 == w2 and U.num(w1 * U.factor("dist"), 3) or U.num(w1 * U.factor("dist"), 3) .. "-" .. U.num(w2 * U.factor("dist"), 3), pl[i] + 1, pl[i + 1] - 9)
            end
          end
        else
          local x, y, zz = pt(min(q.a or 0, L))
          if q.t == "P" then
            local s = q.w1 < 0 and -1 or 1
            vector(x, y, zz, v[1] * s, v[2] * s, v[3] * s, 20, pocas and U.num(abs(q.w1) * U.factor("fuerza"), 3))
          else
            local px, py = C.p(x, y, zz)
            gc:drawArc(px - 7, py - 7, 14, 14, 30, 270)
            texto(gc, "M " .. U.num(q.w1 * U.factor("momento"), 3), px + 7, py - 12)
          end
        end
      end
    end
  end
  for _, q in ipairs(m.ca) do
    local l = m.laminas[q.l]
    if q.c == c and visible(l.n) and #m.ca < 60 then
      local x, y, z = 0, 0, 0
      for k = 1, 4 do local o = m.nudos[l.n[k]]; x, y, z = x + o[1] / 4, y + o[2] / 4, z + o[3] / 4 end
      local px, py = C.p(x, y, z)
      col(gc, 225, 100, 0)
      texto(gc, q.z0 and "empuje" or "q " .. U.num(q.q * U.factor("pres"), 3), px - 8, py - 5)
    end
  end
end

-- laminas ordenadas de atras hacia adelante
local function pinta_laminas(gc, def, k)
  local m, L = E.m, {}
  for i = 1, #m.laminas do
    local l = m.laminas[i]
    if visible(l.n) then
      local pts, prof, u = {}, 0, 0
      for q = 1, 4 do
        local o, d = m.nudos[l.n[q]], def and def.n[l.n[q]]
        local x, y, z
        if d then x, y, z = C.p(o[1] + k * d[1], o[2] + k * d[2], o[3] + k * d[3]); u = u + d[7] / 4 else x, y, z = C.p(o[1], o[2], o[3]) end
        pts[2 * q - 1], pts[2 * q], prof = x, y, prof + z
      end
      pts[9], pts[10] = pts[1], pts[2]
      L[#L + 1] = { pts, prof, i, u, l.mem }
    end
  end
  table.sort(L, function(a, b) return a[2] < b[2] end)
  local plano = C.modo ~= "3D"
  for q = 1, #L do
    local t = L[q]
    if def and def.max > 0 and Z.v.cont then T.fijo(gc, paleta(t[4] / def.max)); gc:fillPolygon(t[1])
    elseif E.sel.l[t[3]] then col(gc, 190, 218, 255); gc:fillPolygon(t[1])
    elseif not (Z.r and not def) or not t[5] then
      if t[5] then col(gc, 226, 229, 236) else col(gc, 244, 176, 176) end
      if not (Z.r and t[5]) or plano == false and def then gc:fillPolygon(t[1]) end
    end
    if t[5] then col(gc, 185, 195, 215) else col(gc, 200, 90, 90) end
    gc:drawPolyLine(t[1])
  end
end

local function pinta_barras(gc)
  local m = E.m
  local d
  for i = 1, #m.barras do
    local b = m.barras[i]
    if visible({ b.i, b.j }) then
      local p, q = m.nudos[b.i], m.nudos[b.j]
      local x1, y1 = C.p(p[1], p[2], p[3])
      local x2, y2 = C.p(q[1], q[2], q[3])
      if E.sel.b[i] then col(gc, 0, 105, 230); gc:setPen("medium", "smooth")
      elseif Z.r then col(gc, 150, 150, 160); gc:setPen("thin", "smooth")
      else
        col(gc, 30, 30, 50)
        gc:setPen((b.cer or #m.barras > 150) and "thin" or "medium", "smooth")
      end
      gc:drawLine(x1, y1, x2, y2)
      gc:setPen("thin", "smooth")
      local dx, dy = x2 - x1, y2 - y1
      local L = sqrt(dx * dx + dy * dy)
      if L > 26 and not Z.r then
        col(gc, 200, 0, 0)
        local function rot(s) local x, y = floor(x1 + dx * s), floor(y1 + dy * s); gc:drawArc(x - 2, y - 2, 5, 5, 0, 360) end
        if b.ri or b.cer then rot(7 / L) end
        if b.rj or b.cer then rot(1 - 7 / L) end
      end
      if (Z.v.num or Z.v.sec) and L > 18 and not (Z.r and Z.r.que ~= "reac") then
        font(gc, 7); col(gc, 0, 80, 160)
        texto(gc, Z.v.sec and m.secs[b.s].nom or tostring(i), floor((x1 + x2) / 2) + 2, floor((y1 + y2) / 2) - 8)
      end
      if Z.v.loc and L > 18 then
        local l, R = B.ejes(p, q, b.ang)
        d = 12 / C.s
        local c = { (p[1] + q[1]) / 2, (p[2] + q[2]) / 2, (p[3] + q[3]) / 2 }
        for e = 1, 3 do
          col(gc, e == 1 and 215 or 0, e == 2 and 140 or 30, e == 3 and 225 or 30)
          linea(gc, c, { c[1] + R[e][1] * d, c[2] + R[e][2] * d, c[3] + R[e][3] * d })
        end
      end
    end
  end
  gc:setPen("thin", "smooth")
  local g = #m.nudos > 120 and 0 or 1
  for n = 1, #m.nudos do
    local o = m.nudos[n]
    if visible({ n }) then
      if o.ap or o.kr then apoyo(gc, n) end
      if not Z.r or E.sel.n[n] then
        local x, y = C.p(o[1], o[2], o[3])
        if E.sel.n[n] then col(gc, 0, 105, 230); gc:fillRect(x - 3, y - 3, 7, 7)
        else col(gc, 30, 30, 50); gc:fillRect(x - g, y - g, 2 * g + 1, 2 * g + 1) end
        if Z.v.num and not Z.r then font(gc, 7); col(gc, 20, 120, 40); texto(gc, tostring(n), x + 4, y + 1) end
      end
    end
  end
end

-- vista extruida: caras laterales de cada barra con la seccion real
local function extruida(gc)
  local m, F = E.m, {}
  local az, el = C.az * math.pi / 180, C.el * math.pi / 180
  local ojo = C.modo == "3D" and { math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el) }
    or C.modo == "XY" and { 0, 0, 1 } or C.modo == "XZ" and { 0, -1, 0 } or { 1, 0, 0 }
  for i = 1, #m.barras do
    local b = m.barras[i]
    if visible({ b.i, b.j }) then
      local p, q = m.nudos[b.i], m.nudos[b.j]
      local L, R = B.ejes(p, q, b.ang)
      local s = m.secs[b.s]
      local h, w = (s.h or 0.2) / 2, (s.b or s.h or 0.2) / 2
      local col1 = abs(R[1][3]) > 0.9
      for c = 1, 4 do
        local ax, sg = c < 3 and 2 or 3, c % 2 == 0 and 1 or -1
        local nx = R[ax]
        local v = sg * (nx[1] * ojo[1] + nx[2] * ojo[2] + nx[3] * ojo[3])
        if v > 0 then
          local a, o, dd = ax == 2 and h or w, R[5 - ax], ax == 2 and w or h
          local pts, prof = {}, 0
          for z = 1, 4 do
            local e, u = (z == 1 or z == 4) and p or q, z < 3 and -dd or dd
            local x, y, pr = C.p(e[1] + sg * a * nx[1] + u * o[1], e[2] + sg * a * nx[2] + u * o[2], e[3] + sg * a * nx[3] + u * o[3])
            pts[2 * z - 1], pts[2 * z], prof = x, y, prof + pr / 4
          end
          pts[9], pts[10] = pts[1], pts[2]
          F[#F + 1] = { prof, pts, col1 and 1 or 2, v, E.sel.b[i] }
        end
      end
    end
  end
  for i = 1, #m.laminas do
    local l = m.laminas[i]
    if visible(l.n) then
      local pts, prof = {}, 0
      for z = 1, 4 do local o = m.nudos[l.n[z]]; local x, y, pr = C.p(o[1], o[2], o[3]); pts[2 * z - 1], pts[2 * z], prof = x, y, prof + pr / 4 end
      pts[9], pts[10] = pts[1], pts[2]
      F[#F + 1] = { prof, pts, l.mem and 3 or 4, 0.8, E.sel.l[i] }
    end
  end
  table.sort(F, function(a, b) return a[1] < b[1] end)
  local K = { { 86, 120, 160 }, { 70, 140, 130 }, { 205, 210, 218 }, { 214, 140, 120 } }
  for i = 1, #F do
    local f = F[i]
    local k, l = K[f[3]], 0.6 + 0.4 * f[4]
    if f[5] then T.fijo(gc, 90, 150, 235) else T.fijo(gc, floor(k[1] * l), floor(k[2] * l), floor(k[3] * l)) end
    gc:fillPolygon(f[2])
    T.fijo(gc, floor(k[1] * 0.45), floor(k[2] * 0.45), floor(k[3] * 0.45)); gc:drawPolyLine(f[2])
  end
end

local COL = { N = { 140, 50, 190, 214, 184, 232 }, V2 = { 215, 30, 30, 244, 176, 176 }, V3 = { 215, 30, 30, 244, 176, 176 },
              T = { 0, 150, 60, 172, 220, 190 }, M2 = { 20, 70, 225, 172, 194, 248 }, M3 = { 20, 70, 225, 172, 194, 248 } }
Z.UNI = { N = "fuerza", V2 = "fuerza", V3 = "fuerza", T = "momento", M2 = "momento", M3 = "momento" }

local function pinta_diagrama(gc)
  local r, an = Z.r, E.an
  local d = Z.diagrama(r)
  if d.abs < 1e-9 then return "todo cero" end
  local esc = 0.11 * diagonal() * r.f / d.abs
  local ax, sg = 2, 1                            -- momentos del lado traccionado
  if r.que == "M3" then sg = -1 elseif r.que == "M2" then ax, sg = 3, -1 elseif r.que == "V3" then ax = 3 end
  local c = COL[r.que]
  local vis = {}
  for i = 1, #an.barras do if visible({ an.barras[i].i, an.barras[i].j }) then vis[#vis + 1] = i end end
  local lleno = #vis <= 90
  local et = {}
  for z = 1, #vis do
    local i = vis[z]
    local b, t = an.barras[i], d.b[i]
    local o, R = E.m.nudos[b.i], b.R
    local pl, base = {}, {}
    local a = R[ax]
    -- en vistas planas un diagrama perpendicular al plano no se veria: se abate sobre el plano
    if C.modo ~= "3D" then
      local n = C.modo == "XY" and 3 or C.modo == "XZ" and 2 or 1
      if abs(a[n]) > 0.7 then a = R[5 - ax] end
    end
    local km, kn = 1, 1
    for s = 1, #t.v do
      local x, v = b.bi + t.x[s], t.v[s] * esc * sg
      local px, py, pz = o[1] + R[1][1] * x, o[2] + R[1][2] * x, o[3] + R[1][3] * x
      pl[2 * s - 1], pl[2 * s] = C.p(px + a[1] * v, py + a[2] * v, pz + a[3] * v)
      base[2 * s - 1], base[2 * s] = C.p(px, py, pz)
      if t.v[s] > t.v[km] then km = s end
      if t.v[s] < t.v[kn] then kn = s end
    end
    if lleno then
      col(gc, c[4], c[5], c[6])
      for s = 1, #t.v - 1 do
        local a1, a2, b1, b2 = base[2 * s - 1], base[2 * s], base[2 * s + 1], base[2 * s + 2]
        if t.v[s] * t.v[s + 1] >= 0 then
          gc:fillPolygon({ a1, a2, pl[2 * s - 1], pl[2 * s], pl[2 * s + 1], pl[2 * s + 2], b1, b2, a1, a2 })
        else                                 -- cambia de signo: dos triangulos
          local z = t.v[s] / (t.v[s] - t.v[s + 1])
          local c1, c2 = floor(a1 + (b1 - a1) * z + 0.5), floor(a2 + (b2 - a2) * z + 0.5)
          gc:fillPolygon({ a1, a2, pl[2 * s - 1], pl[2 * s], c1, c2, a1, a2 })
          gc:fillPolygon({ b1, b2, pl[2 * s + 1], pl[2 * s + 2], c1, c2, b1, b2 })
        end
      end
    end
    col(gc, c[1], c[2], c[3])
    gc:drawPolyLine(pl)
    gc:drawLine(base[1], base[2], pl[1], pl[2])
    gc:drawLine(base[#base - 1], base[#base], pl[#pl - 1], pl[#pl])
    local ult = #t.v
    for _, s in ipairs({ 1, km, kn, ult }) do
      if abs(t.v[s]) > 0.03 * d.abs then et[#et + 1] = { abs(t.v[s]), t.v[s], pl[2 * s - 1], pl[2 * s] } end
    end
  end
  table.sort(et, function(a, b) return a[1] > b[1] end)
  font(gc, 7); col(gc, 20, 20, 32)
  local visto, k = {}, 0
  for i = 1, #et do
    local e = et[i]
    local cl = e[3] .. "," .. e[4]
    if not visto[cl] then
      visto[cl] = true
      k = k + 1
      texto(gc, U.num(e[2] * U.factor(Z.UNI[r.que]), 3), e[3] + 2, e[4] - 8)
    end
    if k >= (#vis > 25 and 4 or 16) then break end
  end
  return "máx " .. U.num(d.max * U.factor(Z.UNI[r.que]), 4) .. "  mín " .. U.num(d.min * U.factor(Z.UNI[r.que]), 4) .. " " .. U.etiqueta(Z.UNI[r.que])
end

local function escala_def(d, r)
  if r.fuente == "th" then return 0.09 * diagonal() * r.f / E.th.umax end
  return d.max > 0 and 0.09 * diagonal() * r.f / d.max or 0
end
Z.escala_def = escala_def

local function pinta_def(gc)
  local r = Z.r
  local d = Z.deformada(r)
  local k = escala_def(d, r) * (r.fase or 1)
  pinta_laminas(gc, d, k)
  gc:setPen(#d.b > 150 and "thin" or "medium", "smooth")
  col(gc, 0, 150, 60)
  for i = 1, #d.b do
    local b = E.an.barras[i]
    if visible({ b.i, b.j }) then
      local x0, y0
      for s = 1, #d.b[i] do
        local p = d.b[i][s]
        local x, y = C.p(p[1] + k * p[4], p[2] + k * p[5], p[3] + k * p[6])
        if x0 then
          if Z.v.cont then T.fijo(gc, paleta((p[7] + d.b[i][s - 1][7]) / 2 / d.max)) end
          gc:drawLine(x0, y0, x, y)
        end
        x0, y0 = x, y
      end
    end
  end
  gc:setPen("thin", "smooth")
  if r.fuente == "modo" then return nil end
  return "|u| máx " .. U.txt("desp", d.max, 4)
end

function Z.uni_lam(c) return c == 0 and "desp" or (c <= 3 or c >= 7) and "dist" or "mdist" end
local function pinta_lam(gc)
  local r, m = Z.r, E.m
  local d = Z.laminas(r)
  if d.max < d.min then return "No hay láminas con rigidez (muros)" end
  local L = {}
  for i, v in pairs(d.l) do
    local l = m.laminas[i]
    if visible(l.n) then
      local P, prof = {}, 0
      for q = 1, 4 do local o = m.nudos[l.n[q]]; local x, y, z = C.p(o[1], o[2], o[3]); P[q] = { x, y }; prof = prof + z end
      L[#L + 1] = { prof, P, v }
    end
  end
  table.sort(L, function(a, b) return a[1] < b[1] end)
  local rg = d.max - d.min
  if rg < 1e-12 then rg = 1 end
  for q = 1, #L do
    local P, v = L[q][2], L[q][3]
    local function me(a, b) return { floor((P[a][1] + P[b][1]) / 2), floor((P[a][2] + P[b][2]) / 2) } end
    local M = { me(1, 2), me(2, 3), me(3, 4), me(4, 1) }
    local c = { floor((P[1][1] + P[2][1] + P[3][1] + P[4][1]) / 4), floor((P[1][2] + P[2][2] + P[3][2] + P[4][2]) / 4) }
    for k = 1, 4 do
      local a, b, e = P[k], M[k], M[(k + 2) % 4 + 1]
      T.fijo(gc, paleta((v[k] - d.min) / rg))
      gc:fillPolygon({ a[1], a[2], b[1], b[2], c[1], c[2], e[1], e[2], a[1], a[2] })
    end
    col(gc, 150, 155, 170)
    gc:drawPolyLine({ P[1][1], P[1][2], P[2][1], P[2][2], P[3][1], P[3][2], P[4][1], P[4][2], P[1][1], P[1][2] })
  end
  -- leyenda
  local x, y = C.x0 + 6, C.y0 + C.h - 30
  for i = 0, 19 do T.fijo(gc, paleta(i / 19)); gc:fillRect(x + 4 * i, y, 4, 6) end
  local u = Z.uni_lam(r.comp)
  font(gc, 7); col(gc, 20, 20, 32)
  gc:drawString(U.num(d.min * U.factor(u), 3), x, y + 6, "top")
  local s = U.num(d.max * U.factor(u), 3)
  gc:drawString(s, x + 80 - gc:getStringWidth(s), y + 6, "top")
  return Z.COMP[r.comp] .. ": " .. U.num(d.min * U.factor(u), 4) .. " a " .. U.txt(u, d.max, 4)
end

local function pinta_reac(gc)
  local k = clave(Z.r)
  local R, s = guardado(k) or guardar(k, A.reacciones(E.an, Z.estado(Z.r))), { 0, 0, 0 }
  font(gc, 7)
  for n, f in pairs(R) do
    for d = 1, 3 do s[d] = s[d] + f[d] end
    if visible({ n }) then
      local o = E.m.nudos[n]
      local x, y = C.p(o[1], o[2], o[3])
      col(gc, 205, 0, 165)
      if abs(f[3]) > 1e-6 then if f[3] > 0 then flecha(gc, x, y + 26, x, y + 11) else flecha(gc, x, y + 11, x, y + 26) end end
      texto(gc, "Rz " .. U.num(f[3] * U.factor("fuerza"), 4), x + 4, y + 14)
      if C.modo ~= "3D" and C.modo ~= "XY" then
        local h, q = C.modo == "XZ" and f[1] or f[2], C.modo == "XZ" and f[5] or f[4]
        texto(gc, "H " .. U.num(h * U.factor("fuerza"), 4), x + 4, y + 23)
        if abs(q) > 1e-6 then texto(gc, "M " .. U.num(q * U.factor("momento"), 4), x + 4, y + 32) end
      end
    end
  end
  return "ΣR = " .. U.num(s[1] * U.factor("fuerza"), 4) .. ", " .. U.num(s[2] * U.factor("fuerza"), 4) .. ", " .. U.txt("fuerza", s[3], 4)
end

local function triada(gc)
  local x0, y0 = C.x0 + 16, C.y0 + C.h - 14
  if Z.r and Z.r.que == "lam" then y0 = y0 - 26 end
  local cx, cy = C.p(C.cx, C.cy, C.cz)
  font(gc, 7, "b")
  for d = 1, 3 do
    local q = { C.cx, C.cy, C.cz }; q[d] = q[d] + 1
    local x, y = C.p(q[1], q[2], q[3])
    local dx, dy = (x - cx) / C.s * 13, (y - cy) / C.s * 13
    if abs(dx) + abs(dy) > 2 then
      col(gc, d == 1 and 200 or 0, d == 2 and 140 or 0, d == 3 and 225 or 0)
      gc:drawLine(x0, y0, floor(x0 + dx), floor(y0 + dy))
      gc:drawString(("XYZ"):sub(d, d), floor(x0 + dx * 1.25) - 2, floor(y0 + dy * 1.25) - 5, "top")
    end
  end
end

-- devuelve el texto de resumen del resultado
function Z.pintar(gc, H)
  col(gc, 255, 255, 255); gc:fillRect(0, 0, C.x0 + C.w + 20, C.y0 + C.h + 20)
  ocupado = {}
  rejilla(gc)
  local r, txt = Z.r, nil
  if r and r.que == "def" then
    if (r.fase or 1) == 1 then pinta_barras(gc) end
    txt = pinta_def(gc)
  elseif r and r.que == "lam" then txt = pinta_lam(gc); pinta_barras(gc)
  elseif r then
    pinta_laminas(gc); pinta_barras(gc)
    txt = r.que == "reac" and pinta_reac(gc) or r.que ~= "reac" and pinta_diagrama(gc)
  elseif Z.v.ext then extruida(gc)
  else
    pinta_laminas(gc); pinta_barras(gc)
    if Z.v.cargas then cargas(gc) end
  end
  triada(gc)
  return txt
end

return Z
