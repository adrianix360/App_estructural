-- core/red.lua - Motor de redes a presión: método del gradiente (Todini) con bombas, turbinas, válvulas y descargas.
--   R.resolver(m, paso, ini, hist) -> s | nil, { msg =, nudo =, tramo = }
--     s.H[n] carga (m)   s.p[n] presión (kPa)   s.Qn[n] caudal neto que llega al nudo desde los tramos
--     s.t[k] = { Q, h, V, Re, f, hf, hm, est, ... }   s.it iteraciones   s.av avisos
--   ini: solución anterior de la misma red (arranque en caliente). hist: lista que recibe cada iteración.
local F = require("core.fluido")
local M = require("core.mate")
local R = {}
local abs, max, min, sqrt, pi = math.abs, math.max, math.min, math.sqrt, math.pi
R.FIJO = { T = true, P = true, R = true }                 -- tanque, tanque presurizado, cámara rompe presión

function R.carga_fija(o, gam) return o.H + (o.t == "P" and o.pg / gam or 0) end

-- curva de la bomba para una unidad a velocidad nominal: H = a + b·Q + c·Q²
function R.curva(b)
  local P = b.pt
  local n = #P
  if n == 1 then return { 4 / 3 * P[1][2], 0, -P[1][2] / 3 / P[1][1] ^ 2 } end
  if n == 2 then
    local d = P[2][1] ^ 2 - P[1][1] ^ 2
    if abs(d) < 1e-15 then return nil end
    local c = (P[2][2] - P[1][2]) / d
    return { P[1][2] - c * P[1][1] ^ 2, 0, c }
  end
  local x, y, e = {}, {}, 0
  for i = 1, n do e = max(e, P[i][1]) end
  if e <= 0 then return nil end
  for i = 1, n do x[i], y[i] = P[i][1] / e, P[i][2] end
  local c = M.polinomio(x, y, 2)
  if not c or c[1] ~= c[1] then return nil end
  return { c[1], c[2] / e, c[3] / e ^ 2 }
