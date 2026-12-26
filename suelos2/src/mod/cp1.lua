-- mod/cp1.lua - Capacidad portante de zapatas.
local M = require("core.mate")
local P = require("core.portante")
local U = require("ui.unidades")
local G = require("ui.graf")
local min, max = math.min, math.max
local CORTO = { "Terzaghi", "General", "Meyerhof", "Hansen", "Vesic", "Skempton" }
return {
  cod = "CP1", nom = "Capacidad portante de zapatas", que = "Seis métodos, excentricidad, NF",
  datos = {
    { "met", "Método", P.MET, 2 },
    { "loc", "Falla", { "General", "Local" }, 1, si = function(d) return d.met == 1 end, desc = "Local: 2/3 de c y de tan φ" },
    { "fo", "Forma", { "Rectangular", "Cuadrada", "Circular", "Franja" }, 1 },
    { "B", "B o diámetro", "long", 1.5, pos = true }, { "L", "L", "long", 2, pos = true, si = function(d) return d.fo == 1 end },
    { "Df", "Desplante Df", "long", 1.2, min = 0 },
    { "c", "c'", "pres", 15, min = 0, desc = "cu si el análisis es no drenado (φ = 0, Skempton)" }, { "f", "φ'", "ang", 25, min = 0, max = 50, si = function(d) return d.met ~= 6 end },
    { "g", "γ", "peso", 17.5, pos = true }, { "gs", "γsat", "peso", 19.5, pos = true }, { "nf", "Nivel freático", "long", 10, min = 0, desc = "Profundidad del agua desde la superficie" },
    { "eb", "Excentricidad eB", "long", 0, min = 0 }, { "el", "Excentricidad eL", "long", 0, min = 0, si = function(d) return d.fo < 3 end },
    { "i", "Inclinación", "ang", 0, min = 0, max = 45, desc = "Ángulo de la carga con la vertical" },
    { "FS", "FS", nil, 3, min = 1 }, { "nb", "q admisible", { "Bruta qu/FS", "Neta (qu - q)/FS" }, 1 },
    { "V", "Carga aplicada", "fuerza", 0, min = 0, desc = "Para revisar; en franja, por metro. 0: no se revisa" },
  },
  modelo = function(g, d, v)
    local w = 2.6 * d.B
    local h = max(d.Df + 1.2 * d.B, 0.6 * w)
    g:mundo(-w / 2, w / 2, -h, 0, { 2, 2, 30, 2 })
    g:rect(-99 * w, -99 * h, 99 * w, 0, G.SUELO[1]); g:terreno(-99 * w, 99 * w, 0)
    local t, s = max(0.12 * d.B, 0.05), 0.12 * d.B
    g:rect(-s, -d.Df, s, 0.1 * d.B, G.CONC); g:rect(-d.B / 2, -d.Df, d.B / 2, -d.Df + t, G.CONC, G.NEGRO)
    if d.nf < h then g:agua(-99 * w, 0.48 * w, -d.nf) end
    local x, y = g:px(d.eb), g:py(0.1 * d.B)
    g:flechap(x - math.floor(22 * math.tan(d.i * M.RAD)), y - 22, x, y, G.NARANJA, 5)
    g:letra(7); g:txt("B = " .. U.t("long", d.B), 0, -d.Df, G.NEGRO, "c", 0, 3)
    if v then g:txt("qu = " .. U.t("pres", v.qu), 0, -d.Df, G.ROJO, "c", 0, 14); g:txt("q adm = " .. U.t("pres", v.qa), 0, -d.Df, G.VERDE, "c", 0, 25) end
  end,
  calc = function(d, r)
    local p, l, gw = function(v) return U.n("pres", v) end, function(v) return U.n("long", v) end, U.gw()
    if d.met == 6 then d.f = 0 end                       -- Skempton: arcilla no drenada
    local L = d.fo == 1 and d.L or d.B
    local fr = d.fo == 4
    local el = d.fo < 3 and d.el or 0
    local B1, L1 = d.B - 2 * d.eb, fr and 1e9 or L - 2 * el
    M.exige(B1 > 0 and L1 > 0, "La excentricidad saca la carga del área de contacto (e ≥ B/2).")
    M.exige(d.gs > gw, "γsat debe ser mayor que γw.")
    -- círculo con excentricidad: área efectiva como cuadrado equivalente
    local sec = max(0, d.Df - d.nf)
    local q = (d.Df - sec) * d.g + sec * (d.gs - gw)
    local gb = P.gamma(d.g, d.gs, gw, d.nf - d.Df, d.B)
    r:tit("Sobrecarga y peso unitario")
    r:ec("q", sec > 0 and "γ·Dw + γ'(Df - Dw)" or "γ·Df", sec > 0 and U.n("peso", d.g) .. "·" .. l(d.nf) .. " + " .. U.n("peso", d.gs - gw) .. "·" .. l(sec) or U.n("peso", d.g) .. "·" .. l(d.Df), q, "pres")
    local dw = d.nf - d.Df
    r:ec("γ bajo la base", dw <= 0 and "γ' = γsat - γw" or dw < d.B and "γ' + (d/B)(γ - γ')" or "γ (agua a más de B)", nil, gb, "peso")
    if d.eb > 0 or el > 0 then
      r:tit("Área efectiva (Meyerhof)")
      r:ec("B'", "B - 2eB", l(d.B) .. " - 2·" .. l(d.eb), B1, "long"); if not fr then r:ec("L'", "L - 2eL", l(L) .. " - 2·" .. l(el), L1, "long") end
    end
    local function cal(met) return P.qu({ met = met, B = B1, L = L1, B0 = d.B, Df = d.Df, c = d.c, f = d.f, q = q, g = gb, i = d.i, circ = d.fo == 3, franja = fr, loc = met == 1 and d.loc == 2 }) end
    local qu, k = cal(d.met)
    r:tit("Método: " .. P.MET[d.met])
    if d.met == 1 and d.loc == 2 then r:ec("c*", "2/3·c'", nil, k.c, "pres"); r:ec("φ*", "atan(2/3·tan φ')", nil, k.f, "ang") end
    r:tabla({ "Término", "N", "Forma", "Prof.", "Incl.", "Valor (" .. U.et("pres") .. ")" }, {
      { "c", U.num(k.nc), U.num(k.sc), U.num(k.dc), U.num(k.ic), p(k.tc) }, { "q", U.num(k.nq), U.num(k.sq), U.num(k.dq), U.num(k.iq), p(k.tq) }, { "γ", U.num(k.ng), U.num(k.sg), U.num(k.dg), U.num(k.ig), p(k.tg) } }, "m")
    r:ec("qu", "c·Nc·sc·dc·ic + q·Nq·sq·dq·iq + ½γB'·Nγ·sγ·dγ·iγ", p(k.tc) .. " + " .. p(k.tq) .. " + " .. p(k.tg), qu, "pres")
    if d.i > 0 and (d.met == 1 or d.met == 6) then r:txt("Este método no incluye la inclinación de la carga.") end
    local qa = d.nb == 1 and qu / d.FS or (qu - q) / d.FS
    r:ec("q adm", d.nb == 1 and "qu/FS" or "(qu - q)/FS", nil, qa, "pres")
    local A = fr and B1 or d.fo == 3 and (d.eb == 0 and math.pi * d.B ^ 2 / 4 or nil) or B1 * L1
    if d.fo == 3 and d.eb > 0 then                       -- segmento doble de Meyerhof
      local R, e = d.B / 2, d.eb
      A = 2 * (R * R * math.acos(e / R) - e * math.sqrt(R * R - e * e))
    end
    local Q, uq = qa * A, fr and "flin" or "fuerza"
    r:ec("Q adm", "q adm·A'", p(qa) .. "·" .. U.n("area", A), Q, uq)
    r:sec(P.MET[d.met]); r:dato("qu", qu, "pres"); r:dato("qu neta", qu - q, "pres"); r:dato("q adm", qa, "pres", d.nb == 1 and "bruta" or "neta"); r:dato("Q adm", Q, uq, fr and "por metro" or "sobre el área efectiva")
    r:dato("Nc, Nq, Nγ", U.num(k.nc) .. ", " .. U.num(k.nq) .. ", " .. U.num(k.ng))
    if d.V > 0 then
      local FS = d.nb == 1 and qu * A / d.V or (qu - q) * A / max(1e-9, d.V - q * A)
      if FS < 0 then FS = 1 / 0 end
      r:tit("Revisión"); r:ec("FS", d.nb == 1 and "qu·A'/V" or "(qu - q)A'/(V - q·A')", nil, FS); r:dato("FS con V", FS)
      r:cumple("FS = " .. U.num(FS, 3) .. " ≥ " .. U.num(d.FS), FS >= d.FS - 1e-9)
    end
    if d.eb > 0 then r:cumple("eB ≤ B/6 (toda la base en compresión)", d.eb <= d.B / 6 + 1e-9) end
    local T, C = {}, {}
    for m = 1, 6 do
      if m < 6 or d.f < 1e-6 then local x = cal(m); T[#T + 1] = { CORTO[m], p(x), p((d.nb == 1 and x or x - q) / d.FS) }; C[#C + 1] = { CORTO[m], x } end
    end
    r:sec("Comparación de métodos"); r:tabla({ "Método", "qu (" .. U.et("pres") .. ")", "q adm" }, T, "r")
    local bs, qs = {}, {}
    for i = 0, 24 do
      local b = d.B * (0.4 + 1.6 * i / 24)
      local b1 = b - 2 * d.eb
      if b1 > 0 then
        local ll = d.fo == 1 and L1 or fr and 1e9 or b1
        local x = P.qu({ met = d.met, B = b1, L = ll, B0 = b, Df = d.Df, c = d.c, f = d.f, q = q, g = P.gamma(d.g, d.gs, gw, dw, b), i = d.i, circ = d.fo == 3, franja = fr, loc = d.met == 1 and d.loc == 2 })
        bs[#bs + 1] = b; qs[#qs + 1] = (d.nb == 1 and x or x - q) / d.FS
      end
    end
    r:titular("qu = " .. U.t("pres", qu))
    r.v = { qu = qu, qa = qa, C = C, bs = bs, qs = qs }
  end,
  vistas = {
    { "Zapata", function(g, d, v) require("mod.cp1").modelo(g, d, v) end },
    { "Comparación de métodos", function(g, d, v)
      local m = 0
      for _, c in ipairs(v.C) do m = max(m, c[2]) end
      for i, c in ipairs(v.C) do
        local y = g.y + 8 + (i - 1) * 23
        local w = math.floor((g.w - 170) * c[2] / m)
        g:txtp(c[1], g.x + 6, y + 1); g:col(CORTO[d.met] == c[1] and G.AZUL or { 150, 180, 220 }); g.gc:fillRect(g.x + 72, y, w, 15)
        g:txtp(U.t("pres", c[2]), g.x + 76 + w, y + 1)
      end
    end },
    { "q adm contra B", function(g, d, v)
      local x, y = {}, {}
      for i = 1, #v.bs do x[i], y[i] = U.val("long", v.bs[i]), U.val("pres", v.qs[i]) end
      g:xy({ s = { { x = x, y = y } }, marcas = { { U.val("long", d.B), U.val("pres", v.qa), "B" } }, ex = "B (" .. U.et("long") .. ")", ey = "q adm (" .. U.et("pres") .. ")", nx = "B", ny = "q" })
    end },
  },
}
