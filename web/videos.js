// videos.js - Reproduce en la misma página el video de cada app. Sin JavaScript, el enlace abre el archivo.
const d = document.createElement('dialog');
d.className = 'cine'; d.setAttribute('aria-labelledby', 'cine-t');
d.innerHTML = `<div class="cine-t"><h2 id="cine-t"></h2><button type="button" class="redondo" aria-label="Cerrar"><svg viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18"/></svg></button></div>
<video controls playsinline></video>
<div class="cine-p"><a class="btn fuerte"></a><small>Narración generada con inteligencia artificial.</small></div>`;
document.body.append(d);
const [titulo, video, abrir] = ['h2', 'video', 'a'].map((s) => d.querySelector(s));

for (const a of document.querySelectorAll('a.ver')) a.addEventListener('click', (e) => {
  if (e.ctrlKey || e.metaKey || e.shiftKey) return;
  e.preventDefault();
  const ficha = a.closest('.app'), ruta = a.getAttribute('href').replace(/\.mp4$/, ''), nombre = ficha.querySelector('h3').textContent;
  d.style.setProperty('--acento', getComputedStyle(ficha).getPropertyValue('--c'));
  titulo.textContent = `Cómo se usa ${nombre}`;
  abrir.textContent = `Abrir ${nombre}`; abrir.href = ficha.querySelector('.ir').getAttribute('href');
  video.poster = ruta + '.jpg'; video.innerHTML = `<track kind="captions" srclang="es" label="Español" src="${ruta}.vtt">`; video.src = ruta + '.mp4';
  d.showModal(); video.play().catch(() => {});
});
d.querySelector('button').addEventListener('click', () => d.close());
d.addEventListener('click', (e) => { if (e.target === d) d.close(); });
d.addEventListener('close', () => { video.pause(); video.removeAttribute('src'); video.load(); });
