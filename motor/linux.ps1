# Treehouse en Linux: lo que en jugar.ps1 depende de Windows (Java, procesos, teclado, memoria,
# portapapeles, la clave guardada) vuelto a escribir para Linux. Lo carga puente.ps1 al final, solo
# cuando no es Windows: las funciones de aca pisan a las de jugar.ps1 con el mismo nombre. En
# Windows este archivo no se toca ni se lee.
#
# Corre con PowerShell 7 (pwsh), el que viene adentro del paquete de Treehouse.

# ------------------------------------------------------------- entorno ---
# Treehouse ya deja APPDATA, LOCALAPPDATA y USERPROFILE; esto es por si se corre a mano.
if (-not $env:USERPROFILE) { $env:USERPROFILE = $env:HOME }
if (-not $env:APPDATA) {
    $env:APPDATA = if ($env:XDG_DATA_HOME) { $env:XDG_DATA_HOME } else { Join-Path $env:HOME '.local/share' }
}
if (-not $env:LOCALAPPDATA) { $env:LOCALAPPDATA = $env:APPDATA }
# /tmp es de todos los usuarios: los archivos de paso van a una carpeta propia.
if (-not $env:TEMP) {
    $cache = if ($env:XDG_CACHE_HOME) { $env:XDG_CACHE_HOME } else { Join-Path $env:HOME '.cache' }
    $env:TEMP = Join-Path $cache 'treehouse'
}
if (-not (Test-Path -LiteralPath $env:TEMP)) {
    New-Item -ItemType Directory -Path $env:TEMP -Force | Out-Null
    try { & chmod 700 $env:TEMP 2>$null } catch { }
}
if (-not $env:TMP) { $env:TMP = $env:TEMP }

$script:PwshLinux = (Get-Process -Id $PID).Path

# El arreglador se llama con "& powershell.exe ...": en Linux es el mismo pwsh que esta corriendo.
function powershell.exe {
    & $script:PwshLinux @args
}

# ------------------------------------------------------------ procesos ---
function Get-ProcesosJavaLinux {
    <#  Los Java que estan corriendo, con su linea de comandos (lo que en Windows da Win32_Process). #>
    $lista = New-Object System.Collections.Generic.List[object]
    foreach ($d in [System.IO.Directory]::GetDirectories('/proc')) {
        $n = [System.IO.Path]::GetFileName($d)
        if ($n -notmatch '^\d+$') { continue }
        try {
            $crudo = [System.IO.File]::ReadAllText("$d/cmdline")
            if (-not $crudo) { continue }
            $partes = $crudo.TrimEnd([char]0).Split([char]0)
            if ([System.IO.Path]::GetFileName($partes[0]) -notmatch '^javaw?$') { continue }
            $lista.Add([pscustomobject]@{ ProcessId = [int]$n; CommandLine = ($partes -join ' ') })
        } catch { }
    }
    $lista.ToArray()
}

function Get-HijosLinux {
    <#  Los procesos hijos (y nietos) de uno. #>
    param([Parameter(Mandatory = $true)][int]$Id)
    $todos = @()
    try {
        $hijos = @(& ps -o pid= --ppid $Id 2>$null | ForEach-Object { "$_".Trim() } | Where-Object { $_ -match '^\d+$' })
        foreach ($h in $hijos) { $todos += [int]$h; $todos += @(Get-HijosLinux -Id ([int]$h)) }
    } catch { }
    $todos
}

function Matar-ArbolProceso {
    <#  Igual que taskkill /T /F: el proceso y todos sus hijos. Nunca tira error. #>
    param([Parameter(Mandatory = $true)][int]$Id)
    try {
        $ids = @(Get-HijosLinux -Id $Id) + @($Id)
        foreach ($i in $ids) { Stop-Process -Id $i -Force -ErrorAction SilentlyContinue }
    } catch { }
}

function Buscar-JuegoAbierto {
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego)
    try {
        @(Get-ProcesosJavaLinux | Where-Object { $_.CommandLine -and $_.CommandLine.IndexOf($CarpetaJuego, [System.StringComparison]::Ordinal) -ge 0 })
    } catch { @() }
}

