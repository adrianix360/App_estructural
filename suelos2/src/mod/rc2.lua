-- mod/rc2.lua - Corte directo.
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
return {
  cod = "RC2", nom = "Corte directo", que = "c y φ de pico y residual",
  datos = {
    { "ent", "Datos como", { "Fuerzas N y T", "Esfuerzos σ y τ" }, 1 },
    { "sec", "Caja", { "Cuadrada", "Circular" }, 1, si = function(d) return d.ent == 1 end },
    { "b", "Lado o diámetro", "lab", 0.06, pos = true, si = function(d) return d.ent == 1 end },
    { "n", "Fuerzas", min = 2, max = 12, si = function(d) return d.ent == 1 end, tabla = { { "n", "N", "flab", 0.2, pos = true }, { "p", "T pico", "flab", 0.1, min = 0 }, { "r", "T residual", "flab", 0, min = 0, desc = "0 si no se midió" } },
      filas = { { 0.18, 0.118, 0.092 }, { 0.36, 0.215, 0.18 }, { 0.72, 0.415, 0.362 } } },
    { "s", "Esfuerzos", min = 2, max = 12, si = function(d) return d.ent == 2 end, tabla = { { "n", "σ", "pres", 100, pos = true }, { "p", "τ pico", "pres", 60, min = 0 }, { "r", "τ residual", "pres", 0, min = 0, desc = "0 si no se midió" } },
      filas = { { 50, 33, 26 }, { 100, 60, 50 }, { 200, 115, 101 } } },
    { "c0", "Cohesión", { "De la regresión", "c = 0 (arena)" }, 1 },
    { "sv", "σ' de consulta", "pres", 80, min = 0, desc = "Para dar la resistencia en ese esfuerzo" },
  },
  calc = function(d, r)
    local s, p, q = {}, {}, {}
    local x2 = {}
    if d.ent == 1 then
      local A = d.sec == 1 and d.b ^ 2 or math.pi * d.b ^ 2 / 4
      r:tit("Área de la caja")
      r:ec("A", d.sec == 1 and "b²" or "πD²/4", nil, A, "alab")
      local f1 = d.n[1]
      r:ec("σ", "N/A", U.n("flab", f1.n) .. "/" .. U.n("alab", A) .. " (primer ensayo)", f1.n / A, "pres")
      for i, f in ipairs(d.n) do s[i], p[i] = f.n / A, f.p / A; if f.r > 0 then x2[#x2 + 1], q[#q + 1] = f.n / A, f.r / A end end
    else for i, f in ipairs(d.s) do s[i], p[i] = f.n, f.p; if f.r > 0 then x2[#x2 + 1], q[#q + 1] = f.n, f.r end end end
    local cero = d.c0 == 2
    local function env(x, y, nom, let)
      local a, b, r2 = M.recta(x, y, cero)
      M.exige(a, "Los ensayos deben tener esfuerzos normales distintos.")
      M.exige(b > 0, "La resistencia " .. nom .. " no crece con σ.")
      local aju = a < 0
      if aju then a, b, r2 = M.recta(x, y, true) end
      local f = math.atan(b) / M.RAD
      r:tit("Envolvente " .. nom)
      if aju then r:txt("La regresión da c negativa; se toma c = 0.") end
      if cero or aju then r:ec("tan φ", "Σστ/Σσ²", nil, b) else r:ec("tan φ", "(nΣστ - ΣσΣτ)/(nΣσ² - (Σσ)²)", nil, b); r:ec("c", "τ prom - tan φ·σ prom", nil, a, "pres") end
      r:ec("φ", "atan(" .. U.num(b) .. ")", nil, f, "ang")
      r:sec("Resistencia " .. nom)
      r:dato("c" .. let, a, "pres"); r:dato("φ" .. let, f, "ang"); if not (cero or aju) then r:dato("r²", r2) end
      r:dato("τ en consulta", a + b * d.sv, "pres", "σ' = " .. U.t("pres", d.sv))
      return { a, f }
    end
    local e1 = env(s, p, "de pico", "")
    local e2 = #q >= 2 and env(x2, q, "residual", "r") or nil
    if e2 then r:dato("τres/τpico", (e2[1] + math.tan(e2[2] * M.RAD) * d.sv) / math.max(1e-9, e1[1] + math.tan(e1[2] * M.RAD) * d.sv)) end
    local T = {}
    for i = 1, #s do T[i] = { i, U.n("pres", s[i]), U.n("pres", p[i]), U.n("pres", e1[1] + math.tan(e1[2] * M.RAD) * s[i]) } end
    r:tabla({ "N.º", "σ (" .. U.et("pres") .. ")", "τ pico", "τ ajuste" }, T)
    r:titular("φ = " .. U.num(e1[2]) .. "°, c = " .. U.t("pres", e1[1], 3))
    r.v = { s = s, p = p, x2 = x2, q = q, e1 = e1, e2 = e2 }
  end,
  vistas = { { "Envolventes de resistencia", function(g, d, v)
    local k = U.val("pres", 1)
    local function esc(t) local n = {}; for i = 1, #t do n[i] = t[i] * k end; return n end
    local xm = 0
    for _, q in ipairs(v.s) do xm = math.max(xm, q) end
    xm = 1.15 * xm
    local function rec(e, c, nom) return { x = { 0, xm * k }, y = { e[1] * k, (e[1] + math.tan(e[2] * M.RAD) * xm) * k }, c = c, nom = nom } end
    local s = { rec(v.e1, G.AZUL, "pico"), { x = esc(v.s), y = esc(v.p), linea = false, pts = true, c = G.AZUL } }
    if v.e2 then s[3] = rec(v.e2, G.ROJO, "residual"); s[4] = { x = esc(v.x2), y = esc(v.q), linea = false, pts = true, c = G.ROJO } end
    g:xy({ s = s, x0 = 0, y0 = 0, ex = "σ (" .. U.et("pres") .. ")", ey = "τ (" .. U.et("pres") .. ")", nx = "σ", ny = "τ" })
  end } },
}
