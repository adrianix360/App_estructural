-- core/influencia.lua - Lineas de influencia exactas y cargas moviles, por el campo adjunto (reciprocidad).
--   I.camino(an, barras) -> cam = { {b, s0, s1}, L }         recorrido de la carga, s = distancia recorrida
--   I.linea(an, cam, ef) -> li = { tr = {{a, b, p}}, max, smax, min, smin, Ap, An }  eta(s) por tramos cubicos
--      ef = { t = "R", n, d = 1..3 } | { t = "N"|"V"|"M", b, x, izq, sg = signo }        carga unitaria hacia abajo
--   I.eta(li, s)     I.tren(li, tren, s, sentido) -> suma     I.peor(li, tren, signo) -> { v, ... }
--   I.vehiculos(tr)  lista de configuraciones de un tren (HL-93: camion, tandem, dos camiones)
local A = require("core.motor")
local B = require("core.barra")
local C = require("core.cargas")
local Po = require("core.poly")
local I = {}
local abs, max, min, floor = math.abs, math.max, math.min, math.floor

function I.camino(an, barras)
  local cam, s = { L = 0 }, 0
  for i = 1, #barras do
    local b = an.barras[barras[i]]
    cam[i] = { b = barras[i], s0 = s, s1 = s + b.L }
    s = s + b.L
  end
  cam.L = s
  return cam
end

local function cero(an) local F = {}; for i = 1, an.n do F[i] = 0 end return F end

-- esfuerzo en x de la barra b por un desplazamiento unitario en cada GDL de sus nudos
local function sensibilidad(an, b, x, que, izq)
  local s = {}
  for i = 1, 6 do
    local u = { 0, 0, 0, 0, 0, 0 }
    u[i] = 1
    local r = A.recuperar(an, b, u, {})
    r.tr = B.tramos(b, r.fe, r.ue, r.pz, r.N, r.fk)
    s[i] = A.valor(r, que, x, izq)
  end
  return s
end

local function carga_unitaria(b, x)           -- pieza de una carga 1 hacia abajo en x
  local pz = {}
  C.piezas(pz, { t = "P", a = x, p = 1, dir = "G" }, b.L, b.c, b.s)
  local h = { pz = pz }
  local f, rig = B.nodales(pz, b)
  h.f0 = f
  local fc = {}
  for i = 1, 6 do fc[i] = f[i] end
  h.s = B.liberar_f(b.rec, fc)
  B.f_nudo(fc, b.bi, b.bj)
  for i = 1, 6 do fc[i] = fc[i] + rig[i] end
  h.fn = fc
  return h
end

-- campo adjunto: eta(carga) = suma(a · carga equivalente) + efecto directo
local function adjunto(an, ef)
  local F = cero(an)
  if ef.t == "R" then                         -- reaccion: desplazamiento -1 del apoyo en esa direccion global
    local t = A.giro(an.m, ef.n)
    local v = { 0, 0, 0 }
    if ef.d == 3 then v[3] = -1 else local x, y = A.rot(t, ef.d == 1 and -1 or 0, ef.d == 2 and -1 or 0); v = { x, y, 0 } end
    local ap = an.m.nudos[ef.n].ap
    for d = 1, 3 do if ap[d] ~= 1 then v[d] = 0 end end
    local up = { [ef.n] = v }
    for q = 1, #an.barras do
      local b = an.barras[q]
      if b.i == ef.n or b.j == ef.n then
        local o = b.i == ef.n and 0 or 3
        for i = 1, 6 do if b.g[i] > 0 then for d = 1, 3 do F[b.g[i]] = F[b.g[i]] - b.kg[i][o + d] * v[d] end end end
      end
    end
    for q = 1, #an.res do
      local r = an.res[q]
      if r.i == ef.n or r.j == ef.n then
        local o = r.i == ef.n and 0 or 3
        for i = 1, 6 do if r.g[i] > 0 then for d = 1, 3 do F[r.g[i]] = F[r.g[i]] - r.kn[i][o + d] * v[d] end end end
      end
    end
    return A.resolver_F(an, F, up)
  end
  local b = an.barras[ef.b]
  local s = sensibilidad(an, b, ef.x, ef.t, ef.izq)
  for i = 1, 6 do if b.g[i] > 0 then F[b.g[i]] = F[b.g[i]] + s[i] end end
  return A.resolver_F(an, F)
end

local function eta_en(an, ad, ef, b, x)
  local h = carga_unitaria(b, x)
  local g = B.Ttf(b.T, h.fn)
  local ui, uj, v = ad[b.i], ad[b.j], 0
  for d = 1, 3 do v = v + ui[d] * g[d] + uj[d] * g[d + 3] end
  if ef.t ~= "R" and b.id == ef.b then
    local r = A.recuperar(an, b, { 0, 0, 0, 0, 0, 0 }, { { h, 1 } })
    r.tr = B.tramos(b, r.fe, r.ue, r.pz, r.N, r.fk)
    v = v + A.valor(r, ef.t, ef.x, ef.izq)
  end
  return v * (ef.sg or 1)
