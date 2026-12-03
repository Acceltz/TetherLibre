# Medidor de dos redes contra una API de sing-box simulada (prueba/clash_falso.py): el celular responde 45 ms y el Wi-Fi falla.
param([int]$puertoApi)
$src = Get-Content /home/claude/kit/TetherLibre/scripts/servidor.ps1 -Raw
. ([scriptblock]::Create([Management.Automation.Language.Parser]::ParseFile('/home/claude/kit/TetherLibre/scripts/modulos/prioridad.ps1', [ref]$null, [ref]$null).Find({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Medidor-Redes' }, $true).Extent.Text)); $MedidorRedes = ${function:Medidor-Redes}
$Red2 = [hashtable]::Synchronized(@{ iface = 'Wi-Fi'; medir = $true
    muestras = [hashtable]::Synchronized(@{ celular = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); wifi = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)) }) })
$Hilos = [hashtable]::Synchronized(@{ parar = $false })
$j = Start-ThreadJob -ScriptBlock $MedidorRedes -ArgumentList $Red2, $Hilos, $puertoApi, 'secreto'
Start-Sleep -Seconds 7; $Red2.medir = $false; [void](Wait-Job $j -Timeout 8)
"estado del hilo al apagarlo: $($j.State)"
"celular: $(($Red2.muestras.celular | % { $_.v }) -join ',') | wifi: $(($Red2.muestras.wifi | % { $_.v }) -join ',')"
$sep = @($Red2.muestras.celular); if ($sep.Count -ge 2) { "cada: $([math]::Round(($sep[-1].t - $sep[0].t).TotalSeconds / ($sep.Count - 1), 1)) s" }
