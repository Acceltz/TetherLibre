$env:ProgramData = "/home/claude/prueba/p9i"; $env:SystemRoot = "/x"
Remove-Item -Recurse -Force /home/claude/prueba/p9i -ErrorAction SilentlyContinue
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/raiz'"))
$Modulos['prioridad'] = @{ nombre = 'prioridad' }   # desde 10n, el regulador y las salidas del Wi-Fi piden el módulo prioridad
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo, $DirLog, $DirDiag | Out-Null
$Protos = [hashtable]::Synchronized(@{})
function Evento($t,$m){ Write-Host "EVENTO $t $m" }
$Ajustes = Cargar-Ajustes
"AJUSTES: dominios=$(@($Ajustes.dominiosBloq).Count) limite=$($Ajustes.limiteCel.accion) nueva=$($Ajustes.alertaNueva)"
# límites
$Ajustes.limiteCel = Limite-Valido @{ dia = 1; mes = '3'; corte = 40; accion = 'apagar' }
"LIMITE validado: dia=$($Ajustes.limiteCel.dia) mes=$($Ajustes.limiteCel.mes) corte=$($Ajustes.limiteCel.corte) accion=$($Ajustes.limiteCel.accion)"
Asegurar-Dia; $hoy = $Datos.dia.fecha
$ayer = (Get-Date).AddDays(-1).ToString('yyyy-MM-dd'); $Resumen[$ayer] = @{ cu = 1MB; cd = 1.5MB }
$Datos.dia.cel = @{ u = 0.2MB; d = 0.7MB }
$S.quiere = $true
Revisar-Limites; "LIM tras 0.9MB: $(ConvertTo-Json $E.limite -Compress) alertas=$($E.alertas.Count) quiere=$($S.quiere)"
$Datos.dia.cel = @{ u = 0.3MB; d = 0.8MB }; $E.limT = [datetime]::MinValue
Revisar-Limites; "LIM tras 1.1MB: alertas=$(($E.alertas | % { $_.msg.Substring(0,40) }) -join ' || ') quiere=$($S.quiere)"
$E.limT = [datetime]::MinValue; Revisar-Limites; "LIM repetido no re-avisa: $($E.alertas.Count)"
"CICLO corte 15: $(Inicio-Ciclo 15) | corte 1: $(Inicio-Ciclo 1)"
# límite por app
$Ajustes.limitesApp = @{ 'qbittorrent.exe' = 1 }
$Datos.dia.appsCel = @{ 'qbittorrent.exe' = @{ u = 0.5MB; d = 0.6MB } }
$E.limT = [datetime]::MinValue; Revisar-Limites; "APP bloqueo: $(@($E.bloqueoLimite.Keys) -join ',')"
$Ses.usuario='u'; $Ses.clave='k'; $Ses.api='a'
$Ajustes.dominiosBloq = @('malo.example'); $PuertoNcsi = 0
Escribir-Texto /tmp/c9c.json (Config-PC 'celular'); Escribir-Texto /tmp/c9m.json (Config-PC 'monitor')
"CFG cel: " + ((Get-Content /tmp/c9c.json -Raw | ConvertFrom-Json).route.rules | % { ($_ | ConvertTo-Json -Compress) } | Select-String 'process_name|domain_suffix' | % { $_.Line.Substring(0, [math]::Min(90, $_.Line.Length)) }) -join ' || '
"CFG mon reglas: " + ((Get-Content /tmp/c9m.json -Raw | ConvertFrom-Json).route.rules.Count)
$Ajustes.dominiosBloq = @(); Escribir-Texto /tmp/c9m0.json (Config-PC 'monitor'); "CFG mon sin dominios: " + ((Get-Content /tmp/c9m0.json -Raw | ConvertFrom-Json).route.rules.Count)
# apps nuevas
$Resumen['2026-11-30'] = @{ apps = @{ 'viejo.exe' = @(1,2) } }
Cargar-AppsConocidas; "CONOCIDAS: $(@($AppsConocidas.Keys) -join ',') listas=$($E.appsListas)"
$script:paso = 0
function Clash($m,$r) { $script:paso++; if ($script:paso -eq 1) { return '{"downloadTotal":10,"uploadTotal":10,"connections":[]}' }
  return '{"downloadTotal":5000,"uploadTotal":600,"connections":[{"id":"a","metadata":{"network":"tcp","destinationIP":"1.2.3.4","destinationPort":"443","host":"x.com","processPath":"C:\\x\\nuevo.exe"},"upload":300,"download":3800,"start":"2026-12-01T10:00:00Z"},{"id":"b","metadata":{"network":"tcp","destinationIP":"1.2.3.4","destinationPort":"443","host":"x.com","processPath":"C:\\x\\viejo.exe"},"upload":3,"download":3,"start":"2026-12-01T10:00:00Z"}]}' }
