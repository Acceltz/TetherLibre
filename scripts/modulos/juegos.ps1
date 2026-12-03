# TetherLibre · módulo Juegos: catálogo de servidores de juego, servidores que agrega el usuario, historial de
# mediciones (pings.json) y las rutas /api/juegos. Mide con el medidor de ping del núcleo (Iniciar-Ping, Calcular).
# Los servidores de juego de Riot no responden ping. Se mide a equipos de Riot Direct que sí responden y están en la
# misma ciudad del servidor; se usa el primero que conteste. Si ninguno contesta, se mide por HTTPS al chequeo de salud
# de AWS en esa ciudad o en la más cercana (precision 'estimado').
function Ref-Juego([string]$id, [string]$juego, [string]$region, [string]$ciudad, [string]$aws, [string]$precision, [string[]]$ips) {
    return @{ id = $id; juego = $juego; region = $region; ciudad = $ciudad; candidatos = $ips; precision = $precision
              web = if ($aws) { "https://dynamodb.$aws.amazonaws.com/ping" } else { $null } }
}
function Referencias-Juegos {
    $riot = @{
        mia = @('104.160.159.251', '104.160.151.148', '104.160.151.149', '104.160.159.98', '104.160.154.89', '104.160.159.87')
        scl = @('104.160.143.206', '104.160.143.207', '104.160.159.67', '104.160.159.243', '104.160.159.122', '104.160.159.241')
        chi = @('104.160.131.146', '104.160.143.91', '104.160.154.93', '104.160.159.26', '104.160.159.154', '104.160.159.136')
        sao = @('104.160.143.96', '104.160.159.139', '104.160.159.99')
        ams = @('104.160.151.146', '104.160.151.147', '104.160.159.156', '104.160.143.98', '104.160.151.206', '104.160.159.236')
        fra = @('104.160.143.125', '104.160.159.166', '104.160.154.66', '104.160.151.233', '104.160.151.234', '104.160.151.198', '104.160.159.157')
        sto = @('104.160.143.191', '104.160.143.99', '104.160.151.199')
        ist = @('104.160.143.212', '104.160.159.7', '104.160.154.12')
        syd = @('104.160.149.118', '104.160.143.184', '104.160.158.0', '104.160.143.185', '104.160.143.224', '104.160.159.90', '104.160.159.116')
        tyo = @('104.160.143.162', '104.160.143.163', '104.160.159.165', '104.160.143.203', '104.160.159.74', '104.160.159.235')
        sel = @('104.160.143.197', '104.160.159.33', '104.160.159.164')
        sin = @('104.160.147.207', '104.160.152.255', '104.160.143.205', '104.160.159.117', '104.160.152.180')
        mex = @('104.160.143.219', '104.160.143.114')
        pdx = @('104.160.128.29', '104.160.151.168', '104.160.151.169', '104.160.154.254', '104.160.154.224', '104.160.154.252')
        sjc = @('104.160.143.178', '104.160.143.179', '104.160.159.118', '104.160.159.141', '104.160.154.126', '104.160.154.253')
        was = @('104.160.143.76', '104.160.159.145', '104.160.159.127', '104.160.154.87', '104.160.159.78')
        dfw = @('104.160.151.183', '104.160.159.159', '104.160.159.27', '104.160.159.86', '104.160.154.91', '104.160.152.7')
        atl = @('104.160.155.196', '104.160.155.197', '104.160.154.86', '104.160.154.88', '104.160.154.92', '104.160.154.90')
    }
    return @(
        (Ref-Juego 'control'  'Control'           'Internet'         'Cloudflare · Google' $null '' @('1.1.1.1', '8.8.8.8'))
        (Ref-Juego 'lol-lan'  'League of Legends' 'LAN'  'Miami'           'us-east-1'      'estimado'      $riot.mia)
        (Ref-Juego 'lol-las'  'League of Legends' 'LAS'  'Santiago'        'sa-east-1'      'estimado'      $riot.scl)
        (Ref-Juego 'lol-na'   'League of Legends' 'NA'   'Chicago'         'us-east-2'      'estimado'      $riot.chi)
        (Ref-Juego 'lol-br'   'League of Legends' 'BR'   'São Paulo'       'sa-east-1'      'misma ciudad'  $riot.sao)
        (Ref-Juego 'lol-euw'  'League of Legends' 'EUW'  'Ámsterdam'       'eu-central-1'   'estimado'      $riot.ams)
        (Ref-Juego 'lol-eune' 'League of Legends' 'EUNE' 'Fráncfort'       'eu-central-1'   'misma ciudad'  $riot.fra)
        (Ref-Juego 'lol-ru'   'League of Legends' 'RU'   'Estocolmo'       'eu-north-1'     'misma ciudad'  $riot.sto)
        (Ref-Juego 'lol-tr'   'League of Legends' 'TR'   'Estambul'        'eu-south-1'     'estimado'      $riot.ist)
        (Ref-Juego 'lol-oce'  'League of Legends' 'OCE'  'Sídney'          'ap-southeast-2' 'misma ciudad'  $riot.syd)
        (Ref-Juego 'lol-jp'   'League of Legends' 'JP'   'Tokio'           'ap-northeast-1' 'misma ciudad'  $riot.tyo)
        (Ref-Juego 'lol-kr'   'League of Legends' 'KR'   'Seúl'            'ap-northeast-2' 'misma ciudad'  $riot.sel)
        (Ref-Juego 'lol-sea'  'League of Legends' 'SEA'  'Singapur'        'ap-southeast-1' 'misma ciudad'  $riot.sin)
        (Ref-Juego 'val-mia'  'Valorant'          'LATAM' 'Miami'          'us-east-1'      'estimado'      $riot.mia)
        (Ref-Juego 'val-mex'  'Valorant'          'LATAM' 'Ciudad de México' 'mx-central-1' 'estimado'      $riot.mex)
        (Ref-Juego 'val-scl'  'Valorant'          'LATAM' 'Santiago'       'sa-east-1'      'estimado'      $riot.scl)
        (Ref-Juego 'val-sao'  'Valorant'          'BR'   'São Paulo'       'sa-east-1'      'misma ciudad'  $riot.sao)
        (Ref-Juego 'val-atl'  'Valorant'          'NA'   'Georgia'         'us-east-1'      'estimado'      $riot.atl)
        (Ref-Juego 'val-dfw'  'Valorant'          'NA'   'Texas'           'us-east-2'      'estimado'      $riot.dfw)
        (Ref-Juego 'val-chi'  'Valorant'          'NA'   'Illinois'        'us-east-2'      'estimado'      $riot.chi)
        (Ref-Juego 'val-was'  'Valorant'          'NA'   'N. Virginia'     'us-east-1'      'misma ciudad'  $riot.was)
        (Ref-Juego 'val-sjc'  'Valorant'          'NA'   'N. California'   'us-west-1'      'misma ciudad'  $riot.sjc)
        (Ref-Juego 'val-pdx'  'Valorant'          'NA'   'Oregón'          'us-west-2'      'misma ciudad'  $riot.pdx)
        (Ref-Juego 'val-fra'  'Valorant'          'EU'   'Fráncfort'       'eu-central-1'   'misma ciudad'  $riot.fra)
        # Fortnite: puntos de ping que Epic Games publica para cada región de emparejamiento (ayuda de Epic, «Fortnite latency
        # and ping troubleshooting»). Son los centros de datos del juego, así que no hace falta estimar.
        (Ref-Juego 'fn-nae'  'Fortnite' 'NA-East'     'Norteamérica este'   $null 'oficial' @('ping-nae.ds.on.epicgames.com'))
        (Ref-Juego 'fn-nac'  'Fortnite' 'NA-Central'  'Norteamérica centro' $null 'oficial' @('ping-nac.ds.on.epicgames.com'))
        (Ref-Juego 'fn-naw'  'Fortnite' 'NA-West'     'Norteamérica oeste'  $null 'oficial' @('ping-naw.ds.on.epicgames.com'))
        (Ref-Juego 'fn-br'   'Fortnite' 'Brazil'      'Brasil'              $null 'oficial' @('ping-br.ds.on.epicgames.com'))
        (Ref-Juego 'fn-eu'   'Fortnite' 'Europe'      'Europa'              $null 'oficial' @('ping-eu.ds.on.epicgames.com'))
        (Ref-Juego 'fn-me'   'Fortnite' 'Middle East' 'Medio Oriente'       $null 'oficial' @('ping-me.ds.on.epicgames.com'))
        (Ref-Juego 'fn-asia' 'Fortnite' 'Asia'        'Asia'                $null 'oficial' @('ping-asia.ds.on.epicgames.com'))
        (Ref-Juego 'fn-oce'  'Fortnite' 'Oceania'     'Oceanía'             $null 'oficial' @('ping-oce.ds.on.epicgames.com'))
    )
}

