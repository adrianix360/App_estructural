-- mod/cf1.lua - Conversión del coeficiente de una fórmula empírica entre sistemas de unidades.
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local LN, FN = { "m", "cm", "mm", "ft", "in" }, { "N", "kgf", "lbf" }
local LF, FF = { 1, 100, 1000, 1 / 0.3048, 1 / 0.0254 }, { 1, 1 / 9.80665, 1 / 4.4482216 }
local MAG = { "Longitud", "Área", "Volumen", "Tiempo", "Velocidad", "Caudal", "Caudal por ancho", "Aceleración", "Fuerza", "Presión", "Sin unidad" }
local DIM = { { 1, 0, 0 }, { 2, 0, 0 }, { 3, 0, 0 }, { 0, 1, 0 }, { 1, -1, 0 }, { 3, -1, 0 }, { 2, -1, 0 }, { 1, -2, 0 }, { 0, 0, 1 }, { -2, 0, 1 }, { 0, 0, 0 } }     -- L, T, F
local TF, TN = { 1, 1 / 60, 1 / 3600, 1 / 86400 }, { "s", "min", "h", "día" }
return {
  cod = "UT1", nom = "Conversión de fórmulas", que = "R = C·X1^a·X2^b... en otro sistema de unidades",
  datos = { { "C", "Coeficiente C", nil, 1.84 }, { "r", "Resultado R", MAG, 6 }, { "v", "Variables", tabla = { { "m", "Magnitud", MAG, 1, an = 110 }, { "e", "Exponente", nil, 1 } }, filas = { { 1, 1 }, { 1, 1.5 } }, max = 8 },
    { "l1", "Largo, origen", LN, 1 }, { "t1", "Tiempo, origen", TN, 1 }, { "f1", "Fuerza, origen", FN, 1 }, { "l2", "Largo, destino", LN, 4 }, { "t2", "Tiempo, destino", TN, 1 }, { "f2", "Fuerza, destino", FN, 1 } },
  modelo = function(g, d)
    g:mundo(0, 10, 0, 10); g:letra(9); g:rect(0.5, 6, 9.5, 9, nil, G.NEGRO); g:rect(0.5, 1, 9.5, 4, nil, G.NEGRO); g:txt("Origen: " .. LN[d.l1] .. ", " .. TN[d.t1] .. ", " .. FN[d.f1], 1, 8.2); g:txt("R = " .. U.num(d.C) .. "·ΠX^a", 1, 6.9, G.AZUL); g:flecha(5, 6, 5, 4, G.ROJO); g:txt("Destino: " .. LN[d.l2] .. ", " .. TN[d.t2] .. ", " .. FN[d.f2], 1, 3.2); g:txt("R = C2·ΠX^a", 1, 1.9, G.ROJO)
  end,
  calc = function(d, r)
    local L, T, F = LF[d.l2] / LF[d.l1], TF[d.t2] / TF[d.t1], FF[d.f2] / FF[d.f1]
    r:ec("fL", "1 " .. LN[d.l1] .. " en " .. LN[d.l2], nil, L); r:ec("fT", "1 " .. TN[d.t1] .. " en " .. TN[d.t2], nil, T); r:ec("fF", "1 " .. FN[d.f1] .. " en " .. FN[d.f2], nil, F)
    local function fac(m) local q = DIM[m]; return L ^ q[1] * T ^ q[2] * F ^ q[3] end
    local fr, p, FI = fac(d.r), 1, {}
    local x1, x2 = d.C, 1
    local dl, dt, df = DIM[d.r][1], DIM[d.r][2], DIM[d.r][3]
    for i, v in ipairs(d.v) do
      local f = fac(v.m); p = p * f ^ v.e; FI[i] = { "X" .. i, MAG[v.m], U.num(v.e), U.num(f, 6), U.num(f ^ v.e, 6) }
      x1 = x1 * 2 ^ v.e; x2 = x2 * (2 * f) ^ v.e; dl, dt, df = dl - DIM[v.m][1] * v.e, dt - DIM[v.m][2] * v.e, df - DIM[v.m][3] * v.e
    end
    r:tabla({ "Var.", "Magnitud", "a", "Factor f", "f^a" }, FI)
    r:ec("Factor de R", MAG[d.r], nil, fr, nil, 6)
    local C2 = d.C * fr / p
    r:ec("C2", "C·fR/Π(f^a)", U.num(d.C, 6) .. "·" .. U.num(fr, 6) .. "/" .. U.num(p, 6), C2, nil, 6)
    r:txt("Comprobación con todas las variables iguales a 2 en el origen: R = " .. U.num(x1, 6) .. " en origen, que son " .. U.num(x1 * fr, 6) .. " en destino; con C2 da " .. U.num(C2 * x2, 6) .. ".")
    r:sec("Resultado"); r:dato("C2", C2, nil, nil, 6); r:dato("C2/C", fr / p, nil, nil, 6); r:dato("Dimensiones de C", "L^" .. U.num(dl) .. " T^" .. U.num(dt) .. " F^" .. U.num(df))
    r:nota(math.abs(dl) + math.abs(dt) + math.abs(df) < 1e-9 and "C no tiene unidades: vale igual en cualquier sistema." or "C tiene unidades: cambia con el sistema.")
    r:titular("C2 = " .. U.num(C2, 6)); r.v = { C2 = C2, C = d.C }
  end,
  vistas = { { "Fórmula en ambos sistemas", function(g, d, v) local function s(C) local t = "R = " .. U.num(C, 6); for i, q in ipairs(d.v) do t = t .. "·X" .. i .. (q.e ~= 1 and "^" .. U.num(q.e) or "") end return t end
    g:mundo(0, 10, 0, 6); g:rect(0.3, 3.7, 9.7, 5.7, { 236, 238, 244 }, G.NEGRO); g:rect(0.3, 0.3, 9.7, 2.3, { 236, 238, 244 }, G.NEGRO); g:txt(LN[d.l1] .. ", " .. TN[d.t1] .. ", " .. FN[d.f1], 0.6, 5.2); g:txt(s(v.C), 5, 4.4, G.AZUL, "c"); g:flecha(5, 3.7, 5, 2.3, G.ROJO); g:txt(LN[d.l2] .. ", " .. TN[d.t2] .. ", " .. FN[d.f2], 0.6, 1.8); g:txt(s(v.C2), 5, 1, G.ROJO, "c") end } },
}
