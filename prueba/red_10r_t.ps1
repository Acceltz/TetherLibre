# 10r: red elegida por programa (reglas, selectores y caída de la red elegida), acción red-app, Medir sin bloquear,
# monitoreo que detecta la caída del adaptador a cualquier edad, registro de la ventana y ajustes.
$env:ProgramData = "/home/claude/prueba/pd10r"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Remove-Item -Recurse -Force /home/claude/prueba/off10r -ErrorAction SilentlyContinue
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/off10r/raiz'"))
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


"--- A. Reglas con dos redes"
$Ses.usuario = 'u'; $Ses.clave = 'c'; $PuertoApi = 9090; $Ses.api = 'k'
$Proc.modo = 'celular'; $S.fase = 'conectado'
$Redes.lista = @([ordered]@{ nombre = 'Wi-Fi'; tipo = 'Wi-Fi'; red = 'CASA-5G'; ipv4 = @('192.168.1.7/24'); puerta = @('192.168.1.1'); conectividad = 'Internet'; wifi = @{ ssid = 'CASA-5G' }; bajada = 0; subida = 0 })
Iniciar-Puente 'celular'
$Ajustes.juegos = @('MiJuego.exe')
$Ajustes.redApps = @{ 'chrome.exe' = 'wifi'; 'Steam.exe' = 'wifi'; 'Discord.exe' = 'celular'; 'MiJuego.exe' = 'wifi' }
$txt = Config-PC 'celular'; [IO.File]::WriteAllText('/tmp/c10r.json', $txt); $cc = $txt | ConvertFrom-Json
$sb = & sing-box check -c /tmp/c10r.json 2>&1; Ver 'sing-box acepta la configuración con la red por programa' ($LASTEXITCODE -eq 0) ($sb -join ' ')
$selW = $cc.outbounds | Where-Object { $_.tag -eq 'app-wifi' }; $selC = $cc.outbounds | Where-Object { $_.tag -eq 'app-celular' }; $selJ = $cc.outbounds | Where-Object { $_.tag -eq 'app-wifi-juego' }
Ver 'selector para los programas por Wi-Fi: Wi-Fi primero y el celular de respaldo' ($selW -and ($selW.outbounds -join ',') -eq "$($Red2.tagWifiM),celular" -and $selW.default -eq $Red2.tagWifiM) ($selW | ConvertTo-Json -Compress)
Ver 'selector para los programas por el celular: celular primero y el Wi-Fi de respaldo' ($selC -and ($selC.outbounds -join ',') -eq "celular,$($Red2.tagWifiM)") ($selC | ConvertTo-Json -Compress)
Ver 'un juego con red elegida usa la vía directa (sin regulador)' ($selJ -and ($selJ.outbounds -join ',') -eq 'wifi,celular-directo') ($selJ | ConvertTo-Json -Compress)
Ver 'no se crea selector para combinaciones sin programas' (-not ($cc.outbounds | Where-Object { $_.tag -eq 'app-celular-juego' }))
$rr = @($cc.route.rules)
$ix = { param($o) for ($k = 0; $k -lt $rr.Count; $k++) { if ($rr[$k].outbound -eq $o) { return $k } }; return -1 }
$ixW = & $ix 'app-wifi'; $ixJ = & $ix 'juego'; $ixQ = -1; $ixT = -1
for ($k = 0; $k -lt $rr.Count; $k++) { if ($rr[$k].port -eq 443 -and $rr[$k].outbound) { $ixQ = $k }; if ($rr[$k].protocol -eq 'bittorrent') { $ixT = $k } }
Ver 'la regla del programa va antes del juego, QUIC y torrents' ($ixW -ge 0 -and $ixW -lt $ixJ -and $ixW -lt $ixQ -and $ixW -lt $ixT) "programa $ixW juego $ixJ quic $ixQ torrent $ixT"
Ver 'cada programa en su regla' ((($rr[$ixW].process_name | Sort-Object) -join ',') -eq 'chrome.exe,Steam.exe' -and (($rr[(& $ix 'app-celular')].process_name) -join ',') -eq 'Discord.exe' -and (($rr[(& $ix 'app-wifi-juego')].process_name) -join ',') -eq 'MiJuego.exe') ''
$Ajustes.bloqueadas = @('chrome.exe'); $cb = (Config-PC 'celular') | ConvertFrom-Json; $rb = @($cb.route.rules)
$iB = -1; $iW = -1; for ($k = 0; $k -lt $rb.Count; $k++) { if ($rb[$k].rule_set -eq 'sin-celular') { $iB = $k }; if ($rb[$k].outbound -eq 'app-wifi') { $iW = $k } }
Ver 'un programa bloqueado en el celular nunca sale por él, aunque tenga red elegida (con Wi-Fi, va por el Wi-Fi)' ($iB -ge 0 -and $iB -lt $iW -and $rb[$iB].outbound -like 'wifi*' -and [IO.File]::ReadAllText((Ruta-Lista 'sin-celular')) -like '*chrome.exe*') "bloqueo $iB red $iW"
$Ajustes.bloqueadas = @()
Ver 'el motor sabe qué selectores revisar' (@($Red2.appSel).Count -eq 3 -and $Red2.aplicado['app-wifi'] -eq $Red2.tagWifiM) (@($Red2.appSel | ForEach-Object { $_.sel }) -join ',')
$Redes.lista = @(); $c1 = (Config-PC 'celular') | ConvertFrom-Json
Ver 'con una sola red no hay reglas por programa' (-not @($c1.outbounds | Where-Object { $_.tag -like 'app-*' }).Count -and -not @($c1.route.rules | Where-Object { $_.outbound -like 'app-*' }).Count -and @($Red2.appSel).Count -eq 0) ''
$Proc.modo = 'monitor'; $cm = (Config-PC 'monitor') | ConvertFrom-Json
Ver 'en monitoreo tampoco (no hay celular)' (-not @($cm.route.rules | Where-Object { $_.outbound -like 'app-*' }).Count -and @($Red2.appSel).Count -eq 0) ''

