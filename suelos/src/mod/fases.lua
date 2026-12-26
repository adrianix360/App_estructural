-- mod/fases.lua - Propiedades fisicas: humedad, picnometro, fases, parafina, agua y compacidad relativa.
local U = require("core.unid")
local N = U.N
local LAB = { "lab", "kn", "kg", "t", "ing" }
local L = {}

L[1] = { id = "FA1", nom = "Contenido de humedad", sub = "planilla de latas, promedio y dispersión", sis = { "lab", "kg", "ing" },
  tablas = { { id = "l", tit = "Latas", fila = "Lata", que = "lata", cols = { { id = "t", etq = "Tara", dim = "masa" },
    { id = "h", etq = "Tara+húm.", dim = "masa" }, { id = "s", etq = "Tara+seco", dim = "masa" } } } },
  ejemplos = { { nom = "Tres latas de una arena", t = { l = { { 21.4, 98.6, 85.3 }, { 20.9, 104.2, 89.6 }, { 22.1, 91.7, 79.9 } } } } },
  calc = function(_, R, u, t)
    local s, mi, ma, n = 0, 1 / 0, -1 / 0, #t.l
    R:seccion("Por lata")
    R:paso("Humedad de cada lata")
    R:teo("La humedad compara la masa de agua con la masa de sólidos, no con la masa total.")
    R:form("w = Mw/Ms = (Mhúmeda − Mseca)/(Mseca − Mtara)·100")
    for _, f in ipairs(t.l) do
      local mw, ms = f.h - f.s, f.s - f.t
      if ms <= 0 or mw < 0 then return R:error("Lata " .. f.i .. ": revise las masas (tara < seco ≤ húmedo)") end
      local w = mw / ms * 100
      s, mi, ma = s + w, math.min(mi, w), math.max(ma, w)
      R:dato("Lata " .. f.i, w, "%", "Mw = " .. N(mw) .. " · Ms = " .. N(ms) .. " " .. u.masa)
      R:sus("Lata " .. f.i .. ": w = (" .. N(f.h) .. " − " .. N(f.s) .. ")/(" .. N(f.s) .. " − " .. N(f.t) .. ")·100 = " .. N(w) .. " %")
    end
    R:seccion("Contenido de humedad")
    R:dato("w", s / n, "%", "promedio de " .. n .. " lata(s)")
    if n > 1 then
      R:dato("Rango", ma - mi, "%", "mayor menos menor")
      R:paso("Promedio"); R:form("w = Σw/n"); R:sus("w = " .. N(s) .. "/" .. n .. " = " .. N(s / n) .. " %")
    end
    R.v.w = s / n
    R.titular = "w = " .. N(s / n, 4) .. " %"
  end }

-- densidad del agua (g/cm3) entre 15 y 30 °C, ecuacion de ASTM D854
local function rho_agua(T) return 1.00034038 - 7.77e-6 * T - 4.95e-6 * T * T end
L[2] = { id = "FA2", nom = "Gravedad específica (Gs)", sub = "picnómetro, corregida a 20 °C", sis = { "lab" },
  campos = { { id = "ms", sim = "Ms", etq = "Masa de suelo seco", dim = "masa", pos = true },
    { id = "m1", sim = "Mfw", etq = "Frasco + agua", dim = "masa", pos = true },
    { id = "m2", sim = "Mfws", etq = "Frasco + agua + suelo", dim = "masa", pos = true },
    { id = "T", sim = "T", etq = "Temperatura del ensayo", dim = "temp", def = 20, min = 15, max = 30 } },
  ejemplos = { { nom = "Arena, ensayo a 23 °C", c = { ms = 60, m1 = 674.2, m2 = 711.7, T = 23 } } },
  calc = function(c, R, u)
    local vs = c.ms + c.m1 - c.m2
    if vs <= 0 then return R:error("Las masas no son posibles: Ms + Mfw debe ser mayor que Mfws") end
    local G = c.ms / vs
    local K = rho_agua(c.T) / rho_agua(20)
    R:seccion("Gravedad específica")
    R:dato("Gs (T)", G, "", "a " .. N(c.T) .. " °C"); R:dato("K", K, "", "corrección ρw(T)/ρw(20 °C)", 6)
    R:dato("Gs", G * K, "", "a 20 °C"); R.v.Gs = G * K
    R:revisar(G > 2.5 and G < 2.9, "Gs entre 2.5 y 2.9 (rango usual en suelos minerales)")
    R:paso("Gs a la temperatura del ensayo")
    R:teo("Ms + Mfw − Mfws es la masa de agua que desalojan los sólidos.")
    R:form("Gs(T) = Ms/(Ms + Mfw − Mfws)")
    R:sus("Gs(T) = " .. N(c.ms) .. "/(" .. N(c.ms) .. " + " .. N(c.m1) .. " − " .. N(c.m2) .. ") = " .. N(G))
    R:paso("Corrección a 20 °C")
    R:form("K = ρw(T)/ρw(20 °C)     Gs = K·Gs(T)")
    R:sus("K = " .. N(rho_agua(c.T), 6) .. "/" .. N(rho_agua(20), 6) .. " = " .. N(K, 6))
    R:sus("Gs = " .. N(K, 6) .. "·" .. N(G) .. " = " .. N(G * K))
    R.titular = "Gs = " .. N(G * K, 4)
  end }

