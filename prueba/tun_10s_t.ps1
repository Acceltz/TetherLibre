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

"--- B. Sin sing-box la gráfica no se queda con datos viejos"
1..30 | ForEach-Object { [void]$E.serie.Add(@{ u = 5; d = 9 }); [void]$E.serieApps.Add(@{ t = '10:00:00'; dt = 1; a = @{} }) }
$Proc.pc = [pscustomobject]@{ HasExited = $false; Id = 1 }; $E.apiLista = $false; $E.apiProx = (Get-Date).AddSeconds(5)
Medir
Ver 'mientras sing-box arranca se conserva la serie' ($E.serie.Count -eq 30 -and $E.serieApps.Count -eq 30) ''
$Proc.pc = [pscustomobject]@{ HasExited = $true; Id = 1 }; $E.apiLista = $true; Medir
Ver 'si sing-box se cerró, las series se vacían' ($E.serie.Count -eq 0 -and $E.serieApps.Count -eq 0 -and -not $E.apiLista) ''
$src2 = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
Ver 'el diagnóstico lleva la lista de adaptadores' ($src2 -match 'adaptador = \(Aviso-Tun\); wintun = @\(\$E\.wintun\)') ''
"FALLAS: $script:fallas"
