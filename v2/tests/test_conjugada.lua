-- tests/test_conjugada.lua: memoria del metodo de la viga conjugada (src/metodos/conjugada.lua).
-- La referencia es rigidez (S.resolver y core.esfuerzos).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_conjugada.lua
local S = require("core.solver")
local E = require("core.esfuerzos")
local R = require("metodos.conjugada")
local abs, max = math.abs, math.max

local total, fallos = 0, 0
local function cierto(nombre, cond, detalle)
  total = total + 1
  if not cond then
    fallos = fallos + 1
    if fallos <= 40 then print("  FALLA " .. nombre .. (detalle and (" (" .. tostring(detalle) .. ")") or "")) end
  end
end
local function cerca(nombre, v, e, tol, esc)
  if type(v) ~= "number" then return cierto(nombre, false, "no es numero: " .. tostring(v)) end
  local den = max(abs(e), esc or 0, 1e-12)
  cierto(nombre, abs(v - e) <= (tol or 1e-6) * den, "obtenido " .. v .. " esperado " .. e)
end

local U1 = { F = 1, uF = "kN", uM = "kN·m", E = 1e-6, uE = "GPa", A = 1e4, uA = "cm²", I = 1e8, uI = "cm4",
  D = 1000, uD = "mm" }
local UN = { F = 1000, uF = "N", uM = "N·m", E = 1000, uE = "Pa", A = 1, uA = "m²", I = 1, uI = "m4",
  D = 1, uD = "m" }

---------------------------------------------------------------------- esquema
local function texto_ok(nombre, s)
  local bien = type(s) == "string" and s ~= ""
  if bien and s ~= "-" then
    local l = " " .. s:lower() .. " "
    bien = not (l:find("[^%a]nan[^%a]") or l:find("[^%a]inf[^%a]") or l:find("%-0[^%.%de]")
      or l:find("%-0$") or l:find("−0[^%.%d]"))
  end
  cierto(nombre .. ": texto valido", bien, s)
end

