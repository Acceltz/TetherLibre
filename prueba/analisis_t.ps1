$env:ProgramData = "/home/claude/prueba/pd"
$env:SystemRoot = "/tmp/sinwin"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$i2 = $src.IndexOf('# ======================= Ping de juegos'); $f2 = $src.IndexOf('# ======================= Exposición del PC')
Invoke-Expression $src.Substring($i2, $f2 - $i2)
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo | Out-Null
function Evento($t,$m){ Write-Host "EVENTO $t $m" }
$Ajustes = @{ discreto = $true; dns = 'cloudflare'; bloqueadas = @(); monitoreo = $true }
# 1) lector de protocolos contra un /logs simulado
$h = Iniciar-Hilo $LectorProtos @($Protos, $Hilos, 19191, 'SECRETO')
Start-Sleep -Seconds 2
'PROTOS: ' + (($Protos.Keys | Sort-Object | % { "$_=$($Protos[$_].p)/$($Protos[$_].d)/$($Protos[$_].c)" }) -join ' | ')
$Hilos.parar = $true
# 2) Medir con conexiones que usan esos orígenes
$ahoraIso = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
$script:paso = 0
function Clash($m,$r) { $script:paso++
  $c1 = @{ id='a'; metadata=@{ network='tcp'; sourceIP='172.19.0.1'; sourcePort='50001'; destinationIP='142.250.1.4'; destinationPort='443'; host='www.google.com'; processPath='C:\Chrome\chrome.exe' }; upload=100*$script:paso; download=900*$script:paso; start=$ahoraIso }
  $c2 = @{ id='b'; metadata=@{ network='udp'; sourceIP='172.19.0.1'; sourcePort='50002'; destinationIP='172.217.1.1'; destinationPort='443'; host='rr1.googlevideo.com'; processPath='C:\Chrome\chrome.exe' }; upload=50*$script:paso; download=5000*$script:paso; start=$ahoraIso }
  $c3 = @{ id='c'; metadata=@{ network='udp'; sourceIP='172.19.0.1'; sourcePort='50009'; destinationIP='8.8.8.8'; destinationPort='3478'; host=''; processPath='C:\D\Discord.exe' }; upload=10; download=10; start='2020-01-01T00:00:00Z' }
  return (ConvertTo-Json -Depth 5 -Compress @{ uploadTotal = 200*$script:paso; downloadTotal = 7000*$script:paso; connections = @($c1,$c2,$c3) }) }
$Proc.pc = [pscustomobject]@{ HasExited = $false; Id = 1 }   # 10r: Medir solo mide con sing-box corriendo
Medir; Start-Sleep -Milliseconds 300; Medir
'CONEXIONES: ' + (($E.snap | % { "$($_.app) $($_.ip):$($_.puerto) $($_.proto) $($_.cliente)" }) -join ' | ')
'PROTOCOLOS: ' + (ConvertTo-Json -Compress -InputObject (Lista-Protocolos))
'CONV: ' + (ConvertTo-Json -Compress -Depth 4 -InputObject (Lista-Conversaciones))
'EXTREMOS: ' + (ConvertTo-Json -Compress -Depth 4 -InputObject (Lista-Extremos)).Substring(0,200)
'GRAFICA: ' + (ConvertTo-Json -Compress -Depth 5 -InputObject (Grafica-Apps)).Substring(0,220)
'CAPTURA: ' + (ConvertTo-Json -Compress -Depth 4 -InputObject (Estado-Captura))
'INICIAR CAPTURA (Linux sin pktmon): ' + (Iniciar-Captura)
'DNS: ' + (ConvertTo-Json -Compress -Depth 4 -InputObject (Lista-Dns))
Guardar-Dia; $Datos.dia = $null; Asegurar-Dia; 'RECARGA conv: ' + $Datos.dia.conv.Count + ' protos: ' + (($Datos.dia.protos.Keys | Sort-Object) -join ',')
