# Uso normal con teclas y dedo: módulo, ejemplo, resultados, gráfico, menú, dato con cuenta, salir.
GUION = [
    ("foto", "00_inicio"), ("toque", 100, 100), ("foto", "01_familias"), ("ve", "Laboratorio"),
    ("tecla", 42), ("foto", "02_familia"), ("tecla", 42), ("foto", "03_vacio"),
    # humedad a mano: masas 20, 120, 90+10
    ("tecla", 43, 47, 30), ("tecla", 42, 43, 47, 30), ("tecla", 34, 47, 50, 42, 47, 30), ("foto", "04_datos"),
    ("toque", 300, 230), ("ve", "25 %"), ("foto", "05_resultado"), ("tecla", 4), ("tecla", 4), ("tecla", 4),
    # granulometría con el botón Ejemplo
    ("tecla", 43), ("tecla", 42), ("toque", 188, 230), ("foto", "06_ejemplos"), ("tecla", 42), ("ve", "RESUELTO"), ("foto", "07_ej"),
    ("toque", 300, 230), ("foto", "08_res"), ("tecla", 11), ("foto", "09_graf"), ("arrastre", 100, 100, 200, 110), ("foto", "10_cursor"), ("tecla", 11), ("foto", "11_memoria"),
    ("arrastre", 100, 180, 100, 60), ("foto", "12_memoria_baja"),
    ("toque", 80, 230), ("foto", "13_menu"), ("tecla", 30), ("foto", "14_submenu"), ("tecla", 4),
    ("toque", 188, 230), ("foto", "15_guia"), ("tecla", 4), ("tecla", 36, 31), ("toque", 240, 230),
]
