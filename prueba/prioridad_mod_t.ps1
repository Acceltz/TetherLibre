# Prueba del módulo prioridad (10k): se carga por el manifiesto sin chocar con el núcleo; sus tareas (por Correr-Tareas)
# corren el reparto de las redes y luego la prioridad, con sus errores donde antes; /api/estado y el diagnóstico traen
# «prioridad» y «dosRedes» solo con el módulo; POST /api/ajustes (ruta real) apaga el Ahorro de datos y suelta el límite
# activo; al cerrar suelta la prioridad. El regulador, Red-Alterna, Restaurar-Ahorro y los ajustes siguen en el núcleo.
$env:SystemRoot = "/tmp/sinwin"; $env:ProgramData = "/home/claude/prueba/pdpm"
$R = '/tmp/raizPm'
Remove-Item -Recurse -Force $R, $env:ProgramData -ErrorAction SilentlyContinue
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
$script:adb = @(); function Adb([string[]]$a, [int]$ms) { $script:adb += ($a -join ' '); return @{ codigo = 0; texto = '' } }
function Reaplicar { $script:reaplicado++ }; $script:reaplicado = 0
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo, $DirDiag, (Join-Path $R 'scripts/modulos') | Out-Null

# 1) Reglas del módulo y núcleo sin la prioridad ni el reparto de las redes
$archivo = '/home/claude/kit/TetherLibre/scripts/modulos/prioridad.ps1'
$modAst = [Management.Automation.Language.Parser]::ParseInput([IO.File]::ReadAllText($archivo).TrimStart([char]0xFEFF), [ref]$null, [ref]$null)
$delMod = @($modAst.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
$llamadas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Select-Object -Unique)
Ver 'el núcleo no llama funciones del módulo' (@($delMod | Where-Object { $llamadas -contains $_ }).Count -eq 0) (@($delMod | Where-Object { $llamadas -contains $_ }) -join ',')
$definidas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
Ver 'el módulo no repite funciones del núcleo' (@($delMod | Where-Object { $definidas -contains $_ }).Count -eq 0) ''
$esperadas = 'Activar-Prioridad,Ajustar-Limite,Anotar-Partida,Aplicar-Tope,Capacidad-Medida,Capacidad-Red,Cola-Red,Desactivar-Prioridad,Detectar-Juego,Empezar-Partida,Escribir-Partida,Estado-Prioridad,Estado-Redes,Icmp-Celular,Icmp-Pc,Icono-Juego,Limite-Alcanzado,Limites-Iniciales,Mediana-De,Metricas-Enlace,Mover-Conexiones,Muestras-Vivas,Nombre-Red,Nombre-Wifi,Pisos,Poner-Ahorro,Poner-Selector,Proceso-AlFrente,Prueba-Internet,Puente-De,Red-Compartida,Revisar-Prioridad,Revisar-Redes,Revisar-Saturacion,Rotar-Partidas,Serie-Segundos,Soltar-Limite,Soltar-Selector,Techo-Red,Terminar-Partida,Texto-Vel,Top-Apps,Trafico-Wifi,Wifi-Medido'
Ver 'el módulo trae la prioridad, las partidas y las dos redes' ((($delMod | Sort-Object) -join ',') -eq $esperadas) (($delMod | Sort-Object) -join ',')
$sueltas = @($modAst.EndBlock.Statements | Where-Object { $_ -isnot [Management.Automation.Language.FunctionDefinitionAst] })
Ver 'el módulo solo tiene funciones y Registrar-Modulo' ($sueltas.Count -eq 1 -and $sueltas[0].Extent.Text -like 'Registrar-Modulo*') ''
Ver 'el núcleo ya no tiene sus guiones de hilo ni «prioridad»/«dosRedes» en el estado y el diagnóstico' (-not ($src -cmatch '\$PruebaInternet|\$MedidorRedes|= \(Estado-(Prioridad|Redes)\)')) ''
Ver 'siguen en el núcleo el regulador, Red-Alterna, Restaurar-Ahorro y los ajustes' (@('Cargar-Puente', 'Iniciar-Puente', 'Parar-Puente', 'Red-Alterna', 'Restaurar-Ahorro', 'Manual-Valido' | Where-Object { $definidas -notcontains $_ }).Count -eq 0 -and $src.Contains("`$CodigoPuente = @'") -and $src.Contains('$Ajustes.prioManual = Manual-Valido (A-Tabla $cuerpo.prioManual)')) ''

