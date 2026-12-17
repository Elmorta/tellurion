#Requires -Version 5.1
<#
    Bajar los mods del servidor por FTP.

    Para el launcher de los amigos. Se pega adentro de jugar.ps1, o se carga
    aparte con dot-source:   . .\mods-por-ftp.ps1

    No toca nada del launcher: recibe la linea del FTP que le paso el dueno del
    servidor y una carpeta, y deja ahi adentro los .jar verificados.

    La especificacion completa esta en ENCARGO-ftp.md. Lo que hay que saber:
      * el servidor FTP es de SOLO LECTURA y solo trabaja en modo pasivo;
      * la lista definitiva de que bajar es "entrega.archivos" del servidor.json,
        NO el campo "url" de cada mod (ese quedo informativo);
      * todo se verifica por sha1, y una descarga cortada se sigue donde quedo.

    Ojo con una trampa que ya costo cara en este proyecto: NUNCA uses "2>&1"
    sobre un ejecutable con $ErrorActionPreference='Stop'. En Windows PowerShell
    5.1 eso tira NativeCommandError, y en Linux no se reproduce. Aca no se corre
    ningun ejecutable externo a proposito.

    Este archivo va en UTF-8 CON BOM y con saltos CRLF. Si lo editas con algo
    que lo pasa a LF, deja de andar.
#>

Set-StrictMode -Version 2.0

# Dos conexiones a la vez: con 48 archivos, abrir y cerrar sesion en cada uno
# agrega medio minuto de puro saludo, pero el servidor tiene solo diez puertos
# para datos y un limite de cinco conexiones por direccion. Dos es el equilibrio.
[System.Net.ServicePointManager]::DefaultConnectionLimit = 2

# ---------------------------------------------------------------- el enlace ---

function ConvertFrom-EnlaceFtp {
    <#  Parte la linea "ftp://amigo:clave@ip:8121/principal/" en sus pedazos.
        Se usa [System.Uri] y no se corta el texto a mano: asi no hay que
        adivinar que pasa si la clave tiene un caracter raro.  #>
    param([Parameter(Mandatory = $true)][string]$Enlace)

    $u = $null
    try { $u = [System.Uri]$Enlace } catch { $u = $null }
    if ($null -eq $u -or $u.Scheme -ne 'ftp') {
        throw 'Ese enlace no se entiende. Pedile al dueño del servidor que te lo pase de nuevo.'
    }

    $usuario = ''
    $clave = ''
    if ($u.UserInfo) {
        $corte = $u.UserInfo.IndexOf(':')
        if ($corte -ge 0) {
            $usuario = [System.Uri]::UnescapeDataString($u.UserInfo.Substring(0, $corte))
            $clave = [System.Uri]::UnescapeDataString($u.UserInfo.Substring($corte + 1))
        } else {
            $usuario = [System.Uri]::UnescapeDataString($u.UserInfo)
        }
    }
    if (-not $usuario -or -not $clave) {
        throw 'A ese enlace le falta el usuario o la clave. Pedile al dueño del servidor el enlace completo.'
    }

    $carpeta = $u.AbsolutePath.Trim('/')
    if (-not $carpeta) {
        throw 'Ese enlace no dice de qué servidor bajar los mods. Pedile al dueño el enlace completo.'
    }

    $puerto = $u.Port
    if ($puerto -le 0) { $puerto = 21 }

    [pscustomobject]@{
        Host        = $u.Host
        Puerto      = $puerto
        Usuario     = $usuario
        Carpeta     = $carpeta
        Credencial  = (New-Object System.Net.NetworkCredential($usuario, $clave))
        Base        = ('ftp://{0}:{1}/{2}' -f $u.Host, $puerto, $carpeta)
    }
}

# ------------------------------------------------------------- red de casa ---

function Resolver-EnlaceFtp {
    <#  Si $EnlaceLocal viene completo, prueba conectar ahi primero (timeout
        corto de 2 segundos): sirve para cuando quien corre el script esta en
        la misma red de casa que el servidor y el router no hace "NAT
        hairpin" -no deja que un dispositivo de esa red le hable a la IP
        publica de su propio router para volver a entrar a otro dispositivo
        de la misma red-, lo que da timeout total (ping y TCP connect
        fallidos, sin ningun rechazo) aunque el FTP este perfectamente sano y
        alcanzable desde internet. Confirmado el 27/09/2026 con el FTP real:
        mismo sintoma que ya se conocia del receptor en el puerto 8140.

        Si no contesta rapido (o $EnlaceLocal no esta), se usa $Enlace (la IP
        publica) como siempre -asi funciona tanto si se esta en esa red como
        si no, y a los amigos (que nunca tienen $EnlaceLocal) esto no les
        cambia nada.  #>
    param(
        [Parameter(Mandatory = $true)][string]$Enlace,
        [string]$EnlaceLocal = ''
    )
    if (-not $EnlaceLocal) { return $Enlace }

    $d = $null
    try { $d = ConvertFrom-EnlaceFtp -Enlace $EnlaceLocal } catch { return $Enlace }

    $cliente = New-Object System.Net.Sockets.TcpClient
    try {
        $espera = $cliente.BeginConnect($d.Host, $d.Puerto, $null, $null)
        if ($espera.AsyncWaitHandle.WaitOne(2000) -and $cliente.Connected) {
            return $EnlaceLocal
        }
    } catch {
    } finally {
        $cliente.Close()
    }
    return $Enlace
}

