# Motor 10m: la tabla de dueños de puertos y el inicio con Windows se leen en hilos (el bucle no espera), y los hallazgos
# de seguridad se pueden marcar como seguros (revisión, aviso en el momento y seguros.json).
$env:ProgramData = "/home/claude/prueba/p10m"
$env:SystemRoot = "/home/claude/prueba/sr10m"
Remove-Item -Recurse -Force /home/claude/prueba/p10m, /home/claude/prueba/r10m -ErrorAction SilentlyContinue
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/r10m'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo, $DirLog, $DirDiag, (Join-Path $Raiz 'ui') | Out-Null
$Fijos = [runspacefactory]::CreateRunspacePool(1, 16); $Fijos.Open()
$Ajustes = Ajustes-Fabrica
$script:fallas = 0
function Ver([string]$n, $ok, $det = '') { if ($ok) { "OK    $n" } else { $script:fallas++; "FALLA $n | $det" } }
function Esperar([scriptblock]$listo) { $t = [Diagnostics.Stopwatch]::StartNew(); while (-not (& $listo) -and $t.Elapsed.TotalSeconds -lt 15) { Start-Sleep -Milliseconds 100; Revisar-Diferidas } }
function Ms([scriptblock]$b) { $t = [Diagnostics.Stopwatch]::StartNew(); & $b | Out-Null; return $t.Elapsed.TotalMilliseconds }

# 1) Dueños de puertos: netstat lento (1,5 s) en un hilo, con Ejecutar y Citar de verdad y un NETSTAT.EXE falso
$ns = Join-Path $env:SystemRoot 'System32/NETSTAT.EXE'; New-Item -ItemType Directory -Force (Split-Path $ns) | Out-Null
[IO.File]::WriteAllText($ns, "#!/bin/sh`nsleep 1.5`nprintf '  TCP    172.19.0.1:50001       142.250.1.4:443        ESTABLECIDO     %s\r\n  UDP    0.0.0.0:6881           *:*                                    %s\r\n' `$PPID `$PPID`n"); chmod +x $ns
$ms = Ms { $script:r1 = Dueno-Puerto 'tcp' '50001' }
Ver 'la primera consulta no espera a netstat y responde sin dueño' ($ms -lt 500 -and $null -eq $script:r1 -and $Diferidas.Count -eq 1 -and $E.leyendoPuertos) "$([int]$ms) ms, diferidas $($Diferidas.Count)"
[void](Dueno-Puerto 'udp' '6881'); [void](Pid-Puerto 'tcp' '1')
Ver 'mientras lee no lanza otra lectura' ($Diferidas.Count -eq 1) "diferidas $($Diferidas.Count)"
Esperar { -not $E.leyendoPuertos }
$r2 = Dueno-Puerto 'tcp' '50001'
Ver 'al terminar el hilo la tabla queda puesta y responde el dueño' ($r2[0] -eq 'pwsh.exe' -and (Pid-Puerto 'udp' '6881') -eq $PID -and $E.tablaPuertosT -gt (Get-Date).AddSeconds(10) -and $Diferidas.Count -eq 0) "$($r2 -join ' | ') T=$($E.tablaPuertosT)"
$E.tablaPuertos = @{}; $E.tablaPuertosT = [datetime]::MinValue; $E.leyendoPuertos = $false
$err = $null; try { $r3 = Pid-Puerto 'tcp' '50001' } catch { $err = $_.Exception.Message }
Ver 'Pid-Puerto con la tabla sin leer no lanza error y pide leerla' (-not $err -and $null -eq $r3 -and $E.leyendoPuertos) "$err"
Esperar { -not $E.leyendoPuertos }
Ver 'y la siguiente vez ya sabe que el puerto es del motor' ((Pid-Puerto 'tcp' '50001') -eq $PID) ''
Remove-Item $ns
$E.tablaPuertosT = [datetime]::MinValue; [void](Dueno-Puerto 'tcp' '50001'); Esperar { -not $E.leyendoPuertos }
Ver 'si netstat falla se conserva la tabla anterior y se espera 15 s' ((Pid-Puerto 'tcp' '50001') -eq $PID -and $E.tablaPuertosT -gt (Get-Date).AddSeconds(10)) ''

