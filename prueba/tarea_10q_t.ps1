# Motor 10q: arranque por la tarea «TetherLibre Motor» (sesión desde sesion.json), y Windows sin usar el anclaje USB del celular.
$env:ProgramData = "/home/claude/prueba/p10q"
Remove-Item -Recurse -Force /home/claude/prueba/p10q, /home/claude/prueba/r10q -ErrorAction SilentlyContinue
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/r10q'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
$Ajustes = Ajustes-Fabrica
$script:fallas = 0
function Ver([string]$n, $ok, $det = '') { if ($ok) { "OK    $n" } else { $script:fallas++; "FALLA $n | $det" } }
$script:ev = New-Object Collections.ArrayList
function Evento($t, $m) { [void]$script:ev.Add("${t}: $m") }

# 1) Sin argumentos, el motor toma la sesión de sesion.json (lo que hace la tarea)
$si = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.IfStatementAst] -and $args[0].Extent.Text -like '*sesion.json*' }, $false)[0]
Ver 'el motor tiene el bloque que lee sesion.json' ($null -ne $si) ''
$tok = 'A' * 43; $ver = 'B' * 43
$env:LOCALAPPDATA = '/tmp/la10q'; New-Item -ItemType Directory -Force /tmp/la10q/TetherLibre | Out-Null
[IO.File]::WriteAllText('/tmp/la10q/TetherLibre/sesion.json', "{`"token`":`"$tok`",`"verificador`":`"$ver`"}")
$Token = ''; $Verificador = ''; . ([scriptblock]::Create($si.Extent.Text))
Ver 'sin -Token lee token y verificador del archivo' ($Token -eq $tok -and $Verificador -eq $ver) "$Token / $Verificador"
$Token = 'C' * 43; $Verificador = 'D' * 43; . ([scriptblock]::Create($si.Extent.Text))
Ver 'con -Token (reinicio del motor) no toca la sesión' ($Token -eq ('C' * 43)) $Token
$p = $ast.ParamBlock.Parameters
Ver 'Token y Verificador ya no son obligatorios' (@($p | Where-Object { $_.Attributes.Extent.Text -match 'Mandatory' }).Count -eq 0) ''

# 2) Preparar-TareaMotor con el Programador de tareas simulado
$script:tarea = $null; $script:inicio = $null; $script:ops = @()
function Get-ScheduledTask { param($TaskName, $ErrorAction) $x = if ($TaskName -eq 'TetherLibre') { $script:inicio } else { $script:tarea }; if (-not $x) { throw 'no existe' }; $x }
function Set-ScheduledTask { param($TaskName, $Principal, $ErrorAction) $script:ops += "inicio $($Principal.RunLevel)"; $script:inicio.Principal = $Principal }
function Unregister-ScheduledTask { param($TaskName, $Confirm, $ErrorAction) $script:ops += "quitar $TaskName"; $script:tarea = $null }
function New-ScheduledTaskAction { param($Execute, $Argument, $WorkingDirectory) [pscustomobject]@{ Execute = $Execute; Arguments = $Argument; WorkingDirectory = $WorkingDirectory } }
function New-ScheduledTaskPrincipal { param($UserId, $LogonType, $RunLevel) [pscustomobject]@{ UserId = $UserId; LogonType = $LogonType; RunLevel = $RunLevel } }
function New-ScheduledTaskSettingsSet { param([switch]$AllowStartIfOnBatteries, [switch]$DontStopIfGoingOnBatteries, $ExecutionTimeLimit, $MultipleInstances, $Priority) [pscustomobject]@{ limite = $ExecutionTimeLimit; varias = $MultipleInstances } }
function Register-ScheduledTask { param($TaskName, $Action, $Principal, $Settings, $Description, [switch]$Force, $ErrorAction)
    $script:ops += "crear $TaskName"; $script:tarea = [pscustomobject]@{ Actions = @($Action); Principal = $Principal; Settings = $Settings } }
$env:SystemRoot = '/C/Windows'
# En Linux no hay identidad de Windows: la función se carga con un usuario fijo.
$fp = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Preparar-TareaMotor' }, $true)[0].Extent.Text
. ([scriptblock]::Create($fp.Replace('[Security.Principal.WindowsIdentity]::GetCurrent().Name', "'PC\usuario'").Replace('[Security.Principal.WindowsIdentity]::GetCurrent().User.Value', "'S-1-5-21-9-1001'")))
$lz = '/tmp/l10q/lanzador.ps1'; New-Item -ItemType Directory -Force /tmp/l10q | Out-Null; Remove-Item $lz -ErrorAction SilentlyContinue
$Raiz = 'D:\Programas\TetherLibre'; $texto = Texto-Lanzador
$script:inicio = [pscustomobject]@{ Principal = [pscustomobject]@{ UserId = 'usuario'; RunLevel = 'Highest' } }
$sal = @{}; Preparar-TareaMotor $sal 'TetherLibre Motor' $lz $texto $true 'TetherLibre'
Ver 'sin tarea la crea' ($sal.res -eq 'lista' -and $script:ops -contains 'crear TetherLibre Motor') ($script:ops -join ',')
$a = $script:tarea.Actions[0]
Ver 'la tarea corre el lanzador de la carpeta de datos, no el programa' ($a.Arguments -like "*-File `"$lz`"" -and $a.Arguments -notlike '*Programas*' -and $a.Execute -like '*powershell.exe') "$($a.Execute) $($a.Arguments)"
Ver 'escribe el lanzador con la carpeta del programa' ((Test-Path $lz) -and [IO.File]::ReadAllText($lz) -eq $texto -and $texto.Contains('$raiz = ''D:\Programas\TetherLibre''')) ''
Ver 'como administrador, sin límite de tiempo y sin duplicar el motor' ($script:tarea.Principal.RunLevel -eq 'Highest' -and $script:tarea.Settings.limite -eq [TimeSpan]::Zero -and $script:tarea.Settings.varias -eq 'IgnoreNew') ''
Ver 'el inicio con Windows pasa a abrir la ventana sin administrador' ($script:inicio.Principal.RunLevel -eq 'Limited') ($script:ops -join ',')
$script:ops = @(); $sal = @{}; Preparar-TareaMotor $sal 'TetherLibre Motor' $lz $texto $true 'TetherLibre'
Ver 'si ya está igual no la vuelve a registrar' ($script:ops.Count -eq 0 -and -not $sal.res -and -not $sal.error) ($script:ops -join ',')
$script:tarea.Principal = [pscustomobject]@{ UserId = 'otra'; RunLevel = 'Highest' }; $sal = @{}; Preparar-TareaMotor $sal 'TetherLibre Motor' $lz $texto $true 'TetherLibre'
Ver 'si la registró otra cuenta de Windows la vuelve a registrar para esta' ($sal.res -eq 'lista' -and $script:tarea.Principal.UserId -eq 'PC\usuario') ''
[IO.File]::WriteAllText($lz, 'cambiado'); $sal = @{}; Preparar-TareaMotor $sal 'TetherLibre Motor' $lz $texto $true 'TetherLibre'
Ver 'si el lanzador cambió lo reescribe' ([IO.File]::ReadAllText($lz) -eq $texto) ''
$Raiz = 'D:\Otra ''copia'''; $t2 = Texto-Lanzador
Ver 'una carpeta con comillas queda bien escrita en el lanzador' ($t2.Contains('$raiz = ''D:\Otra ''''copia''''''')) ''
$script:ops = @(); $sal = @{}; Preparar-TareaMotor $sal 'TetherLibre Motor' $lz $texto $false 'TetherLibre'
Ver 'sin carpeta blindada la quita' ($sal.res -eq 'quitada' -and $null -eq $script:tarea) ($script:ops -join ',')
$script:ops = @(); $sal = @{}; Preparar-TareaMotor $sal 'TetherLibre Motor' $lz $texto $false 'TetherLibre'
Ver 'sin carpeta blindada y sin tarea no hace nada' ($script:ops.Count -eq 0 -and -not $sal.res) ''
function Register-ScheduledTask { throw 'Acceso denegado' }
$sal = @{}; Preparar-TareaMotor $sal 'TetherLibre Motor' $lz $texto $true 'TetherLibre'
Ver 'si Windows no la deja crear lo informa' ($sal.error -like '*Acceso denegado*') "$($sal.error)"

# 2b) El lanzador en otro proceso, con Windows simulado: solo abre el motor si nada de la ruta es enlace, el archivo y las
# carpetas son solo de administradores y la ventana está abierta; deja el motivo en lanzador.log
function Probar-Lanzador([string]$duenioArch, [string]$duenioDir, [string]$quienEscribe, [string]$enlace, [bool]$ventana, [int]$generico = 0) {
    $r = '/tmp/l10q/prog/TetherLibre'; New-Item -ItemType Directory -Force "$r/scripts" | Out-Null
    Set-Content "$r/scripts/servidor.ps1" "'abierto' | Set-Content /tmp/l10q/marca.txt"
    Remove-Item /tmp/l10q/marca.txt, /tmp/l10q/prog/TetherLibre/datos-programa/lanzador.log -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force /tmp/l10q/prog/TetherLibre/datos-programa | Out-Null
    $Raiz = $r
    $tl = (Texto-Lanzador).Replace('$fijo.GetAccessControl()', '(AclDe ''archivo'')').Replace('[IO.Directory]::GetAccessControl($d)', '(AclDe $d)').Replace('(Ruta-Final $fijo)', '(RutaSimulada)')
    $proc = if ($ventana) { "[pscustomobject]@{ Path = '$r/TetherLibre.exe' }" } else { '' }
    $derechos = if ($generico) { "$generico" } else { "[Security.AccessControl.FileSystemRights]'Modify'" }
    $prev = @(
        "`$env:ProgramData = '/tmp/l10q/pd'",
        "class Sid {`n [string]`$Value`n Sid([string]`$v) { `$this.Value = `$v }`n}",
        "class Regla {`n [string]`$AccessControlType = 'Allow'`n [object]`$IdentityReference`n [object]`$FileSystemRights`n}",
        "class AclF {`n [string]`$duenio`n [object[]]`$reglas`n [object] GetOwner([type]`$t) { return [Sid]::new(`$this.duenio) }`n [object[]] GetAccessRules([bool]`$a, [bool]`$b, [type]`$t) { return `$this.reglas }`n}",
        "function AclDe([string]`$que) { `$a = [AclF]::new(); `$a.duenio = if (`$que -eq 'archivo') { '$duenioArch' } else { '$duenioDir' }; `$g = [Regla]::new(); `$g.IdentityReference = [Sid]::new('$quienEscribe'); `$g.FileSystemRights = $derechos; `$a.reglas = @(`$g); `$a }",
        "function RutaSimulada { if ('$enlace') { '/tmp/l10q/real/TetherLibre/scripts/servidor.ps1' } else { [IO.Path]::Combine('$r', 'scripts', 'servidor.ps1') } }",
        "function Get-Process { param(`$Name, `$ErrorAction) $proc }"
    ) -join "`n"
    $pl = "param([string]`$Token = '', [string]`$Verificador = '')`n"
    $tl.Replace($pl, $pl + $prev + "`n") | Set-Content /tmp/l10q/correr.ps1
    pwsh -NoProfile -File /tmp/l10q/correr.ps1 *> /tmp/l10q/salida.txt
    $log = if (Test-Path /tmp/l10q/prog/TetherLibre/datos-programa/lanzador.log) { Get-Content /tmp/l10q/prog/TetherLibre/datos-programa/lanzador.log -Raw } else { '' }
    return @{ codigo = $LASTEXITCODE; abierto = (Test-Path /tmp/l10q/marca.txt); log = $log }
}
$adm = 'S-1-5-32-544'; $sys = 'S-1-5-18'; $usu = 'S-1-5-21-1-2-3-1001'
$x = Probar-Lanzador $adm $adm $sys '' $true
Ver 'todo de administradores y ventana abierta: abre el motor' ($x.abierto -and -not $x.log) "código $($x.codigo) $($x.log) $(Get-Content /tmp/l10q/salida.txt -Raw)"
$x = Probar-Lanzador $adm $usu $sys '' $true
Ver 'carpeta cambiada por una del usuario: no abre nada y lo anota' (-not $x.abierto -and $x.codigo -eq 9 -and $x.log -like '*no es solo de administradores*') "código $($x.codigo) $($x.log)"
$x = Probar-Lanzador $usu $adm $sys '' $true
Ver 'servidor.ps1 de otro dueño: no abre nada' (-not $x.abierto -and $x.codigo -eq 9) "código $($x.codigo)"
$x = Probar-Lanzador $adm $adm $usu '' $true
Ver 'archivo o carpeta en la que el usuario puede escribir: no abre nada' (-not $x.abierto -and $x.codigo -eq 9) "código $($x.codigo)"
$x = Probar-Lanzador $adm $adm $usu '' $true 0x40000000
Ver 'también si el permiso de escritura es genérico (GENERIC_WRITE)' (-not $x.abierto -and $x.codigo -eq 9) "código $($x.codigo)"
$x = Probar-Lanzador $adm $adm $sys '/tmp/l10q/prog' $true
Ver 'la ruta pasa por un enlace (la ruta final no coincide): no abre nada y lo anota' (-not $x.abierto -and $x.codigo -eq 9 -and $x.log -like '*pasa por un enlace*') "código $($x.codigo) $($x.log)"
$x = Probar-Lanzador $adm $adm $sys '' $false
Ver 'sin la ventana de TetherLibre abierta: no abre nada' (-not $x.abierto -and $x.codigo -eq 8 -and $x.log -like '*ventana*') "código $($x.codigo)"
$lt = Texto-Lanzador
Ver 'el lanzador fija servidor.ps1 abierto antes de revisarlo y lo deja abierto' ($lt.IndexOf('[IO.File]::Open($guion') -lt $lt.IndexOf('(Ruta-Final $fijo)') -and $lt.IndexOf('(Ruta-Final $fijo)') -lt $lt.IndexOf('GetAccessControl()') -and $lt -notmatch '\$fijo\.(Close|Dispose)') ''
Ver 'el lanzador devuelve el código de salida del motor y le pasa la sesión si la recibe' ($lt.TrimEnd().EndsWith("& `$guion -Token `$Token -Verificador `$Verificador`nexit `$LASTEXITCODE") -and $lt.Contains("param([string]`$Token = '', [string]`$Verificador = '')")) ''
Ver 'la tarea solo se crea si la ruta real coincide' ($src.Contains("-and `$E.rutaExacta), `$NombreTarea)") -and $src.Contains('$E.rutaExacta = ((Ruta-Final $PSCommandPath) -eq $PSCommandPath)')) ''
Ver 'Ruta-Final sin Windows devuelve vacío en vez de romperse' ((Ruta-Final '/etc/hostname') -eq '') ''
$Raiz = 'D:\Prog[1]\TetherLibre'; $lb = Texto-Lanzador; $Raiz = '/tmp/l10q/prog/TetherLibre'
Ver 'el lanzador rechaza carpetas con corchetes o acento grave' ($lb.IndexOf("if (`$raiz -match '[\[\]``]') { Salir 9") -ge 0 -and $lb.IndexOf("if (`$raiz -match") -lt $lb.IndexOf('[IO.File]::Open($guion')) ''
Ver 'y la tarea no se crea para esas carpetas' ($src.Contains("(`$Seg.carpeta -eq 'blindada' -and `$Raiz -notmatch '[\[\]``]' -and `$E.rutaExacta)")) ''
$fr = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Relanzar-Motor' }, $true)[0].Extent.Text
$script:lanzado = $null; function Start-Process { param($FilePath, $ArgumentList, $WindowStyle, $WorkingDirectory) $script:lanzado = $ArgumentList }
. ([scriptblock]::Create($fr)); $DirPrograma = '/tmp/l10q/prog/TetherLibre/datos-programa'; $Seg = @{ carpeta = 'blindada' }; $Token = 'T' * 43; $Verificador = 'V' * 43
$Raiz = 'D:\Programas\TetherLibre'; [IO.File]::WriteAllText("$DirPrograma/lanzador.ps1", (Texto-Lanzador)); $E.rutaExacta = $true
Relanzar-Motor
Ver 'con la carpeta blindada el reinicio del motor pasa por el lanzador, con la sesión' ($script:lanzado -like '*-File "/tmp/l10q/prog/TetherLibre/datos-programa/lanzador.ps1" -Token TTT*' -and $script:lanzado -like '*-Verificador VVV*') "$script:lanzado"
Set-Content "$DirPrograma/lanzador.ps1" 'de otra copia'; Relanzar-Motor
Ver 'si el lanzador es de otra copia se reinicia directo' ($script:lanzado -like '*servidor*' -or $script:lanzado -notlike '*lanzador.ps1*') "$script:lanzado"
[IO.File]::WriteAllText("$DirPrograma/lanzador.ps1", (Texto-Lanzador)); $E.rutaExacta = $false; Relanzar-Motor
Ver 'si la ruta real no coincide (subst, nombre corto) se reinicia directo' ($script:lanzado -notlike '*lanzador.ps1*' -and $script:lanzado -like '*-Token*') "$script:lanzado"
$E.rutaExacta = $true
$Seg.carpeta = 'abierta'; Relanzar-Motor
Ver 'sin blindar se reinicia como antes, con la sesión' ($script:lanzado -like '*-Token*') "$script:lanzado"
Remove-Item Function:\Start-Process

# 3) Windows no usa el anclaje USB del celular
$Redes = [hashtable]::Synchronized(@{ lista = @() })
$script:dif = @()
function Diferir($ctx, $guion, [object[]]$argumentos, [scriptblock]$fin, $dato) { $script:dif += , @{ args = $argumentos; fin = $fin } }
$Ajustes.apagarAnclaje = $true; $E.usbBloqueando = $false; $E.usbEspera = [datetime]::MinValue; $ArchAnclajeOff = '/tmp/l10q/anclaje-desactivado.txt'
$Redes.lista = @([ordered]@{ nombre = 'Wi-Fi'; tipo = 'Wi-Fi'; conectividad = 'Internet'; puerta = @('192.168.0.1') }, [ordered]@{ nombre = 'Ethernet 7'; tipo = 'USB'; conectividad = 'Internet'; descripcion = 'Remote NDIS based Internet Sharing Device' })
Bloquear-AnclajeWindows
Ver 'con el anclaje USB en Windows pide desactivar solo ese adaptador' ($script:dif.Count -eq 1 -and (@($script:dif[0].args[0]) -join ',') -eq 'Ethernet 7' -and $script:dif[0].args[1] -eq $false -and $script:dif[0].args[2] -eq $ArchAnclajeOff) "$($script:dif.Count) $(@($script:dif[0].args[0]) -join ',')"
Bloquear-AnclajeWindows
Ver 'mientras lo desactiva no lo pide otra vez' ($script:dif.Count -eq 1) "$($script:dif.Count)"
& $script:dif[0].fin $null @{ res = 'Ethernet 7' }
Ver 'avisa que lo desactivó' (($script:ev -join '|') -like '*anclaje USB del celular (Ethernet 7): se desactivó*' -and -not $E.usbBloqueando) ($script:ev -join '|')
Bloquear-AnclajeWindows
Ver 'espera unos segundos a que Windows lo quite de la lista' ($script:dif.Count -eq 1) "$($script:dif.Count)"
$E.usbEspera = [datetime]::MinValue; $script:ev.Clear(); Bloquear-AnclajeWindows; & $script:dif[1].fin $null @{ error = 'Acceso denegado' }
Ver 'si no se puede, avisa que lo apague en el celular' (($script:ev -join '|') -like '*no se pudo desactivar*apágalo en el celular*') ($script:ev -join '|')
$Ajustes.apagarAnclaje = $false; $E.usbEspera = [datetime]::MinValue; $n0 = $script:dif.Count; Bloquear-AnclajeWindows
Ver 'con el ajuste apagado no lo toca' ($script:dif.Count -eq $n0) ''
$Ajustes.apagarAnclaje = $true; $Redes.lista = @([ordered]@{ nombre = 'Wi-Fi'; tipo = 'Wi-Fi' }); Bloquear-AnclajeWindows
Ver 'sin anclaje en Windows no hace nada' ($script:dif.Count -eq $n0) ''
$Redes.lista = @([ordered]@{ nombre = 'Wi-Fi'; tipo = 'Wi-Fi'; conectividad = 'Sin internet' }, [ordered]@{ nombre = 'Ethernet 7'; tipo = 'USB'; conectividad = 'Internet'; descripcion = 'Remote NDIS based Internet Sharing Device' })
$E.usbEspera = [datetime]::MinValue; $n0 = $script:dif.Count; $script:ev.Clear(); Bloquear-AnclajeWindows; Bloquear-AnclajeWindows
Ver 'si es la única red con internet no la desactiva y avisa una sola vez' ($script:dif.Count -eq $n0 -and @($script:ev | Where-Object { $_ -like '*única red con internet*' }).Count -eq 1) ($script:ev -join '|')
$S.fase = 'detenido'; $Redes.lista = @([ordered]@{ nombre = 'TetherLibre'; tipo = 'TetherLibre'; conectividad = 'Internet' }, [ordered]@{ nombre = 'Ethernet 7'; tipo = 'USB'; conectividad = 'Internet'; descripcion = 'Remote NDIS based Internet Sharing Device' }); $n1 = $script:dif.Count; $E.usbSolo = $false; Bloquear-AnclajeWindows
Ver 'en monitoreo el túnel no cuenta como otra red: no la desactiva' ($script:dif.Count -eq $n1) ''
$S.fase = 'conectado'; $Redes.lista = @([ordered]@{ nombre = 'TetherLibre'; tipo = 'TetherLibre'; conectividad = 'Internet' }, [ordered]@{ nombre = 'Ethernet 7'; tipo = 'USB'; conectividad = 'Internet'; descripcion = 'Remote NDIS based Internet Sharing Device' }); Bloquear-AnclajeWindows
Ver 'con el túnel por el celular dando internet sí lo desactiva' ($script:dif.Count -eq $n0 + 1) ''
$S.fase = 'detenido'; $S.serial = $null; $E.usbEspera = [datetime]::MinValue; $E.usbBloqueando = $false; $E.usbSolo = $false; $n3 = $script:dif.Count
$Redes.lista = @([ordered]@{ nombre = 'WARP'; tipo = 'Otra'; conectividad = 'Internet'; puerta = @() }, [ordered]@{ nombre = 'Ethernet 9'; tipo = 'USB'; conectividad = 'Internet'; descripcion = 'Dispositivo de uso compartido de Internet basado en NDIS remoto' }); Bloquear-AnclajeWindows
Ver 'una VPN montada encima del anclaje no cuenta como otra red: no lo desactiva' ($script:dif.Count -eq $n3) ''
$Redes.lista = @([ordered]@{ nombre = 'Wi-Fi'; tipo = 'Wi-Fi'; conectividad = 'Internet'; puerta = @('192.168.0.1') }, [ordered]@{ nombre = 'Ethernet 9'; tipo = 'USB'; conectividad = 'Internet'; descripcion = 'Dispositivo de uso compartido de Internet basado en NDIS remoto' }); $E.usbSolo = $false; Bloquear-AnclajeWindows
Ver 'el anclaje con el nombre en español se desactiva aunque el celular no esté a la vista' ($script:dif.Count -eq $n3 + 1) ''
$E.usbEspera = [datetime]::MinValue; $E.usbBloqueando = $false; $S.serial = $null; $n2 = $script:dif.Count
$Redes.lista = @([ordered]@{ nombre = 'Wi-Fi'; tipo = 'Wi-Fi'; conectividad = 'Internet'; puerta = @('192.168.0.1') }, [ordered]@{ nombre = 'Ethernet 8'; tipo = 'USB'; conectividad = 'Internet'; descripcion = 'UsbNcm Host Device' }); Bloquear-AnclajeWindows
Ver 'un dock o módem USB (NCM) sin celular a la vista no se toca' ($script:dif.Count -eq $n2) ''
$S.serial = 'ABC'; Bloquear-AnclajeWindows
Ver 'con el celular a la vista por adb, su anclaje NCM sí se desactiva' ($script:dif.Count -eq $n2 + 1) ''
# Desactivar-Adaptadores con Windows simulado: anota lo propio y reactiva solo eso
$script:win = @{}
function Disable-NetAdapter { param([Parameter(ValueFromPipeline)]$a, $Confirm) process { if ($a.Name -eq 'Roto') { throw 'no se pudo' }; $script:win[$a.Name] = 'off' } }
function Get-NetAdapter { param([switch]$IncludeHidden, $ErrorAction) foreach ($k in @($script:win.Keys)) { [pscustomobject]@{ Name = $k; PnPDeviceID = "USB\VID_18D1&PID_$k" } } }
function Enable-NetAdapter { param([Parameter(ValueFromPipeline)]$a, $Confirm) process { $script:win[$a.Name] = 'on' } }
Remove-Item $ArchAnclajeOff -ErrorAction SilentlyContinue; $script:win['Mi dock'] = 'off'; $script:win['Ethernet 7'] = 'on'; $script:win['Roto'] = 'on'; $script:win['Red [2]'] = 'on'
$sal = @{}; Desactivar-Adaptadores $sal ([string[]]@('Red [2]')) $false $ArchAnclajeOff
Ver 'un nombre con corchetes se desactiva por nombre exacto' ($script:win['Red [2]'] -eq 'off' -and $script:win['Mi dock'] -eq 'off' -and -not $sal.error) "$($sal.error)"
Remove-Item $ArchAnclajeOff
$sal = @{}; Desactivar-Adaptadores $sal ([string[]]@('Ethernet 7', 'Roto')) $false $ArchAnclajeOff
Ver 'desactiva y anota solo los que pudo' ($script:win['Ethernet 7'] -eq 'off' -and (@([IO.File]::ReadAllLines($ArchAnclajeOff)) -join ',') -eq "Ethernet 7`tUSB\VID_18D1&PID_Ethernet 7" -and $sal.error -like 'Roto:*') "$($sal.error)"
$sal = @{}; Desactivar-Adaptadores $sal ([string[]]@('Ethernet 7')) $false $ArchAnclajeOff
Ver 'no anota dos veces el mismo' (@([IO.File]::ReadAllLines($ArchAnclajeOff)).Count -eq 1) ''
$sal = @{}; Desactivar-Adaptadores $sal ([string[]]@()) $true $ArchAnclajeOff
Ver 'al apagar el ajuste reactiva solo lo que desactivó TetherLibre' ($script:win['Ethernet 7'] -eq 'on' -and $script:win['Mi dock'] -eq 'off' -and @([IO.File]::ReadAllLines($ArchAnclajeOff)).Count -eq 0 -and $sal.res -eq 'Ethernet 7') "$($sal.res)"
[IO.File]::WriteAllLines($ArchAnclajeOff, [string[]]@('Desconectado')); $sal = @{}; Desactivar-Adaptadores $sal ([string[]]@()) $true $ArchAnclajeOff
Ver 'si no puede reactivar uno sin identificador lo deja anotado y lo informa' ((@([IO.File]::ReadAllLines($ArchAnclajeOff)) -join ',') -eq 'Desconectado' -and $sal.error -like 'Desconectado:*') "$($sal.error)"
'#!/bin/sh' + "`nprintf '%s\n' `"`$*`" > /tmp/l10q/pnputil.log" | Set-Content /tmp/l10q/pnputil.exe; chmod +x /tmp/l10q/pnputil.exe; $env:PATH = "/tmp/l10q:$env:PATH"
[IO.File]::WriteAllLines($ArchAnclajeOff, [string[]]@("Ausente`tUSB\VID_18D1&PID_4EE7\0001")); $sal = @{}; Desactivar-Adaptadores $sal ([string[]]@()) $true $ArchAnclajeOff
Ver 'con el celular desconectado lo reactiva por su identificador (pnputil)' ((Get-Content /tmp/l10q/pnputil.log) -eq '/enable-device USB\VID_18D1&PID_4EE7\0001' -and @([IO.File]::ReadAllLines($ArchAnclajeOff)).Count -eq 0 -and -not $sal.error) "$($sal.error)"
$tipo = switch -regex ("Ethernet|UsbNcm Host Device|Ethernet 9") { 'TetherLibre|Wintun' { 'TetherLibre'; break } '^Wireless' { 'Wi-Fi'; break } 'Remote NDIS|RNDIS|UsbNcm' { 'USB'; break } default { 'Otra' } }
Ver 'el anclaje USB por NCM y con nombres en español también se reconoce' ($tipo -eq 'USB' -and $src.Contains("'Remote NDIS|RNDIS|UsbNcm|NDIS remoto' { 'USB'") -and $src.Contains("'Internet Sharing|uso compartido de Internet'")) $tipo

# 4) adb sin pasar por el shell de Windows (que pregunta «¿Desea ejecutar este archivo?»)
$cuerpo = ($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Abrir-ServidorAdb' }, $true)[0]).Extent.Text
Ver 'adb se abre con UseShellExecute apagado' ($cuerpo -match 'UseShellExecute = \$false' -and $cuerpo -notmatch 'Start-Process') ''
'#!/bin/sh' + "`necho `"`$*`" > /tmp/adb10q.log" | Set-Content /tmp/adb10q.sh; chmod +x /tmp/adb10q.sh; Remove-Item /tmp/adb10q.log -ErrorAction SilentlyContinue
Abrir-ServidorAdb /tmp/adb10q.sh
Ver 'y arranca el servicio de adb' ((Get-Content /tmp/adb10q.log -ErrorAction SilentlyContinue) -eq 'start-server') ''
"FALLAS: $script:fallas"