"--- B. Si la red elegida se cae, el programa usa la otra"
$Proc.modo = 'celular'; $S.fase = 'conectado'
$Redes.lista = @([ordered]@{ nombre = 'Wi-Fi'; tipo = 'Wi-Fi'; red = 'CASA-5G'; ipv4 = @('192.168.1.7/24'); puerta = @('192.168.1.1'); conectividad = 'Internet'; wifi = @{ ssid = 'CASA-5G' }; bajada = 0; subida = 0 })
[void](Config-PC 'celular'); $Red2.iface = 'Wi-Fi'
function Preparar([double]$pc, [double]$pw) {
    Reiniciar; for ($k = 50; $k -ge 1; $k--) { M 'celular' ($pc + ($k % 2)) '1.1.1.1' $k; M 'wifi' ($pw + ($k % 2)) '1.1.1.1' $k }
    $Red2.evalT = [datetime]::MinValue; $Red2.activaDesde = (Get-Date).AddMinutes(-5); $Red2.masT = $null; $Red2.elegida = $false; $Red2.veces = 0; $script:sel.Clear()
}
$E.serieSal.Clear(); 1..10 | ForEach-Object { [void]$E.serieSal.Add(@{ celular = @{ d = 0; u = 0 }; wifi = @{ d = 0; u = 0 } }) }
$Prio.partidaDesde = $null; $Ajustes.modoRedes = 'rapida'
Preparar 40 30; Revisar-Redes; $Red2.activaDesde = (Get-Date).AddMinutes(-5)
Ver 'con las dos redes bien, cada programa por la red elegida' ($Red2.aplicado['app-wifi'] -eq $Red2.tagWifiM -and $Red2.aplicado['app-celular'] -eq 'celular' -and $Red2.aplicado['app-wifi-juego'] -eq 'wifi') ($script:sel -join ',')
$Red2.muestras.wifi.Clear(); for ($k = 40; $k -ge 1; $k--) { M 'wifi' $(if ($k -gt 35) { 30 } else { -1 }) '1.1.1.1' $k }
$Red2.evalT = [datetime]::MinValue; $script:sel.Clear(); Revisar-Redes
Ver 'Wi-Fi caído: los programas del Wi-Fi pasan al celular' ($Red2.aplicado['app-wifi'] -eq 'celular' -and $Red2.aplicado['app-wifi-juego'] -eq 'celular-directo') ($script:sel -join ',')
Ver 'el juego cambia sin cortar conexiones; los demás sí se mueven' ($script:sel -contains 'app-wifi-juego=celular-directo (sin mover)' -and $script:sel -contains 'app-wifi=celular') ($script:sel -join ',')
Ver 'los programas del celular siguen por el celular' ($Red2.aplicado['app-celular'] -eq 'celular') ''
Preparar 40 30; Revisar-Redes
Ver 'cuando el Wi-Fi vuelve, regresan a él' ($Red2.aplicado['app-wifi'] -eq $Red2.tagWifiM -and $Red2.aplicado['app-wifi-juego'] -eq 'wifi') ($script:sel -join ',')