# 1b) Medir: una conexión nueva del motor mientras se lee la tabla espera a la vuelta siguiente (no sale como powershell.exe)
$Ajustes.alertaNueva = $true; $E.appsListas = $true; Asegurar-Dia
[IO.File]::WriteAllText($ns, "#!/bin/sh`nsleep 0.5`nprintf '  TCP    172.19.0.1:50002       151.101.1.1:443        ESTABLECIDO     %s\r\n' `$PPID`n"); chmod +x $ns
$script:bajada = 0; $Protos = @{}; $E.tablaPuertosT = (Get-Date).AddSeconds(-20); $T.ultU = $null; $n0 = $E.alertas.Count
function Clash($m, $r) { $script:bajada += 2000000; '{"uploadTotal":1000,"downloadTotal":' + $script:bajada + ',"connections":[{"id":"c1","upload":1000,"download":' + $script:bajada + ',"start":"' + (Get-Date).ToUniversalTime().ToString('o') + '","chains":["wifi"],"metadata":{"network":"tcp","sourceIP":"172.19.0.1","sourcePort":"50002","destinationIP":"151.101.1.1","destinationPort":"443","host":"malware-filter.gitlab.io","processPath":"C:\\Windows\\System32\\WindowsPowerShell\\v1.0\\powershell.exe"}}]}' }
$Proc.pc = [pscustomobject]@{ HasExited = $false; Id = 1 }; Medir
Ver 'vuelta 1 con la tabla en lectura: no se cuenta como powershell.exe ni como breves' (-not $Datos.dia.apps.ContainsKey('powershell.exe') -and -not $Datos.dia.apps.ContainsKey('Conexiones breves') -and $E.leyendoPuertos) (@($Datos.dia.apps.Keys) -join ',')
Esperar { -not $E.leyendoPuertos }
Medir
$m = $Datos.dia.apps['TetherLibre (motor)']
Ver 'vuelta 2: todo (4 MB) es del motor, sin aviso de programa nuevo' ($m -and $m.d -eq 4000000 -and -not $Datos.dia.apps.ContainsKey('powershell.exe') -and $E.alertas.Count -eq $n0) "$(@($Datos.dia.apps.Keys | % { "$_=$($Datos.dia.apps[$_].d)" }) -join ',') avisos $($E.alertas.Count - $n0)"
function Diferir { throw 'pool cerrado' }
$E.tablaPuertosT = [datetime]::MinValue; try { [void](Dueno-Puerto 'tcp' '1') } catch { }
Ver 'si no se puede lanzar el hilo, la próxima vez lo vuelve a intentar' (-not $E.leyendoPuertos) ''
Remove-Item function:Diferir; foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Diferir' }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }

# 2) Inicio con Windows en un hilo (Get-ScheduledTask lento simulado: 1,5 s)
$NombreTarea = 'TetherLibre'; $ExeApp = Join-Path $Raiz 'TetherLibre.exe'
function Estado-Inicio { Start-Sleep -Milliseconds 1500; return [ordered]@{ activo = $true; modo = 'tarea'; ruta = $ExeApp; esta = $true; blindada = ($Seg.carpeta -eq 'blindada'); tarea = $NombreTarea } }
[IO.File]::WriteAllText((Join-Path $Raiz 'ui/index.html'), '<html></html>')
$Seg.carpeta = 'blindada'; $E.marcaUI = Marcas-UI; $E.marcaMotor = Marca-Motor; $E.revArchivos = [datetime]::MinValue; $E.inicioT = $null; $E.inicio = $null
$ms = Ms { Revisar-Archivos }
Ver 'Revisar-Archivos no espera a Get-ScheduledTask' ($ms -lt 500 -and $Diferidas.Count -eq 1 -and $null -eq $E.inicio) "$([int]$ms) ms"
Esperar { $null -ne $E.inicio }
Ver 'el hilo deja el inicio con Windows con los datos del motor' ($E.inicio.activo -and $E.inicio.tarea -eq 'TetherLibre' -and $E.inicio.ruta -eq $ExeApp -and $E.inicio.blindada) (ConvertTo-Json -Compress $E.inicio)
$E.revArchivos = [datetime]::MinValue; Revisar-Archivos
Ver 'dentro de 30 s no se vuelve a leer' ($Diferidas.Count -eq 0) "diferidas $($Diferidas.Count)"
$E.revArchivos = [datetime]::MinValue; $E.inicioT = (Get-Date).AddSeconds(-31); Revisar-Archivos
Start-Sleep -Milliseconds 100; $E.inicio = 'cambiado en Ajustes'; $E.inicioT = (Get-Date).AddSeconds(1)
Esperar { $Diferidas.Count -eq 0 }
Ver 'si mientras lee se cambió en Ajustes, gana lo de Ajustes' ($E.inicio -eq 'cambiado en Ajustes') "$($E.inicio)"

