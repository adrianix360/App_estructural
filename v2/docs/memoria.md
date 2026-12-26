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
  presentación = interna × factor.
- **Longitud y temperatura** (`core/largo.lua`): el método recibe el modelo y la solución **ya en la longitud elegida** y en °C o °F
  (kN sigue siendo la fuerza), y `u.E`, `u.A`, `u.I`, `u.D` ya vienen ajustados. El método no convierte longitudes: toda fuerza, momento o rigidez
  se multiplica por `u.F`. Las etiquetas salen de `LG = require("core.largo")`: `LG.u` (longitud), `LG.f` (unidades por metro, para
  opciones o umbrales que sean longitudes) y `LG.T` (temperatura). No escribir "m" ni "°C" fijos. En este documento, «m» es `LG.u`.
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

`doc.cas` (facultativo): `function() -> ok, tipo, texto`; si existe, la tecla x lo usa en lugar de `doc.sistema`. `met.extra = true` marca un método
fuera de los 26 (el menú lo rotula "Extra:"); hoy, `letras` (interfaz.md §5).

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

## 8. Base común de los métodos de nudos (`metodos/nudos.lua`, `PD.base`)

Cross, Kani y Takabeya resuelven las mismas ecuaciones de §7 (barras inextensibles) por iteración. Lo común ya está hecho y no se repite:

- `PD.base.reducir`: quita los voladizos y pasa sus cargas al nodo de arranque, como se hace a mano.
- `N.preparar(modelo, u)` devuelve `P`: ver los comentarios del archivo. Los **extremos simples** (nudo libre con una sola barra) no se
  iteran: su barra usa 3EI/L y su empotramiento modificado, y ese extremo queda con el momento aplicado (0 casi siempre).
- `N.cortante(P, d, M, D, con_cargas)`: ecuación de cortante del desplazamiento Δd; vale 0 en equilibrio.
- `N.finales(P, M)`: contexto con los momentos dados en el modelo completo; se pasa a `PD.base.cap_extremos`. `N.diferencia(P, F)`: contra la solución exacta.
- `N.aplica`, `N.opcion_precision(op)` y `N.precision(op)` (índice en `N.PRECISION`, tolerancia relativa al mayor momento; automática 0.01 %).
- Números de nodo y barra visibles: siempre `P.R.nodo[i]`, `P.R.barra[e]` y `PD.base.nom_m(P.R, i, j)`, nunca los del modelo reducido.
- Signo: momentos de extremo antihorarios positivos sobre la barra, igual que §7.
- **Tablas de iteración**: como mucho 6 columnas; si hay más extremos se parten por grupos. Con más de 12 ciclos se muestran los 9 primeros
  y los 2 últimos, y un renglón que lo dice. Tope de 200 ciclos; si no converge, bloque `mal`.
- **Capítulo Comprobación** común: ΣM en cada nudo y cortante de cada Δ dentro de 20 × la tolerancia (`ok`/`mal`), diferencia contra
  pendiente-deflexión en % del mayor momento (`ok` si ≤ 20 × la tolerancia) y, como párrafo, la diferencia contra `res` (rigidez incluye deformación axial).
- Los tres métodos empiezan por Datos (`PD.base.cap_datos(P.C)`), y si hubo reducción, un capítulo **Voladizos** (barra, momento y fuerza que pasa al nudo).
  Luego **Empotramiento** (`PD.base.cap_fem(P.R)`) y terminan en **Momentos y cortantes** (`cap_extremos`) y **Comprobación**.
  Esos capítulos comunes viven en `nudos.lua`, no copiados en cada método. Título y bloques perezosos, como en §1. Sin `doc.sistema`, salvo el que se indique.

## 9. Hardy Cross (`metodos/cross.lua`)

- **Rigideces y factores**: K = 4EI/L (3EI/L con el otro extremo articulado o simple), factor de distribución FD = K/ΣK del nudo (kr entra en ΣK),
  factor de transporte = c/a (1/2 o 0).
- **Caso 0, sin desplazamiento** (Δ = 0): parte de `el.C`, distribuye el desequilibrio −(ΣM − M aplicado) y transporta. Todos los nudos a la vez
  en cada ciclo (Jacobi, como en la tabla clásica): fila FEM, y por ciclo una fila Distribución y otra Transporte; al final Suma. La última operación es distribuir.
