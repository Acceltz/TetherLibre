'use strict';
(() => {
  // ---------- Sesión: la clave llega en el fragmento de la URL y se borra de la barra ----------
  const m = location.hash.match(/t=([A-Za-z0-9_-]{43,64})/);
  if (m) { sessionStorage.setItem('tl-clave', m[1]); history.replaceState(null, '', location.pathname); }
  const CLAVE = sessionStorage.getItem('tl-clave');

  const $ = (id) => document.getElementById(id);
  function h(tag, props, ...hijos) {
    const e = document.createElement(tag);
    if (props) for (const [k, v] of Object.entries(props)) {
      if (v == null) continue;
      if (k === 'class') e.className = v;
      else if (k === 'on') for (const [ev, fn] of Object.entries(v)) e.addEventListener(ev, fn);
      else if (k.startsWith('aria-') || k.startsWith('data-')) e.setAttribute(k, v);
      else e[k] = v;
    }
    for (const c of hijos.flat()) {
      if (c == null || c === false) continue;
      e.append(c instanceof Node ? c : document.createTextNode(String(c)));
    }
    return e;
  }

  const tema = localStorage.getItem('tl-tema') || 'oscuro';
  document.documentElement.dataset.tema = tema;
  // Dentro de la aplicación de escritorio (WebView2) el panel le avisa a la ventana del tema y del cierre.
  const ventana = window.chrome && window.chrome.webview ? window.chrome.webview : null;
  const avisarVentana = (m) => { if (ventana) ventana.postMessage(m); };
  avisarVentana('tema:' + tema);

  if (!CLAVE) {
    document.body.replaceChildren(h('div', { class: 'sin-sesion' },
      h('div', null, h('h1', null, 'TetherLibre'), h('p', { class: 'sub' }, 'Abre TetherLibre desde su ícono.'))));
    return;
  }

  // ---------- Formatos ----------
  const nf1 = new Intl.NumberFormat('es-CO', { maximumFractionDigits: 1 });
  function bytes(n) {
    n = Number(n) || 0;
    const u = ['B', 'KB', 'MB', 'GB', 'TB']; let i = 0;
    while (n >= 1024 && i < u.length - 1) { n /= 1024; i++; }
    return (i === 0 ? Math.round(n) : nf1.format(n)) + ' ' + u[i];
  }
  function bits(bps) {
    let n = (Number(bps) || 0) * 8;
    const u = ['b/s', 'kb/s', 'Mb/s', 'Gb/s']; let i = 0;
    while (n >= 1000 && i < u.length - 1) { n /= 1000; i++; }
    return (i === 0 ? Math.round(n) : nf1.format(n)) + ' ' + u[i];
  }
  function duracion(desde) {
    if (!desde) return '';
    const s = Math.max(0, Math.floor((Date.now() - new Date(desde).getTime()) / 1000));
    const hh = Math.floor(s / 3600), mm = Math.floor((s % 3600) / 60), ss = s % 60;
    return (hh ? hh + ' h ' : '') + String(mm).padStart(hh ? 2 : 1, '0') + ' min ' + String(ss).padStart(2, '0') + ' s';
  }
  function corto(desde) {
    if (!desde) return '';
    const s = Math.max(0, Math.floor((Date.now() - new Date(desde).getTime()) / 1000));
    if (s < 60) return s + ' s';
    if (s < 3600) return Math.floor(s / 60) + ' min';
    return Math.floor(s / 3600) + ' h ' + Math.floor((s % 3600) / 60) + ' min';
  }
  function hora(t) { return t ? String(t).slice(11, 19) : ''; }
  function fechaCorta(t) { return t ? String(t).slice(5, 10).split('-').reverse().join('/') + ' ' + String(t).slice(11, 16) : ''; }
  const FASES = {
    detenido: ['Datos del celular apagados', ''], instalando: ['Preparando', 'medio'], esperando: ['Esperando al celular', 'medio'],
    motor: ['Preparando el celular', 'medio'], copiando: ['Copiando el motor', 'medio'], canal: ['Abriendo el canal', 'medio'],
    iniciando: ['Iniciando', 'medio'], reiniciando: ['Reiniciando', 'medio'], conectado: ['Conectado', 'ok'], reconectando: ['Reconectando', 'medio'], error: ['Error', 'mal']
  };

  // ---------- API ----------
  let caido = false;
  async function api(ruta, cuerpo, espera) {
    const op = { method: cuerpo ? 'POST' : 'GET', headers: { Authorization: 'Bearer ' + CLAVE }, cache: 'no-store' };
    if (cuerpo) { op.headers['Content-Type'] = 'application/json'; op.body = JSON.stringify(cuerpo); }
    const ctl = new AbortController(), plazo = setTimeout(() => ctl.abort(), espera || (cuerpo ? 30000 : 8000));
    op.signal = ctl.signal;
    let r;
    try { r = await fetch('/api/' + ruta, op); }
    catch (e) { throw new Error(e && e.name === 'AbortError' ? 'el servidor tardó demasiado en responder' : 'red'); }
    finally { clearTimeout(plazo); }
    if (r.status === 401) throw new Error('clave');
    let j = null;
    try { j = await r.json(); } catch (e) { if (r.ok) throw new Error('respuesta no válida del servidor'); }
    if (!r.ok) throw new Error(j && j.error ? j.error : 'HTTP ' + r.status);
    return j;
  }
  let avisoIr = '';
  let avisoSeguro = '';
  function aviso(texto, ir, seguro) { $('aviso-texto').textContent = texto || ''; $('aviso').hidden = !texto; avisoIr = texto && ir ? ir : ''; $('aviso-ver').hidden = !avisoIr; avisoSeguro = texto && seguro ? seguro : ''; $('aviso-seguro').hidden = !avisoSeguro; }
  $('aviso-seguro').addEventListener('click', () => marcarSeguro(avisoSeguro, true));
  $('aviso-ver').addEventListener('click', () => { const d = avisoIr; aviso(''); navegar(d); });
  $('aviso-cerrar').addEventListener('click', () => aviso(''));

  // ---------- Navegación ----------
  const TITULOS = { juego: 'Modo juego', panel: 'Panel', apps: 'Aplicaciones', conexiones: 'Conexiones', servidores: 'Servidores', analisis: 'Análisis', juegos: 'Juegos', exposicion: 'Exposición', reglas: 'Reglas y bloqueos', registro: 'Registro', ajustes: 'Ajustes' };
  // Seis secciones; Tráfico y Seguridad agrupan varias vistas en una fila de pestañas («vista:pestaña» para las de Análisis).
  const GRUPOS = {
    juego: ['Modo juego', [['juego']]], panel: ['Panel', [['panel']]], apps: ['Aplicaciones', [['apps']]],
    trafico: ['Tráfico', [['conexiones', 'Conexiones'], ['servidores', 'Servidores'], ['analisis:grafica', 'Gráfica'], ['analisis:protocolos', 'Protocolos'],
      ['analisis:conversaciones', 'Conversaciones'], ['analisis:mapa', 'Mapa'], ['analisis:dns', 'Consultas DNS'], ['analisis:captura', 'Captura']]],
    juegos: ['Juegos', [['juegos', 'Servidores']]],
    seguridad: ['Seguridad', [['reglas', 'Reglas y bloqueos'], ['registro', 'Registro']]],
    ajustes: ['Ajustes', [['ajustes']]]
  };
  const grupoDe = (v) => Object.keys(GRUPOS).find((g) => GRUPOS[g][1].some(([k]) => k.split(':')[0] === v));
  const ultimaDe = {};
  let vista = 'panel';
  // Vistas en su propio archivo (ui/vistas/<nombre>.js): se registran con TL.vista y entran solas en el menú de su grupo.
  const VISTAS = {};
  function registrarVista(nombre, def) {
    const subs = GRUPOS[def.grupo] && GRUPOS[def.grupo][1];
    if (!subs) { console.error('Vista sin grupo conocido: ' + nombre); return; }
    VISTAS[nombre] = def;
    if (!TITULOS[nombre]) TITULOS[nombre] = def.titulo;
    if (!subs.some(([k]) => k === nombre)) subs.splice(def.posicion ?? subs.length, 0, [nombre, def.titulo]);
    $('subnav').dataset.g = '';
    if (grupoDe(vista) === def.grupo) ir(vista);
  }
  function ir(v) {
    const g = grupoDe(v), pest = v === 'analisis' ? 'analisis:' + anSub : v;
    if (!g) return;
    vista = v;
    ultimaDe[g] = pest;
    document.querySelectorAll('.vista').forEach((s) => { s.hidden = s.dataset.vista !== v; });
    document.querySelectorAll('.nav button').forEach((b) => b.setAttribute('aria-current', b.dataset.ir === g ? 'page' : 'false'));
    $('titulo').textContent = GRUPOS[g][0];
    const subs = GRUPOS[g][1];
    $('subnav').hidden = subs.length < 2;
    if (subs.length > 1 && $('subnav').dataset.g !== g) {
      $('subnav').replaceChildren(...subs.map(([k, t]) => h('button', { type: 'button', role: 'tab', 'data-v': k }, t)));
      $('subnav').dataset.g = g;
    }
    ponerSeg('subnav', pest);
    cargaVista = 0;
    if (v === 'panel' && typeof pintarHist === 'function' && diasHist.length) pintarHist();
    refrescarVista(true);
  }
  function irPestana(k) {
    const [v, sub] = k.split(':');
    if (sub) elegirAn(sub, false);
    ir(v);
  }
  document.querySelectorAll('.nav button').forEach((b) => b.addEventListener('click', () => irPestana(ultimaDe[b.dataset.ir] || GRUPOS[b.dataset.ir][1][0][0])));
  $('subnav').addEventListener('click', (e) => { const b = e.target.closest('button'); if (b) irPestana(b.dataset.v); });

  // Marca el botón elegido de un grupo de botones (aria-pressed).
  const ponerSeg = (id, v) => document.querySelectorAll('#' + id + ' button').forEach((b) => b.setAttribute('aria-pressed', b.dataset.v === v ? 'true' : 'false'));
  function segmentado(id, alCambiar) {
    const cont = $(id);
    cont.addEventListener('click', (e) => {
      const b = e.target.closest('button'); if (!b) return;
      ponerSeg(id, b.dataset.v);
      alCambiar(b.dataset.v);
    });
    return () => (cont.querySelector('[aria-pressed="true"]') || {}).dataset?.v ?? '';
  }

  // ---------- Columnas: clic en el título ordena, arrastrarlo lo mueve; se recuerda por tabla ----------
  const COLS = 'tl-columnas';
  let colsGuardadas = {};
  try { colsGuardadas = JSON.parse(localStorage.getItem(COLS) || '{}') || {}; } catch (e) { colsGuardadas = {}; }
  const tablas = {};
  function guardarCols() { try { localStorage.setItem(COLS, JSON.stringify(colsGuardadas)); } catch (e) { /* sin almacenamiento */ } }
  const ordenInicial = (n) => [...Array(n).keys()];
  function prepararTabla(tbody) {
    const tabla = tbody.closest('table'), fila = tabla && tabla.tHead && tabla.tHead.rows[0];
    if (!fila) return;
    const ths = [...fila.cells], n = ths.length, g = colsGuardadas[tbody.id] || {};
    const valido = Array.isArray(g.orden) && g.orden.length === n && [...g.orden].sort((a, b) => a - b).every((v, i) => v === i);
    const t = { id: tbody.id, tbody, fila, ths, orden: valido ? g.orden : ordenInicial(n),
      col: Number.isInteger(g.col) && g.col < n ? g.col : null, dir: g.dir === -1 ? -1 : 1, arrastra: null };
    tablas[t.id] = t;
    ths.forEach((th, i) => {
      const conTitulo = th.textContent.trim() !== '';
      th.draggable = true;
      th.classList.add('movible');
      if (conTitulo) { th.classList.add('ordenable'); th.tabIndex = 0; th.title = 'Clic para ordenar · arrastra (o Alt + flechas) para mover la columna · clic derecho para restablecer esta tabla'; }
      th.addEventListener('click', () => { if (conTitulo) ordenarPor(t, i); });
      th.addEventListener('keydown', (e) => {
        if (e.altKey && (e.key === 'ArrowLeft' || e.key === 'ArrowRight')) {
          e.preventDefault();
          const p = t.orden.indexOf(i), q = p + (e.key === 'ArrowLeft' ? -1 : 1);
          if (q >= 0 && q < t.orden.length) { moverCol(t, i, t.orden[q]); th.focus(); }
          return;
        }
        if (conTitulo && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); ordenarPor(t, i); }
      });
      th.addEventListener('dragstart', (e) => { t.arrastra = i; th.classList.add('arrastrando'); e.dataTransfer.effectAllowed = 'move'; try { e.dataTransfer.setData('text/plain', String(i)); } catch (er) { /* nada */ } });
      th.addEventListener('dragend', () => { th.classList.remove('arrastrando'); ths.forEach((x) => x.classList.remove('destino')); t.arrastra = null; });
      th.addEventListener('dragover', (e) => { if (t.arrastra == null || t.arrastra === i) return; e.preventDefault(); ths.forEach((x) => x.classList.toggle('destino', x === th)); });
      th.addEventListener('drop', (e) => { e.preventDefault(); if (t.arrastra != null && t.arrastra !== i) moverCol(t, t.arrastra, i); });
    });
    // Clic derecho en los títulos: restablecer solo esta tabla (o todas).
    fila.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      abrirMenu(e.target.closest('th') || fila, [{ t: 'Restablecer las columnas de esta tabla', fn: () => restablecerTabla(t) }, { t: 'Restablecer las columnas de todas las tablas', fn: restablecerCols }]);
    });
    aplicarCols(t.id);
  }
  function guardarTabla(t) { colsGuardadas[t.id] = { orden: t.orden, col: t.col, dir: t.dir }; guardarCols(); }
  function ordenarPor(t, i) {
    if (t.col !== i) { t.col = i; t.dir = 1; } else if (t.dir === 1) t.dir = -1; else { t.col = null; t.dir = 1; }
    guardarTabla(t); aplicarCols(t.id);
  }
  function moverCol(t, de, a) {
    const ida = t.orden.indexOf(de) < t.orden.indexOf(a);
    const o = t.orden.filter((x) => x !== de);
    o.splice(o.indexOf(a) + (ida ? 1 : 0), 0, de);
    t.orden = o; guardarTabla(t); aplicarCols(t.id);
  }
  // Las celdas se guardan en su orden original al crear la fila; así se pueden volver a acomodar sin perderlo.
  function celdas(tr) { if (!tr._orig) tr._orig = [...tr.cells]; return tr._orig; }
  function valorCelda(td) {
    if (!td) return null;
    const v = td.dataset.v;
    if (v !== undefined && v !== '') { const num = Number(v); return Number.isFinite(num) ? num : v; }
    const x = td.textContent.trim();
    return x === '' || x === '—' ? null : x;
  }
  function comparar(x, y) {
    if (x === null && y === null) return 0;
    if (x === null) return 1;
    if (y === null) return -1;
    if (typeof x === 'number' && typeof y === 'number') return x - y;
    return String(x).localeCompare(String(y), 'es', { numeric: true, sensitivity: 'base' });
  }
  function aplicarCols(id) {
    const t = tablas[id]; if (!t) return;
    t.fila.replaceChildren(...t.orden.map((i) => t.ths[i]));
    t.ths.forEach((th, i) => {
      th.classList.toggle('asc', t.col === i && t.dir === 1);
      th.classList.toggle('desc', t.col === i && t.dir === -1);
      if (th.classList.contains('ordenable')) th.setAttribute('aria-sort', t.col === i ? (t.dir === 1 ? 'ascending' : 'descending') : 'none');
    });
    const filas = [...t.tbody.rows], n = t.ths.length;
    const datos = filas.filter((tr) => celdas(tr).length === n), otras = filas.filter((tr) => celdas(tr).length !== n);
    if (t.col != null) {
      const pos = new Map(datos.map((tr, k) => [tr, k]));
      datos.sort((a, b) => {
        const x = valorCelda(celdas(a)[t.col]), y = valorCelda(celdas(b)[t.col]);
        if (x === null || y === null) return comparar(x, y) || pos.get(a) - pos.get(b);
        return t.dir * comparar(x, y) || pos.get(a) - pos.get(b);
      });
    }
    datos.forEach((tr) => tr.replaceChildren(...t.orden.map((i) => celdas(tr)[i])));
    t.tbody.replaceChildren(...datos, ...otras);
    // El ancho de cada columna se mide una vez, con datos, y queda fijo: al refrescar no cambia nada.
    if (!t.natural && datos.length && fuentesListas && t.tbody.offsetParent !== null) medirAnchos(t); else ajustarAnchos(t);
    medirBarra(t.tbody.closest('.tabla-caja'));
  }
  // ---------- Barra horizontal también arriba de cada tabla (solo aparece si la tabla no cabe) ----------
  function barraSuperior(caja) {
    const sup = h('div', { class: 'barra-sup', 'aria-hidden': 'true', hidden: true }, h('div'));
    caja.before(sup);
    sup.addEventListener('scroll', () => { if (caja.scrollLeft !== sup.scrollLeft) caja.scrollLeft = sup.scrollLeft; });
    caja.addEventListener('scroll', () => { if (sup.scrollLeft !== caja.scrollLeft) sup.scrollLeft = caja.scrollLeft; });
  }
  function medirBarra(caja) {
    const sup = caja && caja.previousElementSibling;
    if (!sup || !sup.classList.contains('barra-sup')) return;
    sup.hidden = caja.scrollWidth - caja.clientWidth <= 1;
    sup.firstChild.style.width = caja.scrollWidth + 'px';
  }
  // ---------- Anchos fijos: medidos con el contenido, ajustados al ancho de la ventana ----------
  const ANCHO_MAX = 380, ANCHO_MIN = 52, ANCHO_TEXTO = 96;
  // Se mide con las fuentes de TetherLibre ya cargadas (con la fuente de reserva los anchos salen distintos).
  let fuentesListas = !document.fonts;
  if (document.fonts) Promise.all(['400 14px "Inter"', '600 12px "Inter"', '700 15px "Inter"', '400 13px "JetBrains Mono"'].map((f) => document.fonts.load(f)))
    .catch(() => { }).then(() => { fuentesListas = true; Object.values(tablas).forEach((t) => { t.natural = null; aplicarCols(t.id); }); });
  function medirAnchos(t) {
    const tabla = t.tbody.closest('table');
    tabla.classList.remove('fija'); tabla.classList.add('midiendo'); t.ths.forEach((th) => { th.style.width = ''; });
    t.natural = t.ths.map((th) => Math.min(ANCHO_MAX, Math.max(ANCHO_MIN, Math.ceil(th.getBoundingClientRect().width) + 4)));
    // Las columnas de IP y puertos (letra fija) se cortan de últimas.
    const fila = [...t.tbody.rows].find((tr) => celdas(tr).length === t.ths.length);
    t.mono = t.ths.map((th, i) => !!(fila && celdas(fila)[i] && celdas(fila)[i].classList.contains('mono')));
    tabla.classList.remove('midiendo'); t.ajuste = '';
    ajustarAnchos(t);
  }
  function ajustarAnchos(t) {
    if (!t.natural) return;
    const tabla = t.tbody.closest('table'), disp = tabla.parentElement.clientWidth - 2;
    if (disp <= 0) return;
    const firma = disp + '|' + t.orden.join(',');
    if (t.ajuste === firma && tabla.classList.contains('fija')) return;
    // Si no cabe, se angostan las columnas de texto (no las de cifras ni los botones); lo que no cabe termina en «…».
    const w = t.natural.slice(), fijo = t.ths.map((th) => th.classList.contains('num') || th.classList.contains('fijo') || !th.textContent.trim()), mono = t.mono || [];
    // Se angostan primero las columnas de texto más anchas (todas hasta un mismo tope): sin bajar de 96 px, ni de 200 las de IP;
    // si no alcanza, las de IP también hasta 96 y, en ventanas muy angostas, todas hasta 60.
    const total = () => w.reduce((a, v) => a + v, 0);
    // Como último recurso también se angostan las de cifras (no las de botones).
    const botones = t.ths.map((th) => !th.textContent.trim());
    for (const [pisoT, pisoIp, todas] of [[ANCHO_TEXTO, 200, false], [ANCHO_TEXTO, ANCHO_TEXTO, false], [60, 60, false], [60, 60, true]]) {
      if (total() <= disp) break;
      const piso = (i) => Math.min(t.natural[i], mono[i] ? pisoIp : pisoT);
      const cols = w.map((v, i) => i).filter((i) => (todas ? !botones[i] : !fijo[i]) && w[i] > piso(i));
      if (!cols.length) continue;
      const suma = (tope) => total() - cols.reduce((a, i) => a + w[i] - Math.max(piso(i), Math.min(w[i], tope)), 0);
      let lo = 0, hi = Math.max(...cols.map((i) => w[i]));
      for (let k = 0; k < 30; k++) { const m = (lo + hi) / 2; if (suma(m) > disp) hi = m; else lo = m; }
      cols.forEach((i) => { w[i] = Math.max(piso(i), Math.min(w[i], lo)); });
    }
    t.ths.forEach((th, i) => { th.style.width = Math.floor(w[i]) + 'px'; });
    tabla.classList.add('fija'); t.ajuste = firma;
  }
  let anchoTimer = null;
  window.addEventListener('resize', () => { clearTimeout(anchoTimer); anchoTimer = setTimeout(() => Object.values(tablas).forEach((t) => { ajustarAnchos(t); medirBarra(t.tbody.closest('.tabla-caja')); }), 150); });
  // Lo que se corta con «…» se ve completo al pasar el mouse.
  document.addEventListener('mouseover', (e) => {
    const td = e.target && e.target.closest ? e.target.closest('.tabla-caja td') : null;
    if (!td || td.title || td.classList.contains('vacio')) return;
    const cortado = (x) => x.scrollWidth > x.clientWidth + 1;
    if (cortado(td) || [...td.querySelectorAll('.ruta')].some(cortado)) td.title = td.innerText.trim().replace(/\s*\n\s*/g, ' · ');
  });
  function llenar(id, ...filas) { $(id).replaceChildren(...filas); aplicarCols(id); }
  function restablecerTabla(t) {
    delete colsGuardadas[t.id]; guardarCols();
    t.orden = ordenInicial(t.ths.length); t.col = null; t.dir = 1; t.natural = null; aplicarCols(t.id);
  }
  function restablecerCols() { Object.values(tablas).forEach(restablecerTabla); }
  document.querySelectorAll('.tabla-caja').forEach((c) => { if (c.querySelector('table')) barraSuperior(c); });
  document.querySelectorAll('.tabla-caja tbody[id]').forEach(prepararTabla);
  // Botones para ir al inicio o al final de la página cuando es larga.
  function pintarSaltos() {
    const alto = document.documentElement.scrollHeight, y = window.scrollY, vh = window.innerHeight;
    $('saltos').hidden = alto <= vh * 1.5;
    $('ir-arriba').disabled = y < 80; $('ir-abajo').disabled = y + vh >= alto - 80;
  }
  $('ir-arriba').addEventListener('click', () => window.scrollTo(0, 0));
  $('ir-abajo').addEventListener('click', () => window.scrollTo(0, document.documentElement.scrollHeight));
  window.addEventListener('scroll', pintarSaltos, { passive: true });

  // ---------- Estado general ----------
  let est = null;
  // La ventana avisa si puede volver a abrirse sola después de una actualización (las ventanas anteriores no pueden).
  let uiCargada = null, reiniciando = false, actualizando = false, puedeReabrir = false, reabriendo = false, clicActualizar = 0;
  if (ventana && ventana.addEventListener) ventana.addEventListener('message', (e) => {
    if (e.data === 'ventana:reabre') puedeReabrir = true;
    else if (typeof e.data === 'string' && e.data.startsWith('ir:')) navegar(e.data.slice(3));
  });
  $('actualiza-btn').addEventListener('click', async () => {
    const b = $('actualiza-btn'), accion = b.dataset.accion || 'reiniciar';
    b.disabled = true;
    if (accion === 'novedad') { await bajarVersion(); b.disabled = false; return; }
    if (accion === 'actualizar') {
      try { await api('actualizar', {}); actualizando = true; clicActualizar = Date.now(); $('actualiza-texto').textContent = 'Confirma la instalación en el cuadro que apareció en la pantalla.'; b.hidden = true; }
      catch (e) { aviso(e.message); }
      finally { b.disabled = false; }
      return;
    }
    reiniciando = true; b.hidden = true;
    $('actualiza-texto').textContent = 'Reiniciando el motor… TetherLibre vuelve solo en unos segundos.';
    try { await api('reiniciar', {}); } catch (e) { /* el motor se cierra al reiniciarse */ }
  });
  function reabrirVentana() {
    // La ventana nueva quedó instalada: se le pide a la ventana que se cierre y abra la versión nueva (el motor sigue).
    if (reabriendo) return;
    reabriendo = true;
    api('reabrir', {}).catch(() => { }).finally(() => avisarVentana('reabrir'));
  }
  async function bajarVersion() {
    try { await api('novedad', { accion: 'instalar' }); refrescarEstado(); } catch (e) { aviso(e.message); }
  }
  function pintarActualiza() {
    const pend = est.actualizacion || [], b = $('actualiza-btn');
    let texto = '', accion = '';
    // Si se respondió «No» en el cuadro de Windows, la actualización sigue pendiente y se puede volver a pedir.
    if (actualizando && !est.confirmando && pend.length && Date.now() - clicActualizar > 4000) actualizando = false;
    if (est.reabrir && puedeReabrir) { texto = 'Abriendo la versión nueva de TetherLibre…'; reabrirVentana(); }
    else if (est.reabrir) texto = 'La actualización quedó instalada. Cierra TetherLibre con «Salir de TetherLibre» (icono junto al reloj de Windows) y ábrelo de nuevo; desde esta versión las actualizaciones se terminan solas.';
    else if (reabriendo) texto = 'Abriendo la versión nueva de TetherLibre…';
    else if (est.confirmando) texto = 'Confirma la instalación en el cuadro que apareció en la pantalla.';
    else if (pend.length) { texto = 'Hay una actualización lista para instalar: ' + pend.map((x) => x.archivo).join(', ') + '.'; accion = 'actualizar'; }
    else if (est.novedad && est.novedad.estado === 'bajando') texto = 'Bajando la versión ' + est.novedad.nueva + ' de GitHub…';
    else if (est.motorNuevo) { texto = 'Hay una versión nueva del motor de TetherLibre.'; accion = 'reiniciar'; }
    else if (est.actualizacionError) texto = 'La actualización de la carpeta «actualizacion» todavía no se puede instalar: ' + est.actualizacionError;
    else if (est.novedad && est.novedad.nueva) { texto = 'Hay una versión nueva de TetherLibre: ' + est.novedad.nueva + ' (tienes la ' + est.novedad.actual + ').' + (est.novedad.puede ? '' : ' Bájala desde ' + est.novedad.pagina + '.'); accion = est.novedad.puede ? 'novedad' : ''; }
    $('actualiza').hidden = !texto;
    $('actualiza-texto').textContent = texto;
    b.hidden = !accion;
    if (accion) { b.textContent = { actualizar: 'Instalar', novedad: 'Bajar e instalar' }[accion] || 'Reiniciar ahora'; b.dataset.accion = accion; }
  }
  let pidiendoEstado = false;
  async function refrescarEstado() {
    if (pidiendoEstado) return;
    pidiendoEstado = true;
    try {
      est = await api('estado');
      if (caido) { caido = false; aviso(''); reiniciando = false; actualizando = false; }
      // Si se instaló una interfaz nueva, el panel se recarga solo; si cambió el motor, se ofrece reiniciarlo.
      if (est.ui && uiCargada && est.ui !== uiCargada) { location.reload(); return; }
      if (est.ui && !uiCargada) uiCargada = est.ui;
      if (!reiniciando) pintarActualiza();
      pintarEstado();
    } catch (e) {
      caido = true;
      if (e.message !== 'clave' && e.message !== 'red' && !/tardó/.test(e.message)) console.error(e);
      aviso(e.message === 'clave' ? 'La sesión del panel cambió. Cierra TetherLibre y vuelve a abrirlo.'
        : reiniciando || actualizando || reabriendo ? ''
        : 'TetherLibre no responde. Si aparece «TetherLibre se detuvo», pulsa «Volver a intentar»; si no se recupera, ciérralo y vuelve a abrirlo.');
      if (reiniciando || actualizando) { $('actualiza').hidden = false; $('actualiza-btn').hidden = true; $('actualiza-texto').textContent = 'Instalando y reiniciando TetherLibre… vuelve solo en unos segundos.'; }
      $('mini-texto').textContent = 'Sin conexión con el servidor';
      $('mini-punto').style.background = 'var(--mal)';
      $('btn-conectar').disabled = true;
    }
    finally { pidiendoEstado = false; }
  }

  // ---------- Redes conectadas ----------
  const CATEGORIA = { Public: 'pública', Private: 'privada', DomainAuthenticated: 'de dominio' };
  const TIPO_RED = { 'Wi-Fi': 'Wi-Fi', Ethernet: 'Cable', USB: 'USB', Virtual: 'Virtual', TetherLibre: 'TetherLibre', Otra: 'Otra' };
  function velEnlace(bps) { return bps > 0 && bps < 1e12 ? (bps >= 1e9 ? nf1.format(bps / 1e9) + ' Gb/s' : nf1.format(bps / 1e6) + ' Mb/s') : ''; }
  function pintarRedes(lista) {
    const cont = $('p-redes'); if (!cont || cont.offsetParent === null) return;
    if (!lista || !lista.length) { cont.replaceChildren(h('div', { class: 'caja tenue' }, 'Buscando redes…')); return; }
    cont.replaceChildren(...lista.map((r) => {
      const w = r.wifi;
      const titulo = r.tipo === 'TetherLibre' ? 'Túnel de TetherLibre' : (w && w.ssid) || r.red || r.nombre;
      const filas = [];
      const fila = (a, b, cls) => { if (b) filas.push(h('div', { class: 'dato' }, h('span', null, a), h('span', { class: cls || null }, b))); };
      if (r.tipo === 'TetherLibre') fila('Función', est && est.modo === 'celular' ? 'Lleva el tráfico a los datos del celular' : 'Observa el tráfico; sale por la red normal');
      fila('Adaptador', r.nombre + (r.descripcion && r.descripcion !== r.nombre ? ' · ' + r.descripcion : ''));
      if (w) {
        fila('Señal', [w.senal, w.banda, w.canal ? 'canal ' + w.canal : '', w.radio].filter(Boolean).join(' · '));
        fila('Velocidad Wi-Fi', w.bajada || w.subida ? '↓ ' + (w.bajada || '—') + ' · ↑ ' + (w.subida || '—') + ' Mb/s' : '', 'num');
        fila('Seguridad', w.seguridad);
      } else fila('Velocidad del enlace', velEnlace(r.velocidad), 'num');
      fila('IPv4', (r.ipv4 || []).join(', '), 'mono');
      fila('IPv6', (r.ipv6 || []).join(', '), 'mono');
      fila('Puerta de enlace', (r.puerta || []).join(', '), 'mono');
      fila('DNS', (r.dns || []).join(', '), 'mono');
      fila('Tráfico ahora', '↓ ' + bits(r.bajada) + ' · ↑ ' + bits(r.subida), 'num');
      fila('Desde que se conectó', '↓ ' + bytes(r.rx) + ' · ↑ ' + bytes(r.tx), 'num');
      fila('Tipo de red', CATEGORIA[r.categoria] ? 'red ' + CATEGORIA[r.categoria] : '');
      fila('MAC', r.mac && r.mac !== '' ? r.mac : '', 'mono');
      const etq = [h('span', { class: 'etq' }, TIPO_RED[r.tipo] || r.tipo)];
      if (r.principal) etq.push(h('span', { class: 'etq ok' }, 'salida a internet'));
      if (r.conectividad) etq.push(h('span', { class: 'etq ' + (r.conectividad === 'Internet' ? 'est' : 'pir') }, r.conectividad));
      return h('div', { class: 'caja red' + (r.principal ? ' principal' : '') }, h('div', { class: 'red-cab' }, h('b', null, titulo), h('div', { class: 'etiquetas' }, etq)), filas);
    }));
  }

  // Medir velocidad (módulo velocidad): la red escogida, el avance y el último resultado.
  let velo = null, veloT = 0;
  async function pintarMedir(forzar) {
    if (!forzar && velo && velo.estado !== 'midiendo' && Date.now() - veloT < 15000) return;
    veloT = Date.now();
    try { velo = await api('velocidad'); } catch (e) { velo = { estado: 'no' }; $('p-medir').disabled = true; $('p-medir-res').textContent = /^no existe$/.test(e.message) ? 'No disponible: la sección de medir velocidad no se cargó.' : 'No se pudo leer: ' + e.message; return; }
    const sel = $('p-medir-red'), redes = velo.redes || {}, elegida = sel.value;
    const opts = Object.keys(redes).map((k) => h('option', { value: k }, redes[k]));
    if (sel.options.length !== opts.length || [...sel.options].some((o, i) => o.value !== opts[i].value || o.textContent !== opts[i].textContent)) { sel.replaceChildren(...opts); if (redes[elegida]) sel.value = elegida; }
    const mid = velo.estado === 'midiendo'; $('p-medir').disabled = mid;
    $('p-medir-res').className = velo.estado === 'error' ? 'mal-t' : mid ? 'medio-t' : 'tenue';
    $('p-medir-res').textContent = mid ? 'Midiendo ' + (velo.titulo || '') + ' (' + (velo.fase === 'subida' ? 'subida' : 'bajada') + ')' + (velo.d ? ': bajada ' + bits(velo.d) : '') + (velo.u ? ' · subida ' + bits(velo.u) : '') + '…'
      : velo.estado === 'listo' ? (velo.titulo || '') + ' · ' + hora(velo.t) + ': bajada ' + bits(velo.d) + (velo.nota ? '; ' + velo.nota + '.' : ' y subida ' + bits(velo.u) + '.')
      : velo.estado === 'error' ? 'No se pudo medir ' + (velo.titulo || '') + ': ' + velo.error
      : 'Mide la bajada y la subida de una red sola (unos 15 s; gasta datos de esa red).';
  }
  $('p-medir').addEventListener('click', async () => {
    try { await api('velocidad', { red: $('p-medir-red').value }); pintarMedir(true); } catch (e) { aviso('No se pudo medir: ' + e.message); }
  });
  function pintarEstado() {
    let [nombre, clase] = FASES[est.fase] || [est.fase, ''];
    if (est.fase === 'conectado') nombre = 'Datos del celular';
    if (est.fase === 'detenido') { nombre = est.modo === 'monitor' ? 'Monitoreando' : 'En reposo'; clase = est.modo === 'monitor' ? 'est' : ''; }
    const color = clase === 'ok' ? 'var(--acento)' : clase === 'medio' ? 'var(--pirita)' : clase === 'mal' ? 'var(--mal)' : clase === 'est' ? 'var(--estructura)' : 'var(--tx3)';
    $('mini-punto').style.background = color;
    $('mini-texto').textContent = nombre;
    const mods = Array.isArray(est.modulos) ? est.modulos : [], malos = mods.filter((x) => x.error);
    $('mini-version').textContent = 'versión ' + (est.versionApp || '—') + (est.revision ? ' (' + est.revision + ')' : '') + ' · sing-box ' + est.version + (malos.length ? ' · ' + malos.length + (malos.length > 1 ? ' módulos con error' : ' módulo con error') : '');
    $('mini-version').title = mods.length ? 'Módulos del motor: ' + mods.map((x) => x.nombre + (x.error ? ' (' + x.error + ')' : '')).join(', ') : '';
    const bc = $('btn-conectar');
    bc.disabled = false;
    if (est.quiere) { bc.textContent = 'Apagar datos del celular'; bc.classList.add('alto'); }
    else { bc.textContent = 'Usar datos del celular'; bc.classList.remove('alto'); }
    $('reloj').textContent = est.fase === 'conectado' ? duracion(est.desde) : '';
    if (vista === 'panel') { pintarRedes(est.redes); pintarMedir(); }
    pintarAlertas();

    const pf = $('p-fase'); pf.textContent = nombre; pf.className = 'estado-grande ' + (clase === 'est' ? 'est' : clase);
    $('p-mensaje').textContent = est.fase === 'conectado' && est.desde ? 'Desde las ' + hora(est.desde) + ' · ' + duracion(est.desde)
      : est.fase === 'detenido' ? (est.adaptador ? est.adaptador : est.modo === 'monitor' ? 'Registrando el tráfico de la red actual.' : (est.ajustes.monitoreo ? 'Iniciando el monitoreo…' : 'El monitoreo de red está apagado.'))
      : est.mensaje;
    // Estado: red y salida a internet, TetherLibre, monitoreo, celular, consumo y último aviso.
    const salida = (est.redes || []).find((r) => r.tipo !== 'TetherLibre' && (r.puerta || []).length);
    const ipv4 = (r) => String((r.ipv4 || [])[0] || '').replace(/\/\d+$/, '');
    const hoyCel = est.hoyCel || {}, ses = est.sesion || {}, ult = (est.alertas || []).slice(-1)[0];
    const dato = (a, b, cls, titulo) => h('div', { class: 'dato' }, h('span', null, a), h('span', { class: cls || null, title: titulo || null }, b));
    $('p-estado').replaceChildren(
      dato('Red', est.red || '—'),
      salida ? dato('Salida a internet', [TIPO_RED[salida.tipo] || salida.tipo, ipv4(salida), 'puerta ' + salida.puerta[0]].filter(Boolean).join(' · ')) : null,
      dato('TetherLibre abierto', est.arranque ? 'desde las ' + hora(est.arranque) + ' · ' + corto(est.arranque) : '—'),
      dato('Monitoreo de red', !est.ajustes.monitoreo ? 'apagado' : est.modo ? 'registrando' : 'iniciando', !est.ajustes.monitoreo ? 'medio-t' : est.modo ? 'ok-t' : 'tenue'),
      dato('Datos del celular', est.fase === 'conectado' ? 'en uso' : est.quiere ? 'conectando' : 'apagados', est.fase === 'conectado' ? 'ok-t' : est.quiere ? 'medio-t' : 'tenue'),
      dato('Celular · esta conexión', bytes((est.celSesion.u || 0) + (est.celSesion.d || 0)), 'num'),
      dato('Hoy · por el celular', bytes((hoyCel.u || 0) + (hoyCel.d || 0)), 'num'),
      dato('Hoy · todas las redes', bytes(est.hoy.u + est.hoy.d) + ' (↓ ' + bytes(est.hoy.d) + ' · ↑ ' + bytes(est.hoy.u) + ')', 'num'),
      dato('Desde que se abrió', bytes((ses.u || 0) + (ses.d || 0)), 'num'),
      dato('Aplicaciones con tráfico hoy', String(est.appsHoy || 0), 'num'),
      dato('Último aviso', ult ? hora(ult.t) + ' · ' + ult.msg : 'ninguno', ult && ult.tipo === 'seguridad' ? 'mal-t corto' : 'corto', ult ? ult.msg : null));
    $('p-vd').textContent = bits(est.velocidad.d);
    $('p-vu').textContent = bits(est.velocidad.u);
    $('p-nc').textContent = est.conexiones;

    const c = est.celular || {};
    const filas = [];
    if (c.modelo) {
      filas.push(['Equipo', [c.marca, c.modelo].filter(Boolean).join(' ')]);
      if (c.android) filas.push(['Android', c.android]);
      filas.push(['Operador', c.operador || '—']);
      filas.push(['Red', c.red || '—']);
      if (c.bateria != null) filas.push(['Batería', c.bateria + ' %' + (c.cargando ? ' · cargando' : '')]);
      if (c.temperatura != null) filas.push(['Temperatura', nf1.format(c.temperatura) + ' °C']);
      const sn = c.senal;
      if (sn && sn.rsrp != null) {
        const cal = ['sin señal', 'débil', 'regular', 'buena', 'excelente'][sn.nivel] || '';
        filas.push(['Señal ' + sn.tipo, h('span', { class: sn.nivel >= 3 ? 'ok-t' : sn.nivel === 2 ? 'medio-t' : 'mal-t' }, sn.rsrp + ' dBm' + (sn.sinr != null ? ' · SINR ' + sn.sinr + ' dB' : '') + (cal ? ' · ' + cal : ''))]);
      }
      if (c.wifi) filas.push(['Wi-Fi del celular', 'conectado: el PC sale por ese Wi-Fi, no por el plan']);
    } else filas.push(['Equipo', 'Sin celular conectado']);
    const usbPc = (est.redes || []).some((r) => r.tipo === 'USB' && (r.puerta || []).length);
    const anclaje = c.anclaje || (c.modelo && usbPc ? 'Anclaje USB' : '');
    if (anclaje) filas.push(['Atención', h('span', { class: 'mal-t' }, 'El ' + anclaje + ' del celular está encendido. Apágalo: el operador lo cuenta como compartir datos y TetherLibre no lo necesita.')]);
    const lm = est.limite;
    if (lm && (lm.topeDia || lm.topeMes)) {
      const fila = (txt, v, tope) => { const p = v / tope; return [txt, h('span', { class: p >= 1 ? 'mal-t' : p >= 0.8 ? 'medio-t' : null }, bytes(v * 1048576) + ' de ' + bytes(tope * 1048576) + ' · ' + Math.round(p * 100) + ' %')]; };
      if (lm.topeDia) filas.push(fila('Límite de hoy', lm.dia, lm.topeDia));
      if (lm.topeMes) filas.push(fila('Ciclo desde el ' + fechaCorta(lm.desde).slice(0, 5), lm.mes, lm.topeMes));
    }
    $('p-celular').replaceChildren(...filas.map(([a, b]) => h('div', { class: 'dato' }, h('span', null, a), h('span', null, b))));
    // Sin el módulo celular el estado no trae «celApps»: con los datos del celular encendidos se dice en su lugar.
    const ca = est.celApps || {}, caMod = 'celApps' in est;
    $('p-celapps').hidden = caMod ? !ca.activo : !est.quiere;
    if (!caMod) { $('p-celapps-t').textContent = ''; $('p-celapps-lista').replaceChildren(h('div', { class: 'mal-t' }, 'No disponible: la sección de consumo del celular por aplicación no se cargó; vuelve a instalar la actualización.')); }
    if (ca.activo) {
      $('p-celapps-t').textContent = ca.error ? ca.error : ca.t ? 'actualizado ' + ca.t : 'leyendo…';
      const l = ca.lista || [];
      const filasC = l.map((x) => h('div', { class: 'dato' }, h('span', { class: x.uid === -5 ? 'mal-t' : null }, x.app),
        h('span', { class: 'num' + (x.uid === -5 ? ' mal-t' : '') }, bytes(x.d + x.u))));
      // Lo compartido por anclaje o punto de acceso se muestra siempre: en cero confirma que el operador no lo cuenta aparte.
      if (ca.t && !l.some((x) => x.uid === -5)) filasC.push(h('div', { class: 'dato' }, h('span', null, 'Compartir datos (anclaje o punto de acceso)'), h('span', { class: 'num ok-t' }, '0 B')));
      $('p-celapps-lista').replaceChildren(...(filasC.length ? filasC
        : [h('div', { class: 'tenue' }, 'El primer dato llega en un minuto.')]));
    }

    const s = est.seguridad || {};
    const dnsN = { cloudflare: 'Cloudflare', google: 'Google', quad9: 'Quad9' }[est.ajustes.dns] || est.ajustes.dns;
    const seg = [
      ['Panel local', s.bloqueada ? h('span', { class: 'mal-t' }, 'cerrado 2 min por intentos') : h('span', { class: 'ok-t' }, s.api)],
      ['Canal USB', h('span', { class: 'ok-t' }, s.canal)],
      ['Carpeta', h('span', { class: s.carpeta === 'blindada' ? 'ok-t' : 'mal-t' }, s.carpeta)],
      ['Integridad', h('span', { class: s.integridad === 'verificada' ? 'ok-t' : s.integridad === 'sin revisar' ? 'tenue' : 'mal-t' }, s.integridad)],
      ['DNS por el celular', 'cifrado · ' + dnsN],
      ['Modo discreto', est.ajustes.discreto ? 'activo' : 'apagado'],
      ['Intentos rechazados', h('span', { class: s.rechazos ? 'medio-t num' : 'num' }, String(s.rechazos))],
      ['Vigilancia de la red', !('vigilancia' in est) ? h('span', { class: 'mal-t' }, 'no disponible: la sección de seguridad no se cargó') : est.vigilancia ? h('span', { class: 'ok-t' }, 'cada minuto · ' + hora(est.vigilancia.t) + ' · ' + est.vigilancia.n + ' conexiones revisadas')
        : h('span', { class: 'tenue' }, est.listasMalware ? 'empezando' : 'espera las listas de malware')]
    ];
    $('p-seguridad').replaceChildren(...seg.map(([a, b]) => h('div', { class: 'dato' }, h('span', null, a), h('span', null, b))));

    dibujar(est.serieD || [], est.serieU || []);
    pintarAjustes();
  }

  $('btn-conectar').addEventListener('click', async () => {
    try { await api(est && est.quiere ? 'desconectar' : 'conectar', {}); await refrescarEstado(); }
    catch (e) { aviso('No se pudo cambiar la conexión: ' + e.message); }
  });
  $('p-reiniciar').addEventListener('click', async () => {
    const b = $('p-reiniciar'); b.disabled = true; b.textContent = 'Reiniciando…';
    try { await api('reiniciar-conexion', {}, 60000); await refrescarEstado(); }
    catch (e) { aviso('No se pudo reiniciar la conexión: ' + e.message); }
    finally { b.disabled = false; b.textContent = 'Reiniciar conexión'; }
  });

  // ---------- Gráfica de velocidad ----------
  // Lienzo nítido en pantallas con escala: ajusta el tamaño real al de la pantalla y lo deja limpio.
  function lienzo(cv) {
    const dpr = window.devicePixelRatio || 1, w = cv.clientWidth, alto = cv.clientHeight;
    cv.width = Math.round(w * dpr); cv.height = Math.round(alto * dpr);
    const g = cv.getContext('2d'); g.setTransform(dpr, 0, 0, dpr, 0, 0); g.clearRect(0, 0, w, alto);
    return { g, w, alto, css: getComputedStyle(document.documentElement) };
  }
  // Ejes con marcas redondas (1, 2 o 5 en la unidad que se muestra) y su valor a la izquierda; abajo, el tiempo.
  // enBits: velocidades (b/s, pasos de 1000); si no, bytes (pasos de 1024). tiempo: [[fracción 0–1, texto], …].
  // fmtPropio: otra unidad (por ejemplo ms) sin pasos de mil.
  function ejes(g, css, w, alto, maxV, enBits, tiempo, fmtPropio) {
    const mult = fmtPropio || !enBits ? 1 : 8, baseU = fmtPropio ? 1e12 : enBits ? 1000 : 1024, fmt = fmtPropio || (enBits ? bits : bytes);
    maxV = Math.max(maxV, fmtPropio ? 10 : baseU / mult); const dm = maxV * mult; let u = 1; while (dm / u >= baseU) u *= baseU;
    const bruto = dm / u / 4, p = Math.pow(10, Math.floor(Math.log10(bruto))), f = bruto / p;
    const paso = ((f <= 1 ? 1 : f <= 2 ? 2 : f <= 5 ? 5 : 10) * p * u) / mult, tope = Math.max(1, Math.ceil(maxV / paso)) * paso;
    const marcas = []; for (let v = 0; v <= tope + paso / 1e6; v += paso) marcas.push(v);
    g.font = '10.5px ' + css.getPropertyValue('--mono'); g.textBaseline = 'middle';
    const x0 = Math.ceil(Math.max(...marcas.map((v) => g.measureText(fmt(v)).width))) + 12, pie = tiempo ? 16 : 0, arriba = 8, abajo = alto - pie - 4;
    const y = (v) => abajo - (v / tope) * (abajo - arriba);
    marcas.forEach((v) => {
      const yy = Math.round(y(v)) + 0.5;
      g.strokeStyle = css.getPropertyValue(v ? '--linea' : '--linea2').trim(); g.lineWidth = 1;
      g.beginPath(); g.moveTo(x0, yy); g.lineTo(w, yy); g.stroke();
      g.fillStyle = css.getPropertyValue('--tx3').trim(); g.textAlign = 'right'; g.fillText(fmt(v), x0 - 6, yy);
    });
    if (tiempo) tiempo.forEach(([fr, t]) => {
      const xx = Math.round(x0 + fr * (w - x0)) + 0.5;
      g.strokeStyle = css.getPropertyValue('--linea').trim(); g.beginPath(); g.moveTo(xx, arriba); g.lineTo(xx, abajo); g.stroke();
      g.textAlign = fr === 0 ? 'left' : fr === 1 ? 'right' : 'center'; g.fillText(t, xx, alto - 8);
    });
    g.textAlign = 'left'; g.textBaseline = 'alphabetic';
    return { x0, y, abajo };
  }
  function dibujar(d, u) {
    const cv = $('grafica'); if (!cv || cv.offsetParent === null) return;
    const { g, w, alto, css } = lienzo(cv);
    const n = 120, { x0, y, abajo } = ejes(g, css, w, alto, Math.max(0, ...d, ...u), true, [[0, '−2 min'], [0.5, '−1 min'], [1, 'ahora']]);
    const linea = (serie, color, relleno) => {
      if (!serie.length) return;
      const x = (i) => w - ((serie.length - 1 - i) * (w - x0)) / (n - 1);
      g.beginPath(); serie.forEach((v, i) => (i ? g.lineTo(x(i), y(v)) : g.moveTo(x(i), y(v))));
      if (relleno) { g.lineTo(x(serie.length - 1), abajo); g.lineTo(x(0), abajo); g.closePath(); g.globalAlpha = 0.10; g.fillStyle = color; g.fill(); g.globalAlpha = 1;
        g.beginPath(); serie.forEach((v, i) => (i ? g.lineTo(x(i), y(v)) : g.moveTo(x(i), y(v)))); }
      g.strokeStyle = color; g.lineWidth = 1.5; g.stroke();
    };
    linea(d, css.getPropertyValue('--acento').trim(), true);
    linea(u, css.getPropertyValue('--estructura').trim(), false);
    if ((d.length || u.length) && est && est.medicion === 'contadores') {
      g.fillStyle = css.getPropertyValue('--tx3').trim(); g.textAlign = 'center'; g.textBaseline = 'top'; g.font = '12px ' + css.getPropertyValue('--sans');
      g.fillText('Total de la red con los contadores de Windows (sin detalle por aplicación mientras el túnel no abre)', (x0 + w) / 2, 4);
    }
    if (!d.length && !u.length) {
      g.fillStyle = css.getPropertyValue('--tx3').trim(); g.textAlign = 'center'; g.textBaseline = 'middle'; g.font = '13px ' + css.getPropertyValue('--sans');
      g.fillText(est && est.adaptador ? 'Sin medición: Windows no deja abrir el adaptador de TetherLibre (mira el aviso de arriba)' : 'Sin medición en este momento', (x0 + w) / 2, (abajo + 10) / 2);
    }
  }

  // ---------- Periodos e historial: cada sección puede mirar hoy, ayer, 7 o 30 días, todo o un día guardado ----------
  const PERIODOS = [['hoy', 'Hoy'], ['ayer', 'Ayer'], ['7d', '7 días'], ['30d', '30 días'], ['todo', 'Todo']];
  let diasHist = [], cargandoHist = 0, ultHist = 0, cargaVista = 0, brechas = [];
  const selectores = [];
  const diaHoy = () => new Date(Date.now() - new Date().getTimezoneOffset() * 60000).toISOString().slice(0, 10);
  const esFecha = (v) => /^\d{4}-\d{2}-\d{2}$/.test(v);
  function fechaDia(f) {
    try { return new Date(f + 'T12:00:00').toLocaleDateString('es-CO', { weekday: 'short', day: '2-digit', month: '2-digit' }).replace(/\./g, '').replace(',', ''); } catch (e) { return f; }
  }
  function textoPeriodo(v) {
    const t = { hoy: 'hoy', ayer: 'ayer', sesion: 'en esta sesión', '7d': 'en los últimos 7 días', '30d': 'en los últimos 30 días', todo: 'en todo el historial' };
    if (t[v]) return t[v];
    return v === diaHoy() ? 'hoy' : 'el ' + fechaDia(v);
  }
  const incluyeHoy = (v) => ['hoy', 'sesion', '7d', '30d', 'todo'].includes(v) || v === diaHoy();
  const leyendo = (n) => 'Leyendo ' + n + (n === 1 ? ' día guardado…' : ' días guardados…');
  function selectorPeriodo(id, conSesion, alCambiar) {
    const cont = $(id);
    let valor = 'hoy', firma = '';
    const botones = (conSesion ? [['sesion', 'Sesión']] : []).concat(PERIODOS).map(([v, t]) => h('button', { type: 'button', 'data-v': v }, t));
    const seg = h('div', { class: 'seg' }, ...botones);
    const sel = h('select', { class: 'dia-sel', 'aria-label': 'Ver un día guardado' });
    function llenarDias() {
      if (document.activeElement === sel) return;
      const lista = diasHist.filter((d) => d.fecha !== diaHoy());
      const f = lista.map((d) => d.fecha + d.u + d.d).join(',') + '|' + valor;
      if (f === firma) return;
      firma = f;
      sel.replaceChildren(h('option', { value: '' }, lista.length ? 'Otro día…' : 'Sin días anteriores'),
        ...lista.map((d) => h('option', { value: d.fecha }, fechaDia(d.fecha) + ' · ' + bytes(d.u + d.d))));
      sel.value = esFecha(valor) && lista.some((d) => d.fecha === valor) ? valor : '';
      sel.classList.toggle('activo', esFecha(valor));
    }
    function poner(v, avisar) {
      valor = v; firma = '';
      botones.forEach((b) => b.setAttribute('aria-pressed', b.dataset.v === valor ? 'true' : 'false'));
      llenarDias();
      if (avisar !== false) alCambiar(v);
    }
    seg.addEventListener('click', (e) => { const b = e.target.closest('button'); if (b) poner(b.dataset.v); });
    sel.addEventListener('change', () => { const v = sel.value; if (v) { sel.blur(); poner(v); } });
    cont.replaceChildren(seg, sel);
    poner('hoy', false);
    const s = { valor: () => valor, poner, llenarDias, cont };
    selectores.push(s);
    return s;
  }
  async function cargarHistorial(forzar) {
    if (!forzar && Date.now() - ultHist < (cargandoHist ? 3000 : 30000)) return;
    ultHist = Date.now();
    try {
      const r = await api('historial');
      diasHist = r.dias || []; cargandoHist = r.cargando || 0; brechas = aLista(r.brechas);
      selectores.forEach((x) => x.llenarDias());
      if (vista === 'panel') pintarHist();
    } catch (e) { /* la caída general la avisa refrescarEstado */ }
  }
  function pintarHist() {
    const dias = diasHist.slice(0, 30).reverse(), cont = $('p-hist');
    const elegido = topPeriodo.valor() === 'hoy' ? diaHoy() : topPeriodo.valor();
    if (!dias.length) {
      cont.replaceChildren(h('div', { class: 'tenue' }, cargandoHist ? leyendo(cargandoHist) : 'Todavía no hay días guardados.'));
      $('p-hist-fechas').replaceChildren(); $('p-hist-resumen').textContent = ''; return;
    }
    const max = Math.max(1, ...dias.map((d) => d.u + d.d + (d.win || 0)));
    cont.replaceChildren(...dias.map((d) => {
      const tot = d.u + d.d, cel = Math.min(tot, d.cu + d.cd), win = d.win || 0, nombre = d.fecha === diaHoy() ? 'hoy' : fechaDia(d.fecha);
      const txt = nombre + ': ' + bytes(tot) + (cel ? ', ' + bytes(cel) + ' por el celular' : '') + (d.top && d.top[0] ? '. La que más consumió: ' + d.top[0].app + ' (' + bytes(d.top[0].b) + ')' : '') +
        (d.sin ? '. Sin TetherLibre ' + lapso(d.sin) + (win ? ': Windows registró ' + bytes(win) : '') : '');
      const w = h('i', { class: 'win' }), resto = h('i', { class: 'resto' }), c = h('i', { class: 'cel' });
      w.style.height = ((win / max) * 100).toFixed(2) + '%';
      resto.style.height = (((tot - cel) / max) * 100).toFixed(2) + '%'; c.style.height = ((cel / max) * 100).toFixed(2) + '%';
      return h('button', { type: 'button', title: txt, 'aria-label': txt, 'aria-pressed': d.fecha === elegido ? 'true' : 'false',
        on: { click: () => topPeriodo.poner(d.fecha === diaHoy() ? 'hoy' : d.fecha) } }, w, resto, c);
    }));
    const etq = (d) => (d.fecha === diaHoy() ? 'hoy' : fechaDia(d.fecha));
    $('p-hist-fechas').replaceChildren(h('span', null, etq(dias[0])), h('span', null, dias.length > 2 ? etq(dias[Math.floor(dias.length / 2)]) : ''), h('span', null, dias.length > 1 ? etq(dias[dias.length - 1]) : ''));
    const t = dias.reduce((a, d) => a + d.u + d.d, 0), c = dias.reduce((a, d) => a + d.cu + d.cd, 0);
    $('p-hist-resumen').textContent = dias.length + (dias.length === 1 ? ' día: ' : ' días: ') + bytes(t) + ' · promedio ' + bytes(t / dias.length) + ' por día' +
      (c ? ' · por el celular ' + bytes(c) : '') + (cargandoHist ? ' · ' + leyendo(cargandoHist).toLowerCase() : '');
    pintarBrechas();
  }
  const lapso = (seg) => { const m = Math.round(seg / 60); return m < 60 ? m + ' min' : Math.floor(m / 60) + ' h ' + String(m % 60).padStart(2, '0') + ' min'; };
  function pintarBrechas() {
    $('p-brechas-c').hidden = !brechas.length;
    if (!brechas.length) return;
    llenar('p-brechas', ...brechas.map((b) => {
      const seg = (Date.parse(b.hasta) - Date.parse(b.desde)) / 1000;
      const reg = b.estado === 'listo' ? h('td', { class: 'num', 'data-v': b.total }, b.total ? bytes(b.total) : 'nada')
        : b.estado === 'error' ? h('td', { class: 'num mal-t', title: b.error }, 'no se pudo leer')
        : h('td', { class: 'num tenue', 'data-v': -1, title: 'Windows guarda el uso por horas: se consulta una hora después del lapso.' }, 'en espera');
      return h('tr', null, tdf(b.desde), tdf(b.hasta), h('td', { class: 'num', 'data-v': seg }, lapso(seg)), reg,
        h('td', null, aLista(b.apps).map((a) => a.app + ' ' + bytes(a.b)).join(' · ')));
    }));
  }

  // ---------- Aplicaciones ----------
  const appsPeriodo = selectorPeriodo('apps-periodo', true, () => refrescarVista(true));
  $('apps-buscar').addEventListener('input', () => pintarApps());
  let apps = [];
  function pintarApps() {
    const q = $('apps-buscar').value.trim().toLowerCase();
    const lista = apps.filter((a) => !q || a.app.toLowerCase().includes(q) || (a.ruta || '').toLowerCase().includes(q));
    const max = Math.max(1, ...lista.map((a) => a.u + a.d));
    $('apps-cuenta').textContent = cargaVista ? leyendo(cargaVista) : lista.length + ' aplicaciones';
    const filas = lista.map((a) => {
      const total = a.u + a.d;
      const barra = h('div', { class: 'barra' }, h('i')); barra.firstChild.style.width = ((total / max) * 100).toFixed(1) + '%';
      const bloqueable = /\.exe$/i.test(a.app);
      return h('tr', null,
        h('td', null, a.app, a.bloqueada ? [' ', h('span', { class: 'etq mal' }, 'bloqueada')] : null, a.red ? [' ', h('span', { class: 'etq' }, a.red === 'wifi' ? 'por Wi-Fi' : 'por el celular')] : null, a.ruta && a.ruta !== a.app ? h('span', { class: 'ruta' }, a.ruta) : null),
        h('td', { class: 'num', 'data-v': a.activas || 0 }, a.activas || ''),
        h('td', { class: 'num', 'data-v': a.d }, bytes(a.d)), h('td', { class: 'num', 'data-v': a.u }, bytes(a.u)), h('td', { class: 'num', 'data-v': total }, bytes(total)),
        h('td', { 'data-v': total }, barra),
        h('td', { class: 'num', 'data-v': a.cel || 0 }, a.cel ? bytes(a.cel) : '', a.limite ? h('span', { class: 'ruta' + (a.limitada ? ' mal-t' : '') }, (a.limitada ? 'límite alcanzado · ' : 'límite ') + nf1.format(a.limite) + ' MB') : null),
        h('td', { class: 'num' }, btnAcciones(() => itemsPrograma(a.app, a.ruta, bloqueable ? [
          { t: a.bloqueada ? 'Permitir con los datos del celular' : 'Bloquear con los datos del celular', fn: () => bloquear(a.app, !a.bloqueada) },
          ...(protegido(a.app) ? [] : [
            { t: (a.red ? '' : '✓ ') + 'Red: la que elija TetherLibre', fn: () => redApp(a.app, '') },
            { t: (a.red === 'celular' ? '✓ ' : '') + 'Red: siempre los datos del celular', fn: () => redApp(a.app, 'celular') },
            { t: (a.red === 'wifi' ? '✓ ' : '') + 'Red: siempre el Wi-Fi o cable', fn: () => redApp(a.app, 'wifi') }]),
          { campo: true, t: 'Límite diario con el celular (MB, 0 = sin límite)', valor: a.limite, marca: 'sin límite', paso: '50', fn: (v) => hacer({ accion: 'limite-app', app: a.app, mb: Number(v) || 0 }, Number(v) > 0 ? 'Límite de ' + v + ' MB por día para ' + a.app + ' con el celular.' : 'Límite quitado.') }] : []))));
    });
    llenar('apps-tabla', ...(filas.length ? filas : [h('tr', null, h('td', { class: 'vacio', colSpan: 8 }, cargaVista ? leyendo(cargaVista) : 'No hay tráfico registrado ' + textoPeriodo(appsPeriodo.valor()) + '.'))]));
  }
  // Red elegida para un programa: aplica con el celular conectado y una segunda red (Wi-Fi o cable).
  const redApp = (app, red) => hacer({ accion: 'red-app', app, red }, (r) => (red ? app + ' irá siempre por ' + (red === 'wifi' ? 'el Wi-Fi o cable' : 'los datos del celular') + ' (si esa red se cae, por la otra)'
    : app + ' vuelve a la red que elija TetherLibre') + (r && r.cuando === '' ? ' (ya estaba así).' : r && r.cuando === 'ya' ? '. La conexión se reinicia un momento.' : r && r.cuando ? '. Se aplica ' + r.cuando + '.' : '.'));
  async function bloquear(app, si) {
    try { await api('bloquear', { app, bloquear: si }); refrescarVista(true); refrescarEstado(); }
    catch (e) { aviso('No se pudo cambiar el bloqueo: ' + e.message); }
  }

  // ---------- Top del panel ----------
  const topPeriodo = selectorPeriodo('p-top-periodo', false, () => { refrescarVista(true); pintarHist(); });
  function pintarTop(lista, cargando) {
    $('p-top-titulo').textContent = 'Aplicaciones con más consumo ' + textoPeriodo(topPeriodo.valor());
    const top = lista.slice(0, 6), max = Math.max(1, ...top.map((a) => a.u + a.d));
    $('p-top').replaceChildren(...(top.length ? top.map((a) => {
      const barra = h('div', { class: 'barra' }, h('i')); barra.firstChild.style.width = (((a.u + a.d) / max) * 100).toFixed(1) + '%';
      return h('div', { class: 'top-app' }, h('div', { class: 'fila' }, h('span', null, a.app), h('span', { class: 'num' }, bytes(a.u + a.d))), barra);
    }) : [h('div', { class: 'tenue' }, cargando ? leyendo(cargando) : 'Sin tráfico registrado ' + textoPeriodo(topPeriodo.valor()) + '.')]));
  }

  // ---------- Conexiones ----------
  $('con-buscar').addEventListener('input', () => pintarCon());
  let cons = [];
  const llenarSelApps = (id, nombres, actual) => llenarSel(id, nombres.map((n) => [n, n]), actual, 'Todas las aplicaciones');
  // El motor (PowerShell) puede mandar un valor suelto donde se espera una lista: se normaliza siempre.
  const aLista = (x) => Array.isArray(x) ? x : x == null || x === '' ? [] : [x];
  function boton(texto, fn) { return h('button', { class: 'btn mini', on: { click: fn } }, texto); }
  let conApp = '', conVista = 'lista', conLimite = 400;
  $('con-app').addEventListener('change', (e) => { conApp = e.target.value; conLimite = 400; pintarCon(); });
  segmentado('con-vista', (v) => { conVista = v; pintarCon(); });
  function pintarCon() {
    const porApp = new Map();
    cons.forEach((c) => { const x = porApp.get(c.app) || { app: c.app, n: 0, d: 0, u: 0, hosts: new Set(), tcp: 0, udp: 0, protos: new Map(), inicio: null }; x.n++; x.d += c.d; x.u += c.u; x.hosts.add(c.host); if (c.red === 'udp') x.udp++; else x.tcp++;
      x.protos.set(c.proto, (x.protos.get(c.proto) || 0) + 1); if (c.inicio && (!x.inicio || c.inicio < x.inicio)) x.inicio = c.inicio; porApp.set(c.app, x); });
    const apps = [...porApp.values()].sort((a, b) => (b.u + b.d) - (a.u + a.d) || b.n - a.n);
    llenarSelApps('con-app', apps.map((a) => a.app), conApp);
    const q = $('con-buscar').value.trim().toLowerCase();
    if (conVista === 'grupos' && !conApp) {
      const filas = apps.filter((a) => !q || a.app.toLowerCase().includes(q)).map((a) => h('tr', null,
        h('td', null, a.app), h('td', { 'data-v': a.hosts.size }, a.hosts.size + (a.hosts.size === 1 ? ' servidor' : ' servidores')), h('td', { class: 'num', 'data-v': a.n }, a.n + (a.n === 1 ? ' conexión' : ' conexiones')),
        h('td', null, [a.tcp ? 'TCP ' + a.tcp : '', a.udp ? 'UDP ' + a.udp : ''].filter(Boolean).join(' · ')),
        h('td', null, [...a.protos.entries()].sort((x, y) => y[1] - x[1]).slice(0, 3).map((x) => nomProto(x[0])).join(', ')),
        h('td', { class: 'num', 'data-v': a.d }, bytes(a.d)), h('td', { class: 'num', 'data-v': a.u }, bytes(a.u)), h('td', { class: 'num', 'data-v': a.inicio ? Date.now() - Date.parse(a.inicio) : null }, corto(a.inicio)),
        h('td', { class: 'num' }, boton('Ver', () => { conApp = a.app; conVista = 'lista'; ponerSeg('con-vista', 'lista'); pintarCon(); }))));
      $('con-cuenta').textContent = apps.length + ' aplicaciones · ' + cons.length + ' conexiones abiertas';
      llenar('con-tabla', ...(filas.length ? filas : [h('tr', null, h('td', { class: 'vacio', colSpan: 9 }, 'No hay conexiones abiertas.'))]));
      $('con-mas').replaceChildren();
      return;
    }
    const lista = cons.filter((c) => (!conApp || c.app === conApp) && (!q || [c.app, c.host, c.ip, c.puerto, c.proto, nomProto(c.proto)].some((x) => String(x || '').toLowerCase().includes(q))))
      .sort((a, b) => (b.u + b.d) - (a.u + a.d));
    $('con-cuenta').textContent = lista.length + ' conexiones abiertas' + (conApp ? ' de ' + conApp : '');
    const filas = lista.slice(0, conLimite).map((c) => h('tr', null,
      h('td', null, c.app), h('td', null, c.host !== c.ip ? c.host : h('span', { class: 'tenue' }, 'sin nombre')),
      h('td', { class: 'mono' }, c.ip + ':' + c.puerto), h('td', null, h('span', { class: 'etq ' + (c.red === 'udp' ? 'est' : '') }, String(c.red).toUpperCase())),
      h('td', { 'data-v': c.proto || '' }, nomProto(c.proto), c.cliente ? h('span', { class: 'ruta' }, c.cliente) : null),
      h('td', { class: 'num', 'data-v': c.d }, bytes(c.d)), h('td', { class: 'num', 'data-v': c.u }, bytes(c.u)), h('td', { class: 'num', 'data-v': c.inicio ? Date.now() - Date.parse(c.inicio) : null }, corto(c.inicio)),
      h('td', { class: 'num nowrap' }, h('button', { class: 'btn mini peligro', title: 'Cortar esta conexión', on: { click: () => cerrar(c.id) } }, 'Cortar'), ' ', btnAcciones(() => itemsDestino(c.host, c.ip, c.app)))));
    llenar('con-tabla', ...(filas.length ? filas : [h('tr', null, h('td', { class: 'vacio', colSpan: 9 }, 'No hay conexiones abiertas.'))]));
    $('con-mas').replaceChildren(...(lista.length > conLimite ? [boton('Mostrar ' + Math.min(400, lista.length - conLimite) + ' más (' + (lista.length - conLimite) + ' sin mostrar)', () => { conLimite += 400; pintarCon(); })] : []));
  }
  async function cerrar(id) { try { await api('cerrar', { id }); refrescarVista(true); } catch (e) { aviso('No se pudo cortar la conexión: ' + e.message); } }

  // ---------- Servidores ----------
  const srvPeriodo = selectorPeriodo('srv-periodo', false, () => refrescarVista(true));
  $('srv-buscar').addEventListener('input', () => pintarSrv());
  let srvs = [], srvApp = '', srvLimite = 500, srvInfo = {};
  $('srv-app').addEventListener('change', (e) => { srvApp = e.target.value; srvLimite = 500; srvs = []; refrescarVista(true); });
  function pintarSrv() {
    const q = $('srv-buscar').value.trim().toLowerCase();
    const lista = srvs.filter((s) => !q || [s.host, ...aLista(s.ips), ...aLista(s.apps), ...aLista(s.puertos)].some((x) => String(x || '').toLowerCase().includes(q)));
    $('srv-cuenta').textContent = cargaVista ? leyendo(cargaVista) : lista.length + ' servidores' + (srvApp ? ' de ' + srvApp : '') + (srvInfo.aproximado ? ' · días anteriores: consumo total del servidor' : '');
    const filas = lista.slice(0, srvLimite).map((s) => h('tr', null,
      h('td', null, s.host), h('td', { class: 'mono' }, aLista(s.ips).join(', ')), h('td', null, aLista(s.apps).join(', ')),
      h('td', { class: 'mono' }, aLista(s.puertos).join(', ')), h('td', null, aLista(s.protos).map(nomProto).join(', ')), h('td', { class: 'num', 'data-v': s.n || 0 }, s.n || ''),
      h('td', { class: 'num', 'data-v': s.d }, bytes(s.d)), h('td', { class: 'num', 'data-v': s.u }, bytes(s.u)), h('td', { class: 'num', 'data-v': s.t ? Date.parse(s.t) : null }, fechaCorta(s.t)),
      h('td', { class: 'num' }, btnAcciones(() => itemsDestino(s.host, aLista(s.ips)[0] || (esIp(s.host) ? s.host : ''), '')))));
    llenar('srv-tabla', ...(filas.length ? filas : [h('tr', null, h('td', { class: 'vacio', colSpan: 10 }, cargaVista ? leyendo(cargaVista) : 'No hay servidores registrados ' + textoPeriodo(srvPeriodo.valor()) + (srvApp ? ' para ' + srvApp : '') + '.'))]));
    $('srv-mas').replaceChildren(...(lista.length > srvLimite ? [boton('Mostrar ' + Math.min(500, lista.length - srvLimite) + ' más (' + (lista.length - srvLimite) + ' sin mostrar)', () => { srvLimite += 500; pintarSrv(); })] : []));
  }

  // ---------- Acciones sobre lo que registra TetherLibre ----------
  let menuAbierto = null;
  function cerrarMenu() { if (menuAbierto) { menuAbierto.remove(); menuAbierto = null; } }
  document.addEventListener('click', (e) => { if (menuAbierto && !menuAbierto.contains(e.target)) cerrarMenu(); }, true);
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape') cerrarMenu(); });
  window.addEventListener('scroll', (e) => { if (menuAbierto && !menuAbierto.contains(e.target)) cerrarMenu(); }, true);
  function abrirMenu(boton, items) {
    cerrarMenu();
    const m = h('div', { class: 'menu', role: 'menu' });
    items.filter(Boolean).forEach((it) => {
      if (it.sep) { if (m.lastChild && !m.lastChild.classList.contains('menu-sep')) m.append(h('div', { class: 'menu-sep' })); return; }
      if (it.campo) {
        const inp = h('input', { type: 'number', min: '0', step: it.paso || '1', placeholder: it.marca || '' });
        if (it.valor != null) inp.value = it.valor;
        const ok = h('button', { class: 'btn mini cta', on: { click: async (e) => { e.stopPropagation(); cerrarMenu(); try { await it.fn(inp.value); } catch (er) { aviso(er.message); } } } }, it.boton || 'Guardar');
        inp.addEventListener('keydown', (e) => { if (e.key === 'Enter') ok.click(); });
        m.append(h('div', { class: 'menu-campo' }, h('span', null, it.t), h('div', null, inp, ok))); return;
      }
      const b = h('button', { class: 'menu-it' + (it.peligro ? ' peligro' : ''), role: 'menuitem' }, it.t);
      b.addEventListener('click', async (e) => {
        e.stopPropagation();
        if (it.confirmar && !b.dataset.ok) { b.dataset.ok = '1'; b.textContent = it.confirmar; b.classList.add('confirmar'); return; }
        cerrarMenu(); try { await it.fn(); } catch (er) { aviso(er.message); }
      });
      m.append(b);
    });
    if (m.lastChild && m.lastChild.classList.contains('menu-sep')) m.lastChild.remove();
    document.body.append(m);
    const r = boton.getBoundingClientRect(), w = m.offsetWidth, alto = m.offsetHeight;
    m.style.left = Math.max(8, Math.min(window.innerWidth - w - 8, r.right - w)) + 'px';
    m.style.top = (r.bottom + alto + 8 > window.innerHeight ? Math.max(8, r.top - alto - 4) : r.bottom + 4) + 'px';
    menuAbierto = m;
    const primero = m.querySelector('button, input'); if (primero) primero.focus();
  }
  const btnAcciones = (items) => h('button', { class: 'btn mini', 'aria-haspopup': 'menu', title: 'Acciones', on: { click: (e) => { e.stopPropagation(); abrirMenu(e.currentTarget, items()); } } }, 'Acciones ▾');
  // Una acción a la vez: el cortafuegos de Windows puede tardar varios segundos la primera vez.
  let haciendo = null;
  async function hacer(obj, ok) {
    if (haciendo) { aviso('Espera: todavía se está aplicando «' + haciendo + '».'); return null; }
    haciendo = obj.accion; aviso('Aplicando…');
    try {
      const r = await api('accion', obj, 60000);
      aviso(r && r.yaExistia ? 'Esa regla ya estaba en el cortafuegos: no se repitió.' : ok ? (typeof ok === 'function' ? ok(r) : ok) : '');
      refrescarVista(true); refrescarEstado(); if (vista === 'reglas') cargarReglas();
      return r;
    } finally { haciendo = null; }
  }
  const abrirWeb = (u) => avisarVentana('abrir:' + u);
  const esIp = (x) => /^[\d.]+$/.test(String(x || '')) || String(x || '').includes(':');
  async function virusTotal(app, ruta) {
    const r = await api('accion', { accion: 'huella', app, ruta });
    abrirWeb('https://www.virustotal.com/gui/file/' + r.sha256);
    aviso('Abriendo VirusTotal con la huella SHA-256 de ' + app + ' en tu navegador. Solo se consulta la huella; el archivo no se sube.');
  }
  function copiar(t) { navigator.clipboard.writeText(String(t)).then(() => aviso('Copiado: ' + t)).catch(() => aviso('No se pudo copiar.')); }
  function verServidores(app) { srvApp = app; srvLimite = 500; srvs = []; ir('servidores'); }
  function verConexiones(app) { conApp = app; conLimite = 400; conVista = 'lista'; ponerSeg('con-vista', 'lista'); ir('conexiones'); }
  const esExe = (a) => /\.exe$/i.test(a || '');
  // Programas de Windows y de TetherLibre que no se cierran ni se bloquean desde aquí (el motor también lo impide).
  const PROTEGIDOS = new Set(['system', 'idle', 'registry', 'smss', 'csrss', 'wininit', 'winlogon', 'services', 'lsass', 'lsaiso', 'svchost', 'explorer', 'dwm', 'fontdrvhost', 'sing-box',
    'powershell', 'pwsh', 'tetherlibre', 'adb', 'msedgewebview2', 'msmpeng', 'conhost', 'sihost', 'taskhostw', 'ctfmon', 'searchhost', 'startmenuexperiencehost', 'runtimebroker', 'spoolsv']);
  const protegido = (a) => PROTEGIDOS.has(String(a || '').replace(/\.exe$/i, '').toLowerCase());
  function itemsPrograma(app, ruta, extra) {
    return [...(extra || []),
      esExe(app) && !protegido(app) && { t: 'Bloquear en todas las redes (cortafuegos de Windows)', peligro: true, confirmar: 'Clic de nuevo para bloquear ' + app, fn: () => hacer({ accion: 'bloquear-programa', app, ruta }, app + ' quedó bloqueado en el cortafuegos de Windows con cualquier red, aunque TetherLibre esté cerrado. Se quita en Seguridad › Reglas y bloqueos.') },
      esExe(app) && !protegido(app) && (est && aLista(est.ajustes.juegos).includes(app)
        ? { t: 'Quitar de mis juegos', fn: () => hacer({ accion: 'desmarcar-juego', app }, app + ' ya no tiene prioridad de juego.') }
        : { t: 'Este es mi juego (prioridad en la red)', fn: () => hacer({ accion: 'marcar-juego', app }, app + ' marcado como juego: tendrá prioridad con los datos del celular. La conexión se reinicia un momento.') }),
      { sep: true },
      { t: 'Ver sus servidores', fn: () => verServidores(app) },
      { t: 'Ver sus conexiones abiertas', fn: () => verConexiones(app) },
      esExe(app) && { t: 'Abrir la ubicación del archivo', fn: () => hacer({ accion: 'ubicacion', app, ruta }) },
      esExe(app) && { t: 'Revisar en VirusTotal', fn: () => virusTotal(app, ruta) },
      { sep: true },
      esExe(app) && !protegido(app) && { t: 'Cerrar el programa', peligro: true, confirmar: '¿Cerrar ' + app + '? Clic de nuevo', fn: () => hacer({ accion: 'terminar', app }, (r) => app + ' cerrado (' + r.procesos + ' procesos).') }];
  }
  function itemsDestino(host, ip, app) {
    const dominio = host && !esIp(host) && !/^\(/.test(host) ? host : '';
    return [
      app && { t: 'Cortar todas las conexiones de ' + app, fn: () => hacer({ accion: 'cortar-app', app }, (r) => r.cortadas + ' conexiones cortadas.') },
      dominio && { t: 'Bloquear ' + dominio + ' y sus subdominios', peligro: true, fn: () => hacer({ accion: 'bloquear-dominio', dominio }, dominio + ' bloqueado mientras TetherLibre esté abierto (con Wi-Fi o cable, solo sus conexiones IPv4). Se quita en Seguridad › Reglas y bloqueos.') },
      ip && { t: 'Bloquear la IP ' + ip + ' (cortafuegos de Windows)', peligro: true, confirmar: 'Clic de nuevo para bloquear ' + ip, fn: () => hacer({ accion: 'bloquear-ip', ip }, 'Conexiones hacia ' + ip + ' bloqueadas en el cortafuegos de Windows.') },
      { sep: true },
      (dominio || ip) && { t: 'Medir ping', fn: () => api('juegos/medir', { host: dominio || ip }).then(() => aviso('Midiendo el ping a ' + (dominio || ip) + ': míralo en Juegos › Otros servidores.'), (e) => aviso('No se pudo medir: ' + e.message)) },
      ip && { t: 'Ver la IP en AbuseIPDB', fn: () => abrirWeb('https://www.abuseipdb.com/check/' + encodeURIComponent(ip)) },
      ip && { t: 'Ver quién es el dueño de la IP (ipinfo)', fn: () => abrirWeb('https://ipinfo.io/' + encodeURIComponent(ip)) },
      dominio && { t: 'Ver el dominio en VirusTotal', fn: () => abrirWeb('https://www.virustotal.com/gui/domain/' + encodeURIComponent(dominio)) },
      app && { t: 'Ver los servidores de ' + app, fn: () => verServidores(app) },
      { t: 'Copiar ' + (dominio || ip), fn: () => copiar(dominio || ip) }];
  }
  const AJUSTE_PUERTO = { 'TCP|3389': 'ms-settings:remotedesktop', 'TCP|7680': 'ms-settings:delivery-optimization' };
  function itemsPuerto(a) {
    const prog = a.programa && !/^PID |^Sistema$/.test(a.programa) ? a.programa + '.exe' : '';
    return [
      { t: 'Cerrar el puerto ' + a.proto + ' ' + a.puerto + ' (cortafuegos de Windows)', peligro: true, confirmar: 'Clic de nuevo para cerrar el puerto', fn: () => hacer({ accion: 'cerrar-puerto', puerto: a.puerto, proto: a.proto }, 'Puerto ' + a.proto + ' ' + a.puerto + ' cerrado para conexiones que llegan desde la red. Se quita en Seguridad › Reglas y bloqueos.') },
      AJUSTE_PUERTO[a.proto + '|' + a.puerto] && { t: 'Abrir el ajuste de Windows', fn: () => abrirWeb(AJUSTE_PUERTO[a.proto + '|' + a.puerto]) },
      prog && { sep: true },
      prog && { t: 'Abrir la ubicación de ' + prog, fn: () => hacer({ accion: 'ubicacion', app: prog }) },
      prog && { t: 'Revisar ' + prog + ' en VirusTotal', fn: () => virusTotal(prog, '') },
      prog && !protegido(prog) && { t: 'Cerrar ' + prog, peligro: true, confirmar: '¿Cerrar ' + prog + '? Clic de nuevo', fn: () => hacer({ accion: 'terminar', app: prog }, (r) => prog + ' cerrado (' + r.procesos + ' procesos).') }];
  }

  // Lleva a la sección donde se actúa sobre un aviso: «vista?clave=valor» (desde la notificación o el botón del aviso).
  function navegar(dest) {
    const [v, q] = String(dest || '').split('?'), p = new URLSearchParams(q || '');
    if (!TITULOS[v]) return;
    if (!grupoDe(v)) { aviso('La sección ' + TITULOS[v] + ' no se cargó: vuelve a instalar la actualización.'); return; }
    if (v === 'apps') { $('apps-buscar').value = p.get('buscar') || ''; }
    if (v === 'conexiones') { conApp = p.get('app') || ''; conLimite = 400; conVista = 'lista'; ponerSeg('con-vista', 'lista'); }
    if (v === 'servidores') { srvApp = p.get('app') || ''; srvs = []; }
    ir(v);
    if (v === 'exposicion' && p.get('revision')) setTimeout(() => $('x-rev-resumen').scrollIntoView({ behavior: 'smooth', block: 'start' }), 400);
  }

  // ---------- Exportar a CSV (se abre en Excel) ----------
  function descargarCsv(nombre, cab, filas) {
    const esc = (v) => { v = v == null ? '' : String(v).replace(/\s+/g, ' ').trim(); return /[;"\n]/.test(v) ? '"' + v.replace(/"/g, '""') + '"' : v; };
    const txt = '﻿' + [cab, ...filas].map((f) => f.map(esc).join(';')).join('\r\n');
    const a = h('a', { href: URL.createObjectURL(new Blob([txt], { type: 'text/csv;charset=utf-8' })), download: nombre + ' ' + new Date().toISOString().slice(0, 16).replace('T', ' ').replace(':', '-') + '.csv' });
    document.body.append(a); a.click(); setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 2000);
  }
  const mbx = (n) => (Number(n || 0) / 1048576).toFixed(3).replace('.', ',');
  $('apps-exportar').addEventListener('click', () => descargarCsv('TetherLibre aplicaciones', ['Aplicación', 'Ruta', 'Descarga (MB)', 'Subida (MB)', 'Total (MB)', 'Celular hoy (MB)', 'Conexiones activas', 'Bloqueada con el celular'],
    apps.map((a) => [a.app, a.ruta, mbx(a.d), mbx(a.u), mbx(a.d + a.u), mbx(a.cel), a.activas || 0, a.bloqueada ? 'sí' : 'no'])));
  $('con-exportar').addEventListener('click', () => descargarCsv('TetherLibre conexiones', ['Aplicación', 'Servidor', 'IP', 'Puerto', 'Red', 'Protocolo', 'Descarga (MB)', 'Subida (MB)', 'Inicio'],
    cons.filter((c) => !conApp || c.app === conApp).map((c) => [c.app, c.host, c.ip, c.puerto, c.red, nomProto(c.proto), mbx(c.d), mbx(c.u), c.inicio])));
  $('srv-exportar').addEventListener('click', () => descargarCsv('TetherLibre servidores', ['Servidor', 'IP', 'Aplicaciones', 'Puertos', 'Protocolo', 'Conexiones', 'Descarga (MB)', 'Subida (MB)', 'Último uso'],
    srvs.map((s) => [s.host, aLista(s.ips).join(' '), aLista(s.apps).join(' '), aLista(s.puertos).join(' '), aLista(s.protos).map(nomProto).join(' '), s.n || 0, mbx(s.d), mbx(s.u), s.t])));
  $('reg-exportar').addEventListener('click', async () => {
    try {
      let todo = [], desde = 0, total = 1;
      while (desde < total && desde < 40000) { const r = await api(rutaReg(desde)); todo = todo.concat(r.lista || []); total = r.total || 0; desde += 500; if (!(r.lista || []).length) break; }
      descargarCsv('TetherLibre registro', ['Fecha', 'Tipo', 'Mensaje'], todo.map((e) => [String(e.t).replace('T', ' '), e.tipo, e.msg]));
    } catch (e) { aviso('No se pudo exportar el registro: ' + e.message); }
  });

  // ---------- Avisos (programa nuevo, límites, seguridad) ----------
  let ultAlerta = Number(sessionStorage.getItem('tl-alerta') || -1);
  function pintarAlertas() {
    const l = est.alertas || [], max = l.reduce((m, a) => Math.max(m, a.id), 0);
    if (ultAlerta < 0 || max < ultAlerta) { ultAlerta = max; sessionStorage.setItem('tl-alerta', String(max)); return; }
    const nuevas = l.filter((a) => a.id > ultAlerta);
    if (!nuevas.length) return;
    const mostrar = nuevas.filter((a) => !modoJuego || importante(a)), ult = mostrar[mostrar.length - 1];
    if (ult) aviso(ult.msg, ult.ir, ult.seguro);
    mostrar.forEach((a) => avisarVentana('notificar:' + (a.ir || '') + '|' + a.msg));
    ultAlerta = max; sessionStorage.setItem('tl-alerta', String(max));
  }

  // ---------- Modo juego: una sola vista con lo importante; solo avisos de seguridad y de límites ----------
  const importante = (a) => a.tipo === 'seguridad' || /límite/i.test(a.msg || '');
  let modoJuego = localStorage.getItem('tl-juego') === '1', vistaAntes = 'panel', juegoDesde = 0;
  function ponerJuego(si) {
    modoJuego = si; try { localStorage.setItem('tl-juego', si ? '1' : '0'); } catch (e) { /* nada */ }
    document.body.classList.toggle('juego', si);
    $('btn-juego').setAttribute('aria-pressed', si ? 'true' : 'false'); $('btn-juego').textContent = si ? 'Salir del modo juego' : 'Modo juego';
    api('ajustes', { modoJuego: si }).catch(() => { });
    if (si) { if (vista !== 'juego') vistaAntes = vista; juegoDesde = est && est.alertas ? (est.alertas.slice(-1)[0] || { id: 0 }).id : 0; aviso(''); ir('juego'); }
    else ir(vistaAntes === 'juego' ? 'panel' : vistaAntes);
  }
  $('btn-juego').addEventListener('click', () => ponerJuego(!modoJuego));
  function pintarJuego() {
    if (!est) return;
    const j = juegos || {}, vivo = (j.enVivo || []).find((o) => o.resultado && o.resultado.mediana != null) || (j.enVivo || [])[0];
    const ctl = (j.referencias || []).find((o) => o.id === 'control'), pr = est.prioridad || {};
    // Con la prioridad activa, el ping que se muestra es el que la controla (al servidor de la partida o a 1.1.1.1).
    const vivoOk = vivo && vivo.resultado && vivo.resultado.mediana != null;
    const rp = !vivoOk && (pr.activa || pr.partida) ? resumenSerie(aLista(pr.serie)) : null;
    const o = vivo || ctl, r = rp || (o && o.resultado);
    $('jg-ping-t').textContent = rp ? 'Ping · ' + (pr.juego || 'internet') : vivo ? 'Ping · ' + vivo.juego : 'Ping a internet (sin partida abierta)';
    const pg = $('jg-ping'); pg.textContent = r && r.mediana != null ? nf1.format(r.mediana) + ' ms' : r ? 'midiendo…' : '—';
    pg.className = r && r.mediana != null ? clsPing(r.mediana) : '';
    $('jg-ping-d').textContent = rp ? (pr.medido ? (/^retardo/.test(pr.medido) ? pr.medido : 'medido a ' + pr.medido) : '') : vivo ? vivo.host + ':' + vivo.puerto : '';
    $('jg-jitter').textContent = r && r.jitter != null ? nf1.format(r.jitter) + ' ms' : '—';
    $('jg-perdida').textContent = r && r.perdida != null ? r.perdida + ' %' : '—';
    $('jg-vd').textContent = bits(est.velocidad.d); $('jg-vu').textContent = bits(est.velocidad.u);
    const hoyCel = est.hoyCel || {}, lm = est.limite;
    const dato = (a, b, cls) => h('div', { class: 'dato' }, h('span', null, a), h('span', { class: cls || null }, b));
    $('jg-estado').replaceChildren(dato('Red', est.red || '—'),
      dato('Datos del celular', est.fase === 'conectado' ? 'en uso · ' + duracion(est.desde) : est.quiere ? 'conectando' : 'apagados', est.fase === 'conectado' ? 'ok-t' : est.quiere ? 'medio-t' : 'tenue'),
      dato('Hoy por el celular', bytes((hoyCel.u || 0) + (hoyCel.d || 0)), 'num'),
      lm && lm.topeDia ? dato('Límite de hoy', Math.round((lm.dia / lm.topeDia) * 100) + ' %', lm.dia >= lm.topeDia ? 'mal-t' : lm.dia >= 0.8 * lm.topeDia ? 'medio-t' : 'num') : null,
      dato('Conexiones abiertas', String(est.conexiones), 'num'));
    const av = (est.alertas || []).filter((a) => a.id > juegoDesde && importante(a)).slice(-5).reverse();
    $('jg-avisos').replaceChildren(...(av.length ? av.map((a) => h('div', { class: 'dato' }, h('span', { class: 'tenue' }, hora(a.t)), h('span', { class: 'mal-t corto', title: a.msg }, a.msg)))
      : [h('div', { class: 'tenue' }, 'Ninguno desde que empezó el modo juego. Los demás avisos quedan en Seguridad › Registro.')]));
    $('jg-prio').replaceChildren(...datosPrio(pr));
    const top = aLista(pr.top);
    $('jg-top').replaceChildren(...(top.length ? top.map((a) => dato(a.app + (a.app === pr.app ? ' (juego)' : ''), '↓ ' + bits(a.d) + ' · ↑ ' + bits(a.u), 'num'))
      : [h('div', { class: 'tenue' }, 'prioridad' in est ? 'Ninguna aplicación está usando la red ahora.' : sinPrio())]));
    dibujarPing($('jg-prio-graf'), aLista(pr.serie));
    $('jg-redes').replaceChildren(...datosRedes(est.dosRedes));
  }
  // Sin el módulo prioridad el estado no trae «prioridad» ni «dosRedes»: se dice en su lugar y sus ajustes quedan apagados.
  // Si el módulo cargó pero su parte del estado falló, se dice el error (no que no se cargó).
  const errorMod = (n) => { const m = (Array.isArray(est && est.modulos) ? est.modulos : []).find((x) => x.nombre === n); return m && m.error && !/^no se cargó/.test(m.error) ? m.error : ''; };
  const sinPrio = () => errorMod('prioridad') ? 'No disponible por un error de la sección de prioridad: ' + errorMod('prioridad') : 'No disponible: la sección de prioridad del juego y dos redes no se cargó; vuelve a instalar la actualización.';
  const SIN_AJ_PRIO = ' Mientras tanto, «Dos redes» y «Prioridad del juego» se pueden apagar para que todo vaya por la red normal sin regulador.';
  // Dos redes: qué red lleva el juego, cuál lo demás y cómo está cada una (retardo HTTP medido cada 3 s en cada salida).
  function datosRedes(r) {
    const dato = (a, b, cls) => h('div', { class: 'dato' }, h('span', null, a), h('span', { class: cls || null }, b));
    if (est && !('dosRedes' in est)) return [dato('Estado', sinPrio(), 'mal-t')];
    if (!r || !est) return [];
    if (!r.encendida) return [dato('Estado', 'apagado en Ajustes: todo va por el celular', 'tenue')];
    if (est.modo !== 'celular') return [dato('Estado', 'se usa con los datos del celular encendidos', 'tenue')];
    if (!r.disponible) return [dato('Estado', 'conecta el PC también a un Wi-Fi o cable con internet para repartir las redes', 'tenue')];
    const seg = r.segunda || {}, nom = (k) => (k === 'wifi' ? (seg.tipo || 'Wi-Fi') + (seg.red ? ' · ' + seg.red : '') : 'Datos del celular');
    if (!r.activa) return [dato('Estado', 'midiendo las dos redes…', 'tenue')];
    const fila = (k, m) => !m ? dato(nom(k), 'midiendo…', 'tenue')
      : m.sinPing ? dato(nom(k), 'no responde ping: se reparte por velocidad', 'tenue')
      : dato(nom(k), m.caida || m.mediana == null ? 'sin respuesta' : 'ping ' + nf1.format(m.mediana) + ' ms · p95 ' + nf1.format(m.p95) + ' ms · jitter ' + nf1.format(m.jitter) + ' ms · pérdida ' + nf1.format(m.perdida) + ' %',
        m.caida || m.perdida > 2 || m.jitter > 30 ? 'mal-t' : m.p95 < 120 ? 'ok-t' : 'medio-t');
    const cap = (c) => (c && c.d > 0 ? bits(c.d) + ' / ' + bits(c.u) : 'sin medir'), otra = (k) => (k === 'wifi' ? 'celular' : 'wifi');
    const modo = r.juegoCelular ? 'celular solo para el juego' : { rapida: 'automático', compartir: 'compartir', separar: 'separadas' }[r.modo] || r.modo;
    const porque = r.failover ? ' (la otra red se cayó)' : r.congelada ? ' · fija durante la partida' : r.juegoCelular && r.juego === 'celular' ? ' (elegido en Ajustes)' : r.saturado && r.juego === 'celular' ? ' (otro equipo está llenando el Wi-Fi)' : '';
    return [dato('Reparto', modo),
      dato(r.masivo === r.juego ? 'Juego y descargas por' : 'Juego por', nom(r.juego) + porque, 'ok-t'),
      r.masivo !== r.juego ? dato('Descargas y demás apps por', nom(r.masivo) + (r.limite && r.masivo === 'wifi' ? ' (el celular llegó a su límite de datos)' : '')) : dato('Respaldo', nom(otra(r.juego))),
      r.descarga && r.descarga !== r.masivo ? dato('Torrents por', nom(r.descarga)) : null,
      r.reguladoWifi || (est.prioridad && est.prioridad.activa && est.prioridad.limD + est.prioridad.limU > 0) ? dato('Limitador', 'frena las descargas si sube el ping del juego', 'ok-t')
        : r.topeActivo ? dato('Descargas por el ' + (seg.tipo || 'Wi-Fi'), 'hasta ' + nf1.format(r.tope) + ' Mb/s mientras dura la partida') : null,
      r.saturado ? dato(seg.tipo || 'Wi-Fi', 'otro equipo de la casa lo está llenando', 'medio-t') : null,
      fila(r.juego, r[r.juego]), fila(otra(r.juego), r[otra(r.juego)]),
      dato('Velocidad', 'celular ' + cap(r.capCelular) + ' · ' + (seg.tipo || 'Wi-Fi') + ' ' + cap(r.capWifi) + (r.capWifiMedida ? ' (medida)' : ' (vista)'), 'num'),
      h('p', { class: 'tenue' }, 'Ping ICMP de cada red a 1.1.1.1, 8.8.8.8 y al servidor de la partida (si responde). La velocidad se mide en Panel › Medir velocidad.')].filter(Boolean);
  }

  // ---------- Prioridad del juego ----------
  function resumenSerie(s) {
    const v = s.slice(-30), ok = v.filter((x) => x >= 0); if (!ok.length) return null;
    const o = [...ok].sort((a, b) => a - b); let d = 0; for (let i = 1; i < ok.length; i++) d += Math.abs(ok[i] - ok[i - 1]);
    return { mediana: o[Math.floor(o.length / 2)], jitter: ok.length > 1 ? Math.round((10 * d) / (ok.length - 1)) / 10 : 0, perdida: Math.round((100 * (v.length - ok.length)) / v.length) };
  }
  function datosPrio(p) {
    const dato = (a, b, cls) => h('div', { class: 'dato' }, h('span', null, a), h('span', { class: cls || null }, b));
    if (est && !('prioridad' in est)) return [dato('Estado', sinPrio(), 'mal-t')];
    if (!p || !est) return [];
    const partida = p.partida ? dato('Partida registrada', p.partida.juego + ' · ' + duracion(p.partida.desde) + ' · en Juegos › Partidas', 'num') : null;
    if (!p.encendida) return [dato('Estado', 'apagada en Ajustes: solo se mide el ping de la partida', 'tenue'), partida].filter(Boolean);
    if (!p.disponible) return [dato('Estado', p.error || 'funciona con los datos del celular o con el monitoreo de red encendido', p.error ? 'mal-t' : 'tenue')];
    const dr = est.dosRedes || {};
    if ((!p.activa || !(p.limD + p.limU)) && dr.activa && dr.juego !== dr.masivo) return [dato('Estado', 'no hace falta frenar: el juego y las demás apps van por redes distintas', 'ok-t'), partida].filter(Boolean);
    if (!p.activa) return [dato('Estado', 'lista, esperando un juego', 'tenue'), dato('Se activa', 'al abrir un juego en línea o con el modo juego'), partida].filter(Boolean);
    const lim = (v) => (v > 0 ? bits(v) : 'libre');
    return [dato('Prioridad para', p.juego ? p.juego + (p.ip ? ' · ' + p.ip : '') : 'el modo juego', 'ok-t'),
      dato('Demás apps · bajada', bits(p.usoD) + ' de ' + lim(p.limD), 'num'),
      dato('Demás apps · subida', bits(p.usoU) + ' de ' + lim(p.limU), 'num'),
      dato('Límite', p.manual ? 'fijo (Ajustes)' : 'automático · ' + p.recortes + (p.recortes === 1 ? ' ajuste' : ' ajustes') + ' por ping alto'),
      dato('Ping que lo controla', p.actual != null ? nf1.format(p.actual) + ' ms' + (p.base != null ? ' · mínimo ' + nf1.format(p.base) + ' ms' : '') : 'midiendo…', p.actual != null ? clsPing(p.actual) : 'tenue'),
      p.cola != null ? dato('Cola de la red', nf1.format(p.cola) + ' ms · se frena por encima de ' + nf1.format(p.umbral) + ' ms', p.cola > p.umbral ? 'medio-t' : 'ok-t') : null,
      p.ahorro ? dato('Ahorro de datos del celular', p.ahorro, /cortaba|cortó|no se pudo|no lo permite/.test(p.ahorro) ? 'medio-t' : null) : null, partida].filter(Boolean);
  }
  function dibujarPing(cv, serie) {
    if (!cv || cv.offsetParent === null) return;
    const { g, w, alto, css } = lienzo(cv);
    const n = Math.max(60, serie.length), ok = serie.filter((v) => v >= 0);
    const { x0, y, abajo } = ejes(g, css, w, alto, Math.max(0, ...ok), false, [[0, '−2 min'], [0.5, '−1 min'], [1, 'ahora']], (v) => Math.round(v) + ' ms');
    const x = (i) => w - ((serie.length - 1 - i) * (w - x0)) / (n - 1);
    g.strokeStyle = css.getPropertyValue('--acento').trim(); g.lineWidth = 1.5; g.beginPath();
    let abierto = false;
    serie.forEach((v, i) => { if (v < 0) { abierto = false; return; } if (abierto) g.lineTo(x(i), y(v)); else { g.moveTo(x(i), y(v)); abierto = true; } });
    g.stroke();
    // Paquetes perdidos: marca roja abajo.
    g.fillStyle = css.getPropertyValue('--mal').trim() || 'red';
    serie.forEach((v, i) => { if (v < 0) g.fillRect(x(i) - 1.5, abajo - 6, 3, 6); });
  }

  // ---------- Reglas, límites y avisos en Ajustes ----------
  async function cargarReglas() {
    try {
      const [r, a] = await Promise.all([api('reglas'), api('apps?rango=hoy')]);
      const usoHoy = new Map((a.lista || []).map((x) => [x.app, x.cel || 0]));
      const filas = [
        ...(r.firewall || []).map((x) => h('tr', null, h('td', null, x.nombre.replace(/^TetherLibre · /, '')), h('td', null, 'Cortafuegos de Windows (' + x.direccion + ')'), h('td', null, 'Siempre, con cualquier red' + (x.activa ? '' : ' · desactivada')),
          h('td', { class: 'num' }, h('button', { class: 'btn mini', on: { click: () => hacer({ accion: 'quitar-regla', id: x.id }, 'Regla quitada.') } }, 'Quitar')))),
        ...(r.dominios || []).map((d) => h('tr', null, h('td', { class: 'mono' }, d), h('td', null, 'Dominio y subdominios'), h('td', null, 'Mientras TetherLibre está abierto, con cualquier red'),
          h('td', { class: 'num' }, h('button', { class: 'btn mini', on: { click: () => hacer({ accion: 'desbloquear-dominio', dominio: d }, d + ' desbloqueado.') } }, 'Quitar')))),
        ...(r.tunel || []).map((p) => h('tr', null, h('td', null, p), h('td', null, 'Programa'), h('td', null, 'Solo con los datos del celular'),
          h('td', { class: 'num' }, h('button', { class: 'btn mini', on: { click: () => bloquear(p, false).then(cargarReglas) } }, 'Quitar')))),
        ...(r.porLimite || []).map((p) => h('tr', null, h('td', null, p), h('td', null, 'Programa (pasó su límite)'), h('td', null, 'Con los datos del celular, hasta mañana'), h('td'))),
      ];
      llenar('aj-reglas', ...(filas.length ? filas : [h('tr', null, h('td', { class: 'vacio', colSpan: 4 }, 'Sin reglas. Se crean con el botón Acciones en Aplicaciones, Tráfico y Seguridad.'))]));
      const lim = Object.entries(r.limitesApp || {});
      llenar('aj-limapps', ...(lim.length ? lim.map(([app, mb]) => h('tr', null, h('td', null, app), h('td', { class: 'num' }, nf1.format(mb)), h('td', { class: 'num' }, bytes(usoHoy.get(app) || 0)),
        h('td', { class: 'num' }, h('button', { class: 'btn mini', on: { click: () => hacer({ accion: 'limite-app', app, mb: 0 }, 'Límite quitado.') } }, 'Quitar'))))
        : [h('tr', null, h('td', { class: 'vacio', colSpan: 4 }, 'Ningún límite por aplicación.'))]));
    } catch (e) { aviso('No se pudieron leer las reglas: ' + e.message); }
  }
  $('reg-recargar').addEventListener('click', cargarReglas);
  $('dom-agregar').addEventListener('click', async () => {
    const d = $('dom-nuevo').value.trim(); if (!d) return;
    try { await hacer({ accion: 'bloquear-dominio', dominio: d }, d + ' bloqueado con sus subdominios (con Wi-Fi o cable, solo sus conexiones IPv4).'); $('dom-nuevo').value = ''; } catch (e) { aviso(e.message); }
  });
  $('dom-nuevo').addEventListener('keydown', (e) => { if (e.key === 'Enter') $('dom-agregar').click(); });
  $('aj-nueva').addEventListener('click', async () => {
    try { await api('ajustes', { alertaNueva: est.ajustes.alertaNueva === false }); refrescarEstado(); } catch (e) { aviso('No se pudo guardar: ' + e.message); }
  });
  $('lim-guardar').addEventListener('click', async () => {
    const gb = (id) => Math.max(0, Number($(id).value) || 0) * 1024;
    try {
      await api('ajustes', { limiteCel: { dia: gb('lim-dia'), mes: gb('lim-mes'), corte: Math.min(28, Math.max(1, Number($('lim-corte').value) || 1)), accion: $('lim-accion').value } });
      $('lim-estado').textContent = 'Guardado.'; setTimeout(() => { $('lim-estado').textContent = ''; }, 3000); refrescarEstado();
    } catch (e) { aviso('No se pudo guardar: ' + e.message); }
  });
  function pintarLimites() {
    const l = est.ajustes.limiteCel || {}, act = document.activeElement;
    const poner = (id, v) => { if (act !== $(id)) $(id).value = v; };
    poner('lim-dia', l.dia ? +(l.dia / 1024).toFixed(2) : ''); poner('lim-mes', l.mes ? +(l.mes / 1024).toFixed(2) : '');
    poner('lim-corte', l.corte || 1); if (act !== $('lim-accion')) $('lim-accion').value = l.accion || 'avisar';
    $('aj-nueva').setAttribute('aria-checked', est.ajustes.alertaNueva !== false ? 'true' : 'false');
  }

  // ---------- Análisis (lo útil de Wireshark) ----------
  const NOMBRE_PROTO = { tls: 'TLS · HTTPS', quic: 'QUIC · HTTP/3', http: 'HTTP', dns: 'DNS', stun: 'STUN · llamadas y juegos', dtls: 'DTLS', ssh: 'SSH', rdp: 'Escritorio remoto',
    bittorrent: 'BitTorrent', ntp: 'NTP · hora', mdns: 'mDNS', ssdp: 'SSDP', dhcp: 'DHCP', dot: 'DNS sobre TLS', imaps: 'IMAP seguro', smtp: 'SMTP', tcp: 'TCP sin identificar', udp: 'UDP sin identificar' };
  function nomProto(p) { return NOMBRE_PROTO[p] || String(p || '').toUpperCase(); }
  let anSub = 'grafica', anDatos = null, modoGraf = 'vivo';
  function elegirAn(v, refrescar) {
    anSub = v; anDatos = null;
    document.querySelectorAll('.an-panel').forEach((x) => { x.hidden = x.dataset.sub !== v; });
    $('an-cuenta').textContent = '';
    $('an-periodo').hidden = v === 'dns' || v === 'captura';
    pintarFiltros(); pintarModo(); if (refrescar !== false) refrescarVista(true);
  }
  const anPeriodo = selectorPeriodo('an-periodo', false, () => {
    if (anSub === 'grafica' && modoGraf === 'vivo') modoGraf = 'periodo';
    anDatos = null; pintarModo(); refrescarVista(true);
  });
  segmentado('an-modo', (v) => { modoGraf = v; anDatos = null; pintarModo(); refrescarVista(true); });
  function pintarModo() {
    ponerSeg('an-modo', modoGraf);
    $('an-periodo').classList.toggle('inactivo', anSub === 'grafica' && modoGraf === 'vivo');
  }
  // Filtros de Análisis: los mismos controles en todas las pestañas (se recuerdan); cada pestaña usa los que le aplican.
  const AF = { app: '', proto: '', tipo: '', estado: '', red: '', min: '', q: '' };
  try { Object.assign(AF, JSON.parse(localStorage.getItem('tl-an-filtros') || '{}') || {}); } catch (e) { /* sin preferencia */ }
  const USA = { grafica: ['app', 'min', 'q'], protocolos: ['app', 'proto', 'red', 'min', 'q'], conversaciones: ['app', 'proto', 'red', 'min', 'q'],
    mapa: ['app', 'red', 'min', 'q'], dns: ['app', 'tipo', 'estado', 'q'], captura: [] };
  const usa = (k) => (USA[anSub] || []).includes(k);
  function guardarAF() { try { localStorage.setItem('tl-an-filtros', JSON.stringify(AF)); } catch (e) { /* nada */ } }
  const minBytes = () => Math.max(0, Number(String(AF.min).replace(',', '.')) || 0) * 1048576;
  const filtroActivo = (k) => usa(k) && (k === 'min' ? minBytes() > 0 : !!AF[k]);
  function pintarFiltros() {
    const u = USA[anSub] || [];
    $('an-filtros').hidden = !u.length;
    $('anf-app').hidden = !usa('app'); $('anf-proto').hidden = !usa('proto') && !usa('tipo'); $('anf-estado').hidden = !usa('estado');
    $('anf-red').hidden = !usa('red'); $('anf-min-c').hidden = !usa('min'); $('an-buscar').hidden = !usa('q');
    $('an-buscar').placeholder = anSub === 'grafica' ? 'Buscar aplicación' : anSub === 'dns' ? 'Buscar dominio, IP o aplicación' : 'Buscar IP, servidor, puerto o aplicación';
    if (document.activeElement !== $('an-buscar')) $('an-buscar').value = AF.q || '';
    if (document.activeElement !== $('anf-min')) $('anf-min').value = AF.min || '';
    $('anf-estado').value = AF.estado || '';
    ponerSeg('anf-red', AF.red || '');
    $('anf-app').classList.toggle('activo', filtroActivo('app')); $('anf-proto').classList.toggle('activo', filtroActivo('proto') || filtroActivo('tipo'));
    $('anf-estado').classList.toggle('activo', filtroActivo('estado')); $('anf-min-c').classList.toggle('activo', filtroActivo('min'));
    $('anf-limpiar').hidden = !u.some(filtroActivo);
  }
  // Opciones de un desplegable de filtro: se rehacen solo si cambiaron, para no cerrarlo mientras se usa.
  function llenarSel(id, opciones, actual, todas) {
    const sel = $(id), lista = actual && !opciones.some((o) => o[0] === actual) ? [...opciones, [actual, actual]] : opciones;
    const firma = todas + '\n' + lista.map((o) => o[0] + '=' + o[1]).join('\n');
    if (sel.dataset.firma !== firma) { sel.replaceChildren(h('option', { value: '' }, todas), ...lista.map(([v, t]) => h('option', { value: v }, t))); sel.dataset.firma = firma; }
    sel.value = actual || '';
  }
  const unicos = (l) => [...new Set(l.filter((x) => x != null && x !== ''))].sort((a, b) => String(a).localeCompare(String(b), 'es', { sensitivity: 'base' }));
  function opcionesFiltro(apps, protos, tipos) {
    llenarSel('anf-app', unicos(apps).map((a) => [a, a]), AF.app, 'Todas las aplicaciones');
    if (usa('tipo')) llenarSel('anf-proto', unicos(tipos).map((t) => [t, t]), AF.tipo, 'Todos los tipos');
    else llenarSel('anf-proto', unicos(protos).map((p) => [p, nomProto(p)]), AF.proto, 'Todos los protocolos');
  }
  const conTexto = (campos) => { const q = String(AF.q || '').trim().toLowerCase(); return !q || campos.some((x) => String(x == null ? '' : x).toLowerCase().includes(q)); };
  const cambioFiltro = () => { guardarAF(); pintarFiltros(); if (anDatos) pintarAn(); };
  let afTimer = null;
  $('an-buscar').addEventListener('input', (e) => { AF.q = e.target.value; clearTimeout(afTimer); afTimer = setTimeout(cambioFiltro, 150); });
  $('anf-min').addEventListener('input', (e) => { AF.min = e.target.value; clearTimeout(afTimer); afTimer = setTimeout(cambioFiltro, 250); });
  $('anf-app').addEventListener('change', (e) => { AF.app = e.target.value; cambioFiltro(); });
  $('anf-proto').addEventListener('change', (e) => { if (usa('tipo')) AF.tipo = e.target.value; else AF.proto = e.target.value; cambioFiltro(); });
  $('anf-estado').addEventListener('change', (e) => { AF.estado = e.target.value; cambioFiltro(); });
  segmentado('anf-red', (v) => { AF.red = v; cambioFiltro(); });
  $('anf-limpiar').addEventListener('click', () => { (USA[anSub] || []).forEach((k) => { AF[k] = ''; }); $('an-buscar').value = ''; $('anf-min').value = ''; cambioFiltro(); });
  const cuenta = (n, de, nombre) => (n === de ? de + ' ' + nombre : n + ' de ' + de + ' ' + nombre);
  pintarFiltros();
  // Sin el módulo analisis el motor responde 404 'no existe': se dice así en vez del error crudo.
  const apiAn = (q) => api('analisis?' + q).catch((e) => { throw e.message === 'no existe' ? new Error('la sección no se cargó; vuelve a instalar la actualización') : e; });
  async function cargarAn() {
    const sub = anSub;
    const r = encodeURIComponent(anPeriodo.valor());
    const d = sub === 'dns' ? await api('dns') : sub === 'captura' ? await api('captura').catch((e) => { if (e.message !== 'no existe') throw e; return { ausente: true, estado: 'apagada', error: 'La sección Captura no se cargó: vuelve a instalar la actualización.', archivos: [] }; }) : sub === 'mapa' ? await datosMapa(r)
      : sub === 'grafica' ? await apiAn('vista=grafica&rango=' + (modoGraf === 'vivo' ? 'vivo' : r))
      : await apiAn('vista=' + sub + '&rango=' + r);
    if (sub === anSub) { anDatos = d; cargaVista = (d && d.cargando) || 0; pintarAn(); }
  }
  const tdb = (n) => h('td', { class: 'num', 'data-v': n || 0 }, bytes(n || 0));
  const tdfTexto = (t) => (t && String(t).slice(0, 10) === diaHoy() ? String(t).slice(11, 16) : fechaCorta(t));
  const tdf = (t) => h('td', { class: 'num', 'data-v': t ? Date.parse(t) : null }, tdfTexto(t));
  const vacioFila = (n, txt) => [h('tr', null, h('td', { class: 'vacio', colSpan: n }, txt))];
  function pintarAn() {
    const d = anDatos; if (!d) return;
    if (anSub === 'grafica') return graficaApps(d);
    if (anSub === 'mapa') return pintarMapa(d);
    const L = Array.isArray(d) ? d : d.lista || [], per = textoPeriodo(anPeriodo.valor());
    const sinNada = (txt) => (cargaVista ? leyendo(cargaVista) : txt + ' ' + per + '.');
    const minB = usa('min') ? minBytes() : 0;
    if (anSub === 'protocolos') {
      opcionesFiltro(L.flatMap((x) => aLista(x.apps).map((a) => a.app)), L.map((x) => x.proto));
      // Con una aplicación elegida, cada protocolo muestra solo lo de esa aplicación.
      const filas = L.map((x) => {
        if (!AF.app) return { x, n: x.n, activas: x.activas, d: x.d, u: x.u, redes: aLista(x.redes) };
        const a = aLista(x.apps).find((o) => o.app === AF.app);
        return a ? { x, n: a.n, activas: null, d: a.d, u: a.u, redes: aLista(a.redes) } : null;
      }).filter((f) => f && (!AF.proto || f.x.proto === AF.proto) && (!AF.red || f.redes.includes(AF.red)) && f.u + f.d >= minB &&
        conTexto([f.x.proto, nomProto(f.x.proto), ...aLista(f.x.apps).map((a) => a.app)]));
      const max = Math.max(1, ...filas.map((f) => f.u + f.d));
      $('an-cuenta').textContent = cargaVista ? leyendo(cargaVista) : cuenta(filas.length, L.length, 'protocolos') + (AF.app ? ' · ' + AF.app : '');
      llenar('an-protos', ...(filas.length ? filas.map((f) => {
        const barra = h('div', { class: 'barra' }, h('i')); barra.firstChild.style.width = (((f.u + f.d) / max) * 100).toFixed(1) + '%';
        return h('tr', null, h('td', null, nomProto(f.x.proto), h('span', { class: 'ruta' }, f.x.proto + (f.redes.length ? ' · ' + f.redes.map((r) => r.toUpperCase()).join(' y ') : ''))), h('td', { class: 'num', 'data-v': f.n }, String(f.n)),
          h('td', { class: 'num', 'data-v': f.activas || 0 }, f.activas ? String(f.activas) : ''), tdb(f.d), tdb(f.u), tdb(f.u + f.d), h('td', { 'data-v': f.u + f.d }, barra));
      }) : vacioFila(7, L.length ? 'Ningún protocolo coincide con los filtros.' : sinNada('No hay tráfico registrado'))));
    } else if (anSub === 'conversaciones') {
      opcionesFiltro(L.flatMap((x) => aLista(x.apps)), L.map((x) => x.proto));
      const lista = L.filter((x) => (!AF.app || aLista(x.apps).includes(AF.app)) && (!AF.proto || x.proto === AF.proto) && (!AF.red || x.red === AF.red) &&
        x.u + x.d >= minB && conTexto([x.proto, nomProto(x.proto), x.ip, x.puerto, x.ip + ':' + x.puerto, x.host, ...aLista(x.apps)]));
      $('an-cuenta').textContent = cargaVista ? leyendo(cargaVista) : cuenta(lista.length, L.length, 'conversaciones');
      llenar('an-conv', ...(lista.length ? lista.slice(0, 600).map((x) => h('tr', null,
        h('td', null, nomProto(x.proto)), h('td', { 'data-v': x.red || '' }, x.red ? h('span', { class: 'etq ' + (x.red === 'udp' ? 'est' : '') }, x.red.toUpperCase()) : ''),
        h('td', { class: 'mono' + (x.ip.includes(':') ? ' v6' : '') }, (x.ip.includes(':') ? '[' + x.ip + ']' : x.ip) + (x.puerto ? ':' + x.puerto : '')), h('td', null, x.host && x.host !== x.ip ? x.host : h('span', { class: 'tenue' }, 'sin nombre')),
        h('td', null, aLista(x.apps).join(', ')), h('td', { class: 'num', 'data-v': x.n }, String(x.n)), tdb(x.d), tdb(x.u), tdb(x.u + x.d), tdf(x.desde), tdf(x.hasta)))
        : vacioFila(11, L.length ? 'Ninguna conversación coincide con los filtros.' : sinNada('No hay conversaciones registradas'))));
    } else if (anSub === 'dns') {
      $('an-dns-sw').setAttribute('aria-checked', d.activo ? 'true' : 'false');
      const ESTADO = { 0: ['ok', 'ok'], 9003: ['no existe', 'mal'], 9501: ['sin registros', ''], 1460: ['tiempo agotado', 'mal'], 1223: ['cancelada', ''] };
      const todo = aLista(d.lista);
      opcionesFiltro(todo.map((x) => x.app), [], todo.map((x) => x.tipo));
      const lista = todo.filter((x) => (!AF.app || x.app === AF.app) && (!AF.tipo || x.tipo === AF.tipo) &&
        (!AF.estado || (AF.estado === 'ok' ? Number(x.estado) === 0 : Number(x.estado) !== 0)) && conTexto([x.app, x.nombre, x.tipo, ...aLista(x.ips)]));
      $('an-cuenta').textContent = cuenta(lista.length, todo.length, 'consultas');
      llenar('an-dns', ...(lista.length ? lista.slice(0, 800).map((x) => {
        const e = ESTADO[x.estado] || ['error ' + x.estado, 'mal'];
        const ips = aLista(x.ips);
        return h('tr', null, h('td', { class: 'num', 'data-v': Date.parse(x.t) }, hora(x.t)), h('td', null, x.app), h('td', { class: 'mono' }, x.nombre), h('td', null, x.tipo),
          h('td', { class: 'mono' }, ips.slice(0, 3).join(', ') + (ips.length > 3 ? ' +' + (ips.length - 3) : '')), h('td', null, h('span', { class: 'etq ' + e[1] }, e[0])));
      }) : vacioFila(6, todo.length ? 'Ninguna consulta coincide con los filtros.' : d.error ? 'No se pudo leer el registro DNS de Windows: ' + d.error : d.activo ? 'Esperando consultas…' : 'Enciende el registro para ver las consultas DNS.')));
    } else if (anSub === 'captura') {
      const grab = d.estado === 'grabando', guard = d.estado === 'guardando';
      $('cap-estado').textContent = grab ? 'Grabando desde ' + hora(d.desde) + ' · ' + bytes(d.bytes) : guard ? 'Guardando el archivo…' : d.error ? d.error : 'Sin captura';
      $('cap-estado').className = grab ? 'ok-t' : d.error ? 'mal-t' : '';
      $('cap-iniciar').disabled = grab || guard || !!d.ausente; $('cap-detener').disabled = !grab; $('cap-carpeta').disabled = !!d.ausente;
      llenar('cap-lista', ...((d.archivos || []).length ? d.archivos.map((f) => h('tr', null, h('td', { class: 'mono' }, f.nombre), tdb(f.bytes), tdf(f.t),
        h('td', { class: 'num' }, h('button', { class: 'btn mini', on: { click: () => abrirCaptura(f.nombre) } }, 'Ver'))))
        : vacioFila(4, d.ausente ? 'No disponible.' : 'Todavía no hay capturas guardadas.')));
    }
  }
  // ---------- Mapa: país de cada IP con la base de DB-IP (CC BY 4.0) y el mapa de Natural Earth (dominio público) ----------
  const MAPA = {"w":1000,"h":394,"p":{"FJ":"M1000 278 1000 279 998 280 996 281 996 280 997 279 998 279 1000 278ZM995 282 995 281 996 282 996 284 994 284 993 284 992 283 994 282 995 282ZM1 278 0 279 0 278 1 278Z","TZ":"M594 236 595 236 605 242 605 244 609 246 608 250 608 251 610 252 610 253 609 255 609 256 609 257 610 259 611 261 612 262 610 264 607 265 605 265 604 265 602 266 601 266 598 265 596 265 595 262 594 260 594 259 591 259 589 258 588 258 587 257 585 257 584 253 582 251 582 250 582 248 581 246 583 246 584 245 585 243 585 242 585 241 585 240 586 238 584 236 585 236 589 236 594 236Z","EH":"M476 157 476 161 467 161 467 168 464 169 464 170 464 174 453 174 453 175 453 174 459 174 459 173 460 171 461 168 465 165 467 161 468 159 471 158 472 159 473 159 474 158 476 158 476 157Z","CA":"M159 97 158 97 153 94 151 93 146 92 144 90 145 88 141 87 141 85 137 83 137 81 139 80 139 78 134 76 131 73 130 71 127 70 125 69 124 67 121 68 118 70 116 68 114 67 111 66 108 66 108 50 108 40 114 40 118 42 121 42 123 41 127 40 131 40 135 39 139 38 141 40 143 39 144 38 146 38 151 40 154 38 155 41 158 40 159 39 163 39 167 41 173 42 177 42 180 42 184 43 180 45 185 45 192 45 195 44 198 46 201 45 198 44 200 43 203 42 205 42 207 43 210 44 213 44 218 45 222 45 227 45 226 43 229 43 233 44 233 46 235 44 237 44 238 41 235 40 232 39 232 36 236 34 239 34 242 35 246 38 243 40 248 40 248 43 252 41 256 43 255 45 257 47 260 45 262 42 262 39 266 39 270 40 274 41 274 43 272 44 274 46 274 47 268 49 265 49 262 48 261 50 258 52 257 53 254 55 250 55 248 57 248 58 245 59 241 61 238 64 237 66 237 70 241 70 242 73 244 75 248 74 253 75 255 76 257 78 261 79 264 80 268 80 271 80 271 83 272 85 274 88 278 91 280 90 282 87 280 83 278 81 283 80 286 78 287 76 287 74 285 72 282 70 285 67 284 65 283 60 285 60 290 60 293 61 295 60 297 61 301 62 302 64 307 64 307 66 308 70 310 70 312 72 316 70 319 67 321 66 323 68 326 72 329 75 328 77 332 78 335 80 339 81 341 82 342 84 344 84 345 85 345 88 343 90 341 91 337 91 333 94 329 94 323 94 318 94 316 94 313 96 310 97 306 101 302 103 305 103 309 99 315 97 319 97 322 98 319 100 320 103 321 105 325 106 329 106 332 103 332 105 334 106 330 108 324 109 322 110 318 112 316 112 316 110 321 108 317 108 314 108 312 106 312 103 310 102 309 102 308 102 306 104 305 106 304 107 303 107 302 108 301 108 296 108 292 108 291 109 288 111 287 112 284 112 281 112 280 113 281 113 281 114 277 116 274 116 271 118 270 118 269 117 269 116 270 115 271 114 272 112 271 110 271 107 268 106 268 105 267 105 266 105 266 104 265 104 264 103 262 102 260 101 257 100 255 99 252 100 251 100 248 99 245 100 243 99 240 98 238 98 237 98 237 96 236 96 236 97 230 97 220 97 211 97 203 97 194 97 186 97 178 97 175 97 167 97 159 97ZM267 60 269 59 273 59 269 61 267 61 267 60ZM278 31 275 30 275 29 277 28 283 29 288 30 288 31 285 31 282 31 279 31 278 31ZM277 61 278 60 279 60 280 61 279 62 278 62 277 61ZM240 25 238 26 234 26 231 25 233 24 237 23 239 24 240 25ZM239 18 238 18 233 18 232 17 238 17 240 18 239 18ZM231 15 235 16 234 17 230 17 227 16 226 15 226 14 230 14 231 15ZM255 27 251 26 243 25 242 24 242 23 239 21 233 21 230 20 231 19 237 19 240 20 246 20 248 21 247 22 250 23 252 23 256 23 260 24 264 23 270 23 275 23 278 24 278 25 277 26 272 27 269 26 261 27 255 27ZM191 16 195 17 194 18 189 18 185 17 187 17 191 16ZM192 14 195 15 192 16 187 16 187 15 190 14 192 14ZM346 91 344 93 342 95 344 94 346 95 345 96 347 96 349 96 351 97 351 99 353 98 353 100 354 101 353 104 351 104 350 103 350 101 349 101 346 103 344 103 346 102 344 101 341 101 335 101 335 100 337 99 335 99 338 97 341 92 342 91 345 90 346 90 346 91ZM267 52 270 53 273 54 273 56 276 55 277 56 275 57 271 57 269 55 266 57 262 58 261 57 258 57 260 55 260 53 261 51 263 51 264 52 265 52 267 52ZM281 32 284 31 290 33 294 34 294 35 299 35 302 36 309 37 311 39 314 41 309 42 315 44 320 45 324 47 328 48 327 50 322 53 319 52 315 49 311 49 311 51 314 52 317 54 319 54 320 57 319 59 316 58 309 56 313 59 316 60 316 61 309 60 303 59 299 57 300 56 296 55 292 54 284 55 282 54 284 52 289 52 295 52 294 51 295 49 298 46 297 45 296 44 292 43 286 42 288 41 285 40 283 39 281 38 279 39 274 40 264 39 258 38 254 38 251 37 254 36 250 35 249 33 252 30 254 29 262 28 260 30 262 32 264 30 271 28 276 31 276 33 281 32ZM237 27 243 27 249 28 244 31 241 31 238 33 235 33 233 31 233 29 235 28 237 27ZM159 22 163 20 169 18 173 18 177 18 177 20 175 21 172 21 167 22 163 22 159 22ZM131 83 134 83 133 86 136 88 135 88 133 87 132 86 130 85 130 84 130 83 131 83ZM207 13 212 13 220 14 222 16 223 17 219 17 214 16 208 16 211 15 207 14 207 13ZM157 99 156 99 151 98 150 97 148 96 147 95 144 94 143 93 143 92 146 93 148 93 151 94 152 95 153 96 156 97 157 99ZM162 27 166 27 173 27 176 28 179 29 176 30 169 32 165 34 165 35 158 36 157 35 150 34 151 33 153 30 156 29 153 27 162 27ZM201 23 203 22 206 22 206 24 205 25 195 25 188 27 184 27 184 26 189 25 177 25 173 24 177 22 179 21 187 22 192 23 197 24 193 21 196 20 198 20 199 22 201 23ZM204 30 207 31 209 34 210 36 214 38 219 39 219 40 215 40 216 41 215 42 210 42 206 41 202 41 197 42 190 43 185 43 184 42 180 41 177 41 174 39 176 39 180 38 184 38 188 38 182 37 176 37 172 37 171 36 177 35 173 35 168 35 171 32 173 31 180 30 183 30 181 32 188 31 192 32 195 31 197 32 199 34 201 33 199 30 201 30 204 30ZM221 31 218 30 221 28 225 29 230 28 230 29 228 31 232 32 231 34 227 35 224 35 222 34 215 32 215 31 221 31ZM204 29 208 29 210 29 207 31 203 29 204 29ZM226 20 229 22 229 23 227 25 223 25 220 25 220 23 215 23 215 21 218 21 222 20 226 21 226 20ZM233 9 235 9 238 8 237 8 243 8 247 9 252 10 256 10 258 12 262 13 258 14 253 16 248 16 242 16 239 15 239 14 241 13 236 13 233 12 231 11 233 9ZM246 6 250 5 253 5 258 5 262 4 266 4 269 5 271 3 275 3 280 2 288 2 290 3 298 2 304 2 310 2 317 3 323 3 328 4 328 5 321 6 315 6 312 7 318 7 312 9 307 9 302 12 297 12 295 13 286 13 290 13 288 14 291 15 288 16 284 17 282 18 278 19 279 19 284 19 284 20 276 22 269 21 261 21 257 21 251 21 251 20 256 19 255 17 257 17 264 18 260 16 256 16 258 15 263 14 264 13 260 12 259 10 266 11 268 11 273 10 266 10 257 10 252 9 249 8 246 7 246 6ZM291 46 289 47 286 47 285 46 287 44 289 44 291 44 291 46ZM233 40 234 41 233 42 229 41 227 42 223 41 225 40 227 38 230 39 232 40 233 40ZM321 95 322 95 325 95 328 96 328 97 327 97 323 96 321 95ZM322 103 323 104 325 104 328 104 326 105 325 106 322 104 321 104 322 103Z","US":"M159 97 167 97 175 97 178 97 186 97 194 97 203 97 211 97 220 97 230 97 236 97 236 96 237 96 237 98 238 98 240 98 243 99 245 100 248 99 251 100 252 100 255 99 257 100 260 101 262 102 264 103 265 104 266 104 266 105 267 105 268 105 268 106 271 107 271 110 272 112 271 114 270 115 269 116 269 117 270 118 271 118 274 116 277 116 281 114 281 113 280 113 281 112 284 112 287 112 288 111 291 109 292 108 296 108 301 108 302 108 303 107 304 107 305 106 306 104 308 102 309 102 310 102 312 103 312 106 314 108 314 109 311 110 308 111 305 112 304 114 303 114 303 116 304 117 305 117 305 116 306 117 306 118 304 118 302 118 300 119 299 119 298 119 295 120 299 119 300 120 296 120 294 120 295 120 294 121 295 121 294 123 292 125 292 124 291 124 290 124 291 125 291 126 292 127 291 128 289 130 290 128 288 127 288 125 287 126 288 128 286 127 288 128 288 131 289 131 289 132 290 135 288 137 285 137 283 139 282 139 280 140 280 141 277 143 275 144 274 146 274 148 274 150 275 152 276 154 276 155 278 159 278 161 277 162 277 163 276 164 275 163 274 162 273 161 272 159 270 157 270 156 270 154 270 152 267 150 266 150 264 151 263 151 262 150 260 149 257 149 254 149 252 149 251 150 252 150 252 151 252 152 251 152 250 152 248 152 245 151 243 151 241 151 239 151 237 151 234 154 232 155 230 156 230 157 230 159 230 161 229 162 227 161 225 160 224 159 224 157 222 155 221 154 220 152 218 151 215 151 214 153 211 152 210 151 209 150 208 148 207 147 205 146 204 145 199 145 199 146 197 146 192 146 185 144 181 143 181 142 178 143 175 143 174 142 172 140 171 140 171 139 169 139 168 138 166 138 165 137 165 136 162 133 160 129 160 128 158 127 156 125 156 123 154 121 155 119 155 117 154 115 155 112 155 109 156 107 155 103 154 101 154 99 158 100 159 103 160 102 160 100 159 97ZM68 178 69 178 70 179 69 180 68 180 68 181 67 180 66 179 67 178 67 177 68 178ZM67 176 66 176 65 176 65 175 66 175 67 176ZM65 175 64 175 63 175 63 174 65 175ZM61 173 62 174 61 174 60 174 60 173 61 173ZM57 172 57 173 56 172 57 172ZM38 66 40 66 40 67 38 67 37 67 35 66 38 66ZM74 72 76 72 77 73 75 75 72 76 71 75 70 74 73 73 74 72ZM108 40 108 50 108 66 111 66 114 67 116 68 118 70 121 68 124 67 125 69 127 70 130 71 131 73 134 76 139 78 139 80 137 81 136 80 133 79 133 77 129 75 128 72 125 72 120 72 117 71 111 68 109 67 104 66 100 67 95 65 91 64 88 65 89 67 87 67 84 67 82 68 79 69 78 67 79 65 82 64 82 63 78 65 76 66 72 68 74 70 72 72 69 73 66 74 65 75 61 76 60 78 57 79 55 79 52 80 49 80 47 81 42 82 45 80 48 80 51 78 54 78 55 77 59 75 60 74 62 73 62 71 64 70 61 71 60 70 58 71 56 70 56 71 55 69 52 70 50 70 50 69 50 68 49 67 45 67 43 66 41 65 41 64 39 62 40 61 42 59 43 58 45 58 47 58 49 57 51 57 53 56 53 55 51 54 53 53 52 53 49 54 48 55 46 54 42 54 38 54 37 53 33 51 37 50 43 48 45 48 45 50 51 50 49 48 45 47 43 46 41 44 37 43 38 42 43 42 47 41 47 39 50 38 53 38 58 36 61 37 65 35 69 36 71 37 72 36 77 37 81 38 84 37 90 38 95 39 97 39 101 38 105 39 108 40ZM23 56 25 57 26 56 29 57 31 58 29 58 27 58 26 57 23 57 23 56Z","KZ":"M743 97 741 98 738 99 738 102 737 103 731 102 729 107 728 107 722 109 725 113 723 114 723 116 721 115 720 114 716 114 711 114 710 114 706 113 705 114 704 115 700 114 698 115 697 116 696 116 692 118 691 120 690 120 689 119 685 119 685 117 683 117 684 114 680 112 676 112 672 112 670 110 667 109 663 107 655 108 655 119 654 119 652 117 650 116 647 116 646 117 646 115 646 114 643 114 641 111 640 110 640 109 642 110 643 108 645 107 647 108 648 105 647 103 645 103 642 103 639 104 636 104 635 104 635 103 633 101 631 101 629 99 631 97 630 96 632 93 635 95 635 93 641 90 645 90 651 92 655 93 658 92 662 91 666 93 666 92 670 92 671 91 667 89 669 88 669 87 671 86 669 84 671 83 681 82 682 82 689 81 692 79 697 80 698 83 701 82 704 83 704 85 707 85 714 82 713 83 716 85 722 92 724 91 728 92 732 91 733 92 734 94 736 94 738 95 741 95 743 97Z","UZ":"M655 119 655 108 663 107 667 109 670 110 672 112 676 112 680 112 684 114 683 117 685 117 685 119 689 119 690 120 691 120 692 118 696 116 697 116 698 116 696 118 698 119 700 118 703 120 699 122 697 122 696 122 696 121 696 120 693 120 692 122 690 124 688 123 687 125 689 125 690 127 688 130 686 130 685 130 685 128 681 127 678 125 676 124 673 122 672 119 671 119 668 119 667 118 667 116 663 115 661 116 658 117 659 119 655 119Z","PG":"M892 241 896 242 902 244 904 245 905 247 906 249 910 250 911 252 908 252 909 254 911 256 913 259 915 259 915 260 917 260 916 261 919 262 919 263 917 263 916 262 914 262 911 261 909 260 907 258 906 256 902 255 900 255 898 256 898 258 896 259 895 259 892 259 892 250 892 241ZM924 243 925 244 925 246 925 247 924 245 923 244 922 243 921 242 919 241 919 240 921 241 922 242 923 242 924 243ZM920 250 919 250 917 251 916 251 914 250 912 249 912 248 915 249 916 249 917 247 917 249 919 248 920 248 921 247 921 245 923 245 923 247 922 249 921 249 920 250ZM930 248 931 249 932 251 933 252 932 253 931 251 930 250 929 248 930 247 930 248Z","ID":"M892 241 892 250 892 259 889 256 886 256 886 257 882 257 883 254 885 254 884 251 883 248 878 246 875 246 871 243 870 245 869 245 869 244 869 243 867 241 870 240 872 240 871 239 867 239 866 238 864 237 863 236 866 235 868 234 872 236 873 237 873 241 876 243 879 240 882 238 884 238 887 239 889 240 892 241ZM847 258 847 259 846 262 843 262 843 261 844 259 847 258ZM873 252 873 250 873 249 874 248 874 249 874 251 873 252ZM827 222 826 224 828 227 827 228 831 231 827 231 826 233 826 236 824 237 824 240 823 244 822 243 819 245 818 243 816 243 815 242 811 243 810 242 808 242 806 241 806 238 804 237 803 235 803 232 803 230 805 228 805 230 807 231 809 231 811 231 812 229 813 229 816 230 818 229 820 225 821 225 822 221 825 221 827 222ZM859 241 862 242 863 244 861 243 859 243 857 243 855 243 856 241 859 241ZM852 244 851 243 850 242 853 242 853 243 852 244ZM855 227 856 229 857 229 857 230 857 233 856 232 855 234 857 236 856 236 855 234 854 231 854 228 855 227ZM841 231 845 231 847 229 848 229 846 232 844 233 841 232 836 232 834 233 833 235 836 237 837 236 843 235 842 236 841 236 840 238 838 239 840 242 840 243 842 246 842 248 841 249 840 248 841 246 838 247 837 246 838 245 836 243 836 241 834 241 834 245 835 249 833 249 832 248 832 246 832 243 831 243 830 241 831 239 831 237 833 233 833 232 836 230 838 231 841 231ZM834 262 830 260 833 259 835 260 835 261 835 262 834 262ZM837 257 839 257 841 256 841 257 837 258 833 258 833 257 835 256 837 257ZM829 257 830 256 831 258 828 258 826 258 824 258 825 257 827 257 828 256 829 257ZM801 251 802 252 807 252 808 251 813 253 814 254 818 255 821 257 818 258 815 257 813 257 810 256 807 256 804 255 802 255 801 255 796 254 795 253 793 252 795 250 798 250 800 251 801 251ZM790 236 790 238 791 240 793 240 795 242 794 245 794 250 791 250 789 247 785 245 784 243 782 241 780 239 778 235 776 233 775 230 774 228 771 227 770 224 768 223 765 220 765 218 766 218 771 219 773 221 775 223 777 225 780 228 782 228 785 229 786 232 788 233 787 235 789 236 790 236Z","AR":"M309 380 310 381 312 383 315 385 319 385 318 387 315 387 314 386 312 386 309 386 309 380ZM340 317 339 319 338 322 339 325 338 326 338 328 338 329 341 331 341 333 342 334 342 336 340 339 335 341 330 341 327 341 327 343 327 345 327 346 326 347 323 348 320 347 319 347 320 350 321 351 323 350 324 352 321 352 319 354 319 357 318 358 315 358 313 360 312 362 315 364 318 365 317 367 313 369 312 372 309 373 308 374 309 377 311 379 310 379 307 378 300 378 299 376 299 374 297 374 296 373 296 370 298 369 299 367 299 366 300 364 301 360 301 358 302 358 302 357 301 356 301 355 300 354 300 351 301 350 300 347 301 344 302 341 303 340 302 338 302 335 305 333 304 331 306 328 306 326 305 325 304 320 306 318 306 315 307 312 308 310 310 308 309 307 310 306 310 301 313 300 314 297 314 296 316 294 320 295 321 297 322 294 325 295 326 295 331 300 333 300 337 302 340 303 340 304 337 309 340 309 343 310 345 309 348 307 348 305 350 304 351 306 351 308 349 310 347 311 344 313 340 317Z","CL":"M309 380 309 386 312 386 314 386 313 387 311 388 309 388 308 387 306 387 303 386 299 385 296 383 293 380 295 381 299 383 302 384 304 382 305 380 307 379 309 380ZM307 282 308 284 308 286 310 287 309 290 311 293 312 297 314 296 314 297 313 300 310 301 310 306 309 307 310 308 308 310 307 312 306 315 306 318 304 320 305 325 306 326 306 328 304 331 305 333 302 335 302 338 303 340 302 341 301 344 300 347 301 350 300 351 300 354 301 355 301 356 302 357 302 358 301 358 301 360 300 364 299 366 299 367 298 369 296 370 296 373 297 374 299 374 299 376 300 378 307 378 310 379 307 379 306 379 303 380 303 383 302 383 298 382 295 380 292 379 291 377 292 375 290 373 290 369 291 366 294 364 290 363 293 360 293 356 297 357 298 351 296 350 295 354 294 353 294 349 295 344 297 342 296 340 296 337 297 336 298 332 300 328 302 323 301 319 302 317 301 314 303 310 304 305 304 299 305 293 305 288 305 284 306 284 307 282Z","CD":"M581 246 582 248 582 250 582 251 584 253 585 257 584 256 581 257 580 257 579 259 580 260 579 263 579 266 580 267 582 268 582 267 582 270 580 270 579 269 578 267 576 267 575 266 574 266 572 266 571 265 569 265 568 265 567 264 566 264 565 264 563 264 562 264 562 261 561 260 561 258 561 256 560 255 560 254 557 254 557 253 556 253 554 253 553 255 553 256 551 255 550 256 549 256 547 254 547 253 546 252 545 250 537 250 536 250 535 250 534 250 534 249 535 249 535 248 535 247 536 247 537 247 538 246 539 246 539 247 541 247 542 245 544 244 544 243 544 241 546 238 547 237 549 235 549 233 550 233 549 231 550 228 550 227 551 225 551 224 552 222 553 220 554 219 556 220 558 221 560 222 562 222 563 220 565 221 568 219 569 220 570 220 570 219 571 219 573 219 575 219 576 219 578 221 579 221 580 221 581 221 583 221 583 222 586 224 585 227 587 227 586 228 585 229 584 230 583 232 583 234 582 235 582 237 581 238 581 239 581 240 581 241 581 242 581 246Z","SO":"M616 238 614 236 614 226 616 222 617 222 619 222 621 220 625 219 633 211 635 209 636 207 636 206 636 203 636 202 637 202 638 201 640 201 641 200 642 200 642 201 642 202 642 204 641 205 640 208 639 211 637 214 635 219 633 222 629 225 627 228 622 230 620 233 617 236 616 237 616 238Z","KE":"M609 246 605 244 605 242 595 236 594 236 594 233 595 232 596 230 597 228 596 225 596 223 594 222 596 220 598 218 599 219 599 220 600 221 602 221 606 223 607 223 608 224 610 224 611 223 613 222 614 222 616 222 614 226 614 236 616 238 614 239 613 240 612 240 611 242 611 244 610 245 609 246Z","SD":"M568 210 566 209 565 208 565 206 565 205 564 204 564 202 563 201 562 199 562 198 561 198 561 197 562 196 562 195 563 194 562 194 563 192 564 190 566 190 566 179 566 178 569 178 569 172 581 172 591 172 602 172 603 175 603 178 604 182 605 182 607 183 605 185 603 185 602 186 602 188 601 192 601 193 601 196 600 198 598 200 597 202 596 203 595 204 594 207 594 209 594 207 594 206 594 205 592 204 592 202 592 200 591 199 591 200 589 200 590 201 590 203 588 204 587 206 586 206 583 205 582 205 582 206 581 207 580 207 578 207 577 207 575 207 574 207 572 205 572 204 570 205 569 206 568 209 567 209 566 209 568 210Z","TD":"M566 179 566 190 564 190 563 192 562 194 563 194 562 195 562 196 561 197 561 198 562 198 562 199 563 201 564 202 562 203 560 204 558 207 556 208 553 208 552 208 553 209 551 210 550 211 546 212 545 212 545 213 542 213 543 212 542 210 542 209 540 208 539 207 539 205 541 206 543 206 541 203 542 201 541 199 540 198 541 196 539 196 539 194 538 193 539 190 542 187 543 184 544 178 544 177 543 176 543 175 542 174 541 170 544 168 555 174 566 179Z","HT":"M301 179 301 180 301 181 300 182 301 182 301 183 299 183 298 183 296 183 295 183 293 182 293 181 296 182 298 182 299 181 298 180 298 179 296 179 297 178 298 178 301 179Z","DO":"M301 183 301 182 300 182 301 181 301 180 301 179 301 178 303 178 305 179 306 179 306 180 308 180 308 181 309 181 310 182 309 183 308 182 307 182 306 182 305 183 304 183 304 182 303 183 302 184 301 184 301 183Z","RU":"M996 36 1000 35 1000 37 997 37 996 36ZM636 104 635 106 632 107 630 109 632 112 632 114 635 117 633 118 633 119 632 119 630 117 629 117 627 116 626 115 624 115 622 115 618 113 614 113 611 112 611 113 607 110 604 109 602 108 604 107 606 105 605 104 609 103 609 102 606 102 606 101 608 100 610 100 611 99 610 98 611 96 607 95 606 95 604 93 602 94 598 93 598 92 597 91 595 91 595 90 596 90 594 88 591 88 590 88 589 89 588 89 588 87 587 86 590 86 591 85 590 84 588 84 588 83 587 83 585 81 586 80 586 79 583 78 582 79 581 78 578 77 577 76 577 74 576 74 577 73 576 70 578 69 578 68 581 67 578 65 584 62 586 60 588 59 583 57 585 55 582 53 584 51 581 47 583 45 579 43 579 41 582 41 586 40 589 39 594 41 601 41 612 45 614 46 614 48 611 49 607 50 594 48 592 48 597 50 597 52 597 54 601 55 603 56 603 55 601 53 603 52 610 54 612 53 610 51 617 49 619 49 622 50 624 48 621 46 623 45 621 43 628 44 630 45 627 46 627 47 629 48 633 48 634 46 640 44 649 42 651 42 649 44 652 44 654 43 659 43 663 42 667 44 670 42 667 40 668 39 676 40 680 41 690 44 692 43 689 41 686 40 687 39 685 37 685 36 690 34 692 31 694 30 702 31 702 33 700 35 701 36 702 38 702 42 705 43 703 45 698 49 701 50 702 49 705 48 706 46 708 45 707 44 708 42 705 41 704 40 707 37 703 35 708 33 707 31 709 31 710 32 709 35 712 36 711 34 715 33 721 32 726 34 724 32 724 29 728 28 735 28 741 28 739 27 742 25 745 25 751 23 758 23 759 22 766 22 769 22 775 21 780 21 781 20 783 19 790 18 795 18 791 19 797 20 798 21 800 20 809 20 815 22 817 23 816 24 813 25 806 26 804 27 807 28 811 28 814 28 815 30 817 29 821 28 830 29 831 30 842 31 842 29 848 29 853 29 857 30 858 32 857 33 860 36 865 37 867 34 872 35 877 34 882 35 884 34 889 35 887 32 890 31 915 33 918 34 925 37 936 36 942 36 944 38 944 40 947 40 951 40 956 40 961 40 966 40 971 43 974 42 972 40 973 39 982 39 988 39 996 41 1000 42 1000 53 996 54 993 54 995 55 997 58 998 58 999 60 998 60 993 60 985 62 982 62 978 64 974 66 973 67 969 65 962 67 961 66 958 67 954 67 953 69 950 72 950 73 953 73 953 77 950 77 949 80 950 81 945 82 945 86 940 86 940 89 936 92 934 90 933 86 932 79 933 76 935 74 936 73 940 72 945 69 950 66 955 63 957 60 953 60 952 62 945 65 943 62 935 63 928 67 931 69 924 70 920 70 920 68 916 68 913 69 904 69 895 69 886 75 875 81 880 82 881 83 884 84 886 83 889 83 893 86 893 88 891 91 890 94 889 99 885 103 884 105 880 108 876 111 875 113 871 114 869 114 867 113 864 115 863 116 863 114 864 114 865 111 864 108 866 107 870 108 872 105 873 102 874 101 875 99 870 99 868 101 864 101 863 98 859 96 855 95 854 92 853 91 852 89 850 87 847 86 843 85 840 85 836 85 834 87 835 87 835 89 834 90 831 93 831 94 827 96 824 95 821 95 819 94 818 94 814 96 810 96 807 97 804 96 801 96 800 95 797 94 794 93 791 94 788 94 784 93 784 91 780 90 778 90 775 89 772 92 773 93 770 95 766 95 763 94 762 93 759 93 756 92 752 94 747 96 744 96 743 97 741 95 738 95 736 94 734 94 733 92 732 91 728 92 724 91 722 92 716 85 713 83 714 82 707 85 704 85 704 83 701 82 698 83 697 80 692 79 689 81 682 82 681 82 671 83 669 84 671 86 669 87 669 88 667 89 671 91 670 92 666 92 666 93 662 91 658 92 655 93 651 92 645 90 641 90 635 93 635 95 632 93 630 96 631 97 629 99 631 101 633 101 635 103 635 104 636 104ZM760 8 767 8 772 9 778 12 778 14 772 15 764 14 759 13 757 11 753 10 760 8ZM786 13 793 15 792 16 776 17 781 13 784 13 786 13ZM886 22 893 22 903 23 901 26 891 25 886 26 880 24 882 22 886 22ZM912 24 919 25 915 26 911 26 906 25 907 24 912 24ZM889 30 891 28 895 28 899 29 899 30 895 30 889 30ZM625 9 630 9 634 9 635 10 636 9 639 9 643 9 642 10 638 10 636 10 635 11 632 11 629 10 631 10 625 9ZM563 82 558 82 555 82 555 81 559 80 562 81 563 81 563 82ZM649 28 655 26 655 25 661 23 670 22 679 21 684 20 689 20 691 21 689 22 680 23 671 24 662 27 658 30 654 32 655 35 660 37 658 37 649 37 648 36 643 35 643 33 646 33 646 31 651 29 649 28ZM897 84 898 87 898 90 899 92 902 97 898 96 896 100 899 103 899 105 897 103 895 106 894 103 894 101 894 98 895 96 895 92 893 89 894 85 896 84 895 83 896 82 897 84ZM14 47 14 48 16 49 15 47 23 47 28 50 25 51 21 52 21 54 20 55 17 55 15 54 11 53 11 52 8 51 5 52 3 51 4 50 0 50 2 52 0 53 0 42 7 44 14 47ZM4 36 0 37 0 35 3 35 7 35 6 36 4 36ZM593 106 594 105 596 106 597 106 597 107 599 107 601 107 601 108 598 109 594 110 593 110 593 108 590 107 591 107 593 106Z","BS":"M281 159 282 159 284 159 284 160 281 160 281 159ZM284 158 286 159 286 161 285 161 285 160 284 159 284 158ZM283 163 284 163 285 166 285 167 284 167 283 166 282 165 283 163Z","FK":"M330 377 333 376 336 376 337 375 340 377 339 378 335 378 334 377 331 379 330 377Z","NO":"M542 12 543 11 547 11 551 12 560 14 553 15 551 17 549 18 548 20 544 20 538 18 541 17 537 17 531 14 529 12 537 11 538 12 542 12ZM586 40 582 41 579 41 581 40 577 38 573 39 571 41 569 43 566 42 562 42 559 41 557 41 556 41 555 43 550 43 549 44 547 44 545 46 542 49 538 53 539 54 538 55 535 55 533 58 533 62 535 63 534 66 532 68 531 70 529 68 523 71 520 72 516 71 515 68 514 61 516 59 524 57 529 54 534 50 541 45 546 43 553 39 559 38 564 38 568 36 573 36 578 36 587 38 583 38 586 40ZM576 11 572 12 564 13 556 12 555 12 551 12 548 10 557 9 561 10 564 9 571 10 576 11ZM569 17 562 18 558 18 559 17 558 16 564 15 565 16 569 17Z","GL":"M370 4 379 2 389 2 393 1 403 1 425 1 442 4 437 5 426 5 411 5 413 5 423 5 431 6 436 5 439 6 436 8 443 7 456 6 465 6 466 8 455 9 453 10 444 11 451 11 448 13 445 15 445 18 449 19 444 20 440 20 445 22 446 24 443 25 446 27 440 27 443 28 442 29 438 30 435 30 438 32 438 33 433 32 431 32 435 33 439 35 440 37 435 38 432 37 429 35 430 37 427 38 434 38 438 39 430 41 423 43 415 44 412 44 409 45 405 48 399 50 397 50 393 51 389 52 387 53 387 55 386 57 381 59 382 61 381 64 380 66 376 67 371 64 366 64 363 63 361 60 357 57 355 55 355 52 351 50 352 48 350 47 353 43 357 42 358 41 359 39 356 40 354 40 352 41 348 40 348 38 349 37 352 37 357 37 352 36 350 35 347 35 345 34 348 32 346 31 344 29 341 26 337 25 337 24 330 22 324 22 316 22 310 22 306 21 302 19 309 19 315 18 303 18 296 17 297 15 307 14 317 13 319 12 311 11 313 10 323 8 327 7 326 6 333 5 341 5 350 5 353 6 360 4 367 5 371 6 376 6 370 5 370 4Z","TF":"M691 368 693 369 696 370 695 371 691 372 691 370 691 369 691 368Z","TL":"M847 258 847 257 850 257 852 257 853 256 854 257 853 257 850 259 847 259 847 258Z","ZA":"M545 313 547 311 548 312 548 313 550 313 551 314 553 314 555 312 555 302 556 303 558 305 557 307 558 308 560 308 561 306 563 305 563 304 565 304 566 304 567 305 570 305 571 304 572 303 572 302 574 302 574 301 575 299 578 297 582 295 583 295 584 295 585 295 587 295 588 299 589 301 588 304 588 305 587 305 586 305 586 306 585 307 585 308 587 309 589 309 589 308 591 308 591 310 590 312 589 313 588 315 587 315 586 316 585 318 583 320 580 323 578 324 576 326 573 327 572 327 572 328 570 327 569 328 566 327 564 328 563 327 560 328 557 329 556 330 554 330 553 329 552 329 551 328 551 327 551 326 550 324 551 323 551 321 549 319 547 316 545 313ZM580 314 579 313 578 313 576 315 575 316 577 318 578 318 579 317 580 317 581 316 581 315 580 314Z","LS":"M580 314 581 315 581 316 580 317 579 317 578 318 577 318 575 316 576 315 578 313 579 313 580 314Z","MX":"M175 143 178 143 181 142 181 143 185 144 192 146 197 146 199 146 199 145 204 145 205 146 207 147 208 148 209 150 210 151 211 152 214 153 215 151 218 151 220 152 221 154 222 155 224 157 224 159 225 160 227 161 229 162 230 161 229 164 229 166 228 170 228 171 229 173 229 174 230 176 232 178 233 180 234 181 237 182 238 183 240 182 242 182 244 181 246 181 248 180 249 178 249 176 249 175 251 174 254 174 257 174 258 173 259 174 259 175 257 177 257 179 257 180 256 183 255 182 254 182 253 184 253 183 252 183 252 184 250 184 247 184 247 185 246 185 247 186 248 187 248 188 249 188 249 189 245 189 244 191 244 192 244 193 241 190 239 189 237 188 235 189 233 190 232 190 230 189 228 189 225 187 223 187 220 186 218 184 217 184 215 183 212 183 211 181 208 180 207 178 206 177 207 176 208 175 208 174 207 173 206 171 205 170 203 167 200 165 199 163 196 162 196 160 195 159 193 158 193 156 191 156 190 154 188 153 188 152 187 150 186 148 186 147 184 146 183 146 181 145 181 146 181 147 181 150 182 151 184 153 185 153 186 154 187 156 188 157 188 158 190 159 191 162 192 163 192 164 193 166 194 166 195 167 196 168 196 169 195 170 194 170 194 168 192 167 190 165 188 165 188 163 188 161 187 160 185 159 184 159 182 158 180 156 181 156 182 156 183 155 183 154 181 152 179 151 178 149 177 148 176 145 175 143Z","UY":"M340 317 342 317 345 319 346 319 348 321 351 322 352 324 351 326 352 327 351 329 347 330 345 330 344 330 341 329 339 329 338 328 338 326 339 325 338 322 339 319 340 317Z","BR":"M352 327 351 326 352 324 351 322 348 321 346 319 345 319 342 317 340 317 344 313 347 311 349 310 351 308 351 306 350 304 348 305 349 303 349 302 349 300 348 300 347 300 346 300 346 299 346 296 345 295 343 295 342 295 339 295 339 291 338 289 339 289 339 287 340 286 340 284 340 282 338 281 338 280 338 279 333 278 332 275 333 275 333 274 332 273 332 272 330 271 329 271 327 270 326 269 324 268 321 268 318 265 319 264 318 263 319 260 315 261 313 262 311 263 310 264 309 264 307 264 305 264 304 264 304 260 302 261 299 261 298 260 297 260 297 258 296 257 294 254 295 254 295 253 297 252 297 250 297 249 298 248 301 246 303 246 303 245 306 245 307 238 307 236 307 235 305 234 306 232 307 231 308 232 308 231 306 230 306 229 311 229 312 228 313 229 314 230 316 231 318 231 318 230 321 230 322 229 322 228 324 227 321 226 321 225 321 223 320 222 323 222 325 223 326 222 328 222 331 221 332 220 331 219 333 219 333 221 334 221 335 222 334 223 333 226 334 227 334 228 336 230 337 230 338 229 339 229 340 229 341 228 342 228 343 228 344 228 345 228 344 227 345 226 346 227 347 226 349 227 350 227 351 227 352 228 353 227 354 226 355 224 357 222 358 223 360 228 361 229 361 230 359 233 360 234 365 234 365 237 367 235 371 236 375 238 377 239 376 241 379 240 385 241 389 241 393 244 397 247 399 248 401 248 402 249 403 252 404 254 402 258 401 260 397 264 395 267 393 270 392 272 392 277 391 281 391 283 390 284 390 288 387 291 386 294 384 295 383 297 380 297 376 298 374 299 371 300 368 302 365 305 365 307 365 309 365 312 364 313 362 315 359 319 357 322 355 323 354 326 352 327Z","BO":"M307 264 309 264 310 264 311 263 313 262 315 261 319 260 318 263 319 264 318 265 321 268 324 268 326 269 327 270 329 271 330 271 332 272 332 273 333 274 333 275 332 275 333 278 338 279 338 280 338 281 340 282 340 284 340 286 339 287 339 289 338 289 336 287 333 287 328 288 327 290 327 292 326 295 325 295 322 294 321 297 320 295 316 294 314 296 312 297 311 293 309 290 310 287 308 286 308 284 307 282 308 279 307 277 308 276 307 275 308 273 309 271 309 269 309 268 307 264Z","PE":"M306 245 303 245 303 246 301 246 298 248 297 249 297 250 297 252 295 253 295 254 294 254 296 257 297 258 297 260 298 260 299 261 302 261 304 260 304 264 305 264 307 264 309 268 309 269 309 271 308 273 307 275 308 276 307 277 308 279 307 282 306 284 305 284 302 283 301 282 296 279 291 276 289 274 288 272 288 271 286 267 283 262 280 257 279 255 278 253 276 252 274 250 275 249 274 246 275 245 277 243 277 244 276 245 277 246 278 245 279 246 280 247 282 246 282 244 284 242 287 241 290 238 291 236 291 234 291 233 293 235 294 236 295 237 297 240 299 240 301 239 302 240 303 240 305 241 304 244 306 245Z","CO":"M314 230 313 229 312 228 311 229 306 229 306 230 308 231 308 232 307 231 306 232 305 234 307 235 307 236 307 238 306 245 304 244 305 241 303 240 302 240 301 239 299 240 297 240 295 237 294 236 293 235 291 233 291 234 289 233 288 232 287 233 285 232 284 231 281 229 282 228 281 227 282 226 284 226 285 224 286 223 285 222 285 220 285 218 285 217 285 215 284 213 284 212 285 212 285 211 285 210 285 209 287 209 289 207 290 207 290 206 290 204 292 203 294 202 296 202 298 201 299 200 301 199 302 199 302 200 302 201 300 201 299 202 298 203 297 204 297 206 296 208 298 208 298 209 299 210 299 211 299 212 299 213 300 214 304 214 305 214 307 216 308 216 310 216 312 216 313 216 312 218 312 219 312 221 312 223 313 223 313 224 312 225 313 226 313 227 314 230Z","PA":"M285 209 285 210 285 211 285 212 284 212 284 213 283 212 282 211 283 210 282 210 282 209 280 208 279 209 278 209 277 210 276 211 278 212 277 213 275 213 275 212 274 212 273 211 272 211 271 210 270 210 270 211 270 210 270 209 270 208 270 207 271 207 272 208 273 208 274 209 275 209 276 208 278 207 279 207 280 207 282 207 283 208 284 208 285 209Z","CR":"M271 207 270 207 270 208 270 209 270 210 268 210 267 209 268 209 268 208 267 208 266 207 265 207 265 206 264 205 264 206 264 207 263 206 262 206 262 205 262 204 262 203 261 203 262 203 262 202 264 203 265 203 266 203 267 204 268 203 268 204 269 206 271 207Z","NI":"M268 203 267 204 266 203 265 203 264 203 262 202 262 203 261 202 260 201 259 200 258 199 256 197 257 197 258 197 259 197 259 196 259 195 260 195 261 194 262 195 262 194 263 193 264 193 264 192 265 193 266 192 267 192 268 192 269 192 269 193 269 194 268 195 268 196 268 197 268 198 268 199 267 200 268 201 267 202 268 203Z","HN":"M269 192 268 192 267 192 266 192 265 193 264 192 264 193 263 193 262 194 262 195 261 194 260 195 259 195 259 196 259 197 258 197 257 197 257 196 256 196 256 195 255 195 254 195 254 194 253 194 253 193 252 193 252 192 252 191 254 191 255 190 256 189 257 189 259 190 260 189 261 189 262 189 263 189 264 189 265 189 266 189 266 190 267 190 268 191 269 192Z","SV":"M252 193 253 193 253 194 254 194 254 195 255 195 256 195 256 196 256 197 254 197 253 197 252 196 251 196 250 195 251 194 251 193 252 193Z","GT":"M244 193 244 192 244 191 245 189 249 189 249 188 248 188 248 187 247 186 246 185 247 185 247 184 250 184 252 184 252 186 252 189 253 189 254 190 254 189 255 190 254 191 252 191 252 192 252 193 251 193 251 194 250 195 248 195 247 195 245 194 244 193Z","BZ":"M252 184 252 183 253 183 253 184 254 182 255 182 255 183 255 184 255 185 255 186 255 187 254 188 253 189 252 189 252 186 252 184Z","VE":"M331 219 332 220 331 221 328 222 326 222 325 223 323 222 320 222 321 223 321 225 321 226 324 227 322 228 322 229 321 230 318 230 318 231 316 231 314 230 313 227 313 226 312 225 313 224 313 223 312 223 312 221 312 219 312 218 313 216 312 216 310 216 308 216 307 216 305 214 304 214 300 214 299 213 299 212 299 211 299 210 298 209 298 208 296 208 297 206 297 204 298 203 299 202 300 201 302 201 300 202 301 203 301 204 300 206 301 208 302 208 303 206 302 205 302 203 305 202 305 200 306 200 307 202 309 202 310 203 311 204 313 204 316 204 318 205 320 205 321 204 325 204 328 204 326 204 327 206 329 206 331 207 331 209 333 209 334 210 332 212 332 213 333 214 332 214 330 215 330 216 329 217 331 219Z","GY":"M343 228 342 228 341 228 340 229 339 229 338 229 337 230 336 230 334 228 334 227 333 226 334 223 335 222 334 221 333 221 333 219 331 219 329 217 330 216 330 215 332 214 333 214 332 213 332 212 334 210 336 211 338 213 338 214 339 214 340 216 341 217 341 219 339 220 339 221 339 222 340 224 341 224 341 226 343 228Z","SR":"M349 227 347 226 346 227 345 226 344 227 345 228 344 228 343 228 341 226 341 224 340 224 339 222 339 221 339 220 341 219 341 217 345 217 347 217 350 217 349 220 349 222 350 223 349 224 349 226 349 227Z","FR":"M357 222 355 224 354 226 353 227 352 228 351 227 350 227 349 227 349 226 349 224 350 223 349 222 349 220 350 217 351 218 353 218 356 221 357 222ZM517 96 518 97 522 97 521 99 521 101 520 102 519 101 519 102 517 104 517 105 518 104 519 106 520 107 519 108 519 110 521 111 521 112 518 114 513 113 509 114 508 115 505 116 502 114 501 115 496 114 495 113 496 111 497 106 494 103 492 101 488 100 487 98 491 97 496 98 495 95 497 96 504 94 505 92 507 91 507 92 509 92 510 93 512 95 513 94 516 96 517 96ZM524 115 526 114 527 116 526 118 524 118 524 116 524 115Z","EC":"M291 234 291 236 290 238 287 241 284 242 282 244 282 246 280 247 279 246 278 245 277 246 276 245 277 244 277 243 278 241 278 240 277 241 275 240 276 239 275 236 276 236 277 234 278 232 278 231 279 231 281 229 284 231 285 232 287 233 288 232 289 233 291 234Z","PR":"M316 182 317 182 318 183 317 183 315 183 313 183 313 182 314 182 316 182Z","JM":"M285 182 286 182 288 183 288 184 286 184 284 184 282 183 283 182 284 182 285 182Z","CU":"M271 169 274 169 276 169 279 170 280 171 282 171 283 171 286 173 287 174 288 174 290 175 290 176 292 176 294 177 294 178 292 178 290 178 288 178 284 178 286 177 285 176 283 176 282 175 281 173 280 173 277 173 276 172 273 172 272 171 273 170 270 170 268 172 267 172 265 173 264 173 265 172 266 171 267 170 269 169 271 169Z","ZW":"M587 295 585 295 584 295 583 295 582 295 580 293 578 293 577 291 577 290 576 290 573 287 572 285 571 285 570 283 573 283 574 283 575 283 577 281 579 279 580 279 580 278 582 277 584 276 584 277 587 277 588 278 588 279 590 279 591 280 591 283 591 285 591 287 591 288 591 290 590 290 590 292 587 295Z","BW":"M582 295 578 297 575 299 574 301 574 302 572 302 572 303 571 304 570 305 567 305 566 304 565 304 563 304 563 305 561 306 560 308 558 308 557 307 558 305 556 303 555 302 555 294 558 294 558 284 560 284 564 283 565 284 567 283 568 283 570 282 570 283 571 285 572 285 573 287 576 290 577 290 577 291 578 293 580 293 582 295Z","NA":"M555 302 555 312 553 314 551 314 550 313 548 313 548 312 547 311 545 313 543 311 542 309 542 306 541 304 540 300 540 296 540 295 539 294 537 291 536 288 535 286 533 284 533 281 534 281 536 280 537 280 539 282 551 281 553 283 559 283 564 282 567 281 569 282 570 282 568 283 567 283 565 284 564 283 560 284 558 284 558 294 555 294 555 302Z","SN":"M454 196 452 193 451 192 452 192 454 190 454 189 455 188 457 188 458 187 460 187 461 188 463 189 464 191 466 193 466 194 467 196 468 197 468 198 468 199 466 199 465 199 463 198 462 198 457 198 456 199 455 198 454 199 453 197 456 197 456 196 457 196 458 196 459 196 460 196 462 196 461 195 460 195 459 195 458 195 457 195 454 196Z","ML":"M468 199 468 198 468 197 467 196 466 194 466 193 467 192 468 191 470 191 472 191 473 191 473 190 485 190 485 188 483 176 482 164 486 164 496 170 505 176 506 177 507 178 509 179 509 180 512 180 512 187 510 188 510 190 508 191 504 191 503 192 501 192 499 192 499 191 497 192 494 193 494 194 492 195 491 196 490 196 489 196 488 197 488 198 485 201 486 202 485 203 485 205 484 205 483 205 483 204 482 204 481 204 481 205 479 205 478 205 477 204 477 203 476 203 476 202 477 202 476 201 475 200 475 199 474 199 473 199 473 200 472 200 471 200 470 200 469 199 469 200 468 200 468 199Z","MR":"M453 175 453 174 464 174 464 170 464 169 467 168 467 161 476 161 476 157 486 164 482 164 483 176 485 188 485 190 473 190 473 191 472 191 470 191 468 191 467 192 466 193 464 191 463 189 461 188 460 187 458 187 457 188 455 188 454 189 454 187 455 186 455 183 455 180 455 179 455 178 454 176 453 175Z","BJ":"M507 216 505 216 504 214 505 208 504 207 504 206 503 205 502 204 502 203 503 202 504 201 505 201 506 200 507 199 508 199 510 201 510 202 511 204 510 205 509 207 508 208 508 210 508 211 507 216Z","NE":"M541 170 542 174 543 175 543 176 544 177 544 178 543 184 542 187 539 190 538 193 539 194 539 196 541 196 540 198 539 198 539 199 537 196 536 196 534 197 532 196 531 196 530 197 528 196 526 198 525 198 522 196 520 197 519 197 518 196 515 195 512 195 511 196 511 197 510 198 510 201 508 199 507 199 506 200 506 198 503 198 503 196 501 194 501 193 501 192 503 192 504 191 508 191 510 190 510 188 512 187 512 180 516 179 524 173 533 168 538 169 539 171 541 170Z","NG":"M507 216 508 211 508 210 508 208 509 207 510 205 511 204 510 202 510 201 510 198 511 197 511 196 512 195 515 195 518 196 519 197 520 197 522 196 525 198 526 198 528 196 530 197 531 196 532 196 534 197 536 196 537 196 539 199 540 200 540 201 538 203 537 205 537 207 536 207 535 209 534 210 534 212 533 213 533 214 531 215 529 214 528 214 526 215 524 218 524 220 521 221 520 221 519 222 516 221 515 220 514 218 512 216 510 216 507 216Z","CM":"M540 198 541 199 542 201 541 203 543 206 541 206 539 205 539 207 540 208 542 209 542 210 543 212 542 213 541 216 540 216 540 218 540 219 540 220 542 222 542 223 543 224 544 225 544 226 544 227 544 229 542 228 540 227 536 227 534 227 533 227 531 227 527 227 527 225 526 223 525 222 524 221 524 220 524 218 526 215 528 214 529 214 531 215 533 214 533 213 534 212 534 210 535 209 536 207 537 207 537 205 538 203 540 201 540 200 539 199 539 198 540 198Z","TG":"M502 203 502 204 503 205 504 206 504 207 505 208 504 214 505 216 503 217 502 216 502 214 501 213 502 210 501 209 501 207 501 205 500 204 500 203 502 203Z","GH":"M500 203 500 204 501 205 501 207 501 209 502 210 501 213 502 214 502 216 503 217 499 218 497 219 495 220 492 219 492 218 491 216 492 213 493 211 492 207 492 204 492 203 497 203 498 203 499 203 500 203Z","CI":"M478 205 479 205 481 205 481 204 482 204 483 204 483 205 484 205 485 205 486 205 487 206 488 207 489 206 490 206 492 207 493 211 492 213 491 216 492 218 492 219 491 219 489 219 487 219 484 219 482 220 479 221 479 219 479 217 478 216 477 216 476 215 477 214 476 213 477 212 477 211 477 210 478 210 478 207 477 206 477 205 478 205Z","GN":"M462 198 463 198 465 199 466 199 468 199 468 200 469 200 469 199 470 200 471 200 472 200 473 200 473 199 474 199 475 199 475 200 476 201 477 202 476 202 476 203 477 203 477 204 478 205 477 205 477 206 478 207 478 210 477 210 477 211 477 212 476 212 475 213 474 213 474 212 474 211 473 210 472 210 471 210 471 209 470 208 470 206 469 205 467 205 466 206 465 206 465 207 463 209 462 207 461 206 460 206 460 205 459 204 459 203 458 203 459 201 460 201 461 201 462 201 462 200 462 199 462 198Z","GW":"M454 199 455 198 456 199 457 198 462 198 462 199 462 200 462 201 461 201 460 201 459 201 458 203 456 202 455 201 455 200 454 200 454 199Z","LR":"M477 212 476 213 477 214 476 215 477 216 478 216 479 217 479 219 479 221 478 221 475 220 472 218 470 216 468 214 469 214 469 213 470 211 472 210 473 210 474 211 474 212 474 213 475 213 476 212 477 212Z","SL":"M463 209 465 207 465 206 466 206 467 205 469 205 470 206 470 208 471 209 471 210 472 210 470 211 469 213 469 214 468 214 467 214 465 213 464 212 464 211 463 209Z","BF":"M485 205 485 203 486 202 485 201 488 198 488 197 489 196 490 196 491 196 492 195 494 194 494 193 497 192 499 191 499 192 501 192 501 193 501 194 503 196 503 198 506 198 506 200 505 201 504 201 503 202 502 203 500 203 499 203 498 203 497 203 492 203 492 204 492 207 490 206 489 206 488 207 487 206 486 205 485 205Z","CF":"M576 219 575 219 573 219 571 219 570 219 570 220 569 220 568 219 565 221 563 220 562 222 560 222 558 221 556 220 554 219 553 220 552 222 551 224 549 223 548 223 546 224 544 227 544 226 544 225 543 224 542 223 542 222 540 220 540 219 540 218 540 216 541 216 542 213 545 213 545 212 546 212 550 211 551 210 553 209 552 208 553 208 556 208 558 207 560 204 562 203 564 202 564 204 565 205 565 206 565 208 566 209 568 210 570 212 572 214 573 215 574 217 576 218 576 219Z","CG":"M551 224 551 225 550 227 550 228 549 231 550 233 549 233 549 235 547 237 546 238 544 241 544 243 544 244 542 245 541 247 539 247 539 246 538 246 537 247 536 247 535 246 534 246 533 247 531 244 533 243 532 241 533 240 535 240 535 239 536 240 539 240 540 239 540 237 540 235 538 233 540 230 539 229 537 230 536 228 536 227 540 227 542 228 544 229 544 227 546 224 548 223 549 223 551 224Z","GA":"M531 227 533 227 534 227 536 227 536 228 537 230 539 229 540 230 538 233 540 235 540 237 540 239 539 240 536 240 535 239 535 240 533 240 532 241 533 243 531 244 528 242 526 239 524 236 525 235 526 233 526 231 527 230 531 230 531 227Z","GQ":"M527 227 531 227 531 230 527 230 526 231 526 230 527 227Z","ZM":"M585 257 587 257 588 258 589 258 591 259 592 260 593 263 592 266 593 268 592 269 591 271 592 272 584 274 584 276 582 277 580 278 580 279 579 279 577 281 575 283 574 283 573 283 570 283 570 282 569 282 567 281 564 282 563 280 561 278 561 269 567 269 566 268 567 267 566 266 567 265 566 264 567 264 568 265 569 265 571 265 572 266 574 266 575 266 576 267 578 267 579 269 580 270 582 270 582 267 582 268 580 267 579 266 579 263 580 260 579 259 580 257 581 257 584 256 585 257Z","MW":"M591 259 594 259 594 260 595 262 596 265 595 267 596 271 597 271 598 272 599 274 599 277 598 278 597 280 596 278 595 276 596 275 596 274 595 273 594 273 592 272 591 271 592 269 593 268 592 266 593 263 592 260 591 259Z","MZ":"M596 265 598 265 601 266 602 266 604 265 605 265 607 265 610 264 612 262 612 263 612 266 613 268 613 273 613 274 612 276 611 278 610 280 607 281 604 282 601 285 600 286 598 288 597 288 596 290 598 292 598 294 598 295 599 295 599 297 598 299 599 299 598 300 597 301 595 302 592 304 590 305 591 306 591 308 589 308 589 306 588 305 588 304 589 301 588 299 587 295 590 292 590 290 591 290 591 288 591 287 591 285 591 283 591 280 590 279 588 279 588 278 587 277 584 277 584 276 584 274 592 272 594 273 595 273 596 274 596 275 595 276 596 278 597 280 598 278 599 277 599 274 598 272 597 271 596 271 595 267 596 265Z","SZ":"M589 308 589 309 587 309 585 308 585 307 586 306 586 305 587 305 588 305 589 306 589 308Z","AO":"M536 247 535 247 535 248 535 249 534 249 533 247 534 246 535 246 536 247ZM534 250 535 250 536 250 537 250 545 250 546 252 547 253 547 254 549 256 550 256 551 255 553 256 553 255 554 253 556 253 557 253 557 254 560 254 560 255 561 256 561 258 561 260 562 261 562 264 563 264 565 264 566 264 567 265 566 266 567 267 566 268 567 269 561 269 561 278 563 280 564 282 559 283 553 283 551 281 539 282 537 280 536 280 534 281 533 281 532 280 533 277 534 275 534 273 535 271 535 270 537 268 538 267 538 265 538 263 537 262 536 260 536 259 536 258 537 257 536 254 535 253 534 251 534 250Z","BI":"M585 240 585 241 585 242 585 243 584 245 583 246 581 246 581 242 581 241 582 241 583 240 585 240Z","IL":"M599 142 599 143 598 143 597 145 598 145 597 146 598 146 598 147 597 151 595 147 596 146 597 144 597 142 597 141 598 141 599 141 600 141 600 142 599 142Z","LB":"M600 141 599 141 598 141 599 139 600 137 601 137 602 138 600 139 600 141Z","MG":"M638 268 638 269 639 271 639 274 640 276 640 277 639 278 639 276 638 277 639 279 638 280 637 281 637 283 636 286 635 290 633 296 632 299 631 303 629 303 626 304 625 304 622 303 622 301 621 299 620 297 620 295 621 293 622 292 622 291 623 289 624 287 623 286 622 284 622 282 623 280 623 278 625 278 626 278 627 277 629 277 630 276 633 274 633 272 633 271 634 272 636 270 636 268 637 267 638 268Z","PS":"M598 146 597 146 598 145 597 145 598 143 599 143 599 145 598 146Z","GM":"M454 196 457 195 458 195 459 195 460 195 461 195 462 196 460 196 459 196 458 196 457 196 456 196 456 197 453 197 454 196Z","TN":"M526 149 525 144 523 143 523 142 521 141 521 139 523 137 523 135 523 132 523 131 526 130 528 130 528 131 531 130 531 131 529 132 529 133 530 134 530 137 528 138 529 139 530 140 531 141 532 141 532 143 530 144 530 145 528 146 528 147 528 149 526 149Z","DZ":"M476 157 476 153 480 151 483 151 485 150 487 149 490 148 490 145 491 145 493 144 496 144 497 143 496 142 495 139 495 137 494 136 497 134 500 134 501 132 504 132 509 131 513 131 515 131 517 130 520 130 521 131 523 131 523 132 523 135 523 137 521 139 521 141 523 142 523 143 525 144 526 149 527 152 527 153 527 155 527 156 527 158 527 160 526 161 528 163 528 164 529 166 530 165 532 166 533 168 524 173 516 179 512 180 509 180 509 179 507 178 506 177 505 176 496 170 486 164 476 157Z","JO":"M599 143 599 142 602 144 608 141 609 144 608 144 603 146 606 149 605 149 604 150 602 150 601 151 600 152 597 152 597 151 598 147 598 146 599 145 599 143Z","AE":"M643 166 644 166 644 167 646 166 648 166 650 166 652 164 654 163 656 161 656 162 657 164 655 164 655 166 656 166 654 167 654 168 653 169 653 170 653 171 644 169 643 167 643 166Z","QA":"M641 165 641 163 642 161 643 162 643 163 643 165 642 165 641 165Z","KW":"M633 150 634 151 634 152 634 154 633 154 632 153 629 153 631 150 633 150Z","IQ":"M609 144 608 141 614 138 615 134 615 132 616 132 618 130 619 129 622 130 623 131 624 130 626 133 628 134 628 136 627 137 626 139 628 142 631 143 633 145 632 147 633 147 633 149 635 150 633 150 631 150 629 153 624 152 616 147 612 145 609 144Z","OM":"M653 170 653 169 654 168 654 167 656 166 655 166 655 164 657 164 658 166 659 167 661 167 663 168 664 169 665 170 666 171 665 173 665 174 664 175 662 177 661 176 661 177 660 179 661 180 660 181 659 181 657 182 657 183 656 184 655 184 654 184 654 185 652 186 651 186 649 187 648 187 647 185 644 181 653 178 655 172 653 170ZM656 162 656 161 657 160 657 161 656 162Z","VU":"M964 277 966 279 965 279 964 278 964 277ZM963 277 963 276 963 274 964 275 965 277 964 277 963 277Z","KH":"M785 199 784 196 786 194 790 193 792 194 795 195 796 193 798 194 799 196 799 199 794 201 795 203 792 203 790 204 787 204 786 202 785 199Z","TH":"M792 194 790 193 786 194 784 196 785 199 782 198 780 198 780 196 778 196 778 199 776 203 775 206 776 208 777 208 779 210 779 213 781 214 782 215 784 216 783 217 781 218 781 216 778 215 777 214 776 213 775 211 774 210 773 212 773 210 773 208 774 206 775 203 777 200 776 198 776 196 775 195 773 193 773 191 774 191 775 188 774 187 772 185 770 182 772 182 773 179 775 178 777 177 778 177 779 177 779 179 781 179 781 182 781 185 784 183 784 184 786 183 787 182 789 183 791 185 791 188 793 190 793 192 792 194Z","LA":"M798 194 796 193 795 195 792 194 793 192 793 190 791 188 791 185 789 183 787 182 786 183 784 184 784 183 781 185 781 182 781 179 779 179 779 177 778 177 779 176 781 174 783 175 782 171 784 171 785 173 787 176 790 176 791 178 789 179 789 180 792 181 794 185 796 187 798 189 799 191 798 194Z","MM":"M778 177 777 177 775 178 773 179 772 182 770 182 772 185 774 187 775 188 774 191 773 191 773 193 775 195 776 196 776 198 777 200 775 203 774 206 773 204 774 202 773 200 774 197 773 195 772 192 771 189 770 186 768 188 765 190 763 189 762 189 763 185 762 183 760 180 760 179 759 178 757 176 756 174 757 174 757 172 759 171 759 170 759 169 759 166 761 167 763 165 763 163 764 161 764 160 768 158 770 158 770 156 771 156 770 155 772 155 773 156 774 157 774 159 774 161 771 164 771 167 774 166 775 169 776 170 776 172 778 173 779 173 781 173 781 174 779 176 778 177Z","VN":"M790 204 792 203 795 203 794 201 799 199 799 196 798 194 799 191 798 189 796 187 794 185 792 181 789 180 789 179 791 178 790 176 787 176 785 173 784 171 785 170 788 170 790 170 793 168 794 170 796 170 796 172 797 173 800 173 796 176 794 178 794 180 796 183 798 187 801 189 802 191 804 196 803 201 801 203 798 205 796 207 792 209 791 208 792 206 790 204Z","KP":"M863 116 862 116 861 117 860 118 860 120 859 120 858 121 857 122 855 122 854 123 854 124 855 125 857 126 856 127 855 127 853 127 852 128 851 128 850 128 849 128 848 129 848 128 847 128 846 127 847 126 848 126 848 125 848 124 848 123 846 123 845 122 847 121 851 119 852 117 854 118 856 118 856 117 860 115 861 114 863 116Z","KR":"M850 128 851 128 852 128 853 127 855 127 856 127 857 126 859 129 860 131 860 134 859 136 856 136 854 138 851 138 851 136 852 134 850 131 852 131 850 128Z","MN":"M744 96 747 96 752 94 756 92 759 93 762 93 763 94 766 95 770 95 773 93 772 92 775 89 778 90 780 90 784 91 784 93 788 94 791 94 794 93 797 94 800 95 801 96 804 96 807 97 810 96 814 96 818 94 819 94 821 95 824 95 823 97 821 100 822 101 823 100 826 101 828 100 830 101 833 103 832 104 830 103 826 104 824 104 822 106 818 107 815 109 812 108 811 108 809 110 810 111 811 112 809 113 807 114 803 115 799 115 795 116 792 118 790 117 787 117 783 115 780 115 776 115 771 115 768 115 766 113 765 110 763 110 760 108 756 108 753 108 752 106 753 103 751 101 747 100 744 98 744 96Z","IN":"M770 155 771 156 770 156 770 158 768 158 764 160 764 161 763 163 763 165 761 167 759 166 759 169 759 170 759 171 757 172 756 168 755 168 755 169 753 168 754 166 755 166 757 164 755 163 752 164 750 163 750 161 748 161 746 160 745 162 747 163 745 164 745 165 746 166 746 168 747 170 747 172 747 173 745 173 742 174 742 176 740 177 736 179 733 182 731 184 728 186 728 187 727 188 724 189 723 189 722 191 723 195 723 197 722 200 722 205 720 205 719 207 720 208 717 209 717 210 715 211 713 209 711 205 710 202 709 201 708 198 707 194 707 193 704 189 703 184 702 180 702 177 702 174 698 176 696 175 692 172 693 171 693 170 689 168 691 166 697 166 697 163 695 162 695 160 693 158 696 156 699 156 702 153 704 150 707 147 707 145 709 144 707 142 706 140 705 138 706 137 710 137 714 137 716 135 719 138 719 140 720 142 720 143 718 143 719 146 721 148 725 149 724 151 722 153 725 154 728 156 731 157 735 158 737 159 739 159 742 160 745 160 745 159 745 157 745 156 746 155 747 158 749 159 751 159 753 159 756 159 756 157 755 156 757 156 759 154 763 152 765 153 767 152 768 153 767 154 770 155Z","BD":"M757 172 757 174 756 174 757 176 756 174 756 173 755 172 754 170 751 170 752 171 751 173 750 172 749 173 748 172 747 172 747 170 746 168 746 166 745 165 745 164 747 163 745 162 746 160 748 161 750 161 750 163 752 164 755 163 757 164 755 166 754 166 753 168 755 169 755 168 756 168 757 172Z","BT":"M755 156 756 157 756 159 753 159 751 159 749 159 747 158 749 155 750 155 752 155 753 155 755 156Z","NP":"M745 156 745 157 745 159 745 160 742 160 739 159 737 159 735 158 731 157 728 156 725 154 722 153 724 151 725 149 726 149 729 150 731 151 733 152 734 153 736 154 738 155 742 156 745 156Z","PK":"M716 135 714 137 710 137 706 137 705 138 706 140 707 142 709 144 707 145 707 147 704 150 702 153 699 156 696 156 693 158 695 160 695 162 697 163 697 166 691 166 689 168 687 167 687 165 684 163 679 163 675 163 671 164 672 160 676 159 676 158 674 157 674 155 672 154 670 152 669 150 674 152 677 151 678 152 679 151 681 151 684 150 684 148 686 146 688 146 690 145 691 145 693 145 692 143 694 141 695 141 694 139 697 139 698 138 698 137 699 136 699 134 698 133 700 132 703 131 706 131 707 130 709 130 711 131 712 134 716 135Z","AF":"M685 130 686 130 688 130 689 130 691 130 692 130 693 129 695 129 695 127 697 126 698 127 698 128 699 128 698 130 700 131 701 131 702 130 704 129 705 129 708 129 709 130 707 130 706 131 703 131 700 132 698 133 699 134 699 136 698 137 698 138 697 139 694 139 695 141 694 141 692 143 693 145 691 145 690 145 688 146 686 146 684 148 684 150 681 151 679 151 678 152 677 151 674 152 669 150 672 148 671 146 669 146 669 144 668 142 669 140 668 140 669 138 670 134 673 135 675 135 676 134 678 133 679 132 680 130 682 130 683 129 684 129 685 130Z","TJ":"M688 130 690 127 689 125 687 125 688 123 690 124 692 122 693 120 696 120 696 121 696 122 697 122 696 122 693 122 693 124 696 123 699 124 705 124 705 126 706 126 708 127 708 128 708 129 705 129 704 129 702 130 701 131 700 131 698 130 699 128 698 128 698 127 697 126 695 127 695 129 693 129 692 130 691 130 689 130 688 130Z","KG":"M697 116 698 115 700 114 704 115 705 114 706 113 710 114 711 114 716 114 720 114 721 115 723 116 718 118 717 119 714 119 713 121 710 121 708 121 705 123 705 124 699 124 696 123 693 124 693 122 696 122 697 122 699 122 703 120 700 118 698 119 696 118 698 116 697 116Z","TM":"M646 117 647 116 650 116 652 117 654 119 655 119 659 119 658 117 661 116 663 115 667 116 667 118 668 119 671 119 672 119 673 122 676 124 678 125 681 127 685 128 685 130 684 129 683 129 682 130 680 130 679 132 678 133 676 134 675 135 673 135 670 134 670 132 668 132 665 129 662 129 659 128 657 127 656 128 654 128 652 129 650 130 649 128 650 125 648 124 648 122 646 122 647 120 650 120 652 120 650 118 649 116 647 117 647 119 646 117Z","IR":"M635 150 633 149 633 147 632 147 633 145 631 143 628 142 626 139 627 137 628 136 628 134 626 133 624 130 623 128 623 127 623 124 624 123 625 124 626 125 628 126 629 126 632 124 634 123 634 124 633 126 635 127 636 127 637 129 639 130 641 131 645 131 650 131 650 130 652 129 654 128 656 128 657 127 659 128 662 129 665 129 668 132 670 132 670 134 669 138 668 140 669 140 668 142 669 144 669 146 671 146 672 148 669 150 670 152 672 154 674 155 674 157 676 158 676 159 672 160 671 164 666 163 663 162 659 162 658 158 657 158 655 158 652 160 649 159 646 157 643 156 641 153 639 150 638 150 636 149 635 150Z","SY":"M599 142 600 142 600 141 600 139 602 138 601 137 600 137 600 135 600 134 601 133 602 133 602 131 603 132 606 131 607 131 610 131 613 130 614 130 618 130 616 132 615 132 615 134 614 138 608 141 602 144 599 142Z","AM":"M629 126 628 126 627 124 626 124 625 123 624 123 623 122 621 122 622 120 621 119 625 119 627 120 626 121 627 122 627 123 628 123 629 124 629 126Z","SE":"M531 70 532 68 534 66 535 63 533 62 533 58 535 55 538 55 539 54 538 53 542 49 545 46 547 44 549 44 550 43 555 43 556 41 557 41 561 43 565 45 565 49 566 50 562 51 559 53 559 54 555 57 550 59 548 63 550 65 552 66 550 70 547 70 546 75 544 77 541 77 539 79 536 80 535 77 533 74 531 70Z","BY":"M578 77 581 78 582 79 583 78 586 79 586 80 585 81 587 83 588 83 588 84 590 84 591 85 590 86 587 86 588 87 588 89 586 89 585 89 585 91 584 91 581 91 581 90 579 90 578 90 576 90 573 89 570 89 568 89 567 90 565 90 565 89 564 88 566 87 566 86 565 85 565 84 568 84 571 83 572 81 574 80 574 79 575 78 578 77Z","UA":"M588 89 589 89 590 88 591 88 594 88 596 90 595 90 595 91 597 91 598 92 598 93 602 94 604 93 606 95 607 95 611 96 610 98 611 99 610 100 608 100 606 101 606 102 604 103 602 104 600 104 597 105 597 106 596 106 594 105 593 106 592 105 588 105 588 104 585 104 584 105 582 108 581 107 580 107 578 107 579 107 580 106 580 105 580 104 581 104 581 105 583 105 583 104 582 103 582 102 581 101 581 100 580 100 578 100 576 99 575 99 574 99 573 99 572 100 570 100 569 101 568 100 566 100 564 100 563 100 561 99 562 98 563 97 563 96 565 94 566 93 567 92 565 90 567 90 568 89 570 89 573 89 576 90 578 90 579 90 581 90 581 91 584 91 585 91 585 89 586 89 588 89Z","PL":"M565 84 565 85 566 86 566 87 564 88 565 89 565 90 567 92 566 93 565 94 563 96 563 97 560 96 558 96 557 96 555 97 554 96 553 96 552 96 551 94 549 94 549 93 547 93 546 94 545 93 543 92 542 91 541 90 541 89 540 87 539 86 540 85 539 84 541 83 545 82 549 81 552 81 552 82 555 82 558 82 563 82 565 83 565 84Z","AT":"M547 100 547 101 545 101 546 101 545 103 544 104 542 104 541 104 538 104 534 103 534 102 531 103 529 103 528 103 526 102 527 102 527 101 529 102 529 101 532 101 534 101 535 101 536 101 536 99 537 99 538 98 540 98 541 97 542 97 545 98 546 98 547 98 547 99 547 100Z","HU":"M561 99 563 100 561 101 560 103 558 105 556 105 554 105 552 106 551 106 549 106 547 104 546 104 545 103 546 101 545 101 547 101 547 100 549 100 550 101 552 100 553 100 555 99 556 99 557 98 558 98 561 99Z","MD":"M574 99 575 99 576 99 578 100 580 100 581 100 581 101 582 102 582 103 583 104 583 105 581 105 581 104 580 104 580 105 580 106 579 107 578 107 578 106 578 105 578 103 577 102 576 100 575 100 574 99Z","RO":"M578 107 580 107 581 107 582 108 581 109 580 109 579 112 578 112 576 111 572 111 571 112 567 112 565 111 564 112 563 110 562 110 563 110 562 109 562 110 560 109 560 108 558 107 558 106 556 105 558 105 560 103 561 101 563 100 564 100 566 100 568 100 569 101 570 100 572 100 573 99 574 99 575 100 576 100 577 102 578 103 578 105 578 106 578 107Z","LT":"M574 79 574 80 572 81 571 83 568 84 565 84 565 83 563 82 563 81 562 81 559 80 558 78 562 77 566 77 569 77 571 77 574 79Z","LV":"M576 74 577 74 577 76 578 77 575 78 574 79 571 77 569 77 566 77 562 77 558 78 559 76 560 74 563 73 565 75 567 75 568 73 570 72 571 73 574 74 576 74Z","EE":"M578 68 578 69 576 70 577 73 576 74 574 74 571 73 570 72 568 73 568 71 567 72 565 71 565 69 568 68 572 68 575 68 578 68Z","DE":"M539 84 540 85 539 86 540 87 541 89 541 90 542 91 540 92 540 91 539 92 537 92 536 93 534 94 534 95 535 96 536 96 538 98 537 99 536 99 536 101 535 101 534 101 532 101 529 101 529 102 527 101 524 100 523 101 521 101 521 99 522 97 518 97 517 96 517 95 517 94 517 92 517 89 518 89 519 88 520 86 519 85 520 84 522 84 523 85 524 83 524 82 524 81 526 81 528 81 528 82 530 82 530 83 533 83 535 82 538 83 539 84Z","BG":"M563 110 564 112 565 111 567 112 571 112 572 111 576 111 578 112 579 112 578 113 577 115 578 117 575 116 573 117 573 119 570 119 568 118 566 119 564 119 564 117 562 116 563 115 562 115 563 114 564 113 563 112 562 111 563 110Z","GR":"M573 135 573 136 569 136 565 135 566 134 567 135 570 135 572 135 572 136 573 135ZM564 119 566 119 568 118 570 119 573 119 573 117 574 118 573 120 572 120 571 120 569 120 566 120 568 122 566 122 565 122 563 121 563 122 563 123 565 124 564 125 565 126 567 127 567 129 564 128 565 129 563 130 564 132 562 132 560 131 559 129 559 127 558 126 556 124 556 123 557 122 557 121 558 121 558 120 560 120 561 119 563 119 564 119Z","TR":"M624 130 623 131 622 130 619 129 618 130 614 130 613 130 610 131 607 131 606 131 603 132 602 131 602 133 601 133 600 134 599 133 600 132 599 132 596 131 595 133 590 133 588 132 585 131 584 133 582 133 580 131 577 132 575 129 573 127 574 125 573 124 576 121 580 121 581 119 587 119 590 117 593 117 598 117 603 119 607 120 610 119 612 119 615 118 618 118 621 119 622 120 621 122 623 122 624 123 623 124 623 127 623 128 624 130ZM573 117 575 116 578 117 578 118 581 119 580 119 577 119 576 120 573 122 572 121 572 120 573 120 574 118 573 117Z","AL":"M558 120 558 121 557 121 557 122 556 123 555 122 554 122 554 120 554 118 554 117 554 116 555 115 556 115 556 116 557 116 557 117 557 118 557 119 558 120Z","HR":"M546 104 547 104 549 106 551 106 552 106 553 107 554 108 553 109 552 108 550 108 547 108 546 108 545 108 544 108 544 109 545 110 546 111 547 112 548 113 549 114 552 115 551 115 549 114 547 113 544 112 542 110 543 110 541 109 541 108 540 108 539 109 538 108 538 107 540 107 541 107 543 107 543 106 544 106 544 105 546 104Z","CH":"M527 101 527 102 526 102 528 103 529 103 529 104 528 105 526 104 525 105 524 106 523 105 522 106 520 106 519 106 518 104 517 105 517 104 519 102 519 101 520 102 521 101 523 101 524 100 527 101Z","LU":"M517 94 517 95 517 96 516 96 516 94 517 94Z","BE":"M517 92 517 94 516 94 516 96 513 94 512 95 510 93 509 92 507 92 507 91 509 91 511 91 514 90 516 92 517 92Z","NL":"M519 85 520 86 519 88 518 89 517 89 517 92 516 92 514 90 511 91 509 91 511 90 513 86 517 85 519 85Z","PT":"M475 117 476 116 477 116 478 117 479 117 480 117 481 117 482 118 481 119 481 121 480 122 480 123 479 123 480 125 480 127 480 128 479 129 479 130 478 131 477 131 475 131 476 129 475 127 474 127 474 126 474 124 475 123 475 122 476 120 476 119 475 118 475 117Z","ES":"M479 130 479 129 480 128 480 127 480 125 479 123 480 123 480 122 481 121 481 119 482 118 481 117 480 117 479 117 478 117 477 116 476 116 475 117 475 115 474 114 478 112 481 112 485 112 488 113 490 113 495 113 496 114 501 115 502 114 505 116 508 115 508 117 506 119 502 119 502 120 500 122 499 124 500 126 499 127 498 129 496 129 494 131 491 132 488 131 486 132 485 133 484 133 483 132 482 131 479 130Z","IE":"M483 84 483 86 481 88 476 90 472 89 475 86 473 84 477 81 479 80 480 82 479 83 481 83 483 84Z","NC":"M960 292 963 294 964 295 963 296 962 295 960 294 958 292 956 290 956 289 957 289 958 290 960 291 960 292Z","SB":"M950 262 951 263 949 263 948 262 950 262ZM949 260 949 261 947 258 946 256 947 256 948 259 949 260ZM947 261 946 261 944 261 943 260 944 259 945 259 946 260 947 261ZM943 256 944 256 944 257 942 256 941 255 939 254 940 254 941 254 943 256ZM936 253 938 254 937 254 936 253 935 252 936 253Z","NZ":"M991 345 990 346 989 348 987 349 986 348 985 348 987 346 986 344 983 343 983 342 985 341 985 339 985 337 984 335 983 334 981 331 980 329 981 329 982 331 984 331 985 334 987 337 987 335 988 336 989 338 991 339 993 339 994 338 996 338 995 341 994 342 992 342 991 343 992 344 991 345ZM971 354 974 353 975 351 977 349 978 349 978 347 980 346 981 347 981 348 983 347 984 348 984 349 983 351 981 353 980 354 981 355 979 355 976 356 976 358 974 361 972 362 970 363 968 363 966 362 963 362 963 361 964 359 968 356 969 355 971 354Z","AU":"M910 347 912 347 912 350 911 351 911 353 910 353 908 355 907 354 906 354 904 352 904 350 902 348 902 346 904 347 907 348 908 347 910 347ZM850 323 847 324 845 325 845 326 843 327 841 328 839 328 837 327 835 328 833 328 831 329 829 330 828 331 826 331 824 331 821 329 820 328 820 327 821 326 821 325 822 323 821 321 820 318 819 317 820 315 818 313 817 311 817 309 815 307 815 306 816 307 815 305 816 305 817 306 817 305 816 303 816 302 815 301 815 299 816 299 816 297 816 296 817 294 817 296 818 294 821 293 822 292 824 291 825 291 826 291 828 290 830 290 831 289 833 289 836 288 837 287 838 285 840 284 840 283 840 281 842 279 843 281 844 281 843 279 844 278 845 279 845 277 847 275 848 274 849 274 849 273 850 273 850 272 852 272 853 272 855 273 857 275 858 275 860 275 859 273 861 271 862 270 863 268 865 267 866 268 868 267 868 266 866 265 868 264 869 265 871 266 873 267 874 267 876 267 877 267 878 267 879 266 880 268 880 269 879 270 878 270 878 271 877 273 876 274 876 275 879 277 881 277 882 278 884 280 885 280 886 281 887 282 889 283 891 282 892 280 892 279 893 277 894 275 893 274 893 273 893 271 893 269 894 269 894 268 894 266 895 265 895 264 896 263 897 264 897 266 898 266 898 268 899 269 899 271 899 272 900 274 902 273 902 274 904 275 904 276 904 279 905 280 906 283 906 284 907 286 910 287 912 289 913 290 913 291 915 292 916 295 917 295 918 296 919 296 919 299 921 300 922 301 925 304 925 306 925 307 925 309 927 311 926 314 926 315 925 318 925 319 925 321 923 324 921 325 920 327 919 329 919 331 918 332 917 335 917 336 917 337 915 338 912 338 909 339 908 341 906 342 904 341 902 340 903 339 901 339 899 341 897 340 895 340 893 340 891 339 889 337 888 335 888 334 886 333 884 332 885 331 884 329 883 331 880 331 882 330 882 328 883 327 883 325 881 327 879 328 878 330 876 329 876 328 874 326 872 325 873 324 869 322 867 322 865 321 860 321 856 322 853 323 850 323Z","LK":"M727 212 727 215 726 216 723 217 722 215 721 211 723 206 725 208 726 210 727 212Z","CN":"M804 183 802 182 802 180 803 178 806 177 808 178 808 179 807 180 806 181 804 183ZM723 116 723 114 725 113 722 109 728 107 729 107 731 102 737 103 738 102 738 99 741 98 743 97 744 96 744 98 747 100 751 101 753 103 752 106 753 108 756 108 760 108 763 110 765 110 766 113 768 115 771 115 776 115 780 115 783 115 787 117 790 117 792 118 795 116 799 115 803 115 807 114 809 113 811 112 810 111 809 110 811 108 812 108 815 109 818 107 822 106 824 104 826 104 830 103 832 104 833 103 830 101 828 100 826 101 823 100 822 101 821 100 823 97 824 95 827 96 831 94 831 93 834 90 835 89 835 87 834 87 836 85 840 85 843 85 847 86 850 87 852 89 853 91 854 92 855 95 859 96 863 98 864 101 868 101 870 99 875 99 874 101 873 102 872 105 870 108 866 107 864 108 865 111 864 114 863 114 863 116 861 114 860 115 856 117 856 118 854 118 852 117 851 119 847 121 845 122 841 123 839 125 836 125 838 124 837 123 839 121 838 120 835 121 832 123 831 124 828 124 826 126 828 128 830 128 830 129 833 130 836 128 838 129 840 129 840 131 836 132 835 133 832 134 831 136 834 138 835 141 837 143 839 145 839 147 837 148 838 150 839 150 839 153 838 155 836 155 834 158 832 162 830 165 826 168 822 170 819 170 817 172 816 171 815 172 811 173 808 174 807 177 805 177 805 175 805 174 801 173 800 173 797 173 796 172 796 170 794 170 793 168 790 170 788 170 785 170 784 171 782 171 783 175 781 174 781 173 779 173 778 173 776 172 776 170 775 169 774 166 771 167 771 164 774 161 774 159 774 157 773 156 772 155 770 155 767 154 768 153 767 152 765 153 763 152 759 154 757 156 755 156 753 155 752 155 750 155 749 155 747 158 746 155 745 156 742 156 738 155 736 154 734 153 733 152 731 151 729 150 726 149 725 149 721 148 719 146 718 143 720 143 720 142 719 140 719 138 716 135 712 134 711 131 709 130 708 129 708 128 708 127 706 126 705 126 705 124 705 123 708 121 710 121 713 121 714 119 717 119 718 118 723 116Z","CN-TW":"M838 166 837 170 835 172 834 170 834 168 835 165 837 163 839 164 838 166Z","IT":"M529 103 531 103 534 102 534 103 538 104 538 106 539 107 537 106 534 107 534 109 535 111 538 112 539 115 542 117 544 117 545 117 544 118 547 119 549 120 551 121 551 122 551 123 549 121 547 121 546 123 548 124 547 125 546 125 545 128 544 128 544 127 544 126 545 125 544 123 543 122 542 122 541 121 539 120 538 119 536 119 534 117 531 116 529 114 528 111 527 111 525 110 523 110 522 112 521 112 521 111 519 110 519 108 520 107 519 106 520 106 522 106 523 105 524 106 525 105 526 104 528 105 529 104 529 103ZM541 127 543 127 542 129 543 130 542 132 540 131 538 130 535 129 535 127 538 128 541 127ZM524 120 526 119 527 121 527 125 526 124 524 125 523 125 523 121 523 120 524 120Z","DK":"M528 81 526 81 524 81 523 79 522 76 523 76 524 75 526 75 527 74 529 73 529 74 528 75 529 76 530 77 530 78 529 77 527 79 528 81ZM534 77 535 79 534 81 531 80 530 78 534 77Z","GB":"M483 84 481 83 479 83 480 82 479 80 481 80 484 82 483 84ZM491 85 492 83 490 82 487 81 486 80 487 79 486 78 484 80 484 77 483 76 484 73 486 70 488 71 492 70 489 73 492 73 495 73 494 75 491 78 494 78 497 82 499 82 501 85 501 86 505 87 504 89 503 89 504 91 502 92 498 92 493 93 492 93 490 94 487 93 485 95 484 94 488 91 491 90 490 90 486 90 485 89 488 88 487 87 487 85 491 85Z","IS":"M460 49 459 51 462 52 459 55 451 56 448 57 445 57 437 56 440 54 433 53 438 53 438 52 432 51 434 49 439 49 443 51 447 49 451 50 455 49 460 49Z","AZ":"M629 117 630 117 632 119 633 119 633 118 635 117 636 119 638 121 639 121 640 122 638 122 637 124 637 125 636 126 636 127 635 127 633 126 634 124 634 123 632 124 629 126 629 124 628 123 627 123 627 122 626 121 627 120 625 119 626 118 628 119 629 119 630 119 628 117 629 117ZM628 126 626 125 625 124 624 123 625 123 626 124 627 124 628 126Z","GE":"M611 113 611 112 614 113 618 113 622 115 624 115 626 115 627 116 629 117 628 117 630 119 629 119 628 119 626 118 625 119 621 119 618 118 615 118 616 117 615 115 614 114 612 114 611 113Z","PH":"M836 198 834 196 837 196 838 197 837 199 836 198ZM841 206 841 205 842 203 843 203 843 205 845 202 844 205 843 206 843 207 842 208 840 206 841 206ZM851 210 851 212 851 213 851 216 850 213 848 214 849 217 848 218 845 216 844 214 845 213 843 212 842 213 841 213 839 214 839 213 840 211 842 210 843 209 844 210 846 210 847 208 849 208 848 206 851 208 851 209 851 210ZM829 207 825 210 827 208 829 206 831 205 832 202 832 204 831 206 829 207ZM840 183 839 184 840 186 840 188 838 189 838 191 838 194 840 194 841 194 844 195 844 197 845 197 845 199 842 197 841 196 841 197 839 195 836 195 835 195 835 194 836 193 835 192 835 193 834 192 833 191 833 188 834 189 834 184 835 182 837 182 839 183 840 182 840 183ZM839 202 839 200 840 201 842 201 842 202 841 203 839 204 839 203 839 202ZM849 200 849 203 847 202 847 203 848 205 847 205 847 203 846 203 845 201 847 202 847 201 845 198 848 199 849 200Z","MY":"M778 215 781 216 781 218 783 217 784 216 786 218 787 220 787 222 787 223 787 224 788 226 790 229 790 230 788 230 785 228 782 226 781 224 780 222 779 220 778 219 779 217 778 215ZM827 222 825 221 822 221 821 225 820 225 818 229 816 230 813 229 812 229 811 231 809 231 807 231 805 230 805 228 807 229 809 228 809 226 811 225 814 225 816 223 817 221 818 222 819 221 820 221 821 220 821 218 823 216 824 214 825 214 827 215 827 217 829 217 831 218 831 219 829 220 829 221 827 222Z","BN":"M821 218 821 220 820 221 819 221 818 222 817 221 818 220 821 218Z","SI":"M538 104 541 104 542 104 544 104 545 103 546 104 544 105 544 106 543 106 543 107 541 107 540 107 538 107 539 107 538 106 538 104Z","FI":"M579 41 579 43 583 45 581 47 584 51 582 53 585 55 583 57 588 59 586 60 584 62 578 65 573 65 568 67 564 67 562 66 559 65 560 62 558 59 560 58 562 56 569 53 571 52 570 51 566 50 565 49 565 45 561 43 557 41 559 41 562 42 566 42 569 43 571 41 573 39 577 38 581 40 579 41Z","SK":"M563 97 562 98 561 99 558 98 557 98 556 99 555 99 553 100 552 100 550 101 549 100 547 100 547 99 547 98 548 98 549 98 550 97 550 96 551 96 552 96 553 96 554 96 555 97 557 96 558 96 560 96 563 97Z","CZ":"M542 91 543 92 545 93 546 94 547 93 549 93 549 94 551 94 552 96 551 96 550 96 550 97 549 98 548 98 547 98 546 98 545 98 542 97 541 97 540 98 538 98 536 96 535 96 534 95 534 94 536 93 537 92 539 92 540 91 540 92 542 91Z","ER":"M601 193 601 192 602 188 602 186 603 185 605 185 607 183 608 187 609 189 611 190 614 193 616 195 617 196 618 197 620 198 619 199 618 198 617 198 616 196 614 195 614 194 611 193 609 193 609 192 607 193 605 192 604 194 601 193Z","JP":"M894 124 892 127 892 130 891 132 891 134 890 136 886 137 881 137 877 140 875 139 875 137 870 138 867 139 864 139 867 141 865 146 863 147 862 146 862 144 861 143 859 141 862 140 864 138 866 137 868 135 874 134 877 135 880 130 882 131 886 128 887 127 889 124 889 121 890 119 893 118 894 122 894 124ZM902 111 904 110 904 113 900 114 898 117 893 115 892 118 889 118 888 115 890 113 893 113 894 109 894 107 898 110 900 111 902 111ZM868 140 869 139 871 139 872 138 874 138 874 139 873 141 872 140 870 141 869 142 868 142 868 140Z","PY":"M338 289 339 291 339 295 342 295 343 295 345 295 346 296 346 299 346 300 347 300 348 300 349 300 349 302 349 303 348 305 348 307 345 309 343 310 340 309 337 309 340 304 340 303 337 302 333 300 331 300 326 295 327 292 327 290 328 288 333 287 336 287 338 289Z","YE":"M644 181 647 185 648 187 646 188 645 189 645 190 642 191 638 192 635 194 634 195 633 194 632 196 630 196 627 196 626 197 625 197 625 198 624 198 623 198 621 198 620 197 620 195 620 194 619 192 618 191 619 191 619 190 619 189 619 188 620 187 620 186 621 185 622 185 626 185 629 185 630 185 631 186 632 186 634 183 636 182 644 181Z","SA":"M597 152 600 152 601 151 602 150 604 150 605 149 606 149 603 146 608 144 609 144 612 145 616 147 624 152 629 153 632 153 633 154 634 154 636 156 637 157 637 158 639 159 639 160 639 161 640 162 640 163 641 164 641 165 642 165 643 165 643 166 643 167 644 169 653 171 653 170 655 172 653 178 644 181 636 182 634 183 632 186 631 186 630 185 629 185 626 185 622 185 621 185 620 186 620 187 619 188 618 187 618 186 617 185 616 184 615 181 614 179 612 177 611 177 609 174 608 172 609 171 607 168 606 166 604 166 603 164 603 162 602 162 601 160 599 157 598 155 596 155 597 154 597 153 597 152Z","CY":"M591 136 592 136 593 136 594 136 592 137 590 137 590 136 591 136Z","MA":"M494 136 495 137 495 139 496 142 497 143 496 144 493 144 491 145 490 145 490 148 487 149 485 150 483 151 480 151 476 153 476 157 476 158 474 158 473 159 472 159 471 158 468 159 467 161 465 165 461 168 460 171 459 173 459 174 453 174 453 173 454 172 455 170 455 169 456 167 457 166 458 165 459 164 459 162 460 160 462 159 464 157 465 155 468 155 470 153 471 153 473 150 473 147 474 144 474 143 476 141 479 140 481 139 483 136 484 134 486 134 487 135 490 135 493 136 494 136Z","EG":"M602 172 591 172 581 172 569 172 569 162 569 152 569 150 569 148 569 147 570 146 574 146 576 146 579 147 580 148 582 147 584 146 586 146 588 146 589 147 589 146 592 147 594 147 595 147 597 151 596 153 596 155 595 156 594 157 593 156 592 154 590 150 590 151 591 154 593 156 595 161 596 162 597 164 599 167 599 169 602 172Z","LY":"M569 172 569 178 566 178 566 179 555 174 544 168 541 170 539 171 538 169 533 168 532 166 530 165 529 166 528 164 528 163 526 161 527 160 527 158 527 156 527 155 527 153 527 152 526 149 528 149 528 147 528 146 530 145 530 144 532 143 532 141 535 142 536 142 539 142 542 144 544 146 546 147 550 148 553 149 554 149 556 147 555 145 556 144 558 142 560 142 564 143 565 144 566 144 569 145 570 146 569 147 569 148 569 150 569 152 569 162 569 172Z","ET":"M633 211 625 219 621 220 619 222 617 222 616 222 614 222 613 222 611 223 610 224 608 224 607 223 606 223 602 221 600 221 599 220 599 219 598 218 596 215 595 214 595 213 593 212 592 212 592 210 594 210 594 209 594 207 595 204 596 203 597 202 598 200 600 198 601 196 601 193 604 194 605 192 607 193 609 192 609 193 611 193 614 194 614 195 616 196 617 198 618 198 617 200 616 201 616 202 616 203 618 203 618 202 619 203 618 204 619 205 620 207 621 208 630 211 633 211Z","DJ":"M618 198 619 199 620 198 620 199 620 200 619 201 620 201 619 203 618 202 618 203 616 203 616 202 616 201 617 200 618 198Z","UG":"M594 236 589 236 585 236 584 236 583 237 582 237 582 235 583 234 583 232 584 230 585 229 586 228 587 227 585 227 586 224 587 223 589 223 591 223 593 223 594 222 596 223 596 225 597 228 596 230 595 232 594 233 594 236Z","RW":"M584 236 586 238 585 240 583 240 582 241 581 241 581 240 581 239 581 238 582 237 583 237 584 236Z","BA":"M552 115 549 114 548 113 547 112 546 111 545 110 544 109 544 108 545 108 546 108 547 108 550 108 552 108 553 109 554 109 553 110 554 111 554 112 553 112 553 113 552 113 552 115Z","MK":"M562 116 564 117 564 119 563 119 561 119 560 120 558 120 557 119 557 118 557 117 558 117 559 116 560 116 561 116 562 116Z","RS":"M552 106 554 105 556 105 558 106 558 107 560 108 560 109 562 110 562 109 563 110 562 110 563 110 562 111 563 112 564 113 563 114 562 115 563 115 562 116 561 116 560 116 560 115 560 114 559 114 558 114 558 113 557 113 557 114 556 114 555 114 555 113 554 113 553 112 554 112 554 111 553 110 554 109 553 109 554 108 553 107 552 106Z","ME":"M556 115 555 115 554 116 554 117 553 117 552 116 551 115 552 115 552 113 553 113 553 112 554 113 555 113 555 114 556 114 556 115Z","XK":"M557 117 557 116 556 116 556 115 556 114 557 114 557 113 558 113 558 114 559 114 560 114 560 115 560 116 559 116 558 117 557 117Z","TT":"M329 203 330 203 331 203 331 205 328 206 328 205 329 205 329 203Z","SS":"M586 224 583 222 583 221 581 221 580 221 579 221 578 221 576 219 576 218 574 217 573 215 572 214 570 212 568 210 566 209 567 209 568 209 569 206 570 205 572 204 572 205 574 207 575 207 577 207 578 207 580 207 581 207 582 206 582 205 583 205 586 206 587 206 588 204 590 203 590 201 589 200 591 200 591 199 592 200 592 202 592 204 594 205 594 206 594 207 594 209 594 210 592 210 592 212 593 212 595 213 595 214 596 215 598 218 596 220 594 222 593 223 591 223 589 223 587 223 586 224Z"}};
  let geoBase = null, mapaDir = 'salientes';
  segmentado('mapa-dir', (v) => { mapaDir = v; anDatos = null; refrescarVista(true); });
  $('mapa-fuente').addEventListener('click', () => abrirWeb('https://db-ip.com'));
  const num4 = (s) => s.split('.').reduce((a, b) => a * 256 + Number(b), 0);
  function alto64(s) {
    // Los primeros 64 bits de una IPv6 (bastan para saber el país).
    const [a, b] = s.split('::'), x = a ? a.split(':') : [], y = b ? b.split(':') : [];
    const g = b !== undefined ? [...x, ...Array(Math.max(0, 8 - x.length - y.length)).fill('0'), ...y] : x;
    return g.slice(0, 4).reduce((v, k) => (v << 16n) | BigInt('0x' + (k || '0')), 0n);
  }
  async function obtenerGeo() {
    if (geoBase) return geoBase;
    const r = await fetch('/api/geo', { headers: { Authorization: 'Bearer ' + CLAVE }, cache: 'no-store' });
    if (r.status === 202) { const j = await r.json().catch(() => ({})); return { espera: j.estado === 'error' ? j.error || 'No se pudo bajar la base de países.' : 'Bajando la base de países de DB-IP (una vez al mes)…' }; }
    if (r.status === 404) return { espera: 'La sección Mapa no se cargó: vuelve a instalar la actualización.' };
    if (!r.ok) throw new Error('base de países: HTTP ' + r.status);
    const txt = await new Response(r.body.pipeThrough(new DecompressionStream('gzip'))).text();
    const v4 = [[], [], []], v6 = [[], [], []], paises = [], idx = new Map();
    for (const l of txt.split('\n')) {
      const c = l.split(','); if (c.length < 3) continue;
      const pa = c[2].trim(); let k = idx.get(pa); if (k === undefined) { k = paises.length; paises.push(pa); idx.set(pa, k); }
      const t = c[0].includes(':') ? v6 : v4, f = c[0].includes(':') ? alto64 : num4;
      t[0].push(f(c[0])); t[1].push(f(c[1])); t[2].push(k);
    }
    geoBase = { v4: [Uint32Array.from(v4[0]), Uint32Array.from(v4[1]), Uint16Array.from(v4[2])], v6: [BigUint64Array.from(v6[0]), BigUint64Array.from(v6[1]), Uint16Array.from(v6[2])], paises };
    return geoBase;
  }
  function paisDe(g, ip) {
    let s = String(ip || '').replace(/^\[|\]$/g, '').replace(/^::ffff:(?=\d+\.)/i, '');
    const v6 = s.includes(':'), t = v6 ? g.v6 : g.v4, v = v6 ? alto64(s) : num4(s);
    let lo = 0, hi = t[0].length - 1, k = -1;
    while (lo <= hi) { const m = (lo + hi) >> 1; if (t[0][m] <= v) { k = m; lo = m + 1; } else hi = m - 1; }
    return k >= 0 && v <= t[1][k] ? g.paises[t[2][k]] : 'ZZ';
  }
  const nombresPais = (() => { try { return new Intl.DisplayNames(['es'], { type: 'region' }); } catch (e) { return null; } })();
  const nombrePais = (c) => { if (c === 'ZZ') return 'Red local o reservada'; try { return (nombresPais && nombresPais.of(c)) || c; } catch (e) { return c; } };
  // Lo que viene del motor por IP: Extremos del periodo (salientes) o las conexiones entrantes de este momento.
  async function datosMapa(rango) {
    const g = await obtenerGeo(); if (g.espera) return g;
    if (mapaDir === 'entrantes') {
      const x = await api('expuesto');
      return { g, lista: aLista(x.entrantes).map((e) => ({ ip: String(e.desde).replace(/:\d+$/, ''), apps: [e.programa], n: 1, u: 0, d: 0, redes: ['tcp'] })) };
    }
    const x = await apiAn('vista=extremos&rango=' + rango);
    return { g, lista: aLista(x.lista), cargando: x.cargando };
  }
  function pintarMapa(x) {
    const caja = $('mapa'), ent = mapaDir === 'entrantes';
    if (!caja.childNodes.length) for (const [c, d] of Object.entries(MAPA.p)) caja.append(svg('path', { d, 'data-c': c }));
    $('mapa-titulo').textContent = ent ? 'Conexiones entrantes por país · ahora' : 'Datos por país · ' + textoPeriodo(anPeriodo.valor()).replace(/^en /, '');
    $('an-periodo').classList.toggle('inactivo', ent);
    if (x.espera) { $('mapa-nota').textContent = x.espera; llenar('mapa-tabla', ...vacioFila(7, x.espera)); return; }
    const L = x.lista || [], por = new Map();
    opcionesFiltro(L.flatMap((y) => aLista(y.apps)), []);
    for (const y of L) {
      const apps = aLista(y.apps);
      if ((AF.app && !apps.includes(AF.app)) || (AF.red && !aLista(y.redes).includes(AF.red))) continue;
      const c = paisDe(x.g, y.ip); let p = por.get(c);
      if (!p) por.set(c, (p = { c, n: 0, ips: 0, d: 0, u: 0, apps: new Map(), dest: new Map() }));
      p.n += y.n || 0; p.ips++; p.d += y.d || 0; p.u += y.u || 0;
      apps.forEach((a) => p.apps.set(a, (p.apps.get(a) || 0) + ((y.u + y.d) || 1) / apps.length));
      const dn = aLista(y.hosts)[0] || y.ip; p.dest.set(dn, (p.dest.get(dn) || 0) + ((y.u + y.d) || y.n || 1));
    }
    const minB = minBytes(), valor = (p) => (ent ? p.n : p.u + p.d);
    const lista = [...por.values()].filter((p) => p.u + p.d >= minB && conTexto([p.c, nombrePais(p.c), ...p.apps.keys()])).sort((a, b) => valor(b) - valor(a));
    const max = Math.max(1, ...lista.map(valor)), val = new Map(lista.map((p) => [p.c, p]));
    caja.querySelectorAll('path').forEach((pa) => {
      const p = val.get(pa.dataset.c), t = p ? Math.log1p(valor(p)) / Math.log1p(max) : 0;
      pa.style.fill = p ? 'color-mix(in srgb, var(--acento) ' + Math.round(18 + 82 * t) + '%, var(--bg3))' : '';
    });
    mapaPaises = val; if (fichaFija) fichaPais(fichaFija, null);
    $('mapa-max').textContent = ent ? max + ' conexiones' : bytes(max);
    const sinMapa = lista.filter((p) => p.c !== 'ZZ' && !MAPA.p[p.c]).length;
    $('mapa-nota').textContent = x.cargando ? leyendo(x.cargando) : sinMapa === 1 ? 'Un país es muy pequeño para verse en el mapa: está en la tabla.' : sinMapa ? sinMapa + ' países son muy pequeños para verse en el mapa: están en la tabla.' : '';
    $('an-cuenta').textContent = lista.length + (lista.length === 1 ? ' país' : ' países');
    llenar('mapa-tabla', ...(lista.length ? lista.map((p) => h('tr', null, h('td', null, nombrePais(p.c), h('span', { class: 'ruta' }, p.c)),
      h('td', { class: 'num', 'data-v': p.n }, String(p.n)), h('td', { class: 'num', 'data-v': p.ips }, String(p.ips)),
      ent ? h('td', { class: 'num' }, '') : tdb(p.d), ent ? h('td', { class: 'num' }, '') : tdb(p.u), ent ? h('td', { class: 'num' }, '') : tdb(p.u + p.d),
      h('td', null, [...p.apps.entries()].sort((a, b) => b[1] - a[1]).slice(0, 4).map((a) => a[0]).join(', '))))
      : vacioFila(7, ent ? 'Ningún equipo de internet está conectado a tu PC en este momento.' : L.length ? 'Ningún país coincide con los filtros.' : 'No hay conexiones registradas ' + textoPeriodo(anPeriodo.valor()) + '.')));
  }

  // Ficha de un país: aparece al pasar el mouse y queda fija con un clic (se cierra con ×, Escape o clic fuera del mapa).
  let mapaPaises = new Map(), fichaFija = '';
  function fichaPais(c, ev) {
    const f = $('mapa-ficha'), p = mapaPaises.get(c), ent = mapaDir === 'entrantes';
    const lista = (m, conBytes) => [...m.entries()].sort((a, b) => b[1] - a[1]).slice(0, 5).map(([k, v]) => h('div', { class: 'dato' }, h('span', { class: 'corto', title: k }, k), h('span', { class: 'num' }, conBytes ? bytes(v) : '')));
    f.replaceChildren(...[h('div', { class: 'graf-cab' }, h('h2', null, nombrePais(c), ' ', h('span', { class: 'tenue' }, c)),
      fichaFija ? h('button', { class: 'aviso-cerrar', title: 'Cerrar', 'aria-label': 'Cerrar', on: { click: () => { fichaFija = ''; f.hidden = true; } } }, '×') : null),
      ...(!p ? [h('p', { class: 'tenue' }, ent ? 'Ninguna conexión entrante desde este país ahora.' : 'Sin conexiones con este país ' + textoPeriodo(anPeriodo.valor()) + '.')] : [
        h('div', { class: 'dato' }, h('span', null, ent ? 'Conexiones entrantes ahora' : 'Conexiones salientes'), h('span', { class: 'num' }, String(p.n))),
        h('div', { class: 'dato' }, h('span', null, 'Direcciones IP'), h('span', { class: 'num' }, String(p.ips))),
        ent ? null : h('div', { class: 'dato' }, h('span', null, 'Datos'), h('span', { class: 'num' }, bytes(p.u + p.d) + ' (↓ ' + bytes(p.d) + ' · ↑ ' + bytes(p.u) + ')')),
        h('h2', { class: 'separa-arriba' }, ent ? 'Programas que las reciben' : 'Aplicaciones'), ...lista(p.apps, !ent),
        h('h2', { class: 'separa-arriba' }, ent ? 'Desde' : 'Servidores'), ...lista(p.dest, !ent)])].filter(Boolean));
    f.hidden = false;
    if (ev) {
      const r = f.parentElement.getBoundingClientRect(), w = f.offsetWidth, alto = f.offsetHeight;
      let x = ev.clientX - r.left + 16, y = ev.clientY - r.top + 16;
      if (x + w > r.width) x = ev.clientX - r.left - w - 16;
      if (y + alto > r.height) y = Math.max(0, r.height - alto);
      f.style.left = Math.max(0, x) + 'px'; f.style.top = y + 'px';
    }
  }
  $('mapa').addEventListener('mousemove', (e) => { const c = e.target.dataset && e.target.dataset.c; if (!fichaFija && c) fichaPais(c, e); });
  $('mapa').addEventListener('mouseleave', () => { if (!fichaFija) $('mapa-ficha').hidden = true; });
  $('mapa').addEventListener('click', (e) => { const c = e.target.dataset && e.target.dataset.c; fichaFija = c || ''; if (c) fichaPais(c, e); else $('mapa-ficha').hidden = true; });
  document.addEventListener('click', (e) => { if (fichaFija && !e.target.closest('.mapa-caja')) { fichaFija = ''; $('mapa-ficha').hidden = true; } });
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && fichaFija) { fichaFija = ''; $('mapa-ficha').hidden = true; } });

  $('an-dns-sw').addEventListener('click', async () => {
    const activo = $('an-dns-sw').getAttribute('aria-checked') !== 'true';
    try { await api('dns', { activo }); refrescarVista(true); } catch (e) { aviso(e.message); }
  });
  const accionCaptura = async (accion) => { try { await api('captura', { accion }); refrescarVista(true); } catch (e) { aviso(e.message); } };
  $('cap-iniciar').addEventListener('click', () => accionCaptura('iniciar'));
  $('cap-detener').addEventListener('click', () => accionCaptura('detener'));
  $('cap-carpeta').addEventListener('click', () => accionCaptura('carpeta'));

  // ---------- Visor de capturas (.pcapng) ----------
  // Lee el archivo en el panel: bloques SHB/IDB/EPB/SPB, Ethernet o IP crudo, IPv4/IPv6, TCP/UDP/ICMP, DNS, TLS (nombre del
  // sitio), HTTP y QUIC. pktmon guarda cada paquete en varias capas de Windows: «Quitar copias repetidas» deja uno.
  const ipv4 = (b, o) => b[o] + '.' + b[o + 1] + '.' + b[o + 2] + '.' + b[o + 3];
  function ipv6(b, o) {
    const g = []; for (let i = 0; i < 16; i += 2) g.push(((b[o + i] << 8) | b[o + i + 1]).toString(16));
    let txt = g.join(':'); const m = txt.match(/(^|:)0(:0)+(:|$)/g);
    if (m) { const largo = m.sort((x, y) => y.length - x.length)[0]; txt = txt.replace(largo, '::'); }
    return txt;
  }
  const mac = (b, o) => [...b.subarray(o, o + 6)].map((x) => x.toString(16).padStart(2, '0')).join(':');
  const TIPOS_DNS = { 1: 'A', 2: 'NS', 5: 'CNAME', 6: 'SOA', 12: 'PTR', 15: 'MX', 16: 'TXT', 28: 'AAAA', 33: 'SRV', 64: 'SVCB', 65: 'HTTPS' };
  function nombreDns(b, o, fin, saltos) {
    const partes = []; let n = 0;
    while (o < fin && n++ < 64) {
      const l = b[o];
      if (l === 0) return partes.join('.');
      if ((l & 0xc0) === 0xc0) { if (saltos > 5 || o + 1 >= fin) break; return partes.concat(nombreDns(b, ((l & 0x3f) << 8) | b[o + 1], fin, saltos + 1) || []).join('.'); }
      partes.push(String.fromCharCode(...b.subarray(o + 1, Math.min(o + 1 + l, fin)))); o += l + 1;
    }
    return partes.join('.');
  }
  function dns(b, o, fin) {
    if (fin - o < 12) return null;
    const flags = (b[o + 2] << 8) | b[o + 3], qd = (b[o + 4] << 8) | b[o + 5];
    let txt = (flags & 0x8000) ? 'Respuesta DNS' : 'Consulta DNS';
    if (qd) {
      const v = new DataView(b.buffer, b.byteOffset);
      let p = o + 12, nombre = nombreDns(b.subarray(o, fin), 12, fin - o, 0);
      while (p < fin && b[p] !== 0) { if ((b[p] & 0xc0) === 0xc0) { p++; break; } p += b[p] + 1; }
      p++; const tipo = p + 2 <= fin ? v.getUint16(p) : 0;
      txt += ' ' + (TIPOS_DNS[tipo] || tipo) + ' ' + nombre;
    }
    if ((flags & 0x8000) && (flags & 0xf)) txt += ' · error ' + (flags & 0xf);
    return txt;
  }
  function sni(b, o, fin) {
    // ClientHello de TLS: busca la extensión server_name.
    try {
      if (b[o] !== 0x16 || b[o + 5] !== 0x01) return null;
      let p = o + 9 + 2 + 32; p += 1 + b[p];
      p += 2 + ((b[p] << 8) | b[p + 1]); p += 1 + b[p];
      const finExt = p + 2 + ((b[p] << 8) | b[p + 1]); p += 2;
      while (p + 4 <= Math.min(finExt, fin)) {
        const tipo = (b[p] << 8) | b[p + 1], l = (b[p + 2] << 8) | b[p + 3];
        if (tipo === 0) { const nl = (b[p + 7] << 8) | b[p + 8]; return String.fromCharCode(...b.subarray(p + 9, Math.min(p + 9 + nl, fin))); }
        p += 4 + l;
      }
    } catch (e) { /* paquete cortado */ }
    return '';
  }
  function decodificar(b, tipoEnlace) {
    const r = { src: '', dst: '', proto: '', info: '', capas: [] };
    let o = 0, et = 0;
    // pktmon marca todo como Ethernet, pero los paquetes del túnel (Wintun) vienen como IP sin cabecera Ethernet.
    if (tipoEnlace === 1 && b.length >= 20 && (((b[0] >> 4) === 4 && (b[0] & 0xf) >= 5 && ((b[2] << 8) | b[3]) === b.length) || ((b[0] >> 4) === 6 && b.length >= 40 && ((b[4] << 8) | b[5]) + 40 === b.length))) tipoEnlace = 101;
    if (tipoEnlace === 1) {
      if (b.length < 14) { r.proto = 'Ethernet'; return r; }
      et = (b[12] << 8) | b[13]; o = 14;
      r.capas.push('Ethernet · ' + mac(b, 6) + ' → ' + mac(b, 0));
      if (et === 0x8100 && b.length >= 18) { et = (b[16] << 8) | b[17]; o = 18; }
    } else if (tipoEnlace === 101 || tipoEnlace === 12 || tipoEnlace === 228 || tipoEnlace === 229) { et = (b[0] >> 4) === 6 ? 0x86dd : 0x0800; }
    else { r.proto = 'Enlace ' + tipoEnlace; return r; }
    let ip = 0, fin = b.length;
    if (et === 0x0806) { r.proto = 'ARP'; if (b.length >= o + 28) { const op = (b[o + 6] << 8) | b[o + 7]; r.src = ipv4(b, o + 14); r.dst = ipv4(b, o + 24); r.info = op === 1 ? '¿Quién tiene ' + r.dst + '? Pregunta ' + r.src : r.src + ' está en ' + mac(b, o + 8); } return r; }
    if (et === 0x0800 && b.length >= o + 20) {
      const ihl = (b[o] & 0xf) * 4, tot = (b[o + 2] << 8) | b[o + 3]; ip = b[o + 9];
      r.src = ipv4(b, o + 12); r.dst = ipv4(b, o + 16); fin = Math.min(b.length, o + (tot || b.length - o));
      r.capas.push('IPv4 · ' + r.src + ' → ' + r.dst + ' · TTL ' + b[o + 8] + ' · ' + tot + ' bytes');
      if (((b[o + 6] & 0x1f) << 8 | b[o + 7]) !== 0) { r.proto = 'IPv4'; r.info = 'Fragmento'; return r; }
      o += ihl;
    } else if (et === 0x86dd && b.length >= o + 40) {
      ip = b[o + 6]; r.src = ipv6(b, o + 8); r.dst = ipv6(b, o + 24); fin = Math.min(b.length, o + 40 + ((b[o + 4] << 8) | b[o + 5]));
      r.capas.push('IPv6 · ' + r.src + ' → ' + r.dst + ' · saltos ' + b[o + 7]);
      o += 40;
      for (let k = 0; k < 6 && [0, 43, 60].includes(ip) && o + 8 <= fin; k++) { ip = b[o]; o += (b[o + 1] + 1) * 8; }
    } else { r.proto = '0x' + et.toString(16); return r; }
    if (ip === 6 && o + 20 <= fin) {
      const sp = (b[o] << 8) | b[o + 1], dp = (b[o + 2] << 8) | b[o + 3], off = (b[o + 12] >> 4) * 4, fl = b[o + 13];
      const nf = ['FIN', 'SYN', 'RST', 'PSH', 'ACK', 'URG'].filter((x, i) => fl & (1 << i)).join(', ');
      const datos = Math.max(0, fin - o - off), d0 = o + off;
      r.src += ':' + sp; r.dst += ':' + dp; r.proto = 'TCP';
      r.info = sp + ' → ' + dp + ' [' + nf + ']' + (datos ? ' · ' + datos + ' bytes' : '');
      r.capas.push('TCP · ' + sp + ' → ' + dp + ' · ' + nf + ' · seq ' + new DataView(b.buffer, b.byteOffset).getUint32(o + 4) + ' · ventana ' + ((b[o + 14] << 8) | b[o + 15]));
      if (datos) {
        const nombre = sni(b, d0, fin);
        if (nombre !== null) { r.proto = 'TLS'; r.info = 'Saludo TLS' + (nombre ? ' · ' + nombre : ''); }
        else if (b[d0] >= 0x14 && b[d0] <= 0x17 && b[d0 + 1] === 3) { r.proto = 'TLS'; r.info = { 0x14: 'Cambio de cifrado', 0x15: 'Alerta TLS', 0x16: 'Saludo TLS', 0x17: 'Datos cifrados' }[b[d0]] + ' · ' + datos + ' bytes'; }
        else {
          const t = String.fromCharCode(...b.subarray(d0, Math.min(d0 + 120, fin)));
          const m = t.match(/^(GET|POST|PUT|HEAD|DELETE|OPTIONS|PATCH|CONNECT) (\S+) HTTP\/1\.[01]/) || t.match(/^(HTTP\/1\.[01] \d{3}[^\r\n]*)/);
          if (m) { r.proto = 'HTTP'; r.info = m[0]; const hst = t.match(/\r\nHost: ([^\r\n]+)/i); if (hst) r.info += ' · ' + hst[1]; }
          else if (sp === 53 || dp === 53) { r.proto = 'DNS'; r.info = dns(b, d0 + 2, fin) || r.info; }
        }
      }
      return r;
    }
    if (ip === 17 && o + 8 <= fin) {
      const sp = (b[o] << 8) | b[o + 1], dp = (b[o + 2] << 8) | b[o + 3], d0 = o + 8;
      r.src += ':' + sp; r.dst += ':' + dp; r.proto = 'UDP'; r.info = sp + ' → ' + dp + ' · ' + (fin - d0) + ' bytes';
      r.capas.push('UDP · ' + sp + ' → ' + dp);
      if ([53, 5353, 5355].includes(sp) || [53, 5353, 5355].includes(dp)) { r.proto = sp === 5353 || dp === 5353 ? 'mDNS' : sp === 5355 || dp === 5355 ? 'LLMNR' : 'DNS'; r.info = dns(b, d0, fin) || r.info; }
      else if (sp === 443 || dp === 443) { r.proto = 'QUIC'; r.info = ((b[d0] & 0x80) ? 'QUIC inicial o saludo' : 'QUIC datos') + ' · ' + (fin - d0) + ' bytes'; }
      else if (sp === 123 || dp === 123) { r.proto = 'NTP'; r.info = 'Hora de internet'; }
      else if (sp === 67 || sp === 68 || dp === 67 || dp === 68) { r.proto = 'DHCP'; }
      else if (sp === 1900 || dp === 1900) { r.proto = 'SSDP'; }
      else if (sp === 137 || dp === 137 || sp === 138 || dp === 138) { r.proto = 'NetBIOS'; }
      else if (fin - d0 >= 20 && b[d0 + 4] === 0x21 && b[d0 + 5] === 0x12 && b[d0 + 6] === 0xa4 && b[d0 + 7] === 0x42) { r.proto = 'STUN'; r.info = 'STUN (llamadas y juegos)'; }
      return r;
    }
    if (ip === 1 && o + 4 <= fin) { r.proto = 'ICMP'; r.info = { 0: 'Respuesta de ping', 8: 'Ping', 3: 'Destino inalcanzable', 11: 'Tiempo excedido' }[b[o]] || 'Tipo ' + b[o]; return r; }
    if (ip === 58 && o + 4 <= fin) { r.proto = 'ICMPv6'; r.info = { 128: 'Ping', 129: 'Respuesta de ping', 133: 'Solicitud de router', 134: 'Anuncio de router', 135: 'Solicitud de vecino', 136: 'Anuncio de vecino', 143: 'Informe multicast' }[b[o]] || 'Tipo ' + b[o]; return r; }
    if (ip === 2) { r.proto = 'IGMP'; return r; }
    r.proto = 'IP ' + ip;
    return r;
  }
  function leerPcapng(buf) {
    const v = new DataView(buf), u8 = new Uint8Array(buf), paquetes = [], ifs = [];
    let o = 0, le = true, t0 = null;
    while (o + 12 <= buf.byteLength) {
      if (v.getUint32(o, true) === 0x0a0d0d0a) { le = v.getUint32(o + 8, true) === 0x1a2b3c4d; }
      const tipo = v.getUint32(o, le), largo = v.getUint32(o + 4, le);
      if (largo < 12 || o + largo > buf.byteLength) break;
      if (tipo === 1) {
        let res = 1e-6, p = o + 16;
        while (p + 4 <= o + largo - 4) { const c = v.getUint16(p, le), l = v.getUint16(p + 2, le); if (c === 0) break; if (c === 9 && l >= 1) { const x = u8[p + 4]; res = (x & 0x80) ? Math.pow(2, -(x & 0x7f)) : Math.pow(10, -x); } p += 4 + Math.ceil(l / 4) * 4; }
        ifs.push({ enlace: v.getUint16(o + 8, le), res });
      } else if (tipo === 6 || tipo === 3) {
        const epb = tipo === 6, id = epb ? v.getUint32(o + 8, le) : 0, inf = ifs[id] || { enlace: 1, res: 1e-6 };
        const cap = epb ? v.getUint32(o + 20, le) : largo - 16, orig = epb ? v.getUint32(o + 24, le) : v.getUint32(o + 8, le);
        const ts = epb ? (v.getUint32(o + 12, le) * 4294967296 + v.getUint32(o + 16, le)) * inf.res : 0;
        if (t0 === null && epb) t0 = ts;
        paquetes.push({ ini: o + (epb ? 28 : 12), cap: Math.min(cap, largo), largo: orig, t: epb ? ts - t0 : 0, ts, enlace: inf.enlace });
      }
      o += largo;
    }
    return { u8, paquetes };
  }
  let visor = null, visorLimite = 1000;
  async function abrirCaptura(nombre) {
    $('cap-visor').hidden = false; $('cap-v-nombre').textContent = nombre; $('cap-v-cuenta').textContent = 'Leyendo…';
    llenar('cap-v-tabla'); $('cap-v-detalle').textContent = '';
    try {
      const r = await fetch('/api/captura/archivo?n=' + encodeURIComponent(nombre), { headers: { Authorization: 'Bearer ' + CLAVE }, cache: 'no-store' });
      if (!r.ok) { let m = 'HTTP ' + r.status; try { m = (await r.json()).error || m; } catch (e) { /* nada */ } throw new Error(m); }
      const cap = leerPcapng(await r.arrayBuffer());
      // Se decodifica una vez; las copias de pktmon (mismos bytes en menos de 50 ms) se marcan.
      const ultimos = [];
      cap.paquetes.forEach((p, i) => {
        p.n = i + 1;
        const b = cap.u8.subarray(p.ini, p.ini + p.cap);
        Object.assign(p, decodificar(b, p.enlace));
        let firma = p.cap + ':'; for (let k = 0; k < Math.min(64, b.length); k++) firma += b[k].toString(36);
        p.copia = ultimos.some((x) => x.f === firma && p.ts - x.ts < 0.05);
        ultimos.push({ f: firma, ts: p.ts }); if (ultimos.length > 12) ultimos.shift();
      });
      cap.paquetes.forEach((p) => { p.red = p.capas.some((c) => c.startsWith('TCP ')) ? 'tcp' : p.capas.some((c) => c.startsWith('UDP ')) ? 'udp' : 'otro'; });
      visor = cap; visorLimite = 1000; pintarVisor();
    } catch (e) { $('cap-v-cuenta').textContent = ''; aviso('No se pudo abrir la captura: ' + e.message); }
  }
  const VF = { proto: '', red: '' };
  function filtrarVisor() {
    const q = $('cap-v-filtro').value.trim().toLowerCase(), sinCopias = $('cap-v-dup').checked, min = Math.max(0, Number($('cap-v-min').value) || 0);
    return visor.paquetes.filter((p) => (!sinCopias || !p.copia) && (!VF.proto || p.proto === VF.proto) && (!VF.red || p.red === VF.red) && p.largo >= min &&
      (!q || [p.src, p.dst, p.proto, p.info].some((x) => String(x).toLowerCase().includes(q))));
  }
  function pintarVisor() {
    if (!visor) return;
    llenarSel('cap-v-proto', unicos(visor.paquetes.map((p) => p.proto)).map((p) => [p, p]), VF.proto, 'Todos los protocolos');
    $('cap-v-proto').classList.toggle('activo', !!VF.proto);
    const hayFiltro = !!(VF.proto || VF.red || Number($('cap-v-min').value) > 0 || $('cap-v-filtro').value.trim());
    $('cap-v-limpiar').hidden = !hayFiltro;
    const l = filtrarVisor();
    $('cap-v-cuenta').textContent = l.length + ' de ' + visor.paquetes.length + ' paquetes';
    const filas = l.slice(0, visorLimite).map((p) => h('tr', { class: 'clic', on: { click: () => detalleVisor(p) } },
      h('td', { class: 'num' }, p.n), h('td', { class: 'num', 'data-v': p.t }, p.t.toFixed(3)), h('td', { class: 'mono' }, p.src), h('td', { class: 'mono' }, p.dst),
      h('td', null, p.proto), h('td', { class: 'num' }, p.largo), h('td', null, p.info)));
    llenar('cap-v-tabla', ...(filas.length ? filas : [h('tr', null, h('td', { class: 'vacio', colSpan: 7 }, 'Ningún paquete coincide.'))]));
    $('cap-v-mas').replaceChildren(...(l.length > visorLimite ? [boton('Mostrar 1000 más (' + (l.length - visorLimite) + ' sin mostrar)', () => { visorLimite += 1000; pintarVisor(); })] : []));
  }
  function detalleVisor(p) {
    const b = visor.u8.subarray(p.ini, p.ini + Math.min(p.cap, 2048)), lineas = [];
    for (let i = 0; i < b.length; i += 16) {
      const f = b.subarray(i, i + 16);
      lineas.push(i.toString(16).padStart(4, '0') + '  ' + [...f].map((x) => x.toString(16).padStart(2, '0')).join(' ').padEnd(48) + '  ' + [...f].map((x) => (x >= 32 && x < 127 ? String.fromCharCode(x) : '.')).join(''));
    }
    $('cap-v-detalle').textContent = 'Paquete ' + p.n + ' · ' + p.largo + ' bytes (' + p.cap + ' guardados) · ' + p.t.toFixed(6) + ' s\n' + p.capas.join('\n') + (p.info ? '\n' + p.proto + ' · ' + p.info : '') + '\n\n' + lineas.join('\n') + (p.cap > 2048 ? '\n…' : '');
  }
  let visorTimer = null;
  $('cap-v-filtro').addEventListener('input', () => { clearTimeout(visorTimer); visorTimer = setTimeout(() => { visorLimite = 1000; pintarVisor(); }, 200); });
  $('cap-v-dup').addEventListener('change', () => { visorLimite = 1000; pintarVisor(); });
  $('cap-v-proto').addEventListener('change', (e) => { VF.proto = e.target.value; visorLimite = 1000; pintarVisor(); });
  segmentado('cap-v-red', (v) => { VF.red = v; visorLimite = 1000; pintarVisor(); });
  $('cap-v-min').addEventListener('input', () => { clearTimeout(visorTimer); visorTimer = setTimeout(() => { visorLimite = 1000; pintarVisor(); }, 250); });
  $('cap-v-limpiar').addEventListener('click', () => { VF.proto = ''; VF.red = ''; $('cap-v-min').value = ''; $('cap-v-filtro').value = '';
    ponerSeg('cap-v-red', ''); visorLimite = 1000; pintarVisor(); });
  $('cap-v-cerrar').addEventListener('click', () => { visor = null; $('cap-visor').hidden = true; llenar('cap-v-tabla'); });
  // Gráfica de tráfico por aplicación: el usuario elige qué series ver (se recuerda) y si mira total, descarga o subida.
  const TODO = 'Todo el tráfico';
  let selGraf = null, medidaGraf = 't';
  try { const g = JSON.parse(localStorage.getItem('tl-grafica') || 'null'); if (g && Array.isArray(g.apps)) selGraf = new Set(g.apps); if (g && ['t', 'd', 'u'].includes(g.medida)) medidaGraf = g.medida; } catch (e) { /* sin preferencia */ }
  ponerSeg('an-medida', medidaGraf);
  function guardarGraf() { try { localStorage.setItem('tl-grafica', JSON.stringify({ apps: selGraf ? [...selGraf] : null, medida: medidaGraf })); } catch (e) { /* nada */ } }
  segmentado('an-medida', (v) => { medidaGraf = v; guardarGraf(); if (anDatos) graficaApps(anDatos); });
  const PALETA = ['--acento', '--estructura', '--pirita', '--mal', '--acento2', '--tx2'];
  const EXTRA = ['#c792ea', '#5ec8f0', '#f0a35e', '#e6d36f', '#9be07a', '#f07aa8', '#7a9bf0', '#b0b0b0'];
  const colorDe = new Map();
  function color(app, css) {
    if (!colorDe.has(app)) { const k = colorDe.size; colorDe.set(app, k < PALETA.length ? css.getPropertyValue(PALETA[k]).trim() : EXTRA[(k - PALETA.length) % EXTRA.length]); }
    return colorDe.get(app);
  }
  function seriesGraf(d) {
    const apps = d.apps || [];
    const serie = (a) => (medidaGraf === 'd' ? a.sd : medidaGraf === 'u' ? a.su : a.sd.map((v, i) => v + a.su[i]));
    const total = (a) => (medidaGraf === 'd' ? a.d : medidaGraf === 'u' ? a.u : a.d + a.u);
    const n = apps.length ? apps[0].sd.length : 0;
    const suma = Array.from({ length: n }, (_, i) => apps.reduce((t, a) => t + (medidaGraf !== 'u' ? a.sd[i] : 0) + (medidaGraf !== 'd' ? a.su[i] : 0), 0));
    return [{ app: TODO, serie: suma, total: apps.reduce((t, a) => t + total(a), 0) }, ...apps.map((a) => ({ app: a.app, serie: serie(a), total: total(a) }))];
  }
  function elegidas(series) {
    if (selGraf) return series.filter((s) => selGraf.has(s.app));
    const minB = minBytes();
    return series.filter((s) => s.app !== TODO && s.total >= minB).slice(0, 6);
  }
  function graficaApps(d) {
    const cv = $('an-canvas'); if (!cv || cv.offsetParent === null) return;
    const css = getComputedStyle(document.documentElement);
    const hist = d.modo === 'hora' || d.modo === 'dia', etqs = d.t || [];
    $('an-graf-titulo').textContent = !hist ? 'Tráfico por aplicación · últimos 5 minutos'
      : d.modo === 'hora' ? 'Tráfico por hora · ' + (d.fecha === diaHoy() ? 'hoy' : fechaDia(d.fecha)) : 'Tráfico por día · ' + textoPeriodo(anPeriodo.valor()).replace(/^en /, '');
    const nota = !hist ? '' : d.cargando ? leyendo(d.cargando)
      : d.sinDetalle ? 'Este día se guardó antes de que TetherLibre registrara el tráfico por hora. Su total está en Aplicaciones y Servidores.'
      : d.parcial ? 'Las horas anteriores a la instalación de esta versión no tienen detalle; el total del día está en Aplicaciones.' : '';
    $('an-graf-nota').textContent = nota; $('an-graf-nota').hidden = !nota;
    const todas = seriesGraf(d);
    opcionesFiltro(todas.filter((s) => s.app !== TODO).map((s) => s.app), []);
    // Con una aplicación en el filtro solo se ve esa; el texto y el mínimo acortan la lista para elegir.
    const vis = AF.app ? todas.filter((s) => s.app === AF.app) : elegidas(todas);
    const minB = minBytes(), enLista = todas.filter((s) => s.app === TODO || (s.total >= minB && conTexto([s.app])));
    $('an-cuenta').textContent = AF.app ? 'solo ' + AF.app : enLista.length < todas.length ? (enLista.length - 1) + ' de ' + (todas.length - 1) + ' aplicaciones en la lista' : '';
    const { g, w, alto } = lienzo(cv);
    const n = hist ? Math.max(2, etqs.length) : 300;
    const { x0, y } = ejes(g, css, w, alto, Math.max(0, ...vis.flatMap((s) => s.serie)), !hist, hist ? [] : [[0, '−5 min'], [0.2, '−4 min'], [0.4, '−3 min'], [0.6, '−2 min'], [0.8, '−1 min'], [1, 'ahora']]);
    const margen = hist ? 8 : 0;
    const xh = (i) => x0 + margen + (i * (w - x0 - 2 * margen)) / (n - 1);
    vis.forEach((s) => {
      const v = s.serie; if (!v.length) return;
      const x = hist ? xh : (i) => w - ((v.length - 1 - i) * (w - x0)) / (n - 1);
      g.beginPath(); v.forEach((q, i) => (i ? g.lineTo(x(i), y(q)) : g.moveTo(x(i), y(q))));
      g.strokeStyle = color(s.app, css); g.lineWidth = s.app === TODO ? 2 : 1.5; g.stroke();
      if (hist) { g.fillStyle = g.strokeStyle; v.forEach((q, i) => { g.beginPath(); g.arc(x(i), y(q), 2.2, 0, Math.PI * 2); g.fill(); }); }
    });
    g.fillStyle = css.getPropertyValue('--tx3').trim(); g.font = '10.5px ' + css.getPropertyValue('--mono');
    if (hist && etqs.length) {
      const nombre = (t) => (d.modo === 'hora' ? t : t === diaHoy() ? 'hoy' : fechaDia(t));
      const marcas = etqs.length <= 8 ? etqs.map((_, i) => i) : [0, Math.round((etqs.length - 1) / 4), Math.round((etqs.length - 1) / 2), Math.round((3 * (etqs.length - 1)) / 4), etqs.length - 1];
      marcas.forEach((i) => {
        g.textAlign = i === 0 ? 'left' : i === etqs.length - 1 ? 'right' : 'center';
        g.fillText(nombre(etqs[i]), etqs.length === 1 ? x0 + margen : xh(i), alto - 3);
      });
      g.textAlign = 'left';
    }
    // Leyenda: clic en un nombre lo quita de la gráfica.
    $('an-leyenda').replaceChildren(...(vis.length ? vis.map((s) => {
      const c = h('i'); c.style.background = color(s.app, css);
      return h('button', { class: 'item', title: 'Quitar de la gráfica', on: { click: () => alternar(s.app, todas) } }, c, s.app, h('b', { class: 'num' }, bytes(s.total)));
    }) : [h('span', { class: 'tenue' }, hist && !todas.some((s) => s.total > 0) ? (d.cargando ? leyendo(d.cargando) : 'No hay tráfico registrado en este periodo.') : 'Elige abajo qué quieres ver en la gráfica.')]));
    // Lista para elegir (se actualiza sin cerrar el desplegable).
    const sel = new Set(vis.map((s) => s.app));
    $('an-sel-titulo').textContent = AF.app ? 'Quita la aplicación del filtro para elegir qué se ve en la gráfica' : 'Elegir qué se ve en la gráfica (' + vis.length + ' de ' + todas.length + ')';
    const lista = $('an-sel-lista'), act = document.activeElement;
    const enfocada = act && lista.contains(act) ? act.dataset.app : null;
    let volver = null;
    lista.replaceChildren(...enLista.map((s) => {
      const c = h('i'); c.style.background = sel.has(s.app) ? color(s.app, css) : 'transparent';
      const caja = h('input', { type: 'checkbox', checked: sel.has(s.app), on: { change: () => alternar(s.app, todas) } });
      caja.dataset.app = s.app;
      if (s.app === enfocada) volver = caja;
      return h('label', { class: 'opcion' + (s.app === TODO ? ' fuerte' : '') }, caja, c, h('span', null, s.app), h('b', { class: 'num' }, bytes(s.total)));
    }));
    if (volver) volver.focus({ preventScroll: true });
    cv.setAttribute('aria-label', 'Gráfica de tráfico: ' + (vis.length ? vis.map((s) => s.app + ' ' + bytes(s.total)).join(', ') : 'nada elegido'));
  }
  function alternar(app, todas) {
    if (!selGraf) selGraf = new Set(elegidas(todas).map((s) => s.app));
    if (selGraf.has(app)) selGraf.delete(app); else selGraf.add(app);
    guardarGraf(); if (anDatos) graficaApps(anDatos);
  }
  $('an-sel-top').addEventListener('click', () => { selGraf = null; guardarGraf(); if (anDatos) graficaApps(anDatos); });
  $('an-sel-todas').addEventListener('click', () => { if (anDatos) { const minB = minBytes(); selGraf = new Set(seriesGraf(anDatos).filter((s) => s.app === TODO || (s.total >= minB && conTexto([s.app]))).map((s) => s.app)); guardarGraf(); graficaApps(anDatos); } });
  $('an-sel-ninguna').addEventListener('click', () => { selGraf = new Set(); guardarGraf(); if (anDatos) graficaApps(anDatos); });


  // ---------- Juegos ----------
  let juegos = null, ultimoVivo = 0;
  const dv = (v) => (v == null ? null : String(v));
  const SVGNS = 'http://www.w3.org/2000/svg';
  function svg(tag, attrs) { const e = document.createElementNS(SVGNS, tag); for (const [k, v] of Object.entries(attrs)) e.setAttribute(k, String(v)); return e; }
  // Últimos 60 s (una muestra cada 2 s): línea con el ping y puntos rojos donde no hubo respuesta.
  function grafica(serie) {
    if (!serie || !serie.length) return null;
    const w = 90, alto = 24, n = 30, ok = serie.filter((v) => v >= 0), max = Math.max(1, ...ok) * 1.15;
    const x = (i) => w - 2 - (serie.length - 1 - i) * ((w - 4) / (n - 1));
    const y = (v) => alto - 3 - (v / max) * (alto - 7);
    const g = svg('svg', { class: 'chispa', viewBox: `0 0 ${w} ${alto}`, width: w, height: alto, 'aria-hidden': 'true' });
    let d = '';
    serie.forEach((v, i) => { if (v >= 0) d += (i > 0 && serie[i - 1] >= 0 && d ? 'L' : 'M') + x(i).toFixed(1) + ' ' + y(v).toFixed(1); });
    if (d) g.append(svg('path', { d, class: 'chispa-l' }));
    serie.forEach((v, i) => { if (v < 0) g.append(svg('circle', { cx: x(i).toFixed(1), cy: alto - 4, r: 2.2, class: 'chispa-p' })); });
    return g;
  }
  const clsPing = (m) => (m < 60 ? 'ok-t' : m < 120 ? 'medio-t' : 'mal-t');
  // La medición anterior (guardada entre sesiones); al pasar el mouse, su detalle y las medianas de las últimas mediciones.
  function celdaAnterior(o) {
    const a = o.anterior; if (!a) return h('td', { class: 'num tenue' }, '');
    const ms = (v) => (v != null && v >= 0 ? nf1.format(v) : '—');
    const det = [fechaCorta(a.t), a.m != null ? 'mediana ' + ms(a.m) + ' ms, mínimo ' + ms(a.mn) + ', jitter ' + ms(a.j) : 'sin respuesta',
      'pérdida ' + (a.p != null ? a.p + ' %' : '—'), 'desde ' + (a.d === 'celular' ? 'el celular' : 'el PC'), a.s].filter(Boolean).join(' · ');
    const hist = aLista(o.historial);
    return h('td', { class: 'num ' + (a.m != null ? clsPing(a.m) : 'tenue'), 'data-v': dv(a.m), title: det + (hist.length > 1 ? '\nÚltimas ' + hist.length + ' mediciones (ms): ' + hist.map(ms).join(', ') : '') },
      (a.m != null ? ms(a.m) + ' ms' : '—') + ' · ' + tdfTexto(a.t));
  }
  // Mediana, mínimo, jitter, pérdida, picos, últimos 60 s, hora y lo guardado de antes.
  function celdasPing(o) {
    const r = o.resultado, ant = [celdaAnterior(o)];
    const td = (txt, cls, v) => h('td', { class: 'num' + (cls ? ' ' + cls : ''), 'data-v': dv(v) }, txt == null ? '' : txt);
    const serie = h('td', null, r ? grafica(r.serie) : null);
    if (!r) return [td('—', 'tenue'), td(), td(), td(), td(), serie, td(), ...ant];
    if (r.mediana == null) {
      if (r.estado === 'midiendo' || r.estado === 'en vivo') return [td('midiendo…', 'medio-t'), td(), td(), td(), td(), serie, td(r.t), ...ant];
      return [td('sin respuesta', 'tenue'), td(), td(), td(r.perdida != null ? r.perdida + ' %' : '', null, r.perdida), td(), serie, td(r.t), ...ant];
    }
    return [td(nf1.format(r.mediana) + ' ms', clsPing(r.mediana), r.mediana), td(nf1.format(r.min), null, r.min),
      td(nf1.format(r.jitter), r.jitter > 10 ? 'medio-t' : null, r.jitter), td(r.perdida + ' %', r.perdida ? 'medio-t' : null, r.perdida),
      td(String(r.picos), r.picos ? 'medio-t' : null, r.picos), serie, td(r.t), ...ant];
  }
  function medidoEn(o) {
    const r = o.resultado;
    if (!r || !r.medido) return h('td', { class: 'tenue' }, r && (r.estado === 'midiendo' || r.estado === 'en vivo') ? 'buscando…' : '—');
    const web = r.metodo === 'HTTPS';
    const nombre = web ? 'AWS ' + r.medido.replace(/^dynamodb\./, '').replace(/\.amazonaws\.com$/, '') : r.medido;
    return h('td', { class: 'medido' }, h('span', { class: 'mono' }, nombre),
      h('div', { class: 'etiquetas' }, h('span', { class: 'etq' }, (web ? 'HTTPS' : 'ICMP') + ' · ' + (r.desde === 'celular' ? 'celular' : 'PC')),
        web && o.precision === 'estimado' ? h('span', { class: 'etq pir', title: 'AWS no tiene centro de datos en esa ciudad: se mide el más cercano' }, 'estimado') : null));
  }
  function acciones(o) {
    const r = o.resultado, vivo = !!(r && r.vivo && r.estado === 'en vivo');
    return h('td', { class: 'num acciones' },
      h('button', { class: 'btn mini', disabled: vivo, on: { click: () => medir([o.id]) } }, 'Medir'), ' ',
      h('button', { class: 'btn mini' + (vivo ? ' activo' : ''), 'aria-pressed': vivo ? 'true' : 'false', title: 'Una muestra cada 2 s durante 10 minutos',
        on: { click: () => enVivo(o.id, !vivo) } }, vivo ? 'Detener' : 'En vivo'));
  }
  async function medir(ids) { try { await api('juegos/medir', { ids }); refrescarVista(true); } catch (e) { aviso('No se pudo medir: ' + e.message); } }
  async function enVivo(id, activo) { try { await api('juegos/vivo', { id, activo }); refrescarVista(true); } catch (e) { aviso(e.message); } }
  function pintarControl(o) {
    const el = $('j-control');
    if (!o) { el.replaceChildren(); return; }
    const r = o.resultado;
    let txt = 'sin medir', cls = 'tenue';
    if (r && r.mediana == null && (r.estado === 'midiendo' || r.estado === 'en vivo')) { txt = 'midiendo…'; cls = 'medio-t'; }
    else if (r && r.mediana == null) { txt = 'sin respuesta: el ping no funciona desde ' + (r.desde === 'celular' ? 'el celular' : 'el PC'); cls = 'mal-t'; }
    else if (r) { txt = nf1.format(r.mediana) + ' ms a ' + r.medido; cls = 'ok-t'; }
    el.replaceChildren('Control de internet: ', h('span', { class: cls }, txt), ' ', h('button', { class: 'btn mini', on: { click: () => medir(['control']) } }, 'Medir'));
  }
  function pintarJuegos() {
    const j = juegos; if (!j) return;
    $('j-desde').textContent = 'El ping se mide desde ' + j.medidoDesde + '.';
    const refs = j.referencias || [];
    pintarControl(refs.find((o) => o.id === 'control'));
    const filaRef = (o) => h('tr', null, h('td', null, o.region), h('td', null, o.ciudad), medidoEn(o), ...celdasPing(o), acciones(o));
    llenar('j-lol', ...refs.filter((o) => o.juego === 'League of Legends').map(filaRef));
    llenar('j-val', ...refs.filter((o) => o.juego === 'Valorant').map(filaRef));
    llenar('j-fn', ...refs.filter((o) => o.juego === 'Fortnite').map(filaRef));
    const vivo = (j.enVivo || []).map((o) => h('tr', null, h('td', null, o.juego), h('td', { class: 'mono' }, o.host + ':' + o.puerto), ...celdasPing(o), acciones(o)));
    llenar('j-vivo', ...(vivo.length ? vivo : [h('tr', null, h('td', { class: 'vacio', colSpan: 11 }, 'Abre una partida de League of Legends, Valorant, Counter-Strike 2, Dota 2, Fortnite, Rocket League, Apex Legends u Overwatch 2 y su servidor aparecerá aquí. Algunos servidores de juego no responden ping.'))]));
    $('j-prio').replaceChildren(...datosPrio(est && est.prioridad));
    $('j-redes').replaceChildren(...datosRedes(est && est.dosRedes));
    const pr = (j.propios || []).map((o) => h('tr', null, h('td', { class: 'mono' }, o.host), ...celdasPing(o), acciones(o)));
    llenar('j-propios', ...(pr.length ? pr : [h('tr', null, h('td', { class: 'vacio', colSpan: 10 }, 'Escribe una IP o el nombre de un servidor y pulsa Medir.'))]));
    // Mientras hay una partida abierta, su ping se vuelve a medir cada 15 s (salvo las que ya están en vivo).
    const re = (j.enVivo || []).filter((o) => !(o.resultado && o.resultado.estado === 'en vivo'));
    if (re.length && Date.now() - ultimoVivo > 15000) { ultimoVivo = Date.now(); medir(re.map((o) => o.id)); }
  }
  $('j-todo').addEventListener('click', () => { if (juegos) medir([...(juegos.referencias || []), ...(juegos.enVivo || []), ...(juegos.propios || [])].map((o) => o.id)); });
  async function medirHost() {
    const v = $('j-host').value.trim(); if (!v) return;
    try { await api('juegos/medir', { host: v }); $('j-host').value = ''; refrescarVista(true); } catch (e) { aviso(e.message); }
  }
  $('j-medir-host').addEventListener('click', medirHost);
  $('j-host').addEventListener('keydown', (e) => { if (e.key === 'Enter') medirHost(); });

  // ---------- Exposición ----------
  const NIVEL = { normal: ['normal', 'ok'], revisar: ['revisar', 'pir'], riesgo: ['riesgo', 'mal'], bloqueado: ['bloqueado', 'ok'], seguro: ['seguro', 'ok'] };
  const etqNivel = (n) => { const x = NIVEL[n] || [n, '']; return h('span', { class: 'etq ' + x[1] }, x[0]); };
  let revDatos = null;
  // Sin el módulo seguridad /api/seguridad no existe: la revisión queda «no disponible» y el resto de la vista sigue.
  const SIN_REV = 'No disponible: la revisión de seguridad no se cargó; vuelve a instalar la actualización.';
  const apiRev = () => api('seguridad').catch((e) => { if (e.message === 'no existe') return { estado: 'sin módulo' }; throw e; });
  $('x-rev-todos').addEventListener('change', () => pintarRev(revDatos));
  // Marcar un hallazgo como seguro: deja de contar en la revisión y su destino ya no avisa. «Deshacer» lo devuelve.
  async function marcarSeguro(clave, si) {
    try {
      await api('seguridad', { seguro: clave, si });
      aviso(si ? 'Marcado como seguro: deja de contar en la revisión y no vuelve a avisar.' : 'Se quitó la marca de seguro.');
      const d = await apiRev(); pintarRev(d); pintarRevPanel(d);
    } catch (e) { aviso(e.message === 'no existe' ? SIN_REV : e.message); }
  }
  const btnSeguro = (clave, nivel) => nivel === 'seguro' ? h('button', { class: 'btn mini', title: 'Quitar la marca de seguro', on: { click: () => marcarSeguro(clave, false) } }, 'Deshacer')
    : nivel === 'riesgo' || nivel === 'revisar' ? h('button', { class: 'btn mini', title: 'Marcar como seguro: deja de contar en la revisión y no vuelve a avisar', on: { click: () => marcarSeguro(clave, true) } }, 'Es seguro') : null;
  async function revisarAhora() {
    try { await api('seguridad', {}); $('x-rev-resumen').textContent = $('p-rev-resumen').textContent = 'Revisando… (baja las listas de malware y revisa la firma de cada programa; tarda un minuto)'; $('p-rev-revisar').disabled = true; }
    catch (e) { aviso(e.message === 'no existe' ? SIN_REV : e.message); }
  }
  $('x-revisar').addEventListener('click', revisarAhora);
  $('p-rev-revisar').addEventListener('click', revisarAhora);
  $('p-rev-ver').addEventListener('click', () => navegar('exposicion?revision=1'));
  // Resumen de la revisión en el Panel: el mismo resultado que muestra Exposición.
  function pintarRevPanel(d) {
    const r = d && d.resultado;
    $('p-rev-revisar').disabled = !!d && (d.estado === 'revisando' || d.estado === 'sin módulo');
    if (!r) { $('p-rev-resumen').textContent = d && d.estado === 'sin módulo' ? SIN_REV : d && d.estado === 'revisando' ? 'Revisando… tarda un minuto.' : 'Sin revisar todavía.'; $('p-rev-resumen').className = d && d.estado === 'sin módulo' ? 'mal-t' : 'tenue'; $('p-rev-datos').replaceChildren(); return; }
    $('p-rev-resumen').textContent = (d.estado === 'revisando' ? 'Revisando de nuevo… · ' : '') + r.resumen;
    $('p-rev-resumen').className = /riesgo/.test(r.resumen) ? 'mal-t' : /revisar/.test(r.resumen) ? 'medio-t' : 'ok-t';
    const L = aLista(r.listas), ok = L.filter((l) => l.entradas), todo = [...aLista(r.destinos), ...aLista(r.programas), ...aLista(r.senales)];
    const n = (niv) => todo.filter((x) => x.nivel === niv).length;
    const fila = (a, b, cls) => h('div', { class: 'dato' }, h('span', null, a), h('span', { class: cls || null }, b));
    $('p-rev-datos').replaceChildren(
      fila('Listas de malware y phishing', ok.length + ' de ' + L.length + ' al día · ' + nf1.format(ok.reduce((t, l) => t + l.entradas, 0)) + ' entradas', ok.length < L.length ? 'medio-t' : 'num'),
      fila('Hallazgos', n('riesgo') + ' de riesgo · ' + n('revisar') + ' para revisar', n('riesgo') ? 'mal-t' : n('revisar') ? 'medio-t' : 'ok-t'),
      fila('Revisado', fechaCorta(r.t) + ' · ' + r.periodo));
  }
  // Lo marcado como seguro, también lo que se marcó desde un aviso y no está en la revisión: cada uno con «Deshacer».
  const nombreSeguro = (k) => { const [t, a, b] = k.split('|'); return t === 'destino' ? 'Destino ' + a : t === 'programa' ? 'Programa ' + a : 'Señal de ' + a + ' hacia ' + k.slice(t.length + a.length + 2); };
  function pintarRev(d) {
    revDatos = d; if (!d) return;
    const r = d.resultado, sg = aLista(d.seguros);
    $('x-seg-caja').hidden = !sg.length;
    $('x-rev-seguros').replaceChildren(...sg.map((k) => h('div', { class: 'dato' }, h('span', { class: 'mono' }, nombreSeguro(k)), h('span', null, btnSeguro(k, 'seguro')))));
    $('x-revisar').disabled = d.estado === 'revisando' || d.estado === 'sin módulo';
    if (!r) { $('x-rev-resumen').textContent = d.estado === 'sin módulo' ? SIN_REV : d.estado === 'revisando' ? 'Revisando… tarda un minuto.' : 'Sin revisar todavía.'; $('x-rev-resumen').className = d.estado === 'sin módulo' ? 'mal-t' : 'tenue';
      $('x-rev-listas').replaceChildren(); llenar('x-rev-destinos'); llenar('x-rev-programas'); return; }
    $('x-rev-resumen').textContent = (d.estado === 'revisando' ? 'Revisando de nuevo… · ' : '') + 'Revisado el ' + fechaCorta(r.t) + ' (' + r.periodo + '). ' + r.resumen;
    $('x-rev-resumen').className = /riesgo/.test(r.resumen) ? 'mal-t' : /revisar/.test(r.resumen) ? 'medio-t' : 'ok-t';
    $('x-rev-listas').replaceChildren(...(r.listas || []).map((l) => h('div', { class: 'dato' }, h('span', null, l.nombre),
      h('span', { class: l.entradas ? 'num' : 'mal-t' }, l.entradas ? l.entradas + ' entradas · ' + l.actualizada : 'no disponible' + (l.error ? ': ' + l.error : '')))));
    const de = [...(r.destinos || []).map((x) => h('tr', null, h('td', { class: 'mono' }, x.destino), h('td', null, ''), h('td', null, 'Aparece en ' + x.lista), h('td', null, etqNivel(x.nivel)),
        h('td', { class: 'num nowrap' }, btnSeguro('destino|' + String(x.destino).toLowerCase(), x.nivel), ' ', btnAcciones(() => itemsDestino(esIp(x.destino) ? '' : x.destino, esIp(x.destino) ? x.destino : '', ''))))),
      ...(r.senales || []).map((x) => { const m = /^(.*) \((.+):(\d+)\)$/.exec(x.destino) || []; return h('tr', null, h('td', { class: 'mono' }, x.destino), h('td', null, x.app), h('td', null, x.motivo), h('td', null, etqNivel(x.nivel)),
        h('td', { class: 'num nowrap' }, btnSeguro('senal|' + String(x.app).toLowerCase() + '|' + String(x.destino).toLowerCase(), x.nivel), ' ', btnAcciones(() => itemsDestino(m[1] || '', m[2] || '', x.app)))); })];
    llenar('x-rev-destinos', ...(de.length ? de : [h('tr', null, h('td', { class: 'vacio', colSpan: 5 }, 'Ningún destino aparece en las listas de malware ni hay señales de minería o Tor.'))]));
    const todos = $('x-rev-todos').checked, pr = (r.programas || []).filter((p) => todos || p.nivel !== 'normal');
    llenar('x-rev-programas', ...(pr.length ? pr.map((p) => h('tr', null, h('td', null, p.app), h('td', { class: 'mono' }, p.ruta), h('td', null, p.firma === 'Valid' ? 'válida' : p.firma === 'NotSigned' ? 'sin firma' : p.firma),
      h('td', null, p.editor), h('td', { class: 'num', 'data-v': p.mb }, nf1.format(p.mb) + ' MB'), h('td', { 'data-v': { riesgo: 0, revisar: 1, normal: 2, bloqueado: 3, seguro: 4 }[p.nivel] }, etqNivel(p.nivel), (p.motivos || []).length ? h('span', { class: 'ruta' }, p.motivos.join(' · ')) : null),
      h('td', { class: 'num nowrap' }, btnSeguro('programa|' + String(p.ruta).toLowerCase(), p.nivel), ' ', btnAcciones(() => itemsPrograma(p.app, p.ruta)))))
      : [h('tr', null, h('td', { class: 'vacio', colSpan: 7 }, (r.programas || []).length ? 'Todos los programas están firmados y en carpetas normales. Marca «Mostrar todos» para verlos.' : 'Sin programas registrados.'))]));
  }

  // ---------- Registro ----------
  const filtroReg = segmentado('reg-filtro', () => cargarReg(true));
  let eventos = [], regTotal = 0, regPrimero = '', regMas = false;
  const ETQ = { seguridad: 'pir', error: 'mal', aviso: 'est', info: '' };
  let regTimer = null;
  $('reg-buscar').addEventListener('input', () => { clearTimeout(regTimer); regTimer = setTimeout(() => cargarReg(true), 300); });
  function rutaReg(desde) { return 'registro?tipo=' + encodeURIComponent(filtroReg() || '') + '&q=' + encodeURIComponent($('reg-buscar').value.trim()) + '&desde=' + desde; }
  async function cargarReg(reiniciar) {
    // Se refresca solo la primera página; si se cargaron más, se dejan quietas hasta cambiar el filtro.
    if (!reiniciar && regMas) return;
    try {
      const r = await api(rutaReg(0));
      eventos = r.lista || []; regTotal = r.total || 0; regPrimero = r.primero || ''; if (reiniciar) regMas = false;
      pintarReg();
    } catch (e) { if (reiniciar) aviso('No se pudo leer el registro: ' + e.message); }
  }
  async function masReg() {
    try { const r = await api(rutaReg(eventos.length)); eventos = eventos.concat(r.lista || []); regTotal = r.total || regTotal; regMas = true; pintarReg(); }
    catch (e) { aviso('No se pudo leer el registro: ' + e.message); }
  }
  const fechaReg = (t) => t ? String(t).slice(8, 10) + '/' + String(t).slice(5, 7) + ' ' + String(t).slice(11, 19) : '';
  function pintarReg() {
    $('reg-cuenta').textContent = regTotal + ' eventos' + (regPrimero ? ' desde el ' + fechaCorta(regPrimero) : '');
    $('reg-lista').replaceChildren(...(eventos.length ? eventos.map((e) => h('div', { class: 'ev' },
      h('time', null, fechaReg(e.t)), h('span', null, h('span', { class: 'etq ' + (ETQ[e.tipo] || '') }, e.tipo)), h('span', null, e.msg)))
      : [h('div', { class: 'ev' }, h('span'), h('span'), h('span', { class: 'tenue' }, 'Sin eventos.'))]));
    $('reg-mas').replaceChildren(...(eventos.length < regTotal ? [boton('Cargar 500 más (' + (regTotal - eventos.length) + ' anteriores)', masReg)] : []));
  }

  // ---------- Ajustes ----------
  function pintarAjustes() {
    if (!est) return;
    const sw = $('aj-discreto'); sw.setAttribute('aria-checked', est.ajustes.discreto ? 'true' : 'false');
    $('aj-quic').setAttribute('aria-checked', est.ajustes.quicTcp !== false ? 'true' : 'false');
    pintarLimites();
    $('aj-dos').setAttribute('aria-checked', est.ajustes.dosRedes !== false ? 'true' : 'false');
    if (document.activeElement !== $('aj-tope')) $('aj-tope').value = est.ajustes.topeDescargas > 0 ? est.ajustes.topeDescargas : '';
    document.querySelectorAll('#aj-modo input').forEach((x) => { x.checked = x.value === (est.ajustes.modoRedes || 'rapida'); });
    $('aj-prio').setAttribute('aria-checked', est.ajustes.prioridad !== false ? 'true' : 'false');
    $('aj-juego-cel').setAttribute('aria-checked', est.ajustes.juegoCelular ? 'true' : 'false');
    $('aj-prio-ahorro').setAttribute('aria-checked', est.ajustes.prioAhorro !== false ? 'true' : 'false');
    const pMod = 'prioridad' in est;
    // Dos redes y Prioridad siguen a mano: el túnel del núcleo los usa aunque falte el módulo.
    ['aj-tope', 'aj-tope-guardar', 'aj-prio-ahorro', 'aj-prio-d', 'aj-prio-u', 'aj-prio-guardar', 'aj-juego-cel'].forEach((id) => { $(id).disabled = !pMod; });
    document.querySelectorAll('#aj-modo input').forEach((x) => { x.disabled = !pMod; });
    const pm = est.ajustes.prioManual || {}, cap = est.ajustes.capacidad || {}, jm = aLista(est.ajustes.juegos), pa = est.prioridad && est.prioridad.ahorro;
    if (document.activeElement !== $('aj-prio-d')) $('aj-prio-d').value = pm.d > 0 ? pm.d : '';
    if (document.activeElement !== $('aj-prio-u')) $('aj-prio-u').value = pm.u > 0 ? pm.u : '';
    $('aj-prio-nota').className = pMod ? 'tenue' : 'mal-t';
    $('aj-prio-nota').textContent = (pMod ? '' : sinPrio() + SIN_AJ_PRIO + ' ') + (cap.d > 0 ? 'Velocidad máxima vista con el celular: ' + bits(cap.d) + ' de bajada y ' + bits(cap.u) + ' de subida.' : 'Todavía no se ha medido la velocidad del celular.')
      + (jm.length ? ' Juegos marcados: ' + jm.join(', ') + ' (se quitan con Acciones).' : '');
    $('aj-prio-ahorro-nota').textContent = pa ? 'Última vez: ' + pa + '.' : '';
    $('aj-anclaje').setAttribute('aria-checked', est.ajustes.apagarAnclaje !== false ? 'true' : 'false');
    $('aj-torrent').setAttribute('aria-checked', est.ajustes.torrentCel !== false ? 'true' : 'false');
    // Sin el módulo torrents el estado no trae «torrent»: las opciones quedan apagadas y se dice por qué.
    const tc = torrent(), tt = est.torrent || {}, tMod = 'torrent' in est;
    ['aj-t-lan', 'aj-t-ent', 'aj-t-lim', 'aj-t-guardar'].forEach((id) => { $(id).disabled = !tMod; });
    $('aj-t-lan').setAttribute('aria-checked', tc.lan ? 'true' : 'false'); $('aj-t-ent').setAttribute('aria-checked', tc.entrantes ? 'true' : 'false');
    if (document.activeElement !== $('aj-t-lim')) $('aj-t-lim').value = tc.limite > 0 ? tc.limite : '';
    const progs = aLista(tt.programas);
    $('aj-t-estado').textContent = !tMod ? 'No disponible: la sección de torrents no se cargó; vuelve a instalar la actualización. Lo que ya estaba puesto en el cortafuegos (también «sin red hasta mañana») sigue activo hasta entonces.'
      : tt.error ? 'El cortafuegos de Windows no aceptó la regla: ' + tt.error
      : (progs.length ? 'Programas de torrent: ' + progs.join(', ') + ' · hoy ' + bytes((tt.mb || 0) * 1048576) : 'Todavía no se ha visto un programa de torrent.') +
        (tt.reglas ? ' · ' + tt.reglas + (tt.reglas === 1 ? ' regla activa' : ' reglas activas') : '') + (tt.tope ? ' · límite alcanzado: sin red hasta mañana' : '');
    $('aj-t-estado').className = !tMod || tt.error || tt.tope ? 'mal-t' : 'tenue';
    $('aj-monitoreo').setAttribute('aria-checked', est.ajustes.monitoreo ? 'true' : 'false');
    const nv = est.novedad;
    $('aj-version').setAttribute('aria-checked', est.ajustes.buscarVersion !== false ? 'true' : 'false');
    $('aj-version-buscar').disabled = !nv || nv.estado === 'buscando' || nv.estado === 'bajando';
    $('aj-version-nota').className = !nv || nv.error ? 'mal-t' : 'tenue';
    $('aj-version-nota').textContent = !nv ? 'No disponible: la sección de versiones no se cargó; vuelve a instalar la actualización.'
      : nv.error ? nv.error : nv.estado === 'buscando' ? 'Consultando GitHub…' : nv.estado === 'bajando' ? 'Bajando la versión ' + nv.nueva + '…'
      : 'Tienes la ' + nv.actual + '. ' + (nv.nueva ? 'Hay una más nueva: ' + nv.nueva + '.' : nv.estado === 'sin versiones' ? 'Todavía no hay versiones publicadas.' : nv.t ? 'Es la más reciente (consultado ' + fechaReg(nv.t) + ').' : 'Todavía no se ha consultado.');
    const ini = est.inicio || {};
    $('aj-inicio').setAttribute('aria-checked', ini.activo && ini.esta ? 'true' : 'false');
    $('aj-inicio-nota').textContent = ini.activo && !ini.esta ? 'Está activo pero abre otra copia de TetherLibre (' + ini.ruta + '). Enciéndelo de nuevo para usar esta.'
      : ini.activo && ini.modo === 'registro' ? 'Activo. Windows pedirá permiso de administrador al entrar, porque la carpeta del programa no está blindada.'
      : ini.activo ? 'Activo: TetherLibre se abre junto al reloj al entrar a Windows, sin pedir permiso.' : 'Abre TetherLibre junto al reloj al entrar a Windows.';
    document.querySelectorAll('#aj-dns input').forEach((r) => { r.checked = r.value === est.ajustes.dns; });
  }
  $('aj-discreto').addEventListener('click', async () => {
    try { await api('ajustes', { discreto: !est.ajustes.discreto }); refrescarEstado(); } catch (e) { aviso('No se pudo guardar: ' + e.message); }
  });
  $('aj-anclaje').addEventListener('click', async () => {
    try { await api('ajustes', { apagarAnclaje: est.ajustes.apagarAnclaje === false }); refrescarEstado(); } catch (e) { aviso('No se pudo guardar: ' + e.message); }
  });
  $('aj-torrent').addEventListener('click', async () => {
    try { await api('ajustes', { torrentCel: est.ajustes.torrentCel === false }); refrescarEstado(); } catch (e) { aviso('No se pudo guardar: ' + e.message); }
  });
  // Aislar torrents: cada opción la enciende el usuario (todo permitido de fábrica).
  const torrent = () => Object.assign({ lan: false, entrantes: false, limite: 0 }, (est && est.ajustes.torrent) || {});
  async function guardarTorrent(cambio) { try { await api('ajustes', { torrent: Object.assign(torrent(), cambio) }); refrescarEstado(); } catch (e) { aviso('No se pudo guardar: ' + e.message); } }
  $('aj-t-lan').addEventListener('click', () => guardarTorrent({ lan: !torrent().lan }));
  $('aj-t-ent').addEventListener('click', () => guardarTorrent({ entrantes: !torrent().entrantes }));
  $('aj-t-guardar').addEventListener('click', () => guardarTorrent({ limite: Math.max(0, Number($('aj-t-lim').value) || 0) }));
  $('aj-t-lim').addEventListener('keydown', (e) => { if (e.key === 'Enter') $('aj-t-guardar').click(); });
  $('aj-modo').addEventListener('change', async (e) => {
    try { await api('ajustes', { modoRedes: e.target.value }); refrescarEstado(); } catch (er) { aviso('No se pudo guardar: ' + er.message); }
  });
  $('aj-tope-guardar').addEventListener('click', async () => {
    try { await api('ajustes', { topeDescargas: Math.max(0, Number($('aj-tope').value) || 0) }); aviso('Tope de descargas guardado.'); refrescarEstado(); } catch (e) { aviso('No se pudo guardar: ' + e.message); }
  });
  $('aj-tope').addEventListener('keydown', (e) => { if (e.key === 'Enter') $('aj-tope-guardar').click(); });
  $('aj-dos').addEventListener('click', async () => {
    try { await api('ajustes', { dosRedes: est.ajustes.dosRedes === false }); refrescarEstado(); } catch (e) { aviso('No se pudo guardar: ' + e.message); }
  });
  $('aj-prio').addEventListener('click', async () => {
    try { await api('ajustes', { prioridad: est.ajustes.prioridad === false }); refrescarEstado(); } catch (e) { aviso('No se pudo guardar: ' + e.message); }
  });
  $('aj-juego-cel').addEventListener('click', async () => {
    try { await api('ajustes', { juegoCelular: !est.ajustes.juegoCelular }); refrescarEstado(); } catch (e) { aviso('No se pudo guardar: ' + e.message); }
  });
  $('aj-prio-ahorro').addEventListener('click', async () => {
    try { await api('ajustes', { prioAhorro: est.ajustes.prioAhorro === false }); refrescarEstado(); } catch (e) { aviso('No se pudo guardar: ' + e.message); }
  });
  $('aj-prio-guardar').addEventListener('click', async () => {
    try {
      await api('ajustes', { prioManual: { d: Math.max(0, Number($('aj-prio-d').value) || 0), u: Math.max(0, Number($('aj-prio-u').value) || 0) } });
      aviso('Velocidad de las demás apps al jugar guardada.'); refrescarEstado();
    } catch (e) { aviso('No se pudo guardar: ' + e.message); }
  });
  $('aj-version').addEventListener('click', async () => {
    try { await api('ajustes', { buscarVersion: est.ajustes.buscarVersion === false }); refrescarEstado(); } catch (e) { aviso('No se pudo guardar: ' + e.message); }
  });
  $('aj-version-buscar').addEventListener('click', async () => {
    try { await api('novedad', { accion: 'buscar' }); refrescarEstado(); } catch (e) { aviso(e.message); }
  });
  $('aj-quic').addEventListener('click', async () => {
    try { await api('ajustes', { quicTcp: est.ajustes.quicTcp === false }); refrescarEstado(); } catch (e) { aviso('No se pudo guardar: ' + e.message); }
  });
  $('aj-inicio').addEventListener('click', async () => {
    const ini = (est && est.inicio) || {};
    try { await api('inicio', { activo: !(ini.activo && ini.esta) }); refrescarEstado(); } catch (e) { aviso(e.message); }
  });
  $('aj-monitoreo').addEventListener('click', async () => {
    try { await api('ajustes', { monitoreo: !est.ajustes.monitoreo }); refrescarEstado(); } catch (e) { aviso('No se pudo guardar: ' + e.message); }
  });
  $('aj-dns').addEventListener('change', async (e) => {
    try { await api('ajustes', { dns: e.target.value }); refrescarEstado(); } catch (er) { aviso('No se pudo guardar: ' + er.message); }
  });
  ponerSeg('aj-tema', tema);
  segmentado('aj-tema', (v) => { document.documentElement.dataset.tema = v; localStorage.setItem('tl-tema', v); avisarVentana('tema:' + v); if (est) dibujar(est.serieD || [], est.serieU || []); });
  $('aj-columnas').addEventListener('click', restablecerCols);
  const filaAcceso = $('aj-acceso-fila');
  if (ventana) { filaAcceso.hidden = false; $('aj-acceso').addEventListener('click', () => avisarVentana('acceso-directo')); }
  let confirmarBorrado = 0;
  $('aj-borrar').addEventListener('click', async (e) => {
    const b = e.currentTarget;
    if (Date.now() - confirmarBorrado > 4000) { confirmarBorrado = Date.now(); b.textContent = 'Confirmar'; setTimeout(() => { b.textContent = 'Borrar'; }, 4000); return; }
    try { await api('historial/borrar', {}); b.textContent = 'Borrar'; confirmarBorrado = 0; refrescarVista(true); } catch (er) { aviso('No se pudo borrar: ' + er.message); }
  });
  let confirmarSalida = 0;
  $('aj-salir').addEventListener('click', async (e) => {
    const b = e.currentTarget;
    if (Date.now() - confirmarSalida > 4000) { confirmarSalida = Date.now(); b.textContent = 'Confirmar'; setTimeout(() => { b.textContent = 'Cerrar'; }, 4000); return; }
    try { await api('salir', {}); } catch (er) { }
    clearInterval(reloj);
    if (ventana) { avisarVentana('cerrar-app'); return; }
    document.body.replaceChildren(h('div', { class: 'sin-sesion' }, h('div', null, h('h1', null, 'TetherLibre se cerró'), h('p', { class: 'sub' }, 'Puedes cerrar esta ventana.'))));
  });

  // ---------- Ciclo de actualización ----------
  const CADENCIA = { juego: 1500, panel: 3000, apps: 2000, conexiones: 1500, servidores: 5000, analisis: 2000, juegos: 1500, exposicion: 6000, reglas: 0, registro: 2500, ajustes: 0 };
  let ultimaVista = 0, ocupado = false, avisoVista = false;
  function cadencia() {
    const base = CADENCIA[vista] ?? VISTAS[vista]?.cadencia;
    const p = vista === 'panel' ? topPeriodo : vista === 'apps' ? appsPeriodo : vista === 'servidores' ? srvPeriodo
      : vista === 'analisis' && !['dns', 'captura'].includes(anSub) && !(anSub === 'grafica' && modoGraf === 'vivo') ? anPeriodo : null;
    if (!p) return base;
    if (cargaVista) return 1500;
    const v = p.valor();
    if (v === 'hoy' || v === 'sesion') return base;
    return incluyeHoy(v) ? 15000 : vista === 'panel' ? base : 0;
  }
  async function refrescarVista(forzar) {
    if (ocupado) return;
    const cad = cadencia();
    if (!forzar && (!cad || Date.now() - ultimaVista < cad)) return;
    ultimaVista = Date.now(); ocupado = true;
    try {
      if (vista === 'panel') {
        const [r, sg] = await Promise.all([api('apps?rango=' + encodeURIComponent(topPeriodo.valor())), apiRev()]);
        cargaVista = r.cargando || 0; pintarTop(r.lista || [], cargaVista); pintarRevPanel(sg);
      }
      else if (vista === 'apps') { const r = await api('apps?rango=' + encodeURIComponent(appsPeriodo.valor())); apps = r.lista || []; cargaVista = r.cargando || 0; pintarApps(); }
      else if (vista === 'conexiones') { cons = await api('conexiones'); pintarCon(); }
      else if (vista === 'servidores') {
        const rg = encodeURIComponent(srvPeriodo.valor());
        const [r, a] = await Promise.all([api('servidores?rango=' + rg + '&app=' + encodeURIComponent(srvApp)), api('apps?rango=' + rg)]);
        llenarSelApps('srv-app', (a.lista || []).filter((x) => x.u + x.d > 0).map((x) => x.app), srvApp);
        srvs = r.lista || []; srvInfo = r; cargaVista = r.cargando || 0; pintarSrv();
      }
      else if (vista === 'analisis') await cargarAn();
      else if (vista === 'juegos') { juegos = await api('juegos'); pintarJuegos(); }
      else if (vista === 'juego') { juegos = await api('juegos').catch(() => null); if (juegos) pintarJuegos(); pintarJuego(); }
      else if (vista === 'registro') await cargarReg(false);
      else if (vista === 'reglas') await cargarReglas();
      else if (VISTAS[vista]) await VISTAS[vista].cargar();
      if (avisoVista) { avisoVista = false; aviso(''); }
    } catch (e) {
      // Si una sección no carga, se dice en vez de dejarla vacía (la caída general la avisa refrescarEstado).
      if (!(e instanceof Error) || !['clave', 'red'].includes(e.message)) console.error(e);
      if (e.message !== 'clave' && e.message !== 'red' && !caido) { avisoVista = true; aviso('No se pudo cargar ' + TITULOS[vista] + ': ' + (e instanceof TypeError ? 'error interno del panel (' + e.message + ')' : e.message)); }
    }
    finally { ocupado = false; }
  }
  // Con la ventana escondida junto al reloj, el panel solo pregunta el estado cada 5 s (la ventana mantiene vivo el motor).
  let ultOculto = 0;
  const reloj = setInterval(() => {
    if (document.hidden) { if (Date.now() - ultOculto < 5000) return; ultOculto = Date.now(); refrescarEstado(); return; }
    refrescarEstado(); refrescarVista(false); cargarHistorial(false); pintarSaltos();
  }, 1000);
  window.addEventListener('resize', () => est && dibujar(est.serieD || [], est.serieU || []));
  // Lo que pueden usar las vistas de ui/vistas/ (solo scripts del mismo origen: la CSP no deja cargar otros).
  window.TL = Object.freeze({ vista: registrarVista, api, $, h, llenar, bits, aviso, nf1, hora, etqNivel, btnAcciones, itemsPuerto, pintarRev, pintarRevPanel, apiRev });
  ir('panel');
  if (modoJuego) ponerJuego(true);
  refrescarEstado();
  cargarHistorial(true);
})();
