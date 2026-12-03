# Prioridad del juego: detección, límites según el ping, Ahorro de datos del celular, liberación y configuración de sing-box.
$env:ProgramData = "/home/claude/prueba/pdq"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/off/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$i = $src.IndexOf("`$CodigoPuente = @'"); $f = $src.IndexOf("'@", $i); $CodigoPuente = $src.Substring($i + 18, $f - $i - 18)
$i = $src.IndexOf('$PruebaInternet = {'); $f = $src.IndexOf("`nfunction Restaurar-Ahorro", $i); Invoke-Expression $src.Substring($i, $f - $i)
New-Item -ItemType Directory -Force $DirDatos | Out-Null
$i = $src.IndexOf('$ProcesosJuego = @{'); $f = $src.IndexOf("`n}", $i); Invoke-Expression $src.Substring($i, $f - $i + 2)
$Pings = [hashtable]::Synchronized(@{})
$script:ev = New-Object Collections.ArrayList
function Evento($t, $m) { [void]$script:ev.Add("$t | $m") }
function Guardar-Ajustes { }
$Ajustes = Ajustes-Fabrica
$S.fase = 'conectado'; $S.prefijo = @('-s', 'X1'); $S.serial = 'X1'; $Proc.modo = 'celular'; $PuertoCanal = 9
# Simulaciones: ventana al frente, ping del celular, adb y la prueba de internet.
$script:frente = 'MiJuego.exe'; function Proceso-AlFrente { $script:frente }
$script:adb = New-Object Collections.ArrayList; $script:ahorroCel = 'disabled'
function Adb($a, $ms) { [void]$script:adb.Add($a[1]); if ($a[1] -match 'set restrict-background (\w+)') { $script:ahorroCel = $(if ($Matches[1] -eq 'true') { 'enabled' } else { 'disabled' }) }
    return @{ codigo = 0; texto = "Restrict background status: $script:ahorroCel" } }
