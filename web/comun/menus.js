// menus.js - Pantalla de escritorio al estilo de los programas de análisis: barra de menús, barra de iconos, barra de estado,
// atajos de teclado, aviso de modelo bloqueado y marco de dos vistas. No sabe nada de ninguna app: cada una describe sus órdenes.
//
// Orden: { id, n, m: [grupo, orden] | fn: () => {}, sub: [órdenes], cuando: (S) => bool, falta: 'por qué no se puede',
//   marca: (S) => bool, radio: true, enIcono: () => {} (si el icono hace otra cosa, por ejemplo alternar), tecla: 'texto del atajo', atajo: 'F5' | 'Ctrl+A' (se programa aquí) }. '-' separa.
// orden: 'Grupo|Orden' del motor que esa función reemplaza (solo lo lee la comprobación de cobertura).
// Menú: [título, [órdenes]]. ctx = { estado: () => S, orden: (o) => ejecuta o.m o o.fn }.
import { h, meter, icono, boton, aviso, dialogo } from './ui.js';

const puede = (o, S) => !o.cuando || !!o.cuando(S);
const todas = (menus) => menus.flatMap(([, L]) => L.flatMap((o) => (o === '-' ? [] : o.sub ? [o, ...o.sub.filter((x) => x !== '-')] : [o])));
export const buscarOrden = (menus, id) => todas(menus).find((o) => o.id === id);

