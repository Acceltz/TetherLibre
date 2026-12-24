# 10n: limitador por cola ICMP, reparto Automático/Compartir/Separadas, celular solo para el juego, saturación del Wi-Fi
# (7b), solo Wi-Fi, Ahorro de datos en toda partida por el celular, partidas de 22 columnas, Config-PC y ajustes nuevos.
$env:ProgramData = "/home/claude/prueba/pd10n"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Remove-Item -Recurse -Force /home/claude/prueba/off10n -ErrorAction SilentlyContinue
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/off10n/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$i = $src.IndexOf("`$CodigoPuente = @'"); $f = $src.IndexOf("'@", $i); $CodigoPuente = $src.Substring($i + 18, $f - $i - 18)
$i = $src.IndexOf('$ProcesosJuego = @{'); $f = $src.IndexOf("`n}", $i); Invoke-Expression $src.Substring($i, $f - $i + 2)
New-Item -ItemType Directory -Force $DirDatos, $DirDiag | Out-Null
$Redes = @{ lista = @() }; $Pings = [hashtable]::Synchronized(@{}); $Hilos = [hashtable]::Synchronized(@{ parar = $false })
$script:fallas = 0; $script:oks = 0
function Ver([string]$n, [bool]$c, $d = '') { if ($c) { $script:oks++; "OK    $n" } else { $script:fallas++; "FALLA $n | $d" } }
$script:ev = New-Object Collections.ArrayList; $script:alertas = New-Object Collections.ArrayList
function Evento($t, $m) { [void]$script:ev.Add("$t | $m") }
function Alerta($t, $m, $ir) { [void]$script:alertas.Add($m); Evento $t $m }
function Guardar-Ajustes { }
$Modulos['prioridad'] = @{ nombre = 'prioridad' }
$Ajustes = Ajustes-Fabrica
$S.fase = 'conectado'; $S.prefijo = @('-s', 'X1'); $S.serial = 'X1'; $Proc.modo = 'celular'; $PuertoCanal = 9
$script:frente = 'MiJuego.exe'; function Proceso-AlFrente { $script:frente }
$script:adb = New-Object Collections.ArrayList; $script:ahorroCel = 'disabled'
function Adb($a, $ms) { [void]$script:adb.Add($a[1]); if ($a[1] -match 'set restrict-background (\w+)') { $script:ahorroCel = $(if ($Matches[1] -eq 'true') { 'enabled' } else { 'disabled' }) }
    return @{ codigo = 0; texto = "Restrict background status: $script:ahorroCel" } }
function Iniciar-Hilo($sb, $a) { return @{ asinc = @{ IsCompleted = $false }; ps = $null } }
function Liberar-Hilo($h) { }
function Prueba-Internet { param($Prio) $Prio.pruebaOk = $true }
function Diferir { }
$script:sel = New-Object Collections.ArrayList; $script:selFalla = $false
function Poner-Selector([string]$s, [string]$t, [bool]$mover = $true) { if ($script:selFalla) { throw 'API caída' }; if ($Red2.aplicado[$s] -eq $t) { return }; $Red2.aplicado[$s] = $t; [void]$script:sel.Add("$s=$t$(if (-not $mover) { ' (sin mover)' })") }
function Reiniciar { foreach ($k in @('celular', 'wifi')) { $Red2.muestras[$k].Clear() }; $script:ev.Clear() }
function M([string]$red, [double]$v, [string]$d = '1.1.1.1', [double]$atras = 0) { $Red2.colaMemo = @{}; [void]$Red2.muestras[$red].Add(@{ t = [DateTime]::Now.AddSeconds(-$atras); v = $v; d = $d }) }
function Base([string]$red, [double]$v, [string]$d = '1.1.1.1', [int]$n = 40) { for ($k = $n; $k -ge 3; $k--) { M $red ($v + ($k % 3)) $d (2 * $k) } }

"--- A. Cola de la red"
Base 'celular' 40; M 'celular' -1 'mudo.x' 50; M 'celular' -1 'mudo.x' 1; M 'celular' 100 '1.1.1.1' 0.5; M 'celular' 102 '1.1.1.1' 0.2
$q = Cola-Red 'celular'
Ver 'cola = ping − mínimo del destino' ([math]::Abs($q.cola - 61) -le 1.5) "cola $($q.cola) base $($q.base)"
Ver 'umbral entre 15 y 30' ($q.umbral -ge 15 -and $q.umbral -le 30) $q.umbral
Ver 'un destino mudo no cuenta como pérdida' ($q.perdidas -eq 0) $q.perdidas
Reiniciar; Base 'celular' 40; M 'celular' -1 '1.1.1.1' 1; M 'celular' -1 '1.1.1.1' 0.5
Ver 'dos pérdidas del destino vivo en 2 s' ((Cola-Red 'celular').perdidas -eq 2)