function Armar-EnlaceEnCasa {
    <#  El enlace de la red de casa para usar AHORA: la IP y el puerto salen de
        $EnlaceLocal (lo unico que cambia adentro de la casa) y el usuario, la
        clave y la carpeta salen de $Enlace, el que esta vigente. Asi, si el
        dueno cambia la clave y el amigo pega el enlace nuevo, el de la casa no
        queda con la clave vieja (daria "clave equivocada" para siempre).
        '' si $EnlaceLocal no sirve.  #>
    param(
        [Parameter(Mandatory = $true)][string]$Enlace,
        [string]$EnlaceLocal = ''
    )
    if (-not $EnlaceLocal) { return '' }
    try {
        $l = [System.Uri]$EnlaceLocal
        [void](ConvertFrom-EnlaceFtp -Enlace $Enlace)
    } catch { return '' }
    if ($l.Scheme -ne 'ftp' -or -not $l.Host) { return '' }
    $puerto = $l.Port
    if ($puerto -le 0) { $puerto = 21 }
    Cambiar-HostDeEnlace -Enlace $Enlace -IpNueva $l.Host -Puerto $puerto
}

function Cambiar-HostDeEnlace {
    <#  El mismo enlace con otra IP (y puerto). Se corta el texto a mano y no
        se rearma con [System.Uri]: asi la clave queda escrita exactamente
        igual (con sus %xx, si tiene).  #>
    param(
        [Parameter(Mandatory = $true)][string]$Enlace,
        [Parameter(Mandatory = $true)][string]$IpNueva,
        [Parameter(Mandatory = $true)][int]$Puerto
    )
    $sinEsquema = $Enlace.Substring(6)                      # despues de "ftp://"
    $finAutoridad = $sinEsquema.IndexOf('/')
    if ($finAutoridad -lt 0) { $finAutoridad = $sinEsquema.Length }
    $autoridad = $sinEsquema.Substring(0, $finAutoridad)
    $arroba = $autoridad.LastIndexOf('@')
    $usuarioYClave = if ($arroba -ge 0) { $autoridad.Substring(0, $arroba + 1) } else { '' }
    'ftp://' + $usuarioYClave + $IpNueva + ':' + $Puerto + $sinEsquema.Substring($finAutoridad)
}

function Get-IpsDeHost {
    <#  Las IPv4 a las que apunta $NombreHost (si ya es una IP, esa misma).
        @() si el nombre no se puede resolver.  #>
    param([Parameter(Mandatory = $true)][string]$NombreHost)
    $ip = $null
    if ([System.Net.IPAddress]::TryParse($NombreHost, [ref]$ip)) { return @($NombreHost) }
    try {
        @([System.Net.Dns]::GetHostAddresses($NombreHost) | Where-Object { $_.AddressFamily -eq 'InterNetwork' } | ForEach-Object { $_.ToString() })
    } catch { @() }
}

function Test-IpPrivada {
    param([string]$Ip)
    $x = $null
    if (-not [System.Net.IPAddress]::TryParse($Ip, [ref]$x) -or $x.AddressFamily -ne 'InterNetwork') { return $false }
    $b = $x.GetAddressBytes()
    ($b[0] -eq 10) -or ($b[0] -eq 192 -and $b[1] -eq 168) -or ($b[0] -eq 172 -and $b[1] -ge 16 -and $b[1] -le 31) -or $b[0] -eq 127
}

function Get-EnlaceConNombreFijo {
    <#  Desde el 09/10/2026 el servidor tiene un nombre fijo (DuckDNS) que el
        panel mantiene apuntando a la IP de la casa, y el servidor.json lo
        trae en entrega.host / entrega.puerto. Si el enlace guardado todavia
        usa otra cosa (la IP de antes), devuelve el mismo enlace (mismo
        usuario, clave y carpeta) con ese nombre y puerto. '' si no hay nada
        que cambiar: sin entrega.host (o vacio), ya es ese, o el nombre no
        resuelve desde esta PC (se prueba la proxima vez).  #>
    param([Parameter(Mandatory = $true)][string]$Enlace, [Parameter(Mandatory = $true)]$Manifiesto)
    if (-not $Manifiesto.PSObject.Properties['entrega'] -or -not $Manifiesto.entrega) { return '' }
    $e = $Manifiesto.entrega
    $nombre = ''
    if ($e.PSObject.Properties['host'] -and $e.host) { $nombre = ([string]$e.host).Trim() }
    if (-not $nombre -or $nombre -notmatch '^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$') { return '' }
    $d = $null
    try { $d = ConvertFrom-EnlaceFtp -Enlace $Enlace } catch { return '' }
    $puerto = $d.Puerto
    if ($e.PSObject.Properties['puerto'] -and $e.puerto) {
        $p = 0
        if ([int]::TryParse([string]$e.puerto, [ref]$p) -and $p -gt 0 -and $p -le 65535) { $puerto = $p }
    }
    if ($d.Host -ieq $nombre -and $d.Puerto -eq $puerto) { return '' }
    if (@(Get-IpsDeHost -NombreHost $nombre).Count -eq 0) { return '' }
    Cambiar-HostDeEnlace -Enlace $Enlace -IpNueva $nombre.ToLower() -Puerto $puerto
}