"--- C. Acción red-app"
$acc = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.SwitchStatementAst] -and $args[0].Extent.Text.Contains("'red-app'") }, $true) | Select-Object -First 1
$cl = @($acc.Clauses | Where-Object { $_.Item1.Extent.Text -eq "'red-app'" })[0].Item2.Extent.Text.Trim()
$cuerpo = [scriptblock]::Create('param($app, $c) ' + $cl.Substring(1, $cl.Length - 2))
function Protegido($a) { $a -eq 'svchost.exe' }
$script:reap = 0; function Reaplicar { $script:reap++ }
$Ajustes.redApps = @{}; $Red2.iface = 'Wi-Fi'; $S.fase = 'conectado'; $Prio.partidaDesde = $null
$r = & $cuerpo 'chrome.exe' @{ red = 'wifi' }
Ver 'elegir Wi-Fi lo guarda y rehace la conexión ya' ($Ajustes.redApps['chrome.exe'] -eq 'wifi' -and $script:reap -eq 1 -and $r.cuando -eq 'ya') "$($r.cuando) $script:reap"
$Prio.partidaDesde = Get-Date; $r = & $cuerpo 'Discord.exe' @{ red = 'celular' }
Ver 'en plena partida se aplica al terminar' ($script:reap -eq 1 -and $E.redAppsPend -and $r.cuando -eq 'al terminar la partida') "$($r.cuando)"
$pa = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Paso' }, $true)[0]
$lineaPend = @($pa.Body.Extent.Text -split "`n" | Where-Object { $_ -match "redAppsPend" })[0].Trim()
& ([scriptblock]::Create($lineaPend))
Ver 'mientras dura la partida no se aplica' ($script:reap -eq 1 -and $E.redAppsPend) ''
$Prio.partidaDesde = $null; & ([scriptblock]::Create($lineaPend))
Ver 'al terminar la partida se aplica' ($script:reap -eq 2 -and -not $E.redAppsPend) "$script:reap"
$r = & $cuerpo 'chrome.exe' @{ red = '' }
Ver 'sin red quita la elección' (-not $Ajustes.redApps.ContainsKey('chrome.exe') -and $script:ev[-1] -like '*vuelve a la red que elija TetherLibre*') $script:ev[-1]
$S.fase = 'detenido'; $Proc.modo = $null; $n = $script:reap; $r = & $cuerpo 'chrome.exe' @{ red = 'wifi' }
Ver 'sin el celular conectado se guarda para después' ($script:reap -eq $n -and $r.cuando -eq 'al conectar las dos redes') $r.cuando
$malas = 0; foreach ($p in @(@('chrome.exe', @{ red = 'otra' }), @('svchost.exe', @{ red = 'wifi' }), @('..\x.exe', @{ red = 'wifi' }))) { try { & $cuerpo $p[0] $p[1] | Out-Null } catch { $malas++ } }
Ver 'rechaza redes y programas no válidos o protegidos' ($malas -eq 3) "$malas"
$Ajustes.redApps = @{}; 1..200 | ForEach-Object { $Ajustes.redApps["p$_.exe"] = 'wifi' }
$e2 = $null; try { & $cuerpo 'nuevo.exe' @{ red = 'wifi' } | Out-Null } catch { $e2 = $_.Exception.Message }
Ver 'máximo 200 programas' ($e2 -like '*200*') "$e2"

