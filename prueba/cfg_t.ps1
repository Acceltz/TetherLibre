$env:ProgramData = "/home/claude/prueba/pdc"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/raiz'"))
$Modulos['prioridad'] = @{ nombre = 'prioridad' }   # desde 10n, el regulador y las salidas del Wi-Fi piden el módulo prioridad
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$Ses.usuario = Aleatorio 12; $Ses.clave = Aleatorio 24; $Ses.api = Aleatorio 32
$PuertoNcsi = 51234
$Ajustes = @{ discreto = $true; dns = 'cloudflare'; bloqueadas = @('OneDrive.exe'); quicTcp = $true; torrentCel = $false }
New-Item -ItemType Directory -Force $DirDatos | Out-Null
Escribir-Texto /tmp/c1.json (Config-PC 'celular')
$Ajustes = @{ discreto = $false; dns = 'quad9'; bloqueadas = @(); torrentCel = $true }
Escribir-Texto /tmp/c2.json (Config-PC 'celular')
Escribir-Texto /tmp/c3.json (Config-PC 'monitor')
Escribir-Texto /tmp/c4.json (Config-Celular)
