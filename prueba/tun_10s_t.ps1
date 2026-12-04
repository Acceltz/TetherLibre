# 10s: error 654 del adaptador (limpieza de Wintun, reintento corto, aviso de «Reiniciar») y gráfica sin datos viejos.
$env:ProgramData = "/home/claude/prueba/pd10s"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Remove-Item -Recurse -Force /home/claude/prueba/off10s -ErrorAction SilentlyContinue
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/off10s/raiz'"))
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

"--- A. Error 654: primero se limpian los adaptadores viejos"
$e654 = 'FATAL[0015] start service: configure tun interface: El controlador no se cargó porque aún existe en memoria una versión anterior del controlador.'
$script:quitar = New-Object Collections.ArrayList
function Get-PnpDevice { param($Class, $ErrorAction)
    @([pscustomobject]@{ FriendlyName = 'TetherLibre'; Description = 'sing-tun Tunnel'; InstanceId = 'SWD\WINTUN\{AAA}'; HardwareID = @('Wintun'); Present = $true; Status = 'Error' },
      [pscustomobject]@{ FriendlyName = 'Otro VPN'; Description = 'WireGuard Tunnel'; InstanceId = 'SWD\WINTUN\{BBB}'; HardwareID = @('Wintun'); Present = $true; Status = 'OK' },
      [pscustomobject]@{ FriendlyName = 'Viejo'; Description = 'x'; InstanceId = 'SWD\WINTUN\{CCC}'; HardwareID = @('Wintun'); Present = $false; Status = 'Unknown' },
      [pscustomobject]@{ FriendlyName = 'Wi-Fi'; Description = 'Tarjeta'; InstanceId = 'PCI\VEN_0000'; HardwareID = @('PCI\VEN_0000'); Present = $true; Status = 'OK' }) }
function Ejecutar($exe, $a, $ms) { [void]$script:quitar.Add($a[1]); @{ codigo = 0; texto = '' } }
function Get-ItemProperty { param($Path, $Name, $ErrorAction) [pscustomobject]@{ HiberbootEnabled = 1 } }
$E.wintunLimpio = $false; $E.bloqueoTun = [datetime]::MinValue; $script:ev.Clear()
$r = Revisar-Tun $e654
Ver 'quita el adaptador de TetherLibre y el colgado, no el de otro programa activo ni el Wi-Fi' ((($script:quitar | Sort-Object) -join ',') -eq 'SWD\WINTUN\{AAA},SWD\WINTUN\{CCC}') ($script:quitar -join ',')
Ver 'y reintenta en unos segundos, no en 3 minutos' ($r -and ($E.bloqueoTun - (Get-Date)).TotalSeconds -le 16 -and ($E.bloqueoTun - (Get-Date)).TotalSeconds -gt 10 -and $E.tunMsg -like '*se quitó*') $E.tunMsg
Ver 'el diagnóstico trae los adaptadores del túnel' (@($E.wintun | Where-Object { $_ -like '*presente:*' }).Count -eq 3 -and ($E.wintun -join '|') -like '*Otro VPN*') ($E.wintun -join ' / ')
Ver 'anota cuántos quitó' (($script:ev -join '|') -like '*quitados 2*') ($script:ev -join '|')
$script:quitar.Clear(); $r = Revisar-Tun $e654
Ver 'si vuelve a fallar no limpia otra vez: espera 3 min' ($r -and $script:quitar.Count -eq 0 -and ($E.bloqueoTun - (Get-Date)).TotalSeconds -gt 170) "$($script:quitar.Count)"
Ver 'con el inicio rápido pide «Reiniciar» y explica por qué «Apagar» no sirve' ($E.tunMsg -like '*«Reiniciar»*«Apagar» no sirve*inicio rápido*') $E.tunMsg
function Get-ItemProperty { param($Path, $Name, $ErrorAction) [pscustomobject]@{ HiberbootEnabled = 0 } }
$r = Revisar-Tun $e654
Ver 'sin el inicio rápido basta con «Reinicia Windows»' ($E.tunMsg -like '*Reinicia Windows.*' -and $E.tunMsg -notlike '*Apagar*') $E.tunMsg
Tun-Funciona
Ver 'cuando el adaptador funciona, la limpieza vuelve a estar disponible' (-not $E.wintunLimpio) ''
function Ejecutar($exe, $a, $ms) { [void]$script:quitar.Add($a[1]); @{ codigo = 1; texto = 'acceso denegado' } }
$script:quitar.Clear(); $r = Revisar-Tun $e654
Ver 'si no pudo quitar nada, espera 3 min (no reintenta en vano)' ($r -and ($E.bloqueoTun - (Get-Date)).TotalSeconds -gt 170 -and $script:quitar.Count -eq 2) "$($script:quitar.Count)"
Remove-Item function:Get-PnpDevice; Tun-Funciona; $r = Revisar-Tun $e654
Ver 'sin Get-PnpDevice (no es Windows) no falla' ($r -and ($E.bloqueoTun - (Get-Date)).TotalSeconds -gt 170) ''
$E.tunFallos = 2; $r = Revisar-Tun 'WARN x | inbound/tun[tun-entrada]: open interface take too much time to finish!'
Ver 'tres arranques lentos también piden reiniciar' ($r -and $E.tunMsg -like '*3 intentos seguidos*Reinicia Windows*') $E.tunMsg

