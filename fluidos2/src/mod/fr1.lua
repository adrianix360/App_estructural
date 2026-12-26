-- mod/fr1.lua - Factor de fricción y diagrama de Moody.
local M = require("core.mate")
local F = require("core.fluido")
local U = require("ui.unidades")
local G = require("ui.graf")
local Mo = {}
function Mo.pinta(g, pts, tit)                              -- pts = { { Re, f, texto } }
  local s = {}
  local function curva(rr, c, nom)
    local x, y = {}, {}
    for i = 0, 26 do local re = 4000 * 10 ^ (i / 26 * 4.4); x[i + 1] = re; y[i + 1] = M.log10(F.turb(re, rr, 1)) end
    s[#s + 1] = { x = x, y = y, c = c, nom = nom }
  end
  for _, rr in ipairs({ 0.05, 0.02, 0.01, 0.004, 0.001, 0.0002, 0.00005 }) do curva(rr, G.GRIS) end
  curva(0, G.AZUL, "liso")
  s[#s + 1] = { x = { 600, 2000 }, y = { M.log10(64 / 600), M.log10(0.032) }, c = G.VERDE, nom = "64/Re" }
  local mk = {}
  for i, p in ipairs(pts) do mk[i] = { math.max(600, math.min(1e8, p[1])), M.log10(math.max(0.006, math.min(0.11, p[2]))), p[3], p[4] } end
  g:xy({ s = s, logx = true, x0 = 600, x1 = 1e8, y0 = M.log10(0.006), y1 = M.log10(0.12), marcas = mk, ex = tit or "Re", ey = "f", nx = "Re", ny = "f", lee = 8, ty = { 0.008, 0.01, 0.015, 0.02, 0.03, 0.04, 0.06, 0.1 } })
end
return {
  Mo = Mo, cod = "TU1", nom = "Factor de fricción", que = "Colebrook, Swamee-Jain, Haaland y Moody",
  datos = {
    { "m", "Datos", { "Caudal", "Velocidad", "Re directo" }, 1 },
    { "Q", "Caudal", "caudal", 0.05, pos = true, si = function(d) return d.m == 1 end },
    { "V", "Velocidad", "vel", 1.5, pos = true, si = function(d) return d.m == 2 end },
    { "Re", "Re", nil, 200000, pos = true, si = function(d) return d.m == 3 end },
    { "D", "Diámetro", "diam", 0.2, pos = true }, { "e", "Rugosidad ε", "rug", 0.000045, min = 0, desc = "PVC 0.0015 mm, acero 0.045, hierro fundido 0.26" },
    { "T", "Agua a", "temp", 20, min = 0, max = 100, si = function(d) return d.m < 3 end }, { "nu", "ν (0: agua)", "nu", 0, min = 0, desc = "Viscosidad cinemática de otro fluido", si = function(d) return d.m < 3 end },
    { "L", "Longitud", "long", 100, min = 0 },
  },
  modelo = function(g, d)
    g:mundo(0, 10, -2, 6); g:rect(0, 1, 10, 4, { 190, 218, 255 }); g:linea({ 0, 1, 10, 1 }, G.NEGRO, true); g:linea({ 0, 4, 10, 4 }, G.NEGRO, true)
    g:flecha(3, 2.5, 7, 2.5, G.AZUL); g:txt("V", 5, 2.5, G.AZUL, "c", 0, -12); g:txt("D", 0.4, 2.5); g:txt("ε", 5, 1, G.NEGRO, "c", 0, 2); g:txt("L", 5, 5, G.GRIS, "c")
  end,
  calc = function(d, r)
    M.exige(d.e / d.D <= 0.1, "ε/D es mayor que 0.1: fuera del rango de Colebrook.")
    local ag = F.agua(d.T)
    local nu = d.nu > 0 and d.nu or ag.nu
    local A = math.pi * d.D ^ 2 / 4
    local V = d.m == 1 and d.Q / A or d.m == 2 and d.V or d.Re * nu / d.D
    local Re = d.m == 3 and d.Re or V * d.D / nu
    local rr = d.e / d.D
    if d.m == 1 then r:ec("V", "4Q/(πD²)", "4·" .. U.t("caudal", d.Q) .. "/(π·(" .. U.t("diam", d.D) .. ")²)", V, "vel") end
    if d.m < 3 then r:ec("Re", "V·D/ν", U.t("vel", V) .. "·" .. U.t("diam", d.D) .. "/(" .. U.t("nu", nu) .. ")", Re) end
    r:ec("ε/D", U.t("rug", d.e) .. "/" .. U.t("diam", d.D), nil, rr)
    local f = F.f(Re, rr, 1)
    r:txt("Régimen " .. F.regimen(Re) .. (Re <= 2000 and ": Re ≤ 2000." or Re < 4000 and ": entre 2000 y 4000 se interpola; el valor es incierto." or ": Re ≥ 4000."))
    local T = {}
    if Re <= 2000 then r:ec("f", "64/Re", "64/" .. U.num(Re), f)
    else
      r:tit("Colebrook-White, por iteraciones")
      r:txt("1/√f = -2·log(ε/(3.7·D) + 2.51/(Re·√f)). Se parte de Swamee-Jain.")
      local R4 = math.max(Re, 4000)
      local x, it = 1 / math.sqrt(F.turb(R4, rr, 2)), {}
      for i = 1, 6 do local n = -2 * M.log10(rr / 3.7 + 2.51 * x / R4); it[i] = { i, U.num(1 / x ^ 2, 6), U.num(1 / n ^ 2, 6) }; if math.abs(n - x) < 1e-9 then break end; x = n end
      r:tabla({ "It.", "f", "f nuevo" }, it, "m")
      if Re < 4000 then r:ec("f", "interpolado entre 0.032 (Re 2000) y Colebrook (Re 4000)", nil, f) end
      for i, n in ipairs(F.FORM) do local v = F.f(Re, rr, i); T[i] = { n, U.num(v, 5), U.num(100 * (v / f - 1), 2) } end
    end
    r:sec("Resultado"); r:dato("f", f, nil, F.regimen(Re), 5); r:dato("Re", Re); r:dato("ε/D", rr); r:dato("V", V, "vel")
    if #T > 0 then r:tabla({ "Fórmula", "f", "Dif. (%)" }, T) end
    if d.L > 0 then
      local h = f * d.L / d.D * V * V / 2 / F.g
      r:ec("hf", "f·(L/D)·V²/(2g)", U.num(f) .. "·(" .. U.n("long", d.L) .. "/" .. U.n("long", d.D) .. ")·" .. U.n("vel", V) .. "²/2g", h, "long"); r:dato("hf", h, "long"); r:dato("S = hf/L", h / d.L)
      r:dato("Esfuerzo en la pared", f * V * V * ag.rho / 8000, "esf", d.nu > 0 and "con densidad de agua" or nil)
    end
    r:titular("f = " .. U.num(f, 5))
    r.v = { Re = Re, f = f, rr = rr }
  end,
  vistas = { { "Diagrama de Moody", function(g, d, v) Mo.pinta(g, { { v.Re, v.f, "f = " .. U.num(v.f) } }, "Re;  gris: ε/D = 0.05, 0.02, 0.01, 0.004, 0.001, 0.0002, 0.00005") end } },
}
