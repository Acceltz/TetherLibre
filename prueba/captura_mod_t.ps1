# Prueba del módulo captura (10g): se carga por el manifiesto como en el arranque, sin chocar con el núcleo; sus rutas
# responden igual que antes; la conversión a .pcapng va en un hilo con el cuerpo de Guardar-Captura (pktmon falso),
# la tarea avisa al terminar, al cerrar se guarda la captura en curso y el núcleo ya no tiene nada de la captura.
$env:SystemRoot = "/tmp/sinwin"; $env:ProgramData = "/home/claude/prueba/pdcap"
$R = '/tmp/raizCap'
Remove-Item -Recurse -Force $R, $env:ProgramData -ErrorAction SilentlyContinue
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'$R'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
$i3 = $src.IndexOf('# ======================= Inicio con Windows'); $f3 = $src.IndexOf('# ======================= Actualizaciones en caliente')
Invoke-Expression $src.Substring($i3, $f3 - $i3)
foreach ($x in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] -and $args[0].Left.Extent.Text -eq '$EnviarArchivo' }, $false)) { Invoke-Expression $x.Extent.Text }
$Fijos = [runspacefactory]::CreateRunspacePool(1, 4); $Fijos.Open()
$script:fallas = 0
function Ver([string]$caso, $ok, $det = '') { if ($ok) { "OK    $caso" } else { $script:fallas++; "FALLA $caso  $det" } }
$script:eventos = New-Object Collections.ArrayList
function Evento($t, $m) { [void]$script:eventos.Add("$t $m") }
New-Item -ItemType Directory -Force $DirDatos, (Join-Path $R 'scripts/modulos') | Out-Null

# 1) Reglas del módulo y núcleo sin la captura
$archivo = '/home/claude/kit/TetherLibre/scripts/modulos/captura.ps1'
$modAst = [Management.Automation.Language.Parser]::ParseInput([IO.File]::ReadAllText($archivo).TrimStart([char]0xFEFF), [ref]$null, [ref]$null)
$delMod = @($modAst.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
$llamadas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Select-Object -Unique)
Ver 'el núcleo no llama funciones del módulo' (@($delMod | Where-Object { $llamadas -contains $_ }).Count -eq 0) ''
$definidas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
Ver 'el módulo no repite funciones del núcleo' (@($delMod | Where-Object { $definidas -contains $_ }).Count -eq 0) ''
$sueltas = @($modAst.EndBlock.Statements | Where-Object { $_ -isnot [Management.Automation.Language.FunctionDefinitionAst] })
Ver 'el módulo solo tiene funciones y Registrar-Modulo' ($sueltas.Count -eq 1 -and $sueltas[0].Extent.Text -like 'Registrar-Modulo*') ''
Ver 'ya no quedan funciones, guion ni rutas de la captura en el núcleo' (-not ($src -cmatch '\$GuardarCaptura|function (Iniciar|Detener|Revisar|Estado)-Captura|''(GET|POST) /api/captura|Revisar-Captura|capturaError')) ''
$fin2 = $src.Substring($src.LastIndexOf('} finally {'))
Ver 'al cerrar, los módulos paran antes que la prioridad y que Detener-Todo' ($fin2.IndexOf("Llamar-Modulos 'parar'") -gt 0 -and $fin2.IndexOf("Llamar-Modulos 'parar'") -lt $fin2.IndexOf('Desactivar-Prioridad') -and $fin2.IndexOf('Desactivar-Prioridad') -lt $fin2.IndexOf('Detener-Todo')) ''
Ver 'el arranque sigue apagando una captura que quedó encendida' ($src.Contains("'captura-activa.txt'; if ((Test-Path `$ca)") -and $src.Contains("[void](Ejecutar `$Pktmon @('stop') 30000)")) ''

