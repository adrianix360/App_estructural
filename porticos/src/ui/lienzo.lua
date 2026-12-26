-- ui/lienzo.lua - Dibujo del modelo, las cargas y los resultados.
--   Z.cam = { s, ox, oy } escala y origen en pixeles    Z.v = opciones de vista    Z.caso = caso que se edita
--   Z.r = resultado visible (nil al modelar):
--     { que = "def"|"N"|"V"|"M"|"reac", c = caso o combinacion, f = factor de escala, fase }
--     { que = "li", li, cam, s }                         linea de influencia con la carga unitaria en s
--     { que = "tren", li, cam, p = I.peor(...), s, tr }  tren sobre la linea de influencia
--     { que = "env", env, campo = "N"|"V"|"M", tit }     envolvente
--   Z.figura(gc, m, x, y, w, h, op)  dibujo ajustado a un recuadro (memoria y vistas previas)
local E = require("ui.estado")
local T = require("ui.tema")
local U = require("ui.unidades")
local A = require("core.motor")
local I = require("core.influencia")
local C = require("core.cargas")
local Po = require("core.poly")
local Z = { v = { num = false, cargas = true, ejes = true, sec = false, val = true, ray = true }, r = nil, caso = 1, cam = { s = 20, ox = 60, oy = 160 } }
local floor, abs, max, min, sqrt, pi = math.floor, math.abs, math.max, math.min, math.sqrt, math.pi
local col = T.col
local function rd(v) return floor(v + 0.5) end
Z.x0, Z.y0, Z.w, Z.h = 0, 16, 300, 181

local cam = Z.cam
function Z.p(x, y) return rd(cam.ox + cam.s * x), rd(cam.oy - cam.s * y) end
function Z.inv(px, py) return (px - cam.ox) / cam.s, (cam.oy - py) / cam.s end
local P = Z.p

local function limites(m)
  local a, b, c, d = 1 / 0, -1 / 0, 1 / 0, -1 / 0
  local function ver(x, y) a, b, c, d = min(a, x), max(b, x), min(c, y), max(d, y) end
  for n = 1, #m.nudos do ver(m.nudos[n].x, m.nudos[n].y) end
  if #m.nudos < 2 then
    for i = 1, #m.ejes.x do ver(m.ejes.x[i], m.ejes.y[1] or 0) end
    for i = 1, #m.ejes.y do ver(m.ejes.x[1] or 0, m.ejes.y[i]) end
  end
  if a > b then a, b, c, d = 0, 10, 0, 6 end
  return a, b, c, d
end
Z.limites = limites
local function ajustar(c, m, x, y, w, h, iz, de, ar, ab)
  local x0, x1, y0, y1 = limites(m)
  local dx, dy = max(x1 - x0, 1e-3), max(y1 - y0, 1e-3)
  c.s = min((w - iz - de) / dx, (h - ar - ab) / dy, 400)
  c.ox = x + iz + ((w - iz - de) - c.s * dx) / 2 - c.s * x0
  c.oy = y + ar + ((h - ar - ab) + c.s * dy) / 2 + c.s * y0
end
function Z.encuadrar()
  local e = Z.v.ejes
  ajustar(Z.cam, E.m, Z.x0, Z.y0, Z.w, Z.h, e and 50 or 34, 36, e and 46 or 34, 30)
end
function Z.zoom(k)
  local cx, cy = Z.x0 + Z.w / 2, Z.y0 + Z.h / 2
  local s = max(0.5, min(2000, Z.cam.s * k))
  k = s / Z.cam.s
  Z.cam.s, Z.cam.ox, Z.cam.oy = s, cx + (Z.cam.ox - cx) * k, cy + (Z.cam.oy - cy) * k
end
function Z.mover(dx, dy) Z.cam.ox, Z.cam.oy = Z.cam.ox + dx, Z.cam.oy + dy end

-- ------------------------------------------------------------ primitivas
local function font(gc, s, e) gc:setFont("sansserif", e or "r", s or 7) end
local ocupado = {}
local function texto(gc, s, x, y, obliga)      -- no encima otras etiquetas
  local w, h = gc:getStringWidth(s), 9
  x, y = rd(x), rd(y)
  for _, d in ipairs({ { 0, 0 }, { 0, -9 }, { 0, 9 }, { -w - 6, 0 }, { 8, -9 }, { -w - 6, 9 } }) do
    local a, b, ok = x + d[1], y + d[2], true
    for i = 1, #ocupado do
      local o = ocupado[i]
      if a < o[1] + o[3] and a + w > o[1] and b < o[2] + h and b + h > o[2] then ok = false; break end
    end
    if ok then
      if #ocupado < 150 then ocupado[#ocupado + 1] = { a, b, w } end
      gc:drawString(s, a, b, "top")
      return true
    end
  end
  if obliga then gc:drawString(s, x, y, "top") end
end
local function punta(gc, x, y, dx, dy, l)       -- punta de flecha en (x, y) hacia (dx, dy) unitario
  l = l or 5
  gc:fillPolygon({ rd(x), rd(y), rd(x - l * dx - l / 2 * dy), rd(y - l * dy + l / 2 * dx), rd(x - l * dx + l / 2 * dy), rd(y - l * dy - l / 2 * dx), rd(x), rd(y) })
end
local function flecha(gc, x1, y1, x2, y2, l)
  gc:drawLine(rd(x1), rd(y1), rd(x2), rd(y2))
  local dx, dy = x2 - x1, y2 - y1
  local d = sqrt(dx * dx + dy * dy)
  if d > 3 then punta(gc, x2, y2, dx / d, dy / d, l) end
