# TetherLibre

Internet del celular Android al PC por cable USB, sin el anclaje de Android y sin instalar apps en el celular, junto con un monitor de red completo para Windows 10/11 de 64 bits: consumo por aplicación con historial, análisis tipo Wireshark, ping de juegos, prioridad del juego, revisión de seguridad y bloqueos con el cortafuegos de Windows.

Todo el programa está en español (es-CO), también los comentarios del código.

> Las instrucciones para quien usa el programa están en [LEEME.txt](LEEME.txt); las reglas para trabajar en el código, en [CLAUDE.md](CLAUDE.md).

## Cómo funciona

```
 Panel (WebView2)  ──HTTP 127.0.0.1:47800 + clave de sesión──►  Motor (PowerShell 5.1, administrador)
 ventana/TetherLibre.cs                                          scripts/servidor.ps1 + scripts/modulos/*.ps1
                                                                     │
                                       sing-box en el PC (túnel TUN) ┤
                                                                     │ adb forward por el cable USB
                                       sing-box en el celular (SOCKS5 con usuario y clave de la sesión)
```

- **Ventana** (`ventana/TetherLibre.cs`): WinForms + WebView2. Abre el motor con la tarea «TetherLibre Motor» (sin pedir permiso cada vez) o con el aviso de Windows, muestra el panel, el icono junto al reloj y las notificaciones.
- **Motor** (`scripts/servidor.ps1`): servidor HTTP local con clave de 256 bits, máquina de estados de la conexión con el celular, sing-box, historial, cortafuegos y actualizaciones. Las áreas grandes son módulos en `scripts/modulos/` (prioridad, seguridad, juegos, captura, análisis, mapa, torrents, velocidad, celular, exposición, versión) que se cargan solo si el `manifiesto.json` instalado los lista con su MD5.
- **Panel** (`ui/`): HTML, JS y CSS sin dependencias externas (CSP `script-src 'self'`). `ui/app.css` se arma con `construir_css.py` desde `fuente-ui/estilo.css`; no se edita a mano.
- **Binarios incluidos** (no están en el repositorio): sing-box 1.14.7 para Windows y Android, y adb de scrcpy 5.0.1. Sus huellas están en `bin/huellas.json` y se comprueban antes de cada uso.

## Carpetas

El programa (`scripts/`, `ui/`, `bin/` y `LEEME.txt`) está en la raíz con la misma forma que la carpeta instalada: así lo esperan las pruebas y el manifiesto.

| Carpeta | Qué hay |
|---|---|
| `scripts/` | El motor y sus módulos. |
| `ui/` | El panel (`index.html`, `app.js`, `app.css`, `vistas/`). |
| `bin/` | Solo `huellas.json`; los binarios no van en git. |
| `ventana/` | La ventana en C# y su ícono. |
| `fuente-ui/` | La fuente del CSS del panel (`estilo.css`). |
| `herramientas/` | `armar_manifiesto.py`, `armar_version.py`, `construir_css.py`, `generar_mapa.py` y `revisar_privacidad.py`. |
| `instalador/` | Instalador NSIS (`TetherLibre.nsi`). |
| `reparar/` | Arreglo para cuando TetherLibre no abre: guarda los registros, prueba el motor e instala la versión nueva. |
| `prueba/` | Pruebas del motor (pwsh 7 en Linux; `arreglos_10u_t.ps1` y `arreglos_10v_t.ps1` corren en Windows con PowerShell 5.1). `bateria.sh` las corre todas. |
| `prueba-ui/` | Pruebas del panel con Playwright y un servidor simulado (las capturas que generan no van en git). |
| `instaladores/` | Instaladores ya hechos. No va en git. |

## Construir

- **Ventana:** Mono (`mcs`) contra 4.8-api y las DLL de WebView2 (paquete NuGet Microsoft.Web.WebView2, lib/net462), con `R=/usr/lib/mono/4.8-api` y `L` = carpeta de esas DLL:
  ```
  mcs -nostdlib -target:winexe -platform:x64 -optimize+ -out:TetherLibre.exe -win32icon:TetherLibre.ico \
    -r:$R/mscorlib.dll -r:$R/System.dll -r:$R/System.Core.dll -r:$R/System.Drawing.dll -r:$R/System.Windows.Forms.dll \
    -r:$L/Microsoft.Web.WebView2.Core.dll -r:$L/Microsoft.Web.WebView2.WinForms.dll TetherLibre.cs
  ```
  La constante `Version` del .cs debe ser igual a `$VersionApp` de `servidor.ps1`.