end
-- eficiencia (0..1) con el caudal Q por unidad
function R.eta(b, Q)
  local x, y = {}, {}
  if b.mod == 1 then for _, p in ipairs(b.pt) do if (p[3] or 0) > 0 then x[#x + 1], y[#y + 1] = p[1], p[3] end end end
  if #x == 0 then return b.eta end
  if #x >= 3 then
    local e = x[#x] > 0 and x[#x] or 1
    local u = {}
    for i = 1, #x do u[i] = x[i] / e end
    local c = M.polinomio(u, y, 2)
    if c and c[1] == c[1] then return max(0.05, min(1, c[1] + c[2] * Q / e + c[3] * (Q / e) ^ 2)) end
  end
  return max(0.05, M.interp(x, y, Q))
end
-- altura que da la bomba con caudal total Q, y su derivada
function R.bomba(b, Q, gam)
  if b.mod == 2 then
    local q = max(Q, 1e-6)
    local h = b.eta * b.P / (gam * q)
    return h, -h / q
  elseif b.mod == 3 then return b.Hb, 0 end
  local c, w, ns, np = b.cv, b.w or 1, b.ns or 1, b.np or 1
  local q = Q / np
  return ns * (c[1] * w * w + c[2] * w * q + c[3] * q * q), ns * (c[2] * w + 2 * c[3] * q) / np
end

local function err(msg, n, t) return nil, { msg = msg, nudo = n, tramo = t } end
function R.nom_t(m, k) local t = m.tramos[k]; return ({ tubo = "Tubo ", bomba = "Bomba ", turbina = "Turbina ", valvula = "Válvula " })[t.t] .. t.nom end

function R.verificar(m)
  if #m.nudos == 0 or #m.tramos == 0 then return err("Dibuje primero el sistema: al menos un tanque, un nudo y un tubo.") end
  local ley = m.op.ley
  for k, t in ipairs(m.tramos) do
    local s = R.nom_t(m, k)
    if t.t == "tubo" then
      if not (t.L > 0 and t.D > 0) then return err(s .. ": la longitud y el diámetro deben ser mayores que 0.", nil, k) end
      if ley <= 3 and t.e / t.D > 0.1 then return err(s .. ": la rugosidad es demasiado grande para ese diámetro (ε/D > 0.1).", nil, k) end
      if ley == 4 and not (t.f > 0) or ley == 5 and not (t.C > 0) or ley == 6 and not (t.n > 0) then return err(s .. ": falta el coeficiente de fricción.", nil, k) end
    elseif t.t == "bomba" then
      if t.mod == 1 then
        t.cv = R.curva(t)
        if not t.cv or not (t.cv[1] > 0) or t.cv[3] > 0 or t.cv[3] == 0 and t.cv[2] >= 0 then return err(s .. ": la curva H-Q debe bajar al aumentar el caudal. Revise sus puntos.", nil, k) end
      elseif t.mod == 2 and not (t.P > 0) then return err(s .. ": la potencia debe ser mayor que 0.", nil, k) end
      if not (t.eta > 0) then return err(s .. ": la eficiencia debe ser mayor que 0.", nil, k) end
    elseif t.t == "valvula" and not (t.D > 0) then return err(s .. ": falta el diámetro.", nil, k) end
  end
  -- cada parte de la red necesita un nivel conocido
  local vis, cola = {}, {}
  for n, o in ipairs(m.nudos) do if R.FIJO[o.t] or o.t == "D" then vis[n] = true; cola[#cola + 1] = n end end
  if #cola == 0 then return err("Falta un nivel conocido: agregue un tanque o una descarga libre.") end
  local toca, i = {}, 1
  while cola[i] do
    local n = cola[i]; i = i + 1
    for _, t in ipairs(m.tramos) do
      if t.i == n or t.j == n then
        toca[n] = true
        local o = t.i == n and t.j or t.i
        if not t.cer and not vis[o] then vis[o] = true; cola[#cola + 1] = o end
      end
    end
  end
  for n = 1, #m.nudos do if not vis[n] then return err("El nudo " .. m.nudos[n].nom .. " no llega a ningún tanque ni descarga.", n) end end
  return true
end

-- eliminación de Gauss en una matriz simétrica definida positiva (llena). nil, i si el pivote i se anula
local function gauss(A, b)
  local n = #b
  for k = 1, n do
    local Ak = A[k]
    local p = Ak[k]
    if not (p > 1e-14) then return nil, k end
    for i = k + 1, n do
      local Ai = A[i]
      if Ai[k] ~= 0 then
        local f = Ai[k] / p
        for j = k + 1, n do if Ak[j] ~= 0 then Ai[j] = Ai[j] - f * Ak[j] end end
        b[i] = b[i] - f * b[k]
      end
    end
  end
  for k = n, 1, -1 do
    local s, Ak = b[k], A[k]
    for j = k + 1, n do s = s - Ak[j] * b[j] end
    b[k] = s / Ak[k]
  end
  return b
end

function R.resolver(m, paso, ini, hist)
  local ok, e = R.verificar(m)
  if not ok then return nil, e end
  local ag = m.agua or F.agua(m.op.T)
  local gam, nu, ley = ag.gam, ag.nu, m.op.ley
  local N, nN, nT = m.nudos, #m.nudos, #m.tramos
  local H, id, nl, q = {}, {}, 0, {}
  local atm = 0
  for n = 1, nN do
    local o = N[n]
    q[n] = (o.t == "N" or o.t == "L" or o.t == "D") and o.q or 0
    if R.FIJO[o.t] then H[n] = R.carga_fija(o, gam) else nl = nl + 1; id[n] = nl end
  end
  local hm0 = 0
  do local s, c = 0, 0; for n = 1, nN do local o = N[n]; if H[n] or o.t == "D" then s, c = s + (H[n] or o.z), c + 1 end end; hm0 = s / c end
  for n = 1, nN do if not H[n] then H[n] = ini and ini.H[n] or hm0 end end
  -- tramos internos: los dibujados y, después, uno por cada descarga (del nudo a la atmósfera en z)
  local T = {}
  for k = 1, nT do
    local t = m.tramos[k]
    local x = { i = t.i, j = t.j, d = t, k = k, est = "a" }        -- a abierto, c cerrado, r regulando
    if t.cer then x.est, x.fijo = "c", true
    elseif t.t == "tubo" then x.Q = pi * t.D ^ 2 / 4 * (m.op.v0 or 1); if t.qr and t.qr ~= 0 then q[t.j] = q[t.j] + t.qr end
    elseif t.t == "bomba" then x.ret = true; x.Q = t.mod == 1 and (#t.pt == 1 and t.pt[1][1] or t.pt[math.ceil(#t.pt / 2)][1]) * (t.np or 1) or 0.02; if x.Q <= 0 then x.Q = 0.01 end
    elseif t.t == "turbina" then x.Q = 0.02; x.ret = true
    else
      x.Q = pi * t.D ^ 2 / 4
      if t.tv == 2 then x.ret = true
      elseif t.tv == 3 then
        x.Hs = N[t.j].z + t.p / gam; x.est = "r"
        if not id[t.j] then return err(R.nom_t(m, k) .. ": la reductora necesita un nudo, no un tanque, aguas abajo.", nil, k) end
      elseif t.tv == 4 then x.est, x.Qs = "r", t.Q end
    end
    x.Q = x.Q or 0
    if ini and not x.fijo then x.Q, x.est = ini.t[k].Q, ini.t[k].e0 or x.est end
    T[k] = x
  end
  for n = 1, nN do
    local o = N[n]
    if o.t == "D" then
      local c
      if (o.d or 0) > 0 then c = F.kv(o.d) / o.cd ^ 2
      else
        local kv
        for _, t in ipairs(m.tramos) do if (t.i == n or t.j == n) and t.D and t.t ~= "bomba" then kv = kv and max(kv, F.kv(t.D)) or F.kv(t.D) end end
        c = kv or F.kv(0.1)
      end
      local x = { i = n, zd = o.z, c = c, ret = true, est = "a", Q = ini and ini.des[n] or sqrt(1 / c) }
      x.Q = max(x.Q, 1e-6)
      T[#T + 1] = x
    end
  end
  local function ley_tramo(x)                                     -- h(Q) y derivada
    local Q, d = x.Q, x.d
    if x.zd then return x.c * Q * abs(Q), 2 * x.c * abs(Q) end
    if d.t == "tubo" then return F.tubo(d, Q, ley, nu) end
    if d.t == "bomba" then local h, g = R.bomba(d, Q, gam); return -h, max(-g, 0) end
    if d.t == "turbina" then return d.ht or d.Ht or 0, 0 end
    local c = (d.K or 0) * F.kv(d.D)
    return c * Q * abs(Q), 2 * c * abs(Q)
  end
  local conv, it = false, 0
  local MAX = 200
  while it < MAX do
    it = it + 1
    local A, b = {}, {}
    for i = 1, nl do local f = {}; for j = 1, nl do f[j] = 0 end; A[i] = f end
    for n = 1, nN do if id[n] then b[id[n]] = -q[n] end end
    local reg = hist and { t = {}, H0 = {} }
    if hist then for n = 1, nN do reg.H0[n] = H[n] end end
    for k = 1, #T do
      local x = T[k]
      local p, y
      if x.est == "c" then p, y = 1e-9, 0
      elseif x.est == "r" and x.Qs then p, y = 1e-9, x.Qs
      elseif x.est == "r" then p, y = nil, x.Q
      else
        local h, g = ley_tramo(x)
        g = max(g, 1e-4)
        p, y = 1 / g, x.Q - h / g
        if hist then reg.t[k] = { Q = x.Q, h = h, g = g, y = y } end
      end
      x.p, x.y = p, y
      local i, j = id[x.i], x.j and id[x.j]
      if p then
        local Hj = x.zd or (not j and H[x.j]) or nil
        if i then A[i][i] = A[i][i] + p; b[i] = b[i] - y; if j then A[i][j] = A[i][j] - p else b[i] = b[i] + p * Hj end end
        if j then A[j][j] = A[j][j] + p; b[j] = b[j] + y; if i then A[j][i] = A[j][i] - p else b[j] = b[j] + p * H[x.i] end end
      else                                                         -- reductora regulando: fija la carga aguas abajo
        if i then b[i] = b[i] - y end
        x.gr = true
      end
    end
    for k = 1, #T do local x = T[k]; if x.est == "r" and x.Hs then local j = id[x.j]; A[j][j] = A[j][j] + 1e9; b[j] = b[j] + 1e9 * x.Hs end end
    if hist then
      reg.A, reg.b = {}, {}
      for i = 1, nl do reg.A[i] = {}; for j = 1, nl do reg.A[i][j] = A[i][j] end; reg.b[i] = b[i] end
    end
    local X, mal = gauss(A, b)
    if not X then
      for n = 1, nN do if id[n] == mal then return err("El nudo " .. N[n].nom .. " queda aislado: no hay un nivel que fije su carga.", n) end end
    end
    for n = 1, nN do if id[n] then H[n] = X[id[n]] end end
    local dq, sq = 0, 0
    for k = 1, #T do
      local x = T[k]
      if x.p then
        local Qn = x.y + x.p * (H[x.i] - (x.zd or H[x.j]))
        if x.est == "c" then Qn = 0 end
        if it > 40 and x.est == "a" then Qn = (Qn + x.Q) / 2 end   -- amortigua si oscila
        dq, sq = dq + abs(Qn - x.Q), sq + abs(Qn)
        x.Q = Qn
      end
    end
    for k = 1, #T do                                               -- caudal de la reductora: lo que pide el nudo
      local x = T[k]
      if x.est == "r" and x.Hs then
        local s = q[x.j]
        for _, o in ipairs(T) do if o ~= x then if o.i == x.j then s = s + o.Q elseif o.j == x.j then s = s - o.Q end end end
        dq, sq = dq + abs(s - x.Q), sq + abs(s)
        x.Q = s
      end
    end
    local cambio = false
    if it >= 2 then
      for k = 1, #T do
        local x = T[k]
        if not x.fijo then
          local a, dH = x.est, H[x.i] - (x.zd or H[x.j])
          if x.Hs then
            local Hi, Hj = H[x.i], H[x.j]
            if a == "r" then if x.Q < -1e-9 then x.est = "c" elseif Hi < x.Hs - 1e-7 then x.est = "a"; x.Q = max(x.Q, 1e-4) end
            elseif a == "a" then if x.Q < -1e-9 then x.est = "c" elseif Hj > x.Hs + 1e-7 then x.est = "r" end
            elseif Hi >= x.Hs and Hj < x.Hs - 1e-7 then x.est = "r" elseif Hi < x.Hs and Hi > Hj + 1e-7 then x.est = "a"; x.Q = 1e-3 end
          elseif x.Qs then
            local c = (x.d.K or 0) * F.kv(x.d.D) * x.Qs * abs(x.Qs)
            if a == "r" then if dH < c - 1e-7 then x.est = "a" end elseif x.Q > x.Qs * (1 + 1e-7) then x.est = "r"; x.Q = x.Qs end
          elseif x.ret then
            if a == "a" then
              if x.Q < -1e-9 then
                if x.d and x.d.t == "bomba" and x.d.mod == 2 then x.Q = 1e-4; dq = 1 else x.est, x.Q = "c", 0 end
              end
            else
              local h0 = x.d and (x.d.t == "bomba" and R.bomba(x.d, 0, gam) or x.d.t == "turbina" and -(x.d.ht or x.d.Ht or 0)) or 0
              if dH + h0 > 1e-6 then x.est = "a"; x.Q = 1e-3 end
            end
          end
          if x.est ~= a then cambio = true end
        end
      end
    end
    if hist then
      for k = 1, #T do local r = reg.t[k] or {}; r.Q1 = T[k].Q; reg.t[k] = r end
      reg.H1 = {}; for n = 1, nN do reg.H1[n] = H[n] end
      reg.cr = sq > 0 and dq / sq or 0
      hist[#hist + 1] = reg
    end
    if paso then paso() end
    if dq ~= dq then return err("El cálculo no converge con estos datos. Revise diámetros, longitudes y niveles.") end
    if not cambio and it >= 2 and dq <= 1e-10 * max(sq, 1e-6) + 1e-13 then conv = true; break end
  end
  if not conv then return err("No converge en " .. MAX .. " iteraciones. Revise las bombas y válvulas: puede que no haya un punto de trabajo.") end

  local s = { H = H, p = {}, Qn = {}, t = {}, des = {}, it = it, av = {}, ag = ag, ids = id, nl = nl, q = q }
  for n = 1, nN do s.p[n] = N[n].t == "D" and (N[n].d or 0) == 0 and 0 or (H[n] - N[n].z) * gam; s.Qn[n] = 0 end
  for k = 1, #T do
    local x = T[k]
    if x.zd then s.des[x.i] = x.Q
    else
      local t = x.d
      local r = { Q = x.Q, h = H[t.i] - H[t.j], e0 = x.est }
      s.Qn[t.i] = s.Qn[t.i] - x.Q
      s.Qn[t.j] = s.Qn[t.j] + x.Q - (t.t == "tubo" and t.qr or 0)
      if t.D then r.V = 4 * abs(x.Q) / (pi * t.D ^ 2) end
      if t.t == "tubo" then
        local Qm = max(abs(x.Q - (t.qr or 0) / 2), 1e-12)
        local _, _, f, Re = F.ley(t, Qm, ley, nu)
        r.Re = 4 * Qm / (pi * t.D * nu)
        r.hf, r.hm = F.hf(t, x.Q, ley, nu), F.hm(t, x.Q)
        r.f = f or abs(r.hf) * pi * pi * F.g * t.D ^ 5 / (8 * t.L * Qm * Qm)      -- f equivalente de Hazen o Manning
        r.S = r.hf / t.L
      elseif t.t == "bomba" then
        r.Hb = -r.h
        r.eta = R.eta(t, x.Q / (t.np or 1))
        if t.mod ~= 1 then r.eta = t.eta end
        r.Ph = gam * x.Q * r.Hb; r.P = r.Ph / r.eta
      elseif t.t == "turbina" then r.Ph = gam * x.Q * r.h; r.P = r.Ph * t.eta end
      r.est = x.est == "c" and "cerrado" or x.est == "r" and "regula" or "abierto"
      s.t[k] = r
      if x.est == "c" and not x.fijo then s.av[#s.av + 1] = R.nom_t(m, k) .. " queda sin flujo: el agua iría al revés." end
      if t.t == "valvula" and t.tv > 2 and x.est == "a" then s.av[#s.av + 1] = R.nom_t(m, k) .. (t.tv == 3 and " no regula: la presión no alcanza la fijada." or " no regula: el caudal no llega al fijado.") end
      if t.t == "bomba" and t.mod == 1 and #t.pt > 1 then
        local q1, mx = x.Q / (t.np or 1) / (t.w or 1), 0
        for _, p in ipairs(t.pt) do mx = max(mx, p[1]) end
        if q1 > mx * 1.001 then s.av[#s.av + 1] = R.nom_t(m, k) .. " trabaja fuera de los puntos de su curva." end
      end
    end
  end
  for n = 1, nN do
    local o = N[n]
    if o.t == "R" then
      local ent, sal = 0, 0
      for k = 1, nT do local t, Q = m.tramos[k], s.t[k].Q; if t.i == n then if Q > 0 then sal = sal + Q else ent = ent - Q end elseif t.j == n then if Q > 0 then ent = ent + Q else sal = sal - Q end end end
      if sal > ent * (1 + 1e-6) + 1e-9 then s.av[#s.av + 1] = "La cámara " .. o.nom .. " se vacía: sale más caudal del que entra." end
    end
    if o.t == "D" and s.des[n] <= 1e-12 then s.av[#s.av + 1] = "Por la descarga " .. o.nom .. " no sale agua." end
  end
  return s
end
R.gauss = gauss
return R
