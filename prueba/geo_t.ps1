# Base de países: sin red falla con su motivo; con un archivo servido localmente se guarda y la API lo entrega.
$env:ProgramData = "/home/claude/prueba/pdg"
$env:SystemRoot = "/tmp/sinwin"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/off/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$Fijos = [runspacefactory]::CreateRunspacePool(1, 4); $Fijos.Open()
if (Test-Path $ArchGeo) { Remove-Item $ArchGeo }
"1) primera vez: $(Pedir-Geo)"
$t0 = Get-Date; while (-not $Geo.hilo.asinc.IsCompleted -and ((Get-Date) - $t0).TotalSeconds -lt 150) { Start-Sleep -Milliseconds 300 }
"2) al terminar: $(Pedir-Geo) | error: $($Geo.error)"
"3) reintento inmediato (espera 2 min): $(Pedir-Geo)"
# archivo válido puesto a mano
$csv = "1.0.0.0,1.0.0.255,AU`n1.0.1.0,1.0.3.255,CN`n2001:200::,2001:200:ffff:ffff:ffff:ffff:ffff:ffff,JP`n" * 4000
$ms = New-Object IO.MemoryStream; $gz = New-Object IO.Compression.GZipStream($ms, [IO.Compression.CompressionMode]::Compress); $b = [Text.Encoding]::UTF8.GetBytes($csv); $gz.Write($b, 0, $b.Length); $gz.Close()
New-Item -ItemType Directory -Force (Split-Path $ArchGeo) | Out-Null; [IO.File]::WriteAllBytes($ArchGeo, $ms.ToArray())
"4) con base: $(Pedir-Geo) ($((Get-Item $ArchGeo).Length) bytes)"