"--- B. Limitador"
Iniciar-Puente 'celular'
Ver 'regulador del celular sin el de Wi-Fi (dos redes sin Wi-Fi)' ([bool]$Prio.puente) $Prio.error
$Ajustes.capacidad = @{ d = 4000000; u = 1000000 }
Reiniciar; Base 'celular' 40
$Prio.juego = 'MiJuego.exe'; Activar-Prioridad
Ver 'al activar: techo del 85 % de la línea' ($Prio.limD -eq 3400000 -and $Prio.limU -eq 850000) "$($Prio.limD)/$($Prio.limU)"
M 'celular' 100 '1.1.1.1' 0.4; M 'celular' 101 '1.1.1.1' 0.1
$Prio.cambioT = (Get-Date).AddSeconds(-5); $Prio.cuentaT = (Get-Date).AddSeconds(-1); $Prio.cuentaD = $Prio.puente.Bajados - 2400000; $Prio.cuentaU = $Prio.puente.Subidos - 10000
Ajustar-Limite
Ver 'cola alta: bajada = 50 % de lo que usaban (cola muy por encima)' ([math]::Abs($Prio.limD - 1200000) -lt 30000) $Prio.limD
Ver 'subida casi sin uso: no se toca' ($Prio.limU -eq 850000) $Prio.limU
Ver 'el regulador quedó con el límite' ($Prio.puente.Bajada.Tasa -eq [long]$Prio.limD)
$antes = $Prio.limD; $Prio.cuentaT = (Get-Date).AddSeconds(-1); $Prio.cuentaD = $Prio.puente.Bajados - 1200000; Ajustar-Limite
Ver 'no recorta de nuevo antes de 2 s' ($Prio.limD -eq $antes)
Reiniciar; Base 'celular' 40; M 'celular' -1 '1.1.1.1' 1; M 'celular' -1 '1.1.1.1' 0.3; M 'celular' 41 '1.1.1.1' 0.2
$Prio.cambioT = (Get-Date).AddSeconds(-3); $Prio.cuentaT = (Get-Date).AddSeconds(-1); $Prio.cuentaD = $Prio.puente.Bajados - 1000000; Ajustar-Limite
Ver 'dos pérdidas: 70 % de lo usado' ([math]::Abs($Prio.limD - 700000) -lt 20000) $Prio.limD
Reiniciar; Base 'celular' 40; M 'celular' 41 '1.1.1.1' 0.3
$Red2.colaMemo = @{}; $Prio.cambioT = (Get-Date).AddSeconds(-4); $antes = $Prio.limD; $Prio.cuentaT = (Get-Date).AddSeconds(-1); $Prio.cuentaD = $Prio.puente.Bajados; Ajustar-Limite
Ver 'cola normal: suelta 8 %' ([math]::Abs($Prio.limD - 1.08 * $antes) -lt 2) "$antes → $($Prio.limD)"
$Prio.limD = 3300000; $Red2.colaMemo = @{}; $Prio.cambioT = (Get-Date).AddSeconds(-4); Ajustar-Limite
Ver 'nunca pasa del techo (85 %)' ($Prio.limD -eq 3400000) $Prio.limD
$Ajustes.capacidad = @{ d = 200000; u = 60000 }; $pz = Pisos
Ver 'pisos con tope de media línea' ($pz.d -eq 100000 -and $pz.u -eq 30000) "$($pz.d)/$($pz.u)"
$Ajustes.capacidad = @{ d = 4000000; u = 1000000 }; Desactivar-Prioridad

"--- C. Partida por el celular"
Reiniciar; $script:adb.Clear(); $Ajustes.prioridad = $false; $Red2.activa = $false; $Prio.juego = $null
$E.snap = @(@{ app = 'MiJuego.exe'; red = 'udp'; ip = '45.7.8.9'; puerto = '7777'; ruta = 'C:\Juegos\MiJuego.exe' })
Revisar-Prioridad
Ver 'partida registrada con la prioridad apagada' ([bool]$Prio.partidaDesde -and $Prio.partidaApp -eq 'MiJuego.exe' -and $Prio.partidaRuta -eq 'C:\Juegos\MiJuego.exe')
Ver 'Ahorro de datos encendido en toda partida por el celular' ($script:ahorroCel -eq 'enabled') $Prio.ahorro
Ver 'destinos: servidor del juego + 1.1.1.1 + 8.8.8.8' ((@($Red2.destinos) -join ',') -eq '45.7.8.9,1.1.1.1,8.8.8.8') (@($Red2.destinos) -join ',')
Ver 'sin prioridad no hay límite' (-not $Prio.activoDesde)
$Ajustes.prioridad = $true; $Prio.ultT = (Get-Date).AddMinutes(-5); Base 'celular' 40 '45.7.8.9' 30; Base 'celular' 30 '1.1.1.1' 10
1..3 | ForEach-Object { $Prio.regT = $null; Revisar-Prioridad }
Ver 'la prioridad se activa una sola vez' (@($script:ev | Where-Object { $_ -match 'Prioridad para' }).Count -eq 1) ($script:ev -join ' // ')
$filas = @([IO.File]::ReadAllLines($ArchPartidas))
Ver 'partidas.csv con 22 columnas' ($filas[0].Split(';').Count -eq 22 -and $filas[-1].Split(';').Count -eq 22) $filas[-1]
$Prio.partidaDesde = (Get-Date).AddMinutes(-3); Terminar-Partida
$res = @([IO.File]::ReadAllLines($ArchResumenPartidas)); $c = $res[0].TrimStart([char]0xFEFF).Split(';'); $v = $res[-1].Split(';'); $o = @{}; for ($k = 0; $k -lt $c.Count; $k++) { $o[$c[$k]] = $v[$k] }
Ver 'resumen con inicio, app, ruta y nombre de red' ($o.inicio -and $o.app -eq 'MiJuego.exe' -and $o.ruta -eq 'C:\Juegos\MiJuego.exe' -and $o.nombre_red -eq 'Datos del celular') ($res[-1])
Ver 'resumen con el destino que más se midió' ($o.destino -eq '45.7.8.9' -and [double]$o.mediana_ms -ge 40 -and [double]$o.mediana_ms -le 42) "$($o.destino) $($o.mediana_ms)"
Ver 'al terminar: Ahorro apagado y sin límite' ($script:ahorroCel -eq 'disabled' -and -not $Prio.activoDesde -and $Prio.puente.Bajada.Tasa -eq 0)
Reiniciar; $Prio.juego = $null; Revisar-Prioridad; $Prio.partidaDesde = (Get-Date).AddMinutes(-1); Terminar-Partida
Ver 'sin respuestas de ping igual queda el resumen' (@([IO.File]::ReadAllLines($ArchResumenPartidas)).Count -eq 3 -and ($script:ev -match 'sin respuestas de ping').Count -ge 1)
# Rotación: un archivo de columnas viejas se aparta y quedan solo tres apartados.
foreach ($k in 1..4) { [IO.File]::WriteAllText($ArchPartidas, "hora;viejo`r`n"); Escribir-Partida $ArchPartidas 'partidas' 'a;b' "x;$k" $true; Start-Sleep -Milliseconds 1100 }
Ver 'columnas viejas → partidas-hasta-<fecha>.csv, solo los 3 últimos' (@(Get-ChildItem $DirDiag -Filter 'partidas-hasta-*.csv').Count -eq 3)

