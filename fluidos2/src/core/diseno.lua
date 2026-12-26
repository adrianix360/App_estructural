-- core/diseno.lua - Incógnitas con condiciones, restricciones, diámetros comerciales y barridos.
--   m.inc  = { { o = "n"|"t", id, c = campo } }         campo: H z q pg (nudo)   D L ru P K qr (tramo)
--   m.cond = { { k = tipo, id, id2, v, s } }            tipo: Q V h H p dH rQ rD; s = -1 invierte el sentido del caudal
--   m.res  = { { k = "p"|"V"|"H"|"Q", id (0 = todos), op = "min"|"max", v } }
local R = require("core.red")
local F = require("core.fluido")
local M = require("core.mate")
local D = {}
local abs, max, min, exp, log = math.abs, math.max, math.min, math.exp, math.log
D.RU = { "e", "e", "e", "f", "C", "n" }                    -- coeficiente de fricción según la ley
D.LOGN = { D = true, L = true, ru = true, P = true }

function D.leer(m, q) local o = m[q.o == "n" and "nudos" or "tramos"][q.id]; return o[q.c == "ru" and D.RU[m.op.ley] or q.c] or 0 end
function D.poner(m, q, v) local o = m[q.o == "n" and "nudos" or "tramos"][q.id]; o[q.c == "ru" and D.RU[m.op.ley] or q.c] = v end

function D.valor(m, s, c)                                  -- lo que vale ahora la magnitud de una condición
  local t = s.t[c.id]
  if c.k == "Q" then return t.Q * (c.s or 1) elseif c.k == "V" then return t.V or 0 elseif c.k == "h" then return abs(t.h)
  elseif c.k == "H" then return s.H[c.id] elseif c.k == "p" then return s.p[c.id] elseif c.k == "dH" then return s.H[c.id] - s.H[c.id2]
  elseif c.k == "rQ" then return t.Q - c.v * s.t[c.id2].Q elseif c.k == "rD" then return m.tramos[c.id].D - c.v * m.tramos[c.id2].D end
end
local function residuo(m, s, c)
  local v = D.valor(m, s, c)
  if c.k == "rQ" then return v / max(abs(s.t[c.id].Q), 1e-4) end
  if c.k == "rD" then return v / m.tramos[c.id].D end
  if c.k == "Q" then return (v - c.v) / max(abs(c.v), 1e-4) elseif c.k == "p" then return (v - c.v) / 9.81 end
  if c.k == "V" then return (v - c.v) / max(c.v, 0.1) end
  return v - c.v
end