-- ------------------------------------------------------------ relaciones de fases
-- Variables: Gs, e, n, w, S, na (fracciones), r, rd, rs, rb (densidades), Mt Ms Mw Vt Vs Vw Va Vv; A = densidad del agua.
-- Regla: { resultado, { datos }, funcion, texto }. En el texto cada {x} se cambia por su simbolo o su valor.
local REG = {
  { "e", { "n" }, function(v) return v.n / (1 - v.n) end, "{n}/(1 − {n})" },
  { "n", { "e" }, function(v) return v.e / (1 + v.e) end, "{e}/(1 + {e})" },
  { "Ms", { "Mt", "Mw" }, function(v) return v.Mt - v.Mw end, "{Mt} − {Mw}" },
  { "Mw", { "Mt", "Ms" }, function(v) return v.Mt - v.Ms end, "{Mt} − {Ms}" },
  { "Mt", { "Ms", "Mw" }, function(v) return v.Ms + v.Mw end, "{Ms} + {Mw}" },
  { "w", { "Mw", "Ms" }, function(v) return v.Mw / v.Ms end, "{Mw}/{Ms}" },
  { "Mw", { "w", "Ms" }, function(v) return v.w * v.Ms end, "{w}·{Ms}" },
  { "Ms", { "Mt", "w" }, function(v) return v.Mt / (1 + v.w) end, "{Mt}/(1 + {w})" },
  { "Ms", { "Mw", "w" }, function(v) return v.Mw / v.w end, "{Mw}/{w}" },
  { "r", { "Mt", "Vt" }, function(v) return v.Mt / v.Vt end, "{Mt}/{Vt}" },
  { "rd", { "Ms", "Vt" }, function(v) return v.Ms / v.Vt end, "{Ms}/{Vt}" },
  { "Vw", { "Mw" }, function(v) return v.Mw / v.A end, "{Mw}/{A}" },
  { "Mw", { "Vw" }, function(v) return v.Vw * v.A end, "{Vw}·{A}" },
  { "Vs", { "Ms", "Gs" }, function(v) return v.Ms / (v.Gs * v.A) end, "{Ms}/({Gs}·{A})" },
  { "Gs", { "Ms", "Vs" }, function(v) return v.Ms / (v.Vs * v.A) end, "{Ms}/({Vs}·{A})" },
  { "Ms", { "Vs", "Gs" }, function(v) return v.Vs * v.Gs * v.A end, "{Vs}·{Gs}·{A}" },
  { "Vv", { "Vt", "Vs" }, function(v) return v.Vt - v.Vs end, "{Vt} − {Vs}" },
  { "Vs", { "Vt", "Vv" }, function(v) return v.Vt - v.Vv end, "{Vt} − {Vv}" },
  { "Vt", { "Vs", "Vv" }, function(v) return v.Vs + v.Vv end, "{Vs} + {Vv}" },
  { "e", { "Vv", "Vs" }, function(v) return v.Vv / v.Vs end, "{Vv}/{Vs}" },
  { "S", { "Vw", "Vv" }, function(v) return v.Vw / v.Vv end, "{Vw}/{Vv}" },
  { "Va", { "Vv", "Vw" }, function(v) return v.Vv - v.Vw end, "{Vv} − {Vw}" },
  { "Vv", { "Va", "Vw" }, function(v) return v.Va + v.Vw end, "{Va} + {Vw}" },
  { "Vw", { "Vv", "Va" }, function(v) return v.Vv - v.Va end, "{Vv} − {Va}" },
  { "Vw", { "S", "Vv" }, function(v) return v.S * v.Vv end, "{S}·{Vv}" },
  { "Vv", { "Vw", "S" }, function(v) return v.Vw / v.S end, "{Vw}/{S}" },
  { "e", { "w", "Gs", "S" }, function(v) return v.w * v.Gs / v.S end, "{w}·{Gs}/{S}" },
  { "S", { "w", "Gs", "e" }, function(v) return v.w * v.Gs / v.e end, "{w}·{Gs}/{e}" },
  { "w", { "S", "e", "Gs" }, function(v) return v.S * v.e / v.Gs end, "{S}·{e}/{Gs}" },
  { "Gs", { "S", "e", "w" }, function(v) return v.S * v.e / v.w end, "{S}·{e}/{w}" },
  { "rd", { "r", "w" }, function(v) return v.r / (1 + v.w) end, "{r}/(1 + {w})" },
  { "e", { "Gs", "rd" }, function(v) return v.Gs * v.A / v.rd - 1 end, "{Gs}·{A}/{rd} − 1" },
  { "rd", { "Gs", "e" }, function(v) return v.Gs * v.A / (1 + v.e) end, "{Gs}·{A}/(1 + {e})" },
  { "Gs", { "rd", "e" }, function(v) return v.rd * (1 + v.e) / v.A end, "{rd}·(1 + {e})/{A}" },
  { "r", { "rd", "w" }, function(v) return v.rd * (1 + v.w) end, "{rd}·(1 + {w})" },
  { "w", { "r", "rd" }, function(v) return v.r / v.rd - 1 end, "{r}/{rd} − 1" },
  { "rs", { "rb" }, function(v) return v.rb + v.A end, "{rb} + {A}" },
  { "rb", { "rs" }, function(v) return v.rs - v.A end, "{rs} − {A}" },
  { "rs", { "rd", "n" }, function(v) return v.rd + v.n * v.A end, "{rd} + {n}·{A}" },
  { "rd", { "rs", "n" }, function(v) return v.rs - v.n * v.A end, "{rs} − {n}·{A}" },
  { "n", { "rs", "rd" }, function(v) return (v.rs - v.rd) / v.A end, "({rs} − {rd})/{A}" },
  { "e", { "Gs", "rs" }, function(v) return (v.Gs * v.A - v.rs) / (v.rs - v.A) end, "({Gs}·{A} − {rs})/({rs} − {A})" },
  { "e", { "Gs", "r", "S" }, function(v) return (v.Gs * v.A - v.r) / (v.r - v.S * v.A) end, "({Gs}·{A} − {r})/({r} − {S}·{A})" },
  { "n", { "w", "rd", "S" }, function(v) return v.w * v.rd / (v.S * v.A) end, "{w}·{rd}/({S}·{A})" },
  { "S", { "w", "rd", "n" }, function(v) return v.w * v.rd / (v.n * v.A) end, "{w}·{rd}/({n}·{A})" },
  { "w", { "S", "n", "rd" }, function(v) return v.S * v.n * v.A / v.rd end, "{S}·{n}·{A}/{rd}" },
  { "rd", { "r", "S", "n" }, function(v) return v.r - v.S * v.n * v.A end, "{r} − {S}·{n}·{A}" },
  { "rd", { "w", "S", "n" }, function(v) return v.S * v.n * v.A / v.w end, "{S}·{n}·{A}/{w}" },
  { "n", { "rs", "r", "S" }, function(v) return (v.rs - v.r) / ((1 - v.S) * v.A) end, "({rs} − {r})/((1 − {S})·{A})" },
  { "rd", { "rs", "w", "S" }, function(v) return v.rs / (1 + v.w / v.S) end, "{rs}/(1 + {w}/{S})" },
  { "na", { "n", "S" }, function(v) return v.n * (1 - v.S) end, "{n}·(1 − {S})" },
  { "n", { "na", "S" }, function(v) return v.na / (1 - v.S) end, "{na}/(1 − {S})" },
  { "S", { "na", "n" }, function(v) return 1 - v.na / v.n end, "1 − {na}/{n}" },
  { "e", { "Gs", "w", "na" }, function(v) return (v.na + v.w * v.Gs) / (1 - v.na) end, "({na} + {w}·{Gs})/(1 − {na})" },
  { "n", { "na", "w", "rd" }, function(v) return v.na + v.w * v.rd / v.A end, "{na} + {w}·{rd}/{A}" },
  { "rd", { "rs", "na", "w" }, function(v) return (v.rs - v.na * v.A) / (1 + v.w) end, "({rs} − {na}·{A})/(1 + {w})" },
  { "e", { "Gs", "r", "na" }, function(v) return (v.Gs * v.A - v.na * v.A - v.r) / (v.r - v.A + v.na * v.A) end,
    "({Gs}·{A} − {na}·{A} − {r})/({r} − {A} + {na}·{A})" },
  { "Vt", { "Ms", "rd" }, function(v) return v.Ms / v.rd end, "{Ms}/{rd}" },
  { "Ms", { "rd", "Vt" }, function(v) return v.rd * v.Vt end, "{rd}·{Vt}" },
  { "Vt", { "Mt", "r" }, function(v) return v.Mt / v.r end, "{Mt}/{r}" },
  { "Mt", { "r", "Vt" }, function(v) return v.r * v.Vt end, "{r}·{Vt}" },
  { "Vs", { "Vt", "e" }, function(v) return v.Vt / (1 + v.e) end, "{Vt}/(1 + {e})" },
  { "Vv", { "e", "Vs" }, function(v) return v.e * v.Vs end, "{e}·{Vs}" },
  { "Vs", { "Vv", "e" }, function(v) return v.Vv / v.e end, "{Vv}/{e}" },
}
L.REG = REG
local PCT = { n = true, w = true, S = true, na = true }
local DENS = { r = true, rd = true, rs = true, rb = true }
local ORDEN = { "e", "n", "w", "S", "Gs", "r", "rd", "rs", "rb", "na", "Mt", "Ms", "Mw", "Vt", "Vs", "Vv", "Vw", "Va" }
local DESC = { e = "relación de vacíos", n = "porosidad", w = "contenido de humedad", S = "grado de saturación", Gs = "gravedad específica",
  r = "húmeda", rd = "seca", rs = "saturada", rb = "sumergida", na = "contenido de aire Va/Vt", Mt = "total", Ms = "de sólidos", Mw = "de agua",
  Vt = "volumen total", Vs = "volumen de sólidos", Vv = "volumen de vacíos", Vw = "volumen de agua", Va = "volumen de aire" }