# 2) Carga real por el manifiesto
[IO.File]::WriteAllBytes((Join-Path $R 'scripts/modulos/prioridad.ps1'), [IO.File]::ReadAllBytes($archivo))
[IO.File]::WriteAllText((Join-Path $R $ArchManifiesto), (ConvertTo-Json @{ archivos = @{ 'scripts\modulos\prioridad.ps1' = (Huella-Archivo (Join-Path $R 'scripts/modulos/prioridad.ps1')) } }))
try { foreach ($x in @(Modulos-Manifiesto)) { $ModuloCargando = $x.nombre; . ([scriptblock]::Create((Leer-Modulo $x))) } } catch { "error al cargar: $($_.Exception.Message)" }
$ModuloCargando = ''; $mod = $Modulos['prioridad']
Ver 'se carga por el manifiesto con dos tareas, estado, diagnóstico, ajustes y parar (sin rutas)' ($mod -and -not $mod.error -and @($mod.tareas).Count -eq 2 -and $mod.estado -and $mod.diagnostico -and $mod.ajustes -and $mod.parar -and -not $mod.rutas) ''

# 3) Estado y diagnóstico
$Ajustes = Cargar-Ajustes; Asegurar-Dia
$e0 = Partes-Modulos 'estado'; $d0 = Partes-Modulos 'diagnostico'
Ver 'el estado trae «prioridad» y «dosRedes»' (@($e0.Keys) -ccontains 'prioridad' -and @($e0.Keys) -ccontains 'dosRedes' -and @($d0.Keys) -ccontains 'prioridad' -and @($d0.Keys) -ccontains 'dosRedes' -and $e0.prioridad.encendida -eq [bool]$Ajustes.prioridad -and $e0.dosRedes.encendida -eq [bool]$Ajustes.dosRedes) (ConvertTo-Json -Compress -Depth 3 $e0)
Ver 'el diagnóstico también' ($d0.Contains('prioridad') -and $d0.Contains('dosRedes') -and $d0.prioridad.encendida -eq [bool]$Ajustes.prioridad -and $d0.dosRedes.encendida -eq [bool]$Ajustes.dosRedes) ''
$hilos = @($modAst.FindAll({ $args[0] -is [Management.Automation.Language.CommandAst] -and $args[0].GetCommandName() -eq 'Iniciar-Hilo' }, $true))
Ver 'sus tres hilos se lanzan con funciones del propio módulo' ($hilos.Count -eq 3 -and @($hilos | Where-Object { $_.CommandElements[1].Extent.Text -match '^\$\{function:([\w-]+)\}$' -and $delMod -contains $Matches[1] }).Count -eq 3) (($hilos | ForEach-Object { $_.CommandElements[1].Extent.Text }) -join ',')
Ver 'sin errores del módulo' (-not $mod.error) $mod.error

