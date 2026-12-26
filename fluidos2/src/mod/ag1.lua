-- mod/ag1.lua - Propiedades del agua y presión atmosférica.
local F = require("core.fluido")
local U = require("ui.unidades")
local G = require("ui.graf")
return {
  cod = "UT2", nom = "Propiedades del agua", que = "Densidad, viscosidad, vapor y atmósfera",
  datos = { { "T", "Temperatura", "temp", 20, min = 0, max = 100 }, { "alt", "Altitud", "long", 0, min = -400, max = 8000 } },
  modelo = function(g, d) g:mundo(0, 10, 0, 10); g:rect(4.5, 2, 5.5, 9, { 255, 255, 255 }, G.NEGRO); g:circ(5, 1.6, 1.1, G.NEGRO, G.ROJO); g:rect(4.7, 2, 5.3, 2.4 + 6 * d.T / 100, G.ROJO); g:txt(U.num(d.T) .. " °C", 6, 2.4 + 6 * d.T / 100) end,
  calc = function(d, r)
    local a, pa = F.agua(d.T), F.patm(d.alt)
    r:ec("ρ", "ajuste de Tilton y Taylor", nil, a.rho, "rho", 6); r:ec("μ", "2.414e-5·10^(247.8/(T + 133.15))", nil, a.mu, "visc"); r:ec("ν", "μ/ρ", nil, a.nu, "nu"); r:ec("γ", "ρ·g", nil, a.gam, "gam"); r:ec("pv", "fórmula de Buck", nil, a.pv, "pres"); r:ec("patm", "101.325·(1 - 2.25577e-5·altitud)^5.2559", nil, pa, "pres")
    r:sec("Agua a " .. U.num(d.T) .. " °C"); r:dato("Densidad", a.rho, "rho", nil, 5); r:dato("Peso específico", a.gam, "gam"); r:dato("Viscosidad μ", a.mu, "visc"); r:dato("Viscosidad ν", a.nu, "nu"); r:dato("Presión de vapor", a.pv, "pres", "absoluta"); r:sec("Atmósfera"); r:dato("patm", pa, "pres"); r:dato("patm/γ", pa / a.gam, "long"); r:dato("Hierve si pabs ≤", a.pv / a.gam, "long")
    r:titular("ν = " .. U.t("nu", a.nu)); r.v = a
  end,
  vistas = { { "Viscosidad cinemática", function(g, d, v) local x, y = {}, {}; for i = 0, 50 do x[i + 1] = 2 * i; y[i + 1] = U.val("nu", F.agua(2 * i).nu) end; g:xy({ s = { { x = x, y = y } }, y0 = 0, marcas = { { d.T, U.val("nu", v.nu), "" } }, ex = "T (°C)", ey = "ν (" .. U.et("nu") .. ")", nx = "T", ny = "ν" }) end }, { "Presión de vapor", function(g, d, v) local x, y = {}, {}; for i = 0, 50 do x[i + 1] = 2 * i; y[i + 1] = U.val("pres", F.agua(2 * i).pv) end; g:xy({ s = { { x = x, y = y } }, y0 = 0, marcas = { { d.T, U.val("pres", v.pv), "" } }, ex = "T (°C)", ey = "pv (" .. U.et("pres") .. ")", nx = "T", ny = "pv" }) end } },
}
