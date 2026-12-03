$env:SystemRoot = "/tmp/sinwin"
$env:ProgramData = "/home/claude/prueba/pd"
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$E.tablaPuertosT = [datetime]::MinValue
function Ejecutar($a,$b,$c) { @{ codigo = 0; texto = "`r`nConexiones activas`r`n`r`n  Proto  Dirección local          Dirección remota        Estado           PID`r`n  TCP    172.19.0.1:50001       142.250.1.4:443        ESTABLECIDO     $PID`r`n  TCP    [::]:135               [::]:0                  ESCUCHANDO      1184`r`n  UDP    0.0.0.0:6881           *:*                                    $PID`r`n" } }
$x = Tabla-Puertos; $E.tablaPuertos = $x.t; $E.nombresPid = $x.n; $E.tablaPuertosT = (Get-Date).AddSeconds(15)
"udp 6881 -> " + ((Dueno-Puerto 'udp' '6881') -join ' | ')
"tcp 50001 -> " + ((Dueno-Puerto 'tcp' '50001') -join ' | ')
"tcp 135 -> " + ((Dueno-Puerto 'tcp' '135') -join ' | ')
"udp 9999 -> " + [string](Dueno-Puerto 'udp' '9999')
$Datos.dia = @{ conv = @{ 'udp|1.1.1.1|6881' = @{ p = 'bittorrent'; apps = @('Vuze.exe'); u = 1048576.0; d = 3145728.0 }; 'udp|2.2.2.2|51413' = @{ p = 'bittorrent'; apps = @('Sin identificar'); u = 0.0; d = 1048576.0 } } }
ConvertTo-Json -Compress (Protocolos-Por-App)