function Cerrar-CrashAssistant {
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego)
    try {
        $c = $CarpetaJuego.TrimEnd('/') + '/'
        Get-ProcesosJavaLinux |
            Where-Object { $_.CommandLine -and $_.CommandLine.Contains('crash_assistant') -and $_.CommandLine.Contains($c) } |
            ForEach-Object { Matar-ArbolProceso -Id ([int]$_.ProcessId) }
    } catch { }
}

# ---------------------------------------------------------------- java ---
function Obtener-JavaSinConsola {
    param([Parameter(Mandatory = $true)][string]$JavaExe)
    return $JavaExe
}

function Test-JavaConVentanas {
    <#  Los Java "headless" de las distros no traen la parte grafica (libawt_xawt): varios mods la
        usan y el juego se cae. Esos no sirven. #>
    param([Parameter(Mandatory = $true)][string]$RutaJava)
    try {
        $real = (Get-Item -LiteralPath $RutaJava -ErrorAction Stop)
        $destino = $real.FullName
        $enlace = & readlink -f $destino 2>$null
        if ($enlace) { $destino = [string]$enlace }
        $casa = Split-Path -Parent (Split-Path -Parent $destino)
        return (Test-Path -LiteralPath (Join-Path $casa 'lib/libawt_xawt.so'))
    } catch { return $false }
}

function Buscar-Java {
    <#  En Linux se usa el Java de la compu solo si es JUSTO la version que pide el pack (los mas
        nuevos de las distros suelen romper los Forge viejos) y trae la parte grafica. Si no hay,
        Conseguir-Java baja uno propio a la carpeta del juego. #>
    param([Parameter(Mandatory = $true)][int]$Minimo)
    $candidatos = New-Object System.Collections.Generic.List[string]
    if ($env:JAVA_HOME) { $candidatos.Add((Join-Path $env:JAVA_HOME 'bin/java')) }
    $patrones = @(
        '/usr/lib/jvm/*/bin/java',
        '/usr/lib64/jvm/*/bin/java',
        '/usr/java/*/bin/java',
        '/opt/java/*/bin/java',
        '/opt/jdk*/bin/java',
        (Join-Path $env:HOME '.sdkman/candidates/java/*/bin/java'),
        (Join-Path $env:HOME '.jdks/*/bin/java')
    )
    foreach ($patron in $patrones) {
        try { Get-Item -Path $patron -ErrorAction SilentlyContinue | ForEach-Object { $candidatos.Add($_.FullName) } } catch { }
    }
    try {
        $delPath = Get-Command java -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($delPath) { $candidatos.Add($delPath.Source) }
    } catch { }

    foreach ($ruta in ($candidatos | Select-Object -Unique)) {
        if (-not (Test-Path -LiteralPath $ruta)) { continue }
        if (-not (Test-JavaConVentanas -RutaJava $ruta)) { continue }
        $version = Obtener-VersionJava -RutaJava $ruta
        if ($version -and $version -eq $Minimo) { return $ruta }
    }
    $null
}

