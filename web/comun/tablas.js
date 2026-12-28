// tablas.js - Edición del modelo por tablas y ventana de información de un nodo o barra (por ahora, Modal 3D).
// El motor (fuente/modal3d-tablas.lua) entrega las tablas, revisa los cambios y los aplica; aquí está la pantalla.
import { h, meter, icono, boton, aviso, dialogo, memoria } from './ui.js';

const texto = (v) => (v === true ? 'sí' : v === false ? 'no' : String(v ?? ''));
const llano = (s) => String(s).trim().toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
const SI = { si: true, x: true, 1: true, true: true, verdadero: true, no: false, 0: false, false: false, falso: false, '': false };
const titulo = (c) => c.n + (c.u ? ` (${c.u})` : '');

export function conectarTablas() {
  let cx = null, abierta = false, ultimaTabla = 'nodos';

  // ---------------------------------------------------------------- tablas
  function abrir(inicial) {
    if (abierta || !cx) return;
    abierta = true;
    let T, filas = [], solo = false, errores = [];
    const zAyuda = h('p.tb-ayuda'), zMsg = h('div.tb-msg', { role: 'alert' }), zTabla = h('div.rueda.tb-rueda', { tabindex: '-1' });
    const sel = h('select', { 'aria-label': 'Tabla', onchange: () => { const id = sel.value; pedir(() => carga(id), () => { sel.value = T.id; }); } });
    const chSolo = h('input', { type: 'checkbox', onchange: () => { const v = chSolo.checked; pedir(() => { solo = v; carga(T.id); }, () => { chSolo.checked = solo; }); } });
    const zSolo = h('label.check.tb-solo', null, chSolo, 'Solo lo seleccionado');
    const bMas = boton('Agregar fila', 'mas', () => { const f = agrega(); pinta(); enfoca(filas.indexOf(f), primera(f)); }, 'btn');
    const bMenos = boton('Borrar elegidas', 'borrar', borrarElegidas, 'btn peligro');
    const bCopia = boton('Copiar tabla', 'copiar', copiar, 'btn');
    const d = dialogo({
      titulo: 'Editar en tablas', clase: 'grande.tablas',
      cuerpo: h('div.tb', null, h('div.tb-arriba', null, h('label.tb-sel', null, h('span', null, 'Tabla'), sel), zSolo), zAyuda, zMsg, zTabla, h('div.tb-herr', null, bMas, bMenos, bCopia)),
      pie: [boton('Cerrar', null, () => d.cerrar(), 'btn'), boton('Aplicar', 'bien', () => aplica(), 'btn fuerte')],
      antes: () => { if (!sucia()) return true; pregunta(() => d.cerrar(), () => {}); return false; },
      alCerrar: () => { abierta = false; },
    });

    const cambiada = (f) => f.borrar || f.nueva || T.cols.some((c) => f.v[c.id] !== f.o[c.id]);
    const sucia = () => !!T && filas.some(cambiada);
    function mensaje(clase, ...hijos) { zMsg.className = 'tb-msg' + (clase ? ' ' + clase : ''); meter(zMsg, hijos); if (hijos.length) zMsg.scrollIntoView({ block: 'nearest' }); }
    // antes de perder cambios se pregunta en el mismo diálogo
    function pedir(sigue, queda) {
      if (!sucia()) return sigue();
      queda();
      pregunta(sigue, () => {});
    }
    function pregunta(sigue) {
      mensaje('ojo', h('span', null, 'Hay cambios sin aplicar en esta tabla.'), h('div.tb-preg', null,
        boton('Aplicar y seguir', 'bien', () => { if (aplica(sigue)) sigue(); }, 'btn fuerte'),
        boton('Descartar cambios', 'borrar', () => { filas = []; mensaje(''); sigue(); }, 'btn peligro'),
        boton('Seguir editando', null, () => mensaje(''), 'btn')));
    }
    function carga(id) {
      const L = cx.api('tablas');
      T = cx.api('tabla', id, solo);
      ultimaTabla = id;
      meter(sel, L.map((t) => h('option', { value: t.id, selected: t.id === id }, `${t.n} (${t.filas})`)));
      sel.value = id;
      filas = T.filas.map((q) => ({ k: q.k, v: { ...q.v }, o: q.v }));
      errores = [];
      zSolo.hidden = !T.filtrable;
      chSolo.checked = solo;
      zAyuda.textContent = T.ayuda + (solo && T.filtrable ? ' Se muestran solo las filas de lo seleccionado en el dibujo.' : '');
      bMas.hidden = !T.agregar; bMenos.hidden = !T.borrar;
      mensaje('');
      pinta();
      zTabla.scrollTo(0, 0);
    }
    function agrega() {
      const v = { ...T.nueva };
      const f = { v, o: {}, nueva: true };
      filas.push(f);
      return f;
    }
    const aplicable = (c, f) => c.tipo !== 'fijo' && (!c.aplica || c.aplica.en.includes(f.v[c.aplica.col]));
    const primera = (f) => T.cols.findIndex((c) => aplicable(c, f));

    function celda(f, c) {
      if (c.tipo === 'fijo') return h('span.tb-fijo', null, c.id === 'id' && f.nueva ? 'nueva' : texto(f.v[c.id]));
      const v = f.v[c.id], at = { 'data-c': c.id, 'aria-label': titulo(c) };
      if (c.tipo === 'si') return h('input', { ...at, type: 'checkbox', checked: v === true });
      if (c.tipo === 'opcion') {
        const ops = c.ops.map((o, i) => h('option', { value: String(i + 1) }, o));
        if (typeof v !== 'number') ops.unshift(h('option', { value: '' }, String(v ?? '')));
        const e = h('select', at, ops);
        e.value = typeof v === 'number' ? String(v) : '';
        return e;
      }
      const e = h('input', { ...at, type: 'text', inputmode: c.tipo === 'num' ? 'decimal' : null, autocomplete: 'off', spellcheck: 'false' });
      e.value = v ?? '';
      return e;
    }
    function habilita(tr, f) {
      for (const c of T.cols) if (c.aplica) { const e = tr.querySelector(`[data-c="${c.id}"]`); if (e) e.disabled = !aplicable(c, f) || !!f.borrar; }
    }
    function fila(f, r) {
      const tr = h('tr' + (f.borrar ? '.tb-borrar' : '') + (f.nueva ? '.tb-nueva' : ''), { 'data-r': String(r) },
        T.borrar && h('td.tb-el', null, h('label', null, h('input', { type: 'checkbox', checked: !!f.elegida, 'aria-label': `Elegir la fila ${r + 1}`, onchange: (e) => { f.elegida = e.target.checked; } }))),
        T.cols.map((c) => h('td' + (c.tipo === 'fijo' ? (c.u ? '.tb-f.tb-n' : '.tb-f') : '.tb-' + c.tipo), null, celda(f, c))));
      habilita(tr, f);
      if (f.borrar) for (const e of tr.querySelectorAll('td:not(.tb-el) input, select')) e.disabled = true;
      return tr;
    }
    let cuerpo;
    function pinta() {
      cuerpo = h('tbody', null, filas.map(fila));
      const cab = h('tr', null, T.borrar && h('th.tb-el', null, h('label', null, h('input', { type: 'checkbox', 'aria-label': 'Elegir todas las filas', onchange: (e) => { filas.forEach((f) => { f.elegida = e.target.checked; }); for (const x of cuerpo.querySelectorAll('.tb-el input')) x.checked = e.target.checked; } }))),
        T.cols.map((c) => h('th' + (c.tipo === 'num' || (c.tipo === 'fijo' && c.u) ? '.tb-n' : ''), { scope: 'col' }, c.n, c.u && h('small', null, c.u))));
      meter(zTabla, filas.length ? h('table.tb-t', null, h('thead', null, cab), cuerpo) : h('p.vacio', null, T.agregar ? 'La tabla está vacía. Use «Agregar fila» o pegue celdas copiadas.' : 'No hay filas.'));
      marca();
    }
    function marca() {
      for (const x of zTabla.querySelectorAll('td.mal')) { x.classList.remove('mal'); x.removeAttribute('title'); }
      for (const e of errores) {
        const tr = cuerpo?.children[filas.indexOf(e.f)];
        if (!tr) continue;
        const i = T.cols.findIndex((c) => c.id === e.col), td = tr.children[(T.borrar ? 1 : 0) + Math.max(0, i)];
        td.classList.add('mal'); td.title = e.msg;
      }
    }

    // ---- escribir, moverse y pegar
    const lugar = (e) => { const td = e.closest('td'); return td && td.parentNode.dataset.r !== undefined && e.dataset.c !== undefined ? { r: +td.parentNode.dataset.r, c: T.cols.findIndex((q) => q.id === e.dataset.c) } : null; };
    const control = (r, c) => cuerpo?.children[r]?.querySelector(`[data-c="${T.cols[c]?.id}"]`);
    function enfoca(r, c) {
      const e = control(r, c);
      if (!e || e.disabled) return false;
      e.focus();
      if (e.type === 'text') e.select();
      e.scrollIntoView({ block: 'nearest', inline: 'nearest' });
      return true;
    }
    function toma(e) {
      const p = lugar(e.target);
      if (!p) return;
      const f = filas[p.r], c = T.cols[p.c], x = e.target;
      f.v[c.id] = c.tipo === 'si' ? x.checked : c.tipo === 'opcion' ? (x.value ? +x.value : f.o[c.id] ?? '') : x.value;
      const td = x.closest('td');
      td.classList.remove('mal'); td.removeAttribute('title');
      errores = errores.filter((q) => q.f !== f || q.col !== c.id);
      if (c.tipo === 'opcion') habilita(td.parentNode, f);
    }
    zTabla.addEventListener('input', toma);
    zTabla.addEventListener('change', toma);
    zTabla.addEventListener('focusin', (e) => { if (e.target.type === 'text') e.target.select(); });
    zTabla.addEventListener('keydown', (e) => {
      const p = lugar(e.target);
      if (!p || e.altKey || e.ctrlKey || e.metaKey) return;
      const x = e.target, escrito = x.type === 'text';
      const todo = escrito && x.selectionStart === 0 && x.selectionEnd === x.value.length;
      let dr = 0, dc = 0;
      if (e.key === 'Enter') dr = e.shiftKey ? -1 : 1;
      else if (e.key === 'ArrowUp') dr = -1;
      else if (e.key === 'ArrowDown') dr = 1;
      else if (e.key === 'ArrowLeft' && (!escrito || todo || x.selectionEnd === 0)) dc = -1;
      else if (e.key === 'ArrowRight' && (!escrito || todo || x.selectionStart === x.value.length)) dc = 1;
      else return;
      e.preventDefault();
      let { r, c } = p;
      do { r += dr; c += dc; } while (r >= 0 && r < filas.length && c >= 0 && c < T.cols.length && (!control(r, c) || control(r, c).disabled));
      enfoca(r, c);
    });
    zTabla.addEventListener('paste', (e) => {
      const s = e.clipboardData?.getData('text/plain') ?? '';
      if (!/[\t\n\r]/.test(s)) return;                       // un solo valor: se pega como siempre
      e.preventDefault();
      const p = lugar(e.target);
      pegar(s, p ? p.r : 0, p ? p.c : Math.max(0, T.cols.findIndex((q) => q.tipo !== 'fijo')));
    });
    function pegar(s, r0, c0) {
      const M = s.replace(/\r\n?/g, '\n').replace(/\n+$/, '').split('\n').map((l) => l.split('\t'));
      // si vino con encabezados (por ejemplo, de «Copiar tabla»), se saltan
      const esCab = (x, c) => c && [c.n, titulo(c)].some((t) => llano(t) === llano(x));
      if (M.length && M[0].every((x, j) => esCab(x, T.cols[c0 + j]))) M.shift();
      let sobran = 0, malas = 0;
      M.forEach((linea, i) => {
        let f = filas[r0 + i];
        if (!f) { if (!T.agregar) { sobran++; return; } f = agrega(); }
        if (f.borrar) return;
        linea.forEach((x, j) => {
          const c = T.cols[c0 + j];
          if (!c || !aplicable(c, f)) return;
          const t = x.trim();
          if (c.tipo === 'si') { const v = SI[llano(t)]; if (v === undefined) malas++; else f.v[c.id] = v; }
          else if (c.tipo === 'opcion') {
            let n = c.ops.findIndex((o) => llano(o) === llano(t));
            if (n < 0) n = c.ops.findIndex((o) => llano(o.replace(/\s*\(.*$/, '')) === llano(t));
            f.v[c.id] = n >= 0 ? n + 1 : t;
          } else f.v[c.id] = t;
        });
      });
      errores = [];
      pinta();
      enfoca(r0, c0);
      const av = [sobran && `Sobraron ${sobran} filas: en esta tabla no se agregan.`, malas && `${malas} celdas de sí o no no se entendieron y no se cambiaron.`].filter(Boolean);
      mensaje(av.length ? 'ojo' : '', ...av.map((t) => h('span', null, t)));
    }
    function copiar() {
      // mismo signo decimal que «Exportar datos»: el elegido ahí o el del equipo
      const coma = memoria.leer('ingcivil-exportar')?.coma ?? new Intl.NumberFormat().format(1.5).includes(',');
      const num = (c, v) => (coma && (c.tipo === 'num' || c.tipo === 'fijo') ? texto(v).replace('.', ',') : texto(v));
      const s = [T.cols.map(titulo).join('\t'), ...filas.filter((f) => !f.borrar).map((f) => T.cols.map((c) => (c.tipo === 'opcion' && typeof f.v[c.id] === 'number' ? c.ops[f.v[c.id] - 1] : num(c, f.v[c.id]))).join('\t'))].join('\n') + '\n';
      const listo = () => aviso('Tabla copiada: péguela en Excel');
      const aMano = () => {
        const a = h('textarea.vh', null, s);
        d.caja.append(a); a.select();
        const ok = document.execCommand('copy'); a.remove();
        if (ok) listo(); else aviso('El navegador no dejó copiar');
      };
      if (navigator.clipboard?.writeText) navigator.clipboard.writeText(s).then(listo, aMano); else aMano();
    }
    function borrarElegidas() {
      const E = filas.filter((f) => f.elegida);
      if (!E.length) return mensaje('ojo', h('span', null, 'Marque primero las filas que quiere borrar.'));
      const quita = E.some((f) => !f.borrar);
      filas = filas.filter((f) => !(f.nueva && f.elegida));
      for (const f of E) { f.borrar = quita; f.elegida = false; }
      errores = [];
      pinta();
      const n = filas.filter((f) => f.borrar).length;
      mensaje('', ...(n ? [h('span', null, `${n} filas tachadas se borran al pulsar «Aplicar».`)] : []));
    }
    function aplica(sigue) {
      const q = filas.filter(cambiada);
      if (!q.length) { mensaje('', h('span', null, 'No hay cambios que aplicar.')); return true; }
      // con el modelo bloqueado se pregunta antes; si acepta, se aplica y sigue lo que se iba a hacer
      if (cx.bloqueado?.(() => { if (aplica(sigue) && sigue) sigue(); })) return false;
      let r;
      try { r = cx.api('tabla_aplicar', T.id, q.map((f) => (f.borrar ? { k: f.k, borrar: true } : { k: f.k, v: f.v })), T.sello); } catch (e) { console.error(e); mensaje('mal', h('span', null, 'No se pudo aplicar: ' + e.message)); return false; }
      if (r.errores) {
        errores = r.errores.map((e) => ({ ...e, f: q[e.fila - 1] }));
        marca();
        mensaje('mal', h('strong', null, 'No se cambió nada. Revise:'), h('ul', null, errores.slice(0, 8).map((e) => {
          const i = filas.indexOf(e.f), c = T.cols.find((x) => x.id === e.col);
          return h('li', null, (i < 0 ? '' : `Fila ${i + 1}${c ? ', ' + c.n : ''}: `) + e.msg);
        })), errores.length > 8 && h('span', null, `…y ${errores.length - 8} más.`));
        const e = errores[0], i = filas.indexOf(e.f);
        if (i >= 0) cuerpo.children[i].querySelector('td.mal')?.scrollIntoView({ block: 'nearest', inline: 'nearest' });
        return false;
      }
      cx.pone(r);
      carga(T.id);
      mensaje('bien', h('span', null, 'Cambios aplicados. Se pueden deshacer.'));
      return true;
    }
    carga(inicial || ultimaTabla);
  }

  // ---------------------------------------------------------------- información de un nodo o barra
  const datos = (L) => h('div.valores', null, L.map(([k, v]) => h('div', null, h('span.k', null, k), h('span.v', null, v))));
  function info(x, y, dedo) {
    if (!cx || document.querySelector('.velo')) return false;
    const o = cx.api('objeto', x, y, !!dedo);
    if (!o) return false;
    const q = cx.api('info', o.t, o.k);
    const elige = (a) => { d.cerrar(); if (cx.hacer('elegir_objeto', q.t, q.k)) cx.menu(...a.m); };
    const d = dialogo({ titulo: q.tit, cuerpo: h('div.info', null,
      h('section', null, datos(q.datos)),
      h('section', null, h('h3', null, q.t === 'nodo' ? 'Cargas en el nodo' : 'Cargas por caso'), q.cargas.length ? h('ul', null, q.cargas.map((c) => h('li', null, c))) : h('p.nota-l', null, q.t === 'nodo' ? 'No tiene cargas puestas directamente.' : 'No tiene cargas.')),
      q.res && h('section', null, h('h3', null, q.res.tit), q.res.bloques.map((b) => [h('h4', null, b.tit), datos(b.datos)]),
        q.esfuerzos && boton('Ver esfuerzos y diagramas', 'resultado', () => { d.cerrar(); cx.hacer('esfuerzos', q.k); }, 'btn fuerte')),
      h('section', null, h('h3', null, 'Editar'), h('div.acts', null, q.acciones.map((a) => h('button', { type: 'button', onclick: () => elige(a) }, icono(a.i, 20), a.n))))) });
    return true;
  }

  addEventListener('keydown', (e) => {
    if ((e.ctrlKey || e.metaKey) && !e.shiftKey && !e.altKey && e.key.toLowerCase() === 'e') {
      e.preventDefault();
      if (!document.querySelector('.velo')) abrir();
    }
  });
  return { alIniciar: (c) => { cx = c; }, abrir: () => abrir(), info };
}
