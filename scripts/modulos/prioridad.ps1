# TetherLibre · módulo Prioridad del juego y dos redes: detecta el juego, mide la cola de la red del juego con ping ICMP y
# frena a las demás apps con el regulador del núcleo, enciende el Ahorro de datos del celular durante la partida y la anota
# en diagnostico\partidas.csv; con un Wi-Fi o cable además del celular, mide las dos redes y reparte el juego y las descargas.
# Solo con Wi-Fi o cable (monitoreo), las descargas pasan por el regulador del Wi-Fi mientras dura la partida. Sus ajustes
# los valida y guarda el núcleo; aquí se aplican.
function Red-Compartida { if ($Proc.modo -eq 'monitor') { return 'wifi' } elseif ($Red2.activa) { return $Red2.juego } else { return 'celular' } }
function Puente-De([string]$red) { if ($red -eq 'wifi') { return $Prio.puenteWifi } else { return $Prio.puente } }
function Nombre-Wifi {
    # Nombre de la red Wi-Fi (o cable) que se usa ahora: con el celular, la segunda red; solo con Wi-Fi, la del PC.
    if ($Proc.modo -eq 'celular') { return [string]$Red2.red }
    $a = Red-Alterna; if ($a) { return [string]$a.red }; return ''
}
function Wifi-Medido { $m = $Ajustes.capWifiRed[(Nombre-Wifi)]; return [bool]($m -and $m.prueba) }
function Capacidad-Red([string]$red) {
    if ($red -ne 'wifi') { return $Ajustes.capacidad }
    # La de ese Wi-Fi medida con «Medir velocidad» manda; si no se ha medido, la mayor vista con sus contadores.
    $m = $Ajustes.capWifiRed[(Nombre-Wifi)]
    if ($m -and $m.prueba) { return @{ d = [double]$m.d; u = [double]$m.u } }
    $g = $Ajustes.capacidadWifi; $x = $Red2.capWifi
    return @{ d = [math]::Max([double]$g.d, [double]$x.d); u = [math]::Max([double]$g.u, [double]$x.u) }
}
function Aplicar-Tope {
    # Juego y descargas por redes distintas: durante la partida las descargas por el Wi-Fi pueden tener tope (Ajustes; 0 = sin tope).
    $w = $Prio.puenteWifi; if (-not $w) { return }
    if ($Prio.activoDesde -and -not $Prio.soltado -and (Red-Compartida) -eq 'wifi') { return }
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
    # internet (así juegan casi todos los juegos en línea), salvo navegadores, llamadas, programas de Windows y torrents.
    $fg = Proceso-AlFrente
    $marcados = @($Ajustes.juegos); $tp = $null; $frente = $null
    foreach ($c in @($E.snap)) {
        $a = [string]$c.app
        if (@($Ajustes.noJuegos) -contains $a) { continue }
        if (-not $a -or [string]$c.red -ne 'udp' -or @('53', '123', '443', '1900', '3478', '5353') -contains [string]$c.puerto) { continue }
        if (-not (Destino-Valido ([string]$c.ip))) { continue }
        # El juego de la partida en curso sigue siéndolo aunque se cambie de ventana, hasta 10 min sin volver al frente.
        $conocido = $ProcesosJuego.ContainsKey($a) -or $marcados -contains $a -or ($Prio.juego -and $a -eq $Prio.juego -and $Prio.frenteT -and ((Get-Date) - $Prio.frenteT).TotalMinutes -lt 10)
        $alFrente = $fg -and $a -eq $fg -and $NoJuegos -notcontains $a.ToLower() -and -not (Protegido ($a -replace '\.exe$', '')) -and $a -notmatch $NombresTorrent
        # Un programa de torrent al frente (lo dicen sus conexiones BitTorrent de hoy) tampoco es juego.
        if ($alFrente -and -not $conocido) { if ($null -eq $tp) { $tp = @(Programas-Torrent) }; if ($tp -contains $a) { $alFrente = $false } }
        if ($alFrente) { $Prio.frenteT = Get-Date }
        $j = @{ app = $a; ip = [string]$c.ip; ruta = [string]$c.ruta; nombre = $(if ($ProcesosJuego[$a]) { $ProcesosJuego[$a] } else { $a -replace '\.exe$', '' }) }
        # Uno conocido gana siempre; el que está al frente solo si no hay ninguno conocido (antes ganaba el primero de la lista).
        if ($conocido) { return $j }
        if ($alFrente -and -not $frente) { $frente = $j }
    }
    return $frente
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
    # Lo mínimo que siempre les queda a las demás apps: 1 Mb/s de bajada y 512 kb/s de subida, o el 10 % de la línea; nunca más
    # de media línea (en una línea lenta el piso fijo dejaría al juego sin espacio).
    # Un Wi-Fi sin medir con «Medir velocidad» usa los pisos fijos: la mayor velocidad vista puede ser de otro Wi-Fi.
    $c = if ($Prio.redReg -eq 'wifi' -and -not (Wifi-Medido)) { @{ d = 0; u = 0 } } else { Capacidad-Red $Prio.redReg }
    $d = [math]::Max(125000.0, 0.1 * [double]$c.d); $u = [math]::Max(64000.0, 0.1 * [double]$c.u)
    if ([double]$c.d -gt 0) { $d = [math]::Min($d, 0.5 * [double]$c.d) }; if ([double]$c.u -gt 0) { $u = [math]::Min($u, 0.5 * [double]$c.u) }
    return @{ d = $d; u = $u }
}
function Mediana-De($l) { $o = @($l | Sort-Object); if (-not $o.Count) { return $null }; return [double]$o[[int][math]::Floor(($o.Count - 1) / 2)] }
function Muestras-Vivas([string]$red, [double]$segundos) {
    # Muestras ICMP de esa red en la ventana, solo de destinos que respondieron en los últimos 2 min (los mudos no cuentan
    # como pérdida), con el mínimo de cada destino y cuántas muestras hubo en total en la ventana.
    $l = $Red2.muestras[$red]; if (-not $l) { return $null }
    $ahora = [DateTime]::Now; $min = @{}; $todas = New-Object Collections.ArrayList
    foreach ($m in $l.ToArray()) {
        if (($ahora - $m.t).TotalSeconds -gt 120) { continue }
        [void]$todas.Add($m); $d = [string]$m.d
        if ([double]$m.v -ge 0 -and (-not $min.ContainsKey($d) -or [double]$m.v -lt $min[$d])) { $min[$d] = [double]$m.v }
    }
    $lista = New-Object Collections.ArrayList; $total = 0
    foreach ($m in $todas) { if (($ahora - $m.t).TotalSeconds -le $segundos) { $total++; if ($min.ContainsKey([string]$m.d)) { [void]$lista.Add($m) } } }
    return @{ min = $min; lista = $lista.ToArray(); todas = $todas; total = $total }
}
function Cola-Red([string]$red) {
    # Cola de la red: lo que el ping está por encima de su mínimo de 2 min (por destino). La del momento es la mediana del
    # último 1,2 s; el umbral, 15 ms más dos veces la cola normal (entre 15 y 30 ms). Se calcula una vez por segundo.
    $memo = $Red2.colaMemo; if (-not $memo) { $memo = @{}; $Red2.colaMemo = $memo }
    $x0 = $memo[$red]; if ($x0 -and ([DateTime]::Now - $x0.t).TotalMilliseconds -lt 900) { return $x0.q }
    $q = $null
    $x = Muestras-Vivas $red 120
    if ($x -and $x.lista.Count -ge 5) {
        # Un destino que pierde más del 10 % en 2 min mientras otro no pierde limita sus respuestas: sus pérdidas no son de
        # la red. Si todos pierden, la pérdida es real y cuenta.
        $tot = @{}; $mal = @{}
        foreach ($m in $x.lista) { $d = [string]$m.d; $tot[$d] = 1 + [int]$tot[$d]; if ([double]$m.v -lt 0) { $mal[$d] = 1 + [int]$mal[$d] } }
        $limita = @{}; $bueno = @($tot.Keys | Where-Object { [int]$mal[$_] -le 0.1 * $tot[$_] + 2 }).Count -gt 0
        foreach ($d in @($tot.Keys)) { $limita[$d] = $bueno -and [int]$mal[$d] -gt 0.1 * $tot[$d] + 2 }
        $ahora = [DateTime]::Now; $todo = New-Object Collections.ArrayList; $rec = New-Object Collections.ArrayList; $diez = New-Object Collections.ArrayList; $perd = 0; $ult = $null
        foreach ($m in $x.lista) {
            $s = ($ahora - $m.t).TotalSeconds; $d = [string]$m.d
            if ([double]$m.v -lt 0) { if ($s -le 2 -and -not $limita[$d]) { $perd++ }; continue }
            $c = [double]$m.v - $x.min[$d]; [void]$todo.Add($c); if ($s -le 1.2) { [void]$rec.Add($c) }; if ($s -le 10) { [void]$diez.Add($c) }; $ult = $m
        }
        if ($todo.Count -ge 5 -and $ult) {
            $med = Mediana-De $todo
            $q = @{ cola = $(if ($rec.Count) { Mediana-De $rec } else { $null }); cola10 = $(if ($diez.Count -ge 3) { Mediana-De $diez } else { $null }); normal = $med; umbral = [math]::Min(30.0, [math]::Max(15.0, 15 + 2 * $med)); perdidas = $perd
                ping = [double]$ult.v; destino = [string]$ult.d; base = $x.min[[string]$ult.d] }
        }
    }
    $memo[$red] = @{ t = [DateTime]::Now; q = $q }
    return $q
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
function Techo-Red([string]$red) {
    # Lo más que pueden usar las demás apps en partida: el 85 % de la línea (0 = no se conoce la línea: sin techo).
    # Un Wi-Fi sin medir no tiene techo: la mayor velocidad vista puede ser mucho menor que la real.
    if ($red -eq 'wifi' -and -not (Wifi-Medido)) { return @{ d = 0; u = 0 } }
    $c = Capacidad-Red $red
    return @{ d = $(if ([double]$c.d -gt 0) { 0.85 * [double]$c.d } else { 0 }); u = $(if ([double]$c.u -gt 0) { 0.85 * [double]$c.u } else { 0 }) }
}
function Limites-Iniciales {
    # Fijos de Ajustes o, automáticos, el techo de la red (85 %).
    $m = $Ajustes.prioManual; $Prio.soltado = $false
    if ($m.d -gt 0 -or $m.u -gt 0) {
        $Prio.limD = $(if ($m.d -gt 0) { [double]$m.d * 125000 } else { 0 }); $Prio.limU = $(if ($m.u -gt 0) { [double]$m.u * 125000 } else { 0 })
    } else { $t = Techo-Red $Prio.redReg; $Prio.limD = $t.d; $Prio.limU = $t.u }
}
function Activar-Prioridad {
    $Prio.activoDesde = Get-Date; $Prio.recortes = 0; $Prio.base = $null; $Prio.cambioT = Get-Date; $Prio.cuentaT = $null; $Prio.redReg = Red-Compartida
    $Prio.altas = New-Object Collections.ArrayList; $Prio.pausa = 0; $Prio.pausaT = $null
    Limites-Iniciales
    $quien = if ($Prio.juego) { $Prio.nombre } else { 'el modo juego' }
    Evento 'info' "Prioridad para $quien por $(Nombre-Red $Prio.redReg): las demás apps quedan con $(if ($Prio.limD) { Texto-Vel $Prio.limD } else { 'bajada libre' }) de bajada y $(if ($Prio.limU) { Texto-Vel $Prio.limU } else { 'subida libre' }) de subida y se frenan si sube el ping"
}
function Soltar-Limite {
    # Las demás apps quedan sin freno (la prioridad sigue lista hasta que termine la partida).
    $Prio.limD = 0; $Prio.limU = 0; $Prio.soltado = $true
    foreach ($k in @('puente', 'puenteWifi')) { if ($Prio[$k]) { $Prio[$k].Bajada.Tasa = 0; $Prio[$k].Subida.Tasa = 0 } }
}
function Desactivar-Prioridad {
    if (-not $Prio.activoDesde) { return }
    $dur = [math]::Round(((Get-Date) - $Prio.activoDesde).TotalMinutes)
    $Prio.activoDesde = $null; Soltar-Limite
    Evento 'info' "Prioridad del juego terminada ($dur min, $([int]$Prio.recortes) ajustes por ping alto)"
}
function Ajustar-Limite {
    # Si la red compartida cambió (por caída), se suelta el regulador anterior y se empieza a contar en el nuevo.
    $red = Red-Compartida
    if ($red -ne $Prio.redReg) { $ant = Puente-De $Prio.redReg; if ($ant) { $ant.Bajada.Tasa = 0; $ant.Subida.Tasa = 0 }; $Prio.redReg = $red; $Prio.cuentaT = $null; $Prio.base = $null; $Prio.altas.Clear(); $Prio.pausa = 0; $Prio.pausaT = $null; Limites-Iniciales }
    $p = Puente-De $red
    if (-not $p) { return }
    $ahora = Get-Date
    # Lo que usaron las demás apps desde la última vuelta.
    if ($Prio.cuentaT) {
        $dt = [math]::Max(0.2, ($ahora - $Prio.cuentaT).TotalSeconds)
        $Prio.usoD = ($p.Bajados - $Prio.cuentaD) / $dt; $Prio.usoU = ($p.Subidos - $Prio.cuentaU) / $dt
    }
    $Prio.cuentaT = $ahora; $Prio.cuentaD = $p.Bajados; $Prio.cuentaU = $p.Subidos
    $q = Cola-Red $red
    $m = $Ajustes.prioManual
    if (-not ($m.d -gt 0 -or $m.u -gt 0) -and $q) {
        $techo = Techo-Red $red; $pz = Pisos
        $alta = ($null -ne $q.cola -and $q.cola -gt $q.umbral) -or $q.perdidas -ge 2
        # Cola alta que no cede: si en 30 s siguió alta en 6 revisiones (una cada 2 s) a pesar de los recortes, esa cola no la
        # causan las demás apps (una señal que varía, otro equipo). Se les devuelve la velocidad y durante 1 min (el doble cada vez)
        # solo se recorta si la cola pasa claramente de la que había con ellas frenadas.
        $um = [double]$q.umbral
        if ($Prio.pausaT -and $ahora -ge $Prio.pausaT) { $Prio.pausaT = $null }
        if ($Prio.pausaT) { $um = [math]::Max($um, 15 + 1.5 * [double]$Prio.colaAjena); $alta = ($null -ne $q.cola -and $q.cola -gt $um) -or $q.perdidas -ge 2 }
        if ($alta -and (-not $Prio.altas.Count -or ($ahora - $Prio.altas[$Prio.altas.Count - 1]).TotalSeconds -ge 2)) {
            [void]$Prio.altas.Add($ahora); while (($ahora - $Prio.altas[0]).TotalSeconds -gt 30) { $Prio.altas.RemoveAt(0) }
            if ($Prio.altas.Count -ge 6 -and ($Prio.limD -gt 0 -or $Prio.limU -gt 0)) {
                $Prio.pausa = [math]::Min(600, 2 * [math]::Max(30, [int]$Prio.pausa)); $Prio.pausaT = $ahora.AddSeconds($Prio.pausa); $Prio.altas.Clear()
                $Prio.colaAjena = $(if ($null -ne $q.cola10) { $q.cola10 } else { $q.cola }); Limites-Iniciales; $Prio.cambioT = $ahora; $alta = $false
                Evento 'info' "El ping sigue alto aunque se frenó a las demás apps: no lo causan ellas. Recuperan su velocidad durante $($Prio.pausa) s"
            }
        }
        if ($alta -and ($ahora - $Prio.cambioT).TotalSeconds -ge 2) {
            # Cola alta: la dirección que se está usando queda con una parte de lo que usa de verdad (más recorte cuanto más
            # alta la cola; 70 % si se perdieron dos paquetes).
            $f = if ($null -ne $q.cola -and $q.cola -gt $um) { 0.85 - 0.35 * [math]::Min(1.0, ($q.cola - $um) / $um) } else { 0.7 }
            $antes = "$(if ($Prio.limD) { Texto-Vel $Prio.limD } else { 'libre' })/$(if ($Prio.limU) { Texto-Vel $Prio.limU } else { 'libre' })"; $hubo = $false
            if ($Prio.usoD -gt $pz.d -and ($Prio.limD -le 0 -or $Prio.usoD -gt 0.3 * $Prio.limD)) { $Prio.limD = [math]::Max($pz.d, $f * $Prio.usoD); $hubo = $true }
            if ($Prio.usoU -gt $pz.u -and ($Prio.limU -le 0 -or $Prio.usoU -gt 0.3 * $Prio.limU)) { $Prio.limU = [math]::Max($pz.u, $f * $Prio.usoU); $hubo = $true }
            if ($hubo) {
                $Prio.recortes = [int]$Prio.recortes + 1; $Prio.cambioT = $ahora
                $top = @(Top-Apps | Where-Object { $_.app -ne $Prio.juego } | Select-Object -First 2 | ForEach-Object { "$($_.app) ($(Texto-Vel ($_.d + $_.u)))" })
                Evento 'info' "Cola de $([math]::Round([double]$q.cola)) ms (umbral $([math]::Round($q.umbral)) ms$(if ($q.perdidas -ge 2) { ", $($q.perdidas) paquetes perdidos" })): las demás apps bajan de $antes a $(Texto-Vel $Prio.limD)/$(Texto-Vel $Prio.limU)$(if ($top.Count) { '. Usando la red: ' + ($top -join ', ') })"
            }
        } elseif (-not $alta -and ($ahora - $Prio.cambioT).TotalSeconds -ge 3) {
            # Cola normal: se suelta un 8 % cada 3 s hasta el techo. Sin techo (línea sin medir), un límite que ya pasa de 4 veces
            # lo que se usa vuelve a «libre»: si no, crecería sin fin, dejaría de frenar y acabaría desbordando el regulador.
            if ($Prio.limD -gt 0 -and ($techo.d -le 0 -or $Prio.limD -lt $techo.d)) { $Prio.limD = $(if ($techo.d -gt 0) { [math]::Min($techo.d, 1.08 * $Prio.limD) } elseif ($Prio.limD -gt 4 * [math]::Max([double]$Prio.usoD, [double]$pz.d)) { 0 } else { 1.08 * $Prio.limD }); $Prio.cambioT = $ahora }
            if ($Prio.limU -gt 0 -and ($techo.u -le 0 -or $Prio.limU -lt $techo.u)) { $Prio.limU = $(if ($techo.u -gt 0) { [math]::Min($techo.u, 1.08 * $Prio.limU) } elseif ($Prio.limU -gt 4 * [math]::Max([double]$Prio.usoU, [double]$pz.u)) { 0 } else { 1.08 * $Prio.limU }); $Prio.cambioT = $ahora }
        }
    }
    # En partida, las descargas por el Wi-Fi nunca pasan del tope de Ajustes, aunque el ping lo permita.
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
        # Con dos redes, la prueba sale por la entrada del celular (si no, saldría por la otra red y siempre pasaría).
        $px = if ($Red2.activa -and $PuertosMedir['celular']) { "http://127.0.0.1:$($PuertosMedir['celular'])" } else { '' }
        $Prio.prueba = Iniciar-Hilo ${function:Prueba-Internet} @($Prio, $px, [string]$Ses.usuario, [string]$Ses.clave)
    } elseif ($Prio.ahorroPuesto) {
        $Prio.ahorroPuesto = $false
        $r = Adb @('shell', 'cmd netpolicy set restrict-background false') 5000
        if ($r.codigo -eq 0) { Escribir-Texto $ArchAhorro ''; $Prio.ahorro = 'apagado' } else { $Prio.ahorro = 'no se pudo apagar: se apaga al volver a conectar' }
    }
}
function Prueba-Internet {
    param($Prio, [string]$proxy, [string]$usuario, [string]$clave)
    $Prio.pruebaOk = $null
    try {
        Start-Sleep -Seconds 3
        $q = [Net.HttpWebRequest]::Create('https://www.gstatic.com/generate_204'); $q.Timeout = 8000; $q.ReadWriteTimeout = 8000
        if ($proxy) { $w = New-Object Net.WebProxy($proxy); $w.Credentials = New-Object Net.NetworkCredential($usuario, $clave); $q.Proxy = $w }
        $resp = $q.GetResponse(); $Prio.pruebaOk = ([int]$resp.StatusCode -eq 204); $resp.Close()
    } catch { $Prio.pruebaOk = $false; $Prio.pruebaError = $_.Exception.Message }
}
function Icono-Juego {
    # Icono del programa (de su .exe) para la lista de partidas; corre en un hilo.
    param($sal, [string]$ruta, [string]$destino)
    Add-Type -AssemblyName System.Drawing
    $ico = [System.Drawing.Icon]::ExtractAssociatedIcon($ruta); $bmp = $ico.ToBitmap()
    try { $bmp.Save($destino) } finally { $bmp.Dispose(); $ico.Dispose() }
}
function Empezar-Partida {
    $Prio.partidaDesde = Get-Date; $Prio.partidaJuego = $(if ($Prio.juego) { $Prio.nombre } else { 'Modo juego' }); $Prio.pp.Clear(); $Prio.regT = $null
    $Prio.partidaApp = [string]$Prio.juego; $Prio.partidaRuta = [string]$Prio.ruta
    $Prio.partidaPrio = $false; $Prio.cola = $null; $Prio.umbral = $null; $Prio.base = $null; $Prio.actual = $null; $Prio.destino = $null; $Prio.ppCuenta = @{}
    $Prio.partidaRed = Red-Compartida; $Prio.partidaNombre = $(if ($Prio.partidaRed -eq 'wifi') { Nombre-Wifi } else { 'Datos del celular' })
    $Prio.partidaMedida = 'icmp'; $Prio.ultT = Get-Date
    # Icono del juego (una sola vez por programa).
    if ($Prio.partidaRuta -and $Prio.partidaApp -match '^[A-Za-z0-9 _.()\-]{1,80}\.exe$') {
        $png = Join-Path $DirIconos (($Prio.partidaApp -replace '\.exe$', '') + '.png')
        if (-not (Test-Path -LiteralPath $png)) { try { New-Item -ItemType Directory -Force $DirIconos | Out-Null; Diferir $null ${function:Icono-Juego} @($Prio.partidaRuta, $png) $null $null } catch { } }
    }
}
function Rotar-Partidas([string]$arch, [string]$prefijo) {
    # Aparta el archivo como <prefijo>-hasta-<fecha>.csv y deja solo los tres más recientes.
    Move-Item -LiteralPath $arch -Destination (Join-Path $DirDiag "$prefijo-hasta-$((Get-Date).ToString('yyyy-MM-dd_HHmmss')).csv") -Force
    @(Get-ChildItem -LiteralPath $DirDiag -Filter "$prefijo-hasta-*.csv" | Sort-Object Name -Descending | Select-Object -Skip 3) | ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force }
}
function Escribir-Partida([string]$arch, [string]$prefijo, [string]$cab, [string]$fila, [bool]$tamano) {
    # Si el archivo es de una versión con otras columnas (o pasó de 3 MB), se aparta y se empieza uno nuevo.
    if (Test-Path $arch) {
        $c = ''; $sr = New-Object IO.StreamReader($arch); try { $c = [string]$sr.ReadLine() } finally { $sr.Close() }
        if ($c.TrimStart([char]0xFEFF) -ne $cab -or ($tamano -and (Get-Item $arch).Length -gt 3MB)) { Rotar-Partidas $arch $prefijo }
    }
    if (-not (Test-Path $arch)) { [IO.File]::WriteAllText($arch, "$cab`r`n", (New-Object Text.UTF8Encoding $true)) }
    [IO.File]::AppendAllText($arch, "$fila`r`n")
}
function Terminar-Partida {
    Desactivar-Prioridad
    if (-not $Prio.partidaDesde) { return }
    $Prio.ahorroIntento = $false
    if ($Prio.ahorroPuesto) { try { Poner-Ahorro $false } catch { } }
    # Solo Wi-Fi: las descargas vuelven a salir directo, sin cortar las que están abiertas.
    Soltar-Selector
    # Resumen de la partida (también queda en diagnostico\partidas-resumen.csv), con las muestras del destino que más se usó.
    $min = [math]::Round(((Get-Date) - $Prio.partidaDesde).TotalMinutes, 1)
    $dest = ''; $n = 0; if ($Prio.ppCuenta) { foreach ($k in @($Prio.ppCuenta.Keys)) { if ($Prio.ppCuenta[$k] -gt $n) { $n = $Prio.ppCuenta[$k]; $dest = $k } } }
    $v = New-Object Collections.ArrayList; $okL = New-Object Collections.ArrayList
    foreach ($m in $Prio.pp.ToArray()) { if ([string]$m.d -eq $dest) { [void]$v.Add([double]$m.v); if ([double]$m.v -ge 0) { [void]$okL.Add([double]$m.v) } } }
    $okL.Sort(); $ok = $okL.ToArray()
    $med = ''; $p95 = ''; $jit = ''; $per = ''; $picos = ''
    if ($ok.Count) {
        $med = [math]::Round($ok[[int][math]::Floor(($ok.Count - 1) / 2)]); $p95 = [math]::Round($ok[[int][math]::Floor(0.95 * ($ok.Count - 1))])
        $sig = @(foreach ($x in $v) { if ($x -ge 0) { $x } }); $d = 0.0; for ($k = 1; $k -lt $sig.Count; $k++) { $d += [math]::Abs($sig[$k] - $sig[$k - 1]) }
        $jit = [math]::Round($d / [math]::Max(1, $sig.Count - 1), 1); $picos = @($ok | Where-Object { $_ -ge $med + 30 }).Count
    }
    if ($v.Count) { $per = [math]::Round(100 * ($v.Count - $ok.Count) / $v.Count, 1) }
    $ruta = Nombre-Red $Prio.partidaRed
    $txt = "Partida de $($Prio.partidaJuego) ($min min, juego por $ruta, prioridad $(if ($Prio.partidaPrio) { 'activa' } else { 'apagada' })): " +
        $(if ($ok.Count) { "ping mediana $med ms, 95 % por debajo de $p95 ms, jitter $jit ms, pérdida $per %, $picos $(if ($picos -eq 1) { 'pico' } else { 'picos' })" } else { 'sin respuestas de ping para medirla' })
    Evento 'info' $txt
    try {
        $cab = 'inicio;fin;juego;app;ruta;minutos;prioridad;muestras;mediana_ms;p95_ms;jitter_ms;perdida_pct;picos;ajustes;red_juego;nombre_red;medida;destino'
        $limpio = { param($x) ([string]$x) -replace '[;\r\n]', ' ' }
        Escribir-Partida $ArchResumenPartidas 'partidas-resumen' $cab ((@($Prio.partidaDesde.ToString('yyyy-MM-dd HH:mm:ss'), (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $Prio.partidaJuego, $Prio.partidaApp, $Prio.partidaRuta, $min,
            $(if ($Prio.partidaPrio) { 'si' } else { 'no' }), $v.Count, $med, $p95, $jit, $per, $picos, [int]$Prio.recortes, $Prio.partidaRed, $Prio.partidaNombre, $Prio.partidaMedida, $dest) | ForEach-Object { & $limpio $_ }) -join ';') $false
    } catch { }
    $Prio.partidaDesde = $null; $Prio.partidaJuego = $null; $Prio.pp.Clear()
}
function Anotar-Partida {
    # Cada 2 s una fila en diagnostico\partidas.csv: ping y cola, límites, uso de las demás apps, total, capacidad y redes.
    $ahora = Get-Date
    if ($Prio.regT -and ($ahora - $Prio.regT).TotalSeconds -lt 2) { return }
    $Prio.regT = $ahora
    $red = Red-Compartida; $l = $Red2.muestras[$red]
    $ping = ''; $dest = ''
    if ($l) {
        # Todas las muestras nuevas desde la fila anterior van al resumen; en la fila, la última.
        $nuevas = @($l.ToArray() | Where-Object { -not $Prio.ultT -or $_.t -gt $Prio.ultT })
        foreach ($m in $nuevas) { [void]$Prio.pp.Add(@{ v = [double]$m.v; d = [string]$m.d }); $Prio.ppCuenta[[string]$m.d] = 1 + [int]$Prio.ppCuenta[[string]$m.d] }
        if ($nuevas.Count) { $u = $nuevas[$nuevas.Count - 1]; $Prio.ultT = $u.t; $ping = $(if ([double]$u.v -lt 0) { 'perdido' } else { [math]::Round([double]$u.v, 1) }); $dest = [string]$u.d }
        while ($Prio.pp.Count -gt 20000) { $Prio.pp.RemoveAt(0) }
    }
    $tot = if ($E.serie.Count) { $E.serie[$E.serie.Count - 1] } else { @{ d = 0; u = 0 } }
    $kb = { param($b) [math]::Round([double]$b * 8 / 1000) }
    $top = @(Top-Apps | Where-Object { $_.app -ne $Prio.juego } | Select-Object -First 1)
    $conPrio = [bool]$Prio.activoDesde; $cap = Capacidad-Red $red
    $q = { param($x) if ($null -ne $x) { [math]::Round([double]$x, 1) } else { '' } }
    $fila = @($ahora.ToString('yyyy-MM-dd HH:mm:ss'), $Prio.partidaJuego, $Prio.partidaApp, $(if ($conPrio) { 'si' } else { 'no' }), $ping, (& $q $Prio.cola), (& $q $Prio.umbral), (& $q $Prio.base), $dest,
        $(if ($conPrio) { & $kb $Prio.limD } else { '' }), $(if ($conPrio) { & $kb $Prio.limU } else { '' }), $(if ($conPrio) { & $kb $Prio.usoD } else { '' }), $(if ($conPrio) { & $kb $Prio.usoU } else { '' }),
        (& $kb $tot.d), (& $kb $tot.u), (& $kb $cap.d), $(if ($top.Count) { "$($top[0].app) $(& $kb ($top[0].d + $top[0].u)) kb/s" } else { '' }), [string]$Prio.ahorro,
        $red, $(if ($red -eq 'wifi') { Nombre-Wifi } else { 'Datos del celular' }), $(if ($Proc.modo -eq 'monitor') { 'wifi' } elseif ($Red2.activa) { $Red2.masivo } else { 'celular' }), 'icmp') |
        ForEach-Object { ([string]$_) -replace '[;\r\n]', ' ' }
    try {
        Escribir-Partida $ArchPartidas 'partidas' 'hora;juego;app;prioridad;ping_ms;cola_ms;umbral_ms;normal_ms;destino;limite_bajada_kbps;limite_subida_kbps;demas_bajada_kbps;demas_subida_kbps;total_bajada_kbps;total_subida_kbps;capacidad_bajada_kbps;mas_uso;ahorro_celular;red_juego;nombre_red;red_demas;medida' ($fila -join ';') $true
    } catch { }
}
function Soltar-Selector {
    # Solo Wi-Fi fuera de partida: las descargas salen directo (si el cambio falló al terminar, se reintenta aquí).
    if ($Proc.modo -eq 'monitor' -and $Prio.puenteWifi -and $Red2.aplicado.masivo -and $Red2.aplicado.masivo -ne 'directo') { try { Poner-Selector 'masivo' 'directo' $false } catch { $Red2.aplicado.masivo = '?' } }
}
function Revisar-Prioridad {
    Capacidad-Medida
    $ahora = Get-Date; $Prio.fallo = ''
    $cel = $S.fase -eq 'conectado' -and $Proc.modo -eq 'celular'
    $soloWifi = $Proc.modo -eq 'monitor' -and [bool]$Prio.puenteWifi
    if (-not ($cel -or $soloWifi)) {
        # Si el canal se cae justo después de encender el Ahorro de datos, no se vuelve a usar en esta sesión.
        if ($Prio.ahorroPuesto -and $Prio.ahorroT -and ($ahora - $Prio.ahorroT).TotalSeconds -lt 15 -and -not $Prio.ahorroFalla) {
            $Prio.ahorroFalla = $true; $Prio.ahorro = 'apagado: el canal se cortó al encenderlo'
            Evento 'aviso' 'El canal con el celular se cortó justo después de encender el Ahorro de datos: no se usará en esta sesión'
        }
        $Prio.juego = $null; $Prio.nombre = $null; $Prio.ipJuego = $null; Terminar-Partida; Soltar-Selector; return
    }
    # El juego se busca aunque la prioridad esté apagada: así la partida queda registrada y se puede comparar.
    $j = Detectar-Juego
    if ($j) {
        if ($Prio.juego -ne $j.app) { Terminar-Partida; $Prio.juego = $j.app; $Prio.nombre = $j.nombre }
        $Prio.ipJuego = $j.ip; $Prio.ruta = $j.ruta
        $Prio.visto = $ahora
    } elseif ($Prio.juego -and ($ahora - $Prio.visto).TotalSeconds -gt 20) { $Prio.juego = $null; $Prio.nombre = $null; $Prio.ipJuego = $null }
    if (-not ($Prio.juego -or $E.modoJuego)) { Terminar-Partida; Soltar-Selector; return }
    # Al empezar la partida, el reparto de las dos redes se rehace en la próxima vuelta: hasta entonces no se activa el
    # limitador (se activaba y se soltaba enseguida).
    $recien = -not $Prio.partidaDesde
    if ($recien) { Empezar-Partida }
    $Red2.destinos = [object[]]@(@($Prio.ipJuego) + @('1.1.1.1', '8.8.8.8') | Where-Object { $_ } | Select-Object -Unique)
    if ($Prio.prueba -and $Prio.prueba.asinc.IsCompleted) {
        Liberar-Hilo $Prio.prueba; $Prio.prueba = $null
        if ($Prio.pruebaOk) { $Prio.ahorro = 'encendido' }
        elseif ($Prio.ahorroPuesto) {
            Poner-Ahorro $false; $Prio.ahorroFalla = $true; $Prio.ahorro = 'apagado: cortaba la conexión del PC'
            Evento 'aviso' "El Ahorro de datos del celular cortó la conexión del PC ($($Prio.pruebaError)); se apagó y no se usará en esta sesión"
        }
    }
    $redJ = Red-Compartida
    # La cola de la red del juego se anota en toda partida, aunque el limitador no haga falta.
    $q = Cola-Red $redJ
    if ($q) { $Prio.actual = $q.ping; $Prio.base = $q.base; $Prio.cola = $q.cola; $Prio.umbral = $q.umbral; $Prio.destino = $q.destino }
    # Toda partida por el celular lleva el Ahorro de datos (frena las descargas en segundo plano del propio celular), con o
    # sin la prioridad encendida.
    $quiere = $cel -and $redJ -eq 'celular' -and $Ajustes.prioAhorro -and -not $Prio.ahorroFalla
    if ($quiere -and -not $Prio.ahorroPuesto -and -not $Prio.ahorroIntento) { $Prio.ahorroIntento = $true; try { Poner-Ahorro $true } catch { $Prio.ahorro = "no se pudo encender: $($_.Exception.Message)" } }
    elseif (-not $quiere -and $Prio.ahorroPuesto) { try { Poner-Ahorro $false } catch { } }
    # Solo Wi-Fi: en partida las descargas pasan por el regulador del Wi-Fi (si falla, se reintenta en la próxima vuelta).
    if ($soloWifi -and $Ajustes.prioridad -and $Red2.aplicado.masivo -ne 'wifi-regulado') { try { Poner-Selector 'masivo' 'wifi-regulado' $true } catch { $Prio.fallo = "No se pudo pasar las descargas al regulador del Wi-Fi: $($_.Exception.Message)"; return } }
    # Comparten red si no hay dos redes, o si las demás apps o los torrents van por la misma red del juego. Una vez activa, la
    # prioridad sigue hasta que termina la partida: si las redes se separan, solo se suelta el límite.
    $separada = $cel -and $Red2.activa -and $Red2.juego -ne $Red2.masivo -and $Red2.juego -ne $Red2.descarga
    if ($recien -and $cel -and $Red2.activa) { Anotar-Partida; return }
    if ((Puente-De $redJ) -and $Ajustes.prioridad -and -not $separada) {
        if (-not $Prio.activoDesde) { Activar-Prioridad; $Prio.partidaPrio = $true }
        elseif ($Prio.soltado) { Limites-Iniciales; $Prio.partidaPrio = $true }
        Ajustar-Limite
    } elseif ($Prio.activoDesde -and ($Prio.limD -gt 0 -or $Prio.limU -gt 0)) { Soltar-Limite }
    Aplicar-Tope
    Anotar-Partida
}
function Serie-Segundos([string]$red) {
    # Una muestra por segundo de los últimos 2 min (la última de cada segundo), para la gráfica de Modo juego.
    $l = $Red2.muestras[$red]; if (-not $l) { return @() }
    $ahora = [DateTime]::Now; $por = [ordered]@{}
    foreach ($m in $l.ToArray()) { $s = [int][math]::Floor(($ahora - $m.t).TotalSeconds); if ($s -le 120) { $por[[string](120 - $s)] = [math]::Round([double]$m.v, 1) } }
    return @($por.Values)
}
function Estado-Prioridad {
    $p = Puente-De (Red-Compartida); $red = Red-Compartida
    return [ordered]@{
        disponible = [bool]$p; encendida = [bool]$Ajustes.prioridad; activa = [bool]$Prio.activoDesde; error = "$($Prio.error)$($Prio.fallo)"
        juego = $Prio.nombre; app = $Prio.juego; ip = $Prio.ipJuego; porModo = [bool]($E.modoJuego -and -not $Prio.juego)
        desde = $(if ($Prio.activoDesde) { $Prio.activoDesde.ToString('yyyy-MM-ddTHH:mm:ss') } else { $null })
        manual = [bool]($Ajustes.prioManual.d -gt 0 -or $Ajustes.prioManual.u -gt 0); limD = [math]::Round([double]$Prio.limD); limU = [math]::Round([double]$Prio.limU)
        usoD = [math]::Round([double]$Prio.usoD); usoU = [math]::Round([double]$Prio.usoU); conexiones = $(if ($p) { $p.Abiertas } else { 0 })
        base = $Prio.base; actual = $Prio.actual; cola = $Prio.cola; umbral = $Prio.umbral; recortes = [int]$Prio.recortes; ahorro = [string]$Prio.ahorro
        serie = @(Serie-Segundos $red)
        medido = $(if ($Prio.destino) { "ping ICMP a $($Prio.destino) por $(Nombre-Red $red)" } else { '' }); red = $red; capacidad = (Capacidad-Red $red); top = @(Top-Apps)
        soloWifi = [bool]($Proc.modo -eq 'monitor' -and $Prio.puenteWifi)
        partida = $(if ($Prio.partidaDesde) { [ordered]@{ juego = $Prio.partidaJuego; desde = $Prio.partidaDesde.ToString('yyyy-MM-ddTHH:mm:ss'); muestras = $Prio.pp.Count } } else { $null })
    }
}

# Hilos de ping ICMP: dejan en $Red2.muestras[red] una muestra @{ t, v (ms o -1), d (destino) }. Cada 2 min se prueban los
# destinos y los que no responden (muchos servidores de juego no contestan ping) se saltan; 5 por segundo en partida y 1
# por segundo fuera de ella.
function Icmp-Pc {
    param($Red2, $Hilos)
    $mudo = @{}; $i = 0
    while (-not $Hilos.parar -and $Red2.medirPc) {
        $t0 = [DateTime]::Now; $ip = [string]$Red2.ipWifi
        $lista = @(@($Red2.destinos) | Where-Object { $_ -and (-not $mudo[$_] -or $t0 -ge $mudo[$_]) })
        # Sin IP (el Wi-Fi se cayó) cada destino cuenta como perdido: así la red se ve caída y no queda pegada.
        if (-not $ip) { foreach ($d in @($Red2.destinos)) { $l = $Red2.muestras['wifi']; [void]$l.Add(@{ t = [DateTime]::Now; v = -1.0; d = [string]$d }); while ($l.Count -gt 900) { $l.RemoveAt(0) } }; Start-Sleep -Milliseconds 1000; continue }
        if (-not $lista.Count) { Start-Sleep -Milliseconds 1000; continue }
        $d = [string]$lista[$i % $lista.Count]; $i++
        $v = -1.0; try { $v = [TetherLibre.Icmp]::Enviar($ip, $d, 1000) } catch { }
        $l = $Red2.muestras['wifi']
        if ($v -lt 0 -and -not @($l.ToArray() | Where-Object { $_.d -eq $d -and [double]$_.v -ge 0 -and ($t0 - $_.t).TotalSeconds -le 120 }).Count -and
            @($l.ToArray() | Where-Object { $_.d -eq $d -and ($t0 - $_.t).TotalSeconds -le 120 }).Count -ge 2) { $mudo[$d] = $t0.AddMinutes(2) }
        [void]$l.Add(@{ t = [DateTime]::Now; v = $v; d = $d }); while ($l.Count -gt 900) { $l.RemoveAt(0) }
        $resto = $(if ($Red2.rapido) { 200 } else { 1000 }) - ([DateTime]::Now - $t0).TotalMilliseconds; if ($resto -gt 0) { Start-Sleep -Milliseconds ([int]$resto) }
    }
}
function Icmp-Celular {
    param($Red2, $Hilos, [string]$adb, [string[]]$prefijo)
    while (-not $Hilos.parar -and $Red2.medirCel) {
        # Una orden en el celular: prueba los destinos, se queda con los que responden y los mide en ronda durante 2 min.
        $rapido = [bool]$Red2.rapido; $pausa = if ($rapido) { '0.2' } else { '1' }
        # Sin comillas dobles dentro de la orden: van entre comillas en la línea de adb.exe y Windows las quitaría.
        $cmd = 'L=; for ip in ' + (@($Red2.destinos) -join ' ') + '; do ping -c 1 -W 1 $ip >/dev/null 2>&1 && L=$L\ $ip || echo S $ip x; done; echo L $L; [ ${#L} -eq 0 ] && sleep 10; ' +
            'fin=$(( $(date +%s) + 120 )); while [ ${#L} -gt 0 ] && [ $(date +%s) -lt $fin ]; do for ip in $L; do t=$(ping -c 1 -W 1 $ip 2>/dev/null | grep -o ''time[=<][0-9.]*''); echo S $ip ${t:-x}; sleep ' + $pausa + '; done; done; echo FIN'
        $psi = New-Object Diagnostics.ProcessStartInfo $adb
        $psi.Arguments = ((@($prefijo) + @('shell', ('"' + $cmd + '"'))) -join ' ')
        $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.CreateNoWindow = $true
        $t0 = [DateTime]::Now
        try { $p = [Diagnostics.Process]::Start($psi) } catch { Start-Sleep -Seconds 5; continue }
        # Los errores de adb se leen aparte (si nadie los lee, el proceso se queda esperando); el motor lo une a su grupo.
        $null = $p.StandardError.ReadToEndAsync(); $Red2.procCel = $p
        try {
            while ($null -ne ($ln = $p.StandardOutput.ReadLine())) {
                if ($Hilos.parar -or -not $Red2.medirCel -or [bool]$Red2.rapido -ne $rapido) { break }
                if ($ln -match '^S (\S+) (x|time[=<]([\d.]+))') {
                    $v = if ($Matches[3]) { [double]::Parse($Matches[3], [Globalization.CultureInfo]::InvariantCulture) } else { -1.0 }
                    $l = $Red2.muestras['celular']; [void]$l.Add(@{ t = [DateTime]::Now; v = $v; d = $Matches[1] }); while ($l.Count -gt 900) { $l.RemoveAt(0) }
                }
            }
        } finally { try { if (-not $p.HasExited) { $p.Kill() } } catch { }; $Red2.procCel = $null }
        if (([DateTime]::Now - $t0).TotalSeconds -lt 1) { Start-Sleep -Seconds 1 }
    }
}
function Metricas-Enlace([string]$k, [string[]]$solo = @()) {
    # Último minuto: mediana, p95, jitter (diferencia media entre muestras seguidas del mismo destino), pérdida y puntaje
    # (menor es mejor). $solo: los destinos que responden en las dos redes, para comparar lo mismo (el servidor del juego
    # suele estar mucho más lejos que 1.1.1.1; si solo una red lo alcanza, esa red parecería peor sin serlo).
    $x = Muestras-Vivas $k 60
    $l = @(if ($x) { $x.lista })
    if ($solo.Count) { $f = @($l | Where-Object { $solo -contains [string]$_.d }); if ($f.Count -ge 3) { $l = $f } }
    if ($x -and $x.min.Count) { $Red2['respondio' + $k] = $true }
    # Muestras sin ningún destino que responda: si esa red ya respondió en la sesión (p. ej. el Wi-Fi sin IP), está caída; si
    # nunca respondió (el operador filtra el ping), no se juzga por el ping.
    if ($l.Count -lt 3 -and $x -and $x.total -ge 3 -and -not $x.min.Count) {
        if ($Red2['respondio' + $k]) { return [ordered]@{ n = $x.total; mediana = $null; p95 = $null; jitter = $null; perdida = 100; puntaje = 1e6; caida = $true } }
        return [ordered]@{ n = $x.total; mediana = $null; p95 = $null; jitter = $null; perdida = 0; puntaje = 500; caida = $false; sinPing = $true }
    }
    if ($l.Count -lt 3) { return $null }
    $v = @($l | ForEach-Object { [double]$_.v }); $ok = @($v | Where-Object { $_ -ge 0 })
    $ult = @($v | Select-Object -Last 3); $caida = @($ult | Where-Object { $_ -ge 0 }).Count -eq 0
    $o = [ordered]@{ n = $v.Count; mediana = $null; p95 = $null; jitter = $null; perdida = [math]::Round(100 * ($v.Count - $ok.Count) / $v.Count, 1); puntaje = 1e6; caida = $caida }
    if ($ok.Count) {
        $orden = @($ok | Sort-Object)
        $o.mediana = $orden[[int][math]::Floor(($orden.Count - 1) / 2)]; $o.p95 = $orden[[int][math]::Floor(0.95 * ($orden.Count - 1))]
        # Entre destinos distintos la diferencia es la distancia entre ellos, no jitter: solo se comparan seguidas del mismo.
        $ant = @{}; $d = 0.0; $nd = 0
        foreach ($m in $l) { $dd = [string]$m.d; $vv = [double]$m.v; if ($vv -lt 0) { continue }
            if ($ant.ContainsKey($dd)) { $d += [math]::Abs($vv - $ant[$dd]); $nd++ }; $ant[$dd] = $vv }
        $o.jitter = [math]::Round($d / [math]::Max(1, $nd), 1)
        $o.puntaje = [math]::Round($o.p95 + 2 * $o.jitter + 25 * $o.perdida, 1)
    }
    return $o
}
function Nombre-Red([string]$k) { if ($k -eq 'wifi') { $t = if ($Proc.modo -eq 'monitor') { 'Wi-Fi' } else { $Red2.tipo }; return "$t $(Nombre-Wifi)".Trim() } else { return 'el celular' } }
function Limite-Alcanzado {
    $l = $E.limite; if (-not $l) { return $false }
    return (([double]$l.topeDia -gt 0 -and [double]$l.dia -ge [double]$l.topeDia) -or ([double]$l.topeMes -gt 0 -and [double]$l.mes -ge [double]$l.topeMes))
}
function Poner-Selector([string]$sel, [string]$tag, [bool]$mover = $true, [bool]$caida = $false) {
    # $caida: la red que se deja no responde; todo lo que seguía por ella se cierra, también lo del juego.
    if ($Red2.aplicado[$sel] -eq $tag) { return }
    $req = [Net.HttpWebRequest]::Create("http://127.0.0.1:$PuertoApi/proxies/$sel")
    $req.Method = 'PUT'; $req.Proxy = $null; $req.Timeout = 1500; $req.ContentType = 'application/json'
    $req.Headers.Add('Authorization', "Bearer $($Ses.api)")
    $b = [Text.Encoding]::UTF8.GetBytes("{`"name`":`"$tag`"}"); $req.ContentLength = $b.Length
    $st = $req.GetRequestStream(); $st.Write($b, 0, $b.Length); $st.Close()
    $req.GetResponse().Close()
    $Red2.aplicado[$sel] = $tag
    if ($caida -or ($sel -ne 'juego' -and $mover)) { Mover-Conexiones $sel $tag $caida }
}
function Mover-Conexiones([string]$sel, [string]$tag, [bool]$caida = $false) {
    # Un cambio de red no mueve las conexiones ya abiertas: las que descargan de verdad (1 Mb/s o más desde que se abrieron,
    # con al menos 1 MB) y siguen por la red anterior se cortan, y el programa las vuelve a abrir por la nueva. Las de los
    # juegos y las que casi no descargan nunca se tocan. Si la red anterior se cayó se cierran todas: ya no llevan nada, y
    # mientras siguen abiertas el programa cree que está conectado y espera minutos.
    try { $x = (Clash 'GET' '/connections') | ConvertFrom-Json } catch { return }
    $n = 0; $ahora = [DateTime]::UtcNow
    foreach ($c in @($x.connections)) {
        $ch = @($c.chains)
        if ($ch -notcontains $sel -or [string]$ch[0] -eq $tag) { continue }
        $app = if ($c.metadata.processPath) { Split-Path -Leaf ([string]$c.metadata.processPath) } else { '' }
        if ($caida) { try { [void](Clash 'DELETE' "/connections/$($c.id)"); $n++ } catch { }; continue }
        if ($app -and ($ProcesosJuego.ContainsKey($app) -or @($Ajustes.juegos) -contains $app -or $app -eq $Prio.juego)) { continue }
        # sing-box da la hora con nanosegundos; .NET lee hasta 7 decimales.
        $ini = [DateTimeOffset]::MinValue; if (-not [DateTimeOffset]::TryParse(([string]$c.start -replace '(\.\d{7})\d+', '$1'), [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$ini)) { continue }
        # Solo la bajada: una subida en vivo (p. ej. una transmisión) no se corta.
        $seg = [math]::Max(1.0, ($ahora - $ini.UtcDateTime).TotalSeconds); $baj = [double]$c.download
        if ($baj -lt 1MB -or $baj / $seg -lt 125000) { continue }
        try { [void](Clash 'DELETE' "/connections/$($c.id)"); $n++ } catch { }
    }
    $donde = if ($tag -eq 'wifi-regulado' -and $Proc.modo -eq 'monitor') { 'el regulador del Wi-Fi' } else { Nombre-Red $(if ($tag -like 'wifi*') { 'wifi' } else { 'celular' }) }
    if ($n -and $caida) { Evento 'info' "$n $(if ($n -eq 1) { 'conexión que seguía' } else { 'conexiones que seguían' }) por la red caída $(if ($n -eq 1) { 'se cerró' } else { 'se cerraron' }): los programas se reconectan por $donde" }
    elseif ($n) { Evento 'info' "$n $(if ($n -eq 1) { 'descarga' } else { 'descargas' }) de $(if ($sel -eq 'descarga') { 'torrents' } elseif ($sel -like 'app-*') { 'los programas con red elegida' } else { 'las demás apps' }) se reabren por $donde" }
}
function Trafico-Wifi {
    # Lo que este PC usó en el Wi-Fi o cable en los últimos 10 s (bytes/s, bajada + subida).
    $serie = if ($Proc.modo -eq 'monitor') { @($E.serie) } else { @($E.serieSal | ForEach-Object { $_.wifi }) }
    $n = $serie.Count; $s = 0.0; $k = 0
    for ($i = [math]::Max(0, $n - 10); $i -lt $n; $i++) { $y = $serie[$i]; if ($y) { $s += [double]$y.d + [double]$y.u; $k++ } }
    if (-not $k) { return 0 }; return $s / $k
}
function Revisar-Saturacion {
    # Otro equipo de la casa llena el Wi-Fi: la cola del Wi-Fi sube 10 s seguidos mientras este PC casi no lo usa. Antes de la
    # partida el juego pasa al celular (si está conectado y bien); solo con Wi-Fi se avisa. Se olvida tras 1 min normal.
    $q = Cola-Red 'wifi'; $ahora = Get-Date
    $lleno = $q -and $null -ne $q.cola10 -and $q.cola10 -gt 30 -and (Trafico-Wifi) -lt 125000
    if ($lleno) { if (-not $Red2.satDesde) { $Red2.satDesde = $ahora }; $Red2.satNormal = $null }
    elseif ($Red2.saturado) { if (-not $Red2.satNormal) { $Red2.satNormal = $ahora } elseif (($ahora - $Red2.satNormal).TotalSeconds -ge 60) { $Red2.satDesde = $null; $Red2.saturado = $false } }
    else { $Red2.satDesde = $null }
    if (-not $Red2.satDesde -or ($ahora - $Red2.satDesde).TotalSeconds -lt 10 -or $Red2.saturado) { return }
    $Red2.saturado = $true
    if (-not $Red2.satAviso -or ($ahora - $Red2.satAviso).TotalMinutes -ge 10) {
        $Red2.satAviso = $ahora
        $msg = if ($Prio.partidaDesde) { "Otro equipo está usando mucho $(Nombre-Red 'wifi') (cola de $([math]::Round([double]$q.cola10)) ms con este PC casi sin tráfico): el ping de la partida puede subir. En plena partida no se cambia de red." }
               elseif ($Proc.modo -eq 'celular' -and $Red2.activa) { "Otro equipo está usando mucho $(Nombre-Red 'wifi') (cola de $([math]::Round([double]$q.cola10)) ms con este PC casi sin tráfico): la próxima partida va por el celular." }
               else { "Otro equipo está usando mucho $(Nombre-Red 'wifi') (cola de $([math]::Round([double]$q.cola10)) ms con este PC casi sin tráfico): el ping de los juegos puede subir. Con los datos del celular conectados, la partida iría por el celular." }
        # Fuera de partida y sin el celular no hay nada que hacer: queda en el Registro sin avisar.
        if ($Prio.partidaDesde -or ($Proc.modo -eq 'celular' -and $Red2.activa)) { Alerta 'aviso' $msg 'juego' } else { Evento 'info' $msg }
    }
}
function Revisar-Redes {
    $Red2.error = ''
    $cel = $S.fase -eq 'conectado' -and $Proc.modo -eq 'celular'
    $soloWifi = $Proc.modo -eq 'monitor' -and [bool]$Prio.puenteWifi
    $ahora = Get-Date
    # Si aparece (o cambia) el Wi-Fi o cable mientras se usa el celular, se rehace la conexión, pero nunca en plena partida.
    if ($cel -and $Ajustes.dosRedes -and -not $Prio.partidaDesde -and ($ahora - $Red2.reconfT).TotalMinutes -ge 5) {
        $alt = Red-Alterna
        if ($alt -and $alt.nombre -ne $Red2.iface) { $Red2.reconfT = $ahora; Evento 'info' "Segunda red disponible: $($alt.tipo) $($alt.red). Se reparten las redes."; Reaplicar; return }
    }
    # Pings ICMP: el del Wi-Fi o cable sale desde su IP de ahora (si cambia, el hilo usa la nueva); el del celular, desde el celular.
    $Red2.rapido = [bool]$Prio.partidaDesde
    $Red2.ipWifi = if ($cel -and $Red2.iface) { [string](@(@($Redes.lista | Where-Object { $_.nombre -eq $Red2.iface }) | ForEach-Object { @($_.ipv4)[0] -replace '/.*$', '' }) | Select-Object -First 1) } elseif ($soloWifi) { $a = Red-Alterna; if ($a) { $a.ip } else { '' } } else { '' }
    # Ojo: @($null).Count es 1 en PowerShell; sin destinos los hilos de ping no miden nada.
    if (-not @(@($Red2.destinos) | Where-Object { $_ }).Count) { $Red2.destinos = [object[]]@('1.1.1.1', '8.8.8.8') }
    $Red2.medirPc = ([bool]$Red2.ipWifi -or ($cel -and [bool]$Red2.iface)) -and $Modulos.Contains('prioridad') -and (Cargar-Puente)
    # El ping del celular se mide siempre (1 por segundo fuera de partida): así su mínimo ya se conoce al empezar a jugar.
    $Red2.medirCel = $cel
    foreach ($h in @(@('hiloPc', 'medirPc'), @('hiloCel', 'medirCel'))) {
        $x = $Red2[$h[0]]; if ($x -and $x.asinc.IsCompleted) { Liberar-Hilo $x; $Red2[$h[0]] = $null; $x = $null }
        if ($Red2[$h[1]] -and -not $x) { $Red2[$h[0]] = $(if ($h[0] -eq 'hiloPc') { Iniciar-Hilo ${function:Icmp-Pc} @($Red2, $Hilos) } else { Iniciar-Hilo ${function:Icmp-Celular} @($Red2, $Hilos, $AdbExe, [string[]]@($S.prefijo)) }) }
    }
    # El ping del celular (adb) entra al grupo del motor: si el motor se cierra de golpe, no queda vivo.
    $pc = $Red2.procCel; if ($pc -and $Red2.procUnido -ne $pc.Id) { Unir-Grupo $pc; $Red2.procUnido = $pc.Id }
    if ($Red2.medirPc) { Revisar-Saturacion }
    if (-not ($cel -and $Red2.iface)) { $Red2.activa = $false; return }
    # Ancho de banda que se ha visto en la segunda red en esta sesión (sus contadores, sin pruebas que gasten datos). No
    # cambia la velocidad medida de ese Wi-Fi con «Medir velocidad».
    $x = @($Redes.lista | Where-Object { $_.nombre -eq $Red2.iface }) | Select-Object -First 1
    if ($x) {
        $Red2.capWifi = @{ d = [math]::Max([double]$Red2.capWifi.d, [double]$x.bajada); u = [math]::Max([double]$Red2.capWifi.u, [double]$x.subida) }
        $g = $Ajustes.capacidadWifi
        if (([double]$x.bajada -ge 250000 -and [double]$x.bajada -gt [double]$g.d) -or ([double]$x.subida -ge 62500 -and [double]$x.subida -gt [double]$g.u)) {
            $Ajustes.capacidadWifi = @{ d = [math]::Round([math]::Max([double]$g.d, $(if ([double]$x.bajada -ge 250000) { [double]$x.bajada } else { 0 }))); u = [math]::Round([math]::Max([double]$g.u, $(if ([double]$x.subida -ge 62500) { [double]$x.subida } else { 0 }))) }
            if (-not $Red2.capGuardada -or ($ahora - $Red2.capGuardada).TotalMinutes -ge 5) { $Red2.capGuardada = $ahora; Guardar-Ajustes }
        }
    }
    # La entrada y la salida de una partida reparten enseguida (no esperan la evaluación de cada 5 s ni el freno de 2 min).
    $cambioPartida = [bool]$Prio.partidaDesde -ne [bool]$Red2.enPartida
    if (-not $cambioPartida -and ($ahora - $Red2.evalT).TotalSeconds -lt 5) { return }
    $Red2.evalT = $ahora; $Red2.enPartida = [bool]$Prio.partidaDesde
    $mc = Muestras-Vivas 'celular' 60; $mw = Muestras-Vivas 'wifi' 60
    $comunes = [string[]]@(if ($mc -and $mw) { @($mc.min.Keys) | Where-Object { $mw.min.ContainsKey($_) } })
    $m = @{ celular = (Metricas-Enlace 'celular' $comunes); wifi = (Metricas-Enlace 'wifi' $comunes) }
    $Red2.metricas = $m
    if (-not $m.celular -or -not $m.wifi) { return }
    if (-not $Red2.activa) { $Red2.activaDesde = $ahora }
    $Red2.activa = $true
    $act = $Red2.juego; $otra = if ($act -eq 'wifi') { 'celular' } else { 'wifi' }
    $otraDe = { param($k) if ($k -eq 'wifi') { 'celular' } else { 'wifi' } }
    # Una red con tráfico de más de 20 KB/s en los últimos 10 s no está caída, está ocupada: con una descarga encima las
    # mediciones fallan por la cola, no por corte (si no, rebotaría entre redes).
    $trafico = { param($k) $n = $E.serieSal.Count
        for ($i = [math]::Max(0, $n - 10); $i -lt $n; $i++) { $y = $E.serieSal[$i][$k]; if ($y -and [double]$y.d -ge 20000) { return $true } }
        return $false }
    # Caída de verdad: 30 s sin una medición buena y sin tráfico (y la red activa hace al menos 60 s), o sin respuesta en la
    # última medición mientras la otra red reemplaza al juego por caída.
    $fuera = { param($k)
        if ($Red2.failover -and $k -eq $Red2.caidaRed) { return $true }
        # Un Wi-Fi o cable sin internet según Windows y que nunca respondió un ping no recibe tráfico (antes, 60 s a ciegas).
        if ($k -eq 'wifi' -and -not $Red2.respondiowifi -and -not @($Redes.lista | Where-Object { $_.nombre -eq $Red2.iface -and $_.conectividad -eq 'Internet' }).Count) { return $true }
        if (-not ($Red2.activaDesde -and ($ahora - $Red2.activaDesde).TotalSeconds -ge 60)) { return $false }
        $l = @($Red2.muestras[$k].ToArray() | Where-Object { [double]$_.v -ge 0 } | Select-Object -Last 1)
        if ($l.Count -and ($ahora - $l[0].t).TotalSeconds -le 30) { return $false }
        return -not (& $trafico $k) }
    $modo = [string]$Ajustes.modoRedes
    $cw = Capacidad-Red 'wifi'; $cc = $Ajustes.capacidad
    # El celular solo es la «más rápida» si el Wi-Fi está medido (lo visto en un Wi-Fi poco usado no es su velocidad).
    $rap = if ((Wifi-Medido) -and [double]$cc.d -gt 1.2 * [double]$cw.d) { 'celular' } else { 'wifi' }
    if ((& $fuera $rap) -and -not (& $fuera (& $otraDe $rap))) { $rap = & $otraDe $rap }
    if ($Prio.partidaDesde) {
        # En partida la red del juego queda fija; solo cambia si se cae del todo (y no vuelve hasta que termine).
        if ($m[$act].caida -and -not (& $trafico $act) -and -not $m[$otra].caida -and -not $Red2.failover) {
            $Red2.juego = $otra; $Red2.failover = $true; $Red2.caidaRed = $act
            Evento 'aviso' "La red del juego ($(Nombre-Red $act)) se cayó en plena partida: el juego sigue por $(Nombre-Red $otra) hasta que termine"
        }
    } else {
        # Si en la partida hubo cambio por caída, al terminar se puede volver enseguida a la mejor red.
        if ($Red2.failover) { $Red2.cambioT = [datetime]::MinValue; $Red2.failover = $false; $Red2.caidaRed = $null }
        if ($modo -eq 'compartir' -and -not $Ajustes.juegoCelular -and -not $Red2.saturado) {
            # Todo por la red más rápida (la de mayor velocidad conocida; si no se sabe, el Wi-Fi o cable). La otra, de respaldo.
            if ($rap -ne $act -and ((& $fuera $act) -or -not $Red2.elegida -or ($ahora - $Red2.cambioT).TotalSeconds -ge 120)) {
                $Red2.juego = $rap; $Red2.cambioT = $ahora
                $vel = { param($c) if ([double]$c.d -gt 0) { Texto-Vel ([double]$c.d) } else { 'sin medir' } }
                Evento 'info' "El juego y las descargas van por $(Nombre-Red $rap) (velocidad: $(Nombre-Red 'wifi') $(& $vel $cw), celular $(& $vel $cc)). El limitador frena las descargas si sube el ping del juego."
            }
            $Red2.elegida = $true
        } else {
            # Automático y Separadas: el juego por la red más estable (o siempre el celular, si así se eligió; o el celular si
            # otro equipo está llenando el Wi-Fi). Una red con más de 2 % de pérdida o jitter de más de 30 ms no se elige si
            # la otra está bien.
            $mala = { param($x) $x.caida -or $x.perdida -gt 2 -or $x.jitter -gt 30 }
            $mejor = if ($m.wifi.puntaje -lt $m.celular.puntaje) { 'wifi' } else { 'celular' }
            if ((& $mala $m[$mejor]) -and -not (& $mala $m[(& $otraDe $mejor)])) { $mejor = & $otraDe $mejor }
            $fijo = ($Ajustes.juegoCelular -or $Red2.saturado) -and -not $m.celular.caida
            if ($fijo) { $mejor = 'celular' }
            if ($mejor -ne $act) {
                $gana = $m[$act].puntaje - $m[$mejor].puntaje
                if ($fijo -or $m[$act].caida -or $gana -ge [math]::Max(15.0, 0.2 * $m[$act].puntaje)) { $Red2.veces = [int]$Red2.veces + 1 } else { $Red2.veces = 0 }
                if ($fijo -or ($Red2.veces -ge 3 -and ($m[$act].caida -or -not $Red2.elegida -or ($ahora - $Red2.cambioT).TotalMinutes -ge 10))) {
                    $Red2.juego = $mejor; $Red2.cambioT = $ahora; $Red2.veces = 0; $Red2.elegida = $true
                    $d = { param($k) $x = $m[$k]; if ($x.mediana -ne $null) { "ping $([math]::Round($x.mediana)) ms, p95 $([math]::Round($x.p95)) ms, jitter $($x.jitter) ms, pérdida $($x.perdida) %" } else { 'sin respuesta' } }
                    Evento 'info' "El juego va por $(Nombre-Red $mejor) ($(if ($Ajustes.juegoCelular) { 'elegido en Ajustes' } elseif ($Red2.saturado) { 'otro equipo está llenando el Wi-Fi' } else { & $d $mejor })); $(Nombre-Red $act): $(& $d $act)"
                }
            } else { $Red2.veces = 0; $Red2.elegida = $true }
        }
    }
    # Demás apps y torrents. Compartir: con el juego (el limitador las frena). Separadas, o «celular solo para el juego»: por
    # la otra red. Automático: por la red más rápida y, en partida, por la que no lleva el juego.
    $sep = $modo -eq 'separar' -or $Ajustes.juegoCelular -or $Red2.saturado -or ($modo -eq 'rapida' -and $Prio.partidaDesde)
    $mas = if ($modo -eq 'compartir' -and -not $sep) { $Red2.juego } elseif ($sep) { & $otraDe $Red2.juego } else { $rap }
    if ((& $fuera $mas) -and -not (& $fuera (& $otraDe $mas))) { $mas = & $otraDe $mas }
    if ($mas -eq 'celular' -and -not (& $fuera 'wifi') -and (Limite-Alcanzado)) { $mas = 'wifi' }
    # Sin rebotes: tras un cambio, las descargas no vuelven a cambiar de red en 2 min, salvo que la red actual se caiga o
    # empiece o termine una partida.
    if ($mas -ne $Red2.masivo -and $Red2.masT -and ($ahora - $Red2.masT).TotalSeconds -lt 120 -and -not (& $fuera $Red2.masivo) -and -not $cambioPartida) { $mas = $Red2.masivo }
    if ($mas -ne $Red2.masivo) { $Red2.masT = $ahora }
    $Red2.masivo = $mas
    # Torrents: con las demás descargas, salvo que no se permitan por el celular.
    $des = $mas
    if ($des -eq 'celular' -and $Ajustes.torrentCel -eq $false) { $des = 'wifi' }
    $Red2.descarga = $des
    # ¿Se cayó la red por la que va ahora ese selector? Si nunca respondió ping (hay redes que lo filtran) no se sabe: lo que
    # está abierto por ella no se cierra.
    $cae = { param($s2) $r = if ([string]$Red2.aplicado[$s2] -like 'wifi*') { 'wifi' } else { 'celular' }; [bool]$Red2['respondio' + $r] -and (& $fuera $r) }
    Poner-Selector 'dns' $(if ((& $fuera 'celular') -and -not (& $fuera 'wifi')) { 'wifi' } else { 'celular-directo' }) $false
    Poner-Selector 'juego' $(if ($Red2.juego -eq 'wifi') { 'wifi' } else { 'celular-directo' }) $true (& $cae 'juego')
    Poner-Selector 'descarga' $(if ($Red2.descarga -eq 'wifi') { $Red2.tagWifiM } else { 'celular' }) $true (& $cae 'descarga')
    Poner-Selector 'masivo' $(if ($Red2.masivo -eq 'wifi') { $Red2.tagWifiM } else { 'celular' }) $true (& $cae 'masivo')
    # Programas con red elegida: por esa red, salvo que esté caída y la otra no.
    foreach ($x in @($Red2.appSel)) {
        if (-not $x) { continue }
        $otraRed = & $otraDe $x.red
        $usarOtra = ((& $fuera $x.red) -and -not (& $fuera $otraRed)) -or ($x.red -eq 'celular' -and -not (& $fuera 'wifi') -and (Limite-Alcanzado))
        $antes = $Red2.aplicado[$x.sel]; $nuevo = if ($usarOtra) { $x.otra } else { $x.pref }
        Poner-Selector $x.sel $nuevo (-not $x.juego) (& $cae $x.sel)
        if ($x.red -eq 'celular' -and $antes -ne $nuevo -and -not (& $fuera 'celular') -and $Red2.aplicado[$x.sel] -eq $nuevo) {
            Evento 'info' $(if ($usarOtra) { 'Tope de datos del celular alcanzado: los programas fijados al celular van por el Wi-Fi o cable' } else { 'Los programas fijados al celular vuelven a los datos del celular' })
        }
    }
}
function Estado-Redes {
    return [ordered]@{
        encendida = [bool]$Ajustes.dosRedes; disponible = [bool]$Red2.iface; activa = [bool]$Red2.activa
        segunda = $(if ($Red2.iface) { [ordered]@{ nombre = $Red2.iface; tipo = $Red2.tipo; red = $Red2.red } } else { $null })
        juego = $Red2.juego; masivo = $Red2.masivo; descarga = $Red2.descarga; congelada = [bool]$Prio.partidaDesde; failover = [bool]$Red2.failover; elegida = [bool]$Red2.elegida
        celular = $Red2.metricas.celular; wifi = $Red2.metricas.wifi; capWifi = (Capacidad-Red 'wifi'); capCelular = $Ajustes.capacidad; error = [string]$Red2.error
        capWifiMedida = [bool]($Ajustes.capWifiRed[(Nombre-Wifi)] -and $Ajustes.capWifiRed[(Nombre-Wifi)].prueba)
        limite = [bool](Limite-Alcanzado); tope = [double]$Ajustes.topeDescargas; modo = [string]$Ajustes.modoRedes; juegoCelular = [bool]$Ajustes.juegoCelular; saturado = [bool]$Red2.saturado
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
    parar = { Terminar-Partida; $Red2.medirPc = $false; $Red2.medirCel = $false }
}
