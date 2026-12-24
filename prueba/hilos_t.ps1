# Paso 4 (hilos, motor 10d): periodos largos, cortafuegos, archivos grandes y huellas van en hilos y el motor sigue
# respondiendo mientras tanto. Se prueba con el servidor HTTP de verdad (HttpListener) y Atender-Cola.
$env:ProgramData = "/home/claude/prueba/phl"
Remove-Item -Recurse -Force /home/claude/prueba/phl, /home/claude/prueba/hl -ErrorAction SilentlyContinue
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/hl/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
foreach ($x in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] -and $args[0].Left.Extent.Text -in @('$TrabajoFw', '$EnviarArchivo', '$Juntador') }, $false)) { . ([scriptblock]::Create($x.Extent.Text)) }
$DirCapturas = Join-Path $Raiz 'capturas'
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo, $DirLog, $DirDiag, $DirCapturas | Out-Null
$Fijos = [runspacefactory]::CreateRunspacePool(1, 16); $Fijos.Open()
$HiloFw = [runspacefactory]::CreateRunspacePool(1, 1); $HiloFw.Open()
$ModuloCargando = 'mapa'; . /home/claude/kit/TetherLibre/scripts/modulos/mapa.ps1; $ModuloCargando = ''
$ModuloCargando = 'captura'; . /home/claude/kit/TetherLibre/scripts/modulos/captura.ps1; $ModuloCargando = ''
$Eventos2 = New-Object Collections.ArrayList
function Evento($t, $m) { [void]$Eventos2.Add("$t $m") }
$script:fallas = 0
function Ver([string]$n, $ok, $det = '') { if ($ok) { "OK    $n" } else { $script:fallas++; "FALLA $n | $det" } }
$Ajustes = Ajustes-Fabrica

