# Motor 10p: error 654 de Wintun (sin bucle de 30 s, espera de 3 min y aviso), adb que no ve el celular (se reinicia solo,
# hasta 3 veces), Detener-PC espera a que sing-box termine y el botón «Reiniciar conexión».
$env:ProgramData = "/home/claude/prueba/p10p"
Remove-Item -Recurse -Force /home/claude/prueba/p10p, /home/claude/prueba/r10p -ErrorAction SilentlyContinue
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/r10p'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo, $DirLog, $DirDiag | Out-Null
$Ajustes = Ajustes-Fabrica; $Ajustes.monitoreo = $true
$script:fallas = 0
function Ver([string]$n, $ok, $det = '') { if ($ok) { "OK    $n" } else { $script:fallas++; "FALLA $n | $det" } }
$script:ev = New-Object Collections.ArrayList
function Evento($t, $m) { [void]$script:ev.Add("${t}: $m") }
$es654 = '+0000 2026-01-01 00:00:00 WARN start inbound take too much time to finish! | FATAL[0015] start service: start inbound: start inbound/tun[tun-entrada]: configure tun interface: El controlador no se cargÃ³ porque aÃºn existe en memoria una versiÃ³n anterior del controlador.'
$en654 = 'FATAL[0015] start service: configure tun interface: The driver was not loaded because a previous version of the driver is still in memory.'

# 1) Reconocer el error
Ver 'reconoce el 654 en español (con la ñ dañada del registro)' (Revisar-Tun $es654) ''
$falta = ($E.bloqueoTun - (Get-Date)).TotalSeconds
Ver 'espera unos 3 min' ($falta -gt 170 -and $falta -le 180) "$falta s"
Ver 'el aviso dice que hay que reiniciar Windows' ((Aviso-Tun) -like '*Reinicia Windows*') (Aviso-Tun)
$E.bloqueoTun = [datetime]::MinValue
Ver 'reconoce el 654 en inglés' (Revisar-Tun $en654) ''
$E.bloqueoTun = [datetime]::MinValue
Ver 'otro error de sing-box no es el 654' (-not (Revisar-Tun 'FATAL start service: listen tcp 127.0.0.1:9090: bind: address already in use') -and $E.bloqueoTun -eq [datetime]::MinValue) ''
Ver 'sin bloqueo no hay aviso' ((Aviso-Tun) -eq '') ''

