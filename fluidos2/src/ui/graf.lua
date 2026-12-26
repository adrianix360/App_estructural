-- ui/graf.lua - Dibujo de modelos (escala igual en x, y) y de gráficos x-y dentro de un recuadro.
local T = require("ui.tema")
local U = require("ui.unidades")
local floor, max, min, abs, log10 = math.floor, math.max, math.min, math.abs, math.log10
local G = {}
G.__index = G
-- paleta: líneas y suelos
G.AZUL, G.ROJO, G.VERDE, G.MORADO, G.NARANJA = { 20, 70, 225 }, { 215, 30, 30 }, { 0, 140, 50 }, { 140, 50, 190 }, { 225, 100, 0 }
G.NEGRO, G.GRIS, G.AGUA, G.CONC = { 20, 20, 20 }, { 120, 120, 132 }, { 0, 130, 210 }, { 176, 180, 190 }
G.SUELO = { { 224, 196, 150 }, { 188, 204, 160 }, { 212, 176, 164 }, { 176, 194, 214 }, { 214, 206, 180 }, { 196, 182, 210 } }
G.SERIES = { G.AZUL, G.ROJO, G.VERDE, G.MORADO, G.NARANJA, G.AGUA }

function G.nuevo(gc, x, y, w, h, z)
  local g = setmetatable({ gc = gc, x = x, y = y, w = w, h = h, z = z or { k = 1, dx = 0, dy = 0 } }, G)
  T.col(gc, 255, 255, 255); gc:fillRect(x, y, w, h)
  gc:clipRect("set", x, y, w, h)
  gc:setPen("thin", "smooth")
  g:letra(9)
  return g
end
function G:fin() self.gc:clipRect("reset"); T.col(self.gc, 150, 155, 170); self.gc:drawRect(self.x, self.y, self.w - 1, self.h - 1) end
function G:col(c) T.col(self.gc, c[1], c[2], c[3]) end
function G:letra(t, e) self.gc:setFont("sansserif", e or "r", t) end
local LIM = 3000                               -- la pantalla no acepta coordenadas enormes
function G:qx(x) return self.x + self.w / 2 + (self.ax + self.kx * x - self.w / 2) * self.z.k + self.z.dx end
function G:qy(y) return self.y + self.h / 2 + (self.ay - self.ky * y - self.h / 2) * self.z.k + self.z.dy end
local function red(v) return floor(max(-LIM, min(LIM, v)) + 0.5) end
function G:px(x) return red(self:qx(x)) end
function G:py(y) return red(self:qy(y)) end
-- ventana del modelo con la misma escala en x, y (m = márgenes en pixeles: izq, der, arriba, abajo)
function G:mundo(x0, x1, y0, y1, m)
  m = m or { 6, 6, 6, 6 }
  local aw, ah = self.w - m[1] - m[2], self.h - m[3] - m[4]
  local k = min(aw / max(1e-9, x1 - x0), ah / max(1e-9, y1 - y0))
  self.kx, self.ky = k, k
  self.ax = m[1] + (aw - k * (x1 - x0)) / 2 - k * x0
  self.ay = m[3] + (ah - k * (y1 - y0)) / 2 + k * y1
