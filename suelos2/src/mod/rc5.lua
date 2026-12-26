-- mod/rc5.lua - Estado crítico: Cam-clay modificado en triaxial CD y CU.
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local log, exp, sqrt, max, sin, asin, RAD = math.log, math.exp, math.sqrt, math.max, math.sin, math.asin, M.RAD
return {
  cod = "RC5", nom = "Estado crítico (Cam-clay)", que = "Fluencia, falla, Δu, cu, e-ln p'",
  datos = {
    { "t", "Ensayo", { "CD (drenado)", "CU (no drenado)" }, 2 },
    { "mf", "Pendiente M", { "De φ'cr", "Dada" }, 1 },
    { "f", "φ'cr", "ang", 25, pos = true, max = 50, si = function(d) return d.mf == 1 end }, { "M", "M", nil, 1, pos = true, max = 2.5, si = function(d) return d.mf == 2 end },
    { "lk", "λ y κ", { "Dados", "Del ensayo isotrópico" }, 1 },
    { "l", "λ", nil, 0.16, pos = true, si = function(d) return d.lk == 1 end }, { "k", "κ", nil, 0.03, pos = true, si = function(d) return d.lk == 1 end },
    { "i", "Consolidación isotrópica", min = 3, max = 20, si = function(d) return d.lk == 2 end, tabla = { { "p", "p'", "pres", 100, pos = true }, { "e", "e", nil, 1, pos = true } },
      filas = { { 50, 1.12 }, { 100, 1.01 }, { 200, 0.9 }, { 400, 0.79 }, { 200, 0.81 }, { 100, 0.831 } } },
    { "pc", "p'c", "pres", 200, pos = true, desc = "Presión media de preconsolidación" }, { "p0", "p'0", "pres", 200, pos = true, desc = "Presión media efectiva inicial" },
    { "e0", "e0", nil, 0.9, pos = true }, { "nu", "Poisson", nil, 0.3, min = 0, max = 0.45 },
  },
  calc = function(d, r)
    local P = function(v) return U.n("pres", v) end
    local Mc = d.M
    r:tit("Parámetros")
    if d.mf == 1 then Mc = 6 * sin(d.f * RAD) / (3 - sin(d.f * RAD)); r:ec("M", "6 sen φ'/(3 - sen φ')", "φ' = " .. U.num(d.f) .. "°", Mc)
    else r:ec("φ'cr", "asen(3M/(6 + M))", nil, asin(3 * Mc / (6 + Mc)) / RAD, "ang") end
    M.exige(Mc < 3, "M debe ser menor que 3.")
    local l, k = d.l, d.k
    if d.lk == 2 then
      local n = 1
      for i = 2, #d.i do if d.i[i].p > d.i[n].p then n = i end end
      M.exige(n >= 2 and n < #d.i, "El ensayo necesita carga y descarga.")
      local a, b, x, y = {}, {}, {}, {}
      for i, q in ipairs(d.i) do if i <= n then a[#a + 1], b[#b + 1] = log(q.p), q.e end; if i >= n then x[#x + 1], y[#y + 1] = log(q.p), q.e end end
      local _, m1 = M.recta(a, b); local _, m2 = M.recta(x, y)
      M.exige(m1 and m2, "Las presiones del ensayo isotrópico deben ser distintas.")
      l, k = -m1, -m2
      r:ec("λ", "-Δe/Δln p' en carga", nil, l); r:ec("κ", "-Δe/Δln p' en descarga", nil, k)
    end
    M.exige(l > k and k > 0, "λ debe ser mayor que κ, y κ mayor que 0.")
    M.exige(d.pc >= d.p0, "p'c debe ser al menos p'0.")
    local p0, pc, R0 = d.p0, d.pc, d.pc / d.p0
    r:ec("R0", "p'c/p'0", P(pc) .. "/" .. P(p0), R0, nil)
    local eG = d.e0 + (l - k) * log(pc / 2) + k * log(p0)
    r:ec("eΓ", "e0 + (λ - κ) ln(p'c/2) + κ ln p'0", "p' en " .. (U.i == 1 and "kPa" or "kPa (1 kPa de referencia)"), eG)
    local v = { M = Mc, l = l, k = k, eG = eG }
    local Q, D, E, Pp = { 0 }, { 0 }, { 0 }, { p0 }        -- q, ε1, (εv o Δu), p'
    local function Kb(p) return (1 + d.e0) * p / k end
    local gk = 3 * (1 - 2 * d.nu) / (2 * (1 + d.nu))        -- G/K
    local pf, qf, py, qy, ef
    if d.t == 1 then
      -- fluencia: recta q = 3(p' - p'0) con la elipse
      local A, B, C = Mc * Mc + 9, -(18 * p0 + Mc * Mc * pc), 9 * p0 * p0
      py = (-B + sqrt(max(0, B * B - 4 * A * C))) / (2 * A); qy = 3 * (py - p0)
      pf = 3 * p0 / (3 - Mc); qf = Mc * pf; ef = eG - l * log(pf)
      r:tit("Ensayo drenado: trayectoria con pendiente 3")
      r:ec("p'y", "raíz de (M² + 9)p'² - (18p'0 + M²p'c)p' + 9p'0² = 0", nil, py, "pres"); r:ec("qy", "3(p'y - p'0)", nil, qy, "pres")
      r:ec("p'f", "3p'0/(3 - M)", "3·" .. P(p0) .. "/(3 - " .. U.num(Mc) .. ")", pf, "pres"); r:ec("qf", "M·p'f", nil, qf, "pres"); r:ec("ef", "eΓ - λ ln p'f", nil, ef)
      local ev, es = 0, 0
      -- elástico
      local pm = (p0 + py) / 2
      ev = (py - p0) / Kb(pm); es = qy / (3 * gk * Kb(pm))
      if qy > 1e-9 then Q[2], D[2], E[2], Pp[2] = qy, es + ev / 3, ev, py end
      local n = 160
      local p, pca = py, pc
      for i = 1, n do
        local pn = py + (pf - py) * (1 - (1 - i / n) ^ 1.7) * 0.999
        local pmed = (p + pn) / 2
        local q = 3 * (pmed - p0)
        local pcn = pn + (3 * (pn - p0)) ^ 2 / (Mc * Mc * pn)
        local dvp = (l - k) / (1 + d.e0) * log(pcn / pca)
        local eta = q / pmed
        local dv = dvp + (pn - p) / Kb(pmed)
        local dsp = dvp * 2 * eta / (Mc * Mc - eta * eta) + 3 * (pn - p) / (3 * gk * Kb(pmed))
        ev, es = ev + dv, es + dsp
        p, pca = pn, pcn
        Q[#Q + 1], D[#D + 1], E[#E + 1], Pp[#Pp + 1] = 3 * (pn - p0), es + ev / 3, ev, pn
      end
      v.pcf = 2 * pf
      r:sec("Fluencia"); r:dato("p'y", py, "pres"); r:dato("qy", qy, "pres")
      r:sec("Falla (estado crítico)"); r:dato("p'f", pf, "pres"); r:dato("qf", qf, "pres"); r:dato("σ'1", p0 + qf, "pres"); r:dato("ef", ef); r:dato("Δe", ef - d.e0, nil, ef < d.e0 and "se contrae" or "se dilata")
      r:dato("εv en falla", 100 * (d.e0 - ef) / (1 + d.e0), "pct", "contracción +")
    else
      py = p0; qy = Mc * p0 * sqrt(max(0, R0 - 1))
      pf = exp((eG - d.e0) / l); qf = Mc * pf; ef = d.e0
      local du = p0 + qf / 3 - pf
      r:tit("Ensayo no drenado: e constante")
      r:ec("qy", "M·p'0·√(R0 - 1)", nil, qy, "pres")
      r:ec("p'f", "exp((eΓ - e0)/λ)", nil, pf, "pres"); r:ec("qf", "M·p'f", U.num(Mc) .. "·" .. P(pf), qf, "pres")
      r:ec("cu", "qf/2", nil, qf / 2, "pres"); r:ec("Δuf", "p'0 + qf/3 - p'f", P(p0) .. " + " .. P(qf) .. "/3 - " .. P(pf), du, "pres")
      local es = qy / (3 * gk * Kb(p0))
      if qy > 1e-9 then Q[2], D[2], E[2], Pp[2] = qy, es, qy / 3, p0 end
      local n, p, qa = 160, py, qy
      local a = -k / (l - k)
      for i = 1, n do
        local pn = py + (pf - py) * (1 - (1 - i / n) ^ 1.7) * 0.999
        local pcn = pc * (pn / py) ^ a
        local q = Mc * sqrt(max(0, pn * pcn - pn * pn))
        local pm, qm = (p + pn) / 2, (q + qa) / 2
        local eta = qm / pm
        local dvp = -(pn - p) / Kb(pm)
        es = es + dvp * 2 * eta / (Mc * Mc - eta * eta) + (q - qa) / (3 * gk * Kb(pm))
        p, qa = pn, q
        Q[#Q + 1], D[#D + 1], E[#E + 1], Pp[#Pp + 1] = q, es, p0 + q / 3 - pn, pn
      end
      v.pcf = 2 * pf
      r:sec("Fluencia"); r:dato("qy", qy, "pres", "a p' constante"); r:dato("Δuy", qy / 3, "pres")
      r:sec("Falla (estado crítico)"); r:dato("p'f", pf, "pres"); r:dato("qf", qf, "pres"); r:dato("cu", qf / 2, "pres"); r:dato("Δuf", du, "pres"); r:dato("Af", du / qf); r:dato("cu/p'0", qf / 2 / p0)
    end
    r:sec("Parámetros"); r:dato("M", Mc); r:dato("φ'cr", asin(3 * Mc / (6 + Mc)) / RAD, "ang"); r:dato("λ", l); r:dato("κ", k); r:dato("eΓ", eG, nil, "e en p' = 1 kPa sobre la CSL"); r:dato("R0", R0, nil, R0 < 2 and "lado húmedo" or "lado seco")
    r:nota("Las deformaciones integran la ley de flujo asociada de Cam-clay modificado, con G = 3(1 - 2ν)K/(2(1 + ν)).")
    r:titular(d.t == 2 and "cu = " .. U.t("pres", qf / 2) or "qf = " .. U.t("pres", qf))
    v.Q, v.D, v.E, v.P, v.pf, v.qf, v.py, v.qy, v.ef, v.pc = Q, D, E, Pp, pf, qf, py, qy, ef, pc
    r.v = v
  end,
  vistas = {
    { "Plano p'-q", function(g, d, v)
      local k = U.val("pres", 1)
      local function eli(pc) local x, y = {}, {}; for i = 0, 40 do local p = pc * (1 - math.cos(math.pi * i / 40)) / 2; x[i + 1], y[i + 1] = p * k, v.M * sqrt(max(0, p * pc - p * p)) * k end; return x, y end
      local x1, y1 = eli(v.pc); local x2, y2 = eli(v.pcf)
      local xm, tp, tq = 1.05 * max(v.pc, v.pcf), {}, {}
      for i = 1, #v.P do tp[i], tq[i] = v.P[i] * k, v.Q[i] * k end
      local s = { { x = tp, y = tq, c = G.ROJO, nom = "efectiva" }, { x = { 0, xm * k }, y = { 0, v.M * xm * k }, c = G.MORADO, nom = "CSL" }, { x = x1, y = y1, c = G.AZUL, nom = "fluencia" }, { x = x2, y = y2, c = G.AZUL, raya = true } }
      if d.t == 2 then s[5] = { x = { d.p0 * k, (d.p0 + v.qf / 3) * k }, y = { 0, v.qf * k }, c = G.VERDE, nom = "total" } end
      g:xy({ s = s, marcas = { { v.pf * k, v.qf * k, "falla" } }, x0 = 0, y0 = 0, ex = "p' (" .. U.et("pres") .. ")", ey = "q", nx = "p'", ny = "q" })
    end },
    { "Plano e-ln p'", function(g, d, v)
      local k = U.val("pres", 1)
      local a, b = 0.3 * math.min(d.p0, v.pf), 1.6 * max(v.pc, v.pcf)
      local eN = v.eG + (v.l - v.k) * log(2)
      local s = { { x = { d.p0 * k, v.py * k, v.pf * k }, y = { d.e0, d.t == 2 and d.e0 or d.e0 - v.k * log(v.py / d.p0), v.ef }, c = G.ROJO, pts = true, nom = "ensayo" },
        { x = { a * k, b * k }, y = { eN - v.l * log(a), eN - v.l * log(b) }, c = G.AZUL, nom = "NCL" }, { x = { a * k, b * k }, y = { v.eG - v.l * log(a), v.eG - v.l * log(b) }, c = G.MORADO, nom = "CSL" },
        { x = { a * k, v.pc * k }, y = { d.e0 - v.k * log(a / d.p0), d.e0 - v.k * log(v.pc / d.p0) }, c = G.VERDE, nom = "κ" } }
      g:xy({ s = s, logx = true, ex = "p' (" .. U.et("pres") .. ")", ey = "e", nx = "p'", ny = "e" })
    end },
    { "q-ε1", function(g, d, v)
      local x, y = {}, {}
      for i = 1, #v.Q do x[i], y[i] = 100 * v.D[i], U.val("pres", v.Q[i]) end
      g:xy({ s = { { x = x, y = y } }, x0 = 0, y0 = 0, ex = "ε1 (%)", ey = "q (" .. U.et("pres") .. ")", nx = "ε1", ny = "q" })
    end },
    { "Δu o εv contra ε1", function(g, d, v)
      local x, y = {}, {}
      for i = 1, #v.Q do x[i], y[i] = 100 * v.D[i], d.t == 2 and U.val("pres", v.E[i]) or 100 * v.E[i] end
      g:xy({ s = { { x = x, y = y } }, x0 = 0, inv = d.t == 1, ex = "ε1 (%)", ey = d.t == 2 and "Δu (" .. U.et("pres") .. ")" or "εv (%)", nx = "ε1", ny = d.t == 2 and "Δu" or "εv" })
    end },
  },
}
