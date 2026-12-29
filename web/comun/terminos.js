// terminos.js - Qué significa cada símbolo, sigla u opción de las apps.
// Cada línea es «símbolo|otro símbolo: significado». Un significado puesto en el módulo manda sobre el general de la app.
// De aquí salen las notas de los resultados, las leyendas de las tablas y del paso a paso, y la ayuda de los campos y de las opciones.
// Al agregar un cálculo o un dato nuevo, agregue aquí lo que no se explique solo.

import { h, mate } from './ui.js';

const lee = (s) => { const m = new Map(); for (const l of s.split('\n')) { const i = l.indexOf(': '); if (i > 0) for (const k of l.slice(0, i).split('|')) m.set(k.trim(), l.slice(i + 2).trim()); } return m; };
const cada = (o) => Object.fromEntries(Object.entries(o).map(([k, s]) => [k, lee(s)]));

// ---------------------------------------------------------------- símbolos por app; _ vale para todos sus módulos
const SIMB = {
  canales: cada({
    _: `Σ: suma de
ΣK: suma de las capacidades de conducción de las subsecciones
ΣA: suma de las áreas de las subsecciones
z: talud: horizontal por cada 1 vertical
g: gravedad, 9.81 m/s²
y: tirante: profundidad del agua
A|Área: área mojada: la parte de la sección que ocupa el agua
P|Perímetro mojado: perímetro mojado: contorno de la sección en contacto con el agua
T: ancho de la superficie libre del agua (espejo)
R|R = A/P|Radio hidráulico: radio hidráulico: área entre perímetro mojado
Dh|Dh = A/T: tirante hidráulico: área entre ancho de la superficie
V|Velocidad: velocidad media del agua, Q/A
V²/2g: carga de velocidad: la energía de movimiento, en metros de agua
E: energía específica: tirante más carga de velocidad
E1: energía específica en la sección 1
E2: energía específica en la sección 2
E1': energía específica en 1 con el agua represada
Emin: energía específica mínima: la del flujo crítico
α: coeficiente de Coriolis: corrige la energía porque la velocidad no es igual en toda la sección
β: coeficiente de Boussinesq: corrige la cantidad de movimiento por la misma razón
Q|Caudal Q: caudal: volumen de agua que pasa por segundo
q: caudal por metro de ancho
n: coeficiente de rugosidad de Manning
C: coeficiente de Chézy
S0|Pendiente S0: pendiente del fondo
Sf: pendiente de fricción: energía que se pierde por metro de canal
Sc|Pendiente crítica: pendiente con la que el flujo uniforme sería crítico
K: capacidad de conducción de la sección: caudal dividido entre la raíz de la pendiente
Fr|Froude: número de Froude: menor que 1 es subcrítico (lento), mayor que 1 es supercrítico (rápido)
Fr1: número de Froude antes del resalto; mayor que 1 es flujo rápido
Fr2: número de Froude después del resalto; menor que 1 es flujo lento
yc|Tirante crítico: tirante crítico: el de energía mínima, con Froude igual a 1
yc1: tirante crítico en la sección 1
yc2: tirante crítico en la sección 2
yn|Tirante yn: tirante normal: el del flujo uniforme, cuando la profundidad no cambia a lo largo del canal
y1: tirante en la sección 1, aguas arriba
y2: tirante en la sección 2, aguas abajo
M: fuerza específica: suma del empuje y la cantidad de movimiento del agua, dividida entre su peso específico
Fuerza γ·M: empuje más cantidad de movimiento del agua
ȳ: profundidad del centroide del área mojada bajo la superficie
γ: peso específico del agua, 9.81 kN/m³
τ0|τ0 = γ·R·S0|Cortante medio τ0: esfuerzo cortante medio: arrastre del agua sobre el fondo y las paredes
ΔE|Pérdida ΔE: energía que se pierde en el resalto
hf: pérdida de energía entre las dos secciones
L: longitud del resalto
Altura y2 - y1: cuánto sube el agua en el resalto
Eficiencia E2/E1: parte de la energía que queda después del resalto
Potencia|Potencia disipada: potencia que el agua pierde en turbulencia
Tipo: clase de resalto según el número de Froude de entrada
Caudal crítico: caudal que pasa en flujo crítico con ese tirante
yc sección única: tirante crítico si se ignoran los bancos y se toma una sola sección
Fondo b|b: ancho del fondo
b/y: relación entre el ancho del fondo y el tirante
Llenado y/alto: qué parte de la altura del conducto ocupa el agua
Sub.: subsección: cada parte en que los bancos dividen el canal
k: número de la iteración
f: lo que falta para cumplir la ecuación; al final queda casi en cero
θ: ángulo del agua en el conducto circular, visto desde el centro
D: diámetro
u: valor auxiliar de la parábola, 4y/T
z1: talud izquierdo: horizontal por cada 1 vertical
z2: talud derecho: horizontal por cada 1 vertical
T0: ancho de referencia de la parábola
y0: altura de referencia de la parábola
a: semieje horizontal de la elipse
c: semieje vertical de la elipse
x: distancia desde el inicio del cálculo
z fondo: nivel del fondo del canal
dy/dx: cambio del tirante a lo largo del canal
dx: tramo muy pequeño de canal
dy: cambio muy pequeño del tirante
Perfil: tipo de perfil: la letra es la pendiente (M suave, S fuerte, C crítica, H horizontal, A adversa) y el número la zona (1 sobre los dos tirantes, 2 entre ellos, 3 debajo)
Se calcula hacia: lado hacia donde avanza el cálculo desde el tirante conocido
Tirante final: tirante en el último punto calculado
Bordo libre: altura del canal que queda sobre el agua, por seguridad
Altura total: tirante más bordo libre
Profundidad total: tirante más bordo libre
Holgura disponible: distancia del agua a la corona del canal`,
    su3: `Pi: perímetro mojado de cada tramo
ni: rugosidad de cada tramo
Ri: radio hidráulico de cada tramo
Método: forma de combinar las rugosidades de los tramos en una sola
Horton-Einstein: n equivalente si la velocidad es igual en todos los tramos
Pavlovskii: n equivalente si se suman las fuerzas de resistencia de los tramos
Lotter: n equivalente si se suman los caudales de los tramos
Promedio por P: n promediado según el perímetro mojado de cada tramo`,
    en4: `y1: tirante antes del resalto (conjugado menor)
y2: tirante después del resalto (conjugado mayor)`,
    en3: `y2: tirante conjugado: el otro tirante con la misma fuerza específica
Mmin: menor fuerza específica posible: la del flujo crítico`,
    en2: `y1: tirante alterno rápido: misma energía, flujo supercrítico
y2: tirante alterno lento: misma energía, flujo subcrítico`,
    di1: `Tirante y: profundidad del agua
z: talud: horizontal por cada 1 vertical
C: coeficiente del USBR (Oficina de Recuperación de EE. UU.) para el bordo libre, según el caudal`,
    di2: `C: coeficiente del USBR (Oficina de Recuperación de EE. UU.) para el bordo libre, según el caudal`,
    fg2: `L: longitud total del perfil
N: número de tramos
Δx: largo de cada tramo`,
    fg5: `M: exponente hidráulico del flujo crítico
N: exponente hidráulico del flujo uniforme
J: exponente auxiliar, N/(N − M + 1)
u: tirante entre tirante normal, y/yn
v: valor auxiliar, u elevado a N/J`,
    fg6: `C: coeficiente de Chézy
η: tirante entre tirante normal, y/yn
φ: función de Bresse para ese valor de η`,
    ob1: `a|Abertura a: abertura de la compuerta
b: ancho de la compuerta u orificio
Cc: coeficiente de contracción: cuánto se angosta el chorro después de la compuerta
Cd: coeficiente de descarga: corrige el caudal ideal
y1: tirante antes de la compuerta; en el resalto, el de la vena contraída
y2|Vena contraída y2: tirante del chorro donde es más angosto (vena contraída)
y: tirante conjugado de la vena contraída
Tirante sobre la vena: nivel del agua sobre la vena contraída cuando la descarga está ahogada
V2: velocidad en la vena contraída
Fr2: número de Froude en la vena contraída
F|Fuerza F: fuerza del agua sobre la compuerta
A|Área: área del orificio
Velocidad media Q/A: caudal entre el área del orificio
h: carga: del agua al centro del orificio
hc: carga hasta el centro del orificio
h1: carga hasta el borde superior
h2: carga hasta el borde inferior`,
    ob2: `y1: tirante antes del resalto
y2: tirante después del resalto
y rápido: tirante del flujo supercrítico, calculado desde arriba
y lento: tirante del flujo subcrítico, calculado desde abajo
M rápido|M1: fuerza específica del flujo rápido
M lento|M2: fuerza específica del flujo lento; el resalto se forma donde las dos son iguales`,
    ob3: `s: distancia medida sobre la pendiente
d|Tirante d: tirante medido perpendicular al fondo
H: energía total medida desde el pie
θ: ángulo del fondo con la horizontal
dc|Crítico dc: tirante crítico
dn|Normal dn: tirante normal
Altura de caída: desnivel entre el inicio y el pie
Pérdida de energía: energía que se pierde por fricción en la rápida`,
    ob4: `y1: tirante al pie, antes del resalto
y2: tirante conjugado en el cuenco
V1: velocidad al pie
TW: tirante aguas abajo del cuenco
C: factor del tipo de cuenco sobre el tirante conjugado
LB|Longitud LB: longitud del cuenco disipador
z1|Cota del piso z1: nivel del piso del cuenco
h1: altura de los dados de entrada
h3: altura de los dados intermedios
h4|Umbral final h4: altura del umbral al final del cuenco
Altura de muro h5: altura de los muros sobre el tirante conjugado`,
    ob5: `D|Número de caída D: número de caída: compara el caudal con la altura de la caída
Ld|Longitud de caída Ld: distancia del borde a donde cae el chorro
yp|Tirante de la poza yp: profundidad del agua detrás del chorro
y1: tirante al pie de la caída
y2: tirante conjugado, después del resalto
Longitud del resalto: largo del resalto después de la caída
Longitud total: caída del chorro más resalto
yc arriba: tirante crítico en el borde de la caída
Pérdida en la caída: energía perdida entre el borde y el pie
Pérdida total: energía perdida en la caída y el resalto`,
    af1: `h|Carga h: carga: altura del agua sobre la cresta
ha|Carga de velocidad ha: carga de velocidad del agua que llega
H: carga total: h más la carga de velocidad
L: longitud de la cresta
P: altura de la cresta sobre el fondo
B: ancho del canal de llegada
n: número de contracciones laterales
C: coeficiente del vertedero
Cd: coeficiente de descarga
θ: ángulo del vertedero triangular
V: velocidad de llegada
Caudal por metro: caudal entre la longitud de la cresta`,
    af2: `W|Garganta W: ancho de la garganta, que da nombre al tamaño
ha|Carga ha: carga medida en la entrada convergente
hb: carga medida en la garganta
Sumergencia hb/ha|Sumergencia: si pasa del límite, el agua de abajo frena el flujo y la fórmula libre ya no sirve
Ecuación en m y m³/s: fórmula del tamaño elegido, con ha en metros
C: coeficiente del tamaño
n: exponente del tamaño
Q máximo: mayor caudal que admite ese tamaño`,
    af3: `N.º: número de la vertical o franja
b: ancho de la franja
h: profundidad en la vertical
V: velocidad media de la franja
a: área de la franja
q: caudal de la franja
Velocidad media: caudal total entre área total
V0.6: velocidad medida al 60 % de la profundidad
V0.2: velocidad medida al 20 % de la profundidad
V0.8: velocidad medida al 80 % de la profundidad`,
    af4: `ΔH|Desnivel ΔH: desnivel entre las dos superficies de agua
D|Diámetro D: diámetro interior del tubo
f|f de Darcy: factor de fricción de Darcy
Re: número de Reynolds: mayor que 4000 es flujo turbulento
ε: rugosidad de la pared del tubo
ν: viscosidad cinemática del agua
L: longitud del tubo
Pérdida por fricción: energía perdida por el roce en el tubo
Pérdidas locales: energía perdida en entrada, codos y salida
zc: altura de la cima sobre el nivel de arriba
Lc: longitud hasta la cima
ΣKc: pérdidas locales hasta la cima
p|Presión relativa: presión en la cima respecto a la atmosférica; negativa es succión
Carga p/γ: presión en la cima, en metros de agua
Presión absoluta: presión atmosférica más relativa; si se acerca a cero, el sifón se corta`,
    la1: `λ|Escala: escala: medida del prototipo entre la del modelo
Lp: longitud en el prototipo
Lm: longitud en el modelo
Prototipo: la obra real
Modelo: la maqueta del laboratorio
Magnitud: lo que se mide
Reynolds modelo: número de Reynolds en el modelo; conviene que sea turbulento`,
  }),
  suelos: cada({
    _: `Σ: suma de
g: gravedad, 9.81 m/s²
Mw: masa de agua
Ms: masa de sólidos (suelo seco)
M: masa del suelo húmedo
V: volumen del suelo
w: humedad: masa de agua entre masa de sólidos
w %: humedad, en porcentaje
ρ: densidad húmeda
ρd: densidad seca
ρw: densidad del agua
γ: peso unitario húmedo
γd: peso unitario seco
γsat: peso unitario saturado
γ': peso unitario sumergido: saturado menos el del agua
γw: peso unitario del agua, 9.81 kN/m³
e: relación de vacíos: volumen de vacíos entre volumen de sólidos
n: porosidad: volumen de vacíos entre volumen total
Sr: grado de saturación: parte de los vacíos que tiene agua
Gs: gravedad específica de los sólidos: su densidad entre la del agua
GC: grado de compactación: densidad seca lograda entre la máxima
u|u kPa: presión del agua en los poros
σ: esfuerzo total
σ': esfuerzo efectivo: total menos presión del agua; es el que cargan los granos
Δh: carga de agua que se pierde
i: gradiente hidráulico: carga perdida entre distancia recorrida
ic: gradiente crítico: con ese el suelo pierde su peso y se levanta
k: permeabilidad: qué tan fácil pasa el agua
FS: factor de seguridad
Franja %: porcentajes que permite la norma en ese tamiz
Pasa %: porcentaje que pasa el tamiz; con * es interpolado
Tamiz: abertura de la malla
Cu: coeficiente de uniformidad, D60/D10: alto quiere decir tamaños variados
Cc: coeficiente de curvatura, D30²/(D10·D60)
D10: diámetro por debajo del cual está el 10 % del suelo
D30: diámetro por debajo del cual está el 30 % del suelo
D60: diámetro por debajo del cual está el 60 % del suelo
P: porcentaje que pasa`,
    FA1: `Mhúmeda: masa de la lata con suelo húmedo
Mseca: masa de la lata con suelo seco
Mtara: masa de la lata vacía
n: número de latas`,
    FA2: `Mfw: masa del frasco lleno de agua
Mfws: masa del frasco con agua y suelo
K: corrección por temperatura
T: temperatura del ensayo`,
    FA3: `Mp: masa del suelo con parafina
Msum: masa sumergida en agua
ρp: densidad de la parafina
V1: volumen del suelo con parafina
Vp: volumen de la parafina`,
    FA5: `w1: humedad inicial
w2: humedad final
ΔMw: agua que se agrega o se retira`,
    FA6: `Dr: compacidad (densidad) relativa: 0 % es lo más suelto y 100 % lo más denso
Estado: qué tan densa está la arena según su compacidad relativa
emax: relación de vacíos en el estado más suelto
emin: relación de vacíos en el estado más denso
γdmin: peso seco en el estado más suelto
γdmax: peso seco en el estado más denso`,
    GR1: `mm: abertura del tamiz en milímetros
Ret. g: masa retenida, en gramos
% ret: porcentaje retenido en ese tamiz
% ac.: porcentaje retenido acumulado: suma desde el tamiz más grande
% pasa: porcentaje que pasa el tamiz
corr.: porcentaje que pasa, corregido para que el tamiz de 3" sea el 100 %
P4: porcentaje que pasa el tamiz N°4
P200: porcentaje que pasa el tamiz N°200
D: diámetro que se busca en la curva
D1|P1: punto de la curva justo por encima
D2|P2: punto de la curva justo por debajo
MF: módulo de finura: a mayor valor, arena más gruesa`,
    GR5: `Costo: costo de una tonelada de la mezcla
A|B|C: cada material que se mezcla
p: proporción de cada material en la mezcla`,
    PL1: `IF: índice de flujo: pendiente de la curva de golpes
LL: límite líquido: humedad en que el suelo pasa a comportarse como líquido
LP: límite plástico: humedad en que el rollito de 3 mm se agrieta
IP: índice de plasticidad: límite líquido menos límite plástico
IL: índice de liquidez: dónde está la humedad natural entre los dos límites
IC: índice de consistencia
N: golpes de la copa de Casagrande
Estado: consistencia del suelo con su humedad natural`,
    CL1: `Símbolo: grupo SUCS: G grava, S arena, M limo, C arcilla, O orgánico, Pt turba; W bien gradada, P mal gradada, L baja plasticidad, H alta plasticidad
F: finos: porcentaje que pasa el tamiz N°200
F200: finos: porcentaje que pasa el tamiz N°200`,
    CL2: `Grupo: grupo AASHTO: de A-1 a A-3 son granulares y de A-4 a A-7 limos y arcillas; el número entre paréntesis es el índice de grupo
Material: tipo de suelo que suele haber en ese grupo
Calidad: qué tan bueno es bajo un pavimento
F: porcentaje que pasa el tamiz N°200
IG: índice de grupo: a mayor valor, peor suelo de fundación`,
    CO1: `ρ húmeda: densidad con su agua
ρd g/cm³: densidad seca
Mmolde: masa del molde vacío`,
    CO4: `M1: masa del frasco con arena, antes
M2: masa del frasco con arena, después
Mcono: arena que llena el cono
Mhoyo: arena que llenó el hoyo
ρarena: densidad de la arena del ensayo
Msuelo: suelo húmedo sacado del hoyo
ρdmáx: densidad seca máxima del Proctor`,
    CO2: `ρdt: densidad seca del material total
ρdf: densidad seca de la parte fina
PF: porcentaje de material fino
PC: porcentaje de sobretamaño (grava gruesa)
GM: gravedad específica bulk (con sus poros) de la grava
wt: humedad del material total
wf: humedad de la parte fina
wc: humedad de la grava`,
    CO6: `V: volumen compactado
γdmáx: peso seco máximo del Proctor
γb: peso unitario húmedo en el banco
γdb: peso unitario seco en el banco
wb: humedad en el banco
Vb: volumen en el banco, antes de excavar
Vsuelto: volumen suelto, ya excavado
E: esponjamiento: cuánto crece el volumen al excavar
ΔWw: agua que se agrega`,
    CO7: `V banco|Vb: volumen que hay que excavar del banco
V suelto: volumen por transportar, ya esponjado
Transporte: costo de acarrear el material
Costo total: compra más transporte
V: volumen compactado que se necesita
eb: relación de vacíos en el banco
cu: costo del material por m³
E: esponjamiento: cuánto crece el volumen al excavar
ct: costo de transporte por m³ y kilómetro`,
    AG1: `T: tensión superficial del agua
α: ángulo de contacto entre el agua y la pared
d: diámetro del tubo o del poro
C: constante según la forma de los granos y su limpieza
hc: altura de ascenso capilar`,
    AG2: `k1: permeabilidad del ensayo 1
k2: permeabilidad del ensayo 2
k3: permeabilidad del ensayo 3
k20: permeabilidad llevada a 20 °C
Suelo: suelo típico con esa permeabilidad
A: área de la muestra
D: diámetro de la muestra
V: volumen de agua recogido
L: longitud de la muestra
h: carga de agua
h1: carga al inicio
h2: carga al final
t: tiempo del ensayo
a: área del tubo
ηT: viscosidad del agua a la temperatura del ensayo
η20: viscosidad del agua a 20 °C`,
    AG3: `Suelo: suelo típico con esa permeabilidad
C: constante de la fórmula elegida
k1: permeabilidad conocida
e1: relación de vacíos de la permeabilidad conocida
D50: diámetro por debajo del cual está el 50 % del suelo`,
    AG4: `z: carga de posición: altura del punto
h: carga total: posición más presión
H: espesor del estrato
A: área perpendicular al flujo
v: velocidad de descarga
q: caudal por ese estrato
Q: caudal
% de q: parte del caudal que pasa por ese estrato
kv: permeabilidad equivalente, flujo perpendicular a los estratos
kh: permeabilidad equivalente, flujo a lo largo de los estratos
L: longitud del recorrido
b: ancho
Δhi: carga que se pierde en cada estrato`,
    AG5: `L: espesor o recorrido del agua`,
    AG6: `Q día: caudal en un día
x: distancia a lo largo de la base
nd: caídas de potencial recorridas hasta el punto
h: carga total en el punto
z: altura del punto
H: carga total que se pierde
Nf: canales de flujo
Nd: caídas de potencial
l: lado del último cuadro, a la salida
h1: nivel aguas arriba
U: subpresión: empuje del agua bajo la obra
xU: punto donde actúa la subpresión`,
    PE2: `z|z m: profundidad
h: espesor de cada estrato
q: sobrecarga en la superficie
zNF: profundidad del nivel freático
σ' ini: esfuerzo efectivo inicial
σ fin: esfuerzo total final
u fin: presión de poros final
σ' fin: esfuerzo efectivo final
Δσ': cambio del esfuerzo efectivo`,
    PE3: `H: espesor de la arcilla
d: profundidad de la excavación
a: agua dentro de la excavación
hw: carga de agua en la arena`,
  }),
  suelos2: cada({
    _: `Σ: suma de
N.º: número de fila, estrato o probeta
z: profundidad
u: presión del agua en los poros
γ: peso unitario del suelo
γsat: peso unitario saturado
γ': peso unitario sumergido
γw: peso unitario del agua, 9.81 kN/m³
c': cohesión efectiva: resistencia que no depende del esfuerzo
c: cohesión
φ': ángulo de fricción efectivo
φ: ángulo de fricción
σ: esfuerzo normal total
σ': esfuerzo efectivo: total menos presión del agua
τ: esfuerzo cortante
FS: factor de seguridad: resistencia entre lo que actúa
r²: coeficiente de ajuste: 1 es una recta perfecta
π: 3.1416
Cc: índice de compresión: pendiente de la recta virgen
Cr: índice de recompresión: pendiente al descargar o recargar
e0: relación de vacíos inicial
H: espesor
Hdr: distancia que recorre el agua para drenar
σ'0: esfuerzo efectivo inicial en el sitio
σ'p: esfuerzo de preconsolidación: el mayor que ha soportado el suelo
OCR: razón de sobreconsolidación: preconsolidación entre esfuerzo actual
Δσ: aumento de esfuerzo por la carga
cu: resistencia al corte no drenada: la de una arcilla que no alcanza a drenar
μ: relación de Poisson
ν: relación de Poisson
pa: presión atmosférica, unos 100 kPa`,
    es1: `Tipo: forma de la carga
q, P: valor de la carga
q: presión de la carga
Δσz: aumento del esfuerzo vertical en el punto
I: factor de influencia: parte de la presión que llega al punto
m: ancho entre profundidad
n: largo entre profundidad
B: ancho cargado
L: largo cargado
Δσprom: aumento promedio en el estrato
Δσt: aumento en el techo del estrato
Δσm: aumento en el centro del estrato
Δσb: aumento en la base del estrato
η: valor auxiliar de Westergaard, según la relación de Poisson`,
    co1: `e: relación de vacíos
av: coeficiente de compresibilidad: cuánto baja e por cada kPa
mv: coeficiente de compresibilidad volumétrica
Eoed: módulo edométrico, 1/mv
Cr/Cc: relación entre recompresión y compresión
e1|e2: relaciones de vacíos de los puntos de la recta virgen
e3|e4: relaciones de vacíos de los puntos de la descarga
σ'1|σ'2: esfuerzos de los puntos de la recta virgen
σ'3|σ'4: esfuerzos de los puntos de la descarga
ΔH: asentamiento de la muestra
H0: altura inicial de la muestra
A: punto de mayor curvatura`,
    co2: `cv: coeficiente de consolidación: qué tan rápido se consolida la arcilla
t50: tiempo para el 50 % de la consolidación
t90: tiempo para el 90 % de la consolidación
d0: lectura al inicio de la consolidación
d50: lectura al 50 % de la consolidación
d90: lectura al 90 % de la consolidación
d100: lectura al final de la consolidación primaria
k|k (log t): permeabilidad según el método del logaritmo del tiempo
k (√t): permeabilidad según el método de la raíz del tiempo
mv: compresibilidad volumétrica del incremento
Cαε: compresión secundaria: deformación por cada ciclo de logaritmo del tiempo
Δd: cambio de lectura en la compresión secundaria
d: lectura de deformación
t: tiempo
H: altura promedio de la muestra`,
    co3: `Sc|Sc primaria: asentamiento por consolidación primaria: al salir el agua de los poros
Ss: asentamiento por compresión secundaria: el que sigue después
Estrato: capa de suelo
σ'f: esfuerzo efectivo final
Caso: NC: normalmente consolidado. SC: preconsolidado; dice si el esfuerzo final pasa o no de la preconsolidación
NC: normalmente consolidado: nunca ha soportado más que hoy
SC: preconsolidado: antes soportó más que hoy`,
    co4: `Σ: suma de
Tv: factor de tiempo: tiempo sin unidades de la teoría de Terzaghi
U: grado de consolidación: parte del asentamiento que ya ocurrió
t: tiempo
S: asentamiento en ese tiempo
Falta: asentamiento que todavía no ocurre
Uz: grado de consolidación en el punto elegido
cv: coeficiente de consolidación
u: exceso de presión de poros en el punto
u0: exceso de presión de poros inicial
Sc: asentamiento final
M: término de la serie, π(2m + 1)/2`,
    co5: `Δz: espesor de la capa
Es|Es promedio: módulo de elasticidad del suelo
Iz medio|Iz: factor de influencia de la deformación
S: asentamiento
S sin flujo: asentamiento inmediato, sin el factor del tiempo C2
C1: corrección por la profundidad de desplante
C2: corrección por el tiempo (flujo plástico)
Izp: valor mayor del factor de influencia
zp: profundidad donde el factor de influencia es mayor
z2: profundidad hasta donde se deforma el suelo
Df: profundidad de desplante
Δq: presión neta: la aplicada menos el peso del suelo excavado
q: presión aplicada en la base
σ'zp: esfuerzo efectivo a la profundidad zp
B: ancho de la zapata
L: largo de la zapata
t: tiempo, en años
F1|F2: factores de forma de Steinbrenner
Is: factor de influencia por la forma, con F1 y F2
If: factor de influencia por la profundidad
m': largo entre ancho, L/B
n': espesor entre medio ancho, H/(B/2)
α: 4 en el centro y 1 en la esquina
B': medio ancho en el centro; ancho completo en la esquina
A0|A1|A2: términos auxiliares de F1 y F2`,
    rc1: `σ1: esfuerzo principal mayor
σ3: esfuerzo principal menor
τmáx: mayor esfuerzo cortante; es el radio del círculo
σn: esfuerzo normal en el plano
τn: esfuerzo cortante en el plano
σ'n: esfuerzo normal efectivo en el plano
σ'1: esfuerzo principal mayor efectivo
σ'3: esfuerzo principal menor efectivo
s: centro del círculo
R: radio del círculo
θp: ángulo del plano donde actúa el esfuerzo principal mayor
τf: resistencia al corte
Polo: punto del círculo desde el que una línea paralela a un plano da sus esfuerzos`,
    rc2: `n: número de ensayos
τ pico: mayor esfuerzo cortante medido
τ ajuste: esfuerzo cortante en la recta ajustada
cr: cohesión residual: la que queda después de la falla
φr: ángulo de fricción residual
τres/τpico: parte de la resistencia que queda después de la falla
A: área de la muestra
N: fuerza normal
b: lado de la caja
D: diámetro de la caja
n: número de ensayos`,
    rc3: `ΔL: acortamiento de la muestra
ε: deformación: acortamiento entre altura inicial
A: área corregida de la muestra
A0: área inicial de la muestra
L0: altura inicial de la muestra
P: carga aplicada
qu: resistencia a la compresión no confinada
ε en qu: deformación en la resistencia máxima
Consistencia: qué tan blanda o dura es la arcilla
E50: módulo al 50 % de la resistencia
ε50: deformación al 50 % de la resistencia
Ei: módulo tangente inicial
St: sensibilidad: resistencia inalterada entre remoldeada
D: diámetro de la muestra`,
    rc4: `σ1: esfuerzo principal mayor en la falla
σ3: presión de la celda
Δσd: esfuerzo desviador: lo que aumenta el esfuerzo vertical
Δu: exceso de presión de poros en la falla
p: esfuerzo medio, (σ1 + σ3)/2
q: mitad de la diferencia, (σ1 − σ3)/2
p': esfuerzo medio efectivo
Af: parámetro A de Skempton en la falla: presión de poros entre desviador
σ'f: esfuerzo normal efectivo en el plano de falla
τf: cortante en el plano de falla
Resistencia: la que da la envolvente en ese plano
c cu: cohesión en esfuerzos totales (consolidado no drenado)
φ cu: ángulo de fricción en esfuerzos totales (consolidado no drenado)
φu: ángulo de fricción no drenado; en arcilla saturada es cero
a: ordenada de la recta p-q
α: inclinación de la recta p-q
Pareja: las dos probetas con que se calcula`,
    rc5: `M: pendiente de la línea de estado crítico
p': esfuerzo medio efectivo
p'0: esfuerzo medio efectivo inicial
p'c: esfuerzo de preconsolidación isotrópica
p'y: esfuerzo medio efectivo al empezar la fluencia
qy: desviador al empezar la fluencia
p'f: esfuerzo medio efectivo en la falla
qf: esfuerzo desviador en la falla
Δuy: exceso de presión de poros al empezar la fluencia
Δuf: exceso de presión de poros en la falla
Af: parámetro A de Skempton en la falla
cu/p'0: resistencia no drenada entre el esfuerzo inicial
φ'cr: ángulo de fricción de estado crítico
λ: pendiente de la línea de compresión normal
κ: pendiente de la línea de descarga y recarga
ef: relación de vacíos en la falla
eΓ: relación de vacíos de la línea crítica cuando p' es 1 kPa
R0: razón de sobreconsolidación isotrópica
q: esfuerzo desviador, σ1 − σ3`,
    em1: `Estrato: capa de suelo
K: coeficiente de empuje: esfuerzo horizontal entre vertical
√K: raíz del coeficiente; multiplica la cohesión
K0: coeficiente de empuje en reposo (el muro no se mueve)
Ka: coeficiente de empuje activo (el muro se aleja del suelo)
Kp: coeficiente de empuje pasivo (el muro empuja el suelo)
σ'v: esfuerzo vertical efectivo
σ'h: esfuerzo horizontal efectivo del suelo
σh: esfuerzo horizontal total: suelo más agua
P: empuje total
P'|Suelo P': empuje del suelo
Pw|Agua Pw: empuje del agua
ȳ: altura del empuje sobre la base
Momento en la base: momento que el empuje produce en la base del muro
Horizontal: parte horizontal del empuje
Vertical: parte vertical del empuje`,
    em2: `Parte: cada bloque del muro o del relleno
W: peso
x: distancia a la punta del muro
M: momento respecto a la punta
Pa: empuje activo del relleno
Pq: empuje por la sobrecarga
Ph: empuje horizontal total
Pp: empuje pasivo delante del muro
Ka: coeficiente de empuje activo
Kp: coeficiente de empuje pasivo
ΣV: suma de fuerzas verticales
ΣMr: momentos que resisten el volteo
ΣMo|Mo: momentos que causan el volteo
Fr: fuerza de fricción y adherencia en la base
e: excentricidad: distancia de la resultante al centro de la base
B: ancho de la base
B': ancho efectivo, B − 2e
q punta: presión del suelo en la punta
q talón: presión del suelo en el talón
qu: capacidad de carga última del suelo
q: sobrecarga sobre el relleno
ψ: inclinación de la resultante
H': altura donde actúa el empuje
Df: profundidad de desplante
k1φ'2: ángulo de fricción de la base, ya reducido
k2: reducción de la cohesión en la base
c'2: cohesión del suelo de fundación
γ1: peso unitario del relleno
γ2: peso unitario del suelo de fundación
Término: parte de la fórmula: cohesión, sobrecarga o peso del suelo
N: factor de capacidad de carga
Prof.: factor por profundidad
Incl.: factor por inclinación de la carga
Valor: lo que aporta ese término`,
    ta1: `β: inclinación del talud
dw: profundidad del agua
hw: altura de agua sobre el plano
τf: resistencia al corte
Hcr: altura crítica: con ella el factor de seguridad es 1
H para FS 1.5|H admisible: altura con el factor de seguridad buscado`,
    ta2: `θ: ángulo del plano de falla
θcr: ángulo del plano más desfavorable
β: inclinación del talud
W: peso de la cuña
A: área de la cuña
L: largo del plano de falla
c'·L|c'L: fuerza de cohesión en el plano
W sen θ: fuerza que hace deslizar la cuña
Fr: fuerza que resiste
Fd: fuerza que desliza
Hcr: altura crítica: con ella el factor de seguridad es 1
H para FS 1.5: altura con el factor de seguridad buscado
c'd: cohesión dividida entre el factor de seguridad
φ'd: ángulo de fricción reducido por el factor de seguridad`,
    ta3: `N.º: número de la dovela (franja vertical)
x: posición del centro de la dovela
b: ancho de la dovela
l: largo de la base de la dovela
α: inclinación de la base de la dovela
W: peso de la dovela
W sen α: parte del peso que hace deslizar
mα: término de Bishop que combina la inclinación y el factor de seguridad
Resist.: fuerza que resiste en la base
Centro: centro del círculo de falla
R: radio del círculo de falla
Bishop simplificado: factor de seguridad con equilibrio de momentos y fuerzas verticales
Fellenius: factor de seguridad sin fuerzas entre dovelas; suele dar menos
Janbu simplificado: factor de seguridad con equilibrio de fuerzas horizontales
f0: corrección de Janbu por la forma de la falla
d: profundidad mayor de la falla bajo la cuerda
L: largo de la cuerda de la falla
b1: coeficiente según el tipo de suelo
Resistente: suma de lo que resiste
Actuante: suma de lo que desliza
ru: presión de poros entre peso del suelo`,
    ta4: `m: número de estabilidad de Taylor
φd: ángulo de fricción que se usa, ya reducido por el factor de seguridad
cd: cohesión que se usa, ya reducida
Hcr: altura crítica: con ella el factor de seguridad es 1
D: factor de profundidad: de la corona al estrato firme, entre la altura
m'|n': coeficientes de estabilidad de los ábacos
c'/(γH): cohesión sin unidades
ru: presión de poros entre peso del suelo
β: inclinación del talud
Pendiente: talud, vertical : horizontal`,
    cp1: `Método: autor de la fórmula
qu: capacidad de carga última: presión con la que falla el suelo
qu neta: la última menos el peso del suelo sobre la base
q adm|q ad: presión admisible: la última entre el factor de seguridad
Q adm|Q: carga admisible de la zapata
q: presión del suelo al nivel de la base
Nc, Nq, Nγ: factores de capacidad de carga; dependen del ángulo de fricción
Nc: factor de capacidad por la cohesión
Nq: factor de capacidad por la sobrecarga
Nγ: factor de capacidad por el peso del suelo
sc|sq|sγ: factores de forma
dc|dq|dγ: factores de profundidad
ic|iq|iγ: factores de inclinación de la carga
B: ancho de la zapata
B': ancho efectivo: descuenta la excentricidad
A': área efectiva: descuenta la excentricidad
Df: profundidad de desplante
Término: parte de la fórmula: cohesión, sobrecarga o peso del suelo
N: factor de capacidad de carga
Forma: factor de forma
Prof.: factor por profundidad
Incl.: factor por inclinación de la carga
Valor: lo que aporta ese término`,
    pi1: `Estr.: estrato
σ'v: esfuerzo vertical efectivo en el centro del estrato
Factor: coeficiente del método (α, β o λ)
f: resistencia unitaria de fuste: fricción por área de pilote
ΔQs: fricción que aporta el estrato
Qs: resistencia de fuste acumulada
Qu: capacidad última: punta más fuste
Qp: resistencia de la punta
qp: resistencia unitaria de la punta
Q adm: carga admisible: la última entre el factor de seguridad
Ap: área de la punta
p: perímetro del pilote
ΔL: largo del pilote en el estrato
D: diámetro o lado del pilote
L: longitud del pilote
Nq: factor de capacidad por la sobrecarga
Nq*: factor de capacidad de Meyerhof para la punta
N: golpes del ensayo SPT
λ: coeficiente del método λ, según la longitud
α: factor de adherencia entre el pilote y la arcilla
K: esfuerzo horizontal entre vertical junto al pilote
δ: ángulo de fricción entre el suelo y el pilote`,
    pi2: `x|y: posición del pilote desde el centro del grupo
Q|Qi: carga en ese pilote
Fórmula: autor de la fórmula de eficiencia
η: eficiencia del grupo: capacidad del grupo entre la de sus pilotes por separado
Q adm: carga admisible del grupo
Por pilotes: capacidad sumando los pilotes, con la eficiencia
En bloque: capacidad si todo el grupo falla como un solo bloque
Q adm por pilote: carga admisible del grupo repartida entre sus pilotes
Q máx: carga del pilote más cargado
Q mín: carga del pilote menos cargado; negativa es tensión
Qg: capacidad última del grupo: la menor de las dos formas de falla
Qp: resistencia de punta de un pilote
Qs: resistencia de fuste de un pilote
θ: ángulo cuya tangente es D/s
D: diámetro o lado del pilote
s: separación entre centros
m: pilotes en una dirección
n: pilotes en la otra dirección
N: número total de pilotes
Bg: ancho del grupo
Lg: largo del grupo
L: longitud de los pilotes
Nc: factor de capacidad de carga del bloque
V: carga vertical sobre el grupo
Mx|My: momentos sobre el grupo`,
  }),
  fluidos1: cada({
    _: `g: gravedad, 9.81 m/s²
S: densidad relativa: densidad del líquido entre la del agua
ρ: densidad: masa por volumen
γ: peso específico: peso por volumen
γagua|γw: peso específico del agua, 9.81 kN/m³
ρagua: densidad del agua, 1000 kg/m³
μ: viscosidad dinámica
ν: viscosidad cinemática: la dinámica entre la densidad
τ: esfuerzo cortante
p: presión
pg: presión del gas
γi: peso específico de cada capa
hi: espesor de cada capa
Q: caudal: volumen por segundo
V: velocidad
A: área
F: fuerza
D: diámetro
b: ancho
π: 3.1416
A1: área en 1
A2: área en 2
V1: velocidad en 1
V2: velocidad en 2
z1: cota en 1
z2: cota en 2
Cd: coeficiente de descarga
Σ: suma de
W: peso`,
    PR2: `u: velocidad del fluido
y: distancia desde la pared
h: espesor
umax: velocidad máxima
du/dy: gradiente de velocidad: cuánto cambia al alejarse de la pared`,
    PR4: `ω: velocidad de giro
e: holgura entre el eje y el cojinete
L: largo del cojinete
T: par: fuerza de giro que resiste el aceite
P: potencia que se pierde en el roce
A: área de contacto con el aceite`,
    PR5: `K: constante del aparato: par entre viscosidad y velocidad de giro
Klateral: parte de la constante por el costado
Kfondo: parte de la constante por el fondo
R: radio que gira
H: altura mojada
e: holgura
a: holgura del fondo
T: par medido
ω: velocidad de giro
φ: ángulo entre el cono y la placa
L: generatriz del cono`,
    PR6: `σ: tensión superficial
θ: ángulo de contacto entre el líquido y la pared
d: diámetro del tubo o separación de las placas
h: ascenso del líquido
Δp: sobrepresión por la tensión superficial`,
    PR7: `E: módulo volumétrico: qué tan difícil es comprimir el líquido
ΔV/V: cambio de volumen entre volumen inicial
ΔV: cambio de volumen
ρ2/ρ1: densidad final entre inicial
Δp: aumento de presión
V: volumen inicial
V1: volumen inicial
V2: volumen final
R: constante del gas
T: temperatura absoluta, en kelvin
p1: presión absoluta inicial
p2: presión absoluta final
k: exponente del proceso: 1 si la temperatura no cambia`,
    MA1: `prof.: profundidad donde termina la capa`,
    MA2: `nodo|nudo: punto donde cambia el líquido o la dirección
cota: altura del punto respecto a A
pA: presión en A
pB: presión en B
pA − pB: presión en A menos presión en B
Δzi: cuánto baja (+) o sube (−) cada tramo
A: área del pistón`,
    MA3: `V: volumen añadido
Sm: densidad relativa del líquido que ya estaba en el tubo
A1: área de la rama donde se añade
A2: área de la otra rama`,
    MA4: `L: lectura a lo largo del tubo inclinado
Δh: lo que baja el nivel en el depósito
d: diámetro del tubo
D: diámetro del depósito o del pistón
θ: inclinación del tubo`,
    MA5: `F1: fuerza en el émbolo chico
p1: presión bajo el émbolo chico
p2: presión bajo el émbolo grande
r: ventaja de la palanca: cuánto multiplica la fuerza
A1: área del émbolo chico
A2: área del émbolo grande
h: altura del émbolo grande sobre el chico`,
    PL1: `z sup: altura del borde de arriba de la franja
z inf: altura del borde de abajo de la franja
pa: presión arriba de la franja
pb: presión abajo de la franja
z de F: altura donde actúa la fuerza, desde la base
h: altura de la franja
F: fuerza en la franja o fuerza neta
F1: fuerza de la izquierda
F2: fuerza de la derecha
z1: altura de F1 sobre la base
z2: altura de F2 sobre la base
M: momento en la base`,
    PL2: `A: área de la superficie
Icg: inercia de la figura respecto a su centro de gravedad
p sup: presión en el borde superior
p inf: presión en el borde inferior
pcg: presión en el centro de gravedad
hcg: profundidad del centro de gravedad
h: alto de la figura
s1|s2: inicio y fin de la franja, medidos sobre la superficie
p1|p2: presión al inicio y al final de la franja
s de F|si: posición de la fuerza, medida sobre la superficie
scp: centro de presiones: donde actúa la fuerza
e: distancia del centro de gravedad al centro de presiones
b1: ancho de arriba
b2: ancho de abajo
r: radio
a: semieje o ancho de la elipse
θ: inclinación de la superficie`,
    PL3: `A: área de la tapa
h: alto de la figura
r: radio
a: ancho de la elipse
b1: ancho de arriba
b2: ancho de abajo
p: presión en el fondo`,
    CU1: `pcg: presión en el centro de la proyección vertical
Aproy: área de la superficie vista de frente (proyección vertical)
Ah: área vista desde arriba (proyección horizontal)
Vi: volumen de líquido, real o imaginario, sobre la curva
FH: fuerza horizontal
FV: fuerza vertical`,
    CU2: `pcg: presión en el centro de la proyección vertical
Aproy: área de la superficie vista de frente (proyección vertical)
Ah: área vista desde arriba (proyección horizontal)
Vi: volumen de líquido, real o imaginario, sobre la curva
FH: fuerza horizontal
FV: fuerza vertical`,
    CU3: `Ah: área vista desde arriba (proyección horizontal)
Vi: volumen de líquido, real o imaginario, sobre la curva
FH: fuerza horizontal
FV: fuerza vertical`,
    CU4: `cara: lado del prisma: AB es la base y C el vértice
FH: fuerza horizontal; + a la derecha
FV: fuerza vertical; + hacia arriba
FH1|FV1: fuerzas del líquido de la izquierda
FH2|FV2: fuerzas del líquido de la derecha
FV3: fuerza del líquido de abajo
γ3: peso específico del líquido de abajo
α: ángulo de la resultante con la horizontal`,
    CU5: `p centro: presión al nivel del centro de la esfera
FH: fuerza horizontal; + a la derecha
FV: fuerza vertical; + hacia arriba`,
    GA1: `F1: fuerza del líquido sobre la compuerta
MF1: momento de F1 respecto a la bisagra
MF2: momento de F2 respecto a la bisagra
MW: momento del peso respecto a la bisagra
brazo: distancia de la fuerza a la bisagra`,
    GA2: `MF: momento del líquido respecto a la bisagra
MW: momento del peso respecto a la bisagra
brazo: distancia de la fuerza a la bisagra
xO|zO: posición de la bisagra
zC: altura del centro del arco`,
    GA3: `M abre: momento que tiende a abrir la compuerta
M cierra: momento que tiende a cerrarla
F1: fuerza sobre el brazo vertical
F2: fuerza sobre el brazo horizontal
O: la bisagra
y1: distancia de F1 a la bisagra
xg: distancia del peso a la bisagra`,
    DA1: `σ pie: presión en el pie, aguas abajo; positiva es compresión
σ talón: presión en el talón, aguas arriba; positiva es compresión
σ: presión en la base
V: fuerza vertical; + hacia abajo
H: fuerza horizontal
brazo: distancia al pie de la presa
M pie: momento respecto al pie
m1: talud aguas arriba
m2: talud aguas abajo
bc: ancho de la corona
B: ancho de la base
ME: momento que estabiliza
MV: momento que voltea
FSv: factor de seguridad al volteo
FSd: factor de seguridad al deslizamiento
e: excentricidad: distancia de la resultante al centro de la base
h: profundidad del agua`,
    FL1: `Vsum: volumen sumergido
KB: altura del centro de empuje sobre la base
BM: del centro de empuje al metacentro
KG: altura del centro de gravedad sobre la base
GM: altura metacéntrica: si es positiva, el cuerpo es estable
I: inercia de la sección al nivel del agua
Sc: densidad relativa del cuerpo
V: volumen del cuerpo
Vi: volumen sumergido en cada líquido
yi: altura del centro de ese volumen
V1|V2: volumen sumergido en cada líquido
γ1|γ2: peso específico de cada líquido
Δγ: cambio de peso específico entre los líquidos`,
    FL2: `E: empuje: peso del líquido desplazado
Waire: peso en el aire
Wsum: peso dentro del líquido
V: volumen del cuerpo
γc: peso específico del cuerpo`,
    FL3: `hs: altura del tapón que está en el agua
Vs: volumen del tapón en el agua
γc: peso específico del tapón
ys: profundidad del agua
FV: fuerza del agua sobre el tapón
T: fuerza para levantarlo`,
    RE1: `ax: aceleración horizontal
az: aceleración vertical
β: inclinación de la superficie del líquido
z: altura del líquido en la pared
h0: nivel en reposo
γ': peso específico aparente, con la aceleración vertical
Ffondo: fuerza en el fondo
V: volumen de líquido`,
    RE2: `z pared: nivel junto a la pared
F fondo: fuerza sobre el fondo
ω: velocidad de giro
R: radio del cilindro
r: distancia al eje
r0: radio del fondo que queda seco
Δz: altura del paraboloide: de la pared al eje
V: volumen de líquido`,
    BE1: `L/s: caudal en litros por segundo
Qentra: caudal que entra a la unión
Qsale: caudal que sale de la unión`,
    BE2: `E1: energía en la sección 1
E2: energía en la sección 2
hL: energía que se pierde entre las secciones
HB: energía que da la bomba
HT: energía que toma la turbina
η: eficiencia de la máquina
P: potencia en el eje
p1: presión en 1
p2: presión en 2
D1: diámetro en 1
K: coeficiente de pérdida extra`,
    BE3: `Sm: densidad relativa del líquido del manómetro
Δh: diferencia de carga piezométrica
h: lectura del manómetro
p1 − p2: presión en el tubo menos presión en la garganta
C: coeficiente del medidor
A2: área de la garganta
d2: diámetro de la garganta
D1: diámetro del tubo
Δp: diferencia de presión
Δz: cuánto más alta está la garganta`,
    BE4: `Sm: densidad relativa del líquido del manómetro
h: lectura del manómetro
Δh: altura de velocidad
C: coeficiente del tubo de Pitot
k: velocidad media entre la medida`,
    BE5: `V piso: velocidad al llegar al piso
Cv: coeficiente de velocidad: velocidad real entre ideal
Cc: coeficiente de contracción: área del chorro entre área del orificio
H: carga total sobre el orificio, con la presión del gas
h: carga de líquido sobre el orificio
Vz: velocidad vertical al salir
Vx: velocidad horizontal al salir
t: tiempo de vuelo
x: alcance del chorro
y: altura sobre el piso`,
    BE6: `A(h): área del tanque a la altura h
a: área del orificio
h1: nivel inicial
h2: nivel final
t: tiempo de vaciado
Db: diámetro en el fondo
Ds: diámetro arriba
Ht: altura del tanque
Ae: área equivalente de los dos depósitos
A1|A2: área de cada depósito`,
    MO1: `Rx: fuerza del anclaje en la dirección de entrada
Ry: fuerza del anclaje perpendicular a la entrada
R: fuerza total en el anclaje
p1: presión en la entrada
p2: presión en la salida
θ: ángulo que gira el codo
hL: pérdida en el codo
W: peso de codo y agua`,
    MO2: `Rx: fuerza del anclaje en la dirección de entrada
Ry: fuerza del anclaje perpendicular a la entrada
F: presión más cantidad de movimiento en esa boca
F1|F2|F3: presión más cantidad de movimiento en cada boca
Q1|Q2|Q3: caudal en cada boca
pi: presión en cada salida
Vi: velocidad en cada salida
p1: presión en la entrada
θ2|θ3: ángulo de cada salida`,
    MO3: `Qr: caudal que pega en la placa
u: velocidad de la placa
α: ángulo entre el chorro y la placa
v: velocidad del chorro a la altura del peso
h: altura a la que queda el peso
P: potencia que recibe la placa
Q1|Q2: caudales en que se divide el chorro`,
    MO4: `ángulo: dirección de la fuerza respecto al chorro
Fx: fuerza en la dirección del chorro
Fy: fuerza perpendicular al chorro
Vr: velocidad del chorro vista desde el álabe
Qr: caudal que recibe el álabe
u: velocidad del álabe
k: parte de la velocidad relativa que se conserva; 1 sin fricción
β: ángulo que se desvía el chorro
V2x|V2y: velocidad absoluta de salida, por componentes
P: potencia`,
    MO5: `d: diámetro del chorro
Cv: coeficiente de la tobera
H: carga neta
u: velocidad de las cucharas
ω: velocidad de giro
k: parte de la velocidad relativa que se conserva; 1 sin fricción
β: ángulo que se desvía el chorro
T: par en el eje
P: potencia
η: rendimiento: potencia útil entre la del chorro`,
  }),
  fluidos2: cada({
    _: `g: gravedad, 9.81 m/s²
Q: caudal: volumen por segundo
V: velocidad media, Q/A
D: diámetro interior del tubo
L: longitud
A: área
f: factor de fricción de Darcy
Re: número de Reynolds: menor que 2000 es laminar; mayor que 4000, turbulento
ε: rugosidad de la pared del tubo
ε/D: rugosidad relativa: rugosidad entre diámetro
ν: viscosidad cinemática
γ: peso específico del agua
ρ: densidad del agua
hf: pérdida de energía por fricción
hL: pérdidas locales: accesorios, entrada y salida
n: coeficiente de rugosidad de Manning
π: 3.1416`,
    fr1: `Fórmula: autor de la ecuación
Dif.: diferencia con Colebrook-White
It.: número de la iteración
f nuevo: valor mejorado con la ecuación de Colebrook
S|S = hf/L: pérdida por cada metro de tubo
Esfuerzo en la pared: cortante del agua sobre el tubo`,
    ve1: `V media|V: velocidad media, Q/A
Vmáx: velocidad en el centro del tubo
Vmáx/V: velocidad en el centro entre la media
u en y|u: velocidad en el punto elegido
y: distancia desde la pared
R: radio del tubo
V*: velocidad de corte: raíz del esfuerzo en la pared entre la densidad
τ0: esfuerzo cortante en la pared
δ': espesor de la subcapa laminar junto a la pared`,
    me1: `β: diámetro de la garganta entre el del tubo
d: diámetro de la garganta
Δh: diferencia de carga entre el tubo y la garganta
h|h manómetro: lectura del manómetro
Sm: densidad relativa del líquido del manómetro
S: densidad relativa del líquido del tubo
Cd|Cd usado: coeficiente de descarga: caudal real entre ideal
A2: área de la garganta
Δp: diferencia de presión
Vmáx: velocidad que mide el Pitot, en el centro
V media: velocidad media en el tubo
V en el tubo: velocidad antes del medidor
V en la garganta: velocidad en la parte angosta
C: coeficiente del tubo de Pitot`,
    or1: `Q al inicio|Q1: caudal con el nivel inicial
Q al final: caudal con el nivel final
V del chorro: velocidad del agua al salir
Cc|Cc = Cd/Cv: coeficiente de contracción: área del chorro entre la del orificio
Cd: coeficiente de descarga: caudal real entre ideal
Cv: coeficiente de velocidad: velocidad real entre ideal
a: área del orificio
h1: nivel inicial sobre el orificio
h2: nivel final sobre el orificio
t: tiempo de vaciado
A: área del tanque
x: alcance del chorro
y: altura del orificio sobre el piso
Ae: área equivalente de los dos tanques
A1|A2: área de cada tanque`,
    ga1: `a: celeridad: velocidad con que viaja la onda de presión
Tc: tiempo crítico: lo que tarda la onda en ir y volver
ΔH: sobrepresión en la válvula, en metros de agua
Δp: sobrepresión en la válvula
H máx (fórmula): carga máxima en la válvula: estática más sobrepresión
K: módulo de compresibilidad del agua
E: módulo de elasticidad del tubo
e: espesor de la pared del tubo
c: factor según cómo está anclado el tubo
t: tiempo de cierre de la válvula`,
    ch1: `Z*|Z* sin fricción: oscilación máxima si no hubiera fricción
Z: oscilación del nivel en la chimenea
T|Período: tiempo de una oscilación completa
As: área de la chimenea
A: área del túnel
c: coeficiente de pérdidas, tal que la pérdida es c·V²`,
    im1: `Pérdidas: fricción más pérdidas locales
H|Altura de bombeo: altura de bombeo: desnivel más pérdidas
P|Potencia al eje: potencia que necesita la bomba
Tubería/año: costo anual de la tubería
Energía/año: costo anual de la electricidad
Total/año|Costo anual: tubería más energía; el diámetro económico es el menor
D de Bresse|D (Bresse): diámetro económico aproximado, K·√Q
D bombeo parcial: diámetro económico si no se bombea las 24 horas
K: coeficiente de Bresse
X: parte del día que se bombea
FRC: factor de recuperación de capital: reparte la inversión en cuotas anuales
i: tasa de interés
n: años de vida útil`,
    np1: `NPSH disponible|NPSHd: carga neta de succión que ofrece la instalación
NPSH requerido|NPSHr: carga neta de succión que pide la bomba para no cavitar
patm: presión atmosférica
pv: presión de vapor del agua: por debajo hierve
z: altura de la bomba sobre el agua; negativa si está debajo
hs: pérdidas en la succión
N|N1|N2: velocidad de giro
Q1|H1|P1|D1: caudal, altura, potencia y diámetro del rodete, antes del cambio
Q2: caudal con el giro o el rodete nuevo
H2: altura con el giro o el rodete nuevo
P2: potencia con el giro o el rodete nuevo
D2: diámetro del rodete nuevo
H: altura de bombeo
Eficiencia: potencia que recibe el agua entre la del eje
ns: velocidad específica: indica qué tipo de bomba conviene`,
    po1: `Año: año de la proyección
Aritm.: método aritmético: crece igual cantidad cada año
Geom.: método geométrico: crece igual porcentaje cada año
Wappaus: método de Wappaus: crecimiento con tasa media
Tasa: población con la tasa escrita
P: población
P1|P2: población de cada censo
t1|t2: año de cada censo
r: tasa de crecimiento geométrico
k: crecimiento aritmético: personas por año
i: tasa de Wappaus
QPD: caudal promedio diario
QMD: caudal máximo diario: el del día de mayor consumo
QMH: caudal máximo horario: el de la hora de mayor consumo
FMD: factor máximo diario
FMH: factor máximo horario
Dotación: agua por persona y por día
Regulación: volumen que compensa las horas de mayor consumo
Interrupciones: reserva para cuando falla el suministro
Incendio: reserva para apagar incendios
Total: volumen del tanque`,
    vr1: `Hora: hora del día
Consumo: agua que sale en esa hora
Suministro: agua que entra en esa hora
Σ consumo: consumo acumulado
Σ sumin.: suministro acumulado
Dif.: agua en el tanque: suministro menos consumo acumulados
V de regulación|V: volumen que el tanque necesita: de la mayor a la menor diferencia
Del volumen diario: parte del consumo de un día
Lleno a las: hora en que el tanque está más lleno
Vacío a las: hora en que el tanque está más vacío
QPD: caudal promedio diario`,
    ca1: `yn: tirante normal: el del flujo uniforme
yc: tirante crítico: el de energía mínima
A: área mojada
P: perímetro mojado
R: radio hidráulico, A/P
T: ancho de la superficie del agua
E: energía específica: tirante más V²/2g
Emín: energía específica mínima
Fr: número de Froude: menor que 1 es lento, mayor que 1 es rápido
Corte medio γ·R·S: arrastre medio del agua sobre el fondo y las paredes
S0|S: pendiente del fondo
Sc: pendiente con la que el flujo uniforme sería crítico
C: coeficiente de Chézy
b: ancho del fondo
y: tirante: profundidad del agua
z: talud: horizontal por cada 1 vertical`,
    ca2: `yc: tirante crítico: el de energía mínima
E: energía específica: tirante más V²/2g
E1|E2: energía específica en cada sección
Δz: altura de la grada
M: fuerza específica: es igual antes y después del resalto
ȳ: profundidad del centroide del área mojada
Fr: número de Froude: menor que 1 es lento, mayor que 1 es rápido
T: ancho de la superficie del agua
A: área mojada
y: tirante: profundidad del agua
y alterno: el otro tirante con la misma energía
y1: tirante antes del resalto o de la grada
y2: tirante después del resalto o de la grada
ΔE: energía que se pierde en el resalto
Potencia disipada: potencia perdida en el resalto
Eficiencia E2/E1: parte de la energía que queda después del resalto
Cambio del nivel: cuánto sube o baja la superficie del agua en la grada`,
    ca3: `Tramo: parte del canal con una misma pendiente
S0: pendiente del fondo
Sf: pendiente de fricción: energía que se pierde por metro
yn: tirante normal del tramo
yc: tirante crítico
Pendiente: suave si el tirante normal es mayor que el crítico; fuerte si es menor
Perfil: la letra es la pendiente (M suave, S fuerte, C crítica, H horizontal, A adversa) y el número la zona (1 arriba, 2 en medio, 3 abajo)
x|En x: distancia desde el inicio
z: nivel del fondo
y: tirante: profundidad del agua
Fr: número de Froude: menor que 1 es lento, mayor que 1 es rápido
Fr1: número de Froude antes del resalto
Energía: nivel de la línea de energía
T: ancho de la superficie del agua
a: abertura de la compuerta
Cc: coeficiente de contracción del chorro
Antes de compuerta: tirante aguas arriba de la compuerta
Vena contraída: tirante más bajo del chorro, después de la compuerta
Al final: tirante al final del canal
y1: tirante antes del resalto
y2: tirante después del resalto
ΔE: energía que se pierde en el resalto`,
    ca4: `h|Carga h: carga: altura del agua sobre la cresta
H: carga total: h más la carga de velocidad
Tirante h: tirante aguas arriba de la compuerta
Cd: coeficiente de descarga: caudal real entre ideal
C: coeficiente del vertedor
L: longitud de la cresta
P: altura de la cresta sobre el fondo
B: ancho del canal de llegada
b: ancho de la compuerta
a: abertura de la compuerta
Cc: coeficiente de contracción del chorro
y1|Vena contraída: tirante más bajo del chorro, después de la compuerta
y2: tirante conjugado, después del resalto
V1: velocidad en la vena contraída
Fr1: número de Froude en la vena contraída
ΔE: energía que se pierde en el resalto
θ: ángulo del vertedor triangular`,
    cf1: `Var.: variable de la fórmula
Magnitud: qué mide la variable
a: exponente de la variable
Factor f|f: cuánto vale una unidad de origen en las de destino
f^a: factor elevado al exponente
C: coeficiente original
C2: coeficiente en las unidades nuevas
C2/C: por cuánto se multiplica el coeficiente
Dimensiones de C: unidades que arrastra el coeficiente: L longitud, T tiempo, F fuerza
fL: factor de longitud
fT: factor de tiempo
fF: factor de fuerza
R: resultado de la fórmula
fR: factor del resultado
Π: producto de`,
    ag1: `Densidad: masa por volumen
Peso específico: peso por volumen
Viscosidad μ|μ: viscosidad dinámica
Viscosidad ν: viscosidad cinemática: la dinámica entre la densidad
patm: presión atmosférica a esa altitud
patm/γ: presión atmosférica en metros de agua
Hierve si pabs ≤|pv: presión de vapor: si la presión absoluta baja hasta ahí, el agua hierve (cavita)
T: temperatura, en °C`,
  }),
  irrigaciones: cada({
    _: `Σ: suma de
g: gravedad, 9.81 m/s²
Q: caudal
A: área mojada
Rh: radio hidráulico: área entre perímetro mojado
S: pendiente del fondo
n: coeficiente de rugosidad de Manning
v: velocidad
y: tirante: profundidad del agua
T: ancho de la superficie del agua
Mes: mes del año
Pérdida: dónde se pierde la energía
m: pérdida, en metros de agua
%: parte de la pérdida total
γ: peso específico del agua
γc: peso específico del concreto
B: ancho
L: longitud
BL: bordo libre: altura sobre el agua por seguridad
H: carga de energía
ETo: evapotranspiración de referencia: agua que gasta un pasto bien regado
ETc: evapotranspiración del cultivo: Kc por ETo
Kc: coeficiente del cultivo: su consumo entre el del pasto de referencia
π: 3.1416`,
    AG1: `HR: humedad relativa del aire
Tm: temperatura media
u: velocidad del viento
T: temperatura
Ra|Ra ×10: radiación que llega fuera de la atmósfera
Rn: radiación neta: la que queda para evaporar
es−ea: déficit de presión de vapor: qué tan seco está el aire
mm/día: evapotranspiración de un día
mm/mes: evapotranspiración del mes
ΔT: diferencia entre temperatura máxima y mínima
M: número del mes
dr: corrección por la distancia al Sol
ωs: ángulo horario de la puesta del sol
φ: latitud
δ: declinación solar
Tmáx: temperatura máxima media
Tmín: temperatura mínima media
z: altitud
n: horas de sol medidas
N: horas de sol posibles
Rns: radiación neta de onda corta
Rnl: radiación neta de onda larga
Rso: radiación con el cielo despejado
σ: constante de Stefan-Boltzmann`,
    AG2: `Etapa: fase del cultivo
días: duración de la etapa
% del mes: parte del mes con cultivo
Lini: días de la etapa inicial
Ldes: días de desarrollo
Lmed: días de la etapa media
Lfin: días de la etapa final
Ki: Kc inicial
Km: Kc de la etapa media
Kf: Kc al final`,
    AG3: `A|A ha: área sembrada ese mes
Pe: lluvia efectiva: la que aprovecha el cultivo
P: lluvia del mes
Nn|Nn mm: necesidad neta: lo que falta después de la lluvia
Q: caudal que hay que derivar
Kc 1: coeficiente del primer cultivo
Kc 2: coeficiente del segundo cultivo
Ai: área de cada cultivo
Kci: coeficiente de cada cultivo
h: horas de riego por día
du: dotación: caudal continuo por hectárea`,
    AG4: `Oferta: agua que trae el río
Demanda: agua que necesita el riego
Saldo hm³: oferta menos demanda del mes, en millones de m³
O: oferta del mes
D: demanda del mes
eco: caudal ecológico: porcentaje que se deja en el río
A: área del proyecto
K: déficit acumulado
mu: volumen muerto, como porcentaje del útil
pe: pérdidas, como porcentaje del volumen útil`,
    PA1: `Capa: capa del suelo
h: espesor de la capa
θ: humedad en volumen
w: humedad en masa
θcc|θcc %: humedad a capacidad de campo: la que el suelo retiene después de drenar
θpmp|θpmp %: humedad en el punto de marchitez: la planta ya no puede tomarla
mm: agua disponible en la capa
Zr: profundidad de raíces
Ib: infiltración básica del suelo
A: área por regar`,
    PA2: `tb: tiempo en que la infiltración se hace casi constante
S: pendiente
w: ancho o separación
tx: tiempo en que el agua llega a cada punto
e: separación entre surcos
Qdisp: caudal disponible
A: área por regar
t: tiempo`,
    PA3: `hm: presión media en el lateral
Pot: potencia de la bomba
Aspersor: número del aspersor, desde la entrada
x|x m: distancia desde la entrada
P|P m: presión en el aspersor, en metros de agua
q|q m³/h: caudal del aspersor
AD: agua disponible por metro de suelo
Zr: profundidad de raíces
h: horas de riego por día
tc: tiempo para cambiar de posición
Pa: presión de trabajo del aspersor
Δz: desnivel
N: número de salidas
F: factor de salidas de Christiansen: el caudal baja a lo largo del lateral
F1: término para calcular F
C: coeficiente de Hazen-Williams
D: diámetro
ha: altura del elevador del aspersor
hs: carga de succión
η: eficiencia de la bomba`,
    PA4: `Dc: diámetro de la copa del árbol
Kv: corrección por variación del clima
CEa: salinidad del agua de riego
CEmáx: salinidad que el cultivo ya no tolera
K: fracción que se pierde o se usa para lavar sales
r: radio que moja el emisor
I: días entre riegos
q: caudal del emisor
ha: presión de trabajo del emisor
x: exponente del emisor: 0 es autocompensante
n: número de salidas
d: diámetro interior
F: factor de salidas
J: pérdida por metro de tubo
hm: presión media
hf: pérdida por fricción
Δz: desnivel
hmáx: presión mayor
hmín: presión menor`,
    CA1: `Qc: caudal de captación
hv: altura de la ventana
eb: espesor de los barrotes
s: separación entre barrotes
Hc: carga sobre el centro de la ventana
va: velocidad de llegada
Q: caudal de la avenida
φ: coeficiente de velocidad al pie
CL: coeficiente de Lane, según el suelo
CB: coeficiente de Bligh, según el suelo
Lx: camino del agua recorrido
L: camino total del agua`,
    CA2: `Fuerza: carga que actúa en el barraje
kN: valor de la fuerza
brazo|brazo m: distancia al pie del barraje
M|M kN·m: momento respecto al pie
W1|W2: pesos del barraje y de la cimentación
γs: peso sumergido de los sedimentos
hs: altura de los sedimentos
μ: coeficiente de fricción en la base
c: parte de la subpresión que se toma
e: espesor de la cimentación
h: lámina de agua sobre la cresta`,
    CA3: `a: coeficiente de Camp, según el diámetro
d: diámetro de la partícula por retener
h: profundidad de la cámara
T: ancho del canal
θ: ángulo de la transición
C: coeficiente del vertedero
hv: carga sobre el vertedero
Cs: concentración de sedimentos
t: tiempo entre lavados
ρs: densidad del sedimento
s: densidad relativa del sedimento
ν: viscosidad cinemática del agua
n: número de naves`,
    CO2: `Régimen: escalón a escalón: el agua cae en cada grada. Rasante: pasa por encima de todas
Δz: desnivel
N: número de escalones
f: factor de fricción del agua con aire
α: inclinación de las gradas
k: valor auxiliar, f/(8 sen α)
ΔH/H: parte de la energía que se disipa
H: energía total`,
    CO3: `x|x m: distancia horizontal
z|z m: nivel del fondo
y|y m: tirante
v|v m/s: velocidad
E|E m: energía específica
Δz: desnivel
Ee: energía al final de la rápida`,
    CO4: `ΔH: diferencia de nivel disponible
A: área del tubo
n: Manning del tubo, o número de tubos en Qt`,
    CO5: `e: espesor de los barrotes de la rejilla
s: separación entre barrotes
θ: inclinación de la rejilla
L1|L2|L3: longitud de cada tramo del sifón
α1|α2: ángulo de cada codo
C: coeficiente de Hazen-Williams
f: factor de fricción de Darcy
Re: número de Reynolds
ε: rugosidad del tubo
ν: viscosidad cinemática del agua`,
    CO6: `Punto: A y D están en el canal; B y C, en los extremos de la canoa
fondo: cota del fondo
agua: cota de la superficie del agua
energía: cota de la línea de energía
yt: tirante para el ancho calculado
k: relación entre ancho y tirante
vc: velocidad en el canal
hv: carga de velocidad en la canoa
e: espesor de las paredes`,
    DI1: `yn1: tirante normal antes del vertedero
yn2: tirante normal después del vertedero
F2: número de Froude
x|x m: distancia sobre la cresta
y|y m: tirante en el canal
h|h m: carga sobre la cresta
Q|Q m³/s: caudal que sigue en el canal
p: altura de la cresta sobre el fondo
C: coeficiente del vertedero lateral
E: energía específica, que se toma constante
ΔL: tramo de cresta
ΔQ: caudal que sale en ese tramo
hm: carga media`,
    DI4: `Lb: lámina bruta de riego
A: área de la parcela
C: coeficiente del vertedero
y2: tirante aguas abajo
p: altura de la cresta`,
  }),
  estructural: cada({
    _: `x: distancia desde el inicio de la barra; en los nodos, posición horizontal
y: posición vertical del nodo
i-j: nodo donde empieza la barra y nodo donde termina
L: longitud de la barra
L#: longitud de ese tramo
cos: coseno del ángulo de la barra
sen: seno del ángulo de la barra
α: ángulo de la barra con la horizontal
E: módulo de elasticidad del material
A: área de la sección
I: inercia de la sección: resistencia a doblarse
EA: rigidez axial, E por A
EI: rigidez a flexión, E por I
Rótulas: extremos que giran libres, sin momento
u (X): número del desplazamiento horizontal del nodo
v (Y): número del desplazamiento vertical del nodo
u: desplazamiento horizontal
v: desplazamiento vertical
u#: desplazamiento horizontal de ese nodo
v#: desplazamiento vertical de ese nodo
θ: giro
θ#: giro de ese nodo
N: fuerza axial: + estira la barra y − la comprime
V: fuerza cortante
M: momento flector
w: carga repartida, por metro
P: carga puntual
Rx: reacción horizontal
Ry: reacción vertical
Rx#: reacción horizontal en ese nodo
Ry#: reacción vertical en ese nodo
Fx: fuerza horizontal
Fy: fuerza vertical
GDL: grado de libertad: cada movimiento posible de un nodo
N° GDL: número del grado de libertad: cada movimiento posible de un nodo
Σ: suma de
ΣFx: suma de fuerzas horizontales; debe dar cero
ΣFy: suma de fuerzas verticales; debe dar cero
ΣM: suma de momentos; debe dar cero
FEM en i: momento de empotramiento en el inicio, como si la barra tuviera los extremos fijos
FEM en j: momento de empotramiento en el final, como si la barra tuviera los extremos fijos
FEM: momento de empotramiento: el de la barra con los extremos fijos
FEM#: momento de empotramiento en el primer nodo de esa barra
Mij: momento en el inicio de la barra
Mji: momento en el final de la barra
M#: momento; si lleva dos números, en el extremo del primer nodo de esa barra
ψ: giro de la cuerda: desplazamiento entre extremos, entre la longitud
ψ#: giro de la cuerda de esa barra
Rigidez: resultado con el método de la rigidez, para comparar
N rigidez: fuerza axial con el método de la rigidez, para comparar`,
    rigidez: `k: matriz de rigidez de la barra: fuerzas que hacen falta para moverla
f#: fuerzas en los extremos de la barra con los nodos fijos
T: matriz que pasa de los ejes de la barra a los de la estructura
K: matriz de rigidez de toda la estructura
P: cargas aplicadas en los nodos
F0: fuerzas en los nodos por las cargas de las barras
F#: fuerzas en los nodos por las cargas de las barras
−F0: fuerzas en los nodos por las cargas de las barras, con signo cambiado
F: cargas totales en los grados de libertad libres
Kls: parte de la rigidez que une los nodos libres con los apoyos
ds: movimientos conocidos de los apoyos
−Kls·ds: efecto del asentamiento de los apoyos
d: desplazamientos de los nodos
f: fuerzas en los extremos de la barra
R: reacciones
Local: número en los ejes de la barra
Global: número en los ejes de la estructura
V#: cortante en el extremo, con los nodos fijos`,
    pendiente: `FEM': momento de empotramiento cuando el otro extremo gira libre
θi: giro del nodo inicial
θj: giro del nodo final
ui: desplazamiento horizontal del nodo inicial
uj: desplazamiento horizontal del nodo final
vi: desplazamiento vertical del nodo inicial
vj: desplazamiento vertical del nodo final
Δ#: desplazamiento desconocido
n: número de incógnitas`,
    cross: `K: rigidez al giro: 4EI/L si el otro extremo es fijo y 3EI/L si gira libre
K#: rigidez al giro de ese extremo
ΣK: suma de las rigideces que llegan al nodo
FD: factor de distribución: parte del momento que toma cada barra
FD#: factor de distribución de ese extremo
Transp.: parte del momento que pasa al otro extremo
Δ': desplazamiento de prueba
Δ#: desplazamiento verdadero
δ: desplazamiento de cada carga en ese movimiento
x#: factor que multiplica el caso de prueba
V#: fuerza que falta equilibrar`,
    kani: `C: momento de empotramiento del extremo
C#: momento de empotramiento de ese extremo
ΣC: suma de momentos de empotramiento en el nodo
μ: factor de giro del extremo
μij: factor de giro del extremo
μ#: factor de giro de ese extremo
M'ij: contribución del giro de este nodo
M'ji: contribución del giro del nodo lejano
M'#: contribución del giro
M''ij: contribución del desplazamiento
M''#: contribución del desplazamiento
ν: factor de desplazamiento
ν#: factor de desplazamiento de esa barra
δ: desplazamiento de cada carga
Δ#: desplazamiento desconocido
V#: fuerza que falta equilibrar`,
    takabeya: `C: momento de empotramiento del extremo
ΣC: suma de momentos de empotramiento en el nodo
K: rigidez de la barra, EI/L
K0: rigidez que se toma como referencia
K#: rigidez que se toma como referencia
k: rigidez relativa, K/K0
φ: giro del nodo, llevado a unidades de momento
φi: giro del nodo, llevado a unidades de momento
φj: giro del nodo lejano, llevado a unidades de momento
ρi: suma de 2k de las barras del nodo
γij: factor de giro, k/ρ
ψ': giro de la cuerda, llevado a unidades de momento
ψ'ij: giro de la cuerda, llevado a unidades de momento
θi: giro del nodo`,
    dobleint: `C: constante de integración
C#: constante de integración de ese tramo
D: constante de integración
D#: constante de integración de ese tramo
v'': segunda derivada de la elástica: la curvatura
v: deflexión
v#: deflexión en ese tramo
θ#: giro en ese tramo
M#: momento en ese tramo
Constante: valor que se halla con los apoyos`,
    macaulay: `a: punto donde empieza cada carga
Origen: carga que produce el término
Término: función que solo cuenta después del punto a
C#: constante de integración
v'': segunda derivada de la elástica: la curvatura
v: deflexión`,
    areamom: `S: área del diagrama M/EI: cambio de giro
S#: área de ese tramo del diagrama M/EI
Q#: momento del área de ese tramo
xc: centro del área
xc#: centro del área de ese tramo
h: largo del tramo
s: distancia desde el inicio del tramo
θA: giro en A, el inicio
θB: giro en B, el final
vA: deflexión en A
vB: deflexión en B
xA: posición de A
xB: posición de B
t: desviación entre las tangentes: momento del área M/EI
θE: giro en el empotramiento
θI: giro en el inicio
vI: deflexión en el inicio
A: inicio del tramo de barra
M#: momento en ese tramo
M/EI: momento entre rigidez: la curvatura
EI#: rigidez a flexión de ese tramo`,
    conjugada: `w': carga de la viga conjugada, M/EI
V': cortante de la viga conjugada: es el giro real
M': momento de la viga conjugada: es la deflexión real
W: carga total de la viga conjugada en el tramo
W#: carga total de ese tramo de la viga conjugada
ΣW: carga total de la viga conjugada
xc: centro de la carga del tramo
xc#: centro de la carga de ese tramo
Q#: momento de la carga de ese tramo
h: largo del tramo
s: distancia desde el inicio del tramo
F': reacción de la viga conjugada
M'A: momento conjugado en el inicio
M'B: momento conjugado en el final
V'A: cortante conjugado en el inicio
V'B: cortante conjugado en el final
xA: posición del inicio
xB: posición del final
Mw: momento de la carga conjugada
M#: momento real en ese tramo
Se sabe: condición conocida del apoyo real
EI#: rigidez a flexión de ese tramo`,
    virtual: `m: momento por la carga de 1
n: axial por la carga de 1
r: reacción por la carga de 1
R: reacción por las cargas reales
δ: deflexión buscada
δM: parte de la deflexión que viene del momento
θM: parte del giro que viene del momento
Δapoyo: asentamiento del apoyo
κ: curvatura por temperatura
Δu: cambio uniforme de temperatura
α: coeficiente de dilatación
k: rigidez del resorte
N·n·L/EA: aporte de cada barra a la deflexión`,
    energia: `U: energía de deformación
U(M): energía por flexión
U(N): energía por axial
W: trabajo de las cargas
δ: desplazamiento donde actúa la carga
q: desplazamiento bajo la carga repartida
R: fuerza en el resorte
k: rigidez del resorte`,
    castdef: `U: energía de deformación
Q: carga imaginaria en el punto buscado; al final vale cero
m: cambio del momento por cada unidad de Q
n: cambio del axial por cada unidad de Q
∂N/∂Q: cambio del axial por cada unidad de Q
δ: deflexión buscada
δM: parte de la deflexión que viene del momento
θM: parte del giro que viene del momento
h: paso para comprobar la derivada
R: fuerza en el resorte
k: rigidez del resorte`,
    estab: `g: grado: 0 es isostática, mayor que 0 hiperestática y menor que 0 inestable
b: número de barras
r: número de reacciones
n: número de nodos
c: condiciones por rótulas
B: matriz de equilibrio
M en A: momento respecto al punto A
A: punto respecto al que se toman momentos`,
    henneberg: `B: matriz de equilibrio de los nodos
P: cargas en los nodos
q: fuerzas de barra y reacciones
g: grado: incógnitas menos ecuaciones
det: determinante; si es cero, la cercha es inestable
b: número de barras
r: número de reacciones
n: número de nodos
N matriz: fuerza axial con todas las ecuaciones juntas`,
    influencia: `X: posición de la carga de 1
s: posición de la carga dentro de la barra
η: ordenada de la línea de influencia: respuesta con la carga de 1 en ese punto
K: matriz de rigidez
c: respuesta por cada desplazamiento de 1
z: solución que da la línea de influencia
R#: respuesta con los nodos fijos
F: fuerzas en los nodos por la carga de 1
A: área bajo la línea de influencia; por la carga repartida da la respuesta`,
    seccion: `FX: fuerza horizontal en el extremo
FY: fuerza vertical en el extremo
Fx': fuerza a lo largo de la barra
Fy': fuerza perpendicular a la barra
Mi: momento en el inicio
Mj: momento en el final
R: resultante de la carga repartida hasta el corte
s: posición de la resultante
d: distancia al corte
σ: esfuerzo axial, N/A
ΣFx': suma de fuerzas a lo largo de la barra
ΣFy': suma de fuerzas perpendiculares a la barra`,
    letras: `Letra: símbolo que se usa en las fórmulas
ux: desplazamiento horizontal
uy: desplazamiento vertical
Motor: valor calculado con números, para comparar`,
    holgura: `h: holgura: espacio libre antes de tocar el tope
δ#: desplazamiento sin el tope
λ: parte de la carga con la que se toca el tope
f: flexibilidad: desplazamiento con una fuerza de 1 en el tope
δ: desplazamiento sin el tope
R: fuerza en el tope`,
    fuerzas: `g: grado: cuántas fuerzas sobran
B#: número de barra
δkj: desplazamiento en k por una redundante j de 1
δk#: desplazamiento en k por las cargas, sin redundantes
δ: flexibilidades: desplazamientos con redundantes de 1
δ#: desplazamiento por las cargas o por la redundante de 1
X: redundantes: fuerzas que se quitaron y se buscan
X#: redundante: fuerza que se quitó y se busca
M0: momento por las cargas, sin redundantes
N0: axial por las cargas, sin redundantes
R0: reacción por las cargas, sin redundantes
mk: momento con la redundante k igual a 1
mj: momento con la redundante j igual a 1
nk: axial con la redundante k igual a 1
nj: axial con la redundante j igual a 1
rj: reacción con la redundante j igual a 1
kres: rigidez del resorte
α: coeficiente de dilatación
κ: curvatura por temperatura`,
    tresmom: `Vano: tramo entre dos apoyos
A: área del diagrama de momentos del tramo como viga simple
a: distancia del centro de esa área al apoyo izquierdo
b: distancia del centro de esa área al apoyo derecho
φ#: giro del extremo del tramo como viga simple
Mi: momento en el apoyo
Δv#: diferencia de asentamiento entre apoyos
V#: cortante del tramo como viga simple
ΔM: diferencia de momentos entre los extremos
ΔM/L: corrección del cortante por los momentos
V0 izq: cortante a la izquierda, como viga simple
V0 der: cortante a la derecha, como viga simple
M#: momento en ese apoyo`,
    castigliano: `g: grado: cuántas fuerzas sobran
U: energía de deformación
X: redundantes: fuerzas que se quitaron y se buscan
Xk: redundante: fuerza que se quitó y se busca
X#: redundante: fuerza que se quitó y se busca
Δk: desplazamiento donde actúa la redundante
M0: momento por las cargas, sin redundantes
N0: axial por las cargas, sin redundantes
mk: momento con la redundante k igual a 1
nk: axial con la redundante k igual a 1
δ: flexibilidades
B#: número de barra
R: fuerza en el resorte
k: rigidez del resorte
h: paso para comprobar la derivada
U (M): energía por flexión
U (N): energía por axial`,
    nudoscer: `b: número de barras
r: número de reacciones
n: número de nodos
T: tensión: la barra se estira
C: compresión: la barra se acorta
T/C: tensión (T) o compresión (C)
N#: fuerza axial en esa barra
N nudos: fuerza axial con el equilibrio de los nodos`,
    ritter: `b: número de barras
r: número de reacciones
n: número de nodos
T: tensión: la barra se estira
C: compresión: la barra se acorta
T/C: tensión (T) o compresión (C)
N#: fuerza axial en esa barra
O: punto respecto al que se toman momentos
d: distancia de la fuerza al punto O`,
  }),
};

