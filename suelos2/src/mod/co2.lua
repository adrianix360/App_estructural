-- mod/co2.lua - Velocidad de consolidación: Casagrande (log t) y Taylor (raíz de t).
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local L10, sqrt, min, max = M.log10, math.sqrt, math.min, math.max
return {
  cod = "CO2", nom = "Velocidad de consolidación", que = "cv por log t y √t, Cα, k",
  datos = {
    { "H", "Altura promedio", "lab", 0.02, pos = true, desc = "Altura media de la muestra durante el incremento" },
    { "dr", "Drenaje", { "Doble", "Simple" }, 1 },
    { "t", "Lecturas", min = 6, max = 30, tabla = { { "t", "t", "min", 1, min = 0 }, { "d", "Lectura d", "lab", 0.001, desc = "Deformación (creciente)" } },
      filas = { { 0.1, 0.000164 }, { 0.25, 0.000171 }, { 0.5, 0.000176 }, { 1, 0.000191 }, { 2, 0.00021 }, { 4, 0.000238 }, { 8, 0.000275 }, { 15, 0.000312 }, { 30, 0.000348 }, { 60, 0.000374 }, { 120, 0.00039 }, { 240, 0.000401 }, { 480, 0.000407 }, { 1440, 0.000415 } } },
    { "a1", "t1 (parábola)", { "Automático", "Dado" }, 1 },
    { "t1", "t1", "min", 0.25, pos = true, desc = "Con t1 y 4·t1 se halla d0", si = function(d) return d.a1 == 2 end },
    { "nf", "Puntos recta final", nil, 3, min = 2, max = 6, desc = "Compresión secundaria en log t" },
    { "nr", "Puntos recta √t", nil, 0, min = 0, max = 12, desc = "0: automático" },
    { "mv", "mv del incremento", "mv", 0.0005, min = 0, desc = "Para k; 0 si no se conoce" },
  },
  calc = function(d, r)
    local t, y = {}, {}
    local ini
    for _, f in ipairs(d.t) do
      if f.t == 0 then ini = f.d else t[#t + 1], y[#y + 1] = f.t, f.d end
    end
    local n = #t
    M.exige(n >= 5, "Hacen falta al menos 5 lecturas con t mayor que 0.")
    for i = 2, n do M.exige(t[i] > t[i - 1], "Los tiempos deben ir en orden creciente."); M.exige(y[i] >= y[i - 1], "La deformación debe crecer con el tiempo (lectura " .. i .. ").") end
    M.exige(y[n] > y[1], "La deformación no cambia.")
    local lt = {}
    for i = 1, n do lt[i] = L10(t[i]) end
    local Hdr = d.dr == 1 and d.H / 2 or d.H
    r:tit("Trayectoria de drenaje")
    r:ec("Hdr", d.dr == 1 and "H/2" or "H", nil, Hdr, "lab")
    -- Casagrande
    local nf = min(math.floor(d.nf + 0.5), n - 3)
    local fx, fy = {}, {}
    for i = n - nf + 1, n do fx[#fx + 1], fy[#fy + 1] = lt[i], y[i] end
    local af, bf = M.recta(fx, fy)
    -- tangente de mayor pendiente, con tres puntos seguidos
    local at, bt, bm = nil, nil, -1
    for i = 2, n - 1 do
      local a, b = M.recta({ lt[i - 1], lt[i], lt[i + 1] }, { y[i - 1], y[i], y[i + 1] })
      if b > bm then bm, at, bt = b, a, b end
    end
    M.exige(bt > bf * 1.05, "La curva log t no muestra el quiebre entre consolidación primaria y secundaria.")
    local x100 = (af - at) / (bt - bf)
    local d100 = at + bt * x100
    local t1 = d.a1 == 2 and d.t1 or t[1]
    M.exige(t1 >= t[1] and 4 * t1 <= t[n], "t1 y 4·t1 deben quedar dentro de las lecturas.")
    local ya, yb = M.interp(lt, y, L10(t1)), M.interp(lt, y, L10(4 * t1))
    local d0 = 2 * ya - yb
    local d50 = (d0 + d100) / 2
    local x50 = M.raiz(function(x) return M.interp(lt, y, x) - d50 end, lt[1], lt[n])
    M.exige(x50, "d50 queda fuera de las lecturas: cambie t1 o los puntos de la recta final.")
    local t50 = 10 ^ x50
    local cvc = 0.197 * Hdr ^ 2 / (t50 / 1440)
    local l = function(v) return U.n("lab", v) end
    r:tit("Casagrande (log t)")
    r:ec("d0", "2·d(t1) - d(4t1)", "2·" .. l(ya) .. " - " .. l(yb), d0, "lab")
    r:ec("d100", "cruce de la tangente y la recta final", nil, d100, "lab")
    r:ec("d50", "(d0 + d100)/2", "(" .. l(d0) .. " + " .. l(d100) .. ")/2", d50, "lab")
    r:ec("t50", "de la curva en d50", nil, t50, "min")
    r:ec("cv", "0.197·Hdr²/t50", "0.197·" .. l(Hdr) .. "²/" .. U.num(t50) .. " (con cambio de unidades)", cvc, "cv")
    local Ca = bf / d.H
    r:ec("Cαε", "Δd/(H·Δlog t)", l(bf) .. "/" .. l(d.H), Ca)
    -- Taylor
    local s = {}
    for i = 1, n do s[i] = sqrt(t[i]) end
    local nr, ar, br = math.floor(d.nr + 0.5), nil, nil
    if nr >= 2 then
      local a, b = {}, {}
      for i = 1, min(nr, n - 1) do a[i], b[i] = s[i], y[i] end
      ar, br = M.recta(a, b)
    else                                                -- tramo recto: la mayor cantidad de puntos con r² alto antes de d50
      local mej = -1
      for i0 = 1, 2 do
        local a, b = {}, {}
        for i = i0, n - 2 do
          a[#a + 1], b[#b + 1] = s[i], y[i]
          if #a >= 3 and y[i] <= d0 + 0.62 * (d100 - d0) then
            local p, q, r2 = M.recta(a, b)
            local v = r2 + 0.004 * #a
            if r2 > 0.985 and v > mej then mej, ar, br, nr = v, p, q, #a end
          end
        end
      end
      if not ar then
        ar, br = M.recta({ s[1], s[2], s[3] }, { y[1], y[2], y[3] }); nr = 3
      end
    end
    local cvt, t90, d90, dt100
    if br and br > 0 then
      local b2 = br / 1.15
      -- primer cruce: la curva queda por debajo de la recta corrida (en deformación)
      local function h(x) return M.interp(s, y, x) - (ar + b2 * x) end
      local x
      for i = 2, n do
        if h(s[i - 1]) > 0 and h(s[i]) <= 0 then x = M.raiz(h, s[i - 1], s[i]); break end
      end
      if x then
        t90, d90 = x * x, ar + b2 * x
        dt100 = ar + (d90 - ar) / 0.9
        cvt = 0.848 * Hdr ^ 2 / (t90 / 1440)
      end
    end
    r:tit("Taylor (√t)")
    if cvt then
      r:ec("Recta inicial", "d = d0 + m√t, " .. nr .. " puntos", "d0 = " .. l(ar) .. ", m = " .. l(br), nil)
      r:ec("Segunda recta", "abscisas 1.15 veces mayores", "m/1.15", br / 1.15, "lab")
      r:ec("t90", "cruce con la curva: (√t90)²", U.num(sqrt(t90)) .. "²", t90, "min")
      r:ec("d90", "lectura en t90", nil, d90, "lab")
      r:ec("d100", "d0 + (d90 - d0)/0.9", nil, dt100, "lab")
      r:ec("cv", "0.848·Hdr²/t90", "0.848·" .. l(Hdr) .. "²/" .. U.num(t90) .. " (con cambio de unidades)", cvt, "cv")
    else r:txt("La recta corrida 1.15 no cruza la curva: cambie los puntos de la recta √t.") end
    r:sec("Casagrande (log t)")
    r:dato("cv", cvc, "cv"); r:dato("t50", t50, "min"); r:dato("d0", d0, "lab"); r:dato("d50", d50, "lab"); r:dato("d100", d100, "lab")
    r:dato("Cαε", Ca, nil, "secundaria, por ciclo de log t")
    r:sec("Taylor (√t)")
    if cvt then r:dato("cv", cvt, "cv"); r:dato("t90", t90, "min"); r:dato("d0", ar, "lab"); r:dato("d90", d90, "lab"); r:dato("d100", dt100, "lab")
    else r:nota("Sin resultado: cambie los puntos de la recta √t.") end
    if d.mv > 0 then
      local gw = U.gw()
      r:tit("Permeabilidad")
      local k = cvc * d.mv * gw
      r:ec("k", "cv·mv·γw", "con cv de Casagrande", k, "perm")
      r:sec("Permeabilidad"); r:dato("k (log t)", k, "perm")
      if cvt then r:dato("k (√t)", cvt * d.mv * gw, "perm") end
    end
    r:titular("cv = " .. U.t("cv", cvc))
    r.v = { t = t, y = y, s = s, af = af, bf = bf, at = at, bt = bt, x100 = x100, d0 = d0, d50 = d50, d100 = d100, t50 = t50, ar = ar, br = br, t90 = t90, d90 = d90, ini = ini, cvc = cvc, cvt = cvt }
  end,
  vistas = {
    { "Deformación-log t", function(g, d, v)
      local k, y = U.val("lab", 1), {}
      for i = 1, #v.y do y[i] = v.y[i] * k end
      local n = #v.t
      local a, b = v.t[1], v.t[n]
      local function hz(q) return { x = { a, b }, y = { q * k, q * k }, c = G.ROJO, raya = true } end
      local ta = 10 ^ ((v.d0 - v.at) / v.bt)
      local tb = 10 ^ ((v.d100 + 0.12 * (v.d100 - v.d0) - v.at) / v.bt)
      g:xy({ s = { { x = v.t, y = y, pts = true, nom = "lecturas" }, hz(v.d0), hz(v.d50), hz(v.d100),
        { x = { max(ta, a), tb }, y = { (v.at + v.bt * M.log10(max(ta, a))) * k, (v.at + v.bt * M.log10(tb)) * k }, c = G.MORADO, nom = "tangentes" },
        { x = { 10 ^ (v.x100 - 0.5), b }, y = { (v.af + v.bf * (v.x100 - 0.5)) * k, (v.af + v.bf * M.log10(b)) * k }, c = G.MORADO } },
        marcas = { { v.t50, v.d50 * k, "t50 = " .. U.num(v.t50) }, { 10 ^ v.x100, v.d100 * k, "d100" } }, logx = true, inv = true, ex = "t (min)", ey = "d (" .. U.et("lab") .. ")", nx = "t", ny = "d" })
    end },
    { "Deformación-√t", function(g, d, v)
      local k, y = U.val("lab", 1), {}
      for i = 1, #v.y do y[i] = v.y[i] * k end
      local xm = v.t90 and 1.25 * math.sqrt(v.t90) or v.s[#v.s] / 2
      local s = { { x = v.s, y = y, pts = true, nom = "lecturas" } }
      local mk = {}
      if v.t90 then
        s[2] = { x = { 0, xm }, y = { v.ar * k, (v.ar + v.br * xm) * k }, c = G.MORADO, nom = "recta", fuera = true }
        s[3] = { x = { 0, xm }, y = { v.ar * k, (v.ar + v.br / 1.15 * xm) * k }, c = G.ROJO, nom = "1.15", fuera = true }
        mk[1] = { math.sqrt(v.t90), v.d90 * k, "√t90 = " .. U.num(math.sqrt(v.t90)) }
      end
      g:xy({ s = s, marcas = mk, inv = true, x0 = 0, y0 = min(y[1], v.ar * k), x1 = min(v.s[#v.s], 3 * xm), ex = "√t (√min)", ey = "d (" .. U.et("lab") .. ")", nx = "√t", ny = "d" })
    end },
  },
}