# ---------- 1. Periodos largos: se juntan en un hilo ----------
$rnd = New-Object Random 7
function Dia-Falso([string]$fecha, [int]$nc, [int]$nh, [int]$na) {
    $d = @{ fecha = $fecha; apps = @{}; hosts = @{}; protos = @{}; conv = @{}; ah = @{}; appsCel = @{}; horas = @{}; horasCel = ([Array]::CreateInstance([double], 48)); cel = @{ u = 1.0; d = 2.0 } }
    $apps = @(1..40 | ForEach-Object { "app$_.exe" })
    foreach ($a in $apps) { $d.apps[$a] = @{ u = [double]$rnd.Next(1e6); d = [double]$rnd.Next(1e8); r = "C:\x\$a" }; $h = [Array]::CreateInstance([double], 48); for ($i = 0; $i -lt 48; $i++) { $h[$i] = $rnd.Next(1000) }; $d.horas[$a] = $h }
    foreach ($p in @('tls', 'quic', 'dns', 'http', 'stun')) { $d.protos[$p] = @{ u = 1.0; d = 2.0; n = 5 } }
    for ($i = 0; $i -lt $nh; $i++) { $d.hosts["host$i.ejemplo.com"] = @{ u = [double]$rnd.Next(1e6); d = [double]$rnd.Next(1e7); ips = @("10.0.$($i % 250).$($i % 200)"); apps = @($apps[$i % 40]); t = '2026-12-02T10:00:00' } }
    for ($i = 0; $i -lt $na; $i++) { $d.ah["$($apps[$i % 40])|host$($i % $nh).ejemplo.com"] = @{ u = [double]$rnd.Next(1e6); d = [double]$rnd.Next(1e7); n = 3; ips = @("10.0.$($i % 250).1"); pt = @('443'); t = '2026-12-02T10:00:00' } }
    for ($i = 0; $i -lt $nc; $i++) { $red = @('tcp', 'udp')[$i % 2]; $d.conv["$red|10.1.$($i % 250).$($i % 199)|443|$i"] = @{ u = [double]$rnd.Next(1e6); d = [double]$rnd.Next(1e7); ip = "10.1.$($i % 250).$($i % 199)"; pt = '443'; p = @('tls', 'quic')[$i % 2]; h = "host$($i % $nh).ejemplo.com"; apps = @($apps[$i % 40]); n = 2; t1 = '2026-12-02T09:00:00'; t2 = '2026-12-02T10:00:00' } }
    return $d
}
function Normal($v) {
    # Mismo contenido sin importar el orden de las listas (el orden de una tabla en memoria no es parte del resultado).
    if ($null -eq $v -or $v -is [string] -or $v -is [ValueType]) { return $v }
    if ($v -is [Collections.IDictionary] -or $v -is [Management.Automation.PSCustomObject]) {
        $o = [ordered]@{}; $ks = if ($v -is [Collections.IDictionary]) { @($v.Keys) } else { @($v.PSObject.Properties.Name) }
        foreach ($k in ($ks | Sort-Object)) { $o[$k] = Normal $v.$k }; return $o
    }
    return , [object[]]@(@($v) | ForEach-Object { , (Normal $_) } | Sort-Object { ConvertTo-Json $_ -Depth 8 -Compress })
}
function Listas([string]$r) { $E.cargando = 0; ConvertTo-Json -Depth 8 -Compress (Normal ([ordered]@{ apps = (Lista-Apps $r); hosts = (Lista-Hosts $r ''); hostsApp = (Lista-Hosts $r 'app3.exe'); protos = (Lista-Protocolos $r); conv = (Lista-Conversaciones $r); ext = (Lista-Extremos $r) })) }
function Esperar-Junta { for ($i = 0; $i -lt 300; $i++) { Revisar-Historial; if (-not $Historial.juntando) { return $true }; Start-Sleep -Milliseconds 100 }; return $false }
$hoyF = (Get-Date).ToString('yyyy-MM-dd')
$Datos.dia = Dia-Falso $hoyF 700 500 1000; $Datos.sesion = @{}; $E.snap = @()
$pas = Dia-Falso 'x' 700 700 1400
$fechas = @(29..1 | ForEach-Object { (Get-Date).AddDays(-$_).ToString('yyyy-MM-dd') })
foreach ($f in $fechas) { '{}' | Set-Content (Join-Path $DirConsumo "$f.json") }
$Historial.listo[($fechas -join ',')] = $pas
# Referencia: la suma en el mismo hilo, como hasta la 10c (es lo que sigue haciendo la revisión de seguridad).
[void](Periodo '30d' $true); $ref = Listas '30d'
Ver 'la revisión de seguridad suma aquí mismo (como antes)' ($Historial.combinado.clave -eq "30d|$hoyF" -and -not $Historial.juntando)
$Historial.combinado = @{}
$E.cargando = 0; $l1 = Lista-Hosts '30d' ''
Ver 'primera vez: responde al momento con hoy y avisa que lee 29 días' ($E.cargando -eq 29 -and $l1.total -eq 500) "cargando=$($E.cargando) total=$($l1.total)"
Ver 'y junta el periodo en un hilo' ($null -ne $Historial.juntando)
$E.cargando = 0; $l1b = Lista-Apps '30d'; Ver 'mientras junta no arranca otro hilo' ($E.cargando -eq 29 -and $null -ne $Historial.juntando)
Ver 'el hilo termina' (Esperar-Junta)
Ver 'la suma del hilo queda para el periodo' ($Historial.combinado.clave -eq "30d|$hoyF")
$l2 = Listas '30d'
Ver 'apps, servidores, protocolos, conversaciones y extremos: igual que la suma de antes' ($l2 -eq $ref) "largos $($l2.Length) vs $($ref.Length)"
Ver 'ya no avisa que carga' ($E.cargando -eq 0)
# Suma vieja (más de 10 s): se responde con ella al momento y se rehace en un hilo.
$Historial.combinado.t = (Get-Date).AddSeconds(-30)
$Datos.dia.conv['tcp|9.9.9.9|443|nueva'] = @{ u = 5e9; d = 5e9; ip = '9.9.9.9'; pt = '443'; p = 'tls'; h = 'nueva.example'; apps = @('app1.exe'); n = 1; t1 = '2026-12-02T11:00:00'; t2 = '2026-12-02T11:00:00' }
$E.cargando = 0; $c3 = Lista-Conversaciones '30d'
Ver 'suma vieja: responde con ella, sin avisar que carga' ($E.cargando -eq 0 -and -not @(@($c3) | Where-Object { $_.ip -eq '9.9.9.9' }).Count)
Ver 'y la rehace en un hilo' ($null -ne $Historial.juntando)
[void](Esperar-Junta)
$c4 = Lista-Conversaciones '30d'; Ver 'la suma nueva trae lo de hoy' (@(@($c4) | Where-Object { $_.ip -eq '9.9.9.9' }).Count -eq 1)
# Suma de más de un minuto: se usa, pero avisando que carga (el panel vuelve a pedir enseguida).
$Historial.combinado.t = (Get-Date).AddSeconds(-90)
$E.cargando = 0; $a5 = Lista-Apps '30d'
Ver 'suma de más de un minuto: la usa y avisa que carga' ($E.cargando -eq 29 -and @(@($a5) | Where-Object { $_.app -eq 'app1.exe' })[0].d -gt [double]$Datos.dia.apps['app1.exe'].d -and $null -ne $Historial.juntando) "cargando=$($E.cargando) apps=$(@($a5).Count) juntando=$($null -ne $Historial.juntando)"
# Mientras el lector de días trabaja, la suma igual se adopta.
$Historial.hilo = @{ asinc = @{ IsCompleted = $false } }
for ($i = 0; $i -lt 300 -and -not $Historial.juntando.asinc.IsCompleted; $i++) { Start-Sleep -Milliseconds 50 }
Revisar-Historial
Ver 'con el lector de días ocupado, la suma se adopta' (-not $Historial.juntando -and ((Get-Date) - $Historial.combinado.t).TotalSeconds -lt 5)
$Historial.hilo = $null
# Otro periodo mientras tanto: hoy con aviso; el de antes sigue sirviendo.
$Historial.listo[(@($fechas | Select-Object -Last 6) -join ',')] = $pas
$Historial.combinado.t = (Get-Date).AddSeconds(-30)
$E.cargando = 0; [void](Lista-Apps '7d'); Ver '7 días mientras no hay suma: hoy con aviso' ($E.cargando -eq 6 -and $Historial.juntando.clave -eq "7d|$hoyF")
$E.cargando = 0; [void](Lista-Apps '30d'); Ver '30 días con la suma anterior mientras el hilo junta 7 días' ($E.cargando -eq 0)
[void](Esperar-Junta)
# Borrar el historial mientras junta: lo que traiga el hilo ya no se usa.
$Historial.combinado = @{}; [void](Lista-Apps '30d'); $Historial.juntando.viejo = $true; [void](Esperar-Junta)
Ver 'suma de un historial ya borrado: no se adopta' (-not $Historial.combinado.clave)
# El bucle sigue sumando hoy mientras el hilo lo copia.
$grande = Dia-Falso $hoyF 3000 1500 3000
$sal = [hashtable]::Synchronized(@{}); $h = Iniciar-Hilo $Juntador @($sal, (Defs-Historial), (Acum-Vacio), $grande)
$k = 0
while (-not $h.asinc.IsCompleted) {
    for ($i = 0; $i -lt 30; $i++) { $k++; $grande.conv["udp|8.8.$k|53|$k"] = @{ u = 1.0; d = 1.0; ip = "8.8.$k"; pt = '53'; p = 'dns'; h = ''; apps = @('x.exe'); n = 1; t1 = '2026-12-02T11:00:00'; t2 = '2026-12-02T11:00:00' }; $grande.hosts["n$k"] = @{ u = 1.0; d = 1.0; ips = @('1.1.1.1'); apps = @('x.exe'); t = '2026-12-02T11:00:00' } }
    foreach ($x in @($grande.apps.Values)) { $x.d += 1 }
    Start-Sleep -Milliseconds 20
}
$err = ''; try { [void]$h.ps.EndInvoke($h.asinc) } catch { $err = $_.Exception.Message }
Ver 'copiar hoy mientras el bucle lo cambia no falla' (-not $err -and $sal.datos.conv.Count -ge 3000 -and $sal.datos.hosts.Count -ge 1500) "error='$err' conv=$($sal.datos.conv.Count) agregadas=$k"
Liberar-Hilo $h

