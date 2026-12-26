-- mod/or1.lua - Orificios, boquillas y vaciado de tanques.
local M = require("core.mate")
local F = require("core.fluido")
local U = require("ui.unidades")
local G = require("ui.graf")
local s1 = function(d) return d.m == 1 end
return {
  cod = "TU4", nom = "Orificio y vaciado", que = "Caudal, alcance del chorro y tiempo de vaciado",
  datos = { { "m", "Descarga", { "Al aire", "A otro tanque" }, 1 }, { "h1", "Carga inicial", "long", 3, pos = true, desc = "Sobre el eje del orificio, o diferencia entre tanques" }, { "h2", "Carga final", "long", 1, min = 0 },
    { "d", "d orificio", "diam", 0.05, pos = true }, { "C", "Cd", nil, 0.61, pos = true, max = 1, desc = "Pared delgada 0.61, boquilla corta 0.82" }, { "Cv", "Cv", nil, 0.98, pos = true, max = 1, si = s1 },
    { "A", "Área tanque", "area", 4, pos = true }, { "B", "Área 2.º tanque", "area", 3, pos = true, si = function(d) return d.m == 2 end }, { "Q", "Q que entra", "caudal", 0, min = 0, si = s1 }, { "y", "Altura al piso", "long", 1, min = 0, si = s1, desc = "Del orificio al piso, para el alcance" } },
  modelo = function(g, d)
    g:mundo(0, 12, -2, 7)
    g:rect(0, 1, 5, 6, { 190, 218, 255 }); g:linea({ 0, 7, 0, 0.5, 5, 0.5, 5, 1.6 }, G.NEGRO, true); g:linea({ 5, 2.2, 5, 7 }, G.NEGRO, true); g:agua(0, 5, 6); g:cota(4, 1.9, 4, 6, "h1")
    if d.m == 2 then g:rect(5.1, 1, 10, 3.5, { 190, 218, 255 }); g:linea({ 5, 0.5, 10, 0.5, 10, 7 }, G.NEGRO, true)
    else local p = {}; for i = 0, 10 do p[#p + 1] = 5 + i / 2; p[#p + 1] = 1.9 - 0.035 * i * i end; g:linea(p, G.AZUL, true); g:linea({ 5, -1.6, 12, -1.6 }) end
  end,
  calc = function(d, r)
    M.exige(d.h2 < d.h1, "La carga final debe ser menor que la inicial.")
    local a = math.pi * d.d ^ 2 / 4
    local k = d.C * a * math.sqrt(2 * F.g)
    local Q1 = k * math.sqrt(d.h1)
    r:ec("Q1", "Cd·a·√(2g·h1)", U.num(d.C) .. "·" .. U.t("area", a) .. "·√(2g·" .. U.n("long", d.h1) .. ")", Q1, "caudal")
    local t, T, H = nil, { 0 }, { d.h1 }
    if d.m == 2 then
      local Ae = d.A * d.B / (d.A + d.B)
      r:ec("Ae", "A1·A2/(A1 + A2)", nil, Ae, "area")
      t = 2 * Ae / k * (math.sqrt(d.h1) - math.sqrt(d.h2)); r:ec("t", "2·Ae·(√h1 - √h2)/(Cd·a·√2g)", nil, t, "tiempo")
      for i = 1, 40 do local h = (math.sqrt(d.h1) - i / 40 * (math.sqrt(d.h1) - math.sqrt(d.h2))) ^ 2; H[i + 1] = h; T[i + 1] = 2 * Ae / k * (math.sqrt(d.h1) - math.sqrt(h)) end
    else
      local he = (d.Q / k) ^ 2
      if d.Q > 0 then r:ec("h equilibrio", "[Q/(Cd·a·√2g)]²", nil, he, "long"); M.exige(d.h1 > he and d.h2 > he, "El nivel tiende a " .. U.t("long", he) .. " y no baja hasta la carga final pedida.") end
      local function tt(h) -- integral de A dh/(k√h - Q)
        local function f(x) return 2 * d.A / k * (x + (d.Q > 0 and d.Q / k * math.log(math.abs(k * x - d.Q)) or 0)) end
        return f(math.sqrt(d.h1)) - f(math.sqrt(h))
      end
      t = tt(d.h2)
      r:ec("t", d.Q > 0 and "∫ A·dh/(Cd·a·√(2g·h) - Q)" or "2A·(√h1 - √h2)/(Cd·a·√2g)", nil, t, "tiempo")
      for i = 1, 40 do local h = d.h1 + (d.h2 - d.h1) * i / 40; H[i + 1] = h; T[i + 1] = tt(h) end
    end
    r:sec("Resultado"); r:dato("Q al inicio", Q1, "caudal"); r:dato("Q al final", k * math.sqrt(d.h2), "caudal"); r:dato("Tiempo", t, "tiempo", U.num(t / 60) .. " min")
    if d.m == 1 then
      local V = d.Cv * math.sqrt(2 * F.g * d.h1); r:ec("V", "Cv·√(2g·h1)", nil, V, "vel"); r:dato("V del chorro", V, "vel")
      local x = V * math.sqrt(2 * d.y / F.g); r:ec("x", "V·√(2y/g)", nil, x, "long"); r:dato("Alcance", x, "long", "con la carga inicial"); r:dato("Cc = Cd/Cv", d.C / d.Cv)
    end
    r:titular("t = " .. U.t("tiempo", t)); r.v = { T = T, H = H, t = t, Q1 = Q1 }
  end,
  vistas = { { "Carga en el tiempo", function(g, d, v) local y = {}; for i, h in ipairs(v.H) do y[i] = U.val("long", h) end; g:xy({ s = { { x = v.T, y = y } }, x0 = 0, y0 = 0, ex = "t (s)", ey = "h (" .. U.et("long") .. ")", nx = "t", ny = "h" }) end } },
}
