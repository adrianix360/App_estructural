-- mod/co5.lua - Asentamiento inmediato: Schmertmann (1978) y teoría elástica con Steinbrenner.
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local pi, sqrt, log, atan, max, min = math.pi, math.sqrt, math.log, math.atan, math.max, math.min
local K = {}
function K.steinbrenner(m, n)                          -- F1, F2 (Das)
  local r2, rn, r = m * m + n * n, sqrt(1 + n * n), sqrt(m * m + n * n + 1)
  local A0 = m * log((1 + sqrt(m * m + 1)) * sqrt(r2) / (m * (1 + r)))
  local A1 = log((m + sqrt(m * m + 1)) * rn / (m + r))
  local A2 = m / (n * r)
  return (A0 + A1) / pi, n / (2 * pi) * atan(A2)
end
return {
  K = K,
  cod = "CO5", nom = "Asentamiento inmediato", que = "Schmertmann y Steinbrenner",
  datos = {
    { "met", "Método", { "Schmertmann (Iz)", "Elástico (F1, F2)" }, 1 },
    { "B", "B", "long", 2, pos = true }, { "L", "L", "long", 3, pos = true, desc = "Largo; muy grande para franja" },
    { "q", "q en la base", "pres", 180, pos = true, desc = "Presión de contacto total" }, { "Df", "Desplante", "long", 1.2, min = 0 },
    { "g", "γ sobre la base", "peso", 17, pos = true }, { "g2", "γ' bajo la base", "peso", 17, pos = true, si = function(d) return d.met == 1 end, desc = "Efectivo, para σ'zp" },
    { "e", "Subcapas bajo la base", max = 15, tabla = { { "h", "Espesor", "long", 1, pos = true }, { "E", "Es", "mod", 10000, pos = true, desc = "Módulo; en Schmertmann, 2.5qc (cuadrada) a 3.5qc (franja)" } },
      filas = { { 1, 8000 }, { 1.5, 12000 }, { 2.5, 18000 } } },
    { "t", "Tiempo", "ano", 10, min = 0, si = function(d) return d.met == 1 end, desc = "Para el flujo plástico C2; 0 si no se toma" },
    { "nu", "Poisson", nil, 0.3, min = 0, max = 0.5, si = function(d) return d.met == 2 end },
    { "pto", "Punto", { "Centro", "Esquina", "Rígida" }, 1, si = function(d) return d.met == 2 end, desc = "Rígida: 0.93 del centro" },
    { "If", "Factor Df (Fox)", nil, 1, pos = true, max = 1, si = function(d) return d.met == 2 end, desc = "If de tablas; 1 en la superficie" },
  },
  modelo = function(g, d, v)
    local H = 0
    for _, e in ipairs(d.e) do H = H + e.h end
    local w = max(d.B * 1.6, 0.6 * (H + d.Df))
    g:mundo(-w / 2, w / 2, -d.Df - H, 0, { 2, 2, 26, 2 })
    g:rect(-99 * w, -d.Df, 99 * w, 0, G.SUELO[1])
    local z = d.Df
    for i, e in ipairs(d.e) do
      g:rect(-99 * w, -z - e.h, 99 * w, -z, G.SUELO[i % 6 + 1]); g:letra(7); g:txtp("Es " .. U.n("mod", e.E), g.x + 3, g:py(-z - e.h / 2) - 5); z = z + e.h
    end
    g:terreno(-99 * w, 99 * w, 0)
    local s = 0.12 * d.B
    g:rect(-s, -d.Df, s, 0.1 * d.B, G.CONC); g:rect(-d.B / 2, -d.Df, d.B / 2, -d.Df + max(0.15 * d.B, 0.1), G.CONC, G.NEGRO)
    g:flechap(g:px(0), g:py(0.1 * d.B) - 18, g:px(0), g:py(0.1 * d.B), G.NARANJA, 5)
    if v and v.Iz then
      local k = 0.35 * w / v.Izp
      local p = { 0, -d.Df }
      for _, q in ipairs(v.Iz) do p[#p + 1] = q[2] * k; p[#p + 1] = -d.Df - q[1] end
      g:linea(p, G.ROJO, true)
    end
  end,
  calc = function(d, r)
    local B, L = min(d.B, d.L), max(d.B, d.L)
    local s0, P = d.g * d.Df, function(v) return U.n("pres", v) end
    local ql = d.q - s0
    M.exige(ql > 0, "La presión neta q - γ·Df debe ser mayor que 0.")
    r:tit("Presión neta")
    r:ec("σ'0", "γ·Df", U.n("peso", d.g) .. "·" .. U.n("long", d.Df), s0, "pres")
    r:ec("Δq", "q - σ'0", P(d.q) .. " - " .. P(s0), ql, "pres")
    local H = 0
    for _, e in ipairs(d.e) do H = H + e.h end
    if d.met == 1 then
      local lb = min(L / B, 10)
      local I0 = min(0.2, 0.1 + 0.0111 * (lb - 1))
      local zp = B * min(1, 0.5 + 0.0555 * (lb - 1))
      local z2 = B * min(4, 2 + 0.222 * (lb - 1))
      local sz = s0 + d.g2 * zp
      local Ip = 0.5 + 0.1 * sqrt(ql / sz)
      r:tit("Diagrama de influencia (Schmertmann, 1978)")
      r:ec("Iz en la base", "0.1 + 0.0111(L/B - 1) ≤ 0.2", "L/B = " .. U.num(L / B), I0)
      r:ec("zp", "B[0.5 + 0.0555(L/B - 1)] ≤ B", nil, zp, "long")
      r:ec("z2", "B[2 + 0.222(L/B - 1)] ≤ 4B", nil, z2, "long")
      r:ec("σ'zp", "σ'0 + γ'·zp", P(s0) .. " + " .. U.n("peso", d.g2) .. "·" .. U.n("long", zp), sz, "pres")
      r:ec("Izp", "0.5 + 0.1√(Δq/σ'zp)", "0.5 + 0.1√(" .. P(ql) .. "/" .. P(sz) .. ")", Ip)
      local function Iz(z) if z <= zp then return I0 + (Ip - I0) * z / zp elseif z < z2 then return Ip * (z2 - z) / (z2 - zp) end; return 0 end
      local C1 = max(0.5, 1 - 0.5 * s0 / ql)
      local C2 = d.t > 0.1 and 1 + 0.2 * M.log10(d.t / 0.1) or 1
      r:tit("Correcciones")
      r:ec("C1", "1 - 0.5σ'0/Δq ≥ 0.5", "1 - 0.5·" .. P(s0) .. "/" .. P(ql), C1)
      r:ec("C2", "1 + 0.2 log(t/0.1)", d.t > 0.1 and "1 + 0.2 log(" .. U.num(d.t) .. "/0.1)" or "sin flujo plástico", C2)
      -- cada subcapa se corta en zp y z2; en cada trozo Iz es lineal
      local T, sum, z = {}, 0, 0
      for i, e in ipairs(d.e) do
        local cor, ar = { z, z + e.h }, 0
        if zp > z and zp < z + e.h then table.insert(cor, #cor, zp) end
        if z2 > z and z2 < z + e.h then table.insert(cor, #cor, z2) end
        for k = 1, #cor - 1 do ar = ar + (Iz(cor[k]) + Iz(cor[k + 1] - 1e-12)) / 2 * (cor[k + 1] - cor[k]) end
        sum = sum + ar / e.E
        T[i] = { i, U.n("long", e.h), U.n("long", z + e.h / 2), U.n("mod", e.E), U.num(ar / e.h), U.n("desp", C1 * C2 * ql * ar / e.E) }
        z = z + e.h
      end
      local S = C1 * C2 * ql * sum
      r:tit("Suma por subcapas")
      r:tabla({ "N.º", "Δz (" .. U.et("long") .. ")", "z", "Es (" .. U.et("mod") .. ")", "Iz medio", "S (" .. U.et("desp") .. ")" }, T, "m")
      r:ec("S", "C1·C2·Δq·Σ(Iz·Δz/Es)", U.num(C1) .. "·" .. U.num(C2) .. "·Δq·Σ", S, "desp")
      r:sec("Schmertmann"); r:dato("S", S, "desp", "en t = " .. U.t("ano", d.t)); r:dato("S sin flujo", S / C2, "desp"); r:dato("C1", C1); r:dato("C2", C2); r:dato("Izp", Ip); r:dato("zp", zp, "long"); r:dato("z2", z2, "long")
      r:tabla({ "N.º", "Δz (" .. U.et("long") .. ")", "z", "Es (" .. U.et("mod") .. ")", "Iz medio", "S (" .. U.et("desp") .. ")" }, T, "r")
      if H < z2 - 1e-6 then r:cumple("las subcapas llegan a z2 = " .. U.t("long", z2) .. " (hay " .. U.t("long", H) .. ")", false) else r:cumple("las subcapas cubren z2", true) end
      r:titular("S = " .. U.t("desp", S))
      r.v = { Iz = { { 0, I0 }, { zp, Ip }, { z2, 0 } }, Izp = Ip, S = S }
    else
      local he, se = 0, 0
      for _, e in ipairs(d.e) do he = he + e.h; se = se + e.h * e.E end
      local Es = se / he
      local cen = d.pto ~= 2
      local m, n, al = L / B, cen and H / (B / 2) or H / B, cen and 4 or 1
      local F1, F2 = K.steinbrenner(m, n)
      local Is = F1 + (1 - 2 * d.nu) / (1 - d.nu) * F2
      local Bp = cen and B / 2 or B
      local S = ql * al * Bp * (1 - d.nu ^ 2) / Es * Is * d.If
      r:tit("Teoría elástica")
      r:ec("Es", "Σ(Es·Δz)/H", nil, Es, "mod")
      r:ec("m'", "L/B", nil, m); r:ec("n'", cen and "H/(B/2)" or "H/B", nil, n)
      r:ec("F1", "(A0 + A1)/π", nil, F1); r:ec("F2", "n'/(2π)·atan(A2)", nil, F2)
      r:ec("Is", "F1 + (1 - 2μ)/(1 - μ)·F2", U.num(F1) .. " + " .. U.num((1 - 2 * d.nu) / (1 - d.nu)) .. "·" .. U.num(F2), Is)
      r:ec("S", "Δq·α·B'(1 - μ²)/Es·Is·If", P(ql) .. "·" .. al .. "·" .. U.n("long", Bp) .. "·(1 - " .. U.num(d.nu) .. "²)/" .. U.n("mod", Es) .. " " .. U.et("mod") .. "·" .. U.num(Is) .. "·" .. U.num(d.If), S, "desp")
      if d.pto == 3 then S = 0.93 * S; r:ec("S rígida", "0.93·S centro", nil, S, "desp") end
      r:sec("Teoría elástica"); r:dato("S", S, "desp", ({ "centro, flexible", "esquina, flexible", "zapata rígida" })[d.pto]); r:dato("Es promedio", Es, "mod"); r:dato("F1", F1); r:dato("F2", F2); r:dato("Is", Is)
      r:titular("S = " .. U.t("desp", S))
      r.v = { S = S }
    end
  end,
  vistas = { { "Zapata y diagrama Iz", function(g, d, v) require("mod.co5").modelo(g, d, v) end } },
}
