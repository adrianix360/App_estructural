-- mod/movim.lua - Cantidad de movimiento: codos, bifurcaciones, chorros, alabes y rueda Pelton.
local U = require("core.unid")
local H = require("core.hidro")
local N = U.N
local L = {}
local pi, sin, cos, rad, sqrt = math.pi, math.sin, math.cos, math.rad, math.sqrt
local function op(n, k) return function(c) return c[k or "op"] == n end end
local function area(D) return pi * D * D / 4 end
local function ang(x, y) return math.deg(math.atan2(y, x)) end

L[1] = { id = "MO1", nom = "Codo o reducción", sub = "fuerza en el anclaje", ayuda = "El eje x sigue la entrada y θ es el giro de la salida (positivo hacia arriba). R es la fuerza del anclaje sobre el agua; el agua empuja el codo con la misma fuerza en sentido contrario.",
  campos = { { id = "D1", etq = "Diámetro de entrada D1", dim = "L", ud = "mm", pos = true }, { id = "D2", etq = "Diámetro de salida D2", dim = "L", ud = "mm", pos = true }, { id = "th", sim = "θ", etq = "Ángulo de giro θ", dim = "ang", min = -180, max = 180 }, { id = "Q", etq = "Caudal Q", dim = "Q", ud = "L/s", pos = true }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true }, { id = "p1", etq = "Presión p1", dim = "p", neg = true }, { id = "op", etq = "Presión p2", tipo = "opcion", ops = { "Por la ecuación de la energía", "Dato" } }, { id = "p2", etq = "Presión p2", dim = "p", neg = true, si = op(2) }, { id = "hL", etq = "Pérdida en el codo hL", dim = "L", def = 0, min = 0, noinc = true, si = op(1) },
    { id = "pl", etq = "Plano", tipo = "opcion", ops = { "Horizontal", "Vertical" } }, { id = "dz", sim = "z2 − z1", etq = "Desnivel z2 − z1", dim = "L", def = 0, neg = true, noinc = true, si = op(2, "pl") }, { id = "W", etq = "Peso de codo y agua W", dim = "F", def = 0, min = 0, noinc = true, si = op(2, "pl") } },
  sal = { { id = "R", etq = "Fuerza en el anclaje R", dim = "F" } },
  ejemplos = { { nom = "Codo reductor de 60°", c = { D1 = 400, D2 = 250, th = 60, Q = 250, p1 = 180, op = 1 } }, { nom = "Codo de 90° en plano vertical", c = { D1 = 300, D2 = 300, th = 90, Q = 200, p1 = 120, op = 1, hL = 0.4, pl = 2, dz = 0.8, W = 1.6 } }, { nom = "Boquilla recta al aire", c = { D1 = 65, D2 = 25, th = 0, Q = 12, p1 = 290, op = 2, p2 = 0 } } },
  calc = function(c, R, u)
    local g = c.S * u.gw; local A1, A2 = area(c.D1), area(c.D2); local V1, V2 = c.Q / A1, c.Q / A2; local dg = 2 * u.g
    R:paso("Velocidades"); R:form("V = Q/A"); R:sus("V1 = " .. N(c.Q) .. "/" .. N(A1) .. " = " .. N(V1) .. " " .. u.vel); R:sus("V2 = " .. N(c.Q) .. "/" .. N(A2) .. " = " .. N(V2) .. " " .. u.vel)
    local p2 = c.p2
    if c.op == 1 then local dz = c.dz or 0; p2 = c.p1 + g * ((V1 ^ 2 - V2 ^ 2) / dg - dz - c.hL); R:paso("Presión en la salida"); R:form("p2 = p1 + γ·((V1² − V2²)/(2·g) − (z2 − z1) − hL)"); R:sus("p2 = " .. N(c.p1) .. " + " .. N(g) .. "·(" .. N((V1 ^ 2 - V2 ^ 2) / dg) .. " − " .. N(dz) .. " − " .. N(c.hL) .. ") = " .. N(p2) .. " " .. u.p) end
    local m = g / u.g * c.Q; local ca, sa = cos(rad(c.th)), sin(rad(c.th)); local W = c.W or 0
    local Rx = m * (V2 * ca - V1) - c.p1 * A1 + p2 * A2 * ca; local Rz = m * V2 * sa + p2 * A2 * sa + W
    local Rt = sqrt(Rx ^ 2 + Rz ^ 2)
    R:paso("Cantidad de movimiento en x"); R:teo("La suma de las fuerzas sobre el agua es γ/g·Q por el cambio de velocidad."); R:form("p1·A1 − p2·A2·cos θ + Rx = γ/g·Q·(V2·cos θ − V1)"); R:sus("p1·A1 = " .. N(c.p1 * A1) .. "   p2·A2 = " .. N(p2 * A2) .. " " .. u.F); R:sus("γ/g·Q·(V2·cos θ − V1) = " .. N(m * (V2 * ca - V1)) .. " " .. u.F); R:sus("Rx = " .. N(Rx) .. " " .. u.F)
    R:paso("Cantidad de movimiento en y"); R:form("Ry − p2·A2·sen θ" .. (W > 0 and " − W" or "") .. " = γ/g·Q·V2·sen θ"); R:sus("Ry = " .. N(Rz) .. " " .. u.F)
    R:paso("Resultante"); R:sus("R = √(" .. N(Rx) .. "² + " .. N(Rz) .. "²) = " .. N(Rt) .. " " .. u.F .. "   a " .. N(ang(Rx, Rz)) .. "°")
    R:seccion("Resultados"); R:dato("R", Rt, u.F, "anclaje sobre el agua"); R:dato("ángulo", ang(Rx, Rz), "°", "desde la dirección de entrada"); R:dato("Rx", Rx, u.F); R:dato("Ry", Rz, u.F); R:dato("V1", V1, u.vel); R:dato("V2", V2, u.vel); R:dato("p2", p2, u.p)
    R:nota("El agua empuja el codo con " .. N(Rt, 4) .. " " .. u.F .. " en sentido contrario."); if p2 / g < -10.33 * (u.id == "ing" and 3.2808 or 1) then R:revisar(false, "p2 menor que el vacío absoluto: no es posible") end
    R.v.R, R.v.Rx, R.v.Rz, R.v.V1, R.v.V2, R.v.p2 = Rt, Rx, Rz, V1, V2, p2; R.titular = "R = " .. N(Rt, 4) .. " " .. u.F .. " a " .. N(ang(Rx, Rz), 4) .. "°   p2 = " .. N(p2, 4) .. " " .. u.p
  end,
  fig = function(F, c, v, u)
    local a, b = 0.5, 0.5 * math.max(0.25, math.min(2.5, c.D2 / c.D1)); local t = rad(c.th); local ca, sa = cos(t), sin(t); local l = 3
    F:pol({ -l, -a, 0, -a, 0, a, -l, a }, F.liq(c.S)); F:pol(H.pts_arco(0, 0, math.max(a, b), 0, 2 * pi, 16), F.liq(c.S)); F:pol({ b * sa, -b * ca, l * ca + b * sa, l * sa - b * ca, l * ca - b * sa, l * sa + b * ca, -b * sa, b * ca }, F.liq(c.S))
    F:lin({ -l, -a, 0, -a }, "fina"); F:lin({ -l, a, 0, a }, "fina"); F:lin({ b * sa, -b * ca, l * ca + b * sa, l * sa - b * ca }, "fina"); F:lin({ -b * sa, b * ca, l * ca - b * sa, l * sa + b * ca }, "fina")
    F:fl(-l * 0.85, 0, 0, nil, "azul", false, 28); F:fl(l * 0.45 * ca, l * 0.45 * sa, c.th, nil, "azul", false, 28); F:fl(0, 0, ang(v.Rx, v.Rz), "R " .. F.S(v.R) .. " " .. u.F, "rojo", true, 46)
    F:txt(-l, a, "V1 " .. F.S(v.V1) .. "  p1 " .. F.S(c.p1), "gris", "i", 0, -10); F:txt(l * ca, l * sa, "V2 " .. F.S(v.V2) .. "  p2 " .. F.S(v.p2), "gris", "c", 0, sa >= 0 and -16 or 16); F:txt(l * 0.5, 0, "θ " .. F.S(c.th) .. "°", "gris", "i", 8, sa >= 0 and 10 or -10)
  end }

