// exportar.js - Exportar datos y resultados a Excel (.xlsx), CSV o portapapeles, sin bibliotecas ni servidor.
// Una tabla es { nom, cab: [texto], filas: [[número | texto | null]], nota }. Los números van completos, no como texto.
import { h, meter, icono, boton, dialogo, bajar, memoria } from './ui.js';

const enc = new TextEncoder();
const xml = (s) => String(s).replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\ufffe\uffff]/g, '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const NUMERO = /^[-−]?\d+(\.\d+)?(e[+-]?\d+)?$/i;
export const aNumero = (s) => (typeof s === 'string' && NUMERO.test(s.trim()) ? Number(s.trim().replace('−', '-')) : s);
// "12.5 kN·m" -> [12.5, "kN·m"]; lo que no es un número con su unidad queda como texto
export function valorYUnidad(s) {
  if (typeof s === 'number') return [s, ''];
  const m = /^([-−]?\d+(?:\.\d+)?(?:e[+-]?\d+)?)\s*(% vol\.|[A-Za-zµ°%‰½][^\s,;:=]*)?$/.exec(String(s ?? '').trim());
  return m ? [Number(m[1].replace('−', '-')), m[2] || ''] : [s ?? '', ''];
}

// quita el ruido numérico (0.30000000000000004, o 1e-16 kN en una tabla con fuerzas de 50 kN)
function limpiar(t) {
  const mx = {}, u = t.cab.map((c, j) => /\(([^()]+)\)$/.exec(c)?.[1] ?? j);        // columnas de la misma unidad se comparan juntas
  for (const f of t.filas) f.forEach((v, j) => { if (typeof v === 'number') mx[u[j]] = Math.max(mx[u[j]] || 0, Math.abs(v)); });
  return { ...t, cab: t.cab.map((c) => String(c).replace(/\b([cm]?m|in|ft)4\b/g, '$1⁴')), filas: t.filas.map((f) => t.cab.map((_, j) => { const v = f[j]; return typeof v !== 'number' ? v ?? null : !Number.isFinite(v) ? null : Math.abs(v) < 1e-12 * mx[u[j]] ? 0 : Number(v.toPrecision(12)); })) };
}
export const preparar = (T) => T.filter((t) => t && t.filas.length).map(limpiar);

