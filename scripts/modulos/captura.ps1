# TetherLibre · módulo Captura: captura de paquetes con el capturador de Windows (pktmon), en Tráfico › Análisis › Captura.
# El archivo .pcapng se abre en Wireshark o en el visor del panel. $Pktmon, $Captura y $DirCapturas están en «Estado».
function Guardar-Captura {
    param($Captura, [string]$pk, [string]$salida)
    function Correr-Pktmon([string]$argumentos, [int]$ms) {
        $psi = New-Object Diagnostics.ProcessStartInfo $pk; $psi.Arguments = $argumentos
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
        $p = [Diagnostics.Process]::Start($psi); $o = $p.StandardOutput.ReadToEndAsync(); $e = $p.StandardError.ReadToEndAsync()
        if (-not $p.WaitForExit($ms)) { try { $p.Kill() } catch { }; return 'tiempo agotado' }
        if ($p.ExitCode -ne 0) { return ("$($o.Result) $($e.Result)").Trim() }
        return ''
    }
    try {
        [void](Correr-Pktmon 'stop' 60000)
        $err = Correr-Pktmon ('etl2pcap "' + $Captura.etl + '" --out "' + $salida + '"') 300000
        if ($err -or -not (Test-Path -LiteralPath $salida)) { $Captura.error = "No se pudo convertir la captura. $err".Trim() } else { $Captura.ultimo = $salida; $Captura.error = '' }
    } catch { $Captura.error = $_.Exception.Message }
    finally { $Captura.estado = 'apagada' }
}
function Iniciar-Captura {
    if ($Captura.estado -ne 'apagada') { return 'Ya hay una captura en curso.' }
    if (-not (Test-Path $Pktmon)) { return 'Este Windows no tiene pktmon (llegó con Windows 10 versión 2004).' }
    [void](Ejecutar $Pktmon @('stop') 15000)
    [void](Ejecutar $Pktmon @('filter', 'remove') 15000)
    $r = Ejecutar $Pktmon @('start', '--capture', '--comp', 'nics', '--pkt-size', '0', '--file-name', $Captura.etl, '--file-size', '300', '--log-mode', 'circular') 20000
    if ($r.codigo -ne 0) { return "pktmon no arrancó: $($r.texto.Trim())" }
    $Captura.estado = 'grabando'; $Captura.desde = Get-Date; $Captura.error = ''; $Captura.ultimo = ''
    Escribir-Texto (Join-Path $DirDatos 'captura-activa.txt') '1'
    Evento 'info' 'Captura de paquetes iniciada'
    return $null
}
function Detener-Captura {
    if ($Captura.estado -ne 'grabando') { return $null }
    if (-not (Test-Path $DirCapturas)) { [void](New-Item -ItemType Directory -Force $DirCapturas) }
    $salida = Join-Path $DirCapturas ('Captura ' + $Captura.desde.ToString('yyyy-MM-dd HH-mm-ss') + '.pcapng')
    $Captura.estado = 'guardando'
    Escribir-Texto (Join-Path $DirDatos 'captura-activa.txt') '0'
    $Captura.hilo = Iniciar-Hilo ${function:Guardar-Captura} @($Captura, $Pktmon, $salida)
    return $null
}
function Revisar-Captura {
    if ($Captura.hilo -and $Captura.hilo.asinc.IsCompleted) {
        try { [void]$Captura.hilo.ps.EndInvoke($Captura.hilo.asinc); $Captura.hilo.ps.Dispose() } catch { }
        $Captura.hilo = $null
        if ($Captura.error) { Evento 'error' $Captura.error } else { Evento 'info' "Captura guardada en $($Captura.ultimo)" }
    }
}
function Estado-Captura {
    $tam = 0; try { if ($Captura.estado -eq 'grabando' -and (Test-Path $Captura.etl)) { $tam = (Get-Item $Captura.etl).Length } } catch { }
    $lista = @()
    if (Test-Path $DirCapturas) {
        $lista = @(Get-ChildItem $DirCapturas -Filter '*.pcapng' -File | Sort-Object LastWriteTime -Descending | Select-Object -First 30 |
            ForEach-Object { [ordered]@{ nombre = $_.Name; bytes = $_.Length; t = $_.LastWriteTime.ToString('yyyy-MM-ddTHH:mm:ss') } })
    }
    return [ordered]@{ estado = $Captura.estado; desde = $(if ($Captura.desde) { $Captura.desde.ToString('yyyy-MM-ddTHH:mm:ss') } else { $null }); bytes = $tam
        carpeta = $DirCapturas; error = $Captura.error; archivos = $lista }
}

Registrar-Modulo @{
    rutas = @{
        'GET /api/captura' = { param($ctx, $q, $cuerpo) Json $ctx (Estado-Captura) }
        'GET /api/captura/archivo' = { param($ctx, $q, $cuerpo)
            $n = [string]$q['n']
            if ($n -notmatch '^[\w .()-]{1,120}\.pcapng$') { Json $ctx @{ error = 'nombre no válido' } 400; return }
            $ruta = Join-Path $DirCapturas $n
            if (-not (Test-Path -LiteralPath $ruta -PathType Leaf)) { Json $ctx @{ error = 'no existe' } 404; return }
            if ((Get-Item -LiteralPath $ruta).Length -gt 200MB) { Json $ctx @{ error = 'La captura pasa de 200 MB: ábrela en Wireshark.' } 413; return }
            Diferir $ctx $EnviarArchivo @((Defs @('Responder')), $ctx, $ruta) $null $null
        }
        'POST /api/captura' = { param($ctx, $q, $cuerpo)
            $falla = switch ([string]$cuerpo.accion) {
                'iniciar' { Iniciar-Captura }
                'detener' { Detener-Captura }
                'carpeta' { if (-not (Test-Path $DirCapturas)) { [void](New-Item -ItemType Directory -Force $DirCapturas) }; Start-Process explorer.exe -ArgumentList (Citar $DirCapturas); $null }
                default   { 'acción inválida' }
            }
            if ($falla) { Json $ctx @{ error = $falla } 400 } else { Json $ctx @{ ok = $true } }
        }
    }
    tareas = @(@{ cada = 1; hacer = { Revisar-Captura } })
    diagnostico = { [ordered]@{ captura = [ordered]@{ estado = $Captura.estado; error = $Captura.error } } }
    parar = {
        # Al cerrar, una captura en curso se guarda antes de apagar el motor (hasta 90 segundos).
        if ($Captura.estado -eq 'grabando') {
            try {
                [void](Detener-Captura); $t0 = Get-Date
                while ($Captura.estado -eq 'guardando' -and ((Get-Date) - $t0).TotalSeconds -lt 90) { Start-Sleep -Milliseconds 500 }
            } catch { }
        }
    }
}
