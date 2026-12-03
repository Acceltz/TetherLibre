$env:ProgramData = "/home/claude/prueba/pd"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
$bloque = $src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/raiz'")
Invoke-Expression $bloque
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo, $DirLog, $DirBin | Out-Null
function Evento($t,$m){ Write-Host "EVENTO $t $m" }
$Ses.usuario = Aleatorio 12; $Ses.clave = Aleatorio 24; $Ses.api = Aleatorio 32
# 1) configs
$Ajustes = @{ discreto = $true; dns = 'cloudflare'; bloqueadas = @('OneDrive.exe') }
Escribir-Texto /home/claude/prueba/pc1.json (Config-PC 'celular')
$Ajustes = @{ discreto = $false; dns = 'quad9'; bloqueadas = @() }
Escribir-Texto /home/claude/prueba/pc2.json (Config-PC 'celular')
Escribir-Texto /home/claude/prueba/mon.json (Config-PC 'monitor')
Escribir-Texto /home/claude/prueba/cel.json (Config-Celular)
# 2) agregación con respuestas simuladas de la API
$script:paso = 0
function Clash($m,$r) {
  $script:paso++
  if ($script:paso -eq 1) { return '{"downloadTotal":1000,"uploadTotal":200,"connections":[{"id":"a","metadata":{"network":"tcp","destinationIP":"1.2.3.4","destinationPort":"443","host":"www.youtube.com","processPath":"C:\\Program Files\\Google\\Chrome\\chrome.exe"},"upload":100,"download":800,"start":"2026-12-01T10:00:00Z"}]}' }
  return '{"downloadTotal":5000,"uploadTotal":600,"connections":[{"id":"a","metadata":{"network":"tcp","destinationIP":"1.2.3.4","destinationPort":"443","host":"www.youtube.com","processPath":"C:\\Program Files\\Google\\Chrome\\chrome.exe"},"upload":300,"download":3800,"start":"2026-12-01T10:00:00Z"},{"id":"b","metadata":{"network":"udp","destinationIP":"5.6.7.8","destinationPort":"3478","host":"","processPath":"C:\\Users\\x\\AppData\\Discord.exe (x)"},"upload":50,"download":50,"start":"2026-12-01T10:00:01Z"}]}'
}
Medir; Start-Sleep -Milliseconds 300; Medir
$Ajustes = @{ discreto = $true; dns = 'cloudflare'; bloqueadas = @('OneDrive.exe') }
'APPS hoy: ' + (ConvertTo-Json -InputObject (Lista-Apps 'hoy') -Depth 5 -Compress)
'APPS sesion: ' + (ConvertTo-Json -InputObject (Lista-Apps 'sesion') -Depth 5 -Compress)
'HOSTS: ' + (ConvertTo-Json -InputObject (Lista-Hosts 'hoy') -Depth 5 -Compress)
Medir; Start-Sleep -Milliseconds 300; Medir
'TRAFICO: ' + (ConvertTo-Json -InputObject (Resumen-Trafico) -Depth 5 -Compress)
$E.snap = $null
'SIN SNAP: ' + (ConvertTo-Json -InputObject (Resumen-Trafico) -Depth 5 -Compress)
$Seg.integridad = 'sin revisar'; $Ajustes = @{ monitoreo = $true; discreto = $true; dns = 'cloudflare'; bloqueadas = @() }
function Verificar-Paquete($k){ $true }; function Iniciar-PC($m){ "INICIAR $m" }; function Detener-PC {}; function Red-Actual { 'Wi-Fi' }
$Proc.pc = $null; $E.monitorEspera = [datetime]::MinValue
Monitor | Out-Null
'INTEGRIDAD: ' + $Seg.integridad
$DirDiag = '/home/claude/prueba/diag'; Escribir-Diagnostico; Get-Content /home/claude/prueba/diag/estado.json -Raw | ConvertFrom-Json | Select-Object versionApp, revision, trafico | ConvertTo-Json -Depth 5 -Compress
