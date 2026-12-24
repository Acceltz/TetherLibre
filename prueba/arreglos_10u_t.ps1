param([string]$Codigo)
# Pruebas de los arreglos 10u, con las funciones reales del motor (cargadas por AST) y lo de afuera simulado.
$ErrorActionPreference = 'Stop'
$src = Get-Content (Join-Path $Codigo 'scripts\servidor.ps1') -Raw -Encoding UTF8
$err = $null
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$err)
if ($err.Count) { "FALLA servidor.ps1 no compila: $($err[0].Message) línea $($err[0].Extent.StartLineNumber)"; exit 1 }
$errM = $null; $astM = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $Codigo 'scripts\modulos\prioridad.ps1'), [ref]$null, [ref]$errM)
if ($errM.Count) { "FALLA prioridad.ps1 no compila: $($errM[0].Message)"; exit 1 }
foreach ($a in @($ast, $astM)) { foreach ($f in $a.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$script:fallas = 0
function Ver([string]$n, [bool]$c, $d = '') { if ($c) { "OK    $n" } else { $script:fallas++; "FALLA $n | $d" } }
$script:ev = New-Object Collections.ArrayList
function Evento($t, $m) { [void]$script:ev.Add("$t | $m") }
$tmp = Join-Path $env:TEMP ('tl10u-' + [guid]::NewGuid().ToString('N')); [void](New-Item -ItemType Directory $tmp)
$Utf8 = New-Object Text.UTF8Encoding $false

"--- 7. Sin túnel: un Wi-Fi que se cae y vuelve no suma su contador entero"
function Nic($nom, $tx, $rx, $estado = 'Up') {
    $o = [pscustomobject]@{ Id = "{$nom}"; Name = $nom; NetworkInterfaceType = 'Wireless80211'; OperationalStatus = $estado; tx = $tx; rx = $rx }
    $o | Add-Member ScriptMethod GetIPProperties { [pscustomobject]@{ GatewayAddresses = @([pscustomobject]@{ Address = [Net.IPAddress]::Parse('192.168.1.1') }) } }
    $o | Add-Member ScriptMethod GetIPStatistics { [pscustomobject]@{ BytesSent = $this.tx; BytesReceived = $this.rx } }
    $o }
$script:nics = @((Nic 'Wi-Fi' 1e9 5e9), (Nic 'Ethernet' 2e8 3e8))
function Interfaces-Red { $script:nics }
$E = @{ medicion = 'tunel'; serie = (New-Object Collections.ArrayList); serieApps = (New-Object Collections.ArrayList) }
$T = @{ sesU = 0.0; sesD = 0.0 }; $Ajustes = @{ monitoreo = $true }
$Datos = @{ dia = @{ apps = @{} }; sesion = @{} }
function Asegurar-Dia { }
function Sumar($t, $k, $u, $d) { if (-not $t[$k]) { $t[$k] = @{ u = 0.0; d = 0.0 } }; $t[$k].u += $u; $t[$k].d += $d }
Medir-SinTunel   # punto de partida
$script:nics[0].rx = 5e9 + 1e6; $script:nics[1].rx = 3e8 + 2e6; $T.contT = (Get-Date).AddSeconds(-1); Medir-SinTunel
Ver 'suma lo que creció cada tarjeta' ($T.sesD -eq 3e6) $T.sesD
$script:nics[0].OperationalStatus = 'Down'; $T.contT = (Get-Date).AddSeconds(-1); Medir-SinTunel
$script:nics[0].OperationalStatus = 'Up'; $script:nics[0].rx = 5e9 + 5e6; $T.contT = (Get-Date).AddSeconds(-1); Medir-SinTunel
Ver 'el Wi-Fi que vuelve no suma sus 5 GB de golpe' ($T.sesD -eq 3e6) $T.sesD
$script:nics[0].rx = 5e9 + 6e6; $T.contT = (Get-Date).AddSeconds(-1); Medir-SinTunel
Ver 'después sigue sumando lo nuevo' ($T.sesD -eq 4e6) $T.sesD
$n = $E.serie.Count; $script:nics[0].rx = 100; $script:nics[1].rx = 50; $T.contT = (Get-Date).AddSeconds(-1); Medir-SinTunel
Ver 'si todos los contadores se reinician no suma basura ni agrega punto' ($E.serie.Count -eq $n -and $T.sesD -eq 4e6) "$($E.serie.Count) $($T.sesD)"

"--- 6. Un archivo de consumo dañado se aparta y no se pisa"
. ([scriptblock]::Create(@($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Asegurar-Dia' }, $true))[0].Extent.Text))
function Guardar-Dia { }
$DirConsumo = $tmp; $hoy = (Get-Date).ToString('yyyy-MM-dd')
[IO.File]::WriteAllText((Join-Path $tmp "$hoy.json"), '{"apps":{"chrome.exe":{"u":1', $Utf8)
$Datos = @{ dia = $null }; $Historial = @{}
Asegurar-Dia
$apartado = @(Get-ChildItem $tmp -Filter "$hoy.no-legible-*.txt")
Ver 'el dañado queda aparte con su contenido' ($apartado.Count -eq 1 -and (Get-Content $apartado[0].FullName -Raw) -like '*chrome*') "$($apartado.Count)"
Ver 'ya no está el archivo del día (Guardar-Dia escribirá uno nuevo)' (-not (Test-Path (Join-Path $tmp "$hoy.json"))) ''
Ver 'el día sigue desde cero' ($Datos.dia.fecha -eq $hoy -and $Datos.dia.apps.Count -eq 0) ''
Ver 'se avisa' (@($script:ev | Where-Object { $_ -like '*no se pudo leer*' }).Count -eq 1) ''
[IO.File]::WriteAllText((Join-Path $tmp "$hoy.json"), '{"apps":{"x.exe":{"u":5,"d":7}}}', $Utf8); $Datos.dia = $null; Asegurar-Dia
Ver 'uno sano se carga como siempre' ($Datos.dia.apps.ContainsKey('x.exe') -and @(Get-ChildItem $tmp -Filter '*.no-legible-*').Count -eq 1) ''
Remove-Item (Join-Path $tmp "$hoy.json"); $Datos.dia = $null; Asegurar-Dia
Ver 'sin archivo no aparta nada' (@(Get-ChildItem $tmp -Filter '*.no-legible-*').Count -eq 1) ''
$ArchActividad = Join-Path $tmp 'actividad.json'; [IO.File]::WriteAllText($ArchActividad, "`0`0`0", $Utf8)
$Actividad = @{ tramos = (New-Object Collections.ArrayList); brechas = (New-Object Collections.ArrayList) }
Cargar-Actividad
Ver 'actividad.json dañado también se aparta' (-not (Test-Path $ArchActividad) -and @(Get-ChildItem $tmp -Filter 'actividad.no-legible-*').Count -eq 1) ''

"--- 4. Apagar los datos con el túnel del celular en error"
$script:detenido = 0; $script:fase = $null
function Detener-PC { $script:detenido++; $Proc.modo = $null }
function Fase($f, $m) { $S.fase = $f; $S.mensaje = $m }
function Monitor { }; function Bloquear-AnclajeWindows { }; function Reactivar-Pendientes { }; function Detener-Todo { throw 'no debía llamarse' }
$S = @{ quiere = $false; fase = 'error'; mensaje = 'El motor del celular se cerró' }; $Proc = @{ modo = 'celular' }; $E = @{ tunMsg = 'x'; redAppsPend = $false }; $Prio = @{}
Paso
Ver 'cierra el túnel del celular y queda detenido' ($script:detenido -eq 1 -and $S.fase -eq 'detenido' -and $null -eq $Proc.modo) "$($script:detenido) $($S.fase)"
Paso
Ver 'no repite nada después' ($script:detenido -eq 1) ''
$S = @{ quiere = $false; fase = 'error'; mensaje = 'otro error' }; $Proc = @{ modo = 'monitor' }
Paso
Ver 'en error con el monitoreo no toca el túnel (como antes)' ($script:detenido -eq 1 -and $S.fase -eq 'error') $S.fase

"--- 5. Limitador sin techo: no crece sin fin ni desborda"
$Prio = @{ altas = (New-Object Collections.ArrayList); redReg = 'wifi'; limD = 2e6; limU = 3e5; usoD = 1.5e6; usoU = 2e5; cambioT = (Get-Date).AddSeconds(-10); cuentaT = $null; partidaDesde = $null }
$Ajustes = @{ prioManual = @{ d = 0; u = 0 }; topeDescargas = 0 }
$puente = [pscustomobject]@{ Bajados = 0L; Subidos = 0L; Bajada = [pscustomobject]@{ Tasa = 0L }; Subida = [pscustomobject]@{ Tasa = 0L } }
function Red-Compartida { 'wifi' }; function Puente-De($r) { $puente }; function Wifi-Medido { $false }
function Cola-Red($r) { @{ cola = 2; umbral = 15; perdidas = 0 } }
$maxD = 0; $err = ''
try {
    for ($i = 0; $i -lt 600; $i++) {
        $puente.Bajados += 1500000L; $puente.Subidos += 200000L
        $Prio.cambioT = (Get-Date).AddSeconds(-4); $Prio.cuentaT = (Get-Date).AddSeconds(-1)
        Ajustar-Limite
        $maxD = [math]::Max($maxD, [double]$Prio.limD)
    }
} catch { $err = $_.Exception.Message }
Ver '600 vueltas de cola normal sin error' (-not $err) $err
Ver 'el límite vuelve a «libre» en vez de crecer sin fin' ($Prio.limD -eq 0 -and $maxD -lt 4 * 1.5e6 * 1.1) "limD=$($Prio.limD) max=$maxD"
Ver 'la subida también' ($Prio.limU -eq 0) $Prio.limU
$Prio.limD = 0; $Prio.cambioT = (Get-Date).AddSeconds(-5); function Cola-Red($r) { @{ cola = 40; umbral = 15; perdidas = 0 } }
function Top-Apps { @() }
$puente.Bajados += 5000000L; $Prio.cuentaT = (Get-Date).AddSeconds(-1); Ajustar-Limite
Ver 'con la cola alta vuelve a recortar desde «libre»' ($Prio.limD -gt 0 -and $Prio.limD -lt 5e6) $Prio.limD
$Prio = @{ altas = (New-Object Collections.ArrayList); redReg = 'wifi'; limD = 2e6; limU = 0; usoD = 1.5e6; usoU = 0; cambioT = (Get-Date).AddSeconds(-10); cuentaT = $null }
function Wifi-Medido { $true }; function Capacidad-Red($r) { @{ d = 4e6; u = 1e6 } }; function Cola-Red($r) { @{ cola = 2; umbral = 15; perdidas = 0 } }
for ($i = 0; $i -lt 100; $i++) { $puente.Bajados += 1500000L; $Prio.cambioT = (Get-Date).AddSeconds(-4); $Prio.cuentaT = (Get-Date).AddSeconds(-1); Ajustar-Limite }
Ver 'con techo conocido sigue subiendo hasta el techo (como antes)' ([math]::Abs($Prio.limD - 0.85 * 4e6) -lt 1) $Prio.limD

"--- 2. Cerrar programa: solo procesos de esta cuenta sin permisos de administrador"
$p = Start-Process -FilePath "$env:SystemRoot\System32\notepad.exe" -PassThru -WindowStyle Minimized
Start-Sleep -Milliseconds 800
try {
    $propio = Proceso-DelUsuario $p.Id
    $esAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if ($esAdmin) { Ver 'un proceso abierto desde una consola elevada es elevado: no se cierra' (-not $propio) '' }
    else { Ver 'un notepad propio sí' $propio '' }
} finally { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }
$lsass = @(Get-Process -Name lsass)[0].Id; $wl = @(Get-Process -Name winlogon)[0].Id; $svc = @(Get-Process -Name services)[0].Id
Ver 'lsass (sistema) no' (-not (Proceso-DelUsuario $lsass)) ''
Ver 'winlogon (sistema) no' (-not (Proceso-DelUsuario $wl)) ''
Ver 'services (sistema) no' (-not (Proceso-DelUsuario $svc)) ''
$algunSvc = @(Get-CimInstance Win32_Process -Filter "Name='svchost.exe'" | Select-Object -First 1)[0].ProcessId
Ver 'un svchost no' (-not (Proceso-DelUsuario $algunSvc)) ''
Ver 'un PID que no existe no' (-not (Proceso-DelUsuario 999999)) ''

"--- 3. Blindaje: «actualizacion» se ajusta sin entrar, y si es un enlace no se toca"
$script:llamadas = New-Object Collections.ArrayList
function icacls.exe { [void]$script:llamadas.Add(($args -join ' ')) }
$raiz = Join-Path $tmp 'raiz'; foreach ($s in @('scripts', 'ui', 'actualizacion')) { [void](New-Item -ItemType Directory (Join-Path $raiz $s)) }
[IO.File]::WriteAllText((Join-Path $raiz 'LEEME.txt'), 'x')
Aplicar-Permisos $raiz $true @('actualizacion')
# Aplicar-Permisos sí cambió los permisos de la raíz de prueba: se le devuelve el acceso al usuario (es su dueño).
& "$env:SystemRoot\System32\icacls.exe" $raiz /grant "*$([Security.Principal.WindowsIdentity]::GetCurrent().User.Value):(OI)(CI)F" /T /C /Q | Out-Null
$act =@($script:llamadas | Where-Object { $_ -like '*\actualizacion *' })
Ver 'actualizacion: dueño y reinicio, los dos sin /T' ($act.Count -eq 2 -and -not @($act | Where-Object { $_ -match '/T' }).Count) ($act -join ' ; ')
Ver 'las demás sí se recorren con /T' (@($script:llamadas | Where-Object { $_ -like '*\scripts /reset /T*' }).Count -eq 1) ($script:llamadas -join ' ; ')
Ver 'la raíz sola, sin /T' (@($script:llamadas | Where-Object { $_ -like "$raiz /setowner*" -and $_ -notmatch '/T' }).Count -eq 1) ''
$script:llamadas.Clear()
$destino = Join-Path $tmp 'ajena'; [void](New-Item -ItemType Directory $destino)
Remove-Item (Join-Path $raiz 'actualizacion'); cmd /c mklink /J (Join-Path $raiz 'actualizacion') $destino | Out-Null
Aplicar-Permisos $raiz $true @('actualizacion')
& "$env:SystemRoot\System32\icacls.exe" $raiz /grant "*$([Security.Principal.WindowsIdentity]::GetCurrent().User.Value):(OI)(CI)F" /T /C /Q | Out-Null
Ver 'si actualizacion se volvió un enlace, icacls no la toca' (-not @($script:llamadas | Where-Object { $_ -like '*actualizacion*' -or $_ -like '*ajena*' }).Count) ($script:llamadas -join ' ; ')
$Seg = @{ carpeta = 'blindada' }; $DirActualizacion = Join-Path $raiz 'actualizacion'; $script:ev.Clear()
Preparar-Actualizacion
Ver 'Preparar-Actualizacion no da permisos a un enlace' (@($script:ev | Where-Object { $_ -like '*es un enlace*' }).Count -eq 1) ($script:ev -join ' ; ')
cmd /c rmdir (Join-Path $raiz 'actualizacion') | Out-Null

"--- 1. Mudanza desde ProgramData: solo la carpeta que creó el motor"
$i = $src.IndexOf('if (Test-Path -LiteralPath $DirAntiguo) {'); $f = $src.IndexOf("`ntry { Cargar-Registro }", $i)
$bloque = $src.Substring($i, $f - $i)
$script:robo = 0; function robocopy.exe { $script:robo++ }
$script:arr = New-Object Collections.ArrayList; function Anotar-Arranque($m) { [void]$script:arr.Add($m) }
$DirPrograma = Join-Path $tmp 'datos-programa'
$DirAntiguo = Join-Path $tmp 'pd-de-usuario'; [void](New-Item -ItemType Directory $DirAntiguo)
. ([scriptblock]::Create($bloque))
Ver 'una carpeta creada por el usuario no se mueve' ($script:robo -eq 0 -and ($script:arr -join '') -like '*No se mov*') ($script:arr -join ' ; ')
$DirAntiguo = Join-Path $tmp 'pd-enlace'; cmd /c mklink /J $DirAntiguo $destino | Out-Null; $script:arr.Clear()
. ([scriptblock]::Create($bloque))
Ver 'un enlace no se mueve' ($script:robo -eq 0 -and ($script:arr -join '') -like '*es un enlace*') ($script:arr -join ' ; ')
cmd /c rmdir $DirAntiguo | Out-Null
Ver 'robocopy lleva /XJ' ($bloque -match '/XJ') ''

Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
"FALLAS: $script:fallas"
