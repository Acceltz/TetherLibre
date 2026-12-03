# Vigilancia de la red cada minuto y reglas del cortafuegos que no se repiten.
$env:ProgramData = "/home/claude/prueba/pdv"
$env:SystemRoot = "/tmp/sinwin"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/off/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo | Out-Null
function Evento($t, $m) { }
# 10d: el cortafuegos va en su hilo; aquí se corre en este mismo hilo (con los simulados) y se termina como en el bucle.
foreach ($x in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] -and $args[0].Left.Extent.Text -eq '$TrabajoFw' }, $false)) { . ([scriptblock]::Create($x.Extent.Text)) }
function Diferir($ctx, $guion, $argumentos, $fin, $datos, $pool) { $sal = [hashtable]::Synchronized(@{}); $a = @($argumentos); $a[0] = ''; & $guion $sal @a; & $fin $ctx $sal $datos }
function Json($ctx, $obj, $codigo = 200) { $script:resp = @{ obj = $obj; codigo = $codigo } }
${function:AccionMotor} = ${function:Accion}
function Accion($c) { $r = AccionMotor $c; if (-not $r.diferir) { return $r }; $x = $r.diferir; Diferir 'ctx' $x.guion $x.argumentos $x.fin $x.datos; if ($script:resp.codigo -ne 200) { throw [string]$script:resp.obj.error }; return $script:resp.obj }
# 1) Vigilancia: conexiones del sistema (simuladas como si las hubiera leído Expuesto), túnel y red conectada
function Expuesto { $E.conRemotas = @(@{ ip = '198.51.100.141'; programa = 'raro' }, @{ ip = '8.8.8.8'; programa = 'chrome' }, @{ ip = '1.10.20.7'; programa = 'svchost' }); return @{} }
$E.snap = @(@{ app = 'x.exe'; host = 'cdn.malo.example'; ip = '9.9.9.9' })
$Redes = @{ lista = @() }; $Redes.lista = @(@{ nombre = 'Wi-Fi'; red = 'CafeGratis'; puerta = @('192.168.0.1'); dns = @('6.6.6.6'); wifi = @{ ssid = 'CafeGratis'; seguridad = 'Abierta' } })
Vigilar-Red; "sin listas: alertas=$($E.alertas.Count) (solo el Wi-Fi abierto) → $($E.alertas[0].msg.Substring(0,60))"
$Revision.malIp = @{ '198.51.100.141' = 'IPsum'; '6.6.6.6' = 'Feodo Tracker' }; $Revision.malDom = @{ 'malo.example' = 'URLhaus' }
$Revision.malRed = @{ 1 = [Collections.ArrayList]@(, @(17436672L, 17440767L, 'Spamhaus DROP')) }
$E.vigilaT = $null; Vigilar-Red
"con listas: revisadas=$($E.vigilancia.n) alertas=$($E.alertas.Count): " + (($E.alertas | Select-Object -Skip 1 | % { $_.msg.Substring(0, [math]::Min(75, $_.msg.Length)) }) -join ' || ')
$E.vigilaT = $null; Vigilar-Red; "segunda vuelta no repite avisos: alertas=$($E.alertas.Count)"
Vigilar-Red; "antes del minuto no vuelve a revisar: $($E.vigilancia.n)"
# 2) Reglas: el mismo objetivo da el mismo nombre
"ids: $(Id-Regla 'ip|1.2.3.4') = $(Id-Regla 'IP|1.2.3.4') distinto de $(Id-Regla 'ip|1.2.3.5') | formato válido para quitar: $((Id-Regla 'ip|1.2.3.4') -match '^TetherLibre-[0-9a-f]{12}$')"
$FW = @{}
function Get-NetFirewallRule { param($Name, $Group, $ErrorAction) if ($Name -and $FW.ContainsKey($Name)) { return $FW[$Name] }; throw 'no existe' }
function New-NetFirewallRule { param($Name, $DisplayName, $Group, $Direction, $Program, $RemoteAddress, $LocalPort, $Protocol, $Action, $Profile, $ErrorAction) $FW[$Name] = $DisplayName; $script:ultimaIp = $RemoteAddress }
function Get-NetFirewallAddressFilter { param([Parameter(ValueFromPipeline = $true)]$x) process { [pscustomobject]@{ RemoteAddress = $script:ultimaIp } } }
function Clash($m, $r) { }
$r1 = Accion @{ accion = 'bloquear-ip'; ip = '198.51.100.141' }; $r2 = Accion @{ accion = 'bloquear-ip'; ip = '198.51.100.141' }
$r3 = Accion @{ accion = 'cerrar-puerto'; puerto = '3389'; proto = 'tcp' }; $r4 = Accion @{ accion = 'cerrar-puerto'; puerto = 3389; proto = 'TCP' }
"bloquear la misma IP dos veces → reglas=$($FW.Count) | 2.ª yaExistia=$($r2.yaExistia) | puerto dos veces yaExistia=$($r4.yaExistia) mismo id=$($r3.regla -eq $r4.regla)"
# 3) IP bloqueada: también va al túnel (sing-box) y se comprueba en Windows
# Igual que la real: devuelve la lista entera como un solo objeto (return , ...).
function Reglas-Firewall { return , @($FW.Keys | ForEach-Object { [ordered]@{ id = $_; nombre = [string]$FW[$_]; direccion = 'salida'; activa = $true } }) }
function New-NetFirewallRule { param($Name, $DisplayName, $Group, $Direction, $Program, $RemoteAddress, $LocalPort, $Protocol, $Action, $Profile, $ErrorAction) $FW[$Name] = $DisplayName; $script:ultimaIp = $RemoteAddress }
function Reaplicar { $script:reaplicado++ }; $script:reaplicado = 0; $Proc.pc = 1
$FW.Clear(); $r = Accion @{ accion = 'bloquear-ip'; ip = '203.0.113.9' }
"ip en el túnel: $($E.ipsBloq -join ',') | túnel rehecho: $script:reaplicado"
$Ajustes = Ajustes-Fabrica; $PuertoCanal = 1; $Ses.usuario = 'u'; $Ses.clave = 'c'
[IO.File]::WriteAllText('/tmp/c9l.json', (Config-PC 'celular')); [IO.File]::WriteAllText('/tmp/c9l-m.json', (Config-PC 'monitor'))
"regla sing-box: " + ((Get-Content /tmp/c9l.json -Raw | ConvertFrom-Json).route.rules | ? { $_.ip_cidr -and $_.action -eq 'reject' -and $_.ip_cidr -contains '203.0.113.9/32' } | % { ConvertTo-Json $_ -Compress })
$script:ultimaIp = '0.0.0.0'; function New-NetFirewallRule { param($Name, $DisplayName, $Group, $Direction, $Program, $RemoteAddress, $LocalPort, $Protocol, $Action, $Profile, $ErrorAction) $FW[$Name] = $DisplayName }
try { [void](Accion @{ accion = 'bloquear-ip'; ip = '198.51.100.7' }); 'NO detectó la regla mal guardada' } catch { "regla mal guardada → error: $($_.Exception.Message)" }
$FW.Clear(); $E.fwSincT = $null; Sincronizar-Bloqueos $false; "regla quitada en Windows → ip fuera del túnel: '$($E.ipsBloq -join ',')' | túnel rehecho: $script:reaplicado"
# 9n) Con varias reglas (un puerto cerrado y dos IP) las IP llegan todas al túnel.
function New-NetFirewallRule { param($Name, $DisplayName, $Group, $Direction, $Program, $RemoteAddress, $LocalPort, $Protocol, $Action, $Profile, $ErrorAction) $FW[$Name] = $DisplayName; $script:ultimaIp = $RemoteAddress }
$FW.Clear(); [void](Accion @{ accion = 'cerrar-puerto'; puerto = 139; proto = 'TCP' }); [void](Accion @{ accion = 'bloquear-ip'; ip = '198.51.100.44' }); [void](Accion @{ accion = 'bloquear-ip'; ip = '198.51.100.33' })
"varias reglas → ips en el túnel: '$($E.ipsBloq -join ',')' | reglas leídas por separado: $(@($E.reglasFw).Count)"
# 9n) La revisión de seguridad marca lo ya bloqueado y deja de contarlo.
$Ajustes.dominiosBloq = @('malo.example')
$Revision.resultado = [ordered]@{ t = '2026-01-01T12:00:00'; periodo = 'últimos 30 días'; listas = @(); resumen = '3 hallazgos de riesgo y 2 para revisar.'
    destinos = @([ordered]@{ destino = '198.51.100.44'; lista = 'IPsum'; nivel = 'riesgo' }, [ordered]@{ destino = '198.51.100.33'; lista = 'Spamhaus DROP'; nivel = 'riesgo' }, [ordered]@{ destino = 'cdn.malo.example'; lista = 'URLhaus'; nivel = 'riesgo' })
    senales = @([ordered]@{ app = 'x.exe'; destino = 'pool.minero.net (198.51.100.33:3333)'; motivo = 'minería'; nivel = 'revisar' }, [ordered]@{ app = 'y.exe'; destino = 'otro.net (5.6.7.8:9001)'; motivo = 'Tor'; nivel = 'revisar' })
    programas = @([ordered]@{ app = 'raro.exe'; ruta = 'C:\Temp\raro.exe'; nivel = 'riesgo'; motivos = @('carpeta temporal') }) }
$ra = Revision-Actual
"revisión con bloqueos → $($ra.resumen) | destinos: $(($ra.destinos | % nivel) -join ',') | señales: $(($ra.senales | % nivel) -join ',') | original intacto: $($Revision.resultado.destinos[0].nivel)"
$FW[(Id-Regla 'programa|C:\temp\RARO.exe')] = 'TetherLibre · bloquear raro.exe (todas las redes)'; Sincronizar-Bloqueos $true
"programa bloqueado → $((Revision-Actual).resumen)"
"puerto TCP 139 cerrado → Bloqueo-Activo=$(Bloqueo-Activo 'puerto|TCP|139') | UDP 139=$(Bloqueo-Activo 'puerto|UDP|139') | lista de expuestos se rehace: $($null -eq $E.expuesto)"
$FW.Clear(); $E.fwSincT = $null; Sincronizar-Bloqueos $true; "sin reglas → $((Revision-Actual).resumen)"