# Histórico de cada medición terminada y los servidores que agregó el usuario: se guardan entre sesiones en pings.json.
function Cargar-Pings {
    $x = A-Tabla (Leer-Json $ArchPings)
    if ($x -isnot [hashtable]) { return }
    if ($x.hist -is [hashtable]) {
        foreach ($k in @($x.hist.Keys)) {
            if ($k -notmatch '^[a-z0-9.-]{1,60}$') { continue }
            $l = New-Object Collections.ArrayList; foreach ($med in @($x.hist[$k])) { if ($med -is [hashtable] -and $med.t) { [void]$l.Add($med) } }
            $HistPings[$k] = $l
        }
    }
    foreach ($p in @($x.propios)) { if ($p -is [hashtable] -and [string]$p.id -match '^propio-[a-z0-9.-]{1,53}$' -and (Destino-Valido ([string]$p.host))) { [void]$PingsPropios.Add(@{ id = [string]$p.id; host = [string]$p.host }) } }
}
function Guardar-Pings {
    # Hasta 200 mediciones por servidor y 300 servidores (se van los que llevan más tiempo sin medirse).
    if ($HistPings.Count -gt 300) {
        foreach ($k in @($HistPings.Keys | Sort-Object { [string]$HistPings[$_][$HistPings[$_].Count - 1].t } | Select-Object -First ($HistPings.Count - 300))) { $HistPings.Remove($k) }
    }
    try { Escribir-Texto $ArchPings (ConvertTo-Json -Compress -Depth 4 -InputObject ([ordered]@{ hist = $HistPings; propios = @($PingsPropios) })) } catch { }
}
function Anotar-Ping($r) {
    # Resumen de la medición completa (en vivo, todas sus muestras; no solo el último minuto).
    $c = Calcular @{ vivo = $false; muestras = $r.muestras }
    if (-not $c.muestras) { return $false }
    $l = $HistPings[$r.id]; if (-not $l) { $l = New-Object Collections.ArrayList; $HistPings[$r.id] = $l }
    [void]$l.Add([ordered]@{ t = $r.fin.ToString('yyyy-MM-ddTHH:mm:ss'); m = $c.mediana; mn = $c.min; j = $c.jitter; p = $c.perdida; d = $r.desde; s = [string]$r.medido })
    while ($l.Count -gt 200) { $l.RemoveAt(0) }
    return $true
}

