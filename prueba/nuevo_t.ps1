$env:ProgramData = "/home/claude/prueba/pdn"
Remove-Item -Recurse -Force /home/claude/prueba/pdn -ErrorAction SilentlyContinue
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$i2 = $src.IndexOf('$LectorDias = {'); $f2 = $src.IndexOf('function Cargar-Resumen'); Invoke-Expression $src.Substring($i2, $f2 - $i2)
function Evento($t,$m){ Write-Host "EVENTO $t $m" }
$Fijos = [runspacefactory]::CreateRunspacePool(1, 4); $Fijos.Open()
$Hilos = [hashtable]::Synchronized(@{ parar = $false })
New-Item -ItemType Directory -Force $DirConsumo | Out-Null
# escritura atómica: crea, reemplaza, sin .tmp sobrante
$a = Join-Path $DirConsumo 'x.json'; Escribir-Texto $a '{"v":1}'; Escribir-Texto $a '{"v":2}'
"atomica: $(Get-Content $a -Raw) tmp=$(Test-Path "$a.tmp")"; Remove-Item $a
# cache de huellas
$f = '/tmp/grande.bin'; [IO.File]::WriteAllBytes($f, (New-Object byte[] 5000000))
$Seg.carpeta = 'blindada'
$t0 = Get-Date; $h1 = Huella-Cache $f 'SHA256'; $t1 = ((Get-Date) - $t0).TotalMilliseconds
$t0 = Get-Date; $h2 = Huella-Cache $f 'SHA256'; $t2 = ((Get-Date) - $t0).TotalMilliseconds
[IO.File]::WriteAllBytes($f, (New-Object byte[] 5000001)); $h3 = Huella-Cache $f 'SHA256'
$Seg.carpeta = 'sin blindar'; $h4 = Huella-Cache $f 'SHA256'
"cache: igual=$($h1 -eq $h2) primera=$([int]$t1)ms segunda=$([int]$t2)ms cambia=$($h3 -ne $h1) real=$($h1 -eq (Get-FileHash $f -Algorithm SHA256).Hash.ToLower()) sinBlindar=$($h4 -eq $h3)"
# día ilegible: no se vuelve a pedir
'{"apps":' | Set-Content (Join-Path $DirConsumo '2026-11-20.json')
'{"apps":{"a.exe":{"u":1,"d":2}},"cel":{"u":0,"d":0}}' | Set-Content (Join-Path $DirConsumo '2026-11-21.json')
$r1 = Lista-Historial; "pedidos: cargando=$($r1.cargando) cola=$($Historial.cola.Count)"
for ($i=0; $i -lt 40 -and ($Historial.cola.Count -or $Historial.hilo); $i++) { Revisar-Historial; Start-Sleep -Milliseconds 100 }
$r2 = Lista-Historial; "despues: cargando=$($r2.cargando) cola=$($Historial.cola.Count) ilegibles=$(@($Historial.ilegibles.Keys) -join ',') dias=$(@($r2.dias | % fecha) -join ',')"