local function sim(k, u)
  if k == "r" then return u.r elseif k == "rd" then return u.r .. "d" elseif k == "rs" then return u.r .. "sat" elseif k == "rb" then return u.r .. "'"
  elseif k == "A" then return u.r .. "w" elseif k == "S" then return "Sr" elseif k:sub(1, 1) == "M" then return u.m .. k:sub(2) end
  return k
end
local CAMPOS = { { "Gs", "Gravedad específica Gs" }, { "e", "Relación de vacíos e" }, { "n", "Porosidad n", "pct" }, { "w", "Humedad w", "pct" },
  { "S", "Saturación Sr", "pct" }, { "na", "Contenido de aire na", "pct" }, { "r", "Densidad o p. u. húmedo", "dens" }, { "rd", "Densidad o p. u. seco", "dens" },
  { "rs", "Densidad o p. u. saturado", "dens" }, { "rb", "Densidad o p. u. sumergido", "dens" }, { "Mt", "Masa (peso) total", "masa" }, { "Ms", "Masa (peso) de sólidos", "masa" },
  { "Mw", "Masa (peso) de agua", "masa" }, { "Vt", "Volumen total", "vol" }, { "Vs", "Volumen de sólidos", "vol" }, { "Vv", "Volumen de vacíos", "vol" },
  { "Vw", "Volumen de agua", "vol" }, { "Va", "Volumen de aire", "vol" } }

