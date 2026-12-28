# Uso normal con teclas y dedo: plantilla, calcular, resultados, menús, barra con el dedo, ventana de selección, salir.
GUION = [
    ("foto", "00_inicio"), ("toque", 100, 100), ("foto", "01_lienzo"),
    ("toque", 80, 230), ("foto", "02_menu"), ("tecla", 12, 30), ("foto", "03_plantillas"), ("tecla", 30), ("foto", "04_form"), ("tecla", 30), ("foto", "05_modelo"),
    ("toque", 300, 230), ("espera", 300), ("foto", "06_def"), ("tecla", 36, 28), ("espera", 200), ("foto", "07_M"), ("tecla", 36, 38), ("espera", 100), ("foto", "08_V"),
    ("tecla", 30), ("foto", "09_tablas"), ("tecla", 4), ("arrastre", 150, 100, 170, 130), ("foto", "10_movido"), ("toque", 188, 230), ("foto", "11_guia"), ("tecla", 4),
    ("tecla", 9), ("espera", 100), ("foto", "12_tab"), ("toque", 300, 230), ("foto", "13_modelar"),
    ("tecla", 4), ("tecla", 36, 15), ("foto", "14_barra"), ("arrastre", 60, 60, 140, 60), ("foto", "15_dibujada"), ("tecla", 4), ("tecla", 4), ("tecla", 36, 39), ("arrastre", 40, 40, 250, 190), ("foto", "16_ventana"), ("toque", 240, 230),
]
