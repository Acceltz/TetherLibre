# TetherLibre · módulo Torrents: con el cortafuegos de Windows les quita a los programas de torrent la red local, las
# conexiones entrantes y, al pasar su límite del día (todas las redes), toda la red hasta el día siguiente. Cada opción la
# enciende el usuario en Ajustes ($Ajustes.torrent, que carga y guarda el núcleo); las reglas van en su grupo ($GrupoTorrent).
function Aplicar-Torrents([bool]$forzar) {
    if (-not $forzar -and $E.torrentT -and (Get-Date) -lt $E.torrentT) { return }
    $E.torrentT = (Get-Date).AddMinutes(2)
    Asegurar-Dia
    $tc = $Ajustes.torrent; $progs = @(Programas-Torrent)
    $usado = 0.0; foreach ($k in $progs) { $x = $Datos.dia.apps[$k]; if ($x) { $usado += [double]$x.u + [double]$x.d } }
    $mb = [math]::Round($usado / 1048576, 1); $tope = [double]$tc.limite -gt 0 -and $mb -ge [double]$tc.limite
    if ($tope -and $E.torrentAviso -ne [string]$Datos.dia.fecha) {
        $E.torrentAviso = [string]$Datos.dia.fecha
        Alerta 'aviso' "Los programas de torrent llegaron a su límite de $($tc.limite) MB de hoy: quedan sin red hasta mañana." 'ajustes'
        foreach ($c in @($E.snap | Where-Object { $progs -contains $_.app })) { try { [void](Clash 'DELETE' "/connections/$($c.id)") } catch { } }
    }
    $quiero = [ordered]@{}
    foreach ($k in $progs) {
        $ruta = Ruta-App $k ''; if (-not $ruta) { continue }
        $h = Huella-Corta $ruta 10
        $n = Split-Path -Leaf $ruta
        if ($tope) {
            $quiero["TetherLibreT-tope-sal-$h"] = @{ dir = 'Outbound'; ruta = $ruta; texto = "$n sin red hasta mañana (límite diario)" }
            $quiero["TetherLibreT-tope-ent-$h"] = @{ dir = 'Inbound'; ruta = $ruta; texto = "$n sin red hasta mañana (límite diario, entrada)" }
            continue
        }
        if ($tc.lan) {
            $quiero["TetherLibreT-lan-sal-$h"] = @{ dir = 'Outbound'; ruta = $ruta; remoto = $RedesLan; texto = "$n sin red local" }
            $quiero["TetherLibreT-lan-ent-$h"] = @{ dir = 'Inbound'; ruta = $ruta; remoto = $RedesLan; texto = "$n sin red local (entrada)" }
        }
        if ($tc.entrantes) { $quiero["TetherLibreT-ent-$h"] = @{ dir = 'Inbound'; ruta = $ruta; texto = "$n sin conexiones entrantes" } }
    }
    # El cortafuegos solo se consulta si hay algo encendido o pueden quedar reglas de antes (la consulta tarda).
    if (-not $quiero.Count -and $E.torrentReglas -eq $false) { $E.torrent = [ordered]@{ programas = [object[]]$progs; reglas = 0; mb = $mb; tope = $false; error = '' }; return }
    # El cortafuegos tarda (más de un segundo): las reglas se ponen y se quitan en su hilo ($HiloFw, en el orden pedido) y
    # el resultado se anota al terminar. Mientras tanto no se sabe si quedan reglas: la próxima vuelta no se salta el cortafuegos.
    $E.torrentReglas = $null
    Diferir $null ${function:Hilo-Torrents} @($quiero, $GrupoTorrent) {
        param($ctx, $sal, $x)
        $err = [string]$sal.error
        if ($err -and $err -ne $E.torrentError) { Evento 'error' "Cortafuegos (torrents): $err" }
        $E.torrent = [ordered]@{ programas = $x.programas; reglas = $x.reglas; mb = $x.mb; tope = $x.tope; error = $err }; $E.torrentError = $err; $E.torrentReglas = [bool]$x.reglas
    } @{ programas = [object[]]$progs; reglas = $quiero.Count; mb = $mb; tope = $tope } $HiloFw
}
function Hilo-Torrents($sal, $quiero, [string]$grupo) {
    $err = ''
    $hay = @{}; try { foreach ($r in @(Get-NetFirewallRule -Group $grupo -ErrorAction Stop)) { $hay[[string]$r.Name] = 1 } } catch { }
    foreach ($n in @($hay.Keys)) { if (-not $quiero.Contains($n)) { try { Remove-NetFirewallRule -Name $n -ErrorAction Stop } catch { $err = $_.Exception.Message } } }
    foreach ($n in @($quiero.Keys)) {
        if ($hay.ContainsKey($n)) { continue }
        $q = $quiero[$n]; $p = @{ Name = $n; DisplayName = "TetherLibre · $($q.texto)"; Group = $grupo; Direction = $q.dir; Program = $q.ruta; Action = 'Block'; Profile = 'Any'; ErrorAction = 'Stop' }
        if ($q.remoto) { $p.RemoteAddress = $q.remoto }
        try { New-NetFirewallRule @p | Out-Null } catch { $err = $_.Exception.Message }
    }
    $sal.error = $err
}

Registrar-Modulo @{
    # Se mira cada segundo, pero Aplicar-Torrents solo trabaja cada 2 minutos o cuando cambian los ajustes.
    tareas = @(@{ cada = 1; hacer = { $cronT = [Diagnostics.Stopwatch]::StartNew(); Aplicar-Torrents $false; Cronometrar 'Aplicar-Torrents' $cronT } })
    estado = { [ordered]@{ torrent = $E.torrent } }
    ajustes = { param($cuerpo) if ($null -ne $cuerpo.torrent) { $null = Aplicar-Torrents $true } }
    # Las de «sin red hasta mañana» solo las quita TetherLibre: si quedaran al cerrarlo, el programa seguiría sin red todos los
    # días. Al abrir se vuelven a poner si hacen falta. Las que el usuario pidió fijas (red local, entrantes) se quedan.
    parar = {
        if ($E.relanzar -or [double]$Ajustes.torrent.limite -le 0) { return }
        @(Get-NetFirewallRule -Group $GrupoTorrent -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'TetherLibreT-tope-*' }) | ForEach-Object { Remove-NetFirewallRule -Name $_.Name -ErrorAction SilentlyContinue }
    }
}