# 3) Hallazgos marcados como seguros
$ModuloCargando = 'seguridad'; . /home/claude/kit/TetherLibre/scripts/modulos/seguridad.ps1; $ModuloCargando = ''
$mod = $Modulos['seguridad']
function Json($ctx, $obj, [int]$codigo = 200) { $script:resp = @{ cod = $codigo; obj = $obj } }
function Evento($t, $m) { $script:eventos += "$t $m" }; $script:eventos = @()
$E.ipsBloq = @('5.5.5.5')
$Revision.resultado = [ordered]@{ t = '2026-01-01T12:00:00'; periodo = 'hoy'; listas = @(); resumen = 'ORIGINAL'
    destinos = @([ordered]@{ destino = '198.51.100.138'; lista = 'Spamhaus DROP'; nivel = 'riesgo' }, [ordered]@{ destino = '5.5.5.5'; lista = 'IPsum'; nivel = 'riesgo' })
    senales = @([ordered]@{ app = 'Raro.exe'; destino = 'pool.minexmr.com (1.2.3.4:4444)'; motivo = 'Conexión típica de minería de criptomonedas'; nivel = 'revisar' })
    programas = @([ordered]@{ app = 'Vuze.exe'; ruta = 'C:\Users\usuario\AppData\Local\Programs\Vuze\Vuze.exe'; firma = 'NotSigned'; editor = ''; mb = 100.0; nivel = 'revisar'; motivos = @('sin firma digital') },
                  [ordered]@{ app = 'steam.exe'; ruta = 'C:\Steam\steam.exe'; firma = 'Valid'; editor = 'Valve'; mb = 1.0; nivel = 'normal'; motivos = @() }) }
$r0 = Revision-Actual
Ver 'sin nada marcado como seguro sigue el texto de siempre' ($r0.resumen -eq '1 hallazgos de riesgo y 2 para revisar (1 ya bloqueados).') $r0.resumen
& $mod.rutas['POST /api/seguridad'] $null $null @{ seguro = 'destino|198.51.100.138'; si = $true }
$r1 = Revision-Actual
Ver 'POST con «seguro» marca el destino y responde ok' ($script:resp.cod -eq 200 -and $r1.destinos[0].nivel -eq 'seguro' -and $r1.destinos[1].nivel -eq 'bloqueado') (ConvertTo-Json -Compress $script:resp)
Ver 'el resumen cuenta lo bloqueado y lo seguro aparte' ($r1.resumen -eq '1 hallazgos ya bloqueados y 1 marcados como seguros. 2 puntos para revisar.') $r1.resumen
Ver 'queda guardado en seguros.json' ((A-Tabla (Leer-Json (Join-Path $DirDatos 'seguros.json'))).ContainsKey('destino|198.51.100.138')) ''
& $mod.rutas['POST /api/seguridad'] $null $null @{ seguro = 'PROGRAMA|C:\Users\usuario\AppData\Local\Programs\Vuze\VUZE.exe'; si = $true }
& $mod.rutas['POST /api/seguridad'] $null $null @{ seguro = 'senal|raro.exe|pool.minexmr.com (1.2.3.4:4444)'; si = $true }
$r2 = Revision-Actual
Ver 'programa y señal: la clave no distingue mayúsculas' ($r2.programas[0].nivel -eq 'seguro' -and $r2.programas[1].nivel -eq 'normal' -and $r2.senales[0].nivel -eq 'seguro') (ConvertTo-Json -Compress $r2.programas)
Ver 'con todo marcado no queda nada pendiente' ($r2.resumen -eq '1 hallazgos ya bloqueados y 3 marcados como seguros: no queda nada pendiente.') $r2.resumen
& $mod.rutas['POST /api/seguridad'] $null $null @{ seguro = 'cualquier cosa'; si = $true }
Ver 'una clave que no es de un hallazgo: 400 y no se guarda' ($script:resp.cod -eq 400 -and $Revision.seguros.Count -eq 3) (ConvertTo-Json -Compress $script:resp)
& $mod.rutas['POST /api/seguridad'] $null $null @{ seguro = 'destino|8.8.8.8'; si = 'false' }
Ver '«si» que no es verdadero o falso: 400' ($script:resp.cod -eq 400 -and -not $Revision.seguros.ContainsKey('destino|8.8.8.8')) (ConvertTo-Json -Compress $script:resp)
& $mod.rutas['POST /api/seguridad'] $null $null @{ seguro = 'destino|198.51.100.138' }
Ver 'sin «si» no se desmarca nada: 400' ($script:resp.cod -eq 400 -and $Revision.seguros.ContainsKey('destino|198.51.100.138')) (ConvertTo-Json -Compress $script:resp)
& $mod.rutas['GET /api/seguridad'] $null $null $null
Ver 'GET trae la lista de lo marcado como seguro' ((@($script:resp.obj.seguros) -join ',') -eq 'destino|198.51.100.138,programa|c:\users\usuario\appdata\local\programs\vuze\vuze.exe,senal|raro.exe|pool.minexmr.com (1.2.3.4:4444)') (@($script:resp.obj.seguros) -join ',')
& $mod.rutas['POST /api/seguridad'] $null $null @{ seguro = 'programa|' + ('x' * 700); si = $true }
Ver 'una clave enorme: 400' ($script:resp.cod -eq 400 -and $Revision.seguros.Count -eq 3) ''
& $mod.rutas['POST /api/seguridad'] $null $null @{ seguro = 'senal|raro.exe|pool.minexmr.com (1.2.3.4:4444)'; si = $false }
$r3 = Revision-Actual
Ver 'Deshacer devuelve el hallazgo a «revisar»' ($r3.senales[0].nivel -eq 'revisar' -and $Revision.seguros.Count -eq 2 -and $r3.resumen -eq '1 hallazgos ya bloqueados y 2 marcados como seguros. 1 puntos para revisar.') $r3.resumen
Ver 'el registro anota cada marca' (@($script:eventos | Where-Object { $_ -match 'Marcado como seguro' }).Count -eq 3 -and @($script:eventos | Where-Object { $_ -match 'Ya no se trata como seguro' }).Count -eq 1) ($script:eventos -join ' / ')
function Pedir-Revision { $script:pedida = $true }
& $mod.rutas['POST /api/seguridad'] $null $null @{ }
Ver 'sin «seguro» el POST sigue pidiendo una revisión' ($script:resp.cod -eq 200 -and $script:pedida) ''