# 2) Carga real por el manifiesto
[IO.File]::WriteAllBytes((Join-Path $R 'scripts/modulos/captura.ps1'), [IO.File]::ReadAllBytes($archivo))
[IO.File]::WriteAllText((Join-Path $R $ArchManifiesto), (ConvertTo-Json @{ archivos = @{ 'scripts\modulos\captura.ps1' = (Huella-Archivo (Join-Path $R 'scripts/modulos/captura.ps1')) } }))
try { foreach ($x in @(Modulos-Manifiesto)) { $ModuloCargando = $x.nombre; . ([scriptblock]::Create((Leer-Modulo $x))) } } catch { "error al cargar: $($_.Exception.Message)" }
$ModuloCargando = ''; $mod = $Modulos['captura']
Ver 'se carga por el manifiesto con sus rutas, tarea, diagnóstico y parar' ($mod -and -not $mod.error -and (@($mod.rutas.Keys | Sort-Object) -join ',') -eq 'GET /api/captura,GET /api/captura/archivo,POST /api/captura' -and @($mod.tareas).Count -eq 1 -and $mod.diagnostico -and $mod.parar) ''

# 3) Rutas
$script:resp = $null; $script:dif = $null
function Json($ctx, $o, $codigo = 200) { $script:resp = @{ o = $o; c = $codigo } }
function Diferir($ctx, $guion, $argumentos, $fin, $dato) { $script:dif = @{ ctx = $ctx; guion = $guion; args = $argumentos; fin = $fin; dato = $dato } }
New-Item -ItemType Directory -Force $DirCapturas | Out-Null; [IO.File]::WriteAllBytes((Join-Path $DirCapturas 'Captura 1.pcapng'), [byte[]](1..50))
& $mod.rutas['GET /api/captura'] 'CTX' @{} $null
Ver 'GET /api/captura: estado y archivos' ($resp.c -eq 200 -and $resp.o.estado -eq 'apagada' -and @($resp.o.archivos).Count -eq 1 -and $resp.o.archivos[0].nombre -eq 'Captura 1.pcapng' -and $resp.o.carpeta -eq $DirCapturas) (ConvertTo-Json -Compress $resp.o)
& $mod.rutas['POST /api/captura'] 'CTX' @{} @{ accion = 'rm -rf' }
Ver 'POST con acción inválida: 400' ($resp.c -eq 400 -and $resp.o.error -eq 'acción inválida') ''
& $mod.rutas['POST /api/captura'] 'CTX' @{} @{ accion = 'iniciar' }
Ver 'POST iniciar sin pktmon: 400 con el motivo' ($resp.c -eq 400 -and $resp.o.error -like 'Este Windows no tiene pktmon*' -and $Captura.estado -eq 'apagada') ''
& $mod.rutas['GET /api/captura/archivo'] 'CTX' @{ n = '../x.pcapng' } $null
Ver 'archivo con nombre no válido: 400' ($resp.c -eq 400) ''
& $mod.rutas['GET /api/captura/archivo'] 'CTX' @{ n = 'otra.pcapng' } $null
Ver 'archivo que no existe: 404' ($resp.c -eq 404) ''
$grande = Join-Path $DirCapturas 'grande.pcapng'
$fs = [IO.File]::Create($grande); $fs.SetLength(200MB); $fs.Close(); $script:resp = $null; $script:dif = $null
& $mod.rutas['GET /api/captura/archivo'] 'CTX' @{ n = 'grande.pcapng' } $null
Ver 'archivo de 200 MB justos: se entrega' ($null -eq $resp -and $dif.args[2] -eq $grande) ''
$fs = [IO.File]::OpenWrite($grande); $fs.SetLength(200MB + 1); $fs.Close()
& $mod.rutas['GET /api/captura/archivo'] 'CTX' @{ n = 'grande.pcapng' } $null
Ver 'archivo de más de 200 MB: 413' ($resp.c -eq 413) ''; Remove-Item $grande
$script:resp = $null
& $mod.rutas['GET /api/captura/archivo'] 'CTX' @{ n = 'Captura 1.pcapng' } $null
Ver 'archivo que existe: lo entrega un hilo (Diferir con $EnviarArchivo y su ruta)' ($null -eq $resp -and $dif.guion -eq $EnviarArchivo -and $dif.args[0] -like '*function Responder*' -and $dif.args[1] -eq 'CTX' -and $dif.args[2] -eq (Join-Path $DirCapturas 'Captura 1.pcapng')) ''

