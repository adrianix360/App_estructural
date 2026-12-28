# Uso normal con teclas y dedo: plantilla, calcular, girar, modos, diagramas, menús, guía, salir.
GUION = [
    ("toque", 100, 100), ("foto", "01_lienzo"), ("toque", 80, 230), ("foto", "02_menu"), ("tecla", 12, 30), ("foto", "03_plantillas"), ("tecla", 30), ("foto", "04_form"), ("tecla", 30), ("foto", "05_modelo"),
    ("arrastre", 100, 100, 160, 120), ("foto", "06_girado"), ("toque", 300, 230), ("espera", 1500), ("foto", "07_def"), ("tecla", 36, 27), ("espera", 100), ("foto", "08_M3"),
    ("tecla", 36, 29), ("espera", 2500), ("foto", "09_modos"), ("tecla", 9), ("espera", 100), ("foto", "10_modo2"), ("tecla", 4, 4), ("foto", "11_tras_esc"),
    ("toque", 188, 230), ("foto", "12_guia"), ("tecla", 4), ("toque", 80, 230), ("tecla", 8, 8, 8, 8), ("foto", "13_menu_analisis"), ("tecla", 4),
    ("tecla", 36, 42), ("foto", "14_vista"), ("toque", 100, 120), ("foto", "15_toque"), ("tecla", 4), ("toque", 240, 230),
]
