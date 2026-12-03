$env:ProgramData = "/home/claude/prueba/p9h"
$env:SystemRoot = "/x"
Remove-Item -Recurse -Force /home/claude/prueba/p9h -ErrorAction SilentlyContinue
$ErrorActionPreference = 'Stop'
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$ini = $src.IndexOf('# ======================= Constantes'); $fin = $src.IndexOf('# ======================= Utilidades')
Invoke-Expression ($src.Substring($ini, $fin - $ini).Replace('Split-Path -Parent $PSScriptRoot', "'/home/claude/prueba/raiz'"))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($mf in @(Get-ChildItem /home/claude/kit/TetherLibre/scripts/modulos/*.ps1 -ErrorAction SilentlyContinue)) { foreach ($f in [System.Management.Automation.Language.Parser]::ParseFile($mf.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) } }
$i2 = $src.IndexOf('$RevisorSeguridad = {'); $f2 = $src.IndexOf('function Pedir-Revision'); Invoke-Expression $src.Substring($i2, $f2 - $i2)
New-Item -ItemType Directory -Force $DirDatos, $DirConsumo, $DirLog, $DirDiag | Out-Null
$Protos = [hashtable]::Synchronized(@{}); $Ajustes = @{ bloqueadas = @() }
$Fijos = [runspacefactory]::CreateRunspacePool(1, 4); $Fijos.Open(); $Hilos = [hashtable]::Synchronized(@{ parar = $false })
# 1) registro: seguridad.log viejo + eventos nuevos
"2026-11-30T10:00:00`tPetición rechazada: prueba vieja" | Set-Content (Join-Path $DirLog 'seguridad.log')
Cargar-Registro
Evento 'info' "uno"; Evento 'error' "dos con`ttab"; Evento 'aviso' 'tres'
$r = Lista-Registro '' '' 0 500; "REG total=$($r.total) primero=$($r.primero) primero-msg=$($r.lista[0].msg) ultimo=$($r.lista[-1].tipo)"
$r = Lista-Registro 'error' '' 0 500; "REG error=$($r.total) msg=$($r.lista[0].msg)"
$r = Lista-Registro '' 'TRES' 0 500; "REG busca=$($r.total)"
$RegHist.Clear(); Cargar-Registro; "REG recarga total=$((Lista-Registro '' '' 0 500).total) (seguridad.log no se repite)"
$r = Lista-Registro '' '' 1 1; "REG pagina desde=1 n=1: $($r.lista[0].msg)"
# 2) consumo por app y servidor
$script:paso = 0
function Clash($m,$r) {
  $script:paso++
  if ($script:paso -eq 1) { return '{"downloadTotal":1000,"uploadTotal":200,"connections":[{"id":"a","metadata":{"network":"tcp","destinationIP":"1.2.3.4","destinationPort":"443","host":"www.youtube.com","processPath":"C:\\x\\chrome.exe"},"upload":100,"download":800,"start":"2026-12-01T10:00:00Z"}]}' }
  return '{"downloadTotal":9000,"uploadTotal":900,"connections":[{"id":"a","metadata":{"network":"tcp","destinationIP":"1.2.3.4","destinationPort":"443","host":"www.youtube.com","processPath":"C:\\x\\chrome.exe"},"upload":300,"download":3800,"start":"2026-12-01T10:00:00Z"},{"id":"b","metadata":{"network":"tcp","destinationIP":"1.2.3.4","destinationPort":"443","host":"www.youtube.com","processPath":"C:\\x\\brave.exe"},"upload":50,"download":2000,"start":"2026-12-01T10:00:01Z"},{"id":"c","metadata":{"network":"udp","destinationIP":"5.6.7.8","destinationPort":"3333","host":"pool.minexmr.com","processPath":"C:\\Users\\x\\AppData\\Local\\Temp\\m.exe"},"upload":10,"download":10,"start":"2026-12-01T10:00:01Z"}]}'
}
Medir; Start-Sleep -Milliseconds 200; Medir
"AH: " + ((@($Datos.dia.ah.Keys) | Sort-Object | % { "$_=" + ($Datos.dia.ah[$_].d) + "/" + (@($Datos.dia.ah[$_].pt) -join ',') }) -join ' | ')
$t = Lista-Hosts 'hoy' ''; "HOSTS todas: " + (($t.lista | % { "$($_.host) d=$($_.d) n=$($_.n) pt=$(@($_.puertos) -join ',') apps=$(@($_.apps) -join ',')" }) -join ' | ')
$t = Lista-Hosts 'hoy' 'brave.exe'; "HOSTS brave: " + (($t.lista | % { "$($_.host) d=$($_.d) n=$($_.n)" }) -join ' | ') + " aprox=$($t.aproximado)"
Guardar-Dia; $Datos.dia = $null; Asegurar-Dia; "AH tras recargar: $($Datos.dia.ah.Count)"
$acum = Acum-Vacio; Agregar-Dia $acum $Datos.dia; Recortar $acum; "AH acumulado: $($acum.ah.Count)"
# 3) exposición con UDP de salida
function Ejecutar($exe, $a, $ms) { if ($exe -match 'netsh') { return @{ codigo = 0; texto = "Protocolo udp Rango de puertos dinámicos`n---------------------------------`nPuerto de inicio    : 49152`nNúmero de puertos   : 16384" } }
  return @{ codigo = 0; texto = "  TCP    0.0.0.0:445    0.0.0.0:0    LISTENING    4`n  TCP    172.19.0.1:7000    0.0.0.0:0    LISTENING    $PID`n  UDP    0.0.0.0:51234    *:*        $PID`n  UDP    0.0.0.0:51235    *:*        $PID`n  UDP    0.0.0.0:5353    *:*        $PID`n  TCP    0.0.0.0:8080    0.0.0.0:0    LISTENING    $PID" } }
function Get-NetFirewallProfile { @() }
$x = Expuesto; "EXP abiertos=" + (($x.abiertos | % { "$($_.proto)$($_.puerto):$($_.nivel)" }) -join ',') + " salida=" + (($x.salida | % { "$($_.programa)=$($_.n)" }) -join ',') + " tunel=$($x.internosTunel) rango=$($x.rango)"
# 4) revisión de seguridad con listas locales
$dl = Join-Path $DirDatos 'listas'; New-Item -ItemType Directory -Force $dl | Out-Null
"# feodo`n1.2.3.4`n" | Set-Content (Join-Path $dl 'feodo.txt'); "# tf`n0.0.0.0 malo.example`n127.0.0.1 localhost" | Set-Content (Join-Path $dl "urlhaus-filter.txt"); "otro.example`nsegundo.example" | Set-Content (Join-Path $dl "cert-pl.txt")
"# Title: Phishing`n0.0.0.0 login-banco.phish.example" | Set-Content (Join-Path $dl 'phishing-filter.txt'); "198.51.100.141`n198.51.100.252" | Set-Content (Join-Path $dl 'ipsum-3.txt')
'{"cidr":"1.10.16.0/20","sblid":"SBL256894","rir":"apnic"}' + "`n" + '{"cidr":"203.0.113.0/24","sblid":"SBL1","rir":"x"}' | Set-Content (Join-Path $dl 'spamhaus-drop.txt')
$Revision = [hashtable]::Synchronized(@{ resultado = $null })
$progs = @(@{ app = 'chrome.exe'; ruta = '/bin/ls'; bytes = 5MB }, @{ app = 'm.exe'; ruta = 'C:\Users\x\AppData\Local\Temp\m.exe'; bytes = 1 })
& $RevisorSeguridad $Revision $Hilos $progs @('www.youtube.com', 'cdn.malo.example', 'pool.minexmr.com', 'a.login-banco.phish.example') @('1.2.3.4', '9.9.9.9', '198.51.100.141', '1.10.20.7', '1.10.32.1', '203.0.113.200') @('m.exe|5.6.7.8|3333|udp|pool.minexmr.com', 'chrome.exe|1.2.3.4|443|tls|www.youtube.com') $dl (Join-Path $DirDiag 'revision-seguridad.json') 'prueba'
$rr = $Revision.resultado
"REV listas=" + (($rr.listas | % { "$($_.entradas)" }) -join ',') + " destinos=" + (($rr.destinos | % { "$($_.destino)<$($_.lista.Substring(0,8))>" }) -join ',') + " senales=" + (($rr.senales | % { "$($_.app):$($_.motivo.Substring(0,10))" }) -join ',') + " programas=" + (($rr.programas | % { "$($_.app):$($_.firma):$($_.nivel)" }) -join ',')
"REV resumen: $($rr.resumen) | archivo: $(Test-Path (Join-Path $DirDiag 'revision-seguridad.json'))"
