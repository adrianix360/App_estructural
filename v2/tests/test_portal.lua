-- tests/test_portal.lua: metodo del portal (metodos/portal.lua, docs/memoria.md §19 y §21).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_portal.lua
local S = require("core.solver")
local ED = require("ui.modelo_ed")
local R = require("metodos.portal")
local C = require("casos_portico")
local abs, max = math.abs, math.max
local total, fallos = 0, 0
local function cierto(nombre, cond, detalle)
  total = total + 1
  if not cond then
    fallos = fallos + 1
    if fallos <= 40 then print("  FALLA " .. nombre .. (detalle and (" (" .. tostring(detalle) .. ")") or "")) end
  end
end
local function igual(nombre, v, e) cierto(nombre, v == e, "obtenido " .. tostring(v) .. " esperado " .. tostring(e)) end
local function cerca(nombre, v, e, tol, esc)
  if type(v) ~= "number" then return cierto(nombre, false, "no es numero: " .. tostring(v)) end
  cierto(nombre, abs(v - e) <= (tol or 1e-6) * max(abs(e), esc or 0, 1e-12), "obtenido " .. v .. " esperado " .. e)
end

local U1 = { F = 1, uF = "kN", uM = "kN·m", E = 1e-6, uE = "GPa", A = 1e4, uA = "cm²", I = 1e8, uI = "cm4",
  D = 1000, uD = "mm" }
local UN = { F = 1000, uF = "N", uM = "N·m", E = 1000, uE = "Pa", A = 1, uA = "m²", I = 1, uI = "m4",
  D = 1, uD = "m" }

