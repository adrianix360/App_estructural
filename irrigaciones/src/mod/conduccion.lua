-- mod/conduccion.lua - Caida vertical, gradas, rapida, alcantarilla, sifon invertido y acueducto.
local U = require("core.unid")
local H = require("core.hidr")
local N = U.N
local L = {}
local max, min, sqrt, pi, abs = math.max, math.min, math.sqrt, math.pi, math.abs

-- campos de un canal trapezoidal; p: prefijo, t: rotulo corto
local function canal(p, t)
  return { id = p .. "b", etq = "Canal" .. t .. ": base b", dim = "m", pos = true }, { id = p .. "z", etq = "Canal" .. t .. ": talud z", min = 0, max = 10, def = 0 }, { id = p .. "n", etq = "Canal" .. t .. ": n", pos = true, max = 0.2, def = 0.014 }, { id = p .. "s", etq = "Canal" .. t .. ": pendiente", dim = "m/m", pos = true, max = 0.1 }
end
local function junta(...) local r = {}; for _, t in ipairs({ ... }) do for _, v in ipairs(t) do r[#r + 1] = v end end return r end
L.canal, L.junta = canal, junta
local function flujo(R, c, p, tit, sub, Q)
  local k = H.canal(Q or c.q, c[p .. "b"], c[p .. "z"], c[p .. "n"], c[p .. "s"])
  R:c("y" .. sub, k.y, "m", "Tirante normal del canal " .. tit, "de Q = A Rh^(2/3) √S/n", "con b = #, z = #, n = #, S = #", c[p .. "b"], c[p .. "z"], c[p .. "n"], c[p .. "s"])
  R:c("v" .. sub, k.v, "m/s", "Velocidad", "Q/A", "#/#", Q or c.q, k.A)
  R:c("E" .. sub, k.E, "m", "Energía específica", "y + v²/(2g)", "# + #²/#", k.y, k.v, 2 * U.g)
  return k
end
L.flujo = flujo
local function talud(d, x1, y1, x2, y2, h) d[#d + 1] = { "terr", { x1, y1, x2, y2, x2, y2 - h, x1, y1 - h } } end

-- ------------------------------------------------------------- caida vertical
L[1] = { id = "CO1", nom = "Caída vertical", sub = "número de caída, lámina, colchón y ventilación",
  ayuda = "Para desniveles de hasta unos 2 m en canales. El ancho, si queda vacío, sale de q = 1.48 H^1.5 con H la energía de llegada. La poza al pie se hunde lo que falte para contener el resalto.",
  campos = junta({ { id = "q", etq = "Caudal", dim = "m³/s", pos = true }, { id = "dz", etq = "Desnivel Δz", dim = "m", pos = true, max = 10 } }, { canal("a", " arriba") }, { canal("s", " abajo") }, { { id = "b", etq = "Ancho de la caída", dim = "m", pos = true, opc = true } }),
  ejemplos = { { nom = "Caída de 1.2 m con 1.5 m³/s", c = { q = 1.5, dz = 1.2, ab = 1.2, az = 1, an = 0.015, as = 0.001, sb = 1.2, sz = 1, sn = 0.015, ss = 0.001 } }, { nom = "Caída de 0.8 m, canal rectangular", c = { q = 0.6, dz = 0.8, ab = 1, az = 0, an = 0.014, as = 0.0015, sb = 1, sn = 0.014, ss = 0.0012 } } },
  calc = function(c, R)
    local g = U.g
    R:cap("Canal de llegada y de salida")
    local a = flujo(R, c, "a", "de arriba", "n1"); local s = flujo(R, c, "s", "de abajo", "n2")
    R:revisar(a.F < 1, "El canal de arriba tiene flujo subcrítico")
    R:cap("Sección de la caída")
    local B = c.b
    if B then R:c("B", B, "m", "Ancho") else B = c.q / (1.48 * a.E ^ 1.5); R:c("B", B, "m", "Ancho", "Q/(1.48 H^1.5)", "#/(1.48 · #^1.5)", c.q, a.E) end
    local q = c.q / B
    R:c("q", q, "m²/s", "Caudal unitario", "Q/B", "#/#", c.q, B)
    local yc = (q * q / g) ^ (1 / 3); R:c("yc", yc, "m", "Tirante crítico", "(q²/g)^(1/3)", "(#²/#)^(1/3)", q, g)
    R:cap("Al pie de la caída")
    local r, D, Ld, yp, y1, y2, z = 0
    for _ = 1, 40 do
      z = c.dz + r
      D = q * q / (g * z ^ 3)
      Ld, yp, y1, y2 = 4.3 * D ^ 0.27 * z, D ^ 0.22 * z, 0.54 * D ^ 0.425 * z, 1.66 * D ^ 0.27 * z
      local n = max(0, y2 - s.y); if abs(n - r) < 1e-8 then break end; r = n
    end
    if r > 0 then r = H.arriba(r, 0.05); z = c.dz + r; D = q * q / (g * z ^ 3); Ld, yp, y1, y2 = 4.3 * D ^ 0.27 * z, D ^ 0.22 * z, 0.54 * D ^ 0.425 * z, 1.66 * D ^ 0.27 * z end
    R:c("r", r, "m", "Profundidad del colchón", "y2 − yn2 ≥ 0, a múltiplos de 0.05"); R:c("zt", z, "m", "Altura total de caída", "Δz + r", "# + #", c.dz, r)
    R:c("D", D, "", "Número de caída", "q²/(g zt³)", "#²/(# · #³)", q, g, z)
    R:c("Ld", Ld, "m", "Alcance de la lámina", "4.30 D^0.27 zt", "4.30 · #^0.27 · #", D, z); R:c("yp", yp, "m", "Tirante detrás de la lámina", "1.00 D^0.22 zt", "#^0.22 · #", D, z)
    R:c("y1", y1, "m", "Tirante al pie", "0.54 D^0.425 zt", "0.54 · #^0.425 · #", D, z); R:c("y2", y2, "m", "Tirante conjugado", "1.66 D^0.27 zt", "1.66 · #^0.27 · #", D, z)
    local Lj = 6.9 * (y2 - y1); R:c("Lj", Lj, "m", "Longitud del resalto", "6.9 (y2 − y1)", "6.9 · (# − #)", y2, y1); R:c("L", Ld + Lj, "m", "Longitud total del colchón", "Ld + Lj", "# + #", Ld, Lj)
    R:cap("Ventilación")
    local qa = 0.1 * (yp / y1) ^ 1.5 * q
    R:c("Qa", qa * B, "m³/s", "Aire que arrastra la lámina", "0.1 (yp/y1)^1.5 q B", "0.1 · (#/#)^1.5 · # · #", yp, y1, q, B)
    local da = (4 * qa * B / (pi * 20)) ^ 0.5
    R:c("Da", da * 100, "cm", "Tubo de ventilación, con aire a 20 m/s", "√[4 Qa/(20 π)]", "100 · √[4 · #/(20 π)]", qa * B)
    R:revisar(s.y + r >= y2 - 1e-6, "El resalto queda contenido (yn2 + r ≥ y2)"); R:revisar(c.dz <= 2 and true or nil, c.dz <= 2 and "Desnivel propio de una caída vertical (hasta 2 m)" or "Más de 2 m: compare con gradas o rápida"); R:revisar(s.F < 1, "El canal de abajo tiene flujo subcrítico")
    R.titular = "B = " .. N(B, 4) .. " m; colchón de " .. N(Ld + Lj, 4) .. " m, hundido " .. N(r, 3) .. " m"
    local x0, x1 = -max(1.5, 0.5 * (Ld + Lj)), Ld + Lj
    local xf = x1 * 1.35
    local d = {}
    talud(d, x0, c.dz, 0, c.dz, 0.35); talud(d, x1 + 0.2, 0, xf, 0, 0.35 + r)
    d[#d + 1] = { "conc", { -0.25, c.dz, 0, c.dz, 0, -r, x1, -r, x1, 0, x1 + 0.2, 0, x1 + 0.2, -r - 0.25, -0.25, -r - 0.25 } }
    local up = { x0, c.dz + a.y, -3 * yc, c.dz + a.y, 0, c.dz + 0.715 * yc }
    local lam, inf = {}, {}
    for i = 0, 8 do local t = i / 8; lam[#lam + 1] = Ld * t; lam[#lam + 1] = c.dz + 0.715 * yc - (c.dz + 0.715 * yc + r - y1) * t * t; inf[#inf + 1] = Ld * t * 0.94; inf[#inf + 1] = c.dz - (c.dz + r) * t * t end
    local ag = { x0, c.dz, 0, c.dz }
    for i = 3, #inf do ag[#ag + 1] = inf[i] end
    for _, v in ipairs({ x1, -r, x1, 0, xf, 0, xf, s.y, x1, s.y, Ld + 0.6 * Lj, min(s.y, y2 - r), Ld, -r + y1 }) do ag[#ag + 1] = v end
    for i = #lam - 3, 1, -2 do ag[#ag + 1] = lam[i]; ag[#ag + 1] = lam[i + 1] end
    ag[#ag + 1] = -3 * yc; ag[#ag + 1] = c.dz + a.y; ag[#ag + 1] = x0; ag[#ag + 1] = c.dz + a.y
    d[#d + 1] = { "agua", ag }; d[#d + 1] = { "agua", { 0, -r, Ld, -r, Ld * 0.75, min(-r + yp, c.dz * 0.8), 0, min(-r + yp, c.dz * 0.8) } }
    local su = {}; for _, v in ipairs(up) do su[#su + 1] = v end; for i = 3, #lam do su[#su + 1] = lam[i] end; for _, v in ipairs({ Ld + 0.6 * Lj, min(s.y, y2 - r), x1, s.y, xf, s.y }) do su[#su + 1] = v end
    d[#d + 1] = { "lin", "azul", su }; d[#d + 1] = { "lin", "verde", { x0, c.dz + a.E, 0, c.dz + a.E, Ld + 0.6 * Lj, s.E, xf, s.E }, true, nom = "Energía" }; d[#d + 1] = { "lin", "rojo", { x0, c.dz + yc, 0, c.dz + yc }, true, nom = "Crítico" }
    d[#d + 1] = { "ch", 0, x1, -r - 0.35, "L " .. N(x1, 4) }
    R:grafico{ nom = "Perfil de la caída", dib = d, dato = "D " .. N(D, 4) .. "   Ld " .. N(Ld, 4) .. "   y2 " .. N(y2, 4) .. " m" }
  end }

-- ------------------------------------------------------------- gradas
L[2] = { id = "CO2", nom = "Gradas (caída escalonada)", sub = "régimen de flujo, energía disipada y poza",
  ayuda = "Regímenes según Chanson: escalón a escalón (nappe) si yc/h ≤ 0.89 − 0.4 h/l; rasante (skimming) si yc/h ≥ 1.2 − 0.325 h/l; entre los dos hay transición, inestable, que conviene evitar.",
  campos = junta({ { id = "q", etq = "Caudal", dim = "m³/s", pos = true }, { id = "dz", etq = "Desnivel total", dim = "m", pos = true }, { id = "ne", etq = "Número de escalones", min = 1, max = 60 }, { id = "l", etq = "Huella l", dim = "m", pos = true }, { id = "b", etq = "Ancho de las gradas", dim = "m", pos = true, opc = true } }, { canal("a", " arriba") }, { canal("s", " abajo") },
    { { id = "f", etq = "f rasante (Darcy)", pos = true, max = 2, def = 0.2 } }),
  ejemplos = { { nom = "Cuatro gradas de 0.7 m", c = { q = 0.9, dz = 2.8, ne = 4, l = 3.2, b = 1.6, ab = 1.2, az = 0, an = 0.015, as = 0.001, sb = 1.2, sn = 0.015, ss = 0.001 } }, { nom = "Flujo rasante, 20 escalones", c = { q = 4, dz = 6, ne = 20, l = 0.6, b = 2.5, ab = 2.5, an = 0.015, as = 0.002, sb = 2.5, sn = 0.015, ss = 0.0015 } } },
  calc = function(c, R)
    local g = U.g
    R:cap("Canales"); local a = flujo(R, c, "a", "de arriba", "n1"); local s = flujo(R, c, "s", "de abajo", "n2")
    R:cap("Régimen de flujo")
    local ne = math.floor(c.ne + 0.5)
    local h, B = c.dz / ne, c.b or c.ab
    local q = c.q / B; local yc = (q * q / g) ^ (1 / 3)
    R:c("h", h, "m", "Altura de cada escalón", "Δz/N", "#/#", c.dz, ne); R:c("q", q, "m²/s", "Caudal unitario", "Q/B", "#/#", c.q, B); R:c("yc", yc, "m", "Tirante crítico", "(q²/g)^(1/3)", "(#²/#)^(1/3)", q, g)
    local k1, k2, k = 0.89 - 0.4 * h / c.l, 1.2 - 0.325 * h / c.l, yc / h
    R:c("yc/h", k, "", "Relación que define el régimen", "yc/h", "#/#", yc, h); R:c("lím. 1", k1, "", "Hasta aquí, escalón a escalón", "0.89 − 0.4 h/l", "0.89 − 0.4 · #/#", h, c.l); R:c("lím. 2", k2, "", "Desde aquí, rasante", "1.2 − 0.325 h/l", "1.2 − 0.325 · #/#", h, c.l)
    local nap, ras = k <= k1, k >= k2
    R:dato("Régimen", nap and "escalón a escalón" or ras and "rasante" or "transición"); R:sus("Régimen: " .. (nap and "escalón a escalón" or ras and "rasante" or "transición"))
    local D = q * q / (g * h ^ 3)
    local y1, Ld
    local Hm = c.dz + 1.5 * yc
    local dh
    if not ras then
      Ld = 4.3 * D ^ 0.27 * h; y1 = 0.54 * D ^ 0.425 * h
      R:c("D", D, "", "Número de caída del escalón", "q²/(g h³)", "#²/(# · #³)", q, g, h); R:c("Ld", Ld, "m", "Alcance de la lámina", "4.30 D^0.27 h", "4.30 · #^0.27 · #", D, h); R:c("yp", D ^ 0.22 * h, "m", "Tirante detrás de la lámina", "D^0.22 h", "#^0.22 · #", D, h)
      R:c("y1", y1, "m", "Tirante al pie", "0.54 D^0.425 h", "0.54 · #^0.425 · #", D, h)
      dh = 1 - (0.54 * k ^ 0.275 + 1.715 * k ^ -0.55) / (1.5 + c.dz / yc)
      if dh > 0 then R:c("ΔH/H", dh * 100, "%", "Energía disipada en las gradas (Chanson)", "1 − [0.54 (yc/h)^0.275 + 1.715 (yc/h)^(−0.55)]/(1.5 + Δz/yc)", "1 − [0.54 · #^0.275 + 1.715 · #^(−0.55)]/(1.5 + #/#)", k, k, c.dz, yc) end
    else
      local al = math.atan(h / c.l); local x = c.f / (8 * math.sin(al))
      y1 = yc * x ^ (1 / 3); R:c("y1", y1, "m", "Tirante uniforme rasante", "yc [f/(8 sen α)]^(1/3)", "# · [#/(8 · #)]^(1/3)", yc, c.f, math.sin(al))
      dh = 1 - (x ^ (1 / 3) * math.cos(al) + 0.5 * x ^ (-2 / 3)) / (1.5 + c.dz / yc)
      if dh > 0 then R:c("ΔH/H", dh * 100, "%", "Energía disipada, con flujo uniforme al final", "1 − [k^(1/3) cos α + 0.5 k^(−2/3)]/(1.5 + Δz/yc);  k = f/(8 sen α)", "1 − [#^(1/3) · # + 0.5 · #^(−2/3)]/(1.5 + #/#)", x, math.cos(al), x, c.dz, yc) end
    end
    R:cap("Poza al pie")
    local v1 = q / y1; local F = v1 / sqrt(g * y1); local y2 = H.y2(y1, F)
    R:c("v1", v1, "m/s", "Velocidad al pie", "q/y1", "#/#", q, y1); R:c("F1", F, "", "Número de Froude", "v1/√(g y1)", "#/√(# · #)", v1, g, y1); R:c("y2", y2, "m", "Tirante conjugado", "(y1/2)(√(1 + 8 F1²) − 1)", "(#/2) · (√(1 + 8 · #²) − 1)", y1, F)
    local r = max(0, H.arriba(y2 - s.y, 0.05)); local lp = 6 * (y2 - y1)
    R:c("r", r, "m", "Profundidad de la poza", "y2 − yn2 ≥ 0", "# − #", y2, s.y); R:c("Lp", lp, "m", "Longitud de la poza", "6 (y2 − y1)", "6 · (# − #)", y2, y1)
    R:revisar(nap or ras, "No está en régimen de transición"); if nap then R:revisar(c.l >= Ld, "La huella recibe la lámina (l ≥ Ld)"); R:revisar(c.l >= Ld + 6 * (y2 - y1) and true or nil, "El resalto " .. (c.l >= Ld + 6 * (y2 - y1) and "" or "no ") .. "se desarrolla completo en cada escalón") end
    R:revisar(F >= 1.7 or nil, F >= 1.7 and "Froude al pie ≥ 1.7: la poza trabaja" or "Froude menor que 1.7: basta un zampeado"); R:revisar(s.y + r >= y2 - 1e-6, "El resalto queda contenido")
    R.titular = ne .. " gradas de " .. N(h, 3) .. " m, " .. (nap and "escalón a escalón" or ras and "flujo rasante" or "TRANSICIÓN, inestable") .. (dh > 0 and ", disipan " .. N(dh * 100, 3) .. " %" or "")
    local d, x0 = {}, -max(1, 0.12 * ne * c.l)
    local XT = (ne - 1) * c.l
    local xp = XT + (Ld or 0) + lp
    local xf = xp + 0.15 * (xp - x0)
    local cv, sup = { 0, c.dz }, { x0, c.dz + a.y, 0, c.dz + 0.72 * yc }
    for i = 1, ne do
      local x, z = (i - 1) * c.l, c.dz - i * h
      if i == ne then z = -r end
      cv[#cv + 1] = x; cv[#cv + 1] = z
      local xe = i < ne and i * c.l or xp
      cv[#cv + 1] = xe; cv[#cv + 1] = z
      if nap or not ras then
        local lj = min(xe, x + Ld + 0.6 * lp)
        sup[#sup + 1] = x + 0.55 * Ld; sup[#sup + 1] = z + 0.65 * h; sup[#sup + 1] = x + Ld; sup[#sup + 1] = z + y1
        if i < ne then if lj < xe then sup[#sup + 1] = lj; sup[#sup + 1] = z + y2 end; sup[#sup + 1] = xe; sup[#sup + 1] = z + 0.72 * yc end
      elseif i < ne then sup[#sup + 1] = xe; sup[#sup + 1] = z + y1 * 1.05 end
    end
    if ras then sup[#sup + 1] = XT + 0.5 * h; sup[#sup + 1] = -r + y1 end
    for _, v in ipairs({ XT + (Ld or 0) + 0.7 * lp, s.y, xf, s.y }) do sup[#sup + 1] = v end
    local ag = { x0, c.dz }; for _, v in ipairs(cv) do ag[#ag + 1] = v end; for _, v in ipairs({ xp, 0, xf, 0 }) do ag[#ag + 1] = v end; for i = #sup - 1, 1, -2 do ag[#ag + 1] = sup[i]; ag[#ag + 1] = sup[i + 1] end
    local t = 0.12 * c.dz
    for _, v in ipairs({ xp, 0, xp + 0.02 * xf, 0, xp + 0.02 * xf, -r - t, XT - c.l * 0.3, -r - t, -0.3 * c.l, c.dz - h - t, -0.3 * c.l, c.dz }) do cv[#cv + 1] = v end
    talud(d, x0, c.dz, -0.3 * c.l, c.dz, t); talud(d, xp + 0.02 * xf, 0, xf, 0, r + t)
    d[#d + 1] = { "agua", ag }; d[#d + 1] = { "conc", cv }; d[#d + 1] = { "lin", "azul", sup }; d[#d + 1] = { "lin", "verde", { x0, c.dz + a.E, 0, c.dz + a.E, XT + (Ld or 0), -r + y1 + v1 * v1 / 2 / g, XT + (Ld or 0) + 0.7 * lp, s.E, xf, s.E }, true, nom = "Energía" }
    R:grafico{ nom = "Perfil de las gradas", dib = d, dato = "h " .. N(h, 3) .. " m   yc/h " .. N(k, 3) .. "   F1 " .. N(F, 3) }
  end }

-- ------------------------------------------------------------- rapida
L[3] = { id = "CO3", nom = "Rápida con poza", sub = "perfil punto a punto, energía, bordo libre y poza",
  ayuda = "Canal rectangular de fuerte pendiente. Arranca con el tirante crítico y se avanza punto a punto con la ecuación de energía. El ancho, si queda vacío, sale de B = 18.78 √Q/(10.11 + Q). La poza se hunde lo necesario para contener el resalto.",
  campos = junta({ { id = "q", etq = "Caudal", dim = "m³/s", pos = true }, { id = "l", etq = "Longitud horizontal", dim = "m", pos = true }, { id = "dz", etq = "Desnivel", dim = "m", pos = true }, { id = "b", etq = "Ancho de la rápida", dim = "m", pos = true, opc = true }, { id = "n", etq = "n de la rápida", pos = true, max = 0.1, def = 0.014 } }, { canal("a", " arriba") }, { canal("s", " abajo") }, { { id = "tp", etq = "Poza", tipo = "opcion", ops = H.POZAS } }),
  ejemplos = { { nom = "Rápida de 45 m con 9 m de desnivel", c = { q = 1.6, l = 45, dz = 9, n = 0.014, ab = 1, az = 1, an = 0.015, as = 0.001, sb = 1, sz = 1, sn = 0.015, ss = 0.001, tp = 1 } }, { nom = "Rápida corta, 4 m³/s", c = { q = 4, l = 20, dz = 5, b = 2, n = 0.014, ab = 2, az = 0, an = 0.014, as = 0.0015, sb = 2, sn = 0.014, ss = 0.0015, tp = 4 } } },
  calc = function(c, R)
    local g, Q = U.g, c.q
    R:cap("Canales"); local a = flujo(R, c, "a", "de arriba", "n1"); local s = flujo(R, c, "s", "de abajo", "n2")
    R:cap("Rápida")
    local B = c.b
    if B then R:c("B", B, "m", "Ancho de la rápida") else B = H.arriba(18.78 * sqrt(Q) / (10.11 + Q), 0.05); R:c("B", B, "m", "Ancho de la rápida", "18.78 √Q/(10.11 + Q), a múltiplos de 0.05", "18.78 · √#/(10.11 + #)", Q, Q) end
    local q = Q / B; local yc = (q * q / g) ^ (1 / 3); local So = c.dz / c.l
    R:c("q", q, "m²/s", "Caudal unitario", "Q/B", "#/#", Q, B); R:c("yc", yc, "m", "Tirante crítico, al inicio", "(q²/g)^(1/3)", "(#²/#)^(1/3)", q, g); R:c("So", So, "m/m", "Pendiente", "Δz/L", "#/#", c.dz, c.l)
    local yr = H.yn(Q, B, 0, c.n, So); R:c("yn", yr, "m", "Tirante normal en la rápida", "de Manning")
    if yr >= yc then return R:error("Con esa pendiente la rápida no es supercrítica") end
    local np = 20
    local dx = c.l / np; local ds = dx * sqrt(1 + So * So)
    local function Sf(y) local P = B + 2 * y; local v = q / y; return (c.n * v) ^ 2 / (B * y / P) ^ (4 / 3) end
    local function E(y) return y + (q / y) ^ 2 / 2 / g end
    local ys, y = { yc }, yc
    for i = 1, np do
      local f = function(x) return E(x) + (Sf(x) + Sf(y)) / 2 * ds - E(y) - So * dx end
      y = H.raiz(f, 0.02 * yc, i == 1 and yc * 0.9999 or yc) or yr
      ys[i + 1] = y
    end
    R:teo("Entre dos puntos: So Δx + E1 = E2 + Sf medio · Δs, con Sf = n² v²/Rh^(4/3).")
    local fil = {}
    for i = 0, np, 2 do local w = ys[i + 1]; fil[#fil + 1] = { N(i * dx, 4), N(c.dz - So * i * dx, 4), N(w, 4), N(q / w, 4), N(E(w), 4) } end
    R:tabla({ "x m", "z m", "y m", "v m/s", "E m" }, fil); R:mtabla({ "x m", "z m", "y m", "v m/s", "E m" }, fil)
    local ye = ys[np + 1]; local ve = q / ye
    R:c("ye", ye, "m", "Tirante al final", "último punto del perfil"); R:c("ve", ve, "m/s", "Velocidad al final", "q/ye", "#/#", q, ye)
    local bl = 0.61 + 0.0371 * ve * ye ^ (1 / 3)
    R:c("BL", bl, "m", "Bordo libre", "0.61 + 0.0371 v y^(1/3)", "0.61 + 0.0371 · # · #^(1/3)", ve, ye)
    R:c("Lt", abs(a.T - B) / 2 / math.tan(12.5 * pi / 180), "m", "Transición de entrada, a 12.5°", "|T − B|/(2 tan 12.5°)", "|# − #|/(2 tan 12.5°)", a.T, B)
    R:cap("Poza")
    local r, y1, v1, F, y2, tn, fy, lp, fl = 0
    for _ = 1, 60 do
      y1 = H.y1(E(ye) + r, q); v1 = q / y1; F = v1 / sqrt(g * y1); y2 = H.y2(y1, F); tn, fy, lp, fl = H.poza(c.tp, F, v1, y1, y2)
      local k = max(0, fy * y2 - s.y); if abs(k - r) < 1e-7 then break end; r = (r + k) / 2
    end
    if r > 0 then r = H.arriba(r, 0.05); y1 = H.y1(E(ye) + r, q); v1 = q / y1; F = v1 / sqrt(g * y1); y2 = H.y2(y1, F); tn, fy, lp, fl = H.poza(c.tp, F, v1, y1, y2) end
    R:c("r", r, "m", "Profundidad de la poza", N(fy) .. " y2 − yn2, a múltiplos de 0.05"); R:c("y1", y1, "m", "Tirante al pie", "de Ee + r = y1 + q²/(2g y1²)", "de # + # = y1 + #²/(# y1²)", E(ye), r, q, 2 * g); R:c("v1", v1, "m/s", "Velocidad al pie", "q/y1", "#/#", q, y1); R:c("F1", F, "", "Número de Froude", "v1/√(g y1)", "#/√(# · #)", v1, g, y1)
    R:c("y2", y2, "m", "Tirante conjugado", "(y1/2)(√(1 + 8 F1²) − 1)", "(#/2) · (√(1 + 8 · #²) − 1)", y1, F); if lp > 0 then R:c("Lp", lp, "m", "Longitud de la poza, " .. tn, fl) end
    if tn == "USBR tipo III" then
      local h3, h4 = y1 * (0.168 * F + 0.63), y1 * (0.0536 * F + 1.04)
      R:c("h1", y1, "m", "Bloques de entrada: alto, ancho y separación", "y1"); R:c("h3", h3, "m", "Dados intermedios: alto", "y1 (0.168 F1 + 0.63)", "# · (0.168 · # + 0.63)", y1, F); R:c("x3", 0.8 * y2, "m", "Dados intermedios: distancia al inicio", "0.8 y2", "0.8 · #", y2); R:c("h4", h4, "m", "Umbral final: alto", "y1 (0.0536 F1 + 1.04)", "# · (0.0536 · # + 1.04)", y1, F)
    end
    R:c("BLp", 0.1 * (v1 + y2), "m", "Bordo libre de la poza", "0.1 (v1 + y2)", "0.1 · (# + #)", v1, y2)
    R:revisar(s.y + r >= fy * y2 - 1e-6, "El resalto queda dentro de la poza"); R:revisar(a.F < 1, "El canal de llegada es subcrítico"); if c.tp == 4 then R:revisar(F >= 4.5 and v1 <= 18, "USBR III válida: F1 ≥ 4.5 y v1 ≤ 18 m/s") elseif c.tp == 3 then R:revisar(F >= 4.5, "USBR II válida: F1 ≥ 4.5") elseif c.tp == 5 then R:revisar(F >= 2.5 and F <= 4.5, "USBR IV válida: F1 de 2.5 a 4.5") end
    R:revisar(ve <= 20, "Velocidad en el concreto ≤ 20 m/s")
    R.titular = "v al pie " .. N(v1, 4) .. " m/s; poza de " .. N(lp, 4) .. " m, hundida " .. N(r, 3) .. " m"
    local x0, xe = -0.12 * c.l, c.l + lp; local xf = xe + 0.1 * c.l
    local xi = c.l
    local t = max(0.2, 0.05 * c.dz)
    local ag, sup, en = { x0, c.dz, 0, c.dz, xi, 0, xi, -r, xe, -r, xe, 0, xf, 0 }, { x0, c.dz + a.y }, { x0, c.dz + a.E }
    for i = 0, np do local x, z = i * dx, c.dz - So * i * dx; sup[#sup + 1] = x; sup[#sup + 1] = z + ys[i + 1]; en[#en + 1] = x; en[#en + 1] = z + E(ys[i + 1]) end
    for _, v in ipairs({ xi + 0.05 * lp, -r + y1, xi + 0.65 * lp, max(s.y, 0.95 * y2 - r), xe, s.y, xf, s.y }) do sup[#sup + 1] = v end
    for _, v in ipairs({ xi + 0.7 * lp, s.E, xf, s.E }) do en[#en + 1] = v end
    for i = #sup - 1, 1, -2 do ag[#ag + 1] = sup[i]; ag[#ag + 1] = sup[i + 1] end
    local d = {}; talud(d, x0, c.dz, 0, c.dz, t); talud(d, xe, 0, xf, 0, t + r)
    d[#d + 1] = { "agua", ag }; d[#d + 1] = { "conc", { 0, c.dz, xi, 0, xi, -r, xe, -r, xe, 0, xe + 0.01 * c.l, 0, xe + 0.01 * c.l, -r - t, xi - 0.02 * c.l, -r - t, 0, c.dz - t } }; d[#d + 1] = { "lin", "azul", sup }; d[#d + 1] = { "lin", "verde", en, true, nom = "Energía" }
    d[#d + 1] = { "ch", 0, c.l, -r - 1.5 * t, "L " .. N(c.l) }
    R:grafico{ nom = "Perfil de la rápida", dib = d, dato = "y1 " .. N(y1, 4) .. " m   F1 " .. N(F, 4) .. "   Lp " .. N(lp, 4) .. " m" }
    local p1, p2 = {}, {}; for i = 0, np do p1[2 * i + 1], p1[2 * i + 2] = i * dx, ys[i + 1]; p2[2 * i + 1], p2[2 * i + 2] = i * dx, q / ys[i + 1] end
    R:grafico{ nom = "Tirante", x = { min = 0, max = c.l, tit = "distancia, m" }, y = { min = 0, max = yc * 1.1, tit = "y, m" }, lee = { "x", "m", "y", "m" }, series = { { nom = "Tirante", col = "azul", pts = p1 }, { nom = "Normal", col = "verde", pts = { 0, yr, c.l, yr }, raya = true }, { nom = "Crítico", col = "rojo", pts = { 0, yc, c.l, yc }, raya = true } } }
    R:grafico{ nom = "Velocidad", x = { min = 0, max = c.l, tit = "distancia, m" }, y = { min = 0, max = ve * 1.1, tit = "v, m/s" }, lee = { "x", "m", "v", "m/s" }, series = { { nom = "Velocidad", col = "azul", pts = p2 } } }
  end }

-- ------------------------------------------------------------- alcantarilla
L[4] = { id = "CO4", nom = "Alcantarilla", sub = "diámetro, pérdidas, carga disponible y cobertura",
  ayuda = "Cruce de un canal bajo un camino con el tubo lleno. Por velocidad: D = √(4Q/πv). Por Manning: el diámetro que lleva Q con el tirante relativo y/D dado. La capacidad se calcula con toda la carga disponible.",
  campos = { { id = "q", etq = "Caudal", dim = "m³/s", pos = true }, { id = "md", etq = "Diámetro", tipo = "opcion", ops = { "Por velocidad", "Por Manning (y/D)", "Escrito" } }, { id = "v", etq = "Velocidad de diseño", dim = "m/s", pos = true, def = 1.25, si = function(c) return c.md == 1 end }, { id = "yd", etq = "Tirante relativo y/D", pos = true, max = 0.94, def = 0.8, si = function(c) return c.md == 2 end }, { id = "d", etq = "Diámetro", dim = "m", pos = true, si = function(c) return c.md == 3 end },
    { id = "nt", etq = "Número de tubos", min = 1, max = 10, def = 1 }, { id = "l", etq = "Longitud", dim = "m", pos = true }, { id = "s", etq = "Pendiente del tubo", dim = "m/m", pos = true, max = 0.2, def = 0.005 }, { id = "n", etq = "n del tubo", pos = true, max = 0.05, def = 0.013 }, { id = "ke", etq = "Ke entrada", min = 0, def = 0.5 }, { id = "ks", etq = "Ks salida", min = 0, def = 1 }, { id = "dh", etq = "Carga disponible", dim = "m", pos = true }, { id = "co", etq = "Relleno sobre el tubo", dim = "m", min = 0, def = 0.9 }, { id = "cm", etq = "Relleno mínimo", dim = "m", min = 0, def = 0.6 } },
  ejemplos = { { nom = "Cruce de camino de 12 m", c = { q = 1.1, md = 1, v = 1.25, nt = 1, l = 12, s = 0.004, n = 0.013, ke = 0.5, ks = 1, dh = 0.2, co = 0.9, cm = 0.6 } }, { nom = "Dos tubos por Manning", c = { q = 3, md = 2, yd = 0.75, nt = 2, l = 18, s = 0.006, n = 0.013, dh = 0.45, co = 1.2, cm = 0.6 } } },
  calc = function(c, R)
    local g, nt = U.g, math.floor(c.nt); local Q = c.q / nt
    R:cap("Diámetro"); if nt > 1 then R:c("Qt", Q, "m³/s", "Caudal por tubo", "Q/n", "#/#", c.q, nt) end
    local D, pu
    -- capacidad relativa de un tubo parcialmente lleno
    local function geo(k) local t = 2 * math.acos(1 - 2 * k); return (t - math.sin(t)) / 8, t / 2 end      -- A/D2, P/D
    if c.md == 1 then local x = sqrt(4 * Q / (pi * c.v)); R:c("Dreq", x, "m", "Diámetro requerido", "√[4Q/(π v)]", "√[4 · #/(π · #)]", Q, c.v); D, pu = H.comercial(x)
    elseif c.md == 2 then local A, P = geo(c.yd); local x = (Q * c.n / (A * (A / P) ^ (2 / 3) * sqrt(c.s))) ^ (3 / 8); R:c("Dreq", x, "m", "Diámetro requerido", "de Q = A Rh^(2/3) √S/n con y/D = " .. N(c.yd)); D, pu = H.comercial(x)
    else D = c.d end
    R:c("D", D, "m", "Diámetro adoptado" .. (pu and " (" .. pu .. '")' or ""))
    local A = pi * D * D / 4; local v = Q / A; local hv = v * v / 2 / g
    R:cap("Pérdidas a tubo lleno")
    R:c("v", v, "m/s", "Velocidad", "4Q/(π D²)", "4 · #/(π · #²)", Q, D); R:c("hv", hv, "m", "Carga de velocidad", "v²/(2g)", "#²/#", v, 2 * g)
    local he, hf, hs = c.ke * hv, H.mann_t(Q, D, c.n) * c.l, c.ks * hv; local ht = he + hf + hs
    R:c("he", he, "m", "Entrada", "Ke hv", "# · #", c.ke, hv); R:c("hf", hf, "m", "Fricción", "n² v² L/Rh^(4/3)", "#² · #² · #/#^(4/3)", c.n, v, c.l, D / 4); R:c("hs", hs, "m", "Salida", "Ks hv", "# · #", c.ks, hv); R:c("Σh", ht, "m", "Pérdida total", "he + hf + hs", "# + # + #", he, hf, hs)
    local fil = { { "Entrada", N(he, 4), N(he / ht * 100, 3) }, { "Fricción", N(hf, 4), N(hf / ht * 100, 3) }, { "Salida", N(hs, 4), N(hs / ht * 100, 3) }, { "Total", N(ht, 4), "100" } }; R:tabla({ "Pérdida", "m", "%" }, fil)
    R:cap("Capacidad")
    local kf = 2 * g * c.n * c.n * c.l / (D / 4) ^ (4 / 3); local qc = A * sqrt(2 * g * c.dh / (c.ke + c.ks + kf)) * nt
    R:c("Qmáx", qc, "m³/s", "Caudal que pasa con la carga disponible", (nt > 1 and "n " or "") .. "A √[2g ΔH/(Ke + Ks + 2g n² L/Rh^(4/3))]", (nt > 1 and nt .. " · " or "") .. "# · √[# · #/(# + # + #)]", A, 2 * g, c.dh, c.ke, c.ks, kf)
    local k = H.raiz(function(x) local a, p = geo(x); return a * D * D * (a * D / p) ^ (2 / 3) * sqrt(c.s) / c.n - Q end, 1e-3, 0.938)
    if k then R:c("y/D", k, "", "Tirante normal si trabaja como canal", "de Manning en el tubo parcial") else R:nota("Por Manning, el tubo no lleva el caudal como canal: trabaja lleno.") end
    R:c("Lpr", 3 * D, "m", "Protección de salida sugerida (3 D)", "3 D", "3 · #", D)
    R:revisar(ht <= c.dh + 1e-9, "Pérdidas " .. N(ht, 3) .. " m ≤ carga disponible " .. N(c.dh) .. " m"); R:revisar(qc >= c.q, "El tubo pasa el caudal con la carga disponible"); R:revisar(c.co >= c.cm, "Relleno sobre el tubo de al menos " .. N(c.cm) .. " m"); R:revisar(v >= 0.6 and v <= 3, "Velocidad entre 0.6 y 3 m/s"); R:revisar(D >= 0.6 or nil, D >= 0.6 and "Diámetro de al menos 0.60 m, se puede limpiar" or "Diámetro menor que 0.60 m: difícil de limpiar")
    R.titular = (nt > 1 and nt .. " tubos de " or "Tubo de ") .. N(D, 4) .. " m" .. (pu and " (" .. pu .. '")' or "") .. ", pérdida de " .. N(ht, 3) .. " m"
    local e, x0, xf = max(0.08, D / 10), -0.3 * c.l, 1.3 * c.l; local dz = c.s * c.l
    local top, hc = D + e + c.co, D + 0.05
    R:grafico{ nom = "Perfil", dato = "v " .. N(v, 4) .. " m/s   Σh " .. N(ht, 4) .. " m", dib = { { "terr", { x0, dz, 0, dz, c.l, 0, xf, 0, xf, -0.5, x0, -0.5 } }, { "rell", { 0, D + dz + e, 0.08 * c.l, dz + top, 0.92 * c.l, dz + top, c.l, D + e } }, { "agua", { x0, dz, 0, dz, 0, dz + hc + ht, x0, dz + hc + ht }, liso = true }, { "agua", { c.l, 0, xf, 0, xf, dz + hc, c.l, dz + hc } }, { "agua", { 0, dz, c.l, 0, c.l, D, 0, D + dz } },
      { "conc", { 0, dz + D, c.l, D, c.l, D + e, 0, dz + D + e } }, { "conc", { 0, dz, c.l, 0, c.l, -e, 0, dz - e } }, { "lin", "verde", { x0, dz + hc + ht, 0, dz + hc + ht, 0, dz + hc + ht - he, c.l, dz + hc + hs, xf, dz + hc }, true, nom = "Energía" }, { "cv", xf, 0, D, "D " .. N(D, 3) } } }
  end }

-- ------------------------------------------------------------- sifon invertido
local FR = { "Hazen-Williams", "Manning", "Darcy-Colebrook" }
L[5] = { id = "CO5", nom = "Sifón invertido", sub = "diámetro, pérdidas, transiciones y sumergencia",
  ayuda = "Longitudes: rama que baja, tramo del fondo y rama que sube, con sus ángulos. Pérdidas en codos: Kc √(Δ/90) hv. Rejilla: Kirschmer. La pérdida total se aumenta 10 % por seguridad. La carga disponible es el desnivel entre el agua del canal de entrada y la del de salida.",
  campos = junta({ { id = "q", etq = "Caudal", dim = "m³/s", pos = true }, { id = "nt", etq = "Número de tubos", min = 1, max = 6, def = 1 }, { id = "v", etq = "Velocidad de diseño", dim = "m/s", pos = true, def = 2 }, { id = "d", etq = "Diámetro", dim = "m", pos = true, opc = true }, { id = "dh", etq = "Carga disponible", dim = "m", pos = true } }, { canal("c", "") },
    { { id = "l1", etq = "Rama que baja", dim = "m", pos = true }, { id = "l2", etq = "Tramo del fondo", dim = "m", min = 0 }, { id = "l3", etq = "Rama que sube", dim = "m", pos = true }, { id = "a1", etq = "Ángulo de bajada", dim = "°", pos = true, max = 60 }, { id = "a2", etq = "Ángulo de subida", dim = "°", pos = true, max = 60 },
      { id = "fr", etq = "Fricción", tipo = "opcion", ops = FR }, { id = "ch", etq = "C de Hazen-Williams", pos = true, def = 130, si = function(c) return c.fr == 1 end }, { id = "nm", etq = "n del tubo", pos = true, def = 0.012, si = function(c) return c.fr == 2 end }, { id = "ru", etq = "Rugosidad ε", dim = "mm", min = 0, def = 0.15, si = function(c) return c.fr == 3 end },
      { id = "ke", etq = "Ke entrada", min = 0, def = 0.5 }, { id = "ks", etq = "Ks salida", min = 0, def = 1 }, { id = "kc", etq = "Kc codos", min = 0, def = 0.25 }, { id = "sb", etq = "Entre barrotes", dim = "cm", pos = true, def = 5 }, { id = "eb", etq = "Espesor de barrotes", dim = "cm", min = 0, def = 0.95 }, { id = "at", etq = "Inclinación de rejilla", dim = "°", pos = true, max = 90, def = 60 }, { id = "su", etq = "Sumergencia", tipo = "opcion", ops = { "USBR: 1.5 hv", "Polikov", "Krochin" } } }),
  ejemplos = { { nom = "Cruce de quebrada, 0.7 m³/s", c = { q = 0.7, nt = 1, v = 2, dh = 1.6, cb = 0.8, cz = 1, cn = 0.015, cs = 0.0008, l1 = 28, l2 = 45, l3 = 26, a1 = 20, a2 = 22, fr = 1, ch = 130, ke = 0.5, ks = 1, kc = 0.25, sb = 5, eb = 0.95, at = 60, su = 1 } },
    { nom = "Dos tubos, Darcy-Colebrook", c = { q = 2.4, nt = 2, v = 2.2, dh = 1.8, cb = 1.5, cz = 1.5, cn = 0.025, cs = 0.0006, l1 = 40, l2 = 60, l3 = 40, a1 = 15, a2 = 15, fr = 3, ru = 0.15, su = 3 } } },
  calc = function(c, R)
    local g, nt = U.g, math.floor(c.nt); local Q = c.q / nt
    R:cap("Canal"); local k = flujo(R, c, "c", "", "")
    R:cap("Tubo"); if nt > 1 then R:c("Qt", Q, "m³/s", "Caudal por tubo", "Q/n", "#/#", c.q, nt) end
    local D, pu = c.d
    if not D then local x = sqrt(4 * Q / (pi * c.v)); R:c("Dreq", x, "m", "Diámetro para la velocidad de diseño", "√[4Q/(π v)]", "√[4 · #/(π · #)]", Q, c.v)
      D, pu = H.comercial(x) end
    R:c("D", D, "m", "Diámetro adoptado" .. (pu and " (" .. pu .. '")' or ""))
    local v = 4 * Q / (pi * D * D); local hv = v * v / 2 / g
    R:c("v", v, "m/s", "Velocidad", "4Q/(π D²)", "4 · #/(π · #²)", Q, D); R:c("hv", hv, "m", "Carga de velocidad", "v²/(2g)", "#²/#", v, 2 * g)
    local Lt = max(1.5, max(0, (k.T - D * nt) / 2 / math.tan(12.5 * pi / 180))); R:c("Lt", Lt, "m", "Longitud de las transiciones, a 12.5°", "(T − D)/(2 tan 12.5°) ≥ 1.50", "(# − #)/(2 tan 12.5°)", k.T, D * nt)
    R:cap("Pérdidas")
    local he, hs = c.ke * hv, c.ks * hv
    R:c("he", he, "m", "Entrada", "Ke hv", "# · #", c.ke, hv)
    local vr = k.v; local hr = 2.42 * (c.eb / c.sb) ^ (4 / 3) * vr * vr / 2 / g * math.sin(c.at * pi / 180)
    R:c("hr", hr, "m", "Rejilla (Kirschmer)", "2.42 (e/s)^(4/3) v²/(2g) sen θ", "2.42 · (#/#)^(4/3) · #²/# · sen #°", c.eb, c.sb, vr, 2 * g, c.at)
    local Lg = c.l1 + c.l2 + c.l3; R:c("L", Lg, "m", "Longitud del tubo", "L1 + L2 + L3", "# + # + #", c.l1, c.l2, c.l3)
    local hf
    if c.fr == 1 then hf = H.hazen(Q, D, c.ch) * Lg; R:c("hf", hf, "m", "Fricción (Hazen-Williams)", "10.674 Q^1.852 L/(C^1.852 D^4.871)", "10.674 · #^1.852 · #/(#^1.852 · #^4.871)", Q, Lg, c.ch, D)
    elseif c.fr == 2 then hf = H.mann_t(Q, D, c.nm) * Lg; R:c("hf", hf, "m", "Fricción (Manning)", "10.294 n² Q² L/D^(16/3)", "10.294 · #² · #² · #/#^(16/3)", c.nm, Q, Lg, D)
    else local J, f, Re = H.darcy(Q, D, c.ru / 1000); hf = J * Lg; R:c("Re", Re, "", "Número de Reynolds", "v D/ν", "# · #/#", v, D, H.NU); R:c("f", f, "", "Factor de fricción (Colebrook)", "1/√f = −2 log[ε/(3.7 D) + 2.51/(Re √f)]"); R:c("hf", hf, "m", "Fricción (Darcy)", "f L v²/(D 2g)", "# · # · #²/(# · #)", f, Lg, v, D, 2 * g) end
    local hc = c.kc * (sqrt(c.a1 / 90) + sqrt(c.a2 / 90)) * hv; R:c("hc", hc, "m", "Codos", "Kc [√(α1/90) + √(α2/90)] hv", "# · [√(#/90) + √(#/90)] · #", c.kc, c.a1, c.a2, hv)
    R:c("hs", hs, "m", "Salida", "Ks hv", "# · #", c.ks, hv)
    local ht = he + hr + hf + hc + hs; R:c("Σh", ht, "m", "Pérdida total", "he + hr + hf + hc + hs", "# + # + # + # + #", he, hr, hf, hc, hs); R:c("1.1 Σh", 1.1 * ht, "m", "Con 10 % de seguridad", "1.10 Σh", "1.10 · #", ht)
    local fil = {}; for _, f in ipairs({ { "Entrada", he }, { "Rejilla", hr }, { "Fricción", hf }, { "Codos", hc }, { "Salida", hs }, { "Total", ht } }) do fil[#fil + 1] = { f[1], N(f[2], 4), N(f[2] / ht * 100, 3) } end; R:tabla({ "Pérdida", "m", "%" }, fil)
    R:cap("Sumergencia y presión")
    local S1, S2, S3 = max(0.08, 1.5 * hv), 0.724 * v * sqrt(D), 0.5 * D * (v / sqrt(D)) ^ 0.55
    R:c("S1", S1, "m", "Sumergencia USBR", "1.5 hv ≥ 0.08", "1.5 · #", hv); R:c("S2", S2, "m", "Sumergencia Polikov", "0.724 v √D", "0.724 · # · √#", v, D); R:c("S3", S3, "m", "Sumergencia Krochin", "0.5 D (v/√D)^0.55", "0.5 · # · (#/√#)^0.55", D, v, D)
    local S = ({ S1, S2, S3 })[c.su]; R:c("S", S, "m", "Sumergencia adoptada a la entrada"); R:c("Ss", D / 6, "m", "Sumergencia máxima a la salida", "D/6", "#/6", D)
    local z1, z2 = c.l1 * math.sin(c.a1 * pi / 180), c.l3 * math.sin(c.a2 * pi / 180); local hp = z1 + S + D
    R:c("hB", hp, "m", "Presión máxima en el fondo, sin flujo", "L1 sen α1 + S + D", "# · sen #° + # + #", c.l1, c.a1, S, D)
    R:revisar(1.1 * ht <= c.dh, "Carga: 1.1 Σh = " .. N(1.1 * ht, 3) .. " ≤ " .. N(c.dh) .. " m"); R:revisar(v >= 1.5 and v <= 3.5, "Velocidad entre 1.5 y 3.5 m/s, no sedimenta ni desgasta"); R:revisar(D >= 0.5 or nil, D >= 0.5 and "Diámetro de al menos 0.50 m, se puede limpiar" or "Diámetro menor que 0.50 m: prevea la limpieza")
    if 1.1 * ht < c.dh then R:nota("Sobran " .. N(c.dh - 1.1 * ht, 3) .. " m de carga: puede bajar el diámetro o dejar un remanso a la entrada.") end
    R.titular = (nt > 1 and nt .. " tubos de " or "Tubo de ") .. N(D, 4) .. " m" .. (pu and " (" .. pu .. '")' or "") .. ", Σh = " .. N(ht, 4) .. " m"
    -- dibujo
    local x1, x2, x3 = c.l1 * math.cos(c.a1 * pi / 180), c.l2, c.l3 * math.cos(c.a2 * pi / 180); x2 = x1 + x2; x3 = x2 + x3
    local e = 0.12 * x3; local yb = -z1; local ys = yb + z2
    local w1 = S + D; local w2 = w1 - ht
    local ca = { -e, 0, 0, 0, x1, yb, x2, yb, x3, ys, x3, ys + D, x2, yb + D, x1, yb + D, 0, D }
    R:grafico{ nom = "Perfil del sifón", dato = "v " .. N(v, 4) .. " m/s   1.1 Σh " .. N(1.1 * ht, 4) .. " m   carga " .. N(c.dh) .. " m", dib = { { "agua", { 0, 0, x1, yb, x2, yb, x3, ys, x3, ys + D, x2, yb + D, x1, yb + D, 0, D } }, { "agua", { -e, D, 0, D * 0.2, 0, w1, -e, w1 } }, { "agua", { x3, ys, x3 + e, ys + D, x3 + e, max(ys + D, w2), x3, max(ys + D, w2) } },
      { "terr", { -e, D, 0, D * 0.2, x1, yb, x2, yb, x3, ys, x3 + e, ys + D, x3 + e, yb - 0.15 * z1, -e, yb - 0.15 * z1 } }, { "lin", "gris", { 0, 0, x1, yb, x2, yb, x3, ys } }, { "lin", "gris", { 0, D, x1, yb + D, x2, yb + D, x3, ys + D } }, { "lin", "verde", { -e, w1, 0, w1, 0, w1 - he - hr, x3, w2 + hs, x3 + e, w2 }, true, nom = "Energía" }, { "txt", (x1 + x2) / 2, yb + D + 0.12 * z1, "D " .. N(D, 3) .. " m" }, { "ch", 0, x3, yb - 0.15 * z1, N(x3, 4) .. " m" } } }
  end }

-- ------------------------------------------------------------- acueducto
L[6] = { id = "CO6", nom = "Acueducto (puente canal)", sub = "canoa, transiciones, pérdidas y cotas",
  ayuda = "Canoa rectangular con b = k y (k = 2 es la sección más eficiente). Las cotas suponen el fondo del canal de entrada en la cota escrita y conservan la energía. El peso es del agua y del concreto, por metro, para el cálculo estructural.",
  campos = junta({ { id = "q", etq = "Caudal", dim = "m³/s", pos = true }, { id = "l", etq = "Longitud", dim = "m", pos = true }, { id = "s", etq = "Pendiente de la canoa", dim = "m/m", pos = true, max = 0.05 }, { id = "n", etq = "n de la canoa", pos = true, max = 0.05, def = 0.014 }, { id = "k", etq = "Relación b/y", pos = true, def = 2 }, { id = "b", etq = "Ancho escrito b", dim = "m", pos = true, opc = true }, { id = "bl", etq = "Bordo libre", dim = "m", min = 0, def = 0.25 } }, { canal("c", "") },
    { { id = "ki", etq = "Ki entrada", min = 0, max = 1, def = 0.2 }, { id = "ko", etq = "Ko salida", min = 0, max = 1, def = 0.3 }, { id = "ct", etq = "Cota del fondo, entrada", dim = "m", neg = true, def = 100 }, { id = "e", etq = "Espesor de paredes", dim = "m", pos = true, def = 0.15 } }),
  ejemplos = { { nom = "Canoa de 20 m para 1 m³/s", c = { q = 1, l = 20, s = 0.0018, n = 0.014, k = 2, bl = 0.25, cb = 1, cz = 1, cn = 0.015, cs = 0.001, ki = 0.2, ko = 0.3, ct = 100, e = 0.15 } }, { nom = "Canal de tierra, 2.5 m³/s", c = { q = 2.5, l = 32, s = 0.0012, k = 1.8, bl = 0.3, cb = 1.5, cz = 1.5, cn = 0.025, cs = 0.0006, ct = 452.3 } } },
  calc = function(c, R)
    local g, Q = U.g, c.q
    R:cap("Canal"); local k = flujo(R, c, "c", "", "")
    R:cap("Canoa")
    local b, y = c.b
    if not b then
      y = (Q * c.n / sqrt(c.s) * (c.k + 2) ^ (2 / 3) / c.k ^ (5 / 3)) ^ (3 / 8)
      R:c("yt", y, "m", nil, "[Q n (k + 2)^(2/3)/(k^(5/3) √S)]^(3/8)", "[# · # · (# + 2)^(2/3)/(#^(5/3) · √#)]^(3/8)", Q, c.n, c.k, c.k, c.s)
      b = H.arriba(c.k * y, 0.05); R:c("b", b, "m", "Ancho de la canoa", "k yt, a múltiplos de 0.05", "# · #", c.k, y)
    else R:c("b", b, "m", "Ancho de la canoa") end
    y = H.yn(Q, b, 0, c.n, c.s); local v = Q / (b * y); local F = v / sqrt(g * y)
    R:c("y", y, "m", "Tirante normal en la canoa", "de Q = A Rh^(2/3) √S/n"); R:c("v", v, "m/s", "Velocidad", "Q/(b y)", "#/(# · #)", Q, b, y); R:c("F", F, "", "Número de Froude", "v/√(g y)", "#/√(# · #)", v, g, y); R:c("h", y + c.bl, "m", "Altura interior", "y + BL", "# + #", y, c.bl)
    R:cap("Transiciones y pérdidas")
    local Lt = abs(k.T - b) / 2 / math.tan(12.5 * pi / 180); R:c("Lt", Lt, "m", "Longitud de cada transición, a 12.5°", "|T − b|/(2 tan 12.5°)", "|# − #|/(2 tan 12.5°)", k.T, b)
    local hv = v * v / 2 / g; local dv = hv - k.hv
    local pe, hf, ps = c.ki * max(0, dv), c.s * c.l, c.ko * max(0, dv)
    R:c("Δhv", dv, "m", "Cambio de la carga de velocidad", "(v² − vc²)/(2g)", "(#² − #²)/#", v, k.v, 2 * g); R:c("he", pe, "m", "Pérdida a la entrada", "Ki Δhv", "# · #", c.ki, dv); R:c("hf", hf, "m", "Fricción en la canoa", "S L", "# · #", c.s, c.l); R:c("hs", ps, "m", "Pérdida a la salida", "Ko Δhv", "# · #", c.ko, dv); R:c("Σh", pe + hf + ps, "m", "Pérdida total", "he + hf + hs", "# + # + #", pe, hf, ps)
    R:cap("Cotas")
    local EA = c.ct + k.E; local zB = EA - pe - y - hv; local zC = zB - hf; local zD = EA - pe - hf - ps - k.E
    R:c("A", c.ct, "m", "Fondo del canal de entrada"); R:c("B", zB, "m", "Fondo al inicio de la canoa", "A + E − he − (y + hv)", "# + # − # − (# + #)", c.ct, k.E, pe, y, hv); R:c("C", zC, "m", "Fondo al final de la canoa", "B − hf", "# − #", zB, hf); R:c("D", zD, "m", "Fondo del canal de salida", "A − Σh", "# − #", c.ct, pe + hf + ps)
    local fil = { { "A", N(c.ct, 7), N(c.ct + k.y, 7), N(c.ct + k.E, 7) }, { "B", N(zB, 7), N(zB + y, 7), N(zB + y + hv, 7) }, { "C", N(zC, 7), N(zC + y, 7), N(zC + y + hv, 7) }, { "D", N(zD, 7), N(zD + k.y, 7), N(zD + k.E, 7) } }
    R:tabla({ "Punto", "fondo", "agua", "energía" }, fil); R:mtabla({ "Punto", "fondo", "agua", "energía" }, fil)
    R:cap("Peso por metro")
    local wa, wc = U.gw() * b * y, 24 * ((b + 2 * c.e) * c.e + 2 * c.e * (y + c.bl)); R:c("wa", wa, "kN/m", "Agua", "γ b y", "# · # · #", U.gw(), b, y); R:c("wc", wc, "kN/m", "Concreto, a 24 kN/m³", "24 [(b + 2e) e + 2 e h]", "24 · [(# + 2 · #) · # + 2 · # · #]", b, c.e, c.e, c.e, y + c.bl)
    R:revisar(F <= 0.8, "Flujo subcrítico estable: F = " .. N(F, 3) .. " ≤ 0.8"); R:revisar(v >= k.v, "La canoa acelera el agua (v ≥ v del canal)"); R:revisar(v <= 3, "Velocidad ≤ 3 m/s"); R:revisar(c.bl >= 0.15, "Bordo libre de al menos 0.15 m"); R:revisar(b / y >= 1 and b / y <= 3 or nil, "Relación b/y = " .. N(b / y, 3) .. " (usual de 1 a 3)")
    R.titular = "Canoa de " .. N(b, 3) .. " × " .. N(y + c.bl, 3) .. " m, tirante " .. N(y, 4) .. " m"
    local e, h = c.e, y + c.bl
    R:grafico{ nom = "Sección de la canoa", plano = true, der = 70, dib = { { "conc", { -e, -e, b + e, -e, b + e, h, b, h, b, 0, 0, 0, 0, h, -e, h } }, { "agua", { 0, 0, b, 0, b, y, 0, y } }, { "lin", "azul", { 0, y, b, y } }, { "cv", b + 2 * e, 0, y, "y " .. N(y, 4) }, { "cv", b + 2 * e, y, h, "BL " .. N(c.bl, 3) }, { "ch", 0, b, -1.6 * e, "b " .. N(b, 4) } } }
    local x0, x1, x2, x3 = -Lt - 0.15 * c.l, 0, c.l, c.l + Lt; local xf = x3 + 0.15 * c.l; local z = min(zB, zC, zD, c.ct)
    R:grafico{ nom = "Perfil", dib = { { "agua", { x0, c.ct, -Lt, c.ct, 0, zB, x2, zC, x3, zD, xf, zD, xf, zD + k.y, x3, zD + k.y, x2, zC + y, 0, zB + y, -Lt, c.ct + k.y, x0, c.ct + k.y } }, { "terr", { x0, c.ct, -Lt, c.ct, 0, zB, 0, z - 0.3, x0, z - 0.3 } }, { "terr", { x2, zC, x3, zD, xf, zD, xf, z - 0.3, x2, z - 0.3 } }, { "conc", { 0, zB, x2, zC, x2, zC - e, 0, zB - e } }, { "lin", "azul", { x0, c.ct + k.y, -Lt, c.ct + k.y, 0, zB + y, x2, zC + y, x3, zD + k.y, xf, zD + k.y } }, { "lin", "verde", { x0, EA, -Lt, EA, 0, EA - pe, x2, EA - pe - hf, x3, zD + k.E, xf, zD + k.E }, true, nom = "Energía" }, { "ch", 0, c.l, z - 0.3, "L " .. N(c.l) } } }
  end }
return L