# 2) Máquina de estados con el 654 (lo demás simulado como en maquina.ps1)
function Verificar-Paquete($k) { $true }
function Iniciar-ServidorAdb { }
$script:cel = @{ serial = 'ABC' }
function Buscar-Celular { $script:cel }
function Leer-InfoCelular { $S.cel = @{ marca = 'Marca'; modelo = 'Modelo'; abi = 'arm64-v8a'; operador = 'Operador'; red = '4G · LTE' } }
function Red-Actual { 'RedPrueba · Wi-Fi' }
function Detener-Celular { }
function Adb { @{ codigo = 0; texto = 'igual' } }
function Huella-Cache { 'igual' }
function Apagar-Anclaje { $false }
function Abrir-Canal { $Proc.cel = [pscustomobject]@{ HasExited = $false }; Fase 'canal' 'Abriendo el canal USB' }
function Probar-Canal { $true }
$script:clashOk = $false
function Clash($m, $r) { if ($script:clashOk) { '{}' } else { throw 'sin respuesta' } }
$script:registro = $es654
function Ultimas($a, $n = 4) { if ($a -eq 'pc-errores.log') { $script:registro } else { '' } }
$script:nPc = 0
function Iniciar-PC([string]$modo) { $script:nPc++; $Proc.pc = [pscustomobject]@{ HasExited = $false; Id = 0 }; $Proc.modo = $modo; $Proc.inicioPc = Get-Date }
function Detener-PC { $Proc.pc = $null; $Proc.modo = $null }
function Guardar-Dia { }
function Paso-Ver { try { Paso } catch { Error-Fase $_.Exception.Message } }
$S.quiere = $true
1..8 | ForEach-Object { if ($S.fase -ne 'iniciando') { Paso-Ver } }
Ver 'llega a «iniciando» con sing-box lanzado' ($S.fase -eq 'iniciando' -and $script:nPc -eq 1) "fase $($S.fase) inicios $script:nPc"
$Proc.pc.HasExited = $true
Paso-Ver
Ver 'con el 654 queda en error con el aviso claro' ($S.fase -eq 'error' -and $S.mensaje -like 'Windows no deja crear el adaptador*') "$($S.fase): $($S.mensaje)"
$r = ($S.reintento - (Get-Date)).TotalSeconds
Ver 'el reintento espera los 3 min, no 6 s' ($r -gt 170) "$r s"
1..40 | ForEach-Object { Paso-Ver }
Ver 'mientras espera no vuelve a lanzar sing-box (antes: cada 30 s)' ($S.fase -eq 'error' -and $script:nPc -eq 1) "fase $($S.fase) inicios $script:nPc"
Ver 'tampoco arranca el monitoreo (el adaptador no se puede crear)' ($Proc.modo -ne 'monitor') "modo $($Proc.modo)"
$E.bloqueoTun = (Get-Date).AddSeconds(-1); $S.reintento = (Get-Date).AddSeconds(-1)
$script:clashOk = $true
1..10 | ForEach-Object { if ($S.fase -ne 'conectado') { Paso-Ver } }
Ver 'pasados los 3 min reintenta y conecta' ($S.fase -eq 'conectado' -and $script:nPc -eq 2) "fase $($S.fase) inicios $script:nPc"
Ver 'al conectar queda sin bloqueo y lo anota' ($E.bloqueoTun -eq [datetime]::MinValue -and ($script:ev -join '|') -like '*volvió a funcionar*') ($script:ev -join '|')
$script:ev.Clear()
$Proc.pc.HasExited = $true; $script:registro = 'FATAL otro error'; $script:clashOk = $false
Paso-Ver; $Proc.pc.HasExited = $true; Paso-Ver
Ver 'otro error al arrancar sigue con el reintento de 6 s' ($S.fase -eq 'error' -and ($S.reintento - (Get-Date)).TotalSeconds -le 6 -and $S.mensaje -like 'La conexión del PC no arrancó*') "$($S.fase) $($S.mensaje)"
Ver 'un error que no es el 654 no anota «volvió a funcionar»' (($script:ev -join '|') -notlike '*volvió a funcionar*') ($script:ev -join '|')
$E.bloqueoTun = (Get-Date).AddMinutes(3); Error-Fase 'El celular no abrió el canal a tiempo.'
Ver 'con un bloqueo puesto, otro error sigue reintentando a los 6 s' (($S.reintento - (Get-Date)).TotalSeconds -le 6) "$(($S.reintento - (Get-Date)).TotalSeconds)"
Error-Fase $E.tunMsg; $S.quiere = $false; Paso-Ver
Ver 'al apagar los datos, el error del adaptador no se queda en pantalla' ($S.fase -eq 'detenido') "$($S.fase) $($S.mensaje)"
$S.quiere = $true; Error-Fase 'Falta o cambió sing-box para Windows.'; $S.quiere = $false; Paso-Ver
Ver 'otros errores con los datos apagados sí se quedan (p. ej. Falta o cambió)' ($S.fase -eq 'error' -and $S.mensaje -like 'Falta*') "$($S.fase) $($S.mensaje)"
$E.bloqueoTun = [datetime]::MinValue