"--- D. Juego y torrents"
$script:frente = 'vuze.exe'; $E.snap = @(@{ app = 'vuze.exe'; red = 'udp'; ip = '5.6.7.8'; puerto = '6881' })
Ver 'un torrent al frente con UDP no es juego' ($null -eq (Detectar-Juego))
$script:frente = 'MiJuego.exe'

"--- E. Solo Wi-Fi"
$Proc.modo = 'monitor'; $S.fase = 'detenido'; Iniciar-Puente 'monitor'
Ver 'monitoreo: solo el regulador del Wi-Fi' (-not $Prio.puente -and [bool]$Prio.puenteWifi)
$redAltOrig = ${function:Red-Alterna}
function Red-Alterna { @{ nombre = 'Wi-Fi'; tipo = 'Wi-Fi'; red = 'CASA-5G'; ip = '192.168.1.5' } }
$Red2.aplicado = @{ masivo = 'directo' }; $script:sel.Clear(); Reiniciar; Base 'wifi' 20
$E.snap = @(@{ app = 'MiJuego.exe'; red = 'udp'; ip = '45.7.8.9'; puerto = '7777'; ruta = '' })
$script:selFalla = $true; Revisar-Prioridad
Ver 'si el selector falla, se avisa y no queda puesto' ($Prio.fallo -match 'regulador del Wi-Fi' -and $Red2.aplicado.masivo -eq 'directo') $Prio.fallo
$script:selFalla = $false; Revisar-Prioridad; Revisar-Prioridad
Ver 'en partida las descargas pasan al regulador (reintento)' ($script:sel -contains 'masivo=wifi-regulado') ($script:sel -join ',')
Ver 'la prioridad limita el Wi-Fi' ([bool]$Prio.activoDesde -and $Prio.redReg -eq 'wifi')
Ver 'sin Ahorro de datos (no es el celular)' ($script:ahorroCel -eq 'disabled')
Terminar-Partida
Ver 'al terminar vuelven a directo sin cortar lo abierto' ($script:sel -contains 'masivo=directo (sin mover)') ($script:sel -join ',')
$Red2.ipWifi = ''; $Prio.juego = $null
Revisar-Redes
Ver 'solo Wi-Fi: el ping sale desde la IP del Wi-Fi' ($Red2.ipWifi -eq '192.168.1.5' -and $Red2.medirPc) $Red2.ipWifi
$Ses.usuario = 'u'; $Ses.clave = 'c'; $PuertoApi = 9090; $Ses.api = 'k'
[IO.File]::WriteAllText('/tmp/c10n-mon.json', (Config-PC 'monitor')); $cm = Get-Content /tmp/c10n-mon.json -Raw | ConvertFrom-Json
Ver 'monitoreo: selector masivo directo / wifi-regulado' (($cm.outbounds | Where-Object { $_.tag -eq 'masivo' }).outbounds -join ',' -eq 'directo,wifi-regulado' -and $cm.route.final -eq 'masivo')
Ver 'monitoreo: juego, UDP y ping directos' (@($cm.route.rules | Where-Object { $_.outbound -eq 'directo' }).Count -eq 4)

