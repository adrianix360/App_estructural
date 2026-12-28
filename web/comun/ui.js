// ui.js - Piezas comunes de la interfaz: elementos, iconos, avisos, diálogos, números y archivos.
export function h(tag, at, ...hijos) {
  const [n, ...cl] = tag.split('.');
  const e = document.createElement(n || 'div');
  if (cl.length) e.className = cl.join(' ');
  for (const k in at || {}) {
    const v = k.startsWith('aria-') && typeof at[k] === 'boolean' ? String(at[k]) : at[k];
    if (v === undefined || v === null || v === false) continue;
    if (k.startsWith('on')) e.addEventListener(k.slice(2), v);
    else if (k === 'html') e.innerHTML = v;
    else if (k in e && k !== 'list' && typeof v !== 'string') e[k] = v;
    else e.setAttribute(k, v === true ? '' : v);
  }
  agregar(e, hijos);
  return e;
}
function agregar(e, l) { for (const c of l) { if (Array.isArray(c)) agregar(e, c); else if (c !== null && c !== undefined && c !== false) e.append(c); } }
export const meter = (e, ...hijos) => { e.replaceChildren(); agregar(e, hijos); };
export const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

const P = {
  atras: '<path d="M15 5l-7 7 7 7"/>', casa: '<path d="M4 11l8-7 8 7v9h-5v-6H9v6H4z"/>', buscar: '<circle cx="11" cy="11" r="6"/><path d="M16 16l4 4"/>',
  datos: '<path d="M4 6h9M17 6h3M4 12h3M11 12h9M4 18h11M19 18h1"/><circle cx="15" cy="6" r="2"/><circle cx="9" cy="12" r="2"/><circle cx="17" cy="18" r="2"/>',
  resultado: '<path d="M4 20V4M4 20h16"/><path d="M7 15c3-1 4-9 7-9s3 5 6 5"/>', pasos: '<path d="M9 6h11M9 12h11M9 18h11"/><path d="M3.5 5.5L5 7l1.5-3M3.5 11.500L5 13l1.5-3M3.5 17.500L5 19l1.5-3"/>',
  ejemplo: '<path d="M9 18h6M10 21h4"/><path d="M12 3a6 6 0 0 0-3.5 10.900c.6.5 1 1.3 1 2.100h5c0-.8.4-1.6 1-2.100A6 6 0 0 0 12 3z"/>', unidades: '<path d="M3 15L15 3l6 6L9 21z"/><path d="M7 11l2 2M10 8l3 3M13 5l2 2"/>',
  imprimir: '<path d="M7 8V3h10v5M7 17H4V8h16v9h-3"/><path d="M7 14h10v7H7z"/>', guardar: '<path d="M12 3v11M8 10l4 4 4-4M4 17v3h16v-3"/>', abrir: '<path d="M12 15V4M8 8l4-4 4 4M4 17v3h16v-3"/>',
  borrar: '<path d="M5 7h14M10 7V4h4v3M7 7l1 13h8l1-13M10 11v5M14 11v5"/>', mas: '<path d="M12 5v14M5 12h14"/>', menos: '<path d="M5 12h14"/>', x: '<path d="M6 6l12 12M18 6L6 18"/>', menu: '<path d="M4 7h16M4 12h16M4 17h16"/>',
  ampliar: '<path d="M9 4H4v5M15 4h5v5M9 20H4v-5M15 20h5v-5"/>', bien: '<path d="M5 13l4 4L19 7"/>', mal: '<path d="M7 7l10 10M17 7L7 17"/>', ojo: '<path d="M12 8v5M12 16.500v.5"/><path d="M12 3l9.5 17h-19z"/>', info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v6M12 7.500v.5"/>',
  deshacer: '<path d="M8 5L4 9l4 4"/><path d="M4 9h10a5 5 0 0 1 0 10h-3"/>', rehacer: '<path d="M16 5l4 4-4 4"/><path d="M20 9H10a5 5 0 0 0 0 10h3"/>', traer: '<path d="M4 12h12M12 8l4 4-4 4M20 5v14"/>', signo: '<path d="M4 8h8M8 4v8M13 19h7M18 5L6 19"/>',
  exportar: '<path d="M4 4h16v16H4z"/><path d="M4 10h16M4 15h16M10 4v16"/>',
  candado: '<path d="M6 11h12v10H6zM8.500 11V7.500a3.500 3.500 0 0 1 7 0V11M12 15v2"/>', candadoa: '<path d="M6 11h12v10H6zM8.500 11V6.500a3.500 3.500 0 0 1 7-.5M12 15v2"/>', calcular: '<path d="M7 4l13 8-13 8z"/>',
  cubo: '<path d="M12 3l8 4.500v9L12 21l-8-4.500v-9zM4 7.500l8 4.500 8-4.500M12 12v9"/>', vxy: '<path d="M3 7l7 10M10 7L3 17M14 7l3.500 5L21 7M17.500 12v5"/>', vxz: '<path d="M3 7l7 10M10 7L3 17M14 7h7l-7 10h7"/>', vyz: '<path d="M3 7l3.500 5L10 7M6.500 12v5M14 7h7l-7 10h7"/>',
  sindef: '<path d="M5 21V5h14v16M3 21h4M17 21h4"/>', deformada: '<path d="M5 21c0-7 2-12 5-15h11c-3 4-3 9-2 15M3 21h4M17 21h4"/>', reacciones: '<path d="M4 8h16M12 8L8 14h8zM12 22v-5M9.500 19.500L12 17l2.500 2.500"/>', fuerzas: '<path d="M3 11h18M3 11c3 10 6 10 9 0s6-10 9 0M7 11v6M17 11V5"/>',
  sismo: '<path d="M2 13h4l2-6 3 12 3-15 3 12 2-3h3"/>', dos: '<path d="M3 4h18v16H3zM12 4v16"/>', acercar: '<circle cx="10.500" cy="10.500" r="6.500"/><path d="M15.500 15.500L21 21M7.500 10.500h6M10.500 7.500v6"/>', alejar: '<circle cx="10.500" cy="10.500" r="6.500"/><path d="M15.500 15.500L21 21M7.500 10.500h6"/>',
  sigue: '<path d="M9 5l7 7-7 7"/>', abajo: '<path d="M5 9l7 7 7-7"/>', mano: '<path d="M5 3l13 8-6 1.500L9 19z"/>', barra: '<path d="M6 18L18 6"/><circle cx="5" cy="19" r="2"/><circle cx="19" cy="5" r="2"/>', apoyo: '<path d="M12 5l6 10H6zM4 19h16"/>',
  carga: '<path d="M12 3v14M7 12l5 5 5-5M5 21h14"/>', nuevo: '<path d="M6 3h8l4 4v14H6z"/><path d="M14 3v4h4M12 11v6M9 14h6"/>', ajustar: '<path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/><circle cx="12" cy="12" r="2.5"/>', seccion: '<path d="M6 4h12v3h-4.500v10H18v3H6v-3h4.500V7H6z"/>', ver: '<path d="M2.5 12S6 6 12 6s9.5 6 9.5 6S18 18 12 18 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="2.5"/>', biela: '<path d="M7.500 16.500l9-9"/><circle cx="5.500" cy="18.500" r="2.500"/><circle cx="18.500" cy="5.500" r="2.500"/>', punto: '<circle cx="12" cy="12" r="4"/>', ventana: '<path d="M4 4h4M10.500 4h3M16 4h4v4M20 10.500v3M20 16v4h-4M13.500 20h-3M8 20H4v-4M4 13.500v-3M4 8V4"/>', resorte: '<path d="M12 2v3l5 2-10 3 10 3-10 3 5 2v2M6 21h12"/>', copiar: '<path d="M9 9h11v11H9z"/><path d="M5 15H4V4h11v1"/>', losa: '<path d="M3 14l8-7 10 3-8 7z"/><path d="M3 14v3l10 3v-3M21 10v3l-8 7"/>', tanque: '<path d="M5 5v14h14V5"/><path d="M5 11h14"/>', bomba: '<circle cx="12" cy="12" r="7"/><path d="M9 8.500l7 3.500-7 3.500z"/><path d="M2 12h3M19 12h3"/>', chorro: '<path d="M3 7h8c5 0 7 4 7 11M3 12h6c3 0 4 3 4 6"/>', mover: '<path d="M12 3v18M3 12h18M9 6l3-3 3 3M9 18l3 3 3-3M6 9l-3 3 3 3M18 9l3 3-3 3"/>', onda: '<path d="M3 12c2-8 4-8 6 0s4 8 6 0 4-8 6 0"/>', girar: '<path d="M19 12a7 7 0 1 1-2-5M19 4v4h-4"/>',
};
export const icono = (n, tam = 22) => { const s = h('span.ico', { 'aria-hidden': 'true' }); s.innerHTML = `<svg viewBox="0 0 24 24" width="${tam}" height="${tam}" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${P[n] || ''}</svg>`; return s; };
export const boton = (txt, ico, fn, clase = '', at = {}) => h('button' + (clase ? '.' + clase.split(' ').join('.') : ''), { type: 'button', onclick: fn, ...at }, ico && icono(ico), h('span', null, txt));

