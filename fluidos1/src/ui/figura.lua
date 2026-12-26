-- ui/figura.lua - Dibuja a escala las figuras de core/fig.lua, con acercamiento y desplazamiento.
local T = require("ui.tema")
local V = {}
local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local REL = { agua = { 172, 200, 248 }, aceite = { 246, 214, 160 }, denso = { 190, 222, 190 }, merc = { 176, 178, 190 }, gas = { 236, 238, 244 }, solido = { 205, 208, 216 }, suelo = { 214, 196, 160 }, prisma = { 252, 208, 160 }, blanco = { 255, 255, 255 } }
local COL = { rojo = { 200, 0, 60 }, azul = { 0, 90, 200 }, negro = { 20, 20, 20 }, gris = { 90, 90, 110 }, naranja = { 225, 100, 0 }, verde = { 0, 140, 50 } }
local function col(gc, c) c = COL[c] or COL.negro; T.col(gc, c[1], c[2], c[3]) end
local function e(v) return max(-3000, min(3000, floor(v + 0.5))) end

local function punta(gc, x, y, ux, uy)
  gc:fillPolygon({ e(x), e(y), e(x - 7 * ux + 3 * uy), e(y - 7 * uy - 3 * ux), e(x - 7 * ux - 3 * uy), e(y - 7 * uy + 3 * ux) })
end

function V.zoom(g, d) g.zm = max(1, min(8, (g.zm or 1) * (d > 0 and 1.4 or 1 / 1.4))); if g.zm < 1.01 then g.zm, g.ox, g.oy = 1, 0, 0 end end
function V.mover(g, h, v) if (g.zm or 1) > 1 then g.ox = (g.ox or 0) - h * 24; g.oy = (g.oy or 0) - v * 24; return true end end