// ---------------------------------------------------------------- ayuda de los campos, por el nombre que se ve en la pantalla
const CAMPOS = {
  canales: lee(`Coeficiente de Coriolis, α: Corrige la energía por la velocidad desigual
Tirante crítico: Tirante de energía mínima, con Froude igual a 1
Tipo de cuenco: Obra al pie de la rápida donde se forma el resalto
Criterio de diseño: Regla que fija las medidas de la sección
Número de contracciones: Lados donde la cresta no llega a la pared: 0, 1 o 2
Ancho de garganta, W: Parte más angosta; da nombre al tamaño del aforador
Velocidad de llegada: Velocidad del agua antes de la estructura
Tirante, y: Profundidad del agua, medida desde el fondo
Tirante: Profundidad del agua, medida desde el fondo
Tirante, y₀: Profundidad del agua a la llegada
Velocidad, V₀: Velocidad del agua a la llegada
Caudal, Q: Volumen de agua que pasa por segundo
n de Manning: Rugosidad del material. Concreto liso 0.013, tierra 0.025
C de Chézy: Coeficiente de resistencia: más alto si el canal es más liso
n: Rugosidad de Manning del tramo
Energía específica, E: Tirante más carga de velocidad, V²/2g
Coeficiente de contracción, Cc: Cuánto se angosta el chorro; 0.61 en una arista viva
Coeficiente de descarga, Cd: Caudal real entre ideal; cerca de 0.6 en un orificio o vertedero delgado
Carga, h: Altura del agua sobre la cresta, medida aguas arriba
Carga, ha: Altura del agua en la entrada, antes de la garganta
Rugosidad de la tubería, ε: Tamaño de las asperezas de la pared. PVC 0.0015 mm, acero 0.045 mm
ΣK hasta la cima: Suma de los coeficientes de pérdida local entre la entrada y la cima
Relación b/y: Ancho del fondo entre tirante
V a 0.6h: Velocidad medida al 60 % de la profundidad
V a 0.2h: Velocidad medida al 20 % de la profundidad
V a 0.8h: Velocidad medida al 80 % de la profundidad
Velocidad mínima: Más despacio, los sedimentos se asientan
Bordo libre: Altura del canal que queda sobre el agua, por seguridad`),
  suelos: lee(`Sobrecarga, q: Carga repartida sobre la superficie del terreno
Sobrecarga final: Carga repartida sobre la superficie, al final
Porción fina ensayada: Material que se usó en el ensayo Proctor
Sobretamaño (masa seca): Grava que se quitó antes del ensayo
Peso seco máximo (Proctor): El mayor peso seco que se logró en el ensayo
Saturación en zona capilar: Parte de los vacíos con agua sobre el nivel freático
Tensión superficial: Fuerza por metro en la superficie del agua; 0.073 N/m a 20 °C
Seco: Peso unitario seco del material
Golpes: Golpes de la copa de Casagrande hasta cerrar la ranura
Carga h: Altura de agua que empuja el flujo
Masa de la tara: Masa del recipiente vacío
Gravedad específica Gs: Densidad de los sólidos entre la del agua; casi siempre de 2.6 a 2.8
Gravedad específica, Gs: Densidad de los sólidos entre la del agua; casi siempre de 2.6 a 2.8
Relación de vacíos e: Volumen de vacíos entre volumen de sólidos
Relación de vacíos: Volumen de vacíos entre volumen de sólidos
Porosidad n: Volumen de vacíos entre volumen total
Humedad w: Masa de agua entre masa de sólidos
Saturación Sr: Parte de los vacíos que está llena de agua
Contenido de aire na: Volumen de aire entre volumen total
Pasa el N°200: Finos: partículas menores que 0.075 mm
Pasa el N°4: Partículas menores que 4.75 mm: arena y finos
Pasa el N°10: Partículas menores que 2 mm
Pasa el N°40: Partículas menores que 0.425 mm
Cu (si finos ≤ 12 %): Coeficiente de uniformidad, D60/D10
Cc (si finos ≤ 12 %): Coeficiente de curvatura, D30²/(D10·D60)
Límite líquido: Humedad en que el suelo pasa de plástico a líquido
Límite plástico: Humedad en que un rollito de 3 mm se agrieta
% menor a 2 µm (opcional): Porcentaje de arcilla, para la actividad
Franja granulométrica: Porcentajes que la norma permite en cada tamiz
Diámetro D10: Tamaño por debajo del cual está el 10 % del suelo
D50: Tamaño por debajo del cual está el 50 % del suelo
Gravedad específica bulk de la grava: Se calcula con el volumen de la partícula completa, con sus poros
Esponjamiento: Cuánto crece el volumen al excavar
Grado de compactación: Peso seco que se logra entre el máximo del Proctor
Compactación exigida: Porcentaje de la densidad máxima del Proctor que pide la obra
Tolerancia de w (±): Cuánto se puede alejar la humedad de la óptima
Canales de flujo, Nf: Espacios entre líneas de corriente de la red
Caídas de potencial, Nd: Espacios entre líneas equipotenciales de la red
Lado del último cuadro: Largo del cuadro por donde sale el agua; da el gradiente de salida
Gradiente crítico: Gradiente con que el suelo se levanta; cerca de 1
Caídas recorridas: Cuántas caídas de potencial hay hasta el punto
w %: Humedad de la muestra
γ: Peso unitario del suelo sobre el agua
γsat: Peso unitario del suelo saturado, bajo el agua
Piezómetro: Altura a la que sube el agua en ese estrato, si no es la del nivel freático
k: Permeabilidad: qué tan fácil pasa el agua
Zona capilar: Altura que el agua sube sobre el nivel freático
e: Relación de vacíos en el banco
km: Distancia de acarreo
Costo/m³: Costo del material en el banco`),
  suelos2: lee(`Inclinación del talud, β: Ángulo del talud con la horizontal
Consolidación isotrópica: La muestra se consolida con la misma presión en todas las direcciones
Probetas: Muestras del mismo suelo, cada una con otra presión de celda
Envolvente de falla: Recta que toca los círculos de Mohr en la falla
Resistencia de fuste en arena: Fricción a lo largo del pilote
Resistencia de punta en arena: Lo que aporta el suelo bajo la punta
Resistencia de fuste de un pilote: Fricción a lo largo del pilote
Resistencia de punta de un pilote: Lo que aporta el suelo bajo la punta
Plano de falla: Superficie por donde desliza el suelo
Excentricidad en B: Distancia de la carga al centro, en el sentido del ancho
Excentricidad en L: Distancia de la carga al centro, en el sentido del largo
Empuje pasivo: Lo que resiste el suelo delante del muro
q, P: Presión o fuerza de la carga
Ángulo de fricción crítico, φ′cr: Fricción cuando el suelo se deforma sin cambiar de volumen
Exceso de presión inicial arriba: Presión de poros que agrega la carga, al inicio
Factor mínimo a volteo: Valor que exige la norma o el profesor
Zona de los centros: Lugar donde se buscan los centros de los círculos de falla
Relación de vacíos inicial, e₀: Volumen de vacíos entre volumen de sólidos, antes de cargar
e0: Relación de vacíos inicial
e: Relación de vacíos
σ': Esfuerzo efectivo aplicado
ΔH: Asentamiento de la muestra
Cc: Índice de compresión: pendiente de la recta virgen
Cr: Índice de recompresión: pendiente al descargar
OCR: Razón de sobreconsolidación: preconsolidación entre esfuerzo actual
Cα: Índice de compresión secundaria
Δσ: Aumento de esfuerzo por la carga
Método para σ′p: σ′p es la preconsolidación: el mayor esfuerzo que ha soportado el suelo
Preconsolidación, σ′p: El mayor esfuerzo efectivo que ha soportado el suelo
Drenaje: Doble si el agua sale por arriba y por abajo; simple si sale por un solo lado
Coeficiente de consolidación, cv: Qué tan rápido se consolida la arcilla
Grado de consolidación buscado, U: Parte del asentamiento final que ya ocurrió
Profundidad de desplante: Del terreno a la base de la zapata
Profundidad de desplante, Df: Del terreno a la base de la zapata
Peso unitario efectivo bajo la base, γ′: Si hay agua, el sumergido
Relación de Poisson: Cuánto se ensancha el suelo al comprimirlo. Arena 0.3, arcilla saturada 0.5
Cohesión, c′: Resistencia al corte que no depende del esfuerzo
Ángulo de fricción, φ′: Parte de la resistencia que crece con el esfuerzo
N: Fuerza normal, vertical
T pico: Mayor fuerza de corte medida
σ: Esfuerzo normal
τ pico: Mayor esfuerzo cortante medido
Carga P: Fuerza vertical en cada lectura
Pendiente M: Inclinación de la línea de estado crítico en el plano p′-q
Pendiente de compresión, λ: Pendiente de la línea de compresión normal, e contra ln p′
Pendiente de recompresión, κ: Pendiente al descargar y recargar, e contra ln p′
p': Esfuerzo medio efectivo
Fricción entre muro y suelo, δ: Ángulo de rozamiento; suele tomarse de ½ a ⅔ de φ′
Coeficiente de presión de poros, ru: Presión de poros entre el peso del suelo que hay encima
Número de dovelas: Franjas verticales en que se divide la masa que desliza
K0: Coeficiente de empuje en reposo: esfuerzo horizontal entre vertical
N60: Golpes del ensayo SPT, corregidos al 60 % de la energía
cu: Resistencia al corte no drenada de la arcilla
K/K₀: Empuje junto al pilote entre el de reposo; cerca de 1 en pilotes hincados
Relación δ/φ′: Fricción entre pilote y suelo, como parte de φ′
Factor Nq: Factor de capacidad de carga de la punta
cu promedio en el fuste: Resistencia no drenada media a lo largo del pilote
cu en la punta: Resistencia no drenada bajo la punta
Factor de profundidad, D: De la corona al estrato firme, entre la altura del talud
Inclinación del relleno, α: Ángulo de la superficie del relleno con la horizontal
Presión de preconsolidación, p′c: Mayor esfuerzo medio efectivo que ha soportado el suelo
Presión inicial, p′₀: Esfuerzo medio efectivo al empezar el ensayo
Resistencia de fuste en arcilla: α usa la resistencia no drenada; β, el esfuerzo efectivo; λ combina los dos
Presión admisible: Bruta divide toda la capacidad. Neta descuenta primero el peso del suelo excavado, q`),
  fluidos1: lee(`Subpresión: Empuje del agua hacia arriba, bajo la base
Tensión superficial, σ: Fuerza por metro en la superficie del líquido; agua, 0.073 N/m a 20 °C
Velocidad del álabe, u: Velocidad con que se mueve la pala que recibe el chorro
Velocidad de giro, ω: Vueltas o radianes por unidad de tiempo
Pérdida en el codo, hL: Energía que se pierde en el codo, en metros
Relación entre velocidad media y medida: 1 si la velocidad es igual en toda la sección
Radio que gira, R: Radio del cilindro que se mueve
Izq.: S de esa capa: Densidad relativa: densidad del líquido entre la del agua
Der.: S de esa capa: Densidad relativa: densidad del líquido entre la del agua
Viscosidad dinámica, μ: Resistencia del fluido a deslizar
Viscosidad cinemática, ν: Viscosidad dinámica entre densidad
Módulo volumétrico, E: Resistencia del líquido a comprimirse. Agua: 2200 MPa
Ángulo de contacto, θ: Entre el líquido y la pared. Agua limpia y vidrio: 0°
Holgura radial, e: Espesor de la película entre el eje y el cojinete
Par, T: Fuerza de giro
Ventaja de la palanca: Cuánto multiplica la palanca la fuerza aplicada; 1 si no hay
Factor de subpresión, K: Parte de la presión que actúa bajo la base; 1 si no hay drenes
Fricción en la base, μ: Coeficiente de rozamiento entre la presa y el suelo
FS al volteo: Factor de seguridad: momento que estabiliza entre el que voltea
FS al deslizamiento: Factor de seguridad: fuerza de fricción entre fuerza horizontal
Excentricidad, e: Distancia de la resultante al centro de la base
Altura de G sobre la base: G es el centro de gravedad del cuerpo
Altura metacéntrica, GM: Del centro de gravedad al metacentro; positiva es estable
Calado, d: Profundidad que se hunde el cuerpo
Pérdida, hL: Energía que se pierde entre las dos secciones, en metros
Coeficiente de pérdida extra, K: Se agrega una pérdida de K·V²/2g
Altura de la máquina, Hm: Energía que da la bomba o que toma la turbina, en metros
Eficiencia η: Potencia útil entre la que entra
Coeficiente, C: Caudal o velocidad real entre ideal
Coeficiente, Cd: Coeficiente de descarga: caudal real entre ideal; 0.6 en arista viva
Coeficiente de velocidad, Cv: Velocidad real del chorro entre la ideal; cerca de 0.98
Coeficiente de contracción, Cc: Área del chorro entre área del orificio; 0.62 en arista viva
Coeficiente de la tobera, Cv: Velocidad real del chorro entre la ideal; cerca de 0.98
Coeficiente, k: Parte de la velocidad relativa que se conserva; 1 si no hay fricción
Ángulo de desvío, β: Cuánto cambia de dirección el chorro
Rendimiento η: Potencia útil entre la del chorro
Presión del gas, pg: Presión manométrica del gas sobre el líquido; 0 si está abierto al aire
Profundidad de F, hcp: Profundidad del centro de presiones, donde actúa la fuerza
Exponente (1 isotérmico): 1 si la temperatura no cambia; 1.4 en aire sin intercambio de calor
D: Diámetro del tubo
V: Velocidad; deje en blanco lo que no sepa
Q: Caudal; deje en blanco lo que no sepa
S: Densidad relativa: densidad del líquido entre la del agua. Agua 1, mercurio 13.6
Δz: Lo que baja o sube el tramo`),
  fluidos2: lee(`Suma de pérdidas locales, ΣK: Suma de los coeficientes de accesorios, entrada y salida
Factor de fricción, f: Factor de Darcy
n de Manning: Rugosidad del material. Concreto liso 0.013, tierra 0.025
NPSH requerido: Carga neta de succión que pide el fabricante para que la bomba no cavite
Módulo de elasticidad, E: Rigidez del material del tubo
Coeficiente de velocidad, Cv: Velocidad real del chorro entre la ideal
Coeficiente de contracción, Cc: Área del chorro entre área del orificio
Coeficiente C de Hazen-Williams: Más alto si el tubo es más liso; PVC 150
Dotación: Agua por persona y por día
Diámetro de la chimenea: Tanque vertical que amortigua el golpe de ariete
Contracciones laterales: Lados donde la cresta no llega a la pared: 0, 1 o 2
Maniobra: Cómo se cierra la válvula
Rugosidad, ε: Tamaño de las asperezas de la pared. PVC 0.0015 mm, acero 0.045 mm
Número de Reynolds: Menor que 2000 es laminar; mayor que 4000, turbulento
f dado: Factor de fricción de Darcy
Coeficiente de descarga, Cd: Caudal real entre ideal
FMD: Factor máximo diario: consumo del día mayor entre el promedio
FMH: Factor máximo horario: consumo de la hora mayor entre el máximo diario
Coeficiente de Bresse: Según el costo local de energía y tubería; de 0.7 a 1.6
Desnivel: Diferencia de altura entre los dos niveles de agua
Celeridad: Velocidad con que viaja la onda de presión
Pendiente S0: Lo que baja el fondo por cada metro: 0.001 baja 1 m en 1000 m`),
  irrigaciones: lee(`n de Manning: Rugosidad del material. Concreto liso 0.013, tierra 0.025
Bordo libre: Altura del canal que queda sobre el agua, por seguridad
Eficiencia de aplicación, Ea: Parte del agua aplicada que queda en las raíces
Fracción de agotamiento, p: Parte del agua disponible que se deja gastar antes de regar
Infiltración básica: Velocidad con que entra el agua cuando el suelo ya está mojado
Uniformidad, CU: Qué tan pareja cae el agua: 100 % es igual en todo el campo
Variación de fábrica, CV: Diferencia entre emisores nuevos iguales
Pérdida en la entrada, Ke: Coeficiente de pérdida, por V²/2g
Pérdida en la salida, Ks: Coeficiente de pérdida, por V²/2g
Pérdida en la entrada, Ki: Coeficiente de pérdida, por V²/2g
Pérdida en la salida, Ko: Coeficiente de pérdida, por V²/2g
Pérdida en los codos, Kc: Coeficiente de pérdida, por V²/2g
Sismo horizontal, kh: Fuerza del sismo como parte del peso
Solado delantero: Losa aguas arriba del barraje, que alarga el camino del agua
Longitud vertical de dentellones: Muros enterrados que alargan el camino del agua
Percolación y otros usos: Agua que se pierde hacia abajo o se usa en preparar el terreno
Lámina neta, Ln: Agua que necesita el suelo en cada riego
Lámina bruta: Lámina neta entre la eficiencia
Volumen muerto: Parte del embalse que no se usa y se llena de sedimentos
Suelo mojado mínimo: Parte del área que deben mojar los emisores
ETc de diseño: Consumo del cultivo en el mes más exigente
Factor de subpresión: Parte de la presión del agua que actúa bajo la base
Sumergencia límite, k: Relación de niveles desde la que el agua de abajo frena el flujo
Kini: Kc de la etapa inicial
Kmed: Kc de la etapa media
Kfin: Kc al final
Lini: Días de la etapa inicial
Ldes: Días de desarrollo
Lmed: Días de la etapa media
Lfin: Días de la etapa final
k: Coeficiente de la infiltración: Z = k·tᵃ
ETo: Evapotranspiración de referencia: agua que gasta un pasto bien regado
Etapa inicial: Días desde la siembra hasta cubrir el 10 % del suelo`),
};
// patrones para nombres que se repiten con variantes
const PATRON = {
  fluidos1: [[/^(Densidad relativa|.*: densidad relativa).*, S\d?$|, S$/i, 'Densidad del líquido entre la del agua. Agua 1, mercurio 13.6'], [/capa sup/i, 'Espesor del líquido que flota encima; 0 si no hay'], [/^Izq.*gas|^Der.*gas|gas, pg/i, 'Presión manométrica del gas; 0 si está abierto al aire']],
  irrigaciones: [[/^Kc /, 'Coeficiente del cultivo: su consumo entre el del pasto de referencia']],
};
// ---------------------------------------------------------------- opciones: se explica la que está elegida
const OPCIONES = {
  canales: lee(`Sección única: Toma toda la sección con una sola velocidad media
Energía, α(y): Busca el tirante de energía mínima, con α según el tirante
Momentum, β(y): Busca el tirante de fuerza específica mínima, con β según el tirante
Horton-Einstein: Supone la misma velocidad en todos los tramos
Pavlovskii: Suma las fuerzas de resistencia de los tramos
Lotter: Suma los caudales de los tramos
Sieñchin: Longitud de 5 a 10 veces (y₂ − y₁), según el talud
USBR: Curva de la Oficina de Recuperación de EE. UU., según el número de Froude
USBR, √(C·y): Regla de la Oficina de Recuperación de EE. UU., según el caudal
USBR tipo III: Cuenco corto con dados, de la Oficina de Recuperación de EE. UU.; Froude mayor que 4.5
USBR tipo IV: Cuenco de la Oficina de Recuperación de EE. UU. para Froude de 2.5 a 4.5
SAF: Cuenco pequeño con dados, del laboratorio Saint Anthony Falls
Manning: Usa la rugosidad n del material
Chézy: Usa el coeficiente C
Francis: Fórmula para vertederos de pared delgada con poca altura de agua
Rehbock: Fórmula para vertederos de pared delgada sin contracción
Cipoletti: Trapecio con taludes 1H:4V, que compensan la contracción
Cimacio (Creager): Cresta curva con la forma de la lámina de agua
Cresta ancha: El agua pasa sobre un muro grueso, casi horizontal`),
  suelos2: lee(`Boussinesq: Suelo homogéneo y elástico; el más usado
Westergaard: Suelo con capas delgadas rígidas; da esfuerzos menores
2:1: Aproximación: la carga se abre 1 a cada 2 de profundidad
CD: Consolidado drenado: el agua sale y se mide la resistencia efectiva
CD (drenado): El agua sale durante la carga y no hay presión de poros
CU (no drenado): El agua no sale durante la carga y sube la presión de poros
CU con u medida: Consolidado no drenado, midiendo la presión de poros
UU: No consolidado no drenado: da la resistencia no drenada cu
Schmertmann (Iz): Suma la deformación de cada capa con el factor de influencia Iz
Elástico (F1, F2): Teoría de la elasticidad con los factores de Steinbrenner
Reposo K0: El muro no se mueve
Activo Rankine: El muro se aleja del suelo; no toma en cuenta la fricción con el muro
Activo Coulomb: El muro se aleja del suelo; toma en cuenta la fricción con el muro
Pasivo Rankine: El muro empuja el suelo; no toma en cuenta la fricción con el muro
Pasivo Coulomb: El muro empuja el suelo; toma en cuenta la fricción con el muro
Bishop simplificado: Equilibrio de momentos, con las fuerzas entre dovelas horizontales
Fellenius: Ignora las fuerzas entre dovelas; suele dar un factor menor
Janbu simplificado: Equilibrio de fuerzas; sirve para fallas alargadas
Taylor: Suelo homogéneo, sin agua
Bishop-Morgenstern: Con presión de poros por medio de ru
α (Terzaghi y otros): Usa una parte α de la resistencia no drenada
α (API): Usa una parte α, con la regla del Instituto Americano del Petróleo
β (Burland): Usa el esfuerzo vertical efectivo por un coeficiente β
λ: Combina el esfuerzo efectivo y la resistencia no drenada
SPT (Meyerhof): Usa los golpes del ensayo de penetración estándar`),
  fluidos1: lee(`Con holgura a: Suma también el roce del líquido bajo el fondo`),
};

