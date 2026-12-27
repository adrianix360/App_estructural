# Uso normal con teclas y dedo: módulo, ejemplo, figura, resultados, incógnita, menú, ayuda, salir.
GUION = [
    ("toque", 100, 100), ("foto", "01_familias"), ("ve", "Superficies planas"), ("tecla", 44), ("foto", "02_familia"), ("tecla", 43), ("foto", "03_datos"),
    ("toque", 188, 230), ("foto", "04_ejemplos"), ("tecla", 42), ("ve", "RESUELTO"), ("foto", "05_ej"), ("toque", 300, 230), ("foto", "06_res"),
    ("tecla", 11), ("foto", "07_graf"), ("arrastre", 100, 100, 160, 130), ("foto", "08_graf"), ("tecla", 12), ("foto", "09_graf2"), ("tecla", 11), ("foto", "10_memoria"), ("arrastre", 100, 180, 100, 60), ("foto", "11_memoria_baja"),
    # ejemplo con incógnita
    ("tecla", 11), ("toque", 188, 230), ("tecla", 39), ("foto", "12_incog"), ("toque", 300, 230), ("foto", "13_incog_res"),
    ("toque", 80, 230), ("foto", "14_menu"), ("tecla", 12, 12, 30), ("foto", "15_submenu"), ("tecla", 4), ("toque", 188, 230), ("foto", "16_ayuda"), ("tecla", 4), ("toque", 240, 230),
]
