# App Suelos II v1.0: consolidación, resistencia, empujes, taludes y cimentaciones en la TI-Nspire CX II CAS

App en Lua, en español, para los temas de Mecánica de Suelos II. Cada módulo pide los datos con un dibujo al lado, calcula y
muestra resultados, gráficos y la memoria con las fórmulas y los números sustituidos. Es independiente de las otras apps
del repositorio.

![](docs/img/01_inicio.png) ![](docs/img/02_datos.png) ![](docs/img/03_dovelas.png)
![](docs/img/04_isocronas.png) ![](docs/img/05_triaxial.png) ![](docs/img/06_memoria.png)

## Módulos

| Tema | Módulo | Qué resuelve |
|---|---|---|
| 1 Esfuerzos | ES1 | Δσz de cargas superpuestas (puntual, lineal, franja, terraplén, rectángulo, círculo, anillo, polígono) y bulbos |
| 2 Consolidación | CO1 | Ensayo edométrico: curva e-log σ', σ'p de Casagrande, Cc, Cr, av, mv |
| | CO2 | cv por log t y √t, Cα y k |
| | CO3 | Asentamiento por estratos, normalmente consolidados o preconsolidados, primario y secundario |
| | CO4 | Grado de consolidación en el tiempo, isócronas y curva U-Tv |
| | CO5 | Asentamiento inmediato: Schmertmann y método elástico |
| 3 Resistencia | RC1 a RC4 | Círculo de Mohr, corte directo, compresión no confinada, triaxial UU, CU y CD |
| | RC5 | Estado crítico (Cam-clay modificado) |
| 4 Empujes y muros | EM1 | Reposo, Rankine y Coulomb, activo y pasivo, estratos, agua, sobrecargas y sismo |
| | EM2 | Estabilidad de un muro en voladizo: volteo, deslizamiento y base |
| 5 Taludes | TA1, TA2 | Talud infinito y falla plana |
| | TA3 | Dovelas: Bishop, Fellenius y Janbu, con búsqueda del círculo crítico |
| | TA4 | Taylor y Bishop-Morgenstern |
| 6 Zapatas | CP1 | Capacidad portante por seis métodos, excentricidad y nivel freático |
| 7 Pilotes | PI1, PI2 | Pilote individual y grupo de pilotes |

## Teclas

| Tecla | Acción |
|---|---|
| ENTER o R | Calcular (en una tabla, ENTER la abre) |
| TAB | Datos, Resultados, Gráficos, Memoria |
| G / M | Ir a gráficos / a la memoria |
| izquierda, derecha | Cambiar una opción; en un gráfico, leer la curva |
| A / borrar | Agregar / quitar una fila de una tabla |
| U / T | Unidades (kN-m, t-m, kg/cm², lb-ft) / tema claro u oscuro |
| E / S / O | Volver al ejemplo / guardar caso / abrir caso |
| H | Guía; ESC vuelve y cancela un cálculo largo |

Al abrir sale la misma pantalla de inicio de las otras apps (`src/ui/inicio.lua`); se cierra sola a los 5 s o con ESC.

## Límites

- EM2 no incluye agua detrás del muro (EM1 sí calcula el empuje del agua).
- TA3 no considera el peso ni el empuje del agua libre sobre el talud.
- CO1 no corrige la curva de campo con el método de Schmertmann.
- CO5: el factor de profundidad de Fox se escribe a mano.
- CP1 usa las fórmulas publicadas, que tienen saltos (por ejemplo en Df/B = 1); el gráfico contra B los muestra.

## Compilar y probar

```bash
apt-get install -y lua5.1                    # y compilar Luna (ndless-nspire/Luna)
LUNA=/ruta/luna python3 -I tools/build.py    # build/App_Suelos_II.tns
bash tools/run_tests.sh                      # todas las pruebas
```

`tests/test_calculo.lua` compara con valores de libro (Das, Taylor), un problema de taludes de ACADS y un cálculo
independiente en Python (`tools/ref_python.py`). `tests/test_ui.lua` recorre todas las pantallas en los cuatro sistemas de
unidades. Organización del código: [docs/arquitectura.md](docs/arquitectura.md).
