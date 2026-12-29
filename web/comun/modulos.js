// modulos.js - Interfaz de las apps de módulos (Canales, Suelos, Fluidos): portada con buscador, formulario guiado, resultado al instante y paso a paso.
import { h, meter, icono, boton, aviso, dialogo, elegir, confirmar, leerNum, mate, bajar, subir, memoria, animar, quieto, esc } from './ui.js';
import { cargarMotor } from './motor.js';
import { figura, dibujo, ampliar, bloques, graficoXY } from './grafico.js';
import { exportar, aNumero, valorYUnidad } from './exportar.js';
import { significa, simbolos, leyenda, ayudaDe, opcionDe, llave } from './terminos.js';

const ancho = matchMedia('(min-width: 1000px)');
const llano = (s) => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();

// Una app con varios motores (cfg.partes): cada orden va al motor que tiene el módulo; lo guardado lleva una parte por motor.
async function reunir(cfg) {
  const P = await Promise.all(cfg.partes.map(async (p) => ({ p, api: await cargarMotor(`${p.id}.json`) })));
  const de = {};
  const fam = P.flatMap(({ p, api }) => api('inicio').fam.map((f) => ({ ...f, mods: f.mods.map((m) => { de[m.id] = api; return { ...m, parte: p }; }) })));
  return (nombre, ...a) => {
    if (nombre === 'inicio') return { fam };
    if (nombre === 'guardar') return { app: cfg.id, v: 1, partes: Object.fromEntries(P.map(({ p, api }) => [p.id, api('guardar')])) };
    if (nombre === 'abrir') {
      const t = a[0], S = t?.app === cfg.id && t.partes ? t.partes : { [t?.app]: t };                    // también los archivos de las apps que se unieron
      const L = P.filter(({ p }) => S[p.id]);
      if (!L.length) throw new Error(`Este archivo no es de la App ${cfg.nombre}.`);
      L.forEach(({ p, api }) => api('abrir', S[p.id]));
      return true;
    }
    return de[nombre === 'unidades' ? a[1] : a[0]](nombre, ...a);
  };
}

