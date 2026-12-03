$env:ProgramData = "/home/claude/prueba/pd"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
function Get-NetConnectionProfile { [pscustomobject]@{ Name = 'RedPrueba'; InterfaceAlias = 'Wi-Fi'; IPv4Connectivity = 'Internet'; IPv6Connectivity = 'NoTraffic' } }
function Evento($t, $m) { if ($t -eq 'seguridad') { $Seg.ultimo = $m } }
New-Item -ItemType Directory -Force $DirUI, $DirConsumo | Out-Null
'<html></html>' | Set-Content (Join-Path $DirUI 'index.html'); '' | Set-Content (Join-Path $DirUI 'app.js'); '' | Set-Content (Join-Path $DirUI 'app.css')
$Estaticos = Leer-Estaticos
$Token = 'T' * 43; $Verificador = 'V' * 43
$Ajustes = @{ discreto = $true; dns = 'cloudflare'; bloqueadas = @() }
$ModuloCargando = 'captura'; . /home/claude/kit/TetherLibre/scripts/modulos/captura.ps1; $ModuloCargando = ''
$ModuloCargando = 'analisis'; . /home/claude/kit/TetherLibre/scripts/modulos/analisis.ps1; $ModuloCargando = ''

function Ctx([string]$metodo, [string]$ruta, [hashtable]$cab = @{}, [string]$cuerpo = '', [string]$ip = '127.0.0.1') {
    $h = New-Object Collections.Specialized.NameValueCollection
    if (-not $cab.ContainsKey('Host')) { $h['Host'] = '127.0.0.1:47800' }
    foreach ($k in $cab.Keys) { if ($null -ne $cab[$k]) { $h[$k] = $cab[$k] } }
    $u = [Uri]"http://127.0.0.1:47800$ruta"
    $bytes = [Text.Encoding]::UTF8.GetBytes($cuerpo)
    $req = [pscustomobject]@{ RemoteEndPoint = [pscustomobject]@{ Address = [Net.IPAddress]::Parse($ip) }; Headers = $h; Url = $u; HttpMethod = $metodo
        ContentType = $h['Content-Type']; ContentLength64 = [long]$bytes.Length; InputStream = (New-Object IO.MemoryStream (, $bytes))
        QueryString = [Web.HttpUtility]::ParseQueryString($u.Query) }
    $res = [pscustomobject]@{ StatusCode = 0; ContentType = ''; Headers = (New-Object Net.WebHeaderCollection); ContentLength64 = 0; OutputStream = (New-Object IO.MemoryStream) }
    return [pscustomobject]@{ Request = $req; Response = $res }
}
function Probar([string]$nombre, $ctx, [int]$espera) {
    Atender $ctx
    $c = $ctx.Response.StatusCode
    $txt = [Text.Encoding]::UTF8.GetString($ctx.Response.OutputStream.ToArray())
    '{0,-46} {1} (esperado {2}) {3}' -f $nombre, $c, $espera, $(if ($c -eq $espera) { 'OK' } else { "FALLA $txt" })
}
$ok = @{ Authorization = "Bearer $Token" }
Probar 'Página sin clave' (Ctx GET '/') 200
'   CSP presente: ' + [bool]((Ctx GET '/') | ForEach-Object { Atender $_; $_.Response.Headers['Content-Security-Policy'] })
Probar 'API sin clave' (Ctx GET '/api/estado') 401
Probar 'API con clave equivocada' (Ctx GET '/api/estado' @{ Authorization = 'Bearer ' + ('X' * 43) }) 401
Probar 'Host falso (rebinding DNS)' (Ctx GET '/api/estado' @{ Authorization = "Bearer $Token"; Host = 'atacante.com:47800' }) 421
Probar 'Petición desde otra máquina' (Ctx GET '/api/estado' $ok '' '192.168.1.50') 403
Probar 'Estado con clave correcta' (Ctx GET '/api/estado' $ok) 200
Probar 'Origen ajeno' (Ctx POST '/api/conectar' @{ Authorization = "Bearer $Token"; Origin = 'https://atacante.com'; 'Content-Type' = 'application/json' } '{}') 403
Probar 'Sec-Fetch-Site cross-site' (Ctx GET '/api/estado' @{ Authorization = "Bearer $Token"; 'Sec-Fetch-Site' = 'cross-site' }) 403
Probar 'POST con texto plano (CSRF simple)' (Ctx POST '/api/conectar' @{ Authorization = "Bearer $Token"; 'Content-Type' = 'text/plain' } '{}') 415
Probar 'Bloquear nombre con inyección' (Ctx POST '/api/bloquear' @{ Authorization = "Bearer $Token"; 'Content-Type' = 'application/json' } '{"app":"x\";rm -rf.exe","bloquear":true}') 400
Probar 'Bloquear nombre válido' (Ctx POST '/api/bloquear' @{ Authorization = "Bearer $Token"; 'Content-Type' = 'application/json' } '{"app":"OneDrive.exe","bloquear":true}') 200
'   bloqueadas: ' + ($Ajustes.bloqueadas -join ',')
Probar 'DNS fuera de la lista' (Ctx POST '/api/ajustes' @{ Authorization = "Bearer $Token"; 'Content-Type' = 'application/json' } '{"dns":"evil"}') 400
Probar 'Cerrar con id inválido' (Ctx POST '/api/cerrar' @{ Authorization = "Bearer $Token"; 'Content-Type' = 'application/json' } '{"id":"../../x"}') 400
Probar 'Cuerpo de 20 KB' (Ctx POST '/api/ajustes' @{ Authorization = "Bearer $Token"; 'Content-Type' = 'application/json' } ('{"a":"' + ('x' * 20000) + '"}')) 413
$c = Ctx GET '/api/ping?n=reto-de-prueba-123456' $ok; Atender $c
'Ping HMAC correcto: ' + ((([Text.Encoding]::UTF8.GetString($c.Response.OutputStream.ToArray())) | ConvertFrom-Json).prueba -eq (Hmac $Verificador 'reto-de-prueba-123456'))
Probar 'DNS con valor no booleano' (Ctx POST '/api/dns' @{ Authorization = "Bearer $Token"; 'Content-Type' = 'application/json' } '{"activo":"si"}') 400
Probar 'Captura con acción inválida' (Ctx POST '/api/captura' @{ Authorization = "Bearer $Token"; 'Content-Type' = 'application/json' } '{"accion":"rm -rf"}') 400
Probar 'Análisis sin clave' (Ctx GET '/api/analisis?vista=extremos') 401
Probar 'Análisis con clave' (Ctx GET '/api/analisis?vista=extremos&rango=hoy' $ok) 200
Probar 'Análisis por POST' (Ctx POST '/api/analisis' @{ Authorization = "Bearer $Token"; 'Content-Type' = 'application/json' } '{}') 404
for ($i = 0; $i -lt 20; $i++) { Atender (Ctx GET '/api/estado' @{ Authorization = 'Bearer ' + ('Y' * 43) }) }
Probar 'Clave errada durante el bloqueo' (Ctx GET '/api/estado' @{ Authorization = 'Bearer ' + ('Z' * 43) }) 429
Probar 'Clave correcta durante el bloqueo (la ventana sigue)' (Ctx GET '/api/estado' $ok) 200
Probar 'Origen extraño con clave correcta' (Ctx GET '/api/estado' @{ Authorization = "Bearer $Token"; Origin = 'http://malo.example' }) 403
'   rechazos contados: ' + $Seg.rechazos + ' | último aviso: ' + $Seg.ultimo
