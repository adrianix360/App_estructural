# Memoria de cálculo — contrato (v2.0)

La v2 separa **qué** dice la memoria (`src/metodos/*.lua`, sin interfaz) de **cómo** se ve (`src/ui/memoria.lua`).
Cada método nuevo es un archivo en `src/metodos/` más una línea en la lista `METODOS` de `ui/memoria.lua`.

## 1. API de un método

```lua
local R = require("metodos.rigidez")
R.id, R.nombre                    -- "rigidez", "Rigidez matricial"
R.aplica(modelo, res) -> true | false, "motivo en español"
R.generar(modelo, res, u) -> doc
```
- `res` es el resultado de `S.resolver(modelo)`; el método **no** vuelve a resolver el modelo.
- `u` trae las unidades (el método no conoce `ui.unidades`):
  `u = { F = factor, uF = "kN", uM = "kN·m", E = f, uE = "GPa", A = f, uA = "cm²", I = f, uI = "cm4", D = f, uD = "mm" }`.
  presentación = interna × factor. La longitud siempre es m y los giros rad, así que toda fuerza, momento o rigidez
  se multiplica por `u.F` y las ecuaciones mostradas quedan coherentes: K en `uF/m`, `uF`, `uF·m`; d en m y rad.
- `doc = { metodo = "Rigidez matricial", caps = { cap, ... } }`
- `cap = { titulo = "Barra 1 (1-2)", bloques = function() return { bloque, ... } end }`. Los bloques se generan
  **al abrir el capítulo**, no antes: con 20 nodos no se puede tener todo en memoria.

## 2. Bloques

| Bloque | Se ve como |
|---|---|
| `{ t = "h", s = "..." }` | subtítulo |
| `{ t = "p", s = "..." }` | párrafo; la interfaz lo parte en líneas |
| `{ t = "ec", s = "..." }` | ecuación o sustitución, con sangría; se parte en espacios |
| `{ t = "tab", cab = {"Nodo","x [m]"}, filas = { {"1","0"}, ... } }` | tabla de textos; máximo 6 columnas |
| `{ t = "mat", s = "k local", u = "kN, m", fil = {..}, col = {..}, m = {{num}} }` | matriz numérica con etiquetas; `col` puede ser `{""}` para un vector |
| `{ t = "ok", s = "..." }` / `{ t = "mal", s = "..." }` | comprobación cumplida / no cumplida |

Las matrices llevan números, no textos; la interfaz les da formato y las parte en grupos de 6 columnas.
En matrices, un valor con |v| < 1e-9·máx se muestra como 0.

## 3. Rigidez matricial: capítulos

GDL por nodo: `u` (X), `v` (Y), `θ` (giro). Numeración: la del solver (`S.sistema(modelo)`, `libre[g]`): los GDL libres se
numeran 1..nf en orden de nodo. Etiquetas `u1, v1, θ1`. Un GDL restringido se marca `fijo`; uno eliminado, `articulado`.

1. **Datos**: nodos, barras (E, A, I, L, cos, sen, tipo y rótulas), apoyos (con resortes y asentamientos), cargas nodales y en barras.
2. **Grados de libertad**: clasificación y grado, tabla nodo → número de GDL, qué se conoce y qué se busca.
3. **Barra e (i-j)**, un capítulo por barra: k local 6×6 con sus términos (EA/L, 12EI/L³, 6EI/L², 4EI/L, 2EI/L sustituidos),
   vector de empotramiento f0, k y f0 condensados si hay rótula, matriz T, k global = Tᵀ·k·T y f0 global, con etiquetas de GDL.
4. **Ensamblaje**: qué barras y resortes aportan a cada GDL, matriz K de los GDL libres (completa hasta 30; con más, un aviso) y
   F = cargas nodales − empotramiento − K·asentamientos.