- **Caso k, desplazamiento Δk** (solo si m > 0): momentos iniciales `el.s·Δ'` con un Δ' elegido para que el mayor sea 100 en la unidad visible, y se distribuye igual.
- **Superposición**: M = M0 + Σ xk·Mk, con las ecuaciones de cortante `N.cortante` = 0 (el resorte lateral aporta con Δ = xk·Δ'). `doc.sistema` da ese sistema si m > 0.
- **Capítulos**: comunes; Factores de distribución; Distribución sin desplazamiento; un capítulo por Δk; Corrección por desplazamiento; comunes.

## 10. Kani y Takabeya (`metodos/kani.lua`, `metodos/takabeya.lua`)

Las dos usan Gauss-Seidel: cada valor nuevo se usa de inmediato. Con m > 1 los Δ se resuelven juntos en cada ciclo, dados los giros.

- **Kani**. Contribución de giro M'ij = (a/2)·θi; de desplazamiento M''ij = s·Δ. Mij = C + 2M'ij + (2c/a_far)·M'ji + M''ij (el factor es 1 en una barra
  normal y 0 con el otro extremo articulado). Factor de giro μij = −½·a/ΣK, con Σμ = −½ si no hay resorte de giro.
  M'ij = μij·[ΣC − M aplicado + Σ(transporte de M'ji + M''ij)]. Para el piso, con una sola Δ, M''ij = νij·[cortante del piso con M''=0], νij = −s_ij/(coeficiente de Δ).
  Tabla de ciclos: M'ij por extremo y M''ij por barra. Resultado: Mij con la sustitución numérica.
