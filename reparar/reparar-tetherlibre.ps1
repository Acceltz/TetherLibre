# Repara TetherLibre cuando no abre: guarda los registros para revisarlos, prueba el motor actual e instala la versión nueva.
$ErrorActionPreference = 'Continue'
$app = 'D:\Programas\TetherLibre'
$pd = Join-Path $env:ProgramData 'TetherLibre'
$rev = Join-Path $app ('diagnostico\revision ' + (Get-Date).ToString('yyyy-MM-dd HH-mm'))
New-Item -ItemType Directory -Force $rev | Out-Null
Start-Transcript -Path (Join-Path $rev 'reparacion.txt') -Force | Out-Null

function Detener-Todo {
    Get-Process TetherLibre -ErrorAction SilentlyContinue | ForEach-Object { "  ventana cerrada: PID $($_.Id)"; Stop-Process -Id $_.Id -Force }
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*TetherLibre\scripts\servidor.ps1*' -and $_.ProcessId -ne $PID } |
        ForEach-Object { "  motor detenido: PID $($_.ProcessId)"; Stop-Process -Id $_.ProcessId -Force }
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
Detener-Todo
Start-Sleep -Seconds 2

'4. Instalando la versión nueva'
$nuevos = @('TetherLibre.exe', 'LEEME.txt', 'scripts\servidor.ps1', 'ui\index.html', 'ui\app.js', 'ui\app.css')
foreach ($f in $nuevos) {
    $de = Join-Path $app "actualizacion\$f"; $a = Join-Path $app $f
    if (-not (Test-Path -LiteralPath $de)) { "  falta $f en la carpeta actualizacion"; continue }
    try {
        Copy-Item -LiteralPath $de -Destination $a -Force -ErrorAction Stop
        $ok = (Get-FileHash -LiteralPath $de -Algorithm MD5).Hash -eq (Get-FileHash -LiteralPath $a -Algorithm MD5).Hash
        "  $f $(if ($ok) { 'instalado' } else { 'NO COINCIDE' })"
    } catch { "  $f NO se pudo copiar: $($_.Exception.Message)" }
}

'5. Abriendo TetherLibre'
Start-Process -FilePath (Join-Path $env:SystemRoot 'explorer.exe') -ArgumentList "`"$app\TetherLibre.exe`""
''
'Listo. Si Windows pide permiso para TetherLibre, acéptalo.'
"Lo revisado quedó en: $rev"
Stop-Transcript | Out-Null
