# Pendientes de App Fluidos I

## Probar en la calculadora real (Adrián)
1. Abrir `App_Fluidos_I.tns`, ver la pantalla de inicio y cerrarla con ESC.
2. Superficies planas, Compuerta inclinada: E, primer ejemplo, y recorrer las cuatro pestañas con TAB.
3. En la Figura, acercar con + y mover con las flechas. Revisar que los textos se lean bien.
4. En Datos, poner el cursor en Hallar, elegir la profundidad y escribir una fuerza. Ver cuánto tarda en resolver.
5. Superficies curvas, Cuarto de círculo: elegir el radio como incógnita. Es de los cálculos más pesados.
6. Pulsar U sobre un dato y cambiarle la unidad; luego cambiar las de todo el módulo.
7. Pulsar I para ver el informe, guardar el documento, cerrarlo y volver a abrirlo.

## Decisiones que tomó Claude (se pueden cambiar)
- Nombre "App Fluidos I" y carpeta `fluidos1/`.
- Al iniciar trabaja en kN y m.
- g = 9.81 m/s² (32.2 pie/s² en inglés) y agua de 9.81 kN/m³, 1000 kgf/m³ o 62.4 lb/pie³. Por ese redondeo, un mismo
  problema puede variar alrededor de 0.1 % entre sistemas.
- Hay módulos que la app de referencia no trae por separado, como la prensa hidráulica, la continuidad en un nudo y la
  rueda Pelton.

## Límites conocidos
- La incógnita se busca por tanteo numérico, no despejando la fórmula. La memoria muestra la comprobación con el valor hallado.
- En las tablas (cadena manométrica, capas, ramales) la unidad es la del sistema; no se cambia celda por celda.
- Propiedades del fluido y Compresibilidad y gases no tienen figura.
- Las pérdidas en tuberías se escriben como dato: Darcy, Hazen-Williams y redes corresponden a Fluidos II.
- La app va solo en español.