"--- F. Dos redes"
$Proc.modo = 'celular'; $S.fase = 'conectado'; Set-Item function:Red-Alterna $redAltOrig
$Redes.lista = @([ordered]@{ nombre = 'Wi-Fi'; tipo = 'Wi-Fi'; red = 'CASA-5G'; ipv4 = @('192.168.1.7/24'); puerta = @('192.168.1.1'); conectividad = 'Internet'; wifi = @{ ssid = 'CASA-5G' }; bajada = 0; subida = 0 })
Iniciar-Puente 'celular'
[IO.File]::WriteAllText('/tmp/c10n-cel.json', (Config-PC 'celular')); $cc = Get-Content /tmp/c10n-cel.json -Raw | ConvertFrom-Json
Ver 'entradas medir-celular y medir-wifi con clave' (@($cc.inbounds | Where-Object { $_.tag -like 'medir-*' -and $_.users[0].password -eq 'c' }).Count -eq 2 -and $PuertosMedir.wifi -gt 0)
$ib = @($cc.route.rules | ForEach-Object { $_.inbound }); $ixM = [array]::IndexOf($ib, 'medir-celular'); $ixB = -1; for ($k = 0; $k -lt $cc.route.rules.Count; $k++) { if ($cc.route.rules[$k].action -eq 'reject' -and $cc.route.rules[$k].process_name) { $ixB = $k } }
Ver 'las entradas de medir van después de los bloqueos' ($ixM -gt 3) "medir en $ixM"
$Modulos.Remove('prioridad'); $sinMod = (Config-PC 'celular') | ConvertFrom-Json; $Modulos['prioridad'] = @{ nombre = 'prioridad' }
Ver 'sin el módulo prioridad no se arman las salidas del Wi-Fi' (-not @($sinMod.outbounds | Where-Object { $_.tag -eq 'wifi' }).Count)
[void](Config-PC 'celular')
$Red2.ipWifi = ''; Revisar-Redes
Ver 'la IP del Wi-Fi se lee de la red de ahora' ($Red2.ipWifi -eq '192.168.1.7') $Red2.ipWifi
$Redes.lista[0].ipv4 = @('192.168.1.99/24'); Revisar-Redes
Ver 'si cambia la IP del Wi-Fi, se usa la nueva' ($Red2.ipWifi -eq '192.168.1.99') $Red2.ipWifi
function Preparar([double]$pc, [double]$pw, [double]$jw = 0) {
    Reiniciar; for ($k = 50; $k -ge 1; $k--) { M 'celular' ($pc + ($k % 2)) '1.1.1.1' $k; M 'wifi' ($pw + ($k % 2) * $jw) '1.1.1.1' $k }
    $Red2.evalT = [datetime]::MinValue; $Red2.activaDesde = (Get-Date).AddMinutes(-5); $Red2.masT = $null; $Red2.elegida = $false; $Red2.veces = 0; $script:sel.Clear()
}
$Ajustes.capWifiRed = @{ 'CASA-5G' = @{ d = 30000000; u = 5000000; prueba = '2026-12-03 20:00' } }; $Ajustes.capacidad = @{ d = 6000000; u = 70000 }; $Ajustes.capacidadWifi = @{ d = 0; u = 0 }
Ver 'la velocidad medida del Wi-Fi manda' ((Capacidad-Red 'wifi').d -eq 30000000)
$Prio.partidaDesde = $null; $Red2.enPartida = $false; $Red2.juego = 'wifi'; $Red2.masivo = 'wifi'
$Ajustes.modoRedes = 'rapida'; Preparar 40 30 0; 1..3 | ForEach-Object { $Red2.evalT = [datetime]::MinValue; Revisar-Redes }
Ver 'Automático fuera de partida: juego por la más estable y descargas por la más rápida' ($Red2.juego -eq 'wifi' -and $Red2.masivo -eq 'wifi') "$($Red2.juego)/$($Red2.masivo)"
$Prio.partidaDesde = Get-Date; Revisar-Redes
Ver 'Automático en partida: las descargas pasan a la otra red enseguida' ($Red2.masivo -eq 'celular' -and $Red2.juego -eq 'wifi') "$($Red2.juego)/$($Red2.masivo)"
$Prio.partidaDesde = $null; Revisar-Redes
Ver 'Automático al terminar: vuelven a la más rápida' ($Red2.masivo -eq 'wifi') $Red2.masivo
$Ajustes.modoRedes = 'compartir'; Preparar 30 40 0; Revisar-Redes
Ver 'Compartir: todo por la más rápida' ($Red2.juego -eq 'wifi' -and $Red2.masivo -eq 'wifi') "$($Red2.juego)/$($Red2.masivo)"
$Ajustes.modoRedes = 'separar'; Preparar 40 30 0; Revisar-Redes
Ver 'Separadas: lo demás por la otra' ($Red2.juego -eq 'wifi' -and $Red2.masivo -eq 'celular') "$($Red2.juego)/$($Red2.masivo)"
$Ajustes.modoRedes = 'rapida'; $Ajustes.juegoCelular = $true; Preparar 60 20 0; Revisar-Redes
Ver 'celular solo para el juego: juego por el celular y lo demás por el Wi-Fi' ($Red2.juego -eq 'celular' -and $Red2.masivo -eq 'wifi' -and $Red2.descarga -eq 'wifi') "$($Red2.juego)/$($Red2.masivo)/$($Red2.descarga)"
$Ajustes.juegoCelular = $false
# Caída del Wi-Fi en plena partida: el juego pasa al celular y las descargas no van a la red caída.
$Ajustes.modoRedes = 'compartir'; Preparar 40 30 0; Revisar-Redes; $Prio.partidaDesde = Get-Date; $Red2.enPartida = $true
$Red2.muestras.wifi.Clear(); for ($k = 40; $k -ge 1; $k--) { M 'wifi' $(if ($k -gt 35) { 30 } else { -1 }) '1.1.1.1' $k }
$E.serieSal.Clear(); 1..10 | ForEach-Object { [void]$E.serieSal.Add(@{ celular = @{ d = 0; u = 0 }; wifi = @{ d = 0; u = 0 } }) }
$Red2.evalT = [datetime]::MinValue; Revisar-Redes
Ver 'caída en partida: juego por el celular' ($Red2.juego -eq 'celular' -and $Red2.failover) "$($Red2.juego)"
Ver 'las descargas no van a la red caída' ($Red2.masivo -eq 'celular' -and $Red2.descarga -eq 'celular') "$($Red2.masivo)/$($Red2.descarga)"
$Prio.partidaDesde = $null; $Ajustes.modoRedes = 'rapida'

