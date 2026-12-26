-- metodos/pendiente.lua: memoria de calculo del metodo de pendiente-deflexion
-- (contrato: docs/memoria.md §1, §2, §5 y §7). Sin interfaz: devuelve capitulos y bloques.
-- Hipotesis: las barras no cambian de longitud. Incognitas: giros de nudo θ y desplazamientos
-- independientes Δ. Momentos de extremo antihorarios positivos (los fl[3], fl[6] del nucleo).
local LG = require("core.largo")
local S = require("core.solver")
local Elem = require("core.elemento")
local LA = require("core.linalg")

local R = { id = "pendiente", nombre = "Pendiente-deflexión" }

local abs, floor, max, log10 = math.abs, math.floor, math.max, math.log10
local format, concat = string.format, table.concat

local MAX_INC = 12
local TOL = 1e-6      -- tolerancia relativa de las comprobaciones
local RUIDO = 1e-9    -- |v| <= RUIDO*escala se muestra 0
local TOLG = 1e-8     -- pivote nulo en las condiciones de longitud (coeficientes = cos, sen)

---------------------------------------------------------------------- formato
-- 5 cifras significativas, sin ceros de cola; cientifica si |v| < 1e-3 o >= 1e6.
local function num(v)
  if v ~= v or v == math.huge or v == -math.huge then return "?" end
  if v == 0 then return "0" end
  local a = abs(v)
  if a < 1e-3 or a >= 999999.5 then
    local m, ex = format("%.4e", v):match("^(.-)e(.*)$")
    m = m:gsub("0+$", ""):gsub("%.$", "")
    return m .. "e" .. tostring(tonumber(ex))
  end
  local dec = max(0, 4 - floor(log10(a)))
  local s = format("%." .. dec .. "f", v)
  if dec > 0 then s = s:gsub("0+$", ""):gsub("%.$", "") end
  return s
end

local function limpio(v, esc)
  if abs(v) <= RUIDO * esc then return 0 end
  return v
end

-- Numero entre parentesis si es negativo (para sustituciones).
local function par(v)
  local s = num(v)
  if s:sub(1, 1) == "-" then return "(" .. s .. ")" end
  return s
end

