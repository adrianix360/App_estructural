# App Estructural v2.8.1

App nueva para la TI-Nspire CX II CAS, en desarrollo. Parte de Estructural v1.1, que sigue intacta en la raíz del repositorio.

![](docs/img/01_estructura.png) ![](docs/img/02_momento.png) ![](docs/img/03_cross.png)
![](docs/img/04_influencia.png) ![](docs/img/05_letras.png) ![](docs/img/06_oscuro.png)

| | |
|---|---|
| `src/core/` | cálculo numérico (rigidez, esfuerzos, polinomios) |
| `src/metodos/` | métodos paso a paso; un archivo por método |
| `src/ui/` | interfaz |
| `PENDIENTES.md` | lo hecho y las pruebas que quedan en la calculadora |
| `docs/memoria.md` | cómo se agrega un método |
| `docs/arquitectura.md` | núcleo, signos y formato del modelo (heredado de la v1.1) |

## Usar

Pase `App_Estructural_v2.tns` a la calculadora con TI-Nspire Computer Link. Las teclas son las de la v1.1, más:

| Tecla | Acción |
|---|---|
| `1` `2` `3` | Estructura, Diagramas, Memoria |
| flechas | en Memoria: arriba/abajo desplazan, izquierda/derecha cambian de capítulo |
| `i` o `enter` | en Memoria: índice |
| `tab` | en Memoria: elegir el método (rigidez, fuerzas, pendiente-deflexión, Cross…) |
| `o` | en Memoria: opciones del método, como las redundantes |
| `x` | en Memoria: comprobar el sistema del método con el CAS (hasta 12 incógnitas) |

Al abrir sale una pantalla de inicio con el nombre, el autor y el logo de Claude. Se cierra sola a los 5 s o con ESC
(`src/ui/inicio.lua`, igual en las tres apps).

## Generar y probar

```
python -I tools/build.py       # build/App_Estructural_v2.tns (necesita luac 5.1 y Luna)
bash tools/run_tests.sh        # todas las pruebas, con la API de la calculadora simulada
```
Se buscan las herramientas en las variables `LUA`, `LUAC` y `LUNA`, en `C:\dev\tools` y en el PATH.

Autor: Adrián Castro Ramírez.