function Conseguir-Java {
    <#  Baja un JRE de Adoptium/Temurin para Linux (con hash verificado) y lo deja DENTRO de la
        carpeta del juego. No toca el Java del sistema ni pide contrasena de administrador. #>
    param(
        [Parameter(Mandatory = $true)][int]$Minimo,
        [Parameter(Mandatory = $true)][string]$CarpetaJuego
    )
    $carpetaJre = Join-Path $CarpetaJuego 'jre'
    $buscar = {
        Get-ChildItem -Path $carpetaJre -Filter 'java' -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Directory.Name -eq 'bin' } | Select-Object -First 1
    }
    $yaHabia = & $buscar
    if ($yaHabia) {
        $version = Obtener-VersionJava -RutaJava $yaHabia.FullName
        if ($version -and $version -ge $Minimo) { return $yaHabia.FullName }
    }

    Info "No encontré un Java $Minimo que sirva en esta compu. Bajando uno propio (no toca el Java del sistema)..."
    $arq = 'x64'
    try { if ("$(& uname -m)" -match 'aarch64|arm64') { $arq = 'aarch64' } } catch { }
    $url = "https://api.adoptium.net/v3/assets/feature_releases/$Minimo/ga?architecture=$arq&heap_size=normal&image_type=jre&jvm_impl=hotspot&os=linux&page=0&page_size=1&project=jdk&sort_method=DEFAULT&sort_order=DESC&vendor=eclipse"
    $datos = $null
    try {
        $datos = @(Invoke-ApiJson -Url $url)
    } catch {
        throw "No pude consultar los servidores de Java (Adoptium) para bajar Java $Minimo. Fijate tu conexión a internet y probá de nuevo. $($_.Exception.Message)"
    }
    if (-not $datos -or $datos.Count -eq 0) {
        throw "Adoptium no tiene un Java $Minimo para Linux en este momento. Avisale al dueño del servidor."
    }
    $paquete = $datos[0].binaries[0].package
    $tgz = Join-Path $CarpetaJuego '_java_descarga.tar.gz'
    Get-ArchivoHttp -Url $paquete.link -Destino $tgz -Hash $paquete.checksum -Algoritmo 'SHA256' -Tamano $paquete.size
    Ok 'Java bajado. Descomprimiendo...'

    if (Test-Path -LiteralPath $carpetaJre) { Remove-Item -LiteralPath $carpetaJre -Recurse -Force }
    New-Item -ItemType Directory -Path $carpetaJre -Force | Out-Null
    & tar -xzf $tgz -C $carpetaJre 2>$null
    $codigo = $LASTEXITCODE
    Remove-Item -LiteralPath $tgz -Force -ErrorAction SilentlyContinue
    if ($codigo -ne 0) { throw 'Bajé Java pero no lo pude descomprimir (hace falta el programa tar). Probá de nuevo.' }

    $javaExe = & $buscar
    if (-not $javaExe) { throw 'Bajé Java pero no encuentro el programa java adentro. Probá de nuevo, o avisale al dueño del servidor.' }
    try { & chmod +x $javaExe.FullName 2>$null } catch { }
    Ok "Java $Minimo listo."
    $javaExe.FullName
}

# ------------------------------------------------- librerias del juego ---
function Test-ReglaSistemaWindows {
    <#  El mismo de jugar.ps1, pero las reglas se evaluan contra Linux: asi entran las librerias
        nativas de Linux (LWJGL) y quedan afuera las de Windows y Mac. #>
    param($Rules)
    if (-not $Rules) { return $true }
    $permitido = $false
    foreach ($regla in $Rules) {
        $coincide = $true
        if ($regla.PSObject.Properties['os']) {
            if ($regla.os.PSObject.Properties['name'] -and $regla.os.name -ne 'linux') { $coincide = $false }
        }
        if ($regla.PSObject.Properties['features']) { $coincide = $false }
        if ($coincide) { $permitido = ($regla.action -eq 'allow') }
    }
    $permitido
}

# ---------------------------------------------------------- el servidor ---
function Resolver-DestinoMinecraft {
    <#  Igual que en Windows; el registro SRV se busca con "dig" o "host" si estan. #>
    param([Parameter(Mandatory = $true)][string]$Direccion)
    if ($Direccion -match '^(.+):(\d+)$') { return @{ Host = $Matches[1]; Puerto = [int]$Matches[2] } }
    try {
        $lineas = @()
        if (Get-Command dig -CommandType Application -ErrorAction SilentlyContinue) {
            $lineas = @(& dig +short +time=3 +tries=1 SRV "_minecraft._tcp.$Direccion" 2>$null)
        } elseif (Get-Command host -CommandType Application -ErrorAction SilentlyContinue) {
            $lineas = @(& host -W 3 -t SRV "_minecraft._tcp.$Direccion" 2>$null)
        }
        foreach ($l in $lineas) {
            if ("$l" -match '(\d+)\s+(\d+)\s+(\d+)\s+(\S+?)\.?\s*$') { return @{ Host = [string]$Matches[4]; Puerto = [int]$Matches[3] } }
        }
    } catch { }
    @{ Host = $Direccion; Puerto = 25565 }
}

