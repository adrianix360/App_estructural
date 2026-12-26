-- metodos/letras.lua: "Resultados en letras" (docs/interfaz.md §5). Extra: formulas con las cargas y
-- la luz en letras para vigas y porticos pequenos.
-- Superposicion con el motor, sin CAS: una solucion por letra, con L = 1, EI = 1 y la letra = 1.
-- Las barras no cambian de longitud: la condicion se impone por multiplicadores (lagrangiano
-- aumentado sobre la rigidez de S.sistema), sin perder cifras con un EA enorme.
-- Magnitud fisica = coef · letra · L^(base + salto) (/EI); base: fuerza 0, momento 1, giro 2,
-- desplazamiento 3; salto de la letra: w 1, P 0, M0 -1.
local LG = require("core.largo")
local S = require("core.solver")
local LA = require("core.linalg")
local Elem = require("core.elemento")
local Esf = require("core.esfuerzos")
local P = require("core.poly")

local R = { id = "letras", nombre = "Resultados en letras", extra = true, cortante = true }

local abs, max, min, floor, sqrt = math.abs, math.max, math.min, math.floor, math.sqrt
local format, concat = string.format, table.concat

local MAX_BARRAS, MAX_LETRAS = 6, 5
local TOL, MAX_DEN = 1e-9, 10000     -- fraccion de un coeficiente
local RUIDO = 1e-10                  -- en la escala unitaria
local PEN = 1e4                      -- penalizacion axial (EA) del lagrangiano aumentado
local MENOS = "−"
local SALTO = { w = 1, P = 0, M0 = -1 }
local FUERZA, MOMENTO, GIRO, DESP = 0, 1, 2, 3

---------------------------------------------------------------------- numeros y textos
local function num(v)
  if abs(v) < 1e-9 then return "0" end
  local s = format("%.5g", v)
  return (s:gsub("^%-", MENOS):gsub("e%+0*", "e"):gsub("e%-0*", "e-"))
end

-- p, q con |v - p/q| <= TOL·|v| (v >= 0), por fraccion continua
local function fraccion(v, maxq)
  local h0, h1, k0, k1, x = 0, 1, 1, 0, v
  for _ = 1, 40 do
    local a = floor(x)
    h0, h1 = h1, a * h1 + h0
    k0, k1 = k1, a * k1 + k0
    if k1 > maxq or h1 > 1e7 then return nil end
    if abs(v - h1 / k1) <= TOL * v then return h1, k1 end
    local r = x - a
    if r < 1e-14 then return nil end
    x = 1 / r
  end
  return nil
end

-- 4 cifras significativas sin notacion cientifica
local function decimal4(a)
  local s = format("%." .. max(0, 3 - floor(math.log10(a))) .. "f", a)
  if s:find(".", 1, true) then s = s:gsub("0+$", ""):gsub("%.$", "") end
  return s
end

-- coeficiente: { s = signo, p, q } exacto | { s, dec = valor absoluto } | nil si es ruido
local function coef(v, maxq)
  if abs(v) <= RUIDO then return nil end
  local s, a = v < 0 and -1 or 1, abs(v)
  local p, q = fraccion(a, maxq or MAX_DEN)
  if p and p > 0 then return { s = s, p = p, q = q, v = s * p / q } end
  return { s = s, dec = a, v = v }
end

local POT = { [1] = "", [2] = "²", [3] = "³", [4] = "⁴" }
local function pot(base, e)
  if e == 0 then return "" end
  return base .. (POT[e] or ("^" .. e))
end

-- un termino sin signo: coef · letra · L^e · x^k (/EI)
local function termino(c, letra, e, k, ei)
  local n, d = "", ""
  if c.p then
    if c.p ~= 1 then n = tostring(c.p) end
    if c.q ~= 1 then d = tostring(c.q) end
  else
    local s = decimal4(c.dec)
    if s ~= "1" then n = s end
  end
  n = n .. letra
  if e > 0 then n = n .. pot("L", e) end
  n = n .. pot("x", k)
  if e < 0 then d = d .. pot("L", -e) end
  if ei then d = d .. "EI" end
  if n == "" then n = "1" end
  return d == "" and n or (n .. "/" .. d)
end

