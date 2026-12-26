-- core/perfil.lua - Recorrido entre dos nudos: líneas de energía y piezométrica, presión mínima y cascada de energía.
local F = require("core.fluido")
local P = {}
local abs, max, min, pi = math.abs, math.max, math.min, math.pi

function P.camino(m, a, b)                                   -- lista { k, s } (s = 1: del nudo i al j), el de menos tramos
  local de, cola, i = { [a] = {} }, { a }, 1
  while cola[i] and not de[b] do
    local n = cola[i]; i = i + 1
    for k, t in ipairs(m.tramos) do
      if not t.cer then
        local o, s
        if t.i == n then o, s = t.j, 1 elseif t.j == n then o, s = t.i, -1 end
        if o and not de[o] then de[o] = { n, k, s }; cola[#cola + 1] = o end
      end
    end
  end
  if not de[b] or a == b then return nil end
  local r, n = {}, b
  while n ~= a do table.insert(r, 1, { de[n][2], de[n][3] }); n = de[n][1] end
  return r
end

-- extremos más alejados: de la mayor a la menor carga
function P.extremos(m, s)
  local a, b
  for n, o in ipairs(m.nudos) do
    if o.t ~= "N" then
      if not a or s.H[n] > s.H[a] then a = n end
      if not b or s.H[n] <= s.H[b] then b = n end
    end
  end
  if a == b then b = a == #m.nudos and 1 or #m.nudos end
  return a, b
end

-- puntos de un tubo de i a j: { x, z, E, LP }
local function tubo(m, s, k)
  local t, r = m.tramos[k], s.t[k]
  local zi, zj, L = m.nudos[t.i].z, m.nudos[t.j].z, t.L
  local v = { { 0, zi } }
  for _, q in ipairs(t.v) do v[#v + 1] = q end
  v[#v + 1] = { L, zj }
  local X = {}
  for i = 0, 8 do X[#X + 1] = L * i / 8 end
  for _, q in ipairs(t.v) do X[#X + 1] = q[1] end
  for _, a in ipairs(t.ac) do X[#X + 1] = a.s * L end
  table.sort(X)
  local A, qr = pi * t.D ^ 2 / 4, t.qr or 0
  local kv = F.kv(t.D)
  local pt = {}
  local function pon(x, K)
    local Q = r.Q - qr * x / L
    local h = x > 0 and F.hf({ L = x, D = t.D, e = t.e, f = t.f, C = t.C, n = t.n, qr = qr * x / L }, r.Q, m.op.ley, s.ag.nu) or 0
    local z = zj
    for i = 1, #v - 1 do if x <= v[i + 1][1] + 1e-9 then local d = v[i + 1][1] - v[i][1]; z = d > 0 and v[i][2] + (v[i + 1][2] - v[i][2]) * (x - v[i][1]) / d or v[i + 1][2]; break end end
    local E = s.H[t.i] - h - K * kv * r.Q * abs(r.Q)
    pt[#pt + 1] = { x = x, z = z, E = E, LP = E - kv * Q * Q, k = k }
  end
  local ult
  for _, x in ipairs(X) do
    if not ult or x - ult > 1e-9 * L then
      local K0, K1 = 0, 0
      for _, a in ipairs(t.ac) do local d = a.s * L; if d < x - 1e-9 * L then K0 = K0 + a.K * (a.n or 1) end; if d <= x + 1e-9 * L then K1 = K1 + a.K * (a.n or 1) end end
      pon(x, K0)
      if K1 > K0 then pon(x, K1) end
      ult = x
    end
  end
  return pt, A
end
P.tubo = tubo

function P.perfil(m, s, cam)
  local pts, x0, cas = {}, 0, {}
  local a = cam[1][2] == 1 and m.tramos[cam[1][1]].i or m.tramos[cam[1][1]].j
  local nudos = { { 0, a } }
  local mn
  for _, c in ipairs(cam) do
    local k, d = c[1], c[2]
    local t, r = m.tramos[k], s.t[k]
    if t.t == "tubo" then
      local p = tubo(m, s, k)
      if d == -1 then local u = {}; for i = #p, 1, -1 do p[i].x = t.L - p[i].x; u[#u + 1] = p[i] end; p = u end
      for _, q in ipairs(p) do
        q.x = q.x + x0; pts[#pts + 1] = q
        if not mn or q.LP - q.z < mn.LP - mn.z then mn = q end
      end
      x0 = x0 + t.L
      if abs(r.hf) > 1e-9 then cas[#cas + 1] = { "hf " .. t.nom, -d * r.hf } end
      if abs(r.hm) > 1e-9 then cas[#cas + 1] = { "hL " .. t.nom, -d * r.hm } end
    else
      local i, j = d == 1 and t.i or t.j, d == 1 and t.j or t.i
      for _, n in ipairs({ i, j }) do pts[#pts + 1] = { x = x0, z = m.nudos[n].z, E = s.H[n], LP = s.H[n], k = k } end
      cas[#cas + 1] = { (t.t == "bomba" and "Bomba " or t.t == "turbina" and "Turbina " or "Válv. ") .. t.nom, -d * r.h }
    end
    nudos[#nudos + 1] = { x0, d == 1 and t.j or t.i }
  end
  return { pts = pts, L = x0, nudos = nudos, min = mn, cas = cas, a = a, b = nudos[#nudos][2] }
end

-- presión mínima y cavitación de cada tubo: { k, x, z, hp (m), pabs (kPa) }
function P.minimos(m, s)
  local r = {}
  for k, t in ipairs(m.tramos) do
    if t.t == "tubo" and not t.cer then
      local mn
      for _, q in ipairs((tubo(m, s, k))) do if not mn or q.LP - q.z < mn.LP - mn.z then mn = q end end
      local hp = mn.LP - mn.z
      local pabs = F.patm(m.op.alt) + hp * s.ag.gam
      r[#r + 1] = { k = k, x = mn.x, z = mn.z, hp = hp, pabs = pabs, cav = pabs <= s.ag.pv, neg = hp < -1e-6 }
    end
  end
  return r
end
return P
