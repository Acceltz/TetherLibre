# Repara TetherLibre cuando no abre: guarda los registros para revisarlos, prueba el motor actual e instala la versión nueva.
param([string]$Carpeta = '')
$ErrorActionPreference = 'Continue'
# La carpeta de TetherLibre: la que se indique, la que contiene esta, la del inicio con Windows o la que está abierta.
$app = @($Carpeta; (Split-Path -Parent $PSScriptRoot); $PSScriptRoot
    try { (Get-ScheduledTask -TaskName 'TetherLibre' -ErrorAction Stop).Actions[0].WorkingDirectory } catch { }
    Get-Process -Name 'TetherLibre' -ErrorAction SilentlyContinue | ForEach-Object { if ($_.Path) { Split-Path -Parent $_.Path } }) | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ 'TetherLibre.exe')) } | Select-Object -First 1
if (-not $app) { $app = (Read-Host 'Escribe la carpeta donde está TetherLibre.exe').Trim('"', ' ') }
if (-not (Test-Path -LiteralPath (Join-Path $app 'TetherLibre.exe'))) { "No encontré TetherLibre.exe en «$app»."; exit 1 }
$pd = Join-Path $app 'datos-programa'
$rev = Join-Path $app ('diagnostico\revision ' + (Get-Date).ToString('yyyy-MM-dd HH-mm'))
New-Item -ItemType Directory -Force $rev | Out-Null
Start-Transcript -Path (Join-Path $rev 'reparacion.txt') -Force | Out-Null

function Detener-Todo([string]$clave) {
    # Primero se le pide al motor que se cierre: así cierra sing-box por las buenas (matarlo deja el controlador del
    # adaptador a medias). Si no se cierra en 15 s, se cierra a la fuerza como antes. Desde 10q puede venir del lanzador.
    $motor = { @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { ($_.CommandLine -like '*TetherLibre\scripts\servidor.ps1*' -or $_.CommandLine -like '*TetherLibre\lanzador.ps1*' -or $_.CommandLine -like '*TetherLibre\datos-programa\lanzador.ps1*') -and $_.ProcessId -ne $PID }) }
    $vivos = & $motor
    if ($vivos.Count) {
        $claves = @($clave) + @($vivos | ForEach-Object { if ($_.CommandLine -match '-Token (\S+)') { $Matches[1] } })
        $claves += @(Get-ChildItem -Path "$env:SystemDrive\Users\*\AppData\Local\TetherLibre\sesion.json" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending |
            ForEach-Object { try { [string](Get-Content -LiteralPath $_.FullName -Raw | ConvertFrom-Json).token } catch { } })
        foreach ($k in @($claves | Where-Object { $_ } | Select-Object -Unique -First 3)) {
            try {
                Invoke-RestMethod -Method Post -Uri 'http://127.0.0.1:47800/api/salir' -Headers @{ Authorization = "Bearer $k" } -ContentType 'application/json' -Body '{}' -TimeoutSec 5 | Out-Null
                '  se pidió al motor que se cierre'
                for ($i = 0; $i -lt 30 -and (& $motor).Count; $i++) { Start-Sleep -Milliseconds 500 }
                break
            } catch { }
        }
    }
    Get-Process TetherLibre -ErrorAction SilentlyContinue | ForEach-Object { "  ventana cerrada: PID $($_.Id)"; Stop-Process -Id $_.Id -Force }
    & $motor | ForEach-Object { "  motor detenido: PID $($_.ProcessId)"; Stop-Process -Id $_.ProcessId -Force }
    Get-Process sing-box -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$app*" } | ForEach-Object { "  sing-box detenido: PID $($_.Id)"; Stop-Process -Id $_.Id -Force }
}

'1. Cerrando TetherLibre'
Detener-Todo
Start-Sleep -Seconds 2

