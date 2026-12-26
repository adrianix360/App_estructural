-- metodos/cortante.lua: condicion de cortante de piso (docs/memoria.md §1, §2, §5 y §27). Sin interfaz.
-- Un piso es la franja entre dos niveles y consecutivos de nodos; el corte va por su medio y toma todas
-- las barras que lo cruzan. Cada una se orienta de abajo (a) hacia arriba (b): (ux, uy), uy > 0, y
-- y' = (−uy, ux). Con Ma, Mb = momentos que los nodos ejercen sobre la barra (+ antihorario):
--   V = (Ma + Mb)/L + V0      V0 = cortante en el corte de las cargas de la barra como viga simple
--   N = F'b + cargas axiales sobre el corte
--   Q = V·uy + N·ux           (parte horizontal)     ΣQ = ΣH (fuerzas horizontales sobre el corte)
local LG = require("core.largo")
local Elem = require("core.elemento")
local E = require("core.esfuerzos")
local F = require("metodos.fuerzas")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"

local Fb = F.base
local num, par, limpio = Fb.num, Fb.par, Fb.limpio
local add, H, Pf, Ec, Tab = Fb.add, Fb.H, Fb.Pf, Fb.Ec, Fb.Tab

local abs, max, min = math.abs, math.max, math.min
local concat = table.concat

local R = { id = "cortante", nombre = "Condición de cortante" }
R.cortante = true

