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

- **Puntual inclinada** `{t="Pi", a, p, ang}` (ang en grados desde X global) = puntuales en GX y GY. En nodo: `carga = {fx, fy, mz, p, ang}` (P y ángulo se guardan junto a sus componentes; cambiar Fx o Fy los quita).
- **Por proyección** `{t="wp", a, b, w1, w2, proy="H"|"V"}`: w·|cos| en GY (H, como nieve; se escribe + hacia abajo) o w·|sen| en GX (V, como viento; + a la derecha). No se crea sin proyección; si al mover un nodo queda nula, se conserva y vale cero.
- **Error de fabricación** `{t="err", d}` (+ larga, − corta): `T` con α = 1 y Δu = δ/L. Al dividir se reparte según el largo. Con EI relativo no se admite. El quiebre no está programado.
- Las tres se traducen en `C.traducir` (`mc.origen` dice de qué carga sale cada básica; la memoria lo pone en Datos).
- **Momento repartido** `{t="m", a, b, m}` (F·L/L, + antihorario): tipo básico en `elemento`, `solver` y `esfuerzos` (V = dM/dx + m). Los aproximados de pórticos (verticales, portal, voladizo) no aplican.

## 5. Grilla X Y, 6. Sección variable

- **Grilla** (`src/ui/grilla.lua`, Ajustes > Grilla X Y): separaciones X e Y como listas ("2@5, 4"), origen, vista previa y "Quitar". `m.grilla = {x = {posiciones}, y = {posiciones}, x0, y0}`;
  no entra en el cálculo, se guarda con el modelo y se deshace (un modelo nuevo, ejemplo o plantilla que reemplaza no la trae). Ejes A, B, C… en X y 1, 2, 3… en Y (máximo 21 por dirección).
  Con "Pegar a la grilla" (menú de snap, activo por omisión) el cursor va a la intersección a menos de 10 px (`V.snap_m`) y, si no hay, al snap normal. Con Nodo o Barra, una barra que pasa
  por la intersección se divide justo ahí.
- **Sección variable** (`src/core/variable.lua`, `ED.seccion_variable`, diálogo `src/ui/variable.lua`: editar barra > Sección > Variable...):
  divide la barra en n barras prismáticas (8 por omisión, 2 a 16). Rectangular, I, T, tubo rectangular y circular (varía el canto) o "Solo inercias" (I en i y en j; A no cambia;
  la variación es la de un canto equivalente ∝ I^(1/3); en barras de EI relativo son múltiplos de EI y es la única opción). Variación lineal o parabólica; en toda la barra,
  cartela en i, en j o en los dos extremos (largo Lc; con dos, máximo L/2 y h centro). Los tramos se llaman "k/n tipo hi-hj"; la barra original queda en el tramo del nodo i.
  Cargas y rótulas se reparten como al dividir; el gradiente térmico usa el canto de cada tramo. Una sola acción de deshacer. No se admite en barras de cercha, resorte ni rígidas.
  - **Cortes**: los extremos de cartela son cortes y el trozo prismático usa 1 o 2 tramos; donde varía, tramos más cortos en el canto menor (integral de h^(-1/2) repartida por igual).
  - **Propiedades por tramo**: A y h con la media armónica; I = media(I)^p · armónica(I)^(1−p), con un p común (−2 a 2) que mejor reproduce los factores de rigidez y
    empotramiento de la barra continua. Se probaron el canto medio, la media de I, la armónica y la geométrica: ninguna gana en todos los casos (la armónica en variación
    lineal, la media de I en parábolas).
  - **Precisión** (rectangular, peor de rigidez y empotramiento, 8 tramos): cartelas 0.1 a 0.3 %; canto lineal 2:1 en toda la barra 2 %, 3:1 3.4 %. Baja como 1/n²; el diálogo
    muestra 4/3 de la diferencia entre n y 2n tramos. Los desplazamientos y diagramas dentro de cada tramo son los de la barra prismática.

## 7. Cortante (Timoshenko)

Opción del modelo `m.cortante` (apagada por omisión): Ajustes > Cortante (Timoshenko). Se guarda, va a la biblioteca y se deshace. Con ella apagada no cambia nada.

- **Datos por barra**: `kappa`, `nu`, `G` (lo escrito) y `ks` (κ de la sección). As = κ·A, G = E/(2(1+ν)). Los tres campos salen en el diálogo de barra solo con la opción encendida; 0 = automático.
  - κ: rectangular 5/6 (también sin sección), circular 0.9, tubo circular 0.5 (pared delgada); I, T y caja: área del alma con el canto total (t_w·h; en caja 2t·h) entre A.
  - ν: acero 0.3, concreto 0.2, aluminio 0.33, sin material 0.3. Madera (no es isótropa): G = E/16.
- **A qué barras**: las de marco (también con rótulas en los dos extremos). Cercha, resorte y rígidas, no. Con EI relativo no hay E ni A: se calcula sin cortante y se dice.
- **Traducción**: `ED.calculo` pone `GAs = G·κ·A` y `cor = {k, nu, G}` en las barras del modelo de cálculo (`mc.hay_V`). Todo lo demás solo mira `b.GAs`. `ED.calculo_sv` es el mismo modelo sin cortante.
- **Elemento**: φ = 12EI/(GAs·L²); k con 12EI/((1+φ)L³), 6EI/((1+φ)L²), (4+φ)EI/((1+φ)L), (2−φ)EI/((1+φ)L). Las rótulas salen de la misma condensación.
- **Empotramiento**, cualquier carga: con M'i, M'j los momentos internos sin cortante y Mt el momento aplicado en la barra, Mi = (M'i + φ/2·(M'i + M'j + Mt))/(1 + φ), Mj = M'i + M'j − Mi;
  los cortantes, por equilibrio. La temperatura y el error de fabricación no cambian.
- **Deformada**: θ es el giro de la sección (EIθ' = M + EIκ) y v' = θ − V/GAs. N, V, M salen del equilibrio.
- **Sección variable**: cada tramo usa su A y el κ de su canto (en "Solo inercias", el de la barra). El ajuste de I por tramo no incluye el cortante.