"--- B. Sin túnel: la gráfica sigue con los contadores de Windows"
function Nic($nom, $tipo, $estado, $gw, $tx, $rx) {
    $o = [pscustomobject]@{ Name = $nom; NetworkInterfaceType = $tipo; OperationalStatus = $estado; gw = $gw; tx = $tx; rx = $rx }
    $o | Add-Member ScriptMethod GetIPProperties { [pscustomobject]@{ GatewayAddresses = @($(if ($this.gw) { [pscustomobject]@{ Address = [Net.IPAddress]::Parse($this.gw) } })) } }
    $o | Add-Member ScriptMethod GetIPStatistics { [pscustomobject]@{ BytesSent = $this.tx; BytesReceived = $this.rx } }
    $o }
$script:nics = @((Nic 'Wi-Fi' 'Wireless80211' 'Up' '192.168.1.1' 1000 5000), (Nic 'Loopback' 'Loopback' 'Up' $null 9e9 9e9),
    (Nic 'vEthernet' 'Ethernet' 'Up' $null 7e8 7e8), (Nic 'TetherLibre' 'Unknown' 'Up' '172.19.0.2' 5e8 5e8), (Nic 'Ethernet' 'Ethernet' 'Down' '10.0.0.1' 3e8 3e8))
function Interfaces-Red { $script:nics }
$Ajustes = Ajustes-Fabrica; $Ajustes.monitoreo = $true; $E.medicion = 'tunel'; 1..30 | ForEach-Object { [void]$E.serie.Add(@{ u = 5; d = 9 }); [void]$E.serieApps.Add(@{ t = '10:00:00'; dt = 1; a = @{} }) }
$Proc.pc = [pscustomobject]@{ HasExited = $true; Id = 1 }; $E.apiLista = $true; Medir
Ver 'Medir sin sing-box no toca nada (lo hace la medición sin túnel)' ($E.serie.Count -eq 30 -and -not $E.apiLista) ''
Medir-SinTunel
Ver 'al pasar a los contadores se vacían las gráficas del túnel' ($E.serie.Count -eq 0 -and $E.serieApps.Count -eq 0 -and $E.medicion -eq 'contadores') ''
Asegurar-Dia; $antes = [double]$Datos.dia.apps['Sin detalle (sin túnel)'].d; $sesD = $T.sesD
$script:nics[0].tx = 3000; $script:nics[0].rx = 25000; $script:nics[1].rx = 9.9e9; $script:nics[2].rx = 9e8; $script:nics[3].rx = 9e8
$T.contT = (Get-Date).AddSeconds(-2); Medir-SinTunel
$p = $E.serie[$E.serie.Count - 1]
Ver 'mide solo la red con puerta de enlace (ni loopback, ni virtuales sin salida, ni TetherLibre, ni apagadas)' ($E.serie.Count -eq 1 -and [math]::Abs($p.d - 10000) -le 150 -and [math]::Abs($p.u - 1000) -le 20) "$($p.d) $($p.u)"
Ver 'los totales del día y de la sesión siguen' ([double]$Datos.dia.apps['Sin detalle (sin túnel)'].d - $antes -eq 20000 -and $T.sesD - $sesD -eq 20000) "$([double]$Datos.dia.apps['Sin detalle (sin túnel)'].d - $antes)"
Medir-SinTunel
Ver 'no mide más de una vez por segundo' ($E.serie.Count -eq 1) "$($E.serie.Count)"
$script:nics[0].rx = 100; $T.contT = (Get-Date).AddSeconds(-2); Medir-SinTunel
Ver 'si el contador se reinicia no suma basura' ($E.serie.Count -eq 1) "$($E.serie.Count)"
$Ajustes.monitoreo = $false; $script:nics[0].rx = 50000; $T.contT = (Get-Date).AddSeconds(-2); Medir-SinTunel
Ver 'con el monitoreo apagado no mide' ($E.serie.Count -eq 1) ''
$Ajustes.monitoreo = $true
$Proc.pc = [pscustomobject]@{ HasExited = $false; Id = 1 }; $E.apiLista = $true; function Clash($m, $r) { '{"connections":[],"uploadTotal":0,"downloadTotal":0}' }
try { Medir } catch { }
Ver 'cuando el túnel vuelve a medir, la gráfica empieza de nuevo con sus datos' ($E.medicion -eq 'tunel' -and $E.serie.Count -le 1) "$($E.medicion) $($E.serie.Count)"
$src2 = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
Ver 'el bucle mide sin túnel cuando sing-box no corre' ($src2 -match "if \(\`$Proc\.pc -and -not \`$Proc\.pc\.HasExited\) \{ if \(\`$S\.fase -ne 'iniciando'\) \{ Medir \} \} else \{ Medir-SinTunel \}") ''
Ver 'el estado dice cómo se mide' ($src2 -match 'medicion = \$E\.medicion') ''
$src2 = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
Ver 'el diagnóstico lleva la lista de adaptadores' ($src2 -match 'adaptador = \(Aviso-Tun\); wintun = @\(\$E\.wintun\)') ''
"--- C. Monitoreo: IPv6 solo si funciona en la red"
$Ses.usuario = 'u'; $Ses.clave = 'c'; $PuertoApi = 9090; $Ses.api = 'k'; $Prio.puenteWifi = $null
$E.monIPv6 = $false; $c6 = (Config-PC 'monitor') | ConvertFrom-Json; [IO.File]::WriteAllText('/tmp/c10s_m.json', ((Config-PC 'monitor')))
$sb = & sing-box check -c /tmp/c10s_m.json 2>&1
Ver 'sin IPv6 que funcione, el túnel solo toma IPv4 (y sing-box acepta la configuración)' ($LASTEXITCODE -eq 0 -and (@($c6.inbounds[0].address) -join ',') -eq '172.19.0.1/30') "$(@($c6.inbounds[0].address) -join ',') $sb"
$E.monIPv6 = $true; $c6 = (Config-PC 'monitor') | ConvertFrom-Json
Ver 'con IPv6 que funciona, también toma IPv6' ((@($c6.inbounds[0].address) -join ',') -eq '172.19.0.1/30,fdfe:dcba:9876::1/126') (@($c6.inbounds[0].address) -join ',')
function Nic6($dirs) { $o = [pscustomobject]@{ Name = 'Wi-Fi'; NetworkInterfaceType = 'Wireless80211'; OperationalStatus = 'Up'; dirs = $dirs }
    $o | Add-Member ScriptMethod GetIPProperties { [pscustomobject]@{ UnicastAddresses = @($this.dirs | ForEach-Object { [pscustomobject]@{ Address = [Net.IPAddress]::Parse($_) } }) } }; $o }
