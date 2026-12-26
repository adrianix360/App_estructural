-- core/hidro.lua - Presion hidrostatica con capas y fuerzas sobre placas y arcos (en unidades coherentes).
-- lado = { zs = cota de la superficie, pg = presion del gas, cap = { { e, g }, ... } } de arriba abajo; la ultima no termina.
local U = require("core.unid")
local H = {}
local sin, cos, pi, max, min = math.sin, math.cos, math.pi, math.max, math.min
local X8 = { 0.1834346424956498, 0.5255324099163290, 0.7966664774136267, 0.9602898564975363 }
local W8 = { 0.3626837833783620, 0.3137066458778873, 0.2223810344533745, 0.1012285362903763 }

function H.gauss(f, a, b)
  local m, h, s, s2, s3 = (a + b) / 2, (b - a) / 2, 0, 0, 0
  for i = 1, 4 do
    local p, q, r = f(m + h * X8[i]); local p2, q2, r2 = f(m - h * X8[i])
    s = s + W8[i] * (p + p2); if q then s2 = s2 + W8[i] * (q + q2) end; if r then s3 = s3 + W8[i] * (r + r2) end
  end
  return s * h, s2 * h, s3 * h
end

function H.p(l, z)
  if not l then return 0 end
  local p, top = l.pg or 0, l.zs
  for i, c in ipairs(l.cap) do
    if z >= top then return p end
    local d = top - z
    if i < #l.cap and d > c[1] then d = c[1] end
    p = p + c[2] * d; top = top - d
  end
  return p
end
-- cotas de cambio de fluido (incluye la superficie)
function H.cotas(l)
  local r = { l.zs }
  for i = 1, #l.cap - 1 do r[#r + 1] = r[#r] - l.cap[i][1] end
  return r
end
function H.capa(l, z) -- capa donde esta el punto
  local top = l.zs
  if z > top then return nil end
  for i, c in ipairs(l.cap) do if i == #l.cap or z >= top - c[1] then return i, c[2] end; top = top - c[1] end
end
-- lado con una o dos capas a partir de los datos comunes
function H.lado(zs, pg, gw, S, e1, S1)
  if e1 and e1 > 0 then return { zs = zs, pg = pg or 0, cap = { { e1, S1 * gw }, { 0, S * gw } }, S = { S1, S } } end
  return { zs = zs, pg = pg or 0, cap = { { 0, S * gw } }, S = { S } }
end