# ---------- 2. Consultas que esperan un hilo, con el servidor de verdad ----------
$PuertoUI = 47913; $OrigenUI = "http://127.0.0.1:$PuertoUI"; $Token = 'T' * 43; $Verificador = 'V' * 43; $Estaticos = @{}
$oyente = New-Object Net.HttpListener; $oyente.Prefixes.Add("$OrigenUI/"); $oyente.IgnoreWriteExceptions = $true; $oyente.Start()
$tarea = $oyente.GetContextAsync()
$cli = New-Object Net.Http.HttpClient; $cli.Timeout = [TimeSpan]::FromSeconds(60)
$cli.DefaultRequestHeaders.Authorization = New-Object Net.Http.Headers.AuthenticationHeaderValue('Bearer', $Token)
function Pedir([string]$ruta, $cuerpo) {
    if ($null -eq $cuerpo) { return $cli.GetAsync("$OrigenUI$ruta") }
    return $cli.PostAsync("$OrigenUI$ruta", (New-Object Net.Http.StringContent((ConvertTo-Json $cuerpo -Compress), [Text.Encoding]::UTF8, 'application/json')))
}
function Hasta($t, [int]$ms = 20000) { $lim = [DateTime]::UtcNow.AddMilliseconds($ms); while (-not $t.IsCompleted -and [DateTime]::UtcNow -lt $lim) { [void]$tarea.Wait(30); Atender-Cola }; return $t.IsCompleted }
function Cod($t) { [void](Hasta $t); [int]$t.Result.StatusCode }
function Texto($t) { [void](Hasta $t); $t.Result.Content.ReadAsStringAsync().Result }
function Obj($t) { Texto $t | ConvertFrom-Json }
function Vaciar { $lim = [DateTime]::UtcNow.AddSeconds(20); while ($Diferidas.Count -and [DateTime]::UtcNow -lt $lim) { [void]$tarea.Wait(30); Atender-Cola } }
# Cortafuegos simulado, compartido con el hilo del cortafuegos (las funciones simuladas van con las del motor).
$FW = [hashtable]::Synchronized(@{}); [AppDomain]::CurrentDomain.SetData('tl.fw', $FW); [AppDomain]::CurrentDomain.SetData('tl.espera', 0); [AppDomain]::CurrentDomain.SetData('tl.falla', '')
$Simulado = @'
function Espera { $ms = [int][AppDomain]::CurrentDomain.GetData('tl.espera'); if ($ms) { Start-Sleep -Milliseconds $ms } }
function Get-NetFirewallRule { param($Name, $Group, $ErrorAction) Espera; $FW = [AppDomain]::CurrentDomain.GetData('tl.fw')
    if ($Group) { if (-not $FW.Count) { throw 'No MSFT_NetFirewallRule objects found' }; return @($FW.Values) }
    if ($FW.ContainsKey($Name)) { return $FW[$Name] }; throw "No existe $Name" }
