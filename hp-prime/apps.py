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
AYUDA_TALLER = ("ui.herramientas", 'H.AYUDA = {', "H.AYUDA = { " + ALFA + ', "",')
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
    "porticos": {
        "nombre": "Pórticos", "perfil": "taller",
        "pruebas": ("test_nucleo", "test_ref", "test_inicio", "test_ui"), "apoyo": ("util", "casos"),
        "ajustes": (DIALOGO,),
        "textos": (("ui.herramientas", ". Guarde también el documento (ctrl S)", ""), AYUDA_TALLER),
        "lazos": {("core.expr", "v"): "guarda"},
    },
    "modal3d": {
        "nombre": "Modal 3D", "perfil": "taller",
        "pruebas": ("test_nucleo", "test_norma", "test_sismo", "test_ref", "test_inicio", "test_ui"), "apoyo": ("util", "casos"),
        "ajustes": (DIALOGO,),
        "textos": (("ui.herramientas", ". Guarde también el documento (ctrl S)", ""), AYUDA_TALLER,
                   ("ui.paneles", "Defina en este problema las listas t y sa, del mismo tamaño (T en segundos, Sa en g).", "Guarde en la calculadora la lista L1 con T en segundos y la L2 con Sa en g, del mismo tamaño."),
                   ("ui.paneles", "No hay una lista ag en este problema", "Falta la lista L1 con el registro"),
                   ("ui.paneles", '"Leer la lista ag..."', '"Leer la lista L1..."'), ("ui.paneles", "La lista ag tiene", "La lista L1 tiene"),
                   ("ui.paneles", 'nom = "lista ag"', 'nom = "lista L1"'), ("ui.paneles", "Leer de listas t y sa", "Leer de listas L1 y L2"),
                   ("ui.paneles", "numéricas y t creciente", "numéricas y T creciente")),
    },
    "v2": {
        "nombre": "Estructural", "perfil": "v2",
        "pruebas": (
             "test_apoyos", "test_aprvert", "test_areamom", "test_buscar", "test_cargas", "test_castdef",
             "test_castigliano", "test_conjugada", "test_cortante", "test_cross", "test_dobleint", "test_energia",
             "test_estab", "test_fuerzas", "test_grilla", "test_henneberg", "test_holgura", "test_influencia",
             "test_inicio", "test_kani", "test_letras", "test_macaulay", "test_memoria", "test_nudos",
             "test_nudoscer", "test_pendiente", "test_plantillas", "test_portal", "test_propiedades", "test_ref",
             "test_resultados", "test_rigidez", "test_ritter", "test_seccion", "test_solver", "test_takabeya", "test_tema",
             "test_timoshenko", "test_tresmom", "test_ui", "test_unidades", "test_variable", "test_viga", "test_virtual",
             "test_voladizo",
        ),
        # Lua va byte por byte y ahí no reconoce el "·": sin esto, Python toma por unidades la fuerza N7 de "0.8·N7" y la m de "m·θ"
        "en_pruebas": (("test_unidades", "[ ·/%[])([%a°²³4]+)", "[ /%[])([%a°²³4·]+)"),),
        "apoyo": ("casos_cercha", "casos_nudos", "casos_portico"),
        "ajustes": (
            DIALOGO, ("core.plantillas", 'val:sub(1, 3) == ', 'val:sub(1, 1) == '),
            # en Python una tabla no sirve de índice: clave(t) da su identidad
            ("metodos.letras", "val[c.obj] = val[c.obj] or {}", "local k = clave(c.obj); val[k] = val[k] or {}"),
            ("metodos.letras", "val[c.obj][c.campo]", "val[k][c.campo]"), ("metodos.letras", "val[n.carga]", "val[clave(n.carga)]"),
            ("metodos.letras", "val[c] or {}", "val[clave(c)] or {}"),
            ("metodos.macaulay", "mag[u] = u.c + f.c, mag[u] + abs(f.c)", "mag[clave(u)] = u.c + f.c, mag[clave(u)] + abs(f.c)"),
            ("metodos.macaulay", "mag[u] = u, abs(f.c)", "mag[clave(u)] = u, abs(f.c)"), ("metodos.macaulay", "mag[t]", "mag[clave(t)]"),
        ),
        "textos": (("ui.herramientas", 'local AYUDA = {', "local AYUDA = { " + ALFA + ', "",'),
                   ("ui.herramientas", '  "  CAS (x): resuelve con la calculadora el",\n  "  sistema del método y lo compara.",\n', ""),),
        "lazos": {("core.variable", v): "libre" for v in ("sA", "sF", "sI", "sh")},
    },
}