local function cortes(a, b, T)
  local r = { a, b }
  for _, t in ipairs(T) do if t > min(a, b) + 1e-12 and t < max(a, b) - 1e-12 then r[#r + 1] = t end end
  table.sort(r, a < b and function(x, y) return x < y end or function(x, y) return x > y end)
  return r
end
H.cortes = cortes

-- formas planas: s se mide desde el borde superior; ancho(s), area A, centro s y momento centroidal I
H.formas = { "Rectángulo", "Círculo", "Triángulo, vértice arriba", "Triángulo, vértice abajo", "Semicírculo, diámetro arriba", "Semicírculo, diámetro abajo", "Trapecio", "Elipse" }
function H.forma(k, b, h, b2)
  local f = { k = k, h = h, b = b }
  if k == 1 then f.A = b * h; f.s = h / 2; f.I = b * h ^ 3 / 12; f.fA, f.fI = "b·h", "b·h³/12"; f.w = function() return b end
  elseif k == 2 then f.A = pi * h ^ 2 / 4; f.s = h / 2; f.I = pi * h ^ 4 / 64; f.fA, f.fI = "π·D²/4", "π·D⁴/64"; f.w = function(s) return 2 * math.sqrt(max(0, s * (h - s))) end
  elseif k == 3 then f.A = b * h / 2; f.s = 2 * h / 3; f.I = b * h ^ 3 / 36; f.fA, f.fI = "b·h/2", "b·h³/36"; f.w = function(s) return b * s / h end
  elseif k == 4 then f.A = b * h / 2; f.s = h / 3; f.I = b * h ^ 3 / 36; f.fA, f.fI = "b·h/2", "b·h³/36"; f.w = function(s) return b * (1 - s / h) end
  elseif k == 5 or k == 6 then
    local r = h; f.A = pi * r ^ 2 / 2; f.I = (pi / 8 - 8 / (9 * pi)) * r ^ 4; f.fA, f.fI = "π·r²/2", "0.1098·r⁴"
    if k == 5 then f.s = 4 * r / (3 * pi); f.w = function(s) return 2 * math.sqrt(max(0, r * r - s * s)) end
    else f.s = r - 4 * r / (3 * pi); f.w = function(s) return 2 * math.sqrt(max(0, s * (2 * r - s))) end end
  elseif k == 7 then f.A = (b + b2) * h / 2; f.s = h * (b + 2 * b2) / (3 * (b + b2)); f.I = h ^ 3 * (b * b + 4 * b * b2 + b2 * b2) / (36 * (b + b2)); f.fA, f.fI = "(b1 + b2)·h/2", "h³·(b1² + 4·b1·b2 + b2²)/(36·(b1 + b2))"; f.w = function(s) return b + (b2 - b) * s / h end
  else f.A = pi * b * h / 4; f.s = h / 2; f.I = pi * b * h ^ 3 / 64; f.fA, f.fI = "π·a·h/4", "π·a·h³/64"; f.w = function(s) return 2 * b / h * math.sqrt(max(0, s * (h - s))) end end
  return f
end
-- fuerza y momento respecto al borde superior; z(s) = z0 - s·sen. Devuelve tambien los tramos
function H.placa(l, f, z0, sn)
  local T = {}
  if sn > 1e-9 then for _, z in ipairs(H.cotas(l)) do T[#T + 1] = (z0 - z) / sn end end
  local C = cortes(0, f.h, T)
  local F, Ms, tr = 0, 0, {}
  for i = 1, #C - 1 do
    local a, b = C[i], C[i + 1]
    local zm = z0 - (a + b) / 2 * sn
    local k, g = H.capa(l, zm)
    -- en circulos y elipses, cambio de variable que quita la raiz en los bordes
    local fa, fb = math.acos(max(-1, min(1, 1 - 2 * a / f.h))), math.acos(max(-1, min(1, 1 - 2 * b / f.h)))
    local eps = (b - a) * 1e-9
    local pa, pb = H.p(l, z0 - (a + eps) * sn), H.p(l, z0 - (b - eps) * sn)
    local dF, dM
    if f.k == 1 or f.k == 3 or f.k == 4 or f.k == 7 then
      dF, dM = H.gauss(function(s) local q = H.p(l, z0 - s * sn) * f.w(s); return q, q * s end, a, b)
    else
      dF, dM = H.gauss(function(x)
        local s = f.h * (1 - cos(x)) / 2
        local q = H.p(l, z0 - s * sn) * f.w(s) * f.h * sin(x) / 2
        return q, q * s
      end, fa, fb)
    end
    if #C == 2 and l.cap[1] and f.fA and k then dF = (pa + (pb - pa) * f.s / f.h) * f.A end
    F = F + dF; Ms = Ms + dM
    tr[#tr + 1] = { a = a, b = b, pa = pa, pb = pb, F = dF, s = dF ~= 0 and dM / dF or nil, k = k, g = g or 0 }
  end
  return F, Ms, tr
end

-- arco de centro (xc, zc), radio r, de t1 a t2 (radianes). fuera = true si el liquido esta fuera del circulo.
-- Devuelve FH (+ derecha) y FV (+ arriba) por el ancho b, el momento respecto al centro es 0.
function H.arco(l, xc, zc, r, t1, t2, fuera, b)
  local T = {}
  for _, z in ipairs(H.cotas(l)) do
    local q = (z - zc) / r
    if q > -1 and q < 1 then
      local a = math.asin(q)
      for k = -1, 2 do T[#T + 1] = a + 2 * pi * k; T[#T + 1] = pi - a + 2 * pi * k end
    end
  end
  for k = -2, 6 do T[#T + 1] = k * pi / 2 end
  local C = cortes(t1, t2, T)
  local sg = fuera and -1 or 1
  local fx, fz, mz, mx = 0, 0, 0, 0
  local nc = #l.cap
  local vol = {}
  for i = 1, nc do vol[i] = 0 end
  local cot = H.cotas(l)
  for i = 1, #C - 1 do
    local f1, f2, f3 = H.gauss(function(t)
      local p = H.p(l, zc + r * sin(t)) * r
      return p * cos(t), p * sin(t), p * cos(t) * sin(t)
    end, C[i], C[i + 1])
    fx = fx + sg * f1 * b; fz = fz + sg * f2 * b
    mz = mz + sg * f3 * r * b                      -- ∫ z' dFx = ∫ x' dFz
    -- volumen de cada capa sobre (o bajo) el arco, con el signo de la fuerza vertical
    for k = 1, U.mudo and 0 or nc do
      vol[k] = vol[k] + sg * b * H.gauss(function(t)
        local z = zc + r * sin(t)
        local top = cot[k]
        local bot = k < nc and max(z, cot[k + 1]) or z
        return max(0, top - bot) * r * sin(t)
      end, C[i], C[i + 1])
    end
  end
  local gr = 1e-12 * (math.abs(fx) + math.abs(fz)); if math.abs(fx) < gr then fx = 0 end; if math.abs(fz) < gr then fz = 0 end
  return fx, fz, { zH = fx ~= 0 and zc + mz / fx or nil, xV = fz ~= 0 and xc + mz / fz or nil, vol = vol }
end
function H.pts_arco(xc, zc, r, t1, t2, n)
  local p = {}
  n = n or 16
  for i = 0, n do local t = t1 + (t2 - t1) * i / n; p[#p + 1] = xc + r * cos(t); p[#p + 1] = zc + r * sin(t) end
  return p
end
return H