# 3) Monitoreo con el 654
$S.quiere = $false; $Proc.cel = $null; Fase 'detenido' 'x'; $script:registro = $es654; $E.bloqueoTun = [datetime]::MinValue
$Proc.modo = 'monitor'; $Proc.pc = [pscustomobject]@{ HasExited = $true; Id = 0 }; $Proc.inicioPc = (Get-Date).AddSeconds(-5); $E.monitorEspera = [datetime]::MinValue
$n0 = $script:nPc; $script:ev.Clear()
Monitor
Ver 'monitoreo que cae por el 654: espera 3 min y avisa' (($E.monitorEspera - (Get-Date)).TotalSeconds -gt 170 -and ($script:ev -join '|') -like '*Reinicia Windows*') "$($E.monitorEspera) $($script:ev -join '|')"
1..20 | ForEach-Object { Monitor }
Ver 'durante la espera el monitoreo no relanza sing-box' ($script:nPc -eq $n0) "inicios $($script:nPc - $n0)"
Ver 'sin adaptador no figura monitoreo' ($null -eq $Proc.modo -and $null -eq $Proc.pc) "modo $($Proc.modo)"
Ver 'el panel recibe el aviso en «adaptador»' ((Aviso-Tun) -like 'Windows no deja*') (Aviso-Tun)
$E.monitorEspera = (Get-Date).AddSeconds(-1); $E.bloqueoTun = (Get-Date).AddSeconds(-1)
Ver 'el aviso sigue mientras el adaptador no vuelva a funcionar' ((Aviso-Tun) -like 'Windows no deja*') ''
Monitor
Ver 'pasada la espera vuelve a intentar el monitoreo' ($script:nPc -eq $n0 + 1 -and $Proc.modo -eq 'monitor') "inicios $($script:nPc - $n0)"
$E.bloqueoTun = (Get-Date).AddMinutes(2); $Proc.inicioPc = (Get-Date).AddSeconds(-21); $E.apiLista = $true; $script:ev.Clear()
Monitor
Ver 'monitoreo funcionando 20 s con la API respondiendo quita el bloqueo' ($E.bloqueoTun -eq [datetime]::MinValue -and ($script:ev -join '|') -like '*volvió a funcionar*') ($script:ev -join '|')

# 4) adb que no ve el celular
$script:nAdb = 0
function Reiniciar-Adb($m) { $script:nAdb++ }
$S.quiere = $true; Fase 'esperando' 'Buscando el celular'; $Proc.pc = $null; $Proc.modo = $null
$script:cel = @{ aviso = 'Conecta el celular por USB con la depuración USB activada' }
Paso-Ver
Ver 'la primera vez sin celular solo anota desde cuándo' ($script:nAdb -eq 0 -and $S.sinCel) ''
Paso-Ver
Ver 'antes de 20 s no reinicia adb' ($script:nAdb -eq 0) "$script:nAdb"
$S.sinCel = (Get-Date).AddSeconds(-21); Paso-Ver
Ver 'a los 20 s reinicia adb' ($script:nAdb -eq 1 -and $S.mensaje -like 'Conecta*') "$script:nAdb $($S.mensaje)"
Paso-Ver
Ver 'después del reinicio vuelve a contar 20 s' ($script:nAdb -eq 1) "$script:nAdb"
foreach ($i in 1..5) { $S.sinCel = (Get-Date).AddSeconds(-21); Paso-Ver }
Ver 'como máximo 3 reinicios mientras no aparezca' ($script:nAdb -eq 3) "$script:nAdb"
$script:cel = @{ aviso = 'El celular está conectado pero todavía no responde' }
$S.adbAuto = 0; $S.sinCel = (Get-Date).AddSeconds(-21); Paso-Ver
Ver 'celular que adb ve sin responder (offline) también cuenta' ($script:nAdb -eq 4) "$script:nAdb"
$script:cel = @{ aviso = 'Acepta en el celular «Permitir depuración USB»' }
$S.sinCel = (Get-Date).AddSeconds(-60); Paso-Ver
Ver 'sin autorizar no reinicia adb y deja de contar' ($script:nAdb -eq 4 -and $null -eq $S.sinCel) "$script:nAdb"
$script:cel = @{ serial = 'ABC' }; Paso-Ver
Ver 'cuando aparece el celular se reinicia la cuenta' ($S.adbAuto -eq 0 -and $null -eq $S.sinCel -and $S.fase -ne 'esperando') "$($S.adbAuto) $($S.fase)"
$S.adbAuto = 3; $S.sinCel = (Get-Date).AddMinutes(-5); Fase 'instalando' 'x'; Paso-Ver
Ver 'al volver a buscar el celular la cuenta empieza de cero' ($S.fase -eq 'esperando' -and $S.adbAuto -eq 0 -and $null -eq $S.sinCel) "$($S.fase) $($S.adbAuto)"
$script:cel = @{ aviso = 'Conecta el celular por USB con la depuración USB activada' }; $E.adbPrevio = $true; $script:nAdb = 0
Paso-Ver; $S.sinCel = (Get-Date).AddSeconds(-30); Paso-Ver
Ver 'el adb de otro programa no se reinicia solo' ($script:nAdb -eq 0) "$script:nAdb"
$E.adbPrevio = $false; $E.adbReiniciando = $true; $S.sinCel = (Get-Date).AddSeconds(-30); Paso-Ver
Ver 'mientras adb se reinicia no se le pregunta nada' ($script:nAdb -eq 0 -and $S.mensaje -eq 'Reiniciando adb') "$($S.mensaje)"
$E.adbReiniciando = $false

