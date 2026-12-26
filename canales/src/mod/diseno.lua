-- mod/diseno.lua - Diseño de canales (máxima eficiencia, mínima infiltración, b/y, velocidad) y revisión.
local M = require("core.mate")
local U = require("ui.unidades")
local S = require("core.secc")
local F = require("core.flujo")
local G = require("ui.graf")
local V = require("ui.vistas")
local sqrt, max, min = math.sqrt, math.max, math.min
local X = {}
local BL = { "USBR, √(C·y)", "Un tercio de y", "Valor dado" }
-- bordo libre: USBR F = √(C·y) en pies, con C de 1.5 (20 ft³/s) a 2.5 (3000 ft³/s)
local function bordo(d, y, Q)
  if d.bl == 2 then return y / 3, "y/3" elseif d.bl == 3 then return d.fb, "dato" end
  local q = Q / 0.3048 ^ 3
  local C = M.interp({ 20, 3000 }, { 1.5, 2.5 }, q)
  return sqrt(C * y / 0.3048) * 0.3048, "√(C·y) en pies, C = " .. U.num(C, 3)
end
local function revisa(r, d, s, Q, y, S0)
  local A, P = s:geo(y)
  local v, R = Q / A, A / P
  local tau, fb, t = U.gw() * R * S0, bordo(d, y, Q)
  r:tit("Revisión"); r:ec("τ0", "γ·R·S0", nil, tau, "cort"); r:ec("Bordo libre", t, nil, fb, "tir")
  r:sec("Revisión"); r:dato("Velocidad", v, "vel"); r:dato("Cortante medio τ0", tau, "cort"); r:dato("Bordo libre", fb, "tir"); r:dato("Altura total", y + fb, "tir")
  r:cumple("V = " .. U.t("vel", v, 3) .. " ≥ Vmin = " .. U.t("vel", d.v1, 3) .. " (no sedimenta)", v >= d.v1)
  r:cumple("V = " .. U.t("vel", v, 3) .. " ≤ Vmax = " .. U.t("vel", d.v2, 3) .. " (no erosiona)", v <= d.v2)
  if d.ta > 0 then r:cumple("τ0 = " .. U.t("cort", tau, 3) .. " ≤ " .. U.t("cort", d.ta, 3), tau <= d.ta) end
  local fr = sqrt(F.fr2(d, s, Q, y))
  r:cumple("Froude = " .. U.num(fr, 3) .. " lejos del crítico (fuera de 0.86 a 1.13)", fr < 0.86 or fr > 1.13)
  return fb
end
local function lim(def)
  local L = { { "v1", "V mínima", "vel", 0.6, min = 0 }, { "v2", "V máxima", "vel", 3, pos = true, desc = "Según el revestimiento o el suelo" },
    { "ta", "τ admisible", "cort", 0, min = 0, desc = "0: no se revisa" }, { "bl", "Bordo libre", BL, 1 }, { "fb", "Valor del bordo", "tir", 0.3, min = 0, si = function(d) return d.bl == 3 end } }
  for _, c in ipairs(L) do if def and def[c[1]] ~= nil then c[4] = def[c[1]] end end
  return L
