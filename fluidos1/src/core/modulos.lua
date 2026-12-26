-- core/modulos.lua - Registro de modulos, datos, incognita y calculo.
-- Un modulo: { id, nom, sub, sis, campos, tablas, sal, calc = fn(c, R, u, t), fig = fn(F, c, v, u, t), ejemplos }
--   campo = { id, sim, etq, dim, ud = unidad preferida, tipo = "num"|"opcion", def (en N, m, s), ops, si = fn(c), opc, pos, neg, min, max }
--   sal   = { { id, etq, dim, neg, si } }: resultados (R.v[id]) que se pueden dar como dato para hallar un campo
--   tabla = { id, tit, cols = { { id, etq, dim, opc, pos, neg } }, fila, que, min }
local U = require("core.unid")
local Res = require("core.res")
local Fig = require("core.fig")
local N = U.N
local M = { fam = {}, por = {}, datos = {} }

M.fam = {
  { nom = "Propiedades", sub = "densidad, viscosidad", mods = {} },
  { nom = "Manometría", sub = "presión, tubo en U", mods = {} },
  { nom = "Superficies planas", sub = "paredes y compuertas", mods = {} },
  { nom = "Superficies curvas", sub = "arcos, prisma, esfera", mods = {} },
  { nom = "Compuertas", sub = "bisagra, plana, curva, L", mods = {} },
  { nom = "Presas", sub = "volteo y deslizamiento", mods = {} },
  { nom = "Flotación", sub = "calado, GM, tapón", mods = {} },
  { nom = "Equilibrio relativo", corto = "Equil. relativo", sub = "aceleración y giro", mods = {} },
  { nom = "Bernoulli", sub = "energía, orificios", mods = {} },
  { nom = "Cantidad de movimiento", corto = "Cant. movimiento", sub = "codos, chorros, Pelton", mods = {} },
}
local ARCH = { "propied", "manome", "planas", "curvas", "compuer", "presas", "flota", "relativo", "bernou", "movim" }
for f, a in ipairs(ARCH) do
  for _, m in ipairs(require("mod." .. a)) do
    m.fam = f; m.campos = m.campos or {}; m.tablas = m.tablas or {}; m.sis = m.sis or { "kn", "n", "tec", "ing" }
    M.fam[f].mods[#M.fam[f].mods + 1] = m
    M.por[m.id] = m
    -- campos que pueden ser la incognita
    if m.sal then
      m.inc, m.cinc = {}, { id = "_inc", etq = "Hallar", tipo = "opcion", ops = { "Resultados del problema" } }
      for _, q in ipairs(m.campos) do
        if q.tipo ~= "opcion" and not q.noinc then m.inc[#m.inc + 1] = q; m.cinc.ops[#m.cinc.ops + 1] = q.etq end
      end
      m.csal = { id = "_sal", etq = "Dato conocido", tipo = "opcion", ops = {} }
      for i, s in ipairs(m.sal) do m.csal.ops[i] = s.etq end
    end
  end
end

function M.nuevo(m) return { u = m.sis[1], c = {}, t = {}, uf = {} } end
function M.d(id)
  local d = M.datos[id]
  if not d then d = M.nuevo(M.por[id]); M.datos[id] = d end
  return d
end
function M.unidad(f, d) return d.uf and d.uf[f.id] or U.inicial(f, d.u) end
function M.defecto(f, d)
  if f.def and f.dim and U.uds[f.dim] then return f.def / U.factor(f.dim, M.unidad(f, d)) end
  return f.def
end
function M.vacio(id)
  local d = M.datos[id]
  if not d then return true end
  for _, f in ipairs(M.por[id].campos) do if d.c[f.id] ~= nil and f.tipo ~= "opcion" then return false end end
  for _, t in pairs(d.t) do for _, r in pairs(t) do if next(r) then return false end end end
  return true
end
-- incognita vigente: campo buscado, salida conocida y su campo de entrada
function M.incog(m, d, c)
  local f = m.inc and m.inc[(d.c._inc or 1) - 1]
  if not f or f.si and not f.si(c) then return nil end
  local k = d.c._sal or 1
  local s = m.sal[k]
  if not s or s.si and not s.si(c) then for i, q in ipairs(m.sal) do if not q.si or q.si(c) then s = q; k = i; break end end end
  return f, s, { id = "_val", etq = s.etq, dim = s.dim, neg = s.neg, ud = s.ud }, k
end
-- valores en unidades base del sistema, con los de omision puestos
function M.valores(m, d)
  local c = {}
  for _, f in ipairs(m.campos) do
    local v = d.c[f.id]
    if f.tipo == "opcion" then v = v or f.def or 1
    else
      if v == nil then v = M.defecto(f, d) end
      if v and f.dim and U.uds[f.dim] then v = v * (U.factor(f.dim, M.unidad(f, d)) / U.fb(d.u, f.dim)) end
    end
    c[f.id] = v
  end
  return c
end
-- campos visibles, en orden
function M.campos(m, d)
  local c, L = M.valores(m, d), {}
  local inc, s, fv
  if m.inc then
    inc, s, fv = M.incog(m, d, c)
    L[1] = m.cinc
    if inc then
      if #m.sal > 1 then L[#L + 1] = m.csal end
      L[#L + 1] = fv
    end
  end
  for _, f in ipairs(m.campos) do if f ~= inc and (not f.si or f.si(c)) then L[#L + 1] = f end end
  return L, c
end
-- opciones que se pueden elegir ahora en un campo de opciones
function M.valida(m, d, f, i)
  local c = M.valores(m, d)
  if f.id == "_inc" then local q = m.inc[i - 1]; return i == 1 or q and (not q.si or q.si(c)) end
  if f.id == "_sal" then local q = m.sal[i]; return q and (not q.si or q.si(c)) end
  return true
end
function M.cambiar_unidad(f, d, nueva)
  local v = d.c[f.id]
  local de = M.unidad(f, d)
  d.uf = d.uf or {}
  if type(v) == "number" then d.c[f.id] = v * U.factor(f.dim, de) / U.factor(f.dim, nueva) end
  d.uf[f.id] = nueva
end
local function limpio(v) return tonumber(string.format("%.7g", v)) end
function M.cambiar_unidades(m, d, a)
  local de = d.u
  if de == a then return end
  local L = {}
  for _, f in ipairs(m.campos) do L[#L + 1] = f end
  if m.inc then local _, _, fv = M.incog(m, d, M.valores(m, d)); L[#L + 1] = fv end
  local n = {}
  for _, f in ipairs(L) do
    local v = d.c[f.id]
    if f.dim and type(v) == "number" and f.tipo ~= "opcion" then n[f.id] = limpio(v * U.factor(f.dim, M.unidad(f, d)) / U.factor(f.dim, U.inicial(f, a))) end
  end
  for k, v in pairs(n) do d.c[k] = v end
  for _, t in ipairs(m.tablas) do
    for _, r in pairs(d.t[t.id] or {}) do
      for _, k in ipairs(t.cols) do if k.dim and r[k.id] then r[k.id] = limpio(r[k.id] * U.factor(k.dim, U.inicial(k, de)) / U.factor(k.dim, U.inicial(k, a))) end end
    end
  end
  d.u = a; d.uf = {}
end

-- objeto de unidades que reciben los modulos: u.gw, u.g y los textos u.F, u.L, u.p...
local cache = {}
function M.unidades(id)
  local u = cache[id]
  if not u then
    u = { id = id }
    for _, k in ipairs({ "F", "L", "A", "V", "p", "gam", "Q", "vel", "mu", "nu", "par", "pot", "sig", "t", "w" }) do u[k] = U.base(id, k) end
    u.ac = U.base(id, "a")
    -- pasa un valor de la unidad base a otra unidad
    function u.a(v, dim, nom) return v * U.fb(id, dim) / U.factor(dim, nom) end
    -- fuerza por longitud de una constante en SI (N, m)
    function u.si(v, dim) return v / U.fb(id, dim) end
    cache[id] = u
  end
  u.gw, u.g = U.gw(id), U.g(id)
  return u
end

local function copia(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = copia(v) end
  return c
end
M.copia = copia

-- revisa los campos; anota en R lo que falta o no puede ser
local function revisar(m, d, c, R, inc)
  for _, f in ipairs(m.campos) do
    if f.si and not f.si(c) then c[f.id] = nil
    elseif f.tipo ~= "opcion" and f ~= inc then
      local v = c[f.id]
      if v == nil then if not f.opc then R:falta(f.etq) end
      elseif f.pos and v <= 0 or f.min and v < f.min or f.max and v > f.max then
        R:error(f.etq .. ": " .. (f.pos and not f.max and "debe ser mayor que 0" or "debe estar entre " .. N(f.min or 0) .. " y " .. (f.max and N(f.max) or "más")))
      end
    end
  end
  local t = {}
  for _, tb in ipairs(m.tablas) do
    if not tb.si or tb.si(c) then
      local out, src, n = {}, d.t[tb.id] or {}, 0
      for i in pairs(src) do n = math.max(n, i) end
      for i = 1, n do
        local r = src[i]
        if r and next(r) then
          local q = { i = i }
          for _, k in ipairs(tb.cols) do
            local v, nom = r[k.id], (tb.fila or "Fila") .. " " .. i .. ": " .. k.etq
            if v == nil then if not k.opc then R:falta(nom) end
            else
              if k.pos and v <= 0 or not k.neg and v < 0 then R:error(nom .. " no puede ser " .. N(v)) end
              if k.dim and U.uds[k.dim] then v = v * U.factor(k.dim, U.inicial(k, d.u)) / U.fb(d.u, k.dim) end
              q[k.id] = v
            end
          end
          out[#out + 1] = q
        end
      end
      if #out < (tb.min or 1) then R:falta(tb.tit .. ": al menos " .. (tb.min or 1) .. " " .. (tb.que or "fila(s)")) end
      t[tb.id] = out
    end
  end
  return t
end

-- puntos donde se busca la incognita
local RANGO = { L = { 1e-5, 1e4 }, p = { 1e-1, 1e12 }, F = { 1e-4, 1e9 }, V = { 1e-9, 1e7 }, A = { 1e-9, 1e6 }, par = { 1e-6, 1e9 }, Q = { 1e-8, 1e4 }, vel = { 1e-5, 1e3 }, mu = { 1e-7, 1e3 }, S = { 1e-3, 30 }, w = { 1e-3, 1e4 }, sig = { 1e-4, 10 }, a = { 1e-3, 1e3 }, t = { 1e-2, 1e7 } }
local function malla(f, u)
  local X = {}
  if f.min and f.max then for i = 0, 72 do X[#X + 1] = f.min + (f.max - f.min) * i / 72 end; return X end
  local r = RANGO[f.dim] or { 1e-5, 1e5 }
  local k = f.dim and U.uds[f.dim] and U.fb(u, f.dim) or 1
  local a, b = math.max(r[1] / k, f.min or 0), r[2] / k
  if f.max then b = f.max end
  if a <= 0 then a = r[1] / k end
  local n = math.ceil(math.log(b / a) / math.log(10) * 9)
  if f.neg then for i = n, 0, -2 do X[#X + 1] = -a * (b / a) ^ (i / n) end end
  if not f.pos then X[#X + 1] = 0 end
  for i = 0, n, f.neg and 2 or 1 do X[#X + 1] = a * (b / a) ^ (i / n) end
  return X
end
-- halla el valor de inc que da sal = val; devuelve la lista de soluciones
function M.resolver(m, c, u, t, inc, sal, val)
  local err0
  local function f(x)
    local q = {}
    for k, v in pairs(c) do q[k] = v end
    q[inc.id] = x
    for _, g in ipairs(m.campos) do if g.si and not g.si(q) then q[g.id] = nil end end
    local R = Res.nuevo(u)
    local ok = pcall(m.calc, q, R, u, copia(t))
    local y = ok and not R.mal and #R.faltan == 0 and R.v[sal.id]
    if R.mal and not R.mal:find("\1") then err0 = err0 or R.mal end
    if type(y) ~= "number" or y ~= y or y == 1 / 0 or y == -1 / 0 then return nil end
    return y - val
  end
  U.mudo = true
  local ok, sols = pcall(function()
    local S, esc, distinto = {}, math.max(math.abs(val), 1e-9), false
    local function g(x) local y = f(x); if y and math.abs(y) <= 1e-12 * esc then y = 0 end; if y and y ~= 0 then distinto = true end; return y end
    local function pon(x) for _, z in ipairs(S) do if math.abs(z - x) <= 1e-5 * math.max(math.abs(x), 1e-9) then return end end; S[#S + 1] = x end
    -- achica [a, b] hasta que cond deja de cumplirse; cond(a) se cumple y cond(b) no
    local function limite(a, b, cond)
      for _ = 1, 50 do
        local z = (a + b) / 2
        if cond(z) then a = z else b = z end
        if math.abs(b - a) <= 1e-11 * math.max(math.abs(a), math.abs(b)) then break end
      end
      return a, b
    end
    local function cruce(a, ya, b, yb)
      if ya == 0 and yb == 0 then return end
      -- el resultado se queda pegado al dato (un tope): vale el borde del tramo
      if ya == 0 or yb == 0 then if ya == 0 then pon((limite(a, b, function(x) return g(x) == 0 end))) else pon((limite(b, a, function(x) return g(x) == 0 end))) end return end
      if ya * yb > 0 then return end
      local salto, roto, wa, wb = math.max(math.abs(ya), math.abs(yb)), false, ya, yb
      -- interpolacion lineal con los pesos de Illinois; cada tercer paso, a la mitad
      for k = 1, 90 do
        local z = (a + b) / 2
        if k % 3 > 0 then local q = b - wb * (b - a) / (wb - wa); if q > math.min(a, b) and q < math.max(a, b) then z = q end end
        local y = g(z)
        if y == 0 then return pon(z) end
        if y and y * ya > 0 then a, ya, wa, wb = z, y, y, wb / 2 else if y then yb, wb = y, y else roto = true end; b, wa = z, wa / 2 end
        if math.abs(b - a) <= 1e-13 * math.max(math.abs(a), math.abs(b)) then break end
      end
      -- descarta los saltos: ahi el resultado no se acerca al dato
      local y = not roto and g(b)
      if y and math.abs(y) <= math.max(1e-6 * esc, 1e-7 * salto) then pon(b) end
    end
    -- minimo de |y| entre tres puntos del mismo signo: puede haber dos soluciones juntas o una tangente
    local function valle(a, m2, b, ym)
      local sg = ym > 0 and 1 or -1
      for _ = 1, 40 do
        local p, q = (a + m2) / 2, (m2 + b) / 2
        local yp, yq = g(p), g(q)
        if not yp or not yq then return end
        if yp * sg <= 0 then cruce(a, g(a), p, yp); cruce(p, yp, m2, ym); return end
        if yq * sg <= 0 then cruce(m2, ym, q, yq); cruce(q, yq, b, g(b)); return end
        if yp * sg < ym * sg then b, m2, ym = m2, p, yp elseif yq * sg < ym * sg then a, m2, ym = m2, q, yq else a, b = p, q end
      end
      if math.abs(ym) <= 1e-7 * esc then pon(m2) end
    end
    local X, P = malla(inc, u.id), {}
    local x0, y0
    for i, x in ipairs(X) do
      local y = g(x)
      -- un extremo valido y el otro no: se llega hasta el borde de lo posible
      if i > 1 and (y == nil) ~= (y0 == nil) then
        local a, b = y and x or x0, y and x0 or x
        local e = limite(a, b, function(z) return g(z) ~= nil end)
        local Q = {}
        for k = 0, 6 do local z = a + (e - a) * k / 6; Q[k + 1] = { z, g(z) } end
        if y then for k = 7, 1, -1 do P[#P + 1] = Q[k] end else for k = 1, 7 do P[#P + 1] = Q[k] end; P[#P + 1] = { x } end
      else P[#P + 1] = { x, y } end
      x0, y0 = x, y
    end
    for i = 2, #P do
      local a, b, c2 = P[i - 1], P[i], P[i + 1]
      if a[2] and b[2] and a[1] ~= b[1] then
        cruce(a[1], a[2], b[1], b[2])
        if c2 and c2[2] and a[2] * b[2] > 0 and b[2] * c2[2] > 0 and math.abs(b[2]) <= math.abs(a[2]) and math.abs(b[2]) <= math.abs(c2[2]) and (a[2] ~= b[2] or c2[2] ~= b[2]) then valle(a[1], b[1], c2[1], b[2]) end
      elseif b[2] == 0 then pon(b[1]) end
    end
    if P[1] and P[1][2] == 0 and #P == 1 then pon(P[1][1]) end
    if not distinto then for _, q in ipairs(P) do if q[2] then S.indif = true end end end
    table.sort(S)
    return S
  end)
  U.mudo = false
  if not ok then error(sols, 0) end
  return sols, err0
end

function M.calcular(id)
  local m, d = M.por[id], M.d(id)
  local c, u = M.valores(m, d), M.unidades(d.u)
  local R = Res.nuevo(u)
  local inc, sal, fv, val
  if m.inc then
    inc, sal, fv = M.incog(m, d, c)
    if inc then
      val = d.c._val
      if not val then R:falta(sal.etq .. " (dato conocido)")
      elseif sal.dim and U.uds[sal.dim] then val = val * U.factor(sal.dim, M.unidad(fv, d)) / U.fb(d.u, sal.dim) end
    end
  end
  local t = revisar(m, d, c, R, inc)
  if #R.faltan > 0 or R.mal then return R end
  local uni = inc and (inc.dim and U.base(d.u, inc.dim) or "") or ""

  if inc then
    local S, e = M.resolver(m, c, u, t, inc, sal, val)
    if S.indif then R:error("Con estos datos, " .. inc.etq .. " no cambia el resultado: elija otra incógnita"); return R end
    if #S == 0 then R:error("Ningún valor de " .. inc.etq .. " da " .. sal.etq .. " = " .. N(val) .. " con estos datos" .. (e and ". " .. e or "")); return R end
    c[inc.id] = S[1]
    for _, g in ipairs(m.campos) do if g.si and not g.si(c) then c[g.id] = nil end end
    R:paso("Incógnita: " .. inc.etq)
    R:teo("Se busca el valor que cumple las ecuaciones de los pasos siguientes con el resultado conocido. Los pasos lo comprueban.")
    R:sus((sal.sim or sal.id) .. " = " .. N(val) .. " " .. (sal.dim and U.base(d.u, sal.dim) or ""))
    R:sus((inc.sim or inc.id) .. " = " .. N(S[1], 6) .. " " .. uni)
    R:seccion("Incógnita")
    R:dato(inc.sim or inc.id, S[1], uni, inc.etq)
    local fu = M.unidad(inc, d)
    if inc.dim and U.uds[inc.dim] and fu ~= uni then R:dato(inc.sim or inc.id, S[1] * U.fb(d.u, inc.dim) / U.factor(inc.dim, fu), fu) end
    for i = 2, #S do R:nota("También cumple: " .. (inc.sim or inc.id) .. " = " .. N(S[i], 6) .. " " .. uni) end
  end
  -- datos escritos en otra unidad
  local conv = {}
  for _, f in ipairs(m.campos) do
    if f.dim and f.tipo ~= "opcion" and f ~= inc and c[f.id] and c[f.id] ~= 0 and U.uds[f.dim] then
      local n = M.unidad(f, d)
      if n ~= U.base(d.u, f.dim) then conv[#conv + 1] = (f.sim or f.id) .. " = " .. N(d.c[f.id] or M.defecto(f, d)) .. " " .. n .. " = " .. N(c[f.id]) .. " " .. U.base(d.u, f.dim) end
    end
  end
  if #conv > 0 then R:paso("Datos en las unidades del cálculo"); for _, s in ipairs(conv) do R:sus(s) end end
  m.calc(c, R, u, t)
  if R.mal then return R end
  if m.fig then
    local F = Fig.nueva()
    F.S = function(s) return N(s, 4) end
    m.fig(F, c, R.v, u, t)
    if not F.tit then F.tit = R.titular end
    if inc then F.tit = (inc.sim or inc.id) .. " = " .. N(c[inc.id], 4) .. " " .. uni .. "   " .. (R.titular or "") end
    table.insert(R.graf, 1, { nom = "Figura", fig = F })
  end
  if inc then R.titular = (inc.sim or inc.id) .. " = " .. N(c[inc.id], 4) .. " " .. uni .. (R.titular and "   " .. R.titular or "") end
  if R.titular then R.titular = Res.sep(R.titular) end
  R.c = c
  return R
end

-- figura de guia: la del primer ejemplo, para saber que mide cada dato
function M.guia(id)
  local d = M.datos[id]
  M.cargar_ejemplo(id, 1)
  local ok, R = pcall(M.calcular, id)
  M.datos[id] = d
  return ok and R.graf[1] or nil
end

function M.cargar_ejemplo(id, k)
  local m = M.por[id]
  local e = m.ejemplos[k]
  local d = { u = e.u or m.sis[1], c = copia(e.c or {}), t = {}, uf = copia(e.uf or {}), ej = e.nom }
  -- la incognita se escribe con los nombres: inc = { "campo", "salida", valor }
  if e.inc then
    for i, f in ipairs(m.inc) do if f.id == e.inc[1] then d.c._inc = i + 1 end end
    for i, s in ipairs(m.sal) do if s.id == e.inc[2] then d.c._sal = i end end
    d.c._val = e.inc[3]
  end
  for tid, filas in pairs(e.t or {}) do
    local tb
    for _, x in ipairs(m.tablas) do if x.id == tid then tb = x end end
    local out = {}
    for i, f in pairs(filas) do
      local r = {}
      for j, k2 in ipairs(tb.cols) do if f[j] then r[k2.id] = f[j] end end
      out[i] = r
    end
    d.t[tid] = out
  end
  M.datos[id] = d
end
return M
