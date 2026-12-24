# Prueba del módulo seguridad (10j): se carga por el manifiesto sin chocar con el núcleo; sus tareas (por Correr-Tareas)
# piden la revisión a su hora (no en modo juego), la terminan con su aviso y vigilan la red cada minuto; GET/POST
# /api/seguridad por la ruta real; /api/estado trae «vigilancia» solo con el módulo. Sin el módulo, Revisar-Destino (núcleo)
# sigue comparando cada conexión nueva con las listas que quedaron en $Revision.
$env:SystemRoot = "/tmp/sinwin"; $env:ProgramData = "/home/claude/prueba/pdse"
$R = '/tmp/raizSe'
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
function Expuesto { $E.conRemotas = @(@{ ip = '198.51.100.141'; programa = 'raro.exe' }, @{ ip = '8.8.8.8'; programa = 'chrome.exe' }); return @{} }
function Esperar-Hilo { $n = 0; while ($Revision.hilo -and -not $Revision.hilo.asinc.IsCompleted -and $n -lt 600) { Start-Sleep -Milliseconds 100; $n++ } }
function De-Nuevo { foreach ($m in @($Modulos.Values)) { foreach ($t in @($m.tareas)) { $t.prox = [DateTime]::MinValue } } }
$Fijos = [runspacefactory]::CreateRunspacePool(1, 4); $Fijos.Open(); $Hilos = [hashtable]::Synchronized(@{ parar = $false })
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo, $DirDiag, (Join-Path $R 'scripts/modulos') | Out-Null
# Listas locales recién bajadas: la revisión no sale a internet.
$dl = Join-Path $DirDatos 'listas'; New-Item -ItemType Directory -Force $dl | Out-Null
"1.2.3.4" | Set-Content (Join-Path $dl 'feodo.txt'); "0.0.0.0 malo.example" | Set-Content (Join-Path $dl 'urlhaus-filter.txt'); "otro.example" | Set-Content (Join-Path $dl 'cert-pl.txt')
"0.0.0.0 phish.example" | Set-Content (Join-Path $dl 'phishing-filter.txt'); "198.51.100.141" | Set-Content (Join-Path $dl 'ipsum-3.txt')
'{"cidr":"1.10.16.0/20","sblid":"SBL256894","rir":"apnic"}' | Set-Content (Join-Path $dl 'spamhaus-drop.txt')

# 1) Reglas del módulo y núcleo sin la revisión ni la vigilancia
$archivo = '/home/claude/kit/TetherLibre/scripts/modulos/seguridad.ps1'
$modAst = [Management.Automation.Language.Parser]::ParseInput([IO.File]::ReadAllText($archivo).TrimStart([char]0xFEFF), [ref]$null, [ref]$null)
$delMod = @($modAst.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
$llamadas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Select-Object -Unique)
Ver 'el núcleo no llama funciones del módulo' (@($delMod | Where-Object { $llamadas -contains $_ }).Count -eq 0) (@($delMod | Where-Object { $llamadas -contains $_ }) -join ',')
$definidas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
Ver 'el módulo no repite funciones del núcleo' (@($delMod | Where-Object { $definidas -contains $_ }).Count -eq 0) ''
Ver 'el módulo trae la revisión, su resultado y la vigilancia' ((($delMod | Sort-Object) -join ',') -eq 'Clave-Segura,Leer-Lista,Marcar-Seguro,Num-Revisor,Pedir-Revision,Revisar-Revision,Revision-Actual,Revisor-Seguridad,Vigilar-Red') ($delMod -join ',')
$sueltas = @($modAst.EndBlock.Statements | Where-Object { $_ -isnot [Management.Automation.Language.FunctionDefinitionAst] })
Ver 'el módulo solo tiene funciones y Registrar-Modulo' ($sueltas.Count -eq 1 -and $sueltas[0].Extent.Text -like 'Registrar-Modulo*') ''
Ver 'el núcleo ya no tiene el guion, las rutas ni «vigilancia» en el estado' (-not ($src -cmatch "\`$RevisorSeguridad|'(GET|POST) /api/seguridad'|vigilancia = \`$E\.vigilancia")) ''
Ver 'siguen en el núcleo Revisar-Destino, $Revision y listasMalware' ($definidas -contains 'Revisar-Destino' -and $src.Contains('$Revision = [hashtable]::Synchronized(') -and $src.Contains('listasMalware = [int]($Revision.malIp.Count')) ''

