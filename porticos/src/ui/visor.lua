-- ui/visor.lua - Panel a pantalla completa con pestanas: tablas, matrices, texto y graficas.
--   W.abrir{ titulo, pest = { { nom, bloques = fn -> lista } | { nom, graf = fn -> g } }, sel, pie, al_enter }
--   bloque = "texto" | { t = "titulo" } | { cab = {..}, filas = {{..}}, an = {anchos} } | { mat = M, f = {..}, c = {..}, nom }
--            | { fig = function(gc, x, y, w), h = alto }
--   pestana propia: { nom, pinta = function(gc, x, y, w, h), flecha = function(k), clic = function(x, y), pie }
--   g = { x0, dx, y = serie, ex = "t (s)", ey = "u (mm)", k = factor, marcas = {{x, y, txt}}, xy = {{x,y}..} }
local T = require("ui.tema")
local D = require("ui.dialogo")
local W = {}
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local cur
local SW, SH = 318, 212
function W.size(w, h) SW, SH = w, h end
function W.activo() return cur end
function W.cerrar() cur = nil end

function W.num(v)
  if type(v) ~= "number" then return tostring(v) end
  local a = abs(v)
  if a < 1e-12 then return "0" end
  if a >= 1e5 or a < 1e-3 then
    local s = string.format("%.2e", v)
    s = s:gsub("e%+0*", "e"):gsub("e%-0*", "e-")
    return s
  end
  local d = a >= 1000 and 1 or a >= 100 and 2 or a >= 10 and 3 or 4
  local s = string.format("%." .. d .. "f", v)
  if s:find("%.") then s = s:gsub("0+$", ""):gsub("%.$", "") end
  return s == "-0" and "0" or s
end

function W.abrir(o)
  o.sel, o.top, o.izq = o.sel or 1, 0, 0
  cur = o
  if platform and platform.window then platform.window:invalidate() end
  return o
end

