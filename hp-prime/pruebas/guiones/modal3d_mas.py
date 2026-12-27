# Resultados de Modal 3D: diagramas, tablas, sismo espectral, rigidez lateral, tiempo-historia y espectro.
def menu(n, m):
    return [("toque", 80, 230)] + [("tecla", 8)] * n + [("tecla", 12)] * m + [("tecla", 30)]


GUION = [("toque", 100, 100), ("toque", 80, 230), ("tecla", 12, 30), ("tecla", 30), ("tecla", 30), ("toque", 300, 230), ("espera", 1000), ("foto", "01_def")]
for i, y in enumerate((45, 65, 83, 103, 121)):
    GUION += [("toque", 310, y), ("espera", 100), ("foto", "02_%d" % i)]
for m in range(1, 11):
    GUION += menu(4, m) + [("espera", 400), ("foto", "03_%02d" % m), ("tecla", 4, 4, 4)]
for m in range(0, 8):
    GUION += menu(5, m) + [("espera", 400), ("foto", "04_%02d" % m), ("tecla", 4, 4, 4)]