// ---------------------------------------------------------------- estructuras: casos de carga, formularios y tablas
const CASOS = { CP: 'carga permanente', CT: 'carga temporal', CTT: 'carga temporal de techo', CS: 'carga sísmica', CE: 'carga por empuje', EMP: 'empuje del suelo', V: 'viento' };
export const CASOS_LARGO = { CP: 'Carga permanente: peso propio, pisos, paredes y todo lo que no se mueve', CT: 'Carga temporal: personas, muebles y uso del edificio', CTT: 'Carga temporal de techo: mantenimiento y lluvia', CS: 'Carga sísmica: la que produce el sismo', V: 'Viento', CE: 'Carga por empuje del suelo o del agua', EMP: 'Empuje del suelo sobre el muro' };
const TALLER = {
  _: lee(`Caso: Grupo de cargas que actúan juntas. CP: carga permanente. CT: carga temporal
Caso de carga: Grupo de cargas que actúan juntas
Fx: Fuerza horizontal, + a la derecha
Factor de CP: Por cuánto se multiplica la carga permanente (peso propio y lo que está fijo)
Factor de CT: Por cuánto se multiplica la carga temporal (personas y muebles)
Factor de peso propio: 1 agrega el peso de las barras a este caso; 0 no lo agrega
Área A: Área de la sección
Inercia I: Resistencia de la sección a doblarse
A cortante: Área que resiste el cortante; en un rectángulo, 5/6 del área
Peralte: Altura de la sección o de la armadura
Peralte h: Altura de la sección
Flecha: Altura del punto más alto sobre los apoyos
Análisis: P-Delta toma en cuenta que la carga vertical empuja más cuando la estructura ya se movió
E: Módulo de elasticidad: qué tan rígido es el material
Poisson ν: Cuánto se ensancha el material al comprimirlo. Concreto 0.2, acero 0.3
Peso γ: Peso por volumen; da el peso propio
f'c: Resistencia del concreto a compresión a los 28 días
o f'c: Resistencia del concreto; si la escribe, se calcula E con ella`),
  porticos: lee(`Paneles de abajo: En cuántos tramos se divide la cuerda inferior. Con 7, las cargas van en los cuatro nodos del centro; con 6 u 8, el nodo central queda sin carga
Largo de cada panel (mm): Entre 90 y 110 mm, y el puente completo entre 650 y 750 mm
Altura del puente (mm): De la cuerda inferior a la superior, entre 140 y 160 mm
Altura del primer nodo superior (mm): Donde empieza a subir la cuerda superior. Más baja da un puente más arqueado
P en una armadura (kgf): Carga total de una armadura; cada nodo cargado recibe P/4. El puente completo lleva 2P
Espesor de la lámina (mm): Grosor de una lámina de cartón, medido con vernier o micrómetro. 0.3 es un valor supuesto
Módulo de elasticidad E (MPa): Rigidez del cartón: esfuerzo entre deformación en un ensayo de tensión. 1 GPa = 1000 MPa. 3000 es un valor supuesto
Resistencia a tensión (kgf por mm de ancho): Carga que rompe una tira, entre su ancho. 0.533 es la tendencia de los ensayos del curso. No cambia sola con el espesor
Compresión del tubo 10×10 (kgf): Carga de falla de los tubos de 50, 100, 160 y 200 mm de largo, en ese orden y separadas con espacios
Compresión del tubo 6×10 (kgf): Carga de falla de los tubos de 50, 100, 160 y 200 mm de largo, en ese orden y separadas con espacios
Ancho de cada tira (mm): Ancho del cartón visto de frente
Número de tiras: Cuántas tiras iguales forman la barra. Lo usual son 2, una a cada lado de la unión
Ancho del tubo (mm): Lado del tubo que sale del plano de la armadura
Alto del tubo (mm): Lado del tubo que se ve en el dibujo
Resistencia a compresión (kgf): Carga con la que falló ese tubo en un ensayo del mismo largo que la barra
Barras a compresión: Tubo que se pone en las barras que se acortan. Las demás reciben tiras
Luces: Largo de cada tramo, separados con espacios. 3x5 4 quiere decir tres de 5 y uno de 4
Alturas: Altura de cada piso, de abajo hacia arriba. 4 2x3 quiere decir uno de 4 y dos de 3
Volado izquierdo: Tramo que sobresale antes del primer apoyo. 0 si no tiene
Volado derecho: Tramo que sobresale después del último apoyo. 0 si no tiene
Luz total: Distancia entre los dos apoyos
Cordón superior: Plano, o inclinado como un techo a dos aguas
Altura en los extremos: Solo para dos aguas. 0 si la cercha termina en punta
Cordón cargado: Línea de barras que recibe la carga
Número de barras: El arco se arma con barras rectas; con más barras se parece más a la curva
P-Delta: Toma en cuenta que la carga vertical empuja más cuando la estructura ya se movió
Ver carga crítica: Carga con la que la estructura se pandea
Efecto: Esfuerzo o reacción que se envuelve
Luz: Distancia entre apoyos o columnas
Vanos: Espacios entre columnas o apoyos. Si pide anchos, sepárelos con espacios: 3x5 4 quiere decir tres de 5 y uno de 4
Paneles: Número de cuadros de la armadura
Vanos (3x5 4): Ancho de cada vano. 3x5 4 quiere decir tres de 5 y uno de 4
Alturas (4 2x3): Altura de cada piso. 4 2x3 quiere decir uno de 4 y dos de 3
Carril: Carga repartida que acompaña al camión
Viento: Carga horizontal repartida en la columna
dx: Distancia horizontal entre copias
dy: Distancia vertical entre copias
Norma: De ahí salen los factores de cada combinación
w: Carga repartida sobre las vigas, hacia abajo
F lat.: Fuerza horizontal en cada piso
P/nodo: Carga vertical en cada nodo
Demás: Altura de los pisos de arriba
Panel: Largo de cada cuadro de la armadura
L ext.: Largo de los tramos de los extremos
L int.: Largo de los tramos del centro
Def. por cortante: Suma la deformación por cortante; importa en vigas cortas y altas
M en columnas: De qué lado se toma positivo el momento de las columnas
Matriz geométrica: Cómo entra la carga axial en la rigidez
f1 (CT con CS/V): Factor de la carga temporal cuando actúa con sismo (CS) o viento (V)
f1: Factor de la carga temporal cuando actúa con sismo (CS) o viento (V)
Presencia múltiple: Factor según cuántos carriles se cargan a la vez
Distribución: Parte de la carga del carril que toma esta viga
Impacto en ejes: Aumento por el golpe de las ruedas; se escribe en porcentaje
Sección x / L: Punto que se estudia: 0 es el inicio y 1 el final de la barra
Ejes P1 P2..: Peso de cada eje del camión, de adelante hacia atrás
Distancias: Separación entre ejes, en el mismo orden
Rejilla cada: Separación de la cuadrícula
Tipo de barra: Pórtico resiste flexión; biela trabaja solo a tensión o compresión
Inextensible (EA ∞): La barra no cambia de largo
Alargamiento ΔL: Cuánto más larga quedó la barra
Curvatura: Cuánto más doblada quedó la barra
Por longitud: De la barra, o proyectada en planta como la nieve o el viento
q0: Valor máximo de la función
n: Exponente de la función
c0|c1|c2|c3: Coeficiente del polinomio q = c0 + c1·x + c2·x² + c3·x³
k en su eje 1: Rigidez del resorte en su primera dirección
k en su eje 2: Rigidez del resorte en la dirección perpendicular
k de giro: Rigidez contra el giro
Δx: Cuánto se movió el apoyo en horizontal
Δy (+ arriba): Cuánto se movió el apoyo en vertical`),
  modal3d: lee(`Planta en el sentido del movimiento, X (cm): De eje a eje de columnas, en la dirección en que se mueve la mesa
Planta en el otro sentido, Y (cm): De eje a eje de columnas; aquí van los arriostres
Altura del primer nivel (cm): De la base al piso 1
Altura del segundo nivel (cm): Del piso 1 al techo
Lado de la columna (mm): Columnas cuadradas; el enunciado permite hasta 6 mm
Refuerzo de las columnas: Dos piezas iguales a la columna, pegadas a ella 7 cm sobre la base y 5 cm junto a cada piso
Ancho de las vigas (mm): Medida horizontal de la viga
Alto de las vigas (mm): Medida vertical de la viga
E de la balsa (GPa): Rigidez de la madera. 3.5 es un valor supuesto; luego se ajusta con la frecuencia medida
Masa del piso 1 (kg): Discos y accesorios; el peso de la madera se suma solo
Masa del piso 2 (kg): Discos y accesorios; el peso de la madera se suma solo
Vanos en X: Número de espacios entre columnas, en X
Vanos en Y: Número de espacios entre columnas, en Y
Vanos: Espacios entre columnas o apoyos. Si pide anchos, sepárelos con espacios: 3x5 4 quiere decir tres de 5 y uno de 4
Luz en X: Distancia entre columnas, en X
Luz en Y: Distancia entre columnas, en Y
Luz: Distancia entre apoyos
P por nodo: Carga vertical en cada nodo
Fx por nodo: Fuerza horizontal en cada nodo
Paneles (par): Número de cuadros de la armadura; debe ser par
Ejes X: Posición de cada eje, separadas con espacios
Ejes Y: Posición de cada eje, separadas con espacios
Cotas de pisos: Altura de cada piso sobre la base
Excentricidad accidental e (fracción): Desvío del centro de masa, como parte del ancho del edificio; 0.05 es 5 %
Parte p de la otra dirección (0 = separadas): Parte del sismo de la otra dirección que actúa a la vez; 0.30 es 30 %
f1 de la CT con sismo: Factor de la carga temporal cuando actúa con el sismo
Factor de escala: Número que multiplica todas las aceleraciones del registro
Tipo de modelo: Qué movimientos se permiten en cada nodo
u inicial: Desplazamiento de la masa al empezar
v inicial: Velocidad de la masa al empezar
Duración del pulso: Tiempo que actúa la fuerza
Sobrecarga CP: Carga permanente sobre las losas (pisos, paredes, cielos), además del peso propio
Carga CT: Carga temporal sobre las losas: personas y muebles
Muros en X: Ejes donde se ponen muros de concreto paralelos a X
w en vigas: Carga repartida sobre las vigas, hacia abajo
w en correas: Carga repartida sobre las correas del techo
K·γ del suelo: Coeficiente de empuje por peso unitario del suelo: lo que crece la presión por metro
Módulos: Número de marcos de la nave
Tramos: Número de tramos en la altura de la torre
Pisos rígidos: Cada piso se mueve como un solo cuerpo en su plano
Tipo: Marco resiste flexión; armadura trabaja solo a tensión o compresión
Rótula en i: El inicio de la barra gira libre, sin momento
Rótula en j: El final de la barra gira libre, sin momento
Brazo rígido en i: Parte del inicio que queda dentro de la columna o viga y no se deforma
Brazo rígido en j: Parte del final que queda dentro de la columna o viga y no se deforma
Masa vertical: Incluye también la vibración hacia arriba y abajo
Fz (+ arriba): Fuerza vertical
Mx: Momento alrededor del eje X
My: Momento alrededor del eje Y
Mz: Momento alrededor del eje Z
Fx: Fuerza en la dirección X
Fy: Fuerza en la dirección Y
ux: Desplazamiento en X
uy: Desplazamiento en Y
uz: Desplazamiento en Z, vertical
rx: Giro alrededor de X
ry: Giro alrededor de Y
rz: Giro alrededor de Z
kx: Rigidez del resorte en X
ky: Rigidez del resorte en Y
kz: Rigidez del resorte en Z
krx: Rigidez contra el giro alrededor de X
kry: Rigidez contra el giro alrededor de Y
krz: Rigidez contra el giro alrededor de Z
I3 (principal): Inercia para doblarse en vertical, alrededor del eje 3
I2: Inercia para doblarse de lado, alrededor del eje 2
J: Constante de torsión: resistencia a torcerse
A: Área de la sección
Matriz geométrica: Cómo entra la carga axial en la rigidez
Zona sísmica: Según el lugar: el código da la zona de cada cantón
Sitio: Tipo de suelo: S1 roca o suelo rígido, S2 suelo firme, S3 suelo blando, S4 suelo muy blando
Sistema: Marco: vigas y columnas. Dual: marcos con muros. Muro: muros. Voladizo: columnas o muros empotrados solo abajo
Ductilidad global μ: Cuánto puede deformarse la estructura sin perder resistencia
Categoría: Uso del edificio; I es el factor de importancia
Combinación: CQC toma en cuenta modos con periodos parecidos; SRSS suma sus cuadrados
Amortiguamiento ξ: Parte del amortiguamiento crítico; 0.05 en edificios
Número de modos: Formas de vibrar que se calculan
V mínimo / W: Cortante en la base mínimo, entre el peso del edificio
Factor de deriva: Lleva la deriva elástica a la inelástica
Límite de deriva: Mayor desplazamiento entre pisos permitido, entre la altura del piso
Sa/g en T = 0: Aceleración del suelo, como parte de la gravedad
Sa/g de la plataforma: Aceleración en la parte plana del espectro
Ts: Periodo donde termina la plataforma
TL: Periodo donde empieza la rama larga, 1/T²
Dividir entre R: Factor de reducción por ductilidad y sobrerresistencia
C = V/W: Coeficiente sísmico: cortante en la base entre el peso del edificio
T para el espectro: Periodo del edificio; con 0 se calcula por Rayleigh
Excentricidad accidental: Desvío del centro de masa, como parte del ancho del edificio
Exponente de la altura: 1 reparte las fuerzas en triángulo; 2 da más arriba
PGA: Aceleración máxima del suelo
Δt: Tiempo entre un punto y el siguiente
P0: Fuerza máxima
wf: Frecuencia de la fuerza
Masa m: Masa que vibra
Rigidez k: Fuerza para mover la masa una unidad
Deformación por cortante: Timoshenko la incluye; Euler no
Espesor: Grueso de la losa o del muro`),
  redes: lee(`Agua a: Temperatura; cambia la viscosidad del agua
Longitud y carga: La carga es la energía del agua, en metros de altura
Se exige en: Nodos o tubos que deben cumplir la restricción
Pérdida por fricción: Fórmula para la energía que se pierde por el roce en el tubo
Altitud: Altura sobre el nivel del mar; cambia la presión atmosférica
V inicial del gradiente: Velocidad con que empieza a iterar el método del gradiente
Carga: Carga H: cota más presión, en metros de agua
Cota z: Altura del nodo
Rugosidad ε: Tamaño de las asperezas de la pared del tubo
Consumo: Agua que sale de la red en ese nodo
Potencia al eje: Potencia que da o recibe la máquina
Eficiencia: Potencia útil entre la que entra
Diámetro: Diámetro interior`),
};
const COLS = {
  porticos: lee(`Nodo: número del nodo
Barra: número de la barra
Sección: tipo de tubo o tiras de esa barra
Resiste: carga axial con la que falla la barra, según los ensayos
Falla por: tensión (el cartón se rompe), compresión (el tubo se aplasta o se dobla, según los ensayos) o pandeo (se dobla antes de aplastarse)
P de falla: carga de una armadura con la que fallaría esa barra. La menor es la carga de colapso
Uso: parte de su resistencia que la barra ocupa cuando el puente colapsa
i: nodo donde empieza la barra
j: nodo donde termina la barra
L: longitud
cos: coseno del ángulo de la barra
sen: seno del ángulo de la barra
EA: rigidez axial: módulo de elasticidad por área
EI: rigidez a flexión: módulo de elasticidad por inercia
GDL: grado de libertad: cada movimiento posible de un nodo (x, y o giro θ)
D: desplazamientos de los nodos
Rx: reacción horizontal
Ry: reacción vertical
R: vector de cargas en los nodos
R1: fuerza en el grado de libertad 1
N: fuerza axial; + es tensión
V: fuerza cortante
M: momento flector
ux: desplazamiento horizontal
uy: desplazamiento vertical
giro|θ: giro del nodo
máx: valor mayor
mín: valor menor
x: posición; en una barra, desde su inicio
y: coordenada vertical del nodo
F1|F2: fuerza del resorte en cada uno de sus ejes
Vector de código: grados de libertad del inicio y del final de la barra
k': matriz de rigidez de la barra en sus propios ejes
u'i|v'i: movimiento del inicio, a lo largo y perpendicular a la barra
u'j|v'j: movimiento del final, a lo largo y perpendicular a la barra
N'i|V'i|M'i: fuerza axial, cortante y momento al inicio de la barra
N'j|V'j|M'j: fuerza axial, cortante y momento al final de la barra`),
  modal3d: lee(`Sa / g: aceleración del espectro, como parte de la gravedad
Nodo: número del nodo
Barra: número de la barra
ux: desplazamiento en X
uy: desplazamiento en Y
uz: desplazamiento vertical
rx|ry|rz: giro alrededor de cada eje
Rx|Ry: reacción horizontal en X y en Y
Rz: reacción vertical
Mx|My|Mz: momento alrededor de cada eje
N: fuerza axial; + es tensión
V2: cortante en el eje 2; en vigas, el vertical
V3: cortante en el eje 3; en vigas, el horizontal
T: torsión; en los modos, periodo en segundos
M2: momento alrededor del eje 2; en vigas, el lateral
M3: momento alrededor del eje 3; en vigas, el principal
Piso: nivel del edificio, desde abajo
h: altura del piso
u: desplazamiento del piso
Δe/h: deriva elástica: desplazamiento entre pisos, entre la altura del piso
Δi/h: deriva inelástica: la elástica aumentada por la ductilidad; es la que se compara con el límite
Vx: cortante sísmico en X
Vy: cortante sísmico en Y
V: cortante sísmico del piso
Modo: forma de vibrar, de la más lenta a la más rápida
w²: frecuencia angular al cuadrado
w: frecuencia angular, en rad/s
f: frecuencia: vibraciones por segundo
%X|%Y: parte de la masa que vibra en esa dirección con el modo
ΣX|ΣY: masa acumulada; las normas piden llegar al 90 %
M: masa del piso
z: altura del piso
xc|yc: centro de masa del piso
xm|ym: centro de masa del piso
xr|yr: centro de rigidez del piso
ex|ey: excentricidad: distancia entre el centro de masa y el de rigidez
Icm: inercia de la masa del piso al girar
GDL|gdl: grado de libertad: cada movimiento posible de un nodo o piso
Ec.: número de la ecuación
F: fuerza en el grado de libertad
f eq.: carga equivalente en los extremos de la barra
u local: movimiento en los ejes de la barra
R: matriz de giro de la barra
Kff: matriz de rigidez de los movimientos libres
KL: rigidez lateral del pórtico, por piso
Γx|Γy: factor de participación del modo en cada dirección
Sa/g: aceleración del espectro, como parte de la gravedad
qx|qy: amplitud del modo en cada dirección
ρ: correlación entre dos modos; 1 es máxima
φ1|φ2|φ3|φ4|φ5|φ6: forma del modo: cuánto se mueve cada grado de libertad
T pórticos: periodo con los pórticos planos
T 3D: periodo con el modelo completo
dif. %: diferencia entre los dos
x: posición en la barra; 0 es el inicio`),
  redes: lee(`Q supuesto: caudal con que empieza el cálculo; cumple la continuidad
Q corregido: caudal después de sumar la corrección
Q al nodo: caudal que llega al nodo por ese tubo
dh/dQ: cuánto cambia la pérdida al cambiar el caudal
dQ/dh: cuánto cambia el caudal al cambiar la pérdida
Entra al sistema: caudal que entra desde afuera
Sale: caudal que sale
Nivel: carga conocida del tanque
F: lado derecho de las ecuaciones
A | F: matriz del sistema y su lado derecho
C: suma de dQ/dh de los tubos que llegan al nodo
Incógnita: dato que se busca
Nodo: punto donde se unen los tubos
Tipo: tanque, unión o descarga
Tubo: número del tubo
Tramo: tubo, bomba o válvula
De-a: nodos que une
Elemento: bomba, turbina o válvula
z: cota: altura del nodo o del tubo
H: carga: cota más presión, en metros de agua
H - z: altura de presión, en metros de agua
p/γ: altura de presión, en metros de agua
p: presión
p abs: presión absoluta: la atmosférica más la del agua
Consumo: agua que sale de la red en el nodo
L: longitud
D: diámetro interior; en el gradiente, la derivada dh/dQ
ε: rugosidad de la pared
ΣK: suma de coeficientes de pérdida local
Q: caudal; negativo si va del segundo nodo al primero
Q que llega: caudal que entra al nodo
V: velocidad
h: pérdida de carga del tramo
hf: pérdida por fricción
hL: pérdidas locales
f: factor de fricción de Darcy
Re: número de Reynolds: mayor que 4000 es turbulento
ε/D: rugosidad relativa
S: pérdida por cada 1000 m de tubo
Régimen: laminar o turbulento, según el Reynolds
Hi: carga al inicio
Hj: carga al final
Hi - Hj: carga que se pierde; negativa si la máquina da energía
P agua: potencia que recibe o da el agua
P eje: potencia en el eje de la máquina
η %: eficiencia de la máquina
q: consumo en el nodo
h/Q: pérdida entre caudal
1/D: inverso de la derivada
ΔQ: corrección del caudal
Q nuevo: caudal corregido
H anterior: carga de la iteración anterior
H nueva: carga corregida
ΣQ: caudal que entra menos el que sale
Error: lo que falta para cumplir la continuidad
It.: número de la iteración
Criterio: cambio de los caudales entre el total; se detiene al ser menor que 0.001
x: distancia desde el inicio
L.E.: línea de energía: cota, presión y velocidad
L.P.: línea piezométrica: cota más presión
A12: cómo se conectan los tramos con los nodos sin nivel fijo
A10: cómo se conectan los tramos con los niveles conocidos
H0: niveles conocidos`),
};
// glosario que se abre desde el menú de las apps de dibujo
const GLOSA = {
  comun: [['Cargas', ...Object.entries(CASOS_LARGO).map(([k, t]) => [k, t]), ['Caso de carga', 'Grupo de cargas que actúan juntas. Sus resultados se ven por separado'], ['Combinación', 'Suma de casos, cada uno por su factor. 1.2CP+1.6CT es 1.2 veces la permanente más 1.6 veces la temporal'], ['w', 'Carga repartida, por metro de barra'], ['P', 'Carga puntual, en un solo punto']]],
  porticos: [['Resultados', ['N', 'Fuerza axial: estira (+) o comprime (−) la barra'], ['V', 'Fuerza cortante: perpendicular a la barra'], ['M', 'Momento flector: dobla la barra'], ['Reacciones', 'Fuerzas con que los apoyos sostienen la estructura'], ['Envolvente', 'Mayor y menor valor en cada punto, entre todas las combinaciones'], ['Línea de influencia', 'Cuánto vale una reacción o un esfuerzo según dónde esté una carga de 1'], ['P-Delta', 'Efecto de la carga vertical cuando la estructura ya se movió de lado'], ['Carga crítica', 'Carga con la que la estructura se pandea']],
    ['Puente de cartón', ['Carga de colapso', 'Carga con la que falla la primera barra. El puente lleva dos armaduras y resiste el doble'], ['Tubo', 'Cartón doblado en forma de caja; sirve a compresión. 10×10 son sus lados en mm'], ['Tira', 'Franja de cartón plana; solo sirve a tensión, porque a compresión se dobla'], ['Se afloja', 'Tira que quedaría a compresión: deja de trabajar y las demás barras toman su parte'], ['Carga de Euler', 'Compresión con la que una barra recta y larga se dobla de lado: π²EI/L²'], ['Descenso máximo', 'Lo que baja el nodo que más baja, justo al fallar']],
    ['Modelo', ['Biela', 'Barra que solo trabaja a tensión o compresión'], ['Rótula', 'Unión que gira libre: no transmite momento'], ['Brazo rígido', 'Parte de la barra que queda dentro de la unión y no se deforma'], ['Asentamiento', 'Movimiento del apoyo'], ['E', 'Módulo de elasticidad del material'], ['A', 'Área de la sección'], ['I', 'Inercia: resistencia a doblarse'], ['GDL', 'Grado de libertad: cada movimiento posible de un nodo'], ['HL-93', 'Carga de camión y carril de la norma AASHTO LRFD para puentes'], ['f1', 'Factor de la carga temporal cuando actúa con sismo o viento']]],
  modal3d: [['Esfuerzos en barras', ['Eje 1', 'A lo largo de la barra'], ['Eje 2', 'Hacia arriba en vigas y hacia X en columnas'], ['Eje 3', 'Perpendicular a los otros dos'], ['N', 'Fuerza axial: estira (+) o comprime (−)'], ['V2', 'Cortante en el eje 2; en vigas, el vertical'], ['V3', 'Cortante en el eje 3; en vigas, el lateral'], ['T', 'Torsión: tuerce la barra'], ['M3', 'Momento alrededor del eje 3; en vigas, el principal'], ['M2', 'Momento alrededor del eje 2; en vigas, el lateral']], ['Ensayo en mesa vibratoria', ['f₁, f₂', 'Primera y segunda frecuencia natural: ciclos por segundo (Hz) a los que el edificio vibra solo'], ['E', 'Módulo de elasticidad: rigidez de la madera'], ['ξ', 'Amortiguamiento, como parte del crítico; hace que la vibración se apague'], ['k₁, k₂', 'Rigidez lateral del primer y del segundo nivel: fuerza para moverlo un metro'], ['ω', 'Frecuencia angular: 2π·f'], ['Γφ', 'Cuánto aporta un modo al movimiento de un piso cuando se mueve la base'], ['TR', 'Transmisibilidad: amplitud del techo entre amplitud de la mesa'], ['g', 'Aceleración de la gravedad: 9.81 m/s²']],
    ['Esfuerzos en losas y muros', ['|u|', 'Desplazamiento total'], ['F11, F22', 'Fuerza en el plano de la lámina, por metro, en sus ejes 1 y 2'], ['F12', 'Cortante en el plano, por metro'], ['M11, M22', 'Momento por metro que produce esfuerzos en los ejes 1 y 2'], ['M12', 'Momento de torsión por metro'], ['V13, V23', 'Cortante perpendicular a la lámina, por metro']],
    ['Vibración y sismo', ['Modo', 'Una de las formas en que vibra la estructura'], ['Periodo T', 'Segundos que tarda una vibración completa'], ['Masa efectiva', 'Parte de la masa que se mueve con ese modo'], ['Espectro', 'Aceleración máxima según el periodo'], ['Sa', 'Aceleración del espectro'], ['Deriva', 'Desplazamiento entre un piso y el de abajo, dividido entre la altura'], ['Cortante basal', 'Fuerza horizontal total del sismo en la base'], ['CQC y SRSS', 'Formas de combinar los modos; CQC toma en cuenta periodos parecidos'], ['μ', 'Ductilidad global asignada'], ['ξ', 'Amortiguamiento, como parte del crítico'], ['Centro de rigidez', 'Punto donde una fuerza no hace girar el piso'], ['P-Delta', 'Efecto de la carga vertical cuando la estructura ya se movió de lado'], ['GDL', 'Grado de libertad: cada movimiento posible']],
    ['Menús y pantalla', ['SAP2000', 'Programa de análisis de estructuras; los menús de pantalla grande siguen su orden'], ['Modelo bloqueado', 'Tiene resultados: para cambiarlo hay que desbloquearlo, y los resultados se borran'], ['XY, XZ, YZ', 'Vistas planas: XY es la planta; XZ y YZ son elevaciones'], ['Replicar', 'Copiar lo elegido a otra posición'], ['1 GDL', 'Un grado de libertad: una sola masa que se mueve en una dirección'], ['PDF', 'Archivo de documento para imprimir o compartir'], ['F3 a F8', 'Teclas de la fila de arriba del teclado'], ['Ctrl', 'Tecla Control: se mantiene presionada junto con la otra'], ['Supr', 'Tecla Suprimir: borra'], ['Esc', 'Tecla Escape: cancela o cierra']]],
  redes: [['Red', ['z', 'Cota: altura del nodo'], ['H', 'Carga: cota más presión, en metros de agua'], ['p', 'Presión del agua'], ['p/γ', 'Altura de presión, en metros de agua'], ['Q', 'Caudal: volumen por segundo'], ['V', 'Velocidad media'], ['L', 'Longitud del tubo'], ['D', 'Diámetro interior'], ['ε', 'Rugosidad: tamaño de las asperezas de la pared'], ['K', 'Coeficiente de pérdida de un accesorio'], ['Consumo', 'Agua que sale de la red en un nodo']],
    ['Pérdidas', ['h', 'Pérdida de carga del tramo'], ['hf', 'Pérdida por fricción'], ['hL', 'Pérdida en accesorios'], ['f', 'Factor de fricción de Darcy'], ['Re', 'Número de Reynolds: menor que 2000 es laminar; mayor que 4000, turbulento'], ['C', 'Coeficiente de Hazen-Williams: más alto si el tubo es más liso'], ['Línea de energía', 'Cota, presión y velocidad sumadas'], ['Línea piezométrica', 'Cota más presión; si queda bajo el tubo, hay succión'], ['Cavitación', 'El agua hierve porque la presión baja demasiado']],
    ['Métodos', ['Gradiente', 'Resuelve caudales y cargas a la vez con matrices (Todini y Pilati)'], ['Hardy Cross', 'Corrige los caudales malla por malla'], ['Cornish', 'Corrige las cargas nodo por nodo'], ['Incógnita', 'Dato que la app debe hallar'], ['Condición', 'Lo que se debe cumplir; hace falta una por cada incógnita']]],
  estructural: [['Resultados', ['Axial, N', 'Fuerza a lo largo de la barra: + la estira, − la comprime'], ['Cortante, V', 'Fuerza perpendicular a la barra'], ['Momento, M', 'Lo que dobla la barra'], ['Deformada, Δ', 'Cuánto se mueve la estructura'], ['Reacciones', 'Fuerzas con que los apoyos sostienen la estructura']],
    ['Estabilidad', ['Isostática', 'Se resuelve solo con equilibrio'], ['Hiperestática', 'Tiene apoyos o barras de más; el grado dice cuántas fuerzas sobran'], ['Inestable', 'Se mueve sin deformarse: le faltan apoyos o barras']],
    ['Material y sección', ['E', 'Módulo de elasticidad: qué tan rígido es el material'], ['A', 'Área de la sección'], ['I', 'Inercia: resistencia de la sección a doblarse'], ['EA', 'Rigidez axial: E por A'], ['EI', 'Rigidez a flexión: E por I']],
    ['Paso a paso', ['GDL', 'Grado de libertad: cada movimiento posible de un nodo'], ['k y K', 'Matriz de rigidez de una barra y de toda la estructura'], ['T', 'Matriz que pasa de los ejes de la barra a los de la estructura'], ['D', 'Desplazamientos de los nodos'], ['R', 'Cargas en los nodos'], ['Redundante', 'Fuerza de más que se quita y luego se halla en el método de las fuerzas'], ['δ o f', 'Flexibilidad: cuánto se mueve un punto con una fuerza de 1'], ['MEP', 'Momento de empotramiento perfecto: el de una barra con los dos extremos fijos'], ['FD', 'Factor de distribución: parte del momento que toma cada barra en el método de Cross'], ['θ y ψ', 'Giro del nodo y giro de la cuerda de la barra'], ['Rótula', 'Unión que gira libre: no transmite momento']]],
};

