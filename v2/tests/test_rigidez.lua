-- tests/test_rigidez.lua: memoria de rigidez matricial (src/metodos/rigidez.lua).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_rigidez.lua
local json = require("json")
local S = require("core.solver")
local R = require("metodos.rigidez")
local abs, max = math.abs, math.max

local total, fallos = 0, 0
local function cierto(nombre, cond, detalle)
  total = total + 1
  if not cond then
    fallos = fallos + 1
    print("  FALLA " .. nombre .. (detalle and (" (" .. tostring(detalle) .. ")") or ""))
  end
end
local function cerca(nombre, v, e, tol, esc)
  if type(v) ~= "number" then return cierto(nombre, false, "no es numero: " .. tostring(v)) end
  local den = max(abs(e), esc or 0, 1e-9)
  cierto(nombre, abs(v - e) <= (tol or 1e-6) * den, "obtenido " .. v .. " esperado " .. e)
end

local U1 = { F = 1, uF = "kN", uM = "kN·m", E = 1e-6, uE = "GPa", A = 1e4, uA = "cm²", I = 1e8, uI = "cm4",
  D = 1000, uD = "mm" }
local UN = { F = 1000, uF = "N", uM = "N·m", E = 1000, uE = "Pa", A = 1, uA = "m²", I = 1, uI = "m4",
  D = 1, uD = "m" }

---------------------------------------------------------------------- esquema
local function texto_ok(nombre, s)
  local bien = type(s) == "string" and s ~= ""
  if bien then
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

