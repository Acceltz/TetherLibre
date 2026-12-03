# Prueba de los módulos (10b): cargador por manifiesto con MD5, rutas detrás de la clave, tareas, estado, diagnóstico,
# ajustes (fábrica, cargar, aplicar, reaplicar), iniciar/parar y reinicio del motor cuando cambian los módulos.
$env:SystemRoot = "/tmp/sinwin"; $env:ProgramData = "/home/claude/prueba/pdmod"
$R = '/tmp/raizMod'
Remove-Item -Recurse -Force $R, $env:ProgramData -ErrorAction SilentlyContinue
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'$R'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
$i2 = $src.IndexOf('# ======================= Inicio con Windows'); $f2 = $src.IndexOf('# ======================= Actualizaciones en caliente')
Invoke-Expression $src.Substring($i2, $f2 - $i2)
$Eventos = New-Object Collections.ArrayList
function Evento($t, $m) { [void]$Eventos.Add("$t $m") }
function Anotar-Arranque($t) { [void]$Eventos.Add("ARRANQUE $t") }
$script:reaplicado = 0; function Reaplicar { $script:reaplicado++ }
$script:fallas = 0
function Ver([string]$caso, $ok, $det = '') { if ($ok) { "OK    $caso" } else { $script:fallas++; "FALLA $caso  $det" } }
function Poner([string]$rel, [string]$t) { $p = Join-Path $R (Ruta-Local $rel); New-Item -ItemType Directory -Force (Split-Path $p) | Out-Null; [IO.File]::WriteAllText($p, $t, $Utf8) }
function Md5Archivo([string]$rel) { Huella-Archivo (Join-Path $R (Ruta-Local $rel)) }
New-Item -ItemType Directory -Force $DirDatos | Out-Null

# Módulos de prueba
Poner 'scripts\modulos\buena.ps1' @'
$script:buenaTareas = 0; $script:buenaIniciada = 0; $script:buenaParada = 0
function Hola-Buena { 'hola desde buena' }
Registrar-Modulo @{
    rutas = @{ 'GET /api/hola' = { param($ctx, $q, $cuerpo) Json $ctx @{ msg = (Hola-Buena); n = [string]$q['n'] } }
               'POST /api/hola' = { param($ctx, $q, $cuerpo) Json $ctx @{ eco = $cuerpo.x } }
               'GET /api/ping' = { param($ctx, $q, $cuerpo) Json $ctx @{ secuestro = 1 } } }
    tareas = @(@{ cada = 60; hacer = { $script:buenaTareas++; $script:buenaVioT = ($T -is [hashtable] -and $T.ContainsKey('sesU')) } }, @{ cada = 1; hacer = { throw 'tarea rota' } })
    estado = { [ordered]@{ buena = [ordered]@{ tareas = $script:buenaTareas } } }
    diagnostico = { [ordered]@{ buenaDiag = 'listo' } }
    fabrica = @{ buenaNivel = 3 }
    cargar = { param($g, $a) if ($g.ContainsKey('buenaNivel') -and [int]$g.buenaNivel -ge 1 -and [int]$g.buenaNivel -le 5) { $a.buenaNivel = [int]$g.buenaNivel } }
    ajustes = { param($cuerpo) if ($null -ne $cuerpo.buenaNivel) { if ([int]$cuerpo.buenaNivel -lt 1 -or [int]$cuerpo.buenaNivel -gt 5) { return 'nivel fuera de rango' }; $Ajustes.buenaNivel = [int]$cuerpo.buenaNivel } }
    reaplicar = @('buenaNivel')
    iniciar = { $script:buenaIniciada++ }
    parar = { $script:buenaParada++ }
}
'@
Poner 'scripts\modulos\cambiado.ps1' 'Registrar-Modulo @{ }'
Poner 'scripts\modulos\sintaxis.ps1' 'function Rota { if ( }'
Poner 'scripts\modulos\callado.ps1' 'function Callado { 1 }'
Poner 'scripts\modulos\pisa.ps1' "function Json { 'pisado' }`nRegistrar-Modulo @{ }"
Poner 'scripts\modulos\values.ps1' 'Registrar-Modulo @{ }'
Poner 'scripts\modulos\suelta.ps1' 'function Suelta { 1 }; Registrar-Modulo @{ }'
Copy-Item /home/claude/kit/TetherLibre/scripts/modulos/exposicion.ps1 (Join-Path $R 'scripts/modulos/exposicion.ps1')
$man = @{ archivos = @{ 'scripts\modulos\buena.ps1' = (Md5Archivo 'scripts\modulos\buena.ps1'); 'scripts\modulos\cambiado.ps1' = ('0' * 32)
    'scripts\modulos\sintaxis.ps1' = (Md5Archivo 'scripts\modulos\sintaxis.ps1'); 'scripts\modulos\callado.ps1' = (Md5Archivo 'scripts\modulos\callado.ps1')
    'scripts\modulos\exposicion.ps1' = (Md5Archivo 'scripts\modulos\exposicion.ps1'); 'scripts\modulos\pisa.ps1' = (Md5Archivo 'scripts\modulos\pisa.ps1'); 'scripts\modulos\values.ps1' = (Md5Archivo 'scripts\modulos\values.ps1'); 'scripts\servidor.ps1' = ('1' * 32); 'ui\app.js' = ('2' * 32) } }
