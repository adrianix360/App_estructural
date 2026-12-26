-- Desplazamientos contra OpenSees (tests/ref/*.json, generados con tools/ref_opensees.py).
local T, json = require("util"), require("json")
local A = require("core.motor")
local casos = require("casos")
for nom, fn in pairs(casos) do
  local fh = assert(io.open("tests/ref/" .. nom .. ".json"))
  local ref = json.decode(fh:read("*a")); fh:close()
  local m = fn()
  local an, e = A.resolver(m)
  if T.ok(an, nom .. " calcula " .. (e and e.msg or "")) then
    for c, r in ipairs(ref) do
      local est, mx, df = A.estado(an, c), { 0, 0 }, { 0, 0 }
      for n = 1, #m.nudos do
        local u = A.desp(an, est, n)
        for d = 1, 3 do
          if d < 3 or r.giro[n] then local g = d == 3 and 2 or 1; mx[g] = math.max(mx[g], math.abs(r.u[n][d])); df[g] = math.max(df[g], math.abs(r.u[n][d] - u[d])) end
        end
      end
      -- con cortante, la referencia reparte la carga en puntuales y su giro es menos exacto
      for g = 1, 2 do T.ok(df[g] <= (m.op.cort and 1e-3 or 2e-4) * mx[g] + 1e-12, nom .. " caso " .. c .. (g == 1 and " u" or " giro") .. ": dif " .. df[g] .. " de " .. mx[g]) end
      local a = A.equilibrio(an, est)
      T.ok(a, "equilibrio")
    end
  end
end
T.fin("test_ref")