// ---------------------------------------------------------------- barra de menús
export function barraMenus(menus, ctx) {
  let abierto = -1, raiz = null, hijo = null, n = 0;
  const botones = menus.map(([t], i) => h('button', { type: 'button', role: 'menuitem', 'aria-haspopup': 'menu', 'aria-expanded': false, tabindex: i ? '-1' : '0',
    onclick: () => (abierto === i ? cerrar() : abrir(i, false)), onpointerenter: (e) => { if (abierto >= 0 && abierto !== i && e.pointerType === 'mouse') { abrir(i, false); botones[i].focus(); } } }, t));
  const el = h('div.sbarra', { role: 'menubar', 'aria-label': 'Menús' }, botones);
  const enfocables = (p) => [...p.querySelectorAll(':scope > .sm-lista > button')];
  const turno = (i) => botones.forEach((b, j) => b.setAttribute('tabindex', j === i ? '0' : '-1'));

  function lista(ordenes, titulo, padre) {
    const S = ctx.estado(), nota = h('p.sm-nota', { 'aria-hidden': 'true' });
    let hayNota = false;
    const caja = h('div.smenu', { role: 'menu', 'aria-label': titulo });
    const items = ordenes.map((o) => {
      if (o === '-') return h('hr', { role: 'separator' });
      const si = puede(o, S), marcada = o.marca ? !!o.marca(S) : null, idN = !si && o.falta ? `sm-f${++n}` : null;
      if (idN) hayNota = true;
      const b = h('button' + (si ? '' : '.no'), { type: 'button', tabindex: '-1', role: marcada === null ? 'menuitem' : o.radio ? 'menuitemradio' : 'menuitemcheckbox',
        'aria-checked': marcada === null ? null : String(marcada), 'aria-disabled': si ? null : 'true', 'aria-describedby': idN, 'aria-haspopup': o.sub ? 'menu' : null, 'aria-expanded': o.sub ? 'false' : null },
      h('span.sm-ck', { 'aria-hidden': 'true' }, marcada && '✓'), h('span.sm-n', null, o.n),
      (o.tecla || o.atajo) && h('kbd', null, o.tecla || o.atajo), o.sub && h('span.sm-sub', { 'aria-hidden': 'true' }, '▸'), idN && h('span.vh', { id: idN }, o.falta));
      const explica = () => { nota.textContent = si ? '' : o.falta || ''; };
      b.addEventListener('focus', () => { explica(); if (!padre && hijo && hijo.de !== b) quitaHijo(); });
      b.addEventListener('pointerenter', (e) => { if (e.pointerType !== 'mouse') return; b.focus({ preventScroll: true }); if (o.sub && si) submenu(b, o, false); });
      b.addEventListener('click', () => {
        if (!si) { explica(); b.focus(); return; }
        if (o.sub) return submenu(b, o, true);
        const i = abierto; cerrar(); botones[i]?.focus({ preventScroll: true }); ctx.orden(o);
      });
      return b;
    });
    meter(caja, h('div.sm-lista', null, items), hayNota && nota);
    caja.addEventListener('keydown', (e) => teclaLista(e, caja, padre));
    return caja;
  }
  function ubica(p, x, y, alt) {
    document.body.append(p);
    const r = p.getBoundingClientRect(), W = document.documentElement.clientWidth, H = innerHeight;
    if (x + r.width > W - 4) x = alt === undefined ? W - r.width - 4 : Math.max(4, alt - r.width);
    if (y + r.height > H - 4) y = Math.max(4, H - r.height - 4);
    p.style.left = x + 'px'; p.style.top = y + 'px';
  }
  function quitaHijo() { if (hijo) { hijo.de.setAttribute('aria-expanded', 'false'); hijo.p.remove(); hijo = null; } }
  function submenu(de, o, foco) {
    if (!hijo || hijo.de !== de) {
      quitaHijo();
      const p = lista(o.sub, o.n, de), r = de.getBoundingClientRect();
      ubica(p, r.right - 2, r.top - 6, r.left + 2);
      de.setAttribute('aria-expanded', 'true');
      hijo = { de, p };
    }
    if (foco) enfocables(hijo.p)[0]?.focus();
  }
  function abrir(i, foco) {
    cerrar();
    abierto = i; turno(i);
    raiz = lista(menus[i][1], menus[i][0]);
    const r = botones[i].getBoundingClientRect();
    ubica(raiz, r.left, r.bottom);
    botones[i].setAttribute('aria-expanded', 'true');
    if (foco) { const L = enfocables(raiz); L[foco === 'fin' ? L.length - 1 : 0]?.focus(); }
  }
  function cerrar() {
    quitaHijo();
    if (raiz) raiz.remove();
    raiz = null;
    if (abierto >= 0) botones[abierto].setAttribute('aria-expanded', 'false');
    abierto = -1;
  }
  const pasa = (i, foco) => { const j = (i + menus.length) % menus.length; if (foco) abrir(j, 'ini'); else if (abierto >= 0) abrir(j, false); turno(j); if (!foco) botones[j].focus(); };
  const inicial = (L, actual, c, texto) => { for (let k = 1; k <= L.length; k++) { const x = L[(actual + k) % L.length]; if (texto(x).trim().toLowerCase().normalize('NFD')[0] === c) return x; } return null; };
  const usa = (e) => { e.preventDefault(); e.stopPropagation(); };

  function teclaLista(e, caja, padre) {
    const L = enfocables(caja), i = L.indexOf(document.activeElement), k = e.key;
    if (e.ctrlKey || e.metaKey || e.altKey) return;
    if (k === 'ArrowDown') { usa(e); L[(i + 1) % L.length].focus(); }
    else if (k === 'ArrowUp') { usa(e); L[(i - 1 + L.length) % L.length].focus(); }
    else if (k === 'Home' || k === 'End') { usa(e); L[k === 'Home' ? 0 : L.length - 1].focus(); }
    else if (k === 'ArrowRight') { usa(e); const b = L[i]; if (b?.getAttribute('aria-haspopup') && b.getAttribute('aria-disabled') !== 'true') b.click(); else pasa(abierto + 1, true); }
    else if (k === 'ArrowLeft') { usa(e); if (padre) { quitaHijo(); padre.focus(); } else pasa(abierto - 1, true); }
    else if (k === 'Escape') { usa(e); if (padre) { quitaHijo(); padre.focus(); } else { const j = abierto; cerrar(); botones[j].focus(); } }
    else if (k === 'Tab') { const j = abierto; cerrar(); botones[j]?.focus(); }
    else if (k === 'Enter' || k === ' ') e.stopPropagation();
    else if (k.length === 1) { const x = inicial(L, i, k.toLowerCase(), (b) => b.querySelector('.sm-n').textContent); if (x) { usa(e); x.focus(); } }
  }
  el.addEventListener('keydown', (e) => {
    const i = botones.indexOf(document.activeElement), k = e.key;
    if (i < 0 || e.ctrlKey || e.metaKey || e.altKey) return;
    if (k === 'ArrowRight') { usa(e); pasa(i + 1, false); }
    else if (k === 'ArrowLeft') { usa(e); pasa(i - 1, false); }
    else if (k === 'Home' || k === 'End') { usa(e); pasa(k === 'Home' ? 0 : menus.length - 1, false); }
    else if (k === 'ArrowDown' || k === 'Enter' || k === ' ') { usa(e); abrir(i, 'ini'); }
    else if (k === 'ArrowUp') { usa(e); abrir(i, 'fin'); }
    else if (k === 'Escape' && abierto >= 0) { usa(e); cerrar(); }
    else if (k.length === 1) { const x = inicial(botones, i, k.toLowerCase(), (b) => b.textContent); if (x) { usa(e); pasa(botones.indexOf(x), false); } }
  });
  addEventListener('pointerdown', (e) => { if (abierto >= 0 && !el.contains(e.target) && !e.target.closest('.smenu')) cerrar(); }, true);
  addEventListener('resize', cerrar);
  addEventListener('blur', cerrar);
  return { el, cerrar };
}