end
Z.flecha = flecha
local function giro_flecha(gc, x, y, r, antihorario)
  gc:drawArc(rd(x - r), rd(y - r), 2 * r, 2 * r, -60, 240)
  local a = (antihorario and 180 or -60) * pi / 180
  local px, py = x + r * math.cos(a), y - r * math.sin(a)
  if antihorario then punta(gc, px, py, 0, 1, 5) else punta(gc, px, py, -math.sin(pi / 3), -0.5, 5) end
end
Z.giro_flecha = giro_flecha
local function poli(gc, t) for i = 1, #t do t[i] = rd(t[i]) end; gc:drawPolyLine(t) end

-- apoyo t = {x, y, giro} girado ang grados; el simbolo cuelga hacia -y del apoyo
local function apoyo(gc, px, py, ap, ang)
  local a = ang * pi / 180
  local c, s = math.cos(a), math.sin(a)
  local function q(u, v) return rd(px + c * u - s * v), rd(py - s * u - c * v) end      -- (u, v) en ejes del apoyo, pixeles
  local function lin(u1, v1, u2, v2) local x1, y1 = q(u1, v1); local x2, y2 = q(u2, v2); gc:drawLine(x1, y1, x2, y2) end
  local function suelo(v, w) lin(-w, v, w, v); for i = -w + 1, w - 2, 4 do lin(i, v - 4, i + 3, v) end end
  col(gc, 0, 140, 50)
  local x, y, g = ap[1] == 1, ap[2] == 1, ap[3] == 1
  if x and y and g then suelo(0, 8)
  elseif g and (x or y) then                    -- guia: impide giro y un desplazamiento
    if y then lin(-7, 0, 7, 0); suelo(-6, 8); for _, u in ipairs({ -4, 4 }) do local a1, b1 = q(u, -3); gc:drawArc(a1 - 2, b1 - 2, 4, 4, 0, 360) end
    else lin(0, -8, 0, 8); lin(-5, -8, -5, 8); for v = -7, 5, 4 do lin(-8, v, -5, v + 3) end end
  elseif g then local a1, b1 = q(0, 0); gc:drawRect(a1 - 5, b1 - 5, 10, 10)
  elseif x or y then
    local gir = y and 0 or 1                    -- rodillo que solo impide x: se dibuja de lado
    local function r(u, v) if gir == 1 then return q(v, -u) end return q(u, v) end
    local x1, y1 = r(0, 0); local x2, y2 = r(-6, -9); local x3, y3 = r(6, -9)
    gc:drawPolyLine({ x1, y1, x2, y2, x3, y3, x1, y1 })
    local v = -9
    if not (x and y) then for _, u in ipairs({ -4, 0, 4 }) do local a1, b1 = r(u, -11); gc:drawArc(a1 - 2, b1 - 2, 4, 4, 0, 360) end; v = -13 end
    local a1, b1 = r(-8, v); local a2, b2 = r(8, v); gc:drawLine(a1, b1, a2, b2)
    for i = -7, 6, 4 do a1, b1 = r(i, v - 4); a2, b2 = r(i + 3, v); gc:drawLine(a1, b1, a2, b2) end
  end