# ------------------------------------------------- escribir en el juego ---
function Enviar-ComandoAlJuego {
    <#  Escribe un comando en el chat del juego (T, el texto, ENTER) con xdotool. $true si pudo.
        Nunca deja la clave en el registro ni en la lista de procesos (va por un archivo de paso
        que solo lee este usuario y se borra enseguida). #>
    param([Parameter(Mandatory = $true)]$Proceso, [Parameter(Mandatory = $true)][string]$Comando)
    $paso = ''
    try {
        if (-not (Get-Command xdotool -CommandType Application -ErrorAction SilentlyContinue)) {
            if (-not $script:AvisoXdotool) { $script:AvisoXdotool = $true; Escribir-Log 'Falta xdotool: no puedo escribir en el juego por vos.' }
            return $false
        }
        if (-not $env:DISPLAY) { return $false }
        $ventana = ''
        foreach ($id in (@([int]$Proceso.Id) + @(Get-HijosLinux -Id ([int]$Proceso.Id)))) {
            $v = @(& xdotool search --onlyvisible --pid $id 2>$null | ForEach-Object { "$_".Trim() } | Where-Object { $_ -match '^\d+$' })
            if ($v.Count) { $ventana = [string]$v[$v.Count - 1]; break }
        }
        if (-not $ventana) { return $false }
        & xdotool windowactivate $ventana 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) {
            & xdotool windowfocus $ventana 2>$null | Out-Null
            if ($LASTEXITCODE -ne 0) { return $false }
        }
        Start-Sleep -Milliseconds 600
        & xdotool key --clearmodifiers t 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) { return $false }
        Start-Sleep -Milliseconds 400
        $paso = Join-Path $env:TEMP ("tecla-" + [guid]::NewGuid().ToString('N'))
        [System.IO.File]::WriteAllText($paso, $Comando, (New-Object System.Text.UTF8Encoding($false)))
        try { & chmod 600 $paso 2>$null } catch { }
        & xdotool type --clearmodifiers --delay 25 --file $paso 2>$null | Out-Null
        $escribio = ($LASTEXITCODE -eq 0)
        Remove-Item -LiteralPath $paso -Force -ErrorAction SilentlyContinue
        $paso = ''
        if (-not $escribio) { return $false }
        Start-Sleep -Milliseconds 200
        & xdotool key --clearmodifiers Return 2>$null | Out-Null
        return ($LASTEXITCODE -eq 0)
    } catch {
        Escribir-Log "No pude escribir en el juego: $($_.Exception.Message)"
        return $false
    } finally {
        if ($paso) { Remove-Item -LiteralPath $paso -Force -ErrorAction SilentlyContinue }
    }
}
$script:AvisoXdotool = $false

# ------------------------------------------------- la clave del servidor ---
# En Windows la clave se guarda cifrada con la cuenta de Windows. En Linux no hay eso: se cifra
# con una llave propia de este usuario (un archivo que solo el puede leer).
function Get-LlaveLinux {
    $carpeta = Join-Path $env:APPDATA 'Treehouse'
    $ruta = Join-Path $carpeta '.llave'
    if (-not (Test-Path -LiteralPath $ruta)) {
        New-Item -ItemType Directory -Path $carpeta -Force | Out-Null
        $bytes = New-Object byte[] 32
        $azar = [System.Security.Cryptography.RandomNumberGenerator]::Create()
        try { $azar.GetBytes($bytes) } finally { $azar.Dispose() }
        [System.IO.File]::WriteAllBytes($ruta, $bytes)
        try { & chmod 600 $ruta 2>$null } catch { }
    }
    $leida = [System.IO.File]::ReadAllBytes($ruta)
    if ($leida.Length -ne 32) { throw 'La llave de las claves está dañada.' }
    , $leida
}

function Get-ClaveGuardada {
    param([string]$Nombre)
    try {
        $c = Leer-ConfigCruda
        if (-not $c -or -not $c.PSObject.Properties['claveProtegida'] -or -not $c.claveProtegida) { return '' }
        if ($c.PSObject.Properties['claveDe'] -and [string]$c.claveDe -ne $Nombre) { return '' }
        $seguro = ConvertTo-SecureString -String ([string]$c.claveProtegida) -Key (Get-LlaveLinux)
        return (New-Object System.Net.NetworkCredential('', $seguro)).Password
    } catch { '' }
}

function Guardar-ClaveLocal {
    param([string]$Nombre, [string]$Clave)
    try {
        $seguro = ConvertTo-SecureString -String $Clave -AsPlainText -Force
        Guardar-CampoConfig -Nombre 'claveProtegida' -Valor (ConvertFrom-SecureString -SecureString $seguro -Key (Get-LlaveLinux))
        Guardar-CampoConfig -Nombre 'claveDe' -Valor $Nombre
    } catch { Escribir-Log "No pude guardar la clave en esta compu: $($_.Exception.Message)" }
}

