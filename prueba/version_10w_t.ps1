# Versiones de GitHub (módulo version): comparación, consulta, descarga y todo lo que se debe rechazar, con un GitHub falso local.
$env:SystemRoot = '/tmp/sinwin'; $env:ProgramData = '/home/claude/prueba/pdver'; $kit = '/home/claude/kit/TetherLibre'; $R = '/tmp/raizVer'
Remove-Item -Recurse -Force $R, $env:ProgramData -ErrorAction SilentlyContinue
$src = Get-Content "$kit/scripts/servidor.ps1" -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'$R'"))
$ast = [Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
$i2 = $src.IndexOf('# ======================= Inicio con Windows'); $f2 = $src.IndexOf('# ======================= Actualizaciones en caliente'); Invoke-Expression $src.Substring($i2, $f2 - $i2)
$ModuloCargando = 'version'; . "$kit/scripts/modulos/version.ps1"; $ModuloCargando = ''
$script:fallas = 0; function Ver([string]$n, $ok, $det = '') { if ($ok) { "OK    $n" } else { $script:fallas++; "FALLA $n | $det" } }
$script:ev = @(); function Evento($t, $m) { $script:ev += "$t $m" }; $script:resp = $null; function Json($ctx, $o, [int]$c = 200) { $script:resp = @{ cod = $c; o = $o } }
New-Item -ItemType Directory -Force $DirDatos, "$R/scripts/modulos", "$R/ui" | Out-Null; $Ajustes = Ajustes-Fabrica; $Seg.carpeta = 'blindada'; $utf = New-Object Text.UTF8Encoding $false

"--- Comparar versiones"
$RevServidor = '10w'
Ver 'más nuevas que 10w: 10x, 10aa, 10w-b, 11a' (@('10x', '10aa', '10w-b', '11a' | Where-Object { Version-MasNueva $_ }).Count -eq 4)
Ver 'no lo son: 10w, 10v, 9z, 10s-c' (-not @('10w', '10v', '9z', '10s-c' | Where-Object { Version-MasNueva $_ }).Count)
Ver 'nombres raros no cuentan' (-not @('', 'v99', '99', '10x/../..', "10x`n", '10X', '10xyz' | Where-Object { Version-MasNueva $_ }).Count)

"--- GitHub falso"
$l = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $l.Start(); $pt = $l.LocalEndpoint.Port; $l.Stop(); $base = "http://127.0.0.1:$pt"
$Web = [hashtable]::Synchronized(@{ pedidos = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); fin = $false })
$job = Start-ThreadJob { param($Web, $base) $h = New-Object Net.HttpListener; $h.Prefixes.Add("$base/"); $h.Start()
    while (-not $Web.fin) { $t = $h.GetContextAsync(); while (-not $t.Wait(100)) { if ($Web.fin) { $h.Stop(); return } }; $c = $t.Result; $u = $c.Request.Url.AbsolutePath
        [void]$Web.pedidos.Add("$u|$($c.Request.UserAgent)|$($c.Request.Headers['Authorization'])|$($c.Request.Url.Query)"); $b = $Web[$u]
        if ($b) { $c.Response.OutputStream.Write($b, 0, $b.Length) } else { $c.Response.StatusCode = 404 }; $c.Response.Close() } } -ArgumentList $Web, $base