# 5) Reiniciar-Adb de verdad: en un hilo (el bucle no espera) con un adb falso; adbPrevio según la carpeta del adb
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -in @('Reiniciar-Adb', 'Iniciar-ServidorAdb', 'Ejecutar', 'Diferir', 'Iniciar-Hilo', 'Revisar-Diferidas') }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
$Fijos = [runspacefactory]::CreateRunspacePool(1, 4); $Fijos.Open()
function Guardar-IdentidadAdb { }
$logAdb = '/tmp/adb10p.log'; Remove-Item $logAdb -ErrorAction SilentlyContinue
$AdbExe = '/tmp/adb10p.sh'
[IO.File]::WriteAllText($AdbExe, "#!/bin/sh`nsleep 1`necho `"`$*`" >> $logAdb`n"); chmod +x $AdbExe
$E.adbReiniciando = $false; $script:ev.Clear()
$t = [Diagnostics.Stopwatch]::StartNew(); Reiniciar-Adb 'prueba' $null @("-s`tABC`tforward`t--remove`ttcp:1234"); $ms = $t.Elapsed.TotalMilliseconds
Ver 'el bucle no espera a adb' ($ms -lt 500 -and $E.adbReiniciando) "$([int]$ms) ms"
Reiniciar-Adb 'otra vez'
Ver 'mientras reinicia no lanza otro reinicio' ($Diferidas.Count -eq 1) "$($Diferidas.Count)"
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Adb' }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
$r = Adb @('devices')
Ver 'mientras reinicia, ninguna orden usa adb' ($r.codigo -eq -1 -and @(Get-Content $logAdb -ErrorAction SilentlyContinue) -notcontains 'devices') "$($r.texto)"
$S.sinCel = (Get-Date).AddMinutes(-5)
$t = [Diagnostics.Stopwatch]::StartNew(); while ($E.adbReiniciando -and $t.Elapsed.TotalSeconds -lt 20) { Start-Sleep -Milliseconds 100; Revisar-Diferidas }
$ord = @(Get-Content $logAdb)
Ver 'primero detiene el celular, luego cierra y abre el servicio de adb' (($ord -join ',') -eq '-s ABC forward --remove tcp:1234,kill-server,start-server') ($ord -join ',')
Ver 'el conteo de 20 s empieza cuando termina el reinicio' (((Get-Date) - $S.sinCel).TotalSeconds -lt 5) "$($S.sinCel)"
$S.sinCel = $null
Ver 'al terminar lo anota' (-not $E.adbReiniciando -and ($script:ev -join '|') -like '*Se reinició adb (prueba)*') ($script:ev -join '|')
$dirPt = Join-Path $DirBin 'platform-tools'; New-Item -ItemType Directory -Force $dirPt | Out-Null
Copy-Item /bin/sleep (Join-Path $dirPt 'adb') -Force; Copy-Item /bin/sleep /tmp/adb -Force
$propio = Start-Process -FilePath (Join-Path $dirPt 'adb') -ArgumentList '30' -PassThru; Start-Sleep -Milliseconds 300
$E.adbListo = $false; Iniciar-ServidorAdb
Ver 'un adb vivo de TetherLibre no cuenta como de otro programa' ($E.adbPrevio -eq $false -and $E.adbListo) "$($E.adbPrevio)"
$ajeno = Start-Process -FilePath /tmp/adb -ArgumentList '30' -PassThru; Start-Sleep -Milliseconds 300
$E.adbListo = $false; Iniciar-ServidorAdb
Ver 'un adb de otra carpeta sí cuenta como de otro programa' ($E.adbPrevio -eq $true) "$($E.adbPrevio)"
foreach ($x in @($propio, $ajeno)) { try { $x.Kill() } catch { } }

