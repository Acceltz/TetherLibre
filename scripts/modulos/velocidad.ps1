# TetherLibre · módulo Medir velocidad: mide la bajada y la subida de una red escogida (el Wi-Fi o cable, el celular o la
# que usa el PC) contra speed.cloudflare.com. Con los datos del celular, cada red sale por su entrada del túnel
# («medir-wifi», «medir-celular», con la clave de la sesión); la velocidad medida queda como la de esa red.
function Prueba-Velocidad {
    # Corre en un hilo: 8 s de bajada con 4 descargas a la vez (de 25 MB, que se vuelven a pedir al terminar) y 6 s de subida
    # con 3 envíos a la vez. La subida cuenta solo los envíos que el servidor recibió enteros. Una descarga o un envío que
    # falla se repite; si nada llega, el error es el del primer fallo, con su causa de fondo.
    param($Vel, [string]$proxy, [string]$usuario, [string]$clave, [string]$base = 'https://speed.cloudflare.com')
    $causa = { param($ex) $x = $ex; while ($x.InnerException) { $x = $x.InnerException }; [string]$x.Message }
    $errores = New-Object Collections.ArrayList
    try {
        Add-Type -AssemblyName System.Net.Http
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
        # En Windows PowerShell 5.1 solo caben 2 conexiones por servidor si no se sube este límite.
        [Net.ServicePointManager]::DefaultConnectionLimit = [math]::Max(16, [Net.ServicePointManager]::DefaultConnectionLimit)
        $h = New-Object Net.Http.HttpClientHandler
        if ($proxy) { $w = New-Object Net.WebProxy($proxy); $w.Credentials = New-Object Net.NetworkCredential($usuario, $clave); $h.Proxy = $w; $h.UseProxy = $true } else { $h.UseProxy = $false }
        $cli = New-Object Net.Http.HttpClient($h); $cli.Timeout = [TimeSpan]::FromSeconds(20)
        [void]$cli.DefaultRequestHeaders.TryAddWithoutValidation('User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) TetherLibre')
        $Vel.fase = 'bajada'
        $buf = @(1..4 | ForEach-Object { New-Object byte[] 65536 })
        $flujos = @(1..4 | ForEach-Object { $null }); $tareas = @(1..4 | ForEach-Object { $cli.GetStreamAsync("$base/__down?bytes=25000000") })
        $reloj = [Diagnostics.Stopwatch]::StartNew(); $medida = $null; $total = 0.0
        while ($reloj.Elapsed.TotalSeconds -lt 15 -and (-not $medida -or $medida.Elapsed.TotalSeconds -lt 8) -and $errores.Count -lt 12) {
            [void][Threading.Tasks.Task]::WaitAny([Threading.Tasks.Task[]]$tareas, 200)
            for ($k = 0; $k -lt 4; $k++) {
                $t = $tareas[$k]; if (-not $t.IsCompleted) { continue }
                if ($t.Status -ne 'RanToCompletion') { [void]$errores.Add((& $causa $t.Exception)); if ($flujos[$k]) { try { $flujos[$k].Dispose() } catch { } }; $flujos[$k] = $null; $tareas[$k] = $cli.GetStreamAsync("$base/__down?bytes=25000000"); continue }
                if (-not $flujos[$k]) { $flujos[$k] = $t.Result; $tareas[$k] = $flujos[$k].ReadAsync($buf[$k], 0, 65536); continue }
                $n = $t.Result
                if ($n -gt 0) { if (-not $medida) { $medida = [Diagnostics.Stopwatch]::StartNew() }; $total += $n; $tareas[$k] = $flujos[$k].ReadAsync($buf[$k], 0, 65536) }
                else { try { $flujos[$k].Dispose() } catch { }; $flujos[$k] = $null; $tareas[$k] = $cli.GetStreamAsync("$base/__down?bytes=25000000") }
            }
            if ($medida) { $Vel.d = [math]::Round($total / [math]::Max(0.5, $medida.Elapsed.TotalSeconds)) }
        }
        foreach ($f in $flujos) { if ($f) { try { $f.Dispose() } catch { } } }
        if (-not $medida -or $total -le 0) { throw $(if ($errores.Count) { $errores[0] } else { 'no llegó nada de la descarga de prueba' }) }
        $Vel.d = [math]::Round($total / $medida.Elapsed.TotalSeconds)
        $Vel.fase = 'subida'
        # Envíos que empiezan en 250 KB (en una línea lenta también se completan varios en 6 s) y se duplican hasta 4 MB cuando
        # uno termina en menos de 0,5 s (en una línea rápida, la ida y vuelta de cada envío no frena la medida).
        $datos = New-Object byte[] 4000000; (New-Object Random).NextBytes($datos); $tam = 250000; $errSubida = ''
        $reloj = [Diagnostics.Stopwatch]::StartNew()
        $envio = { param($n) $c = New-Object Net.Http.ByteArrayContent($datos, 0, $n); @{ t = $cli.PostAsync("$base/__up", $c); n = $n; ini = $reloj.Elapsed.TotalSeconds } }
        $envios = @(1..3 | ForEach-Object { & $envio $tam }); $tareas = @($envios | ForEach-Object { $_.t })
        $subido = 0.0; $ultimo = 0.0; $fallos = 0
        while ($reloj.Elapsed.TotalSeconds -lt 6 -and $fallos -lt 6) {
            [void][Threading.Tasks.Task]::WaitAny([Threading.Tasks.Task[]]$tareas, 200)
            for ($k = 0; $k -lt $tareas.Count; $k++) {
                if (-not $tareas[$k].IsCompleted) { continue }
                if ($tareas[$k].Status -ne 'RanToCompletion') { $fallos++; if (-not $errSubida) { $errSubida = & $causa $tareas[$k].Exception } }
                elseif (-not $tareas[$k].Result.IsSuccessStatusCode) { $fallos++; if (-not $errSubida) { $errSubida = "el servidor respondió $([int]$tareas[$k].Result.StatusCode)" } }
                else {
                    $subido += $envios[$k].n; $ultimo = $reloj.Elapsed.TotalSeconds
                    if ($ultimo - $envios[$k].ini -lt 0.5) { $tam = [math]::Min($datos.Length, 2 * $tam) }
                }
                if ($tareas[$k].Status -eq 'RanToCompletion') { try { $tareas[$k].Result.Dispose() } catch { } }
                $envios[$k] = & $envio $tam; $tareas[$k] = $envios[$k].t
            }
            if ($ultimo -gt 0) { $Vel.u = [math]::Round($subido / $ultimo) }
        }
        $Vel.u = $(if ($ultimo -gt 0) { [math]::Round($subido / $ultimo) } else { 0 })
        if ($Vel.u -le 0 -and $errSubida) { $Vel.nota = "la subida no se pudo medir: $errSubida" }
        try { $cli.CancelPendingRequests(); $cli.Dispose() } catch { }
        $Vel.estado = 'listo'
    } catch { $Vel.estado = 'error'; $Vel.error = & $causa $_.Exception; try { $cli.CancelPendingRequests(); $cli.Dispose() } catch { } }
}
function Redes-Medibles {
    # Con los datos del celular, cada red por su entrada del túnel; sin ellos, el Wi-Fi o cable es la red del PC.
    $r = [ordered]@{ pc = 'La que usa el PC ahora' }
    if ($Proc.modo -eq 'celular' -and $S.fase -eq 'conectado') {
        if ($PuertosMedir['celular']) { $r.celular = 'Datos del celular' }
        if ($PuertosMedir['wifi']) { $r.wifi = "$($Red2.tipo) $($Red2.red)".Trim() }
    } else { $a = Red-Alterna; if ($a) { $r.wifi = "$($a.tipo) $($a.red)".Trim() } }
    return $r
}
function Pedir-Velocidad($cuerpo) {
    $red = [string]$cuerpo.red
    $redes = Redes-Medibles
    if (-not $redes.Contains($red)) { return 'esa red no está disponible para medir ahora' }
    if ($Velocidad.estado -eq 'midiendo') { return 'ya se está midiendo una red' }
    # Una medición cortada por tardar sigue viva hasta que .NET la suelte: no se empieza otra que pueda pisar.
    if ($Velocidad.cortado) { if (-not $Velocidad.cortado.asinc.IsCompleted) { return 'la medición anterior todavía se está cerrando; prueba en unos segundos' }; Liberar-Hilo $Velocidad.cortado; $Velocidad.cortado = $null }
    # Solo con Wi-Fi, en partida las descargas pasan por el regulador: se mediría la velocidad frenada.
    if ($Proc.modo -eq 'monitor' -and $Prio.partidaDesde) { return 'termina la partida antes de medir: ahora las descargas van frenadas' }
    $cel = $Proc.modo -eq 'celular' -and $S.fase -eq 'conectado'
    $proxy = if ($cel -and $red -ne 'pc') { "http://127.0.0.1:$($PuertosMedir[$red])" } else { '' }
    $nombre = $(if ($red -eq 'wifi') { $(if ($cel) { [string]$Red2.red } else { [string](Red-Alterna).red }) } else { '' })
    foreach ($k in @('d', 'u', 'error', 'fase', 'nota')) { $Velocidad[$k] = $null }
    $Velocidad.estado = 'midiendo'; $Velocidad.red = $red; $Velocidad.titulo = $redes[$red]; $Velocidad.nombre = $nombre; $Velocidad.desde = Get-Date
    # Sin los datos del celular, «la del PC» es el mismo Wi-Fi o cable.
    $Velocidad.guardar = $(if ($red -eq 'wifi' -or ($red -eq 'pc' -and -not $cel -and $redes.Contains('wifi'))) { 'wifi' } elseif ($red -eq 'celular') { 'celular' } else { '' })
    if ($Velocidad.guardar -eq 'wifi' -and -not $nombre) { $a = Red-Alterna; $Velocidad.nombre = $(if ($a) { [string]$a.red } else { '' }) }
    $Velocidad.hilo = Iniciar-Hilo ${function:Prueba-Velocidad} @($Velocidad, $proxy, [string]$Ses.usuario, [string]$Ses.clave)
    Evento 'info' "Midiendo la velocidad de $($redes[$red])"
    return $null
}
function Revisar-Velocidad {
    if (-not $Velocidad.hilo) { return }
    # Una medición colgada (más de 60 s) se corta para no dejar el botón apagado.
    if (-not $Velocidad.hilo.asinc.IsCompleted) {
        if (-not ($Velocidad.desde -and ((Get-Date) - $Velocidad.desde).TotalSeconds -gt 60)) { return }
        try { [void]$Velocidad.hilo.ps.BeginStop($null, $null) } catch { }
        $Velocidad.estado = 'error'; $Velocidad.error = 'tardó demasiado y se cortó'; $Velocidad.cortado = $Velocidad.hilo; $Velocidad.hilo = $null
        Evento 'aviso' "No se pudo medir la velocidad de $($Velocidad.titulo): $($Velocidad.error)"; return
    }
    Liberar-Hilo $Velocidad.hilo; $Velocidad.hilo = $null
    if ($Velocidad.estado -eq 'midiendo') { $Velocidad.estado = 'error'; $Velocidad.error = 'la medición se cortó' }
    $Velocidad.t = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss')
    if ($Velocidad.estado -ne 'listo') { Evento 'aviso' "No se pudo medir la velocidad de $($Velocidad.titulo): $($Velocidad.error)"; return }
    $mb = { param($b) "$([math]::Round([double]$b * 8 / 1e6, 1)) Mb/s" }
    Evento 'info' "Velocidad de $($Velocidad.titulo): $(& $mb $Velocidad.d) de bajada y $(if ($Velocidad.nota) { $Velocidad.nota } else { "$(& $mb $Velocidad.u) de subida" })"
    # La medida queda como la velocidad de esa red: la del Wi-Fi por su nombre; la del celular sube la mayor conocida.
    if ($Velocidad.guardar -eq 'wifi' -and $Velocidad.nombre) {
        # Si la subida no alcanzó a medirse, queda la que había.
        $antes = $Ajustes.capWifiRed[[string]$Velocidad.nombre]; $u = if ([double]$Velocidad.u -gt 0) { [double]$Velocidad.u } elseif ($antes) { [double]$antes.u } else { 0 }
        $Ajustes.capWifiRed[[string]$Velocidad.nombre] = @{ d = [double]$Velocidad.d; u = $u; prueba = (Get-Date).ToString('yyyy-MM-dd HH:mm') }
        Guardar-Ajustes
    } elseif ($Velocidad.guardar -eq 'celular') {
        $c = $Ajustes.capacidad
        $Ajustes.capacidad = @{ d = [math]::Round([math]::Max([double]$c.d, [double]$Velocidad.d)); u = [math]::Round([math]::Max([double]$c.u, [double]$Velocidad.u)) }
        Guardar-Ajustes
    }
}
function Estado-Velocidad {
    return [ordered]@{ estado = [string]$Velocidad.estado; red = $Velocidad.red; titulo = $Velocidad.titulo; fase = $Velocidad.fase; d = $Velocidad.d; u = $Velocidad.u
        error = $Velocidad.error; nota = $Velocidad.nota; t = $Velocidad.t; redes = (Redes-Medibles) }
}

Registrar-Modulo @{
    rutas = @{
        'GET /api/velocidad'  = { param($ctx, $q, $cuerpo) Json $ctx (Estado-Velocidad) }
        'POST /api/velocidad' = { param($ctx, $q, $cuerpo) $x = Pedir-Velocidad $cuerpo; if ($x) { Json $ctx @{ error = $x } 400 } else { Json $ctx @{ ok = $true } } }
    }
    tareas = @(@{ cada = 1; hacer = { $cronV = [Diagnostics.Stopwatch]::StartNew(); Revisar-Velocidad; Cronometrar 'Revisar-Velocidad' $cronV } })
}
