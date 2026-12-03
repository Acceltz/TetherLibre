# Prueba del módulo mapa (10f): se carga por el manifiesto como en el arranque, sin chocar con el núcleo; GET /api/geo
# responde 202 mientras no hay base y entrega el archivo desde un hilo cuando la hay; el núcleo no depende de él.
$env:SystemRoot = "/tmp/sinwin"; $env:ProgramData = "/home/claude/prueba/pdmapa"
$R = '/tmp/raizMapa'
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
function Evento($t, $m) { }
New-Item -ItemType Directory -Force $DirDatos, (Join-Path $R 'scripts/modulos') | Out-Null

# 1) Reglas del módulo
$archivo = '/home/claude/kit/TetherLibre/scripts/modulos/mapa.ps1'
$modAst = [Management.Automation.Language.Parser]::ParseInput([IO.File]::ReadAllText($archivo).TrimStart([char]0xFEFF), [ref]$null, [ref]$null)
$delMod = @($modAst.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
$llamadas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Select-Object -Unique)
Ver 'el núcleo no llama funciones del módulo' (@($delMod | Where-Object { $llamadas -contains $_ }).Count -eq 0) ''
$definidas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
Ver 'el módulo no repite funciones del núcleo' (@($delMod | Where-Object { $definidas -contains $_ }).Count -eq 0) ''
$sueltas = @($modAst.EndBlock.Statements | Where-Object { $_ -isnot [Management.Automation.Language.FunctionDefinitionAst] })
Ver 'el módulo solo tiene funciones y Registrar-Modulo' ($sueltas.Count -eq 1 -and $sueltas[0].Extent.Text -like 'Registrar-Modulo*') ''
Ver 'ya no quedan $BajarGeo, Pedir-Geo ni /api/geo en el núcleo' (-not ($src -cmatch '\$BajarGeo|function Pedir-Geo|''GET /api/geo''')) ''

# 2) Carga real por el manifiesto
[IO.File]::WriteAllBytes((Join-Path $R 'scripts/modulos/mapa.ps1'), [IO.File]::ReadAllBytes($archivo))
[IO.File]::WriteAllText((Join-Path $R $ArchManifiesto), (ConvertTo-Json @{ archivos = @{ 'scripts\modulos\mapa.ps1' = (Huella-Archivo (Join-Path $R 'scripts/modulos/mapa.ps1')) } }))
try { foreach ($x in @(Modulos-Manifiesto)) { $ModuloCargando = $x.nombre; . ([scriptblock]::Create((Leer-Modulo $x))) } } catch { "error al cargar: $($_.Exception.Message)" }
$ModuloCargando = ''; $mod = $Modulos['mapa']
Ver 'se carga por el manifiesto con su ruta' ($mod -and -not $mod.error -and (@($mod.rutas.Keys) -join ',') -eq 'GET /api/geo') ''

# 3) Ruta: sin base y con el reintento en espera responde 202 con el motivo; con base, el archivo va por un hilo
$script:resp = $null; $script:dif = $null
function Json($ctx, $o, $codigo = 200) { $script:resp = @{ o = $o; c = $codigo } }
$Geo.intento = Get-Date; $Geo.error = 'motivo de prueba'
& $mod.rutas['GET /api/geo'] 'CTX' @{} $null
Ver 'sin base: 202 con estado y error' ($resp.c -eq 202 -and $resp.o.estado -eq 'error' -and $resp.o.error -eq 'motivo de prueba') (ConvertTo-Json -Compress $resp.o)
New-Item -ItemType Directory -Force (Split-Path $ArchGeo) | Out-Null; [IO.File]::WriteAllBytes($ArchGeo, [byte[]](1..200))
function Diferir($ctx, $guion, $argumentos, $fin, $dato) { $script:dif = @{ ctx = $ctx; guion = $guion; args = $argumentos; fin = $fin; dato = $dato } }
$script:resp = $null
& $mod.rutas['GET /api/geo'] 'CTX' @{} $null
Ver 'con base: la entrega un hilo (Diferir con $EnviarArchivo y la ruta de la base)' ($null -eq $resp -and $dif.ctx -eq 'CTX' -and $dif.guion -eq $EnviarArchivo -and $dif.args.Count -eq 3 -and $dif.args[0] -eq (Defs @('Responder')) -and $dif.args[0] -like '*function Responder*' -and $dif.args[1] -eq 'CTX' -and $dif.args[2] -eq $ArchGeo -and $null -eq $dif.fin -and $null -eq $dif.dato) ''

