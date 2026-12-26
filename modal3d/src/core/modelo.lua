-- core/modelo.lua - Modelo vacio, busqueda y plantillas de estructuras.
local M = {}
local abs = math.abs

function M.nuevo(tipo)
  return {
    ver = 1, tipo = tipo or "3D", nom = "Sin nombre",
    mats = { { nom = "Concreto 210", E = 21.7e6, nu = 0.2, g = 24 }, { nom = "Acero", E = 200e6, nu = 0.3, g = 77 } },
    secs = { { nom = "V25x50", forma = "rect", b = 0.25, h = 0.5, mat = 1 }, { nom = "C40x40", forma = "rect", b = 0.4, h = 0.4, mat = 1 } },
    esps = { { nom = "Losa 15", t = 0.15, mat = 1 }, { nom = "Muro 20", t = 0.2, mat = 1 } },
    nudos = {}, barras = {}, laminas = {},
    casos = { { nom = "CP", pp = 1 }, { nom = "CT", pp = 0 } },
    cn = {}, cb = {}, ca = {},
    combos = { { nom = "1.4CP", f = { 1.4, 0 } }, { nom = "1.2CP+1.6CT", f = { 1.2, 1.6 } } },
    masa = { 1, 0.15 },
    ejes = { x = { 0, 5, 10 }, y = { 0, 5, 10 } }, pisos = { { z = 3, d = true }, { z = 6, d = true } },
    pd = { on = false, f = { 1, 0.25 } },
  }
end

function M.nudo_en(m, x, y, z)
  for n = 1, #m.nudos do
    local o = m.nudos[n]
    if abs(o[1] - x) < 1e-4 and abs(o[2] - y) < 1e-4 and abs(o[3] - z) < 1e-4 then return n end
  end
