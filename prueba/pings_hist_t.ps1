# Histórico de ping entre sesiones: se mide, se guarda en pings.json y otra sesión lo vuelve a leer.
param([int]$fase = 1)
$env:ProgramData = "/home/claude/prueba/pdh"
$env:SystemRoot = "/tmp/sinwin"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/off/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
New-Item -ItemType Directory -Force $DirDatos | Out-Null
$i2 = $src.IndexOf('# ======================= Ping de juegos'); $f2 = $src.IndexOf('# ======================= Exposición del PC')
Invoke-Expression $src.Substring($i2, $f2 - $i2)
$ModuloCargando = 'juegos'; . /home/claude/kit/TetherLibre/scripts/modulos/juegos.ps1; $ModuloCargando = ''; $null = Llamar-Modulos 'iniciar'
$AdbExe = '/home/claude/prueba/fakeadb.sh'; $Proc.modo = 'celular'; $S.fase = 'conectado'; $S.prefijo = @('-s', 'ABC123')
if ($fase -eq 1) {
    if (Test-Path $ArchPings) { Remove-Item $ArchPings }
    foreach ($k in 1..2) {
        Iniciar-Ping 'lol-lan' @('10.0.0.1', '104.160.159.251') $null $false
        $t0 = Get-Date; while (-not $Pings['lol-lan'].listo -and ((Get-Date) - $t0).TotalSeconds -lt 20) { Start-Sleep -Milliseconds 200 }; Avanzar-Pings
        Start-Sleep -Milliseconds 1100
    }
    "medir propio: '" + (Medir-Juegos ([pscustomobject]@{ host = 'servidor.ejemplo.com' })) + "'"
    $o = Con-Resultado ([ordered]@{ id = 'lol-lan' })
    "fase1 actual: $($o.resultado.mediana) ms | anterior: $($o.anterior.m) ms $($o.anterior.t) | historial: $($o.historial -join ',')"
    "archivo: " + (Get-Content $ArchPings -Raw).Length + " bytes"
} else {
    "fase2 cargados: ids=$($HistPings.Keys -join ',') propios=$(@($PingsPropios | % { $_.host }) -join ',')"
    $j = Lista-Juegos
    $l = @($j.referencias | ? { $_.id -eq 'lol-lan' })[0]
    "fase2 lol-lan sin medir en esta sesión: resultado=$($null -eq $l.resultado) anterior=$($l.anterior.m) ms ($($l.anterior.d), $($l.anterior.t)) historial=$($l.historial -join ',')"
    "json: " + (ConvertTo-Json -InputObject $l -Depth 5 -Compress)
    "propios en lista: " + (ConvertTo-Json -InputObject @($j.propios) -Depth 5 -Compress)
}
