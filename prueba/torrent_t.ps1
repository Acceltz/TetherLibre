# Aislar torrents: reglas del cortafuegos según los ajustes (cortafuegos simulado) y regla de sing-box por nombre.
$env:ProgramData = "/home/claude/prueba/pdt"
$env:SystemRoot = "/tmp/sinwin"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/off/raiz'"))
$Modulos['prioridad'] = @{ nombre = 'prioridad' }   # desde 10n, el regulador y las salidas del Wi-Fi piden el módulo prioridad
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo | Out-Null
$i2 = $src.IndexOf('$NombresTorrent = '); $f2 = $src.IndexOf('function Programas-Torrent'); Invoke-Expression $src.Substring($i2, $f2 - $i2)
$FW = @{}; $script:consultas = 0
function Get-NetFirewallRule { param($Group, $ErrorAction) $script:consultas++; $l = @($FW.Values | Where-Object { $_.Group -eq $Group }); if (-not $l.Count) { throw 'No hay reglas' }; $l }
function New-NetFirewallRule { param($Name, $DisplayName, $Group, $Direction, $Program, $Action, $Profile, $RemoteAddress, $ErrorAction) $FW[$Name] = [pscustomobject]@{ Name = $Name; DisplayName = $DisplayName; Group = $Group; Direction = $Direction; Remote = ($RemoteAddress -join ',') } }
function Remove-NetFirewallRule { param($Name, $ErrorAction) $FW.Remove($Name) }
# El cortafuegos va en un hilo (Diferir): aquí corre en el acto, con el cortafuegos simulado.
function Diferir($ctx, $guion, $argumentos, $fin, $dato, $pool) { $script:pools += , $pool; $sal = @{}; & $guion $sal @argumentos; if ($fin) { & $fin $ctx $sal $dato } }
$script:pools = @()
function Evento($t, $m) { "EVENTO $t $m" | Write-Host }
function Ruta-App($a, $r) { return "C:\Programas\$a" }
function Clash($m, $r) { "CLASH $m $r" | Write-Host }
$Ajustes = Cargar-Ajustes; "ajustes de fábrica: $(ConvertTo-Json $Ajustes.torrent -Compress)"
Asegurar-Dia
[void](Sumar $Datos.dia.apps 'qbittorrent.exe' 300MB 900MB); [void](Sumar $Datos.dia.apps 'chrome.exe' 1MB 1MB); [void](Sumar $Datos.dia.apps 'raro.exe' 1MB 5MB)
$cv = Sumar $Datos.dia.conv 'udp|1.2.3.4|6881' 1 1; $cv.p = 'bittorrent'; $cv.apps = @('raro.exe', 'firefox.exe')
"programas: $((Programas-Torrent) -join ',')"
Aplicar-Torrents $true; "todo apagado → reglas: $($FW.Count) | consultas: $script:consultas | estado: $(ConvertTo-Json $E.torrent -Compress)"
Aplicar-Torrents $true; "segunda vez sin nada encendido → consultas: $script:consultas"
$Ajustes.torrent = Torrent-Valido @{ lan = $true; entrantes = $true; limite = 0 }; Aplicar-Torrents $true
"lan+entrantes → $($FW.Count) reglas: " + (($FW.Values | Sort-Object Name | % { "$($_.DisplayName)[$($_.Direction)$(if ($_.Remote) { ' ' + $_.Remote.Substring(0,10) })]" }) -join ' | ')
$Ajustes.torrent = Torrent-Valido @{ lan = $false; entrantes = $true; limite = 500 }; Aplicar-Torrents $true
"límite 500 MB con 1,2 GB usados → $($FW.Count) reglas: " + (($FW.Values | Sort-Object Name | % { $_.DisplayName }) -join ' | ') + " | tope=$($E.torrent.tope) mb=$($E.torrent.mb) alertas=$($E.alertas.Count)"
$Ajustes.torrent = Torrent-Valido @{ lan = $false; entrantes = $false; limite = 0 }; Aplicar-Torrents $true; "todo apagado de nuevo → reglas: $($FW.Count)"
"valores raros: $(ConvertTo-Json (Torrent-Valido @{ lan = 'x'; entrantes = 1; limite = '-5' }) -Compress) $(ConvertTo-Json (Torrent-Valido @{ limite = 'abc' }) -Compress)"
$Ajustes.torrentCel = $false; $PuertoCanal = 1; $Ses.usuario = 'u'; $Ses.clave = 'c'; $cfg = Config-PC 'celular' | ConvertFrom-Json
"sing-box (torrent fuera del celular): " + (($cfg.route.rules | ? { $_.protocol -eq 'bittorrent' -or ($_.process_name -and ($_.process_name -contains 'qbittorrent.exe')) } | % { ConvertTo-Json $_ -Compress }) -join ' ; ')
