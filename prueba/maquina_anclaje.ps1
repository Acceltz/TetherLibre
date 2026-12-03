$env:ProgramData = "/home/claude/prueba/pd"
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/off/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$Ajustes = @{ discreto = $true; dns = 'cloudflare'; bloqueadas = @(); monitoreo = $true; apagarAnclaje = $true }; $Ses.api = 'x'
$log = New-Object Collections.ArrayList
function Evento($t, $m) { [void]$log.Add("${t}: $m") }
function Verificar-Paquete($k) { $true }
function Iniciar-ServidorAdb { }
function Buscar-Celular { @{ serial = 'ABC' } }
function Leer-InfoCelular { $S.cel = @{ marca = 'Marca'; modelo = 'Modelo'; abi = 'arm64-v8a'; operador = 'Operador'; red = '4G · LTE'; anclaje = $(if ($script:conAnclaje) { 'Anclaje USB' } else { '' }) } }
function Red-Actual { 'RedPrueba · Wi-Fi' }
function Detener-Celular { }
function Adb { if (((@($args) | % { $_ }) -join " ") -match 'setFunctions') { $script:apagado++; $script:conAnclaje = $false }; @{ codigo = 0; texto = 'igual' } }
$script:conAnclaje = $true; $script:apagado = 0
function Get-FileHash { [pscustomobject]@{ Hash = 'IGUAL' } }
function Huella-Cache { 'igual' }
function Abrir-Canal { $Proc.cel = [pscustomobject]@{ HasExited = $false }; Fase 'canal' 'Abriendo el canal USB' }
function Probar-Canal { $true }
function Clash($m, $r) { '{}' }
$script:nPc = 0
function Iniciar-PC([string]$modo) { $script:nPc++; $Proc.pc = [pscustomobject]@{ HasExited = $false; Id = 0 }; $Proc.modo = $modo; $Proc.inicioPc = Get-Date }
function Detener-PC { $Proc.pc = $null; $Proc.modo = $null }
function Paso-Ver($etq) { try { Paso } catch { Error-Fase $_.Exception.Message }; "{0,-34} fase={1,-12} modo={2,-8} msg={3}" -f $etq, $S.fase, $Proc.modo, $S.mensaje }
Paso-Ver 'Abre la app (celular apagado)'
Paso-Ver 'Siguiente segundo'
$S.quiere = $true
1..7 | ForEach-Object { Paso-Ver "Usar celular · paso $_" }
$Proc.cel.HasExited = $true
Paso-Ver 'Se suelta el cable'
$S.quiere = $false
Paso-Ver 'Apaga datos del celular'
Paso-Ver 'Siguiente segundo'
"Inicios de sing-box: $script:nPc | anclaje apagado: $script:apagado"
$log | Select-Object -Last 3
$Eventos = New-Object Collections.ArrayList; [void]$Eventos.Add([ordered]@{t="x";tipo="info";msg="prueba"})
Escribir-Diagnostico
Get-Content (Join-Path $DirDiag "estado.json") -Raw | ConvertFrom-Json | Select-Object versionApp,fase,modo,quiere,procesos | Format-List