# 4) Aviso en el momento (Revisar-Destino)
$Revision.malIp = @{ '198.51.100.138' = 'Spamhaus DROP'; '9.9.9.9' = 'IPsum' }; $Revision.malDom = @{ 'malo.com' = 'CERT Polska' }
$n0 = $E.alertas.Count
Revisar-Destino 'Vuze.exe' '198.51.100.138' '198.51.100.138'
Ver 'un destino marcado como seguro no avisa' ($E.alertas.Count -eq $n0) ''
Revisar-Destino 'Vuze.exe' '9.9.9.9' '9.9.9.9'
$a = $E.alertas[$E.alertas.Count - 1]
Ver 'uno sin marcar avisa con la clave para marcarlo desde el aviso' ($E.alertas.Count -eq $n0 + 1 -and $a.seguro -eq 'destino|9.9.9.9' -and $a.tipo -eq 'seguridad') (ConvertTo-Json -Compress $a)
Revisar-Destino 'brave.exe' 'cdn.malo.com' '7.7.7.7'
$a = $E.alertas[$E.alertas.Count - 1]
Ver 'por dominio la clave es el nombre del servidor' ($a.seguro -eq 'destino|cdn.malo.com') (ConvertTo-Json -Compress $a)
& $mod.rutas['POST /api/seguridad'] $null $null @{ seguro = 'destino|otro.MALO.com'; si = $true }
$n1 = $E.alertas.Count; Revisar-Destino 'brave.exe' 'otro.malo.com' '8.8.4.4'
Ver 'un dominio marcado como seguro no avisa aunque cambie la IP' ($E.alertas.Count -eq $n1) ''
Alerta 'aviso' 'otro aviso'
Ver 'los demás avisos no traen clave de seguro' (-not $E.alertas[$E.alertas.Count - 1].Contains('seguro')) ''