end
-- Recorte exacto por los cuatro bordes ±LIM, para no torcer las líneas inclinadas largas.
local function dentro(t) for i = 1, #t do if t[i] > LIM or t[i] < -LIM then return false end end; return true end
local function recorta(t)                                -- polígono (Sutherland-Hodgman)
  for e = 0, 3 do
    local eje, sg, u, n = e % 2, e < 2 and 1 or -1, {}, #t
    for i = 1, n, 2 do
      local k = i > 2 and i - 2 or n - 1
      local a, b = LIM - sg * t[k + eje], LIM - sg * t[i + eje]
      if (a < 0) ~= (b < 0) then
        local f = a / (a - b)
        u[#u + 1] = t[k] + f * (t[i] - t[k]); u[#u + 1] = t[k + 1] + f * (t[i + 1] - t[k + 1])
      end
      if b >= 0 then u[#u + 1] = t[i]; u[#u + 1] = t[i + 1] end
    end
    t = u
  end
  return t
end
local function tramo(x1, y1, x2, y2)                     -- segmento (Liang-Barsky)
  local a, b, dx, dy = 0, 1, x2 - x1, y2 - y1
  for _, q in ipairs({ { -dx, x1 + LIM }, { dx, LIM - x1 }, { -dy, y1 + LIM }, { dy, LIM - y1 } }) do
    if q[1] == 0 then if q[2] < 0 then return end
    elseif q[1] < 0 then a = max(a, q[2] / q[1]) else b = min(b, q[2] / q[1]) end
  end
  if a < b then return red(x1 + a * dx), red(y1 + a * dy), red(x1 + b * dx), red(y1 + b * dy) end
end
function G:pts(p)
  local t = {}
  for i = 1, #p, 2 do t[i], t[i + 1] = self:qx(p[i]), self:qy(p[i + 1]) end
  return t
end
local function ente(t) for i = 1, #t do t[i] = red(t[i]) end; return t end
function G:pol(p, c, borde)
  local t = self:pts(p)
  if not dentro(t) then t = recorta(t) end
  if #t < 6 then return end
  ente(t)
  if c then self:col(c); self.gc:fillPolygon(t) end
  if borde then t[#t + 1] = t[1]; t[#t + 1] = t[2]; self:col(borde); self.gc:drawPolyLine(t) end
end
function G:linea(p, c, grueso)
  if #p < 4 then return end
  self:col(c or G.NEGRO)
  if grueso then self.gc:setPen("medium", "smooth") end
  local t = self:pts(p)
  if dentro(t) then self.gc:drawPolyLine(ente(t))
  else
    for i = 1, #t - 3, 2 do
      local a, b, x, y = tramo(t[i], t[i + 1], t[i + 2], t[i + 3])
      if a then self.gc:drawLine(a, b, x, y) end
    end
  end
  if grueso then self.gc:setPen("thin", "smooth") end
end
function G:raya(x1, y1, x2, y2, c)         -- línea a trazos
  self:col(c or G.GRIS)
  self.gc:setPen("thin", "dashed"); self.gc:drawLine(self:px(x1), self:py(y1), self:px(x2), self:py(y2)); self.gc:setPen("thin", "smooth")
end
function G:rect(x0, y0, x1, y1, c, borde) self:pol({ x0, y0, x1, y0, x1, y1, x0, y1 }, c, borde) end
-- texto en coordenadas del modelo. h: "i" inicia, "c" centrado, "d" termina en x. dy en pixeles
function G:txt(s, x, y, c, h, dx, dy) self:txtp(s, self:px(x) + (dx or 0), self:py(y) + (dy or -6), c, h) end
function G:txtp(s, x, y, c, h)
  local w = self.gc:getStringWidth(s)
  if h == "c" then x = x - floor(w / 2) elseif h == "d" then x = x - w end
  if h ~= "libre" then x = max(self.x + 2, min(self.x + self.w - w - 2, x)); y = max(self.y, min(self.y + self.h - 12, y)) end
  self:col(c or G.NEGRO); self.gc:drawString(s, x, y, "top")
end
function G:flechap(x1, y1, x2, y2, c, t)
  self:col(c or G.NARANJA); t = t or 4
  self.gc:drawLine(x1, y1, x2, y2)
  local d = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
  if d < 2 then return end
  local ux, uy = (x2 - x1) / d, (y2 - y1) / d
  local function r(v) return floor(v + 0.5) end
  self.gc:fillPolygon({ x2, y2, r(x2 - t * ux + t * 0.6 * uy), r(y2 - t * uy - t * 0.6 * ux), r(x2 - t * ux - t * 0.6 * uy), r(y2 - t * uy + t * 0.6 * ux) })
end
function G:flecha(x1, y1, x2, y2, c, t) self:flechap(self:px(x1), self:py(y1), self:px(x2), self:py(y2), c, t) end
-- carga repartida hacia abajo entre x1 y x2 sobre la cota y (alto en pixeles h1, h2)
function G:reparto(x1, x2, y, h1, h2, c)
  local a, b, py = self:px(x1), self:px(x2), self:py(y)
  h2 = h2 or h1
  local n = max(2, min(12, floor(abs(b - a) / 9)))
  for i = 0, n do
    local x, h = floor(a + (b - a) * i / n + 0.5), floor(h1 + (h2 - h1) * i / n + 0.5)
    if h > 2 then self:flechap(x, py - h, x, py - 1, c, 3) end
  end
  self:col(c or G.NARANJA); self.gc:drawLine(a, py - h1, b, py - h2)
end
function G:circ(xc, yc, r, c, relleno)      -- r en unidades del modelo
  local n, t = 40, {}
  for i = 0, n do t[#t + 1] = xc + r * math.cos(2 * math.pi * i / n); t[#t + 1] = yc + r * math.sin(2 * math.pi * i / n) end
  if relleno then self:pol(t, relleno) end
  if c then self:linea(t, c) end
end
function G:punto(x, y, c, r) r = r or 2; self:col(c or G.ROJO); self.gc:fillRect(self:px(x) - r, self:py(y) - r, 2 * r + 1, 2 * r + 1) end
function G:agua(x0, x1, y)                 -- nivel freático horizontal
  self:col(G.AGUA)
  local a, b, p = self:px(x0), self:px(x1), self:py(y)
  self.gc:drawLine(a, p, b, p)
  local m = b - 14
  self.gc:fillPolygon({ m - 4, p - 6, m + 4, p - 6, m, p - 1 })
  self.gc:drawLine(m - 3, p + 2, m + 3, p + 2); self.gc:drawLine(m - 1, p + 4, m + 1, p + 4)
end
function G:terreno(x0, x1, y)              -- superficie con rayado
  self:col(G.NEGRO)
  local a, b, p = self:px(x0), self:px(x1), self:py(y)
  self.gc:drawLine(a, p, b, p)
end
function G:cota(x1, y1, x2, y2, s, c)
  c = c or G.GRIS
  self:flecha(x1, y1, x2, y2, c, 3); self:flecha(x2, y2, x1, y1, c, 3)
  if abs(x2 - x1) > abs(y2 - y1) then self:txt(s, (x1 + x2) / 2, (y1 + y2) / 2, c, "c", 0, 1)
  else self:txt(s, x1, (y1 + y2) / 2, c, "i", 3) end
end
-- columna de estratos entre x0 y x1: L = { {h=, nom=}.. }, hacia abajo desde y = 0
function G:estratos(L, x0, x1, etq, zmax)
  local z = 0
  for i, e in ipairs(L) do
    local b = z + e.h
    if i == #L and zmax and zmax > b then b = zmax end
    self:rect(x0, -b, x1, -z, G.SUELO[(i - 1) % 6 + 1])
    if etq and (self:py(-b) - self:py(-z)) >= 11 then self:txt(etq(e, i), x0, -(z + b) / 2, G.NEGRO, "i", 3) end
    z = b
  end
  self:terreno(x0, x1, 0)
end

local function paso(r)
  if not (r > 0) or r == math.huge then return 1 end
  local p = 10 ^ floor(log10(r))
  local m = r / p
  return (m < 1.5 and 1 or m < 3.5 and 2 or m < 7.5 and 5 or 10) * p
end
-- gráfico x-y. o = { s = { {x = {}, y = {}, c =, nom =, pts = bool, linea = false, raya = bool} }, ex=, ey=, logx=, inv = (y hacia abajo),
--   x0, x1, y0, y1 (opcionales), igual = (misma escala), marcas = { {x, y, txt, color} } }
function G:xy(o)
  local x0, x1, y0, y1 = 1 / 0, -1 / 0, 1 / 0, -1 / 0
  local function fx(v) return o.logx and log10(max(v, 1e-12)) or v end
  for _, s in ipairs(o.s) do
    for i = 1, #s.x do
      local a, b = fx(s.x[i]), s.y[i]
      if not s.fuera then
        if a < x0 then x0 = a end; if a > x1 then x1 = a end
        if b < y0 then y0 = b end; if b > y1 then y1 = b end
      end
    end
  end
  if o.x0 then x0 = fx(o.x0) end; if o.x1 then x1 = fx(o.x1) end
  if o.y0 then y0 = o.y0 end; if o.y1 then y1 = o.y1 end
  if not (x1 - x0 > 1e-12) then x0, x1 = (x0 == x0 and x0 < 1 / 0 and x0 or 0) - 0.5, (x1 > -1 / 0 and x1 or 0) + 0.5 end
  if not (y1 - y0 > max(1e-12, 1e-6 * max(abs(y0), abs(y1)))) then y0, y1 = (y0 < 1 / 0 and y0 or 0) - 0.5, (y1 > -1 / 0 and y1 or 0) + 0.5 end
  local ty = 0.04 * (y1 - y0)
  if not o.y0 and (y0 ~= 0) then y0 = y0 - ty end; if not o.y1 and y1 ~= 0 then y1 = y1 + ty end
  local ml, mb, mt = 40, 25, 15
  local w, h = self.w - ml - 8, self.h - mb - mt
  self.kx, self.ky = w / (x1 - x0), h / (y1 - y0)
  if o.igual then
    local k = min(self.kx, self.ky)
    self.kx, self.ky = k, k
    local yc = (y0 + y1) / 2; y0 = yc - h / k / 2; y1 = yc + h / k / 2; x1 = x0 + w / k
  end
  self.ax = ml - self.kx * x0
  if o.inv then self.ky = -self.ky; self.ay = mt + self.ky * y0 else self.ay = mt + self.ky * y1 end
  local gc, L, R, S, B = self.gc, self.x + ml, self.x + ml + w, self.y + mt, self.y + mt + h
  self:letra(7)
  -- rejilla: según lo que se ve con el acercamiento
  local vx0 = ((L - self.x - self.w / 2 - self.z.dx) / self.z.k + self.w / 2 - self.ax) / self.kx
  local vx1 = ((R - self.x - self.w / 2 - self.z.dx) / self.z.k + self.w / 2 - self.ax) / self.kx
  local ya = (self.ay - ((S - self.y - self.h / 2 - self.z.dy) / self.z.k + self.h / 2)) / self.ky
  local yb = (self.ay - ((B - self.y - self.h / 2 - self.z.dy) / self.z.k + self.h / 2)) / self.ky
  if ya > yb then ya, yb = yb, ya end
  local px, py = paso((vx1 - vx0) / 5), paso((yb - ya) / 5)
  if o.logx and px < 1 then px = 1 end
  for i = math.ceil(vx0 / px - 1e-9), floor(vx1 / px + 1e-9) do
    local X = self:px(i * px)
    self:col({ 234, 234, 238 }); gc:drawLine(X, S, X, B)
    self:txtp(U.num(o.logx and 10 ^ (i * px) or i * px, 3), X, B + 1, G.NEGRO, "c")
  end
  if o.logx then
    self:col({ 234, 234, 238 })
    for i = floor(vx0), math.ceil(vx1) do for k = 2, 9 do local X = self:px(i + log10(k)); if X > L and X < R then gc:drawLine(X, S, X, B) end end end
  end
  if o.ty then                                          -- eje y logarítmico: y ya viene en log10, ty son los valores rotulados
    for _, v in ipairs(o.ty) do
      local Y = self:py(log10(v))
      if Y > S and Y < B then self:col({ 234, 234, 238 }); gc:drawLine(L, Y, R, Y); self:txtp(U.num(v, 3), L - 2, Y - 5, G.NEGRO, "d") end
    end
  else for i = math.ceil(ya / py - 1e-9), floor(yb / py + 1e-9) do
    local Y = self:py(i * py)
    self:col({ 234, 234, 238 }); gc:drawLine(L, Y, R, Y)
    self:txtp(U.num(i * py, 3), L - 2, Y - 5, G.NEGRO, "d")
  end end
  self:txtp(o.ex or "", floor((L + R) / 2), self.y + self.h - 12, { 60, 60, 80 }, "c")
  self:txtp(o.ey or "", self.x + 2, self.y + 1, { 60, 60, 80 })
  -- leyenda
  local lx = self.x + 8 + gc:getStringWidth(o.ey or "")
  for i, s in ipairs(o.s) do
    if s.nom then
      local n = gc:getStringWidth(s.nom)
      if lx + n + 14 < self.x + self.w then
        self:col(s.c or G.SERIES[(i - 1) % 6 + 1]); gc:fillRect(lx, self.y + 6, 8, 2)
        self:txtp(s.nom, lx + 10, self.y + 1, G.NEGRO, "libre"); lx = lx + n + 16
      end
    end
  end
  gc:clipRect("set", L, S, w + 1, h + 1)
  if y0 < 0 and y1 > 0 then self:col(G.GRIS); gc:drawLine(L, self:py(0), R, self:py(0)) end
  for i, s in ipairs(o.s) do
    self:col(s.c or G.SERIES[(i - 1) % 6 + 1])
    local t = {}
    for k = 1, #s.x do t[2 * k - 1], t[2 * k] = self:px(fx(s.x[k])), self:py(s.y[k]) end
    if s.linea ~= false and #t >= 4 then
      if s.raya then gc:setPen("thin", "dashed") end
      gc:drawPolyLine(t); gc:setPen("thin", "smooth")
    end
    if s.pts then for k = 1, #t, 2 do gc:fillRect(t[k] - 1, t[k + 1] - 1, 4, 4) end end
  end
  for _, m in ipairs(o.marcas or {}) do
    local X, Y = self:px(fx(m[1])), self:py(m[2])
    self:col(m[4] or G.ROJO); gc:fillRect(X - 2, Y - 2, 5, 5)
    if m[3] then
      local n = gc:getStringWidth(m[3])
      self:txtp(m[3], X + 5 + n > R and X - 4 - n or X + 5, max(S, Y - 11), m[4] or G.ROJO, "libre")
    end
  end
  -- lectura con el cursor sobre la primera serie
  local s = o.s[o.lee or 1]
  if self.cur and s and #s.x > 1 then
    local k = max(1, min(#s.x, floor(1 + self.cur * (#s.x - 1) + 0.5)))
    local X, Y = self:px(fx(s.x[k])), self:py(s.y[k])
    self:col(G.NARANJA); gc:drawLine(X, S, X, B); gc:fillRect(X - 2, Y - 2, 5, 5)
    local q = (o.nx or "x") .. " = " .. U.num(s.x[k]) .. "   " .. (o.ny or "y") .. " = " .. U.num(o.ty and 10 ^ s.y[k] or s.y[k])
    self:letra(9)
    local n = gc:getStringWidth(q)
    T.col(gc, 255, 255, 255); gc:fillRect(R - n - 6, B - 14, n + 5, 13)
    self:txtp(q, R - n - 4, B - 14, G.NEGRO, "libre")
  end
  gc:clipRect("set", self.x, self.y, self.w, self.h)
  self:col(G.GRIS); gc:drawRect(L, S, w, h)
  self:letra(9)
end

-- isolíneas (cuadros marchantes): V[j][i] en x0 + (i-1) dx, y0 + (j-1) dy. f(color) por nivel
function G.isolineas(V, x0, dx, y0, dy, nivel)
  local seg = {}
  for j = 1, #V - 1 do
    local A, B = V[j], V[j + 1]
    for i = 1, #A - 1 do
      local a, b, c, d = A[i] - nivel, A[i + 1] - nivel, B[i + 1] - nivel, B[i] - nivel
      if not ((a > 0 and b > 0 and c > 0 and d > 0) or (a <= 0 and b <= 0 and c <= 0 and d <= 0)) then
        local X, Y, p = x0 + (i - 1) * dx, y0 + (j - 1) * dy, {}
        if (a > 0) ~= (b > 0) then p[#p + 1] = X + dx * a / (a - b); p[#p + 1] = Y end
        if (b > 0) ~= (c > 0) then p[#p + 1] = X + dx; p[#p + 1] = Y + dy * b / (b - c) end
        if (c > 0) ~= (d > 0) then p[#p + 1] = X + dx * d / (d - c); p[#p + 1] = Y + dy end
        if (d > 0) ~= (a > 0) then p[#p + 1] = X; p[#p + 1] = Y + dy * a / (a - d) end
        for q = 1, #p - 3, 4 do seg[#seg + 1] = p[q]; seg[#seg + 1] = p[q + 1]; seg[#seg + 1] = p[q + 2]; seg[#seg + 1] = p[q + 3] end
      end
    end
  end
  return seg
end
function G:segmentos(seg, c)
  self:col(c)
  for i = 1, #seg, 4 do self.gc:drawLine(self:px(seg[i]), self:py(seg[i + 1]), self:px(seg[i + 2]), self:py(seg[i + 3])) end
end
return G