- **CSS:** `python3 herramientas/construir_css.py` toma las fuentes incrustadas (Inter y JetBrains Mono) que ya trae `ui/app.css` y les pega `fuente-ui/estilo.css`.
- **Mapa:** el mapa mundial va dentro de `ui/app.js` (`const MAPA`). Se genera con `python3 herramientas/generar_mapa.py ne110.geojson mapa.js` desde `ne_110m_admin_0_countries.geojson` de Natural Earth y se pega en `app.js`.
- **Binarios** (no van en git): sing-box 1.14.7 (windows-amd64, android-arm64, android-arm) de github.com/SagerNet/sing-box y adb de scrcpy 5.0.1; sus huellas van en `bin/huellas.json`.
- **Manifiesto:** `python3 herramientas/armar_manifiesto.py <carpeta del programa armada>` escribe `manifiesto.json` con la ruta y el MD5 de `TetherLibre.exe`, `LEEME.txt` y todo `scripts/` y `ui/` (una subcarpeta como máximo).
- **Instalador:** `makensis -DORIGEN=<carpeta armada con su manifiesto.json> instalador/TetherLibre.nsi` (makensis 3.09).

## Probar

- **Windows, sin preparar nada:**
  ```
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File prueba\arreglos_10u_t.ps1 -Codigo .
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File prueba\arreglos_10v_t.ps1 -Codigo .
  ```
  Debe terminar en `FALLAS: 0`.
- **Batería completa (Linux):** pwsh 7.4, sing-box para Linux y Playwright; los pasos y la lista de pruebas están en la sección «Probar» de [CLAUDE.md](CLAUDE.md). `prueba/bateria.sh` las corre todas.

## Entregar una versión

1. Cambiar el código y subir `$RevServidor` en `scripts/servidor.ps1` (10u, 10v…). Si cambia la ventana, también `$VersionApp` y la constante del .cs.
2. Correr las pruebas y `python3 herramientas/revisar_privacidad.py` (el repositorio es público).
3. Armar el programa completo, correr `herramientas/armar_manifiesto.py` y copiar a la carpeta `actualizacion\` del programa instalado **solo** los archivos que cambiaron, con su misma ruta, y el `manifiesto.json` de último.
4. En el panel: «Instalar». Windows muestra la lista de archivos y solo se instala si respondes Sí.
5. Commit, etiqueta y subida:
   ```
   git commit -am "Entrega 10v" && git tag 10v && git push origin main --tags
   ```

   En Windows, los pasos 3 y 6 en uno: `powershell -ExecutionPolicy Bypass -File herramientas\armar.ps1 -Instalada <carpeta de TetherLibre> -Copiar` compila la ventana, arma el programa y el .zip y lo deja en `actualizacion\`.
6. Publicarla para que TetherLibre se actualice solo (el panel la ofrece; nada se instala sin aceptar):
   ```
   python3 herramientas/armar_version.py <carpeta armada> <carpeta de salida>
   gh release create 10w TetherLibre-10w.zip --title "TetherLibre 10w" --notes "Qué cambia"
   ```
   La carpeta armada lleva `TetherLibre.exe`, `LEEME.txt`, `scripts/`, `ui/` y su `manifiesto.json`.

Cada versión es una etiqueta de git (desde la 9d). No se guardan carpetas ni zips por entrega, y en `actualizacion\` no se deja nada más que lo que se va a instalar.

## Seguridad, en corto

- El motor solo escucha en 127.0.0.1 y rechaza peticiones sin la clave de sesión, de otro equipo, de páginas web o con un encabezado Host falso.
- La carpeta del programa queda «blindada»: solo los administradores la pueden cambiar, salvo `actualizacion\`. Lo que llega por ahí se instala únicamente si coincide con el MD5 del manifiesto y el usuario lo acepta en un cuadro que otro programa no puede pulsar.
- Cualquier programa de la cuenta del usuario puede leer la clave de sesión y abrir el motor sin aviso de Windows. Por eso el motor no ofrece nada que el usuario no pueda hacer sin permisos de administrador, salvo con confirmación (ver «Frontera de administrador» en [CLAUDE.md](CLAUDE.md)).

- Las versiones nuevas se bajan solo de este repositorio, a una carpeta solo de administradores, y se comprueban con la huella SHA-256 que publica GitHub y con su manifiesto. La consulta no envía datos del PC.

## Licencias

sing-box (GPL-3.0), adb de Android platform-tools (Google, vía scrcpy), Microsoft Edge WebView2 SDK, fuentes Inter y JetBrains Mono (SIL OFL 1.1), datos de países de DB-IP (CC BY 4.0) y mapa de Natural Earth (dominio público). Las licencias van en la carpeta `licencias` del programa.