---------------------------------------------------------------------- esquema
local function texto_ok(nombre, s, vacio)
  local bien = type(s) == "string" and (vacio or s ~= "")
  if bien and s ~= "-" and s ~= "" then
    local l = " " .. s:lower() .. " "
    bien = not (l:find("[^%a]nan[^%a]") or l:find("[^%a]inf[^%a]") or l:find("%-0[^%.%de]")
      or l:find("%-0$") or l:find("−0[^%.%d]"))
  end
  cierto(nombre .. ": texto valido", bien, s)
  cierto(nombre .. ": sin combinados", not tostring(s):find("\204[\128-\191]")
    and not tostring(s):find("\205[\128-\175]"), s)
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
        igual(nombre .. ": largo de fila", #f, #b.cab)
        for _, c in ipairs(f) do texto_ok(nombre, c, true) end
      end
    else
      cierto(nombre .. ": tipo de bloque", false, b.t)
    end
  end
end
local function texto(B)
  local t = {}
  for _, b in ipairs(B) do
    if b.s then t[#t + 1] = b.s end
    if b.t == "tab" then for _, f in ipairs(b.filas) do t[#t + 1] = table.concat(f, " | ") end end
  end
  return table.concat(t, "\n")
end
local function tiene(B, s) return texto(B):find(s, 1, true) ~= nil end
local function hay(B, tipo) for _, b in ipairs(B) do if b.t == tipo then return b.s end end end

local function generar(nombre, m, res, u, op)
  local ok, doc = pcall(R.generar, m, res, u, op)
  if not ok then cierto(nombre .. ": generar", false, doc) return end
  igual(nombre .. ": metodo", doc.metodo, "Aproximado: portal")
  cierto(nombre .. ": sin sistema", doc.sistema == nil)
  local caps, tit = {}, {}
  for i, c in ipairs(doc.caps) do
    local okc, B = pcall(c.bloques)
    if not okc then cierto(nombre .. ": " .. c.titulo, false, B) return end
    esquema(nombre .. "/" .. c.titulo, B)
    cierto(nombre .. "/" .. c.titulo .. ": sin mal", not hay(B, "mal") or (op and op.reparto[1] > 2), hay(B, "mal"))
    caps[c.titulo], tit[i] = B, c.titulo
  end
  return caps, tit
end

---------------------------------------------------------------------- lectura de la memoria
local function tabla(B, cab1)
  for _, b in ipairs(B) do
    if b.t == "tab" and b.cab[1] == cab1 then return b end
  end
end

-- Resumen -> S[e] = { {nodo, N, V, M}, {nodo, N, V, M} } en unidades internas
local function resumen(B, u)
  local t, e = {}, nil
  for _, f in ipairs(tabla(B, "Barra").filas) do
    if f[1] ~= "" then e = tonumber(f[1]); t[e] = {} end
    t[e][#t[e] + 1] = { tonumber(f[2]), tonumber(f[3]) / u.F, tonumber(f[4]) / u.F, tonumber(f[5]) / u.F }
  end
  return t
end

local function reacciones(B, u)
  local t = {}
  for _, f in ipairs(tabla(B, "Nodo").filas) do
    t[tonumber(f[1])] = { tonumber(f[2]) / u.F, tonumber(f[3]) / u.F, tonumber(f[4]) / u.F }
  end
  return t
end

-- Cargas por cuenta propia: fuerzas en nodos (viga simple) y resultantes para el momento global.
-- Solo componentes horizontales.
local function horizontales(m)
  local nodo, lista = {}, {}
  for i, n in ipairs(m.nodos) do
    local fx = (n.carga or {}).fx or 0
    nodo[i] = fx
    lista[#lista + 1] = { fx = fx, y = n.y }
  end
  for _, b in ipairs(m.barras) do
    local a, c = m.nodos[b.ni], m.nodos[b.nj]
    local L = math.sqrt((c.x - a.x) ^ 2 + (c.y - a.y) ^ 2)
    for _, q in ipairs(b.cargas or {}) do
      if q.dir == "GX" and q.t ~= "T" then
        local F, s -- resultante y distancia desde i
        if q.t == "P" then F, s = q.p, q.a
        else
          local d, w1, w2 = q.b - q.a, q.w1, q.w2 or q.w1
          F = (w1 + w2) / 2 * d
          s = q.a + d * (w1 + 2 * w2) / (3 * (w1 + w2))
        end
        nodo[b.ni] = nodo[b.ni] + F * (L - s) / L
        nodo[b.nj] = nodo[b.nj] + F * s / L
        lista[#lista + 1] = { fx = F, y = a.y + (c.y - a.y) * s / L }
      end
    end
  end
  return nodo, lista
end

-- Todo sale del texto de la memoria y del modelo, sin usar metodos/portico.lua
local function revisar(nombre, m, u, modo)
  local op = modo and { reparto = { modo } }
  local res = S.resolver(m)
  local ok, por = R.aplica(m, res)
  cierto(nombre .. ": aplica", ok, por)
  if not ok then return end
  local caps, tit = generar(nombre, m, res, u, op)
  if not caps then return end
  igual(nombre .. ": capitulo 1", tit[1], "Datos")
  igual(nombre .. ": capitulo 2", tit[2], "Hipótesis")
  igual(nombre .. ": ultimo", tit[#tit], "Comprobación")
  local Sm = resumen(caps.Resumen, u)
  local Re = reacciones(caps.Reacciones, u)
  local Fn, lista = horizontales(m)

  local y0, xs, ys = math.huge, {}, {}
  for _, n in ipairs(m.nodos) do y0 = math.min(y0, n.y) end
  local function mete(t, v)
    for _, x in ipairs(t) do if abs(x - v) < 1e-9 then return end end
    t[#t + 1] = v
    table.sort(t)
  end
  for _, n in ipairs(m.nodos) do mete(xs, n.x); mete(ys, n.y) end
  igual(nombre .. ": un capitulo por piso", #tit, #ys - 1 + 6)
  local function pos(t, v) for i, x in ipairs(t) do if abs(x - v) < 1e-9 then return i end end end

  local esc, escm = 1, 1
  for _, x in pairs(Sm) do
    for _, y in ipairs(x) do esc = max(esc, abs(y[2]), abs(y[3])); escm = max(escm, abs(y[4])) end
  end
  local tol = 3e-4
  local nodo = {}
  for i in ipairs(m.nodos) do nodo[i] = { fx = Fn[i], fy = 0, m = 0 } end
  local cols = {}
  for e, b in ipairs(m.barras) do
    local a, c = m.nodos[b.ni], m.nodos[b.nj]
    local L = math.sqrt((c.x - a.x) ^ 2 + (c.y - a.y) ^ 2)
    local cs, sn = (c.x - a.x) / L, (c.y - a.y) / L
    local I, J = Sm[e][1], Sm[e][2]
    igual(nombre .. ": nodo i", I[1], b.ni)
    igual(nombre .. ": nodo j", J[1], b.nj)
    local fl = { -I[2], I[3], -I[4], J[2], -J[3], J[4] }
    for k, n in ipairs({ b.ni, b.nj }) do
      local o = (k - 1) * 3
      local x = nodo[n]
      x.fx = x.fx - (fl[o + 1] * cs - fl[o + 2] * sn)
      x.fy = x.fy - (fl[o + 1] * sn + fl[o + 2] * cs)
      x.m = x.m - fl[o + 3]
    end
    cerca(nombre .. " barra " .. e .. ": N constante", I[2], J[2], tol, esc)
    cerca(nombre .. " barra " .. e .. ": ΣV", fl[2] + fl[5], 0, tol, esc)
    cerca(nombre .. " barra " .. e .. ": ΣM", fl[3] + fl[6] + fl[5] * L, 0, tol, escm)
    -- momento a x de i: -Mi + Vi·x
    local x = L / 2
    if abs(cs) < 1e-9 then
      local pie, sup = a, c
      if a.y > c.y then pie, sup = c, a end
      if abs(pie.y - y0) < 1e-9 and not pie.apoyo.rz then x = a.y < c.y and 0 or L end
      local piso, eje = pos(ys, pie.y), pos(xs, a.x)
      cols[piso] = cols[piso] or {}
      -- fuerza hacia +X sobre el extremo de arriba
      local Vt = a.y < c.y and -fl[5] or fl[2] -- invertida: y local = +X
      cols[piso][eje] = { V = Vt, art = piso == 1 and not pie.apoyo.rz }
    end
    cerca(nombre .. " barra " .. e .. ": M = 0 en la inflexión", -fl[3] + fl[2] * x, 0, tol, escm)
  end

  for i, n in ipairs(m.nodos) do
    local x = nodo[i]
    if n.y - y0 > 1e-9 then
      cerca(nombre .. " nodo " .. i .. ": ΣFx", x.fx, 0, tol, esc)
      cerca(nombre .. " nodo " .. i .. ": ΣFy", x.fy, 0, tol, esc)
      cerca(nombre .. " nodo " .. i .. ": ΣM", x.m, 0, tol, escm)
    else
      local r = Re[i]
      cerca(nombre .. " base " .. i .. ": ΣFx", x.fx + r[1], 0, tol, esc)
      cerca(nombre .. " base " .. i .. ": ΣFy", x.fy + r[2], 0, tol, esc)
      cerca(nombre .. " base " .. i .. ": ΣM", x.m + r[3], 0, tol, escm)
      if not n.apoyo.rz then cerca(nombre .. " base art " .. i, r[3], 0, tol, escm) end
    end
  end

  -- todo el portico con las resultantes reales
  local sx, sy, sm, ancho = 0, 0, 0, max(xs[#xs], ys[#ys], 1)
  for _, q in ipairs(lista) do sx, sm = sx + q.fx, sm - (q.y - y0) * q.fx end
  for i, r in pairs(Re) do
    sx, sy, sm = sx + r[1], sy + r[2], sm + r[3] + (m.nodos[i].x - xs[1]) * r[2]
  end
  cerca(nombre .. ": ΣFx global", sx, 0, tol, esc)
  cerca(nombre .. ": ΣFy global", sy, 0, tol, esc)
  cerca(nombre .. ": ΣM global", sm, 0, tol, escm + esc * ancho)

  -- cortante de cada piso y su reparto
  for k = 1, #ys - 1 do
    local V = 0
    for i, n in ipairs(m.nodos) do if n.y >= ys[k + 1] - 1e-9 then V = V + Fn[i] end end
    local s, suma = 0, {}
    local mixtas = false
    if k == 1 then
      for _, c in ipairs(cols[k]) do if c.art ~= cols[k][1].art then mixtas = true end end
    end
    for i, c in ipairs(cols[k]) do
      local w
      if modo == 2 then w = ((i > 1 and xs[i] - xs[i - 1] or 0) + (i < #xs and xs[i + 1] - xs[i] or 0)) / 2
      else w = (i == 1 or i == #xs) and 1 or 2 end
      if mixtas and c.art then w = w / 2 end
      suma[i], s = w, s + w
    end
    local sv = 0
    for i, c in ipairs(cols[k]) do
      sv = sv + c.V
      cerca(nombre .. " piso " .. k .. " eje " .. i .. ": V", c.V, V * suma[i] / s, tol, esc)
    end
    cerca(nombre .. " piso " .. k .. ": ΣV", sv, V, tol, esc)
  end

  -- comprobacion propia: tres ok y la tabla contra rigidez
  local c = caps["Comprobación"]
  local oks, t = 0, nil
  for _, b in ipairs(c) do
    if b.t == "ok" then oks = oks + 1 end
    if b.t == "tab" and b.cab[4] == "M rigidez" then t = b end
  end
  igual(nombre .. ": tres ok", oks, 3)
  igual(nombre .. ": filas de comparacion", #t.filas, 2 * #m.barras)
  return caps, Sm, Re
end

print("== casos")
for _, nombre in ipairs(C.orden) do
  for _, tipo in ipairs(C.tipos) do
    local m = C.lateral(C.casos[nombre], tipo)
    local n = nombre .. " " .. tipo
    revisar(n, m, U1)
    revisar(n .. " (N)", m, UN)
    revisar(n .. " tributario", m, U1, 2)
  end
end

print("== aviso de cargas verticales")
do
  local m = C.lateral(C.casos["2x2"], "columnas der")
  m.nodos[5].carga = { fy = -20, mz = 4 }
  m.barras[1].cargas[#m.barras[1].cargas + 1] = { t = "T", du = 20 }
  local caps = revisar("con extras", m, U1)
  local h = caps["Hipótesis"]
  for _, s in ipairs({ "uniformes de vigas NO entran", "verticales en nodos NO", "momentos aplicados",
    "Cargas de columna", "temperatura NO" }) do
    cierto("aviso " .. s, tiene(h, s), texto(h))
  end
  cierto("no dice que las horizontales no entran", not tiene(h, "horizontales NO entran"))
  -- las verticales no cambian nada
  local limpio = C.lateral(C.portico{ L = { 5, 6 }, H = { 3.5, 3 }, w = 0 }, "nodos der")
  local con = C.lateral(C.portico{ L = { 5, 6 }, H = { 3.5, 3 }, w = 30 }, "nodos der")
  local _, a = revisar("sin verticales", limpio, U1)
  local _, b = revisar("con verticales", con, U1)
  for e = 1, #a do
    for k = 1, 2 do
      for q = 2, 4 do cerca("igual " .. e, b[e][k][q], a[e][k][q], 1e-9, 1) end
    end
  end
  -- horizontal repartida en una viga
  m = C.portico{ L = { 6 }, H = { 4 }, w = 0 }
  m.barras[3].cargas = { { t = "w", a = 0, b = 6, w1 = 2, w2 = 2, dir = "GX" } }
  local c2 = revisar("horizontal en viga", m, U1)
  cierto("aviso viga", tiene(c2["Hipótesis"], "Horizontales en vigas"), texto(c2["Hipótesis"]))
end

print("== libro: 2 vanos de 6 m, 2 pisos de 3 m, 80 y 40 kN")
do
  local m = C.portico{ L = { 6, 6 }, H = { 3, 3 }, w = 0 }
  m.nodos[4].carga = { fx = 80 }
  m.nodos[7].carga = { fx = 40 }
  local caps, Sm, Re = revisar("libro", m, U1)
  -- barras: piso 1 col 1-3, vigas 4-5; piso 2 col 6-8, vigas 9-10. {N, M en i (valor absoluto)}
  local esperado = { { 25, 45 }, { 0, 90 }, { -25, 45 }, { -60, 60 }, { -20, 60 }, { 5, 15 }, { 0, 30 },
    { -5, 15 }, { -30, 15 }, { -10, 15 } }
  for e, x in ipairs(esperado) do
    cerca("libro N " .. e, Sm[e][1][2], x[1], 1e-6, 1)
    cerca("libro |M| " .. e, abs(Sm[e][1][4]), x[2], 1e-6, 1)
  end
  for i, x in ipairs({ { -30, -25, 45 }, { -60, 0, 90 }, { -30, 25, 45 } }) do
    for q = 1, 3 do cerca("libro reaccion " .. i .. "," .. q, Re[i][q], x[q], 1e-6, 1) end
  end
  local p1, p2 = caps["Piso 1"], caps["Piso 2"]
  cierto("ΣV piso 1", tiene(p1, "ΣV = 40 + 80 = 120 kN"), texto(p1))
  cierto("momento", tiene(p2, "M arriba = 10·1.5 = 15"), texto(p2))
  cierto("viga", tiene(p2, "V viga = 2·(-15)/6 = -5 kN"), texto(p2))
  cierto("N viga", tiene(p1, "Vano 1: N = 0 + 30 − 10 − 80 = -60 kN"), texto(p1))
  cierto("coeficientes", tiene(p1, "2 | 2 | 60"), texto(p1))
end

print("== bases: articulada y mixta")
do
  local m = C.portico{ L = { 6 }, H = { 4 }, w = 0, base = "art" }
  m.nodos[3].carga = { fx = 10 }
  local _, Sm, Re = revisar("articulada", m, U1)
  cerca("V art", Re[1][1], -5); cerca("M arriba art", abs(Sm[1][2][4] ~= 0 and Sm[1][2][4] or Sm[1][1][4]), 20)
  m = C.portico{ L = { 6 }, H = { 4 }, w = 0, base = { "emp", "art" } }
  m.nodos[3].carga = { fx = 12 }
  local caps, _, R2 = revisar("mixta", m, U1)
  cerca("V emp", R2[1][1], -8); cerca("V art", R2[2][1], -4)
  cerca("M emp", R2[1][3], 16); cerca("M art", R2[2][3], 0, 1e-9, 1)
  cierto("explica mixtas", tiene(caps["Hipótesis"], "Bases mixtas"))
  m = C.portico{ L = { 6 }, H = { 4 }, w = 0 }
  m.nodos[3].carga = { fx = 12 }
  cierto("sin mixtas no lo dice", not tiene(revisar("iguales", m, U1)["Hipótesis"], "Bases mixtas"))
end

print("== cargas que se anulan en un nivel")
do
  local m = C.portico{ L = { 6, 5 }, H = { 4 }, w = 0 }
  m.nodos[4].carga = { fx = 10 }
  m.nodos[6].carga = { fx = -10 }
  local _, Sm = revisar("anuladas", m, U1)
  cerca("N viga 1", Sm[4][1][2], -10); cerca("N viga 2", Sm[5][1][2], -10)
end

print("== opciones")
do
  local m = C.lateral(C.casos["6x2"], "nodos der")
  local res = S.resolver(m)
  local o = R.opciones(m, res)
  igual("una opcion", #o, 1)
  igual("id", o[1].id, "reparto")
  igual("items", #o[1].items, 2)
  igual("automatica", o[1].sel[1], 1)
  igual("elegida", R.opciones(m, res, { reparto = { 2 } })[1].sel[1], 2)
  local caps = generar("mala", m, res, U1, { reparto = { 9 } })
  cierto("avisa", caps["Hipótesis"][1].t == "mal")
  for _, mala in ipairs({ { 9 }, { 0 }, { 1, 2 } }) do
    igual("vigente", R.opciones(m, res, { reparto = mala })[1].sel[1], 1)
  end
end

print("== no aplica")
do
  local function no(nombre, m, patron)
    local res = S.resolver(m)
    local ok, por = R.aplica(m, res or { barras = {} })
    cierto(nombre .. ": rechaza", ok == false)
    cierto(nombre .. ": motivo", por and por:find(patron, 1, true), por)
    igual(nombre .. ": sin opciones", #R.opciones(m, res), 0)
    texto_ok(nombre, por)
  end
  no("solo vertical", C.casos["2x2"], "No hay carga horizontal")
  local m = C.portico{ L = { 6 }, H = { 4 } }
  m.nodos[1].carga = { fx = 10 }
  no("solo en la base", m, "No hay carga horizontal")
  no("cercha ejemplo", ED.ejemplo("Cercha"), "rótula")
  m = C.lateral(C.casos["2x2"], "nodos der"); m.barras[4].rot_i = true
  no("rotula", m, "rótula")
  cierto("sin res", R.aplica(C.lateral(C.casos["1x1"], "nodos der")) == false)
end

print(string.format("== test_portal: %d comprobaciones, %d fallos", total, fallos))
if fallos > 0 then os.exit(1) end
