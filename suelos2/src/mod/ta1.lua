-- mod/ta1.lua - Talud infinito.
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local sin, cos, tan, max, min, RAD = math.sin, math.cos, math.tan, math.max, math.min, M.RAD
return {
  cod = "TA1", nom = "Talud infinito", que = "Seco, con flujo o sumergido",
  datos = {
    { "a", "Agua", { "Sin agua", "Flujo paralelo", "Sumergido" }, 2 },
    { "b", "Talud β", "ang", 18, pos = true, max = 80 }, { "H", "Prof. del plano", "long", 4, pos = true, desc = "Vertical, hasta el plano de falla" },
    { "dw", "Prof. del agua", "long", 1, min = 0, desc = "Vertical, desde la superficie", si = function(d) return d.a == 2 end },
    { "g", "γ", "peso", 17, pos = true }, { "gs", "γsat", "peso", 19.5, pos = true, si = function(d) return d.a > 1 end },
    { "c", "c'", "pres", 12, min = 0 }, { "f", "φ'", "ang", 24, min = 0, max = 60 }, { "FS", "FS buscado", nil, 1.5, pos = true, desc = "Para la altura admisible" },
  },
  modelo = function(g, d)
    local t = tan(d.b * RAD)
    local w = 3 * d.H
    g:mundo(0, w, -d.H, w * t, { 2, 2, 8, 2 })
    local x0, x1 = -99 * d.H, 99 * d.H
    g:pol({ x0, x0 * t, x1, x1 * t, x1, -999 * d.H, x0, -999 * d.H }, { 176, 180, 190 }); g:pol({ x0, x0 * t, x1, x1 * t, x1, x1 * t - d.H, x0, x0 * t - d.H }, G.SUELO[1])
    g:linea({ x0, x0 * t, x1, x1 * t }, G.NEGRO); g:linea({ x0, x0 * t - d.H, x1, x1 * t - d.H }, G.ROJO)
    if d.a == 2 and d.dw < d.H then g:linea({ x0, x0 * t - d.dw, x1, x1 * t - d.dw }, G.AGUA) elseif d.a == 3 then g:agua(x0, 0.95 * w, w * t + 0.05 * w) end
    g:letra(7); g:cota(0.5 * w, 0.5 * w * t, 0.5 * w, 0.5 * w * t - d.H, "H")
  end,
  calc = function(d, r)
    local gw, b, p = U.gw(), d.b * RAD, function(v) return U.n("pres", v) end
    local t = tan(d.f * RAD)
    M.exige(d.a == 1 or d.gs > gw, "γsat debe ser mayor que γw.")
    local function esf(z)                               -- σ total, u, τ en el plano a profundidad z
      local gz, hw
      if d.a == 1 then gz, hw = d.g * z, 0 elseif d.a == 3 then gz, hw = (d.gs - gw) * z, 0
      else hw = max(0, z - d.dw); gz = d.g * (z - hw) + d.gs * hw end
      return gz * cos(b) ^ 2, gw * hw * cos(b) ^ 2, gz * sin(b) * cos(b)
    end
    local function FS(z) local s, u, ta = esf(z); return (d.c + max(0, s - u) * t) / ta end
    local s, u, ta = esf(d.H)
    r:tit("Plano a " .. U.t("long", d.H))
    local gt = d.a == 3 and "γ'H" or d.a == 2 and "(γ·dw + γsat·hw)" or "γH"
    r:ec("σ", gt .. "·cos²β", nil, s, "pres"); if d.a == 2 then r:ec("u", "γw·hw·cos²β", nil, u, "pres") end
    r:ec("τ", gt .. "·sen β·cos β", nil, ta, "pres"); r:ec("τf", "c' + (σ - u)·tan φ'", p(d.c) .. " + (" .. p(s) .. " - " .. p(u) .. ")·tan " .. U.num(d.f) .. "°", d.c + max(0, s - u) * t, "pres")
    local F = FS(d.H)
    r:ec("FS", "τf/τ", nil, F)
    -- altura para un FS: FS(z) decrece con z
    local function alt(f0)
      if FS(1e4) >= f0 then return nil end
      return M.raiz(function(z) return FS(z) - f0 end, 1e-6, 1e4, 80)
    end
    local Hc, Ha = alt(1), alt(d.FS)
    r:tit("Alturas")
    if Hc then r:ec("Hcr", "profundidad con FS = 1", nil, Hc, "long") else r:txt("FS no baja de 1 a ninguna profundidad: no hay altura crítica.") end
    if Ha then r:ec("H admisible", "profundidad con FS = " .. U.num(d.FS), nil, Ha, "long") end
    r:sec("Seguridad"); r:dato("FS", F); r:dato("Hcr", Hc or 1 / 0, Hc and "long" or nil, "FS = 1"); r:dato("H para FS " .. U.num(d.FS), Ha or 1 / 0, Ha and "long" or nil)
    r:sec("Esfuerzos en el plano"); r:dato("σ", s, "pres"); r:dato("u", u, "pres"); r:dato("σ'", s - u, "pres"); r:dato("τ", ta, "pres"); r:dato("τf", d.c + max(0, s - u) * t, "pres")
    r:cumple("FS = " .. U.num(F, 3) .. " ≥ " .. U.num(d.FS), F >= d.FS)
    local z, y = {}, {}
    for i = 1, 40 do z[i] = 2 * d.H * i / 40; y[i] = min(FS(z[i]), 5) end
    r:titular("FS = " .. U.num(F))
    r.v = { F = F, z = z, y = y }
  end,
  vistas = {
    { "FS contra la profundidad", function(g, d, v)
      local z = {}
      for i, q in ipairs(v.z) do z[i] = U.val("long", q) end
      g:xy({ s = { { x = v.y, y = z }, { x = { 1, 1 }, y = { 0, z[#z] }, c = G.ROJO, raya = true, nom = "FS = 1" } }, marcas = { { v.F, U.val("long", d.H), "FS = " .. U.num(v.F, 3) } }, inv = true, x0 = 0, y0 = 0, ex = "FS", ey = "H (" .. U.et("long") .. ")", nx = "FS", ny = "H" })
    end },
    { "Talud", function(g, d, v) require("mod.ta1").modelo(g, d, v) end },
  },
}
