// app.js - Textos, ilustraciones y agrupación de datos de la App Canales.
import { iniciar } from '../comun/modulos.js';
import { marco, tierra, agua, linea, punto, texto, flecha, ejes, lleno } from '../comun/ilus.js';

const T = 'M0 30H34L62 80H138L166 30H200V96H0Z', OSC = 'var(--acento-osc)', AC = 'var(--acento)', ROJ = '#c2410c';
const suelo = (y, y2 = y) => tierra(`M0 ${y}L200 ${y2}V96H0Z`) + linea(`M0 ${y}L200 ${y2}`);
const DIB = {
  su1: agua('M45 50H155L138 80H62Z') + tierra(T) + linea('M34 30L62 80H138L166 30') + linea('M45 50H155', OSC, 2) + flecha(100, 66, 100, 53, OSC, 2) + flecha(100, 64, 100, 78, OSC, 2) + texto(112, 70, 'y', OSC) + texto(100, 44, 'A, P, R', OSC, 12),
  su2: agua('M0 28L200 46V76L0 58Z') + suelo(58, 76) + linea('M0 28L200 46', OSC, 2) + flecha(50, 49, 92, 53) + flecha(108, 54, 150, 58),
  su3: agua('M45 50H155L138 80H62Z') + tierra(T) + linea('M34 30L62 80', '#6b7a4b', 6) + linea('M62 80H138', '#8a8f96', 6) + linea('M138 80L166 30', '#a5602a', 6) + linea('M45 50H155', OSC, 2),
  en1: ejes() + linea('M160 18C100 44 74 52 74 62S120 78 168 80', AC, 3) + punto(74, 60, 5, ROJ) + texto(60, 58, 'yc', ROJ) + texto(172, 94, 'E', '#4d5b68', 12) + texto(30, 20, 'y', '#4d5b68', 12),
  en2: ejes() + linea('M160 18C100 44 74 52 74 62S120 78 168 80', AC, 3) + linea('M116 12V82', ROJ, 1.5, '4 4') + punto(116, 36.5, 5, ROJ) + punto(116, 76, 5, ROJ),
  en3: ejes() + linea('M166 16C104 34 70 42 70 54S120 76 170 79', AC, 3) + linea('M122 12V82', ROJ, 1.5, '4 4') + punto(122, 29, 5, ROJ) + punto(122, 74, 5, ROJ) + texto(172, 94, 'M', '#4d5b68', 12),
  en4: agua('M0 68H70C80 68 82 40 100 38C112 34 122 36 200 36V80H0Z') + suelo(80) + linea('M0 68H70C80 68 82 40 100 38C112 34 122 36 200 36', OSC, 2.5) + linea('M92 58a9 9 0 1 1 12 6M104 64l1-7M104 64l-7-1', '#fff', 2.5) + flecha(14, 74, 50, 74) + flecha(140, 58, 166, 58),
  en5: agua('M0 26H84C104 26 104 32 122 32H200V62H110L98 78H0Z') + tierra('M0 78H98L110 62H200V96H0Z') + linea('M0 78H98L110 62H200') + linea('M0 26H84C104 26 104 32 122 32H200', OSC, 2.5) + flecha(110, 88, 110, 66, ROJ, 2) + texto(124, 82, 'Δz', ROJ, 12),
  di1: agua('M42 40H158L129 84H71Z') + tierra('M0 28H34L71 84H129L166 28H200V96H0Z') + linea('M34 28L71 84H129L166 28') + linea('M52 40a48 44 0 0 0 96 0', '#fff', 2.5, '5 5') + linea('M42 40H158', OSC, 2),
  di2: agua('M49 56H151L138 80H62Z') + tierra(T) + linea('M34 30L62 80H138L166 30') + linea('M49 56H151', OSC, 2) + linea('M84 26l12 12 22-26', '#1f7a43', 5),
  fg1: agua('M0 48C60 47 130 40 200 14V82H0Z') + suelo(66, 82) + linea('M0 48C60 47 130 40 200 14', OSC, 2.5) + linea('M0 42L200 58', '#1f7a43', 1.5, '6 5') + linea('M0 54L200 70', ROJ, 1.5, '6 5') + texto(170, 48, 'M1', OSC, 14),
  fg2: agua('M0 50C60 49 130 42 200 18V82H0Z') + suelo(66, 82) + linea('M0 50C60 49 130 42 200 18', OSC, 2.5) + [40, 80, 120, 160].map((x) => linea(`M${x} ${50 - (x / 200) ** 2 * 32}V${66 + x * 0.08}`, '#fff', 2)).join(''),
  fg3: agua('M0 50C60 49 130 42 200 18V82H0Z') + suelo(66, 82) + linea('M0 50C60 49 130 42 200 18', OSC, 2.5) + [66, 118, 152, 176, 190].map((x) => linea(`M${x} ${50 - (x / 200) ** 2 * 32}V${66 + x * 0.08}`, '#fff', 2)).join(''),
  fg4: ejes(34, 82, 140) + agua('M60 82V58C90 54 120 44 150 20V82Z') + linea('M44 60C90 56 124 44 160 12', AC, 3) + linea('M60 82V58M150 82V20', OSC, 1.5, '4 4'),
  fg5: agua('M0 56C60 55 100 40 150 26V80H0Z') + suelo(72, 84) + linea('M0 56C60 55 100 40 150 26', OSC, 2.5) + lleno('M150 18H164L178 84H150Z', '#8a96a1') + linea('M150 18H164L178 84H150Z', '#17212b', 2),
  fg6: agua('M0 60C70 59 120 48 200 24V84H0Z') + suelo(78, 86) + linea('M0 60C70 59 120 48 200 24', OSC, 2.5) + flecha(24, 68, 70, 69) + flecha(96, 66, 142, 66) + texto(40, 30, 'Chézy', OSC, 13),
  ob1: agua('M0 22H86V80H0Z') + agua('M86 64C100 68 110 70 130 70H200V80H86Z') + suelo(80) + lleno('M84 4H92V62H84Z', '#4d5b68') + linea('M0 22H84', OSC, 2.5) + linea('M92 66C104 69 112 70 130 70H200', OSC, 2.5) + flecha(106, 75, 146, 75) + flecha(102, 40, 102, 62, ROJ, 2) + texto(114, 52, 'a', ROJ),
  ob2: agua('M0 24H30V80H0Z') + agua('M30 70H96C106 70 106 42 120 40H172V80H30Z') + suelo(80) + lleno('M28 8H35V66H28Z', '#4d5b68') + lleno('M172 48H182V80H172Z', '#4d5b68') + linea('M0 24H28M35 70H96C106 70 106 42 120 40H172', OSC, 2.5),
  ob3: agua('M0 18H50C64 18 66 26 76 36L140 82H122L60 34H0Z') + agua('M122 82H200V76H136Z') + tierra('M0 34H60L124 84H200V96H0Z') + linea('M0 34H60L124 84H200') + linea('M0 18H50C64 18 68 28 78 36L136 76H200', OSC, 2.5) + flecha(84, 48, 108, 66, '#fff'),
  ob4: agua('M0 34L44 70H66C82 66 88 36 110 34H200V56H160L150 76H40L0 46Z') + tierra('M0 46L38 76H150L160 56H200V96H0Z') + linea('M0 46L38 76H150L160 56H200') + [66, 92, 118].map((x) => lleno(`M${x} 66h9l5 10h-14z`, '#4d5b68')).join('') + linea('M0 34L44 68C82 68 86 36 110 34H200', OSC, 2.5),
  ob5: agua('M0 24H62C86 26 98 50 100 76H90C86 54 78 38 58 36H0Z') + agua('M62 60H84L92 80H62Z') + agua('M90 72H200V80H90Z') + tierra('M0 36H60V80H200V96H0Z') + linea('M0 36H60V80H200') + linea('M0 24H62C86 26 98 50 101 71H200', OSC, 2.5),
  af1: agua('M20 40H180V84H20Z', '#bfe1f1') + lleno('M14 26H70L100 74L130 26H186V88H14Z', '#8a96a1') + agua('M79 40H121L100 74Z') + linea('M14 26H70L100 74L130 26H186', '#17212b', 2.5) + linea('M79 40H121', OSC, 2.5),
  af2: agua('M0 22H50L92 36H122L152 26H200V72H152L122 62H92L50 76H0Z') + linea('M0 22H50L92 36H122L152 26H200M0 76H50L92 62H122L152 72H200', '#17212b', 4) + flecha(14, 49, 48, 49) + flecha(134, 49, 168, 49) + texto(107, 54, 'W', OSC, 14),
  af3: agua('M8 34H192C170 60 140 80 104 82C62 82 30 62 8 34Z') + tierra('M0 34H8C30 62 62 82 104 82C140 80 170 60 192 34H200V96H0Z') + linea('M8 34C30 62 62 82 104 82C140 80 170 60 192 34') + [50, 86, 122, 156].map((x, i) => linea(`M${x} 16V${[70, 81, 80, 64][i]}`, '#4d5b68', 2) + punto(x, [50, 56, 55, 48][i], 5, ROJ)).join('') + linea('M8 34H192', OSC, 2.5),
  af4: agua('M10 40H64V88H10Z') + agua('M136 66H190V88H136Z') + linea('M10 26V88H64V26M136 50V88H190V50') + linea('M44 80V30Q44 14 60 14H140Q160 14 160 34V80', OSC, 9) + linea('M44 80V30Q44 14 60 14H140Q160 14 160 34V80', '#8ecbe8', 5),
  la1: agua('M20 30H112V70H20Z') + linea('M14 20V74H118V20', '#17212b', 3) + agua('M148 56H178V70H148Z') + linea('M145 52V73H181V52', '#17212b', 2) + linea('M112 20L178 52M118 74L145 73', '#4d5b68', 1.5, '4 4') + texto(66, 56, 'λ', OSC, 22),
};
const HERO = `<svg viewBox="0 0 420 190" aria-hidden="true"><defs><clipPath id="hc"><path d="M0 0H420V190H0Z"/></clipPath></defs><g clip-path="url(#hc)">
<path class="ola2" d="M-120 70Q-90 60-60 70T0 70T60 70T120 70T180 70T240 70T300 70T360 70T420 70T480 70V190H-120Z" fill="#cfe7f2"/>
<path class="ola" d="M-120 84Q-90 73-60 84T0 84T60 84T120 84T180 84T240 84T300 84T360 84T420 84T480 84V190H-120Z" fill="#8ecbe8"/>
<path d="M0 132H150Q176 132 188 150T226 168H420V190H0Z" fill="#d9c7a3"/><path d="M0 132H150Q176 132 188 150T226 168H420" fill="none" stroke="#17212b" stroke-width="3"/>
<path d="M286 30h14v96h-14z" fill="#4d5b68"/><path d="M270 30h46" stroke="#4d5b68" stroke-width="6" stroke-linecap="round"/></g></svg>`;

