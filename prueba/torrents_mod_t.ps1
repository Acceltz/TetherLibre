# Prueba del módulo torrents (10i): se carga por el manifiesto sin chocar con el núcleo; su tarea (por Correr-Tareas) pone y
# quita las reglas del cortafuegos (simulado) según $Ajustes.torrent, cada 2 minutos o al instante cuando cambian los ajustes;
# /api/estado trae «torrent» solo con el módulo; los ajustes y Programas-Torrent siguen en el núcleo.
$env:SystemRoot = "/tmp/sinwin"; $env:ProgramData = "/home/claude/prueba/pdto"
$R = '/tmp/raizTo'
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
$FW = @{}; $script:consultas = 0
function Get-NetFirewallRule { param($Group, $ErrorAction) $script:consultas++; $l = @($FW.Values | Where-Object { $_.Group -eq $Group }); if (-not $l.Count) { throw 'No hay reglas' }; $l }
function New-NetFirewallRule { param($Name, $DisplayName, $Group, $Direction, $Program, $Action, $Profile, $RemoteAddress, $ErrorAction) $FW[$Name] = [pscustomobject]@{ Name = $Name; Group = $Group; Direction = $Direction; Remote = ($RemoteAddress -join ',') } }
function Remove-NetFirewallRule { param($Name, $ErrorAction) $FW.Remove($Name) }
# El cortafuegos va en un hilo (Diferir): aquí corre en el acto, con el cortafuegos simulado.
function Diferir($ctx, $guion, $argumentos, $fin, $dato, $pool) { $script:pools += , $pool; $sal = @{}; & $guion $sal @argumentos; if ($fin) { & $fin $ctx $sal $dato } }
$script:pools = @()
function Ruta-App($a, $r) { return "C:\Programas\$a" }
function Clash($m, $r) { }
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo, (Join-Path $R 'scripts/modulos') | Out-Null

