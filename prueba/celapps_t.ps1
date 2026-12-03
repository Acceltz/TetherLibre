$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$CelApps = [hashtable]::Synchronized(@{ activo = $false; serial = ''; base = $null; nombres = $null; lista = @(); t = ''; error = '' })
. ([scriptblock]::Create([Management.Automation.Language.Parser]::ParseFile('/home/claude/kit/TetherLibre/scripts/modulos/celular.ps1', [ref]$null, [ref]$null).Find({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Lector-CelApps' }, $true).Extent.Text)); $LectorCelApps = ${function:Lector-CelApps}
$Hilos = [hashtable]::Synchronized(@{ parar = $false })
$pool = [runspacefactory]::CreateRunspacePool(1, 2); $pool.Open()
$ps = [powershell]::Create(); $ps.RunspacePool = $pool; [void]$ps.AddScript($LectorCelApps).AddArgument($CelApps).AddArgument($Hilos).AddArgument('/home/claude/kit/TetherLibre/prueba/fakeadb_netstats.sh'); $as = $ps.BeginInvoke()
$CelApps.serial = 'ABC'; $CelApps.activo = $true
Start-Sleep 3; "1ra lectura: lista=$(@($CelApps.lista).Count) base=$($CelApps.base.Count) error=$($CelApps.error)"
# fuerza la segunda lectura
Start-Sleep 1; $Hilos.parar = $true; Start-Sleep 1.5
$Hilos.parar = $false; $ps2 = [powershell]::Create(); $ps2.RunspacePool = $pool; [void]$ps2.AddScript($LectorCelApps).AddArgument($CelApps).AddArgument($Hilos).AddArgument('/home/claude/kit/TetherLibre/prueba/fakeadb_netstats.sh'); $as2 = $ps2.BeginInvoke()
Start-Sleep 3
$CelApps.lista | % { "{0,-46} d={1} u={2}" -f $_.app, $_.d, $_.u }
"t=$($CelApps.t) error=$($CelApps.error)"
$Hilos.parar = $true
