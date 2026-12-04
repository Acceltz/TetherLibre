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
# 2) agregación con respuestas simuladas de la API
$script:paso = 0
function Clash($m,$r) {
  $script:paso++
  if ($script:paso -eq 1) { return '{"downloadTotal":1000,"uploadTotal":200,"connections":[{"id":"a","metadata":{"network":"tcp","destinationIP":"1.2.3.4","destinationPort":"443","host":"www.youtube.com","processPath":"C:\\Program Files\\Google\\Chrome\\chrome.exe"},"upload":100,"download":800,"start":"2026-12-01T10:00:00Z"}]}' }
  return '{"downloadTotal":5000,"uploadTotal":600,"connections":[{"id":"a","metadata":{"network":"tcp","destinationIP":"1.2.3.4","destinationPort":"443","host":"www.youtube.com","processPath":"C:\\Program Files\\Google\\Chrome\\chrome.exe"},"upload":300,"download":3800,"start":"2026-12-01T10:00:00Z"},{"id":"b","metadata":{"network":"udp","destinationIP":"5.6.7.8","destinationPort":"3478","host":"","processPath":"C:\\Users\\x\\AppData\\Discord.exe (x)"},"upload":50,"download":50,"start":"2026-12-01T10:00:01Z"}]}'
}
$Proc.pc = [pscustomobject]@{ HasExited = $false; Id = 1 }   # 10r: Medir solo mide con sing-box corriendo
Medir; Start-Sleep -Milliseconds 300; Medir
"HORAS: " + (($Datos.dia.horas.Keys | Sort-Object | % { "$_=" + ($Datos.dia.horas[$_] | Measure-Object -Sum).Sum }) -join " | ") + " | tipo " + $Datos.dia.horas["chrome.exe"].GetType().Name
$Ajustes = @{ discreto = $true; dns = 'cloudflare'; bloqueadas = @('OneDrive.exe') }
'APPS hoy: ' + (ConvertTo-Json -InputObject (Lista-Apps 'hoy') -Depth 5 -Compress)
'APPS sesion: ' + (ConvertTo-Json -InputObject (Lista-Apps 'sesion') -Depth 5 -Compress)
'HOSTS: ' + (ConvertTo-Json -InputObject (Lista-Hosts 'hoy') -Depth 5 -Compress)
'SESION: ' + $T.sesU + ' / ' + $T.sesD + ' | serie: ' + (ConvertTo-Json -InputObject $E.serie.ToArray() -Compress)
Guardar-Dia; $Datos.dia = $null; Asegurar-Dia
'RECARGA DIA: ' + (ConvertTo-Json -InputObject (Lista-Hosts '7d') -Depth 5 -Compress)
'HMAC: ' + (Hmac 'clave' 'reto')
'Nombre valido: ' + (Nombre-Valido 'OneDrive.exe') + ' ' + (Nombre-Valido 'a";rm.exe') + ' ' + (Nombre-Valido '..\x.exe')
'Iguales: ' + (Iguales 'abc' 'abc') + ' ' + (Iguales 'abc' 'abd') + ' ' + (Iguales 'abc' 'ab')
'Citar: ' + (Citar 'C:\Program Files\x') + ' | ' + (Citar 'simple')
'Tipo-Red: ' + (Tipo-Red 'LTE,Unknown') + ' | ' + (Tipo-Red 'NR') + ' | ' + (Tipo-Red 'HSPA+')
