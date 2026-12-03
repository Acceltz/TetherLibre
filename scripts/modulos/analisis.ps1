# TetherLibre · módulo Análisis: protocolos, conversaciones, extremos y gráficas por aplicación (Tráfico › Análisis).
# Los datos los arman el núcleo (Consumo, Historial, lector de protocolos); este módulo solo los presenta.
function Lista-Protocolos([string]$rango = 'hoy') {
    # Cada protocolo con su consumo por aplicación y por red (TCP/UDP), para que el panel filtre sin volver a pedir.
    $per = Periodo $rango; $pr = $per.protos
    $act = @{}; if ((Dias-Rango $rango).hoy) { foreach ($c in $E.snap) { $act[$c.proto] = 1 + [int]$act[$c.proto] } }
    $det = @{}
    foreach ($k in @($per.conv.Keys)) {
        $x = $per.conv[$k]; $p = [string]$x.p; if (-not $p) { continue }
        $t = $det[$p]; if (-not $t) { $t = @{ apps = @{}; redes = @{} }; $det[$p] = $t }
        $red = ($k -split '\|')[0]; if ($red -in @('tcp', 'udp')) { $t.redes[$red] = $true }
        $apps = @($x.apps); if (-not $apps.Count) { $apps = @('Sin identificar') }
        foreach ($a in $apps) {
            $o = $t.apps[$a]; if (-not $o) { $o = @{ d = 0.0; u = 0.0; n = 0; r = @{} }; $t.apps[$a] = $o }
            $o.d += [double]$x.d / $apps.Count; $o.u += [double]$x.u / $apps.Count; $o.n += [int]$x.n
            if ($red -in @('tcp', 'udp')) { $o.r[$red] = $true }
        }
    }
    return , @($pr.Keys | ForEach-Object { $x = $pr[$_]; $t = $det[$_]
        $ap = [object[]]@(if ($t) { $t.apps.Keys | ForEach-Object { $o = $t.apps[$_]; [ordered]@{ app = $_; d = [math]::Round($o.d); u = [math]::Round($o.u); n = $o.n; redes = [object[]]@($o.r.Keys) } } })
        [ordered]@{ proto = $_; n = [int]$x.n; activas = [int]$act[$_]; u = [double]$x.u; d = [double]$x.d; redes = [object[]]@(if ($t) { $t.redes.Keys }); apps = $ap } } | Sort-Object { - ($_.u + $_.d) })
}
function Lista-Conversaciones([string]$rango = 'hoy') {
    $cv = (Periodo $rango).conv
    return , @($cv.Keys | ForEach-Object { $x = $cv[$_]; $red = ($_ -split '\|')[0]
        [ordered]@{ proto = $x.p; red = $(if ($red -in @('tcp', 'udp')) { $red } else { '' }); ip = $x.ip; puerto = $x.pt; host = $x.h; apps = @($x.apps); n = [int]$x.n; u = [double]$x.u; d = [double]$x.d; desde = (Texto-T $x.t1); hasta = (Texto-T $x.t2) } } |
        Sort-Object { - ($_.u + $_.d) } | Select-Object -First 1000)
}
function Lista-Extremos([string]$rango = 'hoy') {
    $t = @{}
    $cv = (Periodo $rango).conv
    foreach ($k in @($cv.Keys)) {
        $x = $cv[$k]; $red = ($k -split '\|')[0]
        $e = $t[$x.ip]
        if (-not $e) { $e = @{ ip = $x.ip; hosts = @(); apps = @(); puertos = @(); protos = @(); redes = @(); n = 0; u = 0.0; d = 0.0; hasta = '' }; $t[$x.ip] = $e }
        $e.n += [int]$x.n; $e.u += [double]$x.u; $e.d += [double]$x.d
        if ($x.h -and $x.h -ne $x.ip -and $e.hosts -notcontains $x.h -and $e.hosts.Count -lt 5) { $e.hosts += $x.h }
        foreach ($a in @($x.apps)) { if ($e.apps -notcontains $a -and $e.apps.Count -lt 6) { $e.apps += $a } }
        if ($e.puertos -notcontains $x.pt -and $e.puertos.Count -lt 8) { $e.puertos += $x.pt }
        if ($e.protos -notcontains $x.p) { $e.protos += $x.p }
        if ($red -in @('tcp', 'udp') -and $e.redes -notcontains $red) { $e.redes += $red }
        $t2 = Texto-T $x.t2; if ($t2 -gt $e.hasta) { $e.hasta = $t2 }
    }
    return , @($t.Values | Sort-Object { - ($_.u + $_.d) } | Select-Object -First 1000)
}
function Grafica-Apps {
    # Descarga y subida por segundo de cada aplicación en los últimos 5 minutos (hasta 40, de mayor a menor).
    $s = @($E.serieApps.ToArray())
    $tot = @{}; foreach ($p in $s) { foreach ($k in $p.a.Keys) { $v = $p.a[$k]; $t = $tot[$k]; if (-not $t) { $t = @(0.0, 0.0); $tot[$k] = $t }; $t[0] += [double]$v[0]; $t[1] += [double]$v[1] } }
    $top = @($tot.Keys | Sort-Object { - ($tot[$_][0] + $tot[$_][1]) } | Select-Object -First 40)
    return [ordered]@{ t = @($s | ForEach-Object { $_.t }); apps = @($top | ForEach-Object { $k = $_
        [ordered]@{ app = $k; d = $tot[$k][0]; u = $tot[$k][1]
            sd = @($s | ForEach-Object { $v = $_.a[$k]; if ($v) { [math]::Round([double]$v[0] / [math]::Max(0.2, $_.dt)) } else { 0 } })
            su = @($s | ForEach-Object { $v = $_.a[$k]; if ($v) { [math]::Round([double]$v[1] / [math]::Max(0.2, $_.dt)) } else { 0 } }) } }) }
}
function Grafica-Periodo([string]$rango) {
    # Un día: tráfico por hora de cada aplicación. Varios días: tráfico de cada día con los totales guardados.
    $p = Dias-Rango $rango; $hoy = (Get-Date).ToString('yyyy-MM-dd')
    $dias = @($p.pasadas) + $(if ($p.hoy) { @($hoy) } else { @() })
    if ($dias.Count -le 1 -and $rango -notin @('7d', '30d', 'todo')) {
        $f = if ($p.hoy) { Asegurar-Dia; $Datos.dia } else { Pasado $p.pasadas }
        $fecha = if ($dias.Count) { $dias[0] } else { $rango }
        if (-not $f) { return [ordered]@{ modo = 'hora'; fecha = $fecha; t = @(); apps = @(); cargando = [int]$E.cargando } }
        $hs = $f.horas; $nh = if ($p.hoy) { (Get-Date).Hour + 1 } else { 24 }
        $tot = @{}; foreach ($k in @($hs.Keys)) { $v = $hs[$k]; $a = 0.0; $b = 0.0; for ($i = 0; $i -lt 24; $i++) { $a += $v[2 * $i]; $b += $v[2 * $i + 1] }; $tot[$k] = @($a, $b) }
        $top = @($tot.Keys | Sort-Object { - ($tot[$_][0] + $tot[$_][1]) } | Select-Object -First 40)
        $th = 0.0; foreach ($v in $tot.Values) { $th += $v[0] + $v[1] }
        $ta = 0.0; foreach ($o in @($f.apps.Values)) { $ta += [double]$o.u + [double]$o.d }
        return [ordered]@{ modo = 'hora'; fecha = $fecha; sinDetalle = ($th -le 0 -and $ta -gt 0); parcial = ($th -gt 0 -and $th -lt 0.9 * $ta); cargando = 0
            t = @(0..($nh - 1) | ForEach-Object { '{0:D2}:00' -f $_ })
            apps = @($top | ForEach-Object { $k = $_; $v = $hs[$k]
                [ordered]@{ app = $k; d = $tot[$k][0]; u = $tot[$k][1]; sd = @(0..($nh - 1) | ForEach-Object { $v[2 * $_] }); su = @(0..($nh - 1) | ForEach-Object { $v[2 * $_ + 1] }) } }) }
    }
    $porDia = @{}; $falta = New-Object Collections.ArrayList
    foreach ($f in $dias) {
        if ($f -eq $hoy) { Asegurar-Dia; $porDia[$f] = Resumir-Dia $Datos.dia }
        elseif ($Resumen.ContainsKey($f)) { $porDia[$f] = $Resumen[$f] }
        else { [void]$falta.Add($f) }
    }
    if ($falta.Count) { Pedir-Lectura 'resumen' $false ([string[]]$falta.ToArray()) }
    $tot = @{}
    foreach ($f in $dias) {
        $r = $porDia[$f]; if (-not $r -or $r.apps -isnot [hashtable]) { continue }
        foreach ($k in @($r.apps.Keys)) { $v = @($r.apps[$k]); $t = $tot[$k]; if (-not $t) { $t = @(0.0, 0.0); $tot[$k] = $t }; $t[0] += [double]$v[0]; $t[1] += [double]$v[1] }
    }
    $top = @($tot.Keys | Sort-Object { - ($tot[$_][0] + $tot[$_][1]) } | Select-Object -First 40)
    $serie = { param($k, $i) @($dias | ForEach-Object { $r = $porDia[$_]; if ($r -and $r.apps -is [hashtable] -and $null -ne $r.apps[$k]) { [double]@($r.apps[$k])[$i] } else { 0 } }) }
    return [ordered]@{ modo = 'dia'; t = $dias; cargando = $falta.Count
        apps = @($top | ForEach-Object { [ordered]@{ app = $_; d = $tot[$_][0]; u = $tot[$_][1]; sd = (& $serie $_ 0); su = (& $serie $_ 1) } }) }
}
function Protocolos-Por-App {
    # Para soporte: qué aplicaciones usan cada protocolo hoy (MB y conversaciones), las 6 mayores por protocolo.
    $t = @{}
    foreach ($x in $Datos.dia.conv.Values) {
        $p = [string]$x.p; if (-not $t[$p]) { $t[$p] = @{} }
        $mb = ([double]$x.u + [double]$x.d) / 1048576; $apps = @($x.apps); if (-not $apps.Count) { $apps = @('?') }
        foreach ($a in $apps) { if (-not $t[$p][$a]) { $t[$p][$a] = @{ mb = 0.0; conv = 0 } }; $t[$p][$a].mb += $mb / $apps.Count; $t[$p][$a].conv++ }
    }
    $o = [ordered]@{}
    foreach ($p in $t.Keys) { $o[$p] = @($t[$p].Keys | Sort-Object { - $t[$p][$_].mb } | Select-Object -First 6 | ForEach-Object { "$_ $([math]::Round($t[$p][$_].mb, 1)) MB · $($t[$p][$_].conv) conv" }) }
    return $o
}

Registrar-Modulo @{
    rutas = @{
        'GET /api/analisis' = { param($ctx, $q, $cuerpo)
            $E.cargando = 0; $r = Rango-Valido ([string]$q['rango']) $false
            switch ([string]$q['vista']) {
                'conversaciones' { $l = Lista-Conversaciones $r; Json $ctx (Con-Carga $l) }
                'extremos'       { $l = Lista-Extremos $r; Json $ctx (Con-Carga $l) }
                'grafica'        { if ([string]$q['rango'] -eq 'vivo' -or -not $q['rango']) { Json $ctx (Grafica-Apps) } else { Json $ctx (Grafica-Periodo $r) } }
                default          { $l = Lista-Protocolos $r; Json $ctx (Con-Carga $l) }
            }
        }
    }
    diagnostico = { [ordered]@{ analisisPorProtocolo = (Protocolos-Por-App) } }
}