# 2) Carga real por el manifiesto
[IO.File]::WriteAllBytes((Join-Path $R 'scripts/modulos/seguridad.ps1'), [IO.File]::ReadAllBytes($archivo))
[IO.File]::WriteAllText((Join-Path $R $ArchManifiesto), (ConvertTo-Json @{ archivos = @{ 'scripts\modulos\seguridad.ps1' = (Huella-Archivo (Join-Path $R 'scripts/modulos/seguridad.ps1')) } }))
try { foreach ($x in @(Modulos-Manifiesto)) { $ModuloCargando = $x.nombre; . ([scriptblock]::Create((Leer-Modulo $x))) } } catch { "error al cargar: $($_.Exception.Message)" }
$ModuloCargando = ''; $mod = $Modulos['seguridad']
Ver 'se carga por el manifiesto con dos rutas, dos tareas y estado' ($mod -and -not $mod.error -and @($mod.rutas.Keys).Count -eq 2 -and @($mod.tareas).Count -eq 2 -and $mod.estado -and -not $mod.diagnostico -and -not $mod.ajustes) ''

# 3) Un día con un programa que corre desde una carpeta temporal
$Ajustes = Cargar-Ajustes
Asegurar-Dia
$a = Sumar $Datos.dia.apps 'm.exe' 1MB 1MB; $a.r = 'C:\Users\x\AppData\Local\Temp\m.exe'
$e0 = Partes-Modulos 'estado'
Ver 'antes de la primera vuelta el estado trae «vigilancia» vacía' (@($e0.Keys) -ccontains 'vigilancia' -and $null -eq $e0.vigilancia) (ConvertTo-Json -Compress $e0)

# 4) Las tareas por Correr-Tareas, con su nombre en «lentos»
$Revision.prox = (Get-Date).AddMinutes(5)
$Redes = @{ lista = @(@{ nombre = 'Wi-Fi'; red = 'CafeGratis'; puerta = @('192.168.0.1'); dns = @('1.1.1.1'); wifi = @{ ssid = 'CafeGratis'; seguridad = 'Abierta' } }) }
Correr-Tareas
Ver 'la vigilancia avisa del Wi-Fi abierto y espera las listas' (@($E.alertas | Where-Object { $_.msg -match 'CafeGratis' }).Count -eq 1 -and $null -eq $E.vigilancia) ''
Ver 'las tareas se anotan como Revisar-Revision y Vigilar-Red' ($script:cron -contains 'Revisar-Revision' -and $script:cron -contains 'Vigilar-Red') ($script:cron -join ',')
Ver 'antes de su hora no se pide la revisión' ($null -eq $Revision.hilo -and $Revision.estado -eq 'sin revisar') $Revision.estado
$Revision.prox = (Get-Date).AddSeconds(-1); $E.modoJuego = $true; De-Nuevo; Correr-Tareas
Ver 'en modo juego se aplaza' ($null -eq $Revision.hilo) ''
$E.modoJuego = $false; De-Nuevo; Correr-Tareas
Ver 'a su hora la tarea la pide en un hilo' ($Revision.hilo -and $Revision.estado -eq 'revisando' -and $Revision.prox -gt (Get-Date).AddHours(5)) $Revision.estado
Esperar-Hilo; Correr-Tareas
Ver 'antes del segundo la tarea no vuelve a correr' ($Revision.hilo -and $Revision.estado -eq 'revisando') $Revision.estado
Start-Sleep -Milliseconds 1100; Correr-Tareas
$rr = $Revision.resultado
Ver 'al terminar queda lista, con el archivo y el aviso de riesgo' ($null -eq $Revision.hilo -and $Revision.estado -eq 'lista' -and $rr -and (Test-Path (Join-Path $DirDiag 'revision-seguridad.json')) -and @($E.alertas | Where-Object { $_.msg -match 'Posible malware.*m\.exe' }).Count -eq 1) "$($Revision.estado) | $($rr.resumen) | $(@($E.alertas | % msg) -join ' || ')"
$Estaticos = @{}; $Token = 'T' * 43; $Verificador = 'V' * 43
$est = Estado 2>$null
Ver '/api/estado cuenta las listas (listasMalware, núcleo)' ($est.listasMalware -eq 6) "$($est.listasMalware)"
Ver 'las listas quedan en $Revision' ($Revision.malIp.Count -eq 2 -and $Revision.malDom.Count -eq 3 -and $Revision.malRed.Count -eq 1) "$($Revision.malIp.Count) $($Revision.malDom.Count) $($Revision.malRed.Count)"
$E.vigilaT = $null; De-Nuevo; Correr-Tareas
$e1 = Partes-Modulos 'estado'
Ver 'con las listas la vigilancia revisa y avisa de la IP de las listas' ($e1.vigilancia.n -ge 3 -and @($E.alertas | Where-Object { $_.msg -match 'raro\.exe se conectó a 198\.51\.100\.141' }).Count -eq 1) "$(ConvertTo-Json -Compress $e1) | $(@($E.alertas | % msg) -join ' || ')"
$n1 = $e1.vigilancia.n; $E.vigilancia.n = -1; De-Nuevo; Correr-Tareas
Ver 'antes del minuto no vuelve a vigilar' ($E.vigilancia.n -eq -1) ''
$E.vigilaT = $null; Start-Sleep -Milliseconds 1100; Correr-Tareas
Ver 'la tarea de vigilancia se mira cada segundo' ($E.vigilancia.n -ge 3) "$($E.vigilancia.n)"

