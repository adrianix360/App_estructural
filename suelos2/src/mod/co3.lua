-- mod/co3.lua - Asentamiento por consolidación primaria y secundaria de un perfil de estratos.
local M = require("core.mate")
local E = require("core.esf")
local S = require("core.suelo")
local U = require("ui.unidades")
local G = require("ui.graf")
local L10, max, min = M.log10, math.max, math.min
local CAR = { "Uniforme Δσ", "Rectángulo", "Franja", "Círculo", "Terraplén", "Δσ por estrato" }
local function geo(d) return d.car > 1 and d.car < 6 end
local function dsig(d)                                 -- función Δσ(z) según la carga
  if d.car == 1 then return function() return d.q end end
  local t = ({ [2] = 6, [3] = 3, [4] = 7, [5] = 5 })[d.car]
  local c = { t = t, q = d.q, x = 0, y = 0, b = d.B, l = d.L }
  local x, y = 0, 0
  if d.pto == 2 then x, y = d.B / 2, d.car == 2 and d.L / 2 or 0; if d.car == 5 then x = d.B / 2 + d.L end end
  return function(z) z = z - d.Df; if z <= 1e-6 then return d.pto == 1 and d.q or E.uno(c, x, y, 1e-4, d.met) end; return E.uno(c, x, y, z, d.met) end
