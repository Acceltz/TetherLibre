$env:ProgramData = "/home/claude/prueba/pdh"
Remove-Item -Recurse -Force /home/claude/prueba/pdh -ErrorAction SilentlyContinue
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$i2 = $src.IndexOf('$LectorDias = {'); $f2 = $src.IndexOf('function Cargar-Resumen')
Invoke-Expression $src.Substring($i2, $f2 - $i2)
function Evento($t,$m){ Write-Host "EVENTO $t $m" }
$Fijos = [runspacefactory]::CreateRunspacePool(1, 8); $Fijos.Open()
$Hilos = [hashtable]::Synchronized(@{ parar = $false })
$Protos = [hashtable]::Synchronized(@{})
$Ajustes = @{ bloqueadas = @() }
New-Item -ItemType Directory -Force $DirConsumo | Out-Null
$h = Get-Date; $f1 = $h.AddDays(-1).ToString('yyyy-MM-dd'); $f3 = $h.AddDays(-3).ToString('yyyy-MM-dd'); $f40 = $h.AddDays(-40).ToString('yyyy-MM-dd')
function Dia($apps, $horas) {
  $d = @{ fecha = 'x'; apps = @{}; hosts = @{}; protos = @{}; conv = @{}; cel = @{ u = 10.0; d = 100.0 } }
  foreach ($k in $apps.Keys) { $d.apps[$k] = @{ u = $apps[$k][1]; d = $apps[$k][0]; r = "C:\x\$k" }
    $d.hosts["$k.example.com"] = @{ u = $apps[$k][1]; d = $apps[$k][0]; ips = @('1.2.3.4'); apps = @($k); t = '2026-11-29T10:00:00' }
    $d.conv["tcp|1.2.3.4|443"] = @{ u = 5.0; d = 50.0; ip = '1.2.3.4'; pt = '443'; p = 'tls'; h = 'a.example.com'; apps = @($k); n = 2; t1 = '2026-11-29T09:00:00'; t2 = '2026-11-29T11:00:00' }
    $d.protos['tls'] = @{ u = 5.0; d = 50.0; n = 2 } }
  if ($horas) { $a = New-Object double[] 48; $a[20] = 700; $a[21] = 70; $d.horas = @{ 'chrome.exe' = $a } }
  return $d
}
Escribir-Texto (Archivo-Dia $f1) (ConvertTo-Json -InputObject (Dia @{ 'chrome.exe' = @(1000.0, 100.0); 'Vuze.exe' = @(5000.0, 900.0) } $true) -Depth 6 -Compress)
Escribir-Texto (Archivo-Dia $f3) (ConvertTo-Json -InputObject (Dia @{ 'chrome.exe' = @(300.0, 30.0) } $false) -Depth 6 -Compress)
Escribir-Texto (Archivo-Dia $f40) (ConvertTo-Json -InputObject (Dia @{ 'viejo.exe' = @(77.0, 7.0) } $false) -Depth 6 -Compress)
Asegurar-Dia
$Datos.dia.apps['chrome.exe'] = @{ u = 1.0; d = 10.0; r = 'C:\x\chrome.exe' }
$Datos.dia.conv['tcp|1.2.3.4|443'] = @{ u = 1.0; d = 1.0; ip = '1.2.3.4'; pt = '443'; p = 'tls'; h = 'a.example.com'; apps = @('chrome.exe'); n = 1; t1 = '2026-12-02T08:00:00'; t2 = '2026-12-02T08:05:00' }
function Esperar { for ($i = 0; $i -lt 100; $i++) { Revisar-Historial; if (-not $Historial.hilo -and -not $Historial.cola.Count -and -not $Historial.juntando) { return }; Start-Sleep -Milliseconds 100 } ; 'TIMEOUT' }
# 10d: un periodo con hoy se junta en un hilo; como el panel, se vuelve a pedir cuando el hilo terminó.
function Ya([string]$r) { foreach ($k in 1..2) { $E.cargando = 0; [void](Lista-Apps $r); Esperar } }
$E.cargando = 0; $hl = Lista-Historial; 'HISTORIAL 1: cargando=' + $hl.cargando + ' dias=' + @($hl.dias).Count
Esperar
$hl = Lista-Historial; 'HISTORIAL 2: ' + (ConvertTo-Json -InputObject $hl -Depth 5 -Compress)
'resumen.json existe: ' + (Test-Path $ArchResumen)
$E.cargando = 0; $l = Lista-Apps 'ayer'; 'AYER 1: n=' + @($l).Count + ' cargando=' + $E.cargando
Esperar
$E.cargando = 0; $l = Lista-Apps 'ayer'; 'AYER 2: ' + (($l | % { "$($_.app)=$($_.d)/$($_.u) act=$($_.activas)" }) -join ' | ') + ' cargando=' + $E.cargando
Ya '7d'; $E.cargando = 0; $l = Lista-Apps '7d'; '7D: ' + (($l | % { "$($_.app)=$($_.d)" }) -join ' | ')
Ya 'todo'; $l = Lista-Apps 'todo'; 'TODO: ' + (($l | % { "$($_.app)=$($_.d)" }) -join ' | ')
$l = Lista-Apps $f3; 'DIA f3 (cargando ' + $E.cargando + ')'; Esperar; $l = Lista-Apps $f3; 'DIA f3: ' + (($l | % { "$($_.app)=$($_.d)" }) -join ' | ')
Ya '7d'
'HOSTS 7d: ' + ((Lista-Hosts '7d' | % { "$($_.host)=$($_.d) t=$($_.t)" }) -join ' | ')
'CONV 7d: ' + (ConvertTo-Json -InputObject (Lista-Conversaciones '7d') -Depth 4 -Compress)
'EXT 7d: ' + (ConvertTo-Json -InputObject (Lista-Extremos '7d') -Depth 4 -Compress)
'PROTO ayer: ' + (ConvertTo-Json -InputObject (Lista-Protocolos 'ayer') -Depth 4 -Compress)
'GRAF ayer: ' + (ConvertTo-Json -InputObject (Grafica-Periodo 'ayer') -Depth 5 -Compress).Substring(0, 300)
'GRAF f3 (sin horas): ' + (ConvertTo-Json -InputObject (Grafica-Periodo $f3) -Depth 5 -Compress)
'GRAF 7d: ' + (ConvertTo-Json -InputObject (Grafica-Periodo '7d') -Depth 5 -Compress)
'RANGOS: ' + ((@('hoy','x;rm','2026-13-45','2026-12-01','sesion','30d') | % { Rango-Valido $_ $false }) -join ',')
# Cambio de día: el día que termina queda en el resumen
$Datos.dia.fecha = '2026-01-01'; Asegurar-Dia; 'tras cambio de día, resumen tiene 2026-01-01: ' + $Resumen.ContainsKey('2026-01-01') + ' | hoy=' + $Datos.dia.fecha
'horasCel tipo: ' + $Datos.dia.horasCel.GetType().Name + ' len ' + $Datos.dia.horasCel.Length
$Fijos.Close()