// ---------------------------------------------------------------- los mismos menús en un diálogo (pantallas angostas)
export function dialogoMenus(menus, ctx) {
  const S = ctx.estado();
  let d;
  const opcion = (o) => {
    if (o === '-') return null;
    if (o.sub) return h('details.sm-gr', null, h('summary', null, h('span', null, o.n), icono('abajo')), h('div.lista', null, o.sub.map(opcion)));
    const si = puede(o, S), marcada = o.marca ? !!o.marca(S) : null;
    return h('button.opcion' + (marcada ? '.sel' : ''), { type: 'button', disabled: !si, 'aria-pressed': marcada === null ? null : String(marcada), onclick: () => { d.cerrar(); ctx.orden(o); } },
      h('span', null, o.n, !si && o.falta && h('small', null, o.falta)), marcada && icono('bien'));
  };
  d = dialogo({ titulo: 'Menús', cuerpo: h('div.sm-dlg', null, menus.map(([t, L]) => h('details.sm-menu', null, h('summary', null, h('span', null, t), icono('abajo')), h('div.lista', null, L.map(opcion))))) });
}

// ---------------------------------------------------------------- barra de iconos
// grupos = [[{ o: orden, i: 'icono', n: 'otro nombre', estado: (S) => ({ i, n }) }]]
export function barraIconos(grupos, ctx) {
  const Q = [];
  const el = h('div.iconos', { role: 'toolbar', 'aria-label': 'Órdenes frecuentes' }, grupos.map((G) => h('div.ic-gr', null, G.map((q) => {
    const b = h('button', { type: 'button', onclick: () => { const S = ctx.estado(); if (!puede(q.o, S)) return q.o.falta && aviso(q.o.falta); ctx.orden(q.o.enIcono ? { fn: q.o.enIcono } : q.o); } });
    Q.push({ q, b, ver: '' });
    return b;
  }))));
  function pone(S) {
    for (const x of Q) {
      const q = x.q, ex = q.estado ? q.estado(S) : null, i = ex?.i || q.i, nombre = ex?.n || q.n || q.o.n.replace(/\.\.\.$/, ''), si = puede(q.o, S);
      const tecla = q.o.tecla || q.o.atajo, t = nombre + (tecla ? ` (${tecla})` : '') + (!si && q.o.falta ? `. ${q.o.falta}` : '');
      if (x.ver !== i) { x.ver = i; meter(x.b, icono(i, 22)); }
      x.b.title = t; x.b.setAttribute('aria-label', t);
      x.b.classList.toggle('no', !si);
      x.b.setAttribute('aria-disabled', String(!si));
      if (q.o.marca) x.b.setAttribute('aria-pressed', String(!!q.o.marca(S)));
    }
  }
  return { el, pone };
}