function Get-IpPublicaPropia {
    <#  La IP publica de esta PC, o '' si no se pudo averiguar. Tres servicios
        distintos por si alguno esta caido.  #>
    foreach ($url in @('https://api.ipify.org', 'https://checkip.amazonaws.com', 'https://icanhazip.com')) {
        try {
            $texto = ([string](Invoke-RestMethod -Uri $url -TimeoutSec 5)).Trim()
            if ($texto -match '^\d{1,3}(\.\d{1,3}){3}$') { return $texto }
        } catch { }
    }
    ''
}

function Get-RedesDeCasa {
    <#  Las redes de casa de esta PC (192.168.x, 10.x, 172.16-31.x) en las que
        tiene una IP, como "192.168.1." (siempre se revisa el /24 propio: aun
        si la mascara es mas grande, el servidor casi seguro esta ahi y no se
        revisan miles de direcciones). Las que tienen puerta de enlace primero:
        esa es la que sale a internet.  #>
    $conPuerta = New-Object System.Collections.Generic.List[string]
    $sinPuerta = New-Object System.Collections.Generic.List[string]
    try {
        foreach ($nic in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
            if ($nic.OperationalStatus -ne 'Up' -or $nic.NetworkInterfaceType -eq 'Loopback') { continue }
            $props = $nic.GetIPProperties()
            $tienePuerta = @($props.GatewayAddresses | Where-Object { $_.Address.AddressFamily -eq 'InterNetwork' -and $_.Address.ToString() -ne '0.0.0.0' }).Count -gt 0
            foreach ($ip in $props.UnicastAddresses) {
                if ($ip.Address.AddressFamily -ne 'InterNetwork') { continue }
                $b = $ip.Address.GetAddressBytes()
                $privada = ($b[0] -eq 10) -or ($b[0] -eq 192 -and $b[1] -eq 168) -or ($b[0] -eq 172 -and $b[1] -ge 16 -and $b[1] -le 31)
                if (-not $privada) { continue }
                $red = '{0}.{1}.{2}.' -f $b[0], $b[1], $b[2]
                if ($conPuerta.Contains($red) -or $sinPuerta.Contains($red)) { continue }
                if ($tienePuerta) { $conPuerta.Add($red) } else { $sinPuerta.Add($red) }
            }
        }
    } catch { }
    @($conPuerta) + @($sinPuerta)
}

function Buscar-PuertoEnRed {
    <#  Las IPs de la red "$Red" (como "192.168.1.") que aceptan una conexion
        TCP en $Puerto. Prueba las 254 a la vez y espera $EsperaMs en total:
        en una red de casa contestan en pocos milisegundos. Solo abre y cierra
        la conexion, no manda nada (no cuenta como intento de clave en el FTP).  #>
    param(
        [Parameter(Mandatory = $true)][string]$Red,
        [Parameter(Mandatory = $true)][int]$Puerto,
        [int]$EsperaMs = 1500
    )
    $intentos = New-Object System.Collections.Generic.List[object]
    for ($i = 1; $i -le 254; $i++) {
        $cliente = New-Object System.Net.Sockets.TcpClient
        try {
            $espera = $cliente.BeginConnect("$Red$i", $Puerto, $null, $null)
            $intentos.Add(@{ Ip = "$Red$i"; Cliente = $cliente; Espera = $espera })
        } catch { $cliente.Close() }
    }
    $limite = [DateTime]::UtcNow.AddMilliseconds($EsperaMs)
    $contestaron = New-Object System.Collections.Generic.List[string]
    foreach ($x in $intentos) {
        $resta = [int]($limite - [DateTime]::UtcNow).TotalMilliseconds
        if ($resta -lt 0) { $resta = 0 }
        try {
            if ($x.Espera.AsyncWaitHandle.WaitOne($resta) -and $x.Cliente.Connected) { $contestaron.Add($x.Ip) }
        } catch { }
    }
    foreach ($x in $intentos) { try { $x.Cliente.Close() } catch { } }
    @($contestaron)
}

