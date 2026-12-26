-- ui/idioma.lua - Ingles (docs/interfaz.md §4). El codigo trabaja en espanol; solo se traduce lo que se muestra.
--   I.t(s)     s en el idioma activo (en espanol, s tal cual)
--   I.gc(gc)   gc que traduce al medir y dibujar; con I.crudo = true pasa el texto tal cual
--   I.poner(en)
-- DIC: "espanol<TAB>ingles" por linea. En la clave, "#" es un numero, "{" un texto que tambien se
-- traduce y "}" un dato del usuario; el ingles los repite en el mismo orden.
local I = { en = false, crudo = false }

local DIC = [==[
MARCO | CERCHA: pastillas arriba a la	FRAME | TRUSS: pills at the top
  izquierda del lienzo (clic), o tecla K,	  left of the canvas (click), or key K,
  o B estando en Barra. Cada barra nueva	  or B in Member tool. Each new member
  nace con ese tipo. Archivo > Nuevo lo	  gets that type. File > New asks for
  pregunta. Ajustes: convertir todo.	  it. Settings: convert all.
HERRAMIENTAS (letra o clic en el icono)	TOOLS (letter or click the icon)
S Seleccionar   N Nodo   B Barra	S Select   N Node   B Member
A Apoyo   C Carga   R Resolver	A Support   C Load   R Solve
  Rodillo inclinado: # suelo, # pared.	  Inclined roller: # floor, # wall.
Barra: clic nodo A, clic nodo B...	Member: click node A, click node B...
  (en vacio crea nodos). ESC termina.	  (on empty space adds nodes). ESC ends.
DIVIDIR: con Nodo o Barra, un clic en	SPLIT: with Node or Member, a click
  el interior de una barra crea un nodo	  inside a member adds a node and
  y la parte en dos (U deshace).	  splits it in two (U undoes).
PLANTILLAS (Archivo o Nuevo): con vista.	TEMPLATES (File or New): with preview.
  Listas: #, # # (decimal con punto);	  Lists: #, # # (decimal point);
  #@# = #, #, #. w hacia abajo.	  #@# = #, #, #. w downwards.
  H extremos: dos aguas (# = triángulo).	  End height: gable (# = triangle).
  Arco poligonal: #x tramos, error #/#.	  Polygonal arch: #x segments, error #/#.
ENTER: coordenadas o editar. DEL borra.	ENTER: coordinates or edit. DEL deletes.
CARGAS (tecla C, o ENTER con C activa):	LOADS (key C, or ENTER with C active):
  clic en la barra = lista de cargas:	  click a member = its load list:
  Agregar, Editar o Borrar una a una.	  Add, Edit or Delete one by one.
  Puntual, inclinada, w, proyección,	  Point, inclined, w, projected,
  momento, m repartido, T (du, dg), δ.	  moment, dist. m, T (du, dg), δ.
  Clic en un nodo: editar/borrar su carga.	  Click a node: edit/delete its load.
U deshacer   Y rehacer   E encuadrar	U undo   Y redo   E fit view
+ / - zoom. Flechas o arrastrar: vista	+ / - zoom. Arrows or drag: pan
G rejilla   J snap   P propiedades	G grid   J snap   P properties
GRILLA X Y (Ajustes); pegar: Snap...	X Y GRIDLINES (Settings); snap: Snap...
CARTELAS: editar barra > Sección > Var.	HAUNCHES: edit member > Section > Var.
Q: unidades. Ajustes: tema, idioma.	Q: units. Settings: theme, language.
M mueve el nodo elegido (clic suelta)	M moves the chosen node (click drops)
PESTAÑAS: # Estructura  # Diagramas	TABS: # Structure  # Diagrams
  # Memoria (o clic en la pestaña).	  # Solution (or click the tab).
  Clic en la unidad (arriba der.): cambia.	  Click the unit (top right): changes it.
MEMORIA: flechas arriba/abajo desplazan,	SOLUTION: up/down arrows scroll,
  izq/der cambian de capítulo, i o ENTER	  left/right change chapter, i or ENTER
  abre el índice, ESC vuelve a Estructura.	  opens the index, ESC to Structure.
  Método (TAB): rigidez, fuerzas,	  Method (TAB): stiffness, force,
  pendiente-deflexión, Hardy Cross,	  slope-deflection, Hardy Cross,
  Kani, Takabeya, tres momentos,	  Kani, Takabeya, three moments,
  Castigliano, doble integración,	  Castigliano, double integration,
  Macaulay, área-momento, viga	  Macaulay, moment-area, conjugate
  conjugada, trabajo virtual, energía	  beam, virtual work, strain
  de deformación, Castigliano para	  energy, Castigliano for
  deflexiones, o equilibrio y	  deflections, or equilibrium and
  estabilidad (también si es inestable).	  stability (also if unstable).
  En cerchas: método de los nudos y	  Trusses: method of joints and
  de las secciones (Ritter).	  method of sections (Ritter).
  Matriz de equilibrio y Henneberg.	  Equilibrium matrix and Henneberg.
  En pórticos: aproximado para cargas	  Frames: approximate for vertical
  verticales, y métodos del portal y	  loads, and the portal and cantilever
  del voladizo (carga horizontal).	  methods (horizontal load).
  Líneas de influencia (carga móvil).	  Influence lines (moving load).
  Cierre de holgura (tope con juego).	  Gap closure (stop with clearance).
  Esfuerzos en una sección (corte).	  Internal forces at a section (cut).
  Cortante de piso. Extra: en letras.	  Storey shear. Extra: in symbols.
  Opciones (o): p. ej. las redundantes;	  Options (o): e.g. the redundants;
  marque y elija Listo, o Automático.	  mark and pick Done, or Automatic.
  CAS (x): resuelve con la calculadora el	  CAS (x): the calculator solves the
  sistema del método y lo compara.	  method's system and compares.
CAMPOS numéricos: aceptan #*#, #/#,	Numeric FIELDS: accept #*#, #/#,
  sqrt(#), #^#, (#+#)*#, pi.	  sqrt(#), #^#, (#+#)*#, pi.
RESULTADOS: R N V M D T E; # o el	RESULTS: R N V M D T E; # or the
  selector Real/Ampliada. W: buscar x.	  True/Scaled selector. W: find x.
Menu (tecla menu): Archivo, Ajustes...	Menu (menu key): File, Settings...
Signos: x derecha, y arriba, giro +	Signs: x right, y up, rotation +
antihorario. Fy < # = hacia abajo.	counterclockwise. Fy < # = downwards.
El modelo siempre se guarda en kN, m.	The model is always stored in kN, m.
Supuestos: #D lineal, Euler-Bernoulli	Assumptions: #D linear, Euler-Bernoulli
(Timoshenko: CORTANTE en Ajustes).	(Timoshenko: SHEAR in Settings).
Archivo	File
Nuevo	New
Plantillas...	Templates...
Plantillas	Templates
Guardar como...	Save as...
Abrir...	Open...
Borrar guardado...	Delete saved...
Herramientas	Tools
Seleccionar / mover (S)	Select / move (S)
Nodo (N)	Node (N)
Barra (B)	Member (B)
Marco / Cercha (K)	Frame / Truss (K)
Apoyo (A)	Support (A)
Carga (C)	Load (C)
Resolver (R)	Solve (R)
Coordenadas exactas (X)	Exact coordinates (X)
Deshacer (U)	Undo (U)
Rehacer (Y)	Redo (Y)
Vista	View
Estructura (#)	Structure (#)
Diagramas (#)	Diagrams (#)
Memoria (#)	Solution (#)
Encuadrar (E)	Fit view (E)
Acercar (+)	Zoom in (+)
Alejar (-)	Zoom out (-)
Deformada real / ampliada (#)	Deflection true / scaled (#)
Buscar x... (W)	Find x... (W)
Ajustes	Settings
Unidades... (Q)	Units... (Q)
Tema claro / oscuro...	Light / dark theme...
Rejilla (G)	Grid (G)
Grilla X Y...	X Y gridlines...
Cortante (Timoshenko)...	Shear (Timoshenko)...
Snap... (J)	Snap... (J)
E, A, I y tipo de barra (P)	E, A, I and member type (P)
Convertir todo a cercha	Convert all to truss
Convertir todo a marco	Convert all to frame
Ayuda	Help
Guia rapida (H)	Quick guide (H)
Leyenda de signos (L)	Sign conventions (L)
Acerca de	About
Ejemplo: {	Example: {
Ejemplo: { (U deshace)	Example: { (U undoes)
Viga apoyada	Simple beam
Voladizo	Cantilever
Viga continua	Continuous beam
Portal	Portal
Estructura	Structure
Diagramas	Diagrams
Memoria	Solution
Tabla	Table
Ecs	Eqs
Modelar	Model
Índice	Index
Método	Method
Opciones	Options
Modelo vacio	Empty model
Herramienta Barra: haz clic en dos puntos	Member tool: click two points
Elige Marco o Cercha arriba a la izquierda	Pick Frame or Truss at the top left
Menu > Archivo > Ejemplos para empezar	Menu > File > Examples to start
App Estructural v# · Adrián Castro Ramírez	App Estructural v# · Adrián Castro Ramírez
App Estructural v#	App Estructural v#
Marco	Frame
Cercha	Truss
Clic para soltar (ESC cancela)	Click to drop (ESC cancels)
Nodo #: ENTER edita, DEL borra	Node #: ENTER edits, DEL deletes
Barra # (#-#) L=# {	Member # (#-#) L=# {
Barra # (#-#) L=# {: ENTER edita	Member # (#-#) L=# {: ENTER edits
Seleccionar: clic o arrastra	Select: click or drag
Nodo: clic crea, ENTER: x,y	Node: click adds, ENTER: x,y
Marco: clic nodo A (K cambia)	Frame: click node A (K toggles)
Cercha: clic nodo A (K cambia)	Truss: click node A (K toggles)
Marco: clic nodo B (ESC termina)	Frame: click node B (ESC ends)
Cercha: clic nodo B (ESC termina)	Truss: click node B (ESC ends)
Apoyo: clic en un nodo	Support: click a node
Carga: clic en nodo o barra	Load: click a node or member
{ | {	{ | {
cruce {	at {
libre	free
grilla, {	gridlines, {
Modo Marco. ENTER: aplicar también a la barra #	Frame mode. ENTER: apply to member # too
Modo Cercha. ENTER: aplicar también a la barra #	Truss mode. ENTER: apply to member # too
Modo Marco: las barras nuevas serán de marco	Frame mode: new members are frame
Modo Cercha: las barras nuevas serán cercha	Truss mode: new members are truss
No hay barras que convertir	No members to convert
Todas las barras ya son marco	All members are already frame
Todas las barras ya son cercha	All members are already truss
# barra convertida a marco (U deshace)	# member set to frame (U undoes)
# barra convertida a cercha (U deshace)	# member set to truss (U undoes)
# barras convertidas a marco (U deshace)	# members set to frame (U undoes)
# barras convertidas a cercha (U deshace)	# members set to truss (U undoes)
Rejilla visible	Grid shown
Rejilla oculta	Grid hidden
Snap desactivado (coordenadas libres)	Snap off (free coordinates)
Snap a # {	Snap to # {
Snap a grilla activado (no hay grilla)	Gridline snap on (no gridlines)
Snap a grilla desactivado (no hay grilla)	Gridline snap off (no gridlines)
Snap a grilla activado	Gridline snap on
Snap a grilla desactivado	Gridline snap off
Grilla lista (U deshace)	Gridlines set (U undoes)
Grilla quitada (U deshace)	Gridlines removed (U undoes)
EI relativo no tiene E ni A: sin cortante	Relative EI has no E or A: no shear
EI relativo no tiene E ni A: sin cortante.	Relative EI has no E or A: no shear.
Con cortante (Timoshenko)	With shear (Timoshenko)
Sin cortante (Euler-Bernoulli)	No shear (Euler-Bernoulli)
Deformación por cortante	Shear deformation
[x] {	[x] {
[ ] {	[ ] {
Sin (Euler-Bernoulli)	Off (Euler-Bernoulli)
Con (Timoshenko)	On (Timoshenko)
Tema	Theme
Claro	Light
Oscuro	Dark
Sin snap (libre)	No snap (free)
Pegar a la grilla X Y: sí	Snap to X Y gridlines: yes
Pegar a la grilla X Y: no	Snap to X Y gridlines: no
Unidades: { (fuerza {, E en {)	Units: { (force {, E in {)
kN (kilonewton)	kN (kilonewton)
N (newton)	N (newton)
tf (tonelada fuerza)	tf (tonne-force)
kgf (kilogramo fuerza)	kgf (kilogram-force)
lbf (libra fuerza)	lbf (pound-force)
kip (# lbf)	kip (# lbf)
in (pulgada)	in (inch)
ft (pie)	ft (foot)
Longitud (con {)	Length (with {)
Unidades de presentacion	Display units
Ahora {. Elija la fuerza.	Now {. Choose force.
Deformada real	True deflection
Deformada ampliada	Scaled deflection
Deformada: real (al resolver)	Deflection: true (on solve)
Deformada: ampliada (al resolver)	Deflection: scaled (on solve)
Deshecho	Undone
Rehecho	Redone
No hay nada que deshacer	Nothing to undo
No hay nada que rehacer	Nothing to redo
Cercha detectada	Truss detected
Parece una cercha (cargas solo en nudos). ¿Convertir las # barras a cercha?	Looks like a truss (joint loads only). Convert the # members to truss?
Convertir a cercha	Convert to truss
Mantener marco	Keep as frame
Solver no disponible	Solver not available
Resolver	Solve
Crea al menos una barra antes de resolver	Add at least one member before solving
Resuelto	Solved
Resuelto: {	Solved: {
Revise EI relativo	Check relative EI
No se puede resolver	Cannot solve
No se pudo resolver	Could not solve
Primero crea una estructura y resuélvela	First create a structure and solve it
No se puede buscar: {	Cannot search: {
Buscar x	Find x
Nodo A: coordenadas ({)	Node A: coordinates ({)
Nodo B: coordenadas ({)	Node B: coordinates ({)
Nodo: coordenadas exactas ({)	Node: exact coordinates ({)
Coordenada fuera de rango (max # {)	Coordinate out of range (max # {)
Coordenada fuera de rango	Coordinate out of range
Nodo #	Node #
Fx ({, + derecha)	Fx ({, + right)
Fy ({, + arriba)	Fy ({, + up)
Mz ({, + antih.)	Mz ({, + ccw)
Nodo # actualizado	Node # updated
Portico	Frame
Rígida	Rigid
Resorte	Spring
(a mano)	(manual)
Catálogo...	Catalog...
La barra ya no existe	The member no longer exists
κ cortante (#={)	κ shear (#={)
ν Poisson (#={)	ν Poisson (#={)
G ({, #=auto)	G ({, #=auto)
Tipo	Type
Rotula en nodo i	Hinge at node i
Rotula en nodo j	Hinge at node j
No	No
Si	Yes
Cargas (#)	Loads (#)
Conservar	Keep
Borrar todas	Delete all
Editar una a una	Edit one by one
EI relativo (#=no)	Relative EI (#=no)
k resorte ({)	k spring ({)
Sección	Section
Variable...	Variable...
Barra # (nodos #-#, L=# {)	Member # (nodes #-#, L=# {)
E debe ser mayor que #	E must be greater than #
A debe ser mayor que #	A must be greater than #
I debe ser mayor que #	I must be greater than #
Escriba la rigidez k del resorte	Enter the spring stiffness k
Resorte: sin cargas de barra (Borrar todas)	Spring: no member loads (Delete all)
EI relativo es solo para barras de marco	Relative EI is for frame members only
Barra # actualizada	Member # updated
Propiedades globales (barras nuevas)	Global properties (new members)
Tipo de barra nueva	New member type
Aplicar a	Apply to
Solo barras nuevas	New members only
Todas las barras	All members
E, A e I deben ser mayores que #	E, A and I must be greater than #
Todas las barras: {	All members: {
Barras nuevas: {	New members: {
Propiedades aplicadas a todas las barras	Properties applied to all members
Propiedades globales actualizadas	Global properties updated
Barra #: {	Member #: {
Resorte en nodo # (# = sin resorte)	Spring at node # (# = no spring)
Nodo #: apoyo elastico	Node #: elastic support
Nodo #: # = suelo, # = pared	Node #: # = floor, # = wall
Ángulo [°]	Angle [°]
Nodo #: rodillo inclinado {	Node #: inclined roller {
Nodo #: apoyo quitado	Node #: support removed
Nodo #: apoyo {	Node #: {
articulado	pinned support
rodillo X (libre en X)	roller X (free in X)
rodillo en pared	wall roller
empotrado	fixed support
guía horizontal	horizontal guide
guía vertical	vertical guide
Primero asigna un apoyo a este nodo	First assign a support to this node
Nodo #: asentamiento perpendicular	Node #: normal settlement
Nodo #: asentamiento aplicado	Node #: settlement applied
Asentamiento nodo # (GDL restringidos)	Settlement, node # (fixed DOF)
δ ({)	δ ({)
dx ({, + derecha)	dx ({, + right)
dy ({, + arriba)	dy ({, + up)
giro ({, + antih.)	rot. ({, + ccw)
Apoyo en nodo #	Support at node #
Articulado	Pinned
Rodillo X (libre en X)	Roller X (free in X)
Rodillo en pared (libre en Y)	Wall roller (free in Y)
Empotrado	Fixed
Resorte elastico (k)...	Elastic spring (k)...
Asentamiento...	Settlement...
Quitar apoyo	Remove support
Rodillo inclinado...	Inclined roller...
Guía horizontal (libre en X)	Horizontal guide (free in X)
Guía vertical (libre en Y)	Vertical guide (free in Y)
El nodo # no tiene apoyo	Node # has no support
Abajo (GY-)	Down (GY-)
Arriba (GY+)	Up (GY+)
Derecha (GX+)	Right (GX+)
Izquierda (GX-)	Left (GX-)
Perpendicular a la barra	Normal to member
Axial (a lo largo)	Axial (along member)
Axial	Axial
{ abajo	{ down
{ abajo a=# {	{ down a=# {
{ arriba a=# {	{ up a=# {
{ der. a=# {	{ right a=# {
{ izq. a=# {	{ left a=# {
{ perp. a=# {	{ perp. a=# {
{ axial a=# {	{ axial a=# {
{ arriba	{ up
{ der.	{ right
{ izq.	{ left
{ perp.	{ perp.
{ axial	{ axial
{ horario	{ cw
{ antih.	{ ccw
{ horario #-# {	{ cw #-# {
{ antih. #-# {	{ ccw #-# {
{ horario a=# {	{ cw a=# {
{ antih. a=# {	{ ccw a=# {
{ proy. horiz.	{ horiz. proj.
{ proy. vert.	{ vert. proj.
{ (larga)	{ (long)
{ (corta)	{ (short)
Error δ {	Misfit δ {
P # { a {°	P # { at {°
P # { a {° a=# {	P # { at {° a=# {
P -# { a {°	P -# { at {°
P -# { a {° a=# {	P -# { at {° a=# {
P # { a {°, Mz #	P # { at {°, Mz #
P -# { a {°, Mz #	P -# { at {°, Mz #
{ hor.	{ hor.
{ ver.	{ vert.
Carga en el nodo #	Load at node #
o bien P ({)	or else P ({)
Ángulo de P (°)	Angle of P (°)
Use Fx, Fy o bien P y ángulo	Use Fx, Fy or else P and angle
Nodo #: sin carga	Node #: no load
Nodo #: carga aplicada	Node #: load applied
Nodo #: {	Node #: {
Editar (Fx, Fy, Mz)...	Edit (Fx, Fy, Mz)...
Borrar la carga del nodo	Delete node load
Nodo #: carga borrada (U deshace)	Node #: load deleted (U undoes)
Carga # de la barra # modificada	Load # of member # changed
Barra # (L=# {): {	Member # (L=# {): {
editar puntual	edit point load
carga puntual	point load
editar distribuida	edit uniform load
distribuida	uniform load
editar trapezoidal	edit trapezoidal
trapezoidal	trapezoidal
editar inclinada	edit inclined
inclinada	inclined load
editar proyección	edit projected
por proyección	projected load
editar m repartido	edit dist. moment
m repartido	distributed moment
editar error δ	edit misfit δ
error de fabr.	fabrication error
editar temperatura	edit temperature
temperatura	temperature
editar momento	edit moment
momento	moment
a ({, desde nodo #)	a ({, from node #)
Valor P ({)	P value ({)
Direccion	Direction
Carga puntual agregada a la barra #	Point load added to member #
Desde a ({)	From a ({)
Hasta b ({)	To b ({)
Valor w ({)	w value ({)
Carga distribuida agregada a la barra #	Uniform load added to member #
w# en a ({)	w# at a ({)
w# en b ({)	w# at b ({)
Carga trapezoidal agregada a la barra #	Trapezoidal load added to member #
Ángulo (° desde X)	Angle (° from X)
Carga inclinada agregada a la barra #	Inclined load added to member #
Por metro	Per metre of
Horizontal (↓)	Horizontal (↓)
Vertical (→)	Vertical (→)
Carga por proyección agregada a la barra #	Projected load added to member #
m ({, + antih.)	m ({, + ccw)
Momento repartido agregado a la barra #	Distributed moment added to member #
δ ({, + larga)	δ ({, + long)
Error de fabricación agregado a la barra #	Fabrication error added to member #
du uniforme ({)	du uniform ({)
dg inf-sup ({)	dg bot-top ({)
alfa ({)	alpha ({)
h canto ({)	h depth ({)
alfa debe ser mayor que #	alpha must be greater than #
Con gradiente (dg) el canto h debe ser mayor que #	With a gradient (dg), depth h must be > #
Con gradiente (dg) el canto h debe ser mayor que #.	With a gradient (dg), depth h must be > #.
Carga termica agregada a la barra #	Thermal load added to member #
M ({, + antih.)	M ({, + ccw)
Momento agregado a la barra #	Moment added to member #
Carga en barra #: nueva	New load on member #
Puntual	Point load
Distribuida uniforme	Uniform load
Distribuida trapezoidal/triangular	Trapezoidal/triangular load
Momento puntual	Point moment
Temperatura (du, dg)	Temperature (du, dg)
Puntual inclinada (P y ángulo)	Inclined point load (P, angle)
Repartida por proyección	Projected distributed load
Momento repartido	Distributed moment
Error de fabricación (δ)	Fabrication error (δ)
Editar...	Edit...
Borrar esta carga	Delete this load
Volver a la lista	Back to list
Carga # de la barra # borrada (U deshace)	Load # of member # deleted (U undoes)
+ Agregar carga...	+ Add load...
Borrar todas las cargas	Delete all loads
Cargas de la barra # (#)	Loads on member # (#)
Cargas de la barra # borradas (U deshace)	Member # loads deleted (U undoes)
Demasiado cerca de un nodo: haz clic en el nodo	Too close to a node: click the node
Nodo # divide la barra # en # {. U deshace	Node # splits member # at # {. U undoes
Nodo # divide la barra # en # { (articuladas). U deshace	Node # splits member # at # { (pinned). U undoes
Esa barra ya parte del nodo A: haz clic en otro lugar	Member already starts at node A: click elsewhere
Nodo # es el inicio: haz clic en el nodo B	Node # is the start: click node B
Nodo A creado: haz clic en el nodo B	Node A set: click node B
Selecciona dos nodos distintos	Pick two different nodes
Selecciona dos nodos existentes	Pick two existing nodes
Barra # creada (# nodos). Sigue o ESC	Member # added (# nodes). Go on or ESC
Nodo # seleccionado	Node # selected
Nodo # creado en ({, {)	Node # added at ({, {)
Haz clic sobre un nodo para asignarle un apoyo	Click a node to give it a support
Haz clic sobre un nodo o una barra para cargarlos	Click a node or a member to load it
Movimiento cancelado	Move cancelled
Nodo # movido a ({, {)	Node # moved to ({, {)
Nodo # movido a ({, {). Se ajustaron cargas	Node # moved to ({, {). Loads adjusted
Primero selecciona un nodo (herramienta S)	First select a node (tool S)
Nada seleccionado: usa la herramienta S y haz clic	Nothing selected: use tool S and click
Nodo # borrado (U deshace)	Node # deleted (U undoes)
Barra # borrada (U deshace)	Member # deleted (U undoes)
Selecciona un nodo o una barra (clic) para editarlo	Click a node or member to edit it
Barra #: ahora marco (U deshace)	Member #: now frame (U undoes)
Barra #: ahora cercha (U deshace)	Member #: now truss (U undoes)
Cadena de barras terminada	Member chain ended
Modelo nuevo: Marco (U deshace)	New model: Frame (U undoes)
Modelo nuevo: Cercha (U deshace)	New model: Truss (U undoes)
Barra #: # tramos (U deshace)	Member #: # segments (U undoes)
{: plantilla creada (U deshace)	{: template created (U undoes)
{: plantilla agregada (U deshace)	{: template added (U undoes)
Viga / Marco	Beam / Frame
Plantilla...	Template...
¿Qué vas a dibujar?	What will you draw?
Guardar modelo como...	Save model as...
Nombre	Name
Modelo '}' guardado	Model '}' saved
Modelo '}' reemplazado	Model '}' replaced
Modelo '}' borrado	Model '}' deleted
No hay modelos guardados (Archivo > Guardar como)	No saved models (File > Save as)
No hay modelos guardados	No saved models
Abrir modelo	Open model
Abierto: } (U deshace)	Opened: } (U undoes)
Borrar modelo guardado	Delete saved model
Borrar '}'?	Delete '}'?
No, conservar	No, keep it
Si, borrar	Yes, delete
Escribe un nombre	Enter a name
Nombre demasiado largo (max #)	Name too long (max #)
Biblioteca llena (max #): borra un modelo guardado	Library full (max #): delete a saved model
No existe el modelo '}'	No model named '}'
No existe el modelo	No such model
Modelo invalido	Invalid model
Datos invalidos	Invalid data
Nodo # invalido	Invalid node #
Barra # invalida	Invalid member #
Ejemplo desconocido	Unknown example
Aceptar (ENTER)	OK (ENTER)
Cancelar (ESC)	Cancel (ESC)
OK (ENTER)	OK (ENTER)
Aviso	Notice
#  {	#  {
    {	    {
< { >	< { >
<{>	<{>
'{' no es un numero valido	'{' is not a valid number
'{' debe ser >= {	'{' must be >= {
'{' debe ser <= {	'{' must be <= {
Origen no válido	Invalid origin
Las separaciones deben ser positivas	Spacings must be positive
Grilla fuera de rango (máx. # {)	Gridlines out of range (max # {)
El modelo no tiene grilla	The model has no gridlines
Coordenadas no validas	Invalid coordinates
El nodo no existe	The node does not exist
Ya existe un nodo en esa posicion	There is already a node there
La barra ya existe	That member already exists
La barra no existe	The member does not exist
La barra resorte no admite cargas de barra	A spring member takes no member loads
Valores no validos	Invalid values
La posicion debe estar entre # y # {	Position must be between # and # {
La carga no puede ser cero	The load cannot be zero
Direccion no valida	Invalid direction
El momento no puede ser cero	The moment cannot be zero
Ángulo entre -# y #	Angle between -# and #
El tramo debe estar entre # y # {	The span must be within # and # {
El tramo debe tener b mayor que a	The span needs b greater than a
El error δ no puede ser cero	Misfit δ cannot be zero
δ demasiado grande para esta barra	δ too large for this member
Proyección no válida	Invalid projection
La variacion de temperatura no puede ser cero	Temperature change cannot be zero
Tipo de carga desconocido	Unknown load type
Barra vertical: sin proyección horizontal	Vertical member: no horizontal projection
Barra horizontal: sin proyección vertical	Horizontal member: no vertical projection
La carga ya no existe	The load no longer exists
Posicion no valida	Invalid position
Demasiado cerca de un nodo: usa el nodo existente	Too close to a node: use the existing one
Ya hay un nodo en ese punto	There is already a node at that point
La barra resorte no tiene sección	A spring member has no section
La barra rígida no se deforma: no aplica	Rigid member does not deform: not applicable
Cercha: solo axial. Pásela a marco con rótulas	Truss: axial only. Make it a hinged frame
EI relativo: use «Solo inercias»	Relative EI: use «Inertias only»
Tramos demasiado cortos: menos tramos	Segments too short: use fewer
El nodo # está sobre la barra	Node # lies on the member
κ debe estar entre # y #	κ must be between # and #
ν debe estar entre # y #	ν must be between # and #
G no puede ser negativo	G cannot be negative
Ángulo no válido	Invalid angle
El nodo no tiene rodillo inclinado	The node has no inclined roller
Las rigideces deben ser numeros >= #	Stiffnesses must be numbers >= #
Ingresa al menos una rigidez mayor que #	Enter at least one stiffness above #
Reacciones	Reactions
Axial N	Axial N
Cortante V	Shear V
Momento M	Moment M
Axial N [{]	Axial N [{]
Cortante V [{]	Shear V [{]
Momento M [{]	Moment M [{]
Deformada	Deflection
Ecuaciones	Equations
Mas de # nodos	More than # nodes
Mas de # nodos: pulsa R para recalcular	Over # nodes: press R to recalculate
Isostatica	Determinate
Hiperestatica g=#	Indeterminate g=#
hiperestatica	indeterminate
estructura inestable	unstable structure
Inestable	Unstable
Inestable: {	Unstable: {
No hay nodos: crea una barra con la herramienta Barra (B)	No nodes: draw a member with Member tool (B)
Falta un apoyo: la estructura es inestable. Usa Apoyo (A) sobre un nodo	Missing support: structure is unstable. Use Support (A) on a node
Falta un apoyo: la estructura es inestable	Missing support: the structure is unstable
{: mueve o borra uno de sus nodos	{: move or delete one of its nodes
{: conectalo con una barra o borralo	{: connect it to a member or delete it
{. Agrega apoyos o barras	{. Add supports or members
{. Revisa apoyos y rotulas	{. Check supports and hinges
{. Corrigelo con ENTER sobre la barra	{. Fix it with ENTER on the member
{ (aviso: residuo de equilibrio {	{ (warning: equilibrium residual {
Error interno al resolver: {	Internal solver error: {
No hay barras: crea una con la herramienta Barra (B)	No members: draw one with Member tool (B)
Salto de {: de { a { {	Jump in {: from { to { {
{ de x=# a #	{ from x=# to #
(lado {.)	({. side)
{ local={	local {={
{ (lado {.)	{ ({. side)
Barra #  x=# {	Member #  x=# {
rz: nudo articulado	rz: pinned joint
R=# { (plano {°)	R=# { (plane {°)
Nodo #: R = {, perpendicular al plano de {°	Node #: R = {, normal to the plane at {°
{ · sin cortante	{ · no shear
Cercha: {	Truss: {
{ = # en todas las barras	{ = # in all members
{ = # en toda la estructura	{ = # in the whole structure
Tracción (+) azul · Compresión (−) rojo	Tension (+) blue · Compression (−) red
Deformada /EI x {	Deflection /EI x {
Deformada x {	Deflection x {
Deformada x { (real)	Deflection x { (true)
sin desplazamientos	no displacements
flecha = sentido de la reaccion	arrow = direction of the reaction
Ampliada x#	Scaled x#
Real	True
Se recalcula solo al corregir. ESC: volver a modelar	Re-solves once fixed. ESC: back to model
Clasificacion: {	Classification: {
Desplazamientos nodales	Nodal displacements
Nodo	Node
(sin apoyos)	(no supports)
Esfuerzos en extremos de barra (convencion de la leyenda)	Member end forces (sign convention in legend)
Barra	Member
Extremo	End
Equilibrio global (cargas + reacciones)	Global equilibrium (loads + reactions)
Residuo relativo: {  (equilibrio correcto)	Relative residual: {  (equilibrium OK)
Residuo relativo: {  (REVISAR)	Relative residual: {  (CHECK)
Tabla de resultados	Results table
{ · Timoshenko	{ · Timoshenko
Barra #  (nodos #-#, L=# {)	Member #  (nodes #-#, L=# {)
Tramo #:  { <= x <= { {	Segment #:  { <= x <= { {
propio (CAS sin verificar)	built-in (CAS unverified)
CAS #/#, resto propio	CAS #/#, rest built-in
propio (CAS no disponible)	built-in (no CAS)
Ecuaciones por tramo	Equations by segment
Barra #/#  (< > cambia)	Member #/#  (< > switches)
N,V en {	N,V in {
M en {	M in {
θ en {	θ in {
y en {	y in {
x en { desde el nodo i	x in { from node i
x en {	x in {
Motor: {	Engine: {
Sin resultados	No results
Reacciones [{]	Reactions [{]
Reacciones [{] | apunta a barra o nodo	Reactions [{] | point at member or node
{ esc x# (+/-) | apunta o usa flechas	{ scale x# (+/-) | point or use arrows
Deformada /EI x# | +/- factor	Deflection /EI x# | +/- factor
Deformada real | # alterna, +/- factor	True deflection | # toggles, +/- factor
Deformada ampliada x# | # alterna, +/- factor	Scaled x# | # toggles, +/- factor
Tabla | flechas desplazan (izq/der: pagina)	Table | arrows scroll (left/right: page)
Ecs barra # | < > cambia barra, ^ v desplaza	Eqs member # | < > member, ^ v scroll
Unidades (menu Ajustes > Unidades): {. Internamente el modelo es kN, m, rad; solo cambia lo que se ve y se teclea.	Units (menu Settings > Units): {. Internally the model is in kN, m, rad; only what you see and type changes.
Ejes: x derecha, y arriba, giro + antihorario. Ejes locales: x de nodo i a j, y local = x girado # grados antihorario.	Axes: x right, y up, rotation + counterclockwise. Local axes: x from node i to j, local y = x turned # degrees counterclockwise.
N: + = TRACCION, - = compresion. Se dibuja hacia +y local.	N: + = TENSION, - = compression. Drawn towards local +y.
V: suma de fuerzas transversales a la izquierda de la seccion (+ hacia +y local). V = dM/dx.	V: sum of transverse forces left of the section (+ towards local +y). V = dM/dx.
M: + comprime la fibra +y local (viga horizontal: traccion abajo). El diagrama M se dibuja del lado TRACCIONADO.	M: + compresses the local +y fibre (horizontal beam: tension at bottom). The M diagram is drawn on the TENSION side.
Deformada: ampliada por el factor 'x N' o real (escala #). Selector Real / Ampliada arriba a la derecha, o tecla #.	Deflected shape: scaled by the factor 'x N' or true (scale #). True / Scaled selector at the top right, or key #.
Reacciones (magenta): flecha en el sentido de la fuerza que ejerce el apoyo; Mz + antihorario.	Reactions (magenta): arrow along the force exerted by the support; Mz + counterclockwise.
Circulos sobre la barra: puntos de V=# o M=#.	Circles on the member: points where V=# or M=#.
PESTAÑAS: # Estructura, # Diagramas, # Memoria (o clic arriba).	TABS: # Structure, # Diagrams, # Solution (or click at the top).
MEMORIA: arriba/abajo desplazan, izq/der cambian de capitulo, i o ENTER abre el indice, TAB elige el metodo, o abre sus opciones (redundantes, etc.), x comprueba con el CAS el sistema del metodo, ESC vuelve a Estructura.	SOLUTION: up/down scroll, left/right change chapter, i or ENTER opens the index, TAB picks the method, o opens its options (redundants, etc.), x checks the method's system with the CAS, ESC returns to Structure.
CAMPOS numericos: aceptan operaciones, p. ej. #*#, #/#, sqrt(#), #^#, (#+#)*#, pi.	Numeric FIELDS: accept expressions, e.g. #*#, #/#, sqrt(#), #^#, (#+#)*#, pi.
TECLAS: r Reac, n N, v V, m M, d Deformada, t Tabla, e Ecuaciones, TAB siguiente vista.	KEYS: r Reac, n N, v V, m M, d Deflection, t Table, e Equations, TAB next view.
w (o menú Vista): Buscar x, dónde N, V, M, θ o y vale un valor dado.	w (or View menu): Find x, where N, V, M, θ or y takes a given value.
+/- escala del diagrama o factor de la deformada; # = deformada real.	+/- diagram scale or deflection factor; # = true deflection.
Flechas: izq/der mueven el cursor por la barra, arriba/abajo cambian de barra. f encuadrar, z/x zoom. ESC quita el cursor y luego vuelve a modelar.	Arrows: left/right move the cursor along the member, up/down change member. f fit, z/x zoom. ESC removes the cursor, then returns to modelling.
Leyenda de signos	Sign conventions
Ayuda - App Estructural	Help - App Estructural
Autor: Adrián Castro Ramírez	Author: Adrián Castro Ramírez
Análisis estructural #D de vigas, marcos y cerchas por el método de rigidez directa, con diagramas N, V, M y deformada.	#D structural analysis of beams, frames and trusses by the direct stiffness method, with N, V, M diagrams and deflected shape.
Supuestos: elementos Euler-Bernoulli, pequeñas deformaciones, material lineal elástico, análisis #D estático (sin P-Δ). El cortante (Timoshenko) es opcional.	Assumptions: Euler-Bernoulli elements, small deformations, linear elastic material, #D static analysis (no P-Δ). Shear (Timoshenko) is optional.
(gráfica: siga bajando)	(plot: keep scrolling down)
(gráfica: suba para verla)	(plot: scroll up to see it)
^v < > capítulo | i índice	^v < > chapter | i index
^v < > cap. | i índice | x CAS	^v < > chap. | i index | x CAS
^v < > cap. | i índice | o opc.	^v < > chap. | i index | o opts
<> cap. | i índice | o opc. | x CAS	<> chap. | i index | o opts | x CAS
CAS: coincide	CAS: matches
CAS: NO coincide	CAS: does NOT match
CAS: sin comprobar (ver al final)	CAS: not checked (see at the end)
No hay resultados que comprobar	No results to check
No hay resultados	No results
Índice de la memoria	Solution index
Método de la memoria	Solution method
Extra: {	Extra: {
{ (no aplica)	{ (n/a)
Rigidez matricial	Matrix stiffness
Método de las fuerzas	Force method
Pendiente-deflexión	Slope-deflection
Hardy Cross	Hardy Cross
Kani	Kani
Takabeya	Takabeya
Tres momentos	Three-moment equation
Castigliano (trabajo mínimo)	Castigliano (least work)
Doble integración	Double integration
Macaulay	Macaulay
Área-momento	Moment-area
Viga conjugada	Conjugate beam
Trabajo virtual	Virtual work
Energía de deformación	Strain energy
Castigliano (deflexiones)	Castigliano (deflections)
Equilibrio y estabilidad	Equilibrium and stability
Método de los nudos	Method of joints
Secciones (Ritter)	Method of sections
Matriz de equilibrio y Henneberg	Equilibrium matrix, Henneberg
Aproximado: cargas verticales	Approximate: vertical loads
Aproximado: portal	Approximate: portal
Aproximado: voladizo	Approximate: cantilever
Líneas de influencia	Influence lines
Cierre de holgura	Gap closure
Esfuerzos en una sección	Internal forces at a section
Condición de cortante	Storey shear condition
Resultados en letras	Results in symbols
Opciones del método	Method options
Valor [{]	Value [{]
Valor	Value
Debe estar entre { y { {	Must be between { and { {
Debe ser >= {	Must be >= {
Debe ser <= {	Must be <= {
Escribir (vale {)	Type it (now {)
Automático	Automatic
Automática	Automatic
Listo	Done
Marque exactamente # (lleva #).	Mark exactly # (now #).
Redundantes #/#	Redundants #/#
Redundantes	Redundants
Términos	Terms
Punto de inflexión	Inflection point
Reparto del cortante	Shear distribution
Áreas de las columnas	Column areas
Sentido del tope	Stop direction
Holgura h	Gap h
Punto y dirección	Point and direction
Camino de la carga	Load path
Respuesta	Response
Barra de la sección	Member of the section
x en la sección	x of the section
Barra que se quita	Member to remove
Nudo inicial	Starting joint
Nudo #	Joint #
Barra buscada	Member wanted
Corte	Cut
x desde el nodo i	x from node i
Luz de referencia L	Reference span L
Precisión de la iteración	Iteration precision
# % del mayor momento	# % of largest moment
Máxima (#e-#)	Maximum (#e-#)
M y N	M and N
Solo M	M only
M, N y V	M, N and V
M y N (sin V)	M and N (no V)
#·L (empotrada)	#·L (fixed)
Interiores el doble	Interior double
Por ancho tributario	By tributary width
Reales	Actual
Iguales	Equal
A la derecha	To the right
A la izquierda	To the left
Hacia arriba	Upwards
Hacia abajo	Downwards
R{ de nodo #	R{ at node #
M de nodo #	M at node #
M en i de barra #	M at i of member #
M en j de barra #	M at j of member #
N de barra #	N of member #
{ de nodo #	{ at node #
{ en la sección	{ at the section
Barra # (#-#)	Member # (#-#)
Barra # (L = # {)	Member # (L = # {)
Barra # (y = {)	Member # (y = {)
Barras { (y = {)	Members { (y = {)
Barras {	Members {
Barra #	Member #
{ x de { a { {  {	{ x from { to { {  {
{ (constante)	{ (constant)
{  salto: de { a {	{  jump: {→{
{: ¿dónde vale tanto?	{: where is this value?
Magnitud	Quantity
Alcance	Scope
No hay ningún x con {.	No x with {.
En la barra #, { va de { a { {.	In member #, { ranges { to { {.
En todas las barras, { va de { a { {.	Over all members, { ranges { to { {.
{  (# resultado)	{  (# result)
{  (# resultados)	{  (# results)
el CAS no está disponible	CAS not available
Acero	Steel
Concreto #	Concrete #
Aluminio	Aluminium
Madera	Timber
Rectangular	Rectangular
Rect	Rect
Circular	Circular
Circ	Circ
Tubo circular	Circular tube
Tubo	Tube
Tubo rectangular	Rectangular tube
Caja	Box
Perfil I	I section
Perfil T	T section
Rect {	Rect {
Circ {	Circ {
Tubo {	Tube {
Caja {	Box {
b base	b width
h canto	h depth
d ext.	d outer
t pared	t wall
bf ala	bf fl.
tf ala	tf fl.
tw alma	tw web
b base {	b width {
d ext. {	d outer {
t pared {	t wall {
bf ala {	bf fl. {
tf ala {	tf fl. {
tw alma {	tw web {
Sección desconocida	Unknown section
Las medidas deben ser mayores que #	Dimensions must be greater than #
La pared t debe ser menor que d/#	Wall t must be less than d/#
La pared t es demasiado gruesa	Wall t is too thick
Las alas no caben: tf debe ser menor que h/#	Flanges do not fit: tf must be < h/#
El alma tw no puede ser más ancha que el ala	Web tw cannot be wider than the flange
El ala tf debe ser menor que h	Flange tf must be less than h
E no puede ser negativo	E cannot be negative
Material	Material
E (#=mat.)	E (#=mat.)
Sección: {	Section: {
Catálogo: tipo de sección	Catalog: section type
Libre	Free
Rodillo	Roller
Viga	Beam
Luces (m)	Spans (m)
Luces ({)	Spans ({)
Apoyo inicial	First support
Interiores	Interior
Apoyo final	Last support
Volado izq.	L. overhang
Volado der.	R. overhang
Pórtico	Portal frame
Vanos (m)	Bays (m)
Vanos ({)	Bays ({)
Pisos (m)	Storeys (m)
Pisos ({)	Storeys ({)
Base	Base
Empotrada	Fixed
Articulada	Pinned
w vigas {	w beams {
Pratt	Pratt
Howe	Howe
Warren	Warren
Warren+mont.	Warren+vert.
Cordón sup.	Top chord
Plano	Flat
Dos aguas	Gable
Luz ({)	Span ({)
Altura ({)	Height ({)
H extremos	End height
Paneles	Panels
Cargado	Loaded
Inferior	Bottom
Superior	Top
Arco	Arch
Forma	Shape
Parabólico	Parabolic
Flecha ({)	Rise ({)
Tramos	Segments
Apoyos	Supports
Biarticulado	Two-hinged
Triarticulado	Three-hinged
w horiz. {	w horiz. {
w {/m	w {/m
Reemplazar	Replace
Agregar der.	Add right
Al crear	On create
Lista	List
}: escriba las medidas	}: enter the dimensions
}: en '}' va un entero antes de @ (#@#)	}: in '}' put a whole number before @ (#@#)
}: para repetir use @ (#@#)	}: to repeat use @ (#@#)
}: las medidas deben ser positivas	}: dimensions must be positive
}: '}' no es un número	}: '}' is not a number
}: cada medida debe ser al menos # {	}: each dimension must be at least # {
}: cada medida debe ser como máximo # {	}: each dimension must be at most # {
}: máximo # medidas	}: at most # dimensions
}: escriba al menos una medida	}: enter at least one dimension
{: escriba un número	{: enter a number
{ debe estar entre { y { {	{ must be between { and { {
{: entero de # a #	{: whole number from # to #
Los volados deben ser # o positivos	Overhangs must be # or positive
Volado fuera de rango ({)	Overhang out of range ({)
Inestable: la viga no tiene apoyos	Unstable: the beam has no supports
Inestable: falta un apoyo articulado o empotrado (fija en X)	Unstable: needs a pinned or fixed support (to hold X)
Inestable: con un solo apoyo debe ser empotrado	Unstable: a single support must be fixed
Demasiados nodos (#): máximo #	Too many nodes (#): max #
La luz	The span
La altura	The height
La flecha	The rise
Pratt y Howe piden un número par de paneles	Pratt and Howe need an even number of panels
Warren solo con cordón superior plano	Warren only with a flat top chord
H extremos debe ser # o positiva	End height must be # or positive
H extremos: # o al menos # {	End height: # or at least # {
H extremos no puede pasar la altura central	End height cannot exceed mid height
Arco circular: la flecha no pasa de media luz	Circular arch: rise at most half the span
La flecha no puede pasar de # veces la luz	Rise cannot exceed # times the span
Triarticulado: use tramos pares (rótula en la clave)	Three-hinged: use even segments (crown hinge)
Plantilla desconocida	Unknown template
{: opción no válida	{: invalid option
La carga debe ser un número razonable	The load must be a reasonable number
Demasiados nodos: máximo #	Too many nodes: max #
Inestable con esos apoyos	Unstable with those supports
# nodos, # barras	# nodes, # members
Más de # nodos: R	Over # nodes: R
Más de # nodos: pulse R	Over # nodes: press R
Poligonal: se aparta # { del arco	Polygon: # { off the arc
(#x tramos: #/#)	(#x segments: #/#)
Plantilla: {	Template: {
{ (#@# = #, #, #)	{ (#@# = #, #, #)
Modelo grande	Large model
Quedarán # nodos. Con más de # no se recalcula solo: pulse R para resolver.	It will have # nodes. Over # it does not re-solve by itself: press R.
Crear de todos modos	Create anyway
Volver	Back
Grilla X Y	X Y gridlines
Grilla	Gridlines
Sep. X ({)	X spacing ({)
Sep. Y ({)	Y spacing ({)
Origen X	X origin
Origen Y	Y origin
Aplicar	Apply
Quitar	Remove
Se quitará la grilla	Gridlines will be removed
# x # ejes	# x # axes
Lineal	Linear
Parábola	Parabolic
Toda	Whole
Cartela en i	Haunch at i
Cartela en j	Haunch at j
# cartelas	# haunches
Solo inercias (I)	Inertias only (I)
Inercia	Inertia
Variación	Variation
{ en i {	{ at i {
{ en j {	{ at j {
{ centro {	{ mid {
Cartela ({)	Haunch ({)
Tramos (#-#)	Segs. (#-#)
Quedarán # nodos	# nodes total
Quedarán # nodos (máx. #)	# nodes total (max #)
Aproximado: # tramos	Approx.: # segments
prismáticos. Error de	prismatic. Stiffness
rigidez < # %	error < # %
rigidez ≈ # %	error ≈ # %
Perfil: canto equiv.	Profile: equiv. depth
Barra # variable: { (L=# {)	Member # variable: { (L=# {)
Sección variable	Variable section
Sección variable: barra #	Variable section: member #
Variación desconocida	Unknown variation
Alcance desconocido	Unknown scope
Tramos: un entero de # a #	Segments: a whole number # to #
Las inercias deben ser mayores que #	Inertias must be greater than #
Los cantos deben ser mayores que #	Depths must be greater than #
El largo de cartela debe ser mayor que #	Haunch length must be greater than #
La cartela es más larga que la barra	The haunch is longer than the member
Dos cartelas: largo máximo L/#	Two haunches: max length L/#
Se necesitan al menos # tramos	At least # segments are needed
No hay nodos: agregue nodos y barras	No nodes: add nodes and members
El nodo # tiene coordenadas no validas	Node # has invalid coordinates
La barra # referencia un nodo inexistente	Member # refers to a missing node
La barra # tiene longitud cero	Member # has zero length
La barra # no tiene modulo E valido	Member # has no valid modulus E
La barra # no tiene area A valida	Member # has no valid area A
La barra # no tiene inercia I valida	Member # has no valid inertia I
Direccion de carga no valida en la barra #	Invalid load direction on member #
Carga puntual no valida en la barra #	Invalid point load on member #
Momento puntual no valido en la barra #	Invalid point moment on member #
Momento repartido no valido en la barra #	Invalid distributed moment on member #
Carga distribuida no valida en la barra #	Invalid distributed load on member #
Carga termica no valida en la barra #	Invalid thermal load on member #
La carga termica de la barra # tiene gradiente y necesita el canto h > #	Member #: thermal gradient needs depth h > #
Tipo de carga desconocido en la barra #	Unknown load type on member #
El nodo # no esta conectado a ninguna barra	Node # is not connected to any member
El nodo # tiene un momento aplicado y todas sus barras son articuladas: mecanismo	Node # has a moment but all its members are hinged: mechanism
Inestable: mecanismo ({){	Unstable: mechanism ({){
mecanismo ({)	mechanism ({)
falta # restriccion	# restraint missing
faltan # restricciones	# restraints missing
Hiperestatica de grado #	Indeterminate, degree #
{. Revise cerca del nodo #	{. Check near node #
{ (movimiento { sin restringir)	{ ({ motion unrestrained)
de giro	rotation
horizontal	horizontal
vertical	vertical
Matriz de rigidez singular cerca del nodo # (GDL {)	Singular stiffness matrix near node # (DOF {)
No mezcle barras con EI relativo y barras con E, A, I reales: ponga EI relativo en todas las de marco (las de cercha necesitan E·A real)	Do not mix relative-EI members with real E, A, I: set relative EI on all frame members (truss members need real E·A)
Con EI relativo no se admiten asentamientos ni temperatura (ni error de fabricación): use E, A, I reales	Relative EI allows no settlements or temperature (or misfit): use real E, A, I
rodillo del nodo #	roller at node #
]==]

local D, PAT, cache, ncache = nil, {}, {}, 0
local usadas = {}
I.usadas = usadas

local function esc(s) return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end

-- numeros -> "#" (quedan en la lista, en orden)
local function normalizar(s, nums)
  return (s:gsub("%d+%.?%d*", function(n)
    local punto = ""
    if n:sub(-1) == "." then n, punto = n:sub(1, -2), "." end
    nums[#nums + 1] = n
    return "#" .. punto
  end))
end

local function cargar()
  D = {}
  for es, en in DIC:gmatch("([^\t\n]+)\t([^\n]*)") do
    local nums = {}
    local k = normalizar(es, nums)
    if #nums > 0 then en = normalizar(en, {}) end
    D[k] = en
    if k:find("[{}]") then
      local p = { k = k, v = en, n = #k:gsub("[{}]", ""), raw = {} }
      p.pat = "^" .. esc(k):gsub("[{}]", function(c) p.raw[#p.raw + 1] = c == "}"; return "(.-)" end) .. "$"
      -- los prefijos de renglon de menu van antes que todo lo demas
      if k:find("^#  ") or k:find("^    ") or k:find("^%[") then p.n = p.n + 1000 end
      PAT[#PAT + 1] = p
    end
  end
  table.sort(PAT, function(a, b)
    if a.n ~= b.n then return a.n > b.n end
    return a.k < b.k
  end)
  I.dic = D
end

local function tr(k)
  local v = D[k]
  if v then usadas[k] = true; return v end
  if k:find("\n", 1, true) then
    return (k:gsub("[^\n]+", tr))
  end
  for i = 1, #PAT do
    local p = PAT[i]
    local c = { k:match(p.pat) }
    if c[1] then
      usadas[p.k] = true
      for j = 1, #c do if not p.raw[j] then c[j] = tr(c[j]) end end
      local n = 0
      return (p.v:gsub("[{}]", function() n = n + 1; return c[n] end))
    end
  end
  return k
end

function I.t(s)
  if not I.en or type(s) ~= "string" then return s end
  local r = cache[s]
  if r then return r end
  if not s:find("[%a\128-\255]") then return s end
  local nums, n = {}, 0
  r = tr(normalizar(s, nums)):gsub("#", function() n = n + 1; return nums[n] end)
  if ncache > 500 then cache, ncache = {}, 0 end     -- coordenadas del cursor: no crece sin limite
  cache[s], ncache = r, ncache + 1
  return r
end

function I.poner(en)
  I.en = en and true or false
  if I.en and not D then cargar() end
end

local real, proxy
function I.gc(gc)
  real = gc
  if not proxy then
    proxy = setmetatable({}, { __index = function(t, k)     -- lo demas pasa directo al gc
      t[k] = function(_, ...) return real[k](real, ...) end
      return t[k]
    end })
    function proxy:getStringWidth(s) return real:getStringWidth(I.crudo and s or I.t(s)) end
    function proxy:drawString(s, x, y, b) return real:drawString(I.crudo and s or I.t(s), x, y, b) end
  end
  return proxy
end

return I