# 4) Las tareas por Correr-Tareas: primero las redes, después la prioridad, con su nombre en «lentos»
$script:orden = @()
function Revisar-Redes { $script:orden += 'redes' }; function Revisar-Prioridad { $script:orden += 'prioridad' }
Correr-Tareas
Ver 'cada vuelta corre el reparto de las redes y después la prioridad' (($script:orden -join ',') -eq 'redes,prioridad') ($script:orden -join ',')
Ver 'las tareas se anotan como Revisar-Redes y Revisar-Prioridad' (($script:cron -join ',') -eq 'Revisar-Redes,Revisar-Prioridad') ($script:cron -join ',')
function Revisar-Redes { throw 'falla redes' }; function Revisar-Prioridad { throw 'falla prio' }
foreach ($tarX in @($mod.tareas)) { $tarX.prox = [DateTime]::MinValue }
Correr-Tareas
Ver 'sus errores quedan donde antes ($Red2.error y $Prio.fallo), no en el módulo' ($Red2.error -eq 'falla redes' -and $Prio.fallo -eq 'falla prio' -and -not $mod.error) "$($Red2.error) | $($Prio.fallo) | $($mod.error)"
$Red2.error = ''; $Prio.fallo = ''
function Revisar-Redes { $script:orden += 'redes' }; function Revisar-Prioridad { $script:orden += 'prioridad' }
$script:orden = @(); Start-Sleep -Milliseconds 1100; Correr-Tareas; Correr-Tareas; Start-Sleep -Milliseconds 1100; Correr-Tareas
Ver 'corren cada segundo, no más seguido' (($script:orden -join ',') -eq 'redes,prioridad,redes,prioridad') ($script:orden -join ',')
foreach ($tarX in @($mod.tareas)) { $tarX.prox = [DateTime]::UtcNow.AddHours(1) }; $script:orden = @(); Correr-Tareas
Ver 'si el reloj se atrasó, no se quedan esperando' (($script:orden -join ',') -eq 'redes,prioridad') ($script:orden -join ',')
# El hilo de la prueba de internet se lanza de verdad con la función del módulo (aquí, una que responde al instante).
$Fijos = [runspacefactory]::CreateRunspacePool(1, 2); $Fijos.Open()
function Prueba-Internet { param($Prio) $Prio.pruebaOk = $true }
$S.fase = 'conectado'; $S.prefijo = @('-s', 'X'); $S.serial = 'X'
function Adb([string[]]$a, [int]$ms) { $script:adb += ($a -join ' '); if (($a -join ' ') -match 'get restrict') { return @{ codigo = 0; texto = 'Restrict background status: disabled' } }; return @{ codigo = 0; texto = '' } }
$Prio.pruebaOk = $null; Poner-Ahorro $true; $n = 0; while ($Prio.prueba -and -not $Prio.prueba.asinc.IsCompleted -and $n -lt 50) { Start-Sleep -Milliseconds 100; $n++ }
Ver 'al encender el Ahorro de datos lanza su prueba de internet en un hilo' ($Prio.ahorroPuesto -and $Prio.pruebaOk -eq $true) "puesto=$($Prio.ahorroPuesto) ok=$($Prio.pruebaOk)"
$S.fase = 'detenido'; $Fijos.Close()

