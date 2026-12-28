// metodos.js - Paso a paso de Estructural: pasa el modelo del dibujo al motor de los métodos (metodos.json) y muestra cada procedimiento.
import { h, meter, icono, boton, aviso, dialogo, leerNum, num } from '../comun/ui.js';
import { cargarMotor } from '../comun/motor.js';
import { bloques } from '../comun/grafico.js';
import { significa, simbolos, leyenda, caso as nombreCaso } from '../comun/terminos.js';

const GRUPOS = [['Análisis de la estructura', ['rigidez', 'estab', 'seccion', 'letras']], ['Estructuras hiperestáticas', ['fuerzas', 'pendiente', 'cross', 'kani', 'takabeya', 'tresmom', 'castigliano']], ['Deflexiones', ['dobleint', 'macaulay', 'areamom', 'conjugada', 'virtual', 'castdef', 'energia']], ['Cerchas', ['nudoscer', 'ritter', 'henneberg']], ['Métodos aproximados', ['aprvert', 'portal', 'voladizo']], ['Otros temas', ['influencia', 'holgura', 'cortante']]];
const DESC = { rigidez: 'Matrices de cada barra, ensamblaje y solución', estab: 'Grado de indeterminación y equilibrio', seccion: 'Cortante, momento y axial en un punto', letras: 'Fórmulas con P, w, L y EI', fuerzas: 'Redundantes y compatibilidad', pendiente: 'Giros y desplazamientos como incógnitas', cross: 'Distribución de momentos', kani: 'Iteración con contribuciones de giro', takabeya: 'Iteración con giros', tresmom: 'Para vigas continuas', castigliano: 'Redundantes por trabajo mínimo', dobleint: 'Ecuación de la elástica', macaulay: 'Elástica con funciones de singularidad', areamom: 'Teoremas de Mohr', conjugada: 'Flechas como momentos de otra viga', virtual: 'Carga unitaria', castdef: 'Derivada de la energía', energia: 'Trabajo de las cargas', nudoscer: 'Equilibrio de cada nodo', ritter: 'Un corte por tres barras', henneberg: 'Sustitución de barras', aprvert: 'Pórticos con carga vertical', portal: 'Pórticos con carga lateral', voladizo: 'Pórticos altos con carga lateral', influencia: 'Efecto de una carga que se mueve', holgura: 'Apoyo que toca al deformarse', cortante: 'Equilibrio de cortante en cada piso' };
const ancho = matchMedia('(min-width: 1000px)');
// en la web se dice nodo; los textos de la calculadora dicen nudo (los id de los métodos no cambian)
const nodo = (v, k) => (typeof v === 'string' ? (k === 'id' ? v : v.replace(/\b([Nn])udo/g, '$1odo')) : Array.isArray(v) ? v.map((x) => nodo(x)) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([c, x]) => [c, nodo(x, c)])) : v);
let motor = null, cargando = null;
const abrirMotor = () => (cargando ??= cargarMotor('metodos.json').then((m) => { motor = (...a) => nodo(m(...a)); return m; }, (e) => { cargando = null; throw e; }));

