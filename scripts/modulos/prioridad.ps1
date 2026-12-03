# TetherLibre · módulo Prioridad del juego y dos redes: detecta el juego, frena a las demás apps según el ping (con el
# regulador del núcleo), enciende el Ahorro de datos del celular durante la partida y la anota en diagnostico\partidas.csv;
# con un Wi-Fi o cable además del celular, mide las dos redes y reparte el juego y las descargas. Sus ajustes los valida y
# guarda el núcleo; aquí se aplican.
function Red-Compartida { if ($Red2.activa) { return $Red2.juego } else { return 'celular' } }
function Puente-De([string]$red) { if ($red -eq 'wifi') { return $Prio.puenteWifi } else { return $Prio.puente } }
function Capacidad-Red([string]$red) {
    if ($red -ne 'wifi') { return $Ajustes.capacidad }
    # La del Wi-Fi: la mayor entre la de esta sesión y la guardada (recién arrancado el motor casi no hay tráfico visto).
    $g = $Ajustes.capacidadWifi; $x = $Red2.capWifi
    return @{ d = [math]::Max([double]$g.d, [double]$x.d); u = [math]::Max([double]$g.u, [double]$x.u) }
}
function Aplicar-Tope {
    # Juego y descargas por redes distintas: durante la partida las descargas por el Wi-Fi tienen tope (menos carga para el PC).
    $w = $Prio.puenteWifi; if (-not $w) { return }
    if ($Prio.activoDesde -and $Prio.redReg -eq 'wifi') { return }
    $tasa = 0
    if ($Prio.partidaDesde -and $Red2.activa -and [double]$Ajustes.topeDescargas -gt 0 -and ($Red2.masivo -eq 'wifi' -or $Red2.descarga -eq 'wifi')) { $tasa = [double]$Ajustes.topeDescargas * 125000 }
    $w.Bajada.Tasa = [long]$tasa; $w.Subida.Tasa = 0
}

