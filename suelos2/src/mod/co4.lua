-- mod/co4.lua - Consolidación unidimensional de Terzaghi en el tiempo.
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local pi, exp, sin, cos = math.pi, math.exp, math.sin, math.cos
local C = {}
-- exceso inicial lineal de a (arriba) a b (abajo). Z = z/H (0 arriba, drena). simple: base impermeable
function C.u(a, b, doble, Tv, Z)                       -- Tv con Hdr
  if Tv < 1e-5 then return a + (b - a) * Z end
  local s = 0
  if doble then
    for n = 1, 200 do
      local e = exp(-(n * pi / 2) ^ 2 * Tv)
      if e < 1e-9 then break end
      s = s + 2 / (n * pi) * (a - b * cos(n * pi)) * sin(n * pi * Z) * e
    end
  else
    for m = 0, 150 do
      local K = (2 * m + 1) * pi / 2
      local e = exp(-K * K * Tv)
      if e < 1e-9 then break end
      s = s + 2 * (a / K + (b - a) * (m % 2 == 0 and 1 or -1) / (K * K)) * sin(K * Z) * e
    end
  end
  return s
end
function C.U(a, b, doble, Tv)                          -- grado de consolidación promedio (0..1)
  if Tv <= 0 then return 0 end
  local s = 0
  if doble then a, b = 1, 1 end                        -- con doble drenaje, cualquier distribución lineal da lo mismo
  for m = 0, 400 do
    local K = (2 * m + 1) * pi / 2
    local e = exp(-K * K * Tv)
    s = s + 2 * (a / K + (b - a) * (m % 2 == 0 and 1 or -1) / (K * K)) / K * e
    if e < 1e-12 then break end
  end
  return math.max(0, 1 - s / ((a + b) / 2))
end
function C.Tv(a, b, doble, u)
  return M.raiz(function(T) return C.U(a, b, doble, T) - u end, 0, 6, 70)