# 1) Reglas del módulo y núcleo sin el cortafuegos de los torrents
$archivo = '/home/claude/kit/TetherLibre/scripts/modulos/torrents.ps1'
$modAst = [Management.Automation.Language.Parser]::ParseInput([IO.File]::ReadAllText($archivo).TrimStart([char]0xFEFF), [ref]$null, [ref]$null)
$delMod = @($modAst.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
$llamadas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Select-Object -Unique)
Ver 'el núcleo no llama funciones del módulo' (@($delMod | Where-Object { $llamadas -contains $_ }).Count -eq 0) ''
$definidas = @($ast.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
Ver 'el módulo no repite funciones del núcleo' (@($delMod | Where-Object { $definidas -contains $_ }).Count -eq 0) ''
Ver 'el módulo trae Aplicar-Torrents y su hilo Hilo-Torrents' (($delMod -join ',') -eq 'Aplicar-Torrents,Hilo-Torrents') ($delMod -join ',')
Ver 'el cortafuegos de los torrents va en el hilo del cortafuegos ($HiloFw)' ([IO.File]::ReadAllText($archivo) -cmatch 'Diferir \$null \$\{function:Hilo-Torrents\}[\s\S]*\} \$HiloFw\r?\n\}') ''
$sueltas = @($modAst.EndBlock.Statements | Where-Object { $_ -isnot [Management.Automation.Language.FunctionDefinitionAst] })
Ver 'el módulo solo tiene funciones y Registrar-Modulo' ($sueltas.Count -eq 1 -and $sueltas[0].Extent.Text -like 'Registrar-Modulo*') ''
Ver 'el núcleo ya no aplica reglas ni pone «torrent» en el estado' (-not ($src -cmatch 'Aplicar-Torrents|torrent = \$E\.torrent|GrupoTorrent;')) ''
Ver 'siguen en el núcleo Programas-Torrent, Torrent-Valido y el guardado del ajuste' ($definidas -contains 'Programas-Torrent' -and $definidas -contains 'Torrent-Valido' -and $src.Contains('$Ajustes.torrent = Torrent-Valido (A-Tabla $cuerpo.torrent); Guardar-Ajustes')) ''

# 2) Carga real por el manifiesto
[IO.File]::WriteAllBytes((Join-Path $R 'scripts/modulos/torrents.ps1'), [IO.File]::ReadAllBytes($archivo))
[IO.File]::WriteAllText((Join-Path $R $ArchManifiesto), (ConvertTo-Json @{ archivos = @{ 'scripts\modulos\torrents.ps1' = (Huella-Archivo (Join-Path $R 'scripts/modulos/torrents.ps1')) } }))
try { foreach ($x in @(Modulos-Manifiesto)) { $ModuloCargando = $x.nombre; . ([scriptblock]::Create((Leer-Modulo $x))) } } catch { "error al cargar: $($_.Exception.Message)" }
$ModuloCargando = ''; $mod = $Modulos['torrents']
Ver 'se carga por el manifiesto con una tarea, estado y ajustes (sin rutas)' ($mod -and -not $mod.error -and @($mod.tareas).Count -eq 1 -and $mod.estado -and $mod.ajustes -and -not $mod.rutas -and -not $mod.diagnostico) ''

# 3) Un día con un programa de torrent que ya gastó 1,2 GB
$Ajustes = Cargar-Ajustes
Asegurar-Dia
[void](Sumar $Datos.dia.apps 'qbittorrent.exe' 300MB 900MB); [void](Sumar $Datos.dia.apps 'chrome.exe' 1MB 1MB)
$e0 = Partes-Modulos 'estado'
Ver 'antes de la primera vuelta el estado trae «torrent» vacío' ($e0.Contains('torrent') -and $null -eq $e0.torrent) (ConvertTo-Json -Compress $e0)

# 4) La tarea por Correr-Tareas, con su nombre en «lentos»
$Ajustes.torrent = Torrent-Valido @{ lan = $true; entrantes = $true; limite = 0 }
Correr-Tareas
$n = @($FW.Keys | Sort-Object) -join ','
Ver 'la tarea pone las reglas de red local y entrantes' ($FW.Count -eq 3 -and $n -match 'TetherLibreT-lan-sal-' -and $n -match 'TetherLibreT-lan-ent-' -and $n -match 'TetherLibreT-ent-' -and $E.torrent.reglas -eq 3) $n
Ver 'la tarea se anota como Aplicar-Torrents' ($script:cron -contains 'Aplicar-Torrents') ($script:cron -join ',')
$c1 = $script:consultas; $Ajustes.torrent = Torrent-Valido @{ lan = $false; entrantes = $false; limite = 0 }
foreach ($m in @($Modulos.Values)) { foreach ($t in @($m.tareas)) { $t.prox = [DateTime]::MinValue } }
Correr-Tareas
Ver 'dentro de los 2 minutos la tarea no vuelve a consultar el cortafuegos' ($script:consultas -eq $c1 -and $FW.Count -eq 3) "consultas $c1 → $script:consultas"

# 5) Ajustes: al cambiar «torrent» se aplica al instante; otra clave no toca el cortafuegos
$r = & $mod.ajustes @{ torrent = @{ lan = $false; entrantes = $false; limite = 0 } }
Ver 'con «torrent» en el cuerpo quita las reglas al instante y no devuelve error' ($FW.Count -eq 0 -and $null -eq $r -and $E.torrent.reglas -eq 0) "reglas $($FW.Count) r=$r"
$Ajustes.torrent = Torrent-Valido @{ lan = $true; entrantes = $false; limite = 0 }
$c2 = $script:consultas; $r = & $mod.ajustes @{ dns = 'cloudflare' }
Ver 'sin «torrent» en el cuerpo no toca el cortafuegos' ($script:consultas -eq $c2 -and $FW.Count -eq 0 -and $null -eq $r) "consultas $c2 → $script:consultas, reglas $($FW.Count)"
$Ajustes.torrent = Torrent-Valido @{ lan = $false; entrantes = $true; limite = 500 }
$r = & $mod.ajustes @{ torrent = @{ limite = 500 } }
$e1 = Partes-Modulos 'estado'
Ver 'límite pasado: sin red hasta mañana, con aviso, y así en el estado' ($FW.Count -eq 2 -and @($FW.Keys -match 'tope').Count -eq 2 -and $e1.torrent.tope -and $e1.torrent.mb -eq 1200 -and @($E.alertas | Where-Object { $_.msg -match '500 MB' }).Count -eq 1 -and @($e1.torrent.programas) -contains 'qbittorrent.exe') (ConvertTo-Json -Compress $e1)

# 5b) La ruta real POST /api/ajustes: el núcleo valida y guarda, y el módulo aplica en la misma consulta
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
$E.torrentT = (Get-Date).AddMinutes(2)
$aj = @{ Authorization = "Bearer $Token"; 'Content-Type' = 'application/json' }
$resp = Pedir (Ctx POST '/api/ajustes' $aj '{"torrent":{"lan":true,"entrantes":true,"limite":0}}')
$n = @($FW.Keys | Sort-Object) -join ','
Ver 'POST /api/ajustes guarda y aplica en la misma consulta' ($resp.cod -eq 200 -and $Ajustes.torrent.lan -and (Cargar-Ajustes).torrent.entrantes -and $FW.Count -eq 3 -and $n -notmatch 'tope') "$($resp.cod) $($resp.txt) | $n"
$resp = Pedir (Ctx POST '/api/ajustes' $aj '{"torrent":{"lan":false,"entrantes":false,"limite":0},"dns":"malo"}')
Ver 'POST con otro valor inválido: 400' ($resp.cod -eq 400) "$($resp.cod) $($resp.txt)"

# 6) Sin el módulo: el estado no trae «torrent» y nadie toca el cortafuegos
$Modulos.Remove('torrents'); $c3 = $script:consultas; $E.torrentT = [datetime]::MinValue
Correr-Tareas
$e2 = Partes-Modulos 'estado'
Ver 'sin el módulo el estado no trae «torrent»' (-not $e2.Contains('torrent')) (ConvertTo-Json -Compress $e2)
Ver 'sin el módulo no se consulta el cortafuegos' ($script:consultas -eq $c3) ''
$Ajustes.torrent = Torrent-Valido @{ limite = 500 }; Guardar-Ajustes
Ver 'sin el módulo el ajuste guardado del usuario se conserva' ((Cargar-Ajustes).torrent.limite -eq 500) ''
"FALLAS: $script:fallas"
