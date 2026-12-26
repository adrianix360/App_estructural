-- mod/rc4.lua - Triaxial UU, CU y CD.
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local sin, cos, tan, asin, atan, sqrt, RAD, max = math.sin, math.cos, math.tan, math.asin, math.atan, math.sqrt, M.RAD, math.max
local T = { "CD", "CU con u medida", "UU" }
return {
  cod = "RC4", nom = "Triaxial UU, CU y CD", que = "Mohr, p-q, trayectorias, A y B",
  datos = {
    { "t", "Ensayo", T, 2 },
    { "p", "Probetas", min = 1, max = 8, tabla = { { "s3", "σ3", "pres", 100, min = 0, desc = "Presión de celda (con contrapresión descontada)" }, { "ds", "Δσd falla", "pres", 150, pos = true, desc = "Desviador en la falla" },
      { "u", "Δu falla", "pres", 0, desc = "Solo CU: exceso de poros en la falla" } }, filas = { { 100, 137, 28 }, { 200, 210, 86 }, { 300, 283, 145 } } },
    { "m", "Envolvente", { "Regresión p-q", "c = 0", "Por parejas" }, 1, si = function(d) return d.t < 3 end },
    { "d3", "Δσ3 en la fase B", "pres", 0, min = 0, desc = "Aumento de celda sin drenaje, para B; 0 si no" },
    { "du", "Δu en la fase B", "pres", 0, si = function(d) return d.d3 > 0 end },
  },
  calc = function(d, r)
    local C, P = {}, function(v) return U.n("pres", v) end
    local efe = d.t == 2
    for i, f in ipairs(d.p) do
      local u = efe and f.u or 0
      C[i] = { s3 = f.s3, s1 = f.s3 + f.ds, u = u, q = f.ds / 2, p = f.s3 + f.ds / 2, pe = f.s3 + f.ds / 2 - u }
      M.exige(not efe or f.s3 - u > 0, "Probeta " .. i .. ": Δu no puede superar σ3.")
    end
    r:tit("Círculos en la falla")
    r:ec("σ1", "σ3 + Δσd"); r:ec("p", "(σ1 + σ3)/2"); r:ec("q", "(σ1 - σ3)/2")
    if efe then r:ec("p'", "p - Δu"); r:ec("Af", "Δu/Δσd") end
    local F = {}
    for i, c in ipairs(C) do F[i] = { i, P(c.s3), P(c.s1), P(c.p), P(c.q), efe and P(c.u) or "-", efe and P(c.pe) or "-", efe and U.num(c.u / (2 * c.q), 3) or "-" } end
    r:tabla({ "N.º", "σ3", "σ1", "p", "q", "Δu", "p'", "Af" }, F, "m")
    local v = { C = C, E = {} }
    if d.t == 3 then
      local s = 0
      for _, c in ipairs(C) do s = s + c.q end
      local cu = s / #C
      r:tit("Envolvente no drenada (φ = 0)")
      r:ec("cu", "promedio de (σ1 - σ3)/2", nil, cu, "pres")
      r:sec("UU"); r:dato("cu", cu, "pres"); r:dato("φu", 0, "ang")
      v.E[1] = { cu, 0 }
      r:titular("cu = " .. U.t("pres", cu))
    else
      local function ajuste(k, nom, let)
        local x, y = {}, {}
        for i, c in ipairs(C) do x[i], y[i] = c[k], c.q end
        local a, b, r2
        r:tit("Envolvente en esfuerzos " .. nom)
        if d.m == 3 and #C > 1 then
          local H, sa, sb = {}, 0, 0
          local n = 0
          for i = 1, #C - 1 do for j = i + 1, #C do
            if math.abs(x[j] - x[i]) > 1e-9 then
              local bb = (y[j] - y[i]) / (x[j] - x[i])
              M.exige(bb < 1 and bb > -1, "Las probetas " .. i .. " y " .. j .. " no admiten una tangente común.")
              local f = asin(bb)
              local c = (y[i] - bb * x[i]) / cos(f)
              n = n + 1; sa, sb = sa + c, sb + f
              H[n] = { i .. "-" .. j, U.num(f / RAD), P(c) }
            end
          end end
          M.exige(n > 0, "Todas las probetas tienen el mismo p.")
          r:tabla({ "Pareja", "φ (°)", "c (" .. U.et("pres") .. ")" }, H, "m")
          r:txt("Se promedian c y φ de las parejas.")
          local f, c = sb / n, sa / n
          a, b = c * cos(f), sin(f)
        else
          local cero = d.m == 2 or #C == 1
          a, b, r2 = M.recta(x, y, cero)
          M.exige(a, "Las probetas tienen el mismo p: cambie σ3.")
          if a < 0 then r:txt("La regresión da c negativa; se toma c = 0."); a, b, r2 = M.recta(x, y, true) end
          M.exige(b < 1, "Los datos no admiten una envolvente (tan α ≥ 1).")
          r:txt("Recta q = a + " .. (k == "pe" and "p'" or "p") .. "·tan α por mínimos cuadrados" .. (cero and " con a = 0" or "") .. ".")
          r:ec("a", "ordenada", nil, a, "pres"); r:ec("tan α", "pendiente", nil, b)
        end
        b = max(0, b)
        local f = asin(b)
        local c = a / cos(f)
        r:ec("sen φ" .. let, "tan α", nil, b); r:ec("φ" .. let, "asen(tan α)", nil, f / RAD, "ang"); r:ec("c" .. let, "a/cos φ", nil, c, "pres")
        r:sec("Esfuerzos " .. nom)
        r:dato("c" .. let, c, "pres"); r:dato("φ" .. let, f / RAD, "ang"); if r2 and d.m == 1 and #C > 1 then r:dato("r²", r2) end
        r:dato("Plano de falla", 45 + f / RAD / 2, "ang", "45 + φ/2, desde el plano de σ1")
        return { c, f / RAD, a, b }
      end
      if d.t == 1 then v.E[1] = ajuste("p", "efectivos (CD)", "'"); r:titular("φ' = " .. U.num(v.E[1][2]) .. "°, c' = " .. U.t("pres", v.E[1][1], 3))
      else
        v.E[1] = ajuste("p", "totales", " cu"); v.E[2] = ajuste("pe", "efectivos", "'")
        r:titular("φ' = " .. U.num(v.E[2][2]) .. "°, c' = " .. U.t("pres", v.E[2][1], 3))
      end
      local e = v.E[2] or v.E[1]
      local H = {}
      for i, c in ipairs(C) do
        local f = e[2] * RAD
        local pe = c.pe
        H[i] = { i, P(pe - c.q * sin(f)), P(c.q * cos(f)), P(e[1] + (pe - c.q * sin(f)) * tan(f)) }
      end
      r:sec("En el plano de falla (" .. U.et("pres") .. ")")
      r:tabla({ "N.º", "σ'f", "τf", "Resistencia" }, H)
    end
    if d.d3 > 0 then
      local B = d.du / d.d3
      r:tit("Parámetro B"); r:ec("B", "Δu/Δσ3", P(d.du) .. "/" .. P(d.d3), B)
      r:sec("Saturación"); r:dato("B", B); r:cumple("B ≥ 0.95 (muestra saturada)", B >= 0.95)
    end
    r:sec("Probetas (" .. U.et("pres") .. ")")
    r:tabla({ "N.º", "σ3", "σ1", "p", "q", "Δu", "p'", "Af" }, F, "r")
    r.v = v
  end,
  vistas = {
    { "Círculos de Mohr", function(g, d, v)
      local C, E = {}, {}
      for i, c in ipairs(v.C) do C[#C + 1] = { c.p, c.q, G.AZUL, i == 1 and (v.E[2] and "totales" or "círculos") or nil } end
      if v.E[2] then for i, c in ipairs(v.C) do C[#C + 1] = { c.pe, c.q, G.VERDE, i == 1 and "efectivos" or nil, true } end end
      E[1] = { v.E[1][1], v.E[1][2], G.ROJO, nil }; if v.E[2] then E[2] = { v.E[2][1], v.E[2][2], G.VERDE, nil } end
      require("mod.rc1").K.dibujar(g, C, E, {}, "σ", true)
    end },
    { "Trayectorias p-q", function(g, d, v)
      local k, s, xm = U.val("pres", 1), {}, 0
      for i, c in ipairs(v.C) do
        s[#s + 1] = { x = { c.s3 * k, c.p * k }, y = { 0, c.q * k }, c = G.AZUL, pts = true, nom = i == 1 and "total" or nil }
        if v.E[2] then
          local x, y = {}, {}
          for j = 0, 10 do x[j + 1], y[j + 1] = (c.s3 + c.q * j / 10 - c.u * j / 10) * k, c.q * j / 10 * k end
          s[#s + 1] = { x = x, y = y, c = G.VERDE, nom = i == 1 and "efectiva" or nil }
        end
        xm = max(xm, c.p)
      end
      for i, e in ipairs(v.E) do local a, b = e[3] or e[1], e[4] or 0; s[#s + 1] = { x = { 0, 1.1 * xm * k }, y = { a * k, (a + 1.1 * xm * b) * k }, c = i == 1 and G.ROJO or G.MORADO, nom = i == 1 and "Kf" or "K'f" } end
      g:xy({ s = s, x0 = 0, y0 = 0, ex = "p, p' (" .. U.et("pres") .. ")", ey = "q (" .. U.et("pres") .. ")", nx = "p", ny = "q" })
    end },
  },
}
