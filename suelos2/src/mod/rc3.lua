-- mod/rc3.lua - Compresión no confinada.
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
return {
  cod = "RC3", nom = "Compresión no confinada", que = "qu, cu, E50, Ei, sensibilidad",
  datos = {
    { "D", "Diámetro", "lab", 0.036, pos = true }, { "L", "Altura", "lab", 0.072, pos = true },
    { "t", "Lecturas", min = 3, max = 30, tabla = { { "d", "ΔL", "lab", 0.001, min = 0, desc = "Acortamiento" }, { "P", "Carga P", "flab", 0.05, min = 0 } },
      filas = { { 0, 0 }, { 0.0004, 0.028 }, { 0.0008, 0.052 }, { 0.0016, 0.088 }, { 0.0024, 0.111 }, { 0.0036, 0.133 }, { 0.0048, 0.144 }, { 0.006, 0.149 }, { 0.0072, 0.146 }, { 0.0084, 0.135 } } },
    { "lim", "Límite de ε", "pct", 15, pos = true, max = 40, desc = "Si no hay pico, qu se toma a esta deformación" },
    { "qr", "qu remoldeada", "pres", 40, min = 0, desc = "Para la sensibilidad; 0 si no se midió" },
  },
  calc = function(d, r)
    local A0 = math.pi * d.D ^ 2 / 4
    local e, s, T = {}, {}, {}
    for i, f in ipairs(d.t) do
      e[i] = f.d / d.L
      M.exige(e[i] < 1, "El acortamiento no puede superar la altura.")
      M.exige(i == 1 or e[i] > e[i - 1], "Las lecturas de ΔL deben crecer.")
      local A = A0 / (1 - e[i])
      s[i] = f.P / A
      T[i] = { U.n("lab", f.d), U.num(100 * e[i]), U.n("alab", A), U.n("pres", s[i]) }
    end
    if e[1] > 0 then table.insert(e, 1, 0); table.insert(s, 1, 0) end
    local qu, eu, im = 0, 0, 1
    for i = 1, #e do if e[i] <= d.lim / 100 + 1e-12 and s[i] > qu then qu, eu, im = s[i], e[i], i end end
    if e[#e] > d.lim / 100 then local v = M.interp(e, s, d.lim / 100); if v > qu then qu, eu = v, d.lim / 100 end end
    M.exige(qu > 0, "La carga máxima es 0.")
    r:tit("Área corregida y esfuerzo")
    r:ec("A0", "πD²/4", nil, A0, "alab"); r:ec("ε", "ΔL/L0"); r:ec("A", "A0/(1 - ε)"); r:ec("σ", "P/A")
    local k = math.max(1, im)
    local f = d.t[math.min(#d.t, k)]
    r:txt("En la lectura " .. k .. ": ε = " .. U.n("lab", f.d) .. "/" .. U.n("lab", d.L) .. " = " .. U.num(100 * f.d / d.L) .. "%, σ = " .. U.n("flab", f.P) .. " " .. U.et("flab") .. "/" .. U.n("alab", A0 / (1 - f.d / d.L)) .. " " .. U.et("alab") .. ".")
    r:tit("Resistencia")
    r:ec("qu", "σ máximo (ε ≤ " .. U.num(d.lim) .. "%)", nil, qu, "pres")
    r:ec("cu", "qu/2", U.n("pres", qu) .. "/2", qu / 2, "pres")
    -- E50: secante a qu/2 en la rama de subida
    local e50
    for i = 2, #e do if s[i] >= qu / 2 then e50 = e[i - 1] + (e[i] - e[i - 1]) * (qu / 2 - s[i - 1]) / (s[i] - s[i - 1]); break end end
    local E50 = qu / 2 / e50
    local Ei = s[2] / e[2]
    r:tit("Módulos")
    r:ec("ε50", "ε en qu/2", nil, 100 * e50, "pct"); r:ec("E50", "(qu/2)/ε50", nil, E50, "mod"); r:ec("Ei", "primera secante σ1/ε1", nil, Ei, "mod")
    local con = qu < 25 and "muy blanda" or qu < 50 and "blanda" or qu < 100 and "media" or qu < 200 and "firme" or qu < 400 and "muy firme" or "dura"
    r:sec("Resistencia"); r:dato("qu", qu, "pres"); r:dato("cu", qu / 2, "pres"); r:dato("ε en qu", 100 * eu, "pct"); r:dato("Consistencia", con)
    r:sec("Deformabilidad"); r:dato("E50", E50, "mod"); r:dato("Ei", Ei, "mod")
    if d.qr > 0 then
      local st = qu / d.qr
      local cl = st < 1.5 and "insensible" or st <= 2 and "poco sensible" or st <= 4 and "sensibilidad media" or st <= 8 and "muy sensible" or "rápida (quick)"
      r:tit("Sensibilidad"); r:ec("St", "qu/qu remoldeada", U.n("pres", qu) .. "/" .. U.n("pres", d.qr), st)
      r:sec("Sensibilidad"); r:dato("St", st, nil, cl)
    end
    r:tabla({ "ΔL (" .. U.et("lab") .. ")", "ε (%)", "A (" .. U.et("alab") .. ")", "σ (" .. U.et("pres") .. ")" }, T)
    r:titular("qu = " .. U.t("pres", qu))
    r.v = { e = e, s = s, qu = qu, eu = eu, e50 = e50 }
  end,
  vistas = {
    { "Curva esfuerzo-deformación", function(g, d, v)
      local x, y = {}, {}
      for i = 1, #v.e do x[i], y[i] = 100 * v.e[i], U.val("pres", v.s[i]) end
      local q = U.val("pres", v.qu)
      g:xy({ s = { { x = x, y = y, pts = true }, { x = { 0, 200 * v.e50 }, y = { 0, q }, c = G.MORADO, nom = "E50", raya = true, fuera = true } }, x0 = 0, y0 = 0,
        marcas = { { 100 * v.eu, q, "qu = " .. U.num(q) }, { 100 * v.e50, q / 2, "qu/2", G.MORADO } }, ex = "ε (%)", ey = "σ (" .. U.et("pres") .. ")", nx = "ε", ny = "σ" })
    end },
    { "Círculo de Mohr de qu", function(g, d, v)
      require("mod.rc1").K.dibujar(g, { { v.qu / 2, v.qu / 2, G.AZUL, "qu" } }, { { v.qu / 2, 0, G.ROJO, "cu = qu/2" } }, { { v.qu / 2, v.qu / 2, "cu" } }, "σ", true)
    end },
  },
}