$api = "/repos/$RepoGitHub/releases/latest"
function Hex($b) { [BitConverter]::ToString($b).Replace('-', '').ToLower() }
function Armar([hashtable]$arch, [string]$tag = '10x', [hashtable]$man = $null, [switch]$sinMan) {
    # Zip como el de herramientas/armar_version.py
    Add-Type -AssemblyName System.IO.Compression; $ms = New-Object IO.MemoryStream; $z = New-Object IO.Compression.ZipArchive($ms, 'Create', $true)
    if (-not $man) { $man = @{}; foreach ($k in $arch.Keys) { $man[$k] = Hex ([Security.Cryptography.MD5]::Create().ComputeHash($utf.GetBytes($arch[$k]))) } }
    $todo = $arch.Clone(); if (-not $sinMan) { $todo['manifiesto.json'] = ConvertTo-Json @{ archivos = $man } }
    foreach ($k in $todo.Keys) { $s = $z.CreateEntry($k.Replace('\', '/')).Open(); $b = $utf.GetBytes($todo[$k]); $s.Write($b, 0, $b.Length); $s.Dispose() }
    $z.Dispose(); return , $ms.ToArray() }
function Publicar([byte[]]$zip, [string]$tag = '10x', $cambia = $null) {
    $a = [ordered]@{ name = "TetherLibre-$tag.zip"; size = $zip.Length; digest = "sha256:$(Hex ([Security.Cryptography.SHA256]::Create().ComputeHash($zip)))"; browser_download_url = "https://github.com/$RepoGitHub/releases/download/$tag/TetherLibre-$tag.zip" }
    if ($cambia) { foreach ($k in $cambia.Keys) { $a[$k] = $cambia[$k] } }
    $Web[$api] = $utf.GetBytes((ConvertTo-Json @{ tag_name = $tag; assets = @(@{ name = 'otro.txt' }, $a) } -Depth 5)); $Web['/z.zip'] = $zip }
function Consultar { $Novedad.x = $null; $Novedad.error = ''; $Novedad.estado = 'buscando'; Consultar-Version $Novedad (Defs @('Traer-Bytes', 'Orden-Version')) $RepoGitHub $base }
function Bajar { $Novedad.estado = 'bajando'; $x = $Novedad.x.Clone(); $x.url = "$base/z.zip"; Descargar-Version $Novedad (Defs @('Traer-Bytes')) $x $DirVersion $RutaActualizable $ArchManifiesto }
$bueno = @{ 'TetherLibre.exe' = 'EXE'; 'LEEME.txt' = 'leeme'; 'scripts\servidor.ps1' = "`$VersionApp = '$VersionApp'`n`$RevServidor = '10x'"; 'scripts\modulos\version.ps1' = 'm'; 'ui\app.js' = 'js' }

Consultar; Ver 'sin versiones publicadas (404) no es un error' ($Novedad.estado -eq 'sin versiones' -and -not $Novedad.error) "$($Novedad.estado) $($Novedad.error)"
Publicar (Armar $bueno); Consultar
Ver 'encuentra la 10x con su huella' ($Novedad.x.tag -eq '10x' -and $Novedad.x.sha.Length -eq 64 -and (Estado-Novedad).nueva -eq '10x') $Novedad.error
Ver 'la consulta no lleva nada del PC (ni clave, ni parámetros)' (@($Web.pedidos)[-1] -eq "$api|TetherLibre||") @($Web.pedidos)[-1]
Bajar; Ver 'baja, comprueba y deja lista la versión' ($Novedad.estado -eq 'bajada' -and (Test-Path "$DirVersion/manifiesto.json")) $Novedad.error
$rv = Revisar-Pendientes; Ver 'se ofrece con el mismo flujo de siempre' (-not $rv.error -and @($rv.lista).Count -eq 6) "$($rv.error) $(@($rv.lista).Count)"
$script:texto = ''; function Iniciar-Hilo($g, $a) { $script:texto = $a[1]; @{ ps = $null; asinc = @{ IsCompleted = $true } } }
$e1 = Pedir-Actualizacion; Ver 'el cuadro dice que viene de GitHub' (-not $e1 -and $script:texto -like "*versión publicada en github.com/$RepoGitHub*") "$e1 $($script:texto)"
$hu = $E.confirmacion.huellas; $E.confirmacion = $null; function Guardar-Reinicio { }; function Modulos-Manifiesto { @() }
$e2 = Aplicar-Actualizacion $hu; Ver 'instala exactamente eso y deja de ofrecerla' (-not $e2 -and [IO.File]::ReadAllText("$R/ui/app.js") -eq 'js' -and -not (Test-Path "$DirVersion/manifiesto.json") -and (Dir-Pendientes) -eq $DirActualizacion) $e2
$Seg.carpeta = 'sin blindar'; [IO.File]::WriteAllText("$DirVersion/manifiesto.json", '{}'); Ver 'sin carpeta blindada no se usa lo bajado' ((Dir-Pendientes) -eq $DirActualizacion); $Seg.carpeta = 'blindada'
[IO.File]::WriteAllText("$DirVersion/scripts/servidor.ps1", "`$RevServidor = '10w'"); & $Modulos['version'].iniciar; Ver 'lo bajado que ya no es más nuevo no se ofrece al abrir' (-not (Test-Path "$DirVersion/manifiesto.json"))

"--- Lo que se rechaza"
function Mal([string]$n, [byte[]]$z, [string]$dice) { Remove-Item -Recurse -Force $DirVersion -ErrorAction SilentlyContinue; Publicar $z; Consultar; Bajar; Ver $n ($Novedad.estado -eq 'error' -and $Novedad.error -like "*$dice*" -and -not (Test-Path $DirVersion)) "$($Novedad.estado) $($Novedad.error)" }
Publicar (Armar $bueno); Consultar; $Web['/z.zip'] = $utf.GetBytes('otra cosa'); Remove-Item -Recurse -Force $DirVersion -ErrorAction SilentlyContinue; Bajar; Ver 'contenido cambiado: la huella no coincide y no escribe nada' ($Novedad.error -like '*huella no coincide*' -and -not (Test-Path $DirVersion)) $Novedad.error
$m = $bueno.Clone(); $m['..\..\Windows\x.ps1'] = 'x'; Mal 'una ruta que sale de la carpeta' (Armar $m) 'no permitido'
$m = $bueno.Clone(); $m['bin\windows\sing-box.exe'] = 'x'; Mal 'un binario que no se actualiza por aquí' (Armar $m) 'no permitido'
$m = @{}; foreach ($k in $bueno.Keys) { $m[$k] = '0' * 32 }; Mal 'un archivo que no es el del manifiesto' (Armar $bueno '10x' $m) 'no es el que pide el manifiesto'
$m = @{}; foreach ($k in $bueno.Keys) { if ($k -ne 'ui\app.js') { $m[$k] = Hex ([Security.Cryptography.MD5]::Create().ComputeHash($utf.GetBytes($bueno[$k]))) } }; Mal 'un archivo que el manifiesto no lista' (Armar $bueno '10x' $m) 'no lista'
Mal 'sin manifiesto' (Armar $bueno -sinMan) 'no trae su manifiesto'
$m = $bueno.Clone(); $m.Remove('TetherLibre.exe'); Mal 'sin la ventana' (Armar $m) 'falta TetherLibre.exe'
$m = $bueno.Clone(); $m['scripts\servidor.ps1'] = "`$RevServidor = '10a'"; Mal 'un motor de otra versión' (Armar $m) 'no es de la versión 10x'
Publicar (Armar $bueno) '10x' @{ browser_download_url = 'https://otro.example/TetherLibre-10x.zip' }; Consultar; Ver 'un enlace que no es de este repositorio' (-not $Novedad.x -and $Novedad.error -like '*no se puede comprobar*') $Novedad.error
Publicar (Armar $bueno) '10x' @{ digest = $null }; Consultar; Ver 'sin huella de GitHub' (-not $Novedad.x -and $Novedad.error -like '*no se puede comprobar*') $Novedad.error

"--- Panel y ajuste"
$r = $Modulos['version'].rutas['POST /api/novedad']; Publicar (Armar $bueno '10v') '10v'; Consultar; & $r $null $null @{ accion = 'instalar' }; Ver 'no instala una versión anterior' ($script:resp.cod -eq 400) ''
Publicar (Armar $bueno); Consultar; $Seg.carpeta = 'sin blindar'; & $r $null $null @{ accion = 'instalar' }; Ver 'sin carpeta blindada manda a GitHub' ($script:resp.cod -eq 400 -and $script:resp.o.error -like '*github.com*') ''; $Seg.carpeta = 'blindada'
$script:lanz = 0; function Iniciar-Hilo { $script:lanz++; @{ ps = $null; asinc = @{ IsCompleted = $false } } }; $Novedad.hilo = $null; $Novedad.prox = [datetime]::MinValue
Avanzar-Version; Ver 'al abrir espera un minuto' ($script:lanz -eq 0); $Novedad.prox = (Get-Date).AddSeconds(-1); $Ajustes.buscarVersion = $false; Avanzar-Version; Ver 'apagado en Ajustes no consulta' ($script:lanz -eq 0)
$Ajustes.buscarVersion = $true; Avanzar-Version; Ver 'encendido consulta, y la próxima es en un día' ($script:lanz -eq 1 -and ($Novedad.prox - (Get-Date)).TotalHours -gt 23)
$Web.fin = $true; $null = Wait-Job $job -Timeout 5; Remove-Job $job -Force
"FALLAS: $script:fallas"