5. **Desplazamientos**: K·d = F y la solución d, también en `uD` y rad.
6. **Fuerzas de barra**: un bloque por barra: d local, f = k·d + f0, y N, V, M en los extremos con el signo de la app.
7. **Reacciones**: suma de las barras que llegan al nodo menos la carga nodal; resortes R = −k·d.
8. **Comprobación**: residuo máx|K·d − F|, ΣFx, ΣFy, ΣM y continuidad (`res.barras[e].verif`), cada una con `ok` o `mal`.

Los números salen de `S.sistema`, `core.elemento` y `res`. No se duplica álgebra: si una función del núcleo ya lo calcula, se usa.

## 4. Interfaz

- Fila de pestañas arriba (14 px): `Estructura | Diagramas | Memoria`, teclas `1 2 3`, y a la derecha las unidades (clic = menú).
  Debajo, la barra de herramientas de siempre. El lienzo empieza en `V.rect.y = H.TB_H` (= 36).
- `Res.modo == nil` es Estructura; `"mem"` es Memoria; los demás modos son Diagramas. Entrar en Diagramas o Memoria resuelve; si
  hay error, se queda en Estructura y lo explica, igual que `R` en la v1.1.
- Volver a Diagramas recupera la última vista de diagrama.
- `ui.memoria`: `pintar(gc, V, PR)`, `arrow(k)`, `tecla(c)`, `invalidar()`, `indice()`, `estado()`.
  Arriba/abajo desplazan, izquierda/derecha cambian de capítulo, `i` o ENTER abre el índice.
- La memoria se invalida con cada cambio del modelo, de resultado o de unidades.
- Nunca se crean tablas ni se llama al CAS desde `on.paint` en régimen permanente: el capítulo se compone una vez y se guarda.
- **Comprobar con CAS** (tecla `x` dentro de Memoria, o botón, solo si `CAS.disponible()`): resuelve K·d = F con `simult` de la calculadora y compara con
  la solución propia (tolerancia 2e-5, porque el CAS contesta con las cifras que muestra el documento). Solo por acción de la persona, con nf ≤ 12, y si el CAS falla o no contesta se dice y se sigue.

## 5. Opciones y sistema de un método

```lua
R.opciones(modelo, res, op) -> { {id, titulo, items = {"..."}, n = 1, sel = {indices}} , ... }   -- facultativa
R.generar(modelo, res, u, op) -> doc     -- op = { [id] = {indices} } | nil (automático)
doc.sistema = function() return { A = {{}}, b = {}, x = {}, etq = {"X1"}, clase = {1} } end      -- facultativa
```
- Una opción se elige marcando exactamente `n` elementos de `items`; `sel` es lo vigente (lo elegido o lo automático).
- `op` lo guarda la interfaz por método y se borra al cambiar el modelo. Si lo elegido no sirve, el método usa lo automático y lo dice
  con un bloque `mal` al inicio del primer capítulo que lo use.
- `doc.sistema` da el sistema A·x = b que el botón CAS comprueba (n ≤ 12), en unidades internas. `clase` agrupa incógnitas comparables
  entre sí (traslaciones, giros, fuerzas, momentos) para la tolerancia relativa. `etq` es la etiqueta visible.
- `doc.sistema` puede traer además `nombre` (cómo se llama el sistema en el mensaje), `incognitas` y `vacio` (texto si no hay incógnitas).

## 6. Método de las fuerzas (`metodos/fuerzas.lua`)

Vale para hiperestáticas de grado g ≥ 1 (g ≤ 12). Con g = 0, `aplica` responde que es isostática y basta el equilibrio.

- **Incógnitas** (columnas de `S.equilibrio`): N, Mi, Mj por barra y las reacciones. Las redundantes son g columnas tales que la matriz
  restante es cuadrada y no singular; si no, la estructura primaria es un mecanismo.
- **Elección automática**, en orden y verificando el rango: reacciones de fuerza, reacciones de momento, momentos de extremo de barra, axiales.
  En una viga continua eso da las reacciones de los apoyos intermedios. Preferir quitar la última que deje la primaria estable.
