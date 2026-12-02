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
  async function api(ruta, cuerpo) {
    const op = { method: cuerpo ? 'POST' : 'GET', headers: { Authorization: 'Bearer ' + CLAVE }, cache: 'no-store' };
    if (cuerpo) { op.headers['Content-Type'] = 'application/json'; op.body = JSON.stringify(cuerpo); }
    const ctl = new AbortController(), plazo = setTimeout(() => ctl.abort(), 8000);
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
  function aviso(texto, ir) { $('aviso-texto').textContent = texto || ''; $('aviso').hidden = !texto; avisoIr = texto && ir ? ir : ''; $('aviso-ver').hidden = !avisoIr; }
  $('aviso-ver').addEventListener('click', () => { const d = avisoIr; aviso(''); navegar(d); });
  $('aviso-cerrar').addEventListener('click', () => aviso(''));

  // ---------- Navegación ----------
  const TITULOS = { panel: 'Panel', apps: 'Aplicaciones', conexiones: 'Conexiones', servidores: 'Servidores', analisis: 'Análisis', juegos: 'Juegos', exposicion: 'Exposición', registro: 'Registro', ajustes: 'Ajustes' };
  let vista = 'panel';
  function ir(v) {
    vista = v;
    document.querySelectorAll('.vista').forEach((s) => { s.hidden = s.dataset.vista !== v; });
    document.querySelectorAll('.nav button').forEach((b) => b.setAttribute('aria-current', b.dataset.ir === v ? 'page' : 'false'));
    $('titulo').textContent = TITULOS[v];
    cargaVista = 0;
    if (v === 'panel' && typeof pintarHist === 'function' && diasHist.length) pintarHist();
    refrescarVista(true);
  }
  document.querySelectorAll('.nav button').forEach((b) => b.addEventListener('click', () => ir(b.dataset.ir)));

  function segmentado(id, alCambiar) {
    const cont = $(id);
    cont.addEventListener('click', (e) => {
      const b = e.target.closest('button'); if (!b) return;
      cont.querySelectorAll('button').forEach((x) => x.setAttribute('aria-pressed', x === b ? 'true' : 'false'));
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
      if (conTitulo) { th.classList.add('ordenable'); th.tabIndex = 0; th.title = 'Clic para ordenar · arrastra (o Alt + flechas) para mover la columna'; }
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
  }
  function llenar(id, ...filas) { $(id).replaceChildren(...filas); aplicarCols(id); }
  function restablecerCols() {
    colsGuardadas = {}; guardarCols();
    Object.values(tablas).forEach((t) => { t.orden = ordenInicial(t.ths.length); t.col = null; t.dir = 1; aplicarCols(t.id); });
  }
  document.querySelectorAll('.tabla-caja tbody[id]').forEach(prepararTabla);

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
    else if (est.motorNuevo) { texto = 'Hay una versión nueva del motor de TetherLibre.'; accion = 'reiniciar'; }
    $('actualiza').hidden = !texto;
    $('actualiza-texto').textContent = texto;
    b.hidden = !accion;
    if (accion) { b.textContent = accion === 'actualizar' ? 'Instalar' : 'Reiniciar ahora'; b.dataset.accion = accion; }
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

  function pintarEstado() {
    let [nombre, clase] = FASES[est.fase] || [est.fase, ''];
    if (est.fase === 'conectado') nombre = 'Datos del celular';
    if (est.fase === 'detenido') { nombre = est.modo === 'monitor' ? 'Monitoreando' : 'En reposo'; clase = est.modo === 'monitor' ? 'est' : ''; }
    const color = clase === 'ok' ? 'var(--acento)' : clase === 'medio' ? 'var(--pirita)' : clase === 'mal' ? 'var(--mal)' : clase === 'est' ? 'var(--estructura)' : 'var(--tx3)';
    $('mini-punto').style.background = color;
    $('mini-texto').textContent = nombre;
    $('mini-version').textContent = 'versión ' + (est.versionApp || '—') + ' · sing-box ' + est.version;
    const bc = $('btn-conectar');
    bc.disabled = false;
    if (est.quiere) { bc.textContent = 'Apagar datos del celular'; bc.classList.add('alto'); }
    else { bc.textContent = 'Usar datos del celular'; bc.classList.remove('alto'); }
    $('reloj').textContent = est.fase === 'conectado' ? duracion(est.desde) : '';
    if (vista === 'panel') pintarRedes(est.redes);
    pintarAlertas();

    const pf = $('p-fase'); pf.textContent = nombre; pf.className = 'estado-grande ' + (clase === 'est' ? 'est' : clase);
    $('p-mensaje').textContent = est.fase === 'conectado' && est.desde ? 'Desde las ' + hora(est.desde) + ' · ' + duracion(est.desde)
      : est.fase === 'detenido' ? (est.modo === 'monitor' ? 'Registrando el tráfico de la red actual.' : (est.ajustes.monitoreo ? 'Iniciando el monitoreo…' : 'El monitoreo de red está apagado.'))
      : est.mensaje;
    $('p-red').textContent = est.red || '—';
    const ce = $('p-cel-estado'); ce.textContent = est.fase === 'conectado' ? 'en uso' : est.quiere ? 'conectando' : 'apagados';
    ce.className = est.fase === 'conectado' ? 'ok-t' : est.quiere ? 'medio-t' : 'tenue';
    $('p-cs').textContent = bytes((est.celSesion.u || 0) + (est.celSesion.d || 0));
    $('p-hc').textContent = bytes(((est.hoyCel || {}).u || 0) + ((est.hoyCel || {}).d || 0));
    $('p-vd').textContent = bits(est.velocidad.d);
    $('p-vu').textContent = bits(est.velocidad.u);
    $('p-nc').textContent = est.conexiones;
    $('p-ht').textContent = bytes(est.hoy.u + est.hoy.d);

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
    const ca = est.celApps || {};
    $('p-celapps').hidden = !ca.activo;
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
      ['Intentos rechazados', h('span', { class: s.rechazos ? 'medio-t num' : 'num' }, String(s.rechazos))]
    ];
    $('p-seguridad').replaceChildren(...seg.map(([a, b]) => h('div', { class: 'dato' }, h('span', null, a), h('span', null, b))));

    dibujar(est.serieD || [], est.serieU || []);
    pintarAjustes();
  }

  $('btn-conectar').addEventListener('click', async () => {
    try { await api(est && est.quiere ? 'desconectar' : 'conectar', {}); await refrescarEstado(); }
    catch (e) { aviso('No se pudo cambiar la conexión: ' + e.message); }
  });

  // ---------- Gráfica de velocidad ----------
  function dibujar(d, u) {
    const cv = $('grafica'); if (!cv || cv.offsetParent === null) return;
    const dpr = window.devicePixelRatio || 1;
    const w = cv.clientWidth, alto = cv.clientHeight;
    cv.width = Math.round(w * dpr); cv.height = Math.round(alto * dpr);
    const g = cv.getContext('2d'); g.setTransform(dpr, 0, 0, dpr, 0, 0); g.clearRect(0, 0, w, alto);
    const css = getComputedStyle(document.documentElement);
    const n = 120, max = Math.max(1, ...d, ...u) * 1.15;
    g.strokeStyle = css.getPropertyValue('--linea').trim(); g.lineWidth = 1;
    for (let i = 1; i < 4; i++) { const y = Math.round((alto * i) / 4) + 0.5; g.beginPath(); g.moveTo(0, y); g.lineTo(w, y); g.stroke(); }
    const linea = (serie, color, relleno) => {
      if (!serie.length) return;
      const x = (i) => w - ((serie.length - 1 - i) * w) / (n - 1);
      const y = (v) => alto - 4 - (v / max) * (alto - 10);
      g.beginPath(); serie.forEach((v, i) => (i ? g.lineTo(x(i), y(v)) : g.moveTo(x(i), y(v))));
      if (relleno) { g.lineTo(x(serie.length - 1), alto); g.lineTo(x(0), alto); g.closePath(); g.globalAlpha = 0.10; g.fillStyle = color; g.fill(); g.globalAlpha = 1;
        g.beginPath(); serie.forEach((v, i) => (i ? g.lineTo(x(i), y(v)) : g.moveTo(x(i), y(v)))); }
      g.strokeStyle = color; g.lineWidth = 1.5; g.stroke();
    };
    linea(d, css.getPropertyValue('--acento').trim(), true);
    linea(u, css.getPropertyValue('--estructura').trim(), false);
    g.fillStyle = css.getPropertyValue('--tx3').trim(); g.font = '10.5px ' + css.getPropertyValue('--mono');
    g.fillText(bits(max / 1.15), 6, 13);
  }

  // ---------- Periodos e historial: cada sección puede mirar hoy, ayer, 7 o 30 días, todo o un día guardado ----------
  const PERIODOS = [['hoy', 'Hoy'], ['ayer', 'Ayer'], ['7d', '7 días'], ['30d', '30 días'], ['todo', 'Todo']];
  let diasHist = [], cargandoHist = 0, ultHist = 0, cargaVista = 0;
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
      diasHist = r.dias || []; cargandoHist = r.cargando || 0;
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
    const max = Math.max(1, ...dias.map((d) => d.u + d.d));
    cont.replaceChildren(...dias.map((d) => {
      const tot = d.u + d.d, cel = Math.min(tot, d.cu + d.cd), nombre = d.fecha === diaHoy() ? 'hoy' : fechaDia(d.fecha);
      const txt = nombre + ': ' + bytes(tot) + (cel ? ', ' + bytes(cel) + ' por el celular' : '') + (d.top && d.top[0] ? '. La que más consumió: ' + d.top[0].app + ' (' + bytes(d.top[0].b) + ')' : '');
      const resto = h('i', { class: 'resto' }), c = h('i', { class: 'cel' });
      resto.style.height = (((tot - cel) / max) * 100).toFixed(2) + '%'; c.style.height = ((cel / max) * 100).toFixed(2) + '%';
      return h('button', { type: 'button', title: txt, 'aria-label': txt, 'aria-pressed': d.fecha === elegido ? 'true' : 'false',
        on: { click: () => topPeriodo.poner(d.fecha === diaHoy() ? 'hoy' : d.fecha) } }, resto, c);
    }));
    const etq = (d) => (d.fecha === diaHoy() ? 'hoy' : fechaDia(d.fecha));
    $('p-hist-fechas').replaceChildren(h('span', null, etq(dias[0])), h('span', null, dias.length > 2 ? etq(dias[Math.floor(dias.length / 2)]) : ''), h('span', null, dias.length > 1 ? etq(dias[dias.length - 1]) : ''));
    const t = dias.reduce((a, d) => a + d.u + d.d, 0), c = dias.reduce((a, d) => a + d.cu + d.cd, 0);
    $('p-hist-resumen').textContent = dias.length + (dias.length === 1 ? ' día: ' : ' días: ') + bytes(t) + ' · promedio ' + bytes(t / dias.length) + ' por día' +
      (c ? ' · por el celular ' + bytes(c) : '') + (cargandoHist ? ' · ' + leyendo(cargandoHist).toLowerCase() : '');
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
        h('td', null, a.app, a.bloqueada ? [' ', h('span', { class: 'etq mal' }, 'bloqueada')] : null, a.ruta && a.ruta !== a.app ? h('span', { class: 'ruta' }, a.ruta) : null),
        h('td', { class: 'num', 'data-v': a.activas || 0 }, a.activas || ''),
        h('td', { class: 'num', 'data-v': a.d }, bytes(a.d)), h('td', { class: 'num', 'data-v': a.u }, bytes(a.u)), h('td', { class: 'num', 'data-v': total }, bytes(total)),
        h('td', { 'data-v': total }, barra),
        h('td', { class: 'num', 'data-v': a.cel || 0 }, a.cel ? bytes(a.cel) : '', a.limite ? h('span', { class: 'ruta' + (a.limitada ? ' mal-t' : '') }, (a.limitada ? 'límite alcanzado · ' : 'límite ') + nf1.format(a.limite) + ' MB') : null),
        h('td', { class: 'num' }, btnAcciones(() => itemsPrograma(a.app, a.ruta, bloqueable ? [
          { t: a.bloqueada ? 'Permitir con los datos del celular' : 'Bloquear con los datos del celular', fn: () => bloquear(a.app, !a.bloqueada) },
          { campo: true, t: 'Límite diario con el celular (MB, 0 = sin límite)', valor: a.limite, marca: 'sin límite', paso: '50', fn: (v) => hacer({ accion: 'limite-app', app: a.app, mb: Number(v) || 0 }, Number(v) > 0 ? 'Límite de ' + v + ' MB por día para ' + a.app + ' con el celular.' : 'Límite quitado.') }] : []))));
    });
    llenar('apps-tabla', ...(filas.length ? filas : [h('tr', null, h('td', { class: 'vacio', colSpan: 8 }, cargaVista ? leyendo(cargaVista) : 'No hay tráfico registrado ' + textoPeriodo(appsPeriodo.valor()) + '.'))]));
  }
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
  // Lista de aplicaciones para los filtros: solo se rehace si cambió, para no cerrar el menú mientras se usa.
  function llenarSelApps(id, nombres, actual) {
    const sel = $(id), lista = actual && !nombres.includes(actual) ? [...nombres, actual] : nombres;
    const firma = lista.join('\n');
    if (sel.dataset.firma !== firma) {
      sel.replaceChildren(h('option', { value: '' }, 'Todas las aplicaciones'), ...lista.map((n) => h('option', { value: n }, n)));
      sel.dataset.firma = firma;
    }
    sel.value = actual || '';
  }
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
        h('td', { class: 'num' }, boton('Ver', () => { conApp = a.app; conVista = 'lista'; document.querySelectorAll('#con-vista button').forEach((b) => b.setAttribute('aria-pressed', b.dataset.v === 'lista' ? 'true' : 'false')); pintarCon(); }))));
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
        if (it.confirmar && !b.dataset.ok) { b.dataset.ok = '1'; b.textContent = it.confirmar; return; }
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
  async function hacer(obj, ok) {
    const r = await api('accion', obj);
    if (ok) aviso(typeof ok === 'function' ? ok(r) : ok);
    refrescarVista(true); refrescarEstado(); if (vista === 'ajustes') cargarReglas();
    return r;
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
  function verConexiones(app) { conApp = app; conLimite = 400; conVista = 'lista'; document.querySelectorAll('#con-vista button').forEach((b) => b.setAttribute('aria-pressed', b.dataset.v === 'lista' ? 'true' : 'false')); ir('conexiones'); }
  const esExe = (a) => /\.exe$/i.test(a || '');
  // Programas de Windows y de TetherLibre que no se cierran ni se bloquean desde aquí (el motor también lo impide).
  const PROTEGIDOS = new Set(['system', 'idle', 'registry', 'smss', 'csrss', 'wininit', 'winlogon', 'services', 'lsass', 'lsaiso', 'svchost', 'explorer', 'dwm', 'fontdrvhost', 'sing-box',
    'powershell', 'pwsh', 'tetherlibre', 'adb', 'msedgewebview2', 'msmpeng', 'conhost', 'sihost', 'taskhostw', 'ctfmon', 'searchhost', 'startmenuexperiencehost', 'runtimebroker', 'spoolsv']);
  const protegido = (a) => PROTEGIDOS.has(String(a || '').replace(/\.exe$/i, '').toLowerCase());
  function itemsPrograma(app, ruta, extra) {
    return [...(extra || []),
      esExe(app) && !protegido(app) && { t: 'Bloquear en todas las redes (cortafuegos de Windows)', peligro: true, confirmar: 'Clic de nuevo para bloquear ' + app, fn: () => hacer({ accion: 'bloquear-programa', app, ruta }, app + ' quedó bloqueado en el cortafuegos de Windows con cualquier red, aunque TetherLibre esté cerrado. Se quita en Ajustes › Reglas y bloqueos.') },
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
      dominio && { t: 'Bloquear ' + dominio + ' y sus subdominios', peligro: true, fn: () => hacer({ accion: 'bloquear-dominio', dominio }, dominio + ' bloqueado mientras TetherLibre esté abierto. Se quita en Ajustes › Reglas y bloqueos.') },
      ip && { t: 'Bloquear la IP ' + ip + ' (cortafuegos de Windows)', peligro: true, confirmar: 'Clic de nuevo para bloquear ' + ip, fn: () => hacer({ accion: 'bloquear-ip', ip }, 'Conexiones hacia ' + ip + ' bloqueadas en el cortafuegos de Windows.') },
      { sep: true },
      (dominio || ip) && { t: 'Medir ping', fn: () => api('juegos/medir', { host: dominio || ip }).then(() => aviso('Midiendo el ping a ' + (dominio || ip) + ': míralo en Juegos › Otros servidores.')) },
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
      { t: 'Cerrar el puerto ' + a.proto + ' ' + a.puerto + ' (cortafuegos de Windows)', peligro: true, confirmar: 'Clic de nuevo para cerrar el puerto', fn: () => hacer({ accion: 'cerrar-puerto', puerto: a.puerto, proto: a.proto }, 'Puerto ' + a.proto + ' ' + a.puerto + ' cerrado para conexiones que llegan desde la red. Se quita en Ajustes › Reglas y bloqueos.') },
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
    if (v === 'apps') { $('apps-buscar').value = p.get('buscar') || ''; }
    if (v === 'conexiones') { conApp = p.get('app') || ''; conLimite = 400; conVista = 'lista'; document.querySelectorAll('#con-vista button').forEach((b) => b.setAttribute('aria-pressed', b.dataset.v === 'lista' ? 'true' : 'false')); }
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
    const ult = nuevas[nuevas.length - 1];
    aviso(ult.msg, ult.ir);
    nuevas.forEach((a) => avisarVentana('notificar:' + (a.ir || '') + '|' + a.msg));
    ultAlerta = max; sessionStorage.setItem('tl-alerta', String(max));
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
      llenar('aj-reglas', ...(filas.length ? filas : [h('tr', null, h('td', { class: 'vacio', colSpan: 4 }, 'Sin reglas. Se crean desde Aplicaciones, Conexiones, Servidores y Exposición con el botón Acciones.'))]));
      const lim = Object.entries(r.limitesApp || {});
      llenar('aj-limapps', ...(lim.length ? lim.map(([app, mb]) => h('tr', null, h('td', null, app), h('td', { class: 'num' }, nf1.format(mb)), h('td', { class: 'num' }, bytes(usoHoy.get(app) || 0)),
        h('td', { class: 'num' }, h('button', { class: 'btn mini', on: { click: () => hacer({ accion: 'limite-app', app, mb: 0 }, 'Límite quitado.') } }, 'Quitar'))))
        : [h('tr', null, h('td', { class: 'vacio', colSpan: 4 }, 'Ningún límite por aplicación.'))]));
    } catch (e) { aviso('No se pudieron leer las reglas: ' + e.message); }
  }
  $('reg-recargar').addEventListener('click', cargarReglas);
  $('dom-agregar').addEventListener('click', async () => {
    const d = $('dom-nuevo').value.trim(); if (!d) return;
    try { await hacer({ accion: 'bloquear-dominio', dominio: d }, d + ' bloqueado con sus subdominios.'); $('dom-nuevo').value = ''; } catch (e) { aviso(e.message); }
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
  segmentado('an-sub', (v) => {
    anSub = v; anDatos = null;
    document.querySelectorAll('.an-panel').forEach((x) => { x.hidden = x.dataset.sub !== v; });
    $('an-buscar').hidden = v === 'grafica' || v === 'captura'; $('an-cuenta').textContent = '';
    $('an-periodo').hidden = v === 'dns' || v === 'captura';
    pintarModo(); refrescarVista(true);
  });
  const anPeriodo = selectorPeriodo('an-periodo', false, () => {
    if (anSub === 'grafica' && modoGraf === 'vivo') modoGraf = 'periodo';
    anDatos = null; pintarModo(); refrescarVista(true);
  });
  segmentado('an-modo', (v) => { modoGraf = v; anDatos = null; pintarModo(); refrescarVista(true); });
  function pintarModo() {
    document.querySelectorAll('#an-modo button').forEach((b) => b.setAttribute('aria-pressed', b.dataset.v === modoGraf ? 'true' : 'false'));
    $('an-periodo').classList.toggle('inactivo', anSub === 'grafica' && modoGraf === 'vivo');
  }
  $('an-buscar').addEventListener('input', () => pintarAn());
  const coincide = (campos) => { const q = $('an-buscar').value.trim().toLowerCase(); return !q || campos.some((x) => String(x == null ? '' : x).toLowerCase().includes(q)); };
  async function cargarAn() {
    const sub = anSub;
    const r = encodeURIComponent(anPeriodo.valor());
    const d = sub === 'dns' ? await api('dns') : sub === 'captura' ? await api('captura')
      : sub === 'grafica' ? await api('analisis?vista=grafica&rango=' + (modoGraf === 'vivo' ? 'vivo' : r))
      : await api('analisis?vista=' + sub + '&rango=' + r);
    if (sub === anSub) { anDatos = d; cargaVista = (d && d.cargando) || 0; pintarAn(); }
  }
  const tdb = (n) => h('td', { class: 'num', 'data-v': n || 0 }, bytes(n || 0));
  const hoyIso = () => new Date(Date.now() - new Date().getTimezoneOffset() * 60000).toISOString().slice(0, 10);
  const tdf = (t) => h('td', { class: 'num', 'data-v': t ? Date.parse(t) : null }, t && String(t).slice(0, 10) === hoyIso() ? String(t).slice(11, 16) : fechaCorta(t));
  const vacioFila = (n, txt) => [h('tr', null, h('td', { class: 'vacio', colSpan: n }, txt))];
  function pintarAn() {
    const d = anDatos; if (!d) return;
    if (anSub === 'grafica') return graficaApps(d);
    const L = Array.isArray(d) ? d : d.lista || [], per = textoPeriodo(anPeriodo.valor());
    const sinNada = (txt) => (cargaVista ? leyendo(cargaVista) : txt + ' ' + per + '.');
    if (anSub === 'protocolos') {
      const lista = L.filter((x) => coincide([x.proto, nomProto(x.proto)]));
      const max = Math.max(1, ...lista.map((x) => x.u + x.d));
      $('an-cuenta').textContent = cargaVista ? leyendo(cargaVista) : lista.length + ' protocolos';
      llenar('an-protos', ...(lista.length ? lista.map((x) => {
        const barra = h('div', { class: 'barra' }, h('i')); barra.firstChild.style.width = (((x.u + x.d) / max) * 100).toFixed(1) + '%';
        return h('tr', null, h('td', null, nomProto(x.proto), h('span', { class: 'ruta' }, x.proto)), h('td', { class: 'num', 'data-v': x.n }, String(x.n)),
          h('td', { class: 'num', 'data-v': x.activas }, x.activas ? String(x.activas) : ''), tdb(x.d), tdb(x.u), tdb(x.u + x.d), h('td', { 'data-v': x.u + x.d }, barra));
      }) : vacioFila(7, sinNada('No hay tráfico registrado'))));
    } else if (anSub === 'conversaciones') {
      const lista = L.filter((x) => coincide([x.proto, nomProto(x.proto), x.ip, x.puerto, x.host, ...aLista(x.apps)]));
      $('an-cuenta').textContent = cargaVista ? leyendo(cargaVista) : lista.length + ' conversaciones';
      llenar('an-conv', ...(lista.length ? lista.slice(0, 600).map((x) => h('tr', null,
        h('td', null, nomProto(x.proto)), h('td', { class: 'mono' + (x.ip.includes(':') ? ' v6' : '') }, (x.ip.includes(':') ? '[' + x.ip + ']' : x.ip) + (x.puerto ? ':' + x.puerto : '')), h('td', null, x.host && x.host !== x.ip ? x.host : h('span', { class: 'tenue' }, 'sin nombre')),
        h('td', null, (x.apps || []).join(', ')), h('td', { class: 'num', 'data-v': x.n }, String(x.n)), tdb(x.d), tdb(x.u), tdb(x.u + x.d), tdf(x.desde), tdf(x.hasta)))
        : vacioFila(10, sinNada('No hay conversaciones registradas'))));
    } else if (anSub === 'extremos') {
      const lista = L.filter((x) => coincide([x.ip, ...aLista(x.hosts), ...aLista(x.apps), ...aLista(x.protos)]));
      $('an-cuenta').textContent = cargaVista ? leyendo(cargaVista) : lista.length + ' extremos';
      llenar('an-ext', ...(lista.length ? lista.slice(0, 600).map((x) => h('tr', null,
        h('td', { class: 'mono' + (x.ip.includes(':') ? ' v6' : '') }, x.ip), h('td', null, (x.hosts || []).join(', ') || h('span', { class: 'tenue' }, 'sin nombre')), h('td', null, (x.apps || []).join(', ')),
        h('td', { class: 'mono' }, (x.puertos || []).join(', ')), h('td', null, (x.protos || []).map(nomProto).join(', ')),
        h('td', { class: 'num', 'data-v': x.n }, String(x.n)), tdb(x.d), tdb(x.u), tdb(x.u + x.d), tdf(x.hasta)))
        : vacioFila(10, sinNada('No hay extremos registrados'))));
    } else if (anSub === 'dns') {
      $('an-dns-sw').setAttribute('aria-checked', d.activo ? 'true' : 'false');
      const ESTADO = { 0: ['ok', 'ok'], 9003: ['no existe', 'mal'], 9501: ['sin registros', ''], 1460: ['tiempo agotado', 'mal'], 1223: ['cancelada', ''] };
      const lista = (d.lista || []).filter((x) => coincide([x.app, x.nombre, x.tipo, ...aLista(x.ips)]));
      $('an-cuenta').textContent = lista.length + ' consultas';
      llenar('an-dns', ...(lista.length ? lista.slice(0, 800).map((x) => {
        const e = ESTADO[x.estado] || ['error ' + x.estado, 'mal'];
        const ips = x.ips || [];
        return h('tr', null, h('td', { class: 'num', 'data-v': Date.parse(x.t) }, hora(x.t)), h('td', null, x.app), h('td', { class: 'mono' }, x.nombre), h('td', null, x.tipo),
          h('td', { class: 'mono' }, ips.slice(0, 3).join(', ') + (ips.length > 3 ? ' +' + (ips.length - 3) : '')), h('td', null, h('span', { class: 'etq ' + e[1] }, e[0])));
      }) : vacioFila(6, d.error ? 'No se pudo leer el registro DNS de Windows: ' + d.error : d.activo ? 'Esperando consultas…' : 'Enciende el registro para ver las consultas DNS.')));
    } else if (anSub === 'captura') {
      const grab = d.estado === 'grabando', guard = d.estado === 'guardando';
      $('cap-estado').textContent = grab ? 'Grabando desde ' + hora(d.desde) + ' · ' + bytes(d.bytes) : guard ? 'Guardando el archivo…' : d.error ? d.error : 'Sin captura';
      $('cap-estado').className = grab ? 'ok-t' : d.error ? 'mal-t' : '';
      $('cap-iniciar').disabled = grab || guard; $('cap-detener').disabled = !grab;
      llenar('cap-lista', ...((d.archivos || []).length ? d.archivos.map((f) => h('tr', null, h('td', { class: 'mono' }, f.nombre), tdb(f.bytes), tdf(f.t),
        h('td', { class: 'num' }, h('button', { class: 'btn mini', on: { click: () => abrirCaptura(f.nombre) } }, 'Ver'))))
        : vacioFila(4, 'Todavía no hay capturas guardadas.')));
    }
  }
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
      visor = cap; visorLimite = 1000; pintarVisor();
    } catch (e) { $('cap-v-cuenta').textContent = ''; aviso('No se pudo abrir la captura: ' + e.message); }
  }
  function filtrarVisor() {
    const q = $('cap-v-filtro').value.trim().toLowerCase(), sinCopias = $('cap-v-dup').checked;
    return visor.paquetes.filter((p) => (!sinCopias || !p.copia) && (!q || [p.src, p.dst, p.proto, p.info].some((x) => String(x).toLowerCase().includes(q))));
  }
  function pintarVisor() {
    if (!visor) return;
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
  $('cap-v-cerrar').addEventListener('click', () => { visor = null; $('cap-visor').hidden = true; llenar('cap-v-tabla'); });
  // Gráfica de tráfico por aplicación: el usuario elige qué series ver (se recuerda) y si mira total, descarga o subida.
  const TODO = 'Todo el tráfico';
  let selGraf = null, medidaGraf = 't';
  try { const g = JSON.parse(localStorage.getItem('tl-grafica') || 'null'); if (g && Array.isArray(g.apps)) selGraf = new Set(g.apps); if (g && ['t', 'd', 'u'].includes(g.medida)) medidaGraf = g.medida; } catch (e) { /* sin preferencia */ }
  document.querySelectorAll('#an-medida button').forEach((x) => x.setAttribute('aria-pressed', x.dataset.v === medidaGraf ? 'true' : 'false'));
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
    return series.filter((s) => s.app !== TODO).slice(0, 6);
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
    const todas = seriesGraf(d), vis = elegidas(todas);
    const dpr = window.devicePixelRatio || 1, w = cv.clientWidth, alto = cv.clientHeight;
    cv.width = Math.round(w * dpr); cv.height = Math.round(alto * dpr);
    const g = cv.getContext('2d'); g.setTransform(dpr, 0, 0, dpr, 0, 0); g.clearRect(0, 0, w, alto);
    const n = hist ? Math.max(2, etqs.length) : 300, max = Math.max(1, ...vis.flatMap((s) => s.serie)) * 1.15, pie = hist ? 16 : 0;
    g.strokeStyle = css.getPropertyValue('--linea').trim(); g.lineWidth = 1;
    for (let i = 1; i < 4; i++) { const y = Math.round(((alto - pie) * i) / 4) + 0.5; g.beginPath(); g.moveTo(0, y); g.lineTo(w, y); g.stroke(); }
    const margen = hist ? 8 : 0;
    const xh = (i) => margen + (i * (w - 2 * margen)) / (n - 1);
    vis.forEach((s) => {
      const v = s.serie; if (!v.length) return;
      const x = hist ? xh : (i) => w - ((v.length - 1 - i) * w) / (n - 1), y = (q) => alto - pie - 4 - (q / max) * (alto - pie - 10);
      g.beginPath(); v.forEach((q, i) => (i ? g.lineTo(x(i), y(q)) : g.moveTo(x(i), y(q))));
      g.strokeStyle = color(s.app, css); g.lineWidth = s.app === TODO ? 2 : 1.5; g.stroke();
      if (hist) { g.fillStyle = g.strokeStyle; v.forEach((q, i) => { g.beginPath(); g.arc(x(i), y(q), 2.2, 0, Math.PI * 2); g.fill(); }); }
    });
    g.fillStyle = css.getPropertyValue('--tx3').trim(); g.font = '10.5px ' + css.getPropertyValue('--mono');
    g.fillText(hist ? bytes(max / 1.15) : bits(max / 1.15), 6, 13);
    if (hist && etqs.length) {
      const nombre = (t) => (d.modo === 'hora' ? t : t === diaHoy() ? 'hoy' : fechaDia(t));
      const marcas = etqs.length <= 8 ? etqs.map((_, i) => i) : [0, Math.round((etqs.length - 1) / 4), Math.round((etqs.length - 1) / 2), Math.round((3 * (etqs.length - 1)) / 4), etqs.length - 1];
      marcas.forEach((i) => {
        g.textAlign = i === 0 ? 'left' : i === etqs.length - 1 ? 'right' : 'center';
        g.fillText(nombre(etqs[i]), etqs.length === 1 ? margen : xh(i), alto - 3);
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
    $('an-sel-titulo').textContent = 'Elegir qué se ve en la gráfica (' + vis.length + ' de ' + todas.length + ')';
    const lista = $('an-sel-lista'), act = document.activeElement;
    const enfocada = act && lista.contains(act) ? act.dataset.app : null;
    let volver = null;
    lista.replaceChildren(...todas.map((s) => {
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
  $('an-sel-todas').addEventListener('click', () => { if (anDatos) { selGraf = new Set(seriesGraf(anDatos).map((s) => s.app)); guardarGraf(); graficaApps(anDatos); } });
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
  // Mediana, mínimo, jitter, pérdida, picos, últimos 60 s y hora.
  function celdasPing(r) {
    const td = (txt, cls, v) => h('td', { class: 'num' + (cls ? ' ' + cls : ''), 'data-v': dv(v) }, txt == null ? '' : txt);
    const serie = h('td', null, r ? grafica(r.serie) : null);
    if (!r) return [td('—', 'tenue'), td(), td(), td(), td(), serie, td()];
    if (r.mediana == null) {
      if (r.estado === 'midiendo' || r.estado === 'en vivo') return [td('midiendo…', 'medio-t'), td(), td(), td(), td(), serie, td(r.t)];
      return [td('sin respuesta', 'tenue'), td(), td(), td(r.perdida != null ? r.perdida + ' %' : '', null, r.perdida), td(), serie, td(r.t)];
    }
    const cls = r.mediana < 60 ? 'ok-t' : r.mediana < 120 ? 'medio-t' : 'mal-t';
    return [td(nf1.format(r.mediana) + ' ms', cls, r.mediana), td(nf1.format(r.min), null, r.min),
      td(nf1.format(r.jitter), r.jitter > 10 ? 'medio-t' : null, r.jitter), td(r.perdida + ' %', r.perdida ? 'medio-t' : null, r.perdida),
      td(String(r.picos), r.picos ? 'medio-t' : null, r.picos), serie, td(r.t)];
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
    const filaRef = (o) => h('tr', null, h('td', null, o.region), h('td', null, o.ciudad), medidoEn(o), ...celdasPing(o.resultado), acciones(o));
    llenar('j-lol', ...refs.filter((o) => o.juego === 'League of Legends').map(filaRef));
    llenar('j-val', ...refs.filter((o) => o.juego === 'Valorant').map(filaRef));
    llenar('j-fn', ...refs.filter((o) => o.juego === 'Fortnite').map(filaRef));
    const vivo = (j.enVivo || []).map((o) => h('tr', null, h('td', null, o.juego), h('td', { class: 'mono' }, o.host + ':' + o.puerto), ...celdasPing(o.resultado), acciones(o)));
    llenar('j-vivo', ...(vivo.length ? vivo : [h('tr', null, h('td', { class: 'vacio', colSpan: 10 }, 'Abre una partida de League of Legends, Valorant, Counter-Strike 2, Dota 2, Fortnite, Rocket League, Apex Legends u Overwatch 2 y su servidor aparecerá aquí. Algunos servidores de juego no responden ping.'))]));
    const pr = (j.propios || []).map((o) => h('tr', null, h('td', { class: 'mono' }, o.host), ...celdasPing(o.resultado), acciones(o)));
    llenar('j-propios', ...(pr.length ? pr : [h('tr', null, h('td', { class: 'vacio', colSpan: 9 }, 'Escribe una IP o el nombre de un servidor y pulsa Medir.'))]));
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
  const NIVEL = { normal: ['normal', 'ok'], revisar: ['revisar', 'pir'], riesgo: ['riesgo', 'mal'] };
  const etqNivel = (n) => { const x = NIVEL[n] || [n, '']; return h('span', { class: 'etq ' + x[1] }, x[0]); };
  function pintarExp(x) {
    $('x-tunel').replaceChildren(
      h('div', { class: 'dato' }, h('span', null, 'Con los datos del celular'), x.tunel ? h('span', { class: 'ok-t' }, 'cerrada') : h('span', { class: 'tenue' }, 'sin usar ahora')),
      h('div', { class: 'dato' }, h('span', null, 'Conexiones entrantes ahora'), h('span', { class: (x.entrantes || []).length ? 'medio-t num' : 'num' }, String((x.entrantes || []).length))),
      h('div', { class: 'dato' }, h('span', null, 'Puertos que reciben conexiones'), h('span', { class: 'num' }, String((x.abiertos || []).length))),
      h('div', { class: 'dato' }, h('span', null, 'Para revisar'), h('span', { class: 'num' }, String((x.abiertos || []).filter((a) => a.nivel !== 'normal').length))));
    $('x-fw').replaceChildren(...((x.cortafuegos || []).length ? x.cortafuegos.map((f) => h('div', { class: 'dato' },
      h('span', null, { Domain: 'Dominio', Private: 'Privado', Public: 'Público' }[f.perfil] || f.perfil),
      h('span', { class: f.activo ? 'ok-t' : 'mal-t' }, f.activo ? 'activo' : 'apagado'))) : [h('div', { class: 'tenue' }, 'Sin datos del cortafuegos.')]));
    const ent = (x.entrantes || []).map((e) => h('tr', null, h('td', { class: 'mono' }, e.desde), h('td', { class: 'num' }, e.puerto), h('td', null, e.programa)));
    llenar('x-entrantes', ...(ent.length ? ent : [h('tr', null, h('td', { class: 'vacio', colSpan: 3 }, 'Ningún equipo está conectado a tu PC.'))]));
    const ab = (x.abiertos || []).map((a) => h('tr', null, h('td', null, h('span', { class: 'etq ' + (a.proto === 'UDP' ? 'est' : '') }, a.proto)),
      h('td', { class: 'num' }, a.puerto), h('td', { class: 'mono' }, a.dir), h('td', null, a.programa), h('td', null, a.que || h('span', { class: 'tenue' }, 'sin descripción')),
      h('td', { 'data-v': { riesgo: 0, revisar: 1, normal: 2 }[a.nivel] }, etqNivel(a.nivel)), h('td', null, a.consejo || (a.nivel === 'revisar' ? 'Escucha en todas las redes: si no reconoces el programa, ciérralo o desinstálalo.' : '')),
      h('td', { class: 'num' }, btnAcciones(() => itemsPuerto(a)))));
    llenar('x-abiertos', ...(ab.length ? ab : [h('tr', null, h('td', { class: 'vacio', colSpan: 8 }, 'No hay puertos abiertos a la red.'))]));
    const sal = x.salida || [];
    $('x-salida-nota').textContent = (x.salidaTotal || 0) + ' sockets UDP en los puertos que Windows reparte para salir (' + (x.rango || '') + '). Cada consulta DNS, llamada, juego o conexión QUIC abre uno y se cierra al terminar; no aceptan conexiones nuevas desde internet. Con el monitoreo encendido, sing-box (el túnel de TetherLibre) es quien los abre en nombre de los demás programas, por eso aparece con muchos.';
    $('x-salida').replaceChildren(...sal.map((o) => h('div', { class: 'dato' }, h('span', null, o.programa), h('span', { class: 'num' }, String(o.n)))));
  }
  let revDatos = null;
  $('x-rev-todos').addEventListener('change', () => pintarRev(revDatos));
  $('x-revisar').addEventListener('click', async () => { try { await api('seguridad', {}); $('x-rev-resumen').textContent = 'Revisando… (baja las listas de malware y revisa la firma de cada programa; tarda un minuto)'; } catch (e) { aviso(e.message); } });
  function pintarRev(d) {
    revDatos = d; if (!d) return;
    const r = d.resultado;
    $('x-revisar').disabled = d.estado === 'revisando';
    if (!r) { $('x-rev-resumen').textContent = d.estado === 'revisando' ? 'Revisando… tarda un minuto.' : 'Sin revisar todavía.'; return; }
    $('x-rev-resumen').textContent = (d.estado === 'revisando' ? 'Revisando de nuevo… · ' : '') + 'Revisado el ' + fechaCorta(r.t) + ' (' + r.periodo + '). ' + r.resumen;
    $('x-rev-resumen').className = /riesgo/.test(r.resumen) ? 'mal-t' : /revisar/.test(r.resumen) ? 'medio-t' : 'ok-t';
    $('x-rev-listas').replaceChildren(...(r.listas || []).map((l) => h('div', { class: 'dato' }, h('span', null, l.nombre),
      h('span', { class: l.entradas ? 'num' : 'mal-t' }, l.entradas ? l.entradas + ' entradas · ' + l.actualizada : 'no disponible' + (l.error ? ': ' + l.error : '')))));
    const de = [...(r.destinos || []).map((x) => h('tr', null, h('td', { class: 'mono' }, x.destino), h('td', null, ''), h('td', null, 'Aparece en ' + x.lista), h('td', null, etqNivel(x.nivel)),
        h('td', { class: 'num' }, btnAcciones(() => itemsDestino(esIp(x.destino) ? '' : x.destino, esIp(x.destino) ? x.destino : '', ''))))),
      ...(r.senales || []).map((x) => { const m = /^(.*) \((.+):(\d+)\)$/.exec(x.destino) || []; return h('tr', null, h('td', { class: 'mono' }, x.destino), h('td', null, x.app), h('td', null, x.motivo), h('td', null, etqNivel(x.nivel)),
        h('td', { class: 'num' }, btnAcciones(() => itemsDestino(m[1] || '', m[2] || '', x.app)))); })];
    llenar('x-rev-destinos', ...(de.length ? de : [h('tr', null, h('td', { class: 'vacio', colSpan: 5 }, 'Ningún destino aparece en las listas de malware ni hay señales de minería o Tor.'))]));
    const todos = $('x-rev-todos').checked, pr = (r.programas || []).filter((p) => todos || p.nivel !== 'normal');
    llenar('x-rev-programas', ...(pr.length ? pr.map((p) => h('tr', null, h('td', null, p.app), h('td', { class: 'mono' }, p.ruta), h('td', null, p.firma === 'Valid' ? 'válida' : p.firma === 'NotSigned' ? 'sin firma' : p.firma),
      h('td', null, p.editor), h('td', { class: 'num', 'data-v': p.mb }, nf1.format(p.mb) + ' MB'), h('td', { 'data-v': { riesgo: 0, revisar: 1, normal: 2 }[p.nivel] }, etqNivel(p.nivel), (p.motivos || []).length ? h('span', { class: 'ruta' }, p.motivos.join(' · ')) : null),
      h('td', { class: 'num' }, btnAcciones(() => itemsPrograma(p.app, p.ruta)))))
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
    $('aj-anclaje').setAttribute('aria-checked', est.ajustes.apagarAnclaje !== false ? 'true' : 'false');
    $('aj-torrent').setAttribute('aria-checked', est.ajustes.torrentCel !== false ? 'true' : 'false');
    $('aj-monitoreo').setAttribute('aria-checked', est.ajustes.monitoreo ? 'true' : 'false');
    const ini = est.inicio || {};
    $('aj-inicio').setAttribute('aria-checked', ini.activo && ini.esta ? 'true' : 'false');
    $('aj-inicio-nota').textContent = ini.activo && !ini.esta ? 'Está activo pero abre otra copia de TetherLibre (' + ini.ruta + '). Enciéndelo de nuevo para usar esta.'
      : ini.activo && ini.modo === 'registro' ? 'Activo. Windows pedirá permiso de administrador al entrar, porque la carpeta del programa no está blindada.'
      : ini.activo ? 'Activo: TetherLibre se abre junto al reloj al entrar a Windows, sin pedir permiso.' : 'Abre TetherLibre junto al reloj al entrar a Windows.';
    document.querySelectorAll('#aj-dns input').forEach((r) => { r.checked = r.value === est.ajustes.dns; });
    const bl = (est.ajustes.bloqueadas || []).map((n) => h('tr', null, h('td', null, n),
      h('td', { class: 'num' }, h('button', { class: 'btn mini', on: { click: () => bloquear(n, false) } }, 'Desbloquear'))));
    llenar('aj-bloqueadas', ...(bl.length ? bl : [h('tr', null, h('td', { class: 'vacio', colSpan: 2 }, 'Ninguna. Puedes bloquear un programa desde Aplicaciones.'))]));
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
  const temaSeg = $('aj-tema');
  temaSeg.querySelectorAll('button').forEach((b) => b.setAttribute('aria-pressed', b.dataset.v === tema ? 'true' : 'false'));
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
    clearInterval(reloj);
  });

  // ---------- Ciclo de actualización ----------
  const CADENCIA = { panel: 3000, apps: 2000, conexiones: 1500, servidores: 5000, analisis: 2000, juegos: 1500, exposicion: 6000, registro: 2500, ajustes: 0 };
  let ultimaVista = 0, ocupado = false, avisoVista = false;
  function cadencia() {
    const base = CADENCIA[vista];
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
      if (vista === 'panel') { const r = await api('apps?rango=' + encodeURIComponent(topPeriodo.valor())); cargaVista = r.cargando || 0; pintarTop(r.lista || [], cargaVista); }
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
      else if (vista === 'exposicion') { const [x, sg] = await Promise.all([api('expuesto'), api('seguridad')]); pintarExp(x); pintarRev(sg); }
      else if (vista === 'registro') await cargarReg(false);
      else if (vista === 'ajustes') await cargarReglas();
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
    refrescarEstado(); refrescarVista(false); cargarHistorial(false);
  }, 1000);
  window.addEventListener('resize', () => est && dibujar(est.serieD || [], est.serieU || []));
  ir('panel');
  refrescarEstado();
  cargarHistorial(true);
})();