function Buscar-ServidorEnCasa {
    <#  Para cuando quien juega esta en la MISMA casa que el servidor: ahi el
        router no deja entrar por la IP publica (NAT hairpin, ver
        Resolver-EnlaceFtp) y el enlace del dueno da timeout aunque el FTP
        este perfecto. Paso de verdad el 04/10/2026: el dueno probo el zip
        del amigo en una PC de su casa y "no andaba el enlace".

        Solo hace algo si la IP publica de esta PC es la MISMA que la del
        enlace (o sea, de verdad estamos en esa casa): a un amigo en otra casa
        no le escanea nada. Busca el puerto del FTP en la red de casa y, para
        estar seguro de que es ESE servidor, baja el servidor.json con el
        mismo usuario, clave y carpeta del enlace. Devuelve el enlace de la
        red de casa que anduvo, o '' si no encontro nada.
        Con el nombre fijo (DuckDNS) se compara contra la IP a la que apunta
        el nombre; -OtrasIps (la ultima IP que anduvo) sirve si el nombre no
        resuelve en ese momento.  #>
    param([Parameter(Mandatory = $true)][string]$Enlace, [string[]]$OtrasIps = @())

    $d = $null
    try { $d = ConvertFrom-EnlaceFtp -Enlace $Enlace } catch { return '' }

    $ipsDelEnlace = @(@(Get-IpsDeHost -NombreHost $d.Host) + @($OtrasIps | Where-Object { $_ }))
    if ($ipsDelEnlace.Count -eq 0) { return '' }

    $publica = Get-IpPublicaPropia
    if (-not $publica -or $ipsDelEnlace -notcontains $publica) { return '' }

    foreach ($red in @(Get-RedesDeCasa)) {
        foreach ($ip in @(Buscar-PuertoEnRed -Red $red -Puerto $d.Puerto | Select-Object -First 5)) {
            $candidato = Cambiar-HostDeEnlace -Enlace $Enlace -IpNueva $ip -Puerto $d.Puerto
            try {
                [void](Get-ManifiestoFtp -Enlace $candidato)
                return $candidato
            } catch { }
        }
    }
    ''
}

# --------------------------------------------------------------- los errores ---

function Buscar-WebException {
    <#  PowerShell no deja pasar tal cual las excepciones de los metodos .NET:
        las envuelve en una MethodInvocationException. O sea que "$_.Exception"
        de un $req.GetResponse() que fallo NO es la WebException, es la
        envoltura. Hay que ir hasta el fondo a buscarla. Sin esto el amigo
        termina leyendo "The remote server returned an error: (530) Not logged
        in", que es exactamente lo que no queremos. (Comprobado el 22/09/2026
        corriendolo.)  #>
    param($Falla)
    $actual = $Falla
    $vueltas = 0
    while ($null -ne $actual -and $vueltas -lt 8) {
        $posible = $actual -as [System.Net.WebException]
        if ($null -ne $posible) { return $posible }
        $actual = $actual.InnerException
        $vueltas++
    }
    $null
}

function Get-TipoFallaFtp {
    <#  Para que el launcher sepa QUE hacer, no solo que decir:
          'clave' -> el enlace ya no sirve: hay que pedir uno nuevo.
          'falta' -> el servidor contesta pero no tiene servidor.json (el
                     panel lo esta rearmando, o la carpeta del enlace no es).
          'red'   -> no se llego a la PC del dueno (apagada, sin internet):
                     pegar el enlace de nuevo no arregla nada.
          'otro'  -> cualquier otra cosa.  #>
    param($Falla)
    $we = Buscar-WebException -Falla $Falla
    if ($null -eq $we) { return 'otro' }
    $resp = $null
    if ($we.Response) { $resp = $we.Response -as [System.Net.FtpWebResponse] }
    if ($we.Status -eq 'ProtocolError' -and $null -ne $resp) {
        switch ($resp.StatusCode) {
            'NotLoggedIn' { return 'clave' }
            'ActionNotTakenFileUnavailable' { return 'falta' }
            'ActionNotTakenFilenameNotAllowed' { return 'falta' }
            'ServiceNotAvailable' { return 'red' }
        }
        return 'otro'
    }
    if (@('ConnectFailure', 'Timeout', 'NameResolutionFailure', 'ConnectionClosed', 'SendFailure', 'ReceiveFailure') -contains [string]$we.Status) { return 'red' }
    'otro'
}

