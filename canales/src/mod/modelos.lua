-- mod/modelos.lua - Semejanza de Froude entre modelo y prototipo.
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local V = require("ui.vistas")
local max = math.max
local X = {}
local MG = { { "L", "Longitud", "long", 1 }, { "h", "Tirante", "tir", 1 }, { "V", "Velocidad", "vel", 0.5 }, { "Q", "Caudal", "q", 2.5 }, { "t", "Tiempo", "tiem", 0.5 }, { "F", "Fuerza", "fuerza", 3 }, { "p", "Presión", "pres", 1 }, { "n", "n de Manning", nil, 1 / 6 }, { "P", "Potencia", "pot", 3.5 } }
X.la1 = {
  nom = "Semejanza de Froude", que = "Escalas entre modelo y prototipo",
  datos = { { "k", "Datos del", { "Prototipo", "Modelo" }, 1 }, { "e", "Escala Lp/Lm", nil, 25, min = 1, desc = "Prototipo entre modelo" }, { "L", "Longitud", "long", 50, min = 0 }, { "h", "Tirante", "tir", 2, pos = true }, { "V", "Velocidad", "vel", 4, min = 0 }, { "Q", "Caudal", "q", 80, min = 0 }, { "t", "Tiempo", "tiem", 600, min = 0 },
    { "F", "Fuerza", "fuerza", 500, min = 0 }, { "p", "Presión", "pres", 20, min = 0 }, { "n", "n de Manning", nil, 0.014, min = 0 }, { "P", "Potencia", "pot", 100, min = 0 }, { "nu", "Visc. ν", "visc", 1.004e-6, pos = true } },
  ej0 = "Vertedor a escala 1:25", ej = { { "Medido en un modelo 1:40", { k = 2, e = 40, L = 2, h = 0.05, V = 0.7, Q = 0.02, t = 60, F = 0.05, p = 0.5, n = 0.01, P = 0.002 } } },
  modelo = function(g, d)
    g:mundo(0, 10, 0, 7, { 2, 2, 2, 2 })
    local function pres(x, k) g:pol({ x, 0.5, x + 4 * k, 0.5, x + 1.6 * k, 4 * k + 0.5, x + 1 * k, 4 * k + 0.5 }, V.MURO); g:rect(x - 1.2 * k, 0.5, x + 0.6 * k, 3.6 * k + 0.5, V.AGUA, { 0, 90, 200 }); g:pol({ x, 0.5, x + 4 * k, 0.5, x + 1.6 * k, 4 * k + 0.5, x + 1 * k, 4 * k + 0.5 }, V.MURO) end
    pres(1.6, 1.05); pres(7.4, 0.42); g:terreno(0, 10, 0.5); g:letra(7); g:txt("prototipo", 3.2, 5.2, G.NEGRO, "c"); g:txt("modelo", 8, 2.8, G.NEGRO, "c"); g:txtp("1 : " .. U.num(d.e), g.x + g.w / 2, g.y + 4, G.ROJO, "c")
  end,
  calc = function(d, r)
    local T, e = {}, d.e
    r:tit("Semejanza de Froude"); r:txt("Fr igual en modelo y prototipo, misma g y mismo fluido: Vp/Vm = √λ"); r:ec("λ", "Lp/Lm", nil, e)
    r:txt("Escalas: V y t: λ^(1/2);  Q: λ^(5/2);  F: λ³;  p: λ;  n: λ^(1/6);  P: λ^(7/2)")
    local v = {}
    for i, m in ipairs(MG) do
      local x, f = d[m[1]], e ^ m[4]
      local p, q = d.k == 1 and x or x * f, d.k == 1 and x / f or x
      T[i] = { m[2] .. (m[3] and " (" .. U.et(m[3]) .. ")" or ""), U.n(m[3], p, 4), U.n(m[3], q, 4), U.num(f, 4) }; v[m[1]] = { p, q }
      r:sec(m[2]); r:dato(d.k == 1 and "En el modelo" or "En el prototipo", d.k == 1 and q or p, m[3])
    end
    r.res = {}; r:sec(d.k == 1 and "Prototipo a modelo" or "Modelo a prototipo"); r:tabla({ "Magnitud", "Prototipo", "Modelo", "Escala" }, T)
    local Rp, Rm, g = v.V[1] * v.h[1] / d.nu, v.V[2] * v.h[2] / d.nu, U.g()
    r:sec("Números adimensionales"); r:dato("Froude", d.V / math.sqrt(g * d.h), nil, "igual en los dos"); r:dato("Reynolds prototipo", Rp, nil, "V·h/ν"); r:dato("Reynolds modelo", Rm)
    r:cumple("Reynolds del modelo ≥ 2000: turbulento", Rm >= 2000); r:cumple("Tirante del modelo ≥ 2 cm: sin efecto de tensión superficial", v.h[2] >= 0.02)
    r:titular(d.k == 1 and "Qm = " .. U.t("q", v.Q[2], 4) or "Qp = " .. U.t("q", v.Q[1], 4)); r.v = { T = v }
  end,
  vistas = { { "Escala de caudal Q(λ)", function(g, d, v) local x, y = {}, {}; for i = 0, 30 do local e = max(1, d.e / 2) + (1.5 * d.e - max(1, d.e / 2)) * i / 30; x[i + 1] = e; y[i + 1] = U.val("q", d.k == 1 and d.Q / e ^ 2.5 or d.Q * e ^ 2.5); end
    g:xy({ s = { { x = x, y = y } }, y0 = 0, marcas = { { d.e, U.val("q", v.T.Q[d.k == 1 and 2 or 1]), "Q", G.ROJO } }, ex = "Escala λ", ey = "Q (" .. U.et("q") .. ")", nx = "λ", ny = "Q" }) end } },
}
return X
