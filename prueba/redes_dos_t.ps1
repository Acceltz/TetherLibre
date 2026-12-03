# Prioridad del juego: detección, límites según el ping, Ahorro de datos del celular, liberación y configuración de sing-box.
$env:ProgramData = "/home/claude/prueba/pdr"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/off/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$i = $src.IndexOf("`$CodigoPuente = @'"); $f = $src.IndexOf("'@", $i); $CodigoPuente = $src.Substring($i + 18, $f - $i - 18)
$i = $src.IndexOf('$PruebaInternet = {'); $f = $src.IndexOf("`nfunction Restaurar-Ahorro", $i); Invoke-Expression $src.Substring($i, $f - $i)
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
$PruebaInternet = { param($Prio) $Prio.pruebaOk = $true }
New-Item -ItemType Directory -Force $DirDiag | Out-Null; Remove-Item -Force -ErrorAction SilentlyContinue $ArchPartidas, $ArchResumenPartidas
$Redes = [hashtable]::Synchronized(@{ lista = @(); error = '' }); $Hilos = [hashtable]::Synchronized(@{ parar = $false })
# 1) Segunda red: el Wi-Fi del PC (no el túnel ni las virtuales).
$Redes.lista = @(
  [ordered]@{ nombre = 'Wi-Fi'; tipo = 'Wi-Fi'; red = 'CASA-5G'; conectividad = 'Internet'; ipv4 = @('192.168.1.10/24'); puerta = @('fe80::1%9', '192.168.0.1'); wifi = @{ ssid = 'CASA-5G' }; bajada = 2500000; subida = 600000 },
  [ordered]@{ nombre = 'TetherLibre'; tipo = 'TetherLibre'; red = 'TetherLibre'; conectividad = 'Internet'; ipv4 = @('172.19.0.1/30'); puerta = @() },
  [ordered]@{ nombre = 'Ethernet 4'; tipo = 'Virtual'; red = ''; conectividad = ''; ipv4 = @('192.168.200.1/24'); puerta = @() })
