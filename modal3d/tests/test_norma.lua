-- Codigo Sismico de Costa Rica 2010 (rev. 2014): valores leidos del documento
local T, N, FED = require("util"), require("core.norma"), require("core.fed")
local c = N.nueva()
c.zona, c.sitio, c.mu = 2, 3, 3
T.cerca(N.fed(c, 0.8), 0.628, 1e-9, "E.7, T = 0.8, mu 3"); T.cerca(N.fed(c, 1.2), 0.419, 1e-9, "E.7, T = 1.2, mu 3")
T.ok(N.fed(c, 0) == 1 and N.fed(c, 0.01) == 1, "FED = 1 en T = 0")
c.zona, c.sitio, c.mu = 1, 1, 6
T.cerca(N.fed(c, 0.281), 0.690, 1e-9, "E.1, T = 0.281, mu 6"); T.cerca(N.fed(c, 10), 0.003, 1e-9, "E.1, T = 10, mu 6")
c.zona, c.sitio, c.mu = 1, 2, 1.5
T.cerca(N.fed(c, 0.55), (1.573 * (0.6 - 0.55) + 1.398 * (0.55 - 0.533)) / (0.6 - 0.533), 1e-9, "E.2 interpolado")
-- C = aef I FED / SR a mano: zona III, S3, marco, mu 3, categoria A
c = N.nueva(); c.uso = 1
T.cerca(N.espectro(c)(0.8), 0.36 * 1.25 * 0.628 / 2, 1e-9, "ecuacion 5-1")
local d = N.datos(c, 3)
T.cerca(d.fd, 0.7 * 3 * 2, 1e-12, "factor de deriva"); T.ok(d.lim == 0.0125, "limite especial")
T.cerca(N.datos(c, 1).fd, 6, 1e-12, "un piso: alfa = 1")
c.uso = 4; T.ok(N.datos(c, 3).lim == 0.020, "limite normal")
c.sistema, c.mu = 4, 1.5; T.cerca(N.datos(c, 3).fd, 1.8, 1e-12, "voladizo"); c.sistema, c.mu = 1, 3
-- las 12 tablas: completas, periodo creciente, mas ductilidad da menos demanda, y rama de 1/T
for id = 1, 12 do
  local ant, n, bien = 0, 0, true
  for fila in FED[id]:gmatch("[^;]+") do
    local v = {}
    for x in fila:gmatch("%d+") do v[#v + 1] = tonumber(x) end
    n = n + 1
    if #v ~= 7 or v[1] <= ant or v[2] > 2500 then bien = false end
    for i = 2, 6 do if v[i + 1] > v[i] then bien = false end end
    ant = v[1]
  end
  T.ok(bien and n >= 49 and ant == 100000, "tabla E." .. id .. ": " .. n .. " filas")
end
T.fin("test_norma")
