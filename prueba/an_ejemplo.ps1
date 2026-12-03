$env:ProgramData = "/home/claude/prueba/pd"
$env:SystemRoot = "/tmp/sinwin"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo | Out-Null
function Evento($t,$m){ }
$hoy = (Get-Date).ToString('yyyy-MM-dd')
Copy-Item '/home/claude/prueba/subida/diagnostico/revision 2026-12-02 01-04/2026-12-02.json' (Archivo-Dia $hoy) -Force
$Datos.dia = $null; Asegurar-Dia
$o = [ordered]@{ protocolos = (Lista-Protocolos); conversaciones = (Lista-Conversaciones); extremos = (Lista-Extremos) }
[IO.File]::WriteAllText('/home/claude/dev/pruebas9k/an_ejemplo.json', (ConvertTo-Json -InputObject $o -Depth 6 -Compress))
"protos: $($o.protocolos.Count) conv: $($o.conversaciones.Count) ext: $($o.extremos.Count)"