"--- G. Otro equipo llena el Wi-Fi (7b)"
Preparar 40 20 0; $Red2.juego = 'wifi'; $Red2.saturado = $false; $Red2.satDesde = $null; $Red2.satAviso = $null; $script:alertas.Clear()
for ($k = 9; $k -ge 0; $k--) { M 'wifi' 80 '1.1.1.1' $k }
Revisar-Saturacion
Ver 'la cola alta todavía no basta (10 s seguidos)' (-not $Red2.saturado)
$Red2.colaMemo = @{}; $Red2.satDesde = (Get-Date).AddSeconds(-11); Revisar-Saturacion
Ver 'saturado con este PC casi sin tráfico + aviso' ($Red2.saturado -and $script:alertas.Count -eq 1) ($script:alertas -join ' // ')
$Red2.evalT = [datetime]::MinValue; Revisar-Redes
Ver 'antes de la partida, el juego pasa al celular' ($Red2.juego -eq 'celular') $Red2.juego
$Red2.saturado = $false; $Red2.satDesde = $null
$E.serieSal.Clear(); 1..10 | ForEach-Object { [void]$E.serieSal.Add(@{ celular = @{ d = 0; u = 0 }; wifi = @{ d = 3000000; u = 0 } }) }
Revisar-Saturacion; $Red2.satDesde = (Get-Date).AddSeconds(-11); Revisar-Saturacion
Ver 'con este PC descargando por el Wi-Fi no es otro equipo' (-not $Red2.saturado)

"--- H. Mover conexiones"
$hace = { param($s) [DateTimeOffset]::Now.AddSeconds(-$s).ToString("yyyy-MM-ddTHH:mm:ss.fffffff") + '12+00:00' }
$script:borradas = New-Object Collections.ArrayList
function Clash($m, $r) {
    if ($m -eq 'DELETE') { [void]$script:borradas.Add($r); return '' }
    return (@{ connections = @(
        @{ id = 'grande'; chains = @('celular', 'masivo'); start = (& $hace 10); download = 30MB; upload = 0; metadata = @{ processPath = 'C:\Steam\steam.exe' } },
        @{ id = 'chica'; chains = @('celular', 'masivo'); start = (& $hace 10); download = 200KB; upload = 0; metadata = @{ processPath = 'C:\x\chrome.exe' } },
        @{ id = 'juego'; chains = @('celular', 'masivo'); start = (& $hace 10); download = 30MB; upload = 0; metadata = @{ processPath = 'C:\J\League of Legends.exe' } }) } | ConvertTo-Json -Depth 5)
}
Mover-Conexiones 'masivo' 'wifi-regulado'
Ver 'solo se cortan las que descargan (hora con nanosegundos)' (($script:borradas -join ',') -eq '/connections/grande') ($script:borradas -join ',')

"--- I. Ajustes"
[IO.File]::WriteAllText((Join-Path $DirDatos 'ajustes.json'), '{"topeDescargas":100,"modoRedes":"compartir","juegoCelular":true,"capWifiRed":{"CASA":{"d":3000000,"u":500000,"prueba":"2026-12-03 10:00"},"MALA":{"d":-5,"u":1}}}')
$a = Cargar-Ajustes
Ver 'tope de fábrica viejo (100) pasa a sin tope' ($a.topeDescargas -eq 0) $a.topeDescargas
Ver 'modo compartir y celular para el juego se guardan' ($a.modoRedes -eq 'compartir' -and $a.juegoCelular)
Ver 'velocidad por Wi-Fi: válida sí, inválida no' ($a.capWifiRed.CASA.d -eq 3000000 -and -not $a.capWifiRed.ContainsKey('MALA'))
[IO.File]::WriteAllText((Join-Path $DirDatos 'ajustes.json'), '{"topeDescargas":100,"topeVer":2}')
Ver 'un tope de 100 puesto a mano se respeta' ((Cargar-Ajustes).topeDescargas -eq 100)