# 4) Guardar: el hilo corre Guardar-Captura con un pktmon falso; la tarea del módulo avisa al terminar
$falso = '/tmp/pktmonFalso.sh'
$registro = '/tmp/pktmonFalso.log'
function Pktmon-Falso([int]$codigo) { [IO.File]::WriteAllText($falso, "#!/bin/sh`necho `"`$*`" >> $registro`ncase `"`$1`" in stop|filter|start) exit 0;; esac`nif [ `"`$1`" = etl2pcap ]; then [ $codigo -eq 0 ] && printf PCAP > `"`$4`"; exit $codigo; fi`nexit 1`n"); chmod +x $falso }
$Pktmon = $falso; $activa = Join-Path $DirDatos 'captura-activa.txt'
function Activa { if (Test-Path $activa) { [IO.File]::ReadAllText($activa).Trim() } else { 'falta' } }
function Esperar { $t0 = Get-Date; while ($Captura.estado -ne 'apagada' -and ((Get-Date) - $t0).TotalSeconds -lt 30) { Start-Sleep -Milliseconds 200 } }
Pktmon-Falso 0; Remove-Item $registro -ErrorAction SilentlyContinue; $script:eventos.Clear()
& $mod.rutas['POST /api/captura'] 'CTX' @{} @{ accion = 'iniciar' }
$arranque = "start --capture --comp nics --pkt-size 0 --file-name $($Captura.etl) --file-size 300 --log-mode circular"
Ver 'iniciar: graba, anota captura-activa en 1, avisa y arranca pktmon con sus argumentos' ($resp.c -eq 200 -and $Captura.estado -eq 'grabando' -and (Activa) -eq '1' -and $script:eventos -contains 'info Captura de paquetes iniciada' -and @(Get-Content $registro) -contains $arranque) ((@(Get-Content $registro) -join ' | ') + " / $($Captura.estado)")
& $mod.rutas['POST /api/captura'] 'CTX' @{} @{ accion = 'iniciar' }
Ver 'iniciar dos veces: 400' ($resp.c -eq 400 -and $resp.o.error -eq 'Ya hay una captura en curso.') ''
$Captura.desde = Get-Date '2026-12-03 10:20:30'; $script:eventos.Clear()
& $mod.rutas['POST /api/captura'] 'CTX' @{} @{ accion = 'detener' }
$esperado = Join-Path $DirCapturas 'Captura 2026-12-03 10-20-30.pcapng'
Esperar; Correr-Tareas
Ver 'detener: captura-activa en 0, el hilo convierte, deja el archivo y la tarea avisa' ($resp.c -eq 200 -and (Activa) -eq '0' -and $Captura.estado -eq 'apagada' -and (Test-Path -LiteralPath $esperado) -and $Captura.ultimo -eq $esperado -and -not $Captura.error -and $null -eq $Captura.hilo -and $script:eventos -contains "info Captura guardada en $esperado") (($script:eventos -join ' | ') + " / $($Captura.error)")
Pktmon-Falso 3
$Captura.estado = 'grabando'; $Captura.desde = Get-Date '2026-12-03 11:00:00'; $script:eventos.Clear()
[void](Detener-Captura); Esperar; Start-Sleep -Milliseconds 1200; Correr-Tareas
Ver 'si pktmon falla: error y aviso de error' ($Captura.error -like 'No se pudo convertir la captura.*' -and @($script:eventos | Where-Object { $_ -like 'error No se pudo convertir*' }).Count -eq 1) (($script:eventos -join ' | '))
$d = Partes-Modulos 'diagnostico'
Ver 'diagnóstico: estado y error de la captura' ($d.captura.estado -eq 'apagada' -and $d.captura.error -like 'No se pudo convertir*') (ConvertTo-Json -Compress $d)

# 5) Al cerrar el motor, una captura en curso se guarda
Pktmon-Falso 0
$Captura.estado = 'grabando'; $Captura.desde = Get-Date '2026-12-03 12:00:00'; $Captura.error = ''
$null = Llamar-Modulos 'parar'
Ver 'parar: guarda la captura en curso antes de cerrar' ($Captura.estado -eq 'apagada' -and (Test-Path -LiteralPath (Join-Path $DirCapturas 'Captura 2026-12-03 12-00-00.pcapng')) -and -not $mod.error) $mod.error
"FALLAS: $script:fallas"