function Con-Resultado($o) {
    $r = $Pings[$o.id]
    # La medición anterior a la actual (o la última, si en esta sesión no se ha medido) y las medianas de las últimas 30.
    $h = $HistPings[$o.id]
    if ($h -and $h.Count) {
        $l = @($h.ToArray()); $fin = if ($r -and $r.fin) { $r.fin.ToString('yyyy-MM-ddTHH:mm:ss') } else { '' }
        $ant = @($l | Where-Object { $_.t -ne $fin })
        if ($ant.Count) { $o.anterior = $ant[$ant.Count - 1] }
        $o.historial = [object[]]@($l | Select-Object -Last 30 | ForEach-Object { if ($null -ne $_.m) { [double]$_.m } else { -1 } })
    }
    if (-not $r) { $o.resultado = $null; return $o }
    $c = Calcular $r
    $estado = if (-not $r.listo) { if ($r.vivo) { 'en vivo' } else { 'midiendo' } } elseif ($null -ne $c.mediana) { 'listo' } else { 'sin respuesta' }
    $serie = $null
    if ($r.vivo) { $serie = @($r.muestras.ToArray() | Select-Object -Skip 2 | Where-Object { ([DateTime]::Now - $_.t).TotalSeconds -le 60 } | ForEach-Object { if ($_.v -ge 0) { [math]::Round($_.v, 1) } else { -1 } }) }
    $o.resultado = [ordered]@{ estado = $estado; vivo = [bool]$r.vivo; medido = $r.medido; metodo = $r.metodo; desde = $r.desde
        t = $(if ($r.fin) { $r.fin.ToString('HH:mm:ss') } else { (Get-Date).ToString('HH:mm:ss') }); serie = $serie
        mediana = $c.mediana; min = $c.min; jitter = $c.jitter; perdida = $c.perdida; picos = $c.picos; muestras = $c.muestras }
    return $o
}

