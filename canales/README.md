# App Canales v1.0: hidráulica de canales en la TI-Nspire CX II CAS

App en Lua, en español. Se elige el módulo y la sección, se escriben los datos con un dibujo al lado, y la app da
resultados, gráficos y la memoria con las fórmulas. Es independiente de las otras apps del repositorio.

![](docs/img/01_inicio.png) ![](docs/img/02_galeria.png) ![](docs/img/03_datos.png)
![](docs/img/04_energia.png) ![](docs/img/05_resalto.png) ![](docs/img/06_memoria.png)

**15 secciones:** rectangular, trapezoidal, triangular, parabólica, semicircular, canal en U, circular, circular con
sedimento, elipse, herradura, ovoide 3x2, tres bóvedas y natural por puntos (con tramos en arco, n por tramo y bancos).

## Módulos

| Tema | Módulo | Qué resuelve |
|---|---|---|
| 1 Flujo uniforme | SU1 | Propiedades de la sección |
| | SU2 | Tirante normal, caudal, n o C, pendiente o fondo, por Manning o Chézy |
| | SU3 | Rugosidad compuesta |
| 2 Energía y resalto | EN1 | Tirante crítico (varios si hay bancos, con α(y) o β(y)), caudal y pendiente críticos |
| | EN2, EN3 | Tirantes alternos y curva E(y); conjugados y curva M(y) |
| | EN4 | Resalto: conjugado, longitud, tipo, pérdida y eficiencia |
| | EN5 | Escalón y contracción |
| 3 Diseño | DI1 | Máxima eficiencia, mínima infiltración, relación b/y o velocidad dada |
| | DI2 | Revisión: velocidad, cortante, bordo libre y capacidad |
| 4 Flujo variado | FG1 a FG6 | Clasificación, paso estándar, paso directo, integración gráfica, Bakhmeteff-Chow y Bresse |
| 5 Obras | OB1 | Compuertas libres y ahogadas, fuerza, orificios |
| | OB2 | Resalto entre dos controles |
| | OB3, OB4, OB5 | Rápida (Runge-Kutta), cuencos USBR III, IV y SAF, caída vertical de Rand |
| 6 Aforos | AF1 a AF4 | Vertederos, Parshall, velocidad-área, conducción y sifón |
| 7 Laboratorio | LA1 | Semejanza de Froude |

## Teclas

| Tecla | Acción |
|---|---|
| R o ENTER | Calcular (en Sección, ENTER abre la galería; en una tabla, la abre) |
| TAB | Datos, Resultados, Gráficos, Memoria |
| E | Ejemplos resueltos del módulo; en la pantalla de inicio, todos |
| V | Tabla de valores de n o de rugosidad |
| C | Traer la sección y el flujo del último módulo calculado |
| izquierda, derecha | Cambiar una opción; en un gráfico, leer la curva |
| A / borrar | Agregar / quitar una fila de una tabla |
| U / T | Unidades (SI, laboratorio en cm y L/s, inglesas) / tema claro u oscuro |
| S / O | Guardar caso / abrir caso |
| H | Guía; ESC vuelve y cancela un cálculo largo |

## Límites

- Parshall sumergida: avisa, pero no corrige el caudal.
- Bakhmeteff usa los exponentes en el tirante medio, como en los libros; en tramos largos se aparta cerca de 1 a 2 % del
  valor exacto. Paso directo e integración gráfica con pocos tramos también se apartan cerca del tirante normal: el
  resultado incluye la longitud con 200 tramos para comparar.
- OB2 supone fondo de pendiente única entre los dos controles.
- Los perfiles en secciones con varios tirantes críticos usan el más alto si el control está sobre el más bajo.
- La rápida no calcula aireación ni ondas rodantes.
- El tipo III usa LB = 2.7·y2 en todo el rango de Froude (HEC-14 lo lee de una figura).

## Compilar y probar

```bash
apt-get install -y lua5.1                    # y compilar Luna (ndless-nspire/Luna)
LUNA=/ruta/luna python3 -I tools/build.py    # build/App_Canales.tns
bash tools/run_tests.sh                      # todas las pruebas
```

`tests/test_calculo.lua` compara con valores publicados, soluciones exactas y un cálculo independiente en Python
(`tools/ref_python.py`: polígonos finos y ecuaciones diferenciales). `tests/test_ui.lua` recorre todas las pantallas, todos
los ejemplos en los tres sistemas de unidades y todas las opciones. Organización del código:
[docs/arquitectura.md](docs/arquitectura.md).

Fuentes de coeficientes: USBR *Water Measurement Manual* 8-10 (Parshall), FHWA HEC-14 cap. 8 (cuencos), Rand 1955 (caída).
