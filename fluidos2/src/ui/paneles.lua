-- ui/paneles.lua - Formularios de propiedades, condiciones y diseño, y paneles de resultados (tablas, perfil, cascada, Moody).
local E = require("ui.estado")
local D = require("ui.dialogo")
local W = require("ui.visor")
local U = require("ui.unidades")
local G = require("ui.graf")
local M = require("core.modelo")
local F = require("core.fluido")
local R = require("core.red")
local S = require("core.diseno")
local L = require("core.perfil")
local X = require("core.metodo")
local Mo = require("mod.fr1").Mo
local Pn = {}
local abs, max, min, floor = math.abs, math.max, math.min, math.floor
local function et(s, c) return s .. " (" .. U.et(c) .. ")" end
local function K(c, v) return U.val(c, v) end
local function In(c, v) return U.int(c, v) end
Pn.et, Pn.K, Pn.In = et, K, In
local aviso = function(s) Pn.aviso(s) end
local function aplicar(fn, txt) E.guardar_paso(); fn(); E.cambio(); if txt then aviso(txt) end end
Pn.aplicar = aplicar
local function cu(id, e, c, v, a, b) return { id = id, etq = et(e, c), valor = K(c, v), min = a, max = b } end   -- campo con unidad
local function cn(id, e, v, a, b) return { id = id, etq = e, valor = v, min = a, max = b } end
local function co(id, e, o, v) return { id = id, etq = e, tipo = "opcion", opciones = o, valor = v } end
local function ct(id, e, v) return { id = id, etq = e, tipo = "texto", valor = v, largo = 8 } end

local TIPN = { N = "Nudo", T = "Tanque", P = "Tanque presurizado", L = "Nivel libre o chimenea", R = "Cámara rompe presión", D = "Descarga libre" }
Pn.TIPN = TIPN
local COEF = { { "e", "Rugosidad ε", "rug" }, { "e", "Rugosidad ε", "rug" }, { "e", "Rugosidad ε", "rug" }, { "f", "Factor f" }, { "C", "C (Hazen)" }, { "n", "n (Manning)" } }
local function nn(n) return TIPN[E.m.nudos[n].t] .. " " .. E.m.nudos[n].nom end
Pn.nn = nn
local function nt(k) return R.nom_t(E.m, k) end
local function repetido(lista, nom, yo) for i, o in ipairs(lista) do if i ~= yo and o.nom == nom then return true end end end
local function ext(t) return E.m.nudos[t.i].nom .. "-" .. E.m.nudos[t.j].nom end

-- ------------------------------------------------------------ propiedades
-- con varios elementos solo se cambia lo que se escribe
local function guarda(l, o, c, d, conv)
  for _, q in ipairs(c) do
    if #l == 1 or q.tipo == "opcion" and d.v[q.id] ~= q.valor or q.tipo ~= "opcion" and not D.sin_tocar(d.d, q.id) then for _, k in ipairs(l) do conv(o[k], q.id, d.v[q.id]) end end
  end
