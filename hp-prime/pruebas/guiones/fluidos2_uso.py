# Uso normal: dibujar con el dedo, escribir datos, calcular, cerrar. Las líneas ("ve", texto) exigen ese texto en pantalla.
GUION = [
    ("toque", 100, 100), ("ve", "Dibuje un tubo"),
    # tanque A con teclas y dos tubos con el dedo (tocar y arrastrar)
    ("tecla", 25), ("ve", "Tanque"), ("tecla", 42), ("toque", 60, 60), ("ve", "A"),
    ("tecla", 30), ("ve", "Aceptar"), ("tecla", 12), ("tecla", 38, 47), ("tecla", 12), ("tecla", 37, 39), ("foto", "u1_datos"), ("tecla", 30), ("ve", "H 50"),
    ("tecla", 15), ("toque", 60, 60), ("arrastre", 100, 80, 200, 140), ("foto", "u2_tubo"), ("tecla", 4),
    ("tecla", 17), ("toque", 200, 140), ("foto", "u3_descarga"), ("tecla", 4),
    ("toque", 300, 230), ("espera", 300), ("ve", "Caudal (L/s)"), ("foto", "u4_resultado"), ("tecla", 4),
    # dato con cuenta: (1+2)x10 -> 30, raíz y pi en una herramienta
    ("toque", 188, 230), ("tecla", 30), ("tecla", 30), ("ve", "Factor de fricci"), ("tecla", 12), ("tecla", 28, 42, 50, 43, 28, 40, 42, 47), ("ve", "(1+2)*10"), ("foto", "u5_cuenta"),
    ("tecla", 30), ("ve", "30"), ("tecla", 41, 26, 32, 28, 40, 41, 44), ("ve", "\u221a(7)*\u03c0"), ("tecla", 19, 19), ("ve", "\u221a(7)"), ("tecla", 30),
    ("toque", 300, 230), ("espera", 100), ("ve", "RESUELTO"), ("tecla", 4), ("tecla", 4), ("tecla", 4), ("tecla", 4),
    # guardar en la biblioteca con nombre escrito con ALPHA
    ("ve", "Archivo"), ("toque", 80, 230), ("tecla", 12, 12, 30), ("foto", "u6_nombre"), ("tecla", 36, 24, 36, 18), ("ve", "JE"), ("tecla", 30), ("ve", "en la biblioteca"), ("tecla", 30),
    ("tecla", 3), ("ve", "Gu\u00eda r\u00e1pida"), ("arrastre", 100, 150, 100, 60), ("foto", "u7_guia"), ("toque", 300, 230),
    # cálculo largo y cancelar no se puede forzar aquí; se cierra con el botón Salir
    ("toque", 240, 230),
]
