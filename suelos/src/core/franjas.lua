-- core/franjas.lua - Series de tamices y franjas: CR-2020 (MOPT, Volumen 1, seccion 703) y ASTM C33 / INTE C15.
local F = {}
-- { nombre, abertura mm }
F.tam = { { '3"', 75 }, { '2 1/2"', 63 }, { '2"', 50 }, { '1 1/2"', 37.5 }, { '1"', 25 }, { '3/4"', 19 }, { '1/2"', 12.5 }, { '3/8"', 9.5 },
  { '1/4"', 6.3 }, { "N°4", 4.75 }, { "N°8", 2.36 }, { "N°10", 2 }, { "N°16", 1.18 }, { "N°20", 0.85 }, { "N°30", 0.6 }, { "N°40", 0.425 },
  { "N°50", 0.3 }, { "N°60", 0.25 }, { "N°80", 0.18 }, { "N°100", 0.15 }, { "N°140", 0.106 }, { "N°200", 0.075 } }
F.nom, F.ind = {}, {}
for i, t in ipairs(F.tam) do F.nom[i] = t[1] .. "  " .. t[2]; F.ind[t[2]] = i end

-- lim = { mm, min, max, ... } de mayor a menor; req = otros requisitos de la misma seccion
F.lista = {
  { nom = "Subbase A", norma = "CR-2020, tabla 703-06", lim = { 63, 100, 100, 50, 97, 100, 25, 65, 79, 12.5, 45, 59, 4.75, 28, 42, 0.425, 9, 17, 0.075, 4, 8 },
    req = "LL máx. 30, IP máx. 7, CBR mín. 30 %" },
  { nom = "Subbase B", norma = "CR-2020, tabla 703-06", lim = { 50, 100, 100, 37.5, 97, 100, 4.75, 40, 60, 0.075, 4, 12 },
    req = "LL máx. 30, IP máx. 7, CBR mín. 30 %" },
  { nom = "Base C", norma = "CR-2020, tabla 703-07", lim = { 50, 100, 100, 25, 80, 100, 19, 64, 94, 9.5, 40, 69, 4.75, 31, 54, 0.075, 4, 7 },
    req = "LL máx. 25, IP máx. 6, CBR mín. 80 %" },
  { nom = "Base D", norma = "CR-2020, tabla 703-07", lim = { 25, 100, 100, 19, 86, 100, 9.5, 51, 82, 4.75, 36, 64, 0.425, 12, 26, 0.075, 4, 7 },
    req = "LL máx. 25, IP máx. 6, CBR mín. 80 %" },
  { nom = "Base E", norma = "CR-2020, tabla 703-07", lim = { 19, 100, 100, 9.5, 62, 90, 4.75, 36, 74, 0.425, 12, 26, 0.075, 4, 7 },
    req = "LL máx. 25, IP máx. 6, CBR mín. 80 %" },
  { nom = "Base con cemento", norma = "CR-2020, tabla 703-21", lim = { 50, 100, 100, 19, 70, 100, 4.75, 50, 100, 0.425, 20, 70, 0.075, 5, 35 },
    req = "LL máx. 40, IP máx. 8" },
  { nom = "Rodadura TM-40b", norma = "CR-2020, tabla 703-22", lim = { 37.5, 100, 100, 25, 80, 100, 9.5, 50, 80, 4.75, 35, 65, 2, 25, 50, 0.425, 10, 30, 0.075, 5, 15 },
    req = "LL máx. 35, IP de 4 a 12, CBR mín. 30 %" },
  { nom = "Rodadura TM-40c", norma = "CR-2020, tabla 703-22", lim = { 37.5, 100, 100, 25, 80, 100, 9.5, 50, 80, 4.75, 35, 65, 2, 25, 50, 0.425, 15, 30, 0.075, 5, 20 },
    req = "LL máx. 35, IP de 4 a 12, CBR mín. 30 %" },
  { nom = "Rodadura TM-25a", norma = "CR-2020, tabla 703-22", lim = { 25, 100, 100, 19, 90, 100, 9.5, 66, 100, 4.75, 49, 76, 2.36, 38, 60, 0.425, 25, 37, 0.075, 10, 20 },
    req = "LL máx. 35, IP de 4 a 12, CBR mín. 30 %" },
  { nom = "Arena (C33)", norma = "ASTM C33 / CR-2020, tabla 703-01", mf = true,
    lim = { 9.5, 100, 100, 4.75, 95, 100, 2.36, 80, 100, 1.18, 50, 85, 0.6, 25, 60, 0.3, 5, 30, 0.15, 0, 10, 0.075, 0, 3 }, req = "Módulo de finura de 2.3 a 3.1" },
  { nom = "Grueso N°467", norma = "ASTM C33 / CR-2020, tabla 703-03", lim = { 50, 100, 100, 37.5, 95, 100, 19, 35, 70, 9.5, 10, 30, 4.75, 0, 5 } },
  { nom = "Grueso N°57", norma = "ASTM C33 / CR-2020, tabla 703-03", lim = { 37.5, 100, 100, 25, 95, 100, 12.5, 25, 60, 4.75, 0, 10, 2.36, 0, 5 } },
  { nom = "Grueso N°67", norma = "ASTM C33 / CR-2020, tabla 703-03", lim = { 25, 100, 100, 19, 90, 100, 9.5, 20, 55, 4.75, 0, 10, 2.36, 0, 5 } },
  { nom = "Grueso N°7", norma = "ASTM C33 / CR-2020, tabla 703-03", lim = { 19, 100, 100, 12.5, 90, 100, 9.5, 40, 70, 4.75, 0, 15, 2.36, 0, 5 } },
  { nom = "Grueso N°8", norma = "ASTM C33 / CR-2020, tabla 703-03", lim = { 12.5, 100, 100, 9.5, 85, 100, 4.75, 10, 30, 2.36, 0, 10, 1.18, 0, 5 } },
}
-- opciones para un campo: ninguna, propia y las del catalogo
F.ops = { "Ninguna", "Propia (columnas mín. y máx.)" }
for _, f in ipairs(F.lista) do F.ops[#F.ops + 1] = f.nom end
-- devuelve { nom, norma, { {mm, min, max}.. } }; tabla = filas con i, mi, ma para la franja propia
function F.get(op, tabla)
  if op == 1 then return nil end
  local r = { lim = {} }
  if op == 2 then
    r.nom, r.norma = "Franja propia", "valores escritos"
    for _, f in ipairs(tabla) do if f.mi and f.ma then r.lim[#r.lim + 1] = { F.tam[f.i][2], f.mi, f.ma } end end
    if #r.lim == 0 then return nil end
    return r
  end
  local f = F.lista[op - 2]
  r.nom, r.norma, r.req, r.mf = f.nom, f.norma, f.req, f.mf
  for k = 1, #f.lim, 3 do r.lim[#r.lim + 1] = { f.lim[k], f.lim[k + 1], f.lim[k + 2] } end
  return r
end
return F