// ---------------------------------------------------------------- consultas
const SUB = '₀₁₂₃₄₅₆₇₈₉';
export const llave = (s) => String(s).replace(/<[^>]+>/g, '').replace(/[′’]/g, "'").replace(/[₀-₉]/g, (c) => SUB.indexOf(c)).replace(/nudo/g, 'nodo').replace(/Nudo/g, 'Nodo').trim();
const sinUni = (s) => s.replace(/\s*(\([^()]*\)|\[[^\]]*\])$/, '').replace(/,?\s+(mm|cm|m|kN|kPa|kN·m|m²|m³|L\/s|m³\/s|m\/s|in|ft)$/, '');
const en = (m, k) => m && (m.get(k) ?? m.get(sinUni(k)));
/** Significado de un símbolo en un módulo de una app por temas. */
export function significa(app, mod, s) { const a = SIMB[app], k = llave(s); const n = k.replace(/\d+$/, '#'); return a && (en(a[mod], k) ?? (app === 'estructural' ? en(a[mod], n) : undefined) ?? en(a._, k) ?? (app === 'estructural' ? en(a._, n) : undefined)); }
/** Ayuda de un campo por su nombre visible. */
export function ayudaDe(app, etq) {
  const k = etq.replace(/<[^>]+>/g, '').trim(), m = CAMPOS[app];
  return m?.get(k) ?? m?.get(sinUni(k)) ?? (PATRON[app] || []).find(([p]) => p.test(k))?.[1];
}
export const opcionDe = (app, s) => OPCIONES[app]?.get(s);
/** Ayuda de un campo de los formularios de las apps de dibujo. */
export function ayudaTaller(app, etq) {
  const k = llave(etq), c = /^Factor de (CTT|CP|CT|CS|CE|EMP|V)$/.exec(k);
  return en(TALLER[app], k) ?? en(TALLER._, k) ?? (c && `Por cuánto se multiplica la ${CASOS[c[1]].replace(/^(?!carga)/, 'carga de ')}`);
}
export const columna = (app, s) => {
  const k = llave(s), t = en(COLS[app], k);
  if (t || app !== 'redes') return t;
  return /^ΔQ lazo/.test(k) ? 'corrección de caudal de ese lazo' : /^ΣQ \d/.test(k) ? 'caudal que entra menos el que sale en ese nodo' : /^H ?(\d+|[A-Z])( |$)/.test(k) ? 'carga en ese nodo: cota más presión' : undefined;
};
/** «CP» pasa a «CP, carga permanente»; una combinación o un caso propio queda igual. */
export function caso(t) {
  if (t === 'CT de techo') return 'CTT, carga temporal de techo';
  if (t === 'CE (empuje)') return 'CE, carga por empuje';
  const m = /^(Caso )?(CP|CT|CTT|CS|CE|EMP|V)(?=$|\s{2,})(.*)$/.exec(t); return m ? `${m[1] || ''}${m[2]}, ${CASOS[m[2]]}${m[3].replace(/^\s+/, ' · ')}` : t; }