let zona;
export function aviso(txt, accion) {
  zona ||= document.body.appendChild(h('div.avisos', { role: 'status', 'aria-live': 'polite' }));
  const a = h('div.aviso', null, h('span', null, txt), accion && h('button', { type: 'button', onclick: () => { accion.fn(); quitar(); } }, accion.txt));
  zona.replaceChildren(a);
  const quitar = () => a.remove();
  setTimeout(quitar, accion ? 9000 : 4500);
}

// diálogo: en teléfono sube desde abajo, en pantallas grandes va al centro. Devuelve { cerrar }
export function dialogo({ titulo, cuerpo, pie, clase = '', alCerrar, antes }) {
  const previo = document.activeElement;
  const caja = h('div.dlg' + (clase ? '.' + clase : ''), { role: 'dialog', 'aria-modal': 'true', 'aria-label': titulo, tabindex: '-1' },
    h('header', null, h('h2', null, titulo), h('button.redondo', { type: 'button', 'aria-label': 'Cerrar', onclick: () => cerrar() }, icono('x'))),
    h('div.dlg-cuerpo', null, cuerpo), pie && h('footer', null, pie));
  const fondo = h('div.velo', { onpointerdown: (e) => { if (e.target === fondo) cerrar(); } }, caja);
  const tecla = (e) => {
    if (e.key === 'Escape') { e.stopPropagation(); cerrar(); }
    if (e.key === 'Tab') {
      const f = [...caja.querySelectorAll('button,input,select,a[href],summary')].filter((x) => !x.disabled && x.offsetParent);
      if (!f.length) return;
      if (e.shiftKey && (document.activeElement === f[0] || document.activeElement === caja)) { e.preventDefault(); f[f.length - 1].focus(); }
      else if (!e.shiftKey && document.activeElement === f[f.length - 1]) { e.preventDefault(); f[0].focus(); }
    }
  };
  let vivo = true;
  function cerrar() {
    if (!vivo || (antes && !antes())) return;          // antes() puede pedir confirmación y detener el cierre
    vivo = false;
    fondo.classList.add('sale');
    setTimeout(() => fondo.remove(), 180);
    if (previo && previo.isConnected) previo.focus({ preventScroll: true });
    if (alCerrar) alCerrar();
  }
  fondo.addEventListener('keydown', tecla);
  document.body.append(fondo);
  caja.focus({ preventScroll: true });
  return { cerrar, caja };
}
export function elegir(titulo, items, sel, fn) {
  const d = dialogo({ titulo, cuerpo: h('div.lista', null, items.map((t, i) => h('button.opcion' + (i === sel ? '.sel' : ''), { type: 'button', onclick: () => { d.cerrar(); fn(i); } }, h('span', null, t), i === sel ? icono('bien') : icono('sigue')))) });
}
export function confirmar(titulo, txt, si, fn) {
  const d = dialogo({ titulo, cuerpo: h('p', null, txt), clase: 'chico', pie: [boton('Cancelar', null, () => d.cerrar(), 'btn'), boton(si, null, () => { d.cerrar(); fn(); }, 'btn fuerte')] });
}

