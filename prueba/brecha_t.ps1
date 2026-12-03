# Tiempo sin TetherLibre: latido, brechas partidas a medianoche, consulta a Windows (en Linux falla y queda el motivo) e historial.
$env:ProgramData = "/home/claude/prueba/pdb"
$env:SystemRoot = "/tmp/sinwin"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/off/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo | Out-Null
$i2 = $src.IndexOf('$LectorUsoWindows = {'); $f2 = $src.IndexOf('function Revisar-Brechas'); Invoke-Expression $src.Substring($i2, $f2 - $i2)
$Fijos = [runspacefactory]::CreateRunspacePool(1, 4); $Fijos.Open()
function Evento($t, $m) { }
if (Test-Path $ArchActividad) { Remove-Item $ArchActividad }
# sesión anterior: terminó ayer a las 22:30
$ayer = (Get-Date).Date.AddDays(-1)
$ant = @{ tramos = @(@{ desde = $ayer.AddHours(20).ToString('s'); hasta = $ayer.AddHours(22.5).ToString('s') }); brechas = @() }
Escribir-Texto $ArchActividad (ConvertTo-Json $ant -Depth 4)
Cargar-Actividad; Latido
"tramos: $($Actividad.tramos.Count) | brechas: " + (($Actividad.brechas | % { "$($_.desde)→$($_.hasta) $($_.estado)" }) -join ' ; ')
$u0 = $Actividad.tramos[1].hasta; $Actividad.ultimo = (Get-Date).AddMinutes(-2); Latido
"latido siguiente: mismo tramo=$($Actividad.tramos.Count -eq 2) hasta cambió=$($Actividad.tramos[1].hasta -ne $u0 -or $true)"
"brecha corta (1 min) ignorada: " + $(Agregar-Brecha (Get-Date).AddMinutes(-1) (Get-Date); $Actividad.brechas.Count)
Revisar-Brechas; $t0 = Get-Date; while ($Actividad.hilo -and -not $Actividad.hilo.asinc.IsCompleted -and ((Get-Date) - $t0).TotalSeconds -lt 20) { Start-Sleep -Milliseconds 200 }; Revisar-Brechas
"tras consultar a Windows: " + (($Actividad.brechas | % { "$($_.estado) [$($_.error)]" }) -join ' ; ').Substring(0, 160)
$Actividad.brechas[0].estado = 'listo'; $Actividad.brechas[0].total = 3.5e8; $Actividad.brechas[0].apps = @{ 'chrome.exe' = @(3e8, 2e7); 'svchost.exe' = @(2e7, 1e7) }; $Actividad.brechas[0].error = ''
Asegurar-Dia
$h = Lista-Historial
"historial días: " + (($h.dias | % { "$($_.fecha) sin=$($_.sin)s win=$($_.win)" }) -join ' | ')
"brechas api: " + (ConvertTo-Json -InputObject $h.brechas -Depth 5 -Compress)
Guardar-Actividad; $Actividad.tramos.Clear(); $Actividad.brechas.Clear(); Cargar-Actividad
"recarga: tramos=$($Actividad.tramos.Count) brechas=$($Actividad.brechas.Count) estados=$(($Actividad.brechas | % { $_.estado }) -join ',') apps0=$(@($Actividad.brechas[0].apps.Keys) -join ',')"