local function esquema(nombre, B)
  cierto(nombre .. ": hay bloques", type(B) == "table" and #B > 0)
  for _, b in ipairs(B) do
    if b.t == "h" or b.t == "p" or b.t == "ec" or b.t == "ok" or b.t == "mal" then
      texto_ok(nombre, b.s)
    elseif b.t == "tab" then
      cierto(nombre .. ": columnas", #b.cab >= 1 and #b.cab <= 6)
      for _, c in ipairs(b.cab) do texto_ok(nombre, c) end
      for _, f in ipairs(b.filas) do
        cierto(nombre .. ": largo de fila", #f == #b.cab, #f .. "/" .. #b.cab)
        for _, c in ipairs(f) do texto_ok(nombre, c) end
      end
    elseif b.t == "mat" then
      texto_ok(nombre, b.s); texto_ok(nombre, b.u)
      cierto(nombre .. ": filas de " .. b.s, #b.m == #b.fil)
      for _, f in ipairs(b.m) do
        cierto(nombre .. ": columnas de " .. b.s, #f == #b.col, #f .. "/" .. #b.col)
        for _, v in ipairs(f) do
          cierto(nombre .. ": numero en " .. b.s, type(v) == "number" and v == v and abs(v) < math.huge
            and not (v == 0 and 1 / v < 0), v)
        end
      end
    else
      cierto(nombre .. ": tipo de bloque", false, b.t)
    end
  end
end

local function mat(B, s) for _, b in ipairs(B) do if b.t == "mat" and b.s == s then return b end end end
local function tabla(B, cab1)
  for _, b in ipairs(B) do if b.t == "tab" and b.cab[1] == cab1 then return b end end
end
local function tabla_nodos(B)
  for _, b in ipairs(B) do if b.t == "tab" and b.cab[3] == "θ [rad]" then return b end end
end
local function texto(B)
  local t = {}
  for _, b in ipairs(B) do
    if b.s then t[#t + 1] = b.s end
    if b.t == "tab" then for _, f in ipairs(b.filas) do t[#t + 1] = table.concat(f, " | ") end end
  end
  return table.concat(t, "\n")
end

---------------------------------------------------------------------- lectura de textos
-- evalua una expresion mostrada con las variables de env
local function expr(s, env)
  s = s:gsub("−", "-"):gsub("·", "*")
  local f = loadstring("return " .. s)
  if not f then return nil end
  setfenv(f, env or {})
  local ok, v = pcall(f)
  if ok then return v end
end
-- suma de los valores absolutos de los terminos (escala de la cancelacion)
local function magnitud(s, env)
  local mag = 0
  s = s:gsub("e%-", "E_"):gsub("−", "-")
  for t in (s .. " + "):gmatch("(.-) [%+%-] ") do mag = mag + abs(expr((t:gsub("E_", "e-")), env) or 0) end
  return mag
end

local function ultimo_igual(s) return s:match("^.* = (.*)$") end

---------------------------------------------------------------------- referencia: rigidez
local function orden_x(m)
  local o = {}
  for i = 1, #m.nodos do o[i] = i end
  table.sort(o, function(a, b) return m.nodos[a].x < m.nodos[b].x end)
  return o
end
-- v, θ, M de la viga en la abscisa X (desde el extremo izquierdo); izq = lado izquierdo de un nodo
local function exacto(m, res, X, izq)
  local o = orden_x(m)
  local X0 = m.nodos[o[1]].x
  X = X + X0
  for e, b in ipairs(m.barras) do
    local x0, x1 = m.nodos[b.ni].x, m.nodos[b.nj].x
    local s = x1 > x0 and 1 or -1
    local a, z = math.min(x0, x1), max(x0, x1)
    if (X > a + 1e-9 and X < z - 1e-9) or (abs(X - a) <= 1e-9 and (not izq or a == X0))
        or (abs(X - z) <= 1e-9 and (izq or z == m.nodos[o[#o]].x)) then
      local d = (X - x0) * s
      d = math.min(max(d, 0), (x1 - x0) * s)
      local _, _, M, th, v = E.eval(res, e, d)
      return v * s, th, s * M
    end
  end
  error("fuera de la viga " .. X)
end

---------------------------------------------------------------------- revision completa
local TITULOS = { "Datos", "Viga conjugada", "Carga elástica", "Reacciones conjugadas", "Giro y flecha",
  "Comprobación" }
local directos, saltos, verifs, sustituciones, despejes = 0, 0, 0, 0, 0

-- partes de "lhs = e1 = e2 ... = resultado unidad"; devuelve los trozos y la unidad del ultimo
local function partes(s)
  local p = {}
  for t in (s .. " = "):gmatch("(.-) = ") do p[#p + 1] = t end
  local ud = p[#p]:match(" (rad)$") or p[#p]:match(" (1/m)$") or p[#p]:match(" (m)$")
  if ud then p[#p] = p[#p]:sub(1, -#ud - 2) end
  return p, ud
end
local function numero(s, env)
  local v = expr(s, env)
  if type(v) == "number" then return v end
end

-- incognitas con apostrofo -> nombres de variable
local function var(s) return (s:gsub("([VM])'([AIE])", "%1%2")) end

-- cada igualdad numerica mostrada debe cuadrar. "X = expr" y la siguiente "X = valor" tambien, y las
-- ecuaciones con una incognita (V'A, V'I, M'I) se comprueban con el valor despejado mas abajo.
local function cuadran(nombre, B, esc)
  local prev, env = nil, {}
  for i, b in ipairs(B) do
    if b.t == "ec" and not b.s:find("^M%d") and not b.s:find(", x = ", 1, true) and not b.s:find("^Σ[FM]' = ")
        and not b.s:find("dV'/dx", 1, true) then
      local p, ud = partes(var(b.s))
      local e = esc[ud or ""]
      local nums = {}
      for k = 1, #p do
        local v = numero(p[k], env)
        if v then nums[#nums + 1] = v end
      end
      local inc = #p == 2 and numero(p[1]) and p[2]:match("[VM][AI]")
      if p[1]:find("·s", 1, true) and not p[1]:find("^[%a]") and #p == 2 then
        local s = tonumber((B[i + 1].s:match("^s = (%S+) m")))
        local v = s and numero(p[1], { s = s })
        cierto(nombre .. ": ecuacion en s legible", v, b.s)
        if v then cerca(nombre .. ": carga acumulada " .. b.s, v, tonumber(p[2]), 1e-5, esc.rad) end
      elseif inc then
        local val
        for k = i + 1, math.min(i + 8, #B) do
          if B[k].t == "ec" then
            local q = partes(var(B[k].s))
            if q[1] == inc then val = tonumber((q[#q])); break end
          end
        end
        cierto(nombre .. ": se despeja " .. inc, val, b.s)
        local der = val and numero(p[2], { [inc] = val })
        cierto(nombre .. ": ecuacion legible " .. b.s, der)
        if der then
          despejes = despejes + 1
          cerca(nombre .. ": equilibrio " .. b.s, der, numero(p[1]), 2e-5, max(esc.m, esc.rad))
        end
        prev = nil
      else
        if prev and prev.lhs == p[1] and #nums >= 1 then table.insert(nums, 1, prev.v) end
        for k = 2, #nums do
          sustituciones = sustituciones + 1
          cerca(nombre .. ": cuadra " .. b.s, nums[k - 1], nums[k], 2e-5, e)
        end
        if #p == 2 and not p[1]:find("[%(·]") and p[2]:find("^[%-%d]") then
          cierto(nombre .. ": legible " .. b.s, #nums >= 1)
          prev = { lhs = p[1], v = nums[#nums] }
        else
          prev = nil
        end
      end
    end
  end
end

local function revisar(nombre, m, u)
  u = u or U1
  local res, err = S.resolver(m)
  if not res then return cierto(nombre .. ": resolver", false, err and err.msg) end
  local si, por = R.aplica(m, res)
  cierto(nombre .. ": aplica", si == true, por)
  if not si then return end
  local ok, doc = pcall(R.generar, m, res, u)
  if not ok then return cierto(nombre .. ": generar", false, doc) end
  cierto(nombre .. ": capitulos", doc.metodo == "Viga conjugada" and #doc.caps == 6, #doc.caps)
  cierto(nombre .. ": sin sistema CAS", doc.sistema == nil)
  local caps = {}
  for i, c in ipairs(doc.caps) do
    cierto(nombre .. ": titulo", c.titulo == TITULOS[i] and type(c.bloques) == "function", c.titulo)
    local okc, B = pcall(c.bloques)
    if not okc then return cierto(nombre .. ": " .. c.titulo, false, B) end
    esquema(nombre .. "/" .. c.titulo, B)
    for _, b in ipairs(B) do cierto(nombre .. ": sin mal", b.t ~= "mal", b.s) end
    caps[i] = B
  end
  local F = u.F
  local o = orden_x(m)
  local X0 = m.nodos[o[1]].x
  local L = m.nodos[o[#o]].x - X0

  local ev, et, eM = 1e-9, 1e-9, 1e-3
  for k = 0, 400 do
    local v, th, M = exacto(m, res, L * k / 400)
    ev, et, eM = max(ev, abs(v)), max(et, abs(th)), max(eM, abs(M))
  end
  local esc = { rad = et, m = max(ev, et * L * 0.1), ["1/m"] = et / L, [""] = et }

  -- tramos de la carga elastica: posiciones exactas a partir de las h mostradas
  local tramos, cur, x = {}, nil, 0
  for _, b in ipairs(caps[3]) do
    if b.t == "h" then
      cur = tonumber(b.s:match("^Tramo (%d+):"))
      if cur then tramos[cur] = {} end
    elseif b.t == "ec" and cur then
      local t = tramos[cur]
      local h = b.s:match("^h = (%S+) m$")
      if h then
        t.x0, t.h = x, tonumber(h)
        x = x + t.h
        for _, n in ipairs(m.nodos) do if abs(n.x - X0 - x) < 1e-5 then x = n.x - X0 end end
        t.x1 = x
      end
      local s = b.s:match("^W%d+ = (%S+) rad$")
      if s then t.S = tonumber(s) end
      local q = b.s:match("^Q%d+ = (%S+) m$")
      if q then t.Q = tonumber(q) end
      local c = b.s:match("^xc%d+ = .* = (%S+) m$")
      if c then t.xc = tonumber(c) end
      local ei = b.s:match("^EI%d+ = (%S+)$")
      if ei then t.EI = tonumber(ei) end
      local k = b.s:match("^κ%d+ = (%S+) 1/m$")
      if k then t.kap = tonumber(k) end
    elseif b.t == "tab" and cur and b.cab[2] == "w' [1/m]" then
      tramos[cur].w = b.filas
    end
  end
  local nt = #tramos
  cierto(nombre .. ": hay tramos", nt >= 1)
  cerca(nombre .. ": termina en L", x, L, 1e-5)
  for k, t in ipairs(tramos) do
    local v0, th0 = exacto(m, res, t.x0)
    local v1, th1 = exacto(m, res, t.x1, true)
    t.v0, t.th0, t.v1, t.th1 = v0, th0, v1, th1
    cerca(nombre .. ": W tramo " .. k, t.S, th1 - th0, 1e-5, et)
    cerca(nombre .. ": Q tramo " .. k, t.Q, t.S * t.h - (v1 - v0 - th0 * t.h), 1e-5, max(ev, et * t.h))
    if t.xc then cerca(nombre .. ": centroide " .. k, t.S * (t.xc - t.x0), t.Q, 1e-5, max(ev, et * t.h)) end
    -- w' mostrada en los bordes = M/EI + κ
    local _, _, M0 = exacto(m, res, t.x0 + 1e-5 * t.h)
    local _, _, M1 = exacto(m, res, t.x1 - 1e-5 * t.h)
    for j, M in ipairs({ M0, M1 }) do
      cerca(nombre .. ": w' " .. k, tonumber(t.w[j][2]), M * F / t.EI + (t.kap or 0), 1e-4,
        max(eM * F / t.EI, abs(t.kap or 0)))
    end
  end
  if texto(caps[3]):find("no se usa posición", 1, true) then directos = directos + 1 end

  -- M(x) y M(s) contra E.eval
  local k, nx, ns = 0, 0, 0
  for _, b in ipairs(caps[3]) do
    if b.t == "h" then
      k = tonumber(b.s:match("^Tramo (%d+):")) or 0
    elseif b.t == "ec" and k > 0 then
      local px, ps = b.s:match("^M%d+%(x%) = (.*)$"), b.s:match("^M%d+%(s%) = (.*)$")
      local t = tramos[k]
      for _, f in ipairs({ 0.21, 0.83 }) do
        local X = t.x0 + f * t.h
        local _, _, M = exacto(m, res, X)
        local s = px or ps
        if s then
          local env = { x = X, s = X - t.x0 }
          cerca(nombre .. ": M " .. s, expr(s, env), M * F, 1e-4, max(eM * F * 0.1, magnitud(s, env) * 2e-2))
        end
      end
      if px then nx = nx + 1 end
      if ps then ns = ns + 1 end
    end
  end
  cierto(nombre .. ": un M por tramo", nx == nt and ns == nt, nx .. "/" .. nt)

  for i = 3, 5 do cuadran(nombre .. "/" .. TITULOS[i], caps[i], esc) end

  -- reacciones conjugadas contra E.eval
  local xI, nsistemas = 0, 0
  for _, b in ipairs(caps[4]) do
    if b.t == "h" then
      local n = b.s:match("^Segmento %d+: nodo (%d+) a ")
      xI = n and (m.nodos[tonumber(n)].x - X0) or 0
    elseif b.t == "ec" then
      local p = partes(b.s)
      local v = tonumber((p[#p]))
      if p[1] == "V'I" then
        local _, th = exacto(m, res, xI)
        cerca(nombre .. ": V'I " .. b.s, v, th, 1e-4, et); nsistemas = nsistemas + 1
      elseif p[1] == "M'I" then
        cerca(nombre .. ": M'I " .. b.s, v, (exacto(m, res, xI)), 1e-4, ev)
      elseif p[1] == "F'0" then
        local _, th = exacto(m, res, 0)
        cerca(nombre .. ": F'0", v, th, 1e-4, et)
      elseif p[1] == "M'0" then cerca(nombre .. ": M'0", v, (exacto(m, res, 0)), 1e-4, ev)
      elseif p[1] == "F'L" then
        local _, th = exacto(m, res, L, true)
        cerca(nombre .. ": F'L", v, -th, 1e-4, et)
      elseif p[1] == "M'L" then cerca(nombre .. ": M'L", v, (exacto(m, res, L, true)), 1e-4, ev)
      elseif p[1] == "ΣF'" or p[1] == "ΣM'" then
        local s = b.s:match("^.- = (.*)$")
        local val = numero(s)
        cierto(nombre .. ": equilibrio total legible", val, s)
        if val then
          cierto(nombre .. ": equilibrio total " .. p[1], abs(val) <= 3e-5 * max(magnitud(s), p[1] == "ΣF'" and et or ev), val)
        end
      end
    elseif b.t == "ok" then
      verifs = verifs + 1
    elseif b.t == "tab" then
      for _, fila in ipairs(b.filas) do
        local i, lado = fila[1]:match("^(%d+) ?(%a*)$")
        local X = m.nodos[tonumber(i)].x - X0
        cerca(nombre .. ": x de reacción", tonumber(fila[2]), X, 1e-4, L)
        if fila[3] ~= "-" then
          local e
          if X <= 1e-9 then local _, th = exacto(m, res, 0); e = th
          elseif X >= L - 1e-9 then local _, th = exacto(m, res, L, true); e = -th
          else
            local _, a = exacto(m, res, X, true)
            local _, z = exacto(m, res, X)
            e = z - a
            saltos = saltos + 1
          end
          cerca(nombre .. ": F' nodo " .. i, tonumber(fila[3]), e, 1e-4, et)
        end
        if fila[4] ~= "-" then cerca(nombre .. ": M' nodo " .. i, tonumber(fila[4]), (exacto(m, res, X)), 1e-4, ev) end
      end
    end
  end
  cierto(nombre .. ": hay V'I por segmento", nsistemas >= 1)
  cierto(nombre .. ": equilibrio total", texto(caps[4]):find("en equilibrio", 1, true))
  local hiper = texto(caps[2]):find("hiperestática", 1, true) ~= nil
  cierto(nombre .. ": verifica sobrantes", not hiper or texto(caps[4]):find("sobrantes", 1, true))

  -- giros y flechas de nodo a nodo
  local B
  for _, b in ipairs(caps[5]) do
    if b.t == "p" then
      local n = b.s:match("^B = nodo (%d+) ")
      B = n and (m.nodos[tonumber(n)].x - X0)
      if b.s:find("^Inicio") or b.s:find("^M' es") or b.s:find("^La mayor") then B = nil end
    elseif b.t == "ec" and B then
      local p = partes(b.s)
      local v = tonumber((p[#p]))
      local ve, the = exacto(m, res, B, true)
      if p[1] == "V'B" then cerca(nombre .. ": V'B " .. b.s, v, the, 1e-4, et)
      elseif p[1] == "M'B" then cerca(nombre .. ": M'B " .. b.s, v, ve, 1e-4, ev) end
    end
  end

  -- reacciones reales
  for _, f in ipairs(caps[3]) do
    if f.t == "tab" and f.cab[3] and f.cab[3]:find("^Ry") then
      for _, fila in ipairs(f.filas) do
        local i = tonumber(fila[1])
        if fila[3] ~= "-" then cerca(nombre .. ": Ry " .. i, tonumber(fila[3]), res.reac[i].ry * F, 1e-4, eM * F * 1e-2) end
        if fila[4] ~= "-" then cerca(nombre .. ": M " .. i, tonumber(fila[4]), res.reac[i].mz * F, 1e-4, eM * F * 1e-2) end
      end
    end
  end

  -- tabla de nodos
  local tn = tabla_nodos(caps[5])
  cierto(nombre .. ": todos los nodos", #tn.filas >= #m.nodos)
  for _, f in ipairs(tn.filas) do
    local i, lado = f[1]:match("^(%d+) ?(%a*)$")
    i = tonumber(i)
    local v, th = exacto(m, res, m.nodos[i].x - X0, lado == "izq")
    cerca(nombre .. ": θ nodo " .. f[1], tonumber(f[3]), th, 1e-4, et)
    cerca(nombre .. ": v nodo " .. f[1], tonumber(f[4]), v * u.D, 1e-4, ev * u.D)
  end
  cierto(nombre .. ": una equivalencia por nodo", #tabla(caps[2], "Nodo").filas == #m.nodos)

  -- flecha maxima contra muestreo fino
  local vmax = 0
  for k2 = 0, 4000 do
    local v = exacto(m, res, L * k2 / 4000)
    if abs(v) > abs(vmax) then vmax = v end
  end
  local mostrado
  for _, b in ipairs(caps[5]) do
    local a, z = (b.s or ""):match("^v máx = (%S+) " .. u.uD .. " en x = (%S+) m$")
    if a then mostrado = { v = tonumber(a) / u.D, x = tonumber(z) } end
  end
  if mostrado then
    cierto(nombre .. ": flecha maxima >= muestreo", abs(mostrado.v) >= abs(vmax) * (1 - 2e-4),
      mostrado.v .. " " .. vmax)
    cerca(nombre .. ": flecha maxima = muestreo", abs(mostrado.v), abs(vmax), 2e-3, ev)
    cerca(nombre .. ": flecha en x máx", mostrado.v, (exacto(m, res, math.min(mostrado.x, L))), 3e-3, ev)
  else
    cierto(nombre .. ": sin flecha maxima solo si no hay flecha", abs(vmax) <= 1e-9, vmax)
  end

  local nok = 0
  for _, b in ipairs(caps[6]) do if b.t == "ok" then nok = nok + 1 end end
  cierto(nombre .. ": comprobacion ok", nok == 1, nok)
  return caps, mostrado
end

---------------------------------------------------------------------- modelos
local EMP = { ux = true, uy = true, rz = true }
local PIN = { ux = true, uy = true }
local ROD = { uy = true }
local function modelo(nodos, barras)
  local m = { ver = 1, nodos = {}, barras = {} }
  for i, n in ipairs(nodos) do m.nodos[i] = { x = n[1], y = n[2], apoyo = n[3], carga = n[4] } end
  for i, b in ipairs(barras) do
    local t = { ni = b[1], nj = b[2], tipo = "portico", E = 2e8, A = 0.01, I = 1e-4, cargas = {} }
    for k, v in pairs(b[3] or {}) do t[k] = v end
    m.barras[i] = t
  end
  return m
end
local function w(v, a, b, v2, dir) return { t = "w", a = a or 0, b = b, w1 = v, w2 = v2 or v, dir = dir or "GY" } end
local function P(p, a, dir) return { t = "P", a = a, p = p, dir = dir or "GY" } end

local function v_de(caps, nodo)
  for _, f in ipairs(tabla_nodos(caps[5]).filas) do
    if f[1] == nodo then return tonumber(f[4]), tonumber(f[3]) end
  end
end
local EI = 2e8 * 1e-4

local function equiv(caps, k) return table.concat(tabla(caps[2], "Nodo").filas[k], " | ") end

print("== valores de libro")
for _, u in ipairs({ U1, UN }) do
  local s = u == UN and " (N)" or ""
  local m = modelo({ { 0, 0, PIN }, { 6, 0, ROD } }, { { 1, 2, { cargas = { w(-10, 0, 6) } } } })
  local c, mx = revisar("simple con w" .. s, m, u)
  cerca("flecha 5wL^4/384EI" .. s, mx.v, -5 * 10 * 6 ^ 4 / (384 * EI), 1e-4)
  cerca("x = L/2", mx.x, 3, 1e-4)
  local _, th = v_de(c, "1")
  cerca("θA = -wL^3/24EI" .. s, th, -10 * 216 / (24 * EI), 1e-4)
  cierto("carga acumulada", texto(c[5]):find("debe sumar −V'A", 1, true))
  cierto("articulado", equiv(c, 1) == "1 | articulado | articulado | M' = 0", equiv(c, 1))
  cierto("reacciones F'", tabla(c[4], "Nodo").filas[1][4] == "-" and #tabla(c[4], "Nodo").filas == 2)

  m = modelo({ { 0, 0, EMP }, { 4, 0, nil, { fy = -12 } } }, { { 1, 2 } })
  local c2, mx2 = revisar("voladizo P" .. s, m, u)
  cerca("PL^3/3EI" .. s, mx2.v, -12 * 64 / (3 * EI), 1e-4)
  local v, th2 = v_de(c2, "2")
  cerca("v punta" .. s, v / u.D, -12 * 64 / (3 * EI), 1e-4)
  cerca("θ = -PL^2/2EI" .. s, th2, -12 * 16 / (2 * EI), 1e-4)
  cierto("empotramiento", texto(c2[4]):find("empotramiento", 1, true))
  cierto("empotrado -> libre", equiv(c2, 1) == "1 | empotrado | libre | V' = 0, M' = 0", equiv(c2, 1))
  cierto("libre -> empotrado", equiv(c2, 2) == "2 | libre | empotrado | nada", equiv(c2, 2))
  local r = tabla(c2[4], "Nodo").filas
  cierto("reacción en el empotrado conjugado", #r == 1 and r[1][1] == "2" and r[1][3] ~= "-" and r[1][4] ~= "-")

  -- mismo voladizo empotrado a la derecha: se retrocede
  m = modelo({ { 0, 0, nil, { fy = -12 } }, { 4, 0, EMP } }, { { 1, 2 } })
  local c3, mx3 = revisar("voladizo al otro lado" .. s, m, u)
  cerca("PL^3/3EI retrocediendo" .. s, mx3.v, -12 * 64 / (3 * EI), 1e-4)
  cierto("vuelve al inicio", texto(c3[4]):find("V'I = V'E − ΣW", 1, true))

  m = modelo({ { 0, 0, PIN }, { 3, 0, nil, { fy = -20 } }, { 6, 0, ROD } }, { { 1, 2 }, { 2, 3 } })
  local c4, mx4 = revisar("P central" .. s, m, u)
  local _, th4 = v_de(c4, "1")
  cerca("θA = -PL^2/16EI" .. s, th4, -20 * 36 / (16 * EI), 1e-4)
  cerca("PL^3/48EI" .. s, mx4.v, -20 * 216 / (48 * EI), 1e-4)
  cierto("dos apoyos", texto(c4[4]):find("ΣM' en B del trozo A-B", 1, true))
end

print("== casos a mano")
do
  local m = modelo({ { 0, 0, PIN }, { 6, 0, ROD }, { 8, 0, nil, { fy = -15 } } },
    { { 1, 2, { cargas = { w(-10, 0, 6) } } }, { 2, 3 } })
  revisar("con voladizo", m); revisar("con voladizo (N)", m, UN)

  -- momentos iguales en los extremos: área nula con momento de área
  m = modelo({ { 0, 0, PIN, { mz = 30 } }, { 6, 0, ROD, { mz = 30 } } }, { { 1, 2 } })
  local antes = directos
  revisar("área nula", m); revisar("área nula (N)", m, UN)
  cierto("sin posición", directos == antes + 2, directos)

  m = modelo({ { 0, 0, EMP }, { 4, 0 }, { 9, 0, ROD } },
    { { 1, 2, { rot_j = true, cargas = { w(-8, 0, 4) } } }, { 2, 3, { cargas = { P(-20, 2) } } } })
  local c = revisar("Gerber", m); revisar("Gerber (N)", m, UN)
  cierto("dos giros en la rótula", v_de(c, "2 izq") and v_de(c, "2 der"), texto(c[5]))
  cierto("rótula -> apoyo", equiv(c, 2) == "2 | rótula | apoyo interm. | nada", equiv(c, 2))
  cierto("salto", texto(c[4]):find("R'1 = ", 1, true))
  cierto("momento del vecino", texto(c[4]):find("ya hallado", 1, true))
  cierto("Gerber isostática", texto(c[3]):find("isostática", 1, true))

  -- Gerber con dos rótulas: el tramo central cuelga de los dos extremos
  m = modelo({ { 0, 0, PIN }, { 5, 0, ROD }, { 7, 0 }, { 11, 0 }, { 13, 0, ROD }, { 18, 0, ROD } },
    { { 1, 2, { cargas = { w(-6, 0, 5) } } }, { 2, 3, { rot_j = true } }, { 3, 4, { cargas = { w(-6, 0, 4) } } },
      { 4, 5, { rot_i = true } }, { 5, 6, { cargas = { P(-10, 2) } } } })
  c = revisar("Gerber colgado", m); revisar("Gerber colgado (N)", m, UN)
  cierto("tres segmentos", texto(c[4]):find("Paso 3.", 1, true))
  cierto("apoyo -> rótula", equiv(c, 2) == "2 | apoyo | rótula | M' = 0", equiv(c, 2))

  -- el primer segmento depende del segundo (una sola flecha propia)
  m = modelo({ { 0, 0, PIN }, { 3, 0 }, { 6, 0, ROD }, { 10, 0, ROD } },
    { { 1, 2, { rot_j = true, cargas = { w(-6, 0, 3) } } }, { 2, 3 }, { 3, 4, { cargas = { P(-10, 2) } } } })
  c = revisar("suspendido", m)
  cierto("orden 2 primero", texto(c[4]):find("Segmento 2.-.*Segmento 1") ~= nil)

  -- rótula sobre un apoyo
  m = modelo({ { 0, 0, EMP }, { 5, 0, ROD }, { 11, 0, ROD } },
    { { 1, 2, { rot_j = true, cargas = { w(-9, 0, 5) } } }, { 2, 3, { cargas = { P(-20, 2) } } } })
  c = revisar("rótula en apoyo", m)
  cierto("rótula en apoyo -> simple", equiv(c, 2) == "2 | rótula y apoyo | apoyo simple | M' = 0", equiv(c, 2))

  -- apoyo guiado (solo giro) en un extremo
  m = modelo({ { 0, 0, { ux = true, rz = true } }, { 5, 0, ROD } }, { { 1, 2, { cargas = { w(-6, 0, 5) } } } })
  c = revisar("guiado", m)
  cierto("guiado", equiv(c, 1) == "1 | guiado | guiado | V' = 0", equiv(c, 1))

  m = modelo({ { 0, 0, EMP }, { 5, 0, ROD }, { 11, 0, ROD } },
    { { 1, 2, { cargas = { w(-9, 0, 5) } } }, { 2, 3, { cargas = { P(-20, 2) } } } })
  antes = verifs
  c = revisar("hiperestática", m); revisar("hiperestática (N)", m, UN)
  cierto("verifica", verifs >= antes + 4 and texto(c[4]):find("sobrantes", 1, true))
  cierto("rigidez", texto(c[3]):find("por rigidez", 1, true))

  m.barras[2].I = 3e-4
  c = revisar("EI variable", m); revisar("EI variable (N)", m, UN)
  cierto("EI por tramo", texto(c[3]):find("EI1 = 20000\n", 1, true) and texto(c[3]):find("= 60000", 1, true))

  m.barras[2].I = 1e-4
  m.nodos[2].apoyo = { uy = true, dy = -0.01 }
  c = revisar("asentamiento", m); revisar("asentamiento (N)", m, UN)
  cierto("momento concentrado", texto(c[2]):find("asentamiento. En la conjugada es un momento concentrado", 1, true)
    and texto(c[2]):find("M' = v = -0.01 m", 1, true))
  m.nodos[1].apoyo = { ux = true, uy = true, rz = true, drz = 0.002 }
  c = revisar("giro impuesto", m)
  cierto("texto giro", texto(c[4]):find("giro impuesto", 1, true))
  cierto("fuerza concentrada", texto(c[2]):find("V' = θ = 0.002 rad", 1, true))

  m = modelo({ { 0, 0, PIN }, { 6, 0, ROD } }, { { 1, 2, { cargas = { { t = "T", dg = 25, h = 0.35 } } } } })
  c = revisar("gradiente", m); revisar("gradiente (N)", m, UN)
  cierto("texto κ", texto(c[3]):find("Gradiente térmico", 1, true))
  local _, mx = revisar("gradiente 2", m)
  cerca("flecha térmica κL²/8", abs(mx.v), 1.2e-5 * 25 / 0.35 * 36 / 8, 1e-4)

  m = modelo({ { 0, 0, EMP }, { 4, 0, { ky = 3000 }, { fy = -10 } } }, { { 1, 2 } })
  c = revisar("resorte", m); revisar("resorte (N)", m, UN)
  cierto("momento de resorte", texto(c[2]):find("resorte: v = −R/k", 1, true))
  m = modelo({ { 0, 0, { ky = 3000 } }, { 4, 0, { ky = 5000 } } }, { { 1, 2, { cargas = { w(-6, 0, 4) } } } })
  m.nodos[1].apoyo.ux = true
  c = revisar("dos resortes", m)
  cierto("texto resorte", texto(c[4]):find("resorte", 1, true))
  m = modelo({ { 0, 0, { ux = true, uy = true, kr = 5000 } }, { 5, 0, ROD } }, { { 1, 2, { cargas = { w(-6, 0, 5) } } } })
  c = revisar("resorte de giro", m)
  cierto("texto resorte de giro", texto(c[4]):find("resorte de giro", 1, true))

  revisar("al revés", modelo({ { 9, 0, ROD }, { 0, 0, PIN }, { 5, 0, ROD } },
    { { 3, 2, { cargas = { w(-6, 1, 4, -2), P(-10, 1), { t = "T", dg = 10, h = 0.3 } } } }, { 1, 3, { cargas = { P(-8, 1) } } } }))
  revisar("sin cargas", modelo({ { 0, 0, EMP }, { 6, 0, ROD } }, { { 1, 2 } }))
  local nodos, barras = {}, {}
  for i = 1, 9 do nodos[i] = { 2 * (i - 1), 0, i == 1 and PIN or ROD } end
  for i = 1, 8 do barras[i] = { i, i + 1, { cargas = { w(-5, 0, 2) } } } end
  revisar("8 vanos", modelo(nodos, barras))
end

print("== vigas al azar")
math.randomseed(7)
local rnd = math.random
-- viga al azar: apoyos, resortes, rotulas, asentamientos, cargas de todo tipo, barras al reves
local function azar()
  local nb = rnd(1, 5)
  local ids = {}
  for i = 1, nb + 1 do ids[i] = i end
  for i = nb + 1, 2, -1 do local j = rnd(1, i); ids[i], ids[j] = ids[j], ids[i] end
  local m, x, xs = { nodos = {}, barras = {} }, rnd(-3, 3), {}
  local igual = rnd() < 0.5
  for k = 1, nb + 1 do
    local n = { x = x, y = 1.5 }
    local r = rnd()
    if r < 0.2 then n.apoyo = { ux = true, uy = true, rz = true, drz = rnd() < 0.3 and 0.002 or nil }
    elseif r < 0.65 then n.apoyo = { ux = k == 1, uy = true, dy = rnd() < 0.3 and -0.004 or nil }
    elseif r < 0.75 then n.apoyo = { ky = 4000, kr = rnd() < 0.5 and 3000 or nil } end
    if k == 1 then n.apoyo = n.apoyo or {}; n.apoyo.ux = true end
    if rnd() < 0.4 then n.carga = { fy = rnd(-20, 10), mz = rnd(-10, 10) } end
    m.nodos[ids[k]], xs[k] = n, x
    x = x + rnd(2, 6) + rnd(0, 1) / 2
  end
  for k = 1, nb do
    local L, a, b = xs[k + 1] - xs[k], ids[k], ids[k + 1]
    if rnd() < 0.4 then a, b = b, a end
    local c = {}
    if rnd() < 0.6 then c[#c + 1] = { t = "w", a = 0, b = L, w1 = -8, w2 = rnd() < 0.5 and -8 or -3, dir = rnd() < 0.7 and "GY" or "L" } end
    if rnd() < 0.3 then c[#c + 1] = { t = "w", a = L / 4, b = L / 2, w1 = 2, w2 = 9, dir = "GY" } end
    if rnd() < 0.4 then c[#c + 1] = { t = "P", a = L / 3, p = -12, dir = "GY" } end
    if rnd() < 0.2 then c[#c + 1] = { t = "M", a = L / 2, m = 7 } end
    if rnd() < 0.2 then c[#c + 1] = { t = "T", dg = 15, h = 0.3, du = 5 } end
    m.barras[k] = { ni = a, nj = b, E = 2e8, A = 0.01, I = igual and 1e-4 or rnd(1, 3) * 1e-4, cargas = c,
      rot_i = rnd() < 0.12 or nil, rot_j = rnd() < 0.12 or nil }
  end
  return m
end

local hechos = 0
for caso = 1, 700 do
  local m = azar()
  if S.resolver(m) then
    hechos = hechos + 1
    revisar("azar " .. caso, m, hechos % 4 == 0 and UN or U1)
  end
end
print("   " .. hechos .. " vigas revisadas")
cierto("suficientes vigas al azar", hechos >= 200, hechos)

print("   " .. sustituciones .. " sustituciones, " .. despejes .. " despejes, " .. saltos .. " saltos, "
  .. directos .. " con par")
cierto("se revisaron sustituciones", sustituciones > 2000 and despejes > 300 and saltos > 50)

print("== no aplica")
do
  local m = modelo({ { 0, 0, EMP }, { 0, 4 }, { 6, 4, PIN } }, { { 1, 2 }, { 2, 3 } })
  local res = S.resolver(m)
  local si, msg = R.aplica(m, res)
  cierto("pórtico", si == false and msg:find("línea horizontal", 1, true), msg)
  si, msg = R.aplica({}, nil)
  cierto("sin res", si == false and type(msg) == "string")
end

print(string.format("== test_conjugada: %d comprobaciones, %d fallos", total, fallos))
if fallos > 0 then os.exit(1) end
