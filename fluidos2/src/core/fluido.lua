-- core/fluido.lua - Propiedades del agua y leyes de pérdida de carga. Todo en m, s, kPa.
local F = { g = 9.81 }
local abs, sqrt, log, pi, exp = math.abs, math.sqrt, math.log, math.pi, math.exp
local function lg(x) return log(x) / 2.302585092994046 end

-- agua a T °C: densidad (kg/m³), viscosidad dinámica (Pa·s), cinemática (m²/s), presión de vapor (kPa abs)
function F.agua(T)
  local rho = 1000 * (1 - (T + 288.9414) / (508929.2 * (T + 68.12963)) * (T - 3.9863) ^ 2)
  local mu = 2.414e-5 * 10 ^ (247.8 / (T + 133.15))
  local pv = 0.61121 * exp((18.678 - T / 234.5) * (T / (257.14 + T)))
  return { T = T, rho = rho, mu = mu, nu = mu / rho, pv = pv, gam = rho * F.g / 1000 }
end
function F.patm(z) return 101.325 * (1 - 2.25577e-5 * z) ^ 5.2559 end      -- atmósfera estándar, kPa

-- factor de fricción turbulento
F.FORM = { "Colebrook-White", "Swamee-Jain", "Haaland" }
function F.turb(Re, rr, met)
  if met == 2 then return 0.25 / lg(rr / 3.7 + 5.74 / Re ^ 0.9) ^ 2 end
  local x = -1.8 * lg((rr / 3.7) ^ 1.11 + 6.9 / Re)                         -- 1/raíz(f) de Haaland
  if met == 3 then return 1 / (x * x) end
  for _ = 1, 8 do                                                           -- Newton sobre 1/raíz(f)
    local a = rr / 3.7 + 2.51 * x / Re
    local e = x + 2 * lg(a)
    local d = e / (1 + 2 * 2.51 / (Re * a * 2.302585092994046))
    x = x - d
    if abs(d) < 1e-12 then break end
  end
  return 1 / (x * x)
end
-- con régimen laminar (Re < 2000) y transición interpolada hasta Re = 4000
function F.f(Re, rr, met)
  if Re < 1e-9 then return 0 end
  if Re <= 2000 then return 64 / Re end
  if Re >= 4000 then return F.turb(Re, rr, met) end
  local a, b = 0.032, F.turb(4000, rr, met)
  return a + (b - a) * (Re - 2000) / 2000
end
function F.regimen(Re) return Re <= 2000 and "laminar" or Re < 4000 and "transición" or "turbulento" end

-- fórmula de la red: 1 a 3 Darcy con f calculado, 4 Darcy con f dado, 5 Hazen-Williams, 6 Manning
F.LEYES = { "Darcy, Colebrook-White", "Darcy, Swamee-Jain", "Darcy, Haaland", "Darcy, f conocido", "Hazen-Williams", "Manning" }
-- pérdida por fricción r·Q^n de un tubo t = { L, D, e, f, C, n } con caudal Q > 0: r, n, f, Re
function F.ley(t, Q, ley, nu)
  local L, D = t.L, t.D
  local Re = 4 * Q / (pi * D * nu)
  if ley == 5 then return 10.674 * L / (t.C ^ 1.852 * D ^ 4.871), 1.852, nil, Re end
  if ley == 6 then return 10.294 * t.n ^ 2 * L / D ^ (16 / 3), 2, nil, Re end
  local f = ley == 4 and t.f or F.f(Re, t.e / D, ley)
  return 8 * f * L / (pi * pi * F.g * D ^ 5), 2, f, Re
end
function F.kv(D) return 8 / (pi * pi * F.g * D ^ 4) end                      -- V²/2g = kv·Q²

-- pérdida total h(Q) y su derivada. K: suma de coeficientes; qr: gasto que sale repartido a lo largo del tubo
local function hf(t, Q, ley, nu)
  local qr = t.qr or 0
  if qr == 0 then
    local a = abs(Q)
    if a < 1e-14 then return 0 end
    local r, n = F.ley(t, a, ley, nu)
    local h = r * a ^ n
    return Q < 0 and -h or h
  end
  local m = abs(Q - qr / 2)                                                 -- f con el caudal medio; r·integral de |Q|^(n-1)·Q
  local r, n = F.ley(t, m < 1e-12 and 1e-12 or m, ley, nu)
  return r * (abs(Q) ^ (n + 1) - abs(Q - qr) ^ (n + 1)) / ((n + 1) * qr)
end
F.hf = hf
function F.hm(t, Q) local K = t.K or 0; return K * F.kv(t.D) * Q * abs(Q) end
function F.tubo(t, Q, ley, nu)
  local h = hf(t, Q, ley, nu)
  local d = 1e-4 * abs(Q) + 1e-9
  local g = (hf(t, Q + d, ley, nu) - hf(t, Q - d, ley, nu)) / (2 * d)
  local K = t.K or 0
  if K > 0 then h, g = h + F.hm(t, Q), g + 2 * K * F.kv(t.D) * abs(Q) end
  return h, g
end

-- coeficientes K de accesorios: nombre, K, posición por omisión en el tubo (0 inicio, 1 fin)
F.ACC = {
  { "Entrada de borde recto", 0.5, 0 }, { "Entrada redondeada", 0.1, 0 }, { "Entrada con tubo entrante", 0.8, 0 },
  { "Salida a un tanque", 1, 1 }, { "Codo 90° estándar", 0.9, 0.5 }, { "Codo 90° radio largo", 0.6, 0.5 }, { "Codo 45°", 0.42, 0.5 },
  { "Curva de retorno 180°", 2.2, 0.5 }, { "Te, paso directo", 0.6, 0.5 }, { "Te, salida lateral", 1.8, 0.5 },
  { "Válvula de compuerta abierta", 0.2, 0.5 }, { "Válvula de compuerta a la mitad", 5.6, 0.5 }, { "Válvula de globo abierta", 10, 0.5 },
  { "Válvula de ángulo abierta", 5, 0.5 }, { "Válvula de mariposa abierta", 0.3, 0.5 }, { "Válvula de retención", 2.5, 0.5 },
  { "Válvula de pie con colador", 2.5, 0 }, { "Medidor Venturi", 2.5, 0.5 }, { "Otro (K escrito)", 1, 0.5 },
}
-- piezas cortas, K referido a la velocidad del tubo de diámetro D; d = diámetro del otro lado
function F.ensanche(D, d) return (1 - (d / D) ^ 2) ^ 2 * (D / d) ^ 4 end     -- viene de d < D (Borda), referido a V en D
function F.contraccion(D, d) return 0.5 * (1 - (D / d) ^ 2) end              -- viene de d > D, referido a V en D
return F