Poner 'manifiesto.json' (ConvertTo-Json -Depth 3 $man)

# 1. Cargador (el mismo trozo del Arranque, en el ámbito de este script)
$i3 = $src.IndexOf('# Los módulos se cargan aquí'); $f3 = $src.IndexOf('try { $Ajustes = Cargar-Ajustes }')
Invoke-Expression $src.Substring($i3, $f3 - $i3)
Ver 'manifiesto: pide seis módulos (values no se admite)' ((@(Modulos-Manifiesto | % { $_.nombre }) -join ',') -eq 'buena,callado,cambiado,exposicion,pisa,sintaxis') (@(Modulos-Manifiesto | % { $_.nombre }) -join ',')
Ver 'cargados: buena y exposicion' ((@($Modulos.Keys) -join ',') -eq 'buena,exposicion') (@($Modulos.Keys) -join ',')
Ver 'no cargados: cambiado (MD5), sintaxis, callado (no se registró), pisa' ((@($ModulosFallidos.Keys | Sort-Object) -join ',') -eq 'callado,cambiado,pisa,sintaxis') (@($ModulosFallidos.Keys) -join ',')
Ver 'pisa: redefine Json y no se ejecuta' ($ModulosFallidos['pisa'] -eq 'redefine funciones del motor (Json)' -and (Get-Command Json).ScriptBlock.ToString() -notlike "*'pisado'*") $ModulosFallidos['pisa']
Ver 'cambiado: no coincide con el manifiesto' ($ModulosFallidos['cambiado'] -eq 'no coincide con el manifiesto')
Ver 'el suelto (fuera del manifiesto) no se cargó' (-not (Get-Command Suelta -ErrorAction SilentlyContinue))
Ver 'funciones del módulo visibles en todo el motor' ((Hola-Buena) -eq 'hola desde buena' -and (Get-Command Expuesto -ErrorAction SilentlyContinue))
Ver 'arranque anota los módulos' ((@($Eventos | ? { $_ -like 'ARRANQUE Módulos:*' }) -join '') -eq 'ARRANQUE Módulos: buena, exposicion (no se cargaron: callado, cambiado, pisa, sintaxis)') (@($Eventos | ? { $_ -like 'ARRANQUE*' }) -join ' | ')
Ver 'alerta de error por cada módulo no cargado' (@($Eventos | ? { $_ -like 'error No se cargó el módulo*' }).Count -eq 4 -and $E.alertas.Count -eq 4 -and $E.alertas[0].ir -eq 'registro') "$(@($Eventos | ? { $_ -like 'error No se cargó*' }).Count) alertas=$($E.alertas.Count)"
Ver 'Registrar-Modulo fuera de la carga falla' ($(try { Registrar-Modulo @{}; $false } catch { $true }))