function Juegos-EnVivo {
    $vivo = [ordered]@{}
    foreach ($c in $E.snap) {
        $j = $ProcesosJuego[[string]$c.app]
        if ($j -and $c.red -eq 'udp' -and (Destino-Valido ([string]$c.ip))) {
            $id = "vivo-$($c.ip)"
            if (-not $vivo.Contains($id)) { $vivo[$id] = [ordered]@{ id = $id; juego = $j; region = 'Partida en curso'; host = [string]$c.ip; puerto = [string]$c.puerto } }
        }
    }
    return @($vivo.Values)
}

function Todos-Destinos {
    $destinos = @{}
    foreach ($o in (Referencias-Juegos)) { $destinos[$o.id] = $o }
    foreach ($o in @(Juegos-EnVivo) + @($PingsPropios)) { $destinos[$o.id] = @{ id = $o.id; candidatos = @($o.host); web = $null } }
    return $destinos
}

function Lista-Juegos {
    return [ordered]@{
        medidoDesde = if ($Proc.modo -eq 'celular' -and $S.fase -eq 'conectado') { 'el celular' } else { 'el PC' }
        enVivo = @(Juegos-EnVivo | ForEach-Object { Con-Resultado $_ })
        referencias = @(Referencias-Juegos | ForEach-Object { Con-Resultado ([ordered]@{ id = $_.id; juego = $_.juego; region = $_.region; ciudad = $_.ciudad; precision = $_.precision; candidatos = $_.candidatos.Count }) })
        propios = @($PingsPropios | ForEach-Object { Con-Resultado ([ordered]@{ id = $_.id; juego = 'Otro servidor'; region = ''; host = $_.host }) })
    }
}

function Medir-Juegos($cuerpo) {
    if ($cuerpo.host) {
        $h = ([string]$cuerpo.host).Trim()
        if (-not (Destino-Valido $h)) { return 'Escribe una IP o un nombre de servidor válido.' }
        $id = 'propio-' + (($h.ToLower() -replace '[^a-z0-9.-]', '-'))
        if ($id.Length -gt 60) { $id = $id.Substring(0, 60) }
        if (-not @($PingsPropios | Where-Object { $_.id -eq $id }).Count) {
            [void]$PingsPropios.Insert(0, @{ id = $id; host = $h })
            while ($PingsPropios.Count -gt 8) { $PingsPropios.RemoveAt($PingsPropios.Count - 1) }
            Guardar-Pings
        }
        Iniciar-Ping $id @($h) $null $false
        return $null
    }
    $todos = Todos-Destinos
    foreach ($id in @($cuerpo.ids | Select-Object -First 60)) {
        $d = $todos[[string]$id]
        if ($d -and -not ($Pings[$d.id] -and $Pings[$d.id].vivo -and -not $Pings[$d.id].listo)) { Iniciar-Ping $d.id $d.candidatos $d.web $false }
    }
    return $null
}

function Vivo-Juego($cuerpo) {
    $id = [string]$cuerpo.id
    $d = (Todos-Destinos)[$id]
    if (-not $d) { return 'Ese servidor no está en la lista.' }
    if (-not $cuerpo.activo) { Parar-Ping $id; return $null }
    $activos = @($Pings.Values | Where-Object { $_.vivo -and -not $_.listo -and $_.id -ne $id -and $_.id -ne 'prioridad' }).Count
    $tope = 6
    if ($activos -ge $tope) { return "Puedes seguir en vivo hasta $tope servidores a la vez." }
    Iniciar-Ping $d.id $d.candidatos $d.web $true
    return $null
}

Registrar-Modulo @{
    rutas = @{
        'GET /api/juegos'        = { param($ctx, $q, $cuerpo) Json $ctx (Lista-Juegos) }
        'POST /api/juegos/medir' = { param($ctx, $q, $cuerpo) $x = Medir-Juegos $cuerpo; if ($x) { Json $ctx @{ error = $x } 400 } else { Json $ctx @{ ok = $true } } }
        'POST /api/juegos/vivo'  = { param($ctx, $q, $cuerpo) $x = Vivo-Juego $cuerpo; if ($x) { Json $ctx @{ error = $x } 400 } else { Json $ctx @{ ok = $true } } }
    }
    iniciar = { Cargar-Pings }
    pings = {
        param($listos)
        # Una medición que falle no se lleva a las demás.
        $hubo = $false; $fallo = ''
        foreach ($r in $listos) { try { if (Anotar-Ping $r) { $hubo = $true } } catch { $fallo = $_.Exception.Message } }
        if ($hubo) { Guardar-Pings }
        if ($fallo) { throw $fallo }
    }
}
