-- mod/em2.lua - Muro de contención en voladizo o de gravedad: volteo, deslizamiento y presiones en la base.
local M = require("core.mate")
local P = require("core.portante")
local EM = require("mod.em1")
local U = require("ui.unidades")
local G = require("ui.graf")
local sin, cos, tan, max, min, atan, RAD = math.sin, math.cos, math.tan, math.max, math.min, math.atan, M.RAD
return {
  cod = "EM2", nom = "Muro: estabilidad", que = "Volteo, deslizamiento, base",
  datos = {
    { "H", "Altura del alzado", "long", 5, pos = true, desc = "Sobre la zapata" }, { "t1", "Corona", "long", 0.3, pos = true }, { "t2", "Base del alzado", "long", 0.5, pos = true, desc = "Muro de gravedad: ancho grande" },
    { "cara", "Cara inclinada", { "Frontal", "Posterior" }, 1 },
    { "pu", "Punta", "long", 0.8, min = 0, desc = "De la punta al alzado" }, { "ta", "Talón", "long", 2, min = 0 }, { "D", "Espesor zapata", "long", 0.55, pos = true }, { "Df", "Desplante", "long", 1.2, min = 0, desc = "Suelo frente al muro, sobre el nivel de la base" },
    { "gc", "γ concreto", "peso", 23.5, pos = true }, { "g1", "γ relleno", "peso", 17.5, pos = true }, { "f1", "φ' relleno", "ang", 32, pos = true, max = 50 }, { "al", "Relleno α", "ang", 0, min = 0, max = 40 },
    { "q", "Sobrecarga", "pres", 10, min = 0, desc = "Sobre el relleno (se toma con α = 0)" },
    { "g2", "γ base", "peso", 18.5, pos = true }, { "f2", "φ' base", "ang", 24, min = 0, max = 50 }, { "c2", "c' base", "pres", 20, min = 0 },
    { "k1", "k1 (φ)", nil, 0.67, pos = true, max = 1, desc = "δ = k1·φ'2" }, { "k2", "k2 (c)", nil, 0.67, min = 0, max = 1, desc = "Adherencia = k2·c'2" },
    { "pp", "Empuje pasivo", { "Se incluye", "No se incluye" }, 1 },
    { "kh", "Sismo kh", nil, 0, min = 0, max = 0.5, desc = "Mononobe-Okabe sobre el plano del talón, más inercia del muro y el suelo" },
    { "sv", "FS volteo mín.", nil, 2, pos = true }, { "sd", "FS desliz. mín.", nil, 1.5, pos = true }, { "sq", "FS capacidad mín.", nil, 3, pos = true },
  },
  modelo = function(g, d, v)
    local B = d.pu + d.t2 + d.ta
    local ta = tan(d.al * RAD)
    local xa, xb = d.pu, d.pu + d.t2
    local ca, cb = xa, xb
    if d.cara == 1 then ca = xb - d.t1 else cb = xa + d.t1 end
    local T = d.H + d.D
    g:mundo(-0.35 * B, 1.35 * B, v and -0.38 * T or -0.12 * T, T + ta * d.ta, { 2, 2, 14, 2 })
    g:rect(-99 * B, -99 * T, 99 * B, 0, G.SUELO[2]); g:rect(-99 * B, 0, xb, d.Df, G.SUELO[2]); g:linea({ -99 * B, d.Df, xa, d.Df }, G.NEGRO)
    local L = 99 * B
    g:pol({ cb, T, xb, d.D, B, d.D, B, 0, L, 0, L, T + ta * (L - cb) }, G.SUELO[1]); g:linea({ cb, T, L, T + ta * (L - cb) }, G.NEGRO)
    if d.q > 0 and d.al == 0 then g:reparto(cb, 1.33 * B, T, 9) end
    g:rect(0, 0, B, d.D, G.CONC, G.NEGRO); g:pol({ xa, d.D, xb, d.D, cb, T, ca, T }, G.CONC, G.NEGRO)
    g:raya(B, 0, B, T + ta * (B - cb), G.ROJO)
    if v then
      g:flecha(B + 0.3 * B, v.yp, B, v.yp, G.ROJO, 5); g:letra(7); g:txt("Ph " .. U.n("flin", v.Ph), B, v.yp, G.ROJO, "i", 5, -12)
      local k = 0.2 * T / max(v.qp, v.qt, 1e-9)
      local x1 = v.xc and min(B, v.xc) or B
      g:pol({ 0, 0, x1, 0, x1, -max(0, v.qt) * k, 0, -v.qp * k }, { 214, 184, 232 }, G.MORADO)
      g:txt(U.n("pres", v.qp), 0, -v.qp * k, G.MORADO, "i", 0, 1); g:txt(U.n("pres", v.qt), B, -v.qt * k, G.MORADO, "d", 0, 1)
    end
  end,
  calc = function(d, r)
    M.exige(d.t2 >= d.t1, "La base del alzado debe ser al menos la corona.")
    M.exige(d.al <= d.f1, "α no puede ser mayor que φ' del relleno.")
    local B, al = d.pu + d.t2 + d.ta, d.al * RAD
    local p, l, n = function(v) return U.n("pres", v) end, function(v) return U.n("long", v) end, function(v) return U.n("flin", v) end
    local xb, cb = d.pu + d.t2, d.cara == 1 and d.pu + d.t2 or d.pu + d.t1       -- arista posterior abajo y arriba
    local Hr = d.H + (B - cb) * tan(al)
    local H1 = Hr + d.D
    r:tit("Empuje activo (Rankine en el plano del talón)")
    r:ec("H'", "H + D + talón·tan α", l(d.H) .. " + " .. l(d.D) .. " + " .. l(B - cb) .. "·tan " .. U.num(d.al) .. "°", H1, "long")
    local Ka = EM.K.rankine(d.f1 * RAD, al, 0, true)
    r:ec("Ka", al == 0 and "tan²(45 - φ'/2)" or "Rankine con relleno inclinado", nil, Ka)
    local q = d.al == 0 and d.q or 0
    local P1, P2 = Ka * d.g1 * H1 ^ 2 / 2, Ka * q * H1
    r:ec("Pa", "½Ka·γ1·H'²", "½·" .. U.num(Ka) .. "·" .. U.n("peso", d.g1) .. "·" .. l(H1) .. "²", P1, "flin")
    if q > 0 then r:ec("Pq", "Ka·q·H'", U.num(Ka) .. "·" .. p(q) .. "·" .. l(H1), P2, "flin") end
    local Pv, Ph = (P1 + P2) * sin(al), (P1 + P2) * cos(al)
    local MO = P1 * cos(al) * H1 / 3 + P2 * cos(al) * H1 / 2
    -- pesos: área, brazo desde la punta, γ, altura del centro
    local W = {}
    local function pon(nom, A, x, g, y) if A > 1e-12 then W[#W + 1] = { nom, A * g, x, A * g * x, y } end end
    pon("Zapata", B * d.D, B / 2, d.gc, d.D / 2)
    local dt = d.t2 - d.t1
    if d.cara == 1 then pon("Alzado, recto", d.t1 * d.H, xb - d.t1 / 2, d.gc, d.D + d.H / 2); pon("Alzado, cuña", dt * d.H / 2, d.pu + 2 * dt / 3, d.gc, d.D + d.H / 3)
    else pon("Alzado, recto", d.t1 * d.H, d.pu + d.t1 / 2, d.gc, d.D + d.H / 2); pon("Alzado, cuña", dt * d.H / 2, d.pu + d.t1 + dt / 3, d.gc, d.D + d.H / 3)
      pon("Suelo, cuña", dt * d.H / 2, d.pu + d.t1 + 2 * dt / 3, d.g1, d.D + 2 * d.H / 3) end
    pon("Suelo en talón", d.ta * d.H, B - d.ta / 2, d.g1, d.D + d.H / 2)
    pon("Suelo inclinado", (B - cb) ^ 2 * tan(al) / 2, cb + 2 * (B - cb) / 3, d.g1, d.D + d.H + (B - cb) * tan(al) / 3)
    if q > 0 then W[#W + 1] = { "Sobrecarga", q * (B - cb), (B + cb) / 2, q * (B - cb) * (B + cb) / 2, 0, true } end
    if Pv > 0 then W[#W + 1] = { "Pv", Pv, B, Pv * B, 0, true } end
    local V, MR, T = 0, 0, {}
    for i, w in ipairs(W) do V, MR = V + w[2], MR + w[4]; T[i] = { w[1], n(w[2]), l(w[3]), U.n("moml", w[4]) } end
    T[#T + 1] = { "Suma", n(V), "", U.n("moml", MR) }
    r:tit("Pesos y momentos respecto a la punta")
    local cab = { "Parte", "W (" .. U.et("flin") .. ")", "x (" .. U.et("long") .. ")", "M (" .. U.et("moml") .. ")" }
    r:tabla(cab, T, "m")
    if d.kh > 0 then
      local ps = atan(d.kh)
      local Kae = M.exige(EM.K.coulomb(d.f1 * RAD, al, 0, al, true, ps), "Mononobe-Okabe no tiene solución: φ' - ψ - α < 0.")
      local Ke0 = EM.K.coulomb(d.f1 * RAD, al, 0, al, true, 0)
      local dP = (Kae - Ke0) * (d.g1 * H1 ^ 2 / 2 + q * H1) * cos(al)
      local In, Mi = 0, 0
      for _, w in ipairs(W) do if not w[6] then In = In + d.kh * w[2]; Mi = Mi + d.kh * w[2] * w[5] end end
      r:tit("Sismo")
      r:ec("ψ", "atan(kh)", nil, ps / RAD, "ang"); r:ec("Kae", "Mononobe-Okabe con δ = α", nil, Kae)
      r:ec("ΔPh", "(Kae - Ka)(½γH'² + qH')cos α, a 0.6H'", nil, dP, "flin"); r:ec("Inercia", "kh·ΣW", nil, In, "flin")
      Ph = Ph + dP + In; MO = MO + dP * 0.6 * H1 + Mi
    end
    r:tit("Volteo")
    r:ec("Ph", "fuerza horizontal", nil, Ph, "flin"); r:ec("Mo", "momento de volteo", nil, MO, "moml")
    local FV = MR / MO
    r:ec("FS", "ΣMr/ΣMo", U.n("moml", MR) .. "/" .. U.n("moml", MO), FV)
    r:tit("Deslizamiento")
    local Kp = tan((45 + d.f2 / 2) * RAD) ^ 2
    local Pp = d.pp == 1 and Kp * d.g2 * d.Df ^ 2 / 2 + 2 * d.c2 * math.sqrt(Kp) * d.Df or 0
    if d.pp == 1 then r:ec("Pp", "½Kp·γ2·Df² + 2c'2√Kp·Df", "Kp = " .. U.num(Kp), Pp, "flin") end
    local Rf = V * tan(d.k1 * d.f2 * RAD) + B * d.k2 * d.c2
    r:ec("Fr", "ΣV·tan(k1φ'2) + B·k2·c'2", n(V) .. "·tan(" .. U.num(d.k1 * d.f2) .. "°) + " .. l(B) .. "·" .. p(d.k2 * d.c2), Rf, "flin")
    local FD = (Rf + Pp) / Ph
    r:ec("FS", "(Fr + Pp)/Ph", "(" .. n(Rf) .. " + " .. n(Pp) .. ")/" .. n(Ph), FD)
    r:tit("Presión en la base")
    local X = (MR - MO) / V
    M.exige(X > 0, "La resultante cae fuera de la base: el muro se voltea (FS = " .. U.num(FV, 3) .. ").")
    local e = B / 2 - X
    r:ec("x", "(ΣMr - ΣMo)/ΣV", nil, X, "long"); r:ec("e", "B/2 - x", l(B / 2) .. " - " .. l(X), e, "long")
    local qp, qt, xc
    if math.abs(e) <= B / 6 then
      qp, qt = V / B * (1 + 6 * e / B), V / B * (1 - 6 * e / B)
      r:ec("q punta", "ΣV/B(1 + 6e/B)", nil, qp, "pres"); r:ec("q talón", "ΣV/B(1 - 6e/B)", nil, qt, "pres")
    elseif e > 0 then qp, qt, xc = 2 * V / (3 * X), 0, 3 * X; r:ec("q punta", "2ΣV/(3x), con e > B/6", nil, qp, "pres"); r:ec("Contacto", "3x", nil, 3 * X, "long")
    else qp, qt = 0, 2 * V / (3 * (B - X)); r:ec("q talón", "2ΣV/(3(B - x)), con e < -B/6", nil, qt, "pres") end
    r:tit("Capacidad de la base (ecuación general)")
    local B1, inc = B - 2 * math.abs(e), math.atan2(Ph, V) / RAD
    local qu, k = P.qu({ met = 2, B = B1, L = 1e9, B0 = B, Df = d.Df, c = d.c2, f = d.f2, q = d.g2 * d.Df, g = d.g2, i = inc, franja = true })
    r:ec("B'", "B - 2e", nil, B1, "long"); r:ec("ψ", "atan(Ph/ΣV)", nil, inc, "ang")
    r:tabla({ "Término", "N", "Prof.", "Incl.", "Valor (" .. U.et("pres") .. ")" }, { { "c", U.num(k.nc), U.num(k.dc), U.num(k.ic), p(k.tc) }, { "q", U.num(k.nq), U.num(k.dq), U.num(k.iq), p(k.tq) }, { "γ", U.num(k.ng), "1", U.num(k.ig), p(k.tg) } }, "m")
    local qm = max(qp, qt)
    local FQ = qu / qm
    r:ec("qu", "suma", nil, qu, "pres"); r:ec("FS", "qu/q máx", p(qu) .. "/" .. p(qm), FQ)
    r:sec("Factores de seguridad"); r:dato("Volteo", FV, nil, "mínimo " .. U.num(d.sv)); r:dato("Deslizamiento", FD, nil, "mínimo " .. U.num(d.sd)); r:dato("Capacidad", FQ, nil, "mínimo " .. U.num(d.sq))
    r:sec("Base"); r:dato("e", e, "long", "B/6 = " .. U.t("long", B / 6)); r:dato("q punta", qp, "pres"); r:dato("q talón", qt, "pres"); r:dato("qu", qu, "pres")
    r:sec("Fuerzas"); r:dato("ΣV", V, "flin"); r:dato("Ph", Ph, "flin"); r:dato("Pp", Pp, "flin"); r:dato("ΣMr", MR, "moml"); r:dato("ΣMo", MO, "moml")
    r:tabla(cab, T, "r")
    if d.q > 0 and d.al > 0 then r:nota("La sobrecarga no se tomó en cuenta porque α es mayor que 0.") end
    r:cumple("volteo: " .. U.num(FV, 3) .. " ≥ " .. U.num(d.sv), FV >= d.sv); r:cumple("deslizamiento: " .. U.num(FD, 3) .. " ≥ " .. U.num(d.sd), FD >= d.sd)
    r:cumple("e ≤ B/6", math.abs(e) <= B / 6); r:cumple("capacidad: " .. U.num(FQ, 3) .. " ≥ " .. U.num(d.sq), FQ >= d.sq)
    r:titular("FSv = " .. U.num(FV, 3) .. "  FSd = " .. U.num(FD, 3))
    r.v = { Ph = Ph, yp = MO / Ph, qp = qp, qt = qt, xc = xc, FV = FV, FD = FD, FQ = FQ, e = e, V = V }
  end,
  vistas = { { "Muro, empuje y presión en la base", function(g, d, v) require("mod.em2").modelo(g, d, v) end } },
}
