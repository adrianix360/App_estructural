-- mod/pi1.lua - Capacidad de carga de un pilote individual.
local M = require("core.mate")
local S = require("core.suelo")
local U = require("ui.unidades")
local G = require("ui.graf")
local sin, cos, tan, sqrt, max, min, pi, RAD = math.sin, math.cos, math.tan, math.sqrt, math.max, math.min, math.pi, M.RAD
local PA = 100
-- Nq* de Meyerhof (1976) para φ = 20..45°, α de Terzaghi, Peck y Mesri (1996), λ de Vijayvergiya y Focht (1972)
local NQ = { 12.4, 13.8, 15.5, 17.9, 21.4, 26, 29.5, 34, 39.7, 46.5, 56.7, 68.2, 81, 96, 115, 143, 168, 194, 231, 276, 346, 420, 525, 650, 780, 930 }
local AX = { 0.1, 0.2, 0.3, 0.4, 0.6, 0.8, 1, 1.2, 1.4, 1.6, 1.8, 2, 2.4, 2.8 }
local AY = { 1, 0.92, 0.82, 0.74, 0.62, 0.54, 0.48, 0.42, 0.4, 0.38, 0.36, 0.35, 0.34, 0.34 }
local LX = { 0, 5, 10, 15, 20, 25, 30, 35, 40, 50, 60, 70, 80, 90 }
local LY = { 0.5, 0.336, 0.245, 0.2, 0.173, 0.15, 0.136, 0.132, 0.127, 0.118, 0.113, 0.11, 0.11, 0.11 }
local function nq(f)
  if f < 20 then return nil end
  local i = min(25, math.floor(f) - 19)
  return NQ[i] * (NQ[i + 1] / NQ[i]) ^ (min(f, 45) - 19 - i)
