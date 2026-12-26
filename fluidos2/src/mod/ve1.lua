-- mod/ve1.lua - Distribución de velocidades en un tubo.
local M = require("core.mate")
local F = require("core.fluido")
local U = require("ui.unidades")
local G = require("ui.graf")
local function u(v, d, y)                                   -- y desde la pared
  local R = d.D / 2
  if v.lam then return 2 * v.V * (1 - (1 - y / R) ^ 2) end
  return math.max(0, v.V + v.us * (2.5 * math.log(math.max(y, 1e-9) / R) + 3.75))
end
return {
  u = u, cod = "TU2", nom = "Distribución de velocidades", que = "Perfil laminar o logarítmico, V máxima, subcapa",
  datos = { { "Q", "Caudal", "caudal", 0.08, pos = true }, { "D", "Diámetro", "diam", 0.3, pos = true }, { "e", "Rugosidad ε", "rug", 0.00015, min = 0 }, { "T", "Agua a", "temp", 20, min = 0, max = 100 },
    { "nu", "ν (0: agua)", "nu", 0, min = 0, desc = "Viscosidad cinemática de otro fluido" }, { "rho", "Densidad (0: agua)", "rho", 0, min = 0 }, { "y", "Punto a y", "diam", 0.05, pos = true, desc = "Distancia desde la pared" } },
  modelo = function(g, d)
    g:mundo(0, 10, -1, 7); g:rect(0, 1, 10, 5, { 190, 218, 255 }); g:linea({ 0, 1, 10, 1 }, G.NEGRO, true); g:linea({ 0, 5, 10, 5 }, G.NEGRO, true)
    local p = {}; for i = -10, 10 do local s = i / 10; p[#p + 1] = 3 + 5 * (1 - math.abs(s) ^ 6 * 0.6 - 0.4 * s * s) ; p[#p + 1] = 3 + 2 * s end
    g:linea(p, G.ROJO); g:raya(3, 1, 3, 5); for i = -3, 3 do local s = i / 4; g:flecha(3, 3 + 2 * s, 3 + 5 * (1 - math.abs(s) ^ 6 * 0.6 - 0.4 * s * s), 3 + 2 * s, G.ROJO, 3) end
    g:txt("D", 1, 3); g:txt("u(y)", 8, 3, G.ROJO)
  end,
  calc = function(d, r)
    M.exige(d.y <= d.D / 2, "El punto debe quedar entre la pared y el eje.")
    local ag = F.agua(d.T)
    local nu, rho = d.nu > 0 and d.nu or ag.nu, d.rho > 0 and d.rho or ag.rho
    local V = 4 * d.Q / (math.pi * d.D ^ 2)
    local Re = V * d.D / nu
    local f = F.f(Re, d.e / d.D, 1)
    local us = V * math.sqrt(f / 8)
    local v = { V = V, us = us, lam = Re <= 2000 }
    r:ec("V", "4Q/(πD²)", nil, V, "vel"); r:ec("Re", "V·D/ν", nil, Re); r:ec("f", v.lam and "64/Re" or "Colebrook-White", nil, f)
    r:ec("V*", "V·√(f/8)", U.n("vel", V) .. "·√(" .. U.num(f) .. "/8)", us, "vel")
    r:ec("τ0", "ρ·V*²", nil, rho * us ^ 2 / 1000, "esf")
    local de = 11.6 * nu / us
    local um
    if v.lam then um = 2 * V; r:txt("Laminar: u = 2V·[1 - (r/R)²]."); r:ec("Vmáx", "2V", nil, um, "vel")
    else
      um = V + 3.75 * us
      r:txt("Turbulento: u = V + V*·[2.5·ln(y/R) + 3.75]."); r:ec("Vmáx", "V + 3.75·V*", nil, um, "vel")
      r:ec("δ'", "11.6·ν/V*", nil, de, "corto")
    end
    local uy = u(v, d, d.y)
    r:ec("u(y)", "en y = " .. U.t("diam", d.y), nil, uy, "vel")
    r:sec("Resultado"); r:dato("Vmáx", um, "vel", "en el eje"); r:dato("V media", V, "vel"); r:dato("Vmáx/V", um / V); r:dato("u en y", uy, "vel"); r:dato("Re", Re, nil, F.regimen(Re)); r:dato("f", f)
    r:dato("V*", us, "vel", "velocidad de corte"); r:dato("τ0", rho * us ^ 2 / 1000, "esf")
    if not v.lam then
      local q = d.e * us / nu
      r:dato("Subcapa δ'", de, "corto", q < 5 and "tubo hidráulicamente liso" or q > 70 and "tubo hidráulicamente rugoso" or "transición liso-rugoso")
      if Re < 4000 then r:nota("Re está en la transición: el perfil es aproximado.") end
    end
    r:titular("Vmáx = " .. U.t("vel", um)); v.um = um; v.uy = uy; r.v = v
  end,
  vistas = { { "Perfil de velocidades", function(g, d, v)
    local x, y = {}, {}
    for i = 0, 60 do local s = d.D * i / 60; local w = math.min(s, d.D - s); x[i + 1] = U.val("vel", i % 60 == 0 and 0 or u(v, d, math.max(w, d.D * 1e-4))); y[i + 1] = U.val("diam", s) end
    g:xy({ s = { { x = x, y = y, c = G.ROJO } }, marcas = { { U.val("vel", v.uy), U.val("diam", d.y), "u(y)" }, { U.val("vel", v.um), U.val("diam", d.D / 2), "Vmáx" } }, x0 = 0, ex = "u (" .. U.et("vel") .. ")", ey = "y (" .. U.et("diam") .. ")", nx = "u", ny = "y" })
  end } },
}
