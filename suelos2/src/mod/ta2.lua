-- mod/ta2.lua - Falla plana (Culmann).
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local sin, cos, tan, max, min, RAD = math.sin, math.cos, math.tan, math.max, math.min, M.RAD
return {
  cod = "TA2", nom = "Falla plana (Culmann)", que = "Hcr, θcr y FS de una cuña",
  datos = {
    { "H", "Altura H", "long", 6, pos = true }, { "b", "Talud β", "ang", 60, pos = true, max = 90 }, { "al", "Corona α", "ang", 0, min = 0, max = 45, desc = "Inclinación del terreno sobre la corona" },
    { "g", "γ", "peso", 17.5, pos = true }, { "c", "c'", "pres", 25, min = 0 }, { "f", "φ'", "ang", 18, min = 0, max = 60 }, { "q", "Sobrecarga", "pres", 0, min = 0 },
    { "p", "Plano", { "Crítico", "Dado" }, 1 }, { "t", "θ del plano", "ang", 40, pos = true, max = 89, si = function(d) return d.p == 2 end }, { "FS", "FS buscado", nil, 1.5, pos = true },
  },
  modelo = function(g, d, v)
    local t = (v and v.t or d.p == 2 and d.t or (d.b + d.f) / 2) * RAD
    local xb, ta = d.H / tan(d.b * RAD), tan(d.al * RAD)
    if tan(t) <= ta then return end
    local xc = (d.H - xb * ta) / (tan(t) - ta)
    local w = max(xc * 1.25, xb + 0.4 * d.H)
    g:mundo(-0.3 * d.H, w, -0.2 * d.H, max(d.H + ta * (w - xb), d.H), { 2, 2, 12, 2 })
    local L = 99 * d.H
    g:pol({ -L, 0, 0, 0, xb, d.H, L, d.H + ta * (L - xb), L, -L, -L, -L }, G.SUELO[1]); g:pol({ 0, 0, xb, d.H, xc, xc * tan(t) }, G.SUELO[3])
    g:linea({ -L, 0, 0, 0, xb, d.H, L, d.H + ta * (L - xb) }, G.NEGRO); g:linea({ 0, 0, xc, xc * tan(t) }, G.ROJO, true)
    if d.q > 0 then g:reparto(xb, w, d.H, 9) end
    g:letra(7); g:txt("θ = " .. U.num(t / RAD, 3) .. "°", xc * 0.5, xc * 0.5 * tan(t), G.ROJO, "i", 6, 2)
  end,
  calc = function(d, r)
    M.exige(d.b > d.al, "El talud debe ser más inclinado que la corona.")
    M.exige(d.c > 0 or d.f > 0, "El suelo necesita c' o φ'.")
    local b, al, f = d.b * RAD, d.al * RAD, d.f * RAD
    local function cuna(t, H)
      local xb = d.b == 90 and 0 or H / tan(b)
      local xc = (H - xb * tan(al)) / (tan(t) - tan(al))
      local yc = xc * tan(t)
      local A = (xc * H - xb * yc) / 2
      return d.g * A + d.q * max(0, xc - xb), xc / cos(t), A
    end
    local function FS(t, H) local W, L = cuna(t, H); return (d.c * L + W * cos(t) * tan(f)) / (W * sin(t)) end
    local function critico(H)
      local m, mt, a, z = 1 / 0, nil, al + 0.002, b - 0.002
      for _ = 1, 5 do
        local h = (z - a) / 40
        for i = 0, 40 do local x = a + i * h; local F = FS(x, H); if F > 0 and F < m then m, mt = F, x end end
        a, z = max(al + 0.002, mt - h), min(b - 0.002, mt + h)
      end
      return m, mt
    end
    local t, F = d.t * RAD, nil
    if d.p == 1 then F, t = critico(d.H) else M.exige(d.t > d.al and d.t < d.b, "θ debe quedar entre α y β."); F = FS(t, d.H) end
    local W, L, A = cuna(t, d.H)
    r:tit(d.p == 1 and "Plano crítico" or "Plano dado")
    if d.p == 1 then r:ec("θcr", "minimiza FS(θ)", nil, t / RAD, "ang") else r:ec("θ", "dato", nil, d.t, "ang") end
    r:ec("L", "longitud del plano", nil, L, "long"); r:ec("W", "γ·A" .. (d.q > 0 and " + q·ancho" or ""), U.n("peso", d.g) .. "·" .. U.n("area", A), W, "flin")
    r:ec("Fr", "c'L + W cos θ tan φ'", U.n("pres", d.c) .. "·" .. U.n("long", L) .. " + " .. U.n("flin", W * cos(t)) .. "·" .. U.num(tan(f)), d.c * L + W * cos(t) * tan(f), "flin")
    r:ec("Fd", "W sen θ", nil, W * sin(t), "flin"); r:ec("FS", "Fr/Fd", nil, F)
    r:txt("Como Fr es lineal en c' y tan φ', este FS cumple FSc = FSφ = FS.")
    local Hc, Ha, tc
    if d.c > 0 and d.b > d.f then
      if d.al == 0 and d.q == 0 then
        local function hc(fs)
          local fd = math.atan(tan(f) / fs)
          return 4 * d.c / fs / d.g * sin(b) * cos(fd) / (1 - cos(b - fd)), (b + fd) / 2
        end
        Hc, tc = hc(1); Ha = hc(d.FS)
        r:tit("Altura crítica")
        r:ec("Hcr", "4c'/γ·sen β cos φ'/(1 - cos(β - φ'))", "4·" .. U.n("pres", d.c) .. "/" .. U.n("peso", d.g) .. "·" .. U.num(sin(b) * cos(f) / (1 - cos(b - f))), Hc, "long")
        r:ec("θcr en Hcr", "(β + φ')/2", nil, tc / RAD, "ang")
        r:ec("H para FS " .. U.num(d.FS), "con c'd = c'/FS y tan φ'd = tan φ'/FS", nil, Ha, "long")
      else
        local function hb(fs) return M.raiz(function(H) return critico(H) - fs end, 0.01, 500, 40) end
        Hc, Ha = hb(1), hb(d.FS)
        r:tit("Altura crítica"); if Hc then r:ec("Hcr", "búsqueda con FS mínimo = 1", nil, Hc, "long") end; if Ha then r:ec("H para FS " .. U.num(d.FS), "búsqueda", nil, Ha, "long") end
      end
    end
    r:sec("Seguridad"); r:dato("FS", F, nil, d.p == 1 and "mínimo" or "plano dado"); r:dato("θ", t / RAD, "ang"); if Hc then r:dato("Hcr", Hc, "long", "FS = 1") end; if Ha then r:dato("H para FS " .. U.num(d.FS), Ha, "long") end
    r:sec("Cuña"); r:dato("W", W, "flin"); r:dato("L", L, "long"); r:dato("c'·L", d.c * L, "flin"); r:dato("W sen θ", W * sin(t), "flin")
    r:cumple("FS = " .. U.num(F, 3) .. " ≥ " .. U.num(d.FS), F >= d.FS)
    local x, y = {}, {}
    for i = 1, 59 do x[i] = d.al + (d.b - d.al) * i / 60; y[i] = min(6, FS(x[i] * RAD, d.H)) end
    r:titular("FS = " .. U.num(F))
    r.v = { F = F, t = t / RAD, x = x, y = y, Hc = Hc }
  end,
  vistas = {
    { "FS contra θ", function(g, d, v) g:xy({ s = { { x = v.x, y = v.y } }, marcas = { { v.t, v.F, "FS = " .. U.num(v.F, 3) } }, y0 = 0, ex = "θ (°)", ey = "FS", nx = "θ", ny = "FS" }) end },
    { "Cuña de falla", function(g, d, v) require("mod.ta2").modelo(g, d, v) end },
  },
}