$alt = Red-Alterna; "segunda red: $($alt.tipo) '$($alt.nombre)' · $($alt.red)"
# 2) Configuración de sing-box con dos redes.
Iniciar-Puente; $Ses.usuario = 'u'; $Ses.clave = 'c'; $Ajustes.discreto = $false; $Ajustes.torrentCel = $false
$c = (Config-PC 'celular') | ConvertFrom-Json; [IO.File]::WriteAllText('/tmp/c9q.json', (Config-PC 'celular'))
"salidas: " + (($c.outbounds | % { $_.tag + $(if ($_.bind_interface) { "[$($_.bind_interface)]" }) + $(if ($_.outbounds) { '(' + ($_.outbounds -join '|') + ' def ' + $_.default + ')' }) }) -join ' ')
"rutas: " + (($c.route.rules | ? { $_.action -eq 'route' -and $_.outbound -ne 'local' } | % { "$(if ($_.process_name) { 'procesos(' + @($_.process_name).Count + ')' } elseif ($_.protocol) { $_.protocol } else { "$($_.network)$(if ($_.port) { ':' + $_.port })" })→$($_.outbound)" }) -join ', ') + " | final $($c.route.final) | torrents rechazados: $(@($c.route.rules | ? { $_.protocol -eq 'bittorrent' -and $_.action -eq 'reject' }).Count)"
$Ajustes.torrentCel = $true; $c3 = (Config-PC 'celular') | ConvertFrom-Json; [IO.File]::WriteAllText('/tmp/c9r.json', (Config-PC 'celular'))
"torrents permitidos por el celular: " + (($c3.route.rules | ? { $_.action -eq 'route' -and ($_.protocol -eq 'bittorrent') } | % { "bittorrent→$($_.outbound)" }) -join ', ') + " | selector descarga: " + (($c3.outbounds | ? tag -eq 'descarga' | % { ($_.outbounds -join '|') + ' def ' + $_.default }))
$Ajustes.torrentCel = $false
$Ajustes.dosRedes = $false; $c2 = (Config-PC 'celular') | ConvertFrom-Json; [IO.File]::WriteAllText('/tmp/c9q-sin.json', (Config-PC 'celular'))
"dos redes apagadas: salidas $(($c2.outbounds | % tag) -join ' ') | torrents rechazados: $(@($c2.route.rules | ? { $_.protocol -eq 'bittorrent' -and $_.action -eq 'reject' }).Count) | iface='$($Red2.iface)'"
$Ajustes.dosRedes = $true; [void](Config-PC 'celular')
# 3) Decisión entre redes (se simulan las muestras y la API).
$script:borradas = New-Object Collections.ArrayList; $script:conexiones = '{"connections":[]}'
function Clash($m, $r) { if ($m -eq 'DELETE') { [void]$script:borradas.Add($r); return '' }; return $script:conexiones }
$script:sel = New-Object Collections.ArrayList
function Poner-Selector($s, $t) { if ($Red2.aplicado[$s] -ne $t) { [void]$script:sel.Add("$s=$t"); $Red2.aplicado[$s] = $t; if ($s -ne 'juego') { Mover-Conexiones $s $t } } }
function Iniciar-Hilo($a, $b) { return @{ asinc = @{ IsCompleted = $false }; ps = $null } }
$script:reap = 0; function Reaplicar { $script:reap++ }
function Llenar([string]$k, [double[]]$v) { $l = $Red2.muestras[$k]; $l.Clear(); $t = (Get-Date).AddSeconds(-3 * $v.Count); foreach ($x in $v) { $t = $t.AddSeconds(3); [void]$l.Add(@{ t = $t; v = $x }) } }
function Evaluar([int]$n) { for ($i = 0; $i -lt $n; $i++) { $Red2.evalT = [datetime]::MinValue; Revisar-Redes } }
$S.fase = 'conectado'; $Proc.modo = 'celular'; $Prio.partidaDesde = $null
$Ajustes.modoRedes = 'separar'
Llenar 'celular' @(60, 95, 70, 140, 65, 90, 75, 160, 70, 85); Llenar 'wifi' @(30, 32, 31, 35, 30, 33, 31, 34, 30, 32)
Evaluar 2; $a2 = "$($Red2.juego)/$($Red2.masivo)"; Evaluar 1
"Wi-Fi mejor: tras 2 evaluaciones $a2, tras 3 → juego $($Red2.juego), demás $($Red2.masivo) | selectores: $($script:sel -join ', ') | celular p95 $($Red2.metricas.celular.p95) jitter $($Red2.metricas.celular.jitter) · wifi p95 $($Red2.metricas.wifi.p95) jitter $($Red2.metricas.wifi.jitter)"
"evento: $($script:ev | ? { $_ -match 'El juego va por' } | select -Last 1)"
# Diferencia pequeña: no cambia (margen de 15 ms o 20 %).
Llenar 'celular' @(30, 29, 31, 30, 29, 30, 31, 30, 29, 30); Evaluar 4; "celular apenas mejor → sigue por $($Red2.juego)"
$Ajustes.torrentCel = $true
# 4) En partida: fija; si el Wi-Fi se cae, el juego pasa al celular y no vuelve hasta terminar.
$Prio.partidaDesde = Get-Date
Llenar 'celular' @(20, 20, 21, 20, 20, 21, 20, 20, 21, 20); Evaluar 4; "partida y celular mucho mejor → sigue por $($Red2.juego) (fija)"
Llenar 'wifi' @(30, 32, 31, 35, 30, 33, 31, -1, -1, -1); Evaluar 1
"Wi-Fi caído en partida → juego $($Red2.juego), demás $($Red2.masivo), torrents $($Red2.descarga), failover $($Red2.failover) | aviso: $($script:ev | ? { $_ -match 'se cayó en plena partida' } | select -Last 1)"
$Ajustes.torrentCel = $false; Evaluar 1; "Wi-Fi caído con torrents no permitidos por el celular → torrents $($Red2.descarga)"; $Ajustes.torrentCel = $true
Llenar 'wifi' @(30, 32, 31, 35, 30, 33, 31, 30, 31, 30); Evaluar 3; "Wi-Fi vuelve en la misma partida → juego sigue por $($Red2.juego), demás $($Red2.masivo), torrents $($Red2.descarga)"
# 5) Al terminar la partida se vuelve a elegir (el cambio por caída no cuenta los 10 min).
$Prio.partidaDesde = $null; Llenar 'celular' @(60, 95, 70, 140, 65, 90, 75, 160, 70, 85); Evaluar 3; "partida terminada (hubo cambio por caída: no espera 10 min) → juego $($Red2.juego), demás $($Red2.masivo)"
# 6) Límite de datos del celular alcanzado: lo demás pasa al Wi-Fi.
$E.limite = @{ dia = 1100; topeDia = 1024; mes = 0; topeMes = 0 }; Evaluar 1; "límite alcanzado → demás $($Red2.masivo)"; $E.limite = $null; Evaluar 1
# 7) Prioridad con redes separadas: no frena; con el juego por el celular enciende el Ahorro de datos.
$E.snap = @(@{ app = 'League of Legends.exe'; red = 'udp'; ip = '203.0.113.12'; puerto = '7100' }); $Prio.visto = Get-Date
Revisar-Prioridad; "juego por Wi-Fi, demás por celular → regulador activo: $([bool]$Prio.activoDesde) | ahorro adb: $($script:adb.Count)"
Terminar-Partida; $Red2.juego = 'celular'; $Red2.masivo = 'wifi'; $script:adb.Clear(); $script:ahorroCel = 'disabled'
"antes: puesto=$($Prio.ahorroPuesto) intento=$($Prio.ahorroIntento) falla=$($Prio.ahorroFalla) activa=$($Red2.activa) j=$($Red2.juego) m=$($Red2.masivo) partida=$($Prio.partidaDesde) juego=$($Prio.juego)"; Revisar-Prioridad; "juego por celular, demás por Wi-Fi → regulador activo: $([bool]$Prio.activoDesde) | ahorro: $script:ahorroCel | adb: $($script:adb -join ' ; ') | $($Prio.ahorro)"
Anotar-Partida; $f = @(Get-Content $ArchPartidas); "partidas.csv cabecera termina en: $(($f[0] -split ';' | select -Last 3) -join ';') | fila: $($f[-1])"
$Prio.visto = (Get-Date).AddSeconds(-30); $E.snap = @(); Revisar-Prioridad; "fin de partida → ahorro: $script:ahorroCel | resumen: $((Get-Content $ArchResumenPartidas -ErrorAction SilentlyContinue | select -Last 1))"
# 8) Un Wi-Fi que aparece con el celular ya conectado: se rehace la conexión (fuera de partida, una vez cada 5 min).
$Red2.iface = $null; $Red2.reconfT = [datetime]::MinValue; Revisar-Redes; Revisar-Redes; "Wi-Fi nuevo → reaplicar $script:reap vez"
$Red2.activa = $true; $Red2.juego = 'wifi'; $ep = Estado-Prioridad; "serie de la prioridad con dos redes: $(@($ep.serie).Count) muestras ($($ep.medido))"
Llenar 'wifi' @(33); $ep = Estado-Prioridad; "con una sola muestra: $(@($ep.serie).Count)"
"estado: " + ((Estado-Redes | ConvertTo-Json -Compress -Depth 4).Substring(0, 260))

