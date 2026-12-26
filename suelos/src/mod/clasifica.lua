-- mod/clasifica.lua - SUCS (ASTM D2487) y AASHTO (M 145).
local U = require("core.unid")
local P = require("mod.plastico")
local N = U.N
local L = {}
-- toma del tamizado y de los limites lo que ya esta calculado
local function traer(ids)
  return function(M, d)
    local n = 0
    for _, id in ipairs({ "GR1", "PL1" }) do
      if not M.vacio(id) then
        local R = M.calcular(id)
        if R:estado() == "RESUELTO" then
          for k, a in pairs(ids) do local v = R.v[a]; if type(v) == "number" then d.c[k] = tonumber(string.format("%.5g", v)); n = n + 1 end end
          if id == "PL1" then d.c.np = R.v.np and 2 or 1; n = n + 1 end
        end
      end
    end
    return n
  end
end
local con_lim = function(c) return c.np == 1 end

L[1] = { id = "CL1", nom = "SUCS (ASTM D2487)", sub = "símbolo y nombre, decisión por decisión", sis = { "lab" }, traer = traer({ P4 = "P4", F = "P200", cu = "cu", cc = "cc", LL = "LL", LP = "LP" }),
  campos = { { id = "F", etq = "Pasa el N°200", dim = "pct", min = 0, max = 100 }, { id = "P4", etq = "Pasa el N°4", dim = "pct", min = 0, max = 100 },
    { id = "cu", etq = "Cu (si finos ≤ 12 %)", opc = true, pos = true }, { id = "cc", etq = "Cc (si finos ≤ 12 %)", opc = true, pos = true },
    { id = "np", etq = "Plasticidad", tipo = "opcion", ops = { "Con límites", "No plástico (NP)" } },
    { id = "LL", etq = "Límite líquido", dim = "pct", opc = true, min = 0, si = con_lim }, { id = "LP", etq = "Límite plástico", dim = "pct", opc = true, min = 0, si = con_lim },
    { id = "org", etq = "Materia orgánica", tipo = "opcion", ops = { "No", "Finos orgánicos", "Turba" } } },
  ejemplos = { { nom = "Arena con finos limo-arcillosos", c = { F = 22, P4 = 91, np = 1, LL = 24, LP = 18 } }, { nom = "Grava bien graduada con arena", c = { F = 3.2, P4 = 41, cu = 28, cc = 1.6, np = 2 } },
    { nom = "Arcilla arenosa", c = { F = 63, P4 = 98, np = 1, LL = 41, LP = 19 } }, { nom = "Arena con símbolo doble", c = { F = 8, P4 = 88, cu = 7.5, cc = 1.3, np = 1, LL = 32, LP = 17 } } },
  calc = function(c, R)
    local F, P4 = c.F, c.P4
    if P4 < F then return R:error("El % que pasa el N°4 no puede ser menor que el del N°200") end
    if c.org == 3 then
      R:paso("Suelo muy orgánico"); R:sus("Color oscuro, olor orgánico y estructura fibrosa → PT")
      R:seccion("SUCS"); R:dato("Símbolo", "PT", "", "turba"); R.titular = "PT, turba"; return
    end
    local G, S = 100 - P4, P4 - F
    local LL, LP = c.LL, c.LP
    local IP = c.np == 2 and 0 or LL and LP and LL - LP
    if IP and IP < 0 then return R:error("LP es mayor que LL: use No plástico (NP)") end
    -- grupo de los finos: ML, CL, CL-ML, MH, CH, OL u OH
    local function finos()
      if c.np == 2 then R:sus("Finos no plásticos → ML"); return "ML" end
      local A = 0.73 * (LL - 20)
      R:form("Línea A: IP = 0.73·(LL − 20)")
      R:sus("IP = " .. N(LL) .. " − " .. N(LP) .. " = " .. N(IP, 4) .. " %;  línea A en LL = " .. N(LL) .. ": " .. N(A, 4))
      local sobre = IP >= A
      if c.org == 2 then R:sus("Finos orgánicos (LL secado al horno/LL natural < 0.75), LL " .. (LL < 50 and "< 50 → OL" or "≥ 50 → OH")); return LL < 50 and "OL" or "OH", sobre and IP >= 4 end
      if LL >= 50 then R:sus("LL ≥ 50 y " .. (sobre and "sobre la línea A → CH" or "bajo la línea A → MH")); return sobre and "CH" or "MH" end
      if sobre and IP > 7 then R:sus("LL < 50, IP > 7 y sobre la línea A → CL"); return "CL" end
      if sobre and IP >= 4 then R:sus("LL < 50, 4 ≤ IP ≤ 7 y sobre la línea A → CL-ML"); return "CL-ML" end
      R:sus("LL < 50 e IP < 4 o bajo la línea A → ML"); return "ML"
    end
    local sim, nom
    R:paso("Grano grueso o fino"); R:form("grueso si F < 50 %     fino si F ≥ 50 %"); 
    if F >= 50 then
      if not IP then return R:falta("Límite líquido y límite plástico (suelo fino)") end
      R:sus("F = " .. N(F) .. " % ≥ 50 % → grano fino")
      R:paso("Carta de plasticidad")
      local arci; sim, arci = finos()
      local B = { ML = "Limo", CL = "Arcilla de baja plasticidad", ["CL-ML"] = "Arcilla limosa", MH = "Limo elástico", CH = "Arcilla de alta plasticidad" }
      nom = B[sim] or (arci and "Arcilla orgánica" or "Limo orgánico")
      local fem = nom:find("Arcilla") ~= nil
      R:paso("Nombre")
      local r = 100 - F
      if r < 15 then R:sus("Retenido en N°200 = " .. N(r) .. " % < 15 % → sin calificativo")
      elseif r < 30 then nom = nom .. (S >= G and " con arena" or " con grava"); R:sus("Retenido en N°200 = " .. N(r) .. " %, entre 15 y 30 % → " .. (S >= G and "con arena" or "con grava"))
      elseif S >= G then nom = nom .. (fem and " arenosa" or " arenoso") .. (G >= 15 and " con grava" or ""); R:sus("Retenido en N°200 = " .. N(r) .. " % ≥ 30 % y arena ≥ grava → " .. (fem and "arenosa" or "arenoso") .. (G >= 15 and " con grava" or ""))
      else nom = nom .. (fem and " gravosa" or " gravoso") .. (S >= 15 and " con arena" or ""); R:sus("Retenido en N°200 = " .. N(r) .. " % ≥ 30 % y grava > arena → " .. (fem and "gravosa" or "gravoso") .. (S >= 15 and " con arena" or "")) end
    else
      local g = G > S
      R:sus("F = " .. N(F) .. " % < 50 % → grano grueso")
      R:paso("Grava o arena"); R:teo("Es grava si más de la mitad de la fracción gruesa queda en el N°4.")
      R:sus("grava = " .. N(G) .. " %, arena = " .. N(S) .. " % → " .. (g and "grava (G)" or "arena (S)"))
      local letra, base = g and "G" or "S", g and "Grava" or "Arena"
      local bien, fin
      if F <= 12 then
        if not (c.cu and c.cc) then return R:falta("Cu y Cc (finos ≤ 12 %)") end
        local lim = g and 4 or 6
        bien = c.cu >= lim and c.cc >= 1 and c.cc <= 3
        R:paso("Gradación"); R:form("bien graduada si Cu ≥ " .. lim .. " y 1 ≤ Cc ≤ 3"); R:sus("Cu = " .. N(c.cu, 4) .. ", Cc = " .. N(c.cc, 4) .. " → " .. (bien and "bien graduada (W)" or "mal graduada (P)"))
      end
      if F >= 5 then
        if not IP then return R:falta("Límites de los finos, o marcar No plástico (finos ≥ 5 %)") end
        R:paso("Finos: " .. N(F) .. " %" .. (F <= 12 and ", entre 5 y 12 % → símbolo doble" or " > 12 % → manda la plasticidad"))
        fin = finos()
      else R:paso("Finos: " .. N(F) .. " % < 5 % → grava o arena limpia") end
      local W = bien and "W" or "P"
      local grad = bien and " bien graduada" or " mal graduada"
      local arc = fin == "CL" or fin == "CH" or fin == "CL-ML"
      local org = fin == "OL" or fin == "OH"
      if F < 5 then sim, nom = letra .. W, base .. grad
      elseif F <= 12 then sim = letra .. W .. "-" .. letra .. (arc and "C" or "M"); nom = base .. grad .. (fin == "CL-ML" and " con arcilla limosa" or arc and " con arcilla" or " con limo")
      elseif fin == "CL-ML" then sim, nom = letra .. "C-" .. letra .. "M", base .. " limo-arcillosa"
      else sim, nom = letra .. (arc and "C" or "M"), base .. (arc and " arcillosa" or " limosa") end
      if g and S >= 15 then nom = nom .. (F >= 5 and F <= 12 and " y arena" or " con arena") elseif not g and G >= 15 then nom = nom .. (F >= 5 and F <= 12 and " y grava" or " con grava") end
      if org then nom = nom .. " con finos orgánicos" end
      R:paso("Símbolo y nombre"); R:sus(sim .. ": " .. nom .. ((g and S or G) >= 15 and " (la otra fracción es ≥ 15 %)" or ""))
    end
    R:seccion("SUCS (ASTM D2487)"); R:dato("Símbolo", sim, ""); R:nota(nom)
    R:seccion("Fracciones"); R:dato("Grava", G, "%", "retenido en el N°4"); R:dato("Arena", S, "%", "del N°4 al N°200"); R:dato("Finos", F, "%", "pasa el N°200")
    if IP and c.np == 1 then
      R:dato("IP", IP, "%", "LL − LP"); R:revisar(IP <= math.max(0.9 * (LL - 8), 7), "Punto bajo la línea U (límite de los suelos naturales)")
      R.graf[1] = P.carta({ { LL, IP, sim } })
    end
    R.v.sim, R.v.nom = sim, nom
    R.titular = sim .. ", " .. nom:sub(1, 1):lower() .. nom:sub(2)
  end }

