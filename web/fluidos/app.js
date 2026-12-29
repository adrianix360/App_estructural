// app.js - App Fluidos: reúne los cálculos de Fluidos I (fluidos1.js y fluidos1.json) y de Fluidos II (fluidos2.js y fluidos2.json), y lleva a las redes de tuberías.
import { iniciar } from '../comun/modulos.js';
import { marco, linea, agua, tierra } from '../comun/ilus.js';
import uno, { HERO } from './fluidos1.js';
import dos, { RED } from './fluidos2.js';

const I = 'Fluidos I', II = 'Fluidos II';
const REDES = { nom: 'Redes de tuberías', sub: 'Dibuje tanques, tuberías, bombas y válvulas, y calcule caudales y presiones', claves: 'mallas serie paralelo hardy cross gradiente cornish perdidas epanet turbina', href: '../redes/', parte: { ilus: () => RED } };
const CANAL = marco(tierra('M0 16H36L70 82H130L164 16H200V96H0Z', '#d9cdb4') + agua('M48 38H152L130 82H70Z', '#8ec5ea') + linea('M36 16L70 82H130L164 16', '#17212b', 3.5));

iniciar({
  id: 'fluidos', nombre: 'Fluidos', lema: '¿Qué quiere calcular?', busca: 'Buscar: compuerta, bomba…', prueba: 'presión', hero: HERO,
  partes: [uno, dos],
  // [tema, cálculos, curso]; los cálculos de un tema pueden venir de los dos motores
  temas: [
    ['Propiedades de los fluidos', ['PR1', 'ag1', 'PR2', 'PR3', 'PR4', 'PR5', 'PR6', 'PR7'], I],
    ['Manometría', ['MA1', 'MA2', 'MA3', 'MA4', 'MA5'], I],
    ['Fuerzas sobre superficies', ['PL1', 'PL2', 'PL3', 'CU1', 'CU2', 'CU3', 'CU4', 'CU5'], I],
    ['Compuertas y presas', ['GA1', 'GA2', 'GA3', 'DA1'], I],
    ['Flotación y equilibrio relativo', ['FL1', 'FL2', 'FL3', 'RE1', 'RE2'], I],
    ['Bernoulli y energía', ['BE1', 'BE2'], I],
    ['Medidores, orificios y vaciado', ['BE3', 'me1', 'BE4', 'BE5', 'BE6', 'or1'], I],
    ['Cantidad de movimiento', ['MO1', 'MO2', 'MO3', 'MO4', 'MO5'], I],
    ['Redes de tuberías', ['redes'], II],
    ['Fricción en tuberías', ['fr1', 've1'], II],
    ['Bombeo', ['im1', 'np1'], II],
    ['Golpe de ariete y chimeneas', ['ga1', 'ch1'], II],
    ['Abastecimiento de agua', ['po1', 'vr1'], II],
    ['Canales', ['ca1', 'ca2', 'ca3', 'ca4', 'canales'], II],
    ['Conversión de fórmulas', ['cf1'], II],
  ],
  enlaces: {
    redes: REDES,
    canales: { nom: 'Más sobre canales', sub: 'App Canales: 15 secciones, diseño, flujo variado, obras y aforos', claves: 'parshall rapida seccion', href: '../canales/', parte: { ilus: () => CANAL } },
  },
  // Orificio y vaciado de Fluidos II ya está en BE5 y BE6: solo lo ve quien dejó datos guardados en él
  oculto: (id, g) => id === 'or1' && !g.partes.fluidos2?.d?.or1,
  ancho: { 'Redes de tuberías': (h, icono) => h('a.destacado', { href: REDES.href }, h('div.ilus', { html: RED }), h('div', null, h('strong', null, 'Dibujar y calcular una red'), h('span', null, 'Tanques, bombas, turbinas y válvulas en serie, en paralelo o en mallas. Caudales, presiones, línea de energía, Hardy Cross y gradiente paso a paso.')), icono('sigue', 26)) },
});
