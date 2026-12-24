# TetherLibre · servidor local. Corre como administrador; solo escucha en 127.0.0.1.
param(
    [string]$Token = '',
    [string]$Verificador = ''
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

# Abierto por la tarea «TetherLibre Motor» (sin argumentos): la sesión la deja la ventana en sesion.json.
if (-not $Token) {
    try { $j = [IO.File]::ReadAllText((Join-Path $env:LOCALAPPDATA 'TetherLibre\sesion.json')) | ConvertFrom-Json; $Token = [string]$j.token; $Verificador = [string]$j.verificador } catch { }
}
if ($Token -notmatch '^[A-Za-z0-9_-]{43,64}$' -or $Verificador -notmatch '^[A-Za-z0-9_-]{43,64}$') { exit 2 }
$esAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $esAdmin) { exit 3 }
$Host.UI.RawUI.WindowTitle = 'TetherLibre · servidor (no cerrar esta ventana)'

# ======================= Constantes =======================
$Raiz       = Split-Path -Parent $PSScriptRoot
$DirBin     = Join-Path $Raiz 'bin'
$DirUI      = Join-Path $Raiz 'ui'
# Datos, claves y registros: dentro de la carpeta del programa, solo para administradores (hasta la 10s estaban en
# C:\ProgramData\TetherLibre; el arranque los mueve una vez).
$DirPrograma = Join-Path $Raiz 'datos-programa'
$DirAntiguo = Join-Path $env:ProgramData 'TetherLibre'
$DirDatos   = Join-Path $DirPrograma 'datos'
# Versiones publicadas en GitHub (módulo version): de aquí se baja una nueva, a una carpeta solo de administradores.
$RepoGitHub = 'Acceltz/TetherLibre'
$DirVersion = Join-Path $DirPrograma 'version-nueva'
$ArchAnclajeOff = Join-Path $DirDatos 'anclaje-desactivado.txt'
$DirConsumo = Join-Path $DirDatos 'consumo'
$DirLog     = Join-Path $DirPrograma 'registros'
$DirDiag    = Join-Path $Raiz 'diagnostico'
$Version    = '1.14.7'
$VersionApp = '2026.12.24.1'
$RevServidor = '10w'
$RangoTun = @('172.19.0.0/30', 'fdfe:dcba:9876::/126')
$RedesLocales = @('10.0.0.0/8', '172.16.0.0/12', '192.168.0.0/16', '169.254.0.0/16', '224.0.0.0/4', '255.255.255.255/32')
$PuertoUI   = 47800
$PuertoCanal = 10808
$PuertoApi  = 19090
$OrigenUI   = "http://127.0.0.1:$PuertoUI"
$DirCel     = '/data/local/tmp/tetherlibre'
$ExeCel     = 'tetherlibre-sb'
$Paquetes = @{
    'adb'   = @{ nombre = 'adb' }
    'win'   = @{ nombre = 'sing-box para Windows' }
    'arm64' = @{ nombre = 'el motor del celular (ARM64)' }
    'arm'   = @{ nombre = 'el motor del celular (ARM)' }
}
$Discretos = @('windowsupdate.com', 'update.microsoft.com', 'windowsupdate.microsoft.com', 'delivery.mp.microsoft.com',
    'events.data.microsoft.com', 'vortex.data.microsoft.com', 'settings-win.data.microsoft.com')
$ServidoresDns = @{
    'cloudflare' = @{ ip = '1.1.1.1'; nombre = 'cloudflare-dns.com' }
    'google'     = @{ ip = '8.8.8.8'; nombre = 'dns.google' }
    'quad9'      = @{ ip = '9.9.9.9'; nombre = 'dns.quad9.net' }
}
$Utf8 = New-Object Text.UTF8Encoding $false
$DominiosNcsi = @('www.msftconnecttest.com', 'msftconnecttest.com', 'www.msftncsi.com')
$PuertoNcsi = 0
$AdbExe = Join-Path $DirBin 'platform-tools\adb.exe'
$SbExe  = Join-Path $DirBin 'windows\sing-box.exe'

# ======================= Estado =======================
$ArchActividad = Join-Path $DirDatos 'actividad.json'
$ArchPings = Join-Path $DirDatos 'pings.json'
$HistPings = @{}
$PingsPropios = New-Object Collections.ArrayList
$NombresTorrent = '^(qbittorrent|utorrent|bittorrent|transmission(-qt)?|deluge|tixati|shiru|biglybt|picotorrent|webtorrent|frostwire|vuze|azureus)\.exe$'
$RedesLan = @('10.0.0.0/8', '172.16.0.0/12', '192.168.0.0/16', '169.254.0.0/16', '224.0.0.0/4', 'fc00::/7', 'fe80::/10', 'ff00::/8')
$GrupoTorrent = 'TetherLibre torrents'
$ArchGeo = Join-Path $DirDatos 'geo\dbip-country-lite.csv.gz'
$Geo = [hashtable]::Synchronized(@{ hilo = $null; intento = [datetime]::MinValue; error = '' })
$Novedad = [hashtable]::Synchronized(@{ hilo = $null; estado = ''; x = $null; error = ''; prox = [datetime]::MinValue; t = '' })   # módulo version
$Actividad = @{ tramos = (New-Object Collections.ArrayList); brechas = (New-Object Collections.ArrayList); nuevo = $true; ultimo = $null; hilo = $null
                intento = [datetime]::MinValue; res = [hashtable]::Synchronized(@{}) }
$S    = @{ anclajeT = [datetime]::MinValue; fase = 'detenido'; mensaje = 'Datos del celular apagados'; quiere = $false; serial = $null; arq = $null; cel = @{}
           desde = $null; cambio = (Get-Date); reintento = (Get-Date); proxInfo = (Get-Date); prefijo = @() }
$Proc = @{ cel = $null; pc = $null; push = $null; modo = $null; inicioPc = [datetime]::MinValue }
$Ses  = @{ usuario = $null; clave = $null; api = $null }
$T    = @{ ultU = $null; ultD = $null; ultT = (Get-Date); sesU = 0.0; sesD = 0.0; celU = 0.0; celD = 0.0; guardar = (Get-Date).AddSeconds(30) }
$E    = @{ ultimoError = ''; diag = [datetime]::MinValue; conns = @{}; snap = @(); serie = (New-Object Collections.ArrayList); salir = $false; expuesto = $null; expT = [datetime]::MinValue
           red = ''; redT = [datetime]::MinValue; monitorEspera = [datetime]::MinValue; adbListo = $false; adbPrevio = $false; rutaExacta = $false; tunFallos = 0; wintunLimpio = $false; wintun = @(); medicion = ''; listasT = $null; apiLista = $false; apiFallos = 0; apiVista = $false; quiereGuardado = $false; apiProx = [datetime]::MinValue; redAppsPend = $false; ventanaLogT = [datetime]::MinValue; adbReiniciando = $false; usbBloqueando = $false; usbSolo = $false; usbError = ''; usbEspera = [datetime]::MinValue; bloqueoTun = [datetime]::MinValue; tunMsg = ''
           serieApps = (New-Object Collections.ArrayList); connProto = @{}; connApp = @{}; tablaPuertos = @{}; nombresPid = @{}; tablaPuertosT = [datetime]::MinValue
           ultimoContacto = [DateTime]::UtcNow.AddSeconds(60); pendientes = @(); actError = ''; confirmacion = $null; cargando = 0; relanzar = $false; reabrir = $false }
$Datos = @{ sesion = @{}; dia = $null }
# Módulos cargados (sección «Módulos») y los que no se pudieron cargar, con el motivo.
$Modulos = [ordered]@{}; $ModulosFallidos = [ordered]@{}; $ModuloCargando = ''
# Tipos de archivo que sirve el panel (ui\ y sus subcarpetas).
$TiposUI = @{ '.html' = 'text/html; charset=utf-8'; '.js' = 'text/javascript; charset=utf-8'; '.css' = 'text/css; charset=utf-8'; '.svg' = 'image/svg+xml'; '.png' = 'image/png' }
$ListasTunel = @('bloqueos', 'sin-celular', 'juegos', 'torrents')   # archivos lista-*.json que sing-box relee solo (Escribir-Listas)
$E.bloqueoLimite = @{}; $E.serieSal = New-Object Collections.ArrayList; $E.alertas = New-Object Collections.ArrayList; $E.alertaId = 0; $E.avisosLimite = @{}; $E.malVistos = @{}; $E.wifiAbierta = @{}
$AppsConocidas = @{}
# Historial: los días anteriores se leen en segundo plano y quedan sumados por periodo; resumen.json guarda los totales de cada día.
$ArchResumen = Join-Path $DirConsumo 'resumen.json'
$Resumen = @{}
$Historial = [hashtable]::Synchronized(@{ listo = [hashtable]::Synchronized(@{}); resumenNuevo = [hashtable]::Synchronized(@{})
    orden = (New-Object Collections.ArrayList); cola = (New-Object Collections.ArrayList); hilo = $null; actual = $null
    fechas = @(); fechasT = [datetime]::MinValue; combinado = @{}; juntando = $null; ilegibles = [hashtable]::Synchronized(@{}) })
$Seg  = @{ rechazos = 0; fallos = (New-Object Collections.ArrayList); avisos = (New-Object Collections.ArrayList); bloqueo = [datetime]::MinValue; carpeta = 'sin revisar'; integridad = 'sin revisar'; ultimo = '' }
$Eventos = New-Object Collections.ArrayList
# Registro completo: cada evento se guarda en registros\eventos.log (al pasar de 4 MB pasa a eventos-anterior.log) y la
# vista Registro lee de aquí, no solo lo de esta sesión.
$RegHist = New-Object Collections.ArrayList
$MaxRegHist = 30000
$CacheHuellas = @{}
$Revision = [hashtable]::Synchronized(@{ resultado = $null; hilo = $null; estado = 'sin revisar'; prox = (Get-Date).AddSeconds(90); malIp = @{}; malDom = @{}; malRed = @{}; seguros = @{} })
$Protegidos = @('system', 'idle', 'registry', 'smss', 'csrss', 'wininit', 'winlogon', 'services', 'lsass', 'lsaiso', 'svchost', 'explorer', 'dwm', 'fontdrvhost', 'sing-box',
    'powershell', 'pwsh', 'tetherlibre', 'adb', 'msedgewebview2', 'msmpeng', 'conhost', 'sihost', 'taskhostw', 'ctfmon', 'searchhost', 'startmenuexperiencehost', 'runtimebroker', 'spoolsv')
# Puertos conocidos: qué son y qué conviene hacer. Lo que no está aquí se muestra sin descripción.
$PuertosConocidos = @{
    'TCP|135'  = @('RPC de Windows (lo usan servicios internos)', 'normal', 'El cortafuegos lo cierra para internet; no lo abras en el router.')
    'TCP|139'  = @('NetBIOS: compartir archivos e impresoras (antiguo)', 'revisar', 'Si no compartes carpetas en la red de la casa, puedes apagar «Uso compartido de archivos e impresoras».')
    'TCP|445'  = @('SMB: compartir archivos e impresoras de Windows', 'revisar', 'Si no compartes carpetas en la red de la casa, apaga «Uso compartido de archivos e impresoras»; nunca lo abras en el router.')
    'UDP|137'  = @('NetBIOS: nombres de equipos en la red local', 'normal', 'Solo responde en la red local.')
    'UDP|138'  = @('NetBIOS: avisos en la red local', 'normal', 'Solo responde en la red local.')
    'UDP|5353' = @('mDNS: descubrir equipos de la casa (impresoras, Chromecast)', 'normal', 'Solo la red local.')
    'UDP|5355' = @('LLMNR: nombres de equipos en la red local', 'normal', 'Solo la red local.')
    'UDP|1900' = @('SSDP/UPnP: descubrir dispositivos de la casa', 'normal', 'Solo la red local.')
    'UDP|3702' = @('WS-Discovery: descubrir impresoras y equipos', 'normal', 'Solo la red local.')
    'TCP|2869' = @('UPnP de Windows (dispositivos de la casa)', 'normal', 'Solo la red local.')
    'TCP|5357' = @('WSD: impresoras y escáneres en red', 'normal', 'Solo la red local.')
    'TCP|5040' = @('Servicio de plataforma de dispositivos conectados de Windows', 'normal', 'Servicio de Windows.')
    'TCP|7680' = @('Optimización de distribución de Windows Update (comparte actualizaciones entre equipos)', 'revisar', 'Puedes limitarla a la red local o apagarla en Windows Update > Opciones avanzadas > Optimización de distribución.')
    'TCP|3389' = @('Escritorio remoto', 'riesgo', 'Si no te conectas a este PC a distancia, apaga Escritorio remoto en Configuración > Sistema.')
    'TCP|5985' = @('Administración remota de Windows (WinRM)', 'riesgo', 'Si no lo usas, apágalo.')
    'TCP|22'   = @('SSH: acceso remoto por consola', 'riesgo', 'Si no lo usas, apaga el servidor OpenSSH.')
    'TCP|57621' = @('Spotify: escucha en la red local para Spotify Connect', 'normal', 'Solo la red local.')
    'UDP|57621' = @('Spotify: busca dispositivos en la red local', 'normal', 'Solo la red local.')
    'TCP|27036' = @('Steam: juego en casa y transferencias en la red local', 'normal', 'Solo la red local.')
    'UDP|27036' = @('Steam: busca otros equipos con Steam en la red local', 'normal', 'Solo la red local.')
    'UDP|500'  = @('IPsec/IKE de Windows (conexiones VPN)', 'normal', 'Servicio de Windows para VPN.')
    'UDP|4500' = @('IPsec/IKE de Windows (conexiones VPN detrás de un router)', 'normal', 'Servicio de Windows para VPN.')
    'UDP|6771' = @('Torrent: busca otros usuarios en la red local', 'normal', 'Solo la red local; normal mientras el programa de torrent está abierto.')
}
$RangoDinamico = $null
$CelApps = [hashtable]::Synchronized(@{ activo = $false; serial = ''; base = $null; nombres = $null; lista = @(); t = ''; error = '' })
# Prioridad del juego (regulador entre sing-box y el canal USB).
$Prio = [hashtable]::Synchronized(@{ puente = $null; juego = $null; nombre = $null; ipJuego = $null; visto = $null; activoDesde = $null; limD = 0; limU = 0; usoD = 0; usoU = 0
    base = $null; actual = $null; recortes = 0; cambioT = $null; cuentaT = $null; cuentaD = 0; cuentaU = 0; error = ''; errorTipo = ''; ahorro = ''; ahorroPuesto = $false
    ahorroFalla = $false; prueba = $null; pruebaOk = $null; pruebaError = ''; capGuardada = $null; ahorroT = $null; fallo = ''; altas = (New-Object Collections.ArrayList); pausa = 0; pausaT = $null
    partidaDesde = $null; partidaJuego = $null; partidaPrio = $false; regT = $null; pp = (New-Object Collections.ArrayList) })
$ArchPartidas = Join-Path $DirDiag 'partidas.csv'
# Dos redes (celular + Wi-Fi o cable): el juego va por la más estable y las demás apps por la otra.
$Red2 = [hashtable]::Synchronized(@{ iface = $null; red = ''; tipo = ''; activa = $false; activaDesde = $null; tagWifiM = 'wifi'; juego = 'celular'; masivo = 'celular'; descarga = 'wifi'; elegida = $false; veces = 0
    cambioT = [datetime]::MinValue; evalT = [datetime]::MinValue; reconfT = [datetime]::MinValue; failover = $false; medir = $false; hilo = $null; aplicado = @{}
    metricas = @{}; capWifi = @{ d = 0; u = 0 }; error = ''
    muestras = [hashtable]::Synchronized(@{ celular = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); wifi = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)) }) })
$ArchResumenPartidas = Join-Path $DirDiag 'partidas-resumen.csv'
$ArchAhorro = Join-Path $DirDatos 'ahorro-celular.txt'
# Iconos de los juegos (de su .exe) para la lista de partidas.
$DirIconos = Join-Path $DirDatos 'iconos'
# Puertos de las entradas de «Medir velocidad» (celular y Wi-Fi) del túnel actual.
$PuertosMedir = [hashtable]::Synchronized(@{})
# «Medir velocidad» (módulo velocidad): la medición en curso o la última.
$Velocidad = [hashtable]::Synchronized(@{ estado = 'sin medir'; hilo = $null })
# Programas que no se toman como juego aunque estén al frente con tráfico UDP.
$NoJuegos = @('chrome.exe', 'msedge.exe', 'firefox.exe', 'brave.exe', 'opera.exe', 'opera_gx.exe', 'vivaldi.exe', 'discord.exe', 'whatsapp.exe', 'telegram.exe',
    'teams.exe', 'ms-teams.exe', 'zoom.exe', 'skype.exe', 'spotify.exe', 'steam.exe', 'steamwebhelper.exe', 'epicgameslauncher.exe', 'onedrive.exe', 'obs64.exe')
# Consultas cuya respuesta espera a un hilo (cortafuegos, archivos grandes): el bucle la manda cuando el hilo termina.
$Diferidas = New-Object Collections.ArrayList
$PlazoDiferidas = 120
# Lo que detuvo al motor más de medio segundo (paso del bucle o consulta): va al diagnóstico como «lentos».
$Lentos = @{}
# Captura de paquetes con pktmon: la maneja el módulo captura; el arranque apaga una que haya quedado encendida.
$Pktmon = "$env:SystemRoot\System32\pktmon.exe"
$Captura = [hashtable]::Synchronized(@{ estado = 'apagada'; desde = $null; etl = (Join-Path $DirPrograma 'captura.etl'); error = ''; ultimo = ''; hilo = $null })
$DirCapturas = Join-Path $Raiz 'capturas'

# ======================= Utilidades =======================
function Escribir-Texto([string]$ruta, [string]$texto) {
    # Se escribe en un archivo temporal y se reemplaza de una vez: si el equipo se apaga a mitad, el archivo anterior queda entero.
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($ruta))
    $tmp = "$ruta.tmp"
    [IO.File]::WriteAllText($tmp, $texto, $Utf8)
    try {
        if ([IO.File]::Exists($ruta)) { [IO.File]::Replace($tmp, $ruta, $null) } else { [IO.File]::Move($tmp, $ruta) }
    } catch {
        [IO.File]::WriteAllText($ruta, $texto, $Utf8)
        try { [IO.File]::Delete($tmp) } catch { }
    }
}

function Leer-Json([string]$ruta) {
    if (-not (Test-Path $ruta)) { return $null }
    try { return ([IO.File]::ReadAllText($ruta, $Utf8) | ConvertFrom-Json) } catch { return $null }
}

function Apartar-Ilegible([string]$ruta) {
    # Un archivo de datos que existe pero no se puede leer (p. ej. corte de luz a media escritura) se deja aparte, nunca se pisa.
    $otro = Join-Path (Split-Path -Parent $ruta) ([IO.Path]::GetFileNameWithoutExtension($ruta) + ".no-legible-$((Get-Date).ToString('HHmmss')).txt")
    try { Move-Item -LiteralPath $ruta -Destination $otro -Force; Evento 'aviso' "$(Split-Path -Leaf $ruta) no se pudo leer: quedó aparte como $(Split-Path -Leaf $otro)." }
    catch { Evento 'error' "$(Split-Path -Leaf $ruta) no se pudo leer ni apartar: $($_.Exception.Message)" }
}

function A-Tabla($o) {
    # Convierte lo que devuelve ConvertFrom-Json en tablas y listas de PowerShell.
    if ($null -eq $o) { return $null }
    if ($o -is [Management.Automation.PSCustomObject]) {
        $t = @{}
        foreach ($p in $o.PSObject.Properties) { $t[$p.Name] = A-Tabla $p.Value }
        return $t
    }
    if ($o -is [Array]) { return , @($o | ForEach-Object { A-Tabla $_ }) }
    return $o
}

function Aleatorio([int]$n = 32) {
    $b = New-Object byte[] $n
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($b); $rng.Dispose()
    return [Convert]::ToBase64String($b).TrimEnd('=').Replace('+', '-').Replace('/', '_')
}

function Iguales([string]$a, [string]$b) {
    # Comparación en tiempo constante (no revela cuántas letras acertó un atacante).
    if ($null -eq $a -or $null -eq $b -or $a.Length -ne $b.Length) { return $false }
    $d = 0
    for ($i = 0; $i -lt $a.Length; $i++) { $d = $d -bor ([int][char]$a[$i] -bxor [int][char]$b[$i]) }
    return ($d -eq 0)
}

function Sha256([string]$ruta) { return (Get-FileHash -Path $ruta -Algorithm SHA256).Hash.ToLower() }
# Huellas ya calculadas en esta sesión: un archivo de 80 MB no se vuelve a leer completo si no cambió su tamaño ni su fecha.
# Solo se usa con la carpeta blindada (únicamente un administrador podría cambiar el archivo y su fecha).
function Huella-Cache([string]$ruta, [string]$alg) {
    $i = New-Object IO.FileInfo $ruta
    if (-not $i.Exists) { return '' }
    $k = "$alg|$($i.FullName)"; $m = "$($i.Length)|$($i.LastWriteTimeUtc.Ticks)"
    $c = $CacheHuellas[$k]
    if ($c -and $c.m -eq $m -and $Seg.carpeta -eq 'blindada') { return $c.h }
    $h = (Get-FileHash -LiteralPath $ruta -Algorithm $alg).Hash.ToLower()
    $CacheHuellas[$k] = @{ m = $m; h = $h }
    return $h
}

function Evento([string]$tipo, [string]$msg) {
    $e = [ordered]@{ t = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss'); tipo = $tipo; msg = $msg }
    [void]$Eventos.Add($e)
    while ($Eventos.Count -gt 400) { $Eventos.RemoveAt(0) }
    [void]$RegHist.Add($e)
    if ($RegHist.Count -gt $MaxRegHist + 1000) { $RegHist.RemoveRange(0, $RegHist.Count - $MaxRegHist) }
    try { [IO.File]::AppendAllText((Join-Path $DirLog 'eventos.log'), "$($e.t)`t$tipo`t$($msg -replace '[\r\n\t]+', ' ')`r`n", $Utf8) } catch { }
    $color = @{ info = 'Gray'; aviso = 'Yellow'; error = 'Red'; seguridad = 'Magenta' }[$tipo]
    Write-Host ("{0}  {1,-9} {2}" -f (Get-Date -Format 'HH:mm:ss'), $tipo, $msg) -ForegroundColor $color
    if ($tipo -eq 'seguridad') {
        $Seg.ultimo = $msg
        try { [IO.File]::AppendAllText((Join-Path $DirLog 'seguridad.log'), "$($e.t)`t$msg`r`n", $Utf8) } catch { }
    }
}

function Cargar-Registro {
    # Al arrancar: eventos de sesiones anteriores (y, la primera vez, el registro de seguridad de versiones viejas).
    $act = Join-Path $DirLog 'eventos.log'; $ant = Join-Path $DirLog 'eventos-anterior.log'
    try { if ((Test-Path $act) -and (Get-Item $act).Length -gt 4MB) { Move-Item -LiteralPath $act -Destination $ant -Force } } catch { }
    $l = New-Object Collections.ArrayList
    if (-not (Test-Path $act) -and -not (Test-Path $ant)) {
        $sg = Join-Path $DirLog 'seguridad.log'
        if (Test-Path $sg) {
            # Se copian una sola vez a eventos.log para que queden en el registro completo.
            $txt = New-Object Text.StringBuilder
            foreach ($x in [IO.File]::ReadAllLines($sg, $Utf8)) { $c = $x -split "`t", 2; if ($c.Count -eq 2) { [void]$txt.Append("$($c[0])`tseguridad`t$($c[1])`r`n") } }
            try { [IO.File]::WriteAllText($act, $txt.ToString(), $Utf8) } catch { }
        }
    }
    foreach ($f in @($ant, $act)) {
        if (-not (Test-Path $f)) { continue }
        foreach ($x in [IO.File]::ReadAllLines($f, $Utf8)) { $c = $x -split "`t", 3; if ($c.Count -eq 3) { [void]$l.Add([ordered]@{ t = $c[0]; tipo = $c[1]; msg = $c[2] }) } }
    }
    if ($l.Count -gt $MaxRegHist) { $l.RemoveRange(0, $l.Count - $MaxRegHist) }
    $RegHist.InsertRange(0, $l)
}
function Lista-Registro([string]$tipo, [string]$q, [int]$desde, [int]$n) {
    # Del más reciente al más antiguo, en páginas.
    $r = New-Object Collections.ArrayList; $vistos = 0; $tot = 0
    for ($i = $RegHist.Count - 1; $i -ge 0; $i--) {
        $e = $RegHist[$i]
        if ($tipo -and $e.tipo -ne $tipo) { continue }
        if ($q -and ([string]$e.msg).IndexOf($q, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
        $tot++
        if ($tot -le $desde) { continue }
        if ($r.Count -lt $n) { [void]$r.Add($e) }
    }
    $primero = if ($RegHist.Count) { $RegHist[0].t } else { '' }
    return [ordered]@{ lista = $r.ToArray(); total = $tot; desde = $desde; primero = $primero }
}

function Fase([string]$f, [string]$m) {
    if ($S.fase -ne $f) { $S.cambio = Get-Date }
    $S.fase = $f; $S.mensaje = $m
}

function Citar([string]$a) {
    if ($a -eq '') { return '""' }
    if ($a -notmatch '[\s"]') { return $a }
    return '"' + ($a -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"'
}

# Grupo de procesos de Windows: si el motor se cierra de cualquier forma (también con «Finalizar tarea»), Windows
# cierra con él sing-box y los adb que abrió.
$TrabajoListo = $false
try {
    Add-Type -ErrorAction Stop -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class TrabajoTL {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateJobObject(IntPtr a, string n);
    [DllImport("kernel32.dll")] static extern bool SetInformationJobObject(IntPtr j, int c, IntPtr i, uint l);
    [DllImport("kernel32.dll")] static extern bool AssignProcessToJobObject(IntPtr j, IntPtr p);
    [DllImport("kernel32.dll")] static extern bool GenerateConsoleCtrlEvent(uint evento, uint grupo);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll")] static extern bool SetHandleInformation(IntPtr h, uint mascara, uint banderas);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool CreateProcess(string app, System.Text.StringBuilder linea, IntPtr pa, IntPtr ta, bool heredar, uint banderas, IntPtr entorno, string carpeta, ref Inicio si, out Info pi);
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Inicio { public int cb; public string r, escritorio, titulo; public int x, y, ancho, alto, cx, cy, relleno, banderas; public short ventana, r2; public IntPtr r3, entrada, salida, error; }
    [StructLayout(LayoutKind.Sequential)] struct Info { public IntPtr proceso, hilo; public int pid, tid; }
    // sing-box queda en su propio grupo (CREATE_NEW_PROCESS_GROUP) de la consola del motor, con su salida en archivos: así
    // Parar le manda Ctrl+Break solo a él y cierra el adaptador como corresponde (matarlo deja el controlador a medias).
    public static int Lanzar(string exe, string args, string carpeta, string salida, string errores) {
        using (var o = new System.IO.FileStream(salida, System.IO.FileMode.Create, System.IO.FileAccess.Write, System.IO.FileShare.ReadWrite))
        using (var e = new System.IO.FileStream(errores, System.IO.FileMode.Create, System.IO.FileAccess.Write, System.IO.FileShare.ReadWrite)) {
            IntPtr ho = o.SafeFileHandle.DangerousGetHandle(), he = e.SafeFileHandle.DangerousGetHandle();
            SetHandleInformation(ho, 1, 1); SetHandleInformation(he, 1, 1);
            var si = new Inicio(); si.cb = Marshal.SizeOf(typeof(Inicio)); si.banderas = 0x100; si.salida = ho; si.error = he;
            Info pi;
            if (!CreateProcess(exe, new System.Text.StringBuilder("\"" + exe + "\" " + args), IntPtr.Zero, IntPtr.Zero, true, 0x200, IntPtr.Zero, carpeta, ref si, out pi))
                throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
            CloseHandle(pi.hilo); CloseHandle(pi.proceso);
            return pi.pid;
        }
    }
    public static bool Parar(int pid) { return GenerateConsoleCtrlEvent(1, (uint)pid); }
    [StructLayout(LayoutKind.Sequential)] struct Basico { public long a; public long b; public uint Banderas; public UIntPtr c; public UIntPtr d; public uint e; public UIntPtr f; public uint g; public uint h; }
    [StructLayout(LayoutKind.Sequential)] struct Contadores { public ulong a, b, c, d, e, f; }
    [StructLayout(LayoutKind.Sequential)] struct Extendido { public Basico B; public Contadores C; public UIntPtr m1, m2, m3, m4; }
    static IntPtr grupo = IntPtr.Zero;
    public static bool Unir(IntPtr proceso) {
        if (grupo == IntPtr.Zero) {
            IntPtr g = CreateJobObject(IntPtr.Zero, null);
            if (g == IntPtr.Zero) return false;
            Extendido x = new Extendido(); x.B.Banderas = 0x2000;
            int n = Marshal.SizeOf(typeof(Extendido)); IntPtr m = Marshal.AllocHGlobal(n);
            try { Marshal.StructureToPtr(x, m, false); if (!SetInformationJobObject(g, 9, m, (uint)n)) return false; } finally { Marshal.FreeHGlobal(m); }
            grupo = g;
        }
        return AssignProcessToJobObject(grupo, proceso);
    }
}
'@
    $TrabajoListo = $true
} catch { }
function Unir-Grupo($p) { if ($TrabajoListo -and $p) { try { [void][TrabajoTL]::Unir($p.Handle) } catch { } } }

function Ejecutar([string]$exe, [string[]]$argumentos, [int]$ms = 8000) {
    # Proceso corto con límite de tiempo; nunca se queda colgado esperando a adb.
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $exe
    $psi.Arguments = (@($argumentos) | ForEach-Object { Citar $_ }) -join ' '
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $p = [Diagnostics.Process]::Start($psi)
    $o = $p.StandardOutput.ReadToEndAsync(); $e = $p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit($ms)) { try { $p.Kill() } catch { }; return @{ codigo = -1; texto = 'tiempo agotado' } }
    $txt = ''
    if ($o.Wait(1500)) { $txt += $o.Result }
    if ($e.Wait(500)) { $txt += $e.Result }
    return @{ codigo = $p.ExitCode; texto = $txt }
}

function Adb([string[]]$a, [int]$ms = 8000) {
    # Mientras adb se reinicia ninguna orden lo usa: un cliente nuevo lo volvería a abrir a medias.
    if ($E.adbReiniciando) { return @{ codigo = -1; texto = 'adb se está reiniciando' } }
    return Ejecutar $AdbExe (@($S.prefijo) + @($a)) $ms
}

function Ultimas([string]$archivo, [int]$n = 4) {
    try {
        $r = Join-Path $DirLog $archivo
        if (Test-Path $r) { return ((Get-Content $r -Tail $n -ErrorAction Stop) -join ' | ') }
    } catch { }
    return ''
}

# ======================= Blindaje de la carpeta =======================
function En-OneDrive([string]$ruta) {
    foreach ($v in @($env:OneDrive, $env:OneDriveConsumer, $env:OneDriveCommercial)) {
        if ($v -and $ruta.StartsWith($v.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return ($ruta -match '\\OneDrive( - [^\\]+)?\\')
}

function Aplicar-Permisos([string]$dir, [bool]$lecturaUsuarios, [string[]]$sinRecorrer = @()) {
    # Carpeta protegida: dueño Administradores; control total para Administradores y SYSTEM; lectura opcional para Usuarios.
    # Las subcarpetas y archivos vuelven a heredar de ella.
    # $sinRecorrer: subcarpetas que el usuario puede escribir (actualizacion). icacls /T sigue los enlaces, y entre la
    # revisión de enlaces y este paso alguien podría meter uno ahí y llevar los permisos a otra carpeta: a esas se les
    # cambian los permisos solo a ellas, sin entrar.
    $adm = New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-544'
    $sys = New-Object Security.Principal.SecurityIdentifier 'S-1-5-18'
    $usr = New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-545'
    $hereda = [Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
    $hijos = @(Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue)
    $recorrer = @($hijos | Where-Object { $sinRecorrer -notcontains $_.Name } | ForEach-Object { $_.FullName })
    $aparte = @($hijos | Where-Object { $sinRecorrer -contains $_.Name } | ForEach-Object { $_.FullName })
    & icacls.exe $dir /setowner '*S-1-5-32-544' /C /Q | Out-Null
    foreach ($h in $recorrer) { & icacls.exe $h /setowner '*S-1-5-32-544' /T /C /Q | Out-Null }
    # Quien puede escribir en ella también podría volverla un enlace: en ese caso no se toca.
    $aparte = @($aparte | Where-Object { -not ((Get-Item -LiteralPath $_ -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) })
    foreach ($h in $aparte) { & icacls.exe $h /setowner '*S-1-5-32-544' /C /Q | Out-Null }
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($sid in @($adm, $sys)) { $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($sid, 'FullControl', $hereda, 'None', 'Allow'))) }
    if ($lecturaUsuarios) { $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($usr, 'ReadAndExecute', $hereda, 'None', 'Allow'))) }
    [IO.Directory]::SetAccessControl($dir, $acl)
    foreach ($h in $recorrer) { & icacls.exe $h /reset /T /C /Q | Out-Null }
    foreach ($h in $aparte) { & icacls.exe $h /reset /C /Q | Out-Null }
}

function Se-Puede-Escribir([string]$dir) {
    $f = Join-Path $dir ('.prueba-' + [guid]::NewGuid().ToString('N'))
    try { [IO.File]::WriteAllText($f, 'ok'); [IO.File]::Delete($f); return $true } catch { return $false }
}

function Proteger-Carpetas {
    # Datos, claves y registros: en datos-programa, solo para administradores (aunque alguien haya creado la carpeta antes).
    foreach ($d in @($DirPrograma, $DirDatos, $DirConsumo, $DirLog)) { [void][IO.Directory]::CreateDirectory($d) }
    # Una carpeta de datos que es un enlace (alguien la creó antes) no se protege: los permisos irían a otro lado.
    if ((Get-Item -LiteralPath $DirPrograma -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { Evento 'seguridad' "$DirPrograma es un enlace: no se protege y TetherLibre pedirá permiso de Windows al abrir."; return }
    $datosOk = $false
    try { Aplicar-Permisos $DirPrograma $false; $datosOk = (Se-Puede-Escribir $DirDatos) -and (Se-Puede-Escribir $DirConsumo) -and (Se-Puede-Escribir $DirLog) } catch { }
    if (-not $datosOk) {
        & icacls.exe $DirPrograma /reset /T /C /Q | Out-Null
        if ((Se-Puede-Escribir $DirDatos) -and (Se-Puede-Escribir $DirConsumo)) {
            Evento 'seguridad' "No se pudo restringir $DirPrograma; quedó con los permisos normales de Windows."
        } else {
            throw "TetherLibre no puede escribir en $DirPrograma. Revisa si un antivirus lo está bloqueando."
        }
    }
    # Carpeta del programa: solo lectura para los usuarios, salvo si está en OneDrive o en una unidad sin permisos.
    if (En-OneDrive $Raiz) {
        $Seg.carpeta = 'sin blindar (está en OneDrive)'
        Evento 'seguridad' 'TetherLibre está dentro de OneDrive: muévelo a una carpeta local, por ejemplo C:\TetherLibre, para blindarlo.'
        return
    }
    $formato = ''
    try { $formato = (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($Raiz))).DriveFormat } catch { }
    if ($formato -ne 'NTFS') {
        $Seg.carpeta = "sin blindar (unidad $formato)"
        Evento 'seguridad' "La carpeta está en una unidad $formato, que no admite permisos: muévela a una unidad NTFS para blindarla."
        return
    }
    $raizUnidad = ([IO.Path]::GetPathRoot($Raiz)).TrimEnd('\') -eq $Raiz.TrimEnd('\')
    $propios = @('TetherLibre.exe', 'TetherLibre.anterior.exe', 'scripts', 'ui', 'bin', 'licencias', 'runtimes', 'LEEME.txt', 'diagnostico', 'capturas', 'actualizacion', 'manifiesto.json', 'datos-programa',
        'Microsoft.Web.WebView2.Core.dll', 'Microsoft.Web.WebView2.WinForms.dll', 'WebView2Loader.dll', 'Desinstalar.exe')
    $ajenos = @(Get-ChildItem -LiteralPath $Raiz -Force -ErrorAction SilentlyContinue | Where-Object { $propios -notcontains $_.Name })
    $enlaces = @(Get-ChildItem -LiteralPath $Raiz -Recurse -Force -Attributes ReparsePoint -ErrorAction SilentlyContinue)
    if ($raizUnidad -or $ajenos.Count -gt 0 -or $enlaces.Count -gt 0) {
        $Seg.carpeta = 'sin blindar (la carpeta tiene otros archivos)'
        Evento 'seguridad' "No se blinda $Raiz porque tiene archivos que no son de TetherLibre: ponlo en una carpeta propia, por ejemplo C:\TetherLibre."
        return
    }
    try { Aplicar-Permisos $Raiz $true @('actualizacion') } catch { }
    # Lo anterior deja todo heredando lectura para Usuarios: los datos vuelven a ser solo de administradores.
    try { Aplicar-Permisos $DirPrograma $false } catch { }
    $Seg.carpeta = if ((Revisar-Carpeta) -and (Se-Puede-Escribir $Raiz)) { 'blindada' } else { 'con permisos de escritura ajenos' }
    if ($Seg.carpeta -ne 'blindada') { Evento 'seguridad' 'No se pudo blindar la carpeta del programa: otros usuarios podrían modificarla.' }
}

function Revisar-Carpeta {
    $permitidos = @('S-1-5-32-544', 'S-1-5-18')
    $escritura = [int][Security.AccessControl.FileSystemRights]'Write, Delete, ChangePermissions, TakeOwnership, DeleteSubdirectoriesAndFiles' -bor 0x10000000 -bor 0x40000000
    foreach ($ruta in @($Raiz, (Join-Path $Raiz 'scripts'), $DirUI, $DirBin, $DirPrograma, $DirDatos)) {
        if (-not (Test-Path $ruta)) { continue }
        # Una carpeta que es un enlace (junction) sigue siendo de quien la creó, aunque el destino esté protegido.
        if ((Get-Item -LiteralPath $ruta -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { return $false }
        $acl = Get-Acl $ruta
        $duenio = $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value
        if ($permitidos -notcontains $duenio) { return $false }
        foreach ($r in $acl.Access) {
            if ($r.AccessControlType -ne 'Allow') { continue }
            $sid = try { $r.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value } catch { '' }
            if ($permitidos -contains $sid) { continue }
            if (([int]$r.FileSystemRights -band $escritura) -ne 0) { return $false }
        }
    }
    return $true
}

# ======================= Huellas de integridad =======================
$ArchHuellas = Join-Path $DirBin 'huellas.json'
function Huellas { $t = A-Tabla (Leer-Json $ArchHuellas); if (-not $t) { $t = @{} }; return $t }
function Archivos-Paquete([string]$clave) {
    switch ($clave) {
        'adb' { return @(Get-ChildItem -Path (Join-Path $DirBin 'platform-tools') -File -Recurse -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }) }
        'win' { return @($SbExe) }
        default { return @(Join-Path $DirBin "android-$clave\sing-box") }
    }
}

function Verificar-Paquete([string]$clave) {
    $t = Huellas
    if (-not $t.ContainsKey($clave)) { return $false }
    $lista = $t[$clave]
    $archivos = Archivos-Paquete $clave
    if (@($archivos).Count -eq 0 -or @($archivos).Count -ne @($lista.Keys).Count) { return $false }
    foreach ($f in $archivos) {
        if (-not (Test-Path $f)) { return $false }
        $rel = $f.Substring($DirBin.Length + 1).Replace('/', '\')
        if (-not $lista.ContainsKey($rel) -or -not (Iguales (Huella-Cache $f 'SHA256') $lista[$rel])) {
            Evento 'seguridad' "El archivo $rel no coincide con su huella original: no se ejecuta."
            $Seg.integridad = "alterado: $rel"
            return $false
        }
    }
    return $true
}

# ======================= Programas incluidos =======================
function Asegurar-Paquete([string]$clave) {
    if (Verificar-Paquete $clave) { return $true }
    if ($Seg.integridad -eq 'sin revisar' -or $Seg.integridad -eq 'verificada') { $Seg.integridad = "falta o cambió $($Paquetes[$clave].nombre)" }
    $S.quiere = $false
    throw "Falta o cambió $($Paquetes[$clave].nombre). Vuelve a descomprimir TetherLibre desde el zip original."
}

# ======================= Celular =======================
function Guardar-IdentidadAdb {
    # La llave con la que el celular reconoce a este PC vive en el perfil del usuario (.android) y tiene una copia
    # protegida en datos-programa: si falta en el perfil se repone, así reinstalar TetherLibre no pide autorizar de nuevo.
    $perfil = Join-Path $env:USERPROFILE '.android'
    $copia = Join-Path $DirPrograma 'adb'
    [void][IO.Directory]::CreateDirectory($copia)
    foreach ($n in @('adbkey', 'adbkey.pub')) {
        $p = Join-Path $perfil $n; $c = Join-Path $copia $n
        if (-not (Test-Path $p) -and (Test-Path $c)) {
            [void][IO.Directory]::CreateDirectory($perfil)
            Copy-Item $c $p -Force
            if ($n -eq 'adbkey') { Evento 'info' 'Se repuso la identidad de adb que ya autorizaste en el celular.' }
        } elseif ((Test-Path $p) -and (-not (Test-Path $c) -or -not (Iguales (Sha256 $p) (Sha256 $c)))) {
            Copy-Item $p $c -Force
        }
    }
}

function Iniciar-ServidorAdb {
    if ($E.adbListo) { return }
    Guardar-IdentidadAdb
    # Un adb que quedó vivo de TetherLibre (cierre brusco, motor anterior) no cuenta como de otro programa.
    $E.adbPrevio = @(Get-Process -Name 'adb' -ErrorAction SilentlyContinue |
        Where-Object { -not $_.Path -or -not $_.Path.StartsWith($DirBin, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
    Abrir-ServidorAdb $AdbExe
    $E.adbListo = $true
}

function Abrir-ServidorAdb([string]$adb) {
    # Se arranca sin redirigir la salida (con salida redirigida, adb puede dejar colgado al que lo llama) y sin pasar por
    # el shell de Windows, que pregunta «¿Desea ejecutar este archivo?» a los programas descargados.
    $psi = New-Object Diagnostics.ProcessStartInfo $adb, 'start-server'
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $p = [Diagnostics.Process]::Start($psi)
    [void]$p.WaitForExit(15000)
}

function Trabajo-Adb($sal, [string]$Defs, [string]$adb, [string[]]$antes) {
    . ([scriptblock]::Create($Defs))
    try {
        foreach ($o in $antes) { [void](Ejecutar $adb ($o -split "`t") 5000) }
        [void](Ejecutar $adb @('kill-server') 8000)
        Abrir-ServidorAdb $adb
    } catch { $sal.error = $_.Exception.Message }
}

function Reiniciar-Adb([string]$motivo, $ctx = $null, [string[]]$antes = @()) {
    # adb puede quedarse sin ver el celular aunque esté conectado: en un hilo se cierra su servicio y se abre uno nuevo
    # (con adb colgado tarda hasta ~35 s y el motor sigue atendiendo); mientras tanto «esperando» no consulta adb.
    # $antes: órdenes de adb que van primero (argumentos separados por tabulador).
    if ($E.adbReiniciando) { if ($ctx) { try { Json $ctx @{ ok = $true } } catch { } }; return }
    $E.adbReiniciando = $true
    Diferir $ctx ${function:Trabajo-Adb} @((Defs @('Citar', 'Ejecutar', 'Abrir-ServidorAdb')), $AdbExe, $antes) {
        param($ctx, $sal, $motivo)
        $E.adbReiniciando = $false; if ($S.sinCel) { $S.sinCel = Get-Date }
        if ($sal.error) { Evento 'error' "No se pudo reiniciar adb: $($sal.error)" } else { Evento 'info' "Se reinició adb ($motivo)" }
        if ($ctx) { Json $ctx @{ ok = $true } }
    } $motivo
}

function Buscar-Celular {
    $S.prefijo = @()
    $r = Adb @('devices', '-l') 6000
    $lineas = @(($r.texto -split "`r?`n") | Where-Object { $_ -match '^\S+\s+\S+' -and $_ -notmatch '^\*' -and $_ -notmatch '^List of devices' })
    $listos = @($lineas | Where-Object { $_ -match '^([A-Za-z0-9._:-]{1,64})\s+device(\s|$)' } | Sort-Object { $_ -notmatch '\susb:' })
    if ($listos.Count -ge 1) { return @{ serial = ($listos[0] -split '\s+')[0] } }
    if (@($lineas | Where-Object { $_ -match '\sunauthorized(\s|$)' }).Count -gt 0) { return @{ aviso = 'Acepta en el celular «Permitir depuración USB»' } }
    if ($lineas.Count -gt 0) { return @{ aviso = 'El celular está conectado pero todavía no responde' } }
    return @{ aviso = 'Conecta el celular por USB con la depuración USB activada' }
}

function Tipo-Red([string]$t) {
    $t = ($t -split ',' | Where-Object { $_ -and $_ -ne 'Unknown' } | Select-Object -First 1)
    if (-not $t) { return '' }
    $g = switch -Regex ($t) { '^NR' { '5G'; break } 'LTE' { '4G'; break } 'HSPA|HSDPA|HSUPA|UMTS|WCDMA|TD_SCDMA' { '3G'; break } 'EDGE|GPRS|GSM|CDMA|1xRTT' { '2G'; break } default { '' } }
    if ($g) { return "$g · $t" } else { return $t }
}

function Leer-InfoCelular {
    $r = Adb @('shell', 'getprop ro.product.manufacturer; getprop ro.product.model; getprop ro.build.version.release; getprop ro.product.cpu.abi; getprop gsm.operator.alpha; getprop gsm.network.type; dumpsys battery; echo @@SENAL; dumpsys telephony.registry 2>/dev/null | grep -m1 mSignalStrength; echo @@IP; ip -o -4 addr show 2>/dev/null') 8000
    if ($r.codigo -ne 0) { return }
    $l = @($r.texto -split "`r?`n")
    if ($l.Count -lt 6) { return }
    $nivel = if ($r.texto -match 'level:\s*(\d+)') { [int]$Matches[1] } else { $null }
    $temp = if ($r.texto -match 'temperature:\s*(\d+)') { [math]::Round([int]$Matches[1] / 10, 1) } else { $null }
    $carga = ($r.texto -match '(AC|USB) powered:\s*true')
    $S.cel = @{
        marca = $l[0].Trim(); modelo = $l[1].Trim(); android = $l[2].Trim(); abi = $l[3].Trim()
        operador = (($l[4] -split ',') | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -First 1)
        red = (Tipo-Red $l[5].Trim()); bateria = $nivel; temperatura = $temp; cargando = $carga
        senal = (Senal-Celular $r.texto); anclaje = (Anclaje-Celular $r.texto); wifi = ($r.texto -match '(?m)^\d+:\s*wlan0\s+inet\s')
    }
    if ($S.cel.anclaje -and -not $S.avisoAnclaje -and -not ($Ajustes.apagarAnclaje -and $S.cel.anclaje -eq 'Anclaje USB')) { $S.avisoAnclaje = $true; Evento 'aviso' "El $($S.cel.anclaje) del celular está encendido: apágalo. El operador lo cuenta como compartir datos y TetherLibre no lo necesita." }
    if (-not $S.cel.anclaje) { $S.avisoAnclaje = $false }
}

function Apagar-Anclaje {
    # El anclaje USB de Android hace que el operador cuente el consumo como compartir datos. Se pasa el USB a «transferencia
    # de archivos» (la depuración USB sigue): el cable se reconecta un instante y TetherLibre retoma solo.
    if (-not $Ajustes.apagarAnclaje -or $S.cel.anclaje -ne 'Anclaje USB' -or (Get-Date) -lt $S.anclajeT) { return $false }
    $S.anclajeT = (Get-Date).AddMinutes(5)
    $r = Adb @('shell', 'svc usb setFunctions mtp') 8000
    if ($r.codigo -eq 0 -and $r.texto -notmatch '(?i)error|exception|denied|unknown') {
        Evento 'info' 'Se apagó el anclaje USB del celular (el USB quedó en transferencia de archivos). Para que no vuelva a encenderse al conectar el cable, cambia «Configuración USB predeterminada» en las opciones de desarrollador.'
    } else { Evento 'aviso' "No se pudo apagar el anclaje USB desde TetherLibre: apágalo en el celular. $($r.texto.Trim())" }
    $S.cel.anclaje = ''
    return $true
}

function Senal-Celular([string]$t) {
    # Intensidad de la señal 4G o 5G según Android (dBm y calidad), para ubicar el celular donde la conexión sea estable.
    $i = $t.IndexOf('@@SENAL'); if ($i -lt 0) { return $null }
    $x = $t.Substring($i)
    $num = { param($patron) if ($x -match $patron) { $v = [int]$Matches[1]; if ([math]::Abs($v) -lt 100000) { return $v } }; return $null }
    $lte = if ($x -match 'mLte=CellSignalStrengthLte:([^,]*)') { $Matches[1] } else { '' }
    if ($lte -match 'rsrp=(-?\d+)' -and [math]::Abs([int]$Matches[1]) -lt 200) {
        $o = @{ tipo = 'LTE'; rsrp = [int]$Matches[1] }
        if ($lte -match 'rsrq=(-?\d+)' -and [math]::Abs([int]$Matches[1]) -lt 100) { $o.rsrq = [int]$Matches[1] }
        if ($lte -match 'rssnr=(-?\d+)' -and [math]::Abs([int]$Matches[1]) -lt 100) { $o.sinr = [int]$Matches[1] }
        if ($lte -match 'level=(\d)') { $o.nivel = [int]$Matches[1] }
        return $o
    }
    $nr = if ($x -match 'mNr=CellSignalStrengthNr:([^,]*)') { $Matches[1] } else { '' }
    if ($nr -match 'ssRsrp\s*=\s*(-?\d+)' -and [math]::Abs([int]$Matches[1]) -lt 200) {
        $o = @{ tipo = '5G'; rsrp = [int]$Matches[1] }
        if ($nr -match 'ssSinr\s*=\s*(-?\d+)' -and [math]::Abs([int]$Matches[1]) -lt 100) { $o.sinr = [int]$Matches[1] }
        if ($nr -match 'level\s*=\s*(\d)') { $o.nivel = [int]$Matches[1] }
        return $o
    }
    return $null
}

function Anclaje-Celular([string]$t) {
    # Interfaces que Android crea al compartir datos: anclaje USB (rndis/ncm), zona Wi-Fi (ap/swlan/softap) o Bluetooth.
    $i = $t.IndexOf('@@IP'); if ($i -lt 0) { return '' }
    $x = $t.Substring($i)
    if ($x -match '(?m)^\d+:\s*(rndis\d+|ncm\d+|usb\d+)\s+inet\s') { return 'Anclaje USB' }
    if ($x -match '(?m)^\d+:\s*(ap\d+|swlan\d+|softap\d+)\s+inet\s') { return 'Zona Wi-Fi' }
    if ($x -match '(?m)^\d+:\s*(bt-pan)\s+inet\s') { return 'Anclaje Bluetooth' }
    return ''
}

function Captura-Celular {
    # Una vez por conexión se guarda lo que dice Android sobre el anclaje, la señal y el consumo por aplicación (sin el
    # número de la SIM), para revisar si el celular está compartiendo datos o consumiendo por su cuenta.
    try {
        [void][IO.Directory]::CreateDirectory($DirDiag)
        $cmd = "echo @@FECHA; date; echo @@ANCLAJE; dumpsys tethering 2>&1 | head -n 40; echo @@ANCLAJE-REGISTRO; dumpsys tethering 2>&1 | grep -v -E 'conntrack|onAlertReached|EVENT_UPSTREAM_CALLBACK|EVENT_IFACE_UPDATE|IPv6TetheringCoordinator|OBSERVED LinkProperties' | tail -n 200; echo @@DUN; settings get global tether_dun_required; echo @@IP; ip -o addr show; echo @@SENAL; dumpsys telephony.registry 2>/dev/null | grep -E 'mSignalStrength|mDataConnectionState|mServiceState' | head -n 6; echo @@USB; svc usb getFunctions 2>&1; getprop sys.usb.config; getprop persist.sys.usb.config; echo @@NETSTATS; dumpsys netstats 2>&1 | sed -E 's/(subscriberId=)[0-9]+/\1oculto/g; s/(imsi=)[0-9]+/\1oculto/g' | head -c 400000"
        $null = Start-Process -FilePath $AdbExe -ArgumentList "$($S.prefijo -join ' ') shell `"$cmd`"" -NoNewWindow -PassThru `
            -RedirectStandardOutput (Join-Path $DirDiag 'celular-diagnostico.txt') -RedirectStandardError (Join-Path $DirLog 'celular-diagnostico-errores.log')
    } catch { }
}

function Ordenes-Celular { return @(@('shell', "killall $ExeCel 2>/dev/null || pkill -f 'tetherlibre-s[b]' 2>/dev/null; true"), @('forward', '--remove', "tcp:$PuertoCanal")) }
function Detener-Celular {
    if (-not (Test-Path $AdbExe) -or $S.prefijo.Count -eq 0) { return }
    foreach ($o in (Ordenes-Celular)) { [void](Adb $o 5000) }
}

function Config-Celular {
    $cfg = [ordered]@{
        log = @{ level = 'warn'; timestamp = $true }
        dns = @{ servers = @(@{ type = 'udp'; tag = 'dns-celular'; server = '1.1.1.1' }) }
        inbounds = @(@{ type = 'socks'; tag = 'entrada'; listen = '127.0.0.1'; listen_port = $PuertoCanal
                        users = @(@{ username = $Ses.usuario; password = $Ses.clave }) })
        outbounds = @(@{ type = 'direct'; tag = 'salida' })
        route = @{ final = 'salida'; default_domain_resolver = 'dns-celular' }
    }
    return (ConvertTo-Json -InputObject $cfg -Depth 8)
}

function Abrir-Canal {
    Escribir-Texto (Join-Path $DirDatos 'celular.json') (Config-Celular)
    Detener-Celular
    $r = Adb @('push', (Join-Path $DirDatos 'celular.json'), "$DirCel/celular.json")
    if ($r.codigo -ne 0) { throw "No se pudo copiar la configuración al celular: $($r.texto)" }
    [void](Adb @('shell', "chmod 700 $DirCel; chmod 600 $DirCel/celular.json; chmod 700 $DirCel/$ExeCel"))
    $r = Adb @('forward', "tcp:$PuertoCanal", "tcp:$PuertoCanal")
    if ($r.codigo -ne 0) { throw "No se pudo abrir el canal USB (adb forward): $($r.texto)" }
    $remoto = "cd $DirCel && trap 'kill `$P 2>/dev/null' HUP TERM; ./$ExeCel run -c celular.json & P=`$!; wait `$P"
    $argumentos = "$($S.prefijo -join ' ') shell -n -T `"$remoto`""
    $Proc.cel = Start-Process -FilePath $AdbExe -ArgumentList $argumentos -NoNewWindow -PassThru `
        -RedirectStandardOutput (Join-Path $DirLog 'celular.log') -RedirectStandardError (Join-Path $DirLog 'celular-errores.log')
    $null = $Proc.cel.Handle; Unir-Grupo $Proc.cel
    Fase 'canal' 'Abriendo el canal USB'
}

function Probar-Canal {
    # Saludo SOCKS5 con usuario y clave de la sesión: solo responde 01 00 si el motor del celular es el nuestro.
    $c = New-Object Net.Sockets.TcpClient
    try {
        if (-not $c.ConnectAsync('127.0.0.1', $PuertoCanal).Wait(600)) { return $false }
        $c.ReceiveTimeout = 1500; $c.SendTimeout = 1500
        $s = $c.GetStream()
        $s.Write([byte[]](5, 1, 2), 0, 3)
        $b = New-Object byte[] 2
        if ($s.Read($b, 0, 2) -ne 2 -or $b[0] -ne 5 -or $b[1] -ne 2) { return $false }
        $u = [Text.Encoding]::ASCII.GetBytes($Ses.usuario); $k = [Text.Encoding]::ASCII.GetBytes($Ses.clave)
        $m = New-Object Collections.Generic.List[byte]
        $m.Add(1); $m.Add([byte]$u.Length); $m.AddRange($u); $m.Add([byte]$k.Length); $m.AddRange($k)
        $s.Write($m.ToArray(), 0, $m.Count)
        return ($s.Read($b, 0, 2) -eq 2 -and $b[0] -eq 1 -and $b[1] -eq 0)
    } catch { return $false } finally { $c.Close() }
}

# ======================= PC =======================
function Ajustes-Fabrica {
    $r = @{ discreto = $true; dns = 'cloudflare'; bloqueadas = @(); monitoreo = $true; quicTcp = $true; apagarAnclaje = $true; buscarVersion = $true; torrentCel = $true
              dominiosBloq = @(); limiteCel = @{ dia = 0; mes = 0; corte = 1; accion = 'avisar' }; limitesApp = @{}; alertaNueva = $true; torrent = (Torrent-Valido $null)
              prioridad = $true; prioAhorro = $true; prioManual = @{ d = 0; u = 0 }; juegos = @(); noJuegos = @(); capacidad = @{ d = 0; u = 0 }; dosRedes = $true; topeDescargas = 0; topeVer = 2; capVer = 2; capacidadWifi = @{ d = 0; u = 0 }; capWifiRed = @{}; modoRedes = 'rapida'; juegoCelular = $false; redApps = @{} }
    foreach ($mod in @($Modulos.Values)) { if ($mod.fabrica) { foreach ($c in @($mod.fabrica.Keys)) { if (-not $r.ContainsKey($c)) { $r[$c] = $mod.fabrica[$c] } } } }
    return $r
}
function Cargar-Ajustes {
    $a = A-Tabla (Leer-Json (Join-Path $DirDatos 'ajustes.json'))
    $r = Ajustes-Fabrica
    if ($a) {
        if ($a.ContainsKey('discreto')) { $r.discreto = [bool]$a.discreto }
        if ($a.ContainsKey('quicTcp')) { $r.quicTcp = [bool]$a.quicTcp }
        if ($a.ContainsKey('monitoreo')) { $r.monitoreo = [bool]$a.monitoreo }
        if ($ServidoresDns.ContainsKey([string]$a.dns)) { $r.dns = [string]$a.dns }
        if ($a.bloqueadas) { $r.bloqueadas = @($a.bloqueadas | Where-Object { Nombre-Valido $_ }) }
        if ($a.ContainsKey('dnsLog')) { $r.dnsLog = [bool]$a.dnsLog }
        if ($a.ContainsKey('apagarAnclaje')) { $r.apagarAnclaje = [bool]$a.apagarAnclaje }
        if ($a.ContainsKey('buscarVersion')) { $r.buscarVersion = [bool]$a.buscarVersion }
        if ($a.ContainsKey('torrentCel')) { $r.torrentCel = [bool]$a.torrentCel }
        if ($a.dominiosBloq) { $r.dominiosBloq = @($a.dominiosBloq | Where-Object { Dominio-Valido $_ } | Select-Object -First 300) }
        if ($a.limiteCel -is [hashtable]) { $r.limiteCel = Limite-Valido $a.limiteCel }
        if ($a.limitesApp -is [hashtable]) { foreach ($k in @($a.limitesApp.Keys)) { $v = 0.0; if ((Nombre-Valido $k) -and [double]::TryParse([string]$a.limitesApp[$k], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v) -and $v -gt 0) { $r.limitesApp[$k] = $v } } }
        if ($a.ContainsKey('alertaNueva')) { $r.alertaNueva = [bool]$a.alertaNueva }
        if ($a.torrent -is [hashtable]) { $r.torrent = Torrent-Valido $a.torrent }
        if (@('activo', 'apagado') -contains [string]$a.dnsLogPrevio) { $r.dnsLogPrevio = [string]$a.dnsLogPrevio }
        if ($a.ContainsKey('prioridad')) { $r.prioridad = [bool]$a.prioridad }
        if ($a.ContainsKey('prioAhorro')) { $r.prioAhorro = [bool]$a.prioAhorro }
        if ($a.ContainsKey('dosRedes')) { $r.dosRedes = [bool]$a.dosRedes }
        if ($a.prioManual -is [hashtable]) { $r.prioManual = Manual-Valido $a.prioManual }
        if ($a.juegos) { $r.juegos = @($a.juegos | Where-Object { Nombre-Valido $_ } | Select-Object -Unique -First 50) }
        # Programas que el usuario dijo que no son juegos: no se detectan como juego ni van por la vía del juego.
        if ($a.noJuegos) { $r.noJuegos = @($a.noJuegos | Where-Object { Nombre-Valido $_ } | Select-Object -Unique -First 100) }
        if (@('rapida', 'compartir', 'separar') -contains [string]$a.modoRedes) { $r.modoRedes = [string]$a.modoRedes }
        if ($a.ContainsKey('juegoCelular')) { $r.juegoCelular = [bool]$a.juegoCelular }
        # Red que el usuario eligió para programas concretos: «celular» o «wifi» (Wi-Fi o cable).
        if ($a.redApps -is [hashtable]) { foreach ($k in @($a.redApps.Keys | Select-Object -First 200)) { if ((Nombre-Valido $k) -and @('celular', 'wifi') -contains [string]$a.redApps[$k]) { $r.redApps[$k] = [string]$a.redApps[$k] } } }
        # Velocidad de cada Wi-Fi por su nombre, medida con «Medir velocidad».
        if ($a.capWifiRed -is [hashtable]) { foreach ($k in @($a.capWifiRed.Keys | Select-Object -First 30)) { $x = Cap-Valida $a.capWifiRed[$k]; if ($x -and $k.Length -le 64) { $r.capWifiRed[$k] = $x } } }
        if ($a.capacidadWifi -is [hashtable]) { $d = 0.0; $u = 0.0; [void][double]::TryParse([string]$a.capacidadWifi.d, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d); [void][double]::TryParse([string]$a.capacidadWifi.u, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$u); $r.capacidadWifi = @{ d = [math]::Max(0.0, $d); u = [math]::Max(0.0, $u) } }
        # Hasta 10m el tope de fábrica era 100 Mb/s: desde 10n es sin tope; un valor puesto a mano se respeta.
        if ($a.ContainsKey('topeDescargas')) { $v = 0.0; if ([double]::TryParse([string]$a.topeDescargas, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v) -and $v -ge 0 -and -not ([int]$a.topeVer -ne 2 -and $v -eq 100)) { $r.topeDescargas = [math]::Min(2000.0, $v) } }
        # Desde 9t la velocidad del celular se mide solo con su tráfico (antes se mezclaba con el del Wi-Fi): se mide de nuevo.
        if ($a.capacidad -is [hashtable] -and [int]$a.capVer -eq 2) { $d = 0.0; $u = 0.0; [void][double]::TryParse([string]$a.capacidad.d, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d); [void][double]::TryParse([string]$a.capacidad.u, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$u); $r.capacidad = @{ d = $(if ($d -ge 250000) { $d } else { 0 }); u = $(if ($u -ge 62500) { $u } else { 0 }) } }
    }
    if ($a) { $null = Llamar-Modulos 'cargar' @($a, $r) }
    return $r
}
function Guardar-Ajustes { Escribir-Texto (Join-Path $DirDatos 'ajustes.json') (ConvertTo-Json -InputObject $Ajustes -Depth 4) }
function Nombre-Valido([string]$n) { return ($n -match '^[A-Za-z0-9 _.()\-]{1,80}\.exe$') }
function Dominio-Valido([string]$d) { return ($d.Length -le 200 -and $d -match '^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$') }
function Torrent-Valido($t) {
    # Aislar torrents: todo apagado (permitido) hasta que el usuario lo encienda.
    $o = @{ lan = $false; entrantes = $false; limite = 0.0 }
    if ($t) { $o.lan = [bool]$t.lan; $o.entrantes = [bool]$t.entrantes; $v = 0.0; if ([double]::TryParse([string]$t.limite, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v) -and $v -ge 0 -and $v -le 10000000) { $o.limite = [math]::Round($v, 1) } }
    return $o
}
function Cap-Valida($c) {
    # Velocidad medida de una red: bajada y subida en bytes/s y la fecha de la medida.
    if (-not ($c -is [hashtable])) { return $null }
    $d = 0.0; $u = 0.0; $inv = [Globalization.CultureInfo]::InvariantCulture
    [void][double]::TryParse([string]$c.d, [Globalization.NumberStyles]::Float, $inv, [ref]$d); [void][double]::TryParse([string]$c.u, [Globalization.NumberStyles]::Float, $inv, [ref]$u)
    if ($d -le 0 -or $d -gt 2e9 -or $u -lt 0 -or $u -gt 2e9) { return $null }
    return @{ d = [math]::Round($d); u = [math]::Round($u); prueba = $(if ([string]$c.prueba -match '^\d{4}-\d\d-\d\d') { [string]$c.prueba } else { '' }) }
}
function Manual-Valido($m) {
    # Velocidad fija para las demás apps mientras se juega, en Mb/s (0 = automática).
    $o = @{ d = 0.0; u = 0.0 }
    foreach ($k in @('d', 'u')) { $v = 0.0; if ($m -and [double]::TryParse([string]$m[$k], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v) -and $v -gt 0) { $o[$k] = [math]::Round([math]::Min(1000.0, $v), 2) } }
    return $o
}
function Limite-Valido($l) {
    $o = @{ dia = 0.0; mes = 0.0; corte = 1; accion = 'avisar' }
    $v = 0.0; if ([double]::TryParse([string]$l.dia, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v) -and $v -ge 0) { $o.dia = $v }
    $v = 0.0; if ([double]::TryParse([string]$l.mes, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v) -and $v -ge 0) { $o.mes = $v }
    $c = 0; if ([int]::TryParse([string]$l.corte, [ref]$c) -and $c -ge 1 -and $c -le 28) { $o.corte = $c }
    if ([string]$l.accion -in @('avisar', 'apagar')) { $o.accion = [string]$l.accion }
    return $o
}

# Lo que cambia con el uso (bloqueos, límites, juegos y torrents) va en listas aparte ($ListasTunel) que sing-box relee solo
# al cambiar el archivo: rehacer el túnel por cada cambio cortaba las conexiones de todos los programas.
function Ruta-Lista([string]$n) { return (Join-Path $DirDatos "lista-$n.json") }
function Escribir-Listas {
    # Devuelve si cambió alguna. Se escribe encima (no se reemplaza el archivo): es lo que sing-box vigila; si lo lee a medias
    # sigue con la lista anterior y lo vuelve a leer al terminar.
    $bloq = New-Object Collections.ArrayList
    # Dominios que el usuario bloqueó (y sus subdominios): se rechazan con cualquier red mientras TetherLibre está abierto.
    $d = [object[]]@($Ajustes.dominiosBloq | Where-Object { $_ -and (Dominio-Valido ([string]$_)) })
    if ($d.Count) { [void]$bloq.Add(@{ domain_suffix = $d }) }
    # IP bloqueadas en el cortafuegos: también se rechazan en el túnel (con el celular la conexión la abre sing-box, no el programa).
    $ips = [object[]]@($E.ipsBloq | Where-Object { $_ } | ForEach-Object { if ($_ -match ':') { "$_/128" } else { "$_/32" } })
    if ($ips.Count) { [void]$bloq.Add(@{ ip_cidr = $ips }) }
    $l = @{ 'sin-celular' = @(Programas-SinCelular); juegos = @(Programas-Juego); torrents = @(Programas-Torrent) }
    $cambio = $false
    foreach ($n in $ListasTunel) {
        $r = if ($n -eq 'bloqueos') { $bloq.ToArray() } elseif ($l[$n].Count) { [object[]]@(@{ process_name = [object[]]$l[$n] }) } else { [object[]]@() }
        $txt = ConvertTo-Json -InputObject ([ordered]@{ version = 3; rules = [object[]]@($r | Where-Object { $_ }) }) -Depth 5 -Compress
        $f = Ruta-Lista $n
        if (-not (Test-Path -LiteralPath $f) -or [IO.File]::ReadAllText($f) -ne $txt) { [IO.File]::WriteAllText($f, $txt, $Utf8); $cambio = $true }
    }
    return $cambio
}
function Programas-SinCelular { return @(@($Ajustes.bloqueadas) + @($E.bloqueoLimite.Keys) | Where-Object { $_ } | Select-Object -Unique) }
function Programas-Juego { return @(@($ProcesosJuego.Keys) + @($Ajustes.juegos) | Where-Object { $_ -and @($Ajustes.noJuegos) -notcontains $_ } | Select-Object -Unique) }
function Aplicar-Listas {
    # Un bloqueo, un límite o un juego cambiado: se guarda y sing-box lo toma sin cortar nada más. Lo recién bloqueado que
    # seguía abierto lo corta Cortar-Bloqueadas.
    Guardar-Ajustes; Refrescar-Listas
}
function Refrescar-Listas {
    # También cada 10 s (Revisar-Limites): un programa de torrents que se abrió después del túnel, o una lista que no se pudo
    # escribir (un antivirus la tenía abierta).
    try { if ($Proc.pc -and (Escribir-Listas)) { $E.listasT = Get-Date } }
    catch { Evento 'aviso' "No se pudo escribir una lista de bloqueos (se reintenta en 10 s): $($_.Exception.Message)" }
}
function Cortar-Bloqueadas {
    # Durante los 6 s que siguen a un cambio de las listas, en cada medición: cierra lo que ya no debe estar abierto.
    if (-not $E.listasT) { return }
    $seg = ((Get-Date) - $E.listasT).TotalSeconds; if ($seg -lt 1) { return }
    $sc = @(if ($Proc.modo -eq 'celular') { Programas-SinCelular; if ($Ajustes.torrentCel -eq $false -and -not $Red2.iface) { Programas-Torrent } }); $nuevas = 0
    foreach ($x in @($E.snap)) {
        $fija = (@($E.ipsBloq) -contains $x.ip) -or ($x.salida -eq 'celular' -and $x.visto -and $sc -contains $x.app)
        if (-not $fija -and -not (Destino-Bloqueado ([string]$x.host) ([string]$x.ip))) { continue }
        # Solo delata que sing-box no tomó la lista una que se abrió bastante después de escribirla.
        $ini = [DateTimeOffset]::MinValue
        if ($fija -and [DateTimeOffset]::TryParse(([string]$x.inicio -replace '(\.\d{7})\d+', '$1'), [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$ini) -and ($ini.LocalDateTime - $E.listasT).TotalSeconds -gt 3) { $nuevas++ }
        try { [void](Clash 'DELETE' "/connections/$($x.id)") } catch { }
    }
    if ($seg -lt 6) { return }
    $E.listasT = $null
    if ($nuevas) { Evento 'aviso' 'El túnel no tomó un bloqueo nuevo: se rehace la conexión'; Reaplicar }
}
function Sincronizar-Bloqueos([bool]$forzar) {
    # Lee las reglas de TetherLibre del cortafuegos (también las que el usuario quitó o apagó en Windows) y, si cambiaron las
    # IP bloqueadas, rehace el túnel. Cada 10 minutos o después de una acción. La lectura va en el hilo del cortafuegos.
    if (-not $forzar -and $E.fwSincT -and ((Get-Date) - $E.fwSincT).TotalMinutes -lt 10) { return }
    $E.fwSincT = Get-Date
    Diferir $null $TrabajoFw @((Defs-Fw), $null) { param($ctx, $sal) Aplicar-Reglas $sal } $null $HiloFw
}
function Aplicar-Reglas($sal) {
    # Lo que leyó el hilo del cortafuegos pasa al estado del motor (aquí, en el bucle).
    if ($null -eq $sal.reglas) { return }
    $E.fwSincT = Get-Date
    # Reglas-Firewall ya devuelve la lista entera: con @() quedaba una lista dentro de otra y con dos o más reglas no se leía
    # ninguna IP. Al releer las reglas, la lista de puertos expuestos se vuelve a armar (puede haber un puerto recién cerrado).
    $r = [object[]]$sal.reglas; $E.reglasFw = $r; $E.expuesto = $null
    $ips = @($r | Where-Object { $_.activa -and $_.nombre -match '^TetherLibre · bloquear (\S+) \(salida\)$' } | ForEach-Object { $x = $null; if ([Net.IPAddress]::TryParse(($_.nombre -replace '^TetherLibre · bloquear (\S+) \(salida\)$', '$1'), [ref]$x)) { $x.ToString() } } | Sort-Object -Unique)
    if ((@($E.ipsBloq) -join ',') -ne ($ips -join ',')) { $E.ipsBloq = $ips; Aplicar-Listas }
}
function Bloqueo-Activo([string]$clave) {
    # La regla de TetherLibre para ese programa, IP o puerto existe y está encendida en el cortafuegos.
    $id = Id-Regla $clave
    return @($E.reglasFw | Where-Object { $_.id -eq $id -and $_.activa }).Count -gt 0
}
function Destino-Bloqueado([string]$h, [string]$ip) {
    if ($ip -and @($E.ipsBloq) -contains $ip) { return $true }
    $h = $h.ToLower().TrimEnd('.')
    if (-not $h) { return $false }
    if (@($E.ipsBloq) -contains $h) { return $true }
    foreach ($d in @($Ajustes.dominiosBloq)) { if ($d -and ($h -eq $d -or $h.EndsWith(".$d"))) { return $true } }
    return $false
}
# Revision-Actual (la última revisión con lo que se bloqueó después) vive en scripts\modulos\seguridad.ps1.
function Config-PC([string]$modo) {
    $api = @{ clash_api = @{ external_controller = "127.0.0.1:$PuertoApi"; secret = $Ses.api; access_control_allow_origin = @($OrigenUI) } }
    $PuertosMedir.Clear()
    $null = Escribir-Listas
    $listas = [object[]]@($ListasTunel | ForEach-Object { @{ type = 'local'; tag = $_; format = 'source'; path = (Ruta-Lista $_) } })
    if ($modo -eq 'monitor') {
        $Red2.aplicado = @{}; $Red2.appSel = @()
        # Solo observar: todo sale por la red normal del PC (Wi-Fi o cable) y el DNS no se toca. Con el regulador del Wi-Fi,
        # las descargas pasan por el selector «masivo», que en partida las manda al regulador; el juego, el UDP y el ping van
        # siempre directo.
        $entradas = @(); $salidas = @(@{ type = 'direct'; tag = 'directo' }); $reglas = @(@{ action = 'sniff' }, @{ ip_cidr = $RangoTun; action = 'reject' }, @{ rule_set = 'bloqueos'; action = 'reject' }); $final = 'directo'
        if ($Prio.puenteWifi) {
            $entradas = @(@{ type = 'socks'; tag = 'hacia-wifi'; listen = '127.0.0.1'; listen_port = $PuertoWifiReg; users = @(@{ username = $Ses.usuario; password = $Ses.clave }) })
            $salidas += @{ type = 'socks'; tag = 'wifi-regulado'; server = '127.0.0.1'; server_port = $Prio.puenteWifi.Puerto; version = '5'; username = $Ses.usuario; password = $Ses.clave; udp_over_tcp = $true }
            $defM = 'directo'
            $salidas += @{ type = 'selector'; tag = 'masivo'; outbounds = @('directo', 'wifi-regulado'); default = $defM; interrupt_exist_connections = $false }
            $Red2.aplicado = @{ masivo = $defM }
            # QUIC y torrents son UDP pero son descargas: van con lo demás (al regulador en partida).
            $reglas = @(@{ inbound = 'hacia-wifi'; action = 'route'; outbound = 'directo' }) + $reglas + @(@{ network = 'icmp'; action = 'route'; outbound = 'directo' },
                @{ rule_set = 'juegos'; action = 'route'; outbound = 'directo' }, @{ network = 'udp'; port = 443; action = 'route'; outbound = 'masivo' }, @{ protocol = 'bittorrent'; action = 'route'; outbound = 'masivo' },
                @{ rule_set = 'torrents'; action = 'route'; outbound = 'masivo' }, @{ network = 'udp'; action = 'route'; outbound = 'directo' })
            $final = 'masivo'
        }
        $cfg = [ordered]@{
            log = @{ level = 'warn'; timestamp = $true }
            # Solo IPv4: el túnel acepta la conexión antes de salir, así que si el IPv6 de la red falla el programa no pasa a
            # IPv4 y se queda sin internet. El IPv6 sigue por la red normal de Windows (sin medir ni bloquear).
            inbounds = @(@(@{ type = 'tun'; tag = 'tun-entrada'; interface_name = 'TetherLibre'; address = @('172.19.0.1/30'); mtu = 9000
                            auto_route = $true; strict_route = $false; dns_mode = 'disabled'; stack = 'mixed'; udp_timeout = '1m' }) + $entradas)
            outbounds = $salidas
            route = [ordered]@{ rule_set = $listas; rules = $reglas; final = $final; auto_detect_interface = $true; find_process = $true }
            experimental = $api
        }
        return (ConvertTo-Json -InputObject $cfg -Depth 10)
    }
    $d = $ServidoresDns[$Ajustes.dns]
    $reglas = New-Object Collections.ArrayList
    [void]$reglas.Add(@{ action = 'sniff' })
    [void]$reglas.Add(@{ protocol = 'dns'; action = 'hijack-dns' })
    [void]$reglas.Add(@{ ip_cidr = $RangoTun; action = 'reject' })
    # Con una segunda red (Wi-Fi o cable), sus salidas (más abajo).
    $alt = if ($Ajustes.dosRedes -and $Modulos.Contains('prioridad')) { Red-Alterna } else { $null }
    $tagW = if ($alt -and $Prio.puenteWifi) { 'wifi-regulado' } else { 'wifi' }
    [void]$reglas.Add(@{ rule_set = 'bloqueos'; action = 'reject' })
    # Bloqueados solo con los datos del celular (a mano o por su límite del día): con una segunda red salen por ella.
    [void]$reglas.Add($(if ($alt) { @{ rule_set = 'sin-celular'; action = 'route'; outbound = $tagW } } else { @{ rule_set = 'sin-celular'; action = 'reject' } }))
    # QUIC (HTTP/3 por UDP 443) viaja dentro del canal USB, que es TCP: se corta y se vuelve lento. Al rechazarlo, el navegador
    # y los programas usan HTTPS normal por TCP, que pasa por el canal de forma estable.
    if ($Ajustes.quicTcp) { [void]$reglas.Add(@{ network = 'udp'; port = 443; action = 'reject' }) }
    # Otro túnel puede ser otro celular, SIM o Wi-Fi: se vuelve a ver si cada red responde ping.
    $Red2.respondiocelular = $false; $Red2.respondiowifi = $false
    $Red2.iface = if ($alt) { $alt.nombre } else { $null }; $Red2.red = if ($alt) { $alt.red } else { '' }; $Red2.tipo = if ($alt) { $alt.tipo } else { '' }
    # Entradas para «Medir velocidad» de una red sola (con la clave de la sesión), después de los bloqueos.
    $entradas = New-Object Collections.ArrayList
    foreach ($par in @(@('celular', 'celular-directo'), @('wifi', 'wifi'))) {
        if ($par[0] -eq 'wifi' -and -not $alt) { continue }
        $l = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $l.Start(); $PuertosMedir[$par[0]] = $l.LocalEndpoint.Port; $l.Stop()
        [void]$entradas.Add(@{ type = 'mixed'; tag = "medir-$($par[0])"; listen = '127.0.0.1'; listen_port = $PuertosMedir[$par[0]]; users = @(@{ username = $Ses.usuario; password = $Ses.clave }) })
        [void]$reglas.Add(@{ inbound = "medir-$($par[0])"; action = 'route'; outbound = $par[1] })
    }
    if ($Ajustes.discreto) {
        # Lo que el modo discreto no deja gastar por el celular sale por la segunda red, si hay.
        [void]$reglas.Add($(if ($alt) { @{ domain_suffix = $Discretos; action = 'route'; outbound = $tagW } } else { @{ domain_suffix = $Discretos; action = 'reject' } }))
        # La prueba de internet de Windows (HTTP sin cifrar a msftconnecttest) se contesta en el PC: no sale por el celular.
        if ($PuertoNcsi) { [void]$reglas.Add([ordered]@{ domain = $DominiosNcsi; action = 'route'; outbound = 'local'; override_address = '127.0.0.1'; override_port = $PuertoNcsi }) }
    }
    # Con una segunda red (Wi-Fi o cable), sus salidas: el juego por el selector «juego» y lo demás por «masivo»; los dos los
    # cambia el motor según cuál red sea más estable (Revisar-Redes). Los torrents van por «descarga»: el Wi-Fi o cable (la red
    # rápida) y, si se cae, el celular (salvo que el usuario no los permita por el celular).
    if ($Ajustes.torrentCel -eq $false -and -not $alt) {
        # Por UDP sing-box confunde con BitTorrent el saludo de WireGuard y otros paquetes: solo se rechaza lo reconocido por TCP.
        [void]$reglas.Add(@{ protocol = 'bittorrent'; network = 'tcp'; action = 'reject' })
        # El BitTorrent cifrado no se reconoce por su contenido: los programas de torrent se rechazan también por su nombre.
        [void]$reglas.Add(@{ rule_set = 'torrents'; action = 'reject' })
    }
    # Dos salidas al mismo canal del celular: la directa (juegos, UDP y DNS) y la que pasa por el regulador (lo demás).
    $directo = @{ type = 'socks'; tag = 'celular-directo'; server = '127.0.0.1'; server_port = $PuertoCanal; version = '5'
                  username = $Ses.usuario; password = $Ses.clave; udp_over_tcp = $true }
    $regulado = $directo.Clone(); $regulado.tag = 'celular'
    if ($Prio.puente) { $regulado.server_port = $Prio.puente.Puerto }
    $salidas = New-Object Collections.ArrayList; [void]$salidas.Add($regulado); [void]$salidas.Add($directo)
    $optJ = @('celular-directo'); $optM = @('celular'); $aTorrent = 'masivo'
    if ($alt) { [void]$salidas.Add(@{ type = 'direct'; tag = 'wifi'; bind_interface = $alt.nombre }); $optJ += 'wifi'; $optM += 'wifi'; $aTorrent = 'descarga' }
    # Las demás apps y los torrents salen por el Wi-Fi a través de su regulador (entrada interna «hacia-wifi»).
    if ($alt -and $Prio.puenteWifi) {
        [void]$salidas.Add(@{ type = 'socks'; tag = 'wifi-regulado'; server = '127.0.0.1'; server_port = $Prio.puenteWifi.Puerto; version = '5'
                              username = $Ses.usuario; password = $Ses.clave; udp_over_tcp = $true })
        [void]$entradas.Add(@{ type = 'socks'; tag = 'hacia-wifi'; listen = '127.0.0.1'; listen_port = $PuertoWifiReg; users = @(@{ username = $Ses.usuario; password = $Ses.clave }) })
        $reglas.Insert(0, @{ inbound = 'hacia-wifi'; action = 'route'; outbound = 'wifi' })
    }
    if ($alt) { $optM = @('celular', $tagW) }
    $Red2.tagWifiM = $tagW
    $defJ = if ($alt -and $Red2.juego -eq 'wifi') { 'wifi' } else { 'celular-directo' }
    $defM = if ($alt -and $Red2.masivo -eq 'wifi') { $tagW } else { 'celular' }
    [void]$salidas.Add(@{ type = 'selector'; tag = 'dns'; outbounds = $optJ; default = 'celular-directo'; interrupt_exist_connections = $true })
    [void]$salidas.Add(@{ type = 'selector'; tag = 'juego'; outbounds = $optJ; default = $defJ; interrupt_exist_connections = $false })
    [void]$salidas.Add(@{ type = 'selector'; tag = 'masivo'; outbounds = $optM; default = $defM; interrupt_exist_connections = $false })
    $defD = if ($alt -and $Red2.descarga -eq 'celular' -and $Ajustes.torrentCel -ne $false) { 'celular' } else { $tagW }
    if ($alt) { [void]$salidas.Add(@{ type = 'selector'; tag = 'descarga'; outbounds = @($tagW, 'celular'); default = $defD; interrupt_exist_connections = $false }) }
    [void]$salidas.Add(@{ type = 'direct'; tag = 'local' })
    $Red2.aplicado = @{ dns = 'celular-directo'; juego = $defJ; masivo = $defM; descarga = $defD }
    $jg = @(Programas-Juego)
    # Red elegida por el usuario para programas concretos (Aplicaciones › acciones), antes que juego, QUIC y torrents. Con
    # una sola red no hay nada que elegir. Va por selectores propios: si la red elegida se cae, Revisar-Redes los pasa a la
    # otra. Un juego usa la vía directa (sin regulador) de la red elegida.
    $Red2.appSel = @()
    # Con el tope de datos del celular alcanzado, lo fijado al celular arranca por el Wi-Fi (Revisar-Redes lo devuelve).
    $tope = [bool]((Get-Command Limite-Alcanzado -ErrorAction SilentlyContinue) -and (Limite-Alcanzado))
    $tpx = if ($alt -and $Ajustes.torrentCel -eq $false) { @(Programas-Torrent) } else { @() }
    if ($alt) {
        foreach ($red in @('celular', 'wifi')) {
            $elegidas = @($Ajustes.redApps.Keys | Where-Object { $Ajustes.redApps[$_] -eq $red } | Sort-Object)
            # Con «no permitir torrents por el celular», un programa de torrents no se fija a ninguna red: sigue su regla
            # (fijado al Wi-Fi, su respaldo sería el celular).
            if ($Ajustes.torrentCel -eq $false) { $elegidas = @($elegidas | Where-Object { $tpx -notcontains $_ }) }
            foreach ($juego in @($false, $true)) {
                $apps = [object[]]@($elegidas | Where-Object { ($jg -contains $_) -eq $juego })
                if (-not $apps.Count) { continue }
                $cel = if ($juego) { 'celular-directo' } else { 'celular' }; $wif = if ($juego) { 'wifi' } else { $tagW }
                $sel = "app-$red$(if ($juego) { '-juego' })"; $pref = if ($red -eq 'wifi') { $wif } else { $cel }; $otra = if ($red -eq 'wifi') { $cel } else { $wif }
                $def = if ($red -eq 'celular' -and $tope) { $otra } else { $pref }
                [void]$salidas.Add(@{ type = 'selector'; tag = $sel; outbounds = @($pref, $otra); default = $def; interrupt_exist_connections = $false })
                [void]$reglas.Add(@{ process_name = $apps; action = 'route'; outbound = $sel })
                $Red2.aplicado[$sel] = $def; $Red2.appSel += , @{ sel = $sel; red = $red; pref = $pref; otra = $otra; juego = $juego }
            }
        }
    }
    [void]$reglas.Add(@{ rule_set = 'juegos'; action = 'route'; outbound = 'juego' })
    # QUIC y torrents son UDP pero son descargas: van con lo demás (o por la otra red).
    [void]$reglas.Add(@{ network = 'udp'; port = 443; action = 'route'; outbound = 'masivo' })
    [void]$reglas.Add(@{ protocol = 'bittorrent'; action = 'route'; outbound = $aTorrent })
    [void]$reglas.Add(@{ rule_set = 'torrents'; action = 'route'; outbound = $aTorrent })
    [void]$reglas.Add(@{ network = 'udp'; action = 'route'; outbound = 'juego' })
    $cfg = [ordered]@{
        log = @{ level = 'warn'; timestamp = $true }
        dns = [ordered]@{
            # Por su propio selector: el celular y, si se queda sin datos, la otra red (Revisar-Redes).
            servers = @(@{ type = 'https'; tag = 'dns-remoto'; server = $d.ip; tls = @{ enabled = $true; server_name = $d.nombre }; detour = 'dns' })
            final = 'dns-remoto'; strategy = 'ipv4_only'; reverse_mapping = $true
        }
        # La red de la casa (router, Chromecast, impresoras, otros equipos) no pasa por el celular: se sigue usando directo.
        inbounds = @(@(@{ type = 'tun'; tag = 'tun-entrada'; interface_name = 'TetherLibre'; address = @('172.19.0.1/30'); mtu = 9000
                        auto_route = $true; strict_route = $true; stack = 'mixed'; route_exclude_address = $RedesLocales }) + @($entradas))
        outbounds = $salidas.ToArray()
        route = [ordered]@{ rule_set = $listas; rules = $reglas.ToArray(); final = 'masivo'; find_process = $true; default_domain_resolver = 'dns-remoto' }
        experimental = $api
    }
    return (ConvertTo-Json -InputObject $cfg -Depth 10)
}

function Iniciar-PC([string]$modo) {
    if (-not (Verificar-Paquete 'win')) { throw 'sing-box.exe no pasó la verificación de integridad.' }
    $ruta = Join-Path $DirDatos "pc-$modo.json"
    $E.redAppsPend = $false
    Iniciar-Puente $modo
    Escribir-Texto $ruta (Config-PC $modo)
    $Proc.modo = $modo; $Proc.inicioPc = Get-Date
    $Proc.pc = $null; $E.apiLista = $false; $E.apiFallos = 0; $E.apiVista = $false; $E.apiProx = [datetime]::MinValue
    # En Windows, en su propio grupo para poder cerrarlo con Ctrl+Break (Detener-PC); si no se puede, como antes.
    if ($TrabajoListo -and $IsWindows -ne $false) {
        $id = 0; try { $id = [TrabajoTL]::Lanzar($SbExe, "run -c `"$ruta`"", $Raiz, (Join-Path $DirLog 'pc.log'), (Join-Path $DirLog 'pc-errores.log')) } catch { }
        # Si ya terminó (p. ej. error en la configuración) no se lanza otro: queda como terminado y su registro lo explica.
        if ($id) { $Proc.pcGrupo = $id; try { $Proc.pc = [Diagnostics.Process]::GetProcessById($id) } catch { $Proc.pc = [pscustomobject]@{ Id = $id; HasExited = $true; Handle = $null } } }
    }
    if (-not $Proc.pc) {
        $Proc.pc = Start-Process -FilePath $SbExe -ArgumentList "run -c `"$ruta`"" -NoNewWindow -PassThru `
            -RedirectStandardOutput (Join-Path $DirLog 'pc.log') -RedirectStandardError (Join-Path $DirLog 'pc-errores.log')
    }
    try { $null = $Proc.pc.Handle } catch { }; Unir-Grupo $Proc.pc
    $T.ultU = $null; $T.ultD = $null; $T.ultT = Get-Date; $E.conns = @{}
}

function Detener-PC {
    # Se espera (hasta 5 s) a que sing-box termine de verdad: abrir el adaptador nuevo mientras el anterior aún se cierra
    # puede dejar el controlador de Windows (Wintun) a medio descargar.
    $viejos = @(); $grupo = [int]$Proc.pcGrupo
    if ($Proc.pc -and -not $Proc.pc.HasExited) { $viejos += $Proc.pc }
    $Proc.pc = $null; $Proc.modo = $null; $Proc.pcGrupo = 0
    Parar-Puente
    $ids = @($viejos | ForEach-Object { $_.Id })
    $viejos += @(Get-Process -Name 'sing-box' -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -and $_.Path.StartsWith($DirBin, [StringComparison]::OrdinalIgnoreCase) -and $ids -notcontains $_.Id })
    # Primero Ctrl+Break (sing-box cierra el adaptador por su cuenta) y hasta 5 s para que termine; si no, a la fuerza.
    # Solo al lanzado en su propio grupo; si todavía abría el adaptador (sin API), sing-box necesita hasta 10 s para rendirse.
    $suave = @(); foreach ($p in $viejos) { try { if ($grupo -and $p.Id -eq $grupo -and $TrabajoListo -and [TrabajoTL]::Parar($p.Id)) { $suave += $p } } catch { } }
    # sing-box se da hasta 10 s para cerrar; lo normal es 1 s. Un sing-box que no es de este motor (p. ej. del motor
    # anterior, que aún lo está cerrando por las buenas) también se espera mientras ese motor siga vivo.
    $ajenos = @($viejos | Where-Object { $suave -notcontains $_ -and -not $_.HasExited })
    if ($ajenos.Count -and $IsWindows -ne $false) {
        try { if (@(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.ProcessId -ne $PID -and ($_.CommandLine -like '*\scripts\servidor.ps1*' -or $_.CommandLine -like '*\TetherLibre\lanzador.ps1*' -or $_.CommandLine -like '*\datos-programa\lanzador.ps1*') }).Count) { $suave += $ajenos } } catch { }
    }
    $hasta = (Get-Date).AddSeconds(12)
    foreach ($p in $suave) { $ms = [int]($hasta - (Get-Date)).TotalMilliseconds; if ($ms -gt 0) { try { [void]$p.WaitForExit($ms) } catch { } } }
    foreach ($p in $viejos) { try { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } } catch { } }
    $hasta = (Get-Date).AddSeconds(5)
    foreach ($p in $viejos) { $ms = [int]($hasta - (Get-Date)).TotalMilliseconds; if ($ms -gt 0) { try { [void]$p.WaitForExit($ms) } catch { } } }
}

function Revisar-Tun([string]$errores) {
    # Error 654 de Windows: no deja crear el adaptador (Wintun) mientras el controlador anterior sigue en memoria. Reintentar
    # cada 30 s no sirve; se espera 3 min entre intentos y se avisa que hay que reiniciar Windows.
    # Sin ese texto, tres arranques seguidos en que el adaptador no abre a tiempo reciben el mismo trato.
    if ($errores -notmatch 'anterior del controlador|previous version of the driver|prior unload') {
        if ($errores -notmatch 'open interface take too much time') { $E.tunFallos = 0; return $false }
        $E.tunFallos = [int]$E.tunFallos + 1
        if ($E.tunFallos -lt 3) { return $false }
        $E.bloqueoTun = (Get-Date).AddMinutes(3)
        $E.tunMsg = "Windows no logra abrir el adaptador de TetherLibre (3 intentos seguidos). $(Texto-Reiniciar) Mientras tanto el PC usa su red normal sin TetherLibre; se reintenta cada 3 minutos."
        return $true
    }
    # La primera vez se quitan los adaptadores viejos (los de TetherLibre y los que Windows dejó colgados) y se reintenta
    # en 15 s; si vuelve a fallar, ya solo queda reiniciar Windows.
    if (-not $E.wintunLimpio) {
        $E.wintunLimpio = $true
        if (Limpiar-Wintun) {
            $E.bloqueoTun = (Get-Date).AddSeconds(15)
            $E.tunMsg = 'Windows tenía colgado un adaptador viejo de TetherLibre: se quitó y se vuelve a intentar en unos segundos.'
            return $true
        }
    }
    $E.bloqueoTun = (Get-Date).AddMinutes(3)
    $E.tunMsg = "Windows no deja crear el adaptador de TetherLibre: el controlador anterior sigue en memoria. $(Texto-Reiniciar) Mientras tanto el PC usa su red normal sin TetherLibre; se reintenta cada 3 minutos."
    return $true
}

function Texto-Reiniciar {
    # Con el inicio rápido de Windows, «Apagar» guarda el núcleo (y el controlador colgado) para el próximo encendido.
    $rapido = $false
    try { $rapido = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -Name HiberbootEnabled -ErrorAction Stop).HiberbootEnabled -eq 1 } catch { }
    if ($rapido) { return 'Reinicia Windows con «Reiniciar» (Inicio › Inicio/apagado › Reiniciar): «Apagar» no sirve porque el inicio rápido de Windows guarda el controlador colgado para el próximo encendido.' }
    return 'Reinicia Windows.'
}

function Limpiar-Wintun {
    # Adaptadores de Wintun (el controlador del túnel): todos quedan en el diagnóstico. Se quitan los de TetherLibre y los
    # que ya no están presentes (Windows los dejó colgados; Wintun los vuelve a crear cuando hacen falta). Los activos de
    # otros programas no se tocan.
    if (-not (Get-Command Get-PnpDevice -ErrorAction SilentlyContinue)) { return $false }
    $quitados = 0; $lista = @()
    $pnputil = "$env:SystemRoot\System32\pnputil.exe"
    try {
        foreach ($d in @(Get-PnpDevice -Class Net -ErrorAction SilentlyContinue | Where-Object { [string]$_.InstanceId -like 'SWD\WINTUN\*' -or @($_.HardwareID) -contains 'Wintun' })) {
            $nom = [string]$d.FriendlyName; $id = [string]$d.InstanceId
            $quitar = $nom -like '*TetherLibre*' -or [string]$d.Description -like '*TetherLibre*' -or $d.Present -eq $false
            $r = ''
            if ($quitar) { $x = Ejecutar $pnputil @('/remove-device', $id) 20000; $r = " | quitar: código $($x.codigo)"; if ($x.codigo -eq 0) { $quitados++ } }
            $lista += "$nom | $($d.Status) | presente: $($d.Present) | $id$r"
        }
    } catch { $lista += "error al revisar: $($_.Exception.Message)" }
    try { $sd = @(Get-CimInstance Win32_SystemDriver -Filter "Name='wintun'" -ErrorAction Stop); if ($sd.Count) { $lista += "controlador wintun: $($sd[0].State) ($($sd[0].Status))" } } catch { }
    try { $lista += "wintun.sys $((Get-Item (Join-Path $env:SystemRoot 'System32\drivers\wintun.sys') -ErrorAction Stop).VersionInfo.FileVersion)" } catch { }
    $E.wintun = $lista
    Evento 'info' "Adaptadores del túnel revisados: $(@($lista | Where-Object { $_ -like '*presente:*' }).Count); quitados $quitados (de TetherLibre o colgados)"
    return $quitados -gt 0
}

function Ultimas-Lanzador { try { return @([IO.File]::ReadAllLines((Join-Path $DirPrograma 'lanzador.log')) | Select-Object -Last 5) } catch { return @() } }

function Aviso-Tun { if ($E.bloqueoTun -ne [datetime]::MinValue) { return $E.tunMsg }; return '' }

function Tun-Funciona {
    $E.tunFallos = 0; $E.wintunLimpio = $false
    if ($E.bloqueoTun -eq [datetime]::MinValue) { return }
    $E.bloqueoTun = [datetime]::MinValue; Evento 'info' 'El adaptador de TetherLibre volvió a funcionar'
}

function Detener-Todo {
    Detener-PC
    Detener-Celular
    foreach ($k in @('cel', 'push')) { if ($Proc[$k] -and -not $Proc[$k].HasExited) { try { Stop-Process -Id $Proc[$k].Id -Force } catch { } }; $Proc[$k] = $null }
    $E.conns = @{}; $E.snap = @(); $S.desde = $null; $CelApps.activo = $false
    Guardar-Dia
}

function Reaplicar {
    Guardar-Ajustes
    # En plena partida (o con Modo juego puesto) no se rehace: sacaría al jugador. Paso lo aplica cuando termine.
    if ($Prio.partidaDesde -and $Proc.pc -and -not ($Proc.modo -eq 'monitor' -and -not $Ajustes.monitoreo)) {
        if (-not $E.redAppsPend) { Evento 'info' 'El cambio se aplica al terminar la partida (o al salir de Modo juego), para no cortar la conexión' }
        $E.redAppsPend = $true; return
    }
    if ($S.fase -eq 'conectado') { Detener-PC; Iniciar-PC 'celular'; Fase 'iniciando' 'Aplicando los ajustes' }
    elseif ($Proc.modo -eq 'monitor' -and $Ajustes.monitoreo) { Detener-PC; $E.monitorEspera = [datetime]::MinValue }
    # Túnel del celular a medio reconectar: «canal» lo reusaría con la configuración vieja (un bloqueo nuevo no se
    # aplicaría); queda pendiente y Paso lo rehace apenas esté «conectado».
    elseif ($Proc.modo -eq 'celular') { $E.redAppsPend = $true }
    if (-not $Ajustes.monitoreo -and $Proc.modo -eq 'monitor') { Detener-PC; Evento 'info' 'Monitoreo de red apagado' }
}

function Clash([string]$metodo, [string]$ruta) {
    $req = [Net.HttpWebRequest]::Create("http://127.0.0.1:$PuertoApi$ruta")
    $req.Method = $metodo; $req.Proxy = $null; $req.Timeout = 1500; $req.ReadWriteTimeout = 1500
    $req.Headers.Add('Authorization', "Bearer $($Ses.api)")
    $resp = $req.GetResponse()
    try { $sr = New-Object IO.StreamReader($resp.GetResponseStream(), $Utf8); return $sr.ReadToEnd() } finally { $resp.Close() }
}

# ======================= Consumo =======================
function Archivo-Dia([string]$f) { return (Join-Path $DirConsumo "$f.json") }

function Asegurar-Dia {
    $hoy = (Get-Date).ToString('yyyy-MM-dd')
    if ($Datos.dia -and $Datos.dia.fecha -eq $hoy) { return }
    if ($Datos.dia) {
        # Cambio de día: se guarda el día que termina y sus totales quedan en el resumen del historial.
        Guardar-Dia
        try { $Resumen[[string]$Datos.dia.fecha] = Resumir-Dia $Datos.dia; Guardar-Resumen } catch { }
        $Historial.fechasT = [datetime]::MinValue
    }
    $ruta = Archivo-Dia $hoy
    $d = A-Tabla (Leer-Json $ruta)
    if ($d -isnot [hashtable]) {
        # Leer-Json no distingue «no existe» de «dañado»: uno dañado se aparta, si no Guardar-Dia lo pisaría vacío.
        if (Test-Path -LiteralPath $ruta) { Apartar-Ilegible $ruta }
        $d = @{}
    }
    Normalizar-Dia $d
    $d.fecha = $hoy
    $Datos.dia = $d
}

function Guardar-Dia {
    if (-not $Datos.dia) { return }
    if ($E.appsCambio) { try { Escribir-Texto (Join-Path $DirDatos 'apps-conocidas.json') (ConvertTo-Json -InputObject $AppsConocidas -Compress); $E.appsCambio = $false } catch { } }
    try {
        # Las series por hora se guardan como listas simples de números.
        $c = @{}; foreach ($k in @($Datos.dia.Keys)) { $c[$k] = $Datos.dia[$k] }
        $h = @{}; foreach ($k in @($Datos.dia.horas.Keys)) { $h[$k] = [object[]]@(foreach ($x in $Datos.dia.horas[$k]) { [double]$x }) }
        $c.horas = $h; $c.horasCel = [object[]]@(foreach ($x in $Datos.dia.horasCel) { [double]$x })
        Escribir-Texto (Archivo-Dia $Datos.dia.fecha) (ConvertTo-Json -InputObject $c -Depth 6 -Compress)
    } catch { Evento 'error' "No se pudo guardar el consumo: $($_.Exception.Message)" }
}

function Sumar([hashtable]$tabla, [string]$clave, [double]$u, [double]$d) {
    $x = $tabla[$clave]
    if (-not $x) { $x = @{ u = 0.0; d = 0.0 }; $tabla[$clave] = $x }
    $x.u = [double]$x.u + $u; $x.d = [double]$x.d + $d
    return $x
}

function Datos-App([string]$p) {
    if (-not $p) { return @('Sin identificar', '') }
    $p = $p -replace '\s\([^)]*\)$', ''
    $n = ($p -split '[\\/]')[-1]
    if (-not $n) { $n = $p }
    return @($n, $p)
}

function Pid-Puerto([string]$red, [string]$puerto) {
    # PID dueño de un puerto local; si no está en la tabla y tiene más de 2 s, se pide releerla.
    $k = "$red|$puerto"
    if (-not $E.tablaPuertos.ContainsKey($k) -and $E.tablaPuertosT -ne [datetime]::MinValue -and ((Get-Date) -gt $E.tablaPuertosT.AddSeconds(-13))) { $E.tablaPuertosT = [datetime]::MinValue }
    [void](Dueno-Puerto $red $puerto)
    return $E.tablaPuertos[$k]
}
function Tabla-Puertos {
    # Dueño de cada puerto local según Windows (netstat) y nombre y ruta de cada proceso.
    $t = @{}
    $r = Ejecutar (Join-Path $env:SystemRoot 'System32\NETSTAT.EXE') @('-ano') 6000
    foreach ($l in ($r.texto -split "`r?`n")) {
        if ($l -match '^\s*(TCP|UDP)\s+\S*:(\d+)\s+\S+\s+(?:\S+\s+)?(\d+)\s*$') { $t["$($Matches[1].ToLower())|$($Matches[2])"] = [int]$Matches[3] }
    }
    $n = @{}; foreach ($p in Get-Process) { $n[[int]$p.Id] = @(($p.ProcessName + '.exe'), [string]$p.Path) }
    return @{ t = $t; n = $n }
}
function Leer-Puertos($sal, [string]$Defs) {
    . ([scriptblock]::Create($Defs))
    try { $sal.res = Tabla-Puertos } catch { $sal.error = $_.Exception.Message }
}
function Dueno-Puerto([string]$red, [string]$puerto) {
    # Respaldo cuando sing-box no supo qué programa abrió la conexión: dueño del puerto local según Windows (netstat).
    # Leer la tabla tarda (al arrancar, segundos): se relee en un hilo y mientras tanto se responde con la última.
    if ((Get-Date) -gt $E.tablaPuertosT -and -not $E.leyendoPuertos) {
        $E.leyendoPuertos = $true
        try {
        Diferir $null ${function:Leer-Puertos} @(, (Defs @('Citar', 'Ejecutar', 'Tabla-Puertos'))) {
            param($ctx, $sal)
            $E.leyendoPuertos = $false
            if ($sal.res) { $E.tablaPuertos = $sal.res.t; $E.nombresPid = $sal.res.n }
            $E.tablaPuertosT = (Get-Date).AddSeconds(15)
        }
        } catch { $E.leyendoPuertos = $false; throw }
    }
    $pid0 = $E.tablaPuertos["$red|$puerto"]
    if ($pid0 -and $pid0 -gt 4 -and $E.nombresPid[$pid0]) { return $E.nombresPid[$pid0] }
    return $null
}

function Medir {
    # Sin sing-box, o mientras arranca, Windows tarda hasta 2 s en rechazar la conexión: se reintenta cada 3 s, no en cada vuelta.
    if (-not $Proc.pc -or $Proc.pc.HasExited) { $E.apiLista = $false; return }
    if (-not $E.apiLista -and (Get-Date) -lt $E.apiProx) { return }
    try { $snap = (Clash 'GET' '/connections') | ConvertFrom-Json } catch { $E.apiLista = $false; $E.apiFallos++; $E.apiProx = (Get-Date).AddSeconds(3); return }
    $E.apiLista = $true; $E.apiVista = $true; $E.apiFallos = 0
    # Lo medido con los contadores de Windows no se mezcla con lo del túnel en la misma gráfica.
    if ($E.medicion -ne 'tunel') { $E.serie.Clear(); $E.serieApps.Clear(); $E.medicion = 'tunel' }
    Asegurar-Dia
    $ahora = Get-Date
    $nuevo = @{}; $su = 0.0; $sd = 0.0; $porApp = @{}; $protoNuevo = @{}; $appNuevo = @{}; $porSal = @{}; $saltoU = 0.0; $saltoD = 0.0
    $lista = New-Object Collections.ArrayList
    foreach ($c in @($snap.connections)) {
        if (-not $c) { continue }
        $id = [string]$c.id; $u = [double]$c.upload; $d = [double]$c.download
        $prev = $E.conns[$id]
        if ($prev) { $du = $u - $prev.u; $dd = $d - $prev.d } else { $du = $u; $dd = $d }
        if ($du -lt 0) { $du = 0 }; if ($dd -lt 0) { $dd = 0 }
        # La segunda vuelta del regulador del Wi-Fi (entrada interna «hacia-wifi») es el mismo tráfico: no se cuenta dos veces.
        # Las de «Medir velocidad» (también desde 127.0.0.1) sí se cuentan.
        $tipoEnt = [string]$c.metadata.type
        if ($tipoEnt -match 'hacia-wifi$' -or (-not $tipoEnt -and [string]$c.metadata.sourceIP -eq '127.0.0.1')) { $nuevo[$id] = @{ u = $u; d = $d }; $saltoU += $du; $saltoD += $dd; continue }
        $sal = switch -regex ([string]@($c.chains)[0]) { '^celular' { 'celular' } '^wifi' { 'wifi' } default { 'otra' } }
        $ps = $porSal[$sal]; if (-not $ps) { $ps = @(0.0, 0.0); $porSal[$sal] = $ps }; $ps[0] += $dd; $ps[1] += $du
        $nombre, $ruta = Datos-App ([string]$c.metadata.processPath)
        $ip = [string]$c.metadata.destinationIP
        $destino = if ($c.metadata.host) { [string]$c.metadata.host } else { $ip }
        $red = [string]$c.metadata.network; $pto = [string]$c.metadata.destinationPort
        if ($nombre -eq 'powershell.exe') {
            $ap = $E.connApp[$id]
            if (-not $ap) { try { if ((Pid-Puerto $red ([string]$c.metadata.sourcePort)) -eq $PID) { $ap = @('TetherLibre (motor)', $ruta) } } catch { } }
            # Mientras se relee la tabla de puertos no se sabe si es el motor: la conexión se cuenta entera en la vuelta siguiente.
            if (-not $ap -and $E.leyendoPuertos) { $ps[0] -= $dd; $ps[1] -= $du; if ($prev) { $nuevo[$id] = $prev }; $su += $du; $sd += $dd; continue }
            if ($ap) { $nombre = $ap[0]; $appNuevo[$id] = $ap }
        }
        if (-not $c.metadata.processPath) {
            $ap = $E.connApp[$id]
            if (-not $ap) { try { $ap = Dueno-Puerto $red ([string]$c.metadata.sourcePort) } catch { } }
            if ($ap) { $nombre = $ap[0]; $ruta = $ap[1]; $appNuevo[$id] = $ap }
        }
        # Protocolo que reconoció sing-box (se busca por la dirección de origen y se fija a la conexión).
        $pi = $E.connProto[$id]
        if (-not $pi) {
            $src = [string]$c.metadata.sourceIP; $sp = [string]$c.metadata.sourcePort
            $x = $Protos[$(if ($src -match ':') { "[$src]:$sp" } else { "${src}:$sp" })]
            $ini = [DateTime]::MinValue; [void][DateTime]::TryParse([string]$c.start, [ref]$ini)
            if ($x -and [math]::Abs(($x.t - $ini.ToLocalTime()).TotalSeconds) -lt 30) { $pi = @{ p = [string]$x.p; c = [string]$x.c } }
            elseif (($ahora - $ini.ToLocalTime()).TotalSeconds -gt 5) { $pi = @{ p = (Proto-Puerto $red $pto); c = '' } }
        }
        if ($pi) { $protoNuevo[$id] = $pi }
        if (-not $prev -and ($Revision.malIp.Count -or $Revision.malDom.Count -or $Revision.malRed.Count)) { try { Revisar-Destino $nombre $destino $ip } catch { } }
        $proto = if ($pi) { $pi.p } else { Proto-Puerto $red $pto }
        if (-not $prev) {
            $xp = Sumar $Datos.dia.protos $proto 0 0; $xp.n = [int]$xp.n + 1
        }
        $ck = "$red|$ip|$pto"
        if ($ip -and ($null -eq $prev -or $du -gt 0 -or $dd -gt 0)) {
            if (-not $Datos.dia.conv.ContainsKey($ck) -and $Datos.dia.conv.Count -ge 2000) { $ck = '(otras)' }
            $cv = Sumar $Datos.dia.conv $ck $du $dd
            # La fila «(otras)» junta miles de conversaciones: no lleva servidor (si no, Servidores le sumaba todas a uno solo).
            if (-not $cv.ip) { $cv.ip = $(if ($ck -eq '(otras)') { '(otras)' } else { $ip }); $cv.pt = $pto; $cv.p = $proto; $cv.h = $(if ($ck -eq '(otras)') { '' } else { $destino }); $cv.apps = @(); $cv.n = 0; $cv.t1 = $ahora.ToString('yyyy-MM-ddTHH:mm:ss') }
            if (-not $prev) { $cv.n = [int]$cv.n + 1 }
            if ($cv.p -ne $proto -and $cv.p -in @('tcp', 'udp')) { $cv.p = $proto }
            if ($destino -ne $ip -and $ck -ne '(otras)') { $cv.h = $destino }
            if (@($cv.apps) -notcontains $nombre -and @($cv.apps).Count -lt 6) { $cv.apps = @($cv.apps) + $nombre }
            $cv.t2 = $ahora.ToString('yyyy-MM-ddTHH:mm:ss')
        }
        if ($du -gt 0 -or $dd -gt 0) {
            $pa = $porApp[$nombre]; if (-not $pa) { $pa = @(0.0, 0.0); $porApp[$nombre] = $pa }; $pa[0] += $dd; $pa[1] += $du
            [void](Sumar $Datos.dia.protos $proto $du $dd)
            $a = Sumar $Datos.sesion $nombre $du $dd; $a.r = $ruta
            $a = Sumar $Datos.dia.apps $nombre $du $dd; $a.r = $ruta
            # Con dos redes, solo lo que sale por el celular cuenta como datos del celular (límites incluidos).
            if ($Proc.modo -eq 'celular' -and ($sal -eq 'celular' -or -not $Red2.iface)) { [void](Sumar $Datos.dia.appsCel $nombre $du $dd) }
            if (-not $AppsConocidas.ContainsKey($nombre)) {
                $AppsConocidas[$nombre] = (Get-Date).ToString('yyyy-MM-dd'); $E.appsCambio = $true
                if ($E.appsListas -and $Ajustes.alertaNueva -and $nombre -notin @('Sin identificar', 'Conexiones breves', 'TetherLibre (motor)')) { Alerta 'aviso' "Primera vez que $nombre usa internet$(if ($ruta -and $ruta -ne $nombre) { " ($ruta)" })." "apps?buscar=$([uri]::EscapeDataString($nombre))" }
            }
            # El tope del historial va en su propia variable: $destino sigue siendo el servidor real para la lista en vivo.
            $hk = $destino; if (-not $Datos.dia.hosts.ContainsKey($hk) -and $Datos.dia.hosts.Count -ge 3000) { $hk = '(otros destinos)' }
            $h = Sumar $Datos.dia.hosts $hk $du $dd
            $h.t = $ahora.ToString('yyyy-MM-ddTHH:mm:ss')
            if (-not $h.ips) { $h.ips = @() }; if (-not $h.apps) { $h.apps = @() }
            if ($ip -and @($h.ips) -notcontains $ip -and @($h.ips).Count -lt 8) { $h.ips = @($h.ips) + $ip }
            if (@($h.apps) -notcontains $nombre -and @($h.apps).Count -lt 8) { $h.apps = @($h.apps) + $nombre }
            # Consumo de cada aplicación con cada servidor (para ver los servidores de una sola aplicación).
            $ak = "$nombre|$hk"
            if (-not $Datos.dia.ah.ContainsKey($ak) -and $Datos.dia.ah.Count -ge 6000) { $ak = "$nombre|(otros destinos)" }
            $x = Sumar $Datos.dia.ah $ak $du $dd; $x.t = $h.t
            if (-not $prev -or ([double]$prev.u -eq 0 -and [double]$prev.d -eq 0)) { $x.n = [int]$x.n + 1 }
            if (-not $x.ips) { $x.ips = @() }; if (-not $x.pt) { $x.pt = @() }
            if ($ip -and @($x.ips) -notcontains $ip -and @($x.ips).Count -lt 4) { $x.ips = @($x.ips) + $ip }
            if ($pto -and @($x.pt) -notcontains $pto -and @($x.pt).Count -lt 6) { $x.pt = @($x.pt) + $pto }
        }
        $su += $du; $sd += $dd
        $nuevo[$id] = @{ u = $u; d = $d }
        [void]$lista.Add([ordered]@{ id = $id; app = $nombre; ruta = $ruta; host = $destino; ip = $ip
            puerto = $pto; red = $red; u = $u; d = $d; inicio = [string]$c.start; proto = $proto; salida = $sal; visto = [bool]$c.metadata.processPath; origen = [string]$c.metadata.sourcePort; cliente = $(if ($pi) { $pi.c } else { '' }) })
    }
    $E.conns = $nuevo; $E.snap = $lista; $E.connProto = $protoNuevo; $E.connApp = $appNuevo
    $tu = [double]$snap.uploadTotal; $td = [double]$snap.downloadTotal
    if ($null -ne $T.ultU -and $tu -ge $T.ultU -and $td -ge $T.ultD) { $du = $tu - $T.ultU; $dd = $td - $T.ultD } else { $du = $tu; $dd = $td }
    $du = [math]::Max(0.0, $du - $saltoU); $dd = [math]::Max(0.0, $dd - $saltoD)
    $ru = [math]::Max(0.0, $du - $su); $rd = [math]::Max(0.0, $dd - $sd)
    if ($ru -gt 0 -or $rd -gt 0) {
        [void](Sumar $Datos.sesion 'Conexiones breves' $ru $rd)
        [void](Sumar $Datos.dia.apps 'Conexiones breves' $ru $rd)
    }
    $dt = [math]::Max(0.2, ($ahora - $T.ultT).TotalSeconds)
    $T.ultU = $tu; $T.ultD = $td; $T.ultT = $ahora; $T.sesU += $du; $T.sesD += $dd
    # Datos del celular: todo lo medido con una sola red; con dos redes, solo lo que salió por el celular.
    # Lo que no se pudo atribuir a una conexión («Conexiones breves») cuenta para el celular si las descargas van por él.
    $cu = $du; $cd = $dd; if ($Red2.iface) { $x = $porSal['celular']; $cd = $(if ($x) { $x[0] } else { 0 }); $cu = $(if ($x) { $x[1] } else { 0 }); if ($Red2.masivo -eq 'celular') { $cd += $rd; $cu += $ru } }
    if ($Proc.modo -eq 'celular') { $T.celU += $cu; $T.celD += $cd; [void](Sumar $Datos.dia 'cel' $cu $cd) }
    [void]$E.serie.Add(@{ u = [math]::Round($du / $dt); d = [math]::Round($dd / $dt) })
    $vs = { param($k) $x = $porSal[$k]; if ($x) { @{ d = [math]::Round($x[0] / $dt); u = [math]::Round($x[1] / $dt) } } else { @{ d = 0; u = 0 } } }
    [void]$E.serieSal.Add(@{ celular = (& $vs 'celular'); wifi = (& $vs 'wifi') }); while ($E.serieSal.Count -gt 180) { $E.serieSal.RemoveAt(0) }
    if ($ru -gt 0 -or $rd -gt 0) { $pa = $porApp['Conexiones breves']; if (-not $pa) { $pa = @(0.0, 0.0); $porApp['Conexiones breves'] = $pa }; $pa[0] += $rd; $pa[1] += $ru }
    [void]$E.serieApps.Add(@{ t = $ahora.ToString('HH:mm:ss'); dt = $dt; a = $porApp })
    $hh = 2 * $ahora.Hour
    foreach ($k in @($porApp.Keys)) {
        $kk = $k; if (-not $Datos.dia.horas.ContainsKey($kk) -and $Datos.dia.horas.Count -ge 80) { $kk = '(otras)' }
        $a = $Datos.dia.horas[$kk]; if (-not $a) { $a = [Array]::CreateInstance([double], 48); $Datos.dia.horas[$kk] = $a }
        $a[$hh] += [double]$porApp[$k][0]; $a[$hh + 1] += [double]$porApp[$k][1]
    }
    if ($Proc.modo -eq 'celular') { $Datos.dia.horasCel[$hh] += $cd; $Datos.dia.horasCel[$hh + 1] += $cu }
    while ($E.serieApps.Count -gt 300) { $E.serieApps.RemoveAt(0) }
    while ($E.serie.Count -gt 180) { $E.serie.RemoveAt(0) }
    if ($ahora -ge $T.guardar) { Guardar-Dia; $T.guardar = $ahora.AddSeconds(90) }
    Cortar-Bloqueadas
}

# ======================= Historial =======================
function Texto-T($v) { if ($v -is [datetime]) { return $v.ToString('yyyy-MM-ddTHH:mm:ss') }; return [string]$v }
function A-Serie($v) {
    # Acepta la lista de 48 valores o, si Windows PowerShell la guardó envuelta, el objeto {value, Count}.
    $a = [Array]::CreateInstance([double], 48)
    if ($v -is [hashtable] -and $v.ContainsKey('value')) { $v = $v['value'] }
    elseif ($v -is [Management.Automation.PSCustomObject] -and $v.PSObject.Properties['value']) { $v = $v.value }
    if ($null -ne $v) { $l = @($v); for ($i = 0; $i -lt [math]::Min(48, $l.Count); $i++) { try { $a[$i] = [double]$l[$i] } catch { } } }
    return , $a
}
function Acum-Vacio { return @{ apps = @{}; hosts = @{}; protos = @{}; conv = @{}; ah = @{}; horas = @{}; horasCel = ([Array]::CreateInstance([double], 48)); cel = @{ u = 0.0; d = 0.0 } } }
function Normalizar-Dia($d) {
    foreach ($k in @('apps', 'hosts', 'protos', 'conv', 'ah', 'appsCel', 'horas')) { if ($d[$k] -isnot [hashtable]) { $d[$k] = @{} } }
    if ($d.cel -isnot [hashtable]) { $d.cel = @{ u = 0.0; d = 0.0 } }
    foreach ($k in @($d.horas.Keys)) { $d.horas[$k] = A-Serie $d.horas[$k] }
    $d.horasCel = A-Serie $d.horasCel
}
function Unir-Lista($a, $b, [int]$max) {
    $r = New-Object Collections.ArrayList
    foreach ($x in @(@($a) + @($b))) { if ($x -and $r.Count -lt $max -and -not $r.Contains($x)) { [void]$r.Add($x) } }
    return , $r.ToArray()
}
function Agregar-Dia($acum, $d) {
    # Suma un día (o un periodo ya sumado) al acumulado, sin compartir tablas con el original.
    foreach ($k in @($d.apps.Keys)) { $o = $d.apps[$k]; $x = Sumar $acum.apps $k ([double]$o.u) ([double]$o.d); if ($o.r) { $x.r = [string]$o.r } }
    foreach ($k in @($d.protos.Keys)) { $o = $d.protos[$k]; $x = Sumar $acum.protos $k ([double]$o.u) ([double]$o.d); $x.n = [int]$x.n + [int]$o.n }
    foreach ($k in @($d.hosts.Keys)) {
        $o = $d.hosts[$k]; $x = Sumar $acum.hosts $k ([double]$o.u) ([double]$o.d)
        $x.ips = Unir-Lista $x.ips $o.ips 8; $x.apps = Unir-Lista $x.apps $o.apps 8
        $t = Texto-T $o.t; if ($t -gt [string]$x.t) { $x.t = $t }
    }
    foreach ($k in @($d.ah.Keys)) {
        $o = $d.ah[$k]; $x = Sumar $acum.ah $k ([double]$o.u) ([double]$o.d); $x.n = [int]$x.n + [int]$o.n
        $x.ips = Unir-Lista $x.ips $o.ips 4; $x.pt = Unir-Lista $x.pt $o.pt 6
        $t = Texto-T $o.t; if ($t -gt [string]$x.t) { $x.t = $t }
    }
    foreach ($k in @($d.conv.Keys)) {
        $o = $d.conv[$k]; $x = Sumar $acum.conv $k ([double]$o.u) ([double]$o.d)
        if (-not $x.ip) { $x.ip = [string]$o.ip; $x.pt = [string]$o.pt; $x.p = [string]$o.p; $x.h = [string]$o.h; $x.n = 0; $x.t1 = Texto-T $o.t1; $x.t2 = '' }
        elseif ($x.p -in @('tcp', 'udp') -and $o.p -and $o.p -notin @('tcp', 'udp')) { $x.p = [string]$o.p }
        if ($o.h -and $o.h -ne $o.ip) { $x.h = [string]$o.h }
        $x.apps = Unir-Lista $x.apps $o.apps 6; $x.n = [int]$x.n + [int]$o.n
        $t1 = Texto-T $o.t1; $t2 = Texto-T $o.t2
        if ($t1 -and $t1 -lt [string]$x.t1) { $x.t1 = $t1 }
        if ($t2 -gt [string]$x.t2) { $x.t2 = $t2 }
    }
    foreach ($k in @($d.horas.Keys)) {
        $a = $acum.horas[$k]; if (-not $a) { $a = [Array]::CreateInstance([double], 48); $acum.horas[$k] = $a }
        $v = $d.horas[$k]; for ($i = 0; $i -lt 48; $i++) { $a[$i] += $v[$i] }
    }
    for ($i = 0; $i -lt 48; $i++) { $acum.horasCel[$i] += $d.horasCel[$i] }
    $acum.cel.u = [double]$acum.cel.u + [double]$d.cel.u; $acum.cel.d = [double]$acum.cel.d + [double]$d.cel.d
}
function Recortar($acum) {
    # Un periodo largo junta muchos destinos: se guardan los mayores y el resto se suma en una sola fila.
    foreach ($par in @(@('hosts', 3000, '(otros destinos)'), @('conv', 2000, '(otras)'), @('ah', 6000, '(otras)|(otros destinos)'))) {
        $t = $acum[$par[0]]; if ($t.Count -le $par[1]) { continue }
        $orden = @($t.Keys | Where-Object { $_ -ne $par[2] } | Sort-Object { - ([double]$t[$_].u + [double]$t[$_].d) })
        $resto = $t[$par[2]]; if (-not $resto) { $resto = @{ u = 0.0; d = 0.0; n = 0 } }
        for ($i = $par[1] - 1; $i -lt $orden.Count; $i++) {
            $o = $t[$orden[$i]]; $resto.u = [double]$resto.u + [double]$o.u; $resto.d = [double]$resto.d + [double]$o.d; $resto.n = [int]$resto.n + [int]$o.n
            $t.Remove($orden[$i])
        }
        if ($par[0] -eq 'conv') { $resto.ip = '(otras)'; $resto.pt = ''; $resto.p = ''; $resto.h = ''; $resto.apps = @() } elseif ($par[0] -eq 'ah') { $resto.ips = @(); $resto.pt = @() } else { $resto.ips = @(); $resto.apps = @() }
        $t[$par[2]] = $resto
    }
}
function Resumir-Dia($d) {
    # Totales del día y de sus 40 aplicaciones mayores (para el historial del panel y la gráfica por día).
    $u = 0.0; $dd = 0.0; $apps = @{}; $ou = 0.0; $od = 0.0; $i = 0
    foreach ($k in @($d.apps.Keys | Sort-Object { - ([double]$d.apps[$_].u + [double]$d.apps[$_].d) })) {
        $o = $d.apps[$k]; $u += [double]$o.u; $dd += [double]$o.d
        if ($i -lt 40) { $apps[$k] = @([double]$o.d, [double]$o.u) } else { $od += [double]$o.d; $ou += [double]$o.u }
        $i++
    }
    if ($od -gt 0 -or $ou -gt 0) { $apps['(otras)'] = @($od, $ou) }
    return @{ u = $u; d = $dd; cu = [double]$d.cel.u; cd = [double]$d.cel.d; apps = $apps; horas = ($d.horas.Count -gt 0) }
}
function Defs([string[]]$nombres) {
    # Los hilos no ven las funciones del motor: se les pasa su texto.
    return (($nombres | ForEach-Object { "function $_ {$((Get-Item "function:$_").Definition)}" }) -join "`n")
}
function Defs-Historial { return (Defs @('A-Tabla', 'A-Serie', 'Texto-T', 'Sumar', 'Unir-Lista', 'Acum-Vacio', 'Normalizar-Dia', 'Agregar-Dia', 'Recortar', 'Resumir-Dia')) }
$LectorDias = {
    param($Hist, $Hilos, [string]$Defs, [string]$dir, [string]$clave, [bool]$sumar, [string[]]$fechas)
    . ([scriptblock]::Create($Defs))
    $acum = Acum-Vacio
    foreach ($f in $fechas) {
        if ($Hilos.parar) { return }
        $ruta = Join-Path $dir "$f.json"
        if (-not [IO.File]::Exists($ruta)) { continue }
        $d = $null
        try { $d = A-Tabla ([IO.File]::ReadAllText($ruta, (New-Object Text.UTF8Encoding $false)) | ConvertFrom-Json) } catch { }
        if ($d -isnot [hashtable]) { $Hist.ilegibles[$f] = $true; continue }
        Normalizar-Dia $d
        $Hist.resumenNuevo[$f] = Resumir-Dia $d
        if ($sumar) { Agregar-Dia $acum $d }
    }
    if ($sumar) { Recortar $acum; $Hist.listo[$clave] = $acum }
}
$Juntador = {
    param($sal, [string]$Defs, $pas, $dia)
    . ([scriptblock]::Create($Defs))
    # Hoy sigue sumando en el bucle mientras se copia: si una tabla cambió a mitad de la copia, se copia otra vez.
    for ($i = 1; ; $i++) {
        try { $hoy = Acum-Vacio; Agregar-Dia $hoy $dia; break } catch { if ($i -ge 5) { throw }; Start-Sleep -Milliseconds 50 }
    }
    $a = Acum-Vacio; Agregar-Dia $a $pas; Agregar-Dia $a $hoy
    $sal.datos = $a
}
function Cargar-Resumen { $t = A-Tabla (Leer-Json $ArchResumen); if ($t -is [hashtable]) { $script:Resumen = $t } }
function Guardar-Resumen { try { Escribir-Texto $ArchResumen (ConvertTo-Json -InputObject $Resumen -Depth 6 -Compress) } catch { } }
function Fechas-Guardadas {
    if ((Get-Date) -lt $Historial.fechasT) { return $Historial.fechas }
    $Historial.fechas = @(Get-ChildItem -Path $DirConsumo -Filter '*.json' -File -ErrorAction SilentlyContinue | ForEach-Object { $_.BaseName } |
        Where-Object { $_ -match '^\d{4}-\d{2}-\d{2}$' } | Sort-Object)
    $Historial.fechasT = (Get-Date).AddSeconds(60)
    return $Historial.fechas
}
function Rango-Valido([string]$r, [bool]$sesion) {
    if ($r -in @('hoy', 'ayer', '7d', '30d', 'todo') -or ($sesion -and $r -eq 'sesion')) { return $r }
    $f = [datetime]::MinValue
    if ($r -match '^\d{4}-\d{2}-\d{2}$' -and [datetime]::TryParseExact($r, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$f)) { return $r }
    return 'hoy'
}
function Dias-Rango([string]$r) {
    # Días guardados que entran en el periodo (sin hoy) y si el periodo incluye hoy.
    $ahora = Get-Date; $hoy = $ahora.ToString('yyyy-MM-dd'); $hay = @(Fechas-Guardadas)
    $n = switch ($r) { 'ayer' { 1 } '7d' { 6 } '30d' { 29 } default { 0 } }
    $l = if ($r -eq 'todo') { $hay } elseif ($r -match '^\d{4}-\d{2}-\d{2}$') { @($r) } elseif ($n) { @($n..1 | ForEach-Object { $ahora.AddDays(-$_).ToString('yyyy-MM-dd') }) } else { @() }
    return @{ pasadas = [string[]]@($l | Where-Object { $_ -ne $hoy -and $hay -contains $_ }); hoy = ($r -in @('hoy', 'sesion', '7d', '30d', 'todo') -or $r -eq $hoy) }
}
function Pedir-Lectura([string]$clave, [bool]$sumar, [string[]]$fechas) {
    if ($Historial.actual -eq $clave) { return }
    foreach ($t in $Historial.cola) { if ($t.clave -eq $clave) { return } }
    [void]$Historial.cola.Add(@{ clave = $clave; sumar = $sumar; fechas = $fechas })
}
function Pasado([string[]]$fechas) {
    # Lo ya sumado de esos días; si todavía no está, se pide al lector en segundo plano.
    if (-not $fechas -or -not $fechas.Count) { return $null }
    $clave = $fechas -join ','
    $a = $Historial.listo[$clave]
    if ($a) { [void]$Historial.orden.Remove($clave); [void]$Historial.orden.Add($clave); return $a }
    Pedir-Lectura $clave $true $fechas
    $E.cargando = $fechas.Count
    return $null
}
function Revisar-Historial {
    Revisar-Juntando
    $h = $Historial.hilo
    if ($h) {
        if (-not $h.asinc.IsCompleted) { return }
        try { [void]$h.ps.EndInvoke($h.asinc) } catch { Evento 'error' "No se pudo leer el historial: $($_.Exception.Message)" }
        try { $h.ps.Dispose() } catch { }
        $Historial.hilo = $null
        if ($Historial.actual -and $Historial.listo.ContainsKey($Historial.actual)) { [void]$Historial.orden.Remove($Historial.actual); [void]$Historial.orden.Add($Historial.actual) }
        $Historial.actual = $null
        while ($Historial.orden.Count -gt 3) { $k = $Historial.orden[0]; $Historial.orden.RemoveAt(0); $Historial.listo.Remove($k) }
        if ($Historial.resumenNuevo.Count) {
            foreach ($k in @($Historial.resumenNuevo.Keys)) { $Resumen[$k] = $Historial.resumenNuevo[$k] }
            $Historial.resumenNuevo.Clear(); Guardar-Resumen
        }
    }
    if ($Historial.cola.Count) {
        $t = $Historial.cola[0]; $Historial.cola.RemoveAt(0)
        $Historial.actual = $t.clave
        $Historial.hilo = Iniciar-Hilo $LectorDias @($Historial, $Hilos, (Defs-Historial), $DirConsumo, $t.clave, $t.sumar, [string[]]$t.fechas)
    }
}
function Revisar-Juntando {
    # La suma que dejó el Juntador pasa a ser la del periodo (si no se borró el historial mientras tanto).
    $j = $Historial.juntando
    if ($j -and $j.asinc.IsCompleted) {
        try { [void]$j.ps.EndInvoke($j.asinc) } catch { Evento 'error' "No se pudo juntar el periodo del historial: $($_.Exception.Message)" }
        Liberar-Hilo $j; $Historial.juntando = $null
        if ($j.sal.datos -and -not $j.viejo) { $Historial.combinado = @{ clave = $j.clave; t = (Get-Date); datos = $j.sal.datos } }
    }
}
function Periodo([string]$rango, [bool]$ya) {
    # Junta los días del periodo: lo ya sumado de los días anteriores y lo de hoy, en vivo. Juntar un periodo largo tarda
    # segundos: lo hace un hilo y mientras tanto se responde con la última suma de ese periodo (si tiene más de un minuto,
    # avisando que carga) o con hoy, avisando que carga. Con $ya (la revisión de seguridad) se junta aquí mismo, como antes.
    $p = Dias-Rango $rango
    $pas = Pasado $p.pasadas
    if (-not $p.hoy) { if ($pas) { return $pas }; return (Acum-Vacio) }
    Asegurar-Dia
    if (-not $pas) { return $Datos.dia }
    $clave = "$rango|$($Datos.dia.fecha)"
    $c = $Historial.combinado
    if ($c.clave -eq $clave -and ((Get-Date) - $c.t).TotalSeconds -lt 10) { return $c.datos }
    if ($ya) {
        $a = Acum-Vacio; Agregar-Dia $a $pas; Agregar-Dia $a $Datos.dia
        $Historial.combinado = @{ clave = $clave; t = (Get-Date); datos = $a }
        return $a
    }
    if (-not $Historial.juntando) {
        $sal = [hashtable]::Synchronized(@{})
        $h = Iniciar-Hilo $Juntador @($sal, (Defs-Historial), $pas, $Datos.dia)
        $h.sal = $sal; $h.clave = $clave; $Historial.juntando = $h
    }
    if ($c.clave -eq $clave) { if (((Get-Date) - $c.t).TotalSeconds -gt 60) { $E.cargando = [math]::Max(1, $p.pasadas.Count) }; return $c.datos }
    $E.cargando = [math]::Max(1, $p.pasadas.Count)
    return $Datos.dia
}
function Con-Carga($lista) { return [ordered]@{ lista = $lista; cargando = [int]$E.cargando } }

function Lista-Apps([string]$rango = 'hoy') {
    if ($rango -eq 'sesion') { $tabla = $Datos.sesion } else { $tabla = (Periodo $rango).apps }
    $activas = @{}
    if ((Dias-Rango $rango).hoy) { foreach ($c in $E.snap) { $activas[$c.app] = 1 + [int]$activas[$c.app] } }
    $bloq = @($Ajustes.bloqueadas)
    $r = New-Object Collections.ArrayList
    foreach ($k in @($tabla.Keys)) {
        [void]$r.Add([ordered]@{ app = $k; ruta = [string]$tabla[$k].r; u = [double]$tabla[$k].u; d = [double]$tabla[$k].d
                                 activas = [int]$activas[$k]; bloqueada = ($bloq -contains $k)
                                 cel = $(if ($Datos.dia.appsCel[$k]) { [double]$Datos.dia.appsCel[$k].u + [double]$Datos.dia.appsCel[$k].d } else { 0 })
                                 limite = $(if ($Ajustes.limitesApp -and $Ajustes.limitesApp.ContainsKey($k)) { [double]$Ajustes.limitesApp[$k] } else { $null }); limitada = $E.bloqueoLimite.ContainsKey($k)
                                 red = $(if ($Ajustes.redApps -and $Ajustes.redApps.ContainsKey($k)) { [string]$Ajustes.redApps[$k] } else { '' }) })
    }
    foreach ($b in $bloq) { if (-not $tabla.ContainsKey($b)) { [void]$r.Add([ordered]@{ app = $b; ruta = ''; u = 0; d = 0; activas = 0; bloqueada = $true; red = $(if ($Ajustes.redApps -and $Ajustes.redApps.ContainsKey($b)) { [string]$Ajustes.redApps[$b] } else { '' }) }) } }
    foreach ($k in @(if ($Ajustes.redApps) { $Ajustes.redApps.Keys })) { if (-not $tabla.ContainsKey($k) -and $bloq -notcontains $k) { [void]$r.Add([ordered]@{ app = $k; ruta = ''; u = 0; d = 0; activas = 0; bloqueada = $false; red = [string]$Ajustes.redApps[$k] }) } }
    return , @($r | Sort-Object { - ($_.u + $_.d) })
}

function Lista-Hosts([string]$rango = 'hoy', [string]$app = '') {
    # Servidores del periodo con sus conexiones, puertos y protocolos; con una aplicación, solo lo que habló esa aplicación.
    $per = Periodo $rango
    $info = @{}
    foreach ($c in @($per.conv.Values)) {
        if ($app -and @($c.apps) -notcontains $app) { continue }
        # Días guardados antes de 10v pueden traer la fila «(otras)» con el servidor de su primera conversación.
        $hk = if ($c.h -and $c.ip -ne '(otras)') { [string]$c.h } else { [string]$c.ip }
        $z = $info[$hk]; if (-not $z) { $z = @{ n = 0; pts = New-Object Collections.ArrayList; ps = New-Object Collections.ArrayList }; $info[$hk] = $z }
        $z.n += [int]$c.n
        $pp = "$($c.pt)"; if ($pp -and -not $z.pts.Contains($pp) -and $z.pts.Count -lt 6) { [void]$z.pts.Add($pp) }
        $pr = "$($c.p)"; if ($pr -and -not $z.ps.Contains($pr) -and $z.ps.Count -lt 4) { [void]$z.ps.Add($pr) }
    }
    $r = New-Object Collections.ArrayList; $aprox = $false
    if ($app) {
        $pre = "$app|"
        foreach ($k in @($per.ah.Keys)) {
            if (-not $k.StartsWith($pre)) { continue }
            $o = $per.ah[$k]; $hk = $k.Substring($pre.Length); $z = $info[$hk]
            $ps0 = if ($z) { [object[]]$z.ps.ToArray() } else { [object[]]@() }
            [void]$r.Add([ordered]@{ host = $hk; ips = [object[]]@($o.ips); apps = [object[]]@($app); u = [double]$o.u; d = [double]$o.d; t = (Texto-T $o.t)
                n = [int]$o.n; puertos = [object[]]@($o.pt); protos = $ps0 })
        }
        if (-not $r.Count) {
            # Días guardados antes de esta versión: se muestran los servidores que usó la aplicación, con el total del servidor.
            $aprox = $true
            foreach ($k in @($per.hosts.Keys)) {
                $o = $per.hosts[$k]; if (@($o.apps) -notcontains $app) { continue }; $z = $info[$k]
                $pt0 = if ($z) { [object[]]$z.pts.ToArray() } else { [object[]]@() }; $ps0 = if ($z) { [object[]]$z.ps.ToArray() } else { [object[]]@() }
                [void]$r.Add([ordered]@{ host = $k; ips = [object[]]@($o.ips); apps = [object[]]@($o.apps); u = [double]$o.u; d = [double]$o.d; t = (Texto-T $o.t)
                    n = $(if ($z) { $z.n } else { 0 }); puertos = $pt0; protos = $ps0 })
            }
        }
    } else {
        foreach ($k in @($per.hosts.Keys)) {
            $o = $per.hosts[$k]; $z = $info[$k]
            $pt0 = if ($z) { [object[]]$z.pts.ToArray() } else { [object[]]@() }; $ps0 = if ($z) { [object[]]$z.ps.ToArray() } else { [object[]]@() }
            [void]$r.Add([ordered]@{ host = $k; ips = [object[]]@($o.ips); apps = [object[]]@($o.apps); u = [double]$o.u; d = [double]$o.d; t = (Texto-T $o.t)
                n = $(if ($z) { $z.n } else { 0 }); puertos = $pt0; protos = $ps0 })
        }
    }
    $lista = @($r | Sort-Object { - ($_.u + $_.d) } | Select-Object -First 5000)
    return [ordered]@{ lista = $lista; aproximado = $aprox; total = $r.Count }
}

# ======================= Acciones =======================
function Alerta([string]$tipo, [string]$msg, [string]$ir = '', [string]$seguro = '') {
    # Evento que además se avisa en el panel y junto al reloj; $ir es la sección del panel donde se puede actuar y $seguro,
    # la clave con que el aviso se puede marcar como seguro.
    Evento $tipo $msg
    $E.alertaId++
    $a = [ordered]@{ id = $E.alertaId; t = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss'); msg = $msg; tipo = $tipo; ir = $ir }
    if ($seguro) { $a.seguro = $seguro }
    [void]$E.alertas.Add($a)
    while ($E.alertas.Count -gt 20) { $E.alertas.RemoveAt(0) }
}
function Cargar-AppsConocidas {
    $t = A-Tabla (Leer-Json (Join-Path $DirDatos 'apps-conocidas.json'))
    if ($t -is [hashtable]) { foreach ($k in $t.Keys) { $AppsConocidas[$k] = $t[$k] } }
    foreach ($f in @($Resumen.Keys)) { $ap = $Resumen[$f].apps; if ($ap -is [hashtable]) { foreach ($k in $ap.Keys) { if (-not $AppsConocidas.ContainsKey($k)) { $AppsConocidas[$k] = $f } } } }
    if ($Datos.dia) { foreach ($k in @($Datos.dia.apps.Keys)) { if (-not $AppsConocidas.ContainsKey($k)) { $AppsConocidas[$k] = $Datos.dia.fecha } } }
    $E.appsListas = $true; $E.appsCambio = $true
}
function Inicio-Ciclo([int]$corte) {
    $h = (Get-Date).Date; $d = New-Object DateTime($h.Year, $h.Month, [math]::Min([math]::Max($corte, 1), 28))
    if ($h.Day -lt $corte) { $d = $d.AddMonths(-1) }
    return $d.ToString('yyyy-MM-dd')
}
function Revisar-Limites {
    # Límites de datos del celular (por día y por ciclo del plan) y por aplicación.
    if ($E.limT -and (Get-Date) -lt $E.limT) { return }
    $E.limT = (Get-Date).AddSeconds(10)
    Asegurar-Dia
    $hoyF = [string]$Datos.dia.fecha; $l = $Ajustes.limiteCel; $mb = 1048576
    $dia = ([double]$Datos.dia.cel.u + [double]$Datos.dia.cel.d) / $mb
    $ini = Inicio-Ciclo ([int]$l.corte); $mes = $dia
    foreach ($f in @($Resumen.Keys)) { if ($f -ge $ini -and $f -lt $hoyF) { $r = $Resumen[$f]; $mes += ([double]$r.cu + [double]$r.cd) / $mb } }
    $E.limite = [ordered]@{ dia = [math]::Round($dia, 1); mes = [math]::Round($mes, 1); desde = $ini; topeDia = [double]$l.dia; topeMes = [double]$l.mes; accion = [string]$l.accion }
    foreach ($par in @(@('dia', $dia, [double]$l.dia, 'hoy', $hoyF), @('mes', $mes, [double]$l.mes, "desde el $ini", $ini))) {
        if ($par[2] -le 0) { continue }
        $pct = $par[1] / $par[2]; $clave = "$($par[0])|$($par[4])|$($par[2])"
        if ($pct -ge 1 -and $E.avisosLimite[$clave] -ne 100) {
            $E.avisosLimite[$clave] = 100
            Alerta 'aviso' "Límite de datos del celular alcanzado: $([math]::Round($par[1])) MB $($par[3]) (límite $($par[2]) MB)." 'apps?celular=1'
            if ($l.accion -eq 'apagar' -and $S.quiere) { $S.quiere = $false; Evento 'aviso' 'Datos del celular apagados por el límite de datos' }
        } elseif ($pct -ge 0.8 -and $pct -lt 1 -and -not $E.avisosLimite[$clave]) {
            $E.avisosLimite[$clave] = 80; Alerta 'aviso' "Vas en el $([math]::Round($pct * 100))% del límite de datos del celular $($par[3]) ($([math]::Round($par[1])) de $($par[2]) MB)." 'apps?celular=1'
        }
    }
    $cambio = $false
    foreach ($k in @($Ajustes.limitesApp.Keys)) {
        $x = $Datos.dia.appsCel[$k]; $usado = if ($x) { ([double]$x.u + [double]$x.d) / $mb } else { 0 }
        if ($usado -ge [double]$Ajustes.limitesApp[$k] -and -not $E.bloqueoLimite.ContainsKey($k)) {
            $E.bloqueoLimite[$k] = $hoyF; $cambio = $true
            Alerta 'aviso' "$k llegó a su límite de $($Ajustes.limitesApp[$k]) MB con los datos del celular: queda bloqueado en el celular hasta mañana." "apps?buscar=$([uri]::EscapeDataString($k))"
        }
    }
    # Se desbloquea al otro día, al quitar el límite o al subirlo por encima de lo usado.
    foreach ($k in @($E.bloqueoLimite.Keys)) {
        $x = $Datos.dia.appsCel[$k]; $usado = if ($x) { ([double]$x.u + [double]$x.d) / $mb } else { 0 }
        if ($E.bloqueoLimite[$k] -ne $hoyF -or -not $Ajustes.limitesApp.ContainsKey($k) -or $usado -lt [double]$Ajustes.limitesApp[$k]) { $E.bloqueoLimite.Remove($k); $cambio = $true }
    }
    if ($cambio) { Aplicar-Listas } else { Refrescar-Listas }
}
function Ruta-App([string]$app, [string]$ruta) {
    # Ruta del programa: la que registró el monitoreo o la del proceso abierto.
    if ($ruta -and $ruta -match '^[A-Za-z]:\\' -and $ruta -match '(?i)\.exe$' -and (Test-Path -LiteralPath $ruta -PathType Leaf)) { return $ruta }
    if ($app) {
        foreach ($t in @($Datos.dia.apps, $Datos.sesion)) { $x = $t[$app]; if ($x -and $x.r -and ([string]$x.r -match '^[A-Za-z]:\\') -and (Test-Path -LiteralPath ([string]$x.r) -PathType Leaf)) { return [string]$x.r } }
        $n = $app -replace '(?i)\.exe$', ''
        $p = @(Get-Process -Name $n -ErrorAction SilentlyContinue | Where-Object { $_.Path } | Select-Object -First 1)
        if ($p.Count) { return [string]$p[0].Path }
    }
    return $null
}
function Protegido([string]$app) { return ($Protegidos -contains (($app -replace '(?i)\.exe$', '').ToLower())) }
function Proceso-DelUsuario([int]$id) {
    # El motor es administrador y cualquier programa de esta cuenta puede leer la clave de sesión: «Cerrar» solo alcanza lo
    # que el usuario podría cerrar sin TetherLibre (procesos de su cuenta sin permisos de administrador).
    Add-Type -Namespace TetherLibreProc -Name Token -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError = true)] public static extern System.IntPtr OpenProcess(uint acceso, bool hereda, int id);
[DllImport("advapi32.dll", SetLastError = true)] public static extern bool OpenProcessToken(System.IntPtr proceso, uint acceso, out System.IntPtr token);
[DllImport("advapi32.dll", SetLastError = true)] public static extern bool GetTokenInformation(System.IntPtr token, int clase, out int valor, int largo, out int devuelto);
[DllImport("kernel32.dll")] public static extern bool CloseHandle(System.IntPtr h);
'@
    $p = [TetherLibreProc.Token]::OpenProcess(0x1000, $false, $id)   # PROCESS_QUERY_LIMITED_INFORMATION
    if ($p -eq [IntPtr]::Zero) { return $false }
    $t = [IntPtr]::Zero
    try {
        if (-not [TetherLibreProc.Token]::OpenProcessToken($p, 0x8, [ref]$t)) { return $false }   # TOKEN_QUERY
        $elevado = 0; $n = 0
        if (-not [TetherLibreProc.Token]::GetTokenInformation($t, 20, [ref]$elevado, 4, [ref]$n) -or $elevado -ne 0) { return $false }   # TokenElevation
        $quien = New-Object Security.Principal.WindowsIdentity $t
        try { return $quien.User.Value -eq [Security.Principal.WindowsIdentity]::GetCurrent().User.Value } finally { $quien.Dispose() }
    } catch { return $false } finally { if ($t -ne [IntPtr]::Zero) { [void][TetherLibreProc.Token]::CloseHandle($t) }; [void][TetherLibreProc.Token]::CloseHandle($p) }
}
function Reglas-Firewall {
    $l = New-Object Collections.ArrayList
    try {
        foreach ($r in @(Get-NetFirewallRule -Group 'TetherLibre' -ErrorAction Stop)) {
            [void]$l.Add([ordered]@{ id = [string]$r.Name; nombre = [string]$r.DisplayName; direccion = $(if ([string]$r.Direction -eq 'Inbound') { 'entrada' } else { 'salida' }); activa = ([string]$r.Enabled -eq 'True') })
        }
    } catch { }
    return , $l.ToArray()
}
function Huella-Corta([string]$t, [int]$n) {
    $md5 = [Security.Cryptography.MD5]::Create()
    try { return ([BitConverter]::ToString($md5.ComputeHash([Text.Encoding]::UTF8.GetBytes($t.ToLower()))) -replace '-', '').Substring(0, $n).ToLower() } finally { $md5.Dispose() }
}
# El nombre de la regla sale de lo que bloquea: pedirla dos veces (o con el primer clic todavía en curso) no crea dos reglas.
function Id-Regla([string]$clave) { return 'TetherLibre-' + (Huella-Corta $clave 12) }
function Regla-Existe([string]$id) { try { [void](Get-NetFirewallRule -Name $id -ErrorAction Stop); return $true } catch { return $false } }
function Hacer-Fw($p) {
    # Corre en el hilo del cortafuegos: crea la regla (si no existía) o la quita.
    if ($p.accion -eq 'quitar-regla') {
        $n = [string](Get-NetFirewallRule -Name $p.id -ErrorAction Stop).DisplayName
        Remove-NetFirewallRule -Name $p.id -ErrorAction Stop
        return @{ nombre = $n }
    }
    if (Regla-Existe $p.id) { return @{ yaExistia = $true } }
    $r = $p.regla
    New-NetFirewallRule @r -Group 'TetherLibre' -Action Block -Profile Any -ErrorAction Stop | Out-Null
    if ($p.ip) {
        # Se comprueba que Windows la guardó con esa dirección antes de decir que quedó bloqueada.
        $guardada = @(Get-NetFirewallRule -Name $p.id -ErrorAction Stop | Get-NetFirewallAddressFilter -ErrorAction Stop | ForEach-Object { $_.RemoteAddress })
        if ($guardada -notcontains $p.ip) { throw "Windows no guardó la regla para $($p.ip) (quedó: $($guardada -join ', '))." }
    }
    return @{ yaExistia = $false }
}
function Defs-Fw { return (Defs @('Reglas-Firewall', 'Regla-Existe', 'Hacer-Fw')) }
# El cortafuegos de Windows tarda en responder (la primera vez carga su módulo: segundos). Se le habla desde un hilo propio
# ($HiloFw, uno solo: una cosa a la vez y en el orden pedido) y después se relee la lista de reglas de TetherLibre.
$TrabajoFw = {
    param($sal, [string]$Defs, $p)
    . ([scriptblock]::Create($Defs))
    try { if ($p) { $sal.res = Hacer-Fw $p } } catch { $sal.error = $_.Exception.Message }
    $sal.reglas = Reglas-Firewall
}
function Pedido-Fw($p) {
    # Lo que Accion devuelve para una regla: la consulta espera al hilo del cortafuegos y termina en Fin-Fw.
    return @{ diferir = @{ guion = $TrabajoFw; argumentos = @((Defs-Fw), $p); datos = $p; pool = $HiloFw
            fin = { param($ctx, $sal, $p) if ($sal.error) { Json $ctx @{ error = $sal.error } 400 } else { Aplicar-Reglas $sal; Json $ctx (Fin-Fw $p $sal.res) } } } }
}
function Fin-Fw($p, $r) {
    # De vuelta en el bucle, con la regla hecha: avisar y cortar lo que seguía abierto hacia lo bloqueado.
    if ($r.yaExistia) { return @{ ok = $true; regla = $p.id; yaExistia = $true } }
    switch ($p.accion) {
        'bloquear-programa' {
            Evento 'info' "Cortafuegos: $(Split-Path -Leaf $p.ruta) bloqueado en todas las redes"
            foreach ($x in @($E.snap | Where-Object { $_.ruta -eq $p.ruta })) { try { [void](Clash 'DELETE' "/connections/$($x.id)") } catch { } }
        }
        'bloquear-ip' {
            Evento 'info' "Cortafuegos: conexiones hacia $($p.ip) bloqueadas (también en el túnel de TetherLibre)"
            foreach ($x in @($E.snap | Where-Object { $_.ip -eq $p.ip })) { try { [void](Clash 'DELETE' "/connections/$($x.id)") } catch { } }
        }
        'cerrar-puerto' { Evento 'info' "Cortafuegos: puerto $($p.proto) $($p.puerto) cerrado para conexiones entrantes" }
        'quitar-regla' { Evento 'info' "Cortafuegos: se quitó la regla «$($r.nombre)»"; return @{ ok = $true } }
    }
    return @{ ok = $true; regla = $p.id }
}
function Accion($c) {
    # Acciones que el usuario pide desde el panel. Devuelve el resultado o lanza un error con el motivo.
    $acc = [string]$c.accion; $app = [string]$c.app
    if ($app.Length -gt 120) { throw 'Nombre de programa no válido.' }
    switch ($acc) {
        'bloquear-programa' {
            $ruta = Ruta-App $app ([string]$c.ruta)
            if (-not $ruta) { throw 'No encontré el archivo del programa: ábrelo o úsalo un momento para que TetherLibre lo registre.' }
            if (Protegido (Split-Path -Leaf $ruta)) { throw 'Ese programa es parte de Windows o de TetherLibre: bloquearlo dañaría el equipo.' }
            $id = Id-Regla "programa|$ruta"
            return (Pedido-Fw @{ accion = $acc; id = $id; ruta = $ruta
                    regla = @{ Name = $id; DisplayName = "TetherLibre · bloquear $(Split-Path -Leaf $ruta) (todas las redes)"; Direction = 'Outbound'; Program = $ruta } })
        }
        'bloquear-ip' {
            $ip = $null; if (-not [Net.IPAddress]::TryParse([string]$c.ip, [ref]$ip) -or [Net.IPAddress]::IsLoopback($ip)) { throw 'Dirección IP no válida.' }
            $id = Id-Regla "ip|$ip"
            return (Pedido-Fw @{ accion = $acc; id = $id; ip = $ip.ToString()
                    regla = @{ Name = $id; DisplayName = "TetherLibre · bloquear $ip (salida)"; Direction = 'Outbound'; RemoteAddress = $ip.ToString() } })
        }
        'cerrar-puerto' {
            $pt = 0; if (-not [int]::TryParse([string]$c.puerto, [ref]$pt) -or $pt -lt 1 -or $pt -gt 65535) { throw 'Puerto no válido.' }
            $pr = ([string]$c.proto).ToUpper(); if ($pr -notin @('TCP', 'UDP')) { throw 'Protocolo no válido.' }
            if ($pt -eq $PuertoUI) { throw 'Ese puerto es el del panel de TetherLibre (solo escucha en este equipo).' }
            $id = Id-Regla "puerto|$pr|$pt"
            return (Pedido-Fw @{ accion = $acc; id = $id; proto = $pr; puerto = $pt
                    regla = @{ Name = $id; DisplayName = "TetherLibre · cerrar $pr $pt (entrada)"; Direction = 'Inbound'; LocalPort = $pt; Protocol = $pr } })
        }
        'quitar-regla' {
            $id = [string]$c.id; if ($id -notmatch '^TetherLibre-[0-9a-f]{12}$') { throw 'Regla no válida.' }
            return (Pedido-Fw @{ accion = $acc; id = $id })
        }
        { $_ -in @('bloquear-dominio', 'desbloquear-dominio') } {
            $d = ([string]$c.dominio).Trim().ToLower().TrimEnd('.') -replace '^\*\.', ''
            if (-not (Dominio-Valido $d)) { throw 'Nombre de dominio no válido.' }
            $l = @($Ajustes.dominiosBloq | Where-Object { $_ -ne $d })
            if ($acc -eq 'bloquear-dominio') { if ($l.Count -ge 300) { throw 'Límite de 300 dominios.' }; $l += $d }
            $Ajustes.dominiosBloq = $l
            Evento 'info' "$d $(if ($acc -eq 'bloquear-dominio') { 'bloqueado (con sus subdominios)' } else { 'desbloqueado' })"
            Aplicar-Listas
            return @{ ok = $true }
        }
        'terminar' {
            $n = $app -replace '(?i)\.exe$', ''
            if (-not $n -or (Protegido $n)) { throw 'Ese programa es parte de Windows o de TetherLibre: no se cierra desde aquí.' }
            $todos = @(Get-Process -Name $n -ErrorAction SilentlyContinue)
            if (-not $todos.Count) { throw "$app no está abierto." }
            $ps = @($todos | Where-Object { Proceso-DelUsuario $_.Id })
            if (-not $ps.Count) { throw "$app corre como administrador o con otra cuenta de Windows: TetherLibre no lo cierra. Ciérralo desde el Administrador de tareas." }
            $ps | Stop-Process -Force -ErrorAction SilentlyContinue
            $resto = $todos.Count - $ps.Count
            Evento 'info' "$app cerrado desde TetherLibre ($($ps.Count) procesos$(if ($resto) { "; $resto de administrador u otra cuenta quedaron abiertos" }))"
            return @{ ok = $true; procesos = $ps.Count }
        }
        'ubicacion' {
            $ruta = Ruta-App $app ([string]$c.ruta); if (-not $ruta) { throw 'No encontré el archivo del programa.' }
            Start-Process explorer.exe -ArgumentList "/select,`"$ruta`""
            return @{ ok = $true }
        }
        'huella' {
            $ruta = Ruta-App $app ([string]$c.ruta); if (-not $ruta) { throw 'No encontré el archivo del programa.' }
            # Un ejecutable grande tarda en leerse: la huella se saca en un hilo.
            return @{ diferir = @{ argumentos = @($ruta); datos = $ruta
                    guion = { param($sal, [string]$ruta) try { $sal.res = (Get-FileHash -LiteralPath $ruta -Algorithm SHA256 -ErrorAction Stop).Hash.ToLower() } catch { $sal.error = $_.Exception.Message } }
                    fin = { param($ctx, $sal, $ruta) if ($sal.error) { Json $ctx @{ error = $sal.error } 400 } else { Json $ctx @{ ok = $true; sha256 = $sal.res; ruta = $ruta } } } } }
        }
        'cortar-app' {
            $n = 0; foreach ($x in @($E.snap | Where-Object { $_.app -eq $app })) { try { [void](Clash 'DELETE' "/connections/$($x.id)"); $n++ } catch { } }
            return @{ ok = $true; cortadas = $n }
        }
        'red-app' {
            # Red elegida para un programa: se aplica rehaciendo la conexión (nunca en plena partida: queda para cuando termine).
            if (-not (Nombre-Valido $app) -or (Protegido $app)) { throw 'Nombre de programa no válido.' }
            $red = [string]$c.red
            if ($red -and @('celular', 'wifi') -notcontains $red) { throw 'Red no válida.' }
            if ($red -eq [string]$Ajustes.redApps[$app]) { return @{ ok = $true; cuando = '' } }
            if ($red) { if (-not $Ajustes.redApps.ContainsKey($app) -and $Ajustes.redApps.Count -ge 200) { throw 'Límite de 200 programas.' }; $Ajustes.redApps[$app] = $red }
            else { $Ajustes.redApps.Remove($app) }
            $nota = if ($red -and $Ajustes.torrentCel -eq $false -and @(Programas-Torrent) -contains $app) { '. Es un programa de torrents y no permites torrents por el celular: mientras sea así sigue la regla de los torrents' }
            elseif ($red -and (@(@($ProcesosJuego.Keys) + @($Ajustes.juegos)) -contains $app) -and @($Ajustes.noJuegos) -notcontains $app) { '. Es un juego: el reparto de las descargas no lo tiene en cuenta y el limitador puede no frenarlas en esa red' } else { '' }
            Evento 'info' $(if ($red) { "$app irá siempre por $(if ($red -eq 'wifi') { 'el Wi-Fi o cable' } else { 'los datos del celular' }) (si esa red se cae, por la otra)$nota" } else { "$app vuelve a la red que elija TetherLibre" })
            Guardar-Ajustes
            $cuando = if (-not $Ajustes.dosRedes -or -not $Modulos.Contains('prioridad')) { 'cuando actives «Dos redes» en Ajustes' } else { 'al conectar las dos redes' }
            if ($Proc.modo -eq 'celular' -and $Red2.iface) {
                if ($Prio.partidaDesde) { $E.redAppsPend = $true; $cuando = 'al terminar la partida' }
                elseif ($S.fase -eq 'conectado') { Reaplicar; $cuando = 'ya' }
                else { $E.redAppsPend = $true; $cuando = 'en cuanto termine de conectar' }
            }
            return @{ ok = $true; cuando = $cuando }
        }
        'limite-app' {
            if (-not (Nombre-Valido $app)) { throw 'Nombre de programa no válido.' }
            $mbx = 0.0; [void][double]::TryParse([string]$c.mb, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$mbx)
            if ($mbx -gt 0) { $Ajustes.limitesApp[$app] = [math]::Round($mbx, 1); Evento 'info' "Límite para $app con el celular: $([math]::Round($mbx, 1)) MB por día" }
            else { $Ajustes.limitesApp.Remove($app); Evento 'info' "Se quitó el límite de $app" }
            Guardar-Ajustes; $E.limT = [datetime]::MinValue
            return @{ ok = $true }
        }
        { $_ -in @('marcar-juego', 'desmarcar-juego', 'no-es-juego', 'quitar-no-juego') } {
            # Un juego marcado va siempre por la vía directa del canal (también por TCP) y activa la prioridad al usar la red.
            # «No es juego»: el programa no se toma como juego aunque esté al frente con UDP o sea de la lista conocida.
            if (-not (Nombre-Valido $app) -or (Protegido $app)) { throw 'Nombre de programa no válido.' }
            $l = @($Ajustes.juegos | Where-Object { $_ -ne $app }); $n = @($Ajustes.noJuegos | Where-Object { $_ -ne $app })
            if ($acc -eq 'marcar-juego') { if ($l.Count -ge 50) { throw 'Límite de 50 juegos marcados.' }; $l += $app }
            if ($acc -eq 'no-es-juego') { if ($n.Count -ge 100) { throw 'Límite de 100 programas.' }; $n += $app }
            $cambiaRuta = (@($Ajustes.juegos) -join '|') -ne ($l -join '|') -or $ProcesosJuego.ContainsKey($app)
            $Ajustes.juegos = [object[]]$l; $Ajustes.noJuegos = [object[]]$n
            Evento 'info' "$app $(switch ($acc) { 'marcar-juego' { 'marcado como juego: tiene prioridad en la red' } 'desmarcar-juego' { 'ya no está marcado como juego' } 'no-es-juego' { 'marcado como «no es juego»: no se toma como partida' } default { 'vuelve a poder tomarse como juego' } })"
            # El túnel se rehace solo si el programa tiene una red elegida (su vía depende de si es juego).
            if ($cambiaRuta -and $Proc.modo -eq 'celular' -and $Red2.iface -and $Ajustes.redApps.ContainsKey($app)) { Reaplicar } else { Aplicar-Listas }
            return @{ ok = $true }
        }
        default { throw 'Acción no válida.' }
    }
}

# ======================= Torrents =======================
# Programas de torrent: los conocidos y los que se vieron usando BitTorrent (menos navegadores y programas de Windows). Los usan
# sing-box (Config-PC) y el cortafuegos de los torrents, que vive en scripts\modulos\torrents.ps1 (sus ajustes, aquí).
function Programas-Torrent {
    $t = @{}
    if ($Datos.dia) { foreach ($k in @($Datos.dia.apps.Keys)) { if ($k -match $NombresTorrent) { $t[$k] = 1 } } }
    # Solo lo reconocido por TCP («tcp|ip|puerto»): por UDP cualquier paquete parecido (una VPN, un juego) pasaba por torrent y
    # el programa quedaba tratado así todo el día.
    foreach ($ck in @(if ($Datos.dia) { $Datos.dia.conv.Keys })) {
        $x = $Datos.dia.conv[$ck]; if ($x.p -ne 'bittorrent' -or $ck -notlike 'tcp|*') { continue }
        foreach ($a in @($x.apps)) { if ((Nombre-Valido $a) -and -not (Protegido $a) -and $a -notmatch '(?i)^(brave|chrome|firefox|msedge|opera|vivaldi)\.exe$') { $t[$a] = 1 } }
    }
    foreach ($p in @(Get-Process -ErrorAction SilentlyContinue)) { if ("$($p.Name).exe" -match $NombresTorrent) { $t["$($p.Name).exe"] = 1 } }
    return @($t.Keys | Sort-Object)
}

# ======================= Tiempo sin TetherLibre =======================
# El motor anota cada minuto que sigue abierto. Los lapsos en que no estuvo (cerrado, PC apagado o suspendido) quedan como
# brechas, y lo que Windows registró de cada aplicación en ese lapso se le pregunta a su API de uso de datos (la de
# Configuración › Uso de datos; Windows lo guarda por horas).
function Fecha-T($t) { return [datetime]::ParseExact((Texto-T $t), 'yyyy-MM-ddTHH:mm:ss', [Globalization.CultureInfo]::InvariantCulture) }
function Cargar-Actividad {
    $x = A-Tabla (Leer-Json $ArchActividad)
    if ($x -isnot [hashtable]) { if (Test-Path -LiteralPath $ArchActividad) { Apartar-Ilegible $ArchActividad }; return }
    foreach ($t in @($x.tramos)) { if ($t -is [hashtable] -and $t.desde -and $t.hasta) { [void]$Actividad.tramos.Add(@{ desde = (Texto-T $t.desde); hasta = (Texto-T $t.hasta) }) } }
    foreach ($b in @($x.brechas)) {
        if ($b -isnot [hashtable] -or -not $b.desde -or -not $b.hasta) { continue }
        $b.desde = Texto-T $b.desde; $b.hasta = Texto-T $b.hasta; if ($b.estado -ne 'listo') { $b.estado = 'pendiente' }
        [void]$Actividad.brechas.Add($b)
    }
}
function Guardar-Actividad { try { Escribir-Texto $ArchActividad (ConvertTo-Json -Compress -Depth 6 -InputObject ([ordered]@{ tramos = @($Actividad.tramos); brechas = @($Actividad.brechas) })) } catch { } }
function Agregar-Brecha([datetime]$a, [datetime]$b) {
    # Se parte a medianoche (una por día); solo las de más de 2 minutos y de los últimos 30 días.
    if (($b - $a).TotalMinutes -lt 2) { return }
    $min = (Get-Date).Date.AddDays(-30); if ($a -lt $min) { $a = $min }
    while ($a -lt $b) {
        $f = $a.Date.AddDays(1); if ($f -gt $b) { $f = $b }
        if (($f - $a).TotalMinutes -ge 2) { [void]$Actividad.brechas.Add(@{ desde = $a.ToString('yyyy-MM-ddTHH:mm:ss'); hasta = $f.ToString('yyyy-MM-ddTHH:mm:ss'); estado = 'pendiente' }) }
        $a = $f
    }
    while ($Actividad.brechas.Count -gt 400) { $Actividad.brechas.RemoveAt(0) }
}
function Latido {
    $ahora = Get-Date
    if ($Actividad.ultimo -and ($ahora - $Actividad.ultimo).TotalSeconds -lt 60) { return }
    $Actividad.ultimo = $ahora; $txt = $ahora.ToString('yyyy-MM-ddTHH:mm:ss')
    $t = $Actividad.tramos; $u = if ($t.Count) { $t[$t.Count - 1] } else { $null }
    if ($u -and -not $Actividad.nuevo -and ($ahora - (Fecha-T $u.hasta)).TotalMinutes -le 3) { $u.hasta = $txt }
    else {
        if ($u) { Agregar-Brecha (Fecha-T $u.hasta) $ahora }
        [void]$t.Add(@{ desde = $txt; hasta = $txt }); $Actividad.nuevo = $false
        while ($t.Count -gt 1000) { $t.RemoveAt(0) }
    }
    Guardar-Actividad
}
$LectorUsoWindows = {
    param($Res, [object[]]$brechas)
    $err = ''
    try {
        Add-Type -AssemblyName System.Runtime.WindowsRuntime
        $null = [Windows.Networking.Connectivity.NetworkInformation, Windows.Networking.Connectivity, ContentType = WindowsRuntime]
        $asTask = @([WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
        $aTarea = $asTask.MakeGenericMethod([Collections.Generic.IReadOnlyList[Windows.Networking.Connectivity.AttributedNetworkUsage]])
        $estados = New-Object Windows.Networking.Connectivity.NetworkUsageStates
        $perfiles = @([Windows.Networking.Connectivity.NetworkInformation]::GetConnectionProfiles())
    } catch { $err = "Windows no dejó leer su registro de uso de datos: $($_.Exception.Message)" }
    $ci = [Globalization.CultureInfo]::InvariantCulture
    foreach ($b in $brechas) {
        $apps = @{}; $total = 0.0; $e = $err
        if (-not $e) {
            try {
                $a = [DateTimeOffset][datetime]::ParseExact($b.desde, 'yyyy-MM-ddTHH:mm:ss', $ci); $z = [DateTimeOffset][datetime]::ParseExact($b.hasta, 'yyyy-MM-ddTHH:mm:ss', $ci)
                foreach ($p in $perfiles) {
                    $t = $aTarea.Invoke($null, @($p.GetAttributedNetworkUsageAsync($a, $z, $estados)))
                    # Sin respuesta queda como error (se vuelve a pedir), no como «listo» con 0 B para siempre.
                    if (-not $t.Wait(30000)) { $e = 'Windows no respondió a tiempo con su registro de uso de datos.'; break }
                    foreach ($u in $t.Result) {
                        $id = [string]$u.AttributionId
                        $n = if ($id -match '\\([^\\]+\.exe)$') { $Matches[1] } elseif ($u.AttributionName) { [string]$u.AttributionName } else { $id }
                        $v = $apps[$n]; if (-not $v) { $v = @(0.0, 0.0); $apps[$n] = $v }
                        $v[0] += [double]$u.BytesReceived; $v[1] += [double]$u.BytesSent; $total += [double]$u.BytesReceived + [double]$u.BytesSent
                    }
                }
            } catch { $x = $_.Exception; while ($x.InnerException) { $x = $x.InnerException }; $e = $x.Message }   # el de afuera solo dice «uno o varios errores»
        }
        # Se guardan las 12 aplicaciones mayores; el resto, junto.
        $top = @{}; $resto = @(0.0, 0.0); $i = 0
        foreach ($k in @($apps.Keys | Sort-Object { - ($apps[$_][0] + $apps[$_][1]) })) { if ($i++ -lt 12) { $top[$k] = $apps[$k] } else { $resto[0] += $apps[$k][0]; $resto[1] += $apps[$k][1] } }
        if ($resto[0] + $resto[1] -gt 0) { $top['(otras)'] = $resto }
        $Res["$($b.desde)|$($b.hasta)"] = @{ estado = $(if ($e) { 'error' } else { 'listo' }); apps = $top; total = $total; error = $e }
    }
}
function Revisar-Brechas {
    $h = $Actividad.hilo
    if ($h) {
        if (-not $h.asinc.IsCompleted) { return }
        try { [void]$h.ps.EndInvoke($h.asinc) } catch { }
        Liberar-Hilo $h; $Actividad.hilo = $null
        foreach ($b in $Actividad.brechas) { $r = $Actividad.res["$($b.desde)|$($b.hasta)"]; if ($r) { $b.estado = $r.estado; $b.apps = $r.apps; $b.total = $r.total; $b.error = $r.error } }
        $Actividad.res.Clear(); Guardar-Actividad
        return
    }
    # Windows guarda el uso por horas: se le pregunta cuando ya pasó más de una hora desde el final de la brecha.
    if (((Get-Date) - $Actividad.intento).TotalMinutes -lt 10) { return }
    $l = @($Actividad.brechas | Where-Object { $_.estado -eq 'pendiente' -and ((Get-Date) - (Fecha-T $_.hasta)).TotalMinutes -gt 65 } | Select-Object -First 40)
    if (-not $l.Count) { return }
    $Actividad.intento = Get-Date
    $Actividad.hilo = Iniciar-Hilo $LectorUsoWindows @($Actividad.res, [object[]]@($l | ForEach-Object { @{ desde = $_.desde; hasta = $_.hasta } }))
}
function Lista-Brechas {
    return [object[]]@($Actividad.brechas | Sort-Object { $_.desde } -Descending | ForEach-Object {
        $ap = if ($_.apps -is [hashtable]) { $_.apps } else { @{} }
        [ordered]@{ desde = $_.desde; hasta = $_.hasta; estado = $_.estado; total = [double]$_.total; error = [string]$_.error
            apps = [object[]]@($ap.Keys | Sort-Object { $v = @($ap[$_]); - ([double]$v[0] + [double]$v[1]) } | Select-Object -First 5 | ForEach-Object { $v = @($ap[$_]); [ordered]@{ app = $_; b = [double]$v[0] + [double]$v[1] } }) } })
}

function Lista-Historial {
    # Un renglón por día guardado (y hoy en vivo), del más reciente al más antiguo.
    $hoy = (Get-Date).ToString('yyyy-MM-dd'); $hay = @(Fechas-Guardadas)
    $falta = [string[]]@($hay | Where-Object { $_ -ne $hoy -and -not $Resumen.ContainsKey($_) -and -not $Historial.ilegibles.ContainsKey($_) })
    if ($falta.Count) { Pedir-Lectura 'resumen' $false $falta }
    Asegurar-Dia
    $todos = @{}; foreach ($f in $hay) { if ($Resumen.ContainsKey($f)) { $todos[$f] = $Resumen[$f] } }
    $todos[$hoy] = Resumir-Dia $Datos.dia
    $l = New-Object Collections.ArrayList
    foreach ($f in @($todos.Keys | Sort-Object -Descending)) {
        $r = $todos[$f]; $ap = $r.apps; if ($ap -isnot [hashtable]) { $ap = @{} }
        $top = @($ap.Keys | Where-Object { $_ -ne '(otras)' } | Sort-Object { $v = @($ap[$_]); - ([double]$v[0] + [double]$v[1]) } | Select-Object -First 3 |
            ForEach-Object { $v = @($ap[$_]); [ordered]@{ app = $_; b = [double]$v[0] + [double]$v[1] } })
        $sin = 0.0; $win = 0.0
        foreach ($b in $Actividad.brechas) { if ($b.desde.StartsWith($f)) { $sin += ((Fecha-T $b.hasta) - (Fecha-T $b.desde)).TotalSeconds; $win += [double]$b.total } }
        [void]$l.Add([ordered]@{ fecha = $f; u = [double]$r.u; d = [double]$r.d; cu = [double]$r.cu; cd = [double]$r.cd; top = $top; horas = [bool]$r.horas; sin = [math]::Round($sin); win = $win })
    }
    return [ordered]@{ dias = $l.ToArray(); cargando = $falta.Count; brechas = (Lista-Brechas) }
}

function Medir-SinTunel {
    # Sin sing-box (p. ej. Windows no deja abrir el adaptador): el total de la red con los contadores de Windows de las
    # interfaces con puerta de enlace (la red que da internet), una vez por segundo. Sin detalle por aplicación: se anota
    # como «Sin detalle (sin túnel)» para que los totales de la sesión y del día sigan.
    if ($E.medicion -ne 'contadores') { $E.serie.Clear(); $E.serieApps.Clear(); $E.medicion = 'contadores'; $T.contPor = $null; $T.contT = $null }
    if (-not $Ajustes.monitoreo) { $T.contPor = $null; return }
    $ahora = Get-Date
    if ($T.contT -and ($ahora - $T.contT).TotalMilliseconds -lt 900) { return }
    # Cada tarjeta por separado: solo cuenta lo que creció una que ya estaba en la medición anterior. Una que vuelve (un
    # Wi-Fi que se cayó) o se conecta trae su contador desde que se prendió el PC, y sumado de golpe serían gigas falsos.
    $du = 0.0; $dd = 0.0; $hubo = $false; $cont = @{}
    foreach ($n in @(Interfaces-Red)) {
        try {
            if ([string]$n.OperationalStatus -ne 'Up' -or @('Loopback', 'Tunnel') -contains [string]$n.NetworkInterfaceType -or $n.Name -like 'TetherLibre*') { continue }
            $ip = $n.GetIPProperties(); if (-not @($ip.GatewayAddresses | Where-Object { $_.Address -and -not $_.Address.Equals([Net.IPAddress]::Any) -and -not $_.Address.Equals([Net.IPAddress]::IPv6Any) }).Count) { continue }
            $s = $n.GetIPStatistics(); $k = "$($n.Id)|$($n.Name)"; $tx = [double]$s.BytesSent; $rx = [double]$s.BytesReceived
            $cont[$k] = @($tx, $rx)
            $a = if ($T.contPor) { $T.contPor[$k] } else { $null }
            if ($a -and $tx -ge $a[0] -and $rx -ge $a[1]) { $du += $tx - $a[0]; $dd += $rx - $a[1]; $hubo = $true }
        } catch { }
    }
    if ($hubo) {
        $dt = [math]::Max(0.2, ($ahora - $T.contT).TotalSeconds)
        [void]$E.serie.Add(@{ u = [math]::Round($du / $dt); d = [math]::Round($dd / $dt) }); while ($E.serie.Count -gt 180) { $E.serie.RemoveAt(0) }
        if ($du -gt 0 -or $dd -gt 0) {
            Asegurar-Dia; $T.sesU += $du; $T.sesD += $dd
            [void](Sumar $Datos.sesion 'Sin detalle (sin túnel)' $du $dd); [void](Sumar $Datos.dia.apps 'Sin detalle (sin túnel)' $du $dd)
        }
    }
    $T.contPor = $cont; $T.contT = $ahora
    # Igual que Medir: sin túnel también se guarda el día cada 90 s (si no, un corte de luz perdía horas de consumo).
    if ($ahora -ge $T.guardar) { Guardar-Dia; $T.guardar = $ahora.AddSeconds(90) }
}
function Interfaces-Red { return [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() }

function Total-Hoy {
    Asegurar-Dia
    $u = 0.0; $d = 0.0
    foreach ($k in @($Datos.dia.apps.Keys)) { $u += [double]$Datos.dia.apps[$k].u; $d += [double]$Datos.dia.apps[$k].d }
    return @{ u = $u; d = $d }
}

function Red-Actual {
    if ($Proc.modo -eq 'celular' -and $S.fase -eq 'conectado') { return 'Datos del celular por USB' }
    if (((Get-Date) - $E.redT).TotalSeconds -lt 10) { return $E.red }
    $E.redT = Get-Date
    $p = @(Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceAlias -ne 'TetherLibre' })
    $i = @($p | Where-Object { "$($_.IPv4Connectivity)" -eq 'Internet' -or "$($_.IPv6Connectivity)" -eq 'Internet' }) | Select-Object -First 1
    if (-not $i) { $i = $p | Select-Object -First 1 }
    $E.red = if ($i) { "$($i.Name) · $($i.InterfaceAlias)" } else { 'Sin red' }
    return $E.red
}

# ======================= Ping de juegos =======================
# El catálogo de servidores de juego, el historial de mediciones y las rutas /api/juegos viven en
# scripts\modulos\juegos.ps1. Aquí queda el medidor de ping, que también usa la prioridad del juego.
$ProcesosJuego = @{
    'League of Legends.exe' = 'League of Legends'; 'VALORANT-Win64-Shipping.exe' = 'Valorant'; 'cs2.exe' = 'Counter-Strike 2'
    'dota2.exe' = 'Dota 2'; 'FortniteClient-Win64-Shipping.exe' = 'Fortnite'; 'RocketLeague.exe' = 'Rocket League'
    'r5apex.exe' = 'Apex Legends'; 'r5apex_dx12.exe' = 'Apex Legends'; 'Overwatch.exe' = 'Overwatch 2'
}
$Pings = [hashtable]::Synchronized(@{})
$Elegido = @{}
$PingsViejos = New-Object Collections.ArrayList
$Medidores = [runspacefactory]::CreateRunspacePool(1, 30)
$Medidores.Open()
$Fijos = [runspacefactory]::CreateRunspacePool(1, 16)
$Fijos.Open()
$HiloFw = [runspacefactory]::CreateRunspacePool(1, 1)
$HiloFw.Open()

function Destino-Valido([string]$h) {
    if ($h -match '^((25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(25[0-5]|2[0-4]\d|1?\d?\d)$') { return $true }
    return ($h.Length -le 253 -and $h -match '^([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,63}$')
}

# Corre en un hilo aparte: los tiempos salen exactos y el ciclo principal no se frena.
$Trabajo = {
    param($r, [string]$modo, [string[]]$cands, [string]$web, [string]$adb, [string[]]$prefijo, [bool]$vivo)
    $fin = [DateTime]::Now.AddMinutes(10)
    $n = if ($vivo) { 300 } else { 10 }
    $pausa = if ($vivo) { 2000 } else { 300 }
    function Agregar([double]$v) { [void]$r.muestras.Add(@{ t = [DateTime]::Now; v = $v }) }
    function Nota([string]$s) { if ($s) { $x = ("$($r.salida) $s").Trim(); if ($x.Length -gt 300) { $x = $x.Substring(0, 300) }; $r.salida = $x } }
    try {
        $ip = $null
        if ($r.parar) { return }
        if ($modo -eq 'celular') {
            # Una sola orden en el celular: busca el primer equipo que responde y lo mide. En vivo, un ping por muestra
            # para que cada resultado llegue al momento (S n time=x, o S n x si no respondió).
            $medir = if ($vivo) { 'i=0; while [ $i -lt 300 ]; do i=$((i+1)); t=$(ping -c 1 -W 2 -w 2 $ip | grep -o ''time[=<][0-9.]*''); echo S $i ${t:-x}; sleep 1.8; done' }
                     else { 'ping -c 10 -i 0.5 -W 2 -w 9 $ip' }
            $cmd = 'for ip in ' + ($cands -join ' ') + '; do ping -c 1 -W 1 -w 2 $ip >/dev/null 2>&1 && { echo IP $ip; ' + $medir + '; break; }; done; echo FIN'
            $psi = New-Object Diagnostics.ProcessStartInfo $adb
            $psi.Arguments = ((@($prefijo) + @('shell', ('"' + $cmd + '"'))) -join ' ')
            $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.CreateNoWindow = $true
            $p = [Diagnostics.Process]::Start($psi); $r.proc = $p
            $ultimo = 0
            while ($null -ne ($l = $p.StandardOutput.ReadLine())) {
                if ($l -match '^IP (\S+)') { $ip = $Matches[1]; $r.medido = $ip; $r.metodo = 'ICMP'; continue }
                if ($l -match '^S (\d+) x') { Agregar -1; continue }
                if ($l -match '^S (\d+) time[=<]([\d.]+)') { Agregar ([double]::Parse($Matches[2], [Globalization.CultureInfo]::InvariantCulture)); continue }
                if ($l -match 'icmp_seq=(\d+).*time[=<]\s*([\d.]+)') {
                    $seq = [int]$Matches[1]
                    for ($k = $ultimo + 1; $k -lt $seq; $k++) { Agregar -1 }
                    $ultimo = $seq; Agregar ([double]::Parse($Matches[2], [Globalization.CultureInfo]::InvariantCulture))
                } elseif ($l -and $l -notmatch '^(PING|---|FIN|rtt|round-trip)|transmitted') { Nota $l }
            }
            Nota ($p.StandardError.ReadToEnd())
            if ($ip -and -not $vivo) { for ($k = $ultimo + 1; $k -le $n; $k++) { Agregar -1 } }
        } else {
            $pg = New-Object Net.NetworkInformation.Ping
            foreach ($c in $cands) { try { if ("$($pg.Send($c, 1000).Status)" -eq 'Success') { $ip = $c; break } } catch { } }
            if ($ip) {
                $r.medido = $ip; $r.metodo = 'ICMP'
                for ($i = 0; $i -lt $n -and -not $r.parar -and [DateTime]::Now -lt $fin; $i++) {
                    $t0 = [DateTime]::Now
                    try { $x = $pg.Send($ip, 2000); if ("$($x.Status)" -eq 'Success') { Agregar ([double]$x.RoundtripTime) } else { Agregar -1 } } catch { Agregar -1 }
                    $resto = $pausa - ([DateTime]::Now - $t0).TotalMilliseconds; if ($resto -gt 0) { Start-Sleep -Milliseconds ([int]$resto) }
                }
            }
        }
        if (-not $ip -and $web -and -not $r.parar) {
            # Respaldo: chequeo de salud de AWS por HTTPS con la conexión abierta (las 2 primeras se descartan).
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
            $r.medido = ([Uri]$web).Host; $r.metodo = 'HTTPS'; $r.salida = ''
            for ($i = 0; $i -lt $n -and -not $r.parar -and [DateTime]::Now -lt $fin; $i++) {
                $t0 = [DateTime]::Now
                $sw = [Diagnostics.Stopwatch]::StartNew()
                try {
                    $q = [Net.HttpWebRequest]::Create($web); $q.Timeout = 2000; $q.ReadWriteTimeout = 2000; $q.KeepAlive = $true; $q.Proxy = $null
                    $resp = $q.GetResponse(); $s = $resp.GetResponseStream(); $b = New-Object byte[] 256; [void]$s.Read($b, 0, 256); $resp.Close()
                    $sw.Stop(); Agregar $sw.Elapsed.TotalMilliseconds
                } catch { Agregar -1; Nota $_.Exception.Message }
                $resto = $pausa - ([DateTime]::Now - $t0).TotalMilliseconds; if ($resto -gt 0) { Start-Sleep -Milliseconds ([int]$resto) }
            }
        }
        if (-not $r.medido) { $r.medido = '' }
    } catch { Nota $_.Exception.Message }
    finally { $r.fin = [DateTime]::Now; $r.listo = $true }
}

function Iniciar-Ping([string]$id, [string[]]$candidatos, [string]$web, [bool]$vivo) {
    if ($id -notmatch '^[a-z0-9.-]{1,60}$') { return }
    $candidatos = @($candidatos | Where-Object { Destino-Valido $_ })
    if (-not $candidatos.Count) { return }
    $x = $Pings[$id]
    if ($x -and -not $x.listo) { if ($vivo -eq [bool]$x.vivo) { return }; Parar-Ping $id; [void]$PingsViejos.Add($x) }
    # El que respondió la última vez va primero.
    if ($Elegido[$id] -and $candidatos -contains $Elegido[$id]) { $candidatos = @($Elegido[$id]) + @($candidatos | Where-Object { $_ -ne $Elegido[$id] }) }
    $cel = ($Proc.modo -eq 'celular' -and $S.fase -eq 'conectado' -and $S.prefijo.Count -gt 0)
    $r = [hashtable]::Synchronized(@{ id = $id; inicio = (Get-Date); desde = $(if ($cel) { 'celular' } else { 'PC' }); vivo = $vivo; parar = $false; listo = $false
        medido = $null; metodo = $null; salida = ''; muestras = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); proc = $null; fin = $null })
    $ps = [powershell]::Create(); $ps.RunspacePool = $Medidores
    [void]$ps.AddScript($Trabajo).AddArgument($r).AddArgument($(if ($cel) { 'celular' } else { 'pc' })).AddArgument([string[]]$candidatos).AddArgument([string]$web).AddArgument($AdbExe).AddArgument([string[]]@($S.prefijo)).AddArgument($vivo)
    $r.ps = $ps; $r.asinc = $ps.BeginInvoke()
    $Pings[$id] = $r
}

function Parar-Ping([string]$id) {
    $r = $Pings[$id]; if (-not $r) { return }
    $r.parar = $true
    if ($r.proc) { try { if (-not $r.proc.HasExited) { $r.proc.Kill() } } catch { } }
}

function Avanzar-Pings {
    $listos = New-Object Collections.ArrayList
    foreach ($id in @($Pings.Keys)) { $x = $Pings[$id]; if ($x.listo -and -not $x.ps -and $x.fin -and ((Get-Date) - $x.fin).TotalMinutes -gt 15 -and $id -like 'vivo-*') { $Pings.Remove($id) } }
    foreach ($v in @($PingsViejos)) { if ($v.listo) { try { [void]$v.ps.EndInvoke($v.asinc); $v.ps.Dispose() } catch { }; $PingsViejos.Remove($v) } }
    foreach ($id in @($Pings.Keys)) {
        $r = $Pings[$id]
        if (-not $r.listo) {
            $limite = if ($r.vivo) { 620 } else { 60 }
            if (((Get-Date) - $r.inicio).TotalSeconds -gt $limite) { Parar-Ping $id }
            # Con datos del celular el ping sale del celular: si se desconecta, se para.
            if ($r.desde -eq 'celular' -and $S.fase -ne 'conectado') { Parar-Ping $id }
            continue
        }
        if ($r.ps) {
            try { [void]$r.ps.EndInvoke($r.asinc) } catch { }
            $r.ps.Dispose(); $r.ps = $null; $r.asinc = $null; $r.proc = $null
            if ($r.metodo -eq 'ICMP' -and $r.medido) { $Elegido[$id] = $r.medido }
            [void]$listos.Add($r)
        }
    }
    if ($listos.Count) { $null = Llamar-Modulos 'pings' @(, $listos) }
}

function Calcular($r) {
    # Mediana, mínimo, jitter, pérdida y picos como lolvalue.com: pico = al menos 20 ms y 50 % por encima de la mediana.
    $todas = @($r.muestras.ToArray())
    if ($r.vivo) { $todas = @($todas | Select-Object -Skip 2 | Where-Object { ([DateTime]::Now - $_.t).TotalSeconds -le 60 }) }
    else { $todas = @($todas | Select-Object -Skip 2) }
    $v = @($todas | ForEach-Object { [double]$_.v })
    $ok = @($v | Where-Object { $_ -ge 0 })
    $o = [ordered]@{ muestras = $v.Count; mediana = $null; min = $null; jitter = $null; perdida = $null; picos = $null }
    if ($v.Count) { $o.perdida = [math]::Round(100 * ($v.Count - $ok.Count) / $v.Count) }
    if ($ok.Count) {
        $s = @($ok | Sort-Object)
        $m = if ($s.Count % 2) { $s[[int][math]::Floor($s.Count / 2)] } else { ($s[$s.Count / 2 - 1] + $s[$s.Count / 2]) / 2 }
        $o.mediana = [math]::Round($m, 1); $o.min = [math]::Round($s[0], 1)
        $d = 0.0; for ($i = 1; $i -lt $ok.Count; $i++) { $d += [math]::Abs($ok[$i] - $ok[$i - 1]) }
        $o.jitter = if ($ok.Count -gt 1) { [math]::Round($d / ($ok.Count - 1), 1) } else { 0 }
        $o.picos = @($ok | Where-Object { $_ - $m -ge 20 -and $_ -ge 1.5 * $m }).Count
    }
    return $o
}

function Resumen-Pings {
    return @($Pings.Values | Sort-Object { $_.inicio } -Descending | Select-Object -First 30 | ForEach-Object {
        $c = Calcular $_
        [ordered]@{ id = $_.id; desde = $_.desde; vivo = [bool]$_.vivo; listo = [bool]$_.listo; medido = $_.medido; metodo = $_.metodo
            muestras = $_.muestras.Count; mediana = $c.mediana; perdida = $c.perdida; salida = $_.salida }
    })
}

$E.serieApps = New-Object Collections.ArrayList
$E.connProto = @{}
$E.connApp = @{}; $E.tablaPuertos = @{}; $E.nombresPid = @{}; $E.tablaPuertosT = [datetime]::MinValue
# ======================= Análisis (lo útil de Wireshark) =======================
# Protocolos: sing-box detecta el protocolo de cada conexión (TLS, QUIC, HTTP, DNS, STUN, BitTorrent…) y lo anuncia en su
# flujo de registros (/logs de la API local, nivel debug). Un hilo aparte lo lee y guarda el protocolo por puerto de origen.
$Protos = [hashtable]::Synchronized(@{})
$Hilos = [hashtable]::Synchronized(@{ parar = $false })
$LectorProtos = {
    param($Protos, $Hilos, [int]$puerto, [string]$secreto)
    $ids = @{}
    while (-not $Hilos.parar) {
        try {
            $q = [Net.HttpWebRequest]::Create("http://127.0.0.1:$puerto/logs?level=debug")
            $q.Proxy = $null; $q.Timeout = 3000; $q.ReadWriteTimeout = [Threading.Timeout]::Infinite
            $q.Headers.Add('Authorization', "Bearer $secreto")
            $resp = $q.GetResponse()
            $sr = New-Object IO.StreamReader($resp.GetResponseStream(), [Text.Encoding]::UTF8)
            $Hilos.protosVivo = $true
            while (-not $Hilos.parar -and $null -ne ($l = $sr.ReadLine())) {
                if ($l -notmatch '"payload":\s*"\[(\d+) [^\]]*\] ([^"]*)"') { continue }
                $id = $Matches[1]; $m = $Matches[2]
                if ($m -match 'inbound (?:packet |DNS |DNS packet )?connection from (\S+)$') {
                    $ids[$id] = $Matches[1]
                    if ($ids.Count -gt 4000) { $ids.Clear() }
                } elseif ($m -match '^router: sniffed (?:packet )?protocol: ([\w-]+)(?:, domain: ([^,]+))?(?:, client: (\S+))?') {
                    $src = $ids[$id]
                    if ($src) {
                        $Protos[$src] = @{ p = $Matches[1]; d = $Matches[2]; c = $Matches[3]; t = [DateTime]::Now }
                        if ($Protos.Count -gt 6000) {
                            $viejo = [DateTime]::Now.AddMinutes(-10)
                            foreach ($k in @($Protos.Keys)) { if ($Protos[$k].t -lt $viejo) { $Protos.Remove($k) } }
                        }
                    }
                }
            }
            $resp.Close()
        } catch { }
        $Hilos.protosVivo = $false
        Start-Sleep -Seconds 2
    }
}

# Consultas DNS: el registro del cliente DNS de Windows (evento 3008) dice qué programa pidió cada nombre y qué IP recibió.
# Solo se activa si el usuario lo enciende; al apagarlo se deja el registro como estaba.
$Dns = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList))
$LogDns = 'Microsoft-Windows-DNS-Client/Operational'
$LectorDns = {
    param($Dns, $Hilos, [string]$log)
    $ultimo = [long]0
    try {
        $r0 = New-Object Diagnostics.Eventing.Reader.EventLogReader((New-Object Diagnostics.Eventing.Reader.EventLogQuery($log, 'LogName', '*[System[(EventID=3008)]]')))
        $r0.Seek([IO.SeekOrigin]::End, 0); $e0 = $r0.ReadEvent(); if ($e0) { $ultimo = [long]$e0.RecordId }
    } catch { }
    $nombres = @{}; $tNombres = [DateTime]::MinValue
    $tipos = @{ '1' = 'A'; '28' = 'AAAA'; '5' = 'CNAME'; '65' = 'HTTPS'; '12' = 'PTR'; '16' = 'TXT'; '33' = 'SRV'; '15' = 'MX'; '6' = 'SOA'; '2' = 'NS' }
    while (-not $Hilos.parar -and $Hilos.dnsActivo) {
        try {
            if (([DateTime]::Now - $tNombres).TotalSeconds -gt 10) { $nombres = @{}; foreach ($p in Get-Process) { $nombres[[int]$p.Id] = $p.ProcessName }; $tNombres = [DateTime]::Now }
            $q = New-Object Diagnostics.Eventing.Reader.EventLogQuery($log, 'LogName', "*[System[(EventID=3008) and (EventRecordID>$ultimo)]]")
            $rd = New-Object Diagnostics.Eventing.Reader.EventLogReader($q)
            while ($null -ne ($ev = $rd.ReadEvent())) {
                $ultimo = [math]::Max($ultimo, [long]$ev.RecordId)
                $x = $ev.ToXml()
                $d = @{}
                foreach ($m in [regex]::Matches($x, "<Data Name='(\w+)'>([^<]*)</Data>")) { $d[$m.Groups[1].Value] = [Net.WebUtility]::HtmlDecode($m.Groups[2].Value) }
                $ips = @(([string]$d.QueryResults -split ';') | ForEach-Object { $_.Trim() -replace '^::ffff:', '' } | Where-Object { $_ -match '^[\d.]+$|^[0-9a-fA-F:]+:[0-9a-fA-F:]*$' })
                $pid0 = [int]$ev.ProcessId
                [void]$Dns.Add(@{ t = $ev.TimeCreated.ToString('yyyy-MM-ddTHH:mm:ss'); app = $(if ($nombres[$pid0]) { $nombres[$pid0] + '.exe' } else { "PID $pid0" })
                    nombre = [string]$d.QueryName; tipo = $(if ($tipos[[string]$d.QueryType]) { $tipos[[string]$d.QueryType] } else { [string]$d.QueryType })
                    estado = [int]$d.QueryStatus; ips = $ips })
                $ev.Dispose()
            }
            while ($Dns.Count -gt 3000) { $Dns.RemoveAt(0) }
        } catch { $Hilos.dnsError = $_.Exception.Message }
        Start-Sleep -Seconds 2
    }
}

# Redes conectadas: todas las tarjetas activas con sus direcciones, puerta de enlace, DNS, Wi-Fi y tráfico actual.
$Redes = [hashtable]::Synchronized(@{ lista = @(); error = '' })
$LectorRedes = {
    param($Redes, $Hilos)
    $ant = @{}; $tAnt = [DateTime]::Now; $wifi = @{}; $tWifi = [DateTime]::MinValue; $cim = @{ perfiles = @{}; metricas = @{}; rutas = @{} }; $tCim = [DateTime]::MinValue
    function Campo([string]$txt, [string]$clave) { if ($txt -match "(?m)^\s*(?:$clave)\s*:\s*(.+?)\s*$") { return $Matches[1] } else { return '' } }
    while (-not $Hilos.parar) {
        try {
            $ahora = [DateTime]::Now
            if (($ahora - $tCim).TotalSeconds -ge 30) {
                $tCim = $ahora; $c = @{ perfiles = @{}; metricas = @{}; rutas = @{} }
                try { foreach ($p in Get-NetConnectionProfile -ErrorAction Stop) { $c.perfiles[[int]$p.InterfaceIndex] = @{ nombre = [string]$p.Name; categoria = [string]$p.NetworkCategory; v4 = [string]$p.IPv4Connectivity; v6 = [string]$p.IPv6Connectivity } } } catch { }
                try { foreach ($i in Get-NetIPInterface -AddressFamily IPv4 -ErrorAction Stop) { $c.metricas[[int]$i.InterfaceIndex] = [int]$i.InterfaceMetric } } catch { }
                try { foreach ($r in Get-NetRoute -AddressFamily IPv4 -ErrorAction Stop | Where-Object { $_.DestinationPrefix -in @('0.0.0.0/0', '0.0.0.0/1', '128.0.0.0/1') }) {
                        $m = [int]$r.RouteMetric + [int]$c.metricas[[int]$r.InterfaceIndex]; $k = [int]$r.InterfaceIndex
                        if ($r.DestinationPrefix -ne '0.0.0.0/0') { $m = -1 }
                        if (-not $c.rutas.ContainsKey($k) -or $m -lt $c.rutas[$k]) { $c.rutas[$k] = $m } } } catch { }
                $cim = $c
                # Wi-Fi: SSID, señal, banda, canal y velocidades según netsh (en español o inglés).
                $w = @{}
                try {
                    $psi = New-Object Diagnostics.ProcessStartInfo (Join-Path $env:SystemRoot 'System32\netsh.exe'); $psi.Arguments = 'wlan show interfaces'
                    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true
                    $psi.StandardOutputEncoding = [Text.Encoding]::GetEncoding([Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage)
                    $pr = [Diagnostics.Process]::Start($psi); $txt = $pr.StandardOutput.ReadToEnd(); [void]$pr.WaitForExit(5000)
                    foreach ($b in ($txt -split '(?m)^\s*(?=(?:Nombre|Name)\s*:)')) {
                        $n = Campo $b 'Nombre|Name'; if (-not $n) { continue }
                        $w[$n] = @{ ssid = (Campo $b 'SSID'); senal = (Campo $b 'Se.{1,2}al|Signal'); radio = (Campo $b 'Tipo de radio|Radio type'); banda = (Campo $b 'Banda|Band')
                                    canal = (Campo $b 'Canal|Channel'); bajada = (Campo $b 'Velocidad de recepci.{1,2}n \(Mbps\)|Receive rate \(Mbps\)'); subida = (Campo $b 'Velocidad de transmisi.{1,2}n \(Mbps\)|Transmit rate \(Mbps\)')
                                    seguridad = (Campo $b 'Autenticaci.{1,2}n|Authentication') }
                    }
                } catch { }
                $wifi = $w
            }
            $dt = [math]::Max(0.5, ($ahora - $tAnt).TotalSeconds); $tAnt = $ahora
            $lista = New-Object Collections.ArrayList
            foreach ($ni in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
                if ("$($ni.OperationalStatus)" -ne 'Up' -or "$($ni.NetworkInterfaceType)" -in @('Loopback', 'Tunnel')) { continue }
                $ip = $ni.GetIPProperties()
                $idx = -1; try { $idx = $ip.GetIPv4Properties().Index } catch { }
                $v4 = @($ip.UnicastAddresses | Where-Object { "$($_.Address.AddressFamily)" -eq 'InterNetwork' -and -not "$($_.Address)".StartsWith('169.254.') } | ForEach-Object { "$($_.Address)/$($_.PrefixLength)" })
                $v6 = @($ip.UnicastAddresses | Where-Object { "$($_.Address.AddressFamily)" -eq 'InterNetworkV6' -and -not $_.Address.IsIPv6LinkLocal } | ForEach-Object { "$($_.Address)" })
                if (-not $v4.Count -and -not $v6.Count) { continue }
                $st = $ni.GetIPStatistics(); $rx = [double]$st.BytesReceived; $tx = [double]$st.BytesSent
                $a = $ant[$ni.Id]; $ant[$ni.Id] = @($rx, $tx)
                $desc = [string]$ni.Description; $nombre = [string]$ni.Name
                $tipo = switch -regex ("$($ni.NetworkInterfaceType)|$desc|$nombre") {
                    'TetherLibre|Wintun' { 'TetherLibre'; break }
                    '^Wireless' { 'Wi-Fi'; break }
                    'Remote NDIS|RNDIS|UsbNcm|NDIS remoto' { 'USB'; break }
                    'Hyper-V|VMware|VirtualBox|vEthernet|Virtual|TAP-|WireGuard|VPN|Tailscale|ZeroTier' { 'Virtual'; break }
                    '^Ethernet' { 'Ethernet'; break }
                    default { 'Otra' }
                }
                $perf = $cim.perfiles[[int]$idx]
                [void]$lista.Add([ordered]@{
                    nombre = $nombre; descripcion = $desc; tipo = $tipo; red = $(if ($perf) { $perf.nombre } else { '' }); categoria = $(if ($perf) { $perf.categoria } else { '' })
                    conectividad = $(if ($perf) { if ($perf.v4 -eq 'Internet' -or $perf.v6 -eq 'Internet') { 'Internet' } elseif ($perf.v4 -eq 'LocalNetwork' -or $perf.v6 -eq 'LocalNetwork') { 'Solo red local' } else { 'Sin internet' } } else { '' })
                    ipv4 = $v4; ipv6 = @($v6 | Select-Object -First 3); puerta = @($ip.GatewayAddresses | ForEach-Object { "$($_.Address)" } | Where-Object { $_ -and $_ -ne '0.0.0.0' -and $_ -ne '::' })
                    dns = @($ip.DnsAddresses | ForEach-Object { "$_" } | Where-Object { $_ -notlike 'fec0:*' } | Select-Object -First 4)
                    mac = (($ni.GetPhysicalAddress().GetAddressBytes() | ForEach-Object { $_.ToString('X2') }) -join ':'); velocidad = [double]$ni.Speed
                    metrica = $(if ($cim.rutas.ContainsKey([int]$idx)) { $cim.rutas[[int]$idx] } else { $null })
                    rx = $rx; tx = $tx; bajada = $(if ($a) { [math]::Max(0.0, ($rx - $a[0]) / $dt) } else { 0 }); subida = $(if ($a) { [math]::Max(0.0, ($tx - $a[1]) / $dt) } else { 0 })
                    wifi = $wifi[$nombre] })
            }
            # La que lleva el tráfico a internet: la de menor métrica con ruta por defecto (las rutas /1 de un túnel ganan).
            $con = @($lista | Where-Object { $null -ne $_.metrica } | Sort-Object { $_.metrica })
            foreach ($x in $lista) { $x.principal = ($con.Count -gt 0 -and [object]::ReferenceEquals($x, $con[0])) }
            $Redes.lista = @($lista | Sort-Object { -not $_.principal }, { $_.tipo -eq 'Virtual' }, { $_.nombre }); $Redes.error = ''
        } catch { $Redes.error = $_.Exception.Message }
        Start-Sleep -Seconds 2
    }
}

# Prueba de internet de Windows: con los datos del celular y el modo discreto, sing-box la manda aquí y se contesta lo que
# Windows espera, sin que salga por el celular.
$RespuestaNcsi = {
    param($oy, $Hilos)
    $resp = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nContent-Type: text/plain`r`nContent-Length: 22`r`nCache-Control: no-cache`r`nConnection: close`r`n`r`nMicrosoft Connect Test")
    while (-not $Hilos.parar) {
        try {
            $t = $oy.AcceptTcpClientAsync()
            while (-not $t.Wait(1000)) { if ($Hilos.parar) { return } }
            $c = $t.Result
            try { $c.ReceiveTimeout = 3000; $c.SendTimeout = 3000; $st = $c.GetStream(); $b = New-Object byte[] 4096; [void]$st.Read($b, 0, 4096); $st.Write($resp, 0, $resp.Length) } catch { } finally { $c.Close() }
        } catch { Start-Sleep -Milliseconds 500 }
    }
}

# El consumo del celular por aplicación (lector de netstats en su hilo) vive en scripts\modulos\celular.ps1; $CelApps está en «Estado».

# La revisión de seguridad (Revisor-Seguridad, Pedir-Revision, Revisar-Revision), la vigilancia de la red cada minuto
# (Vigilar-Red) y GET/POST /api/seguridad viven en scripts\modulos\seguridad.ps1. Aquí queda Revisar-Destino: Consumo
# compara cada conexión nueva con las listas de malware que la revisión deja en $Revision («Estado»).
function Revisar-Destino([string]$app, [string]$host0, [string]$ip) {
    # Cada conexión nueva se compara con las listas de malware ya bajadas; un aviso por programa y destino.
    $hit = $null; $dest = $host0
    if ($ip) { $hit = $Revision.malIp[$ip] }
    if (-not $hit -and $Revision.malRed.Count -and $ip -match '^\d{1,3}(\.\d{1,3}){3}$') {
        $b = ([Net.IPAddress]$ip).GetAddressBytes(); $nn = [long]$b[0] * 16777216 + [long]$b[1] * 65536 + [long]$b[2] * 256 + [long]$b[3]
        foreach ($r in @($Revision.malRed[[int]$b[0]])) { if ($r -and $nn -ge $r[0] -and $nn -le $r[1]) { $hit = $r[2]; break } }
    }
    if ($hit) { $dest = if ($host0 -and $host0 -ne $ip) { "$host0 ($ip)" } else { $ip }; $clave = "destino|$ip" } else { $clave = "destino|$(([string]$host0).ToLower())" }
    if (-not $hit -and $host0 -and $host0 -match '[a-zA-Z]') {
        $x = $host0.ToLower()
        while ($x -and -not $hit) { if ($Revision.malDom.ContainsKey($x)) { $hit = $Revision.malDom[$x] }; $i = $x.IndexOf('.'); if ($i -lt 0) { break }; $x = $x.Substring($i + 1); if ($x.IndexOf('.') -lt 0) { break } }
    }
    if (-not $hit) { return }
    # Lo que el usuario marcó como seguro (la IP o el dominio) ya no avisa.
    if ($Revision.seguros -and ($Revision.seguros.ContainsKey($clave) -or ($host0 -and $Revision.seguros.ContainsKey("destino|$(([string]$host0).ToLower())")))) { return }
    $k = "$app|$dest"; if ($E.malVistos.ContainsKey($k)) { return }
    $E.malVistos[$k] = Get-Date
    Alerta 'seguridad' "Posible malware: $app se conectó a $dest, que aparece en $hit. Tócalo para cortarlo o bloquearlo." "conexiones?app=$([uri]::EscapeDataString($app))" $clave
}

function Iniciar-Hilo($script, [object[]]$argumentos, $pool = $Fijos) {
    $ps = [powershell]::Create(); $ps.RunspacePool = $pool
    [void]$ps.AddScript($script)
    foreach ($a in $argumentos) { [void]$ps.AddArgument($a) }
    return @{ ps = $ps; asinc = $ps.BeginInvoke() }
}

function Liberar-Hilo($h) { if ($h) { try { $h.ps.Dispose() } catch { } } }
function Diferir($ctx, $guion, [object[]]$argumentos, [scriptblock]$fin, $dato, $pool = $Fijos) {
    # La parte lenta va a un hilo ($guion recibe primero $sal, donde deja res/error); al terminar, Revisar-Diferidas llama a
    # $fin con ($ctx, $sal, $dato) en el bucle, que es quien toca el estado del motor. Sin $fin, el hilo responde solo.
    $sal = [hashtable]::Synchronized(@{})
    [void]$Diferidas.Add(@{ ctx = $ctx; sal = $sal; fin = $fin; datos = $dato; t = [DateTime]::UtcNow; hilo = (Iniciar-Hilo $guion (@(, $sal) + $argumentos) $pool) })
}
function Revisar-Diferidas {
    foreach ($d in @($Diferidas)) {
        $listo = $d.hilo.asinc.IsCompleted
        if (-not $listo -and ([DateTime]::UtcNow - $d.t).TotalSeconds -lt $PlazoDiferidas) { continue }
        $Diferidas.Remove($d)
        if ($listo) {
            try { [void]$d.hilo.ps.EndInvoke($d.hilo.asinc) } catch { if (-not $d.sal.error) { $d.sal.error = $_.Exception.Message } }
            Liberar-Hilo $d.hilo
        } else {
            # Si Windows se colgó a mitad de crear una regla, la próxima vuelta relee las reglas.
            $d.sal.error = 'Windows tardó demasiado en responder.'; $E.fwSincT = $null
            try { [void]$d.hilo.ps.BeginStop($null, $null) } catch { }
        }
        $cronD = [Diagnostics.Stopwatch]::StartNew()
        try {
            if ($d.fin) { & $d.fin $d.ctx $d.sal $d.datos }
            elseif ($d.ctx -and $d.sal.error) { Json $d.ctx @{ error = $d.sal.error } 500 }
        } catch {
            $E.ultimoError = "Respuesta de un hilo: $($_.Exception.Message) | $($_.ScriptStackTrace)"
            if ($d.ctx) { try { Json $d.ctx @{ error = "interno: $($_.Exception.Message)" } 500 } catch { try { $d.ctx.Response.Abort() } catch { } } }
        }
        Cronometrar 'Respuesta de un hilo' $cronD
    }
}
function Cronometrar([string]$que, $reloj) {
    # Anota lo que detuvo al motor más de medio segundo y vuelve a poner el reloj en cero.
    $ms = $reloj.Elapsed.TotalMilliseconds; $reloj.Restart()
    if ($ms -lt 500) { return }
    $x = $Lentos[$que]
    if (-not $x) { if ($Lentos.Count -ge 40) { return }; $x = @{ veces = 0; max = 0.0; ultima = '' }; $Lentos[$que] = $x }
    $x.veces++; if ($ms -gt $x.max) { $x.max = $ms }; $x.ultima = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss')
}
function Asegurar-Hilos {
    if (-not $Hilos.protos -or $Hilos.protos.asinc.IsCompleted) { Liberar-Hilo $Hilos.protos; $Hilos.protos = Iniciar-Hilo $LectorProtos @($Protos, $Hilos, $PuertoApi, $Ses.api) }
    if (-not $Hilos.redes -or $Hilos.redes.asinc.IsCompleted) { Liberar-Hilo $Hilos.redes; $Hilos.redes = Iniciar-Hilo $LectorRedes @($Redes, $Hilos) }
    $cronH = [Diagnostics.Stopwatch]::StartNew()
    Revisar-Confirmacion; Cronometrar 'Revisar-Confirmacion' $cronH
    Revisar-Historial; Cronometrar 'Revisar-Historial' $cronH
    Latido; Cronometrar 'Latido' $cronH
    Revisar-Brechas; Cronometrar 'Revisar-Brechas' $cronH
    Sincronizar-Bloqueos $false; Cronometrar 'Sincronizar-Bloqueos' $cronH
    if ($Ajustes.dnsLog -and (-not $Hilos.dns -or $Hilos.dns.asinc.IsCompleted)) {
        $Hilos.dnsActivo = $true
        Liberar-Hilo $Hilos.dns
        $Hilos.dns = Iniciar-Hilo $LectorDns @($Dns, $Hilos, $LogDns)
    }
}

function Cambiar-LogDns([bool]$activo) {
    $l = Get-WinEvent -ListLog $LogDns -ErrorAction Stop
    if ($activo) {
        if (-not $Ajustes.dnsLogPrevio) { $Ajustes.dnsLogPrevio = if ($l.IsEnabled) { 'activo' } else { 'apagado' } }
        if (-not $l.IsEnabled) { $l.IsEnabled = $true; $l.SaveChanges() }
        $Ajustes.dnsLog = $true
    } else {
        $Hilos.dnsActivo = $false
        if ($Ajustes.dnsLogPrevio -eq 'apagado' -and $l.IsEnabled) { $l.IsEnabled = $false; $l.SaveChanges() }
        $Ajustes.dnsLog = $false; $Ajustes.dnsLogPrevio = $null
    }
    Guardar-Ajustes
}

function Proto-Puerto([string]$red, [string]$puerto) {
    # Si sing-box no reconoció el protocolo, se nombra por el puerto (como hace Wireshark cuando no hay disector).
    $p = [int]$puerto
    if ($red -eq 'udp') {
        switch ($p) { 53 { return 'dns' } 123 { return 'ntp' } 443 { return 'quic' } 3478 { return 'stun' } 19302 { return 'stun' } 5353 { return 'mdns' } 1900 { return 'ssdp' } 67 { return 'dhcp' } }
        return 'udp'
    }
    switch ($p) { 443 { return 'tls' } 80 { return 'http' } 53 { return 'dns' } 22 { return 'ssh' } 3389 { return 'rdp' } 853 { return 'dot' } 993 { return 'imaps' } 587 { return 'smtp' } 5228 { return 'tls' } }
    return 'tcp'
}

# Captura de paquetes (pktmon): vive en scripts\modulos\captura.ps1; $Pktmon, $Captura y $DirCapturas están en «Estado».

# Protocolos, conversaciones, extremos y gráficas (GET /api/analisis) viven en scripts\modulos\analisis.ps1.
# El país de cada IP para el mapa (base de DB-IP, GET /api/geo) vive en scripts\modulos\mapa.ps1.

function Lista-Dns([string]$q) {
    $l = @($Dns.ToArray()); [array]::Reverse($l)
    return [ordered]@{ activo = [bool]$Ajustes.dnsLog; error = $Hilos.dnsError; lista = @($l | Select-Object -First 1500) }
}

# ======================= Exposición del PC =======================
# Vive en scripts\modulos\exposicion.ps1 (Rango-Dinamico, Expuesto, GET /api/expuesto y su parte del diagnóstico).

# ======================= Prioridad del juego =======================
# Con los datos del celular todo sale por un solo canal USB y una sola antena: si otra app descarga a toda velocidad, llena la
# cola de la red móvil y los paquetes del juego esperan detrás (sube el ping). El tráfico UDP (partidas, llamadas) y los juegos
# conocidos o marcados van por la vía directa del canal; lo demás pasa por un regulador que, mientras hay un juego activo,
# lo deja usar solo una parte de la velocidad (empieza en el 50 % de la línea). El límite se ajusta solo con el ping: si sube,
# recorta un 40 %; si se mantiene, suelta un 10 %.
$CodigoPuente = @'
using System;
using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
namespace TetherLibre {
    public class Cubeta {
        private readonly object k = new object();
        private double fichas;
        private long ultimo = Stopwatch.GetTimestamp();
        private long tasa;
        // Bytes por segundo; 0 = sin límite.
        public long Tasa { get { return Interlocked.Read(ref tasa); } set { Interlocked.Exchange(ref tasa, value < 0 ? 0 : value); } }
        private double libres = 65536;
        private long ultimoL = Stopwatch.GetTimestamp();
        // ¿Pueden pasar n bytes de una conexión recién abierta sin hacer fila? Hasta la mitad de la velocidad permitida: así las
        // páginas abren aunque haya muchas descargas, el total no pasa del límite y las descargas siguen avanzando.
        public bool Libre(int n) {
            long t = Tasa;
            if (t <= 0) return true;
            lock (k) {
                long ahora = Stopwatch.GetTimestamp();
                libres = Math.Min(Math.Max(65536.0, t * 0.5), libres + (ahora - ultimoL) * (double)t * 0.5 / Stopwatch.Frequency);
                ultimoL = ahora;
                if (libres < n) return false;
                libres -= n;
                return true;
            }
        }
        // Milisegundos que hay que esperar antes de pasar n bytes (ráfaga máxima de 50 ms).
        public int Tomar(int n) {
            long t = Tasa;
            if (t <= 0) return 0;
            lock (k) {
                long ahora = Stopwatch.GetTimestamp();
                fichas += (ahora - ultimo) * (double)t / Stopwatch.Frequency;
                ultimo = ahora;
                double tope = Math.Max(4096.0, t * 0.05);
                if (fichas > tope) fichas = tope;
                fichas -= n;
                if (fichas >= 0) return 0;
                return (int)Math.Ceiling(-fichas * 1000.0 / t);
            }
        }
    }
    public class Puente {
        private readonly TcpListener oyente;
        private readonly int destino;
        private volatile bool parar;
        private long bajados, subidos;
        private int abiertas;
        public readonly Cubeta Bajada = new Cubeta();
        public readonly Cubeta Subida = new Cubeta();
        public long Bajados { get { return Interlocked.Read(ref bajados); } }
        public long Subidos { get { return Interlocked.Read(ref subidos); } }
        public int Abiertas { get { return abiertas; } }
        public int Puerto { get; private set; }
        public string Error = "";
        public Puente(int puertoDestino) {
            destino = puertoDestino;
            oyente = new TcpListener(IPAddress.Loopback, 0);
            oyente.Start(512);
            Puerto = ((IPEndPoint)oyente.LocalEndpoint).Port;
            Task.Run(() => Aceptar());
        }
        public void Detener() { parar = true; try { oyente.Stop(); } catch { } }
        private async Task Aceptar() {
            while (!parar) {
                TcpClient c = null;
                // C# 5 (PowerShell 5.1) no permite await dentro de catch: la pausa va afuera.
                try { c = await oyente.AcceptTcpClientAsync(); }
                catch (Exception ex) { if (parar) return; Error = ex.Message; }
                if (c == null) { await Task.Delay(200); continue; }
                Task t = Atender(c);
            }
        }
        private async Task Atender(TcpClient c) {
            TcpClient d = new TcpClient();
            Interlocked.Increment(ref abiertas);
            try {
                c.NoDelay = true; d.NoDelay = true;
                // Búfer corto hacia el celular: al frenar, la espera se nota rápido en el otro extremo.
                d.ReceiveBufferSize = 65536;
                await d.ConnectAsync(IPAddress.Loopback, destino);
                NetworkStream a = c.GetStream(), b = d.GetStream();
                Task t1 = Copiar(a, b, d.Client, Subida, true);
                Task t2 = Copiar(b, a, c.Client, Bajada, false);
                Task primero = await Task.WhenAny(t1, t2);
                if (primero.IsFaulted) { try { c.Close(); } catch { } try { d.Close(); } catch { } }
                try { await Task.WhenAll(t1, t2); } catch { }
            } catch (Exception) {
            } finally {
                try { c.Close(); } catch { }
                try { d.Close(); } catch { }
                Interlocked.Decrement(ref abiertas);
            }
        }
        private async Task Copiar(NetworkStream de, NetworkStream a, Socket otro, Cubeta k, bool subida) {
            byte[] buf = new byte[16384];
            long pasados = 0;
            while (true) {
                long t = k.Tasa;
                int pedir = t > 0 ? (int)Math.Min(buf.Length, Math.Max(1024, t / 20)) : buf.Length;
                int n = await de.ReadAsync(buf, 0, pedir);
                if (n <= 0) break;
                int espera = k.Tomar(n);
                // Los primeros 64 KB de cada conexión pasan sin hacer fila mientras haya cupo (Libre): si no, con muchas descargas
                // abrir una página esperaba el turno de todas. La espera va por tramos: al quitar el límite se deja de cumplir.
                pasados += n;
                if (espera > 0 && pasados <= 65536 && k.Libre(n)) espera = 0;
                while (espera > 0 && k.Tasa > 0) { int w = Math.Min(espera, 250); await Task.Delay(w); espera -= w; }
                await a.WriteAsync(buf, 0, n);
                if (subida) Interlocked.Add(ref subidos, n); else Interlocked.Add(ref bajados, n);
            }
            try { otro.Shutdown(SocketShutdown.Send); } catch { }
        }
    }
    // Ping ICMP que sale desde una IP del PC (la del Wi-Fi o cable): mide esa red aunque el túnel esté encendido.
    public static class Icmp {
        [DllImport("iphlpapi.dll", SetLastError = true)] private static extern IntPtr IcmpCreateFile();
        [DllImport("iphlpapi.dll")] private static extern bool IcmpCloseHandle(IntPtr h);
        [DllImport("iphlpapi.dll", SetLastError = true)] private static extern uint IcmpSendEcho2Ex(IntPtr h, IntPtr ev, IntPtr apc, IntPtr ctx,
            uint origen, uint destino, byte[] datos, ushort tam, IntPtr opciones, IntPtr respuesta, uint tamRespuesta, uint espera);
        private static uint Dir(IPAddress ip) { return BitConverter.ToUInt32(ip.GetAddressBytes(), 0); }
        // Milisegundos de ida y vuelta; -1 si no respondió a tiempo.
        public static double Enviar(string origen, string destino, int espera) {
            IPAddress o, d;
            if (!IPAddress.TryParse(origen, out o) || !IPAddress.TryParse(destino, out d) || o.AddressFamily != AddressFamily.InterNetwork || d.AddressFamily != AddressFamily.InterNetwork) return -1;
            IntPtr h = IcmpCreateFile();
            if (h == new IntPtr(-1)) return -1;
            IntPtr r = Marshal.AllocHGlobal(256);
            try {
                byte[] datos = new byte[32];
                uint n = IcmpSendEcho2Ex(h, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, Dir(o), Dir(d), datos, (ushort)datos.Length, IntPtr.Zero, r, 256, (uint)espera);
                if (n == 0 || Marshal.ReadInt32(r, 4) != 0) return -1;
                return (double)(uint)Marshal.ReadInt32(r, 8);
            } finally { Marshal.FreeHGlobal(r); IcmpCloseHandle(h); }
        }
    }
    public static class Ventana {
        [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
        // Proceso de la ventana que está al frente (0 si no hay).
        public static int ProcesoActivo() {
            IntPtr h = GetForegroundWindow();
            if (h == IntPtr.Zero) return 0;
            uint p;
            GetWindowThreadProcessId(h, out p);
            return (int)p;
        }
    }
}
'@
function Cargar-Puente {
    if ('TetherLibre.Puente' -as [type]) { return $true }
    if ($Prio.errorTipo) { return $false }
    try { Add-Type -TypeDefinition $CodigoPuente -Language CSharp -ErrorAction Stop; return $true }
    catch { $Prio.errorTipo = $_.Exception.Message; $Prio.error = "El regulador no se pudo preparar: $($_.Exception.Message)"; Evento 'error' $Prio.error; return $false }
}
function Iniciar-Puente([string]$modo = 'celular') {
    # Con el celular: regulador del canal USB y, con dos redes, el del Wi-Fi. Solo con Wi-Fi o cable (monitoreo): el del Wi-Fi.
    Parar-Puente
    if (-not $Ajustes.prioridad -or -not $Modulos.Contains('prioridad') -or -not (Cargar-Puente)) { return }
    if ($modo -eq 'celular') {
        try { $Prio.puente = New-Object TetherLibre.Puente ([int]$PuertoCanal); $Prio.error = ''; $Prio.cuentaT = $null }
        catch { $Prio.puente = $null; $Prio.error = "El regulador no arrancó: $($_.Exception.Message)"; Evento 'error' $Prio.error }
    }
    # Regulador del Wi-Fi: las descargas que salen por el Wi-Fi pasan por él y vuelven a sing-box por una entrada interna.
    if ($Ajustes.dosRedes -or $modo -eq 'monitor') {
        try {
            $l = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $l.Start(); $script:PuertoWifiReg = $l.LocalEndpoint.Port; $l.Stop()
            $Prio.puenteWifi = New-Object TetherLibre.Puente ([int]$PuertoWifiReg)
        } catch { $Prio.puenteWifi = $null; Evento 'error' "El regulador del Wi-Fi no arrancó: $($_.Exception.Message)" }
    }
}
function Parar-Puente {
    foreach ($k in @('puente', 'puenteWifi')) { if ($Prio[$k]) { try { $Prio[$k].Detener() } catch { } }; $Prio[$k] = $null }
}
# La prioridad del juego (detección, limitador según el ping, Ahorro de datos, partidas) y las dos redes viven en
# scripts\modulos\prioridad.ps1. Aquí quedan el regulador, que arranca y para con el túnel del PC, y Restaurar-Ahorro.
function Restaurar-Ahorro {
    # Si TetherLibre se cerró con el Ahorro de datos encendido por él, se apaga al volver a conectar ese celular.
    # (Ojo: en PowerShell $s y $S son la misma variable; por eso se llama $guardado.)
    try { $guardado = if (Test-Path $ArchAhorro) { [IO.File]::ReadAllText($ArchAhorro).Trim() } else { '' } } catch { $guardado = '' }
    if ($guardado -and $guardado -eq [string]$S.serial) {
        $r = Adb @('shell', 'cmd netpolicy set restrict-background false') 5000
        if ($r.codigo -eq 0) { Escribir-Texto $ArchAhorro ''; Evento 'info' 'Se apagó el Ahorro de datos que había quedado encendido en el celular' }
    }
}
# ======================= Dos redes =======================
# Con los datos del celular y además un Wi-Fi o cable con internet: el juego va fijo por la red más estable (medida antes de la
# partida, con margen para no estar cambiando) y las demás apps por la otra, así nada comparte la cola del juego. Durante la
# partida la red del juego no cambia (cambiar de red cambia la IP y el juego se desconecta), salvo que se caiga del todo.
function Red-Alterna {
    $c = @($Redes.lista | Where-Object { $_.tipo -in @('Ethernet', 'Wi-Fi') -and @($_.ipv4).Count -and @(@($_.puerta) | Where-Object { "$_" -match '^\d+\.\d+\.\d+\.\d+$' }).Count -and $_.conectividad -ne 'Sin internet' } |
        Sort-Object { $_.tipo -ne 'Ethernet' })
    if (-not $c.Count) { return $null }
    $x = $c[0]
    return @{ nombre = [string]$x.nombre; tipo = [string]$x.tipo; red = $(if ($x.wifi -and $x.wifi.ssid) { [string]$x.wifi.ssid } else { [string]$x.red }); ip = [string](@($x.ipv4)[0] -replace '/.*$', '') }
}
# El medidor de las dos redes, el reparto (Revisar-Redes) y su estado viven en scripts\modulos\prioridad.ps1.

# ======================= Máquina de estados =======================
function Arq([string]$abi) {
    if ($abi -like 'arm64*') { return 'arm64' }
    if ($abi -like 'armeabi*') { return 'arm' }
    throw "Este celular usa la arquitectura «$abi», que TetherLibre no soporta."
}

function Api-Muerta {
    # sing-box trabado: 10 consultas seguidas sin respuesta (unos 30 s) y tampoco contesta la más liviana. Una consulta lenta, o
    # una lista de conexiones enorme, no es razón para cerrar el túnel: eso corta las conexiones de todo el PC.
    if ($E.apiFallos -lt 10) { return $false }
    try { [void](Clash 'GET' '/version'); $E.apiFallos = 0; return $false } catch { return $true }
}
function Monitor {
    # Monitoreo con la red normal del PC mientras los datos del celular están apagados.
    if (-not $Ajustes.monitoreo) { return }
    if ($Proc.pc -and -not $Proc.pc.HasExited -and $Proc.modo -eq 'monitor') {
        $edad = ((Get-Date) - $Proc.inicioPc).TotalSeconds
        if ($E.apiLista -and $edad -ge 20) { Tun-Funciona }
        # Vivo pero sin responder: el adaptador no abrió o sing-box se trabó. Se cierra y se trata como arranque fallido.
        elseif (-not $E.apiLista -and $edad -ge 45 -and (Api-Muerta)) {
            $u = Ultimas 'pc-errores.log'; Detener-PC
            if (Revisar-Tun $u) { Evento 'error' $E.tunMsg; $E.monitorEspera = $E.bloqueoTun; return }
            Evento 'error' "El monitoreo de red $(if ($E.apiVista) { 'dejó de responder' } else { 'no abrió el adaptador en 45 s' }); se reintenta en 30 s. $u"; $E.monitorEspera = (Get-Date).AddSeconds(30)
        }
        return
    }
    if ((Get-Date) -lt $E.monitorEspera -or (Get-Date) -lt $E.bloqueoTun) { return }
    # sing-box se rinde con el adaptador a los 15 s: una caída en el primer minuto es un arranque fallido.
    if ($Proc.modo -eq 'monitor' -and $Proc.pc -and $Proc.pc.HasExited -and ((Get-Date) - $Proc.inicioPc).TotalSeconds -lt 60) {
        $u = Ultimas 'pc-errores.log'
        if (Revisar-Tun $u) { Evento 'error' $E.tunMsg; $Proc.pc = $null; $Proc.modo = $null; $E.monitorEspera = $E.bloqueoTun; return }
        Evento 'error' "El monitoreo de red se cerró al arrancar; se reintenta en 30 s. $u"
        $Proc.pc = $null; $E.monitorEspera = (Get-Date).AddSeconds(30); return
    }
    if (-not (Verificar-Paquete 'win')) {
        $Seg.integridad = 'falta o cambió sing-box para Windows'
        Evento 'error' 'No se inicia el monitoreo: sing-box para Windows falta o cambió. Vuelve a descomprimir TetherLibre.'
        $E.monitorEspera = (Get-Date).AddMinutes(5); return
    }
    if ($Seg.integridad -eq 'sin revisar') { $Seg.integridad = 'verificada' }
    Detener-PC
    Iniciar-PC 'monitor'
    Evento 'info' "Monitoreo de red activo ($(Red-Actual))"
}


function Desactivar-Adaptadores($sal, [string[]]$nombres, [bool]$activar, [string]$archivo) {
    # Los que desactiva TetherLibre quedan anotados en $archivo (nombre y PnPDeviceID): al apagar el ajuste o al desinstalar
    # se reactivan solo esos; si Windows no los tiene ahora (celular desconectado), por su identificador con pnputil.
    $anotados = @(if (Test-Path -LiteralPath $archivo) { [IO.File]::ReadAllLines($archivo) | Where-Object { $_ } })
    $hechos = @(); $nuevos = @(); $errores = @()
    if ($activar) { $nombres = @($anotados | ForEach-Object { ($_ -split "`t")[0] }) }
    $todos = @(Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue)
    foreach ($n in $nombres) {
        try {
            $a = @($todos | Where-Object { $_.Name -eq $n })
            if ($activar) {
                if ($a.Count) { $a | Enable-NetAdapter -Confirm:$false -ErrorAction Stop }
                else {
                    $id = @(@($anotados | Where-Object { ($_ -split "`t")[0] -eq $n })[0] -split "`t")[1]
                    if (-not $id) { throw 'Windows no lo tiene ahora (¿celular desconectado?)' }
                    $o = & pnputil.exe /enable-device $id 2>&1
                    if ($LASTEXITCODE -ne 0) { throw "pnputil: $($o -join ' ')" }
                }
            } else {
                if (-not $a.Count) { throw 'Windows no lo tiene ahora (¿celular desconectado?)' }
                $a | Disable-NetAdapter -Confirm:$false -ErrorAction Stop
                $nuevos += "$n`t$($a[0].PnPDeviceID)"
            }
            $hechos += $n
        } catch { $errores += "${n}: $($_.Exception.Message)" }
    }
    $quedan = @($anotados | Where-Object { $hechos -notcontains ($_ -split "`t")[0] })
    if (-not $activar) { $quedan += $nuevos }
    try { [IO.File]::WriteAllLines($archivo, [string[]]$quedan) } catch { $errores += $_.Exception.Message }
    $sal.res = $hechos -join ', '; if ($errores.Count) { $sal.error = $errores -join '; ' }
}

function Bloquear-AnclajeWindows {
    # El operador cuenta como datos para compartir todo lo que pase por el anclaje USB del celular. Con «Apagar el anclaje
    # USB» activo, apenas Windows muestra ese adaptador (Remote NDIS / NCM) se desactiva: así no pasa nada por él, aunque
    # el celular lo haya encendido solo y esté o no conectado a TetherLibre.
    if (-not $Ajustes.apagarAnclaje -or $E.usbBloqueando -or (Get-Date) -lt $E.usbEspera) { return }
    # El de Android se ve en Windows como «Remote NDIS based Internet Sharing Device»; otro RNDIS o NCM (un módem, un dock
    # USB-C) solo si TetherLibre tiene el celular a la vista por adb.
    $usb = [string[]]@($Redes.lista | Where-Object { $_.tipo -eq 'USB' -and ([string]$_.descripcion -match 'Internet Sharing|uso compartido de Internet' -or $S.serial) } | ForEach-Object { [string]$_.nombre })
    if (-not $usb.Count) { return }
    # Nunca la única red con internet del PC (por ejemplo un módem USB): se avisa una vez y se deja.
    # Cuenta como otra red el túnel de TetherLibre solo si sale por el celular (en monitoreo va montado sobre la misma red).
    if (-not @($Redes.lista | Where-Object { $_.conectividad -eq 'Internet' -and (($_.tipo -in @('Wi-Fi', 'Ethernet') -and @($_.puerta).Count) -or ($_.tipo -eq 'TetherLibre' -and $S.fase -eq 'conectado')) }).Count) {
        if (-not $E.usbSolo) { $E.usbSolo = $true; Evento 'aviso' 'El anclaje USB del celular es la única red con internet del PC: no se desactiva, pero gasta datos de compartir. Apágalo en el celular y usa TetherLibre.' }
        return
    }
    $E.usbSolo = $false; $E.usbBloqueando = $true
    Diferir $null ${function:Desactivar-Adaptadores} @($usb, $false, $ArchAnclajeOff) {
        param($ctx, $sal)
        $E.usbBloqueando = $false; $E.usbEspera = (Get-Date).AddSeconds($(if ($sal.error) { 300 } else { 10 }))
        if ($sal.error) { if ($sal.error -ne $E.usbError) { Evento 'aviso' "Windows tiene conectado el anclaje USB del celular y no se pudo desactivar ($($sal.error)): apágalo en el celular, gasta datos de compartir." }; $E.usbError = $sal.error }
        else { $E.usbError = ''; Evento 'aviso' "Windows tenía conectado el anclaje USB del celular ($($sal.res)): se desactivó para que no gaste datos de compartir." }
    }
}

function Reactivar-Pendientes {
    if ($Ajustes.apagarAnclaje -or $E.usbBloqueando -or (Get-Date) -lt $E.usbEspera) { return }
    $E.usbEspera = (Get-Date).AddMinutes(1)
    if (-not (Test-Path -LiteralPath $ArchAnclajeOff) -or -not (Get-Item -LiteralPath $ArchAnclajeOff).Length) { return }
    $E.usbBloqueando = $true
    Diferir $null ${function:Desactivar-Adaptadores} @([string[]]@(), $true, $ArchAnclajeOff) {
        param($ctx, $sal)
        $E.usbBloqueando = $false
        if ($sal.res) { Evento 'info' "Se volvió a activar en Windows el anclaje USB ($($sal.res))" }
        if ($sal.error -and $sal.error -ne $E.usbError) { Evento 'aviso' "No se pudo volver a activar en Windows el anclaje USB: $($sal.error)" }
        $E.usbError = [string]$sal.error
    }
}

function Paso {
    Bloquear-AnclajeWindows; Reactivar-Pendientes
    if ($E.redAppsPend -and -not $Prio.partidaDesde -and ($S.fase -eq 'conectado' -or $Proc.modo -eq 'monitor')) { $E.redAppsPend = $false; Reaplicar }
    if (-not $S.quiere) {
        if ($S.fase -ne 'detenido' -and $S.fase -ne 'error') { Detener-Todo; Fase 'detenido' 'Datos del celular apagados'; Evento 'info' 'Datos del celular apagados' }
        elseif ($S.fase -eq 'error' -and $Proc.modo -eq 'celular') {
            # Error-Fase deja vivo el túnel del celular (retiene el tráfico para reintentar): al apagar los datos se cierra,
            # si no, todo seguiría yendo a un canal muerto.
            Detener-PC; Fase 'detenido' 'Datos del celular apagados'; Evento 'info' 'Datos del celular apagados'
        }
        elseif ($S.fase -eq 'error' -and $S.mensaje -eq $E.tunMsg) { Fase 'detenido' 'Datos del celular apagados' }
        Monitor
        return
    }
    switch ($S.fase) {
        'detenido' {
            $Ses.usuario = Aleatorio 12; $Ses.clave = Aleatorio 24
            $script:PuertoCanal = Get-Random -Minimum 20000 -Maximum 60000
            $T.celU = 0.0; $T.celD = 0.0
            Evento 'info' 'Datos del celular solicitados'
            Fase 'instalando' 'Verificando los programas'
        }
        'error' { if ($Proc.modo -ne 'celular') { Monitor }; if ((Get-Date) -ge $S.reintento) { Fase 'instalando' 'Reintentando' } }
        'instalando' {
            if (-not (Asegurar-Paquete 'adb')) { return }
            if (-not (Asegurar-Paquete 'win')) { return }
            $Seg.integridad = 'verificada'
            Iniciar-ServidorAdb
            $S.sinCel = $null; $S.adbAuto = 0
            Fase 'esperando' 'Buscando el celular'; $S.capturaCel = $false
        }
        { $_ -eq 'esperando' -or $_ -eq 'reconectando' } {
            # Si el canal con el celular se perdió y hay un Wi-Fi o cable con internet, a los 10 s el PC deja de retener el
            # tráfico y usa esa red (con el monitoreo, si está encendido) mientras vuelve el celular; al volver, «canal»
            # rehace el túnel del celular.
            # Mientras tanto el monitoreo se vigila igual que con los datos apagados (cambio de red, caída, ajustes que lo
            # cerraron con Reaplicar); si no, un bloqueo nuevo dejaba el túnel cerrado hasta que volviera el celular.
            # Sin ningún túnel abierto (p. ej. motor recién reiniciado) el celular tiene 10 s para aparecer: abrir el monitoreo
            # para cerrarlo enseguida demoraba la conexión y arriesgaba dejar trabado el adaptador (error 654).
            if ($Proc.modo -ne 'celular' -and ($Proc.modo -or ((Get-Date) - $S.cambio).TotalSeconds -ge 10)) { Monitor }
            if ($S.fase -eq 'reconectando' -and $Proc.modo -eq 'celular' -and ((Get-Date) - $S.cambio).TotalSeconds -ge 10) {
                $alt = Red-Alterna
                if ($alt) {
                    Evento 'aviso' "El celular no responde: mientras vuelve, el PC usa $($alt.tipo) $($alt.red)"
                    Detener-PC; $E.monitorEspera = [datetime]::MinValue; Monitor
                    $S.mensaje = "Esperando al celular (mientras tanto, por $($alt.tipo) $($alt.red))"
                }
            }
            if ($E.adbReiniciando) { $S.mensaje = 'Reiniciando adb'; return }
            $r = Buscar-Celular
            if (-not $r.serial) {
                $S.mensaje = $r.aviso
                # adb que no ve el celular (o lo ve sin responder): a los 20 s se reinicia, hasta 3 veces mientras no aparezca.
                # Sin autorizar no se toca (lo resuelve el usuario aceptando el aviso en el celular), ni un adb de otro programa.
                if ($r.aviso -like 'Acepta*' -or $E.adbPrevio) { $S.sinCel = $null; return }
                if (-not $S.sinCel) { $S.sinCel = Get-Date; return }
                if (((Get-Date) - $S.sinCel).TotalSeconds -ge 20 -and [int]$S.adbAuto -lt 3) {
                    $S.adbAuto = [int]$S.adbAuto + 1; $S.sinCel = Get-Date
                    Reiniciar-Adb 'no veía el celular'
                }
                return
            }
            $S.sinCel = $null; $S.adbAuto = 0
            $S.prefijo = @('-s', $r.serial); $S.serial = $r.serial
            Leer-InfoCelular
            if (-not $S.cel.abi) { $S.mensaje = 'Leyendo el celular'; return }
            if (Apagar-Anclaje) { $S.mensaje = 'Apagando el anclaje USB del celular'; return }
            $S.arq = Arq $S.cel.abi
            $S.proxInfo = (Get-Date).AddSeconds(20)
            Fase 'motor' "Preparando $($S.cel.marca) $($S.cel.modelo)"
        }
        'motor' {
            if (-not (Asegurar-Paquete $S.arq)) { return }
            $bin = Join-Path $DirBin "android-$($S.arq)\sing-box"
            $md5 = Huella-Cache $bin 'MD5'
            $r = Adb @('shell', "md5sum $DirCel/$ExeCel 2>/dev/null")
            if ((($r.texto.Trim()) -split '\s+')[0] -ne $md5) {
                [void](Adb @('shell', "mkdir -p $DirCel; chmod 700 $DirCel"))
                $argumentos = "$($S.prefijo -join ' ') push `"$bin`" $DirCel/$ExeCel"
                $Proc.push = Start-Process -FilePath $AdbExe -ArgumentList $argumentos -NoNewWindow -PassThru `
                    -RedirectStandardOutput (Join-Path $DirLog 'copia.log') -RedirectStandardError (Join-Path $DirLog 'copia-errores.log')
                $null = $Proc.push.Handle; Unir-Grupo $Proc.push
                Fase 'copiando' 'Copiando el motor al celular'
            } else { Abrir-Canal }
        }
        'copiando' {
            # Un USB trabado a mitad de la copia dejaba esta fase para siempre (con el tráfico retenido).
            if (-not $Proc.push.HasExited) { if (((Get-Date) - $S.cambio).TotalSeconds -gt 120) { throw 'La copia del motor al celular no terminó en 2 minutos: revisa el cable.' }; return }
            if ($Proc.push.ExitCode -ne 0) { throw "No se pudo copiar el motor al celular. $(Ultimas 'copia-errores.log')" }
            $Proc.push = $null
            Abrir-Canal
        }
        'canal' {
            if (Probar-Canal) {
                if ($Proc.pc -and -not $Proc.pc.HasExited -and $Proc.modo -eq 'celular') { if ($E.apiLista) { Conectado } else { Fase 'iniciando' 'Esperando la conexión del PC' } }
                else { Detener-PC; Iniciar-PC 'celular'; Fase 'iniciando' 'Pasando el PC a los datos del celular' }
                return
            }
            if ($Proc.cel.HasExited) { throw "El motor del celular se cerró. $(Ultimas 'celular-errores.log')" }
            if (((Get-Date) - $S.cambio).TotalSeconds -gt 25) { throw 'El celular no abrió el canal a tiempo.' }
        }
        'iniciando' {
            if ($Proc.pc.HasExited) { $u = Ultimas 'pc-errores.log'; if (Revisar-Tun $u) { throw $E.tunMsg }; throw "La conexión del PC no arrancó. $u" }
            $ok = $false
            try { [void](Clash 'GET' '/version'); $ok = $true } catch { }
            if ($ok) { Conectado; return }
            if (((Get-Date) - $S.cambio).TotalSeconds -gt 20) { $u = Ultimas 'pc-errores.log'; Detener-PC; if (Revisar-Tun $u) { throw $E.tunMsg }; throw "La conexión del PC no respondió a tiempo. $u" }
        }
        'conectado' {
            if (-not $Proc.pc -or $Proc.pc.HasExited) { Evento 'aviso' "La conexión del PC se cerró; se reinicia. $(Ultimas 'pc-errores.log')"; Iniciar-PC 'celular'; Fase 'iniciando' 'Reiniciando la conexión del PC'; return }
            # Trabado, el túnel retendría el tráfico de todo el PC sin fin.
            if (Api-Muerta) { Evento 'aviso' 'La conexión del PC dejó de responder; se reinicia'; Detener-PC; Iniciar-PC 'celular'; Fase 'iniciando' 'Reiniciando la conexión del PC'; return }
            if (-not $Proc.cel -or $Proc.cel.HasExited) { Evento 'aviso' 'Se perdió el canal con el celular'; Fase 'reconectando' 'Esperando al celular (el tráfico queda retenido)'; return }
            if ((Get-Date) -ge $S.proxInfo) { Leer-InfoCelular; $S.proxInfo = (Get-Date).AddSeconds(20); [void](Apagar-Anclaje) }
        }
    }
}

function Conectado {
    Tun-Funciona
    $S.erroresSeguidos = 0
    if (-not $S.desde) { $S.desde = Get-Date; $CelApps.base = $null; $CelApps.lista = @(); $CelApps.nombres = $null; $CelApps.t = ''; $CelApps.error = '' }
    $CelApps.serial = [string]$S.serial; $CelApps.activo = $true
    try { Guardar-IdentidadAdb } catch { }
    try { Restaurar-Ahorro } catch { }
    Fase 'conectado' 'Conectado'
    if (-not $S.capturaCel) { $S.capturaCel = $true; Captura-Celular }
    Evento 'info' "Conectado por $($S.cel.marca) $($S.cel.modelo) · $($S.cel.operador) $($S.cel.red)"
}

function Resumen-Trafico {
    # Cifras de consumo para soporte: conexiones abiertas, totales de hoy y las 5 apps que más consumen.
    try {
        $tot = Total-Hoy; $mb = 1048576
        $top = @($Datos.dia.apps.Keys | Sort-Object { - ([double]$Datos.dia.apps[$_].u + [double]$Datos.dia.apps[$_].d) } | Select-Object -First 5 |
            ForEach-Object { [ordered]@{ app = $_; mb = [math]::Round(([double]$Datos.dia.apps[$_].u + [double]$Datos.dia.apps[$_].d) / $mb, 2) } })
        return [ordered]@{ conexionesAbiertas = $(if ($E.snap) { @($E.snap).Count } else { 0 }); hoySubidaMB = [math]::Round($tot.u / $mb, 2); hoyBajadaMB = [math]::Round($tot.d / $mb, 2)
            appsHoy = $Datos.dia.apps.Count; destinosHoy = $Datos.dia.hosts.Count; masConsumo = $top }
    } catch { return [ordered]@{ error = $_.Exception.Message } }
}

function Escribir-Diagnostico {
    # Estado legible para soporte en la carpeta del programa (sin claves, tokens ni seriales).
    # La ventana ya no es administrador: anota en %LOCALAPPDATA%; se copia aquí cuando cambia (las últimas 200 líneas).
    try {
        $lv = if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'TetherLibre\app.log' }
        # Elevado con otra cuenta de administrador, el de la ventana está en otro perfil: el más reciente.
        if (-not $lv -or -not (Test-Path -LiteralPath $lv)) { $lv = @(Get-ChildItem -Path "$env:SystemDrive\Users\*\AppData\Local\TetherLibre\app.log" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | ForEach-Object { $_.FullName })[-1] }
        if ($lv -and (Test-Path -LiteralPath $lv)) { $tv = (Get-Item -LiteralPath $lv).LastWriteTime; if ($tv -ne $E.ventanaLogT) { [IO.File]::WriteAllLines((Join-Path $DirDiag 'app-ventana.log'), [string[]]@([IO.File]::ReadAllLines($lv) | Select-Object -Last 200)); $E.ventanaLogT = $tv } }
    } catch { }
    try {
        $c = $S.cel
        $d = [ordered]@{
            t = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss'); versionApp = $VersionApp; revision = $RevServidor; carpeta = $Raiz
            fase = $S.fase; mensaje = $S.mensaje; quiere = $S.quiere; modo = $Proc.modo; red = $E.red; adaptador = (Aviso-Tun); wintun = @($E.wintun); lanzador = (Ultimas-Lanzador)
            procesos = [ordered]@{ pc = [bool]($Proc.pc -and -not $Proc.pc.HasExited); celular = [bool]($Proc.cel -and -not $Proc.cel.HasExited) }
            celular = [ordered]@{ marca = $c.marca; modelo = $c.modelo; android = $c.android; abi = $c.abi; operador = $c.operador; red = $c.red; senal = $c.senal; anclaje = $c.anclaje; wifi = $c.wifi }
            seguridad = [ordered]@{ carpeta = $Seg.carpeta; integridad = $Seg.integridad; rechazos = $Seg.rechazos }
            ajustes = [ordered]@{ monitoreo = $Ajustes.monitoreo; discreto = $Ajustes.discreto; dns = $Ajustes.dns; bloqueadas = @($Ajustes.bloqueadas) }
            trafico = (Resumen-Trafico)
            pings = @(Resumen-Pings)
            cortafuegos = [ordered]@{ ipsEnElTunel = @($E.ipsBloq); reglas = @($E.reglasFw | ForEach-Object { "$($_.nombre)$(if (-not $_.activa) { ' (apagada)' })" }) }
            sinTetherLibre = @($Actividad.brechas | Select-Object -Last 6 | ForEach-Object { [ordered]@{ desde = $_.desde; hasta = $_.hasta; estado = $_.estado; total = $_.total; error = $_.error; apps = @(if ($_.apps -is [hashtable]) { $_.apps.Keys }) } })
            analisis = [ordered]@{ protocolosLeidos = [bool]$Hilos.protosVivo; protosEnMemoria = $Protos.Count; conexionesConProtocolo = $E.connProto.Count
                protocolosHoy = @($Datos.dia.protos.Keys); conversacionesHoy = $Datos.dia.conv.Count; dnsActivo = [bool]$Ajustes.dnsLog; dnsConsultas = $Dns.Count; dnsError = $Hilos.dnsError
                bittorrent = @($Datos.dia.conv.Values | Where-Object { $_.p -eq 'bittorrent' } | Sort-Object { - ([double]$_.u + [double]$_.d) } | Select-Object -First 8 |
                    ForEach-Object { "$($_.ip):$($_.pt) $([math]::Round(([double]$_.u + [double]$_.d) / 1048576, 1)) MB $(@($_.apps) -join ',') $($_.t1)→$($_.t2)" })
                sinIdentificar = @($E.snap | Where-Object { $_.app -eq 'Sin identificar' } | Select-Object -First 12 |
                    ForEach-Object { "$($_.red) $($_.ip):$($_.puerto) origen $($_.origen) $($_.proto) $([math]::Round(($_.u + $_.d) / 1048576, 2)) MB" })
                puertosConocidos = $E.tablaPuertos.Count }
            historial = [ordered]@{ diasResumidos = $Resumen.Count; diasGuardados = @($Historial.fechas).Count; enCola = $Historial.cola.Count; leyendo = [string]$Historial.actual; sumados = @($Historial.orden) }
            redes = @($Redes.lista | ForEach-Object { [ordered]@{ nombre = $_.nombre; tipo = $_.tipo; red = $_.red; conectividad = $_.conectividad; principal = $_.principal; ipv4 = $_.ipv4; puerta = $_.puerta; metrica = $_.metrica; wifi = $_.wifi } }); redesError = $Redes.error
            ultimoError = $E.ultimoError
            lentos = @($Lentos.Keys | Sort-Object { - $Lentos[$_].max } | ForEach-Object { "$($_): hasta $([int]$Lentos[$_].max) ms, $($Lentos[$_].veces) veces (la última $($Lentos[$_].ultima))" })
            logs = [ordered]@{ pc = (Ultimas 'pc-errores.log' 15); celular = (Ultimas 'celular-errores.log' 15); copia = (Ultimas 'copia-errores.log' 8) }
            eventos = @($Eventos | Select-Object -Last 150)
        }
        $partes = Partes-Modulos 'diagnostico'; foreach ($c in @($partes.Keys)) { if (-not $d.Contains($c)) { $d[$c] = $partes[$c] } }
        $d.modulos = @(Estado-Modulos)
        Escribir-Texto (Join-Path $DirDiag 'estado.json') (ConvertTo-Json -InputObject $d -Depth 6)
    } catch { }
}

function Detener-LadoCelular {
    try { Detener-Celular } catch { }
    foreach ($k in @('cel', 'push')) { if ($Proc[$k] -and -not $Proc[$k].HasExited) { try { Stop-Process -Id $Proc[$k].Id -Force } catch { } }; $Proc[$k] = $null }
}

function Error-Fase([string]$msg) {
    # Solo se reinicia el lado del celular: el monitoreo sigue, y con los datos del celular el tráfico queda retenido.
    Evento 'error' $msg
    Detener-LadoCelular
    # Si el error se repite y hay un Wi-Fi o cable con internet, el PC lo usa mientras tanto (como en «reconectando»): el
    # ciclo error → reintento nunca pasa 10 s en «reconectando» y, sin esto, el PC se quedaba sin red. «canal» rehace el
    # túnel del celular cuando vuelva a funcionar.
    $S.erroresSeguidos = [int]$S.erroresSeguidos + 1
    if ($S.erroresSeguidos -ge 2 -and $Proc.modo -eq 'celular') {
        $alt = Red-Alterna
        if ($alt) { Evento 'aviso' "El celular sigue fallando: mientras tanto, el PC usa $($alt.tipo) $($alt.red)"; Detener-PC; $E.monitorEspera = [datetime]::MinValue }
    }
    Fase 'error' $msg
    $S.reintento = (Get-Date).AddSeconds(6)
    if ($msg -eq $E.tunMsg -and $E.bloqueoTun -gt $S.reintento) { $S.reintento = $E.bloqueoTun }
}

# ======================= Servidor HTTP =======================
# El panel se sirve con todo lo que haya en ui\ y en sus subcarpetas de un nivel (vistas nuevas incluidas), solo de los
# tipos conocidos; cada archivo con su ruta web (/app.js, /vistas/juegos.js).
function Archivos-UI {
    $d = New-Object IO.DirectoryInfo $DirUI
    if (-not $d.Exists) { return @() }
    $base = $d.FullName.TrimEnd('\', '/').Length
    return @(@($d.GetFiles()) + @($d.GetDirectories() | ForEach-Object { $_.GetFiles() }) | Where-Object { $TiposUI.ContainsKey($_.Extension.ToLower()) } |
        Sort-Object FullName | ForEach-Object { @{ web = $_.FullName.Substring($base).Replace('\', '/'); f = $_ } })
}
function Leer-Estaticos {
    $tabla = @{}
    foreach ($x in Archivos-UI) { $tabla[$(if ($x.web -eq '/index.html') { '/' } else { $x.web })] = @{ tipo = $TiposUI[$x.f.Extension.ToLower()]; bytes = [IO.File]::ReadAllBytes($x.f.FullName) } }
    return $tabla
}
$Estaticos = Leer-Estaticos

function Responder($ctx, [int]$codigo, [string]$tipo, [byte[]]$cuerpo) {
    $r = $ctx.Response
    $r.StatusCode = $codigo
    $r.ContentType = $tipo
    $r.Headers['Content-Security-Policy'] = "default-src 'none'; script-src 'self'; style-src 'self'; font-src data:; img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"
    $r.Headers['X-Content-Type-Options'] = 'nosniff'
    $r.Headers['X-Frame-Options'] = 'DENY'
    $r.Headers['Cache-Control'] = 'no-store'
    $r.Headers['Referrer-Policy'] = 'no-referrer'
    $r.Headers['Cache-Control'] = 'no-store'
    $r.Headers['Cross-Origin-Opener-Policy'] = 'same-origin'
    $r.Headers['Cross-Origin-Resource-Policy'] = 'same-origin'
    $r.ContentLength64 = $cuerpo.Length
    $r.OutputStream.Write($cuerpo, 0, $cuerpo.Length)
    $r.OutputStream.Close()
}

# Un archivo grande (captura de hasta 200 MB, base de países) se lee y se manda desde un hilo.
$EnviarArchivo = {
    param($sal, [string]$Defs, $ctx, [string]$ruta)
    . ([scriptblock]::Create($Defs))
    try { Responder $ctx 200 'application/octet-stream' ([IO.File]::ReadAllBytes($ruta)) } catch { $sal.error = $_.Exception.Message }
}

function Json($ctx, $obj, [int]$codigo = 200) {
    Responder $ctx $codigo 'application/json; charset=utf-8' ($Utf8.GetBytes((ConvertTo-Json -InputObject $obj -Depth 8 -Compress)))
}

function Rechazar($ctx, [int]$codigo, [string]$motivo) {
    $Seg.rechazos++
    $ahora = Get-Date
    while ($Seg.avisos.Count -gt 0 -and ($ahora - $Seg.avisos[0]).TotalSeconds -gt 60) { $Seg.avisos.RemoveAt(0) }
    if ($Seg.avisos.Count -lt 30) { [void]$Seg.avisos.Add($ahora); Evento 'seguridad' "Petición rechazada: $motivo" }
    Json $ctx @{ error = 'rechazada' } $codigo
}

function Fallo-Clave($ctx) {
    $ahora = Get-Date
    [void]$Seg.fallos.Add($ahora)
    while ($Seg.fallos.Count -gt 0 -and ($ahora - $Seg.fallos[0]).TotalSeconds -gt 60) { $Seg.fallos.RemoveAt(0) }
    Rechazar $ctx 401 'clave de sesión incorrecta o ausente'
    if ($Seg.fallos.Count -ge 20) {
        $Seg.bloqueo = $ahora.AddMinutes(2); $Seg.fallos.Clear()
        Evento 'seguridad' 'Demasiados intentos con clave incorrecta: la API queda cerrada 2 minutos.'
    }
}

function Hmac([string]$clave, [string]$texto) {
    $h = New-Object Security.Cryptography.HMACSHA256 (, $Utf8.GetBytes($clave))
    $b = $h.ComputeHash($Utf8.GetBytes($texto)); $h.Dispose()
    return [Convert]::ToBase64String($b).TrimEnd('=').Replace('+', '-').Replace('/', '_')
}

# ======================= Inicio con Windows y actualizaciones =======================
$ExeApp = Join-Path $Raiz 'TetherLibre.exe'
$NombreTarea = 'TetherLibre'
$NombreTareaMotor = 'TetherLibre Motor'
function Estado-Inicio {
    $t = $null; try { $t = Get-ScheduledTask -TaskName $NombreTarea -ErrorAction Stop } catch { }
    $reg = $null; try { $reg = (Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name $NombreTarea -ErrorAction Stop).$NombreTarea } catch { }
    $ruta = if ($t) { [string]$t.Actions[0].Execute } elseif ($reg) { ([string]$reg -replace '^"([^"]+)".*$', '$1') } else { '' }
    return [ordered]@{ activo = [bool]($t -or $reg); modo = $(if ($t) { 'tarea' } elseif ($reg) { 'registro' } else { '' }); ruta = $ruta
        esta = ($ruta -and [string]::Equals($ruta, $ExeApp, [StringComparison]::OrdinalIgnoreCase)); blindada = ($Seg.carpeta -eq 'blindada') }
}
function Leer-Inicio($sal, [string]$Defs, [string]$NombreTarea, [string]$ExeApp, $Seg) {
    # Get-ScheduledTask tarda hasta un segundo: Revisar-Archivos lo lee en un hilo.
    . ([scriptblock]::Create($Defs))
    try { $sal.res = Estado-Inicio } catch { $sal.error = $_.Exception.Message }
}
function Ruta-Final([string]$archivo) {
    # Ruta real de un archivo según Windows (sin enlaces, unidades subst ni nombres cortos); '' si no se puede saber.
    try {
        Add-Type -Namespace TetherLibreLanzador -Name Ruta -MemberDefinition '[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern uint GetFinalPathNameByHandleW(Microsoft.Win32.SafeHandles.SafeFileHandle h, System.Text.StringBuilder b, uint n, uint f);'
        $fs = [IO.File]::Open($archivo, 'Open', 'Read', 'ReadWrite, Delete')
        try {
            $b = New-Object Text.StringBuilder 2048
            if (-not [TetherLibreLanzador.Ruta]::GetFinalPathNameByHandleW($fs.SafeFileHandle, $b, 2048, 0)) { return '' }
            return ($b.ToString() -replace '^\\\\\?\\UNC\\', '\\' -replace '^\\\\\?\\', '')
        } finally { $fs.Dispose() }
    } catch { return '' }
}

function Lanzador-Valido {
    # El lanzador sirve si la carpeta está blindada, su ruta es la real (el lanzador la compara igual) y el archivo es el
    # de esta copia de TetherLibre (otra copia pudo reescribirlo).
    $lz = Join-Path $DirPrograma 'lanzador.ps1'
    if ($Seg.carpeta -ne 'blindada' -or $Raiz -match '[\[\]`]' -or -not $E.rutaExacta) { return $false }
    try { return [IO.File]::ReadAllText($lz) -eq (Texto-Lanzador) } catch { return $false }
}

function Texto-Lanzador {
    # Lo corre la tarea «TetherLibre Motor» como administrador desde la carpeta de datos (solo administradores escriben ahí).
    # Antes de abrir el motor comprueba que la carpeta del programa siga siendo solo de administradores (si alguien la
    # cambió por otra o por un enlace, no abre nada) y que la ventana de esa carpeta esté abierta.
    $t = @'
# TetherLibre · lanzador del motor. Lo escribe el motor; lo corre la tarea «TetherLibre Motor» como administrador.
param([string]$Token = '', [string]$Verificador = '')
$ErrorActionPreference = 'Stop'
$raiz = '@@RAIZ@@'
$guion = [IO.Path]::Combine($raiz, 'scripts', 'servidor.ps1')
$registro = [IO.Path]::Combine($raiz, 'datos-programa', 'lanzador.log')
function Salir([int]$codigo, [string]$motivo) {
    try {
        if ((Test-Path -LiteralPath $registro) -and (Get-Item -LiteralPath $registro).Length -gt 65536) { [IO.File]::WriteAllLines($registro, [string[]]@([IO.File]::ReadAllLines($registro) | Select-Object -Last 200)) }
        [IO.File]::AppendAllText($registro, (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + "  no se abrió el motor: $motivo`r`n")
    } catch { }
    exit $codigo
}
function Ruta-Final($fs) {
    Add-Type -Namespace TetherLibreLanzador -Name Ruta -MemberDefinition '[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern uint GetFinalPathNameByHandleW(Microsoft.Win32.SafeHandles.SafeFileHandle h, System.Text.StringBuilder b, uint n, uint f);'
    $b = New-Object Text.StringBuilder 2048
    if (-not [TetherLibreLanzador.Ruta]::GetFinalPathNameByHandleW($fs.SafeFileHandle, $b, 2048, 0)) { return '' }
    return ($b.ToString() -replace '^\\\\\?\\UNC\\', '\\' -replace '^\\\\\?\\', '')
}
# PowerShell toma [ ] y ` de una ruta como comodines: esas carpetas no se usan.
if ($raiz -match '[\[\]`]') { Salir 9 'la carpeta tiene corchetes o acento grave' }
# servidor.ps1 queda abierto mientras corre el motor: con un archivo abierto Windows no deja renombrar ni cambiar sus
# carpetas, así lo que se revisa abajo es lo mismo que se abre (nadie lo puede cambiar entre la revisión y la apertura).
try { $fijo = [IO.File]::Open($guion, 'Open', 'Read', 'ReadWrite, Delete') } catch { Salir 9 "no se pudo abrir $guion" }
$permitidos = @('S-1-5-32-544', 'S-1-5-18')
$escritura = [int][Security.AccessControl.FileSystemRights]'Write, Delete, ChangePermissions, TakeOwnership, DeleteSubdirectoriesAndFiles' -bor 0x10000000 -bor 0x40000000
function Segura($acl) {
    if ($permitidos -notcontains $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value) { return $false }
    foreach ($r in $acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier])) {
        if ("$($r.AccessControlType)" -eq 'Allow' -and $permitidos -notcontains $r.IdentityReference.Value -and ([int]$r.FileSystemRights -band $escritura) -ne 0) { return $false }
    }
    return $true
}
try {
    # Lo abierto tiene que ser exactamente ese servidor.ps1 (la ruta final que da Windows), sin enlaces en ningún punto.
    if ((Ruta-Final $fijo) -ne $guion) { Salir 9 "$guion pasa por un enlace" }
    if (-not (Segura $fijo.GetAccessControl())) { Salir 9 "$guion no es solo de administradores" }
    foreach ($d in @($raiz, [IO.Path]::Combine($raiz, 'scripts'))) { if (-not (Segura ([IO.Directory]::GetAccessControl($d)))) { Salir 9 "$d no es solo de administradores" } }
} catch { Salir 9 "no se pudo revisar la carpeta: $($_.Exception.Message)" }
# La ventana de esa carpeta tiene que estar abierta (durante una actualización puede llamarse TetherLibre.anterior.exe).
$exes = @([IO.Path]::Combine($raiz, 'TetherLibre.exe'), [IO.Path]::Combine($raiz, 'TetherLibre.anterior.exe'))
if (-not @(Get-Process -Name 'TetherLibre' -ErrorAction SilentlyContinue | Where-Object { $exes -contains $_.Path }).Count) { Salir 8 'la ventana de TetherLibre no está abierta' }
& $guion -Token $Token -Verificador $Verificador
exit $LASTEXITCODE
'@
    return $t.Replace('@@RAIZ@@', $Raiz.Replace("'", "''"))
}

function Preparar-TareaMotor($sal, [string]$nombre, [string]$lanzador, [string]$texto, [bool]$blindada, [string]$inicio) {
    # La ventana abre el motor con esta tarea (permisos de administrador ya dados), así Windows no pregunta cada vez. La
    # tarea corre el lanzador de la carpeta de datos, no el programa: sin carpeta blindada no se deja.
    try {
        $t = $null; try { $t = Get-ScheduledTask -TaskName $nombre -ErrorAction Stop } catch { }
        if (-not $blindada) { if ($t) { Unregister-ScheduledTask -TaskName $nombre -Confirm:$false -ErrorAction Stop; $sal.res = 'quitada' }; return }
        if (-not (Test-Path -LiteralPath $lanzador) -or [IO.File]::ReadAllText($lanzador) -ne $texto) { [IO.File]::WriteAllText($lanzador, $texto, (New-Object Text.UTF8Encoding $true)) }
        $yo = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        # El inicio con Windows ya no necesita permisos de administrador: la ventana abre el motor con esta tarea.
        try {
            $ti = Get-ScheduledTask -TaskName $inicio -ErrorAction Stop
            if ("$($ti.Principal.RunLevel)" -eq 'Highest') { Set-ScheduledTask -TaskName $inicio -Principal (New-ScheduledTaskPrincipal -UserId $yo -LogonType Interactive -RunLevel Limited) -ErrorAction Stop | Out-Null }
        } catch { }
        $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $arg = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$lanzador`""
        $u = [string]$(if ($t) { $t.Principal.UserId } else { '' })
        $mia = $u -and ($u -eq $yo -or $yo -like "*\$u" -or $u -eq [Security.Principal.WindowsIdentity]::GetCurrent().User.Value)
        if ($mia -and [string]$t.Actions[0].Execute -eq $ps -and [string]$t.Actions[0].Arguments -eq $arg) { return }
        $accion = New-ScheduledTaskAction -Execute $ps -Argument $arg -WorkingDirectory (Split-Path -Parent $lanzador)
        $quien = New-ScheduledTaskPrincipal -UserId $yo -LogonType Interactive -RunLevel Highest
        $ajustes = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -Priority 4
        Register-ScheduledTask -TaskName $nombre -Action $accion -Principal $quien -Settings $ajustes -Description 'Abre el motor de TetherLibre sin pedir permiso cada vez.' -Force -ErrorAction Stop | Out-Null
        $sal.res = 'lista'
    } catch { $sal.error = $_.Exception.Message }
}

function Cambiar-Inicio([bool]$activo) {
    try { Unregister-ScheduledTask -TaskName $NombreTarea -Confirm:$false -ErrorAction Stop } catch { }
    try { Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name $NombreTarea -ErrorAction Stop } catch { }
    if (-not $activo) { Evento 'info' 'TetherLibre ya no se abre al iniciar Windows'; return }
    if ($Seg.carpeta -eq 'blindada') {
        # Carpeta blindada: tarea programada sin permisos de administrador; la ventana abre el motor con la tarea
        # «TetherLibre Motor», así Windows no pide permiso cada vez.
        $yo = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        $accion = New-ScheduledTaskAction -Execute $ExeApp -Argument '--bandeja' -WorkingDirectory $Raiz
        $disparo = New-ScheduledTaskTrigger -AtLogOn -User $yo; $disparo.Delay = 'PT15S'
        $quien = New-ScheduledTaskPrincipal -UserId $yo -LogonType Interactive -RunLevel Limited
        $ajustes = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -Priority 4
        Register-ScheduledTask -TaskName $NombreTarea -Action $accion -Trigger $disparo -Principal $quien -Settings $ajustes -Description 'Abre TetherLibre junto al reloj al iniciar sesión.' -ErrorAction Stop | Out-Null
        Evento 'info' 'TetherLibre se abrirá al iniciar Windows (sin pedir permiso)'
    } else {
        # Carpeta sin blindar: no se le da permiso de administrador automático; Windows lo pedirá al iniciar.
        Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name $NombreTarea -Value ('"' + $ExeApp + '" --bandeja') -ErrorAction Stop
        Evento 'info' 'TetherLibre se abrirá al iniciar Windows (pedirá permiso de administrador)'
    }
}

# Actualizaciones: con la carpeta blindada nadie más que un administrador puede cambiar el programa. Los archivos
# nuevos se dejan en «actualizacion» (la única subcarpeta que el usuario puede escribir) y solo se instalan cuando
# el usuario pulsa «Aplicar» en el panel. Si «actualizacion» trae manifiesto.json, él dice cómo debe quedar el programa
# (cada archivo con su MD5, también archivos y subcarpetas nuevas de scripts\ y ui\); sin manifiesto se instalan, como
# antes, los archivos de siempre que cambiaron.
$DirActualizacion = Join-Path $Raiz 'actualizacion'
$Actualizables = @('TetherLibre.exe', 'scripts\servidor.ps1', 'ui\index.html', 'ui\app.js', 'ui\app.css', 'LEEME.txt')
$ArchManifiesto = 'manifiesto.json'
# Lo único que puede pedir un manifiesto: la ventana, el LEEME, y scripts o panel con una subcarpeta como máximo. Sin «..»,
# «:» ni rutas absolutas, así una actualización no puede escribir fuera del programa.
$RutaActualizable = '^(TetherLibre\.exe|LEEME\.txt|scripts(\\[a-z0-9_-]+)?\\[a-z0-9_-]+(\.[a-z0-9_-]+)*\.ps1|ui(\\[a-z0-9_-]+)?\\[a-z0-9_-]+(\.[a-z0-9_-]+)*\.(html|js|css|svg|png))\z'
function Ruta-Local([string]$rel) { return $rel.Replace('\', [string][IO.Path]::DirectorySeparatorChar) }
function Preparar-Actualizacion {
    [void][IO.Directory]::CreateDirectory($DirActualizacion)
    foreach ($sub in @('scripts', 'ui')) { [void][IO.Directory]::CreateDirectory((Join-Path $DirActualizacion $sub)) }
    if ($Seg.carpeta -ne 'blindada') { return }
    # El usuario puede escribir en «actualizacion» y volverla un enlace: el permiso iría a la carpeta de destino.
    if ((Get-Item -LiteralPath $DirActualizacion -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { Evento 'seguridad' "$DirActualizacion es un enlace: no se le dan permisos."; return }
    $yo = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $acl = [IO.Directory]::GetAccessControl($DirActualizacion)
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($yo, 'Modify', [Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit', 'None', 'Allow')))
    [IO.Directory]::SetAccessControl($DirActualizacion, $acl)
}
function Huella-Bytes([byte[]]$b) { $md5 = [Security.Cryptography.MD5]::Create(); try { return [BitConverter]::ToString($md5.ComputeHash($b)).Replace('-', '').ToLower() } finally { $md5.Dispose() } }
function Huella-Archivo([string]$ruta) { try { return Huella-Bytes ([IO.File]::ReadAllBytes($ruta)) } catch { return '' } }
function Dir-Pendientes {
    # Una versión bajada de GitHub se instala desde su carpeta, donde solo escriben los administradores (blindada); lo demás,
    # desde «actualizacion».
    if ($Seg.carpeta -eq 'blindada' -and (Test-Path -LiteralPath (Join-Path $DirVersion $ArchManifiesto))) { return $DirVersion }
    return $DirActualizacion
}
function Quitar-VersionBajada {
    # Sin su manifiesto, lo bajado ya no se ofrece.
    try { [IO.File]::Delete((Join-Path $DirVersion $ArchManifiesto)) } catch { }
}
function Revisar-Pendientes {
    # Lo que falta instalar y la huella que debe tener. Con manifiesto, todo archivo suyo cuyo MD5 instalado no es el pedido
    # debe estar en «actualizacion» con ese MD5; si falta uno o no coincide (p. ej. aún se está copiando), la actualización
    # queda incompleta y no se ofrece. El manifiesto va de último.
    $r = [ordered]@{ lista = (New-Object Collections.ArrayList); error = '' }
    $dirP = Dir-Pendientes; $rutaM = Join-Path $dirP $ArchManifiesto
    $meta = [ordered]@{}
    if (Test-Path -LiteralPath $rutaM) {
        # Se lee una sola vez: lo revisado y su huella salen de los mismos bytes. Uno enorme no se lee (se revisa cada 4 s).
        if ((New-Object IO.FileInfo $rutaM).Length -gt 262144) { $r.error = 'el manifiesto es demasiado grande.'; return $r }
        $b = [IO.File]::ReadAllBytes($rutaM)
        $m = $null; try { $m = A-Tabla ($Utf8.GetString($b).TrimStart([char]0xFEFF) | ConvertFrom-Json) } catch { }
        $a = $null; if ($m -is [hashtable]) { $a = $m['archivos'] }
        # get_Keys/get_Count: una clave llamada «Keys» o «Count» no puede saltarse la revisión.
        if (-not ($a -is [hashtable]) -or -not $a.get_Count()) { $r.error = 'el manifiesto está dañado.'; return $r }
        foreach ($k in @($a.get_Keys() | Sort-Object)) {
            if ($k -cnotmatch $RutaActualizable -or -not ($a[$k] -is [string]) -or $a[$k] -notmatch '^[0-9a-f]{32}\z') { $r.error = "el manifiesto pide algo no permitido ($($k.Substring(0, [math]::Min(80, $k.Length))))."; return $r }
            $meta[$k] = $a[$k].ToLower()
        }
        $meta[$ArchManifiesto] = Huella-Bytes $b
    } else { foreach ($k in $Actualizables) { $meta[$k] = '' } }
    foreach ($rel in @($meta.Keys)) {
        $n = Join-Path $dirP (Ruta-Local $rel)
        $instalado = Huella-Cache (Join-Path $Raiz (Ruta-Local $rel)) 'MD5'
        $hay = Test-Path -LiteralPath $n
        if ($meta[$rel]) {
            if ($instalado -eq $meta[$rel]) { continue }
            if (-not $hay) { $r.error = "falta $rel en la carpeta «$(Split-Path -Leaf $dirP)»."; break }
            if ((Huella-Cache $n 'MD5') -ne $meta[$rel]) { $r.error = "$rel no es el que pide el manifiesto (si aún se está copiando, espera a que termine)."; break }
        } elseif (-not $hay -or (Huella-Cache $n 'MD5') -eq $instalado) { continue }
        $i = Get-Item -LiteralPath $n
        [void]$r.lista.Add([ordered]@{ archivo = $rel; bytes = $i.Length; t = $i.LastWriteTime.ToString('yyyy-MM-ddTHH:mm:ss'); md5 = $meta[$rel] })
    }
    if ($r.error) { $r.lista.Clear() }
    return $r
}
# Confirmación en un cuadro del motor elevado: otro programa del usuario no puede pulsarlo (Windows lo impide), así que
# nada se instala sin que la persona lo acepte con el ratón o el teclado.
$Confirmar = {
    param($Conf, [string]$texto)
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $Conf.respuesta = [string][System.Windows.Forms.MessageBox]::Show($texto, 'TetherLibre · actualización', 'YesNo', 'Question', 'Button2', 'DefaultDesktopOnly')
    } catch { $Conf.respuesta = 'Error' }
}
function Pedir-Actualizacion {
    if ($E.confirmacion) { return 'Ya hay un cuadro de confirmación abierto: búscalo en la pantalla.' }
    $rv = Revisar-Pendientes
    if ($rv.error) { return "La actualización todavía no se puede instalar: $($rv.error)" }
    $p = @($rv.lista)
    if (-not $p.Count) { return 'No hay archivos nuevos para instalar.' }
    $exe = @($p | Where-Object { $_.archivo -eq 'TetherLibre.exe' }).Count -gt 0
    $motor = @($p | Where-Object { $_.archivo -eq 'scripts\servidor.ps1' }).Count -gt 0
    if ($motor -and -not $exe) {
        # Motor y ventana deben tener la misma versión: un motor de otra versión sin su ventana no arrancaría.
        $v = ''; try { if ([IO.File]::ReadAllText((Join-Path (Dir-Pendientes) (Ruta-Local 'scripts\servidor.ps1'))) -match "\`$VersionApp = '([0-9.]+)'") { $v = $Matches[1] } } catch { }
        if ($v -ne $VersionApp) { return "La actualización trae un motor de la versión $v sin su TetherLibre.exe: falta ese archivo." }
    }
    $lista = (@($p | ForEach-Object { "- $($_.archivo)  ($([math]::Max(1.0, [math]::Round($_.bytes / 1024))) KB, $(([string]$_.t).Replace('T', ' ')))" })) -join "`n"
    $conf = [hashtable]::Synchronized(@{ respuesta = $null; huellas = @{} })
    foreach ($x in $p) { $conf.huellas[$x.archivo] = Huella-Archivo (Join-Path (Dir-Pendientes) (Ruta-Local $x.archivo)) }
    # Se acepta exactamente lo que pide el manifiesto: lo leído ahora debe tener su huella.
    foreach ($x in $p) { if ($x.md5 -and $conf.huellas[$x.archivo] -ne $x.md5) { return "$($x.archivo) cambió mientras se revisaba: vuelve a pulsar Instalar." } }
    $conf.hilo = Iniciar-Hilo $Confirmar @($conf, "¿Instalar estos archivos nuevos en TetherLibre?`n`nOrigen: $(if ((Dir-Pendientes) -eq $DirVersion) { "versión publicada en github.com/$RepoGitHub" } else { 'la carpeta «actualizacion» (no se bajaron de GitHub)' })`n`n$lista`n`nAcepta solo si tú pediste esta actualización.")
    $E.confirmacion = $conf
    Evento 'info' 'Se pidió confirmar una actualización'
    return $null
}
function Revisar-Confirmacion {
    $c = $E.confirmacion
    if (-not $c -or -not $c.respuesta) { return }
    try { [void]$c.hilo.ps.EndInvoke($c.hilo.asinc); $c.hilo.ps.Dispose() } catch { }
    $E.confirmacion = $null
    if ($c.respuesta -ne 'Yes') { Evento 'info' 'Actualización cancelada'; return }
    try { $e = Aplicar-Actualizacion $c.huellas; if ($e) { Evento 'error' $e } } catch { Evento 'error' "No se pudo instalar la actualización: $($_.Exception.Message)" }
}
function Aplicar-Actualizacion($huellas) {
    $rv = Revisar-Pendientes
    if ($rv.error) { return "No se instaló nada: $($rv.error)" }
    $p = @($rv.lista)
    if (-not $p.Count) { return 'No hay archivos nuevos para instalar.' }
    if (@($p | Where-Object { -not $huellas.ContainsKey($_.archivo) }).Count) { return 'Aparecieron archivos que no se aceptaron: no se instaló nada.' }
    if ($p.Count -ne $huellas.Count -or @($p | Where-Object { $_.md5 -and $_.md5 -ne $huellas[$_.archivo] }).Count) { return 'Lo que hay para instalar ya no es lo que se aceptó: no se instaló nada.' }
    # Se instala exactamente lo que se aceptó: cada archivo se lee una vez, se compara con lo aceptado y se escribe eso
    # mismo; si uno cambió después del cuadro, no se instala nada.
    $bytes = @{}; $dirP = Dir-Pendientes
    foreach ($x in $p) {
        $b = $null; try { $b = [IO.File]::ReadAllBytes((Join-Path $dirP (Ruta-Local $x.archivo))) } catch { }
        if ($null -eq $b -or (Huella-Bytes $b) -ne $huellas[$x.archivo]) { return 'Los archivos cambiaron después de aceptar: no se instaló nada.' }
        $bytes[$x.archivo] = $b
    }
    # La ventana primero (es el paso que puede fallar), el manifiesto de último.
    $p = @($p | Where-Object { $_.archivo -eq 'TetherLibre.exe' }) + @($p | Where-Object { $_.archivo -ne 'TetherLibre.exe' })
    $exe = $false; $motor = $false
    $modulosAntes = (@(Modulos-Manifiesto | ForEach-Object { "$($_.archivo)=$($_.md5)" }) -join '|')
    foreach ($x in $p) {
        $destino = Join-Path $Raiz (Ruta-Local $x.archivo)
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destino))
        if ($x.archivo -eq 'TetherLibre.exe') {
            # Un .exe abierto no se puede sobrescribir, pero sí cambiar de nombre; la copia anterior se guarda en datos-programa.
            $viejo = Join-Path $Raiz 'TetherLibre.anterior.exe'
            if (Test-Path -LiteralPath $viejo) {
                $dirAnt = Join-Path $DirPrograma 'anteriores'; [void][IO.Directory]::CreateDirectory($dirAnt)
                Move-Item -LiteralPath $viejo -Destination (Join-Path $dirAnt ('TetherLibre ' + (Get-Date).ToString('yyyy-MM-dd HH-mm-ss') + '.exe')) -Force -ErrorAction Stop
            }
            if (Test-Path -LiteralPath $destino) { Rename-Item -LiteralPath $destino -NewName 'TetherLibre.anterior.exe' -ErrorAction Stop }
            $exe = $true
        }
        if ([IO.File]::Exists($destino)) { [IO.File]::SetAttributes($destino, [IO.FileAttributes]::Normal) }
        [IO.File]::WriteAllBytes($destino, $bytes[$x.archivo])
        if ($x.archivo -like 'scripts\*') { $motor = $true }
    }
    # Quitar o cambiar un módulo en el manifiesto también exige reiniciar el motor (los módulos se cargan al arrancar).
    if ((@(Modulos-Manifiesto | ForEach-Object { "$($_.archivo)=$($_.md5)" }) -join '|') -ne $modulosAntes) { $motor = $true }
    Evento 'info' "Actualización instalada: $(@($p | ForEach-Object { $_.archivo }) -join ', ')"
    if ($dirP -eq $DirVersion) { Quitar-VersionBajada }
    # Ventana nueva: el panel le pide a la ventana que se vuelva a abrir sola (el motor elevado nunca abre la ventana).
    # Motor nuevo: este motor abre el nuevo con la misma sesión y se cierra, sin volver a pedir permiso de administrador.
    if ($exe) { $E.reabrir = $true }
    if ($motor) { $E.relanzar = $true; $E.salir = $true }
    Guardar-Reinicio
    return $null
}

# ======================= Actualizaciones en caliente =======================
# Si cambian los archivos de la interfaz, se vuelven a cargar y el panel se recarga solo. Si cambia este motor, el panel
# ofrece reiniciarlo; los datos del celular se retoman solos después del reinicio.
function Marcas-UI { return Huella-Bytes ($Utf8.GetBytes(((Archivos-UI | ForEach-Object { "$($_.web)|$($_.f.Length)|$($_.f.LastWriteTimeUtc.Ticks)" }) -join "`n"))) }
function Marca-Motor { try { return [IO.File]::GetLastWriteTimeUtc($PSCommandPath).Ticks } catch { return 0 } }
function Revisar-Archivos {
    if ((Get-Date) -lt $E.revArchivos) { return }
    $E.revArchivos = (Get-Date).AddSeconds(4)
    $ui = Marcas-UI
    if ($ui -ne $E.marcaUI) {
        # Sin index.html (copia a medias) se sigue sirviendo el panel anterior y se vuelve a mirar en 4 s.
        try { $nueva = Leer-Estaticos; if ($nueva.ContainsKey('/')) { $script:Estaticos = $nueva; $E.marcaUI = $ui; Evento 'info' 'Se cargó una versión nueva de la interfaz' } } catch { }
    }
    try { $rv = Revisar-Pendientes; $E.pendientes = @($rv.lista); $E.actError = $rv.error } catch { $E.pendientes = @(); $E.actError = "no se pudo revisar ($($_.Exception.Message))." }
    if (-not $E.inicioT -or ((Get-Date) - $E.inicioT).TotalSeconds -gt 30) {
        # Si mientras tanto se cambió el inicio en Ajustes (otra hora en inicioT), gana lo de Ajustes.
        $E.inicioT = Get-Date
        Diferir $null ${function:Leer-Inicio} @((Defs @('Estado-Inicio')), $NombreTarea, $ExeApp, @{ carpeta = $Seg.carpeta }) { param($ctx, $sal, $t) if (-not $sal.error -and $t -eq $E.inicioT) { $E.inicio = $sal.res } } $E.inicioT
    }
    if (-not $E.motorNuevo -and (Marca-Motor) -ne $E.marcaMotor) { $E.motorNuevo = $true; Evento 'info' 'Hay una versión nueva del motor: se aplica al reiniciarlo' }
}
function Guardar-Reinicio { Escribir-Texto (Join-Path $DirDatos 'reinicio.json') (ConvertTo-Json -Compress -InputObject @{ quiere = [bool]$S.quiere; reabrir = [bool]$E.reabrir; t = (Get-Date).ToString('o') }) }
function Leer-Reinicio {
    $r = A-Tabla (Leer-Json (Join-Path $DirDatos 'reinicio.json'))
    if (-not $r -or -not $r.t) { return }
    $t = [DateTime]::MinValue
    $reciente = [DateTime]::TryParse([string]$r.t, [ref]$t) -and ((Get-Date) - $t).TotalMinutes -lt 3
    # Guardado antes de prender el PC (se apagó o reinició Windows, no fue una caída del motor): no se enciende nada solo.
    if ($reciente -and ((Get-Date) - $t).TotalSeconds -gt [Diagnostics.Stopwatch]::GetTimestamp() / [double][Diagnostics.Stopwatch]::Frequency) { $reciente = $false }
    if ($reciente -and $r.quiere) { $S.quiere = $true; Evento 'info' 'Motor reiniciado: se retoman los datos del celular' }
    if ($reciente -and $r.reabrir) { $E.reabrir = $true }
    Escribir-Texto (Join-Path $DirDatos 'reinicio.json') '{}'
}

function Relanzar-Motor {
    # Reinicio sin volver a pedir permiso: este motor ya es administrador y abre el nuevo con la misma sesión de la ventana.
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $arg = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`" -Token $Token -Verificador $Verificador"
    # Con la carpeta blindada, por el lanzador: revisa la carpeta y deja servidor.ps1 fijado antes de abrirlo.
    if (Lanzador-Valido) { $arg = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $DirPrograma 'lanzador.ps1')`" -Token $Token -Verificador $Verificador" }
    Start-Process -FilePath $ps -ArgumentList $arg -WindowStyle Hidden -WorkingDirectory $Raiz
}

function Estado {
    $ult = if ($E.serie.Count) { $E.serie[$E.serie.Count - 1] } else { @{ u = 0; d = 0 } }
    $n = [math]::Min(120, $E.serie.Count)
    $sub = if ($n) { $E.serie.GetRange($E.serie.Count - $n, $n) } else { @() }
    $est = [ordered]@{
        fase = $S.fase; mensaje = $S.mensaje; quiere = $S.quiere
        desde = if ($S.desde) { $S.desde.ToString('yyyy-MM-ddTHH:mm:ss') } else { $null }
        celular = $S.cel; velocidad = $ult
        serieU = @($sub | ForEach-Object { $_.u }); serieD = @($sub | ForEach-Object { $_.d }); medicion = $E.medicion
        sesion = @{ u = $T.sesU; d = $T.sesD }; hoy = (Total-Hoy); conexiones = @($E.snap).Count
        modo = $Proc.modo; red = (Red-Actual); celSesion = @{ u = $T.celU; d = $T.celD }; hoyCel = $Datos.dia.cel
        ajustes = $Ajustes; version = $Version; versionApp = $VersionApp; revision = $RevServidor; ui = $E.marcaUI; motorNuevo = [bool]$E.motorNuevo; actualizacion = @($E.pendientes); actualizacionError = $E.actError; inicio = $E.inicio; confirmando = [bool]$E.confirmacion; reabrir = [bool]$E.reabrir
        redes = @($Redes.lista); redesError = $Redes.error; adaptador = (Aviso-Tun)
        alertas = @($E.alertas); limite = $E.limite; bloqueoLimite = @($E.bloqueoLimite.Keys)
        arranque = $E.arranque; modoJuego = [bool]$E.modoJuego; appsHoy = @($Datos.dia.apps.Keys).Count
        listasMalware = [int]($Revision.malIp.Count + $Revision.malDom.Count + $Revision.malRed.Count)
        seguridad = [ordered]@{ carpeta = $Seg.carpeta; integridad = $Seg.integridad; rechazos = $Seg.rechazos
                                bloqueada = ((Get-Date) -lt $Seg.bloqueo); ultimo = $Seg.ultimo; canal = 'SOCKS5 con clave de sesión'; api = 'clave de 256 bits' }
    }
    $partes = Partes-Modulos 'estado'; foreach ($c in @($partes.Keys)) { if (-not $est.Contains($c)) { $est[$c] = $partes[$c] } }
    $est.modulos = @(Estado-Modulos)
    return $est
}

function Atender($ctx) {
    $req = $ctx.Request
    if (-not [Net.IPAddress]::IsLoopback($req.RemoteEndPoint.Address)) { Rechazar $ctx 403 "conexión desde $($req.RemoteEndPoint.Address)"; return }
    if ([string]$req.Headers['Host'] -ne "127.0.0.1:$PuertoUI") { Rechazar $ctx 421 "encabezado Host «$($req.Headers['Host'])»"; return }
    $ruta = $req.Url.AbsolutePath
    if ($req.HttpMethod -eq 'GET' -and $Estaticos.ContainsKey($ruta)) { Responder $ctx 200 $Estaticos[$ruta].tipo $Estaticos[$ruta].bytes; return }
    if (-not $ruta.StartsWith('/api/')) { Json $ctx @{ error = 'no existe' } 404; return }
    $origen = [string]$req.Headers['Origin']
    if ($origen -and $origen -ne $OrigenUI) { Rechazar $ctx 403 "origen «$origen»"; return }
    $sitio = [string]$req.Headers['Sec-Fetch-Site']
    if ($sitio -and @('same-origin', 'none') -notcontains $sitio) { Rechazar $ctx 403 "petición desde otro sitio ($sitio)"; return }
    $aut = [string]$req.Headers['Authorization']
    $claveOk = $aut.StartsWith('Bearer ') -and (Iguales $aut.Substring(7) $Token)
    if (-not $claveOk) {
        # Solo se castiga a quien falla: la ventana con la clave correcta nunca queda bloqueada.
        if ((Get-Date) -lt $Seg.bloqueo) { Json $ctx @{ error = 'bloqueada' } 429; return }
        Fallo-Clave $ctx; return
    }
    $E.ultimoContacto = [DateTime]::UtcNow
    $cuerpo = $null
    if ($req.HttpMethod -eq 'POST') {
        if (-not ([string]$req.ContentType).StartsWith('application/json')) { Rechazar $ctx 415 'tipo de contenido no permitido'; return }
        if ($req.ContentLength64 -lt 0 -or $req.ContentLength64 -gt 16384) { Rechazar $ctx 413 'cuerpo demasiado grande'; return }
        $sr = New-Object IO.StreamReader($req.InputStream, $Utf8)
        $texto = $sr.ReadToEnd()
        if ($texto.Length -gt 16384) { Rechazar $ctx 413 'cuerpo demasiado grande'; return }
        try { $cuerpo = if ($texto) { $texto | ConvertFrom-Json } else { $null } } catch { Json $ctx @{ error = 'JSON inválido' } 400; return }
    } elseif ($req.HttpMethod -ne 'GET') { Json $ctx @{ error = 'método no permitido' } 405; return }

    $q = $req.QueryString
    $pedido = "$($req.HttpMethod) $ruta"
    switch ($pedido) {
        'GET /api/ping' {
            $n = [string]$q['n']
            if ($n -notmatch '^[A-Za-z0-9_-]{16,64}$') { Json $ctx @{ error = 'reto inválido' } 400; return }
            Json $ctx @{ prueba = (Hmac $Verificador $n); version = $VersionApp }
        }
        'GET /api/estado'     { Json $ctx (Estado) }
        'GET /api/apps'       { $E.cargando = 0; $l = Lista-Apps (Rango-Valido ([string]$q['rango']) $true); Json $ctx (Con-Carga $l) }
        'GET /api/historial'  { Json $ctx (Lista-Historial) }
        'GET /api/conexiones' { Json $ctx @($E.snap) }
        'GET /api/servidores' {
            $E.cargando = 0; $app = [string]$q['app']; if ($app.Length -gt 120 -or $app.Contains('|')) { $app = '' }
            $l = Lista-Hosts (Rango-Valido ([string]$q['rango']) $false) $app
            Json $ctx ([ordered]@{ lista = $l.lista; cargando = [int]$E.cargando; aproximado = $l.aproximado; total = $l.total })
        }
        'GET /api/dns'        { Json $ctx (Lista-Dns) }
        'POST /api/dns' {
            if ($cuerpo.activo -isnot [bool]) { Json $ctx @{ error = 'valor inválido' } 400; return }
            try { Cambiar-LogDns $cuerpo.activo; Evento 'info' "Registro de consultas DNS $(if ($cuerpo.activo) { 'activo' } else { 'apagado' })"; Json $ctx @{ ok = $true } }
            catch { Json $ctx @{ error = "No se pudo cambiar el registro DNS de Windows: $($_.Exception.Message)" } 500 }
        }
        'GET /api/registro'   {
            $tipo = [string]$q['tipo']; if ($tipo -notin @('', 'seguridad', 'error', 'aviso', 'info')) { $tipo = '' }
            $bus = [string]$q['q']; if ($bus.Length -gt 80) { $bus = $bus.Substring(0, 80) }
            $desde = 0; [void][int]::TryParse([string]$q['desde'], [ref]$desde); $desde = [math]::Max(0, $desde)
            Json $ctx (Lista-Registro $tipo $bus $desde 500)
        }
        'POST /api/conectar'  { $S.quiere = $true; if ($S.fase -eq 'error') { $S.reintento = Get-Date }; Json $ctx @{ ok = $true } }
        'POST /api/desconectar' { $S.quiere = $false; Json $ctx @{ ok = $true } }
        'POST /api/reiniciar-conexion' {
            # Cierra sing-box (PC y celular) y, si TetherLibre ya lo usaba, adb; luego todo arranca de nuevo.
            # Las órdenes de adb para detener el celular van al hilo de adb, antes de cerrar su servicio.
            Evento 'info' 'Reinicio de la conexión pedido desde el panel'
            $antes = @()
            # El ping del celular se detiene antes (si no, relanzaría adb), y el Ahorro de datos puesto por TetherLibre se quita.
            $Red2.medirCel = $false
            if ($E.adbListo -and $S.prefijo.Count) {
                $antes = @(Ordenes-Celular | ForEach-Object { (@($S.prefijo) + @($_)) -join "`t" })
                if ($Prio.ahorroPuesto) { $antes = @((@($S.prefijo) + @('shell', 'cmd netpolicy set restrict-background false')) -join "`t") + $antes; $Prio.ahorroPuesto = $false; $Prio.ahorro = 'apagado' }
                $S.prefijo = @()
            }
            Detener-Todo
            $E.bloqueoTun = [datetime]::MinValue; $E.monitorEspera = [datetime]::MinValue; $E.tunFallos = 0; $E.wintunLimpio = $false; $S.sinCel = $null; $S.adbAuto = 0
            Fase 'detenido' 'Reiniciando la conexión'
            if (-not $E.adbListo) { Json $ctx @{ ok = $true }; return }
            try { Reiniciar-Adb 'pedido desde el panel' $ctx $antes }
            catch { $E.adbReiniciando = $false; Evento 'error' "No se pudo reiniciar adb: $($_.Exception.Message)"; Json $ctx @{ ok = $true } }
        }
        'POST /api/salir'     { Evento 'info' 'TetherLibre se cerró desde la ventana'; $S.quiere = $false; $E.salir = $true; Json $ctx @{ ok = $true } }
        'POST /api/reiniciar' { $E.relanzar = $true; $E.salir = $true; Guardar-Reinicio; Json $ctx @{ ok = $true } }
        'POST /api/reabrir'   { $E.reabrir = $false; Guardar-Reinicio; Json $ctx @{ ok = $true } }
        'POST /api/actualizar' { $e = Pedir-Actualizacion; if ($e) { Json $ctx @{ error = $e } 400 } else { Json $ctx @{ ok = $true } } }
        'POST /api/inicio' {
            if ($cuerpo.activo -isnot [bool]) { Json $ctx @{ error = 'valor inválido' } 400; return }
            try { Cambiar-Inicio $cuerpo.activo; $E.inicio = Estado-Inicio; $E.inicioT = Get-Date; Json $ctx @{ ok = $true } } catch { Json $ctx @{ error = "No se pudo cambiar el inicio con Windows: $($_.Exception.Message)" } 500 }
        }
        'POST /api/ajustes' {
            if ($null -ne $cuerpo.dns -and -not $ServidoresDns.ContainsKey([string]$cuerpo.dns)) { Json $ctx @{ error = 'DNS no permitido' } 400; return }
            # Lo que obliga a rehacer el túnel: al monitoreo no le cambian nada los ajustes del celular, ni al revés.
            $claves = @(if ($Proc.modo -eq 'monitor') { 'monitoreo', 'prioridad' } else { 'discreto', 'quicTcp', 'torrentCel', 'dns', 'prioridad', 'dosRedes' }) + @($Modulos.Values | ForEach-Object { $_.reaplicar })
            $antes = @{}; foreach ($k in $claves) { if ($k) { $antes[$k] = "$($Ajustes[$k])" } }
            if ($null -ne $cuerpo.discreto) { $Ajustes.discreto = [bool]$cuerpo.discreto }
            if ($null -ne $cuerpo.monitoreo) { $Ajustes.monitoreo = [bool]$cuerpo.monitoreo }
            if ($null -ne $cuerpo.quicTcp) { $Ajustes.quicTcp = [bool]$cuerpo.quicTcp }
            if ($null -ne $cuerpo.apagarAnclaje) {
                $Ajustes.apagarAnclaje = [bool]$cuerpo.apagarAnclaje
                # Al apagar el ajuste, Windows vuelve a poder usar el anclaje USB que TetherLibre había desactivado.
                if (-not $Ajustes.apagarAnclaje) { $E.usbEspera = [datetime]::MinValue }
            }
            if ($null -ne $cuerpo.buscarVersion) { $Ajustes.buscarVersion = [bool]$cuerpo.buscarVersion }
            if ($null -ne $cuerpo.torrentCel) { $Ajustes.torrentCel = [bool]$cuerpo.torrentCel }
            if ($null -ne $cuerpo.alertaNueva) { $Ajustes.alertaNueva = [bool]$cuerpo.alertaNueva }
            if ($null -ne $cuerpo.prioridad) { $Ajustes.prioridad = [bool]$cuerpo.prioridad; Evento 'info' "Prioridad del juego $(if ($Ajustes.prioridad) { 'activa' } else { 'apagada' })" }
            if ($null -ne $cuerpo.dosRedes) { $Ajustes.dosRedes = [bool]$cuerpo.dosRedes; Evento 'info' "Dos redes $(if ($Ajustes.dosRedes) { 'activas: el juego va por la red más estable y las demás apps por la otra' } else { 'apagadas: todo va por el celular' })" }
            if ($null -ne $cuerpo.modoRedes) {
                if (@('rapida', 'compartir', 'separar') -notcontains [string]$cuerpo.modoRedes) { Json $ctx @{ error = 'valor inválido' } 400; return }
                $Ajustes.modoRedes = [string]$cuerpo.modoRedes; $Red2.elegida = $false; $Red2.evalT = [datetime]::MinValue; $Red2.cambioT = [datetime]::MinValue
                Evento 'info' "Dos redes: $(switch ($Ajustes.modoRedes) { 'rapida' { 'automático: las descargas por la red más rápida y, en partida, por la otra; el juego por la más estable' } 'compartir' { 'el juego y las descargas van por la red más rápida y el limitador cuida el ping' } default { 'el juego va por la red más estable y lo demás por la otra' } })"
            }
            if ($null -ne $cuerpo.topeDescargas) {
                $v = 0.0; if (-not [double]::TryParse([string]$cuerpo.topeDescargas, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v) -or $v -lt 0) { Json $ctx @{ error = 'valor inválido' } 400; return }
                $Ajustes.topeDescargas = [math]::Min(2000.0, [math]::Round($v, 1))
                Evento 'info' "Descargas por el Wi-Fi durante la partida: $(if ($Ajustes.topeDescargas -gt 0) { "hasta $($Ajustes.topeDescargas) Mb/s" } else { 'sin tope' })"
            }
            if ($null -ne $cuerpo.juegoCelular) {
                $Ajustes.juegoCelular = [bool]$cuerpo.juegoCelular; $Red2.elegida = $false; $Red2.evalT = [datetime]::MinValue; $Red2.cambioT = [datetime]::MinValue
                Evento 'info' "Red del juego: $(if ($Ajustes.juegoCelular) { 'el celular, solo para el juego (lo demás va por el Wi-Fi o cable)' } else { 'la más estable' })"
            }
            if ($null -ne $cuerpo.prioAhorro) { $Ajustes.prioAhorro = [bool]$cuerpo.prioAhorro; if ($Ajustes.prioAhorro) { $Prio.ahorroFalla = $false } }
            if ($null -ne $cuerpo.prioManual) {
                $Ajustes.prioManual = Manual-Valido (A-Tabla $cuerpo.prioManual)
                Evento 'info' "Velocidad de las demás apps mientras juegas: $(if ($Ajustes.prioManual.d -gt 0 -or $Ajustes.prioManual.u -gt 0) { "$($Ajustes.prioManual.d) Mb/s de bajada y $($Ajustes.prioManual.u) Mb/s de subida (0 = libre)" } else { 'automática' })"
            }
            # Modo juego: la revisión completa de seguridad (firmas de cada programa) se aplaza hasta que termine.
            if ($null -ne $cuerpo.modoJuego) { $E.modoJuego = [bool]$cuerpo.modoJuego; Evento 'info' "Modo juego $(if ($E.modoJuego) { 'activo' } else { 'apagado' })" }
            if ($null -ne $cuerpo.torrent) {
                $Ajustes.torrent = Torrent-Valido (A-Tabla $cuerpo.torrent); Guardar-Ajustes
                Evento 'info' "Torrents: red local $(if ($Ajustes.torrent.lan) { 'bloqueada' } else { 'permitida' }), entrantes $(if ($Ajustes.torrent.entrantes) { 'bloqueadas' } else { 'permitidas' }), límite $(if ($Ajustes.torrent.limite) { "$($Ajustes.torrent.limite) MB por día" } else { 'ninguno' })"
            }
            if ($null -ne $cuerpo.limiteCel) { $Ajustes.limiteCel = Limite-Valido (A-Tabla $cuerpo.limiteCel); $E.limT = [datetime]::MinValue; $E.avisosLimite = @{} }
            if ($null -ne $cuerpo.dns) { $Ajustes.dns = [string]$cuerpo.dns }
            foreach ($mod in @($Modulos.Values)) {
                if (-not $mod.ajustes) { continue }
                $err = $null; try { $err = & $mod.ajustes $cuerpo } catch { $err = $_.Exception.Message }
                if ($err) { Json $ctx @{ error = [string]$err } 400; return }
            }
            # El túnel se reinicia solo si cambió de verdad algo de su configuración; lo demás solo se guarda.
            if (@($antes.Keys | Where-Object { "$($Ajustes[$_])" -ne $antes[$_] }).Count) {
                Evento 'info' "Ajustes: monitoreo $(if ($Ajustes.monitoreo) { 'activo' } else { 'apagado' }), modo discreto $(if ($Ajustes.discreto) { 'activo' } else { 'apagado' }), DNS $($Ajustes.dns)"
                Reaplicar
            } else { Guardar-Ajustes }
            Json $ctx @{ ok = $true }
        }
        'POST /api/accion' {
            $r = $null; try { $r = Accion $cuerpo } catch { Json $ctx @{ error = $_.Exception.Message } 400; return }
            if ($r.diferir) { $x = $r.diferir; Diferir $ctx $x.guion $x.argumentos $x.fin $x.datos $(if ($x.pool) { $x.pool } else { $Fijos }) } else { Json $ctx $r }
        }
        'GET /api/reglas' {
            Diferir $ctx $TrabajoFw @((Defs-Fw), $null) {
                param($ctx, $sal)
                if ($sal.error) { Json $ctx @{ error = $sal.error } 500; return }
                Json $ctx ([ordered]@{ firewall = [object[]]$sal.reglas; dominios = @($Ajustes.dominiosBloq); tunel = @($Ajustes.bloqueadas); porLimite = @($E.bloqueoLimite.Keys)
                    limitesApp = $Ajustes.limitesApp })
            } $null $HiloFw
        }
        'POST /api/bloquear' {
            $app = [string]$cuerpo.app
            if (-not (Nombre-Valido $app)) { Json $ctx @{ error = 'Nombre de programa no válido' } 400; return }
            $lista = @($Ajustes.bloqueadas | Where-Object { $_ -ne $app })
            if ([bool]$cuerpo.bloquear) { if ($lista.Count -ge 100) { Json $ctx @{ error = 'Límite de 100 programas' } 400; return }; $lista += $app }
            $Ajustes.bloqueadas = $lista
            Evento 'info' "$app $(if ([bool]$cuerpo.bloquear) { 'bloqueado' } else { 'desbloqueado' }) en el túnel"
            Aplicar-Listas
            Json $ctx @{ ok = $true }
        }
        'POST /api/cerrar' {
            $id = [string]$cuerpo.id
            if ($id -notmatch '^[0-9a-fA-F-]{36}$') { Json $ctx @{ error = 'id inválido' } 400; return }
            try { [void](Clash 'DELETE' "/connections/$id") } catch { }
            Json $ctx @{ ok = $true }
        }
        'POST /api/historial/borrar' {
            Add-Type -AssemblyName Microsoft.VisualBasic
            foreach ($f in @(Get-ChildItem -Path $DirConsumo -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
                [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($f.FullName, 'OnlyErrorDialogs', 'SendToRecycleBin')
            }
            $Datos.dia = $null; $Datos.sesion = @{}; $Resumen.Clear(); $Historial.listo.Clear(); $Historial.orden.Clear(); $Historial.cola.Clear()
            $Historial.combinado = @{}; $Historial.ilegibles.Clear(); $Historial.fechasT = [datetime]::MinValue; Asegurar-Dia
            if ($Historial.juntando) { $Historial.juntando.viejo = $true }
            Evento 'info' 'Historial de consumo enviado a la papelera'
            Json $ctx @{ ok = $true }
        }
        default {
            # Rutas de los módulos: solo las que el núcleo no atiende.
            $mod = @($Modulos.Values | Where-Object { $_.rutas -and $_.rutas.ContainsKey($pedido) })[0]
            if ($mod) { & $mod.rutas[$pedido] $ctx $q $cuerpo } else { Json $ctx @{ error = 'no existe' } 404 }
        }
    }
}

# ======================= Módulos =======================
# Un área del programa puede vivir en scripts\modulos\<nombre>.ps1. Solo se cargan los que lista el manifiesto INSTALADO
# (raíz del programa) con su MD5: un archivo viejo que quede en la carpeta no se carga. Al cargarse, el archivo define sus
# funciones y llama una vez a Registrar-Modulo con lo que aporta (todo opcional):
#   rutas       @{ 'GET /api/x' = { param($ctx, $q, $cuerpo) ... } }   después de la clave y de leer el cuerpo
#   tareas      @( @{ cada = <segundos>; hacer = { ... } } )            en el bucle principal
#   estado      { [ordered]@{ clave = valor } }                          se suma a /api/estado
#   diagnostico { [ordered]@{ clave = valor } }                          se suma a diagnostico\estado.json
#   fabrica     @{ clave = valor }                                       sus ajustes de fábrica
#   cargar      { param($guardados, $ajustes) ... }                      copia a $ajustes lo válido de ajustes.json
#   ajustes     { param($cuerpo) ... }                                   POST /api/ajustes: aplica sus claves; devuelve un error o nada
#   reaplicar   @('clave')                                               claves suyas que reinician el túnel
#   pings       { param($listos) ... }                                    mediciones de ping recién terminadas (Avanzar-Pings)
#   iniciar     { ... }   parar { ... }                                   al arrancar y al cerrar el motor
# El nivel superior del módulo corre en el ámbito del script: ahí solo van funciones y Registrar-Modulo (nada de variables
# sueltas como $t, $e o $s, que pisarían a $T, $E, $S). Un módulo que redefine una función del motor no se carga.
function Registrar-Modulo($m) {
    if (-not $ModuloCargando) { throw 'Registrar-Modulo solo se usa al cargar un módulo' }
    $m.nombre = $ModuloCargando; $m.error = ''
    # Las tareas que anotan su propia lentitud (Cronometrar) no se cuentan otra vez; las demás, con el nombre del módulo.
    foreach ($tar in @($m.tareas)) { if ($tar) { $tar.prox = [DateTime]::MinValue; $tar.propio = "$($tar.hacer)" -match 'Cronometrar' } }
    $Modulos[$ModuloCargando] = $m
}
function Modulos-Manifiesto {
    # Módulos que autoriza el manifiesto instalado, con su MD5.
    $a = $null; $m = A-Tabla (Leer-Json (Join-Path $Raiz $ArchManifiesto)); if ($m -is [hashtable]) { $a = $m['archivos'] }
    if (-not ($a -is [hashtable])) { return @() }
    return @(@($a.get_Keys()) | Sort-Object | Where-Object { $_ -cmatch '^scripts\\modulos\\[a-z0-9_-]+\.ps1\z' -and $_ -cnotmatch '\\(keys|values|count)\.ps1\z' -and $a[$_] -is [string] -and $a[$_] -match '^[0-9a-f]{32}\z' } |
        ForEach-Object { [ordered]@{ nombre = ($_ -replace '^scripts\\modulos\\|\.ps1$', ''); archivo = $_; md5 = $a[$_].ToLower() } })
}
function Leer-Modulo($x) {
    # Lo que se ejecuta es exactamente lo que se comprobó contra el manifiesto.
    $b = [IO.File]::ReadAllBytes((Join-Path $Raiz (Ruta-Local $x.archivo)))
    if ((Huella-Bytes $b) -ne $x.md5) { throw 'no coincide con el manifiesto' }
    $texto = $Utf8.GetString($b).TrimStart([char]0xFEFF)
    $choca = @([Management.Automation.Language.Parser]::ParseInput($texto, [ref]$null, [ref]$null).FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) |
        Where-Object { Test-Path -LiteralPath "function:\$($_.Name)" } | ForEach-Object { $_.Name })
    if ($choca.Count) { throw "redefine funciones del motor ($($choca -join ', '))" }
    return $texto
}
function Llamar-Modulos([string]$parte, [object[]]$argumentos = @()) {
    # Corre esa parte de cada módulo y devuelve lo que entreguen; un fallo queda en el módulo y no detiene a los demás.
    foreach ($mod in @($Modulos.Values)) {
        if (-not $mod[$parte]) { continue }
        try { & $mod[$parte] @argumentos } catch { $mod.error = "${parte}: $($_.Exception.Message)" }
    }
}
function Partes-Modulos([string]$parte) {
    $r = [ordered]@{}
    foreach ($p in @(Llamar-Modulos $parte)) { if ($p -is [Collections.IDictionary]) { foreach ($c in @($p.Keys)) { $r[$c] = $p[$c] } } }
    return $r
}
function Correr-Tareas {
    $ahora = [DateTime]::UtcNow
    foreach ($mod in @($Modulos.Values)) {
        foreach ($tar in @($mod.tareas)) {
            if (-not $tar) { continue }
            # Si el reloj se atrasó, la tarea no espera a que vuelva a alcanzar la hora anotada.
            if ($tar.prox -gt $ahora.AddSeconds([math]::Max(1, [double]$tar.cada))) { $tar.prox = $ahora }
            if ($ahora -lt $tar.prox) { continue }
            $tar.prox = $ahora.AddSeconds([math]::Max(1, [double]$tar.cada))
            $cronT = [Diagnostics.Stopwatch]::StartNew()
            try { $null = & $tar.hacer; $tar.fallo = $false } catch { $mod.error = "tarea: $($_.Exception.Message)"; $tar.fallo = $true }
            if (-not $tar.propio) { Cronometrar "Tarea de $($mod.nombre)" $cronT }
            # Lo que tardó la tarea ya quedó anotado: no se cuenta otra vez como «Correr-Tareas».
            if ($reloj) { $reloj.Restart() }
        }
        # El error de una tarea se borra cuando ninguna de sus tareas sigue fallando.
        if ([string]$mod.error -like 'tarea:*' -and -not @(@($mod.tareas) | Where-Object { $_ -and $_.fallo }).Count) { $mod.error = '' }
    }
}
function Estado-Modulos {
    return @(@($Modulos.Values | ForEach-Object { [ordered]@{ nombre = $_.nombre; error = [string]$_.error } }) +
        @($ModulosFallidos.Keys | ForEach-Object { [ordered]@{ nombre = $_; error = "no se cargó: $($ModulosFallidos[$_])" } }))
}

# ======================= Arranque =======================
foreach ($d in @($DirPrograma, $DirDatos, $DirConsumo, $DirLog, $DirDiag)) { try { [void][IO.Directory]::CreateDirectory($d) } catch { } }
# Cada arranque deja sus pasos en diagnostico\arranque.txt (el anterior queda en arranque-anterior.txt): si algo falla,
# se sabe dónde y por qué.
$ArchArranque = Join-Path $DirDiag 'arranque.txt'
try { if (Test-Path $ArchArranque) { Move-Item -LiteralPath $ArchArranque -Destination (Join-Path $DirDiag 'arranque-anterior.txt') -Force } } catch { }
function Anotar-Arranque([string]$t) { try { [IO.File]::AppendAllText($ArchArranque, ((Get-Date).ToString('yyyy-MM-dd HH:mm:ss.fff') + '  ' + $t + "`r`n"), $Utf8) } catch { } }
trap { Anotar-Arranque ("Error que cerró el motor: " + $_.Exception.Message + ' | ' + $_.ScriptStackTrace); break }
Anotar-Arranque "Motor $RevServidor ($VersionApp), PID $PID, PowerShell $($PSVersionTable.PSVersion)"
# Hasta la 10s los datos estaban en C:\ProgramData\TetherLibre: se mueven (no se copian) a datos-programa, sin pisar lo
# que ya esté aquí. robocopy quita la carpeta vieja cuando queda vacía.
# Cualquier usuario puede crear carpetas en ProgramData: solo se mueve la que creó el motor (dueño Administradores o
# SYSTEM, sin ser un enlace), y robocopy no sigue enlaces de adentro (/XJ). Si no, otro programa podría hacer que el motor
# moviera o borrara archivos protegidos, o metiera los suyos en datos-programa.
if (Test-Path -LiteralPath $DirAntiguo) {
    $duenoAntiguo = try { (Get-Acl -LiteralPath $DirAntiguo).GetOwner([Security.Principal.SecurityIdentifier]).Value } catch { '' }
    if (((Get-Item -LiteralPath $DirAntiguo -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) -or @('S-1-5-32-544', 'S-1-5-18') -notcontains $duenoAntiguo) {
        Anotar-Arranque "No se movió ${DirAntiguo}: es un enlace o no la creó TetherLibre (dueño $duenoAntiguo)."
    } else {
        & robocopy.exe $DirAntiguo $DirPrograma /E /MOVE /XO /XJ /COPY:DAT /R:2 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
        Anotar-Arranque "Datos de $DirAntiguo movidos a $DirPrograma (robocopy $LASTEXITCODE$(if (Test-Path -LiteralPath $DirAntiguo) { '; la carpeta vieja no quedó vacía' }))"
    }
}
try { Cargar-Registro } catch { Anotar-Arranque "Registro anterior no se pudo leer: $($_.Exception.Message)" }
# Se escucha apenas arranca: las consultas de la ventana esperan en cola mientras el motor termina de prepararse. Si el motor
# anterior se está cerrando (reinicio), el puerto se libera en unos segundos.
$oyente = $null; $abierto = $false; $errPuerto = ''
for ($i = 0; $i -lt 40 -and -not $abierto; $i++) {
    $oyente = New-Object Net.HttpListener; $oyente.Prefixes.Add("$OrigenUI/"); $oyente.IgnoreWriteExceptions = $true
    try { $oyente.Start(); $abierto = $true } catch { $errPuerto = $_.Exception.Message; try { $oyente.Close() } catch { }; Start-Sleep -Milliseconds 500 }
}
if (-not $abierto) { $E.ultimoError = "No se pudo abrir el puerto ${PuertoUI}: $errPuerto"; Anotar-Arranque $E.ultimoError; try { Escribir-Diagnostico } catch { }; exit 4 }
Anotar-Arranque "Puerto $PuertoUI abierto"
try { Proteger-Carpetas } catch { $Seg.carpeta = 'sin blindar'; Evento 'seguridad' "No se pudo blindar la carpeta: $($_.Exception.Message)" }
Anotar-Arranque "Carpetas: $($Seg.carpeta)"
# Los módulos se cargan aquí, en el ámbito del script, para que sus funciones queden a la vista de todo el motor.
try { $ModulosPedidos = @(Modulos-Manifiesto) } catch { $ModulosPedidos = @(); Anotar-Arranque "El manifiesto instalado no se pudo leer: $($_.Exception.Message)" }
foreach ($ModuloX in $ModulosPedidos) {
    $ModuloCargando = $ModuloX.nombre
    try { . ([scriptblock]::Create((Leer-Modulo $ModuloX))); if (-not $Modulos.Contains($ModuloX.nombre)) { throw 'no se registró' } }
    catch { $Modulos.Remove($ModuloX.nombre); $ModulosFallidos[$ModuloX.nombre] = $_.Exception.Message }
}
$ModuloCargando = ''
# Un módulo con un break o continue suelto corta la carga: lo que no quedó ni cargado ni fallido se marca.
foreach ($ModuloX in $ModulosPedidos) { if (-not $Modulos.Contains($ModuloX.nombre) -and -not $ModulosFallidos.Contains($ModuloX.nombre)) { $ModulosFallidos[$ModuloX.nombre] = 'no terminó de cargar' } }
foreach ($ModuloX in @($ModulosFallidos.Keys)) { Alerta 'error' "No se cargó el módulo $($ModuloX): $($ModulosFallidos[$ModuloX]). Esa parte de TetherLibre queda sin funcionar hasta reinstalar la actualización." 'registro' }
Anotar-Arranque "Módulos: $(if ($Modulos.Count) { @($Modulos.Keys) -join ', ' } else { 'ninguno' })$(if ($ModulosFallidos.Count) { " (no se cargaron: $(@($ModulosFallidos.Keys) -join ', '))" })"
try { $Ajustes = Cargar-Ajustes } catch { Anotar-Arranque "Ajustes dañados, se usan los de fábrica: $($_.Exception.Message)"; $Ajustes = Ajustes-Fabrica }
$Ses.api = Aleatorio 32
$Ses.usuario = Aleatorio 12; $Ses.clave = Aleatorio 24
$E.marcaUI = Marcas-UI; $E.marcaMotor = Marca-Motor; $E.revArchivos = Get-Date
# La ventana consulta al motor cada 4 s aunque esté minimizada junto al reloj. Si deja de hacerlo (se cerró o se
# finalizó la tarea), el motor se apaga solo y apaga sing-box, el celular y la captura.
$E.ultimoContacto = [DateTime]::UtcNow.AddSeconds(60)
try { Leer-Reinicio } catch { }
try { Preparar-Actualizacion } catch { Evento 'error' "No se pudo preparar la carpeta de actualizaciones: $($_.Exception.Message)" }
try {
    # Una tarea con permisos de administrador que apunta a un archivo que ya no existe, o a este programa en una carpeta
    # que otros pueden modificar, se quita: alguien podría poner ahí otro programa.
    $ei = Estado-Inicio
    if ($ei.activo -and (($ei.ruta -and -not (Test-Path -LiteralPath $ei.ruta)) -or ($ei.esta -and $ei.modo -eq 'tarea' -and $Seg.carpeta -ne 'blindada'))) {
        Cambiar-Inicio $false; Evento 'seguridad' 'Se quitó el inicio con Windows: apuntaba a un programa que ya no está o a una carpeta sin blindar. Vuelve a activarlo en Ajustes.'
        $ei = Estado-Inicio
    }
    $E.inicio = $ei; $E.inicioT = Get-Date
} catch { }
try { $ca = Join-Path $DirDatos 'captura-activa.txt'; if ((Test-Path $ca) -and ([IO.File]::ReadAllText($ca).Trim() -eq '1')) { [void](Ejecutar $Pktmon @('stop') 30000); Escribir-Texto (Join-Path $DirDatos 'captura-activa.txt') '0'; Evento 'info' 'Se detuvo una captura que había quedado encendida' } } catch { }
try {
    $OyenteNcsi = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $OyenteNcsi.Start()
    $PuertoNcsi = $OyenteNcsi.LocalEndpoint.Port; $Hilos.ncsi = Iniciar-Hilo $RespuestaNcsi @($OyenteNcsi, $Hilos)
} catch { $PuertoNcsi = 0; Anotar-Arranque "Respuesta local a la prueba de internet de Windows no disponible: $($_.Exception.Message)" }
Anotar-Arranque "Ajustes, reinicio, actualizaciones e inicio con Windows revisados"
$E.rutaExacta = ((Ruta-Final $PSCommandPath) -eq $PSCommandPath)
Diferir $null ${function:Preparar-TareaMotor} @($NombreTareaMotor, (Join-Path $DirPrograma 'lanzador.ps1'), (Texto-Lanzador), ($Seg.carpeta -eq 'blindada' -and $Raiz -notmatch '[\[\]`]' -and $E.rutaExacta), $NombreTarea) {
    param($ctx, $sal)
    if ($sal.error) { Evento 'aviso' "No se pudo preparar el arranque sin permiso de Windows: $($sal.error)" }
    elseif ($sal.res -eq 'lista') { Evento 'info' 'Desde ahora TetherLibre abre su motor sin pedir permiso de Windows' }
}
try { Cargar-Resumen } catch { Anotar-Arranque "Resumen del historial no se pudo leer: $($_.Exception.Message)" }
try { Asegurar-Dia } catch {
    # Si el consumo de hoy no se puede leer, se aparta (no se borra) y el día sigue desde cero.
    $hoyF = (Get-Date).ToString('yyyy-MM-dd'); $mal = Archivo-Dia $hoyF
    Anotar-Arranque "El consumo de hoy no se pudo leer: $($_.Exception.Message) | $($_.ScriptStackTrace)"
    try { if (Test-Path $mal) { Move-Item -LiteralPath $mal -Destination (Join-Path $DirConsumo "$hoyF.no-legible-$((Get-Date).ToString('HHmmss')).txt") -Force } } catch { }
    $Datos.dia = $null; Asegurar-Dia
}
Anotar-Arranque "Consumo de hoy listo ($(@($Datos.dia.apps.Keys).Count) apps)"
try { Cargar-AppsConocidas } catch { Anotar-Arranque "Programas conocidos no se pudieron leer: $($_.Exception.Message)" }
try { Cargar-Actividad } catch { Anotar-Arranque "El registro de actividad no se pudo leer: $($_.Exception.Message)" }
$null = Llamar-Modulos 'iniciar'
try { Detener-PC } catch { Anotar-Arranque "No se pudo detener un sing-box anterior: $($_.Exception.Message)" }

$E.arranque = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss')
Evento 'info' "Servidor listo en $OrigenUI (solo este equipo)"
Anotar-Arranque "Motor listo"

$tarea = $oyente.GetContextAsync()
function Atender-Cola {
    # Entre un paso lento y otro se responden las consultas que ya llegaron, para que la ventana no crea que el motor se colgó.
    Revisar-Diferidas
    $n = 0
    while ($script:tarea.IsCompleted -and $n -lt 20) {
        $n++; $ctx = $script:tarea.Result
        $script:tarea = $oyente.GetContextAsync()
        $cron = [Diagnostics.Stopwatch]::StartNew()
        try { Atender $ctx } catch {
            if (-not ($_.Exception.InnerException -is [Net.HttpListenerException])) { $E.ultimoError = "$($ctx.Request.Url.AbsolutePath): $($_.Exception.Message) | $($_.ScriptStackTrace)" }
            try { Json $ctx @{ error = "interno: $($_.Exception.Message)" } 500 } catch { }
        }
        try {
            $qc = $ctx.Request.QueryString; $nomCron = "$($ctx.Request.HttpMethod) $($ctx.Request.Url.AbsolutePath) $($qc['vista']) $($qc['rango'])".Trim() -replace '\d{4}-\d{2}-\d{2}', 'un día'
            Cronometrar $nomCron.Substring(0, [math]::Min(80, $nomCron.Length)) $cron
        } catch { }
    }
}
$proximo = [DateTime]::UtcNow
$ultimoGiro = [DateTime]::UtcNow
try {
    while (-not $E.salir) {
        # Si pasaron más de 5 s entre vueltas (equipo suspendido, cambio de hora o un paso lento), no se cuenta como
        # ausencia de la ventana.
        $ahoraU = [DateTime]::UtcNow
        if ([math]::Abs(($ahoraU - $ultimoGiro).TotalSeconds) -gt 5) { $E.ultimoContacto = $ahoraU; $proximo = $ahoraU }
        $ultimoGiro = $ahoraU
        # Aunque no llegue nada, cada vuelta revisa si un hilo ya tiene lista una respuesta.
        [void]$tarea.Wait(200); Atender-Cola
        if ([DateTime]::UtcNow -ge $proximo) {
            $inicioGiro = [DateTime]::UtcNow; $reloj = [Diagnostics.Stopwatch]::StartNew()
            try { Paso } catch { $E.ultimoError = "$($_.Exception.Message) | $($_.ScriptStackTrace)"; Error-Fase $_.Exception.Message }
            Cronometrar 'Paso' $reloj
            Atender-Cola; $reloj.Restart()
            try { if ($Proc.pc -and -not $Proc.pc.HasExited) { if ($S.fase -ne 'iniciando') { Medir } } else { Medir-SinTunel } } catch { }
            # Mientras sing-box reintenta abrir el adaptador (sin API), la medición sin túnel sigue para no dejar huecos.
            try { if ($E.medicion -eq 'contadores' -and -not $E.apiLista -and $Proc.pc -and -not $Proc.pc.HasExited) { Medir-SinTunel } } catch { }
            Cronometrar 'Medir' $reloj
            try { Revisar-Limites } catch { }
            Cronometrar 'Revisar-Limites' $reloj
            Atender-Cola; $reloj.Restart()
            try { Avanzar-Pings } catch { }
            Cronometrar 'Avanzar-Pings' $reloj
            try { Asegurar-Hilos } catch { }
            Atender-Cola; $reloj.Restart()
            try { Revisar-Archivos } catch { }
            Cronometrar 'Revisar-Archivos' $reloj
            try { Correr-Tareas } catch { }
            Cronometrar 'Correr-Tareas' $reloj
            Atender-Cola
            if (([DateTime]::UtcNow - $inicioGiro).TotalSeconds -gt 2) { $E.ultimoContacto = [DateTime]::UtcNow }
            if (([DateTime]::UtcNow - $E.ultimoContacto).TotalSeconds -gt 20) { Evento 'info' 'La ventana de TetherLibre ya no está abierta: se apaga el motor'; $S.quiere = $false; $E.salir = $true }
            $proximo = [DateTime]::UtcNow.AddSeconds(1)
            if ((Get-Date) -ge $E.diag) { $reloj.Restart(); Escribir-Diagnostico; Cronometrar 'Escribir-Diagnostico' $reloj; $E.diag = (Get-Date).AddSeconds(15)
                # Si el motor se cae, el que abra la ventana retoma los datos del celular (Leer-Reinicio, menos de 3 min).
                if ($S.quiere -or $E.quiereGuardado) { try { Guardar-Reinicio; $E.quiereGuardado = $S.quiere } catch { } } }
        }
    }
} finally {
    try { $oyente.Stop(); $oyente.Close() } catch { }
    foreach ($id in @($Pings.Keys)) { Parar-Ping $id }
    $Hilos.parar = $true
    try { if ($OyenteNcsi) { $OyenteNcsi.Stop() } } catch { }
    try { $null = Llamar-Modulos 'parar' } catch { }
    # Cierre pedido (no una caída): el próximo arranque no enciende solo los datos del celular.
    if ($E.salir -and -not $E.relanzar) { try { Escribir-Texto (Join-Path $DirDatos 'reinicio.json') '{}' } catch { } }
    if ($E.relanzar) { Fase 'reiniciando' 'TetherLibre se está reiniciando' } else { Fase 'cerrado' 'TetherLibre se cerró' }
    Escribir-Diagnostico
    Detener-Todo
    try { $oyente.Stop(); $oyente.Close() } catch { }
    # El servicio de adb que abrió TetherLibre se cierra también al reiniciar el motor (p. ej. al instalar una
    # actualización): el motor nuevo abre uno limpio en vez de heredar uno que pudo quedar sin ver el celular.
    if ($E.adbListo -and -not $E.adbPrevio) { try { [void](Ejecutar $AdbExe @('kill-server') 8000) } catch { } }
    if ($E.relanzar) {
        try { Relanzar-Motor } catch { $E.ultimoError = "No se pudo reiniciar el motor: $($_.Exception.Message)"; Escribir-Diagnostico }
    }
}