end
return {
  C = C,
  cod = "CO4", nom = "Consolidación en el tiempo", que = "U-Tv exacta, tiempos, isócronas",
  datos = {
    { "H", "Espesor", "long", 6, pos = true },
    { "dr", "Drenaje", { "Doble", "Simple (arriba)" }, 1 },
    { "cv", "cv", "cv", 0.0173, pos = true },
    { "a", "u0 arriba", "pres", 100, min = 0, desc = "Exceso de presión inicial en el techo" }, { "b", "u0 abajo", "pres", 100, min = 0, desc = "Igual arriba y abajo: uniforme. Distinto: triangular o trapecio" },
    { "S", "Asentamiento final", "desp", 0.15, min = 0, desc = "Sc total; 0 si no se conoce" },
    { "m", "Se busca", { "U y S en un tiempo", "Tiempo para un U", "Tiempo para un S" }, 1 },
    { "t", "Tiempo", "dia", 365, min = 0, si = function(d) return d.m == 1 end },
    { "U", "U buscado", "pct", 90, pos = true, max = 99.9, si = function(d) return d.m == 2 end },
    { "Sx", "S buscado", "desp", 0.1, pos = true, si = function(d) return d.m == 3 end },
    { "z", "z del punto", "long", 3, min = 0, desc = "Para la presión de poros en un punto" },
  },
  modelo = function(g, d)
    g:mundo(0, 1.3 * d.H, -d.H, 0, { 4, 4, 22, 22 })
    g:rect(-9 * d.H, -d.H, 9 * d.H, 0, G.SUELO[2]); g:rect(-9 * d.H, 0, 9 * d.H, d.H, G.SUELO[1]); g:rect(-9 * d.H, -9 * d.H, 9 * d.H, -d.H, d.dr == 1 and G.SUELO[1] or { 150, 150, 160 })
    local m, w = math.max(d.a, d.b, 1e-9), 0.8 * d.H
    g:pol({ 0.2 * d.H, 0, 0.2 * d.H + w * d.a / m, 0, 0.2 * d.H + w * d.b / m, -d.H, 0.2 * d.H, -d.H }, { 190, 218, 255 }, G.AZUL)
    g:letra(7); g:txt("u0", 0.25 * d.H, -d.H / 2, G.AZUL)
    g:flecha(0.1 * d.H, -0.35 * d.H, 0.1 * d.H, 0, G.AGUA); if d.dr == 1 then g:flecha(0.1 * d.H, -0.65 * d.H, 0.1 * d.H, -d.H, G.AGUA) end
    if d.z <= d.H then g:punto(0.2 * d.H + w * (d.a + (d.b - d.a) * d.z / d.H) / m, -d.z) end
  end,
  calc = function(d, r)
    M.exige(d.a + d.b > 0, "El exceso de presión inicial no puede ser 0.")
    M.exige(d.z <= d.H, "z debe quedar dentro del estrato.")
    local dob = d.dr == 1
    local Hd = dob and d.H / 2 or d.H
    r:tit("Trayectoria de drenaje")
    r:ec("Hdr", dob and "H/2" or "H", nil, Hd, "long")
    local u, T, t
    local cvs = U.t("cv", d.cv)
    r:tit("Factor tiempo")
    if d.m == 1 then
      t = d.t; T = d.cv * t / Hd ^ 2; u = C.U(d.a, d.b, dob, T)
      r:ec("Tv", "cv·t/Hdr²", cvs .. " · " .. U.num(t) .. " días/" .. U.n("long", Hd) .. "²", T)
      r:ec("U", "1 - Σ(2/M²)exp(-M²Tv)" .. ((not dob and d.a ~= d.b) and " con u0 variable" or ""), nil, 100 * u, "pct")
    else
      if d.m == 3 then
        M.exige(d.S > 0, "Escriba el asentamiento final."); M.exige(d.Sx < d.S, "El asentamiento buscado debe ser menor que el final.")
        u = d.Sx / d.S
        r:ec("U", "S/Sc", U.n("desp", d.Sx) .. "/" .. U.n("desp", d.S), 100 * u, "pct")
      else u = d.U / 100 end
      T = M.exige(C.Tv(d.a, d.b, dob, u), "No hay solución para ese U.")
      t = T * Hd ^ 2 / d.cv
      r:ec("Tv", "de la serie exacta para U = " .. U.num(100 * u) .. "%", nil, T)
      r:ec("t", "Tv·Hdr²/cv", U.num(T) .. "·" .. U.n("long", Hd) .. "²/" .. cvs, t, "dia")
    end
    if dob or d.a == d.b then
      local ap = u <= 0.6 and pi / 4 * u * u or 1.781 - 0.933 * M.log10(100 * (1 - math.min(u, 0.99999)))
      r:ec("Tv aprox.", u <= 0.6 and "π/4·U²" or "1.781 - 0.933·log(100 - U%)", nil, ap)
    end
    local up = C.u(d.a, d.b, dob, T, d.z / d.H)
    local u0 = d.a + (d.b - d.a) * d.z / d.H
    r:tit("Punto a z = " .. U.t("long", d.z))
    r:ec("u0", "exceso inicial", nil, u0, "pres")
    r:ec("u", "serie de Fourier en Tv", nil, up, "pres")
    if u0 > 0 then r:ec("Uz", "1 - u/u0", "1 - " .. U.n("pres", up) .. "/" .. U.n("pres", u0), 100 * (1 - up / u0), "pct") end
    r:sec("En el tiempo t")
    r:dato("t", t, "dia", U.num(t / 365.25) .. " años"); r:dato("Tv", T); r:dato("U", 100 * u, "pct", "promedio del estrato")
    if d.S > 0 then r:ec("S", "U·Sc", nil, u * d.S, "desp"); r:dato("S", u * d.S, "desp"); r:dato("Falta", (1 - u) * d.S, "desp") end
    r:sec("En z = " .. U.t("long", d.z)); r:dato("u", up, "pres", "exceso de presión"); if u0 > 0 then r:dato("Uz", 100 * (1 - up / u0), "pct") end
    local TT, tu, tt, ts = {}, {}, {}, {}
    for _, q in ipairs({ 10, 20, 30, 40, 50, 60, 70, 80, 90, 95 }) do
      local Tq = C.Tv(d.a, d.b, dob, q / 100)
      local tq = Tq * Hd ^ 2 / d.cv
      TT[#TT + 1] = { q, U.num(Tq), U.num(tq), U.num(tq / 365.25), U.n("desp", q / 100 * d.S) }
    end
    r:tabla({ "U (%)", "Tv", "t (días)", "t (años)", "S (" .. U.et("desp") .. ")" }, TT)
    local tf = math.max(1.15 * t, 1.1 * Hd ^ 2 / d.cv)
    for i = 0, 50 do local q = tf * (i / 50) ^ 2; tt[i + 1] = q; tu[i + 1] = 100 * C.U(d.a, d.b, dob, d.cv * q / Hd ^ 2) end
    r:titular(d.m == 1 and "U = " .. U.t("pct", 100 * u) or "t = " .. U.t("dia", t))
    r.v = { T = T, u = u, t = t, tt = tt, tu = tu, up = up }
  end,
  vistas = {
    { "Asentamiento o U en el tiempo", function(g, d, v)
      local y = {}
      for i, q in ipairs(v.tu) do y[i] = d.S > 0 and U.val("desp", q / 100 * d.S) or q end
      g:xy({ s = { { x = v.tt, y = y } }, marcas = { { v.t, d.S > 0 and U.val("desp", v.u * d.S) or 100 * v.u, "U = " .. U.num(100 * v.u, 3) .. "%" } }, inv = true, x0 = 0, y0 = 0,
        ex = "t (días)", ey = d.S > 0 and "S (" .. U.et("desp") .. ")" or "U (%)", nx = "t", ny = d.S > 0 and "S" or "U" })
    end },
    { "Isócronas de u", function(g, d, v)
      local s = {}
      local function iso(T, nom, c, raya)
        local x, y = {}, {}
        for i = 0, 30 do x[i + 1] = U.val("pres", C.u(d.a, d.b, d.dr == 1, T, i / 30)); y[i + 1] = U.val("long", d.H * i / 30) end
        s[#s + 1] = { x = x, y = y, nom = nom, c = c, raya = raya }
      end
      iso(v.T, "t", G.ROJO); iso(0, "u0", G.NEGRO)
      for _, T in ipairs({ 0.05, 0.1, 0.2, 0.4, 0.8 }) do iso(T, nil, G.AZUL, true) end
      g:xy({ s = s, inv = true, x0 = 0, y0 = 0, ex = "u (" .. U.et("pres") .. "); a trazos Tv = 0.05, 0.1, 0.2, 0.4, 0.8", ey = "z (" .. U.et("long") .. ")", nx = "u", ny = "z" })
    end },
    { "Curva U-Tv", function(g, d, v)
      local x, y = {}, {}
      for i = 0, 40 do x[i + 1] = 0.005 * 400 ^ (i / 40); y[i + 1] = 100 * C.U(d.a, d.b, d.dr == 1, x[i + 1]) end
      g:xy({ s = { { x = x, y = y } }, marcas = { { v.T, 100 * v.u, "Tv = " .. U.num(v.T) } }, logx = true, inv = true, y0 = 0, y1 = 100, x0 = math.min(0.005, math.max(1e-4, v.T)), ex = "Tv", ey = "U (%)", nx = "Tv", ny = "U" })
    end },
  },
}
