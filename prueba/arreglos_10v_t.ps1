param([string]$Codigo)
# Pruebas de los arreglos 10v, con las funciones reales del motor (cargadas por AST) y lo de afuera simulado.
# Se corre en Windows PowerShell 5.1: powershell.exe -File prueba\arreglos_10v_t.ps1 -Codigo .
$ErrorActionPreference = 'Stop'
$asts = @{}
foreach ($rel in @('scripts\servidor.ps1', 'scripts\modulos\prioridad.ps1', 'scripts\modulos\seguridad.ps1')) {
    $e = $null; $asts[$rel] = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $Codigo $rel), [ref]$null, [ref]$e)
    if ($e.Count) { "FALLA $rel no compila: $($e[0].Message) línea $($e[0].Extent.StartLineNumber)"; exit 1 }
}
$ast = $asts['scripts\servidor.ps1']; $src = $ast.Extent.Text
foreach ($a in $asts.Values) { foreach ($f in $a.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
function Texto-Funcion($a, [string]$n) { @($a.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq $n }, $true))[0].Extent.Text }
$script:fallas = 0
function Ver([string]$n, [bool]$c, $d = '') { if ($c) { "OK    $n" } else { $script:fallas++; "FALLA $n | $d" } }
$script:ev = New-Object Collections.ArrayList
function Evento($t, $m) { [void]$script:ev.Add("$t | $m") }
function Fase($f, $m) { $S.fase = $f; $S.mensaje = $m; $S.cambio = Get-Date }
$tmp = Join-Path $env:TEMP ('tl10v-' + [guid]::NewGuid().ToString('N')); [void](New-Item -ItemType Directory $tmp)

"--- 8. Errores seguidos del celular: el PC pasa al Wi-Fi mientras tanto"
$script:detenido = 0; $script:alt = @{ tipo = 'Wi-Fi'; red = 'Casa' }
function Detener-LadoCelular { }; function Detener-PC { $script:detenido++; $Proc.modo = $null }; function Red-Alterna { $script:alt }
$S = @{ erroresSeguidos = 0 }; $Proc = @{ modo = 'celular' }; $E = @{ tunMsg = 'tun'; bloqueoTun = [datetime]::MinValue; monitorEspera = (Get-Date).AddHours(1) }
Error-Fase 'El celular no abrió el canal a tiempo.'
Ver 'el primer error no suelta el túnel (se reintenta a los 6 s, como antes)' ($script:detenido -eq 0 -and $Proc.modo -eq 'celular' -and $S.fase -eq 'error') "$($script:detenido) $($S.fase)"
Error-Fase 'El celular no abrió el canal a tiempo.'
Ver 'al segundo seguido el PC deja el túnel y el monitoreo arranca ya' ($script:detenido -eq 1 -and $null -eq $Proc.modo -and $E.monitorEspera -eq [datetime]::MinValue) "$($script:detenido)"
Ver 'se avisa por qué red sale' (@($script:ev | Where-Object { $_ -like '*sigue fallando*Wi-Fi Casa*' }).Count -eq 1) ($script:ev -join ' ; ')
$S = @{ erroresSeguidos = 5 }; $Proc = @{ modo = 'celular' }; $script:alt = $null; $script:detenido = 0
Error-Fase 'x'
Ver 'sin otra red con internet el tráfico sigue retenido' ($script:detenido -eq 0 -and $Proc.modo -eq 'celular') ''
Ver 'Conectado vuelve a cero la cuenta' ((Texto-Funcion $ast 'Conectado') -match '\$S\.erroresSeguidos = 0') ''