local function red(v) return math.floor(v + 0.5) end
L[2] = { id = "CL2", nom = "AASHTO (M 145)", sub = "grupo, subgrupo e índice de grupo", sis = { "lab" }, traer = traer({ P10 = "P10", P40 = "P40", F = "P200", LL = "LL", LP = "LP" }),
  campos = { { id = "P10", etq = "Pasa el N°10", dim = "pct", opc = true, min = 0, max = 100 }, { id = "P40", etq = "Pasa el N°40", dim = "pct", opc = true, min = 0, max = 100 },
    { id = "F", etq = "Pasa el N°200", dim = "pct", min = 0, max = 100 }, { id = "np", etq = "Plasticidad", tipo = "opcion", ops = { "Con límites", "No plástico (NP)" } },
    { id = "LL", etq = "Límite líquido", dim = "pct", min = 0, si = con_lim }, { id = "LP", etq = "Límite plástico", dim = "pct", min = 0, si = con_lim } },
  ejemplos = { { nom = "Arcilla de subrasante", c = { P10 = 96, P40 = 88, F = 71, np = 1, LL = 47, LP = 22 } }, { nom = "Grava arenosa", c = { P10 = 38, P40 = 21, F = 9, np = 2 } }, { nom = "Arena fina", c = { P10 = 100, P40 = 78, F = 6, np = 2 } } },
  calc = function(c, R)
    local F, LL = red(c.F), c.np == 1 and red(c.LL) or 0
    local IP = c.np == 1 and red(c.LL - c.LP) or 0
    if IP < 0 then return R:error("LP es mayor que LL: use No plástico (NP)") end
    if c.P10 and c.P40 and c.P40 > c.P10 or c.P40 and c.F > c.P40 then return R:error("El % que pasa debe bajar del N°10 al N°40 y al N°200") end
    local P10, P40 = c.P10 and red(c.P10), c.P40 and red(c.P40)
    if F <= 35 and not (P10 and P40) and not (F > 25 or IP > 6 and F > 10) then return R:falta("% que pasa el N°10 y el N°40 (suelo granular)") end
    local tx = c.np == 2 and "NP" or "LL = " .. LL .. ", IP = " .. IP
    R:paso("Eliminación de izquierda a derecha"); R:teo("Se toma el primer grupo que cumple. Los datos se redondean al entero, como pide la norma.")
    R:sus((P10 and "P10 = " .. P10 .. ", " or "") .. (P40 and "P40 = " .. P40 .. ", " or "") .. "P200 = " .. F .. ", " .. tx)
    local g
    local function prueba(nom, cond, ok) R:sus(nom .. " (" .. cond .. "): " .. (ok and "cumple" or "no")); if ok then g = nom end; return ok end
    local function resto(pre, a, b, cc)
      if LL <= 40 and IP <= 10 then g = pre and "A-2-4" or a elseif IP <= 10 then g = pre and "A-2-5" or b elseif LL <= 40 then g = pre and "A-2-6" or cc else g = pre and "A-2-7" or (IP <= LL - 30 and "A-7-5" or "A-7-6") end
      R:sus("LL " .. (LL <= 40 and "≤ 40" or "≥ 41") .. " e IP " .. (IP <= 10 and "≤ 10" or "≥ 11") .. " → " .. (g:sub(1, 3) == "A-7" and "A-7" or g))
      if g:sub(1, 3) == "A-7" then R:sus("IP = " .. IP .. (g == "A-7-5" and " ≤ " or " > ") .. "LL − 30 = " .. (LL - 30) .. " → " .. g) end
    end
    if F <= 35 then
      R:sus("P200 = " .. F .. " ≤ 35 → material granular")
      if P10 and P40 then
        if not (prueba("A-1-a", "P10 ≤ 50, P40 ≤ 30, P200 ≤ 15, IP ≤ 6", P10 <= 50 and P40 <= 30 and F <= 15 and IP <= 6)
          or prueba("A-1-b", "P40 ≤ 50, P200 ≤ 25, IP ≤ 6", P40 <= 50 and F <= 25 and IP <= 6)
          or prueba("A-3", "P40 ≥ 51, P200 ≤ 10, NP", P40 >= 51 and F <= 10 and c.np == 2)) then resto(true) end
      else resto(true) end
    else R:sus("P200 = " .. F .. " > 35 → limo o arcilla"); resto(false, "A-4", "A-5", "A-6") end
    -- indice de grupo
    local a, b = (F - 35) * (0.2 + 0.005 * (LL - 40)), 0.01 * (F - 15) * (IP - 10)
    local IG, sin
    R:paso("Índice de grupo")
    if g == "A-1-a" or g == "A-1-b" or g == "A-3" or g == "A-2-4" or g == "A-2-5" or c.np == 2 then IG = 0; R:sus("Para " .. g .. (c.np == 2 and " no plástico" or "") .. " el índice de grupo es 0")
    elseif g == "A-2-6" or g == "A-2-7" then
      sin = b; IG = math.max(0, red(b)); R:teo("En A-2-6 y A-2-7 solo se usa el segundo término."); R:form("IG = 0.01·(F − 15)·(IP − 10)")
      R:sus("IG = 0.01·(" .. F .. " − 15)·(" .. IP .. " − 10) = " .. N(b, 4) .. " → " .. IG)
    else
      sin = a + b; IG = math.max(0, red(sin)); R:form("IG = (F − 35)·[0.2 + 0.005·(LL − 40)] + 0.01·(F − 15)·(IP − 10)")
      R:sus("IG = (" .. F .. " − 35)·[0.2 + 0.005·(" .. LL .. " − 40)] + 0.01·(" .. F .. " − 15)·(" .. IP .. " − 10) = " .. N(sin, 4) .. " → " .. IG)
      R:teo("Si sale negativo se toma 0. La norma actual no pone tope.")
    end
    local pre = g:sub(1, 3)
    local D = { ["A-1"] = "fragmentos de roca, grava y arena", ["A-3"] = "arena fina", ["A-2"] = "grava y arena limosa o arcillosa", ["A-4"] = "suelo limoso", ["A-5"] = "suelo limoso", ["A-6"] = "suelo arcilloso", ["A-7"] = "suelo arcilloso" }
    R:seccion("AASHTO (M 145)"); R:dato("Grupo", g .. " (" .. IG .. ")", ""); R:dato("IG", sin and N(sin, 4) or "0", "", "índice de grupo antes de redondear")
    R:dato("Material", D[pre], ""); R:dato("Calidad", (pre == "A-1" or pre == "A-3" or pre == "A-2") and "excelente a buena" or "regular a mala", "")
    R.v.g, R.v.IG = g, IG
    R.titular = g .. " (" .. IG .. "), " .. D[pre]
  end }
return L