-- lista de {c, letra, e, k, ei} -> texto, exacto
local function suma(t)
  local out, exacto = {}, true
  for i, x in ipairs(t) do
    local s = termino(x.c, x.letra, x.e, x.k or 0, x.ei)
    if not x.c.p then exacto = false end
    if i == 1 then out[1] = (x.c.s < 0 and MENOS or "") .. s
    else out[#out + 1] = (x.c.s < 0 and (MENOS .. " ") or "+ ") .. s end
  end
  if #out == 0 then return "0", true end
  return concat(out, " "), exacto
end

local function igual(nombre, texto, exacto) return nombre .. (exacto and " = " or " ≈ ") .. texto end

-- posicion o longitud como multiplo de L: "0", "L/3", "3L/8", "0.5774L"
local function enL(t)
  if abs(t) <= 1e-9 then return "0", true end
  local p, q = fraccion(abs(t), 1000)
  local s = t < 0 and MENOS or ""
  if p and p > 0 then
    return s .. (p == 1 and "" or p) .. "L" .. (q == 1 and "" or ("/" .. q)), true
  end
  return s .. decimal4(abs(t)) .. "L", false
end

local function x_igual(t, antes)
  local s, ex = enL(t)
  return (antes or "x") .. (ex and " = " or " ≈ ") .. s
end

local function add(B, t, s) B[#B + 1] = { t = t, s = s } end
local function Tab(B, cab, filas) B[#B + 1] = { t = "tab", cab = cab, filas = filas } end

---------------------------------------------------------------------- letras
-- posicion relativa sin ruido cuando es una fraccion sencilla
local function ajustar(t)
  local p, q = fraccion(abs(t), 100)
  if p and p > 0 then return (t < 0 and -p or p) / q, true end
  if abs(t) <= 1e-12 then return 0, true end
  return t, false
end

-- Cargas del modelo en el orden en que reciben letra: { fam, v, donde(e/nodo, campo) }
local function cargas(modelo)
  local t = {}
  local function mete(fam, v, obj, campo, que)
    if v and v ~= 0 then t[#t + 1] = { fam = fam, v = v, obj = obj, campo = campo, que = que } end
  end
  for e, b in ipairs(modelo.barras) do
    for _, q in ipairs(b.cargas or {}) do
      if q.t == "P" then mete("P", q.p, q, "p", "puntual, barra " .. e)
      elseif q.t == "M" then mete("M0", q.m, q, "m", "momento, barra " .. e)
      elseif q.t == "w" then
        mete("w", q.w1, q, "w1", "repartida, barra " .. e)
        mete("w", q.w2 or q.w1, q, "w2", "repartida, barra " .. e)
      end
    end
  end
  for i, n in ipairs(modelo.nodos) do
    local c = n.carga
    if c then
      mete("P", c.fx, c, "fx", "fuerza X, nodo " .. i)
      mete("P", c.fy, c, "fy", "fuerza Y, nodo " .. i)
      mete("M0", c.mz, c, "mz", "momento, nodo " .. i)
    end
  end
  return t
end

-- letras = { {nombre, fam, val (> 0), que} }; a cada carga: c.j (letra) y c.r (factor con signo)
local function letras(lista)
  local L, por = {}, {}
  for _, c in ipairs(lista) do
    local v = abs(c.v)
    for j, l in ipairs(L) do
      if l.fam == c.fam then
        local r = v / l.val
        local p, q = fraccion(r, 6)
        if p and p > 0 and p <= 12 then
          c.j, c.r = j, (c.v < 0 and -p or p) / q
          break
        end
      end
    end
    if not c.j then
      L[#L + 1] = { fam = c.fam, val = v, que = c.que, signo = c.v < 0 and -1 or 1 }
      c.j, c.r = #L, c.v < 0 and -1 or 1
      por[c.fam] = (por[c.fam] or 0) + 1
    end
  end
  local n = {}
  for _, l in ipairs(L) do
    n[l.fam] = (n[l.fam] or 0) + 1
    l.nombre = l.fam
    if por[l.fam] > 1 then
      l.nombre = ((l.fam == "M0") and "M" or l.fam) .. n[l.fam]
    end
  end
  return L
end

---------------------------------------------------------------------- geometria
local function largo(m, b)
  local a, c = m.nodos[b.ni], m.nodos[b.nj]
  return sqrt((c.x - a.x) ^ 2 + (c.y - a.y) ^ 2), c.x - a.x, c.y - a.y
end

-- "viga" (todo en una linea horizontal) | "portico"; inclinada = hay barras ni horizontales ni verticales
local function forma(m)
  local y0, viga, inc = m.nodos[1].y, true, false
  local tam = 0
  for _, b in ipairs(m.barras) do tam = max(tam, (largo(m, b))) end
  for _, n in ipairs(m.nodos) do
    if abs(n.y - y0) > 1e-9 * tam then viga = false end
  end
  for _, b in ipairs(m.barras) do
    local L, dx, dy = largo(m, b)
    if abs(dx) > 1e-9 * L and abs(dy) > 1e-9 * L then inc = true end
  end
  return viga, inc
end

local function ref_auto(m)
  local k, L = 1, 0
  for e, b in ipairs(m.barras) do
    local l = largo(m, b)
    if l > L * (1 + 1e-9) then k, L = e, l end
  end
  return k
end

---------------------------------------------------------------------- solucion unitaria
-- Modelo con L = 1, E = I = 1 y las cargas de la letra j (las demas en cero: mismos quiebres)
local function escalar(modelo, Lr, lista, j)
  local val = {}
  for _, c in ipairs(lista) do
    val[c.obj] = val[c.obj] or {}
    val[c.obj][c.campo] = (c.j == j) and c.r or 0
  end
  local m = { nodos = {}, barras = {} }
  local x0, y0 = modelo.nodos[1].x, modelo.nodos[1].y
  local ajust = true
  local function pos(v)
    local t, ok = ajustar(v / Lr)
    ajust = ajust and ok
    return t
  end
  for i, n in ipairs(modelo.nodos) do
    local q = { x = pos(n.x - x0), y = pos(n.y - y0) }
    local a = n.apoyo
    if a then q.apoyo = { ux = a.ux, uy = a.uy, rz = a.rz } end
    if n.carga then
      local v = val[n.carga] or {}
      q.carga = { fx = v.fx or 0, fy = v.fy or 0, mz = v.mz or 0 }
    end
    m.nodos[i] = q
  end
  for e, b in ipairs(modelo.barras) do
    local q = { ni = b.ni, nj = b.nj, tipo = "portico", E = 1, A = PEN, I = 1,
      rot_i = b.rot_i, rot_j = b.rot_j, cargas = {} }
    local L = largo(m, q)
    for k, c in ipairs(b.cargas or {}) do
      local v = val[c] or {}
      local a, z = c.a and min(pos(c.a), L) or 0, c.b and min(pos(c.b), L) or L
      if abs(a - L) < 1e-9 then a = L end
      if abs(z - L) < 1e-9 then z = L end
      q.cargas[k] = { t = c.t, dir = c.dir, a = a, b = z,
        p = v.p or 0, m = v.m or 0, w1 = v.w1 or 0, w2 = v.w2 or 0 }
    end
    m.barras[e] = q
  end
  return m, ajust
end

-- S.resolver con barras de longitud constante
local function resolver(m)
  local sis = assert(S.sistema(m))
  local nb, nf, geo = sis.nb, sis.nf, sis.geo
  local lam, dg, C = {}, {}, {}
  for e, b in ipairs(m.barras) do
    local g = geo[e]
    local bi, bj = 3 * (b.ni - 1), 3 * (b.nj - 1)
    C[e] = { { bi + 1, -g.c }, { bi + 2, -g.s }, { bj + 1, g.c }, { bj + 2, g.s } }
    lam[e] = 0
  end
  for _ = 1, 12 do
    local F = {}
    for f = 1, nf do F[f] = sis.F[f] end
    for e = 1, nb do
      for _, t in ipairs(C[e]) do
        local f = sis.libre[t[1]]
        if f > 0 then F[f] = F[f] - t[2] * lam[e] end
      end
    end
    local x = assert(LA.solve(sis.K, F, nf))
    for g = 1, sis.ng do dg[g] = sis.libre[g] > 0 and x[sis.libre[g]] or 0 end
    local peor = 0
    for e = 1, nb do
      local d = 0
      for _, t in ipairs(C[e]) do d = d + t[2] * dg[t[1]] end
      lam[e] = lam[e] + PEN / geo[e].L * d
      peor = max(peor, abs(d))
    end
    if peor < 1e-14 then break end
  end
  local res = { barras = {}, reac = {}, d = {}, carga = { 0, 0, 0 } }
  local suma_g = {}
  for g = 1, sis.ng do suma_g[g] = 0 end
  for e, b in ipairs(m.barras) do
    local g = geo[e]
    local k0 = Elem.rigidez(1, PEN, 1, g.L)
    local f0 = Elem.empotramiento(b, g.L, g.c, g.s)
    local kc, fc = Elem.condensar(k0, f0, g.ri, g.rj)
    local bi, bj = 3 * (b.ni - 1), 3 * (b.nj - 1)
    local d = { dg[bi + 1], dg[bi + 2], dg[bi + 3], dg[bj + 1], dg[bj + 2], dg[bj + 3] }
    local dl = Elem.a_local(d, g.c, g.s)
    if g.ri then dl[3] = 0 end
    if g.rj then dl[6] = 0 end
    local fl = {}
    for a = 1, 6 do
      local s = fc[a]
      for c2 = 1, 6 do s = s + kc[a][c2] * dl[c2] end
      fl[a] = s
    end
    fl[1], fl[4] = fl[1] - lam[e], fl[4] + lam[e]
    Elem.recuperar(k0, f0, g.ri, g.rj, dl)
    local fg = Elem.a_global(fl, g.c, g.s)
    local gi = { bi + 1, bi + 2, bi + 3, bj + 1, bj + 2, bj + 3 }
    for a = 1, 6 do suma_g[gi[a]] = suma_g[gi[a]] + fg[a] end
    local n1 = m.nodos[b.ni]
    res.barras[e] = { L = g.L, c = g.c, s = g.s, fl = fl, dl = dl, ni = b.ni, nj = b.nj, xi = n1.x, yi = n1.y }
    local fx, fy, mo = Elem.resultante(b, n1.x, n1.y, g.c, g.s, g.L)
    res.carga[1], res.carga[2], res.carga[3] = res.carga[1] + fx, res.carga[2] + fy, res.carga[3] + mo
  end
  for i, n in ipairs(m.nodos) do
    local b0 = 3 * (i - 1)
    res.d[i] = { dg[b0 + 1], dg[b0 + 2], (not sis.elim[i]) and dg[b0 + 3] or nil }
    if n.apoyo then
      local c, r = n.carga or {}, {}
      for k, campo in ipairs({ "fx", "fy", "mz" }) do
        if sis.tg[b0 + k] == 2 then r[k] = suma_g[b0 + k] - (c[campo] or 0) end
      end
      res.reac[i] = r
    end
    local c = n.carga
    if c then
      res.carga[1] = res.carga[1] + c.fx
      res.carga[2] = res.carga[2] + c.fy
      res.carga[3] = res.carga[3] + c.mz + n.x * c.fy - n.y * c.fx
    end
  end
  Esf.construir(m, res)
  return res
end

---------------------------------------------------------------------- contexto
local function calcular(modelo, k_ref)
  local C = { modelo = modelo }
  local lista = cargas(modelo)
  C.letras = letras(lista)
  C.viga, C.inclinada = forma(modelo)
  C.ref = (k_ref and modelo.barras[k_ref]) and k_ref or ref_auto(modelo)
  C.Lr = largo(modelo, modelo.barras[C.ref])
  C.sol = {}
  C.lista = lista
  for j = 1, #C.letras do
    local m, ok = escalar(modelo, C.Lr, lista, j)
    C.esc, C.ajustado = m, ok
    C.sol[j] = resolver(m)
  end
  -- tramos comunes a todas las letras; se unen los que no cambian en ninguna
  C.tramos = {}
  for e = 1, #modelo.barras do
    local out = {}
    for t, tr in ipairs(C.sol[1].barras[e].tramos) do
      local u = { x0 = tr.x0, x1 = tr.x1, M = {}, V = {}, th = {}, y = {} }
      for j = 1, #C.letras do
        local q = C.sol[j].barras[e].tramos[t]
        u.M[j], u.V[j], u.th[j], u.y[j] = q.M, q.V, q.th, q.y
      end
      local a, junta = out[#out], false
      if a then
        junta = true
        for j = 1, #C.letras do
          for _, c in ipairs({ "M", "V", "y" }) do
            local p, q = a[c][j], u[c][j]
            for k = 0, 4 do
              local x = a.x0 + (u.x1 - a.x0) * k / 4
              if abs(P.eval(p, x) - P.eval(q, x)) > 1e-9 then junta = false end
            end
          end
        end
      end
      if junta then a.x1 = u.x1 else out[#out + 1] = u end
    end
    C.tramos[e] = out
  end
  return C
end

-- suma simbolica de una magnitud: vals[j] = coeficiente unitario de la letra j
local function formula(C, vals, base, ei)
  local t = {}
  for j, l in ipairs(C.letras) do
    local c = coef(vals[j])
    if c then t[#t + 1] = { c = c, letra = l.nombre, e = base + SALTO[l.fam], ei = ei } end
  end
  return t
end

-- polinomio en x (tramo) como lista de terminos; base = la de la magnitud
local function poli(C, polis, base, ei)
  local t = {}
  for k = 0, 5 do
    for j, l in ipairs(C.letras) do
      local c = coef(polis[j][k + 1] or 0)
      if c then t[#t + 1] = { c = c, letra = l.nombre, e = base + SALTO[l.fam] - k, k = k, ei = ei } end
    end
  end
  return t
end

-- factor fisico de la letra j (kN, LG.u): letra · L^(base + salto), y /EI si es deformacion
local function fisico(C, j, base)
  local l = C.letras[j]
  local f = l.val * C.Lr ^ (base + SALTO[l.fam])
  if base >= GIRO then f = f / C.EI end
  return f
end

-- valor numerico (kN, LG.u) con los coeficientes que se escriben
local function valor(C, vals, base)
  local s = 0
  for j = 1, #C.letras do
    local c = coef(vals[j])
    if c then s = s + c.v * fisico(C, j, base) end
  end
  return s
end

---------------------------------------------------------------------- aplica
local function distinto(a, b) return abs((a or 0) - (b or 0)) > 1e-9 * max(abs(a or 0), abs(b or 0)) end

-- true si reacciones, V(x) y M(x) salen como fraccion
local function limpio(C)
  for j = 1, #C.letras do
    local s = C.sol[j]
    local v = {}
    for _, r in pairs(s.reac) do for k = 1, 3 do v[#v + 1] = r[k] end end
    for _, b in ipairs(s.barras) do
      for _, t in ipairs(b.tramos) do
        for _, p in ipairs({ t.M, t.V }) do
          for _, x in ipairs(p) do v[#v + 1] = x end
        end
      end
    end
    for _, x in pairs(v) do
      local c = coef(x)
      if c and not c.p then return false end
    end
  end
  return true
end

function R.aplica(modelo, res)
  if not res then return false, "Primero hay que poder resolver la estructura." end
  if modelo.bielas then return false, "No aplica con rodillos inclinados." end
  local nb = #modelo.barras
  if nb > MAX_BARRAS then return false, "No aplica: más de " .. MAX_BARRAS .. " barras." end
  local b1 = modelo.barras[1]
  local gx = false
  for e, b in ipairs(modelo.barras) do
    if b.GAs then return false, "No aplica con cortante (Timoshenko)." end
    if b.resorte then return false, "No aplica con resortes." end
    if b.rigida then return false, "No aplica: secciones distintas (barra rígida)." end
    if b.tipo == "cercha" then return false, "Solo vigas y pórticos: la barra " .. e .. " es de cercha." end
    if distinto(b.E, b1.E) or distinto(b.I, b1.I) or (not modelo.rel and distinto(b.A, b1.A)) then
      return false, "No aplica: secciones distintas entre barras."
    end
    for _, q in ipairs(b.cargas or {}) do
      if q.t == "T" then return false, "No aplica con temperatura ni error de fabricación." end
      if q.t == "m" then return false, "No aplica con momento repartido." end
      if q.dir == "GX" then gx = true end
    end
  end
  for _, n in ipairs(modelo.nodos) do
    local a = n.apoyo
    if a then
      if (a.kx or 0) > 0 or (a.ky or 0) > 0 or (a.kr or 0) > 0 then return false, "No aplica con resortes." end
      if (a.ux and (a.dx or 0) ~= 0) or (a.uy and (a.dy or 0) ~= 0) or (a.rz and (a.drz or 0) ~= 0) then
        return false, "No aplica con asentamientos."
      end
    end
  end
  local lista = cargas(modelo)
  if #lista == 0 then return false, "No hay cargas que poner en letras." end
  local n = #letras(lista)
  if n > MAX_LETRAS then
    return false, "No aplica: harían falta " .. n .. " letras (máximo " .. MAX_LETRAS .. ")."
  end
  local _, inc = forma(modelo)
  if (inc or gx) and not limpio(calcular(modelo)) then
    return false, "No aplica: con " .. (inc and "barras inclinadas" or "cargas en X global")
      .. " los coeficientes no salen como fracciones."
  end
  return true
end

local function k_ref(op) return op and op.L and op.L[1] end

function R.opciones(modelo, res, op)
  if not R.aplica(modelo, res) or #modelo.barras < 2 then return {} end
  local items = {}
  for e, b in ipairs(modelo.barras) do
    items[e] = "Barra " .. e .. " (L = " .. num((largo(modelo, b))) .. " " .. LG.u .. ")"
  end
  local k = k_ref(op)
  return { { id = "L", titulo = "Luz de referencia L", items = items, n = 1,
    sel = { (k and items[k]) and k or ref_auto(modelo) } } }
end

---------------------------------------------------------------------- capitulos
local function unidad_de(C, fam)
  local u = C.u
  if fam == "w" then return u.uF .. "/" .. LG.u end
  return fam == "P" and u.uF or u.uM
end

local function cap_datos(C)
  local B = {}
  local m, u = C.modelo, C.u
  add(B, "p", "Fórmulas con las cargas y la luz en letras.")
  add(B, "h", "Letras")
  local filas = { { "L", num(C.Lr) .. " " .. LG.u, "luz (barra " .. C.ref .. ")" } }
  for _, l in ipairs(C.letras) do
    filas[#filas + 1] = { l.nombre, num(l.val * u.F) .. " " .. unidad_de(C, l.fam), l.que }
  end
  filas[#filas + 1] = { "EI", num(C.EI * u.F) .. " " .. u.uF .. "·" .. LG.u .. "²", "igual en todas" }
  Tab(B, { "Letra", "Valor", "Qué es" }, filas)
  add(B, "p", "Cada letra vale lo que dice la tabla. El sentido de la carga va en el signo de la fórmula.")
  add(B, "h", "Barras y cargas")
  for e, b in ipairs(m.barras) do
    local g = C.esc.barras[e]
    local L = largo(C.esc, g)
    add(B, "p", "Barra " .. e .. " (nodos " .. b.ni .. "-" .. b.nj .. "): largo " .. enL(L) .. ".")
    for k, q in ipairs(b.cargas or {}) do
      local x = g.cargas[k]
      local v = {}
      for _, c in ipairs(C.lista) do
        if c.obj == q then
          local r = coef(c.r)
          v[c.campo] = (r.s < 0 and MENOS or "") .. termino(r, C.letras[c.j].nombre, 0, 0)
        end
      end
      local dir = (q.dir == "GX" and "en X") or (q.dir == "L" and "normal a la barra")
        or (q.dir == "LX" and "axial") or "en Y"
      if q.t == "P" then
        add(B, "ec", "puntual " .. (v.p or "0") .. " " .. dir .. ", " .. x_igual(x.a, "a"))
      elseif q.t == "M" then
        add(B, "ec", "momento " .. (v.m or "0") .. ", " .. x_igual(x.a, "a"))
      elseif q.t == "w" then
        local s = v.w1 or "0"
        if (v.w2 or "0") ~= s then s = "de " .. s .. " a " .. (v.w2 or "0") end
        add(B, "ec", "repartida " .. s .. " " .. dir .. ", x de " .. enL(x.a) .. " a " .. enL(x.b))
      end
    end
  end
  for i, n in ipairs(m.nodos) do
    for _, c in ipairs(C.lista) do
      if c.obj == n.carga then
        local r = coef(c.r)
        local que = (c.campo == "fx" and "Fx") or (c.campo == "fy" and "Fy") or "momento"
        add(B, "p", "Nodo " .. i .. ": " .. que .. " = " .. (r.s < 0 and MENOS or "")
          .. termino(r, C.letras[c.j].nombre, 0, 0))
      end
    end
  end
  if not C.ajustado then
    add(B, "p", "Hay posiciones que no son una fracción sencilla de L: van con decimales (≈).")
  end
  if not C.viga then
    add(B, "h", "Hipótesis")
    add(B, "p", "En pórticos las barras se toman sin cambio de longitud (EA muy grande). Con la "
      .. "deformación axial, el resto de la app da valores algo distintos.")
  end
  return B
end

local RN = { "Rx", "Ry", "M" }
local BASE_R = { FUERZA, FUERZA, MOMENTO }

local function por_letra(C, f)
  local v = {}
  for j = 1, #C.letras do v[j] = f(C.sol[j]) end
  return v
end

-- reacciones: { {nodo, k, vals} }
local function reacciones(C)
  local t = {}
  for i = 1, #C.modelo.nodos do
    local r = C.sol[1].reac[i]
    for k = 1, 3 do
      if r and r[k] then
        t[#t + 1] = { nodo = i, k = k, vals = por_letra(C, function(s) return s.reac[i][k] end) }
      end
    end
  end
  return t
end

local function cap_reac(C)
  local B = {}
  add(B, "p", "Positivas: Rx a la derecha, Ry hacia arriba, M antihorario.")
  local ult
  for _, r in ipairs(reacciones(C)) do
    if r.nodo ~= ult then add(B, "h", "Nodo " .. r.nodo); ult = r.nodo end
    local s, ex = suma(formula(C, r.vals, BASE_R[r.k]))
    add(B, "ec", igual(RN[r.k], s, ex))
  end
  return B
end

local function titulo_barra(C, e)
  local b = C.modelo.barras[e]
  return "Barra " .. e .. " (" .. b.ni .. "-" .. b.nj .. ")"
end

local function cap_vm(C)
  local B = {}
  add(B, "p", "x desde el primer nodo de cada barra. M positivo tracciona abajo (cara local −y).")
  for e, T in ipairs(C.tramos) do
    add(B, "h", titulo_barra(C, e))
    for _, t in ipairs(T) do
      add(B, "p", "x de " .. enL(t.x0) .. " a " .. enL(t.x1) .. ":")
      local s, ex = suma(poli(C, t.V, FUERZA))
      add(B, "ec", igual("V(x)", s, ex))
      s, ex = suma(poli(C, t.M, MOMENTO))
      add(B, "ec", igual("M(x)", s, ex))
    end
  end
  return B
end

---------------------------------------------------------------------- maximos
-- puntos candidatos de una barra: bordes de tramo y ceros de la derivada; val(j, tramo, x)
local function candidatos(T, poli_de, deriv_de)
  local out = {}
  for _, t in ipairs(T) do
    local d = deriv_de(t)
    local p = poli_de(t)
    out[#out + 1] = { x = t.x0, v = P.eval(p, t.x0), t = t }
    for _, x in ipairs(P.roots_in(d, t.x0, t.x1)) do
      if x > t.x0 + 1e-9 and x < t.x1 - 1e-9 then out[#out + 1] = { x = x, v = P.eval(p, x), t = t } end
    end
    out[#out + 1] = { x = t.x1, v = P.eval(p, t.x1), t = t }
  end
  return out
end

-- mejor valor segun signo (+1 mayor, -1 menor) y las abscisas donde se da
local function mejor(c, signo, tol)
  local m
  for _, q in ipairs(c) do
    if not m or signo * q.v > signo * m then m = q.v end
  end
  local xs = {}
  for _, q in ipairs(c) do
    if abs(q.v - m) <= tol and (not xs[1] or q.x - xs[#xs] > 1e-7) then xs[#xs + 1] = q.x end
  end
  return m, xs
end

local function donde(xs)
  if #xs == 1 then return x_igual(xs[1], "en x") end
  local t, ex = {}, true
  for i = 1, min(#xs, 3) do
    local s, e = enL(xs[i])
    t[i], ex = s, ex and e
  end
  local ult = table.remove(t)
  return "en x" .. (ex and " = " or " ≈ ") .. concat(t, ", ") .. " y " .. ult
end

-- polinomio de la magnitud c ("M" | "y") con los valores actuales, en t = x/L
local function combinado(C, tr, c, base)
  local p = { 0 }
  for j = 1, #C.letras do p = P.add(p, P.scale(tr[c][j], fisico(C, j, base))) end
  return p
end

-- una linea "nombre = formula en x = ..." (una letra) o numerica (varias)
local function extremo(C, B, T, c, base, signo, nombre, factor, unidad)
  local una = #C.letras == 1
  local function pol(t) return una and t[c][1] or combinado(C, t, c, base) end
  local function der(t) return P.deriv(pol(t)) end
  local cand = candidatos(T, pol, der)
  local esc = 0
  for _, q in ipairs(cand) do esc = max(esc, abs(q.v)) end
  if esc <= RUIDO then return false end
  local v, x
  if signo == 0 then
    -- la de mayor valor absoluto (si empatan los dos signos, la positiva)
    v, x = mejor(cand, 1, 1e-9 * esc)
    local b, xb = mejor(cand, -1, 1e-9 * esc)
    if abs(b) > abs(v) * (1 + 1e-9) then v, x = b, xb end
  else
    v, x = mejor(cand, signo, 1e-9 * esc)
    if v * signo <= 1e-9 * esc then return false end
  end
  if una then
    local l = C.letras[1]
    local k = coef(v)
    if not k then return false end
    local s, ex = suma({ { c = k, letra = l.nombre, e = base + SALTO[l.fam], ei = base >= GIRO } })
    add(B, "ec", igual(nombre, s, ex) .. " " .. donde(x))
  else
    local s = {}
    for i = 1, min(#x, 3) do s[i] = num(x[i] * C.Lr) end
    add(B, "ec", nombre .. " = " .. num(v * factor) .. " " .. unidad .. " en x = " .. concat(s, ", ") .. " " .. LG.u)
  end
  return true
end

local function cap_max(C)
  local B = {}
  if #C.letras == 1 then
    add(B, "p", "Máximos de M en cada barra (x desde su primer nodo).")
  else
    add(B, "p", "Con varias letras, el máximo y su posición dependen de los valores. Se dan con los "
      .. "números actuales.")
  end
  for e, T in ipairs(C.tramos) do
    add(B, "h", titulo_barra(C, e))
    local a = extremo(C, B, T, "M", MOMENTO, 1, "M máx", C.u.F, C.u.uM)
    local b = extremo(C, B, T, "M", MOMENTO, -1, "M mín", C.u.F, C.u.uM)
    if not (a or b) then add(B, "ec", "M = 0 en toda la barra") end
  end
  return B
end

---------------------------------------------------------------------- flechas y giros
local function cap_def(C)
  local B = {}
  add(B, "p", "EI queda en letra. v transversal a la barra, positiva hacia su +y local (arriba en "
    .. "una barra de izquierda a derecha). Giro θ antihorario.")
  add(B, "h", "Flecha máxima de cada barra")
  local D, uD = C.u.D, C.u.uD
  for e, T in ipairs(C.tramos) do
    add(B, "p", titulo_barra(C, e) .. ":")
    if not extremo(C, B, T, "y", DESP, 0, "v", D, uD) then add(B, "ec", "v = 0 en toda la barra") end
  end
  add(B, "h", "Giros y desplazamientos de nodos")
  for i = 1, #C.modelo.nodos do
    local lineas = {}
    local function pon(nombre, vals, base)
      local t = formula(C, vals, base, true)
      if #t > 0 then
        local s, ex = suma(t)
        lineas[#lineas + 1] = igual(nombre, s, ex)
      end
    end
    pon("ux", por_letra(C, function(s) return s.d[i][1] end), DESP)
    pon("uy", por_letra(C, function(s) return s.d[i][2] end), DESP)
    if C.sol[1].d[i][3] then
      pon("θ", por_letra(C, function(s) return s.d[i][3] end), GIRO)
    else
      for e, b in ipairs(C.modelo.barras) do
        if b.ni == i or b.nj == i then
          pon("θ (barra " .. e .. ")", por_letra(C, function(s)
            local tr = s.barras[e].tramos
            if b.ni == i then return P.eval(tr[1].th, 0) end
            return P.eval(tr[#tr].th, s.barras[e].L)
          end), GIRO)
        end
      end
    end
    add(B, "p", "Nodo " .. i .. (#lineas == 0 and ": no se mueve ni gira." or ":"))
    for _, s in ipairs(lineas) do add(B, "ec", s) end
  end
  return B
end

---------------------------------------------------------------------- equilibrio simbolico
-- { {nombre, terms = { {c, letra, e} }, base} }, exacto
local function equilibrio(C)
  local eqs = { { nombre = "ΣFx", base = FUERZA }, { nombre = "ΣFy", base = FUERZA },
    { nombre = "ΣM", base = MOMENTO } }
  local exacto = true
  local reac = reacciones(C)
  for k, q in ipairs(eqs) do
    q.terms = {}
    local function pon(v, l, base)
      local c = coef(v)
      if c then
        exacto = exacto and c.p ~= nil
        q.terms[#q.terms + 1] = { c = c, letra = l.nombre, e = base + SALTO[l.fam] }
      end
    end
    for j, l in ipairs(C.letras) do
      for _, r in ipairs(reac) do
        local n = C.esc.nodos[r.nodo]
        if r.k == k then pon(r.vals[j], l, q.base)
        elseif k == 3 and r.k == 2 then pon(n.x * r.vals[j], l, MOMENTO)
        elseif k == 3 and r.k == 1 then pon(-n.y * r.vals[j], l, MOMENTO) end
      end
      pon(C.sol[j].carga[k], l, q.base)
    end
  end
  return eqs, exacto
end

-- Comprobacion con la calculadora (tecla x): cada suma simbolica debe dar 0
local function con_cas(C)
  local PRE = "Comprobación con CAS: "
  local eqs, exacto = equilibrio(C)
  if not exacto then
    return false, "p", PRE .. "hay coeficientes decimales y el CAS no puede dar 0 exacto."
  end
  local n = 0
  for _, q in ipairs(eqs) do
    local t = {}
    for _, x in ipairs(q.terms) do
      t[#t + 1] = "(" .. (x.c.s * x.c.p) .. "/" .. x.c.q .. ")*" .. x.letra .. "*l^(" .. x.e .. ")"
    end
    if #t > 0 then
      local ex = concat(t, "+")
      local ok, r = pcall(math.evalStr, "expand(" .. ex .. ")")
      if not ok or type(r) ~= "string" then
        return false, "p", PRE .. "no se pudo, el CAS no contestó."
      end
      if r ~= "0" then
        if r == ex or r == "expand(" .. ex .. ")" then
          return false, "p", PRE .. "el CAS no simplificó " .. q.nombre .. "."
        end
        return false, "mal", PRE .. "NO coincide: " .. q.nombre .. " = " .. r .. "."
      end
      n = n + 1
    end
  end
  return true, "ok", "CAS: las " .. n .. " sumas de equilibrio simbólico dan 0."
end

---------------------------------------------------------------------- comprobacion numerica
local function cap_comprob(C)
  local B = {}
  local u = C.u
  local modelo, res, tol = C.modelo, C.res, 1e-6
  if not C.viga then
    -- referencia: el motor con las areas × 1e4 (barras practicamente sin cambio de longitud)
    local m = { nodos = modelo.nodos, barras = {} }
    for e, b in ipairs(modelo.barras) do
      local q = {}
      for k, v in pairs(b) do q[k] = v end
      q.A = b.A * 1e4
      m.barras[e] = q
    end
    res, tol = S.resolver(m), 1e-5
  end
  add(B, "p", "Se sustituyen los valores de la tabla en las fórmulas y se compara con "
    .. (C.viga and "el motor de la app." or "el motor, con las áreas × 10000."))
  local peor = 0
  if res then
    local filas = {}
    local escF, escM = 0, 0
    local reac = reacciones(C)
    for _, r in ipairs(reac) do
      r.motor = res.reac[r.nodo][({ "rx", "ry", "mz" })[r.k]]
      r.formula = valor(C, r.vals, BASE_R[r.k])
    end
    for j = 1, #C.letras do
      escF, escM = max(escF, abs(fisico(C, j, FUERZA))), max(escM, abs(fisico(C, j, MOMENTO)))
    end
    for _, r in ipairs(reac) do
      local esc = r.k == 3 and escM or escF
      peor = max(peor, abs(r.formula - r.motor) / esc)
      local function t(v) return num(abs(v) <= 1e-7 * esc and 0 or v * u.F) end
      filas[#filas + 1] = { RN[r.k] .. " nodo " .. r.nodo, t(r.formula), t(r.motor),
        r.k == 3 and u.uM or u.uF }
    end
    add(B, "h", "Reacciones")
    Tab(B, { "Valor", "Fórmula", "Motor", "Unidad" }, filas)

    add(B, "h", "M y v a media barra")
    filas = {}
    local escv = 0
    for j = 1, #C.letras do escv = max(escv, abs(fisico(C, j, DESP))) end
    for e, T in ipairs(C.tramos) do
      local L = C.sol[1].barras[e].L
      local tr = T[#T]
      for _, t in ipairs(T) do
        if L / 2 < t.x1 - 1e-9 then tr = t; break end
      end
      local function en(c, base)
        local s = 0
        for _, x in ipairs(poli(C, tr[c], base)) do
          for j, l in ipairs(C.letras) do
            if l.nombre == x.letra then s = s + x.c.v * fisico(C, j, base) * (L / 2) ^ x.k end
          end
        end
        return s
      end
      local Ls = res.barras[e].L
      local _, _, Mm, _, vm = Esf.eval(res, e, Ls * (0.5 + 1e-10))
      local M, v = en("M", MOMENTO), en("y", DESP)
      peor = max(peor, abs(M - Mm) / escM, abs(v - vm) / escv)
      local function t(q, esc, f) return num(abs(q) <= 1e-7 * esc and 0 or q * f) end
      filas[#filas + 1] = { "M barra " .. e, t(M, escM, u.F), t(Mm, escM, u.F), u.uM }
      filas[#filas + 1] = { "v barra " .. e, t(v, escv, u.D), t(vm, escv, u.D), u.uD }
    end
    Tab(B, { "Valor", "Fórmula", "Motor", "Unidad" }, filas)
    add(B, peor <= tol and "ok" or "mal",
      peor <= tol and "Las fórmulas dan los resultados del motor." or "Las fórmulas NO coinciden con el motor.")
  else
    add(B, "p", "No se pudo resolver la referencia: sin comparación.")
  end

  local eqs, exacto = equilibrio(C)
  if exacto then
    add(B, "h", "Equilibrio en letras")
    add(B, "p", "Reacciones más cargas (momentos respecto al nodo 1):")
    for _, q in ipairs(eqs) do
      if #q.terms > 0 then
        -- suma por letra y potencia de L: debe cancelarse
        local acum = {}
        for _, x in ipairs(q.terms) do
          local k = x.letra .. " " .. x.e
          acum[k] = (acum[k] or 0) + x.c.v
        end
        local cero = true
        for _, v in pairs(acum) do cero = cero and abs(v) < 1e-9 end
        add(B, "ec", q.nombre .. ": " .. suma(q.terms) .. (cero and " = 0" or " ≠ 0"))
        if not cero then add(B, "mal", q.nombre .. " no se cumple.") end
      end
    end
  end
  return B
end

---------------------------------------------------------------------- documento
function R.generar(modelo, res, u, op)
  local C
  local function ctx()
    if not C then
      C = calcular(modelo, k_ref(op))
      C.res, C.u = res, u
      C.EI = modelo.barras[1].E * modelo.barras[1].I
    end
    return C
  end
  local caps = {}
  local function cap(titulo, f)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return f(ctx()) end }
  end
  cap("Datos y letras", cap_datos)
  cap("Reacciones", cap_reac)
  cap("V(x) y M(x)", cap_vm)
  cap("Momentos máximos", cap_max)
  cap("Flechas y giros", cap_def)
  cap("Comprobación", cap_comprob)
  return { metodo = R.nombre, caps = caps, cas = function() return con_cas(ctx()) end }
end

return R