# ===== 9t: descargas durante la partida =====
$Red2.iface = 'Wi-Fi'; $Red2.red = 'CASA-5G'; $Red2.tipo = 'Wi-Fi'; $Ajustes.torrentCel = $true; $Ajustes.prioridad = $true
Iniciar-Puente; $c9 = (Config-PC 'celular') | ConvertFrom-Json; [IO.File]::WriteAllText('/tmp/c9t.json', (Config-PC 'celular'))
"9t entradas: $(($c9.inbounds | % { "$($_.type)/$($_.tag)$(if ($_.listen_port) { ':' + $_.listen_port })" }) -join ' ') | primera regla: $(ConvertTo-Json $c9.route.rules[0] -Compress)"
"9t selectores: " + (($c9.outbounds | ? type -eq 'selector' | % { "$($_.tag)[$($_.outbounds -join '|')]" }) -join ' ') + " | wifi-regulado→$((($c9.outbounds | ? tag -eq 'wifi-regulado').server_port) -eq $Prio.puenteWifi.Puerto)"
# Partida con el juego por el Wi-Fi y lo demás por el celular; el celular falla 3 mediciones seguidas pero respondió hace menos de 30 s.
$Red2.activa = $true; $Red2.activaDesde = (Get-Date).AddMinutes(-5); $Red2.juego = 'wifi'; $Red2.masivo = 'celular'; $Red2.descarga = 'wifi'; $Red2.elegida = $true
$Red2.aplicado = @{ juego = 'wifi'; masivo = 'celular'; descarga = 'wifi-regulado' }; $Prio.partidaDesde = Get-Date; $script:sel.Clear()
Llenar 'wifi' @(180, 182, 181, 185, 180, 183, 181, 184, 180, 182); Llenar 'celular' @(230, 240, 231, 235, 233, 238, 231, -1, -1, -1)
Evaluar 1; "celular con 3 fallos pero respondió hace <30 s → demás $($Red2.masivo) (antes de 9t pasaban al Wi-Fi del juego)"
$l = $Red2.muestras.celular; foreach ($x in $l) { $x.t = $x.t.AddSeconds(-40) }; Evaluar 1
"celular 30 s sin responder → demás $($Red2.masivo) | selectores: $($script:sel -join ', ')"
# Al volver el celular, las conexiones de las demás apps que quedaron en el Wi-Fi se cortan (las del juego no).
$script:conexiones = '{"connections":[{"id":"s1","chains":["wifi-regulado","masivo"],"metadata":{"processPath":"C:\\Steam\\steam.exe"}},{"id":"j1","chains":["wifi","juego"],"metadata":{"processPath":"C:\\Riot\\League of Legends.exe"}},{"id":"t1","chains":["wifi-regulado","descarga"],"metadata":{"processPath":"C:\\q\\qbittorrent.exe"}},{"id":"c1","chains":["celular","masivo"],"metadata":{"processPath":"C:\\x\\brave.exe"}}]}'
Llenar 'celular' @(230, 240, 231, 235, 233, 238, 231, 236, 232, 234); $script:borradas.Clear(); Evaluar 1
"celular vuelve → demás $($Red2.masivo) | conexiones cortadas: $($script:borradas -join ', ') | aviso: $($script:ev | ? { $_ -match 'conexiones de' } | select -Last 1)"
# Regulación: juego y torrents por el Wi-Fi (comparten) → regulador del Wi-Fi con el ping del Wi-Fi; el del celular queda libre.
$E.snap = @(@{ app = 'League of Legends.exe'; red = 'udp'; ip = '203.0.113.12'; puerto = '7100' }); $Prio.visto = Get-Date; $Prio.juego = 'League of Legends.exe'; $Prio.nombre = 'League of Legends'
$Red2.capWifi = @{ d = 50000000; u = 2000000 }; $Ajustes.capacidad = @{ d = 1500000; u = 100000 }
Desactivar-Prioridad; Revisar-Prioridad
"juego+torrents por Wi-Fi → regulador $($Prio.redReg): Wi-Fi $($Prio.puenteWifi.Bajada.Tasa)/$($Prio.puenteWifi.Subida.Tasa) (50 % de 400 Mb/s) | celular $($Prio.puente.Bajada.Tasa)"
# Juego por el celular, lo demás y los torrents por el Wi-Fi → separadas: sin regulador, tope de descargas en partida (100 Mb/s).
$Red2.juego = 'celular'; $Red2.masivo = 'wifi'; $Red2.descarga = 'wifi'; Revisar-Prioridad
"juego por celular, descargas por Wi-Fi → regulador activo: $([bool]$Prio.activoDesde) | tope Wi-Fi: $($Prio.puenteWifi.Bajada.Tasa) B/s"
$Ajustes.topeDescargas = 0; Revisar-Prioridad; "tope 0 → $($Prio.puenteWifi.Bajada.Tasa)"; $Ajustes.topeDescargas = 100
$Prio.visto = (Get-Date).AddSeconds(-30); $E.snap = @(); Revisar-Prioridad; "partida terminada → tope Wi-Fi $($Prio.puenteWifi.Bajada.Tasa)"
"estado redes: tope=$((Estado-Redes).tope) activo=$((Estado-Redes).topeActivo)"