"--- D. Ajustes guardados"
$af = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Extent.Text.Contains("`$a.redApps -is [hashtable]") }, $true)[0]
Ver 'la lectura de ajustes conoce redApps' ($null -ne $af) ''
$lin = @($af.Body.Extent.Text -split "`n" | Where-Object { $_ -match '\$a\.redApps -is' })[0].Trim()
$r = @{ redApps = @{} }; $a = @{ redApps = @{ 'ok.exe' = 'wifi'; 'cel.exe' = 'celular'; 'malo.exe' = 'nube'; '..\x.exe' = 'wifi' } }
& ([scriptblock]::Create($lin))
Ver 'solo guarda programas y redes válidos' ($r.redApps.Count -eq 2 -and $r.redApps['ok.exe'] -eq 'wifi' -and $r.redApps['cel.exe'] -eq 'celular') ($r.redApps.Keys -join ',')
Ver 'de fábrica, sin programas con red elegida' ((Ajustes-Fabrica).redApps.Count -eq 0) ''

"--- E. Medir no espera con el túnel caído"
$script:clash = 0; function Clash($m, $r) { $script:clash++; throw 'rechazada' }
$Proc.pc = $null; Medir
Ver 'sin sing-box no pregunta a su API' ($script:clash -eq 0) "$script:clash"
$Proc.pc = [pscustomobject]@{ HasExited = $false; Id = 1 }; $E.apiLista = $false; $E.apiProx = [datetime]::MinValue
Medir; Medir; Medir
Ver 'si la API no responde, reintenta cada 3 s y no en cada vuelta' ($script:clash -eq 1 -and ($E.apiProx - (Get-Date)).TotalSeconds -gt 2) "$script:clash"
$E.apiProx = (Get-Date).AddSeconds(-1); function Clash($m, $r) { $script:clash++; '{"connections":[]}' }
function Asegurar-Dia { }
try { Medir } catch { }
Ver 'cuando responde queda lista' ($E.apiLista) ''

"--- F. Monitoreo: arranque fallido aunque pase de 15 s"
$Ajustes.monitoreo = $true; $E.bloqueoTun = [datetime]::MinValue; $E.monitorEspera = [datetime]::MinValue
$script:log = 'FATAL[0015] start service: configure tun interface: El controlador no se cargÃ³ porque aÃºn existe en memoria una versiÃ³n anterior del controlador.'
function Ultimas($a, $n = 4) { $script:log }
$script:inicios = 0; function Iniciar-PC($m) { $script:inicios++; $Proc.modo = $m; $Proc.pc = [pscustomobject]@{ HasExited = $false; Id = 2 }; $Proc.inicioPc = Get-Date }
function Detener-PC { $Proc.pc = $null; $Proc.modo = $null }
function Verificar-Paquete($k) { $true }; function Red-Actual { 'CASA · Wi-Fi' }
$Proc.modo = 'monitor'; $Proc.pc = [pscustomobject]@{ HasExited = $true; Id = 2 }; $Proc.inicioPc = (Get-Date).AddSeconds(-16); $script:ev.Clear()
Monitor
Ver 'caída a los 16 s con el error del controlador: espera 3 min y avisa' (($E.monitorEspera - (Get-Date)).TotalSeconds -gt 170 -and ($script:ev -join '|') -like '*Reinicia Windows*' -and $script:inicios -eq 0) ($script:ev -join '|')
1..5 | ForEach-Object { Monitor }
Ver 'no vuelve a lanzar sing-box en bucle' ($script:inicios -eq 0) "$script:inicios"
$E.bloqueoTun = [datetime]::MinValue; $E.monitorEspera = [datetime]::MinValue; $script:log = 'FATAL algo distinto'
$Proc.modo = 'monitor'; $Proc.pc = [pscustomobject]@{ HasExited = $true; Id = 2 }; $Proc.inicioPc = (Get-Date).AddSeconds(-40); $script:ev.Clear()
Monitor
Ver 'otra caída en el primer minuto: avisa con el registro y espera 30 s' (($E.monitorEspera - (Get-Date)).TotalSeconds -gt 25 -and ($script:ev -join '|') -like '*FATAL algo distinto*' -and $script:inicios -eq 0) ($script:ev -join '|')
$E.monitorEspera = [datetime]::MinValue; $Proc.modo = 'monitor'; $Proc.pc = [pscustomobject]@{ HasExited = $true; Id = 2 }; $Proc.inicioPc = (Get-Date).AddMinutes(-10)
Monitor
Ver 'si se cae después de un buen rato, vuelve a arrancar enseguida' ($script:inicios -eq 1) "$script:inicios"
$E.bloqueoTun = (Get-Date).AddMinutes(1); $Proc.inicioPc = (Get-Date).AddSeconds(-30); $E.apiLista = $false
Monitor
Ver 'vivo pero sin responder su API: el aviso del adaptador sigue' ($E.bloqueoTun -ne [datetime]::MinValue) ''
$E.apiLista = $true; Monitor
Ver 'vivo y respondiendo: el adaptador volvió' ($E.bloqueoTun -eq [datetime]::MinValue) ''

