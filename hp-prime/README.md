# Las apps en la HP Prime (versión de prueba)

Las nueve apps de la TI-Nspire, traducidas de Lua a Python para la **HP Prime G2**. Hacen los mismos cálculos y muestran las mismas
pantallas. Todavía no se han probado en una calculadora real.

<table>
<tr>
<td width="33%" align="center"><img src="docs/img/v2.png" alt="Estructural: momento de un portal"><br><b>Estructural</b><br><a href="https://github.com/adrianix360/Apps_ing_civil_TI_NSPIRE_CX_II_CAS/raw/main/descargas/Estructural_HP_Prime.zip">Descargar</a> · <a href="../v2/README.md">Guía de la TI</a></td>
<td width="33%" align="center"><img src="docs/img/modal3d.png" alt="Modal 3D: deformada de un edificio"><br><b>Modal 3D</b><br><a href="https://github.com/adrianix360/Apps_ing_civil_TI_NSPIRE_CX_II_CAS/raw/main/descargas/Modal_3D_HP_Prime.zip">Descargar</a> · <a href="../modal3d/README.md">Guía de la TI</a></td>
<td width="33%" align="center"><img src="docs/img/porticos.png" alt="Pórticos: momento de un pórtico"><br><b>Pórticos</b><br><a href="https://github.com/adrianix360/Apps_ing_civil_TI_NSPIRE_CX_II_CAS/raw/main/descargas/Porticos_HP_Prime.zip">Descargar</a> · <a href="../porticos/README.md">Guía de la TI</a></td>
</tr>
<tr>
<td width="33%" align="center"><img src="docs/img/suelos.png" alt="Suelos: curva granulométrica"><br><b>Suelos</b><br><a href="https://github.com/adrianix360/Apps_ing_civil_TI_NSPIRE_CX_II_CAS/raw/main/descargas/Suelos_HP_Prime.zip">Descargar</a> · <a href="../suelos/README.md">Guía de la TI</a></td>
<td width="33%" align="center"><img src="docs/img/suelos2.png" alt="Suelos II: ensayo edométrico"><br><b>Suelos II</b><br><a href="https://github.com/adrianix360/Apps_ing_civil_TI_NSPIRE_CX_II_CAS/raw/main/descargas/Suelos_II_HP_Prime.zip">Descargar</a> · <a href="../suelos2/README.md">Guía de la TI</a></td>
<td width="33%" align="center"><img src="docs/img/fluidos1.png" alt="Fluidos I: compuerta inclinada"><br><b>Fluidos I</b><br><a href="https://github.com/adrianix360/Apps_ing_civil_TI_NSPIRE_CX_II_CAS/raw/main/descargas/Fluidos_I_HP_Prime.zip">Descargar</a> · <a href="../fluidos1/README.md">Guía de la TI</a></td>
</tr>
<tr>
<td width="33%" align="center"><img src="docs/img/fluidos2.png" alt="Fluidos II: red de tuberías"><br><b>Fluidos II</b><br><a href="https://github.com/adrianix360/Apps_ing_civil_TI_NSPIRE_CX_II_CAS/raw/main/descargas/Fluidos_II_HP_Prime.zip">Descargar</a> · <a href="../fluidos2/README.md">Guía de la TI</a></td>
<td width="33%" align="center"><img src="docs/img/canales.png" alt="Canales: sección en flujo uniforme"><br><b>Canales</b><br><a href="https://github.com/adrianix360/Apps_ing_civil_TI_NSPIRE_CX_II_CAS/raw/main/descargas/Canales_HP_Prime.zip">Descargar</a> · <a href="../canales/README.md">Guía de la TI</a></td>
<td width="33%" align="center"><img src="docs/img/irrigaciones.png" alt="Irrigaciones: bocatoma"><br><b>Irrigaciones</b><br><a href="https://github.com/adrianix360/Apps_ing_civil_TI_NSPIRE_CX_II_CAS/raw/main/descargas/Irrigaciones_HP_Prime.zip">Descargar</a> · <a href="../irrigaciones/README.md">Guía de la TI</a></td>
</tr>
</table>

Las capturas salen de un simulador en la computadora; la letra de la calculadora es un poco distinta.

## Instalar y usar

1. Descomprima el `.zip`. Queda una carpeta terminada en `.hpappdir`, por ejemplo `Fluidos II.hpappdir`.
2. Conecte la calculadora y abra **HP Connectivity Kit**.
3. Arrastre la carpeta completa hasta el nombre de la calculadora en esa ventana.
4. En la calculadora: `Apps` y el nombre de la app.

Cada app se instala por separado y necesita un firmware que traiga la app Python. Las teclas, qué probar y qué hacer si algo falla
están en el `LEAME.txt` que va dentro de cada `.zip`.

## Cómo está hecha

El código Lua de las apps no se toca: `construir.py` lo traduce y arma los paquetes. Al cambiar una app de la TI, basta con volver a
correrlo.

| Ruta | Contenido |
|---|---|
| `apps.py` | lo propio de cada app: nombre, módulos, pruebas y los pocos ajustes para la HP |
| `traductor.py` | lee Lua 5.1 y escribe Python para MicroPython 1.9.4, el de la HP Prime |
| `construir.py` | traduce, aplica los ajustes y arma el `.zip` |
| `base/lua_rt.py` | lo que Lua hace distinto: tablas, patrones, formatos, corrutinas |
| `base/pantalla.py` | dibujo con `hpprime`: recorte, polígonos, letra medida en la propia calculadora |
| `base/consola.py` | teclado, dedo, barra de abajo, guardado y ciclo principal |
| `perfiles/` | la barra de abajo y el manejo con el dedo de cada familia de apps |
| `leame/` | textos del `LEAME.txt` de cada app |
| `plantilla/` | archivos fijos de una app de la HP Prime, tomados de [hp-prime-kit](https://github.com/JordiRigau/hp-prime-kit) (MIT) |
| `pruebas/` | simulador de la HP Prime y pruebas |

```bash
python3 construir.py                                   # las nueve, en build/
python3 construir.py canales                           # solo una
MICROPYTHON=/ruta/micropython pruebas/correr.sh        # MicroPython 1.9.4 para Linux, lua5.1 y Pillow
```

Las pruebas corren, ya traducidas, las comprobaciones de cada app original, comparan sus instrucciones de dibujo con las de la versión
Lua y recorren cada app con teclas y toques. En el dibujo quedan diferencias de redondeo, de un píxel o de una columna un poco más ancha.

## Límites

- Sin probar en una HP Prime real ni en el emulador de HP: la velocidad, la letra y algún símbolo pueden variar.
- Pensadas para la G2. En la G1 no se ha estudiado si alcanza la memoria.
- La Estructural no trae *Comprobar CAS*, porque Python no llega al CAS de la calculadora. El resto de sus funciones sí está.
- Cada app reserva 4096 de memoria (*Heap*) y 80000 de pila (*Stack*); se cambian con `Shift` + `Plot`.