end
local CR = { "Máxima eficiencia", "Mínima infiltración", "Intermedio (3m/2)", "Relación b/y", "Velocidad dada" }
X.di1 = {
  nom = "Diseño de la sección", que = "Máxima eficiencia, infiltración, b/y o velocidad",
  datos = F.une({ { "cr1", "Criterio", CR, 1 }, { "f", "Forma", { "Trapezoidal", "Rectangular", "Triangular", "Semicircular" }, 1, si = function(d) return d.cr1 == 1 end },
    { "z", "Talud z", nil, 1, min = 0, max = 20, si = function(d) return d.cr1 > 1 or d.f == 1 or d.f == 3 end, desc = "Óptimo absoluto: 0.577 (60°)" },
    { "rel", "Relación b/y", nil, 2, min = 0, si = function(d) return d.cr1 == 4 end }, { "V", "Velocidad V", "vel", 1.2, pos = true, si = function(d) return d.cr1 == 5 end } },
    F.campos({ Q = 6, n = 0.015, S = 0.0012 }, ",l,C,al,"), lim()),
  ej0 = "Trapecio z = 1 de máxima eficiencia",
  ej = { { "Mínima infiltración, z = 1.5", { cr1 = 2, z = 1.5, n = 0.025, S = 0.0005, v1 = 0.4 } }, { "Velocidad dada, 1 m/s", { cr1 = 5, z = 1.5, V = 1, n = 0.025, S = 0.0008 } }, { "Rectangular", { f = 2 } } },
  modelo = function(g, d, v)
    if v then V.seccion(g, v.sec, v.y); return end
    local t = d.cr1 == 1 and d.f or 1
    if t == 4 then V.seccion(g, S.nueva({ s = 5, sD = 2 }), 0.95) else V.seccion(g, S.nueva({ s = t == 2 and 1 or t == 3 and 3 or 2, sb = 1, z1 = d.z, z2 = d.z }), 1) end
  end,
  calc = function(d, r)
    M.exige(d.S > 0, "La pendiente debe ser positiva.")
    local z, e = d.z, { al = 1, l = 1, n = d.n, S = d.S, bl = d.bl, fb = d.fb, v1 = d.v1, v2 = d.v2, ta = d.ta }
    local K = d.Q * d.n / sqrt(d.S)
    local y, b
    r:tit("Condición de flujo uniforme"); r:ec("A·R^(2/3)", "Q·n/√S0", nil, K)
    if d.cr1 == 1 and d.f == 4 then
      y = (K * 2 ^ (2 / 3) * 2 / math.pi) ^ (3 / 8)
      r:tit("Semicírculo"); r:txt("A = πy²/2, R = y/2"); r:ec("y", "(2^(5/3)·Q·n/(π·√S0))^(3/8)", nil, y, "tir")
      e.s, e.sD = 5, 2 * y
    elseif d.cr1 == 5 then
      local A, R = d.Q / d.V, (d.n * d.V / sqrt(d.S)) ^ 1.5
      local P = A / R
      local m = 2 * sqrt(1 + z * z) - z
      local di = P * P - 4 * m * A
      r:tit("Velocidad dada"); r:ec("A", "Q/V", nil, A, "area"); r:ec("R", "(n·V/√S0)^(3/2)", nil, R, "tir"); r:ec("P", "A/R", nil, P, "tir")
      M.exige(di >= 0, "Con ese talud no hay sección con esa velocidad: es mayor que la de máxima eficiencia. Baje V o suba S0.")
      y = (P - sqrt(di)) / (2 * m); b = P - 2 * y * sqrt(1 + z * z)
      r:txt("Con b = P - 2y·√(1+z²): (2√(1+z²) - z)·y² - P·y + A = 0"); r:ec("y", "", nil, y, "tir"); r:ec("b", "", nil, b, "tir")
      M.exige(b >= 0, "El fondo resulta negativo: cambie el talud o la velocidad.")
      e.s, e.sb, e.z1, e.z2 = 2, b, z, z
    else
      if d.cr1 == 1 and d.f == 2 then z = 0 end
      local m = 2 * (sqrt(1 + z * z) - z)
      local k = d.cr1 == 1 and (d.f == 3 and 0 or m) or d.cr1 == 2 and 2 * m or d.cr1 == 3 and 1.5 * m or d.rel
      local a, p = k + z, k + 2 * sqrt(1 + z * z)    -- A = a y², P = p y
      M.exige(a > 0, "La relación b/y y el talud no pueden ser cero a la vez.")
      y = (K * (p / a) ^ (2 / 3) / a) ^ (3 / 8); b = k * y
      r:tit(CR[d.cr1])
      if d.cr1 < 4 and k > 0 then r:ec("b/y", (d.cr1 == 1 and "2" or d.cr1 == 2 and "4" or "3") .. "·(√(1+z²) - z)", nil, k) else r:ec("b/y", "", nil, k) end
      r:ec("A/y²", "b/y + z", nil, a); r:ec("P/y", "b/y + 2√(1+z²)", nil, p)
      r:ec("y", "[Q·n/√S0·(P/y)^(2/3)/(A/y²)^(5/3)]^(3/8)", nil, y, "tir"); r:ec("b", "", nil, b, "tir")
      if k == 0 then e.s, e.z1, e.z2 = 3, z, z elseif z == 0 then e.s, e.sb = 1, b else e.s, e.sb, e.z1, e.z2 = 2, b, z, z end
    end
    local s = S.nueva(e)
    r:sec("Dimensiones"); r:dato("Tirante y", y, "tir"); if b then r:dato("Fondo b", b, "tir"); r:dato("b/y", b / y) else r:dato("Diámetro", 2 * y, "tir") end
    F.resumen(r, e, s, d.Q, y)
    local fb = revisa(r, e, s, d.Q, y, d.S)
    r:dato("Profundidad total", y + fb, "tir")
    r:titular((b and "b = " .. U.n("tir", b, 4) .. ", " or "") .. "y = " .. U.t("tir", y, 4))
    r.v = { sec = s, y = y, yn = y, Q = d.Q, S = d.S, b = b, d2 = e, fb = fb, yc = F.critico(e, s, d.Q)[1] }
  end,
  vistas = { { "Sección diseñada", function(g, d, v) V.seccion(g, v.sec, v.y, v.sec.ymax and {} or { { v.y + v.fb, "borde", G.VERDE } }) end },
    { "Curva de gasto Q(y)", function(g, d, v) V.gasto(g, v.d2, v) end }, { "Energía específica E(y)", function(g, d, v) V.energia(g, v.d2, v) end } },
}
X.di2 = {
  nom = "Revisión de un canal", que = "Velocidad, cortante, bordo libre y capacidad",
  datos = F.une(S.campos({ s = 2, sb = 2, z1 = 1.5, z2 = 1.5 }), F.campos({ Q = 5, n = 0.022, S = 0.0006 }), { { "H", "Altura del canal", "tir", 2.2, pos = true, desc = "Del fondo a la corona" } }, lim({ v1 = 0.5, v2 = 1.5 })),
  ej0 = "Canal de tierra b = 2", modelo = V.modelo,
  calc = function(d, r)
    M.exige(d.S > 0, "La pendiente debe ser positiva.")
    local s = S.nueva(d)
    local y = F.normal1(d, s, d.Q, d.S)
    M.exige(y, "El caudal no cabe en la sección.")
    r:tit("Tirante normal"); r:ec("yn", "Q = K(y)·√S0", nil, y, "tir")
    F.resumen(r, d, s, d.Q, y)
    local fb = revisa(r, d, s, d.Q, y, d.S)
    local H = s.ymax and min(d.H, s.ymax) or d.H
    r:cumple("Altura " .. U.t("tir", H, 4) .. " ≥ y + bordo = " .. U.t("tir", y + fb, 4), H >= y + fb)
    local Qh = F.K(d, s, H) * sqrt(d.S)
    r:dato("Capacidad a ras", Qh, "q", "con y = " .. U.t("tir", H, 4)); r:dato("Holgura disponible", H - y, "tir")
    r:titular("yn = " .. U.t("tir", y, 4)); r.v = { sec = s, y = y, yn = y, Q = d.Q, S = d.S, yc = F.critico(d, s, d.Q)[1], H = H, top = H }
  end,
  vistas = { { "Sección y corona", function(g, d, v) V.seccion(g, v.sec, v.y, v.sec.ymax and {} or { { v.H, "corona", G.VERDE } }) end }, V.nQ, V.nE },
}
return X