/** Explica las siglas que aparecen en un caso o en una combinación. */
export function siglas(t) { const L = [...new Set(String(t).match(/CTT|CP|CT|CS|CE|EMP|(?<![A-Za-z])V(?![A-Za-z])/g) || [])]; return L.length ? L.map((k) => `${k}: ${CASOS[k]}`).join('. ') + '.' : ''; }
// la app Estructural de la web (id 'porticos') lleva también las siglas de sus métodos paso a paso
export const glosario = (app) => [...(['porticos', 'modal3d'].includes(app) ? GLOSA.comun : []), ...(GLOSA[app] || []), ...(app === 'porticos' ? GLOSA.estructural.filter(([t]) => ['Estabilidad', 'Paso a paso'].includes(t)) : [])];

// símbolos sueltos dentro de una fórmula
const PIEZA = /[A-Za-zÁ-úΑ-Ωα-ωȳ][A-Za-zÁ-ú0-9_'*Α-Ωα-ω]*/g;
/** Lista [símbolo, significado] de lo que aparece en fórmulas y tablas. busca(s) da el significado o nada. */
export function simbolos(B, busca) {
  const M = new Map(), pon = (s) => { const k = sinUni(llave(s)); if (!k || M.has(k)) return; const t = busca(k); if (t) M.set(k, t); };
  for (const b of B) {
    if (b.t === 'tab') b.cab.forEach((c) => c && pon(c));
    else if (b.t === 'mat') pon(String(b.s || '').replace(/ (local|global).*/, ''));
    else if (b.t === 'ec' || b.t === 'form') {
      const s = llave(`${b.nom || ''} ${b.f || ''} ${b.t === 'form' || b.nom === undefined ? b.s : ''}`).replace(/ [aeoy] (?=[\da-záéíóú]{2}|\d)/g, ' ');
      if (b.nom) pon(b.nom);
      for (const p of s.match(PIEZA) || []) pon(p);
    }
  }
  return [...M];
}

/** Desplegable con pares [símbolo, significado]. */
const juntar = (P) => {                          // u1, u2 y u3 con el mismo significado van en un solo renglón
  const M = new Map();
  for (const [k, t] of P) if (M.has(t)) M.get(t).push(k); else M.set(t, [k]);
  return [...M].map(([t, K]) => [K.length > 3 ? K.slice(0, 3).join(', ') + '…' : K.join(', '), t]);
};
export const leyenda = (titulo, L, P = juntar(L)) => (P.length ? h('details.que-es', null, h('summary', null, titulo), h('dl', null, P.map(([k, t]) => [h('dt', { html: mate(k) }), h('dd', { html: mate(t) })]).flat())) : null);
/** Cuerpo de la ventana «Qué significa cada sigla». */
export const verGlosario = (app) => h('div.que-es', null, glosario(app).map(([t, ...L]) => [h('h3', null, t), h('dl', null, L.map(([k, x]) => [h('dt', { html: mate(k) }), h('dd', null, x)]).flat())]).flat());