L[2] = { id = "MO2", nom = "Bifurcación en Y", sub = "dos salidas: caudales, presiones y anclaje",
  campos = { { id = "D1", etq = "Diámetro de entrada D1", dim = "L", ud = "mm", pos = true }, { id = "Q1", etq = "Caudal de entrada Q1", dim = "Q", ud = "L/s", pos = true }, { id = "p1", etq = "Presión p1", dim = "p", neg = true }, { id = "D2", etq = "Diámetro D2", dim = "L", ud = "mm", pos = true }, { id = "t2", sim = "θ2", etq = "Ángulo θ2", dim = "ang", min = -180, max = 180 }, { id = "Q2", etq = "Caudal Q2", dim = "Q", ud = "L/s", min = 0 }, { id = "D3", etq = "Diámetro D3", dim = "L", ud = "mm", pos = true }, { id = "t3", sim = "θ3", etq = "Ángulo θ3", dim = "ang", min = -180, max = 180 }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true }, { id = "op", etq = "Presiones de salida", tipo = "opcion", ops = { "Por la ecuación de la energía", "Al aire (p = 0)" } } },
  sal = { { id = "R", etq = "Fuerza en el anclaje R", dim = "F" }, { id = "p2", etq = "Presión p2", dim = "p", neg = true }, { id = "p3", etq = "Presión p3", dim = "p", neg = true } },
  ejemplos = { { nom = "Y con dos ramales", c = { D1 = 500, Q1 = 450, p1 = 90, D2 = 350, t2 = 35, Q2 = 260, D3 = 250, t3 = -50, op = 1 } }, { nom = "Pitón con dos boquillas", c = { D1 = 100, Q1 = 30, p1 = 160, D2 = 40, t2 = 20, Q2 = 18, D3 = 32.7, t3 = -40, op = 2 } } },
  calc = function(c, R, u)
    if c.Q2 > c.Q1 then return R:error("Q2 no puede ser mayor que Q1") end
    local g = c.S * u.gw; local dg = 2 * u.g; local Q3 = c.Q1 - c.Q2
    local A1, A2, A3 = area(c.D1), area(c.D2), area(c.D3); local V1, V2, V3 = c.Q1 / A1, c.Q2 / A2, Q3 / A3
    local p2, p3 = 0, 0; if c.op == 1 then p2 = c.p1 + g * (V1 ^ 2 - V2 ^ 2) / dg; p3 = c.p1 + g * (V1 ^ 2 - V3 ^ 2) / dg end
    R:paso("Continuidad y velocidades"); R:form("Q3 = Q1 − Q2"); R:sus("Q3 = " .. N(c.Q1) .. " − " .. N(c.Q2) .. " = " .. N(Q3) .. " " .. u.Q); R:sus("V1 = " .. N(V1) .. "   V2 = " .. N(V2) .. "   V3 = " .. N(V3) .. " " .. u.vel)
    if c.op == 1 then R:paso("Presiones de salida"); R:form("pi = p1 + γ·(V1² − Vi²)/(2·g)"); R:sus("p2 = " .. N(p2) .. "   p3 = " .. N(p3) .. " " .. u.p) end
    local r = g / u.g; local a, b = rad(c.t2), rad(c.t3)
    local f2, f3 = r * c.Q2 * V2 + p2 * A2, r * Q3 * V3 + p3 * A3; local f1 = r * c.Q1 * V1 + c.p1 * A1
    local Rx, Rz = f2 * cos(a) + f3 * cos(b) - f1, f2 * sin(a) + f3 * sin(b); local Rt = sqrt(Rx ^ 2 + Rz ^ 2)
    R:paso("Cantidad de movimiento"); R:teo("En cada sección se junta la presión y el flujo: Fi = pi·Ai + γ/g·Qi·Vi."); R:sus("F1 = " .. N(f1) .. "   F2 = " .. N(f2) .. "   F3 = " .. N(f3) .. " " .. u.F); R:form("Rx = F2·cos θ2 + F3·cos θ3 − F1"); R:sus("Rx = " .. N(Rx) .. " " .. u.F); R:form("Ry = F2·sen θ2 + F3·sen θ3"); R:sus("Ry = " .. N(Rz) .. " " .. u.F); R:sus("R = " .. N(Rt) .. " " .. u.F .. "   a " .. N(ang(Rx, Rz)) .. "°")
    R:seccion("Resultados"); R:dato("R", Rt, u.F, "anclaje sobre el agua"); R:dato("ángulo", ang(Rx, Rz), "°", "desde la dirección de entrada"); R:dato("Rx", Rx, u.F); R:dato("Ry", Rz, u.F); R:seccion("Secciones"); R:tabla({ "", "Q", "V", "p", "F" }, { { "1", N(c.Q1), N(V1), N(c.p1), N(f1) }, { "2", N(c.Q2), N(V2), N(p2), N(f2) }, { "3", N(Q3), N(V3), N(p3), N(f3) } })
    if c.op == 2 then local E = c.p1 / g + V1 ^ 2 / dg; R:dato("hL2", E - V2 ^ 2 / dg, u.L, "pérdida hacia 2"); R:dato("hL3", E - V3 ^ 2 / dg, u.L, "pérdida hacia 3"); R:revisar(E >= V2 ^ 2 / dg - 1e-9 and E >= V3 ^ 2 / dg - 1e-9, "La energía alcanza para esas velocidades al aire") end
    R.v.R, R.v.Rx, R.v.Rz, R.v.V, R.v.Q3, R.v.p2, R.v.p3 = Rt, Rx, Rz, { V1, V2, V3 }, Q3, p2, p3; R.titular = "R = " .. N(Rt, 4) .. " " .. u.F .. " a " .. N(ang(Rx, Rz), 4) .. "°   Q3 = " .. N(u.a(Q3, "Q", "L/s"), 4) .. " L/s"
  end,
  fig = function(F, c, v, u)
    local l = 3; F:pol({ -l, -0.5, 0, -0.5, 0, 0.5, -l, 0.5 }, F.liq(c.S)); F:lin({ -l, -0.5, 0, -0.5 }); F:lin({ -l, 0.5, 0, 0.5 })
    F:pol(H.pts_arco(0, 0, 0.5, 0, 2 * pi, 16), F.liq(c.S)); for k, q in ipairs({ { c.D2, c.t2, c.Q2 }, { c.D3, c.t3, v.Q3 } }) do
      local b = 0.5 * math.max(0.25, math.min(2, q[1] / c.D1)); local t = rad(q[2]); local ca, sa = cos(t), sin(t)
      F:pol({ b * sa, -b * ca, l * ca + b * sa, l * sa - b * ca, l * ca - b * sa, l * sa + b * ca, -b * sa, b * ca }, F.liq(c.S)); F:lin({ b * sa, -b * ca, l * ca + b * sa, l * sa - b * ca }); F:lin({ -b * sa, b * ca, l * ca - b * sa, l * sa + b * ca })
      F:fl(l * 0.4 * ca, l * 0.4 * sa, q[2], nil, "azul", false, 28); F:txt(l * ca, l * sa, (k + 1) .. ": " .. F.S(u.a(q[3], "Q", "L/s")) .. " L/s", "azul", "c", 0, sa >= 0 and -20 or 8); F:txt(l * ca, l * sa, F.S(v.V[k + 1]) .. " " .. u.vel .. "  " .. F.S(q[2]) .. "°", "gris", "c", 0, sa >= 0 and -8 or 20)
    end
    F:fl(-l * 0.85, 0, 0, nil, "azul", false, 28); F:txt(-l, 0.5, "1: " .. F.S(u.a(c.Q1, "Q", "L/s")) .. " L/s", "azul", "i", 0, -10); F:fl(0, 0, ang(v.Rx, v.Rz), "R " .. F.S(v.R), "rojo", true, 46); F.mr = 60; F.mb = 34
  end }