function Iniciar-Hilo($sb, $a) { & $sb @a; return @{ asinc = @{ IsCompleted = $true }; ps = $null } }
function Liberar-Hilo($h) { }
$script:muestras = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList))
function Iniciar-Ping($id, $c, $w, $v) { $script:pingA = $c; $Pings[$id] = @{ id = $id; listo = $false; medido = $c[0]; muestras = $script:muestras; ps = 1 } }
function Parar-Ping($id) { if ($Pings[$id]) { $Pings.Remove($id) } }
function Muestra([double]$v) { [void]$script:muestras.Add(@{ t = [DateTime]::Now; v = $v }) }
$PruebaInternet = { param($Prio) $Prio.pruebaOk = $true }
New-Item -ItemType Directory -Force $DirDiag | Out-Null; Remove-Item -Force -ErrorAction SilentlyContinue $ArchPartidas, $ArchResumenPartidas
Iniciar-Puente
$S.desde = (Get-Date).AddMinutes(-5)
# 1) Capacidad: recién conectado o con poco tráfico no cuenta; con tráfico real sí.
$Ajustes.capacidad = @{ d = 0; u = 0 }
$E.serie = [Collections.ArrayList]@(@{ d = 16000; u = 20000 }, @{ d = 16000; u = 20000 }, @{ d = 16000; u = 20000 })
$S.desde = (Get-Date).AddSeconds(-5); Capacidad-Medida; $a = "$($Ajustes.capacidad.d)/$($Ajustes.capacidad.u)"
$S.desde = (Get-Date).AddMinutes(-5); Capacidad-Medida; $b = "$($Ajustes.capacidad.d)/$($Ajustes.capacidad.u)"
[void]$E.serie.Add(@{ d = 1400000; u = 300000 }); [void]$E.serie.Add(@{ d = 1400000; u = 300000 }); [void]$E.serie.Add(@{ d = 1400000; u = 300000 })
Capacidad-Medida
"capacidad: a los 5 s con 128 kb/s → $a | a los 5 min con poco tráfico → $b | con 11 Mb/s → $($Ajustes.capacidad.d)/$($Ajustes.capacidad.u)"
$x = Cargar-Ajustes; "ajustes guardados con capacidad basura se limpian: " + $(& { $Ajustes2 = @{ capacidad = @{ d = 16000; u = 80000 } }; $d=0.0;$u=0.0; [void][double]::TryParse([string]$Ajustes2.capacidad.d,[ref]$d); [void][double]::TryParse([string]$Ajustes2.capacidad.u,[ref]$u); "$(if ($d -ge 250000) { $d } else { 0 })/$(if ($u -ge 62500) { $u } else { 0 })" })
# 2) Al activar nunca arranca por debajo del piso (1 Mb/s y 512 kb/s).
$Ajustes.capacidad = @{ d = 300000; u = 70000 }
$E.snap = @(@{ app = 'League of Legends.exe'; red = 'udp'; ip = '203.0.113.12'; puerto = '7100' }); $script:frente = ''
Revisar-Prioridad
"activa para $($Prio.nombre): bajada $($Prio.puente.Bajada.Tasa) (50 % de la capacidad medida, piso 125000) | subida $($Prio.puente.Subida.Tasa) (50 %, piso 64000) | partida: $($Prio.partidaJuego) prio=$($Prio.partidaPrio)"
# 3) Registro: una fila cada 2 s con el ping y los límites; al terminar, el resumen.
foreach ($v in 40, 42, 41, -1, 95, 43, 40) { Muestra $v; $Prio.regT = (Get-Date).AddSeconds(-3); Revisar-Prioridad }
$filas = @(Get-Content $ArchPartidas)
"partidas.csv: $($filas.Count - 1) filas | cabecera: $($filas[0]) | última: $($filas[-1])"
$E.snap = @(); $Prio.visto = (Get-Date).AddSeconds(-21); Revisar-Prioridad
"resumen: $($script:ev | ? { $_ -match '^info \| Partida' } | select -Last 1)"
"partidas-resumen.csv: $((Get-Content $ArchResumenPartidas)[-1])"
# 4) Con la prioridad apagada, la partida igual se registra (para comparar) y no se frena nada.
$Ajustes.prioridad = $false; Parar-Puente
$E.snap = @(@{ app = 'League of Legends.exe'; red = 'udp'; ip = '203.0.113.12'; puerto = '7100' })
foreach ($v in 50, 52, 51, 49, 120) { Muestra $v; $Prio.regT = (Get-Date).AddSeconds(-3); Revisar-Prioridad }
"prioridad apagada → activa: $([bool]$Prio.activoDesde) | partida: $($Prio.partidaJuego) prio=$($Prio.partidaPrio) | última fila: $((Get-Content $ArchPartidas)[-1])"
$E.snap = @(); $Prio.visto = (Get-Date).AddSeconds(-21); Revisar-Prioridad
"resumen sin prioridad: $((Get-Content $ArchResumenPartidas)[-1])"
# 5) Si el canal se cae en los 15 s siguientes a encender el Ahorro de datos, no se vuelve a usar.
$Ajustes.prioridad = $true; Iniciar-Puente; $Prio.ahorroFalla = $false; $script:ahorroCel = 'disabled'
$E.snap = @(@{ app = 'League of Legends.exe'; red = 'udp'; ip = '203.0.113.12'; puerto = '7100' }); Revisar-Prioridad
"ahorro encendido: $script:ahorroCel ($($Prio.ahorro))"
$S.fase = 'reconectando'; Revisar-Prioridad
"canal caído a los 0 s → ahorroFalla=$($Prio.ahorroFalla) | aviso: $($script:ev | ? { $_ -match 'canal con el celular se cortó' } | select -Last 1)"
$S.fase = 'conectado'; $script:adb.Clear(); $Prio.visto = Get-Date; Revisar-Prioridad; "al volver, la partida sigue sin ahorro: adb=$($script:adb.Count) activa=$([bool]$Prio.activoDesde)"
"estado.partida: " + (ConvertTo-Json (Estado-Prioridad).partida -Compress)
# 6) Al reconectar el mismo celular se apaga el Ahorro de datos que quedó encendido por TetherLibre (antes $s tapaba a $S).
Escribir-Texto $ArchAhorro 'X1'; $script:adb.Clear(); $script:ahorroCel = 'enabled'; Restaurar-Ahorro
"restaurar: adb=$($script:adb -join ' ; ') | celular=$script:ahorroCel | archivo='$([IO.File]::ReadAllText($ArchAhorro))'"
Escribir-Texto $ArchAhorro 'OTRO'; $script:adb.Clear(); Restaurar-Ahorro; "otro celular: adb=$($script:adb.Count)"
