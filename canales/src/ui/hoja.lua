-- ui/hoja.lua - Hoja con desplazamiento para resultados y memoria. Bloques:
--   "texto" | { t = título } | { k =, v =, n = } | { ec =, f =, s =, v = } | { cab =, filas = } | { chk = texto, ok = }
local T = require("ui.tema")
local D = require("ui.dialogo")
local U = require("ui.unidades")
local H = {}
local floor, max, min = math.floor, math.max, math.min

function H.nueva(bloques, w)
  local S = { L = {}, top = 0, izq = 0, ancho = 0 }
  local L, y = S.L, 0
  local function pon(s, est, x)
    for i, l in ipairs(D.ajustar(s, w - 16 - (x or 0))) do L[#L + 1] = { y = y, s = l, est = est, x = (x or 0) + (i > 1 and 10 or 0) }; y = y + 13 end
  end
  for _, b in ipairs(bloques) do
    if type(b) == "string" then pon(b)
    elseif b.t then y = y + 4; L[#L + 1] = { y = y, s = b.t, est = "tit" }; y = y + 16
    elseif b.chk then pon((b.ok and "CUMPLE: " or "NO CUMPLE: ") .. b.chk, b.ok and "ok" or "mal")
    elseif b.k then
      local n = b.n and D.largo(b.n) or 0
      local corto = 118 + D.largo(b.v) * 6.2 + 14 + n * 6.2 < w
      L[#L + 1] = { y = y, s = b.k, x = 0, k = true, v = b.v, n = corto and b.n or nil }; y = y + 13
      if b.n and not corto then pon(b.n, "nota", 12) end
    elseif b.ec then
      if b.f == "" then b.f = nil end
      local todo = b.ec .. (b.f and " = " .. b.f or "")
      if b.s and b.s ~= "" then todo = todo .. " = " .. b.s end
      if b.v then todo = todo .. " = " .. b.v end
      if D.largo(todo) * 6.2 < w - 18 then pon(todo, "ec")
      else
        pon(b.ec .. " = " .. (b.f or b.s or b.v or ""), "ec")
        if b.f and b.s and b.s ~= "" then pon("= " .. b.s, "ec", 14) end
        if b.v and (b.f or b.s) then pon("= " .. b.v, "val", 14) end
      end
      y = y + 2
    elseif b.cab then
      local x = { 0 }
      for c = 1, #b.cab do
        local n = D.largo(b.cab[c])
        for r = 1, #b.filas do n = max(n, D.largo(U.num(b.filas[r][c] or ""))) end
        x[c + 1] = x[c] + max(22, floor(n * 6 + 8))
      end
      S.ancho = max(S.ancho, x[#x] + 10)
      y = y + 2
      L[#L + 1] = { y = y, c = b.cab, xs = x, est = "cab" }; y = y + 13
      for r = 1, #b.filas do
        local f = {}
        for c = 1, #b.cab do f[c] = U.num(b.filas[r][c] or "") end
        L[#L + 1] = { y = y, c = f, xs = x, est = b.filas[r].mal and "mal" or r % 2 == 0 and "par" or "imp" }; y = y + 13
      end
      y = y + 5
    end
  end
  S.alto = y
  return S
end

function H.pintar(gc, S, x, y, w, h)
  S.h = h
  S.top = max(0, min(S.top, max(0, S.alto - h + 4)))
  S.izq = max(0, min(S.izq, max(0, S.ancho - w)))
  gc:clipRect("set", x, y, w, h)
  for _, l in ipairs(S.L) do
    local q = y + 2 + l.y - S.top
    if q > y - 14 and q < y + h then
      if l.c then
        local ox = x + 5 - S.izq
        if l.est == "cab" then T.col(gc, 190, 218, 255) elseif l.est == "par" then T.col(gc, 236, 238, 244) else T.col(gc, 255, 255, 255) end
        gc:fillRect(ox, q, l.xs[#l.xs], 13)
        gc:setFont("sansserif", l.est == "cab" and "b" or "r", 9)
        if l.est == "mal" then T.col(gc, 200, 0, 0) else T.col(gc, 20, 20, 20) end
        for c = 1, #l.c do
          local a = ox + l.xs[c] + 3
          if a < x + w and a > x - 120 then gc:drawString(l.c[c], a, q - 1, "top") end
        end
      else
        local e = l.est
        gc:setFont("sansserif", (e == "tit" or e == "val") and "b" or "r", e == "tit" and 10 or 9)
        if e == "tit" then T.col(gc, 0, 80, 160) elseif e == "mal" then T.col(gc, 200, 0, 0) elseif e == "ok" then T.col(gc, 20, 120, 40)
        elseif e == "nota" then T.col(gc, 90, 90, 110) else T.col(gc, 20, 20, 20) end
        gc:drawString(l.s, x + 6 + (l.x or 0), q - 1, "top")
        if l.k then
          local a = x + max(118, 12 + gc:getStringWidth(l.s))
          gc:setFont("sansserif", "b", 9); T.col(gc, 0, 80, 160); gc:drawString(l.v, a, q - 1, "top")
          if l.n then a = a + gc:getStringWidth(l.v) + 8; gc:setFont("sansserif", "r", 9); T.col(gc, 90, 90, 110); gc:drawString(l.n, a, q - 1, "top") end
        end
      end
    end
  end
  if S.alto > h then
    local bh = max(12, floor(h * h / S.alto))
    T.col(gc, 150, 155, 170); gc:fillRect(x + w - 4, y + floor((h - bh) * S.top / max(1, S.alto - h + 4)), 3, bh)
  end
  gc:clipRect("reset")
end
function H.mover(S, k)
  if k == "up" then S.top = S.top - 39 elseif k == "down" then S.top = S.top + 39
  elseif k == "left" then S.izq = S.izq - 60 else S.izq = S.izq + 60 end
end
return H
