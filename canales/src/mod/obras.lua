-- mod/obras.lua - Compuertas y orificios, resalto entre controles, rápidas, cuencos disipadores y caída vertical.
local M = require("core.mate")
local U = require("ui.unidades")
local S = require("core.secc")
local F = require("core.flujo")
local P = require("core.perfil")
local G = require("ui.graf")
local V = require("ui.vistas")
local R = require("mod.resalto")
local sqrt, max, min, abs, floor = math.sqrt, math.max, math.min, math.abs, math.floor
local X = {}
local BORDE = { 0, 90, 200 }

local TC = { "Q, descarga libre", "Q, descarga ahogada", "Abertura a", "Q ideal y fuerza", "Orificio pequeño", "Orificio rectangular" }
local function es(...) local t = {}; for _, k in ipairs({ ... }) do t[k] = true end; return function(d) return t[d.k] end end
X.ob1 = {
  nom = "Compuertas y orificios", que = "Q, abertura, vena contraída, fuerza y resalto",
  datos = { { "k", "Calcular", TC, 1 }, { "b", "Ancho b", "tir", 3, pos = true, si = es(1, 2, 3, 4, 6) }, { "a", "Abertura a", "tir", 0.5, pos = true, si = es(1, 2, 4) }, { "Q", "Caudal Q", "q", 5, pos = true, si = es(3) },
    { "y", "Tirante y1", "tir", 2, pos = true, si = es(1, 2, 3, 4), desc = "Aguas arriba de la compuerta" }, { "yt", "Tirante y3", "tir", 0, min = 0, si = es(1, 2), desc = "Aguas abajo; 0 si no se conoce" },
    { "Cc", "Contracción Cc", nil, 0.62, pos = true, max = 1, si = es(1, 2, 3) },
    { "D", "Diámetro D", "tir", 0.2, pos = true, si = es(5) }, { "h", "Carga h", "tir", 1.5, pos = true, si = es(5), desc = "Del agua al centro del orificio" },
    { "h1", "Carga arriba h1", "tir", 0.5, min = 0, si = es(6), desc = "Del agua al borde superior" }, { "h2", "Carga abajo h2", "tir", 1.1, pos = true, si = es(6), desc = "Del agua al borde inferior" }, { "Cd", "Cd", nil, 0.6, pos = true, max = 1, si = es(5, 6) } },
  ej0 = "Compuerta b = 3, a = 0.5, y1 = 2",
  ej = { { "Descarga ahogada, y3 = 1.7", { k = 2, a = 0.5, yt = 1.7 } }, { "Abertura para Q = 5", { k = 3 } }, { "Fuerza sobre la compuerta", { k = 4, a = 0.4, y = 2.5 } }, { "Orificio circular", { k = 5 } }, { "Orificio rectangular", { k = 6, b = 1 } } },
  modelo = function(g, d, v)
    local y = d.k == 5 and d.h * 1.5 or d.k == 6 and d.h2 * 1.4 or d.y
    local a = d.k == 5 and d.D or d.k == 6 and max(0.02, d.h2 - d.h1) or d.k == 3 and (v and v.a or 0.25 * y) or d.a
    local ori = d.k > 4
    g:mundo(-1.2 * y, 1.6 * y, -0.12 * y, 1.25 * y, { 2, 2, 4, 4 })
    local w, z0 = 9 * y, ori and (d.k == 5 and y - d.h - a / 2 or y - d.h2) or 0
    local y2 = a * (d.Cc or 0.62)
    if ori then
      g:pol({ -w, 0, 0, 0, 0, y, -w, y }, V.AGUA, BORDE)
      g:pol({ 0, z0 + 0.1 * a, 0.5 * y, z0 * 0.6, 0.5 * y, z0 * 0.6 + 0.8 * a, 0, z0 + 0.9 * a }, V.AGUA)
      g:rect(-0.03 * y, 0, 0.03 * y, z0, V.MURO); g:rect(-0.03 * y, z0 + a, 0.03 * y, 1.2 * y, V.MURO)
    else
      local yt = (d.k == 1 or d.k == 2) and d.yt > 0 and d.yt or y2
      g:pol({ -w, 0, w, 0, w, d.k == 2 and yt or y2, 0.6 * a, d.k == 2 and (v and v.ys or 0.85 * yt) or y2, 0, a, 0, y, -w, y }, V.AGUA, BORDE)
      g:rect(-0.03 * y, a, 0.03 * y, 1.2 * y, V.MURO)
    end
    g:rect(-w, -w, w, 0, V.TIERRA, G.NEGRO); g:letra(7)
    if ori then g:txt(d.k == 5 and "D" or "h2 - h1", 0.05 * y, z0 + a / 2, G.ROJO, "i", 4); g:cota(-0.7 * y, d.k == 5 and z0 + a / 2 or z0, -0.7 * y, y, d.k == 5 and "h" or "h2", G.ROJO)
    else g:cota(-0.7 * y, 0, -0.7 * y, y, "y1", G.ROJO); g:cota(0.15 * y, 0, 0.15 * y, a, "a", G.ROJO); if d.k ~= 4 then g:txt(d.k == 2 and "y3" or "y2 = Cc·a", 1.1 * y, d.k == 2 and d.yt or y2, G.ROJO, "c", 0, -11) end end
  end,
  calc = function(d, r)
    local g, k, gw = U.g(), d.k, U.gw()
    if k >= 5 then
      local Q, A
      r:tit("Orificio")
      if k == 5 then
        A = math.pi * d.D ^ 2 / 4; Q = d.Cd * A * sqrt(2 * g * d.h)
        r:ec("A", "πD²/4", nil, A, "area"); r:ec("Q", "Cd·A·√(2g·h)", U.num(d.Cd) .. "·" .. U.n("area", A) .. "·√(2g·" .. U.n("tir", d.h) .. ")", Q, "q")
        r:cumple("h ≥ 3D: vale como orificio pequeño", d.h >= 3 * d.D)
      else
        M.exige(d.h2 > d.h1, "La carga al borde inferior debe ser mayor que la del borde superior.")
        A = d.b * (d.h2 - d.h1); Q = 2 / 3 * d.Cd * d.b * sqrt(2 * g) * (d.h2 ^ 1.5 - d.h1 ^ 1.5)
        local Qp = d.Cd * A * sqrt(g * (d.h1 + d.h2))
        r:ec("Q", "2/3·Cd·b·√(2g)·(h2^1.5 - h1^1.5)", nil, Q, "q"); r:ec("Q pequeño", "Cd·A·√(2g·hc)", nil, Qp, "q"); r:sec("Comparación"); r:dato("Q como orificio pequeño", Qp, "q", U.num(100 * (Qp / Q - 1), 3) .. "% de diferencia")
      end
      r:sec("Resultado"); r:dato("Caudal Q", Q, "q"); r:dato("Área", A, "area"); r:dato("Velocidad media Q/A", Q / A, "vel"); r:titular("Q = " .. U.t("q", Q)); r.v = { Q = Q }
      return
    end
    local b, y1, a = d.b, d.y, d.a
    local function libre(ab) local y2 = d.Cc * ab; return b * y1 * y2 * sqrt(2 * g / (y1 + y2)), y2 end
    local Q, y2, Cd
    r:tit("Descarga libre")
    if k == 3 then
      M.exige(libre(min(1, 0.999 / d.Cc) * y1 * 0.999) > d.Q, "Ese caudal no pasa con carga y1: el máximo se alcanza sin tocar la compuerta.")
      a = M.illinois(function(x) return libre(x) - d.Q end, 1e-6 * y1, 0.999 * y1 * min(1, 0.999 / d.Cc))
      r:txt("Se busca a tal que Q(a) = Q."); r:ec("a", "", nil, a, "tir")
    end
    if k == 4 then d.Cc = 1 end
    M.exige(a < y1, "La abertura debe ser menor que el tirante y1: la compuerta no toca el agua.")
    Q, y2 = libre(a); Cd = Q / (b * a * sqrt(2 * g * y1))
    r:ec("y2", k == 4 and "a (sin contracción)" or "Cc·a", nil, y2, "tir"); r:txt("Energía: y1 + V1²/2g = y2 + V2²/2g"); r:ec("Cd", "Cc/√(1 + Cc·a/y1)", nil, Cd); r:ec("Q", "Cd·b·a·√(2g·y1)", nil, Q, "q")
    local function conj(q, y) return y / 2 * (sqrt(1 + 8 * q * q / (g * y ^ 3)) - 1) end
    local q = Q / b
    local yc3 = conj(q, y2)
    local ahogada, ys = d.yt and (k == 1 or k == 2) and d.yt > yc3, nil
    r:ec("y conjugado de y2", "y2/2·(√(1 + 8Fr2²) - 1)", nil, yc3, "tir")
    if k == 2 then
      M.exige(d.yt < y1, "y3 debe ser menor que y1.")
      if ahogada then
        -- q², con y = tirante sobre la vena: energía y momentum
        local function sobre(qq) return sqrt(max(0, d.yt ^ 2 + 2 * qq * qq / g * (1 / d.yt - 1 / y2))) end
        local function f(qq) return y1 + qq * qq / (2 * g * y1 * y1) - sobre(qq) - qq * qq / (2 * g * y2 * y2) end
        q = M.illinois(f, 1e-9, q)
        M.exige(q, "No hay solución ahogada con esos tirantes.")
        ys = sobre(q); Q = q * b; Cd = Q / (b * a * sqrt(2 * g * y1))
        r:tit("Descarga ahogada"); r:txt("Momentum: y²/2 + q²/(g·y2) = y3²/2 + q²/(g·y3)"); r:txt("Energía: y1 + q²/(2g·y1²) = y + q²/(2g·y2²)")
        r:ec("y sobre la vena", "", nil, ys, "tir"); r:ec("q", "", nil, q, "qu"); r:ec("Q", "q·b", nil, Q, "q"); r:ec("Cd", "", nil, Cd)
      else r:txt("y3 no pasa del conjugado: la descarga es libre.") end
    end
    local yv = ys or y2
    local Fz = gw * b * ((y1 * y1 / 2 + q * q / (g * y1)) - (yv * yv / 2 + q * q / (g * y2)))
    local Fh = gw * b * (y1 - a) ^ 2 / 2
    r:tit("Fuerza sobre la compuerta"); r:ec("F", "γ·b·[(y1²/2 + q²/(g·y1)) - (y²/2 + q²/(g·y2))]", nil, Fz, "fuerza"); r:ec("F hidrostática", "γ·b·(y1 - a)²/2", nil, Fh, "fuerza")
    r:sec("Resultado"); r:dato("Caudal Q", Q, "q", ys and "ahogada" or "libre"); r:dato("Abertura a", a, "tir"); r:dato("Vena contraída y2", y2, "tir"); r:dato("Cd", Cd); if ys then r:dato("Tirante sobre la vena", ys, "tir") end
    r:dato("V2", q / y2, "vel"); r:dato("Fr2", q / sqrt(g * y2 ^ 3)); r:dato("Fuerza F", Fz, "fuerza"); r:dato("Hidrostática", Fh, "fuerza", "para comparar")
    r.v = { Q = Q, a = a, y2 = y2, ys = ys, Cd = Cd, F = Fz, q = q }
    if not ys then
      local e = { s = 1, sb = b, al = 1 }
      local L = R.escribe(r, e, S.nueva(e), Q, y2, yc3, 3)
      r.v.L, r.v.y3 = L, yc3
      if k == 1 and d.yt > 0 then r:cumple(ahogada and "y3 pasa del conjugado: use descarga ahogada" or "La descarga es libre: y3 no pasa del conjugado", not ahogada) end
    end
    r:titular(k == 3 and "a = " .. U.t("tir", a) or "Q = " .. U.t("q", Q))
  end,
  vistas = { { "Esquema", function(g, d, v) X.ob1.modelo(g, d, v) end }, { "Caudal contra la carga", function(g, d, v)
    local x, y, gr = {}, {}, U.g()
    local h0 = d.k == 5 and d.h or d.k == 6 and d.h2 or d.y
    local Cd = v.Cd or d.Cd
    for i = 1, 40 do
      local h, q = 2 * h0 * i / 40, nil
      if d.k == 5 then q = Cd * math.pi * d.D ^ 2 / 4 * sqrt(2 * gr * h)
      elseif d.k == 6 then local a = d.h2 - d.h1; if h > a then q = 2 / 3 * Cd * d.b * sqrt(2 * gr) * (h ^ 1.5 - (h - a) ^ 1.5) end
      elseif d.k == 2 and v.ys then q = nil
      elseif h > 1.05 * v.a then q = d.b * h * v.y2 * sqrt(2 * gr / (h + v.y2)) end
      if q then x[#x + 1], y[#y + 1] = U.val("tir", h), U.val("q", q) end
    end
    if #x < 2 then g:txtp("Sin curva en descarga ahogada: depende de y3", g.x + 20, g.y + 50); return end
    g:xy({ s = { { x = x, y = y } }, x0 = 0, y0 = 0, marcas = { { U.val("tir", h0), U.val("q", v.Q), "Q", G.ROJO } }, ex = (d.k < 5 and "y1 (" or "h (") .. U.et("tir") .. ")", ey = "Q (" .. U.et("q") .. ")", nx = "h", ny = "Q" })
  end }, { "Resalto aguas abajo", function(g, d, v) if v.L then R.dibujo(g, v.y2, v.y3, v.L) else g:txtp(d.k > 4 and "Solo para compuertas" or "Descarga ahogada: el resalto cubre la compuerta", g.x + 20, g.y + 50) end end } },
}

X.ob2 = {
  nom = "Resalto entre controles", que = "Dónde se forma el resalto en un tramo",
  datos = F.une(S.campos({ s = 1, sb = 3 }), F.campos({ Q = 6, n = 0.015, S = 0.001 }), { { "L", "Longitud L", "long", 60, pos = true }, { "y", "y al inicio", "tir", 0.3, pos = true, desc = "Supercrítico, en x = 0 (vena de la compuerta)" },
    { "yf", "y al final", "tir", 1.2, pos = true, desc = "Subcrítico, en x = L" }, { "N", "Tramos", nil, 60, min = 10, max = 200 }, { "m", "Longitud por", R.metodos, 3 } }),
  ej0 = "Compuerta arriba y control abajo", ej = { { "Pendiente fuerte con remanso", { s = 1, sb = 3, S = 0.02, y = 0.6, yf = 2.2, L = 80, N = 80 } } },
  modelo = function(g, d, v) V.seccion(g, S.nueva(d), d.y, { { d.yf, "final", G.MORADO } }) end,
  calc = function(d, r, paso)
    local s, n = S.nueva(d), floor(d.N)
    local c = P.ctx(d, s)
    M.exige(d.y < c.yc and d.yf > c.yc, "El tirante inicial debe ser menor que yc = " .. U.t("tir", c.yc) .. " y el final, mayor.")
    M.exige(not s.ymax or d.yf < s.ymax, "El tirante final pasa de la altura de la sección.")
    r:tit("Condiciones"); r:ec("yc", "", nil, c.yc, "tir"); if c.yn then r:ec("yn", "", nil, c.yn, "tir") end
    r:txt("Se integran los dos perfiles por paso estándar y se busca dónde sus fuerzas específicas son iguales.")
    local A = P.estandar(c, 0, d.y, 0, d.L / n, n, function(t) paso(t / 2) end)
    local B = P.estandar(c, d.L, d.yf, -d.S * d.L, -d.L / n, n, function(t) paso(0.5 + t / 2) end)
    local ia, ib, x, y1, y2 = {}, {}, nil, nil, nil
    for i, q in ipairs(A) do ia[i] = q[2] end
    for i, q in ipairs(B) do ib[n + 2 - i] = q[2] end
    local ant
    for i = 1, n + 1 do
      if ia[i] and ib[i] then
        local f = F.M(d, s, d.Q, ia[i]) - F.M(d, s, d.Q, ib[i])
        if ant and ant[2] * f <= 0 and not x then
          local t = ant[2] / (ant[2] - f)
          x = (i - 2 + t) * d.L / n; y1 = ia[i - 1] + t * (ia[i] - ia[i - 1]); y2 = ib[i - 1] + t * (ib[i] - ib[i - 1])
        end
        ant = { i, f }
      else ant = nil end
    end
    r.v = { sec = s, y = d.y, yn = c.yn, yc = c.yc, Q = d.Q, S = d.S, A = A, B = B }
    r:sec("Resultado")
    if x then
      r:ec("x del resalto", "M1(x) = M2(x)", nil, x, "long"); r:dato("Posición x", x, "long", "desde el inicio")
      local L = R.escribe(r, d, s, d.Q, y1, y2, d.m)
      r:cumple("El resalto cabe en el tramo", x + L <= d.L); r:titular("Resalto en x = " .. U.t("long", x, 4)); r.v.x, r.v.y2, r.v.y, r.v.Lr, r.v.ny = x, y2, y1, L, "y1"
    else
      local arriba = ib[1] and F.M(d, s, d.Q, ib[1]) >= F.M(d, s, d.Q, d.y)
      local t = arriba and "El tirante de aguas abajo ahoga el inicio: el resalto se forma sobre la compuerta." or #A <= n and "El chorro llega al crítico antes de encontrar el remanso: revise el tirante final." or "El flujo sigue supercrítico: el resalto se corre fuera del tramo."
      r:nota(t); r:txt(t); r:titular(arriba and "Resalto ahogado" or "Sin resalto en el tramo")
    end
    r:sec("Tirantes en el tramo")
    local T = {}
    for i = 1, n + 1, max(1, floor(n / 20)) do T[#T + 1] = { U.n("long", (i - 1) * d.L / n, 4), ia[i] and U.n("tir", ia[i], 4) or "-", ib[i] and U.n("tir", ib[i], 4) or "-", ia[i] and U.n("prim", F.M(d, s, d.Q, ia[i]), 4) or "-", ib[i] and U.n("prim", F.M(d, s, d.Q, ib[i]), 4) or "-" } end
    r:tabla({ "x", "y rápido", "y lento", "M rápido", "M lento" }, T)
  end,
  vistas = { { "Perfil con el resalto", function(g, d, v)
    local L = {}
    for _, q in ipairs(v.A) do if not v.x or q[1] <= v.x then L[#L + 1] = { q[1], q[2], q[3] } end end
    if v.x then
      L[#L + 1] = { v.x, v.y, -d.S * v.x }
      local xe = v.x + v.Lr
      if xe < d.L then L[#L + 1] = { xe, v.y2, -d.S * xe } else L[#L + 1] = { v.x, v.y2, -d.S * v.x }; xe = v.x end
      for i = #v.B, 1, -1 do local q = v.B[i]; if q[1] > xe then L[#L + 1] = { q[1], q[2], q[3] } end end
    end
    V.perfil(g, L, { yc = v.yc, yn = v.yn, marcas = v.x and { { U.val("long", v.x), U.val("tir", v.y - d.S * v.x), "resalto", G.ROJO } } })
  end }, { "Fuerza específica de cada perfil", function(g, d, v)
    local L = {}
    for k, W in ipairs({ v.A, v.B }) do local x, y = {}, {}; for i, q in ipairs(W) do x[i], y[i] = U.val("long", q[1]), U.val("prim", F.M(d, v.sec, d.Q, q[2])) end; L[k] = { x = x, y = y, nom = k == 1 and "M rápido" or "M lento" } end
    g:xy({ s = L, y0 = 0, x0 = 0, ex = "x (" .. U.et("long") .. ")", ey = "M (" .. U.et("prim") .. ")", nx = "x", ny = "M" })
  end }, V.nM, V.nseccion },
}

X.ob3 = {
  nom = "Rápida", que = "Perfil por Runge-Kutta, velocidad y muros",
  datos = F.une(S.campos({ s = 1, sb = 2 }), F.campos({ Q = 4, n = 0.014, S = 0.25 }), { { "L", "Longitud L", "long", 30, pos = true, desc = "Medida sobre la pendiente" }, { "i", "Al inicio", { "Tirante crítico", "Tirante dado" }, 1 }, { "y", "Tirante d0", "tir", 0.6, pos = true, si = function(d) return d.i == 2 end, desc = "Perpendicular al fondo" }, { "N", "Tramos", nil, 30, min = 4, max = 200 } }),
  ej0 = "Rápida al 25 %, 30 m", ej = { { "Canal de laboratorio, d0 = 0.1", { sb = 0.3, Q = 0.06, n = 0.01, S = 0.05, L = 2, i = 2, y = 0.1, N = 20 } } },
  modelo = function(g, d, v)
    local L = d.L
    local co = 1 / sqrt(1 + d.S ^ 2)
    local h, e = L * max(0.05, d.S) * co, 0.12 * L * max(0.05, d.S) * co + 0.02 * L
    g:mundo(-0.25 * L, L * 1.15, -h * 1.15, h * 0.2 + e, { 2, 2, 6, 6 })
    local x = L * co
    g:pol({ -9 * L, 0, 0, 0, x, -h, 9 * L, -h, 9 * L, -h + 0.5 * e, x, -h + 0.5 * e, 0, 0.8 * e, -9 * L, 1.3 * e }, V.AGUA, BORDE)
    g:pol({ -9 * L, 0, 0, 0, x, -h, 9 * L, -h, 9 * L, -9 * L, -9 * L, -9 * L }, V.TIERRA, G.NEGRO)
    g:letra(7); g:txt("L = " .. U.t("long", L, 4), x / 2, -h / 2, G.ROJO, "d", -4, 2)
  end,
  calc = function(d, r, paso)
    M.exige(d.S > 0, "La pendiente de la rápida debe ser positiva.")
    local s, g, Q, n = S.nueva(d), U.g(), d.Q, floor(d.N)
    local co, se = 1 / sqrt(1 + d.S ^ 2), d.S / sqrt(1 + d.S ^ 2)
    local function Fr2(y) local A, _, T = s:geo(y); return d.al * Q * Q * T / (g * A ^ 3 * co) end
    local yc = F.critico({ al = d.al / co, s = d.s, nc = d.nc, n = d.n, C = d.C, l = d.l }, s, Q)[1]
    M.exige(yc, "El caudal no cabe en la sección.")
    local yn = F.normal(d, s, Q, se)[1]
    local y = d.i == 1 and yc or d.y
    M.exige(not s.ymax or y < s.ymax, "El tirante inicial no cabe en la sección.")
    M.exige(y <= yc * (1 + 1e-9), "El tirante inicial debe ser supercrítico: menor que " .. U.t("tir", yc) .. ".")
    M.exige(yn and yn < yc, "La pendiente es suave para ese caudal: no hay flujo de rápida.")
    if d.i == 1 then y = 0.995 * yc end
    local function f(z) return (se - F.Sf(d, s, Q, z)) / (co * (1 - Fr2(z))) end
    r:tit("Rápida"); r:ec("θ", "atan(S0)", nil, math.atan(d.S) / M.RAD, "ang"); r:ec("dc", "α·Q²·T/(g·A³·cos θ) = 1", nil, yc, "tir"); r:ec("dn", "Sf = sen θ", nil, yn, "tir"); r:ec("dd/ds", "(sen θ - Sf)/(cos θ·(1 - Fr²))"); r:txt("Runge-Kutta de 4.º orden" .. (d.i == 1 and ", desde 0.995·dc." or "."))
    local L, T, h = {}, {}, d.L / n
    local function fila(x, z) local A = s:geo(z); local v = Q / A; L[#L + 1] = { x, z, v, sqrt(Fr2(z)), z * co + d.al * v * v / (2 * g) - x * se } end
    fila(0, y)
    for i = 1, n do
      local x, fin = 0, h
      while x < fin - 1e-12 do                     -- subpasos chicos cerca del crítico
        local k1 = f(y)
        local p = min(fin - x, 0.03 * y / max(1e-9, abs(k1)), fin / 2)
        local k2 = f(y + p * k1 / 2); local k3 = f(y + p * k2 / 2); local k4 = f(y + p * k3)
        y = y + p / 6 * (k1 + 2 * k2 + 2 * k3 + k4); x = x + max(p, 1e-6 * h)
      end
      fila(i * h, y); paso(i / n)
    end
    for i = 1, #L, max(1, floor(#L / 25)) do local q = L[i]; T[#T + 1] = { U.n("long", q[1], 4), U.n("tir", q[2], 5), U.n("vel", q[3], 4), U.num(q[4], 4), U.n("tir", q[5], 5) } end
    local u = L[#L]
    local fb = 0.6096 + 0.0371 * u[3] * u[2] ^ (1 / 3)
    r:sec("Al pie de la rápida"); r:dato("Tirante d", u[2], "tir"); r:dato("Velocidad", u[3], "vel"); r:dato("Froude", u[4]); r:dato("Altura de caída", d.L * se, "long"); r:dato("Pérdida de energía", L[1][5] - u[5], "tir")
    r:dato("Bordo libre USBR", fb, "tir", "0.61 + 0.0371·V·d^(1/3) en m"); r:dato("Muro", u[2] + fb, "tir", "perpendicular al fondo"); r:ec("Bordo libre", "0.61 + 0.0371·V·d^(1/3)", nil, fb, "tir")
    if d.s == 1 then local y2 = u[2] / 2 * (sqrt(1 + 8 * u[4] ^ 2) - 1); r:dato("Conjugado al pie", y2, "tir", "sin corrección por pendiente") end
    r:sec("Referencia"); r:dato("Crítico dc", yc, "tir"); r:dato("Normal dn", yn, "tir"); r:cumple("V al pie ≤ 15 m/s; más velocidad exige revisar cavitación", u[3] <= 15)
    r:sec("Perfil"); r:tabla({ "s", "d", "V", "Fr", "H" }, T)
    r:titular("d = " .. U.n("tir", u[2], 4) .. ", V = " .. U.t("vel", u[3], 3)); r.v = { L = L, yc = yc, yn = yn, sec = s, y = u[2] }
  end,
  vistas = { { "Tirante d(s)", function(g, d, v) local x, y = {}, {}; for i, q in ipairs(v.L) do x[i], y[i] = U.val("long", q[1]), U.val("tir", q[2]) end
      g:xy({ s = { { x = x, y = y, nom = "d" }, { x = { 0, x[#x] }, y = { U.val("tir", v.yc), U.val("tir", v.yc) }, c = G.ROJO, raya = true, nom = "dc" }, { x = { 0, x[#x] }, y = { U.val("tir", v.yn), U.val("tir", v.yn) }, c = G.VERDE, raya = true, nom = "dn" } }, y0 = 0, x0 = 0, ex = "s (" .. U.et("long") .. ")", ey = "d (" .. U.et("tir") .. ")", nx = "s", ny = "d" }) end },
    { "Velocidad V(s)", function(g, d, v) local x, y = {}, {}; for i, q in ipairs(v.L) do x[i], y[i] = U.val("long", q[1]), U.val("vel", q[3]) end; g:xy({ s = { { x = x, y = y } }, y0 = 0, x0 = 0, ex = "s (" .. U.et("long") .. ")", ey = "V (" .. U.et("vel") .. ")", nx = "s", ny = "V" }) end }, V.nseccion },
}

local CU = { "El que corresponda", "Resalto libre", "USBR tipo III", "USBR tipo IV", "SAF" }
X.ob4 = {
  nom = "Cuenco disipador", que = "Resalto libre, USBR III y IV, SAF (HEC-14)",
  datos = { { "t", "Cuenco", CU, 1 }, { "Q", "Caudal Q", "q", 11.8, pos = true }, { "b", "Ancho b", "tir", 3, pos = true, desc = "Ancho del cuenco" }, { "e", "Entrada", { "Tirante al pie y1", "Tirante y cota arriba" }, 2 },
    { "y", "Tirante y1", "tir", 0.4, pos = true, si = function(d) return d.e == 1 end }, { "y0", "Tirante y0", "tir", 0.46, pos = true, si = function(d) return d.e == 2 end }, { "V0", "Velocidad V0", "vel", 8.5, pos = true, si = function(d) return d.e == 2 end },
    { "z0", "Cota arriba", "long", 30.5, desc = "Cota del fondo antes de la caída", si = function(d) return d.e == 2 end }, { "zt", "Cota abajo", "long", 28.6, desc = "Cota del fondo aguas abajo del cuenco", si = function(d) return d.e == 2 end }, { "yt", "Tirante TW", "tir", 0.84, pos = true, desc = "Aguas abajo del cuenco" } },
  ej0 = "Salida de alcantarilla con caída", ej = { { "y1 = 0.4 conocido, tipo III", { t = 3, e = 1, y = 0.35, yt = 2.6 } }, { "SAF", { t = 5 } } },
  modelo = function(g, d, v)
    local y1, y2 = v and v.y1 or 0.4, v and v.y2 or 2.2
    local L = v and v.L or 8
    g:mundo(-0.45 * L, 1.35 * L, -0.12 * L, 0.55 * L, { 2, 2, 4, 14 })
    local h = 0.3 * L
    local a, c = 0.05 * L, 0.24 * L
    local z3 = 0.08 * L
    g:pol({ -9 * L, h + a, -0.3 * L, h + a, 0, a, 0.15 * L, a, 0.6 * L, c, L, c, 9 * L, c, 9 * L, 0, -9 * L, 0 }, V.AGUA, BORDE)
    g:pol({ -9 * L, h, -0.3 * L, h, 0, 0, L, 0, L + 2 * z3, z3, 9 * L, z3, 9 * L, -9 * L, -9 * L, -9 * L }, V.TIERRA, G.NEGRO)
    local t = v and v.t or d.t
    if t == 3 or t == 5 then g:rect(0.3 * L, 0, 0.35 * L, 0.06 * L, V.MURO) end
    if t >= 3 then g:pol({ -0.05 * L, 0.05 * L, 0, 0.05 * L, 0, 0 }, V.MURO); g:pol({ 0.95 * L, 0, L, 0.04 * L, L, 0 }, V.MURO) end
    g:letra(7); g:txt("y1 = " .. (v and U.t("tir", y1, 3) or "?"), 0, a, G.ROJO, "c", 6, -12); g:txt("y2 = " .. (v and U.t("tir", y2, 3) or "?"), 0.85 * L, c, G.ROJO, "c", 0, -12)
    local Y = g:py(0) + 9
    g:flechap(g:px(0), Y, g:px(L), Y, G.ROJO, 3); g:flechap(g:px(L), Y, g:px(0), Y, G.ROJO, 3); g:txtp("LB = " .. (v and U.t("long", L, 4) or "?"), g:px(L / 2), Y + 1, G.ROJO, "c")
  end,
  calc = function(d, r)
    local g, q = U.g(), d.Q / d.b
    local function coef(t, fr) if t == 4 then return 1.1 elseif t ~= 5 then return 1 end; return fr < 5.5 and 1.1 - fr * fr / 120 or fr < 11 and 0.85 or 1 - fr * fr / 800 end
    local function frd(y) return q / sqrt(g * y ^ 3) end
    local function secuente(t, y) local fr = frd(y); return coef(t, fr) * y / 2 * (sqrt(1 + 8 * fr * fr) - 1) end
    local yc = (q * q / g) ^ (1 / 3)
    local function pie(z1)                          -- tirante supercrítico al pie con el piso en z1
      local H = d.z0 + d.y0 + d.V0 ^ 2 / (2 * g) - z1
      local function f(y) return y + q * q / (2 * g * y * y) - H end
      if f(yc) >= 0 then return nil end
      local a = yc / 2; while f(a) < 0 do a = a / 2 end
      return M.illinois(f, a, yc)
    end
    local y1, z1, t
    local function resuelve(tt)
      if d.e == 1 then return d.y, nil end
      local function f(z) local y = pie(z); return y and z + secuente(tt, y) - (d.zt + d.yt) end
      local zs = d.zt
      while not pie(zs) do zs = zs - 0.25 * yc; M.exige(zs > d.zt - 1e3, "No se logra flujo supercrítico al pie.") end
      if f(zs) <= 0 then return pie(zs), zs end
      local zi, k = zs, 0
      while f(zi) > 0 do zi = zi - 0.5 * yc; k = k + 1; M.exige(k < 400, "No se encontró una cota de piso que retenga el resalto.") end
      local z = M.illinois(f, zi, zs)
      return pie(z), z
    end
    t = d.t
    if t == 1 then
      local fr = frd((resuelve(2)))
      t = fr < 1.7 and 2 or fr < 2.5 and 5 or fr < 4.5 and 4 or 3
      if t == 3 and (q > 18.6 or q / (resuelve(2)) > 18.3) then t = 2 end
    end
    y1, z1 = resuelve(t)
    local fr, v1 = frd(y1), q / y1
    M.exige(fr > 1, "El flujo al pie debe ser supercrítico (Fr1 = " .. U.num(fr, 3) .. ").")
    local C, y2 = coef(t, fr), secuente(t, y1)
    local LB = t == 3 and 2.7 * y2 or t == 5 and 4.5 * y2 / (C * fr ^ 0.76) or 6.1 * y2
    r:tit("Entrada al cuenco"); r:ec("q", "Q/b", nil, q, "qu")
    if d.e == 2 then r:txt("Energía: z0 + y0 + V0²/2g = z1 + y1 + V1²/2g; el piso z1 se baja hasta que z1 + y2 = TW."); r:ec("z1", "", nil, z1, "long") end
    r:ec("y1", "", nil, y1, "tir"); r:ec("Fr1", "V1/√(g·y1)", nil, fr)
    r:tit(CU[t]); r:ec("C", t == 5 and (fr < 5.5 and "1.1 - Fr1²/120" or fr < 11 and "" or "1 - Fr1²/800") or "", nil, C); r:ec("y2", "C·y1/2·(√(1 + 8Fr1²) - 1)", nil, y2, "tir"); r:ec("LB", t == 3 and "2.7·y2" or t == 5 and "4.5·y2/(C·Fr1^0.76)" or "6.1·y2", nil, LB, "long")
    r:sec("Cuenco: " .. CU[t]); r:dato("Fr1", fr); r:dato("y1", y1, "tir"); r:dato("V1", v1, "vel"); r:dato("Secuente y2", y2, "tir", "C = " .. U.num(C, 3)); r:dato("Longitud LB", LB, "long")
    if z1 then r:dato("Cota del piso z1", z1, "long"); r:dato("Excavación", d.zt - z1, "tir", "bajo el fondo de abajo") end
    local function bloque(nom, h, w, sep, nota) r:dato(nom, h, "tir", (w and "ancho " .. U.n("tir", w, 3) .. ", separación " .. U.n("tir", sep, 3) or "") .. (nota or "")) end
    if t >= 3 then
      r:sec("Dados y umbral")
      local function par(x) return max(1, floor(d.b / x + 0.5)) end
      if t == 3 then
        local n, h3 = par(2 * y1), y1 * (0.168 * fr + 0.58)
        local nb, h4 = par(1.5 * h3), y1 * (0.0536 * fr + 1.04)
        bloque("Dados de entrada h1", y1, d.b / (2 * n), d.b / (2 * n)); r:nota(n .. " dados de entrada"); bloque("Dados intermedios h3", h3, d.b / (2 * nb), d.b / (2 * nb)); r:nota(nb .. " dados intermedios, a 0.8·y2 = " .. U.t("tir", 0.8 * y2, 4)); r:dato("Umbral final h4", h4, "tir")
        r:ec("h3", "y1·(0.168·Fr1 + 0.58)", nil, h3, "tir"); r:ec("h4", "y1·(0.0536·Fr1 + 1.04)", nil, h4, "tir")
      elseif t == 4 then
        local n, h4 = max(1, floor(d.b / (2.625 * y1) + 0.5)), y1 * (0.0536 * fr + 1.04)
        local w = d.b / (3.5 * n)
        bloque("Dados de entrada h1", 2 * y1, w, 2.5 * w); r:nota(n .. " dados de entrada"); r:dato("Umbral final h4", h4, "tir"); r:ec("h1", "2·y1", nil, 2 * y1, "tir"); r:ec("h4", "y1·(0.0536·Fr1 + 1.04)", nil, h4, "tir")
      else
        local n, h4 = par(1.5 * y1), 0.07 * y2 / C
        bloque("Dados h1 = h3", y1, d.b / (2 * n), d.b / (2 * n)); r:nota(n .. " dados por fila; los intermedios a LB/3 = " .. U.t("tir", LB / 3, 4)); r:dato("Umbral final h4", h4, "tir"); r:dato("Altura de muro h5", y2 * (1 + 1 / (3 * C)), "tir"); r:ec("h4", "0.07·y2/C", nil, h4, "tir")
      end
    end
    local lims = { nil, { 1.7, 17 }, { 4.5, 17 }, { 2.5, 4.5 }, { 1.7, 17 } }
    r:cumple("Fr1 = " .. U.num(fr, 3) .. " entre " .. lims[t][1] .. " y " .. lims[t][2], fr >= lims[t][1] and fr <= lims[t][2])
    if t == 3 then r:cumple("q ≤ " .. U.t("qu", 18.6, 3), q <= 18.6); r:cumple("V1 ≤ " .. U.t("vel", 18.3, 3), v1 <= 18.3) end
    if z1 then r:cumple("TW retiene el resalto: z1 + y2 ≤ cota del agua abajo", z1 + y2 <= d.zt + d.yt + 1e-6) else r:cumple("TW = " .. U.t("tir", d.yt, 4) .. " ≥ y2 = " .. U.t("tir", y2, 4), d.yt >= y2) end
    local dE = (y1 + v1 ^ 2 / 2 / g) - (y2 + (q / y2) ^ 2 / 2 / g)
    r:sec("Energía"); r:dato("Pérdida ΔE", dE, "tir"); r:dato("Potencia", U.gw() * d.Q * dE, "pot")
    r:titular("LB = " .. U.t("long", LB, 4)); r.v = { y1 = y1, y2 = y2, L = LB, t = t, z1 = z1, fr = fr, C = C }
  end,
  vistas = { { "Esquema del cuenco", function(g, d, v) X.ob4.modelo(g, d, v) end }, { "Resalto", function(g, d, v) R.dibujo(g, v.y1, v.y2, v.L) end } },
}

X.ob5 = {
  nom = "Caída vertical", que = "Longitudes y tirantes de Rand (1955)",
  datos = { { "Q", "Caudal Q", "q", 6, pos = true }, { "b", "Ancho b", "tir", 3, pos = true }, { "dz", "Altura Δz", "tir", 2, pos = true } }, ej0 = "q = 2, Δz = 2",
  modelo = function(g, d, v)
    local h = d.dz
    local q, gr = d.Q / d.b, U.g()
    local D = q * q / (gr * h ^ 3)
    local yc, y1, y2, yp, Ld = (q * q / gr) ^ (1 / 3), 0.54 * h * D ^ 0.425, 1.66 * h * D ^ 0.27, h * D ^ 0.22, 4.3 * h * D ^ 0.27
    local Lj = 6.9 * (y2 - y1)
    local xt = Ld + Lj
    g:mundo(-0.35 * xt, 1.15 * xt, -0.15 * h, h + 1.5 * yc, { 2, 2, 4, 12 })
    local w = 9 * xt
    g:pol({ 0, 0, 0, min(yp, h), 0.75 * Ld, 0, 0.75 * Ld, 0 }, V.AGUA)
    local p = { -w, h, 0, h }
    for i = 1, 10 do local t = i / 10; p[#p + 1] = 0.85 * Ld * t; p[#p + 1] = h * (1 - t * t) end
    p[#p + 1] = Ld; p[#p + 1] = 0; p[#p + 1] = w; p[#p + 1] = 0; p[#p + 1] = w; p[#p + 1] = y2; p[#p + 1] = xt; p[#p + 1] = y2; p[#p + 1] = Ld; p[#p + 1] = y1
    for i = 10, 0, -1 do local t = i / 10; p[#p + 1] = 0.12 * Ld + 0.8 * Ld * t; p[#p + 1] = (h + 0.7 * yc) * (1 - t * t) + y1 * t end
    p[#p + 1] = -w; p[#p + 1] = h + yc
    g:pol(p, V.AGUA, BORDE)
    g:pol({ -w, h, 0, h, 0, 0, w, 0, w, -w, -w, -w }, V.TIERRA, G.NEGRO); g:letra(7)
    g:cota(-0.1 * xt, 0, -0.1 * xt, h, "Δz", G.ROJO); g:txt("yp", 0, min(yp, h), G.ROJO, "i", 3, 2); g:txt("y1", Ld, y1, G.ROJO, "c", 0, -11); g:txt("y2", xt, y2, G.ROJO, "c", 0, -11)
    local Y = g:py(0) + 7
    g:flechap(g:px(0), Y, g:px(Ld), Y, G.ROJO, 3); g:flechap(g:px(Ld), Y, g:px(0), Y, G.ROJO, 3); g:txtp("Ld", g:px(Ld / 2), Y, G.ROJO, "c"); g:flechap(g:px(Ld), Y, g:px(xt), Y, G.MORADO, 3); g:txtp("L", g:px(Ld + Lj / 2), Y, G.MORADO, "c")
  end,
  calc = function(d, r)
    local g, q, h = U.g(), d.Q / d.b, d.dz
    local D, yc = q * q / (g * h ^ 3), (q * q / g) ^ (1 / 3)
    local Ld, yp, y1, y2 = 4.3 * h * D ^ 0.27, h * D ^ 0.22, 0.54 * h * D ^ 0.425, 1.66 * h * D ^ 0.27
    M.exige(y1 < yc and y2 > y1, "La caída es muy baja para ese caudal: las fórmulas de Rand no aplican.")
    local L = 6.9 * (y2 - y1)
    local fr = q / sqrt(g * y1 ^ 3)
    local E0, E1, E2 = h + 1.5 * yc, y1 + q * q / (2 * g * y1 * y1), y2 + q * q / (2 * g * y2 * y2)
    r:tit("Rand (1955)"); r:ec("q", "Q/b", nil, q, "qu"); r:ec("yc", "(q²/g)^(1/3)", nil, yc, "tir"); r:ec("D", "q²/(g·Δz³)", nil, D); r:ec("Ld", "4.30·Δz·D^0.27", nil, Ld, "long"); r:ec("yp", "Δz·D^0.22", nil, yp, "tir"); r:ec("y1", "0.54·Δz·D^0.425", nil, y1, "tir"); r:ec("y2", "1.66·Δz·D^0.27", nil, y2, "tir"); r:ec("L", "6.9·(y2 - y1)", nil, L, "long")
    r:sec("Resultado"); r:dato("Número de caída D", D); r:dato("Longitud de caída Ld", Ld, "long"); r:dato("Tirante de la poza yp", yp, "tir"); r:dato("y1", y1, "tir"); r:dato("y2", y2, "tir"); r:dato("Longitud del resalto", L, "long"); r:dato("Longitud total", Ld + L, "long"); r:dato("yc arriba", yc, "tir"); r:dato("Fr1", fr)
    r:sec("Energía"); r:dato("E arriba", E0, "tir", "Δz + 1.5·yc"); r:dato("E1", E1, "tir"); r:dato("E2", E2, "tir"); r:dato("Pérdida en la caída", E0 - E1, "tir"); r:dato("Pérdida total", E0 - E2, "tir"); r:dato("Potencia disipada", U.gw() * d.Q * (E0 - E2), "pot")
    r:titular("Ld = " .. U.t("long", Ld, 4)); r.v = { Ld = Ld, yp = yp, y1 = y1, y2 = y2, L = L }
  end,
  vistas = { { "Esquema a escala", function(g, d, v) X.ob5.modelo(g, d, v) end }, { "Resalto", function(g, d, v) R.dibujo(g, v.y1, v.y2, v.L) end } },
}
return X