end
local function resorte(gc, x1, y1, x2, y2)      -- zigzag entre dos puntos
  local dx, dy = x2 - x1, y2 - y1
  local L = sqrt(dx * dx + dy * dy)
  if L < 2 then return end
  dx, dy = dx / L, dy / L
  local t = { x1, y1, x1 + dx * L * 0.2, y1 + dy * L * 0.2 }
  for i = 1, 6 do
    local a, h = L * (0.2 + 0.6 * (i - 0.5) / 6), i % 2 == 0 and 3 or -3
    t[#t + 1] = x1 + dx * a - dy * h; t[#t + 1] = y1 + dy * a + dx * h
  end
  t[#t + 1] = x1 + dx * L * 0.8; t[#t + 1] = y1 + dy * L * 0.8; t[#t + 1] = x2; t[#t + 1] = y2
  poli(gc, t)
end

-- ------------------------------------------------------------ rejilla de ejes y cotas
local function rejilla(gc)
  local m = E.m
  local x0, x1, y0, y1 = limites(m)
  for i = 1, #m.ejes.x do x0, x1 = min(x0, m.ejes.x[i]), max(x1, m.ejes.x[i]) end
  for i = 1, #m.ejes.y do y0, y1 = min(y0, m.ejes.y[i]), max(y1, m.ejes.y[i]) end
  local _, yt = P(0, y1); local xl = P(x0, 0)
  yt, xl = max(Z.y0 + 32, yt - 18), max(Z.x0 + 30, xl - 14)
  local _, yb = P(0, y0); local xr = P(x1, 0)
  font(gc, 7)
  local ult, ulx
  for i = 1, #m.ejes.x do
    local px = P(m.ejes.x[i], 0)
    col(gc, 200, 204, 215); gc:setPen("thin", "dashed"); gc:drawLine(px, yt, px, max(yt, yb + 4)); gc:setPen("thin", "smooth")
    if (not ult or px - ult >= 14) and px > Z.x0 + 6 and px < Z.x0 + Z.w - 6 then
      col(gc, 140, 140, 152); gc:drawArc(px - 6, yt - 13, 12, 12, 0, 360)
      local s = i <= 26 and string.char(64 + i) or tostring(i)
      gc:drawString(s, px - floor(gc:getStringWidth(s) / 2), yt - 12, "top")
      if ult then
        local d = U.len(m.ejes.x[i] - ulx, 4)
        local w = gc:getStringWidth(d)
        if px - ult - 14 > w then gc:drawString(d, floor((px + ult - w) / 2), yt - 12, "top") end
      end
      ult, ulx = px, m.ejes.x[i]
    end
  end
  ult = nil
  for i = 1, #m.ejes.y do
    local _, py = P(0, m.ejes.y[i])
    col(gc, 200, 204, 215); gc:setPen("thin", "dashed"); gc:drawLine(xl, py, max(xl, xr + 4), py); gc:setPen("thin", "smooth")
    if (not ult or ult - py >= 14) and py > Z.y0 + 6 and py < Z.y0 + Z.h - 6 then
      col(gc, 140, 140, 152); gc:drawArc(xl - 13, py - 6, 12, 12, 0, 360)
      local s = tostring(i)
      gc:drawString(s, xl - 7 - floor(gc:getStringWidth(s) / 2), py - 5, "top")
      if ult and ult - py >= 24 then
        local d = U.len(m.ejes.y[i] - ulx, 4)
        gc:drawString(d, max(Z.x0 + 1, xl - 7 - floor(gc:getStringWidth(d) / 2)), floor((py + ult) / 2) - 5, "top")
      end
      ult, ulx = py, m.ejes.y[i]
    end
  end
end

-- ------------------------------------------------------------ cargas
local MOR, CEL = { 140, 50, 190 }, { 0, 90, 200 }
local function val(c, v) return U.num(U.de_interna(c, v), 4) end

local function cargas(gc, m, caso)
  local mw, mp = 1e-9, 1e-9
  for q = 1, #m.cb do
    local w = m.cb[q]
    if w.c == caso then
      if w.t == "w" then mw = max(mw, abs(w.w1), abs(w.w2 or w.w1))
      elseif w.t == "f" then
        local a, z = w.a or 0, w.z or 1
        local f = C.funcion(w, z - a)
        for i = 0, 8 do mw = max(mw, abs(f((z - a) * i / 8))) end
      elseif w.t == "P" then mp = max(mp, abs(w.p)) end
    end
  end
  for q = 1, #m.cn do local w = m.cn[q]; if w.c == caso then mp = max(mp, sqrt(w.f[1] ^ 2 + w.f[2] ^ 2)) end end
  local apil = {}
  for q = 1, #m.cb do
    local w = m.cb[q]
    if w.c == caso then
      local b = m.barras[w.b]
      local a, z = m.nudos[b.i], m.nudos[b.j]
      local L = sqrt((z.x - a.x) ^ 2 + (z.y - a.y) ^ 2)
      local c, s = (z.x - a.x) / L, (z.y - a.y) / L
      if w.t == "w" or w.t == "f" then
        local ux, uy = C.direccion(w, c, s)
        local gx, gy = ux * c - uy * s, ux * s + uy * c          -- direccion global de la carga positiva
        local x0, x1 = w.a or 0, min(w.z or L, L)
        local f = w.t == "f" and C.funcion(w, x1 - x0) or function(t) return w.w1 + ((w.w2 or w.w1) - w.w1) * t / (x1 - x0) end
        col(gc, CEL[1], CEL[2], CEL[3])
        local lp = (x1 - x0) * cam.s
        local n = max(2, min(24, floor(lp / 9)))
        local base = {}
        local off = apil[w.b] or 0
        local paral = abs(-gx * s + gy * c) < 0.05                -- carga a lo largo de la barra
        for i = 0, n do
          local t = (x1 - x0) * i / n
          local v = f(t)
          local px, py = cam.ox + cam.s * (a.x + c * (x0 + t)), cam.oy - cam.s * (a.y + s * (x0 + t))
          local h = v / mw * 18
          if paral then
            local sg = v >= 0 and 1 or -1
            px, py = px + 5 * s, py + 5 * c
            if i % 2 == 1 and abs(h) > 1 then flecha(gc, px - 4 * sg * gx, py + 4 * sg * gy, px + 5 * sg * gx, py - 5 * sg * gy, 4) end
            base[#base + 1] = px; base[#base + 1] = py
          else
            local sg = v >= 0 and 1 or -1
            local ex, ey = px - sg * off * gx, py + sg * off * gy
            local tx, ty = ex - h * gx, ey + h * gy
            base[#base + 1] = tx; base[#base + 1] = ty
            if abs(h) > 6 and (n < 14 or i % 2 == 0) then flecha(gc, tx, ty, ex, ey, 4) elseif abs(h) > 1 and (i == 0 or i == n) then gc:drawLine(rd(tx), rd(ty), rd(ex), rd(ey)) end
          end
        end
        poli(gc, base)
        apil[w.b] = off + (paral and 0 or 20)
        font(gc, 7)
        local v1, v2 = f(0), f(x1 - x0)
        if w.t == "f" then
          local mj, tj = 0, 0
          for i = 0, 16 do local t = (x1 - x0) * i / 16; if abs(f(t)) > abs(mj) + 1e-9 then mj, tj = f(t), i / 16 end end
          local k = rd(tj * n)
          texto(gc, val("dist", mj), base[2 * k + 1] + 3, base[2 * k + 2] - 9)
        elseif abs(v1 - v2) < 1e-9 then local k = floor(n / 2); texto(gc, val("dist", v1), base[2 * k + 1] - 6, base[2 * k + 2] - (gy > 0.5 and -1 or 10))
        else
          if v1 ~= 0 then texto(gc, val("dist", v1), base[1] - 8, base[2] - 10) end
          if v2 ~= 0 then texto(gc, val("dist", v2), base[2 * n + 1] + 2, base[2 * n + 2] - 10) end
        end
      elseif w.t == "P" then
        local ux, uy = C.direccion(w, c, s)
        local gx, gy = ux * c - uy * s, ux * s + uy * c
        local px, py = P(a.x + c * w.a, a.y + s * w.a)
        local h = (w.p >= 0 and 1 or -1) * (14 + 14 * abs(w.p) / mp)
        col(gc, MOR[1], MOR[2], MOR[3]); flecha(gc, px - h * gx, py + h * gy, px, py)
        font(gc, 7); texto(gc, val("fuerza", abs(w.p)), px - h * gx + 3, py + h * gy - 7)
      elseif w.t == "M" then
        local px, py = P(a.x + c * w.a, a.y + s * w.a)
        col(gc, MOR[1], MOR[2], MOR[3]); giro_flecha(gc, px, py, 8, w.m > 0)
        font(gc, 7); texto(gc, val("momento", abs(w.m)), px + 9, py - 14)
      else
        local px, py = P(a.x + c * L / 2, a.y + s * L / 2)
        col(gc, 200, 0, 0); font(gc, 7)
        local t = w.t == "T" and "T " .. val("temp", w.ts) .. "/" .. val("temp", w.ti) .. U.etiqueta("temp")
          or (w.dl ~= 0 and "ΔL " .. val("desp", w.dl or 0) .. U.etiqueta("desp") or "κ " .. U.num(w.kap or 0, 3))
        texto(gc, t, px - floor(gc:getStringWidth(t) / 2), py + 3)
      end
    end
  end
  for q = 1, #m.cn do
    local w = m.cn[q]
    if w.c == caso then
      local px, py = P(m.nudos[w.n].x, m.nudos[w.n].y)
      local f = sqrt(w.f[1] ^ 2 + w.f[2] ^ 2)
      col(gc, MOR[1], MOR[2], MOR[3]); font(gc, 7)
      if f > 0 then
        local h, gx, gy = 16 + 12 * f / mp, w.f[1] / f, w.f[2] / f
        flecha(gc, px - h * gx, py + h * gy, px - 2 * gx, py + 2 * gy)
        texto(gc, val("fuerza", f), px - h * gx + (gx > 0.5 and -4 or 3), py + h * gy - 9)
      end
      if w.f[3] ~= 0 then giro_flecha(gc, px, py, 10, w.f[3] > 0); texto(gc, val("momento", abs(w.f[3])), px + 11, py - 15) end
    end
  end
  for q = 1, #m.as do
    local w = m.as[q]
    if w.c == caso then
      local px, py = P(m.nudos[w.n].x, m.nudos[w.n].y)
      local t = ""
      if w.d[1] ~= 0 then t = "Δx " .. val("desp", w.d[1]) end
      if w.d[2] ~= 0 then t = t .. " Δy " .. val("desp", w.d[2]) end
      if w.d[3] ~= 0 then t = t .. " θ " .. val("giro", w.d[3]) end
      col(gc, 200, 0, 0); font(gc, 7); texto(gc, t, px + 8, py + 6)
    end
  end
end

-- ------------------------------------------------------------ modelo
local function estructura(gc, m, op)
  local sel = op.sel or { n = {}, b = {} }
  for k = 1, #m.barras do
    local b = m.barras[k]
    local a, z = m.nudos[b.i], m.nudos[b.j]
    local x1, y1 = P(a.x, a.y); local x2, y2 = P(z.x, z.y)
    if sel.b[k] then col(gc, 0, 105, 230); gc:setPen("thick", "smooth")
    elseif op.tenue then col(gc, 150, 155, 170); gc:setPen("thin", "smooth")
    else if b.biela then col(gc, 0, 110, 105) else col(gc, 20, 20, 32) end; gc:setPen(b.biela and "thin" or "medium", "smooth") end
    gc:drawLine(x1, y1, x2, y2)
    gc:setPen("thin", "smooth")
    local L = sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
    if L > 1 then
      local dx, dy = (x2 - x1) / L, (y2 - y1) / L
      gc:setPen("thick", "smooth")
      if (b.bi or 0) > 0 then gc:drawLine(x1, y1, rd(x1 + dx * b.bi * cam.s), rd(y1 - (-dy) * b.bi * cam.s)) end
      if (b.bj or 0) > 0 then gc:drawLine(rd(x2 - dx * b.bj * cam.s), rd(y2 - dy * b.bj * cam.s), x2, y2) end
      gc:setPen("thin", "smooth")
      for q, l in ipairs({ b.li or false, b.lj or false }) do
        if l and not op.tenue then
          local e = q == 1 and 1 or -1
          local px, py = (q == 1 and x1 or x2) + e * dx * 6, (q == 1 and y1 or y2) + e * dy * 6
          col(gc, 215, 30, 30)
          if l[3] then
            if l[3] == 0 then col(gc, 255, 255, 255); gc:fillArc(rd(px - 3), rd(py - 3), 6, 6, 0, 360); col(gc, 215, 30, 30); gc:drawArc(rd(px - 3), rd(py - 3), 6, 6, 0, 360)
            else gc:fillArc(rd(px - 2), rd(py - 2), 5, 5, 0, 360) end
          end
          if l[2] then gc:drawLine(rd(px - 4 * dy), rd(py + 4 * dx), rd(px + 4 * dy), rd(py - 4 * dx)); gc:drawLine(rd(px - 4 * dy + 2 * dx), rd(py + 4 * dx + 2 * dy), rd(px + 4 * dy + 2 * dx), rd(py - 4 * dx + 2 * dy)) end
          if l[1] then gc:drawRect(rd(px - 3), rd(py - 3), 6, 6) end
        end
      end
    end
  end
  gc:setPen("thin", "smooth")
  for q = 1, #m.res do
    local r = m.res[q]
    local a, z = m.nudos[r.i], m.nudos[r.j]
    local x1, y1 = P(a.x, a.y); local x2, y2 = P(z.x, z.y)
    col(gc, 0, 140, 50); resorte(gc, x1, y1, x2, y2)
  end
  for n = 1, #m.nudos do
    local o = m.nudos[n]
    local px, py = P(o.x, o.y)
    if o.kr then
      col(gc, 0, 140, 50)
      local a = (o.ka or 0) * pi / 180
      local c, s = math.cos(a), math.sin(a)
      -- cada resorte se dibuja del lado negativo de su eje
      for d = 1, 2 do
        if o.kr[d] > 0 then
          local ux, uy = -(d == 1 and c or -s), -(d == 1 and s or c)
          local ex, ey = px + 20 * ux, py - 20 * uy
          resorte(gc, px, py, ex, ey)
          gc:drawLine(rd(ex - 6 * uy), rd(ey - 6 * ux), rd(ex + 6 * uy), rd(ey + 6 * ux))
        end
      end
      if o.kr[3] > 0 then gc:drawArc(px - 7, py - 7, 14, 14, 0, 270); gc:drawArc(px - 4, py - 4, 8, 8, 0, 270) end
    end
    if o.ap then apoyo(gc, px, py, o.ap, o.ang or 0) end
    if sel.n[n] then col(gc, 0, 105, 230); gc:fillRect(px - 3, py - 3, 7, 7)
    elseif not op.sin_nudos then col(gc, 20, 20, 32); gc:fillRect(px - 1, py - 1, 3, 3) end
  end
end
local function numeros(gc, m, secs)
  font(gc, 7)
  for k = 1, #m.barras do
    local b = m.barras[k]
    local a, z = m.nudos[b.i], m.nudos[b.j]
    local px, py = P((a.x + z.x) / 2, (a.y + z.y) / 2)
    col(gc, 0, 80, 160)
    texto(gc, secs and m.secs[b.s].nom or "B" .. k, px + 3, py - 10)
  end
  if not secs then col(gc, 215, 30, 30); for n = 1, #m.nudos do local px, py = P(m.nudos[n].x, m.nudos[n].y); texto(gc, "N" .. n, px + 4, py - 11) end end
end

-- ------------------------------------------------------------ resultados
local AZ, RO = { 20, 70, 225 }, { 215, 30, 30 }
local RA, RR = { 172, 194, 248 }, { 244, 176, 176 }

-- puntos { x, valor } de un tramo; mas densos si el diagrama es curvo
local function puntos(s, que)
  local p, l = s[que], s.b - s.a
  local n = #p <= 2 and 1 or max(4, min(16, floor(l * cam.s / 6)))
  local t = {}
  for i = 0, n do t[i + 1] = { s.a + l * i / n, Po.eval(p, l * i / n) } end
  return t
end

-- dibuja una curva de valores sobre la barra k. sg = +1: positivos hacia +y'; -1: hacia -y' (momento, lado traccionado)
local function curva(gc, m, k, pts, esc, sg, ray, g)
  local b = m.barras[k]
  local a, z = m.nudos[b.i], m.nudos[b.j]
  local L = sqrt((z.x - a.x) ^ 2 + (z.y - a.y) ^ 2)
  local c, s = (z.x - a.x) / L, (z.y - a.y) / L
  local function q(x, v)
    local h = v * esc * sg
    return cam.ox + cam.s * (a.x + c * x) - s * h, cam.oy - cam.s * (a.y + s * x) - c * h
  end
  if ray then
    local x0, x1 = pts[1][1], pts[#pts][1]
    local n = max(1, floor((x1 - x0) * cam.s / 5))
    local i = 1
    for h = 0, n do
      local x = x0 + (x1 - x0) * h / n
      while i < #pts - 1 and pts[i + 1][1] < x do i = i + 1 end
      local u, w = pts[i], pts[i + 1] or pts[i]
      local v = w[1] > u[1] and u[2] + (w[2] - u[2]) * (x - u[1]) / (w[1] - u[1]) or u[2]
      if v ~= 0 then
        local cc = v * (g or 1) > 0 and RA or RR
        col(gc, cc[1], cc[2], cc[3])
        local px, py = q(x, 0); local ex, ey = q(x, v)
        gc:drawLine(rd(px), rd(py), rd(ex), rd(ey))
      end
    end
  end
  -- contorno, cambiando de color donde cambia el signo
  local inv = g == -1                          -- g: signo con que se muestra el valor
  local cur, sig = {}, nil
  local function color(p) local cc = (p >= 0) ~= inv and AZ or RO; col(gc, cc[1], cc[2], cc[3]) end
  local function fin() if #cur >= 4 then color(sig or 1); poli(gc, cur) end; cur = {} end
  local function pon(x, v) local px, py = q(x, v); cur[#cur + 1] = px; cur[#cur + 1] = py end
  pon(pts[1][1], 0)
  for i = 1, #pts do
    local v = pts[i][2]
    local g = v > 0 and 1 or v < 0 and -1 or nil
    if g and sig and g ~= sig then
      local u = pts[i - 1]
      local x = u[1] + (pts[i][1] - u[1]) * (0 - u[2]) / (v - u[2])
      pon(x, 0); fin(); sig = g; pon(x, 0)
    elseif g then sig = g end
    pon(pts[i][1], v)
  end
  pon(pts[#pts][1], 0); fin()
  return q
end

local function etiqueta(gc, q, x, v, txt, pos)
  local ex, ey = q(x, v)
  local px, py = q(x, 0)
  local w = gc:getStringWidth(txt)
  local dx, dy = ex - px, ey - py
  local d = sqrt(dx * dx + dy * dy)
  if d < 1 then dx, dy = 0, -1 else dx, dy = dx / d, dy / d end
  local cc = pos and AZ or RO
  col(gc, cc[1], cc[2], cc[3])
  texto(gc, txt, ex + dx * 3 - (dx < -0.3 and w or dx < 0.3 and w / 2 or 0), ey + dy * 4 - (dy < -0.3 and 9 or dy < 0.3 and 5 or 0))
end

local CANT = { N = "fuerza", V = "fuerza", M = "momento" }
Z.CANT = CANT
function Z.maximo(an, est, que)                -- mayor valor absoluto, y maximo y minimo mostrados con su barra
  local e = est["x" .. que]
  if e then return e end
  e = { a = 0, max = -1 / 0, min = 1 / 0 }
  for k = 1, #an.barras do
    local x = A.extremos(A.barra(an, est, k), que)
    local g = que ~= "N" and A.signo(an, k) or 1
    local mx, mn = g > 0 and x[1] or -x[3], g > 0 and x[3] or -x[1]
    if mx > e.max + 1e-9 then e.max, e.bmax = mx, k end
    if mn < e.min - 1e-9 then e.min, e.bmin = mn, k end
  end
  e.a = max(abs(e.max), abs(e.min))
  est["x" .. que] = e
  return e
end

local function diagrama(gc, m, an, est, que, f, op)
  local mx = Z.maximo(an, est, que).a
  if mx <= 0 then return end
  local esc, sg = 26 * f / mx, que == "M" and -1 or 1
  font(gc, 7)
  local etq = {}
  for k = 1, #an.barras do
    if not op.sel or op.sel[k] then
      local r = A.barra(an, est, k)
      local b = an.barras[k]
      local g = que ~= "N" and A.signo(an, k) or 1
      if que == "N" and b.biela and #r.pz == 0 then             -- bielas: color y valor, sin diagrama
        local v = A.valor(r, "N", 0)
        local a, z = m.nudos[b.i], m.nudos[b.j]
        local x1, y1 = P(a.x, a.y); local x2, y2 = P(z.x, z.y)
        local cc = v > 0 and AZ or v < 0 and RO or { 140, 140, 152 }
        col(gc, cc[1], cc[2], cc[3])
        gc:setPen(v == 0 and "thin" or "thick", "smooth"); gc:drawLine(x1, y1, x2, y2); gc:setPen("thin", "smooth")
        if op.val then local t = val("fuerza", v); texto(gc, t, (x1 + x2 - gc:getStringWidth(t)) / 2, (y1 + y2) / 2 - 10) end
      else
        local pts = {}
        for i = 1, #r.tr do local p = puntos(r.tr[i], que); for j = 1, #p do pts[#pts + 1] = p[j] end end
        local q = curva(gc, m, k, pts, esc, sg, op.ray, g)
        if op.val then
          local x = A.extremos(r, que)
          local L0, L1 = b.bi, b.bi + b.Lf
          local lis = { { x[2], x[1] }, { x[4], x[3] }, { L0, A.valor(r, que, L0) }, { L1, A.valor(r, que, L1, true) } }
          for _, t in ipairs(lis) do if abs(t[2]) > 0.004 * mx then etq[#etq + 1] = { q, t[1], t[2], abs(t[2]), g } end end
        end
      end
    end
  end
  table.sort(etq, function(a, b) return a[4] > b[4] end)         -- primero los mayores
  local ya = {}
  for i = 1, min(#etq, 60) do
    local t = etq[i]
    local s = val(CANT[que], t[3] * t[5])
    local ex, ey = t[1](t[2], t[3])
    local dup = false
    for _, y in ipairs(ya) do if y[3] == s and abs(y[1] - ex) + abs(y[2] - ey) < 14 then dup = true end end
    if not dup then ya[#ya + 1] = { ex, ey, s }; etiqueta(gc, t[1], t[2], t[3], s, t[3] * t[5] > 0) end
  end
end

local function deformada(gc, m, an, est, f, op)
  local e = est.def
  if not e then
    e = { max = 0 }
    for k = 1, #an.barras do
      local r, b, t = A.barra(an, est, k), an.barras[k], {}
      for i = 1, #r.tr do
        local s = r.tr[i]
        local n = max(1, min(10, floor(12 * (s.b - s.a) / b.Lf + 0.5)))
        for j = (i == 1 and 0 or 1), n do
          local x = (s.b - s.a) * j / n
          local u, v = Po.eval(s.u, x), Po.eval(s.v, x)
          local d = { s.a + x, u * b.c - v * b.s, u * b.s + v * b.c }
          d[4] = sqrt(d[2] ^ 2 + d[3] ^ 2)
          if d[4] > e.max then e.max, e.b, e.x = d[4], k, d[1] end
          t[#t + 1] = d
        end
      end
      e[k] = t
    end
    est.def = e
  end
  if e.max < 1e-15 then return end
  local esc = 24 * f / e.max
  gc:setPen("medium", "smooth"); col(gc, 205, 0, 165)
  for k = 1, #an.barras do
    local b, t = an.barras[k], {}
    local a, z = m.nudos[b.i], m.nudos[b.j]
    local function nudo(o, n) local u = A.desp(an, est, n); t[#t + 1] = cam.ox + cam.s * o.x + esc * u[1]; t[#t + 1] = cam.oy - cam.s * o.y - esc * u[2] end
    if b.bi > 0 then nudo(a, b.i) end
    for i = 1, #e[k] do
      local d = e[k][i]
      t[#t + 1] = cam.ox + cam.s * (a.x + b.c * d[1]) + esc * d[2]
      t[#t + 1] = cam.oy - cam.s * (a.y + b.s * d[1]) - esc * d[3]
    end
    if b.bj > 0 then nudo(z, b.j) end
    poli(gc, t)
  end
  gc:setPen("thin", "smooth")
  if op.val and e.b then
    local b = an.barras[e.b]
    local a = m.nudos[b.i]
    local px, py = P(a.x + b.c * e.x, a.y + b.s * e.x)
    font(gc, 7); texto(gc, "máx " .. U.txt("desp", e.max), px + 6, py + 10, true)
  end
end

local function reacciones(gc, m, an, est)
  font(gc, 7)
  local function una(n, x, y, mo, cc, sin)
    local px, py = P(m.nudos[n].x, m.nudos[n].y)
    col(gc, cc[1], cc[2], cc[3])
    if x ~= 0 then local s = x > 0 and 1 or -1; flecha(gc, px - s * 30, py, px - s * 10, py); local t = val("fuerza", abs(x)); texto(gc, t, px - s * 30 - (s > 0 and gc:getStringWidth(t) - 8 or 8), py - 10, true) end
    if y ~= 0 then local s = y > 0 and 1 or -1; flecha(gc, px, py + 16 + s * 10, px, py + 16 - s * 7); texto(gc, val("fuerza", abs(y)), px + 4, py + 15, true) end
    if mo ~= 0 then giro_flecha(gc, px, py, 9, mo > 0); texto(gc, val("momento", abs(mo)), px + 11, py - 14, true) end
  end
  for n, r in pairs(A.reacciones(an, est)) do una(n, r[1], r[2], r[3], { 0, 140, 50 }) end
  for _, r in ipairs(A.resortes(an, est)) do
    if r.n then una(r.n, r[1], r[2], r[3], { 225, 100, 0 })
    else
      local a, b = m.nudos[r.i], m.nudos[r.j]
      local px, py = P((a.x + b.x) / 2, (a.y + b.y) / 2)
      col(gc, 225, 100, 0); texto(gc, val("fuerza", r[1]), px, py - 10)
    end
  end
end

-- punto del modelo a la distancia s del recorrido
function Z.en_camino(an, rec, s)
  for i = 1, #rec do
    local t = rec[i]
    if s <= t.s1 + 1e-9 or i == #rec then
      local b = an.barras[t.b]
      local a, x = an.m.nudos[b.i], s - t.s0
      return a.x + b.c * x, a.y + b.s * x, t.b, x
    end
  end
end

local function linea_inf(gc, m, an, r)
  local li, rec = r.li, r.cam
  local mx = max(li.max, -li.min)
  if mx <= 0 then return end
  local esc = 30 * (r.f or 1) / mx
  gc:setPen("medium", "smooth"); col(gc, 225, 120, 0)
  for i = 1, #rec do local b = an.barras[rec[i].b]; local x1, y1 = P(m.nudos[b.i].x, m.nudos[b.i].y); local x2, y2 = P(m.nudos[b.j].x, m.nudos[b.j].y); gc:drawLine(x1, y1 + 2, x2, y2 + 2) end
  gc:setPen("thin", "smooth")
  local por, s0 = {}, {}
  for i = 1, #rec do s0[rec[i].b] = rec[i].s0; por[rec[i].b] = {} end
  for i = 1, #li.tr do
    local t = li.tr[i]
    local n = max(3, min(16, floor((t.b - t.a) * cam.s / 6)))
    for j = 0, n do local x = (t.b - t.a) * j / n; local p = por[t.k]; p[#p + 1] = { t.a - s0[t.k] + x, Po.eval(t.p, x) } end
  end
  local qs = {}
  for i = 1, #rec do qs[i] = curva(gc, m, rec[i].b, por[rec[i].b], esc, 1, true) end
  font(gc, 7)
  for _, e in ipairs({ { li.smax, li.max }, { li.smin, li.min } }) do
    if abs(e[2]) > 1e-9 then
      local _, _, b, x = Z.en_camino(an, rec, e[1])
      for i = 1, #rec do if rec[i].b == b then etiqueta(gc, qs[i], x, e[2], U.num(r.fe * e[2], 4), e[2] > 0) end end
    end
  end
  local ef = li.ef
  if ef.t ~= "R" then local b = an.barras[ef.b]; local a = m.nudos[b.i]; local px, py = P(a.x + b.c * ef.x, a.y + b.s * ef.x); col(gc, 215, 30, 30); gc:fillRect(px - 2, py - 5, 4, 10) end
  col(gc, 140, 50, 190)
  if r.que == "li" then
    local x, y = Z.en_camino(an, rec, r.s)
    local px, py = P(x, y)
    flecha(gc, px, py - 44, px, py - 3); gc:drawString("P = 1", px + 3, py - 46, "top")
  else
    local det = {}
    I.suma(li, r.p.veh, r.p.d, r.s, r.p.sen, nil, det)
    local pm = 0
    for i = 1, #det do pm = max(pm, det[i][1]) end
    for i = 1, #det do
      local d = det[i]
      if d[2] >= -1e-6 and d[2] <= li.L + 1e-6 then
        local x, y = Z.en_camino(an, rec, d[2])
        local px, py = P(x, y)
        flecha(gc, px, py - 28 - 18 * d[1] / pm, px, py - 3)
        texto(gc, val("fuerza", d[1]), px - 6, py - 38 - 18 * d[1] / pm)
      end
    end
  end
end

local function envolvente(gc, m, an, r)
  local env, que = r.env, r.campo
  local mx = max(env.max, -env.min)
  if mx <= 0 then return end
  local esc, sg = 28 * (r.f or 1) / mx, que == "M" and -1 or 1
  local etq = {}
  for k = 1, #an.barras do
    if env[k] then
      local g = que ~= "N" and A.signo(an, k) or 1
      for z = 2, 3 do
        local pts, b, x = {}, 0, 0
        for i = 1, #env[k] do local v = env[k][i][z]; pts[i] = { env[k][i][1], v }; if abs(v) > abs(b) then b, x = v, env[k][i][1] end end
        local q = curva(gc, m, k, pts, esc, sg, Z.v.ray, g)
        if abs(b) > 0.02 * mx then etq[#etq + 1] = { q, x, b, abs(b), g } end
      end
    end
  end
  table.sort(etq, function(a, b) return a[4] > b[4] end)
  font(gc, 7)
  if Z.v.val then for i = 1, min(#etq, 40) do local t = etq[i]; etiqueta(gc, t[1], t[2], t[3], val(CANT[que], t[3] * t[5]), t[3] * t[5] > 0) end end
end

function Z.pintar(gc)
  local m, r = E.m, Z.r
  ocupado = {}
  col(gc, 255, 255, 255); gc:fillRect(Z.x0, Z.y0, Z.w, Z.h)
  if Z.v.ejes then rejilla(gc) end
  local tenue = r and (r.que == "def")
  estructura(gc, m, { sel = not r and E.sel, tenue = tenue, sin_nudos = r and r.que ~= "def" })
  if not r then
    if Z.v.cargas then cargas(gc, m, Z.caso) end
    if Z.v.num then numeros(gc, m) elseif Z.v.sec then numeros(gc, m, true) end
    return
  end
  local an = E.an
  if not an then return end
  if Z.v.num then numeros(gc, m) end
  local f = r.f or 1
  if r.que == "li" or r.que == "tren" then linea_inf(gc, m, an, r)
  elseif r.que == "env" then envolvente(gc, m, an, r)
  else
    local est = E.est(r.c)
    if r.que == "def" then deformada(gc, m, an, est, f * (r.fase or 1), Z.v)
    elseif r.que == "reac" then reacciones(gc, m, an, est)
    else diagrama(gc, m, an, est, r.que, f, Z.v) end
  end
end

-- figura dentro de un recuadro. op = { cargas = caso, que, est, an, numeros, gdl = {n = {a, b, c}}, marg }
function Z.figura(gc, m, x, y, w, h, op)
  local c0, o0 = { s = cam.s, ox = cam.ox, oy = cam.oy }, ocupado
  ocupado = {}
  local g = op.marg or 30
  ajustar(cam, m, x, y, w, h, g, g, g - 6, g - 4)
  estructura(gc, m, { tenue = op.que == "def" })
  if op.cargas then cargas(gc, m, op.cargas) end
  if op.numeros then numeros(gc, m) end
  if op.que == "def" then deformada(gc, m, op.an, op.est, 0.8, { val = true })
  elseif op.que == "reac" then reacciones(gc, m, op.an, op.est)
  elseif op.que then diagrama(gc, m, op.an, op.est, op.que, 0.75, { val = true, ray = true }) end
  if op.gdl then
    font(gc, 7)
    for n, d in pairs(op.gdl) do
      local px, py = P(m.nudos[n].x, m.nudos[n].y)
      local a = m.nudos[n].ap and (m.nudos[n].ang or 0) * pi / 180 or 0
      local cx, sx = math.cos(a), math.sin(a)
      for q = 1, 3 do
        if d[q] <= op.libres then col(gc, 0, 105, 230) else col(gc, 215, 30, 30) end
        if q == 1 then flecha(gc, px, py, px + 15 * cx, py - 15 * sx, 4); texto(gc, tostring(d[1]), px + 16 * cx, py - 16 * sx - 8)
        elseif q == 2 then flecha(gc, px, py, px - 15 * sx, py - 15 * cx, 4); texto(gc, tostring(d[2]), px - 16 * sx + 3, py - 17 * cx - 6)
        else gc:drawArc(px - 6, py - 6, 12, 12, 0, 250); texto(gc, tostring(d[3]), px - 12, py + 4) end
      end
    end
  end
  cam.s, cam.ox, cam.oy = c0.s, c0.ox, c0.oy
  ocupado = o0
end
return Z
