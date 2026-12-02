# Vigilancia de la red cada minuto y reglas del cortafuegos que no se repiten.
$env:ProgramData = "/home/claude/prueba/pdv"
$env:SystemRoot = "/tmp/sinwin"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/off/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo | Out-Null
function Evento($t, $m) { }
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
function Reglas-Firewall { return @($FW.Keys | ForEach-Object { [ordered]@{ id = $_; nombre = [string]$FW[$_]; direccion = 'salida'; activa = $true } }) }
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