# ===== 9u: una red ocupada no está caída, y sin rebotes =====
$E.serieSal = New-Object Collections.ArrayList; $Prio.partidaDesde = Get-Date
$Red2.juego = 'wifi'; $Red2.masivo = 'celular'; $Red2.descarga = 'wifi'; $Red2.masT = $null; $Red2.desT = $null; $Red2.activaDesde = (Get-Date).AddMinutes(-5); $Red2.aplicado = @{ juego = 'wifi'; masivo = 'celular'; descarga = 'wifi-regulado' }
Llenar 'wifi' @(160, 162, 161, 165, 160, 163, 161, 164, 160, 162); Llenar 'celular' @(300, -1, -1, -1, -1, -1, -1, -1, -1, -1)
foreach ($x in $Red2.muestras.celular) { $x.t = $x.t.AddSeconds(-40) }
1..10 | % { [void]$E.serieSal.Add(@{ celular = @{ d = 1500000; u = 50000 }; wifi = @{ d = 20000; u = 5000 } }) }
Evaluar 1; "celular sin responder pero con una descarga activa por él → demás $($Red2.masivo) (antes rebotaba al Wi-Fi del juego)"
$E.serieSal.Clear(); 1..10 | % { [void]$E.serieSal.Add(@{ celular = @{ d = 0; u = 0 }; wifi = @{ d = 20000; u = 5000 } }) }
Evaluar 1; "celular sin responder y sin tráfico (caído de verdad) → demás $($Red2.masivo)"
Llenar 'celular' @(230, 240, 231, 235, 233, 238, 231, 236, 232, 234); Evaluar 1; "celular vuelve a los pocos segundos → demás sigue en $($Red2.masivo) (espera 2 min)"
$Red2.masT = (Get-Date).AddSeconds(-125); Evaluar 1; "pasados 2 min → demás $($Red2.masivo)"
# Velocidad del Wi-Fi recordada.
$Ajustes.capacidadWifi = @{ d = 50000000; u = 2000000 }; $Red2.capWifi = @{ d = 300000; u = 50000 }; $cw = Capacidad-Red 'wifi'; "capacidad del Wi-Fi recién arrancado: $($cw.d) B/s (la guardada)"
$Redes.lista[0].bajada = 60000000; $Red2.evalT = [datetime]::MinValue; $Red2.iface = 'Wi-Fi'; $S.fase = 'conectado'; Revisar-Redes; "nueva mayor velocidad vista se guarda: $($Ajustes.capacidadWifi.d)"

