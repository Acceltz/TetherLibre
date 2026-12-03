# Prueba del actualizador con manifiesto (10a): rutas permitidas, subcarpetas nuevas, incompleta, cambios después de aceptar,
# sin manifiesto como antes, y el panel servido con todo ui\. Imprime OK/FALLA por caso.
$env:SystemRoot = "/tmp/sinwin"; $env:ProgramData = "/home/claude/prueba/pdm"
$R = '/tmp/raizM'
Remove-Item -Recurse -Force $R, $env:ProgramData -ErrorAction SilentlyContinue
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'$R'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$i2 = $src.IndexOf('# ======================= Inicio con Windows'); $f2 = $src.IndexOf('# ======================= Actualizaciones en caliente')
Invoke-Expression $src.Substring($i2, $f2 - $i2)
$Eventos = New-Object Collections.ArrayList
function Evento($t, $m) { [void]$Eventos.Add("$t $m") }
$script:fallas = 0
function Ver([string]$caso, $ok, $det = '') { if ($ok) { "OK    $caso" } else { $script:fallas++; "FALLA $caso  $det" } }
function Md5([string]$t) { Huella-Bytes ($Utf8.GetBytes($t)) }
function Poner([string]$rel, [string]$t) { $p = Join-Path $R (Ruta-Local $rel); New-Item -ItemType Directory -Force (Split-Path $p) | Out-Null; [IO.File]::WriteAllText($p, $t, $Utf8) }
function Leer([string]$rel) { $p = Join-Path $R (Ruta-Local $rel); if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllText($p) } else { '<no está>' } }
function Manifiesto($archivos) { Poner 'actualizacion\manifiesto.json' (ConvertTo-Json -Depth 3 @{ archivos = $archivos }) }
function Aceptar { $h = @{}; foreach ($x in @((Revisar-Pendientes).lista)) { $h[$x.archivo] = Huella-Archivo (Join-Path $DirActualizacion (Ruta-Local $x.archivo)) }; return $h }
New-Item -ItemType Directory -Force $DirDatos | Out-Null
Preparar-Actualizacion

# Programa instalado
$motorViejo = "`$VersionApp = '$VersionApp'`n# motor viejo"
Poner 'scripts\servidor.ps1' $motorViejo; Poner 'ui\index.html' 'indice'; Poner 'ui\app.js' 'viejo'; Poner 'ui\app.css' 'css'; Poner 'LEEME.txt' 'leeme'; Poner 'TetherLibre.exe' 'exe'

# 1. Sin manifiesto: lo de siempre
Poner 'actualizacion\ui\app.js' 'nuevo-sin-manifiesto'
$rv = Revisar-Pendientes
Ver 'sin manifiesto ofrece solo los de siempre que cambiaron' (($rv.lista | % { $_.archivo }) -join ',' -eq 'ui\app.js' -and -not $rv.error) (($rv.lista | % { $_.archivo }) -join ',')
$h = Aceptar
Poner 'actualizacion\ui\app.js' 'cambiado-despues'
Ver 'sin manifiesto: cambiado después de aceptar no se instala' ((Aplicar-Actualizacion $h) -like 'Los archivos cambiaron*' -and (Leer 'ui\app.js') -eq 'viejo')
Poner 'actualizacion\ui\app.js' 'nuevo-sin-manifiesto'
Ver 'sin manifiesto instala' (-not (Aplicar-Actualizacion $h) -and (Leer 'ui\app.js') -eq 'nuevo-sin-manifiesto')
Ver 'sin manifiesto: cambiar un .js no relanza el motor' (-not $E.relanzar)

# 2. Manifiesto con archivos y subcarpetas nuevas
Poner 'actualizacion\ui\app.js' 'app-10'; Poner 'actualizacion\ui\vistas\juegos.js' 'vista-juegos'; Poner 'actualizacion\scripts\modulos\juegos.ps1' '# modulo'
$m = @{ 'TetherLibre.exe' = (Md5 'exe'); 'LEEME.txt' = (Md5 'leeme'); 'scripts\servidor.ps1' = (Md5 $motorViejo); 'ui\index.html' = (Md5 'indice')
        'ui\app.css' = (Md5 'css'); 'ui\app.js' = (Md5 'app-10'); 'ui\vistas\juegos.js' = (Md5 'vista-juegos'); 'scripts\modulos\juegos.ps1' = (Md5 '# modulo') }