"--- G. Registro de la ventana en diagnóstico"
$env:LOCALAPPDATA = '/tmp/la10r'; New-Item -ItemType Directory -Force /tmp/la10r/TetherLibre | Out-Null
[IO.File]::WriteAllLines('/tmp/la10r/TetherLibre/app.log', [string[]](1..300 | ForEach-Object { "linea $_" }))
$ed = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Escribir-Diagnostico' }, $true)[0]
$t1 = @($ed.Body.FindAll({ $args[0] -is [System.Management.Automation.Language.TryStatementAst] }, $false))[0].Extent.Text
& ([scriptblock]::Create($t1))
$cop = @(Get-Content (Join-Path $DirDiag 'app-ventana.log'))
Ver 'copia las últimas 200 líneas del registro de la ventana' ($cop.Count -eq 200 -and $cop[-1] -eq 'linea 300') "$($cop.Count)"
Set-Content (Join-Path $DirDiag 'app-ventana.log') 'tocado'; & ([scriptblock]::Create($t1))
Ver 'si no cambió no lo vuelve a copiar' ((Get-Content (Join-Path $DirDiag 'app-ventana.log')) -eq 'tocado') ''
$env:LOCALAPPDATA = $null; $err = $null; try { & ([scriptblock]::Create($t1)) } catch { $err = $_ }
Ver 'sin registro de la ventana no rompe nada' ($null -eq $err) "$err"

"--- H. Cierre suave de sing-box (Windows)"
Ver 'Detener-PC manda Ctrl+Break antes de cerrar a la fuerza' ($src -match '\[TrabajoTL\]::Parar\(\$p\.Id\)' -and $src.IndexOf('[TrabajoTL]::Parar($p.Id)') -lt $src.IndexOf("if (-not `$p.HasExited) { Stop-Process -Id `$p.Id -Force }")) ''
Ver 'sing-box se lanza en su propio grupo (CREATE_NEW_PROCESS_GROUP) con su salida en archivos' ($src -match 'heredar, uint banderas' -and $src -match 'true, 0x200, IntPtr\.Zero, carpeta' -and $src -match 'si\.banderas = 0x100') ''
"--- I. Revisor: adaptador que no abre, red-app sin cambios, tope de datos y torrents"
$E.tunFallos = 0; $E.bloqueoTun = [datetime]::MinValue
$lento = 'FATAL[0010] start service: configure tun interface: open interface take too much time to finish!'
$r1 = Revisar-Tun $lento; $r2 = Revisar-Tun $lento
Ver 'uno o dos arranques con el adaptador lento no bloquean' (-not $r1 -and -not $r2 -and $E.bloqueoTun -eq [datetime]::MinValue) "$r1 $r2"
$r3 = Revisar-Tun $lento
Ver 'al tercero seguido: espera 3 min y pide reiniciar Windows' ($r3 -and ($E.bloqueoTun - (Get-Date)).TotalSeconds -gt 170 -and $E.tunMsg -like '*3 intentos seguidos*Reinicia Windows*') $E.tunMsg
Tun-Funciona
Ver 'cuando el adaptador funciona, la cuenta vuelve a cero' ($E.tunFallos -eq 0 -and $E.bloqueoTun -eq [datetime]::MinValue) "$($E.tunFallos)"
$E.tunFallos = 2; $r4 = Revisar-Tun 'FATAL otro error'
Ver 'otro error no bloquea y la cuenta vuelve a cero (tienen que ser seguidos)' (-not $r4 -and $E.tunFallos -eq 0) "$($E.tunFallos)"
$E.tunFallos = 0

