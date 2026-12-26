-- ui/lienzo.lua - Dibujo del sistema y de los resultados.
--   Z.cam = { s, ox, oy } pixeles por cuadro y origen     Z.v = opciones de vista
--   Z.r = nil al dibujar, o { t = "Q"|"V"|"h"|"f"|"Re", n = "H"|"p" } con resultados
local E = require("ui.estado")
local T = require("ui.tema")
local U = require("ui.unidades")
local R = require("core.red")
local Z = { v = { datos = true, rej = true }, r = nil, cam = { s = 18, ox = 30, oy = 170 } }
local floor, abs, max, min, sqrt = math.floor, math.abs, math.max, math.min, math.sqrt
local col = T.col
local function rd(v) return floor(v + 0.5) end
Z.x0, Z.y0, Z.w, Z.h = 0, 16, 300, 181
local cam = Z.cam
function Z.p(x, y) return rd(cam.ox + cam.s * x), rd(cam.oy - cam.s * y) end
function Z.inv(px, py) return (px - cam.ox) / cam.s, (cam.oy - py) / cam.s end
local P = Z.p
function Z.encuadrar()
  local a, b, c, d = 1 / 0, -1 / 0, 1 / 0, -1 / 0
  for _, o in ipairs(E.m.nudos) do a, b, c, d = min(a, o.x), max(b, o.x), min(c, o.y), max(d, o.y) end
  if a > b then a, b, c, d = 0, 14, 0, 8 end
  if b - a < 4 then a, b = a - 2, b + 2 end
  if d - c < 3 then c, d = c - 1.5, d + 1.5 end
  local iz, de, ar, ab = 34, 44, 46, 34
  cam.s = min((Z.w - iz - de) / (b - a), (Z.h - ar - ab) / (d - c), 60)
  cam.ox = Z.x0 + iz + ((Z.w - iz - de) - cam.s * (b - a)) / 2 - cam.s * a
  cam.oy = Z.y0 + ar + ((Z.h - ar - ab) + cam.s * (d - c)) / 2 + cam.s * c
end
function Z.zoom(k)
  local cx, cy = Z.x0 + Z.w / 2, Z.y0 + Z.h / 2
  local s = max(3, min(150, cam.s * k)); k = s / cam.s
  cam.s, cam.ox, cam.oy = s, cx + (cam.ox - cx) * k, cy + (cam.oy - cy) * k
end
function Z.mover(dx, dy) cam.ox, cam.oy = cam.ox + dx, cam.oy + dy end

-- magnitudes: título, cantidad de unidades, valor
Z.MT = {
  Q = { "Caudal", "caudal", function(r) return r.Q end }, V = { "Velocidad", "vel", function(r) return r.V end }, h = { "Pérdida", "long", function(r) return abs(r.h) end },
  f = { "Factor f", nil, function(r) return r.f end }, Re = { "Reynolds", nil, function(r) return r.Re end },
}
Z.OT = { "Q", "V", "h", "f", "Re" }
Z.MN = { H = { "Carga H", "long" }, p = { "Presión", "pres" } }
-- escala de color, de menor a mayor
local ESC = { { 0, 140, 180 }, { 0, 150, 60 }, { 210, 160, 0 }, { 225, 100, 0 }, { 200, 0, 0 } }
function Z.color(v, a, b) local k = b - a > 1e-12 * abs(b) and floor((v - a) / (b - a) * 4.999) + 1 or 3; return ESC[max(1, min(5, k))] end
function Z.rango(q)
  local a, b = 1 / 0, -1 / 0
  for k = 1, #E.mr.tramos do local v = Z.MT[q][3](E.r.t[k]); if v then v = abs(v); a, b = min(a, v), max(b, v) end end
  return a, b
end

local ocupado = {}
local function choca(a, b, w, h)
  for i = 1, #ocupado do local o = ocupado[i]; if a < o[1] + o[3] and a + w > o[1] and b < o[2] + o[4] and b + h > o[2] then return true end end
end
local function reserva(a, b, w, h) if #ocupado < 260 then ocupado[#ocupado + 1] = { a, b, w, h } end end
-- bloque de líneas de texto en el primer lugar libre de una lista de posiciones { x, y } (esquina)
local function bloque(gc, L, pos)
  local w = 0
  for i = 1, #L do w = max(w, gc:getStringWidth(L[i][1])) end
  local h, q = 9 * #L, pos[1]
  for _, c in ipairs(pos) do local a, b = rd(c[1] - (c[3] or 0) * w), rd(c[2] - (c[4] or 0) * h); if a >= Z.x0 and a + w <= Z.x0 + Z.w and not choca(a, b, w, h) then q = nil; pos = { a, b }; break end end
  if q then pos = { rd(max(Z.x0, min(Z.x0 + Z.w - w, q[1] - (q[3] or 0) * w))), rd(q[2] - (q[4] or 0) * h) } end
  reserva(pos[1], pos[2], w, h)
  for i = 1, #L do local c = L[i][2] or { 20, 20, 20 }; col(gc, c[1], c[2], c[3]); gc:drawString(L[i][1], pos[1], pos[2] + 9 * (i - 1) - 1, "top") end
