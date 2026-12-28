-- diagramas.lua - Cómo se ven los diagramas en la página: relleno, valores, forma original y escala (automática o fija).
-- Solo existe en la web: construir.py lo enlaza con el dibujo de Pórticos y Modal 3D; la calculadora no lo usa.
--   WEBD.esc[clave] = escala fija: valor que representa 1 m del dibujo, o aumento de la deformada. Sin ella, automática.
WEBD = { forma = "relleno", val = true, sombra = true, esc = {}, hoy = {} }
local AZ, RO = "#1446e1", "#d71e1e"
-- los modos no tienen magnitud propia: su escala fija va aparte
function WEBD.clave(que, r) return r and r.fuente == "modo" and que .. "*" or que end
-- auto: pixeles (o metros) por unidad de la escala automática; s: pixeles por metro (1 si ya son metros)
function WEBD.escala(que, r, auto, s, fase)
  local k, def = WEBD.clave(que, r), que == "def"
  local e = WEBD.esc[k]
  if e then WEBD.hoy = { k = k, que = que, v = e }; return def and s * e * (fase or 1) or s / e end
  if auto ~= 0 and (not fase or fase == 1) then WEBD.hoy = { k = k, que = que, v = def and auto / s or s / auto } end
  return auto
end
local function tono(gc, v, relleno) gc.c = (v >= 0 and AZ or RO) .. (relleno and "33" or "") end
WEBD.tono = tono
-- relleno por signo entre la barra y la curva. base(i) y punta(i) dan el pixel del punto i; val(i), su valor mostrado
function WEBD.rellena(gc, n, base, punta, val)
  local p, q, sg
  local function fin()
    if p and #p >= 4 then
      for i = #q - 1, 1, -2 do p[#p + 1] = q[i]; p[#p + 1] = q[i + 1] end
      tono(gc, sg, true); gc:fillPolygon(p)
    end
    p, q = nil, nil
  end
  local function pon(a, b, c, d) if not p then p, q = {}, {} end; p[#p + 1] = a; p[#p + 1] = b; q[#q + 1] = c; q[#q + 1] = d end
  for i = 1, n do
    local v = val(i)
    local s = v > 0 and 1 or v < 0 and -1 or sg
    local x, y = base(i); local a, b = punta(i)
    if s and sg and s ~= sg then
      local x0, y0 = base(i - 1)
      local t = val(i - 1) / (val(i - 1) - v)
      local cx, cy = x0 + (x - x0) * t, y0 + (y - y0) * t
      pon(cx, cy, cx, cy); fin(); sg = s; pon(cx, cy, cx, cy)
    end
    sg = s or sg
    pon(x, y, a, b)
  end
  sg = sg or 1; fin()
end
-- diagrama completo de una barra con listas planas de pixeles (Modal 3D)
function WEBD.traza(gc, base, pl, v)
  local function en(t) return function(i) return t[2 * i - 1], t[2 * i] end end
  local B, P, n = en(base), en(pl), #v
  if WEBD.forma == "relleno" then WEBD.rellena(gc, n, B, P, function(i) return v[i] end)
  elseif WEBD.forma == "rayado" then
    for i = 1, n - 1 do
      local x0, y0 = B(i); local x1, y1 = B(i + 1); local a0, b0 = P(i); local a1, b1 = P(i + 1)
      local m = math.max(1, math.floor(math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) / 5))
      for j = 0, m - 1 do
        local t = j / m
        gc.c = (v[i] + (v[i + 1] - v[i]) * t >= 0 and AZ or RO) .. "88"
        gc:drawLine(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, a0 + (a1 - a0) * t, b0 + (b1 - b0) * t)
      end
    end
  end
  local function lin(s, a, b, c, d) tono(gc, s); gc:drawLine(a, b, c, d) end
  local x, y = B(1); local a, b = P(1); lin(v[1], x, y, a, b)
  for i = 1, n - 1 do
    local a0, b0 = P(i); local a1, b1 = P(i + 1)
    if v[i] * v[i + 1] < 0 then
      local t = v[i] / (v[i] - v[i + 1])
      local cx, cy = a0 + (a1 - a0) * t, b0 + (b1 - b0) * t
      lin(v[i], a0, b0, cx, cy); lin(v[i + 1], cx, cy, a1, b1)
    else lin(v[i] ~= 0 and v[i] or v[i + 1], a0, b0, a1, b1) end
  end
  x, y = B(n); a, b = P(n); lin(v[n], x, y, a, b)
end
