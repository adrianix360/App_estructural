-- mod/em1.lua - Empuje lateral: reposo, Rankine, Coulomb, cuñas de prueba y Mononobe-Okabe.
local M = require("core.mate")
local S = require("core.suelo")
local U = require("ui.unidades")
local G = require("ui.graf")
local sin, cos, tan, sqrt, atan, max, min, abs, RAD, pi = math.sin, math.cos, math.tan, math.sqrt, math.atan, math.max, math.min, math.abs, M.RAD, math.pi
local K = {}
-- Coulomb (ψ = 0) y Mononobe-Okabe. th = inclinación del trasdós con la vertical, al = relleno
function K.coulomb(f, de, th, al, act, ps)
  ps = ps or 0
  if act then
    local a = sin(f - al - ps)
    if a < 0 then return nil end
    local r = sqrt(sin(f + de) * a / (cos(de + th + ps) * cos(al - th)))
    return cos(f - th - ps) ^ 2 / (cos(ps) * cos(th) ^ 2 * cos(de + th + ps) * (1 + r) ^ 2)
  end
  local a = sin(f + al - ps)
  if a < 0 then return nil end
  local r = sqrt(sin(f + de) * a / (cos(de - th + ps) * cos(al - th)))
  if r >= 1 then return nil end
  return cos(f + th - ps) ^ 2 / (cos(ps) * cos(th) ^ 2 * cos(de - th + ps) * (1 - r) ^ 2)
end
-- Rankine con relleno inclinado y cohesión (Mazindrani y Ganjali): esfuerzo paralelo al relleno; k = c/σ'v
function K.rankine(f, be, k, act)
  local cb, cf, sf = cos(be), cos(f), sin(f)
  local d = 4 * cb * cb * (cb * cb - cf * cf) + 4 * k * k * cf * cf + 8 * k * cb * cb * sf * cf
  if d < 0 then return nil end
  return (((2 * cb * cb + 2 * k * cf * sf) + (act and -1 or 1) * sqrt(d)) / (cf * cf) - 1) * cb
end
-- sobrecargas locales sobre muro rígido: a = distancia, H, z
function K.local_(s, H, z)
  local n = z / H
  if s.t == 2 then                                    -- puntual
    local m = s.a / H
    if m <= 0.4 then return 0.28 * s.q / H ^ 2 * n * n / (0.16 + n * n) ^ 3 end
    return 1.77 * s.q / H ^ 2 * m * m * n * n / (m * m + n * n) ^ 3
  elseif s.t == 3 then                                -- lineal
    local m = s.a / H
    if m <= 0.4 then return 0.203 * s.q / H * n / (0.16 + n * n) ^ 2 end
    return 4 * s.q / (pi * H) * m * m * n / (m * m + n * n) ^ 2
  end
  if z <= 0 then return 0 end                         -- franja
  local a1, a2 = atan(s.a / z), atan((s.a + s.b) / z)
  local b, al = a2 - a1, (a1 + a2) / 2
  return 2 * s.q / pi * (b - sin(b) * cos(2 * al))
