# App Fluidos II v1.0: redes de tuberías, bombas, golpe de ariete y canales en la TI-Nspire CX II CAS

App en Lua, en español, para Fluidos II (hidráulica). El sistema se dibuja: tanques, tubos, bombas, turbinas, válvulas y
descargas. La app halla caudales y presiones, o el nivel, diámetro o rugosidad que cumple lo que se pide, y muestra el
procedimiento, las matrices, la línea de energía y las tablas. Es independiente de las otras apps del repositorio.

![](docs/img/01_red.png) ![](docs/img/02_incognita.png) ![](docs/img/03_perfil.png)
![](docs/img/04_gradiente.png) ![](docs/img/05_cascada.png) ![](docs/img/06_canal.png)

## Dibujo y análisis

- **Elementos:** tanque abierto o presurizado, nivel libre o chimenea, cámara rompe presión, descarga libre (con boquilla o
  sin ella), tubos con accesorios, vértices y gasto en ruta, bombas (curva, potencia o altura fija; serie, paralelo y cambio de
  velocidad), turbinas y válvulas (con pérdida, antirretorno, reductora de presión, control de caudal).
- **Fricción:** Colebrook, Swamee-Jain, Haaland, f dado, Hazen-Williams o Manning.
- **Incógnitas y condiciones:** se marca lo desconocido y se escribe lo conocido (Q, V, pérdida, H, presión, diferencia de
  niveles, razón de caudales o de diámetros), una condición por incógnita.
- **Diseño:** restricciones de presión y velocidad, diámetros comerciales con costo, escenarios guardados y comparados, y
  barrido de un dato.
- **Métodos paso a paso:** gradiente con matrices, Hardy Cross, Cornish y el procedimiento general.
- **Resultados:** colores por Q, V, pérdida, f o Re; líneas de energía y piezométrica, perfil a escala, cascada de energía, Moody
  del sistema, presión mínima, cavitación, NPSH, balance de agua y avisos.
- 10 ejemplos, biblioteca dentro del documento, deshacer y rehacer, 4 sistemas de unidades o uno combinado, tema oscuro.

## Herramientas (tecla J)

| Tema | Módulos |
|---|---|
| Tuberías | Factor de fricción y Moody; distribución de velocidades; Venturi, tobera, orificio y Pitot; orificio y vaciado |
| Transitorios | Golpe de ariete (fórmulas y método de características); chimenea de equilibrio |
| Bombeo | Línea de impulsión y diámetro económico; NPSH y semejanza |
| Abastecimiento | Población y caudales con la norma del AyA; volumen de regulación |
| Canales | Flujo uniforme y crítico; alternos, resalto y grada; perfil de flujo por tramos; vertedores y compuerta |
| Utilidades | Conversión de fórmulas; propiedades del agua |

## Teclas

| Dibujando | | Con resultados | |
|---|---|---|---|
| B / N / K / D | Tubo, nudo, tanque, descarga | Q V H F E | Caudal, velocidad, pérdida, f, Reynolds |
| M | Bomba, turbina o válvula | P | Carga o presión en los nudos |
| ENTER / A | Datos de lo seleccionado / accesorios | clic | Detalle de un tramo o nudo |
| I / C / Z | Incógnita, condición, ver la lista | L / T | Perfil / tablas |
| S / W | Seleccionar / por ventana | X / G | Procedimiento / gradiente con matrices |
| U / Y | Deshacer / rehacer | ESC | Volver a editar |
| R / O / 0 | Calcular / fórmula y agua / ejemplos | TAB | Siguiente magnitud |
| + - 5 | Acercar, alejar, encuadrar | flechas | Mover el dibujo |

Al abrir sale la misma pantalla de inicio de las otras apps (`src/ui/inicio.lua`); se cierra sola a los 5 s o con ESC.

## Límites

- Los canales se resuelven en sus módulos (CA1 a CA4), no se dibujan en el mismo lienzo que los tubos.
- Las distancias del dibujo no cuentan: valen la longitud y las cotas escritas.
- Hardy Cross y Cornish no admiten reductoras, control de caudal ni máquinas dadas por potencia; el gradiente y el
  procedimiento general sí.
- Una turbina dada por potencia puede tener dos soluciones: se da la de mayor caudal.
- El diseño con diámetros comerciales reduce un tamaño por vez: da una solución económica, no siempre la mínima.
- La presión de los nudos es γ·(H - z), sin descontar V²/2g; la de los perfiles sí lo descuenta.
- El golpe de ariete es de un tubo con tanque y válvula, sin cavitación de la columna.
- Los costos de los diámetros comerciales son solo de ejemplo: escriba los suyos.

## Compilar y probar

```bash
apt-get install -y lua5.1                    # y compilar Luna (ndless-nspire/Luna)
LUNA=/ruta/luna python3 -I tools/build.py    # build/App_Fluidos_II.tns
bash tools/run_tests.sh                      # todas las pruebas
```

`tests/test_red.lua` compara la red con EPANET 2.2 (`tools/ref_epanet.py`) y los métodos paso a paso con el motor.
`tests/test_calculo.lua` compara los módulos con soluciones exactas y cálculos aparte. `tests/test_ui.lua` recorre las
pantallas en los cuatro sistemas de unidades. Organización del código: [docs/arquitectura.md](docs/arquitectura.md).
