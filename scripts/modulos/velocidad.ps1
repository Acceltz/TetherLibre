# TetherLibre · módulo Medir velocidad: mide la bajada y la subida de una red escogida (el Wi-Fi o cable, el celular o la
# que usa el PC) contra speed.cloudflare.com. Con los datos del celular, cada red sale por su entrada del túnel
# («medir-wifi», «medir-celular», con la clave de la sesión); la velocidad medida queda como la de esa red.
function Prueba-Velocidad {
    # Corre en un hilo: 8 s de bajada con 4 descargas a la vez y 6 s de subida con 3 envíos a la vez. La subida cuenta solo
    # los envíos que el servidor recibió enteros.
    param($Vel, [string]$proxy, [string]$usuario, [string]$clave, [string]$base = 'https://speed.cloudflare.com')
    try {
        Add-Type -AssemblyName System.Net.Http
        # En Windows PowerShell 5.1 solo caben 2 conexiones por servidor si no se sube este límite.
        [Net.ServicePointManager]::DefaultConnectionLimit = [math]::Max(16, [Net.ServicePointManager]::DefaultConnectionLimit)
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
        $h = New-Object Net.Http.HttpClientHandler
        if ($proxy) { $w = New-Object Net.WebProxy($proxy); $w.Credentials = New-Object Net.NetworkCredential($usuario, $clave); $h.Proxy = $w; $h.UseProxy = $true } else { $h.UseProxy = $false }
        $cli = New-Object Net.Http.HttpClient($h); $cli.Timeout = [TimeSpan]::FromSeconds(20)
        $Vel.fase = 'bajada'
        $flujos = @(1..4 | ForEach-Object { $cli.GetStreamAsync("$base/__down?bytes=200000000") })
        [void][Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]$flujos, 6000)
        $flujos = @($flujos | Where-Object { $_.Status -eq 'RanToCompletion' } | ForEach-Object { $_.Result })
        if (-not $flujos.Count) { throw 'speed.cloudflare.com no respondió' }
        $bufs = @($flujos | ForEach-Object { New-Object byte[] 65536 }); $lect = @(for ($k = 0; $k -lt $flujos.Count; $k++) { $flujos[$k].ReadAsync($bufs[$k], 0, 65536) })
        $reloj = [Diagnostics.Stopwatch]::StartNew(); $total = 0.0
        while ($reloj.Elapsed.TotalSeconds -lt 8) {
            [void][Threading.Tasks.Task]::WaitAny([Threading.Tasks.Task[]]$lect, 200)
            for ($k = 0; $k -lt $lect.Count; $k++) {
                if (-not $lect[$k].IsCompleted) { continue }
                $n = if ($lect[$k].Status -eq 'RanToCompletion') { $lect[$k].Result } else { 0 }
                if ($n -gt 0) { $total += $n; $lect[$k] = $flujos[$k].ReadAsync($bufs[$k], 0, 65536) } else { $lect[$k] = [Threading.Tasks.Task]::Delay(-1) }
            }
            $Vel.d = [math]::Round($total / [math]::Max(0.5, $reloj.Elapsed.TotalSeconds))
        }
        $Vel.d = [math]::Round($total / $reloj.Elapsed.TotalSeconds)
        foreach ($f in $flujos) { try { $f.Dispose() } catch { } }
        $Vel.fase = 'subida'
        # Envíos que empiezan en 250 KB (en una línea lenta también se completan varios en 6 s) y se duplican hasta 4 MB cuando
        # uno termina en menos de 0,5 s (en una línea rápida, la ida y vuelta de cada envío no frena la medida).
        $datos = New-Object byte[] 4000000; (New-Object Random).NextBytes($datos); $tam = 250000
        $envio = { param($n) $c = New-Object Net.Http.ByteArrayContent($datos, 0, $n); @{ t = $cli.PostAsync("$base/__up", $c); n = $n; ini = $reloj.Elapsed.TotalSeconds } }
        $reloj = [Diagnostics.Stopwatch]::StartNew()
        $envios = @(1..3 | ForEach-Object { & $envio $tam }); $tareas = @($envios | ForEach-Object { $_.t })
        $subido = 0.0; $ultimo = 0.0
        while ($reloj.Elapsed.TotalSeconds -lt 6) {
            [void][Threading.Tasks.Task]::WaitAny([Threading.Tasks.Task[]]$tareas, 200)
            for ($k = 0; $k -lt $tareas.Count; $k++) {
                if (-not $tareas[$k].IsCompleted) { continue }
                if ($tareas[$k].Status -eq 'RanToCompletion' -and $tareas[$k].Result.IsSuccessStatusCode) {
                    $subido += $envios[$k].n; $ultimo = $reloj.Elapsed.TotalSeconds
                    if ($ultimo - $envios[$k].ini -lt 0.5) { $tam = [math]::Min($datos.Length, 2 * $tam) }
                }
                try { $tareas[$k].Result.Dispose() } catch { }
                $envios[$k] = & $envio $tam; $tareas[$k] = $envios[$k].t
            }
            if ($ultimo -gt 0) { $Vel.u = [math]::Round($subido / $ultimo) }
        }
        $Vel.u = $(if ($ultimo -gt 0) { [math]::Round($subido / $ultimo) } else { 0 })
        try { $cli.CancelPendingRequests(); $cli.Dispose() } catch { }
        if ($Vel.d -le 0) { throw 'no llegó nada de la descarga de prueba' }
        $Vel.estado = 'listo'
    } catch { $Vel.estado = 'error'; $Vel.error = $(if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message }) }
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
    $cel = $Proc.modo -eq 'celular' -and $S.fase -eq 'conectado'
    $proxy = if ($cel -and $red -ne 'pc') { "http://127.0.0.1:$($PuertosMedir[$red])" } else { '' }
    $nombre = $(if ($red -eq 'wifi') { $(if ($cel) { [string]$Red2.red } else { [string](Red-Alterna).red }) } else { '' })
    foreach ($k in @('d', 'u', 'error', 'fase')) { $Velocidad[$k] = $null }
    $Velocidad.estado = 'midiendo'; $Velocidad.red = $red; $Velocidad.titulo = $redes[$red]; $Velocidad.nombre = $nombre; $Velocidad.desde = Get-Date
    # Sin los datos del celular, «la del PC» es el mismo Wi-Fi o cable.
    $Velocidad.guardar = $(if ($red -eq 'wifi' -or ($red -eq 'pc' -and -not $cel -and $redes.Contains('wifi'))) { 'wifi' } elseif ($red -eq 'celular') { 'celular' } else { '' })
    if ($Velocidad.guardar -eq 'wifi' -and -not $nombre) { $a = Red-Alterna; $Velocidad.nombre = $(if ($a) { [string]$a.red } else { '' }) }
    $Velocidad.hilo = Iniciar-Hilo ${function:Prueba-Velocidad} @($Velocidad, $proxy, [string]$Ses.usuario, [string]$Ses.clave)
    Evento 'info' "Midiendo la velocidad de $($redes[$red])"
    return $null
}
function Revisar-Velocidad {
    if (-not $Velocidad.hilo -or -not $Velocidad.hilo.asinc.IsCompleted) { return }
    Liberar-Hilo $Velocidad.hilo; $Velocidad.hilo = $null
    if ($Velocidad.estado -eq 'midiendo') { $Velocidad.estado = 'error'; $Velocidad.error = 'la medición se cortó' }
    $Velocidad.t = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss')
    if ($Velocidad.estado -ne 'listo') { Evento 'aviso' "No se pudo medir la velocidad de $($Velocidad.titulo): $($Velocidad.error)"; return }
    $mb = { param($b) "$([math]::Round([double]$b * 8 / 1e6, 1)) Mb/s" }
    Evento 'info' "Velocidad de $($Velocidad.titulo): $(& $mb $Velocidad.d) de bajada y $(& $mb $Velocidad.u) de subida"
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
        error = $Velocidad.error; t = $Velocidad.t; redes = (Redes-Medibles) }
}

Registrar-Modulo @{
    rutas = @{
        'GET /api/velocidad'  = { param($ctx, $q, $cuerpo) Json $ctx (Estado-Velocidad) }
        'POST /api/velocidad' = { param($ctx, $q, $cuerpo) $x = Pedir-Velocidad $cuerpo; if ($x) { Json $ctx @{ error = $x } 400 } else { Json $ctx @{ ok = $true } } }
    }
    tareas = @(@{ cada = 1; hacer = { $cronV = [Diagnostics.Stopwatch]::StartNew(); Revisar-Velocidad; Cronometrar 'Revisar-Velocidad' $cronV } })
}