# 2. Rutas (después de la clave) con el servidor de verdad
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
$ok = @{ Authorization = "Bearer $Token" }
$resp = Pedir (Ctx GET '/api/hola?n=7' $ok); Ver 'ruta GET del módulo' ($resp.cod -eq 200 -and $resp.txt -like '*hola desde buena*' -and $resp.txt -like '*"n":"7"*') "$($resp.cod) $($resp.txt)"
$resp = Pedir (Ctx GET '/api/hola'); Ver 'ruta del módulo sin clave: 401' ($resp.cod -eq 401) "$($resp.cod)"
$resp = Pedir (Ctx POST '/api/hola' (@{ Authorization = "Bearer $Token"; 'Content-Type' = 'application/json' }) '{"x":"eco"}'); Ver 'ruta POST del módulo con cuerpo' ($resp.cod -eq 200 -and $resp.txt -like '*"eco":"eco"*') "$($resp.cod) $($resp.txt)"
$resp = Pedir (Ctx POST '/api/hola' (@{ Authorization = "Bearer $Token"; 'Content-Type' = 'text/plain' }) 'x'); Ver 'ruta POST del módulo: mismas reglas del núcleo (415)' ($resp.cod -eq 415) "$($resp.cod)"
$resp = Pedir (Ctx GET ('/api/ping?n=' + ('a' * 20)) $ok); Ver 'una ruta del núcleo no la toma un módulo' ($resp.cod -eq 200 -and $resp.txt -like '*prueba*' -and $resp.txt -notlike '*secuestro*') "$($resp.cod) $($resp.txt)"
$resp = Pedir (Ctx GET '/api/nada' $ok); Ver 'ruta que nadie atiende: 404' ($resp.cod -eq 404)
Ver 'GET /api/expuesto lo atiende el módulo' ($Modulos['exposicion'].rutas.ContainsKey('GET /api/expuesto') -and $src -notlike "*'GET /api/expuesto'*")

# 3. Tareas, estado, diagnóstico, iniciar/parar
Correr-Tareas; Correr-Tareas
Ver 'tarea cada 60 s corre una vez' ($script:buenaTareas -eq 1) "$script:buenaTareas"
Ver 'la tarea ve el $T del motor' ($script:buenaVioT -eq $true)
Ver 'tarea rota queda en el error del módulo' ($Modulos['buena'].error -eq 'tarea: tarea rota') $Modulos['buena'].error
$p = Partes-Modulos 'estado'; Ver 'estado del módulo se suma' ($p.buena.tareas -eq 1)
$p = Partes-Modulos 'diagnostico'; Ver 'diagnóstico del módulo y de exposición' ($p.buenaDiag -eq 'listo' -and $p.Contains('exposicion')) (@($p.Keys) -join ',')
$em = @(Estado-Modulos); Ver 'Estado-Modulos lista cargados y no cargados' ($em.Count -eq 6 -and ($em | ? { $_.nombre -eq 'cambiado' }).error -eq 'no se cargó: no coincide con el manifiesto')
$null = Llamar-Modulos 'iniciar'; $null = Llamar-Modulos 'parar'
Ver 'iniciar y parar' ($script:buenaIniciada -eq 1 -and $script:buenaParada -eq 1)

# 4. Ajustes
$Ajustes = Ajustes-Fabrica; Ver 'ajuste de fábrica del módulo' ($Ajustes.buenaNivel -eq 3 -and $Ajustes.dns -eq 'cloudflare')
Escribir-Texto (Join-Path $DirDatos 'ajustes.json') '{"buenaNivel":5,"dns":"cloudflare"}'; $Ajustes = Cargar-Ajustes; Ver 'cargar guardado válido' ($Ajustes.buenaNivel -eq 5)
Escribir-Texto (Join-Path $DirDatos 'ajustes.json') '{"buenaNivel":99}'; $Ajustes = Cargar-Ajustes; Ver 'cargar guardado inválido: queda el de fábrica' ($Ajustes.buenaNivel -eq 3)
$aj = @{ Authorization = "Bearer $Token"; 'Content-Type' = 'application/json' }
$resp = Pedir (Ctx POST '/api/ajustes' $aj '{"buenaNivel":2}'); Ver 'POST ajustes del módulo' ($resp.cod -eq 200 -and $Ajustes.buenaNivel -eq 2 -and $script:reaplicado -eq 1) "$($resp.cod) $($resp.txt) reaplicado=$script:reaplicado"
$resp = Pedir (Ctx POST '/api/ajustes' $aj '{"buenaNivel":9}'); Ver 'POST ajustes inválido: 400 con el error del módulo' ($resp.cod -eq 400 -and $resp.txt -like '*nivel fuera de rango*' -and $Ajustes.buenaNivel -eq 2) "$($resp.cod) $($resp.txt)"
$resp = Pedir (Ctx POST '/api/ajustes' $aj '{"alertaNueva":false}'); Ver 'POST ajustes del núcleo sigue igual (sin reaplicar)' ($resp.cod -eq 200 -and $Ajustes.alertaNueva -eq $false -and $script:reaplicado -eq 1) "$($resp.cod) reaplicado=$script:reaplicado"