function Get-ProblemaLocal {
    <#  Errores de ESTA PC, no de la red: disco lleno, antivirus/permisos,
        ruta demasiado larga, archivo agarrado por otro programa. Devuelve el
        texto en criollo, o $null si no es uno de esos. Mira el tipo y el
        codigo de Windows, no el texto (cambia con el idioma). Reintentar
        estos no sirve de nada: hay que avisar al toque. #>
    param([Parameter(Mandatory = $true)]$Falla)
    $e = $Falla
    if ($e -is [System.Management.Automation.ErrorRecord]) { $e = $e.Exception }
    while ($null -ne $e) {
        # Con rutas de mas de 260 letras, .NET casi nunca tira
        # PathTooLongException: dice "no se encuentra una parte de la ruta"
        # (DirectoryNotFound) aunque la carpeta exista. Se reconoce por el
        # largo de la ruta que viene en el mensaje. (Comprobado el 30/09/2026.)
        $rutaLarga = $e -is [System.IO.PathTooLongException]
        if (-not $rutaLarga -and $e -is [System.IO.DirectoryNotFoundException] -and $e.Message -match "'([A-Za-z]:\\[^']+)'") {
            $rutaLarga = $Matches[1].Length -ge 248
        }
        if ($rutaLarga) {
            return 'La carpeta del juego queda en una ruta demasiado larga para Windows (pasa con nombres de usuario o carpetas muy largos). Avisale al dueño del servidor y pasale instalar-registro.txt.'
        }
        if ($e -is [System.UnauthorizedAccessException]) {
            return 'Windows no me dejó guardar un archivo. Casi siempre es el antivirus (fijate si avisó algo, y permitilo) o una carpeta de solo lectura. Después volvé a abrir: lo que ya se bajó no se vuelve a bajar.'
        }
        if ($e -is [System.IO.IOException]) {
            $codigo = $e.HResult -band 0xFFFF
            # 112 = ERROR_DISK_FULL, 39 = ERROR_HANDLE_DISK_FULL
            if ($codigo -eq 112 -or $codigo -eq 39) {
                return 'El disco está lleno. Liberá espacio (vaciá la papelera, borrá lo que no uses) y volvé a abrir: lo que ya se bajó no se vuelve a bajar.'
            }
            # 32 = ERROR_SHARING_VIOLATION, 33 = ERROR_LOCK_VIOLATION
            if ($codigo -eq 32 -or $codigo -eq 33) {
                return 'Otro programa tiene agarrado un archivo del juego (casi siempre el antivirus revisandolo, o el juego abierto). Esperá un minuto y volvé a abrir.'
            }
        }
        $e = $e.InnerException
    }
    $null
}

function New-FallaFtp {
    <#  Una excepcion con el mensaje en criollo y el tipo (Get-TipoFallaFtp)
        adentro, en .Data['TipoFtp'].  #>
    param([Parameter(Mandatory = $true)][string]$Mensaje, [Parameter(Mandatory = $true)][string]$Tipo)
    $ex = New-Object System.Exception($Mensaje)
    $ex.Data['TipoFtp'] = $Tipo
    $ex
}

function Get-MensajeFtp {
    <#  Traduce el error a algo que el amigo pueda leer. Se mira el codigo del
        FtpWebResponse, NO el texto de la excepcion: ese cambia segun el idioma
        del Windows y no se puede comparar.

        El parametro NO se llama $Error a proposito: asi se llama una variable
        automatica de PowerShell y taparla adentro de la funcion trae problemas
        raros.  #>
    param([Parameter(Mandatory = $true)]$Falla)

    $we = Buscar-WebException -Falla $Falla
    if ($null -eq $we) { return "No pude bajar los mods: $($Falla.Message)" }

    $resp = $null
    if ($we.Response) { $resp = $we.Response -as [System.Net.FtpWebResponse] }

    # Ojo con el orden: cuando no se puede ni conectar, .NET igual deja un
    # Response colgado pero VACIO. Si se mirara primero el Response, el amigo
    # leeria "El servidor contesto:" y nada mas. Solo vale mirarlo cuando el
    # estado dice que el servidor contesto de verdad (ProtocolError).
    # (Comprobado el 22/09/2026 apagando el FTP y corriendo esto.)
    if ($we.Status -eq 'ProtocolError' -and $null -ne $resp) {
        switch ($resp.StatusCode) {
            'NotLoggedIn' {
                return 'La clave del enlace ya no sirve (el dueño la cambió). Pedile el enlace nuevo.'
            }
            'ServiceNotAvailable' {
                return 'El servidor está ocupado, o te freno por intentos fallidos. Esperate un minuto y probá de nuevo.'
            }
            'CantOpenData' {
                return 'Se cortó la conexión bajando los mods. Probá de nuevo: sigue donde quedó.'
            }
            'ConnectionClosed' {
                return 'Se cortó la conexión bajando los mods. Probá de nuevo: sigue donde quedó.'
            }
            'ActionNotTakenFileUnavailable' {
                return 'Ese archivo ya no está en el servidor. Pedile al dueño que rearme la carpeta de mods.'
            }
            'ActionNotTakenFilenameNotAllowed' {
                return 'Ese archivo ya no está en el servidor. Pedile al dueño que rearme la carpeta de mods.'
            }
        }
        if ($resp.StatusDescription) { return "El servidor contestó: $($resp.StatusDescription)" }
    }

    switch ($we.Status) {
        'ConnectFailure' {
            return 'No llegué a la PC del dueño del servidor. Puede estar apagada, o sin internet.'
        }
        'Timeout' {
            return 'La PC del dueño del servidor tardó demasiado en contestar. Probá de nuevo en un rato.'
        }
        'NameResolutionFailure' {
            return 'No pude resolver la dirección del servidor. Fijate que tengas internet.'
        }
        'ConnectionClosed' {
            return 'Se cortó la conexión con el servidor. Probá de nuevo: sigue donde quedó.'
        }
        'SendFailure' {
            return 'Se cortó la conexión con el servidor. Probá de nuevo: sigue donde quedó.'
        }
        'ReceiveFailure' {
            return 'Se cortó la conexión con el servidor. Probá de nuevo: sigue donde quedó.'
        }
    }
    return "No pude bajar los mods: $($we.Message)"
}

# ----------------------------------------------------------------- los hashes ---

