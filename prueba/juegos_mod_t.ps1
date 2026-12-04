# Prueba del módulo juegos (10e): se carga por el manifiesto como en el arranque, sin chocar con funciones del núcleo;
# carga pings.json al iniciar, anota y guarda cada medición terminada, sirve sus rutas, y el núcleo sigue sin él.
$env:SystemRoot = "/tmp/sinwin"; $env:ProgramData = "/home/claude/prueba/pdjue"
$R = '/tmp/raizJue'
Remove-Item -Recurse -Force $R, $env:ProgramData -ErrorAction SilentlyContinue
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'$R'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
$i2 = $src.IndexOf('# ======================= Ping de juegos'); $f2 = $src.IndexOf('# ======================= Análisis')
Invoke-Expression $src.Substring($i2, $f2 - $i2)
$i3 = $src.IndexOf('# ======================= Inicio con Windows'); $f3 = $src.IndexOf('# ======================= Actualizaciones en caliente')
Invoke-Expression $src.Substring($i3, $f3 - $i3)
$script:fallas = 0
function Ver([string]$caso, $ok, $det = '') { if ($ok) { "OK    $caso" } else { $script:fallas++; "FALLA $caso  $det" } }
function Evento($t, $m) { }
New-Item -ItemType Directory -Force $DirDatos, (Join-Path $R 'scripts/modulos') | Out-Null

# 1) El núcleo no llama a nada del módulo
$modTexto = [IO.File]::ReadAllText('/home/claude/kit/TetherLibre/scripts/modulos/juegos.ps1')
$modAst = [Management.Automation.Language.Parser]::ParseInput($modTexto.TrimStart([char]0xFEFF), [ref]$null, [ref]$null)
$delMod = @($modAst.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
$llamadas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Select-Object -Unique)
$cruce = @($delMod | Where-Object { $llamadas -contains $_ })
Ver 'el núcleo no llama funciones del módulo' ($cruce.Count -eq 0) ($cruce -join ', ')
$definidas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
$repetidas = @($delMod | Where-Object { $definidas -contains $_ })
Ver 'el módulo no repite funciones del núcleo' ($repetidas.Count -eq 0) ($repetidas -join ', ')
$sueltas = @($modAst.EndBlock.Statements | Where-Object { $_ -isnot [Management.Automation.Language.FunctionDefinitionAst] } | ForEach-Object { $_.Extent.Text.Substring(0, [math]::Min(40, $_.Extent.Text.Length)) })
Ver 'el módulo solo tiene funciones y Registrar-Modulo' ($sueltas.Count -eq 1 -and $sueltas[0] -like 'Registrar-Modulo*') ($sueltas -join ' | ')
Ver 'ya no quedan $Referencias, $RD ni $MaxVivo en el núcleo' (-not ($src -cmatch '\$(Referencias|RD|MaxVivo)\b')) ''

# 2) Carga real: manifiesto con MD5 + Leer-Modulo (que rechaza funciones repetidas con el motor)
foreach ($n in $delMod) { Remove-Item "function:\$n" -ErrorAction SilentlyContinue }
[IO.File]::WriteAllBytes((Join-Path $R 'scripts/modulos/juegos.ps1'), [IO.File]::ReadAllBytes('/home/claude/kit/TetherLibre/scripts/modulos/juegos.ps1'))
[IO.File]::WriteAllText((Join-Path $R $ArchManifiesto), (ConvertTo-Json @{ archivos = @{ 'scripts\modulos\juegos.ps1' = (Huella-Archivo (Join-Path $R 'scripts/modulos/juegos.ps1')) } }))
# pings.json de una sesión anterior (con un id inválido y un propio inválido que no deben cargarse)
[IO.File]::WriteAllText($ArchPings, '{"hist":{"lol-las":[{"t":"2026-12-01T10:00:00","m":120.5,"mn":110,"j":3,"p":0,"d":"PC","s":"104.160.143.206"}],"MAL ID":[{"t":"x"}]},"propios":[{"id":"propio-mi.servidor.com","host":"mi.servidor.com"},{"id":"propio-x","host":"1.1.1.1; reboot"}]}')
$cargado = $null
try {
    foreach ($x in @(Modulos-Manifiesto)) { $ModuloCargando = $x.nombre; . ([scriptblock]::Create((Leer-Modulo $x))) }
    $cargado = $Modulos['juegos']
} catch { $cargado = $null; "error al cargar: $($_.Exception.Message)" }
$ModuloCargando = ''
Ver 'se carga por el manifiesto' ($cargado -and -not $cargado.error) ''
Ver 'aporta sus cuatro rutas' ((@($cargado.rutas.Keys) | Sort-Object) -join ',' -eq 'GET /api/juegos,GET /api/juegos/partidas,POST /api/juegos/medir,POST /api/juegos/vivo') (@($cargado.rutas.Keys) -join ',')
$null = Llamar-Modulos 'iniciar'
Ver 'iniciar carga el historial válido' ($HistPings.Count -eq 1 -and $HistPings['lol-las'][0].m -eq 120.5) (@($HistPings.Keys) -join ',')
Ver 'iniciar carga solo los propios válidos' ($PingsPropios.Count -eq 1 -and $PingsPropios[0].host -eq 'mi.servidor.com') (@($PingsPropios | % { $_.host }) -join ',')