// números: acepta coma o punto decimal y operaciones (2*3, 1/3, √2, 2^0.5, π). null si no se entiende
export function leerNum(s) {
  s = String(s).replace(/\s+/g, '').replace(/[−–]/g, '-').replace(/[×·]/g, '*').replace(/÷/g, '/').replace(/π|pi/gi, 'p').replace(/√|sqrt/gi, 'r');
  s = s.includes('.') ? s.replace(/,(?=\d{3}(\D|$))/g, '') : s.replace(/,/g, '.');
  if (!s) return null;
  let i = 0;
  const come = (c) => (s[i] === c ? (i++, true) : false);
  function suma() { let v = prod(); for (;;) { if (come('+')) v += prod(); else if (come('-')) v -= prod(); else return v; } }
  function prod() { let v = pot(); for (;;) { if (come('*')) v *= pot(); else if (come('/')) v /= pot(); else return v; } }
  function pot() { if (come('-')) return -pot(); if (come('+')) return pot(); const b = atomo(); return come('^') ? Math.pow(b, pot()) : b; }
  function atomo() {
    if (come('(')) { const v = suma(); if (!come(')')) throw 0; return v; }
    if (come('r')) return Math.sqrt(atomo());
    if (come('p')) return Math.PI;
    const m = /^(\d+\.?\d*|\.\d+)(e[+-]?\d+)?/i.exec(s.slice(i));
    if (!m) throw 0;
    i += m[0].length;
    return parseFloat(m[0]);
  }
  try { const v = suma(); return i === s.length && Number.isFinite(v) ? v : null; } catch { return null; }
}
export function num(v, cifras = 4) {
  if (v === null || v === undefined || Number.isNaN(v)) return '—';
  const a = Math.abs(v);
  if (a < 1e-12) return '0';
  if (a >= 1e7 || a < 1e-4) { const [m, e] = v.toExponential(cifras - 1).split('e'); return `${parseFloat(m)}×10${sup(parseInt(e, 10))}`.replace('-', '−'); }
  return String(parseFloat(v.toPrecision(a >= 10 ** cifras ? Math.ceil(Math.log10(a)) + 0 : cifras))).replace('-', '−');
}
const sup = (n) => String(n).replace(/./g, (c) => ({ '-': '⁻', 0: '⁰', 1: '¹', 2: '²', 3: '³', 4: '⁴', 5: '⁵', 6: '⁶', 7: '⁷', 8: '⁸', 9: '⁹' }[c]));
// fórmulas en texto: potencias arriba, 1e-5 como ×10⁻⁵ y menos tipográfico
export function mate(s) {
  return esc(s).replace(/\b([cm]?m|in|ft)4\b/g, '$1⁴')
    .replace(/(\d)e(-?\d+)\b/g, (_, a, b) => `${a}×10<sup>${b.replace('-', '−')}</sup>`)
    .replace(/\^\(([^()]+)\)/g, (_, a) => `<sup>${a}</sup>`).replace(/\^(-?[\d.]+|[a-zA-Z])/g, (_, a) => `<sup>${a}</sup>`)
    .replace(/(^|[\s(=·/])-(?=[\d.√(])/g, '$1−').replace(/ - /g, ' − ');
}

export function bajar(nombre, texto) {
  const u = URL.createObjectURL(texto instanceof Blob ? texto : new Blob([texto], { type: 'application/json' }));
  const a = h('a', { href: u, download: nombre });
  document.body.append(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(u), 5000);
}
export function subir(fn) {
  const i = h('input', { type: 'file', accept: '.json,application/json', style: 'display:none', onchange: async () => { const f = i.files[0]; i.remove(); if (f) fn(await f.text(), f.name); } });
  document.body.append(i); i.click();
}
export const memoria = {
  leer(k) { try { return JSON.parse(localStorage.getItem(k)); } catch { return null; } },
  poner(k, v) { try { localStorage.setItem(k, JSON.stringify(v)); return true; } catch { return false; } },
};
export const quieto = () => matchMedia('(prefers-reduced-motion: reduce)').matches;
export function animar(ms, paso) {
  if (quieto() || document.hidden) { paso(1); return () => {}; }
  const t0 = performance.now(); let id;
  const f = (t) => { const k = Math.min(1, Math.max(0, (t - t0) / ms)); paso(1 - (1 - k) ** 3); if (k < 1) id = requestAnimationFrame(f); };
  id = requestAnimationFrame(f);
  return () => cancelAnimationFrame(id);
}
