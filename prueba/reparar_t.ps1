# Paso 4 de reparar-tetherlibre.ps1 (instalar desde «actualizacion»): sin manifiesto, manifiesto inservible, bueno, con un archivo que no coincide.
$src = Get-Content /home/claude/kit/TetherLibre/reparar/reparar-tetherlibre.ps1 -Raw
$i = $src.IndexOf("'4. Instalando la versión nueva'"); $f = $src.IndexOf("'5. Abriendo TetherLibre'")
$paso4 = [scriptblock]::Create($src.Substring($i, $f - $i))
$app = '/tmp/reparT'
$script:fallas = 0
function Ver([string]$caso, $ok, $det = '') { if ($ok) { "OK    $caso" } else { $script:fallas++; "FALLA $caso`n$det" } }
function Md5([string]$t) { $h = [Security.Cryptography.MD5]::Create(); ([BitConverter]::ToString($h.ComputeHash([Text.Encoding]::UTF8.GetBytes($t)))).Replace('-', '').ToLower() }
function Poner([string]$rel, [string]$t) { $p = Join-Path $app $rel.Replace('\', '/'); New-Item -ItemType Directory -Force (Split-Path $p) | Out-Null; [IO.File]::WriteAllText($p, $t) }
function Leer([string]$rel) { $p = Join-Path $app $rel.Replace('\', '/'); if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllText($p) } else { '<no está>' } }
function Correr { (& $paso4 2>&1 | Out-String) }
function Limpiar { Remove-Item -Recurse -Force $app -ErrorAction SilentlyContinue; foreach ($x in @('TetherLibre.exe', 'LEEME.txt', 'scripts\servidor.ps1', 'ui\index.html', 'ui\app.js', 'ui\app.css')) { Poner $x 'viejo'; Poner "actualizacion\$x" "nuevo $x" } }

Limpiar; $o = Correr
Ver 'sin manifiesto instala los seis' ((Leer 'ui\app.js') -eq 'nuevo ui\app.js' -and (Leer 'TetherLibre.exe') -eq 'nuevo TetherLibre.exe' -and $o -notlike '*falta*') $o

foreach ($j in @('{}', '{"archivos":null}', '{"archivos":[]}', '{"archivos":{}}', '"x"', '[1,2]', '{"archivos":"x"}', '{"archivos":[{"LEEME.txt":"a"}]}', '{"archivos":{"..\\..\\x.ps1":"0123456789abcdef0123456789abcdef"}}', '{ roto')) {
    Limpiar; Poner 'actualizacion\manifiesto.json' $j; $o = Correr
    Ver "manifiesto inservible $j → lo de siempre" ($o -like '*dañado: se instala lo de siempre*' -and (Leer 'ui\app.css') -eq 'nuevo ui\app.css' -and (Leer 'manifiesto.json') -eq '<no está>') $o
}

Limpiar; Poner 'actualizacion\ui\vistas\juegos.js' 'vista'; Remove-Item (Join-Path $app 'actualizacion/LEEME.txt'); Poner 'LEEME.txt' 'igual'
$man = '{"archivos":{"LEEME.txt":"' + (Md5 'igual') + '","ui\\app.js":"' + (Md5 'nuevo ui\app.js') + '","ui\\vistas\\juegos.js":"' + (Md5 'vista') + '"}}'
Poner 'actualizacion\manifiesto.json' $man; $o = Correr
Ver 'manifiesto bueno: subcarpeta nueva, lo instalado se respeta y el manifiesto al final' ((Leer 'ui\vistas\juegos.js') -eq 'vista' -and (Leer 'ui\app.js') -eq 'nuevo ui\app.js' -and $o -like '*LEEME.txt ya estaba instalado*' -and (Leer 'manifiesto.json') -eq $man -and (Leer 'ui\app.css') -eq 'viejo') $o

Limpiar; Poner 'actualizacion\ui\vistas\juegos.js' 'a medio copiar'
Poner 'actualizacion\manifiesto.json' ('{"archivos":{"ui\\app.js":"' + (Md5 'nuevo ui\app.js') + '","ui\\vistas\\juegos.js":"' + (Md5 'vista') + '","ui\\vistas\\redes.js":"' + (Md5 'r') + '"}}'); $o = Correr
Ver 'archivo distinto o faltante: no se instala él ni el manifiesto' ((Leer 'ui\vistas\juegos.js') -eq '<no está>' -and $o -like '*NO es el que pide*' -and $o -like '*falta ui\vistas\redes.js*' -and (Leer 'manifiesto.json') -eq '<no está>' -and (Leer 'ui\app.js') -eq 'nuevo ui\app.js') $o

Limpiar; Poner 'actualizacion\manifiesto.json' ('{"archivos":{"ui\\app.js":"' + (Md5 'nuevo ui\app.js') + '","UI\\X.JS":"' + (Md5 'x') + '"}}'); $o = Correr
Ver 'ruta con mayúsculas se omite y se avisa' ($o -like '*rutas no permitidas: se omiten*' -and (Leer 'ui\app.js') -eq 'nuevo ui\app.js') $o
''
"FALLAS: $script:fallas"
