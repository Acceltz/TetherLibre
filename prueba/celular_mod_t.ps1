# Prueba del módulo celular (10l): se carga por el manifiesto sin chocar con el núcleo; su tarea (por Correr-Tareas) lanza el
# lector del consumo por aplicación en su hilo y lo vuelve a lanzar si termina; /api/estado y el diagnóstico traen «celApps»
# solo con el módulo; la conexión con el celular y $CelApps siguen en el núcleo.
$env:SystemRoot = "/tmp/sinwin"; $env:ProgramData = "/home/claude/prueba/pdce"
$R = '/tmp/raizCe'
Remove-Item -Recurse -Force $R, $env:ProgramData, /tmp/fakeadb_n -ErrorAction SilentlyContinue
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'$R'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
$i3 = $src.IndexOf('# ======================= Inicio con Windows'); $f3 = $src.IndexOf('# ======================= Actualizaciones en caliente')
Invoke-Expression $src.Substring($i3, $f3 - $i3)
$script:fallas = 0
function Ver([string]$caso, $ok, $det = '') { if ($ok) { "OK    $caso" } else { $script:fallas++; "FALLA $caso  $det" } }
$script:eventos = @(); function Evento($t, $m) { $script:eventos += "$t $m" }
$script:cron = @(); function Cronometrar([string]$que, $reloj) { $script:cron += $que }
$Fijos = [runspacefactory]::CreateRunspacePool(1, 4); $Fijos.Open(); $Hilos = [hashtable]::Synchronized(@{ parar = $false })
$AdbExe = '/home/claude/kit/TetherLibre/prueba/fakeadb_netstats.sh'
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo, $DirDiag, (Join-Path $R 'scripts/modulos') | Out-Null
function Esperar([scriptblock]$cond) { $n = 0; while (-not (& $cond) -and $n -lt 80) { Start-Sleep -Milliseconds 100; $n++ } }

# 1) Reglas del módulo y núcleo sin el lector
$archivo = '/home/claude/kit/TetherLibre/scripts/modulos/celular.ps1'
$modAst = [Management.Automation.Language.Parser]::ParseInput([IO.File]::ReadAllText($archivo).TrimStart([char]0xFEFF), [ref]$null, [ref]$null)
$delMod = @($modAst.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
$llamadas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Select-Object -Unique)
Ver 'el núcleo no llama funciones del módulo' (@($delMod | Where-Object { $llamadas -contains $_ }).Count -eq 0) ''
$definidas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
Ver 'el módulo no repite funciones del núcleo' (@($delMod | Where-Object { $definidas -contains $_ }).Count -eq 0) ''
Ver 'el módulo trae el lector y su función anidada' ((($delMod | Sort-Object) -join ',') -eq 'Correr-AdbApps,Lector-CelApps') ($delMod -join ',')
$sueltas = @($modAst.EndBlock.Statements | Where-Object { $_ -isnot [Management.Automation.Language.FunctionDefinitionAst] })
Ver 'el módulo solo tiene funciones y Registrar-Modulo' ($sueltas.Count -eq 1 -and $sueltas[0].Extent.Text -like 'Registrar-Modulo*') ''
Ver 'el núcleo ya no tiene el lector ni «celApps» en el estado y el diagnóstico' (-not ($src -cmatch '\$LectorCelApps|celApps = \[ordered\]|Hilos\.celApps')) ''
Ver 'siguen en el núcleo $CelApps y su encendido al conectar y apagado al detener' ($src.Contains('$CelApps = [hashtable]::Synchronized(') -and $src.Contains('$CelApps.serial = [string]$S.serial; $CelApps.activo = $true') -and $src.Contains('$CelApps.activo = $false')) ''

