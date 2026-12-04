# Prioridad del juego: detección, límites según el ping, Ahorro de datos del celular, liberación y configuración de sing-box.
$env:ProgramData = "/home/claude/prueba/pdp"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/off/raiz'"))
$Modulos['prioridad'] = @{ nombre = 'prioridad' }   # desde 10n, el regulador y las salidas del Wi-Fi piden el módulo prioridad
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$i = $src.IndexOf("`$CodigoPuente = @'"); $f = $src.IndexOf("'@", $i); $CodigoPuente = $src.Substring($i + 18, $f - $i - 18)
New-Item -ItemType Directory -Force $DirDatos | Out-Null
$i = $src.IndexOf('$ProcesosJuego = @{'); $f = $src.IndexOf("`n}", $i); Invoke-Expression $src.Substring($i, $f - $i + 2)
$Pings = [hashtable]::Synchronized(@{})
$script:ev = New-Object Collections.ArrayList
function Evento($t, $m) { [void]$script:ev.Add("$t | $m") }
function Guardar-Ajustes { }
$Ajustes = Ajustes-Fabrica
$S.fase = 'conectado'; $S.prefijo = @('-s', 'X1'); $S.serial = 'X1'; $Proc.modo = 'celular'; $PuertoCanal = 9
# Simulaciones: ventana al frente, ping del celular, adb y la prueba de internet.
$script:frente = 'MiJuego.exe'; function Proceso-AlFrente { $script:frente }
$script:adb = New-Object Collections.ArrayList; $script:ahorroCel = 'disabled'
function Adb($a, $ms) { [void]$script:adb.Add($a[1]); if ($a[1] -match 'set restrict-background (\w+)') { $script:ahorroCel = $(if ($Matches[1] -eq 'true') { 'enabled' } else { 'disabled' }) }
    return @{ codigo = 0; texto = "Restrict background status: $script:ahorroCel" } }