// ---------------------------------------------------------------- barra de estado
export function barraEstado(unidades, alCambiar) {
  const zTxt = h('div.es-txt', { role: 'status', 'aria-live': 'polite' }), zXyz = h('div.es-xyz');
  const sel = h('select', { id: 'es-uni', onchange: () => { alCambiar(sel.value); sel.blur(); } },
    h('optgroup', { label: 'Más usadas' }, unidades.fav.map((u) => h('option', { value: u }, u))),
    h('optgroup', { label: 'Todas' }, unidades.todas.filter((u) => !unidades.fav.includes(u)).map((u) => h('option', { value: u }, u))));
  const el = h('footer.estadob', null, zTxt, zXyz, h('label.es-uni', { for: 'es-uni' }, h('span', null, 'Unidades'), sel));
  return {
    el,
    texto: (t) => { if (zTxt.textContent !== t) zTxt.textContent = t; },
    xyz: (t) => { zXyz.textContent = t ? 'X, Y, Z = ' + t : ''; },
    unidad: (u) => { if (sel.value !== u) sel.value = u; },
  };
}

// ---------------------------------------------------------------- atajos de teclado
const escribe = (e) => e.matches?.('input:not([type=checkbox]):not([type=radio]):not([type=range]), select, textarea, [contenteditable]');
export function atajos(menus, ctx, cerrarMenu) {
  const L = todas(menus).filter((o) => o.atajo);
  addEventListener('keydown', (e) => {
    if (e.altKey || e.shiftKey || document.querySelector('.velo') || escribe(e.target)) return;
    const k = (e.ctrlKey || e.metaKey ? 'Ctrl+' : '') + (e.key.length === 1 ? e.key.toUpperCase() : e.key);
    const o = L.find((x) => x.atajo === k);
    if (!o || !puede(o, ctx.estado())) return;          // lo que no se usa queda para el navegador
    e.preventDefault();
    cerrarMenu?.();
    ctx.orden(o);
  });
}
export function dialogoAtajos(menus, extra = []) {
  const vistos = new Set(), L = [];
  for (const o of todas(menus)) { const t = o.tecla || o.atajo; if (t && !vistos.has(t)) { vistos.add(t); L.push([t, o.n.replace(/\.\.\.$/, '')]); } }
  dialogo({ titulo: 'Atajos de teclado', clase: 'medio', cuerpo: h('dl.sm-atajos', null, [...L, ...extra].map(([k, t]) => [h('dt', null, h('kbd', null, k)), h('dd', null, t)])) });
}

// ---------------------------------------------------------------- modelo bloqueado
export function avisoBloqueo(seguir, si = 'Desbloquear y seguir') {
  const d = dialogo({ titulo: 'Modelo bloqueado', clase: 'chico', cuerpo: h('p', null, 'El modelo está bloqueado porque tiene resultados. Si lo desbloquea, los resultados se borran.'),
    pie: [boton(si, 'candadoa', () => { d.cerrar(); seguir(); }, 'btn fuerte'), boton('Cancelar', null, () => d.cerrar(), 'btn')] });
}

// ---------------------------------------------------------------- marco de dos vistas
// Pone los dos lienzos lado a lado, cada uno con su barra de título. Quién es el activo y qué se dibuja lo decide la pantalla.
export function marcoVistas(caja, lienzos) {
  const tit = lienzos.map((c, i) => h('div.vtit', { hidden: true, id: `vtit-${i}` }, h('b'), h('small')));
  lienzos.forEach((c, i) => { c.setAttribute('aria-describedby', `vtit-${i}`); });
  caja.prepend(...tit, lienzos[1]);
  caja.insertBefore(lienzos[0], lienzos[1]);
  lienzos[1].hidden = true;
  return {
    mostrar(si, activo) {
      caja.classList.toggle('dos', si);
      tit.forEach((t) => { t.hidden = !si; });
      lienzos.forEach((c) => { c.hidden = !si && c !== activo; if (si) { c.style.width = ''; c.style.height = ''; } });
      this.activa(activo);
    },
    activa(c) { lienzos.forEach((x, i) => { x.classList.toggle('act', x === c); tit[i].classList.toggle('act', x === c); }); },
    titulo(c, t, sub) { const z = tit[lienzos.indexOf(c)]; z.firstChild.textContent = t; z.lastChild.textContent = sub || ''; z.title = [t, sub].filter(Boolean).join('. '); },
    sub(c, t) { tit[lienzos.indexOf(c)].lastChild.textContent = t; },
  };
}
