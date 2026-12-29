// mesa.js - Comparar la teoría con lo medido en el ensayo de mesa vibratoria (Proyecto de Dinámica). Los cálculos los hace el motor
// (fuente/modal3d-mesa.lua); la lectura de los archivos, mesa-datos.js. Lo que escribe el estudiante se queda en su navegador.
import { h, meter, icono, boton, aviso, dialogo, leerNum, num, memoria } from '../comun/ui.js';
import { graficoXY } from '../comun/grafico.js';
import { leerRegistro, parecidoMesa, preparar, comparar, correlacion, pico, leerForzada, anchoBanda, decremento } from './mesa-datos.js';

const TEO = '#2f6fd6', MED = '#c0262d';
const PEST = [['prop', 'Propiedades'], ['forz', 'Vibración forzada'], ['sismo', 'Sismo'], ['req', 'Requisitos']];
const pct = (v) => (Math.abs(v) < 0.005 ? '0 %' : pct0(v));
const pct0 = (v) => (v === null || !Number.isFinite(v) ? '—' : `${v > 0 ? '+' : ''}${num(v, 3)} %`);
const dif = (t, m) => (m ? 100 * (t - m) / m : null);
const tabla = (cab, filas) => h('div.rueda', { tabindex: '0', role: 'group', 'aria-label': 'Tabla' }, h('table', null, h('thead', null, h('tr', null, cab.map((c) => h('th', null, c)))), h('tbody', null, filas.map((f) => h('tr', null, f.map((c) => h('td', null, c)))))));
const resumen = (t) => h('summary', null, h('span', null, t), icono('abajo'));
const nota = (t) => h('p.nota-l', null, t);