$Ajustes.redApps = @{ 'chrome.exe' = 'wifi' }; $S.fase = 'conectado'; $Red2.iface = 'Wi-Fi'; $Prio.partidaDesde = $null; $n = $script:reap; $script:ev.Clear()
$r = & $cuerpo 'chrome.exe' @{ red = 'wifi' }
Ver 'elegir la misma red no rehace la conexión ni anota nada' ($script:reap -eq $n -and $r.cuando -eq '' -and $script:ev.Count -eq 0) "$($r.cuando) $($script:reap - $n)"
$r = & $cuerpo 'MiJuego.exe' @{ red = 'celular' }
Ver 'un juego con red elegida lleva la nota del limitador' ($script:ev[-1] -like '*Es un juego*') $script:ev[-1]
$Ajustes.noJuegos = @('Steam.exe'); $r = & $cuerpo 'Steam.exe' @{ red = 'celular' }
Ver 'un programa marcado como no-juego no lleva esa nota' ($script:ev[-1] -notlike '*Es un juego*') $script:ev[-1]
$Ajustes.noJuegos = @()

$Proc.modo = 'celular'; $S.fase = 'conectado'
$Redes.lista = @([ordered]@{ nombre = 'Wi-Fi'; tipo = 'Wi-Fi'; red = 'CASA-5G'; ipv4 = @('192.168.1.7/24'); puerta = @('192.168.1.1'); conectividad = 'Internet'; wifi = @{ ssid = 'CASA-5G' }; bajada = 0; subida = 0 })
$Ajustes.redApps = @{ 'Discord.exe' = 'celular'; 'qbittorrent.exe' = 'celular'; 'chrome.exe' = 'wifi' }
function Programas-Torrent { @('qbittorrent.exe') }
$Ajustes.torrentCel = $false; $ct = (Config-PC 'celular') | ConvertFrom-Json
$regC = @($ct.route.rules | Where-Object { $_.outbound -eq 'app-celular' })
Ver 'sin torrents por el celular, el programa de torrents no se fija al celular' ($regC.Count -eq 1 -and ($regC[0].process_name -join ',') -eq 'Discord.exe') (($regC | ForEach-Object { $_.process_name -join ',' }) -join ' | ')
$Ajustes.torrentCel = $true; $ct = (Config-PC 'celular') | ConvertFrom-Json
$regC = @($ct.route.rules | Where-Object { $_.outbound -eq 'app-celular' })
Ver 'con torrents permitidos sí se respeta la elección' ((($regC[0].process_name | Sort-Object) -join ',') -eq 'Discord.exe,qbittorrent.exe') ''
$Red2.iface = 'Wi-Fi'
$E.limite = @{ topeDia = 100; dia = 150; topeMes = 0; mes = 0 }
Preparar 40 30; Revisar-Redes
Ver 'con el tope de datos alcanzado, lo fijado al celular pasa al Wi-Fi' ($Red2.aplicado['app-celular'] -eq $Red2.tagWifiM) "$($Red2.aplicado['app-celular']) | $($script:sel -join ',')"
$E.limite = $null; Preparar 40 30; Revisar-Redes
Ver 'sin tope alcanzado vuelve al celular' ($Red2.aplicado['app-celular'] -eq 'celular') "$($Red2.aplicado['app-celular'])"

$env:LOCALAPPDATA = '/tmp/la10r'; [IO.File]::WriteAllLines('/tmp/la10r/TetherLibre/app.log', [string[]]@('nueva'))
$E.ventanaLogT = $null; $dd = $DirDiag; $DirDiag = '/tmp/no/existe/10r'
try { & ([scriptblock]::Create($t1)) } catch { }
Ver 'si la copia del registro falla, se reintenta en la siguiente vuelta' ($null -eq $E.ventanaLogT) "$($E.ventanaLogT)"
$DirDiag = $dd; $env:LOCALAPPDATA = $null