L[3] = { id = "MO3", nom = "Chorro contra una placa", sub = "fija, móvil, inclinada, o que sostiene un peso", ayuda = "α es el ángulo entre el chorro y la placa: 90° es una placa perpendicular. u es la velocidad de la placa en la dirección del chorro.",
  campos = { { id = "op", etq = "Caso", tipo = "opcion", ops = { "Una placa", "Serie de placas (rueda)", "Chorro vertical con un peso" } }, { id = "d", etq = "Diámetro del chorro d", dim = "L", ud = "mm", pos = true }, { id = "V", etq = "Velocidad del chorro V", dim = "vel", pos = true }, { id = "al", sim = "α", etq = "Ángulo α", dim = "ang", def = 90, min = 5, max = 90, si = function(c) return c.op ~= 3 end }, { id = "u", etq = "Velocidad de la placa u", dim = "vel", def = 0, neg = true, si = function(c) return c.op ~= 3 end }, { id = "W", etq = "Peso que sostiene W", dim = "F", ud = "N", pos = true, si = op(3) }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true } },
  sal = { { id = "F", etq = "Fuerza normal F", dim = "F", si = function(c) return c.op ~= 3 end }, { id = "h", etq = "Altura h", dim = "L", si = op(3) } },
  ejemplos = { { nom = "Placa fija perpendicular", c = { op = 1, d = 40, V = 25 } }, { nom = "Placa inclinada que se mueve", c = { op = 1, d = 50, V = 30, al = 60, u = 8 } }, { nom = "Rueda con placas planas", c = { op = 2, d = 60, V = 28, u = 14 } }, { nom = "Peso suspendido en el chorro", c = { op = 3, d = 25, V = 14, W = 60 } } },
  calc = function(c, R, u)
    local A = area(c.d); local r = c.S * u.gw / u.g; local Q = A * c.V
    if c.op == 3 then
      local v = c.W / (r * Q)
      R:paso("Velocidad al llegar al peso"); R:form("W = γ/g·Q·v   v = W·g/(γ·Q)"); R:sus("Q = " .. N(A) .. "·" .. N(c.V) .. " = " .. N(Q) .. " " .. u.Q); R:sus("v = " .. N(v) .. " " .. u.vel)
      if v > c.V then return R:error("El chorro no puede sostener ese peso: el máximo es " .. N(r * Q * c.V, 4) .. " " .. u.F) end
      local h = (c.V ^ 2 - v ^ 2) / (2 * u.g); R:paso("Altura"); R:form("h = (V² − v²)/(2·g)"); R:sus("h = (" .. N(c.V) .. "² − " .. N(v) .. "²)/(2·" .. N(u.g) .. ") = " .. N(h) .. " " .. u.L)
      R:seccion("Resultados"); R:dato("h", h, u.L, "altura donde se equilibra"); R:dato("v", v, u.vel, "velocidad en ese punto"); R:dato("Q", Q, u.Q); R:dato("Wmáx", r * Q * c.V, u.F, "peso máximo, a la salida"); R.v.h, R.v.v = h, v; R.titular = "h = " .. N(h, 4) .. " " .. u.L; return
    end
    if c.u >= c.V then return R:error("La placa va tan rápido como el chorro: no la alcanza") end
    local vr = c.V - c.u; local s, k = sin(rad(c.al)), cos(rad(c.al)); local Qr = c.op == 1 and A * vr or Q
    local F = r * Qr * vr * s
    R:paso("Caudal que golpea"); if c.op == 1 then R:teo("A una sola placa que se aleja le llega el caudal relativo."); R:form("Qr = A·(V − u)") else R:teo("En una serie de placas todo el chorro termina golpeando alguna."); R:form("Qr = A·V") end; R:sus("Qr = " .. N(Qr) .. " " .. u.Q)
    R:paso("Fuerza normal a la placa"); R:form("F = γ/g·Qr·(V − u)·sen α"); R:sus("F = " .. N(r) .. "·" .. N(Qr) .. "·" .. N(vr) .. "·sen " .. N(c.al) .. "° = " .. N(F) .. " " .. u.F)
    local P = F * s * c.u; local Pj = r * Q * c.V ^ 2 / 2
    R:seccion("Resultados"); R:dato("F", F, u.F, "normal a la placa"); R:dato("Fx", F * s, u.F, "en la dirección del chorro"); R:dato("Fy", F * k, u.F, "perpendicular al chorro"); R:dato("Q1", Qr * (1 + k) / 2, u.Q, "hacia adelante sobre la placa"); R:dato("Q2", Qr * (1 - k) / 2, u.Q, "hacia atrás"); R:paso("Reparto del caudal"); R:form("Q1 = Qr·(1 + cos α)/2   Q2 = Qr·(1 − cos α)/2"); R:sus("Q1 = " .. N(Qr * (1 + k) / 2) .. "   Q2 = " .. N(Qr * (1 - k) / 2) .. " " .. u.Q)
    if c.u ~= 0 then R:paso("Potencia"); R:form("P = Fx·u"); R:sus("P = " .. N(F * s) .. "·" .. N(c.u) .. " = " .. N(P) .. " " .. u.pot); R:dato("P", P, u.pot, "potencia"); R:dato("η", P / Pj * 100, "%", "respecto a la del chorro") end
    R.v.F, R.v.Qr = F, Qr; R.titular = "F = " .. N(F, 4) .. " " .. u.F .. (c.u ~= 0 and "   P = " .. N(P, 4) .. " " .. u.pot or "")
  end,
  fig = function(F, c, v, u)
    if c.op == 3 then F:pol({ -0.5, 0, 0.5, 0, 0.2, 0.8, -0.2, 0.8 }, "agua", true); F:pol({ -0.2, 0.8, 0.2, 0.8, 0.3, 4, -0.3, 4 }, "agua"); F:rec(-1.4, 4, 1.4, 4.3, "solido", true); F:fl(0, 4.3, -90, "W " .. F.S(c.W) .. " " .. u.F, "rojo", true, 28); F:fl(0, 0.9, 90, "V " .. F.S(c.V) .. " " .. u.vel, "azul"); F:cota(0.6, 0.8, 0.6, 4, "h " .. F.S(v.h) .. " " .. u.L, -40); F:txt(-0.6, 2.6, "v " .. F.S(v.v), "azul", "d"); return end
    local a = rad(c.al); local ca, sa = cos(a), sin(a); local l = 2.2
    F:pol({ -5, -1, -5, 1, -3.6, 0.3, -3.6, -0.3 }, F.liq(c.S), true); F:rec(-3.6, -0.3, 0, 0.3, F.liq(c.S)); F:pol({ -l * ca, -l * sa, l * ca, l * sa, l * ca - 0.3 * sa, l * sa + 0.3 * ca, -l * ca - 0.3 * sa, -l * sa + 0.3 * ca }, F.liq(c.S)); F:lin({ -l * ca, -l * sa, l * ca, l * sa }, "muro")
    F:fl(-3.2, 0, 0, "V " .. F.S(c.V) .. " " .. u.vel, "azul", false, 26); F:fl(0, 0, c.al - 90, "F " .. F.S(v.F) .. " " .. u.F, "rojo", false, 40); if c.u ~= 0 then F:fl(l * ca * 0.8, -l * 0.8, 0, "u " .. F.S(c.u) .. " " .. u.vel, "azul", false, 26) end; F:txt(-4.3, 1, "d " .. F.S(c.d) .. " " .. u.L, "gris", "c", 0, -8); F:txt(-l * ca, -l * sa, "α " .. F.S(c.al) .. "°", "gris", "d", -10); F.mr = 90
  end }