export function conectarMesa() {
  let cx = null, pest = 'prop';
  const registros = {};                                 // el archivo cargado de cada edificio, solo mientras la página está abierta

  function abrir() {
    if (!cx) return;
    let T;
    try { T = cx.api('mesa_teoria'); } catch (e) { return sinModelo(String(e.message || e)); }
    const clave = `modal3d:mesa:${T.tipo}`, st = { xi1: '2', xi2: '2', teo: '3d', ...memoria.leer(clave) };
    const guarda = () => memoria.poner(clave, st);
    const val = (k) => { const v = leerNum(st[k] ?? ''); return v !== null && v > 0 ? v : null; };
    const xis = () => [1, 2].map((k) => { const v = leerNum(st['xi' + k] ?? ''); return v !== null && v >= 0 && v < 100 ? v / 100 : 0.02; });
    const zona = h('div.ensayo'), tira = h('div.pest', { role: 'group', 'aria-label': 'Partes de la comparación' }, PEST.map(([id, n]) => h('button', { type: 'button', onclick: () => ir(id) }, n)));
    const d = dialogo({ titulo: `Teoría y medición: edificio ${T.tipo === 1 ? 'esbelto' : 'chato'}`, clase: 'grande', cuerpo: h('div', null, tira, zona) });
    const dos = T.niv.length === 2;
    const frec = () => T.modos.slice(0, 2).map((q) => q.f);

    // ---------------------------------------------------------------- piezas
    function campo(k, etq, ayuda, alCambiar, op = {}) {
      const id = 'mesa-' + k;
      let r;
      const e = h('input', { id, type: 'text', inputmode: 'decimal', autocomplete: 'off', value: st[k] ?? '', placeholder: op.ej || '', oninput: () => { st[k] = e.value; guarda(); clearTimeout(r); r = setTimeout(alCambiar, 250); }, onfocus: () => e.select() });
      return h('div.fcampo', null, h('span', null, h('label', { for: id }, etq)), e, h('small.ayuda', null, ayuda || ''));
    }
    const lista = (etq, ops, sel, fn, ayuda) => h('label.fcampo', null, h('span', null, etq), h('select', { onchange: (e) => fn(e.target.value) }, ops.map(([v, t]) => h('option', { value: String(v), selected: String(v) === String(sel) }, t))), h('small.ayuda', null, ayuda || ''));
    // masas y resortes con lo medido
    function retro() {
      if (!dos) return null;
      const m = [1, 2].map((k) => val('m' + k) || T.niv[k - 1].M), f1 = val('f1'), f2 = val('f2');
      if (!f1) return { m };
      try {
        const r = cx.api('mesa_retro', m[0], m[1], f1, f2 || undefined);
        const L = r.pares.length ? r.pares : [{ k1: r.k, k2: r.k, igual: true }];
        const par = L[Math.min(L.length - 1, st.par || 0)];
        return { m, r, L, par, c: cx.api('mesa_corte', m[0], m[1], par.k1, par.k2), f2 };
      } catch (e) { return { m, mal: String(e.message || e) }; }
    }
    // modos de la teoría elegida, con el amortiguamiento de cada uno
    function modos() {
      const R = st.teo === 'mr' ? retro() : null, L = R?.c ? R.c.modos : T.modos, x = xis();
      return L.map((q, i) => ({ f: q.f, c: q.c[q.c.length - 1], xi: x[Math.min(i, 1)] }));
    }
    function eligeTeoria(fn) {
      const hay = !!retro()?.c;
      if (!hay) st.teo = '3d';
      return lista('Teoría que se compara', [['3d', 'Edificio dibujado en 3D'], ...(hay ? [['mr', 'Dos masas y dos resortes (k₁ y k₂)']] : [])], st.teo, (v) => { st.teo = v; guarda(); fn(); }, hay ? 'k₁ y k₂ salen de las frecuencias que midió' : 'Con f₁ medida se agrega el modelo de dos masas y dos resortes');
    }

    // ---------------------------------------------------------------- frecuencias, amortiguamiento y rigideces
    function propiedades() {
      const z1 = h('div'), z2 = h('div'), z3 = h('div');
      function pinta() {
        const R = retro(), t = frec(), m = [val('f1'), val('f2')], filas = [];
        t.forEach((f, i) => filas.push([`f${'₁₂'[i]} (Hz)`, num(f), ...(R?.c ? [num(R.c.modos[i]?.f)] : []), num(m[i]), pct(dif(f, m[i]))], [`T${'₁₂'[i]} (s)`, num(1 / f), ...(R?.c ? [num(1 / R.c.modos[i]?.f)] : []), m[i] ? num(1 / m[i]) : '—', pct(m[i] ? dif(1 / f, 1 / m[i]) : null)]));
        meter(z1, tabla(['', 'Edificio en 3D', ...(R?.c ? ['Masas y resortes'] : []), 'Medido', 'Diferencia del 3D'], filas));
        if (m[0] && Math.abs(t[0] / m[0] - 1) > 0.002) {
          const k = (m[0] / t[0]) ** 2;
          z1.append(h('div.mesa-ac', null, h('p', null, `El modelo usa E = ${num(T.E, 3)} GPa. Con E = ${num(T.E * k, 3)} GPa su primera frecuencia sería la medida. Ese E también recoge lo que el modelo no tiene, como uniones que ceden.`), boton(`Usar E = ${num(T.E * k, 3)} GPa`, 'bien', () => ajusta(k), 'btn')));
        }
        formas(z2, R); resortes(z3, R);
      }
      const zd = h('p.mesa-res', { 'aria-live': 'polite' });
      const dec = () => { const a = val('p1'), b = val('pn'), n = val('nc'), x = decremento(a, b, n); meter(zd, x === null ? 'Escriba los dos picos (el primero, mayor) y cuántos ciclos hay entre ellos.' : [`ξ = ${num(100 * x, 3)} %`, boton('Usar como ξ₁', 'bien', () => { st.xi1 = String(+(100 * x).toPrecision(3)); guarda(); muestra(); }, 'btn')]); };
      dec();
      meter(zona, h('p', null, 'Escriba lo que midió en el ensayo de vibración libre o forzada. La teoría sale del edificio que tiene dibujado.'),
        h('div.fcampos', null, campo('f1', 'f₁ medida (Hz)', 'Primera frecuencia natural: ciclos por segundo', pinta), campo('f2', 'f₂ medida (Hz)', 'Segunda frecuencia natural; déjela vacía si no la midió', pinta),
          campo('xi1', 'ξ₁, amortiguamiento del modo 1 (%)', 'Parte del amortiguamiento crítico; 2 % mientras no lo mida', pinta), campo('xi2', 'ξ₂, amortiguamiento del modo 2 (%)', 'Si no lo midió, deje el mismo del modo 1', pinta)),
        h('details.mas', null, resumen('Calcular ξ₁ con la vibración libre'), h('div.mesa-sec', null, h('div.fcampos', null, campo('p1', 'Primer pico', 'Amplitud de un pico, en cualquier unidad', dec), campo('pn', 'Pico posterior', 'Amplitud varios ciclos después, en la misma unidad', dec), campo('nc', 'Ciclos entre los dos', 'Decremento logarítmico: δ = ln(primero / posterior) / ciclos', dec)), zd)),
        z1, z2, z3);
      pinta();
    }
    function ajusta(k) {
      const va = () => { if (!cx.hacer('mesa_E', k)) return; T = cx.api('mesa_teoria'); aviso('Se cambió E en el modelo. Puede volver con Deshacer.'); muestra(); };
      if (cx.bloqueado(va)) return;
      va();
    }
    function formas(z, R) {
      const C = [TEO, '#a34700'], alto = [0, ...T.niv.map((p) => 100 * p.z)], S = [];
      const forma = (c) => { const u = c[c.length - 1]; return [0, ...c.map((v) => v / u)]; };
      T.modos.slice(0, 2).forEach((q, i) => S.push({ x: forma(q.c), y: alto, c: C[i], nom: `Modo ${i + 1}, 3D`, pts: true }));
      R?.c?.modos.forEach((q, i) => S.push({ x: forma(q.c), y: alto, c: C[i], nom: `Modo ${i + 1}, masas y resortes`, raya: true }));
      meter(z, h('h3', null, 'Formas de los modos'), nota('Cuánto se mueve cada piso si el techo se mueve 1. Compárelas con el video del ensayo en resonancia.'), graficoXY({ s: S, ex: 'Forma del modo (techo = 1)', ey: 'Altura (cm)', ux: '', y0: 0 }, { alto: 280 }));
    }
    function resortes(z, R) {
      meter(z, h('h3', null, 'Rigideces k₁ y k₂ a partir de lo medido'));
      if (!dos) return z.append(nota('Este cálculo es para edificios de dos pisos.'));
      const pie = h('div');
      const caja = h('div.fcampos', null, campo('m1', 'Masa del piso 1 (kg)', `Vacía: ${num(T.niv[0].M, 3)} kg, la del modelo`, rehace), campo('m2', 'Masa del piso 2 (kg)', `Vacía: ${num(T.niv[1].M, 3)} kg, la del modelo`, rehace));
      z.append(nota('El edificio como dos masas unidas por dos resortes: k₁ es la rigidez lateral del primer nivel y k₂ la del segundo.'), caja, pie);
      function rehace() { const q = retro(); cuerpo(q); }
      function cuerpo(q) {
        if (q.mal) return meter(pie, h('p.falta', null, q.mal));
        if (!q.r) return meter(pie, nota('Escriba arriba f₁ medida para calcularlas.'));
        const M = q.m, k = q.par, L = [];
        if (q.f2 && q.par.igual) L.push(h('p.mesa-ojo', null, `Con esas masas, un edificio de dos resortes necesita f₂/f₁ de al menos ${num(q.r.min, 4)}, y usted midió ${num(q.f2 / val('f1'), 4)}. No hay k₁ y k₂ que den las dos frecuencias; abajo se usa k₁ = k₂ con f₁. Revise f₂: pudo tomar una de otro modo.`));
        else if (q.par.igual) L.push(nota('Solo con f₁ se supone k₁ = k₂. Si las masas son iguales, ω₁² = 0.382·k/m. Con f₂ se calcula cada una.'));
        else L.push(nota('Dos pares dan las mismas frecuencias. Elija el que concuerde con su edificio: niveles y columnas iguales piden k₁ y k₂ parecidas.'), h('div.segm.mesa-par', { role: 'group', 'aria-label': 'Par de rigideces' }, q.L.map((p, i) => h('button', { type: 'button', 'aria-pressed': p === k, onclick: () => { st.par = i; guarda(); propiedades(); } }, `k₁ = ${num(p.k1)}, k₂ = ${num(p.k2)}`))));
        L.push(h('div.valores', null, h('div', null, h('span.k', null, 'k₁, primer nivel'), h('span.v', null, `${num(k.k1)} N/m`)), h('div', null, h('span.k', null, 'k₂, segundo nivel'), h('span.v', null, `${num(k.k2)} N/m`))),
          h('details.mas', null, resumen('Matrices y ecuaciones'), h('div.mesa-sec', null, h('p', null, 'Masa M (kg)'), tabla(['', 'Piso 1', 'Piso 2'], [['Piso 1', num(M[0]), '0'], ['Piso 2', '0', num(M[1])]]), h('p', null, 'Rigidez K (N/m)'), tabla(['', 'Piso 1', 'Piso 2'], [['Piso 1', num(k.k1 + k.k2), num(-k.k2)], ['Piso 2', num(-k.k2), num(k.k2)]]),
            h('p', null, 'Las frecuencias salen de det(K − ω²·M) = 0, con ω = 2π·f. De ahí ω₁² + ω₂² = (k₁ + k₂)/m₁ + k₂/m₂ y ω₁²·ω₂² = k₁·k₂/(m₁·m₂).'), tabla(['', 'Modo 1', 'Modo 2'], [['Frecuencia f (Hz)', ...q.c.modos.map((x) => num(x.f))], ['Aporte al techo, Γφ', ...q.c.modos.map((x) => num(x.c[1]))], ['Masa efectiva', ...q.c.modos.map((x) => `${num(100 * x.pm, 3)} %`)]]))));
        meter(pie, L);
      }
      cuerpo(R);
    }

    // ---------------------------------------------------------------- transmisibilidad
    function forzada() {
      const z = h('div');
      const area = h('textarea.mesa-area', { rows: '7', spellcheck: 'false', 'aria-label': 'Tabla de la vibración forzada', placeholder: 'frecuencia   mesa   techo', oninput: () => { st.forz = area.value; guarda(); clearTimeout(area.r); area.r = setTimeout(pinta, 300); } });
      area.value = st.forz || '';
      function pinta() {
        let F = { pts: [], malas: 0 }, mal;
        try { F = leerForzada(st.forz || ''); } catch (e) { mal = e.message; }
        const L = modos(), top = Math.max(1.25 * (L[1]?.f || 2 * L[0].f), ...F.pts.map((p) => 1.05 * p.f)), C = cx.api('mesa_tr', L, 0, top);
        const S = [{ x: C.x, y: C.y, c: TEO, nom: 'Teoría' }], out = [];
        if (F.pts.length) S.push({ x: F.pts.map((p) => p.f), y: F.pts.map((p) => p.tr), c: MED, nom: 'Medido', linea: false, pts: true });
        if (mal) out.push(h('p.falta', null, mal));
        else if (F.malas) out.push(h('p.mesa-ojo', null, `${F.malas} ${F.malas === 1 ? 'fila no se entendió' : 'filas no se entendieron'} y no se ${F.malas === 1 ? 'usó' : 'usaron'}.`));
        out.push(graficoXY({ s: S, ex: 'Frecuencia de la mesa (Hz)', ey: 'Transmisibilidad TR', uy: '', x0: 0, y0: 0 }, { alto: 340 }));
        if (F.pts.length) {
          const corte = (L[0].f + (L[1]?.f || 3 * L[0].f)) / 2, b = anchoBanda(F.pts, corte), Q = cx.api('mesa_tr_en', L, F.pts.map((p) => p.f)), q = cx.api('mesa_tr_en', L, [L[0].f])[0];
          if (b) out.push(h('div.valores', null, h('div', null, h('span.k', null, 'Primer pico medido'), h('span.v', null, `TR = ${num(b.tr, 3)} a ${num(b.f)} Hz`)), h('div', null, h('span.k', null, 'Primer pico de la teoría'), h('span.v', null, `TR = ${num(q, 3)} a ${num(L[0].f)} Hz`)),
            b.xi && h('div', null, h('span.k', null, 'ξ₁ por ancho de banda'), h('span.v', null, `${num(100 * b.xi, 3)} %`), h('span.n', null, `(${num(b.fb)} − ${num(b.fa)}) / (2 · ${num(b.f)}), con las frecuencias donde la curva baja a 0.707 del pico. Necesita varios puntos cerca del pico.`))));
          out.push(h('details.mas', null, resumen('Comparación punto por punto'), h('div.mesa-sec', null, tabla(['f (Hz)', 'TR teoría', 'TR medida', 'Diferencia'], F.pts.map((p, i) => [num(p.f), num(Q[i], 3), num(p.tr, 3), pct(dif(Q[i], p.tr))])))));
        }
        meter(z, out);
      }
      meter(zona, h('p', null, 'La transmisibilidad TR es la amplitud del techo entre la amplitud de la mesa, las dos medidas desde un punto fijo. Lejos de la resonancia vale cerca de 1.'),
        h('div.fcampos', null, eligeTeoria(pinta), h('div.fcampo', null, h('span', null, 'Amortiguamiento usado'), h('p.mesa-dato', null, `ξ₁ = ${num(100 * xis()[0], 3)} %, ξ₂ = ${num(100 * xis()[1], 3)} %`), h('small.ayuda', null, 'Se cambia en Propiedades'))),
        h('label.mesa-pega', null, h('span', null, 'Mediciones: una fila por frecuencia, con la frecuencia (Hz), la amplitud de la mesa y la del techo'), area, h('small.ayuda', null, 'Puede pegarlas desde Excel. Las dos amplitudes van en la misma unidad; con solo dos columnas, la segunda se toma como TR.')), z);
      pinta();
    }

    // ---------------------------------------------------------------- sismo
    function sismo() {
      const q = registros[T.tipo];
      const sube = () => { const i = h('input', { type: 'file', accept: '.txt,.csv,.dat,.tsv,text/plain', style: 'display:none', onchange: async () => { const f = i.files[0]; i.remove(); if (!f) return; try { cargar(f.name, await f.text()); } catch (e) { aviso(e.message); } } }); document.body.append(i); i.click(); };
      if (!q) {
        return meter(zona, h('p', null, 'Cargue el archivo de texto que da el laboratorio para un sismo. Con la aceleración medida en la mesa se calcula cómo debía moverse el techo, y se dibuja junto con lo que se movió de verdad.'), boton('Cargar archivo del ensayo', 'abrir', sube, 'btn fuerte'),
          nota('La primera columna debe ser el tiempo en segundos. También hacen falta el desplazamiento de la mesa, el del techo y la aceleración de la mesa. El archivo se lee en su propio equipo: no se envía a ningún lado.'));
      }
      const { R, c } = q, z = h('div'), cols = R.cols.map((_, j) => [j, `Columna ${j + 1}${R.nombres?.[j] ? ` (${R.nombres[j]})` : ''}`]).slice(1);
      const pon = (k, v) => { c[k] = v; if (k === 'mesa' || k === 'ul') q.P = null; if (k === 'mesa' || k === 'techo') c.inv = correlacion(R.cols[c.mesa], R.cols[c.techo]) < -0.3; sismo(); };
      const inv = h('input', { type: 'checkbox', checked: !!c.inv, onchange: () => { c.inv = inv.checked; pinta(); } });
      const t0 = h('input', { id: 'mesa-t0', type: 'text', inputmode: 'decimal', value: String(q.a), oninput: () => ventana() }), t1 = h('input', { id: 'mesa-t1', type: 'text', inputmode: 'decimal', value: String(q.b), oninput: () => ventana() });
      function ventana() { const a = leerNum(t0.value), b = leerNum(t1.value); if (a === null || b === null || a < 0 || b - a < 5 * R.dt) return; q.a = a; q.b = Math.min(b, +R.dur.toFixed(3)); clearTimeout(q.r); q.r = setTimeout(pinta, 300); }
      function pinta() {
        const D = preparar(R, c), S = cx.api('mesa_sismo', modos(), D.ag, R.dt), ac = q.ver === 'a' && D.at;
        const teo = ac ? S.a : S.u, med = ac ? D.at : D.rel, i0 = Math.max(0, Math.round(q.a / R.dt)), i1 = Math.min(R.n, Math.round(q.b / R.dt) + 1), C = comparar(teo, med, R.dt, i0, i1), u = ac ? 'g' : 'mm';
        const x = R.t.slice(i0, i1), out = avisos();
        out.push(graficoXY({ s: [{ x, y: med.slice(i0, i1), c: MED, nom: 'Medido' }, { x, y: teo.slice(i0, i1), c: TEO, nom: 'Teoría' }], ex: 'Tiempo (s)', ey: ac ? 'Aceleración del techo (g)' : 'Desplazamiento del techo respecto a la mesa (mm)' }, { alto: 340 }),
          tabla(['', 'Teoría', 'Medido', 'Diferencia'], [[`Máximo (${u})`, num(C.teo), num(C.med), pct(C.dif)], ['Cuándo ocurre (s)', num(C.tteo), num(C.tmed), `${num(C.tteo - C.tmed, 3)} s`]]),
          h('div.valores', null, h('div', null, h('span.k', null, 'Parecido entre las curvas (correlación)'), h('span.v', null, num(C.r, 3)), h('span.n', null, C.r > 0.85 ? 'Cerca de 1: suben y bajan casi juntas.' : C.r > 0.5 ? 'Se parecen a ratos. Revise que la f₁ de la teoría sea la medida: con 2 % de diferencia las curvas ya se separan.' : 'Casi no coinciden. Revise las columnas, el signo del techo y que la f₁ de la teoría sea la medida: con 2 % de diferencia las curvas ya se separan.'))),
          nota('La teoría supone que el edificio no se daña y que su rigidez no cambia. Si las columnas se agrietaron, se soltó una unión o hubo colapso, la medición se aparta desde ese momento.'));
        meter(z, out);
      }
      function avisos() {
        const L = [], P = q.P ||= parecidoMesa(R.cols, c.mesa, R.dt, { mm: 1, cm: 10, m: 1000 }[c.ul]), yo = P[c.ag];
        let mejor = null; P.forEach((p, j) => { if (p && j !== c.techo && (mejor === null || p.r > P[mejor].r)) mejor = j; });
        if (mejor !== null && mejor !== c.ag && P[mejor].r > 0.6 && P[mejor].r > (yo?.r || 0) + 0.2) L.push(h('div.mesa-ojo', null, h('p', null, `La columna ${c.ag + 1} no parece la aceleración de la mesa. La columna ${mejor + 1} sí concuerda con el movimiento de la mesa (su segunda derivada).`), boton(`Usar la columna ${mejor + 1}`, 'bien', () => { c.ua = P[mejor].u; pon('ag', mejor); }, 'btn')));
        else if (yo && yo.r > 0.6 && yo.u !== c.ua) L.push(h('div.mesa-ojo', null, h('p', null, `Por el tamaño de los valores, la aceleración parece estar en ${yo.u}, no en ${c.ua}.`), boton(`Usar ${yo.u}`, 'bien', () => pon('ua', yo.u), 'btn')));
        if (R.malas) L.push(h('p.mesa-ojo', null, `${R.malas} ${R.malas === 1 ? 'fila del archivo no se entendió' : 'filas del archivo no se entendieron'}.`));
        return L;
      }
      const anima = () => {
        const D = preparar(R, c), i0 = Math.max(0, Math.round(q.a / R.dt)), i1 = Math.min(R.n, Math.round(q.b / R.dt) + 1);
        d.cerrar(); cx.hacer('mesa_anima', D.ag.slice(i0, i1), R.dt, xis()[0], q.nom);
      };
      meter(zona, h('div.mesa-arch', null, h('span', null, h('b', null, q.nom), ` ${R.n} filas cada ${num(R.dt, 3)} s, ${num(R.dur, 3)} s en total`), boton('Cambiar archivo', 'abrir', sube, 'btn')),
        h('details.mas', { open: q.ab, ontoggle: (e) => { q.ab = e.currentTarget.open; } }, resumen('Qué hay en cada columna'), h('div.mesa-sec', null, h('div.fcampos', null,
          lista('Desplazamiento de la mesa', cols, c.mesa, (v) => pon('mesa', +v)), lista('Desplazamiento del techo', cols, c.techo, (v) => pon('techo', +v)), lista('Unidad de los desplazamientos', ['mm', 'cm', 'm'].map((v) => [v, v]), c.ul, (v) => pon('ul', v)),
          lista('Aceleración de la mesa', cols, c.ag, (v) => pon('ag', +v)), lista('Aceleración del techo', [[0, 'No la tengo'], ...cols], c.at, (v) => pon('at', +v)), lista('Unidad de las aceleraciones', [['g', 'g (9.81 m/s²)'], ['m/s²', 'm/s²']], c.ua, (v) => pon('ua', v))),
          h('label.check', null, inv, 'Invertir el signo del desplazamiento del techo'), nota('Se marca solo cuando el techo parece ir al revés que la mesa, que pasa si su sensor apunta hacia el otro lado. A todas las columnas se les resta su valor en reposo, el promedio del primer segundo.'))),
        h('div.fcampos', null, eligeTeoria(pinta), lista('Qué se compara', [['u', 'Desplazamiento respecto a la mesa'], ...(c.at ? [['a', 'Aceleración del techo']] : [])], q.ver, (v) => { q.ver = v; pinta(); }, `Con ξ₁ = ${num(100 * xis()[0], 3)} % y ξ₂ = ${num(100 * xis()[1], 3)} %, de Propiedades`),
          h('div.fcampo', null, h('span', null, h('label', { for: 'mesa-t0' }, 'Desde (s)')), t0), h('div.fcampo', null, h('span', null, h('label', { for: 'mesa-t1' }, 'Hasta (s)')), t1)),
        h('div.fila', null, boton('Parte más fuerte', 'sismo', () => { fuerte(); sismo(); }, 'btn'), boton('Todo el registro', 'ajustar', () => { q.a = 0; q.b = +R.dur.toFixed(2); sismo(); }, 'btn')),
        z, h('div.mesa-ac', null, h('p', null, 'También puede ver moverse el edificio dibujado con la aceleración de la mesa en ese lapso.'), boton('Ver el movimiento en 3D', 'onda', anima, 'btn')));
      pinta();
    }
    // el lapso se abre en la parte más fuerte: 12 s desde que el techo pasa de la quinta parte de su máximo
    function fuerte() {
      const q = registros[T.tipo], x = preparar(q.R, q.c).rel, p = pico(x).v, i = x.findIndex((v) => Math.abs(v) > p / 5);
      q.a = Math.max(0, Math.floor(i * q.R.dt - 1)); q.b = Math.min(+q.R.dur.toFixed(2), q.a + 12);
    }
    function cargar(nom, txt) {
      const R = leerRegistro(txt), n = R.cols.length, siete = n >= 7;    // formato del laboratorio: tiempo, tres láseres y tres acelerómetros
      const c = { mesa: 1, techo: siete && T.tipo === 2 ? 3 : 2, ag: siete ? 4 : n - 1, at: siete ? (T.tipo === 2 ? 6 : 5) : 0, ul: 'mm', ua: 'g' };
      c.inv = correlacion(R.cols[c.mesa], R.cols[c.techo]) < -0.3;
      registros[T.tipo] = { nom, R, c, a: 0, b: +R.dur.toFixed(2), ver: 'u', ab: !siete };
      fuerte();
      sismo();
    }

    // ---------------------------------------------------------------- requisitos del enunciado
    function requisitos() {
      meter(zona, h('p', null, `Requisitos del proyecto para el edificio ${T.tipo === 1 ? 'esbelto' : 'chato'}, medidos en el modelo que tiene abierto.`), h('div.bloques', null, T.rev.map((q) => h('div.comp.' + (q.ok ? 'ok' : 'mal'), null, icono(q.ok ? 'bien' : 'mal', 20), h('span', null, q.s)))),
        nota('La separación entre los dos edificios, de al menos 9 cm, no se puede revisar aquí porque cada edificio va en su propio modelo. Confirme siempre con el enunciado de su curso.'));
    }

    const VISTAS = { prop: propiedades, forz: forzada, sismo, req: requisitos };
    function muestra() { try { VISTAS[pest](); } catch (e) { console.error(e); meter(zona, h('p.falta', null, String(e.message || e).replace(/nudo/g, 'nodo'))); } }
    function ir(id) { pest = id; [...tira.children].forEach((b, i) => { const si = PEST[i][0] === id; b.setAttribute('aria-pressed', si); if (si) b.scrollIntoView({ block: 'nearest', inline: 'center' }); }); muestra(); d.caja.querySelector('.dlg-cuerpo').scrollTo(0, 0); }
    ir(pest);
  }

  function sinModelo(msg) {
    const P = cx.api('inicio').plantillas, L = P.map((n, i) => [n, i + 1]).filter(([n]) => n.startsWith('Proyecto de Dinámica: '));
    const d = dialogo({ titulo: 'Comparar teoría y medición', cuerpo: h('div', null, h('p', null, msg.replace(/nudo/g, 'nodo')), h('div.acts', null, L.map(([n, i]) => h('button', { type: 'button', onclick: () => { d.cerrar(); cx.hacer('plantilla', i); } }, icono('barra'), n.split(': ')[1])))) });
  }
  return { abrir, alIniciar: (c) => { cx = c; } };
}
