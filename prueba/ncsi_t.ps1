$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$i = $src.IndexOf('$RespuestaNcsi = {'); $j = $src.IndexOf('# El consumo del celular por aplicación')
Invoke-Expression $src.Substring($i, $j - $i)
$Hilos = [hashtable]::Synchronized(@{ parar = $false })
$oy = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $oy.Start(); $port = $oy.LocalEndpoint.Port
$pool = [runspacefactory]::CreateRunspacePool(1, 2); $pool.Open()
$ps = [powershell]::Create(); $ps.RunspacePool = $pool; [void]$ps.AddScript($RespuestaNcsi).AddArgument($oy).AddArgument($Hilos); $as = $ps.BeginInvoke()
$cfg = @{ log = @{ level = 'warn' }; inbounds = @(@{ type = 'mixed'; tag = 'in'; listen = '127.0.0.1'; listen_port = 18080 })
  outbounds = @(@{ type = 'block'; tag = 'celular' }, @{ type = 'direct'; tag = 'local' })
  route = @{ rules = @(@{ action = 'sniff' }, [ordered]@{ domain = @('www.msftconnecttest.com'); action = 'route'; outbound = 'local'; override_address = '127.0.0.1'; override_port = $port }); final = 'celular' } } | ConvertTo-Json -Depth 8
Set-Content /tmp/ncsi.json $cfg
$sb = Start-Process /tmp/sing-box-1.14.7-linux-amd64/sing-box -ArgumentList 'run','-c','/tmp/ncsi.json' -PassThru -RedirectStandardError /tmp/sb.err
Start-Sleep 2
"respuesta: " + (& curl -s -m 5 -x http://127.0.0.1:18080 http://www.msftconnecttest.com/connecttest.txt)
"otro dominio (debe fallar): " + (& curl -s -m 5 -o /dev/null -w '%{http_code}' -x http://127.0.0.1:18080 http://example.com/)
Stop-Process $sb.Id; $Hilos.parar = $true; Start-Sleep 1.5; "hilo terminado: $($as.IsCompleted)"
