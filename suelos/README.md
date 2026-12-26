# App Suelos v1.0: mecánica de suelos en la TI-Nspire CX II CAS

App en Lua, en español, para los cálculos de Mecánica de Suelos I: laboratorio, clasificación, compactación, agua y
esfuerzos, con el procedimiento completo. Es independiente de las demás apps del repositorio.

![](docs/img/01_inicio.png) ![](docs/img/02_fases.png) ![](docs/img/03_curva.png)
![](docs/img/04_proctor.png) ![](docs/img/05_memoria.png) ![](docs/img/06_esfuerzos.png)

## Los 25 módulos

| Familia | Módulos |
|---|---|
| Fases del suelo | contenido de humedad, Gs con picnómetro, relaciones de fases, peso volumétrico con parafina, agua a añadir o retirar, compacidad relativa |
| Granulometría | tamizado y curva (D10, D30, D60, Cu, Cc, módulo de finura, franja), mezcla de 2 o 3 materiales |
| Plasticidad | límites de Atterberg y carta de plasticidad, límite de contracción |
| Clasificación | SUCS (ASTM D2487), AASHTO (M 145) con índice de grupo |
| Compactación | Proctor, cono de arena, corrección por sobretamaño (ASTM D4718), movimiento de tierras, bancos de préstamo |
| Agua en suelos | capilaridad, permeámetros, permeabilidad empírica, flujo por estratos, sifonamiento, red de flujo |
| Esfuerzos | perfil σ, u y σ' (capilaridad, artesiano, condición final), levantamiento de fondo |

- Cada módulo tiene cuatro pestañas: **Datos, Resultados, Gráfico y Memoria** (fórmula, sustitución con sus números y
  resultado). El estado dice RESUELTO, FALTA DATO (y cuál) o INCOMPATIBLE (y por qué).
- **Relaciones de fases** acepta cualquier combinación de datos. Si no alcanza, dice con cuál dato se resuelve.
- **Franjas**: CR-2020 (tablas 703-01, 703-03, 703-06, 703-07, 703-21 y 703-22), ASTM C33 y una propia.
- **Unidades**: g y cm³; kN y m³; kg y m³; toneladas; lb y ft³. Al cambiar, los datos se convierten.
- **Laboratorio**: reúne los ensayos de una muestra en un solo informe. SUCS, AASHTO y el cono de arena pueden traer
  los datos de los ensayos ya resueltos (T).
- Todo se guarda con el documento.

Al abrir sale una pantalla de inicio con el nombre, el autor y el logo de Claude. Se cierra sola a los 5 s o con ESC.

## Teclas

| Tecla | Qué hace |
|---|---|
| Flechas, ENTER, ESC | moverse, aceptar, volver |
| TAB | siguiente pestaña |
| E / U / T / X | ejemplos / unidades / traer datos / borrar datos |
| I / O / H | informe / opciones / ayuda |
| En Gráfico | izquierda y derecha leen la curva, + y − acercan, arriba y abajo cambian de gráfico |

En los datos se pueden escribir operaciones, por ejemplo `18.5/9.81`.

## Límites

- La red de flujo no se dibuja: se escriben Nf, Nd y las caídas en cada punto.
- La subpresión se integra por trapecios entre los puntos escritos.
- No incluye el ensayo de hidrómetro (sedimentación).

## Compilar y probar

```bash
apt-get install -y lua5.1                    # y compilar Luna (ndless-nspire/Luna)
LUNA=/ruta/luna python3 -I tools/build.py    # build/App_Suelos.tns
bash tools/run_tests.sh                      # todas las pruebas
```

`tests/test_nucleo.lua` compara con soluciones cerradas y casos conocidos; `tests/test_ui.lua` recorre todas las pantallas.
Organización del código: [docs/arquitectura.md](docs/arquitectura.md).