end
local function punta(gc, x, y, ux, uy, l)
  gc:fillPolygon({ rd(x), rd(y), rd(x - l * ux - l * 0.6 * uy), rd(y - l * uy + l * 0.6 * ux), rd(x - l * ux + l * 0.6 * uy), rd(y - l * uy - l * 0.6 * ux), rd(x), rd(y) })
end

local AZ, GR, NA, NE = { 0, 90, 200 }, { 90, 90, 110 }, { 225, 100, 0 }, { 20, 20, 20 }
function Z.nudo(gc, o, x, y, sel)                           -- símbolo; el punto (x, y) es la conexión
  local t = o.t
  if sel then col(gc, 0, 105, 230) else col(gc, 20, 20, 32) end
  if t == "N" then gc:fillArc(x - 3, y - 3, 7, 7, 0, 360); if sel then gc:drawArc(x - 6, y - 6, 12, 12, 0, 360) end; return end
  if t == "D" then
    gc:fillArc(x - 2, y - 2, 5, 5, 0, 360); col(gc, 0, 130, 210)
    for i = -1, 1 do gc:drawLine(x + 3, y + i * 2, x + 9, y + 3 + i * 3); gc:drawLine(x + 9, y + 3 + i * 3, x + 12, y + 9 + i * 3) end
    if sel then col(gc, 0, 105, 230); gc:drawArc(x - 6, y - 6, 12, 12, 0, 360) end
    return
  end
  local w = t == "L" and 5 or 11
  local a, h = y - 13, 16
  col(gc, 255, 255, 255); gc:fillRect(x - w, a, 2 * w, h)
  col(gc, 120, 180, 245); gc:fillRect(x - w, a + 5, 2 * w, h - 5)
  if sel then col(gc, 0, 105, 230) else col(gc, 20, 20, 32) end
  gc:drawPolyLine({ x - w, a - 2, x - w, a + h, x + w, a + h, x + w, a - 2 })
  if t == "P" then gc:drawLine(x - w, a - 2, x + w, a - 2); gc:setFont("sansserif", "r", 7); gc:drawString("p", x - 2, a - 5, "top") end
  if t == "R" then gc:drawLine(x - w, a + 1, x - 2, a + 5); gc:drawArc(x - 3, a + 2, 5, 5, 0, 360) end
  if t ~= "L" then col(gc, 0, 90, 200); gc:fillPolygon({ x - 3, a + 1, x + 3, a + 1, x, a + 5, x - 3, a + 1 }) end
  if sel then col(gc, 0, 105, 230); gc:drawRect(x - w - 2, a - 4, 2 * w + 4, h + 6) end
end
function Z.maquina(gc, t, x, y, ux, uy)
  if t.t == "valvula" then
    col(gc, 255, 255, 255); gc:fillRect(x - 6, y - 5, 12, 10)
    col(gc, 140, 50, 190)
    local function q(a, b) return rd(x + a * ux - b * uy), rd(y + a * uy + b * ux) end
    local x1, y1 = q(-6, -4); local x2, y2 = q(-6, 4); local x3, y3 = q(6, -4); local x4, y4 = q(6, 4)
    if t.tv == 2 then gc:fillPolygon({ x1, y1, x2, y2, rd(x + 6 * ux), rd(y + 6 * uy), x1, y1 }); gc:drawLine(x3, y3, x4, y4) else gc:drawPolyLine({ x1, y1, x4, y4, x3, y3, x2, y2, x1, y1 }) end
    if t.tv > 2 then gc:setFont("sansserif", "b", 7); gc:drawString(t.tv == 3 and "p" or "Q", x - 3, y - 15, "top") end
  else
    col(gc, 255, 255, 255); gc:fillArc(x - 7, y - 7, 14, 14, 0, 360)
    if t.t == "bomba" then col(gc, 200, 0, 0) else col(gc, 0, 140, 50) end
    gc:drawArc(x - 7, y - 7, 14, 14, 0, 360)
    if t.t == "bomba" then punta(gc, x + 6 * ux, y + 6 * uy, ux, uy, 9) else gc:setFont("sansserif", "b", 7); gc:drawString("T", x - 2, y - 5, "top") end
  end
end

