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
