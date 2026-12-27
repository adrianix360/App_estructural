#!/usr/bin/env python3
"""Copia la app de Materiales (repo pryecto_materiales) a web/materiales/, sin cambiar su contenido.

Uso: python3 -I web/fuente/materiales.py <carpeta con el clon de pryecto_materiales>
Solo se le agrega el enlace para volver a las apps y un nombre propio para su copia sin conexión."""
import os, shutil, sys

WEB = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PARTES = ["index.html", "manifest.webmanifest", "sw.js", "css", "data", "fonts", "icons", "img", "js"]
CAMBIOS = {
    "index.html": [('  <header class="barra">\n', '  <header class="barra">\n    <a class="barra__apps" href="../" aria-label="Volver a las apps de Ingeniería Civil"><svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path d="M15 5l-7 7 7 7"/></svg>Apps</a>\n')],
    # las dos copias del sitio comparten origen: con el mismo nombre se borrarían la una a la otra
    "sw.js": [('var PREFIJO = "pryecto_materiales-";', 'var PREFIJO = "apps_materiales-";')],
}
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
    for a, b in L:
        assert t.count(a) == 1, (p, a)
        t = t.replace(a, b)
    with open(os.path.join(destino, p), "w", encoding="utf-8") as f:
        f.write(t)
with open(os.path.join(destino, "css", "app.css"), "a", encoding="utf-8") as f:
    f.write(CSS)
print("materiales copiada")