# 3) Una medición que termina: Avanzar-Pings avisa al módulo, que la anota y guarda pings.json
function Ping-Terminado([string]$id) {
    $ps = [powershell]::Create(); [void]$ps.AddScript('1'); $as = $ps.BeginInvoke(); [void]$as.AsyncWaitHandle.WaitOne(5000)
    $m = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList))
    foreach ($v in 50, 50, 40, 41, 42, 43, 44, 45, -1, 46, 47, 48) { [void]$m.Add(@{ t = [DateTime]::Now; v = [double]$v }) }
    $Pings[$id] = [hashtable]::Synchronized(@{ id = $id; inicio = (Get-Date); desde = 'PC'; vivo = $false; parar = $false; listo = $true; medido = '104.160.131.146'; metodo = 'ICMP'
        salida = ''; muestras = $m; proc = $null; fin = (Get-Date); ps = $ps; asinc = $as })
}
Ping-Terminado 'lol-na'
Avanzar-Pings
$guardado = A-Tabla (Leer-Json $ArchPings)
Ver 'anota la medición terminada' ($HistPings['lol-na'].Count -eq 1 -and $HistPings['lol-na'][0].m -eq 44 -and $HistPings['lol-na'][0].p -eq 10) (ConvertTo-Json -Compress $HistPings['lol-na'])
Ver 'guarda pings.json con lo anterior y lo nuevo' ($guardado.hist.ContainsKey('lol-na') -and $guardado.hist.ContainsKey('lol-las') -and @($guardado.propios).Count -eq 1) ''
Ver 'recuerda el equipo que respondió' ($Elegido['lol-na'] -eq '104.160.131.146') ''
Ver 'no anota dos veces la misma medición' ($(Avanzar-Pings; $HistPings['lol-na'].Count -eq 1)) ''

# 4) Lista y rutas
$script:resp = $null
function Json($ctx, $o, $codigo = 200) { $script:resp = @{ o = $o; c = $codigo } }
& $cargado.rutas['GET /api/juegos'] $null @{} $null
$na = @($resp.o.referencias | Where-Object { $_.id -eq 'lol-na' })[0]
Ver 'GET /api/juegos lista 32 servidores' (@($resp.o.referencias).Count -eq 32 -and $resp.c -eq 200) "$(@($resp.o.referencias).Count)"
Ver 'trae el resultado y el historial de lol-na' ($na.resultado.estado -eq 'listo' -and $na.resultado.mediana -eq 44 -and @($na.historial).Count -eq 1) (ConvertTo-Json -Compress -Depth 4 $na)
Ver 'trae los propios' (@($resp.o.propios).Count -eq 1 -and $resp.o.propios[0].host -eq 'mi.servidor.com') ''
& $cargado.rutas['POST /api/juegos/medir'] $null @{} ([pscustomobject]@{ host = '1.1.1.1; reboot' })
Ver 'medir rechaza un servidor inválido con 400' ($resp.c -eq 400 -and $resp.o.error -like 'Escribe una IP*') "$($resp.c) $($resp.o.error)"
& $cargado.rutas['POST /api/juegos/vivo'] $null @{} ([pscustomobject]@{ id = 'nada'; activo = $true })
Ver 'vivo rechaza un servidor que no está' ($resp.c -eq 400 -and $resp.o.error -eq 'Ese servidor no está en la lista.') "$($resp.c) $($resp.o.error)"
foreach ($k in 1..6) { $Pings["vivo-10.0.0.$k"] = @{ id = "vivo-10.0.0.$k"; vivo = $true; listo = $false } }
$Pings['prioridad'] = @{ id = 'prioridad'; vivo = $true; listo = $false }
& $cargado.rutas['POST /api/juegos/vivo'] $null @{} ([pscustomobject]@{ id = 'lol-na'; activo = $true })
Ver 'vivo respeta el tope de 6 (sin contar la prioridad)' ($resp.c -eq 400 -and $resp.o.error -eq 'Puedes seguir en vivo hasta 6 servidores a la vez.') "$($resp.c) $($resp.o.error)"
foreach ($k in 1..6) { $Pings.Remove("vivo-10.0.0.$k") }; $Pings.Remove('prioridad')
& $cargado.rutas['POST /api/juegos/medir'] $null @{} ([pscustomobject]@{ host = 'Mi.Servidor2.com' })
$g = A-Tabla (Leer-Json $ArchPings)
Ver 'medir agrega un servidor propio, lo guarda y lo mide' ($resp.c -eq 200 -and $PingsPropios[0].host -eq 'Mi.Servidor2.com' -and @($g.propios).Count -eq 2 -and $Pings.ContainsKey('propio-mi.servidor2.com')) "$($resp.c) $(@($PingsPropios | % { $_.host }) -join ',')"
Parar-Ping 'propio-mi.servidor2.com'; $Pings.Remove('propio-mi.servidor2.com')
# Una medición que falla al anotarse no se lleva a las demás
Ping-Terminado 'lol-euw'; Ping-Terminado 'lol-eune'; $Pings['lol-euw'].fin = $null
Avanzar-Pings
$g = A-Tabla (Leer-Json $ArchPings)
Ver 'una medición que falla no se lleva a las demás' ($HistPings.ContainsKey('lol-eune') -and @($HistPings['lol-euw']).Count -eq 0 -and $g.hist.ContainsKey('lol-eune') -and $cargado.error -like 'pings:*') "error=$($cargado.error)"
$cargado.error = ''

# 5) Sin el módulo, el núcleo sigue: Avanzar-Pings y el diagnóstico de pings no fallan y no se anota nada
$Modulos.Clear()
Ping-Terminado 'lol-br'
$err = ''; try { Avanzar-Pings; $d = @(Resumen-Pings) } catch { $err = $_.Exception.Message }
Ver 'sin el módulo Avanzar-Pings y Resumen-Pings siguen' (-not $err -and @($d | Where-Object { $_.id -eq 'lol-br' }).Count -eq 1) $err
Ver 'sin el módulo no se anota historial' (-not $HistPings.ContainsKey('lol-br')) ''
"FALLAS: $script:fallas"
