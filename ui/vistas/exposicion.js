'use strict';
// TetherLibre · vista Exposición del PC (Seguridad › Exposición y revisión). Sus datos vienen del módulo exposicion del motor.
(() => {
  const { $, h, llenar, etqNivel, btnAcciones, itemsPuerto, apiRev } = TL;
  function pintarExp(x) {
    $('x-tunel').replaceChildren(
      h('div', { class: 'dato' }, h('span', null, 'Con los datos del celular'), x.tunel ? h('span', { class: 'ok-t' }, 'cerrada') : h('span', { class: 'tenue' }, 'sin usar ahora')),
      h('div', { class: 'dato' }, h('span', null, 'Conexiones entrantes ahora'), h('span', { class: (x.entrantes || []).length ? 'medio-t num' : 'num' }, String((x.entrantes || []).length))),
      h('div', { class: 'dato' }, h('span', null, 'Puertos que reciben conexiones'), h('span', { class: 'num' }, String((x.abiertos || []).length))),
      h('div', { class: 'dato' }, h('span', null, 'Para revisar'), h('span', { class: 'num' }, String((x.abiertos || []).filter((a) => a.nivel === 'riesgo' || a.nivel === 'revisar').length))));
    $('x-fw').replaceChildren(...((x.cortafuegos || []).length ? x.cortafuegos.map((f) => h('div', { class: 'dato' },
      h('span', null, { Domain: 'Dominio', Private: 'Privado', Public: 'Público' }[f.perfil] || f.perfil),
      h('span', { class: f.activo ? 'ok-t' : 'mal-t' }, f.activo ? 'activo' : 'apagado'))) : [h('div', { class: 'tenue' }, 'Sin datos del cortafuegos.')]));
    const ent = (x.entrantes || []).map((e) => h('tr', null, h('td', { class: 'mono' }, e.desde), h('td', { class: 'num' }, e.puerto), h('td', null, e.programa)));
    llenar('x-entrantes', ...(ent.length ? ent : [h('tr', null, h('td', { class: 'vacio', colSpan: 3 }, 'Ningún equipo está conectado a tu PC.'))]));
    const ab = (x.abiertos || []).map((a) => h('tr', null, h('td', null, h('span', { class: 'etq ' + (a.proto === 'UDP' ? 'est' : '') }, a.proto)),
      h('td', { class: 'num' }, a.puerto), h('td', { class: 'mono' }, a.dir), h('td', null, a.programa), h('td', null, a.que || h('span', { class: 'tenue' }, 'sin descripción')),
      h('td', { 'data-v': { riesgo: 0, revisar: 1, normal: 2, bloqueado: 3 }[a.nivel] }, etqNivel(a.nivel)), h('td', null, a.nivel === 'bloqueado' ? 'Cerrado en el cortafuegos de Windows: ningún equipo de la red puede conectarse a este puerto.' : a.consejo || (a.nivel === 'revisar' ? 'Escucha en todas las redes: si no reconoces el programa, ciérralo o desinstálalo.' : '')),
      h('td', { class: 'num' }, btnAcciones(() => itemsPuerto(a)))));
    llenar('x-abiertos', ...(ab.length ? ab : [h('tr', null, h('td', { class: 'vacio', colSpan: 8 }, 'No hay puertos abiertos a la red.'))]));
    const sal = x.salida || [];
    $('x-salida-nota').textContent = (x.salidaTotal || 0) + ' sockets UDP en los puertos que Windows reparte para salir (' + (x.rango || '') + '). Cada consulta DNS, llamada, juego o conexión QUIC abre uno y se cierra al terminar; no aceptan conexiones nuevas desde internet. Con el monitoreo encendido, sing-box (el túnel de TetherLibre) es quien los abre en nombre de los demás programas, por eso aparece con muchos.';
    $('x-salida').replaceChildren(...sal.map((o) => h('div', { class: 'dato' }, h('span', null, o.programa), h('span', { class: 'num' }, String(o.n)))));
  }
  TL.vista('exposicion', {
    grupo: 'seguridad', titulo: 'Exposición y revisión', posicion: 0,
    // La revisión es del módulo seguridad: se pinta aunque falte la parte de exposición (y al revés).
    cargar: async () => {
      const [x, sg] = await Promise.allSettled([TL.api('expuesto'), apiRev()]);
      if (sg.status === 'fulfilled') { TL.pintarRev(sg.value); TL.pintarRevPanel(sg.value); }
      if (x.status === 'fulfilled') pintarExp(x.value);
      else $('x-tunel').replaceChildren(h('div', { class: 'mal-t' }, /^no existe$/.test(x.reason.message) ? 'No disponible: la sección de exposición no se cargó; vuelve a instalar la actualización.' : 'No se pudo leer: ' + x.reason.message));
      if (sg.status === 'rejected') throw sg.reason;
    }
  });
})();
