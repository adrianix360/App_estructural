# Modelado (grupo F): diseño

Regla general: los 26 métodos, el solver y los diagramas solo conocen el modelo básico de `arquitectura.md §4`. Lo nuevo se traduce a ese modelo, no se programa 26 veces.

- **Generadores** (plantillas, arcos, sección variable): crean nodos y barras básicas al confirmar. Lo creado se edita como cualquier otra barra.
- **Datos ricos** (cargas inclinadas o por proyección, rodillo inclinado, error de fabricación): quedan guardados en el modelo tal como los escribió la persona, y `ED.calculo(m)` devuelve la
  versión básica, que es la que reciben `S.resolver`, los métodos y los diagramas. Es la misma tabla `m` si no hay nada que traducir. Las barras y nodos conservan su número; lo que se agrega va al final.
- Todo cambio es una sola acción de deshacer (`ED.hacer`), se guarda en la biblioteca y los modelos viejos se abren igual.

## 1. Plantillas (`src/ui/plantillas.lua`, geometría en `src/core/plantillas.lua`)

- `T.lista = { {id, nombre, campos = {...}} }` y `T.generar(id, valores, props) -> modelo | nil, motivo`. Sin interfaz en `core`.
- **Viga**: luces como lista ("5, 6, 5"), apoyo inicial, interiores y final, voladizos a cada lado. **Pórtico**: luces de vanos y alturas de pisos como listas, base empotrada o articulada.
  **Cercha** Pratt, Howe, Warren (con y sin montantes): luz, altura, número de paneles; cordón superior plano o a dos aguas para Pratt y Howe; apoyos fijo y rodillo. **Arco**: circular (luz y flecha) o parabólico,
  número de tramos rectos (8 por omisión, 2 a 16), empotrado, biarticulado o triarticulado (rótula en la clave). Se dice que el arco es una poligonal y cuánto cambia con más tramos.
- Carga opcional: uniforme en vigas, en el cordón cargado como nodales, o por proyección en el arco; 0 = sin carga.
- Tope: `R.MAX_NODOS` del solver en vivo; con más, se avisa antes de crear.
- **Vista previa** dentro del diálogo, que se redibuja al cambiar cada campo; si los datos no sirven, el motivo en vez del dibujo. ENTER crea: reemplaza el modelo (deshacible) o se agrega al actual a la derecha, a elegir.
- Entradas: Menú > Archivo > Plantillas, y la opción "Plantilla" en el menú de Nuevo.

## 2. Propiedades

- **EI relativo**: por barra o global, `EI = n` (EA grande, 1e4·EI/L² para despreciar lo axial). Se guarda `rel = true`; desplazamientos y giros se rotulan "×1/EI" y no en mm.
- **Catálogo** (`src/core/catalogo.lua`): materiales (acero, concreto f'c 21, 28, 35 MPa con E = 4700√f'c, aluminio, madera: valores editables) y secciones calculadas (rectangular, circular, tubo, tubo rectangular, I y T
  por medidas). Rellena E, A, I y guarda nombre y canto h. Sin tablas de perfiles comerciales.
- **Barra rígida**: A e I de cálculo = 1e4 × las mayores del modelo. **Barra resorte**: biarticulada, k en F/m; E·A = k·L.

Implementado en `src/core/calculo.lua` (`ED.calculo`). Campos de barra: `tipo` "rigida"/"resorte", `k`, `rel`, `EI`, `sec`, `h`, `mat`. Con EI relativo no se admiten barras de cercha ni de marco con E, A, I reales,
asentamientos, temperatura ni el método de holgura. Una rígida con rótula en ambos extremos se calcula como barra de cercha.

## 3. Apoyos

- **Guías**: combinaciones de ux, uy y rz ya soportadas (rz + ux, rz + uy) con su símbolo. **Rodillo inclinado** con ángulo: en cálculo es una biela biarticulada rígida perpendicular al plano, agregada al final;
  la reacción se muestra como R y sus componentes. La memoria lo dice en Datos.
  Implementado en `ED.calculo` (`apoyo.ang`, `apoyo.dn`; 0 y 90° usan el apoyo normal). `S.resolver` no suma la biela a K: la trata con un multiplicador, sin perder cifras. Error frente al giro de ejes < 1e-6.

## 4. Cargas

- **Puntual inclinada** (P y ángulo) = dos puntuales. **Por proyección** horizontal o vertical: w·|cos| o w·|sen| en GY o GX. **Error de fabricación** (barra más larga δ, o con quiebre): deformación impuesta por `T` con α = 1.
- **Momento repartido** m: tipo básico nuevo en `elemento` y `esfuerzos` (V = dM/dx + m); los métodos que no lo admiten lo dicen en `aplica`.

## 5. Grilla X Y, 6. Sección variable, 7. Cortante

- **Grilla**: listas de separaciones X e Y; el cursor se pega a las intersecciones; se guarda con el modelo.
- **Sección variable**: canto inicial y final (lineal o parabólico); divide la barra en n tramos prismáticos (8 por omisión) con la inercia media; se dice que es aproximado.
- **Cortante**: opción global con As = κA y G = E/2(1+ν); rigidez de Timoshenko (φ = 12EI/GAsL²). Vale en rigidez, fuerzas, trabajo virtual, Castigliano y energía; los demás dicen que no lo incluyen.
