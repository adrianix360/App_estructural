-- ui/grafico.lua - Dibujo de graficos: ejes lineales o logaritmicos, franjas, guias, estratos y diagrama de fases.
-- El cursor recorre la serie principal; el acercamiento se hace alrededor del cursor.
local T = require("ui.tema")
local U = require("core.unid")
local N = U.N
local G = {}
local floor, min, max = math.floor, math.min, math.max
local COL = { azul = { 20, 70, 225 }, rojo = { 215, 30, 30 }, negro = { 20, 20, 20 }, verde = { 0, 140, 50 }, gris = { 120, 120, 132 }, cafe = { 160, 110, 50 }, morado = { 140, 50, 190 } }
local function col(gc, c) c = COL[c] or COL.azul; T.col(gc, c[1], c[2], c[3]) end
local function log10(v) return math.log(v) / math.log(10) end

local function paso(r, n)
  local b = 10 ^ floor(log10(r / n))
  local f = r / n / b
  return (f < 1.5 and 1 or f < 3.5 and 2 or f < 7.5 and 5 or 10) * b
end
-- posicion sobre la serie: i entero con interpolacion entre puntos
local function leer(s, q)
  local n = #s.pts / 2
  if n == 1 then return s.pts[1], s.pts[2] end
  local i = min(n - 1, floor(q * (n - 1)) + 1)
  return i, q * (n - 1) - (i - 1)
end
function G.cursor(g, log)
  local s = g.series[g.principal or 1]
  if not s or #s.pts < 4 or not g.cur then return nil end
  local i, r = leer(s, g.cur)
  local x1, y1, x2, y2 = s.pts[2 * i - 1], s.pts[2 * i], s.pts[2 * i + 1], s.pts[2 * i + 2]
  if log then return 10 ^ (log10(x1) + (log10(x2) - log10(x1)) * r), y1 + (y2 - y1) * r end
  return x1 + (x2 - x1) * r, y1 + (y2 - y1) * r
end
function G.mover(g, d)
  if g.fases then return end
  g.cur = max(0, min(1, (g.cur or (d > 0 and -0.02 or 1.02)) + d * 0.02))
end
function G.zoom(g, d) if not g.fases then g.zm = max(1, min(16, (g.zm or 1) * (d > 0 and 1.5 or 1 / 1.5))) end end

local function fases(gc, g, x, y, w, h)
  local f = g.fases
  local bx, bw, by, bh = x + 86, 84, y + 18, h - 32
  local tot = f.va + f.vw + f.vs
  gc:setFont("sansserif", "r", 9); T.col(gc, 60, 60, 80)
  gc:drawString(f.um .. " (" .. f.masa .. ")", x + 8, y + 1, "top"); gc:drawString("vol. (" .. f.vol .. ")", bx + bw + 6, y + 1, "top")
  local yy = by
  local C = { { "aire", f.va, 0, 236, 238, 244 }, { "agua", f.vw, f.mw, 172, 194, 248 }, { "sólidos", f.vs, f.ms, 225, 205, 170 } }
  for i, q in ipairs(C) do
    local hh = i == 3 and by + bh - yy or floor(bh * q[2] / tot + 0.5)
    if hh > 0 then
      T.col(gc, q[4], q[5], q[6]); gc:fillRect(bx, yy, bw, hh)
      T.col(gc, 20, 20, 20); gc:drawRect(bx, yy, bw, hh)
      if hh >= 9 then
        local ty = yy + floor(hh / 2) - 7
        gc:drawString(q[1], bx + floor((bw - gc:getStringWidth(q[1])) / 2), ty, "top")
        local a = N(q[3], 4); gc:drawString(a, bx - 6 - gc:getStringWidth(a), ty, "top"); gc:drawString(N(q[2], 4), bx + bw + 6, ty, "top")
      end
      yy = yy + hh
    end
  end
  for i, l in ipairs(f.lado) do
    T.col(gc, 0, 80, 160); gc:drawString(l[1], x + w - 82, by + (i - 1) * 16, "top")
    T.col(gc, 20, 20, 20); gc:drawString(l[2], x + w - 54, by + (i - 1) * 16, "top")
  end
  T.col(gc, 90, 90, 110); gc:drawString(f.base and "a escala, con volumen total 1" or "a escala de la muestra", x + 40, y + h - 13, "top")
end

