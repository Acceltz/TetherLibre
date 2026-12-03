# Regulador de la prioridad del juego: velocidad con y sin límite, reparto entre conexiones y cierre a medias.
param([int]$puertoCel)
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$i = $src.IndexOf("`$CodigoPuente = @'"); $f = $src.IndexOf("'@", $i)
Add-Type -TypeDefinition $src.Substring($i + 18, $f - $i - 18) -Language CSharp
$p = New-Object TetherLibre.Puente $puertoCel
function Bajar([int]$seg) {
    $c = New-Object Net.Sockets.TcpClient; $c.Connect('127.0.0.1', $p.Puerto); $s = $c.GetStream(); $s.Write([byte[]](66), 0, 1)
    $b = New-Object byte[] 65536; $n = 0; $sw = [Diagnostics.Stopwatch]::StartNew(); $s.ReadTimeout = 3000
    try { while ($sw.Elapsed.TotalSeconds -lt $seg) { $k = $s.Read($b, 0, $b.Length); if ($k -le 0) { break }; $n += $k } } catch { }
    $c.Close(); return [math]::Round($n / $sw.Elapsed.TotalSeconds / 1MB, 2)
}
"sin límite: $(Bajar 2) MB/s"
$p.Bajada.Tasa = 1MB
"límite 1 MB/s: $(Bajar 4) MB/s"
$p.Bajada.Tasa = 256KB
"límite 256 KB/s: $([math]::Round((Bajar 4) * 1024)) KB/s"
# Dos conexiones a la vez comparten el mismo límite.
$p.Bajada.Tasa = 1MB
$j = 1..2 | ForEach-Object { Start-ThreadJob -ArgumentList $p.Puerto -ScriptBlock { param($pt)
    $c = New-Object Net.Sockets.TcpClient; $c.Connect('127.0.0.1', $pt); $s = $c.GetStream(); $s.Write([byte[]](66), 0, 1)
    $b = New-Object byte[] 65536; $n = 0; $sw = [Diagnostics.Stopwatch]::StartNew(); $s.ReadTimeout = 3000
    try { while ($sw.Elapsed.TotalSeconds -lt 4) { $k = $s.Read($b, 0, $b.Length); if ($k -le 0) { break }; $n += $k } } catch { }
    $c.Close(); [math]::Round($n / $sw.Elapsed.TotalSeconds / 1MB, 2) } }
$r = $j | Wait-Job | Receive-Job
"dos conexiones con 1 MB/s en total: $($r -join ' + ') = $([math]::Round(($r | Measure-Object -Sum).Sum, 2)) MB/s"
# Subida limitada y cierre a medias: el cliente manda 2 MB, cierra su lado y debe recibir la respuesta completa.
$p.Subida.Tasa = 1MB
$c = New-Object Net.Sockets.TcpClient; $c.Connect('127.0.0.1', $p.Puerto); $s = $c.GetStream()
$sw = [Diagnostics.Stopwatch]::StartNew()
$s.Write([byte[]](69), 0, 1); $d = New-Object byte[] (2MB); $s.Write($d, 0, $d.Length); $c.Client.Shutdown([Net.Sockets.SocketShutdown]::Send)
$s.ReadTimeout = 8000; $b = New-Object byte[] 64; $k = $s.Read($b, 0, 64); $c.Close()
"subida 2 MB con 1 MB/s: el celular recibió $([Text.Encoding]::ASCII.GetString($b, 0, $k)) bytes en $([math]::Round($sw.Elapsed.TotalSeconds, 1)) s"
Start-Sleep -Milliseconds 500
"conexiones abiertas al final: $($p.Abiertas) | contadores: bajados $([math]::Round($p.Bajados / 1MB, 1)) MB, subidos $([math]::Round($p.Subidos / 1MB, 1)) MB | error: '$($p.Error)'"
$p.Detener()
