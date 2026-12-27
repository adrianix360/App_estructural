#!/usr/bin/env python3
"""Copia la app de Materiales (repo pryecto_materiales) a web/materiales/, sin cambiar la materia.

Le pone la estética de las demás apps (materiales.css), la deja siempre en claro y cambia las fechas
fijas de los exámenes por las que ponga cada estudiante (materiales-fechas.js).

Uso: python3 -I web/fuente/materiales.py <carpeta con el clon de pryecto_materiales>
También agrega el enlace para volver a las apps y un nombre propio para su copia sin conexión."""
import os, re, shutil, sys

WEB = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PARTES = ["index.html", "manifest.webmanifest", "sw.js", "css", "data", "icons", "img", "js"]
CAMBIOS = {
    "index.html": [('  <header class="barra">\n', '  <header class="barra">\n    <a class="barra__apps" href="../" aria-label="Volver a las apps de Ingeniería Civil"><svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path d="M15 5l-7 7 7 7"/></svg>Apps</a>\n'),
        ('content="#f5f3ee" media="(prefers-color-scheme: light)"', 'content="#0c4f48"'), ('  <meta name="theme-color" content="#111513" media="(prefers-color-scheme: dark)">\n', ""),
        ('content="light dark"', 'content="light"'), ('href="icons/icon-192.png" type="image/png"', 'href="../comun/icono-materiales.svg" type="image/svg+xml"'),
        ('id="grupo-examen"></div>\n', 'id="grupo-examen"></div>\n    <div id="caja-fechas"></div>\n'), ('  <script src="js/ui.js"></script>\n', '  <script src="js/ui.js"></script>\n  <script src="js/fechas.js"></script>\n')],
    "js/datos.js": [
        ('return D.examen().fecha; };', 'return Fechas.leer(D.examenId); };  // la que puso el estudiante, o null\n  D.proximaFecha = function () { var p = Fechas.proximo(); return p && p.fecha; };'),
        ('    // Por defecto, el examen más próximo en el calendario: el último de la lista (el II).\n    return D.examenes[D.examenes.length - 1].id;', '    // Por defecto, el de la fecha más cercana; sin fechas, el primero.\n    var p = Fechas.proximo();\n    return p ? p.id : D.examenes[0].id;')],
    "js/normas.js": [("Datos.indice.examen", "Datos.proximaFecha()", 4)],
    "js/ui.js": [('    var faltan = SRS.diferencia(hoy, examen);\n    var cuando = faltan > 1 ? "faltan " + faltan + " días para el examen" :\n      faltan === 1 ? "mañana es el examen" : faltan === 0 ? "hoy es el examen" : "el examen ya pasó";\n',
        '    var faltan = examen ? SRS.diferencia(hoy, examen) : 0;\n    var cuando = !examen ? "" : faltan > 1 ? "faltan " + faltan + " días para el examen" : faltan === 1 ? "mañana es el examen" : "hoy es el examen";\n'),
        ('"</strong> · " + esc(cuando) + "</p>"', '"</strong>" + (cuando ? " · " + esc(cuando) : "") + "</p>"')],
    "js/pantalla-progreso.js": [('    var faltan = SRS.diferencia(hoy, examen);\n', '    if (!examen) return "";\n    var faltan = SRS.diferencia(hoy, examen);\n'),
        ('''      faltan === 0 ? '<p class="cuenta__texto cuenta__texto--grande">Hoy es el ' + nombre + "</p>" :\n      '<p class="cuenta__texto cuenta__texto--grande">El ' + nombre + " ya pasó</p>";''', '''      '<p class="cuenta__texto cuenta__texto--grande">Hoy es el ' + nombre + "</p>";'''),
        ('      ", 8:00 a. m.</p></section>"', '      "</p></section>"')],
    "js/srs.js": [
        ('      if (r.visto === hoy) vistosHoy++;\n', '      if (r.visto === hoy) vistosHoy++;\n      // Si la fecha del examen se puso después de calificar, igual le toca su repaso final.\n      var vence = r.vence, tope = diaFinal(it.id, examen);\n      if (tope && vence > tope && r.t > 1e12 && diaDe(new Date(r.t)) < tope) vence = tope;\n'),
        ('else if (r.vence <= hoy) vencidos.push({ id: it.id, vence: r.vence, caja: r.caja });', 'else if (vence <= hoy) vencidos.push({ id: it.id, vence: vence, caja: r.caja });'),
        ('      nuevos = barajar(nuevos, rnd);\n    }\n', '      nuevos = barajar(nuevos, rnd);\n    }\n    if (examen && rnd) {                    // con fecha, lo nuevo va tema por tema, barajado dentro de cada uno\n      var tema = {};\n      items.forEach(function (it) { tema[it.id] = it.tema || 0; });\n      nuevos.sort(function (a, b) { return tema[a] - tema[b]; });\n    }\n')],
    "js/app.js": [
        ('I examen (sábado 17 de octubre de 2026, temas 1, 2 y 3) y " +\n        "II examen (miércoles 2 de diciembre de 2026, temas 4 y 8 más lo anterior).</p>"', 'I examen (temas 1, 2 y 3) y " +\n        "II examen (temas 4 y 8 más lo anterior).</p>"'),
        ('sel.hidden = (r === "normas");\n', 'sel.hidden = (r === "normas");\n    dibujarFechas(r);\n'),
        ('  // Selector «Examen 1 / Examen 2»', '''  // Fechas de los exámenes: al cambiar una, se vuelve a armar el repaso con el reparto nuevo.
  function dibujarFechas(r) {
    var caja = document.getElementById("caja-fechas");
    caja.hidden = ["estudiar", "practicar", "progreso"].indexOf(r) < 0;
    if (caja.hidden) return;
    Fechas.dibujar(caja, function (id) {
      Datos.seleccionar(Datos.examenId);
      mostrar(false);
      var campo = document.getElementById("fecha-" + id);
      if (campo) campo.focus();
    });
  }

  // Selector «Examen 1 / Examen 2»''')],
    "manifest.webmanifest": [("Materiales IC-0604 · I examen", "Materiales IC-0604"), ("para el I examen de", "de"), ('"background_color": "#f5f3ee"', '"background_color": "#f0f5f4"'), ('"theme_color": "#0f6e66"', '"theme_color": "#0c4f48"')],
    # las dos copias del sitio comparten origen: con el mismo nombre se borrarían la una a la otra
    "sw.js": [('var PREFIJO = "pryecto_materiales-";', 'var PREFIJO = "apps_materiales-";'),
        ('  "fonts/figtree-latin.woff2",\n', "".join(f'  "../comun/fuentes/fira-sans-{f}-normal.woff2",\n' for f in ("latin-400", "latin-500", "latin-600", "condensed-latin-600")) + '  "../comun/icono-materiales.svg",\n'), ('  "js/ui.js",\n', '  "js/ui.js",\n  "js/fechas.js",\n')],
}
ESTETICA = ".web3"  # se suma a la versión de la app: cambiarla al tocar materiales.css o materiales-fechas.js, para que se renueve la copia sin conexión
CSS = """
/* enlace para volver a las apps de Ingeniería Civil */
.barra__apps { display: inline-flex; align-items: center; gap: 2px; min-height: 48px; padding-right: 10px; color: inherit; font-weight: 600; text-decoration: none; }
.barra__apps svg { width: 22px; height: 22px; fill: none; stroke: currentColor; stroke-width: 2.4; stroke-linecap: round; stroke-linejoin: round; }
"""

