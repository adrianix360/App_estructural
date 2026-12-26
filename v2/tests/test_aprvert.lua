-- tests/test_aprvert.lua: metodo aproximado de cargas verticales (metodos/aprvert.lua y su base
-- metodos/portico.lua, docs/memoria.md §19 y §20).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_aprvert.lua
local S = require("core.solver")
local ED = require("ui.modelo_ed")
local R = require("metodos.aprvert")
local P = require("metodos.portico")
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
  igual(nombre .. ": metodo", doc.metodo, "Aproximado: cargas verticales")
  cierto(nombre .. ": sin sistema", doc.sistema == nil)
  local caps, tit = {}, {}
  for i, c in ipairs(doc.caps) do
    local okc, B = pcall(c.bloques)
    if not okc then cierto(nombre .. ": " .. c.titulo, false, B) return end
    esquema(nombre .. "/" .. c.titulo, B)
    cierto(nombre .. "/" .. c.titulo .. ": sin mal", not hay(B, "mal") or (op and op.a and op.a[1] > 3), hay(B, "mal"))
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

-- geometria de la barra, por cuenta propia
local function geo(m, e)
  local b = m.barras[e]
  local a, c = m.nodos[b.ni], m.nodos[b.nj]
  local dx, dy = c.x - a.x, c.y - a.y
  local L = math.sqrt(dx * dx + dy * dy)
  return { a = a, c = c, L = L, cs = dx / L, sn = dy / L, viga = abs(dy) < 1e-9, I = b.I }
end

local function carga_w(m, e)
  local g, w = geo(m, e), 0
  for _, q in ipairs(m.barras[e].cargas or {}) do
    if q.t == "w" then
      local gy = q.dir == "L" and g.cs or (q.dir == "GX" or q.dir == "LX") and 0 or 1
      w = w - q.w1 * gy
    end
  end
  return w
end

