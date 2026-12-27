// Fechas de los exámenes, puestas por cada estudiante (lo agrega web/fuente/materiales.py).
// Sin fecha, el repaso funciona igual: 20 ítems nuevos por día, barajados entre todos los temas.
// Con fecha, lo nuevo se reparte entre los días que quedan, tema por tema y barajado dentro de cada tema.
// Una fecha que ya pasó cuenta como si no estuviera puesta.
(function () {
  "use strict";

  var CLAVE = "pryecto_materiales:fechas:v1"; // aparte del progreso: no cambia el formato guardado
  var DIA = /^\d{4}-\d{2}-\d{2}$/;
  var enMemoria = {};
  var abierto = false;

  function todas() {
    try { return JSON.parse(window.localStorage.getItem(CLAVE)) || enMemoria; } catch (e) { return enMemoria; }
  }

  function leer(id) {
    var f = todas()[id];
    return typeof f === "string" && DIA.test(f) && f >= SRS.hoy() ? f : null;
  }

  function fijar(id, dia) {
    var t = todas();
    if (DIA.test(dia || "")) t[id] = dia; else delete t[id];
    enMemoria = t;
    try { window.localStorage.setItem(CLAVE, JSON.stringify(t)); } catch (e) { /* sin almacenamiento: solo esta visita */ }
  }

  // Examen con la fecha más cercana, o null si no hay ninguna puesta.
  function proximo() {
    var m = null;
    Datos.examenes.forEach(function (x) {
      var f = leer(x.id);
      if (f && (!m || f < m.fecha)) m = { id: x.id, fecha: f };
    });
    return m;
  }

  function cuando(dia) {
    var n = SRS.diferencia(SRS.hoy(), dia);
    return n > 1 ? "faltan " + n + " días" : n === 1 ? "es mañana" : "es hoy";
  }

  // Hasta qué día alcanza cada tema con lo que falta por ver, siguiendo el orden de los temas.
  function plan() {
    var examen = leer(Datos.examenId), hoy = SRS.hoy();
    if (!examen) return [];
    var total = 0;
    var filas = Datos.temas.map(function (t) {
      function faltan(lista, reg) { return lista.filter(function (x) { return x.tema === t.tema && !reg(x.id); }).length; }
      var n = faltan(Datos.tarjetas, Store.tarjeta) + faltan(Datos.preguntas, Store.pregunta);
      total += n;
      return { tema: t, n: n, suma: total };
    }).filter(function (f) { return f.n; });
    var dias = SRS.diferencia(hoy, examen) - SRS.VENTANA_FINAL;            // deja libres los días de repaso final
    if (dias < 1) dias = Math.max(1, SRS.diferencia(hoy, examen));
    return filas.map(function (f) {
      return { titulo: f.tema.titulo, tema: f.tema.tema, hasta: SRS.sumar(hoy, Math.ceil(f.suma / total * dias) - 1) };
    });
  }

  function html() {
    var ex = Datos.examen(), f = leer(ex.id), p = plan();
    return '<details class="filtros fechas"' + (abierto ? " open" : "") + "><summary>Fechas de mis exámenes " +
      '<span class="filtros__resumen">' + (f ? UI.esc(ex.titulo) + ": " + cuando(f) : "opcional") + "</span></summary>" +
      '<div class="filtros__cuerpo"><p class="nota">Poné las fechas para repartir los temas y las preguntas entre los días que quedan. Sin fechas, repasás a tu ritmo.</p>' +
      '<div class="fechas__campos">' + Datos.examenes.map(function (x) {
        var v = leer(x.id);
        return '<div class="campo"><label for="fecha-' + x.id + '">' + UI.esc(x.titulo) + '</label><input type="date" id="fecha-' + x.id +
          '" data-fecha="' + x.id + '" min="' + SRS.hoy() + '" value="' + (v || "") + '">' +
          (v ? '<button type="button" class="btn btn--chico btn--texto" data-quitar="' + x.id + '">Quitar fecha</button>' : "") + "</div>";
      }).join("") + "</div>" +
      (p.length ? '<div><p class="fechas__plan">Orden sugerido para el ' + UI.esc(ex.titulo) + "</p><ol class=\"fechas__temas\">" + p.map(function (q) {
        return "<li><span>" + UI.esc(q.tema + ". " + q.titulo) + "</span><span>hasta el " + UI.esc(UI.fechaLarga(q.hasta)) + "</span></li>";
      }).join("") + "</ol></div>" : "") + "</div></details>";
  }

  // caja: donde se dibuja. alCambiar(id): se llama cuando el estudiante pone, cambia o quita una fecha.
  function dibujar(caja, alCambiar) {
    caja.innerHTML = html();
    caja.querySelector("details").addEventListener("toggle", function () { abierto = this.open; });
    function cambio(id, dia) {
      if ((leer(id) || "") === (dia || "")) return;
      abierto = true;                       // el aviso «toggle» llega después: sin esto, el panel podría cerrarse
      fijar(id, dia);
      alCambiar(id);
    }
    caja.querySelectorAll("[data-fecha]").forEach(function (i) {
      // Al escribir a mano, el año pasa por valores incompletos: solo cuentan las fechas de hoy en adelante.
      i.addEventListener("change", function () { if (!i.value || i.value >= SRS.hoy()) cambio(+i.getAttribute("data-fecha"), i.value); });
    });
    caja.querySelectorAll("[data-quitar]").forEach(function (b) {
      b.addEventListener("click", function () { cambio(+b.getAttribute("data-quitar"), ""); });
    });
  }

  window.Fechas = { leer: leer, fijar: fijar, proximo: proximo, cuando: cuando, plan: plan, dibujar: dibujar };
})();
