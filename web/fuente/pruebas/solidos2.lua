-- Pruebas de web/fuente/solidos2.lua. Desde la raíz del repo, después de construir.py: lua5.1 web/fuente/pruebas/solidos2.lua
-- Cada tipo de puente, con cada número de paneles: requisitos del enunciado, estabilidad, equilibrio en cada nodo y simetría.
MEDIR = function(s, t) return #s * t * 0.5 end
local function leer(p) local f = assert(io.open(p)); local s = f:read("*a"); f:close(); return s end
assert(loadstring(leer("web/fuente/comun.lua")))()
assert(loadstring(JSON.dec(leer("web/estructural/motor.json")).lua))()
local A, M, U, E, H = require("core.motor"), require("core.modelo"), require("ui.unidades"), require("ui.estado"), require("ui.herramientas")
local n, mal = 0, 0
local function ok(c, s) n = n + 1; if not c then mal = mal + 1; print("  MAL: " .. s) end return c end
local KG = 9.80665e-3
local function fuerzas(m)                           -- axial de cada barra en múltiplos de P
  local an, e = A.resolver(m)
  if not an then return nil, e and e.msg end
  local est, N = A.estado(an, 1), {}
  for k = 1, #m.barras do N[k] = A.valor(A.barra(an, est, k), "N", M.L(m, k) / 2) / KG end
  return N
end
for _, t in ipairs(SOLIDOS2.tipos) do
  for _, p in ipairs(t[3]) do
    local nom = t[2] .. " de " .. p
    local m = SOLIDOS2.generar(t[1], { n = p, a = p == 8 and 90 or p == 6 and 110 or 100, h = 150, h1 = t[4], p = 1 })
    if ok(type(m) == "table", nom .. ": " .. tostring(m)) then
      local X, Y, ab = 0, 0, {}
      for i, q in ipairs(m.nudos) do X, Y = math.max(X, q.x), math.max(Y, q.y); if q.y == 0 then ab[#ab + 1] = q.x end end
      ok(X >= 0.65 - 1e-9 and X <= 0.75 + 1e-9 and math.abs(Y - 0.15) < 1e-9, nom .. ": medidas")
      ok(#ab == p + 1, nom .. ": nodos de abajo")
      local cx, ct = 0, 0
      for _, q in ipairs(m.cn) do cx, ct = cx + m.nudos[q.n].x * q.f[2], ct + q.f[2] end
      ok(#m.cn == 4 and math.abs(ct + KG) < 1e-12 and math.abs(cx / ct - X / 2) < 1e-9, nom .. ": cargas centradas que suman P")
      local N, e = fuerzas(m)
      if ok(N, nom .. ": " .. tostring(e)) then
        local R, esp, mx, mn = {}, {}, 0, 0
        for i in ipairs(m.nudos) do R[i] = { 0, 0 } end
        for _, q in ipairs(m.cn) do R[q.n][2] = R[q.n][2] + q.f[2] / KG end
        for k, b in ipairs(m.barras) do
          local a, c, L = m.nudos[b.i], m.nudos[b.j], M.L(m, k)
          local ux, uy = (c.x - a.x) / L, (c.y - a.y) / L
          R[b.i][1], R[b.i][2] = R[b.i][1] + N[k] * ux, R[b.i][2] + N[k] * uy
          R[b.j][1], R[b.j][2] = R[b.j][1] - N[k] * ux, R[b.j][2] - N[k] * uy
          mx, mn = math.max(mx, N[k]), math.min(mn, N[k])
          local y1, y2 = a.y, c.y
          local function clave(x1, h1, x2, h2) if x1 > x2 + 1e-9 or math.abs(x1 - x2) < 1e-9 and h1 > h2 then x1, h1, x2, h2 = x2, h2, x1, h1 end return string.format("%.4f %.4f %.4f %.4f", x1 + 1e-9, h1, x2 + 1e-9, h2) end
          esp[clave(a.x, y1, c.x, y2)] = N[k]; esp["e" .. clave(X - a.x, y1, X - c.x, y2)] = N[k]
        end
        local peor = 0
        for i, q in ipairs(m.nudos) do if not q.ap then peor = math.max(peor, math.abs(R[i][1]), math.abs(R[i][2])) end end
        ok(peor < 1e-6, nom .. ": un nodo queda sin equilibrio por " .. peor)
        local ds, sim = 0, true
        for k, v in pairs(esp) do if k:sub(1, 1) ~= "e" then local w = esp["e" .. k]; if not w then sim = false else ds = math.max(ds, math.abs(v - w)) end end end
        ok(sim and ds < 1e-6, nom .. ": no es simétrico " .. ds)
        print(string.format("%-34s %2d nodos %2d barras  grado %d  máx. tensión %.3fP  compresión %.3fP", nom, #m.nudos, #m.barras, #m.barras + 3 - 2 * #m.nudos, mx, mn))
      end
    end
  end
end
-- el ejemplo de la presentación del curso (7 paneles, aspa central): 0.62, 0.79 y 0.87 de P
do
  local m = SOLIDOS2.generar("parker", { n = 7, a = 100, h = 150, h1 = 80, p = 1 })
  local N = fuerzas(m)
  local ab, ar = 0, 0
  for k, b in ipairs(m.barras) do
    local a, c = m.nudos[b.i], m.nudos[b.j]
    if a.y == 0 and c.y == 0 then
      ab = math.max(ab, N[k]); if a.x == 0 then ok(math.abs(N[k] - 0.62) < 0.01, "presentación: primer panel " .. N[k]) end
    elseif a.y > 0 and c.y > 0 and math.abs(a.x - 0.1) < 1e-9 and math.abs(c.x - 0.2) < 1e-9 then ar = N[k] end
  end
  ok(math.abs(ab - 0.79) < 0.01 and math.abs(ar + 0.87) < 0.01, "presentación: " .. ab .. " y " .. ar)
end
-- fuera de los requisitos no se crea
for _, v in ipairs({ { n = 7, a = 80, h = 150 }, { n = 8, a = 100, h = 150 }, { n = 6, a = 100, h = 150 }, { n = 7, a = 100, h = 170 } }) do v.p = 1; ok(type(SOLIDOS2.generar("pratt", v)) == "string", "debe avisar") end
print(string.format("solidos2: %d comprobaciones, %d mal", n, mal))
os.exit(mal == 0 and 0 or 1)