-- Todo sale del texto de la memoria y del modelo, sin usar metodos/portico.lua
local function revisar(nombre, m, u, a, op)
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
  local esc, escm = 1, 1
  for _, x in pairs(Sm) do
    for _, y in ipairs(x) do esc = max(esc, abs(y[2]), abs(y[3])); escm = max(escm, abs(y[4])) end
  end
  local tol = 2e-4

  -- fuerzas globales que la barra hace sobre cada nodo (signos de la app -> globales)
  local nodo = {}
  for i, n in ipairs(m.nodos) do
    nodo[i] = { fx = 0, fy = (n.carga or {}).fy or 0, m = 0, cols = {}, mv = 0 }
  end
  for e = 1, #m.barras do
    local g, b = geo(m, e), m.barras[e]
    local I, J = Sm[e][1], Sm[e][2]
    igual(nombre .. ": nodo i", I[1], b.ni)
    igual(nombre .. ": nodo j", J[1], b.nj)
    -- fl = fuerzas de los nodos sobre la barra, en ejes locales
    local fl = { -I[2], I[3], -I[4], J[2], -J[3], J[4] }
    for k, n in ipairs({ b.ni, b.nj }) do
      local o = (k - 1) * 3
      local gx = fl[o + 1] * g.cs - fl[o + 2] * g.sn
      local gy = fl[o + 1] * g.sn + fl[o + 2] * g.cs
      local x = nodo[n]
      x.fx, x.fy, x.m = x.fx - gx, x.fy - gy, x.m - fl[o + 3]
      if g.viga then x.mv = x.mv + fl[o + 3]
      else
        x.cols[#x.cols + 1] = { e = e, M = fl[o + 3], k = I and g, abajo = (k == 1 and g.a.y < g.c.y) or (k == 2 and g.c.y < g.a.y) }
      end
    end
    local Lx, mt = g.L, fl[3] + fl[6]
    if g.viga then
      local w = carga_w(m, e)
      cerca(nombre .. " viga " .. e .. ": N = 0", I[2], 0, tol, esc)
      local izq, der = 1, 2
      if g.cs < 0 then izq, der = 2, 1 end
      local Ms = { -fl[3], -fl[6] } -- antihorarios sobre los extremos
      local Mi, Md = fl[(izq - 1) * 3 + 3], fl[(der - 1) * 3 + 3]
      local Vi, Vd = fl[(izq - 1) * 3 + 2] * g.cs, fl[(der - 1) * 3 + 2] * g.cs
      cerca(nombre .. " viga " .. e .. ": M izq", Mi, w * a * (1 - a) / 2 * Lx * Lx, tol, escm)
      cerca(nombre .. " viga " .. e .. ": M der", Md, -w * a * (1 - a) / 2 * Lx * Lx, tol, escm)
      cerca(nombre .. " viga " .. e .. ": V izq", Vi, w * Lx / 2, tol, esc)
      cerca(nombre .. " viga " .. e .. ": V der", Vd, w * Lx / 2, tol, esc)
      cerca(nombre .. " viga " .. e .. ": ΣFy", Vi + Vd - w * Lx, 0, tol, esc)
      cerca(nombre .. " viga " .. e .. ": ΣM", Mi + Md + Vd * Lx - w * Lx * Lx / 2, 0, tol, escm)
      -- momento al centro con la estatica = w(L-2aL)²/8
      cerca(nombre .. " viga " .. e .. ": M centro", -Mi + Vi * Lx / 2 - w * Lx * Lx / 8, w * (1 - 2 * a) ^ 2 * Lx * Lx / 8, tol, escm)
    else
      cerca(nombre .. " col " .. e .. ": ΣV", fl[2] + fl[5], 0, tol, esc)
      cerca(nombre .. " col " .. e .. ": ΣM", mt + fl[5] * Lx, 0, tol, escm)
      cerca(nombre .. " col " .. e .. ": N constante", I[2], J[2], tol, esc)
    end
  end

  -- nudos: ΣFy y ΣM; reparto por I/L; base
  local y0 = math.huge
  for _, n in ipairs(m.nodos) do y0 = math.min(y0, n.y) end
  for i, n in ipairs(m.nodos) do
    local x = nodo[i]
    if n.y > y0 then
      cerca(nombre .. " nodo " .. i .. ": ΣFy", x.fy, 0, tol, esc)
      cerca(nombre .. " nodo " .. i .. ": ΣM", x.m, 0, tol, escm)
      local suma, r = 0, {}
      for k, c in ipairs(x.cols) do
        local g = geo(m, c.e)
        local art = math.min(g.a.y, g.c.y) == y0 and not (g.a.y < g.c.y and g.a or g.c).apoyo.rz
        r[k] = g.I / g.L * (art and 0.75 or 1)
        suma = suma + r[k]
      end
      for k, c in ipairs(x.cols) do
        cerca(nombre .. " nodo " .. i .. ": reparto col " .. c.e, c.M, -x.mv * r[k] / suma, tol, escm)
      end
    else
      local c = x.cols[1]
      local g = geo(m, c.e)
      local lejos = g.a.y > y0 and g.a or g.c
      local arriba
      for j, o in ipairs(m.nodos) do
        if o == lejos then for _, d in ipairs(nodo[j].cols) do if d.e == c.e then arriba = d.M end end end
      end
      cerca(nombre .. " base " .. i .. ": M", c.M, n.apoyo.rz and arriba / 2 or 0, tol, escm)
      local r = Re[i]
      cerca(nombre .. " reac " .. i .. ": Fy", x.fy + r[2], 0, tol, esc)
      cerca(nombre .. " reac " .. i .. ": Fx", x.fx + r[1], 0, tol, esc)
      cerca(nombre .. " reac " .. i .. ": M", x.m + r[3], 0, tol, escm)
    end
  end

  -- axiales contra el area tributaria de cortantes: suma de w·L/2 de las vigas de arriba en el eje
  local peso = 0
  for e = 1, #m.barras do
    local g = geo(m, e)
    if g.viga then
      peso = peso + carga_w(m, e) * g.L
    else
      local ya = max(g.a.y, g.c.y)
      local T = 0
      for f = 1, #m.barras do
        local h = geo(m, f)
        if h.viga and h.a.y >= ya - 1e-9 and (abs(h.a.x - g.a.x) < 1e-9 or abs(h.c.x - g.a.x) < 1e-9) then
          T = T + carga_w(m, f) * h.L / 2
        end
      end
      for _, n in ipairs(m.nodos) do
        if n.y >= ya - 1e-9 and abs(n.x - g.a.x) < 1e-9 then T = T - ((n.carga or {}).fy or 0) end
      end
      cerca(nombre .. " col " .. e .. ": N tributaria", Sm[e][1][2], -T, tol, esc)
    end
  end
  local sy, fy = 0, 0
  for _, r in pairs(Re) do sy = sy + r[2] end
  for _, n in ipairs(m.nodos) do fy = fy + ((n.carga or {}).fy or 0) end
  cerca(nombre .. ": ΣRy = cargas", sy, peso - fy, tol, esc)

  -- comprobacion propia: todo ok y la tabla contra rigidez
  local c = caps["Comprobación"]
  local oks = 0
  for _, b in ipairs(c) do if b.t == "ok" then oks = oks + 1 end end
  igual(nombre .. ": tres ok", oks, 3)
  local t
  for _, b in ipairs(c) do if b.t == "tab" and b.cab[4] == "M rigidez" then t = b end end
  igual(nombre .. ": filas de comparacion", #t.filas, 2 * #m.barras)
  local mayor = 0
  for _, rb in ipairs(res.barras) do mayor = max(mayor, abs(rb.fl[3]), abs(rb.fl[6])) end
  local e
  for k, f in ipairs(t.filas) do
    if f[1] ~= "" then e = tonumber(f[1]) end
    local ex = (k % 2 == 1) and 1 or 2
    local rig = ex == 1 and -res.barras[e].fl[3] or res.barras[e].fl[6]
    cerca(nombre .. ": M rigidez " .. e, tonumber(f[4]), rig * u.F, tol, escm * u.F)
    cerca(nombre .. ": dif " .. e, tonumber(f[5]), (Sm[e][ex][4] - rig) / mayor * 100, 1, 1)
  end
  return caps, Sm
end

print("== casos")
for _, nombre in ipairs(C.orden) do
  local m = C.casos[nombre]
  revisar(nombre, m, U1, 0.1)
  revisar(nombre .. " (N)", m, UN, 0.1)
  revisar(nombre .. " 0.15", m, U1, 0.15, { a = { 2 } })
  revisar(nombre .. " 0.21", m, U1, 0.21, { a = { 3 } })
end

print("== 0.08·w·L² y 0.045·w·L²")
do
  local m = C.casos["1x1"]
  local caps, Sm = revisar("1x1 libro", m, U1, 0.1)
  local v = caps["Vigas del piso 1"]
  cierto("M+ = 28.8", tiene(v, "= 28.8 kN·m"), texto(v))   -- 0.08·10·36
  cierto("M- = -16.2", tiene(v, "= -16.2 kN·m"), texto(v)) -- 0.045·10·36
  cierto("coeficientes", tiene(v, "M− = 0.045·w·L², M+ = 0.08·w·L²."), texto(v))
  cierto("V = 30", tiene(v, "V = 10·6/2 = 30 kN"), texto(v))
  cierto("V de columna", tiene(caps["Columnas del piso 1"], "(8.1 + 16.2)/4 = 6.075 kN")
    or tiene(caps["Columnas del piso 1"], "((-8.1) + (-16.2))/4 = -6.075 kN"), texto(caps["Columnas del piso 1"]))
end

print("== cargas: locales, varias, nodales, columnas, temperatura")
do
  local function base() return C.portico{ L = { 6 }, H = { 4 }, w = 0 } end
  local function w(v, dir) return { t = "w", a = 0, b = 6, w1 = v, w2 = v, dir = dir } end
  local m = base()
  m.barras[3].cargas = { w(-4, "L"), w(-6) }
  revisar("local y global", m, U1, 0.1)
  local _, Sa = revisar("local y global b", m, U1, 0.1)
  m.barras[3].ni, m.barras[3].nj = m.barras[3].nj, m.barras[3].ni
  m.barras[3].cargas = { w(4, "L"), w(-6) } -- invertida: "L" positiva apunta abajo
  local _, Sb = revisar("local invertida", m, U1, 0.1)
  cerca("local invertida: misma N", Sb[1][1][2], Sa[1][1][2], 1e-6, 1)
  cerca("local invertida: N = -30", Sb[1][1][2], -30, 1e-6)

  m = base()
  m.barras[3].cargas = { w(-10) }
  m.nodos[3].carga = { fx = 7, fy = -20, mz = 5 }
  m.barras[1].cargas = { { t = "P", a = 1, p = -8, dir = "GY" }, { t = "w", a = 0, b = 4, w1 = 3, w2 = 3, dir = "GX" },
    { t = "T", du = 20 } }
  local res = S.resolver(m)
  cierto("con extras aplica", R.aplica(m, res))
  local caps = generar("extras", m, res, U1)
  local h = caps["Hipótesis"]
  for _, s in ipairs({ "horizontales NO entran", "momentos aplicados", "Cargas de columna", "temperatura NO" }) do
    cierto("aviso " .. s, tiene(h, s), texto(h))
  end
  local Sm = resumen(caps.Resumen, U1)
  -- 30 de la viga + 20 del nodo; la puntual de columna (a = 1 de 4): 2 kN al nodo 3 (arriba)
  cerca("N col izq", Sm[1][1][2], -(30 + 20 + 2), 1e-6)
  cerca("N col der", Sm[2][1][2], -30, 1e-6)

  m = base()
  m.barras[3].cargas = { w(10) } -- hacia arriba
  revisar("carga hacia arriba", m, U1, 0.1)
end

print("== opciones")
do
  local m = C.casos["2x2"]
  local res = S.resolver(m)
  local o = R.opciones(m, res)
  igual("una opcion", #o, 1)
  igual("id", o[1].id, "a")
  igual("items", #o[1].items, 3)
  igual("automatica", o[1].sel[1], 1)
  igual("elegida", R.opciones(m, res, { a = { 3 } })[1].sel[1], 3)
  for _, mala in ipairs({ { 9 }, { 0 }, { 1, 2 } }) do
    local caps = generar("mala", m, res, U1, { a = mala[1] > 3 and mala or { 9 } })
    cierto("avisa", caps["Hipótesis"][1].t == "mal")
    igual("vigente", R.opciones(m, res, { a = mala })[1].sel[1], 1)
  end
end

print("== malla y ayudas de la base")
do
  local m = C.casos["invertidas y desorden"]
  local g = assert(P.leer(m))
  igual("nv", g.nv, 3); igual("np", g.np, 3)
  cerca("L2", g.L[2], 7); cerca("H1", g.H[1], 4)
  igual("base 1", g.base[1], "art"); igual("base 2", g.base[2], "emp")
  for k = 1, g.np do
    for i = 1, g.nv + 1 do
      local b = m.barras[g.col[k][i]]
      local a, c = m.nodos[b.ni], m.nodos[b.nj]
      cierto("col en su sitio", a.x == g.x[i] and c.x == g.x[i] and math.min(a.y, c.y) == g.y[k - 1]
        and max(a.y, c.y) == g.y[k])
      igual("inv col", g.de[g.col[k][i]].inv, a.y > c.y)
    end
  end
  -- fuerzas canonicas: ida y vuelta, y los dos signos con barras invertidas
  local c = P.cargas(m, g)
  local sol = P.nueva(g, c, { h = true })
  for k = 1, g.np do
    for j = 1, g.nv do
      P.viga(sol, k, j, { Mi = 1, Md = 2, Vi = 3, Vd = 4, N = 5 })
      local t = P.de_viga(sol, k, j)
      cierto("viga ida y vuelta", t.Mi == 1 and t.Md == 2 and t.Vi == 3 and t.Vd == 4 and t.N == 5)
      local e = g.viga[k][j]
      local b = m.barras[e]
      local inv = m.nodos[b.ni].x > m.nodos[b.nj].x
      cierto("viga fl", sol.Vi[e] == (inv and -4 or 3) and sol.Mi[e] == (inv and 2 or 1))
    end
    for i = 1, g.nv + 1 do
      P.col(sol, k, i, { Mb = 1, Mt = 2, Vb = 3, Vt = 4, N = 5 })
      local t = P.de_col(sol, k, i)
      cierto("col ida y vuelta", t.Mb == 1 and t.Mt == 2 and t.Vb == 3 and t.Vt == 4 and t.N == 5)
      local e = g.col[k][i]
      local b = m.barras[e]
      local inv = m.nodos[b.ni].y > m.nodos[b.nj].y
      -- y local = (-sen, 0): +X global es -y local si la columna sube
      cierto("col fl", sol.Vi[e] == (inv and 4 or -3) and sol.Mi[e] == (inv and 2 or 1))
    end
  end
  -- horizontales por piso: nodales y de columna como viga simple
  m = C.portico{ L = { 6 }, H = { 4, 3 } }
  m.nodos[3].carga = { fx = 10 }
  m.barras[1].cargas = { { t = "w", a = 0, b = 4, w1 = 2, w2 = 2, dir = "GX" } }
  m.barras[4].cargas = { { t = "P", a = 1, p = 9, dir = "GX" } } -- col piso 2, a 1 de 3
  g = assert(P.leer(m))
  c = P.cargas(m, g)
  cerca("Fx0", c.Fx[0], 4); cerca("Fx1", c.Fx[1], 10 + 4 + 6); cerca("Fx2", c.Fx[2], 3)
  cerca("cortante 2", P.cortante(g, c, 2), 3); cerca("cortante 1", P.cortante(g, c, 1), 23)
  -- portico que si equilibra ΣFx: voladizo lateral trivial para comprobar() sin sinFx
  m = C.portico{ L = { 6 }, H = { 4 }, w = 0 }
  m.nodos[3].carga = { fx = 10 }
  g = assert(P.leer(m))
  sol = P.nueva(g, P.cargas(m, g), { h = true })
  -- portal a mano: V = 5 por columna, inflexion a media altura y media luz
  local V = 10 * 4 / 2 / 6
  P.col(sol, 1, 1, { Mb = 10, Mt = 10, Vb = -5, Vt = 5, N = V })
  P.col(sol, 1, 2, { Mb = 10, Mt = 10, Vb = -5, Vt = 5, N = -V })
  P.viga(sol, 1, 1, { Mi = -10, Md = -10, Vi = -V, Vd = V, N = -5 })
  P.reacciones(sol)
  local B, bien = P.comprobar(sol, U1)
  esquema("comprobar", B)
  cierto("portal a mano cierra", bien, texto(B))
  P.col(sol, 1, 1, { Mb = 10, Mt = 10, Vb = -5, Vt = 5, N = V + 1 })
  local B2, mal = P.comprobar(sol, U1)
  cierto("error detectado", not mal and hay(B2, "mal"))
end

print("== rechazos")
do
  local function base() return C.portico{ L = { 6, 5 }, H = { 4, 3 } } end
  local function no(nombre, m, patron)
    local res = S.resolver(m)
    local ok, por = R.aplica(m, res or { barras = {} })
    cierto(nombre .. ": rechaza", ok == false)
    cierto(nombre .. ": motivo", por and por:find(patron, 1, true), por)
    igual(nombre .. ": sin opciones", #R.opciones(m, res), 0)
    texto_ok(nombre, por)
  end
  -- barras de base(): piso 1: col 1-3, vigas 4-5; piso 2: col 6-8, vigas 9-10. Nodos 1-3 base.
  local m = base(); m.nodos[7].x = -0.5
  no("inclinada", m, "inclinada")
  m = base(); table.remove(m.barras, 5)
  no("viga faltante", m, "Falta la viga del piso 1, vano 2")
  m = base(); table.remove(m.barras, 7)
  no("columna faltante", m, "Falta la columna del piso 2, eje 2")
  m = base(); m.barras[4].rot_i = true
  no("rotula", m, "rótula")
  m = base(); m.barras[4].tipo = "cercha"
  no("cercha", m, "rótula")
  m = base(); m.nodos[4].apoyo = { ux = true, uy = true }
  no("apoyo arriba", m, "apoyo arriba")
  m = base(); m.nodos[2].apoyo = { uy = true }
  no("rodillo", m, "empotrado o articulado")
  m = base(); m.nodos[2].apoyo = { ux = true, ky = 100 }
  no("resorte", m, "empotrado o articulado")
  m = base(); m.nodos[2].apoyo = nil
  no("base sin apoyo", m, "no tiene apoyo")
  m = base()
  m.nodos[#m.nodos + 1] = { x = 0, y = 2 }
  local b = m.barras[1]
  m.barras[#m.barras + 1] = { ni = #m.nodos, nj = b.nj, E = b.E, A = b.A, I = b.I, cargas = {} }
  b.nj = #m.nodos
  no("columna partida", m, "Columna partida en el nodo 10")
  m = base()
  m.nodos[#m.nodos + 1] = { x = 3, y = 4 }
  b = m.barras[4]
  m.barras[#m.barras + 1] = { ni = #m.nodos, nj = b.nj, E = b.E, A = b.A, I = b.I, cargas = {} }
  b.nj = #m.nodos; b.cargas = {}
  no("viga partida", m, "Viga partida")
  m = base()
  m.nodos[#m.nodos + 1] = { x = 13, y = 4 }
  m.barras[#m.barras + 1] = { ni = 6, nj = #m.nodos, E = b.E, A = b.A, I = b.I, cargas = {} }
  no("voladizo", m, "Voladizo de viga")
  m = base(); m.barras[#m.barras + 1] = { ni = 1, nj = 2, E = b.E, A = b.A, I = b.I, cargas = {} }
  no("viga en la base", m, "nivel de la base")
  m = base(); m.barras[#m.barras + 1] = { ni = 1, nj = 7, E = b.E, A = b.A, I = b.I, cargas = {} }
  no("columna de dos pisos", m, "salta un nivel")
  m = base(); m.barras[#m.barras + 1] = { ni = 5, nj = 4, E = b.E, A = b.A, I = b.I, cargas = {} }
  no("duplicada", m, "mismo tramo")
  local function con(q) local x = base(); x.barras[5].cargas[2] = q; return x end
  no("puntual", con({ t = "P", a = 2, p = -5 }), "barra 5) con una carga puntual")
  no("momento", con({ t = "M", a = 2, m = 5 }), "momento puntual")
  no("parcial", con({ t = "w", a = 0, b = 3, w1 = -5, w2 = -5 }), "parcial o variable")
  no("trapecial", con({ t = "w", a = 0, b = 5, w1 = -5, w2 = -8 }), "parcial o variable")
  no("horizontal", con({ t = "w", a = 0, b = 5, w1 = 3, w2 = 3, dir = "GX" }), "horizontal")
  no("sin carga", C.portico{ L = { 6 }, H = { 4 }, w = 0 }, "Ninguna viga")
  no("cercha ejemplo", ED.ejemplo("Cercha"), "rótula")
  no("viga continua", ED.ejemplo("Viga continua"), "empotrado o articulado")
  m = ED.ejemplo("Viga continua")
  for _, n in ipairs(m.nodos) do n.apoyo = { ux = true, uy = true } end
  no("viga sin pisos", m, "al menos un vano y un piso")
  cierto("sin res", R.aplica(base()) == false)
  cierto("ejemplo Portal aplica", R.aplica(ED.ejemplo("Portal"), S.resolver(ED.ejemplo("Portal"))))
  local x = base(); x.barras[5].cargas[2] = { t = "P", a = 2, p = 0 }
  cierto("carga nula no estorba", R.aplica(x, S.resolver(x)))
end

print(string.format("== test_aprvert: %d comprobaciones, %d fallos", total, fallos))
if fallos > 0 then os.exit(1) end