'2. Guardando registros para revisar'
Copy-Item (Join-Path $pd 'registros\*') $rev -Force -ErrorAction SilentlyContinue
foreach ($f in @('datos\reinicio.json', 'datos\ajustes.json', 'datos\consumo\resumen.json', ('datos\consumo\' + (Get-Date).ToString('yyyy-MM-dd') + '.json'))) {
    Copy-Item (Join-Path $pd $f) $rev -Force -ErrorAction SilentlyContinue
}
Get-ChildItem (Join-Path $pd 'datos\consumo') -ErrorAction SilentlyContinue | Select-Object Name, Length, LastWriteTime | Format-Table -AutoSize | Out-String -Width 200 | Set-Content (Join-Path $rev 'consumo-archivos.txt')

'3. Probando el motor actual (hasta 45 s)'
$tok = -join ((1..43) | ForEach-Object { [char[]]'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789' | Get-Random })
$ver = -join ((1..43) | ForEach-Object { [char[]]'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789' | Get-Random })
$psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$p = Start-Process -FilePath $psExe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$app\scripts\servidor.ps1`" -Token $tok -Verificador $ver" `
    -RedirectStandardOutput (Join-Path $rev 'motor-salida.txt') -RedirectStandardError (Join-Path $rev 'motor-errores.txt') -WindowStyle Hidden -PassThru
$listo = $false
for ($i = 0; $i -lt 45 -and -not $p.HasExited -and -not $listo; $i++) {
    Start-Sleep -Seconds 1
    $c = New-Object Net.Sockets.TcpClient
    try { $listo = $c.ConnectAsync('127.0.0.1', 47800).Wait(500) } catch { } finally { $c.Close() }
}
if ($p.HasExited) { "  el motor se cerró solo (código $($p.ExitCode)) a los $i s" }
elseif ($listo) { "  el motor abrió su puerto a los $i s" }
else { "  el motor no abrió su puerto en 45 s" }
Start-Sleep -Seconds 3
Copy-Item (Join-Path $app 'diagnostico\estado.json') (Join-Path $rev 'estado-prueba.json') -Force -ErrorAction SilentlyContinue
Detener-Todo $tok
Start-Sleep -Seconds 2

'4. Instalando la versión nueva'
$nuevos = @('TetherLibre.exe', 'LEEME.txt', 'scripts\servidor.ps1', 'ui\index.html', 'ui\app.js', 'ui\app.css')
# Si la actualización trae manifiesto, se instala lo que él pide (con las mismas rutas permitidas que usa el motor), cada
# archivo solo si tiene su MD5, y el manifiesto de último y solo si no faltó ninguno. Un manifiesto inservible no cuenta.
$md5 = @{}; $fallo = $false
$man = Join-Path $app 'actualizacion\manifiesto.json'
if (Test-Path -LiteralPath $man) {
    try {
        $arch = (Get-Content -LiteralPath $man -Raw -Encoding UTF8 | ConvertFrom-Json).archivos
        if ($arch -isnot [Management.Automation.PSCustomObject]) { throw 'sin archivos' }
        $todos = @($arch.PSObject.Properties)
        $pedidos = @($todos | Where-Object { $_.Name -cmatch '^(TetherLibre\.exe|LEEME\.txt|scripts(\\[a-z0-9_-]+)?\\[a-z0-9_-]+(\.[a-z0-9_-]+)*\.ps1|ui(\\[a-z0-9_-]+)?\\[a-z0-9_-]+(\.[a-z0-9_-]+)*\.(html|js|css|svg|png))\z' -and $_.Value -is [string] -and $_.Value -match '^[0-9a-f]{32}\z' })
        if (-not $pedidos.Count) { throw 'sin archivos' }
        if ($pedidos.Count -lt $todos.Count) { "  el manifiesto pide rutas no permitidas: se omiten" }
        foreach ($x in $pedidos) { $md5[$x.Name] = $x.Value.ToLower() }
        $nuevos = @($pedidos | ForEach-Object { $_.Name }) + 'manifiesto.json'
    } catch { "  el manifiesto está dañado: se instala lo de siempre"; $md5 = @{} }
}
foreach ($f in $nuevos) {
    $de = Join-Path $app "actualizacion\$f"; $a = Join-Path $app $f
    if ($f -eq 'manifiesto.json' -and $fallo) { "  manifiesto.json no se instala: faltó algún archivo o no coincide"; continue }
    if ($md5[$f] -and (Test-Path -LiteralPath $a) -and (Get-FileHash -LiteralPath $a -Algorithm MD5).Hash -eq $md5[$f]) { "  $f ya estaba instalado"; continue }
    if (-not (Test-Path -LiteralPath $de)) { "  falta $f en la carpeta actualizacion"; if ($md5[$f]) { $fallo = $true }; continue }
    if ($md5[$f] -and (Get-FileHash -LiteralPath $de -Algorithm MD5).Hash -ne $md5[$f]) { "  $f NO es el que pide el manifiesto: no se instala"; $fallo = $true; continue }
    try {
        New-Item -ItemType Directory -Force (Split-Path -Parent $a) | Out-Null
        Copy-Item -LiteralPath $de -Destination $a -Force -ErrorAction Stop
        $ok = (Get-FileHash -LiteralPath $de -Algorithm MD5).Hash -eq (Get-FileHash -LiteralPath $a -Algorithm MD5).Hash
        "  $f $(if ($ok) { 'instalado' } else { 'NO COINCIDE' })"
        if (-not $ok) { $fallo = $true }
    } catch { "  $f NO se pudo copiar: $($_.Exception.Message)"; $fallo = $true }
}

'5. Abriendo TetherLibre'
Start-Process -FilePath (Join-Path $env:SystemRoot 'explorer.exe') -ArgumentList "`"$app\TetherLibre.exe`""
''
'Listo. Si Windows pide permiso para TetherLibre, acéptalo.'
"Lo revisado quedó en: $rev"
Stop-Transcript | Out-Null
