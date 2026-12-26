# App Irrigaciones v1.0: agua para riego, riego en parcela y obras de captación y conducción en la TI-Nspire CX II CAS

App en Lua, en español, para el curso y el diseño preliminar de obras de riego. Cada módulo abre con un ejemplo resuelto,
pide los datos y muestra resultados con sus comprobaciones, gráficos o dibujos a escala y la memoria con las fórmulas y los
números sustituidos. Es independiente de las otras apps del repositorio.

![](docs/img/01_inicio.png) ![](docs/img/02_datos.png) ![](docs/img/03_bocatoma.png)
![](docs/img/04_aspersion.png) ![](docs/img/05_sifon.png) ![](docs/img/06_memoria.png)

## Módulos

| Tema | Módulo | Qué resuelve |
|---|---|---|
| 1 Agua para riego | AG1 | ETo mensual con Penman-Monteith FAO 56 o Hargreaves |
| | AG2 | Kc por etapas de 25 cultivos y Kc de cada mes |
| | AG3 | Demanda: cédula de cultivo, lluvia efectiva, eficiencias, módulo de riego y caudal de diseño |
| | AG4 | Balance de oferta y demanda, área regable, curva masa y volumen del embalse |
| 2 Riego en parcela | PA1 | Agua disponible en el suelo, lámina, frecuencia y tiempo de riego |
| | PA2 | Surcos y melgas: infiltración, avance, longitud, caudal y eficiencia |
| | PA3 | Aspersión: intensidad, turnos, lateral, principal y bomba |
| | PA4 | Goteo: necesidades, emisores, tolerancia, lateral y terciaria |
| 3 Captación | CA1 | Bocatoma de barraje fijo: ventana, barraje, resalto, poza, filtración y enrocado |
| | CA2 | Estabilidad del barraje: vuelco, deslizamiento, tercio central y presión |
| | CA3 | Desarenador de lavado intermitente |
| 4 Conducción | CO1, CO2, CO3 | Caída vertical, gradas y rápida con poza |
| | CO4, CO5, CO6 | Alcantarilla, sifón invertido y acueducto |
| 5 Distribución | DI1 | Aliviadero lateral |
| | DI2, DI3, DI4 | Toma lateral con tubo, partidor proporcional y toma parcelaria |

**Proyecto** reúne los módulos con datos propios y arma un informe. Con T, un módulo toma los resultados de otro: por
ejemplo, la demanda toma ETo y Kc, y la estabilidad toma el barraje de la bocatoma.

## Teclas

| Tecla | Acción |
|---|---|
| ENTER | Aceptar y pasar al siguiente dato (abre las listas largas) |
| TAB | Datos, Resultados, Gráfico, Memoria |
| Flechas | Moverse; izquierda y derecha cambian una opción; en un gráfico, leer la curva o cambiar de gráfico |
| + y − | Acercar o alejar un gráfico |
| E / T / X | Ejemplos / traer datos de otro módulo / borrar los datos |
| I / O / H | Informe / opciones / ayuda; ESC vuelve |

Los datos aceptan operaciones, como `18.5/3.6`. Los que tienen * son obligatorios; los demás pueden quedar vacíos.
Al abrir sale la misma pantalla de inicio de las otras apps (`src/ui/inicio.lua`); se cierra sola a los 5 s o con ESC.

## Límites

- Es para diseño preliminar: no diseña el acero ni revisa el concreto de las obras.
- El desarenador es de lavado intermitente; no hay de lavado continuo.
- El aliviadero lateral supone energía constante a lo largo de la cresta y solo resuelve flujo subcrítico.
- Los Kc de la tabla son los generales de FAO 56, sin ajuste por viento y humedad del sitio.
- Compare con su libro o profesor estas fórmulas, que no se cotejaron con una fuente: coeficiente de Rehbock para la cresta redondeada,
  sumergencia mínima del sifón (Polikov y Krochin), límite entre flujo escalonado y rasante en las gradas, detalles del USBR para la
  toma con tubo y velocidades de sedimentación de Arkhangelski en el desarenador.

## Compilar y probar

```bash
apt-get install -y lua5.1                    # y compilar Luna (ndless-nspire/Luna)
LUNA=/ruta/luna python3 -I tools/build.py    # build/App_Irrigaciones.tns
bash tools/run_tests.sh                      # todas las pruebas
```

`tests/test_calculo.lua` compara con ejemplos de FAO 56, ejercicios publicados de bocatoma, caída, goteo, surcos y toma, la
solución exacta de De Marchi y balances de energía y de fuerzas. `tests/test_ui.lua` recorre todas las pantallas y ejemplos.
Organización del código: [docs/arquitectura.md](docs/arquitectura.md).