-- lineas listas para dibujar: { txt, est, y } o { celdas, x = {..}, cab }
local function armar(p)
  if p.lin then return p.lin end
  local L, y = {}, 0
  local bl = p.bloques()
  for i = 1, #bl do
    local b = bl[i]
    if not b then
    elseif type(b) == "string" then
      for _, s in ipairs(D.ajustar(b, SW - 14)) do L[#L + 1] = { y = y, s = s }; y = y + 12 end
    elseif b.fig then L[#L + 1] = { y = y, fig = b.fig, h = b.h }; y = y + b.h + 4
    elseif b.t then y = y + 3; L[#L + 1] = { y = y, s = b.t, tit = true }; y = y + 15
    else
      local cab, filas = b.cab, b.filas
      if b.mat then
        cab, filas = { b.nom or "" }, {}
        for j = 1, #b.mat[1] do cab[j + 1] = b.c and b.c[j] or tostring(j) end
        for r = 1, #b.mat do
          local f = { b.f and b.f[r] or tostring(r) }
          for j = 1, #b.mat[r] do f[j + 1] = W.num(b.mat[r][j]) end
          filas[r] = f
        end
      end
      local an, x = {}, { 0 }
      for c = 1, #cab do
        local n = D.largo(cab[c])
        for r = 1, #filas do n = max(n, D.largo(tostring(filas[r][c] or ""))) end
        an[c] = b.an and b.an[c] or max(20, n * 6 + 8)
        x[c + 1] = x[c] + an[c]
      end
      L[#L + 1] = { y = y, celdas = cab, x = x, cab = true }; y = y + 13
      for r = 1, #filas do
        local f = {}
        for c = 1, #cab do local v = filas[r][c]; f[c] = type(v) == "number" and W.num(v) or tostring(v or "") end
        L[#L + 1] = { y = y, celdas = f, x = x, par = r % 2 == 0, mal = filas[r].mal }; y = y + 12
      end
      p.ancho = max(p.ancho or 0, x[#x])
      y = y + 4
    end
  end
  p.lin, p.alto = L, y
  return L
end

function W.refrescar() if cur then for _, p in ipairs(cur.pest) do p.lin, p.g = nil, nil end end end

local function grafica(gc, g, x, y, w, h)
  local s, n = g.y, #g.y
  local k = g.k or 1
  local lo, hi = 0, 0
  for i = 1, n do local v = s[i]; if v < lo then lo = v elseif v > hi then hi = v end end
  if hi - lo < 1e-15 then hi = lo + 1 end
  local xmax = g.xs and g.xs[n] or (n - 1) * g.dx
  local gx, gy, gw, gh = x + 4, y + 14, w - 8, h - 30
  T.col(gc, 255, 255, 255); gc:fillRect(gx, gy, gw, gh)
  T.col(gc, 234, 234, 238)
  for i = 1, 4 do local q = gx + floor(gw * i / 5); gc:drawLine(q, gy, q, gy + gh) end
  T.col(gc, 150, 155, 170); gc:drawRect(gx, gy, gw, gh)
  local function py(v) return floor(gy + gh - 4 - (v - lo) / (hi - lo) * (gh - 8)) end
  gc:drawLine(gx, py(0), gx + gw, py(0))
  T.col(gc, 20, 70, 225)
  local pts = {}
  if n > 2 * gw then                 -- mas puntos que pixeles: minimo y maximo por columna
    for c = 0, gw - 1 do
      local a, b = floor(c * n / gw) + 1, floor((c + 1) * n / gw)
      local mi, ma = 1 / 0, -1 / 0
      for i = a, max(a, b) do local v = s[i] or 0; if v < mi then mi = v end; if v > ma then ma = v end end
      pts[#pts + 1] = gx + c; pts[#pts + 1] = py(ma)
      if ma > mi then pts[#pts + 1] = gx + c; pts[#pts + 1] = py(mi) end
    end
  else
    for i = 1, n do
      pts[#pts + 1] = gx + floor((g.xs and g.xs[i] or (i - 1) * g.dx) / xmax * (gw - 1))
      pts[#pts + 1] = py(s[i])
    end
  end
  gc:drawPolyLine(pts)
  if g.marcas then
    for _, m in ipairs(g.marcas) do
      T.col(gc, 215, 30, 30)
      local a, b = gx + floor(m[1] / xmax * (gw - 1)), py(m[2])
      gc:fillRect(a - 2, b - 2, 5, 5)
      if m[3] then gc:setFont("sansserif", "r", 7); gc:drawString(m[3], min(a + 4, gx + gw - 18), max(b - 11, gy), "top") end
    end
  end
  if g.cur then
    local i = max(1, min(n, g.cur))
    local a = gx + floor((g.xs and g.xs[i] or (i - 1) * g.dx) / xmax * (gw - 1))
    T.col(gc, 225, 100, 0); gc:drawLine(a, gy, a, gy + gh)
  end
  gc:setFont("sansserif", "r", 9); T.col(gc, 20, 20, 20)
  gc:drawString(g.ey .. "   máx " .. W.num(hi * k) .. "   mín " .. W.num(lo * k), gx, y, "top")
  local i = g.cur and max(1, min(n, g.cur))
  local pie = i and (g.ex .. " = " .. W.num(g.xs and g.xs[i] or (i - 1) * g.dx) .. "   valor = " .. W.num(s[i] * k)) or (g.ex .. ": 0 a " .. W.num(xmax))
  gc:drawString(pie, gx, gy + gh + 2, "top")
end

function W.pintar(gc)
  local d = cur
  if not d then return end
  T.col(gc, 247, 247, 252); gc:fillRect(0, 0, SW, SH)
  T.col(gc, 0, 70, 140); gc:fillRect(0, 0, SW, 17)
  T.fijo(gc, 255, 255, 255); gc:setFont("sansserif", "b", 9); gc:drawString(d.titulo, 5, 2, "top")
  gc:setFont("sansserif", "r", 9); gc:drawString("X", SW - 13, 2, "top")
  -- pestanas: se desplazan para que la activa se vea
  local x, xs = 3, {}
  for i, p in ipairs(d.pest) do local w = gc:getStringWidth(p.nom) + 8; xs[i] = { x, w }; x = x + w + 2 end
  local a = xs[d.sel]
  local des = max(0, a[1] + a[2] - SW + 20)
  d.xs, d.des = xs, des
  for i, p in ipairs(d.pest) do
    local q = xs[i][1] - des
    if q + xs[i][2] > 0 and q < SW then
      if i == d.sel then T.col(gc, 0, 90, 190); gc:fillRect(q, 19, xs[i][2], 14); T.fijo(gc, 255, 255, 255)
      else T.col(gc, 226, 229, 236); gc:fillRect(q, 19, xs[i][2], 14); T.col(gc, 20, 20, 20) end
      gc:drawString(p.nom, q + 4, 19, "top")
    end
  end
  local y0, h = 36, SH - 36 - 15
  local p = d.pest[d.sel]
  if p.pinta then
    p.pinta(gc, 0, y0, SW, h)
  elseif p.graf then
    p.g = p.g or p.graf()
    grafica(gc, p.g, 0, y0, SW, h)
  else
    local L = armar(p)
    d.vis = h
    d.top = max(0, min(d.top, max(0, p.alto - h)))
    d.izq = max(0, min(d.izq, max(0, (p.ancho or 0) - SW + 14)))
    for i = 1, #L do
      local l = L[i]
      local y = y0 + l.y - d.top
      if l.fig then
        if y < y0 + h and y + l.h > y0 then
          gc:clipRect("set", 0, y0, SW, h)
          l.fig(gc, 4, y, SW - 12)
          gc:clipRect("reset")
        end
      elseif y >= y0 - 1 and y + 12 <= y0 + h + 2 then
        if l.celdas then
          local ox = 5 - d.izq
          if l.cab then T.col(gc, 190, 218, 255) elseif l.par then T.col(gc, 236, 238, 244) else T.col(gc, 255, 255, 255) end
          gc:fillRect(max(0, ox), y, min(SW, ox + l.x[#l.x]) - max(0, ox), 12)
          gc:setFont("sansserif", l.cab and "b" or "r", 9)
          if l.mal then T.col(gc, 200, 0, 0) else T.col(gc, 20, 20, 20) end
          for c = 1, #l.celdas do
            local q = ox + l.x[c] + 3
            if q < SW and q > -90 and l.celdas[c] ~= "" then gc:drawString(l.celdas[c], q, y - 1, "top") end
          end
        else
          gc:setFont("sansserif", l.tit and "b" or "r", l.tit and 10 or 9)
          if l.tit then T.col(gc, 0, 80, 160) else T.col(gc, 20, 20, 20) end
          gc:drawString(l.s, 5, y - 1, "top")
        end
      end
    end
    if p.alto > h then
      local bh = max(12, floor(h * h / p.alto))
      T.col(gc, 150, 155, 170); gc:fillRect(SW - 4, y0 + floor((h - bh) * d.top / (p.alto - h)), 3, bh)
    end
  end
  T.col(gc, 226, 229, 236); gc:fillRect(0, SH - 15, SW, 15)
  T.col(gc, 55, 55, 68); gc:setFont("sansserif", "r", 7)
  gc:drawString(p.pie or d.pie or (p.graf and "TAB: pestaña   izq/der: leer valor   ESC: cerrar" or "TAB: pestaña   flechas: desplazar   ESC: cerrar"), 5, SH - 13, "top")
end

local function pest(k) cur.sel = (k - 1) % #cur.pest + 1; cur.top, cur.izq = 0, 0 end
function W.backspace() return cur ~= nil end
function W.tab() if not cur then return false end; pest(cur.sel + 1); return true end
function W.esc() if not cur then return false end; local d = cur; cur = nil; if d.al_cerrar then d.al_cerrar() end; return true end
function W.enter() if not cur then return false end; if cur.al_enter then cur.al_enter() end; return true end
function W.charIn(c)
  if not cur then return false end
  local k = tonumber(c)
  if cur.tecla and cur.tecla(c) then return true end
  if k and k >= 1 and k <= #cur.pest then pest(k) end
  return true
end
function W.arrow(k)
  if not cur then return false end
  local p = cur.pest[cur.sel]
  if p.pinta then if p.flecha then p.flecha(k) end
  elseif p.graf then
    local g = p.g
    if g and (k == "left" or k == "right") then
      local s = max(1, floor(#g.y / 100))
      g.cur = max(1, min(#g.y, (g.cur or 1) + (k == "right" and s or -s)))
    end
  elseif k == "up" then cur.top = cur.top - 36
  elseif k == "down" then cur.top = cur.top + 36
  elseif k == "left" then cur.izq = cur.izq - 60
  else cur.izq = cur.izq + 60 end
  return true
end
function W.mouseDown(x, y)
  if not cur then return false end
  if y < 17 and x > SW - 22 then return W.esc() end
  if y >= 17 and y < 35 and cur.xs then
    for i, q in ipairs(cur.xs) do if x >= q[1] - cur.des and x < q[1] - cur.des + q[2] then pest(i); break end end
  else
    local p = cur.pest[cur.sel]
    if p.pinta then if p.clic then p.clic(x, y) end
    elseif p.graf and p.g then
      local n = #p.g.y
      p.g.cur = max(1, min(n, floor((x - 4) / (SW - 8) * (n - 1)) + 1))
    elseif y > SH - 60 then cur.top = cur.top + 60
    elseif y < 80 then cur.top = cur.top - 60 end
  end
  return true
end
return W
