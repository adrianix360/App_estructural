"""Qué apps se traducen para la HP Prime y qué cambia en cada una.

carpeta de la app en el repositorio: nombre, perfil (botones y dedo, en perfiles/), pruebas que se traducen
y, si hace falta: apoyo (otros archivos de las pruebas), ajustes, textos y lazos.
  ajustes: cambios al código Lua antes de traducir: (módulo, texto, reemplazo). Cada texto debe aparecer una vez.
  textos:  textos propios de la TI. En las pruebas quedan como están, porque se comparan con la original.
  lazos:   (módulo, variable) que una función de un lazo comparte: "guarda" su valor de esa vuelta, o "libre" si la
           función no se usa después de esa vuelta.
"""
# una letra de varios bytes (π, √) mide 1 en Python: se reconoce por su código
DIALOGO = ("ui.dialogo", "(#c > 1 or c:byte() >= 32)", "(c:byte() >= 32)")
HOJA = ("ui.app", '(#c > 1 or c:find("[%d%.,', '(c:byte() > 127 or c:find("[%d%.,')
ALFA = '"Letras: pulse ALPHA y luego la tecla que", "   la lleva impresa. También puede tocar", "   los botones de la pantalla."'
ALFA_FICHAS = 'p("Letras: pulse ALPHA y luego la tecla que la lleva impresa, o use el botón Menú"); '
CASO = ("ui.app", "Caso guardado. Guarde el documento (ctrl S) para conservarlo.", "Caso guardado.")
PRUEBA = ", versión de prueba para HP Prime."

APPS = {
    "fluidos2": {
        "nombre": "Fluidos II", "perfil": "redes",
        "pruebas": ("test_red", "test_calculo", "test_inicio", "test_ui"), "apoyo": ("util", "ref/epanet"),
        "ajustes": (HOJA, DIALOGO),
        "textos": (
            ("ui.herramientas", "Sistema guardado. Guarde el documento (ctrl S) para conservarlo.", "Sistema guardado en la biblioteca."),
            CASO,
            ("ui.app", " v1.0. Hidráulica de tuberías y canales para TI-Nspire CX II CAS.", PRUEBA + " Hidráulica de tuberías y canales."),
            ("ui.herramientas", '"1. Dibuje: B tubo,', ALFA + ', "1. Dibuje: B tubo,'),
        ),
    },
    "suelos": {
        "nombre": "Suelos", "perfil": "fichas",
        "pruebas": ("test_nucleo", "test_inicio", "test_ui"), "apoyo": ("util",),
        "ajustes": (DIALOGO,),
        "textos": (("ui.app", 'p("Letras: E ejemplo', ALFA_FICHAS + 'p("Letras: E ejemplo'),),
    },
    "suelos2": {
        "nombre": "Suelos II", "perfil": "hoja",
        "pruebas": ("test_calculo", "test_inicio", "test_ui"), "apoyo": ("util", "ref/ref"),
        "ajustes": (HOJA, DIALOGO),
        "textos": (CASO, ("ui.app", " v1.0. Mecánica de Suelos II para TI-Nspire CX II CAS.", PRUEBA + " Mecánica de Suelos II."),
                   ("ui.app", '{ "Cada módulo abre con un ejemplo resuelto."', "{ " + ALFA + ', "Cada módulo abre con un ejemplo resuelto."')),
    },
    "fluidos1": {
        "nombre": "Fluidos I", "perfil": "fichas",
        "pruebas": ("test_nucleo", "test_inicio", "test_ui"), "apoyo": ("util",),
        "ajustes": (DIALOGO,),
        "textos": (("ui.app", 'p("Letras: E ejemplo', ALFA_FICHAS + 'p("Letras: E ejemplo'),),
    },
    "canales": {
        "nombre": "Canales", "perfil": "hoja",
        "pruebas": ("test_calculo", "test_inicio", "test_ui"), "apoyo": ("util", "ref/ref"),
        "ajustes": (HOJA, DIALOGO),
        "textos": (CASO, ("ui.app", " v1.0. Hidráulica de canales para TI-Nspire CX II CAS.", PRUEBA + " Hidráulica de canales."),
                   ("ui.app", '{ "Cada módulo abre con un ejemplo resuelto."', "{ " + ALFA + ', "Cada módulo abre con un ejemplo resuelto."')),
    },
    "irrigaciones": {
        "nombre": "Irrigaciones", "perfil": "fichas",
        "pruebas": ("test_calculo", "test_inicio", "test_ui"), "apoyo": ("util",),
        "ajustes": (DIALOGO,),
        "textos": (("ui.app", 'p("Letras: E ejemplo', ALFA_FICHAS + 'p("Letras: E ejemplo'),),
    },
}