function Proceso-AlFrente {
    if (-not (Cargar-Puente)) { return '' }
    try { $id = [TetherLibre.Ventana]::ProcesoActivo(); if ($id -gt 0) { return (Get-Process -Id $id -ErrorAction Stop).ProcessName + '.exe' } } catch { }
    return ''
}
function Detectar-Juego {
    # Un juego es: uno de la lista conocida, uno que el usuario marcó, o el programa que está al frente con tráfico UDP hacia
    # internet (así juegan casi todos los juegos en línea), salvo navegadores, llamadas y programas de Windows.
    $fg = Proceso-AlFrente
    $marcados = @($Ajustes.juegos)
    foreach ($c in @($E.snap)) {
        $a = [string]$c.app
        if (-not $a -or [string]$c.red -ne 'udp' -or @('53', '123', '443', '1900', '3478', '5353') -contains [string]$c.puerto) { continue }
        if (-not (Destino-Valido ([string]$c.ip))) { continue }
        $conocido = $ProcesosJuego.ContainsKey($a) -or $marcados -contains $a
        $alFrente = $fg -and $a -eq $fg -and $NoJuegos -notcontains $a.ToLower() -and -not (Protegido ($a -replace '\.exe$', ''))
        if ($conocido -or $alFrente) {
            return @{ app = $a; ip = [string]$c.ip; nombre = $(if ($ProcesosJuego[$a]) { $ProcesosJuego[$a] } else { $a -replace '\.exe$', '' }) }
        }
    }
    return $null
}
function Capacidad-Medida {
    # Mayor velocidad sostenida (3 s) que se ha visto con los datos del celular; se recuerda entre sesiones. Solo cuenta con
    # 30 s de conexión y tráfico de verdad (2 Mb/s de bajada o 500 kb/s de subida): recién conectado casi no hay tráfico y
    # tomarlo como la velocidad de la línea deja a las demás apps sin red.
    $serie = if ($Red2.iface) { @($E.serieSal | ForEach-Object { $_.celular }) } else { @($E.serie) }
    if ($Proc.modo -ne 'celular' -or $S.fase -ne 'conectado' -or -not $S.desde -or ((Get-Date) - $S.desde).TotalSeconds -lt 30 -or $serie.Count -lt 3) { return }
    $n = $serie.Count; $u = 0.0; $d = 0.0
    for ($i = $n - 3; $i -lt $n; $i++) { $u += [double]$serie[$i].u; $d += [double]$serie[$i].d }
    $u /= 3; $d /= 3
    if ($d -lt 250000) { $d = 0 }; if ($u -lt 62500) { $u = 0 }
    $c = $Ajustes.capacidad
    if ($d -gt [double]$c.d -or $u -gt [double]$c.u) {
        $Ajustes.capacidad = @{ d = [math]::Round([math]::Max([double]$c.d, $d)); u = [math]::Round([math]::Max([double]$c.u, $u)) }
        if (-not $Prio.capGuardada -or ((Get-Date) - $Prio.capGuardada).TotalMinutes -ge 5) { $Prio.capGuardada = Get-Date; Guardar-Ajustes }
    }
}
function Pisos {
    # Lo mínimo que siempre les queda a las demás apps: 1 Mb/s de bajada y 512 kb/s de subida, o el 10 % de la línea.
    $c = Capacidad-Red $Prio.redReg
    return @{ d = [math]::Max(125000, 0.1 * [double]$c.d); u = [math]::Max(64000, 0.1 * [double]$c.u) }
}
function Muestras-Prio([int]$segundos) {
    $r = if ($Red2.activa) { @{ muestras = $Red2.muestras[$Red2.juego] } } elseif ($Pings) { $Pings['prioridad'] } else { $null }; if (-not $r) { return @() }
    return @($r.muestras.ToArray() | Where-Object { $_.v -ge 0 -and ([DateTime]::Now - $_.t).TotalSeconds -le $segundos } | ForEach-Object { [double]$_.v })
}
function Top-Apps {
    # Quién usa la red ahora: promedio de los últimos 5 s por programa.
    $tabla = @{}; $segundos = 0.0
    $n = $E.serieApps.Count
    for ($i = [math]::Max(0, $n - 5); $i -lt $n; $i++) {
        $x = $E.serieApps[$i]; $segundos += [double]$x.dt
        foreach ($k in @($x.a.Keys)) { $v = $tabla[$k]; if (-not $v) { $v = @(0.0, 0.0); $tabla[$k] = $v }; $v[0] += [double]$x.a[$k][0]; $v[1] += [double]$x.a[$k][1] }
    }
    if ($segundos -le 0) { return @() }
    return @($tabla.Keys | ForEach-Object { [ordered]@{ app = $_; d = [math]::Round($tabla[$_][0] / $segundos); u = [math]::Round($tabla[$_][1] / $segundos) } } |
        Where-Object { $_.d + $_.u -ge 1024 } | Sort-Object { - ($_.d + $_.u) } | Select-Object -First 5)
}
function Texto-Vel([double]$b) { if ($b -ge 125000) { return "$([math]::Round($b * 8 / 1e6, 1)) Mb/s" }; return "$([math]::Round($b * 8 / 1e3)) kb/s" }
function Activar-Prioridad {
    $Prio.activoDesde = Get-Date; $Prio.recortes = 0; $Prio.base = $null; $Prio.cambioT = Get-Date; $Prio.cuentaT = $null; $Prio.redReg = Red-Compartida
    $m = $Ajustes.prioManual
    if ($m.d -gt 0 -or $m.u -gt 0) {
        $Prio.limD = $(if ($m.d -gt 0) { [double]$m.d * 125000 } else { 0 }); $Prio.limU = $(if ($m.u -gt 0) { [double]$m.u * 125000 } else { 0 })
    } else {
        $c = Capacidad-Red $Prio.redReg; $pz = Pisos
        $Prio.limD = [math]::Max($pz.d, $(if ([double]$c.d -gt 0) { 0.5 * [double]$c.d } else { 1500000 }))
        $Prio.limU = [math]::Max($pz.u, $(if ([double]$c.u -gt 0) { 0.5 * [double]$c.u } else { 300000 }))
    }
    if (-not $Red2.activa) { Ping-Prioridad }
    if ($Prio.redReg -eq 'celular' -and $Ajustes.prioAhorro -and -not $Prio.ahorroFalla) { try { Poner-Ahorro $true } catch { $Prio.ahorro = "no se pudo encender: $($_.Exception.Message)" } }
    $quien = if ($Prio.juego) { $Prio.nombre } else { 'el modo juego' }
    Evento 'info' "Prioridad para $quien`: las demás apps quedan con $(if ($Prio.limD) { Texto-Vel $Prio.limD } else { 'bajada libre' }) de bajada y $(if ($Prio.limU) { Texto-Vel $Prio.limU } else { 'subida libre' }) de subida"
}
function Desactivar-Prioridad {
    if (-not $Prio.activoDesde) { return }
    $dur = [math]::Round(((Get-Date) - $Prio.activoDesde).TotalMinutes)
    $Prio.activoDesde = $null; $Prio.limD = 0; $Prio.limU = 0
    foreach ($k in @('puente', 'puenteWifi')) { if ($Prio[$k]) { $Prio[$k].Bajada.Tasa = 0; $Prio[$k].Subida.Tasa = 0 } }
    try { Poner-Ahorro $false } catch { }
    Evento 'info' "Prioridad del juego terminada ($dur min, $([int]$Prio.recortes) ajustes por ping alto)"
}
function Ping-Prioridad {
    # Ping cada 2 s desde el celular (pasa por la misma antena): al servidor de la partida o, si no responde, a 1.1.1.1.
    $r = $Pings['prioridad']
    # Si terminó (10 min) o nadie respondió, se vuelve a lanzar después de que Avanzar-Pings la cierre, y sin insistir cada segundo.
    if ($r -and (-not $r.listo -or $r.ps -or ($r.fin -and ((Get-Date) - $r.fin).TotalSeconds -lt $(if ($r.medido) { 1 } else { 30 })))) { return }
    Iniciar-Ping 'prioridad' @(@($Prio.ipJuego) + @('1.1.1.1', '8.8.8.8') | Where-Object { $_ }) $null $true
}
function Ajustar-Limite {
    # Si la red compartida cambió (por caída), se suelta el regulador anterior y se empieza a contar en el nuevo.
    $red = Red-Compartida
    if ($red -ne $Prio.redReg) { $ant = Puente-De $Prio.redReg; if ($ant) { $ant.Bajada.Tasa = 0; $ant.Subida.Tasa = 0 }; $Prio.redReg = $red; $Prio.cuentaT = $null; $Prio.base = $null }
    $p = Puente-De $red
    if (-not $p) { return }
    $ahora = Get-Date
    # Lo que usaron las demás apps desde la última vuelta.
    if ($Prio.cuentaT) {
        $dt = [math]::Max(0.2, ($ahora - $Prio.cuentaT).TotalSeconds)
        $Prio.usoD = ($p.Bajados - $Prio.cuentaD) / $dt; $Prio.usoU = ($p.Subidos - $Prio.cuentaU) / $dt
    }
    $Prio.cuentaT = $ahora; $Prio.cuentaD = $p.Bajados; $Prio.cuentaU = $p.Subidos
    $m = $Ajustes.prioManual
    if (-not ($m.d -gt 0 -or $m.u -gt 0)) {
        # Ping normal: el percentil 10 de los últimos 2 minutos (un valor suelto muy bajo no lo fija).
        $v = @(Muestras-Prio 120)
        if ($v.Count -ge 5) { $o = @($v | Sort-Object); $Prio.base = $o[[int][math]::Floor(0.1 * ($o.Count - 1))] }
        $ult = @($v | Select-Object -Last 3)
        if ($null -ne $Prio.base -and $ult.Count -ge 2) {
            $orden = @($ult | Sort-Object); $act = $orden[[int][math]::Floor($orden.Count / 2)]
            $Prio.actual = $act
            $c = Capacidad-Red $red
            $topeD = $(if ([double]$c.d -gt 0) { 0.9 * [double]$c.d } else { 12500000 }); $topeU = $(if ([double]$c.u -gt 0) { 0.9 * [double]$c.u } else { 2500000 })
            $pz = Pisos; $pisoD = $pz.d; $pisoU = $pz.u
            if ($act -gt $Prio.base + [math]::Max(30, 0.5 * $Prio.base) -and ($ahora - $Prio.cambioT).TotalSeconds -ge 4) {
                # Ping alto: se frena la dirección que las demás apps están usando de verdad.
                $antes = "$(Texto-Vel $Prio.limD)/$(Texto-Vel $Prio.limU)"; $hubo = $false
                if ($Prio.usoD -gt 0.5 * $Prio.limD -and $Prio.limD -gt $pisoD) { $Prio.limD = [math]::Max($pisoD, 0.6 * $Prio.limD); $hubo = $true }
                if ($Prio.usoU -gt 0.5 * $Prio.limU -and $Prio.limU -gt $pisoU) { $Prio.limU = [math]::Max($pisoU, 0.6 * $Prio.limU); $hubo = $true }
                if ($hubo) {
                    $Prio.recortes = [int]$Prio.recortes + 1; $Prio.cambioT = $ahora
                    $top = @(Top-Apps | Where-Object { $_.app -ne $Prio.juego } | Select-Object -First 2 | ForEach-Object { "$($_.app) ($(Texto-Vel ($_.d + $_.u)))" })
                    Evento 'info' "Ping de $([math]::Round($act)) ms (normal $([math]::Round($Prio.base)) ms): las demás apps bajan de $antes a $(Texto-Vel $Prio.limD)/$(Texto-Vel $Prio.limU)$(if ($top.Count) { '. Usando la red: ' + ($top -join ', ') })"
                }
            } elseif ($act -le $Prio.base + [math]::Max(15, 0.25 * $Prio.base) -and ($ahora - $Prio.cambioT).TotalSeconds -ge 6) {
                # Ping estable y el límite está frenando de verdad: se suelta un poco.
                if ($Prio.usoD -gt 0.85 * $Prio.limD -and $Prio.limD -lt $topeD) { $Prio.limD = [math]::Min($topeD, 1.1 * $Prio.limD); $Prio.cambioT = $ahora }
                if ($Prio.usoU -gt 0.85 * $Prio.limU -and $Prio.limU -lt $topeU) { $Prio.limU = [math]::Min($topeU, 1.1 * $Prio.limU); $Prio.cambioT = $ahora }
            }
        }
    }
    # En partida, las descargas por el Wi-Fi nunca pasan del tope de Ajustes (carga del PC), aunque el ping lo permita.
    if ($red -eq 'wifi' -and $Prio.partidaDesde -and [double]$Ajustes.topeDescargas -gt 0) { $tp = [double]$Ajustes.topeDescargas * 125000; if ($Prio.limD -le 0 -or $Prio.limD -gt $tp) { $Prio.limD = $tp } }
    $p.Bajada.Tasa = [long]$Prio.limD; $p.Subida.Tasa = [long]$Prio.limU
}
function Poner-Ahorro([bool]$encender) {
    # Ahorro de datos de Android: frena las descargas en segundo plano de las apps del celular (Play Store, copias de
    # seguridad) mientras dura la partida. Solo se apaga si lo encendió TetherLibre.
    if ($encender) {
        if ($S.fase -ne 'conectado' -or -not $S.prefijo.Count) { return }
        $r = Adb @('shell', 'cmd netpolicy get restrict-background') 5000
        if ($r.codigo -ne 0 -or $r.texto -notmatch '(?i)\b(enabled|disabled)\b') { $Prio.ahorro = 'este celular no lo permite por el cable'; return }
        if ($r.texto -match '(?i)\benabled\b') { $Prio.ahorro = 'ya estaba encendido en el celular'; return }
        $r = Adb @('shell', 'cmd netpolicy set restrict-background true') 5000
        if ($r.codigo -ne 0) { $Prio.ahorro = "no se pudo encender: $($r.texto.Trim())"; return }
        $Prio.ahorroPuesto = $true; $Prio.ahorroT = Get-Date; $Prio.ahorro = 'encendido (comprobando la conexión)'
        Escribir-Texto $ArchAhorro ([string]$S.serial)
        # Se comprueba que el PC sigue teniendo internet por el celular; si no, se apaga y no se vuelve a usar en esta sesión.
        $Prio.prueba = Iniciar-Hilo ${function:Prueba-Internet} @($Prio)
    } elseif ($Prio.ahorroPuesto) {
        $Prio.ahorroPuesto = $false
        $r = Adb @('shell', 'cmd netpolicy set restrict-background false') 5000
        if ($r.codigo -eq 0) { Escribir-Texto $ArchAhorro ''; $Prio.ahorro = 'apagado' } else { $Prio.ahorro = 'no se pudo apagar: se apaga al volver a conectar' }
    }
}
function Prueba-Internet {
    param($Prio)
    $Prio.pruebaOk = $null
    try {
        Start-Sleep -Seconds 3
        $q = [Net.HttpWebRequest]::Create('https://www.gstatic.com/generate_204'); $q.Timeout = 8000; $q.ReadWriteTimeout = 8000
        $resp = $q.GetResponse(); $Prio.pruebaOk = ([int]$resp.StatusCode -eq 204); $resp.Close()
    } catch { $Prio.pruebaOk = $false; $Prio.pruebaError = $_.Exception.Message }
}
function Empezar-Partida {
    $Prio.partidaDesde = Get-Date; $Prio.partidaJuego = $(if ($Prio.juego) { $Prio.nombre } else { 'Modo juego' }); $Prio.pp.Clear(); $Prio.regT = $null
    $Prio.partidaPrio = [bool]($Prio.puente -and $Ajustes.prioridad)
    $Prio.partidaRed = if ($Red2.activa) { $Red2.juego } else { 'celular' }; $Prio.partidaMedida = if ($Red2.activa) { 'http' } else { 'icmp' }
}
function Terminar-Partida {
    if (-not $Prio.partidaDesde) { return }
    $Prio.ahorroIntento = $false
    if ($Prio.ahorroPuesto -and -not $Prio.activoDesde) { try { Poner-Ahorro $false } catch { } }
    Parar-Ping 'prioridad'
    # Resumen de la partida para comparar con y sin prioridad (también queda en diagnostico\partidas-resumen.csv).
    $min = [math]::Round(((Get-Date) - $Prio.partidaDesde).TotalMinutes, 1)
    $v = @($Prio.pp.ToArray()); $ok = @($v | Where-Object { $_ -ge 0 } | Sort-Object)
    if ($ok.Count -ge 5) {
        $med = $ok[[int][math]::Floor(($ok.Count - 1) / 2)]; $p95 = $ok[[int][math]::Floor(0.95 * ($ok.Count - 1))]
        $sig = @($v | Where-Object { $_ -ge 0 }); $d = 0.0; for ($k = 1; $k -lt $sig.Count; $k++) { $d += [math]::Abs($sig[$k] - $sig[$k - 1]) }
        $jit = [math]::Round($d / [math]::Max(1, $sig.Count - 1), 1); $per = [math]::Round(100 * ($v.Count - $ok.Count) / $v.Count, 1)
        $picos = @($ok | Where-Object { $_ -ge $med + 30 }).Count
        $txt = "Partida de $($Prio.partidaJuego) ($min min, $(if ($Prio.partidaRed -eq 'wifi') { "juego por $($Red2.tipo) $($Red2.red)" } elseif ($Prio.partidaRed -eq 'celular' -and $Prio.partidaMedida -eq 'http') { 'juego por el celular y lo demás por la otra red' } else { "prioridad $(if ($Prio.partidaPrio) { 'activa' } else { 'apagada' })" })): ping mediana $([math]::Round($med)) ms, 95 % por debajo de $([math]::Round($p95)) ms, jitter $jit ms, pérdida $per %, $picos $(if ($picos -eq 1) { 'pico' } else { 'picos' })"
        Evento 'info' $txt
        try {
            $cab = "fin;juego;minutos;prioridad;muestras;mediana_ms;p95_ms;jitter_ms;perdida_pct;picos;ajustes;red_juego;medida"
            if ((Test-Path $ArchResumenPartidas) -and ([IO.File]::ReadAllLines($ArchResumenPartidas) | Select-Object -First 1).TrimStart([char]0xFEFF) -ne $cab) { Move-Item -LiteralPath $ArchResumenPartidas -Destination (Join-Path $DirDiag 'partidas-resumen-anterior.csv') -Force }
            if (-not (Test-Path $ArchResumenPartidas)) { [IO.File]::WriteAllText($ArchResumenPartidas, "$cab`r`n", (New-Object Text.UTF8Encoding $true)) }
            [IO.File]::AppendAllText($ArchResumenPartidas, "$((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'));$($Prio.partidaJuego);$min;$(if ($Prio.partidaPrio) { 'si' } else { 'no' });$($v.Count);$([math]::Round($med));$([math]::Round($p95));$jit;$per;$picos;$([int]$Prio.recortes);$($Prio.partidaRed);$($Prio.partidaMedida)`r`n")
        } catch { }
    }
    $Prio.partidaDesde = $null; $Prio.partidaJuego = $null; $Prio.pp.Clear()
}
function Anotar-Partida {
    # Cada 2 s una fila en diagnostico\partidas.csv: ping, límites, uso de las demás apps, total y quién más usa la red.
    $ahora = Get-Date
    if ($Prio.regT -and ($ahora - $Prio.regT).TotalSeconds -lt 2) { return }
    $Prio.regT = $ahora
    $r = if ($Red2.activa) { @{ muestras = $Red2.muestras[$Red2.juego] } } elseif ($Pings) { $Pings['prioridad'] } else { $null }
    $ventana = if ($Red2.activa) { 3.5 } else { 2.5 }
    $ping = ''
    if ($r -and $r.muestras) {
        $ult = @($r.muestras.ToArray() | Where-Object { ($ahora - $_.t).TotalSeconds -le $ventana } | Select-Object -Last 1)
        if ($ult.Count -and -not [object]::ReferenceEquals($ult[0], $Prio.ultMuestra)) { $Prio.ultMuestra = $ult[0]; $ping = [math]::Round([double]$ult[0].v, 1); [void]$Prio.pp.Add([double]$ult[0].v) }
    }
    $tot = if ($E.serie.Count) { $E.serie[$E.serie.Count - 1] } else { @{ d = 0; u = 0 } }
    $kb = { param($b) [math]::Round([double]$b * 8 / 1000) }
    $top = @(Top-Apps | Where-Object { $_.app -ne $Prio.juego } | Select-Object -First 1)
    $conPrio = [bool]$Prio.activoDesde
    $fila = @($ahora.ToString('HH:mm:ss'), $Prio.partidaJuego, $(if ($conPrio) { 'si' } else { 'no' }), $(if ($ping -eq -1) { 'perdido' } else { $ping }), $(if ($null -ne $Prio.base) { [math]::Round($Prio.base) } else { '' }),
        $(if ($conPrio) { & $kb $Prio.limD } else { '' }), $(if ($conPrio) { & $kb $Prio.limU } else { '' }), $(if ($conPrio) { & $kb $Prio.usoD } else { '' }), $(if ($conPrio) { & $kb $Prio.usoU } else { '' }),
        (& $kb $tot.d), (& $kb $tot.u), $(if ($top.Count) { "$($top[0].app) $(& $kb ($top[0].d + $top[0].u)) kb/s" } else { '' }), [string]$Prio.ahorro,
        $(if ($Red2.activa) { $Red2.juego } else { 'celular' }), $(if ($Red2.activa) { $Red2.masivo } else { 'celular' }), $(if ($Red2.activa) { 'http' } else { 'icmp' })) -join ';'
    try {
        if ((Test-Path $ArchPartidas) -and (Get-Item $ArchPartidas).Length -gt 3MB) { Move-Item -LiteralPath $ArchPartidas -Destination (Join-Path $DirDiag 'partidas-anterior.csv') -Force }
        $cab = "hora;juego;prioridad;ping_ms;normal_ms;limite_bajada_kbps;limite_subida_kbps;demas_bajada_kbps;demas_subida_kbps;total_bajada_kbps;total_subida_kbps;mas_uso;ahorro_celular;red_juego;red_demas;medida"
        # Si el archivo es de una versión con otras columnas, se aparta y se empieza uno nuevo.
        if ((Test-Path $ArchPartidas) -and -not $Prio.cabOk) { if (([IO.File]::ReadAllLines($ArchPartidas) | Select-Object -First 1).TrimStart([char]0xFEFF) -ne $cab) { Move-Item -LiteralPath $ArchPartidas -Destination (Join-Path $DirDiag 'partidas-anterior.csv') -Force } }
        $Prio.cabOk = $true
        if (-not (Test-Path $ArchPartidas)) { [IO.File]::WriteAllText($ArchPartidas, "$cab`r`n", (New-Object Text.UTF8Encoding $true)) }
        [IO.File]::AppendAllText($ArchPartidas, "$($ahora.ToString('yyyy-MM-dd')) $fila`r`n")
    } catch { }
}
function Revisar-Prioridad {
    Capacidad-Medida
    $ahora = Get-Date
    if ($S.fase -ne 'conectado' -or $Proc.modo -ne 'celular') {
        # Si el canal se cae justo después de encender el Ahorro de datos, no se vuelve a usar en esta sesión.
        if ($Prio.ahorroPuesto -and $Prio.ahorroT -and ($ahora - $Prio.ahorroT).TotalSeconds -lt 15 -and -not $Prio.ahorroFalla) {
            $Prio.ahorroFalla = $true; $Prio.ahorro = 'apagado: el canal se cortó al encenderlo'
            Evento 'aviso' 'El canal con el celular se cortó justo después de encender el Ahorro de datos: no se usará en esta sesión'
        }
        $Prio.juego = $null; $Prio.nombre = $null; $Prio.ipJuego = $null; Desactivar-Prioridad; Terminar-Partida; return
    }
    # El juego se busca aunque la prioridad esté apagada: así la partida queda registrada y se puede comparar.
    $j = Detectar-Juego
    if ($j) {
        if ($Prio.juego -ne $j.app) { $Prio.juego = $j.app; $Prio.nombre = $j.nombre; $Prio.ipJuego = $j.ip; Terminar-Partida }
        $Prio.visto = $ahora
    } elseif ($Prio.juego -and ($ahora - $Prio.visto).TotalSeconds -gt 20) { $Prio.juego = $null; $Prio.nombre = $null; $Prio.ipJuego = $null }
    if (-not ($Prio.juego -or $E.modoJuego)) { Desactivar-Prioridad; Terminar-Partida; return }
    if (-not $Prio.partidaDesde) { Empezar-Partida }
    # Con dos redes el ping se mide en cada salida (Revisar-Redes); con una sola, desde el celular.
    if (-not $Red2.activa) { Ping-Prioridad } elseif ($Pings -and $Pings['prioridad']) { Parar-Ping 'prioridad' }
    if ($Prio.prueba -and $Prio.prueba.asinc.IsCompleted) {
        Liberar-Hilo $Prio.prueba; $Prio.prueba = $null
        if ($Prio.pruebaOk) { $Prio.ahorro = 'encendido' }
        elseif ($Prio.ahorroPuesto) {
            Poner-Ahorro $false; $Prio.ahorroFalla = $true; $Prio.ahorro = 'apagado: cortaba la conexión del PC'
            Evento 'aviso' "El Ahorro de datos del celular cortó la conexión del PC ($($Prio.pruebaError)); se apagó y no se usará en esta sesión"
        }
    }
    # Comparten red si no hay dos redes, o si las demás apps o los torrents van por la misma red del juego.
    $separada = $Red2.activa -and $Red2.juego -ne $Red2.masivo -and $Red2.juego -ne $Red2.descarga
    if ((Puente-De (Red-Compartida)) -and $Ajustes.prioridad -and -not $separada) {
        if (-not $Prio.activoDesde) { Activar-Prioridad; $Prio.partidaPrio = $true }
        Ajustar-Limite
    } else {
        # Redes separadas: nada comparte la cola del juego y no hace falta frenar. Si el juego va por el celular, el Ahorro de
        # datos frena las descargas en segundo plano del propio celular.
        Desactivar-Prioridad
        $quiere = $separada -and $Red2.juego -eq 'celular' -and $Ajustes.prioAhorro -and -not $Prio.ahorroFalla
        if ($quiere -and -not $Prio.ahorroPuesto -and -not $Prio.ahorroIntento) { $Prio.ahorroIntento = $true; try { Poner-Ahorro $true } catch { } }
        elseif (-not $quiere -and $Prio.ahorroPuesto) { try { Poner-Ahorro $false } catch { } }
    }
    Aplicar-Tope
    Anotar-Partida
    $Prio.fallo = ''
}
function Estado-Prioridad {
    $p = $Prio.puente; $pp = if ($Pings) { $Pings['prioridad'] } else { $null }
    # Con dos redes, la serie es el retardo de la red del juego; con una, el ping desde el celular.
    $fuente = if ($Red2.activa) { , $Red2.muestras[$Red2.juego] } elseif ($pp) { , $pp.muestras } else { $null }   # la coma evita que PowerShell desarme la lista
    return [ordered]@{
        disponible = [bool]$p; encendida = [bool]$Ajustes.prioridad; activa = [bool]$Prio.activoDesde; error = "$($Prio.error)$($Prio.fallo)"
        juego = $Prio.nombre; app = $Prio.juego; ip = $Prio.ipJuego; porModo = [bool]($E.modoJuego -and -not $Prio.juego)
        desde = $(if ($Prio.activoDesde) { $Prio.activoDesde.ToString('yyyy-MM-ddTHH:mm:ss') } else { $null })
        manual = [bool]($Ajustes.prioManual.d -gt 0 -or $Ajustes.prioManual.u -gt 0); limD = [math]::Round([double]$Prio.limD); limU = [math]::Round([double]$Prio.limU)
        usoD = [math]::Round([double]$Prio.usoD); usoU = [math]::Round([double]$Prio.usoU); conexiones = $(if ($p) { $p.Abiertas } else { 0 })
        base = $Prio.base; actual = $Prio.actual; recortes = [int]$Prio.recortes; ahorro = [string]$Prio.ahorro
        serie = @($(if ($fuente) { $fuente.ToArray() | Select-Object -Skip 1 | Where-Object { ([DateTime]::Now - $_.t).TotalSeconds -le 120 } | ForEach-Object { [math]::Round([double]$_.v, 1) } }))
        medido = $(if ($Red2.activa) { "retardo HTTP por $(Nombre-Red $Red2.juego)" } elseif ($pp) { [string]$pp.medido } else { '' }); capacidad = $Ajustes.capacidad; top = @(Top-Apps)
        partida = $(if ($Prio.partidaDesde) { [ordered]@{ juego = $Prio.partidaJuego; desde = $Prio.partidaDesde.ToString('yyyy-MM-ddTHH:mm:ss'); muestras = $Prio.pp.Count } } else { $null })
    }
}

