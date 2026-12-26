-- ui/grafico.lua - Graficos: curvas con ejes, dibujos a escala de las obras y barras por mes.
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
  local s = g.series and g.series[g.principal or 1]
  if not s or #s.pts < 4 or not g.cur then return nil end
  local i, r = leer(s, g.cur)
  local x1, y1, x2, y2 = s.pts[2 * i - 1], s.pts[2 * i], s.pts[2 * i + 1], s.pts[2 * i + 2]
  if log then return 10 ^ (log10(x1) + (log10(x2) - log10(x1)) * r), y1 + (y2 - y1) * r end
  return x1 + (x2 - x1) * r, y1 + (y2 - y1) * r
end
function G.mover(g, d)
  if g.barras then return end
  if g.dib then g.cen = max(0, min(1, (g.cen or 0.5) + d * 0.1 / (g.zm or 1) * 2)); return end
  g.cur = max(0, min(1, (g.cur or (d > 0 and -0.02 or 1.02)) + d * 0.02))
end
function G.zoom(g, d) g.zm = max(1, min(16, (g.zm or 1) * (d > 0 and 1.5 or 1 / 1.5))) end

-- ------------------------------------------------------------- dibujos a escala (perfiles, plantas y secciones)
-- g.dib = lista de { clase, ... } con coordenadas en metros:
--   { "agua"|"conc"|"terr"|"rell"|"umbral"|"zona1".."zona3", {x, y, ...} }   poligono relleno
--   { "lin", color, {x, y, ...}, raya }   { "txt", x, y, texto, color }   { "fle", x1, y1, x2, y2 }
--   { "ch", x1, x2, y, texto }  cota horizontal     { "cv", x, y1, y2, texto }  cota vertical
-- g.libre: escalas independientes en x e y. g.plano: sin ejes, a escala real. g.dato: renglon de resumen.
local REL = { agua = { 172, 194, 248 }, conc = { 185, 195, 215 }, terr = { 225, 205, 170 }, rell = { 222, 205, 170 }, umbral = { 225, 160, 90 },
  zona1 = { 222, 205, 170 }, zona2 = { 250, 215, 205 }, zona3 = { 172, 194, 248 } }
local LEY = { agua = "Agua", conc = "Concreto", rell = "Relleno", umbral = "Umbral" }
local function caja(g)
  local x0, x1, y0, y1 = 1 / 0, -1 / 0, 1 / 0, -1 / 0
  local function p(x, y) x0, x1, y0, y1 = min(x0, x), max(x1, x), min(y0, y), max(y1, y) end
  for _, d in ipairs(g.dib) do
    local q = REL[d[1]] and d[2] or d[1] == "lin" and d[3]
    if q then for i = 1, #q, 2 do p(q[i], q[i + 1]) end
    elseif d[1] == "ch" then p(d[2], d[4]); p(d[3], d[4]) elseif d[1] == "cv" then p(d[2], d[3]); p(d[2], d[4]) end
  end
  return x0, x1, y0, y1
