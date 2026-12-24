# Revisión 10w: lo que cortaba el internet de un programa o de todo el PC. Usa las funciones reales; Windows va simulado y las
# listas del túnel se prueban con sing-box de verdad, pasando tráfico.
$env:ProgramData = "/home/claude/prueba/pd10w"; $kit = '/home/claude/kit/TetherLibre'; $R = '/home/claude/prueba/r10w'
Remove-Item -Recurse -Force $env:ProgramData, $R -ErrorAction SilentlyContinue
$src = Get-Content "$kit/scripts/servidor.ps1" -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'$R'"))
$ast = [Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
$astP = [Management.Automation.Language.Parser]::ParseFile("$kit/scripts/modulos/prioridad.ps1", [ref]$null, [ref]$null)
$astT = [Management.Automation.Language.Parser]::ParseFile("$kit/scripts/modulos/torrents.ps1", [ref]$null, [ref]$null)
foreach ($a in @($ast, $astP, $astT)) { foreach ($f in $a.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo, $DirLog, $DirDiag | Out-Null
$script:fallas = 0; function Ver([string]$n, $ok, $det = '') { if ($ok) { "OK    $n" } else { $script:fallas++; "FALLA $n | $det" } }
$script:ev = New-Object Collections.ArrayList; function Evento($t, $m) { [void]$script:ev.Add("${t}: $m") }
$Ajustes = Ajustes-Fabrica; $Redes = [hashtable]::Synchronized(@{ lista = @() }); $ProcesosJuego = @{ 'cs2.exe' = 'Counter-Strike 2' }; $Modulos['prioridad'] = @{ nombre = 'prioridad' }; Asegurar-Dia
$PuertoCanal = 1; $Ses.usuario = 'u'; $Ses.clave = 'c'; $Ses.api = 'k'
$wifi = [pscustomobject]@{ nombre = 'Wi-Fi'; tipo = 'Wi-Fi'; red = 'Casa'; ipv4 = @('192.168.1.5/24'); puerta = @('192.168.1.1'); conectividad = 'Internet'; bajada = 0; subida = 0 }
$iniciarPC = ${function:Iniciar-PC}; $detenerPC = ${function:Detener-PC}; $clashReal = ${function:Clash}; $reaplicarReal = ${function:Reaplicar}
$script:orden = @()
function Iniciar-PC([string]$m) { $script:orden += "abre:$m"; $Proc.pc = [pscustomobject]@{ HasExited = $false; Id = 0 }; $Proc.modo = $m; $Proc.inicioPc = Get-Date; $E.apiLista = $false; $E.apiFallos = 0; $E.apiVista = $false }
function Detener-PC { if ($Proc.pc) { $script:orden += "cierra:$($Proc.modo)" }; $Proc.pc = $null; $Proc.modo = $null }
function Verificar-Paquete($k) { $true }; function Ultimas($a, $n = 4) { 'WARN' }; $script:red = 'Casa'; function Red-Actual { $script:red }

"--- 1. Una consulta lenta a sing-box no cierra el túnel; sing-box trabado sí"
Iniciar-PC 'monitor'; $Proc.inicioPc = (Get-Date).AddHours(-3); $script:lento = $false; $script:orden = @()
function Clash($m, $r) { if ($script:lento -and ($r -ne '/version' -or 'enorme' -ne $script:lento)) { throw 'tiempo agotado' }; '{"connections":[],"uploadTotal":0,"downloadTotal":0}' }
Medir; Monitor; $script:lento = $true; Medir; Monitor
Ver 'un fallo suelto en un túnel de 3 h no lo cierra' ($script:orden.Count -eq 0 -and $Proc.pc) ($script:orden -join ' ')
$script:lento = $false; $E.apiProx = [datetime]::MinValue; Medir
Ver 'al responder, la cuenta vuelve a cero' ($E.apiFallos -eq 0 -and $E.apiLista) $E.apiFallos
$script:lento = 'enorme'; foreach ($i in 1..30) { $E.apiProx = [datetime]::MinValue; Medir; Monitor }
Ver 'si solo falla la lista de conexiones (enorme) y sing-box contesta, no se cierra' ($script:orden.Count -eq 0) ($script:orden -join ' ')
$script:lento = $false; $E.apiProx = [datetime]::MinValue; Medir
$script:lento = $true; $script:ev.Clear(); foreach ($i in 1..9) { $E.apiProx = [datetime]::MinValue; Medir; Monitor }
Ver 'con 9 fallos seguidos sigue esperando' ($script:orden.Count -eq 0) ($script:orden -join ' ')
$E.apiProx = [datetime]::MinValue; Medir; Monitor
Ver 'con 10 seguidos lo cierra y dice que dejó de responder' (($script:orden -join ' ') -eq 'cierra:monitor' -and ($script:ev -join '|') -like '*dejó de responder*') "$($script:orden -join ' ') $($script:ev -join '|')"

Iniciar-PC 'celular'; $S.quiere = $true; $S.fase = 'conectado'; $S.proxInfo = (Get-Date).AddHours(1); $Proc.cel = [pscustomobject]@{ HasExited = $false }; function Bloquear-AnclajeWindows { }; $script:orden = @()
foreach ($i in 1..10) { $E.apiProx = [datetime]::MinValue; Medir; Paso }
Ver 'con el celular, sing-box trabado se reinicia solo (antes: el PC sin internet sin fin)' (($script:orden -join ' ') -eq 'cierra:celular abre:celular' -and $S.fase -eq 'iniciando') "$($script:orden -join ' ') $($S.fase)"
Detener-PC; $S.quiere = $false; $S.fase = 'detenido'

"--- 2 y 6. Cambiar de red no reinicia el monitoreo, y el túnel no toma IPv6"
$E.monitorEspera = [datetime]::MinValue; $script:lento = $false; Monitor; $Proc.inicioPc = (Get-Date).AddMinutes(-5); Medir; $script:orden = @()
foreach ($x in 'Red no identificada', 'Sin red', 'Oficina', 'Casa') { $script:red = $x; Monitor }
Ver 'cuatro cambios de red: ningún reinicio' ($script:orden.Count -eq 0) ($script:orden -join ' ')
$cm = Config-PC 'monitor' | ConvertFrom-Json
Ver 'el túnel de monitoreo solo toma IPv4 y sigue la red solo' ((@($cm.inbounds[0].address) -join ',') -eq '172.19.0.1/30' -and $cm.route.auto_detect_interface) ''

"--- 4 y 5. Bloqueos, límites y juegos no reinician el túnel"
$script:reap = 0; function Reaplicar { $script:reap++ }; $script:orden = @()
Aplicar-Reglas @{ reglas = @(@{ activa = $true; id = 'x'; nombre = 'TetherLibre · bloquear 9.9.9.9 (salida)' }) }
Ver 'las IP bloqueadas que llegan tras abrir el túnel van a la lista, sin reiniciar' ($script:reap -eq 0 -and $script:orden.Count -eq 0 -and [IO.File]::ReadAllText((Ruta-Lista 'bloqueos')) -like '*9.9.9.9/32*') ''
$null = Accion @{ accion = 'bloquear-dominio'; dominio = 'malo.example' }; $null = Accion @{ accion = 'marcar-juego'; app = 'mijuego.exe' }
$Ajustes.limitesApp['discord.exe'] = 1.0; $Datos.dia.appsCel['discord.exe'] = @{ u = 1MB; d = 1MB }; function Alerta { }; $E.limT = $null; Revisar-Limites
Ver 'dominio, juego y límite: a sus listas, sin reiniciar' ($script:reap -eq 0 -and $script:orden.Count -eq 0 -and [IO.File]::ReadAllText((Ruta-Lista 'bloqueos')) -like '*malo.example*' -and
    [IO.File]::ReadAllText((Ruta-Lista 'juegos')) -match 'cs2\.exe.*mijuego\.exe' -and [IO.File]::ReadAllText((Ruta-Lista 'sin-celular')) -like '*discord.exe*') ''
$script:cort = New-Object Collections.ArrayList; function Clash($m, $r) { [void]$script:cort.Add($r) }
$Proc.modo = 'celular'; $E.listasT = (Get-Date).AddSeconds(-2)
$E.snap = @([ordered]@{ id = 'a'; app = 'x.exe'; host = 'www.malo.example'; ip = '1.1.1.1'; salida = 'wifi' }, [ordered]@{ id = 'b'; app = 'discord.exe'; host = 'h'; ip = '2.2.2.2'; salida = 'celular'; visto = $true },
    [ordered]@{ id = 'c'; app = 'discord.exe'; host = 'h'; ip = '2.2.2.2'; salida = 'wifi' }, [ordered]@{ id = 'd'; app = 'chrome.exe'; host = 'bien.example'; ip = '3.3.3.3'; salida = 'celular' })
Cortar-Bloqueadas
Ver 'se cierra solo lo recién bloqueado (no lo del mismo programa por el Wi-Fi ni lo demás)' (($script:cort -join ' ') -eq '/connections/a /connections/b') ($script:cort -join ' ')
$E.snap = @($E.snap | Where-Object { $_.id -in 'a', 'c', 'd' }); $E.listasT = (Get-Date).AddSeconds(-7); Cortar-Bloqueadas
Ver 'si la lista funcionó no se reinicia nada' ($script:reap -eq 0 -and $null -eq $E.listasT) ''
function Vieja([int]$s) { [ordered]@{ id = 'e'; app = 'discord.exe'; host = 'h'; ip = '2.2.2.2'; salida = 'celular'; visto = $true; inicio = (Get-Date).AddSeconds(-$s).ToString('o') } }
$E.snap = @(Vieja 60); $E.listasT = (Get-Date).AddSeconds(-7); $script:cort.Clear(); Cortar-Bloqueadas
Ver 'una conexión vieja que faltaba cerrar se cierra, sin rehacer el túnel' ($script:reap -eq 0 -and $script:cort.Count -eq 1) "$script:reap $($script:cort -join ' ')"
$E.snap = @(Vieja 1); $E.listasT = (Get-Date).AddSeconds(-7); Cortar-Bloqueadas
Ver 'si una nueva sigue entrando, sing-box no tomó la lista: ahí sí se rehace el túnel' ($script:reap -eq 1) $script:reap
$Ajustes.limitesApp['discord.exe'] = 500.0; $E.limT = $null; Revisar-Limites
Ver 'subir el límite por encima de lo usado desbloquea el programa' ([IO.File]::ReadAllText((Ruta-Lista 'sin-celular')) -notlike '*discord*') ''
[void](Sumar $Datos.dia.apps 'qbittorrent.exe' 1 1); $E.limT = $null; Revisar-Limites
Ver 'un programa de torrents abierto después del túnel entra solo a su lista' ([IO.File]::ReadAllText((Ruta-Lista 'torrents')) -like '*qbittorrent.exe*') ''
$f = Ruta-Lista 'bloqueos'; Remove-Item $f; [void](New-Item -ItemType Directory $f); $Ajustes.dominiosBloq = @('otro.example'); Aplicar-Listas; Remove-Item $f; $E.limT = $null; Revisar-Limites
Ver 'una lista que no se pudo escribir se reintenta sola' ([IO.File]::ReadAllText($f) -like '*otro.example*') ''
Set-Item function:Reaplicar $reaplicarReal; $script:orden = @(); $Prio.partidaDesde = Get-Date; $S.fase = 'conectado'; $E.redAppsPend = $false; Reaplicar
Ver 'en plena partida nada rehace el túnel' ($script:orden.Count -eq 0 -and $E.redAppsPend) ($script:orden -join ' ')
$Prio.partidaDesde = $null; $S.quiere = $true; $S.proxInfo = (Get-Date).AddHours(1); $E.apiFallos = 0; Paso
Ver 'y al terminar se aplica' (($script:orden -join ' ') -like '*abre:celular*' -and -not $E.redAppsPend) ($script:orden -join ' ')
$S.quiere = $false; $S.fase = 'detenido'; $Ajustes.limitesApp['discord.exe'] = 1.0; $E.limT = $null; $Proc.modo = 'celular'; $Proc.pc = 1; Revisar-Limites
$E.snap = @(); Set-Item function:Reaplicar $reaplicarReal; Set-Item function:Clash $clashReal

"--- 3 y 7. Con dos redes: el DNS sigue a la red viva y lo bloqueado en el celular sale por el Wi-Fi"
$Redes.lista = @($wifi); $c2 = Config-PC 'celular' | ConvertFrom-Json
Ver 'el DNS sale por un selector que puede pasar al Wi-Fi' ($c2.dns.servers[0].detour -eq 'dns' -and (@(@($c2.outbounds | Where-Object { $_.tag -eq 'dns' }).outbounds) -join ',') -eq 'celular-directo,wifi') $c2.dns.servers[0].detour
$rs = @($c2.route.rules); $sc = @($rs | Where-Object { $_.rule_set -eq 'sin-celular' })[0]
Ver 'con Wi-Fi, un programa en su límite sale por el Wi-Fi' ($sc.action -eq 'route' -and $sc.outbound -like 'wifi*') ($sc | ConvertTo-Json -Compress)
Ver 'el modo discreto también' (@($rs | Where-Object { $_.domain_suffix -contains 'windowsupdate.com' })[0].outbound -like 'wifi*') ''
Ver 'los bloqueos van antes que todo reparto' ([array]::IndexOf(@($rs | ForEach-Object { "$($_.rule_set)" }), 'bloqueos') -lt [array]::IndexOf(@($rs | ForEach-Object { "$($_.rule_set)" }), 'sin-celular')) ''
[IO.File]::WriteAllText('/tmp/c10w_2.json', (Config-PC 'celular')); $o = & sing-box check -c /tmp/c10w_2.json 2>&1; Ver 'sing-box acepta la configuración con dos redes' ($LASTEXITCODE -eq 0) ($o -join ' ')
$Redes.lista = @(); $Ajustes.torrentCel = $false; $c1 = Config-PC 'celular' | ConvertFrom-Json
Ver 'sin segunda red se sigue rechazando' (@($c1.route.rules | Where-Object { $_.rule_set -eq 'sin-celular' })[0].action -eq 'reject') ''
[IO.File]::WriteAllText('/tmp/c10w_1.json', (Config-PC 'celular')); $o = & sing-box check -c /tmp/c10w_1.json 2>&1; Ver 'sing-box acepta la configuración con una red' ($LASTEXITCODE -eq 0) ($o -join ' ')

"--- 4 (con tráfico). La configuración real de monitoreo navega y toma los bloqueos en caliente"
$web = New-Object Net.HttpListener; $l = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $l.Start(); $pw = $l.LocalEndpoint.Port; $l.Stop()
$l = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $l.Start(); $px = $l.LocalEndpoint.Port; $l.Stop()
$l = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $l.Start(); $PuertoApi = $l.LocalEndpoint.Port; $l.Stop()
$srv = Start-ThreadJob { param($p) $s = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, $p); $s.Start()
    while ($true) { while (-not $s.Pending()) { Start-Sleep -Milliseconds 20 }; $c = $s.AcceptTcpClient(); $st = $c.GetStream(); $b = New-Object byte[] 4096; [void]$st.Read($b, 0, 4096); $r = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nContent-Length: 2`r`nConnection: close`r`n`r`nok"); $st.Write($r, 0, $r.Length); $c.Close() } } -ArgumentList $pw
$Ajustes.dominiosBloq = @(); $E.ipsBloq = @(); $Proc.pc = 1; $cfg = Config-PC 'monitor' | ConvertFrom-Json
$cfg.inbounds = @(@{ type = 'mixed'; tag = 'entrada'; listen = '127.0.0.1'; listen_port = $px }) + @($cfg.inbounds | Where-Object { $_.type -ne 'tun' }); $cfg.route.auto_detect_interface = $false
[IO.File]::WriteAllText('/tmp/c10w_t.json', (ConvertTo-Json $cfg -Depth 12)); $sb = Start-Process sing-box -ArgumentList 'run -c /tmp/c10w_t.json' -PassThru -RedirectStandardError /tmp/c10w_t.err
function Navega { (& curl -s -m 4 -o /dev/null -w '%{http_code}' --noproxy '' -x "http://127.0.0.1:$px" "http://127.0.0.1:$pw/") }
Start-Sleep 2; try {
    $n1 = Navega; $E.ipsBloq = @('127.0.0.1'); Aplicar-Listas; Start-Sleep -Milliseconds 700; $n2 = Navega; $E.ipsBloq = @(); Aplicar-Listas; Start-Sleep -Milliseconds 700; $n3 = Navega
    Ver 'navega, el bloqueo entra y sale sin reiniciar sing-box' ($n1 -eq '200' -and $n2 -ne '200' -and $n3 -eq '200' -and -not $sb.HasExited) "$n1 $n2 $n3 $(Get-Content /tmp/c10w_t.err -Raw)"
} finally { Stop-Process -Id $sb.Id -Force -ErrorAction SilentlyContinue; Stop-Job $srv; Remove-Job $srv -Force }

"--- 8. Al caerse una red se cierran también las conexiones chicas y las del juego"
$t0 = [DateTime]::UtcNow.AddMinutes(-5).ToString('o')
$script:cn = @(@{ id = 'chat'; chains = @('wifi', 'masivo'); start = $t0; download = 40000; metadata = @{ processPath = 'C:\w.exe' } }, @{ id = 'juego'; chains = @('wifi', 'juego'); start = $t0; download = 9e8; metadata = @{ processPath = 'C:\cs2.exe' } },
    @{ id = 'grande'; chains = @('wifi', 'masivo'); start = $t0; download = 9e8; metadata = @{ processPath = 'C:\c.exe' } }, @{ id = 'viva'; chains = @('celular', 'masivo'); start = $t0; download = 9e8; metadata = @{ processPath = 'C:\c.exe' } })
function Clash($m, $r) { if ($m -eq 'GET') { ConvertTo-Json @{ connections = $script:cn } -Depth 6 } else { [void]$script:cort.Add($r) } }
$script:cort.Clear(); Mover-Conexiones 'masivo' 'celular' $true; Mover-Conexiones 'juego' 'celular-directo' $true
Ver 'red caída: se cierran las tres que iban por ella' ((($script:cort | Sort-Object) -join ' ') -eq '/connections/chat /connections/grande /connections/juego') ($script:cort -join ' ')
$script:cort.Clear(); Mover-Conexiones 'masivo' 'celular'
Ver 'cambio sin caída: solo la descarga grande, como antes' (($script:cort -join ' ') -eq '/connections/grande') ($script:cort -join ' ')

"--- 14. Un Wi-Fi sin internet que nunca respondió no recibe el tráfico"
$script:pone = @(); function Poner-Selector([string]$s, [string]$t, [bool]$m = $true, [bool]$c = $false) { $script:pone += "$s=$t/$c"; $Red2.aplicado[$s] = $t }
function Cargar-Puente { $true }; function Iniciar-Hilo { @{ asinc = @{ IsCompleted = $false } } }; function Unir-Grupo { }; function Revisar-Saturacion { }
function Repartir([string]$con, [bool]$ping = $true, [bool]$celMuerto = $false, [int]$hace = 0) {
    $w = $wifi.PSObject.Copy(); $w.conectividad = $con; $Redes.lista = @($w); $S.fase = 'conectado'; $Proc.modo = 'celular'; $Red2.iface = 'Wi-Fi'; $Red2.respondiowifi = $false; $Red2.activa = $hace -gt 0; $Red2.activaDesde = (Get-Date).AddSeconds(-$hace); $Red2.respondiowifi = $ping -and $hace -gt 0; $Red2.respondiocelular = $true; $Red2.masT = $null
    if ($hace -and -not $celMuerto) { $Red2.masivo = 'wifi'; $Red2.juego = 'wifi'; $Red2.descarga = 'wifi'; $Red2.aplicado = @{ dns = 'celular-directo'; juego = 'wifi'; masivo = 'wifi'; descarga = 'wifi' } }
    else { $Red2.masivo = 'celular'; $Red2.juego = 'celular'; $Red2.descarga = 'celular'; $Red2.aplicado = @{ dns = 'celular-directo'; juego = 'celular-directo'; masivo = 'celular'; descarga = 'celular' } }; $Red2.tagWifiM = 'wifi'; $Red2.evalT = [datetime]::MinValue; $Red2.reconfT = Get-Date; $Prio.partidaDesde = $null
    foreach ($k in 'celular', 'wifi') { $Red2.muestras[$k] = New-Object Collections.ArrayList; foreach ($i in 90..1) { [void]$Red2.muestras[$k].Add(@{ t = [DateTime]::Now.AddSeconds(-$i); d = '1.1.1.1'; v = $(if (($k -eq 'wifi' -and -not $celMuerto -and ($con -ne 'Internet' -or $hace) -and ($i -lt 50 -or -not $ping -or -not $hace)) -or ($k -eq 'celular' -and $celMuerto -and $i -lt 50)) { -1.0 } else { 40.0 }) }) } }
    $script:pone = @(); Revisar-Redes; $Red2.masivo }
$Ajustes.modoRedes = 'rapida'; $Ajustes.juegoCelular = $false; $Ajustes.torrentCel = $true
$r1 = Repartir 'Solo red local'; Ver 'router sin internet: las demás apps se quedan en el celular' ($r1 -eq 'celular') "$r1 $($Red2.error)"
$r2 = Repartir 'Internet'; Ver 'Wi-Fi con internet: pasan al Wi-Fi, como antes' ($r2 -eq 'wifi') "$r2 $($Red2.error)"
$r3 = Repartir 'Internet' $true $false 90; Ver 'Wi-Fi que respondía y se cayó: se cambia y se cierran sus conexiones' ($r3 -eq 'celular' -and $script:pone -contains 'masivo=celular/True') ($script:pone -join ' ')
$r4 = Repartir 'Internet' $false $false 90; Ver 'Wi-Fi que nunca respondió ping (lo filtra): no se cierra nada de lo abierto' (-not @($script:pone | Where-Object { $_ -like '*/True' }).Count) ($script:pone -join ' ')
$r5 = Repartir 'Internet' $true $true 90; Ver 'celular sin datos: los nombres pasan al Wi-Fi' ($script:pone -contains 'dns=wifi/False') ($script:pone -join ' ')

"--- 12. Un UDP que sing-box confunde con BitTorrent no vuelve torrent al programa"
$x = Sumar $Datos.dia.conv 'udp|1.2.3.4|51820' 1 1; $x.p = 'bittorrent'; $x.apps = @('vpn.exe'); $x = Sumar $Datos.dia.conv 'tcp|1.2.3.5|6881' 1 1; $x.p = 'bittorrent'; $x.apps = @('raro.exe')
Ver 'por UDP no, por TCP sí' (@(Programas-Torrent) -contains 'raro.exe' -and @(Programas-Torrent) -notcontains 'vpn.exe') ((Programas-Torrent) -join ',')
Ver 'el rechazo por protocolo es solo TCP' (@($c1.route.rules | Where-Object { $_.protocol -eq 'bittorrent' -and $_.action -eq 'reject' })[0].network -eq 'tcp') ''

"--- 13. Al cerrar no quedan bloqueos «hasta mañana», y al desinstalar ninguno"
$Modulos.Clear(); $ModuloCargando = 'torrents'; . "$kit/scripts/modulos/torrents.ps1"; $ModuloCargando = ''
$script:quit = @(); function Get-NetFirewallRule { param($Group, $ErrorAction) [pscustomobject]@{ Name = 'TetherLibreT-tope-sal-1' }; [pscustomobject]@{ Name = 'TetherLibreT-lan-sal-1' } }; function Remove-NetFirewallRule { param($Name, $ErrorAction) $script:quit += $Name }
$Ajustes.torrent.limite = 5; $E.relanzar = $false; & $Modulos['torrents'].parar
Ver 'quita solo las del límite diario' (($script:quit -join ',') -eq 'TetherLibreT-tope-sal-1') ($script:quit -join ',')
$nsi = Get-Content "$kit/instalador/TetherLibre.nsi" -Raw
Ver 'el desinstalador quita los dos grupos' ($nsi -match "Remove-NetFirewallRule -Group 'TetherLibre','TetherLibre torrents'") ''

"--- 11. Tras una caída se retoman los datos del celular; tras cerrar a propósito, no"
$S.quiere = $true; Guardar-Reinicio; $S.quiere = $false; Leer-Reinicio
Ver 'el motor que vuelve retoma el celular' ($S.quiere) ''
Ver 'el bucle lo guarda cada 15 s y el cierre pedido lo borra' ($src -match 'if \(\$S\.quiere -or \$E\.quiereGuardado\) \{ try \{ Guardar-Reinicio' -and $src -match 'if \(\$E\.salir -and -not \$E\.relanzar\) \{ try \{ Escribir-Texto') ''
$cs = Get-Content "$kit/ventana/TetherLibre.cs" -Raw; $em = $cs.Substring($cs.IndexOf('async void EsperarMotor('), 2600)
Ver 'la ventana reabre el motor con la tarea y no deja de esperar' ($em -match 'while \(!saliendo\)' -and $em -match 'relanzos < 10' -and $em -match 'LanzarPorTarea\(\)') ''

"--- 9. Regulador: abrir una página con muchas descargas"
$ini = $src.IndexOf('$CodigoPuente = @'''); $fin = $src.IndexOf("`n'@", $ini) + 3; . ([scriptblock]::Create($src.Substring($ini, $fin - $ini))); Add-Type -TypeDefinition $CodigoPuente -Language CSharp
$ec = Start-ThreadJob { param($q) $s = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $s.Start(); $q.p = $s.LocalEndpoint.Port
    Add-Type -TypeDefinition 'using System.Net.Sockets; using System.Threading.Tasks; public static class SrvTL { public static async Task A(TcpClient c) { try { var s = c.GetStream(); var b = new byte[1]; while (await s.ReadAsync(b, 0, 1) > 0) { int n = b[0] == 1 ? 50000000 : 6000; var d = new byte[16384]; while (n > 0) { int k = System.Math.Min(n, d.Length); await s.WriteAsync(d, 0, k); n -= k; } } } catch { } } }'
    while ($true) { while (-not $s.Pending()) { Start-Sleep -Milliseconds 5 }; $null = [SrvTL]::A($s.AcceptTcpClient()) } } -ArgumentList ($q = [hashtable]::Synchronized(@{}))
while (-not $q.p) { Start-Sleep -Milliseconds 50 }
$pu = New-Object TetherLibre.Puente ([int]$q.p); $pu.Bajada.Tasa = 500000; $pu.Subida.Tasa = 64000; $desc = @()
foreach ($i in 1..60) { $c = New-Object Net.Sockets.TcpClient('127.0.0.1', $pu.Puerto); $c.GetStream().WriteByte(1); $desc += $c }
Start-Sleep 11; $sw = [Diagnostics.Stopwatch]::StartNew(); $c = New-Object Net.Sockets.TcpClient('127.0.0.1', $pu.Puerto); $c.ReceiveTimeout = 20000; $st = $c.GetStream(); $b = New-Object byte[] 6000
try { foreach ($v in 1..5) { $st.WriteByte(2); $n = 0; while ($n -lt 6000) { $n += $st.Read($b, 0, 6000 - $n) } }; $seg = $sw.Elapsed.TotalSeconds } catch { $seg = 99 }
Ver 'página de 5 idas y vueltas con 60 descargas: menos de 2 s (antes, unos 9 s)' ($seg -lt 2) "$([math]::Round($seg, 1)) s"
$pu.Bajada.Tasa = 125000; Start-Sleep 2; $t0 = $pu.Bajados; $sw.Restart(); $cortas = @(); while ($sw.Elapsed.TotalSeconds -lt 10) { foreach ($i in 1..2) { $c = New-Object Net.Sockets.TcpClient('127.0.0.1', $pu.Puerto); foreach ($v in 1..10) { $c.GetStream().WriteByte(2) }; $cortas += $c }; Start-Sleep -Milliseconds 400 }
$kbs = ($pu.Bajados - $t0) / 1024 / $sw.Elapsed.TotalSeconds
Ver 'con 5 conexiones cortas por segundo el total no pasa del límite (122 KB/s) por más de un tercio' ($kbs -lt 163) "$([math]::Round($kbs)) KB/s"
foreach ($c in $cortas) { $c.Close() }
$pu.Detener(); foreach ($c in $desc) { $c.Close() }; Stop-Job $ec; Remove-Job $ec -Force
"FALLAS: $script:fallas"