function Z.pintar(gc)
  local m, res = E.m, Z.r and E.r
  if res then m = E.mr end
  ocupado = {}
  col(gc, 255, 255, 255); gc:fillRect(Z.x0, Z.y0, Z.w, Z.h)
  gc:clipRect("set", Z.x0, Z.y0, Z.w, Z.h)
  if not res and Z.v.rej and cam.s >= 7 then
    col(gc, 200, 204, 215)
    local a, b = Z.inv(Z.x0, Z.y0 + Z.h); local c, d = Z.inv(Z.x0 + Z.w, Z.y0)
    for i = math.ceil(a), floor(c) do for j = math.ceil(b), floor(d) do local x, y = P(i, j); gc:fillRect(x, y, 1, 1) end end
  end
  local mt, a, b
  if res then mt = Z.MT[Z.r.t]; a, b = Z.rango(Z.r.t) end
  local inc = {}
  for _, q in ipairs(m.inc) do local k = q.o .. q.id; inc[k] = inc[k] or {}; inc[k][q.c] = true end
  -- los símbolos reservan su lugar antes que los textos
  for _, o in ipairs(m.nudos) do local x, y = P(o.x, o.y); if o.t == "N" or o.t == "D" then reserva(x - 4, y - 4, 9, 9) else reserva(x - 12, y - 16, 24, 21) end end
  for k, t in ipairs(m.tramos) do                                  -- los trazos ocupan sitio, para no escribir encima
    local x1, y1 = P(m.nudos[t.i].x, m.nudos[t.i].y); local x2, y2 = P(m.nudos[t.j].x, m.nudos[t.j].y)
    local n = max(1, floor(sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) / 14))
    for i = 1, n - 1 do reserva(x1 + (x2 - x1) * i / n - 1, y1 + (y2 - y1) * i / n - 1, 3, 3) end
  end
  local rot = {}
  for k, t in ipairs(m.tramos) do
    local p, q = m.nudos[t.i], m.nudos[t.j]
    local x1, y1 = P(p.x, p.y); local x2, y2 = P(q.x, q.y)
    local dx, dy = x2 - x1, y2 - y1
    local d = max(1, sqrt(dx * dx + dy * dy))
    local ux, uy = dx / d, dy / d
    local mx, my = (x1 + x2) / 2, (y1 + y2) / 2
    local s = E.sel.t[k]
    local L = {}
    local r = res and res.t[k]
    if s then col(gc, 205, 228, 255); gc:setPen("thick", "smooth"); for i = -2, 2, 2 do gc:drawLine(x1 - rd(uy * i), y1 + rd(ux * i), x2 - rd(uy * i), y2 + rd(ux * i)) end end
    local c = NE
    if r then local v = mt[3](r); c = v and Z.color(abs(v), a, b) or GR end
    if t.cer then c = { 150, 150, 160 } end
    col(gc, c[1], c[2], c[3])
    gc:setPen(t.t == "tubo" and "medium" or "thin", t.cer and "dashed" or "smooth"); gc:drawLine(x1, y1, x2, y2); gc:setPen("thin", "smooth")
    if t.t == "tubo" then
      if r and abs(r.Q) > 1e-9 then local g = r.Q > 0 and 1 or -1; col(gc, c[1], c[2], c[3]); punta(gc, mx + 5 * g * ux, my + 5 * g * uy, g * ux, g * uy, 9) end
      if (t.qr or 0) ~= 0 then col(gc, 225, 100, 0); for i = 1, 4 do local x, y = x1 + dx * i / 5, y1 + dy * i / 5; gc:drawLine(rd(x), rd(y + 2), rd(x), rd(y + 7)); punta(gc, x, y + 9, 0, 1, 4) end end
      if #t.ac > 0 and not res then col(gc, 140, 50, 190); for _, z in ipairs(t.ac) do local f = max(0.06, min(0.94, z.s)); gc:fillRect(rd(x1 + dx * f) - 1, rd(y1 + dy * f) - 1, 4, 4) end end
    else Z.maquina(gc, t, rd(mx), rd(my), ux, uy) end
    L[1] = { t.nom, GR }
    if r then
      local v = mt[3](r)
      if t.t == "bomba" and Z.r.t == "h" then L[2] = { "H " .. U.n("long", r.Hb), AZ }
      elseif v then L[2] = { U.n(mt[2], Z.r.t == "Q" and abs(v) or v), AZ } end
      if r.est ~= "abierto" then L[#L + 1] = { r.est, NA } end
    elseif Z.v.datos then
      local z = inc["t" .. k] or {}
      if t.t == "tubo" then L[2] = { (z.L and "L?" or U.n("long", t.L)) .. " · " .. (z.D and "D?" or "Ø" .. U.n("diam", t.D)), (z.L or z.D) and NA or NE }
      elseif t.t == "bomba" then L[2] = { t.mod == 1 and #t.pt .. " pt" or t.mod == 2 and (z.P and "P?" or U.t("pot", t.P)) or U.t("long", t.Hb), z.P and NA or NE }
      elseif t.t == "turbina" then L[2] = { t.mod == 1 and U.t("pot", t.P) or U.t("long", t.Ht), NE }
      elseif t.tv == 3 then L[2] = { U.t("pres", t.p), NE } elseif t.tv == 4 then L[2] = { U.t("caudal", t.Q), NE } end
      if z.ru then L[#L + 1] = { "rugosidad?", NA } end; if z.qr then L[#L + 1] = { "qr?", NA } end; if z.K then L[#L + 1] = { "K?", NA } end
    end
    rot[#rot + 1] = function()
      local nx, ny = -uy, ux
      if ny > 0 then nx, ny = -nx, -ny end                         -- hacia arriba del trazo
      local g = t.t == "tubo" and 5 or 10
      local pos = {}
      for _, f in ipairs({ 0, 0.08, -0.08, 0.18, -0.18, 0.3, -0.3 }) do
        local cx, cy = mx + dx * f, my + dy * f
        pos[#pos + 1] = { cx + g * nx, cy + g * ny, nx > 0.3 and 0 or nx < -0.3 and 1 or 0.5, 1 }
        pos[#pos + 1] = { cx - g * nx, cy - g * ny, nx > 0.3 and 1 or nx < -0.3 and 0 or 0.5, 0 }
      end
      bloque(gc, L, pos)
    end
  end
  for n, o in ipairs(m.nudos) do local x, y = P(o.x, o.y); Z.nudo(gc, o, x, y, E.sel.n[n]) end
  gc:setFont("sansserif", "r", 7)
  for n, o in ipairs(m.nudos) do
    local x, y = P(o.x, o.y)
    local L = { { o.nom, NE } }
    if res then
      local mn = Z.r.n == "p" and res.p[n] or res.H[n]
      L[2] = { (Z.r.n == "p" and "p " or "H ") .. U.n(Z.MN[Z.r.n][2], mn, 5), Z.r.n == "p" and mn < -1e-3 and { 200, 0, 0 } or AZ }
    elseif Z.v.datos then
      local z = inc["n" .. n] or {}
      if R.FIJO[o.t] then L[2] = { z.H and "H ?" or "H " .. U.n("long", o.H, 5), z.H and NA or AZ }; if o.t == "P" then L[3] = { z.pg and "p ?" or U.t("pres", o.pg), z.pg and NA or NE } end
      else
        L[2] = { z.z and "z ?" or "z " .. U.n("long", o.z, 5), z.z and NA or GR }
        if (o.q ~= 0 or z.q) and o.t ~= "D" then L[3] = { z.q and "q ?" or "q " .. U.n("caudal", o.q), NA } end
        if o.t == "D" and o.d > 0 then L[3] = { "Ø" .. U.n("diam", o.d), NE } end
      end
    end
    local g, h = (o.t == "N" or o.t == "D") and 6 or 14, (o.t == "N" or o.t == "D") and 5 or 15
    bloque(gc, L, { { x, y + (h == 15 and 5 or 6), 0.5, 0 }, { x, y - h - 1, 0.5, 1 }, { x + g, y - 4, 0, 0.5 }, { x - g, y - 4, 1, 0.5 }, { x + g, y - h, 0, 1 }, { x - g, y - h, 1, 1 }, { x + g, y + 5, 0, 0 }, { x - g, y + 5, 1, 0 } })
  end
  gc:setFont("sansserif", "r", 7)
  for i = 1, #rot do rot[i]() end
  gc:clipRect("reset")
end

function Z.tocar(x, y)                                       -- "n", id | "t", id
  local m, bn, bd = E.m, nil, 90
  for n, o in ipairs(m.nudos) do
    local a, c = P(o.x, o.y)
    local t = o.t ~= "N" and o.t ~= "D"
    local d = (a - x) ^ 2 + (c - (t and 5 or 0) - y) ^ 2
    if d < (t and 170 or 90) and d < bd + (t and 80 or 0) then bn, bd = n, d end
  end
  if bn then return "n", bn end
  local bt
  bd = 8
  for k, t in ipairs(m.tramos) do
    local x1, y1 = P(m.nudos[t.i].x, m.nudos[t.i].y); local x2, y2 = P(m.nudos[t.j].x, m.nudos[t.j].y)
    local dx, dy = x2 - x1, y2 - y1
    local l2 = dx * dx + dy * dy
    if l2 > 0 then
      local f = max(0, min(1, ((x - x1) * dx + (y - y1) * dy) / l2))
      local d = sqrt((x - x1 - f * dx) ^ 2 + (y - y1 - f * dy) ^ 2)
      if t.t ~= "tubo" then d = min(d, sqrt((x - x1 - dx / 2) ^ 2 + (y - y1 - dy / 2) ^ 2) - 2) end
      if d < bd then bt, bd = k, d end
    end
  end
  if bt then return "t", bt end
end
return Z
