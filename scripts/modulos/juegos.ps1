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

# Partidas registradas (diagnostico\partidas-resumen*.csv) y, de una partida, el estado de la red minuto a minuto
# (diagnostico\partidas*.csv). Se leen en un hilo y por el nombre de cada columna: sirven también los archivos de
# versiones anteriores, que tienen otras columnas.
function Leer-Partidas {
    param($sal, [string]$dir, [string]$dirIconos)
    $lista = New-Object Collections.ArrayList; $iconos = @{}
    foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter 'partidas-resumen*.csv' -ErrorAction SilentlyContinue)) {
        $cab = $null
        # Se lee sin bloquear el archivo: el motor sigue anotando la partida mientras tanto.
        $sr = New-Object IO.StreamReader((New-Object IO.FileStream($f.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)))
        try { while ($null -ne ($l = $sr.ReadLine())) {
            $c = $l.TrimStart([char]0xFEFF).Split(';')
            if (-not $cab) { $cab = $c; continue }
            $o = @{}; for ($i = 0; $i -lt $cab.Count -and $i -lt $c.Count; $i++) { $o[$cab[$i]] = $c[$i] }
            if (-not $o.fin) { continue }
            if (-not $o.inicio) { $m = 0.0; [void][double]::TryParse([string]$o.minutos, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$m); try { $o.inicio = ([datetime]::ParseExact($o.fin, 'yyyy-MM-dd HH:mm:ss', $null)).AddMinutes(-$m).ToString('yyyy-MM-dd HH:mm:ss') } catch { continue } }
            [void]$lista.Add($o)
        } } finally { $sr.Close() }
    }
    $r = @($lista | Sort-Object { $_.fin } -Descending | Select-Object -First 200)
    foreach ($o in $r) {
        $a = [string]$o.app
        if ($a -and -not $iconos.ContainsKey($a)) {
            $png = Join-Path $dirIconos (($a -replace '\.exe$', '') + '.png'); $iconos[$a] = ''
            if ($a -match '^[A-Za-z0-9 _.()\-]{1,80}\.exe$' -and (Test-Path -LiteralPath $png)) { $iconos[$a] = 'data:image/png;base64,' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($png)) }
        }
    }
    $sal.res = [ordered]@{ lista = $r; iconos = $iconos }
}
function Leer-Red-Partida {
    param($sal, [string]$dir, [string]$inicio, [string]$fin)
    $desde = [datetime]::ParseExact($inicio, 'yyyy-MM-dd HH:mm:ss', $null); $inv = [Globalization.CultureInfo]::InvariantCulture
    $min = [ordered]@{}
    $nums = @('ping_ms', 'cola_ms', 'total_bajada_kbps', 'total_subida_kbps', 'demas_bajada_kbps', 'limite_bajada_kbps')
    $textos = @('red_juego', 'nombre_red', 'red_demas', 'mas_uso', 'ahorro_celular', 'capacidad_bajada_kbps', 'prioridad')
    foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter 'partidas*.csv' -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike 'partidas-resumen*' -and $_.LastWriteTime -ge $desde })) {
        $cab = $null; $ix = @{}
        # Se lee sin bloquear el archivo: el motor sigue anotando la partida mientras tanto.
        $sr = New-Object IO.StreamReader((New-Object IO.FileStream($f.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)))
        try { while ($null -ne ($l = $sr.ReadLine())) {
            if (-not $cab) { $cab = $l.TrimStart([char]0xFEFF).Split(';'); foreach ($n in $nums + $textos) { $ix[$n] = [array]::IndexOf($cab, $n) }; continue }
            if ($l.Length -lt 19) { continue }
            $h = $l.Substring(0, 19); if ([string]::CompareOrdinal($h, $inicio) -lt 0 -or [string]::CompareOrdinal($h, $fin) -gt 0) { continue }
            $c = $l.Split(';'); $k = $h.Substring(11, 5)
            $x = $min[$k]; if (-not $x) { $x = @{ ping = (New-Object Collections.ArrayList); cola = (New-Object Collections.ArrayList); perd = 0; n = 0; filas = 0; nl = 0; total_bajada_kbps = 0.0; total_subida_kbps = 0.0; demas_bajada_kbps = 0.0; limite_bajada_kbps = 0.0 }; $min[$k] = $x }
            $x.filas++
            foreach ($n in $nums) {
                $i = $ix[$n]; if ($i -lt 0 -or $i -ge $c.Count) { continue }
                $t = $c[$i]; $r = 0.0
                if ($n -eq 'ping_ms' -and $t -eq 'perdido') { $x.perd++; $x.n++; continue }
                if (-not [double]::TryParse($t, [Globalization.NumberStyles]::Float, $inv, [ref]$r)) { continue }
                if ($n -eq 'ping_ms') { [void]$x.ping.Add($r); $x.n++ } elseif ($n -eq 'cola_ms') { [void]$x.cola.Add($r) } else { $x[$n] += $r; if ($n -eq 'limite_bajada_kbps') { $x.nl++ } }
            }
            foreach ($n in $textos) { $i = $ix[$n]; if ($i -ge 0 -and $i -lt $c.Count -and $c[$i]) { $x[$n] = $c[$i] } }
        } } finally { $sr.Close() }
    }
    $med = { param($l) $o = @($l | Sort-Object); if ($o.Count) { [math]::Round($o[[int][math]::Floor(($o.Count - 1) / 2)], 1) } else { $null } }
    $sal.res = @(foreach ($k in $min.Keys) {
        $x = $min[$k]
        [ordered]@{ minuto = $k; ping = (& $med $x.ping); perdida = $(if ($x.n) { [math]::Round(100 * $x.perd / $x.n, 1) } else { $null }); cola = (& $med $x.cola)
            bajada = [math]::Round($x.total_bajada_kbps / $x.filas); subida = [math]::Round($x.total_subida_kbps / $x.filas); demas = [math]::Round($x.demas_bajada_kbps / $x.filas)
            limite = $(if ($x.nl) { [math]::Round($x.limite_bajada_kbps / $x.nl) } else { $null })
            capacidad = $x.capacidad_bajada_kbps; red = $x.red_juego; nombre = $x.nombre_red; demasPor = $x.red_demas; masUso = $x.mas_uso; ahorro = $x.ahorro_celular; prioridad = $x.prioridad }
    })
}
function Ruta-Partidas($ctx, $q) {
    $fin = { param($ctx, $sal) if ($sal.error) { Json $ctx @{ error = $sal.error } 500 } else { Json $ctx $sal.res } }
    # La lista lleva también qué programas cuentan como juego: los conocidos, los marcados y los que no son juego.
    $finLista = { param($ctx, $sal) if ($sal.error) { Json $ctx @{ error = $sal.error } 500; return }
        $sal.res.conocidos = $ProcesosJuego; $sal.res.marcados = @($Ajustes.juegos); $sal.res.noJuegos = @($Ajustes.noJuegos); Json $ctx $sal.res }
    if (-not $q['inicio']) { Diferir $ctx ${function:Leer-Partidas} @($DirDiag, $DirIconos) $finLista $null; return }
    $ok = { param($t) [string]$t -match '^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d$' }
    if (-not (& $ok $q['inicio']) -or -not (& $ok $q['fin'])) { Json $ctx @{ error = 'fecha inválida' } 400; return }
    Diferir $ctx ${function:Leer-Red-Partida} @($DirDiag, [string]$q['inicio'], [string]$q['fin']) $fin $null
}

Registrar-Modulo @{
    rutas = @{
        'GET /api/juegos/partidas' = { param($ctx, $q, $cuerpo) Ruta-Partidas $ctx $q }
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
