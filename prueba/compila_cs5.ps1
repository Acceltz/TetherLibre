# El regulador debe compilar con C# 5, que es el que usa PowerShell 5.1 en Windows.
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
$i = $src.IndexOf("`$CodigoPuente = @'"); $f = $src.IndexOf("'@", $i)
$codigo = $src.Substring($i + 18, $f - $i - 18)
Add-Type -TypeDefinition $codigo -Language CSharp -CompilerOptions '-langversion:5' -ErrorAction Stop
"compila con C# 5: " + [bool]('TetherLibre.Puente' -as [type])