# ------------------------------------------------------------- la compu ---
function Get-MemoriaLinuxBytes {
    foreach ($l in [System.IO.File]::ReadAllLines('/proc/meminfo')) {
        if ($l -match '^MemTotal:\s+(\d+)\s*kB') { return ([double]$Matches[1] * 1024) }
    }
    throw 'no encontré MemTotal'
}

function Detectar-RamFisicaGB {
    <#  /proc/meminfo da un poco menos que la memoria de verdad (lo que se guarda el sistema):
        se redondea al entero mas cercano, asi 8 GB dan 8 y no 7. #>
    try { [Math]::Round((Get-MemoriaLinuxBytes) / 1GB) } catch { $null }
}

function Get-PcFloja {
    try {
        $memoria = Get-MemoriaLinuxBytes
        if ($memoria -gt 0 -and $memoria -le 8.5GB) { return $true }
        if (-not (Get-Command lspci -CommandType Application -ErrorAction SilentlyContinue)) { return $false }
        $placas = @(& lspci 2>$null | Where-Object { "$_" -match '(?i)VGA compatible controller|3D controller|Display controller' } |
                ForEach-Object { ("$_" -replace '^[^:]*:[^:]*:\s*', '') } |
                Where-Object { $_ -and $_ -notmatch '(?i)Virtual|VMware|QXL|Cirrus|Hyper-V|Red Hat|Bochs' })
        if ($placas.Count -eq 0) { return $false }
        return (@($placas | Where-Object { -not (Es-PlacaIntegrada $_) }).Count -eq 0)
    } catch {
        Escribir-Log "No pude ver la memoria/placa de video: $($_.Exception.Message)"
        return $false
    }
}

function Copiar-AlPortapapeles {
    param([Parameter(Mandatory = $true)][string]$Texto)
    $orden = if ($env:WAYLAND_DISPLAY) { @('wl-copy', 'xclip', 'xsel') } else { @('xclip', 'xsel', 'wl-copy') }
    foreach ($programa in $orden) {
        if (-not (Get-Command $programa -CommandType Application -ErrorAction SilentlyContinue)) { continue }
        try {
            switch ($programa) {
                'wl-copy' { $Texto | & wl-copy 2>$null }
                'xclip' { $Texto | & xclip -selection clipboard -i 2>$null }
                'xsel' { $Texto | & xsel --clipboard --input 2>$null }
            }
            if ($LASTEXITCODE -eq 0) { return $true }
        } catch { }
    }
    Escribir-Log 'No pude copiar al portapapeles (falta xclip o wl-clipboard).'
    $false
}

function Get-MontajeLinux {
    <#  El disco (punto de montaje) donde vive una carpeta: en Linux "/" y /home pueden ser discos distintos. #>
    param([Parameter(Mandatory = $true)][string]$Ruta)
    $mejor = '/'
    try {
        $r = $Ruta.TrimEnd('/') + '/'
        foreach ($d in [System.IO.DriveInfo]::GetDrives()) {
            $n = $d.Name.TrimEnd('/') + '/'
            if ($r.StartsWith($n, [System.StringComparison]::Ordinal) -and $n.Length -gt $mejor.Length) { $mejor = $n }
        }
    } catch { }
    $mejor
}

# Revisar-EspacioLibre es la misma de jugar.ps1, pero mirando el disco donde esta la carpeta del
# juego en vez de la raiz. Si el texto de jugar.ps1 cambia y esto ya no calza, queda la original.
try {
    $cuerpoEspacio = ${function:Revisar-EspacioLibre}.ToString()
    $buscado = '[System.IO.Path]::GetPathRoot($CarpetaJuego)'
    if ($cuerpoEspacio.Contains($buscado)) {
        Set-Item -Path function:Revisar-EspacioLibre -Value ([scriptblock]::Create($cuerpoEspacio.Replace($buscado, '(Get-MontajeLinux -Ruta $CarpetaJuego)')))
    }
} catch { }