"--- 9 y 10. Esperando al celular: el monitoreo se vigila y los ajustes nuevos no se pierden"
function Bloquear-AnclajeWindows { }; function Reactivar-Pendientes { }; function Guardar-Ajustes { }
$script:monitor = 0; function Monitor { $script:monitor++ }
$S = @{ quiere = $true; fase = 'esperando' }; $Proc = @{ modo = 'monitor' }; $E = @{ adbReiniciando = $true }; $Prio = @{}; $Ajustes = @{ monitoreo = $true }
Paso
Ver 'con el PC en Wi-Fi, esperando al celular se llama a Monitor' ($script:monitor -eq 1) $script:monitor
$Proc.modo = 'celular'; Paso
Ver 'con el túnel del celular reteniendo no se llama' ($script:monitor -eq 1) $script:monitor
$Proc.modo = $null; $S.cambio = Get-Date; Paso
Ver 'sin túnel, el celular tiene 10 s para aparecer antes de abrir el monitoreo (10w)' ($script:monitor -eq 1) $script:monitor
$S.cambio = (Get-Date).AddSeconds(-11); Paso
Ver 'si no aparece, a los 10 s se abre el monitoreo (10w)' ($script:monitor -eq 2) $script:monitor
$S = @{ quiere = $true; fase = 'reconectando'; cambio = Get-Date }; $Proc = @{ modo = 'celular' }; $E = @{ adbReiniciando = $true; redAppsPend = $false }
Reaplicar
Ver 'un ajuste cambiado mientras reconecta queda pendiente' ($E.redAppsPend -eq $true) ''
$script:iniciado = 0; function Iniciar-PC($m) { $script:iniciado++; $Proc.modo = $m; $Proc.pc = [pscustomobject]@{ HasExited = $false } }
function Clash { throw 'aún no' }
$S.fase = 'conectado'; Paso
Ver 'al conectar se rehace el túnel con los ajustes nuevos' ($script:iniciado -eq 1 -and $E.redAppsPend -eq $false -and $S.fase -eq 'iniciando') "$($script:iniciado) $($S.fase)"

"--- 11. Copia del motor al celular trabada"
$S = @{ quiere = $true; fase = 'copiando'; cambio = (Get-Date).AddSeconds(-30) }; $Proc = @{ push = [pscustomobject]@{ HasExited = $false } }; $E = @{}
$m = ''; try { Paso } catch { $m = $_.Exception.Message }
Ver 'a los 30 s sigue esperando' (-not $m) $m
$S.cambio = (Get-Date).AddSeconds(-125); $m = ''; try { Paso } catch { $m = $_.Exception.Message }
Ver 'a los 2 min es un error (que reintenta)' ($m -like '*no terminó en 2 minutos*') $m

"--- 12. Sin túnel también se guarda el día"
function Nic($nom, $tx, $rx) {
    $o = [pscustomobject]@{ Id = "{$nom}"; Name = $nom; NetworkInterfaceType = 'Wireless80211'; OperationalStatus = 'Up'; tx = $tx; rx = $rx }
    $o | Add-Member ScriptMethod GetIPProperties { [pscustomobject]@{ GatewayAddresses = @([pscustomobject]@{ Address = [Net.IPAddress]::Parse('192.168.1.1') }) } }
    $o | Add-Member ScriptMethod GetIPStatistics { [pscustomobject]@{ BytesSent = $this.tx; BytesReceived = $this.rx } }
    $o }
$script:nics = @((Nic 'Wi-Fi' 1e9 5e9)); function Interfaces-Red { $script:nics }
$E = @{ medicion = 'tunel'; serie = (New-Object Collections.ArrayList); serieApps = (New-Object Collections.ArrayList) }
$T = @{ sesU = 0.0; sesD = 0.0; guardar = (Get-Date).AddSeconds(-1) }; $Ajustes = @{ monitoreo = $true }
$Datos = @{ dia = @{ apps = @{} }; sesion = @{} }
function Asegurar-Dia { }; function Sumar($t, $k, $u, $d) { if (-not $t[$k]) { $t[$k] = @{ u = 0.0; d = 0.0 } }; $t[$k].u += $u; $t[$k].d += $d }
$script:guardados = 0; function Guardar-Dia { $script:guardados++ }
Medir-SinTunel; $script:nics[0].rx += 1e6; $T.contT = (Get-Date).AddSeconds(-1); Medir-SinTunel
$n1 = $script:guardados
Ver 'guarda cuando toca' ($n1 -ge 1 -and $T.guardar -gt (Get-Date).AddSeconds(80)) "$n1 $($T.guardar)"
$script:nics[0].rx += 1e6; $T.contT = (Get-Date).AddSeconds(-1); Medir-SinTunel
Ver 'y no en cada vuelta (cada 90 s)' ($script:guardados -eq $n1) $script:guardados

