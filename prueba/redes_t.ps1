$env:SystemRoot = "/tmp/sinwin"; $env:ProgramData = "/home/claude/prueba/pd"
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$i2 = $src.IndexOf('# ======================= Ping de juegos'); $f2 = $src.IndexOf('# ======================= Exposición del PC')
Invoke-Expression $src.Substring($i2, $f2 - $i2)
$h = Iniciar-Hilo $LectorRedes @($Redes, $Hilos)
Start-Sleep -Seconds 5
'error: ' + $Redes.error
ConvertTo-Json -Depth 5 -Compress @($Redes.lista)
$Hilos.parar = $true
# Exposición con netstat simulado
function Ejecutar($a,$b,$c) { @{ codigo = 0; texto = "  TCP    0.0.0.0:135            0.0.0.0:0              ESCUCHANDO      1184`r`n  TCP    [::]:445               [::]:0                 ESCUCHANDO      4`r`n  TCP    0.0.0.0:445            0.0.0.0:0              ESCUCHANDO      4`r`n  TCP    127.0.0.1:47800        0.0.0.0:0              ESCUCHANDO      $PID`r`n  TCP    192.168.1.5:445        192.168.1.20:51000     ESTABLECIDO     4`r`n  TCP    192.168.1.5:50001      142.250.1.4:443       ESTABLECIDO     $PID`r`n  UDP    0.0.0.0:5353           *:*                                    $PID`r`n  UDP    [fe80::1%12]:1900      *:*                                    $PID`r`n" } }
function Get-NetFirewallProfile { @([pscustomobject]@{ Name = 'Domain'; Enabled = 'True' }, [pscustomobject]@{ Name = 'Public'; Enabled = 'False' }) }
ConvertTo-Json -Depth 5 -Compress (Expuesto)
