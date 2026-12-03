# TetherLibre · módulo Exposición del PC: puertos de este PC que reciben conexiones, equipos conectados a ellos,
# conexiones de salida por UDP y estado del cortafuegos (netstat y Get-NetFirewallProfile, solo lectura).
function Rango-Dinamico {
    # Puertos que Windows reparte para conexiones de salida (por defecto 49152-65535).
    if ($RangoDinamico) { return $RangoDinamico }
    $ini = 49152; $num = 16384
    try {
        $t = (Ejecutar (Join-Path $env:SystemRoot 'System32\netsh.exe') @('int', 'ipv4', 'show', 'dynamicport', 'udp') 5000).texto
        $n = @([regex]::Matches($t, '(\d+)') | ForEach-Object { [int]$_.Value })
        if ($n.Count -ge 2 -and $n[0] -ge 1024 -and $n[1] -ge 255) { $ini = $n[0]; $num = $n[1] }
    } catch { }
    $script:RangoDinamico = @($ini, ($ini + $num - 1))
    return $RangoDinamico
}
function Expuesto {
    # Puertos de este PC que reciben conexiones de la red y equipos conectados a ellos, leídos con netstat. Los sockets UDP en
    # el rango de puertos de salida de Windows son conexiones que el PC abrió hacia afuera (DNS, QUIC, juegos, llamadas):
    # se cuentan aparte porque no son servicios.
    if ($E.expuesto -and ((Get-Date) - $E.expT).TotalSeconds -lt 4) { return $E.expuesto }
    $nom = @{}; foreach ($p in Get-Process) { $nom[[int]$p.Id] = $p.ProcessName }
    $prog = { param([int]$id) if ($id -le 4) { 'Sistema' } elseif ($nom.ContainsKey($id)) { $nom[$id] } else { "PID $id" } }
    $local = { param([string]$a) $a -match '^(127\.|::1$|fe80:)' }
    $rd = Rango-Dinamico
    $r = Ejecutar (Join-Path $env:SystemRoot 'System32\NETSTAT.EXE') @('-ano') 8000
    $tcp = New-Object Collections.ArrayList; $con = New-Object Collections.ArrayList; $udp = New-Object Collections.ArrayList
    $salida = @{}; $tunel = 0
    foreach ($l in ($r.texto -split "`r?`n")) {
        if ($l -notmatch '^\s*(TCP|UDP)\s+(\S+):(\d+)\s+(\S+)\s+(?:\S+\s+)?(\d+)\s*$') { continue }
        $x = @{ proto = $Matches[1]; dir = ($Matches[2] -replace '^\[|\]$', '' -replace '%\d+$', ''); puerto = [int]$Matches[3]; remoto = $Matches[4]; pid = [int]$Matches[5] }
        if (& $local $x.dir) { continue }
        if ($x.dir -like '172.19.0.*' -or $x.dir -like 'fdfe:dcba:9876:*') { $tunel++; continue }
        if ($x.proto -eq 'UDP') {
            if ($x.puerto -ge $rd[0] -and $x.puerto -le $rd[1]) { $pn = & $prog $x.pid; $salida[$pn] = 1 + [int]$salida[$pn] }
            else { [void]$udp.Add($x) }
        }
        elseif ($x.remoto -match ':0$') { [void]$tcp.Add($x) }
        else { [void]$con.Add($x) }
    }
    $escucha = @{}; foreach ($t in $tcp) { $escucha[$t.puerto] = $true }
    $E.conRemotas = @($con | ForEach-Object { @{ ip = ($_.remoto -replace '^\[(.*)\]:\d+$', '$1' -replace '^(\d+(\.\d+){3}):\d+$', '$1'); programa = (& $prog $_.pid) } })
    $abiertos = @(@($tcp) + @($udp) | Group-Object { "$($_.proto)|$($_.puerto)" } | ForEach-Object { $g = $_.Group
        $pg = & $prog $g[0].pid; $k = "$($g[0].proto)|$($g[0].puerto)"; $c = $PuertosConocidos[$k]
        $todas = @($g | Where-Object { $_.dir -in @('0.0.0.0', '::') }).Count -gt 0
        if (-not $c -and $pg -eq 'sing-box') { $c = @('TetherLibre (sing-box)', 'normal', 'Es de TetherLibre.') }
        elseif (-not $c -and $pg -in @('lsass', 'wininit', 'services', 'spoolsv', 'svchost') -and $g[0].proto -eq 'TCP' -and $g[0].puerto -ge 49664 -and $g[0].puerto -le 49700) { $c = @('RPC de Windows (puerto dinámico de un servicio del sistema)', 'normal', 'Servicio de Windows; el cortafuegos lo cierra para internet.') }
        elseif (-not $c -and $pg -eq 'AnyDesk') { $c = @('AnyDesk: acceso remoto directo a este PC', 'riesgo', 'Si no lo usas, ciérralo o desinstálalo; si lo usas, en AnyDesk desactiva «Permitir conexiones directas» o protégelo con contraseña.') }
        elseif (-not $c -and $pg -eq 'syncthing') { $c = @('Syncthing: sincroniza carpetas con tus otros equipos', 'normal', 'Normal si usas Syncthing.') }
        elseif (-not $c -and $pg -match '(?i)^(Prowlarr|Sonarr|Radarr|Lidarr|Readarr|Bazarr)') { $c = @("$($pg -replace '\..*$', ''): página de administración en la red", 'revisar', 'Si solo la usas en este PC, en su configuración cambia la dirección de escucha a 127.0.0.1 o ponle usuario y contraseña.') }
        elseif (-not $c -and $pg -eq 'Ditto') { $c = @('Ditto: comparte el portapapeles con otros equipos', 'revisar', 'Si no compartes el portapapeles entre equipos, apágalo en Ditto › Opciones › Amigos.') }
        elseif (-not $c -and $pg -eq 'vmms') { $c = @('Hyper-V: consola de las máquinas virtuales', 'normal', 'Servicio de Hyper-V; normal si usas máquinas virtuales.') }
        elseif (-not $c -and $pg -match '(?i)qbittorrent|utorrent|bittorrent|transmission|deluge|tixati|shiru') { $c = @('Torrent: recibe conexiones de otros usuarios', 'revisar', 'Normal mientras descargas o compartes; ciérralo si no lo usas.') }
        [ordered]@{ proto = $g[0].proto; dir = (@($g | ForEach-Object { if ($_.dir -in @('0.0.0.0', '::')) { 'todas las redes' } else { $_.dir } } | Select-Object -Unique) -join ', ')
                    puerto = $g[0].puerto; programa = $pg; que = $(if ($c) { $c[0] } else { '' }); nivel = $(if (Bloqueo-Activo "puerto|$($g[0].proto)|$($g[0].puerto)") { 'bloqueado' } elseif ($c) { $c[1] } elseif ($todas) { 'revisar' } else { 'normal' }); consejo = $(if ($c) { $c[2] } else { '' }) } } |
        Sort-Object { @{ riesgo = 0; revisar = 1; normal = 2; bloqueado = 3 }[$_.nivel] }, { $_.proto }, { $_.puerto } | Select-Object -First 300)
    $entrantes = @($con | Where-Object { $escucha.ContainsKey($_.puerto) -and $_.pid -gt 0 -and -not ($_.remoto -match '^(127\.|\[::1\])') } |
        ForEach-Object { [ordered]@{ desde = $_.remoto; puerto = $_.puerto; programa = (& $prog $_.pid) } } | Select-Object -First 200)
    if (-not $E.fw -or ((Get-Date) - $E.fwT).TotalSeconds -gt 60) {
        $E.fw = @(); $E.fwT = Get-Date
        try { $E.fw = @(Get-NetFirewallProfile -ErrorAction Stop | ForEach-Object { [ordered]@{ perfil = [string]$_.Name; activo = ([string]$_.Enabled -eq 'True') } }) } catch { }
    }
    $sal = @($salida.Keys | Sort-Object { - $salida[$_] } | ForEach-Object { [ordered]@{ programa = $_; n = $salida[$_] } })
    $E.expuesto = [ordered]@{ abiertos = $abiertos; entrantes = $entrantes; cortafuegos = @($E.fw); tunel = ($S.fase -eq 'conectado' -and $Proc.modo -eq 'celular')
        salida = $sal; salidaTotal = [int](($salida.Values | Measure-Object -Sum).Sum); internosTunel = $tunel; rango = "$($rd[0])-$($rd[1])" }
    $E.expT = Get-Date
    return $E.expuesto
}

Registrar-Modulo @{
    rutas = @{ 'GET /api/expuesto' = { param($ctx, $q, $cuerpo) Json $ctx (Expuesto) } }
    diagnostico = { [ordered]@{ exposicion = $(try { $x = Expuesto; [ordered]@{ abiertos = @($x.abiertos | ForEach-Object { "$($_.proto) $($_.puerto) $($_.dir) · $($_.programa) · $($_.nivel) $($_.que)" }); salidaUdp = @($x.salida | ForEach-Object { "$($_.programa): $($_.n)" }); salidaTotal = $x.salidaTotal; entrantes = @($x.entrantes | ForEach-Object { "$($_.desde) → $($_.puerto) $($_.programa)" }); cortafuegos = @($x.cortafuegos | ForEach-Object { "$($_.perfil): $($_.activo)" }); rangoSalida = $x.rango } } catch { $_.Exception.Message }) } }
}