end
return {
  cod = "CO3", nom = "Asentamiento por consolidación", que = "Estratos NC y SC, Δσ, secundaria",
  datos = {
    { "e", "Estratos", max = 10, tabla = {
      { "h", "Espesor", "long", 2, pos = true }, { "g", "γ", "peso", 17, pos = true, desc = "Peso unitario sobre el agua" }, { "gs", "γsat", "peso", 19, pos = true, desc = "Peso unitario bajo el agua" },
      { "e0", "e0", nil, 0.8, pos = true }, { "cc", "Cc", nil, 0.27, min = 0, desc = "0: no se comprime (arena, roca)" }, { "cr", "Cr", nil, 0.05, min = 0, desc = "Recompresión (Cs)" },
      { "o", "OCR", nil, 1, min = 1, desc = "Solo si σ'p se da por OCR" }, { "ca", "Cα", nil, 0, min = 0, desc = "Secundaria, en e por ciclo; 0 si no" }, { "ds", "Δσ", "pres", 50, desc = "Solo si la carga se da por estrato" } },
      filas = { { 3, 16.5, 18.5, 0.7, 0, 0, 1, 0, 60 }, { 4, 17, 18.2, 0.95, 0.3, 0.05, 1, 0, 50 }, { 3, 18, 19, 0.8, 0.22, 0.04, 1.8, 0, 35 } } },
    { "nf", "Nivel freático", "long", 1.5, min = 0, desc = "Profundidad del agua" },
    { "sp", "σ'p", { "OCR de cada estrato", "Todo NC", "Nivel freático antiguo" }, 1 },
    { "na", "NF antiguo", "long", 5, min = 0, si = function(d) return d.sp == 3 end, desc = "Agua más baja en el pasado: esa σ' es la de preconsolidación" },
    { "car", "Carga", CAR, 2 },
    { "q", "q o Δσ", "pres", 100, si = function(d) return d.car ~= 6 end, desc = "Presión neta aplicada" },
    { "B", "B", "long", 4, pos = true, si = geo, desc = "Ancho, diámetro o corona" },
    { "L", "L", "long", 6, pos = true, si = function(d) return d.car == 2 or d.car == 5 end, desc = "Largo, o ancho de cada talud del terraplén" },
    { "Df", "Desplante", "long", 1, min = 0, si = geo, desc = "Profundidad donde actúa la carga" },
    { "met", "Distribución", { "Boussinesq", "Westergaard", "2:1" }, 1, si = geo },
    { "pto", "Bajo", { "El centro", "La esquina o borde" }, 1, si = function(d) return geo(d) and d.met < 3 end },
    { "ev", "Cálculo en", { "Centro del estrato", "Subestratos", "Simpson (3 puntos)" }, 2 },
    { "ns", "Subestratos", nil, 4, min = 1, max = 20, si = function(d) return d.ev == 2 end },
    { "t1", "Fin de primaria", "ano", 0, min = 0, desc = "Para la secundaria; 0 si no se calcula" },
    { "t2", "Tiempo final", "ano", 20, min = 0, si = function(d) return d.t1 > 0 end },
  },
  modelo = function(g, d, v)
    local H = S.alto(d.e)
    g:mundo(0, 0.75 * H, -H, 0, { 3, 3, 24, 3 })
    local a, b = -H, 2 * H
    g:estratos(d.e, a, b)
    local z = 0
    for i, e in ipairs(d.e) do g:letra(7); g:txtp(i .. (e.cc > 0 and "  Cc " .. U.num(e.cc) or "  arena"), g.x + 4, g:py(-z - e.h / 2) - 5); z = z + e.h end
    g:agua(a, 0.72 * H, -d.nf)
    local c = 0.375 * H
    if geo(d) then
      local w = d.car == 5 and d.B / 2 + d.L or d.B / 2
      g:rect(c - w, -d.Df, c + w, -d.Df + 0.04 * H, G.CONC, G.NEGRO); g:reparto(c - w, c + w, -d.Df + 0.04 * H, 12)
    else g:reparto(0, 0.75 * H, 0, 12) end
  end,
  calc = function(d, r)
    local gw = U.gw()
    local f, P, F = dsig(d), function(v) return U.n("pres", v) end, {}
    E.poisson(0)
    local z, tot, sec, T, Z = 0, 0, 0, {}, { z = {}, s0 = {}, sf = {}, sp = {}, S = { 0 }, zs = { 0 } }
    local H = S.alto(d.e)
    M.exige(not geo(d) or d.Df < H, "El desplante queda por debajo de los estratos.")
    r:tit("Expresiones")
    r:ec("NC", "Cc·H/(1 + e0)·log((σ'0 + Δσ)/σ'0)")
    r:ec("SC, σ'f ≤ σ'p", "Cr·H/(1 + e0)·log((σ'0 + Δσ)/σ'0)")
    r:ec("SC, σ'f > σ'p", "Cr·H/(1 + e0)·log(σ'p/σ'0) + Cc·H/(1 + e0)·log((σ'0 + Δσ)/σ'p)")
    for i, e in ipairs(d.e) do
      if e.cc > 0 then
        M.exige(e.cr <= e.cc, "Estrato " .. i .. ": Cr no puede ser mayor que Cc.")
        r:tit("Estrato " .. i .. ": z de " .. U.n("long", z) .. " a " .. U.t("long", z + e.h))
        local top = geo(d) and max(z, d.Df) or z       -- lo que está sobre el desplante no se comprime
        local alto = z + e.h - top
        local n = d.ev == 2 and math.floor(d.ns + 0.5) or 1
        local Se, Hp = 0, 0
        if alto > 1e-9 then
          for k = 1, n do
            local h = alto / n
            local zc = top + (k - 0.5) * h
            local _, u, s0 = S.en(d.e, d.nf, gw, zc)
            M.exige(s0 > 0, "El esfuerzo efectivo inicial es 0 en el estrato " .. i .. ".")
            local ds
            if d.car == 6 then ds = e.ds
            elseif d.ev == 3 then ds = (f(top) + 4 * f(zc) + f(top + alto)) / 6
            else ds = f(zc) end
            local sp = s0
            if d.sp == 1 then sp = s0 * e.o elseif d.sp == 3 then local _, _, sa = S.en(d.e, d.na, gw, zc); sp = max(s0, sa) end
            local sf = s0 + ds
            M.exige(sf > 0, "σ'0 + Δσ debe ser mayor que 0 (estrato " .. i .. ").")
            local c, st, caso, sus = h / (1 + e.e0), nil, nil, nil
            local hs = U.n("long", h) .. "/(1 + " .. U.num(e.e0) .. ")"
            if sf <= s0 then st, caso, sus = e.cr * c * L10(sf / s0), "descarga", U.num(e.cr) .. "·" .. hs .. "·log(" .. P(sf) .. "/" .. P(s0) .. ")"
            elseif sp <= s0 * 1.0001 then st, caso, sus = e.cc * c * L10(sf / s0), "NC", U.num(e.cc) .. "·" .. hs .. "·log(" .. P(sf) .. "/" .. P(s0) .. ")"
            elseif sf <= sp then st, caso, sus = e.cr * c * L10(sf / s0), "SC", U.num(e.cr) .. "·" .. hs .. "·log(" .. P(sf) .. "/" .. P(s0) .. ")"
            else st, caso = c * (e.cr * L10(sp / s0) + e.cc * L10(sf / sp)), "SC>σ'p"
              sus = hs .. "·[" .. U.num(e.cr) .. "·log(" .. P(sp) .. "/" .. P(s0) .. ") + " .. U.num(e.cc) .. "·log(" .. P(sf) .. "/" .. P(sp) .. ")]" end
            Se = Se + st
            if k == 1 or n <= 2 then
              r:txt((n > 1 and "Subestrato " .. k .. ", " or "") .. "z = " .. U.t("long", zc) .. ": u = " .. P(u) .. ", σ'0 = " .. P(s0) .. ", Δσ = " .. P(ds) .. ", σ'p = " .. P(sp) .. ", σ'f = " .. P(sf) .. " " .. U.et("pres"))
              r:ec("Sc" .. (n > 1 and k or ""), sus, nil, st, "desp")
            end
            T[#T + 1] = { n > 1 and i .. "." .. k or i, U.n("long", zc), P(s0), P(ds), P(sp), P(sf), caso, U.n("desp", st) }
            Z.S[#Z.S + 1] = tot + Se; Z.zs[#Z.zs + 1] = top + k * h
          end
        end
        r:ec("Estrato " .. i, "ΣSc", nil, Se, "desp")
        tot = tot + Se
        local Ss = 0
        if d.t1 > 0 and e.ca > 0 then
          M.exige(d.t2 > d.t1, "El tiempo final debe ser mayor que el fin de la primaria.")
          local ep = e.e0 - Se * (1 + e.e0) / e.h
          Ss = e.ca / (1 + ep) * e.h * L10(d.t2 / d.t1)
          r:ec("ep", "e0 - Δe primaria", nil, ep)
          r:ec("Ss", "Cα/(1 + ep)·H·log(t2/t1)", U.num(e.ca) .. "/(1 + " .. U.num(ep) .. ")·" .. U.n("long", e.h) .. "·log(" .. U.num(d.t2) .. "/" .. U.num(d.t1) .. ")", Ss, "desp")
          sec = sec + Ss
        end
        F[#F + 1] = { i, U.n("desp", Se), U.n("desp", Ss) }
      else Z.S[#Z.S + 1] = tot; Z.zs[#Z.zs + 1] = z + e.h end
      z = z + e.h
    end
    M.exige(#F > 0, "Ningún estrato es compresible: escriba Cc en al menos uno.")
    for k = 0, 60 do
      local q = H * k / 60
      local e, i = S.estrato(d.e, q)
      local _, _, s0 = S.en(d.e, d.nf, gw, q)
      local ds = d.car == 6 and e.ds or f(q)
      if geo(d) and q < d.Df then ds = 0 end
      local sp = s0
      if e.cc > 0 then if d.sp == 1 then sp = s0 * e.o elseif d.sp == 3 then local _, _, sa = S.en(d.e, d.na, gw, q); sp = max(s0, sa) end end
      Z.z[k + 1], Z.s0[k + 1], Z.sf[k + 1], Z.sp[k + 1] = q, s0, s0 + ds, sp
    end
    r:tit("Total")
    r:ec("Sc", "Σ de los estratos", nil, tot, "desp")
    r:sec("Asentamiento")
    r:dato("Sc primaria", tot, "desp")
    if sec > 0 then r:dato("Ss secundaria", sec, "desp"); r:dato("Total", tot + sec, "desp"); r:ec("S", "Sc + Ss", nil, tot + sec, "desp") end
    r:tabla({ "Estrato", "Sc (" .. U.et("desp") .. ")", "Ss (" .. U.et("desp") .. ")" }, F, "r")
    r:sec("Detalle (" .. U.et("pres") .. ")")
    r:tabla({ "N.º", "z (" .. U.et("long") .. ")", "σ'0", "Δσ", "σ'p", "σ'f", "Caso", "Sc (" .. U.et("desp") .. ")" }, T)
    r:titular("Sc = " .. U.t("desp", tot))
    r.v = { Z = Z, tot = tot, sec = sec }
  end,
  vistas = {
    { "Esfuerzos efectivos", function(g, d, v)
      local z, a, b, c = {}, {}, {}, {}
      for i, q in ipairs(v.Z.z) do z[i], a[i], b[i], c[i] = U.val("long", q), U.val("pres", v.Z.s0[i]), U.val("pres", v.Z.sf[i]), U.val("pres", v.Z.sp[i]) end
      g:xy({ s = { { x = a, y = z, nom = "σ'0" }, { x = b, y = z, nom = "σ'0 + Δσ" }, { x = c, y = z, nom = "σ'p", raya = true } }, inv = true, x0 = 0, y0 = 0,
        ex = "σ' (" .. U.et("pres") .. ")", ey = "z (" .. U.et("long") .. ")", nx = "σ'0", ny = "z" })
    end },
    { "Asentamiento acumulado", function(g, d, v)
      local x, y = {}, {}
      for i, s in ipairs(v.Z.S) do x[i], y[i] = U.val("desp", s), U.val("long", v.Z.zs[i]) end
      g:xy({ s = { { x = x, y = y, pts = true } }, inv = true, x0 = 0, y0 = 0, ex = "ΣSc de arriba hacia abajo (" .. U.et("desp") .. ")", ey = "z (" .. U.et("long") .. ")", nx = "S", ny = "z" })
    end },
    { "Incremento Δσ", function(g, d, v)
      local x, y = {}, {}
      for i, q in ipairs(v.Z.z) do x[i], y[i] = U.val("pres", v.Z.sf[i] - v.Z.s0[i]), U.val("long", q) end
      g:xy({ s = { { x = x, y = y } }, inv = true, x0 = 0, y0 = 0, ex = "Δσ (" .. U.et("pres") .. ")", ey = "z (" .. U.et("long") .. ")", nx = "Δσ", ny = "z" })
    end },
  },
}