---------------------------------------------------------------------- pisos
-- niveles y de los nodos y, por cada franja, las barras que cruzan su medio
local function pisos(modelo)
  local nodos = modelo.nodos
  local x0, x1, ys = math.huge, -math.huge, {}
  local y0, y1 = math.huge, -math.huge
  for i, n in ipairs(nodos) do
    ys[i] = n.y
    x0, x1, y0, y1 = min(x0, n.x), max(x1, n.x), min(y0, n.y), max(y1, n.y)
  end
  local tol = 1e-6 * max(1, x1 - x0, y1 - y0)
  table.sort(ys)
  local niv = {}
  for _, y in ipairs(ys) do
    if not niv[1] or y - niv[#niv] > tol then niv[#niv + 1] = y end
  end
  local P = {}
  for k = 1, #niv - 1 do
    local p = { yi = niv[k], ys = niv[k + 1], H = niv[k + 1] - niv[k], ym = (niv[k] + niv[k + 1]) / 2,
      cols = {} }
    for e, b in ipairs(modelo.barras) do
      local a, c = nodos[b.ni].y, nodos[b.nj].y
      if min(a, c) < p.ym and max(a, c) > p.ym then p.cols[#p.cols + 1] = e end
    end
    P[k] = p
  end
  return P, tol
end

function R.aplica(modelo, res)
  if not res or not res.d or not res.barras or not modelo or #(modelo.barras or {}) == 0 then
    return false, "Primero hay que poder resolver la estructura."
  end
  for _, p in ipairs((pisos(modelo))) do
    if #p.cols > 0 then return true end
  end
  return false, "Ninguna barra cruza un piso: no hay cortante de piso (es una viga)."
end

---------------------------------------------------------------------- cargas
-- Carga repartida entre s0 y s1 (abscisas de la barra, de i a j): resultante y primer momento de w
local function tramo_w(q, L, s0, s1)
  local a, b = max(0, min(L, q.a or 0)), max(0, min(L, q.b or L))
  local u0, u1 = max(a, s0), min(b, s1)
  if b - a <= 1e-12 or u1 - u0 <= 1e-9 * L then return 0, 0 end
  local wa, wb = q.w1 or 0, q.w2 or q.w1 or 0
  local p0 = wa + (wb - wa) * (u0 - a) / (b - a)
  local p1 = wa + (wb - wa) * (u1 - a) / (b - a)
  local l = u1 - u0
  return (p0 + p1) / 2 * l, l * (p0 * (2 * u0 + u1) + p1 * (u0 + 2 * u1)) / 6
end

-- Barra que cruza el corte, orientada de abajo hacia arriba
local function columna(C, e, piso)
  local modelo, res = C.modelo, C.res
  local b, rb = modelo.barras[e], res.barras[e]
  local L, c, s, fl = rb.L, rb.c, rb.s, rb.fl
  local inv = s < 0
  local K = { e = e, b = b, rb = rb, L = L, inv = inv }
  K.na, K.nb = b.ni, b.nj
  if inv then K.na, K.nb = b.nj, b.ni end
  K.ux, K.uy = c, s
  if inv then K.ux, K.uy = -c, -s end
  if abs(K.ux) <= 1e-9 then K.ux, K.uy = 0, 1 end
  K.vertical = K.ux == 0
  local ya = modelo.nodos[K.na].y
  K.sc = (piso.ym - ya) / K.uy -- del pie al corte, a lo largo de la barra
  K.Ma, K.Mb = fl[3], fl[6]
  if inv then K.Ma, K.Mb = fl[6], fl[3] end
  K.Nb = fl[4]
  if inv then K.Nb = -fl[1] end

  -- cargas de la barra: perpendicular (y') y axial (x'); s desde el pie
  local lista, py, px, mo = {}, 0, 0, 0 -- py, px: lo que queda sobre el corte; mo: momento al pie
  local tol = 1e-9 * L
  for _, q in ipairs(b.cargas or {}) do
    if q.t == "M" then
      if (q.m or 0) ~= 0 then
        lista[#lista + 1] = { t = "M", m = q.m }
        mo = mo + q.m
      end
    elseif q.t == "m" then
      local m = (q.m or 0) * (max(0, min(L, q.b or L)) - max(0, min(L, q.a or 0)))
      if m ~= 0 then
        lista[#lista + 1] = { t = "M", m = m }
        mo = mo + m
      end
    elseif q.t == "P" or q.t == "w" then
      local gx, gy = Elem.dir_global(q.dir, c, s)
      local ky = -K.uy * gx + K.ux * gy
      local kx = K.ux * gx + K.uy * gy
      if abs(ky) <= 1e-12 then ky = 0 end
      if abs(kx) <= 1e-12 then kx = 0 end
      if q.t == "P" then
        local p = q.p or 0
        if p ~= 0 then
          local sa = max(0, min(L, q.a or 0))
          if inv then sa = L - sa end
          local arriba = sa > K.sc + tol
          if abs(sa - K.sc) <= tol then C.en_corte = true end
          lista[#lista + 1] = { t = "P", R = p * ky, s = sa }
          mo = mo + p * ky * sa
          if arriba then py, px = py + p * ky, px + p * kx end
        end
      else
        local W, S = tramo_w(q, L, 0, L)
        local Wa
        if inv then
          S = W * L - S
          Wa = tramo_w(q, L, 0, L - K.sc)
        else
          Wa = tramo_w(q, L, K.sc, L)
        end
        if W ~= 0 or S ~= 0 or Wa ~= 0 then
          lista[#lista + 1] = { t = "w", R = W * ky, S = S * ky, sobre = Wa * ky }
          mo = mo + S * ky
          py, px = py + Wa * ky, px + Wa * kx
        end
      end
    end
  end
  K.cargas, K.py, K.px, K.mo = lista, py, px, mo
  K.V0 = mo / L - py
  K.V = (K.Ma + K.Mb) / L + K.V0
  K.N = K.Nb + px
  K.Q = K.V * K.uy + K.N * K.ux
  return K
end

-- Fuerzas horizontales que actuan por encima del corte
local function horizontales(C, piso)
  local modelo, res = C.modelo, C.res
  local nodos = modelo.nodos
  local t, total = {}, 0
  local function mete(que, v)
    if abs(v) > 1e-9 * C.esc then
      t[#t + 1] = { que = que, v = v }
      total = total + v
    end
  end
  for i, n in ipairs(nodos) do
    if n.y > piso.ym then
      mete("Carga en nodo " .. i, n.carga and n.carga.fx or 0)
      local r, ap = res.reac[i], n.apoyo
      if r then mete((ap and ap.ux and "Apoyo del nodo " or "Resorte del nodo ") .. i, r.rx) end
    end
  end
  for e, b in ipairs(modelo.barras) do
    local rb = res.barras[e]
    local yi, yj = nodos[b.ni].y, nodos[b.nj].y
    if max(yi, yj) > piso.ym then
      local L, c, s = rb.L, rb.c, rb.s
      local s0, s1 = 0, L
      local cruza = min(yi, yj) < piso.ym
      if cruza then
        local sc = (piso.ym - yi) / (yj - yi) * L
        if yj > yi then s0 = sc else s1 = sc end
      end
      local suma = 0
      for _, q in ipairs(b.cargas or {}) do
        local gx = 0
        if q.t == "P" or q.t == "w" then gx = Elem.dir_global(q.dir, c, s) end
        if q.t == "P" and gx ~= 0 then
          local a = max(0, min(L, q.a or 0))
          local tol = 1e-9 * L
          if not cruza or (yj > yi and a > s0 + tol) or (yj < yi and a < s1 - tol) then
            suma = suma + (q.p or 0) * gx
          end
        elseif q.t == "w" and gx ~= 0 then
          suma = suma + tramo_w(q, L, s0, s1) * gx
        end
      end
      mete("Cargas de barra " .. e .. (cruza and " (sobre el corte)" or ""), suma)
    end
  end
  return t, total
end

---------------------------------------------------------------------- movimiento lateral
-- Base de los movimientos de los nodos con barras inextensibles y apoyos rigidos (nulidad)
local function mecanismos(modelo, res)
  local nn = #modelo.nodos
  local n = 2 * nn
  local filas = {}
  for e, b in ipairs(modelo.barras) do
    local rb = res.barras[e]
    local f = {}
    f[2 * b.ni - 1], f[2 * b.ni] = -rb.c, -rb.s
    f[2 * b.nj - 1], f[2 * b.nj] = rb.c, rb.s
    filas[#filas + 1] = f
  end
  for i, nd in ipairs(modelo.nodos) do
    local ap = nd.apoyo
    if ap and ap.ux then filas[#filas + 1] = { [2 * i - 1] = 1 } end
    if ap and ap.uy then filas[#filas + 1] = { [2 * i] = 1 } end
  end
  local piv, r = {}, 0 -- Gauss-Jordan
  for col = 1, n do
    local mejor, m = nil, 1e-8
    for i = r + 1, #filas do
      local v = abs(filas[i][col] or 0)
      if v > m then mejor, m = i, v end
    end
    if mejor then
      r = r + 1
      filas[r], filas[mejor] = filas[mejor], filas[r]
      local f = filas[r]
      local d = f[col]
      for k, v in pairs(f) do f[k] = v / d end
      for i = 1, #filas do
        local g = filas[i]
        local a = g[col]
        if i ~= r and a and a ~= 0 then
          for k, v in pairs(f) do g[k] = (g[k] or 0) - a * v end
          g[col] = 0
        end
      end
      piv[col] = r
    end
  end
  local base = {}
  for col = 1, n do
    if not piv[col] then
      local v = { [col] = 1 }
      for c2, i in pairs(piv) do v[c2] = -(filas[i][col] or 0) end
      base[#base + 1] = v
    end
  end
  return base
end

local function puede_moverse(C, piso, base)
  local nodos = C.modelo.nodos
  for _, K in ipairs(piso.K) do
    local ya, yb = nodos[K.na].y, nodos[K.nb].y
    for _, v in ipairs(base) do
      local ua, ub = v[2 * K.na - 1] or 0, v[2 * K.nb - 1] or 0
      if abs((ub - ua) * piso.H / (yb - ya)) > 1e-7 then return true end
    end
  end
  return false
end

---------------------------------------------------------------------- deriva
-- ux de la barra a la altura y (en un nodo, el del nodo)
local function ux_en(C, K, y, tol)
  local nodos, res = C.modelo.nodos, C.res
  if abs(nodos[K.na].y - y) <= tol then return res.d[K.na].ux end
  if abs(nodos[K.nb].y - y) <= tol then return res.d[K.nb].ux end
  local s = (y - nodos[K.na].y) / K.uy
  if K.inv then s = K.L - s end
  local _, _, _, _, v, u = E.eval(res, K.e, s)
  return u * K.rb.c - v * K.rb.s
end

---------------------------------------------------------------------- calculo
local function calcular(modelo, res, u)
  local C = { modelo = modelo, res = res, u = u }
  local P, tol = pisos(modelo)
  C.tol = tol
  -- escalas de fuerza, longitud y desplazamiento (para limpiar el ruido)
  local m, lm, dm = 1e-6, 1, 1e-12
  for e, b in ipairs(modelo.barras) do
    local rb = res.barras[e]
    local L, fl = rb.L, rb.fl
    lm = max(lm, L)
    m = max(m, abs(fl[1]), abs(fl[2]), abs(fl[4]), abs(fl[5]), abs(fl[3]) / L, abs(fl[6]) / L)
    for _, q in ipairs(b.cargas or {}) do
      if q.t == "P" then m = max(m, abs(q.p or 0))
      elseif q.t == "m" then m = max(m, abs(q.m or 0))
      elseif q.t == "w" then m = max(m, max(abs(q.w1 or 0), abs(q.w2 or q.w1 or 0)) * L) end
    end
  end
  for i in ipairs(modelo.nodos) do dm = max(dm, abs(res.d[i].ux), abs(res.d[i].uy)) end
  C.esc, C.lon, C.escd = m, lm, dm
  local base = mecanismos(modelo, res)
  C.pisos = {}
  for k, p in ipairs(P) do
    p.n = k
    p.K = {}
    for i, e in ipairs(p.cols) do p.K[i] = columna(C, e, p) end
    p.fuerzas, p.SH = horizontales(C, p)
    p.SQ = 0
    for _, K in ipairs(p.K) do p.SQ = p.SQ + K.Q end
    p.movil = puede_moverse(C, p, base)
    for _, K in ipairs(p.K) do
      K.ua, K.ub = ux_en(C, K, p.yi, tol), ux_en(C, K, p.ys, tol)
      K.D = K.ub - K.ua
    end
    if #p.K > 0 then C.pisos[#C.pisos + 1] = p end
  end
  C.niveles = P
  return C
end

---------------------------------------------------------------------- texto
local function fz(C, v) return num(limpio(v, C.esc) * C.u.F) end
local function fzp(C, v) return par(limpio(v, C.esc) * C.u.F) end
local function mo(C, v) return num(limpio(v, C.esc * C.lon) * C.u.F) end
local function mop(C, v) return par(limpio(v, C.esc * C.lon) * C.u.F) end
local function lon(C, v) return num(limpio(v, C.lon)) end
local function dz(C, v) return num(limpio(v, C.escd) * C.u.D) end

-- " + a" / " − a"
local function mas(C, v)
  v = limpio(v, C.esc)
  return (v < 0 and " − " or " + ") .. num(abs(v) * C.u.F)
end

local function nombre(K) return "Barra " .. K.e .. " (" .. K.na .. "-" .. K.nb .. ")" end

local function lista_barras(p)
  local t = {}
  for i, K in ipairs(p.K) do t[i] = tostring(K.e) end
  return concat(t, ", ")
end

local function cap_datos(C)
  local B = {}
  for _, b in ipairs(Rig.generar(C.modelo, C.res, C.u).caps[1].bloques()) do B[#B + 1] = b end
  return B
end

local function cap_pisos(C)
  local B = {}
  H(B, "La condición")
  Pf(B, "Se corta el pórtico por el medio de cada piso. El trozo de arriba cumple ΣFx = 0:")
  Ec(B, "ΣV = ΣH")
  Pf(B, "ΣV: parte horizontal de las fuerzas en las barras cortadas. ΣH: fuerzas horizontales sobre el corte.")
  Ec(B, "ΣV = Σ[(Mi + Mj)/H ± carga] = ΣH")
  Pf(B, "Mi, Mj: momentos de extremo de la columna, + antihorario (como en pendiente-deflexión).")
  Pf(B, "ΣH y ΣV son + hacia +X.")
  H(B, "Pisos")
  local filas, cols = {}, {}
  for i, p in ipairs(C.pisos) do
    filas[i] = { tostring(p.n), lon(C, p.yi), lon(C, p.ys), lon(C, p.H), lon(C, p.ym) }
    cols[i] = { tostring(p.n), lista_barras(p), p.movil and "sí" or "no" }
  end
  Tab(B, { "Piso", "y abajo", "y arriba", "H [" .. LG.u .. "]", "corte y" }, filas)
  Tab(B, { "Piso", "Barras cortadas", "Se desplaza" }, cols)
  Pf(B, "Se desplaza: sus nudos pueden moverse de lado con barras que no se alargan.")
  local alguno = false
  for _, p in ipairs(C.pisos) do alguno = alguno or p.movil end
  if not alguno then
    H(B, "Sin desplazamiento lateral")
    Pf(B, "La condición no hace falta para resolver: no hay Δ de piso desconocido.")
    Pf(B, "Se cumple igual y sirve para comprobar.")
  else
    Pf(B, "Donde se desplaza, ΣV = ΣH es la ecuación que falta para hallar Δ (pendiente-deflexión, Cross).")
    for _, p in ipairs(C.pisos) do
      if not p.movil then
        Pf(B, "En el piso " .. p.n .. " no hay Δ desconocido: allí solo comprueba.")
      end
    end
  end
  return B
end

local function cortante_columna(C, B, p, K)
  local u = C.u
  H(B, nombre(K))
  local largo = abs(K.L - p.H) > C.tol
  Ec(B, "Mi = " .. mo(C, K.Ma) .. " (nodo " .. K.na .. "), Mj = " .. mo(C, K.Mb)
    .. " (nodo " .. K.nb .. ") " .. u.uM)
  Ec(B, "L = " .. lon(C, K.L) .. " " .. LG.u)
  if largo and K.vertical then Pf(B, "La columna pasa de un piso: se divide por su L, no por H.") end
  if #K.cargas > 0 then
    Pf(B, "Carga de la barra: V0, su cortante en el corte como viga simple (perpendicular a la barra).")
    Ec(B, "el corte está a " .. lon(C, K.sc) .. " " .. LG.u .. " del nodo " .. K.na)
    local t = {}
    for _, q in ipairs(K.cargas) do
      if q.t == "M" then
        Ec(B, "par: " .. mo(C, q.m) .. " " .. u.uM)
        t[#t + 1] = mop(C, q.m)
      elseif q.t == "P" then
        Ec(B, "puntual: " .. fz(C, q.R) .. " " .. u.uF .. " a " .. lon(C, q.s) .. " " .. LG.u)
        t[#t + 1] = fzp(C, q.R) .. "·" .. lon(C, q.s)
      else
        Ec(B, "repartida: total " .. fz(C, q.R) .. " " .. u.uF .. ", momento al pie " .. mo(C, q.S) .. " " .. u.uM)
        Ec(B, "sobre el corte: " .. fz(C, q.sobre) .. " " .. u.uF)
        t[#t + 1] = mop(C, q.S)
      end
    end
    Pf(B, "Fuerzas + hacia la izquierda al mirar del pie a la cabeza.")
    local suma = concat(t, " + ")
    if #t > 1 then suma = "(" .. suma .. ")" end
    Ec(B, "V0 = " .. suma .. "/" .. lon(C, K.L) .. " − " .. fzp(C, K.py))
    Ec(B, "V0 = " .. fz(C, K.V0) .. " " .. u.uF)
  end
  Ec(B, "V = (Mi + Mj)/L" .. (#K.cargas > 0 and " + V0" or ""))
  Ec(B, "V = (" .. mo(C, K.Ma) .. " + " .. mop(C, K.Mb) .. ")/" .. lon(C, K.L)
    .. (#K.cargas > 0 and mas(C, K.V0) or "") .. " = " .. fz(C, K.V) .. " " .. u.uF)
  if not K.vertical then
    Pf(B, "Barra inclinada: también su axial N tiene parte horizontal.")
    if limpio(K.px, C.esc) ~= 0 then
      Ec(B, "N = N en la cabeza" .. mas(C, K.px) .. " (cargas axiales sobre el corte)")
      Ec(B, "N = " .. fz(C, K.Nb) .. mas(C, K.px) .. " = " .. fz(C, K.N) .. " " .. u.uF)
    else
      Ec(B, "N = " .. fz(C, K.N) .. " " .. u.uF .. " (+ tracción)")
    end
    Ec(B, "componentes: horizontal " .. num(limpio(K.ux, 1)) .. ", vertical " .. num(limpio(K.uy, 1)))
    Ec(B, "Vh = V·vert + N·horiz")
    Ec(B, "Vh = " .. fzp(C, K.V) .. "·" .. num(limpio(K.uy, 1)) .. " + " .. fzp(C, K.N) .. "·"
      .. par(limpio(K.ux, 1)) .. " = " .. fz(C, K.Q) .. " " .. u.uF)
  end
end

local function cap_piso(C, p)
  local B, u = {}, C.u
  H(B, "Piso " .. p.n .. ": corte en y = " .. lon(C, p.ym) .. " " .. LG.u)
  Ec(B, "H = " .. lon(C, p.H) .. " " .. LG.u .. ", barras " .. lista_barras(p))
  H(B, "Fuerzas horizontales sobre el corte")
  if #p.fuerzas == 0 then
    Pf(B, "No hay.")
    Ec(B, "ΣH = 0")
  else
    local filas, t = {}, {}
    for i, f in ipairs(p.fuerzas) do
      filas[i] = { f.que, fz(C, f.v) }
      t[i] = fzp(C, f.v)
    end
    Tab(B, { "Fuerza", "Fx [" .. u.uF .. "]" }, filas)
    Ec(B, "ΣH = " .. (#t > 1 and concat(t, " + ") .. " = " or "") .. fz(C, p.SH) .. " " .. u.uF)
  end
  if C.en_corte then Pf(B, "Una puntual justo en el corte se deja debajo de él.") end
  for _, K in ipairs(p.K) do cortante_columna(C, B, p, K) end
  H(B, "ΣV = ΣH")
  local t, simple = {}, true
  for i, K in ipairs(p.K) do
    if K.vertical then
      local s = "(" .. mo(C, K.Ma) .. " + " .. mop(C, K.Mb) .. ")/" .. lon(C, K.L)
      if #K.cargas > 0 then s = "[" .. s .. mas(C, K.V0) .. "]" end
      t[i] = s
    else
      simple = false
      t[i] = fzp(C, K.Q)
    end
  end
  Ec(B, simple and "ΣV = Σ[(Mi + Mj)/L ± carga]" or "ΣV = ΣVh")
  Ec(B, "ΣV = " .. concat(t, " + "))
  Ec(B, "ΣV = " .. fz(C, p.SQ) .. " " .. u.uF)
  Ec(B, "ΣH = " .. fz(C, p.SH) .. " " .. u.uF)
  local bien = abs(p.SQ - p.SH) <= 1e-6 * C.esc
  add(B, bien and "ok" or "mal", bien and "Se cumple ΣV = ΣH." or "NO se cumple ΣV = ΣH.")
  return B
end

local function cap_deriva(C)
  local B, u = {}, C.u
  Pf(B, "Δ: desplazamiento horizontal arriba menos abajo de cada piso, en cada barra cortada (+ hacia +X).")
  for i = #C.pisos, 1, -1 do
    local p = C.pisos[i]
    H(B, "Piso " .. p.n .. ", H = " .. lon(C, p.H) .. " " .. LG.u)
    local filas, D = {}, 0
    for j, K in ipairs(p.K) do
      filas[j] = { tostring(K.e), dz(C, K.ua), dz(C, K.ub), dz(C, K.D),
        num(limpio(K.D, C.escd) / p.H) }
      if abs(K.D) > abs(D) * (1 + 1e-9) then D = K.D end
    end
    Tab(B, { "Barra", "ux abajo", "ux arriba", "Δ [" .. u.uD .. "]", "Δ/H" }, filas)
    D = limpio(D, C.escd)
    Ec(B, "mayor Δ = " .. dz(C, D) .. " " .. u.uD)
    if D ~= 0 then
      Ec(B, "Δ/H = 1/" .. num(p.H / abs(D)))
    else
      Ec(B, "Δ/H = 0")
    end
  end
  Pf(B, "ux en " .. u.uD .. ". Son los desplazamientos de la solución (con deformación axial).")
  return B
end

local function cap_comprob(C)
  local B, u = {}, C.u
  local bien = true
  local filas = {}
  for i = #C.pisos, 1, -1 do
    local p = C.pisos[i]
    local dia = 0
    for _, K in ipairs(p.K) do
      -- justo por encima del corte, de core.esfuerzos
      local s = K.sc + 1e-9 * K.L
      if K.inv then s = K.L - s end
      local N, V = E.eval(C.res, K.e, s)
      local Q = V * K.uy + N * K.ux
      if abs(Q - K.Q) > 1e-5 * C.esc then bien = false end
      dia = dia + Q
    end
    if abs(dia - p.SH) > 1e-5 * C.esc or abs(p.SQ - p.SH) > 1e-6 * C.esc then bien = false end
    filas[#filas + 1] = { tostring(p.n), fz(C, p.SQ), fz(C, dia), fz(C, p.SH) }
  end
  Tab(B, { "Piso", "ΣV momentos", "ΣV diagrama", "ΣH" }, filas)
  Pf(B, "Fuerzas en " .. u.uF .. ". Diagrama: N y V que dibuja la app, en el corte.")
  add(B, bien and "ok" or "mal", bien and "Coincide con la solución en todos los pisos."
    or "NO coincide con la solución.")
  return B
end

---------------------------------------------------------------------- API
function R.generar(modelo, res, u)
  local C = calcular(modelo, res, u)
  local caps = {}
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn() end }
  end
  cap("Datos", function() return cap_datos(C) end)
  cap("Pisos", function() return cap_pisos(C) end)
  for i = #C.pisos, 1, -1 do
    local p = C.pisos[i]
    cap("Piso " .. p.n, function() return cap_piso(C, p) end)
  end
  cap("Deriva de piso", function() return cap_deriva(C) end)
  cap("Comprobación", function() return cap_comprob(C) end)
  return { metodo = R.nombre, caps = caps }
end

R.base = { calcular = calcular }

return R