end
local TS = { "Uniforme", "Puntual", "Lineal", "Franja" }
return {
  K = K,
  cod = "EM1", nom = "Empuje lateral sobre muros", que = "K0, Rankine, Coulomb, sismo, cuñas",
  datos = {
    { "m", "Estado y método", { "Reposo K0", "Activo Rankine", "Activo Coulomb", "Pasivo Rankine", "Pasivo Coulomb" }, 2 },
    { "e", "Estratos", max = 8, tabla = { { "h", "Espesor", "long", 2, pos = true }, { "g", "γ", "peso", 17, pos = true }, { "gs", "γsat", "peso", 19.5, pos = true }, { "c", "c'", "pres", 0, min = 0 }, { "f", "φ'", "ang", 30, min = 0, max = 50 } },
      filas = { { 3, 16, 18.5, 0, 30 }, { 3, 17, 19, 0, 35 } } },
    { "nf", "Nivel freático", "long", 3, min = 0, desc = "Profundidad tras el muro; mayor que H si no hay agua" },
    { "al", "Relleno α", "ang", 0, min = 0, max = 45, desc = "Inclinación del relleno", si = function(d) return d.m > 1 end },
    { "th", "Trasdós θ", "ang", 0, min = -30, max = 45, desc = "Con la vertical; + si el suelo descansa sobre el muro", si = function(d) return d.m == 3 or d.m == 5 end },
    { "de", "Fricción δ", "ang", 20, min = 0, max = 45, desc = "Muro-suelo", si = function(d) return d.m == 3 or d.m == 5 end },
    { "oc", "OCR", nil, 1, min = 1, si = function(d) return d.m == 1 end, desc = "K0 = (1 - sen φ)·OCR^sen φ" },
    { "q", "Sobrecargas", min = 0, max = 6, nueva = { 1, 10, 0, 1 }, tabla = { { "t", "Tipo", TS, 1, an = 66 }, { "q", "q, P", function(f) local t = f and f.t or 1; return t == 2 and "fuerza" or t == 3 and "flin" or "pres" end, 10, min = 0 },
      { "a", "Dist. a", "long", 0, min = 0, desc = "Del muro al inicio de la carga", usa = function(f) return f.t > 1 end }, { "b", "Ancho", "long", 1, min = 0, usa = function(f) return f.t == 4 end } }, filas = { { 1, 10, 0, 1 } } },
    { "gr", "Tracción", { "Se desprecia", "Se incluye", "Grieta con agua" }, 1, si = function(d) return d.m == 2 or d.m == 3 end, desc = "Zona de presión negativa por cohesión" },
    { "kh", "Sismo kh", nil, 0, min = 0, max = 0.6, si = function(d) return d.m == 3 or d.m == 5 end, desc = "Mononobe-Okabe; 0 sin sismo" }, { "kv", "Sismo kv", nil, 0, min = -0.5, max = 0.5, si = function(d) return (d.m == 3 or d.m == 5) and d.kh > 0 end },
  },
  modelo = function(g, d, v)
    local H = S.alto(d.e)
    local w = 0.9 * H
    local ti, ta = tan((d.m == 3 or d.m == 5) and d.th * RAD or 0), d.m > 1 and tan(d.al * RAD) or 0
    g:mundo(-0.45 * H, w, -H, ta * w, { 2, 2, 20, 4 })
    local z = 0
    for i, e in ipairs(d.e) do
      local b = z + e.h
      g:pol({ -(H - z) * ti, -z, 99 * H, -z, 99 * H, -b, -(H - b) * ti, -b }, G.SUELO[(i - 1) % 6 + 1]); g:letra(7)
      g:txt("φ' " .. U.num(e.f) .. "  c' " .. U.n("pres", e.c), 0.12 * H, -(z + b) / 2); z = b
    end
    local x0 = -H * ti
    if ta > 0 then g:pol({ x0, 0, 99 * H, 0, 99 * H, (99 * H - x0) * ta }, G.SUELO[1]) end
    g:linea({ x0, 0, 99 * H, (99 * H - x0) * ta }, G.NEGRO)
    local t = 0.1 * H
    g:pol({ x0, 0, 0, -H, min(-t, x0 - t), -H, x0 - t, 0 }, G.CONC, G.NEGRO)
    if d.nf < H then g:agua(-(H - d.nf) * ti, 0.88 * w, -d.nf) end
    for _, q in ipairs(d.q) do
      if q.t == 1 and q.q > 0 then g:reparto(x0, w, 0, 10) elseif q.t == 4 then g:reparto(x0 + q.a, x0 + q.a + q.b, q.a * ta, 14) elseif q.t > 1 then g:flechap(g:px(x0 + q.a), g:py(q.a * ta) - 18, g:px(x0 + q.a), g:py(q.a * ta) - 1, G.NARANJA, 5) end
    end
    if v and v.P > 0 then local y = v.yb - H; local xw = -(v.yb) * ti; g:flecha(xw + 0.42 * H, y, xw, y, G.ROJO, 6); g:txt("P = " .. U.t("flin", v.P), xw + 0.1 * H, y, G.ROJO, "i", 0, -13) end
  end,
  calc = function(d, r)
    local H, gw, act = S.alto(d.e), U.gw(), d.m <= 3
    local p, l = function(v) return U.n("pres", v) end, function(v) return U.n("long", v) end
    local al, th, de = d.m > 1 and d.al * RAD or 0, d.th * RAD, d.de * RAD
    local kh = (d.m == 3 or d.m == 5) and d.kh or 0
    local kv = kh > 0 and d.kv or 0
    local q, loc = 0, {}
    for _, s in ipairs(d.q) do if s.t == 1 then q = q + s.q elseif s.q > 0 then M.exige(s.t ~= 4 or s.b > 0, "La carga en franja necesita un ancho."); loc[#loc + 1] = s end end
    local Ks, T = {}, {}
    r:tit("Coeficientes")
    local fm = ({ "K0 = (1 - sen φ')·OCR^sen φ'", al == 0 and "Ka = tan²(45 - φ'/2)" or "Ka = cos α(cos α - √(cos²α - cos²φ'))/(cos α + √(cos²α - cos²φ'))", "Ka de Coulomb con θ, δ y α", al == 0 and "Kp = tan²(45 + φ'/2)" or "Kp = cos α(cos α + √(cos²α - cos²φ'))/(cos α - √(cos²α - cos²φ'))", "Kp de Coulomb con θ, δ y α" })[d.m]
    r:txt(fm)
    for i, e in ipairs(d.e) do
      local f, k = e.f * RAD, nil
      if d.m == 1 then k = (1 - sin(f)) * d.oc ^ sin(f)
      elseif d.m == 2 or d.m == 4 then
        M.exige(al <= f + 1e-9 or e.c > 0, "Rankine exige α ≤ φ' (estrato " .. i .. ").")
        k = K.rankine(f, al, 0, act) or (al > f and 1)
      else k = M.exige(K.coulomb(f, de, th, al, act), "Coulomb no tiene solución en el estrato " .. i .. (act and ": α mayor que φ'." or ": δ y α son muy grandes para el estado pasivo.")) end
      Ks[i] = k; T[i] = { i, U.num(e.f), U.num(k), U.num(sqrt(k)) }
    end
    r:tabla({ "Estrato", "φ' (°)", "K", "√K" }, T)
    -- presión efectiva horizontal en el estrato i para σ'v
    local function sig(i, sv)
      local e = d.e[i]
      if d.m == 1 then return Ks[i] * sv end
      if (d.m == 2 or d.m == 4) and al > 0 then
        if sv <= 1e-9 then return act and -2 * e.c * tan(pi / 4 - e.f * RAD / 2) or 2 * e.c * tan(pi / 4 + e.f * RAD / 2) end
        return sv * M.exige(K.rankine(e.f * RAD, al, e.c / sv, act), "Rankine no tiene solución con este α.")
      end
      return Ks[i] * sv + (act and -2 or 2) * e.c * sqrt(Ks[i])
    end
    r:tit("Presiones")
    r:ec("σ'h", d.m == 1 and "K0·σ'v" or act and "Ka·σ'v - 2c'√Ka" or "Kp·σ'v + 2c'√Kp"); r:ec("σh", "σ'h + u")
    local Z, A, B, F = { z = {}, h = {}, u = {}, t = {}, l = {} }, 0, 0, {}
    local Pe, Me, Pu, Mu, Pl, Ml, zt = 0, 0, 0, 0, 0, 0, 0
    -- resultante de un tramo lineal de z1 a z2: fuerza y momento respecto a la base
    local function tramo(z1, z2, a, b)
      if a < 0 and b < 0 then return 0, 0 end
      if a < 0 then z1 = z1 + (z2 - z1) * -a / (b - a); a = 0 elseif b < 0 then z2 = z1 + (z2 - z1) * a / (a - b); b = 0 end
      local h = z2 - z1
      local f = (a + b) / 2 * h
      local m = a * h * (H - z1 - h / 2) + (b - a) * h / 2 * (H - z1 - 2 * h / 3)
      return f, m
    end
    local z0 = 0
    for i, e in ipairs(d.e) do
      local cor = { z0, z0 + e.h }
      if d.nf > z0 and d.nf < z0 + e.h then table.insert(cor, 2, d.nf) end
      for c = 1, #cor - 1 do
        local N = 16
        for k = 0, N do
          local z = cor[c] + (cor[c + 1] - cor[c]) * k / N
          local st, u = S.en(d.e, d.nf, gw, z, q)
          local sv = st - u
          local h = sig(i, sv)
          if k == 0 or k == N then F[#F + 1] = { l(z), p(sv), p(h), p(u), p(max(h, d.gr == 2 and h or 0) + u) } end
          Z.z[#Z.z + 1], Z.h[#Z.h + 1], Z.u[#Z.u + 1] = z, h, u
          if k > 0 then
            local n = #Z.z
            local z1, h1, u1 = Z.z[n - 1], Z.h[n - 1], Z.u[n - 1]
            local f, m
            if act and d.m > 1 and d.gr ~= 2 then
              f, m = tramo(z1, z, h1, h)
              if h1 < 0 then zt = max(zt, h < 0 and z or z1 + (z - z1) * -h1 / (h - h1)) end
            else
              f = (h1 + h) / 2 * (z - z1); m = h1 * (z - z1) * (H - z1 - (z - z1) / 2) + (h - h1) * (z - z1) / 2 * (H - z1 - 2 * (z - z1) / 3)
            end
            Pe, Me = Pe + f, Me + m
            f, m = tramo(z1, z, u1, u)
            Pu, Mu = Pu + f, Mu + m
          end
        end
      end
      z0 = z0 + e.h
    end
    r:tabla({ "z (" .. U.et("long") .. ")", "σ'v", "σ'h", "u", "σh" }, F)
    for _, s in ipairs(loc) do
      local n = 60
      for k = 1, n do local z = H * (k - 0.5) / n; local v = K.local_(s, H, z); Pl = Pl + v * H / n; Ml = Ml + v * H / n * (H - z) end
    end
    for i, z in ipairs(Z.z) do local s = 0; for _, c in ipairs(loc) do s = s + K.local_(c, H, z) end; Z.l[i] = s; Z.t[i] = ((act and d.m > 1 and d.gr ~= 2) and max(0, Z.h[i]) or Z.h[i]) + Z.u[i] + s end
    local Pg, Mg = 0, 0
    if act and d.m > 1 and d.gr == 3 and zt > 0 then Pg = gw * zt * zt / 2; Mg = Pg * (H - 2 * zt / 3) end
    -- sismo
    local Ps, Ms, ps = 0, 0, 0
    if kh > 0 then
      ps = atan(kh / (1 - kv))
      r:tit("Mononobe-Okabe")
      r:ec("ψ", "atan(kh/(1 - kv))", nil, ps / RAD, "ang")
      local L2, tot, est, z1 = {}, 0, 0, 0
      for i, e in ipairs(d.e) do
        local k = M.exige(K.coulomb(e.f * RAD, de, th, al, act, ps), "Mononobe-Okabe no tiene solución: φ' - ψ - α < 0 (estrato " .. i .. ").")
        L2[i] = { i, U.num(k), U.num(Ks[i]) }
        local n = 20
        for j = 1, n do
          local z = z1 + e.h * (j - 0.5) / n
          local _, _, sv = S.en(d.e, d.nf, gw, z, q)
          tot = tot + k * (1 - kv) * sv * e.h / n; est = est + Ks[i] * sv * e.h / n
        end
        z1 = z1 + e.h
      end
      r:tabla({ "Estrato", act and "Kae" or "Kpe", "K estático" }, L2, "m")
      Ps = tot - est; Ms = Ps * 0.6 * H
      r:ec("ΔP", act and "Σ[Kae(1 - kv) - Ka]σ'v·Δz" or "Σ[Kpe(1 - kv) - Kp]σ'v·Δz", nil, Ps, "flin"); r:txt("ΔP actúa a 0.6H de la base; el empuje estático, en su propio punto.")
    end
    local P, Mt = Pe + Pu + Pl + Pg + Ps, Me + Mu + Ml + Mg + Ms
    M.exige(abs(P) > 1e-9, "El empuje total es 0.")
    local yb = Mt / P
    r:tit("Resultante")
    r:ec("P'", "área de σ'h", nil, Pe, "flin"); if Pu > 0 then r:ec("Pw", "área de u", nil, Pu, "flin") end
    if #loc > 0 then r:ec("Pq", "área de las sobrecargas locales", nil, Pl, "flin") end
    if Pg > 0 then r:ec("P grieta", "γw·zt²/2", nil, Pg, "flin") end
    r:ec("P", "suma", nil, P, "flin"); r:ec("ȳ", "ΣP·y/P", U.n("moml", Mt) .. "/" .. U.n("flin", P), yb, "long")
    r:sec("Resultante"); r:dato("P", P, "flin", "por metro de muro"); r:dato("ȳ", yb, "long", "desde la base"); r:dato("Momento en la base", Mt, "moml")
    r:sec("Partes"); r:dato("Suelo P'", Pe, "flin"); r:dato("Agua Pw", Pu + Pg, "flin"); if #loc > 0 then r:dato("Cargas locales", Pl, "flin") end; if kh > 0 then r:dato("Sismo ΔP", Ps, "flin", "a 0.6H") end
    if zt > 0 then
      r:dato("Grieta zt", zt, "long", "profundidad con tracción")
      r:ec("zt", "donde σ'h = 0", nil, zt, "long")
    end
    if d.m == 3 or d.m == 5 then
      local w = de + (act and th or -th)
      r:sec("Componentes de P'"); r:dato("Horizontal", Pe * cos(w), "flin"); r:dato("Vertical", Pe * sin(w), "flin"); r:dato("Ángulo", w / RAD, "ang", "con la horizontal")
    elseif al > 0 then r:sec("Componentes de P'"); r:dato("Horizontal", Pe * cos(al), "flin", "P' paralela al relleno"); r:dato("Vertical", Pe * sin(al), "flin") end
    -- cuñas de prueba (activo): suelo equivalente homogéneo y seco
    local cu
    if act and d.m == 3 and d.nf >= H then
      local g, c, f = 0, 0, 0
      for _, e in ipairs(d.e) do g, c, f = g + e.g * e.h / H, c + e.c * e.h / H, f + e.f * e.h / H end
      f = f * RAD
      local xt = -H * tan(th)
      cu = { x = {}, y = {}, P = -1 }
      for k = 1, 178 do
        local ro = al + (pi / 2 - al) * k / 179
        -- cruce del plano (desde el pie) con el relleno y = H + (x - xt) tan α
        local x = (H - xt * tan(al)) / (tan(ro) - tan(al))
        local y = x * tan(ro)
        local ar = abs(xt * y - x * H) / 2
        local W = g * ar + q * max(0, x - xt)
        for _, s in ipairs(loc) do if s.t == 3 and s.a <= x - xt then W = W + s.q elseif s.t == 4 then W = W + s.q * max(0, min(s.b, x - xt - s.a)) end end
        local L = sqrt(x * x + y * y)
        local Pk = (W * sin(ro - f) - c * L * cos(f)) / cos(de + th - ro + f)
        if cos(de + th - ro + f) > 0.02 then
          cu.x[#cu.x + 1], cu.y[#cu.y + 1] = ro / RAD, Pk
          if Pk > cu.P then cu.P, cu.ro = Pk, ro / RAD end
        end
      end
      if cu.P > 0 then
        r:tit("Cuñas de prueba (Culmann)")
        r:txt("Plano de falla desde el pie a ρ con la horizontal; suelo homogéneo con promedios γ = " .. U.n("peso", g) .. ", c' = " .. p(c) .. ", φ' = " .. U.num(f / RAD) .. "°. Las cargas lineales y en franja entran como peso.")
        r:ec("P(ρ)", "[W sen(ρ - φ') - c'L cos φ']/cos(δ + θ - ρ + φ')", nil, cu.P, "flin"); r:ec("ρ crítico", "máximo de P(ρ)", nil, cu.ro, "ang")
        r:sec("Cuñas de prueba"); r:dato("Pa", cu.P, "flin"); r:dato("ρ crítico", cu.ro, "ang", "plano de falla")
      else cu = nil end
    end
    r:titular("P = " .. U.t("flin", P))
    r.v = { P = P, yb = yb, Z = Z, act = act, cu = cu, H = H }
  end,
  vistas = {
    { "Diagrama de presiones", function(g, d, v)
      local a, b, c, z = {}, {}, {}, {}
      for i, q in ipairs(v.Z.z) do z[i], a[i], b[i], c[i] = U.val("long", q), U.val("pres", v.Z.t[i]), U.val("pres", v.Z.h[i]), U.val("pres", v.Z.u[i]) end
      g:xy({ s = { { x = a, y = z, nom = "σh total" }, { x = b, y = z, nom = "σ'h" }, { x = c, y = z, nom = "u", c = G.AGUA } }, inv = true, y0 = 0, marcas = { { 0, U.val("long", v.H - v.yb), "P" } }, ex = "σ (" .. U.et("pres") .. ")", ey = "z (" .. U.et("long") .. ")", nx = "σh", ny = "z" })
    end },
    { "Muro y resultante", function(g, d, v) require("mod.em1").modelo(g, d, v) end },
    { "Cuñas de prueba P(ρ)", function(g, d, v)
      if not v.cu then g:txtp("Disponible en Activo Coulomb sin agua tras el muro.", g.x + 10, g.y + 60); return end
      local y = {}
      for i, q in ipairs(v.cu.y) do y[i] = max(0, U.val("flin", q)) end
      g:xy({ s = { { x = v.cu.x, y = y } }, marcas = { { v.cu.ro, U.val("flin", v.cu.P), "Pa = " .. U.n("flin", v.cu.P) } }, y0 = 0, ex = "ρ (°)", ey = "P (" .. U.et("flin") .. ")", nx = "ρ", ny = "P" })
    end },
  },
}