# ===== 9u: modo «la más rápida» (de fábrica): juego y descargas juntos por la red más rápida, con limitador =====
$Ajustes.modoRedes = 'rapida'; $Prio.partidaDesde = $null; Desactivar-Prioridad; $script:ev.Clear()
$Red2.juego = 'celular'; $Red2.masivo = 'celular'; $Red2.descarga = 'celular'; $Red2.elegida = $false; $Red2.masT = $null; $Red2.desT = $null
$Red2.activaDesde = (Get-Date).AddMinutes(-5); $Red2.aplicado = @{ juego = 'celular-directo'; masivo = 'celular'; descarga = 'celular' }
$Ajustes.capacidadWifi = @{ d = 50000000; u = 2000000 }; $Ajustes.capacidad = @{ d = 1500000; u = 100000 }
Llenar 'wifi' @(160, 162, 161, 165, 160, 163, 161, 164, 160, 162); Llenar 'celular' @(230, 240, 231, 235, 233, 238, 231, 236, 232, 234)
$E.serieSal.Clear(); $script:sel.Clear(); Evaluar 1
"rápida → juego $($Red2.juego), demás $($Red2.masivo), torrents $($Red2.descarga) | selectores: $($script:sel -join ', ')"
"evento: $($script:ev | ? { $_ -match 'van por' } | select -Last 1)"
# En partida: comparten el Wi-Fi → limitador del Wi-Fi según su retardo, con el tope de 100 Mb/s como máximo.
$E.snap = @(@{ app = 'League of Legends.exe'; red = 'udp'; ip = '203.0.113.12'; puerto = '7100' }); $Prio.visto = Get-Date; $Prio.juego = 'League of Legends.exe'; $Prio.nombre = 'League of Legends'
Revisar-Prioridad; Evaluar 1
"partida → limitador en $($Prio.redReg): bajada $($Prio.puenteWifi.Bajada.Tasa) B/s (50 % de 400 Mb/s = 25 MB/s, tope 100 Mb/s = 12,5 MB/s) | medición cada 1,5 s: $($Red2.rapido)"
# Steam satura el Wi-Fi y las mediciones fallan: con tráfico no es caída → no cambia de red en plena partida.
Llenar 'wifi' @(160, 162, 161, 165, 160, 163, 161, -1, -1, -1); 1..10 | % { [void]$E.serieSal.Add(@{ celular = @{ d = 0; u = 0 }; wifi = @{ d = 12000000; u = 50000 } }) }
Evaluar 1; "Wi-Fi saturado en partida → juego $($Red2.juego), failover $($Red2.failover)"
# Fuera de partida, el Wi-Fi caído de verdad (sin respuesta 30 s y sin tráfico) → todo al celular.
$Prio.partidaDesde = $null; $E.snap = @(); $Prio.juego = $null; Desactivar-Prioridad; $E.serieSal.Clear(); 1..10 | % { [void]$E.serieSal.Add(@{ celular = @{ d = 0; u = 0 }; wifi = @{ d = 0; u = 0 } }) }
Llenar 'wifi' @(-1, -1, -1, -1, -1, -1, -1, -1, -1, -1); $Red2.masT = $null; $Red2.desT = $null; Evaluar 1
"Wi-Fi caído → juego $($Red2.juego), demás $($Red2.masivo), torrents $($Red2.descarga)"
Llenar 'wifi' @(160, 162, 161, 165, 160, 163, 161, 164, 160, 162); Evaluar 1; "Wi-Fi vuelve enseguida → sigue en $($Red2.juego) (espera 2 min)"
$Red2.cambioT = (Get-Date).AddSeconds(-130); $Red2.masT = (Get-Date).AddSeconds(-130); $Red2.desT = (Get-Date).AddSeconds(-130); Evaluar 1
"pasados 2 min → juego $($Red2.juego), demás $($Red2.masivo), torrents $($Red2.descarga)"
Parar-Puente