end
function Pn.nudos(l)
  local m, o = E.m, E.m.nudos[l[1]]
  for _, n in ipairs(l) do if m.nudos[n].t ~= o.t then return aviso("Seleccione nudos del mismo tipo") end end
  local c = {}
  if #l == 1 then c[1] = ct("nom", "Nombre", o.nom) end
  local function p(q) c[#c + 1] = q end
  if R.FIJO[o.t] then p(cu("H", o.t == "R" and "Nivel del agua" or "Nivel del agua H", "long", o.H)) end
  if o.t == "P" then p(cu("pg", "Presión del gas", "pres", o.pg)) end
  p(cu("z", R.FIJO[o.t] and "Cota del fondo" or "Cota z", "long", o.z))
  if o.t == "N" then p(cu("q", "Consumo q", "caudal", o.q)) elseif o.t == "L" then p(cu("q", "Sale (- si entra)", "caudal", o.q)) end
  if o.t == "D" then p(cu("d", "Boquilla (0: no)", "diam", o.d, 0)); p(cn("cd", "Cd de la boquilla", o.cd, 0.01, 1)) end
  local UN = { H = "long", z = "long", pg = "pres", q = "caudal", d = "diam" }
  D.form({ titulo = #l == 1 and nn(l[1]) or #l .. " nudos: escriba solo lo que cambia", campos = c, aceptar = function(v, d)
    if v.nom and (v.nom == "" or repetido(m.nudos, v.nom, l[1])) then return "Use un nombre que no se repita" end
    if #l == 1 and v.H and In("long", v.H) < In("long", v.z) then return "El nivel queda bajo el fondo" end
    aplicar(function() guarda(l, m.nudos, c, { v = v, d = d }, function(q, id, x) q[id] = UN[id] and In(UN[id], x) or x end) end)
  end })
end
function Pn.tubos(l)
  local m, o = E.m, E.m.tramos[l[1]]
  local q = COEF[m.op.ley]
  local c = {}
  if #l == 1 then c[1] = ct("nom", "Nombre", o.nom) end
  c[#c + 1] = cu("L", "Longitud", "long", o.L, 1e-6)
  c[#c + 1] = cu("D", "Diámetro", "diam", o.D, 1e-6)
  c[#c + 1] = q[3] and cu("ru", q[2], q[3], o.e, 0) or cn("ru", q[2], o[q[1]], 1e-6)
  c[#c + 1] = cu("qr", "Gasto en ruta", "caudal", o.qr or 0)
  c[#c + 1] = co("cer", "Estado", { "abierto", "cerrado" }, o.cer and 2 or 1)
  local UN = { L = "long", D = "diam", qr = "caudal" }
  D.form({ titulo = #l == 1 and "Tubo " .. o.nom .. "  (" .. ext(o) .. ")  ΣK = " .. U.num(o.K) or #l .. " tubos: escriba solo lo que cambia", campos = c, aceptar = function(v, d)
    if v.nom and (v.nom == "" or repetido(m.tramos, v.nom, l[1])) then return "Use un nombre que no se repita" end
    aplicar(function()
      guarda(l, m.tramos, c, { v = v, d = d }, function(t, id, x)
        if id == "cer" then t.cer = x == 2 or nil
        elseif id == "ru" then t[q[1]] = q[3] and In(q[3], x) or x
        elseif id == "L" then local n = In("long", x); for _, p in ipairs(t.v) do p[1] = p[1] * n / t.L end; t.L = n
        else t[id] = UN[id] and In(UN[id], x) or x end
      end)
    end)
  end })
end
function Pn.puntos(k)                                       -- curva H-Q de la bomba
  local t = E.m.tramos[k]
  local it = {}
  for i, p in ipairs(t.pt) do it[i] = "Q = " .. U.n("caudal", p[1]) .. "   H = " .. U.n("long", p[2]) .. "   η = " .. (p[3] > 0 and U.num(100 * p[3], 3) .. "%" or "-") end
  it[#it + 1] = "Agregar punto..."
  D.menu({ titulo = et("Curva de " .. t.nom .. ": Q", "caudal") .. ", " .. et("H", "long"), items = it, elegir = function(i)
    local p = t.pt[i] or { 0, 0, 0 }
    local c = { cu("q", "Caudal", "caudal", p[1], 0), cu("h", "Altura", "long", p[2], 0), cn("e", "Eficiencia % (0: no)", 100 * p[3], 0, 100) }
    if t.pt[i] and #t.pt > 1 then c[4] = co("b", "Punto", { "conservar", "borrar" }, 1) end
    D.form({ titulo = "Punto de la curva", campos = c, aceptar = function(v)
      aplicar(function()
        if v.b == 2 then table.remove(t.pt, i)
        else t.pt[i] = { In("caudal", v.q), In("long", v.h), v.e / 100 }; table.sort(t.pt, function(a, b) return a[1] < b[1] end) end
      end, #t.pt == 1 and "Con un punto se supone H = 4/3·H1 - (H1/3)·(Q/Q1)²" or nil)
      Pn.puntos(k)
    end })
  end })
end
function Pn.maquina(k)
  local m, t = E.m, E.m.tramos[k]
  local est = co("cer", "Estado", { "en servicio", "cerrada" }, t.cer and 2 or 1)
  local function fin(v, fn, sigue)
    if v.nom == "" or repetido(m.tramos, v.nom, k) then return "Use un nombre que no se repita" end
    aplicar(function() t.nom, t.cer = v.nom, v.cer == 2 or nil; fn() end)
    if sigue then sigue() end
  end
  if t.t == "bomba" then
    D.menu({ titulo = nt(k) .. "  (" .. ext(t) .. ")", items = { "Curva H-Q por puntos", "Potencia y eficiencia", "Altura fija", "Velocidad, serie, paralelo y nombre", "Invertir el sentido" }, sel = t.mod, elegir = function(i)
      if i == 1 then if t.mod ~= 1 then aplicar(function() t.mod = 1 end) end; Pn.puntos(k)
      elseif i == 2 then D.form({ titulo = "Bomba " .. t.nom, campos = { cu("P", "Potencia al eje", "pot", t.P, 1e-6), cn("e", "Eficiencia (%)", 100 * t.eta, 1, 100) }, aceptar = function(v) aplicar(function() t.mod, t.P, t.eta = 2, In("pot", v.P), v.e / 100 end) end })
      elseif i == 3 then D.form({ titulo = "Bomba " .. t.nom, campos = { cu("H", "Altura", "long", t.Hb, 0), cn("e", "Eficiencia (%)", 100 * t.eta, 1, 100) }, aceptar = function(v) aplicar(function() t.mod, t.Hb, t.eta = 3, In("long", v.H), v.e / 100 end) end })
      elseif i == 4 then D.form({ titulo = "Bomba " .. t.nom, campos = { ct("nom", "Nombre", t.nom), cn("w", "Velocidad relativa N/N0", t.w, 0.1, 2), cn("ns", "Iguales en serie", t.ns, 1, 20), cn("np", "Iguales en paralelo", t.np, 1, 20), est }, aceptar = function(v) return fin(v, function() t.w, t.ns, t.np = v.w, floor(v.ns), floor(v.np) end) end })
      else aplicar(function() M.invertir(t) end, "Impulsa de " .. ext(t)) end
    end })
  elseif t.t == "turbina" then
    D.form({ titulo = "Turbina " .. t.nom .. "  (" .. ext(t) .. ")", campos = { ct("nom", "Nombre", t.nom), co("mod", "Dato", { "potencia", "carga" }, t.mod), cu("P", "Potencia al eje", "pot", t.P, 1e-6), cu("H", "Carga que toma", "long", t.Ht, 0), cn("e", "Eficiencia (%)", 100 * t.eta, 1, 100), est },
      aceptar = function(v) return fin(v, function() t.mod, t.P, t.Ht, t.eta = v.mod, In("pot", v.P), In("long", v.H), v.e / 100 end) end })
  else
    D.form({ titulo = "Válvula " .. t.nom .. "  (" .. ext(t) .. ")", campos = { ct("nom", "Nombre", t.nom), co("tv", "Tipo", { "con pérdida K", "antirretorno", "reductora", "control Q" }, t.tv), cu("D", "Diámetro", "diam", t.D, 1e-6), cn("K", "K abierta", t.K, 0), cu("p", "Presión a la salida", "pres", t.p), cu("Q", "Caudal fijado", "caudal", t.Q, 0), est },
      aceptar = function(v) return fin(v, function() t.tv, t.D, t.K, t.p, t.Q = v.tv, In("diam", v.D), v.K, In("pres", v.p), In("caudal", v.Q) end) end })
  end
end
function Pn.editar()
  local n, t = E.lista("n"), E.lista("t")
  if #n + #t == 0 then return aviso("Seleccione un elemento (clic) y use ENTER") end
  if #n > 0 and #t > 0 then return aviso("Seleccione solo nudos o solo tramos") end
  if #n > 0 then return Pn.nudos(n) end
  for _, k in ipairs(t) do if E.m.tramos[k].t ~= "tubo" then if #t == 1 then return Pn.maquina(k) end; return aviso("Edite las máquinas y válvulas de una en una") end end
  Pn.tubos(t)
end
-- tubos seleccionados
local function tubos(fn, uno)
  local l = {}
  for _, k in ipairs(E.lista("t")) do if E.m.tramos[k].t == "tubo" then l[#l + 1] = k end end
  if #l == 0 then return aviso("Seleccione primero " .. (uno and "un tubo" or "uno o varios tubos")) end
  if uno and #l > 1 then return aviso("Seleccione un solo tubo") end
  fn(l)
end
function Pn.accesorios()
  tubos(function(l)
    local t = E.m.tramos[l[1]]
    local it = {}
    for i, a in ipairs(t.ac) do it[i] = (a.n ~= 1 and a.n .. " x " or "") .. a.nom .. "  K = " .. U.num(a.K) .. "  en " .. U.num(100 * a.s, 3) .. "%" end
    local q = #it
    for _, s in ipairs({ "Agregar accesorio...", "Agregar ensanche o contracción...", "Agregar longitud equivalente...", "Quitar todos" }) do it[#it + 1] = s end
    local function pon(a) aplicar(function() for _, k in ipairs(l) do local b = E.m.tramos[k]; b.ac[#b.ac + 1] = E.copia(a); M.K(b) end end); Pn.accesorios() end
    D.menu({ titulo = #l == 1 and "Tubo " .. t.nom .. ": ΣK = " .. U.num(t.K) or #l .. " tubos (lista del " .. t.nom .. ")", items = it, ancho = 300, sel = q + 1, elegir = function(i)
      if i <= q then
        local a = t.ac[i]
        D.form({ titulo = a.nom, campos = { cn("n", "Cantidad (0: quitar)", a.n, 0, 100), cn("K", "K", a.K, 0), cn("s", "Posición (% de L)", 100 * a.s, 0, 100) }, aceptar = function(v)
          aplicar(function() if v.n == 0 then table.remove(t.ac, i) else a.n, a.K, a.s = v.n, v.K, v.s / 100 end; M.K(t) end); Pn.accesorios()
        end })
      elseif i == q + 1 then
        local n = {}
        for j, a in ipairs(F.ACC) do n[j] = a[1] .. "  (K = " .. U.num(a[2]) .. ")" end
        D.menu({ titulo = "Accesorio", items = n, ancho = 280, elegir = function(j)
          local a = F.ACC[j]
          D.form({ titulo = a[1], campos = { cn("n", "Cantidad", 1, 1, 100), cn("K", "K", a[2], 0), cn("s", "Posición (% de L)", 100 * a[3], 0, 100) }, aceptar = function(v) pon({ nom = a[1], K = v.K, s = v.s / 100, n = v.n }) end })
        end })
      elseif i == q + 2 then
        D.form({ titulo = "Pieza corta en el tubo " .. t.nom, campos = { co("t", "Pieza", { "ensanche al entrar", "contracción al entrar" }, 1), cu("d", "Diámetro anterior", "diam", 0.6 * t.D, 1e-6) }, aceptar = function(v)
          local d = In("diam", v.d)
          if v.t == 1 and d >= t.D or v.t == 2 and d <= t.D then return v.t == 1 and "El anterior debe ser menor" or "El anterior debe ser mayor" end
          pon({ nom = v.t == 1 and "Ensanche brusco" or "Contracción brusca", K = v.t == 1 and F.ensanche(t.D, d) or F.contraccion(t.D, d), s = 0, n = 1 })
        end })
      elseif i == q + 3 then
        D.form({ titulo = "Longitud equivalente", campos = { cu("Le", "Le", "long", 5, 0), cn("f", "f del tubo", 0.02, 0.001, 1), cn("s", "Posición (% de L)", 50, 0, 100) }, aceptar = function(v) pon({ nom = "Longitud equivalente", K = v.f * In("long", v.Le) / t.D, s = v.s / 100, n = 1 }) end })
      else aplicar(function() for _, k in ipairs(l) do local b = E.m.tramos[k]; b.ac = {}; M.K(b) end end, "Accesorios quitados") end
    end })
  end)
end
function Pn.vertices()
  tubos(function(l)
    local t, it = E.m.tramos[l[1]], {}
    for i, p in ipairs(t.v) do it[i] = "a " .. U.t("long", p[1]) .. " del inicio, z = " .. U.t("long", p[2]) end
    it[#it + 1] = "Agregar vértice..."
    D.menu({ titulo = "Trazado en perfil del tubo " .. t.nom, items = it, ancho = 280, elegir = function(i)
      local p = t.v[i] or { t.L / 2, (E.m.nudos[t.i].z + E.m.nudos[t.j].z) / 2 }
      local c = { cu("s", "Distancia desde " .. E.m.nudos[t.i].nom, "long", p[1], 0), cu("z", "Cota del tubo", "long", p[2]) }
      if t.v[i] then c[3] = co("b", "Vértice", { "conservar", "borrar" }, 1) end
      D.form({ titulo = "Vértice", campos = c, aceptar = function(v)
        local s = In("long", v.s)
        if s <= 0 or s >= t.L then return "Debe quedar dentro del tubo, L = " .. U.t("long", t.L) end
        aplicar(function() if v.b == 2 then table.remove(t.v, i) else t.v[i] = { s, In("long", v.z) }; table.sort(t.v, function(a, b) return a[1] < b[1] end) end end)
        Pn.vertices()
      end })
    end })
  end, true)
end
function Pn.tipo_nudo()
  local l = E.lista("n")
  if #l == 0 then return aviso("Seleccione primero nudos") end
  local O = { "N", "T", "P", "L", "R", "D" }
  local it = {}
  for i, t in ipairs(O) do it[i] = TIPN[t] end
  D.menu({ titulo = "Cambiar a", items = it, elegir = function(i)
    aplicar(function()
      for _, n in ipairs(l) do Pn.convertir(E.m, n, O[i]) end
    end)
  end })
end
function Pn.convertir(m, n, t)
  local o = m.nudos[n]
  if o.t == t then return end
  local antes = M.LETRAS[o.t]
  o.t = t
  if R.FIJO[t] and o.H < o.z then o.H = o.z + 5 end
  if t == "P" and o.pg == 0 then o.pg = 100 end
  if t ~= "N" and t ~= "L" then o.q = 0 end
  if (M.LETRAS[t] or false) ~= (antes or false) then                -- nombre de la serie que le toca
    o.nom = "\0"
    local i = 1
    local function s() return M.LETRAS[t] and i <= 26 and string.char(64 + i) or tostring(i) end
    while repetido(m.nudos, s(), n) do i = i + 1 end
    o.nom = s()
  end
  local q = {}
  for _, c in ipairs(m.inc) do if not (c.o == "n" and c.id == n) then q[#q + 1] = c end end
  m.inc = q
end
function Pn.opciones()
  local o = E.m.op
  D.form({ titulo = "Opciones de cálculo", campos = { co("ley", "Pérdida por fricción", { "Colebrook", "Swamee-Jain", "Haaland", "Darcy, f dado", "Hazen-Williams", "Manning" }, o.ley), cn("T", "Agua a (°C)", o.T, 0, 100),
    cu("alt", "Altitud", "long", o.alt, -400, U.val("long", 6000)), cu("v0", "V inicial del gradiente", "vel", o.v0, 1e-3), ct("nom", "Nombre", E.m.nom) }, aceptar = function(v)
      aplicar(function() o.ley, o.T, o.alt, o.v0 = v.ley, v.T, In("long", v.alt), In("vel", v.v0); E.m.nom = v.nom end, "Revise el coeficiente de cada tubo si cambió la fórmula")
    end })
end

-- ------------------------------------------------------------ incógnitas, condiciones y restricciones
local CAMPO = { H = { "Nivel H", "long" }, z = { "Cota z", "long" }, q = { "Consumo", "caudal" }, pg = { "Presión del gas", "pres" }, D = { "Diámetro", "diam" }, L = { "Longitud", "long" }, ru = { "Rugosidad" }, qr = { "Gasto en ruta", "caudal" }, K = { "ΣK" }, P = { "Potencia", "pot" }, w = { "Velocidad N/N0" } }
local function un(q) if q.c == "ru" then return COEF[E.m.op.ley][3] end return CAMPO[q.c][2] end
local function campos_de(o, id)
  if o == "n" then
    local n = E.m.nudos[id]
    return n.t == "P" and { "H", "pg", "z" } or R.FIJO[n.t] and { "H", "z" } or n.t == "D" and { "z" } or { "q", "z" }
  end
  local t = E.m.tramos[id]
  return t.t == "tubo" and { "D", "L", "ru", "qr", "K" } or t.t == "bomba" and t.mod == 2 and { "P" } or t.t == "valvula" and { "K" } or {}
end
local function nom_q(q) return CAMPO[q.c][1] .. " de " .. (q.o == "n" and nn(q.id) or nt(q.id)) end
Pn.nom_q = nom_q
local function uno()                                        -- único elemento seleccionado
  local n, t = E.lista("n"), E.lista("t")
  if #n + #t ~= 1 then return end
  return n[1] and "n" or "t", n[1] or t[1]
end
function Pn.incognita()
  local o, id = uno()
  if not o then return aviso("Seleccione el nudo o tramo que tiene la incógnita") end
  local c, it = campos_de(o, id), {}
  if #c == 0 then return aviso("Ese elemento no admite incógnitas") end
  local function ya(k) for i, q in ipairs(E.m.inc) do if q.o == o and q.id == id and q.c == k then return i end end end
  for i, k in ipairs(c) do it[i] = CAMPO[k][1] .. (ya(k) and "  (quitar)" or "") end
  D.menu({ titulo = "Incógnita en " .. (o == "n" and nn(id) or nt(id)), items = it, elegir = function(i)
    aplicar(function() local p = ya(c[i]); if p then table.remove(E.m.inc, p) else E.m.inc[#E.m.inc + 1] = { o = o, id = id, c = c[i] } end end,
      ya(c[i]) and "Incógnita quitada" or "Escriba ahora una condición por incógnita (C)")
  end })
end
local COND = { Q = { "Caudal", "caudal", "Q" }, V = { "Velocidad", "vel", "V" }, h = { "Pérdida", "long", "h" }, H = { "Carga H", "long", "H" }, p = { "Presión", "pres", "p" }, dH = { "Diferencia de H", "long" }, rQ = { "Razón de caudales" }, rD = { "Razón de diámetros" } }
local function txt_cond(c)
  local N, T = E.m.nudos, E.m.tramos
  if c.k == "dH" then return "H" .. N[c.id].nom .. " - H" .. N[c.id2].nom .. " = " .. U.t("long", c.v)
  elseif c.k == "rQ" or c.k == "rD" then local s = c.k == "rQ" and "Q" or "D"; return s .. " " .. T[c.id].nom .. " = " .. U.num(c.v) .. " · " .. s .. " " .. T[c.id2].nom end
  local q = COND[c.k]
  if c.k == "H" or c.k == "p" then return q[3] .. " en " .. N[c.id].nom .. " = " .. U.t(q[2], c.v) end
  local t = T[c.id]
  local a, b = N[t.i].nom, N[t.j].nom
  if c.s == -1 then a, b = b, a end
  return q[3] .. " de " .. t.nom .. (c.k == "Q" and " (de " .. a .. " a " .. b .. ")" or "") .. " = " .. U.t(q[2], c.v)
end
Pn.txt_cond = txt_cond
local function form_cond(c, i)                              -- i: posición si ya existe
  local q, C = COND[c.k], {}
  C[1] = q[2] and cu("v", q[1], q[2], c.v) or cn("v", c.k == "rQ" and "Q / Q del otro" or "D / D del otro", c.v)
  if c.k == "Q" then local t = E.m.tramos[c.id]; local a, b = E.m.nudos[t.i].nom, E.m.nudos[t.j].nom; C[2] = co("s", "Sentido", { "de " .. a .. " a " .. b, "de " .. b .. " a " .. a }, c.s == -1 and 2 or 1) end
  if c.k == "V" or c.k == "h" or c.k == "rD" then C[1].min = 1e-9 end
  local tit = c.k == "dH" and "H" .. E.m.nudos[c.id].nom .. " - H" .. E.m.nudos[c.id2].nom or q[1]
  D.form({ titulo = "Condición: " .. tit, campos = C, aceptar = function(v)
    aplicar(function() c.v = q[2] and In(q[2], v.v) or v.v; if v.s then c.s = v.s == 2 and -1 or 1 end; E.m.cond[i or #E.m.cond + 1] = c end, #E.m.inc .. " incógnita(s) y " .. (#E.m.cond + (i and 0 or 1)) .. " condición(es)")
  end })
end
function Pn.condicion()
  local n, t = E.lista("n"), E.lista("t")
  local O, it = nil, {}
  if #n == 1 and #t == 0 then O = { "H", "p" } elseif #n == 2 and #t == 0 then O = { "dH" } elseif #t == 1 and #n == 0 then O = { "Q", "V", "h" }
  elseif #t == 2 and #n == 0 then O = { "rQ", "rD" } else return aviso("Seleccione 1 tramo, 1 nudo, 2 nudos o 2 tubos") end
  local id, id2 = n[1] or t[1], n[2] or t[2]
  for i, k in ipairs(O) do it[i] = COND[k][1] end
  if #t == 1 and E.m.tramos[id].t ~= "tubo" then O, it = { "Q", "h" }, { "Caudal", "Carga H que cambia" } end
  local function pon(i)
    local k = O[i]
    form_cond({ k = k, id = id, id2 = id2, v = ({ Q = 0.05, V = 1, h = 5, H = 100, p = 200, dH = 1, rQ = 1, rD = 1 })[k], s = 1 })
  end
  if #O == 1 then return pon(1) end
  D.menu({ titulo = "Condición conocida", items = it, elegir = pon })
end
local RES = { p = { "Presión", "pres" }, V = { "Velocidad", "vel" }, H = { "Carga", "long" }, Q = { "Caudal", "caudal" } }
local function txt_res(c)
  local s = RES[c.k]
  local d = c.id == 0 and (c.k == "p" or c.k == "H") and "todos los nudos" or c.id == 0 and "todos los tubos" or (c.k == "p" or c.k == "H") and nn(c.id) or nt(c.id)
  return s[1] .. " de " .. d .. (c.op == "min" and " >= " or " <= ") .. U.t(s[2], c.v)
end
Pn.txt_res = txt_res
function Pn.restriccion()
  local O = { { "p", "min", 150 }, { "p", "max", 500 }, { "V", "min", 0.6 }, { "V", "max", 3 }, { "H", "min", 0 }, { "Q", "min", 0.01 } }
  local it = { "Presión mínima", "Presión máxima", "Velocidad mínima", "Velocidad máxima", "Carga H mínima", "Caudal mínimo", "Distribución (AyA): p >= 15 m, V <= 3 m/s" }
  D.menu({ titulo = "Restricción de diseño", items = it, ancho = 300, elegir = function(i)
    if i == 7 then return aplicar(function() local r = E.m.res; r[#r + 1] = { k = "p", id = 0, op = "min", v = 15 * 9.81 }; r[#r + 1] = { k = "V", id = 0, op = "max", v = 3 } end, "Dos restricciones agregadas") end
    local q = O[i]
    local o, id = uno()
    if o ~= ((q[1] == "p" or q[1] == "H") and "n" or "t") then id = nil end
    D.form({ titulo = it[i], campos = { cu("v", RES[q[1]][1], RES[q[1]][2], q[3]), co("a", "Se exige en", id and { "todos", "lo seleccionado" } or { "todos" }, id and 2 or 1) }, aceptar = function(v)
      aplicar(function() E.m.res[#E.m.res + 1] = { k = q[1], id = v.a == 2 and id or 0, op = q[2], v = In(RES[q[1]][2], v.v) } end, "Restricción agregada")
    end })
  end })
end
function Pn.lista()
  local m, it, de = E.m, {}, {}
  for i, q in ipairs(m.inc) do it[#it + 1] = "Incógnita: " .. nom_q(q); de[#it] = { m.inc, i } end
  for i, c in ipairs(m.cond) do it[#it + 1] = "Condición: " .. txt_cond(c); de[#it] = { m.cond, i, 1 } end
  for i, c in ipairs(m.res) do it[#it + 1] = "Restricción: " .. txt_res(c); de[#it] = { m.res, i, 2 } end
  if #it == 0 then return aviso("Sin incógnitas, condiciones ni restricciones") end
  it[#it + 1] = "Quitar todo"
  D.menu({ titulo = #m.inc .. " incógnita(s), " .. #m.cond .. " condición(es), " .. #m.res .. " restricción(es)", items = it, ancho = 306, elegir = function(i)
    local q = de[i]
    if not q then return aplicar(function() m.inc, m.cond, m.res = {}, {}, {} end, "Quitadas") end
    local function quita() aplicar(function() table.remove(q[1], q[2]) end); if #m.inc + #m.cond + #m.res > 0 then Pn.lista() end end
    D.menu({ titulo = it[i], items = q[3] and { "Quitar", "Cambiar el valor" } or { "Quitar" }, ancho = 306, elegir = function(j)
      if j == 1 then return quita() end
      local c = q[1][q[2]]
      if q[3] == 1 then return form_cond(c, q[2]) end
      D.form({ titulo = "Restricción", campos = { cu("v", RES[c.k][1], RES[c.k][2], c.v) }, aceptar = function(v) aplicar(function() c.v = In(RES[c.k][2], v.v) end) end })
    end })
  end })
end
function Pn.pasar()                                          -- lo hallado pasa a ser dato
  if not (E.r and E.r.inc and #E.r.inc > 0) then return aviso("Calcule primero un sistema con incógnitas") end
  local r = E.r.inc
  aplicar(function() for _, q in ipairs(r) do S.poner(E.m, q[1], q[2]) end; E.m.inc, E.m.cond = {}, {} end, "Lo hallado quedó como dato")
end

-- ------------------------------------------------------------ diámetros comerciales, escenarios y barrido
function Pn.comerciales()
  local L, it = E.m.com, {}
  for i, c in ipairs(L) do it[i] = U.t("diam", c[1]) .. "   costo " .. U.num(c[2] / K("long", 1)) .. " por " .. U.et("long") end
  it[#it + 1] = "Agregar diámetro..."
  D.menu({ titulo = "Diámetros comerciales", items = it, elegir = function(i)
    local c = L[i] or { 0.1, 10 }
    local C = { cu("D", "Diámetro interior", "diam", c[1], 1e-6), cn("c", "Costo por " .. U.et("long"), c[2] / K("long", 1), 0) }
    if L[i] and #L > 1 then C[3] = co("b", "Diámetro", { "conservar", "borrar" }, 1) end
    D.form({ titulo = "Diámetro comercial", campos = C, aceptar = function(v)
      local d = In("diam", v.D)
      for j, q in ipairs(L) do if j ~= i and abs(q[1] - d) < 1e-9 then return "Ese diámetro ya está" end end
      aplicar(function() if v.b == 2 then table.remove(L, i) else L[i] = { d, v.c * K("long", 1) }; table.sort(L, function(a, b) return a[1] < b[1] end) end end)
      Pn.comerciales()
    end })
  end })
end
function Pn.disenar()
  local T = {}
  for _, k in ipairs(E.lista("t")) do if E.m.tramos[k].t == "tubo" then T[#T + 1] = k end end
  if #T == 0 then for k, t in ipairs(E.m.tramos) do if t.t == "tubo" and not t.cer then T[#T + 1] = k end end end
  E.lanzar("Probando diámetros", function() return S.comercial(E.m, T, E.m.com, E.paso) end, function(r)
    local f = {}
    for i, k in ipairs(T) do local t, c = E.m.tramos[k], E.m.com[r.ix[k]]; f[i] = { t.nom, U.n("diam", t.D), U.n("diam", c[1]), U.n("vel", r.s.t[k].V), U.num(c[2] * t.L, 5) } end
    local g = {}
    for i, q in ipairs((S.restricciones(r.m, r.s))) do g[i] = { txt_res(q.c), U.n(RES[q.c.k][2], q.v), q.ok and "cumple" or "NO", mal = not q.ok } end
    W.abrir({ titulo = "Diseño con diámetros comerciales", pie = "ENTER: usar estos diámetros   ESC: descartar", al_enter = function()
      W.cerrar(); aplicar(function() for _, k in ipairs(T) do E.m.tramos[k].D = E.m.com[r.ix[k]][1] end end, "Diámetros aplicados (U deshace)")
    end, pest = { { nom = "Resultado", bloques = function() return { { t = "Costo de tubería: " .. U.num(r.costo, 6) }, { cab = { "Tubo", "D antes", et("D", "diam"), et("V", "vel"), "Costo" }, filas = f }, { cab = { "Restricción", "Peor valor", "" }, filas = g },
      "Se parte del diámetro mayor en todos y se reduce, un tamaño por vez, el tubo que más ahorra sin incumplir. Es una solución económica, no siempre la mínima absoluta. Se resolvieron " .. r.n .. " redes." } end } } })
  end)
end
function Pn.escenarios()
  local m, it = E.m, {}
  for i, e in ipairs(m.esc) do it[i] = "Abrir: " .. e.nom end
  local n = #it
  it[n + 1] = "Guardar el sistema actual como escenario..."
  if n > 0 then it[n + 2] = "Comparar con el sistema actual"; it[n + 3] = "Borrar un escenario..." end
  D.menu({ titulo = "Escenarios", items = it, ancho = 290, sel = n + 1, elegir = function(i)
    if i <= n then
      aplicar(function() local q = M.completar(E.copia(m.esc[i].m)); q.esc, q.com = m.esc, m.com; E.m = q; E.sin_sel() end, "Escenario abierto (U vuelve)")
    elseif i == n + 1 then
      D.form({ titulo = "Guardar escenario", campos = { { id = "n", etq = "Nombre", tipo = "texto", valor = "Escenario " .. n + 1, largo = 18 } }, aceptar = function(v)
        if v.n == "" then return "Escriba un nombre" end
        aplicar(function() local q = E.copia(m); q.esc, q.com = nil, nil; m.esc[#m.esc + 1] = { nom = v.n, m = q } end, "Escenario guardado")
      end })
    elseif i == n + 2 then Pn.comparar()
    else
      local b = {}
      for j, e in ipairs(m.esc) do b[j] = e.nom end
      D.menu({ titulo = "Borrar escenario", items = b, elegir = function(j) aplicar(function() table.remove(m.esc, j) end, "Escenario borrado") end })
    end
  end })
end
function Pn.comparar()
  local L = { { nom = "Actual", m = E.m } }
  for _, e in ipairs(E.m.esc) do L[#L + 1] = e end
  E.lanzar("Comparando", function()
    local r = {}
    for i, e in ipairs(L) do local s, q = S.resolver(M.completar(E.copia(e.m)), E.paso); r[i] = { nom = e.nom, s = s, m = q }; if E.paso then E.paso(i / #L) end end
    return r
  end, function(r)
    local function tabla(tit, c, campo, v)
      local ord, ve, cab, f = {}, {}, { "" }, {}
      for i, q in ipairs(r) do cab[i + 1] = q.nom; if q.s then for _, o in ipairs(q.m[campo]) do local id = (o.t or "") .. o.nom; if not ve[id] then ve[id] = o.nom; ord[#ord + 1] = id end end end end
      for j, id in ipairs(ord) do
        f[j] = { ve[id] }
        for i, q in ipairs(r) do local x = "-"; if q.s then for k, o in ipairs(q.m[campo]) do if (o.t or "") .. o.nom == id then x = v(q.s, k); x = x and U.n(c, x, 5) or "-" end end end; f[j][i + 1] = x end
      end
      return { t = tit .. " (" .. U.et(c) .. ")" }, { cab = cab, filas = f }
    end
    local function p(nom, ...) local b = { tabla(...) }; for _, q in ipairs(r) do if not q.s then b[#b + 1] = q.nom .. ": no se pudo calcular." end end; return { nom = nom, bloques = function() return b end } end
    W.abrir({ titulo = "Comparación de escenarios", pest = { p("Caudal", "Caudal", "caudal", "tramos", function(s, k) return s.t[k].Q end), p("Velocidad", "Velocidad", "vel", "tramos", function(s, k) return s.t[k].V end),
      p("Carga H", "Carga", "long", "nudos", function(s, k) return s.H[k] end), p("Presión", "Presión", "pres", "nudos", function(s, k) return s.p[k] end) } })
  end)
end
-- gráfico propio en una pestaña: con izquierda y derecha se lee
local function pestana(nom, fn, pie)
  local p = { nom = nom, z = { k = 1, dx = 0, dy = 0 }, pie = pie or "izq/der: leer valor   TAB: pestaña   ESC: cerrar" }
  p.pinta = function(gc, x, y, w, h) local g = G.nuevo(gc, x, y, w, h, p.z); g.cur = p.cur; fn(g); g:fin() end
  p.flecha = function(k)
    if k == "left" or k == "right" then p.cur = max(0, min(1, (p.cur or 0) + (k == "right" and 0.02 or -0.02)))
    else p.z.k = k == "up" and min(20, p.z.k * 1.25) or max(1, p.z.k / 1.25) end
  end
  p.clic = function(x) p.cur = max(0, min(1, (x - 40) / 270)) end
  return p
end
function Pn.barrido()
  local o, id = uno()
  if not o then return aviso("Seleccione el nudo o tramo cuyo dato va a variar") end
  local c, it = campos_de(o, id), {}
  if o == "t" and E.m.tramos[id].t == "bomba" then c[#c + 1] = "w" end
  if #c == 0 then return aviso("Ese elemento no tiene datos que variar") end
  for i, k in ipairs(c) do it[i] = CAMPO[k][1] end
  D.menu({ titulo = "Dato que varía", items = it, elegir = function(i)
    local q = { o = o, id = id, c = c[i] }
    local u, v = un(q), S.leer(E.m, q)
    local a, b = v * 0.5, v * 1.5
    if v == 0 then a, b = 0, q.c == "K" and 20 or 0.05 elseif q.c == "H" or q.c == "z" then a, b = v - 10, v + 10 end
    local NT, NN = {}, {}
    for k in ipairs(E.m.tramos) do NT[k] = nt(k) end
    for k in ipairs(E.m.nudos) do NN[k] = nn(k) end
    local KM = { "Q", "V", "h", "p", "H" }
    D.form({ titulo = "Barrido: " .. nom_q(q), campos = { { id = "a", etq = "Desde" .. (u and " (" .. U.et(u) .. ")" or ""), valor = U.val(u, a) }, { id = "b", etq = "Hasta", valor = U.val(u, b) }, cn("n", "Puntos", 15, 3, 60),
      co("g", "Se grafica", { "caudal", "velocidad", "pérdida", "presión", "carga H" }, 1), co("t", "Tramo (Q, V, h)", NT, o == "t" and id or 1), co("k", "Nudo (p, H)", NN, o == "n" and id or 1) }, aceptar = function(w)
        local x, y = In(u, w.a), In(u, w.b)
        if y <= x then return "Hasta debe ser mayor que Desde" end
        if x <= 0 and (q.c == "D" or q.c == "L" or q.c == "P" or q.c == "w" or q.c == "ru" and E.m.op.ley > 3) then return "El dato debe ser mayor que cero" end
        local g = { k = KM[w.g], id = w.g <= 3 and w.t or w.k, s = 1 }
        if g.k == "V" and E.m.tramos[g.id].t ~= "tubo" then return "La velocidad se grafica en un tubo" end
        for _, z in ipairs(E.m.inc) do if z.o == q.o and z.id == q.id and z.c == q.c then return "Ese dato es una incógnita" end end
        E.lanzar("Barrido", function() return S.barrido(E.m, q, x, y, floor(w.n), g, E.paso) end, function(r)
          local uy = COND[g.k][2]
          local px, py, f = {}, {}, {}
          for j = 1, #r.x do px[j], py[j] = U.val(u, r.x[j]), U.val(uy, r.y[j]); f[j] = { U.num(px[j], 5), U.num(py[j], 5) } end
          local ex, ey = CAMPO[q.c][1] .. (u and " (" .. U.et(u) .. ")" or ""), COND[g.k][3] .. " de " .. (w.g <= 3 and nt(g.id) or nn(g.id)) .. " (" .. U.et(uy) .. ")"
          W.abrir({ titulo = "Barrido: " .. nom_q(q), pest = { pestana("Gráfico", function(G1) G1:xy({ s = { { x = px, y = py, pts = true } }, ex = ex, ey = ey, nx = CAMPO[q.c][1], ny = COND[g.k][3] }) end),
            { nom = "Tabla", bloques = function() return { { cab = { ex, ey }, filas = f }, r.fal > 0 and r.fal .. " punto(s) sin solución." or nil } end } } })
        end)
      end })
  end })
end

-- ------------------------------------------------------------ resultados
local function hojas(tit, H, sel)
  local p = {}
  for i, h in ipairs(H) do p[i] = { nom = h[1], bloques = function() return h[2] end } end
  W.abrir({ titulo = tit, pest = p, sel = sel })
end
function Pn.procedimiento()
  local H = X.procedimiento(E.mr, E.r)
  if E.r.inc and #E.r.inc > 0 then
    local B = { { t = "Incógnitas y condiciones" }, "Se buscan los valores que cumplen a la vez las ecuaciones de la red y las condiciones, por Newton-Raphson. Cada fila es un intento; al final, el error es cero." }
    local cab, f = { "It." }, {}
    for i, q in ipairs(E.r.inc) do cab[i + 1] = nom_q(q[1]) .. (un(q[1]) and " (" .. U.et(un(q[1])) .. ")" or "") end
    for it, h in ipairs(E.r.hist) do f[it] = { it }; for i, q in ipairs(E.r.inc) do f[it][i + 1] = U.n(un(q[1]), h.u[i], 5) end end
    for i, c in ipairs(E.m.cond) do B[#B + 1] = i .. ". " .. txt_cond(c) end
    B[#B + 1] = { cab = cab, filas = f }
    table.insert(H, 2, { "Incógnitas", B })
  end
  hojas("Procedimiento", H)
end
function Pn.gradiente() E.lanzar("Método del gradiente", function() return X.gradiente(E.mr, E.r, E.paso) end, function(H) hojas("Gradiente hidráulico", H, 2) end) end
function Pn.hardy() E.lanzar("Hardy Cross", function() return X.hardy(E.mr, E.r) end, function(H) hojas("Hardy Cross", H) end) end
function Pn.cornish() E.lanzar("Cornish", function() return X.cornish(E.mr, E.r) end, function(H) hojas("Cornish: balance de cargas", H) end) end

local function balance()
  local m, s, f, e, q = E.mr, E.r, {}, 0, 0
  for n, o in ipairs(m.nudos) do if o.t ~= "N" then local v = -s.Qn[n]; f[#f + 1] = { nn(n), U.n("caudal", max(0, v), 5), U.n("caudal", max(0, -v), 5) }; e = e + max(0, v); q = q + max(0, -v) elseif o.q ~= 0 then f[#f + 1] = { nn(n), U.n("caudal", max(0, -o.q), 5), U.n("caudal", max(0, o.q), 5) }; e = e + max(0, -o.q); q = q + max(0, o.q) end end
  for _, t in ipairs(m.tramos) do if (t.qr or 0) ~= 0 and not t.cer then f[#f + 1] = { "Ruta, tubo " .. t.nom, "0", U.n("caudal", t.qr, 5) }; q = q + t.qr end end
  f[#f + 1] = { "Total", U.n("caudal", e, 5), U.n("caudal", q, 5) }
  return { { t = "Balance de agua" }, { cab = { "", et("Entra al sistema", "caudal"), "Sale" }, filas = f }, "Error: " .. U.num(abs(e - q) < 1e-9 and 0 or U.val("caudal", e - q), 3) .. " " .. U.et("caudal") }
end
function Pn.tablas(sel)
  local m, s = E.mr, E.r
  local fn, ft, fm, fv = {}, {}, {}, {}
  for i, o in ipairs(m.nudos) do fn[i] = { o.nom, U.n("long", o.z, 5), U.n("long", s.H[i], 6), U.n("long", s.H[i] - o.z, 5), U.n("pres", s.p[i], 5), U.n("caudal", s.Qn[i], 5), mal = s.p[i] < -1e-3 } end
  for k, t in ipairs(m.tramos) do
    local r = s.t[k]
    if t.t == "tubo" then
      ft[#ft + 1] = { t.nom, ext(t), U.n("caudal", r.Q, 5), r.V and U.n("vel", r.V) or "-", r.hf and U.n("long", r.hf) or "-", r.hm and U.n("long", r.hm) or "-", r.f and U.num(r.f) or "-", r.Re and U.num(r.Re, 3) or "-", U.n("diam", t.D), r.S and U.num(1000 * r.S, 3) or "-", r.est or "" }
      local P = { { 0, m.nudos[t.i].z } }
      for _, p in ipairs(t.v) do P[#P + 1] = p end
      P[#P + 1] = { t.L, m.nudos[t.j].z }
      if #t.v > 0 and not t.cer then
        local pt = L.tubo(m, s, k)
        for _, p in ipairs(P) do
          local b; for _, q in ipairs(pt) do if not b or abs(q.x - p[1]) <= abs(b.x - p[1]) then b = q end end
          fv[#fv + 1] = { t.nom, U.n("long", p[1]), U.n("long", p[2], 5), U.n("long", b.LP - b.z), U.n("pres", (b.LP - b.z) * s.ag.gam), mal = b.LP < b.z }
        end
      end
    else fm[#fm + 1] = { nt(k), ext(t), U.n("caudal", r.Q, 5), U.n("long", r.h, 5), r.Ph and U.n("pot", r.Ph) or "-", r.P and r.P == r.P and U.n("pot", r.P) or "-", r.eta and U.num(100 * r.eta, 3) or t.eta and t.t ~= "valvula" and U.num(100 * t.eta, 3) or "-", r.est } end
  end
  local p = {}
  local function pon(nom, f, ...) local b = { ... }; if f and #f > 0 then p[#p + 1] = { nom = nom, bloques = function() return b end } end end
  if s.inc and #s.inc > 0 then
    local f, b = {}, { { t = "Valores hallados" } }
    for i, q in ipairs(s.inc) do f[i] = { nom_q(q[1]), U.t(un(q[1]), q[2], 6) } end
    b[2] = { cab = { "Incógnita", "Valor" }, filas = f }; b[3] = { t = "Condiciones que cumple" }
    for _, c in ipairs(m.cond) do b[#b + 1] = txt_cond(c) end
    p[1] = { nom = "Incógnitas", bloques = function() return b end }
  end
  pon("Nudos", fn, { cab = { "Nudo", et("z", "long"), et("H", "long"), "H - z", et("p", "pres"), et("Q que llega", "caudal") }, filas = fn }, "En rojo: presión menor que la atmosférica.")
  pon("Tubos", ft, { cab = { "Tubo", "De-a", et("Q", "caudal"), et("V", "vel"), et("hf", "long"), "hL", "f", "Re", et("D", "diam"), "S (‰)", "" }, filas = ft }, "Q negativo: va del segundo nudo al primero.")
  pon("Máquinas", fm, { cab = { "Elemento", "De-a", et("Q", "caudal"), et("Hi - Hj", "long"), et("P agua", "pot"), "P eje", "η %", "" }, filas = fm }, "Hi - Hj negativo: el elemento da energía al agua.")
  pon("Vértices", fv, { cab = { "Tubo", et("x", "long"), et("z", "long"), "p/γ", et("p", "pres") }, filas = fv })
  if #m.res > 0 then
    local f = {}
    for i, q in ipairs((S.restricciones(m, s))) do local nu = q.c.k == "p" or q.c.k == "H"; f[i] = { txt_res(q.c), U.n(RES[q.c.k][2], q.v), nu and m.nudos[q.id].nom or m.tramos[q.id].nom, q.ok and "cumple" or "NO CUMPLE", mal = not q.ok } end
    pon("Restricciones", f, { cab = { "Restricción", "Peor valor", "En", "" }, filas = f })
  end
  local b = balance(); p[#p + 1] = { nom = "Balance", bloques = function() return b end }
  local av = { { t = "Avisos" } }
  for _, a in ipairs(s.av) do av[#av + 1] = a end
  for _, q in ipairs(L.minimos(m, s)) do if q.cav then av[#av + 1] = "Cavitación en el tubo " .. m.tramos[q.k].nom .. ": la presión absoluta baja de la de vapor. El caudal calculado no es real." elseif q.neg then av[#av + 1] = "Presión negativa en el tubo " .. m.tramos[q.k].nom .. ": " .. U.t("long", q.hp) .. " a " .. U.t("long", q.x) .. " del inicio." end end
  if #av == 1 then av[2] = "Ninguno." end
  p[#p + 1] = { nom = "Avisos", bloques = function() return av end }
  if sel then for i, q in ipairs(p) do if q.nom == sel then sel = i end end end
  W.abrir({ titulo = "Tablas de resultados", pest = p, sel = type(sel) == "number" and sel or 1 })
end

local function serie(p, c) local x, y = {}, {}; for i, q in ipairs(p) do x[i], y[i] = K("long", q.x), K("long", q[c]) end return x, y end
local function dibuja_perfil(g, pf, nudos, igual)
  local x, e = serie(pf, "E"); local _, l = serie(pf, "LP"); local _, z = serie(pf, "z")
  local mk = {}
  for _, n in ipairs(nudos) do mk[#mk + 1] = { K("long", n[1]), K("long", n[3]), n[2], G.NEGRO } end
  g:xy({ s = { { x = x, y = e, c = G.ROJO, nom = "Energía" }, { x = x, y = l, c = G.AZUL, nom = "Piezométrica" }, { x = x, y = z, c = G.NEGRO, nom = "Tubería" } }, marcas = mk, igual = igual, ex = et("Distancia", "long"), ey = et("Cota", "long"), nx = "x", ny = "L.P.", lee = 2 })
end
function Pn.perfil(a, b)
  local m, s = E.mr, E.r
  local l, libre = E.lista("n"), not a
  if libre and #l == 2 then a, b = l[1], l[2] elseif libre then a, b = L.extremos(m, s) end
  local cam = L.camino(m, a, b)
  if cam and libre then                                       -- sin orden pedido, se recorre a favor del flujo
    local f = 0
    for _, c in ipairs(cam) do f = f + c[2] * s.t[c[1]].Q end
    if f < 0 then a, b = b, a; cam = L.camino(m, a, b) end
  end
  if not cam then return aviso("No hay recorrido abierto entre esos nudos") end
  local p = L.perfil(m, s, cam)
  if #p.pts < 2 or p.L <= 0 then return aviso("Ese recorrido no tiene tubos") end
  local N = {}
  for i, n in ipairs(p.nudos) do N[i] = { n[1], m.nudos[n[2]].nom, m.nudos[n[2]].z } end
  local f = {}
  for i, q in ipairs(p.pts) do f[i] = { U.n("long", q.x), m.tramos[q.k].nom, U.n("long", q.z, 5), U.n("long", q.E, 6), U.n("long", q.LP, 6), U.n("long", q.LP - q.z), mal = q.LP < q.z - 1e-6 } end
  W.abrir({ titulo = "Perfil de " .. m.nudos[a].nom .. " a " .. m.nudos[b].nom, pest = {
    pestana("Líneas", function(g) dibuja_perfil(g, p.pts, N) end, "izq/der: leer   arr/ab: zoom   ENTER: cambiar extremos"),
    pestana("A escala", function(g) dibuja_perfil(g, p.pts, N, true) end, "La misma escala en horizontal y vertical   arr/ab: zoom"),
    { nom = "Cascada", pinta = function(gc, x, y, w, h) Pn.cascada(gc, x, y, w, h, p) end, pie = "Energía de un extremo al otro: rojo quita, verde agrega" },
    { nom = "Tabla", bloques = function() return { { cab = { et("x", "long"), "Tubo", et("z", "long"), et("L.E.", "long"), "L.P.", "p/γ" }, filas = f }, p.min and "Presión mínima: p/γ = " .. U.t("long", p.min.LP - p.min.z) .. " en x = " .. U.t("long", p.min.x) .. "." or nil } end },
  }, al_enter = Pn.extremos })
end
function Pn.extremos()
  local it = {}
  for n in ipairs(E.mr.nudos) do it[n] = nn(n) end
  D.menu({ titulo = "Perfil: desde", items = it, elegir = function(a) D.menu({ titulo = "Perfil: hasta", items = it, elegir = function(b) if a == b then return aviso("Elija dos nudos distintos") end; Pn.perfil(a, b) end }) end })
end
function Pn.cascada(gc, x, y, w, h, p)
  local g = G.nuevo(gc, x, y, w, h)
  local s = E.r
  local C = { { "H " .. E.mr.nudos[p.a].nom, s.H[p.a], true } }
  for _, c in ipairs(p.cas) do C[#C + 1] = c end
  C[#C + 1] = { "H " .. E.mr.nudos[p.b].nom, s.H[p.b], true }
  local lo, hi, a = 1 / 0, -1 / 0, 0
  for _, c in ipairs(C) do a = c[3] and c[2] or a + c[2]; lo, hi = min(lo, a), max(hi, a) end
  lo = lo - 0.15 * (hi - lo) - 1e-6; hi = hi + 0.05 * (hi - lo)
  local fh = min(20, floor((h - 4) / #C))
  local x0, an = x + 82, w - 82 - 62
  local function X(v) return floor(x0 + an * (v - lo) / (hi - lo)) end
  a = 0
  for i, c in ipairs(C) do
    local yy = y + 3 + (i - 1) * fh
    if yy + 9 > y + h then break end
    local v0 = c[3] and lo or a
    a = c[3] and c[2] or a + c[2]
    g:letra(fh < 13 and 7 or 9)
    g:txtp(c[1], x + 4, yy, G.NEGRO, "libre")
    g:col(c[3] and G.AZUL or c[2] < 0 and G.ROJO or G.VERDE)
    local q1, q2 = X(min(v0, a)), X(max(v0, a))
    gc:fillRect(q1, yy + 1, max(1, q2 - q1), max(3, fh - 4))
    g:txtp((not c[3] and c[2] > 0 and "+" or "") .. U.t("long", c[2]), max(q2 + 3, x0), yy, G.NEGRO, "libre")
  end
  g:fin()
end
function Pn.moody()
  local pts, f = {}, {}
  for k, t in ipairs(E.mr.tramos) do local r = E.r.t[k]; if t.t == "tubo" and not t.cer and r.Re and r.Re > 1 then pts[#pts + 1] = { r.Re, r.f, t.nom, G.SERIES[#pts % 6 + 1] }; f[#f + 1] = { t.nom, U.num(r.Re), U.num(t.e / t.D, 3), U.num(r.f), F.regimen(r.Re) } end end
  if #pts == 0 then return aviso("Ningún tubo tiene flujo") end
  W.abrir({ titulo = "Diagrama de Moody del sistema", pest = { pestana("Diagrama", function(g) Mo.pinta(g, pts, "Re   (gris: ε/D de 0.05 a 0.00005)") end),
    { nom = "Tabla", bloques = function() return { { cab = { "Tubo", "Re", "ε/D", "f", "Régimen" }, filas = f }, E.m.op.ley > 4 and "Con Hazen-Williams o Manning, f es el equivalente que da la misma pérdida." or nil } end } } })
end
function Pn.minimos()
  local m, s = E.mr, E.r
  local f = {}
  for i, q in ipairs(L.minimos(m, s)) do f[i] = { m.tramos[q.k].nom, U.n("long", q.x), U.n("long", q.z, 5), U.n("long", q.hp), U.n("pres", q.pabs), q.cav and "CAVITA" or q.neg and "succión" or "positiva", mal = q.cav or q.neg } end
  local b = { { t = "Presión mínima en cada tubo" }, { cab = { "Tubo", et("x", "long"), et("z", "long"), "p/γ", et("p abs", "pres"), "" }, filas = f }, "Atmosférica a " .. U.t("long", m.op.alt) .. " de altitud: " .. U.t("pres", F.patm(m.op.alt)) .. ". Vapor a " .. U.num(m.op.T) .. " °C: " .. U.t("pres", s.ag.pv) .. ".", "Se usa la línea piezométrica, que descuenta V²/2g. Si p abs baja de la de vapor, el agua cavita y el caudal real es menor." }
  for k, t in ipairs(m.tramos) do                               -- NPSH disponible en la succión
    if t.t == "bomba" and s.t[k].Q > 0 then local z = m.nudos[t.i].z; b[#b + 1] = "Bomba " .. t.nom .. ": NPSH disponible = " .. U.t("long", (F.patm(m.op.alt) - s.ag.pv) / s.ag.gam + s.H[t.i] - z) .. "." end
  end
  W.abrir({ titulo = "Presión mínima y cavitación", pest = { { nom = "Tubos", bloques = function() return b end } } })
end

-- detalle con un clic sobre los resultados
function Pn.nudo(n)
  local m, s, o = E.mr, E.r, E.mr.nudos[n]
  local f = {}
  for k, t in ipairs(m.tramos) do if not t.cer and (t.i == n or t.j == n) then local q = t.i == n and -s.t[k].Q or s.t[k].Q - (t.qr or 0); f[#f + 1] = { nt(k), q >= 0 and "llega" or "sale", U.n("caudal", abs(q), 5) } end end
  local b = { { t = nn(n) }, "Carga H = " .. U.t("long", s.H[n], 6) .. ", cota z = " .. U.t("long", o.z, 5) .. ".", "Presión p = γ·(H - z) = " .. U.num(s.ag.gam) .. "·" .. U.num(s.H[n] - o.z) .. " = " .. U.t("pres", s.p[n], 5) .. ".", { cab = { "Tramo", "", et("Q", "caudal") }, filas = f } }
  if o.t == "D" then b[#b + 1] = "Sale por la descarga: " .. U.t("caudal", s.des[n], 5) .. (o.d > 0 and ", V en la boquilla = " .. U.t("vel", 4 * s.des[n] / (math.pi * o.d ^ 2)) or "") .. "."
  elseif o.t ~= "N" then b[#b + 1] = "Balance del tanque: " .. (s.Qn[n] >= 0 and "recibe " or "entrega ") .. U.t("caudal", abs(s.Qn[n]), 5) .. "." elseif o.q ~= 0 then b[#b + 1] = "Consumo: " .. U.t("caudal", o.q, 5) .. "." end
  W.abrir({ titulo = nn(n), pest = { { nom = "Resultado", bloques = function() return b end } } })
end
function Pn.tramo(k)
  local m, s, t, r = E.mr, E.r, E.mr.tramos[k], E.r.t[k]
  if t.cer then return aviso(nt(k) .. " está cerrado") end
  local b, p = { { t = nt(k) .. "  (" .. ext(t) .. ")" } }, {}
  local function e(...) b[#b + 1] = table.concat({ ... }) end
  e("Q = ", U.t("caudal", r.Q, 5), r.Q < 0 and ", del segundo nudo al primero." or ".")
  if t.t == "tubo" then
    e("V = 4Q/(πD²) = ", U.t("vel", r.V, 5), "; V²/2g = ", U.t("long", r.V ^ 2 / 19.62), ".")
    e("Re = V·D/ν = ", U.num(r.Re), " (", F.regimen(r.Re), "); ", m.op.ley <= 4 and "f = " or "f equivalente = ", U.num(r.f), ".")
    e("Fricción hf = ", U.t("long", r.hf, 5), "; por ", U.et("long"), " de tubo, S = ", U.num(r.S), ".")
    e("Locales hL = ΣK·V²/2g = ", U.num(t.K), "·", U.num(r.V ^ 2 / 19.62), " m = ", U.t("long", r.hm, 5), ".")
    e("Energía: Hi - Hj = ", U.n("long", s.H[t.i], 6), " - ", U.n("long", s.H[t.j], 6), " = ", U.t("long", r.h, 5), ".")
    local pt = L.tubo(m, s, k)
    p[2] = pestana("Líneas", function(g) dibuja_perfil(g, pt, { { 0, m.nudos[t.i].nom, m.nudos[t.i].z }, { t.L, m.nudos[t.j].nom, m.nudos[t.j].z } }) end)
  elseif t.t == "bomba" then
    e("Altura que da: H = ", U.t("long", r.Hb, 5), "."); e("Potencia útil γ·Q·H = ", U.t("pot", r.Ph), "; al eje, entre η = ", U.num(100 * r.eta, 3), "%: ", U.t("pot", r.P), ".")
    if t.mod == 1 then
      local x, y, ys, h = {}, {}, {}, 0
      local Qm = max(1.4 * abs(r.Q), 1e-4)
      for _, q in ipairs(t.pt) do Qm = max(Qm, q[1] * t.np * t.w) end
      for i = 0, 40 do h = R.bomba(t, Qm * i / 40, s.ag.gam); if h < 0 then break end; x[#x + 1] = K("caudal", Qm * i / 40); y[#y + 1] = K("long", h) end
      p[2] = pestana("Curva", function(g) g:xy({ s = { { x = x, y = y } }, y0 = 0, marcas = { { K("caudal", r.Q), K("long", r.Hb), "operación" } }, ex = et("Q", "caudal"), ey = et("H", "long"), nx = "Q", ny = "H" }) end)
    end
  elseif t.t == "turbina" then e("Carga que toma: ", U.t("long", r.h, 5), "."); e("Potencia al eje η·γ·Q·H = ", U.t("pot", r.P), ".")
  else e(X.VAL[t.tv], ". Está: ", r.est, "."); e("Pérdida: ", U.t("long", r.h, 5), "; V = ", U.t("vel", r.V), ".") end
  p[1] = { nom = "Resultado", bloques = function() return b end }
  W.abrir({ titulo = nt(k), pest = p })
end
return Pn