Manifiesto $m
$rv = Revisar-Pendientes
$lista = ($rv.lista | % { $_.archivo }) -join ','
Ver 'manifiesto ofrece lo nuevo y él de último' ($lista -eq 'scripts\modulos\juegos.ps1,ui\app.js,ui\vistas\juegos.js,manifiesto.json' -and -not $rv.error) "$lista | $($rv.error)"
$h = Aceptar
$res = Aplicar-Actualizacion $h
Ver 'manifiesto instala en subcarpetas nuevas' (-not $res -and (Leer 'ui\vistas\juegos.js') -eq 'vista-juegos' -and (Leer 'scripts\modulos\juegos.ps1') -eq '# modulo' -and (Leer 'ui\app.js') -eq 'app-10') "$res"
Ver 'manifiesto queda instalado en la raíz' ((Huella-Archivo (Join-Path $R 'manifiesto.json')) -eq (Huella-Archivo (Join-Path $DirActualizacion 'manifiesto.json')))
Ver 'un archivo nuevo en scripts relanza el motor' ([bool]$E.relanzar); $E.relanzar = $false; $E.salir = $false
$rv = Revisar-Pendientes
Ver 'después de instalar no queda nada pendiente' (-not @($rv.lista).Count -and -not $rv.error) "$(($rv.lista | % { $_.archivo }) -join ',') $($rv.error)"

# 3. Incompleta: falta un archivo o no coincide
$m['ui\vistas\redes.js'] = Md5 'vista-redes'; Manifiesto $m
$rv = Revisar-Pendientes
Ver 'falta un archivo: error y nada ofrecido' ($rv.error -like 'falta ui\vistas\redes.js*' -and -not @($rv.lista).Count) "$($rv.error)"
Ver 'falta un archivo: Pedir no abre el cuadro' ((Pedir-Actualizacion) -like 'La actualización todavía no se puede instalar*' -and -not $E.confirmacion)
Poner 'actualizacion\ui\vistas\redes.js' 'a medio copiar'
$rv = Revisar-Pendientes
Ver 'archivo distinto al del manifiesto: error' ($rv.error -like 'ui\vistas\redes.js no es el que pide*' -and -not @($rv.lista).Count) "$($rv.error)"
Ver 'incompleta: Aplicar no instala' ((Aplicar-Actualizacion @{}) -like 'No se instaló nada*' -and (Leer 'ui\vistas\redes.js') -eq '<no está>')

