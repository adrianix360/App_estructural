# App Pórticos v1.0.1: pórticos, vigas y armaduras planas en la TI-Nspire CX II CAS

App en Lua, en español, para dibujar estructuras planas con el touchpad, calcularlas por el método de la rigidez y ver el
procedimiento completo. Es independiente de la App Estructural (`v2/`) y de la App Modal 3D (`modal3d/`).

![](docs/img/01_portico.png) ![](docs/img/02_momento.png) ![](docs/img/03_ejercicio.png)
![](docs/img/04_barra.png) ![](docs/img/05_rigidez.png) ![](docs/img/06_carga_movil.png)

## Qué hace

- **Modelo**: barras y bielas sobre una rejilla de ejes; apoyos de todo tipo (también inclinados), resortes a tierra y
  entre nudos, asentamientos, rótulas, liberaciones de N, V o M, extremos semirrígidos, brazos rígidos y barras
  inextensibles. Materiales y secciones propias (rectangular, circular, tubo, I, T, L, C, cajón o por datos).
- **Plantillas**: pórtico, viga continua, armadura (Pratt, Howe, Warren), nave, puente, viga con tirantes y un ejercicio
  que usa casi todo.
- **Cargas** por caso: en nudos (Fx, Fy, M o P con ángulo) y en barras: uniforme, trapezoidal parcial, puntual, momento,
  parábola, seno, coseno, exponencial, polinomio o f(x) escrita, temperatura, error de fabricación y peso propio.
- **Resultados**: deformada animada, N, V, M, reacciones, tablas, y por barra: diagramas con lector, puntos notables
  (ceros y extremos), ecuaciones N(x), V(x), M(x), θ(x), Δ(x) por tramo y tabulador.
- **Método paso a paso**: grado de hiperestaticidad, GDL, k', T, k global, ensamblaje, partición, cargas equivalentes,
  desplazamientos, fuerzas de extremo, reacciones, diagramas, ecuaciones y equilibrio, con los números del modelo.
- **Puentes**: líneas de influencia de reacciones, N, V y M; posición más desfavorable de HL-93 o de un tren propio, con
  desglose; envolvente móvil.
- **Combinaciones** de Costa Rica 2010 y ASCE 7-22 generadas por el tipo de cada caso, y su envolvente.
- **Segundo orden**: P-Delta y factor de carga crítica. Deformación por cortante opcional.

Al abrir sale una pantalla de inicio con el nombre, el autor y el logo de Claude. Se cierra sola a los 5 s o con ESC
(`src/ui/inicio.lua`, igual en las tres apps).

## Teclas

| Dibujar | | Resultados | |
|---|---|---|---|
| B / K / J / A | barra / biela / nudo / coordenadas exactas | R | calcular |
| S / W | seleccionar / ventana | D, N, V, M, F | deformada, diagramas, reacciones |
| P / C / Q / L | apoyo / carga / sección / extremos | T / G | tablas / método paso a paso |
| U / Y / supr | deshacer / rehacer / borrar | I / O | línea de influencia / carga móvil |
| TAB | caso que se carga | TAB, espacio, * y / | siguiente caso, animar, escala |

Con resultados a la vista, un clic en una barra o un nudo abre su detalle. ESC vuelve a dibujar y cancela un cálculo
largo. La guía está en la app (tecla H).

## Signos

N + tracción, V = dM/dx, M + tracciona la cara inferior de las vigas. En columnas, M + tracciona la cara izquierda, como el
M3 de SAP2000; en Analizar, Opciones se puede cambiar al signo de libro. M se dibuja siempre del lado traccionado.

## Límites

- Las cargas funcionales se aproximan por tramos de quinto grado; al dividir una barra que las tiene, pasan a trapecios
  cortos que conservan la resultante.
- P-Delta usa la rigidez geométrica: con axiales cercanos al pandeo conviene dividir las barras (Dibujar, Dividir).
- Máximo 10 casos de carga.
- No hay barras curvas ni de sección variable.
- La carga móvil no se combina con las demás cargas en una sola envolvente. El único camión de norma es HL-93; los demás se
  escriben como tren propio.
- Solo analiza: no diseña los elementos.

## Compilar y probar

```bash
apt-get install -y lua5.1                    # y compilar Luna (ndless-nspire/Luna)
LUNA=/ruta/luna python3 -I tools/build.py    # build/App_Porticos.tns
bash tools/run_tests.sh                      # todas las pruebas
```

`tests/ref/*.json` guarda desplazamientos de OpenSees de ocho estructuras (`tools/ref_opensees.py`, requiere
`openseespy`). La diferencia máxima es 2e-4, o 1e-3 con deformación por cortante. Organización del código:
[docs/arquitectura.md](docs/arquitectura.md).
