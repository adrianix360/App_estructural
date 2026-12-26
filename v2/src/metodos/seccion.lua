-- metodos/seccion.lua: esfuerzos en una seccion (docs/memoria.md §1, §2, §5, §23 y §26). Sin interfaz.
-- Corta la barra en x (desde el nodo i) y hace el equilibrio de cada trozo, en ejes locales
-- x' (de i a j), y' (90° antihorario). Momentos respecto al corte, antihorario +:
--   izquierda:  N + ΣFx' = 0,  −V + ΣFy' = 0,   M + ΣM = 0
--   derecha:   −N + ΣFx' = 0,   V + ΣFy' = 0,  −M + ΣM = 0
local LG = require("core.largo")
local Elem = require("core.elemento")
local E = require("core.esfuerzos")
local P = require("core.poly")
local F = require("metodos.fuerzas")
local Rig = require("metodos.rigidez") -- se reutiliza su capitulo "Datos"

local Fb = F.base
local num, par, limpio = Fb.num, Fb.par, Fb.limpio
local add, H, Pf, Ec, Tab = Fb.add, Fb.H, Fb.Pf, Fb.Ec, Fb.Tab

local abs, max, min = math.abs, math.max, math.min
local concat = table.concat

local R = { id = "seccion", nombre = "Esfuerzos en una sección" }
R.cortante = true

local DIR = { GY = "en Y global", GX = "en X global", L = "normal a la barra", LX = "según la barra" }
local ANTES, DESPUES = "antes", "despues"

---------------------------------------------------------------------- eleccion
local function es_cercha(modelo)
  for _, b in ipairs(modelo.barras) do
    if not (b.tipo == "cercha" or (b.rot_i and b.rot_j)) then return false end
  end
  return true
end

-- extremo de |campo| en la barra: valor absoluto y abscisa (el primero si empatan)
local function mayor(res, e, campo)
  local v, x = 0, nil
  for _, p in ipairs(E.extremos(res, e, campo)) do
    if abs(p.val) > v * (1 + 1e-9) + 1e-12 then v, x = abs(p.val), p.x end
  end
  return v, x
end

local function acotar(a, L) return max(0, min(L, a)) end

-- escala de fuerzas de toda la estructura (para limpiar el ruido y comparar)
local function escala(modelo, res)
  local m = 1e-6
  for e, b in ipairs(modelo.barras) do
    local rb = res.barras[e]
    local L = rb.L
    m = max(m, abs(rb.fl[1]), abs(rb.fl[2]), abs(rb.fl[4]), abs(rb.fl[5]), abs(rb.fl[3]) / L, abs(rb.fl[6]) / L)
    for _, q in ipairs(b.cargas or {}) do
      if q.t == "P" then m = max(m, abs(q.p or 0))
      elseif q.t == "M" then m = max(m, abs(q.m or 0) / L)
      elseif q.t == "m" then m = max(m, abs(q.m or 0))
      elseif q.t == "w" then m = max(m, max(abs(q.w1 or 0), abs(q.w2 or q.w1 or 0)) * L)
      end
    end
  end
  return m
end