# 5) La ruta real POST /api/ajustes: el núcleo valida y guarda; el módulo aplica
$Estaticos = @{}; $Token = 'T' * 43; $Verificador = 'V' * 43
function Ctx([string]$metodo, [string]$ruta, [hashtable]$cab = @{}, [string]$cuerpo = '') {
    $h = New-Object Collections.Specialized.NameValueCollection; $h['Host'] = '127.0.0.1:47800'; foreach ($k in $cab.Keys) { $h[$k] = $cab[$k] }
    $u = [Uri]"http://127.0.0.1:47800$ruta"; $bytes = [Text.Encoding]::UTF8.GetBytes($cuerpo)
    $req = [pscustomobject]@{ RemoteEndPoint = [pscustomobject]@{ Address = [Net.IPAddress]::Parse('127.0.0.1') }; Headers = $h; Url = $u; HttpMethod = $metodo
        ContentType = $h['Content-Type']; ContentLength64 = [long]$bytes.Length; InputStream = (New-Object IO.MemoryStream (, $bytes)); QueryString = [Web.HttpUtility]::ParseQueryString($u.Query) }
    $res = [pscustomobject]@{ StatusCode = 0; ContentType = ''; Headers = (New-Object Net.WebHeaderCollection); ContentLength64 = 0; OutputStream = (New-Object IO.MemoryStream) }
    return [pscustomobject]@{ Request = $req; Response = $res }
}
function Pedir($c) { Atender $c; @{ cod = $c.Response.StatusCode; txt = [Text.Encoding]::UTF8.GetString($c.Response.OutputStream.ToArray()) } }
$aj = @{ Authorization = "Bearer $Token"; 'Content-Type' = 'application/json' }
$Prio.ahorroPuesto = $true; $script:adb = @()
$resp = Pedir (Ctx POST '/api/ajustes' $aj '{"prioAhorro":false}')
Ver 'quitar el Ahorro de datos lo apaga en el celular y se guarda' ($resp.cod -eq 200 -and -not (Cargar-Ajustes).prioAhorro -and ($script:adb -join '|') -match 'restrict-background false' -and -not $Prio.ahorroPuesto) "$($resp.cod) $($resp.txt) | $($script:adb -join '|')"
$script:adb = @(); $Prio.ahorroPuesto = $true; $Prio.ahorroFalla = $true
$resp = Pedir (Ctx POST '/api/ajustes' $aj '{"prioAhorro":true}')
Ver 'ponerlo no toca el celular hasta la partida' ($resp.cod -eq 200 -and (Cargar-Ajustes).prioAhorro -and $script:adb.Count -eq 0 -and $Prio.ahorroFalla -eq $false) "$($resp.cod) | $($script:adb -join '|')"
$Prio.ahorroPuesto = $false; $Prio.activoDesde = (Get-Date).AddMinutes(-3); $script:eventos = @()
$resp = Pedir (Ctx POST '/api/ajustes' $aj '{"prioManual":{"d":5,"u":0}}')
Ver 'cambiar la velocidad manual suelta el límite activo' ($resp.cod -eq 200 -and $null -eq $Prio.activoDesde -and (Cargar-Ajustes).prioManual.d -eq 5 -and @($script:eventos -match 'Prioridad del juego terminada').Count -eq 1) "$($resp.cod) $($resp.txt) | $($script:eventos -join ' || ')"
$Prio.activoDesde = (Get-Date).AddMinutes(-1); $Prio.ahorroPuesto = $true; $script:adb = @()
$resp = Pedir (Ctx POST '/api/ajustes' $aj '{"prioAhorro":false,"prioManual":{"d":1,"u":0},"dns":"noexiste"}')
Ver 'con un DNS no permitido no se aplica nada' ($resp.cod -eq 400 -and $Ajustes.prioAhorro -and $Ajustes.prioManual.d -eq 5 -and $script:adb.Count -eq 0 -and $Prio.activoDesde) "$($resp.cod) $($resp.txt) | $($script:adb -join '|')"
$Prio.ahorroPuesto = $false; $resp = Pedir (Ctx POST '/api/ajustes' $aj '{"modoJuego":true}')
Ver 'otra clave no suelta la prioridad' ($resp.cod -eq 200 -and $Prio.activoDesde) "$($resp.cod)"

# 6) Al cerrar: parar suelta la prioridad
$script:eventos = @(); $null = Llamar-Modulos 'parar'
Ver 'al cerrar suelta la prioridad' ($null -eq $Prio.activoDesde -and @($script:eventos -match 'Prioridad del juego terminada').Count -eq 1 -and -not $mod.error) ($script:eventos -join ' || ')

# 7) Sin el módulo: el estado no trae sus partes, nadie corre sus tareas y los ajustes se siguen guardando
$Modulos.Remove('prioridad'); $script:orden = @(); $script:adb = @()
Correr-Tareas
$e2 = Partes-Modulos 'estado'; $d2 = Partes-Modulos 'diagnostico'
Ver 'sin el módulo no hay «prioridad» ni «dosRedes» en el estado ni en el diagnóstico' (-not $e2.Contains('prioridad') -and -not $e2.Contains('dosRedes') -and -not $d2.Contains('prioridad')) ''
Ver 'sin el módulo no corren sus tareas' ($script:orden.Count -eq 0) ''
$Prio.ahorroPuesto = $true
$resp = Pedir (Ctx POST '/api/ajustes' $aj '{"prioAhorro":false,"prioManual":{"d":0,"u":2}}')
Ver 'sin el módulo los ajustes se guardan sin tocar el celular' ($resp.cod -eq 200 -and -not (Cargar-Ajustes).prioAhorro -and (Cargar-Ajustes).prioManual.u -eq 2 -and $script:adb.Count -eq 0) "$($resp.cod) $($resp.txt)"
"FALLAS: $script:fallas"