function G.pintar(gc, g, x, y, w, h)
  T.col(gc, 255, 255, 255); gc:fillRect(x, y, w, h)
  if g.fases then return fases(gc, g, x, y, w, h) end
  gc:setFont("sansserif", "r", 7)
  local izq = g.estratos and 78 or 38
  local px, py, pw, ph = x + izq, y + 13, w - izq - 10, h - 13 - 34
  local lx = g.x.log
  local function tx(v) return lx and log10(max(v, 1e-9)) or v end
  local x0, x1, y0, y1 = tx(g.x.min), tx(g.x.max), g.y.min, g.y.max
  local cx, cy = G.cursor(g, lx)
  if (g.zm or 1) > 1.01 then
    local a, b = cx and tx(cx) or (x0 + x1) / 2, cy or (y0 + y1) / 2
    local dx, dy = (x1 - x0) / g.zm, (y1 - y0) / g.zm
    a = max(x0 + dx / 2, min(x1 - dx / 2, a)); b = max(y0 + dy / 2, min(y1 - dy / 2, b))
    x0, x1, y0, y1 = a - dx / 2, a + dx / 2, b - dy / 2, b + dy / 2
  end
  if x1 - x0 < 1e-12 then x1 = x0 + 1 end
  if y1 - y0 < 1e-12 then y1 = y0 + 1 end
  local function lim(v) return max(-4000, min(4000, floor(v + 0.5))) end
  local function X(v) return lim(px + (tx(v) - x0) / (x1 - x0) * pw) end
  local function Y(v) local r = (v - y0) / (y1 - y0); return lim(g.y.inv and py + r * ph or py + ph - r * ph) end
  -- rejilla
  local function vert(v, txt, tenue)
    local q = X(v)
    if q >= px - 1 and q <= px + pw + 1 then
      T.col(gc, 234, 234, 238); gc:drawLine(q, py, q, py + ph)
      if txt then T.col(gc, 60, 60, 80); gc:drawString(txt, min(q - floor(gc:getStringWidth(txt) / 2), x + w - gc:getStringWidth(txt) - 1), py + ph + 1, "top") end
    end
  end
  if lx then
    for d = floor(x0), math.ceil(x1) do for k = 1, 9 do vert(k * 10 ^ d, (k == 1 or (x1 - x0 < 1.3 and (k == 2 or k == 3 or k == 5))) and N(k * 10 ^ d)) end end
  else local s = paso(x1 - x0, 6); for k = math.ceil(x0 / s - 1e-9), floor(x1 / s + 1e-9) do vert(k * s, N(k * s, 4)) end end
  local s = paso(y1 - y0, 6)
  for k = math.ceil(y0 / s - 1e-9), floor(y1 / s + 1e-9) do
    local q, t = Y(k * s), N(k * s, 4)
    T.col(gc, 234, 234, 238); gc:drawLine(px, q, px + pw, q)
    T.col(gc, 60, 60, 80); gc:drawString(t, px - 3 - gc:getStringWidth(t), q - 5, "top")
  end
  gc:drawString(g.y.tit or "", x + (g.estratos and izq - 10 or 2), y + 1, "top")
  local t = g.x.tit or ""; gc:drawString(t, px + max(0, floor((pw - gc:getStringWidth(t)) / 2)), py + ph + 11, "top")
  -- columna de estratos
  if g.estratos then
    for i, e in ipairs(g.estratos) do
      local a, b = max(py, Y(e[1])), min(py + ph, Y(e[2]))
      if b > a then
        if i % 2 == 1 then T.col(gc, 238, 228, 205) else T.col(gc, 222, 205, 170) end
        gc:fillRect(x + 4, a, 46, b - a); T.col(gc, 120, 120, 132); gc:drawRect(x + 4, a, 46, b - a)
        if b - a > 11 then T.col(gc, 20, 20, 20); gc:drawString(e[3], x + 8, floor((a + b) / 2) - 5, "top") end
      end
    end
    if g.nf and g.nf >= y0 and g.nf <= y1 then local q = Y(g.nf); T.col(gc, 20, 70, 225); gc:drawLine(x + 2, q, x + 53, q); gc:fillPolygon({ x + 44, q - 6, x + 52, q - 6, x + 48, q - 1 }) end
  end
  gc:clipRect("set", px, py, pw + 1, ph + 1)
  if g.banda then
    local a, b, p = g.banda[1], g.banda[2], {}
    for i = 1, #b, 2 do p[#p + 1] = X(b[i]); p[#p + 1] = Y(b[i + 1]) end
    for i = #a - 1, 1, -2 do p[#p + 1] = X(a[i]); p[#p + 1] = Y(a[i + 1]) end
    T.col(gc, 205, 236, 214); gc:fillPolygon(p)
    p[#p + 1] = p[1]; p[#p + 1] = p[2]
    T.col(gc, 0, 140, 50); gc:drawPolyLine(p)
  end
  for _, z in ipairs(g.horiz or {}) do local q = Y(z[1]); T.col(gc, 0, 140, 50); gc:setPen("thin", "dashed"); gc:drawLine(px, q, px + pw, q); gc:setPen("thin", "smooth"); gc:drawString(z[2], px + 3, q - 10, "top") end
  if x1 - x0 < 1e-12 then return end
  if g.zonas then
    local a = nil
    T.col(gc, 160, 110, 50)
    for _, z in ipairs(g.zonas) do
      local b = X(z[1]); if z[1] < g.x.max then gc:setPen("thin", "dashed"); gc:drawLine(b, py, b, py + ph); gc:setPen("thin", "smooth") end
      local c0 = max(px, a or px); local ww = gc:getStringWidth(z[2])
      local m = floor((c0 + min(px + pw, b) - ww) / 2)
      if min(px + pw, b) - c0 > ww then gc:drawString(z[2], m, py + ph - 11, "top") end
      a = b
    end
  end
  for _, q in ipairs(g.guias or {}) do
    local a, b = X(q[1]), Y(q[2])
    T.col(gc, 215, 30, 30); gc:setPen("thin", "dashed"); gc:drawLine(px, b, a, b); gc:drawLine(a, b, a, py + ph); gc:setPen("thin", "smooth"); gc:fillRect(a - 2, b - 2, 5, 5)
  end
  for _, q in ipairs(g.series) do
    col(gc, q.col)
    local p = {}
    for i = 1, #q.pts, 2 do p[i] = X(q.pts[i]); p[i + 1] = Y(q.pts[i + 1]) end
    if q.relleno then local r = { p[1], Y(0) }; for i = 1, #p do r[#r + 1] = p[i] end; r[#r + 1] = p[#p - 1]; r[#r + 1] = Y(0); T.col(gc, 172, 194, 248); gc:fillPolygon(r); col(gc, q.col) end
    if #p >= 4 and not q.solo then gc:setPen(q.raya and "thin" or "medium", q.raya and "dashed" or "smooth"); gc:drawPolyLine(p); gc:setPen("thin", "smooth") end
    if q.puntos then local r = q.grande and 3 or 2; for i = 1, #p, 2 do gc:fillRect(p[i] - r, p[i + 1] - r, 2 * r + 1, 2 * r + 1) end end
  end
  gc:setFont("sansserif", "r", 9)
  for _, q in ipairs(g.textos or {}) do if q[4] then col(gc, q[4]) else T.col(gc, 90, 90, 110) end; gc:drawString(q[3], min(X(q[1]), px + pw - gc:getStringWidth(q[3])), max(py, Y(q[2]) - 7), "top") end
  if cx then local a, b = X(cx), Y(cy); T.col(gc, 225, 100, 0); gc:drawLine(a, py, a, py + ph); gc:drawLine(px, b, px + pw, b) end
  gc:clipRect("reset")
  T.col(gc, 140, 140, 152); gc:drawRect(px, py, pw, ph)
  -- valores de las guias, arriba a la izquierda
  gc:setFont("sansserif", "r", 9)
  local ty = py + 2
  local function rotulo(t, r, v, a) T.col(gc, 255, 255, 255); gc:fillRect(px + 3, ty, gc:getStringWidth(t) + 4, 12); T.col(gc, r, v, a); gc:drawString(t, px + 5, ty, "top"); ty = ty + 12 end
  for _, q in ipairs(g.guias or {}) do if q[3] then rotulo(q[3], 200, 0, 0) end end
  if g.texto then rotulo(g.texto, 20, 20, 20) end
  -- leyenda o lectura
  local ly = y + h - 12
  gc:setFont("sansserif", "r", 9)
  if cx then
    local a = g.lee or { "x", "", "y", "" }
    T.col(gc, 225, 100, 0); gc:drawString(a[1] .. " = " .. N(cx, 4) .. " " .. a[2] .. "    " .. a[3] .. " = " .. N(cy, 4) .. " " .. a[4], x + 6, ly, "top")
  else
    local q = x + 6
    local function item(nom, c, raya) col(gc, c); gc:setPen("medium", raya and "dashed" or "smooth"); gc:drawLine(q, ly + 7, q + 14, ly + 7); gc:setPen("thin", "smooth"); T.col(gc, 20, 20, 20); gc:drawString(nom, q + 17, ly, "top"); q = q + 25 + gc:getStringWidth(nom) end
    for _, r in ipairs(g.series) do if r.nom then item(r.nom, r.col, r.raya) end end
    if g.banda then item(g.banda.nom, "verde") end
  end
end
return G