local function mats(B, s)
  local t = {}
  for _, b in ipairs(B) do if b.t == "mat" and b.s == s then t[#t + 1] = b end end
  return t
end
local function tabla(B, cab1, desde)
  for i = desde or 1, #B do
    if B[i].t == "tab" and B[i].cab[1] == cab1 then return B[i], i end
  end
end

---------------------------------------------------------------------- revision completa
local function revisar(nombre, m, u)
  u = u or U1
  local res, err = S.resolver(m)
  if not res then return cierto(nombre .. ": resolver", false, err and err.msg) end
  cierto(nombre .. ": aplica", R.aplica(m, res) == true)
  local ok, doc = pcall(R.generar, m, res, u)
  if not ok then return cierto(nombre .. ": generar", false, doc) end
  cierto(nombre .. ": capitulos", doc.metodo == "Rigidez matricial" and #doc.caps == #m.barras + 7)
  local caps = {}
  for i, c in ipairs(doc.caps) do
    cierto(nombre .. ": titulo perezoso", type(c.titulo) == "string" and type(c.bloques) == "function")
    local okc, B = pcall(c.bloques)
    if not okc then return cierto(nombre .. ": " .. c.titulo, false, B) end
    esquema(nombre .. "/" .. c.titulo, B)
    caps[i] = B
  end
  local nb = #m.barras
  local sis = S.sistema(m)
  local nf = sis.nf
  local ens, des, fue, rea, com = caps[nb + 3], caps[nb + 4], caps[nb + 5], caps[nb + 6], caps[nb + 7]

  -- escalas
  local escF = 1
  for e = 1, nb do for a = 1, 6 do escF = max(escF, abs(res.barras[e].fl[a]) * u.F) end end
  for f = 1, nf do escF = max(escF, abs(sis.F[f]) * u.F) end

  -- K mostrada = suma de las k globales mostradas + resortes
  local lab, pos = {}, {}
  for f = 1, nf do
    local g = sis.inv[f]
    local nodo = math.floor((g - 1) / 3) + 1
    lab[f] = ({ "u", "v", "θ" })[g - 3 * (nodo - 1)] .. nodo
    pos[lab[f]] = f
  end
  local K, F0, escK = {}, {}, 0
  for i = 1, nf do
    K[i], F0[i] = {}, 0
    for j = 1, nf do K[i][j] = 0 end
    local g = sis.inv[i]
    local nodo = math.floor((g - 1) / 3) + 1
    local ap = m.nodos[nodo].apoyo
    if ap then K[i][i] = ((({ ap.kx, ap.ky, ap.kr })[g - 3 * (nodo - 1)]) or 0) * u.F end
  end
  local asn = {}
  for i = 1, nf do asn[i] = 0 end
  for e = 1, nb do
    local kg, fg = mats(caps[e + 2], "k global")[1], mats(caps[e + 2], "f0 global")[1]
    cierto(nombre .. ": k y f0 globales barra " .. e, kg and fg)
    local b = m.barras[e]
    for a = 1, 6 do
      local i = pos[kg.fil[a]]
      if i then
        F0[i] = F0[i] + fg.m[a][1]
        for c = 1, 6 do
          local j = pos[kg.col[c]]
          if j then
            K[i][j] = K[i][j] + kg.m[a][c]
          else
            local nodo = c <= 3 and b.ni or b.nj
            local ap = m.nodos[nodo].apoyo
            local k = (c - 1) % 3 + 1
            if ap and ({ ap.ux, ap.uy, ap.rz })[k] then
              asn[i] = asn[i] - kg.m[a][c] * (({ ap.dx, ap.dy, ap.drz })[k] or 0)
            end
          end
        end
      end
    end
  end
  for i = 1, nf do for j = 1, nf do escK = max(escK, abs(K[i][j])) end end

  if nf > 0 then
    local Fm = mats(ens, "F")[1]
    local d = mats(des, "d")[1]
    cierto(nombre .. ": F y d presentes", Fm and d)
    for i = 1, nf do
      local g = sis.inv[i]
      local P = sis.carga[g] * u.F
      cerca(nombre .. ": F = P - F0 - Kd_s " .. lab[i], Fm.m[i][1], P - F0[i] + asn[i], 1e-7, escF)
      cierto(nombre .. ": etiqueta d", d.fil[i] == lab[i] and Fm.fil[i] == lab[i])
    end
    local Km = mats(ens, "K")[1]
    if nf <= 30 then
      cierto(nombre .. ": K presente", Km ~= nil)
      for i = 1, nf do
        for j = 1, nf do cerca(nombre .. ": K(" .. i .. "," .. j .. ")", Km.m[i][j], K[i][j], 1e-8, escK) end
      end
    else
      cierto(nombre .. ": K grande se omite", Km == nil)
    end
    for i = 1, nf do
      local sm, mag = 0, escF
      for j = 1, nf do
        sm = sm + K[i][j] * d.m[j][1]
        mag = max(mag, abs(K[i][j] * d.m[j][1]))
      end
      cerca(nombre .. ": K d = F fila " .. i, sm, Fm.m[i][1], 1e-7, mag)
    end
  else
    cierto(nombre .. ": nf=0 sin K", #mats(ens, "K") == 0 and #mats(des, "d") == 0)
  end

  -- fuerzas: f mostrada = res.fl y = k d + f0 con las matrices mostradas
  local dls, fls = mats(fue, "d local"), mats(fue, "f = k·d + f0")
  cierto(nombre .. ": un bloque de fuerzas por barra", #dls == nb and #fls == nb)
  for e = 1, nb do
    local c = caps[e + 2]
    local k = mats(c, "k condensada")[1] or mats(c, "k local")[1]
    local f0 = mats(c, "f0 condensado")[1] or mats(c, "f0 local")[1]
    for a = 1, 6 do
      cerca(nombre .. ": fl barra " .. e, fls[e].m[a][1], res.barras[e].fl[a] * u.F, 1e-8, escF)
      local sm, mag = f0.m[a][1], escF
      for j = 1, 6 do
        sm = sm + k.m[a][j] * dls[e].m[j][1]
        mag = max(mag, abs(k.m[a][j] * dls[e].m[j][1]))
      end
      cerca(nombre .. ": k d + f0 barra " .. e .. " fila " .. a, sm, fls[e].m[a][1], 1e-7, mag)
    end
  end

  -- reacciones mostradas = res.reac
  local t = tabla(rea, "Nodo")
  local n = 0
  for _ in pairs(res.reac) do n = n + 1 end
  cierto(nombre .. ": filas de reacciones", t and #t.filas == n)
  for _, f in ipairs(t.filas) do
    local r = res.reac[tonumber(f[1])]
    for k, c in ipairs({ "rx", "ry", "mz" }) do
      if f[k + 1] == "-" then
        cerca(nombre .. ": reaccion nula", r[c] * u.F, 0, 1e-8, escF)
      else
        cerca(nombre .. ": reaccion " .. c .. f[1], tonumber(f[k + 1]), r[c] * u.F, 1e-4, escF * 1e-3)
      end
    end
  end

  -- comprobacion: todo ok
  local nok = 0
  for _, b in ipairs(com) do
    cierto(nombre .. ": comprobacion", b.t ~= "mal", b.s)
    if b.t == "ok" then nok = nok + 1 end
  end
  cierto(nombre .. ": numero de ok", nok == 4 + nb, nok)
  return caps, res
end

---------------------------------------------------------------------- casos de archivo
print("== casos de tests/casos")
for _, nombre in ipairs(json.decode_file("tests/ref/indice.json")) do
  local m = json.decode_file("tests/casos/" .. nombre .. ".json")
  revisar(nombre, m, U1)
  revisar(nombre .. " (N)", m, UN)
end

---------------------------------------------------------------------- casos a mano
print("== casos a mano")
local EMP = { ux = true, uy = true, rz = true }
local PIN = { ux = true, uy = true }
local function modelo(nodos, barras)
  local m = { ver = 1, nodos = {}, barras = {} }
  for i, n in ipairs(nodos) do m.nodos[i] = { x = n[1], y = n[2], apoyo = n[3], carga = n[4] } end
  for i, b in ipairs(barras) do
    local t = { ni = b[1], nj = b[2], tipo = "portico", E = 2e8, A = 0.01, I = 1e-4, cargas = {} }
    for k, v in pairs(b[3] or {}) do t[k] = v end
    if t.sinI then t.I, t.sinI = nil, nil end
    m.barras[i] = t
  end
  return m
end
local function w(v, a, b, v2, dir) return { t = "w", a = a or 0, b = b, w1 = v, w2 = v2 or v, dir = dir or "GY" } end

local function todo(caps)
  local t = {}
  for _, B in ipairs(caps) do
    for _, b in ipairs(B) do
      if b.s then t[#t + 1] = b.s end
      if b.t == "tab" then for _, f in ipairs(b.filas) do t[#t + 1] = table.concat(f, " | ") end end
    end
  end
  return table.concat(t, "\n")
end
local function contiene(nombre, txt, s) cierto(nombre .. ": texto '" .. s .. "'", txt:find(s, 1, true) ~= nil) end

-- empotrada-apoyada, w=10, L=6: R = 3wL/8, 5wL/8, M = wL²/8
do
  local m = modelo({ { 0, 0, EMP }, { 6, 0, { uy = true } } }, { { 1, 2, { cargas = { w(-10, 0, 6) } } } })
  for _, u in ipairs({ U1, UN }) do
    local caps = revisar("apoyada-empotrada " .. u.uF, m, u)
    local k = u.F
    local t = tabla(caps[#caps - 1], "Nodo")
    cerca("Ry1 = 5wL/8", tonumber(t.filas[1][3]), 37.5 * k, 1e-4)
    cerca("M1 = wL²/8", tonumber(t.filas[1][4]), 45 * k, 1e-4)
    cerca("Ry2 = 3wL/8", tonumber(t.filas[2][3]), 22.5 * k, 1e-4)
    local fue = tabla(caps[#caps - 2], "Extremo")
    cerca("V(0)", tonumber(fue.filas[1][3]), 37.5 * k, 1e-4)
    cerca("M(0)", tonumber(fue.filas[1][4]), -45 * k, 1e-4)
    cerca("V(L)", tonumber(fue.filas[2][3]), -22.5 * k, 1e-4)
    local f0 = mats(caps[3], "f0 local")[1]
    cerca("f0 V = wL/2", f0.m[2][1], 30 * k)
    cerca("f0 M = wL²/12", f0.m[3][1], 30 * k)
    local kl = mats(caps[3], "k local")[1]
    cerca("12EI/L³", kl.m[2][2], 12 * 2e4 / 216 * k)
    cerca("EA/L", kl.m[1][1], 2e6 / 6 * k)
    -- giro libre en el apoyo: theta = wL³/(48 EI)
    local d = mats(caps[#caps - 3], "d")[1]
    cierto("d: θ2", d.fil[#d.fil] == "θ2")
    cerca("θ2 = wL³/48EI", d.m[#d.m][1], 10 * 216 / (48 * 2e4))
    local txt = todo(caps)
    if u == U1 then
      contiene("apoyada-empotrada", txt, "|V0| = wL/2 = 10·6/2 = 30")
      contiene("apoyada-empotrada", txt, "|M0| = wL²/12 = 10·6²/12 = 30")
      contiene("apoyada-empotrada", txt, "EA/L = 2e6/6 = 333333")
    end
  end
  -- escalado de K y F
  local res = S.resolver(m)
  local a, b = R.generar(m, res, U1), R.generar(m, res, UN)
  for _, n in ipairs({ "K", "F" }) do
    local x, y = mats(a.caps[4].bloques(), n)[1], mats(b.caps[4].bloques(), n)[1]
    for i = 1, #x.m do for j = 1, #x.m[i] do cerca("escala " .. n, y.m[i][j], 1000 * x.m[i][j]) end end
  end
end

do -- rotula en j y en i
  local m = modelo({ { 0, 0, EMP }, { 4, 0 }, { 8, 0, EMP } },
    { { 1, 2, { rot_j = true, cargas = { w(-8, 0, 4) } } }, { 2, 3, { cargas = { { t = "P", a = 1, p = -20 } } } } })
  local caps = revisar("rotula en j", m)
  contiene("rotula", todo(caps), "Condensación de la rótula")
  m.barras[1].rot_j, m.barras[2].rot_i = false, true
  revisar("rotula en i", m)
  m.barras[1].rot_j = true
  caps = revisar("rotulas en el nudo", m)
  contiene("nudo articulado", todo(caps), "articulado")
  m = modelo({ { 0, 0, EMP }, { 5, 0, EMP } },
    { { 1, 2, { rot_i = true, rot_j = true, cargas = { w(-6, 0, 5) } } } })
  revisar("biarticulada con w, nf=0", m)
end

do -- cercha sin I, con termica de gradiente y carga transversal
  local T = { t = "T", du = 25, dg = 10, h = 0.3 }
  local m = modelo({ { 0, 0, PIN }, { 4, 0, { uy = true } }, { 2, 3, nil, { fx = 12, fy = -30 } } },
    { { 1, 2, { tipo = "cercha", sinI = true, cargas = { T } } },
      { 2, 3, { tipo = "cercha", sinI = true, cargas = { w(-3, 0, math.sqrt(13)) } } },
      { 1, 3, { tipo = "cercha", sinI = true } } })
  local caps = revisar("cercha sin I", m)
  local txt = todo(caps)
  contiene("cercha", txt, "solo tiene rigidez axial")
  contiene("cercha", txt, "Térmica: Δu = 25")
  cierto("cercha: sin EI en el texto", not txt:find("4EI/L", 1, true))
end

do -- resortes, asentamientos, momento en nodo
  local m = modelo({ { 0, 0, { ux = true, uy = true, rz = true, dy = -0.01, drz = 0.002 } },
      { 3, 0, { ky = 800, kr = 300, kx = 50 }, { mz = 7 } }, { 7, 0, { uy = true, dy = -0.005 } } },
    { { 1, 2 }, { 2, 3, { cargas = { { t = "M", a = 1.5, m = -9 } } } } })
  local caps = revisar("resortes y asentamientos", m)
  local txt = todo(caps)
  contiene("resorte", txt, "Resorte en v2: k = 800 kN/m.")
  contiene("asentamiento", txt, "Asentamiento: v1 = -0.01 m.")
  contiene("momento", txt, "Momento M = 9 kN·m horario")
  revisar("resortes (N)", m, UN)
end

do -- barras inclinadas y cargas de todo tipo y direccion
  local L = 5
  local cargas = {
    { t = "P", a = 1, p = -10, dir = "GY" }, { t = "P", a = 2, p = 4, dir = "GX" },
    { t = "P", a = 3, p = -5, dir = "L" }, { t = "P", a = 4, p = 6, dir = "LX" },
    { t = "M", a = 2.5, m = 8 }, w(-4, 1, 4, -9), w(2, 0, L, 0, "GX"), w(-3, 0, L, 3, "L"),
    w(5, 0, L, 5, "LX"), { t = "T", du = -15, dg = -8, h = 0.4, alfa = 1e-5 },
  }
  local m = modelo({ { 0, 0, EMP }, { 3, 4, nil, { fx = 5, fy = -2, mz = 1 } }, { 8, 4, PIN } },
    { { 1, 2, { cargas = cargas } }, { 2, 3, { cargas = { w(-6, 0, L) } } } })
  local caps = revisar("inclinada con todo", m)
  local txt = todo(caps)
  for _, s in ipairs({ "hacia abajo", "hacia la derecha", "perpendicular (−y local)", "axial, hacia j",
    "antihorario", "trapezoidal", "triangular", "Distribuida lineal w de -3 a 3", "gradiente", "en toda la barra" }) do
    contiene("cargas", txt, s)
  end
  revisar("inclinada (N)", m, UN)
  revisar("termica sola, libre", modelo({ { 0, 0, PIN }, { 4, 3, { uy = true } } },
    { { 1, 2, { cargas = { { t = "T", du = 20, dg = 5, h = 0.25 } } } } }))
end

do -- todo empotrado: nf = 0
  local m = modelo({ { 0, 0, EMP }, { 6, 0, EMP } }, { { 1, 2, { cargas = { w(-10, 0, 6) } } } })
  local caps = revisar("nf=0", m)
  contiene("nf=0", todo(caps), "No hay desplazamientos desconocidos")
  revisar("sin cargas", modelo({ { 0, 0, EMP }, { 4, 0 } }, { { 1, 2 } }))
end

do -- mas de 30 GDL libres
  local nodos, barras = { { 0, 0, EMP } }, {}
  for i = 1, 12 do
    nodos[i + 1] = { i, 0 }
    barras[i] = { i, i + 1 }
  end
  nodos[13][4] = { fy = -1 }
  local caps = revisar("voladizo de 12 barras", modelo(nodos, barras))
  contiene("K grande", todo(caps), "muy grande")
end

cierto("aplica sin res", R.aplica({}, nil) == false and type(select(2, R.aplica({}, nil))) == "string")

print(string.format("== test_rigidez: %d comprobaciones, %d fallos", total, fallos))
if fallos > 0 then os.exit(1) end