function Get-Sha1DeArchivo {
    param([Parameter(Mandatory = $true)][string]$Ruta)
    $sha = [System.Security.Cryptography.SHA1]::Create()
    $flujo = [System.IO.File]::OpenRead($Ruta)
    try {
        $bytes = $sha.ComputeHash($flujo)
    } finally {
        $flujo.Dispose()
        $sha.Dispose()
    }
    $texto = New-Object System.Text.StringBuilder
    foreach ($b in $bytes) { [void]$texto.Append($b.ToString('x2')) }
    $texto.ToString()
}

# ------------------------------------------------------------- bajar de a uno ---

function New-PedidoFtp {
    param(
        [Parameter(Mandatory = $true)][string]$Uri,
        [Parameter(Mandatory = $true)][System.Net.NetworkCredential]$Credencial,
        [Parameter(Mandatory = $true)][string]$Metodo,
        # $false: al terminar manda QUIT y cierra la sesion. Con $true queda
        # en el pool de .NET para el pedido siguiente, pero si no hay
        # siguiente queda colgada hasta que el FTP la corta a los 300 s (lo
        # vio el panel el 30/09/2026): con 5 conexiones por IP, dos amigos
        # detras del mismo router se podian comer el cupo ("421").
        [bool]$Mantener = $true
    )
    $req = [System.Net.FtpWebRequest]::Create($Uri)
    $req.Credentials = $Credencial
    $req.Method = $Metodo
    $req.UseBinary = $true        # sin esto un .jar llega roto
    $req.UsePassive = $true       # el servidor RECHAZA el modo activo a proposito
    $req.KeepAlive = $Mantener
    $req.Timeout = 30000
    $req.ReadWriteTimeout = 180000
    $req
}

function Get-TextoFtp {
    <#  Baja un archivo chico (el servidor.json) y lo devuelve como texto.  #>
    param(
        [Parameter(Mandatory = $true)][string]$Uri,
        [Parameter(Mandatory = $true)][System.Net.NetworkCredential]$Credencial
    )
    # Pedido suelto (el servidor.json): se cierra la sesion al terminar.
    $req = New-PedidoFtp -Uri $Uri -Credencial $Credencial -Metodo ([System.Net.WebRequestMethods+Ftp]::DownloadFile) -Mantener $false
    $resp = $null
    $lector = $null
    try {
        $resp = $req.GetResponse()
        $lector = New-Object System.IO.StreamReader($resp.GetResponseStream(), [System.Text.Encoding]::UTF8)
        $lector.ReadToEnd()
    } finally {
        if ($lector) { $lector.Dispose() }
        if ($resp) { $resp.Close() }
    }
}

function Get-ArchivoFtp {
    <#  Baja un archivo y lo deja verificado, o tira error.
        Si ya existe a medias, sigue desde donde quedo (el servidor soporta
        REST). Si el hash no da, lo borra y reintenta desde cero.  #>
    param(
        [Parameter(Mandatory = $true)][string]$Uri,
        [Parameter(Mandatory = $true)][System.Net.NetworkCredential]$Credencial,
        [Parameter(Mandatory = $true)][string]$Destino,
        [string]$Sha1 = '',
        [long]$Tamano = 0,
        [int]$Intentos = 3,
        [scriptblock]$Progreso = $null,
        # Para una descarga suelta (no parte de una tanda): cierra la sesion.
        [switch]$SinMantener
    )

    # Si el que esta ya es el bueno, no se baja nada.
    if ((Test-Path -LiteralPath $Destino) -and $Tamano -gt 0 -and (Get-Item -LiteralPath $Destino).Length -eq $Tamano) {
        if (-not $Sha1 -or (Get-Sha1DeArchivo -Ruta $Destino) -eq $Sha1.ToLower()) { return }
    }
    # Se baja a <nombre>.parte y solo se renombra cuando el hash da: un corte nunca
    # deja un .jar a medias con su nombre de verdad en la carpeta de mods.
    $parte = "$Destino.parte"

    for ($intento = 1; $intento -le $Intentos; $intento++) {
        $desde = 0
        if (Test-Path -LiteralPath $parte) {
            $ya = (Get-Item -LiteralPath $parte).Length
            if ($Tamano -gt 0 -and $ya -ge $Tamano) {
                # Quedo entero (o mas grande): se revisa abajo; si no da, se baja de cero.
                $desde = -1
            } else {
                $desde = $ya
            }
        }

        if ($desde -ge 0) {
            $resp = $null
            $entrada = $null
            $salida = $null
            try {
                $req = New-PedidoFtp -Uri $Uri -Credencial $Credencial -Metodo ([System.Net.WebRequestMethods+Ftp]::DownloadFile) -Mantener (-not $SinMantener)
                if ($desde -gt 0) { $req.ContentOffset = $desde }

                $resp = $req.GetResponse()
                $entrada = $resp.GetResponseStream()
                $modo = [System.IO.FileMode]::Create
                if ($desde -gt 0) { $modo = [System.IO.FileMode]::Append }
                $salida = New-Object System.IO.FileStream($parte, $modo, [System.IO.FileAccess]::Write)

                $buffer = New-Object byte[] 65536
                $llevados = $desde
                while ($true) {
                    $leidos = $entrada.Read($buffer, 0, $buffer.Length)
                    if ($leidos -le 0) { break }
                    $salida.Write($buffer, 0, $leidos)
                    $llevados += $leidos
                    if ($Progreso) { & $Progreso $llevados }
                }
            } catch {
                if ($salida) { $salida.Dispose(); $salida = $null }
                $local = Get-ProblemaLocal -Falla $_.Exception
                if ($local) { throw $local }
                if ($intento -ge $Intentos) { throw (Get-MensajeFtp -Falla $_.Exception) }
                Start-Sleep -Seconds (2 * $intento)
                continue
            } finally {
                if ($salida) { $salida.Dispose() }
                if ($entrada) { $entrada.Dispose() }
                if ($resp) { $resp.Close() }
            }
        }

        if (-not $Sha1 -or (Get-Sha1DeArchivo -Ruta $parte) -eq $Sha1.ToLower()) {
            Move-Item -LiteralPath $parte -Destination $Destino -Force
            return
        }

        # Llego dañado: se tira y se prueba de nuevo desde cero.
        Remove-Item -LiteralPath $parte -Force -ErrorAction SilentlyContinue
        if ($intento -ge $Intentos) {
            throw "El archivo $(Split-Path -Leaf $Destino) llegó dañado tres veces seguidas. Probá más tarde, o avisale al dueño del servidor."
        }
        Start-Sleep -Seconds (2 * $intento)
    }
}

