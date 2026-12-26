-- mod/rc1.lua - Círculo de Mohr: esfuerzos principales, plano a θ, polo y seguridad del estado.
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local sin, cos, atan2, sqrt, RAD, max, min, abs = math.sin, math.cos, math.atan2, math.sqrt, M.RAD, math.max, math.min, math.abs
local K = {}
-- círculos en el plano σ-τ con envolventes: C = { {c, r, color, nom} }, E = { {c, phi, color, nom} }
function K.dibujar(g, C, E, marcas, ex, medio)
  local k, xm, r = U.val("pres", 1), 0, 0
  local x0 = 0
  for _, c in ipairs(C) do xm = max(xm, c[1] + c[2]); r = max(r, c[2]); x0 = min(x0, c[1] - c[2]) end
  local s = {}
  for _, c in ipairs(C) do
    local x, y = {}, {}
    for i = 0, 48 do local a = math.pi * i / (medio and 48 or 24); x[i + 1], y[i + 1] = (c[1] + c[2] * cos(a)) * k, c[2] * sin(a) * k end
    s[#s + 1] = { x = x, y = y, c = c[3], nom = c[4], raya = c[5] }
  end
  for _, e in ipairs(E) do
    local t = math.tan(e[2] * RAD)
    s[#s + 1] = { x = { min(0, x0) * k, 1.1 * xm * k }, y = { (e[1] + min(0, x0) * t) * k, (e[1] + 1.1 * xm * t) * k }, c = e[3], nom = e[4], fuera = true, raya = e[5] }
  end
  local m = {}
  for i, q in ipairs(marcas or {}) do m[i] = { q[1] * k, q[2] * k, q[3], q[4] } end
  g:xy({ s = s, marcas = m, igual = true, x0 = 1.05 * x0 * k, x1 = 1.1 * xm * k, y0 = medio and 0 or -1.1 * r * k, y1 = (medio and 1.3 or 1.1) * r * k,
    ex = (ex or "σ") .. " (" .. U.et("pres") .. ")", ey = "τ (" .. U.et("pres") .. ")", nx = "σ", ny = "τ" })
end
return {
  K = K,
  cod = "RC1", nom = "Círculo de Mohr", que = "Principales, plano θ, polo, FS",
  datos = {
    { "sx", "σx", "pres", 50, desc = "Normal en el plano vertical; compresión +" }, { "sy", "σy", "pres", 150, desc = "Normal en el plano horizontal; compresión +" },
    { "t", "τxy", "pres", 40, desc = "Signo de Das: + si en el plano vertical gira en sentido antihorario" },
    { "th", "θ del plano", "ang", 30, desc = "Desde el plano horizontal, antihorario +" },
    { "u", "Presión de poros u", "pres", 20 },
    { "c", "c'", "pres", 10, min = 0 }, { "f", "φ'", "ang", 30, min = 0, max = 60 },
  },
  modelo = function(g, d)
    g:mundo(-2, 2, -2, 2)
    g:rect(-0.8, -0.8, 0.8, 0.8, G.SUELO[1], G.NEGRO); g:letra(7)
    local s = d.sy >= 0 and 1 or -1
    g:flecha(0, 1.4 + 0.4 * s, 0, 1.4 - 0.4 * s); g:flecha(0, -1.4 - 0.4 * s, 0, -1.4 + 0.4 * s); g:txt("σy", 0.1, 1.6)
    s = d.sx >= 0 and 1 or -1
    g:flecha(1.4 + 0.4 * s, 0, 1.4 - 0.4 * s, 0); g:flecha(-1.4 - 0.4 * s, 0, -1.4 + 0.4 * s, 0); g:txt("σx", 1.5, 0.3)
    s = d.t >= 0 and 1 or -1
    g:flecha(0.95, -0.6 * s, 0.95, 0.6 * s, G.AZUL); g:flecha(-0.95, 0.6 * s, -0.95, -0.6 * s, G.AZUL)
    g:flecha(-0.6 * s, 0.95, 0.6 * s, 0.95, G.AZUL); g:flecha(0.6 * s, -0.95, -0.6 * s, -0.95, G.AZUL)
    local a = d.th * RAD
    local l = 0.8 / max(abs(cos(a)), abs(sin(a)))
    g:linea({ -l * cos(a), -l * sin(a), l * cos(a), l * sin(a) }, G.ROJO, true)
  end,
  calc = function(d, r)
    local P = function(v) return U.n("pres", v) end
    local c, h = (d.sx + d.sy) / 2, (d.sy - d.sx) / 2
    local R = sqrt(h * h + d.t * d.t)
    local s1, s3 = c + R, c - R
    r:tit("Centro y radio")
    r:ec("s", "(σx + σy)/2", "(" .. P(d.sx) .. " + " .. P(d.sy) .. ")/2", c, "pres")
    r:ec("R", "√(((σy - σx)/2)² + τxy²)", "√(" .. P(h) .. "² + " .. P(d.t) .. "²)", R, "pres")
    r:ec("σ1", "s + R", nil, s1, "pres"); r:ec("σ3", "s - R", nil, s3, "pres"); r:ec("τmáx", "R", nil, R, "pres")
    local tp = R > 0 and atan2(d.t, h) / 2 / RAD or 0
    r:ec("θp", "½·atan(2τxy/(σy - σx))", nil, tp, "ang")
    local a = d.th * RAD
    local sn, tn = c + h * cos(2 * a) + d.t * sin(2 * a), h * sin(2 * a) - d.t * cos(2 * a)
    r:tit("Plano a θ = " .. U.num(d.th) .. "°")
    r:ec("σn", "s + (σy - σx)/2·cos 2θ + τxy·sen 2θ", P(c) .. " + " .. P(h) .. "·" .. U.num(cos(2 * a)) .. " + " .. P(d.t) .. "·" .. U.num(sin(2 * a)), sn, "pres")
    r:ec("τn", "(σy - σx)/2·sen 2θ - τxy·cos 2θ", P(h) .. "·" .. U.num(sin(2 * a)) .. " - " .. P(d.t) .. "·" .. U.num(cos(2 * a)), tn, "pres")
    r:tit("Polo")
    r:txt("Por el punto del plano horizontal (σy, -τxy) se traza una horizontal; corta el círculo en el polo.")
    r:ec("Polo", "(σx, -τxy)", "(" .. P(d.sx) .. ", " .. P(-d.t) .. ") " .. U.et("pres"))
    r:tit("Esfuerzos efectivos y resistencia")
    r:ec("σ'1", "σ1 - u", nil, s1 - d.u, "pres"); r:ec("σ'3", "σ3 - u", nil, s3 - d.u, "pres")
    local tf = d.f * RAD
    local FS, sp = nil, c - d.u
    if R > 0 then
      local q = (d.c + sp * math.tan(tf)) / R
      FS = q > 0 and q * q - math.tan(tf) ^ 2 > 0 and sqrt(q * q - math.tan(tf) ^ 2) or 0
      r:ec("FS", "√(((c' + s'·tan φ')/R)² - tan²φ')", "s' = " .. P(sp), FS)
      r:txt("FS reduce c' y tan φ' por igual hasta que la envolvente toca el círculo.")
    end
    local tr = d.c + (sn - d.u) * math.tan(tf)
    r:ec("τf en el plano", "c' + (σn - u)·tan φ'", nil, tr, "pres")
    r:sec("Principales")
    r:dato("σ1", s1, "pres"); r:dato("σ3", s3, "pres"); r:dato("τmáx", R, "pres"); r:dato("θp", tp, "ang", "plano de σ1, desde el horizontal")
    r:sec("Plano a " .. U.num(d.th) .. "°"); r:dato("σn", sn, "pres"); r:dato("τn", tn, "pres"); r:dato("σ'n", sn - d.u, "pres"); r:dato("τf", tr, "pres", "resistencia en el plano")
    r:sec("Efectivos"); r:dato("σ'1", s1 - d.u, "pres"); r:dato("σ'3", s3 - d.u, "pres")
    if FS then r:dato("FS", FS, nil, "Mohr-Coulomb"); r:cumple("el círculo efectivo queda bajo la envolvente (FS = " .. U.num(FS, 3) .. ")", FS >= 1) end
    r:sec("Polo"); r:dato("σ", d.sx, "pres"); r:dato("τ", -d.t, "pres")
    r:titular("σ1 = " .. U.t("pres", s1))
    r.v = { c = c, R = R, sn = sn, tn = tn, s1 = s1, s3 = s3 }
  end,
  vistas = {
    { "Círculo de esfuerzos totales", function(g, d, v)
      K.dibujar(g, { { v.c, v.R, G.AZUL } }, {}, { { v.sn, v.tn, "θ" }, { d.sx, -d.t, "Polo", G.VERDE }, { d.sy, -d.t, "σy", G.GRIS }, { d.sx, d.t, "σx", G.GRIS } })
    end },
    { "Totales, efectivos y envolvente", function(g, d, v)
      K.dibujar(g, { { v.c, v.R, G.AZUL, "total" }, { v.c - d.u, v.R, G.VERDE, "efectivo" } }, { { d.c, d.f, G.ROJO, "envolvente" } }, {}, "σ, σ'", true)
    end },
  },
}