# Corre en un hilo: cada 3 s, retardo HTTP (cp.cloudflare.com/generate_204, menos de 1 KB) por cada salida con la prueba de
# sing-box. Mide igual las dos redes, incluido el camino real del celular (cable USB y canal).
function Medidor-Redes {
    param($Red2, $Hilos, [int]$puerto, [string]$secreto)
    $url = [uri]::EscapeDataString('http://cp.cloudflare.com/generate_204')
    while (-not $Hilos.parar -and $Red2.medir) {
        $t0 = [DateTime]::Now
        foreach ($par in @(@('celular', 'celular-directo'), @('wifi', 'wifi'))) {
            if ($par[0] -eq 'wifi' -and -not $Red2.iface) { continue }
            $v = -1
            try {
                $q = [Net.HttpWebRequest]::Create("http://127.0.0.1:$puerto/proxies/$($par[1])/delay?timeout=2000&url=$url")
                $q.Proxy = $null; $q.Timeout = 3500; $q.ReadWriteTimeout = 3500; $q.Headers.Add('Authorization', "Bearer $secreto")
                $resp = $q.GetResponse(); $sr = New-Object IO.StreamReader($resp.GetResponseStream()); $txt = $sr.ReadToEnd(); $resp.Close()
                if ($txt -match '"delay"\s*:\s*(\d+)') { $v = [double]$Matches[1]; if ($v -le 0) { $v = -1 } }
            } catch { }
            $l = $Red2.muestras[$par[0]]; [void]$l.Add(@{ t = [DateTime]::Now; v = $v }); while ($l.Count -gt 60) { $l.RemoveAt(0) }
        }
        $periodo = if ($Red2.rapido) { 1500 } else { 3000 }
        $resto = $periodo - ([DateTime]::Now - $t0).TotalMilliseconds; if ($resto -gt 0) { Start-Sleep -Milliseconds ([int]$resto) }
    }
}
function Metricas-Enlace([string]$k) {
    # Último minuto: mediana, p95, jitter (diferencia media entre muestras seguidas), pérdida y puntaje (menor es mejor).
    $l = @($Red2.muestras[$k].ToArray() | Where-Object { ((Get-Date) - $_.t).TotalSeconds -le 60 })
    if ($l.Count -lt 3) { return $null }
    $v = @($l | ForEach-Object { [double]$_.v }); $ok = @($v | Where-Object { $_ -ge 0 })
    $ult = @($v | Select-Object -Last 3); $caida = @($ult | Where-Object { $_ -ge 0 }).Count -eq 0
    $o = [ordered]@{ n = $v.Count; mediana = $null; p95 = $null; jitter = $null; perdida = [math]::Round(100 * ($v.Count - $ok.Count) / $v.Count, 1); puntaje = 1e6; caida = $caida }
    if ($ok.Count) {
        $orden = @($ok | Sort-Object)
        $o.mediana = $orden[[int][math]::Floor(($orden.Count - 1) / 2)]; $o.p95 = $orden[[int][math]::Floor(0.95 * ($orden.Count - 1))]
        $d = 0.0; for ($k2 = 1; $k2 -lt $ok.Count; $k2++) { $d += [math]::Abs($ok[$k2] - $ok[$k2 - 1]) }
        $o.jitter = [math]::Round($d / [math]::Max(1, $ok.Count - 1), 1)
        $o.puntaje = [math]::Round($o.p95 + 2 * $o.jitter + 25 * $o.perdida, 1)
    }
    return $o
}
function Nombre-Red([string]$k) { if ($k -eq 'wifi') { return "$($Red2.tipo) $($Red2.red)".Trim() } else { return 'el celular' } }
function Limite-Alcanzado {
    $l = $E.limite; if (-not $l) { return $false }
    return (([double]$l.topeDia -gt 0 -and [double]$l.dia -ge [double]$l.topeDia) -or ([double]$l.topeMes -gt 0 -and [double]$l.mes -ge [double]$l.topeMes))
}
function Poner-Selector([string]$sel, [string]$tag) {
    if ($Red2.aplicado[$sel] -eq $tag) { return }
    $req = [Net.HttpWebRequest]::Create("http://127.0.0.1:$PuertoApi/proxies/$sel")
    $req.Method = 'PUT'; $req.Proxy = $null; $req.Timeout = 1500; $req.ContentType = 'application/json'
    $req.Headers.Add('Authorization', "Bearer $($Ses.api)")
    $b = [Text.Encoding]::UTF8.GetBytes("{`"name`":`"$tag`"}"); $req.ContentLength = $b.Length
    $st = $req.GetRequestStream(); $st.Write($b, 0, $b.Length); $st.Close()
    $req.GetResponse().Close()
    $Red2.aplicado[$sel] = $tag
    if ($sel -ne 'juego') { Mover-Conexiones $sel $tag }
}
function Mover-Conexiones([string]$sel, [string]$tag) {
    # Un cambio de red no mueve las conexiones ya abiertas: las de descargas que siguen por la red anterior se cortan y el
    # programa las vuelve a abrir por la nueva. Las de los juegos nunca se tocan.
    try { $x = (Clash 'GET' '/connections') | ConvertFrom-Json } catch { return }
    $n = 0
    foreach ($c in @($x.connections)) {
        $ch = @($c.chains)
        if ($ch -notcontains $sel -or [string]$ch[0] -eq $tag) { continue }
        $app = if ($c.metadata.processPath) { Split-Path -Leaf ([string]$c.metadata.processPath) } else { '' }
        if ($app -and ($ProcesosJuego.ContainsKey($app) -or @($Ajustes.juegos) -contains $app)) { continue }
        try { [void](Clash 'DELETE' "/connections/$($c.id)"); $n++ } catch { }
    }
    if ($n) { Evento 'info' "$n $(if ($n -eq 1) { 'conexión' } else { 'conexiones' }) de $(if ($sel -eq 'descarga') { 'torrents' } else { 'las demás apps' }) se reabren por $(Nombre-Red $(if ($tag -like 'wifi*') { 'wifi' } else { 'celular' }))" }
}
function Revisar-Redes {
    $cel = $S.fase -eq 'conectado' -and $Proc.modo -eq 'celular'
    $ahora = Get-Date
    if ($Red2.hilo -and $Red2.hilo.asinc.IsCompleted) { Liberar-Hilo $Red2.hilo; $Red2.hilo = $null }
    # Si aparece (o cambia) el Wi-Fi o cable mientras se usa el celular, se rehace la conexión, pero nunca en plena partida.
    if ($cel -and $Ajustes.dosRedes -and -not $Prio.partidaDesde -and ($ahora - $Red2.reconfT).TotalMinutes -ge 5) {
        $alt = Red-Alterna
        if ($alt -and $alt.nombre -ne $Red2.iface) { $Red2.reconfT = $ahora; Evento 'info' "Segunda red disponible: $($alt.tipo) $($alt.red). Se reparten las redes."; Reaplicar; return }
    }
    if (-not ($cel -and $Red2.iface)) { $Red2.medir = $false; $Red2.activa = $false; return }
    if (-not $Red2.hilo) { $Red2.medir = $true; $Red2.hilo = Iniciar-Hilo ${function:Medidor-Redes} @($Red2, $Hilos, $PuertoApi, $Ses.api) }
    # Ancho de banda que se ha visto en la segunda red en esta sesión (sus contadores, sin pruebas que gasten datos).
    $x = @($Redes.lista | Where-Object { $_.nombre -eq $Red2.iface }) | Select-Object -First 1
    if ($x) {
        $Red2.capWifi = @{ d = [math]::Max([double]$Red2.capWifi.d, [double]$x.bajada); u = [math]::Max([double]$Red2.capWifi.u, [double]$x.subida) }
        $g = $Ajustes.capacidadWifi
        if (([double]$x.bajada -ge 250000 -and [double]$x.bajada -gt [double]$g.d) -or ([double]$x.subida -ge 62500 -and [double]$x.subida -gt [double]$g.u)) {
            $Ajustes.capacidadWifi = @{ d = [math]::Round([math]::Max([double]$g.d, $(if ([double]$x.bajada -ge 250000) { [double]$x.bajada } else { 0 }))); u = [math]::Round([math]::Max([double]$g.u, $(if ([double]$x.subida -ge 62500) { [double]$x.subida } else { 0 }))) }
            if (-not $Red2.capGuardada -or ($ahora - $Red2.capGuardada).TotalMinutes -ge 5) { $Red2.capGuardada = $ahora; Guardar-Ajustes }
        }
    }
    if (($ahora - $Red2.evalT).TotalSeconds -lt 5) { return }
    $Red2.evalT = $ahora
    $m = @{ celular = (Metricas-Enlace 'celular'); wifi = (Metricas-Enlace 'wifi') }
    $Red2.metricas = $m
    if (-not $m.celular -or -not $m.wifi) { return }
    if (-not $Red2.activa) { $Red2.activaDesde = $ahora }
    $Red2.activa = $true
    $act = $Red2.juego; $otra = if ($act -eq 'wifi') { 'celular' } else { 'wifi' }
    $otraDe = { param($k) if ($k -eq 'wifi') { 'celular' } else { 'wifi' } }
    # Una red con tráfico de más de 20 KB/s en los últimos 10 s no está caída, está ocupada: con una descarga encima las
    # mediciones fallan por la cola, no por corte.
    $trafico = { param($k) $n = $E.serieSal.Count
        for ($i = [math]::Max(0, $n - 10); $i -lt $n; $i++) { $y = $E.serieSal[$i][$k]; if ($y -and [double]$y.d -ge 20000) { return $true } }
        return $false }
    # Caída de verdad: 30 s sin una medición buena y sin tráfico (y la red activa hace al menos 60 s).
    $fuera = { param($k)
        if (-not ($Red2.activaDesde -and ($ahora - $Red2.activaDesde).TotalSeconds -ge 60)) { return $false }
        $l = @($Red2.muestras[$k].ToArray() | Where-Object { $_.v -ge 0 } | Select-Object -Last 1)
        if ($l.Count -and ($ahora - $l[0].t).TotalSeconds -le 30) { return $false }
        return -not (& $trafico $k) }
    $Red2.rapido = [bool]$Prio.partidaDesde
    if ($Prio.partidaDesde) {
        # En partida la red del juego queda fija; solo cambia si se cae del todo (y no vuelve hasta que termine).
        if ($m[$act].caida -and -not (& $trafico $act) -and -not $m[$otra].caida -and -not $Red2.failover) {
            $Red2.juego = $otra; $Red2.failover = $true
            Evento 'aviso' "La red del juego ($(Nombre-Red $act)) se cayó en plena partida: el juego sigue por $(Nombre-Red $otra) hasta que termine"
        }
    } elseif ($Ajustes.modoRedes -ne 'separar') {
        # Todo por la red más rápida (la de mayor velocidad vista; si no se sabe, el Wi-Fi o cable). La otra queda de respaldo.
        if ($Red2.failover) { $Red2.cambioT = [datetime]::MinValue; $Red2.failover = $false }
        $cw = Capacidad-Red 'wifi'; $cc = $Ajustes.capacidad
        $rap = if ([double]$cw.d -gt 0 -and [double]$cc.d -gt 1.2 * [double]$cw.d) { 'celular' } else { 'wifi' }
        $obj = if ((& $fuera $rap) -and -not (& $fuera (& $otraDe $rap))) { & $otraDe $rap } else { $rap }
        if ($obj -ne $act -and ((& $fuera $act) -or -not $Red2.elegida -or ($ahora - $Red2.cambioT).TotalSeconds -ge 120)) {
            $Red2.juego = $obj; $Red2.cambioT = $ahora
            $vel = { param($c) if ([double]$c.d -gt 0) { Texto-Vel ([double]$c.d) } else { 'sin medir' } }
            Evento 'info' "El juego y las descargas van por $(Nombre-Red $obj)$(if ($obj -eq $rap) { ', la red más rápida' } else { ' porque la más rápida no responde' }) (vista: $(Nombre-Red 'wifi') $(& $vel $cw), celular $(& $vel $cc)). El limitador frena las descargas si sube el retardo del juego."
        }
        $Red2.elegida = $true
    } else {
        # Si en la partida hubo cambio por caída, al terminar se puede volver enseguida a la mejor red.
        if ($Red2.failover) { $Red2.cambioT = [datetime]::MinValue; $Red2.failover = $false }
        # Una red con más de 2 % de pérdida o jitter de más de 30 ms no se elige para jugar si la otra está bien.
        $mala = { param($x) $x.caida -or $x.perdida -gt 2 -or $x.jitter -gt 30 }
        $mejor = if ($m.wifi.puntaje -lt $m.celular.puntaje) { 'wifi' } else { 'celular' }
        if ((& $mala $m[$mejor]) -and -not (& $mala $m[$(if ($mejor -eq 'wifi') { 'celular' } else { 'wifi' })])) { $mejor = if ($mejor -eq 'wifi') { 'celular' } else { 'wifi' } }
        if ($mejor -ne $act) {
            $gana = $m[$act].puntaje - $m[$mejor].puntaje
            if ($m[$act].caida -or $gana -ge [math]::Max(15, 0.2 * $m[$act].puntaje)) { $Red2.veces = [int]$Red2.veces + 1 } else { $Red2.veces = 0 }
            if ($Red2.veces -ge 3 -and ($m[$act].caida -or -not $Red2.elegida -or ($ahora - $Red2.cambioT).TotalMinutes -ge 10)) {
                $Red2.juego = $mejor; $Red2.cambioT = $ahora; $Red2.veces = 0; $Red2.elegida = $true
                $d = { param($k) $x = $m[$k]; "p95 $([math]::Round($x.p95)) ms, jitter $($x.jitter) ms, pérdida $($x.perdida) %" }
                Evento 'info' "El juego va por $(Nombre-Red $mejor) ($(& $d $mejor)) y las demás apps por $(Nombre-Red $act) ($(& $d $act))"
            }
        } else { $Red2.veces = 0; $Red2.elegida = $true }
    }
    # Si cambió la red del juego, lo demás se acomoda enseguida (el freno de 2 min es solo contra rebotes por fallas).
    if ($Red2.juego -ne $act) { $Red2.masT = $null; $Red2.desT = $null }
    # Modo rápida: lo demás va con el juego (el limitador lo frena). Modo separar: por la otra red.
    $mas = if ($Ajustes.modoRedes -ne 'separar') { $Red2.juego } elseif ($Red2.juego -eq 'wifi') { 'celular' } else { 'wifi' }
    if ($Ajustes.modoRedes -ne 'separar' -and (& $fuera $mas) -and -not (& $fuera (& $otraDe $mas))) { $mas = & $otraDe $mas }
    if ((& $fuera $mas) -and -not (& $fuera $Red2.juego)) { $mas = $Red2.juego }
    if ($mas -eq 'celular' -and -not (& $fuera 'wifi') -and (Limite-Alcanzado)) { $mas = 'wifi' }
    # Sin rebotes: tras un cambio, las descargas no vuelven a cambiar de red en 2 min, salvo que la red actual se caiga.
    if ($mas -ne $Red2.masivo -and $Red2.masT -and ($ahora - $Red2.masT).TotalSeconds -lt 120 -and -not (& $fuera $Red2.masivo)) { $mas = $Red2.masivo }
    if ($mas -ne $Red2.masivo) { $Red2.masT = $ahora }
    $Red2.masivo = $mas
    # Torrents: por el Wi-Fi o cable; si lleva 30 s sin responder, por el celular (si el usuario los permite ahí).
    $pref = if ($Ajustes.modoRedes -ne 'separar') { $Red2.juego } else { 'wifi' }
    $des = if ((& $fuera $pref) -and -not (& $fuera (& $otraDe $pref))) { & $otraDe $pref } else { $pref }
    if ($des -eq 'celular' -and $Ajustes.torrentCel -eq $false) { $des = 'wifi' }
    if ($des -ne $Red2.descarga -and $Red2.desT -and ($ahora - $Red2.desT).TotalSeconds -lt 120 -and -not (& $fuera $Red2.descarga)) { $des = $Red2.descarga }
    if ($des -ne $Red2.descarga) { $Red2.desT = $ahora }
    $Red2.descarga = $des
    Poner-Selector 'descarga' $(if ($Red2.descarga -eq 'wifi') { $Red2.tagWifiM } else { 'celular' })
    Poner-Selector 'juego' $(if ($Red2.juego -eq 'wifi') { 'wifi' } else { 'celular-directo' })
    Poner-Selector 'masivo' $(if ($Red2.masivo -eq 'wifi') { $Red2.tagWifiM } else { 'celular' })
    $Red2.error = ''
}
function Estado-Redes {
    return [ordered]@{
        encendida = [bool]$Ajustes.dosRedes; disponible = [bool]$Red2.iface; activa = [bool]$Red2.activa
        segunda = $(if ($Red2.iface) { [ordered]@{ nombre = $Red2.iface; tipo = $Red2.tipo; red = $Red2.red } } else { $null })
        juego = $Red2.juego; masivo = $Red2.masivo; descarga = $Red2.descarga; congelada = [bool]$Prio.partidaDesde; failover = [bool]$Red2.failover; elegida = [bool]$Red2.elegida
        celular = $Red2.metricas.celular; wifi = $Red2.metricas.wifi; capWifi = (Capacidad-Red 'wifi'); capCelular = $Ajustes.capacidad; error = [string]$Red2.error
        limite = [bool](Limite-Alcanzado); tope = [double]$Ajustes.topeDescargas; modo = [string]$Ajustes.modoRedes
        topeActivo = [bool]($Prio.puenteWifi -and $Prio.puenteWifi.Bajada.Tasa -gt 0 -and -not ($Prio.activoDesde -and $Prio.redReg -eq 'wifi'))
        reguladoWifi = [bool]($Prio.activoDesde -and $Prio.redReg -eq 'wifi')
    }
}