function New-NetFirewallRule { param($Name, $DisplayName, $Group, $Direction, $Program, $RemoteAddress, $LocalPort, $Protocol, $Action, $Profile, $ErrorAction) Espera
    $f = [string][AppDomain]::CurrentDomain.GetData('tl.falla'); if ($f) { throw $f }
    if ($Group -ne 'TetherLibre' -or $Action -ne 'Block' -or $Profile -ne 'Any') { throw "parámetros raros: $Group $Action $Profile" }
    ([AppDomain]::CurrentDomain.GetData('tl.fw'))[$Name] = [pscustomobject]@{ Name = $Name; DisplayName = $DisplayName; Direction = $(if ($Direction -eq 'Inbound') { 'Inbound' } else { 'Outbound' }); Enabled = 'True'; RemoteAddress = $RemoteAddress; LocalPort = $LocalPort; Protocol = $Protocol; Program = $Program } }
function Remove-NetFirewallRule { param($Name, $ErrorAction) Espera; ([AppDomain]::CurrentDomain.GetData('tl.fw')).Remove($Name) }
function Get-NetFirewallAddressFilter { param([Parameter(ValueFromPipeline = $true)]$x) process { [pscustomobject]@{ RemoteAddress = $x.RemoteAddress } } }
'@
function Defs-Fw { return ((Defs @('Reglas-Firewall', 'Regla-Existe', 'Hacer-Fw')) + "`n" + $Simulado) }
$script:reaplicado = 0; function Reaplicar { $script:reaplicado++ }; $Proc.pc = 1
$script:cortadas = New-Object Collections.ArrayList; function Clash($m, $r) { [void]$script:cortadas.Add("$m $r") }
$E.snap = @(@{ id = 'c1'; app = 'x.exe'; ip = '203.0.113.5'; ruta = 'C:\x\x.exe' }, @{ id = 'c2'; app = 'y.exe'; ip = '8.8.8.8'; ruta = 'C:\y\y.exe' })

