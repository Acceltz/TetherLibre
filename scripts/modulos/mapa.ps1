# TetherLibre · módulo Mapa: base de países de DB-IP para el mapa (Tráfico › Análisis › Mapa).
# País de cada IP para el mapa: base de DB-IP (licencia CC BY 4.0, se actualiza cada mes). Se baja la primera vez que se
# abre el mapa y luego una vez al mes; el panel la descomprime y busca cada IP.
function Bajar-Geo {
    param($Geo, [string]$ruta)
    $Geo.error = ''
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
    foreach ($m in @(0, -1)) {
        # La del mes se publica en los primeros días: si todavía no está, sirve la del mes anterior.
        try {
            $q = [Net.HttpWebRequest]::Create('https://download.db-ip.com/free/dbip-country-lite-' + (Get-Date).AddMonths($m).ToString('yyyy-MM') + '.csv.gz')
            $q.Timeout = 60000; $q.ReadWriteTimeout = 60000; $q.UserAgent = 'TetherLibre'
            $rp = $q.GetResponse(); $ms = New-Object IO.MemoryStream; try { $rp.GetResponseStream().CopyTo($ms) } finally { $rp.Close() }
            $b = $ms.ToArray()
            if ($b.Length -lt 100000 -or $b[0] -ne 0x1f -or $b[1] -ne 0x8b) { throw 'lo que llegó no es la base de países' }
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($ruta))
            [IO.File]::WriteAllBytes("$ruta.tmp", $b); Move-Item -LiteralPath "$ruta.tmp" -Destination $ruta -Force
            $Geo.error = ''; return
        } catch { $Geo.error = "No se pudo bajar la base de países de DB-IP: $($_.Exception.Message)" }
    }
}
function Pedir-Geo {
    if ($Geo.hilo -and -not $Geo.hilo.asinc.IsCompleted) { return 'bajando' }
    if ($Geo.hilo) { Liberar-Hilo $Geo.hilo; $Geo.hilo = $null }
    $hay = Test-Path -LiteralPath $ArchGeo
    if ($hay -and ((Get-Date) - (Get-Item -LiteralPath $ArchGeo).LastWriteTime).TotalDays -lt 31) { return 'lista' }
    # Si falla se reintenta: sin base, a los 2 minutos; con una base vieja, a las 6 horas.
    if (((Get-Date) - $Geo.intento).TotalMinutes -ge $(if ($hay) { 360 } else { 2 })) { $Geo.intento = Get-Date; $Geo.hilo = Iniciar-Hilo ${function:Bajar-Geo} @($Geo, $ArchGeo); if (-not $hay) { return 'bajando' } }
    if ($hay) { return 'lista' }
    return 'error'
}

Registrar-Modulo @{
    rutas = @{
        'GET /api/geo' = { param($ctx, $q, $cuerpo)
            $x = Pedir-Geo
            if ($x -eq 'lista') { Diferir $ctx $EnviarArchivo @((Defs @('Responder')), $ctx, $ArchGeo) $null $null }
            else { Json $ctx ([ordered]@{ estado = $x; error = $Geo.error }) 202 }
        }
    }
}
