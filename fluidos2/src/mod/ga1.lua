-- mod/ga1.lua - Golpe de ariete: celeridad, Joukowsky, Michaud y método de las características.
local M = require("core.mate")
local F = require("core.fluido")
local U = require("ui.unidades")
local G = require("ui.graf")
local MAT = { "Acero", "Hierro dúctil", "Hierro fundido", "PVC", "PEAD", "Concreto", "Otro" }
local EM = { 207e6, 166e6, 100e6, 2.9e6, 0.9e6, 30e6 }          -- kPa
return {
  EM = EM, cod = "TR1", nom = "Golpe de ariete", que = "Celeridad, Joukowsky, Michaud y características",
  datos = { { "L", "Longitud", "long", 1200, pos = true }, { "D", "Diámetro int.", "diam", 0.3, pos = true }, { "e", "Espesor", "corto", 0.006, pos = true }, { "mt", "Material", MAT, 1 }, { "E", "E", "modE", 200e6, pos = true, si = function(d) return d.mt == 7 end },
    { "c", "Anclaje c", nil, 1, pos = true, max = 1.25, desc = "1 con juntas; 0.91 anclado; 0.95 sujeto arriba" }, { "Q", "Caudal", "caudal", 0.12, pos = true }, { "H0", "Carga estática", "long", 80, pos = true, desc = "Nivel del tanque sobre la válvula" }, { "f", "f", nil, 0.018, min = 0 }, { "t", "Tiempo de cierre", "tiempo", 5, min = 0 } },
  modelo = function(g, d)
    g:mundo(0, 12, -1, 8); g:rect(0, 4, 3, 7, { 190, 218, 255 }); g:linea({ 0, 7.6, 0, 4, 3, 4 }, G.NEGRO, true); g:agua(0, 3, 7); g:linea({ 3, 4.4, 10, 1 }, G.CONC, true); g:linea({ 3, 4, 10, 0.6 }, G.NEGRO, true)
    g:pol({ 10, 0.2, 10, 1.4, 11, 0.2, 11, 1.4 }, G.ROJO); g:raya(3, 7, 12, 7); g:cota(11.5, 0.8, 11.5, 7, "H0"); g:txt("L", 6, 3.2)
  end,
  calc = function(d, r, paso)
    local K, rho = 2.19e6, 998.2                                -- kPa, kg/m³
    local E = d.mt < 7 and EM[d.mt] or d.E
    local a = math.sqrt(K * 1000 / rho) / math.sqrt(1 + K * d.D * d.c / (E * d.e))
    local A = math.pi * d.D ^ 2 / 4
    local V = d.Q / A
    r:ec("V", "Q/A", nil, V, "vel")
    r:ec("a", "√(K/ρ)/√(1 + c·K·D/(E·e))", "K = 2.19 GPa, E = " .. U.num(E / 1e6) .. " GPa", a, "vel")
    local Tc = 2 * d.L / a
    r:ec("Tc", "2L/a", "2·" .. U.n("long", d.L) .. "/" .. U.n("vel", a), Tc, "tiempo")
    local dJ = a * V / F.g
    r:ec("ΔH Joukowsky", "a·V/g", nil, dJ, "long")
    local rap = d.t <= Tc
    local dH = dJ
    if rap then r:txt("Cierre rápido (t ≤ Tc): la sobrepresión llega completa a la válvula.")
    else dH = math.min(dJ, 2 * d.L * V / (F.g * d.t)); r:txt("Cierre lento (t > Tc): fórmula de Michaud."); r:ec("ΔH Michaud", "2·L·V/(g·t)", nil, dH, "long") end
    -- características
    local hf = d.f * d.L / d.D * V * V / 2 / F.g
    local Hv = d.H0 - hf
    M.exige(Hv > 0, "La fricción (" .. U.t("long", hf) .. ") consume toda la carga: ese caudal no es posible.")
    local N = 20
    local dt = d.L / N / a
    local B, R = a / (F.g * A), d.f * (d.L / N) / (2 * F.g * d.D * A * A)
    local h, q, mx, mn = {}, {}, {}, {}
    for i = 0, N do h[i] = d.H0 - hf * i / N; q[i] = d.Q; mx[i], mn[i] = h[i], h[i] end
    local tf = math.max(d.t + 4 * Tc, 6 * Tc)
    local nt = math.min(3000, math.ceil(tf / dt))
    local T, Y, sal = { 0 }, { h[N] }, math.max(1, math.floor(nt / 300))
    for k = 1, nt do
      local t = k * dt
      local tau = d.t > 0 and math.max(0, 1 - t / d.t) or 0
      local h2, q2 = {}, {}
      for i = 1, N - 1 do
        local Cp = h[i - 1] + B * q[i - 1] - R * q[i - 1] * math.abs(q[i - 1])
        local Cm = h[i + 1] - B * q[i + 1] + R * q[i + 1] * math.abs(q[i + 1])
        h2[i] = (Cp + Cm) / 2; q2[i] = (Cp - Cm) / (2 * B)
      end
      h2[0] = d.H0; q2[0] = (d.H0 - h[1] + B * q[1] - R * q[1] * math.abs(q[1])) / B
      local Cp = h[N - 1] + B * q[N - 1] - R * q[N - 1] * math.abs(q[N - 1])
      if tau <= 0 then q2[N], h2[N] = 0, Cp
      else local Cv = (d.Q * tau) ^ 2 / (2 * Hv); q2[N] = -B * Cv + math.sqrt((B * Cv) ^ 2 + 2 * Cv * math.max(0, Cp)); h2[N] = Cp - B * q2[N] end
      h, q = h2, q2
      for i = 0, N do mx[i], mn[i] = math.max(mx[i], h[i]), math.min(mn[i], h[i]) end
      if k % sal == 0 then T[#T + 1] = t; Y[#Y + 1] = h[N] end
      if k % 20 == 0 then paso(k / nt) end
    end
    r:tit("Método de las características"); r:txt("Tubo en " .. N .. " tramos, Δt = " .. U.num(dt) .. " s, válvula que cierra en forma lineal y descarga al aire. Fricción con f constante.")
    r:ec("H máxima en la válvula", "calculada", nil, mx[N], "long")
    r:sec("Resultado"); r:dato("a", a, "vel", "celeridad"); r:dato("Tc", Tc, "tiempo", rap and "cierre rápido" or "cierre lento"); r:dato("ΔH", dH, "long", rap and "Joukowsky" or "Michaud"); r:dato("Δp", dH * 9.79, "pres")
    r:dato("H máx (fórmula)", d.H0 + dH, "long"); r:sec("Por características"); r:dato("H máx", mx[N], "long", "en la válvula"); r:dato("H mín", mn[N], "long", "en la válvula")
    local p = mx[N] * 9.79
    r:dato("Esfuerzo del tubo", p * d.D / (2 * d.e) / 1000, nil, "MPa, p·D/2e")
    if mn[N] < -10 then r:nota("La carga mínima baja de -10 m: habría separación de columna, que este cálculo no incluye.") end
    r:titular("ΔH = " .. U.t("long", dH)); r.v = { T = T, Y = Y, mx = mx, mn = mn, N = N, a = a, dH = dH, H0 = d.H0, hf = hf }
  end,
  vistas = { { "Carga en la válvula", function(g, d, v) local y = {}; for i, h in ipairs(v.Y) do y[i] = U.val("long", h) end; g:xy({ s = { { x = v.T, y = y } }, x0 = 0, ex = "t (s)", ey = "H (" .. U.et("long") .. ")", nx = "t", ny = "H" }) end },
    { "Envolvente a lo largo del tubo", function(g, d, v)
      local x, a, b, c = {}, {}, {}, {}
      for i = 0, v.N do x[i + 1] = U.val("long", d.L * i / v.N); a[i + 1] = U.val("long", v.mx[i]); b[i + 1] = U.val("long", v.mn[i]); c[i + 1] = U.val("long", d.H0 - v.hf * i / v.N) end
      g:xy({ s = { { x = x, y = a, nom = "máx", c = G.ROJO }, { x = x, y = b, nom = "mín" }, { x = x, y = c, nom = "inicial", c = G.GRIS, raya = true } }, ex = "x desde el tanque (" .. U.et("long") .. ")", ey = "H (" .. U.et("long") .. ")", nx = "x", ny = "H" })
    end } },
}