# 4. Rutas y huellas no permitidas
foreach ($mala in @('..\..\fuera.ps1', 'scripts\..\..\fuera.ps1', 'C:\Windows\x.ps1', '\\servidor\x.ps1', 'ui\a\b\c.js', 'bin\sing-box.exe', 'ui\x.exe',
                    'scripts\x.ps1:oculto', 'scripts/x.ps1', 'manifiesto.json', 'ui\.js', 'ui\..js', 'TetherLibre.exe\x', 'scripts\x.ps1 ', 'scripts\.\x.ps1', "scripts\x.ps1`n", 'ui\..\..\x.js', 'SCRIPTS\x.ps1', 'Ui\x.js', 'ui\App.js', "ui\$([char]0x212A).js", 'tetherlibre.exe')) {
    Manifiesto @{ $mala = (Md5 'x') }
    $rv = Revisar-Pendientes
    Ver "ruta no permitida: $mala" ($rv.error -like 'el manifiesto pide algo no permitido*' -and -not @($rv.lista).Count) "$($rv.error)"
}
Manifiesto @{ 'ui\app.js' = 'no-es-md5' }; Ver 'huella que no es MD5' ((Revisar-Pendientes).error -like '*no permitido*')
Manifiesto @{ 'ui\app.js' = 5 }; Ver 'huella que no es texto' ((Revisar-Pendientes).error -like '*no permitido*')
Poner 'actualizacion\manifiesto.json' '{ esto no es json'; Ver 'manifiesto dañado' ((Revisar-Pendientes).error -eq 'el manifiesto está dañado.')
Poner 'actualizacion\manifiesto.json' '{"archivos":{}}'; Ver 'manifiesto vacío' ((Revisar-Pendientes).error -eq 'el manifiesto está dañado.')
Poner 'actualizacion\manifiesto.json' '[1,2]'; Ver 'manifiesto que es una lista' ((Revisar-Pendientes).error -eq 'el manifiesto está dañado.')
Poner 'actualizacion\manifiesto.json' ('{"archivos":{"Keys":"LEEME.txt","LEEME.txt":"' + (Md5 'leeme') + '","..\\..\\fuera.ps1":"' + (Md5 'x') + '"}}')
Ver 'una clave «Keys» no salta la revisión' ((Revisar-Pendientes).error -like '*no permitido*') "$((Revisar-Pendientes).error)"
Poner 'actualizacion\manifiesto.json' ('{"archivos":[{"ui\\app.js":"' + (Md5 'x') + '"}]}'); Ver 'archivos dentro de una lista' ((Revisar-Pendientes).error -eq 'el manifiesto está dañado.')
Poner 'actualizacion\manifiesto.json' ('{"archivos":{"ui\\app.js":"' + (Md5 'x') + '"},"relleno":"' + ('x' * 300000) + '"}'); Ver 'manifiesto demasiado grande' ((Revisar-Pendientes).error -eq 'el manifiesto es demasiado grande.')
Ver 'ninguna ruta mala dejó archivos fuera' (-not (Test-Path '/tmp/fuera.ps1') -and -not (Test-Path (Join-Path $R 'bin')))

# 5. Cambios después de aceptar: no se instala nada (ni a medias)
Remove-Item -Recurse -Force (Join-Path $DirActualizacion 'ui\vistas'), (Join-Path $DirActualizacion 'scripts\modulos') -ErrorAction SilentlyContinue
Poner 'actualizacion\ui\app.js' 'app-11'; Poner 'actualizacion\LEEME.txt' 'leeme-11'
$m.Remove('ui\vistas\redes.js'); $m['ui\vistas\juegos.js'] = Md5 'vista-juegos'; $m['ui\app.js'] = Md5 'app-11'; $m['LEEME.txt'] = Md5 'leeme-11'
Remove-Item (Join-Path $R 'ui\vistas\juegos.js'); Poner 'actualizacion\ui\vistas\juegos.js' 'vista-juegos'; Poner 'actualizacion\scripts\modulos\juegos.ps1' '# modulo'
Manifiesto $m
$h = Aceptar
Ver 'se aceptan 4 (LEEME, app.js, vista, manifiesto)' ($h.Count -eq 4) "$($h.Keys -join ',')"
Poner 'actualizacion\ui\vistas\juegos.js' 'vista-juegos'   # mismo contenido, otra hora: sigue valiendo
Ver 'mismo contenido reescrito sí se instala' (-not (Aplicar-Actualizacion $h) -and (Leer 'ui\app.js') -eq 'app-11')
Poner 'actualizacion\ui\app.js' 'app-12'; $m['ui\app.js'] = Md5 'app-12'; Manifiesto $m
$h = Aceptar
Poner 'actualizacion\ui\app.js' 'app-12-cambiado'
Ver 'archivo cambiado después de aceptar: nada' ((Aplicar-Actualizacion $h) -like 'No se instaló nada*' -and (Leer 'ui\app.js') -eq 'app-11')
$m['ui\app.js'] = Md5 'app-12-cambiado'; Manifiesto $m
Ver 'archivo y manifiesto cambiados después de aceptar: nada' ((Aplicar-Actualizacion $h) -match '^(Los archivos cambiaron|Lo que hay para instalar ya no es)' -and (Leer 'ui\app.js') -eq 'app-11')
$m['ui\app.js'] = Md5 'app-12'; Manifiesto $m
Poner 'actualizacion\ui\app.js' 'app-12'
$m['ui\app.css'] = Md5 'css-12'; Poner 'actualizacion\ui\app.css' 'css-12'; Manifiesto $m
Ver 'manifiesto cambiado después de aceptar: nada' ((Aplicar-Actualizacion $h) -match 'no se aceptaron|cambiaron' -and (Leer 'ui\app.js') -eq 'app-11' -and (Leer 'ui\app.css') -eq 'css')