local function alabe(c, r, Qr, V, uu) -- fuerza sobre el alabe
  local vr = V - uu; local b = rad(c.be)
  return r * Qr * vr * (1 - c.k * cos(b)), -r * Qr * vr * c.k * sin(b), vr
end
L[4] = { id = "MO4", nom = "Álabe curvo", sub = "fijo o móvil, fuerza, potencia y velocidad de salida", ayuda = "β es el ángulo que gira el chorro sobre el álabe: 0° no lo desvía y 180° lo devuelve. k es la velocidad relativa de salida entre la de entrada (1 sin fricción).",
  campos = { { id = "op", etq = "Caso", tipo = "opcion", ops = { "Un álabe", "Serie de álabes (rueda)" } }, { id = "d", etq = "Diámetro del chorro d", dim = "L", ud = "mm", pos = true }, { id = "V", etq = "Velocidad del chorro V", dim = "vel", pos = true }, { id = "u", etq = "Velocidad del álabe u", dim = "vel", def = 0, min = 0 }, { id = "be", sim = "β", etq = "Ángulo de desvío β", dim = "ang", min = 0, max = 180 }, { id = "k", etq = "Coeficiente k", def = 1, min = 0, max = 1 }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true } },
  sal = { { id = "F", etq = "Fuerza total F", dim = "F" }, { id = "Fx", etq = "Fuerza Fx", dim = "F" }, { id = "P", etq = "Potencia P", dim = "pot", ud = "kW" } },
  ejemplos = { { nom = "Álabe móvil", c = { op = 1, d = 40, V = 35, u = 12, be = 140, k = 0.95 } }, { nom = "Álabe fijo que desvía 60°", c = { op = 1, d = 50, V = 20, be = 60 } }, { nom = "Rueda con álabes", c = { op = 2, d = 60, V = 40, u = 18, be = 160, k = 0.9 } } },
  calc = function(c, R, u)
    if c.u >= c.V then return R:error("El álabe va tan rápido como el chorro: no lo alcanza") end
    local A, r = area(c.d), c.S * u.gw / u.g; local Qr = A * (c.op == 1 and c.V - c.u or c.V)
    local Fx, Fz, vr = alabe(c, r, Qr, c.V, c.u); local F = sqrt(Fx ^ 2 + Fz ^ 2); local v2 = c.k * vr
    R:paso("Velocidad relativa y caudal"); R:form("Vr = V − u   Qr = A·" .. (c.op == 1 and "Vr" or "V")); R:sus("Vr = " .. N(c.V) .. " − " .. N(c.u) .. " = " .. N(vr) .. " " .. u.vel); R:sus("Qr = " .. N(Qr) .. " " .. u.Q)
    R:paso("Fuerza del chorro sobre el álabe"); R:form("Fx = γ/g·Qr·Vr·(1 − k·cos β)"); R:sus("Fx = " .. N(r) .. "·" .. N(Qr) .. "·" .. N(vr) .. "·(1 − " .. N(c.k) .. "·cos " .. N(c.be) .. "°) = " .. N(Fx) .. " " .. u.F); R:form("Fy = −γ/g·Qr·k·Vr·sen β"); R:sus("Fy = " .. N(Fz) .. " " .. u.F); R:sus("F = " .. N(F) .. " " .. u.F .. "   a " .. N(ang(Fx, Fz)) .. "°")
    local vx, vz = c.u + v2 * cos(rad(c.be)), v2 * sin(rad(c.be)); local V2 = sqrt(vx ^ 2 + vz ^ 2); local P = Fx * c.u
    R:paso("Velocidad absoluta de salida"); R:form("V2x = u + k·Vr·cos β   V2y = k·Vr·sen β"); R:sus("V2 = (" .. N(vx) .. ", " .. N(vz) .. ") = " .. N(V2) .. " " .. u.vel)
    R:seccion("Resultados"); R:dato("F", F, u.F, "sobre el álabe"); R:dato("ángulo", ang(Fx, Fz), "°"); R:dato("Fx", Fx, u.F, "en la dirección del chorro"); R:dato("Fy", Fz, u.F); R:dato("V2", V2, u.vel, "velocidad absoluta de salida"); R:dato("α2", ang(vx, vz), "°", "dirección de V2")
    if c.u > 0 then local Pj = r * A * c.V ^ 3 / 2; R:paso("Potencia"); R:form("P = Fx·u"); R:sus("P = " .. N(P) .. " " .. u.pot); R:dato("P", P, u.pot, "potencia"); R:dato("η", P / Pj * 100, "%", "respecto a la del chorro") end
    R.v.F, R.v.Fx, R.v.Fz, R.v.P, R.v.vx, R.v.vz, R.v.V2 = F, Fx, Fz, P, vx, vz, V2; R.titular = "F = " .. N(F, 4) .. " " .. u.F .. " a " .. N(ang(Fx, Fz), 4) .. "°   V2 = " .. N(V2, 4) .. " " .. u.vel
  end,
  fig = function(F, c, v, u)
    local b = rad(math.max(c.be, 5)); local r = 1.5; local p, q = {}, {}
    for i = 0, 18 do local t = -pi / 2 + b * i / 18; p[#p + 1] = r * cos(t); p[#p + 1] = r + r * sin(t); q[#q + 1] = (r - 0.25) * cos(t); q[#q + 1] = r + (r - 0.25) * sin(t) end
    local w = {}; for i = 1, #p do w[i] = p[i] end; for i = #q - 1, 1, -2 do w[#w + 1] = q[i]; w[#w + 1] = q[i + 1] end
    F:rec(-3, 0, 0, 0.25, F.liq(c.S)); F:pol(w, F.liq(c.S)); F:lin(p, "muro")
    F:fl(-2.8, 0.12, 0, "V " .. F.S(c.V) .. " " .. u.vel, "azul", false, 28); F:fl(q[#q - 1], q[#q], ang(v.vx, v.vz), "V2 " .. F.S(v.V2), "azul", false, 30); F:fl(0.5, 0.1, ang(v.Fx, v.Fz), "F " .. F.S(v.F) .. " " .. u.F, "rojo", false, 40); if c.u > 0 then F:fl(-2.4, -0.7, 0, "u " .. F.S(c.u) .. " " .. u.vel, "azul", false, 28) end; F:txt(0, r, "β " .. F.S(c.be) .. "°  k " .. F.S(c.k), "gris"); F:txt(-3, 0.25, "d " .. F.S(c.d) .. " " .. u.L, "gris", "i", 0, -9); F.mr = 70; F.mb = 34
  end }

L[5] = { id = "MO5", nom = "Rueda Pelton", sub = "potencia, par, rendimiento y giro óptimo",
  campos = { { id = "op", etq = "Chorro", tipo = "opcion", ops = { "Con la carga H", "Con la velocidad V" } }, { id = "H", etq = "Carga neta H", dim = "L", pos = true, si = op(1) }, { id = "Cv", etq = "Coeficiente de la tobera Cv", def = 0.98, min = 0.5, max = 1, si = op(1) }, { id = "V", etq = "Velocidad del chorro V", dim = "vel", pos = true, si = op(2) }, { id = "d", etq = "Diámetro del chorro d", dim = "L", ud = "mm", pos = true }, { id = "nj", etq = "Número de chorros", def = 1, min = 1, max = 6, noinc = true }, { id = "D", etq = "Diámetro de la rueda D", dim = "L", pos = true }, { id = "w", sim = "ω", etq = "Velocidad de giro ω", dim = "w", pos = true }, { id = "be", sim = "β", etq = "Ángulo de desvío β", dim = "ang", def = 165, min = 90, max = 180 }, { id = "k", etq = "Coeficiente k", def = 0.95, min = 0, max = 1 }, { id = "S", etq = "S del líquido", dim = "S", def = 1, pos = true } },
  sal = { { id = "P", etq = "Potencia P", dim = "pot", ud = "kW" }, { id = "T", etq = "Par T", dim = "par" }, { id = "eta", sim = "η", etq = "Rendimiento η (%)" } },
  ejemplos = { { nom = "Pelton con carga de 250 m", c = { op = 1, H = 250, Cv = 0.98, d = 120, D = 1.6, w = 400, be = 165, k = 0.95 } }, { nom = "Chorro para 1 MW", c = { op = 1, H = 250, Cv = 0.98, D = 1.6, w = 400, be = 165, k = 0.95 }, inc = { "d", "P", 1000 } } },
  calc = function(c, R, u)
    local V = c.op == 1 and c.Cv * sqrt(2 * u.g * c.H) or c.V; local uu = c.w * c.D / 2
    R:paso("Velocidades"); if c.op == 1 then R:form("V = Cv·√(2·g·H)"); R:sus("V = " .. N(c.Cv) .. "·√(2·" .. N(u.g) .. "·" .. N(c.H) .. ") = " .. N(V) .. " " .. u.vel) end; R:form("u = ω·D/2"); R:sus("u = " .. N(c.w) .. "·" .. N(c.D) .. "/2 = " .. N(uu) .. " " .. u.vel)
    if uu >= V then return R:error("La rueda gira más rápido que el chorro: baje ω o D") end
    local r = c.S * u.gw / u.g; local Q = area(c.d) * V * c.nj; local Fx = alabe(c, r, Q, V, uu); local P, T = Fx * uu, Fx * c.D / 2; local Pj = r * Q * V * V / 2
    R:paso("Fuerza en las cucharas"); R:form("F = γ/g·Q·(V − u)·(1 − k·cos β)"); R:sus("Q = " .. N(Q) .. " " .. u.Q); R:sus("F = " .. N(r) .. "·" .. N(Q) .. "·" .. N(V - uu) .. "·(1 − " .. N(c.k) .. "·cos " .. N(c.be) .. "°) = " .. N(Fx) .. " " .. u.F); R:paso("Par y potencia"); R:form("T = F·D/2   P = F·u"); R:sus("T = " .. N(T) .. " " .. u.par); R:sus("P = " .. N(Fx) .. "·" .. N(uu) .. " = " .. N(P) .. " " .. u.pot); R:paso("Rendimiento"); R:form("η = P/(γ/g·Q·V²/2)"); R:sus("η = " .. N(P) .. "/" .. N(Pj) .. " = " .. N(P / Pj * 100) .. " %"); R:teo("La potencia es máxima cuando u = V/2.")
    R:seccion("Resultados"); R:dato("P", u.a(P, "pot", "kW"), "kW", "potencia en la rueda"); R:dato("", u.a(P, "pot", "HP"), "HP"); R:dato("η", P / Pj * 100, "%", "respecto al chorro"); if c.op == 1 then R:dato("ηt", P / (c.S * u.gw * Q * c.H) * 100, "%", "respecto a la carga H") end; R:dato("T", T, u.par, "par"); R:dato("F", Fx, u.F, "fuerza tangencial"); R:dato("Q", Q, u.Q, "caudal"); R:dato("V", V, u.vel, "chorro"); R:dato("u", uu, u.vel, "cucharas"); R:dato("u/V", uu / V, "", "lo mejor es 0.5"); R:dato("ω ópt", V / c.D * 30 / pi, "rpm", "giro de máxima potencia"); R:dato("Pmáx", u.a(r * Q * V * V / 4 * (1 - c.k * cos(rad(c.be))), "pot", "kW"), "kW", "con ese giro")
    R.v.P, R.v.T, R.v.eta, R.v.V, R.v.u, R.v.F = P, T, P / Pj * 100, V, uu, Fx; R.titular = "P = " .. N(u.a(P, "pot", "kW"), 4) .. " kW   η = " .. N(P / Pj * 100, 4) .. " %"
    if U.mudo then return end
    local Pt = {}; for i = 0, 40 do local x = V * i / 40; Pt[#Pt + 1] = x / (c.D / 2) * 30 / pi; Pt[#Pt + 1] = u.a(r * Q * (V - x) * (1 - c.k * cos(rad(c.be))) * x, "pot", "kW") end
    R.graf[1] = { nom = "Potencia contra giro", x = { min = 0, max = Pt[81], tit = "ω (rpm)" }, y = { min = 0, max = Pt[42] * 1.1, tit = "P (kW)" }, series = { { pts = Pt, col = "azul", nom = "P" } }, guias = { { c.w * 30 / pi, u.a(P, "pot", "kW") } }, lee = { "ω", "rpm", "P", "kW" } }
  end,
  fig = function(F, c, v, u)
    F:pol(H.pts_arco(0, 0, 0.82, 0, 2 * pi, 28), "solido", true); for i = 0, 11 do local a = 2 * pi * i / 12; local x, y = cos(a), sin(a); F:pol(H.pts_arco(x * 0.95, y * 0.95, 0.12, a - pi / 2 - pi / 2, a + pi / 2 - pi / 2, 6), "merc", true) end
    F:rec(-1.7, -1.02, -0.15, -0.9, F.liq(c.S)); F:pol({ -2.2, -1.2, -1.7, -1.02, -1.7, -0.9, -2.2, -0.72 }, F.liq(c.S), true); F:pt(0, 0); F:fl(-1.6, -0.96, 0, "V " .. F.S(v.V) .. " " .. u.vel, "azul", false, 30); F:fl(0, -0.95, 0, "F " .. F.S(v.F) .. " " .. u.F, "rojo", false, 60); F:txt(0, 0.3, F.S(c.w * 30 / pi) .. " rpm", "azul"); F:txt(0, -0.3, "D " .. F.S(c.D) .. " " .. u.L, "gris"); F:txt(1.1, 0.4, "u " .. F.S(v.u) .. " " .. u.vel, "azul", "i", 4); F.mr = 70; F.ml = 20
  end }
return L