const SEC = ['s', 'sb', 'z1', 'z2', 'sT', 'sY', 'sD', 'hs', 'eB', 'eH', 'sB', 'hc', 'hp', 'ht', 'bt', 'sP'];
const FLU = ['Q', 'l', 'n', 'C', 'S'], AVA = ['al', 'nc', 'cr'], QUE = ['k', 'cr1', 'f'];
iniciar({
  id: 'canales', nombre: 'Canales', lema: '¿Qué quiere calcular?', busca: 'Buscar: resalto, vertedero, tirante…', prueba: 'compuerta', hero: HERO,
  opcional: (id) => id !== 'FA4',
  ilus: (id) => marco(DIB[id] || ''),
  familias: { 'Aforos y conducción': 'Aforos, vertederos y sifones' },
  modulos: {
    su1: { nom: 'Propiedades de la sección', sub: 'Área, perímetro mojado, espejo de agua, radio y tirante hidráulicos', claves: 'geometria radio hidraulico' },
    su2: { nom: 'Flujo uniforme', sub: 'Tirante normal, caudal, rugosidad, pendiente o fondo por Manning o Chézy', claves: 'yn manning chezy' },
    su3: { sub: 'n equivalente de un canal con varios materiales', claves: 'manning n' },
    en1: { sub: 'Tirante crítico, energía mínima y pendiente crítica', claves: 'yc froude' },
    en2: { sub: 'Tirantes alternos y curva de energía', claves: 'alternos E(y)' },
    en3: { nom: 'Fuerza específica', sub: 'Tirantes conjugados y curva de momentum', claves: 'momentum conjugados' },
    en4: { sub: 'Tirante conjugado, longitud, tipo y energía disipada', claves: 'salto conjugado' },
    en5: { sub: 'Transición con cambio de fondo o de ancho', claves: 'grada transicion' },
    di1: { sub: 'Máxima eficiencia, mínima infiltración, relación b/y o velocidad', claves: 'trapecio optimo' },
    di2: { sub: 'Velocidad, esfuerzo cortante, bordo libre y capacidad' },
    fg1: { nom: 'Clasificar el perfil', sub: 'Tipo de pendiente (M, S, C, H, A) y zona 1, 2 o 3', claves: 'M1 M2 S1 remanso' },
    fg2: { nom: 'Paso estándar', sub: 'Tirante a distancias dadas desde un control', claves: 'perfil remanso' }, fg3: { claves: 'perfil remanso' }, fg4: { sub: 'Perfil por el área bajo la curva dx/dy' },
    fg5: { nom: 'Método de Bakhmeteff-Chow', sub: 'Perfil con los exponentes hidráulicos M y N' }, fg6: { nom: 'Método de Bresse', sub: 'Perfil en un canal rectangular muy ancho' },
    ob1: { sub: 'Caudal, abertura, vena contraída, fuerza y resalto' }, ob2: { sub: 'Dónde se forma el resalto en un tramo de canal' }, ob3: { sub: 'Perfil del agua, velocidad y altura de los muros' }, ob4: { sub: 'Resalto libre, USBR III y IV, SAF (HEC-14)', claves: 'disipacion' }, ob5: { sub: 'Longitudes y tirantes por el método de Rand' },
    af1: { sub: 'Seis tipos: caudal o carga y curva Q(h)', claves: 'triangular rectangular cipoletti creager' }, af2: { sub: '22 tamaños: caudal, carga, sumergencia y selección' }, af3: { textos: { Puntos: 'Puntos medidos' }, nom: 'Aforo por velocidad y área', sub: 'Caudal de un río con molinete, por franjas', claves: 'molinete rio' }, af4: { nom: 'Conducción y sifón', sub: 'Darcy-Weisbach con pérdidas locales y presión en la cima', claves: 'tuberia' },
    la1: { sub: 'Escalas entre modelo y prototipo', claves: 'modelo escala' },
  },
  unidades: { 'SI: m, m³/s': 'Sistema internacional: m, m³/s', 'Laboratorio: cm, L/s': 'Laboratorio: cm, L/s', 'Inglés: ft, ft³/s': 'Sistema inglés: ft, ft³/s' },
  traer: (de) => `Usar los datos de ${de}`, sinTraer: 'Este cálculo no usa esos datos',
  textos: {
    'Sección': 'Forma de la sección', 'Fondo b': ['Ancho del fondo, b', ''], 'Talud izq. z1': ['Talud izquierdo, z₁', 'Horizontal por cada 1 vertical'], 'Talud der. z2': ['Talud derecho, z₂', 'Horizontal por cada 1 vertical'],
    'Espejo T0': 'Ancho de referencia, T₀', 'Altura y0': 'Altura de referencia, y₀', 'Diámetro D': ['Diámetro, D', ''], 'Sedimento hs': ['Altura del sedimento', 'El tirante se mide sobre él'], 'Ancho mayor B': 'Ancho mayor, B', 'Puntos': 'Puntos del terreno', 'n compuesto': ['Método para el n compuesto', 'Para un tramo con varias rugosidades'],
    'Criterio de yc': 'Criterio del tirante crítico', 'Caudal Q': 'Caudal, Q', 'Ley': 'Ecuación de resistencia', 'Resistencia': 'Ecuación de resistencia', 'n de Manning': ['n de Manning', ''], 'C de Chézy': 'C de Chézy', 'Pendiente S0': ['Pendiente del fondo, S₀', 'En m/m: 0.001 baja 1 m en 1000 m'],
    'α Coriolis': ['Coeficiente de Coriolis, α', 'Use 1 si no se lo dan'], 'Calcular': '¿Qué quiere calcular?', 'Tirante y': 'Tirante, y', 'Tirante y1': 'Tirante, y₁', 'Tirante y3': 'Tirante aguas abajo, y₃', 'Tirante y0': 'Tirante, y₀', 'Área total': 'Área total', 'Tramos': 'Número de tramos',
    'Dato': 'Dato conocido', 'Energía E': 'Energía específica, E', 'Se conoce': 'Tirante conocido', 'Longitud por': 'Fórmula de la longitud', 'Fondo b2': 'Ancho del fondo después, b₂', 'Escalón Δz': ['Altura del escalón, Δz', 'Positiva si el fondo sube'], 'K pérdida': 'Coeficiente de pérdida, K',
    'Criterio': 'Criterio de diseño', 'Forma': 'Forma del canal', 'Talud z': 'Talud, z', 'V mínima': 'Velocidad mínima', 'V máxima': 'Velocidad máxima', 'τ admisible': ['Cortante admisible, τ', '0 si no se revisa'], 'Bordo libre': 'Bordo libre', 'Velocidad V': 'Velocidad, V',
    'y de control': ['Tirante de control', 'El tirante conocido, en x = 0'], 'Longitud': 'Longitud', 'Longitud L': 'Longitud, L', 'Hasta': 'Calcular hasta', 'q por ancho': ['Caudal unitario, q', 'Caudal por unidad de ancho'], 'Ancho b': 'Ancho, b', 'Abertura a': 'Abertura, a', 'Contracción Cc': 'Coeficiente de contracción, Cc',
    'Carga h': 'Carga, h', 'Cd': 'Coeficiente de descarga, Cd', 'C': 'Coeficiente C', 'Carga arriba h1': ['Carga superior, h₁', 'Del agua al borde superior'], 'Carga abajo h2': ['Carga inferior, h₂', 'Del agua al borde inferior'], 'y al inicio': ['Tirante al inicio', 'Supercrítico, en x = 0'], 'y al final': ['Tirante al final', 'Subcrítico, en x = L'],
    'Al inicio': 'Tirante al inicio', 'Tirante d0': ['Tirante inicial, d₀', 'Perpendicular al fondo'], 'Cuenco': 'Tipo de cuenco', 'Entrada': 'Dato de entrada', 'Velocidad V0': 'Velocidad, V₀', 'Cota arriba': ['Nivel del fondo arriba', 'Antes de la caída'], 'Cota abajo': ['Nivel del fondo abajo', 'Aguas abajo del cuenco'], 'Tirante TW': 'Tirante aguas abajo, TW', 'Altura Δz': 'Altura de la caída, Δz',
    'Vertedero': 'Tipo de vertedero', 'Altura P': ['Altura de la cresta, P', 'Del fondo a la cresta'], 'V de llegada': 'Velocidad de llegada', 'Ángulo θ': 'Ángulo, θ', 'Contracciones': 'Número de contracciones', 'Garganta W': 'Ancho de garganta, W', 'Carga ha': 'Carga, ha', 'Carga hb': 'Carga en la garganta, hb', 'ha disponible': 'Carga disponible, ha', 'Prof. h': 'Profundidad', 'V 0.6h': 'V a 0.6h', 'V 0.2h': 'V a 0.2h', 'V 0.8h': 'V a 0.8h', 'P mojado': 'Perímetro mojado',
    'Desnivel ΔH': 'Desnivel, ΔH', 'Rugosidad ε': ['Rugosidad de la tubería, ε', ''], 'ΣK locales': ['Suma de pérdidas locales, ΣK', 'Entrada 0.5, codos, salida 1'], 'Visc. ν': ['Viscosidad cinemática, ν', 'Agua a 20 °C: 1 mm²/s'], 'Es un sifón': '¿Es un sifón?', 'Cima sobre el agua': 'Altura de la cima', 'Largo a la cima': 'Longitud hasta la cima', 'ΣK hasta la cima': 'ΣK hasta la cima',
    'Datos del': 'Los datos son del', 'Escala Lp/Lm': ['Escala, Lp/Lm', 'Prototipo entre modelo'], 'Fórmula': 'Fórmula',
  },
  opciones: { 'Rugosidad (n o C)': 'Rugosidad', 'Pendiente S0': 'Pendiente', 'Fondo b': 'Ancho del fondo', 'y1 (antes)': 'Antes del resalto, y₁', 'y2 (después)': 'Después del resalto, y₂', 'Energía E': 'Energía', 'Un tirante': 'Un tirante', 'Q, descarga libre': 'Caudal con descarga libre', 'Q, descarga ahogada': 'Caudal con descarga ahogada', 'Abertura a': 'Abertura de la compuerta', 'Q ideal y fuerza': 'Caudal ideal y fuerza', 'Caudal Q': 'Caudal', 'Carga h': 'Carga', 'Carga ha': 'Carga', 'Desnivel ΔH': 'Desnivel', 'Diámetro D': 'Diámetro' },
  vistas: { 'Energía específica E(y)': 'Energía específica', 'Fuerza específica M(y)': 'Fuerza específica', 'Curva de gasto Q(y)': 'Curva de gasto' },
  grupos: (id, C) => {
    const g = (L) => C.filter((c) => L.includes(c.id));
    if (!C.some((c) => c.id === 's')) return [{ campos: C.filter((c) => c.id !== 'al' && c.id !== 'nu'), nom: 'Datos' }, { nom: 'Más opciones', avanzado: true, campos: C.filter((c) => c.id === 'al' || c.id === 'nu') }];
    const q = C[0].id === 'k' ? [C[0]] : [], t = [...SEC, ...FLU, ...AVA, ...q.map((c) => c.id)];
    return [{ campos: q }, { nom: 'Sección del canal', campos: g(SEC) }, { nom: 'Flujo y datos del problema', campos: [...g(FLU), ...C.filter((c) => !t.includes(c.id))] }, { nom: 'Más opciones', avanzado: true, campos: g(AVA) }];
  },
});