# 6) Botón «Reiniciar conexión»
$sw = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Atender' }, $true)[0].FindAll({ $args[0] -is [System.Management.Automation.Language.SwitchStatementAst] }, $true) |
    Where-Object { @($_.Clauses | Where-Object { $_.Item1.Extent.Text -eq "'POST /api/reiniciar-conexion'" }).Count } | Select-Object -First 1
$cuerpo = @($sw.Clauses | Where-Object { $_.Item1.Extent.Text -eq "'POST /api/reiniciar-conexion'" })[0].Item2.Extent.Text.Trim()
$ruta = [scriptblock]::Create($cuerpo.Substring(1, $cuerpo.Length - 2))
function Json($ctx, $obj, [int]$codigo = 200) { $script:resp = @{ cod = $codigo; obj = $obj } }
$script:nTodo = 0; function Detener-Todo { $script:nTodo++ }
$script:nAdb = 0; function Reiniciar-Adb($m, $ctx, $antes) { $script:nAdb++; $script:antes = @($antes); Json $ctx @{ ok = $true } }
$S.prefijo = @('-s', 'ABC'); $PuertoCanal = 4321; $Red2.medirCel = $true; $Prio.ahorroPuesto = $true
$S.quiere = $true; Fase 'error' 'x'; $E.bloqueoTun = (Get-Date).AddMinutes(3); $E.monitorEspera = (Get-Date).AddMinutes(3); $E.adbListo = $true; $S.adbAuto = 3
& $ruta
Ver 'las órdenes de quitar el Ahorro y detener el celular van al hilo de adb' ($script:antes.Count -eq 3 -and $script:antes[0] -eq "-s`tABC`tshell`tcmd netpolicy set restrict-background false" -and $script:antes[2] -eq "-s`tABC`tforward`t--remove`ttcp:4321" -and $S.prefijo.Count -eq 0 -and -not $Prio.ahorroPuesto) ($script:antes -join ' / ')
Ver 'el ping del celular se detiene antes de reiniciar adb' (-not $Red2.medirCel) ''
Ver 'detiene todo, reinicia adb y responde ok' ($script:nTodo -eq 1 -and $script:nAdb -eq 1 -and $script:resp.cod -eq 200) "$script:nTodo $script:nAdb $($script:resp.cod)"
Ver 'quita las esperas para intentar ya' ($E.bloqueoTun -eq [datetime]::MinValue -and $E.monitorEspera -eq [datetime]::MinValue -and $S.adbAuto -eq 0) ''
Ver 'vuelve a empezar y, con datos pedidos, sigue con el celular' ($S.fase -eq 'detenido' -and $S.quiere) "$($S.fase) $($S.quiere)"
$E.adbListo = $false; $script:nAdb = 0; $script:resp = $null; & $ruta
Ver 'si TetherLibre aún no abría adb, no lo toca y responde' ($script:nAdb -eq 0 -and $script:resp.cod -eq 200) "$script:nAdb"
function Reiniciar-Adb($m, $ctx, $antes) { throw 'adb roto' }; $E.adbListo = $true; $S.quiere = $true; Fase 'conectado' 'x'; $script:resp = $null; & $ruta
Ver 'si el reinicio de adb falla, responde y queda en «detenido»' ($script:resp.cod -eq 200 -and $S.fase -eq 'detenido' -and -not $E.adbReiniciando) "$($script:resp.cod) $($S.fase)"

# 7) Detener-PC espera a que el proceso termine (con un proceso real)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Detener-PC' }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
function Parar-Puente { }
$p = Start-Process -FilePath /bin/sh -ArgumentList '-c', '"trap \"\" TERM; sleep 30"' -PassThru
Start-Sleep -Milliseconds 300
$Proc.pc = $p; $Proc.modo = 'celular'
$t = [Diagnostics.Stopwatch]::StartNew(); Detener-PC; $ms = $t.Elapsed.TotalMilliseconds
Ver 'al volver de Detener-PC el sing-box anterior ya terminó' ($p.HasExited -and $null -eq $Proc.pc -and $null -eq $Proc.modo) "terminó $($p.HasExited)"
Ver 'y no tarda más de 5 s' ($ms -lt 5500) "$([int]$ms) ms"
"FALLAS: $script:fallas"
