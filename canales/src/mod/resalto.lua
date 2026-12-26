-- mod/resalto.lua - Resalto hidráulico: longitud, tipo, energía y dibujo. Lo usan los módulos EN4, OB1 y OB2.
local M = require("core.mate")
local U = require("ui.unidades")
local F = require("core.flujo")
local G = require("ui.graf")
local V = require("ui.vistas")
local sqrt = math.sqrt
local R = {}
R.metodos = { "Sieñchin", "USBR", "6.9 (y2 - y1)", "6 (y2 - y1)" }
function R.largo(met, d, fr, y1, y2)
  if met == 1 then
    local z = (d.s == 2 or d.s == 3) and (d.z1 + d.z2) / 2 or 0
    local k = M.interp({ 0, 0.5, 0.75, 1, 1.25, 1.5 }, { 5, 7.9, 9.2, 10.6, 12.6, 15 }, z)
    return k * (y2 - y1), U.num(k) .. "·(y2 - y1)"
  elseif met == 2 then
    local k = M.interp({ 1.7, 2, 2.5, 3, 3.5, 4, 5, 6, 8, 10 }, { 4, 4.35, 4.85, 5.28, 5.55, 5.8, 6, 6.1, 6.12, 6.1 }, fr)
    return k * y2, U.num(k) .. "·y2"
  end
  local k = met == 3 and 6.9 or 6
  return k * (y2 - y1), k .. "·(y2 - y1)"
end
function R.tipo(fr)
  return fr <= 1 and "sin resalto" or fr < 1.7 and "ondular" or fr < 2.5 and "débil" or fr < 4.5 and "oscilante" or fr < 9 and "estable" or "fuerte"
end
-- escribe el resalto de y1 a y2 y devuelve longitud y pérdida
function R.escribe(r, d, s, Q, y1, y2, met)
  local f1, f2 = sqrt(F.fr2(d, s, Q, y1)), sqrt(F.fr2(d, s, Q, y2))
  local E1, E2 = F.E(d, s, Q, y1), F.E(d, s, Q, y2)
  local L, t = R.largo(met, d, f1, y1, y2)
  local dE = E1 - E2
  r:tit("Resalto"); r:ec("Fr1", "", nil, f1); r:txt("Se resuelve M(y1) = M(y2), con M = Q²/(gA) + A·ȳ")
  if d.s == 1 then r:ec("y2", "y1/2·(√(1 + 8Fr1²) - 1)", nil, y2, "tir") else r:ec("y2", "", nil, y2, "tir") end
  r:ec("L", t, nil, L, "long"); r:ec("ΔE", "E1 - E2", U.n("tir", E1) .. " - " .. U.n("tir", E2), dE, "tir"); r:ec("Potencia", "γ·Q·ΔE", nil, U.gw() * Q * dE, "pot")
  r:sec("Resalto"); r:dato("y1", y1, "tir"); r:dato("y2", y2, "tir"); r:dato("Fr1", f1); r:dato("Fr2", f2); r:dato("Tipo", R.tipo(f1)); r:dato("Longitud L", L, "long", R.metodos[met])
  r:dato("Altura y2 - y1", y2 - y1, "tir"); r:dato("Pérdida ΔE", dE, "tir"); r:dato("Eficiencia E2/E1", 100 * E2 / E1, "pct"); r:dato("Potencia", U.gw() * Q * dE, "pot")
  return L, dE, f1
end
function R.dibujo(g, y1, y2, L)
  g:mundo(-0.35 * L, 1.45 * L, 0, 1.25 * y2 * L / (4 * y2), { 4, 4, 14, 24 })
  local k = L / (4 * y2)                          -- escala vertical para que se vea
  local p, n = { -9 * L, 0, -9 * L, y1 * k, 0, y1 * k }, 16
  for i = 1, n do local t = i / n; p[#p + 1] = L * t; p[#p + 1] = k * (y1 + (y2 - y1) * (1 - (1 - t) ^ 1.8)) end
  p[#p + 1] = 9 * L; p[#p + 1] = y2 * k; p[#p + 1] = 9 * L; p[#p + 1] = 0
  g:pol(p, V.AGUA, { 0, 90, 200 }); g:rect(-9 * L, -L, 9 * L, 0, V.TIERRA); g:terreno(-9 * L, 9 * L, 0)
  for i = 1, 3 do local t = i / 5; g:circ(L * t, k * (y1 + (y2 - y1) * (1 - (1 - t) ^ 1.8)) - 0.012 * L, 0.02 * L, { 0, 90, 200 }) end
  g:letra(7); g:cota(-0.2 * L, 0, -0.2 * L, y1 * k, "y1 = " .. U.t("tir", y1, 4), G.ROJO); g:cota(1.15 * L, 0, 1.15 * L, y2 * k, "y2 = " .. U.t("tir", y2, 4), G.ROJO)
  local Y = g:py(0) + 8
  g:flechap(g:px(0), Y, g:px(L), Y, G.ROJO, 3); g:flechap(g:px(L), Y, g:px(0), Y, G.ROJO, 3); g:txtp("L = " .. U.t("long", L, 4), g:px(L / 2), Y + 2, G.ROJO, "c")
end
return R
