# App Fluidos II para HP Prime (versión de prueba)

La misma [App Fluidos II](../fluidos2/README.md) de la TI-Nspire, traducida de Lua a Python para la **HP Prime G2**.
Todavía no se ha probado en una calculadora real.

[Descargar `Fluidos_II_HP_Prime.zip`](https://github.com/adrianix360/Apps_ing_civil_TI_NSPIRE_CX_II_CAS/raw/main/descargas/Fluidos_II_HP_Prime.zip)

| Red de tuberías | Hardy Cross | Perfil y líneas de energía | Factor de fricción |
|---|---|---|---|
| ![Red](docs/img/01_red.png) | ![Hardy Cross](docs/img/02_hardy_cross.png) | ![Perfil](docs/img/03_perfil.png) | ![Factor de fricción](docs/img/04_factor.png) |

Las capturas salen de un simulador en la computadora; la letra de la calculadora es un poco distinta.

## Instalar y usar

1. Descomprima el `.zip`. Queda la carpeta `Fluidos II.hpappdir`.
2. Conecte la calculadora y abra **HP Connectivity Kit**.
3. Arrastre la carpeta completa hasta el nombre de la calculadora en esa ventana.
4. En la calculadora: `Apps`, *Fluidos II*.

Necesita un firmware que traiga la app Python. Las teclas, qué probar y qué hacer si algo falla están en
[`LEAME.txt`](LEAME.txt), que también va dentro del `.zip`.

## Cómo está hecha

El código Lua de [`fluidos2/src`](../fluidos2/src) no se toca: `construir.py` lo traduce y arma el paquete. Al cambiar la app de la TI,
basta con volver a correrlo.

| Ruta | Contenido |
|---|---|
| `traductor.py` | lee Lua 5.1 y escribe Python para MicroPython 1.9.4, el de la HP Prime |
| `construir.py` | traduce, aplica los pocos ajustes propios de la HP y arma el `.zip` |
| `base/lua_rt.py` | lo que Lua hace distinto: tablas, patrones, formatos, corrutinas |
| `base/pantalla.py` | dibujo con `hpprime`: recorte, polígonos, letra medida en la propia calculadora |
| `base/consola.py` | teclado, dedo, barra de abajo, guardado y ciclo principal |
| `plantilla/` | archivos fijos de una app de la HP Prime, tomados de [hp-prime-kit](https://github.com/JordiRigau/hp-prime-kit) (MIT) |
| `pruebas/` | simulador de la HP Prime y pruebas |

```bash
python3 construir.py                                   # deja build/Fluidos_II_HP_Prime.zip
MICROPYTHON=/ruta/micropython pruebas/correr.sh        # MicroPython 1.9.4 para Linux, lua5.1 y Pillow
```

Las pruebas corren, ya traducidas, las 1217 comprobaciones de la app original (incluidas las de EPANET), comparan una por una las casi
347 000 instrucciones de dibujo con las de la versión Lua y recorren la app con teclas y toques. Las únicas diferencias son de redondeo.

## Límites

- Sin probar en una HP Prime real ni en el emulador de HP: la velocidad, la letra y algún símbolo pueden variar.
- Pensada para la G2. En la G1 no se ha estudiado si alcanza la memoria.
- La app reserva 4096 de memoria (*Heap*) y 80000 de pila (*Stack*); se cambian con `Shift` + `Plot`.
