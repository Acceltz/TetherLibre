$env:ProgramData = "/home/claude/prueba/pd"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/off/raiz'"))
$i2 = $src.IndexOf('$ProcesosJuego = @{'); $f2 = $src.IndexOf('function Destino-Valido')
Invoke-Expression $src.Substring($i2, $f2 - $i2)
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
New-Item -ItemType Directory -Force $DirDatos | Out-Null
foreach ($h in '104.160.136.3','dynamodb.us-east-1.amazonaws.com','1.1.1.1; rm -rf /','$(reboot)','a b','999.1.1.1','x" && reboot') { "{0,-34} valido={1}" -f $h, (Destino-Valido $h) }
# Simula ping desde el celular
[IO.File]::WriteAllText((Join-Path $DirDatos 'ping-lol-lan.txt'), "PING 104.160.136.3 (104.160.136.3) 56(84) bytes of data.`n64 bytes from 104.160.136.3: icmp_seq=1 ttl=52 time=61.2 ms`n64 bytes from 104.160.136.3: icmp_seq=2 ttl=52 time=58.9 ms`n64 bytes from 104.160.136.3: icmp_seq=4 ttl=52 time=70.4 ms`n")
$Pings['lol-lan'] = @{ id='lol-lan'; host='104.160.136.3'; estado='midiendo'; inicio=(Get-Date); desde='celular'; archivo=(Join-Path $DirDatos 'ping-lol-lan.txt'); proc=[pscustomobject]@{ HasExited=$true; Id=0 } }
# Ping desde el PC (en la nube ICMP puede no estar permitido)
$Proc.modo = 'monitor'
$E.snap = @([ordered]@{ app='VALORANT-Win64-Shipping.exe'; red='udp'; ip='8.8.8.8'; puerto='7001' }, [ordered]@{ app='chrome.exe'; red='udp'; ip='1.2.3.4'; puerto='443' })
"medir propio invalido: " + (Medir-Juegos ([pscustomobject]@{ host='1.1.1.1; reboot' }))
[void](Medir-Juegos ([pscustomobject]@{ ids=@('lol-na','vivo-8.8.8.8','inexistente') }))
Start-Sleep -Seconds 3; Avanzar-Pings
ConvertTo-Json -InputObject (Lista-Juegos) -Depth 6 -Compress