// ---------------------------------------------------------------- zip
const TABLA = Uint32Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n >>> 0; });
function crc(b) { let c = 0xffffffff; for (let i = 0; i < b.length; i++) c = TABLA[(c ^ b[i]) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; }
async function comprimir(b) {
  try { return new Uint8Array(await new Response(new Blob([b]).stream().pipeThrough(new CompressionStream('deflate-raw'))).arrayBuffer()); } catch { return null; }      // navegador viejo: sin comprimir
}
export async function zip(archivos, tipo) {
  const partes = [], indice = [], d = new Date(), hora = (d.getHours() << 11) | (d.getMinutes() << 5) | (d.getSeconds() >> 1), dia = ((d.getFullYear() - 1980) << 9) | ((d.getMonth() + 1) << 5) | d.getDate();
  let pos = 0;
  for (const [nombre, texto] of archivos) {
    const n = enc.encode(nombre), b = enc.encode(texto), z = await comprimir(b), c = z || b;
    const comun = new DataView(new ArrayBuffer(26));
    [[0, 20], [2, 0x800], [4, z ? 8 : 0], [6, hora], [8, dia], [22, n.length], [24, 0]].forEach(([o, v]) => comun.setUint16(o, v, true));
    [[10, crc(b)], [14, c.length], [18, b.length]].forEach(([o, v]) => comun.setUint32(o, v, true));
    const fin = new DataView(new ArrayBuffer(14)); fin.setUint32(10, pos, true);
    partes.push(Uint8Array.of(80, 75, 3, 4), comun, n, c);
    indice.push(Uint8Array.of(80, 75, 1, 2, 20, 0), comun, fin, n);
    pos += 30 + n.length + c.length;
  }
  const largo = indice.reduce((s, p) => s + p.byteLength, 0), e = new DataView(new ArrayBuffer(22));
  e.setUint32(0, 0x06054b50, true); e.setUint16(8, archivos.length, true); e.setUint16(10, archivos.length, true); e.setUint32(12, largo, true); e.setUint32(16, pos, true);
  return new Blob([...partes, ...indice, e], { type: tipo });
}

// ---------------------------------------------------------------- Excel
const letra = (n) => { let s = ''; for (n++; n; n = Math.floor((n - 1) / 26)) s = String.fromCharCode(65 + (n - 1) % 26) + s; return s; };
export function nombres(T, maximo = 31) {                                    // Excel: hasta 31 letras, sin []:*?/\ y sin repetir
  const ya = new Set();
  return T.map((t) => {
    const base = t.nom.replace(/[[\]:*?/\\'"<>|]+/g, ' ').replace(/\s+/g, ' ').trim() || 'Tabla';
    let s = base.slice(0, maximo).trim();
    for (let i = 2; ya.has(s.toLowerCase()); i++) s = base.slice(0, maximo - String(i).length - 1).trim() + ' ' + i;
    ya.add(s.toLowerCase());
    return s;
  });
}
const XM = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n', NS = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main', REL = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships', PQ = 'http://schemas.openxmlformats.org/package/2006/';
function hojaXml(t, info) {
  const celda = (v, i, j, s) => { const r = `${letra(j)}${i + 1}`; return v === null || v === undefined || v === '' ? '' : typeof v === 'number' ? `<c r="${r}"${s ? ` s="${s}"` : ''}><v>${v}</v></c>` : `<c r="${r}" t="inlineStr"${s ? ` s="${s}"` : ''}><is><t xml:space="preserve">${xml(String(v).slice(0, 32000))}</t></is></c>`; };
  const an = t.cab.map((c, j) => Math.min(info ? 90 : 60, Math.max(11, String(c).length + 4, ...t.filas.slice(0, 300).map((f) => (typeof f[j] === 'string' ? f[j].length + 2 : 0)))));
  const filas = [`<row r="1">${t.cab.map((c, j) => celda(c, 0, j, info ? 2 : 1)).join('')}</row>`];
  t.filas.forEach((f, i) => filas.push(`<row r="${i + 2}">${f.map((v, j) => celda(v, i + 1, j, info && j === 0 ? 2 : 0)).join('')}</row>`));
  return `${XM}<worksheet xmlns="${NS}"><sheetViews><sheetView workbookViewId="0"${info ? ' showGridLines="0"' : ''}>${info ? '' : '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>'}</sheetView></sheetViews><cols>${an.map((w, j) => `<col min="${j + 1}" max="${j + 1}" width="${w}" customWidth="1"/>`).join('')}</cols><sheetData>${filas.join('')}</sheetData>${info ? '' : `<autoFilter ref="A1:${letra(t.cab.length - 1)}${t.filas.length + 1}"/>`}</worksheet>`;
}
export function libro(T, color = '084F6F') {                                 // la primera tabla es la hoja de información
  const N = nombres(T), hojas = T.map((_, i) => i + 1);
  return zip([
    ['[Content_Types].xml', `${XM}<Types xmlns="${PQ}content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>${hojas.map((i) => `<Override PartName="/xl/worksheets/sheet${i}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>`).join('')}</Types>`],
    ['_rels/.rels', `${XM}<Relationships xmlns="${PQ}relationships"><Relationship Id="rId1" Type="${REL}/officeDocument" Target="xl/workbook.xml"/></Relationships>`],
    ['xl/workbook.xml', `${XM}<workbook xmlns="${NS}" xmlns:r="${REL}"><sheets>${N.map((n, i) => `<sheet name="${xml(n)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>`).join('')}</sheets></workbook>`],
    ['xl/_rels/workbook.xml.rels', `${XM}<Relationships xmlns="${PQ}relationships">${hojas.map((i) => `<Relationship Id="rId${i}" Type="${REL}/worksheet" Target="worksheets/sheet${i}.xml"/>`).join('')}<Relationship Id="rId${hojas.length + 1}" Type="${REL}/styles" Target="styles.xml"/></Relationships>`],
    ['xl/styles.xml', `${XM}<styleSheet xmlns="${NS}"><fonts count="3"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts><fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FF${color}"/><bgColor indexed="64"/></patternFill></fill></fills><borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="3"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/><xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/></cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>`],
    ...T.map((t, i) => [`xl/worksheets/sheet${i + 1}.xml`, hojaXml(t, i === 0)]),
  ], 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
}

// ---------------------------------------------------------------- CSV y portapapeles
export function texto(t, sep, coma) {
  const c = (v) => {
    if (v === null || v === undefined) return '';
    if (typeof v === 'number') return coma ? String(v).replace('.', ',') : String(v);
    const s = (/^[=+@-]/.test(v) && v !== '-' ? ' ' : '') + String(v).replace(/\s*[\t\r\n]+\s*/g, ' ');      // un texto que empieza con = no debe leerse como fórmula
    return sep !== '\t' && (s.includes(sep) || s.includes('"')) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  return [t.cab, ...t.filas].map((f) => f.map(c).join(sep)).join('\r\n') + '\r\n';
}

// ---------------------------------------------------------------- ventana
// o = { app, titulo, archivo, unidades, puntos, tablas(puntos) -> [tabla] con .falta = por qué no va todo }
export function exportar(o) {
  const CLAVE = 'ingcivil-exportar', pref = { coma: new Intl.NumberFormat().format(1.5).includes(','), ...memoria.leer(CLAVE) };
  const fecha = new Date(), nombre = `${o.archivo}-${new Date(fecha - fecha.getTimezoneOffset() * 60000).toISOString().slice(0, 10)}`;
  let T = null, n = 10;
  const zona = h('div.exp-tablas', { 'aria-live': 'polite' }), nota = h('p.exp-nota', { role: 'status' });     // los avisos van aquí: flotando taparían los botones
  const dice = (t) => { nota.textContent = t; };
  const info = () => ({ nom: 'Información', cab: ['App', o.app], filas: [...(o.titulo ? [['Contenido', o.titulo]] : []), ...(T.falta ? [['Aviso', T.falta]] : []), ['Fecha', fecha.toLocaleString('es-CR', { dateStyle: 'long', timeStyle: 'short' })], ['Unidades', o.unidades], [null, null], ['Hoja', 'Qué trae'], ...nombres([{ nom: 'Información' }, ...T]).slice(1).map((s, i) => [s, T[i].nota || `${T[i].filas.length} filas`]), [null, null], ['Autor', 'App elaborada por Adrián Castro Ramírez. Herramienta de estudio: verifique los resultados antes de usarlos en un diseño real.']] });
  const bXls = boton('Excel (.xlsx)', 'guardar', () => sale(async () => { const c = getComputedStyle(document.documentElement).getPropertyValue('--acento-osc').trim().replace('#', ''); bajar(`${nombre}.xlsx`, await libro([info(), ...T], /^[0-9a-f]{6}$/i.test(c) ? c.toUpperCase() : undefined)); }), 'btn fuerte');
  const bCsv = boton('CSV (.zip)', 'guardar', () => sale(async () => { const N = nombres([info(), ...T], 60); bajar(`${nombre}-csv.zip`, await zip([info(), ...T].map((t, i) => [`${N[i]}.csv`, '\ufeff' + texto(t, pref.coma ? ';' : ',', pref.coma)]), 'application/zip')); }), 'btn suave');
  async function sale(fn) { try { await fn(); dice('Archivo guardado en las descargas de su equipo'); } catch (e) { console.error(e); dice('No se pudo crear el archivo'); } }
  async function copiar(t) {
    try { await navigator.clipboard.writeText(texto(t, '\t', pref.coma)); dice(`«${t.nom}» copiada. Péguela en Excel o en Word`); } catch { dice('El navegador no permitió copiar. Descargue el archivo'); }
  }
  function calcular() {
    bXls.disabled = bCsv.disabled = true; dice('');
    meter(zona, h('p', { role: 'status' }, 'Preparando los datos…'));
    setTimeout(() => {
      let falta;
      try { const q = o.tablas(n); falta = q.falta; T = Object.assign(preparar(q), { falta }); } catch (e) { console.error(e); meter(zona, h('p', { role: 'alert' }, e.message)); return; }
      bXls.disabled = bCsv.disabled = !T.length;
      meter(zona, h('p.ayuda', null, T.length ? 'Esto es lo que lleva el archivo. También puede copiar una sola tabla:' : 'Todavía no hay datos para exportar.'), falta && h('p.exp-falta', null, falta), h('ul', null, T.map((t) => h('li', null, h('span', null, h('b', null, t.nom), h('small', null, `${t.filas.length} fila${t.filas.length === 1 ? '' : 's'}`)), h('button.redondo', { type: 'button', 'aria-label': `Copiar ${t.nom}`, title: 'Copiar', onclick: () => copiar(t) }, icono('copiar'))))));
    }, 40);
  }
  const linea = (t, ops, sel, fn) => h('label.exp-op', null, h('span', null, t), h('span.sel', null, h('select', { onchange: (e) => fn(e.target.selectedIndex) }, ops.map((q, i) => h('option', { selected: i === sel }, q))), icono('abajo')));
  dialogo({ titulo: 'Exportar datos', cuerpo: h('div.exp', null,
    o.puntos && linea('Lecturas a lo largo de cada barra', ['11 puntos', '21 puntos', '51 puntos'], 0, (i) => { n = [10, 20, 50][i]; calcular(); }),
    linea('Decimales del CSV y de lo copiado', ['Con coma: 3,14 (Excel en español)', 'Con punto: 3.14 (Python, MATLAB)'], pref.coma ? 0 : 1, (i) => { pref.coma = i === 0; memoria.poner(CLAVE, { coma: pref.coma }); }), zona), pie: [nota, bCsv, bXls] });
  calcular();
}
