$env:ProgramData = "/home/claude/prueba/pdm"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
$bloque = $src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/raiz'")
Invoke-Expression $bloque
$Modulos['prioridad'] = @{ nombre = 'prioridad' }   # desde 10n, el regulador y las salidas del Wi-Fi piden el módulo prioridad
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo, $DirLog, $DirBin | Out-Null
function Evento($t,$m){ Write-Host "EVENTO $t $m" }
$Protos = [hashtable]::Synchronized(@{})
$CacheDias = @{}
$Ses.usuario = Aleatorio 12; $Ses.clave = Aleatorio 24; $Ses.api = Aleatorio 32
# 1) configs
$Ajustes = @{ discreto = $true; dns = 'cloudflare'; bloqueadas = @('OneDrive.exe') }
Escribir-Texto /home/claude/prueba/pc1.json (Config-PC 'celular')
$Ajustes = @{ discreto = $false; dns = 'quad9'; bloqueadas = @() }
Escribir-Texto /home/claude/prueba/pc2.json (Config-PC 'celular')
Escribir-Texto /home/claude/prueba/mon.json (Config-PC 'monitor')
Escribir-Texto /home/claude/prueba/cel.json (Config-Celular)
# 9t: el tráfico que da la segunda vuelta por el regulador del Wi-Fi (entrada interna desde 127.0.0.1) no se cuenta dos veces,
# y el consumo se separa por red (celular / Wi-Fi).
$script:paso = 0
function Clash($m, $r) {
  $script:paso++
  $n = if ($script:paso -eq 1) { 1 } else { 5 }
  $d = 1000000 * $n; $u = 100000 * $n
  return (@{ downloadTotal = 2 * $d + 50000 * $n; uploadTotal = 2 * $u + 5000 * $n; connections = @(
    @{ id = 'a'; upload = $u; download = $d; start = (Get-Date).ToUniversalTime().ToString('o'); chains = @('wifi-regulado', 'masivo'); metadata = @{ network = 'tcp'; sourceIP = '172.19.0.1'; sourcePort = '50000'; destinationIP = '1.2.3.4'; destinationPort = '443'; host = 'cdn.steam.example'; processPath = 'C:\Steam\steam.exe' } },
    @{ id = 'b'; upload = $u; download = $d; start = (Get-Date).ToUniversalTime().ToString('o'); chains = @('wifi'); metadata = @{ network = 'tcp'; sourceIP = '127.0.0.1'; sourcePort = '50001'; destinationIP = '1.2.3.4'; destinationPort = '443'; host = 'cdn.steam.example'; processPath = '' } },
    @{ id = 'c'; upload = 5000 * $n; download = 50000 * $n; start = (Get-Date).ToUniversalTime().ToString('o'); chains = @('celular-directo', 'juego'); metadata = @{ network = 'udp'; sourceIP = '172.19.0.1'; sourcePort = '50002'; destinationIP = '203.0.113.12'; destinationPort = '7100'; host = ''; processPath = 'C:\Riot\League of Legends.exe' } }
  ) } | ConvertTo-Json -Depth 5)
}
$Proc.modo = 'celular'
Medir; Start-Sleep -Milliseconds 400; Medir
"apps: " + (($Datos.dia.apps.Keys | Sort-Object | % { "$_=" + [math]::Round(($Datos.dia.apps[$_].d) / 1e6, 2) + 'MB' }) -join ' | ')
"sesión bajada: $([math]::Round($T.sesD / 1e6, 2)) MB (steam 5 + juego 0,25; sin la vuelta interna serían 10,25) | conexiones vistas: $(@($E.snap).Count)"
$x = $E.serieSal[$E.serieSal.Count - 1]; "por red en el último segundo: celular↓ $($x.celular.d) B/s, wifi↓ $($x.wifi.d) B/s (la segunda vuelta no suma)"