origen, destino = os.path.abspath(sys.argv[1]), os.path.join(WEB, "materiales")
shutil.rmtree(destino, ignore_errors=True)
os.makedirs(destino)
for p in PARTES:
    a, b = os.path.join(origen, p), os.path.join(destino, p)
    (shutil.copytree if os.path.isdir(a) else shutil.copy)(a, b)
for p, L in CAMBIOS.items():
    with open(os.path.join(destino, p), encoding="utf-8") as f:
        t = f.read()
    for a, b, *n in L:
        assert t.count(a) == (n or [1])[0], (p, a)
        t = t.replace(a, b)
    with open(os.path.join(destino, p), "w", encoding="utf-8") as f:
        f.write(t)
shutil.copy(os.path.join(WEB, "fuente", "materiales-fechas.js"), os.path.join(destino, "js", "fechas.js"))
with open(os.path.join(destino, "js", "version.js"), encoding="utf-8") as f:
    t, n = re.subn(r'(APP_VERSION = "[^"]+)"', r'\1' + ESTETICA + '"', f.read())
assert n == 1
with open(os.path.join(destino, "js", "version.js"), "w", encoding="utf-8") as f:
    f.write(t)
hoja = os.path.join(destino, "css", "app.css")
with open(hoja, encoding="utf-8") as f:
    t = f.read()
t, a = re.subn(r"@media \(prefers-color-scheme: dark\) \{\n  :root \{.*?\n  \}\n\}\n", "", t, flags=re.S)  # sin modo oscuro, como las demás
t, b = re.subn(r'@font-face \{\n  font-family: "Figtree";.*?\n\}\n', "", t, flags=re.S)
assert (a, b) == (1, 1) and "prefers-color-scheme" not in t
with open(os.path.join(WEB, "fuente", "materiales.css"), encoding="utf-8") as f:
    t += CSS + f.read()
with open(hoja, "w", encoding="utf-8") as f:
    f.write(t)
print("materiales copiada")