$h = Aceptar; $h['ui\otro.js'] = 'x'
Ver 'aceptado de más (instalaría solo una parte): nada' ((Aplicar-Actualizacion $h) -like 'Lo que hay para instalar ya no es*' -and (Leer 'ui\app.css') -eq 'css')

# 6. Motor de otra versión sin su ventana
Poner 'actualizacion\scripts\servidor.ps1' "`$VersionApp = '2099.01.01.1'"; $m['scripts\servidor.ps1'] = Md5 "`$VersionApp = '2099.01.01.1'"; Manifiesto $m
Ver 'motor de otra versión sin su TetherLibre.exe' ((Pedir-Actualizacion) -like '*sin su TetherLibre.exe*' -and -not $E.confirmacion)

# 6b. La ventana se instala primero, el manifiesto de último, y un destino de solo lectura se sobrescribe
Poner 'actualizacion\scripts\servidor.ps1' $motorViejo; $m['scripts\servidor.ps1'] = Md5 $motorViejo
Poner 'actualizacion\TetherLibre.exe' 'exe-2'; $m['TetherLibre.exe'] = Md5 'exe-2'; Manifiesto $m
[IO.File]::SetAttributes((Join-Path $R 'ui/app.css'), [IO.FileAttributes]::ReadOnly)
$E.reabrir = $false; $h = Aceptar; $res = Aplicar-Actualizacion $h
Ver 'ventana primero y manifiesto al final' (-not $res -and $Eventos[$Eventos.Count - 1] -eq 'info Actualización instalada: TetherLibre.exe, ui\app.css, ui\app.js, manifiesto.json') "$res | $($Eventos[$Eventos.Count - 1])"
Ver 'ventana nueva instalada y la anterior guardada' ((Leer 'TetherLibre.exe') -eq 'exe-2' -and (Leer 'TetherLibre.anterior.exe') -eq 'exe' -and $E.reabrir)
Ver 'destino de solo lectura sobrescrito' ((Leer 'ui\app.css') -eq 'css-12')

# 7. Panel: todo ui\ y una subcarpeta, solo tipos conocidos, recarga cuando cambia
$DirUI = Join-Path $R 'ui'
Poner 'ui\vistas\juegos.js' 'vista'; Poner 'ui\icono.png' 'png'; Poner 'ui\otro.exe' 'no'; Poner 'ui\a\b\hondo.js' 'no'
$t = Leer-Estaticos
$claves = (@($t.Keys) | Sort-Object) -join ','
Ver 'panel sirve /, /app.js, /vistas/juegos.js, /icono.png y no .exe ni dos niveles' ($claves -eq '/,/app.css,/app.js,/icono.png,/vistas/juegos.js') $claves
Ver 'tipo de /vistas/juegos.js' ($t['/vistas/juegos.js'].tipo -like 'text/javascript*' -and $Utf8.GetString($t['/vistas/juegos.js'].bytes) -eq 'vista')
$m1 = Marcas-UI; Start-Sleep -Milliseconds 50; $m2 = Marcas-UI
Ver 'marca estable sin cambios' ($m1 -eq $m2 -and $m1 -match '^[0-9a-f]{32}$')
Poner 'ui\vistas\redes.js' 'otra'; Ver 'marca cambia con un archivo nuevo' ((Marcas-UI) -ne $m1)

''
"Eventos: $($Eventos -join ' | ')"
"FALLAS: $script:fallas"