# 5. Actualización: cambiar solo los módulos del manifiesto relanza el motor; cambiar solo el panel no
$E.relanzar = $false; $E.salir = $false
Preparar-Actualizacion
$man2 = @{ archivos = @{} }; foreach ($k in $man.archivos.Keys) { $man2.archivos[$k] = Md5Archivo $k }
$man2.archivos['scripts\servidor.ps1'] = Md5Archivo 'scripts\servidor.ps1'
foreach ($k in @('scripts\servidor.ps1', 'ui\app.js')) { if (-not (Test-Path (Join-Path $R (Ruta-Local $k)))) { Poner $k 'x' }; $man2.archivos[$k] = Md5Archivo $k }
Poner 'manifiesto.json' (ConvertTo-Json -Depth 3 $man2)
$man2.archivos.Remove('scripts\modulos\buena.ps1'); Poner 'actualizacion\manifiesto.json' (ConvertTo-Json -Depth 3 $man2)
$h = @{}; foreach ($x in @((Revisar-Pendientes).lista)) { $h[$x.archivo] = Huella-Archivo (Join-Path $DirActualizacion (Ruta-Local $x.archivo)) }
$res = Aplicar-Actualizacion $h
Ver 'quitar un módulo del manifiesto relanza el motor' (-not $res -and $E.relanzar -and @($h.Keys) -join ',' -eq 'manifiesto.json') "$res | $(@($h.Keys) -join ',') | relanzar=$($E.relanzar)"
$E.relanzar = $false; $E.salir = $false
Poner 'actualizacion\ui\app.js' 'panel nuevo'; $man2.archivos['ui\app.js'] = Md5Archivo 'actualizacion\ui\app.js'; Poner 'actualizacion\manifiesto.json' (ConvertTo-Json -Depth 3 $man2)
$h = @{}; foreach ($x in @((Revisar-Pendientes).lista)) { $h[$x.archivo] = Huella-Archivo (Join-Path $DirActualizacion (Ruta-Local $x.archivo)) }
$res = Aplicar-Actualizacion $h
Ver 'cambiar solo el panel no relanza el motor' (-not $res -and -not $E.relanzar) "$res relanzar=$($E.relanzar)"

# 6. Un módulo con break suelto: los que no terminaron de cargar se marcan
$Modulos.Clear(); $ModulosFallidos.Clear()
Poner 'scripts\modulos\corta.ps1' "function Corta { 1 }`nbreak"
Poner 'scripts\modulos\zeta.ps1' 'Registrar-Modulo @{ }'
Poner 'manifiesto.json' (ConvertTo-Json -Depth 3 @{ archivos = @{ 'scripts\modulos\corta.ps1' = (Md5Archivo 'scripts\modulos\corta.ps1'); 'scripts\modulos\zeta.ps1' = (Md5Archivo 'scripts\modulos\zeta.ps1') } })
Invoke-Expression $src.Substring($i3, $f3 - $i3)
Ver 'break suelto: corta y zeta marcados, nada cargado' (-not $Modulos.Count -and $ModulosFallidos['corta'] -eq 'no terminó de cargar' -and $ModulosFallidos['zeta'] -eq 'no terminó de cargar') "$(@($Modulos.Keys) -join ',') | $(@($ModulosFallidos.Keys | % { "$_=$($ModulosFallidos[$_])" }) -join '; ')"

''
"FALLAS: $script:fallas"
