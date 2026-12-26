-- mod/ca3.lua - Perfil de flujo en un canal por tramos, con compuerta, cambios de pendiente y resalto.
local M = require("core.mate")
local C = require("core.canal")
local U = require("ui.unidades")
local G = require("ui.graf")
local S = require("mod.ca1").S
return {
  cod = "CA3", nom = "Perfil de flujo por tramos", que = "Compuerta, cambio de pendiente, resalto y remanso",
  datos = S.une(S.une({ { "Q", "Caudal", "caudal", 6, pos = true } }, S.datos(1)), { { "tr", "Tramos", tabla = { { "L", "Largo", "long", 100, pos = true }, { "S", "S0", nil, 0.001, min = -0.5, max = 0.5 }, { "n", "n", nil, 0.015, pos = true } }, filas = { { 60, 0.001, 0.014 }, { 300, 0.002, 0.014 } }, max = 8 },
    { "u", "Aguas arriba", { "Compuerta", "Tirante dado", "Libre" }, 1, desc = "Libre: sin control, el flujo lo fija el canal" }, { "a", "Abertura", "long", 0.4, pos = true, si = function(d) return d.u == 1 end }, { "Cc", "Contracción Cc", nil, 0.61, pos = true, max = 1, si = function(d) return d.u == 1 end }, { "yu", "Tirante inicial", "long", 0.5, pos = true, si = function(d) return d.u == 2 end },
    { "w", "Aguas abajo", { "Tirante dado", "Caída libre", "Canal largo" }, 1, desc = "Canal largo: tirante normal del último tramo" }, { "yd", "Tirante final", "long", 1.3, pos = true, si = function(d) return d.w == 1 end } }),
  modelo = function(g, d)
    local x, z, p = 0, 0, { 0, 0 }
    for _, t in ipairs(d.tr) do x, z = x + t.L, z - t.S * t.L; p[#p + 1] = x; p[#p + 1] = z end
    local e, mx, mn = 0, 0, 0
    for i = 2, #p, 2 do mx, mn = math.max(mx, p[i]), math.min(mn, p[i]) end
    local q = {}; e = math.max(mx - mn, 1e-3)
    for i = 1, #p, 2 do q[i] = p[i] / x * 10; q[i + 1] = (p[i + 1] - mn) / e * 1.6 end
    g:mundo(0, 10, -2, 6); g:linea(q, G.NEGRO, true); local a = q[2]
    if d.u == 1 then g:rect(0.3, a + 0.7, 0.6, a + 4, G.GRIS); g:txt("compuerta", 1, a + 3.4) end
    g:letra(7); for i = 1, #q - 2, 2 do g:txt("S=" .. U.num(d.tr[(i + 1) / 2].S, 2), (q[i] + q[i + 2]) / 2, (q[i + 1] + q[i + 3]) / 2, G.AZUL, "c", 0, 4) end
  end,
  calc = function(d, r, paso)
    local c = d
    local yc = M.exige(C.critico(c, d.Q), "El caudal no cabe en la sección.")
    r:ec("yc", "Q²·T/(g·A³) = 1", nil, yc, "long")
    local yu, y0
    if d.u == 1 then
      yu = d.Cc * d.a; r:tit("Compuerta"); r:ec("y vena", "Cc·a", nil, yu, "long")
      M.exige(yu < yc, "Con esa abertura la compuerta no controla: la vena contraída supera el tirante crítico (" .. U.t("long", yc) .. ").")
      y0 = M.exige(C.alterno(c, d.Q, yu), "El agua antes de la compuerta no cabe en el conducto."); r:ec("y antes", "igual energía que la vena", nil, y0, "long")
    elseif d.u == 2 then yu = d.yu end
    local ul = d.tr[#d.tr]
    local yn = {}
    for i, t in ipairs(d.tr) do yn[i] = C.normal(c, d.Q, t.S, t.n, 1) end
    local yd
    if d.w == 1 then yd = d.yd elseif d.w == 3 then yd = M.exige(yn[#yn], "Con esa pendiente el último tramo no tiene tirante normal.") end
    M.exige(c.t ~= 4 or not yd or yd < c.D, "El tirante final debe ser menor que el diámetro.")
    local p = C.perfil(c, d.Q, d.tr, yu, yd, paso)
    r:tit("Método"); r:txt("Se integra dE/dx = S0 - Sf con el método del paso estándar: la rama subcrítica desde aguas abajo y la supercrítica desde aguas arriba. En cada sección manda la de mayor fuerza específica M = Q²/(g·A) + ȳ·A; donde cambia de supercrítica a subcrítica está el resalto.")
    local T, x0 = {}, 0
    for i, t in ipairs(d.tr) do
      local cl, ant = {}, nil
      for k = 1, #p.X do if p.X[k] > x0 + 1e-6 and p.X[k] < x0 + t.L - 1e-6 then local q = C.clase(p.y[k], yn[i], yc, t.S); if q ~= ant then if #cl < 4 then cl[#cl + 1] = q end; ant = q end end end
      T[i] = { i, U.num(t.S), yn[i] and U.n("long", yn[i]) or "-", yn[i] and (yn[i] > yc and "suave" or "fuerte") or t.S == 0 and "horizontal" or "adversa", table.concat(cl, ", ") }; x0 = x0 + t.L
    end
    r:sec("Tirantes"); r:dato("yc", yc, "long"); if y0 then r:dato("Antes de compuerta", y0, "long"); r:dato("Vena contraída", yu, "long") end; r:dato("Al final", p.y[#p.y], "long")
    r:tabla({ "Tramo", "S0", "yn (" .. U.et("long") .. ")", "Pendiente", "Perfil" }, T)
    r:sec("Resaltos"); if #p.res == 0 then r:nota("No se forma resalto dentro del canal.") end
    for i, s in ipairs(p.res) do r:dato("En x", s.x, "long"); r:dato("y1", s.y1, "long"); r:dato("y2", s.y2, "long"); r:dato("Fr1", C.Fr(c, d.Q, s.y1)); r:dato("ΔE", C.E(c, d.Q, s.y1) - C.E(c, d.Q, s.y2), "long") end
    if d.u == 1 and not p.sup[1] then r:nota("El remanso llega hasta la compuerta: descarga ahogada. El tirante antes de ella será mayor que el mostrado.") end
    if d.w == 1 and p.sup[#p.y] and math.abs(p.y[#p.y] - d.yd) > 1e-3 then r:nota("El flujo llega supercrítico al final: el tirante de salida escrito no gobierna.") elseif d.w == 1 and d.yd < yc then r:nota("El tirante final es menor que el crítico: al final hay tirante crítico.") end
    local F = {}
    for k = 1, #p.X, math.max(1, math.floor(#p.X / 24)) do local y = p.y[k]; F[#F + 1] = { U.n("long", p.X[k]), U.n("long", p.Z[k]), U.n("long", y), U.n("vel", d.Q / C.geo(c, y), 3), U.num(C.Fr(c, d.Q, y), 3), U.n("long", p.Z[k] + C.E(c, d.Q, y)) } end
    r:sec("Perfil"); r:tabla({ "x", "z", "y", "V", "Fr", "Energía" }, F)
    r:titular(#p.res > 0 and "Resalto en x = " .. U.t("long", p.res[1].x) or "Sin resalto"); p.yn, p.y0 = yn, y0; r.v = p
  end,
  vistas = { { "Perfil del agua", function(g, d, v)
    local x, z, a, c, e, n = {}, {}, {}, {}, {}, {}
    local i0, x0 = 1, 0
    for k = 1, #v.X do x[k] = U.val("long", v.X[k]); z[k] = U.val("long", v.Z[k]); a[k] = U.val("long", v.Z[k] + v.y[k]); c[k] = U.val("long", v.Z[k] + v.yc); e[k] = U.val("long", v.Z[k] + C.E(d, d.Q, v.y[k])) end
    local s = { { x = x, y = a, nom = "agua" }, { x = x, y = z, nom = "fondo", c = G.NEGRO }, { x = x, y = c, nom = "yc", c = G.ROJO, raya = true }, { x = x, y = e, nom = "energía", c = G.NARANJA } }
    for i, t in ipairs(d.tr) do if v.yn[i] then local xx, yy = {}, {}; for k = 1, #v.X do if v.X[k] >= x0 - 1e-6 and v.X[k] <= x0 + t.L + 1e-6 then xx[#xx + 1] = x[k]; yy[#yy + 1] = U.val("long", v.Z[k] + v.yn[i]) end end; s[#s + 1] = { x = xx, y = yy, c = G.VERDE, raya = true, nom = i == 1 and "yn" or nil } end; x0 = x0 + t.L end
    local mk = {}; for i, q in ipairs(v.res) do mk[i] = { U.val("long", q.x), U.val("long", v.Z[q.i] + q.y2), "resalto" } end
    g:xy({ s = s, marcas = mk, ex = "x (" .. U.et("long") .. ")", ey = "z (" .. U.et("long") .. ")", nx = "x", ny = "nivel" })
  end }, { "Número de Froude", function(g, d, v) local x, y = {}, {}; for k = 1, #v.X do x[k] = U.val("long", v.X[k]); y[k] = C.Fr(d, d.Q, v.y[k]) end; g:xy({ s = { { x = x, y = y } }, y0 = 0, ex = "x (" .. U.et("long") .. ")", ey = "Fr", nx = "x", ny = "Fr" }) end } },
}