"--- 13. Jitter por destino y comparación con los mismos destinos"
function Muestras-Lista([object[]]$pares) { $l = New-Object Collections.ArrayList; $t0 = [DateTime]::Now.AddSeconds(-40); $i = 0; foreach ($p in $pares) { [void]$l.Add(@{ t = $t0.AddSeconds($i++); d = $p[0]; v = [double]$p[1] }) }; return , $l }
$wifi = @(for ($i = 0; $i -lt 20; $i++) { , @('1.1.1.1', 10); , @('9.9.9.9', 80) })
$cel = @(for ($i = 0; $i -lt 20; $i++) { , @('1.1.1.1', 20); , @('9.9.9.9', -1) })
$Red2 = @{ muestras = @{ wifi = (Muestras-Lista $wifi); celular = (Muestras-Lista $cel) } }
$mw = Metricas-Enlace 'wifi'
Ver 'dos destinos estables no dan jitter (antes daba 70 ms)' ($mw.jitter -eq 0) $mw.jitter
$mw2 = Metricas-Enlace 'wifi' @('1.1.1.1'); $mc2 = Metricas-Enlace 'celular' @('1.1.1.1')
Ver 'solo con los destinos comunes, el Wi-Fi mide lo mismo que el celular' ($mw2.p95 -eq 10 -and $mc2.p95 -eq 20) "$($mw2.p95) $($mc2.p95)"
Ver 'sin ese filtro el Wi-Fi parecía peor (p95 80 ms)' ($mw.p95 -eq 80) $mw.p95
$mv = Metricas-Enlace 'wifi' @('5.5.5.5')
Ver 'si el filtro deja menos de 3 muestras se mide con todas (no se queda sin medir)' ($mv -and $mv.n -eq 40) "$($mv.n)"
$v = @(for ($i = 0; $i -lt 20; $i++) { , @('1.1.1.1', $(if ($i % 2) { 10 } else { 30 })) })
$Red2 = @{ muestras = @{ wifi = (Muestras-Lista $v) } }
Ver 'el jitter real de un destino se sigue viendo' ((Metricas-Enlace 'wifi').jitter -eq 20) (Metricas-Enlace 'wifi').jitter
Ver 'Revisar-Redes compara con los destinos comunes' ((Texto-Funcion $asts['scripts\modulos\prioridad.ps1'] 'Revisar-Redes') -match "Metricas-Enlace 'celular' \`$comunes") ''

"--- 14. Un juego conocido gana sobre el programa que está al frente"
function Proceso-AlFrente { 'editor.exe' }; function Destino-Valido($ip) { $true }; function Protegido($n) { $false }; function Programas-Torrent { @() }
$NoJuegos = @(); $NombresTorrent = '(?!)'; $ProcesosJuego = @{ 'juego.exe' = 'Mi Juego' }; $Ajustes = @{ juegos = @(); noJuegos = @() }; $Prio = @{}
$E = @{ snap = @(@{ app = 'editor.exe'; red = 'udp'; puerto = '5000'; ip = '20.0.0.1'; ruta = 'wifi' }, @{ app = 'juego.exe'; red = 'udp'; puerto = '7000'; ip = '20.0.0.2'; ruta = 'celular' }) }
$j = Detectar-Juego
Ver 'con los dos, gana el juego conocido' ($j.app -eq 'juego.exe' -and $j.nombre -eq 'Mi Juego' -and $j.ip -eq '20.0.0.2') $j.app
Ver 'igual anota que el del frente estuvo al frente' ($null -ne $Prio.frenteT) ''
$E.snap = @($E.snap[0]); $j = Detectar-Juego
Ver 'sin juego conocido, el del frente con UDP cuenta (como antes)' ($j.app -eq 'editor.exe') $j.app
$E.snap = @(@{ app = 'otro.exe'; red = 'udp'; puerto = '5000'; ip = '20.0.0.3'; ruta = 'wifi' }); $j = Detectar-Juego
Ver 'ninguno: nada' ($null -eq $j) ''