function Cerrar-SesionFtp {
    <#  Cierra la sesion que quedo abierta en el pool despues de una tanda de
        descargas: un pedido minimo (fecha de servidor.json) con KeepAlive
        apagado reusa esa conexion y al terminar manda QUIT. Probado el
        30/09/2026 contra el FTP real: pasa de 1 conexion abierta a 0
        (ServicePoint.CloseConnectionGroup no cierra las de FTP). Las
        descargas van de a una, asi que en el pool queda una sola. Nunca
        tira error. #>
    param(
        [Parameter(Mandatory = $true)][string]$Base,
        [Parameter(Mandatory = $true)][System.Net.NetworkCredential]$Credencial
    )
    try {
        $req = New-PedidoFtp -Uri ($Base + '/servidor.json') -Credencial $Credencial -Metodo ([System.Net.WebRequestMethods+Ftp]::GetDateTimestamp) -Mantener $false
        $req.Timeout = 10000
        $resp = $req.GetResponse()
        $resp.Close()
    } catch {}
}

# --------------------------------------------------------------- el manifiesto ---

function Get-ManifiestoFtp {
    <#  Baja el servidor.json y lo devuelve ya parseado.  #>
    param([Parameter(Mandatory = $true)][string]$Enlace)

    $d = ConvertFrom-EnlaceFtp -Enlace $Enlace
    $texto = ''
    try {
        $texto = Get-TextoFtp -Uri ($d.Base + '/servidor.json') -Credencial $d.Credencial
    } catch {
        throw (New-FallaFtp -Mensaje (Get-MensajeFtp -Falla $_.Exception) -Tipo (Get-TipoFallaFtp -Falla $_.Exception))
    }

    $m = $null
    try { $m = $texto | ConvertFrom-Json } catch { $m = $null }
    if ($null -eq $m) {
        throw (New-FallaFtp -Mensaje 'El servidor contestó algo que no entiendo. Avisale al dueño que rearme la carpeta de mods.' -Tipo 'otro')
    }
    $m
}

# ------------------------------------------------------------------ bajar todo ---

