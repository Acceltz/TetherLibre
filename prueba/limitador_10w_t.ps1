# Limitador del juego (10w) con reloj propio: 5 min de partida simulada con cola, línea y ping variable. No debe dejar a las demás
# apps en el mínimo cuando la cola no es de ellas, y sí debe frenarlas cuando lo es.
$kit = '/home/claude/kit/TetherLibre'; $script:fallas = 0; $script:fondo = 0.4
function Ver([string]$n, $ok, $det = '') { if ($ok) { "OK    $n | $det" } else { $script:fallas++; "FALLA $n | $det" } }
$rel = [datetime]'2026-12-24T20:00:00'; $script:ah = $rel; $script:evs = 0
function Get-Date { $script:ah }
$t = Get-Content "$kit/scripts/modulos/prioridad.ps1" -Raw; $a = [Management.Automation.Language.Parser]::ParseInput($t, [ref]$null, [ref]$null)
foreach ($f in $a.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text.Replace('[DateTime]::Now', '(Get-Date)'))) }
function Evento($k, $m) { if ($m -like '*no lo causan*') { $script:evs++ } }; function Red-Compartida { 'celular' }; function Nombre-Red { 'cel' }; function Top-Apps { @() }
function Correr([string]$n, [double]$cap, [double]$jit, [double]$capReal, [double]$otro) {
    $r = [Random]::new(7); $script:ah = $rel; $script:evs = 0
    $script:Ajustes = @{ prioManual = @{ d = 0; u = 0 }; capacidad = @{ d = $cap; u = $cap / 4 }; capWifiRed = @{}; capacidadWifi = @{ d = 0; u = 0 }; topeDescargas = 0 }
    $script:p = [pscustomobject]@{ Bajados = 0.0; Subidos = 0.0; Bajada = [pscustomobject]@{ Tasa = 0 }; Subida = [pscustomobject]@{ Tasa = 0 } }
    ${function:script:Puente-De} = { $script:p }
    $script:Prio = @{ juego = 'x'; nombre = 'x'; altas = [Collections.ArrayList]::new(); usoD = 0; usoU = 0 }; $script:Proc = @{ modo = 'celular' }; $script:Red2 = @{ muestras = @{ celular = [Collections.ArrayList]::new() }; capWifi = @{} }
    Activar-Prioridad; $cola = 0.0; $sd = 0.0; $sq = 0.0; $k = 0; $lento = 0
    foreach ($s in 1..300) {
        $lim = [double]$script:p.Bajada.Tasa; $pide = if ($s -le 30) { 1e4 } elseif ($lim -gt 0) { $lim } else { 1e9 }
        foreach ($i in 1..5) {
            $entra = [math]::Min($pide, 3 * $capReal) * 0.2; $cola = [math]::Max(0, $cola + $entra - $capReal * 0.2); $cola = [math]::Min($cola, $capReal * $script:fondo)
            $script:p.Bajados += [math]::Min($pide, $capReal) * 0.2
            $v = 35 + 1000 * $cola / $capReal + $jit * $r.NextDouble() + $(if ($s -gt 60) { $otro } else { 0 })
            if ($v -gt 1000) { $v = -1.0 }   # el ping vence al segundo: cuenta como perdido
            $script:ah = $script:ah.AddMilliseconds(200); [void]$script:Red2.muestras.celular.Add(@{ t = $script:ah; d = '1.1.1.1'; v = $v }); if ($script:Red2.muestras.celular.Count -gt 900) { $script:Red2.muestras.celular.RemoveAt(0) }
        }
        Ajustar-Limite
        if ($s -gt 45) { $k++; $sd += [math]::Min($pide, $capReal); $sq += 1000 * $cola / $capReal; if ([math]::Min($pide, $capReal) -lt 0.3 * $capReal) { $lento++ } }
    }
    return @{ demas = [math]::Round($sd / $k * 8e-6, 1); cola = [math]::Round($sq / $k); lento = [int](100 * $lento / $k); pausas = $script:evs }
}
$x = Correr '' 5e6 90 5e6 0; Ver 'ping que varía 90 ms sin cola: las demás conservan más de la mitad de 40 Mb/s (antes, 4)' ($x.demas -gt 20 -and $x.lento -lt 20) "$($x.demas) Mb/s, $($x.lento) % casi sin red"
$x = Correr '' 5e6 5 2e6 0; Ver 'cola real: las frena y el juego queda sin cola' ($x.cola -lt 20 -and $x.demas -lt 16) "$($x.cola) ms, $($x.demas) Mb/s"
$x = Correr '' 5e6 90 2e6 0; Ver 'cola real con ping que varía: la cola sigue controlada' ($x.cola -lt 40) "$($x.cola) ms, $($x.demas) Mb/s"
$x = Correr '' 5e6 10 5e6 60; Ver 'otro equipo sube el ping 60 ms: suelta a las demás tras comprobar que no son ellas' ($x.pausas -ge 1 -and $x.demas -gt 25) "$($x.pausas) pausas, $($x.demas) Mb/s"
$script:fondo = 1.5; $x = Correr '' 5e6 10 2e6 80; Ver 'cola propia de 1,5 s con ping perdido y ping ajeno: la sigue frenando' ($x.cola -lt 150) "$($x.cola) ms, $($x.demas) Mb/s, $($x.pausas) pausas"
"FALLAS: $script:fallas"