# ------------------------------------- diferencias de PowerShell 7 con el 5.1 ---
# El motor esta escrito y probado con el PowerShell 5.1 de Windows. El 7 lee los JSON distinto:
# convierte solo las fechas, da los numeros como Int64 y desarma las listas. Aca se deja igual que
# en el 5.1: fechas como texto, enteros de 32 bits cuando entran, y la lista como un solo objeto.
function Normalizar-JsonLinux {
    param($Valor)
    if ($null -eq $Valor) { return }
    if ($Valor -is [System.Management.Automation.PSCustomObject]) {
        foreach ($p in $Valor.PSObject.Properties) {
            $v = $p.Value
            if ($v -is [long]) { if ($v -ge -2147483648 -and $v -le 2147483647) { $p.Value = [int]$v } }
            elseif ($v -is [System.Management.Automation.PSCustomObject] -or $v -is [array]) { Normalizar-JsonLinux $v }
        }
    } elseif ($Valor -is [array]) {
        for ($i = 0; $i -lt $Valor.Length; $i++) {
            $v = $Valor[$i]
            if ($v -is [long]) { if ($v -ge -2147483648 -and $v -le 2147483647) { $Valor[$i] = [int]$v } }
            elseif ($v -is [System.Management.Automation.PSCustomObject] -or $v -is [array]) { Normalizar-JsonLinux $v }
        }
    }
}

function ConvertFrom-Json {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)][AllowEmptyString()][string]$InputObject,
        [switch]$AsHashtable,
        [int]$Depth = 1024,
        [switch]$NoEnumerate
    )
    begin { $partesJson = New-Object System.Collections.Generic.List[string] }
    process { $partesJson.Add($InputObject) }
    end {
        $leidoJson = Microsoft.PowerShell.Utility\ConvertFrom-Json -InputObject ($partesJson -join "`n") -DateKind String -NoEnumerate -Depth $Depth -AsHashtable:$AsHashtable
        if ($null -eq $leidoJson) { return }
        if (-not $AsHashtable) { Normalizar-JsonLinux $leidoJson }
        , $leidoJson
    }
}

# Y cuando a una funcion le llega "nada" en un parametro de tipo lista ([object[]], [string[]],
# [array]), el 5.1 lo deja como lista vacia y el 7 como $null, con lo que "@($lista)" pasa a tener
# un elemento vacio. Esto vuelve a armar cada funcion del motor con una linea al principio que
# deja esas listas vacias, como en el 5.1. arreglar-modpack.ps1 lo corre de nuevo para las suyas.
$ArreglarListasVacias = {
    foreach ($fnLista in @(Get-Command -CommandType Function)) {
        try {
            $sbLista = $fnLista.ScriptBlock
            if (-not $sbLista -or -not $sbLista.File -or $sbLista.Module) { continue }
            if ((Split-Path -Parent $sbLista.File) -ne $PSScriptRoot) { continue }
            $astLista = $sbLista.Ast
            if ($astLista -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { continue }
            $cuerpoLista = $astLista.Body
            if (-not $cuerpoLista.ParamBlock -or $cuerpoLista.BeginBlock -or $cuerpoLista.ProcessBlock -or $cuerpoLista.DynamicParamBlock) { continue }
            if ($cuerpoLista.EndBlock -and -not $cuerpoLista.EndBlock.Unnamed) { continue }
            $lineasLista = @()
            foreach ($pLista in $cuerpoLista.ParamBlock.Parameters) {
                $tipoLista = $pLista.StaticType
                if ($tipoLista -and ($tipoLista.IsArray -or $tipoLista -eq [array])) {
                    $nombreLista = $pLista.Name.VariablePath.UserPath
                    $lineasLista += ('if ($null -eq ${0}) {{ ${0} = @() }}' -f $nombreLista)
                }
            }
            if (-not $lineasLista.Count) { continue }
            $textoLista = $cuerpoLista.Extent.Text
            $corteLista = $cuerpoLista.ParamBlock.Extent.EndOffset - $cuerpoLista.Extent.StartOffset
            $nuevoLista = $textoLista.Substring(0, $corteLista) + "`n" + ($lineasLista -join "`n") + "`n" + $textoLista.Substring($corteLista)
            $nuevoLista = $nuevoLista.Substring(1, $nuevoLista.Length - 2)
            Set-Item -Path ("function:" + $fnLista.Name) -Value ([scriptblock]::Create($nuevoLista))
        } catch { }
    }
}
. $ArreglarListasVacias