end

function I.linea(an, cam, ef)
  local ad = adjunto(an, ef)
  local li = { tr = {}, L = cam.L, max = 0, min = 0, smax = 0, smin = 0, Ap = 0, An = 0, ef = ef }
  for q = 1, #cam do
    local b = an.barras[cam[q].b]
    local cor = { 0, b.L }
    if b.bi > 0 then cor[#cor + 1] = b.bi end
    if b.bj > 0 then cor[#cor + 1] = b.L - b.bj end
    if ef.t ~= "R" and ef.b == cam[q].b and ef.x > 1e-6 and ef.x < b.L - 1e-6 then cor[#cor + 1] = ef.x end
    table.sort(cor)
    for i = 1, #cor - 1 do
      local a, l = cor[i], cor[i + 1] - cor[i]
      if l > 1e-9 then
        local p = C.interpolar(function(t) return eta_en(an, ad, ef, b, a + t) end, l, 4)
        local mx = 0
        for k = 1, #p do mx = max(mx, abs(p[k]) * l ^ (k - 1)) end
        for k = 1, #p do if abs(p[k]) * l ^ (k - 1) < 1e-10 * max(mx, 1e-3) then p[k] = 0 end end
        li.tr[#li.tr + 1] = { a = cam[q].s0 + a, b = cam[q].s0 + a + l, p = p, k = cam[q].b }
      end
    end
  end
  li.kn = {}                                  -- quiebres y extremos: posiciones candidatas de los ejes
  for i = 1, #li.tr do
    local s = li.tr[i]
    local l = s.b - s.a
    local cor = { 0 }
    for _, t in ipairs(Po.roots_in(s.p, 0, l)) do if t > 1e-9 and t < l - 1e-9 then cor[#cor + 1] = t end end
    cor[#cor + 1] = l
    local q = Po.integ(s.p)
    for z = 1, #cor - 1 do
      local ar = Po.eval(q, cor[z + 1]) - Po.eval(q, cor[z])
      if ar > 0 then li.Ap = li.Ap + ar else li.An = li.An + ar end
    end
    local pts = Po.roots_in(Po.deriv(s.p), 0, l)
    pts[#pts + 1] = 0; pts[#pts + 1] = l
    for _, t in ipairs(pts) do
      local v = Po.eval(s.p, t)
      if v > li.max + 1e-10 then li.max, li.smax = v, s.a + t end
      if v < li.min - 1e-10 then li.min, li.smin = v, s.a + t end
      li.kn[#li.kn + 1] = s.a + t
    end
  end
  table.sort(li.kn)
  local k = { li.kn[1] }
  for i = 2, #li.kn do if li.kn[i] - k[#k] > 1e-6 then k[#k + 1] = li.kn[i] end end
  li.kn = k
  return li
end

-- ordenada en s; en un salto (cortante) toma el valor que mas sirve al signo pedido
function I.eta(li, s, signo)
  if s < -1e-9 or s > li.L + 1e-9 then return 0 end
  local r
  for i = 1, #li.tr do
    local t = li.tr[i]
    if s >= t.a - 1e-9 and s <= t.b + 1e-9 then
      local v = Po.eval(t.p, max(0, min(t.b - t.a, s - t.a)))
      if r == nil or signo and v * signo > r * signo then r = v end
      if s < t.b - 1e-9 then break end
    end
  end
  return r or 0
end

-- ------------------------------------------------------------ trenes de carga
-- HL-93 (AASHTO LRFD 3.6.1): camion 35-145-145 kN, tandem 2 x 110 kN a 1.2 m, carril 9.3 kN/m, impacto solo a los ejes
I.HL = {
  { nom = "Camión", ej = { 35, 145, 145 }, d = { 4.3, 4.3 }, var = { 2, 4.3, 9 } },
  { nom = "Tándem", ej = { 110, 110 }, d = { 1.2 } },
  { nom = "Dos camiones 90 %", ej = { 35, 145, 145, 35, 145, 145 }, d = { 4.3, 4.3, 15, 4.3, 4.3 }, var = { 3, 15, 30 }, k = 0.9, solo = "neg" },
}
function I.vehiculos(tr)
  if tr.hl then return I.HL end
  return { { nom = tr.nom, ej = tr.ej, d = tr.d, todos = true } }
end

-- suma P eta con el eje 1 en s; sentido 1: los demas ejes van detras (menor s)
local function suma(li, v, d, s, sen, signo, det)
  local t, x = 0, s
  for i = 1, #v.ej do
    if i > 1 then x = x - sen * d[i - 1] end
    local e = I.eta(li, x, signo)
    local cuenta = v.todos or not signo or e * signo > 0      -- los ejes que alivian no se cuentan en HL-93
    if det then det[i] = { v.ej[i], x, e, cuenta } end
    if cuenta then t = t + v.ej[i] * e end
  end
  return t
end
I.suma = suma

-- valor extremo de un efecto con el tren: signo = 1 maximo, -1 minimo; neg = el efecto admite dos camiones
function I.peor(li, tr, signo, neg)
  local mejor
  local factor = (tr.pm or 1) * (tr.g or 1)
  for _, v in ipairs(I.vehiculos(tr)) do
    if v.solo ~= "neg" or neg then
      local sep = { false }
      if v.var then
        local a, b = v.var[2], v.var[3]
        sep = {}
        for i = 0, 6 do sep[i + 1] = a + (b - a) * i / 6 end
      end
      local bv
      for _, x in ipairs(sep) do
        local d = {}
        for i = 1, #v.d do d[i] = v.d[i] end
        if x then d[v.var[1]] = x end
        for sen = 1, -1, -2 do
          local ds = { 0 }
          for i = 1, #d do ds[i + 1] = ds[i] + d[i] end
          for q = 1, #ds do
            for k = 1, #li.kn do
              local s = li.kn[k] + sen * ds[q]
              local t = suma(li, v, d, s, sen, signo) * signo
              if not bv or t > bv.t + 1e-9 then bv = { t = t, s = s, d = d, sen = sen } end
            end
          end
        end
      end
      if bv then                              -- afina la posicion alrededor de la mejor
        local h = li.L / 50
        for _ = 1, 24 do
          for _, e in ipairs({ -h, h }) do
            local t = suma(li, v, bv.d, bv.s + e, bv.sen, signo) * signo
            if t > bv.t + 1e-12 then bv.t, bv.s = t, bv.s + e end
          end
          h = h * 0.6
        end
        local W = (tr.w or 0) * (signo > 0 and li.Ap or li.An)
        local k = v.k or 1
        local P = max(0, bv.t) * signo
        local tot = factor * k * (P * (1 + (tr.im or 0)) + W)
        if not mejor or tot * signo > mejor.v * signo then
          mejor = { v = tot, P = P, W = W, k = k, im = tr.im or 0, factor = factor, veh = v, s = bv.s, d = bv.d, sen = bv.sen, nada = bv.t <= 0 }
        end
      end
    end
  end
  return mejor
end

-- envolvente movil en ns estaciones por barra: e[k] = { {x, max, min}, ... } para que = "N", "V" o "M"
function I.envolvente(an, cam, barras, que, tr, ns, paso)
  local e, n = { max = 0, min = 0 }, 0
  for q = 1, #barras do
    local k = barras[q]
    local b, t = an.barras[k], {}
    for i = 0, ns do
      local x = b.bi + b.Lf * i / ns
      local li = I.linea(an, cam, { t = que, b = k, x = x, izq = i == ns })
      local a, z = I.peor(li, tr, 1, false), I.peor(li, tr, -1, que == "M")
      t[i + 1] = { x, max(0, a.v), min(0, z.v) }
      if t[i + 1][2] > e.max then e.max, e.bmax, e.xmax = t[i + 1][2], k, x end
      if t[i + 1][3] < e.min then e.min, e.bmin, e.xmin = t[i + 1][3], k, x end
      n = n + 1
      if paso then paso(n / (#barras * (ns + 1))) end
    end
    e[k] = t
  end
  return e
end

-- envolvente de combinaciones: ests = lista de estados
function I.envolvente_est(an, ests, que, ns, paso)
  local e = { max = 0, min = 0 }
  for k = 1, #an.barras do
    local b, t, xs = an.barras[k], {}, {}
    for i = 0, ns do xs[#xs + 1] = b.bi + b.Lf * i / ns end
    for z = 1, #ests do
      local r = A.barra(an, ests[z], k)
      for i = 2, #r.tr do xs[#xs + 1] = r.tr[i].a end
      local x = A.extremos(r, que)
      xs[#xs + 1] = x[2]; xs[#xs + 1] = x[4]
    end
    table.sort(xs)
    for i = 1, #xs do
      if i == 1 or xs[i] - t[#t][1] > 1e-6 then
        local mx, mn, cx, cn = -1 / 0, 1 / 0, nil, nil
        for z = 1, #ests do
          local r = A.barra(an, ests[z], k)
          for iz = 0, 1 do
            local v = A.valor(r, que, xs[i], iz == 1)
            if v > mx then mx, cx = v, z end
            if v < mn then mn, cn = v, z end
          end
        end
        t[#t + 1] = { xs[i], mx, mn, cx, cn }
        if mx > e.max then e.max, e.bmax, e.xmax, e.cmax = mx, k, xs[i], cx end
        if mn < e.min then e.min, e.bmin, e.xmin, e.cmin = mn, k, xs[i], cn end
      end
    end
    e[k] = t
    if paso then paso(k / #an.barras) end
  end
  return e
end
return I
