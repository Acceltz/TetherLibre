# Arma en Windows la versión de esta carpeta, sin instalar nada más: compila la ventana con el compilador que ya trae Windows y
# las DLL de WebView2 de la copia instalada, junta el programa, hace su manifiesto.json y el .zip para publicarla en GitHub.
#   powershell -ExecutionPolicy Bypass -File herramientas\armar.ps1 -Instalada <carpeta donde está TetherLibre.exe> [-Copiar]
# Con -Copiar deja además los archivos en «actualizacion» de la copia instalada, para instalarlos desde el panel.
param([Parameter(Mandatory = $true)][string]$Instalada, [switch]$Copiar, [string]$Compilador = "$env:SystemRoot\Microsoft.NET\Framework64\v4.0.30319\csc.exe")
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot; $utf8 = New-Object Text.UTF8Encoding $false
foreach ($f in @('TetherLibre.exe', 'Microsoft.Web.WebView2.Core.dll', 'Microsoft.Web.WebView2.WinForms.dll')) { if (-not (Test-Path -LiteralPath (Join-Path $Instalada $f))) { throw "No encontré $f en $Instalada." } }
$motor = [IO.File]::ReadAllText((Join-Path $repo 'scripts/servidor.ps1')); $cs = [IO.File]::ReadAllText((Join-Path $repo 'ventana/TetherLibre.cs'))
$rev = [regex]::Match($motor, "\`$RevServidor = '([^']+)'").Groups[1].Value; $ver = [regex]::Match($motor, "\`$VersionApp = '([^']+)'").Groups[1].Value
if (-not $cs.Contains("Version = `"$ver`"")) { throw "La ventana y el motor no son de la misma versión ($ver)." }
$sal = Join-Path $repo 'instaladores'; $arm = Join-Path $sal "TetherLibre-$rev-$((Get-Date).ToString('HHmmss'))"; [void][IO.Directory]::CreateDirectory($arm)
foreach ($d in @('scripts', 'ui')) { Copy-Item -LiteralPath (Join-Path $repo $d) -Destination $arm -Recurse }
Copy-Item -LiteralPath (Join-Path $repo 'LEEME.txt') -Destination $arm
$exe = Join-Path $arm 'TetherLibre.exe'
& $Compilador -nologo -target:winexe -platform:x64 -optimize+ -codepage:65001 "-out:$exe" "-win32icon:$(Join-Path $repo 'ventana/TetherLibre.ico')" -r:System.dll -r:System.Core.dll -r:System.Drawing.dll -r:System.Windows.Forms.dll `
    "-r:$(Join-Path $Instalada 'Microsoft.Web.WebView2.Core.dll')" "-r:$(Join-Path $Instalada 'Microsoft.Web.WebView2.WinForms.dll')" (Join-Path $repo 'ventana/TetherLibre.cs')
if ($LASTEXITCODE -or -not (Test-Path -LiteralPath $exe)) { throw 'La ventana no se pudo compilar.' }
# Manifiesto igual al de armar_manifiesto.py: ruta con \ y MD5.
$permitida = [regex]::Match($motor, "(?m)^\`$RutaActualizable = '([^']+)'").Groups[1].Value
$arch = [ordered]@{}; $md5 = [Security.Cryptography.MD5]::Create()
foreach ($f in @(Get-ChildItem -LiteralPath $arm -Recurse -File | Sort-Object FullName)) {
    $k = $f.FullName.Substring($arm.Length + 1).Replace('/', '\'); if ($k -cnotmatch $permitida) { throw "No cabe en las rutas permitidas del motor: $k" }
    $arch[$k] = [BitConverter]::ToString($md5.ComputeHash([IO.File]::ReadAllBytes($f.FullName))).Replace('-', '').ToLower() }
[IO.File]::WriteAllText((Join-Path $arm 'manifiesto.json'), (ConvertTo-Json ([ordered]@{ archivos = $arch })), $utf8)
$todo = @($arch.Keys) + @('manifiesto.json'); $sep = [string][IO.Path]::DirectorySeparatorChar
Add-Type -AssemblyName System.IO.Compression
$zip = Join-Path $sal "TetherLibre-$rev.zip"; $fs = [IO.File]::Create($zip); $z = New-Object IO.Compression.ZipArchive($fs, [IO.Compression.ZipArchiveMode]::Create)
foreach ($k in $todo) { $b = [IO.File]::ReadAllBytes((Join-Path $arm $k.Replace('\', $sep))); $st = $z.CreateEntry($k.Replace('\', '/')).Open(); $st.Write($b, 0, $b.Length); $st.Dispose() }
$z.Dispose(); $fs.Dispose()
if ($Copiar) {
    # El manifiesto va de último: hasta entonces el panel no ofrece instalar.
    foreach ($k in $todo) { $d = Join-Path (Join-Path $Instalada 'actualizacion') $k.Replace('\', $sep); [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($d)); Copy-Item -LiteralPath (Join-Path $arm $k.Replace('\', $sep)) -Destination $d -Force }
    "Listo: en el panel de TetherLibre pulsa «Instalar» (versión $rev, $($arch.Count) archivos)."
}
"Programa armado: $arm"
"Para publicar: $zip"
"SHA-256: $((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower())"
