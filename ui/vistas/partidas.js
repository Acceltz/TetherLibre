'use strict';
// TetherLibre · vista Partidas (Juegos › Partidas): las partidas registradas con su icono y, de cada una, la red minuto a
// minuto. Sus datos vienen del módulo juegos del motor (GET /api/juegos/partidas).
(() => {
  const { $, h, llenar, bits, nf1, api } = TL;
  const abiertas = new Set();
  const num = (v, suf) => (v === '' || v == null ? '—' : nf1.format(Number(v)) + (suf || ''));
  const kb = (v) => (v === '' || v == null ? '—' : bits(Number(v) * 125));
  function filaRed(x) {
    const usado = x.capacidad > 0 ? Math.round((100 * x.bajada) / x.capacidad) + ' % de ' + kb(x.capacidad) : '';
    return h('tr', { class: 'sub' }, h('td', { class: 'num' }, x.minuto), h('td', { class: 'num' }, num(x.ping, ' ms')), h('td', { class: 'num' }, num(x.perdida, ' %')), h('td', { class: 'num' }, num(x.cola, ' ms')),
      h('td', null, (x.red === 'wifi' ? (x.nombre || 'Wi-Fi') : 'Datos del celular') + (x.demasPor && x.demasPor !== x.red ? ' · lo demás por ' + (x.demasPor === 'wifi' ? 'el Wi-Fi' : 'el celular') : '')),
      h('td', { class: 'num' }, '↓ ' + kb(x.bajada) + ' · ↑ ' + kb(x.subida) + (usado ? ' · ' + usado : '')),
      h('td', { class: 'num' }, x.limite != null ? kb(x.limite) : '—'), h('td', null, x.masUso || '—'), h('td', null, x.ahorro || '—'));
  }
  async function verRed(p, tr) {
    const clave = p.inicio + '|' + p.fin;
    const sig = tr.nextElementSibling;
    if (abiertas.has(clave)) { abiertas.delete(clave); if (sig && sig.dataset.detalle) sig.remove(); return; }
    abiertas.add(clave);
    const caja = h('td', { colSpan: 11 }, h('span', { class: 'tenue' }, 'Leyendo…'));
    const fila = h('tr', { 'data-detalle': '1' }, caja); tr.after(fila);
    try {
      const m = await api('juegos/partidas?inicio=' + encodeURIComponent(p.inicio) + '&fin=' + encodeURIComponent(p.fin), null, 30000);
      const filas = (Array.isArray(m) ? m : []).map(filaRed);
      caja.replaceChildren(filas.length ? h('table', { class: 'detalle' },
        h('thead', null, h('tr', null, ...['Minuto', 'Ping', 'Pérdida', 'Cola', 'Red del juego', 'Uso de la red', 'Límite de las demás', 'Más uso', 'Ahorro del celular'].map((t, i) => h('th', { class: i < 4 || i === 5 || i === 6 ? 'num' : null }, t)))),
        h('tbody', null, ...filas)) : h('span', { class: 'tenue' }, 'No quedó el detalle de esta partida (los registros más viejos se apartan al crecer).'));
    } catch (e) { caja.replaceChildren(h('span', { class: 'mal-t' }, 'No se pudo leer: ' + e.message)); }
  }
  function pintar(r) {
    const iconos = r.iconos || {};
    const filas = (r.lista || []).map((p) => {
      const ico = iconos[p.app] ? h('img', { class: 'icono-juego', src: iconos[p.app], alt: '' }) : h('span', { class: 'icono-juego vacio-ico' });
      const red = p.nombre_red || (p.red_juego === 'wifi' ? 'Wi-Fi' : p.red_juego === 'celular' ? 'Datos del celular' : p.red_juego || '—');
      const tr = h('tr', null, h('td', null, ico, p.juego || p.app || '—'), h('td', { class: 'num' }, p.inicio.slice(0, 16)), h('td', { class: 'num' }, num(p.minutos)), h('td', null, red),
        h('td', { class: 'num' }, num(p.mediana_ms, ' ms')), h('td', { class: 'num' }, num(p.p95_ms, ' ms')), h('td', { class: 'num' }, num(p.jitter_ms, ' ms')), h('td', { class: 'num' }, num(p.perdida_pct, ' %')),
        h('td', { class: 'num' }, num(p.picos)), h('td', null, p.prioridad === 'si' ? 'activa' : 'apagada'), h('td', { class: 'num' }));
      tr.lastChild.append(h('button', { class: 'btn mini', on: { click: () => verRed(p, tr) } }, 'Ver la red'));
      return tr;
    });
    abiertas.clear();
    pintarApps(r);
    llenar('pt-lista', ...(filas.length ? filas : [h('tr', null, h('td', { class: 'vacio', colSpan: 11 }, 'Todavía no hay partidas. Se registran solas al jugar con la prioridad del juego disponible (datos del celular o monitoreo de red encendido).'))]));
  }
  // Qué cuenta como juego: los de la lista de TetherLibre, los marcados, los detectados en una partida y los que no son juego.
  async function marcar(app, accion, texto) {
    try { await api('accion', { accion, app }); TL.aviso(texto); pintar(await api('juegos/partidas', null, 30000)); } catch (e) { TL.aviso('No se pudo cambiar: ' + e.message); }
  }
  function pintarApps(r) {
    const con = r.conocidos || {}, marc = r.marcados || [], no = r.noJuegos || [], cuenta = {};
    (r.lista || []).forEach((p) => { if (p.app) cuenta[p.app] = (cuenta[p.app] || 0) + 1; });
    const apps = [...new Set([...Object.keys(con), ...marc, ...no, ...Object.keys(cuenta)])];
    const filas = apps.map((a) => {
      const esNo = no.includes(a), conocido = a in con, marcado = marc.includes(a);
      const por = esNo ? 'marcado por ti como «no es juego»' : marcado ? 'marcado por ti como juego' : conocido ? 'juego conocido por TetherLibre' : 'detectado en una partida (estaba al frente con tráfico de juego)';
      const btn = esNo ? h('button', { class: 'btn mini', on: { click: () => marcar(a, 'quitar-no-juego', a + ' vuelve a contar como juego.') } }, 'Es juego')
        : h('button', { class: 'btn mini', on: { click: () => marcar(a, 'no-es-juego', a + ' ya no se toma como juego.') } }, 'No es juego');
      return { orden: (esNo ? 2 : conocido && !cuenta[a] && !marcado ? 1 : 0), fila: h('tr', null, h('td', null, con[a] || a.replace(/\.exe$/i, '')), h('td', { class: 'mono' }, a),
        h('td', { class: esNo ? 'tenue' : 'ok-t' }, esNo ? 'No es juego' : 'Juego'), h('td', null, por), h('td', { class: 'num' }, String(cuenta[a] || 0)), h('td', { class: 'num' }, btn)) };
    }).sort((x, y) => x.orden - y.orden).map((x) => x.fila);
    llenar('pt-apps', ...filas);
  }
  TL.vista('partidas', {
    grupo: 'juegos', titulo: 'Partidas', posicion: 1, cadencia: 30000,
    cargar: async () => { if (abiertas.size) return; pintar(await api('juegos/partidas', null, 30000)); }
  });
})();