function Iniciar-Hilo($sb, $a) { & $sb @a; return @{ asinc = @{ IsCompleted = $true }; ps = $null } }
function Liberar-Hilo($h) { }
$script:muestras = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList))
function Iniciar-Ping($id, $c, $w, $v) { $script:pingA = $c; $Pings[$id] = @{ id = $id; listo = $false; medido = $c[0]; muestras = $script:muestras; ps = 1 } }
function Parar-Ping($id) { if ($Pings[$id]) { $Pings.Remove($id) } }
function Muestra([double]$v) { [void]$script:muestras.Add(@{ t = [DateTime]::Now; v = $v }) }
function Prueba-Internet { param($Prio) $Prio.pruebaOk = $true }
Iniciar-Puente
"regulador: $([bool]$Prio.puente) puerto $($Prio.puente.Puerto) error '$($Prio.error)'"
# 1) Sin juego al frente: nada se activa.
$E.snap = @(@{ app = 'chrome.exe'; red = 'udp'; ip = '142.250.1.1'; puerto = '443' }, @{ app = 'MiJuego.exe'; red = 'tcp'; ip = '45.7.8.9'; puerto = '7000' })
Revisar-Prioridad; "solo TCP del juego y QUIC del navegador → activa: $([bool]$Prio.activoDesde)"
# 2) El juego al frente con UDP: se activa, con límites del 65 % de la capacidad medida.
$Ajustes.capacidad = @{ d = 4000000; u = 1000000 }
$E.snap += @{ app = 'MiJuego.exe'; red = 'udp'; ip = '45.7.8.9'; puerto = '7777' }
Revisar-Prioridad
"juego detectado: $($Prio.nombre) ($($Prio.ip)$($Prio.ipJuego)) | límites $($Prio.puente.Bajada.Tasa)/$($Prio.puente.Subida.Tasa) | ping a: $($script:pingA -join ',') | ahorro: $($Prio.ahorro) celular=$script:ahorroCel"
# 3) Ping estable y luego alto mientras las demás apps descargan: frena la bajada.
1..6 | % { Muestra 40 }; $Prio.usoD = 0; $Prio.cambioT = (Get-Date).AddSeconds(-10)
Revisar-Prioridad; "base $($Prio.base) ms"
$Prio.cuentaT = (Get-Date).AddSeconds(-1); $Prio.cuentaD = $Prio.puente.Bajados - 2400000
function Top-Apps { @([ordered]@{ app = 'steam.exe'; d = 2400000; u = 0 }) }
1..3 | % { Muestra 120 }
$antes = $Prio.limD; $Prio.cambioT = (Get-Date).AddSeconds(-10)
# Ajustar-Limite recalcula el uso con los contadores reales; se simula con el uso medido.
function Ajustar-UsoFijo { $Prio.cuentaT = (Get-Date).AddSeconds(-1); $Prio.cuentaD = $Prio.puente.Bajados - 2400000 }
Ajustar-UsoFijo; Revisar-Prioridad
"ping 120 ms con uso alto → bajada de $antes a $($Prio.puente.Bajada.Tasa), subida sin tocar $($Prio.puente.Subida.Tasa) | recortes $($Prio.recortes)"
"evento: $($script:ev | ? { $_ -match 'Ping de' } | select -Last 1)"
# 4) Ping de nuevo estable y el límite frenando: sube un 10 %.
1..3 | % { Muestra 41 }; $Prio.cambioT = (Get-Date).AddSeconds(-10); $antes = $Prio.limD
$Prio.cuentaT = (Get-Date).AddSeconds(-1); $Prio.cuentaD = $Prio.puente.Bajados - [long](0.95 * $Prio.limD)
Revisar-Prioridad; "ping estable con el límite frenando → $antes a $([math]::Round($Prio.limD))"
# 5) Velocidad fija: no se ajusta con el ping.
$Ajustes.prioManual = Manual-Valido @{ d = '8'; u = 'x' }; Desactivar-Prioridad; Revisar-Prioridad
"manual 8 Mb/s → bajada $($Prio.puente.Bajada.Tasa) B/s, subida $($Prio.puente.Subida.Tasa) (0 = libre) | manual inválido → $((Manual-Valido @{ d = -3; u = 5000 }).Values -join ',')"
$Ajustes.prioManual = @{ d = 0; u = 0 }
# 6) El juego se cierra: a los 20 s se suelta todo y se apaga el Ahorro de datos que se encendió.
$E.snap = @(); $script:frente = 'explorer.exe'; Revisar-Prioridad; "a los 0 s sigue: $([bool]$Prio.activoDesde)"
$Prio.visto = (Get-Date).AddSeconds(-21); Revisar-Prioridad
"a los 21 s → activa: $([bool]$Prio.activoDesde) | límites $($Prio.puente.Bajada.Tasa)/$($Prio.puente.Subida.Tasa) | celular ahorro=$script:ahorroCel | adb: $($script:adb -join ' ; ')"
# 7) Navegador al frente con UDP (Meet) no es juego; uno marcado sí aunque no esté al frente.
$script:frente = 'chrome.exe'; $E.snap = @(@{ app = 'chrome.exe'; red = 'udp'; ip = '74.125.1.1'; puerto = '19302' }); "chrome al frente con UDP → $((Detectar-Juego).app)"
$Ajustes.juegos = @('Raro.exe'); $script:frente = ''; $E.snap = @(@{ app = 'Raro.exe'; red = 'udp'; ip = '5.6.7.8'; puerto = '9000' }); "marcado sin estar al frente → $((Detectar-Juego).app)"
# 8) Si el Ahorro de datos corta la conexión del PC, se apaga y no se repite en la sesión.
$Prio.visto = Get-Date; $Prio.juego = $null
function Prueba-Internet { param($Prio) $Prio.pruebaOk = $false; $Prio.pruebaError = 'sin respuesta' }
Revisar-Prioridad; "ahorro que corta → $($Prio.ahorro) | celular=$script:ahorroCel | aviso: $($script:ev | ? { $_ -match 'cortó' })"
Desactivar-Prioridad; $script:adb.Clear(); Revisar-Prioridad; "siguiente partida no lo vuelve a encender: adb=$($script:adb.Count)"
# 9) Configuración de sing-box: dos salidas y rutas.
$Ses.usuario = 'u'; $Ses.clave = 'c'; $Ajustes.discreto = $false
$cfg = (Config-PC 'celular') | ConvertFrom-Json
[IO.File]::WriteAllText('/tmp/c9o.json', (Config-PC 'celular'))
"salidas: $(($cfg.outbounds | % { "$($_.tag):$($_.server_port)" }) -join ' ') | dns por: $($cfg.dns.servers[0].detour)"
"rutas: " + (($cfg.route.rules | ? { $_.action -eq 'route' } | % { ConvertTo-Json $_ -Compress }) -join ' ')
Parar-Puente; $cfg2 = (Config-PC 'celular') | ConvertFrom-Json; [IO.File]::WriteAllText('/tmp/c9o-sin.json', (Config-PC 'celular'))
"sin regulador: salidas $(($cfg2.outbounds | % { "$($_.tag):$($_.server_port)" }) -join ' ') | rutas route: $(@($cfg2.route.rules | ? { $_.action -eq 'route' }).Count)"
"estado: " + ((Estado-Prioridad | ConvertTo-Json -Compress -Depth 4).Substring(0, 200))