# 2) Carga real por el manifiesto
[IO.File]::WriteAllBytes((Join-Path $R 'scripts/modulos/celular.ps1'), [IO.File]::ReadAllBytes($archivo))
[IO.File]::WriteAllText((Join-Path $R $ArchManifiesto), (ConvertTo-Json @{ archivos = @{ 'scripts\modulos\celular.ps1' = (Huella-Archivo (Join-Path $R 'scripts/modulos/celular.ps1')) } }))
try { foreach ($x in @(Modulos-Manifiesto)) { $ModuloCargando = $x.nombre; . ([scriptblock]::Create((Leer-Modulo $x))) } } catch { "error al cargar: $($_.Exception.Message)" }
$ModuloCargando = ''; $mod = $Modulos['celular']
Ver 'se carga por el manifiesto con una tarea, estado y diagnóstico' ($mod -and -not $mod.error -and @($mod.tareas).Count -eq 1 -and $mod.estado -and $mod.diagnostico -and -not $mod.rutas -and -not $mod.ajustes) ''

# 3) Estado antes de conectar
$e0 = Partes-Modulos 'estado'; $d0 = Partes-Modulos 'diagnostico'
Ver 'el estado y el diagnóstico traen «celApps» apagado' (@($e0.Keys) -ccontains 'celApps' -and @($d0.Keys) -ccontains 'celApps' -and $e0.celApps.activo -eq $false -and $d0.Contains('celApps') -and $d0.celApps.activo -eq $false) (ConvertTo-Json -Compress $e0)

# 4) La tarea lanza el lector; con el celular conectado, el consumo llega al estado y al diagnóstico
Correr-Tareas; $h1 = $Hilos.celApps
Ver 'la tarea lanza el lector en un hilo y se anota como Lector-CelApps' ($h1 -and -not $h1.asinc.IsCompleted -and $script:cron -contains 'Lector-CelApps') ($script:cron -join ',')
$CelApps.serial = 'ABC'; $CelApps.activo = $true
Esperar { $CelApps.t }
Ver 'la primera lectura fija la base' ($CelApps.t -and @($CelApps.base.Keys).Count -gt 0 -and -not $CelApps.error) "t=$($CelApps.t) error=$($CelApps.error)"
Start-Sleep -Milliseconds 1100; Correr-Tareas
Ver 'mientras corre no lanza otro' ([object]::ReferenceEquals($h1, $Hilos.celApps)) ''
$Hilos.parar = $true; Esperar { $h1.asinc.IsCompleted }; $Hilos.parar = $false
Start-Sleep -Milliseconds 1100; Correr-Tareas
Ver 'si el hilo terminó, lo vuelve a lanzar' ($Hilos.celApps -and -not [object]::ReferenceEquals($h1, $Hilos.celApps) -and -not $mod.error) $mod.error
# La primera lectura fija la base; la del hilo nuevo trae el consumo desde entonces.
Esperar { @($CelApps.lista).Count -gt 0 }
$e1 = Partes-Modulos 'estado'; $d1 = Partes-Modulos 'diagnostico'
Ver 'el consumo por aplicación llega al estado' ($e1.celApps.activo -and @($e1.celApps.lista).Count -gt 0 -and $e1.celApps.t -and -not $e1.celApps.error) (ConvertTo-Json -Compress -Depth 4 $e1)
Ver 'y al diagnóstico, en texto' (@($d1.celApps.lista).Count -gt 0 -and [string]@($d1.celApps.lista)[0] -match ' MB \(bajada ') ([string]@($d1.celApps.lista)[0])

# 5) Sin el módulo
$Hilos.parar = $true; Esperar { $Hilos.celApps.asinc.IsCompleted }; $Hilos.parar = $false
$Modulos.Remove('celular'); $h2 = $Hilos.celApps
Start-Sleep -Milliseconds 1100; Correr-Tareas
$e2 = Partes-Modulos 'estado'; $d2 = Partes-Modulos 'diagnostico'
Ver 'sin el módulo no hay «celApps» en el estado ni en el diagnóstico' (-not $e2.Contains('celApps') -and -not $d2.Contains('celApps')) ''
Ver 'sin el módulo nadie lanza el lector' ([object]::ReferenceEquals($h2, $Hilos.celApps)) ''
$Fijos.Close()
"FALLAS: $script:fallas"