end
return {
  cod = "PI1", nom = "Pilote individual", que = "Punta y fuste: α, β, λ, SPT",
  datos = {
    { "se", "Sección", { "Circular", "Cuadrada" }, 1 }, { "D", "Diámetro o lado", "long", 0.4, pos = true }, { "L", "Longitud", "long", 14, pos = true, desc = "Desde la superficie" },
    { "e", "Estratos", max = 10, tabla = { { "t", "Tipo", { "Arcilla", "Arena" }, 1, an = 56 }, { "h", "Espesor", "long", 3, pos = true }, { "g", "γ", "peso", 17, pos = true }, { "gs", "γsat", "peso", 19, pos = true },
      { "c", "cu", "pres", 40, min = 0, desc = "Resistencia no drenada", usa = function(f) return f.t == 1 end }, { "f", "φ'", "ang", 30, min = 0, max = 45, desc = "En arcilla, φ' remoldeada (método β)" }, { "n", "N60", nil, 10, min = 0, desc = "SPT; solo en los métodos con SPT" } },
      filas = { { 1, 5, 17, 18.5, 30, 22, 5 }, { 1, 6, 17.5, 19, 60, 24, 12 }, { 2, 8, 18.5, 20, 0, 35, 32 } } },
    { "nf", "Nivel freático", "long", 2, min = 0 },
    { "pa", "Punta en arena", { "Meyerhof Nq*", "Nq dado", "SPT (Meyerhof)" }, 1 }, { "nq", "Nq", nil, 60, pos = true, si = function(d) return d.pa == 2 end },
    { "fa", "Fuste en arcilla", { "α (Terzaghi y otros)", "α (API)", "β (Burland)", "λ" }, 1 },
    { "fs", "Fuste en arena", { "K·σ'v·tan δ", "SPT (Meyerhof)" }, 1 },
    { "K", "K / K0", nil, 1.2, pos = true, max = 3, si = function(d) return d.fs == 1 end, desc = "K = factor·(1 - sen φ'): hincado 1 a 1.8, perforado 1" }, { "dr", "δ/φ'", nil, 0.75, pos = true, max = 1, si = function(d) return d.fs == 1 end },
    { "zc", "Prof. crítica", { "15D", "Sin límite" }, 1, desc = "σ'v constante bajo esa profundidad, en arena" },
    { "FS", "FS", nil, 3, min = 1 },
    { "Q", "Carga aplicada", "fuerza", 0, min = 0, desc = "Para revisar; 0 si no" },
  },
  modelo = function(g, d, v)
    local H = max(S.alto(d.e), d.L * 1.1)
    local w = 0.75 * H
    g:mundo(0, w, -H, 0, { 3, 3, 24, 3 })
    g:estratos(d.e, -99, 99 + w, nil, H)
    local z = 0
    for i, e in ipairs(d.e) do g:letra(7); g:txtp((e.t == 1 and "cu " .. U.n("pres", e.c) or "φ' " .. U.num(e.f)), g.x + 3, g:py(-z - e.h / 2) - 5); z = z + e.h end
    if d.nf < H then g:agua(-99, 0.98 * w, -d.nf) end
    local x, r = 0.45 * w, max(d.D / 2, 0.012 * H)
    g:rect(x - r, -d.L, x + r, 0.02 * H, G.CONC, G.NEGRO)
    g:flechap(g:px(x), g:py(0) - 22, g:px(x), g:py(0) - 3, G.NARANJA, 5)
    if v then
      local m = 0
      for _, q in ipairs(v.T) do m = max(m, q.f) end
      if m > 0 then for _, q in ipairs(v.T) do g:rect(x + r, -q.z2, x + r + 0.32 * w * q.f / m, -q.z1, { 214, 184, 232 }, G.MORADO) end end
      g:txt("Qp " .. U.n("fuerza", v.Qp), x, -d.L, G.ROJO, "c", 0, 2); g:txt("Qs " .. U.n("fuerza", v.Qs), x + r, 0, G.MORADO, "i", 4, 2)
    end
  end,
  calc = function(d, r)
    local gw, p, l, fz = U.gw(), function(v) return U.n("pres", v) end, function(v) return U.n("long", v) end, function(v) return U.n("fuerza", v) end
    local Ap = d.se == 1 and pi * d.D ^ 2 / 4 or d.D ^ 2
    local pe = d.se == 1 and pi * d.D or 4 * d.D
    M.exige(d.L <= S.alto(d.e) + 1e-9, "El pilote pasa de los estratos dados: agregue suelo hasta la punta.")
    r:tit("Geometría"); r:ec("Ap", d.se == 1 and "πD²/4" or "D²", nil, Ap, "area"); r:ec("p", d.se == 1 and "πD" or "4D", nil, pe, "long")
    local function sv(z) local _, _, s = S.en(d.e, d.nf, gw, z); return s end
    local zc = d.zc == 1 and 15 * d.D or 1 / 0
    -- fuste por tramos: límites de estrato, agua y profundidad crítica
    local T, z, Qs = {}, 0, 0
    -- λ: promedios en toda la longitud de arcilla
    local lam, cm, sm
    if d.fa == 4 then
      local a, b, h, z0 = 0, 0, 0, 0
      for _, e in ipairs(d.e) do
        local z1 = min(d.L, z0 + e.h)
        if z1 > z0 and e.t == 1 then a = a + e.c * (z1 - z0); b = b + M.simpson(sv, z0, z1, 8); h = h + z1 - z0 end
        z0 = z0 + e.h
      end
      if h > 0 then
        cm, sm, lam = a / h, b / h, M.interp(LX, LY, d.L)
        r:tit("Método λ"); r:ec("cu medio", "ΣcuL/L", nil, cm, "pres"); r:ec("σ'v medio", "área del diagrama/L", nil, sm, "pres"); r:ec("λ", "para L = " .. U.t("long", d.L), nil, lam)
        r:ec("f", "λ(σ'v + 2cu)", U.num(lam) .. "(" .. p(sm) .. " + 2·" .. p(cm) .. ")", lam * (sm + 2 * cm), "pres")
      end
    end
    r:tit("Fuste")
    for i, e in ipairs(d.e) do
      local c = { z, min(d.L, z + e.h) }
      if c[2] > c[1] + 1e-9 then
        for _, q in ipairs({ d.nf, zc }) do if q > c[1] + 1e-6 and q < c[#c] - 1e-6 then for k = 2, #c do if q < c[k] - 1e-9 then if q > c[k - 1] + 1e-9 then table.insert(c, k, q) end; break end end end end
        for k = 1, #c - 1 do
          local a, b = c[k], c[k + 1]
          local s = (sv(a) + sv(b)) / 2
          local f, por, sus
          if e.t == 1 then
            if d.fa == 1 then local al = M.interp(AX, AY, e.c / PA); f, por, sus = al * e.c, "α = " .. U.num(al, 3), U.num(al, 3) .. "·" .. p(e.c)
            elseif d.fa == 2 then
              local ps = e.c / max(1e-6, s)
              local al = min(1, ps <= 1 and 0.5 * ps ^ -0.5 or 0.5 * ps ^ -0.25)
              if e.c <= 0 then al = 1 end
              f, por, sus = al * e.c, "α = " .. U.num(al, 3), U.num(al, 3) .. "·" .. p(e.c)
            elseif d.fa == 3 then local be = (1 - sin(e.f * RAD)) * tan(e.f * RAD); f, por, sus = be * s, "β = " .. U.num(be, 3), U.num(be, 3) .. "·" .. p(s)
            else f, por, sus = lam * (sm + 2 * cm), "λ = " .. U.num(lam, 3), "λ(σ'v + 2cu)" end
          elseif d.fs == 1 then
            local sm1 = a >= zc - 1e-9 and sv(zc) or s
            local k0, de = d.K * (1 - sin(e.f * RAD)), d.dr * e.f
            f, por, sus = k0 * sm1 * tan(de * RAD), "K = " .. U.num(k0, 3), U.num(k0, 3) .. "·" .. p(sm1) .. "·tan " .. U.num(de, 3) .. "°"
          else f, por, sus = 0.02 * PA * e.n, "N = " .. U.num(e.n, 3), "0.02·pa·" .. U.num(e.n, 3) end
          local q = f * pe * (b - a)
          Qs = Qs + q
          T[#T + 1] = { i = i, z1 = a, z2 = b, s = s, f = f, q = q, Q = Qs, por = por }
          r:ec("f, " .. l(a) .. " a " .. l(b) .. " " .. U.et("long"), sus, nil, f, "pres"); r:ec("ΔQs", "f·p·ΔL", p(f) .. "·" .. l(pe) .. "·" .. l(b - a), q, "fuerza")
        end
      end
      z = z + e.h
    end
    r:ec("Qs", "ΣΔQs", nil, Qs, "fuerza")
    -- punta
    local e, i = S.estrato(d.e, d.L - 1e-6)
    local _, sig = S.estrato(d.e, d.L + 1e-6)
    if sig ~= i and d.L < S.alto(d.e) - 1e-6 then e, i = d.e[sig], sig end       -- la punta apoya en el estrato de abajo
    local qp, s = nil, min(sv(d.L), d.zc == 1 and sv(min(d.L, zc)) or 1 / 0)
    r:tit("Punta en el estrato " .. i)
    if e.t == 1 then qp = 9 * e.c; r:ec("qp", "9·cu", "9·" .. p(e.c), qp, "pres")
    elseif d.pa == 1 then
      local N = M.exige(nq(e.f), "Nq* de Meyerhof necesita φ' de al menos 20° en la punta.")
      local s0 = sv(d.L)
      local ql = 0.5 * PA * N * tan(e.f * RAD)
      qp = min(s0 * N, ql)
      r:ec("Nq*", "Meyerhof, φ' = " .. U.num(e.f) .. "°", nil, N); r:ec("σ'v·Nq*", p(s0) .. "·" .. U.num(N), nil, s0 * N, "pres"); r:ec("Límite", "0.5·pa·Nq*·tan φ'", nil, ql, "pres"); r:ec("qp", "el menor", nil, qp, "pres")
    elseif d.pa == 2 then qp = s * d.nq; r:ec("qp", "σ'v·Nq" .. (d.L > zc and " (σ'v en 15D)" or ""), p(s) .. "·" .. U.num(d.nq), qp, "pres")
    else local lb = 0.4 * PA * e.n * d.L / d.D; qp = min(lb, 4 * PA * e.n); r:ec("qp", "0.4·pa·N·L/D ≤ 4·pa·N", "N = " .. U.num(e.n), qp, "pres") end
    local Qp = qp * Ap
    r:ec("Qp", "qp·Ap", p(qp) .. "·" .. U.n("area", Ap), Qp, "fuerza")
    local Qu = Qp + Qs
    r:tit("Capacidad"); r:ec("Qu", "Qp + Qs", fz(Qp) .. " + " .. fz(Qs), Qu, "fuerza"); r:ec("Q adm", "Qu/FS", nil, Qu / d.FS, "fuerza")
    r:sec("Capacidad"); r:dato("Qu", Qu, "fuerza"); r:dato("Q adm", Qu / d.FS, "fuerza", "FS = " .. U.num(d.FS)); r:dato("Punta Qp", Qp, "fuerza", U.num(100 * Qp / Qu, 3) .. "%"); r:dato("Fuste Qs", Qs, "fuerza", U.num(100 * Qs / Qu, 3) .. "%"); r:dato("qp", qp, "pres")
    local F = {}
    for k, q in ipairs(T) do F[k] = { q.i, l(q.z1) .. " a " .. l(q.z2), p(q.s), q.por, p(q.f), fz(q.q), fz(q.Q) } end
    r:sec("Fuste por tramos"); r:tabla({ "Estr.", "z (" .. U.et("long") .. ")", "σ'v", "Factor", "f (" .. U.et("pres") .. ")", "ΔQs (" .. U.et("fuerza") .. ")", "Qs" }, F)
    if d.Q > 0 then r:dato("FS con Q", Qu / d.Q); r:cumple("Q = " .. U.t("fuerza", d.Q) .. " ≤ Q adm", d.Q <= Qu / d.FS) end
    r:titular("Qu = " .. U.t("fuerza", Qu))
    r.v = { Qu = Qu, Qp = Qp, Qs = Qs, T = T, sv = sv }
  end,
  vistas = {
    { "Pilote: fricción unitaria y punta", function(g, d, v) require("mod.pi1").modelo(g, d, v) end },
    { "Qs acumulada", function(g, d, v)
      local x, y = { 0 }, { 0 }
      for _, q in ipairs(v.T) do x[#x + 1], y[#y + 1] = U.val("fuerza", q.Q), U.val("long", q.z2) end
      g:xy({ s = { { x = x, y = y, pts = true } }, inv = true, x0 = 0, y0 = 0, ex = "Qs (" .. U.et("fuerza") .. ")", ey = "z (" .. U.et("long") .. ")", nx = "Qs", ny = "z" })
    end },
    { "Carga en el pilote (en la falla)", function(g, d, v)
      local x, y = { U.val("fuerza", v.Qu) }, { 0 }
      for _, q in ipairs(v.T) do x[#x + 1], y[#y + 1] = U.val("fuerza", v.Qu - q.Q), U.val("long", q.z2) end
      g:xy({ s = { { x = x, y = y, pts = true } }, marcas = { { U.val("fuerza", v.Qp), U.val("long", d.L), "Qp" } }, inv = true, x0 = 0, y0 = 0, ex = "Q (" .. U.et("fuerza") .. ")", ey = "z (" .. U.et("long") .. ")", nx = "Q", ny = "z" })
    end },
    { "Esfuerzo efectivo σ'v", function(g, d, v)
      local x, y = {}, {}
      for i = 0, 40 do local z = d.L * i / 40; x[i + 1], y[i + 1] = U.val("pres", v.sv(z)), U.val("long", z) end
      g:xy({ s = { { x = x, y = y } }, inv = true, x0 = 0, y0 = 0, ex = "σ'v (" .. U.et("pres") .. ")", ey = "z (" .. U.et("long") .. ")", nx = "σ'v", ny = "z" })
    end },
  },
}
