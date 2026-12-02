# TetherLibre

App de escritorio para Windows 10/11 de 64 bits: monitoreo de red por aplicación con historial, análisis tipo Wireshark, ping de juegos, revisión de seguridad, acciones con el cortafuegos de Windows e internet del celular Android por USB sin el anclaje de Android. Todo en español (es-CO), también los comentarios del código y los textos de la interfaz.

## Partes

- `ventana/TetherLibre.cs`: ventana C# WinForms + WebView2. Arranca el motor elevado, muestra el panel, icono junto al reloj, notificaciones. Su constante `Version` debe ser igual a `$VersionApp` de `servidor.ps1`.
- `scripts/servidor.ps1`: el motor, Windows PowerShell 5.1 (corre elevado). Servidor HTTP local en 127.0.0.1:47800 con clave de sesión, sing-box 1.14.7 (túnel `TetherLibre` para monitorear y, con el celular, canal SOCKS5 por adb), historial diario en `C:\ProgramData\TetherLibre\datos`, revisión de seguridad, pings, cortafuegos. Secciones marcadas con `# ======================= Nombre`.
- Panel en seis secciones (`GRUPOS` en app.js): Panel, Aplicaciones, Tráfico (Conexiones, Servidores y las pestañas de Análisis), Juegos, Seguridad (Exposición y revisión, Reglas y bloqueos, Registro) y Ajustes. Cada vista sigue siendo una `section[data-vista]`; `ir(vista)` y `irPestana('analisis:mapa')` navegan, `navegar('vista?x=y')` sirve para los avisos.
- Estilo Modrinth: fondo carbón, verde #1bd96a (claro #00af5c), Inter + JetBrains Mono incrustadas, radios `--radio` y `--radio-ctl`, pestañas en píldora. Los colores de la ventana (TetherLibre.cs) siguen la misma paleta.
- `ui/index.html`, `ui/app.js`, `ui/app.css`: el panel (sin dependencias externas; CSP `script-src 'self'`). `ui/app.css` NO se edita a mano: se arma con `python3 construir_css.py` desde `fuente-ui/estilo.css`. El mapa mundial va dentro de `app.js` (`const MAPA`, de `mapa/generar_mapa.py`).
- `instalador/TetherLibre.nsi`: instalador NSIS para compartir el programa sin los datos del usuario.
- `prueba/`: pruebas del motor con pwsh 7 en Linux (cargan el bloque «Constantes» a «Utilidades», todas las funciones y, si hace falta, una sección). `prueba-ui/`: pruebas del panel con Playwright y un servidor simulado.
- `CONSTRUIR.txt`: comandos exactos para compilar la ventana, armar el CSS y el instalador.

## Reglas del código

- Ponytail: el cambio completo más pequeño. Reusar lo que ya existe (`llenar`, `llenarSel`, `ponerSeg`, `abrirMenu`, `btnAcciones`, `selectorPeriodo`, `Iniciar-Hilo`, `Escribir-Texto`, `Leer-Json`/`A-Tabla`, `Accion`, `Alerta`, `Evento`) antes de escribir algo nuevo; nada de dependencias nuevas; no recortar validaciones, manejo de errores ni seguridad.
- Variables que usan las funciones (y las pruebas) van en el bloque «Estado» de `servidor.ps1`, antes de «Utilidades».
- PowerShell 5.1: un arreglo de `New-Object` se guarda como `{value,Count}` (usar `[Array]::CreateInstance`); `$( @('x') )` y `$x = if (...) { @('x') }` devuelven `'x'` suelto: armar listas con `[object[]]@(...)`. El panel normaliza con `aLista()`.
- No agregar archivos nuevos a `ui/`: el motor instalado solo copia `index.html`, `app.js` y `app.css` al actualizar (`$Actualizables`).
- Las tablas tienen ancho fijo (se miden una vez con datos); toda tabla nueva va dentro de `.tabla-caja` con `tbody` con `id` para heredar ordenar, mover, restablecer y la barra superior.
- Archivos de datos nuevos del motor: escritura atómica con `Escribir-Texto`, en `$DirDatos`, y que sobrevivan a un JSON dañado.

## Probar

1. Herramientas: pwsh 7.4.6 y sing-box 1.14.7 para Linux, `apt-get install -y nsis p7zip-full mono-mcs mono-devel`, Chrome en `/usr/bin/google-chrome` para Playwright.
2. `ln -sfn <esta carpeta> /home/claude/kit/TetherLibre` y `mkdir -p /home/claude/prueba/raiz`; copiar `prueba/fakeadb*.sh` a `/home/claude/prueba/`.
3. Motor: `pwsh -NoProfile -File prueba/<prueba>.ps1`. Deben correr sin excepciones: harness, maquina, maquina_anclaje, act_t, redes_t, dueno_t, nuevo_t, cola_t, nueve_h_t, nueve_i_t, seguridad2 (20 OK), cfg_t (+ `sing-box check` de /tmp/c1..c4.json), juegos2, brecha_t, geo_t, torrent_t, vigilancia_t, pings_hist_t (`-fase 1` y luego `-fase 2`). analisis_t necesita `prueba/logs_srv.py` corriendo. historial_t falla solo al imprimir (Substring 300).
4. Panel: `python3 prueba-ui/<prueba>.py`. Sin errores de página: prueba_9h, prueba_9i, prueba_cols, prueba_celapps y prueba_9k_* (filtros, anchos, pings, tablas, brecha, mapa, torrent, panelrev) y prueba_9l_nav; para navegar en las pruebas usar `ir(pg, 'conexiones')` o `ir(pg, 'analisis:mapa')` (definida en prueba_cols.py). prueba_9k_* usan `an_ejemplo.json`, que sale de `prueba/an_ejemplo.ps1` con un día de ejemplo.
5. Para comparar contra la versión anterior: correr las mismas pruebas con el kit apuntando a la versión previa y comparar las salidas (el harness cambia entre corridas por el reloj).

## Entregar

- La carpeta instalada `D:\Programas\TetherLibre` está blindada: solo se escribe en `actualizacion\` y se leen `diagnostico\` y `capturas\`. `C:\ProgramData\TetherLibre` no está disponible.
- Una actualización = los archivos cambiados en `actualizacion\` con la misma ruta relativa (`scripts\servidor.ps1`, `ui\...`, `LEEME.txt`, `TetherLibre.exe` si cambió la ventana). Si solo cambia el motor o el panel, se sube `$RevServidor` (9k, 9l…) y se deja `$VersionApp`; si cambia la ventana, suben los dos y la constante del .cs. El usuario pulsa «Instalar» en el panel.
- Instalador: `makensis -DORIGEN=<carpeta armada> instalador/TetherLibre.nsi` (binarios de su carpeta; el ícono en ORIGEN/../../app/TetherLibre.ico); se entrega en `actualizacion\` con el sufijo de la revisión.
- Verificar el MD5 de todo lo entregado contra lo armado.
- Diagnóstico para revisar en Windows: `diagnostico\estado.json` (incluye `sinTetherLibre`, exposición, celular), `diagnostico\revision-seguridad.json`, `diagnostico\arranque.txt`.

## Usuario

Hablar siempre en español, en prosa, sin tablas en el chat. Los entregables sin notas de cómo se hicieron. Nada inventado: lo que no se pudo verificar se dice aparte. Programas nuevos en subcarpetas de `D:\Programas\`.
