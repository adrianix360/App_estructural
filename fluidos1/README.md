# App Fluidos I v1.0: mecánica de fluidos en la TI-Nspire CX II CAS

App en Lua, en español, para los cálculos de Mecánica de Fluidos I: propiedades, manometría, fuerzas sobre superficies,
flotación, equilibrio relativo, Bernoulli y cantidad de movimiento, con figura a escala y procedimiento completo. Es
independiente de las demás apps del repositorio.

![](docs/img/01_inicio.png) ![](docs/img/02_compuerta.png) ![](docs/img/03_curva.png)
![](docs/img/04_memoria.png) ![](docs/img/05_presa.png) ![](docs/img/06_energia.png)

## Los 40 módulos

| Tema | Módulos |
|---|---|
| Propiedades | propiedades del fluido, esfuerzo cortante y perfil, placa sobre película, eje en cojinete, viscosímetros, capilaridad y tensión superficial, compresibilidad y gases |
| Manometría | tanque con capas, cadena manométrica, tubo en U con volumen añadido, manómetro inclinado, prensa hidráulica |
| Superficies planas | pared vertical con capas, compuerta inclinada (8 formas), fondo o escotilla |
| Superficies curvas | cuarto de círculo, semicilindro, compuerta radial, prisma y esfera entre compartimentos |
| Compuertas | plana articulada, curva articulada, en L |
| Presas | presa de gravedad (volteo, deslizamiento, subpresión, base) |
| Flotación | cuerpo flotante con GM, peso aparente, tapón cónico |
| Equilibrio relativo | tanque con aceleración, cilindro en rotación |
| Bernoulli | continuidad, ecuación de la energía, venturímetro, Pitot, orificios, vaciado de tanques |
| Cantidad de movimiento | codo o reducción, bifurcación en Y, chorro contra una placa, álabe curvo, rueda Pelton |

- Cada módulo tiene cuatro pestañas: **Datos, Resultados, Figura y Memoria** (fórmula, sustitución y resultado). El estado
  dice RESUELTO, FALTA DATO (y cuál) o INCOMPATIBLE (y por qué).
- **Hallar**: casi cualquier dato puede ser la incógnita. Se elige en la segunda fila, se escribe el resultado conocido y
  la app busca el valor; si hay más de una solución, lo avisa.
- **Unidades**: SI en kN o en N, técnico (kgf) e inglés (lb, pie). Además, cada dato se puede escribir en su propia
  unidad (tecla U sobre el dato).
- **Figura** a escala con los datos escritos; se acerca con + y −. Si faltan datos, sale una de guía.
- 129 ejemplos resueltos. Todo se guarda con el documento.

Al abrir sale una pantalla de inicio con el nombre, el autor y el logo de Claude. Se cierra sola a los 5 s o con ESC.

## Teclas

| Tecla | Qué hace |
|---|---|
| Flechas, ENTER, ESC | moverse, aceptar, volver |
| TAB | siguiente pestaña |
| E / U / X | ejemplos / unidad del dato o de todo el módulo / borrar datos |
| I / O / H | informe / opciones / ayuda |
| En Figura | + y − acercan, las flechas la mueven; arriba y abajo cambian de gráfico |

En los datos se pueden escribir operaciones, por ejemplo `18.5/9.81`.

## Límites

- La incógnita se busca por tanteo numérico, no despejando la fórmula. La memoria muestra la comprobación con el valor hallado.
- En las tablas (cadena manométrica, capas, ramales) la unidad es la del sistema; no se cambia celda por celda.
- Propiedades del fluido y Compresibilidad y gases no tienen figura.
- Las pérdidas en tuberías se escriben como dato: Darcy, Hazen-Williams y redes corresponden a Fluidos II.

## Compilar y probar

```bash
apt-get install -y lua5.1                    # y compilar Luna (ndless-nspire/Luna)
LUNA=/ruta/luna python3 -I tools/build.py    # build/App_Fluidos_I.tns
bash tools/run_tests.sh                      # todas las pruebas
```

`tests/test_nucleo.lua` compara con casos conocidos e integraciones independientes, repite cada ejemplo en los sistemas de
unidades y recupera cada incógnita; `tests/test_ui.lua` recorre todas las pantallas.
Organización del código: [docs/arquitectura.md](docs/arquitectura.md).