---------------------------------------------------------------------- bloques
local function add(B, t, s) B[#B + 1] = { t = t, s = s } end
local function H(B, s) add(B, "h", s) end
local function Pf(B, s) add(B, "p", s) end
local function Ec(B, s) add(B, "ec", s) end
local function Tab(B, cab, filas) B[#B + 1] = { t = "tab", cab = cab, filas = filas } end

local function Mat(B, s, u, fil, col, m)
  B[#B + 1] = { t = "mat", s = s, u = u, fil = fil, col = col, m = m }
end

---------------------------------------------------------------------- expresiones lineales
-- x = { c = constante, [k] = coeficiente de la incognita k (1..n) }
local function lin(n, c)
  local x = { c = c or 0 }
  for k = 1, n do x[k] = 0 end
  return x
end

local function sumar(x, y, f)
  f = f or 1
  x.c = x.c + f * y.c
  for k = 1, #x do x[k] = x[k] + f * y[k] end
  return x
end

local function valor(x, q)
  local v = x.c
  for k = 1, #x do v = v + x[k] * q[k] end
  return v
end

-- Une terminos ya formateados: { {v, etiqueta|nil}, ... } -> "−30 + 5·θ2 − 2·Δ1".
local function unir(ts)
  local s
  for _, t in ipairs(ts) do
    local v, et = t[1], t[2]
    if v ~= 0 then
      local n = num(abs(v))
      if et then n = (n == "1") and et or (n .. "·" .. et) end
      if not s then s = (v < 0 and "−" or "") .. n
      else s = s .. (v < 0 and " − " or " + ") .. n end
    end
  end
  return s or "0"
end

-- Texto de una expresion lineal multiplicada por f. 'sinc' omite la constante.
local function texto(x, etq, f, escC, sinc)
  local esc = 0
  for k = 1, #x do esc = max(esc, abs(x[k])) end
  local ts = {}
  if not sinc then ts[1] = { limpio(x.c, escC or abs(x.c)) * f } end
  for k = 1, #x do ts[#ts + 1] = { limpio(x[k], esc) * f, etq[k] } end
  return unir(ts)
end

---------------------------------------------------------------------- cinematica
local function eps_barra(b)
  local e = 0
  for _, q in ipairs(b.cargas or {}) do
    if q.t == "T" then e = e + (Elem.termica(q)) end
  end
  return e
end

-- Condiciones de longitud: (uj−ui)·cos + (vj−vi)·sen = α·Δu·L, con los apoyos conocidos.
-- Devuelve k = { sis, nodos_th, m, dg[m], Z[g] = {..m}, dp[g], n, nth } o nil, motivo.
local function cinematica(modelo)
  local sis, err = S.sistema(modelo)
  if not sis then return nil, err.msg end
  local nn = sis.nn
  local hay = false
  for e = 1, sis.nb do
    if not (sis.geo[e].ri and sis.geo[e].rj) then hay = true end
  end
  if not hay then
    return nil, "No hay barras con momentos (es una cercha): el método no aplica."
  end

  -- columnas: traslaciones libres; primero las que conviene despejar (v, nodos altos)
  local cols = {}
  for k = 2, 1, -1 do
    for i = nn, 1, -1 do
      local g = 3 * (i - 1) + k
      if sis.tg[g] == 1 then cols[#cols + 1] = g end
    end
  end
  local nc, colde = #cols, {}
  for j = 1, nc do colde[cols[j]] = j end
  local filas, escb, hayT, hayA = {}, 0, false, false
  for e, b in ipairs(modelo.barras) do
    local g = sis.geo[e]
    local r = { b = 0, e = e }
    for j = 1, nc do r[j] = 0 end
    local eps = eps_barra(b)
    if eps ~= 0 then hayT = true end
    r.b = eps * g.L
    escb = max(escb, abs(r.b))
    local dofs = { { 3 * b.ni - 2, -g.c }, { 3 * b.ni - 1, -g.s }, { 3 * b.nj - 2, g.c }, { 3 * b.nj - 1, g.s } }
    for _, t in ipairs(dofs) do
      local gg, a = t[1], t[2]
      if colde[gg] then r[colde[gg]] = r[colde[gg]] + a
      elseif sis.presc[gg] ~= 0 then
        hayA = true
        r.b = r.b - a * sis.presc[gg]
        escb = max(escb, abs(a * sis.presc[gg]))
      end
    end
    filas[e] = r
  end

  -- Gauss-Jordan
  local piv, nr = {}, 0
  for j = 1, nc do
    local p, pv = nil, TOLG
    for i = nr + 1, #filas do
      if abs(filas[i][j]) > pv then p, pv = i, abs(filas[i][j]) end
    end
    if p then
      nr = nr + 1
      filas[nr], filas[p] = filas[p], filas[nr]
      local rk = filas[nr]
      local d = rk[j]
      for c = 1, nc do rk[c] = rk[c] / d end
      rk.b = rk.b / d
      for i = 1, #filas do
        local ri = filas[i]
        local f = ri[j]
        if i ~= nr and f ~= 0 then
          for c = 1, nc do ri[c] = ri[c] - f * rk[c] end
          ri.b = ri.b - f * rk.b
          ri[j] = 0
        end
      end
      piv[j] = nr
    end
  end
  for i = nr + 1, #filas do
    if abs(filas[i].b) > 1e-7 * escb + 1e-13 then
      local que = (hayT and hayA) and "la temperatura uniforme (Δu) y los asentamientos exigen"
        or (hayT and "la temperatura uniforme (Δu) exige" or "los asentamientos exigen")
      return nil, "Las barras no cambian de longitud en este método, pero " .. que
        .. " que cambie la barra " .. filas[i].e .. " (alargamiento impedido). Use Rigidez."
    end
  end

  local K = { sis = sis, th = {}, idth = {}, dg = {}, Z = {}, dp = {} }
  for i = 1, nn do
    if sis.tg[3 * i] == 1 then
      K.th[#K.th + 1] = i
      K.idth[i] = #K.th
    end
  end
  -- Δ: traslaciones sin pivote, horizontales y de nodo menor primero
  local libres = {}
  for j = nc, 1, -1 do
    if not piv[j] then libres[#libres + 1] = j end
  end
  local m = #libres
  K.m, K.nth = m, #K.th
  K.n = K.nth + m
  for i = 1, nn do
    for c = 1, 2 do
      local g = 3 * (i - 1) + c
      local z = {}
      for k = 1, m do z[k] = 0 end
      K.Z[g], K.dp[g] = z, 0
      if sis.tg[g] == 2 then K.dp[g] = sis.presc[g] end
    end
  end
  for k = 1, m do
    local g = cols[libres[k]]
    K.Z[g][k] = 1
    K.dg[k] = g
  end
  for j, i in pairs(piv) do
    local g, r = cols[j], filas[i]
    K.dp[g] = limpio(r.b, max(escb, abs(r.b)))
    for k = 1, m do K.Z[g][k] = limpio(-r[libres[k]], 1) end
  end
  return K
end

---------------------------------------------------------------------- contexto
-- Saltos de las cargas puntuales aplicadas justo en un extremo (a = 0 o a = L). Los diagramas
-- dan el valor hacia dentro de la barra, y aqui se sigue el mismo convenio.
local function saltos(b, g)
  local s = { Ni = 0, Vi = 0, Mi = 0, Nj = 0, Vj = 0, Mj = 0 }
  for _, q in ipairs(b.cargas or {}) do
    local fin = q.a and ((q.a <= 1e-9 * g.L and "i") or (q.a >= g.L * (1 - 1e-9) and "j"))
    if fin and q.t == "P" then
      local kx, ky = Elem.comp_local(q.dir, g.c, g.s)
      local f = fin == "i" and 1 or -1
      s["N" .. fin] = s["N" .. fin] - f * (q.p or 0) * kx
      s["V" .. fin] = s["V" .. fin] + f * (q.p or 0) * ky
    elseif fin and q.t == "M" then
      local f = fin == "i" and -1 or 1
      s["M" .. fin] = s["M" .. fin] + f * (q.m or 0)
    end
  end
  return s
end

local function gdl_barra(b)
  local bi, bj = 3 * (b.ni - 1), 3 * (b.nj - 1)
  return { bi + 1, bi + 2, bi + 3, bj + 1, bj + 2, bj + 3 }
end

local function nombre_tras(g)
  local i = floor((g - 1) / 3) + 1
  return (g - 3 * (i - 1) == 1 and "u" or "v") .. i
end

local function nom_m(C, i, j)
  i, j = C.nodo[i], C.nodo[j]
  if C.nmax > 9 then return "M" .. i .. "-" .. j end
  return "M" .. i .. j
end

-- Sistema A·q = b y, por cada ecuacion, los terminos que la forman.
local function ensamblar(C)
  local modelo, K, sis = C.modelo, C.K, C.sis
  local n, nth, m = K.n, K.nth, K.m
  local et = {}
  for k = 1, nth do et[k] = "θ" .. C.nodo[K.th[k]] end
  for k = 1, m do et[nth + k] = "Δ" .. k end
  C.et = et

  -- desplazamiento (traslacion) g en funcion de las incognitas
  local function tras(g)
    local x = lin(n, K.dp[g])
    for k = 1, m do x[nth + k] = K.Z[g][k] end
    return x
  end
  local function giro(i)
    local x = lin(n)
    if K.idth[i] then x[K.idth[i]] = 1
    elseif sis.tg[3 * i] == 2 then x.c = sis.presc[3 * i] end
    return x
  end
  C.tras = tras

  C.el = {}
  for e, b in ipairs(modelo.barras) do
    local g = sis.geo[e]
    local Em, Am, Im = Elem.props(b, g.L)
    local k0 = Elem.rigidez(Em, Am, Im, g.L)
    local f0 = Elem.empotramiento(b, g.L, g.c, g.s)
    local kc, fc = Elem.condensar(k0, f0, g.ri, g.rj)
    local _, fs = Elem.condensar(k0, f0, true, true) -- cargas sobre la viga simple
    local el = { b = b, g = g, EI = Em * Im, f0 = f0, kc = kc, fc = fc, fs = fs, idx = gdl_barra(b) }
    -- ψ = [−sen·(uj−ui) + cos·(vj−vi)]/L
    local psi = lin(n)
    sumar(psi, tras(el.idx[1]), g.s / g.L)
    sumar(psi, tras(el.idx[2]), -g.c / g.L)
    sumar(psi, tras(el.idx[4]), -g.s / g.L)
    sumar(psi, tras(el.idx[5]), g.c / g.L)
    local escP = 0
    for k = 1, n do escP = max(escP, abs(psi[k])) end
    for k = 1, n do psi[k] = limpio(psi[k], max(escP, 1 / g.L)) end
    el.psi = psi
    local ti, tj = giro(b.ni), giro(b.nj)
    for _, fin in ipairs({ 3, 6 }) do
      local rig = fin == 3 and g.ri or (fin == 6 and g.rj)
      local x = lin(n, fc[fin])
      if not rig then
        local a, c = kc[fin][3], kc[fin][6]
        sumar(x, ti, a)
        sumar(x, tj, c)
        sumar(x, psi, -(a + c))
      else
        x.c = 0
      end
      if fin == 3 then el.Mi = x else el.Mj = x end
    end
    C.el[e] = el
  end

  local ecs = {}
  -- equilibrio de momentos en cada nudo con giro incognita
  for k = 1, nth do
    local i = K.th[k]
    local ec = { nodo = i, terminos = {}, total = lin(n) }
    local function termino(nombre, x, tipo)
      ec.terminos[#ec.terminos + 1] = { nombre = nombre, x = x, tipo = tipo }
      sumar(ec.total, x)
    end
    for e, b in ipairs(modelo.barras) do
      local el = C.el[e]
      if b.ni == i and not el.g.ri then termino(nom_m(C, b.ni, b.nj), el.Mi, "M") end
      if b.nj == i and not el.g.rj then termino(nom_m(C, b.nj, b.ni), el.Mj, "M") end
    end
    local kr = sis.kres[3 * i]
    if kr > 0 then
      local x = lin(n)
      x[k] = kr
      termino("kr·θ" .. i, x, "resorte")
    end
    local M = sis.carga[3 * i]
    if M ~= 0 then termino("momento aplicado", lin(n, -M), "carga") end
    ecs[k] = ec
  end
  -- trabajo virtual del mecanismo Δk = 1
  for d = 1, m do
    local ec = { delta = d, terminos = {}, total = lin(n) }
    local function termino(nombre, x, tipo, extra)
      local t = { nombre = nombre, x = x, tipo = tipo }
      if extra then for kk, v in pairs(extra) do t[kk] = v end end
      ec.terminos[#ec.terminos + 1] = t
      sumar(ec.total, x)
    end
    for e, b in ipairs(modelo.barras) do
      local el = C.el[e]
      local psik = el.psi[nth + d]
      if psik ~= 0 and not (el.g.ri and el.g.rj) then
        local x = sumar(sumar(lin(n), el.Mi, -psik), el.Mj, -psik)
        local nom = {}
        if not el.g.ri then nom[#nom + 1] = nom_m(C, b.ni, b.nj) end
        if not el.g.rj then nom[#nom + 1] = nom_m(C, b.nj, b.ni) end
        termino(concat(nom, " + "), x, "barra", { e = e, psik = psik })
      end
      -- trabajo de las cargas de la barra (reacciones de viga simple cambiadas de signo)
      local fg = Elem.a_global(el.fs, el.g.c, el.g.s)
      local w, esc = 0, 0
      for a = 1, 6 do
        if a ~= 3 and a ~= 6 then
          local t = fg[a] * K.Z[el.idx[a]][d]
          w, esc = w + t, esc + abs(fg[a])
        end
      end
      if abs(w) > RUIDO * esc then termino("cargas en barra " .. e, lin(n, w), "cargabarra", { e = e }) end
    end
    for i = 1, sis.nn do
      for c = 1, 2 do
        local g = 3 * (i - 1) + c
        local z = K.Z[g][d]
        if z ~= 0 then
          if sis.carga[g] ~= 0 then
            termino("carga F" .. (c == 1 and "x" or "y") .. " nodo " .. i, lin(n, -sis.carga[g] * z), "carga",
              { P = sis.carga[g], z = z })
          end
          if sis.kres[g] > 0 then
            local x = sumar(lin(n), tras(g), sis.kres[g] * z)
            termino("resorte " .. nombre_tras(g), x, "resorte", { kr = sis.kres[g], z = z, g = g })
          end
        end
      end
    end
    ecs[nth + d] = ec
  end
  C.ecs = ecs

  local A, bb = {}, {}
  for r = 1, n do
    A[r] = {}
    for c = 1, n do A[r][c] = ecs[r].total[c] end
    bb[r] = -ecs[r].total.c
  end
  C.A, C.b = A, bb
  C.q = assert(LA.solve(A, bb, n, false), "sistema singular")
end

-- Momentos de extremo, reacciones de momento y, donde el equilibrio nodal lo permite, N y R.
-- C.mom[e] = {Mij, Mji}, si existe, sustituye a los momentos exactos (metodos iterativos).
local function fuerzas(C)
  local modelo, sis, K, q = C.modelo, C.sis, C.K, C.q
  local eq = assert(S.equilibrio(modelo))
  local esc = 1e-6
  for e = 1, sis.nb do
    local el = C.el[e]
    local mo = C.mom and C.mom[e]
    el.mij = mo and mo[1] or (el.g.ri and 0 or valor(el.Mi, q))
    el.mji = mo and mo[2] or (el.g.rj and 0 or valor(el.Mj, q))
    esc = max(esc, abs(el.mij), abs(el.mji))
    for a = 1, 6 do esc = max(esc, abs(el.f0[a]), abs(el.fs[a])) end
  end
  for g = 1, sis.ng do esc = max(esc, abs(sis.carga[g])) end
  local d = {}
  for g = 1, sis.ng do
    local i = floor((g - 1) / 3) + 1
    local c = g - 3 * (i - 1)
    if c < 3 then d[g] = valor(C.tras(g), q)
    elseif K.idth[i] then d[g] = q[K.idth[i]]
    else d[g] = sis.tg[g] == 2 and sis.presc[g] or 0 end
    if sis.kres[g] > 0 then esc = max(esc, abs(sis.kres[g] * d[g])) end
  end
  C.d = d

  -- cortantes (convenio de fl: fuerzas del nodo sobre la barra)
  for e = 1, sis.nb do
    local el = C.el[e]
    local V = (el.mij + el.mji) / el.g.L
    el.sal = saltos(el.b, el.g)
    el.Vi = el.fs[2] + V + el.sal.Vi       -- V interno en i
    el.Vj = -(el.fs[5] - V) + el.sal.Vj    -- V interno en j
    esc = max(esc, abs(el.Vi), abs(el.Vj))
  end

  -- equilibrio de traslacion de los nodos: incognitas N y reacciones de apoyos rigidos
  local rows, rhs = {}, {}
  local col = {}
  local nx = 0
  for e = 1, sis.nb do nx = nx + 1; col[nx] = { eq.colb[e][1], e = e } end
  for i = 1, sis.nn do
    for c = 1, 2 do
      if eq.colr[i][c] > 0 and sis.tg[3 * (i - 1) + c] == 2 then
        nx = nx + 1; col[nx] = { eq.colr[i][c], g = 3 * (i - 1) + c }
      end
    end
  end
  local cargab = {}
  for g = 1, sis.ng do cargab[g] = 0 end
  for e = 1, sis.nb do
    local el = C.el[e]
    local fg = Elem.a_global(el.fs, el.g.c, el.g.s)
    for a = 1, 6 do cargab[el.idx[a]] = cargab[el.idx[a]] + fg[a] end
  end
  for i = 1, sis.nn do
    for c = 1, 2 do
      local r = eq.fila[i][c]
      local g = 3 * (i - 1) + c
      local Br = eq.B[r]
      local v = sis.carga[g] - cargab[g]
      for e = 1, sis.nb do
        local cb, el = eq.colb[e], C.el[e]
        if cb[2] > 0 then v = v + Br[cb[2]] * el.mij end
        if cb[3] > 0 then v = v + Br[cb[3]] * el.mji end
      end
      if sis.kres[g] > 0 then v = v - sis.kres[g] * d[g] end
      local row = {}
      for j = 1, nx do row[j] = Br[col[j][1]] end
      rows[#rows + 1], rhs[#rhs + 1] = row, -v
    end
  end
  -- Gauss-Jordan; una incognita esta determinada si su fila no depende de las libres
  local piv, nr = {}, 0
  for j = 1, nx do
    local p, pv = nil, TOLG
    for i = nr + 1, #rows do
      if abs(rows[i][j]) > pv then p, pv = i, abs(rows[i][j]) end
    end
    if p then
      nr = nr + 1
      rows[nr], rows[p] = rows[p], rows[nr]
      rhs[nr], rhs[p] = rhs[p], rhs[nr]
      local rk = rows[nr]
      local dv = rk[j]
      for c = 1, nx do rk[c] = rk[c] / dv end
      rhs[nr] = rhs[nr] / dv
      for i = 1, #rows do
        local f = rows[i][j]
        if i ~= nr and f ~= 0 then
          for c = 1, nx do rows[i][c] = rows[i][c] - f * rk[c] end
          rhs[i] = rhs[i] - f * rhs[nr]
          rows[i][j] = 0
        end
      end
      piv[j] = nr
    end
  end
  local resid = 0
  for i = nr + 1, #rows do resid = max(resid, abs(rhs[i])) end
  C.resid_n = resid
  local N, Rf, falta = {}, {}, false
  for j = 1, nx do
    local ok = piv[j] ~= nil
    if ok then
      for c = 1, nx do
        if not piv[c] and abs(rows[piv[j]][c]) > TOLG then ok = false end
      end
    end
    local x = ok and rhs[piv[j]] or nil
    if not ok then falta = true end
    if col[j].e then N[col[j].e] = x
    else Rf[col[j].g] = x end
    if x then esc = max(esc, abs(x)) end
  end
  C.falta = falta
  for e = 1, sis.nb do
    local el = C.el[e]
    if N[e] then el.Ni, el.Nj = N[e] - el.fs[1] + el.sal.Ni, N[e] + el.fs[4] + el.sal.Nj end
  end

  -- reacciones: false = no determinada solo con equilibrio
  local reac = {}
  for i = 1, sis.nn do
    local r, hay = {}, false
    for c = 1, 3 do
      local g = 3 * (i - 1) + c
      if sis.tg[g] == 2 then
        hay = true
        if c < 3 then
          r[c] = Rf[g] or false
        else
          local s = -sis.carga[g]
          for e, b in ipairs(modelo.barras) do
            if b.ni == i then s = s + C.el[e].mij end
            if b.nj == i then s = s + C.el[e].mji end
          end
          r[c] = s
          esc = max(esc, abs(s))
        end
      elseif sis.tg[g] == 1 and sis.kres[g] > 0 then
        hay, r[c] = true, -sis.kres[g] * d[g]
      end
    end
    if hay then reac[i] = r end
  end
  C.reac = reac
  C.esc = esc
end

-- info (facultativo): el de reducir, para rotular nodos y barras con sus numeros originales
local function contexto(modelo, res, u, info)
  local C
  return function()
    if C then return C end
    local K = assert(cinematica(modelo))
    local c = { modelo = modelo, res = res, u = u, K = K, sis = K.sis, nodo = {}, barra = {}, nmax = 0 }
    for i = 1, #modelo.nodos do
      c.nodo[i] = info and info.nodo[i] or i
      c.nmax = max(c.nmax, c.nodo[i])
    end
    for e = 1, #modelo.barras do c.barra[e] = info and info.mapa[e] or e end
    ensamblar(c)
    fuerzas(c)
    C = c
    return C
  end
end

-- Escala de las incognitas, para anular ruido al mostrarlas.
local function esc_q(C)
  local m, dmax = 0, 0
  for k = 1, C.K.n do
    m = max(m, abs(C.q[k]))
    dmax = max(dmax, abs(C.A[k][k]))
  end
  if dmax > 0 then m = max(m, 1e-3 * C.esc / dmax) end
  return m
end

---------------------------------------------------------------------- 1. datos
local function texto_carga(q, L, u)
  local ejes = { GY = "Y", GX = "X", L = "y local", LX = "x local" }
  local dir = ejes[q.dir or "GY"]
  if q.t == "P" then
    return "Puntual " .. num((q.p or 0) * u.F) .. " " .. u.uF .. " según " .. dir .. ", a = " .. num(q.a) .. " " .. LG.u .. "."
  elseif q.t == "M" then
    return "Momento " .. num((q.m or 0) * u.F) .. " " .. u.uM .. ", a = " .. num(q.a) .. " " .. LG.u .. "."
  elseif q.t == "m" then
    return "Momento repartido " .. num((q.m or 0) * u.F) .. " " .. u.uM .. "/" .. LG.u .. ", de " .. num(q.a or 0) .. " a "
      .. num(q.b or L) .. " " .. LG.u .. "."
  elseif q.t == "w" then
    local w1, w2 = q.w1 or 0, q.w2 or q.w1 or 0
    local s = "Distribuida " .. num(w1 * u.F)
    if w2 ~= w1 then s = s .. " a " .. num(w2 * u.F) end
    return s .. " " .. u.uF .. "/" .. LG.u .. " según " .. dir .. ", de " .. num(q.a or 0) .. " a " .. num(q.b or L) .. " " .. LG.u .. "."
  end
  if q.err then
    return "Error de fabricación: ε = δ/L = " .. num(q.du) .. "."
  end
  local s = "Térmica: Δu = " .. num(q.du or 0) .. " " .. LG.T
  if (q.dg or 0) ~= 0 then s = s .. ", Δg = " .. num(q.dg) .. " " .. LG.T .. ", h = " .. num(q.h) .. " " .. LG.u end
  return s .. ", α = " .. num(q.alfa or 1.2e-5) .. "."
end

local function cap_datos(C)
  local modelo, sis, u = C.modelo, C.sis, C.u
  local B = {}
  Pf(B, "Hipótesis del método: las barras no cambian de longitud. Por eso difiere un poco de la rigidez matricial.")
  Pf(B, "Positivo: X a la derecha, Y arriba, giros y momentos antihorarios.")
  H(B, "Nodos")
  local filas = {}
  for i, n in ipairs(modelo.nodos) do filas[i] = { tostring(i), num(n.x), num(n.y) } end
  Tab(B, { "Nodo", "x [" .. LG.u .. "]", "y [" .. LG.u .. "]" }, filas)
  H(B, "Barras")
  filas = {}
  for e, b in ipairs(modelo.barras) do
    local el = C.el[e]
    local g = el.g
    filas[e] = { tostring(e), b.ni .. "-" .. b.nj, num(g.L),
      (g.ri and g.rj) and "-" or num(el.EI * u.F),
      (g.ri and g.rj) and "i, j" or (g.ri and "i") or (g.rj and "j") or "no" }
  end
  Tab(B, { "Barra", "i-j", "L [" .. LG.u .. "]", "EI", "Rótulas" }, filas)
  Pf(B, "EI en " .. u.uF .. "·" .. LG.u .. "².")
  H(B, "Apoyos")
  for i, n in ipairs(modelo.nodos) do
    if n.apoyo then
      local t = {}
      for k, nom in ipairs({ "u", "v", "θ" }) do
        local g = 3 * (i - 1) + k
        if sis.tg[g] == 2 then
          t[#t + 1] = nom .. " = " .. num(sis.presc[g])
        elseif sis.kres[g] > 0 then
          t[#t + 1] = "resorte en " .. nom .. " = " .. num(sis.kres[g] * u.F)
            .. " " .. (k == 3 and (u.uM .. "/rad") or (u.uF .. "/" .. LG.u))
        end
      end
      if #t > 0 then Pf(B, "Nodo " .. i .. ": " .. concat(t, ", ")) end
    end
  end
  H(B, "Cargas")
  local hay = false
  for i = 1, sis.nn do
    local fx, fy, mz = sis.carga[3 * i - 2], sis.carga[3 * i - 1], sis.carga[3 * i]
    if fx ~= 0 or fy ~= 0 or mz ~= 0 then
      hay = true
      Pf(B, "Nodo " .. i .. ": Fx = " .. num(fx * u.F) .. ", Fy = " .. num(fy * u.F) .. " " .. u.uF
        .. ", M = " .. num(mz * u.F) .. " " .. u.uM)
    end
  end
  for e, b in ipairs(modelo.barras) do
    for _, q in ipairs(b.cargas or {}) do
      hay = true
      Pf(B, "Barra " .. e .. ": " .. texto_carga(q, sis.geo[e].L, u))
    end
  end
  if not hay then Pf(B, "No hay cargas.") end
  return B
end

---------------------------------------------------------------------- 2. incognitas
local function cap_incognitas(C)
  local modelo, K, sis = C.modelo, C.K, C.sis
  local B = {}
  H(B, "Giros de nudo")
  if K.nth > 0 then
    local t = {}
    for k = 1, K.nth do t[k] = C.et[k] end
    Ec(B, concat(t, ",  "))
  else
    Pf(B, "Ningún giro es incógnita.")
  end
  local conoc = {}
  for i = 1, sis.nn do
    if sis.tg[3 * i] == 2 then conoc[#conoc + 1] = "θ" .. i .. " = " .. num(sis.presc[3 * i]) end
  end
  if #conoc > 0 then Ec(B, "Conocidos: " .. concat(conoc, ",  ")) end

  H(B, "Desplazamientos independientes")
  Pf(B, "Cada barra conserva su longitud: (uj−ui)·cos + (vj−vi)·sen = α·Δu·L. Con los apoyos, lo que queda sin fijar es un Δ.")
  if K.m == 0 then
    Pf(B, "Ningún nodo puede trasladarse libremente: no hay Δ.")
  end
  for k = 1, K.m do Ec(B, "Δ" .. k .. " = " .. nombre_tras(K.dg[k])) end

  H(B, "Traslaciones de los nodos [" .. LG.u .. "]")
  local hay = false
  for i = 1, sis.nn do
    for c = 1, 2 do
      local g = 3 * (i - 1) + c
      local x = C.tras(g)
      local s = texto(x, C.et, 1)
      if s ~= "0" then
        hay = true
        Ec(B, nombre_tras(g) .. " = " .. s)
      end
    end
  end
  if not hay then Pf(B, "Todas son cero.") else Pf(B, "Las que no aparecen son cero.") end

  H(B, "Rotación de cuerda ψ")
  Ec(B, "ψ = [−sen·(uj−ui) + cos·(vj−vi)]/L")
  Pf(B, "ψ positiva: la cuerda gira en sentido antihorario.")
  for e in ipairs(modelo.barras) do
    Ec(B, "ψ" .. e .. " = " .. texto(C.el[e].psi, C.et, 1, max(abs(C.el[e].psi.c), 1e-6)))
  end
  H(B, "Total de incógnitas")
  Ec(B, "n = " .. K.nth .. " + " .. K.m .. " = " .. K.n)
  return B
end

---------------------------------------------------------------------- 3. empotramiento
local function formula_fem(C, B, e)
  local u, el = C.u, C.el[e]
  local b, g = el.b, el.g
  local cargas = b.cargas
  if not cargas or #cargas ~= 1 or (g.ri and g.rj) then return false end
  local q, L = cargas[1], g.L
  local sij, sji = nom_m(C, b.ni, b.nj):sub(2), nom_m(C, b.nj, b.ni):sub(2)
  local hinge = g.ri or g.rj
  local function sg(v) return v < 0 and "−" or "+" end
  local F = u.F
  local _, ky = Elem.comp_local(q.dir, g.c, g.s)
  if q.t == "w" and (q.a or 0) <= 1e-9 * L and (q.b or L) >= L * (1 - 1e-9) and (q.w2 or q.w1) == q.w1 then
    local wy = limpio(q.w1 * ky, abs(q.w1))
    if wy == 0 then return false end
    local a = abs(wy * F)
    local den, frm = 12, "wL²/12"
    if hinge then den, frm = 8, "wL²/8" end
    Ec(B, "w perpendicular = " .. num(wy * F) .. " " .. u.uF .. "/" .. LG.u)
    local function linea(pref, sub, v)
      Ec(B, pref .. sub .. " = " .. sg(v) .. frm .. " = " .. sg(v) .. num(a) .. "·" .. num(L) .. "²/" .. den
        .. " = " .. num(v * F))
    end
    local pref = hinge and "FEM'" or "FEM"
    if not g.ri then linea(pref, sij, el.fc[3]) end
    if not g.rj then linea(pref, sji, el.fc[6]) end
    return true
  elseif q.t == "P" then
    local py = limpio((q.p or 0) * ky, abs(q.p or 0))
    local a = q.a
    local bb = L - a
    if py == 0 or a <= 1e-9 * L or bb <= 1e-9 * L then return false end
    local P = abs(py * F)
    Ec(B, "P perpendicular = " .. num(py * F) .. " " .. u.uF .. ", a = " .. num(a) .. ", b = " .. num(bb) .. " " .. LG.u)
    local v1, v2 = el.f0[3], el.f0[6]
    Ec(B, "FEM" .. sij .. " = " .. sg(v1) .. "Pab²/L² = " .. sg(v1) .. num(P) .. "·" .. num(a) .. "·" .. num(bb)
      .. "²/" .. num(L) .. "² = " .. num(v1 * F))
    Ec(B, "FEM" .. sji .. " = " .. sg(v2) .. "Pa²b/L² = " .. sg(v2) .. num(P) .. "·" .. num(a) .. "²·" .. num(bb)
      .. "/" .. num(L) .. "² = " .. num(v2 * F))
    if hinge then
      local s1, s2, v = sij, sji, el.fc[3]
      local m1, m2 = v1, v2
      if g.ri then s1, s2, v, m1, m2 = sji, sij, el.fc[6], v2, v1 end
      Ec(B, "FEM'" .. s1 .. " = FEM" .. s1 .. " − FEM" .. s2 .. "/2 = " .. par(m1 * F) .. " − " .. par(m2 * F)
        .. "/2 = " .. num(v * F))
    end
    return true
  end
  return false
end

local function cap_fem(C)
  local modelo, u = C.modelo, C.u
  local B = {}
  Pf(B, "Momentos de empotramiento perfecto, antihorarios positivos sobre el extremo de la barra, en " .. u.uM .. ".")
  Pf(B, "FEM' es el de una barra con rótula en el otro extremo.")
  local filas = {}
  for e, b in ipairs(modelo.barras) do
    local el = C.el[e]
    local ij = C.nodo[b.ni] .. "-" .. C.nodo[b.nj]
    local g = el.g
    local hay = b.cargas and #b.cargas > 0
    if hay and not (g.ri and g.rj) then
      H(B, "Barra " .. C.barra[e] .. " (" .. ij .. ")")
      if not formula_fem(C, B, e) then
        Pf(B, "Se obtiene sumando (integrando) el efecto de sus cargas sobre la barra empotrada.")
        if not g.ri then Ec(B, "FEM en " .. C.nodo[b.ni] .. " = " .. num(limpio(el.fc[3], C.esc) * u.F)) end
        if not g.rj then Ec(B, "FEM en " .. C.nodo[b.nj] .. " = " .. num(limpio(el.fc[6], C.esc) * u.F)) end
      end
    end
    filas[e] = { tostring(C.barra[e]), ij,
      g.ri and "rótula" or num(limpio(el.fc[3], C.esc) * u.F),
      g.rj and "rótula" or num(limpio(el.fc[6], C.esc) * u.F) }
  end
  H(B, "Resumen")
  Tab(B, { "Barra", "i-j", "FEM en i", "FEM en j" }, filas)
  return B
end

---------------------------------------------------------------------- 4. barras
local function cap_barras(C)
  local modelo, u = C.modelo, C.u
  local F = u.F
  local B = {}
  Pf(B, "Mij es el momento en el extremo i de la barra i-j. En " .. u.uM .. ", con θ en rad y Δ en " .. LG.u .. ".")
  Ec(B, "Mij = FEM + (2EI/L)(2θi + θj − 3ψ)")
  Ec(B, "Con rótula en j: Mij = FEM' + (3EI/L)(θi − ψ)")
  Pf(B, "Lo conocido (apoyos, asentamientos) se suma a la constante.")
  for e, b in ipairs(modelo.barras) do
    local el = C.el[e]
    local g = el.g
    H(B, "Barra " .. e .. " (" .. b.ni .. "-" .. b.nj .. ")")
    if g.ri and g.rj then
      Pf(B, "Articulada en los dos extremos: momentos nulos. Sus cargas pasan a los nodos.")
    else
      local k = (g.ri or g.rj) and 3 or 2
      Ec(B, k .. "EI/L = " .. k .. "·" .. num(el.EI * F) .. "/" .. num(g.L) .. " = " .. num(k * el.EI / g.L * F))
      local function ec(i, j, x, rot)
        local n = nom_m(C, i, j)
        if rot then Ec(B, n .. " = 0")
        else Ec(B, n .. " = " .. texto(x, C.et, F, C.esc)) end
      end
      ec(b.ni, b.nj, el.Mi, g.ri)
      ec(b.nj, b.ni, el.Mj, g.rj)
    end
  end
  return B
end

---------------------------------------------------------------------- 5. equilibrio
local function cap_equilibrio(C)
  local u, K = C.u, C.K
  local F = u.F
  local B = {}
  if K.n == 0 then
    Pf(B, "No hay incógnitas: los momentos de extremo son los de empotramiento (más lo que imponen los apoyos).")
    return B
  end
  for r = 1, K.n do
    local ec = C.ecs[r]
    if ec.nodo then
      H(B, "Nudo " .. ec.nodo .. " (θ" .. ec.nodo .. ")")
      local izq, M = {}, 0
      for _, t in ipairs(ec.terminos) do
        if t.tipo == "carga" then M = -t.x.c else izq[#izq + 1] = t.nombre end
      end
      Ec(B, (#izq > 0 and concat(izq, " + ") or "0") .. " = " .. num(M * F))
      for _, t in ipairs(ec.terminos) do
        if t.tipo == "M" then Ec(B, t.nombre .. " = " .. texto(t.x, C.et, F, C.esc))
        elseif t.tipo == "resorte" then Ec(B, t.nombre .. " = " .. texto(t.x, C.et, F, C.esc)) end
      end
    else
      local d = ec.delta
      H(B, "Cortante de piso (Δ" .. d .. ")")
      Pf(B, "Es la ecuación de cortante del piso, obtenida por trabajo virtual dando Δ" .. d
        .. " = 1 (las demás Δ = 0).")
      Ec(B, "−Σ(Mij+Mji)·ψ − Σcargas·δ + Σresortes = 0")
      Pf(B, "ψ y δ son los del mecanismo. Cada término, en " .. u.uF .. ":")
      for _, t in ipairs(ec.terminos) do
        if t.tipo == "barra" then
          Ec(B, "Barra " .. t.e .. ": ψ = " .. num(t.psik))
          Ec(B, "−(" .. t.nombre .. ")·" .. par(t.psik) .. " = " .. texto(t.x, C.et, F, C.esc))
        elseif t.tipo == "cargabarra" then
          Ec(B, "Cargas de barra " .. t.e .. ", −Σcargas·δ = " .. num(t.x.c * F))
        elseif t.tipo == "carga" then
          Ec(B, "−" .. t.nombre:gsub("^carga ", "") .. ": −" .. par(t.P * F) .. "·" .. par(t.z)
            .. " = " .. num(t.x.c * F))
        else
          Ec(B, "Resorte " .. nombre_tras(t.g) .. ": " .. num(t.kr * F) .. "·" .. nombre_tras(t.g)
            .. "·" .. par(t.z) .. " = " .. texto(t.x, C.et, F, C.esc))
        end
      end
    end
    Ec(B, "Suma: " .. texto(ec.total, C.et, F, C.esc, true) .. " = " .. num(limpio(-ec.total.c, C.esc) * F))
  end
  return B
end

---------------------------------------------------------------------- 6. solucion
local function cap_solucion(C)
  local u, K = C.u, C.K
  local F = u.F
  local B = {}
  if K.n == 0 then
    Pf(B, "No hay sistema que resolver.")
    return B
  end
  Ec(B, "A·x = b")
  Pf(B, "x = (" .. concat(C.et, ", ") .. ")")
  local esc = 0
  for i = 1, K.n do for j = 1, K.n do esc = max(esc, abs(C.A[i][j])) end end
  local A, b = {}, {}
  for i = 1, K.n do
    A[i] = {}
    for j = 1, K.n do A[i][j] = limpio(C.A[i][j], esc) * F end
    b[i] = { limpio(C.b[i], C.esc) * F }
  end
  Mat(B, "A", u.uF .. ", " .. LG.u, C.et, C.et, A)
  Mat(B, "b", u.uF .. ", " .. u.uM, C.et, { "" }, b)
  Pf(B, "Se resuelve por eliminación de Gauss.")
  local eq = esc_q(C)
  local x = {}
  for k = 1, K.n do x[k] = { limpio(C.q[k], eq) } end
  Mat(B, "x", "rad, " .. LG.u, C.et, { "" }, x)
  H(B, "Resultado")
  for k = 1, K.n do
    local v = limpio(C.q[k], eq)
    if k <= K.nth then Ec(B, C.et[k] .. " = " .. num(v) .. " rad")
    else Ec(B, C.et[k] .. " = " .. num(v) .. " " .. LG.u .. " = " .. num(v * u.D) .. " " .. u.uD) end
  end
  return B
end

---------------------------------------------------------------------- 7. extremos
local function cap_extremos(C)
  local modelo, sis, u = C.modelo, C.sis, C.u
  local F = u.F
  local B = {}
  local function limpio(x, esc) return abs(x) <= (C.corte or RUIDO) * esc and 0 or x end
  local function v(x) return num(limpio(x, C.esc) * F) end

  H(B, "Momentos de extremo")
  local filas = {}
  for e, b in ipairs(modelo.barras) do
    local el = C.el[e]
    filas[e] = { tostring(e), b.ni .. "-" .. b.nj, v(el.mij), v(el.mji),
      v(-el.mij + el.sal.Mi), v(el.mji + el.sal.Mj) }
  end
  Tab(B, { "Barra", "i-j", "Mij", "Mji", "M en i", "M en j" }, filas)
  Pf(B, "En " .. u.uM .. ". Mij y Mji: antihorarios sobre la barra. M en i y j: el de los diagramas (positivo tracciona la cara −y local), así que M en i = −Mij y M en j = Mji.")
  for e, b in ipairs(modelo.barras) do
    local s = C.el[e].sal
    if s.Mi ~= 0 or s.Mj ~= 0 then
      Pf(B, "Barra " .. e .. ": hay un momento aplicado en el extremo; M en ese extremo se da justo hacia dentro de la barra.")
    end
  end

  H(B, "Cortantes")
  Ec(B, "V = V viga simple + (Mij + Mji)/L")
  filas = {}
  for e, b in ipairs(modelo.barras) do
    local el = C.el[e]
    local m = (el.mij + el.mji) / el.g.L
    Ec(B, "Barra " .. e .. ": (Mij+Mji)/L = (" .. v(el.mij) .. " + " .. par(limpio(el.mji, C.esc) * F)
      .. ")/" .. num(el.g.L) .. " = " .. v(m))
    filas[e] = { tostring(e), b.ni .. "-" .. b.nj, v(el.Vi), v(el.Vj) }
  end
  Tab(B, { "Barra", "i-j", "V en i", "V en j" }, filas)
  Pf(B, "En " .. u.uF .. ", con el signo de los diagramas.")

  H(B, "Fuerzas axiales")
  filas = {}
  for e, b in ipairs(modelo.barras) do
    local el = C.el[e]
    filas[e] = { tostring(e), b.ni .. "-" .. b.nj, el.Ni and v(el.Ni) or "*", el.Nj and v(el.Nj) or "*" }
  end
  Tab(B, { "Barra", "i-j", "N en i", "N en j" }, filas)
  Pf(B, "Por equilibrio de nudos. En " .. u.uF .. ", tracción positiva.")

  H(B, "Reacciones")
  filas = {}
  for i = 1, sis.nn do
    local r = C.reac[i]
    if r then
      local f = { tostring(i) }
      for c = 1, 3 do
        if r[c] == nil then f[c + 1] = "-"
        elseif r[c] == false then f[c + 1] = "*"
        else f[c + 1] = v(r[c]) end
      end
      filas[#filas + 1] = f
    end
  end
  Tab(B, { "Nodo", "Rx [" .. u.uF .. "]", "Ry [" .. u.uF .. "]", "M [" .. u.uM .. "]" }, filas)
  if C.falta then
    Pf(B, "* El equilibrio solo no lo fija: depende de la rigidez axial. Véalo en Rigidez matricial.")
  end
  return B
end

---------------------------------------------------------------------- 8. comprobacion
local function cap_comprobacion(C)
  local u, K, sis, modelo = C.u, C.K, C.sis, C.modelo
  local F = u.F
  local B = {}
  local function juicio(ok, s) add(B, ok and "ok" or "mal", s) end
  local esc = C.esc

  H(B, "Equilibrio de nudos")
  local hay = false
  for i = 1, sis.nn do
    if sis.tg[3 * i] == 1 then
      hay = true
      local s = sis.kres[3 * i] * C.d[3 * i] - sis.carga[3 * i]
      for e, b in ipairs(modelo.barras) do
        if b.ni == i then s = s + C.el[e].mij end
        if b.nj == i then s = s + C.el[e].mji end
      end
      juicio(abs(s) <= TOL * esc, "Nudo " .. i .. ": ΣM = " .. num(limpio(s, esc) * F) .. " " .. u.uM)
    end
  end
  if not hay then Pf(B, "No hay nudos con giro libre.") end

  H(B, "Residuo del sistema")
  if K.n > 0 then
    local peor, mag = 0, esc
    for i = 1, K.n do
      local s = -C.b[i]
      for j = 1, K.n do
        s = s + C.A[i][j] * C.q[j]
        mag = max(mag, abs(C.A[i][j] * C.q[j]))
      end
      peor = max(peor, abs(s))
    end
    juicio(peor <= TOL * mag, "máx|A·x − b| = " .. num(limpio(peor, mag) * F))
  else
    Pf(B, "No hay incógnitas.")
  end
  juicio(C.resid_n <= TOL * esc, "Equilibrio de fuerzas en los nodos: residuo " .. num(limpio(C.resid_n, esc) * F)
    .. " " .. u.uF)

  H(B, "Comparación con rigidez")
  local dif, ref = 0, 0
  for e = 1, sis.nb do
    local fl, el = C.res.barras[e].fl, C.el[e]
    dif = max(dif, abs(el.mij - fl[3]), abs(el.mji - fl[6]))
    ref = max(ref, abs(fl[3]), abs(fl[6]))
  end
  if ref <= RUIDO * esc then
    Pf(B, "Rigidez da momentos de extremo nulos; aquí la diferencia máxima es "
      .. num(limpio(dif, esc) * F) .. " " .. u.uM .. ".")
  else
    local pct = 100 * dif / ref
    if pct < 1e-4 then pct = 0 end
    Pf(B, "Diferencia máxima en momentos: " .. num(pct) .. " % del mayor momento.")
    Pf(B, "Se debe a que rigidez sí considera el cambio de longitud de las barras.")
  end
  return B
end

---------------------------------------------------------------------- base comun
-- Lo usan los metodos de nudos (Cross, Kani, Takabeya). Contrato: docs/memoria.md §8.

-- Copia de C con los momentos de extremo mom[e] = {Mij, Mji}; recalcula V, N y reacciones.
local function con_momentos(C, mom)
  local D = {}
  for k, v in pairs(C) do D[k] = v end
  D.mom, D.el = mom, {}
  for e, el in ipairs(C.el) do
    local c = {}
    for k, v in pairs(el) do c[k] = v end
    D.el[e] = c
  end
  fuerzas(D)
  return D
end

-- Quita los voladizos (nodo sin apoyo con una sola barra, unida con rigidez al otro nodo) y pasa sus
-- cargas al nodo de arranque. Devuelve modelo reducido, info:
--   info.quitadas = { {e, raiz, punta, fx, fy, mz, Mraiz, Mpunta}, ... } en el orden en que se quitaron
--   info.mapa[e2] = barra original, info.nodo[i2] = nodo original, info.fuera[i] = nodo quitado
-- Sin voladizos devuelve el mismo modelo e info.quitadas vacia. contexto(red, nil, u, info) rotula con los
-- numeros originales.
local function reducir(modelo)
  local nb = #modelo.barras
  local viva, grado, info = {}, {}, { quitadas = {}, mapa = {}, nodo = {}, fuera = {} }
  for e, b in ipairs(modelo.barras) do
    viva[e] = true
    grado[b.ni] = (grado[b.ni] or 0) + 1
    grado[b.nj] = (grado[b.nj] or 0) + 1
  end
  local carga = {}
  for i, n in ipairs(modelo.nodos) do
    local c = n.carga or {}
    carga[i] = { c.fx or 0, c.fy or 0, c.mz or 0 }
  end
  local quedan, cambio = nb, true
  while cambio and quedan > 1 do
    cambio = false
    for e, b in ipairs(modelo.barras) do
      if viva[e] and quedan > 1 and b.tipo ~= "cercha" and not b.rot_i and not b.rot_j then
        local raiz, punta
        if grado[b.nj] == 1 and not modelo.nodos[b.nj].apoyo then raiz, punta = b.ni, b.nj
        elseif grado[b.ni] == 1 and not modelo.nodos[b.ni].apoyo then raiz, punta = b.nj, b.ni end
        if raiz and grado[raiz] > 1 then
          local a, z = modelo.nodos[raiz], modelo.nodos[punta]
          local dx, dy = z.x - a.x, z.y - a.y
          local L = math.sqrt(dx * dx + dy * dy)
          local ni, nj = modelo.nodos[b.ni], modelo.nodos[b.nj]
          local c, s = (nj.x - ni.x) / L, (nj.y - ni.y) / L
          local Em, Am, Im = Elem.props(b, L)
          -- cargas de barra como viga simple (la temperatura no carga un voladizo)
          local sin_t = {}
          for _, q in ipairs(b.cargas or {}) do if q.t ~= "T" then sin_t[#sin_t + 1] = q end end
          local _, fs = Elem.condensar(Elem.rigidez(Em, Am, Im, L),
            Elem.empotramiento({ E = b.E, A = b.A, I = b.I, cargas = sin_t }, L, c, s), true, true)
          local fg = Elem.a_global(fs, c, s)
          local op, oz = 0, 3                       -- desplazamiento en fg de raiz y punta
          if raiz == b.nj then op, oz = 3, 0 end
          local P = carga[punta]
          -- fuerza que la barra recibe en la punta y que la raiz debe equilibrar
          local fx = P[1] - fg[oz + 1]
          local fy = P[2] - fg[oz + 2]
          local mr = P[3] + dx * fy - dy * fx       -- momento trasladado a la raiz
          local R0 = carga[raiz]
          R0[1], R0[2], R0[3] = R0[1] + fx - fg[op + 1], R0[2] + fy - fg[op + 2], R0[3] + mr
          info.quitadas[#info.quitadas + 1] = { e = e, raiz = raiz, punta = punta,
            fx = fx - fg[op + 1], fy = fy - fg[op + 2], mz = mr, Mraiz = -mr, Mpunta = P[3] }
          viva[e], info.fuera[punta] = false, true
          grado[raiz], grado[punta] = grado[raiz] - 1, 0
          quedan, cambio = quedan - 1, true
        end
      end
    end
  end
  if #info.quitadas == 0 then
    for e = 1, nb do info.mapa[e] = e end
    for i = 1, #modelo.nodos do info.nodo[i] = i end
    return modelo, info
  end
  -- renumerar; info.nodo[i2] e info.mapa[e2] dan los numeros originales
  local m, nuevo = { nodos = {}, barras = {} }, {}
  for i, n in ipairs(modelo.nodos) do
    if not info.fuera[i] then
      local c = carga[i]
      local k = #m.nodos + 1
      m.nodos[k] = { x = n.x, y = n.y, apoyo = n.apoyo, carga = { fx = c[1], fy = c[2], mz = c[3] } }
      info.nodo[k], nuevo[i] = i, k
    end
  end
  for e, b in ipairs(modelo.barras) do
    if viva[e] then
      local c = {}
      for k, v in pairs(b) do c[k] = v end
      c.ni, c.nj = nuevo[b.ni], nuevo[b.nj]
      m.barras[#m.barras + 1] = c
      info.mapa[#m.barras] = e
    end
  end
  return m, info
end

R.base = {
  num = num, par = par, limpio = limpio, texto = texto, lin = lin, valor = valor,
  H = H, Pf = Pf, Ec = Ec, Tab = Tab, Mat = Mat, add = add, nom_m = nom_m,
  cinematica = cinematica, contexto = contexto, con_momentos = con_momentos, reducir = reducir,
  cap_datos = cap_datos, cap_incognitas = cap_incognitas, cap_fem = cap_fem, cap_extremos = cap_extremos,
  MAX_INC = MAX_INC, TOL = TOL, RUIDO = RUIDO,
}

---------------------------------------------------------------------- API
function R.aplica(modelo, res)
  if not res then return false, "Primero hay que poder resolver la estructura." end
  local K, motivo = cinematica(modelo)
  if not K then return false, motivo end
  if K.n > MAX_INC then
    return false, "Hay " .. K.n .. " incógnitas (θ y Δ); el método se muestra hasta " .. MAX_INC .. ". Use Rigidez."
  end
  return true
end

-- Solo arma los titulos; el contexto se calcula una vez, al abrir el primer capitulo.
function R.generar(modelo, res, u)
  local ctx = contexto(modelo, res, u)
  local caps = {}
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(ctx()) end }
  end
  cap("Datos", cap_datos)
  cap("Incógnitas", cap_incognitas)
  cap("Empotramiento", cap_fem)
  cap("Ecuaciones de barra", cap_barras)
  cap("Equilibrio", cap_equilibrio)
  cap("Solución", cap_solucion)
  cap("Momentos y cortantes", cap_extremos)
  cap("Comprobación", cap_comprobacion)
  local function sistema()
    local C = ctx()
    local A, b, x, et, clase = {}, {}, {}, {}, {}
    for i = 1, C.K.n do
      A[i] = {}
      for j = 1, C.K.n do A[i][j] = C.A[i][j] end
      b[i], x[i], et[i] = C.b[i], C.q[i], C.et[i]
      clase[i] = i <= C.K.nth and 2 or 1
    end
    return { A = A, b = b, x = x, etq = et, clase = clase }
  end
  return { metodo = R.nombre, caps = caps, sistema = sistema }
end

return R
