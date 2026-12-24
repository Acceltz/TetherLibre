# TetherLibre · módulo Versión: consulta las versiones publicadas en GitHub ($RepoGitHub) una vez al día (o al pulsar «Buscar
# ahora») y, si hay una más nueva y el usuario lo pide, la baja, la comprueba y la deja lista para el mismo cuadro de
# confirmación de las demás actualizaciones. No envía nada del PC: solo pide una página pública. Nada se instala sin un «Sí».
function Orden-Version([string]$t) {
    # «10w», «10aa» o «10s-b» como texto que se puede comparar; vacío si no es una versión de TetherLibre.
    if ($t -cnotmatch '^(\d{1,4})([a-z]{1,2})(?:-([a-z]))?\z') { return '' }
    return ('{0:0000}{1}{2,-2}{3,-1}' -f [int]$Matches[1], $Matches[2].Length, $Matches[2], [string]$Matches[3])
}
function Version-MasNueva([string]$t) { $o = Orden-Version $t; return ($o -and [string]::CompareOrdinal($o, (Orden-Version $RevServidor)) -gt 0) }
function Traer-Bytes([string]$url, [long]$tope, [int]$plazo) {
    $q = [Net.HttpWebRequest]::Create($url); $q.Timeout = 30000; $q.ReadWriteTimeout = 30000; $q.UserAgent = 'TetherLibre'; $q.Accept = '*/*'
    $hasta = [DateTime]::UtcNow.AddSeconds($plazo)
    $rp = $q.GetResponse()
    try {
        if ($rp.ResponseUri.Scheme -ne 'https' -and $rp.ResponseUri.Host -ne '127.0.0.1') { throw 'GitHub respondió desde una dirección sin cifrar.' }
        $st = $rp.GetResponseStream(); $ms = New-Object IO.MemoryStream; $buf = New-Object byte[] 65536
        while (($n = $st.Read($buf, 0, $buf.Length)) -gt 0) {
            $ms.Write($buf, 0, $n)
            if ($ms.Length -gt $tope) { $q.Abort(); throw 'La respuesta es demasiado grande.' }
            if ([DateTime]::UtcNow -gt $hasta) { $q.Abort(); throw 'La descarga tardó demasiado.' }
        }
        return , $ms.ToArray()
    } finally { $rp.Close() }
}
function Consultar-Version {
    # Hilo: deja en $Novedad.x la última versión publicada.
    param($Novedad, [string]$Defs, [string]$repo, [string]$api)
    . ([scriptblock]::Create($Defs))
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
        try { $b = Traer-Bytes "$api/repos/$repo/releases/latest" 1MB 60 }
        catch { $w = $_.Exception; while ($w -and $w -isnot [Net.WebException]) { $w = $w.InnerException }; if ($w -and $w.Response -and [int]$w.Response.StatusCode -eq 404) { $Novedad.x = $null; $Novedad.error = ''; $Novedad.estado = 'sin versiones'; return }; throw }
        $j = [Text.Encoding]::UTF8.GetString($b) | ConvertFrom-Json
        $tag = [string]$j.tag_name; if (-not (Orden-Version $tag)) { throw "GitHub trae una versión con un nombre que no se reconoce." }
        $a = @(@($j.assets) | Where-Object { $_ -and $_.name -ceq "TetherLibre-$tag.zip" })[0]
        if (-not $a) { throw "La versión $tag no trae su archivo TetherLibre-$tag.zip." }
        # Solo el archivo de este repositorio, y con la huella que calcula GitHub al subirlo.
        if (-not ([string]$a.browser_download_url).StartsWith("https://github.com/$repo/releases/download/$tag/", [StringComparison]::Ordinal) -or [string]$a.digest -notmatch '^sha256:([0-9a-f]{64})\z') { throw "El archivo de la versión $tag no se puede comprobar." }
        $Novedad.x = @{ tag = $tag; url = [string]$a.browser_download_url; sha = $Matches[1]; bytes = [long]$a.size }; $Novedad.error = ''; $Novedad.estado = 'consultada'
    } catch { $x = $_.Exception; while ($x.InnerException) { $x = $x.InnerException }; $Novedad.error = "No se pudo consultar GitHub: $($x.Message)"; $Novedad.estado = 'error' }
}
function Descargar-Version {
    # Hilo: baja el .zip, comprueba su SHA-256, que solo traiga archivos permitidos y que cada uno sea el de su manifiesto. Todo se
    # revisa en memoria antes de escribir; el manifiesto va de último.
    param($Novedad, [string]$Defs, $x, [string]$dir, [string]$permitida, [string]$manifiesto)
    . ([scriptblock]::Create($Defs))
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
        Add-Type -AssemblyName System.IO.Compression
        $b = Traer-Bytes $x.url 64MB 900
        $sha = [Security.Cryptography.SHA256]::Create(); $md5 = [Security.Cryptography.MD5]::Create()
        if ([BitConverter]::ToString($sha.ComputeHash($b)).Replace('-', '').ToLower() -ne $x.sha) { throw 'lo que llegó no es el archivo publicado (su huella no coincide).' }
        $arch = @{}; $total = 0L
        $zip = New-Object IO.Compression.ZipArchive((New-Object IO.MemoryStream(, $b)), [IO.Compression.ZipArchiveMode]::Read)
        foreach ($e in $zip.Entries) {
            $k = $e.FullName.Replace('/', '\'); if ($k.EndsWith('\')) { continue }
            if (($k -cne $manifiesto -and $k -cnotmatch $permitida) -or $arch.ContainsKey($k)) { throw 'el archivo trae algo no permitido.' }
            $st = $e.Open(); $ms = New-Object IO.MemoryStream; $buf = New-Object byte[] 65536
            try { while (($n = $st.Read($buf, 0, $buf.Length)) -gt 0) { $ms.Write($buf, 0, $n); $total += $n; if ($total -gt 128MB) { throw 'el archivo es demasiado grande.' } } } finally { $st.Dispose() }
            $arch[$k] = $ms.ToArray()
        }
        if (-not $arch.ContainsKey($manifiesto)) { throw 'no trae su manifiesto.' }
        $m = ([Text.Encoding]::UTF8.GetString($arch[$manifiesto]).TrimStart([char]0xFEFF) | ConvertFrom-Json).archivos
        $pide = @($m.PSObject.Properties | Where-Object { $_.MemberType -eq 'NoteProperty' })
        foreach ($p in $pide) { if (-not $arch.ContainsKey($p.Name) -or [BitConverter]::ToString($md5.ComputeHash([byte[]]$arch[$p.Name])).Replace('-', '') -ne [string]$p.Value) { throw "$($p.Name) no es el que pide el manifiesto." } }
        if ($pide.Count -ne $arch.Count - 1) { throw 'trae archivos que su manifiesto no lista.' }
        foreach ($k in @('TetherLibre.exe', 'scripts\servidor.ps1')) { if (-not $arch.ContainsKey($k)) { throw "falta $k." } }
        if (-not [Text.Encoding]::UTF8.GetString($arch['scripts\servidor.ps1']).Contains("`$RevServidor = '$($x.tag)'")) { throw "el motor que trae no es de la versión $($x.tag)." }
        if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction Stop }
        foreach ($k in @(@($arch.Keys | Where-Object { $_ -cne $manifiesto }) + @($manifiesto))) {
            $f = Join-Path $dir ($k.Replace('\', [string][IO.Path]::DirectorySeparatorChar)); [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($f)); [IO.File]::WriteAllBytes($f, $arch[$k])
        }
        $Novedad.error = ''; $Novedad.estado = 'bajada'
    } catch { $y = $_.Exception; while ($y.InnerException) { $y = $y.InnerException }; $Novedad.error = "No se pudo bajar la versión $($x.tag): $($y.Message)"; $Novedad.estado = 'error' }
}
function Avanzar-Version {
    if ($Novedad.hilo) {
        if (-not $Novedad.hilo.asinc.IsCompleted) { return }
        Liberar-Hilo $Novedad.hilo; $Novedad.hilo = $null; $Novedad.t = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss')
        if ($Novedad.estado -in @('buscando', 'bajando')) { $Novedad.estado = 'error'; $Novedad.error = 'La consulta a GitHub se interrumpió.' }
        if ($Novedad.estado -eq 'bajada') {
            Evento 'info' "Se bajó la versión $($Novedad.x.tag) de GitHub y se comprobó"
            $E.revArchivos = [datetime]::MinValue; $err = Pedir-Actualizacion; if ($err) { $Novedad.error = $err }
        } elseif ($Novedad.error) { $Novedad.prox = (Get-Date).AddHours(6); Evento 'aviso' $Novedad.error }
        return
    }
    if (-not $Ajustes.buscarVersion -or (Get-Date) -lt $Novedad.prox) { return }
    # La primera consulta, un minuto después de abrir: antes la red puede no estar lista.
    if ($Novedad.prox -eq [datetime]::MinValue) { $Novedad.prox = (Get-Date).AddMinutes(1); return }
    Buscar-Version
}
function Buscar-Version {
    if ($Novedad.hilo) { return }
    $Novedad.prox = (Get-Date).AddHours(24); $Novedad.estado = 'buscando'; $Novedad.error = ''
    $Novedad.hilo = Iniciar-Hilo ${function:Consultar-Version} @($Novedad, (Defs @('Traer-Bytes', 'Orden-Version')), $RepoGitHub, 'https://api.github.com')
}
function Estado-Novedad {
    $x = $Novedad.x
    return [ordered]@{ actual = $RevServidor; nueva = $(if ($x -and (Version-MasNueva $x.tag)) { $x.tag } else { '' }); bytes = $(if ($x) { $x.bytes } else { 0 }); estado = [string]$Novedad.estado
        error = [string]$Novedad.error; t = [string]$Novedad.t; puede = ($Seg.carpeta -eq 'blindada'); pagina = "github.com/$RepoGitHub/releases" }
}

Registrar-Modulo @{
    rutas = @{
        'POST /api/novedad' = { param($ctx, $q, $cuerpo)
            if ($Novedad.hilo) { Json $ctx @{ error = 'Ya se está consultando o bajando una versión.' } 400; return }
            if ([string]$cuerpo.accion -eq 'buscar') { Buscar-Version; Json $ctx @{ ok = $true }; return }
            if ([string]$cuerpo.accion -ne 'instalar') { Json $ctx @{ error = 'Acción no válida.' } 400; return }
            if (-not $Novedad.x -or -not (Version-MasNueva $Novedad.x.tag)) { Json $ctx @{ error = 'No hay una versión más nueva que la instalada.' } 400; return }
            if ($Seg.carpeta -ne 'blindada') { Json $ctx @{ error = "La carpeta del programa no está blindada: baja la versión a mano desde github.com/$RepoGitHub/releases." } 400; return }
            $Novedad.estado = 'bajando'; $Novedad.error = ''
            $Novedad.hilo = Iniciar-Hilo ${function:Descargar-Version} @($Novedad, (Defs @('Traer-Bytes')), $Novedad.x, $DirVersion, $RutaActualizable, $ArchManifiesto)
            Json $ctx @{ ok = $true }
        }
    }
    tareas = @(@{ cada = 1; hacer = { Avanzar-Version } })
    estado = { [ordered]@{ novedad = (Estado-Novedad) } }
    diagnostico = { [ordered]@{ novedad = (Estado-Novedad) } }
    # Lo bajado que ya no es más nuevo que lo instalado (se actualizó por otra vía) no se ofrece.
    iniciar = {
        $f = Join-Path $DirVersion 'scripts\servidor.ps1'
        if (Test-Path -LiteralPath $f) { $v = if ([IO.File]::ReadAllText($f) -match "\`$RevServidor = '([^']+)'") { $Matches[1] } else { '' }; if (-not (Version-MasNueva $v)) { Quitar-VersionBajada } }
    }
}