$dp = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Detener-PC' }, $true)[0].Extent.Text
Ver 'Ctrl+Break solo al sing-box que se lanzó en su propio grupo' ($dp -match '\$grupo -and \$p\.Id -eq \$grupo' -and $src -match '\$Proc\.pcGrupo = \$id') ''
Ver 'tras el Ctrl+Break espera hasta 12 s el cierre suave' ($dp -match '\$hasta = \(Get-Date\)\.AddSeconds\(12\)') ''
$rep = Get-Content /home/claude/kit/TetherLibre/reparar/reparar-tetherlibre.ps1 -Raw
Ver 'Reparar le pide al motor que se cierre antes de matarlo' ($rep -match "api/salir" -and $rep.IndexOf('api/salir') -lt $rep.IndexOf('Stop-Process -Id $_.ProcessId -Force') -and $rep -match 'Detener-Todo \$tok') ''
"--- J. Segunda revisión"
$Proc.modo = 'celular'; $S.fase = 'conectado'
$Redes.lista = @([ordered]@{ nombre = 'Wi-Fi'; tipo = 'Wi-Fi'; red = 'CASA-5G'; ipv4 = @('192.168.1.7/24'); puerta = @('192.168.1.1'); conectividad = 'Internet'; wifi = @{ ssid = 'CASA-5G' }; bajada = 0; subida = 0 })
$Ajustes.redApps = @{ 'qbittorrent.exe' = 'wifi'; 'chrome.exe' = 'wifi'; 'Discord.exe' = 'celular' }; $Ajustes.torrentCel = $false
$ct = (Config-PC 'celular') | ConvertFrom-Json; $regW = @($ct.route.rules | Where-Object { $_.outbound -eq 'app-wifi' })
Ver 'sin torrents por el celular, un torrent fijado al Wi-Fi tampoco se fija (su respaldo sería el celular)' ($regW.Count -eq 1 -and ($regW[0].process_name -join ',') -eq 'chrome.exe') (($regW | ForEach-Object { $_.process_name -join ',' }) -join ' | ')
$Ajustes.torrentCel = $true
$E.limite = @{ topeDia = 100; dia = 150; topeMes = 0; mes = 0 }; $ct = (Config-PC 'celular') | ConvertFrom-Json
$sc = $ct.outbounds | Where-Object { $_.tag -eq 'app-celular' }
Ver 'con el tope alcanzado, lo fijado al celular arranca por el Wi-Fi' ($sc.default -eq $Red2.tagWifiM -and $Red2.aplicado['app-celular'] -eq $Red2.tagWifiM) "$($sc.default)"
$E.limite = $null; [void](Config-PC 'celular'); $Red2.iface = 'Wi-Fi'
$script:ev.Clear(); $E.limite = @{ topeDia = 100; dia = 150; topeMes = 0; mes = 0 }; Preparar 40 30; $Red2.activaDesde = (Get-Date).AddMinutes(-5); Revisar-Redes
Ver 'avisa cuando el tope pasa al Wi-Fi lo fijado al celular' (($script:ev -join '|') -like '*Tope de datos del celular alcanzado*') ($script:ev -join '|')
$script:ev.Clear(); $E.limite = $null; Preparar 40 30; $Red2.activaDesde = (Get-Date).AddMinutes(-5); Revisar-Redes
Ver 'y cuando vuelven al celular' (($script:ev -join '|') -like '*vuelven a los datos del celular*') ($script:ev -join '|')

$Ajustes.redApps = @{}; $S.fase = 'iniciando'; $Proc.modo = 'celular'; $Red2.iface = 'Wi-Fi'; $Prio.partidaDesde = $null; $E.redAppsPend = $false; $n = $script:reap
$r = & $cuerpo 'chrome.exe' @{ red = 'wifi' }
Ver 'mientras la conexión se rehace queda pendiente' ($E.redAppsPend -and $script:reap -eq $n -and $r.cuando -eq 'en cuanto termine de conectar') $r.cuando
& ([scriptblock]::Create($lineaPend))
Ver 'Paso no la aplica ni la borra hasta que conecte' ($E.redAppsPend -and $script:reap -eq $n) ''
$S.fase = 'conectado'; & ([scriptblock]::Create($lineaPend))
Ver 'al conectar se aplica una sola vez' (-not $E.redAppsPend -and $script:reap -eq $n + 1) "$($script:reap - $n)"
$ip = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Iniciar-PC' }, $true)[0].Extent.Text
Ver 'abrir el túnel borra lo pendiente (ya va en la configuración)' ($ip -match '(?m)^    \$E\.redAppsPend = \$false\r?$') ''
$Ajustes.dosRedes = $false; $Proc.modo = $null; $S.fase = 'detenido'; $r = & $cuerpo 'Discord.exe' @{ red = 'celular' }
Ver 'con Dos redes apagado lo dice' ($r.cuando -like '*Dos redes*Ajustes*') $r.cuando
$Ajustes.dosRedes = $true
function Programas-Torrent { @('qbittorrent.exe') }; $Ajustes.torrentCel = $false; $script:ev.Clear(); $r = & $cuerpo 'qbittorrent.exe' @{ red = 'celular' }
Ver 'fijar un torrent sin torrents por el celular avisa que sigue su regla' ($script:ev[-1] -like '*programa de torrents*sigue la regla de los torrents*') $script:ev[-1]
$Ajustes.torrentCel = $true