-- Lo vigente segun op (lo que no sirve pasa a automatico, con aviso)
local function elegir(modelo, res, op)
  local X = { avisos = {}, cercha = es_cercha(modelo) }
  local function aviso(s) X.avisos[#X.avisos + 1] = s end
  local nb = #modelo.barras
  local s = op and op.barra
  if s and #s > 0 then
    local e = s[1]
    if #s == 1 and type(e) == "number" and e >= 1 and e <= nb and e % 1 == 0 then
      X.barra = e
    else
      aviso("Barra: la elección no sirve. Se usa la automática.")
    end
  end
  if not X.barra then -- la de mayor |M| (en cerchas, |N|)
    local mejor = -1
    for e = 1, nb do
      local v = mayor(res, e, X.cercha and "N" or "M")
      if v > mejor * (1 + 1e-9) + 1e-12 then mejor, X.barra = v, e end
    end
  end
  local e = X.barra
  local rb = res.barras[e]
  local L = rb.L
  X.L, X.rb, X.b = L, rb, modelo.barras[e]
  X.esc = escala(modelo, res)

  local x
  s = op and op.x
  if s and #s > 0 then
    local v = s[1]
    if #s == 1 and type(v) == "number" and v >= -1e-9 * L and v <= L * (1 + 1e-9) then
      x = acotar(v, L)
    else
      aviso("x está fuera de la barra. Se usa la automática.")
    end
  end
  if not x then
    X.auto = true
    if X.cercha then
      x = L / 2
    else
      local v, xm = mayor(res, e, "M")
      x = (v > 1e-9 * X.esc * L) and xm or L / 2
    end
  end
  -- si cae (salvo redondeo) en un extremo o en una carga, es exactamente ahi
  local tol = 1e-7 * max(1, L)
  local function pegar(a) if abs(x - a) <= tol then x = a end end
  pegar(0); pegar(L)
  for _, q in ipairs(X.b.cargas or {}) do
    if q.t ~= "T" then pegar(acotar(q.a or 0, L)) end
    if q.t == "w" or q.t == "m" then pegar(acotar(q.b or L, L)) end
  end
  X.x = x
  -- hay salto si en x actua una carga puntual o un momento
  X.tol = 1e-9 * L
  for _, q in ipairs(X.b.cargas or {}) do
    if ((q.t == "P" and (q.p or 0) ~= 0) or (q.t == "M" and (q.m or 0) ~= 0))
        and abs(acotar(q.a or 0, L) - x) <= X.tol then X.salto = true end
  end
  X.lados = X.salto and { ANTES, DESPUES } or { DESPUES }
  return X
end

function R.aplica(modelo, res)
  if not res or not res.d or not res.barras or #modelo.barras == 0 then
    return false, "Primero hay que poder resolver la estructura."
  end
  return true
end

function R.opciones(modelo, res, op)
  if not R.aplica(modelo, res) then return {} end
  local X = elegir(modelo, res, op)
  local items = {}
  for e, b in ipairs(modelo.barras) do items[e] = "Barra " .. e .. " (" .. b.ni .. "-" .. b.nj .. ")" end
  return {
    { id = "barra", titulo = "Barra", items = items, n = 1, sel = { X.barra } },
    { id = "x", titulo = "x desde el nodo i", tipo = "num", valor = X.x, unidad = LG.u, min = 0, max = X.L },
  }
end

---------------------------------------------------------------------- cuerpo libre
-- Pedazos de la carga repartida q entre s0 y s1 (partidos donde w cambia de signo):
-- {s0, s1, w0, w1, R = area, s = posicion de la resultante}
local function pedazos(q, L, s0, s1)
  local a, b = acotar(q.a or 0, L), acotar(q.b or L, L)
  local u0, u1 = max(a, s0), min(b, s1)
  if b - a <= 1e-12 or u1 - u0 <= 1e-9 * L then return {} end
  local wa, wb = q.w1 or 0, q.w2 or q.w1 or 0
  local function w(s) return wa + (wb - wa) * (s - a) / (b - a) end
  local p0, p1 = w(u0), w(u1)
  local cortes = { { u0, p0 }, { u1, p1 } }
  if p0 * p1 < 0 then
    cortes = { { u0, p0 }, { u0 + (u1 - u0) * p0 / (p0 - p1), 0 }, { u1, p1 } }
  end
  local out = {}
  for i = 1, #cortes - 1 do
    local c0, c1 = cortes[i], cortes[i + 1]
    local l, w0, w1 = c1[1] - c0[1], c0[2], c1[2]
    if l > 1e-9 * L and (w0 ~= 0 or w1 ~= 0) then
      out[#out + 1] = { s0 = c0[1], s1 = c1[1], w0 = w0, w1 = w1, R = (w0 + w1) / 2 * l,
        s = c0[1] + l * (w0 + 2 * w1) / (3 * (w0 + w1)), cortada = u0 > a + 1e-9 * L or u1 < b - 1e-9 * L }
    end
  end
  return out
end

-- Fuerzas sobre el trozo izquierdo ("i") o derecho ("d"), con el corte justo antes o despues de
-- lo que actua en x. Filas {nom, fx, fy, d, m (momento respecto al corte), par = true, w = pedazo}.
-- Devuelve filas y N, V, M.
local function corte(C, trozo, lado)
  local rb, L, x, tol = C.rb, C.L, C.x, C.tol
  local izq = trozo == "i"
  local filas = {}
  local function fuerza(nom, fx, fy, s, w)
    filas[#filas + 1] = { nom = nom, fx = fx, fy = fy, d = s - x, m = (s - x) * fy, w = w }
  end
  local function par_(nom, m) filas[#filas + 1] = { nom = nom, fx = 0, fy = 0, m = m, par = true } end
  local fl = rb.fl
  if izq then
    fuerza("Nodo i", fl[1], fl[2], 0)
    par_("Par en i", fl[3])
  else
    fuerza("Nodo j", fl[4], fl[5], L)
    par_("Par en j", fl[6])
  end
  local function dentro(a)
    if abs(a - x) <= tol then
      if izq then return lado == DESPUES end
      return lado == ANTES
    end
    if izq then return a < x end
    return a > x
  end
  for _, q in ipairs(C.b.cargas or {}) do
    local a = acotar(q.a or 0, L)
    if q.t == "P" and dentro(a) then
      local kx, ky = Elem.comp_local(q.dir, rb.c, rb.s)
      fuerza("P, s=" .. num(a), (q.p or 0) * kx, (q.p or 0) * ky, a)
    elseif q.t == "M" and dentro(a) then
      par_("M, s=" .. num(a), q.m or 0)
    elseif q.t == "m" then
      local s0, s1 = max(a, izq and 0 or x), min(acotar(q.b or L, L), izq and x or L)
      if s1 - s0 > 1e-9 * L then
        par_("m " .. num(s0) .. " a " .. num(s1), (q.m or 0) * (s1 - s0))
      end
    elseif q.t == "w" then
      local kx, ky = Elem.comp_local(q.dir, rb.c, rb.s)
      for _, p in ipairs(pedazos(q, L, izq and 0 or x, izq and x or L)) do
        p.dir, p.kx, p.ky = q.dir or "GY", kx, ky
        fuerza("w " .. num(p.s0) .. " a " .. num(p.s1), p.R * kx, p.R * ky, p.s, p)
      end
    end
  end
  local sx, sy, sm = 0, 0, 0
  for _, f in ipairs(filas) do sx, sy, sm = sx + f.fx, sy + f.fy, sm + f.m end
  if izq then return filas, -sx, sy, -sm end
  return filas, sx, -sy, sm
end

-- N, V, M de core.esfuerzos justo antes o despues de x. Fuera del diagrama (antes de 0 o despues
-- de L, con carga en el extremo) son las fuerzas del nodo.
local function diagrama(C, lado)
  local rb, x, tol = C.rb, C.x, C.tol
  if lado == ANTES then
    if x <= tol then return -rb.fl[1], rb.fl[2], -rb.fl[3] end
    for _, t in ipairs(rb.tramos) do
      if abs(t.x1 - x) <= tol then return P.eval(t.N, x), P.eval(t.V, x), P.eval(t.M, x) end
    end
  elseif C.salto and x >= C.L - tol then
    return rb.fl[4], -rb.fl[5], rb.fl[6]
  end
  local N, V, M = E.eval(C.res, C.barra, x)
  return N, V, M
end

local function calcular(modelo, res, u, op)
  local C = elegir(modelo, res, op)
  C.modelo, C.res, C.u = modelo, res, u
  return C
end

---------------------------------------------------------------------- texto
local function fz(C, v) return num(limpio(v, C.esc) * C.u.F) end
local function mo(C, v) return num(limpio(v, C.esc * C.L) * C.u.F) end
local function fzp(C, v) return par(limpio(v, C.esc) * C.u.F) end
local function mop(C, v) return par(limpio(v, C.esc * C.L) * C.u.F) end
local function lon(C, v) return num(limpio(v, C.L)) end

local function donde(C, lado)
  if not C.salto then return "x = " .. lon(C, C.x) .. " " .. LG.u end
  return (lado == ANTES and "Justo antes de x = " or "Justo después de x = ") .. lon(C, C.x) .. " " .. LG.u
end

local function cap_datos(C)
  local B = {}
  for _, s in ipairs(C.avisos) do add(B, "mal", s) end
  H(B, "La sección")
  Ec(B, "barra " .. C.barra .. ": nodo i = " .. C.b.ni .. ", nodo j = " .. C.b.nj)
  Ec(B, "L = " .. num(C.L) .. " " .. LG.u)
  Ec(B, "x = " .. lon(C, C.x) .. " " .. LG.u .. " (desde el nodo i)")
  if C.auto then
    Pf(B, C.cercha and "x automática: la mitad de la barra."
      or "x automática: donde |M| es máximo (si M = 0, la mitad).")
  end
  if C.salto then Pf(B, "En x actúa una carga puntual: hay un valor antes y otro después.") end
  Pf(B, "Barra y x se cambian en Opciones (o).")
  for _, b in ipairs(Rig.generar(C.modelo, C.res, C.u).caps[1].bloques()) do B[#B + 1] = b end
  return B
end

local function giro(C, B, k, nodo, ext)
  local rb, u = C.rb, C.u
  local g = Elem.a_global(rb.fl, rb.c, rb.s)
  local c, s = limpio(rb.c, 1), limpio(rb.s, 1)
  local FX, FY = g[k], g[k + 1]
  H(B, "Extremo " .. ext .. " (nodo " .. nodo .. ")")
  Ec(B, "globales: FX = " .. fz(C, FX) .. " " .. u.uF .. ", FY = " .. fz(C, FY) .. " " .. u.uF)
  Ec(B, "Fx' = FX·cos + FY·sen")
  Ec(B, "Fx' = " .. fzp(C, FX) .. "·" .. par(c) .. " + " .. fzp(C, FY) .. "·" .. par(s)
    .. " = " .. fz(C, rb.fl[k]) .. " " .. u.uF)
  Ec(B, "Fy' = FY·cos − FX·sen")
  Ec(B, "Fy' = " .. fzp(C, FY) .. "·" .. par(c) .. " − " .. fzp(C, FX) .. "·" .. par(s)
    .. " = " .. fz(C, rb.fl[k + 1]) .. " " .. u.uF)
  Ec(B, "M" .. ext .. " = " .. mo(C, rb.fl[k + 2]) .. " " .. u.uM)
end

local function cap_extremo(C)
  local B = {}
  H(B, "Ejes locales")
  Pf(B, "x' va del nodo i al j; y' queda a 90° en sentido antihorario.")
  Ec(B, "cos = " .. num(limpio(C.rb.c, 1)) .. ", sen = " .. num(limpio(C.rb.s, 1)))
  Pf(B, "Son las fuerzas que el nodo hace sobre la barra, ya conocidas por la solución.")
  Pf(B, "Momentos: + antihorario.")
  giro(C, B, 1, C.b.ni, "i")
  return B
end

local function suma(t)
  if #t == 0 then return "0" end
  return concat(t, " + ")
end

local function un_corte(C, B, trozo, lado)
  local u = C.u
  local izq = trozo == "i"
  local filas, N, V, M = corte(C, trozo, lado)
  H(B, donde(C, lado))
  local rep = false
  for _, f in ipairs(filas) do
    local p = f.w
    if p then
      if not rep then Pf(B, "Resultantes de las cargas repartidas:"); rep = true end
      Pf(B, "w de s = " .. num(p.s0) .. " a " .. num(p.s1) .. " " .. LG.u .. ", " .. DIR[p.dir]
        .. (p.cortada and " (solo la parte de este trozo):" or ":"))
      Ec(B, "w: de " .. fz(C, p.w0) .. " a " .. fz(C, p.w1) .. " " .. u.uF .. "/" .. LG.u)
      Ec(B, "R = (" .. fzp(C, p.w0) .. " + " .. fzp(C, p.w1) .. ")/2·" .. num(p.s1 - p.s0)
        .. " = " .. fz(C, p.R) .. " " .. u.uF)
      Ec(B, "en s = " .. num(p.s) .. " " .. LG.u .. ", a " .. lon(C, abs(f.d)) .. " " .. LG.u .. " del corte")
    end
  end
  local t, tx, ty, tm = {}, {}, {}, {}
  for i, f in ipairs(filas) do
    t[i] = { f.nom, f.par and "-" or fz(C, f.fx), f.par and "-" or fz(C, f.fy),
      f.par and "-" or lon(C, f.d), mo(C, f.m) }
    if limpio(f.fx, C.esc) ~= 0 then tx[#tx + 1] = fzp(C, f.fx) end
    if limpio(f.fy, C.esc) ~= 0 then ty[#ty + 1] = fzp(C, f.fy) end
    if limpio(f.m, C.esc * C.L) ~= 0 then tm[#tm + 1] = mop(C, f.m) end
  end
  Tab(B, { "Fuerza", "Fx' [" .. u.uF .. "]", "Fy' [" .. u.uF .. "]", "d [" .. LG.u .. "]", "M [" .. u.uM .. "]" }, t)
  Ec(B, "ΣFx' = 0: " .. (izq and "N + " or "−N + ") .. suma(tx) .. " = 0")
  Ec(B, "N = " .. fz(C, N) .. " " .. u.uF)
  Ec(B, "ΣFy' = 0: " .. (izq and "−V + " or "V + ") .. suma(ty) .. " = 0")
  Ec(B, "V = " .. fz(C, V) .. " " .. u.uF)
  Ec(B, "ΣM = 0: " .. (izq and "M + " or "−M + ") .. suma(tm) .. " = 0")
  Ec(B, "M = " .. mo(C, M) .. " " .. u.uM)
end

local function cap_corte(C, trozo)
  local B = {}
  local izq = trozo == "i"
  H(B, izq and "Trozo de 0 a x" or "Trozo de x a L")
  Pf(B, izq and "En el corte van N (tracción, +x'), V (hacia −y') y M (antihorario)."
    or "En el corte van N (tracción, −x'), V (hacia +y') y M (horario).")
  Pf(B, "d: posición de la fuerza menos x. Momentos respecto al corte, antihorario +: d·Fy' o el par.")
  local hay_t = false
  for _, q in ipairs(C.b.cargas or {}) do if q.t == "T" then hay_t = true end end
  if hay_t then Pf(B, "La temperatura no es una fuerza: su efecto ya está en las de los nodos.") end
  if not izq then giro(C, B, 4, C.b.nj, "j") end
  for _, lado in ipairs(C.lados) do un_corte(C, B, trozo, lado) end
  return B
end

-- cara del lado −y' (la traccionada con M > 0)
local function cara(C, positivo)
  local c, s = C.rb.c, C.rb.s
  local signo = positivo and 1 or -1
  if abs(c) > 1e-6 then
    return (c * signo > 0) and "la cara inferior" or "la cara superior"
  end
  return (s * signo > 0) and "la cara derecha" or "la cara izquierda"
end

local function cap_resultado(C)
  local B, u = {}, C.u
  local A = C.b.A
  for _, lado in ipairs(C.lados) do
    local _, N, V, M = corte(C, "i", lado)
    N, V, M = limpio(N, C.esc), limpio(V, C.esc), limpio(M, C.esc * C.L)
    H(B, donde(C, lado))
    Ec(B, "N = " .. fz(C, N) .. " " .. u.uF)
    Pf(B, N > 0 and "Tracción." or N < 0 and "Compresión." or "Sin fuerza axial.")
    Ec(B, "V = " .. fz(C, V) .. " " .. u.uF)
    Pf(B, V > 0 and "Positivo: el par de cortantes gira el elemento en sentido horario."
      or V < 0 and "Negativo: el par de cortantes gira el elemento en sentido antihorario." or "Sin cortante.")
    Ec(B, "M = " .. mo(C, M) .. " " .. u.uM)
    if M ~= 0 then
      Pf(B, "Tracciona " .. cara(C, M > 0) .. " (lado " .. (M > 0 and "−y'" or "+y'") .. ").")
    else
      Pf(B, "Sin momento: ninguna cara se tracciona por flexión.")
    end
    if A and A > 0 then
      Ec(B, "σ = N/A = " .. fzp(C, N) .. "/" .. num(A) .. " " .. LG.u .. "² = " .. num(N / A * u.F) .. " " .. u.uF .. "/" .. LG.u .. "²")
      if u.uE == "ksi" or u.uE == "psi" then Ec(B, "σ = " .. num(N / A * u.E) .. " " .. u.uE)
      else Ec(B, "σ = " .. num(N / A * LG.f * LG.f / 1000) .. " MPa") end
    end
  end
  Pf(B, "σ es solo la parte axial: no incluye la flexión.")
  return B
end

local function cap_comprob(C)
  local B, u = {}, C.u
  local bien = true
  for _, lado in ipairs(C.lados) do
    local _, Ni, Vi, Mi = corte(C, "i", lado)
    local _, Nd, Vd, Md = corte(C, "d", lado)
    local N, V, M = diagrama(C, lado)
    local filas = {}
    local function fila(nom, a, b, d, esc, f)
      if abs(a - d) > 1e-6 * esc or abs(b - d) > 1e-6 * esc then bien = false end
      filas[#filas + 1] = { nom, f(C, a), f(C, b), f(C, d) }
    end
    fila("N [" .. u.uF .. "]", Ni, Nd, N, C.esc, fz)
    fila("V [" .. u.uF .. "]", Vi, Vd, V, C.esc, fz)
    fila("M [" .. u.uM .. "]", Mi, Md, M, C.esc * C.L, mo)
    H(B, donde(C, lado))
    Tab(B, { "Valor", "izquierda", "derecha", "diagrama" }, filas)
  end
  Pf(B, "Diagrama: el que dibuja la app, integrado desde el nodo i.")
  if C.salto and (C.x <= C.tol or C.x >= C.L - C.tol) then
    Pf(B, "Fuera de la barra, junto al nodo, el diagrama son las fuerzas del nodo.")
  end
  add(B, bien and "ok" or "mal", bien and "Los dos cortes y el diagrama coinciden."
    or "Los cortes NO coinciden con el diagrama.")
  return B
end

---------------------------------------------------------------------- API
function R.generar(modelo, res, u, op)
  local C = calcular(modelo, res, u, op)
  local caps = {}
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(C) end }
  end
  cap("Datos", cap_datos)
  cap("Fuerzas en el extremo i", cap_extremo)
  cap("Corte por la izquierda", function() return cap_corte(C, "i") end)
  cap("Corte por la derecha", function() return cap_corte(C, "d") end)
  cap("Resultado", cap_resultado)
  cap("Comprobación", cap_comprob)
  return { metodo = R.nombre, caps = caps }
end

R.base = { calcular = calcular, corte = corte, diagrama = diagrama }

return R