-- aplica reglas hasta que no salga nada nuevo; con solo = true trabaja con conjuntos (para sugerir datos)
local function cerrar(v, solo, paso)
  local cambio = true
  while cambio do
    cambio = false
    for _, r in ipairs(REG) do
      if v[r[1]] == nil then
        local ok = true
        for _, k in ipairs(r[2]) do if v[k] == nil then ok = false break end end
        if ok then
          local x = solo and 1 or r[3](v)
          if solo or x == x and math.abs(x) < 1e15 then
            v[r[1]] = x; cambio = true
            if paso then paso(r, x) end
            if not solo then break end       -- vuelve al principio: primero las reglas mas simples
          end
        end
      end
    end
  end
end
local FIN = { "e", "n", "w", "S", "Gs", "r", "rd", "rs" }

local FASES = { id = "FA4", nom = "Relaciones de fases", sub = "con lo que tenga calcula todo lo demás", sis = LAB, parcial = true, campos = {},
  ayuda = "Llene solo lo que da el enunciado. Un peso unitario en kN/m³ puede escribirse como 18.5/9.81 si trabaja en g/cm³." }
for i, f in ipairs(CAMPOS) do FASES.campos[i] = { id = f[1], etq = f[2], dim = f[3], opc = true } end
FASES.ejemplos = {
  { nom = "Masa, volumen, w y Gs", c = { Mt = 1870, Vt = 1000, w = 12, Gs = 2.68 } },
  { nom = "Suelo saturado: w y Gs", c = { w = 32, Gs = 2.7, S = 100 } },
  { nom = "Pesos unitarios en kN/m³", u = "kn", c = { r = 18.6, w = 14.5, Gs = 2.66 } },
}
function FASES.calc(c, R, u)
  local v, dado, n = { A = u.gw }, {}, 0
  for _, f in ipairs(CAMPOS) do
    local x = c[f[1]]
    if x then
      if x < 0 then return R:error(f[2] .. " no puede ser negativo") end
      v[f[1]] = PCT[f[1]] and x / 100 or x; dado[f[1]] = true; n = n + 1
    end
  end
  if n == 0 then return R:falta("al menos un dato del suelo") end
  -- un suelo saturado o seco dice dos cosas: S y el aire o el agua
  if v.S == 0 and v.w == nil then v.w = 0 end
  if v.w == 0 and v.S == nil then v.S = 0 end
  local function U_(k) return PCT[k] and "%" or DENS[k] and u.dens or k:sub(1, 1) == "M" and u.masa or k:sub(1, 1) == "V" and u.vol or "" end
  local function val(k, x) return PCT[k] and x * 100 or x end
  R:paso("Datos"); R:teo("Los porcentajes entran como fracción: " .. sim("w", u) .. " = 12 % se escribe 0.12. " .. sim("A", u) .. " = " .. N(u.gw) .. " " .. u.dens .. ".")
  local s = {}
  for _, k in ipairs(ORDEN) do if dado[k] then s[#s + 1] = sim(k, u) .. " = " .. N(val(k, v[k])) .. (U_(k) ~= "" and " " .. U_(k) or "") end end
  R:sus(table.concat(s, "   "))
  R:paso("Cálculo de lo que falta")
  local function paso(r, x)
    local a = r[4]:gsub("{(%w+)}", function(k) return sim(k, u) end)
    local b = r[4]:gsub("{(%w+)}", function(k) return N(v[k]) end)
    R:form(sim(r[1], u) .. " = " .. a)
    R:sus("= " .. b .. " = " .. N(x) .. (PCT[r[1]] and "  (" .. N(x * 100) .. " %)" or U_(r[1]) ~= "" and " " .. U_(r[1]) or ""))
  end
  cerrar(v, false, paso)
  -- sin cantidades: la muestra se dibuja con volumen total 1
  local base
  if v.e and v.w and v.Gs and v.Vt == nil then base = true; v.Vt = 1; cerrar(v, false) end

  -- contradicciones
  local function choca(a, b, txt) if a and b and math.abs(a - b) > 0.006 * math.max(math.abs(a), math.abs(b), 0.02) then
    R:error("Los datos se contradicen: " .. txt .. " (" .. N(a, 4) .. " contra " .. N(b, 4) .. ")") end end
  local g = function(a) return sim(a, u) end
  if v.Gs and v.e and v.w and v.S then choca(v.S * v.e, v.w * v.Gs, "Sr·e = w·Gs") end
  if v.rd and v.w and v.r then choca(v.r, v.rd * (1 + v.w), g("r") .. " = " .. g("rd") .. "(1 + w)") end
  if v.Gs and v.e and v.rd then choca(v.rd, v.Gs * v.A / (1 + v.e), g("rd") .. " = Gs·" .. g("A") .. "/(1 + e)") end
  if v.rd and v.n and v.rs then choca(v.rs, v.rd + v.n * v.A, g("rs") .. " = " .. g("rd") .. " + n·" .. g("A")) end
  if v.rs and v.rb then choca(v.rs, v.rb + v.A, g("rs") .. " = " .. g("rb") .. " + " .. g("A")) end
  if v.e and v.n then choca(v.n, v.e / (1 + v.e), "n = e/(1 + e)") end
  if v.n and v.S and v.na then choca(v.na, v.n * (1 - v.S), "na = n(1 − Sr)") end
  if v.Mt and v.Ms and v.Mw then choca(v.Mt, v.Ms + v.Mw, g("Mt") .. " = " .. g("Ms") .. " + " .. g("Mw")) end
  if v.Ms and v.Mw and v.w then choca(v.Mw, v.w * v.Ms, g("Mw") .. " = w·" .. g("Ms")) end
  if v.Vt and v.Vs and v.Vv then choca(v.Vt, v.Vs + v.Vv, "Vt = Vs + Vv") end
  if v.Vv and v.Vw and v.Va then choca(v.Vv, v.Vw + v.Va, "Vv = Vw + Va") end
  if v.Mt and v.Vt and v.r then choca(v.r, v.Mt / v.Vt, g("r") .. " = " .. g("Mt") .. "/Vt") end
  if v.Ms and v.Vs and v.Gs then choca(v.Gs, v.Ms / v.Vs / v.A, "Gs = " .. g("Ms") .. "/(Vs·" .. g("A") .. ")") end
  if v.Mw and v.Vw then choca(v.Vw, v.Mw / v.A, "Vw = " .. g("Mw") .. "/" .. g("A")) end
  if v.S and v.S > 1.005 then R:error("Sr = " .. N(v.S * 100, 4) .. " %: más de 100 % no es posible, revise los datos") end
  if v.e and v.e <= 0 then R:error("e = " .. N(v.e, 4) .. ": los datos dan un suelo sin vacíos") end
  if v.n and (v.n >= 1 or v.n < 0) then R:error("n = " .. N(v.n * 100, 4) .. " %: debe estar entre 0 y 100 %") end
  for _, k in ipairs(ORDEN) do if v[k] and v[k] < -1e-3 * math.max(v.Vt or 1, 1) and not R.mal then R:error(sim(k, u) .. " sale negativo: revise los datos") end end

  -- lo que no se pudo cerrar y que dato lo cierra
  local no = {}
  for _, k in ipairs(FIN) do if v[k] == nil then no[#no + 1] = sim(k, u) end end
  if #no > 0 and not R.mal then
    R:falta("para calcular " .. table.concat(no, ", "))
    local sug = {}
    for _, f in ipairs(CAMPOS) do
      if v[f[1]] == nil then
        local q = { A = 1 }
        for k in pairs(v) do q[k] = 1 end
        q[f[1]] = 1; cerrar(q, true)
        local ok = true
        for _, k in ipairs(FIN) do if not q[k] then ok = false end end
        if ok then sug[#sug + 1] = sim(f[1], u) end
      end
    end
    R.sugerir = #sug > 0 and "Basta con uno de estos datos: " .. table.concat(sug, ", ") or "Hacen falta por lo menos dos datos más."
  end

  R:seccion("Estado del suelo")
  for _, k in ipairs({ "e", "n", "w", "S", "Gs", "na" }) do if v[k] then R:dato(sim(k, u), val(k, v[k]), U_(k), DESC[k] .. (dado[k] and " (dato)" or "")) end end
  R:seccion(u.r == "ρ" and "Densidades" or "Pesos unitarios")
  local dn = u.r == "ρ" and "densidad " or "peso unitario "
  for _, k in ipairs({ "r", "rd", "rs", "rb" }) do if v[k] then
    R:dato(sim(k, u), v[k], u.dens, dn .. (u.r == "ρ" and DESC[k] or DESC[k]:gsub("a$", "o")) .. (dado[k] and " (dato)" or "")) end end
  if u.id == "lab" or u.id == "kg" then
    for _, k in ipairs({ "r", "rd", "rs", "rb" }) do if v[k] then
      R:dato("γ" .. sim(k, u):sub(#u.r + 1), u.a(v[k], "dens", "kn"), "kN/m³", "peso unitario " .. DESC[k]:gsub("a$", "o")) end end
  end
  if v.Vt then
    R:seccion(base and "Por cada unidad de volumen (Vt = 1)" or "Masas y volúmenes")
    local mn = u.m == "M" and "masa " or "peso "
    for _, k in ipairs({ "Mt", "Ms", "Mw", "Vt", "Vs", "Vv", "Vw", "Va" }) do if v[k] then
      R:dato(sim(k, u), v[k], U_(k), (k:sub(1, 1) == "M" and mn or "") .. DESC[k] .. (dado[k] and " (dato)" or "")) end end
  end
  if v.S and not R.mal then R:revisar(v.S <= 1.0005, "Sr ≤ 100 %") end
  if v.Gs and not R.mal then R:revisar(v.Gs >= 2.5 and v.Gs <= 2.9, "Gs entre 2.5 y 2.9 (rango usual en suelos minerales)") end
  R.v = v
  if v.Vt and v.Vs and v.Vw and v.Va and not R.mal then
    R.graf[1] = { nom = "Diagrama de fases", fases = { va = math.max(0, v.Va), vw = v.Vw, vs = v.Vs, mw = v.Mw, ms = v.Ms, um = u.m == "M" and "masas" or "pesos",
      masa = u.masa, vol = u.vol, lado = { { "Gs", N(v.Gs, 4) }, { "e", N(v.e, 4) }, { "n", N(v.n * 100, 4) .. " %" }, { "w", N(v.w * 100, 4) .. " %" },
        { "Sr", N(v.S * 100, 4) .. " %" }, { sim("r", u), N(v.r, 4) }, { sim("rd", u), N(v.rd, 4) } }, base = base } }
  end
  R.titular = v.e and v.S and "e = " .. N(v.e, 4) .. "   Sr = " .. N(v.S * 100, 4) .. " %"
end
L[3] = FASES

L[4] = { id = "FA3", nom = "Peso volumétrico con parafina", sub = "terrón recubierto, pesado en agua", sis = { "lab" },
  campos = { { id = "op", etq = "Volumen por", tipo = "opcion", ops = { "Peso sumergido", "Agua desalojada" } },
    { id = "m", sim = "M", etq = "Masa del suelo", dim = "masa", pos = true }, { id = "mp", sim = "Mp", etq = "Masa suelo + parafina", dim = "masa", pos = true },
    { id = "ms", sim = "Msum", etq = "Masa sumergida", dim = "masa", pos = true, si = function(c) return c.op == 1 end },
    { id = "v", sim = "V1", etq = "Volumen desalojado", dim = "vol", pos = true, si = function(c) return c.op == 2 end },
    { id = "rp", sim = "ρp", etq = "Densidad de la parafina", dim = "dens", def = 0.9, pos = true },
    { id = "w", sim = "w", etq = "Humedad (opcional)", dim = "pct", opc = true, min = 0 }, { id = "Gs", etq = "Gs (opcional)", opc = true, pos = true } },
  ejemplos = { { nom = "Terrón de arcilla", c = { op = 1, m = 412.6, mp = 440.2, ms = 187.4, rp = 0.9, w = 24.5, Gs = 2.71 } } },
  calc = function(c, R, u)
    local v1 = c.op == 1 and (c.mp - c.ms) / u.gw or c.v
    local vp = (c.mp - c.m) / c.rp
    local V = v1 - vp
    if c.mp < c.m then return R:error("La masa con parafina debe ser mayor que la del suelo solo") end
    if V <= 0 then return R:error("El volumen del suelo sale negativo: revise las masas") end
    local r = c.m / V
    R:seccion("Volúmenes"); R:dato("V1", v1, u.vol, "suelo + parafina"); R:dato("Vp", vp, u.vol, "parafina"); R:dato("V", V, u.vol, "suelo")
    R:seccion("Peso volumétrico"); R:dato("ρ", r, u.dens, "densidad húmeda"); R:dato("γ", u.a(r, "dens", "kn"), "kN/m³", "peso unitario húmedo")
    R:paso("Volumen de suelo + parafina")
    if c.op == 1 then R:teo("El empuje del agua es igual al peso del agua desalojada."); R:form("V1 = (Mp − Msum)/ρw")
      R:sus("V1 = (" .. N(c.mp) .. " − " .. N(c.ms) .. ")/" .. N(u.gw) .. " = " .. N(v1) .. " " .. u.vol)
    else R:sus("V1 = " .. N(v1) .. " " .. u.vol .. " (medido)") end
    R:paso("Volumen de parafina"); R:form("Vp = (Mp − M)/ρp"); R:sus("Vp = (" .. N(c.mp) .. " − " .. N(c.m) .. ")/" .. N(c.rp) .. " = " .. N(vp) .. " " .. u.vol)
    R:paso("Densidad del suelo"); R:form("ρ = M/(V1 − Vp)"); R:sus("ρ = " .. N(c.m) .. "/(" .. N(v1) .. " − " .. N(vp) .. ") = " .. N(r) .. " " .. u.dens)
    if c.w then
      local rd = r / (1 + c.w / 100)
      R:dato("ρd", rd, u.dens, "densidad seca"); R:dato("γd", u.a(rd, "dens", "kn"), "kN/m³", "peso unitario seco")
      R:paso("Densidad seca"); R:form("ρd = ρ/(1 + w)"); R:sus("ρd = " .. N(r) .. "/(1 + " .. N(c.w / 100) .. ") = " .. N(rd) .. " " .. u.dens)
      if c.Gs then
        local e = c.Gs * u.gw / rd - 1
        local S = e > 0 and c.w * c.Gs / e or 0
        R:dato("e", e, "", "relación de vacíos"); R:dato("Sr", S, "%", "grado de saturación")
        R:form("e = Gs·ρw/ρd − 1     Sr = w·Gs/e")
        R:sus("e = " .. N(c.Gs) .. "·" .. N(u.gw) .. "/" .. N(rd) .. " − 1 = " .. N(e) .. "     Sr = " .. N(c.w / 100) .. "·" .. N(c.Gs) .. "/" .. N(e) .. " = " .. N(S) .. " %")
        R:revisar(e > 0 and S <= 100.5, "Sr ≤ 100 %")
      end
    end
    R.titular = "γ = " .. N(u.a(r, "dens", "kn"), 4) .. " kN/m³"
  end }

L[5] = { id = "FA5", nom = "Agua a añadir o retirar", sub = "para llegar a una humedad, sin cambiar sólidos", sis = LAB,
  campos = { { id = "op", etq = "Cantidad de suelo", tipo = "opcion", ops = { "Densidad y volumen", "Masa (peso) húmeda", "Masa (peso) seca" } },
    { id = "r", etq = "Densidad o p. u. húmedo", dim = "dens", pos = true, si = function(c) return c.op == 1 end },
    { id = "V", etq = "Volumen", dim = "vol", pos = true, si = function(c) return c.op == 1 end },
    { id = "M", etq = "Masa (peso) húmeda", dim = "masa", pos = true, si = function(c) return c.op == 2 end },
    { id = "Ms", etq = "Masa (peso) seca", dim = "masa", pos = true, si = function(c) return c.op == 3 end },
    { id = "w1", etq = "Humedad inicial", dim = "pct", min = 0 }, { id = "w2", etq = "Humedad final", dim = "pct", min = 0 } },
  ejemplos = { { nom = "Un m³ de material de relleno", u = "kg", c = { op = 1, r = 1820, V = 1, w1 = 6.5, w2 = 11 } } },
  calc = function(c, R, u)
    local w1, w2, m = c.w1 / 100, c.w2 / 100, u.m
    local M = c.op == 1 and c.r * c.V or c.M
    local Ms = c.op == 3 and c.Ms or M / (1 + w1)
    local d = Ms * (w2 - w1)
    R:paso("Sólidos (no cambian)")
    if c.op == 1 then R:form(m .. "s = " .. u.r .. "·V/(1 + w1)"); R:sus(m .. "s = " .. N(c.r) .. "·" .. N(c.V) .. "/(1 + " .. N(w1) .. ") = " .. N(Ms) .. " " .. u.masa)
    elseif c.op == 2 then R:form(m .. "s = " .. m .. "/(1 + w1)"); R:sus(m .. "s = " .. N(M) .. "/(1 + " .. N(w1) .. ") = " .. N(Ms) .. " " .. u.masa)
    else R:sus(m .. "s = " .. N(Ms) .. " " .. u.masa .. " (dato)") end
    R:paso("Agua"); R:form("Δ" .. m .. "w = " .. m .. "s·(w2 − w1)")
    R:sus("Δ" .. m .. "w = " .. N(Ms) .. "·(" .. N(w2) .. " − " .. N(w1) .. ") = " .. N(d) .. " " .. u.masa)
    R:seccion("Resultado"); R:dato(m .. "s", Ms, u.masa, "sólidos")
    R:dato(d >= 0 and "Añadir" or "Retirar", math.abs(d), u.masa, d >= 0 and "agua que se agrega" or "agua que debe perder (secar)")
    R:dato("Volumen", U.conv(math.abs(d) / u.gw, "vol", u.id, "kg") * 1000, "L", "de agua")
    R:dato(m .. " final", Ms * (1 + w2), u.masa, "suelo con la humedad final")
    R.titular = (d >= 0 and "Añadir " or "Secar: retirar ") .. N(math.abs(d), 4) .. " " .. u.masa
  end }

L[6] = { id = "FA6", nom = "Compacidad relativa", sub = "Dr por vacíos o por densidad seca", sis = LAB,
  campos = { { id = "op", etq = "Datos", tipo = "opcion", ops = { "Relación de vacíos", "Densidad o p. u. seco" } },
    { id = "emax", etq = "e máxima", pos = true, si = function(c) return c.op == 1 end }, { id = "emin", etq = "e mínima", pos = true, si = function(c) return c.op == 1 end },
    { id = "e", etq = "e natural", pos = true, si = function(c) return c.op == 1 end },
    { id = "dmin", etq = "Seca mínima (suelta)", dim = "dens", pos = true, si = function(c) return c.op == 2 end },
    { id = "dmax", etq = "Seca máxima (densa)", dim = "dens", pos = true, si = function(c) return c.op == 2 end },
    { id = "d", etq = "Seca en el sitio", dim = "dens", pos = true, si = function(c) return c.op == 2 end } },
  ejemplos = { { nom = "Arena por vacíos", c = { op = 1, emax = 0.86, emin = 0.48, e = 0.61 } }, { nom = "Arena por peso unitario", u = "kn", c = { op = 2, dmin = 14.2, dmax = 17.9, d = 16.4 } } },
  calc = function(c, R, u)
    local D
    if c.op == 1 then
      if c.emax <= c.emin then return R:error("e máxima debe ser mayor que e mínima") end
      D = (c.emax - c.e) / (c.emax - c.emin) * 100
      R:paso("Compacidad relativa"); R:form("Dr = (emax − e)/(emax − emin)·100")
      R:sus("Dr = (" .. N(c.emax) .. " − " .. N(c.e) .. ")/(" .. N(c.emax) .. " − " .. N(c.emin) .. ")·100 = " .. N(D) .. " %")
    else
      if c.dmax <= c.dmin then return R:error("La densidad máxima debe ser mayor que la mínima") end
      D = (c.d - c.dmin) / (c.dmax - c.dmin) * c.dmax / c.d * 100
      local s = u.r .. "d"
      R:paso("Compacidad relativa"); R:form("Dr = (" .. s .. " − " .. s .. "min)/(" .. s .. "max − " .. s .. "min)·" .. s .. "max/" .. s .. "·100")
      R:sus("Dr = (" .. N(c.d) .. " − " .. N(c.dmin) .. ")/(" .. N(c.dmax) .. " − " .. N(c.dmin) .. ")·" .. N(c.dmax) .. "/" .. N(c.d) .. "·100 = " .. N(D) .. " %")
      R:dato("R", c.d / c.dmax * 100, "%", "compactación relativa " .. s .. "/" .. s .. "max")
    end
    local e = D < 15 and "muy suelta" or D < 35 and "suelta" or D < 65 and "medianamente densa" or D < 85 and "densa" or "muy densa"
    table.insert(R.sec, 1, { t = "Compacidad relativa" }); R:dato("Dr", D, "%", "compacidad relativa"); R:dato("Estado", "arena " .. e, "")
    R:revisar(D >= 0 and D <= 100, "Dr entre 0 y 100 %")
    R:teo("Estados: muy suelta < 15, suelta 15 a 35, media 35 a 65, densa 65 a 85, muy densa > 85 %.")
    R.titular = "Dr = " .. N(D, 4) .. " %, " .. e
  end }
return L