export async function iniciar(cfg) {
  const app = cfg;
  const raiz = document.getElementById('app');
  let api;
  try { api = await (cfg.partes ? reunir(cfg) : cargarMotor('motor.json')); } catch (e) {
    console.error(e);
    raiz.replaceChildren(h('div.cargando.error', { role: 'alert' }, h('p', null, 'No se pudo abrir la app. Revise la conexión e intente de nuevo.'), boton('Volver a intentar', 'girar', () => location.reload(), 'btn fuerte')));
    return;
  }
  const CLAVE = `ingcivil-${cfg.id}`;
  let previo = memoria.leer(CLAVE);
  if (!previo && cfg.partes) {                                           // lo que se dejó en las apps que se unieron
    const V = cfg.partes.map((p) => [p.id, memoria.leer(`ingcivil-${p.id}`)]).filter(([, v]) => v?.d);
    if (V.length) previo = { d: { app: cfg.id, partes: Object.fromEntries(V.map(([k, v]) => [k, v.d])) }, rec: V.flatMap(([, v]) => v.rec || []).slice(0, 6) };
  }
  if (previo) { try { api('abrir', previo.d); } catch (e) { console.warn(e); } }
  const recientes = (previo && previo.rec) || [];
  const INI = api('inicio');
  const NOM = {};
  INI.fam.forEach((f) => f.mods.forEach((m) => { NOM[m.id] = { ...m, ...((m.parte || cfg).modulos[m.id] || {}), fam: f.nom }; }));
  const FAM = [];                                                        // familias con el mismo nombre se muestran juntas
  INI.fam.forEach((f) => { const nom = cfg.familias?.[f.nom] || f.nom, q = FAM.find((x) => x[0] === nom); if (q) q[1].push(...f.mods); else FAM.push([nom, [...f.mods]]); });
  if (cfg.temas) {                                                       // orden propio: [tema, módulos, grupo]
    FAM.splice(0, FAM.length, ...cfg.temas.map(([nom, ids, grupo]) => [nom, ids.map((id) => NOM[id] || { id, ...cfg.enlaces[id] }), grupo]));
    for (const [nom, mods] of FAM) for (const m of mods) m.fam = nom;
  }
  let tg;
  const guardar = () => { clearTimeout(tg); tg = setTimeout(() => memoria.poner(CLAVE, { d: api('guardar'), rec: recientes }), 400); };
  addEventListener('pagehide', () => memoria.poner(CLAVE, { d: api('guardar'), rec: recientes }));

  const aArchivo = () => { bajar(`${cfg.id}-${new Date().toISOString().slice(0, 10)}.json`, JSON.stringify(api('guardar'))); aviso('Archivo guardado en las descargas de su equipo'); };
  const deArchivo = () => subir((t) => { try { api('abrir', JSON.parse(t)); guardar(); ruta(); aviso('Archivo abierto'); } catch (e) { aviso(e instanceof SyntaxError ? 'Ese archivo no se puede leer. Elija uno guardado con esta app.' : e.message); } });

  function barra(titulo, atras, acciones) {
    const menu = () => { const d = dialogo({ titulo: 'Opciones', cuerpo: h('div.lista', null, acciones.map((a) => h('button.opcion', { type: 'button', onclick: () => { d.cerrar(); a[2](); } }, h('span', null, a[0]), icono(a[1])))) }); };
    return h('header.barra', null, h('a.volver', { href: atras.href }, icono('atras'), h('span', null, atras.txt)), h('div.titulo', null, titulo),
      h('div.acc', null, acciones.map((a) => h('button.solo-ancho', { type: 'button', onclick: a[2] }, icono(a[1]), h('span', null, a[0]))),
        h('button.solo-chico', { type: 'button', onclick: menu, 'aria-label': 'Más opciones' }, icono('menu'))));
  }

  // ------------------------------------------------------------ portada de la app
  function inicio() {
    document.title = `${cfg.nombre} | Apps de Ingeniería Civil`;
    const tarjeta = (id) => {
      const m = NOM[id] || cfg.enlaces[id];
      return h('a.modulo-t', { href: m.href || '#' + id }, h('div.ilus', { html: (m.parte || cfg).ilus(id) }), h('div', null, h('strong', null, m.nom), h('span', null, m.sub)));
    };
    const cuerpo = h('div');
    const todo = () => cuerpo.replaceChildren(
      ...(recientes.length ? [h('section', null, h('h2', null, 'Seguir donde quedó'), h('div.rejilla', null, recientes.slice(0, 3).filter((i) => NOM[i]).map(tarjeta)))] : []),
      ...(cfg.destacado ? [cfg.destacado(h, icono)] : []),
      ...FAM.map(([nom, mods]) => h('section', { 'data-tema': nom }, h('h2', { tabindex: -1 }, nom), cfg.ancho?.[nom]?.(h, icono) || h('div.rejilla', null, mods.filter(visible).map((m) => tarjeta(m.id))))));
    const datos = cfg.oculto && api('guardar'), visible = (m) => !datos || !cfg.oculto(m.id, datos);
    const irA = (nom) => { const s = cuerpo.querySelector(`[data-tema="${nom}"]`); s.scrollIntoView({ behavior: quieto() ? 'auto' : 'smooth' }); s.firstChild.focus({ preventScroll: true }); };
    const indice = cfg.temas && h('nav.temas', { 'aria-label': 'Temas' }, [...new Set(FAM.map((f) => f[2]))].map((g) => h('div', null, h('h2', null, g), h('div', null, FAM.filter((f) => f[2] === g).map(([nom]) => h('button', { type: 'button', onclick: () => irA(nom) }, nom))))));
    const q = h('input', { type: 'search', placeholder: cfg.busca, 'aria-label': 'Buscar un cálculo', autocomplete: 'off', oninput: () => {
      const t = llano(q.value.trim());
      if (indice) indice.hidden = !!t;
      if (!t) return todo();
      const L = [...Object.values(NOM), ...FAM.flatMap((f) => f[1]).filter((m) => m.href)].filter(visible).filter((m) => t.split(/\s+/).every((p) => llano(`${m.nom} ${m.sub} ${m.fam} ${m.claves || ''}`).includes(p)));
      cuerpo.replaceChildren(h('section', null, h('h2', null, L.length ? `${L.length} ${L.length === 1 ? 'cálculo' : 'cálculos'}` : 'Sin coincidencias'), L.length ? h('div.rejilla', null, L.map((m) => tarjeta(m.id))) : h('p', null, 'Pruebe con otra palabra, por ejemplo «' + cfg.prueba + '».')));
    } });
    todo();
    pagina(barra(cfg.nombre, { href: '../', txt: 'Apps' }, [['Abrir archivo', 'abrir', deArchivo], ['Guardar archivo', 'guardar', aArchivo]]),
      h('main.portada', null, h('div.hero', null, h('div', null, h('h1', null, cfg.lema), h('label.buscador', null, icono('buscar'), q)), h('div.hero-ilus', { html: cfg.hero })), indice, cuerpo, h('p.firma', null, 'Elaborada por Adrián Castro Ramírez. Herramienta de estudio: verifique los resultados antes de usarlos en un diseño real.')));
  }

  function pagina(...x) { raiz.replaceChildren(...x); raiz.children[1].classList.add('entra'); raiz.firstChild.classList.toggle('en-modulo', raiz.children[1].classList.contains('modulo')); scrollTo(0, 0); }

  // ------------------------------------------------------------ módulo
  function modulo(id) {
    const info = NOM[id];
    const cfg = info.parte ? { ...info.parte, nombre: app.nombre, archivo: app.id } : app;
    document.title = `${info.nom} | ${cfg.nombre}`;
    const k = recientes.indexOf(id); if (k >= 0) recientes.splice(k, 1); recientes.unshift(id); recientes.length = Math.min(recientes.length, 6);
    let M, firma = '', ultima = null, vista = 'datos', graf = 0, avanz = false, td, tr;
    const err = {};                                                       // clave -> mensaje de lo mal escrito
    const zForma = h('div.forma'), zDib = h('div.esquema'), zTit = h('div.titular', { 'aria-live': 'polite' }), zRes = h('div.panel'), zPas = h('div.panel'), mini = h('button.mini-res', { type: 'button', onclick: () => ir('resultado') });
    const zAcc = h('div.acciones');
    const tabs = [['datos', 'Datos', 'datos'], ['resultado', 'Resultado', 'resultado'], ['pasos', 'Paso a paso', 'pasos']];
    const bt = (extra) => tabs.map(([v, t, i]) => (extra && v === 'datos' ? null : h('button', { type: 'button', 'data-v': v, onclick: () => ir(v) }, icono(i), h('span', null, t))));
    const main = h('main.modulo', null,
      h('div.col-datos', null, h('div.cab', null, h('h1', null, info.nom), h('p', null, info.sub)), zAcc, zDib, zForma),
      h('div.col-res', null, h('div.fijo', null, zTit, h('div.tabs', { role: 'group', 'aria-label': 'Ver' }, bt(true))), zRes, zPas));
    const nav = h('nav.pie', { 'aria-label': 'Partes del cálculo' }, mini, h('div', null, bt(false)));
    function ir(v) {
      vista = v; main.dataset.v = v;
      for (const b of [...nav.querySelectorAll('[data-v]'), ...main.querySelectorAll('.tabs [data-v]')]) b.setAttribute('aria-pressed', b.dataset.v === v || (v === 'datos' && b.closest('.tabs') && b.dataset.v === 'resultado'));
      if (!ancho.matches) scrollTo(0, 0);
      else if (main.querySelector('.col-res').getBoundingClientRect().top < 0) scrollTo({ top: 0 });
    }
    pagina(barra(info.nom, { href: '#', txt: cfg.nombre }, [['Exportar datos', 'exportar', sacar], ['Imprimir o PDF', 'imprimir', imprimir], ['Guardar archivo', 'guardar', aArchivo], ['Abrir archivo', 'abrir', deArchivo]]), main, nav);
    ir('datos');

    // --- acciones sobre los datos
    function acciones() {
      meter(zAcc, 
        boton('Ver ejemplos', 'ejemplo', () => elegir('Ejemplos resueltos', M.ejemplos, -1, (i) => {
          const antes = api('guardar');
          api('ejemplo', id, i + 1); for (const c in err) delete err[c];
          refrescar(true);
          aviso('Ejemplo cargado', { txt: 'Deshacer', fn: () => { api('abrir', antes); refrescar(true); } });
        }), 'btn suave'),
        boton('Unidades', 'unidades', () => (M.unidades.ops.length < 2 ? aviso(`Este cálculo trabaja en ${M.unidades.ops[0]}`) : elegir('Sistema de unidades', M.unidades.ops.map((u) => cfg.unidades?.[u] || u), M.unidades.v - 1, (i) => { api('unidades', i + 1, id); refrescar(true); aviso('Los datos se convirtieron a ' + M.unidades.ops[i]); })), 'btn'),
        cfg.vaciar && boton('Vaciar', 'borrar', () => {
          const antes = api('guardar');
          api('borrar', id); for (const c in err) delete err[c]; refrescar(true);
          aviso('Datos borrados', { txt: 'Deshacer', fn: () => { api('abrir', antes); refrescar(true); } });
        }, 'btn'),
        M.traer && boton(cfg.traer(M.traer), 'traer', () => { if (api('traer', id)) { refrescar(true); aviso('Datos tomados'); } else aviso(M.aviso || cfg.sinTraer); }, 'btn'),
        M.ayuda && boton('Ayuda', 'info', () => dialogo({ titulo: info.nom, cuerpo: h('p', { html: mate(M.ayuda.replace(/Piez\.(?=:| )/g, 'Piezómetro').replace(/nudo/g, 'nodo')) }) }), 'btn'));
    }

    // --- formulario
    const def = (c) => { const q = def0(c); return q.ayuda ? q : { etq: q.etq, ayuda: ayudaDe(cfg.id, q.etq) }; };
    const def0 = (c) => { const t = info.textos?.[c.etq] ?? cfg.textos[c.etq] ?? cfg.arregla?.(c.etq); return t ? (Array.isArray(t) ? { etq: t[0], ayuda: t[1] ?? c.desc } : { etq: t, ayuda: c.desc }) : { etq: c.etq, ayuda: c.desc }; };
    const opc = (o) => (o.map ? o.map((x) => cfg.opciones?.[x] || x) : o);
    // qué significa un símbolo: el glosario de la app, el nombre del dato («Ancho del fondo, b») o la nota del resultado
    let nombres = new Map();
    const nombrar = (r) => {
      nombres = new Map();
      for (const c of M.campos.flatMap((x) => [x, ...(x.cols || [])])) { const x = /^(.+), ([^\s,]+)$/.exec(llave(def(c).etq)); if (x && !/\d{4}/.test(x[2])) nombres.set(x[2], x[1].charAt(0).toLowerCase() + x[1].slice(1)); }
      for (const b of [...r.res, ...r.mem]) if (b.t === 'd' && b.n && !/[\d=]/.test(b.n) && !nombres.has(llave(b.k))) nombres.set(llave(b.k), b.n);
    };
    const busca = (s) => significa(cfg.id, id, s) ?? nombres.get(llave(s));
    const nota = (k) => { const t = busca(k); return t && llano(t) !== llano(llave(k)) ? t : ''; };
    const huella = (F) => F.map((c) => c.id + c.tipo + (c.ops ? c.ops.length : '') + (c.u || '') + (c.cols ? c.cols.map((q) => q.etq + q.u).join() + '#' + c.filas.length : '')).join('|');

    function validar(c, s) {
      if (!s.trim()) return c.opc ? [undefined, ''] : [undefined, ''];
      const v = leerNum(s);
      if (v === null) return [null, `«${s.trim()}» no es un número. Puede escribir operaciones como 3*2.5`];
      if (c.pos && v <= 0) return [null, 'Debe ser mayor que 0'];
      if (c.min !== undefined && c.min !== null && v < c.min * (1 - 1e-9) - 1e-12) return [null, `Debe ser al menos ${+c.min.toPrecision(4)}`];
      if (c.max !== undefined && c.max !== null && v > c.max * (1 + 1e-9)) return [null, `Debe ser como máximo ${+c.max.toPrecision(4)}`];
      if (c.neg === false && v < 0) return [null, 'No puede ser negativo'];
      return [v, ''];
    }
    function poner(clave, c, texto, caja) {
      const [v, e] = validar(c, texto);
      if (e) err[clave] = e; else delete err[clave];
      const inp = caja.querySelector('input'), m = caja.querySelector('.error');
      inp.setAttribute('aria-invalid', !!e);
      if (m) { m.textContent = e; m.hidden = !e; } else inp.title = e;
      api('poner', id, clave, v === null ? undefined : v);
      cambio();
    }
    function entrada(c, clave, nombre) {
      const inp = h('input', { type: 'text', inputmode: 'decimal', autocomplete: 'off', autocapitalize: 'off', spellcheck: 'false', enterkeyhint: 'next', 'data-clave': clave, 'aria-label': nombre, value: c.v ?? '',
        onfocus: () => setTimeout(() => { if (document.activeElement === inp) inp.select(); }, 0),
        oninput: () => { clearTimeout(td); td = setTimeout(() => poner(clave, c, inp.value, inp.closest('.caja, td')), 220); },
        onblur: () => { if (td) { clearTimeout(td); td = 0; poner(clave, c, inp.value, inp.closest('.caja, td')); } },
        onkeydown: (e) => {
          if (e.key !== 'Enter' && !((e.key === 'ArrowDown' || e.key === 'ArrowUp') && inp.closest('td'))) return;
          e.preventDefault();
          if (e.key === 'Enter') { const t = [...zForma.querySelectorAll('input[data-clave]')].filter((x) => x.offsetParent); const s = t[t.indexOf(inp) + 1]; if (s) s.focus(); else { inp.blur(); if (!ancho.matches) ir('resultado'); } } else {
            const tr = inp.closest('tr'), o = e.key === 'ArrowDown' ? tr.nextElementSibling : tr.previousElementSibling;
            o?.children[inp.closest('td').cellIndex]?.querySelector('input')?.focus();
          }
        },
        onpaste: (e) => {                                                // pegar un bloque de Excel llena la tabla
          const t = e.clipboardData.getData('text'), td0 = inp.closest('td');
          if (!td0 || !/[\t\n]/.test(t.trim())) return;
          e.preventDefault(); pegar(clave, t);
        } });
      return inp;
    }
    const signo = (c, inp) => (c.neg && c.pos !== true ? h('button.signo', { type: 'button', 'aria-label': 'Cambiar el signo', title: 'Cambiar el signo', onclick: () => { inp.value = /^\s*[-−]/.test(inp.value) ? inp.value.replace(/^\s*[-−]/, '') : '-' + inp.value; inp.dispatchEvent(new Event('input')); inp.focus(); } }, '±') : null);

    function campo(c) {
      const { etq, ayuda } = def(c);
      const ops = c.tipo === 'op' && opc(c.ops), deOp = ops && opcionDe(cfg.id, ops[c.v - 1]);
      const ay = (ayuda || deOp) && h('p.ayuda', null, [ayuda, deOp].filter(Boolean).join('. ').replace(/\.\. /g, '. '));
      if (c.tipo === 'op') {
        const fn = (i) => { api('poner', id, c.id, i + 1); refrescar(); };
        if (c.gal) return h('div.campo.gal', null, h('span.etq', null, etq), h('button.elige-sec', { type: 'button', onclick: () => galeria(c, fn) }, h('span.fig', { html: figSeccion(c.v - 1) }), h('span.nom', null, ops[c.v - 1]), h('span.cambia', null, 'Cambiar', icono('abajo'))), ay);
        if (ops.length <= 3 && ops.join('').length < 46) return h('fieldset.campo', null, h('legend.etq', null, etq), h('div.segm' + (ops.join('').length > 30 ? '.col' : ''), null, ops.map((o, i) => h('button', { type: 'button', disabled: c.no?.[i + 1], 'aria-pressed': String(i === c.v - 1), onclick: () => fn(i) }, o))), ay);
        return h('label.campo', null, h('span.etq', null, etq), h('span.sel', null, h('select', { 'data-clave': c.id, onchange: (e) => fn(+e.target.value) }, ops.map((o, i) => (c.no?.[i + 1] ? null : h('option', { selected: i === c.v - 1, value: i }, o)))), icono('abajo')), ay);
      }
      if (c.tipo === 'tabla') return tabla(c, etq, ayuda);
      const inp = entrada(c, c.id, etq);
      const e = err[c.id];
      if (e) inp.setAttribute('aria-invalid', 'true');
      const caja = h('div.campo.caja', null, h('label.etq', { html: mate(etq) + (c.opc && cfg.opcional(id) && !/opc/.test(etq) ? ' <i>opcional</i>' : ''), onclick: () => inp.focus() }), h('div.entrada', null, inp, signo(c, inp), c.us ? h('span.uni.elige', null, h('select', { 'aria-label': `Unidad de ${etq}`, onchange: (e) => { api('unidad', id, c.id, c.us[e.target.selectedIndex]); refrescar(true); } }, c.us.map((u) => h('option', { selected: u === c.u }, u))), icono('abajo', 14)) : c.u && h('span.uni', null, c.u)),
        h('div.extra', null, h('p.error', { hidden: !e, role: 'alert' }, e || ''),
          c.valores && h('button.enlace', { type: 'button', onclick: () => valores(c, etq, inp) }, 'Ver valores usuales'), ay));
      return caja;
    }
    function tabla(c, etq, ayuda) {
      const quita = !c.fijas;
      const cuerpo = h('tbody', null, c.filas.map((f, i) => h('tr', null, h('th', { scope: 'row' }, f.etq ? limpio(f.etq) : String(i + 1)),
        f.c.map((x, j) => {
          const clave = `${c.id}/${i + 1}/${x.id}`, n = `${def({ etq: c.cols[j].etq }).etq}, ${f.etq || (c.fila || 'fila') + ' ' + (i + 1)}`;
          if (x.tipo === 'op') return h('td', null, h('select', { 'aria-label': n, 'data-clave': clave, onchange: (e) => { api('poner', id, clave, e.target.selectedIndex + 1); refrescar(); } }, x.ops.map((o, k) => h('option', { selected: k === x.v - 1 }, o))));
          if (x.no) return h('td.no', { 'aria-label': n + ': no se usa' }, '–');
          const inp = entrada(x, clave, n); if (err[clave]) { inp.setAttribute('aria-invalid', 'true'); inp.title = err[clave]; }
          return h('td', null, inp, x.u && !c.cols[j].u && h('small', null, x.u));
        }),
        quita && h('td.q', null, h('button.redondo', { type: 'button', 'aria-label': `Quitar ${c.fila || 'fila'} ${i + 1}`, disabled: c.filas.length <= c.min, onclick: () => { for (const k in err) if (k.startsWith(c.id + '/')) delete err[k]; api('fila', id, c.id, 'menos', i + 1); refrescar(true); } }, icono('x', 18))))));
      return h('div.campo.tabla', null, h('span.etq', null, etq), ayuda && h('p.ayuda', null, ayuda),
        h('div.rueda', null, h('table', null, h('thead', null, h('tr', null, h('th', null, c.fijas ? c.fila : ''), c.cols.map((q) => h('th', null, h('span', { html: mate(cfg.colCorta ? q.etq : def({ etq: q.etq }).etq) }), q.u && h('small', null, q.u))), quita && h('th', null, h('span.vh', null, 'Quitar')))), cuerpo)),
        c.cols.some(quees) && h('details.que-es', null, h('summary', null, 'Qué va en cada columna'), h('dl', null, c.cols.filter(quees).map((q) => [h('dt', { html: mate(cfg.colCorta ? q.etq : def({ etq: q.etq }).etq) }), h('dd', null, quees(q))]).flat())),
        quita && c.filas.length < c.max && boton(`Agregar ${(c.fila || 'fila').toLowerCase()}`, 'mas', () => { api('fila', id, c.id, 'mas'); refrescar(true); const t = zForma.querySelectorAll(`input[data-clave^="${c.id}/${c.filas.length + 1}/"]`)[0]; if (t) t.focus(); }, 'btn suave'));
    }
    const quees = (q) => { const d = def(q), l = cfg.colCorta ? d.etq.replace(/, \S+$/, '') : ''; return [l !== q.etq && l, d.ayuda].filter(Boolean).join('. ') || (d.etq === q.etq || cfg.colCorta ? nota(q.etq) : ''); };
    const limpio = (s) => s.replace(/\s{2,}/g, ' · ');
    function pegar(clave, t) {
      const [a, f, col] = clave.split('/');
      const F = t.replace(/\r/g, '').replace(/\n+$/, '').split('\n').map((l) => l.split('\t'));
      let c = M.campos.find((x) => x.id === a);
      const j0 = c.filas[0].c.findIndex((x) => x.id === col);
      while (!c.fijas && c.filas.length < Math.min(c.max, f - 1 + F.length)) { api('fila', id, a, 'mas'); c = api('modulo', id).campos.find((x) => x.id === a); }
      let n = 0;
      F.forEach((l, i) => l.forEach((s, j) => { const q = c.filas[f - 1 + i]?.c[j0 + j]; if (!q || q.tipo === 'op') return; const [v, e] = validar(q, s); if (!e) { api('poner', id, `${a}/${+f + i}/${q.id}`, v); n++; } }));
      refrescar(true); aviso(`Se pegaron ${n} valores`);
    }
    function valores(c, etq, inp) {
      const d = dialogo({ titulo: etq, cuerpo: h('div.lista', null, c.valores.map((v) => h('button.opcion', { type: 'button', onclick: () => { d.cerrar(); inp.value = v.v; delete err[c.id]; poner(c.id, c, v.v, inp.closest('.caja')); } }, h('span', null, v.n), h('b', null, `${v.v} ${c.u || ''}`)))) });
    }
    let gal;
    const figSeccion = (i) => { gal ||= api('galeria'); return secSVG(gal[i]); };
    function galeria(c, fn) {
      figSeccion(0);
      const d = dialogo({ titulo: 'Forma de la sección', clase: 'medio', cuerpo: h('div.galeria', null, gal.map((g, i) => h('button' + (i === c.v - 1 ? '.sel' : ''), { type: 'button', onclick: () => { d.cerrar(); fn(i); } }, h('span', { html: secSVG(g) }), h('strong', null, g.nom)))) });
    }

    function formulario() {
      const G = cfg.grupos ? cfg.grupos(id, M.campos) : [{ campos: M.campos }];
      zForma.replaceChildren(...G.filter((g) => g.campos.length).map((g) => {
        const cont = h('div.campos', null, g.campos.map(campo));
        if (g.avanzado) return h('details.grupo', { open: avanz || g.campos.some((c) => err[c.id]), ontoggle: (e) => { avanz = e.target.open; } }, h('summary', null, g.nom, icono('abajo')), cont);
        return h('section.grupo', null, g.nom && h('h2', null, g.nom), cont);
      }));
    }
    function refrescar(rehacer) {
      clearTimeout(td); td = 0;
      M = api('modulo', id);
      if (cfg.conEjemplo && !firma && M.vacio && !M.ej) { api('ejemplo', id, 1); M = api('modulo', id); }      // abre con un ejemplo resuelto
      const f = huella(M.campos) + M.unidades.v + (M.traer || '');
      if (rehacer || f !== firma) {
        const a = document.activeElement?.dataset?.clave, y = scrollY;
        formulario(); acciones(); firma = f;
        if (a) zForma.querySelector(`[data-clave="${CSS.escape(a)}"]`)?.focus({ preventScroll: true });
        scrollTo(0, y);
      } else formulario();
      cambio();
    }
    function cambio() { guardar(); esquema(); clearTimeout(tr); tr = setTimeout(calcular, 30); }

    // --- dibujo de los datos
    let svg, wDib = 0;
    function esquema() {
      if (!M.dibujo) { zDib.hidden = true; return; }
      const w = Math.max(280, Math.min(400, zDib.clientWidth || 360));
      const d = api('dibujo', id, w, Math.round(w * 0.56));
      if (d.t !== 'dib') { if (!svg) zDib.hidden = d.t === 'nada'; if (d.t === 'xy') { zDib.hidden = false; zDib.replaceChildren(graficoXY(d, { alto: 220 })); } return; }
      zDib.hidden = false;
      if (!svg || wDib !== w) { svg = dibujo(d); zDib.replaceChildren(svg); wDib = w; } else dibujo(d, svg);
    }

    // --- resultado
    function calcular() {
      const t0 = performance.now();
      const r = api('calcular', id);
      if (r.interno) console.error(id, r.interno);
      if (performance.now() - t0 > 400) console.info('cálculo', id, Math.round(performance.now() - t0), 'ms');
      const cambia = ultima !== r.titular; ultima = r.titular;
      const mal = Object.values(err)[0];
      const est = mal ? 'falta' : r.estado;
      zTit.dataset.e = mini.dataset.e = est;
      const vacio = est === 'falta' && !mal && M.campos.every((c) => (c.tipo === 'tabla' ? c.filas.every((f) => f.c.every((x) => x.v === '' || x.tipo === 'op')) : c.tipo === 'op' || c.v === '' || c.v === undefined || c.def));
      const msg = mal ? `Revise un dato: ${mal.toLowerCase()}.` : r.msg;
      const T = { ok: 'Resultado', falta: vacio ? 'Escriba los datos o cargue un ejemplo' : 'Faltan datos', mal: 'Estos datos no dan solución' }[est];
      meter(zTit, h('span.que', null, T), est === 'ok' ? h('strong', { html: r.titular ? r.titular.split(/;\s+|\s{3,}/).map((x) => `<span>${mate(x)}</span>`).join('') : 'Listo' }) : h('p', { html: mate(corta(msg)) }), r.sugerir && est === 'ok' && h('p', { html: mate(r.sugerir) }));
      meter(mini, icono(est === 'ok' ? 'resultado' : est === 'mal' ? 'ojo' : 'info'), h('span', { html: est === 'ok' ? `<b>${mate(r.titular || 'Resuelto')}</b>` : esc(T) }), icono('sigue'));
      if (cambia && est === 'ok') { zTit.classList.remove('late'); void zTit.offsetWidth; zTit.classList.add('late'); }
      if (est !== 'ok') {
        const v = () => h('div.vacio', null, h('p', null, est === 'mal' ? 'Cambie los datos y el resultado aparece aquí.' : 'El resultado aparece aquí en cuanto estén los datos.'), !ancho.matches && boton('Ir a los datos', 'datos', () => ir('datos'), 'btn fuerte'));
        meter(zRes, v()); meter(zPas, v());
        return;
      }
      if (graf >= r.vistas.length) graf = 0;
      const zg = h('div.zona-graf');
      const ver = (i) => {
        graf = i;
        const w = Math.max(320, Math.min(520, zRes.clientWidth || (ancho.matches ? 520 : innerWidth - 32)));
        const d = api('vista', id, i + 1, w, Math.round(w * 0.62));
        const nom = cfg.vistas?.[r.vistas[i]] || r.vistas[i];
        zg.replaceChildren(h('div.graf-cab', null, r.vistas.length > 1 ? h('div.fichas', { role: 'group', 'aria-label': 'Gráficos' }, r.vistas.map((n, j) => h('button', { type: 'button', 'aria-pressed': String(j === i), onclick: () => ver(j) }, cfg.vistas?.[n] || n))) : h('h3', null, nom),
          h('button.redondo', { type: 'button', 'aria-label': 'Ampliar el gráfico', title: 'Ampliar', onclick: () => ampliar(nom, d) }, icono('ampliar'))), figura(d));
      };
      if (r.vistas.length) ver(graf);
      nombrar(r);
      meter(zRes, ...[r.comp.length && h('div.comps', null, r.comp.map((c) => h('div.comp.' + (c.ok === true ? 'ok' : c.ok === false ? 'mal' : 'na'), null, icono(c.ok === true ? 'bien' : c.ok === false ? 'mal' : 'info', 20), h('span', { html: mate(c.s) })))), r.vistas.length && zg, r.res.length && bloques(r.res, nota), leyenda('Qué significa cada columna', simbolos(r.res.filter((b) => b.t === 'tab'), busca))].filter(Boolean));
      meter(zPas, ...r.mem.length ? [leyenda('Qué significa cada símbolo', simbolos(r.mem, busca)), bloques(r.mem, nota)].filter(Boolean) : [h('p.vacio', null, 'Este cálculo no tiene procedimiento.')]);
    }
    const corta = (s) => { const L = s.replace(/^Falta:\s*/, '').split('; '); return s.startsWith('Falta:') ? 'Falta: ' + L.slice(0, 4).join('; ') + (L.length > 4 ? ` y ${L.length - 4} datos más.` : '') : s; };

    // --- tablas para exportar: datos, resultados, tablas, puntos de los gráficos y procedimiento
    function tablas() {
      const T = [], DAT = { nom: 'Datos', cab: ['Dato', 'Valor', 'Unidad'], filas: [], nota: 'Lo que se escribió en el formulario' };
      T.push(DAT);
      for (const c of M.campos) {
        const { etq } = def(c);
        if (c.tipo === 'tabla') T.push({ nom: etq, nota: 'Tabla de datos', cab: [c.fila || 'Fila', ...c.cols.map((q) => def({ etq: q.etq }).etq + (q.u ? ` (${q.u})` : ''))], filas: c.filas.filter((f) => f.c.some((x) => x.v !== '')).map((f, i) => [f.etq ? limpio(f.etq) : i + 1, ...f.c.map((x) => (x.tipo === 'op' ? x.ops[x.v - 1] : x.v === '' ? null : aNumero(x.v)))]) });
        else if (c.v !== '' && c.v !== undefined) DAT.filas.push(c.tipo === 'op' ? [etq, opc(c.ops)[c.v - 1], null] : [etq, aNumero(c.v), c.u || null]);
      }
      const r = api('calcular', id);
      if (r.estado !== 'ok') return Object.assign(T, { falta: 'Faltan datos para calcular: por ahora solo se exporta lo que escribió.' });
      let p = r; try { p = api('preciso', id); if (p.estado !== 'ok') p = r; } catch (e) { console.warn(e); }
      const RES = { nom: 'Resultados', cab: ['Parte', 'Resultado', 'Valor', 'Unidad', 'Descripción'], filas: [], nota: 'Valores calculados' };
      T.push(RES);
      const ya = new Set();
      const recorre = (A, B, de) => {
        let parte = info.nom;
        A.forEach((b, i) => {
          const q = B[i]?.t === b.t ? B[i] : b;
          if (b.t === 'h') parte = b.s;
          else if (b.t === 'd' && de === 'res') RES.filas.push([parte, b.k, ...valorYUnidad(q.v), b.n || null]);
          else if (b.t === 'tab') {
            const k = JSON.stringify([b.cab, b.filas]); if (ya.has(k)) return; ya.add(k);
            T.push({ nom: parte, nota: de === 'res' ? 'Tabla de resultados' : 'Tabla del procedimiento', cab: b.cab.map((c, j) => c || (j ? `Columna ${j + 1}` : 'Fila')), filas: b.filas.map((f, y) => b.cab.map((_, j) => { const v = aNumero(q.filas[y]?.[j]); return typeof v === 'number' ? v : aNumero(f[j] ?? null); })) });
          }
        });
      };
      recorre(r.res, p.res, 'res');
      if (r.comp.length) T.push({ nom: 'Revisiones', nota: 'Comprobaciones del cálculo', cab: ['Revisión', 'Cumple'], filas: r.comp.map((c) => [c.s, c.ok === true ? 'Sí' : c.ok === false ? 'No' : 'Informativo']) });
      recorre(r.mem, p.mem, 'mem');
      r.vistas.forEach((n, i) => {
        const d = api('vista', id, i + 1, 480, 300), nom = cfg.vistas?.[n] || n;
        if (d.t !== 'xy') return;
        const F = []; d.s.forEach((s, k) => s.x.forEach((x, j) => { if (typeof x === 'number' && typeof s.y[j] === 'number') F.push([s.nom || (d.s.length > 1 ? `Serie ${k + 1}` : nom), x, s.y[j]]); }));
        T.push({ nom: `Gráfico ${nom}`, nota: 'Puntos con que se traza el gráfico', cab: ['Serie', d.ex || 'x', d.ey || 'y'], filas: F });
      });
      const PAS = r.mem.filter((b) => b.t !== 'tab').map((b) => (b.t === 'h' ? [b.s, null, null, null] : b.t === 'ec' ? [null, [b.nom, b.f].filter(Boolean).join(' = '), b.s ?? null, b.v ?? null] : b.t === 'form' ? [null, b.s, null, null] : b.t === 'sus' ? [null, null, b.s, null] : [b.s ?? null, null, null, null]));
      T.push({ nom: 'Procedimiento', nota: 'Fórmulas y sustituciones del paso a paso', cab: ['Paso', 'Fórmula', 'Sustitución', 'Resultado'], filas: PAS });
      return T;
    }
    const nodo = (v) => (typeof v === 'string' ? v.replace(/nudo/g, 'nodo').replace(/Nudo/g, 'Nodo') : v);
    function sacar() { exportar({ app: cfg.nombre, titulo: info.nom, archivo: `${cfg.archivo || cfg.id}-${llano(info.nom).replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '')}`, unidades: M.unidades.ops[M.unidades.v - 1], tablas: () => { const T = tablas(); return Object.assign(T.map((t) => ({ nom: nodo(t.nom), nota: t.nota, cab: t.cab.map(nodo), filas: t.filas.map((f) => f.map(nodo)) })), { falta: T.falta }); } }); }

    // --- memoria para imprimir
    function imprimir() {
      const r = api('calcular', id);
      if (r.estado !== 'ok') return aviso('Complete los datos para imprimir la memoria de cálculo');
      nombrar(r);
      const D = [];
      const dl = [];
      for (const c of M.campos) {
        const { etq } = def(c);
        if (c.tipo === 'tabla') D.push({ t: 'p', s: etq }, { t: 'tab', cab: ['', ...c.cols.map((q) => def({ etq: q.etq }).etq + (q.u ? ` (${q.u})` : ''))], filas: c.filas.filter((f) => f.c.some((x) => x.v !== '')).map((f, i) => [f.etq ? limpio(f.etq) : String(i + 1), ...f.c.map((x) => (x.tipo === 'op' ? x.ops[x.v - 1] : x.v))]) });
        else if (c.v !== '') dl.push({ t: 'd', k: etq, v: c.tipo === 'op' ? opc(c.ops)[c.v - 1] : `${c.v} ${c.u || ''}` });
      }
      const G = r.vistas.map((n, i) => { const d = api('vista', id, i + 1, 480, 300); const f = figura(d); if (f.retrazar) f.retrazar(640); return h('figure', null, h('figcaption', null, cfg.vistas?.[n] || n), f); });
      const hoja = h('div.hoja-imp', null, h('h1', null, info.nom), h('p', null, `${cfg.nombre}. ${new Date().toLocaleDateString('es-CR', { dateStyle: 'long' })}. Unidades: ${M.unidades.ops[M.unidades.v - 1]}`),
        h('h2', null, 'Datos'), bloques([...dl, ...D]), h('h2', null, 'Resultado'), h('p.gordo', { html: mate(r.titular || '') }), bloques([...r.res, ...r.comp.map((c) => ({ t: c.ok ? 'ok' : c.ok === false ? 'mal' : 'na', s: c.s }))], nota), G.length && h('h2', null, 'Gráficos'), h('div.figs', null, G),
        h('h2', null, 'Paso a paso'), bloques(r.mem, nota), h('h2', null, 'Símbolos'), ((d) => { if (d) d.open = true; return d; })(leyenda('Símbolos', simbolos([...r.res, ...r.mem], busca))), h('p.firma', null, 'App elaborada por Adrián Castro Ramírez. Herramienta de estudio.'));
      document.querySelector('.hoja-imp')?.remove();
      document.body.append(hoja);
      setTimeout(() => print(), 60);
    }
    const alAncho = () => { if (ancho.matches && vista === 'datos') ir('datos'); esquema(); };
    ancho.addEventListener('change', alAncho);
    refrescar(true);
    return () => { clearTimeout(tr); if (td) { clearTimeout(td); } ancho.removeEventListener('change', alAncho); };
  }

  // ------------------------------------------------------------ rutas
  let salir;
  function ruta() {
    if (document.activeElement && document.activeElement !== document.body) document.activeElement.blur();
    if (salir) salir(); salir = null;
    document.querySelectorAll('.velo').forEach((v) => v.remove());
    const id = location.hash.slice(1);
    if (NOM[id]) salir = modulo(id); else inicio();
  }
  addEventListener('hashchange', ruta);
  addEventListener('afterprint', () => document.querySelector('.hoja-imp')?.remove());
  ruta();
  window.APP = api;                                                      // para las pruebas
}

// contorno de una sección de canal con agua
function secSVG(g) {
  let x0 = Infinity, x1 = -Infinity, y1 = 0;
  for (let i = 0; i < g.p.length; i += 2) { x0 = Math.min(x0, g.p[i]); x1 = Math.max(x1, g.p[i]); y1 = Math.max(y1, g.p[i + 1]); }
  const W = 120, H = 74, kx = Math.min((W - 20) / (x1 - x0), (H - 14) / y1 * (g.p.length === 16 ? 3 : 1)), ky = Math.min(kx, (H - 14) / y1), ox = (W - kx * (x1 - x0)) / 2 - kx * x0, oy = H - 7;
  const P = (p) => { let s = ''; for (let i = 0; i < p.length; i += 2) s += `${(ox + kx * p[i]).toFixed(1)},${(oy - ky * p[i + 1]).toFixed(1)} `; return s; };
  return `<svg viewBox="0 0 ${W} ${H}" aria-hidden="true"><polygon points="${P(g.agua)}" fill="var(--acento-2)"/><poly${g.cerrada ? 'gon' : 'line'} points="${P(g.p)}" fill="none" stroke="var(--tinta)" stroke-width="3" stroke-linejoin="round" stroke-linecap="round"/></svg>`;
}