"--- J. Velocidad"
$Ajustes = Ajustes-Fabrica; $Red2.red = 'CASA-5G'; $Red2.tipo = 'Wi-Fi'
Ver 'red desconocida se rechaza' ((Pedir-Velocidad @{ red = 'otra' }) -match 'no está disponible')
Ver 'la del Wi-Fi se pide' ($null -eq (Pedir-Velocidad @{ red = 'wifi' }) -and $Velocidad.estado -eq 'midiendo')
Ver 'otra a la vez no' ((Pedir-Velocidad @{ red = 'celular' }) -match 'ya se está')
$Velocidad.hilo = @{ asinc = @{ IsCompleted = $true } }; $Velocidad.estado = 'listo'; $Velocidad.d = 25000000; $Velocidad.u = 4000000; Revisar-Velocidad
Ver 'la medida queda como la velocidad de ese Wi-Fi' ($Ajustes.capWifiRed['CASA-5G'].d -eq 25000000 -and $Ajustes.capWifiRed['CASA-5G'].prueba)
$Velocidad.estado = 'x'; $Ajustes.capacidad = @{ d = 6000000; u = 70000 }; [void](Pedir-Velocidad @{ red = 'celular' })
$Velocidad.hilo = @{ asinc = @{ IsCompleted = $true } }; $Velocidad.estado = 'listo'; $Velocidad.d = 5000000; $Velocidad.u = 900000; Revisar-Velocidad
Ver 'la del celular sube la mayor conocida' ($Ajustes.capacidad.d -eq 6000000 -and $Ajustes.capacidad.u -eq 900000) "$($Ajustes.capacidad.d)/$($Ajustes.capacidad.u)"

"--- K. Hilos ICMP"
$R = [hashtable]::Synchronized(@{ medirCel = $true; rapido = $true; destinos = @('1.1.1.1', '10.0.0.1')
    muestras = [hashtable]::Synchronized(@{ celular = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); wifi = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)) }) })
$j = Start-ThreadJob -ScriptBlock ${function:Icmp-Celular} -ArgumentList $R, $Hilos, '/home/claude/prueba/fakeadb.sh', ([string[]]@('-s', 'X1'))
Start-Sleep -Seconds 5; $R.medirCel = $false; [void](Wait-Job $j -Timeout 10)
$mc = @($R.muestras.celular)
Ver 'ping del celular: el destino que no responde solo como perdido, el otro medido' ($mc.Count -ge 5 -and @($mc | Where-Object { $_.d -ne '1.1.1.1' -and $_.v -ge 0 }).Count -eq 0 -and @($mc | Where-Object { $_.d -eq '1.1.1.1' -and $_.v -gt 40 }).Count -ge 4) "$($mc.Count) $(@($mc | ForEach-Object { "$($_.d)=$($_.v)" }) -join ' ')"
Ver 'el hilo se detiene al apagarlo' ($j.State -eq 'Completed') $j.State
[void](Cargar-Puente)
$R.medirPc = $true; $R.ipWifi = '127.0.0.1'; $R.rapido = $true
$j = Start-ThreadJob -ScriptBlock ${function:Icmp-Pc} -ArgumentList $R, $Hilos
Start-Sleep -Seconds 3; $n1 = $R.muestras.wifi.Count; Start-Sleep -Seconds 2; $n2 = $R.muestras.wifi.Count; $R.medirPc = $false; [void](Wait-Job $j -Timeout 5)
Ver 'ping del PC: los destinos mudos se saltan' ($n1 -ge 2 -and $n2 -eq $n1) "$n1 → $n2"


"--- L. Arreglos del revisor"
# Wi-Fi sin IP: sus pings cuentan como perdidos y la red se ve caída (no queda pegada).
$R.muestras.wifi.Clear(); $R.medirPc = $true; $R.ipWifi = ''; $R.destinos = @('1.1.1.1', '8.8.8.8')
$j = Start-ThreadJob -ScriptBlock ${function:Icmp-Pc} -ArgumentList $R, $Hilos; Start-Sleep -Seconds 3; $R.medirPc = $false; [void](Wait-Job $j -Timeout 5)
Ver 'sin IP del Wi-Fi: muestras perdidas' (@($R.muestras.wifi).Count -ge 4 -and @($R.muestras.wifi | Where-Object { $_.v -ge 0 }).Count -eq 0) @($R.muestras.wifi).Count
Reiniciar; for ($k = 20; $k -ge 1; $k--) { M 'wifi' -1 '1.1.1.1' $k }
Ver 'sin ningún destino vivo la red está caída' ((Metricas-Enlace 'wifi').caida -eq $true)
# Pisos: un Wi-Fi sin medir usa los fijos aunque se haya visto otro Wi-Fi rápido.
$Ajustes.capWifiRed = @{}; $Ajustes.capacidadWifi = @{ d = 20000000; u = 5000000 }; $Prio.redReg = 'wifi'; $Proc.modo = 'monitor'
function Red-Alterna { @{ nombre = 'Wi-Fi'; tipo = 'Wi-Fi'; red = 'LENTO'; ip = '10.0.0.9' } }
$pz = Pisos; Ver 'Wi-Fi sin medir: pisos fijos' ($pz.d -eq 125000 -and $pz.u -eq 64000) "$($pz.d)/$($pz.u)"
Set-Item function:Red-Alterna $redAltOrig; $Proc.modo = 'celular'; $Prio.redReg = 'celular'
# El juego de la partida sigue siéndolo aunque no esté al frente.
$Prio.juego = 'Raro2.exe'; $script:frente = 'explorer.exe'; $E.snap = @(@{ app = 'Raro2.exe'; red = 'udp'; ip = '9.9.9.9'; puerto = '5000' })
Ver 'el juego en curso sin estar al frente sigue detectado' ((Detectar-Juego).app -eq 'Raro2.exe'); $Prio.juego = $null; $script:frente = 'MiJuego.exe'
# Compartir con «celular solo para el juego»: se respeta.
$Ajustes.modoRedes = 'compartir'; $Ajustes.juegoCelular = $true; $Red2.saturado = $false; Preparar 60 20 0; $Red2.juego = 'wifi'; $Red2.enPartida = $false; $Prio.partidaDesde = $null; Revisar-Redes
Ver 'Compartir + celular para el juego: juego por el celular, lo demás por el Wi-Fi' ($Red2.juego -eq 'celular' -and $Red2.masivo -eq 'wifi') "$($Red2.juego)/$($Red2.masivo)"
$Ajustes.juegoCelular = $false; $Ajustes.modoRedes = 'rapida'
# Solo se cortan descargas, no subidas en vivo.
function Clash($m, $r) { if ($m -eq 'DELETE') { [void]$script:borradas.Add($r); return '' }
    return (@{ connections = @(@{ id = 'obs'; chains = @('celular', 'masivo'); start = (& $hace 30); download = 10KB; upload = 50MB; metadata = @{ processPath = 'C:\obs\obs64.exe' } }) } | ConvertTo-Json -Depth 5) }