- **Takabeya**. K0 = una rigidez de referencia (I/L menor), k = (EI/L)/(EI/L)0. Incógnitas φi = 2EK0·θi (una por nudo, en momento) y, por Δ, ψ' en momento.
  Barra normal: Mij = k(2φi + φj + ψ'ij) + C, con ψ'ij = −6EK0·ψij; con el otro extremo articulado: Mij = k(1.5φi + ½ψ'ij) + C.
  φi = φi⁰ − Σ γij(φj + ψ'ij), φi⁰ = −(ΣC − M aplicado)/ρi, ρi = 2Σk (coeficiente real si hay barras articuladas o resorte), γij = k/ρi.
  Tabla de ciclos: φ por nudo y Δ (como ψ' de una barra representativa o Δ en m). Al final se dan también θi en rad y Δ en m.
- **Capítulos**: comunes; Factores; Iteración; Momentos (sustitución por barra); comunes.

## 11. Tres momentos (`metodos/tresmom.lua`, id `tresmom`)

- **Aplica** a una viga continua: todas las barras de marco en línea horizontal formando una cadena, sin resortes, al menos un momento de apoyo desconocido.
  Se admiten barras dibujadas al revés, nodos intermedios sin apoyo (se unen en un vano si EI es igual; sus cargas pasan a cargas del vano),
  voladizos en los extremos (momento conocido), empotramientos (vano ficticio de longitud 0), asentamientos `dy` y `drz`, rótulas en los apoyos (M = 0),
  gradiente térmico Δg y momentos nodales en apoyos. Rótula fuera de un apoyo: no aplica. Las cargas axiales y Δu no producen M: se avisa.
- M positivo tracciona abajo. Un momento nodal antihorario m hace M(derecha) = M(izquierda) − m; la incógnita es la de la izquierda.
- Ecuación en el apoyo i (φ1 = A1·a1/(L1·EI1), φ2 = A2·b2/(L2·EI2), áreas del diagrama M0 de viga simple; Δg suma ∫κ·x/L dx):
  M(i−1)·L1/EI1 + 2Mi(L1/EI1 + L2/EI2) + M(i+1)·L2/EI2 = −6φ1 − 6φ2 + 6[(v(i+1) − v(i))/L2 − (v(i) − v(i−1))/L1].
  Si todos los EI son iguales se muestra multiplicada por EI (forma clásica 6Aa/L). Empotramiento con giro drz: se reemplaza el lado que falta por ese giro.
- **Capítulos**: Datos (el de rigidez); Vanos y apoyos; Diagrama M0 de cada vano (A, centroide a y b, con la fórmula wL³/24 si es carga uniforme, etc.);
  Ecuaciones (una por apoyo, con sustitución); Solución; Cortantes y reacciones (V = V0 + ΔM/L, reacción por vano y total); Momento M(x) por vano; Comprobación contra rigidez (exacta).
- `doc.sistema`: las ecuaciones con sus momentos (clase 2).

## 12. Castigliano, segundo teorema (`metodos/castigliano.lua`)

Trabajo mínimo: ∂U/∂Xk = Δk, con las mismas redundantes que §6. Usa `require("metodos.fuerzas").base` (`calcular`, `cap_grado`, ...); `aplica` y `opciones`, los de fuerzas.

- U = Σ∫M²/2EI dx + Σ∫N²/2EA dx + ΣR²/2k (− ΣR·Δapoyo, más los términos térmicos). Con "Solo M" se omite N en los marcos.
- **Capítulos**: Datos; Grado y redundantes (`cap_grado`); Energía y condición (la expresión de U y ∂U/∂Xk = 0); **Esfuerzos por barra** (uno por barra:
  M(x) = M0 + X1·m1 + ... como expresión en x y X por tramo, ∂M/∂Xk, y N igual); **Derivadas** ∂U/∂Xk (un bloque por k: por barra, ∫M·(∂M/∂Xk)/EI dx = coef·X + const, y la suma);
  Sistema y solución; Fuerzas y reacciones (`cap_superp`); Energía total U (por barra, M y N) ; Comprobación (`cap_comprob`, más ∂U/∂Xk ≈ 0 numérico recalculando U en X ± h).
- `doc.sistema` igual al de fuerzas.

Los textos visibles no usan caracteres combinados (una raya sobre la letra): se escribe Δ', ψ'.

## 13. Base de deflexión en vigas (`metodos/viga.lua`)

Doble integración, Macaulay, área-momento y viga conjugada valen para **vigas horizontales seguidas** (isostáticas o hiperestáticas): `Vg.aplica`.
Parten de M(x) ya conocido: en isostáticas sale del equilibrio; en hiperestáticas se dice que las reacciones vienen de resolverla (rigidez).

- `V = Vg.preparar(modelo, res)`: puntos (nodos de izquierda a derecha con flecha y giro conocidos) y tramos con M(x) y V(x) en la x de la viga (0 en su extremo izquierdo).
  `V.EI` es el EI si es único, o nil. Los nodos se nombran con el número del modelo; los tramos, 1..n de izquierda a derecha.
- `K = Vg.constantes(V)`: EIθ = F + C y EIv = H + Cx + D por tramo; condiciones usadas y sobrantes (en hiperestáticas las sobrantes se verifican). Es la referencia de los cuatro métodos.
- `Vg.th`, `Vg.v`, `Vg.extremos`, `Vg.exacto` (valores del núcleo, para la comprobación).
- Signos: v hacia arriba, θ antihorario, M positivo tracciona abajo, EI·v'' = M (+ EI·κ con gradiente térmico). Flechas en `u.uD`, giros en rad.
- **Comprobación** común (`Vg.cap_comprobacion`): flecha y giro en los nodos y en el punto de flecha máxima contra `Vg.exacto`.
- Opción común **Punto x** (`id = "x"`) solo donde se indique: una lista de nodos y puntos medios de vano; no hay campo numérico en las opciones.

### 13.1 Doble integración (`metodos/dobleint.lua`, id `dobleint`)
Capítulos: Datos; Reacciones y tramos (reacciones usadas y M(x) de cada tramo); Integración (por tramo: EIv'' , EIθ, EIv con sus constantes);
Condiciones (cada una escrita como v(x) = valor o continuidad, y la ecuación numérica en las C y D; las sobrantes aparte con su verificación); Constantes (valores; `doc.sistema`
si 2n ≤ 12); Giro y flecha (expresiones finales por tramo; tabla en los nodos; flecha máxima con el x donde θ = 0 y su sustitución); Comprobación.

### 13.2 Macaulay (`metodos/macaulay.lua`, id `macaulay`)
Una sola expresión con ⟨x−a⟩ⁿ. Requiere EI único. Reacciones, puntuales → ⟨⟩¹; momentos → ⟨⟩⁰; uniformes → ⟨⟩² (y se resta desde donde termina); trapeciales → ⟨⟩³;
gradiente térmico por barra → EI·κ⟨⟩⁰; rótula interna en a → un salto de giro α: término EIα⟨x−a⟩¹ en EIv, incógnita extra (con M(a) = 0 ya cumplido).
Incógnitas: C1, C2 y los α. Capítulos: Datos; Reacciones y cargas (tabla de términos); M(x) en una línea; Integración; Condiciones y constantes;
Giro y flecha (evaluación detallada en la flecha máxima, con los corchetes activos; tabla en nodos); Comprobación.

### 13.3 Área-momento (`metodos/areamom.lua`, id `areamom`)
Teoremas: θB − θA = área de M/EI entre A y B (+κ); t(B/A) = momento de esa área respecto a B. Capítulos: Datos; Diagrama M/EI (por tramo, con valores en los bordes);
Áreas y centroides (por tramo); Tangente de referencia (empotramiento, o dos apoyos: θA = [(vB − vA) − t(B/A)]/L); Giros y flechas en los nodos (paso a paso de un nodo al siguiente,
cruzando rótulas con su salto, que sale del siguiente apoyo); Flecha máxima (punto con θ = 0: área acumulada = −θA); Comprobación.

### 13.4 Viga conjugada (`metodos/conjugada.lua`, id `conjugada`)
Apoyos conjugados: extremo articulado ↔ articulado, empotrado ↔ libre, apoyo intermedio ↔ rótula, rótula ↔ apoyo intermedio. Carga M/EI (+κ) hacia arriba si es positiva; entonces V' = θ y M' = v.
Asentamientos y giros impuestos entran como momento o fuerza concentrada en la viga conjugada. Capítulos: Datos; Viga conjugada (tabla de equivalencias por nodo); Carga elástica (por tramo: resultante y su posición);
Reacciones conjugadas (ecuaciones de equilibrio por segmento entre rótulas, con números); Giro y flecha (V' y M' en nodos y en el máximo); Comprobación.

## 14. Métodos de energía en cualquier estructura

Punto y dirección a elegir: opción `punto` (id), con items "u de nodo 2", "v de nodo 2", "θ de nodo 2" para todo grado de libertad no restringido. Automático: el de mayor desplazamiento relativo
(v con más valor; si no, u). Opción `terminos`: "M y N", "Solo M" (las cerchas siempre usan N).

- **Trabajo virtual** (`metodos/virtual.lua`, id `virtual`): carga unitaria en el punto. En hiperestáticas la carga virtual se aplica a una primaria isostática (teorema de reducción) tomada de
  `fuerzas.base`; los esfuerzos reales M, N son los de `res`. δ = Σ∫M·m/EI + Σ∫N·n/EA + Σ R·r/k + Σ∫(n·α·Δu + m·κ) − Σ r·Δapoyo.
- **Energía de deformación** (`metodos/energia.lua`, id `energia`): U por barra (M y N) con sustitución, resortes, y comprobación de Clapeyron (trabajo externo ½ΣPδ + ½∫w·v, solo si no hay temperatura ni asentamientos).
- **Castigliano, primer teorema de deflexiones** (`metodos/castdef.lua`, id `castdef`): fuerza ficticia Q en el punto; M(x) = M + Q·m(x), ∂U/∂Q con Q = 0.

## 15. Equilibrio y estabilidad (`metodos/estab.lua`, id `estab`)

Vale para toda estructura con datos válidos, **también inestable**: por eso declara `R.inestables = true` y no exige `res`.

- **Interfaz para inestables**: si resolver falla con código `MECANISMO` y la persona entra en Memoria, `Res.res` sigue en nil y
  `Res.mec = { clasif = cl, inestable = true }` (se borra en cada resolución o invalidación). `ui.memoria` pasa a `aplica`, `generar` y
  `opciones` `Res.res`, o `Res.mec` solo a los métodos con `inestables`; para los demás es "no aplica: la estructura es inestable". Al
  entrar así en Memoria se elige `estab` y se ve el aviso. Diagramas, tabla y ecuaciones se comportan como antes: no entran.
- **Capítulos**: Datos. **Conteo**: cercha pura (todas las barras con las dos rótulas), `g = b + r − 2n`; en lo demás `g = 3b + r − 3n − c`, con
  c = extremos liberados que cuentan (nodo articulado de m barras: m − 1; sale igual que `n_inc − n_ec` y así se verifica). r por apoyo en tabla;
  los resortes cuentan. **Apoyos**: grado externo r − 3 e interno g − (r − 3), con el aviso de que uno puede compensar al otro (pórtico de tres
  articulaciones); reacciones paralelas o concurrentes por el rango de la matriz 3×r de los apoyos solos, y en ese caso el punto o la dirección.
  **Rango**: ecuaciones, incógnitas, rango de B; mecanismos = ecuaciones − rango; g = incógnitas − rango. Decir por qué el conteo solo no alcanza
  cuando conteo y rango difieren (conteo ≥ 0 e inestable: mal distribuida). **Mecanismo** (solo inestable): un z con Bᵀ·z = 0, normalizado al
  mayor desplazamiento, tabla nodo, u, v, θ; con más de un mecanismo, se muestran hasta 3 en capítulos aparte; qué nodos se mueven y una
  sugerencia (restringir el movimiento mayor) comprobada con el rango. **Equilibrio global** (solo estable): ΣFx, ΣFy y ΣM respecto a un apoyo, con
  todos los términos; si es isostática con r = 3, se despejan de ahí las reacciones; si no, se comprueba con las de `res`. **Conclusión**.

## 16. Base de cerchas (`metodos/cercha.lua`) y método de los nudos (`metodos/nudoscer.lua`, id `nudoscer`)

Aplican los métodos 17 (Henneberg), 18 y 19 a **cerchas puras** (todas las barras biarticuladas) isostáticas. Con g > 0: "el equilibrio no basta".

- `C.preparar(modelo, res, u)`: cargas nodales equivalentes (cargas de barra repartidas a sus nodos como viga simple; se dice; el axial interno varía y
  N se da en los dos extremos si difieren), y `C.aplica`.
- `C.progresivo(cer)`: resuelve nudo a nudo. Devuelve los pasos `{nodo, incog, N, reac}` y los nodos sin resolver. Un nudo sirve si tiene 1 o 2 incógnitas no colineales
  (barras y reacciones aún desconocidas); con r = 3 las reacciones salen antes, del equilibrio global. Trabaja con listas propias de nodos, barras y apoyos (no con
  `modelo`), para que Henneberg lo pueda usar con una barra cambiada y sin asumir `res`.
- **Capítulos de nudos**: Datos; Reacciones; Barras de fuerza cero (reglas: nudo sin carga con 2 barras no colineales; con 3 barras y 2 colineales); un
  capítulo por nudo en el orden de solución: ΣFx y ΣFy con cosenos y números, incógnitas a tracción, resultado con T o C; Resumen (barra, N, T/C);
  Comprobación (ecuaciones sobrantes y contra `res`).
- Si el progreso se detiene (cercha compuesta o compleja), un capítulo lo dice, plantea el sistema de los nudos restantes y sigue con su solución; `doc.sistema` lo da si n ≤ 12.
- **Opción `inicio`**: el primer nudo entre los que sirven.

## 17. Secciones, Ritter (`metodos/ritter.lua`, id `ritter`)

- **Opción `barra`**: la barra buscada (automática: la de mayor |N| que tenga corte). **Opción `corte`**: entre los cortes hallados (hasta 8, "Barras 2, 5, 8").
- **Cortes**: rectas que cruzan la barra por 1/4, 1/2 o 3/4 y pasan apenas a un lado u otro de cada nodo; cada recta separa los nodos en dos grupos y corta las barras que unen
  grupos distintos. Sirve si la barra buscada es independiente de las otras cortadas (rango 3×k). Orden: 3 barras o menos; luego las de 4 o más en que las otras son concurrentes o paralelas.
- **Ecuación única**: si las otras barras concurren en un punto O, ΣM en O = 0; si son paralelas, ΣF perpendicular a ellas = 0. Brazo y términos con números, incógnita a tracción.
- **Capítulos**: Datos; Reacciones; Corte (barras cortadas y nodos de cada lado); Parte aislada (el lado con menos fuerzas: tabla de fuerzas y su posición); Ecuación de la
  barra buscada; Las otras barras del corte (si son 3 y se puede); Comprobación (las tres ecuaciones del otro lado y contra `res`).
- Si la barra no tiene corte: decirlo y remitir al método de los nudos.

## 18. Matriz de equilibrio y Henneberg (`metodos/henneberg.lua`, id `henneberg`)

Se toma "Henneberg" en su sentido clásico de análisis: sustitución de barras para cerchas complejas.

- **Matriz** (cualquier estructura estable): Datos; Incógnitas y ecuaciones; Matriz B (hasta 30 columnas) y vector de cargas; con g = 0, determinante distinto de cero y
  solución B·q = −P (`doc.sistema` si n ≤ 12); con g > 0, rango, grado y por qué no se puede despejar.
- **Henneberg** (cercha pura isostática): si `C.progresivo` termina, no hace falta y se dice, salvo que la persona elija la barra. Si se detiene, se quita una barra a y se pone otra b
  entre dos nodos no unidos, tal que la cercha cambiada sí termine. Búsqueda acotada: a y b tocan nudos sin resolver; tope de intentos y mensaje claro si no se halla.
  S′: cercha cambiada con las cargas; s: con el par unitario en los extremos de a; X = −S′b/sb; S = S′ + X·s. **Opción `quitar`**: "Automática" o la barra.
- Capítulos: Sustitución; Cercha cambiada con cargas (tabla); Par unitario (tabla); Fuerza X; Superposición (tabla); Comprobación (b queda en 0, equilibrio de nudos, contra `res`).

## 19. Métodos aproximados: base (`metodos/portico.lua`)

Para pórticos rectangulares: barras solo verticales (columnas) y horizontales (vigas), sin rótulas ni diagonales, malla completa de vanos y pisos (cada nivel con
todas sus vigas y cada piso con todas sus columnas), una barra por tramo de malla, apoyos solo en la base: todos con ux y uy, empotrados o articulados (pueden mezclarse).

- `P.leer(modelo) -> g | nil, motivo`: `g = { nv, np, x[1..nv+1], y[0..np], nodo[piso][eje], viga[piso][vano], col[piso][eje], base[eje] = "emp"|"art", H[piso] }`. El motivo dice qué
  regla falla y en qué barra o nodo. Barras en cualquier sentido (`ni`, `nj` invertidos).
- `P.cargas(modelo, g)`: horizontales por piso (nodales, y las de columna repartidas a sus extremos como viga simple), verticales en vigas y nodales. Lo que un método no usa se
  avisa en un bloque `p`, nunca se calla. Temperatura y asentamientos: no entran, se dice.
- `P.comprobar(sol)`: ΣFx, ΣFy y ΣM en cada nudo y en todo el pórtico con las fuerzas aproximadas; `ok` o `mal`. La comparación con `res` va en tabla (M de extremo aproximado, rigidez,
  diferencia en % del mayor M) como párrafo informativo: un método aproximado **no** tiene que coincidir, y se dice.
- Comunes: capítulo Datos, Hipótesis, tablas de momentos y cortantes por piso, Resumen (N, V, M de extremo por barra) con los signos de la app, Comprobación.
- `sol = { N[e], Mi[e], Mj[e], Vi, Vj, R[nodo] }`, con la convención de `fl` del solver.

## 20. Cargas verticales (`metodos/aprvert.lua`, id `aprvert`)

- Aplica con carga uniforme en todo el vano de alguna viga (varias se suman). Otra carga en vigas: `aplica` dice cuál no se puede.
- Hipótesis: en cada viga, puntos de inflexión a 0.1·L de cada extremo y N = 0. **Opción `a`**: 0.1·L (automática), 0.15·L, 0.21·L (empotrada).
- Tramo central: M+ = w·(L−2a)²/8; extremos: M− = w·a·(L−a)/2 (con a = 0.1·L: 0.08·w·L² y 0.045·w·L²); V = w·L/2.
- Columnas: la diferencia de momentos de las vigas del nudo se reparte entre la columna de arriba y la de abajo en proporción a su rigidez I/L (base articulada: 3/4 de I/L); así cada
  nudo queda en equilibrio. En el otro extremo de cada tramo manda el nudo de allá; en la base empotrada, la mitad del de arriba. N de columnas: suma de cortantes y cargas nodales, de arriba hacia abajo.
- El cortante de columnas que resulta no equilibra ΣFx en los pisos: se dice (hipótesis de N = 0 en vigas) y no se marca como error; ΣFy y ΣM sí deben cumplir.

## 21. Portal (`metodos/portal.lua`, id `portal`) y 22. Voladizo (`metodos/voladizo.lua`, id `voladizo`)

- Aplican si hay carga horizontal. Las cargas verticales no entran y se avisa. Inflexión a media altura en columnas (en la base articulada, en la base) y a media luz en vigas.
- **Portal**: cortante del piso ΣV = suma de cargas horizontales arriba del corte. **Opción `reparto`**: "Interiores el doble" (automática) o "Por ancho tributario". Luego, por nudo de
  izquierda a derecha: momentos de columna, momento de viga, V de viga = suma de momentos/L, N de columnas desde arriba, N de vigas por ΣFx.
  Con bases mixtas, en el piso 1 la columna articulada lleva la mitad del coeficiente: así los momentos de arriba guardan la proporción y
  todas las vigas conservan la inflexión a media luz con ΣM = 0 en cada nudo.
- **Voladizo**: centroide de las áreas de las columnas, axiales proporcionales a la distancia (N/A ∝ x), con ΣM en el corte por las inflexiones de cada piso. **Opción `areas`**: "Reales" (automática) o
  "Iguales". Luego V de vigas por ΣFy del nudo, M = V·L/2, momentos de columna por ΣM y sus cortantes; ΣV de piso debe cerrar.
  Con bases mixtas, las inflexiones del piso 1 no están a la misma altura: ΣM del corte incluye los cortantes de columna, V = p·λ + q
  (N = λ·A·d), y de ahí sale λ; así ΣV y el equilibrio de todo el pórtico cierran.
- **Capítulos**: Datos; Hipótesis; un capítulo por piso, de arriba hacia abajo, con sus ecuaciones y números; Reacciones; Resumen; Comprobación. Con más de 4 pisos, igual un capítulo por piso.

## 23. Extensiones del contrato para las consultas

- **Opción numérica** (§5): `{ id, titulo, tipo = "num", valor = número vigente, unidad = "m", min, max }`. La interfaz abre un campo (acepta operaciones) y guarda
  `op[id] = { número }`; "Automático" la borra. Fuera de rango: aviso y no cambia. El método valida igual.
  `opciones` recibe además `u` (4.º argumento). Con `factor` en la opción, lo tecleado se guarda como `número/factor` (unidad interna, no cambia al cambiar de unidades).
- **Bloque gráfica** (§2): `{ t = "graf", s = "título", x = {..}, y = {..}, ux = "m", uy = "", marcas = { {x, y, "texto"} }, cortes = {x} }`. Polilínea con eje cero, relleno suave, máximos rotulados y
  líneas verticales tenues en `cortes` (apoyos). Alto fijo de 90 px; no se parte: si no cabe, pasa entera al desplazar. Los puntos se calculan al componer, nunca en `on.paint`.

## 24. Líneas de influencia (`metodos/influencia.lua`, id `influencia`)

- Carga unitaria hacia abajo que recorre un **camino**: la cadena de barras horizontales unidas más larga (**opción `camino`** si hay varias; en cerchas, cordón inferior o superior, y entre
  nudos la carga se reparte como viga simple). **Opciones**: `respuesta` (cada reacción; "N, V o M en la sección"; en cerchas, N de cada barra), `barra` y `x` (numérica) para la sección.
- **Cálculo** con una sola solución: respuesta = R0(s) + zᵀ·F(s), con K·z = c (c: coeficientes de la respuesta respecto a los desplazamientos). Es el principio de Müller-Breslau; se explica así: z son los
  desplazamientos que deja una dislocación unitaria en la respuesta. Ordenadas exactas; en cada barra, polinomio en s (lineal si es isostática, cúbico si no).
- **Capítulos**: Datos; Qué se busca (camino, respuesta, signo); Principio y dislocación; Ordenadas (tabla por décimos de cada barra y polinomio por tramo); Gráfica (máximo y mínimo); Uso (máximo con
  P = 1, áreas + y − para carga repartida, dónde ponerla); Comprobación (carga unitaria en el máximo, el mínimo y dos puntos más, resuelta completa con `S.resolver`).
- En V la sección tiene salto unitario: se dan los dos valores. No entran cargas del modelo, temperatura ni asentamientos: se dice.

## 25. Cierre de holgura (`metodos/holgura.lua`, id `holgura`)

- Un apoyo que solo trabaja cuando el nodo recorre la holgura h. **Opciones**: `punto` (traslación libre, sin resorte), `sentido` ("Automático": el del movimiento) y `h` (numérica, en `u.uD`; automática: la mitad del
  desplazamiento libre redondeada a una cifra). El modelo no se cambia.
- **Capítulos**: Datos; Etapa 1, sin contacto (δ0 del punto); ¿Cierra? (δ0 contra h y fracción de carga λ = h/δ0 con que cierra; si no cierra, fin con reacción cero); Flexibilidad f con fuerza unitaria en el
  punto; Reacción R = (δ0 − h)/f; Etapa final (superposición: reacciones, M de extremo); Comprobación contra `S.resolver` con el apoyo agregado y asentamiento h.

## 26. Esfuerzos en una sección (`metodos/seccion.lua`, id `seccion`)

- **Opciones** `barra` y `x` (numérica, automática: donde |M| es máximo; en cerchas L/2). **Capítulos**: Datos; Fuerzas en el extremo i (de `res`, giradas a ejes locales); Corte por la izquierda (diagrama de
  cuerpo libre: tabla de fuerzas y brazos; ΣFx, ΣFy, ΣM con números; resultantes de las repartidas parciales); Corte por la derecha (lo mismo, debe coincidir); Resultado (N, V, M con signo y qué cara queda
  traccionada; σ = N/A); Comprobación contra `core.esfuerzos`. Si en x hay una carga puntual, se dan los valores a la izquierda y a la derecha.

## 27. Condición de cortante (`metodos/cortante.lua`, id `cortante`)

Se toma como la ecuación de cortante de piso de los pórticos (la que completa pendiente-deflexión y Cross con desplazamiento lateral). Decisión provisional: ampliable a "dónde V = 0".

- Aplica a pórticos con columnas verticales o inclinadas agrupables en pisos: corte horizontal a cada nivel; usa la malla de `portico.lua` si se puede y, si no, cortes entre niveles de nodos distintos.
- **Capítulos**: Datos; Pisos (columnas de cada corte); por piso: cargas horizontales por encima, cortante de cada columna a partir de sus momentos de extremo V = (Mi + Mj)/L ± carga de la columna, con
  números, y ΣV = ΣH; Deriva de piso (Δ, Δ/H); Comprobación contra `res`. Se dice cuándo la condición es innecesaria (sin desplazamiento lateral).

## Cortante (modelo con `m.cortante`, ver modelado.md §7)

- Cada método declara `R.cortante`: `true` (lo incluye), `"nulo"` (no le afecta) o nada (no lo incluye). La interfaz pone en el primer capítulo un párrafo corto según el caso.
- Sin `R.cortante`, `ui.memoria` le pasa el modelo **sin** cortante (`ED.calculo_sv`) y su propia solución sin cortante: lo calcula y lo comprueba igual que con la opción apagada.
- **Lo incluyen**: rigidez (φ, empotramiento), fuerzas y Castigliano (Σ∫vk·V/(G·As) en δ y en U), trabajo virtual y Castigliano de deflexiones (∫V·v/(G·As)), energía (U(V) = ∫V²/(2G·As)),
  líneas de influencia, holgura, sección, cortante de piso y estabilidad.
- **No les afecta**: nudos, secciones (Ritter) y Henneberg (cerchas, solo equilibrio).
- **No lo incluyen**: pendiente-deflexión, Cross, Kani, Takabeya, tres momentos, doble integración, Macaulay, área-momento, viga conjugada y los aproximados (cargas verticales, portal, voladizo):
  sus fórmulas suponen Euler-Bernoulli.
- En fuerzas, Castigliano, trabajo virtual y deflexiones, la opción Términos tiene tres casos: "M, N y V" (automático, coincide con rigidez), "Solo M" y "M y N (sin V)"; los dos últimos solo informan la diferencia.