function V.pintar(gc, g, x0, y0, w, h, nota)
  local F = g.fig
  T.col(gc, 255, 255, 255); gc:fillRect(x0, y0, w, h)
  -- caja de las coordenadas reales
  local xa, xb, za, zb = 1e30, -1e30, 1e30, -1e30
  local function v(x, z) xa, xb, za, zb = min(xa, x), max(xb, x), min(za, z), max(zb, z) end
  for _, o in ipairs(F.ops) do
    if o.p then for i = 1, #o.p, 2 do v(o.p[i], o.p[i + 1]) end
    elseif o.k == "cota" then v(o.x1, o.z1); v(o.x2, o.z2) elseif o.x then v(o.x, o.z) end
  end
  if xb - xa < 1e-9 then xb = xa + 1 end
  if zb - za < 1e-9 then zb = za + 1 end
  gc:setFont("sansserif", "r", 9)
  local ml, mr, mt, mb = F.ml or 44, F.mr or 44, F.mt or 34, F.mb or 24
  local k = min((w - ml - mr) / (xb - xa), (h - mt - mb) / (zb - za))
  -- agranda los margenes laterales si las cotas, flechas o textos no caben
  for _ = 1, 3 do
    local iz, de = 0, 0
    local c0, m0 = ml + (w - ml - mr) / 2, (xa + xb) / 2
    local function cabe(x, s, an) local tw = gc:getStringWidth(s); x = an == "i" and x or an == "d" and x - tw or x - tw / 2; iz = max(iz, 3 - x); de = max(de, x + tw + 3 - w) end
    for _, o in ipairs(F.ops) do
      if o.k == "cota" and o.t and abs(o.z2 - o.z1) > abs(o.x2 - o.x1) then
        local s = (o.z2 < o.z1 and 1 or -1) * o.o
        cabe(c0 + ((o.x1 + o.x2) / 2 - m0) * k + s + (s > 0 and 4 or -4), o.t, s > 0 and "i" or "d")
      elseif o.k == "fl" and o.t and abs(math.cos(math.rad(o.a))) > 0.5 then
        local s = (o.l and -1 or 1) * math.cos(math.rad(o.a))
        cabe(c0 + (o.x - m0) * k + s * ((o.n or 32) + 5), o.t, s > 0 and "i" or "d")
      elseif o.k == "txt" and o.s then cabe(c0 + (o.x - m0) * k + o.dx, o.s, o.an) end
    end
    if iz <= 0 and de <= 0 then break end
    ml, mr = min(ml + iz, w * 0.36), min(mr + de, w * 0.36)
    k = min((w - ml - mr) / (xb - xa), (h - mt - mb) / (zb - za))
  end
  local zm = g.zm or 1
  local cx, cy = x0 + ml + (w - ml - mr) / 2, y0 + mt + (h - mt - mb) / 2
  local mx, mz = (xa + xb) / 2, (za + zb) / 2
  k = k * zm
  local ox, oy = g.ox or 0, g.oy or 0
  local function X(x) return e(cx + ox + (x - mx) * k) end
  local function Y(z) return e(cy + oy - (z - mz) * k) end
  gc:clipRect("set", x0, y0, w, h)
  local puestos = {}
  gc:setFont("sansserif", "r", 9)
  -- escribe sin salirse ni encimarse con otros textos
  local function texto(s, x, y, c, an)
    if not s or s == "" then return end
    local tw = gc:getStringWidth(s)
    x = an == "i" and x or an == "d" and x - tw or x - tw / 2
    if zm == 1 then x = max(x0 + 2, min(x0 + w - tw - 2, x)); y = max(y0 + (F.tit and 15 or 1), min(y0 + h - 13, y)) end
    local by = y
    for i = 0, 10 do
      local yy = by + (i % 2 == 1 and 1 or -1) * math.ceil(i / 2) * 6
      local ok = zm > 1 or (yy >= y0 + 14 and yy <= y0 + h - 12)
      if ok then for _, r in ipairs(puestos) do if x < r[1] + r[3] + 2 and x + tw + 2 > r[1] and yy < r[2] + 11 and yy + 11 > r[2] then ok = false; break end end end
      if ok then y = yy; break end
    end
    puestos[#puestos + 1] = { x, y, tw }
    return function()
      local a, b = e(x), e(y)
      do T.col(gc, 255, 255, 255); gc:drawString(s, a - 1, b, "top"); gc:drawString(s, a + 1, b, "top"); gc:drawString(s, a, b - 1, "top"); gc:drawString(s, a, b + 1, "top") end
      col(gc, c); gc:drawString(s, a, b, "top")
    end
  end
  local tarde = {}
  local function luego(f) if f then tarde[#tarde + 1] = f end end
  for _, o in ipairs(F.ops) do
    if o.k == "pol" or o.k == "lin" then
      local q = {}
      for i = 1, #o.p, 2 do q[i] = X(o.p[i]); q[i + 1] = Y(o.p[i + 1]) end
      if o.k == "pol" then
        local c = REL[o.e]
        if c and #q >= 6 then T.col(gc, c[1], c[2], c[3]); gc:fillPolygon(q) end
        q[#q + 1] = q[1]; q[#q + 1] = q[2]
        if o.b or o.e == "solido" or o.e == "prisma" then
          if o.e == "prisma" then col(gc, "naranja") else T.col(gc, 55, 55, 68) end
          gc:setPen("thin", "smooth"); gc:drawPolyLine(q)
        end
      else
        if o.e == "muro" then T.col(gc, 55, 55, 68); gc:setPen("thick", "smooth")
        elseif o.e == "raya" then T.col(gc, 90, 90, 110); gc:setPen("thin", "dashed")
        elseif o.e == "azul" then col(gc, "azul"); gc:setPen("thin", "smooth")
        elseif o.e == "naranja" then col(gc, "naranja"); gc:setPen("medium", "smooth")
        elseif o.e == "azulr" then col(gc, "azul"); gc:setPen("medium", "dashed")
        else T.col(gc, 55, 55, 68); gc:setPen("thin", "smooth") end
        gc:drawPolyLine(q); gc:setPen("thin", "smooth")
      end
    elseif o.k == "niv" then
      local x, y = X(o.x), Y(o.z)
      col(gc, "azul"); gc:fillPolygon({ x - 5, y - 8, x + 5, y - 8, x, y - 1 }); gc:drawLine(x - 4, y + 3, x + 4, y + 3); gc:drawLine(x - 2, y + 6, x + 2, y + 6)
    elseif o.k == "fl" then
      local a = math.rad(o.a); local ux, uy = math.cos(a), -math.sin(a)
      local n = o.n or 32
      local x, y = X(o.x), Y(o.z)
      local x1, y1, x2, y2 = x, y, x + n * ux, y + n * uy
      if o.l then x1, y1, x2, y2 = x - n * ux, y - n * uy, x, y end
      tarde[#tarde + 1] = function()
        col(gc, o.c); gc:setPen("medium", "smooth"); gc:drawLine(e(x1), e(y1), e(x2 - 5 * ux), e(y2 - 5 * uy)); gc:setPen("thin", "smooth"); punta(gc, x2, y2, ux, uy)
      end
      if o.t then
        local tx, ty = o.l and x1 or x2, o.l and y1 or y2
        local s = o.l and -1 or 1
        if abs(ux) > 0.5 then luego(texto(o.t, tx + s * ux * 5, ty - 6, o.c, s * ux > 0 and "i" or "d")) else luego(texto(o.t, tx + 5, ty + (s * uy > 0 and -4 or -7), o.c, "i")) end
      end
    elseif o.k == "cota" then
      local x1, y1, x2, y2 = X(o.x1), Y(o.z1), X(o.x2), Y(o.z2)
      local dx, dy = x2 - x1, y2 - y1
      local n = math.sqrt(dx * dx + dy * dy)
      if n > 1 then
        local nx, ny = dy / n, -dx / n            -- normal a la izquierda del sentido 1 a 2 (en pantalla)
        local ax, ay, bx, by = x1 + nx * o.o, y1 + ny * o.o, x2 + nx * o.o, y2 + ny * o.o
        T.col(gc, 120, 120, 132)
        gc:drawLine(e(ax), e(ay), e(bx), e(by))
        gc:drawLine(e(x1 + nx * o.o * 0.3), e(y1 + ny * o.o * 0.3), e(ax + nx * 3), e(ay + ny * 3)); gc:drawLine(e(x2 + nx * o.o * 0.3), e(y2 + ny * o.o * 0.3), e(bx + nx * 3), e(by + ny * 3))
        local s = o.o >= 0 and 1 or -1
        local mx2, my2 = (ax + bx) / 2, (ay + by) / 2
        if abs(nx) > 0.5 then luego(texto(o.t, mx2 + s * nx * 4, my2 - 6, "gris", s * nx > 0 and "i" or "d")) else luego(texto(o.t, mx2, my2 + (s * ny > 0 and 1 or -13), "gris", "c")) end
      end
    elseif o.k == "txt" then luego(texto(o.s, X(o.x) + o.dx, Y(o.z) - 6 + o.dy, o.c or "negro", o.an))
    elseif o.k == "pt" then
      local x, y = X(o.x), Y(o.z)
      tarde[#tarde + 1] = function()
        T.col(gc, 20, 20, 20); gc:fillArc(x - 3, y - 3, 7, 7, 0, 360)
        if o.h then T.col(gc, 255, 255, 255); gc:fillArc(x - 2, y - 2, 5, 5, 0, 360) end
      end
      if o.s then luego(texto(o.s, x + 6, y - 1, "negro", "i")) end
    elseif o.k == "giro" then
      local x, y = X(o.x), Y(o.z)
      col(gc, "azul"); gc:setPen("medium", "smooth"); gc:drawArc(x - 11, y - 5, 22, 10, 150, 240); gc:setPen("thin", "smooth"); punta(gc, x + 11, y - 3, 0.3, -0.95)
      luego(texto(o.t, x + 16, y - 8, "azul", "i"))
    end
  end
  for _, f in ipairs(tarde) do f() end
  -- barra de escala
  if not F.sinescala and F.uni then
    local r = 60 / k
    local b = 10 ^ floor(math.log(r) / math.log(10)); local q = r / b
    local s = (q >= 5 and 5 or q >= 2 and 2 or 1) * b
    local px = floor(s * k + 0.5)
    gc:setFont("sansserif", "r", 7); T.col(gc, 90, 90, 110)
    gc:drawLine(x0 + 5, y0 + h - 4, x0 + 5 + px, y0 + h - 4); gc:drawLine(x0 + 5, y0 + h - 7, x0 + 5, y0 + h - 4); gc:drawLine(x0 + 5 + px, y0 + h - 7, x0 + 5 + px, y0 + h - 4)
    gc:drawString(string.format("%.12g", s) .. " " .. F.uni, x0 + 9 + px, y0 + h - 12, "top")
  end
  local t = nota or F.tit
  if t then
    gc:setFont("sansserif", "b", 9)
    while gc:getStringWidth(t) > w - 6 and t:find("   ") do local i = 1; while t:find("   ", i, true) do i = t:find("   ", i, true) + 3 end; t = t:sub(1, i - 4) end
    T.col(gc, 255, 255, 255); gc:fillRect(x0, y0, w, 14)
    if nota then T.col(gc, 225, 100, 0) else T.col(gc, 0, 80, 160) end
    gc:drawString(t, x0 + 4, y0, "top")
  end
  gc:clipRect("reset")
end
return V
