$env:ProgramData = "/home/claude/prueba/pd"
$env:SystemRoot = "/tmp/sinwin"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/off/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$i2 = $src.IndexOf('# ======================= Ping de juegos'); $f2 = $src.IndexOf('# ======================= Exposición del PC')
Invoke-Expression $src.Substring($i2, $f2 - $i2)
$ModuloCargando = 'juegos'; . /home/claude/kit/TetherLibre/scripts/modulos/juegos.ps1; $ModuloCargando = ''; $null = Llamar-Modulos 'iniciar'
"Referencias: $(@(Referencias-Juegos).Count) | candidatos inválidos: " + @(Referencias-Juegos | % { $_.candidatos } | ? { -not (Destino-Valido $_) }).Count
# --- celular simulado ---
$AdbExe = '/home/claude/prueba/fakeadb.sh'; $Proc.modo = 'celular'; $S.fase = 'conectado'; $S.prefijo = @('-s', 'ABC123')
Iniciar-Ping 'prueba-cel' @('10.0.0.1', '104.160.159.251') $null $false
$t0 = Get-Date; while (-not $Pings['prueba-cel'].listo -and ((Get-Date) - $t0).TotalSeconds -lt 20) { Start-Sleep -Milliseconds 200 }; Avanzar-Pings
'CEL medir: ' + (ConvertTo-Json -InputObject (Con-Resultado ([ordered]@{ id = 'prueba-cel' })) -Depth 5 -Compress)
'Elegido: ' + $Elegido['prueba-cel']
Iniciar-Ping 'prueba-vivo' @('10.0.0.1', '104.160.131.146') $null $true
Start-Sleep -Seconds 6
'CEL vivo (6 s): ' + (ConvertTo-Json -InputObject (Con-Resultado ([ordered]@{ id = 'prueba-vivo' })) -Depth 5 -Compress)
Parar-Ping 'prueba-vivo'; Start-Sleep -Milliseconds 800; Avanzar-Pings
'tras parar: listo=' + $Pings['prueba-vivo'].listo
# --- PC con respaldo HTTPS a un servidor local ---
$Proc.modo = 'monitor'; $S.fase = 'detenido'
Iniciar-Ping 'prueba-web' @('10.255.255.1') 'http://127.0.0.1:8765/' $false
$t0 = Get-Date; while (-not $Pings['prueba-web'].listo -and ((Get-Date) - $t0).TotalSeconds -lt 30) { Start-Sleep -Milliseconds 200 }; Avanzar-Pings
'PC respaldo: ' + (ConvertTo-Json -InputObject (Con-Resultado ([ordered]@{ id = 'prueba-web' })) -Depth 5 -Compress)
# --- API ---
"vivo inexistente: " + (Vivo-Juego ([pscustomobject]@{ id = 'nada'; activo = $true }))
"medir propio inválido: " + (Medir-Juegos ([pscustomobject]@{ host = '1.1.1.1; reboot' }))
$j = Lista-Juegos; "lista: refs=$($j.referencias.Count) desde=$($j.medidoDesde)"
'diag pings: ' + (ConvertTo-Json -InputObject @(Resumen-Pings) -Depth 4 -Compress).Substring(0, 300)