$p0 = Obj (Pedir '/api/ping?n=reto-de-prueba-123456'); Ver 'el servidor responde' ($p0.version -eq $VersionApp)
# a) El cortafuegos tarda: mientras tanto las demás consultas se responden.
[AppDomain]::CurrentDomain.SetData('tl.espera', 700)
$t0 = [Diagnostics.Stopwatch]::StartNew(); $acc = Pedir '/api/accion' @{ accion = 'bloquear-ip'; ip = '203.0.113.5' }
for ($i = 0; $i -lt 8 -and -not $Diferidas.Count; $i++) { [void]$tarea.Wait(30); Atender-Cola }
$tiempos = foreach ($i in 1..3) { $sw = [Diagnostics.Stopwatch]::StartNew(); $pp = Pedir '/api/ping?n=reto-de-prueba-123456'; [void](Hasta $pp); [int]$sw.ElapsedMilliseconds }
Ver 'con el cortafuegos ocupado, otras consultas responden al momento' ((@($tiempos) | Measure-Object -Maximum).Maximum -lt 400 -and -not $acc.IsCompleted) "ms: $($tiempos -join ',') acción lista=$($acc.IsCompleted)"
$ra = Obj $acc; $msAcc = $t0.ElapsedMilliseconds
Ver 'la acción termina bien después' ($ra.ok -and $ra.regla -eq (Id-Regla 'ip|203.0.113.5') -and -not $ra.yaExistia -and $msAcc -ge 1400) "$(ConvertTo-Json $ra -Compress) $msAcc ms"
Ver 'IP al túnel y túnel rehecho una vez' (@($E.ipsBloq) -join ',' -eq '203.0.113.5' -and $script:reaplicado -eq 1) "$(@($E.ipsBloq) -join ',') reaplicado=$script:reaplicado"
Ver 'aviso y conexión abierta cortada' (($Eventos2 -join '|') -like '*Cortafuegos: conexiones hacia 203.0.113.5 bloqueadas*' -and ($script:cortadas -join '|') -eq 'DELETE /connections/c1') "$($script:cortadas -join '|')"
[AppDomain]::CurrentDomain.SetData('tl.espera', 0)
$rb = Obj (Pedir '/api/accion' @{ accion = 'bloquear-ip'; ip = '203.0.113.5' }); Ver 'la misma IP otra vez: ya existía' ($rb.yaExistia -eq $true -and $FW.Count -eq 1 -and $script:reaplicado -eq 1)
# b) Puerto, reglas y quitar.
$rc = Obj (Pedir '/api/accion' @{ accion = 'cerrar-puerto'; puerto = '3389'; proto = 'tcp' })
$rg = Obj (Pedir '/api/reglas')
Ver 'reglas leídas en el hilo' (@($rg.firewall).Count -eq 2 -and (@($rg.firewall | Where-Object { $_.direccion -eq 'entrada' }).nombre -eq 'TetherLibre · cerrar TCP 3389 (entrada)') -and $null -ne $rg.dominios) (Texto (Pedir '/api/reglas'))
$rq = Obj (Pedir '/api/accion' @{ accion = 'quitar-regla'; id = $rc.regla })
Ver 'quitar una regla' ($rq.ok -and -not $FW.ContainsKey($rc.regla) -and ($Eventos2 -join '|') -like '*se quitó la regla «TetherLibre · cerrar TCP 3389 (entrada)»*')
Ver 'quitar una regla que no existe: error de Windows' ((Cod (Pedir '/api/accion' @{ accion = 'quitar-regla'; id = $rc.regla })) -eq 400)
Ver 'validación antes del hilo (puerto del panel)' ((Texto (Pedir '/api/accion' @{ accion = 'cerrar-puerto'; puerto = $PuertoUI; proto = 'TCP' })) -like '*es el del panel*')
# c) Error de Windows: respuesta 400 con el motivo y nada cambia en el túnel.
[AppDomain]::CurrentDomain.SetData('tl.falla', 'Acceso denegado.')
$re = Pedir '/api/accion' @{ accion = 'bloquear-ip'; ip = '198.51.100.20' }
Ver 'error del cortafuegos: 400 con el motivo' ((Cod $re) -eq 400 -and (Texto $re) -like '*Acceso denegado*' -and @($E.ipsBloq).Count -eq 1 -and $script:reaplicado -eq 1)
[AppDomain]::CurrentDomain.SetData('tl.falla', '')
# d) Dos pedidos seguidos: se hacen en orden (bloquear y enseguida quitar).
$rid = Id-Regla 'ip|192.0.2.44'
[AppDomain]::CurrentDomain.SetData('tl.espera', 300)
$q1 = Pedir '/api/accion' @{ accion = 'bloquear-ip'; ip = '192.0.2.44' }
for ($i = 0; $i -lt 50 -and -not $Diferidas.Count; $i++) { [void]$tarea.Wait(30); Atender-Cola }
$q2 = Pedir '/api/accion' @{ accion = 'quitar-regla'; id = $rid }
for ($i = 0; $i -lt 50 -and $Diferidas.Count -lt 2; $i++) { [void]$tarea.Wait(30); Atender-Cola }
$ambos = $Diferidas.Count -eq 2 -and -not $q1.IsCompleted
Ver 'dos pedidos seguidos: el segundo espera al primero y van en orden' ($ambos -and (Cod $q1) -eq 200 -and (Cod $q2) -eq 200 -and -not $FW.ContainsKey($rid) -and (@($E.ipsBloq) -join ',') -eq '203.0.113.5') "$(@($E.ipsBloq) -join ',') $(Texto $q2)"
[AppDomain]::CurrentDomain.SetData('tl.espera', 0)
# e) Programa bloqueado: la regla lleva la ruta y se cortan sus conexiones.
${function:Ruta-App} = { param($app, $ruta) if ($app -eq 'y.exe') { 'C:\y\y.exe' } else { $null } }
$script:cortadas.Clear(); $rp = Obj (Pedir '/api/accion' @{ accion = 'bloquear-programa'; app = 'y.exe' })
Ver 'bloquear un programa' ($rp.ok -and $FW[$rp.regla].Program -eq 'C:\y\y.exe' -and $FW[$rp.regla].Direction -eq 'Outbound' -and ($script:cortadas -join '|') -eq 'DELETE /connections/c2') "$(ConvertTo-Json $rp -Compress) $($script:cortadas -join '|')"
# f) Sincronización cada 10 minutos: en el hilo, sin detener el bucle.
$FW['TetherLibre-afuera0000001'] = [pscustomobject]@{ Name = 'TetherLibre-afuera0000001'; DisplayName = 'TetherLibre · bloquear 198.51.100.9 (salida)'; Direction = 'Outbound'; Enabled = 'True' }
$E.fwSincT = $null; Sincronizar-Bloqueos $false
Ver 'la sincronización queda en un hilo' ($Diferidas.Count -eq 1)
Sincronizar-Bloqueos $false; Ver 'y no se repite antes de 10 minutos' ($Diferidas.Count -eq 1)
Vaciar; Ver 'regla puesta en Windows: su IP llega al túnel' ((@($E.ipsBloq) -join ',') -match '198\.51\.100\.9' -and $script:reaplicado -ge 3) "$(@($E.ipsBloq) -join ',')"
# g) Windows no responde: al vencer el plazo se responde con error y el hilo del cortafuegos queda libre.
$PlazoDiferidas = 1; [AppDomain]::CurrentDomain.SetData('tl.espera', 2500)
$sw = [Diagnostics.Stopwatch]::StartNew(); $rt = Pedir '/api/accion' @{ accion = 'bloquear-ip'; ip = '198.51.100.30' }
Ver 'plazo vencido: error claro y las reglas se releen en la próxima vuelta' ((Cod $rt) -eq 400 -and (Texto $rt) -like '*tardó demasiado*' -and $sw.ElapsedMilliseconds -lt 2400 -and -not $E.fwSincT) "$(Texto $rt) $($sw.ElapsedMilliseconds) ms"
$PlazoDiferidas = 120; [AppDomain]::CurrentDomain.SetData('tl.espera', 0)
$rl = Pedir '/api/reglas'; Ver 'después, el cortafuegos vuelve a responder' ((Cod $rl) -eq 200)
# h) Archivos grandes desde un hilo: los mismos bytes.
$b = New-Object byte[] (30MB); (New-Object Random 3).NextBytes($b); [IO.File]::WriteAllBytes((Join-Path $DirCapturas 'grande.pcapng'), $b)
$ra2 = Pedir '/api/captura/archivo?n=grande.pcapng'; [void](Hasta $ra2)
$bytes = $ra2.Result.Content.ReadAsByteArrayAsync().Result
$md5 = [Security.Cryptography.MD5]::Create()
Ver 'captura de 30 MB: mismos bytes y encabezados del panel' ([int]$ra2.Result.StatusCode -eq 200 -and [BitConverter]::ToString($md5.ComputeHash($bytes)) -eq [BitConverter]::ToString($md5.ComputeHash($b)) -and [string]$ra2.Result.Headers.GetValues('X-Content-Type-Options') -eq 'nosniff') "$($ra2.Result.StatusCode) $($bytes.Length)"
Ver 'captura que no existe: 404' ((Cod (Pedir '/api/captura/archivo?n=otra.pcapng')) -eq 404)
Ver 'nombre no válido: 400' ((Cod (Pedir '/api/captura/archivo?n=..%2Fx.pcapng')) -eq 400)
[void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($ArchGeo)); [IO.File]::WriteAllBytes($ArchGeo, [byte[]](1..200))
$rgeo = Pedir '/api/geo'; [void](Hasta $rgeo)
Ver 'base de países desde un hilo' ([int]$rgeo.Result.StatusCode -eq 200 -and ($rgeo.Result.Content.ReadAsByteArrayAsync().Result -join ',') -eq ((1..200) -join ','))
# i) Huella de un programa en un hilo.
${function:Ruta-App} = { param($app, $ruta) '/home/claude/prueba/hl/raiz/programa.exe' }
[IO.File]::WriteAllBytes('/home/claude/prueba/hl/raiz/programa.exe', $b)
$rh = Obj (Pedir '/api/accion' @{ accion = 'huella'; app = 'programa.exe' })
Ver 'huella en un hilo' ($rh.ok -and $rh.sha256 -eq (Get-FileHash '/home/claude/prueba/hl/raiz/programa.exe' -Algorithm SHA256).Hash.ToLower() -and $rh.ruta -like '*programa.exe') (ConvertTo-Json $rh -Compress)
${function:Ruta-App} = { param($app, $ruta) '/home/claude/prueba/hl/raiz/programa-borrado.exe' }
$rh2 = Pedir '/api/accion' @{ accion = 'huella'; app = 'programa-borrado.exe' }
Ver 'huella de un archivo que ya no está: 400 con el motivo real' ((Cod $rh2) -eq 400 -and (Texto $rh2) -like '*programa-borrado.exe*') (Texto $rh2)
Ver 'acción sin hilo sigue igual' ((Obj (Pedir '/api/accion' @{ accion = 'limite-app'; app = 'z.exe'; mb = '5' })).ok -and $Ajustes.limitesApp['z.exe'] -eq 5)
# j) Si la respuesta de un hilo falla, error 500 y queda anotado.
$h500 = Pedir '/api/nada'; for ($i = 0; $i -lt 50 -and -not $tarea.IsCompleted; $i++) { Start-Sleep -Milliseconds 20 }
$ctxX = $tarea.Result; $tarea = $oyente.GetContextAsync()
Diferir $ctxX { param($sal) } @() { param($ctx, $sal) throw 'falla de prueba' } $null; Vaciar
Ver 'falla al responder: 500 y queda en ultimoError' ((Cod $h500) -eq 500 -and (Texto $h500) -like '*falla de prueba*' -and $E.ultimoError -like '*falla de prueba*')