-- resuelve m; con incógnitas trabaja sobre una copia. Devuelve solución, modelo resuelto
function D.resolver(m, paso, ini)
  local X, C = {}, {}
  for _, q in ipairs(m.inc or {}) do X[#X + 1] = q end
  for _, c in ipairs(m.cond or {}) do C[#C + 1] = c end
  if #X ~= #C then return nil, { msg = #X .. (#X == 1 and " incógnita y " or " incógnitas y ") .. #C .. (#C == 1 and " condición" or " condiciones") .. " de igualdad: deben ser tantas como las incógnitas." } end
  m = M.copia(m)
  m.agua = F.agua(m.op.T)
  local ok, e = R.verificar(m)
  if not ok then return nil, e end
  for k, t in ipairs(m.tramos) do                          -- turbina con potencia dada: su carga se halla
    if t.t == "turbina" and t.mod == 1 and not t.cer then t.ht = t.ht or 1; X[#X + 1] = { o = "t", id = k, c = "ht" }; C[#C + 1] = { k = "Pt", id = k, v = t.P } end
  end
  local n = #X
  local s
  s, e = R.resolver(m, paso, ini)
  if not s then return nil, e end
  if n == 0 then return s, m end
  local function res(sol)
    local r, t = {}, 0
    for i = 1, n do
      local c = C[i]
      if c.k == "Pt" then local b = m.tramos[c.id]; r[i] = (sol.ag.gam * sol.t[c.id].Q * b.ht * b.eta - c.v) / max(c.v, 1e-3)
      else r[i] = residuo(m, sol, c) end
      t = t + r[i] * r[i]
    end
    return r, t
  end
  local function lee(i) local v = X[i].c == "ht" and m.tramos[X[i].id].ht or D.leer(m, X[i]); if D.LOGN[X[i].c] then return log(max(v, 1e-9)) end return v end
  local function pon(i, u) if D.LOGN[X[i].c] then u = exp(u) end; if X[i].c == "ht" then m.tramos[X[i].id].ht = u else D.poner(m, X[i], u) end end
  local r, nor = res(s)
  local hist = {}
  local lam = 0
  for it = 1, 60 do
    local u, J = {}, {}
    for i = 1, n do u[i], J[i] = lee(i), {} end
    hist[#hist + 1] = { u = {}, r = r }
    for i = 1, n do hist[#hist].u[i] = D.LOGN[X[i].c] and exp(u[i]) or u[i] end
    if nor < 1e-18 then
      s.inc = {}
      for i = 1, #(m.inc or {}) do s.inc[i] = { X[i], D.leer(m, X[i]) } end
      s.hist = hist
      return s, m
    end
    for i = 1, n do
      local d = D.LOGN[X[i].c] and 1e-5 or (X[i].c == "q" or X[i].c == "qr") and 1e-6 or 1e-3
      pon(i, u[i] + d)
      local q = R.resolver(m, paso, s)
      local rr = q and res(q)
      pon(i, u[i])
      if not q then return nil, { msg = "No se pudo variar una incógnita: revise los datos de partida." } end
      for j = 1, n do J[j][i] = (rr[j] - r[j]) / d end
    end
    -- escalas por columna: detecta incógnitas que no influyen
    local A, b, esc = {}, {}, {}
    for i = 1, n do
      esc[i] = 0
      for j = 1, n do esc[i] = max(esc[i], abs(J[j][i])) end
      if esc[i] < 1e-10 then return nil, { msg = "Una incógnita no influye en las condiciones escritas. Cambie la incógnita o la condición.", [X[i].o == "n" and "nudo" or "tramo"] = X[i].id } end
    end
    for i = 1, n do                                         -- mínimos cuadrados amortiguados
      A[i], b[i] = {}, 0
      for j = 1, n do local t = 0; for k = 1, n do t = t + J[k][i] * J[k][j] / esc[i] / esc[j] end; A[i][j] = t + (i == j and lam + 1e-13 or 0) end
      for k = 1, n do b[i] = b[i] - J[k][i] / esc[i] * r[k] end
    end
    local dx = lam == 0 and M.resolver(J, (function() local t = {}; for i = 1, n do t[i] = -r[i] end; return t end)()) or M.resolver(A, b)
    if dx and lam > 0 then for i = 1, n do dx[i] = dx[i] / esc[i] end end
    local mejor = false
    if dx then
      local f = 1
      for i = 1, n do
        if dx[i] ~= dx[i] then f = 0; break end
        local lim = D.LOGN[X[i].c] and 1 or X[i].c == "ht" and max(5, abs(u[i])) or (X[i].c == "q" or X[i].c == "qr") and 5 or 200
        f = min(f, lim / max(abs(dx[i]), 1e-30))
      end
      while f > 1e-3 do
        for i = 1, n do pon(i, u[i] + f * dx[i]) end
        local q = R.resolver(m, paso, s) or R.resolver(m, paso)
        if q then
          local rr, t = res(q)
          if t < nor * (1 - 1e-4 * f) then r, nor, s, mejor = rr, t, q, true; break end
        end
        f = f / 3
      end
      if not mejor then for i = 1, n do pon(i, u[i]) end end
    end
    if mejor then lam = lam > 1e-6 and lam / 10 or 0
    elseif nor < 1e-13 then nor = 0
    else lam = lam == 0 and 1e-3 or lam * 10; if lam > 1e4 then break end end
    if paso then paso(min(0.95, it / 15)) end
  end
  return nil, { msg = "No se halló una solución que cumpla todas las condiciones. Puede que sean incompatibles, o que convenga partir de otros valores." }
end

-- restricciones: lista { texto-datos, ok }
function D.restricciones(m, s)
  local r, todas = {}, true
  for _, c in ipairs(m.res or {}) do
    local peor, id
    local function ver(k)
      local v = D.valor(m, s, { k = c.k, id = k })
      if c.k == "Q" then v = abs(v) end
      if not peor or (c.op == "min") == (v < peor) and v ~= peor then peor, id = v, k end
    end
    if c.id ~= 0 then ver(c.id)
    elseif c.k == "p" or c.k == "H" then for n, o in ipairs(m.nudos) do if o.t == "N" then ver(n) end end
    else for k, t in ipairs(m.tramos) do if t.t == "tubo" and not t.cer then ver(k) end end end
    if peor then
      local ok
      local tol = 1e-6 * max(1, abs(c.v))
      if c.op == "min" then ok = peor >= c.v - tol else ok = peor <= c.v + tol end
      r[#r + 1] = { c = c, v = peor, id = id, ok = ok }
      todas = todas and ok
    end
  end
  return r, todas
end

-- diámetros comerciales más económicos para los tubos T (lista de ids) que cumplen m.res
--   com = { { D, costo por metro } } en orden creciente. Descenso: baja un tamaño por vez el que más ahorra
function D.comercial(m, T, com, paso)
  if #T == 0 then return nil, { msg = "Seleccione los tubos por diseñar." } end
  if #(m.res or {}) == 0 then return nil, { msg = "Escriba primero las restricciones: por ejemplo, presión mínima en los nudos." } end
  m = M.copia(m)
  m.inc, m.cond = {}, {}
  local ix = {}
  for _, k in ipairs(T) do ix[k] = #com; m.tramos[k].D = com[#com][1] end
  local s, e = D.resolver(m, paso)
  if not s then return nil, e end
  local n = 1
  local _, ok = D.restricciones(m, s)
  if not ok then                                            -- puede incumplir por velocidad mínima u otra razón: se intenta bajar todos
    local hay
    for i = #com - 1, 1, -1 do
      for _, k in ipairs(T) do ix[k] = i; m.tramos[k].D = com[i][1] end
      s = D.resolver(m, paso); n = n + 1
      if s then _, ok = D.restricciones(m, s); if ok then hay = true; break end end
    end
    if not hay then return nil, { msg = "Ninguna combinación de los diámetros de la lista, iguales en todos los tubos, cumple las restricciones." } end
  end
  local vueltas = 0
  while true do
    local mk, ma, ms
    for _, k in ipairs(T) do
      local i = ix[k]
      if i > 1 then
        m.tramos[k].D = com[i - 1][1]
        local q = D.resolver(m, paso, s); n = n + 1
        if q then
          local _, b = D.restricciones(m, q)
          local a = (com[i][2] - com[i - 1][2]) * m.tramos[k].L
          if b and (not ma or a > ma) then mk, ma, ms = k, a, q end
        end
        m.tramos[k].D = com[i][1]
      end
    end
    if not mk then break end
    ix[mk] = ix[mk] - 1; m.tramos[mk].D = com[ix[mk]][1]; s = ms
    vueltas = vueltas + 1
    if paso then paso(min(0.95, vueltas / (#T * (#com - 1)))) end
  end
  s = D.resolver(m, paso)
  local cos = 0
  for _, k in ipairs(T) do cos = cos + com[ix[k]][2] * m.tramos[k].L end
  return { m = m, s = s, costo = cos, ix = ix, n = n }
end

-- barrido: q = dato { o, id, c }, de a hasta b en n puntos, mide la magnitud g (como una condición)
function D.barrido(m, q, a, b, n, g, paso)
  local x, y, fal = {}, {}, 0
  m = M.copia(m)
  local s
  for i = 0, n - 1 do
    local v = a + (b - a) * i / (n - 1)
    D.poner(m, q, v)
    local r, mm = D.resolver(m, paso)
    if r then s = r; x[#x + 1] = v; y[#y + 1] = D.valor(mm, r, g) else fal = fal + 1 end
    if paso then paso((i + 1) / n) end
  end
  if #x < 2 then return nil, { msg = "El sistema no se puede resolver en ese intervalo." } end
  return { x = x, y = y, fal = fal }
end
return D