$script:con6 = 0; function Conectar-IPv6 { $script:con6++; $script:res6 }
$script:nics = @(Nic6 @('192.168.1.2', 'fe80::1', 'fd00::5')); $script:res6 = $true
Ver 'sin dirección IPv6 global (solo enlace local o ULA) ni siquiera prueba' (-not (Probar-IPv6) -and $script:con6 -eq 0) "$script:con6"
$script:nics = @(Nic6 @('192.168.1.2', '2001:db8:1234::5')); $script:res6 = $false
Ver 'con IPv6 global que no sale: falso' (-not (Probar-IPv6) -and $script:con6 -eq 1) ''
$script:res6 = $true
Ver 'con IPv6 global que sale: verdadero' ((Probar-IPv6) -and $script:con6 -eq 2) ''
$script:ini = @(); function Iniciar-PC($m) { $script:ini += "$m/$($E.monIPv6)"; $Proc.modo = $m; $Proc.pc = [pscustomobject]@{ HasExited = $false; Id = 3 }; $Proc.inicioPc = Get-Date }
function Detener-PC { $Proc.pc = $null; $Proc.modo = $null }
function Verificar-Paquete($k) { $true }; $script:red = 'CASA · Wi-Fi'; function Red-Actual { $script:red }
$Ajustes.monitoreo = $true; $E.bloqueoTun = [datetime]::MinValue; $E.monitorEspera = [datetime]::MinValue; $Proc.pc = $null; $Proc.modo = $null
$script:nics = @(Nic6 @('192.168.1.2', '2001:db8:1234::5')); $script:res6 = $false; $script:ev.Clear()
Monitor
Ver 'el monitoreo prueba IPv6 antes de abrir el túnel y lo avisa' (($script:ini -join ',') -eq 'monitor/False' -and ($script:ev -join '|') -like '*solo IPv4*') (($script:ini -join ',') + ' ' + ($script:ev -join '|'))
$Proc.inicioPc = (Get-Date).AddSeconds(-30); $E.apiLista = $true; Monitor
Ver 'misma red: sigue igual' ([bool]$Proc.pc -and $script:ini.Count -eq 1) ''
$script:red = 'OFICINA · Wi-Fi'; $script:res6 = $true; Monitor
Ver 'si cambia la red se cierra para volver a probar' (-not $Proc.pc -and ($script:ev -join '|') -like '*Cambió la red (OFICINA*') ($script:ev -join '|')
Monitor
Ver 'y vuelve a abrir con la prueba nueva (ahora con IPv6)' ($script:ini[-1] -eq 'monitor/True') ($script:ini -join ',')
$script:red = 'Sin red'; $Proc.inicioPc = (Get-Date).AddSeconds(-30); Monitor
Ver 'quedarse un momento sin red no reinicia' ([bool]$Proc.pc) ''
"FALLAS: $script:fallas"
