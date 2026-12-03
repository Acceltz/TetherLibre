$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$i = $src.IndexOf('function Atender-Cola'); $j = $src.IndexOf('$proximo = [DateTime]::UtcNow', $i)
$E = @{}
function Atender($ctx) { $b = [Text.Encoding]::UTF8.GetBytes('ok'); $ctx.Response.OutputStream.Write($b,0,2); $ctx.Response.Close(); $script:atendidas++ }
function Json($c,$o,$n){}
function Revisar-Diferidas {}; function Cronometrar {}
$script:atendidas = 0
$oyente = New-Object Net.HttpListener; $oyente.Prefixes.Add('http://127.0.0.1:47899/'); $oyente.Start()
$tarea = $oyente.GetContextAsync()
Invoke-Expression $src.Substring($i, $j - $i)
$jobs = 1..3 | % { [Net.Http.HttpClient]::new().GetStringAsync('http://127.0.0.1:47899/x') }
Start-Sleep -Milliseconds 300
for ($k=0;$k -lt 10;$k++){ Atender-Cola; Start-Sleep -Milliseconds 50 }
"atendidas=$script:atendidas respuestas=$(($jobs | % { $_.Result }) -join ',')"
$oyente.Stop()