# 5) Carga al arrancar el módulo
$Revision.seguros.Clear()
[IO.File]::WriteAllText((Join-Path $DirDatos 'seguros.json'), '{"Destino|1.1.1.1":"2026-12-03","programa|C:\\X\\A.exe":"2026-12-03","otra|cosa":"x"}')
& $mod.iniciar
Ver 'iniciar carga las válidas en minúsculas y descarta las demás' ($Revision.seguros.Count -eq 2 -and $Revision.seguros.ContainsKey('destino|1.1.1.1') -and @($Revision.seguros.Keys) -ccontains 'programa|c:\x\a.exe') (@($Revision.seguros.Keys) -join ', ')
[IO.File]::WriteAllText((Join-Path $DirDatos 'seguros.json'), 'xx{'); $Revision.seguros.Clear()
$err = $null; try { & $mod.iniciar } catch { $err = $_.Exception.Message }
Ver 'un seguros.json dañado no impide arrancar' (-not $err -and $Revision.seguros.Count -eq 0) "$err"
# 6) Torrents con el hilo del cortafuegos de verdad (cortafuegos simulado de 0,7 s dentro del hilo): encender y apagar
# enseguida no deja reglas puestas.
$ModuloCargando = 'torrents'; . /home/claude/kit/TetherLibre/scripts/modulos/torrents.ps1; $ModuloCargando = ''
$i2 = $src.IndexOf('$NombresTorrent = '); $f2 = $src.IndexOf('function Programas-Torrent'); Invoke-Expression $src.Substring($i2, $f2 - $i2)
$FW = [hashtable]::Synchronized(@{})
$iss = [initialsessionstate]::CreateDefault()
$iss.Variables.Add((New-Object Management.Automation.Runspaces.SessionStateVariableEntry 'FW', $FW, ''))
$iss.Commands.Add((New-Object Management.Automation.Runspaces.SessionStateFunctionEntry 'Get-NetFirewallRule', 'param($Group, $ErrorAction) Start-Sleep -Milliseconds 700; $l = @($FW.Values | Where-Object { $_.Group -eq $Group }); if (-not $l.Count) { throw "No hay reglas" }; $l'))
$iss.Commands.Add((New-Object Management.Automation.Runspaces.SessionStateFunctionEntry 'New-NetFirewallRule', 'param($Name, $DisplayName, $Group, $Direction, $Program, $Action, $Profile, $RemoteAddress, $ErrorAction) $FW[$Name] = [pscustomobject]@{ Name = $Name; Group = $Group }'))
$iss.Commands.Add((New-Object Management.Automation.Runspaces.SessionStateFunctionEntry 'Remove-NetFirewallRule', 'param($Name, $ErrorAction) $FW.Remove($Name)'))
$HiloFw = [runspacefactory]::CreateRunspacePool(1, 1, $iss, $Host); $HiloFw.Open()
function Ruta-App($a, $r) { return "C:\Programas\$a" }
function Clash($m, $r) { }
$Ajustes.torrent = Torrent-Valido @{ lan = $false; entrantes = $false; limite = 0 }
Asegurar-Dia; [void](Sumar $Datos.dia.apps 'qbittorrent.exe' 300MB 900MB)
Aplicar-Torrents $true; Esperar { $Diferidas.Count -eq 0 }
$Ajustes.torrent = Torrent-Valido @{ lan = $true; entrantes = $true; limite = 0 }
$ms = Ms { Aplicar-Torrents $true }
Ver 'encender no espera al cortafuegos' ($ms -lt 500 -and $Diferidas.Count -eq 1) "$([int]$ms) ms"
$Ajustes.torrent = Torrent-Valido @{ lan = $false; entrantes = $false; limite = 0 }; Aplicar-Torrents $true
Esperar { $Diferidas.Count -eq 0 }
Ver 'encender y apagar enseguida no deja reglas' ($FW.Count -eq 0 -and $E.torrent.reglas -eq 0 -and $E.torrentReglas -eq $false) "reglas $($FW.Count) $(ConvertTo-Json -Compress $E.torrent)"
$Ajustes.torrent = Torrent-Valido @{ lan = $true; entrantes = $false; limite = 0 }; Aplicar-Torrents $true; Esperar { $Diferidas.Count -eq 0 }
Ver 'con el hilo real las reglas quedan puestas y anotadas' ($FW.Count -eq 2 -and $E.torrent.reglas -eq 2 -and $E.torrentReglas -and -not $E.torrent.error) "reglas $($FW.Count) $(ConvertTo-Json -Compress $E.torrent)"
"FALLAS: $script:fallas"