# 4) La bajada va en un hilo con el cuerpo de Bajar-Geo. Se apunta a un servidor local para no depender de internet:
#    primero a un puerto cerrado (falla con su motivo) y luego a uno que sirve una base válida (queda escrita, sin .tmp).
$cuerpoOrig = ${function:Bajar-Geo}.ToString()
function Apuntar([string]$base) { ${function:script:Bajar-Geo} = [scriptblock]::Create($cuerpoOrig.Replace('https://download.db-ip.com/free/', $base)) }
$dirSrv = '/tmp/mapaSrv'; Remove-Item -Recurse -Force $dirSrv -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force $dirSrv | Out-Null
$csv = "1.0.0.0,1.0.0.255,AU`n1.0.1.0,1.0.3.255,CN`n" * 6000
$ms = New-Object IO.MemoryStream; $gz = New-Object IO.Compression.GZipStream($ms, [IO.Compression.CompressionMode]::Compress); $bb = [Text.Encoding]::UTF8.GetBytes($csv); $gz.Write($bb, 0, $bb.Length); $gz.Close()
$valida = $ms.ToArray(); $relleno = New-Object byte[] 120000; (New-Object Random 5).NextBytes($relleno)
$valida = [byte[]](@($valida) + @($relleno))   # gzip válido al inicio y más de 100 KB, como exige Bajar-Geo
[IO.File]::WriteAllBytes((Join-Path $dirSrv ('dbip-country-lite-' + (Get-Date).ToString('yyyy-MM') + '.csv.gz')), $valida)
$puerto = 18765 + (Get-Random -Maximum 200)
$srv = Start-Process python3 -ArgumentList @('-m', 'http.server', "$puerto", '--bind', '127.0.0.1', '--directory', $dirSrv) -PassThru -RedirectStandardOutput /tmp/mapaSrv.log -RedirectStandardError /tmp/mapaSrv.err
Start-Sleep -Seconds 1
function Esperar { $t0 = Get-Date; while (-not $Geo.hilo.asinc.IsCompleted -and ((Get-Date) - $t0).TotalSeconds -lt 60) { Start-Sleep -Milliseconds 200 } }
Remove-Item $ArchGeo -ErrorAction SilentlyContinue; $Geo.intento = [datetime]::MinValue; $Geo.error = ''
Apuntar 'http://127.0.0.1:9/'
$e1 = Pedir-Geo; Esperar; $e2 = Pedir-Geo
Ver 'sin servidor: bajando y luego error con su motivo' ($e1 -eq 'bajando' -and $e2 -eq 'error' -and $Geo.error -like 'No se pudo bajar la base de países de DB-IP:*' -and -not (Test-Path $ArchGeo)) "$e1 / $e2 / $($Geo.error)"
Apuntar "http://127.0.0.1:$puerto/"
$Geo.intento = [datetime]::MinValue
$e1 = Pedir-Geo; Esperar; $e2 = Pedir-Geo
$escrita = (Test-Path $ArchGeo) -and ([BitConverter]::ToString([IO.File]::ReadAllBytes($ArchGeo)) -eq [BitConverter]::ToString($valida))
Ver 'con servidor: baja, la guarda igual y sin .tmp' ($e1 -eq 'bajando' -and $e2 -eq 'lista' -and $escrita -and -not (Test-Path "$ArchGeo.tmp") -and -not $Geo.error) "$e1 / $e2 / escrita=$escrita / $($Geo.error)"
try { Stop-Process -Id $srv.Id -Force } catch { }
"FALLAS: $script:fallas"