$script:borradas.Clear(); Mover-Conexiones 'masivo' 'wifi'
Ver 'una subida en vivo no se corta' ($script:borradas.Count -eq 0)
# Límite manual: vuelve si las redes se separan y se juntan en la misma partida.
$Ajustes.prioManual = @{ d = 8; u = 0 }; $Prio.redReg = 'celular'; Activar-Prioridad; Soltar-Limite; Limites-Iniciales
Ver 'límite manual restituido' ($Prio.limD -eq 1000000 -and -not $Prio.soltado) $Prio.limD
$Ajustes.prioManual = @{ d = 0; u = 0 }; Desactivar-Prioridad
# Pérdida real en todos los destinos cuenta; la de un destino que limita mientras otro responde, no.
Reiniciar; foreach ($d in @('1.1.1.1', '8.8.8.8', '9.9.9.9')) { for ($k = 60; $k -ge 0; $k--) { M 'celular' $(if ($k % 3 -eq 0) { -1 } else { 40 }) $d ($k * 0.6) } }
Ver 'pérdida en todos los destinos: cuenta' ((Cola-Red 'celular').perdidas -ge 2) (Cola-Red 'celular').perdidas
Reiniciar; for ($k = 60; $k -ge 0; $k--) { M 'celular' 40 '1.1.1.1' ($k * 0.6); M 'celular' $(if ($k % 3 -eq 0) { -1 } else { 40 }) '8.8.8.8' ($k * 0.6) }
Ver 'un destino que limita mientras otro responde: no cuenta' ((Cola-Red 'celular').perdidas -eq 0) (Cola-Red 'celular').perdidas
# Al arrancar (sin partida) los hilos de ping tienen destinos: antes @($null).Count era 1 y no medían nada.
$Red2.destinos = $null; $Proc.modo = 'celular'; $S.fase = 'conectado'; $Red2.iface = 'Wi-Fi'; $Red2.reconfT = Get-Date
function Iniciar-Hilo($sb, $a) { return @{ asinc = @{ IsCompleted = $false }; ps = $null } }
Revisar-Redes
Ver 'al arrancar, destinos 1.1.1.1 y 8.8.8.8' ((@($Red2.destinos) -join ',') -eq '1.1.1.1,8.8.8.8') (@($Red2.destinos) -join ',')
# Qué cuenta como juego: «no es juego» deja de detectarse y sale de la vía del juego; «es juego» lo devuelve.
$script:reap = 0; function Reaplicar { $script:reap++ }
$script:frente = 'Raro3.exe'; $E.snap = @(@{ app = 'Raro3.exe'; red = 'udp'; ip = '9.9.9.9'; puerto = '5000' }); $Prio.juego = $null
Ver 'al frente con UDP: juego' ((Detectar-Juego).app -eq 'Raro3.exe')
[void](Accion @{ accion = 'no-es-juego'; app = 'Raro3.exe' })
Ver '«no es juego»: no se detecta y no rehace el túnel' ($null -eq (Detectar-Juego) -and @($Ajustes.noJuegos) -contains 'Raro3.exe' -and $script:reap -eq 0)
[void](Accion @{ accion = 'marcar-juego'; app = 'Raro3.exe' })
Ver '«es juego»: sale de la lista de no juegos y queda marcado' (@($Ajustes.noJuegos) -notcontains 'Raro3.exe' -and @($Ajustes.juegos) -contains 'Raro3.exe' -and $script:reap -eq 0)
[void](Accion @{ accion = 'no-es-juego'; app = 'cs2.exe' }); $cj = (Config-PC 'celular') | ConvertFrom-Json
Ver 'un juego conocido marcado como no juego sale de la vía del juego' ([IO.File]::ReadAllText((Ruta-Lista 'juegos')) -notlike '*cs2.exe*' -and @($cj.route.rules | Where-Object { $_.outbound -eq 'juego' -and $_.rule_set -eq 'juegos' }).Count -eq 1 -and $script:reap -eq 0)
[void](Accion @{ accion = 'quitar-no-juego'; app = 'cs2.exe' })
Ver 'quitar «no es juego»' (@($Ajustes.noJuegos) -notcontains 'cs2.exe')
$script:frente = 'MiJuego.exe'
# Auditoría 10o.
[Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo('es-CO')
$mv = Manual-Valido @{ d = 1.5; u = 0.75 }; $lv = Limite-Valido @{ dia = 1228.8; mes = 0 }
Ver 'decimales con la cultura es-CO' ($mv.d -eq 1.5 -and $mv.u -eq 0.75 -and $lv.dia -eq 1228.8) "$($mv.d) $($mv.u) $($lv.dia)"
[Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::InvariantCulture
$Ajustes.capWifiRed = @{}; $Ajustes.capacidadWifi = @{ d = 40000; u = 1000 }; $Ajustes.capacidad = @{ d = 2500000; u = 70000 }
$Ajustes.modoRedes = 'rapida'; $Ajustes.juegoCelular = $false; $Red2.saturado = $false; $Prio.partidaDesde = $null; $Red2.enPartida = $false
$Red2.iface = 'Wi-Fi'; $Red2.red = 'CASA-5G'; Preparar 40 30 0; $Red2.masivo = 'celular'; Revisar-Redes
Ver 'Wi-Fi sin medir: las descargas van por el Wi-Fi, no por el celular' ($Red2.masivo -eq 'wifi') $Red2.masivo
Ver 'Wi-Fi sin medir: sin techo' ((Techo-Red 'wifi').d -eq 0)
$Red2.respondiocelular = $false; Reiniciar; for ($k = 20; $k -ge 1; $k--) { M 'celular' -1 '1.1.1.1' $k }
$mc = Metricas-Enlace 'celular'
Ver 'celular que nunca respondió ping: no está caído' (-not $mc.caida -and $mc.sinPing) ($mc | ConvertTo-Json -Compress)
# Recorte proporcional: cola poco por encima del umbral recorta menos (antes [math]::Min(1, x) redondeaba a 0 o 1).
$Ajustes.capacidad = @{ d = 4000000; u = 1000000 }; $Prio.redReg = 'celular'; $Proc.modo = 'celular'; $Red2.activa = $false; Iniciar-Puente 'celular'
Reiniciar; Base 'celular' 40; M 'celular' 60 '1.1.1.1' 0.4; M 'celular' 60 '1.1.1.1' 0.1; Activar-Prioridad
$Prio.cambioT = (Get-Date).AddSeconds(-5); $Prio.cuentaT = (Get-Date).AddSeconds(-1); $Prio.cuentaD = $Prio.puente.Bajados - 2000000; $Prio.cuentaU = $Prio.puente.Subidos
$q = Cola-Red 'celular'; Ajustar-Limite; $f = 0.85 - 0.35 * [math]::Min(1.0, ($q.cola - $q.umbral) / $q.umbral)
Ver 'recorte proporcional entre 0,5 y 0,85' ($f -gt 0.5 -and $f -lt 0.85 -and [math]::Abs($Prio.limD - $f * 2000000) -lt 30000) "cola $($q.cola) umbral $($q.umbral) f $f lim $($Prio.limD)"
Desactivar-Prioridad
# Canal perdido con un Wi-Fi a mano: a los 10 s el PC usa el Wi-Fi en vez de retener el tráfico.
$script:pasos = New-Object Collections.ArrayList
function Detener-PC { [void]$script:pasos.Add('detener'); $Proc.modo = $null }
function Monitor { [void]$script:pasos.Add('monitor'); $Proc.modo = 'monitor' }
function Buscar-Celular { @{ serial = $null; aviso = 'Conecta el celular' } }
function Red-Alterna { @{ nombre = 'Wi-Fi'; tipo = 'Wi-Fi'; red = 'CASA-5G'; ip = '10.0.0.9' } }
$S.quiere = $true; $Proc.modo = 'celular'; $S.fase = 'reconectando'; $S.cambio = (Get-Date).AddSeconds(-3); Paso
Ver 'canal perdido hace 3 s: todavía espera' ($script:pasos.Count -eq 0)
$S.cambio = (Get-Date).AddSeconds(-12); Paso
Ver 'canal perdido hace 12 s con Wi-Fi: el PC pasa al Wi-Fi' (($script:pasos -join ',') -eq 'detener,monitor' -and $S.fase -eq 'reconectando') ($script:pasos -join ',')
$script:pasos.Clear(); Paso
Ver 'ya en el Wi-Fi no se repite (solo se vigila el monitoreo)' (($script:pasos -join ',') -eq 'monitor') ($script:pasos -join ',')
Set-Item function:Red-Alterna $redAltOrig; $S.quiere = $false
# Las partidas se leen en un hilo de verdad (sin funciones del motor).
$j = Start-ThreadJob -ScriptBlock { param($f, $d) $sal = @{}; . ([scriptblock]::Create("function Leer-Partidas {$f}")); Leer-Partidas $sal $d '/tmp'; $sal.res.lista.Count } -ArgumentList ${function:Leer-Partidas}.ToString(), $DirDiag
$n = Receive-Job (Wait-Job $j -Timeout 20)
Ver 'Leer-Partidas corre sola en un hilo' ($n -ge 2) $n

""
"FALLAS: $script:fallas · OK: $script:oks"
