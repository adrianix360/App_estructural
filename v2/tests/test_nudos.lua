-- tests/test_nudos.lua: base comun de Cross, Kani y Takabeya (src/metodos/nudos.lua, PD.base.reducir).
-- Itera giros y Δ (Gauss-Seidel) hasta converger y compara con pendiente-deflexion.
local S = require("core.solver")
local N = require("metodos.nudos")
local T = require("casos_nudos")
local abs, max = math.abs, math.max

local total, fallos = 0, 0
local function cierto(nombre, cond, detalle)
  total = total + 1
  if not cond then fallos = fallos + 1; print("  FALLA " .. nombre .. " (" .. tostring(detalle) .. ")") end
end

local casos = T.casos
-- voladizos encadenados, a ambos lados, dibujados al reves, con temperatura, momento y carga inclinada
casos.voladizos = T.M({ T.N(0, 0, T.FIJO), T.N(0, 4, nil, { fx = 9 }), T.N(5, 4), T.N(5, 0, T.FIJO),
    T.N(6.5, 5, nil, { fx = 2 }), T.N(7.5, 5, nil, { fy = -6, mz = 3 }), T.N(-2, 4, nil, { fy = -3 }) },
  { T.B(1, 2), T.B(7, 2, { cargas = { T.W(2, -3) } }), T.B(2, 3, { cargas = { T.W(5, -10) } }), T.B(4, 3),
    T.B(3, 5, { cargas = { T.W(math.sqrt(3.25), -4, "L"), { t = "T", du = 20 } } }), T.B(5, 6, { cargas = { T.W(1, -7) } }) })

local function momentos(P, th, D)
  local M = {}
  for e, l in ipairs(P.el) do
    local v = { l.C[1] + l.a[1] * th[l.ni] + l.c * th[l.nj], l.C[2] + l.a[2] * th[l.nj] + l.c * th[l.ni] }
    for d = 1, P.m do
      v[1], v[2] = v[1] + l.s[1][d] * D[d], v[2] + l.s[2][d] * D[d]
    end
    M[e] = v
  end
  return M
end

local n_ok = 0
for nombre, m in pairs(casos) do
  local res = assert(S.resolver(m))
  local ok, motivo = N.aplica(m, res)
  if not ok then
    cierto(nombre .. ": no aplica solo si nada gira", motivo:find("Ningún nudo", 1, true), motivo)
  else
    n_ok = n_ok + 1
    local P = N.preparar(m, T.U1)
    local th, D = {}, {}
    for i = 1, P.R.sis.nn do th[i] = 0 end
    for d = 1, P.m do D[d] = 0 end
    for _ = 1, 1500 do
      local cambio = 0
      for _, n in ipairs(P.nudos) do
        local M, s = momentos(P, th, D), n.kr * th[n.i] - n.M
        for _, x in ipairs(n.barras) do s = s + M[x.e][x.ext] end
        th[n.i] = th[n.i] - s / n.suma
        cambio = max(cambio, abs(s))
      end
      for d = 1, P.m do
        local r = N.cortante(P, d, momentos(P, th, D), D)
        D[d] = D[d] + 1
        local r1 = N.cortante(P, d, momentos(P, th, D), D)
        D[d] = D[d] - 1 - r / (r1 - r)
        cambio = max(cambio, abs(r))
      end
      if cambio < 1e-10 then break end
    end
    local F = N.finales(P, momentos(P, th, D))
    local dif, ref = N.diferencia(P, F)
    cierto(nombre .. ": momentos", dif <= 1e-7 * ref, dif .. " de " .. ref)
    cierto(nombre .. ": equilibrio de fuerzas", F.resid_n <= 1e-6 * F.esc, F.resid_n)
  end
end
cierto("cantidad de casos", n_ok >= 24, n_ok)
do
  local P = N.preparar(casos.voladizos, T.U1)
  cierto("voladizos quitados", #P.info.quitadas == 3 and #P.el == 3, #P.info.quitadas)
end

print(string.format("== test_nudos: %d comprobaciones, %d fallos", total, fallos))
os.exit(fallos == 0 and 0 or 1)
