# Prueba del módulo analisis (10h): se carga por el manifiesto como en el arranque, sin chocar con el núcleo; GET /api/analisis
# entrega lo mismo que las funciones de cada vista (protocolos, conversaciones, extremos, gráfica en vivo y por periodo);
# su parte del diagnóstico trae analisisPorProtocolo; el núcleo ya no tiene nada del análisis.
$env:SystemRoot = "/tmp/sinwin"; $env:ProgramData = "/home/claude/prueba/pdan"
$R = '/tmp/raizAn'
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
function Evento($t, $m) { }
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo, (Join-Path $R 'scripts/modulos') | Out-Null

# 1) Reglas del módulo y núcleo sin el análisis
$archivo = '/home/claude/kit/TetherLibre/scripts/modulos/analisis.ps1'
$modAst = [Management.Automation.Language.Parser]::ParseInput([IO.File]::ReadAllText($archivo).TrimStart([char]0xFEFF), [ref]$null, [ref]$null)
$delMod = @($modAst.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
$llamadas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Select-Object -Unique)
Ver 'el núcleo no llama funciones del módulo' (@($delMod | Where-Object { $llamadas -contains $_ }).Count -eq 0) ''
$definidas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
Ver 'el módulo no repite funciones del núcleo' (@($delMod | Where-Object { $definidas -contains $_ }).Count -eq 0) ''
Ver 'el módulo trae sus seis funciones' ((@($delMod | Sort-Object) -join ',') -eq 'Grafica-Apps,Grafica-Periodo,Lista-Conversaciones,Lista-Extremos,Lista-Protocolos,Protocolos-Por-App') ($delMod -join ',')
$sueltas = @($modAst.EndBlock.Statements | Where-Object { $_ -isnot [Management.Automation.Language.FunctionDefinitionAst] })
Ver 'el módulo solo tiene funciones y Registrar-Modulo' ($sueltas.Count -eq 1 -and $sueltas[0].Extent.Text -like 'Registrar-Modulo*') ''
Ver 'ya no quedan la ruta ni porProtocolo en el núcleo' (-not ($src -cmatch '''GET /api/analisis''|porProtocolo')) ''

# 2) Carga real por el manifiesto
[IO.File]::WriteAllBytes((Join-Path $R 'scripts/modulos/analisis.ps1'), [IO.File]::ReadAllBytes($archivo))
[IO.File]::WriteAllText((Join-Path $R $ArchManifiesto), (ConvertTo-Json @{ archivos = @{ 'scripts\modulos\analisis.ps1' = (Huella-Archivo (Join-Path $R 'scripts/modulos/analisis.ps1')) } }))
try { foreach ($x in @(Modulos-Manifiesto)) { $ModuloCargando = $x.nombre; . ([scriptblock]::Create((Leer-Modulo $x))) } } catch { "error al cargar: $($_.Exception.Message)" }
$ModuloCargando = ''; $mod = $Modulos['analisis']
Ver 'se carga por el manifiesto con su ruta y su diagnóstico' ($mod -and -not $mod.error -and (@($mod.rutas.Keys) -join ',') -eq 'GET /api/analisis' -and $mod.diagnostico -and -not $mod.tareas) ''

# 3) Un día con datos: dos conversaciones, protocolos, horas y la serie en vivo
$hoy = (Get-Date).ToString('yyyy-MM-dd')
$hs = @{}; foreach ($a in @('chrome.exe', 'qbittorrent.exe')) { $v = [Array]::CreateInstance([double], 48); for ($i = 0; $i -lt 48; $i++) { $v[$i] = [double]($i + 1) * $(if ($a -eq 'chrome.exe') { 10 } else { 3 }) }; $hs[$a] = $v }
$Datos.dia = @{ fecha = $hoy; apps = @{ 'chrome.exe' = @{ u = 300.0; d = 9000.0; r = 'C:\c.exe' }; 'qbittorrent.exe' = @{ u = 5000.0; d = 7000.0; r = 'C:\q.exe' } }; hosts = @{}; ah = @{}; appsCel = @{}
    protos = @{ tls = @{ u = 300.0; d = 9000.0; n = 4 }; bittorrent = @{ u = 5000.0; d = 7000.0; n = 9 } }; horas = $hs; horasCel = ([Array]::CreateInstance([double], 48)); cel = @{ u = 0.0; d = 0.0 }
    conv = @{ 'tcp|142.250.1.4|443|1' = @{ p = 'tls'; ip = '142.250.1.4'; pt = '443'; h = 'www.google.com'; apps = @('chrome.exe'); n = 4; u = 300.0; d = 9000.0; t1 = (Get-Date).AddMinutes(-5); t2 = (Get-Date) }
        'udp|5.6.7.8|51413|2' = @{ p = 'bittorrent'; ip = '5.6.7.8'; pt = '51413'; h = ''; apps = @('qbittorrent.exe'); n = 9; u = 5000.0; d = 7000.0; t1 = (Get-Date).AddMinutes(-3); t2 = (Get-Date) } } }
[void]$E.serieApps.Add(@{ t = '12:00:00'; dt = 1.0; a = @{ 'chrome.exe' = @(100.0, 10.0) } }); [void]$E.serieApps.Add(@{ t = '12:00:01'; dt = 1.0; a = @{ 'chrome.exe' = @(200.0, 20.0); 'qbittorrent.exe' = @(50.0, 5.0) } })

# 4) La ruta entrega lo mismo que cada función
$script:resp = $null
function Json($ctx, $o, $codigo = 200) { $script:resp = @{ o = $o; c = $codigo } }
function Pedir([hashtable]$q) { $script:resp = $null; & $mod.rutas['GET /api/analisis'] 'CTX' $q $null; return (ConvertTo-Json -Depth 8 -Compress $resp.o) }
function Igual($a, $b) { $a -eq (ConvertTo-Json -Depth 8 -Compress $b) }
$j = Pedir @{ vista = 'protocolos'; rango = 'hoy' }
Ver 'protocolos = Lista-Protocolos' ((Igual $j (Con-Carga (Lista-Protocolos 'hoy'))) -and $j -like '*"proto":"bittorrent"*' -and $resp.c -eq 200) $j
$j = Pedir @{ vista = 'conversaciones'; rango = 'hoy' }
Ver 'conversaciones = Lista-Conversaciones' ((Igual $j (Con-Carga (Lista-Conversaciones 'hoy'))) -and $j -like '*"host":"www.google.com"*') $j
$j = Pedir @{ vista = 'extremos'; rango = 'hoy' }
Ver 'extremos = Lista-Extremos' ((Igual $j (Con-Carga (Lista-Extremos 'hoy'))) -and $j -like '*"ip":"5.6.7.8"*' -and $j -notlike '*"desde"*') $j
$j = Pedir @{ vista = 'grafica'; rango = 'vivo' }
Ver 'gráfica en vivo = Grafica-Apps' ((Igual $j (Grafica-Apps)) -and $j -like '*"sd":`[100.0,200.0`]*') $j
$j = Pedir @{ vista = 'grafica'; rango = 'hoy' }
Ver 'gráfica de hoy = Grafica-Periodo por hora' ((Igual $j (Grafica-Periodo 'hoy')) -and $j -like '*"modo":"hora"*') $j
$j = Pedir @{ vista = 'otra'; rango = 'hoy' }
Ver 'vista desconocida: protocolos' (Igual $j (Con-Carga (Lista-Protocolos 'hoy'))) ''
$j = Pedir @{ vista = 'grafica' }
Ver 'gráfica sin rango = en vivo' (Igual $j (Grafica-Apps)) $j
$j = Pedir @{ vista = 'grafica'; rango = '../x' }
Ver 'gráfica con rango inválido = la de hoy' ((Igual $j (Grafica-Periodo 'hoy')) -and $j -like "*`"fecha`":`"$hoy`"*") $j
$j = Pedir @{ vista = 'conversaciones'; rango = 'sesion' }
Ver 'la sesión no es un periodo del análisis: hoy' ((Igual $j (Con-Carga (Lista-Conversaciones 'hoy'))) -and $j -like '*"host":"www.google.com"*') $j
$E.cargando = 7; $j = Pedir @{ vista = 'conversaciones'; rango = 'hoy' }
Ver 'la ruta pone en cero la carga antes de armar' ($resp.o.cargando -eq 0) $j

# 5) Diagnóstico
$d = Partes-Modulos 'diagnostico'
Ver 'diagnóstico: analisisPorProtocolo por aplicación' ((ConvertTo-Json -Compress $d.analisisPorProtocolo) -eq (ConvertTo-Json -Compress (Protocolos-Por-App)) -and @($d.analisisPorProtocolo['bittorrent'])[0] -like 'qbittorrent.exe 0 MB · 1 conv') (ConvertTo-Json -Compress $d)
"FALLAS: $script:fallas"
