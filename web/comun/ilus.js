// ilus.js - Trazos con los que se arman las ilustraciones (200 x 96) de las tarjetas.
export const marco = (g) => `<svg viewBox="0 0 200 96" aria-hidden="true" fill="none" stroke-linejoin="round" stroke-linecap="round">${g}</svg>`;
export const tierra = (d, c = '#d9c7a3') => `<path d="${d}" fill="${c}"/>`;
export const agua = (d, c = '#8ecbe8') => `<path d="${d}" fill="${c}"/>`;
export const lleno = (d, c) => `<path d="${d}" fill="${c}"/>`;
export const linea = (d, c = '#17212b', g = 2.5, r = '') => `<path d="${d}" stroke="${c}" stroke-width="${g}"${r ? ` stroke-dasharray="${r}"` : ''}/>`;
export const punto = (x, y, r = 4, c = 'var(--acento)') => `<circle cx="${x}" cy="${y}" r="${r}" fill="${c}"/>`;
export const texto = (x, y, s, c = '#17212b', t = 13, a = 'middle') => `<text x="${x}" y="${y}" fill="${c}" font-size="${t}" font-weight="600" text-anchor="${a}">${s}</text>`;
export function flecha(x1, y1, x2, y2, c = 'var(--acento-osc)', g = 2.5) {
  const a = Math.atan2(y2 - y1, x2 - x1), p = (t) => `${(x2 - 7 * Math.cos(a + t)).toFixed(1)} ${(y2 - 7 * Math.sin(a + t)).toFixed(1)}`;
  return `<path d="M${x1} ${y1}L${x2} ${y2}M${p(0.55)}L${x2} ${y2}L${p(-0.55)}" stroke="${c}" stroke-width="${g}"/>`;
}
export const ejes = (x = 40, y = 82, w = 130, a = 70) => linea(`M${x} ${y - a}V${y}H${x + w}`, '#4d5b68', 2);