Registrar-Modulo @{
    # Cada segundo, como antes en el bucle: primero el reparto de las redes y después la prioridad.
    tareas = @(
        @{ cada = 1; hacer = { $cronP = [Diagnostics.Stopwatch]::StartNew(); try { Revisar-Redes } catch { $Red2.error = "$($_.Exception.Message)" }; Cronometrar 'Revisar-Redes' $cronP } }
        @{ cada = 1; hacer = { $cronP = [Diagnostics.Stopwatch]::StartNew(); try { Revisar-Prioridad } catch { $Prio.fallo = "$($_.Exception.Message)" }; Cronometrar 'Revisar-Prioridad' $cronP } }
    )
    estado = { [ordered]@{ prioridad = (Estado-Prioridad); dosRedes = (Estado-Redes) } }
    diagnostico = { [ordered]@{ prioridad = (Estado-Prioridad); dosRedes = (Estado-Redes) } }
    # POST /api/ajustes (ya validado y puesto en $Ajustes por el núcleo): apagar el Ahorro de datos al quitarlo y soltar
    # el límite activo si cambió la velocidad manual.
    ajustes = { param($cuerpo)
        if ($null -ne $cuerpo.prioAhorro -and -not $Ajustes.prioAhorro) { try { $null = Poner-Ahorro $false } catch { } }
        if ($null -ne $cuerpo.prioManual -and $Prio.activoDesde) { $null = Desactivar-Prioridad }
    }
    parar = { Desactivar-Prioridad }
}
