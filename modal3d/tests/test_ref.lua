-- Compara con OpenSees (tests/ref/*.json, generados con tools/ref_opensees.py)
local T, C, J = require("util"), require("casos"), require("json")
local A, MO = require("core.analisis"), require("core.modal")
-- los muros de un elemento por piso difieren: OpenSees usa un Q4 sin modos incompatibles, menos exacto a flexion
local tol = { muro = { 1e-2, 1e-4 }, muros = { 2e-2, 5e-2 } }
for _, c in ipairs({ "edificio", "edificio_l", "muros", "portico", "armadura", "parrilla", "muro", "nave", "torre" }) do
  local r = assert(J.decode_file("tests/ref/" .. c .. ".json"))
  local an = assert(A.resolver(C[c]()))
  local t = tol[c] or { 1e-4, 1e-6 }
  for k = 1, #r.U do
    local mx, dif = 0, 0
    local est = A.estado(an, k)
    for n = 1, #r.U[k] do
      local u = A.desp(an, est, n)
      for d = 1, 3 do mx = math.max(mx, math.abs(r.U[k][n][d])); dif = math.max(dif, math.abs(u[d] - r.U[k][n][d])) end
    end
    T.ok(dif <= t[1] * mx + 1e-12, c .. " caso " .. k .. ": desplazamientos " .. dif / mx)
  end
  local mod = assert(MO.modos(an, 6))
  T.ok(mod.sturm ~= false, c .. ": Sturm")
  for k = 1, #r.T do T.cerca(mod.T[k], r.T[k], t[2], c .. " T" .. k) end
  if c == "edificio" or c == "torre" then
    local m2 = assert(MO.modos(an, 6, nil, { forzar_sub = true }))
    T.ok(m2.sturm, c .. ": Sturm del subespacio")
    for k = 1, 6 do T.cerca(m2.T[k], mod.T[k], 1e-6, c .. " subespacio T" .. k) end
  end
end
T.fin("test_ref")
