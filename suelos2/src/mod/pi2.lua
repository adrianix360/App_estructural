-- mod/pi2.lua - Grupo de pilotes: eficiencia, falla en bloque y carga por pilote.
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local max, min, floor, sqrt, pi, abs = math.max, math.min, math.floor, math.sqrt, math.pi, math.abs
local EF = { "Converse-Labarre", "Feld", "Los Angeles", "Sin reducción (η = 1)" }
return {
  cod = "PI2", nom = "Grupo de pilotes", que = "Eficiencia, bloque, carga por pilote",
  datos = {
    { "m", "Pilotes en x", nil, 4, min = 1, max = 12 }, { "n", "Pilotes en y", nil, 3, min = 1, max = 12 }, { "s", "Separación", "long", 1.2, pos = true, desc = "Entre centros" },
    { "se", "Sección", { "Circular", "Cuadrada" }, 1 }, { "D", "Diámetro o lado", "long", 0.4, pos = true }, { "L", "Longitud", "long", 14, pos = true },
    { "Qp", "Qp de un pilote", "fuerza", 90, min = 0 }, { "Qs", "Qs de un pilote", "fuerza", 480, min = 0 },
    { "ef", "Eficiencia", EF, 1 },
    { "su", "Suelo", { "Arcilla (revisa bloque)", "Arena" }, 1 }, { "cm", "cu medio fuste", "pres", 45, min = 0, si = function(d) return d.su == 1 end }, { "cp", "cu en la punta", "pres", 60, min = 0, si = function(d) return d.su == 1 end },
    { "FS", "FS", nil, 3, min = 1 },
    { "V", "Carga V", "fuerza", 1500, min = 0, desc = "En el centro del cabezal; 0 si no se revisa" }, { "Mx", "Momento en x", "mom", 200, desc = "Carga más los pilotes de x positivo" }, { "My", "Momento en y", "mom", 0 },
  },
  modelo = function(g, d, v)
    local m, n = floor(d.m + 0.5), floor(d.n + 0.5)
    local bx, by = (m - 1) * d.s, (n - 1) * d.s
    local b = max(d.D, 0.15) * 1
    g:mundo(-bx / 2 - 1.6 * b, bx / 2 + 1.6 * b, -by / 2 - 1.6 * b, by / 2 + 1.6 * b, { 6, 6, 14, 14 })
    g:rect(-bx / 2 - 1.2 * b, -by / 2 - 1.2 * b, bx / 2 + 1.2 * b, by / 2 + 1.2 * b, { 236, 238, 244 }, G.NEGRO)
    for i = 1, m do for j = 1, n do
      local x, y = -bx / 2 + (i - 1) * d.s, -by / 2 + (j - 1) * d.s
      local c = G.CONC
      if v and v.Pi then local q = v.Pi[(j - 1) * m + i][3]; c = q < 0 and { 190, 218, 255 } or q > v.Qa * (1 + 1e-9) and { 244, 176, 176 } or { 188, 204, 160 } end
      if d.se == 1 then g:circ(x, y, d.D / 2, G.NEGRO, c) else g:rect(x - d.D / 2, y - d.D / 2, x + d.D / 2, y + d.D / 2, c, G.NEGRO) end
      if v and v.Pi and not g.chico and m <= 6 and n <= 6 then g:letra(7); g:txt(U.n("fuerza", v.Pi[(j - 1) * m + i][3], 3), x, y, G.NEGRO, "c", 0, -5) end
    end end
    g:letra(7); g:txtp(m .. " x " .. n .. ", s = " .. U.t("long", d.s), g.x + 4, g.y + 1, G.GRIS)
  end,
  calc = function(d, r)
    local m, n = floor(d.m + 0.5), floor(d.n + 0.5)
    local N, Q1, fz = m * n, d.Qp + d.Qs, function(v) return U.n("fuerza", v) end
    M.exige(Q1 > 0, "Escriba la capacidad de un pilote (Qp y Qs).")
    M.exige(N == 1 or d.s >= d.D, "La separación no puede ser menor que el diámetro.")
    local eta = 1
    r:tit("Eficiencia: " .. EF[d.ef])
    if d.ef == 1 then
      local t = math.atan(d.D / d.s) / M.RAD
      eta = 1 - t * ((n - 1) * m + (m - 1) * n) / (90 * m * n)
      r:ec("θ", "atan(D/s)", nil, t, "ang"); r:ec("η", "1 - θ[(n - 1)m + (m - 1)n]/(90mn)", "m = " .. m .. ", n = " .. n, eta)
    elseif d.ef == 2 then                                -- cada pilote pierde 1/16 por cada vecino, también en diagonal
      local ve = 0
      for i = 1, m do for j = 1, n do for a = -1, 1 do for b = -1, 1 do if (a ~= 0 or b ~= 0) and i + a >= 1 and i + a <= m and j + b >= 1 and j + b <= n then ve = ve + 1 end end end end end
      eta = 1 - ve / 16 / N
      r:ec("η", "1 - Σ vecinos/(16·N)", "1 - " .. ve .. "/(16·" .. N .. ")", eta)
    elseif d.ef == 3 then
      eta = 1 - d.D / (pi * d.s * m * n) * (m * (n - 1) + n * (m - 1) + sqrt(2) * (m - 1) * (n - 1))
      r:ec("η", "1 - D/(π·s·m·n)[m(n - 1) + n(m - 1) + √2(m - 1)(n - 1)]", nil, eta)
    end
    M.exige(eta > 0, "La eficiencia da 0 o menos: revise la separación.")
    local Qe = eta * N * Q1
    r:ec("Qg por pilotes", "η·N·(Qp + Qs)", U.num(eta) .. "·" .. N .. "·" .. fz(Q1), Qe, "fuerza")
    local Qg, Qb = Qe, nil
    if d.su == 1 and N > 1 then
      local Bx, By = (m - 1) * d.s + d.D, (n - 1) * d.s + d.D
      local B, L = min(Bx, By), max(Bx, By)
      local Nc = min(9, 5 * (1 + 0.2 * B / L) * (1 + 0.2 * min(2.5, d.L / B)))
      r:tit("Falla en bloque")
      r:ec("Bloque", U.n("long", Bx) .. " x " .. U.n("long", By) .. " x " .. U.t("long", d.L))
      r:ec("Nc", "5(1 + 0.2B/L)(1 + 0.2Lp/B) ≤ 9", nil, Nc)
      local a, b = 2 * (Bx + By) * d.L * d.cm, Bx * By * d.cp * Nc
      r:ec("Fuste", "2(Bg + Lg)·L·cu", nil, a, "fuerza"); r:ec("Punta", "Bg·Lg·cu·Nc", nil, b, "fuerza")
      Qb = a + b
      r:ec("Qg en bloque", "suma", nil, Qb, "fuerza")
      Qg = min(Qe, Qb)
    end
    local Qa = Qg / d.FS
    r:tit("Capacidad del grupo"); r:ec("Qg", Qb and "el menor de los dos" or "por pilotes", nil, Qg, "fuerza"); r:ec("Q adm", "Qg/FS", nil, Qa, "fuerza")
    r:sec("Grupo de " .. N .. " pilotes"); r:dato("Qg", Qg, "fuerza", Qb and (Qb < Qe and "manda el bloque" or "mandan los pilotes") or nil); r:dato("Q adm", Qa, "fuerza"); r:dato("η", eta, nil, EF[d.ef]); r:dato("Por pilotes", Qe, "fuerza"); if Qb then r:dato("En bloque", Qb, "fuerza") end
    r:dato("Q adm por pilote", Qa / N, "fuerza")
    local E = {}
    local th = math.atan(d.D / d.s) / M.RAD
    E[1] = { "Converse-Labarre", U.num(1 - th * ((n - 1) * m + (m - 1) * n) / (90 * m * n)) }
    E[2] = { "Los Angeles", U.num(1 - d.D / (pi * d.s * m * n) * (m * (n - 1) + n * (m - 1) + sqrt(2) * (m - 1) * (n - 1))) }
    local v = { Qg = Qg, Qa = Qa / N, eta = eta, Qe = Qe, Qb = Qb }
    if d.V > 0 or d.Mx ~= 0 or d.My ~= 0 then
      local sx, sy, P = 0, 0, {}
      for j = 1, n do for i = 1, m do local x, y = ((i - 1) - (m - 1) / 2) * d.s, ((j - 1) - (n - 1) / 2) * d.s; sx, sy = sx + x * x, sy + y * y; P[#P + 1] = { x, y } end end
      M.exige((d.Mx == 0 or sx > 0) and (d.My == 0 or sy > 0), "Un grupo de una sola fila no resiste momento en esa dirección.")
      local hi, lo, F = -1 / 0, 1 / 0, {}
      for i, q in ipairs(P) do
        q[3] = d.V / N + (sx > 0 and d.Mx * q[1] / sx or 0) + (sy > 0 and d.My * q[2] / sy or 0)
        hi, lo = max(hi, q[3]), min(lo, q[3]); F[i] = { i, U.n("long", q[1]), U.n("long", q[2]), fz(q[3]) }
      end
      r:tit("Carga por pilote (cabezal rígido)")
      r:ec("Qi", "V/N + Mx·x/Σx² + My·y/Σy²"); r:ec("Σx²", nil, nil, U.val("long", U.val("long", sx))); r:ec("Σy²", nil, nil, U.val("long", U.val("long", sy))); r:ec("Q máx", "pilote más cargado", nil, hi, "fuerza"); r:ec("Q mín", "pilote menos cargado", nil, lo, "fuerza")
      r:sec("Carga por pilote"); r:dato("Q máx", hi, "fuerza"); r:dato("Q mín", lo, "fuerza", lo < 0 and "tracción" or nil)
      r:tabla({ "N.º", "x (" .. U.et("long") .. ")", "y", "Q (" .. U.et("fuerza") .. ")" }, F)
      r:cumple("V = " .. U.t("fuerza", d.V) .. " ≤ Q adm del grupo", d.V <= Qa); r:cumple("Q máx = " .. U.t("fuerza", hi) .. " ≤ Q adm por pilote", hi <= Qa / N * (1 + 1e-9)); r:cumple("ningún pilote en tracción", lo >= 0)
      v.Pi = P
    end
    r:sec("Otras eficiencias"); r:tabla({ "Fórmula", "η" }, E, "r")
    r:titular("Qg = " .. U.t("fuerza", Qg))
    r.v = v
  end,
  vistas = {
    { "Planta y carga por pilote", function(g, d, v) require("mod.pi2").modelo(g, d, v) end },
    { "Qg contra la separación", function(g, d, v)
      local m, n, x, y, z = floor(d.m + 0.5), floor(d.n + 0.5), {}, {}, {}
      for i = 0, 30 do
        local s = d.D * (2 + 4 * i / 30)
        local t = math.atan(d.D / s) / M.RAD
        x[i + 1] = 2 + 4 * i / 30
        local e = d.ef == 1 and 1 - t * ((n - 1) * m + (m - 1) * n) / (90 * m * n) or d.ef == 3 and 1 - d.D / (pi * s * m * n) * (m * (n - 1) + n * (m - 1) + sqrt(2) * (m - 1) * (n - 1)) or v.eta
        y[i + 1] = U.val("fuerza", e * m * n * (d.Qp + d.Qs))
        local Bx, By = (m - 1) * s + d.D, (n - 1) * s + d.D
        local B, L = min(Bx, By), max(Bx, By)
        z[i + 1] = U.val("fuerza", 2 * (Bx + By) * d.L * d.cm + Bx * By * d.cp * min(9, 5 * (1 + 0.2 * B / L) * (1 + 0.2 * min(2.5, d.L / B))))
      end
      local s = { { x = x, y = y, nom = "pilotes" } }
      if d.su == 1 and m * n > 1 then s[2] = { x = x, y = z, nom = "bloque" } end
      g:xy({ s = s, marcas = { { d.s / d.D, U.val("fuerza", v.Qg), "Qg" } }, y0 = 0, ex = "s/D", ey = "Q (" .. U.et("fuerza") .. ")", nx = "s/D", ny = "Q" })
    end },
  },
}