end
function M.nudo(m, x, y, z)
  local n = M.nudo_en(m, x, y, z)
  if n then return n end
  m.nudos[#m.nudos + 1] = { x, y, z }
  return #m.nudos
end
function M.barra_entre(m, i, j)
  for k = 1, #m.barras do
    local b = m.barras[k]
    if b.i == i and b.j == j or b.i == j and b.j == i then return k end
  end
end
function M.barra(m, i, j, s, extra)
  if i == j then return nil end
  local k = M.barra_entre(m, i, j)
  if k then return k, true end
  local b = { i = i, j = j, s = s or 1 }
  if extra then for q, v in pairs(extra) do b[q] = v end end
  m.barras[#m.barras + 1] = b
  return #m.barras
end
function M.lamina(m, a, b, c, d, e, mem)
  for k = 1, #m.laminas do
    local n, h = m.laminas[k].n, 0
    for q = 1, 4 do if n[q] == a or n[q] == b or n[q] == c or n[q] == d then h = h + 1 end end
    if h == 4 then return k, true end
  end
  m.laminas[#m.laminas + 1] = { n = { a, b, c, d }, e = e or 1, mem = mem or nil }
  return #m.laminas
end

local EMP = { 1, 1, 1, 1, 1, 1 }
function M.empotrar(m, z)
  for n = 1, #m.nudos do
    if abs(m.nudos[n][3] - (z or 0)) < 1e-6 then local a = {}; for d = 1, 6 do a[d] = EMP[d] end; m.nudos[n].ap = a end
  end
end

-- Borra elementos: b, l, n = conjuntos {[id]=true}. Los nudos sin elementos se quitan si `limpiar`.
function M.borrar(m, sb, sl, sn, limpiar)
  sb, sl, sn = sb or {}, sl or {}, sn or {}
  for k = 1, #m.barras do if sn[m.barras[k].i] or sn[m.barras[k].j] then sb[k] = true end end
  for k = 1, #m.laminas do for q = 1, 4 do if sn[m.laminas[k].n[q]] then sl[k] = true end end end
  local function compactar(t, s)
    local mapa, r = {}, {}
    for k = 1, #t do if not s[k] then r[#r + 1] = t[k]; mapa[k] = #r end end
    return r, mapa
  end
  if limpiar then
    local us, antes = {}, {}
    for k = 1, #m.barras do local b = m.barras[k]; local t = sb[k] and antes or us; t[b.i], t[b.j] = true, true end
    for k = 1, #m.laminas do local t = sl[k] and antes or us; for q = 1, 4 do t[m.laminas[k].n[q]] = true end end
    for n in pairs(antes) do if not us[n] then sn[n] = true end end
  end
  local mb, ml, mn
  m.barras, mb = compactar(m.barras, sb)
  m.laminas, ml = compactar(m.laminas, sl)
  m.nudos, mn = compactar(m.nudos, sn)
  for k = 1, #m.barras do local b = m.barras[k]; b.i, b.j = mn[b.i], mn[b.j] end
  for k = 1, #m.laminas do local n = m.laminas[k].n; for q = 1, 4 do n[q] = mn[n[q]] end end
  local function cargas(t, campo, mapa)
    local r = {}
    for k = 1, #t do
      local v = mapa[t[k][campo]]
      if v then t[k][campo] = v; r[#r + 1] = t[k] end
    end
    return r
  end
  m.cn, m.cb, m.ca = cargas(m.cn, "n", mn), cargas(m.cb, "b", mb), cargas(m.ca, "l", ml)
end

-- Divide la barra k en la distancia a desde i, con un nudo nuevo n
function M.partir_barra(m, k, a, n)
  local b, L = m.barras[k], 0
  local p, q = m.nudos[b.i], m.nudos[b.j]
  L = math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2)
  if a < 1e-4 or a > L - 1e-4 then return end
  local c = {}
  for z, v in pairs(b) do c[z] = v end
  c.i, c.ri, c.bi = n, nil, nil
  b.j, b.rj, b.bj = n, nil, nil
  m.barras[#m.barras + 1] = c
  local k2 = #m.barras
  for i = #m.cb, 1, -1 do
    local w = m.cb[i]
    if w.b == k then
      local w0 = w.a or 0
      if w.t == "w" then
        local w1 = w.z or L
        local v2 = w.w2 or w.w1
        if w0 >= a then w.b = k2; w.a = w0 - a; if w.z then w.z = w1 - a end
        elseif w1 > a then
          local vm = w.w1 + (v2 - w.w1) * (a - w0) / (w1 - w0)
          local o = { c = w.c, b = k2, t = "w", dir = w.dir, a = 0, z = w.z and w1 - a or nil, w1 = vm, w2 = v2 }
          w.z, w.w2 = a, vm
          m.cb[#m.cb + 1] = o
        end
      elseif w0 >= a then w.b = k2; w.a = w0 - a end
    end
  end
  return k2
end

-- Divide una lamina en nx x ny; parte las barras de los bordes. Conserva las cargas.
function M.dividir_lamina(m, k, nx, ny)
  local l = m.laminas[k]
  local P, N = {}, {}
  for q = 1, 4 do P[q] = m.nudos[l.n[q]] end
  for j = 0, ny do
    N[j] = {}
    for i = 0, nx do
      local r, s, p = i / nx, j / ny, {}
      for d = 1, 3 do
        p[d] = (1 - r) * (1 - s) * P[1][d] + r * (1 - s) * P[2][d] + r * s * P[3][d] + (1 - r) * s * P[4][d]
      end
      N[j][i] = M.nudo(m, p[1], p[2], p[3])
      if i == 0 or j == 0 or i == nx or j == ny then
        M.partir_en(m, N[j][i])
      end
    end
  end
  local cargas = {}
  for i = 1, #m.ca do if m.ca[i].l == k then cargas[#cargas + 1] = m.ca[i] end end
  for j = 1, ny do
    for i = 1, nx do
      local n, id = { N[j - 1][i - 1], N[j - 1][i], N[j][i], N[j][i - 1] }, k
      if i == 1 and j == 1 then l.n = n
      else
        local c = {}
        for z, v in pairs(l) do c[z] = v end
        c.n = n
        m.laminas[#m.laminas + 1] = c
        id = #m.laminas
        for z = 1, #cargas do
          local o = {}
          for y, v in pairs(cargas[z]) do o[y] = v end
          o.l = id
          m.ca[#m.ca + 1] = o
        end
      end
    end
  end
end

-- Parte las barras que pasan por el nudo n sin estar conectadas a el
function M.partir_en(m, n)
  local p, hecho = m.nudos[n], false
  for k = 1, #m.barras do
    local b = m.barras[k]
    if b.i ~= n and b.j ~= n then
      local a, c = m.nudos[b.i], m.nudos[b.j]
      local x, y, z = c[1] - a[1], c[2] - a[2], c[3] - a[3]
      local L = math.sqrt(x * x + y * y + z * z)
      local s = ((p[1] - a[1]) * x + (p[2] - a[2]) * y + (p[3] - a[3]) * z) / L
      if s > 1e-3 and s < L - 1e-3 then
        local e = abs(a[1] + x * s / L - p[1]) + abs(a[2] + y * s / L - p[2]) + abs(a[3] + z * s / L - p[3])
        if e < 1e-3 then M.partir_barra(m, k, s, n); hecho = true end
      end
    end
  end
  return hecho
end

-- ------------------------------------------------------------ plantillas
-- d = { nx, ny, np, lx, ly, h, h1, cm, cv, muros }
function M.edificio(d)
  local m = M.nuevo("3D")
  m.nom = "Edificio"
  m.ejes, m.pisos = { x = {}, y = {} }, {}
  for i = 0, d.nx do m.ejes.x[i + 1] = i * d.lx end
  for i = 0, d.ny do m.ejes.y[i + 1] = i * d.ly end
  local z = { [0] = 0 }
  for p = 1, d.np do z[p] = (d.h1 or d.h) + (p - 1) * d.h; m.pisos[p] = { z = z[p], d = true } end
  local N = {}
  for p = 0, d.np do
    N[p] = {}
    for i = 0, d.nx do
      N[p][i] = {}
      for j = 0, d.ny do N[p][i][j] = M.nudo(m, i * d.lx, j * d.ly, z[p]) end
    end
  end
  for p = 1, d.np do
    for i = 0, d.nx do for j = 0, d.ny do M.barra(m, N[p - 1][i][j], N[p][i][j], 2) end end
    for j = 0, d.ny do for i = 1, d.nx do M.barra(m, N[p][i - 1][j], N[p][i][j], 1) end end
    for i = 0, d.nx do for j = 1, d.ny do M.barra(m, N[p][i][j - 1], N[p][i][j], 1) end end
    for i = 1, d.nx do
      for j = 1, d.ny do
        local l = M.lamina(m, N[p][i - 1][j - 1], N[p][i][j - 1], N[p][i][j], N[p][i - 1][j], 1, true)
        if (d.cm or 0) ~= 0 then m.ca[#m.ca + 1] = { c = 1, l = l, q = d.cm, dir = "G" } end
        if (d.cv or 0) ~= 0 then m.ca[#m.ca + 1] = { c = 2, l = l, q = d.cv, dir = "G" } end
      end
    end
    if d.muros then
      local c = math.floor(d.nx / 2) + 1
      if d.nx < 2 then c = 1 end
      for _, j in ipairs(d.muros == 1 and { 0 } or { 0, d.ny }) do
        M.lamina(m, N[p - 1][c - 1][j], N[p - 1][c][j], N[p][c][j], N[p][c - 1][j], 2)
      end
    end
  end
  M.empotrar(m)
  return m
end

-- Portico plano XZ
function M.portico(d)
  local m = M.nuevo("XZ")
  m.nom = "Pórtico plano"
  m.ejes, m.pisos = { x = {}, y = { 0 } }, {}
  for i = 0, d.nx do m.ejes.x[i + 1] = i * d.lx end
  local N = {}
  for p = 0, d.np do
    N[p] = {}
    if p > 0 then m.pisos[p] = { z = p * d.h, d = false } end
    for i = 0, d.nx do N[p][i] = M.nudo(m, i * d.lx, 0, p * d.h) end
  end
  for p = 1, d.np do
    for i = 0, d.nx do M.barra(m, N[p - 1][i], N[p][i], 2) end
    for i = 1, d.nx do
      local b = M.barra(m, N[p][i - 1], N[p][i], 1)
      m.cb[#m.cb + 1] = { c = 1, b = b, t = "w", dir = "G", w1 = d.w }
    end
  end
  M.empotrar(m)
  return m
end

-- Armadura plana (Warren con montantes) de n paneles
function M.armadura(d)
  local m = M.nuevo("XZ")
  m.nom = "Armadura plana"
  m.secs = { { nom = "Tubo 10x0.6", forma = "tubo", b = 0.1, h = 0.1, tw = 0.006, tf = 0.006, mat = 2 } }
  m.casos[1].pp = 0
  m.ejes, m.pisos = { x = {}, y = { 0 } }, { { z = d.h, d = false } }
  local a, s, c = {}, {}, { cer = true }
  for i = 0, d.n do m.ejes.x[i + 1] = i * d.l; a[i] = M.nudo(m, i * d.l, 0, 0) end
  for i = 1, d.n - 1 do s[i] = M.nudo(m, i * d.l, 0, d.h) end
  for i = 1, d.n do M.barra(m, a[i - 1], a[i], 1, c) end
  for i = 2, d.n - 1 do M.barra(m, s[i - 1], s[i], 1, c) end
  M.barra(m, a[0], s[1], 1, c); M.barra(m, s[d.n - 1], a[d.n], 1, c)
  for i = 1, d.n - 1 do
    M.barra(m, a[i], s[i], 1, c)
    if i < d.n / 2 then M.barra(m, s[i], a[i + 1], 1, c) end
    if i > d.n / 2 then M.barra(m, s[i], a[i - 1], 1, c) end
    m.cn[#m.cn + 1] = { c = 1, n = a[i], f = { 0, 0, -d.p, 0, 0, 0 } }
  end
  m.nudos[a[0]].ap = { 1, 1, 1, 0, 0, 0 }
  m.nudos[a[d.n]].ap = { 0, 1, 1, 0, 0, 0 }
  return m
end

-- Parrilla XY apoyada en su contorno
function M.parrilla(d)
  local m = M.nuevo("XY")
  m.nom = "Parrilla"
  m.ejes, m.pisos = { x = {}, y = {} }, {}
  local N = {}
  for i = 0, d.nx do
    N[i] = {}
    m.ejes.x[i + 1] = i * d.lx
    for j = 0, d.ny do m.ejes.y[j + 1] = j * d.ly; N[i][j] = M.nudo(m, i * d.lx, j * d.ly, 0) end
  end
  for i = 0, d.nx do
    for j = 0, d.ny do
      if i > 0 then M.barra(m, N[i - 1][j], N[i][j], 1) end
      if j > 0 then M.barra(m, N[i][j - 1], N[i][j], 1) end
      if i == 0 or j == 0 or i == d.nx or j == d.ny then m.nudos[N[i][j]].ap = { 0, 0, 1, 0, 0, 0 }
      else m.cn[#m.cn + 1] = { c = 1, n = N[i][j], f = { 0, 0, -d.p, 0, 0, 0 } } end
    end
  end
  return m
end

-- Muro de contencion en voladizo, con empuje triangular Ka*g*z
function M.muro(d)
  local m = M.nuevo("3D")
  m.nom = "Muro de contención"
  m.ejes, m.pisos = { x = { 0, d.l }, y = { 0 } }, { { z = d.h, d = false } }
  m.casos = { { nom = "CP", pp = 1 }, { nom = "EMP", pp = 0 } }
  m.combos = { { nom = "CP+EMP", f = { 1, 1 } }, { nom = "1.2CP+1.6EMP", f = { 1.2, 1.6 } } }
  m.masa = { 1, 0 }
  m.esps = { { nom = "Muro", t = d.t, mat = 1 } }
  local a, b = M.nudo(m, 0, 0, 0), M.nudo(m, d.l, 0, 0)
  local c, e = M.nudo(m, d.l, 0, d.h), M.nudo(m, 0, 0, d.h)
  local l = M.lamina(m, a, b, c, e, 1)
  m.ca[1] = { c = 2, l = l, q = d.k, dir = "Y", z0 = d.h }
  M.dividir_lamina(m, l, d.nx, d.nz)
  M.empotrar(m)
  return m
end

-- Nave a dos aguas: porticos de armadura con correas
function M.nave(d)
  local m = M.nuevo("3D")
  m.nom = "Nave industrial"
  m.secs = { { nom = "Correa/cuerda", forma = "cajon", b = 0.1, h = 0.1, tf = 0.004, tw = 0.004, mat = 2 },
             { nom = "Columna W", forma = "I", b = 0.2, h = 0.3, tf = 0.012, tw = 0.008, mat = 2 } }
  m.casos = { { nom = "CP", pp = 1 }, { nom = "CT", pp = 0 }, { nom = "V", pp = 0 } }
  m.combos = { { nom = "1.4CP", f = { 1.4, 0, 0 } }, { nom = "1.2CP+1.6CT", f = { 1.2, 1.6, 0 } } }
  m.masa = { 1, 0, 0 }
  m.ejes, m.pisos = { x = { 0, d.l / 2, d.l }, y = {} }, { { z = d.h, d = false }, { z = d.h + d.f, d = false } }
  local c, np = { cer = true }, d.n
  local ant
  for q = 0, d.nm do
    local y = q * d.s
    m.ejes.y[q + 1] = y
    local inf, sup = {}, {}
    for i = 0, np do
      local x = i * d.l / np
      inf[i] = M.nudo(m, x, y, d.h)
      sup[i] = M.nudo(m, x, y, d.h + 0.6 + d.f * (1 - math.abs(2 * i / np - 1)))
    end
    local b1, b2 = M.nudo(m, 0, y, 0), M.nudo(m, d.l, y, 0)
    M.barra(m, b1, inf[0], 2, { ang = 0 }); M.barra(m, b2, inf[np], 2)
    M.barra(m, inf[0], sup[0], 2); M.barra(m, inf[np], sup[np], 2)
    for i = 1, np do
      M.barra(m, inf[i - 1], inf[i], 1); M.barra(m, sup[i - 1], sup[i], 1)
      if i <= np / 2 then M.barra(m, sup[i - 1], inf[i], 1, c) else M.barra(m, inf[i - 1], sup[i], 1, c) end
      if i < np then M.barra(m, inf[i], sup[i], 1, c) end
    end
    if ant then
      for i = 0, np do
        local b = M.barra(m, ant[2][i], sup[i], 1)
        m.cb[#m.cb + 1] = { c = 2, b = b, t = "w", dir = "G", w1 = d.w }
      end
      M.barra(m, ant[1][0], inf[0], 1); M.barra(m, ant[1][np], inf[np], 1)
      M.barra(m, ant[1][np / 2], inf[np / 2], 1)
      if q == 1 or q == d.nm then
        for _, e in ipairs({ { ant[3], inf[0] }, { b1, ant[1][0] }, { ant[4], inf[np] }, { b2, ant[1][np] } }) do
          M.barra(m, e[1], e[2], 1, c)
        end
        for i = 1, np do M.barra(m, ant[2][i - 1], sup[i], 1, c) end
      end
    end
    ant = { inf, sup, b1, b2 }
  end
  M.empotrar(m)
  return m
end

-- Torre espacial de celosia
function M.torre(d)
  local m = M.nuevo("3D")
  m.nom = "Torre de celosía"
  m.secs = { { nom = "Montante", forma = "tubo", b = 0.1, h = 0.1, tw = 0.006, tf = 0.006, mat = 2 },
             { nom = "Diagonal", forma = "tubo", b = 0.06, h = 0.06, tw = 0.004, tf = 0.004, mat = 2 } }
  m.casos = { { nom = "CP", pp = 1 }, { nom = "V", pp = 0 } }
  m.masa = { 1, 0 }
  m.combos = { { nom = "CP+V", f = { 1, 1 } } }
  m.ejes, m.pisos = { x = { 0, d.a }, y = { 0, d.a } }, {}
  local ant
  for p = 0, d.n do
    local z, r = p * d.h, (d.a - d.b) / 2 * p / d.n
    if p > 0 then m.pisos[p] = { z = z, d = false } end
    local q = { M.nudo(m, r, r, z), M.nudo(m, d.a - r, r, z), M.nudo(m, d.a - r, d.a - r, z), M.nudo(m, r, d.a - r, z) }
    if ant then
      for k = 1, 4 do
        M.barra(m, ant[k], q[k], 1); M.barra(m, q[k], q[k % 4 + 1], 2)
        M.barra(m, ant[k], q[k % 4 + 1], 2, { cer = true }); M.barra(m, ant[k % 4 + 1], q[k], 2, { cer = true })
        m.cn[#m.cn + 1] = { c = 2, n = q[k], f = { d.w, 0, 0, 0, 0, 0 } }
      end
    end
    ant = q
  end
  M.empotrar(m)
  return m
end

return M