# 5) La ruta real GET/POST /api/seguridad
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
$resp = Pedir (Ctx GET '/api/seguridad' $aj); $j = $resp.txt | ConvertFrom-Json
Ver 'GET /api/seguridad da el estado y el resultado' ($resp.cod -eq 200 -and $j.estado -eq 'lista' -and $j.resultado.resumen -eq $rr.resumen) "$($resp.cod) $($resp.txt.Substring(0, [math]::Min(160, $resp.txt.Length)))"
$resp = Pedir (Ctx POST '/api/seguridad' $aj '{}'); $h1 = $Revision.hilo
Ver 'POST /api/seguridad la vuelve a pedir' ($resp.cod -eq 200 -and $Revision.hilo -and $Revision.estado -eq 'revisando') "$($resp.cod) $($resp.txt)"
$resp = Pedir (Ctx POST '/api/seguridad' $aj '{}')
Ver 'un segundo POST mientras corre no lanza otro hilo' ($resp.cod -eq 200 -and [object]::ReferenceEquals($h1, $Revision.hilo)) ''
$resp = Pedir (Ctx GET '/api/seguridad' $aj)
Ver 'mientras corre, GET dice «revisando»' ($resp.cod -eq 200 -and ($resp.txt | ConvertFrom-Json).estado -eq 'revisando') $resp.txt.Substring(0, 60)
Esperar-Hilo; De-Nuevo; Correr-Tareas
Ver 'la segunda revisión termina' ($Revision.estado -eq 'lista' -and $null -eq $Revision.hilo) $Revision.estado
$resp = Pedir (Ctx GET '/api/seguridad' @{})
Ver 'sin clave: 401' ($resp.cod -eq 401) "$($resp.cod)"

# 6) Sin el módulo: no hay ruta ni «vigilancia»; las conexiones nuevas se siguen comparando con las listas
$Modulos.Remove('seguridad'); $na = $E.alertas.Count; $E.vigilaT = $null
Correr-Tareas
$resp = Pedir (Ctx GET '/api/seguridad' $aj)
Ver 'sin el módulo /api/seguridad no existe' ($resp.cod -eq 404 -and $resp.txt -match 'no existe') "$($resp.cod) $($resp.txt)"
$e2 = Partes-Modulos 'estado'
Ver 'sin el módulo el estado no trae «vigilancia» y nadie vigila' (-not $e2.Contains('vigilancia') -and $E.alertas.Count -eq $na) (ConvertTo-Json -Compress $e2)
Revisar-Destino 'nuevo.exe' 'x.malo.example' '1.10.20.7'
Ver 'Revisar-Destino (núcleo, lo llama Consumo) compara con las listas que dejó la revisión' ($E.alertas.Count -eq $na + 1 -and $E.alertas[-1].msg -match 'nuevo\.exe se conectó a x\.malo\.example') $E.alertas[-1].msg
$Fijos.Close()
"FALLAS: $script:fallas"
