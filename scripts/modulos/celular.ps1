# TetherLibre · módulo Celular. La conexión con el celular es del núcleo, que enciende $CelApps al conectar y lo apaga al detener.
# Consumo del celular por aplicación (datos móviles) desde que se conectó: lo que gastó TetherLibre (shell), lo que se
# compartió por anclaje o punto de acceso y lo de las apps del propio celular. Android lo lleva en netstats por UID.
function Lector-CelApps {
    param($CelApps, $Hilos, [string]$adb)
    function Correr-AdbApps([string[]]$a, [int]$ms) {
        $psi = New-Object Diagnostics.ProcessStartInfo $adb
        $psi.Arguments = (@($a) | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' '
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
        $p = [Diagnostics.Process]::Start($psi)
        $o = $p.StandardOutput.ReadToEndAsync(); [void]$p.StandardError.ReadToEndAsync()
        if (-not $p.WaitForExit($ms)) { try { $p.Kill() } catch { }; return $null }
        if ($o.Wait(2000)) { return $o.Result }; return $null
    }
    $especiales = @{ '-5' = 'Compartir datos (anclaje o punto de acceso)'; '-4' = 'Apps desinstaladas'; '0' = 'Sistema (root)'; '1000' = 'Sistema Android'
                     '1001' = 'Teléfono'; '1073' = 'Red de Android'; '2000' = 'TetherLibre (datos del PC)' }
    $prox = [DateTime]::MinValue
    while (-not $Hilos.parar) {
        if (-not $CelApps.activo -or -not $CelApps.serial -or [DateTime]::Now -lt $prox) { Start-Sleep -Milliseconds 1000; continue }
        $prox = [DateTime]::Now.AddSeconds(60)
        try {
            $ser = [string]$CelApps.serial
            if (-not $CelApps.nombres) {
                $n = @{}
                foreach ($l in ([string](Correr-AdbApps @('-s', $ser, 'shell', 'cmd package list packages -U') 15000) -split "`r?`n")) {
                    if ($l -match '^package:(\S+)\s+uid:(\d+)' -and -not $n.ContainsKey($Matches[2])) { $n[$Matches[2]] = $Matches[1] }
                }
                if ($n.Count) { $CelApps.nombres = $n }
            }
            $txt = Correr-AdbApps @('-s', $ser, 'shell', "dumpsys netstats --uid | grep -E ' uid=-?[0-9]+ set=| st='") 20000
            if ($null -eq $txt) { $CelApps.error = 'El celular no respondió a tiempo'; continue }
            $tot = @{}; $cur = $null
            foreach ($l in ($txt -split "`n")) {
                if ($l -match ' uid=(-?\d+) set=\w+ tag=(0x[0-9a-fA-F]+)') {
                    $uid = $Matches[1]; $tag = $Matches[2]; $cur = $null
                    if ($uid -ne '-1' -and $tag -eq '0x0' -and $l -match 'transports=\{0\}') { $cur = $uid }
                } elseif ($null -ne $cur -and $l -match 'st=\d+ rb=(\d+) rp=\d+ tb=(\d+)') {
                    $x = $tot[$cur]; if (-not $x) { $x = [Array]::CreateInstance([double], 2); $tot[$cur] = $x }
                    $x[0] += [double]$Matches[1]; $x[1] += [double]$Matches[2]
                }
            }
            if (-not $tot.Count) { $CelApps.error = 'Android no entregó el consumo por aplicación'; continue }
            if (-not $CelApps.base) { $CelApps.base = $tot }
            $base = $CelApps.base; $nom = $CelApps.nombres; $l2 = New-Object Collections.ArrayList
            foreach ($k in @($tot.Keys)) {
                $b = $base[$k]; $d = $tot[$k][0]; $u = $tot[$k][1]
                if ($b) { $d -= $b[0]; $u -= $b[1] }
                if ($d -lt 0) { $d = 0 }; if ($u -lt 0) { $u = 0 }
                if ($d + $u -le 0) { continue }
                $nombre = if ($especiales.ContainsKey($k)) { $especiales[$k] } elseif ($nom -and $nom.ContainsKey($k)) { $nom[$k] } else { "UID $k" }
                if ($nombre -eq "UID $k" -and [long]$k -ge 100000) {
                    # Otro perfil del celular: 999 son las apps gemelas de algunos fabricantes; el resto, otro usuario o el espacio privado.
                    $usr = [math]::Floor([long]$k / 100000); $base0 = [string]([long]$k % 100000)
                    $nb = if ($especiales.ContainsKey($base0)) { $especiales[$base0] } elseif ($nom -and $nom.ContainsKey($base0)) { $nom[$base0] } else { "UID $base0" }
                    $nombre = if ($usr -eq 999) { "$nb (app gemela)" } else { "$nb (perfil $usr)" }
                }
                [void]$l2.Add([ordered]@{ uid = [int]$k; app = $nombre; d = $d; u = $u })
            }
            $CelApps.lista = @($l2 | Sort-Object { - ($_.d + $_.u) } | Select-Object -First 12)
            $CelApps.t = [DateTime]::Now.ToString('HH:mm'); $CelApps.error = ''
        } catch { $CelApps.error = $_.Exception.Message }
    }
}

Registrar-Modulo @{
    # El lector vive en su hilo; si terminó (o al arrancar) se vuelve a lanzar, como antes en Asegurar-Hilos.
    tareas = @(@{ cada = 1; hacer = { $cronC = [Diagnostics.Stopwatch]::StartNew(); if (-not $Hilos.celApps -or $Hilos.celApps.asinc.IsCompleted) { Liberar-Hilo $Hilos.celApps; $Hilos.celApps = Iniciar-Hilo ${function:Lector-CelApps} @($CelApps, $Hilos, $AdbExe) }; Cronometrar 'Lector-CelApps' $cronC } })
    estado = { [ordered]@{ celApps = [ordered]@{ activo = [bool]$CelApps.activo; t = [string]$CelApps.t; error = [string]$CelApps.error; lista = @($CelApps.lista) } } }
    diagnostico = { [ordered]@{
        celApps = [ordered]@{ activo = [bool]$CelApps.activo; t = [string]$CelApps.t; error = [string]$CelApps.error
            lista = @($CelApps.lista | ForEach-Object { "$($_.app): $([math]::Round(($_.d + $_.u) / 1048576, 1)) MB (bajada $([math]::Round($_.d / 1048576, 1)), subida $([math]::Round($_.u / 1048576, 1)))" }) }
    } }
}
