# TetherLibre · módulo Seguridad: revisión de seguridad (firma digital y ubicación de cada programa que usó la red, y
# destinos comparados con listas públicas de malware y phishing) en segundo plano, cada 6 horas o al pedirla, con el
# resultado en diagnostico\revision-seguridad.json; y la vigilancia de la red cada minuto. Las listas quedan en $Revision
# (núcleo), donde Revisar-Destino compara cada conexión nueva.
function Revisor-Seguridad {
    param($Rev, $Hilos, [object[]]$programas, [string[]]$hosts, [string[]]$ips, [string[]]$conv, [string]$dirListas, [string]$salida, [string]$periodo)
    $utf8 = New-Object Text.UTF8Encoding $false
    $res = [ordered]@{ t = [DateTime]::Now.ToString('yyyy-MM-ddTHH:mm:ss'); periodo = $periodo; listas = @(); programas = @(); destinos = @(); senales = @(); resumen = '' }
    # 1) Listas (se bajan cada 12 h; si no hay internet se usa la última copia)
    [void][IO.Directory]::CreateDirectory($dirListas)
    $fuentes = @(
        @{ nombre = 'Feodo Tracker (servidores de control de botnets)'; archivo = 'feodo.txt'; url = 'https://feodotracker.abuse.ch/downloads/ipblocklist.txt'; tipo = 'ip' }
        @{ nombre = 'URLhaus vía malware-filter (dominios que reparten malware)'; archivo = 'urlhaus-filter.txt'; url = 'https://malware-filter.gitlab.io/malware-filter/urlhaus-filter-hosts.txt'; tipo = 'dominio' }
        @{ nombre = 'CERT Polska (dominios de estafa y malware)'; archivo = 'cert-pl.txt'; url = 'https://hole.cert.pl/domains/v2/domains.txt'; tipo = 'dominio' }
        @{ nombre = 'phishing-filter (dominios de phishing: OpenPhish, PhishTank, IPThreat)'; archivo = 'phishing-filter.txt'; url = 'https://malware-filter.gitlab.io/malware-filter/phishing-filter-hosts.txt'; tipo = 'dominio' }
        @{ nombre = 'IPsum (IP en 3 o más listas de ataques)'; archivo = 'ipsum-3.txt'; url = 'https://raw.githubusercontent.com/stamparm/ipsum/master/levels/3.txt'; tipo = 'ip' }
        @{ nombre = 'Spamhaus DROP (redes secuestradas o de delincuentes)'; archivo = 'spamhaus-drop.txt'; url = 'https://www.spamhaus.org/drop/drop_v4.json'; tipo = 'red' }
    )
    # Redes (CIDR) agrupadas por el primer número de la IP, para comparar rápido.
    function Num-Revisor([string]$ip) { $b = ([Net.IPAddress]$ip).GetAddressBytes(); return [long]$b[0] * 16777216 + [long]$b[1] * 65536 + [long]$b[2] * 256 + [long]$b[3] }
    # Pasa las líneas de una lista a las tablas y dice cuántas entradas válidas tenía.
    function Leer-Lista([string[]]$lineas, $f, $malIp, $malDom, $malRed) {
        $n = 0
        foreach ($l in $lineas) {
            $l = $l.Trim(); if (-not $l -or $l.StartsWith('#')) { continue }
            if ($f.tipo -eq 'ip') { if ($l -match '^(\d{1,3}(\.\d{1,3}){3})') { $malIp[$Matches[1]] = $f.nombre; $n++ } }
            elseif ($f.tipo -eq 'red') {
                if ($l -notmatch '(\d{1,3}(?:\.\d{1,3}){3})/(\d{1,2})' -or [int]$Matches[2] -lt 8 -or [int]$Matches[2] -gt 32) { continue }
                $tam = [long][math]::Pow(2, 32 - [int]$Matches[2]); $ini = [long]([math]::Floor((Num-Revisor $Matches[1]) / $tam) * $tam)
                $o = [int][math]::Floor($ini / 16777216); if (-not $malRed[$o]) { $malRed[$o] = New-Object Collections.ArrayList }
                [void]$malRed[$o].Add(@($ini, ($ini + $tam - 1), $f.nombre)); $n++
            }
            elseif ($l -match '^(?:(?:0\.0\.0\.0|127\.0\.0\.1)\s+)?([A-Za-z0-9._-]+\.[A-Za-z]{2,})$') { $d = $Matches[1].ToLower(); if ($d -notin @('localhost', 'localhost.localdomain')) { $malDom[$d] = $f.nombre; $n++ } }
        }
        return $n
    }
    $malIp = @{}; $malDom = @{}; $malRed = @{}; $listas = New-Object Collections.ArrayList
    foreach ($f in $fuentes) {
        if ($Hilos.parar) { return }
        $ruta = Join-Path $dirListas $f.archivo; $err = ''
        $viejo = -not (Test-Path $ruta) -or ((Get-Date) - (Get-Item $ruta).LastWriteTime).TotalHours -gt 12
        if ($viejo) {
            try {
                $q = [Net.HttpWebRequest]::Create($f.url); $q.Timeout = 30000; $q.ReadWriteTimeout = 30000; $q.UserAgent = 'TetherLibre'
                $q.AutomaticDecompression = [Net.DecompressionMethods]'GZip, Deflate'
                # Hasta 64 MB (la más grande ronda unos pocos MB): una respuesta enorme no llena la memoria del motor.
                $tope = 64MB; $rp = $q.GetResponse()
                try {
                    if ($rp.ContentLength -gt $tope) { throw 'La lista pesa más de 64 MB: se usa la copia anterior.' }
                    $sr = New-Object IO.StreamReader($rp.GetResponseStream()); $sb = New-Object Text.StringBuilder; $buf = New-Object char[] 65536
                    while (($r = $sr.Read($buf, 0, $buf.Length)) -gt 0) { [void]$sb.Append($buf, 0, $r); if ($sb.Length -gt $tope) { throw 'La lista pesa más de 64 MB: se usa la copia anterior.' } }
                    $txt = $sb.ToString()
                } catch { try { $q.Abort() } catch { }; throw }   # cortada a medias: la conexión no se reusa con el resto adentro
                finally { $rp.Close() }
                # Una página de error o un formato nuevo no reemplaza la copia buena: solo se guarda si trae entradas válidas.
                if ((Leer-Lista ($txt -split "`r?`n") $f @{} @{} @{}) -gt 0) { [IO.File]::WriteAllText("$ruta.tmp", $txt, $utf8); Move-Item -LiteralPath "$ruta.tmp" -Destination $ruta -Force }
                else { $err = 'La lista bajada no trae entradas válidas: se usa la copia anterior.' }
            } catch { $err = $_.Exception.Message }
        }
        $n = 0
        if (Test-Path $ruta) { $n = Leer-Lista ([IO.File]::ReadAllLines($ruta)) $f $malIp $malDom $malRed }
        $fecha = if (Test-Path $ruta) { (Get-Item $ruta).LastWriteTime.ToString('yyyy-MM-dd HH:mm') } else { '' }
        [void]$listas.Add([ordered]@{ nombre = $f.nombre; entradas = $n; actualizada = $fecha; error = $err })
    }
    $res.listas = $listas.ToArray()
    # 2) Destinos
    $dest = New-Object Collections.ArrayList
    foreach ($h in $hosts) {
        $x = $h.ToLower(); $hit = $null
        while ($x -and -not $hit) { if ($malDom.ContainsKey($x)) { $hit = $malDom[$x] }; $i = $x.IndexOf('.'); if ($i -lt 0) { break }; $x = $x.Substring($i + 1); if ($x.IndexOf('.') -lt 0) { break } }
        if ($hit) { [void]$dest.Add([ordered]@{ destino = $h; lista = $hit; nivel = 'riesgo' }) }
    }
    foreach ($ip in $ips) {
        $hit = $malIp[$ip]
        if (-not $hit -and $malRed.Count -and $ip -match '^\d{1,3}(\.\d{1,3}){3}$') { $nn = Num-Revisor $ip; foreach ($r in @($malRed[[int][math]::Floor($nn / 16777216)])) { if ($r -and $nn -ge $r[0] -and $nn -le $r[1]) { $hit = $r[2]; break } } }
        if ($hit) { [void]$dest.Add([ordered]@{ destino = $ip; lista = $hit; nivel = 'riesgo' }) }
    }
    $res.destinos = $dest.ToArray()
    # 3) Señales en las conexiones: puertos de minería de criptomonedas y de la red Tor
    $sen = New-Object Collections.ArrayList; $vistos = @{}
    $mineria = @(3333, 4444, 5555, 7777, 14433, 14444, 45700); $tor = @(9001, 9030, 9050, 9150)
    foreach ($c in $conv) {
        $p = $c -split '\|'; if ($p.Count -lt 5) { continue }
        $pt = 0; [void][int]::TryParse($p[2], [ref]$pt); $txt = ''
        $comun = $p[0] -match '(?i)^(brave|chrome|firefox|msedge|opera|vivaldi|qbittorrent|utorrent|bittorrent|transmission|deluge|tixati|shiru|steam|discord)\.exe$' -or $p[4] -match '(?i)tracker'
        if ($p[4] -match '(?i)(^|\.)(pool|xmr|monero|nicehash|minexmr|nanopool|2miners|f2pool|ethermine)\.' -or ($pt -in $mineria -and -not $comun)) { $txt = 'Conexión típica de minería de criptomonedas' }
        elseif ($pt -in $tor -and -not $comun) { $txt = 'Puerto de la red Tor' }
        if ($txt -and $p[3] -notin @('bittorrent') -and -not $vistos.ContainsKey("$($p[0])|$($p[1])|$pt")) {
            $vistos["$($p[0])|$($p[1])|$pt"] = 1
            [void]$sen.Add([ordered]@{ app = $p[0]; destino = "$($p[4]) ($($p[1]):$pt)"; motivo = $txt; nivel = 'revisar' })
        }
    }
    $res.senales = @($sen | Select-Object -First 100)
    # 4) Programas: firma digital y ubicación
    $prog = New-Object Collections.ArrayList
    foreach ($pr in $programas) {
        if ($Hilos.parar) { return }
        $ruta = [string]$pr.ruta; $mot = New-Object Collections.ArrayList; $firma = ''; $editor = ''; $nivel = 'normal'
        if ($ruta -and (Test-Path -LiteralPath $ruta -PathType Leaf)) {
            try {
                $sig = Get-AuthenticodeSignature -LiteralPath $ruta -ErrorAction Stop
                $firma = [string]$sig.Status
                if ($sig.SignerCertificate) { $editor = ([string]$sig.SignerCertificate.Subject -replace '^.*?CN=("?)([^,"]+)\1.*$', '$2') }
            } catch { $firma = 'no se pudo leer' }
            if ($firma -eq 'HashMismatch') { [void]$mot.Add('la firma no corresponde al archivo (fue modificado)'); $nivel = 'riesgo' }
            elseif ($firma -eq 'NotSigned' -and $ruta -match '(?i)\\Program Files\\WindowsApps\\') { $firma = 'Tienda de Microsoft (firma del paquete)' }
            elseif ($firma -eq 'NotSigned') { [void]$mot.Add('sin firma digital'); $nivel = 'revisar' }
            elseif ($firma -and $firma -ne 'Valid') { [void]$mot.Add("firma no válida ($firma)"); $nivel = 'revisar' }
        } elseif ($ruta) { $firma = 'archivo no encontrado' }
        else { continue }
        if ($ruta -match '(?i)\\AppData\\Local\\Temp\\|\\Windows\\Temp\\') { [void]$mot.Add('se ejecutó desde una carpeta temporal'); $nivel = 'riesgo' }
        elseif ($ruta -match '(?i)\\Downloads\\|\\Descargas\\|\\Users\\Public\\') { [void]$mot.Add('se ejecutó desde Descargas o una carpeta pública'); if ($nivel -eq 'normal') { $nivel = 'revisar' } }
        [void]$prog.Add([ordered]@{ app = [string]$pr.app; ruta = $ruta; firma = $firma; editor = $editor; mb = [math]::Round([double]$pr.bytes / 1048576, 1); nivel = $nivel; motivos = @($mot) })
    }
    $res.programas = @($prog | Sort-Object { @{ riesgo = 0; revisar = 1; normal = 2 }[$_.nivel] }, { - $_.mb })
    $nr = @($res.programas | Where-Object { $_.nivel -eq 'riesgo' }).Count + $res.destinos.Count
    $nv = @($res.programas | Where-Object { $_.nivel -eq 'revisar' }).Count + $res.senales.Count
    $sinListas = @($res.listas | Where-Object { $_.entradas -gt 0 }).Count -eq 0
    $res.resumen = if ($nr) { "$nr hallazgos de riesgo y $nv para revisar." } elseif ($nv) { "Ningún destino aparece en las listas de malware. $nv puntos para revisar." } else { 'Ningún destino aparece en las listas de malware y todos los programas que usaron la red están firmados.' }
    if ($sinListas) { $res.resumen += ' No se pudieron bajar las listas de malware: los destinos no se compararon.' }
    try { [IO.File]::WriteAllText($salida, (ConvertTo-Json -InputObject $res -Depth 6), $utf8) } catch { }
    # Las listas quedan en memoria para revisar cada conexión nueva en el momento.
    $Rev.malIp = $malIp; $Rev.malDom = $malDom; $Rev.malRed = $malRed
    $Rev.resultado = $res
}
function Revision-Actual {
    # El resultado de la última revisión con lo que el usuario bloqueó o marcó como seguro después: esos hallazgos pasan a
    # «bloqueado» o «seguro» y dejan de contar, sin esperar a la próxima revisión.
    $rr = $Revision.resultado
    if (-not $rr) { return $null }
    $seg = $Revision.seguros; if (-not $seg) { $seg = @{} }
    $copia = { param($o, [string]$n) $c = [ordered]@{}; foreach ($k in @($o.Keys)) { $c[$k] = $o[$k] }; if ($n) { $c.nivel = $n }; $c }
    $marca = { param([bool]$b, [string]$clave) if ($b) { 'bloqueado' } elseif ($seg.ContainsKey($clave.ToLower())) { 'seguro' } else { '' } }
    $dest = @($rr.destinos | ForEach-Object { & $copia $_ (& $marca (Destino-Bloqueado ([string]$_.destino) '') "destino|$($_.destino)") })
    $sen = @($rr.senales | ForEach-Object { $m = [regex]::Match([string]$_.destino, '^(.*) \((.+):(\d+)\)$'); & $copia $_ (& $marca (Destino-Bloqueado $m.Groups[1].Value $m.Groups[2].Value) "senal|$($_.app)|$($_.destino)") })
    $prog = @($rr.programas | ForEach-Object { & $copia $_ $(if ($_.nivel -ne 'normal') { & $marca (Bloqueo-Activo "programa|$($_.ruta)") "programa|$($_.ruta)" } else { '' }) })
    $todo = @(@($dest) + @($sen) + @($prog))
    $nb = @($todo | Where-Object { $_.nivel -eq 'bloqueado' }).Count; $ns = @($todo | Where-Object { $_.nivel -eq 'seguro' }).Count
    if (-not $nb -and -not $ns) { return $rr }
    $r = [ordered]@{}; foreach ($k in @($rr.Keys)) { $r[$k] = $rr[$k] }
    $r.destinos = $dest; $r.senales = $sen; $r.programas = $prog
    $nr = @(@($dest) + @($prog) | Where-Object { $_.nivel -eq 'riesgo' }).Count
    $nv = @($sen | Where-Object { $_.nivel -eq 'revisar' }).Count + @($prog | Where-Object { $_.nivel -eq 'revisar' }).Count
    $hechos = @(@(if ($nb) { "$nb ya bloqueados" }) + @(if ($ns) { "$ns marcados como seguros" })) -join ' y '
    $r.resumen = if ($nr) { "$nr hallazgos de riesgo y $nv para revisar ($hechos)." } elseif ($nv) { "$($hechos -replace '^(\d+)', '$1 hallazgos'). $nv puntos para revisar." } else { "$($hechos -replace '^(\d+)', '$1 hallazgos'): no queda nada pendiente." }
    if ([string]$rr.resumen -match 'No se pudieron bajar') { $r.resumen += ' No se pudieron bajar las listas de malware: los destinos no se compararon.' }
    return $r
}
function Clave-Segura([string]$k) { return $k.Length -le 600 -and $k -cmatch '^(destino|programa|senal)\|.' }
function Marcar-Seguro([string]$clave, [bool]$si) {
    # Un hallazgo marcado como seguro deja de contar en la revisión y su destino ya no avisa; se guarda en seguros.json.
    $clave = $clave.ToLower()
    if (-not (Clave-Segura $clave)) { throw 'hallazgo no válido' }
    if ($si) {
        if (-not $Revision.seguros.ContainsKey($clave) -and $Revision.seguros.Count -ge 2000) { throw 'ya hay 2000 hallazgos marcados como seguros' }
        $Revision.seguros[$clave] = (Get-Date).ToString('yyyy-MM-dd')
    } else { $Revision.seguros.Remove($clave) }
    Escribir-Texto (Join-Path $DirDatos 'seguros.json') (ConvertTo-Json -Compress -InputObject $Revision.seguros)
    Evento 'info' $(if ($si) { "Marcado como seguro: $($clave -replace '^\w+\|', '')" } else { "Ya no se trata como seguro: $($clave -replace '^\w+\|', '')" })
}
function Vigilar-Red {
    # Cada minuto: todas las conexiones del PC (también las entrantes y las que no pasan por el túnel), la puerta de enlace y
    # los DNS de cada red conectada se comparan con las listas ya bajadas. Avisa también si el Wi-Fi conectado es abierto.
    if ($E.vigilaT -and ((Get-Date) - $E.vigilaT).TotalSeconds -lt 60) { return }
    $E.vigilaT = Get-Date
    foreach ($r in @($Redes.lista)) {
        $w = $r.wifi; if (-not $w -or [string]$w.seguridad -notmatch '(?i)^(abierta|open)' -or $E.wifiAbierta[[string]$w.ssid]) { continue }
        $E.wifiAbierta[[string]$w.ssid] = 1
        Alerta 'seguridad' "El Wi-Fi «$($w.ssid)» es abierto (sin contraseña): cualquiera en esa red puede ver el tráfico que no va cifrado. Evita entrar a cuentas o usa los datos del celular." 'panel'
    }
    if (-not ($Revision.malIp.Count -or $Revision.malDom.Count -or $Revision.malRed.Count)) { return }
    try { [void](Expuesto) } catch { }
    $n = 0
    foreach ($c in @($E.conRemotas)) { if ($c.ip -and $c.ip -notmatch '^(0\.0\.0\.0|\*|::)$') { $n++; try { Revisar-Destino ([string]$c.programa) ([string]$c.ip) ([string]$c.ip) } catch { } } }
    foreach ($c in @($E.snap)) { $n++; try { Revisar-Destino ([string]$c.app) ([string]$c.host) ([string]$c.ip) } catch { } }
    foreach ($r in @($Redes.lista)) { foreach ($ip in @(@($r.puerta) + @($r.dns) | Where-Object { $_ })) { $n++; try { Revisar-Destino "la red «$(if ($r.red) { $r.red } else { $r.nombre })» (su DNS o puerta de enlace)" ([string]$ip) ([string]$ip) } catch { } } }
    $E.vigilancia = [ordered]@{ t = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss'); n = $n }
}
function Pedir-Revision {
    if ($Revision.hilo) { return }
    $per = Periodo '30d' $true
    $progs = @($per.apps.Keys | ForEach-Object { $o = $per.apps[$_]; @{ app = $_; ruta = [string]$o.r; bytes = [double]$o.u + [double]$o.d } } | Where-Object { $_.ruta })
    $hs = @($per.hosts.Keys | Where-Object { $_ -match '[A-Za-z]' -and $_ -notmatch '^\(' })
    $ips = New-Object Collections.Generic.HashSet[string]
    foreach ($o in @($per.hosts.Values)) { foreach ($i in @($o.ips)) { if ($i) { [void]$ips.Add([string]$i) } } }
    foreach ($o in @($per.conv.Values)) { if ($o.ip) { [void]$ips.Add([string]$o.ip) } }
    $cv = @($per.conv.Values | ForEach-Object { "$(@($_.apps)[0])|$($_.ip)|$($_.pt)|$($_.p)|$($_.h)" })
    $txtPer = if ($E.cargando) { 'hoy (el historial de 30 días todavía se está leyendo)' } else { 'últimos 30 días' }
    $Revision.estado = 'revisando'
    $Revision.hilo = Iniciar-Hilo ${function:Revisor-Seguridad} @($Revision, $Hilos, [object[]]$progs, [string[]]$hs, [string[]]@($ips), [string[]]$cv, (Join-Path $DirDatos 'listas'), (Join-Path $DirDiag 'revision-seguridad.json'), $txtPer)
}
function Revisar-Revision {
    $h = $Revision.hilo
    if ($h -and $h.asinc.IsCompleted) {
        try { [void]$h.ps.EndInvoke($h.asinc) } catch { Evento 'error' "La revisión de seguridad falló: $($_.Exception.Message)" }
        Liberar-Hilo $h; $Revision.hilo = $null; $Revision.estado = 'lista'; $Revision.prox = (Get-Date).AddHours(6)
        $rr = Revision-Actual
        if ($rr) {
            $graves = @(@($rr.destinos | Where-Object { $_.nivel -eq 'riesgo' } | ForEach-Object { "$($_.destino) ($($_.lista))" }) + @($rr.programas | Where-Object { $_.nivel -eq 'riesgo' } | ForEach-Object { "$($_.app): $(@($_.motivos) -join ', ')" }))
            if ($graves.Count) { Alerta 'seguridad' "Posible malware: $($rr.resumen) $(@($graves | Select-Object -First 3) -join ' · ')$(if ($graves.Count -gt 3) { ' …' })" 'exposicion?revision=1' }
            else { Evento 'info' "Revisión de seguridad: $($rr.resumen)" }
        }
    } elseif (-not $h -and (Get-Date) -ge $Revision.prox -and -not $E.modoJuego) { $Revision.prox = (Get-Date).AddHours(6); Pedir-Revision }
}

Registrar-Modulo @{
    rutas = @{
        'GET /api/seguridad' = { param($ctx, $q, $cuerpo) Json $ctx ([ordered]@{ estado = $(if ($Revision.hilo) { 'revisando' } else { $Revision.estado }); resultado = (Revision-Actual); seguros = [object[]]@($Revision.seguros.Keys | Sort-Object) }) }
        'POST /api/seguridad' = { param($ctx, $q, $cuerpo)
            # Con «seguro» marca o desmarca un hallazgo; sin él, pide una revisión.
            if ($null -ne $cuerpo.seguro) {
                if ($cuerpo.si -isnot [bool]) { Json $ctx @{ error = '«si» debe ser verdadero o falso' } 400; return }
                try { Marcar-Seguro ([string]$cuerpo.seguro) $cuerpo.si; Json $ctx @{ ok = $true } } catch { Json $ctx @{ error = $_.Exception.Message } 400 }; return
            }
            Pedir-Revision; Json $ctx @{ ok = $true } }
    }
    # Se miran cada segundo; Revisar-Revision solo trabaja al terminar el hilo o cada 6 horas, y Vigilar-Red cada minuto.
    tareas = @(
        @{ cada = 1; hacer = { $cronS = [Diagnostics.Stopwatch]::StartNew(); Revisar-Revision; Cronometrar 'Revisar-Revision' $cronS } }
        @{ cada = 1; hacer = { $cronS = [Diagnostics.Stopwatch]::StartNew(); Vigilar-Red; Cronometrar 'Vigilar-Red' $cronS } }
    )
    estado = { [ordered]@{ vigilancia = $E.vigilancia } }
    iniciar = { $x = A-Tabla (Leer-Json (Join-Path $DirDatos 'seguros.json')); if ($x -is [hashtable]) { foreach ($k in @($x.Keys)) { if ($Revision.seguros.Count -lt 2000 -and (Clave-Segura $k.ToLower())) { $Revision.seguros[$k.ToLower()] = [string]$x[$k] } } } }
}
