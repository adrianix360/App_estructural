-- mod/co1.lua - Ensayo edométrico: curva e-log σ', preconsolidación, Cc, Cr, av, mv.
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local L10, abs, min, max = M.log10, math.abs, math.min, math.max
return {
  cod = "CO1", nom = "Ensayo edométrico", que = "e-log σ', σ'p, Cc, Cr, av, mv",
  datos = {
    { "ent", "Lecturas como", { "Relación de vacíos e", "Asentamiento ΔH" }, 1 },
    { "e0", "e inicial", nil, 0.75, pos = true },
    { "H", "Altura inicial", "lab", 0.02, pos = true, si = function(d) return d.ent == 2 end },
    { "t", "Lecturas", min = 4, max = 30, tabla = {
      { "s", "σ'", "pres", 100, pos = true }, { "e", "e", nil, 0.7, usa = function(f) return true end }, { "dh", "ΔH", "lab", 0 } },
      filas = { { 25, 0.735, 0.00017 }, { 50, 0.725, 0.00029 }, { 100, 0.705, 0.00051 }, { 200, 0.66, 0.00103 }, { 400, 0.585, 0.00189 }, { 800, 0.505, 0.0028 }, { 1600, 0.425, 0.00371 }, { 400, 0.445, 0.00349 }, { 100, 0.465, 0.00326 }, { 25, 0.485, 0.00303 } } },
    { "met", "σ'p por", { "Casagrande", "Pacheco Silva" }, 1 },
    { "aut", "Mayor curvatura", { "Automática", "Dada" }, 1, si = function(d) return d.met == 1 end },
    { "sa", "σ' de mayor curvatura", "pres", 130, pos = true, si = function(d) return d.met == 1 and d.aut == 2 end },
    { "nv", "Puntos recta virgen", nil, 2, min = 2, max = 8, desc = "Últimos puntos de carga que definen Cc" },
    { "s0", "σ'0 en el sitio", "pres", 80, min = 0, desc = "0 si no se conoce" },
  },
  calc = function(d, r)
    local xs, es, F = {}, {}, {}
    for i, f in ipairs(d.t) do
      local e = f.e
      if d.ent == 2 then e = d.e0 - f.dh / d.H * (1 + d.e0) end
      xs[i], es[i] = f.s, e
    end
    if d.ent == 2 then
      r:tit("Relación de vacíos")
      r:ec("e", "e0 - ΔH(1 + e0)/H0", U.num(d.e0) .. " - " .. U.n("lab", d.t[1].dh) .. "·(1 + " .. U.num(d.e0) .. ")/" .. U.n("lab", d.H) .. " (primera lectura)", es[1])
    end
    -- rama de carga: hasta el esfuerzo máximo
    local nc = 1
    for i = 2, #xs do if xs[i] > xs[nc] then nc = i end end
    M.exige(nc >= 3, "La rama de carga necesita al menos 3 puntos.")
    local lx, le = {}, {}
    for i = 1, nc do lx[i], le[i] = L10(xs[i]), es[i]; M.exige(i == 1 or lx[i] > lx[i - 1], "En la carga, σ' debe crecer de una lectura a la siguiente.") end
    local nv = min(math.floor(d.nv + 0.5), nc - 1)
    local vx, vy = {}, {}
    for i = nc - nv + 1, nc do vx[#vx + 1], vy[#vy + 1] = lx[i], le[i] end
    local av, bv = M.recta(vx, vy)
    local Cc = -bv
    M.exige(Cc > 0, "La recta virgen debe bajar: revise las últimas lecturas de carga.")
    r:tit("Índice de compresión")
    if nv == 2 then r:ec("Cc", "(e1 - e2)/log(σ'2/σ'1)", "(" .. U.num(vy[1]) .. " - " .. U.num(vy[2]) .. ")/log(" .. U.n("pres", 10 ^ vx[2]) .. "/" .. U.n("pres", 10 ^ vx[1]) .. ")", Cc)
    else r:ec("Cc", "-pendiente de la recta por " .. nv .. " puntos (mínimos cuadrados)", nil, Cc) end
    -- descarga
    local Cr
    if #xs > nc then
      local fin = nc
      while fin < #xs and xs[fin + 1] < xs[fin] do fin = fin + 1 end
      if fin > nc then
        Cr = (es[fin] - es[nc]) / (L10(xs[nc]) - L10(xs[fin]))
        r:tit("Índice de recompresión")
        r:ec("Cr", "(e3 - e4)/log(σ'4/σ'3)", "(" .. U.num(es[fin]) .. " - " .. U.num(es[nc]) .. ")/log(" .. U.n("pres", xs[nc]) .. "/" .. U.n("pres", xs[fin]) .. ")", Cr)
      end
    end
    -- preconsolidación
    local sp, aux = nil, {}
    if d.met == 1 then
      local g = min(4, nc - 1)
      local c = M.polinomio(lx, le, g)
      local function p(x, k)
        local s = 0
        for i = k + 1, #c do
          local q = c[i]
          for j = 0, k - 1 do q = q * (i - 1 - j) end
          s = s + q * x ^ (i - 1 - k)
        end
        return s
      end
      local xa
      if d.aut == 2 then xa = L10(d.sa)
        M.exige(xa > lx[1] and xa < lx[nc], "El punto de mayor curvatura debe quedar dentro de la rama de carga.")
      else
        local mejor = -1
        for i = 1, 199 do
          local x = lx[1] + (lx[nc] - lx[1]) * i / 200
          local k = -p(x, 2) / (1 + p(x, 1) ^ 2) ^ 1.5
          if k > mejor then mejor, xa = k, x end
        end
        M.exige(mejor > 0, "La curva no tiene un punto de mayor curvatura claro: use Dada o Pacheco Silva.")
      end
      local ea, m1 = p(xa, 0), p(xa, 1)
      local mb = math.tan(math.atan(m1) / 2)             -- bisectriz entre la horizontal y la tangente
      -- ea + mb (x - xa) = av + bv x
      M.exige(abs(bv - mb) > 1e-9, "La bisectriz es paralela a la recta virgen.")
      local x = (ea - mb * xa - av) / (bv - mb)
      sp = 10 ^ x
      r:tit("Preconsolidación (Casagrande)")
      r:txt("La rama de carga se ajusta con un polinomio de grado " .. g .. " en log σ'.")
      r:ec("Punto A", "mayor curvatura", nil, 10 ^ xa, "pres")
      r:ec("eA", "e en A", nil, ea)
      r:ec("Tangente en A", "de/dlog σ'", nil, m1)
      r:ec("Bisectriz", "tan(atan(m)/2)", nil, mb)
      r:ec("σ'p", "cruce de la bisectriz con la recta virgen", nil, sp, "pres")
      aux = { xa = xa, ea = ea, m = m1, mb = mb, p = p }
    else
      -- horizontal por e0 hasta la virgen; vertical a la curva; horizontal otra vez a la virgen
      local x1 = (d.e0 - av) / bv
      local e1
      if x1 <= lx[1] then e1 = d.e0 else e1 = M.interp(lx, le, x1) end
      local x2 = (e1 - av) / bv
      sp = 10 ^ x2
      r:tit("Preconsolidación (Pacheco Silva)")
      r:ec("σ'1", "recta virgen en e0", nil, 10 ^ x1, "pres")
      r:ec("e1", "curva de laboratorio en σ'1", nil, e1)
      r:ec("σ'p", "recta virgen en e1", nil, sp, "pres")
      aux = { x1 = x1, e1 = e1, x2 = x2 }
    end
    -- coeficientes por incremento
    for i = 1, #xs do
      local a, m = "-", "-"
      if i > 1 and i <= nc then
        a = (es[i - 1] - es[i]) / (xs[i] - xs[i - 1])
        m = a / (1 + (es[i - 1] + es[i]) / 2)
        F[i] = { U.n("pres", xs[i]), U.num(es[i]), U.n("mv", a), U.n("mv", m), U.n("mod", 1 / m) }
      else F[i] = { U.n("pres", xs[i]), U.num(es[i]), "-", "-", "-" } end
    end
    r:tit("Compresibilidad por incremento")
    r:ec("av", "(e1 - e2)/(σ'2 - σ'1)"); r:ec("mv", "av/(1 + e prom)"); r:ec("Eoed", "1/mv")
    r:sec("Parámetros")
    r:dato("Cc", Cc, nil, "índice de compresión")
    if Cr then r:dato("Cr", Cr, nil, "de la descarga"); r:dato("Cr/Cc", Cr / Cc) end
    r:dato("Cc/(1 + e0)", Cc / (1 + d.e0), nil, "razón de compresión")
    r:dato("σ'p", sp, "pres", d.met == 1 and "Casagrande" or "Pacheco Silva")
    if d.s0 > 0 then
      local o = sp / d.s0
      r:tit("Razón de sobreconsolidación")
      r:ec("OCR", "σ'p/σ'0", U.n("pres", sp) .. "/" .. U.n("pres", d.s0), o)
      r:dato("OCR", o, nil, o > 1.1 and "sobreconsolidada" or o < 0.9 and "en consolidación, o muestra alterada" or "normalmente consolidada")
    end
    r:tabla({ "σ' (" .. U.et("pres") .. ")", "e", "av (" .. U.et("mv") .. ")", "mv", "Eoed (" .. U.et("mod") .. ")" }, F)
    r:titular("σ'p = " .. U.t("pres", sp))
    r.v = { xs = xs, es = es, nc = nc, av = av, bv = bv, sp = sp, aux = aux, Cc = Cc, Cr = Cr, lx = lx }
  end,
  vistas = {
    { "Curva e-log σ'", function(g, d, v)
      local k = U.val("pres", 1)
      local x, y, dx, dy = {}, {}, {}, {}
      for i = 1, #v.xs do
        if i <= v.nc then x[#x + 1], y[#y + 1] = v.xs[i] * k, v.es[i] end
        if i >= v.nc then dx[#dx + 1], dy[#dy + 1] = v.xs[i] * k, v.es[i] end
      end
      local e1, e2 = v.es[v.nc], max(d.e0, v.es[1])
      local s = { { x = x, y = y, pts = true, nom = "carga" } }
      if #dx > 1 then s[2] = { x = dx, y = dy, pts = true, nom = "descarga", c = G.VERDE } end
      s[#s + 1] = { x = { 10 ^ ((e2 - v.av) / v.bv) * k, 10 ^ ((e1 - v.av) / v.bv) * k }, y = { e2, e1 }, nom = "virgen", c = G.MORADO }
      local a, m = v.aux, { { v.sp * k, v.av + v.bv * M.log10(v.sp), "σ'p = " .. U.n("pres", v.sp) } }
      if a.xa then
        local x2 = v.lx[v.nc]
        local function rec(p) return { x = { 10 ^ a.xa * k, 10 ^ x2 * k }, y = { a.ea, a.ea + p * (x2 - a.xa) }, c = G.GRIS, raya = true, fuera = true } end
        s[#s + 1] = rec(0); s[#s + 1] = rec(a.m); s[#s + 1] = rec(a.mb)
        m[2] = { 10 ^ a.xa * k, a.ea, "A", G.NARANJA }
      else
        s[#s + 1] = { x = { v.xs[1] * k, 10 ^ a.x1 * k, 10 ^ a.x1 * k, 10 ^ a.x2 * k }, y = { d.e0, d.e0, a.e1, a.e1 }, c = G.GRIS, raya = true }
      end
      g:xy({ s = s, marcas = m, logx = true, ex = "σ' (" .. U.et("pres") .. ")", ey = "e", nx = "σ'", ny = "e" })
    end },
    { "Curva e-σ'", function(g, d, v)
      local x = {}
      for i = 1, #v.xs do x[i] = U.val("pres", v.xs[i]) end
      g:xy({ s = { { x = x, y = v.es, pts = true } }, ex = "σ' (" .. U.et("pres") .. ")", ey = "e", nx = "σ'", ny = "e" })
    end },
  },
}