function Sync-ModsFtp {
    <#  Deja la carpeta de mods del amigo EXACTAMENTE igual a la del servidor:
        baja lo que falta, completa lo que quedo a medias y saca lo que sobra.

        -Progreso recibe una tabla con: Archivo, Numero, Total, Bytes, BytesTotal.
        -Excluir es una lista de {archivo, sha1}: los mods que el arreglador
        aparto en ESTA PC porque rompen el juego. Se saltean (y se sacan si
        estaban) solo mientras el servidor.json siga teniendo ESE mismo sha1:
        si el dueno sube otra version, se baja como cualquier otro.
        -Conservar es una lista de {archivo, sha1}: mods que el arreglador
        AGREGO en esta PC (una dependencia que faltaba, o la version que
        reemplaza a una que rompia). No estan en el servidor.json, pero no se
        sacan como sobrantes mientras el archivo sea ese mismo (mismo sha1).
        Devuelve una tabla con Bajados, YaEstaban, Sacados, Excluidos y Peso.  #>
    param(
        [Parameter(Mandatory = $true)][string]$Enlace,
        [Parameter(Mandatory = $true)][string]$Carpeta,
        [scriptblock]$Progreso = $null,
        $Manifiesto = $null,
        [AllowEmptyCollection()][object[]]$Excluir = @(),
        [AllowEmptyCollection()][object[]]$Conservar = @()
    )

    $d = ConvertFrom-EnlaceFtp -Enlace $Enlace
    $m = $Manifiesto
    if ($null -eq $m) { $m = Get-ManifiestoFtp -Enlace $Enlace }

    if (-not $m.PSObject.Properties['entrega'] -or $null -eq $m.entrega) {
        throw 'Ese servidor todavía entrega los mods a la manera vieja. Este launcher necesita la nueva; avisale al dueño.'
    }
    # completo:false significa "no instales nada a medias": un cliente con un mod
    # de menos no entra, y el amigo no sabe por que.
    if ($m.PSObject.Properties['completo'] -and -not $m.completo) {
        $porque = 'El servidor todavía no tiene la lista de mods lista.'
        if ($m.PSObject.Properties['porque'] -and $m.porque) { $porque = $m.porque }
        throw $porque
    }

    $lista = @($m.entrega.archivos)
    if ($lista.Count -eq 0) {
        throw 'El servidor no tiene ningún mod para pasarte. Avisale al dueño.'
    }

    if (-not (Test-Path -LiteralPath $Carpeta)) {
        New-Item -ItemType Directory -Path $Carpeta -Force | Out-Null
    }

    $bajados = 0
    $yaEstaban = 0
    $peso = [long]0
    $numero = 0
    $esperados = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $shaExcluidos = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($x in @($Excluir)) {
        if ($x -and $x.PSObject.Properties['sha1'] -and $x.sha1) { [void]$shaExcluidos.Add([string]$x.sha1) }
    }
    $excluidos = 0

    # Al terminar la tanda (o si se corta), se cierra la sesion que queda
    # en el pool: sin esto quedaba abierta hasta que el FTP la cortaba.
    $bajoAlgo = $false
    try {
        foreach ($a in $lista) {
            $numero++
            $nombre = [string]$a.archivo
            # Por las dudas: el nombre viene del servidor, pero no tiene por que
            # poder escribir fuera de la carpeta del amigo.
            $nombre = Split-Path -Leaf $nombre
            if (-not $nombre) { continue }

            $sha = ''
            if ($a.PSObject.Properties['sha1']) { $sha = [string]$a.sha1 }
            # Sin sumarlo a $esperados: si estaba en la carpeta, sale abajo como
            # cualquier sobrante.
            if ($sha -and $shaExcluidos.Contains($sha)) { $excluidos++; continue }
            [void]$esperados.Add($nombre)

            $destino = Join-Path $Carpeta $nombre
            $tam = [long]0
            if ($a.PSObject.Properties['tamano']) { $tam = [long]$a.tamano }

            $estaba = $false
            if ((Test-Path -LiteralPath $destino) -and $tam -gt 0 -and (Get-Item -LiteralPath $destino).Length -eq $tam) {
                if (-not $sha -or (Get-Sha1DeArchivo -Ruta $destino) -eq $sha.ToLower()) { $estaba = $true }
            }

            if ($estaba) {
                $yaEstaban++
            } else {
                $informar = $null
                if ($Progreso) {
                    $n = $numero
                    $informar = {
                        param($bytes)
                        & $Progreso @{
                            Archivo = $nombre; Numero = $n; Total = $lista.Count
                            Bytes = $bytes; BytesTotal = $tam
                        }
                    }.GetNewClosure()
                }
                $bajoAlgo = $true
                Get-ArchivoFtp -Uri ($d.Base + '/' + [System.Uri]::EscapeDataString($nombre)) `
                    -Credencial $d.Credencial -Destino $destino -Sha1 $sha -Tamano $tam -Progreso $informar
                $bajados++
            }
            $peso += $tam
        }
    } finally {
        if ($bajoAlgo) { Cerrar-SesionFtp -Base $d.Base -Credencial $d.Credencial }
    }

    foreach ($x in @($Conservar)) {
        if (-not $x -or -not $x.PSObject.Properties['archivo'] -or -not $x.archivo) { continue }
        $nombre = Split-Path -Leaf ([string]$x.archivo)
        $ruta = Join-Path $Carpeta $nombre
        if (-not (Test-Path -LiteralPath $ruta)) { continue }
        if ($x.PSObject.Properties['sha1'] -and $x.sha1 -and (Get-Sha1DeArchivo -Ruta $ruta) -ne ([string]$x.sha1).ToLower()) { continue }
        [void]$esperados.Add($nombre)
    }

    # Lo que sobra se saca: un mod de mas tambien deja al amigo afuera del
    # servidor. Solo se tocan .jar, para no llevarse por delante configuraciones.
    $sacados = 0
    foreach ($archivo in (Get-ChildItem -LiteralPath $Carpeta -Filter '*.jar' -File -ErrorAction SilentlyContinue)) {
        if (-not $esperados.Contains($archivo.Name)) {
            Remove-Item -LiteralPath $archivo.FullName -Force -ErrorAction SilentlyContinue
            $sacados++
        }
    }

    @{
        Bajados   = $bajados
        YaEstaban = $yaEstaban
        Sacados   = $sacados
        Excluidos = $excluidos
        Peso      = $peso
        Total     = $lista.Count
    }
}
