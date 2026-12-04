# Desde 10n las dos redes se miden con ping ICMP (hilos Icmp-Pc e Icmp-Celular, ver prioridad_10n_t): aquí, las métricas de
# cada red con destinos que responden y uno mudo (no cuenta como pérdida).
param([int]$puertoApi)
$f = [Management.Automation.Language.Parser]::ParseFile('/home/claude/kit/TetherLibre/scripts/modulos/prioridad.ps1', [ref]$null, [ref]$null)
foreach ($n in @('Muestras-Vivas', 'Metricas-Enlace')) { . ([scriptblock]::Create($f.Find({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq $n }, $true).Extent.Text)) }
$Red2 = @{ muestras = @{ celular = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); wifi = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)) } }
for ($k = 40; $k -ge 1; $k--) { [void]$Red2.muestras.celular.Add(@{ t = [DateTime]::Now.AddSeconds(-$k); v = 45 + ($k % 4); d = '1.1.1.1' }); [void]$Red2.muestras.celular.Add(@{ t = [DateTime]::Now.AddSeconds(-$k); v = -1; d = '104.160.131.1' }) }
for ($k = 40; $k -ge 1; $k--) { [void]$Red2.muestras.wifi.Add(@{ t = [DateTime]::Now.AddSeconds(-$k); v = $(if ($k % 10 -eq 0) { -1 } else { 20 }); d = '8.8.8.8' }) }
$c = Metricas-Enlace 'celular'; $w = Metricas-Enlace 'wifi'
"celular: n=$($c.n) mediana=$($c.mediana) pérdida=$($c.perdida) % (el destino mudo no cuenta) | $(if ($c.n -eq 40 -and $c.perdida -eq 0) { 'OK' } else { 'FALLA' })"
"wifi: n=$($w.n) pérdida=$($w.perdida) % | $(if ($w.perdida -eq 10) { 'OK' } else { 'FALLA' })"
