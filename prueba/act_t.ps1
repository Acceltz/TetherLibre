$env:SystemRoot = "/tmp/sinwin"; $env:ProgramData = "/home/claude/prueba/pd"
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/tmp/raizT'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$i2 = $src.IndexOf('# ======================= Inicio con Windows'); $f2 = $src.IndexOf('# ======================= Actualizaciones en caliente')
Invoke-Expression $src.Substring($i2, $f2 - $i2)
function Evento($t,$m){ "EVENTO $t $m" | Write-Host }
New-Item -ItemType Directory -Force $DirDatos | Out-Null
$Actualizables = $Actualizables | ForEach-Object { $_ -replace '\\', '/' }
Preparar-Actualizacion
New-Item -ItemType Directory -Force /tmp/raizT/ui | Out-Null; Set-Content /tmp/raizT/ui/app.js 'viejo'; Set-Content /tmp/raizT/LEEME.txt 'igual'
Set-Content /tmp/raizT/actualizacion/ui/app.js 'nuevo'; Set-Content /tmp/raizT/actualizacion/LEEME.txt 'igual'
'pendientes: ' + (((Revisar-Pendientes).lista | % { $_.archivo }) -join ', ')
$h = @{}; foreach ($x in @((Revisar-Pendientes).lista)) { $h[$x.archivo] = Huella-Archivo (Join-Path $DirActualizacion $x.archivo) }
Set-Content /tmp/raizT/actualizacion/ui/app.js 'cambiado-despues'
'aplicar con archivo cambiado: ' + [string](Aplicar-Actualizacion $h) + ' | destino: ' + (Get-Content /tmp/raizT/ui/app.js)
$h = @{}; foreach ($x in @((Revisar-Pendientes).lista)) { $h[$x.archivo] = Huella-Archivo (Join-Path $DirActualizacion $x.archivo) }
'aplicar aceptado: [' + [string](Aplicar-Actualizacion $h) + '] | destino: ' + (Get-Content /tmp/raizT/ui/app.js) + ' | pendientes ahora: ' + @((Revisar-Pendientes).lista).Count
'aplicar sin pendientes: ' + (Aplicar-Actualizacion @{})
New-Item -ItemType Directory -Force /tmp/raizT/actualizacion/scripts | Out-Null
Set-Content /tmp/raizT/actualizacion/scripts/servidor.ps1 "`$VersionApp = '2099.01.01.1'"
'motor sin exe de otra versión: ' + (Pedir-Actualizacion)
Remove-Item /tmp/raizT/actualizacion/scripts/servidor.ps1
try { Estado-Inicio | ConvertTo-Json -Compress } catch { 'estado-inicio (Linux): ' + $_.Exception.Message }