/** ctx viene de comun/taller.js: { api, menu, dibujar, vigente } */
export function crear(doc, ctx) {
  let metodo = 'rigidez', caso = null, clave = '', T = null, notas = [];
  const vacio = (txt, ...bs) => meter(doc, h('div.vacio', null, h('p', null, txt), bs));
  const alDibujo = () => boton('Volver al dibujo', 'barra', ctx.dibujar, 'btn fuerte');

  /** Pasa el modelo al motor de los métodos si cambió. Devuelve true, o { mal } con el motivo. */
  function preparar(C) {
    const k = [C.ver, C.uni, caso].join('|');
    if (k === clave) return T;
    clave = k; notas = [];
    const r = ctx.api('a_metodos', caso);
    if (r.vacio) return (T = { vacio: true });
    if (r.mal) return (T = { mal: r.mal, rig: true });
    motor('abrir', r.d); notas = r.nota;
    const s = motor('resolver');
    return (T = { mal: s.estado === 'ok' ? null : s.msg, ok: s.estado === 'ok' });
  }

  async function mostrar(alEntrar) {
    if (!motor) {
      vacio('Abriendo los métodos…');
      try { await abrirMotor(); } catch (e) { console.error(e); return vacio('No se pudieron abrir los métodos. Revise la conexión.', boton('Volver a intentar', 'girar', () => mostrar(true), 'btn fuerte')); }
      if (!ctx.vigente()) return;
    }
    const C = ctx.api('casos');
    if (alEntrar || !caso || caso > C.L.length) caso = Math.min(C.k || 1, C.L.length);
    let t; try { t = preparar(C); } catch (e) { console.error(e); clave = ''; return vacio('No se pudo pasar esta estructura a los métodos.', alDibujo()); }
    if (t.vacio) return vacio('Dibuje primero una estructura para ver el procedimiento.', alDibujo());
    const M = t.rig ? [] : motor('metodos'), ok = M.filter((m) => m.ok), no = M.filter((m) => !m.ok);
    if (!ok.length) return vacio(t.mal || 'Ningún método aplica a esta estructura.', t.rig && h('p', null, 'El método de rigidez sí la admite completa.'), t.rig && boton('Ver el método de rigidez', 'pasos', () => ctx.menu('Analizar', 'Método paso a paso'), 'btn fuerte'), t.rig ? boton('Volver al dibujo', 'barra', ctx.dibujar, 'btn') : alDibujo());
    if (!ok.some((m) => m.id === metodo)) metodo = (ok.find((m) => m.id === 'rigidez') || ok[0]).id;
    const por = Object.fromEntries(M.map((m) => [m.id, m]));
    const it = (m) => h('button.met', { type: 'button', 'aria-pressed': String(m.id === metodo), onclick: () => { metodo = m.id; mostrar(); if (ancho.matches) doc.querySelector('.met[aria-pressed="true"]')?.focus({ preventScroll: true }); } }, h('strong', null, m.nom), h('span', null, DESC[m.id] || ''));
    const lista = () => [GRUPOS.map(([n, L]) => { const q = L.map((x) => por[x]).filter((m) => m && m.ok); return q.length ? h('section', null, h('h3', null, n), q.map(it)) : null; }), no.length > 0 && h('details.mas', null, h('summary', null, `No aplican a esta estructura (${no.length})`, icono('abajo')), no.map((m) => h('div.nomet', null, h('strong', null, m.nom), h('span', null, m.por))))];
    const y = doc.querySelector('.indice')?.scrollTop || 0, cont = h('div.memoria');
    meter(doc, h('div.indice', null, h('h2', null, 'Métodos'), lista()), h('div.lectura-m', null, h('button.elige-met', { type: 'button', onclick: () => { const d = dialogo({ titulo: 'Elija un método', cuerpo: h('div.indice.en-dlg', { onclick: (e) => { if (e.target.closest('.met')) d.cerrar(); } }, lista()) }); } }, h('span', null, 'Método: ', h('b', null, por[metodo].nom)), icono('abajo')), cont));
    doc.querySelector('.indice').scrollTop = y;
    memoria(cont, por[metodo], C);
  }
  const elegirCaso = (C) => h('label.linea-c', null, h('span', null, 'Caso o combinación que se resuelve'), h('select', { onchange: (e) => { caso = +e.target.value; mostrar(); } }, C.L.map((n, i) => h('option', { value: String(i + 1), selected: i + 1 === caso }, nombreCaso(n)))));
  const capitulo = (k) => bloques(motor('capitulo', k + 1).filter((b) => b.s !== ''));
  function memoria(cont, m, C) {
    const cab = [h('h2', null, m.nom), DESC[m.id] && h('p.ayuda', null, DESC[m.id]), elegirCaso(C), notas.map((n) => h('p.ayuda', null, n))];
    let D; try { D = motor('documento', m.i); } catch (e) { console.error(e); return meter(cont, cab, h('p.vacio', null, 'No se pudo generar este procedimiento.')); }
    const abre = (d, k) => { if (d.open && !d.dataset.listo) { d.dataset.listo = 1; try { d.append(capitulo(k)); } catch (e) { console.error(m.id, k, e); d.append(h('p.vacio', null, 'No se pudo generar esta parte.')); } } };
    const caps = D.caps.map((t, k) => { const d = h('details.cap', { ontoggle: () => abre(d, k) }, h('summary', null, h('span.n', null, k + 1), h('span', null, t), icono('abajo'))); return d; });
    // la leyenda se arma al abrirla: hay que generar todos los pasos para saber qué símbolos usan
    const ley = h('details.que-es', { ontoggle: () => { if (!ley.open || ley.dataset.listo) return; ley.dataset.listo = 1; const B = D.caps.flatMap((_, k) => { try { return motor('capitulo', k + 1); } catch (e) { console.warn(m.id, k, e); return []; } }); ley.append(...leyenda('', simbolos(B, (s) => significa('estructural', m.id, s)))?.querySelectorAll('dl') || []); } }, h('summary', null, 'Qué significa cada símbolo'));
    meter(cont, cab, ley, D.ops.length > 0 && h('div.ops', null, D.ops.map(opcion)), h('div.fila', null, boton('Abrir todos los pasos', 'abajo', (e) => { const ab = caps.some((c) => !c.open); caps.forEach((c) => { c.open = ab; }); e.currentTarget.querySelector('span:last-child').textContent = ab ? 'Cerrar todos' : 'Abrir todos los pasos'; }, 'btn')), caps);
    if (caps[0]) caps[0].open = true;
  }
  function opcion(o) {
    const fijar = (v) => { motor('opcion', o.id, v); mostrar(); };
    if (o.tipo === 'num') {
      const inp = h('input', { type: 'text', inputmode: 'decimal', autocomplete: 'off', enterkeyhint: 'done', value: String(+(+o.valor || 0).toPrecision(6)), onkeydown: (e) => { if (e.key === 'Enter') inp.blur(); }, onchange: () => {
        const v = leerNum(inp.value);
        if (v === null) return aviso('Escriba un número');
        if ((o.min !== undefined && v < o.min - 1e-6) || (o.max !== undefined && v > o.max + 1e-6)) return aviso(`Debe estar entre ${num(o.min)} y ${num(o.max)}`);
        fijar(v);
      } });
      return h('label.campo.caja', null, h('span.etq', null, o.titulo), h('div.entrada', null, inp, o.unidad && h('span.uni', null, o.unidad)));
    }
    if (o.n === 1) return h('label.campo', null, h('span.etq', null, o.titulo), h('span.sel', null, h('select', { onchange: (e) => fijar([e.target.selectedIndex + 1]) }, o.items.map((t, i) => h('option', { selected: i + 1 === o.sel[0] }, t))), icono('abajo')));
    return h('div.campo', null, h('span.etq', null, `${o.titulo} (elija ${o.n})`), boton(o.sel.map((i) => o.items[i - 1]).join('; ') || 'Elegir', 'datos', () => {
      const S = new Set(o.sel), cu = h('div.checks', null, o.items.map((t, i) => h('label.check', null, h('input', { type: 'checkbox', checked: S.has(i + 1), onchange: (e) => { if (e.target.checked) S.add(i + 1); else S.delete(i + 1); } }), h('span', null, t))));
      const d = dialogo({ titulo: `${o.titulo}: elija ${o.n}`, cuerpo: cu, pie: [boton('Automático', null, () => { d.cerrar(); fijar(undefined); }, 'btn'), boton('Usar estas', null, () => { if (S.size !== o.n) return aviso(`Marque exactamente ${o.n}`); d.cerrar(); fijar([...S].sort((a, b) => a - b)); }, 'btn fuerte')] });
    }, 'btn'));
  }
  /** Para imprimir: el método elegido completo, o null si no hay ninguno abierto. */
  function impreso() {
    if (!motor || !T?.ok) return null;
    const m = motor('metodos').find((x) => x.id === metodo && x.ok);
    return m && { nom: m.nom, caps: motor('documento', m.i).caps.map((t, k) => h('section', null, h('h3', null, `${k + 1}. ${t}`), capitulo(k))) };
  }
  return { mostrar, impreso, get caso() { return caso; } };
}