- **Estado 0** (cargas, X = 0) y **estados k** (X_k = 1, sin cargas): se resuelve B_p·q = −(P nodal − cargas de barra como viga simple) − B_k·X.
  Las cargas de barra entran por los extremos como viga biarticulada (`Elem.empotramiento` + `Elem.condensar(k, f, true, true)`).
  Con N, Mi, Mj se arma `fl`; `core.esfuerzos` da M(x) y N(x) como polinomios por tramo.
- **Flexibilidades**: δkj = Σ∫ mk·mj/EI dx + Σ nk·nj·L/EA + Σ rk·rj/kresorte;
  δk0 = Σ∫ mk·M0/EI dx + Σ∫ nk·N0/EA dx + Σ rk·R0/kresorte + Σ∫(nk·α·Δu + mk·κT)dx − Σ rk·Δapoyo. Integrales exactas con `core.poly`.
- **Compatibilidad**: δ·X = −δ0. Si la redundante es la reacción de un resorte o de un apoyo que asienta, sus términos salen de las mismas
  sumas (r propio = 1), sin caso especial.
- **Opción `terminos`**: "M y N" (automática, coincide con rigidez) o "Solo M" (en barras de marco se desprecia N; las de cercha siempre
  usan N). Si con "Solo M" δ queda singular, se avisa y se usa "M y N". **Opción `red`**: las redundantes.
- **Capítulos**: Datos; Grado y redundantes; Estado 0; un capítulo por estado X_k = 1; Flexibilidades (aporte de cada barra a cada δ);
  Compatibilidad y solución; Superposición (fuerzas de extremo y reacciones = estado 0 + Σ X_k·estado k); Comprobación contra rigidez.

## 7. Pendiente-deflexión (`metodos/pendiente.lua`)

Hipótesis clásica: las barras no cambian de longitud, por eso difiere un poco de rigidez. Se dice en la memoria y se muestra la diferencia.

- **Aplica** si hay alguna barra de marco con momentos y el número de incógnitas es de 1 a 12, o 0 (todo empotrado: solo momentos de
  empotramiento). No aplica a cerchas puras, ni con Δu (temperatura uniforme) en barras cuyo alargamiento está impedido.
- **Incógnitas**: giros θi de los nodos no eliminados y sin giro restringido, y los desplazamientos independientes Δ1..Δm. Estos salen de las
  condiciones de barra inextensible, (uj−ui)·cos + (vj−vi)·sen = α·Δu·L, junto con los apoyos (y asentamientos), por eliminación de Gauss:
  cada traslación libre que queda sin fijar es un Δ. Preferir como Δ traslaciones horizontales y del nodo de menor número.
- **Rotación de cuerda** ψ = [−sen·(uj−ui) + cos·(vj−vi)]/L, combinación lineal de los Δ más lo prescrito. Antihorario positivo, como los momentos de extremo.
- **Ecuaciones de barra**: Mij = FEM + (2EI/L)(2θi + θj − 3ψ); con rótula en j: Mij = FEM' + (3EI/L)(θi − ψ), Mji = 0 (y simétrica en i).
  FEM y FEM' salen de `Elem.empotramiento` y `Elem.condensar`.
- **Equilibrio**: por cada θi, ΣMij + kr·θi = M aplicado. Por cada Δk, trabajo virtual del mecanismo k (es la ecuación de cortante del
  piso): Zkᵀ·(f de barras − P) + resortes = 0. En conjunto, Zᵀ(Kb·Z·q + Kb·dp + f0 − P) = 0 con Kb la rigidez solo a flexión.
- **Capítulos**: Datos; Incógnitas (θ, Δ y ψ de cada barra en función de Δ); Momentos de empotramiento; Ecuaciones de cada barra (con
  coeficientes numéricos); Equilibrio (un bloque por ecuación, con los términos que se suman); Solución; Momentos y cortantes de extremo;
  Comprobación (equilibrio de nudos, residuo y comparación con rigidez).
- La prueba fuerte: con las áreas multiplicadas por 1e5, rigidez debe dar lo mismo.