# ---------- 3. Cronómetro ----------
$Lentos.Clear()
${function:Lista-Registro} = { param($tipo, $q, $desde, $n) Start-Sleep -Milliseconds 600; [ordered]@{ lista = @(); total = 0; desde = 0; primero = '' } }
[void](Hasta (Pedir '/api/registro'))
[void](Hasta (Pedir '/api/apps?rango=2026-11-05'))
Ver 'consulta lenta anotada' ($Lentos['GET /api/registro'].veces -eq 1 -and $Lentos['GET /api/registro'].max -ge 590) (ConvertTo-Json $Lentos -Compress)
Ver 'las rápidas no' (-not $Lentos.ContainsKey('GET /api/ping') -and $Lentos.Count -eq 1) (@($Lentos.Keys) -join ',')
function Reaplicar { Start-Sleep -Milliseconds 600; $script:reaplicado++ }
[void](Hasta (Pedir '/api/accion' @{ accion = 'bloquear-ip'; ip = '192.0.2.77' })); Vaciar
Ver 'lo que tarda la respuesta de un hilo (rehacer el túnel) también se anota' ($Lentos['Respuesta de un hilo'].veces -ge 1) (@($Lentos.Keys) -join ',')
[void](Hasta (Pedir ('/api/registro?rango=' + ('x' * 200))))
Ver 'nombre de consulta recortado a 80' (@($Lentos.Keys | Where-Object { $_ -like 'GET /api/registro*xxx' -and $_.Length -eq 80 }).Count -eq 1) (@($Lentos.Keys) -join ',')
$sw = [Diagnostics.Stopwatch]::StartNew(); Start-Sleep -Milliseconds 520; Cronometrar 'GET /api/apps  un día' $sw
Ver 'el cronómetro vuelve a cero' ($sw.ElapsedMilliseconds -lt 100)
foreach ($i in 1..60) { $sw = [Diagnostics.Stopwatch]::StartNew(); $sw2 = New-Object PSObject -Property @{ Elapsed = [TimeSpan]::FromMilliseconds(700) }; $sw2 | Add-Member ScriptMethod Restart { }; Cronometrar "paso $i" $sw2 }
Ver 'no guarda más de 40 cosas' ($Lentos.Count -eq 40)
$DirDiag = '/home/claude/prueba/hl/diag'; [void][IO.Directory]::CreateDirectory($DirDiag); Escribir-Diagnostico
$dj = Get-Content (Join-Path $DirDiag 'estado.json') -Raw | ConvertFrom-Json
Ver 'el diagnóstico trae lentos, del más lento al más rápido' ($dj.revision -eq $RevServidor -and @($dj.lentos)[0] -like 'paso *: hasta 700 ms, 1 veces*' -and (@($dj.lentos) -match '^GET /api/registro: hasta \d+ ms, 1 veces').Count -eq 1) "$(@($dj.lentos)[0..2] -join ' | ')"

$oyente.Stop(); $cli.Dispose()
"FALLAS: $script:fallas"