end
local function dibujo(gc, g, x, y, w, h)
  gc:setFont("sansserif", "r", 9)
  local top = y + 2
  if g.dato then T.col(gc, 0, 80, 160); gc:drawString(g.dato, x + 6, top, "top"); top = top + 13 end
  -- leyenda
  local q, hay = x + 6, {}
  local function item(nom, f) if q + 20 + gc:getStringWidth(nom) < x + w then f(q); T.col(gc, 20, 20, 20); gc:drawString(nom, q + 16, top, "top"); q = q + 24 + gc:getStringWidth(nom) end end
  for _, d in ipairs(g.dib) do
    local nom = (g.ley or LEY)[d[1]] or d[1] == "lin" and d.nom
    if nom and not hay[nom] then
      hay[nom] = true
      item(nom, function(a)
        if d[1] == "lin" then col(gc, d[2]); gc:setPen("medium", d[4] and "dashed" or "smooth"); gc:drawLine(a, top + 7, a + 13, top + 7); gc:setPen("thin", "smooth")
        else local c = REL[d[1]]; T.col(gc, c[1], c[2], c[3]); gc:fillRect(a, top + 3, 12, 8) end end)
    end
  end
  if next(hay) then top = top + 14 end
  local x0, x1, y0, y1 = caja(g)
  local izq, der, aba, arr = g.plano and 40 or 34, g.der or 14, g.plano and 16 or 16, 12
  local px, py, pw, ph = x + izq, top + arr, w - izq - der, y + h - top - arr - aba
  if g.plano then pw = w - izq - (g.der or 62) end
  local dx, dy = max(x1 - x0, 1e-6), max(y1 - y0, 1e-6)
  local sx, sy, ex = pw / dx, ph / dy, 1
  if not g.libre then
    if sy > sx then ex = g.plano and 1 or max(1, floor(sy / sx)); sy = sx * ex else sx = sy end
  end
  local ox, oy = px + (pw - dx * sx) / 2, py + ph - (ph - dy * sy) / 2
  if (g.zm or 1) > 1.01 then
    local c = g.cen or 0.5
    ox = px + pw / 2 - (c * dx) * sx * g.zm; oy = py + ph / 2 + dy * sy * g.zm / 2
    sx, sy = sx * g.zm, sy * g.zm
  end
  local function lim(v) return max(-3000, min(3000, floor(v + 0.5))) end
  local function X(v) return lim(ox + (v - x0) * sx) end
  local function Y(v) return lim(oy - (v - y0) * sy) end
  local function pts(p) local r = {}; for i = 1, #p, 2 do r[i] = X(p[i]); r[i + 1] = Y(p[i + 1]) end return r end
  if not g.plano then
    gc:setFont("sansserif", "r", 7)
    local s = paso(ph / sy, 5)
    local va, vb = y0 + (oy - py - ph) / sy, y0 + (oy - py) / sy
    for k = math.ceil(va / s - 1e-6), floor(vb / s + 1e-6) do
      local b, t = Y(k * s), N(g.inv and -k * s or k * s, 4)
      T.col(gc, 234, 234, 238); gc:drawLine(px, b, px + pw, b); T.col(gc, 60, 60, 80); gc:drawString(t, px - 3 - gc:getStringWidth(t), b - 5, "top")
    end
    s = paso(pw / sx, 6)
    local ha, hb = x0 + (px - ox) / sx, x0 + (px + pw - ox) / sx
    for k = math.ceil(ha / s - 1e-6), floor(hb / s + 1e-6) do
      local a, t = X(k * s), N(k * s, 4)
      T.col(gc, 140, 140, 152); gc:drawLine(a, py + ph, a, py + ph + 2); T.col(gc, 60, 60, 80); gc:drawString(t, a - floor(gc:getStringWidth(t) / 2), py + ph + 3, "top")
    end
    gc:drawString((g.ejes or "m") .. (ex > 1 and "   escala vertical ×" .. ex or ""), x + 6, py - 11, "top")
  end
  gc:clipRect("set", x + (g.plano and 0 or izq), py - 1, w - (g.plano and 0 or izq), ph + (g.plano and aba or 2))
  gc:setFont("sansserif", "r", 9)
  for _, d in ipairs(g.dib) do
    local k = d[1]
    if REL[k] then
      local p, c = pts(d[2]), REL[k]
      T.col(gc, c[1], c[2], c[3]); gc:fillPolygon(p)
      if k ~= "agua" and not d.liso then p[#p + 1] = p[1]; p[#p + 1] = p[2]; T.col(gc, 120, 120, 132); gc:drawPolyLine(p) end
    elseif k == "lin" then
      col(gc, d[2]); gc:setPen(d[4] and "thin" or "medium", d[4] and "dashed" or "smooth"); gc:drawPolyLine(pts(d[3])); gc:setPen("thin", "smooth")
    end
  end
  for _, d in ipairs(g.dib) do
    local k = d[1]
    T.col(gc, 55, 55, 68)
    if k == "ch" then
      local a, b, c = X(d[2]), X(d[3]), Y(d[4])
      gc:drawLine(a, c, b, c); gc:drawLine(a, c - 3, a, c + 3); gc:drawLine(b, c - 3, b, c + 3)
      local tw = gc:getStringWidth(d[5]); gc:drawString(d[5], max(x + 2, min(x + w - tw - 2, floor((a + b - tw) / 2))), c + 14 > py + ph + (g.plano and aba or 0) and c - 14 or c + 1, "top")   -- sin sitio debajo, encima
    elseif k == "cv" then
      local a, b, c = X(d[2]), Y(d[3]), Y(d[4])
      gc:drawLine(a, b, a, c); gc:drawLine(a - 3, b, a + 3, b); gc:drawLine(a - 3, c, a + 3, c)
      gc:drawString(d[5], min(a + 5, x + w - 2 - gc:getStringWidth(d[5])), floor((b + c) / 2) - 7, "top")
    elseif k == "txt" then
      if d[5] then col(gc, d[5]) end
      local tw = gc:getStringWidth(d[4]); gc:drawString(d[4], max(x + 2, min(x + w - 2 - tw, X(d[2]) - floor(tw / 2))), Y(d[3]) - 7, "top")
    elseif k == "fle" then
      local a, b, c, e = X(d[2]), Y(d[3]), X(d[4]), Y(d[5])
      local l = math.sqrt((c - a) ^ 2 + (e - b) ^ 2)
      if l > 4 then
        local ux, uy = (c - a) / l, (e - b) / l
        col(gc, "azul"); gc:drawLine(a, b, c, e)
        gc:fillPolygon({ c, e, floor(c - 7 * ux + 3 * uy), floor(e - 7 * uy - 3 * ux), floor(c - 7 * ux - 3 * uy), floor(e - 7 * uy + 3 * ux) })
      end
    end
  end
  gc:clipRect("reset")
  if not g.plano then T.col(gc, 140, 140, 152); gc:drawLine(px, py, px, py + ph); gc:drawLine(px, py + ph, px + pw, py + ph) end
end

-- ------------------------------------------------------------- barras por mes
-- g.barras = { nom = {..}, ser = { { nom, r, g, b, valores } .. }, log, tit, marca }
local function barras(gc, g, x, y, w, h)
  local b = g.barras
  gc:setFont("sansserif", "r", 9)
  if g.dato then T.col(gc, 0, 80, 160); gc:drawString(g.dato, x + 6, y + 2, "top") end
  local px, py, pw, ph = x + 38, y + 32, w - 48, h - 32 - 16
  local lo, hi = 1 / 0, 0
  for _, s in ipairs(b.ser) do for _, v in ipairs(s[5]) do hi = max(hi, v); if v > 0 then lo = min(lo, v) end end end
  if hi <= 0 then hi = 1; lo = 0.1 end
  local lg = b.log and hi / lo > 20
  local a0, a1
  if lg then a0, a1 = floor(log10(lo) - 1e-9), math.ceil(log10(hi) + 1e-9) else a0, a1 = 0, hi * 1.08 end
  a1 = a0 + (a1 - a0) / (g.zm or 1)
  local function Y(v) if lg then if v <= 0 then return py + ph end; v = log10(v) end; return max(py, min(py + ph, floor(py + ph - (v - a0) / (a1 - a0) * ph + 0.5))) end
  gc:setFont("sansserif", "r", 7)
  if lg then for k = a0, floor(a1) do local q, t = Y(10 ^ k), N(10 ^ k); T.col(gc, 234, 234, 238); gc:drawLine(px, q, px + pw, q); T.col(gc, 60, 60, 80); gc:drawString(t, px - 3 - gc:getStringWidth(t), q - 5, "top") end
  else local s = paso(a1, 5); for k = 0, floor(a1 / s) do local q, t = Y(k * s), N(k * s, 4); T.col(gc, 234, 234, 238); gc:drawLine(px, q, px + pw, q); T.col(gc, 60, 60, 80); gc:drawString(t, px - 3 - gc:getStringWidth(t), q - 5, "top") end end
  local n, m = #b.nom, #b.ser
  local an = pw / n
  local bw = max(2, floor((an - 5) / m))
  for i = 1, n do
    for k, s in ipairs(b.ser) do
      local q = Y(s[5][i] or 0)
      if b.marca == i then T.col(gc, 0, 90, 190) else T.col(gc, s[2], s[3], s[4]) end
      if py + ph - q > 0 then gc:fillRect(floor(px + (i - 1) * an + 3 + (k - 1) * bw), q, bw - (m > 1 and 0 or 1), py + ph - q) end
    end
    T.col(gc, 60, 60, 80); local t = b.nom[i]; gc:drawString(t, floor(px + (i - 0.5) * an - gc:getStringWidth(t) / 2), py + ph + 2, "top")
  end
  T.col(gc, 140, 140, 152); gc:drawLine(px, py, px, py + ph); gc:drawLine(px, py + ph, px + pw, py + ph)
  gc:setFont("sansserif", "r", 9)
  T.col(gc, 60, 60, 80); gc:drawString(b.tit .. (lg and " (escala log.)" or ""), x + 6, y + 15, "top")
  local q = x + w - 4
  if m > 1 then for k = m, 1, -1 do local s = b.ser[k]; q = q - gc:getStringWidth(s[1]); T.col(gc, 20, 20, 20); gc:drawString(s[1], q, y + 15, "top"); q = q - 14; T.col(gc, s[2], s[3], s[4]); gc:fillRect(q, y + 18, 11, 8); q = q - 8 end end
end

function G.pintar(gc, g, x, y, w, h)
  T.col(gc, 255, 255, 255); gc:fillRect(x, y, w, h)
  if g.dib then return dibujo(gc, g, x, y, w, h) elseif g.barras then return barras(gc, g, x, y, w, h) end
  gc:setFont("sansserif", "r", 7)
  local izq = 38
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
  gc:drawString(g.y.tit or "", x + 2, y + 1, "top")
  local t = g.x.tit or ""; gc:drawString(t, px + max(0, floor((pw - gc:getStringWidth(t)) / 2)), py + ph + 11, "top")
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