$Proc.modo = 'celular'; Medir; Medir
"ALERTA nueva: $(($E.alertas | Select-Object -Last 1).msg) | appsCel: $(@($Datos.dia.appsCel.Keys) -join ',')"
$Ajustes.alertaNueva = $false
# acciones con validación (sin cortafuegos real)
foreach ($c in @(@{ accion = 'bloquear-ip'; ip = '127.0.0.1' }, @{ accion = 'cerrar-puerto'; puerto = '70000'; proto = 'TCP' }, @{ accion = 'cerrar-puerto'; puerto = '47800'; proto = 'TCP' }, @{ accion = 'quitar-regla'; id = 'otra' },
    @{ accion = 'terminar'; app = 'svchost.exe' }, @{ accion = 'bloquear-dominio'; dominio = 'no válido' }, @{ accion = 'limite-app'; app = 'x.exe'; mb = '250' }, @{ accion = 'nada' })) {
  try { $r = Accion $c; "ACC $($c.accion): ok $(ConvertTo-Json $r -Compress)" } catch { "ACC $($c.accion): $($_.Exception.Message)" }
}
function Reaplicar { 'reaplicar' | Out-Null }
$r = Accion @{ accion = 'bloquear-dominio'; dominio = '*.Ads.Example.COM.' }; "DOMINIO: $(@($Ajustes.dominiosBloq) -join ',')"
"LIMAPPS: $(ConvertTo-Json $Ajustes.limitesApp -Compress)"
Guardar-Ajustes; $a2 = Cargar-Ajustes; "RECARGA: dominios=$(@($a2.dominiosBloq) -join ',') limapps=$(ConvertTo-Json $a2.limitesApp -Compress) limite=$(ConvertTo-Json $a2.limiteCel -Compress)"
# aviso de malware en el momento
$Revision.malIp = @{ '6.6.6.6' = 'Feodo Tracker' }; $Revision.malDom = @{ 'malo.example' = 'ThreatFox' }
$n0 = $E.alertas.Count
Revisar-Destino 'x.exe' 'cdn.malo.example' '1.1.1.1'; Revisar-Destino 'x.exe' 'cdn.malo.example' '1.1.1.1'; Revisar-Destino 'y.exe' '6.6.6.6' '6.6.6.6'; Revisar-Destino 'z.exe' 'bueno.com' '2.2.2.2'; $Revision.malRed = @{ 1 = [Collections.ArrayList]@(,@(17436672L, 17440767L, 'Spamhaus DROP')) }; Revisar-Destino 'w.exe' 'raro.example' '1.10.20.7'; Revisar-Destino 'w.exe' '' '1.10.32.1'
"MALWARE avisos: $($E.alertas.Count - $n0) | $(($E.alertas | Select-Object -Last 2 | % { $_.msg.Substring(0,70) }) -join ' || ')"
# conexiones del propio motor
$E.tablaPuertos = @{ "tcp|50001" = $PID }; $E.tablaPuertosT = (Get-Date).AddSeconds(15); $E.connApp = @{}
"PID propio: $(Pid-Puerto 'tcp' '50001')"
$script:paso = 1
function Clash($m,$r) { return '{"downloadTotal":9000,"uploadTotal":900,"connections":[{"id":"p1","metadata":{"network":"tcp","sourcePort":"50001","destinationIP":"9.9.9.9","destinationPort":"443","host":"hole.cert.pl","processPath":"C:\\Windows\\System32\\WindowsPowerShell\\v1.0\\powershell.exe"},"upload":30,"download":3000,"start":"2026-12-01T10:00:00Z"}]}' }
$Ajustes.alertaNueva = $true; $n0 = $E.alertas.Count; Medir
"MOTOR: snap app=$($E.snap[0].app) alertas nuevas=$($E.alertas.Count - $n0) appsDia=$(@($Datos.dia.apps.Keys) -contains 'TetherLibre (motor)')"
Alerta 'aviso' 'prueba' 'apps?buscar=x.exe'; "ALERTA ir: $(($E.alertas | Select-Object -Last 1).ir)"
