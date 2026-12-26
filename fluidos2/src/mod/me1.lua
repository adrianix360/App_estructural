-- mod/me1.lua - Medidores: Venturi, tobera, orificio y tubo de Pitot.
local M = require("core.mate")
local F = require("core.fluido")
local U = require("ui.unidades")
local G = require("ui.graf")
local pit = function(d) return d.t == 4 end
local nopit = function(d) return d.t ~= 4 end
local CD = { 0.98, 0.96, 0.61 }
return {
  cod = "TU3", nom = "Venturi, tobera, orificio y Pitot", que = "Caudal desde el manómetro o la lectura para un Q",
  datos = { { "t", "Aparato", { "Venturi", "Tobera", "Orificio", "Pitot" }, 1 }, { "m", "Se busca", { "Caudal", "Lectura" }, 1 },
    { "D", "D del tubo", "diam", 0.3, pos = true }, { "d", "d garganta", "diam", 0.15, pos = true, si = nopit }, { "C", "Cd (0: típico)", nil, 0, min = 0, max = 1.1, desc = "Típicos: Venturi 0.98, tobera 0.96, orificio 0.61, Pitot 1" },
    { "e", "Lectura", { "Manómetro", "Δp" }, 1 }, { "h", "h manómetro", "diam", 0.2, pos = true, si = function(d) return d.m == 1 and d.e == 1 end },
    { "p", "Δp", "pres", 20, pos = true, si = function(d) return d.m == 1 and d.e == 2 end }, { "Sm", "S del manómetro", nil, 13.6, pos = true, si = function(d) return d.e == 1 end },
    { "Q", "Caudal", "caudal", 0.1, pos = true, si = function(d) return d.m == 2 end }, { "S", "S del fluido", nil, 1, pos = true, desc = "Densidad relativa del fluido que circula" }, { "k", "Vmedia/Vmáx", nil, 0.82, pos = true, max = 1, si = pit, desc = "Con el Pitot en el eje" } },
  modelo = function(g, d)
    g:mundo(0, 12, -5, 5)
    if d.t == 4 then g:rect(0, 0, 12, 4, { 190, 218, 255 }); g:linea({ 0, 0, 12, 0 }, G.NEGRO, true); g:linea({ 0, 4, 12, 4 }, G.NEGRO, true); g:linea({ 4, 2, 7, 2, 7, 5 }, G.NEGRO, true); g:flecha(1, 2, 3.6, 2, G.AZUL)
    else
      local a = d.t == 3 and { 0, 4, 12, 4, 12, 0, 0, 0 } or { 0, 4, 4, 4, 6, 3, 7, 3, 10, 4, 12, 4, 12, 0, 10, 0, 7, 1, 6, 1, 4, 0, 0, 0 }
      g:pol(a, { 190, 218, 255 }, G.NEGRO)
      if d.t == 3 then g:linea({ 6, 4, 6, 3 }, G.NEGRO, true); g:linea({ 6, 0, 6, 1 }, G.NEGRO, true) end
      g:linea({ 3, 0, 3, -3, 3.5, -4, 6, -4, 6.5, -3, 6.5, 1 }, G.NEGRO); g:linea({ 3, -3, 3.5, -4, 6, -4, 6.5, -2 }, G.ROJO, true); g:txt("h", 7, -2.5, G.ROJO); g:flecha(0.5, 2, 2.5, 2, G.AZUL); g:txt("d", 6.5, 2)
    end
    g:txt("D", 1.2, 3.2)
  end,
  calc = function(d, r)
    local A1 = math.pi * d.D ^ 2 / 4
    local gam = 9.81 * d.S
    local C = d.C > 0 and d.C or CD[d.t] or 1
    local Q, dh, V
    local k = d.e == 1 and (d.Sm / d.S - 1)
    M.exige(d.e == 2 or k ~= 0, "El líquido del manómetro debe tener otra densidad."); if k then k = math.abs(k) end
    if d.t == 4 then
      if d.m == 1 then
        dh = d.e == 1 and d.h * k or d.p / gam
        r:ec("Δh", d.e == 1 and "h·(Sm/S - 1)" or "Δp/γ", nil, dh, "long")
        V = C * math.sqrt(2 * F.g * dh); r:ec("Vmáx", "C·√(2g·Δh)", U.num(C) .. "·√(2g·" .. U.n("long", dh) .. ")", V, "vel")
        Q = d.k * V * A1; r:ec("Q", "(V/Vmáx)·Vmáx·A", nil, Q, "caudal")
      else Q = d.Q; V = Q / A1 / d.k; r:ec("Vmáx", "Q/(A·V/Vmáx)", nil, V, "vel"); dh = (V / C) ^ 2 / 2 / F.g; r:ec("Δh", "Vmáx²/(2g·C²)", nil, dh, "long") end
      r:sec("Resultado"); r:dato("Q", Q, "caudal"); r:dato("Vmáx", V, "vel"); r:dato("V media", V * d.k, "vel")
    else
      M.exige(d.d < d.D, "La garganta debe ser menor que el tubo.")
      local b, A2 = d.d / d.D, math.pi * d.d ^ 2 / 4
      local kq = C * A2 / math.sqrt(1 - b ^ 4)
      r:ec("β", "d/D", nil, b)
      r:txt("Bernoulli y continuidad entre el tubo y la garganta: Q = Cd·A2·√(2g·Δh)/√(1 - β⁴).")
      if d.m == 1 then
        dh = d.e == 1 and d.h * k or d.p / gam
        r:ec("Δh", d.e == 1 and "h·(Sm/S - 1)" or "Δp/γ", nil, dh, "long")
        Q = kq * math.sqrt(2 * F.g * dh); r:ec("Q", "Cd·A2·√(2g·Δh)/√(1 - β⁴)", U.num(C) .. "·" .. U.t("area", A2) .. "·√(2g·" .. U.t("long", dh) .. ")/√(1 - " .. U.num(b) .. "⁴)", Q, "caudal")
      else Q = d.Q; dh = (Q / kq) ^ 2 / 2 / F.g; r:ec("Δh", "[Q·√(1 - β⁴)/(Cd·A2)]²/2g", nil, dh, "long") end
      r:sec("Resultado"); r:dato("Q", Q, "caudal"); r:dato("V en el tubo", Q / A1, "vel"); r:dato("V en la garganta", Q / A2, "vel"); r:dato("Cd usado", C)
      if b < 0.2 or b > 0.75 then r:nota("β está fuera del rango usual (0.2 a 0.75): Cd puede cambiar.") end
    end
    r:dato("Δh", dh, "long", "del fluido"); r:dato("Δp", dh * gam, "pres")
    if d.e == 1 then r:dato("h manómetro", dh / k, "diam") end
    r:titular(d.m == 1 and "Q = " .. U.t("caudal", Q) or d.e == 1 and "h = " .. U.t("diam", dh / k) or "Δp = " .. U.t("pres", dh * gam)); r.v = { Q = Q, dh = dh, k = k }
  end,
  vistas = { { "Curva del medidor", function(g, d, v)
    local x, y, m = {}, {}, d.e == 1
    local function le(h) return m and U.val("diam", h / v.k) or U.val("pres", h * 9.81 * d.S) end
    for i = 0, 40 do local h = v.dh * 2 * (i / 40) ^ 2; x[i + 1] = le(h); y[i + 1] = U.val("caudal", v.Q * math.sqrt(h / v.dh)) end
    g:xy({ s = { { x = x, y = y } }, marcas = { { le(v.dh), U.val("caudal", v.Q), "Q" } }, ex = m and "h manómetro (" .. U.et("diam") .. ")" or "Δp (" .. U.et("pres") .. ")", ey = "Q (" .. U.et("caudal") .. ")", nx = m and "h" or "Δp", ny = "Q" })
  end } },
}
