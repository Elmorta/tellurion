#Requires -Version 5.1
<#
    jugar.ps1 - el launcher de los amigos.

    Pega un enlace ftp://, pide el nombre de jugador, instala todo lo que hace
    falta (Java, NeoForge, los mods, el juego base) y abre Minecraft ya
    conectado al servidor. Sin cuenta de Mojang: el servidor del dueno acepta
    cuentas no originales (online-mode=false), asi que este script arma el
    comando de Java a mano en vez de usar el launcher oficial.

    Especificacion completa: ENCARGO-launcher.md y ENCARGO-ftp.md. Este
    archivo asume la version de despues del 22/09/2026: el manifiesto Y los
    mods salen los dos del mismo enlace ftp://, no hay ningun enlace http.

    Desde el 30/09/2026 ademas:
    - Entra directo al servidor (quick play) si responde, y VIGILA el juego
      hasta que se cierra: si se cae (al abrir, al entrar o jugando) explica
      por que y ofrece correr arreglar-modpack.ps1, que aparta en ESTA PC los
      mods que rompen (config.json "modsExcluidos") y arma el mensaje para el
      dueno. Esas exclusiones se borran solas cuando el dueno cambia el pack.
    - Guarda el ultimo manifiesto (servidor-guardado.json): si la PC del
      dueno esta apagada, deja jugar con lo que ya esta instalado.
    - Los assets de la primera instalacion se bajan de a 8 a la vez.

    Desde el 01/10/2026: si el servidor rechaza al amigo porque los mods no
    son los mismos que los del FTP (el dueno cambio el pack del servidor y
    no el del FTP), lo explica en vez de quedarse en "Entrando al
    servidor...", se fija cada un minuto si el dueno ya subio el pack nuevo
    y, apenas esta, se reabre solo (-Seguir) para bajarlo y entrar. Y si el
    arreglador armo un arreglo para el dueno, avisa que quedo copiado en el
    portapapeles y lo vuelve a copiar al cerrar el juego y al abrir JUGAR.bat
    hasta que el dueno lo aplica (ver Recordar-ArregloParaElDueno).

    Va en UTF-8 CON BOM y con saltos CRLF. Si lo editas con algo que lo pasa a
    LF, deja de andar (mismo aviso que mods-por-ftp.ps1).
#>

param(
    # Uso interno: permite que otro script (arreglar-modpack.ps1) cargue las
    # funciones de aca sin disparar el flujo interactivo de mas abajo.
    [switch]$SoloFunciones,
    # Uso interno: el launcher se vuelve a abrir solo porque el dueno subio
    # un pack nuevo (ver Reabrir-Launcher): sigue con los datos guardados
    # sin preguntar, y el turno lo tiene el que lo abrio.
    [switch]$Seguir
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

# JUGAR.bat y ARREGLAR.bat pasan en LANZADOR_MARCA un archivo temporal: aca
# se anota "arranco" y, al salir bien, "fin". Si PowerShell ni llego a
# correr esto (PC bloqueada por la escuela/empresa, antivirus, Windows muy
# viejo) o se corto de golpe, la ventana ya no se cierra sola sin explicar:
# el .bat ve la marca y dice que paso. Set-Content (y no [IO.File]) para que
# funcione tambien en el modo restringido de PowerShell.
function Marcar-Lanzador {
    param([Parameter(Mandatory = $true)][string]$Estado)
    if (-not $env:LANZADOR_MARCA) { return }
    try { Set-Content -LiteralPath $env:LANZADOR_MARCA -Value $Estado -Encoding ASCII -ErrorAction Stop } catch { }
}
Marcar-Lanzador 'arranco'

# ============================================================ consola oculta ===
# JUGAR.bat abre PowerShell con la ventana escondida y avisa con
# JMR_OCULTAR_CONSOLA=1: con las ventanas del launcher no hace falta ver la
# consola negra. Si la PC no puede abrir ventanas, o una falla, la consola
# se vuelve a mostrar (Mostrar-Consola) y todo sigue por ahi.
$script:ConsolaOculta = $false

function Initialize-ApiConsola {
    if ('JmrLauncher.Consola' -as [type]) { return $true }
    try {
        Add-Type -Namespace JmrLauncher -Name Consola -ErrorAction Stop -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
'@
        return $true
    } catch { return $false }
}

function Ocultar-Consola {
    if (-not (Initialize-ApiConsola)) { return $false }
    try {
        $h = [JmrLauncher.Consola]::GetConsoleWindow()
        if ($h -eq [IntPtr]::Zero) { return $false }
        [void][JmrLauncher.Consola]::ShowWindow($h, 0)
        $script:ConsolaOculta = -not [JmrLauncher.Consola]::IsWindowVisible($h)
        return $script:ConsolaOculta
    } catch { return $false }
}

function Mostrar-Consola {
    <#  Vuelve a mostrar la consola (si JUGAR.bat la dejo escondida). Nunca
        tira error. #>
    if ($env:JMR_OCULTAR_CONSOLA -ne '1' -and -not $script:ConsolaOculta) { return }
    if (-not (Initialize-ApiConsola)) { return }
    try {
        $h = [JmrLauncher.Consola]::GetConsoleWindow()
        if ($h -ne [IntPtr]::Zero) { [void][JmrLauncher.Consola]::ShowWindow($h, 5) }
        $script:ConsolaOculta = $false
    } catch { }
}

# PCs con AppLocker/WDAC (escuela, trabajo) corren los scripts en modo
# restringido: ahi casi nada de esto funciona, y el error seria en ingles
# y de lo mas tecnico. Mejor decirlo claro de entrada.
if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
    Mostrar-Consola
    Write-Host ''
    Write-Host 'Esta PC no deja correr programas de PowerShell completos (está bloqueada, casi siempre porque es de una escuela o de un trabajo). En esta PC no se puede usar el launcher: probá desde otra.' -ForegroundColor Red
    Marcar-Lanzador 'fin'
    Write-Host ''
    Read-Host 'Presioná ENTER para cerrar esta ventana' | Out-Null
    exit 1
}

# Tls13 no existe en .NET < 4.8 (Windows 10 viejos sin actualizar): ahi
# tiraba error ANTES de mostrar nada y la ventana se cerraba sola.
try {
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12 -bor [System.Net.SecurityProtocolType]::Tls13
} catch {
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
}
[System.Net.ServicePointManager]::DefaultConnectionLimit = 8

$RaizScript = Split-Path -Parent $MyInvocation.MyCommand.Path
$RutaConfig = Join-Path $RaizScript 'config.json'
$RutaRegistro = Join-Path $RaizScript 'instalar-registro.txt'
$RutaManifiestoGuardado = Join-Path $RaizScript 'servidor-guardado.json'

. (Join-Path $RaizScript 'mods-por-ftp.ps1')

# Nombre y version del launcher (se muestran en las ventanas y en el registro).
$script:NombreLauncher = "JMR's launcher"
$script:VersionLauncher = '1.1'

# Las ventanas con estetica de Minecraft (interfaz-mc.ps1) son OPCIONALES:
# si el archivo falta, no carga, o la PC no puede abrir ventanas, todo sigue
# por la consola como siempre. $UsarVentanas lo prende recien el flujo
# principal (nunca las pruebas, que alimentan la consola a mano).
$script:UsarVentanas = $false
try {
    $rutaInterfaz = Join-Path $RaizScript 'interfaz-mc.ps1'
    if (Test-Path -LiteralPath $rutaInterfaz) { . $rutaInterfaz }
} catch { }

# ============================================================== consola y log ===

function Escribir-Log {
    param([Parameter(Mandatory = $true)][string]$Texto)
    $linea = '[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Texto
    try { Add-Content -LiteralPath $RutaRegistro -Value $linea -Encoding UTF8 } catch { }
}

function Ocultar-Clave {
    <#  Para nunca escribir la clave del enlace en el registro. #>
    param([Parameter(Mandatory = $true)][string]$Texto)
    $Texto -replace '://([^:/@\s]+):([^@/\s]+)@', '://$1:***@'
}

function Titulo {
    param([Parameter(Mandatory = $true)][string]$Texto)
    Write-Host ''
    Write-Host "== $Texto ==" -ForegroundColor Cyan
    Escribir-Log "== $(Ocultar-Clave $Texto) =="
    Reflejar-EnVentana 'titulo' $Texto
}

function Info {
    param([Parameter(Mandatory = $true)][string]$Texto)
    Write-Host $Texto
    Escribir-Log (Ocultar-Clave $Texto)
    Reflejar-EnVentana 'info' $Texto
}

function Ok {
    param([Parameter(Mandatory = $true)][string]$Texto)
    Write-Host $Texto -ForegroundColor Green
    Escribir-Log (Ocultar-Clave $Texto)
    Reflejar-EnVentana 'ok' $Texto
}

function Advertencia {
    param([Parameter(Mandatory = $true)][string]$Texto)
    Write-Host $Texto -ForegroundColor Yellow
    Escribir-Log "AVISO: $(Ocultar-Clave $Texto)"
    Reflejar-EnVentana 'aviso' $Texto
}

function Falla {
    param([Parameter(Mandatory = $true)][string]$Texto)
    Write-Host $Texto -ForegroundColor Red
    Escribir-Log "ERROR: $(Ocultar-Clave $Texto)"
    Reflejar-EnVentana 'falla' $Texto
}

# ============================================ ventana de progreso (interfaz) ===
# Con las ventanas del launcher, todo lo que se escribe en la consola (que
# esta escondida) se refleja tambien en la ventana de progreso: Titulo = el
# paso, Info/Ok = la linea de abajo; los avisos y errores se juntan para el
# cartel final (o para avisar en pleno juego).
$script:ProgresoActivo = $false
$script:MensajesGui = New-Object System.Collections.ArrayList
$script:IndiceContexto = 0
$script:AvisosJuego = New-Object System.Collections.ArrayList

function Reflejar-EnVentana {
    param([string]$Tipo, [string]$Texto)
    if (-not $script:UsarVentanas) { return }
    $limpio = Ocultar-Clave $Texto
    if ($Tipo -eq 'titulo') {
        $script:MensajesGui.Clear()
        $script:IndiceContexto = 0
    } else {
        [void]$script:MensajesGui.Add(@{ Tipo = $Tipo; Texto = $limpio })
    }
    if (-not $script:ProgresoActivo) { return }
    try {
        if (-not (Test-ProgresoMcActivo)) { return }
        $estado = $script:McProg.Estado
        $modo = [string]$estado.Modo
        switch ($Tipo) {
            'titulo' { Actualizar-ProgresoMc -Modo 'trabajo' -Titulo $limpio -Detalle '' -Porc -1 }
            'ok' { if ($modo -eq 'trabajo') { Actualizar-ProgresoMc -Detalle $limpio } }
            'info' {
                if ($modo -eq 'trabajo') { Actualizar-ProgresoMc -Detalle $limpio }
                elseif ($modo -eq 'aviso') { Avisar-EnJuego -Texto $limpio -EsError $false }
            }
            default {
                # 'aviso' y 'falla': con el juego abierto se avisa en una ventana
                # que salta; si no, es la linea de abajo.
                if ($modo -in 'jugando', 'aviso') { Avisar-EnJuego -Texto $limpio -EsError ($Tipo -eq 'falla') }
                else { Actualizar-ProgresoMc -Detalle $limpio }
            }
        }
    } catch { }
}

function Avisar-EnJuego {
    param([Parameter(Mandatory = $true)][string]$Texto, [bool]$EsError = $false)
    $estado = $script:McProg.Estado
    if ($estado.AvisosLeidos -or [string]$estado.Modo -ne 'aviso') { $script:AvisosJuego.Clear(); $estado.AvisosLeidos = $false; $estado.EsError = $false }
    [void]$script:AvisosJuego.Add($Texto)
    $estado.TituloFinal = $(if ($EsError) { 'Ojo' } else { 'Aviso' })
    $estado.EsError = ($EsError -or [bool]$estado.EsError)
    $estado.TextoFinal = (@($script:AvisosJuego | Select-Object -Last 6) -join "`r`n`r`n")
    $estado.Modo = 'aviso'
}

function Pasar-AModoJugando {
    <#  El juego ya abrio: la ventana de progreso se minimiza y avisa solo si
        pasa algo. #>
    if (-not $script:ProgresoActivo) { return }
    try {
        Actualizar-ProgresoMc -Modo 'jugando' -Titulo 'Jugando' -Detalle 'El juego está abierto. Cuando lo cierres, este launcher se cierra solo.' -Porc 100
    } catch { }
}

function Iniciar-Ventanas {
    <#  Abre la ventana de progreso y esconde la consola. Si algo falla, todo
        sigue por la consola como siempre. #>
    if (-not $script:UsarVentanas -or $script:ProgresoActivo) { return }
    $abrio = $false
    try { $abrio = [bool](Iniciar-ProgresoMc -Marca $env:LANZADOR_MARCA) } catch {
        Escribir-Log "No pude abrir la ventana de progreso: $($_.Exception.Message)"
    }
    if (-not $abrio) { Volver-AConsola; return }
    $script:ProgresoActivo = $true
    if ($env:JMR_OCULTAR_CONSOLA -eq '1') { [void](Ocultar-Consola) }
}

function Terminar-Ventanas {
    <#  Cierra la ventana de progreso (si hay) sin ningun cartel. #>
    $script:ProgresoActivo = $false
    if (Get-Command Terminar-ProgresoMc -ErrorAction SilentlyContinue) {
        try { Terminar-ProgresoMc } catch { }
    }
}

function Volver-AConsola {
    <#  Algo fallo con las ventanas: se sigue por la consola (se muestra de
        nuevo, si estaba escondida). #>
    $script:UsarVentanas = $false
    Terminar-Ventanas
    Mostrar-Consola
}

function Get-ContextoPregunta {
    <#  Las ultimas lineas de informacion/aviso desde la pregunta anterior,
        para que la ventana de la pregunta explique de que se trata. #>
    $nuevas = @()
    for ($i = $script:IndiceContexto; $i -lt $script:MensajesGui.Count; $i++) {
        $m = $script:MensajesGui[$i]
        if ($m.Tipo -in 'info', 'aviso') { $nuevas += $m.Texto }
    }
    $script:IndiceContexto = $script:MensajesGui.Count
    $ultimas = @($nuevas | Select-Object -Last 2)
    if (-not $ultimas.Count) { return '' }
    (($ultimas -join "`r`n`r`n") + "`r`n`r`n")
}

function Mostrar-CartelFinal {
    <#  La despedida en la ventana: lo que salio mal (o 'Listo'). #>
    param([int]$Codigo = 0)
    $graves = @($script:MensajesGui | Where-Object { $_.Tipo -in 'falla', 'aviso' })
    $lineas = if ($graves.Count) { $graves } else { @($script:MensajesGui) }
    $texto = (@($lineas | Select-Object -Last 6 | ForEach-Object { $_.Texto }) -join "`r`n`r`n")
    if ($Codigo -ne 0) {
        if ($texto) { $texto += "`r`n`r`n" }
        $texto += 'Si necesitás ayuda, mandale al dueño del servidor el archivo instalar-registro.txt (está en la carpeta del launcher y no tiene tu clave).'
    } elseif (-not $texto) {
        $texto = 'Listo.'
    }
    $titulo = if ($Codigo -ne 0) { 'Algo no salió bien' } else { 'Listo' }
    Mostrar-FinalMc -Titulo $titulo -Texto $texto -EsError ($Codigo -ne 0)
}

# Lo pone en $true arreglar-modpack.ps1 cuando lo abre este mismo launcher
# (-DesdeLauncher): ahi la ventana sigue siendo la del launcher, no hay que
# pedir ENTER para cerrarla.
$SinPausaAlSalir = $false

function Pausar-Y-Salir {
    param([int]$Codigo = 0)
    if ($script:UsarVentanas -and (Get-Command Mostrar-FinalMc -ErrorAction SilentlyContinue)) {
        $seMostro = $false
        try {
            if ($script:SinPausaAlSalir) { Terminar-Ventanas } else { Mostrar-CartelFinal -Codigo $Codigo }
            $seMostro = $true
        } catch {
            Escribir-Log "No pude mostrar el cartel final: $($_.Exception.Message)"
            Volver-AConsola
        }
        if ($seMostro) {
            Marcar-Lanzador 'fin'
            exit $Codigo
        }
    }
    Mostrar-Consola
    if (-not $script:SinPausaAlSalir) {
        Write-Host ''
        Read-Host 'Presioná ENTER para cerrar esta ventana' | Out-Null
    }
    Marcar-Lanzador 'fin'
    exit $Codigo
}

$LecturasSinEntrada = 0

function Leer-Linea {
    <#  Read-Host que nunca devuelve $null. Si la entrada del teclado se
        termino (Ctrl+Z, o la ventana no tiene teclado), Read-Host da $null y
        [string](Read-Host ...) TAMBIEN da $null (no ''): el .Trim() de
        despues reventaba con "No se puede llamar a un metodo en una
        expresion con valor NULL" (visto el 01/10/2026). Aca cuenta como
        ENTER; y si pasa muchas veces seguidas, corta con un mensaje claro en
        vez de quedarse preguntando para siempre. #>
    param([string]$Pregunta)
    # Si las ventanas siguen prendidas, la consola esta escondida: no se
    # puede preguntar ahi (quedaria colgado sin que nadie lo vea).
    if ($script:UsarVentanas) { Volver-AConsola }
    $r = Read-Host $Pregunta
    if ($null -ne $r) { $script:LecturasSinEntrada = 0; return [string]$r }
    $script:LecturasSinEntrada++
    Escribir-Log "Read-Host sin entrada ($script:LecturasSinEntrada seguidas): $Pregunta"
    if ($script:LecturasSinEntrada -ge 20) {
        throw 'Esta ventana no puede leer lo que escribís (se cortó la entrada del teclado). Cerrala y abrí JUGAR.bat de nuevo con doble clic.'
    }
    ''
}

# ================================================================== config ===

function Leer-ConfigCruda {
    <#  El config.json tal cual, aunque este incompleto ($null si no hay o no
        se puede leer). #>
    if (-not (Test-Path -LiteralPath $RutaConfig)) { return $null }
    try { Get-Content -LiteralPath $RutaConfig -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $null }
}

function Leer-Config {
    $c = Leer-ConfigCruda
    if (-not $c -or -not $c.PSObject.Properties['enlace'] -or -not $c.PSObject.Properties['nombre']) { return $null }
    if (-not $c.enlace -or -not $c.nombre) { return $null }
    $c
}

function Guardar-Config {
    param(
        [Parameter(Mandatory = $true)][string]$Enlace,
        [Parameter(Mandatory = $true)][string]$Nombre,
        [bool]$AvisoPirataMostrado = $false,
        [string]$NombreInstancia = '',
        # Memoria RAM (en GB) para ESTA computadora en particular, distinta
        # de la que pide el servidor.json del dueno: 0 significa "usar la
        # del dueno, no hay nada especial para esta PC". Se guarda local
        # porque un OutOfMemoryError depende de la maquina de cada amigo,
        # nunca del modpack (ver Ofrecer-AumentarRam).
        [int]$RamGB = 0,
        # Mods que el arreglador aparto en ESTA PC porque rompen el juego:
        # lista de {archivo, sha1}. Sync-ModsFtp los saltea mientras el
        # servidor.json siga teniendo ese mismo sha1 (ver Depurar-ModsExcluidos).
        [AllowEmptyCollection()][object[]]$ModsExcluidos = @(),
        # Mods que el arreglador AGREGO en esta PC en vez de sacar uno (una
        # dependencia que faltaba, o otra version del que rompia): lista de
        # {archivo, sha1, tamano, url, depende}. Ver Depurar-ModsAgregados.
        [AllowEmptyCollection()][object[]]$ModsAgregados = @(),
        # Lo que eligio el amigo de graficos: @{ Rendimiento; Shaders } (ver
        # Preguntar-Graficos). $null en uno = todavia no se le pregunto.
        $Graficos = $null
    )
    # Se parte del archivo que ya hay y se cambia solo lo que corresponde:
    # antes se armaba de cero con los campos conocidos y se perdia cualquier
    # otro (le paso a "enlaceLocal" cada vez que se guardaba algo).
    $actual = Leer-ConfigCruda
    $obj = if ($actual) { $actual } else { [pscustomobject]@{} }
    if ($actual -and $actual.PSObject.Properties['avisoPirataMostrado']) {
        $AvisoPirataMostrado = $AvisoPirataMostrado -or [bool]$actual.avisoPirataMostrado
    }
    $cambios = [ordered]@{ enlace = $Enlace; nombre = $Nombre; avisoPirataMostrado = $AvisoPirataMostrado }
    if ($PSBoundParameters.ContainsKey('NombreInstancia') -or -not $obj.PSObject.Properties['nombreInstancia']) { $cambios.nombreInstancia = $NombreInstancia }
    if ($PSBoundParameters.ContainsKey('RamGB') -or -not $obj.PSObject.Properties['ramGB']) { $cambios.ramGB = $RamGB }
    if ($PSBoundParameters.ContainsKey('ModsExcluidos')) { $cambios.modsExcluidos = @($ModsExcluidos) }
    if ($PSBoundParameters.ContainsKey('ModsAgregados')) { $cambios.modsAgregados = @($ModsAgregados) }
    if ($PSBoundParameters.ContainsKey('Graficos') -and $Graficos) {
        $g = [ordered]@{}
        if ($null -ne $Graficos.Rendimiento) { $g.rendimiento = [bool]$Graficos.Rendimiento }
        if ($null -ne $Graficos.Shaders) { $g.shaders = [bool]$Graficos.Shaders }
        if ($null -ne $Graficos['Dh']) { $g.dh = [bool]$Graficos['Dh'] }
        if ($null -ne $Graficos['DhDistancia']) { $g.dhDistancia = [int]$Graficos['DhDistancia'] }
        if ($null -ne $Graficos['Extras']) { $g.extras = [bool]$Graficos['Extras'] }
        $cambios.graficos = [pscustomobject]$g
    }
    foreach ($clave in $cambios.Keys) {
        $obj | Add-Member -NotePropertyName $clave -NotePropertyValue $cambios[$clave] -Force
    }
    # El enlace tiene la clave adentro. Se guarda ACA nomas, al lado del
    # launcher (nunca en el registro, nunca en pantalla, nunca en otro lado).
    ($obj | ConvertTo-Json -Depth 5) | Set-Content -LiteralPath $RutaConfig -Encoding UTF8
}

function Guardar-EnlaceLocal {
    <#  Anota en config.json la direccion del servidor en la red de casa (ver
        Buscar-ServidorEnCasa), sin tocar nada mas. Nunca tira error. #>
    param([Parameter(Mandatory = $true)][string]$EnlaceLocal)
    try {
        $obj = Leer-ConfigCruda
        if (-not $obj) { return }
        $obj | Add-Member -NotePropertyName enlaceLocal -NotePropertyValue $EnlaceLocal -Force
        ($obj | ConvertTo-Json -Depth 5) | Set-Content -LiteralPath $RutaConfig -Encoding UTF8
    } catch { Escribir-Log "No pude guardar la direccion de la red de casa: $($_.Exception.Message)" }
}

function Anotar-UltimaIpFtp {
    <#  Anota (en ultimaIpFtp) la IP publica por la que contesto el FTP: si
        algun dia el nombre fijo del servidor no resuelve, se prueba esa
        antes de decir que no contesta. La de la red de casa no se anota.
        Nunca tira error. #>
    param([Parameter(Mandatory = $true)][string]$EnlaceUsado)
    try {
        $ip = @(Get-IpsDeHost -NombreHost (ConvertFrom-EnlaceFtp -Enlace $EnlaceUsado).Host | Where-Object { -not (Test-IpPrivada $_) }) | Select-Object -First 1
        if (-not $ip) { return }
        $c = Leer-ConfigCruda
        if ($c -and $c.PSObject.Properties['ultimaIpFtp'] -and [string]$c.ultimaIpFtp -eq $ip) { return }
        Guardar-CampoConfig -Nombre 'ultimaIpFtp' -Valor $ip
    } catch { Escribir-Log "No pude anotar la ultima IP del FTP: $($_.Exception.Message)" }
}

function Get-UltimaIpFtp {
    $c = Leer-ConfigCruda
    if ($c -and $c.PSObject.Properties['ultimaIpFtp']) { return [string]$c.ultimaIpFtp }
    ''
}

function Get-EnlaceConUltimaIp {
    <#  Si el enlace usa un nombre (DuckDNS) y no contesta, el mismo enlace
        con la ultima IP que anduvo. '' si no hay, si el enlace ya es una IP,
        o si el nombre apunta justo a esa IP (probarla de nuevo no cambia
        nada). #>
    param([Parameter(Mandatory = $true)][string]$Enlace)
    $ultima = Get-UltimaIpFtp
    $ip = $null
    if (-not $ultima -or -not [System.Net.IPAddress]::TryParse($ultima, [ref]$ip)) { return '' }
    $d = $null
    try { $d = ConvertFrom-EnlaceFtp -Enlace $Enlace } catch { return '' }
    if ([System.Net.IPAddress]::TryParse($d.Host, [ref]$ip)) { return '' }
    if (@(Get-IpsDeHost -NombreHost $d.Host) -contains $ultima) { return '' }
    Cambiar-HostDeEnlace -Enlace $Enlace -IpNueva $ultima -Puerto $d.Puerto
}

function Guardar-CampoConfig {
    <#  Anota UN campo suelto en config.json (por ejemplo perfilOficial), sin
        tocar nada mas. Nunca tira error. #>
    param([Parameter(Mandatory = $true)][string]$Nombre, [Parameter(Mandatory = $true)]$Valor)
    try {
        $obj = Leer-ConfigCruda
        if (-not $obj) { return }
        $obj | Add-Member -NotePropertyName $Nombre -NotePropertyValue $Valor -Force
        ($obj | ConvertTo-Json -Depth 5) | Set-Content -LiteralPath $RutaConfig -Encoding UTF8
    } catch { Escribir-Log "No pude guardar $Nombre en config.json: $($_.Exception.Message)" }
}

function Completar-DireccionFaltante {
    <#  El panel del dueno a veces publica el servidor.json con "direccion" vacia
        (paso el 28/11/2026 al cambiar de server). En vez de no dejar jugar, usa
        la ultima direccion que se supo de este mismo servidor (la del
        servidor-guardado.json) y, si no hay, el nombre fijo de la entrega. En
        la casa del dueno no importa: ahi el juego entra por la red de casa.
        Completa el mismo objeto que recibe. Nunca tira error. #>
    param($Manifiesto)
    try {
        if (-not $Manifiesto) { return }
        if ($Manifiesto.PSObject.Properties['direccion'] -and [string]$Manifiesto.direccion) { return }
        $usar = ''
        $de = 'la última que se usó'
        if (Test-Path -LiteralPath $RutaManifiestoGuardado) {
            $g = Get-Content -LiteralPath $RutaManifiestoGuardado -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($g -and $g.PSObject.Properties['manifiesto'] -and $g.manifiesto -and $g.manifiesto.PSObject.Properties['direccion']) {
                $usar = [string]$g.manifiesto.direccion
            }
        }
        if (-not $usar -and $Manifiesto.PSObject.Properties['entrega'] -and $Manifiesto.entrega -and $Manifiesto.entrega.PSObject.Properties['host']) {
            $usar = [string]$Manifiesto.entrega.host
            $de = 'la del servidor de mods'
        }
        if (-not $usar) { return }
        $Manifiesto | Add-Member -NotePropertyName 'direccion' -NotePropertyValue $usar -Force
        Escribir-Log "El servidor.json vino sin direccion: uso $de ($usar)."
    } catch { }
}

function Guardar-ManifiestoLocal {
    <#  Copia del ultimo servidor.json que se bajo bien, al lado del
        launcher, para poder abrir el juego aunque la PC del dueno no
        conteste (ver Leer-ManifiestoGuardado). El servidor.json no tiene la
        clave del FTP adentro. Nunca tira error. #>
    param([Parameter(Mandatory = $true)]$Manifiesto, [Parameter(Mandatory = $true)][string]$Enlace)
    Completar-DireccionFaltante -Manifiesto $Manifiesto
    try {
        $carpetaFtp = (ConvertFrom-EnlaceFtp -Enlace $Enlace).Carpeta
        $obj = [ordered]@{ carpetaFtp = $carpetaFtp; guardado = (Get-Date -Format 'yyyy-MM-ddTHH:mm:ss'); manifiesto = $Manifiesto }
        [System.IO.File]::WriteAllText($RutaManifiestoGuardado, ($obj | ConvertTo-Json -Depth 12), (New-Object System.Text.UTF8Encoding($false)))
    } catch { Escribir-Log "No pude guardar la copia del servidor.json: $($_.Exception.Message)" }
}

function Leer-ManifiestoGuardado {
    <#  El servidor.json guardado, SOLO si es del mismo servidor que el
        enlace y si con eso ya hay una instalacion completa para abrir el
        juego (cargador y mods). Si no, $null. #>
    param([Parameter(Mandatory = $true)][string]$Enlace)
    if (-not (Test-Path -LiteralPath $RutaManifiestoGuardado)) { return $null }
    try {
        $g = Get-Content -LiteralPath $RutaManifiestoGuardado -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($g.carpetaFtp -ne (ConvertFrom-EnlaceFtp -Enlace $Enlace).Carpeta) { return $null }
        $m = $g.manifiesto
        Validar-Manifiesto -Manifiesto $m
        $carpeta = Join-Path $env:APPDATA ".minecraft-$($m.carpeta)"
        $versionId = Get-VersionIdJuego -Manifiesto $m
        if (-not (Test-Path -LiteralPath (Join-Path $carpeta "versions\$versionId\$versionId.json"))) { return $null }
        if (-not (Test-Path -LiteralPath (Join-Path $carpeta "versions\$($m.minecraft)\$($m.minecraft).json"))) { return $null }
        if (-not (Es-SinCargador -Manifiesto $m) -and -not @(Get-ChildItem -LiteralPath (Join-Path $carpeta 'mods') -Filter '*.jar' -ErrorAction SilentlyContinue).Count) { return $null }
        $m
    } catch { $null }
}

function Obtener-ModsExcluidos {
    <#  La lista modsExcluidos del config.json (siempre un array). #>
    param($Config)
    if (-not $Config -or -not $Config.PSObject.Properties['modsExcluidos'] -or -not $Config.modsExcluidos) { return @() }
    @($Config.modsExcluidos | Where-Object { $_ -and $_.PSObject.Properties['sha1'] -and $_.sha1 })
}

function Depurar-ModsExcluidos {
    <#  Separa los mods apartados por el arreglador en los que siguen
        vigentes (el servidor.json todavia tiene ese mismo sha1) y los que ya
        no hacen falta: el dueno los saco del FTP (aplico el arreglo) o subio
        otra version. Devuelve @{ Vigentes; Resueltos }. #>
    param([AllowEmptyCollection()][object[]]$Excluidos, [Parameter(Mandatory = $true)]$Manifiesto)
    $shaManifiesto = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    if ($Manifiesto.PSObject.Properties['entrega'] -and $Manifiesto.entrega) {
        foreach ($a in @($Manifiesto.entrega.archivos)) {
            if ($a -and $a.PSObject.Properties['sha1'] -and $a.sha1) { [void]$shaManifiesto.Add([string]$a.sha1) }
        }
    }
    $vigentes = @(); $resueltos = @()
    foreach ($x in @($Excluidos)) {
        if ($shaManifiesto.Contains([string]$x.sha1)) { $vigentes += $x } else { $resueltos += $x }
    }
    @{ Vigentes = $vigentes; Resueltos = $resueltos }
}

function Obtener-ModsAgregados {
    <#  La lista modsAgregados del config.json (siempre un array). #>
    param($Config)
    if (-not $Config -or -not $Config.PSObject.Properties['modsAgregados'] -or -not $Config.modsAgregados) { return @() }
    @($Config.modsAgregados | Where-Object { $_ -and $_.PSObject.Properties['sha1'] -and $_.sha1 -and $_.PSObject.Properties['archivo'] -and $_.archivo })
}

function Get-ShaDelManifiesto {
    param([Parameter(Mandatory = $true)]$Manifiesto)
    $set = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    if ($Manifiesto.PSObject.Properties['entrega'] -and $Manifiesto.entrega) {
        foreach ($a in @($Manifiesto.entrega.archivos)) {
            if ($a -and $a.PSObject.Properties['sha1'] -and $a.sha1) { [void]$set.Add([string]$a.sha1) }
        }
    }
    , $set
}

function Depurar-ModsAgregados {
    <#  Un mod agregado por el arreglador sigue haciendo falta mientras:
        - el servidor.json NO lo tenga (si ya lo tiene, el dueno aplico el
          arreglo y se baja como cualquier otro), y
        - el servidor.json siga teniendo los mods por los que se agrego
          ("depende": el que pedia esa dependencia, o la version vieja que
          reemplaza). Si el dueno cambio esos, el pack es otro y el agregado
          ya no corresponde.
        Devuelve @{ Vigentes; Resueltos }. #>
    param([AllowEmptyCollection()][object[]]$Agregados, [Parameter(Mandatory = $true)]$Manifiesto)
    $shaManifiesto = Get-ShaDelManifiesto -Manifiesto $Manifiesto
    $vigentes = @(); $resueltos = @()
    foreach ($x in @($Agregados)) {
        $sigue = -not $shaManifiesto.Contains([string]$x.sha1)
        if ($sigue -and $x.PSObject.Properties['depende']) {
            foreach ($s in @($x.depende)) { if ($s -and -not $shaManifiesto.Contains([string]$s)) { $sigue = $false; break } }
        }
        if ($sigue) { $vigentes += $x } else { $resueltos += $x }
    }
    @{ Vigentes = $vigentes; Resueltos = $resueltos }
}

function Asegurar-ModsAgregados {
    <#  Que los mods agregados por el arreglador esten en la carpeta (por si
        se borraron). Solo se bajan de cdn.modrinth.com y con el sha1
        anotado. Nunca tira error: si no se puede, avisa. #>
    param([AllowEmptyCollection()][object[]]$Agregados, [Parameter(Mandatory = $true)][string]$CarpetaMods)
    foreach ($x in @($Agregados)) {
        $nombre = Split-Path -Leaf ([string]$x.archivo)
        $ruta = Join-Path $CarpetaMods $nombre
        if ((Test-Path -LiteralPath $ruta) -and (Get-HashDeArchivo -Ruta $ruta) -eq ([string]$x.sha1).ToLower()) { continue }
        $url = if ($x.PSObject.Properties['url']) { [string]$x.url } else { '' }
        if ($url -notmatch '^https://cdn\.modrinth\.com/') {
            Advertencia "Falta $nombre (lo había agregado el arreglador) y no tengo de dónde bajarlo. Si el juego falla, corré ARREGLAR.bat."
            continue
        }
        try {
            $tam = if ($x.PSObject.Properties['tamano']) { [long]$x.tamano } else { [long]0 }
            Get-ArchivoHttp -Url $url -Destino $ruta -Hash ([string]$x.sha1) -Tamano $tam
        } catch {
            Advertencia "No pude bajar $nombre (lo había agregado el arreglador): $($_.Exception.Message)"
        }
    }
}

# ============================================================ pedir datos ===

function Validar-NombreJugador {
    param([string]$Nombre)
    $Nombre -match '^[A-Za-z0-9_]{1,16}$'
}

function Limpiar-Enlace {
    <#  Lo que suele venir pegado alrededor del enlace cuando se copia de
        WhatsApp/Discord: espacios, comillas, <...> o `...`. #>
    param([string]$Texto)
    if (-not $Texto) { return '' }
    $Texto.Trim().Trim('"', "'", '<', '>', '`', ' ')
}

function Probar-Enlace {
    <#  $null si el enlace sirve; si no, el motivo en criollo. #>
    param([string]$Enlace)
    if ($Enlace -match '^https?://') {
        return 'Ese es el enlace viejo (http). El dueño ahora reparte los mods por FTP: pedile el enlace nuevo, el que empieza con ftp://'
    }
    if ($Enlace -notmatch '^ftp://') {
        return 'Ese enlace no empieza con ftp://. Fijate que lo hayas copiado entero y volvé a intentar.'
    }
    try { [void](ConvertFrom-EnlaceFtp -Enlace $Enlace) } catch { return $_.Exception.Message }
    $null
}

function Cancelar-Y-Salir {
    <#  Para cuando la persona cierra una ventana que no se puede saltear. #>
    Info 'Cancelaste: cierro el launcher. Cuando quieras, abrilo de nuevo.'
    $script:SinPausaAlSalir = $true
    Pausar-Y-Salir 0
}

function Pedir-Enlace {
    param([string]$Actual = '')
    if ($script:UsarVentanas) {
        try {
            $r = Mostrar-PedirTexto -Encabezado 'ENLACE DEL SERVIDOR' -Pregunta 'Pegá acá el enlace que te pasó el dueño del servidor (empieza con ftp://)' -Validar { param($t) Probar-Enlace (Limpiar-Enlace $t) }
            if ($null -ne $r) { return (Limpiar-Enlace $r) }
            if ($Actual) { return $Actual }
            Cancelar-Y-Salir
        } catch {
            Escribir-Log "La ventana del enlace fallo, sigo por la consola: $($_.Exception.Message)"
            Volver-AConsola
        }
    }
    while ($true) {
        $enlace = Limpiar-Enlace (Leer-Linea 'Pegá acá el enlace que te pasó el dueño del servidor (empieza con ftp://)')
        $problema = Probar-Enlace $enlace
        if ($problema) { Advertencia $problema; continue }
        return $enlace
    }
}

function Pedir-NombreJugador {
    param([string]$Actual = '')
    if ($script:UsarVentanas) {
        try {
            $r = Mostrar-PedirTexto -Encabezado 'TU NOMBRE' -Valor $Actual -Pregunta 'Escribí el nombre con el que querés jugar. Solo letras, números y guion bajo (hasta 16). Los demás te ven con ese nombre y tu progreso queda con él: usá siempre el mismo.' -Validar { param($t) if (Validar-NombreJugador $t.Trim()) { $null } else { 'El nombre solo puede tener letras, números y guion bajo, y hasta 16 caracteres.' } }
            if ($null -ne $r) { return $r.Trim() }
            if ($Actual) { return $Actual }
            Cancelar-Y-Salir
        } catch {
            Escribir-Log "La ventana del nombre fallo, sigo por la consola: $($_.Exception.Message)"
            Volver-AConsola
        }
    }
    while ($true) {
        $nombre = (Leer-Linea 'Escribí el nombre con el que querés jugar (solo letras, números y guion bajo; los demás te van a ver con ese nombre y tu progreso queda con él: usá siempre el mismo)')
        $nombre = $nombre.Trim()
        if (Validar-NombreJugador $nombre) { return $nombre }
        Advertencia 'El nombre solo puede tener letras, números y guion bajo, y hasta 16 caracteres. Probá de nuevo.'
    }
}

function Pedir-NombreInstancia {
    <#  Nombre con el que va a aparecer esta instalacion en el launcher de
        Minecraft (el perfil) y en el acceso directo del escritorio. Si el
        jugador no escribe nada, se usa el nombre del servidor tal cual. #>
    param([Parameter(Mandatory = $true)][string]$NombrePorDefecto)
    # Con las ventanas no se pregunta: queda el nombre del servidor.
    if ($script:UsarVentanas) { return $NombrePorDefecto }
    $nombre = (Leer-Linea "Cómo le querés poner a esta instalación? (ENTER para dejarla como '$NombrePorDefecto')")
    $nombre = $nombre.Trim()
    if (-not $nombre) { return $NombrePorDefecto }
    if ($nombre.Length -gt 40) { $nombre = $nombre.Substring(0, 40) }
    $nombre
}

function Validar-Manifiesto {
    <#  Revisa que el servidor.json tenga todo lo que este launcher necesita
        ANTES de usarlo. Sin esto, a un manifiesto incompleto lo agarraria
        mas adelante el modo estricto de PowerShell con un error tecnico en
        ingles (algo como "property cannot be found") que a un amigo no le
        dice nada de nada. #>
    param([Parameter(Mandatory = $true)]$Manifiesto)

    function Existe($obj, $prop) {
        $obj -and $obj.PSObject.Properties[$prop] -and $null -ne $obj.$prop -and $obj.$prop -ne ''
    }

    # "formato" es la version del protocolo del enlace: si falta vale 1. Uno mas
    # nuevo puede traer cosas que este launcher no entiende: mejor frenar y decirlo.
    if (Existe $Manifiesto 'formato') {
        $formato = 0.0
        if (-not [double]::TryParse(([string]$Manifiesto.formato).Trim(), [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$formato) -or $formato -gt 1) {
            throw "Este servidor usa una versión más nueva del protocolo (formato $($Manifiesto.formato)): actualizá el launcher y volvé a entrar."
        }
    }

    $sinCargador = Es-SinCargador -Manifiesto $Manifiesto
    if ($sinCargador) {
        # Minecraft sin mods: "cargadorNombre" y "version" no dicen nada;
        # si no vienen, se completan para los mensajes.
        if (-not (Existe $Manifiesto 'cargadorNombre')) { $Manifiesto | Add-Member -NotePropertyName 'cargadorNombre' -NotePropertyValue 'Minecraft sin mods' -Force }
        if (-not (Existe $Manifiesto 'version') -and (Existe $Manifiesto 'minecraft')) { $Manifiesto | Add-Member -NotePropertyName 'version' -NotePropertyValue ([string]$Manifiesto.minecraft) -Force }
    }

    $faltan = New-Object System.Collections.Generic.List[string]
    foreach ($campo in @('nombre', 'minecraft', 'cargadorNombre', 'version', 'carpeta', 'direccion', 'java', 'ram')) {
        if (-not (Existe $Manifiesto $campo)) { $faltan.Add($campo) }
    }
    if (-not $Manifiesto.PSObject.Properties['pirata']) { $faltan.Add('pirata') }

    # El panel publica el instalador del cargador en su FTP como entrega.cargador
    # = {archivo, sha1, tamano, versionId} (null en Fabric, Quilt y vanilla).
    $cargadorFtp = Get-CargadorFtp -Manifiesto $Manifiesto
    if ($cargadorFtp -and -not $sinCargador) {
        # lo que falte en "instalador" se completa con lo de entrega.cargador
        if (-not $Manifiesto.PSObject.Properties['instalador'] -or -not $Manifiesto.instalador) {
            $Manifiesto | Add-Member -NotePropertyName 'instalador' -NotePropertyValue ([pscustomobject]@{}) -Force
        }
        foreach ($k in @('versionId', 'sha1')) {
            if (-not (Existe $Manifiesto.instalador $k) -and (Existe $cargadorFtp $k)) {
                $Manifiesto.instalador | Add-Member -NotePropertyName $k -NotePropertyValue ([string]$cargadorFtp.$k) -Force
            }
        }
    }

    if ($sinCargador) {
        # Sin cargador no hay instalador que correr.
    } elseif (-not $Manifiesto.PSObject.Properties['instalador'] -or -not $Manifiesto.instalador) {
        $faltan.Add('instalador')
    } else {
        if (-not (Existe $Manifiesto.instalador 'versionId')) { $faltan.Add('instalador.versionId') }
        if (-not (Existe $Manifiesto.instalador 'sha1')) { $faltan.Add('instalador.sha1') }
        if (-not (Existe $Manifiesto.instalador 'url') -and -not (Existe $Manifiesto.instalador 'ftpArchivo') -and -not $cargadorFtp) {
            $faltan.Add('instalador.url o instalador.ftpArchivo o entrega.cargador')
        }
    }

    if ($faltan.Count -gt 0) {
        throw "El servidor.json del dueño del servidor está incompleto (le falta: $($faltan -join ', ')). Avisale para que lo revise."
    }
}

function Get-CargadorFtp {
    <#  entrega.cargador del servidor.json si trae "archivo" (el instalador del
        cargador en el FTP del panel); si no, $null. #>
    param([Parameter(Mandatory = $true)]$Manifiesto)
    if (-not $Manifiesto.PSObject.Properties['entrega'] -or -not $Manifiesto.entrega) { return $null }
    if (-not $Manifiesto.entrega.PSObject.Properties['cargador'] -or -not $Manifiesto.entrega.cargador) { return $null }
    $c = $Manifiesto.entrega.cargador
    if (-not $c.PSObject.Properties['archivo'] -or -not ([string]$c.archivo).Trim()) { return $null }
    $c
}

# Servidores a los que se entra con el Minecraft de siempre, sin mods: Paper
# y parecidos (plugins del lado del servidor, como Geyser para los de
# Bedrock) o un vanilla. Ahi no hay instalador ni mods que bajar.
$CargadoresSinMods = @('vanilla', 'paper', 'purpur', 'spigot', 'bukkit', 'folia', 'ninguno', 'none')

function Es-SinCargador {
    param([Parameter(Mandatory = $true)]$Manifiesto)
    if (-not $Manifiesto.PSObject.Properties['cargador'] -or -not $Manifiesto.cargador) { return $false }
    $script:CargadoresSinMods -contains ([string]$Manifiesto.cargador).Trim().ToLower()
}

function Get-VersionIdJuego {
    <#  La version que se abre: la del cargador (ej "neoforge-21.1.250"), o
        la de Minecraft mismo si el servidor es sin mods. #>
    param([Parameter(Mandatory = $true)]$Manifiesto)
    if (Es-SinCargador -Manifiesto $Manifiesto) { return [string]$Manifiesto.minecraft }
    [string]$Manifiesto.instalador.versionId
}

# ============================================================== assets ===

function Get-CarpetaAssets {
    <#  Los assets (texturas y sonidos de Minecraft, ~700 MB) van en UNA
        carpeta para todas las casas, como hace el launcher oficial: cada
        objeto se guarda por su hash, asi que nunca chocan entre versiones.
        Antes cada casa tenia su copia (en esta PC eran ~4 GB repetidos). #>
    Join-Path (Join-Path ([Environment]::GetFolderPath('ApplicationData')) '.treehouse-comun') 'assets'
}

# ============================================================ hashes/red ===

# Memoria de hashes: si el archivo tiene el mismo tamaño y la misma fecha que la
# última vez, no se vuelve a leer entero (con 256 mods + librerías eran ~25 s en
# cada arranque). Vive en LOCALAPPDATA, carpeta treehouse, archivo cache-hashes.tsv.
$script:CacheHashes = $null
$script:CacheHashesNuevos = 0
$script:CacheHashesUsadas = $null

function Get-RutaCacheHashes {
    Join-Path (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'treehouse') 'cache-hashes.tsv'
}

function Cargar-CacheHashes {
    if ($null -ne $script:CacheHashes) { return }
    $script:CacheHashes = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([StringComparer]::OrdinalIgnoreCase)
    $script:CacheHashesUsadas = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    try {
        $ruta = Get-RutaCacheHashes
        if ([System.IO.File]::Exists($ruta)) {
            foreach ($l in [System.IO.File]::ReadAllLines($ruta)) {
                $i = $l.LastIndexOf([char]9)
                if ($i -gt 0) { $script:CacheHashes[$l.Substring(0, $i)] = $l.Substring($i + 1) }
            }
        }
    } catch { }
}

function Guardar-CacheHashes {
    if (-not $script:CacheHashesNuevos -or $null -eq $script:CacheHashes) { return }
    $tmp = $null
    try {
        $ruta = Get-RutaCacheHashes
        $carpeta = [System.IO.Path]::GetDirectoryName($ruta)
        if (-not [System.IO.Directory]::Exists($carpeta)) { [void][System.IO.Directory]::CreateDirectory($carpeta) }
        # que no crezca para siempre: pasado el tope quedan solo las de esta vuelta
        $claves = if ($script:CacheHashes.Count -gt 60000) { @($script:CacheHashesUsadas) } else { @($script:CacheHashes.Keys) }
        $lineas = foreach ($k in $claves) { $k + [char]9 + $script:CacheHashes[$k] }
        # temporal propio de este proceso: dos motores a la vez (dos casas) no se pisan
        $tmp = "$ruta.$PID.tmp"
        [System.IO.File]::WriteAllLines($tmp, [string[]]$lineas)
        if ([System.IO.File]::Exists($ruta)) { [System.IO.File]::Delete($ruta) }
        [System.IO.File]::Move($tmp, $ruta)
        $script:CacheHashesNuevos = 0
    } catch {
        try { if ($tmp -and [System.IO.File]::Exists($tmp)) { [System.IO.File]::Delete($tmp) } } catch { }
    }
}

function Get-HashDeArchivo {
    param(
        [Parameter(Mandatory = $true)][string]$Ruta,
        [ValidateSet('SHA1', 'SHA256')][string]$Algoritmo = 'SHA1'
    )
    $info = New-Object System.IO.FileInfo $Ruta
    $clave = $null
    if ($info.Exists) {
        Cargar-CacheHashes
        $clave = $Algoritmo + '|' + $info.FullName + '|' + $info.Length + '|' + $info.LastWriteTimeUtc.Ticks
        $guardado = $null
        if ($script:CacheHashes.TryGetValue($clave, [ref]$guardado)) { [void]$script:CacheHashesUsadas.Add($clave); return $guardado }
    }
    $proveedor = if ($Algoritmo -eq 'SHA256') { [System.Security.Cryptography.SHA256]::Create() } else { [System.Security.Cryptography.SHA1]::Create() }
    $flujo = [System.IO.File]::OpenRead($Ruta)
    try { $bytes = $proveedor.ComputeHash($flujo) } finally { $flujo.Dispose(); $proveedor.Dispose() }
    $hex = [System.BitConverter]::ToString($bytes).Replace('-', '').ToLowerInvariant()
    if ($clave) { $script:CacheHashes[$clave] = $hex; [void]$script:CacheHashesUsadas.Add($clave); $script:CacheHashesNuevos++ }
    $hex
}

function Leer-EsperaPedida {
    <#  Cuantos segundos pide esperar el servidor antes de volver a pedirle
        algo (0 si no pide nada). Se miran los encabezados de la respuesta:
        "Retry-After" (segundos o fecha, el estandar para 429/503; lo usa la
        CDN de Mojang) y "X-Ratelimit-Reset" (Modrinth: segundos hasta que se
        renueva el cupo de 300 pedidos por minuto). Sin esto, ante un "pará
        un poco" se reintentaba enseguida y se empeoraba el bloqueo. #>
    param($Respuesta)
    if (-not $Respuesta) { return 0 }
    try {
        $valor = [string]$Respuesta.Headers['Retry-After']
        if ($valor) {
            $segundos = 0
            if ([int]::TryParse($valor.Trim(), [ref]$segundos)) { return [Math]::Max(0, $segundos) }
            $fecha = [DateTime]::MinValue
            if ([DateTime]::TryParse($valor, [ref]$fecha)) { return [Math]::Max(0, [int][Math]::Ceiling(($fecha.ToUniversalTime() - [DateTime]::UtcNow).TotalSeconds)) }
        }
        $valor = [string]$Respuesta.Headers['X-Ratelimit-Reset']
        if ($valor) {
            $segundos = 0
            if ([int]::TryParse($valor.Trim(), [ref]$segundos)) { return [Math]::Max(1, $segundos) }
        }
    } catch {}
    0
}

function Get-EsperaSiEstaSaturado {
    <#  Si la excepcion es un 429 (demasiados pedidos) o 503 (servidor
        ocupado), cuantos segundos esperar antes de reintentar: lo que diga
        el encabezado, o $PorDefecto si no dice. $null si es otro error. #>
    param($Falla, [int]$PorDefecto = 10)
    $web = Buscar-WebException -Falla $Falla
    if (-not $web -or -not $web.Response) { return $null }
    $codigo = 0
    try { $codigo = [int]$web.Response.StatusCode } catch { return $null }
    if ($codigo -ne 429 -and $codigo -ne 503) { return $null }
    $espera = Leer-EsperaPedida -Respuesta $web.Response
    if ($espera -le 0) { $espera = $PorDefecto }
    [Math]::Min($espera, 120)
}

$CupoApi = @{}
$CacheApi = @{}

function Invoke-ApiJson {
    <#  Todos los pedidos a APIs (Adoptium, Mojang, Modrinth) pasan por aca,
        para no saturarlas:
        - Lee los encabezados de cupo de cada respuesta (X-Ratelimit-Remaining
          y X-Ratelimit-Reset; Modrinth da 300 pedidos por minuto por IP) y,
          si quedan pocos, espera a que se renueve ANTES de pedir otro.
        - Ante 429/503 espera lo que diga Retry-After / X-Ratelimit-Reset.
        - Los GET se guardan en memoria: la misma consulta no se repite.
        Devuelve el JSON ya convertido. #>
    param(
        [Parameter(Mandatory = $true)][string]$Url,
        [ValidateSet('GET', 'POST')][string]$Metodo = 'GET',
        [string]$Cuerpo = '',
        [int]$Timeout = 30
    )
    $clave = "$Metodo $Url $Cuerpo"
    if ($CacheApi.ContainsKey($clave)) { return $CacheApi[$clave] }
    $servidor = ([System.Uri]$Url).Host

    for ($intento = 1; $intento -le 4; $intento++) {
        $cupo = $CupoApi[$servidor]
        if ($cupo -and $cupo.Restantes -le 3 -and $cupo.RenuevaEn -gt [DateTime]::UtcNow) {
            $espera = [int][Math]::Ceiling(($cupo.RenuevaEn - [DateTime]::UtcNow).TotalSeconds) + 1
            Info "Espero $espera s para no saturar $servidor (límite de pedidos por minuto)..."
            Start-Sleep -Seconds ([Math]::Min($espera, 120))
        }
        $resp = $null
        try {
            $req = [System.Net.HttpWebRequest]::Create($Url)
            $req.Method = $Metodo
            $req.Timeout = $Timeout * 1000
            $req.UserAgent = 'launcher-de-los-amigos/1.0'
            $req.Accept = 'application/json'
            $req.AutomaticDecompression = [System.Net.DecompressionMethods]::GZip -bor [System.Net.DecompressionMethods]::Deflate
            if ($Metodo -eq 'POST') {
                $bytes = [System.Text.Encoding]::UTF8.GetBytes($Cuerpo)
                $req.ContentType = 'application/json'
                $req.ContentLength = $bytes.Length
                $flujo = $req.GetRequestStream()
                try { $flujo.Write($bytes, 0, $bytes.Length) } finally { $flujo.Dispose() }
            }
            $resp = $req.GetResponse()
            Anotar-CupoApi -Servidor $servidor -Respuesta $resp
            $lector = New-Object System.IO.StreamReader($resp.GetResponseStream(), [System.Text.Encoding]::UTF8)
            try { $texto = $lector.ReadToEnd() } finally { $lector.Dispose() }
            $datos = $texto | ConvertFrom-Json
            if ($Metodo -eq 'GET' -or $Url -match 'version_files') { $CacheApi[$clave] = $datos }
            return $datos
        } catch {
            $web = Buscar-WebException -Falla $_.Exception
            if ($web -and $web.Response) { Anotar-CupoApi -Servidor $servidor -Respuesta $web.Response }
            $espera = Get-EsperaSiEstaSaturado -Falla $_.Exception -PorDefecto (5 * $intento)
            if ($null -ne $espera -and $intento -lt 4) {
                Escribir-Log "$servidor pidio esperar $espera s (intento $intento)."
                Info "$servidor pide esperar $espera s para no saturarlo..."
                Start-Sleep -Seconds $espera
                continue
            }
            throw
        } finally {
            if ($resp) { $resp.Close() }
        }
    }
}

function Anotar-CupoApi {
    param([string]$Servidor, $Respuesta)
    try {
        $restantes = [string]$Respuesta.Headers['X-Ratelimit-Remaining']
        $renueva = [string]$Respuesta.Headers['X-Ratelimit-Reset']
        if (-not $restantes) { return }
        $n = 0; $s = 0
        [void][int]::TryParse($restantes, [ref]$n)
        [void][int]::TryParse($renueva, [ref]$s)
        $CupoApi[$Servidor] = @{ Restantes = $n; RenuevaEn = [DateTime]::UtcNow.AddSeconds([Math]::Max(1, $s)) }
    } catch {}
}

function Get-PistaRed {
    <#  Para sumarle al mensaje de un error de internet: que hacer, en
        criollo (con un espacio adelante), o '' si no es de esos. #>
    param([Parameter(Mandatory = $true)]$Falla)
    $we = Buscar-WebException -Falla $Falla
    if (-not $we) {
        # Sin WebException: la conexion segura pudo fallar mas abajo.
        $e = $Falla
        if ($e -is [System.Management.Automation.ErrorRecord]) { $e = $e.Exception }
        while ($null -ne $e) {
            if ($e -is [System.Security.Authentication.AuthenticationException]) {
                return ' Casi siempre es la fecha y hora de la PC mal puestas: corregilas (clic derecho en el reloj > Ajustar fecha y hora > automática) y volvé a abrir.'
            }
            $e = $e.InnerException
        }
        return ''
    }
    switch ([string]$we.Status) {
        'TrustFailure' { return ' Casi siempre es la fecha y hora de la PC mal puestas: corregilas (clic derecho en el reloj > Ajustar fecha y hora > automática) y volvé a abrir.' }
        'SecureChannelFailure' { return ' Casi siempre es la fecha y hora de la PC mal puestas (corregilas: clic derecho en el reloj > Ajustar fecha y hora > automática), o un antivirus que revisa las conexiones seguras.' }
        'NameResolutionFailure' { return ' Parece que no hay internet: fijate la conexión y volvé a abrir.' }
        'ConnectFailure' { return ' Fijate que tengas internet y volvé a abrir.' }
        'Timeout' { return ' Internet anda muy lento o se cortó: volvé a abrir, sigue donde quedó.' }
        'ConnectionClosed' { return ' Se cortó internet a la mitad: volvé a abrir, sigue donde quedó.' }
        'ReceiveFailure' { return ' Se cortó internet a la mitad: volvé a abrir, sigue donde quedó.' }
        'SendFailure' { return ' Se cortó internet a la mitad: volvé a abrir, sigue donde quedó.' }
        'KeepAliveFailure' { return ' Se cortó internet a la mitad: volvé a abrir, sigue donde quedó.' }
        'ProtocolError' {
            $codigo = 0
            try { $codigo = [int]$we.Response.StatusCode } catch {}
            if ($codigo -eq 429 -or $codigo -eq 503) { return ' Ese servidor de descargas está saturado ahora: probá de nuevo en unos minutos.' }
        }
    }
    ''
}

function Get-ArchivoHttp {
    <#  Baja un archivo por http(s), con reintentos, resumen (Range) y
        verificacion de hash. Igual de estricta que Get-ArchivoFtp: si el
        hash no da, lo borra y prueba de nuevo. #>
    param(
        [Parameter(Mandatory = $true)][string]$Url,
        [Parameter(Mandatory = $true)][string]$Destino,
        [string]$Hash = '',
        [ValidateSet('SHA1', 'SHA256')][string]$Algoritmo = 'SHA1',
        [long]$Tamano = 0,
        [int]$Intentos = 3,
        [scriptblock]$Progreso = $null
    )
    $carpetaDestino = Split-Path -Parent $Destino
    if ($carpetaDestino -and -not (Test-Path -LiteralPath $carpetaDestino)) {
        New-Item -ItemType Directory -Path $carpetaDestino -Force | Out-Null
    }

    $esperasPorSaturacion = 0
    for ($intento = 1; $intento -le $Intentos; $intento++) {
        $desde = 0
        if (Test-Path -LiteralPath $Destino) {
            $ya = (Get-Item -LiteralPath $Destino).Length
            if ($Tamano -gt 0 -and $ya -eq $Tamano) {
                if (-not $Hash -or (Get-HashDeArchivo -Ruta $Destino -Algoritmo $Algoritmo) -eq $Hash.ToLower()) { return }
                Remove-Item -LiteralPath $Destino -Force
            } elseif ($Tamano -gt 0 -and $ya -gt $Tamano) {
                Remove-Item -LiteralPath $Destino -Force
            } elseif ($Tamano -le 0 -and $ya -gt 0 -and $Hash) {
                if ((Get-HashDeArchivo -Ruta $Destino -Algoritmo $Algoritmo) -eq $Hash.ToLower()) { return }
                Remove-Item -LiteralPath $Destino -Force
            } else {
                $desde = $ya
            }
        }

        $resp = $null; $entrada = $null; $salida = $null
        try {
            $req = [System.Net.HttpWebRequest]::Create($Url)
            $req.Method = 'GET'
            $req.Timeout = 30000
            $req.ReadWriteTimeout = 180000
            $req.UserAgent = 'launcher-de-los-amigos/1.0'
            $req.AllowAutoRedirect = $true
            if ($desde -gt 0) { $req.AddRange($desde) }

            $resp = $req.GetResponse()
            $entrada = $resp.GetResponseStream()
            $modo = [System.IO.FileMode]::Create
            $llevaDesde = 0
            if ($desde -gt 0 -and $resp -is [System.Net.HttpWebResponse] -and $resp.StatusCode -eq [System.Net.HttpStatusCode]::PartialContent) {
                $modo = [System.IO.FileMode]::Append
                $llevaDesde = $desde
            }
            $salida = New-Object System.IO.FileStream($Destino, $modo, [System.IO.FileAccess]::Write)

            $buffer = New-Object byte[] 65536
            $llevados = $llevaDesde
            while ($true) {
                $leidos = $entrada.Read($buffer, 0, $buffer.Length)
                if ($leidos -le 0) { break }
                $salida.Write($buffer, 0, $leidos)
                $llevados += $leidos
                if ($Progreso) { & $Progreso $llevados }
            }
            # Si se corta internet a la mitad, a veces el stream termina "bien"
            # (sin error) pero incompleto. Antes eso se tomaba como archivo
            # danado y se tiraba entero; asi queda como corte y la vuelta
            # siguiente sigue desde donde quedo (Range).
            $esperado = if ($resp.ContentLength -gt 0) { $llevaDesde + $resp.ContentLength } else { $Tamano }
            if ($esperado -gt 0 -and $llevados -lt $esperado) {
                throw (New-Object System.IO.IOException("Se cortó la descarga a la mitad ($llevados de $esperado bytes)."))
            }
        } catch {
            if ($salida) { $salida.Dispose(); $salida = $null }
            # Disco lleno, antivirus...: reintentar no sirve, se avisa ya.
            $local = Get-ProblemaLocal -Falla $_.Exception
            if ($local) { throw $local }
            # "Pará un poco" (429/503): se espera lo que pide y no cuenta
            # como intento fallido (hasta 5 veces, para no quedar colgado).
            $espera = Get-EsperaSiEstaSaturado -Falla $_.Exception -PorDefecto (5 * $intento)
            if ($null -ne $espera -and $esperasPorSaturacion -lt 5) {
                $esperasPorSaturacion++
                Escribir-Log "El servidor de descargas pidio esperar $espera s ($Url)."
                Start-Sleep -Seconds $espera
                $intento--
                continue
            }
            if ($intento -ge $Intentos) {
                # El mensaje de la WebException, no el de la envoltura de
                # PowerShell ("Excepcion al llamar a GetResponse...").
                $we = Buscar-WebException -Falla $_.Exception
                $detalle = if ($we) { $we.Message } else { $_.Exception.Message }
                throw "No pude bajar $(Split-Path -Leaf $Destino): $detalle$(Get-PistaRed -Falla $_.Exception)"
            }
            Start-Sleep -Seconds (2 * $intento)
            continue
        } finally {
            if ($salida) { $salida.Dispose() }
            if ($entrada) { $entrada.Dispose() }
            if ($resp) { $resp.Close() }
        }

        if (-not $Hash) { return }
        if ((Get-HashDeArchivo -Ruta $Destino -Algoritmo $Algoritmo) -eq $Hash.ToLower()) { return }

        Remove-Item -LiteralPath $Destino -Force -ErrorAction SilentlyContinue
        if ($intento -ge $Intentos) {
            throw "El archivo $(Split-Path -Leaf $Destino) llegó dañado tres veces seguidas. Probá más tarde."
        }
        Start-Sleep -Seconds (2 * $intento)
    }
}

function Mostrar-Progreso {
    param([string]$Etiqueta, [int]$Numero, [int]$Total, [long]$Bytes = 0, [long]$BytesTotal = 0)
    $texto = "  bajando $Etiqueta ($Numero de $Total)"
    if ($BytesTotal -gt 0) {
        $texto += " - $([math]::Round($Bytes/1MB,1)) MB de $([math]::Round($BytesTotal/1MB,1)) MB"
    }
    if ($script:ProgresoActivo -and (Test-ProgresoMcActivo) -and [string]$script:McProg.Estado.Modo -eq 'trabajo') {
        $fraccion = if ($BytesTotal -gt 0) { [math]::Min(1.0, [double]$Bytes / [double]$BytesTotal) } else { 0.0 }
        $porcentaje = if ($Total -gt 0) { (([double]$Numero - 1) + $fraccion) / [double]$Total * 100 } else { -1 }
        Actualizar-ProgresoMc -Detalle $texto.Trim() -Porc $porcentaje
    }
    Write-Host "`r$texto".PadRight(100) -NoNewline
}

# ==================================================================== java ===

function Obtener-VersionJava {
    <#  OJO: nunca "java -version 2>&1" con $ErrorActionPreference='Stop' -
        eso tira NativeCommandError en Windows PowerShell 5.1 (ver
        mods-por-ftp.ps1). Por eso se manda la salida a un archivo. #>
    param([Parameter(Mandatory = $true)][string]$RutaJava)
    if (-not (Test-Path -LiteralPath $RutaJava)) { return $null }
    $tempErr = [System.IO.Path]::GetTempFileName()
    $tempOut = [System.IO.Path]::GetTempFileName()
    try {
        $p = Start-Process -FilePath $RutaJava -ArgumentList '-version' -NoNewWindow -Wait -PassThru `
            -RedirectStandardError $tempErr -RedirectStandardOutput $tempOut -ErrorAction SilentlyContinue
        $texto = ''
        if (Test-Path -LiteralPath $tempErr) { $texto = Get-Content -LiteralPath $tempErr -Raw -ErrorAction SilentlyContinue }
        if (-not $texto) { $texto = Get-Content -LiteralPath $tempOut -Raw -ErrorAction SilentlyContinue }
        if ($texto -match 'version\s+"1\.(\d+)') { return [int]$Matches[1] }
        if ($texto -match 'version\s+"(\d+)') { return [int]$Matches[1] }
        $null
    } catch { $null } finally {
        Remove-Item -LiteralPath $tempErr, $tempOut -Force -ErrorAction SilentlyContinue
    }
}

function Buscar-Java {
    param([Parameter(Mandatory = $true)][int]$Minimo)
    $candidatos = New-Object System.Collections.Generic.List[string]

    try {
        $delPath = Get-Command java.exe -ErrorAction SilentlyContinue
        if ($delPath) { $candidatos.Add($delPath.Source) }
    } catch { }
    if ($env:JAVA_HOME) { $candidatos.Add((Join-Path $env:JAVA_HOME 'bin\java.exe')) }

    $carpetasComunes = @(
        "$env:ProgramFiles\Eclipse Adoptium\*\bin\java.exe",
        "$env:ProgramFiles\Java\*\bin\java.exe",
        "${env:ProgramFiles(x86)}\Java\*\bin\java.exe",
        "$env:LOCALAPPDATA\Programs\Eclipse Adoptium\*\bin\java.exe",
        "$env:ProgramFiles\Microsoft\jdk-*\bin\java.exe"
    )
    foreach ($patron in $carpetasComunes) {
        try {
            Get-Item -Path $patron -ErrorAction SilentlyContinue | ForEach-Object { $candidatos.Add($_.FullName) }
        } catch { }
    }

    foreach ($ruta in ($candidatos | Select-Object -Unique)) {
        if (-not (Test-Path -LiteralPath $ruta)) { continue }
        $version = Obtener-VersionJava -RutaJava $ruta
        if ($version -and (Java-Sirve -Version $version -Minimo $Minimo)) { return $ruta }
    }
    $null
}

function Java-Sirve {
    <#  Las versiones que piden Java 8 (1.16.5 y anteriores) no abren con
        Java 9 o más nuevo (LWJGL 2 y el cargador de clases viejo): para esas,
        solo un 8. Para el resto, el pedido o uno más nuevo. #>
    param([int]$Version, [int]$Minimo)
    if ($Minimo -le 8) { return $Version -eq 8 }
    $Version -ge $Minimo
}

function Conseguir-Java {
    <#  No hay Java que sirva instalado: se baja un JRE de Adoptium/Temurin
        (con hash verificado) y se deja DENTRO de la carpeta del juego. No se
        toca el Java del sistema ni hace falta ser administrador. #>
    param(
        [Parameter(Mandatory = $true)][int]$Minimo,
        [Parameter(Mandatory = $true)][string]$CarpetaJuego
    )
    $carpetaJre = Join-Path $CarpetaJuego 'jre'
    $yaHabia = Get-ChildItem -Path $carpetaJre -Filter 'java.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($yaHabia) {
        $version = Obtener-VersionJava -RutaJava $yaHabia.FullName
        if ($version -and (Java-Sirve -Version $version -Minimo $Minimo)) { return $yaHabia.FullName }
    }

    Info "No encontré un Java $(if ($Minimo -le 8) { '8' } else { "$Minimo o más nuevo" }) en esta PC. Bajando uno propio (no toca el Java del sistema)..."
    $url = "https://api.adoptium.net/v3/assets/feature_releases/$Minimo/ga?architecture=x64&heap_size=normal&image_type=jre&jvm_impl=hotspot&os=windows&page=0&page_size=1&project=jdk&sort_method=DEFAULT&sort_order=DESC&vendor=eclipse"
    $datos = $null
    try {
        $datos = @(Invoke-ApiJson -Url $url)
    } catch {
        throw "No pude consultar los servidores de Java (Adoptium) para bajar Java $Minimo. Fijate tu conexión a internet y probá de nuevo. $($_.Exception.Message)"
    }
    if (-not $datos -or $datos.Count -eq 0) {
        throw "Adoptium no tiene un Java $Minimo para Windows en este momento. Avisale al dueño del servidor."
    }
    $paquete = $datos[0].binaries[0].package
    $zip = Join-Path $CarpetaJuego '_java_descarga.zip'
    Get-ArchivoHttp -Url $paquete.link -Destino $zip -Hash $paquete.checksum -Algoritmo 'SHA256' -Tamano $paquete.size
    Ok 'Java bajado. Descomprimiendo...'

    if (Test-Path -LiteralPath $carpetaJre) { Remove-Item -LiteralPath $carpetaJre -Recurse -Force }
    Expand-Archive -LiteralPath $zip -DestinationPath $carpetaJre -Force
    Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue

    $javaExe = Get-ChildItem -Path $carpetaJre -Filter 'java.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $javaExe) { throw 'Bajé Java pero no encuentro java.exe adentro. Probá de nuevo, o avisale al dueño del servidor.' }
    Ok "Java $Minimo listo."
    $javaExe.FullName
}

# ================================================================ cargador ===

function Get-ArchivosFaltantesCargador {
    <#  Los archivos que arma el instalador de NeoForge/Forge (no se bajan de
        ningun lado: los genera el). Si falta alguno, FML no encuentra el
        Minecraft de base y el juego se cae con "minecraft [MISSING]".
        Devuelve la lista de rutas que faltan (vacia si esta todo). #>
    param([Parameter(Mandatory = $true)][string]$JsonCargador, [Parameter(Mandatory = $true)][string]$CarpetaJuego)
    $faltan = @()
    try { $j = Get-Content -LiteralPath $JsonCargador -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return @($JsonCargador) }
    $argsJ = @()
    if ($j.PSObject.Properties['arguments'] -and $j.arguments.PSObject.Properties['game']) { $argsJ = @($j.arguments.game | Where-Object { $_ -is [string] }) }
    $v = @{}
    for ($i = 0; $i -lt $argsJ.Count - 1; $i++) { if ($argsJ[$i] -like '--fml.*') { $v[$argsJ[$i]] = $argsJ[$i + 1] } }
    $libs = Join-Path $CarpetaJuego 'libraries'
    $mc = $v['--fml.mcVersion']
    $esperados = @()
    if ($v['--fml.neoForgeVersion']) {
        $nf = $v['--fml.neoForgeVersion']
        $esperados += "net/neoforged/neoforge/$nf/neoforge-$nf-client.jar"
        if ($mc -and $v['--fml.neoFormVersion']) { $f = "$mc-$($v['--fml.neoFormVersion'])"; $esperados += "net/minecraft/client/$f/client-$f-srg.jar" }
    } elseif ($v['--fml.forgeVersion'] -and $mc) {
        $fv = "$mc-$($v['--fml.forgeVersion'])"
        $esperados += "net/minecraftforge/forge/$fv/forge-$fv-client.jar"
        if ($v['--fml.mcpVersion']) { $f = "$mc-$($v['--fml.mcpVersion'])"; $esperados += "net/minecraft/client/$f/client-$f-srg.jar" }
    }
    foreach ($r in $esperados) {
        $ruta = Join-Path $libs $r
        if (-not (Test-Path -LiteralPath $ruta) -or (Get-Item -LiteralPath $ruta).Length -eq 0) { $faltan += $ruta }
    }
    return $faltan
}

function Instalar-Cargador {
    param(
        [Parameter(Mandatory = $true)]$Manifiesto,
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [Parameter(Mandatory = $true)][string]$JavaExe,
        [Parameter(Mandatory = $true)][string]$Enlace,
        [switch]$Forzar
    )
    if (Es-SinCargador -Manifiesto $Manifiesto) {
        Info "El servidor es sin mods ($($Manifiesto.cargador)): se juega con el Minecraft $($Manifiesto.minecraft) de siempre."
        return
    }
    $versionId = $Manifiesto.instalador.versionId
    $jsonCargador = Join-Path $CarpetaJuego "versions\$versionId\$versionId.json"
    $jarCargador = Join-Path $CarpetaJuego "versions\$versionId\$versionId.jar"
    if ((Test-Path -LiteralPath $jsonCargador) -and -not $Forzar) {
        $faltan = @(Get-ArchivosFaltantesCargador -JsonCargador $jsonCargador -CarpetaJuego $CarpetaJuego)
        if ($faltan.Count -eq 0) {
            Info "$($Manifiesto.cargadorNombre) $($Manifiesto.version) ya estaba instalado."
            return
        }
        Advertencia "A $($Manifiesto.cargadorNombre) le faltan $($faltan.Count) archivo(s) que arma su instalador. Lo instalo de nuevo (tarda un minuto)."
        Escribir-Log "Cargador incompleto, faltan: $($faltan -join ' | ')"
    }

    Titulo "Instalando $($Manifiesto.cargadorNombre) $($Manifiesto.version)"

    # El instalador de NeoForge/Forge exige que la carpeta ya "parezca" una
    # carpeta de Minecraft: revisa que exista launcher_profiles.json (el
    # archivo que crea el launcher oficial de Mojang la primera vez que se
    # abre). Como nunca corrimos ese launcher, lo creamos nosotros con el
    # minimo contenido valido antes de invocar el instalador.
    if (-not (Test-Path -LiteralPath $CarpetaJuego)) {
        New-Item -ItemType Directory -Path $CarpetaJuego -Force | Out-Null
    }
    $perfilesLauncher = Join-Path $CarpetaJuego 'launcher_profiles.json'
    if (-not (Test-Path -LiteralPath $perfilesLauncher)) {
        # Sin BOM: por la misma razon que en Agregar-PerfilLauncher, si algun
        # dia un launcher de verdad abre esta misma carpeta no tiene que
        # toparse con uno y resetear el archivo.
        [System.IO.File]::WriteAllText($perfilesLauncher, '{"profiles":{},"settings":{},"version":3}', (New-Object System.Text.UTF8Encoding($false)))
    }

    $rutaInstalador = Join-Path $CarpetaJuego 'instalador-cargador.jar'
    # De donde sale el instalador, en orden: entrega.cargador (lo que publica el
    # panel en su FTP, con sha1 y tamano), instalador.ftpArchivo (alias viejo,
    # mismo FTP) y por ultimo instalador.url (maven de NeoForge/Forge).
    $hayUrl = $Manifiesto.instalador.PSObject.Properties['url'] -and $Manifiesto.instalador.url
    $hayFtpViejo = $Manifiesto.instalador.PSObject.Properties['ftpArchivo'] -and $Manifiesto.instalador.ftpArchivo
    $listo = $false
    $cargadorFtp = Get-CargadorFtp -Manifiesto $Manifiesto
    if ($cargadorFtp) {
        try {
            $sha = if ($cargadorFtp.PSObject.Properties['sha1'] -and $cargadorFtp.sha1) { ([string]$cargadorFtp.sha1).ToLower() } else { ([string]$Manifiesto.instalador.sha1).ToLower() }
            $tam = [long]0
            if ($cargadorFtp.PSObject.Properties['tamano'] -and $cargadorFtp.tamano) { $tam = [long]$cargadorFtp.tamano }
            $nombreFtp = Split-Path -Leaf ([string]$cargadorFtp.archivo)
            $d = ConvertFrom-EnlaceFtp -Enlace $Enlace
            Get-ArchivoFtp -Uri ($d.Base + '/' + [System.Uri]::EscapeDataString($nombreFtp)) `
                -Credencial $d.Credencial -Destino $rutaInstalador -Sha1 $sha -Tamano $tam -SinMantener
            if ($tam -gt 0 -and (Get-Item -LiteralPath $rutaInstalador).Length -ne $tam) { throw "el tamaño no coincide (esperaba $tam bytes)" }
            if ($sha -and (Get-Sha1DeArchivo -Ruta $rutaInstalador) -ne $sha) { throw 'el sha1 no coincide' }
            $listo = $true
            Escribir-Log "Instalador de $($Manifiesto.cargadorNombre) bajado del FTP del panel ($nombreFtp)."
        } catch {
            Escribir-Log "No pude usar entrega.cargador del FTP: $($_.Exception.Message). Pruebo con el de siempre."
            Remove-Item -LiteralPath $rutaInstalador -Force -ErrorAction SilentlyContinue
        }
    }
    if (-not $listo -and $hayFtpViejo) {
        $nombreFtp = Split-Path -Leaf ([string]$Manifiesto.instalador.ftpArchivo)
        $d = ConvertFrom-EnlaceFtp -Enlace $Enlace
        try {
            Get-ArchivoFtp -Uri ($d.Base + '/' + [System.Uri]::EscapeDataString($nombreFtp)) `
                -Credencial $d.Credencial -Destino $rutaInstalador -Sha1 $Manifiesto.instalador.sha1 -SinMantener
            $listo = $true
        } catch {
            if (-not $hayUrl) { throw "No pude bajar el instalador de $($Manifiesto.cargadorNombre) desde el FTP del dueño: $($_.Exception.Message)" }
            Escribir-Log "No pude bajar instalador.ftpArchivo: $($_.Exception.Message). Pruebo con instalador.url."
            Remove-Item -LiteralPath $rutaInstalador -Force -ErrorAction SilentlyContinue
        }
    }
    if (-not $listo) {
        if (-not $hayUrl) { throw "No pude bajar el instalador de $($Manifiesto.cargadorNombre) del FTP del dueño y el servidor.json no trae otro lugar de dónde bajarlo. Avisale al dueño del servidor." }
        Get-ArchivoHttp -Url $Manifiesto.instalador.url -Destino $rutaInstalador -Hash $Manifiesto.instalador.sha1 -Algoritmo 'SHA1'
    }

    $logOut = Join-Path $env:TEMP 'launcher-cargador-salida.txt'
    $logErr = Join-Path $env:TEMP 'launcher-cargador-error.txt'
    # NeoForge pide "--install-client" y el de Forge "--installClient": si el primero no lo
    # reconoce, se prueba con el otro.
    $opciones = @('--install-client', '--installClient')
    if (([string]$Manifiesto.cargador).Trim().ToLower() -eq 'forge') { [array]::Reverse($opciones) }
    foreach ($opcion in $opciones) {
        $argumentos = @('-jar', ('"{0}"' -f $rutaInstalador), $opcion, ('"{0}"' -f $CarpetaJuego))
        $proceso = Start-Process -FilePath $JavaExe -ArgumentList $argumentos -NoNewWindow -Wait -PassThru `
            -RedirectStandardOutput $logOut -RedirectStandardError $logErr

        $salida = ''
        if (Test-Path -LiteralPath $logOut) { $salida += (Get-Content -LiteralPath $logOut -Raw -ErrorAction SilentlyContinue) }
        if (Test-Path -LiteralPath $logErr) { $salida += (Get-Content -LiteralPath $logErr -Raw -ErrorAction SilentlyContinue) }
        Escribir-Log "Salida del instalador de $($Manifiesto.cargadorNombre) ($opcion): $salida"
        if ($salida -notmatch 'is not a recognized option') { break }
    }

    if ($proceso.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $jsonCargador)) {
        throw "El instalador de $($Manifiesto.cargadorNombre) fallo. Mirá instalar-registro.txt para el detalle, o probá de nuevo (se puede correr las veces que haga falta)."
    }
    Remove-Item -LiteralPath $rutaInstalador -Force -ErrorAction SilentlyContinue
    Ok "$($Manifiesto.cargadorNombre) $($Manifiesto.version) instalado."
}

function Test-LauncherOficialAbierto {
    <#  Si el Minecraft Launcher de verdad esta abierto mientras tocamos SU
        launcher_profiles.json, el ya tiene una copia propia cargada en
        memoria: al cerrarlo, la pisa encima de lo que nosotros acabamos de
        escribir (asi se perdieron perfiles una vez). Mejor avisar y no
        tocar ese archivo mientras siga abierto. #>
    foreach ($nombre in @('MinecraftLauncher', 'Minecraft Launcher')) {
        if (Get-Process -Name $nombre -ErrorAction SilentlyContinue) { return $true }
    }
    $false
}

function Agregar-PerfilLauncher {
    <#  Deja un perfil listo en un launcher_profiles.json, con el nombre del
        servidor (no el id tecnico del cargador) y "gameDir" apuntando
        siempre a la carpeta del servidor. Sirve para dos casos:

        1) El propio launcher_profiles.json de la carpeta del servidor
           (RutaPerfiles adentro de CarpetaJuego). Ahi el instalador de
           NeoForge/Forge ya dejo un perfil con nombre tecnico (ej
           "neoforge-21.1.250"); lo encontramos por su "lastVersionId" (es
           la unica instalacion que puede haber ahi) y lo renombramos.

        2) El launcher_profiles.json de la carpeta ".minecraft" de
           verdad (la que usan por defecto el launcher oficial de Mojang y
           TLauncher), para que quien abra ESE launcher vea el servidor
           listo para jugar sin tocar nada. Ahi puede haber perfiles de
           otros juegos/servidores, asi que NO buscamos por "lastVersionId"
           (podria coincidir con algo que no es nuestro): buscamos por
           "gameDir" igual a esta carpeta, que es la marca de que el perfil
           es nuestro.

        En los dos casos, si no encuentra nada para reusar, crea un perfil
        nuevo (no pisa perfiles de otras instalaciones). #>
    param(
        [Parameter(Mandatory = $true)][string]$RutaPerfiles,
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [Parameter(Mandatory = $true)][string]$VersionId,
        [Parameter(Mandatory = $true)][string]$NombreServidor,
        [switch]$PuedeCoincidirPorVersion
    )
    $carpetaPerfiles = Split-Path -Parent $RutaPerfiles
    if ($carpetaPerfiles -and -not (Test-Path -LiteralPath $carpetaPerfiles)) {
        New-Item -ItemType Directory -Path $carpetaPerfiles -Force | Out-Null
    }
    $datos = if (Test-Path -LiteralPath $RutaPerfiles) {
        # -Encoding UTF8: el launcher oficial lo guarda en UTF-8 sin BOM, y
        # sin esto PowerShell 5.1 lo lee como ANSI y rompe los acentos
        # ("Mundo Ñ") al volver a guardarlo.
        Get-Content -LiteralPath $RutaPerfiles -Raw -Encoding UTF8 | ConvertFrom-Json
    } else {
        [PSCustomObject]@{ profiles = [PSCustomObject]@{}; settings = [PSCustomObject]@{}; version = 3 }
    }
    if (-not $datos.PSObject.Properties['profiles']) {
        $datos | Add-Member -NotePropertyName 'profiles' -NotePropertyValue ([PSCustomObject]@{}) -Force
    }

    $ahora = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
    $existente = $datos.profiles.PSObject.Properties | Where-Object {
        $_.Value.PSObject.Properties['gameDir'] -and $_.Value.gameDir -eq $CarpetaJuego
    } | Select-Object -First 1

    if (-not $existente -and $PuedeCoincidirPorVersion) {
        $existente = $datos.profiles.PSObject.Properties | Where-Object {
            $_.Value.PSObject.Properties['lastVersionId'] -and $_.Value.lastVersionId -eq $VersionId
        } | Select-Object -First 1
    }

    if ($existente) {
        $perfil = $existente.Value
    } else {
        $perfil = [PSCustomObject]@{ created = $ahora; icon = 'Furnace' }
        $claveNueva = $VersionId
        if ($datos.profiles.PSObject.Properties[$claveNueva]) {
            $claveNueva = "amigos-$(Split-Path -Leaf $CarpetaJuego)"
        }
        $datos.profiles | Add-Member -NotePropertyName $claveNueva -NotePropertyValue $perfil -Force
    }
    $perfil | Add-Member -NotePropertyName 'name' -NotePropertyValue $NombreServidor -Force
    $perfil | Add-Member -NotePropertyName 'type' -NotePropertyValue 'custom' -Force
    $perfil | Add-Member -NotePropertyName 'lastVersionId' -NotePropertyValue $VersionId -Force
    $perfil | Add-Member -NotePropertyName 'gameDir' -NotePropertyValue $CarpetaJuego -Force
    $perfil | Add-Member -NotePropertyName 'lastUsed' -NotePropertyValue $ahora -Force

    # "Set-Content -Encoding UTF8" en PowerShell 5.1 siempre mete un BOM al
    # archivo, y el Minecraft Launcher de verdad (a diferencia de nuestro
    # propio launcher, que usa ConvertFrom-Json y no le importa) no tolera
    # esa marca: si la encuentra, no puede leer el archivo y lo resetea a
    # los perfiles de fabrica, borrando lo que hubiera. Por eso escribimos
    # con UTF8 SIN BOM a mano, y encima dejamos una copia de respaldo antes
    # de tocar el archivo por si el propio Minecraft Launcher (u otra cosa)
    # lo deja en un estado que no podemos leer despues.
    $habiaArchivo = Test-Path -LiteralPath $RutaPerfiles
    if ($habiaArchivo) {
        Copy-Item -LiteralPath $RutaPerfiles -Destination "$RutaPerfiles.bak" -Force
    }
    $json = $datos | ConvertTo-Json -Depth 10
    $utf8SinBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($RutaPerfiles, $json, $utf8SinBom)

    try {
        [void](Get-Content -LiteralPath $RutaPerfiles -Raw -Encoding UTF8 | ConvertFrom-Json)
    } catch {
        if ($habiaArchivo -and (Test-Path -LiteralPath "$RutaPerfiles.bak")) {
            Copy-Item -LiteralPath "$RutaPerfiles.bak" -Destination $RutaPerfiles -Force
        }
        throw "El archivo de perfiles quedó mal armado al guardarlo; se dejó como estaba antes de tocarlo."
    }
}

# ============================================================== juego base ===

function Test-ReglaSistemaWindows {
    <#  Evalua el array "rules" de una libreria/argumento contra Windows. Si
        no hay rules, siempre se incluye. #>
    param($Rules)
    if (-not $Rules) { return $true }
    $permitido = $false
    foreach ($regla in $Rules) {
        $coincide = $true
        if ($regla.PSObject.Properties['os']) {
            if ($regla.os.PSObject.Properties['name'] -and $regla.os.name -ne 'windows') { $coincide = $false }
        }
        if ($regla.PSObject.Properties['features']) {
            # No soportamos demo, resolucion custom, quickplay, etc.: si un
            # argumento pide alguna "feature", no se incluye.
            $coincide = $false
        }
        if ($coincide) { $permitido = ($regla.action -eq 'allow') }
    }
    $permitido
}

function Resolver-RutaLibreriaMaven {
    param([Parameter(Mandatory = $true)][string]$NombreMaven)
    $extension = 'jar'
    if ($NombreMaven -match '@(.+)$') {
        $extension = $Matches[1]
        $NombreMaven = $NombreMaven.Substring(0, $NombreMaven.Length - $extension.Length - 1)
    }
    $partes = $NombreMaven -split ':'
    $grupo = $partes[0] -replace '\.', '/'
    $artefacto = $partes[1]
    $version = $partes[2]
    $archivo = "$artefacto-$version.$extension"
    if ($partes.Count -gt 3) { $archivo = "$artefacto-$version-$($partes[3]).$extension" }
    "$grupo/$artefacto/$version/$archivo"
}

function Resolver-Libreria {
    <#  Devuelve @{RutaLocal=...; Url=...; Sha1=...} o $null si no aplica a
        Windows. RutaLocal es relativa a la carpeta "libraries". #>
    param($Libreria)
    if ($Libreria.PSObject.Properties['rules'] -and -not (Test-ReglaSistemaWindows $Libreria.rules)) { return $null }

    if ($Libreria.PSObject.Properties['downloads'] -and $Libreria.downloads.PSObject.Properties['artifact'] -and $Libreria.downloads.artifact) {
        $art = $Libreria.downloads.artifact
        return @{ RutaLocal = $art.path; Url = $art.url; Sha1 = $art.sha1 }
    }
    # Minecraft 1.18 y anteriores: librerías que son solo natives (lwjgl-platform,
    # jinput-platform): no van al classpath, se descomprimen (Resolver-NativoWindows)
    if ($Libreria.PSObject.Properties['natives']) { return $null }
    if ($Libreria.PSObject.Properties['name']) {
        $rutaRel = Resolver-RutaLibreriaMaven -NombreMaven $Libreria.name
        $urlBase = if ($Libreria.PSObject.Properties['url'] -and $Libreria.url) { $Libreria.url.TrimEnd('/') } else { $null }
        $url = if ($urlBase) { "$urlBase/$rutaRel" } else { $null }
        return @{ RutaLocal = $rutaRel; Url = $url; Sha1 = $null }
    }
    $null
}

function Resolver-NativoWindows {
    <#  El jar de natives para Windows de una librería vieja ("natives" +
        "classifiers"), o $null si no tiene. #>
    param($Libreria)
    if (-not $Libreria.PSObject.Properties['natives'] -or -not $Libreria.natives.PSObject.Properties['windows']) { return $null }
    if ($Libreria.PSObject.Properties['rules'] -and -not (Test-ReglaSistemaWindows $Libreria.rules)) { return $null }
    $clasif = ([string]$Libreria.natives.windows).Replace('${arch}', '64')
    if (-not $Libreria.PSObject.Properties['downloads'] -or -not $Libreria.downloads.PSObject.Properties['classifiers']) { return $null }
    $c = $Libreria.downloads.classifiers.PSObject.Properties[$clasif]
    if (-not $c) { return $null }
    $excluir = @()
    if ($Libreria.PSObject.Properties['extract'] -and $Libreria.extract.PSObject.Properties['exclude']) { $excluir = @($Libreria.extract.exclude) }
    @{ RutaLocal = $c.Value.path; Url = $c.Value.url; Sha1 = $c.Value.sha1; Excluir = $excluir }
}

function Extraer-Natives {
    <#  Descomprime los natives (.dll) de las librerías viejas en la carpeta
        natives de la versión, sin salirse de ella. #>
    param([Parameter(Mandatory = $true)][string]$Jar, [Parameter(Mandatory = $true)][string]$Destino, [string[]]$Excluir = @())
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $base = [System.IO.Path]::GetFullPath($Destino).TrimEnd('\') + '\'
    $zip = [System.IO.Compression.ZipFile]::OpenRead($Jar)
    try {
        foreach ($e in $zip.Entries) {
            if (-not $e.Name) { continue }
            if (@($Excluir | Where-Object { $e.FullName.StartsWith($_) }).Count) { continue }
            $salida = [System.IO.Path]::GetFullPath((Join-Path $Destino $e.FullName))
            if (-not $salida.StartsWith($base, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
            if (Test-Path -LiteralPath $salida) { continue }
            New-Item -ItemType Directory -Path (Split-Path $salida) -Force | Out-Null
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($e, $salida, $false)
        }
    } finally { $zip.Dispose() }
}

function Usa-Log4jViejo {
    <#  Minecraft 1.17 y anteriores traen log4j < 2.17 (Log4Shell): Mojang lo
        tapa con su archivo de logging, que también usa el launcher oficial. #>
    param($JsonPadre)
    foreach ($l in @($JsonPadre.libraries)) {
        if ($l.PSObject.Properties['name'] -and ([string]$l.name) -match '^org\.apache\.logging\.log4j:log4j-core:(\d+)\.(\d+)') {
            return ([int]$Matches[1] -eq 2 -and [int]$Matches[2] -lt 17)
        }
    }
    $false
}

# con StrictMode, leerla sin haberla creado antes tira error
$script:_versionManifestV2 = $null
function Obtener-VersionManifestV2 {
    if (-not $script:_versionManifestV2) {
        $script:_versionManifestV2 = Invoke-ApiJson -Url 'https://launchermeta.mojang.com/mc/game/version_manifest_v2.json'
    }
    $script:_versionManifestV2
}

function Get-JavaMinimo {
    <#  El Java que hace falta: lo que pide el pack Y lo que pide la versión
        de Minecraft (su json dice javaVersion.majorVersion). Las 26.x piden
        Java 25: con solo lo del pack se abría con Java 21 y se cerraba al
        toque (código 1, sin crash-report). #>
    param([Parameter(Mandatory = $true)]$Manifiesto, [string]$CarpetaJuego)
    $minimo = 0
    try { $minimo = [int]$Manifiesto.java } catch { }
    $mc = if ($Manifiesto.PSObject.Properties['minecraft']) { [string]$Manifiesto.minecraft } else { '' }
    if (-not $mc) { return $minimo }
    $pide = 0
    try {
        $local = if ($CarpetaJuego) { Join-Path $CarpetaJuego "versions\$mc\$mc.json" } else { $null }
        $json = if ($local -and (Test-Path -LiteralPath $local)) { Get-Content -LiteralPath $local -Raw -Encoding UTF8 | ConvertFrom-Json } else {
            $v = @((Obtener-VersionManifestV2).versions | Where-Object { $_.id -eq $mc }) | Select-Object -First 1
            if ($v) { Invoke-ApiJson -Url $v.url } else { $null }
        }
        if ($json -and $json.javaVersion) { $pide = [int]$json.javaVersion.majorVersion }
    } catch { }
    if ($pide -gt $minimo) {
        if ($minimo) { Info "Minecraft $mc pide Java $pide (el pack decía $minimo): uso Java $pide." }
        return $pide
    }
    $minimo
}

function Bajar-AssetsEnParalelo {
    <#  Los assets son ~3900 archivos chiquitos: de a uno, la primera
        instalacion de un amigo pasa la mayor parte del tiempo esperando
        idas y vueltas con el servidor de Mojang, no bajando datos. Aca se
        bajan de a varios a la vez (runspaces: Windows PowerShell 5.1 no
        tiene ForEach-Object -Parallel), cada uno verificado por sha1. Lo
        que falle se reintenta al final de a uno con Get-ArchivoHttp, que
        tiene sus propios reintentos y el mensaje de error en criollo. #>
    param([Parameter(Mandatory = $true)][object[]]$Faltan, [int]$Hilos = 8)
    $total = $Faltan.Count
    $bytesTotal = [long]0
    foreach ($item in $Faltan) { $bytesTotal += [long]$item.Tamano }
    Info "Faltan $total assets ($([math]::Round($bytesTotal / 1MB)) MB)."

    $bajarUno = {
        param($Items, $Hechos)
        $sha = [System.Security.Cryptography.SHA1]::Create()
        $fallados = New-Object System.Collections.Generic.List[object]
        foreach ($item in $Items) {
            $ok = $false
            $esperas = 0
            for ($i = 1; $i -le 2 -and -not $ok; $i++) {
                # Si algun hilo recibio "pará un poco" (429/503), frenan todos
                # hasta la hora que pidio el servidor.
                $pausa = $Hechos.PausaHasta
                if ($pausa -and $pausa -gt [DateTime]::UtcNow) { Start-Sleep -Milliseconds ([int][Math]::Min(120000, ($pausa - [DateTime]::UtcNow).TotalMilliseconds)) }
                try {
                    $carpeta = [System.IO.Path]::GetDirectoryName($item.Destino)
                    if (-not [System.IO.Directory]::Exists($carpeta)) { [void][System.IO.Directory]::CreateDirectory($carpeta) }
                    $req = [System.Net.HttpWebRequest]::Create("https://resources.download.minecraft.net/$($item.Hash.Substring(0, 2))/$($item.Hash)")
                    $req.Timeout = 30000
                    $req.ReadWriteTimeout = 60000
                    $req.UserAgent = 'launcher-de-los-amigos/1.0'
                    $resp = $req.GetResponse()
                    try {
                        $memoria = New-Object System.IO.MemoryStream
                        $resp.GetResponseStream().CopyTo($memoria)
                        $bytes = $memoria.ToArray()
                    } finally { $resp.Close() }
                    $hex = -join ($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString('x2') })
                    if ($hex -eq $item.Hash) {
                        [System.IO.File]::WriteAllBytes($item.Destino, $bytes)
                        $ok = $true
                    }
                } catch {
                    # Mismo criterio que Leer-EsperaPedida (aca no se ven las
                    # funciones del script: es otro runspace).
                    $web = $_.Exception
                    while ($web -and -not ($web -is [System.Net.WebException])) { $web = $web.InnerException }
                    if ($web -and $web.Response -and $esperas -lt 5) {
                        $codigo = [int]$web.Response.StatusCode
                        if ($codigo -eq 429 -or $codigo -eq 503) {
                            $segundos = 0
                            [void][int]::TryParse([string]$web.Response.Headers['Retry-After'], [ref]$segundos)
                            if ($segundos -le 0) { $segundos = 10 }
                            $Hechos.PausaHasta = [DateTime]::UtcNow.AddSeconds([Math]::Min($segundos, 120))
                            $esperas++
                            $i--
                        }
                    }
                }
            }
            if (-not $ok) { $fallados.Add($item) }
            [System.Threading.Monitor]::Enter($Hechos.SyncRoot)
            try { $Hechos.Value++ } finally { [System.Threading.Monitor]::Exit($Hechos.SyncRoot) }
        }
        $sha.Dispose()
        , $fallados.ToArray()
    }

    # Contador compartido entre hilos, solo para la barra de progreso.
    $contador = [hashtable]::Synchronized(@{ Value = 0; PausaHasta = $null })

    $pool = [RunspaceFactory]::CreateRunspacePool(1, $Hilos)
    $pool.Open()
    $trabajos = @()
    try {
        $porHilo = [Math]::Ceiling($total / $Hilos)
        for ($h = 0; $h -lt $Hilos; $h++) {
            $desde = $h * $porHilo
            if ($desde -ge $total) { break }
            $hasta = [Math]::Min($total, $desde + $porHilo) - 1
            $ps = [PowerShell]::Create()
            $ps.RunspacePool = $pool
            [void]$ps.AddScript($bajarUno).AddArgument(@($Faltan[$desde..$hasta])).AddArgument($contador)
            $trabajos += @{ PS = $ps; Espera = $ps.BeginInvoke() }
        }
        while (@($trabajos | Where-Object { -not $_.Espera.IsCompleted }).Count) {
            Start-Sleep -Milliseconds 500
            Mostrar-Progreso -Etiqueta 'assets' -Numero $contador.Value -Total $total
        }
        Mostrar-Progreso -Etiqueta 'assets' -Numero $total -Total $total
        $fallados = @()
        foreach ($t in $trabajos) {
            $fallados += @($t.PS.EndInvoke($t.Espera) | ForEach-Object { $_ })
            $t.PS.Dispose()
        }
    } finally {
        $pool.Close()
        $pool.Dispose()
    }

    $fallados = @($fallados | Where-Object { $_ })
    if ($fallados.Count) {
        Write-Host ''
        Info "Reintentando $($fallados.Count) assets que no bajaron bien..."
        foreach ($item in $fallados) {
            Get-ArchivoHttp -Url "https://resources.download.minecraft.net/$($item.Hash.Substring(0, 2))/$($item.Hash)" -Destino $item.Destino -Hash $item.Hash -Tamano $item.Tamano
        }
    }
}

function Bajar-JuegoBase {
    param(
        [Parameter(Mandatory = $true)]$Manifiesto,
        [Parameter(Mandatory = $true)][string]$CarpetaJuego
    )
    $idVersion = $Manifiesto.minecraft
    $rutaJsonPadre = Join-Path $CarpetaJuego "versions\$idVersion\$idVersion.json"
    $rutaJarPadre = Join-Path $CarpetaJuego "versions\$idVersion\$idVersion.jar"

    if (-not (Test-Path -LiteralPath $rutaJsonPadre)) {
        Titulo "Bajando Minecraft $idVersion"
        $vm = Obtener-VersionManifestV2
        $entrada = $vm.versions | Where-Object { $_.id -eq $idVersion } | Select-Object -First 1
        if (-not $entrada) { throw "Mojang ya no tiene la versión $idVersion. Avisale al dueño del servidor." }
        New-Item -ItemType Directory -Path (Split-Path -Parent $rutaJsonPadre) -Force | Out-Null
        $hashJson = if ($entrada.PSObject.Properties['sha1']) { [string]$entrada.sha1 } else { '' }
        Get-ArchivoHttp -Url $entrada.url -Destino $rutaJsonPadre -Hash $hashJson
    }
    $padre = Get-Content -LiteralPath $rutaJsonPadre -Raw -Encoding UTF8 | ConvertFrom-Json

    if (-not (Test-Path -LiteralPath $rutaJarPadre) -or (Get-HashDeArchivo -Ruta $rutaJarPadre) -ne $padre.downloads.client.sha1) {
        Get-ArchivoHttp -Url $padre.downloads.client.url -Destino $rutaJarPadre -Hash $padre.downloads.client.sha1 -Tamano $padre.downloads.client.size
    }
    Ok "Minecraft $idVersion (base) listo."

    Titulo 'Bajando librerías del juego base'
    $carpetaLibs = Join-Path $CarpetaJuego 'libraries'
    $numero = 0
    $libreriasPadre = @($padre.libraries)
    foreach ($lib in $libreriasPadre) {
        $numero++
        $resuelta = Resolver-Libreria $lib
        if (-not $resuelta -or -not $resuelta.Url) { $resuelta = Resolver-NativoWindows $lib }
        if (-not $resuelta -or -not $resuelta.Url) { continue }
        $destino = Join-Path $carpetaLibs $resuelta.RutaLocal
        if (-not (Test-Path -LiteralPath $destino) -or ($resuelta.Sha1 -and (Get-HashDeArchivo -Ruta $destino) -ne $resuelta.Sha1)) {
            Mostrar-Progreso -Etiqueta 'librerias' -Numero $numero -Total $libreriasPadre.Count
            Get-ArchivoHttp -Url $resuelta.Url -Destino $destino -Hash $resuelta.Sha1
        }
    }
    Write-Host ''
    Ok 'Librerías listas.'
    Guardar-CacheHashes

    Titulo 'Bajando assets (texturas, sonidos)'
    $carpetaAssets = Get-CarpetaAssets
    $idIndice = $padre.assetIndex.id
    $rutaIndice = Join-Path $carpetaAssets "indexes\$idIndice.json"
    if (-not (Test-Path -LiteralPath $rutaIndice) -or (Get-HashDeArchivo -Ruta $rutaIndice) -ne $padre.assetIndex.sha1) {
        Get-ArchivoHttp -Url $padre.assetIndex.url -Destino $rutaIndice -Hash $padre.assetIndex.sha1
    }
    $indice = Get-Content -LiteralPath $rutaIndice -Raw -Encoding UTF8 | ConvertFrom-Json
    $faltan = New-Object System.Collections.Generic.List[object]
    $vistos = New-Object 'System.Collections.Generic.HashSet[string]'
    $movidos = 0; $bytesMovidos = [long]0
    foreach ($prop in @($indice.objects.PSObject.Properties)) {
        $hash = $prop.Value.hash
        if (-not $vistos.Add($hash)) { continue }
        $destino = Join-Path $carpetaAssets "objects\$($hash.Substring(0, 2))\$hash"
        $archivo = New-Object System.IO.FileInfo($destino)
        # lo que esta casa ya tenía en su carpeta propia pasa a la compartida (sin bajarlo de nuevo)
        $propio = New-Object System.IO.FileInfo((Join-Path $CarpetaJuego "assets\objects\$($hash.Substring(0, 2))\$hash"))
        if ($archivo.Exists -and $archivo.Length -eq [long]$prop.Value.size) {
            # la compartida ya lo tiene: la copia de esta casa sobra
            if ($propio.Exists) { try { $bytesMovidos += $propio.Length; $propio.Delete(); $movidos++ } catch { } }
            continue
        }
        if ($propio.Exists -and $propio.Length -eq [long]$prop.Value.size) {
            try {
                if ($archivo.Exists) { $archivo.Delete() }
                [void][System.IO.Directory]::CreateDirectory($archivo.DirectoryName)
                $propio.MoveTo($destino); $movidos++; $bytesMovidos += $propio.Length; continue
            } catch { }
        }
        $faltan.Add(@{ Hash = $hash; Tamano = [long]$prop.Value.size; Destino = $destino })
    }
    if ($movidos) { Info "Pasé $movidos assets a la carpeta compartida entre casas ($([math]::Round($bytesMovidos / 1MB)) MB que ya no quedan repetidos)." }
    if ($faltan.Count) {
        Bajar-AssetsEnParalelo -Faltan $faltan.ToArray()
        Write-Host ''
    }
    Ok 'Assets listos.'
    Guardar-CacheHashes

    $padre
}

# =============================================================== servers.dat ===

function Escribir-UShortBE {
    param([System.IO.Stream]$Stream, [uint16]$Valor)
    $bytes = [BitConverter]::GetBytes($Valor)
    if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($bytes) }
    $Stream.Write($bytes, 0, 2)
}

function Escribir-Int32BE {
    param([System.IO.Stream]$Stream, [int]$Valor)
    $bytes = [BitConverter]::GetBytes($Valor)
    if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($bytes) }
    $Stream.Write($bytes, 0, 4)
}

function Escribir-StringNbt {
    param([System.IO.Stream]$Stream, [string]$Valor)
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Valor)
    Escribir-UShortBE $Stream ([uint16]$bytes.Length)
    $Stream.Write($bytes, 0, $bytes.Length)
}

function Escribir-TagStringNbt {
    param([System.IO.Stream]$Stream, [string]$Nombre, [string]$Valor)
    $Stream.WriteByte(8)  # TAG_String
    Escribir-StringNbt $Stream $Nombre
    Escribir-StringNbt $Stream $Valor
}

function Escribir-ServersDat {
    <#  servers.dat: NBT SIN comprimir. Un TAG_Compound raiz con una lista
        "servers" de compounds {name, ip}. Formato bien conocido del cliente
        de Minecraft; no hace falta gzip. #>
    param(
        [Parameter(Mandatory = $true)][string]$Ruta,
        [Parameter(Mandatory = $true)][string]$Direccion,
        [Parameter(Mandatory = $true)][string]$Nombre
    )
    $ms = New-Object System.IO.MemoryStream
    try {
        $ms.WriteByte(10)                     # TAG_Compound (raiz)
        Escribir-StringNbt $ms ''             # nombre del compound raiz: vacio

        $ms.WriteByte(9)                      # TAG_List "servers"
        Escribir-StringNbt $ms 'servers'
        $ms.WriteByte(10)                     # tipo de elemento de la lista: TAG_Compound
        Escribir-Int32BE $ms 1                # un solo servidor en la lista

        Escribir-TagStringNbt $ms 'name' $Nombre
        Escribir-TagStringNbt $ms 'ip' $Direccion
        $ms.WriteByte(0)                      # TAG_End del compound del servidor

        $ms.WriteByte(0)                      # TAG_End del compound raiz
        [System.IO.File]::WriteAllBytes($Ruta, $ms.ToArray())
    } finally {
        $ms.Dispose()
    }
}

function Resolver-DireccionJuego {
    <#  Para la direccion "ip:puerto" del servidor de Minecraft que se
        escribe en servers.dat: si el servidor.json trae "direccionLocal"
        ademas de la publica, se le pregunta a quien juega cual usar -pedido
        explicito del dueno (29/09): nada de elegir en silencio probando la
        conexion, que decida la persona. Si el manifiesto no trae
        direccionLocal (el caso de un amigo real de verdad), no pregunta
        nada y usa $Direccion como siempre. #>
    param(
        [Parameter(Mandatory = $true)][string]$Direccion,
        [string]$DireccionLocal = ''
    )
    if (-not $DireccionLocal) { return $Direccion }

    if ($script:UsarVentanas) {
        try {
            $op = Mostrar-Pregunta -Texto "Este servidor tiene dos direcciones posibles.`r`n`r`nPublica (para jugar desde cualquier lado): $Direccion`r`n`r`nRed de casa (solo si estás en la misma red que el servidor): $DireccionLocal" -Botones @('Publica (desde cualquier lado)', 'Red de casa') -PorDefecto 0 -Cancelar 0
            if ($op -eq 1) { return $DireccionLocal }
            return $Direccion
        } catch {
            Escribir-Log "La ventana de la direccion fallo, sigo por la consola: $($_.Exception.Message)"
            Volver-AConsola
        }
    }
    Write-Host ''
    Write-Host "Este servidor tiene dos direcciones posibles:"
    Write-Host "  1) Publica (para jugar desde cualquier lado): $Direccion"
    Write-Host "  2) Red de casa (solo si estás en la misma red que el servidor): $DireccionLocal"
    $resp = Leer-Linea 'Cuál usamos? (1/2, ENTER = 1)'
    if ($resp -eq '2') { return $DireccionLocal }
    return $Direccion
}

function Get-DireccionJuegoEnCasa {
    <#  Pedido del dueno (09/10/2026, para gastar menos internet): si quien
        juega esta en la MISMA casa que el servidor, el juego entra por la red
        de casa (ip:25565) y no por el tunel de playit.gg, que sale a internet
        y vuelve (la conexion se gasta dos veces). Se sabe que estamos en esa
        casa cuando los mods se bajaron del FTP por la IP de la red de casa
        ($EnlaceFtp con IP privada: Resolver-EnlaceFtp / Buscar-ServidorEnCasa
        solo la usan si ese FTP contesto con el mismo usuario y clave). Un
        amigo en otra casa nunca llega a ese caso. Devuelve "ip:25565" si
        ahi contesta un servidor de Minecraft, o '' (se sigue con el tunel). #>
    param([string]$EnlaceFtp = '')
    if (-not $EnlaceFtp) { return '' }
    $ipCasa = ''
    try { $ipCasa = ([System.Uri]$EnlaceFtp).Host } catch { return '' }
    $ip = $null
    if (-not [System.Net.IPAddress]::TryParse($ipCasa, [ref]$ip)) { return '' }
    if ($ip.AddressFamily -ne 'InterNetwork') { return '' }
    $b = $ip.GetAddressBytes()
    $privada = ($b[0] -eq 10) -or ($b[0] -eq 192 -and $b[1] -eq 168) -or ($b[0] -eq 172 -and $b[1] -ge 16 -and $b[1] -le 31)
    if (-not $privada) { return '' }
    # Primero un toque corto al puerto: si ahi no hay nada, no se espera
    # el timeout largo de Consultar-EstadoServidor.
    $cliente = New-Object System.Net.Sockets.TcpClient
    try {
        $intento = $cliente.BeginConnect($ipCasa, 25565, $null, $null)
        if (-not ($intento.AsyncWaitHandle.WaitOne(1500) -and $cliente.Connected)) { return '' }
    } catch { return '' } finally { $cliente.Close() }
    $direccion = "${ipCasa}:25565"
    if (Consultar-EstadoServidor -Direccion $direccion) { return $direccion }
    ''
}

# =============================================================== abrir juego ===

function Obtener-UUIDOffline {
    <#  El mismo calculo que hace el servidor para un jugador sin cuenta:
        UUID v3 = MD5("OfflinePlayer:" + nombre), version puesta en 3 y
        variante en RFC 4122. Verificado a mano: el UUID sale igual al que
        arma Minecraft para un nick sin cuenta.

        OJO: no usar "New-Object System.Guid(,$bytes)" - ese constructor
        reordena los primeros 8 bytes (los interpreta como campos little-endian)
        y da un UUID que NO es el que espera el servidor. Hay que armar el
        texto a mano, byte por byte, en el mismo orden que salio del MD5. #>
    param([Parameter(Mandatory = $true)][string]$Nombre)
    $md5 = [System.Security.Cryptography.MD5]::Create()
    try {
        $bytes = $md5.ComputeHash([System.Text.Encoding]::UTF8.GetBytes("OfflinePlayer:$Nombre"))
    } finally { $md5.Dispose() }
    $bytes[6] = [byte](($bytes[6] -band 0x0F) -bor 0x30)
    $bytes[8] = [byte](($bytes[8] -band 0x3F) -bor 0x80)
    $hex = -join ($bytes | ForEach-Object { $_.ToString('x2') })
    '{0}-{1}-{2}-{3}-{4}' -f $hex.Substring(0, 8), $hex.Substring(8, 4), $hex.Substring(12, 4), $hex.Substring(16, 4), $hex.Substring(20, 12)
}

function Resolver-ListaArgumentos {
    <#  Los "arguments.jvm"/"arguments.game" de un version.json moderno son
        una mezcla de strings sueltos y objetos {rules, value} condicionales.
        Devuelve solo los strings que aplican a Windows sin features raras. #>
    param($Lista)
    $resultado = New-Object System.Collections.Generic.List[string]
    if (-not $Lista) { return $resultado }
    foreach ($item in $Lista) {
        if ($item -is [string]) {
            $resultado.Add($item)
            continue
        }
        if ($item.PSObject.Properties['rules'] -and -not (Test-ReglaSistemaWindows $item.rules)) { continue }
        $valor = $item.value
        if ($valor -is [array]) { foreach ($v in $valor) { $resultado.Add([string]$v) } }
        else { $resultado.Add([string]$valor) }
    }
    $resultado
}

function Reemplazar-Variables {
    param([string[]]$Argumentos, [hashtable]$Variables)
    $Argumentos | ForEach-Object {
        $linea = $_
        foreach ($clave in $Variables.Keys) {
            $linea = $linea.Replace('${' + $clave + '}', [string]$Variables[$clave])
        }
        $linea
    }
}

function Armar-ComandoJuego {
    param(
        [Parameter(Mandatory = $true)]$Manifiesto,
        [Parameter(Mandatory = $true)]$JsonPadre,
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [Parameter(Mandatory = $true)][string]$NombreJugador,
        # Si es mayor a 0, pisa el $Manifiesto.ram del dueno: es la memoria
        # local que se guardo para ESTA computadora (ver Ofrecer-AumentarRam).
        [int]$RamOverrideGB = 0,
        # El amigo eligio la configuracion para rendimiento: suma los
        # ajustes de memoria de Java del launcher oficial ($JvmRendimiento).
        [switch]$Rendimiento
    )
    $versionId = Get-VersionIdJuego -Manifiesto $Manifiesto
    if (Es-SinCargador -Manifiesto $Manifiesto) {
        # Sin cargador, el "hijo" no agrega nada: todo sale del json de
        # Mojang (si se usara ese mismo json de hijo, iria todo repetido).
        $hijo = [PSCustomObject]@{ libraries = @() }
    } else {
        $rutaJsonHijo = Join-Path $CarpetaJuego "versions\$versionId\$versionId.json"
        $hijo = Get-Content -LiteralPath $rutaJsonHijo -Raw -Encoding UTF8 | ConvertFrom-Json
    }

    # Las librerias y los argumentos del hijo van antes que los del padre
    # (asi lo pide ENCARGO-launcher.md seccion 4.3).
    $libreriasHijo = @($hijo.libraries)
    $libreriasPadre = @($JsonPadre.libraries)
    $carpetaLibs = Join-Path $CarpetaJuego 'libraries'
    $classpath = New-Object System.Collections.Generic.List[string]
    $vistos = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

    foreach ($lib in ($libreriasHijo + $libreriasPadre)) {
        $resuelta = Resolver-Libreria $lib
        if (-not $resuelta) { continue }
        $rutaAbsoluta = Join-Path $carpetaLibs ($resuelta.RutaLocal -replace '/', '\')
        if (-not $vistos.Add($rutaAbsoluta)) { continue }
        if (-not (Test-Path -LiteralPath $rutaAbsoluta)) {
            if ($resuelta.Url) {
                Get-ArchivoHttp -Url $resuelta.Url -Destino $rutaAbsoluta -Hash $resuelta.Sha1
            } else {
                throw "Falta la librería $($resuelta.RutaLocal) y no sé de dónde bajarla. Probá instalar el cargador de nuevo."
            }
        }
        $classpath.Add($rutaAbsoluta)
    }
    $mainClass = if ($hijo.PSObject.Properties['mainClass'] -and $hijo.mainClass) { $hijo.mainClass } else { $JsonPadre.mainClass }
    $carpetaNatives = Join-Path $CarpetaJuego "versions\$versionId\natives"
    New-Item -ItemType Directory -Path $carpetaNatives -Force | Out-Null
    foreach ($lib in ($libreriasHijo + $libreriasPadre)) {
        $nat = Resolver-NativoWindows $lib
        if (-not $nat) { continue }
        $jarNat = Join-Path $carpetaLibs ($nat.RutaLocal -replace '/', '\')
        if (-not (Test-Path -LiteralPath $jarNat)) { Get-ArchivoHttp -Url $nat.Url -Destino $jarNat -Hash $nat.Sha1 }
        Extraer-Natives -Jar $jarNat -Destino $carpetaNatives -Excluir $nat.Excluir
    }

    # Con NeoForge/Forge modernos (bootstraplauncher) el jar vanilla NO va en
    # el classpath: FML arma su PROPIO modulo "minecraft" con ese mismo jar
    # en tiempo de ejecucion. Si ademas lo agregamos nosotros al -cp, Java ve
    # DOS modulos exportando los mismos paquetes y tira "ResolutionException"
    # apenas arranca -pasa SIEMPRE, no importa que mods haya (lo confirmo el
    # propio arreglador el 24/09/2026: bisecciono hasta un solo mod y seguia
    # crasheando igual). Para el vanilla puro o un Forge viejo sin
    # bootstraplauncher, el jar SI hace falta en el -cp: ahi es la unica
    # forma de cargar las clases del juego.
    $rutaJarPadre = Join-Path $CarpetaJuego "versions\$($Manifiesto.minecraft)\$($Manifiesto.minecraft).jar"
    # (El launcher oficial si lo pone, copiado como versions\neoforge-X\
    # neoforge-X.jar: el "-DignoreList=...,${version_name}.jar" de NeoForge
    # lo saca de los modulos. Solo lo extrana CustomSkinLoader, que lo busca
    # en el classpath: con ese mod en el pack se hace igual que el oficial.
    # Probado en un juego real el 09/10/2026.)
    if ($mainClass -ne 'cpw.mods.bootstraplauncher.BootstrapLauncher') {
        $classpath.Add($rutaJarPadre)
    } elseif (@(Get-ChildItem -LiteralPath (Join-Path $CarpetaJuego 'mods') -Filter 'CustomSkinLoader*.jar' -File -ErrorAction SilentlyContinue).Count -gt 0) {
        $rutaJarHijo = Join-Path $CarpetaJuego "versions\$versionId\$versionId.jar"
        if ((Test-Path -LiteralPath $rutaJarPadre) -and
            (-not (Test-Path -LiteralPath $rutaJarHijo) -or (Get-Item -LiteralPath $rutaJarHijo).Length -ne (Get-Item -LiteralPath $rutaJarPadre).Length)) {
            Copy-Item -LiteralPath $rutaJarPadre -Destination $rutaJarHijo -Force
        }
        if (Test-Path -LiteralPath $rutaJarHijo) { $classpath.Add($rutaJarHijo) }
    }

    $jvmArgs = @()
    $gameArgs = @()
    if ($hijo.PSObject.Properties['arguments']) { $jvmArgs += Resolver-ListaArgumentos $hijo.arguments.jvm }
    if ($JsonPadre.PSObject.Properties['arguments']) { $jvmArgs += Resolver-ListaArgumentos $JsonPadre.arguments.jvm }
    if ($hijo.PSObject.Properties['arguments']) { $gameArgs += Resolver-ListaArgumentos $hijo.arguments.game }
    if ($JsonPadre.PSObject.Properties['arguments']) { $gameArgs += Resolver-ListaArgumentos $JsonPadre.arguments.game }
    # Minecraft 1.12.2 y anteriores: los argumentos vienen en un solo texto, y
    # la JVM no trae nada (el launcher pone la carpeta de natives)
    if (-not $JsonPadre.PSObject.Properties['arguments'] -and $JsonPadre.PSObject.Properties['minecraftArguments']) {
        $gameArgs += @(([string]$JsonPadre.minecraftArguments) -split ' ' | Where-Object { $_ })
        $jvmArgs += '-Djava.library.path=${natives_directory}'
    }
    if ((Usa-Log4jViejo $JsonPadre) -and $JsonPadre.PSObject.Properties['logging'] -and $JsonPadre.logging.PSObject.Properties['client']) {
        $lc = $JsonPadre.logging.client
        $rutaLc = Join-Path (Get-CarpetaAssets) "log_configs\$($lc.file.id)"
        if (-not (Test-Path -LiteralPath $rutaLc)) { Get-ArchivoHttp -Url $lc.file.url -Destino $rutaLc -Hash $lc.file.sha1 }
        $jvmArgs += ([string]$lc.argument).Replace('${path}', $rutaLc)
    }

    # Para Minecraft 1.19+ (como el 1.21.1 de este servidor) LWJGL trae los
    # natives empaquetados en jars propios por sistema operativo y los carga
    # solo desde el classpath: no hace falta extraerlos a mano a esta carpeta.
    # Se deja creada igual porque el version.json la pide como variable.

    # Treehouse con cuenta de Microsoft: el nombre, el id y el permiso de la sesion vienen de afuera.
    $conCuenta = [bool]($env:TREEHOUSE_MC_TOKEN -and $env:TREEHOUSE_MC_UUID -and $env:TREEHOUSE_MC_NOMBRE)
    if ($conCuenta) { $NombreJugador = $env:TREEHOUSE_MC_NOMBRE }
    $variables = @{
        auth_player_name    = $NombreJugador
        auth_uuid            = $(if ($conCuenta) { $env:TREEHOUSE_MC_UUID } else { Obtener-UUIDOffline -Nombre $NombreJugador })
        auth_access_token     = $(if ($conCuenta) { $env:TREEHOUSE_MC_TOKEN } else { '0' })
        user_type             = $(if ($conCuenta) { 'msa' } else { 'legacy' })
        version_name           = $versionId
        version_type           = 'release'
        game_directory          = $CarpetaJuego
        assets_root             = (Get-CarpetaAssets)
        assets_index_name        = $JsonPadre.assetIndex.id
        classpath                 = ($classpath -join [string][System.IO.Path]::PathSeparator)
        natives_directory          = $carpetaNatives
        launcher_name               = 'launcher-de-los-amigos'
        launcher_version             = '1.0'
        library_directory             = $carpetaLibs
        classpath_separator            = [string][System.IO.Path]::PathSeparator
        clientid                        = ''
        auth_xuid                        = '0'
        user_properties                  = '{}'
        auth_session                     = $(if ($conCuenta) { $env:TREEHOUSE_MC_TOKEN } else { '0' })
        game_assets                      = (Get-CarpetaAssets)
    }

    $jvmArgs = @(Reemplazar-Variables -Argumentos $jvmArgs -Variables $variables)
    $gameArgs = @(Reemplazar-Variables -Argumentos $gameArgs -Variables $variables)

    if (($jvmArgs -notcontains '-cp') -and ($jvmArgs -notcontains '-classpath')) {
        $jvmArgs = @('-cp', $variables.classpath) + $jvmArgs
    }
    $ramFinalGB = if ($RamOverrideGB -gt 0) { $RamOverrideGB } else { Ajustar-RamAEstaPc -RamPedidaGB ([int]$Manifiesto.ram) }
    if ($ramFinalGB -gt 0) { $jvmArgs = @("-Xmx${ramFinalGB}G") + $jvmArgs }
    # Tellurion explica el error en su arreglador: sin la ventana de error de Fabric,
    # que deja el juego abierto esperando a que alguien la cierre
    if ($env:TREEHOUSE_ARREGLADOR -eq '1') { $jvmArgs = @('-Dfabric.noGui=true') + $jvmArgs }
    if ($Rendimiento) {
        # Salvo los que ya traiga el version.json (dos veces el mismo, o dos
        # recolectores de memoria distintos, y Java no arranca).
        $yaTiene = @($jvmArgs | ForEach-Object { ([string]$_ -split '=')[0] })
        $jvmArgs = @($JvmRendimiento | Where-Object { $yaTiene -notcontains (($_ -split '=')[0]) }) + $jvmArgs
    }

    @{ JvmArgs = $jvmArgs; MainClass = $mainClass; GameArgs = $gameArgs }
}

function Escapar-ArgumentoDeConsola {
    <#  Prepara UN argumento para ir adentro de una linea de comandos de
        Windows: entre comillas si tiene espacios o esta vacio (asi Java lo
        recibe como un argumento propio, en vez de que desaparezca), con las
        comillas internas escapadas. #>
    param([string]$Argumento)
    if ($Argumento -eq '') { return '""' }
    if ($Argumento -notmatch '[\s"]') { return $Argumento }
    ('"{0}"' -f ($Argumento -replace '"', '\"'))
}

function ConvertTo-LineaDeArgumentos {
    <#  Junta un array de argumentos en UN solo string de linea de comandos.
        Hace falta armar la linea a mano -en vez de pasarle el array
        directo a "Start-Process -ArgumentList"- porque ese parametro
        RECHAZA cualquier array que tenga un elemento vacio ("El argumento
        es null o esta vacio"), y a Minecraft hay que pasarle --clientId
        vacio a proposito (asi lo hace el launcher oficial). Con un solo
        string armado a mano, Start-Process no mira adentro y no hay
        problema. (Comprobado el 24/09/2026: sin esto, el juego no arranca
        NUNCA con la version actual del manifiesto, porque su version.json
        trae --clientId.) #>
    param([string[]]$Argumentos)
    (($Argumentos | ForEach-Object { Escapar-ArgumentoDeConsola $_ }) -join ' ')
}

# ======================================================= vigilar el juego ===
# Estas funciones las usa tambien arreglar-modpack.ps1 (que carga este archivo).

function Cerrar-CrashAssistant {
    <#  El mod Crash Assistant deja corriendo su propia ventana (otro java,
        suelto: no es hijo del juego, taskkill /T no lo alcanza) que salta
        cuando el juego se cae. Aca el que avisa y busca el arreglo es el
        launcher, asi que esa ventana sobra; y en el arreglador se juntaria
        una por intento. Solo toca la de ESTA carpeta de juego. #>
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego)
    try {
        $c = $CarpetaJuego.TrimEnd([char]92) + [char]92
        Get-CimInstance Win32_Process -Filter "Name='javaw.exe' OR Name='java.exe'" -ErrorAction Stop |
            Where-Object { $_.CommandLine -and $_.CommandLine.Contains('crash_assistant') -and $_.CommandLine.Contains($c) } |
            ForEach-Object { Matar-ArbolProceso -Id ([int]$_.ProcessId) }
    } catch {}
}

function Matar-ArbolProceso {
    <#  A diferencia de $proceso.Kill() (que solo mata ESE proceso, no sus
        hijos): NeoForge moderno usa un lanzador "bootstrap" que puede
        relanzarse en un java.exe HIJO -distinto PID, no rastreado por el
        handle que devuelve Start-Process-, asi que Kill() lo deja vivo
        para siempre. Confirmado en pruebas del arreglador: eso lleno la PC
        de instancias de Minecraft que no se cerraban. taskkill /T mata
        tambien los hijos. Nunca tira error: es limpieza best-effort. #>
    param([Parameter(Mandatory = $true)][int]$Id)
    try { & taskkill.exe /PID $Id /T /F *> $null } catch {}
}

function Buscar-CrashNuevo {
    <#  Devuelve el archivo de crash-reports mas reciente que NO estaba en
        $Antes (o sea, el que dejo ESTE intento), o $null si no hay ninguno.
        Si el intento dejo dos (un -fml.txt y un -client.txt al segundo), el
        -fml.txt: el otro es la consecuencia ("Sodium's config could not be
        found; the game is in a broken state...", 03/10/2026). #>
    param([Parameter(Mandatory = $true)][string]$CarpetaCrash, [Parameter(Mandatory = $true)][AllowEmptyCollection()][array]$Antes)
    if (-not (Test-Path -LiteralPath $CarpetaCrash)) { return $null }
    $nombresAntes = @($Antes | ForEach-Object { $_.FullName })
    $nuevos = @(Get-ChildItem -LiteralPath $CarpetaCrash -Filter '*.txt' -ErrorAction SilentlyContinue |
        Where-Object { $nombresAntes -notcontains $_.FullName } | Sort-Object LastWriteTime -Descending)
    $fml = @($nuevos | Where-Object { $_.Name -like '*-fml.txt' }) | Select-Object -First 1
    if ($fml) { return $fml }
    $nuevos | Select-Object -First 1
}

function Buscar-FalloCargaModsEnLogs {
    <#  Para el caso -confirmado en pruebas reales- de que NeoForge muestre
        la pantalla "de cortesia" de mods con problemas (id duplicado,
        dependencia faltante, version incompatible) y se quede ahi PARA
        SIEMPRE esperando que alguien la cierre a mano: el proceso nunca
        crashea solo, asi que sin esto nunca se detectaria. No siempre deja
        un reporte en crash-reports\ (el id duplicado, por ejemplo, no dejo
        ninguno en las pruebas), pero la misma marca de FML aparece en el
        log del juego. Best-effort: si no la encuentra no significa que no
        haya problema, solo que no se pudo confirmar por este camino.

        Tambien cubre un fallo TODAVIA MAS temprano -confirmado en pruebas
        reales con un .jar que en realidad es texto plano-: si alguno de
        los .jar de la carpeta mods no es ni siquiera un zip valido,
        NeoForge nunca llega a la validacion de mods de FML -se queda en
        la pantalla nativa "EARLYDISPLAY" con "zip END header not found",
        que tampoco cierra el proceso solo-. #>
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego)
    $rutaLog = Join-Path $CarpetaJuego 'logs\latest.log'
    if (-not (Test-Path -LiteralPath $rutaLog)) { return $null }
    $lineas = @(Get-Content -LiteralPath $rutaLog -Encoding UTF8 -ErrorAction SilentlyContinue)
    $esZipInvalido = [bool](@($lineas | Where-Object { $_ -match 'zip END header not found|Failed to initialize the mod loading system and display' })).Count
    # "Error during pre-loading phase": dependencia faltante -confirmado el
    # 30/09/2026, sale ~15 s despues de abrir, bastante antes del crash report-.
    if (-not $esZipInvalido -and -not (@($lineas | Where-Object { $_ -match 'ModLoadingCrashException|Mod loading has failed|-- Mod loading issue for:|Error during pre-loading phase' })).Count) { return $null }
    $problemas = Extraer-ProblemasCargaMods -Lineas $lineas
    if ($problemas) { return $problemas }
    if ($esZipInvalido) {
        return 'Uno de los .jar de la carpeta mods no es un zip válido (fallo temprano de NeoForge al preparar la carpeta del juego, ANTES de llegar a revisar los mods uno por uno -- "zip END header not found" en logs/latest.log)'
    }
    'Mod loading failures have occurred; consult the issue messages for more details'
}

function Apartar-LogAnterior {
    <#  Antes de abrir el juego: saca logs\latest.log del medio. Si no, los
        primeros segundos (hasta que el juego nuevo lo reemplaza) se lee el
        log de la vez ANTERIOR -con su error, o con su "entro al servidor"-
        y se confunde una vez con la otra. Paso en una prueba real del
        arreglador el 30/09/2026: cada intento corto antes de tiempo por el
        error viejo y se culpo al mod equivocado. Se renombra en vez de
        comparar fechas porque NTFS no es confiable con eso (hereda la fecha
        de creacion del archivo anterior si se recrea con el mismo nombre al
        toque, y actualiza tarde la de modificacion de un archivo abierto). #>
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego)
    $rutaLog = Join-Path $CarpetaJuego 'logs\latest.log'
    if (-not (Test-Path -LiteralPath $rutaLog)) { return }
    try { Move-Item -LiteralPath $rutaLog -Destination (Join-Path $CarpetaJuego 'logs\anterior.log') -Force -ErrorAction Stop }
    catch { try { Remove-Item -LiteralPath $rutaLog -Force -ErrorAction Stop } catch {} }
}

function Leer-LineasNuevasLog {
    <#  Las lineas que se agregaron al log desde la ultima vez que se leyo
        (con $Estado = @{ Pos = 0; Resto = '' } la primera vez). Mientras se
        juega el log crece sin parar: releerlo entero cada pocos segundos
        durante horas no tiene sentido. Lo abre compartido, sin molestar al
        juego que lo esta escribiendo. #>
    param([Parameter(Mandatory = $true)][hashtable]$Estado, [Parameter(Mandatory = $true)][string]$Ruta)
    if (-not (Test-Path -LiteralPath $Ruta)) { return @() }
    $texto = ''
    try {
        $flujo = [System.IO.File]::Open($Ruta, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]'ReadWrite, Delete')
        try {
            if ($flujo.Length -lt $Estado.Pos) { $Estado.Pos = [long]0; $Estado.Resto = '' }
            [void]$flujo.Seek($Estado.Pos, [System.IO.SeekOrigin]::Begin)
            $lector = New-Object System.IO.StreamReader($flujo, [System.Text.Encoding]::UTF8)
            $texto = $lector.ReadToEnd()
            $Estado.Pos = $flujo.Position
        } finally { $flujo.Dispose() }
    } catch { return @() }
    if (-not $texto) { return @() }
    $partes = ($Estado.Resto + $texto) -split "`r?`n"
    $Estado.Resto = $partes[-1]
    if ($partes.Count -le 1) { return @() }
    $partes[0..($partes.Count - 2)]
}

function Obtener-CausaDeLogs {
    <#  Para cuando el juego se cae sin dejar crash report (pasa con errores
        muy tempranos, como algunos de Mixin): busca en la salida de Java la
        excepcion que lo tiro abajo. Solo mira a partir de la ULTIMA linea
        'Exception in thread', que es la que mata el proceso; no usa
        cualquier "Caused by:" suelto porque los mods loguean excepciones
        que no rompen nada todo el tiempo. Devuelve $null si no encuentra. #>
    param([string[]]$Rutas)
    foreach ($ruta in $Rutas) {
        if (-not $ruta -or -not (Test-Path -LiteralPath $ruta)) { continue }
        $lineas = @(Get-Content -LiteralPath $ruta -ErrorAction SilentlyContinue)
        $inicio = -1
        for ($i = $lineas.Count - 1; $i -ge 0; $i--) {
            if ($lineas[$i] -match 'Exception in thread "[^"]*"\s*(.+)$') { $inicio = $i; break }
        }
        if ($inicio -lt 0) { continue }
        [void]($lineas[$inicio] -match 'Exception in thread "[^"]*"\s*(.+)$')
        $causa = $Matches[1]
        for ($i = $inicio + 1; $i -lt $lineas.Count; $i++) {
            if ($lineas[$i] -match '^\s*Caused by:\s*(.+)$') { $causa = $Matches[1] }
        }
        return $causa.Trim()
    }
    $null
}

function Buscar-CaidaDeJava {
    <#  Cuando se cae Java mismo (no un mod: casi siempre el driver de video)
        no hay crash report; queda un hs_err_pid*.log en la carpeta del
        juego. Devuelve la causa armada con la linea "Problematic frame", o
        $null si este intento no dejo ninguno. #>
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego, [AllowEmptyCollection()][array]$Antes = @())
    $nombresAntes = @($Antes | ForEach-Object { $_.FullName })
    $nuevo = Get-ChildItem -LiteralPath $CarpetaJuego -Filter 'hs_err_pid*.log' -ErrorAction SilentlyContinue |
        Where-Object { $nombresAntes -notcontains $_.FullName } | Select-Object -First 1
    if (-not $nuevo) { return $null }
    $detalle = ''
    try {
        $lineas = @(Get-Content -LiteralPath $nuevo.FullName -TotalCount 40 -ErrorAction Stop)
        $cuadro = $lineas | Where-Object { $_ -match '^#\s+[A-Z]\s+\[' } | Select-Object -First 1
        $tipo = $lineas | Where-Object { $_ -match '^#\s+(EXCEPTION_\w+|SIGSEGV|Out of Memory)' } | Select-Object -First 1
        $detalle = ((@($tipo, $cuadro) | Where-Object { $_ }) -join ' / ') -replace '^#\s*', ''
    } catch {}
    "JavaFatalError (hs_err): $detalle"
}

function Resolver-DestinoMinecraft {
    <#  "host:puerto" tal cual; si no trae puerto, lo mismo que hace el juego:
        busca el registro SRV _minecraft._tcp (playit.gg lo usa para no
        tener que escribir el puerto) y si no hay, 25565. #>
    param([Parameter(Mandatory = $true)][string]$Direccion)
    if ($Direccion -match '^(.+):(\d+)$') { return @{ Host = $Matches[1]; Puerto = [int]$Matches[2] } }
    try {
        $srv = Resolve-DnsName -Type SRV "_minecraft._tcp.$Direccion" -ErrorAction Stop | Where-Object { $_.Type -eq 'SRV' } | Select-Object -First 1
        if ($srv) { return @{ Host = [string]$srv.NameTarget; Puerto = [int]$srv.Port } }
    } catch {}
    @{ Host = $Direccion; Puerto = 25565 }
}

# ================================== tiempos aprendidos (server dormido) ===
# Cuanto tarda el server en prender y el juego en abrir, por carpeta de juego.
# Con eso, al despertar el server, el juego se abre justo para terminar de
# cargar cuando el server ya esta prendido (ni antes, ni minutos de mas).
function Leer-Tiempos {
    param([string]$CarpetaJuego)
    $r = @{ arranqueSeg = 400.0; cargaSeg = 150.0 }
    $f = Join-Path $CarpetaJuego 'treehouse-tiempos.json'
    try {
        if (Test-Path -LiteralPath $f) {
            $j = Get-Content -LiteralPath $f -Raw | ConvertFrom-Json
            foreach ($k in @('arranqueSeg', 'cargaSeg')) { if ($j.PSObject.Properties[$k] -and [double]$j.$k -gt 0) { $r[$k] = [double]$j.$k } }
        }
    } catch {}
    return $r
}

function Anotar-Tiempo {
    param([string]$CarpetaJuego, [string]$Clave, [double]$Segundos)
    if (-not $CarpetaJuego -or $Segundos -le 5 -or $Segundos -gt 1800) { return }
    $t = Leer-Tiempos -CarpetaJuego $CarpetaJuego
    $t[$Clave] = [math]::Round(0.6 * $Segundos + 0.4 * $t[$Clave])
    try { [System.IO.File]::WriteAllText((Join-Path $CarpetaJuego 'treehouse-tiempos.json'), ($t | ConvertTo-Json -Compress)) } catch {}
    Escribir-Log "Tiempo anotado: $Clave = $($t[$Clave]) s (esta vez $([math]::Round($Segundos)) s)"
}

function Texto-Minutos {
    param([double]$Segundos)
    $s = [int][math]::Max(0, [math]::Round($Segundos))
    return ('{0}:{1:00}' -f [math]::Floor($s / 60), ($s % 60))
}

# cuándo Treehouse despertó al servidor (para aprender cuánto tarda en prender); con StrictMode tiene que existir desde el principio
$script:DesperteEn = $null

function Esperar-ServidorPrendiendo {
    param([string]$Direccion, [string]$CarpetaJuego)
    $script:DesperteEn = Get-Date
    $t = Leer-Tiempos -CarpetaJuego $CarpetaJuego
    $espera = [int][math]::Max(30, [math]::Min(600, $t.arranqueSeg - $t.cargaSeg - 10))
    Titulo 'Prendiendo el servidor'
    Info "El servidor estaba durmiendo y ya lo desperté. Suele tardar $(Texto-Minutos $t.arranqueSeg) en prender y el juego $(Texto-Minutos $t.cargaSeg) en abrir: lo abro en $(Texto-Minutos $espera), para que termine de cargar justo cuando el servidor esté listo."
    $hayPuente = [bool](Get-Command Enviar-Treehouse -ErrorAction SilentlyContinue)
    Start-Sleep -Seconds 10  # que el portero del modo dormir ya se haya ido
    while ($true) {
        $pasado = ((Get-Date) - $script:DesperteEn).TotalSeconds
        if (Consultar-EstadoServidor -Direccion $Direccion) {
            Ok "El servidor ya prendió (tardó $(Texto-Minutos $pasado))."
            Anotar-Tiempo -CarpetaJuego $CarpetaJuego -Clave 'arranqueSeg' -Segundos $pasado
            $script:DesperteEn = $null
            return
        }
        if ($pasado -ge $espera) { Info 'Abro el juego: mientras carga, termina de prender el servidor.'; return }
        if ($hayPuente) { Enviar-Treehouse @{ t = 'progreso'; m = 'Prendiendo el servidor'; n = [int]$pasado; total = $espera; txt = "Abro el juego en $(Texto-Minutos ($espera - $pasado))" } }
        Start-Sleep -Seconds 5
    }
}

function Consultar-EstadoServidor {
    <#  El "ping" de la lista de servidores de Minecraft, sin abrir el juego:
        devuelve $true si del otro lado hay un servidor de Minecraft que
        contesta. Hace falta porque playit.gg acepta la conexion aunque el
        servidor este apagado, y el juego se queda "Conectando..." para
        siempre sin dar error (confirmado el 30/09/2026). #>
    param([Parameter(Mandatory = $true)][string]$Direccion)
    function Codificar-VarInt([int]$Valor) {
        $bytes = New-Object System.Collections.Generic.List[byte]
        do {
            $b = $Valor -band 0x7F
            $Valor = $Valor -shr 7
            if ($Valor -ne 0) { $b = $b -bor 0x80 }
            $bytes.Add([byte]$b)
        } while ($Valor -ne 0)
        , $bytes.ToArray()
    }
    function Leer-VarInt($Stream) {
        $n = 0; $i = 0
        do {
            $x = $Stream.ReadByte()
            if ($x -lt 0 -or $i -gt 4) { throw 'respuesta cortada' }
            $n = $n -bor (($x -band 0x7F) -shl (7 * $i)); $i++
        } while ($x -band 0x80)
        $n
    }

    $destino = Resolver-DestinoMinecraft -Direccion $Direccion
    $cliente = New-Object System.Net.Sockets.TcpClient
    try {
        $intento = $cliente.BeginConnect($destino.Host, $destino.Puerto, $null, $null)
        if (-not $intento.AsyncWaitHandle.WaitOne(8000)) { return $false }
        $cliente.EndConnect($intento)
        $stream = $cliente.GetStream()
        $stream.ReadTimeout = 8000

        $hostBytes = [System.Text.Encoding]::UTF8.GetBytes($destino.Host)
        $datos = New-Object System.Collections.Generic.List[byte]
        $datos.AddRange([byte[]](Codificar-VarInt 0))      # paquete handshake
        $datos.AddRange([byte[]](Codificar-VarInt 767))    # protocolo de 1.21.1 (solo informativo para el status)
        $datos.AddRange([byte[]](Codificar-VarInt $hostBytes.Length))
        $datos.AddRange($hostBytes)
        $datos.Add([byte](($destino.Puerto -shr 8) -band 0xFF))
        $datos.Add([byte]($destino.Puerto -band 0xFF))
        $datos.AddRange([byte[]](Codificar-VarInt 1))      # siguiente estado: status
        $paquete = New-Object System.Collections.Generic.List[byte]
        $paquete.AddRange([byte[]](Codificar-VarInt $datos.Count))
        $paquete.AddRange($datos)
        $paquete.AddRange([byte[]](Codificar-VarInt 1))    # largo del status request
        $paquete.AddRange([byte[]](Codificar-VarInt 0))    # status request
        $stream.Write($paquete.ToArray(), 0, $paquete.Count)

        [void](Leer-VarInt $stream)                        # largo total
        return ((Leer-VarInt $stream) -eq 0)               # id 0 = respuesta de status
    } catch {
        return $false
    } finally {
        $cliente.Close()
    }
}

function Despertar-SiDuerme {
    <#  El panel del dueno duerme el servidor a los 10 min sin nadie y deja un
        "portero" en el puerto: contesta el ping con "Durmiendo..." y, al
        recibir un login, prende el servidor (tarda ~1 min) y echa al que
        entro con "volve en 2 minutos". Si el juego entrara directo ahi, el
        amigo queda en la pantalla de desconectado (visto el 15/11/2026).
        Esto lo despierta antes de abrir el juego, que tarda mas en cargar
        que el servidor en prender. Devuelve $true si lo desperto. #>
    param([Parameter(Mandatory = $true)][string]$Direccion, [string]$Nombre = '')
    function VarInt([int]$Valor) {
        $b = New-Object System.Collections.Generic.List[byte]
        do { $x = $Valor -band 0x7F; $Valor = $Valor -shr 7; if ($Valor -ne 0) { $x = $x -bor 0x80 }; $b.Add([byte]$x) } while ($Valor -ne 0)
        , $b.ToArray()
    }
    function Paquete([byte[]]$Datos) {
        $p = New-Object System.Collections.Generic.List[byte]
        $p.AddRange([byte[]](VarInt $Datos.Length)); $p.AddRange($Datos); , $p.ToArray()
    }
    function LeerVarInt($Stream) {
        $n = 0; $i = 0
        do { $x = $Stream.ReadByte(); if ($x -lt 0 -or $i -gt 4) { throw 'respuesta cortada' }; $n = $n -bor (($x -band 0x7F) -shl (7 * $i)); $i++ } while ($x -band 0x80)
        $n
    }
    function Saludo([string]$Host2, [int]$Puerto, [int]$Estado) {
        $h = [System.Text.Encoding]::UTF8.GetBytes($Host2)
        $d = New-Object System.Collections.Generic.List[byte]
        $d.AddRange([byte[]](VarInt 0)); $d.AddRange([byte[]](VarInt 763))
        $d.AddRange([byte[]](VarInt $h.Length)); $d.AddRange($h)
        $d.Add([byte](($Puerto -shr 8) -band 0xFF)); $d.Add([byte]($Puerto -band 0xFF))
        $d.AddRange([byte[]](VarInt $Estado))
        Paquete $d.ToArray()
    }
    function Conectar($Destino) {
        $c = New-Object System.Net.Sockets.TcpClient
        $i = $c.BeginConnect($Destino.Host, $Destino.Puerto, $null, $null)
        if (-not $i.AsyncWaitHandle.WaitOne(8000)) { $c.Close(); throw 'no conecta' }
        $c.EndConnect($i); $c.GetStream().ReadTimeout = 8000; $c
    }

    $destino = Resolver-DestinoMinecraft -Direccion $Direccion
    # 1) ping: si no dice "Durmiendo", no hay nada que hacer
    $cliente = $null
    try {
        $cliente = Conectar $destino
        $s = $cliente.GetStream()
        $saludo = Saludo $destino.Host $destino.Puerto 1
        $s.Write($saludo, 0, $saludo.Length)
        $pedido = Paquete ([byte[]](VarInt 0))
        $s.Write($pedido, 0, $pedido.Length)
        [void](LeerVarInt $s)
        if ((LeerVarInt $s) -ne 0) { return $false }
        $largo = LeerVarInt $s
        if ($largo -le 0 -or $largo -gt 1MB) { return $false }
        $buf = New-Object byte[] $largo; $leidos = 0
        while ($leidos -lt $largo) { $n = $s.Read($buf, $leidos, $largo - $leidos); if ($n -le 0) { break }; $leidos += $n }
        $json = [System.Text.Encoding]::UTF8.GetString($buf, 0, $leidos)
        if ($json -notmatch 'Durmiendo' -or $json -match '"(forgeData|modinfo)"') { return $false }
    } catch { return $false } finally { if ($cliente) { $cliente.Close() } }

    # 2) login: el portero prende el servidor
    $nombre = ($Nombre -replace '[^A-Za-z0-9_]', '')
    if (-not $nombre) { $nombre = 'Treehouse' }
    if ($nombre.Length -gt 16) { $nombre = $nombre.Substring(0, 16) }
    $cliente = $null
    try {
        $cliente = Conectar $destino
        $s = $cliente.GetStream()
        $saludo = Saludo ($destino.Host + "`0FML3`0") $destino.Puerto 2
        $s.Write($saludo, 0, $saludo.Length)
        $n = [System.Text.Encoding]::UTF8.GetBytes($nombre)
        $d = New-Object System.Collections.Generic.List[byte]
        $d.AddRange([byte[]](VarInt 0)); $d.AddRange([byte[]](VarInt $n.Length)); $d.AddRange($n); $d.Add([byte]0)
        $login = Paquete $d.ToArray()
        $s.Write($login, 0, $login.Length)
        try { [void]$s.ReadByte() } catch {}
        Escribir-Log "El servidor $Direccion dormia: le mande un login para despertarlo."
        return $true
    } catch { return $false } finally { if ($cliente) { $cliente.Close() } }
}

function Buscar-JuegoAbierto {
    <#  Procesos de Java que estan corriendo ESTA instalacion (el comando
        lleva --gameDir con la carpeta). Si el amigo abre JUGAR.bat con el
        juego ya abierto, sincronizar los mods choca con los .jar en uso y
        se abriria un segundo juego encima. #>
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego)
    try {
        @(Get-CimInstance Win32_Process -Filter "Name = 'java.exe' OR Name = 'javaw.exe'" -ErrorAction Stop |
            Where-Object { $_.CommandLine -and $_.CommandLine.IndexOf($CarpetaJuego, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 })
    } catch {
        @()
    }
}

function Esperar-JuegoCerrado {
    <#  Si el juego de esta instalacion ya esta abierto, lo avisa y deja
        elegir: cerrarlo desde aca (por si quedo colgado) o salir. Devuelve
        solo cuando no queda ninguno abierto. #>
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego, [int]$CodigoSiSale = 0)
    $abiertos = @(Buscar-JuegoAbierto -CarpetaJuego $CarpetaJuego)
    if (-not $abiertos.Count) { return }
    Advertencia 'El juego ya está abierto (quedó abierto de antes).'
    $cerrarlo = $false
    if ($script:UsarVentanas) {
        try {
            $op = Mostrar-Pregunta -Texto 'El juego ya está abierto (quedó abierto de antes). Si está colgado o no lo ves, lo puedo cerrar y abrirlo de nuevo.' -Botones @('Seguir en el que ya está abierto', 'Cerrarlo y abrirlo de nuevo') -PorDefecto 0 -Cancelar 0
            $cerrarlo = ($op -eq 1)
        } catch {
            Escribir-Log "La ventana de la pregunta fallo, sigo por la consola: $($_.Exception.Message)"
            Volver-AConsola
        }
    }
    if (-not $script:UsarVentanas) {
        $resp = Read-Host "Si está colgado o no lo ves, escribí 'cerrar' y lo cierro yo. Si no, apretá ENTER y seguí jugando en el que ya está abierto"
        $cerrarlo = ($resp -match '^\s*cerrar\s*$')
    }
    if (-not $cerrarlo) {
        Info 'Listo, no toco nada. Seguí jugando en el que ya tenés abierto.'
        # Con ventanas la persona ya eligio en la pregunta: no hace falta otro cartel.
        if ($script:UsarVentanas) { $script:SinPausaAlSalir = $true }
        Pausar-Y-Salir $CodigoSiSale
    }
    foreach ($p in $abiertos) { Matar-ArbolProceso -Id $p.ProcessId }
    $n = 0
    while (@(Buscar-JuegoAbierto -CarpetaJuego $CarpetaJuego).Count -and $n -lt 15) { Start-Sleep -Seconds 1; $n++ }
    Escribir-Log "Cerre $($abiertos.Count) proceso(s) del juego que habian quedado abiertos."
    Ok 'Cerré el juego que había quedado abierto.'
}

function Obtener-JavaSinConsola {
    <#  java.exe es un programa de consola: lanzado con Start-Process abre
        su propia ventana negra, y si el amigo la cierra el juego muere de
        golpe (codigo 0xC000013A). Paso en la prueba del 30/09/2026 con el
        java.exe de "Oracle\Java\javapath". javaw.exe, al lado, es el mismo
        Java sin consola: se usa ese si existe. #>
    param([Parameter(Mandatory = $true)][string]$JavaExe)
    $javaw = Join-Path (Split-Path -Parent $JavaExe) 'javaw.exe'
    if ((Split-Path -Leaf $JavaExe) -ieq 'java.exe' -and (Test-Path -LiteralPath $javaw)) { return $javaw }
    return $JavaExe
}

# Codigo de salida cuando se cierra la consola del proceso (o Ctrl+C):
# STATUS_CONTROL_C_EXIT. No es un crash del juego, lo cerro alguien.
$CodigoCierreDeConsola = -1073741510

# ============================================== servidor y pack desparejos ===
# Paso el 30/09/2026: el dueno cambio los mods del servidor y el FTP siguio
# entregando el pack viejo. NeoForge rechaza al amigo con su pantalla de
# "Connection Lost" (canal por canal) y el launcher se quedaba en "Entrando
# al servidor..." sin decir nada.

function Get-FirmaPack {
    <#  Lo que importa del servidor.json para saber si el pack cambio: juego,
        cargador, Java y los mods (por sha1). La fecha "generado" y lo demas
        no cuentan. #>
    param([Parameter(Mandatory = $true)]$Manifiesto)
    $partes = @()
    foreach ($campo in 'minecraft', 'cargador', 'version', 'java') {
        $partes += $(if ($Manifiesto.PSObject.Properties[$campo]) { [string]$Manifiesto.$campo } else { '' })
    }
    $shas = Get-ShaDelManifiesto -Manifiesto $Manifiesto
    $partes += @($shas | ForEach-Object { $_.ToLowerInvariant() } | Sort-Object)
    $partes -join '|'
}

function Hay-PackNuevo {
    <#  $true si el servidor.json del FTP ya es otro pack (y esta completo:
        uno a medio publicar no cuenta). Nunca tira error: si el FTP no
        contesta, $false. #>
    param([Parameter(Mandatory = $true)][string]$Enlace, [Parameter(Mandatory = $true)][string]$Firma)
    try {
        $m = Get-ManifiestoFtp -Enlace $Enlace
        if ($m.PSObject.Properties['completo'] -and -not $m.completo) {
            Escribir-Log 'El servidor.json del FTP esta a medio publicar: todavia no cuenta como pack nuevo.'
            return $false
        }
        if ((Get-FirmaPack -Manifiesto $m) -ne $Firma) {
            Escribir-Log 'El servidor.json del FTP cambio: hay pack nuevo.'
            return $true
        }
        return $false
    } catch {
        Escribir-Log "No pude revisar si hay pack nuevo: $(Ocultar-Clave ([string]$_.Exception.Message))"
        return $false
    }
}

function Resumir-ModsDistintos {
    <#  De las lineas "Channel [modid:canal] failed to connect: <motivo>"
        que deja NeoForge, los mods por tipo de problema (sin repetir, en el
        orden en que aparecen): Faltan (el servidor los tiene y este juego
        no), Sobran (al reves) y Otros (otra version). Cada uno es
        @{ Nombre; ModId }. El motivo viene en el idioma del juego. #>
    param([AllowEmptyCollection()][object[]]$Canales)
    $listas = @{
        Faltan = New-Object System.Collections.ArrayList
        Sobran = New-Object System.Collections.ArrayList
        Otros  = New-Object System.Collections.ArrayList
    }
    $vistos = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($c in @($Canales)) {
        $texto = [string]$c.Texto
        $modId = ([string]$c.Canal -split ':')[0]
        $nombre = if ($texto -match '"([^"]+)"') { $Matches[1] } else { $modId }
        $tipo = if ($texto -match 'missing on the client side|no est\S* en el lado del cliente') { 'Faltan' }
        elseif ($texto -match 'missing on the server side|no est\S* en el lado del servidor') { 'Sobran' }
        else { 'Otros' }
        if (-not $vistos.Add("$tipo|$nombre")) { continue }
        [void]$listas[$tipo].Add(@{ Nombre = $nombre; ModId = $modId })
    }
    @{ Faltan = @($listas.Faltan); Sobran = @($listas.Sobran); Otros = @($listas.Otros) }
}

function Formatear-ListaMods {
    <#  "A, B, C y 3 mas" (los primeros $Maximo). #>
    param([AllowEmptyCollection()][object[]]$Mods, [int]$Maximo = 4)
    $nombres = @($Mods | ForEach-Object { $_.Nombre })
    if ($nombres.Count -le $Maximo) { return ($nombres -join ', ') }
    "$(($nombres[0..($Maximo - 1)]) -join ', ') y $($nombres.Count - $Maximo) más"
}

function Buscar-ModsApartadosQueFaltan {
    <#  Los mods que le faltan al juego para entrar y que el arreglador
        aparto en ESTA PC (ahi el problema no es el pack del dueno). Compara
        por nombre y por modid contra el nombre de archivo, sin espacios ni
        simbolos. Devuelve los nombres de archivo apartados que coinciden. #>
    param([AllowEmptyCollection()][object[]]$Faltan, [AllowEmptyCollection()][string[]]$ModsApartados)
    $limpiar = { param($t) ([string]$t).ToLowerInvariant() -replace '[^a-z0-9]', '' }
    $res = @()
    foreach ($archivo in @($ModsApartados | Where-Object { $_ })) {
        $a = & $limpiar $archivo
        foreach ($f in @($Faltan)) {
            $claves = @((& $limpiar $f.Nombre), (& $limpiar $f.ModId)) | Where-Object { $_.Length -ge 3 }
            if (@($claves | Where-Object { $a.Contains($_) }).Count) { $res += $archivo; break }
        }
    }
    $res
}

function Explicar-ModsDistintos {
    <#  Le explica al amigo, en criollo, que el servidor lo rechazo porque
        los mods no son los mismos, y que no es su PC (salvo que el que
        falta sea uno que el arreglador aparto aca). #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Resumen,
        [AllowEmptyCollection()][string[]]$ModsApartados = @(),
        [switch]$VaARevisar
    )
    Write-Host ''
    if (@($Resumen.Faltan).Count) {
        Falla "No pudiste entrar: el servidor tiene mods que tu juego no tiene ($(Formatear-ListaMods $Resumen.Faltan))."
    }
    if (@($Resumen.Sobran).Count) {
        Falla "No pudiste entrar: tu juego tiene mods que el servidor no tiene ($(Formatear-ListaMods $Resumen.Sobran))."
    }
    if (@($Resumen.Otros).Count) {
        Falla "No pudiste entrar: hay mods que no son de la misma versión que los del servidor ($(Formatear-ListaMods $Resumen.Otros))."
    }
    $apartados = @(Buscar-ModsApartadosQueFaltan -Faltan $Resumen.Faltan -ModsApartados $ModsApartados)
    if ($apartados.Count) {
        Advertencia "Ojo: el arreglador apartó en esta PC $($apartados -join ', ') porque rompía el juego, y el servidor lo necesita. Avisale al dueño y pasale el archivo instalar-registro.txt (no tiene tu clave)."
        return
    }
    Info 'No es tu PC ni hay nada roto: el servidor y el pack que entrega el dueño no tienen los mismos mods. Pasa cuando el dueño cambia los mods del servidor y todavía no subió el pack nuevo para los amigos. Avisale.'
    if ($VaARevisar) {
        Info 'Me fijo cada un minuto si ya lo subió: apenas este, cierro el juego, bajo lo nuevo y entrás solo. Mientras tanto podés jugar un mundo tuyo: si estás adentro de un mundo, no te cierro el juego.'
    }
}

function Esperar-PackNuevo {
    <#  Ya con el juego cerrado despues de un rechazo por mods distintos:
        si el dueno todavia no subio el pack nuevo, ofrece quedarse
        esperandolo. $true cuando aparece (hay que reabrir el launcher);
        $false si el amigo no quiere esperar o pasaron $Minutos. #>
    param(
        [string]$Enlace,
        [Parameter(Mandatory = $true)][string]$Firma,
        [double]$Minutos = 180,
        [int]$CadaSegundos = 60
    )
    if (-not $Enlace) { return $false }
    if (Hay-PackNuevo -Enlace $Enlace -Firma $Firma) { Ok 'El dueño ya subió el pack nuevo.'; return $true }
    Write-Host ''
    if (-not (Preguntar-SiNo -Pregunta 'Me quedo esperando a que el dueño suba el pack nuevo, y apenas este te abro el juego?' -PorDefecto $true)) {
        Info 'Cuando el dueño te avise, abrí de nuevo el launcher: lo nuevo se baja solo.'
        return $false
    }
    if ($script:UsarVentanas) {
        Titulo 'Esperando el pack nuevo'
        Info 'El dueño todavía no lo subió. Apenas este, te abro el juego. Para dejar de esperar, apretá Cancelar.'
    } else {
        Info 'Esperando el pack nuevo... (podés minimizar esta ventana; para dejar de esperar, cerrala)'
    }
    $hasta = (Get-Date).AddMinutes($Minutos)
    $ultimoAviso = Get-Date
    while ((Get-Date) -lt $hasta) {
        Start-Sleep -Seconds $CadaSegundos
        if (Hay-PackNuevo -Enlace $Enlace -Firma $Firma) { Ok 'El dueño ya subió el pack nuevo!'; return $true }
        if (((Get-Date) - $ultimoAviso).TotalMinutes -ge 10) {
            $ultimoAviso = Get-Date
            Info "Sigo esperando ($(Get-Date -Format 'HH:mm'))..."
        }
    }
    Advertencia "Pasaron $([math]::Round($Minutos / 60, 1)) horas y el dueño no subió el pack nuevo. Cuando te avise, abrí de nuevo el launcher."
    $false
}

function Reabrir-Launcher {
    <#  Vuelve a correr este launcher de cero en la misma ventana, sin
        preguntar lo del enlace (-Seguir): el flujo de siempre se encarga de
        lo que haya cambiado en el pack (mods, cargador, Java, shaders).
        Este proceso se queda con el turno mientras tanto (el nuevo no lo
        pide), asi otro doble clic sigue viendo que hay uno abierto. Sale
        con el codigo del nuevo; el nuevo es el que anota el "fin". #>
    Escribir-Log 'Reabro el launcher para bajar el pack nuevo.'
    # La ventana de progreso la abre de nuevo el launcher nuevo.
    Terminar-Ventanas
    $ps = (Get-Process -Id $PID).Path
    $argumentos = ConvertTo-LineaDeArgumentos @('-STA', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $RaizScript 'jugar.ps1'), '-Seguir')
    $hijo = Start-Process -FilePath $ps -ArgumentList $argumentos -NoNewWindow -PassThru
    [void]$hijo.Handle
    $hijo.WaitForExit()
    exit $hijo.ExitCode
}

# ============================================== clave de cada jugador ===
# Desde el 09/10/2026 el servidor tiene el mod Basic Login (solo de servidor):
# al entrar hay que escribir /register <clave> <clave> la primera vez (eso NO
# deja logueado) y despues /login <clave>. El launcher lo escribe solo con la
# clave de cada amigo, que queda guardada en su PC (protegida por Windows, solo
# la lee su usuario). Textos del mod, confirmados por el panel:
#   al entrar:        "Please login or register then login to be able to play"
#   clave mala (o sin registrar): "Incorrect Password"
#   login ok:         "Logged in successfully"
#   register ok:      "Registration successful. You can now log in."
#   ya registrado:    "You are already registered. Please log in."
#   a los 100 s sin login lo echa: "You have been kicked for not logging in"

function Test-ClaveValida {
    param([string]$Clave)
    $Clave -match '^[A-Za-z0-9_.+-]{4,32}$'
}

function Get-ClaveGuardada {
    <#  La clave que este amigo eligio para su nombre ('' si no hay, o si es de
        otro nombre o de otra PC). #>
    param([string]$Nombre)
    try {
        $c = Leer-ConfigCruda
        if (-not $c -or -not $c.PSObject.Properties['claveProtegida'] -or -not $c.claveProtegida) { return '' }
        if ($c.PSObject.Properties['claveDe'] -and [string]$c.claveDe -ne $Nombre) { return '' }
        $seguro = ConvertTo-SecureString -String ([string]$c.claveProtegida)
        $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($seguro)
        try { return [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) } finally { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
    } catch { '' }
}

function Guardar-ClaveLocal {
    param([string]$Nombre, [string]$Clave)
    try {
        $seguro = ConvertTo-SecureString -String $Clave -AsPlainText -Force
        Guardar-CampoConfig -Nombre 'claveProtegida' -Valor (ConvertFrom-SecureString -SecureString $seguro)
        Guardar-CampoConfig -Nombre 'claveDe' -Valor $Nombre
    } catch { Escribir-Log "No pude guardar la clave en esta PC: $($_.Exception.Message)" }
}

function Pedir-ClaveJuego {
    <#  Le pide al amigo su clave del servidor. $null si cancela. -Motivo:
        '' (primera vez), 'mala' (no es la de su cuenta) o 'cambiar'. #>
    param([string]$Nombre, [string]$Motivo = '')
    $texto = switch ($Motivo) {
        'mala' { 'La clave que tenía no es la de tu cuenta. Escribí la correcta (una sola palabra). Si no la recordas, pedile al dueño que te la borre.' }
        'cambiar' { 'Escribí la clave con la que te registraste en el servidor (una sola palabra de 4 a 32: letras, números o _ - . +). Es la que el launcher escribe por vos al entrar.' }
        default { 'El servidor pide una clave para que nadie entre con tu nombre. Si es tu primera vez, INVENTALA vos ahora: no hay ninguna de antes. Una sola palabra de 4 a 32 (letras, números o _ - . +). El launcher la escribe solo. Si ya te registraste en otra PC, poné esa.' }
    }
    $problema = 'La clave tiene que ser una sola palabra de 4 a 32 letras, números o _ - . +'
    if ($script:UsarVentanas) {
        try {
            $r = Mostrar-PedirTexto -Encabezado 'TU CLAVE' -Pregunta $texto -Validar { param($t) if (Test-ClaveValida $t.Trim()) { $null } else { 'La clave tiene que ser una sola palabra de 4 a 32 letras, números o _ - . +' } }
            if ($null -ne $r) { return $r.Trim() }
            return $null
        } catch {
            Escribir-Log "La ventana de la clave fallo, sigo por la consola: $($_.Exception.Message)"
            Volver-AConsola
        }
    }
    Write-Host $texto
    while ($true) {
        $c = (Leer-Linea 'Tu clave (ENTER sin escribir nada = dejarlo para después)').Trim()
        if (-not $c) { return $null }
        if (Test-ClaveValida $c) { return $c }
        Advertencia $problema
    }
}

function Cambiar-ClaveGuardada {
    param([string]$Nombre)
    $c = Pedir-ClaveJuego -Nombre $Nombre -Motivo 'cambiar'
    if ($null -eq $c) { return }
    Guardar-ClaveLocal -Nombre $Nombre -Clave $c
    Ok 'Listo: esa es la clave que el launcher escribe por vos al entrar al servidor.'
}

function Enviar-ComandoAlJuego {
    <#  Escribe un comando en el chat del juego (abre el chat con la tecla T,
        escribe y manda con ENTER). $true si pudo ponerle el foco a la ventana
        del juego y mandar las teclas. Nunca escribe la clave en el registro. #>
    param([Parameter(Mandatory = $true)]$Proceso, [Parameter(Mandatory = $true)][string]$Comando)
    try {
        if (-not ('JmrTeclas' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Threading;
public static class JmrTeclas {
    [StructLayout(LayoutKind.Sequential)] struct MOUSEINPUT { public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)] struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Explicit)] struct INPUTUNION { [FieldOffset(0)] public MOUSEINPUT mi; [FieldOffset(0)] public KEYBDINPUT ki; }
    [StructLayout(LayoutKind.Sequential)] struct INPUT { public uint type; public INPUTUNION u; }
    [DllImport("user32.dll", SetLastError = true)] static extern uint SendInput(uint n, INPUT[] p, int size);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern uint MapVirtualKey(uint c, uint t);
    [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    static void Enviar(ushort vk, ushort scan, uint flags) {
        INPUT[] a = new INPUT[1];
        a[0].type = 1; a[0].u.ki.wVk = vk; a[0].u.ki.wScan = scan; a[0].u.ki.dwFlags = flags;
        SendInput(1, a, Marshal.SizeOf(typeof(INPUT)));
    }
    public static bool Enfocar(IntPtr h) {
        if (IsIconic(h)) ShowWindow(h, 9);
        keybd_event(0x12, 0, 0, UIntPtr.Zero); keybd_event(0x12, 0, 2, UIntPtr.Zero);
        SetForegroundWindow(h);
        for (int i = 0; i < 15; i++) { if (GetForegroundWindow() == h) return true; Thread.Sleep(100); }
        return GetForegroundWindow() == h;
    }
    public static void Tecla(ushort vk) {
        ushort sc = (ushort)MapVirtualKey(vk, 0);
        Enviar(vk, sc, 0); Thread.Sleep(50); Enviar(vk, sc, 2); Thread.Sleep(50);
    }
    public static void Texto(string s) {
        foreach (char c in s) { Enviar(0, c, 4); Thread.Sleep(20); Enviar(0, c, 6); Thread.Sleep(20); }
    }
}
'@
        }
        $Proceso.Refresh()
        $h = $Proceso.MainWindowHandle
        if ($h -eq [IntPtr]::Zero) { return $false }
        if (-not [JmrTeclas]::Enfocar($h)) { return $false }
        Start-Sleep -Milliseconds 300
        [JmrTeclas]::Tecla(0x54)
        Start-Sleep -Milliseconds 400
        [JmrTeclas]::Texto($Comando)
        Start-Sleep -Milliseconds 200
        [JmrTeclas]::Tecla(0x0D)
        return $true
    } catch {
        Escribir-Log "No pude escribir en el juego: $($_.Exception.Message)"
        return $false
    }
}

function Nuevo-EstadoLogin {
    @{ Log = @{ Pos = [long]0; Resto = '' }; Fase = 'espera'; Clave = ''; ClaveNueva = $false; Registrado = $false
        RegistroProbado = $false; Intentos = 0; UltimoEnvio = [datetime]::MinValue; Rindio = $false }
}

function Atender-LoginServidor {
    <#  Mira el log del juego y, cuando el servidor pide la clave, la escribe:
        primero /login; si dice "Incorrect Password" (clave mala, o todavia no
        registrado) prueba /register una vez y despues /login. Si la clave
        guardada no es la de la cuenta, o no hay ninguna, se la pide al amigo.
        Si no puede escribir en el juego, le explica que escribir. #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Estado,
        [Parameter(Mandatory = $true)]$Proceso,
        [Parameter(Mandatory = $true)][string]$Ruta,
        [string]$Nombre
    )
    $mandar = {
        param($tipo)
        $Estado.Intentos++
        $Estado.UltimoEnvio = [datetime]::Now
        $Estado.Fase = $tipo
        $c = $Estado.Clave
        $texto = if ($tipo -eq 'registro') { "/register $c $c" } else { "/login $c" }
        if (-not (Enviar-ComandoAlJuego -Proceso $Proceso -Comando $texto)) { Escribir-Log "No pude escribir el comando de $tipo en la ventana del juego (intento $($Estado.Intentos))." }
    }
    $rendirse = {
        $Estado.Rindio = $true
        Advertencia 'No pude escribir tu clave solo. Escribila vos en el chat del juego (tecla T), todo en minúsculas: /login TUCLAVE. Si es la primera vez que entrás, la clave la inventas vos: /register TUCLAVE TUCLAVE y después /login TUCLAVE.'
    }
    $pedirOtra = {
        $c = Pedir-ClaveJuego -Nombre $Nombre -Motivo 'mala'
        if ($null -eq $c) { & $rendirse } else { $Estado.Clave = $c; $Estado.ClaveNueva = $true; $Estado.Intentos = 0; & $mandar 'login' }
    }
    foreach ($linea in @(Leer-LineasNuevasLog -Estado $Estado.Log -Ruta $Ruta)) {
        if ($Estado.Rindio -or $linea -notmatch '^\[') { continue }
        if ($linea -match 'Please login or register then login to be able to play') {
            if ($Estado.Fase -in 'espera', 'listo', 'kick') {
                if (-not $Estado.Clave) {
                    $Estado.Clave = Get-ClaveGuardada -Nombre $Nombre
                    if (-not $Estado.Clave) {
                        $c = Pedir-ClaveJuego -Nombre $Nombre
                        if ($null -ne $c) { $Estado.Clave = $c; $Estado.ClaveNueva = $true }
                    }
                }
                if ($Estado.Clave) { $Estado.Intentos = 0; & $mandar 'login' } else { & $rendirse }
            }
            continue
        }
        if ($linea -match 'Logged in successfully') {
            if ($Estado.Fase -ne 'listo') {
                $Estado.Fase = 'listo'
                if ($Estado.ClaveNueva) { Guardar-ClaveLocal -Nombre $Nombre -Clave $Estado.Clave; $Estado.ClaveNueva = $false }
                Ok 'Entraste al servidor con tu clave.'
            }
            continue
        }
        if ($linea -match 'Incorrect Password') {
            if ($Estado.Fase -ne 'login') { continue }
            if (-not $Estado.Registrado -and -not $Estado.RegistroProbado) { $Estado.RegistroProbado = $true; & $mandar 'registro' }
            else { & $pedirOtra }
            continue
        }
        if ($linea -match 'Registration successful') {
            $Estado.Registrado = $true; $Estado.ClaveNueva = $true
            & $mandar 'login'
            continue
        }
        if ($linea -match 'You are already registered') {
            $Estado.Registrado = $true
            & $pedirOtra
            continue
        }
        if ($linea -match 'kicked for not logging in') {
            $Estado.Fase = 'kick'
            Advertencia 'El servidor te echo por no entrar con la clave a tiempo. Entrá de nuevo desde Multijugador: el launcher la escribe solo.'
        }
    }
    if (-not $Estado.Rindio -and $Estado.Fase -in 'login', 'registro' -and ([datetime]::Now - $Estado.UltimoEnvio).TotalSeconds -gt 25) {
        if ($Estado.Intentos -ge 3) { & $rendirse } else { & $mandar $Estado.Fase }
    }
}

# ===================================================================== skin ===
# Desde el 10/10/2026 cada amigo elige su skin en "Mi skin": un .png de su PC
# que el launcher sube al receptor del dueno (POST /skin, con el nick y la
# clave del servidor). El panel la deja en la carpeta del FTP y la anota en
# entrega.skins del servidor.json; cada launcher baja las de todos a
# CustomSkinLoader\LocalSkin y CustomSkinLoader (que viene en el pack) las
# muestra. Nunca se piden skins a Mojang ni a otro servicio: hay nicks del
# servidor que son cuentas de Mojang de gente desconocida. (Antes se probo
# escribir "/skin set ..." en el chat y despues ely.by: ninguno gusto. Los
# campos viejos skin y skinAplicada del config.json ya no se usan.)

$PuertoReceptorSkins = 8140
# Nicks de las skins: el servidor (pirata) acepta tambien punto y guion, y
# el nick termina siendo un nombre de archivo (LocalSkin\skins\<nick>.png):
# todo lo que Windows acepte sin problema y sin comillas en el JSON.
$PatronNickSkin = '^(?!.*\.$)[A-Za-z0-9_-][A-Za-z0-9_.-]{0,15}$'
# Mientras el panel no publique la skin recien subida (lo hace cada minuto),
# la copia local del amigo manda: si no, la proxima sincronizacion la
# sacaria por no estar en la lista.
$MinutosSkinPropia = 15

function Test-PackConSkins {
    <#  $true si el pack trae CustomSkinLoader (sin eso nadie veria las skins). #>
    param($Manifiesto)
    if (-not $Manifiesto -or -not $Manifiesto.PSObject.Properties['entrega'] -or -not $Manifiesto.entrega) { return $false }
    if (-not $Manifiesto.entrega.PSObject.Properties['archivos']) { return $false }
    @($Manifiesto.entrega.archivos | Where-Object { $_ -and $_.PSObject.Properties['archivo'] -and [string]$_.archivo -match '^CustomSkinLoader.*\.jar$' }).Count -gt 0
}

function Get-ManifiestoParaSkins {
    <#  El servidor.json guardado del enlace actual ($null si todavia no hay
        nada instalado). #>
    $c = Leer-Config
    if (-not $c) { return $null }
    Leer-ManifiestoGuardado -Enlace ([string]$c.enlace)
}

function Test-SkinsListas {
    <#  $true si ya se puede elegir la skin (el boton "Mi skin" aparece). #>
    Test-PackConSkins -Manifiesto (Get-ManifiestoParaSkins)
}

function Refrescar-ManifiestoParaMenu {
    <#  Con el zip nuevo el servidor.json guardado todavia no trae
        CustomSkinLoader, y el boton "Mi skin" no aparecia hasta el segundo
        arranque. Si el boton todavia no esta, antes del menu se baja el
        servidor.json (unos segundos, solo si el servidor contesta ya) y, si
        trae CustomSkinLoader, se guarda. Nunca tira error ni pregunta nada:
        si algo falla, el arranque sigue como siempre. #>
    param([Parameter(Mandatory = $true)][string]$Enlace, [string]$EnlaceLocal = '')
    try {
        if (Test-SkinsListas) { return }
        $usar = Resolver-EnlaceFtp -Enlace $Enlace -EnlaceLocal (Armar-EnlaceEnCasa -Enlace $Enlace -EnlaceLocal $EnlaceLocal)
        $d = ConvertFrom-EnlaceFtp -Enlace $usar
        $cliente = New-Object System.Net.Sockets.TcpClient
        try {
            $espera = $cliente.BeginConnect($d.Host, $d.Puerto, $null, $null)
            if (-not ($espera.AsyncWaitHandle.WaitOne(3000) -and $cliente.Connected)) { Escribir-Log 'Menu: el servidor no contesta rapido, no refresco el servidor.json antes del menu.'; return }
        } finally { $cliente.Close() }
        $m = Get-ManifiestoFtp -Enlace $usar
        if (Test-PackConSkins -Manifiesto $m) {
            Guardar-ManifiestoLocal -Manifiesto $m -Enlace $Enlace
            Escribir-Log 'Menu: el servidor ya trae CustomSkinLoader, guardo el servidor.json para mostrar "Mi skin".'
        }
    } catch { Escribir-Log "Menu: no pude refrescar el servidor.json antes del menu: $($_.Exception.Message)" }
}
function Get-SkinsDelServidor {
    <#  entrega.skins del servidor.json, solo las entradas que estan bien
        (nick valido, archivo skin-<sha1>.png, hasta 1 MB). Sin el campo, @(). #>
    param($Manifiesto)
    $lista = New-Object System.Collections.Generic.List[object]
    if (-not $Manifiesto -or -not $Manifiesto.PSObject.Properties['entrega'] -or -not $Manifiesto.entrega) { return @() }
    if (-not $Manifiesto.entrega.PSObject.Properties['skins']) { return @() }
    $vistos = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($s in @($Manifiesto.entrega.skins)) {
        if (-not $s) { continue }
        $nombre = ''; $archivo = ''; $sha = ''; $tam = [long]0; $modelo = 'clasico'
        try {
            if ($s.PSObject.Properties['nombre']) { $nombre = [string]$s.nombre }
            if ($s.PSObject.Properties['archivo']) { $archivo = [string]$s.archivo }
            if ($s.PSObject.Properties['sha1']) { $sha = ([string]$s.sha1).ToLower() }
            if ($s.PSObject.Properties['tamano']) { $tam = [long]$s.tamano }
            if ($s.PSObject.Properties['modelo'] -and [string]$s.modelo -eq 'fino') { $modelo = 'fino' }
        } catch { continue }
        if ($nombre -notmatch $script:PatronNickSkin -or $sha -notmatch '^[0-9a-f]{40}$') { continue }
        if ($archivo -cne "skin-$sha.png" -or $tam -lt 1 -or $tam -gt 1MB) { continue }
        if (-not $vistos.Add($nombre)) { continue }
        $lista.Add([pscustomobject]@{ Nombre = $nombre; Archivo = $archivo; Sha1 = $sha; Tamano = $tam; Modelo = $modelo })
    }
    $lista.ToArray()
}

function Get-CarpetaSkinsLocal {
    <#  CustomSkinLoader\LocalSkin de la instalacion. #>
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego)
    Join-Path $CarpetaJuego 'CustomSkinLoader\LocalSkin'
}

function Get-SkinLocal {
    <#  La skin que este jugador tiene puesta en esta PC: @{ Ruta; Modelo } o
        $null. #>
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego, [Parameter(Mandatory = $true)][string]$Jugador)
    $raiz = Get-CarpetaSkinsLocal -CarpetaJuego $CarpetaJuego
    foreach ($par in @(@('finas', 'fino'), @('skins', 'clasico'))) {
        $ruta = Join-Path $raiz "$($par[0])\$Jugador.png"
        if (Test-Path -LiteralPath $ruta) { return @{ Ruta = $ruta; Modelo = $par[1] } }
    }
    $null
}

function Poner-SkinLocal {
    <#  Deja la skin del jugador en skins\ (brazos normales) o finas\, y la
        saca de la otra. Sin -Ruta, la saca de las dos. #>
    param(
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [Parameter(Mandatory = $true)][string]$Jugador,
        [string]$Ruta = '',
        [string]$Modelo = 'clasico'
    )
    $raiz = Get-CarpetaSkinsLocal -CarpetaJuego $CarpetaJuego
    $va = if ($Modelo -eq 'fino') { 'finas' } else { 'skins' }
    foreach ($sub in 'skins', 'finas') {
        $destino = Join-Path $raiz "$sub\$Jugador.png"
        if ($Ruta -and $sub -eq $va) {
            New-Item -ItemType Directory -Path (Join-Path $raiz $sub) -Force | Out-Null
            if ([System.IO.Path]::GetFullPath($Ruta) -ne [System.IO.Path]::GetFullPath($destino)) { Copy-Item -LiteralPath $Ruta -Destination $destino -Force }
        } elseif (Test-Path -LiteralPath $destino) {
            Remove-Item -LiteralPath $destino -Force
        }
    }
}

function Escribir-ConfigCsl {
    <#  La config de CustomSkinLoader: solo las carpetas locales (finas\
        primero, con brazos finos; despues skins\), nunca Mojang ni otro
        servicio. Se escribe en cada arranque: si alguien la toca, vuelve.
        Los nombres de la lista son propios a proposito: CustomSkinLoader
        rearma las entradas que se llaman como las suyas ("LocalSkin"...).
        Nunca tira error. #>
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego)
    try {
        $carpeta = Join-Path $CarpetaJuego 'CustomSkinLoader'
        New-Item -ItemType Directory -Path $carpeta -Force | Out-Null
        $config = [ordered]@{
            version                 = '14.27'
            buildNumber             = 0
            loadlist                = @(
                [ordered]@{ name = 'JMR-finas'; type = 'Legacy'; checkPNG = $false; model = 'slim'; skin = 'LocalSkin/finas/{USERNAME}.png'; cape = 'LocalSkin/capes/{USERNAME}.png'; elytra = 'LocalSkin/elytras/{USERNAME}.png' },
                [ordered]@{ name = 'JMR-skins'; type = 'Legacy'; checkPNG = $false; model = 'default'; skin = 'LocalSkin/skins/{USERNAME}.png'; cape = 'LocalSkin/capes/{USERNAME}.png'; elytra = 'LocalSkin/elytras/{USERNAME}.png' }
            )
            enableCape              = $true
            enableLocalProfileCache = $false
        }
        $texto = $config | ConvertTo-Json -Depth 5
        [System.IO.File]::WriteAllText((Join-Path $carpeta 'CustomSkinLoader.json'), $texto, (New-Object System.Text.UTF8Encoding($false)))
    } catch { Escribir-Log "No pude escribir la config de CustomSkinLoader: $($_.Exception.Message)" }
}

function Get-SkinPropiaReciente {
    <#  Lo ultimo que este jugador hizo en "Mi skin" si fue hace menos de
        $MinutosSkinPropia: @{ Sha1; Modelo; Borrada } o $null. #>
    param([Parameter(Mandatory = $true)][string]$Jugador)
    $c = Leer-ConfigCruda
    if (-not $c -or -not $c.PSObject.Properties['skinPropia'] -or -not $c.skinPropia) { return $null }
    $p = $c.skinPropia
    try {
        if ([string]$p.nombre -ne $Jugador) { return $null }
        $hora = [datetime]::ParseExact([string]$p.hora, 'yyyy-MM-ddTHH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)
        $edad = (Get-Date) - $hora
        if ($edad.TotalMinutes -lt -1 -or $edad.TotalMinutes -gt $script:MinutosSkinPropia) { return $null }
        @{ Sha1 = ([string]$p.sha1).ToLower(); Modelo = $(if ([string]$p.modelo -eq 'fino') { 'fino' } else { 'clasico' }); Borrada = [bool]$p.borrada }
    } catch { $null }
}

function Sync-SkinsFtp {
    <#  Deja CustomSkinLoader\LocalSkin igual a entrega.skins: las baja del
        FTP (guardadas por sha1 en jmr\, asi una que no cambio no se baja de
        nuevo), las copia como <nick>.png en skins\ o finas\ y saca las que
        ya no estan. La del propio jugador recien cambiada se respeta (ver
        $MinutosSkinPropia). Una skin que no baja no corta las demas.
        Devuelve @{ Bajadas; Total; Fallidas }. #>
    param(
        [Parameter(Mandatory = $true)][string]$Enlace,
        [Parameter(Mandatory = $true)]$Manifiesto,
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [string]$Jugador = ''
    )
    $raiz = Get-CarpetaSkinsLocal -CarpetaJuego $CarpetaJuego
    $cache = Join-Path $raiz 'jmr'
    foreach ($sub in 'jmr', 'skins', 'finas') { New-Item -ItemType Directory -Path (Join-Path $raiz $sub) -Force | Out-Null }

    $lista = @(Get-SkinsDelServidor -Manifiesto $Manifiesto)
    $propia = $null
    if ($Jugador) { $propia = Get-SkinPropiaReciente -Jugador $Jugador }
    if ($propia) { $lista = @($lista | Where-Object { $_.Nombre -ne $Jugador }) }

    $d = ConvertFrom-EnlaceFtp -Enlace $Enlace
    $bajadas = 0
    $fallidas = 0
    $bajoAlgo = $false
    # Lo que tiene que quedar en cada carpeta (nick.png) y en el cache.
    $quedan = @{
        skins = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
        finas = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
        jmr   = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    }
    try {
        foreach ($s in $lista) {
            $enCache = Join-Path $cache $s.Archivo
            [void]$quedan.jmr.Add($s.Archivo)
            $ya = (Test-Path -LiteralPath $enCache) -and (Get-Item -LiteralPath $enCache).Length -eq $s.Tamano -and (Get-Sha1DeArchivo -Ruta $enCache) -eq $s.Sha1
            if (-not $ya) {
                try {
                    $bajoAlgo = $true
                    Get-ArchivoFtp -Uri ($d.Base + '/' + [System.Uri]::EscapeDataString($s.Archivo)) -Credencial $d.Credencial -Destino $enCache -Sha1 $s.Sha1 -Tamano $s.Tamano -Intentos 2
                    $bajadas++
                } catch {
                    $fallidas++
                    Escribir-Log "No pude bajar la skin de $($s.Nombre): $($_.Exception.Message)"
                    Remove-Item -LiteralPath $enCache -Force -ErrorAction SilentlyContinue
                    continue
                }
            }
            $sub = if ($s.Modelo -eq 'fino') { 'finas' } else { 'skins' }
            [void]$quedan[$sub].Add("$($s.Nombre).png")
            $destino = Join-Path $raiz "$sub\$($s.Nombre).png"
            if (-not (Test-Path -LiteralPath $destino) -or (Get-Sha1DeArchivo -Ruta $destino) -ne $s.Sha1) {
                Copy-Item -LiteralPath $enCache -Destination $destino -Force
            }
        }
    } finally {
        if ($bajoAlgo) { Cerrar-SesionFtp -Base $d.Base -Credencial $d.Credencial }
    }
    if ($propia -and -not $propia.Borrada) {
        $sub = if ($propia.Modelo -eq 'fino') { 'finas' } else { 'skins' }
        [void]$quedan[$sub].Add("$Jugador.png")
    }
    foreach ($sub in 'skins', 'finas', 'jmr') {
        foreach ($a in @(Get-ChildItem -LiteralPath (Join-Path $raiz $sub) -Filter '*.png' -File -ErrorAction SilentlyContinue)) {
            if (-not $quedan[$sub].Contains($a.Name)) { Remove-Item -LiteralPath $a.FullName -Force -ErrorAction SilentlyContinue }
        }
    }
    @{ Bajadas = $bajadas; Total = $lista.Count; Fallidas = $fallidas }
}

function Sync-ExtrasFtp {
    <#  Los archivos del pack que no son mods (entrega.extras): los scripts
        de KubeJS que registran items y bloques propios, sus texturas, los
        libros de Patchouli, etc. Sin ellos el servidor corta al entrar
        ("Missing registry data", 05/11/2026 con Liminal Industries).
        Cada uno es {ruta, archivo, sha1, tamano}: el FTP es plano (el panel
        solo sirve <carpeta>/<archivo>, sin subcarpetas), asi que se baja
        <carpeta>/<archivo> ("extra-<sha1>") y se escribe en <juego>\<ruta>.
        Dos rutas con el mismo contenido comparten "archivo": se baja una
        vez y se copia. Los de 0 bytes se crean sin bajar nada. Solo se
        aceptan rutas dentro de kubejs/, config/, defaultconfigs/ o
        patchouli_books/. Los que se entregaron antes y ya no estan se
        borran (lista en launcher-extras.json); lo demas no se toca.
        Devuelve @{ Bajados; Total; Sacados }. #>
    param(
        [Parameter(Mandatory = $true)][string]$Enlace,
        [Parameter(Mandatory = $true)]$Manifiesto,
        [Parameter(Mandatory = $true)][string]$CarpetaJuego
    )
    $raices = @('kubejs', 'config', 'defaultconfigs', 'patchouli_books')
    $shaVacio = 'da39a3ee5e6b4b0d3255bfef95601890afd80709'
    $lista = New-Object System.Collections.Generic.List[object]
    if ($Manifiesto.PSObject.Properties['entrega'] -and $Manifiesto.entrega -and $Manifiesto.entrega.PSObject.Properties['extras']) {
        foreach ($x in @($Manifiesto.entrega.extras)) {
            if (-not $x -or -not $x.PSObject.Properties['ruta'] -or -not $x.ruta) { continue }
            $ruta = ([string]$x.ruta).Replace('\', '/').TrimStart('/')
            $partes = @($ruta -split '/')
            if ($ruta -match ':' -or $partes -contains '..' -or $partes -contains '.' -or $partes -contains '' -or $raices -notcontains $partes[0].ToLower()) {
                Escribir-Log "Extra ignorado (ruta no permitida): $ruta"
                continue
            }
            $archivo = if ($x.PSObject.Properties['archivo']) { [string]$x.archivo } else { '' }
            $tamano = if ($x.PSObject.Properties['tamano']) { [long]$x.tamano } else { [long]0 }
            if ($archivo -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$' -and $tamano -gt 0) {
                Escribir-Log "Extra ignorado (archivo no permitido): $ruta"
                continue
            }
            $lista.Add(@{ Ruta = $ruta; Archivo = $archivo; Tamano = $tamano
                Sha1 = $(if ($x.PSObject.Properties['sha1']) { ([string]$x.sha1).ToLower() } else { '' }) })
        }
    }
    $marca = Join-Path $CarpetaJuego 'launcher-extras.json'
    $antes = @()
    # En dos pasos: en PowerShell 5.1 "@(... | ConvertFrom-Json)" deja toda
    # la lista como UN solo elemento y nunca se borraba nada.
    if (Test-Path -LiteralPath $marca) { try { $leido = Get-Content -LiteralPath $marca -Raw | ConvertFrom-Json; $antes = @($leido) } catch {} }

    # Que falta: no esta, o el tamano o el hash no dan.
    $faltan = New-Object System.Collections.Generic.List[object]
    $bytesTotal = [long]0
    foreach ($e in $lista) {
        $e.Destino = Join-Path $CarpetaJuego ($e.Ruta.Replace('/', '\'))
        $f = New-Object System.IO.FileInfo $e.Destino
        if ($f.Exists -and $f.Length -eq $e.Tamano -and (-not $e.Sha1 -or (Get-Sha1DeArchivo -Ruta $e.Destino) -eq $e.Sha1)) { continue }
        $faltan.Add($e)
        $bytesTotal += $e.Tamano
    }

    $bajados = 0
    if ($faltan.Count) {
        $d = ConvertFrom-EnlaceFtp -Enlace $Enlace
        $yaBajado = @{}      # archivo -> ruta local ya verificada en esta tanda
        $bytes = [long]0
        $numero = 0
        $bajoAlgo = $false
        try {
            foreach ($e in $faltan) {
                $numero++
                Mostrar-Progreso -Etiqueta 'archivos del pack' -Numero $numero -Total $faltan.Count -Bytes $bytes -BytesTotal $bytesTotal
                if (Test-Path -LiteralPath $e.Destino -PathType Container) { throw "En el lugar de $($e.Ruta) hay una carpeta." }
                # Si cambio, se baja de cero (Get-ArchivoFtp seguiria uno a medias).
                Remove-Item -LiteralPath $e.Destino -Force -ErrorAction SilentlyContinue
                Remove-Item -LiteralPath "$($e.Destino).parte" -Force -ErrorAction SilentlyContinue
                New-Item -ItemType Directory -Path (Split-Path -Parent $e.Destino) -Force | Out-Null
                if ($e.Tamano -eq 0 -and (-not $e.Sha1 -or $e.Sha1 -eq $shaVacio)) {
                    [System.IO.File]::WriteAllBytes($e.Destino, [byte[]]@())
                } elseif ($e.Archivo -and $yaBajado.ContainsKey($e.Archivo)) {
                    Copy-Item -LiteralPath $yaBajado[$e.Archivo] -Destination $e.Destino -Force
                } else {
                    $bajoAlgo = $true
                    Get-ArchivoFtp -Uri ($d.Base + '/' + [System.Uri]::EscapeDataString($e.Archivo)) -Credencial $d.Credencial -Destino $e.Destino -Sha1 $e.Sha1 -Tamano $e.Tamano
                    if ($e.Archivo) { $yaBajado[$e.Archivo] = $e.Destino }
                }
                $bytes += $e.Tamano
                $bajados++
            }
        } finally {
            Write-Host ''
            if ($bajoAlgo) { Cerrar-SesionFtp -Base $d.Base -Credencial $d.Credencial }
        }
    }
    $ahora = @($lista | ForEach-Object { $_.Ruta })
    $vigentes = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($r in $ahora) { [void]$vigentes.Add($r) }
    $sacados = 0
    foreach ($r in @($antes | Where-Object { $_ -is [string] -and $_ -and -not $vigentes.Contains($_) })) {
        $partes = @($r.Replace('\', '/') -split '/')
        if ($r -match ':' -or $partes -contains '..' -or $raices -notcontains $partes[0].ToLower()) { continue }
        $p = Join-Path $CarpetaJuego ($r.Replace('/', '\'))
        if (Test-Path -LiteralPath $p -PathType Leaf) { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue; $sacados++ }
    }
    if ($ahora.Count -or $antes.Count) { ConvertTo-Json -InputObject @($ahora) | Set-Content -LiteralPath $marca -Encoding UTF8 }
    @{ Bajados = $bajados; Total = $lista.Count; Sacados = $sacados }
}

function Get-DestinosReceptorSkins {
    <#  A donde mandar la skin, en orden: la direccion de la red de casa si
        esta anotada (por el NAT hairpin, con espera corta), el nombre fijo
        del servidor (entrega.host) y el host del enlace. Lista de
        @{ Url; Host; Espera (ms) }. #>
    param($Manifiesto = $null, [string]$Enlace = '', [string]$EnlaceLocal = '')
    $lista = New-Object System.Collections.Generic.List[object]
    $vistos = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $hosts = New-Object System.Collections.Generic.List[object]
    if ($EnlaceLocal) { try { $hosts.Add(@(([System.Uri]$EnlaceLocal).Host, 3000)) } catch { } }
    if ($Manifiesto -and $Manifiesto.PSObject.Properties['entrega'] -and $Manifiesto.entrega -and $Manifiesto.entrega.PSObject.Properties['host'] -and $Manifiesto.entrega.host) {
        $hosts.Add(@(([string]$Manifiesto.entrega.host).Trim(), 15000))
    }
    if ($Enlace) { try { $hosts.Add(@((ConvertFrom-EnlaceFtp -Enlace $Enlace).Host, 15000)) } catch { } }
    foreach ($h in $hosts) {
        $nombre = [string]$h[0]
        if ($nombre -notmatch '^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$' -or -not $vistos.Add($nombre)) { continue }
        $lista.Add(@{ Url = "http://$($nombre):$($script:PuertoReceptorSkins)/skin"; Host = $nombre; Espera = [int]$h[1] })
    }
    $lista.ToArray()
}

function Get-TextoErrorSkin {
    <#  Que decirle al amigo si el servidor no puso la skin. El servidor ya
        manda el motivo en castellano ("error"); si no vino, uno por el
        codigo. #>
    param([int]$Codigo, [string]$DelServidor = '')
    $t = ($DelServidor -replace '[\x00-\x1f]', ' ').Trim()
    if ($t.Length -gt 300) { $t = $t.Substring(0, 300) }
    if (-not $t) {
        $t = switch ($Codigo) {
            401 { 'La clave no es la de tu cuenta en el servidor.' }
            403 { 'Entrá una vez al juego, registrate con /register y después elegí la skin.' }
            404 { 'El servidor del dueño todavía no recibe skins. Avisale al dueño.' }
            413 { 'La imagen pesa demasiado: tiene que ser de hasta 1 MB.' }
            422 { 'Esa imagen no es una skin de Minecraft: tiene que ser un .png de 64x64 (o 64x32).' }
            429 { 'Hubo muchos intentos con la clave equivocada: esperá 10 minutos y probá de nuevo.' }
            default { "El servidor del dueño contestó algo raro (código $Codigo). Probá de nuevo en un rato." }
        }
    }
    if ($Codigo -eq 401) { $t += " Si cambiaste la clave, actualizala con 'Mi clave del servidor' en la ventana de inicio." }
    $t
}

function Enviar-SkinAlServidor {
    <#  Manda la skin (o el pedido de volver a la de siempre, con -Borrar) al
        receptor del dueno. Devuelve @{ Ok; Codigo; Error; Respuesta }. La
        clave va solo en el pedido: nunca al registro. #>
    param(
        [Parameter(Mandatory = $true)][string]$Jugador,
        [Parameter(Mandatory = $true)][string]$Clave,
        [string]$RutaPng = '',
        [string]$Modelo = 'clasico',
        [switch]$Borrar,
        $Manifiesto = $null,
        [string]$Enlace = '',
        [string]$EnlaceLocal = ''
    )
    $mal = { param($texto) @{ Ok = $false; Codigo = 0; Error = $texto; Respuesta = $null } }
    if ($Jugador -notmatch $script:PatronNickSkin) { return (& $mal 'Tu nombre de jugador no sirve para el servidor.') }
    if (-not (Test-ClaveValida $Clave)) { return (& $mal "La clave guardada no sirve. Ponela de nuevo con 'Mi clave del servidor'.") }
    $servidor = ''
    if ($Manifiesto -and $Manifiesto.PSObject.Properties['entrega'] -and $Manifiesto.entrega -and $Manifiesto.entrega.PSObject.Properties['carpeta'] -and $Manifiesto.entrega.carpeta) { $servidor = [string]$Manifiesto.entrega.carpeta }
    if (-not $servidor -and $Enlace) { try { $servidor = (ConvertFrom-EnlaceFtp -Enlace $Enlace).Carpeta } catch { } }
    if ($servidor -notmatch '^[A-Za-z0-9_.-]{1,64}$') { return (& $mal 'No sé a qué servidor mandarla. Abrí el juego una vez con el launcher y probá de nuevo.') }
    if ($Modelo -ne 'fino') { $Modelo = 'clasico' }

    $cuerpo = '{"servidor":"' + $servidor + '","nombre":"' + $Jugador + '","clave":"' + $Clave + '"'
    if ($Borrar) {
        $cuerpo += ',"borrar":true}'
        $que = 'volver a la skin de siempre'
    } else {
        $bytes = $null
        try { $bytes = [System.IO.File]::ReadAllBytes($RutaPng) } catch { return (& $mal "No pude leer la imagen: $($_.Exception.Message)") }
        if ($bytes.Length -gt 1MB) { return (& $mal 'La imagen pesa demasiado: tiene que ser de hasta 1 MB.') }
        $cuerpo += ',"modelo":"' + $Modelo + '","png":"' + [Convert]::ToBase64String($bytes) + '"}'
        $que = "skin nueva ($Modelo, $($bytes.Length) bytes)"
    }
    $datos = [System.Text.Encoding]::UTF8.GetBytes($cuerpo)
    $cuerpo = $null

    foreach ($dst in @(Get-DestinosReceptorSkins -Manifiesto $Manifiesto -Enlace $Enlace -EnlaceLocal $EnlaceLocal)) {
        $resp = $null
        try {
            $req = [System.Net.HttpWebRequest]::Create($dst.Url)
            $req.Method = 'POST'
            $req.ContentType = 'application/json; charset=utf-8'
            $req.ContentLength = $datos.Length
            $req.KeepAlive = $false
            $req.ServicePoint.Expect100Continue = $false
            $req.Timeout = $dst.Espera
            $req.ReadWriteTimeout = 60000
            $flujo = $req.GetRequestStream()
            try { $flujo.Write($datos, 0, $datos.Length) } finally { $flujo.Dispose() }
            # Ya conecto: ahora se le da tiempo a que revise la imagen.
            $req.Timeout = 30000
            $resp = $req.GetResponse()
        } catch {
            $we = $_.Exception
            while ($we -and -not ($we -is [System.Net.WebException])) { $we = $we.InnerException }
            if ($we -and $we.Response) {
                $resp = $we.Response
            } else {
                $motivo = if ($we) { [string]$we.Status } else { $_.Exception.Message }
                Escribir-Log "Skin: el receptor en $($dst.Host) no contesta ($motivo)."
                continue
            }
        }
        $codigo = 0
        $texto = ''
        try {
            $codigo = [int]$resp.StatusCode
            $lector = New-Object System.IO.StreamReader($resp.GetResponseStream(), [System.Text.Encoding]::UTF8)
            try { $texto = $lector.ReadToEnd() } finally { $lector.Dispose() }
        } catch { } finally { $resp.Close() }
        $obj = $null
        try { $obj = $texto | ConvertFrom-Json } catch { $obj = $null }
        Escribir-Log "Skin: $que -> $($dst.Host) contesto $codigo."
        if ($codigo -eq 200 -and $obj -and $obj.PSObject.Properties['ok'] -and $obj.ok) {
            return @{ Ok = $true; Codigo = 200; Error = ''; Respuesta = $obj }
        }
        $delServidor = ''
        if ($obj -and $obj.PSObject.Properties['error'] -and $obj.error) { $delServidor = [string]$obj.error }
        return @{ Ok = $false; Codigo = $codigo; Error = (Get-TextoErrorSkin -Codigo $codigo -DelServidor $delServidor); Respuesta = $obj }
    }
    & $mal 'El servidor del dueño no contesta ahora (seguro la PC del dueño está apagada o sin internet). Probá de nuevo en un rato.'
}

function Mandar-SkinPedida {
    <#  Lo que hace "Mi skin" al apretar un boton: manda al servidor y, si
        salio bien, deja la skin (o la saca) en esta PC al toque. Los datos
        salen de $script:PedidoSkin (los arma Elegir-Skin). #>
    param([string]$Ruta = '', [string]$Modelo = 'clasico', [switch]$Borrar)
    $p = $script:PedidoSkin
    $r = Enviar-SkinAlServidor -Jugador $p.Jugador -Clave $p.Clave -RutaPng $Ruta -Modelo $Modelo -Borrar:$Borrar -Manifiesto $p.Manifiesto -Enlace $p.Enlace -EnlaceLocal $p.EnlaceLocal
    if (-not $r.Ok) { return $r }
    try {
        if ($Borrar) {
            Poner-SkinLocal -CarpetaJuego $p.CarpetaJuego -Jugador $p.Jugador
            $sha = ''
        } else {
            Poner-SkinLocal -CarpetaJuego $p.CarpetaJuego -Jugador $p.Jugador -Ruta $Ruta -Modelo $Modelo
            $sha = Get-Sha1DeArchivo -Ruta $Ruta
        }
        Guardar-CampoConfig -Nombre 'skinPropia' -Valor ([pscustomobject][ordered]@{ nombre = $p.Jugador; sha1 = $sha; modelo = $Modelo; borrada = [bool]$Borrar; hora = (Get-Date -Format 'yyyy-MM-ddTHH:mm:ss') })
    } catch { Escribir-Log "La skin quedo en el servidor pero no pude copiarla en esta PC: $($_.Exception.Message)" }
    $r
}

function Avisar-Skin {
    <#  Un aviso de "Mi skin": en una ventana si hay ventanas (la consola
        esta escondida), si no en la consola. #>
    param([Parameter(Mandatory = $true)][string]$Texto)
    if ($script:UsarVentanas) {
        try { [void](Mostrar-Pregunta -Encabezado 'MI SKIN' -Texto $Texto -Botones @('Entendido')); Escribir-Log "Mi skin: $Texto"; return } catch {
            Escribir-Log "La ventana del aviso fallo, sigo por la consola: $($_.Exception.Message)"
            Volver-AConsola
        }
    }
    Advertencia $Texto
}

function Elegir-Skin {
    <#  El boton "Mi skin" (o 'skin' en la consola). #>
    param([Parameter(Mandatory = $true)][string]$Jugador)
    $config = Leer-Config
    $m = Get-ManifiestoParaSkins
    if (-not $config -or -not (Test-PackConSkins -Manifiesto $m)) {
        Avisar-Skin 'Todavía no se puede elegir la skin: el pack del servidor no trae lo que hace falta para verlas. Avisale al dueño.'
        return
    }
    $clave = Get-ClaveGuardada -Nombre $Jugador
    if (-not $clave) {
        Avisar-Skin "Para elegir tu skin, primero entrá una vez al servidor con este launcher como '$Jugador' (ahí elegís tu clave). Después volvé a 'Mi skin'."
        return
    }
    $carpetaJuego = Join-Path $env:APPDATA ".minecraft-$($m.carpeta)"
    $enlaceLocal = ''
    if ($config.PSObject.Properties['enlaceLocal']) { $enlaceLocal = [string]$config.enlaceLocal }
    $script:PedidoSkin = @{ Jugador = $Jugador; Clave = $clave; Manifiesto = $m; Enlace = [string]$config.enlace; EnlaceLocal = $enlaceLocal; CarpetaJuego = $carpetaJuego }
    try {
        if ($script:UsarVentanas) {
            try {
                $hecho = Mostrar-VentanaSkin -Jugador $Jugador -Actual (Get-SkinLocal -CarpetaJuego $carpetaJuego -Jugador $Jugador) `
                    -Subir { param($ruta, $modelo) Mandar-SkinPedida -Ruta $ruta -Modelo $modelo } `
                    -Borrar { Mandar-SkinPedida -Borrar }
                if ($hecho) { Escribir-Log "Mi skin: $hecho." }
                return
            } catch {
                Escribir-Log "La ventana de la skin fallo, sigo por la consola: $($_.Exception.Message)"
                Volver-AConsola
            }
        }
        Write-Host 'Tu skin: elegí un .png de 64x64 (o 64x32) de tu PC, por ejemplo de namemc.com o minecraftskins.com. Todos te ven con esa skin.'
        $r = (Leer-Linea "Pegá la ruta del .png (o arrastralo acá), 'borrar' para volver a la de siempre, o ENTER para dejarlo").Trim().Trim('"', "'")
        if (-not $r) { return }
        if ($r.ToLower() -eq 'borrar') {
            $res = Mandar-SkinPedida -Borrar
            if ($res.Ok) { Ok 'Listo: volvés a la skin de siempre. Los demás lo ven la próxima vez que abran el juego.' } else { Advertencia $res.Error }
            return
        }
        if (-not (Test-Path -LiteralPath $r -PathType Leaf)) { Advertencia "No encuentro ese archivo: $r"; return }
        $modelo = 'clasico'
        if (Get-Command Get-ModeloSkinMc -ErrorAction SilentlyContinue) {
            $modelo = Get-ModeloSkinMc -Ruta $r
            if (-not $modelo) { Advertencia 'Ese archivo no es una skin de Minecraft: tiene que ser un .png de 64x64 (o 64x32).'; return }
        }
        Info "Brazos: $(if ($modelo -eq 'fino') { 'finos (como Alex)' } else { 'normales' }) (lo adivine por la imagen)."
        $res = Mandar-SkinPedida -Ruta $r -Modelo $modelo
        if ($res.Ok) { Ok 'Listo! Ya es tu skin: la ves apenas entres al juego, y los demás la próxima vez que abran el juego.' } else { Advertencia $res.Error }
    } finally {
        $script:PedidoSkin = $null
    }
}

function Leer-EstadoServidor {
    <#  El ping de la lista de servidores, devolviendo el JSON que contesta
        ('' si no contesta nadie). Sirve para distinguir el servidor de verdad
        del portero del panel, que contesta "Durmiendo..." o "Descansando por
        calor..." en el mismo puerto. #>
    param([Parameter(Mandatory = $true)][string]$Direccion)
    function VarIntE([int]$Valor) {
        $b = New-Object System.Collections.Generic.List[byte]
        do { $x = $Valor -band 0x7F; $Valor = $Valor -shr 7; if ($Valor -ne 0) { $x = $x -bor 0x80 }; $b.Add([byte]$x) } while ($Valor -ne 0)
        , $b.ToArray()
    }
    function VarIntL($Stream) {
        $n = 0; $i = 0
        do { $x = $Stream.ReadByte(); if ($x -lt 0 -or $i -gt 4) { throw 'respuesta cortada' }; $n = $n -bor (($x -band 0x7F) -shl (7 * $i)); $i++ } while ($x -band 0x80)
        $n
    }
    $cliente = $null
    try {
        $destino = Resolver-DestinoMinecraft -Direccion $Direccion
        $cliente = New-Object System.Net.Sockets.TcpClient
        $intento = $cliente.BeginConnect($destino.Host, $destino.Puerto, $null, $null)
        if (-not $intento.AsyncWaitHandle.WaitOne(8000)) { return '' }
        $cliente.EndConnect($intento)
        $s = $cliente.GetStream()
        $s.ReadTimeout = 8000
        $h = [System.Text.Encoding]::UTF8.GetBytes($destino.Host)
        $d = New-Object System.Collections.Generic.List[byte]
        $d.AddRange([byte[]](VarIntE 0)); $d.AddRange([byte[]](VarIntE 767))
        $d.AddRange([byte[]](VarIntE $h.Length)); $d.AddRange($h)
        $d.Add([byte](($destino.Puerto -shr 8) -band 0xFF)); $d.Add([byte]($destino.Puerto -band 0xFF))
        $d.AddRange([byte[]](VarIntE 1))
        $p = New-Object System.Collections.Generic.List[byte]
        $p.AddRange([byte[]](VarIntE $d.Count)); $p.AddRange($d)
        $p.AddRange([byte[]](VarIntE 1)); $p.AddRange([byte[]](VarIntE 0))
        $s.Write($p.ToArray(), 0, $p.Count)
        [void](VarIntL $s)
        if ((VarIntL $s) -ne 0) { return '' }
        $largo = VarIntL $s
        if ($largo -le 0 -or $largo -gt 2MB) { return '' }
        $buf = New-Object byte[] $largo; $leidos = 0
        while ($leidos -lt $largo) { $n = $s.Read($buf, $leidos, $largo - $leidos); if ($n -le 0) { break }; $leidos += $n }
        [System.Text.Encoding]::UTF8.GetString($buf, 0, $leidos)
    } catch { '' } finally { if ($cliente) { $cliente.Close() } }
}

function Get-EstadoPortero {
    <#  Que hay del otro lado de la direccion del juego:
        'servidor'  - contesta el servidor de verdad
        'calor'     - el panel lo apago porque la compu se recalento (no se
                      despierta hasta que se enfria; texto del panel del 28/11/2026)
        'durmiendo' - el portero: se prende cuando alguien entra
        ''          - no contesta nadie (compu apagada, sin luz o sin internet) #>
    param([Parameter(Mandatory = $true)][string]$Direccion)
    $json = Leer-EstadoServidor -Direccion $Direccion
    if (-not $json) { return '' }
    if ($json -match '"(forgeData|modinfo)"') { return 'servidor' }
    # "Descansando por calor" va antes que "Durmiendo" (pedido del panel)
    if ($json -match '(?i)Descansando por calor') { return 'calor' }
    if ($json -match 'Durmiendo') { return 'durmiendo' }
    'servidor'
}

function Esperar-QueSeEnfrie {
    <#  Si el servidor esta "descansando por calor", espera (sin abrir el
        juego) a que el panel lo vuelva a habilitar. $true si ya se puede
        entrar, $false si despues de $Minutos sigue caliente. #>
    param([Parameter(Mandatory = $true)][string]$Direccion, [int]$Minutos = 45)
    if ((Get-EstadoPortero -Direccion $Direccion) -ne 'calor') { return $true }
    Advertencia 'La compu del servidor se calentó demasiado y el panel apagó el servidor guardando todo, para que no se corte de golpe.'
    Info 'Espero a que se enfríe y entro solo (puede tardar unos minutos). Si no querés esperar, cortalo.'
    Escribir-Log "El servidor $Direccion esta descansando por calor: espero."
    $hasta = [datetime]::Now.AddMinutes($Minutos)
    $proximoAviso = [datetime]::Now.AddMinutes(5)
    while ([datetime]::Now -lt $hasta) {
        Start-Sleep -Seconds 60
        $estado = Get-EstadoPortero -Direccion $Direccion
        if ($estado -eq 'servidor' -or $estado -eq 'durmiendo') { Ok 'Ya se enfrió: entro.'; return $true }
        if ([datetime]::Now -ge $proximoAviso) {
            $proximoAviso = [datetime]::Now.AddMinutes(5)
            if ($estado -eq 'calor') { Info 'Sigue enfriándose…' } else { Info 'La compu del servidor no contesta: capaz que se apagó. Sigo esperando un rato.' }
        }
    }
    Advertencia "Pasaron $Minutos minutos y la compu del servidor sigue caliente. Probá más tarde."
    $false
}

function Cerrar-JuegoProlijo {
    <#  Le pide al juego que se cierre como si tocaran la X (guarda lo suyo);
        si en 20 segundos no se cerro, lo corta. #>
    param([Parameter(Mandatory = $true)]$Proceso)
    try { if (-not $Proceso.HasExited) { [void]$Proceso.CloseMainWindow() } } catch { }
    try { if (-not $Proceso.WaitForExit(20000)) { Matar-ArbolProceso -Id $Proceso.Id } } catch { }
}

function Buscar-JarsDeMods {
    <#  Los .jar de la carpeta de mods que son de esos mods (cada uno
        @{ Nombre; ModId }, como los da Resumir-ModsDistintos). Busca por el
        modId de META-INF/neoforge.mods.toml o mods.toml y, si no aparece,
        por el nombre del archivo. Devuelve @{ Archivo; Ruta; Sha1; Nombre; ModId }. #>
    param([Parameter(Mandatory = $true)][string]$CarpetaMods, [AllowEmptyCollection()][object[]]$Mods)
    try { Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop } catch { }
    $limpiar = { param($t) ([string]$t).ToLowerInvariant() -replace '[^a-z0-9]', '' }
    $jars = @(Get-ChildItem -LiteralPath $CarpetaMods -Filter '*.jar' -File -ErrorAction SilentlyContinue)
    $ids = @{}
    foreach ($j in $jars) {
        $lista = @()
        try {
            $zip = [System.IO.Compression.ZipFile]::OpenRead($j.FullName)
            try {
                foreach ($n in @('META-INF/neoforge.mods.toml', 'META-INF/mods.toml')) {
                    $e = $zip.GetEntry($n)
                    if (-not $e) { continue }
                    $r = New-Object System.IO.StreamReader($e.Open())
                    try { $t = $r.ReadToEnd() } finally { $r.Dispose() }
                    $lista += @([regex]::Matches($t, '(?m)^\s*modId\s*=\s*"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
                }
            } finally { $zip.Dispose() }
        } catch { }
        $ids[$j.FullName] = $lista
    }
    $usados = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $res = @()
    foreach ($m in @($Mods)) {
        $hallado = $null
        foreach ($j in $jars) { if (@($ids[$j.FullName]) -contains [string]$m.ModId) { $hallado = $j; break } }
        if (-not $hallado) {
            $claves = @((& $limpiar $m.ModId), (& $limpiar $m.Nombre)) | Where-Object { $_.Length -ge 4 }
            foreach ($j in $jars) {
                $a = & $limpiar $j.BaseName
                if (@($claves | Where-Object { $a.Contains($_) }).Count) { $hallado = $j; break }
            }
        }
        if ($hallado -and $usados.Add($hallado.FullName)) {
            $res += @{
                Archivo = $hallado.Name; Ruta = $hallado.FullName; Nombre = [string]$m.Nombre; ModId = [string]$m.ModId
                Sha1 = (Get-FileHash -Algorithm SHA1 -LiteralPath $hallado.FullName).Hash.ToLowerInvariant()
            }
        }
    }
    $res
}

function Coincide-ModApartado {
    <#  Si un mod del resumen (@{ Nombre; ModId }) es uno de los apartados
        porque el servidor no lo tenia (entrada de modsExcluidos con motivo
        'servidor'). #>
    param([Parameter(Mandatory = $true)]$Mod, [Parameter(Mandatory = $true)]$Apartado)
    $limpiar = { param($t) ([string]$t).ToLowerInvariant() -replace '[^a-z0-9]', '' }
    if ($Apartado.PSObject.Properties['modId'] -and [string]$Apartado.modId -and [string]$Apartado.modId -eq [string]$Mod.ModId) { return $true }
    $a = & $limpiar $Apartado.archivo
    $claves = @((& $limpiar $Mod.ModId), (& $limpiar $Mod.Nombre)) | Where-Object { $_.Length -ge 4 }
    [bool](@($claves | Where-Object { $a.Contains($_) }).Count)
}

function Elegir-ArregloModsDistintos {
    <#  Cuando el servidor rechaza por mods distintos, lo que se puede
        arreglar desde esta compu sin esperar al dueno:
        - Sobran (este juego tiene mods que el servidor no): se apartan aca.
        - Faltan, si son mods que se apartaron antes porque el servidor no
          los tenia y ahora si: se devuelven.
        Si falta algo que nunca estuvo en este juego, u otra version, no
        hay arreglo de este lado: devuelve $null. Si no, @{ Apartar; Devolver; Mensaje }. #>
    param([Parameter(Mandatory = $true)][hashtable]$Resumen, [AllowEmptyCollection()][object[]]$ApartadosPorServidor = @())
    if (@($Resumen.Otros).Count) { return $null }
    $devolver = @()
    foreach ($f in @($Resumen.Faltan)) {
        $ap = @($ApartadosPorServidor | Where-Object { Coincide-ModApartado -Mod $f -Apartado $_ } | Select-Object -First 1)
        if (-not $ap.Count) { return $null }
        $devolver += $ap[0]
    }
    $apartar = @($Resumen.Sobran)
    if (-not $devolver.Count -and -not $apartar.Count) { return $null }
    $partes = @()
    if ($apartar.Count) { $partes += "el servidor no tiene $(Formatear-ListaMods $apartar): lo aparto en tu juego" }
    if ($devolver.Count) { $partes += "el servidor ya tiene $(@($devolver | ForEach-Object { if ($_.PSObject.Properties['mod'] -and $_.mod) { $_.mod } else { $_.archivo } }) -join ', '): lo vuelvo a poner" }
    $texto = ($partes -join '; ') + ' y vuelvo a entrar solo.'
    @{ Apartar = $apartar; Devolver = $devolver; Mensaje = $texto.Substring(0, 1).ToUpper() + $texto.Substring(1) }
}

function Aplicar-ArregloModsDistintos {
    <#  Aparta (a <juego>\mods-apartados-servidor) o devuelve los mods que
        eligio Elegir-ArregloModsDistintos y lo anota en modsExcluidos del
        config.json con motivo 'servidor' (asi al actualizar no se vuelven a
        bajar mientras el servidor no los tenga). Devuelve cuantos movio. #>
    param(
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [AllowEmptyCollection()][object[]]$Apartar = @(),
        [AllowEmptyCollection()][object[]]$Devolver = @(),
        [Parameter(Mandatory = $true)][string]$Enlace,
        [Parameter(Mandatory = $true)][string]$Nombre
    )
    $carpetaMods = Join-Path $CarpetaJuego 'mods'
    $guardados = Join-Path $CarpetaJuego 'mods-apartados-servidor'
    $lista = New-Object System.Collections.ArrayList
    foreach ($x in @(Obtener-ModsExcluidos (Leer-ConfigCruda))) { [void]$lista.Add($x) }
    $movidos = 0
    foreach ($d in @($Devolver)) {
        $origen = Join-Path $guardados ([string]$d.archivo)
        if (Test-Path -LiteralPath $origen) {
            Move-Item -LiteralPath $origen -Destination (Join-Path $carpetaMods ([string]$d.archivo)) -Force
            $movidos++
        } else {
            Advertencia "No encontré guardado $($d.archivo): se baja de nuevo la próxima vez que abras la casa."
        }
        foreach ($x in @($lista | Where-Object { [string]$_.sha1 -eq [string]$d.sha1 })) { $lista.Remove($x) }
        Escribir-Log "Devuelvo $($d.archivo): el servidor ya lo tiene."
    }
    if (@($Apartar).Count) {
        $jars = @(Buscar-JarsDeMods -CarpetaMods $carpetaMods -Mods $Apartar)
        if (-not $jars.Count) { Advertencia "No encontré en tu juego el archivo de $(Formatear-ListaMods $Apartar): no lo puedo apartar." }
        if ($jars.Count) { New-Item -ItemType Directory -Force -Path $guardados | Out-Null }
        foreach ($j in $jars) {
            Move-Item -LiteralPath $j.Ruta -Destination (Join-Path $guardados $j.Archivo) -Force
            if (-not @($lista | Where-Object { [string]$_.sha1 -eq $j.Sha1 }).Count) {
                [void]$lista.Add([pscustomobject]@{ archivo = $j.Archivo; sha1 = $j.Sha1; motivo = 'servidor'; mod = $j.Nombre; modId = $j.ModId })
            }
            Escribir-Log "Aparto $($j.Archivo) ($($j.Nombre)): el servidor no lo tiene."
            $movidos++
        }
    }
    Guardar-Config -Enlace $Enlace -Nombre $Nombre -ModsExcluidos @($lista)
    $movidos
}

function Es-ApartadoPorServidor {
    param($Excluido)
    [bool]($Excluido -and $Excluido.PSObject.Properties['motivo'] -and [string]$Excluido.motivo -eq 'servidor')
}

function Abrir-Juego {
    <#  Abre el juego y lo VIGILA hasta que se cierra (antes miraba solo 12
        segundos: con 50 mods, una dependencia faltante recien se ve a los
        ~15 s y el crash de Iris del 30/09 recien al entrar al mundo, asi que
        al amigo se le decia "esta abriendo" y despues se le cerraba sin
        explicacion). Con -EntrarA, entra directo a ese servidor (quick
        play, igual que apretar "Unirse").

        Devuelve { Crasheo; Causa; RutaCrash; Momento } en vez de tirar error
        cuando el juego se cae: asi quien llama decide que hacer segun el
        tipo de problema (ver Explicar-Crash). Momento es 'abrir', 'entrar'
        o 'jugando'. Solo tira error si no se pudo ni arrancar Java.

        Si el servidor lo rechaza porque los mods no son los mismos, lo
        explica (ModsDistintos = $true) y, con -EnlaceFtp y -FirmaPack, se
        fija cada un minuto si el dueno ya subio el pack nuevo: apenas esta,
        cierra el juego (si no esta adentro de un mundo; si esta, espera a
        que lo cierre) y devuelve PackNuevo = $true para que se baje. #>
    param(
        [Parameter(Mandatory = $true)][string]$JavaExe,
        [Parameter(Mandatory = $true)]$Comando,
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [string]$EntrarA = '',
        [string]$EnlaceFtp = '',
        [string]$FirmaPack = '',
        [AllowEmptyCollection()][string[]]$ModsApartados = @(),
        [int]$SegundosEntreRevisiones = 60,
        [string]$NombreLogin = '',
        # Treehouse: mundo propio (carpeta de saves\) al que entra directo.
        [string]$MundoA = '',
        # Treehouse: si el servidor lo rechaza por mods que se pueden apartar o
        # devolver desde esta compu, cierra el juego y los devuelve en
        # Apartar/Devolver (ver Elegir-ArregloModsDistintos).
        [switch]$ArreglarModsSolo,
        [AllowEmptyCollection()][object[]]$ApartadosPorServidor = @(),
        # Treehouse: si la compu del servidor se cae mientras juega, espera a
        # que vuelva, cierra el juego y devuelve Reconectar = $true.
        [switch]$Reconectar
    )
    $todosLosArgumentos = @($Comando.JvmArgs) + @($Comando.MainClass) + @($Comando.GameArgs)
    if ($EntrarA) { $todosLosArgumentos += @('--quickPlayMultiplayer', $EntrarA) }
    elseif ($MundoA) { $todosLosArgumentos += @('--quickPlaySingleplayer', $MundoA) }
    $paraLog = $todosLosArgumentos -join ' '
    if ($env:TREEHOUSE_MC_TOKEN) { $paraLog = $paraLog.Replace($env:TREEHOUSE_MC_TOKEN, '<token>') }
    Escribir-Log "Abriendo el juego: $JavaExe $paraLog"

    Apartar-LogAnterior -CarpetaJuego $CarpetaJuego
    $carpetaCrash = Join-Path $CarpetaJuego 'crash-reports'
    $antes = @()
    if (Test-Path -LiteralPath $carpetaCrash) { $antes = @(Get-ChildItem -LiteralPath $carpetaCrash -Filter '*.txt' -ErrorAction SilentlyContinue) }
    $antesJava = @(Get-ChildItem -LiteralPath $CarpetaJuego -Filter 'hs_err_pid*.log' -ErrorAction SilentlyContinue)

    $logJuegoOut = Join-Path $env:TEMP 'launcher-juego-salida.txt'
    $logJuegoErr = Join-Path $env:TEMP 'launcher-juego-error.txt'
    $proceso = Start-Process -FilePath (Obtener-JavaSinConsola -JavaExe $JavaExe) -ArgumentList (ConvertTo-LineaDeArgumentos $todosLosArgumentos) -WorkingDirectory $CarpetaJuego `
        -PassThru -RedirectStandardOutput $logJuegoOut -RedirectStandardError $logJuegoErr
    # Sin guardar el handle ahora, Windows PowerShell deja ExitCode vacio
    # cuando el proceso termina (se lanzo sin -Wait).
    [void]$proceso.Handle

    Ok 'El juego está abriendo (con muchos mods tarda un par de minutos).'
    if (-not $script:UsarVentanas) {
        Info 'Dejá esta ventana abierta mientras jugás (podés minimizarla): si el juego se cae, acá te explico qué pasó y cómo arreglarlo.'
    }

    $rutaLog = Join-Path $CarpetaJuego 'logs\latest.log'
    $estadoLog = @{ Pos = [long]0; Resto = '' }
    $marcaAbrio = 'Game took [\d.]+ seconds to start|Sound engine started|Error starting SoundSystem'
    # "Loaded N advancements" lo escribe el cliente recien cuando ya esta
    # adentro del mundo (confirmado con el arreglador el 30/09/2026).
    $marcaEntro = '^\[.*Loaded \d+ advancements'
    # Solo lineas propias del log (empiezan con "[fecha]"): el volcado de un
    # crash report tambien cae en el log y trae palabras que confunden.
    # En 1.21.1 un rechazo del servidor queda como "Client disconnected with
    # reason: ..." (las otras son de versiones anteriores).
    $marcaFallo = '^\[.*(Couldn''t connect to server|Disconnected from server|Client disconnected with reason|Connection (lost|refused|timed out)|Mod rejections)'
    # Mods distintos: NeoForge anota un canal por linea (en el idioma del
    # juego), justo antes del "Client disconnected with reason: Incompatible
    # client!" (confirmado en el codigo de NeoForge 21.1.250).
    $marcaCanal = '^\[.*\]:\s*Channel \[([^\]]+)\] failed to connect:\s*(.*)$'
    $marcaMundo = 'Starting integrated minecraft server|Loaded \d+ advancements'
    $abrio = $false; $conecto = $false; $entro = $false; $avisoFallo = $false
    $canales = New-Object System.Collections.ArrayList
    $modsDistintos = $false; $packNuevo = $false; $enMundo = $false; $reintento = $false
    $caida = $null
    $proximaRevision = [datetime]::MaxValue
    $revisaPack = [bool]($EnlaceFtp -and $FirmaPack)
    # Con -NombreLogin, si el servidor pide clave (mod de login) la escribe el launcher.
    $estadoLogin = $null
    if ($NombreLogin) { $estadoLogin = Nuevo-EstadoLogin }

    while (-not $proceso.HasExited) {
        $tranquilo = $abrio -and ($entro -or $modsDistintos -or -not $EntrarA)
        Start-Sleep -Seconds $(if ($tranquilo) { 5 } else { 2 })

        if ($modsDistintos -and $revisaPack -and -not $packNuevo -and [datetime]::Now -ge $proximaRevision) {
            if (Hay-PackNuevo -Enlace $EnlaceFtp -Firma $FirmaPack) {
                $packNuevo = $true
                if ($enMundo) {
                    Ok 'El dueño ya subió el pack nuevo! Cuando cierres el juego, lo bajo y entrás al servidor.'
                } else {
                    Ok 'El dueño ya subió el pack nuevo! Cierro el juego, bajo lo nuevo y vuelvo a entrar solo.'
                    Matar-ArbolProceso -Id $proceso.Id
                    return [pscustomobject]@{ Crasheo = $false; Causa = $null; RutaCrash = $null; Momento = 'entrar'; ModsDistintos = $true; PackNuevo = $true }
                }
            }
            $proximaRevision = [datetime]::Now.AddSeconds($SegundosEntreRevisiones)
        }

        if (Buscar-CrashNuevo -CarpetaCrash $carpetaCrash -Antes $antes) {
            # Despues de guardar el reporte el juego se cierra solo.
            $n = 0
            while (-not $proceso.HasExited -and $n -lt 30) { Start-Sleep -Seconds 1; $n++ }
            if (-not $proceso.HasExited) { Matar-ArbolProceso -Id $proceso.Id }
            break
        }
        if (-not $abrio) {
            $falla = Buscar-FalloCargaModsEnLogs -CarpetaJuego $CarpetaJuego
            if ($falla) {
                # NeoForge muestra su lista de mods con problemas y se queda
                # ahi para siempre. El reporte, si lo deja, llega unos
                # segundos despues: de ahi sale la causa mas precisa.
                Start-Sleep -Seconds 8
                $crash = Buscar-CrashNuevo -CarpetaCrash $carpetaCrash -Antes $antes
                $causa = $null
                if ($crash) { $causa = Extraer-CausaCrash -RutaCrash $crash.FullName }
                if (-not $causa) { $causa = $falla }
                $causa = Completar-CausaConLog -Causa $causa -CarpetaJuego $CarpetaJuego
                Escribir-Log "El cargador no pudo cargar los mods: $causa"
                Matar-ArbolProceso -Id $proceso.Id
                Cerrar-CrashAssistant -CarpetaJuego $CarpetaJuego
                return [pscustomobject]@{ Crasheo = $true; Causa = $causa; RutaCrash = $(if ($crash) { $crash.FullName } else { $null }); Momento = 'abrir'; ModsDistintos = $false; PackNuevo = $false }
            }
        }
        if ($estadoLogin) {
            try { Atender-LoginServidor -Estado $estadoLogin -Proceso $proceso -Ruta $rutaLog -Nombre $NombreLogin } catch {
                Escribir-Log "Fallo la clave del servidor: $($_.Exception.Message)"
            }
        }
        # Ya adentro no hay nada mas que mirar en el log. Sin -EntrarA se
        # sigue mirando igual: el amigo puede entrar despues desde
        # Multijugador y que lo rechacen por mods distintos.
        if ($entro) {
            # Ya adentro solo importa si se corta. Si la compu del servidor se
            # apaga (paso el 28/11/2026 por calor), se avisa y, con
            # -Reconectar, se vuelve a entrar solo cuando vuelve.
            if ($EntrarA) {
                foreach ($linea in @(Leer-LineasNuevasLog -Estado $estadoLog -Ruta $rutaLog)) {
                    if ($caida) {
                        if ($linea -match 'ConnectScreen|Starting integrated minecraft server') {
                            $caida = $null
                            Escribir-Log 'Despues del corte el jugador entro a algo por su cuenta: dejo de esperar.'
                        }
                        continue
                    }
                    if ($linea -match $marcaFallo) {
                        $texto = ($linea -replace '^\[[^\]]*\]\s*\[[^\]]*\]\s*\[[^\]]*\]:\s*', '').Trim()
                        Escribir-Log "Se corto la conexion con el servidor: $texto"
                        $caida = @{ Texto = $texto; Hasta = [datetime]::Now.AddMinutes(40); Proxima = [datetime]::Now; Estado = $null }
                    }
                }
                if ($caida -and [datetime]::Now -ge $caida.Proxima) {
                    $caida.Proxima = [datetime]::Now.AddSeconds(20)
                    $estado = Get-EstadoPortero -Direccion $EntrarA
                    $volvio = ($estado -eq 'servidor' -or $estado -eq 'durmiendo')
                    if ($null -eq $caida.Estado -and $estado -eq 'servidor') {
                        # el servidor sigue prendido: lo echaron o fue un corte suyo
                        Advertencia "El servidor te desconectó ($($caida.Texto))."
                        Info 'El servidor sigue prendido: volvé a entrar desde Multijugador.'
                        $caida = $null
                    } elseif ($volvio) {
                        if ($null -eq $caida.Estado) { Advertencia 'Se cortó la conexión: el servidor se apagó (ahora está durmiendo).' }
                        if ($Reconectar) {
                            Ok 'El servidor está de vuelta: cierro el juego y entro de nuevo solo.'
                            Cerrar-JuegoProlijo -Proceso $proceso
                            Cerrar-CrashAssistant -CarpetaJuego $CarpetaJuego
                            return [pscustomobject]@{ Crasheo = $false; Causa = $null; RutaCrash = $null; Momento = 'jugando'; ModsDistintos = $false; PackNuevo = $false; Reconectar = $true }
                        }
                        Ok 'El servidor está de vuelta: entrá de nuevo desde Multijugador.'
                        $caida = $null
                    } else {
                        if ($caida.Estado -ne $estado) {
                            if ($estado -eq 'calor') { Advertencia 'La compu del servidor se calentó y el panel apagó el servidor guardando todo, para que se enfríe.' }
                            elseif ($null -eq $caida.Estado) { Advertencia 'Se cortó: la compu del servidor no contesta. Se apagó, o se quedó sin luz o sin internet (si está muy caliente se apaga sola).' }
                            if ($null -eq $caida.Estado) {
                                if ($Reconectar) { Info 'Te espero: cuando vuelva, cierro el juego y te meto de nuevo solo.' }
                                else { Info 'Cuando vuelva, entrá de nuevo desde Multijugador.' }
                            }
                            $caida.Estado = $estado
                        }
                        if ($caida -and [datetime]::Now -ge $caida.Hasta) {
                            Info 'Pasó mucho y el servidor no volvió. Cuando vuelva, entrá desde Multijugador.'
                            $caida = $null
                        }
                    }
                }
            }
            continue
        }

        foreach ($linea in @(Leer-LineasNuevasLog -Estado $estadoLog -Ruta $rutaLog)) {
            if ($entro) { break }
            if ($linea -match 'Game took ([\d.]+) seconds to start') { Anotar-Tiempo -CarpetaJuego $CarpetaJuego -Clave 'cargaSeg' -Segundos ([double]::Parse($Matches[1], [System.Globalization.CultureInfo]::InvariantCulture)) }
            if ($script:DesperteEn -and $linea -match $marcaEntro) { Anotar-Tiempo -CarpetaJuego $CarpetaJuego -Clave 'arranqueSeg' -Segundos (((Get-Date) - $script:DesperteEn).TotalSeconds - 5); $script:DesperteEn = $null }
            if (-not $abrio -and $linea -match $marcaAbrio) { $abrio = $true; Ok 'El juego ya abrió.'; Pasar-AModoJugando }
            if ($modsDistintos -and $linea -match $marcaMundo) { $enMundo = $true }
            if ($linea -match 'ConnectScreen') {
                $conecto = $true
                if (-not $abrio) { $abrio = $true; Ok 'El juego ya abrió.'; Pasar-AModoJugando }
                if ($modsDistintos) { $reintento = $true } else { Info 'Entrando al servidor...' }
                continue
            }
            if (-not $conecto) { continue }
            if ($linea -match $marcaEntro) {
                $entro = $true
                # Despues de un rechazo, puede ser un mundo propio, o el
                # servidor si el dueno lo volvio al pack de antes.
                if (-not $modsDistintos -or $reintento) { Ok 'Entraste al servidor. A jugar!' } else { Ok 'Entraste a un mundo.' }
                continue
            }
            if ($modsDistintos) {
                # Lo volvio a intentar y lo rechazaron de nuevo: lo que venga
                # despues ya no es "entro al servidor".
                if ($linea -match $marcaFallo) { $reintento = $false }
                continue
            }
            if ($linea -match $marcaCanal) {
                [void]$canales.Add(@{ Canal = $Matches[1]; Texto = $Matches[2] })
                continue
            }
            if (-not $avisoFallo -and $canales.Count -eq 0 -and $linea -match $marcaFallo) {
                $avisoFallo = $true
                $texto = ($linea -replace '^\[[^\]]*\]\s*\[[^\]]*\]\s*\[[^\]]*\]:\s*', '').Trim()
                Escribir-Log "No pudo entrar al servidor: $texto"
                Advertencia "No pudo entrar al servidor ($texto)."
                Info 'Puede que el servidor se haya apagado. Probá de nuevo desde Multijugador en un rato; si dice que te faltan o sobran mods, cerrá el juego y volvé a abrir este launcher.'
            }
        }

        if (-not $modsDistintos -and $canales.Count) {
            $modsDistintos = $true; $avisoFallo = $true
            Escribir-Log "El servidor lo rechazo por mods distintos: $(@($canales | ForEach-Object { "$($_.Canal) ($($_.Texto))" }) -join '; ')"
            $resumen = Resumir-ModsDistintos -Canales @($canales)
            $arreglo = $null
            if ($ArreglarModsSolo -and -not $enMundo) { $arreglo = Elegir-ArregloModsDistintos -Resumen $resumen -ApartadosPorServidor $ApartadosPorServidor }
            if ($arreglo) {
                Info $arreglo.Mensaje
                Cerrar-JuegoProlijo -Proceso $proceso
                Cerrar-CrashAssistant -CarpetaJuego $CarpetaJuego
                return [pscustomobject]@{ Crasheo = $false; Causa = $null; RutaCrash = $null; Momento = 'entrar'; ModsDistintos = $true; PackNuevo = $false; Apartar = @($arreglo.Apartar); Devolver = @($arreglo.Devolver) }
            }
            Explicar-ModsDistintos -Resumen $resumen -ModsApartados $ModsApartados -VaARevisar:$revisaPack
            # La primera revision, enseguida: capaz que el dueno ya lo subio
            # mientras el juego abria.
            $proximaRevision = [datetime]::Now
        }
    }

    Start-Sleep -Seconds 2
    Cerrar-CrashAssistant -CarpetaJuego $CarpetaJuego
    $momento = if ($entro) { 'jugando' } elseif ($conecto) { 'entrar' } else { 'abrir' }
    $crash = Buscar-CrashNuevo -CarpetaCrash $carpetaCrash -Antes $antes
    $caidaJava = Buscar-CaidaDeJava -CarpetaJuego $CarpetaJuego -Antes $antesJava
    $codigo = $proceso.ExitCode
    if (-not $crash -and -not $caidaJava -and ($null -eq $codigo -or $codigo -eq 0 -or $codigo -eq $CodigoCierreDeConsola)) {
        return [pscustomobject]@{ Crasheo = $false; Causa = $null; RutaCrash = $null; Momento = $momento; ModsDistintos = $modsDistintos; PackNuevo = $packNuevo }
    }

    $salida = ''
    if (Test-Path -LiteralPath $logJuegoErr) { $salida += (Get-Content -LiteralPath $logJuegoErr -Tail 40 -ErrorAction SilentlyContinue | Out-String) }
    if (Test-Path -LiteralPath $logJuegoOut) { $salida += (Get-Content -LiteralPath $logJuegoOut -Tail 40 -ErrorAction SilentlyContinue | Out-String) }
    Escribir-Log "El juego se cerro solo (codigo $codigo, momento: $momento). Ultimas lineas:`n$salida"

    $causa = $null
    if ($crash) { $causa = Extraer-CausaCrash -RutaCrash $crash.FullName }
    if (-not $causa -and $caidaJava) { $causa = $caidaJava }
    if (-not $causa) { $causa = Obtener-CausaDeLogs -Rutas @($logJuegoErr, $logJuegoOut) }
    if (-not $caidaJava) { $causa = Completar-CausaConLog -Causa $causa -CarpetaJuego $CarpetaJuego }
    [pscustomobject]@{
        Crasheo       = $true
        Causa         = $causa
        RutaCrash     = if ($crash) { $crash.FullName } else { $null }
        Momento       = $momento
        ModsDistintos = $modsDistintos
        PackNuevo     = $packNuevo
        # NeoForge no encontro el juego base (minecraft/neoforge "[MISSING]",
        # o se cayo en la pantalla de carga buscando el modulo de neoforge):
        # no es un mod del pack. Paso el 28/11/2026 despues de un crash, con
        # algo de la partida anterior colgado; al rato abrio igual sin tocar
        # nada, y el arreglador habia culpado a 21 mods sanos.
        BaseFalta     = [bool]($salida -match "DisplayWindow\.updateModuleReads|Mod ID: '(minecraft|neoforge)', Requested by: .*Actual version: '\[MISSING\]'")
    }
}

function Cerrar-JavaColgado {
    <#  Antes de reintentar cuando el juego base "no aparece": cierra lo que
        haya quedado de Java usando esta carpeta del juego (otro juego
        trabado, la ventanita de CrashAssistant, un instalador de NeoForge
        cortado). Primero por las buenas; si sigue vivo a los 20 s, lo corta.
        Devuelve cuantos encontro. #>
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego)
    $colgados = @(Buscar-JuegoAbierto -CarpetaJuego $CarpetaJuego)
    # La ventanita de CrashAssistant no siempre lleva --gameDir en el comando.
    try {
        $colgados += @(Get-CimInstance Win32_Process -Filter "Name = 'java.exe' OR Name = 'javaw.exe'" -ErrorAction Stop |
            Where-Object { $_.CommandLine -match '(?i)crashassistant' -and ($colgados.ProcessId -notcontains $_.ProcessId) })
    } catch { }
    foreach ($p in $colgados) {
        Escribir-Log "Java que quedo de antes en esta carpeta: $($p.ProcessId) $([string]$p.CommandLine -replace '--accessToken\s+\S+', '--accessToken ***' | ForEach-Object { $_.Substring(0, [Math]::Min(160, $_.Length)) })"
        $proc = Get-Process -Id ([int]$p.ProcessId) -ErrorAction SilentlyContinue
        if ($proc) { Cerrar-JuegoProlijo -Proceso $proc }
    }
    $colgados.Count
}

function Extraer-ProblemasCargaMods {
    <#  Los reportes "-fml.txt" (falta una dependencia, version incompatible,
        etc.) NO son una excepcion -son un fallo de validacion de FML, asi
        que nunca traen ninguna linea "Caused by:"- vienen en bloques
        "-- Mod loading issue for: <modid> --" seguidos de una linea
        "Failure message: ...". Arma una causa con el/los modId + motivo,
        ORDENADA alfabeticamente por modId para que dos corridas con los
        mismos mods den siempre el mismo texto (de esto depende
        Es-MismaFalla para saber si dos intentos fallaron "igual").
        Devuelve $null si el reporte no tiene ningun bloque de ese tipo. #>
    param([string[]]$Lineas)
    if (-not $Lineas) { return $null }
    $problemas = New-Object System.Collections.ArrayList
    $modIdActual = $null
    $claseActual = $null
    $sinNombre = $false
    foreach ($linea in $Lineas) {
        if ($linea -match '^-- Mod loading issue for:\s*(.+?)\s*--\s*$') {
            $modIdActual = $Matches[1]
            $claseActual = $null
            $sinNombre = $false
            continue
        }
        # Sin "for:" el error salto en un hilo de carga en paralelo ("An
        # uncaught parallel processing error has occurred."): el mod es el
        # primero que aparece en la pila ("at TRANSFORMER/hazennstuff@1.4/").
        if ($linea -match '^-- Mod loading issue\s*--\s*$') {
            $modIdActual = $null
            $claseActual = $null
            $sinNombre = $true
            continue
        }
        if ($sinNombre -and -not $modIdActual -and $linea -match '^\s+at (?:TRANSFORMER|LAYER PLUGIN|PLUGIN)/([a-z0-9_\-]+)@' -and
            $Matches[1] -notmatch '^(minecraft|neoforge|fml_loader|fml)$') {
            $modIdActual = $Matches[1]
        }
        if ($sinNombre -and -not $claseActual) { $claseActual = Leer-ClaseFaltante -Texto $linea }
        if ($linea -match '^-- ' -and $linea -notmatch '^-- Mod loading issue') { $sinNombre = $false; $modIdActual = $null }
        # "has failed to load correctly" no dice nada: si el bloque trae la
        # clase que falta, esa es la causa (y es la misma que se ve en el log
        # cuando otro mod crashea antes y tapa este reporte: ver
        # Completar-CausaConLog).
        if ($modIdActual -and -not $claseActual) { $claseActual = Leer-ClaseFaltante -Texto $linea }
        if ($modIdActual -and $linea -match '^\s*Failure message:\s*(.+)$') {
            if ($claseActual) { [void]$problemas.Add("${modIdActual}: le falta la clase $claseActual") }
            else { [void]$problemas.Add("${modIdActual}: $($Matches[1].Trim())") }
            $modIdActual = $null
            $claseActual = $null
            $sinNombre = $false
        }
    }
    # Forge 1.20.1 los escribe distinto: "-- MOD fancymenu --", y la clase que
    # falta viene DESPUES del "Failure message" ("Exception message: ...").
    if ($problemas.Count -eq 0) {
        $mod = $null; $falla = $null; $clase = $null
        $cerrar = { if ($mod -and $falla) { [void]$problemas.Add($(if ($clase) { "${mod}: le falta la clase $clase" } else { "${mod}: $falla" })) } }
        foreach ($linea in $Lineas) {
            if ($linea -match '^-- ') {
                & $cerrar
                $mod = $null; $falla = $null; $clase = $null
                if ($linea -match '^-- MOD\s+([a-z0-9_\-]+)\s+--\s*$') { $mod = $Matches[1] }
                continue
            }
            if (-not $mod) { continue }
            if (-not $falla -and $linea -match '^\s*Failure message:\s*(.+)$') { $falla = $Matches[1].Trim() }
            elseif (-not $clase) { $clase = Leer-ClaseFaltante -Texto $linea }
        }
        & $cerrar
    }
    if ($problemas.Count -eq 0) { return $null }
    ($problemas | Sort-Object -Unique) -join ' | '
}

function Leer-ClaseFaltante {
    <#  De una linea con ClassNotFoundException / NoClassDefFoundError, la
        clase que falta con puntos (dev.worldgen.lithostitched.api.X), o
        $null. "Could not initialize class X" NO cuenta: esa clase existe,
        lo que fallo fue otra cosa antes. #>
    param([string]$Texto)
    if ($Texto -notmatch '(?:ClassNotFoundException|NoClassDefFoundError):\s*([A-Za-z_$][\w$]*(?:[./][\w$]+){2,})') { return $null }
    $clase = $Matches[1] -replace '/', '.'
    if ($clase -match '^(net\.minecraft|com\.mojang|java|javax|sun|jdk)\.') { return $null }
    $clase
}

function Buscar-FallosDeModEnLog {
    <#  Los mods que NeoForge no pudo construir ("Failed to create mod
        instance. ModID: tectonic"), con la clase que les faltaba y, si fue
        un Mixin, de que archivo de mixins. Devuelve una lista de
        { ModId; Clase; Mixin } (solo los que traen la clase), en orden. #>
    param([string[]]$Lineas)
    $fallos = @()
    $actual = $null
    foreach ($linea in @($Lineas)) {
        if ($linea -match '^\[\d') {
            if ($actual -and $actual.Clase) { $fallos += $actual }
            $actual = $null
            if ($linea -match 'Failed to (?:create mod instance|register automatic subscribers|load mod)[^\r\n]*?ModID:\s*([\w\-]+)') {
                $actual = @{ ModId = $Matches[1]; Clase = $null; Mixin = $null }
            }
            continue
        }
        if (-not $actual) { continue }
        $c = Leer-ClaseFaltante -Texto $linea
        if ($c) { $actual.Clase = $c }   # la ultima: la mas de adentro
        if (-not $actual.Mixin -and $linea -match 'Attach error for ([\w.\-]+\.json)') { $actual.Mixin = $Matches[1] }
    }
    if ($actual -and $actual.Clase) { $fallos += $actual }
    $vistos = @{}
    @($fallos | Where-Object { if ($vistos.ContainsKey($_.ModId)) { $false } else { $vistos[$_.ModId] = $true; $true } })
}

function Completar-CausaConLog {
    <#  A veces el error que se ve NO es el de verdad: un mod no pudo cargar
        (le falta una clase de otro mod que no esta en el pack), NeoForge
        sigue igual un rato y OTRO mod se cae despues por eso. Paso el
        03/10/2026: a Tectonic 3.0.28 le faltaba Lithostitched (Modrinth lo
        pide, pero el .jar no lo declara y NeoForge ni avisa), y lo que se
        veia era Spore ("Trying to access unbound value ... spore:..."),
        que no tenia nada que ver. El primer error de verdad queda en
        logs\latest.log: si esta, esa es la causa, con el mismo formato que
        un reporte -fml.txt ("tectonic: le falta la clase X"). Si la causa ya
        es de un -fml.txt, o el log no dice nada, la deja como estaba. #>
    param([string]$Causa, [Parameter(Mandatory = $true)][string]$CarpetaJuego)
    if ($Causa -and $Causa -match '^[a-z0-9_\-]+:\s') { return $Causa }
    $rutaLog = Join-Path $CarpetaJuego 'logs\latest.log'
    if (-not (Test-Path -LiteralPath $rutaLog)) { return $Causa }
    $lineas = @()
    try {
        $flujo = [System.IO.File]::Open($rutaLog, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]'ReadWrite, Delete')
        try { $lineas = @((New-Object System.IO.StreamReader($flujo, [System.Text.Encoding]::UTF8)).ReadToEnd() -split "`r?`n") }
        finally { $flujo.Dispose() }
    } catch { return $Causa }
    $fallos = @(Buscar-FallosDeModEnLog -Lineas $lineas)
    if (-not $fallos.Count) { return $Causa }
    $entradas = @($fallos | ForEach-Object {
        $e = "$($_.ModId): le falta la clase $($_.Clase)"
        if ($_.Mixin) { $e += " (mixin $($_.Mixin))" }
        $e
    })
    $nueva = ($entradas | Sort-Object) -join ' | '
    if ($Causa) { Escribir-Log "El error que se vio ($Causa) es una consecuencia: el de verdad, en logs\latest.log, es: $nueva" }
    $nueva
}

function Extraer-CausaCrash {
    <#  Saca del crash report la linea que de verdad explica que paso: la
        ULTIMA "Caused by:" (la primera suele ser solo el envoltorio del
        mixin/transformer, no la causa real - por eso la ultima, no la
        primera). Si no hay ninguna "Caused by:", puede ser un reporte
        "-fml.txt" (ver Extraer-ProblemasCargaMods); y si tampoco es eso,
        se usa la linea "Description:". Devuelve $null si no encuentra nada
        util (nunca tira error: esto es solo para dar mas info, no puede
        ser la causa de un fallo nuevo). #>
    param([Parameter(Mandatory = $true)][string]$RutaCrash)
    try {
        $lineas = Get-Content -LiteralPath $RutaCrash -Encoding UTF8 -ErrorAction Stop
    } catch { return $null }

    $causas = @($lineas | Where-Object { $_ -match '^Caused by:\s*(.+)$' } | ForEach-Object {
        [void]($_ -match '^Caused by:\s*(.+)$'); $Matches[1]
    })
    if ($causas.Count -gt 0) { return $causas[-1] }

    $problemasMods = Extraer-ProblemasCargaMods -Lineas $lineas
    if ($problemasMods) { return $problemasMods }

    $desc = $lineas | Where-Object { $_ -match '^Description:\s*(.+)$' } | Select-Object -First 1
    if ($desc -match '^Description:\s*(.+)$') { return $Matches[1] }
    $null
}

# ==================================================== explicarle el crash al amigo ===

function Detectar-RamFisicaGB {
    <#  Cuanta memoria RAM tiene esta computadora en total, redondeada para
        abajo. Devuelve $null si no se pudo detectar (nunca tira error: es
        solo un dato para sugerir un numero, el launcher no depende de esto
        para funcionar). #>
    try {
        $info = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        [Math]::Floor([double]$info.TotalPhysicalMemory / 1GB)
    } catch { $null }
}

function Ajustar-RamAEstaPc {
    <#  La memoria del servidor.json la elige el dueno para SU pack, sin saber
        que PC tiene cada amigo. Si a esta PC no le alcanza (hay que dejarle
        2 GB a Windows), pedirle esa cantidad igual hace que todo se arrastre
        o que Java ni arranque: se baja a lo que hay, con un aviso una sola
        vez. Nunca sube nada; la memoria elegida a mano (ramGB del
        config.json) no pasa por aca. #>
    param([Parameter(Mandatory = $true)][int]$RamPedidaGB)
    if ($RamPedidaGB -le 0) { return $RamPedidaGB }
    $fisicaGB = Detectar-RamFisicaGB
    if (-not $fisicaGB) { return $RamPedidaGB }
    $maximo = [Math]::Max(2, $fisicaGB - 2)
    if ($RamPedidaGB -le $maximo) { return $RamPedidaGB }
    if (-not $script:_avisoRamAjustada) {
        $script:_avisoRamAjustada = $true
        Advertencia "El servidor pide $RamPedidaGB GB de memoria para el juego, pero esta PC tiene $fisicaGB GB en total. Uso $maximo GB para no dejar a Windows sin memoria (si el juego anda lento, cerrá el navegador y otros programas)."
    }
    $maximo
}
$_avisoRamAjustada = $false

function Ofrecer-AumentarRam {
    <#  Se llama cuando el juego dio OutOfMemoryError. Esto SIEMPRE depende
        de la computadora de cada amigo (cuanta memoria tiene, que mas
        tiene abierto), nunca del modpack en si -por eso la solucion se
        guarda LOCAL, en el config.json de esta PC (campo ramGB), y nunca
        se toca el servidor.json del dueno (eso le cambiaria la memoria a
        TODOS los demas jugadores, no solo a este). Devuelve los GB con los
        que hay que reintentar (el mismo $RamActualGB si no se pudo o no se
        quiso cambiar nada). #>
    param(
        [Parameter(Mandatory = $true)][int]$RamActualGB,
        [Parameter(Mandatory = $true)][string]$Enlace,
        [Parameter(Mandatory = $true)][string]$Nombre
    )
    $fisicaGB = Detectar-RamFisicaGB
    if (-not $fisicaGB) {
        Info 'No pude averiguar cuánta memoria tiene esta computadora. Si sabés cuánta RAM tiene tu PC, avisale al dueño del servidor.'
        return $RamActualGB
    }
    Info "Esta computadora tiene $fisicaGB GB de memoria en total. Ahora mismo el juego está pidiendo hasta $RamActualGB GB."
    $margenParaWindows = 2
    $sugerida = [Math]::Min($fisicaGB - $margenParaWindows, $RamActualGB + 2)
    if ($sugerida -le $RamActualGB) {
        Advertencia 'Esta computadora no tiene memoria de sobra para darle más al juego. Cerrá otros programas (el navegador, por ejemplo) y volvé a intentar; si sigue sin andar, puede que esta PC no alcance para este modpack.'
        return $RamActualGB
    }
    if (-not (Preguntar-SiNo -Pregunta "Le doy $sugerida GB de memoria al juego en vez de $RamActualGB GB, solo en esta computadora?" -PorDefecto $false)) { return $RamActualGB }
    Guardar-Config -Enlace $Enlace -Nombre $Nombre -RamGB $sugerida
    Ok "Listo, guardado. De ahora en más, en esta computadora, el juego va a pedir $sugerida GB."
    $sugerida
}

function Explicar-Crash {
    <#  Traduce la causa tecnica de un crash (la que devuelve Extraer-CausaCrash)
        a un mensaje que un amigo sin idea de programacion pueda entender, y
        le dice que hacer. Cuando el reporte no alcanza para saber con
        certeza que mod tiene la culpa (Mixin ambiguo, ConcurrentModification),
        la respuesta es avisarle al dueno del servidor: el, en su propia PC,
        puede correr arreglar-modpack.ps1, que prueba los mods de a uno hasta
        encontrar el culpable -pero tarda varios minutos prendiendo y
        apagando el juego, asi que no tiene sentido pedirselo a un amigo que
        solo quiere jugar. Devuelve { Tipo; Mensaje }; Tipo = 'RAM' es el
        unico caso que el que llama trata distinto (ofrece reintentar). #>
    param(
        [string]$Causa,
        [string]$RutaCrash,
        [string]$CarpetaMods = ''
    )
    $reporte = ''
    if ($RutaCrash) { $reporte = " (el reporte quedó en $RutaCrash)" }

    if (-not $Causa) {
        return [ordered]@{ Tipo = 'DESCONOCIDO'; Mensaje = "No encontré el motivo en ningún reporte$reporte." }
    }
    if ($Causa -match 'OutOfMemoryError') {
        return [ordered]@{ Tipo = 'RAM'; Mensaje = 'El juego se quedó sin memoria en ESTA computadora (depende de cada PC, no es que el modpack este mal armado).' }
    }
    if ($Causa -match '^JavaFatalError') {
        return [ordered]@{ Tipo = 'JVM'; Mensaje = "Se cayó Java mismo, no un mod ($($Causa -replace '^JavaFatalError \(hs_err\):\s*', '')). Casi siempre es el driver de la placa de video: actualizalo desde la página de NVIDIA, AMD o Intel y volvé a probar." }
    }
    if ($Causa -match '^([a-z0-9_\-]+): le falta la clase') {
        $mods = @([regex]::Matches($Causa, '(?:^|\|\s*)([a-z0-9_\-]+): le falta la clase') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
        return [ordered]@{ Tipo = 'FALTA_MOD'; Mensaje = "El mod '$($mods -join "', '")' no pudo cargar: necesita otro mod que no está en el pack ($Causa). El arreglador puede probar agregarlo; si anda, el dueño lo tiene que sumar al pack para todos." }
    }
    if ($Causa -match '^\S+: .*(requires|depends|incompatible|duplicate|only supports)|Mod loading|zip END header') {
        return [ordered]@{ Tipo = 'CARGA_MODS'; Mensaje = "El juego no pudo cargar los mods del pack: $Causa" }
    }
    if ($Causa -match 'ClassNotFoundException|NoClassDefFoundError') {
        return [ordered]@{ Tipo = 'MODS_INCOMPATIBLES'; Mensaje = "Un mod busca algo de otro mod que no está, o que cambió de versión ($Causa)$reporte." }
    }
    if ($Causa -match 'MixinTransformerError|MixinApplyError|InvalidMixinException') {
        $modCoincidente = $null
        if ($Causa -match '\.mixins\.([A-Za-z0-9_]+)\.json' -and $CarpetaMods -and (Test-Path -LiteralPath $CarpetaMods)) {
            $pista = $Matches[1]
            $modCoincidente = Get-ChildItem -LiteralPath $CarpetaMods -Filter '*.jar' -ErrorAction SilentlyContinue |
                Where-Object { $_.BaseName -match [regex]::Escape($pista) } | Select-Object -First 1
        }
        if ($modCoincidente) {
            return [ordered]@{ Tipo = 'MOD_IDENTIFICADO'; Mensaje = "Un mod está chocando con otro. El principal sospechoso es '$($modCoincidente.Name)'$reporte." }
        }
        return [ordered]@{ Tipo = 'AMBIGUO'; Mensaje = "Un mod está chocando con otro, pero el reporte no dice claro cuál es$reporte." }
    }
    if ($Causa -match 'ConcurrentModificationException') {
        return [ordered]@{ Tipo = 'AMBIGUO'; Mensaje = "Dos mods están chocando entre sí, pero el reporte no dice cuál es el culpable$reporte." }
    }
    if ($Causa -match "NoSuchMethodError:?\s*'?([^']+)") {
        $firma = $Matches[1]
        return [ordered]@{ Tipo = 'VERSION_INCOMPATIBLE'; Mensaje = "Un mod quedó desactualizado: pide algo que ya no existe así (esperaba: $firma)$reporte." }
    }
    [ordered]@{ Tipo = 'OTRO'; Mensaje = "Motivo: $Causa$reporte." }
}

function Ofrecer-Arreglador {
    <#  Le ofrece al amigo correr arreglar-modpack.ps1 en esta misma ventana:
        encuentra el/los mods culpables, los aparta en ESTA PC (para que pueda
        jugar ya) y le arma el mensaje para el dueno. Devuelve 'arreglado'
        (aparto mods: hay que volver a abrir el juego), 'sin-problema' (con
        el pack actual el juego abre y entra: vale la pena reintentar),
        'no' (no quiso o no esta el archivo) o 'fallo'. #>
    $ruta = Join-Path $RaizScript 'arreglar-modpack.ps1'
    if (-not (Test-Path -LiteralPath $ruta)) {
        Info 'Avisale al dueño del servidor y pasale el archivo instalar-registro.txt (no tiene tu clave).'
        return 'no'
    }
    Write-Host ''
    Info 'Esto casi siempre es un mod del pack que choca con otro. El arreglador lo encuentra solo: abre y cierra el juego varias veces hasta dar con el culpable, lo aparta en ESTA PC para que puedas jugar ya, y te arma un mensaje para pasarle al dueño así lo arregla para todos.'
    if (-not (Preguntar-SiNo -Pregunta 'Lo corremos ahora? Tarda entre 5 y 30 minutos, y mientras tanto no toques el juego.' -PorDefecto $true)) {
        Info 'Ok. Cuando quieras, hace doble clic en ARREGLAR.bat (está al lado de JUGAR.bat).'
        return 'no'
    }
    Escribir-Log 'Arranca el arreglador desde el launcher.'
    # La marca del .bat es de ESTE proceso: el arreglador no la toca (si
    # no, un "fin" suyo taparia un corte de golpe de este despues).
    $marca = $env:LANZADOR_MARCA
    $env:LANZADOR_MARCA = $null
    # El arreglador habla por consola (abre y cierra el juego y va contando):
    # si la consola estaba escondida, se muestra mientras trabaja.
    $reocultar = $script:UsarVentanas -and ($env:JMR_OCULTAR_CONSOLA -eq '1')
    if ($script:UsarVentanas) {
        Titulo 'Buscando el mod que rompe el juego'
        Info 'Se abre una ventana negra con el detalle de lo que va haciendo: dejala trabajar.'
        Mostrar-Consola
    }
    try { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ruta -DesdeLauncher }
    finally {
        $env:LANZADOR_MARCA = $marca
        if ($reocultar) { [void](Ocultar-Consola) }
    }
    $codigo = $LASTEXITCODE
    Escribir-Log "El arreglador termino con codigo $codigo."
    switch ($codigo) {
        0 { return 'arreglado' }
        3 { return 'sin-problema' }
        default { return 'fallo' }
    }
}

# =================================== el arreglo para mandarle al dueno ===

<#  Cuando el arreglador arregla esta PC y el amigo dice que si se lo quiere
    mandar al dueno, lo copia al portapapeles (Mostrar-BloqueArreglo, en
    arreglar-modpack.ps1) y lo anota en informes-doctor\. Con eso el launcher
    avisa que esta copiado y lo vuelve a copiar: al volver a abrir el juego
    (lo que dijo el arreglador queda muy arriba en la ventana), al cerrarlo
    (mientras jugaba pudo copiar otra cosa) y las primeras veces que se abre
    JUGAR.bat, mientras el dueno no lo aplique. #>

$MaxAvisosArregloAlAbrir = 3

function Get-RutaArregloPendiente {
    Join-Path (Join-Path $RaizScript 'informes-doctor') 'arreglo-para-el-dueno.json'
}

function Guardar-ArregloPendiente {
    param([Parameter(Mandatory = $true)]$Datos)
    $ruta = Get-RutaArregloPendiente
    New-Item -ItemType Directory -Path (Split-Path -Parent $ruta) -Force | Out-Null
    [System.IO.File]::WriteAllText($ruta, ($Datos | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
}

function Anotar-ArregloPendiente {
    param(
        # El informe .json: es el bloque tal cual se le manda al dueno.
        [Parameter(Mandatory = $true)][string]$RutaInforme,
        # La copia en el escritorio ('' si no se pudo dejar).
        [string]$RutaEscritorio = ''
    )
    Guardar-ArregloPendiente -Datos ([pscustomobject][ordered]@{
        formato = 1; informe = $RutaInforme; escritorio = $RutaEscritorio
        fecha = (Get-Date).ToString('dd/MM/yyyy HH:mm'); avisosAlAbrir = 0
    })
}

function Olvidar-ArregloPendiente {
    Remove-Item -LiteralPath (Get-RutaArregloPendiente) -Force -ErrorAction SilentlyContinue
}

function Leer-ArregloPendiente {
    <#  Lo anotado, o $null si no hay nada (o si el informe ya no esta: ahi
        no hay nada que copiar, y se olvida). #>
    $ruta = Get-RutaArregloPendiente
    if (-not (Test-Path -LiteralPath $ruta)) { return $null }
    try { $d = [System.IO.File]::ReadAllText($ruta, [System.Text.Encoding]::UTF8) | ConvertFrom-Json } catch { $d = $null }
    if (-not $d -or -not $d.PSObject.Properties['informe'] -or -not $d.informe -or -not (Test-Path -LiteralPath ([string]$d.informe))) {
        Olvidar-ArregloPendiente
        return $null
    }
    $d
}

function Copiar-AlPortapapeles {
    param([Parameter(Mandatory = $true)][string]$Texto)
    try { Set-Clipboard -Value $Texto -ErrorAction Stop; $true }
    catch { Escribir-Log "No pude copiar al portapapeles: $($_.Exception.Message)"; $false }
}

function Recordar-ArregloParaElDueno {
    <#  Vuelve a copiar al portapapeles el arreglo anotado y lo avisa. $true
        si habia uno. -Cuando: 'reabrir' (recien lo armo el arreglador),
        'cerrar' (cerro el juego) o 'abrir' (arranca JUGAR.bat: solo las
        primeras $MaxAvisosArregloAlAbrir veces, por si ya se lo mando y el
        dueno tarda en aplicarlo). #>
    param([Parameter(Mandatory = $true)][ValidateSet('reabrir', 'cerrar', 'abrir')][string]$Cuando)
    $p = Leer-ArregloPendiente
    if (-not $p) { return $false }
    if ($Cuando -eq 'abrir') {
        $avisos = if ($p.PSObject.Properties['avisosAlAbrir']) { [int]$p.avisosAlAbrir } else { 0 }
        if ($avisos -ge $MaxAvisosArregloAlAbrir) { return $false }
        $p | Add-Member -NotePropertyName avisosAlAbrir -NotePropertyValue ($avisos + 1) -Force
        try { Guardar-ArregloPendiente -Datos $p } catch {}
    }
    # Igual que Mostrar-BloqueArreglo: UTF-8, si no los acentos llegan rotos.
    $bloque = [System.IO.File]::ReadAllText([string]$p.informe, [System.Text.Encoding]::UTF8)
    $copiado = Copiar-AlPortapapeles -Texto $bloque
    Escribir-Log "Arreglo para el dueno ($Cuando): $(if ($copiado) { 'copiado' } else { 'no se pudo copiar' }) ($($p.informe))."
    Write-Host ''
    if ($copiado) {
        switch ($Cuando) {
            'reabrir' { Ok 'El arreglo para el dueño del servidor quedó copiado en el portapapeles: pegalo (Ctrl+V) en WhatsApp, Discord o Gmail y mandaselo tal cual. Cuando cierres el juego te lo vuelvo a copiar, por si mientras tanto copias otra cosa.' }
            'cerrar' { Ok 'Te dejé copiado en el portapapeles el arreglo para el dueño del servidor: pegalo (Ctrl+V) en WhatsApp, Discord o Gmail y mandaselo tal cual, sin agregarle nada. Así lo arregla para todos.' }
            'abrir' {
                $cuandoSeArmo = if ($p.PSObject.Properties['fecha'] -and $p.fecha) { " el $($p.fecha)" } else { '' }
                Info "El dueño todavía no aplicó el arreglo que armó el arreglador en esta PC$cuandoSeArmo. Te lo dejé copiado en el portapapeles: si no se lo mandaste, pegalo (Ctrl+V) en WhatsApp, Discord o Gmail y mandaselo tal cual."
                Info 'Si ya se lo mandaste, no hace falta otra vez: cuando lo aplique, el launcher se da cuenta solo.'
            }
        }
    } else {
        Advertencia 'No pude copiar solo al portapapeles el arreglo para el dueño del servidor.'
    }
    $escritorio = if ($p.PSObject.Properties['escritorio']) { [string]$p.escritorio } else { '' }
    if ($escritorio -and (Test-Path -LiteralPath $escritorio)) {
        Info "También está en el escritorio: '$(Split-Path -Leaf $escritorio)' (sirve para mandarlo adjunto)."
    } elseif (-not $copiado) {
        Info "Está en este archivo, para mandarlo adjunto: $($p.informe)"
    }
    $true
}

function Revisar-ArregloPendiente {
    <#  Al abrir JUGAR.bat, despues de ver que mods sigue apartando o
        agregando el arreglador: si ya no queda ninguno, el pack no necesita
        mas el arreglo anotado (el dueno lo aplico, o cambio el pack) y se
        olvida; si siguen, se le recuerda al amigo. Sin FTP no se sabe, y con
        -Seguir (se reabrio solo) ya se lo dijo el que lo abrio. Devuelve
        'nada', 'aplicado', 'recordado' o 'pendiente'. #>
    param([bool]$SinFtp, [int]$Apartados, [int]$Agregados, [bool]$Seguir)
    if (-not (Leer-ArregloPendiente)) { return 'nada' }
    if (-not $SinFtp -and $Apartados -eq 0 -and $Agregados -eq 0) {
        Olvidar-ArregloPendiente
        Escribir-Log 'El arreglo anotado para el dueno ya no hace falta (el pack cambio): lo olvido.'
        return 'aplicado'
    }
    if ($Seguir) { return 'pendiente' }
    if (Recordar-ArregloParaElDueno -Cuando 'abrir') { 'recordado' } else { 'pendiente' }
}

# ============================================ graficos (shaders y rendimiento) ===

<#  El amigo elige UNA vez (y de nuevo si al arrancar escribe 'reconfig'):
    - "rendimiento": todo al minimo para que ande fluido en una PC floja.
    - "shaders": luces, sombras y agua lindas (Iris + un pack de shaders).
    Lo elegido va en config.json ("graficos"). Lo que de verdad se cambio en
    la carpeta del juego va en launcher-graficos.json, adentro de esa misma
    carpeta: los valores que habia antes (para volver atras si despues dice
    que no) y los mods/pack de shaders que puso el launcher. Asi cada cambio
    se hace una sola vez: si despues el amigo toca algo adentro del juego, no
    se lo pisa en cada arranque. #>

$ShaderLindo = 'complementary-reimagined'
$ShaderLindoReserva = 'bsl-shaders'
$ShaderLiviano = 'makeup-ultra-fast-shaders'
# Ademas del pack principal, se bajan estos para que el amigo pruebe y elija
# el que mas le gusta (Opciones > Video > Shader Packs). Son proyectos de
# Modrinth para Iris, de unos pocos MB cada uno. Una PC floja recibe solo los
# livianos.
$ShadersAbanico = @('complementary-reimagined', 'complementary-unbound', 'bsl-shaders', 'solas-shader', 'photon-shader', 'miniature-shader', 'sildurs-vibrant-shaders', 'makeup-ultra-fast-shaders')
$ShadersAbanicoLiviano = @('makeup-ultra-fast-shaders', 'miniature-shader', 'sildurs-vibrant-shaders')
# Proyectos de Modrinth (el id no cambia nunca; el nombre del .jar si).
$ProyectoIris = 'YL57xq9U'
$ProyectoOculus = 'GchcoXML'
$ProyectoSodium = 'AANobbMI'
$ProyectoEmbeddium = 'sk9rgfiA'

# La configuracion "100% rendimiento", con cada valor escrito tal cual queda
# en el archivo. En options.txt se agrega lo que falte (el juego completa
# solo el resto); en los de los mods solo se cambia lo que ya existe, por si
# otra version del mod no tiene esa opcion.
$GraficosRendimiento = @(
    @{ Archivo = 'options.txt'; Tipo = 'opciones'; Valores = [ordered]@{
            renderDistance = '6'; simulationDistance = '5'; graphicsMode = '0'; ao = 'false'
            biomeBlendRadius = '0'; mipmapLevels = '0'; entityShadows = 'false'; particles = '2'
            renderClouds = '"false"'; enableVsync = 'false'; maxFps = '60'
            entityDistanceScaling = '0.5'; menuBackgroundBlurriness = '0'
        }
    }
    @{ Archivo = 'config\sodium-options.json'; Tipo = 'json'; Valores = [ordered]@{
            'quality.weather_quality' = '"FAST"'; 'quality.leaves_quality' = '"FAST"'; 'quality.enable_vignette' = 'false'
        }
    }
    # Distant Horizons: sin el paisaje lejano (es lo que mas le pide a la
    # placa de video) y con un solo hilo armandolo. Apagado, su aviso en el
    # chat de "el G1 de Java da tirones" no viene al caso (es el de siempre).
    @{ Archivo = 'config\DistantHorizons.toml'; Tipo = 'toml'; Valores = [ordered]@{
            'client.advanced.debugging.rendererMode' = '"DISABLED"'; 'common.multiThreading.numberOfThreads' = '1'
            'common.logging.warning.showGarbageCollectorWarning' = 'false'
        }
    }
)
# Los que pone por defecto el launcher oficial de Mojang: menos tirones
# cuando Java limpia la memoria.
$JvmRendimiento = @('-XX:+UnlockExperimentalVMOptions', '-XX:+UseG1GC', '-XX:G1NewSizePercent=20', '-XX:G1ReservePercent=20', '-XX:MaxGCPauseMillis=50', '-XX:G1HeapRegionSize=32M')

function Get-ConfigGraficos {
    <#  Lo que eligio el amigo: @{ Rendimiento; Shaders }, cada uno $true,
        $false, o $null si todavia no se le pregunto. #>
    param($Config)
    # Dh / DhDistancia: Distant Horizons prendido y hasta cuantos chunks;
    # Extras: $false si el launcher los saco porque el juego se caia.
    $elegido = @{ Rendimiento = $null; Shaders = $null; Dh = $null; DhDistancia = $null; Extras = $null }
    if (-not $Config -or -not $Config.PSObject.Properties['graficos'] -or -not $Config.graficos) { return $elegido }
    $g = $Config.graficos
    if ($g.PSObject.Properties['rendimiento'] -and $g.rendimiento -is [bool]) { $elegido.Rendimiento = $g.rendimiento }
    if ($g.PSObject.Properties['shaders'] -and $g.shaders -is [bool]) { $elegido.Shaders = $g.shaders }
    if ($g.PSObject.Properties['dh'] -and $g.dh -is [bool]) { $elegido.Dh = $g.dh }
    if ($g.PSObject.Properties['dhDistancia'] -and $g.dhDistancia -is [int]) { $elegido.DhDistancia = $g.dhDistancia }
    if ($g.PSObject.Properties['extras'] -and $g.extras -is [bool]) { $elegido.Extras = $g.extras }
    $elegido
}

function Describir-Graficos {
    param([Parameter(Mandatory = $true)]$Elegido)
    $partes = @()
    if ($null -ne $Elegido.Rendimiento) { $partes += "rendimiento: $(if ($Elegido.Rendimiento) { 'si' } else { 'no' })" }
    if ($null -ne $Elegido.Shaders) { $partes += "shaders: $(if ($Elegido.Shaders) { 'si' } else { 'no' })" }
    $partes -join ', '
}

function Elegir-AccionInicio {
    <#  La pantalla de entrada. Devuelve lo mismo que se escribiria en la
        consola: '' (jugar), 'nombre', 'cambiar', 'clave', 'skin', 'reconfig' o 'salir'. #>
    param([string]$Jugador, [string]$Resumen = '', [string]$Servidor = '')
    if ($script:UsarVentanas) {
        try {
            switch (Mostrar-MenuInicio -Jugador $Jugador -Resumen $Resumen -Servidor $Servidor -ConSkin:(Test-SkinsListas)) {
                'opciones' { return 'reconfig' }
                'skin' { return 'skin' }
                'nombre' { return 'nombre' }
                'enlace' { return 'cambiar' }
                'clave' { return 'clave' }
                'salir' { return 'salir' }
                default { return '' }
            }
        } catch {
            Escribir-Log "La ventana de inicio fallo, sigo por la consola: $($_.Exception.Message)"
            Volver-AConsola
        }
    }
    ((Leer-Linea "Apretá ENTER para seguir así. Escribí 'nombre' para cambiar tu nombre de jugador, 'cambiar' si el dueño te pasó un enlace nuevo, 'clave' para tu clave del servidor, $(if (Test-SkinsListas) { "'skin' para elegir tu skin, " })o 'reconfig' si querés cambiar algo de la configuración (shaders, rendimiento, Distant Horizons)")).Trim().Trim('"', "'").ToLower()
}

function Get-ComoCambiarOpciones {
    <#  Como se vuelve a la pantalla de opciones, segun haya ventanas o no. #>
    if ($script:UsarVentanas) { return "con el botón 'Opciones de juego' de la pantalla de inicio" }
    "al abrir escribí 'reconfig'"
}

function Editar-OpcionesDesdeMenu {
    <#  Con ventanas: abre las opciones de juego directo desde el menu de
        inicio, con lo que se sabe del servidor de la vez anterior. Devuelve
        'guardo', 'cancelo' o '' si no se pudo (entonces las opciones se
        preguntan despues de consultar el servidor, como siempre). Al
        terminar o cancelar, el menu vuelve a aparecer: cancelar NO abre el
        juego. #>
    param([string]$Enlace, [string]$Nombre)
    if (-not $script:UsarVentanas) { return '' }
    try {
        $m = Leer-ManifiestoGuardado -Enlace $Enlace
        if (-not $m) { return '' }
        $graficos = Get-ConfigGraficos (Leer-ConfigCruda)
        $actual = @{ Rendimiento = $graficos.Rendimiento; Shaders = $graficos.Shaders; Dh = $null; DhDistancia = $null; Extras = $null }
        foreach ($k in 'Dh', 'DhDistancia', 'Extras') { if ($graficos.ContainsKey($k)) { $actual[$k] = $graficos[$k] } }
        $ctx = Get-ContextoShaders -Manifiesto $m
        $hayExtras = @(Get-ExtrasPosibles -Manifiesto $m).Count -gt 0
        $r = Mostrar-VentanaOpciones -Actual $actual -HayShaders $ctx.Posible -PorQueNoShaders $ctx.Motivo -HayExtras $hayExtras -PcFloja (Get-PcFloja)
        if ($null -eq $r) { return 'cancelo' }
        Guardar-Config -Enlace $Enlace -Nombre $Nombre -Graficos $r
        return 'guardo'
    } catch {
        Escribir-Log "No pude abrir las opciones desde el menu, las pregunto despues: $($_.Exception.Message)"
        return ''
    }
}

function Get-NombreServidorGuardado {
    param([string]$Enlace)
    try {
        $m = Leer-ManifiestoGuardado -Enlace $Enlace
        if ($m -and $m.PSObject.Properties['nombre']) { return [string]$m.nombre }
    } catch { }
    ''
}

function Es-PedidoReconfig {
    <#  'reconfig' (o 'reconfigurar', 'config'...), aunque lo escriba entre
        comillas como aparece en el mensaje. #>
    param([string]$Texto)
    if (-not $Texto) { return $false }
    $Texto.Trim().Trim('"', "'", ' ').ToLower() -match '^(re)?conf'
}

function Preguntar-SiNo {
    param([Parameter(Mandatory = $true)][string]$Pregunta, [bool]$PorDefecto = $false)
    if ($script:UsarVentanas) {
        try {
            $porDefecto = if ($PorDefecto) { 0 } else { 1 }
            $op = Mostrar-Pregunta -Texto ((Get-ContextoPregunta) + $Pregunta) -Botones @('Si', 'No') -PorDefecto $porDefecto -Cancelar $porDefecto
            return ($op -eq 0)
        } catch {
            Escribir-Log "La ventana de la pregunta fallo, sigo por la consola: $($_.Exception.Message)"
            Volver-AConsola
        }
    }
    $ayuda = if ($PorDefecto) { '(s/n, ENTER = sí)' } else { '(s/n, ENTER = no)' }
    while ($true) {
        $r = ((Leer-Linea "$Pregunta $ayuda")).Trim().ToLower()
        if (-not $r) { return $PorDefecto }
        if ($r -match '^[sy]') { return $true }
        if ($r -match '^n') { return $false }
        Advertencia "Escribí 's' para sí o 'n' para no."
    }
}

function Es-PlacaIntegrada {
    <#  Las placas de video que vienen dentro del procesador (las flojas). #>
    param([string]$Nombre)
    if ($Nombre -match '(?i)\bArc\b') { return $false }
    if ($Nombre -match '(?i)\bIntel\b') { return $true }
    $Nombre -match '(?i)Radeon\s*(\(TM\)\s*)?(Vega\s*\d*\s*)?Graphics'
}

function Get-PcFloja {
    <#  $true si esta PC parece justa para un modpack: 8 GB de memoria o
        menos, o solo placa de video integrada. Es solo para recomendar: si
        no se puede saber, $false. #>
    try {
        $memoria = [double](Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop).TotalPhysicalMemory
        if ($memoria -gt 0 -and $memoria -le 8.5GB) { return $true }
        $placas = @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction Stop | ForEach-Object { [string]$_.Name } |
                Where-Object { $_ -and $_ -notmatch '(?i)Basic Display|Remote|Virtual|Parsec|DisplayLink|Citrix|Mirror' })
        if ($placas.Count -eq 0) { return $false }
        return (@($placas | Where-Object { -not (Es-PlacaIntegrada $_) }).Count -eq 0)
    } catch {
        Escribir-Log "No pude ver la memoria/placa de video: $($_.Exception.Message)"
        return $false
    }
}

function Preguntar-Graficos {
    <#  Le pregunta al amigo lo que falte (todo, con -Todo: es el 'reconfig').
        Devuelve el @{ Rendimiento; Shaders } nuevo. #>
    param(
        [Parameter(Mandatory = $true)]$Actual,
        [bool]$HayShaders,
        [string]$PorQueNoShaders = '',
        [switch]$Todo,
        [bool]$HayExtras = $false
    )
    $nuevo = @{ Rendimiento = $Actual.Rendimiento; Shaders = $Actual.Shaders; Dh = $null; DhDistancia = $null; Extras = $null }
    foreach ($k in 'Dh', 'DhDistancia', 'Extras') { if ($Actual.ContainsKey($k)) { $nuevo[$k] = $Actual[$k] } }
    $floja = Get-PcFloja
    if ($script:UsarVentanas -and ($Todo -or $null -eq $nuevo.Rendimiento -or ($HayShaders -and $null -eq $nuevo.Shaders))) {
        try {
            $r = Mostrar-VentanaOpciones -Actual $nuevo -HayShaders $HayShaders -PorQueNoShaders $PorQueNoShaders -HayExtras $HayExtras -PcFloja $floja
            if ($null -ne $r) { return $r }
            # Cancelo: queda lo que habia, y lo que faltaba se completa con lo recomendado.
            if ($null -eq $nuevo.Rendimiento) { $nuevo.Rendimiento = $floja }
            if ($HayShaders -and $null -eq $nuevo.Shaders) { $nuevo.Shaders = $false }
            return $nuevo
        } catch {
            Escribir-Log "La ventana de opciones fallo, sigo por la consola: $($_.Exception.Message)"
            Volver-AConsola
        }
    }
    if ($Todo -or $null -eq $nuevo.Rendimiento) {
        Info 'Configuración para rendimiento: pone todo al mínimo para que el juego ande lo más fluido posible (se ve más simple y se ve menos lejos). Ideal para PCs flojas.'
        if ($floja) { Info 'Tu PC parece justa para este modpack (poca memoria o placa de video integrada): te la recomiendo.' }
        $nuevo.Rendimiento = Preguntar-SiNo -Pregunta 'Querés la configuración para rendimiento?' -PorDefecto $floja
        Write-Host ''
    }
    if ($HayShaders) {
        if ($Todo -or $null -eq $nuevo.Shaders) {
            Info 'Shaders: luces, sombras, agua y cielo mucho más lindos. Piden una buena placa de video: en una PC floja el juego anda lento.'
            if ($nuevo.Rendimiento) { Info 'Como elegiste rendimiento, si decís que sí te pongo unos shaders livianos.' }
            elseif ($floja) { Info 'Con esta PC no te los recomiendo.' }
            $nuevo.Shaders = Preguntar-SiNo -Pregunta 'Querés shaders?' -PorDefecto $false
            Write-Host ''
        }
    } elseif ($Todo -and $PorQueNoShaders) {
        Info "Shaders: en este servidor no se pueden ($PorQueNoShaders)."
    }
    if ($Todo -and $HayExtras) {
        if ($nuevo.Extras -eq $false) {
            Info 'Antes se cayó el juego con los extras que agrega este launcher (Distant Horizons) y lo saqué. Cuando el launcher tenga una versión nueva, lo vuelve a poner solo.'
        }
        if ($nuevo.Extras -ne $false) {
            Info 'Distant Horizons: dibuja el paisaje MUY lejos, más allá de la distancia normal. Viene instalado pero APAGADO porque le pide bastante a la PC. Lo que elijas queda guardado.'
            $nuevo.Dh = Preguntar-SiNo -Pregunta 'Querés que quede prendido?' -PorDefecto ($nuevo.Dh -eq $true)
            if ($nuevo.Dh) {
                $porDefecto = if ($nuevo.DhDistancia) { [int]$nuevo.DhDistancia } else { 128 }
                $nuevo.DhDistancia = Preguntar-Numero -Pregunta "Hasta cuántos chunks de distancia? (32 a 1024, ENTER = $porDefecto)" -Minimo 32 -Maximo 1024 -PorDefecto $porDefecto
            }
            Write-Host ''
        }
    }
    $nuevo
}

function Preguntar-Numero {
    param(
        [Parameter(Mandatory = $true)][string]$Pregunta,
        [Parameter(Mandatory = $true)][int]$Minimo,
        [Parameter(Mandatory = $true)][int]$Maximo,
        [Parameter(Mandatory = $true)][int]$PorDefecto
    )
    while ($true) {
        $r = ((Leer-Linea $Pregunta)).Trim()
        if (-not $r) { return $PorDefecto }
        $n = 0
        if ([int]::TryParse($r, [ref]$n) -and $n -ge $Minimo -and $n -le $Maximo) { return $n }
        Advertencia "Escribí un número entre $Minimo y $Maximo (o ENTER para $PorDefecto)."
    }
}

function Get-ModsDelManifiesto {
    <#  Los mods que de verdad se instalan (los que entrega el FTP; si el
        servidor.json no trae "entrega", la lista "mods"), como @{ Archivo;
        Sha1; Proyecto; Version }. Proyecto y Version son los de Modrinth,
        sacados del enlace de descarga de la lista "mods" ('' si no vino de
        ahi). OJO: la lista "mods" del dueno puede traer uno que el FTP no
        entrega (paso el 30/09/2026 con Iris 1.8.12): ese no cuenta. #>
    param([Parameter(Mandatory = $true)]$Manifiesto)
    $porNombre = [ordered]@{}
    $lista = @()
    $entregados = @()
    if ($Manifiesto.PSObject.Properties['mods'] -and $Manifiesto.mods) { $lista = @($Manifiesto.mods) }
    if ($Manifiesto.PSObject.Properties['entrega'] -and $Manifiesto.entrega -and $Manifiesto.entrega.PSObject.Properties['archivos']) { $entregados = @($Manifiesto.entrega.archivos | Where-Object { $_ }) }
    # Primero los que se instalan; despues la lista solo completa datos.
    $fuentes = if ($entregados.Count) { $entregados + $lista } else { $lista }
    $soloCompletar = $entregados.Count -gt 0
    $n = 0
    foreach ($m in $fuentes) {
        $n++
        $esDeLista = $soloCompletar -and $n -gt $entregados.Count
        if (-not $m) { continue }
        $archivo = ''; $sha = ''; $url = ''
        if ($m -is [string]) {
            $archivo = $m
        } else {
            if ($m.PSObject.Properties['archivo']) { $archivo = [string]$m.archivo }
            if ($m.PSObject.Properties['sha1']) { $sha = [string]$m.sha1 }
            if ($m.PSObject.Properties['url']) { $url = [string]$m.url }
        }
        if (-not $archivo) { continue }
        $archivo = Split-Path -Leaf $archivo
        $clave = $archivo.ToLower()
        if (-not $porNombre.Contains($clave)) {
            if ($esDeLista) { continue }
            $porNombre[$clave] = @{ Archivo = $archivo; Sha1 = ''; Proyecto = ''; Version = '' }
        }
        $x = $porNombre[$clave]
        if ($sha -and -not $x.Sha1) { $x.Sha1 = $sha.ToLower() }
        if ($url -match '^https://cdn\.modrinth\.com/data/([A-Za-z0-9]+)/versions/([A-Za-z0-9]+)/') { $x.Proyecto = $Matches[1]; $x.Version = $Matches[2] }
    }
    @($porNombre.Values)
}

function Get-ContextoShaders {
    <#  Si en este pack se pueden poner shaders y que hace falta para eso:
        @{ Posible; IrisEnPack; Sodium (el mod del pack, o $null); Cargador;
           Minecraft; Clave; Motivo (por que no, en criollo) }.
        Clave dice "para que pack" se eligieron los mods que agrega el
        launcher: si cambia, se eligen de nuevo. #>
    param([Parameter(Mandatory = $true)]$Manifiesto)
    $ctx = @{ Posible = $false; IrisEnPack = $false; Sodium = $null; Cargador = ''; Minecraft = [string]$Manifiesto.minecraft; Clave = ''; Motivo = '' }
    if (Es-SinCargador -Manifiesto $Manifiesto) { $ctx.Motivo = 'es sin mods, y los shaders necesitan un mod'; return $ctx }
    $ctx.Cargador = ([string]$Manifiesto.cargador).Trim().ToLower()
    $choca = ''
    foreach ($m in (Get-ModsDelManifiesto -Manifiesto $Manifiesto)) {
        $n = $m.Archivo.ToLower()
        if ($m.Proyecto -eq $ProyectoIris -or $m.Proyecto -eq $ProyectoOculus -or $n -match '^(iris|oculus)[-_+]') { $ctx.IrisEnPack = $true }
        elseif ($m.Proyecto -eq $ProyectoSodium -or $n -match '^sodium-(neoforge-|fabric-|forge-|mc|\d)') { $ctx.Sodium = $m }
        elseif ($m.Proyecto -eq $ProyectoEmbeddium -or $n -match '^(embeddium|rubidium|optifine|optifabric|preview_optifine|canvas)[-_+.]') { $choca = $m.Archivo }
    }
    if ($ctx.IrisEnPack) { $ctx.Posible = $true; $ctx.Clave = 'del-pack'; return $ctx }
    if ($choca) { $ctx.Motivo = "el pack trae $choca, que no se lleva con el mod de shaders"; return $ctx }
    if (@('neoforge', 'fabric', 'quilt') -notcontains $ctx.Cargador) { $ctx.Motivo = "el mod de shaders (Iris) no existe para $($Manifiesto.cargadorNombre)"; return $ctx }
    $ctx.Posible = $true
    $sodiumClave = 'sin-sodium'
    if ($ctx.Sodium) { $sodiumClave = if ($ctx.Sodium.Sha1) { $ctx.Sodium.Sha1 } else { $ctx.Sodium.Archivo } }
    $ctx.Clave = "$($ctx.Minecraft)|$($ctx.Cargador)|$sodiumClave".ToLower()
    $ctx
}

function Get-FiltroModrinth {
    param([Parameter(Mandatory = $true)][string[]]$Cargadores, [string]$Minecraft = '')
    $q = '?loaders=' + [System.Uri]::EscapeDataString((ConvertTo-Json -InputObject @($Cargadores) -Compress))
    if ($Minecraft) { $q += '&game_versions=' + [System.Uri]::EscapeDataString((ConvertTo-Json -InputObject @($Minecraft) -Compress)) }
    $q
}

function Elegir-VersionModrinth {
    <#  La version mas nueva de la lista (con -PreferirEstable, la estable
        mas nueva si hay alguna). $null si no hay ninguna. #>
    param([AllowEmptyCollection()][object[]]$Versiones, [switch]$PreferirEstable)
    $orden = @($Versiones | Where-Object { $_ } | Sort-Object -Property { [string]$_.date_published } -Descending)
    if ($PreferirEstable) {
        $estables = @($orden | Where-Object { [string]$_.version_type -eq 'release' })
        if ($estables.Count) { return $estables[0] }
    }
    if ($orden.Count) { return $orden[0] }
    $null
}

function Get-ArchivoDeVersion {
    <#  El archivo principal (.jar o .zip) de una version de Modrinth, solo si
        se baja de cdn.modrinth.com y tiene un nombre normal:
        { archivo; sha1; tamano; url }, o $null. #>
    param([Parameter(Mandatory = $true)]$Version, [Parameter(Mandatory = $true)][string]$Extension)
    $archivos = @($Version.files | Where-Object { $_ -and ([string]$_.filename).ToLower().EndsWith(".$Extension") })
    $f = @($archivos | Where-Object { $_.primary }) | Select-Object -First 1
    if (-not $f) { $f = $archivos | Select-Object -First 1 }
    if (-not $f) { return $null }
    $nombre = [string]$f.filename
    if ($nombre -notmatch '^[^\\/:*?"<>|]+$' -or [string]$f.url -notmatch '^https://cdn\.modrinth\.com/') { return $null }
    if (-not $f.PSObject.Properties['hashes'] -or -not $f.hashes -or -not $f.hashes.PSObject.Properties['sha1']) { return $null }
    [pscustomobject]@{ archivo = $nombre; sha1 = ([string]$f.hashes.sha1).ToLower(); tamano = [long]$f.size; url = [string]$f.url }
}

function Elegir-ModsShaders {
    <#  Que mods hay que agregar para tener shaders en este pack: Iris, y
        tambien Sodium si el pack no lo trae (Iris no anda sin el). Devuelve
        la lista de { archivo; sha1; tamano; url }. Tira error si no hay. #>
    param([Parameter(Mandatory = $true)]$Contexto)
    $api = 'https://api.modrinth.com/v2'
    $filtro = Get-FiltroModrinth -Cargadores @($Contexto.Cargador) -Minecraft $Contexto.Minecraft
    $versionesIris = @(Invoke-ApiJson -Url "$api/project/$ProyectoIris/version$filtro" | Where-Object { $_ } | Sort-Object -Property { [string]$_.date_published } -Descending)

    $sodiumVersion = ''
    if ($Contexto.Sodium) {
        $sodiumVersion = [string]$Contexto.Sodium.Version
        if (-not $sodiumVersion -and $Contexto.Sodium.Sha1) {
            try { $sodiumVersion = [string](Invoke-ApiJson -Url "$api/version_file/$($Contexto.Sodium.Sha1)?algorithm=sha1").id } catch { }
        }
    }
    # Cada Iris pide (o no) una version exacta de Sodium, y con otra revienta
    # al entrar al mundo (paso el 30/09/2026: Iris 1.8.12, hecho para Sodium
    # 0.6, contra el Sodium 0.8.13 del pack). Primero se busca uno hecho
    # justo para el Sodium del pack; si no hay, el mas nuevo que no pida otro.
    $elegida = $null
    $sodiumPedido = ''
    foreach ($pasada in 1, 2) {
        foreach ($v in $versionesIris) {
            $sirve = $true
            $pide = ''
            foreach ($d in @($v.dependencies)) {
                if (-not $d -or [string]$d.dependency_type -ne 'required') { continue }
                $verDep = if ($d.PSObject.Properties['version_id'] -and $d.version_id) { [string]$d.version_id } else { '' }
                if ([string]$d.project_id -eq $ProyectoSodium) {
                    $pide = $verDep
                    if ($verDep -and $sodiumVersion -and $verDep -ne $sodiumVersion) { $sirve = $false }
                } else {
                    # Pide otro mod mas, que no se agregar solo.
                    $sirve = $false
                }
            }
            if (-not $sirve) { continue }
            if ($pasada -eq 1 -and -not ($sodiumVersion -and $pide -eq $sodiumVersion)) { continue }
            $elegida = $v
            $sodiumPedido = $pide
            break
        }
        if ($elegida) { break }
    }
    if (-not $elegida) { throw "no encontré una versión de Iris para Minecraft $($Contexto.Minecraft) con $($Contexto.Cargador)" }
    $iris = Get-ArchivoDeVersion -Version $elegida -Extension 'jar'
    if (-not $iris) { throw 'la versión de Iris de Modrinth no trae un .jar normal' }
    $mods = @($iris)
    if (-not $Contexto.Sodium) {
        if ($sodiumPedido) { $versionSodium = Invoke-ApiJson -Url "$api/version/$sodiumPedido" }
        else { $versionSodium = Elegir-VersionModrinth -Versiones @(Invoke-ApiJson -Url "$api/project/$ProyectoSodium/version$filtro") -PreferirEstable }
        if (-not $versionSodium) { throw "no encontré Sodium para Minecraft $($Contexto.Minecraft) (Iris lo necesita)" }
        $sodium = Get-ArchivoDeVersion -Version $versionSodium -Extension 'jar'
        if (-not $sodium) { throw 'la versión de Sodium de Modrinth no trae un .jar normal' }
        $mods += $sodium
    }
    Escribir-Log "Mods para los shaders: $(@($mods | ForEach-Object { $_.archivo }) -join ', ')"
    $mods
}

function Bajar-ArchivosVerificados {
    <#  Baja varios archivos de cdn.modrinth.com (verificados por sha1) y
        recien cuando estan TODOS bien los pone en su lugar: un Iris sin su
        Sodium en la carpeta de mods no deja ni abrir el juego. Los que ya
        estan (mismo sha1) no se bajan de nuevo. #>
    param(
        [AllowEmptyCollection()][object[]]$Archivos,
        [Parameter(Mandatory = $true)][string]$Carpeta,
        [Parameter(Mandatory = $true)][string]$CarpetaTemporal
    )
    $listos = @()
    foreach ($x in @($Archivos)) {
        if (-not $x -or -not [string]$x.archivo) { continue }
        $nombre = Split-Path -Leaf ([string]$x.archivo)
        $final = Join-Path $Carpeta $nombre
        if ((Test-Path -LiteralPath $final) -and (Get-HashDeArchivo -Ruta $final) -eq ([string]$x.sha1).ToLower()) { continue }
        if ([string]$x.url -notmatch '^https://cdn\.modrinth\.com/') { throw "no tengo de dónde bajar $nombre" }
        $temporal = Join-Path $CarpetaTemporal $nombre
        Get-ArchivoHttp -Url ([string]$x.url) -Destino $temporal -Hash ([string]$x.sha1) -Tamano ([long]$x.tamano)
        $listos += @{ Temporal = $temporal; Final = $final }
    }
    if ($listos.Count -and -not (Test-Path -LiteralPath $Carpeta)) { New-Item -ItemType Directory -Path $Carpeta -Force | Out-Null }
    foreach ($l in $listos) { Move-Item -LiteralPath $l.Temporal -Destination $l.Final -Force }
}

function Sacar-ModsShadersPropios {
    <#  Saca de la carpeta de mods los que puso el launcher para los shaders:
        solo si siguen siendo ESE archivo, y nunca uno que este en el pack. #>
    param(
        [AllowEmptyCollection()][object[]]$Mods,
        [Parameter(Mandatory = $true)][string]$CarpetaMods,
        [Parameter(Mandatory = $true)]$Manifiesto
    )
    $delPack = @{}
    foreach ($m in (Get-ModsDelManifiesto -Manifiesto $Manifiesto)) { $delPack[$m.Archivo.ToLower()] = $true }
    foreach ($x in @($Mods)) {
        if (-not $x -or -not [string]$x.archivo) { continue }
        $nombre = Split-Path -Leaf ([string]$x.archivo)
        if ($delPack.ContainsKey($nombre.ToLower())) { continue }
        $ruta = Join-Path $CarpetaMods $nombre
        if ((Test-Path -LiteralPath $ruta) -and (Get-HashDeArchivo -Ruta $ruta) -eq ([string]$x.sha1).ToLower()) {
            Remove-Item -LiteralPath $ruta -Force -ErrorAction SilentlyContinue
        }
    }
}

function Conseguir-PackShaders {
    <#  Deja en shaderpacks\ un pack de shaders de Modrinth (verificado):
        prueba los de -Slugs en orden. Devuelve el nombre del .zip. #>
    param(
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [Parameter(Mandatory = $true)][string[]]$Slugs,
        [string]$Minecraft = ''
    )
    $ultimoError = ''
    foreach ($slug in $Slugs) {
        try {
            $base = "https://api.modrinth.com/v2/project/$slug/version"
            $versiones = @(Invoke-ApiJson -Url ($base + (Get-FiltroModrinth -Cargadores @('iris') -Minecraft $Minecraft)))
            # Un pack de shaders casi nunca depende de la version exacta del
            # juego: si no la anoto para esta, sirve el mas nuevo.
            if ($versiones.Count -eq 0) { $versiones = @(Invoke-ApiJson -Url ($base + (Get-FiltroModrinth -Cargadores @('iris')))) }
            $v = Elegir-VersionModrinth -Versiones $versiones -PreferirEstable
            if (-not $v) { $ultimoError = "$slug no tiene versiones para Iris"; continue }
            $zip = Get-ArchivoDeVersion -Version $v -Extension 'zip'
            if (-not $zip) { $ultimoError = "$slug no trae un .zip normal"; continue }
            Info "Bajando los shaders ($($zip.archivo), $([math]::Round($zip.tamano / 1MB, 1)) MB)..."
            Bajar-ArchivosVerificados -Archivos @($zip) -Carpeta (Join-Path $CarpetaJuego 'shaderpacks') -CarpetaTemporal (Join-Path $CarpetaJuego 'launcher-descargas')
            return $zip.archivo
        } catch {
            $ultimoError = $_.Exception.Message
            Escribir-Log "No pude bajar el pack de shaders ${slug}: $ultimoError"
        }
    }
    throw "no pude bajar el pack de shaders: $ultimoError"
}

function Escapar-ValorPropiedad {
    <#  Un valor como lo escribe Java en un .properties (asi lo lee Iris). #>
    param([string]$Texto)
    $sb = New-Object System.Text.StringBuilder
    for ($i = 0; $i -lt $Texto.Length; $i++) {
        $c = $Texto[$i]
        if ($c -eq '\') { [void]$sb.Append('\\') }
        elseif ('=:#!'.IndexOf($c) -ge 0) { [void]$sb.Append('\').Append($c) }
        elseif ($c -eq ' ' -and $i -eq 0) { [void]$sb.Append('\ ') }
        elseif ([int]$c -lt 32 -or [int]$c -gt 126) { [void]$sb.Append(('\u{0:X4}' -f [int]$c)) }
        else { [void]$sb.Append($c) }
    }
    $sb.ToString()
}

function Abrir-DocGraficos {
    <#  Un archivo de configuracion del juego, para leer y cambiar valores
        sueltos sin tocar el resto. Tipos: 'opciones' (options.txt,
        clave:valor), 'propiedades' (clave=valor, el de Iris), 'toml' (por
        secciones, el de Distant Horizons) y 'json'. $null si no existe; con
        -Nuevo, uno vacio para crearlo. #>
    param(
        [Parameter(Mandatory = $true)][string]$Ruta,
        [Parameter(Mandatory = $true)][ValidateSet('opciones', 'propiedades', 'toml', 'json')][string]$Tipo,
        [switch]$Nuevo
    )
    $doc = @{ Ruta = $Ruta; Tipo = $Tipo; Fin = "`r`n"; Cambio = $false; Lineas = (New-Object System.Collections.Generic.List[string]); Json = $null }
    if ($Nuevo) {
        $doc.Cambio = $true
        if ($Tipo -eq 'json') { $doc.Json = [pscustomobject]@{} }
        return $doc
    }
    if (-not (Test-Path -LiteralPath $Ruta)) { return $null }
    $texto = [System.IO.File]::ReadAllText($Ruta, (New-Object System.Text.UTF8Encoding($false)))
    if (-not $texto.Contains("`r`n")) { $doc.Fin = "`n" }
    if ($Tipo -eq 'json') {
        $doc.Json = $texto | ConvertFrom-Json
        if ($doc.Json -isnot [System.Management.Automation.PSCustomObject]) { throw "$(Split-Path -Leaf $Ruta) no tiene el formato esperado" }
    } else {
        foreach ($l in ($texto -split "\r?\n")) { $doc.Lineas.Add($l) }
        if ($doc.Lineas.Count -and $doc.Lineas[$doc.Lineas.Count - 1] -eq '') { $doc.Lineas.RemoveAt($doc.Lineas.Count - 1) }
    }
    $doc
}

function Buscar-ClaveDoc {
    <#  En que linea esta esa clave (-1 si no esta). En los .toml va con su
        seccion: 'client.advanced.debugging.rendererMode'. #>
    param([Parameter(Mandatory = $true)]$Doc, [Parameter(Mandatory = $true)][string]$Clave)
    $seccionBuscada = ''
    $nombre = $Clave
    if ($Doc.Tipo -eq 'toml' -and $Clave.Contains('.')) {
        $corte = $Clave.LastIndexOf('.')
        $seccionBuscada = $Clave.Substring(0, $corte)
        $nombre = $Clave.Substring($corte + 1)
    }
    $seccion = ''
    for ($i = 0; $i -lt $Doc.Lineas.Count; $i++) {
        $l = $Doc.Lineas[$i]
        if ($Doc.Tipo -eq 'opciones') {
            if ($l.StartsWith("${nombre}:", [System.StringComparison]::Ordinal)) { return $i }
        } elseif ($Doc.Tipo -eq 'propiedades') {
            if ($l -match '^\s*([^#!=:\s]+)\s*[=:]' -and $Matches[1] -ceq $nombre) { return $i }
        } elseif ($l -match '^\s*\[\s*([^\[\]]+?)\s*\]\s*$') {
            $seccion = $Matches[1]
        } elseif ($seccion -ceq $seccionBuscada -and $l -match '^\s*([A-Za-z0-9_-]+)\s*=' -and $Matches[1] -ceq $nombre) {
            return $i
        }
    }
    -1
}

function Get-ValorDoc {
    <#  El valor tal cual esta escrito en el archivo (en un json, como texto
        json: '"FAST"', 'false'), o $null si la clave no esta. #>
    param([Parameter(Mandatory = $true)]$Doc, [Parameter(Mandatory = $true)][string]$Clave)
    if ($Doc.Tipo -eq 'json') {
        $obj = $Doc.Json
        foreach ($parte in $Clave.Split('.')) {
            if ($obj -isnot [System.Management.Automation.PSCustomObject] -or -not $obj.PSObject.Properties[$parte]) { return $null }
            $obj = $obj.$parte
        }
        return (ConvertTo-Json -InputObject $obj -Compress)
    }
    $i = Buscar-ClaveDoc -Doc $Doc -Clave $Clave
    if ($i -lt 0) { return $null }
    $l = $Doc.Lineas[$i]
    if ($Doc.Tipo -eq 'opciones') { return $l.Substring($l.IndexOf(':') + 1) }
    ($l -replace '^[^=:]*[=:]\s*', '').TrimEnd()
}

function Set-ValorDoc {
    <#  Pone ese valor (escrito tal cual va en el archivo); $null saca la
        clave. Devuelve $false si no se pudo: en los .toml y .json solo se
        cambian claves que ya estan. #>
    param([Parameter(Mandatory = $true)]$Doc, [Parameter(Mandatory = $true)][string]$Clave, $Valor)
    if ($Doc.Tipo -eq 'json') {
        $partes = $Clave.Split('.')
        $obj = $Doc.Json
        for ($i = 0; $i -lt $partes.Count - 1; $i++) {
            if ($obj -isnot [System.Management.Automation.PSCustomObject] -or -not $obj.PSObject.Properties[$partes[$i]]) { return $false }
            $obj = $obj.($partes[$i])
        }
        if ($obj -isnot [System.Management.Automation.PSCustomObject]) { return $false }
        $ultima = $partes[$partes.Count - 1]
        $prop = $obj.PSObject.Properties[$ultima]
        if ($null -eq $Valor) {
            if ($prop) { $obj.PSObject.Properties.Remove($ultima); $Doc.Cambio = $true }
            return $true
        }
        if (-not $prop) { return $false }
        $prop.Value = ([string]$Valor | ConvertFrom-Json)
        $Doc.Cambio = $true
        return $true
    }
    $i = Buscar-ClaveDoc -Doc $Doc -Clave $Clave
    if ($null -eq $Valor) {
        if ($Doc.Tipo -eq 'toml') { return $false }
        if ($i -ge 0) { $Doc.Lineas.RemoveAt($i); $Doc.Cambio = $true }
        return $true
    }
    if ($Doc.Tipo -eq 'opciones') { $linea = "${Clave}:$Valor" }
    elseif ($Doc.Tipo -eq 'propiedades') { $linea = "$Clave=$Valor" }
    elseif ($i -ge 0) { $linea = [regex]::Match($Doc.Lineas[$i], '^\s*').Value + $Clave.Substring($Clave.LastIndexOf('.') + 1) + " = $Valor" }
    else { return $false }
    if ($i -lt 0) {
        $Doc.Lineas.Add($linea)
        $Doc.Cambio = $true
    } elseif ($Doc.Lineas[$i] -cne $linea) {
        $Doc.Lineas[$i] = $linea
        $Doc.Cambio = $true
    }
    $true
}

function Guardar-DocGraficos {
    param([Parameter(Mandatory = $true)]$Doc)
    if (-not $Doc.Cambio) { return }
    $carpeta = Split-Path -Parent $Doc.Ruta
    if ($carpeta -and -not (Test-Path -LiteralPath $carpeta)) { New-Item -ItemType Directory -Path $carpeta -Force | Out-Null }
    $texto = if ($Doc.Tipo -eq 'json') { $Doc.Json | ConvertTo-Json -Depth 20 } else { ($Doc.Lineas -join $Doc.Fin) + $Doc.Fin }
    # Sin BOM: Minecraft leeria la primera clave de options.txt como otra
    # distinta, y Gson (Sodium) no entiende un json que empiece asi.
    [System.IO.File]::WriteAllText($Doc.Ruta, $texto, (New-Object System.Text.UTF8Encoding($false)))
    $Doc.Cambio = $false
}

function Get-VersionDatosMinecraft {
    <#  El numero interno de datos de esta version del juego (3955 en la
        1.21.1). Va como "version" en un options.txt nuevo: sin eso, el juego
        cree que el archivo es de una version viejisima y lo "actualiza". Sale
        del version.json de adentro del .jar; 0 si no se puede. #>
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego, [Parameter(Mandatory = $true)][string]$Minecraft)
    $jar = Join-Path $CarpetaJuego "versions\$Minecraft\$Minecraft.jar"
    if (-not (Test-Path -LiteralPath $jar)) { return 0 }
    $zip = $null
    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [System.IO.Compression.ZipFile]::OpenRead($jar)
        $entrada = $zip.GetEntry('version.json')
        if (-not $entrada) { return 0 }
        $lector = New-Object System.IO.StreamReader($entrada.Open(), [System.Text.Encoding]::UTF8)
        try { $datos = $lector.ReadToEnd() | ConvertFrom-Json } finally { $lector.Dispose() }
        if ($datos.PSObject.Properties['world_version']) { return [int]$datos.world_version }
    } catch {
        Escribir-Log "No pude leer la version de datos del juego: $($_.Exception.Message)"
    } finally {
        if ($zip) { $zip.Dispose() }
    }
    0
}

function Leer-MarcaGraficos {
    <#  Lo que el launcher ya cambio en esta carpeta del juego (ver arriba). #>
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego)
    $marca = @{ rendimiento = $false; pendientes = @(); originales = @(); shaders = $false; shaderPack = ''; shaderPedido = ''; modsShaders = @(); clave = ''
                shadersExtra = @(); modsExtra = @(); extrasClave = ''; dhEstado = ''; ajusteFps = $false }
    $ruta = Join-Path $CarpetaJuego 'launcher-graficos.json'
    if (-not (Test-Path -LiteralPath $ruta)) { return $marca }
    try {
        $j = Get-Content -LiteralPath $ruta -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($k in @($marca.Keys)) {
            if (-not $j.PSObject.Properties[$k] -or $null -eq $j.$k) { continue }
            if ($marca[$k] -is [array]) { $marca[$k] = @($j.$k | Where-Object { $null -ne $_ }) }
            elseif ($marca[$k] -is [bool]) { $marca[$k] = [bool]$j.$k }
            else { $marca[$k] = [string]$j.$k }
        }
    } catch {
        Escribir-Log "launcher-graficos.json esta roto, lo empiezo de cero: $($_.Exception.Message)"
    }
    $marca
}

function Guardar-MarcaGraficos {
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego, [Parameter(Mandatory = $true)]$Marca)
    $obj = [ordered]@{ formato = 1 }
    foreach ($k in 'rendimiento', 'pendientes', 'originales', 'shaders', 'shaderPack', 'shaderPedido', 'modsShaders', 'clave', 'shadersExtra', 'modsExtra', 'extrasClave', 'dhEstado', 'ajusteFps') { $obj[$k] = $Marca[$k] }
    [System.IO.File]::WriteAllText((Join-Path $CarpetaJuego 'launcher-graficos.json'), ([pscustomobject]$obj | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
}

function Aplicar-Rendimiento {
    <#  Pone (o saca) la configuracion "100% rendimiento". Lo que habia antes
        queda anotado en la marca; al sacarla se vuelve a eso, salvo lo que
        el amigo haya cambiado despues adentro del juego. #>
    param(
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [Parameter(Mandatory = $true)][string]$Minecraft,
        [Parameter(Mandatory = $true)]$Marca,
        [bool]$Quiere,
        [switch]$Forzar
    )
    if ($Quiere) {
        $primeraVez = $Forzar -or -not $Marca.rendimiento
        $aRevisar = @(if ($primeraVez) { $GraficosRendimiento | ForEach-Object { $_.Archivo } } else { $Marca.pendientes })
        # Desde el 08/10/2026 el modo rendimiento limita a 60 fps (antes 260):
        # a quien ya lo tenia puesto se le cambia una sola vez, y solo si sigue
        # en el valor viejo (si lo toco el, queda lo suyo).
        if (-not $primeraVez -and -not $Marca.ajusteFps) {
            try {
                $docFps = Abrir-DocGraficos -Ruta (Join-Path $CarpetaJuego 'options.txt') -Tipo 'opciones'
                if ($docFps) {
                    if ((Get-ValorDoc -Doc $docFps -Clave 'maxFps') -ceq '260') {
                        [void](Set-ValorDoc -Doc $docFps -Clave 'maxFps' -Valor '60')
                        Guardar-DocGraficos -Doc $docFps
                    }
                    $Marca.ajusteFps = $true
                }
            } catch { Escribir-Log "No pude pasar maxFps a 60: $($_.Exception.Message)" }
        }
        if ($aRevisar.Count -eq 0) { return }
        $originales = New-Object System.Collections.Generic.List[object]
        foreach ($o in @($Marca.originales)) { $originales.Add($o) }
        $pendientes = @()
        $hechos = 0
        foreach ($def in $GraficosRendimiento) {
            if ($aRevisar -notcontains $def.Archivo) { continue }
            $ruta = Join-Path $CarpetaJuego $def.Archivo
            try {
                $doc = Abrir-DocGraficos -Ruta $ruta -Tipo $def.Tipo
                if (-not $doc -and $def.Tipo -eq 'opciones') {
                    # Primera vez: el juego todavia no armo su options.txt.
                    $versionDatos = Get-VersionDatosMinecraft -CarpetaJuego $CarpetaJuego -Minecraft $Minecraft
                    if ($versionDatos -gt 0) {
                        $doc = Abrir-DocGraficos -Ruta $ruta -Tipo 'opciones' -Nuevo
                        [void](Set-ValorDoc -Doc $doc -Clave 'version' -Valor ([string]$versionDatos))
                    }
                }
                # Los de los mods los crea cada mod la primera vez que abre el
                # juego: quedan para la proxima.
                if (-not $doc) { $pendientes += $def.Archivo; continue }
                foreach ($clave in @($def.Valores.Keys)) {
                    $antes = Get-ValorDoc -Doc $doc -Clave $clave
                    if ($null -eq $antes -and $def.Tipo -ne 'opciones') { continue }
                    if (-not @($originales | Where-Object { $_.archivo -eq $def.Archivo -and $_.clave -eq $clave }).Count) {
                        $originales.Add([pscustomobject]@{ archivo = $def.Archivo; clave = $clave; valor = $antes })
                    }
                    [void](Set-ValorDoc -Doc $doc -Clave $clave -Valor $def.Valores[$clave])
                }
                Guardar-DocGraficos -Doc $doc
                $hechos++
            } catch {
                Escribir-Log "No pude poner rendimiento en $($def.Archivo): $($_.Exception.Message)"
                $pendientes += $def.Archivo
            }
        }
        $Marca.originales = $originales.ToArray()
        $Marca.pendientes = $pendientes
        $Marca.rendimiento = $true
        if ($primeraVez) { $Marca.ajusteFps = $true }
        if ($primeraVez -and $hechos) { Ok 'Puse la configuración para rendimiento (todo al mínimo).' }
        return
    }

    if (-not $Marca.rendimiento) { return }
    $docs = @{}
    foreach ($o in @($Marca.originales)) {
        $def = @($GraficosRendimiento | Where-Object { $_.Archivo -eq [string]$o.archivo }) | Select-Object -First 1
        $clave = [string]$o.clave
        if (-not $def -or -not $def.Valores.Contains($clave)) { continue }
        try {
            if (-not $docs.ContainsKey($def.Archivo)) { $docs[$def.Archivo] = Abrir-DocGraficos -Ruta (Join-Path $CarpetaJuego $def.Archivo) -Tipo $def.Tipo }
            $doc = $docs[$def.Archivo]
            if (-not $doc) { continue }
            # Si el amigo la cambio despues adentro del juego, queda la suya.
            if ((Get-ValorDoc -Doc $doc -Clave $clave) -cne $def.Valores[$clave]) { continue }
            [void](Set-ValorDoc -Doc $doc -Clave $clave -Valor $o.valor)
        } catch {
            Escribir-Log "No pude volver $clave en $($def.Archivo): $($_.Exception.Message)"
        }
    }
    foreach ($doc in @($docs.Values)) {
        if (-not $doc) { continue }
        try { Guardar-DocGraficos -Doc $doc } catch { Escribir-Log "No pude guardar $($doc.Ruta): $($_.Exception.Message)" }
    }
    $Marca.rendimiento = $false
    $Marca.pendientes = @()
    $Marca.originales = @()
    Ok 'Volví los gráficos a cómo los tenías antes de la configuración para rendimiento.'
}

function Aplicar-Shaders {
    <#  Prende (o apaga) los shaders. Si el pack no trae Iris, lo agrega solo
        en esta PC (con Sodium si hace falta): el servidor no lo necesita.
        Con -Liviano (eligio tambien rendimiento) usa un pack de shaders
        liviano. #>
    param(
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [Parameter(Mandatory = $true)]$Manifiesto,
        [Parameter(Mandatory = $true)]$Marca,
        [bool]$Quiere,
        [bool]$Liviano,
        [switch]$Forzar
    )
    $ctx = Get-ContextoShaders -Manifiesto $Manifiesto
    $carpetaMods = Join-Path $CarpetaJuego 'mods'
    $prender = $Quiere -and $ctx.Posible
    # Los mods que puso el launcher y ya no corresponden (no quiere mas
    # shaders, el dueno agrego Iris al pack, o cambio el pack): afuera.
    if (@($Marca.modsShaders).Count -and -not ($prender -and -not $ctx.IrisEnPack -and $Marca.clave -eq $ctx.Clave)) {
        Sacar-ModsShadersPropios -Mods $Marca.modsShaders -CarpetaMods $carpetaMods -Manifiesto $Manifiesto
        $Marca.modsShaders = @()
        $Marca.clave = ''
    }
    $rutaIris = Join-Path $CarpetaJuego 'config\iris.properties'
    if (-not $prender) {
        if ($Marca.shaders) {
            $doc = Abrir-DocGraficos -Ruta $rutaIris -Tipo 'propiedades'
            if ($doc) {
                [void](Set-ValorDoc -Doc $doc -Clave 'enableShaders' -Valor 'false')
                Guardar-DocGraficos -Doc $doc
            }
            $Marca.shaders = $false
            if ($Quiere) { Advertencia "Apagué los shaders: con el pack de ahora no se pueden ($($ctx.Motivo))." }
            else { Ok 'Shaders apagados.' }
        }
        return
    }

    if (-not $ctx.IrisEnPack) {
        if (-not @($Marca.modsShaders).Count) {
            Info 'Este pack no trae el mod de shaders (Iris): lo agrego solo en esta PC (el servidor no lo necesita).'
            $Marca.modsShaders = @(Elegir-ModsShaders -Contexto $ctx)
            $Marca.clave = $ctx.Clave
        }
        try {
            Bajar-ArchivosVerificados -Archivos $Marca.modsShaders -Carpeta $carpetaMods -CarpetaTemporal (Join-Path $CarpetaJuego 'launcher-descargas')
        } catch {
            # Mejor sin shaders que sin juego: un Iris sin su Sodium no abre.
            Sacar-ModsShadersPropios -Mods $Marca.modsShaders -CarpetaMods $carpetaMods -Manifiesto $Manifiesto
            throw
        }
    }

    $pedido = if ($Liviano) { $ShaderLiviano } else { $ShaderLindo }
    $cambioPack = $false
    $rutaPack = if ($Marca.shaderPack) { Join-Path $CarpetaJuego "shaderpacks\$($Marca.shaderPack)" } else { '' }
    if ($Marca.shaderPedido -ne $pedido -or -not $rutaPack -or -not (Test-Path -LiteralPath $rutaPack)) {
        $slugs = if ($Liviano) { @($ShaderLiviano, $ShaderLindo) } else { @($ShaderLindo, $ShaderLindoReserva) }
        $Marca.shaderPack = Conseguir-PackShaders -CarpetaJuego $CarpetaJuego -Slugs $slugs -Minecraft $ctx.Minecraft
        $Marca.shaderPedido = $pedido
        $cambioPack = $true
    }
    if ($cambioPack -or $Forzar -or -not $Marca.shaders) {
        $doc = Abrir-DocGraficos -Ruta $rutaIris -Tipo 'propiedades'
        if (-not $doc) { $doc = Abrir-DocGraficos -Ruta $rutaIris -Tipo 'propiedades' -Nuevo }
        [void](Set-ValorDoc -Doc $doc -Clave 'enableShaders' -Valor 'true')
        [void](Set-ValorDoc -Doc $doc -Clave 'shaderPack' -Valor (Escapar-ValorPropiedad $Marca.shaderPack))
        Guardar-DocGraficos -Doc $doc
        $Marca.shaders = $true
        Ok "Shaders listos ($($Marca.shaderPack)). Adentro del juego se cambian en Opciones > Video > Shader Packs."
    }
    Bajar-ShadersExtra -CarpetaJuego $CarpetaJuego -Marca $Marca -Liviano $Liviano -Minecraft $ctx.Minecraft -Pedido $pedido -Forzar:$Forzar
    # Treehouse: el que eligio en "Texturas y shaders" gana, si sigue en shaderpacks\.
    $cfg = Leer-ConfigCruda
    if ($cfg -and $cfg.PSObject.Properties['graficos'] -and $cfg.graficos -and $cfg.graficos.PSObject.Properties['shaderElegido']) {
        $elegido = [string]$cfg.graficos.shaderElegido
        if ($elegido -and (Test-Path -LiteralPath (Join-Path $CarpetaJuego "shaderpacks\$elegido"))) {
            $doc = Abrir-DocGraficos -Ruta $rutaIris -Tipo 'propiedades'
            if (-not $doc) { $doc = Abrir-DocGraficos -Ruta $rutaIris -Tipo 'propiedades' -Nuevo }
            [void](Set-ValorDoc -Doc $doc -Clave 'enableShaders' -Valor 'true')
            [void](Set-ValorDoc -Doc $doc -Clave 'shaderPack' -Valor (Escapar-ValorPropiedad $elegido))
            Guardar-DocGraficos -Doc $doc
        }
    }
}

function Bajar-ShadersExtra {
    <#  Los demas packs del abanico (ver $ShadersAbanico). Los que ya se
        bajaron (o que no se pudieron, para no insistir en cada arranque) se
        saltean; con -Forzar se intentan de nuevo. Nunca tira error: lo que
        falla simplemente no queda en la lista. #>
    param(
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [Parameter(Mandatory = $true)]$Marca,
        [bool]$Liviano,
        [string]$Minecraft = '',
        [string]$Pedido = '',
        [switch]$Forzar
    )
    $slugs = if ($Liviano) { $ShadersAbanicoLiviano } else { $ShadersAbanico }
    $hechos = @{}
    foreach ($s in @($Marca.shadersExtra)) {
        $partes = ([string]$s) -split '\|', 2
        if ($partes.Count -eq 2) { $hechos[$partes[0]] = $partes[1] }
    }
    $lista = New-Object System.Collections.Generic.List[string]
    $nuevos = 0
    foreach ($slug in $slugs) {
        if ($slug -eq $Pedido -and $Marca.shaderPack) { $lista.Add("$slug|$($Marca.shaderPack)"); continue }
        if ($hechos.ContainsKey($slug) -and -not $Forzar) { $lista.Add("$slug|$($hechos[$slug])"); continue }
        try {
            $zip = Conseguir-PackShaders -CarpetaJuego $CarpetaJuego -Slugs @($slug) -Minecraft $Minecraft
            $lista.Add("$slug|$zip")
            $nuevos++
        } catch {
            Escribir-Log "Shader del abanico ${slug}: $($_.Exception.Message)"
            $lista.Add("$slug|")
        }
    }
    $Marca.shadersExtra = $lista.ToArray()
    if ($nuevos) { Ok "Tenés $nuevos shaders más para probar y elegir el que te guste: adentro del juego, Opciones > Video > Shader Packs." }
}

# ==================================================== extras del launcher (Distant Horizons) ===

<#  Dos mods que el launcher agrega SOLO en esta PC si el pack no los trae
    (el servidor no los necesita; ver Aplicar-Shaders, que hace lo mismo con
    Iris):
    - Distant Horizons: paisaje lejano. Entra APAGADO (ver Aplicar-ConfigDh);
      si el amigo lo prende en 'reconfig' o adentro del juego, queda como lo
      dejo.
    Si el juego se cae, lo primero que se prueba es sacarlo (el dueno nunca
    lo probo con su pack).
    Hasta el 09/10/2026 tambien iba CustomSkinLoader (skins sin cuenta de
    Mojang). Ya no es un extra: lo trae el pack del dueno (version fija,
    la 15 rompe este pack) y las skins las reparte el servidor (ver
    Elegir-Skin y Sync-SkinsFtp). Sacar-ModsShadersPropios nunca saca un
    archivo que este en el pack. #>
$ExtrasDelLauncher = @(
    # Choca: mods del pack con los que el extra rompe el juego; si el pack trae
    # alguno, el extra no se agrega (y si ya estaba, Aplicar-Extras lo saca).
    # Chunky: DH 3.3.3 se engancha a Chunky al recibir chunks, en el cliente
    # Chunky no arranca ("Chunky is not loaded") y el servidor te echa con
    # "Network Protocol Error" (zambra, 28/11/2026).
    @{ Id = 'dh'; Proyecto = 'uCdwusMi'; Nombre = 'Distant Horizons'; Patron = '^distanthorizons[-_.]'; Choca = '^chunky[-_.]' }
)

function Reintentar-ExtrasRetirados {
    <#  Si el launcher saco los extras porque el juego se cayo, y desde
        entonces el launcher cambio de version (otras versiones de los mods,
        otros arreglos), los vuelve a poner solo: nadie tiene que andar
        probando a mano. Si se vuelven a caer, se sacan de nuevo y quedan
        sacados hasta la proxima version del launcher. #>
    param([Parameter(Mandatory = $true)]$Graficos, [string]$Enlace, [string]$Nombre)
    if (-not ($Graficos.ContainsKey('Extras') -and $Graficos['Extras'] -eq $false)) { return $Graficos }
    $cfg = Leer-ConfigCruda
    $en = if ($cfg -and $cfg.PSObject.Properties['extrasRetiradosEn']) { [string]$cfg.extrasRetiradosEn } else { '' }
    if ($en -eq [string]$script:VersionLauncher) { return $Graficos }
    Escribir-Log "Los extras estaban sacados (version del launcher: '$en'): los vuelvo a poner con la $($script:VersionLauncher)."
    $Graficos['Extras'] = $null
    Guardar-Config -Enlace $Enlace -Nombre $Nombre -Graficos $Graficos
    $Graficos
}

function Get-ClaveExtras {
    param([Parameter(Mandatory = $true)]$Manifiesto)
    ('{0}|{1}' -f [string]$Manifiesto.minecraft, ([string]$Manifiesto.cargador).Trim()).ToLower()
}

function Get-ExtrasPosibles {
    <#  Los extras que se pueden agregar a este pack: ninguno si es sin mods
        o con un cargador raro, y no los que el pack ya trae. #>
    param([Parameter(Mandatory = $true)]$Manifiesto)
    if (Es-SinCargador -Manifiesto $Manifiesto) { return @() }
    $cargador = ([string]$Manifiesto.cargador).Trim().ToLower()
    if (@('neoforge', 'fabric', 'quilt', 'forge') -notcontains $cargador) { return @() }
    $delPack = @(Get-ModsDelManifiesto -Manifiesto $Manifiesto | ForEach-Object { $_.Archivo.ToLower() })
    $posibles = @()
    foreach ($e in $ExtrasDelLauncher) {
        $yaEsta = $false
        $choca = $false
        foreach ($n in $delPack) {
            if ($n -match $e.Patron) { $yaEsta = $true }
            if ($e.ContainsKey('Choca') -and $n -match $e.Choca) { $choca = $true }
        }
        if ($choca) { Escribir-Log "$($e.Nombre): no lo agrego, choca con un mod del pack."; continue }
        if (-not $yaEsta) { $posibles += $e }
    }
    $posibles
}

function Elegir-ModsExtras {
    <#  La version de cada extra para este Minecraft y cargador: la estable
        mas nueva, sin dependencias obligatorias (no sabe agregar otras).
        Lo que no se consigue se saltea. Devuelve { archivo; sha1; tamano; url }. #>
    param([Parameter(Mandatory = $true)]$Manifiesto, [Parameter(Mandatory = $true)][object[]]$Extras)
    $api = 'https://api.modrinth.com/v2'
    $filtro = Get-FiltroModrinth -Cargadores @(([string]$Manifiesto.cargador).Trim().ToLower()) -Minecraft ([string]$Manifiesto.minecraft)
    $elegidos = @()
    foreach ($e in $Extras) {
        try {
            $todas = @(Invoke-ApiJson -Url "$api/project/$($e.Proyecto)/version$filtro")
            $v = $null
            if ($e.ContainsKey('VersionPreferida')) {
                $pref = @($todas | Where-Object { $_ -and $_.PSObject.Properties['version_number'] -and [string]$_.version_number -match $e.VersionPreferida })
                if ($pref.Count) { $v = Elegir-VersionModrinth -Versiones $pref -PreferirEstable }
            }
            if (-not $v) { $v = Elegir-VersionModrinth -Versiones $todas -PreferirEstable }
            if (-not $v) { Escribir-Log "$($e.Nombre): no hay version para este Minecraft y cargador."; continue }
            $pide = @(@($v.dependencies) | Where-Object { $_ -and [string]$_.dependency_type -eq 'required' })
            if ($pide.Count) { Escribir-Log "$($e.Nombre): esa version pide otros mods, no la agrego."; continue }
            $archivo = Get-ArchivoDeVersion -Version $v -Extension 'jar'
            if (-not $archivo) { Escribir-Log "$($e.Nombre): la version de Modrinth no trae un .jar normal."; continue }
            $elegidos += $archivo
        } catch {
            Escribir-Log "$($e.Nombre): no pude consultar Modrinth: $($_.Exception.Message)"
        }
    }
    $elegidos
}

function Aplicar-Extras {
    <#  Deja en mods\ los extras que corresponden (o los saca, con
        -Quiere $false o si el pack ya los trae / cambio de version del
        juego). Lo elegido queda en la marca: sin internet, lo que ya esta
        bajado sigue andando. #>
    param(
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [Parameter(Mandatory = $true)]$Manifiesto,
        [Parameter(Mandatory = $true)]$Marca,
        [bool]$Quiere
    )
    $carpetaMods = Join-Path $CarpetaJuego 'mods'
    $posibles = @(if ($Quiere) { Get-ExtrasPosibles -Manifiesto $Manifiesto })
    $clave = Get-ClaveExtras -Manifiesto $Manifiesto
    $quedan = @()
    $sobran = @()
    foreach ($x in @($Marca.modsExtra)) {
        if (-not $x -or -not [string]$x.archivo) { continue }
        $sirve = $false
        if ($Marca.extrasClave -eq $clave) {
            foreach ($e in $posibles) {
                if (([string]$x.archivo).ToLower() -match $e.Patron) {
                    $mala = $e.ContainsKey('ArchivoMalo') -and ([string]$x.archivo) -match $e.ArchivoMalo
                    if (-not $mala) { $sirve = $true }
                }
            }
        }
        if ($sirve) { $quedan += $x } else { $sobran += $x }
    }
    if ($sobran.Count) { Sacar-ModsShadersPropios -Mods $sobran -CarpetaMods $carpetaMods -Manifiesto $Manifiesto }
    $Marca.modsExtra = $quedan
    if (-not $quedan.Count) { $Marca.extrasClave = '' }
    if (-not $posibles.Count) { return }

    $faltan = @()
    foreach ($e in $posibles) {
        $esta = $false
        foreach ($x in $quedan) { if (([string]$x.archivo).ToLower() -match $e.Patron) { $esta = $true } }
        if (-not $esta) { $faltan += $e }
    }
    if ($faltan.Count) {
        $nuevos = @(Elegir-ModsExtras -Manifiesto $Manifiesto -Extras $faltan)
        if ($nuevos.Count) {
            Info "Agrego en esta PC: $(@($faltan | ForEach-Object { $_.Nombre }) -join ' y ') (el servidor no los necesita)."
            $Marca.modsExtra = @($quedan) + $nuevos
            $Marca.extrasClave = $clave
        }
    }
    if (@($Marca.modsExtra).Count) {
        Bajar-ArchivosVerificados -Archivos @($Marca.modsExtra) -Carpeta $carpetaMods -CarpetaTemporal (Join-Path $CarpetaJuego 'launcher-descargas')
    }
}

function Aplicar-ConfigDh {
    <#  Deja Distant Horizons como eligio el amigo: apagado de entrada, o
        prendido con la distancia que dijo. Solo toca el archivo cuando lo
        elegido cambia (o con -Forzar): lo que el cambie despues adentro del
        juego no se pisa en cada arranque. DH crea su DistantHorizons.toml
        recien en la primera vez que se abre el juego: hasta entonces queda
        pendiente (ver Completar-ConfigDh). Devuelve $true si lo aplico. #>
    param(
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [Parameter(Mandatory = $true)]$Marca,
        [Parameter(Mandatory = $true)]$Elegido,
        [switch]$Forzar
    )
    $carpetaMods = Join-Path $CarpetaJuego 'mods'
    $hayDh = (Test-Path -LiteralPath $carpetaMods) -and @(Get-ChildItem -LiteralPath $carpetaMods -Filter '*.jar' -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '(?i)^distanthorizons[-_.]' }).Count -gt 0
    if (-not $hayDh) { return $false }
    $dh = if ($Elegido.ContainsKey('Dh')) { $Elegido['Dh'] -eq $true } else { $false }
    $distancia = 0
    if ($dh -and $Elegido.ContainsKey('DhDistancia') -and $Elegido['DhDistancia']) { $distancia = [int]$Elegido['DhDistancia'] }
    $estado = if ($dh) { "on:$distancia" } else { 'off' }
    if (-not $Forzar -and $Marca.dhEstado -eq $estado) { return $false }
    $doc = Abrir-DocGraficos -Ruta (Join-Path $CarpetaJuego 'config\DistantHorizons.toml') -Tipo 'toml'
    if (-not $doc) { return $false }
    $valor = if ($dh) { '"DEFAULT"' } else { '"DISABLED"' }
    $puso = Set-ValorDoc -Doc $doc -Clave 'client.advanced.debugging.rendererMode' -Valor $valor
    if ($dh -and $distancia -gt 0) { [void](Set-ValorDoc -Doc $doc -Clave 'client.advanced.graphics.quality.lodChunkRenderDistanceRadius' -Valor ([string]$distancia)) }
    if (-not $puso) { Escribir-Log 'DistantHorizons.toml no tiene la opcion rendererMode: no lo puedo prender ni apagar desde aca.' }
    Guardar-DocGraficos -Doc $doc
    $Marca.dhEstado = $estado
    if ($dh) { Ok "Distant Horizons queda prendido$(if ($distancia -gt 0) { " con $distancia chunks de distancia" })." }
    return $true
}

function Completar-ConfigDh {
    <#  Despues de cerrar el juego: si Distant Horizons recien creo su
        archivo de configuracion, se le aplica lo que el amigo eligio (que
        entre apagado). Nunca tira error. #>
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego, [Parameter(Mandatory = $true)]$Elegido)
    try {
        $marca = Leer-MarcaGraficos -CarpetaJuego $CarpetaJuego
        if (Aplicar-ConfigDh -CarpetaJuego $CarpetaJuego -Marca $marca -Elegido $Elegido) {
            Guardar-MarcaGraficos -CarpetaJuego $CarpetaJuego -Marca $marca
        }
    } catch { Escribir-Log "Completar-ConfigDh: $($_.Exception.Message)" }
}

function Saltar-Bienvenida {
    <#  En una compu nueva el juego arranca con la pantalla de bienvenida de
        accesibilidad, y mientras esta ahi no entra solo al servidor. Se marca
        como ya vista (y el aviso de multijugador tambien). #>
    param([Parameter(Mandatory = $true)][string]$CarpetaJuego, [Parameter(Mandatory = $true)][string]$Minecraft)
    $ruta = Join-Path $CarpetaJuego 'options.txt'
    $doc = Abrir-DocGraficos -Ruta $ruta -Tipo 'opciones'
    if (-not $doc) {
        $versionDatos = Get-VersionDatosMinecraft -CarpetaJuego $CarpetaJuego -Minecraft $Minecraft
        if ($versionDatos -le 0) { return }
        $doc = Abrir-DocGraficos -Ruta $ruta -Tipo 'opciones' -Nuevo
        [void](Set-ValorDoc -Doc $doc -Clave 'version' -Valor ([string]$versionDatos))
    }
    foreach ($par in @(@('onboardAccessibility', 'false'), @('skipMultiplayerWarning', 'true'))) {
        if ((Get-ValorDoc -Doc $doc -Clave $par[0]) -cne $par[1]) { [void](Set-ValorDoc -Doc $doc -Clave $par[0] -Valor $par[1]) }
    }
    Guardar-DocGraficos -Doc $doc
}

function Aplicar-Graficos {
    <#  Deja la carpeta del juego como eligio el amigo. Nunca tira error: lo
        que no se pudo (sin internet, un archivo que el mod todavia no creo)
        queda para la proxima vez. Devuelve @{ ModsPropios = cuantos mods puso
        el launcher para los shaders } (si el juego se cae, son sospechosos:
        el dueno nunca los probo). #>
    param(
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [Parameter(Mandatory = $true)]$Manifiesto,
        [Parameter(Mandatory = $true)]$Elegido,
        [switch]$Forzar
    )
    $marca = Leer-MarcaGraficos -CarpetaJuego $CarpetaJuego
    try {
        Aplicar-Rendimiento -CarpetaJuego $CarpetaJuego -Minecraft ([string]$Manifiesto.minecraft) -Marca $marca -Quiere ([bool]$Elegido.Rendimiento) -Forzar:$Forzar
    } catch {
        Escribir-Log "Rendimiento: $($_.Exception.Message)"
        Advertencia "No pude poner la configuración para rendimiento ($($_.Exception.Message)). No es grave: el juego abre igual, y lo pruebo de nuevo la próxima vez."
    }
    try { Saltar-Bienvenida -CarpetaJuego $CarpetaJuego -Minecraft ([string]$Manifiesto.minecraft) } catch { Escribir-Log "Bienvenida: $($_.Exception.Message)" }
    try {
        Aplicar-Shaders -CarpetaJuego $CarpetaJuego -Manifiesto $Manifiesto -Marca $marca -Quiere ([bool]$Elegido.Shaders) -Liviano ([bool]$Elegido.Rendimiento) -Forzar:$Forzar
    } catch {
        Escribir-Log "Shaders: $($_.Exception.Message)"
        Advertencia "No pude poner los shaders ($($_.Exception.Message)). No es grave: el juego abre sin shaders, y lo pruebo de nuevo la próxima vez."
    }
    try {
        $quiereExtras = -not ($Elegido.ContainsKey('Extras') -and $Elegido['Extras'] -eq $false)
        Aplicar-Extras -CarpetaJuego $CarpetaJuego -Manifiesto $Manifiesto -Marca $marca -Quiere $quiereExtras
    } catch {
        Escribir-Log "Extras: $($_.Exception.Message)"
        Advertencia "No pude poner Distant Horizons ($($_.Exception.Message)). No es grave: el juego abre igual, y lo pruebo de nuevo la próxima vez."
    }
    try {
        [void](Aplicar-ConfigDh -CarpetaJuego $CarpetaJuego -Marca $marca -Elegido $Elegido -Forzar:$Forzar)
    } catch { Escribir-Log "Distant Horizons: $($_.Exception.Message)" }
    try { Guardar-MarcaGraficos -CarpetaJuego $CarpetaJuego -Marca $marca } catch { Escribir-Log "No pude guardar launcher-graficos.json: $($_.Exception.Message)" }
    @{ ModsPropios = @($marca.modsShaders).Count; ModsExtra = @($marca.modsExtra).Count }
}

function Get-ModsShadersVigentes {
    <#  Los mods que puso el launcher para los shaders y siguen haciendo
        falta: van en -Conservar de Sync-ModsFtp, para que no los saque como
        sobrantes. #>
    param(
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [Parameter(Mandatory = $true)]$Manifiesto,
        [Parameter(Mandatory = $true)]$Elegido
    )
    $marca = Leer-MarcaGraficos -CarpetaJuego $CarpetaJuego
    $vigentes = @()
    if ($Elegido.Shaders -and @($marca.modsShaders).Count) {
        $ctx = Get-ContextoShaders -Manifiesto $Manifiesto
        if ($ctx.Posible -and -not $ctx.IrisEnPack -and $marca.clave -eq $ctx.Clave) { $vigentes += @($marca.modsShaders) }
    }
    # Distant Horizons (ver Aplicar-Extras).
    $quiereExtras = -not ($Elegido.ContainsKey('Extras') -and $Elegido['Extras'] -eq $false)
    if ($quiereExtras -and @($marca.modsExtra).Count -and $marca.extrasClave -eq (Get-ClaveExtras -Manifiesto $Manifiesto)) {
        $vigentes += @($marca.modsExtra)
    }
    $vigentes
}

function Sospechar-Shaders {
    <#  Si el juego se cayo con los shaders prendidos, conviene probar sin
        ellos ANTES que el arreglador: si el launcher agrego Iris (el dueno
        nunca lo probo con su pack), si se cayo Java mismo (casi siempre el
        driver de video) o si el error habla de shaders / OpenGL. #>
    param([string]$Tipo, [string]$Causa, [int]$ModsPropios)
    if ($Tipo -eq 'RAM') { return $false }
    if ($ModsPropios -gt 0 -or $Tipo -eq 'JVM') { return $true }
    $Causa -match '(?i)iris|oculus|shader|glsl|opengl|GL_|nvoglv|atio6axx|atioglxx|ig[0-9]+icd|amdxc'
}

# ======================================================= chequeos de la PC ===

function Probar-CarpetaEscribible {
    param([Parameter(Mandatory = $true)][string]$Carpeta)
    $prueba = Join-Path $Carpeta ('.prueba-escritura-' + [guid]::NewGuid().ToString('N') + '.tmp')
    try {
        [System.IO.File]::WriteAllText($prueba, 'ok')
        Remove-Item -LiteralPath $prueba -Force -ErrorAction SilentlyContinue
        $true
    } catch { $false }
}

function Tomar-TurnoLauncher {
    <#  Un solo launcher a la vez por carpeta: con dos (doble clic dos
        veces, o el acceso directo y el .bat) se pisan las descargas y la
        config. $true si este es el unico. El mutex se suelta solo al cerrar
        el proceso, aunque sea de golpe. #>
    $sha = New-Object System.Security.Cryptography.SHA1Managed
    try { $bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($RaizScript.ToLowerInvariant())) } finally { $sha.Dispose() }
    $clave = (-join ($bytes | ForEach-Object { $_.ToString('x2') })).Substring(0, 16)
    $script:MutexLauncher = New-Object System.Threading.Mutex($false, "Local\launcher-de-los-amigos-$clave")
    try { return $script:MutexLauncher.WaitOne(0) }
    catch [System.Threading.AbandonedMutexException] { return $true }  # el anterior se corto de golpe
}

function Revisar-EspacioLibre {
    <#  Antes de bajar nada: si lo que falta claramente no entra en el
        disco, avisa (a la mitad de una descarga, un disco lleno deja todo a
        medio instalar). No frena: la cuenta es aproximada. #>
    param([Parameter(Mandatory = $true)]$Manifiesto, [Parameter(Mandatory = $true)][string]$CarpetaJuego)
    try {
        $raiz = [System.IO.Path]::GetPathRoot($CarpetaJuego)
        if (-not $raiz -or $raiz.StartsWith('\\')) { return }
        $libre = (New-Object System.IO.DriveInfo($raiz)).AvailableFreeSpace
    } catch { return }
    $falta = [long]0
    $mc = [string]$Manifiesto.minecraft
    # Juego base + librerias + assets: ~1 GB medido con el 1.21.1.
    if (-not (Test-Path -LiteralPath (Join-Path $CarpetaJuego "versions\$mc\$mc.jar"))) { $falta += 1GB }
    if (-not (Es-SinCargador -Manifiesto $Manifiesto) -and $Manifiesto.PSObject.Properties['entrega'] -and $Manifiesto.entrega) {
        $carpetaMods = Join-Path $CarpetaJuego 'mods'
        foreach ($a in @($Manifiesto.entrega.archivos)) {
            if (-not $a -or -not $a.PSObject.Properties['tamano']) { continue }
            $archivo = New-Object System.IO.FileInfo((Join-Path $carpetaMods (Split-Path -Leaf ([string]$a.archivo))))
            if (-not $archivo.Exists -or $archivo.Length -ne [long]$a.tamano) { $falta += [long]$a.tamano }
        }
    }
    if ($falta -le 0) { return }
    $falta += 300MB  # Java si hace falta, logs, cache, el mundo
    Escribir-Log ('Espacio: {0:N0} MB libres, hacen falta ~{1:N0} MB.' -f ($libre / 1MB), ($falta / 1MB))
    if ($libre -ge $falta) { return }
    Advertencia ('Queda poco lugar en el disco {0}: hay {1:N1} GB libres y para lo que falta bajar hacen falta más o menos {2:N1} GB. Si se llena a la mitad, no va a andar: liberá espacio (vaciá la papelera, borrá lo que no uses).' -f $raiz, ($libre / 1GB), ($falta / 1GB))
    if (-not (Preguntar-SiNo -Pregunta 'Querés instalar igual? Si decís que no, se cierra para que liberes espacio primero.' -PorDefecto $true)) { Pausar-Y-Salir 1 }
}

# ============================================================== acceso directo ===

function Crear-AccesoDirecto {
    param([Parameter(Mandatory = $true)][string]$RutaBat, [Parameter(Mandatory = $true)][string]$Nombre)
    try {
        $escritorio = [Environment]::GetFolderPath('Desktop')
        $rutaLnk = Join-Path $escritorio "$Nombre.lnk"
        if (Test-Path -LiteralPath $rutaLnk) { return }
        $shell = New-Object -ComObject WScript.Shell
        $acceso = $shell.CreateShortcut($rutaLnk)
        $acceso.TargetPath = $RutaBat
        $acceso.WorkingDirectory = Split-Path -Parent $RutaBat
        $acceso.Description = "Jugar en $Nombre"
        $acceso.Save()
        Ok "Te dejé un acceso directo en el escritorio: $Nombre"
    } catch {
        Advertencia "No pude crear el acceso directo del escritorio (no es grave, podés seguir usando este mismo archivo). $($_.Exception.Message)"
    }
}

# === si lo abrieron desde adentro del .zip ===
# Con WinRAR, 7-Zip o el mismo Windows, abrir JUGAR.bat sin extraer el .zip
# lo corre desde una carpeta temporal que se borra sola (al cerrar el
# programa del .zip, o en la limpieza de Windows): se perderian el enlace
# guardado, el acceso directo del escritorio y los informes del arreglador.
# Ahi el launcher se copia a Documentos\JMR's launcher y sigue desde
# ahi. LANZADOR_CARPETA_FIJA y LANZADOR_SIN_MUDAR son para las pruebas.
$ArchivosDelLauncher = @('JUGAR.bat', 'ARREGLAR.bat', 'jugar.ps1', 'mods-por-ftp.ps1', 'interfaz-mc.ps1', 'arreglar-modpack.ps1', 'LEEME-primero.txt')

function Test-CarpetaTemporal {
    param([Parameter(Mandatory = $true)][string]$Carpeta)
    $c = $Carpeta.TrimEnd('\') + '\'
    # Carpetas tipicas de "abrir sin extraer": Temp1_algo.zip (Windows),
    # Rar$EXa... (WinRAR), 7zO... (7-Zip), wz... (WinZip), y los adjuntos
    # abiertos directo desde el navegador o el Outlook.
    if ($c -match '\\(Temp\d+_[^\\]*\.zip|Rar\$[^\\]+|7z[A-Za-z0-9]{3,}|wz[0-9A-Fa-f]{2,})\\' -or
        $c -match '\\(INetCache|Content\.Outlook|Temporary Internet Files)\\') { return $true }
    $temporales = @([System.IO.Path]::GetTempPath(), $env:TEMP, $env:TMP)
    if ($env:LOCALAPPDATA) { $temporales += (Join-Path $env:LOCALAPPDATA 'Temp') }
    if ($env:SystemRoot) { $temporales += (Join-Path $env:SystemRoot 'Temp') }
    foreach ($t in $temporales) {
        if (-not $t) { continue }
        $t = $t.TrimEnd('\') + '\'
        if ($c.StartsWith($t, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

function Get-CarpetaFijaLauncher {
    if ($env:LANZADOR_CARPETA_FIJA) { return $env:LANZADOR_CARPETA_FIJA }
    $documentos = ''
    try { $documentos = [Environment]::GetFolderPath('MyDocuments') } catch { }
    if (-not $documentos) { $documentos = $env:USERPROFILE }
    Join-Path $documentos $script:NombreLauncher
}

<#  Copia el launcher a la carpeta fija si esta corriendo desde una temporal.
    Devuelve la carpeta nueva, o '' si no hace falta o no se pudo (en ese
    caso sigue desde donde esta: mejor jugar hoy que no jugar). Si en la
    carpeta fija ya habia un launcher, le actualiza los programas y le deja
    sus datos (enlace, jugador, mods apartados). #>
function Mudar-LauncherSiEsTemporal {
    if ($env:LANZADOR_SIN_MUDAR -eq '1') { return '' }
    if (-not (Test-CarpetaTemporal -Carpeta $RaizScript)) { return '' }
    $destino = Get-CarpetaFijaLauncher
    if ($destino.TrimEnd('\') -ieq $RaizScript.TrimEnd('\')) { return '' }
    try {
        New-Item -ItemType Directory -Path $destino -Force | Out-Null
        foreach ($nombre in $ArchivosDelLauncher) {
            $origen = Join-Path $RaizScript $nombre
            if (Test-Path -LiteralPath $origen) {
                Copy-Item -LiteralPath $origen -Destination (Join-Path $destino $nombre) -Force
            }
        }
        foreach ($nombre in @('config.json', 'servidor-guardado.json')) {
            $origen = Join-Path $RaizScript $nombre
            $nuevo = Join-Path $destino $nombre
            if ((Test-Path -LiteralPath $origen) -and -not (Test-Path -LiteralPath $nuevo)) {
                Copy-Item -LiteralPath $origen -Destination $nuevo
            }
        }
        foreach ($nombre in @('jugar.ps1', 'mods-por-ftp.ps1')) {
            if (-not (Test-Path -LiteralPath (Join-Path $destino $nombre))) { return '' }
        }
        Escribir-Log "Corria desde una carpeta temporal ($RaizScript): copie el launcher a $destino."
        return $destino
    } catch {
        Escribir-Log "No pude copiar el launcher de la carpeta temporal a ${destino}: $($_.Exception.Message)"
        return ''
    }
}

# Treehouse: lo que se escribia en la consola le llega a Treehouse (motor/puente.ps1)
if ($env:TREEHOUSE_PUENTE) { . $env:TREEHOUSE_PUENTE }

# ======================================================================= main ===

if (-not $SoloFunciones) {
try {
    Titulo "$($script:NombreLauncher) v$($script:VersionLauncher)"
    Escribir-Log '--- arranca el launcher ---'

    if (-not $Seguir) {
        $carpetaFija = Mudar-LauncherSiEsTemporal
        if ($carpetaFija) {
            Info "Abriste el launcher desde adentro del .zip, y esa carpeta Windows la borra sola. Ya lo copié a '$carpetaFija' y sigo desde ahí."
            Info 'De ahora en más abrilo con el acceso directo del escritorio (o con JUGAR.bat de esa carpeta). El .zip ya lo podés borrar.'
            & ((Get-Process -Id $PID).Path) -STA -NoProfile -ExecutionPolicy Bypass -File (Join-Path $carpetaFija 'jugar.ps1')
            exit $LASTEXITCODE
        }
        if (Test-CarpetaTemporal -Carpeta $RaizScript) {
            Advertencia "Estás abriendo el launcher desde una carpeta temporal ($RaizScript), que Windows borra sola, y no pude copiarlo a un lugar fijo. Anda igual, pero después extrae el .zip (clic derecho, 'Extraer todo...') y usá el JUGAR.bat de la carpeta que se crea."
        }
    }

    if (-not (Probar-CarpetaEscribible -Carpeta $RaizScript)) {
        Falla "No puedo guardar nada en la carpeta del launcher ($RaizScript). Pasa cuando está en 'Archivos de programa', en un pendrive protegido contra escritura, o si el antivirus la bloquea. Move la carpeta entera al Escritorio o a Documentos y abrí JUGAR.bat desde ahí."
        Pausar-Y-Salir 1
    }
    if (-not $Seguir -and -not (Tomar-TurnoLauncher)) {
        Advertencia 'Ya hay otro launcher abierto (capaz está minimizado, o todavía bajando cosas, o esperando que cierres el juego). Usá ese: dos a la vez se pisan.'
        Pausar-Y-Salir 1
    }
    if (-not [Environment]::Is64BitOperatingSystem) {
        Falla 'Tu Windows es de 32 bits, y el Minecraft de ahora necesita Windows de 64 bits (Mojang dejó de hacerlo para 32 bits). En esta PC no se puede jugar a este servidor.'
        Pausar-Y-Salir 1
    }

    # Ventanas con estetica de Minecraft, si esta PC puede abrirlas (si no,
    # o si algo falla, todo sigue por la consola).
    if (Get-Command Mostrar-MenuInicio -ErrorAction SilentlyContinue) {
        try { $script:UsarVentanas = [bool](Test-PuedeAbrirVentanas) } catch { $script:UsarVentanas = $false }
        if ($script:UsarVentanas) {
            Escribir-Log 'Uso las ventanas del launcher.'
            if ($env:JMR_OCULTAR_CONSOLA -eq '1') { [void](Ocultar-Consola) }
        }
    }

    # 'reconfig': vuelve a preguntar lo de shaders y rendimiento (si no, se
    # pregunta una sola vez y queda guardado).
    $quiereReconfig = $false
    $forzarGraficos = $false
    $config = Leer-Config
    if ($config) {
        $enlace = $config.enlace
        $nombreJugador = $config.nombre
        $resumenGraficos = Describir-Graficos -Elegido (Get-ConfigGraficos $config)
        Info "Usando los datos guardados (jugador: $nombreJugador$(if ($resumenGraficos) { "; $resumenGraficos" }))."
        if (-not $Seguir) {
            $enlaceLocalMenu = ''
            if ($config.PSObject.Properties['enlaceLocal']) { $enlaceLocalMenu = [string]$config.enlaceLocal }
            Refrescar-ManifiestoParaMenu -Enlace ([string]$enlace) -EnlaceLocal $enlaceLocalMenu
        }
        # Con ventanas, despues de cambiar el nombre, el enlace o las opciones
        # (o de cancelar esas ventanas) vuelve el menu: solo JUGAR sigue. Antes
        # cancelar abria el juego.
        while ($true) {
            $volverAlMenu = $false
            $respuesta = ''
            if (-not $Seguir) {
                $respuesta = Elegir-AccionInicio -Jugador $nombreJugador -Resumen $resumenGraficos -Servidor (Get-NombreServidorGuardado -Enlace $enlace)
            }
            if ($respuesta -eq 'salir') {
                $script:SinPausaAlSalir = $true
                Pausar-Y-Salir 0
            } elseif (Es-PedidoReconfig $respuesta) {
                $desdeMenu = Editar-OpcionesDesdeMenu -Enlace $enlace -Nombre $nombreJugador
                if ($desdeMenu) {
                    $volverAlMenu = $true
                    if ($desdeMenu -eq 'guardo') { $forzarGraficos = $true }
                } else {
                    $quiereReconfig = $true
                }
            } elseif ($respuesta -eq 'nombre') {
                $nombreJugador = Pedir-NombreJugador -Actual $nombreJugador
                Guardar-Config -Enlace $enlace -Nombre $nombreJugador
                Ok "Listo: ahora entrás al servidor como '$nombreJugador'."
                $volverAlMenu = $script:UsarVentanas
            } elseif ($respuesta -eq 'clave') {
                Cambiar-ClaveGuardada -Nombre $nombreJugador
                $volverAlMenu = $script:UsarVentanas
            } elseif ($respuesta -eq 'skin') {
                Elegir-Skin -Jugador $nombreJugador
                $volverAlMenu = $script:UsarVentanas
            } elseif ($respuesta -eq 'cambiar') {
                $enlaceNuevo = Pedir-Enlace -Actual $enlace
                if ($script:UsarVentanas -and $enlaceNuevo -eq $enlace) {
                    # Cancelo (o pego el mismo): no hay nada que cambiar.
                    $volverAlMenu = $true
                } else {
                    $enlace = $enlaceNuevo
                    $nombreJugador = Pedir-NombreJugador -Actual $nombreJugador
                    Guardar-Config -Enlace $enlace -Nombre $nombreJugador -NombreInstancia ''
                    if ($script:UsarVentanas) {
                        $volverAlMenu = $true
                    } else {
                        $quiereReconfig = Es-PedidoReconfig ((Leer-Linea "Listo. Apretá ENTER para seguir, o escribí 'reconfig' si también querés cambiar algo de la configuración (shaders, rendimiento)"))
                    }
                }
            }
            if (-not $volverAlMenu) { break }
            $config = Leer-Config
            $enlace = $config.enlace
            $nombreJugador = $config.nombre
            $resumenGraficos = Describir-Graficos -Elegido (Get-ConfigGraficos $config)
        }
    } else {
        $enlace = Pedir-Enlace
        $nombreJugador = Pedir-NombreJugador
        Guardar-Config -Enlace $enlace -Nombre $nombreJugador
    }

    # Desde aca el launcher trabaja: la ventana de progreso reemplaza a la
    # consola (que queda escondida).
    Iniciar-Ventanas

    # "enlaceLocal" no lo pide nunca este launcher: un amigo de verdad, en
    # otra casa, jamas lo va a tener. Sirve cuando quien juega esta en la
    # MISMA red de casa que el servidor: ahi la IP publica da timeout (NAT
    # hairpin) y Resolver-EnlaceFtp prueba primero la de la casa (2s de
    # timeout). Si no esta anotado, lo busca solo Buscar-ServidorEnCasa la
    # primera vez que el FTP no contesta (y lo vuelve a buscar si la IP de
    # la casa cambio: al servidor ya le paso, 04/10/2026).
    $enlaceLocal = ''
    if ($config -and $config.PSObject.Properties['enlaceLocal']) { $enlaceLocal = [string]$config.enlaceLocal }

    Titulo 'Consultando el servidor'
    $manifiesto = $null
    $enlaceFtp = $enlace
    $intentosEnlace = 0
    # $true cuando la PC del dueno no contesta y se juega con lo que ya estaba
    # instalado (ver Leer-ManifiestoGuardado): no se instala ni sincroniza nada.
    $sinFtp = $false
    # Se busca el servidor en la red de casa una sola vez por arranque.
    $yaBusqueEnCasa = $false
    $yaProbeUltimaIp = $false
    while ($true) {
        try {
            $enlaceFtp = Resolver-EnlaceFtp -Enlace $enlace -EnlaceLocal (Armar-EnlaceEnCasa -Enlace $enlace -EnlaceLocal $enlaceLocal)
            if ($enlaceFtp -ne $enlace) {
                Info 'Contestó la IP de la red de casa: uso esa para los mods (más rápido, y evita el problema de NAT hairpin con la IP publica).'
            }
            $manifiesto = Get-ManifiestoFtp -Enlace $enlaceFtp
            Guardar-ManifiestoLocal -Manifiesto $manifiesto -Enlace $enlace
            if ($enlaceFtp -eq $enlace) { Anotar-UltimaIpFtp -EnlaceUsado $enlace }
            # El enlace con la IP de antes pasa solo al nombre fijo del
            # servidor (DuckDNS, desde el 09/10/2026): cuando a la casa del
            # dueno le cambie la IP, se sigue entrando sin pedir nada.
            $conNombre = Get-EnlaceConNombreFijo -Enlace $enlace -Manifiesto $manifiesto
            if ($conNombre) {
                Escribir-Log "El servidor tiene nombre fijo ($((ConvertFrom-EnlaceFtp -Enlace $conNombre).Host)): actualizo el enlace guardado."
                $enlace = $conNombre
                Guardar-Config -Enlace $enlace -Nombre $nombreJugador
                Info 'El servidor ahora tiene una dirección fija: la anoto, así aunque cambie la IP del dueño seguís entrando solo.'
            }
            break
        } catch {
            $intentosEnlace++
            $tipoFalla = 'otro'
            if ($_.Exception.Data.Contains('TipoFtp')) { $tipoFalla = [string]$_.Exception.Data['TipoFtp'] }

            # Con el nombre fijo: si no contesta, la ultima IP que anduvo
            # (por si el nombre no resuelve o todavia apunta a otro lado).
            if ($tipoFalla -eq 'red' -and -not $yaProbeUltimaIp) {
                $yaProbeUltimaIp = $true
                $conIp = Get-EnlaceConUltimaIp -Enlace $enlace
                if ($conIp) {
                    Escribir-Log "El FTP no contesta por el nombre ($($_.Exception.Message)): pruebo la ultima IP que anduvo."
                    try {
                        $manifiesto = Get-ManifiestoFtp -Enlace $conIp
                        $enlaceFtp = $conIp
                        Guardar-ManifiestoLocal -Manifiesto $manifiesto -Enlace $enlace
                        Info 'El nombre del servidor no anduvo, pero sí la última dirección conocida: sigo con esa.'
                        break
                    } catch { Escribir-Log "Tampoco contesta la ultima IP: $($_.Exception.Message)" }
                }
            }

            # Antes de decir "no contesta": capaz estamos en la casa del dueno.
            if ($tipoFalla -eq 'red' -and -not $yaBusqueEnCasa) {
                $yaBusqueEnCasa = $true
                Escribir-Log "El FTP no contesta ($($_.Exception.Message)): me fijo si el servidor esta en esta misma red de casa."
                Info 'El servidor no contesta por internet. Me fijo si está en tu misma red de casa (unos segundos)...'
                $enCasa = Buscar-ServidorEnCasa -Enlace $enlace -OtrasIps @(Get-UltimaIpFtp)
                if ($enCasa -and $enCasa -ne (Armar-EnlaceEnCasa -Enlace $enlace -EnlaceLocal $enlaceLocal)) {
                    $enlaceLocal = $enCasa
                    Guardar-EnlaceLocal -EnlaceLocal $enCasa
                    Ok 'Lo encontré: estás en la misma casa que el servidor. Uso la dirección de la red de casa (la de internet no anda desde adentro de la casa, es cosa del router).'
                    $intentosEnlace--
                    continue
                }
                Escribir-Log 'No encontre el servidor en esta red de casa.'
            }

            Falla $_.Exception.Message
            Escribir-Log "Tipo de falla del FTP: $tipoFalla"

            # Pegar el enlace de nuevo solo sirve si el problema ES el enlace.
            # Si la PC del dueno no contesta, se ofrece jugar con lo instalado.
            if ($tipoFalla -eq 'red') {
                # La IP de la casa del dueno cambia sola cada tanto (paso el
                # 30/09/2026): el enlace viejo deja de contestar y parece que
                # "no anda nada". Se lo dice claro al amigo.
                $hostEnlace = ''
                try { $hostEnlace = (ConvertFrom-EnlaceFtp -Enlace $enlace).Host } catch { }
                $ipTmp = $null
                if ($hostEnlace -and -not [System.Net.IPAddress]::TryParse($hostEnlace, [ref]$ipTmp)) {
                    # Con el nombre fijo, un cambio de IP ya no rompe el enlace.
                    Advertencia 'La PC del dueño no contesta: seguro está apagada o sin internet. Probá de nuevo en un rato; solo si sigue así por días, pedile al dueño el enlace de nuevo.'
                } else {
                    Advertencia 'La PC del dueño no contesta. O está apagada, o le cambió la dirección (pasa cada tanto). Si sigue así, pedile al dueño el enlace de nuevo: si es distinto, pegalo acá abajo.'
                }
                $guardado = Leer-ManifiestoGuardado -Enlace $enlace
                if ($guardado) {
                    Advertencia 'No pude revisar si el dueño cambió los mods, pero tenés todo instalado de la vez anterior.'
                    $r = $null
                    if ($script:UsarVentanas) {
                        try {
                            $op = Mostrar-Pregunta -Texto ((Get-ContextoPregunta) + 'Abro el juego con lo que ya tenés instalado?') -Botones @('Abrir el juego', 'Esperar y reintentar', 'Pegar un enlace nuevo') -PorDefecto 0 -Cancelar 0
                            $r = switch ($op) { 1 { 'n' } 2 { Pedir-Enlace -Actual $enlace } default { '' } }
                        } catch {
                            Escribir-Log "La ventana de la pregunta fallo, sigo por la consola: $($_.Exception.Message)"
                            Volver-AConsola
                        }
                    }
                    if ($null -eq $r) { $r = Limpiar-Enlace ((Leer-Linea 'Abro el juego con lo que ya tenés? (ENTER = sí, "n" para esperar y reintentar, o pegá el enlace nuevo)')) }
                    if ($r -match '^(ftp|https?)://') {
                        $problema = Probar-Enlace $r
                        if ($problema) { Advertencia "$problema Sigo con el enlace de antes." }
                        else { $enlace = $r; Guardar-Config -Enlace $enlace -Nombre $nombreJugador; Info 'Pruebo con el enlace nuevo...' }
                        if ($intentosEnlace -ge 3) { $intentosEnlace = 2 }
                        continue
                    }
                    if ($r.Trim().ToLower() -ne 'n') {
                        $manifiesto = $guardado
                        $sinFtp = $true
                        break
                    }
                }
            }
            if ($intentosEnlace -ge 3) { Pausar-Y-Salir 1 }
            if ($tipoFalla -eq 'clave') {
                Advertencia 'Pegame el enlace nuevo que te pasó el dueño:'
                $enlace = Pedir-Enlace
                Guardar-Config -Enlace $enlace -Nombre $nombreJugador
            } else {
                $r = $null
                if ($script:UsarVentanas) {
                    try {
                        $op = Mostrar-Pregunta -Texto ((Get-ContextoPregunta) + 'No pude conectar con el servidor. Reintento, o el dueño te pasó un enlace nuevo?') -Botones @('Reintentar', 'Pegar un enlace nuevo') -PorDefecto 0 -Cancelar 0
                        $r = $(if ($op -eq 1) { Pedir-Enlace -Actual $enlace } else { '' })
                    } catch {
                        Escribir-Log "La ventana de la pregunta fallo, sigo por la consola: $($_.Exception.Message)"
                        Volver-AConsola
                    }
                }
                if ($null -eq $r) { $r = Limpiar-Enlace (Leer-Linea 'Apretá ENTER para reintentar, o pegá un enlace nuevo si el dueño te pasó otro') }
                if ($r) {
                    $problema = Probar-Enlace $r
                    if ($problema) { Advertencia "$problema Sigo con el enlace de antes." }
                    else { $enlace = $r; Guardar-Config -Enlace $enlace -Nombre $nombreJugador }
                } else {
                    Info 'Reintentando en 5 segundos...'
                    Start-Sleep -Seconds 5
                }
            }
        }
    }

    if ($manifiesto.PSObject.Properties['completo'] -and -not $manifiesto.completo) {
        Falla "El servidor todavía no está listo para instalar: $($manifiesto.porque)"
        if ($manifiesto.PSObject.Properties['faltan'] -and $manifiesto.faltan.Count -gt 0) {
            Falla "Falta: $($manifiesto.faltan -join ', ')"
        }
        Falla 'Avisale al dueño del servidor y probá de nuevo más tarde (podés correr este mismo archivo).'
        Pausar-Y-Salir 1
    }

    Validar-Manifiesto -Manifiesto $manifiesto

    if (-not $manifiesto.pirata) {
        Falla 'Este servidor pide cuenta original de Minecraft. Este launcher todavía no sabe abrir el juego con cuenta: usá el launcher oficial de Minecraft con tu cuenta y agrega el servidor a mano.'
        Pausar-Y-Salir 1
    }
    if (-not $config -or -not $config.avisoPirataMostrado) {
        Info 'Vas a entrar sin cuenta de Mojang porque el servidor del dueño está configurado así. Si podés, comprate el juego.'
        Guardar-Config -Enlace $enlace -Nombre $nombreJugador -AvisoPirataMostrado $true
    }

    Ok "Servidor: $($manifiesto.nombre) - Minecraft $($manifiesto.minecraft) con $($manifiesto.cargadorNombre) $($manifiesto.version)"

    $configGuardada = Leer-Config
    if ($configGuardada -and $configGuardada.PSObject.Properties['nombreInstancia'] -and $configGuardada.nombreInstancia) {
        $nombreInstancia = $configGuardada.nombreInstancia
    } else {
        $nombreInstancia = Pedir-NombreInstancia -NombrePorDefecto $manifiesto.nombre
        Guardar-Config -Enlace $enlace -Nombre $nombreJugador -NombreInstancia $nombreInstancia
    }

    # Shaders y rendimiento: se pregunta una sola vez (o de nuevo con
    # 'reconfig'), antes de las descargas largas para que despues no haya
    # que estar mirando. Lo de shaders solo si en este pack se pueden; si el
    # dueno agrega Iris despues, se pregunta esa sola cosa.
    $graficos = Get-ConfigGraficos (Leer-ConfigCruda)
    $graficos = Reintentar-ExtrasRetirados -Graficos $graficos -Enlace $enlace -Nombre $nombreJugador
    $contextoShaders = Get-ContextoShaders -Manifiesto $manifiesto
    if ($quiereReconfig -or $null -eq $graficos.Rendimiento -or ($contextoShaders.Posible -and $null -eq $graficos.Shaders)) {
        Titulo 'Configuración de gráficos'
        $hayExtras = @(Get-ExtrasPosibles -Manifiesto $manifiesto).Count -gt 0
        $graficos = Preguntar-Graficos -Actual $graficos -HayShaders $contextoShaders.Posible -PorQueNoShaders $contextoShaders.Motivo -Todo:$quiereReconfig -HayExtras $hayExtras
        Guardar-Config -Enlace $enlace -Nombre $nombreJugador -Graficos $graficos
        Ok "Anotado ($(Describir-Graficos -Elegido $graficos)). Si después lo querés cambiar, $(Get-ComoCambiarOpciones)."
        if ($hayExtras -and -not $quiereReconfig) {
            Info "Te dejo instalado también Distant Horizons (ver el paisaje muy lejos; viene APAGADO). Para prender Distant Horizons y elegir la distancia, $(Get-ComoCambiarOpciones)."
        }
    }

    $carpetaJuego = Join-Path $env:APPDATA ".minecraft-$($manifiesto.carpeta)"
    New-Item -ItemType Directory -Path $carpetaJuego -Force | Out-Null
    Esperar-JuegoCerrado -CarpetaJuego $carpetaJuego
    if (-not $sinFtp) { Revisar-EspacioLibre -Manifiesto $manifiesto -CarpetaJuego $carpetaJuego }

    Titulo 'Revisando Java'
    $javaMinimo = Get-JavaMinimo -Manifiesto $manifiesto -CarpetaJuego $carpetaJuego
    $javaExe = $null
    # Java elegido a mano en las opciones avanzadas del mundo: se usa si existe y alcanza la versión que pide el juego
    $javaPropio = try { [string](Leer-ConfigCruda).javaExe } catch { '' }
    if ($javaPropio -and (Test-Path -LiteralPath $javaPropio -PathType Leaf)) {
        $vp = Obtener-VersionJava -RutaJava $javaPropio
        if ($vp -and $vp -ge $javaMinimo) { $javaExe = $javaPropio; Ok "Uso el Java que elegiste: $javaExe" }
        else { Advertencia "El Java que elegiste es el $vp y este juego pide el $javaMinimo o más nuevo: uso otro." }
    }
    if (-not $javaExe) { $javaExe = Buscar-Java -Minimo $javaMinimo
        if (-not $javaExe) { $javaExe = Conseguir-Java -Minimo $javaMinimo -CarpetaJuego $carpetaJuego }
        else { Ok "Uso el Java que ya tenías instalado: $javaExe" } }

    Instalar-Cargador -Manifiesto $manifiesto -CarpetaJuego $carpetaJuego -JavaExe $javaExe -Enlace $enlaceFtp

    # Mods que el arreglador aparto en esta PC: siguen apartados solo
    # mientras el FTP tenga ese mismo archivo (mismo sha1). Si el dueno ya
    # aplico el arreglo o subio otra version, se vuelven a usar todos.
    $excluidos = Depurar-ModsExcluidos -Excluidos (Obtener-ModsExcluidos (Leer-ConfigCruda)) -Manifiesto $manifiesto
    if (-not $sinFtp -and @($excluidos.Resueltos).Count) {
        Guardar-Config -Enlace $enlace -Nombre $nombreJugador -ModsExcluidos $excluidos.Vigentes
        Ok "El dueño ya actualizó el pack: dejo de apartar $(@($excluidos.Resueltos | ForEach-Object { $_.archivo }) -join ', ')."
    }
    if (@($excluidos.Vigentes).Count) {
        Advertencia "En esta PC hay $(@($excluidos.Vigentes).Count) mod(s) apartados por el arreglador porque rompían el juego, hasta que el dueño actualice el pack: $(@($excluidos.Vigentes | ForEach-Object { $_.archivo }) -join ', ')"
    }
    # Lo mismo con los que el arreglador AGREGO (una dependencia que
    # faltaba, u otra version del que rompia).
    $agregados = Depurar-ModsAgregados -Agregados (Obtener-ModsAgregados (Leer-ConfigCruda)) -Manifiesto $manifiesto
    if (-not $sinFtp -and @($agregados.Resueltos).Count) {
        Guardar-Config -Enlace $enlace -Nombre $nombreJugador -ModsAgregados $agregados.Vigentes
        Ok "El pack cambió: ya no hace falta lo que había agregado el arreglador ($(@($agregados.Resueltos | ForEach-Object { $_.archivo }) -join ', '))."
    }
    if (@($agregados.Vigentes).Count) {
        Info "En esta PC hay $(@($agregados.Vigentes).Count) mod(s) que agregó el arreglador para que ande, hasta que el dueño actualice el pack: $(@($agregados.Vigentes | ForEach-Object { $_.archivo }) -join ', ')"
    }
    [void](Revisar-ArregloPendiente -SinFtp ([bool]$sinFtp) -Apartados @($excluidos.Vigentes).Count -Agregados @($agregados.Vigentes).Count -Seguir ([bool]$Seguir))

    $carpetaModsJuego = Join-Path $carpetaJuego 'mods'
    $juegoSinMods = Es-SinCargador -Manifiesto $manifiesto
    if ($juegoSinMods) {
        Info 'Este servidor es sin mods: no hay nada que bajar del FTP del dueño.'
    } elseif ($sinFtp) {
        Advertencia 'Sin conexión con la PC del dueño: uso los mods que ya tenías (no pude revisar si hay cambios).'
    } else {
        Titulo 'Bajando los mods'
        # Lo que agrego el arreglador y lo que puso el launcher para los
        # shaders no esta en el servidor.json, pero no se saca.
        $conservar = @($agregados.Vigentes) + @(Get-ModsShadersVigentes -CarpetaJuego $carpetaJuego -Manifiesto $manifiesto -Elegido $graficos)
        $resultadoMods = Sync-ModsFtp -Enlace $enlaceFtp -Carpeta $carpetaModsJuego -Manifiesto $manifiesto -Excluir $excluidos.Vigentes -Conservar $conservar -Progreso {
            param($info)
            Mostrar-Progreso -Etiqueta $info.Archivo -Numero $info.Numero -Total $info.Total -Bytes $info.Bytes -BytesTotal $info.BytesTotal
        }
        Write-Host ''
        Ok "Mods: $($resultadoMods.Bajados) bajados, $($resultadoMods.YaEstaban) que ya tenías, $($resultadoMods.Sacados) sacados por viejos."
        Guardar-CacheHashes
    }
    if (-not $juegoSinMods -and @($agregados.Vigentes).Count) { Asegurar-ModsAgregados -Agregados $agregados.Vigentes -CarpetaMods $carpetaModsJuego }
    # Lo que no es mod (scripts de KubeJS y sus texturas): sin eso el servidor corta al entrar.
    if (-not $juegoSinMods -and -not $sinFtp) {
        try {
            $resultadoExtras = Sync-ExtrasFtp -Enlace $enlaceFtp -Manifiesto $manifiesto -CarpetaJuego $carpetaJuego
            if ($resultadoExtras.Bajados -or $resultadoExtras.Sacados) { Ok "Archivos del pack (KubeJS y demás): $($resultadoExtras.Bajados) bajados, $($resultadoExtras.Sacados) sacados." }
        } catch { Advertencia "No pude bajar los archivos del pack que no son mods (KubeJS y demás): $($_.Exception.Message). Puede que el servidor no te deje entrar." }
    }

    # Las skins de todos (ver Elegir-Skin): CustomSkinLoader las lee de
    # CustomSkinLoader\LocalSkin, nunca de Mojang ni de otro servicio.
    if (-not $juegoSinMods -and (Test-PackConSkins -Manifiesto $manifiesto)) {
        Escribir-ConfigCsl -CarpetaJuego $carpetaJuego
        if (-not $sinFtp) {
            try {
                $resultadoSkins = Sync-SkinsFtp -Enlace $enlaceFtp -Manifiesto $manifiesto -CarpetaJuego $carpetaJuego -Jugador $nombreJugador
                Escribir-Log "Skins: $($resultadoSkins.Total) en el servidor, $($resultadoSkins.Bajadas) bajadas, $($resultadoSkins.Fallidas) que no bajaron."
                if ($resultadoSkins.Bajadas) { Ok "Skins: bajé $($resultadoSkins.Bajadas) nueva(s) de los demás." }
            } catch {
                Advertencia "No pude bajar las skins de los demás (se juega igual, con las que ya tenías): $($_.Exception.Message)"
            }
        }
    }

    $jsonPadre = Bajar-JuegoBase -Manifiesto $manifiesto -CarpetaJuego $carpetaJuego

    Titulo 'Configurando el launcher'
    $estadoGraficos = Aplicar-Graficos -CarpetaJuego $carpetaJuego -Manifiesto $manifiesto -Elegido $graficos -Forzar:($quiereReconfig -or $forzarGraficos)
    try {
        $rutaPerfilesPropios = Join-Path $carpetaJuego 'launcher_profiles.json'
        Agregar-PerfilLauncher -RutaPerfiles $rutaPerfilesPropios -CarpetaJuego $carpetaJuego `
            -VersionId (Get-VersionIdJuego -Manifiesto $manifiesto) -NombreServidor $nombreInstancia -PuedeCoincidirPorVersion
        Ok "Instalación anotada en el launcher como '$nombreInstancia'."
    } catch {
        Advertencia "No pude anotar el perfil en el launcher de Minecraft: $($_.Exception.Message)"
    }
    # Anotar el servidor en el Minecraft Launcher de siempre (o TLauncher) es
    # opcional y se pregunta una vez: ahi se juega con la cuenta de ESE
    # launcher y no con el nombre que se puso aca (un amigo entro con el
    # usuario de prueba de su TLauncher, 08/10/2026).
    $quierePerfilOficial = $false
    $configPerfil = Leer-ConfigCruda
    if ($configPerfil -and $configPerfil.PSObject.Properties['perfilOficial']) {
        $quierePerfilOficial = [bool]$configPerfil.perfilOficial
    } else {
        Info 'Este launcher es el que juega con TU nombre de jugador. También puedo anotar el servidor en el Minecraft Launcher de siempre (o TLauncher), pero ahí se entra con la cuenta de ESE launcher, no con el nombre que pusiste acá (a un amigo le pasó de entrar con otro usuario).'
        $quierePerfilOficial = Preguntar-SiNo -Pregunta 'Lo anoto también ahí?' -PorDefecto $false
        Guardar-CampoConfig -Nombre 'perfilOficial' -Valor $quierePerfilOficial
    }
    if (-not $quierePerfilOficial) {
        Info "Para jugar, abrí siempre 'Jugar - $nombreInstancia' del escritorio (o JUGAR.bat): entrás como '$nombreJugador'."
    } elseif (Test-LauncherOficialAbierto) {
        Advertencia "Tenés el Minecraft Launcher de verdad abierto ahora mismo: si lo toco así, capaz que se pierde al cerrarlo. Cerralo y volvé a correr este instalador para que '$nombreInstancia' quede también ahí (no hace falta bajar nada de nuevo)."
    } else {
        try {
            $rutaPerfilesReales = Join-Path (Join-Path $env:APPDATA '.minecraft') 'launcher_profiles.json'
            Agregar-PerfilLauncher -RutaPerfiles $rutaPerfilesReales -CarpetaJuego $carpetaJuego `
                -VersionId (Get-VersionIdJuego -Manifiesto $manifiesto) -NombreServidor $nombreInstancia
            Ok "Si alguna vez abrís el Minecraft Launcher de verdad (el oficial o TLauncher), '$nombreInstancia' va a estar ahí listo para jugar."
        } catch {
            Advertencia "No pude dejar el perfil listo en tu launcher de Minecraft de siempre (no es grave, podés seguir jugando con este instalador). $($_.Exception.Message)"
        }
    }
    $direccionLocal = ''
    if ($manifiesto.PSObject.Properties['direccionLocal']) { $direccionLocal = [string]$manifiesto.direccionLocal }
    $direccionCasa = ''
    if (-not $direccionLocal -and -not $sinFtp) { $direccionCasa = Get-DireccionJuegoEnCasa -EnlaceFtp $enlaceFtp }
    if ($direccionCasa) {
        $direccionJuego = $direccionCasa
        Escribir-Log "En la casa del servidor: el juego entra por $direccionCasa en vez de $($manifiesto.direccion)."
        Info 'Estás en la misma casa que el servidor: el juego entra por la red de casa (no gasta internet).'
    } else {
        $direccionJuego = Resolver-DireccionJuego -Direccion $manifiesto.direccion -DireccionLocal $direccionLocal
        if ($direccionLocal -and $direccionJuego -eq $direccionLocal) {
            Info 'Usando la IP de la red de casa para conectar al servidor.'
        }
    }
    Escribir-ServersDat -Ruta (Join-Path $carpetaJuego 'servers.dat') -Direccion $direccionJuego -Nombre $manifiesto.nombre
    Ok 'Listo: el servidor va a aparecer solo en Multijugador.'

    $rutaBat = Join-Path $RaizScript 'JUGAR.bat'
    if (Test-Path -LiteralPath $rutaBat) {
        Crear-AccesoDirecto -RutaBat $rutaBat -Nombre "Jugar - $nombreInstancia"
    }

    Titulo 'Abriendo el juego'
    $carpetaMods = Join-Path $carpetaJuego 'mods'
    $ramOverrideGB = if ($configGuardada -and $configGuardada.PSObject.Properties['ramGB']) { [int]$configGuardada.ramGB } else { 0 }
    $yaOfrecioRam = $false
    $yaReintentoBase = $false
    $yaOfrecioShaders = $false
    $yaProboSinExtras = $false
    $yaCorrioArreglador = $false
    $terminoBien = $false
    # Para darse cuenta si el dueno sube otro pack con el juego abierto (si
    # el servidor rechaza al amigo por mods distintos).
    $firmaPack = Get-FirmaPack -Manifiesto $manifiesto
    $modsApartados = @($excluidos.Vigentes | ForEach-Object { [string]$_.archivo })
    try {
        while ($true) {
            # Si el servidor contesta, el juego entra directo (como apretar
            # "Unirse"). Si no, abre en el menu: playit.gg acepta la conexion
            # aunque el servidor este apagado y el juego se quedaria
            # "Conectando..." para siempre.
            $entrarA = ''
            if (Despertar-SiDuerme -Direccion $direccionJuego -Nombre $nombreJugador) {
                $entrarA = $direccionJuego
                # El juego se abre cuando falta lo que tarda en cargar para que el server
                # prenda (tiempos aprendidos en treehouse-tiempos.json).
                Esperar-ServidorPrendiendo -Direccion $direccionJuego -CarpetaJuego $carpetaJuego
            } elseif (Consultar-EstadoServidor -Direccion $direccionJuego) {
                $entrarA = $direccionJuego
                Ok 'El servidor está prendido: el juego va a entrar directo.'
            } elseif ($direccionCasa -and (Consultar-EstadoServidor -Direccion $manifiesto.direccion)) {
                # La red de casa dejo de contestar (el servidor cambio de IP
                # en la casa): se entra por el tunel, como un amigo.
                Escribir-Log "$direccionCasa no contesta: entro por $($manifiesto.direccion)."
                $direccionCasa = ''
                $direccionJuego = [string]$manifiesto.direccion
                Escribir-ServersDat -Ruta (Join-Path $carpetaJuego 'servers.dat') -Direccion $direccionJuego -Nombre $manifiesto.nombre
                $entrarA = $direccionJuego
                Ok 'El servidor está prendido: el juego va a entrar directo.'
            } else {
                Advertencia 'El servidor no contesta ahora (apagado, o el túnel de playit.gg caído). Abro el juego igual: cuando el dueño lo prenda, entrás desde Multijugador.'
            }

            $comando = Armar-ComandoJuego -Manifiesto $manifiesto -JsonPadre $jsonPadre -CarpetaJuego $carpetaJuego -NombreJugador $nombreJugador -RamOverrideGB $ramOverrideGB -Rendimiento:([bool]$graficos.Rendimiento)
            $resultado = Abrir-Juego -JavaExe $javaExe -Comando $comando -CarpetaJuego $carpetaJuego -EntrarA $entrarA `
                -EnlaceFtp $enlaceFtp -FirmaPack $firmaPack -ModsApartados $modsApartados -NombreLogin $nombreJugador
            # Distant Horizons crea su configuracion recien al abrirse por
            # primera vez: ahora que se cerro el juego, se le deja apagado.
            Completar-ConfigDh -CarpetaJuego $carpetaJuego -Elegido $graficos
            # Pack nuevo: el launcher arranca de nuevo solo y se encarga de
            # todo lo que haya cambiado (mods, cargador, Java, shaders).
            if ($resultado.PSObject.Properties['PackNuevo'] -and $resultado.PackNuevo) {
                Titulo 'Bajando el pack nuevo'
                Reabrir-Launcher
            }
            if (-not $resultado.Crasheo) {
                if ($resultado.PSObject.Properties['ModsDistintos'] -and $resultado.ModsDistintos) {
                    if (Esperar-PackNuevo -Enlace $enlaceFtp -Firma $firmaPack) {
                        Titulo 'Bajando el pack nuevo'
                        Reabrir-Launcher
                    }
                }
                $terminoBien = $true; break
            }

            $ramActual = if ($ramOverrideGB -gt 0) { $ramOverrideGB } else { Ajustar-RamAEstaPc -RamPedidaGB ([int]$manifiesto.ram) }
            $analisis = Explicar-Crash -Causa $resultado.Causa -RutaCrash $resultado.RutaCrash -CarpetaMods $carpetaMods
            $cuando = switch ($resultado.Momento) {
                'abrir' { 'mientras abría' }
                'entrar' { 'al entrar al servidor' }
                default { 'mientras jugabas' }
            }
            Write-Host ''
            Falla "El juego se cerró por un error $cuando. $($analisis.Mensaje)"
            Escribir-Log "Tipo de problema: $($analisis.Tipo). Causa: $($resultado.Causa)"

            # Distant Horizons (y antes el mod de skins) los agrego este launcher y el
            # dueno nunca los probo con su pack: si el juego no abre o se cae
            # al entrar, primero se prueba sin ellos (sin preguntar nada).
            if (-not $yaProboSinExtras -and $estadoGraficos.ModsExtra -gt 0 -and $analisis.Tipo -ne 'RAM' -and
                ($resultado.Momento -ne 'jugando' -or [string]$resultado.Causa -match '(?i)distant ?horizons|customskinloader|\bdh\b')) {
                $yaProboSinExtras = $true
                Advertencia 'Este launcher le agregó al juego Distant Horizons, y el dueño nunca lo probó con su pack. Pruebo abrir sin él.'
                $graficos.Extras = $false
                Guardar-Config -Enlace $enlace -Nombre $nombreJugador -Graficos $graficos
                # Quedan sacados hasta que el launcher cambie de version.
                Guardar-CampoConfig -Nombre 'extrasRetiradosEn' -Valor ([string]$script:VersionLauncher)
                $estadoGraficos = Aplicar-Graficos -CarpetaJuego $carpetaJuego -Manifiesto $manifiesto -Elegido $graficos
                Info 'Quedan sacados hasta que el launcher tenga una versión nueva de esos extras.'
                Titulo 'Abriendo el juego de nuevo, sin esos extras'
                continue
            }

            # Con shaders prendidos, primero se prueba sin ellos: es lo mas
            # rapido, y el arreglador apartaria mods del pack que no tienen
            # la culpa.
            if ($graficos.Shaders -and -not $yaOfrecioShaders -and (Sospechar-Shaders -Tipo $analisis.Tipo -Causa ([string]$resultado.Causa) -ModsPropios $estadoGraficos.ModsPropios)) {
                $yaOfrecioShaders = $true
                Advertencia 'Tenés los shaders prendidos, y a veces la placa de video (o el mod de shaders) no se lleva con el pack.'
                if (Preguntar-SiNo -Pregunta 'Los apago y pruebo abrir de nuevo?' -PorDefecto $true) {
                    $graficos.Shaders = $false
                    Guardar-Config -Enlace $enlace -Nombre $nombreJugador -Graficos $graficos
                    $estadoGraficos = Aplicar-Graficos -CarpetaJuego $carpetaJuego -Manifiesto $manifiesto -Elegido $graficos
                    Info "Los shaders quedan apagados. Los podés volver a prender $(Get-ComoCambiarOpciones)."
                    Titulo 'Abriendo el juego de nuevo, sin shaders'
                    continue
                }
            }

            # El juego base no aparecio: no es un mod (el arreglador culparia a
            # mods sanos). Se cierra lo que haya quedado colgado de Java en esta
            # carpeta y se prueba una vez mas.
            if ($resultado.PSObject.Properties['BaseFalta'] -and $resultado.BaseFalta) {
                if (-not $yaReintentoBase) {
                    $yaReintentoBase = $true
                    try { Instalar-Cargador -Manifiesto $manifiesto -CarpetaJuego $carpetaJuego -JavaExe $javaExe -Enlace $enlaceFtp } catch { Escribir-Log "Revisar cargador fallo: $_" }
                    Advertencia 'No es un problema de los mods: el juego no encontró el Minecraft de base. Suele quedar algo colgado de la vez anterior.'
                    $n = Cerrar-JavaColgado -CarpetaJuego $carpetaJuego
                    if ($n) { Info "Cerré $n proceso(s) de Java que habían quedado abiertos." }
                    Start-Sleep -Seconds 15
                    Titulo 'Abriendo el juego de nuevo'
                    continue
                }
                Info 'Sigue sin encontrar el Minecraft de base, y no es un mod del pack: no hace falta avisarle al dueño. Cerrá Treehouse y volvé a abrirlo; si sigue, reiniciá la compu.'
                break
            }

            if ($analisis.Tipo -eq 'RAM') {
                if ($yaOfrecioRam) { break }
                $yaOfrecioRam = $true
                $nuevaRam = Ofrecer-AumentarRam -RamActualGB $ramActual -Enlace $enlace -Nombre $nombreJugador
                if ($nuevaRam -gt $ramActual) {
                    $ramOverrideGB = $nuevaRam
                    Info 'Probando de nuevo con la memoria nueva...'
                    continue
                }
                break
            }
            if ($analisis.Tipo -eq 'JVM') { break }
            # El arreglador prueba abrir el juego y entrar al servidor: un
            # crash despues de un rato de juego no lo puede reproducir.
            if ($resultado.Momento -eq 'jugando') {
                Info 'Si vuelve a pasar, avisale al dueño del servidor y pasale el archivo instalar-registro.txt (no tiene tu clave).'
                $r = (Leer-Linea 'Volver a abrir el juego? (s/n)')
                if ($r.Trim().ToLower() -eq 's') { continue }
                break
            }
            if ($juegoSinMods) {
                # Sin mods no hay nada que el arreglador pueda apartar.
                Info 'Este servidor es sin mods, así que no es un problema de mods. Si vuelve a pasar, avisale al dueño y pasale el archivo instalar-registro.txt (no tiene tu clave).'
                break
            }
            if ($yaCorrioArreglador -or $sinFtp) {
                if ($sinFtp) { Info 'El arreglador necesita la conexión con la PC del dueño: probalo cuando vuelva a contestar.' }
                Info 'Avisale al dueño del servidor y pasale el archivo instalar-registro.txt (no tiene tu clave).'
                break
            }
            $yaCorrioArreglador = $true
            $arreglo = Ofrecer-Arreglador
            if ($arreglo -eq 'arreglado') {
                [void](Recordar-ArregloParaElDueno -Cuando 'reabrir')
                Titulo 'Abriendo el juego de nuevo, con el arreglo'
                continue
            }
            if ($arreglo -eq 'sin-problema') {
                Titulo 'Abriendo el juego de nuevo'
                Info 'El arreglador no encontró nada roto en los mods: pruebo abrirlo otra vez.'
                continue
            }
            break
        }
    } catch {
        # No es un fallo de la instalacion: los mods, el juego base y el
        # acceso directo ya quedaron listos antes de este paso. Si el juego
        # no abrio solo, se puede abrir a mano con el acceso directo.
        Advertencia "No se pudo abrir el juego solo: $($_.Exception.Message)"
        Advertencia 'No importa: ya quedó todo instalado. Probá de nuevo con el acceso directo del escritorio.'
    }

    # Si en esta vuelta el arreglador armo un arreglo para el dueno, se le
    # vuelve a copiar (mientras jugaba pudo haber copiado otra cosa).
    if ($yaCorrioArreglador) { [void](Recordar-ArregloParaElDueno -Cuando 'cerrar') }
    if ($terminoBien) {
        Ok 'Cerraste el juego. Hasta la próxima!'
        Marcar-Lanzador 'fin'
        # Se cierra la ventana de progreso ANTES de salir: si el proceso termina
        # con ella abierta, su hilo tira un error de .NET que deja un cartel
        # colgado (visto en la prueba real del 09/10/2026).
        Terminar-Ventanas
        exit 0
    }
    Pausar-Y-Salir 1
} catch {
    Write-Host ''
    Escribir-Log "Detalle del error: $(Ocultar-Clave ([string]$_.Exception)) $($_.ScriptStackTrace)"
    $local = Get-ProblemaLocal -Falla $_.Exception
    if ($local) {
        Falla $local
    } else {
        Falla "Algo falló: $($_.Exception.Message)$(Get-PistaRed -Falla $_.Exception)"
        Falla 'Volvé a correr este mismo archivo: lo que ya se bajó bien no se vuelve a bajar.'
    }
    Pausar-Y-Salir 1
}
}
