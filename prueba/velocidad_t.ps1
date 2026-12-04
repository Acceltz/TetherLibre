# Medir velocidad: el hilo de prueba contra un servidor falso (prueba/velocidad_falso.py), directo y por una entrada «mixed»
# de sing-box con usuario y clave (como medir-wifi / medir-celular). Con la clave mala no mide.
$ErrorActionPreference = 'Stop'
$f = [System.Management.Automation.Language.Parser]::ParseFile('/home/claude/kit/TetherLibre/scripts/modulos/velocidad.ps1', [ref]$null, [ref]$null)
. ([scriptblock]::Create($f.Find({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Prueba-Velocidad' }, $true).Extent.Text))
$script:fallas = 0; function Ver([string]$n, [bool]$c, $d = '') { if ($c) { "OK    $n" } else { $script:fallas++; "FALLA $n | $d" } }
$p = Start-Process python3 -ArgumentList '/home/claude/kit/TetherLibre/prueba/velocidad_falso.py' -RedirectStandardOutput /tmp/vf.port -PassThru; Start-Sleep 1
$puerto = (Get-Content /tmp/vf.port | Select-Object -First 1).Trim(); $ip = ((hostname -I) -split ' ')[0]
$base = "http://${ip}:$puerto"
$cfg = @{ log = @{ level = 'warn' }; inbounds = @(@{ type = 'mixed'; tag = 'medir-wifi'; listen = '127.0.0.1'; listen_port = 18931; users = @(@{ username = 'u'; password = 'c' }) }); outbounds = @(@{ type = 'direct'; tag = 'd' }) }
[IO.File]::WriteAllText('/tmp/vsb.json', (ConvertTo-Json $cfg -Depth 6)); $sb = Start-Process sing-box -ArgumentList 'run -c /tmp/vsb.json' -PassThru; Start-Sleep 1
foreach ($caso in @(@('directo', ''), @('por la entrada con clave', 'http://127.0.0.1:18931'))) {
    $V = [hashtable]::Synchronized(@{ estado = 'midiendo' }); Prueba-Velocidad $V $caso[1] 'u' 'c' $base
    Ver "$($caso[0]): mide bajada y subida" ($V.estado -eq 'listo' -and $V.d -gt 1e6 -and $V.u -gt 1e5) "$($V.estado) $($V.error) d=$($V.d) u=$($V.u)"
}
$V = [hashtable]::Synchronized(@{ estado = 'midiendo' }); Prueba-Velocidad $V 'http://127.0.0.1:18931' 'u' 'mala' $base
Ver 'clave mala: no mide y dice la causa de fondo' ($V.estado -eq 'error' -and $V.error -notmatch 'uno o varios|one or more') "$($V.estado) $($V.error)"
$V = [hashtable]::Synchronized(@{ estado = 'midiendo' }); Prueba-Velocidad $V '' 'u' 'c' "http://${ip}:1"
Ver 'servidor que no responde: error con la causa' ($V.estado -eq 'error' -and $V.error -and $V.error -notmatch 'uno o varios|one or more') $V.error
Stop-Process -Id $p.Id, $sb.Id -Force
"FALLAS: $script:fallas"