$E.apiLista = $false; $E.bloqueoTun = [datetime]::MinValue; $E.monitorEspera = [datetime]::MinValue; $E.tunFallos = 0; $script:log = 'WARN algo'; $script:detenido = 0
function Detener-PC { $script:detenido++; $Proc.pc = $null; $Proc.modo = $null }
$Proc.modo = 'monitor'; $Proc.pc = [pscustomobject]@{ HasExited = $false; Id = 2 }; $Proc.inicioPc = (Get-Date).AddSeconds(-50); $E.apiFallos = 14; $E.apiVista = $false; $script:ev.Clear(); $script:inicios = 0
function Clash($m, $r) { throw 'rechazada' }
Monitor
Ver 'monitoreo vivo 45 s sin abrir el adaptador: se cierra, avisa y reintenta en 30 s' ($script:detenido -eq 1 -and ($script:ev -join '|') -like '*no abrió el adaptador en 45 s*' -and ($E.monitorEspera - (Get-Date)).TotalSeconds -gt 25 -and $script:inicios -eq 0) ($script:ev -join '|')
$pz = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Paso-Celular' -or ($args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Body.Extent.Text.Contains("'iniciando' {")) }, $true) | Select-Object -First 1
$tx = $pz.Extent.Text
Ver 'con el celular, el plazo de arranque cierra sing-box y revisa el adaptador' ($tx -match "no respondió a tiempo" -and $tx -match "TotalSeconds -gt 20\) \{ \`$u = Ultimas 'pc-errores.log'; Detener-PC; if \(Revisar-Tun") ''
Ver 'el canal no da por conectado un sing-box sin API' ($tx -match "if \(\`$E\.apiLista\) \{ Conectado \} else \{ Fase 'iniciando'") ''

$la = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Body.Extent.Text.Contains('limitada = $E.bloqueoLimite') }, $true)[0]
$ultimas = @($la.Body.Extent.Text -split "`n" | Where-Object { $_ -match '^\s+foreach \(\$(b in \$bloq|k in @\(if)' })
$tabla = @{ 'usa.exe' = @{} }; $bloq = @('bloq.exe'); $r = New-Object Collections.ArrayList; $Ajustes.redApps = @{ 'quieto.exe' = 'wifi'; 'usa.exe' = 'celular'; 'bloq.exe' = 'celular' }
foreach ($l in $ultimas) { & ([scriptblock]::Create($l.Trim())) }
Ver 'un programa con red elegida sin tráfico sale en la lista (y el bloqueado lleva su red)' (@($r | Where-Object { $_.app -eq 'quieto.exe' -and $_.red -eq 'wifi' }).Count -eq 1 -and @($r | Where-Object { $_.app -eq 'bloq.exe' -and $_.red -eq 'celular' }).Count -eq 1 -and -not @($r | Where-Object { $_.app -eq 'usa.exe' }).Count) (($r | ForEach-Object { "$($_.app)=$($_.red)" }) -join ',')

$dp = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Detener-PC' }, $true)[0].Extent.Text
Ver 'un sing-box ajeno se espera si otro motor sigue vivo (lo está cerrando)' ($dp -match '\$ajenos' -and $dp -match "servidor\.ps1" -and $dp -match '\$suave \+= \$ajenos') ''
Ver 'sin duplicados al mandar Ctrl+Break' ($dp -match '\$ids -notcontains \$_\.Id') ''
$rep = Get-Content /home/claude/kit/TetherLibre/reparar/reparar-tetherlibre.ps1 -Raw
Ver 'Reparar busca la clave en la orden del motor y en los perfiles' ($rep -match "-Token \(\\S\+\)" -and $rep -match 'Users\\\*\\AppData\\Local\\TetherLibre\\sesion\.json') ''
$js = Get-Content /home/claude/kit/TetherLibre/ui/app.js -Raw
Ver 'las órdenes del panel esperan hasta 30 s' ($js -match 'espera \|\| \(cuerpo \? 30000 : 8000\)') ''
Ver 'sin opciones de red para programas protegidos' ($js -match "\.\.\.\(protegido\(a\.app\) \? \[\] : \[") ''
"FALLAS: $script:fallas"