"--- 15. Listas de seguridad: una página de error o una respuesta enorme no pisan la copia buena"
$srv = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $srv.Start(); $puerto = $srv.LocalEndpoint.Port
$ps = [powershell]::Create()
[void]$ps.AddScript({ param($srv)
    while ($true) {
        try { $c = $srv.AcceptTcpClient() } catch { break }
        try {
            $s = $c.GetStream(); $r = New-Object IO.StreamReader($s); $ruta = (($r.ReadLine()) -split ' ')[1].TrimStart('/'); while ($r.ReadLine()) { }
            $w = { param($t) $b = [Text.Encoding]::UTF8.GetBytes($t); $s.Write($b, 0, $b.Length) }
            $ok = "HTTP/1.1 200 OK`r`nContent-Type: text/plain`r`nConnection: close`r`n`r`n"
            switch ($ruta) {
                'feodo.txt' { & $w "$ok# lista`n1.2.3.4`n5.6.7.8`n" }
                'urlhaus-filter.txt' { & $w "$ok<html><body><h1>429 Too Many Requests</h1></body></html>" }
                'cert-pl.txt' { & $w "HTTP/1.1 200 OK`r`nContent-Length: 70000000`r`nConnection: close`r`n`r`n" }
                'phishing-filter.txt' { & $w $ok; $blk = [Text.Encoding]::ASCII.GetBytes(('a' * 1048575) + "`n"); for ($i = 0; $i -lt 70; $i++) { $s.Write($blk, 0, $blk.Length) } }
                'ipsum-3.txt' { & $w "${ok}9.9.9.9`t5`n" }
                'spamhaus-drop.txt' { & $w "$ok{`"cidr`":`"10.0.0.0/8`",`"sblid`":`"SBL1`"}`n" }
            }
        } catch { } finally { $c.Close() }
    }
}).AddArgument($srv)
$h = $ps.BeginInvoke()
$dirL = Join-Path $tmp 'listas'; [void](New-Item -ItemType Directory $dirL)
$vieja = Join-Path $dirL 'urlhaus-filter.txt'; [IO.File]::WriteAllText($vieja, "0.0.0.0 mal.example.com`n"); (Get-Item $vieja).LastWriteTime = (Get-Date).AddDays(-2)
$txtRev = (Texto-Funcion $asts['scripts\modulos\seguridad.ps1'] 'Revisor-Seguridad') -replace "archivo = '([^']+)'; url = '[^']+'", "archivo = '`$1'; url = 'http://127.0.0.1:$puerto/`$1'"
. ([scriptblock]::Create($txtRev))
$Rev = @{}; $salida = Join-Path $tmp 'revision.json'
try { Revisor-Seguridad -Rev $Rev -Hilos @{ parar = $false } -programas @() -hosts @('www.mal.example.com') -ips @('1.2.3.4', '10.1.2.3') -conv @() -dirListas $dirL -salida $salida -periodo 'prueba' }
finally { $srv.Stop(); [void]$ps.EndInvoke($h); $ps.Dispose() }
$li = @{}; foreach ($x in $Rev.resultado.listas) { $li[$x.nombre.Substring(0, 6)] = $x }
Ver 'una lista buena se baja y se usa' ($Rev.malIp.ContainsKey('5.6.7.8') -and $li['Feodo '].entradas -eq 2 -and -not $li['Feodo '].error) "$($li['Feodo '].entradas) $($li['Feodo '].error)"
Ver 'una página de error no reemplaza la copia anterior' ((Get-Content $vieja -Raw) -like '*mal.example.com*' -and $li['URLhau'].entradas -eq 1 -and $li['URLhau'].error -like '*no trae entradas*') "$($li['URLhau'].entradas) $($li['URLhau'].error)"
Ver 'y la copia anterior sigue encontrando el destino' (@($Rev.resultado.destinos | Where-Object { $_.destino -eq 'www.mal.example.com' }).Count -eq 1) ''
Ver 'más de 64 MB anunciados: no se baja' ($li['CERT P'].error -like '*64 MB*' -and -not (Test-Path (Join-Path $dirL 'cert-pl.txt'))) $li['CERT P'].error
Ver 'más de 64 MB sin anunciar: se corta al pasar el tope' ($li['phishi'].error -like '*64 MB*' -and -not (Test-Path (Join-Path $dirL 'phishing-filter.txt'))) $li['phishi'].error
Ver 'no quedan .tmp' (-not @(Get-ChildItem $dirL -Filter '*.tmp').Count) ''
Ver 'redes de Spamhaus y lista IPsum siguen leyéndose' ($li['Spamha'].entradas -eq 1 -and $li['IPsum '].entradas -eq 1 -and @($Rev.resultado.destinos | Where-Object { $_.destino -eq '10.1.2.3' }).Count -eq 1) ((@($Rev.resultado.listas) | ForEach-Object { "$($_.nombre.Substring(0,6))=$($_.entradas)/$($_.error)" }) -join ' ; ')

"--- 16 y 20. Servidores: el tope del historial no cambia el servidor real, y «(otras)» no infla a uno"
$txtMedir = Texto-Funcion $ast 'Medir'
Ver 'el tope del historial no pisa $destino' ($txtMedir -notmatch "\`$destino = '\(otros destinos\)'" -and $txtMedir -match '\$ak = "\$nombre\|\$hk"') ''
function Texto-T($x) { $x }
function Periodo($r) { @{
    conv = @{ 'wifi|1.2.3.4|443' = @{ ip = '1.2.3.4'; h = 'real.com'; n = 2; pt = '443'; p = 'tcp'; apps = @('a.exe') }
        '(otras)' = @{ ip = '(otras)'; h = 'real.com'; n = 500; pt = '80'; p = 'udp'; apps = @('a.exe') } }
    hosts = @{ 'real.com' = @{ ips = @('1.2.3.4'); apps = @('a.exe'); u = 1.0; d = 2.0; t = 'x' } }; ah = @{} } }
$lh = Lista-Hosts 'hoy'
$rc = @($lh.lista | Where-Object { $_.host -eq 'real.com' })[0]
Ver 'un día viejo con «(otras)» apuntando a un servidor no le suma 500 conexiones' ($rc.n -eq 2 -and @($rc.puertos) -join ',' -eq '443') "$($rc.n) $(@($rc.puertos) -join ',')"
Ver 'la fila «(otras)» nueva no lleva servidor' ($txtMedir -match "\`$cv\.h = \`$\(if \(\`$ck -eq '\(otras\)'\) \{ '' \}") ''

"--- 18. El motor anterior se reconoce con el lanzador nuevo"
Ver 'Detener-PC' ((Texto-Funcion $ast 'Detener-PC') -like '*\datos-programa\lanzador.ps1*') ''
Ver 'reparar-tetherlibre.ps1' ((Get-Content (Join-Path $Codigo 'reparar\reparar-tetherlibre.ps1') -Raw) -like '*datos-programa\lanzador.ps1*') ''

"--- 19. Uso de datos de Windows: sin respuesta queda como error, no como «listo» con 0"
$i = $src.IndexOf('$LectorUsoWindows = {'); $lector = $src.Substring($i, $src.IndexOf("`n}", $i) - $i)
Ver 'un perfil que no responde marca error' ($lector -match "Wait\(30000\)\) \{ \`$e = '[^']+'; break \}") ''
Ver 'el error que se guarda es el de adentro' ($lector -match 'while \(\$x\.InnerException\)') ''
Ver 'error se guarda como «error» (se vuelve a pedir)' ($lector -match "estado = \`$\(if \(\`$e\) \{ 'error' \}") ''

Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
"FALLAS: $script:fallas"
