"""Corre la app empaquetada en MicroPython con una HP Prime de mentira y guarda imágenes de la pantalla.

  python3 pruebas/simula.py app guion.py carpeta_de_imagenes      (MICROPYTHON = ruta del ejecutable)
La letra es DejaVu Sans, ajustada al ancho medido de la letra de la Prime ("abc" con letra 2 = 19 px).
"""
import ast
import os
import shutil
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFont

AQUI = os.path.dirname(os.path.abspath(__file__))
PX = {1: 9.2, 2: 10.6, 3: 12.6, 4: 14.4, 5: 16.2, 6: 18, 7: 20}
LETRA = {k: ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", v) for k, v in PX.items()}


def color(c):
    return (c >> 16, c >> 8 & 255, c & 255)


def dibuja(ops):
    im = Image.new("RGB", (320, 240), "white")
    d = ImageDraw.Draw(im)
    franja = Image.new("RGB", (320, 48))
    for o in ops:
        if o[0] == "g":
            franja.paste(im.crop(o[5:9]), o[1:3])
        elif o[0] == "p":
            im.paste(franja.crop(o[5:9]), o[1:3])
        elif o[0] == "r":
            _, x, y, w, h, b, f = o
            if w and h:
                d.rectangle([x, y, x + w - 1, y + h - 1], fill=color(f))
        elif o[0] == "l":
            d.line(o[1:5], fill=color(o[5]))
        else:
            _, t, x, y, f, c, w = o
            r = Image.new("L", (max(1, w), 28), 0)
            ImageDraw.Draw(r).text((0, 0), t, font=LETRA[f], fill=255)
            im.paste(color(c), (x, y), r)
    return im.resize((640, 480), Image.NEAREST)


def main():
    quien, guion, sale = sys.argv[1:4]
    mp = os.environ.get("MICROPYTHON", "micropython")
    app = os.path.join(AQUI, "..", "build", quien, "app")
    os.makedirs(sale, exist_ok=True)
    with tempfile.TemporaryDirectory() as t:
        for f in os.listdir(app):
            shutil.copy(os.path.join(app, f), t)
        shutil.copy(os.path.join(AQUI, "hpprime.py"), t)
        shutil.copy(guion, os.path.join(t, "guion.py"))
        letras = "".join(chr(i) for i in range(32, 127)) + "".join(sorted({c for f in os.listdir(app) if f.endswith(".py") for c in open(os.path.join(app, f), encoding="utf-8").read() if ord(c) > 126}))
        with open(os.path.join(t, "anchos.py"), "w", encoding="utf-8") as f:
            f.write("ANCHOS = %r\n" % {k: {c: round(l.getlength(c), 3) for c in letras} for k, l in LETRA.items()})
        for f in sys.argv[4:]:
            shutil.copy(f, t)
        # Aquí cada palabra ocupa 8 bytes y en la G2, 4: los 4 MB de la calculadora equivalen a 8 MB.
        r = subprocess.run([mp, "-X", "heapsize=" + os.environ.get("HEAP", "8m"), "main.py"], cwd=t, capture_output=True, text=True, timeout=100)
        print(r.stdout[-3000:], r.stderr[-3000:])
        p = os.path.join(t, "error.txt")
        if os.path.exists(p):
            print(open(p).read())
        for f in sorted(os.listdir(t)):
            if f.startswith("datos"):
                shutil.copy(os.path.join(t, f), sale)
        for l in open(os.path.join(t, "dibujos.txt"), encoding="utf-8"):
            n, ops = ast.literal_eval(l)
            if n == "fin":
                print("trazos:", ops)
            else:
                dibuja(ops).save(os.path.join(sale, n + ".png"))


if __name__ == "__main__":
    main()
