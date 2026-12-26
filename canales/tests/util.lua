-- tests/util.lua - Comprobaciones con recuento, para las pruebas de escritorio.
local T = { n = 0, mal = 0 }
function T.ok(c, msg)
  T.n = T.n + 1
  if not c then T.mal = T.mal + 1; print("  MAL: " .. msg) end
  return c
end
function T.cerca(a, b, tol, msg)
  local e = math.abs(a - b) / math.max(math.abs(b), 1e-9)
  return T.ok(e <= tol, string.format("%s: %.8g, se esperaba %.8g", msg, a, b))
end
function T.fin(nom)
  print(string.format("%s: %d comprobaciones, %d mal", nom, T.n, T.mal))
  os.exit(T.mal == 0 and 0 or 1)
end
return T
