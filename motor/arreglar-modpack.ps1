#Requires -Version 5.1
<#
    arreglar-modpack.ps1 - el arreglador. Va al lado de jugar.ps1, en la PC de
    cada amigo (y del dueno): lo abre JUGAR.bat solo cuando el juego se cae,
    o se corre a mano con ARREGLAR.bat.

    Que hace: cuando la carpeta de mods (la misma que bajan los amigos por FTP)
    tira un error al abrir el juego o al entrar al servidor -como el de
    Iris/Sodium-, busca que mod(s) lo provocan prendiendo y apagando el juego
    (primero sin el mod que nombra el propio error; si no alcanza, probando
    subconjuntos), sacrificando la menor cantidad de mods posible. Antes de
    sacar un mod prueba ARREGLARLO con Modrinth: agregar la dependencia que
    falta, o cambiar a otra version el mod que rompe (o el mod con el que
    choca) -ver "reparar sin sacar mods"-. Despues:
      1) aparta esos mods en ESTA PC (modsExcluidos en config.json) y deja
         los que agrego (modsAgregados), asi el amigo juega ya, sin esperar
         al dueno;
      2) ofrece un bloque de texto para mandarle al dueno (WhatsApp, Discord,
         Gmail), que el lo pega en la pestana "arreglos" del panel y el
         panel saca esos mods del FTP para todos (y suma los de "agregar",
         bajados de cdn.modrinth.com, con la confirmacion del dueno).

    Este script NO toca el servidor FTP: solo lee y prueba localmente (y
    consulta la API de Modrinth, respetando su limite de pedidos).

    Al terminar deja un informe en texto claro dentro de la carpeta
    informes-doctor\ (al lado de este script): que mod(s) son el problema,
    por que, y que cambiar exactamente en servidor.json para arreglarlo -esa
    es la "retroalimentacion" para que la carpeta del FTP se pueda corregir
    con datos concretos en vez de a ojo. Al lado de cada informe-*.txt deja
    tambien un informe-*.json con lo mismo en datos (mods culpables, sha1,
    tamano, si estan o no en el manifiesto), pensado para que el panel del
    dueno lo pueda leer solo y decidir que mod no sumar al pack.

    Como se usa: corre este archivo con PowerShell (click derecho > Ejecutar
    con PowerShell, o "powershell -File arreglar-modpack.ps1"). Va a tardar
    varios minutos: cada prueba abre y cierra el juego de verdad.

    Metodo: "delta debugging" (el mismo truco de "git bisect", pero en vez de
    buscar el commit culpable busca el/los mods culpables). En vez de probar
    mod por mod (que con 40+ mods tardaria una eternidad), separa los mods en
    grupos, prueba grupos enteros, y se va achicando hasta quedarse con el
    minimo que sigue rompiendo. Para no confundirse si un mod se cae solo por
    quedarse sin una libreria que necesita (un fallo distinto, no el que
    buscamos), cada prueba se compara contra el error original: si cambia el
    tipo de error, no cuenta como "reproducido".

    Va en UTF-8 CON BOM y con saltos CRLF, igual que los demas .ps1 de esta
    carpeta: si lo editas con algo que lo pasa a LF, deja de andar.
#>

param(
    # Cuanto esperar como maximo por intento antes de asumir "no crasheo"
    # (corta antes si ya fallo o si ya termino de abrir, ver
    # Probar-Combinacion). 20 no alcanzaba con un pack de 50 mods: el juego
    # tarda ~55 s en abrir (30/09/2026).
    [int]$SegundosEspera = 120,

    # Lo abre jugar.ps1 cuando el juego se cae: no pide ENTER al final y
    # devuelve un codigo de salida (ver el main, al final).
    [switch]$DesdeLauncher,

    # Uso interno (para probar el algoritmo sin abrir Minecraft de verdad).
    [switch]$SoloFunciones
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$RaizScript = Split-Path -Parent $MyInvocation.MyCommand.Path
<#  OJO: al hacer dot-source, jugar.ps1 comparte el scope de ESTE script -y
    jugar.ps1 tiene su PROPIO parametro -SoloFunciones-, asi que pasarle
    -SoloFunciones aca pisa la variable $SoloFunciones de este mismo script
    (la deja en $true aunque este script se haya llamado sin ese switch).
    Sin este resguardo, "if (-not $SoloFunciones)" de mas abajo nunca corre
    en un uso normal -confirmado en pruebas reales-. #>
$eraSoloFuncionesPropio = [bool]$SoloFunciones
. (Join-Path $RaizScript 'jugar.ps1') -SoloFunciones
$SoloFunciones = [switch]$eraSoloFuncionesPropio
$SinPausaAlSalir = [bool]$DesdeLauncher
# Treehouse: corre adentro de la casa, así que su "fin" daría por terminada la casa entera.
if ($DesdeLauncher -and $env:TREEHOUSE_PUENTE) { function Pausar-Y-Salir { param([int]$Codigo = 0) exit $Codigo } }

# ======================================================== comparar errores ===

function Token-DeCausa {
    <#  Se queda con el "tipo" del error (la clase de la excepcion), no con
        el mensaje completo: dos crashes del mismo tipo pueden traer detalles
        distintos (nombres de archivo, hilos) pero siguen siendo el mismo
        problema. Si no encuentra una clase reconocible, usa el texto tal
        cual (mejor comparar de mas que confundir dos fallos distintos). #>
    param([string]$Causa)
    if (-not $Causa) { return $null }
    # "tectonic: le falta la clase ..." (formato de Extraer-ProblemasCargaMods):
    # se compara entera; un nombre de clase como "net.foo.ErrorHandler" no es
    # el tipo de excepcion.
    if ($Causa -match '^[a-z0-9_\-]+:\s') { return $Causa.Trim() }
    # Una clase que falta cuenta con su nombre: "falta una clase de
    # CustomSkinLoader" y "falta una de Create" son dos problemas distintos.
    # Sin esto, al partir un pack con varios agregados de Create viejos cada
    # prueba con otro ClassNotFound contaba como el mismo crash (31/10/2026:
    # 41 intentos y un grupo minimo equivocado).
    if ($Causa -match '((?:ClassNotFoundException|NoClassDefFoundError|NoSuchMethodError|NoSuchFieldError))[:\s]+([A-Za-z0-9_.$/]+)') {
        return "$($Matches[1]): $($Matches[2].Replace('/', '.'))"
    }
    if ($Causa -match '([A-Za-z0-9_.$]*(?:Exception|Error))') { return $Matches[1] }
    return $Causa.Trim()
}

function Es-MismaFalla {
    <#  Una causa vacia significa "crasheo pero no se pudo saber por que".
        Si el crash base tiene causa conocida, un crash sin causa NO cuenta
        como el mismo (podria ser cualquier otra cosa). Si el crash base
        tampoco la tiene, no queda otra que aceptar cualquier crash sin
        causa: el informe avisa que ese resultado es menos confiable. #>
    param([string]$Causa, [string]$CausaBase)
    if (-not $CausaBase) { return -not $Causa }
    if (-not $Causa) { return $false }
    if ((Token-DeCausa $Causa) -eq (Token-DeCausa $CausaBase)) { return $true }

    <#  Causas tipo "modid: mensaje | modid: mensaje" (formato de
        Extraer-ProblemasCargaMods, para los reportes -fml.txt de
        dependencia faltante / version incompatible): en un modpack real
        con mods interdependientes, achicar el subconjunto para ddmin casi
        siempre rompe TAMBIEN alguna dependencia real no relacionada (ej:
        sacar resourcefulconfig para aislar testmissingdep hace que ad_astra
        tambien empiece a fallar) -eso mete "ruido" en la causa y, si
        exigieramos coincidencia exacta, ddmin nunca convergeria (confirmado
        en pruebas reales: se probaron 14 subconjuntos y ninguno coincidio
        exacto con la causa base). Alcanza con que TODOS los problemas de
        la causa base sigan apareciendo (aunque haya otros de yapa): eso
        confirma que el culpable original segui ahi. #>
    if ($CausaBase -match '^\S+:\s') {
        foreach ($entrada in ($CausaBase -split '\s*\|\s*')) {
            if (-not $Causa.Contains($entrada)) { return $false }
        }
        return $true
    }
    $false
}

# ============================================================ dividir en n ===

function Dividir-EnPartes {
    <#  Reparte $Items en $Partes grupos lo mas parejos posible (nunca grupos
        vacios). Devuelve un array de arrays. #>
    param([Parameter(Mandatory = $true)][array]$Items, [Parameter(Mandatory = $true)][int]$Partes)
    $total = $Items.Count
    if ($Partes -gt $total) { $Partes = $total }
    $base = [Math]::Floor($total / $Partes)
    $resto = $total % $Partes
    $resultado = New-Object System.Collections.ArrayList
    $i = 0
    for ($p = 0; $p -lt $Partes; $p++) {
        $tam = $base
        if ($p -lt $resto) { $tam++ }
        if ($tam -le 0) { continue }
        [void]$resultado.Add(@($Items[$i..($i + $tam - 1)]))
        $i += $tam
    }
    , @($resultado.ToArray())
}

# ========================================================== nucleo ddmin ===

function Encontrar-MinimoQueFalla {
    <#  Busca los mods culpables partiendo la lista a la mitad: con N mods,
        cada culpable sale en unas log2(N)+1 pruebas (96 mods: ~8 por culpable;
        dos que chocan: ~16). ddmin, en cambio, con dos culpables lejos en la
        lista se comia las 40 pruebas sin aislarlos.

        Como funciona: busca el prefijo mas corto de la lista que sigue
        fallando; el ultimo mod de ese prefijo es culpable seguro. Lo fija y
        repite con lo que hay antes, hasta que los fijados solos ya fallan.
        Lo que devuelve SIEMPRE es un conjunto que se vio fallar (aunque se
        acaben las pruebas o el juego falle a veces si y a veces no).

        Mismo contrato que Encontrar-MinimoQueFallaDdmin (abajo), que queda
        por si hace falta. #>
    param(
        [Parameter(Mandatory = $true)][array]$Items,
        [Parameter(Mandatory = $true)][scriptblock]$Probar,
        [int]$MaxIntentos = 40
    )
    $fijos = @()
    $resto = @($Items)
    $intentos = 0
    $agotado = $false
    # Invariante: @($fijos) + @($resto) falla (se probo, o es la lista entera).
    while ($resto.Count -gt 0) {
        $lo = 0
        $hi = $resto.Count - 1
        while ($lo -lt $hi) {
            if ($intentos -ge $MaxIntentos) { $agotado = $true; break }
            $mitad = [int][Math]::Floor(($lo + $hi) / 2)
            $intentos++
            if (& $Probar @(@($fijos) + @($resto[0..$mitad]))) { $hi = $mitad } else { $lo = $mitad + 1 }
        }
        if ($agotado) {
            $resto = @($resto[0..$hi])
            break
        }
        $fijos = @(@($fijos) + $resto[$lo])
        $resto = @(if ($lo -gt 0) { $resto[0..($lo - 1)] })
        if ($resto.Count -eq 0) { break }
        if ($intentos -ge $MaxIntentos) { $agotado = $true; break }
        $intentos++
        if (& $Probar @($fijos)) { $resto = @(); break }
    }
    # Sin coma: ver la nota del final de Encontrar-MinimoQueFallaDdmin.
    [pscustomobject]@{ Minimo = @(@($fijos) + @($resto)); Completo = -not $agotado; Intentos = $intentos }
}

function Encontrar-MinimoQueFallaDdmin {
    <#  Delta debugging (algoritmo ddmin de Zeller). $Items es el conjunto
        completo que ya sabemos que falla. $Probar es un scriptblock que
        recibe un subconjunto (array de strings) y devuelve $true si ESE
        subconjunto reproduce el mismo fallo, $false si no (ya sea porque
        anda bien o porque da un error distinto).

        Devuelve el subconjunto minimo encontrado: si le sacas cualquier
        elemento mas dejaria de fallar (o pasaria a fallar por otra cosa).

        $MaxIntentos es una cota DURA de cuantas veces se llama a $Probar
        (o sea, cuantas veces se abre Minecraft): confirmado en pruebas
        reales que si el modpack tiene mods reales muy interdependientes,
        sacar casi cualquier subconjunto dispara un fallo de dependencia
        DISTINTO antes de reproducir el original -ddmin nunca encuentra
        con que reducir y, sin este limite, se quedaria abriendo Minecraft
        para siempre (esto fue justo lo que lleno la PC de instancias la
        primera vez). Al llegar al limite, devuelve lo mejor que tenia
        hasta ese momento (Completo=$false) en vez de seguir sin parar. #>
    param(
        [Parameter(Mandatory = $true)][array]$Items,
        [Parameter(Mandatory = $true)][scriptblock]$Probar,
        [int]$MaxIntentos = 40
    )
    $actual = @($Items)
    $partes = 2
    $intentos = 0
    $agotado = $false
    while ($actual.Count -ge 2) {
        $grupos = Dividir-EnPartes -Items $actual -Partes $partes
        $reducido = $false

        foreach ($g in $grupos) {
            if ($intentos -ge $MaxIntentos) { $agotado = $true; break }
            $intentos++
            if (& $Probar $g) {
                $actual = @($g)
                $partes = 2
                $reducido = $true
                break
            }
        }
        if ($agotado) { break }
        if ($reducido) { continue }

        foreach ($g in $grupos) {
            $complemento = @($actual | Where-Object { $g -notcontains $_ })
            if ($complemento.Count -eq 0) { continue }
            if ($intentos -ge $MaxIntentos) { $agotado = $true; break }
            $intentos++
            if (& $Probar $complemento) {
                $actual = $complemento
                $partes = [Math]::Max($partes - 1, 2)
                $reducido = $true
                break
            }
        }
        if ($agotado) { break }
        if ($reducido) { continue }

        if ($partes -lt $actual.Count) {
            $partes = [Math]::Min($partes * 2, $actual.Count)
        } else {
            break
        }
    }
    # OJO: a diferencia de un "return" por el pipeline, asignar una propiedad
    # de un pscustomobject NO desarma un array de un solo elemento, asi que
    # aca NO va la coma (usarla anidaria el array adentro de otro array).
    [pscustomobject]@{ Minimo = @($actual); Completo = -not $agotado; Intentos = $intentos }
}

# ==================================================== probar de verdad ===

function Acomodar-Mods {
    <#  Deja SOLO los mods de $ModsActivos dentro de la carpeta mods\; el
        resto se guarda, sin borrar nada, en $CarpetaCuarentena. #>
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$ModsActivos,
        [Parameter(Mandatory = $true)][string[]]$TodosLosMods,
        [Parameter(Mandatory = $true)][string]$CarpetaMods,
        [Parameter(Mandatory = $true)][string]$CarpetaCuarentena
    )
    foreach ($nombre in $TodosLosMods) {
        $enMods = Join-Path $CarpetaMods $nombre
        $enCuarentena = Join-Path $CarpetaCuarentena $nombre
        if ($ModsActivos -contains $nombre) {
            if ((Test-Path -LiteralPath $enCuarentena) -and -not (Test-Path -LiteralPath $enMods)) {
                Move-Item -LiteralPath $enCuarentena -Destination $enMods -Force
            }
        } else {
            if ((Test-Path -LiteralPath $enMods) -and -not (Test-Path -LiteralPath $enCuarentena)) {
                Move-Item -LiteralPath $enMods -Destination $enCuarentena -Force
            }
        }
    }
}

function Probar-Combinacion {
    <#  Deja SOLO los mods de $ModsActivos dentro de la carpeta mods\
        (el resto se guarda, sin borrar nada, en $CarpetaCuarentena) y abre
        el juego para ver si crashea. No usa Abrir-Juego de jugar.ps1 a
        proposito: aca no queremos que tire una excepcion ni que deje el
        juego abierto -son docenas de intentos automaticos, sin nadie
        mirando-, asi que esta version SIEMPRE mata el proceso al terminar
        la prueba y devuelve el resultado en vez de tirar error. #>
    param(
        [Parameter(Mandatory = $true)][string[]]$ModsActivos,
        [Parameter(Mandatory = $true)][string[]]$TodosLosMods,
        [Parameter(Mandatory = $true)][string]$CarpetaMods,
        [Parameter(Mandatory = $true)][string]$CarpetaCuarentena,
        [Parameter(Mandatory = $true)][string]$JavaExe,
        [Parameter(Mandatory = $true)]$Comando,
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [Parameter(Mandatory = $true)][int]$SegundosEspera
    )

    Acomodar-Mods -ModsActivos $ModsActivos -TodosLosMods $TodosLosMods -CarpetaMods $CarpetaMods -CarpetaCuarentena $CarpetaCuarentena
    Apartar-LogAnterior -CarpetaJuego $CarpetaJuego

    $carpetaCrash = Join-Path $CarpetaJuego 'crash-reports'
    $antes = @()
    if (Test-Path -LiteralPath $carpetaCrash) { $antes = @(Get-ChildItem -LiteralPath $carpetaCrash -Filter '*.txt' -ErrorAction SilentlyContinue) }

    $todosLosArgumentos = @($Comando.JvmArgs) + @($Comando.MainClass) + @($Comando.GameArgs)
    $logOut = Join-Path $env:TEMP 'doctor-modpack-salida.txt'
    $logErr = Join-Path $env:TEMP 'doctor-modpack-error.txt'
    $proceso = Start-Process -FilePath (Obtener-JavaSinConsola -JavaExe $JavaExe) -ArgumentList (ConvertTo-LineaDeArgumentos $todosLosArgumentos) -WorkingDirectory $CarpetaJuego `
        -PassThru -RedirectStandardOutput $logOut -RedirectStandardError $logErr
    # Sin guardar el handle ahora, Windows PowerShell deja ExitCode vacio
    # cuando el proceso termina (se lanzo sin -Wait).
    [void]$proceso.Handle

    <#  Se mira el log mientras abre en vez de esperar a ciegas: con un pack
        grande el juego tarda casi un minuto en abrir y 20 s fijos no
        alcanzaban -una dependencia faltante recien se ve a los ~15 s y el
        crash report a los ~20 s, y dio "NO crashea" en una prueba real
        (30/09/2026)-. Corta antes si ya fallo, o si ya termino de abrir
        ("Game took N seconds to start" lo escribe ModernFix, que esta en el
        pack; sin el, espera $SegundosEspera completos). Si el fallo se ve
        primero en el log, espera un poco al crash report: la causa que sale
        de ahi es la misma en todos los intentos, y Es-MismaFalla depende de
        eso. #>
    $rutaLogJuego = Join-Path $CarpetaJuego 'logs\latest.log'
    $esperado = 0
    $falloVistoEn = -1
    while ($esperado -lt $SegundosEspera -and -not $proceso.HasExited) {
        Start-Sleep -Seconds 1
        $esperado++
        if ($esperado % 2) { continue }
        if (Buscar-CrashNuevo -CarpetaCrash $carpetaCrash -Antes $antes) { break }
        if ($falloVistoEn -lt 0) {
            if (Buscar-FalloCargaModsEnLogs -CarpetaJuego $CarpetaJuego) { $falloVistoEn = $esperado; continue }
            if ((Test-Path -LiteralPath $rutaLogJuego) -and (Select-String -LiteralPath $rutaLogJuego -Pattern 'Game took [\d.]+ seconds to start' -Quiet)) { break }
        } elseif ($esperado - $falloVistoEn -ge 15) {
            break
        }
    }

    if (-not $proceso.HasExited) {
        <#  OJO: antes de matarlo hay que revisar si ya fallo -aunque el
            proceso siga vivo-. Confirmado en pruebas reales: NeoForge, ante
            un error de carga de mods, en vez de crashear muestra una
            pantalla de "estos mods tienen problemas" y se queda esperando
            ahi para siempre; el proceso NUNCA se cierra solo, sin importar
            cuanto se espere. Sin este chequeo, esos casos (duplicados,
            dependencias faltantes, versiones incompatibles - de los mas
            comunes en un modpack roto) jamas se hubieran detectado. #>
        $crashNuevo = Buscar-CrashNuevo -CarpetaCrash $carpetaCrash -Antes $antes
        $causa = $null
        if ($crashNuevo) { $causa = Extraer-CausaCrash -RutaCrash $crashNuevo.FullName }
        if (-not $causa) { $causa = Buscar-FalloCargaModsEnLogs -CarpetaJuego $CarpetaJuego }
        if ($causa) { $causa = Completar-CausaConLog -Causa $causa -CarpetaJuego $CarpetaJuego }

        Matar-ArbolProceso -Id $proceso.Id
        Start-Sleep -Seconds 2
        Cerrar-CrashAssistant -CarpetaJuego $CarpetaJuego

        if ($causa) { return @{ Crashea = $true; Causa = $causa; RutaCrash = $(if ($crashNuevo) { $crashNuevo.FullName } else { $null }) } }
        return @{ Crashea = $false; Causa = $null; RutaCrash = $null }
    }

    Matar-ArbolProceso -Id $proceso.Id
    Start-Sleep -Seconds 2
    Cerrar-CrashAssistant -CarpetaJuego $CarpetaJuego

    $crashNuevo = Buscar-CrashNuevo -CarpetaCrash $carpetaCrash -Antes $antes
    if (-not $crashNuevo -and $proceso.ExitCode -eq 0) { return @{ Crashea = $false; Causa = $null; RutaCrash = $null } }

    $causa = $null
    if ($crashNuevo) { $causa = Extraer-CausaCrash -RutaCrash $crashNuevo.FullName }
    if (-not $causa) { $causa = Obtener-CausaDeLogs -Rutas @($logErr, $logOut) }
    $causa = Completar-CausaConLog -Causa $causa -CarpetaJuego $CarpetaJuego
    # NeoForge no encontro el juego base: no es un mod (ver BaseFalta en Abrir-Juego).
    $texto = (@($logErr, $logOut) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | ForEach-Object { Get-Content -LiteralPath $_ -Tail 80 -ErrorAction SilentlyContinue }) -join "`n"
    $baseFalta = [bool]($texto -match "DisplayWindow\.updateModuleReads|Mod ID: '(minecraft|neoforge)', Requested by: .*Actual version: '\[MISSING\]'")
    return @{ Crashea = $true; Causa = $causa; RutaCrash = $(if ($crashNuevo) { $crashNuevo.FullName } else { $null }); BaseFalta = $baseFalta }
}

# ================================================= entrar al servidor ===

function Probar-Conexion {
    <#  Abre el juego con $ModsActivos y lo hace entrar directo al servidor
        (quick play), igual que un amigo que aprieta "Unirse". Solo cuenta
        como que entro si el propio chat del juego muestra que este jugador
        se unio; si lo echan, no conecta, crashea o no termina de entrar en
        $SegundosMaximo, cuenta como que NO entra. Siempre cierra el juego
        al terminar. #>
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$ModsActivos,
        [Parameter(Mandatory = $true)][string[]]$TodosLosMods,
        [Parameter(Mandatory = $true)][string]$CarpetaMods,
        [Parameter(Mandatory = $true)][string]$CarpetaCuarentena,
        [Parameter(Mandatory = $true)][string]$JavaExe,
        [Parameter(Mandatory = $true)]$Comando,
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [Parameter(Mandatory = $true)][string]$Direccion,
        [Parameter(Mandatory = $true)][string]$NombreJugador,
        [int]$SegundosMaximo = 240
    )

    Acomodar-Mods -ModsActivos $ModsActivos -TodosLosMods $TodosLosMods -CarpetaMods $CarpetaMods -CarpetaCuarentena $CarpetaCuarentena
    Apartar-LogAnterior -CarpetaJuego $CarpetaJuego

    $carpetaCrash = Join-Path $CarpetaJuego 'crash-reports'
    $antes = @()
    if (Test-Path -LiteralPath $carpetaCrash) { $antes = @(Get-ChildItem -LiteralPath $carpetaCrash -Filter '*.txt' -ErrorAction SilentlyContinue) }

    $todosLosArgumentos = @($Comando.JvmArgs) + @($Comando.MainClass) + @($Comando.GameArgs) + @('--quickPlayMultiplayer', $Direccion)
    $proceso = Start-Process -FilePath (Obtener-JavaSinConsola -JavaExe $JavaExe) -ArgumentList (ConvertTo-LineaDeArgumentos $todosLosArgumentos) -WorkingDirectory $CarpetaJuego `
        -PassThru -RedirectStandardOutput (Join-Path $env:TEMP 'doctor-conexion-salida.txt') -RedirectStandardError (Join-Path $env:TEMP 'doctor-conexion-error.txt')
    [void]$proceso.Handle

    $rutaLog = Join-Path $CarpetaJuego 'logs\latest.log'
    <#  "Loaded N advancements" lo escribe el propio cliente (vanilla) recien
        cuando ya esta adentro del mundo -confirmado en una entrada real el
        30/09/2026-. El chat NO sirve: el servidor no le manda al que entra
        su propio "se unio a la partida". Despues de verlo se sigue mirando
        un rato por si crashea recien adentro. #>
    $marcaEntro = '^\[.*(Loaded \d+ advancements|\[CHAT\])'
    $entroEn = -1
    <#  Solo en lineas propias del log (empiezan con "[fecha]"): el volcado de
        un crash report tambien cae en el log y trae palabras como
        "incompatible" (lista de resource packs) que no tienen nada que ver
        con la conexion -dio un falso motivo en una prueba real-. #>
    $marcaFallo = '^\[.*(Couldn''t connect to server|Disconnected from server|Client disconnected|Connection (lost|refused|timed out)|Mod rejections)'
    # Crash al entrar al mundo (confirmado el 30/09/2026: Iris 1.8.12 con
    # Sodium 0.8.13 revienta justo al cargar el mundo, despues de conectar).
    $marcaCrash = '^\[.*(Unreported exception thrown|Preparing crash report)'
    $crashVistoEn = -1
    $resultado = $null
    $esperado = 0
    try {
        while (-not $resultado -and $esperado -lt $SegundosMaximo) {
            Start-Sleep -Seconds 2
            $esperado += 2
            # Si se cerro solo, casi siempre es porque crasheo (el crash de
            # Iris del 30/09 cierra el juego): se mira el crash report igual.
            $seCerro = $proceso.HasExited
            if ($seCerro) { Start-Sleep -Seconds 2 }

            $crashNuevo = Buscar-CrashNuevo -CarpetaCrash $carpetaCrash -Antes $antes
            $causa = $null
            if ($crashNuevo) { $causa = Extraer-CausaCrash -RutaCrash $crashNuevo.FullName }
            if (-not $causa) { $causa = Buscar-FalloCargaModsEnLogs -CarpetaJuego $CarpetaJuego }
            if ($causa) { $causa = Completar-CausaConLog -Causa $causa -CarpetaJuego $CarpetaJuego }
            if ($causa) {
                $resultado = @{ Entra = $false; Motivo = "El juego crasheó: $causa"; Causa = $causa; RutaCrash = $(if ($crashNuevo) { $crashNuevo.FullName } else { $null }) }
                break
            }
            if ($seCerro) { $resultado = @{ Entra = $false; Motivo = 'El juego se cerró antes de terminar de entrar al servidor.' }; break }

            if (-not (Test-Path -LiteralPath $rutaLog)) { continue }
            $lineas = @(Get-Content -LiteralPath $rutaLog -Encoding UTF8 -ErrorAction SilentlyContinue)
            $desde = -1
            for ($i = 0; $i -lt $lineas.Count; $i++) { if ($lineas[$i] -match 'ConnectScreen') { $desde = $i; break } }
            if ($desde -lt 0) { continue }
            $despues = @($lineas[$desde..($lineas.Count - 1)])
            if ($entroEn -lt 0 -and @($despues | Where-Object { $_ -match $marcaEntro }).Count) { $entroEn = $esperado }
            if ($crashVistoEn -lt 0 -and @($despues | Where-Object { $_ -match $marcaCrash }).Count) { $crashVistoEn = $esperado }
            if ($crashVistoEn -ge 0) {
                # El crash report tarda unos segundos en guardarse; de ahi
                # sale la causa buena (la de la vuelta siguiente, arriba).
                if ($esperado - $crashVistoEn -ge 20) { $resultado = @{ Entra = $false; Motivo = 'El juego crasheó al entrar al servidor (sin crash report).' } }
                continue
            }
            $fallo = @($despues | Select-Object -Skip 1 | Where-Object { $_ -match $marcaFallo }) | Select-Object -First 1
            if ($fallo) {
                $texto = ($fallo -replace '^\[[^\]]*\]\s*\[[^\]]*\]\s*\[[^\]]*\]:\s*', '').Trim()
                $resultado = @{ Entra = $false; Motivo = "El servidor no lo dejó entrar: $texto" }
                break
            }
            if ($entroEn -ge 0 -and $esperado - $entroEn -ge 15) { $resultado = @{ Entra = $true; Motivo = $null } }
        }
    } finally {
        Matar-ArbolProceso -Id $proceso.Id
        Start-Sleep -Seconds 2
        Cerrar-CrashAssistant -CarpetaJuego $CarpetaJuego
    }
    if (-not $resultado) { $resultado = @{ Entra = $false; Motivo = "No terminó de entrar al servidor en $SegundosMaximo segundos." } }
    # Siempre las mismas claves: con Set-StrictMode, leer una que falta tira error.
    foreach ($clave in @('Causa', 'RutaCrash')) { if (-not $resultado.ContainsKey($clave)) { $resultado[$clave] = $null } }
    $resultado
}

function Leer-ModIdsDeToml {
    <#  Los modId de las secciones [[mods]] de un mods.toml (no los de
        [[dependencies.x]]). #>
    param([string]$Texto)
    $ids = @()
    $enMods = $false
    foreach ($linea in ([string]$Texto -split "`r?`n")) {
        if ($linea -match '^\s*\[\[\s*mods\s*\]\]') { $enMods = $true; continue }
        if ($linea -match '^\s*\[') { $enMods = $false; continue }
        if ($enMods -and $linea -match '^\s*modId\s*=\s*"([^"]+)"') { $ids += $Matches[1] }
    }
    $ids
}

function Leer-ModIdsDeJar {
    <#  Los modId que declara un .jar (META-INF/neoforge.mods.toml, o
        mods.toml en los Forge viejos). Devuelve @() si no puede leerlo. #>
    param([Parameter(Mandatory = $true)][string]$RutaJar)
    Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
    $ids = @()
    try {
        $zip = [System.IO.Compression.ZipFile]::OpenRead($RutaJar)
        try {
            foreach ($nombre in @('META-INF/neoforge.mods.toml', 'META-INF/mods.toml')) {
                $entrada = $zip.GetEntry($nombre)
                if (-not $entrada) { continue }
                $lector = New-Object System.IO.StreamReader($entrada.Open())
                try { $texto = $lector.ReadToEnd() } finally { $lector.Dispose() }
                $ids = @(Leer-ModIdsDeToml -Texto $texto)
                break
            }
        } finally { $zip.Dispose() }
    } catch {}
    $ids
}

function Leer-TomlsAdentroDeJar {
    <#  Los mods.toml de los jars que trae adentro (META-INF/jarjar o
        META-INF/jars). Kotlin for Forge no tiene mods.toml propio: su
        "kotlinforforge" esta en kffmod, adentro; y clockwork trae a kelvin,
        que necesita Kotlin sin que clockwork lo diga. Sin esto al partir el
        pack Kotlin quedaba afuera (31/10/2026: cada prueba fallaba por
        "needs language provider kotlinforforge" en vez del crash original). #>
    param([Parameter(Mandatory = $true)][string]$RutaJar)
    Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
    $ids = @()
    try {
        $zip = [System.IO.Compression.ZipFile]::OpenRead($RutaJar)
        try {
            foreach ($e in @($zip.Entries | Where-Object { $_.FullName -like 'META-INF/*.jar' -and $_.Length -lt 64MB })) {
                $ms = New-Object System.IO.MemoryStream
                try {
                    $s = $e.Open(); try { $s.CopyTo($ms) } finally { $s.Dispose() }
                    $ms.Position = 0
                    $z2 = New-Object System.IO.Compression.ZipArchive($ms)
                    try {
                        foreach ($nombre in @('META-INF/neoforge.mods.toml', 'META-INF/mods.toml')) {
                            $entrada = $z2.GetEntry($nombre)
                            if (-not $entrada) { continue }
                            $lector = New-Object System.IO.StreamReader($entrada.Open())
                            try { $ids += , $lector.ReadToEnd() } finally { $lector.Dispose() }
                            break
                        }
                    } finally { $z2.Dispose() }
                } catch {} finally { $ms.Dispose() }
            }
        } finally { $zip.Dispose() }
    } catch {}
    $ids
}

# ============================================== dependencias entre mods ===

$ModIdsNoMods = @('minecraft', 'neoforge', 'forge', 'fml', 'java', 'javafml', 'c', 'mixinextras', '(unknown)')

function Leer-RequeridosDeJar {
    <#  Los modId que un .jar declara como OBLIGATORIOS en su mods.toml
        ([[dependencies.x]] con type="required", o mandatory=true en los
        Forge viejos), menos los que son solo del servidor. Sin minecraft,
        neoforge ni java. @() si no puede leerlo. #>
    param([Parameter(Mandatory = $true)][string]$RutaJar)
    Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
    $requeridos = @()
    try {
        $zip = [System.IO.Compression.ZipFile]::OpenRead($RutaJar)
        try {
            foreach ($nombre in @('META-INF/neoforge.mods.toml', 'META-INF/mods.toml')) {
                $entrada = $zip.GetEntry($nombre)
                if (-not $entrada) { continue }
                $lector = New-Object System.IO.StreamReader($entrada.Open())
                try { $texto = $lector.ReadToEnd() } finally { $lector.Dispose() }
                $secciones = New-Object System.Collections.Generic.List[hashtable]
                # modLoader = "kotlinforforge": ese cargador de lenguaje es otro
                # mod y sin el no arranca, aunque no figure en [[dependencies]].
                if ($texto -match '(?m)^\s*modLoader\s*=\s*"([^"]+)"' -and @('javafml', 'lowcodefml', 'mclanguage') -notcontains $Matches[1].ToLower()) {
                    $secciones.Add(@{ Id = $Matches[1]; Obligatorio = $true; Lado = 'BOTH' })
                }
                $actual = $null
                foreach ($linea in ($texto -split "`r?`n")) {
                    if ($linea -match '^\s*\[') {
                        $actual = $null
                        if ($linea -match '^\s*\[\[\s*dependencies\.') {
                            # En neoforge.mods.toml, sin "type" es obligatoria.
                            $actual = @{ Id = $null; Obligatorio = ($nombre -eq 'META-INF/neoforge.mods.toml'); Lado = 'BOTH' }
                            $secciones.Add($actual)
                        }
                        continue
                    }
                    if (-not $actual) { continue }
                    $l = $linea -replace '#.*$', ''
                    if ($l -match '^\s*modId\s*=\s*"([^"]+)"') { $actual.Id = $Matches[1] }
                    elseif ($l -match '^\s*type\s*=\s*"([^"]+)"') { $actual.Obligatorio = ($Matches[1] -ieq 'required') }
                    elseif ($l -match '^\s*mandatory\s*=\s*(true|false)') { $actual.Obligatorio = ($Matches[1] -eq 'true') }
                    elseif ($l -match '^\s*side\s*=\s*"([^"]+)"') { $actual.Lado = $Matches[1].ToUpper() }
                }
                $requeridos = @($secciones | Where-Object { $_.Id -and $_.Obligatorio -and $_.Lado -ne 'SERVER' } | ForEach-Object { $_.Id })
                break
            }
        } finally { $zip.Dispose() }
    } catch {}
    @($requeridos | Where-Object { $_ -and $ModIdsNoMods -notcontains $_.ToLower() } | Select-Object -Unique)
}

function Armar-GrafoDependencias {
    <#  Quien necesita a quien, entre los .jar de $Jars (buscados en
        $Carpetas). Si al probar una combinacion falta la dependencia de un
        mod, NeoForge da OTRO error ("falta tal mod") y la busqueda por
        partes nunca reproduce el original: el 02/10/2026, con 96 mods, se
        probaron 41 combinaciones y no se aislo nada. Con esto, cada prueba
        lleva tambien lo que sus mods necesitan. #>
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Jars,
        [Parameter(Mandatory = $true)][string[]]$Carpetas
    )
    $jarPorId = @{}
    $pideIds = @{}
    $adentro = @{}
    foreach ($jar in $Jars) {
        $ruta = $null
        foreach ($c in $Carpetas) { $r = Join-Path $c $jar; if (Test-Path -LiteralPath $r) { $ruta = $r; break } }
        if (-not $ruta) { $pideIds[$jar] = @(); continue }
        foreach ($id in @(Leer-ModIdsDeJar -RutaJar $ruta)) { if (-not $jarPorId.ContainsKey($id)) { $jarPorId[$id] = $jar } }
        $adentro[$jar] = $ruta
        $pideIds[$jar] = @(Leer-RequeridosDeJar -RutaJar $ruta)
    }
    # Lo que viene adentro de otro jar cuenta solo si ningun jar lo da por si
    # mismo; y el cargador de lenguaje que pida lo necesita el de afuera.
    foreach ($jar in @($adentro.Keys)) {
        foreach ($toml in @(Leer-TomlsAdentroDeJar -RutaJar $adentro[$jar])) {
            foreach ($id in @(Leer-ModIdsDeToml -Texto $toml)) {
                if ($id -and $ModIdsNoMods -notcontains $id.ToLower() -and -not $jarPorId.ContainsKey($id)) { $jarPorId[$id] = $jar }
            }
            if ($toml -match '(?m)^\s*modLoader\s*=\s*"([^"]+)"' -and @('javafml', 'lowcodefml', 'mclanguage') -notcontains $Matches[1].ToLower()) {
                $pideIds[$jar] = @(@($pideIds[$jar]) + $Matches[1] | Select-Object -Unique)
            }
        }
    }
    $necesita = @{}
    foreach ($jar in $Jars) {
        $necesita[$jar] = @(@($pideIds[$jar]) | ForEach-Object { if ($jarPorId.ContainsKey($_)) { $jarPorId[$_] } } |
            Where-Object { $_ -and $_ -ne $jar } | Select-Object -Unique)
    }
    @{ Necesita = $necesita; JarPorId = $jarPorId }
}

function Sumar-Dependencias {
    <#  $Jars mas todo lo que necesitan (y lo que necesitan esos, etc.). #>
    param([Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Jars, $Grafo)
    if (-not $Grafo) { return @($Jars) }
    $resultado = New-Object System.Collections.Generic.List[string]
    $vistos = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $pendientes = New-Object System.Collections.Generic.Queue[string]
    foreach ($j in $Jars) { if ($vistos.Add($j)) { $resultado.Add($j); $pendientes.Enqueue($j) } }
    while ($pendientes.Count) {
        $j = $pendientes.Dequeue()
        if (-not $Grafo.Necesita.ContainsKey($j)) { continue }
        foreach ($d in @($Grafo.Necesita[$j])) { if ($vistos.Add($d)) { $resultado.Add($d); $pendientes.Enqueue($d) } }
    }
    @($resultado.ToArray())
}

function Buscar-Dependientes {
    <#  Los mods de $Universo (fuera de $Jars) que no pueden andar sin
        alguno de $Jars, directa o indirectamente: si se aparta un mod, esos
        se tienen que apartar con el (si no, NeoForge frena por la
        dependencia que falta). #>
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Jars,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Universo,
        $Grafo
    )
    if (-not $Grafo -or -not @($Jars).Count) { return @() }
    $fuera = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($j in $Jars) { [void]$fuera.Add($j) }
    $dependientes = New-Object System.Collections.Generic.List[string]
    do {
        $sumo = $false
        foreach ($u in $Universo) {
            if ($fuera.Contains($u) -or -not $Grafo.Necesita.ContainsKey($u)) { continue }
            if (@($Grafo.Necesita[$u] | Where-Object { $fuera.Contains($_) }).Count) {
                [void]$fuera.Add($u); $dependientes.Add($u); $sumo = $true
            }
        }
    } while ($sumo)
    @($dependientes.ToArray())
}

$IndiceDeClasesCache = $null

function Armar-IndiceDeClases {
    <#  Que .jar trae cada paquete de clases ("dev/worldgen/lithostitched/api"),
        cada archivo de Mixin ("mixin:flerovium.mixins.json") y cada modId que
        viene ADENTRO de otro .jar ("modid:apollib", jar-in-jar de
        META-INF/jarjar; esas clases cuentan como del .jar de afuera). Con
        esto un "le falta la clase X" se traduce en "le falta el mod Y". #>
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Jars,
        [Parameter(Mandatory = $true)][string[]]$Carpetas
    )
    Add-Type -AssemblyName System.IO.Compression -ErrorAction SilentlyContinue
    Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
    $indice = @{}
    $leer = {
        param([System.IO.Compression.ZipArchive]$zip, [string]$jar, [int]$nivel)
        foreach ($e in $zip.Entries) {
            $n = $e.FullName
            if ($n.EndsWith('.class')) {
                $i = $n.LastIndexOf('/')
                if ($i -gt 0) { $paquete = $n.Substring(0, $i); if (-not $indice.ContainsKey($paquete)) { $indice[$paquete] = $jar } }
            } elseif ($n.IndexOf('/') -lt 0 -and $n -match 'mixin.*\.json$') {
                if (-not $indice.ContainsKey("mixin:$n")) { $indice["mixin:$n"] = $jar }
            } elseif ($nivel -gt 0 -and $n -match '^META-INF/(neoforge\.)?mods\.toml$') {
                $lector = New-Object System.IO.StreamReader($e.Open())
                try { $texto = $lector.ReadToEnd() } finally { $lector.Dispose() }
                foreach ($id in @(Leer-ModIdsDeToml -Texto $texto)) { if (-not $indice.ContainsKey("modid:$id")) { $indice["modid:$id"] = $jar } }
            } elseif ($nivel -lt 2 -and $n -like 'META-INF/jarjar/*.jar') {
                $memoria = New-Object System.IO.MemoryStream
                try {
                    $flujo = $e.Open()
                    try { $flujo.CopyTo($memoria) } finally { $flujo.Dispose() }
                    $memoria.Position = 0
                    $interno = New-Object System.IO.Compression.ZipArchive($memoria)
                    try { & $leer $interno $jar ($nivel + 1) } finally { $interno.Dispose() }
                } catch {} finally { $memoria.Dispose() }
            }
        }
    }
    foreach ($jar in @($Jars)) {
        $ruta = $null
        foreach ($c in $Carpetas) { $r = Join-Path $c $jar; if (Test-Path -LiteralPath $r) { $ruta = $r; break } }
        if (-not $ruta) { continue }
        try {
            $zip = [System.IO.Compression.ZipFile]::OpenRead($ruta)
            try { & $leer $zip $jar 0 } finally { $zip.Dispose() }
        } catch {}
    }
    $indice
}

function Obtener-IndiceDeClases {
    <#  El indice de Armar-IndiceDeClases, armado una sola vez por corrida
        (recorrer todos los .jar tarda unos segundos). #>
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Jars,
        [Parameter(Mandatory = $true)][string[]]$Carpetas
    )
    if ($null -eq $script:IndiceDeClasesCache) {
        try { $script:IndiceDeClasesCache = Armar-IndiceDeClases -Jars $Jars -Carpetas $Carpetas }
        catch { Escribir-Log "No pude armar el indice de clases: $($_.Exception.Message)"; $script:IndiceDeClasesCache = @{} }
    }
    $script:IndiceDeClasesCache
}

function Buscar-JarDeClase {
    <#  El .jar que trae esa clase (dev.worldgen.lithostitched.api.X), por su
        paquete o, si no esta, por el paquete de arriba (minimo 3 partes:
        "net.minecraft" solo no dice nada). $null si ninguno la trae. #>
    param([Parameter(Mandatory = $true)]$Indice, [string]$Clase)
    if (-not $Clase) { return $null }
    $partes = @($Clase -split '\.')
    for ($n = $partes.Count - 1; $n -ge 3; $n--) {
        $paquete = ($partes[0..($n - 1)] -join '/')
        if ($Indice.ContainsKey($paquete)) { return $Indice[$paquete] }
    }
    $null
}

function Leer-ClasesFaltantesDeCausa {
    <#  De una causa "tectonic: le falta la clase X (mixin m.json) | ...",
        la lista de { ModId; Clase; Mixin }. #>
    param([string]$Causa)
    if (-not $Causa) { return @() }
    $lista = @()
    foreach ($e in ($Causa -split '\s*\|\s*')) {
        if ($e -notmatch '^([a-z0-9_\-]+): le falta la clase (\S+)(?: \(mixin ([^)]+)\))?') { continue }
        $lista += @{ ModId = $Matches[1]; Clase = $Matches[2]; Mixin = $(if ($Matches.ContainsKey(3)) { $Matches[3] } else { $null }) }
    }
    $lista
}

function Aprender-DependenciasOcultas {
    <#  Hay mods que necesitan a otro sin declararlo en su mods.toml (vistos
        el 03/10/2026: Flerovium usa Sodium, Ace's Spell Utils usa Iron's
        Spells). Al probar una combinacion sin el otro, fallan con un error
        que no tiene nada que ver con el que se busca, y la busqueda por
        partes se desvia. Si una prueba fallo porque a un mod le falta una
        clase que trae otro mod del pack que quedo afuera de esa prueba, se
        anota en el grafo que lo necesita (asi las proximas lo llevan, y al
        apartarlo se aparta con el). Devuelve cuantas anoto. #>
    param(
        [string]$Causa,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Activos,
        $Grafo,
        [Parameter(Mandatory = $true)]$Indice
    )
    if (-not $Causa -or -not $Grafo) { return 0 }
    $nuevas = 0
    foreach ($f in @(Leer-ClasesFaltantesDeCausa -Causa $Causa)) {
        $proveedor = Buscar-JarDeClase -Indice $Indice -Clase $f.Clase
        if (-not $proveedor -or @($Activos) -contains $proveedor) { continue }
        # Si es un Mixin, el que lo necesita es el del Mixin (el modId que
        # nombra NeoForge es el que estaba cargando cuando reviento).
        $necesitado = $null
        if ($f.Mixin -and $Indice.ContainsKey("mixin:$($f.Mixin)")) { $necesitado = $Indice["mixin:$($f.Mixin)"] }
        elseif ($Grafo.JarPorId.ContainsKey($f.ModId)) { $necesitado = $Grafo.JarPorId[$f.ModId] }
        if (-not $necesitado -or $necesitado -eq $proveedor) { continue }
        if (-not $Grafo.Necesita.ContainsKey($necesitado)) { $Grafo.Necesita[$necesitado] = @() }
        if (@($Grafo.Necesita[$necesitado]) -contains $proveedor) { continue }
        $Grafo.Necesita[$necesitado] = @(@($Grafo.Necesita[$necesitado]) + $proveedor)
        Info "Aprendí que $necesitado necesita $proveedor (no lo declara: le faltaba $($f.Clase))."
        $nuevas++
    }
    $nuevas
}

function Afinar-SiEsLibreria {
    <#  Cada prueba de la busqueda por partes lleva lo que sus mods
        necesitan: si el minimo que quedo es un mod que usa una libreria,
        la culpa puede ser de la libreria (la trae cualquier mod que la
        use). Prueba cada libreria sola (con lo que ella necesita); si con
        una sola ya falla igual, la culpable es esa. Hasta 4 librerias. #>
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Minimo,
        $Grafo,
        [Parameter(Mandatory = $true)][scriptblock]$Probar
    )
    $librerias = @(Sumar-Dependencias -Jars $Minimo -Grafo $Grafo | Where-Object { $Minimo -notcontains $_ })
    if ($librerias.Count -lt 1 -or $librerias.Count -gt 4) { return @($Minimo) }
    foreach ($l in $librerias) {
        if (& $Probar @($l)) { return @($l) }
    }
    @($Minimo)
}

function Buscar-ModsEnPilaDelCrash {
    <#  El mod en cuyo codigo exploto el juego, segun la pila del crash
        report: en cada "Caused by:" (del mas profundo para afuera) y en la
        excepcion principal, el primer renglon "at ..." que es de un mod del
        pack (por el .jar entre ~[...] o por el "modid@version/"). Asi se vio
        el 02/10/2026: "at TRANSFORMER/spore@2.2.0j/com.Harbinger.Spore...
        ~[spore_1.21.1_2.2.0j_neo.jar...]". Hasta 2 .jar, el mas probable
        primero. #>
    param(
        [Parameter(Mandatory = $true)][string]$RutaCrash,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Candidatos,
        [Parameter(Mandatory = $true)][string]$CarpetaMods
    )
    $lineas = @()
    try { $lineas = @(Get-Content -LiteralPath $RutaCrash -Encoding UTF8 -TotalCount 400 -ErrorAction Stop) } catch { return @() }
    # Solo la primera pila (despues viene el "detailed walkthrough", con
    # pilas de otros hilos y la lista de todos los mods).
    $fin = $lineas.Count
    for ($i = 0; $i -lt $lineas.Count; $i++) { if ($lineas[$i] -match '^A detailed walkthrough') { $fin = $i; break } }
    $bloques = New-Object System.Collections.Generic.List[object]
    $bloque = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $fin; $i++) {
        if ($lineas[$i] -match '^Caused by:') { $bloques.Add($bloque); $bloque = New-Object System.Collections.Generic.List[string] }
        if ($lineas[$i] -match '^\s+at ') { $bloque.Add($lineas[$i]) }
    }
    $bloques.Add($bloque)
    $porNombre = @{}
    foreach ($c in $Candidatos) { $porNombre[$c.ToLower()] = $c }
    $idsCache = @{}
    $encontrados = @()
    for ($b = $bloques.Count - 1; $b -ge 0 -and $encontrados.Count -lt 2; $b--) {
        foreach ($f in $bloques[$b]) {
            $jar = $null
            if ($f -match '~\[([^\]%!]+?\.jar)') {
                $n = $Matches[1].ToLower()
                if ($porNombre.ContainsKey($n)) { $jar = $porNombre[$n] }
            }
            if (-not $jar -and $f -match '^\s+at\s+(?:[A-Za-z_\-]+/)?([a-z0-9_\-]+)@[^/]+/') {
                $id = $Matches[1]
                if ($ModIdsNoMods -contains $id) { continue }
                foreach ($c in $Candidatos) {
                    if (-not $idsCache.ContainsKey($c)) { $idsCache[$c] = @(Leer-ModIdsDeJar -RutaJar (Join-Path $CarpetaMods $c)) }
                    if ($idsCache[$c] -contains $id) { $jar = $c; break }
                }
            }
            if ($jar) {
                if ($encontrados -notcontains $jar) { $encontrados += $jar }
                break
            }
        }
    }
    $encontrados
}

function Buscar-ModsPorNamespace {
    <#  Los .jar de los mods nombrados como "modid:algo" en el texto del
        error (ej. "ResourceKey[minecraft:sound_event / spore:bicentennial]"
        -> spore). #>
    param(
        [string]$Causa,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Candidatos,
        [Parameter(Mandatory = $true)][string]$CarpetaMods
    )
    if (-not $Causa) { return @() }
    $ids = @([regex]::Matches($Causa, '(?<![\w.$/])([a-z0-9_\-]{2,}):[a-z0-9_./\-]+') | ForEach-Object { $_.Groups[1].Value } |
        Where-Object { $ModIdsNoMods -notcontains $_ } | Select-Object -Unique)
    if (-not $ids.Count) { return @() }
    $jars = @()
    foreach ($c in $Candidatos) {
        $declarados = Leer-ModIdsDeJar -RutaJar (Join-Path $CarpetaMods $c)
        if (@($declarados | Where-Object { $ids -contains $_ }).Count) { $jars += $c }
    }
    $jars
}

function Buscar-ModsCulpablesEnCrash {
    <#  En un crash de Mixin, el crash report dice que mod metio el cambio
        que revento ("... from mod iris" en una linea "Caused by:" -asi
        aparecio Iris 1.8.12 contra Sodium 0.8.13 el 30/09/2026-). Devuelve
        los .jar de $Candidatos que declaran esos modId (nunca minecraft ni
        neoforge). #>
    param(
        [Parameter(Mandatory = $true)][string]$RutaCrash,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Candidatos,
        [Parameter(Mandatory = $true)][string]$CarpetaMods
    )
    $ids = @()
    try {
        foreach ($linea in (Get-Content -LiteralPath $RutaCrash -Encoding UTF8 -ErrorAction Stop)) {
            if ($linea -notmatch '^Caused by:') { continue }
            foreach ($m in [regex]::Matches($linea, 'from mod ([A-Za-z0-9_\-]+)')) { $ids += $m.Groups[1].Value }
        }
    } catch { return @() }
    $ids = @($ids | Where-Object { $_ -notin @('minecraft', 'neoforge', 'forge', '(unknown)') } | Select-Object -Unique)
    if (-not $ids.Count) { return @() }
    $jars = @()
    foreach ($jar in $Candidatos) {
        $declarados = Leer-ModIdsDeJar -RutaJar (Join-Path $CarpetaMods $jar)
        if (@($declarados | Where-Object { $ids -contains $_ }).Count) { $jars += $jar }
    }
    $jars
}

function Resolver-CrashAlEntrar {
    <#  Para cuando el juego abre bien pero crashea al ENTRAR al servidor
        (el arreglo por partes de arriba solo ve crashes al abrir). Saca el
        mod que el crash report senala y vuelve a probar entrar; si ahora
        entra, ese mod es culpable. Hasta 3 vueltas, por si al sacar uno
        aparece el siguiente. Si al sacarlo el servidor no lo deja entrar
        (lo necesita), no lo cuenta. Los mods tienen que estar en
        mods\ o en la cuarentena (Probar-Conexion los acomoda). #>
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Activos,
        [Parameter(Mandatory = $true)]$Conexion,
        [Parameter(Mandatory = $true)][hashtable]$Parametros
    )
    $culpables = @()
    $causa = $null
    for ($vuelta = 1; $vuelta -le 3; $vuelta++) {
        if ($Conexion.Entra -ne $false -or -not $Conexion.RutaCrash) { break }
        # Los jars de los activos estan en mods\ justo despues del intento.
        $sospechosos = @(Buscar-ModsCulpablesEnCrash -RutaCrash $Conexion.RutaCrash -Candidatos $Activos -CarpetaMods $Parametros.CarpetaMods)
        if (-not $sospechosos.Count) { break }
        Info "El crash al entrar lo provoca: $($sospechosos -join ', '). Pruebo entrar sin eso..."
        $sinEllos = @($Activos | Where-Object { $sospechosos -notcontains $_ })
        $nueva = Comprobar-Entrada -ModsActivos $sinEllos @Parametros
        if ($nueva.Entra -eq $false -and -not $nueva.RutaCrash) { break }   # lo echan: el servidor lo necesita
        if (-not $causa) { $causa = $Conexion.Causa }
        $culpables += $sospechosos
        $Activos = $sinEllos
        $Conexion = $nueva
    }
    @{ Culpables = $culpables; Conexion = $Conexion; Causa = $causa }
}

function Buscar-SospechososAlAbrir {
    <#  Los .jar de $Candidatos que el propio error senala: los modId de un
        fallo de carga de FML ("modid: mensaje | modid: mensaje", ver
        Extraer-ProblemasCargaMods) y los "from mod X" de un crash de Mixin.
        @() si el error no nombra a nadie. #>
    param(
        [string]$Causa,
        [string]$RutaCrash,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Candidatos,
        [Parameter(Mandatory = $true)][string]$CarpetaMods
    )
    $jars = @()
    if ($RutaCrash -and (Test-Path -LiteralPath $RutaCrash)) {
        # Primero el mod en cuyo codigo exploto (lo mas certero), despues
        # el que metio el Mixin.
        $jars += @(Buscar-ModsEnPilaDelCrash -RutaCrash $RutaCrash -Candidatos $Candidatos -CarpetaMods $CarpetaMods)
        $jars += @(Buscar-ModsCulpablesEnCrash -RutaCrash $RutaCrash -Candidatos $Candidatos -CarpetaMods $CarpetaMods)
    }
    # "ClassNotFoundException: customskinloader.fake.itf.X" a secas: el
    # que trae ese paquete es el primero a probar (sin esto se partia el
    # pack a ciegas, 40 minutos).
    $clase = $null; if ($Causa) { $clase = Leer-ClaseFaltante -Texto $Causa }
    if ($clase) {
        $indice = Obtener-IndiceDeClases -Jars $Candidatos -Carpetas @($CarpetaMods)
        $j = Buscar-JarDeClase -Indice $indice -Clase $clase
        # Las clases "fake" de CustomSkinLoader se arman al vuelo: no hay
        # paquete igual, pero "customskinloader/..." es de un solo jar.
        $raiz = ($clase -split '\.')[0]
        if (-not $j -and $raiz -notmatch '^(net|com|org|io|dev|me|de|fr|uk|cn|ru|it|top|xyz|java|javax|sun|jdk|mod|mods)$') {
            $de = @($indice.Keys | Where-Object { $_ -like "$raiz/*" } | ForEach-Object { $indice[$_] } | Select-Object -Unique)
            if ($de.Count -eq 1) { $j = $de[0] }
        }
        if ($j -and @($Candidatos) -contains $j) { $jars += $j }
    }
    if ($Causa -and $Causa -match '^\S+:\s') {
        $ids = @($Causa -split '\s*\|\s*' | ForEach-Object { if ($_ -match '^([A-Za-z0-9_\-]+):\s') { $Matches[1] } } |
            Where-Object { $_ -notin @('minecraft', 'neoforge', 'forge', 'fml') } | Select-Object -Unique)
        if ($ids.Count) {
            foreach ($jar in $Candidatos) {
                $declarados = Leer-ModIdsDeJar -RutaJar (Join-Path $CarpetaMods $jar)
                if (@($declarados | Where-Object { $ids -contains $_ }).Count) { $jars += $jar }
            }
        }
        # "codechickenlib: le falta la clase X (mixin flerovium.mixins.json)":
        # el que metio el Mixin es el que tiene la culpa.
        foreach ($f in @(Leer-ClasesFaltantesDeCausa -Causa $Causa | Where-Object { $_.Mixin })) {
            $indice = Obtener-IndiceDeClases -Jars $Candidatos -Carpetas @($CarpetaMods)
            $delMixin = if ($indice.ContainsKey("mixin:$($f.Mixin)")) { $indice["mixin:$($f.Mixin)"] } else { $null }
            if ($delMixin -and @($Candidatos) -contains $delMixin) { $jars = @(@($delMixin) + @($jars)) }
        }
    } elseif ($Causa) {
        # "Trying to access unbound value: ResourceKey[... / spore:...]".
        $jars += @(Buscar-ModsPorNamespace -Causa $Causa -Candidatos $Candidatos -CarpetaMods $CarpetaMods)
    }
    # "create: le falta la clase com.simibubi.create...BlockStressDefaults": la
    # clase es del mismo Create (la saco en la 6). La busca un agregado viejo,
    # que tambien figura en la causa: Create no es el culpable, y sacarlo se
    # llevaba a todos sus agregados (31/10/2026: 40 mods afuera por 4 viejos).
    $propios = @()
    foreach ($f in @(Leer-ClasesFaltantesDeCausa -Causa $Causa)) {
        $indice = Obtener-IndiceDeClases -Jars $Candidatos -Carpetas @($CarpetaMods)
        $j = Buscar-JarDeClase -Indice $indice -Clase $f.Clase
        if ($j -and @(Leer-ModIdsDeJar -RutaJar (Join-Path $CarpetaMods $j)) -contains $f.ModId) { $propios += $j }
    }
    $resto = @($jars | Where-Object { $propios -notcontains $_ })
    if ($propios.Count -and $resto.Count) { $jars = $resto }
    $jars | Select-Object -Unique
}

function Buscar-ArregloDirecto {
    <#  Antes de la busqueda por partes: prueba abrir el juego sin los mods
        que el error senala. Si al sacarlos empiezan a fallar OTROS (tipico:
        los que dependian del que se saco), se apartan tambien, hasta 3
        vueltas. Devuelve los .jar apartados si con eso el juego abre, o
        $null si el atajo no alcanzo (y hay que buscar por partes).
        $Probar recibe la lista de mods activos y devuelve lo mismo que
        Probar-Combinacion. #>
    param(
        [Parameter(Mandatory = $true)]$Base,
        [Parameter(Mandatory = $true)][scriptblock]$Probar,
        [Parameter(Mandatory = $true)][string[]]$TodosLosMods,
        [Parameter(Mandatory = $true)][string]$CarpetaMods,
        # Quien necesita a quien (Armar-GrafoDependencias): con un mod se
        # apartan los que no andan sin el.
        $Grafo = $null
    )
    $sospechosos = @(Buscar-SospechososAlAbrir -Causa $Base.Causa -RutaCrash $Base.RutaCrash -Candidatos $TodosLosMods -CarpetaMods $CarpetaMods)
    if (-not $sospechosos.Count) { return $null }
    Titulo 'El error dice qué mod es: pruebo primero sin ese'
    $probados = New-Object 'System.Collections.Generic.HashSet[string]'
    $probarSin = {
        param([string[]]$Sacar, [string]$Como)
        $dependientes = @(Buscar-Dependientes -Jars $Sacar -Universo $TodosLosMods -Grafo $Grafo)
        $fuera = @(@($Sacar) + $dependientes | Select-Object -Unique)
        if (-not $probados.Add((($fuera | Sort-Object) -join '|'))) { return $null }
        $activos = @($TodosLosMods | Where-Object { $fuera -notcontains $_ })
        # Si hubiera que sacar mas de la mitad del pack, no es un atajo.
        if ($activos.Count -lt [Math]::Ceiling($TodosLosMods.Count / 2)) { return $null }
        $yapa = if ($dependientes.Count) { " (y $($dependientes -join ', '), que no anda sin eso)" } else { '' }
        Info "Probando sin: $($Como)$yapa..."
        @{ Fuera = $fuera; Activos = $activos; R = (& $Probar $activos) }
    }
    # De a uno primero (el mas probable adelante): si se sacaran todos
    # juntos, uno inocente podria quedar como culpable.
    if ($sospechosos.Count -gt 1) {
        foreach ($s in @($sospechosos | Select-Object -First 2)) {
            $p = & $probarSin @($s) $s
            if ($p -and -not $p.R.Crashea) { return $p.Fuera }
        }
    }
    $apartados = @()
    for ($vuelta = 1; $vuelta -le 3 -and $sospechosos.Count; $vuelta++) {
        $apartados = @(@($apartados) + @($sospechosos) | Select-Object -Unique)
        $p = & $probarSin $apartados ($sospechosos -join ', ')
        if (-not $p) { return $null }
        if (-not $p.R.Crashea) { return $p.Fuera }
        Info "Sigue fallando: $($p.R.Causa)"
        $apartados = $p.Fuera
        $sospechosos = @(Buscar-SospechososAlAbrir -Causa $p.R.Causa -RutaCrash $p.R.RutaCrash -Candidatos $p.Activos -CarpetaMods $CarpetaMods |
            Where-Object { $apartados -notcontains $_ })
    }
    $null
}

function Apartar-ModsEnEstaPc {
    <#  Deja la PC del amigo lista para jugar YA, sin esperar al dueno: saca
        los culpables de mods\ y los anota en modsExcluidos del config.json
        (con su sha1), asi JUGAR.bat no los vuelve a bajar mientras el FTP
        siga teniendo ese mismo archivo. Cuando el dueno aplica el arreglo o
        sube otra version, jugar.ps1 los vuelve a usar solo. #>
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Culpables,
        [Parameter(Mandatory = $true)]$Manifiesto,
        [Parameter(Mandatory = $true)][string]$CarpetaMods,
        [Parameter(Mandatory = $true)]$Config,
        # Los .jar que agrego la reparacion (ver Buscar-Reparacion): ya estan
        # en mods\; se anotan en modsAgregados para que JUGAR.bat no los
        # borre al sincronizar (ver Depurar-ModsAgregados en jugar.ps1).
        [AllowEmptyCollection()][object[]]$Agregados = @()
    )
    $lista = @()
    foreach ($m in $Culpables) {
        $entrada = Buscar-EntradaManifiesto -Manifiesto $Manifiesto -NombreArchivo $m
        if ($entrada -and $entrada.PSObject.Properties['sha1'] -and $entrada.sha1) {
            $lista += [pscustomobject]@{ archivo = $m; sha1 = ([string]$entrada.sha1).ToLower() }
        }
        Remove-Item -LiteralPath (Join-Path $CarpetaMods $m) -Force -ErrorAction SilentlyContinue
    }
    # OJO: no llamar "$agregados" a esta lista: PowerShell no distingue
    # mayusculas y pisaria el parametro $Agregados.
    $paraConfig = @(foreach ($a in @($Agregados)) {
        [pscustomobject]@{ archivo = $a.Archivo; sha1 = $a.Sha1; tamano = $a.Tamano; url = $a.Url; depende = @($a.Depende) }
    })
    Guardar-Config -Enlace $Config.enlace -Nombre $Config.nombre -ModsExcluidos $lista -ModsAgregados $paraConfig
    $reemplazados = @($Agregados | Where-Object { $_.Reemplaza } | ForEach-Object { $_.Reemplaza })
    foreach ($a in @($Agregados)) {
        if ($a.Reemplaza) { Ok "En esta PC cambié $($a.Reemplaza) por otra versión: $($a.Archivo)." }
        else { Ok "En esta PC agregué $($a.Archivo), que le faltaba al pack." }
    }
    $sacados = @($Culpables | Where-Object { $reemplazados -notcontains $_ })
    if ($sacados.Count) { Ok "En esta PC quedaron apartados: $($sacados -join ', ')." }
    Ok 'Listo, ya podés jugar con JUGAR.bat.'
    Info 'Cuando el dueño actualice el pack, JUGAR.bat se da cuenta solo y vuelve a usar todo como lo tiene él.'
}

function Mostrar-BloqueArreglo {
    <#  Muestra el bloque para el dueno, lo copia al portapapeles y lo deja
        en un .txt en el escritorio (para mandarlo adjunto por Gmail, por
        ejemplo). El bloque es el informe .json tal cual: el panel lo lee
        en la pestana "arreglos". #>
    param([Parameter(Mandatory = $true)][string]$RutaJson)
    # Se escribio en UTF-8 sin BOM: sin -Encoding, PowerShell 5.1 lo lee
    # como ANSI y los acentos llegarian rotos al portapapeles y al panel.
    $bloque = Get-Content -LiteralPath $RutaJson -Raw -Encoding UTF8
    Titulo 'Arreglo para mandarle al dueño'
    Info 'Copiá TODO el bloque de acá abajo (entre las líneas de ===) y mandaselo al dueño tal cual por Discord, WhatsApp o Gmail, sin escribir nada más alrededor. Él lo pega en la pestaña "arreglos" del panel del servidor.'
    Write-Host ''
    Write-Host '=====================  EMPIEZA EL ARREGLO  =====================' -ForegroundColor Cyan
    Write-Host $bloque
    Write-Host '======================  TERMINA EL ARREGLO  ======================' -ForegroundColor Cyan
    Write-Host ''
    if (Copiar-AlPortapapeles -Texto $bloque) {
        Ok 'Ya lo copié al portapapeles: andá directo a pegarlo (Ctrl+V) donde se lo mandes al dueño.'
    } else {
        Advertencia 'No pude copiarlo solo al portapapeles. Seleccionalo a mano de arriba y copialo (Ctrl+C).'
    }
    $rutaTxt = ''
    try {
        $escritorio = [Environment]::GetFolderPath('Desktop')
        if ($escritorio -and (Test-Path -LiteralPath $escritorio)) {
            $rutaTxt = Join-Path $escritorio 'Arreglo para el dueño del servidor.txt'
            [System.IO.File]::WriteAllText($rutaTxt, $bloque, (New-Object System.Text.UTF8Encoding($false)))
            Ok "También lo dejé en el escritorio: 'Arreglo para el dueño del servidor.txt' (sirve para mandarlo adjunto)."
        }
    } catch { $rutaTxt = '' }
    # Asi JUGAR.bat avisa que esta copiado y lo vuelve a copiar (ver
    # Recordar-ArregloParaElDueno en jugar.ps1).
    try { Anotar-ArregloPendiente -RutaInforme $RutaJson -RutaEscritorio $rutaTxt }
    catch { Escribir-Log "No pude anotar el arreglo para el dueno: $($_.Exception.Message)" }
}

function Copiar-InformeParaElDueno {
    <#  Cuando no hay arreglo para esta PC (solo lo puede arreglar el dueno):
        copia el informe .txt al portapapeles, para mandarselo tal cual. #>
    param([Parameter(Mandatory = $true)][string]$RutaInforme)
    $texto = ''
    try { $texto = Get-Content -LiteralPath $RutaInforme -Raw -Encoding UTF8 -ErrorAction Stop } catch { }
    if ($texto -and (Copiar-AlPortapapeles -Texto $texto)) {
        Ok 'Te copié el informe en el portapapeles: pegalo (Ctrl+V) en WhatsApp, Discord o Gmail y mandaselo al dueño tal cual.'
    } else {
        Info "Mandale al dueño este archivo: $RutaInforme"
    }
}

function Comprobar-Entrada {
    <#  Lo que se muestra en pantalla alrededor de Probar-Conexion. Devuelve
        @{ Entra = $true/$false/$null; Motivo } -$null cuando no se pudo
        comprobar porque el servidor no contesta (apagado o playit caido):
        eso no es culpa de los mods, y no tiene sentido abrir el juego. #>
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$ModsActivos,
        [Parameter(Mandatory = $true)][string[]]$TodosLosMods,
        [Parameter(Mandatory = $true)][string]$CarpetaMods,
        [Parameter(Mandatory = $true)][string]$CarpetaCuarentena,
        [Parameter(Mandatory = $true)][string]$JavaExe,
        [Parameter(Mandatory = $true)]$Comando,
        [Parameter(Mandatory = $true)][string]$CarpetaJuego,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Direccion,
        [Parameter(Mandatory = $true)][string]$NombreJugador
    )
    # Casa sin servidor (taller, .mrpack): no hay a donde entrar, alcanza con que abra.
    if (-not $Direccion -or $Direccion -eq 'local') { return @{ Entra = $null; Motivo = 'Casa sin servidor.'; Causa = $null; RutaCrash = $null } }
    Titulo 'Probando entrar al servidor (como un amigo que aprieta "Unirse")'
    if (-not (Consultar-EstadoServidor -Direccion $Direccion)) {
        Advertencia 'El servidor no contesta ahora (está apagado, o el túnel de playit.gg está caído). No puedo comprobar si se entra: avisale al dueño que lo prenda y volvé a correr esto.'
        return @{ Entra = $null; Motivo = 'El servidor no contestaba (apagado o playit.gg caído): no se pudo comprobar si se entra.'; Causa = $null; RutaCrash = $null }
    }
    Info 'El servidor contesta. Abro el juego y entro (tarda un par de minutos)...'
    $r = Probar-Conexion -ModsActivos $ModsActivos -TodosLosMods $TodosLosMods -CarpetaMods $CarpetaMods -CarpetaCuarentena $CarpetaCuarentena `
        -JavaExe $JavaExe -Comando $Comando -CarpetaJuego $CarpetaJuego -Direccion $Direccion -NombreJugador $NombreJugador
    if ($r.Entra) { Ok 'Entro al servidor sin problemas.' } else { Advertencia "No entra al servidor. $($r.Motivo)" }
    $r
}

# ================================================ reparar sin sacar mods ===
<#  Antes de sacar un mod, se prueba ARREGLARLO (pedido del dueno: "que
    sacrifique la menor cantidad de mods posible"):
      - si el error es "Mod X requires Y" y Y no esta: se agrega Y;
      - si Y esta pero en otra version: se prueba otra version de Y, o de X;
      - si un mod revienta (Mixin, clase que falta, crash al entrar): se
        prueban otras versiones de ese mod, y de los mods con los que choca
        (sus dependencias, o el dueno de la clase que falta).
    Todo sale de Modrinth (api.modrinth.com), filtrado por la version de
    Minecraft y el cargador del servidor.json, y cada cambio se prueba
    abriendo el juego de verdad. Los pedidos pasan por Invoke-ApiJson
    (jugar.ps1), que respeta el cupo de Modrinth (encabezados
    X-Ratelimit-*). Solo se aceptan archivos de cdn.modrinth.com con nombre
    .jar simple: es lo que el panel del dueno acepta en "agregar". #>

$ApiModrinth = 'https://api.modrinth.com/v2'
$ModrinthPorSha = @{}
$ModIdsPorRuta = @{}

function Nuevo-ContextoReparacion {
    param(
        [Parameter(Mandatory = $true)]$Manifiesto,
        [Parameter(Mandatory = $true)][string]$CarpetaMods,
        [Parameter(Mandatory = $true)][string]$CarpetaCuarentena,
        [Parameter(Mandatory = $true)][string]$CarpetaJuego
    )
    $candidatos = Join-Path $CarpetaJuego 'mods-candidatos-doctor'
    New-Item -ItemType Directory -Path $candidatos -Force | Out-Null
    $cargador = ([string]$Manifiesto.cargadorNombre).ToLower() -replace '[^a-z]', ''
    @{
        Minecraft         = [string]$Manifiesto.minecraft
        Cargador          = $cargador
        CarpetaMods       = $CarpetaMods
        CarpetaCuarentena = $CarpetaCuarentena
        CarpetaCandidatos = $candidatos
        ShaPorJar         = @{}
        ProyectoPorModId  = @{}
        Probados          = New-Object 'System.Collections.Generic.HashSet[string]'
        Agregados         = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
        # Tope de juegos abiertos para reparar en toda la corrida: cada uno
        # tarda ~1 minuto (16: un pack con 2 o 3 problemas encadenados).
        PruebasRestantes  = 16
        # El plan que arreglo un error aunque atras haya otro (Probar-PlanDeReparacion).
        Parcial           = $null
    }
}

function Ruta-DeJar {
    param([Parameter(Mandatory = $true)]$Ctx, [Parameter(Mandatory = $true)][string]$Nombre)
    foreach ($c in @($Ctx.CarpetaMods, $Ctx.CarpetaCuarentena, $Ctx.CarpetaCandidatos)) {
        $r = Join-Path $c $Nombre
        if (Test-Path -LiteralPath $r) { return $r }
    }
    $null
}

function Leer-ModIdsCacheados {
    param([Parameter(Mandatory = $true)][string]$RutaJar)
    $clave = $RutaJar.ToLower()
    if (-not $ModIdsPorRuta.ContainsKey($clave)) { $ModIdsPorRuta[$clave] = @(Leer-ModIdsDeJar -RutaJar $RutaJar) }
    @($ModIdsPorRuta[$clave])
}

function Identificar-EnModrinth {
    <#  Que version de Modrinth es cada .jar, por su sha1: un solo pedido
        para todos (POST /version_files). Los que Modrinth no conoce quedan
        en $null (no se pueden cambiar de version, solo sacar). #>
    param([Parameter(Mandatory = $true)]$Ctx, [AllowEmptyCollection()][string[]]$Jars)
    $faltan = New-Object System.Collections.Generic.List[string]
    foreach ($j in @($Jars)) {
        if (-not $Ctx.ShaPorJar.ContainsKey($j)) {
            $ruta = Ruta-DeJar -Ctx $Ctx -Nombre $j
            if (-not $ruta) { continue }
            $Ctx.ShaPorJar[$j] = Get-HashDeArchivo -Ruta $ruta
        }
        $sha = $Ctx.ShaPorJar[$j]
        if (-not $ModrinthPorSha.ContainsKey($sha) -and -not $faltan.Contains($sha)) { $faltan.Add($sha) }
    }
    if (-not $faltan.Count) { return }
    try {
        $cuerpo = @{ hashes = @($faltan.ToArray()); algorithm = 'sha1' } | ConvertTo-Json -Compress
        $r = Invoke-ApiJson -Url "$ApiModrinth/version_files" -Metodo POST -Cuerpo $cuerpo
        foreach ($sha in $faltan) {
            $ModrinthPorSha[$sha] = if ($r -and $r.PSObject.Properties[$sha]) { $r.$sha } else { $null }
        }
    } catch {
        Escribir-Log "Modrinth no contesto (version_files): $($_.Exception.Message)"
    }
}

function Version-DeJar {
    param([Parameter(Mandatory = $true)]$Ctx, [Parameter(Mandatory = $true)][string]$Jar)
    if (-not $Ctx.ShaPorJar.ContainsKey($Jar)) { Identificar-EnModrinth -Ctx $Ctx -Jars @($Jar) }
    $sha = $Ctx.ShaPorJar[$Jar]
    if ($sha -and $ModrinthPorSha.ContainsKey($sha)) { return $ModrinthPorSha[$sha] }
    $null
}

function Jar-DeProyecto {
    <#  El .jar del pack que es de ese proyecto de Modrinth ($null si no hay). #>
    param([Parameter(Mandatory = $true)]$Ctx, [string]$Proyecto, [string[]]$Jars)
    foreach ($j in @($Jars)) {
        $v = Version-DeJar -Ctx $Ctx -Jar $j
        if ($v -and [string]$v.project_id -eq $Proyecto) { return $j }
    }
    $null
}

function Obtener-VersionesCompatibles {
    <#  Versiones del proyecto para este Minecraft y este cargador, de la
        mas nueva a la mas vieja, primero las "release". #>
    param([Parameter(Mandatory = $true)]$Ctx, [Parameter(Mandatory = $true)][string]$Proyecto)
    $cargadores = [System.Uri]::EscapeDataString("[`"$($Ctx.Cargador)`"]")
    $juego = [System.Uri]::EscapeDataString("[`"$($Ctx.Minecraft)`"]")
    $vs = @()
    try { $vs = @(Invoke-ApiJson -Url "$ApiModrinth/project/$([System.Uri]::EscapeDataString($Proyecto))/version?loaders=$cargadores&game_versions=$juego") } catch { return @() }
    @(@($vs | Where-Object { $_ -and $_.version_type -eq 'release' }) + @($vs | Where-Object { $_ -and $_.version_type -ne 'release' }))
}

function Archivo-DeVersion {
    <#  El .jar principal de una version de Modrinth, listo para "agregar".
        $null si no sirve: el panel solo acepta cdn.modrinth.com y un nombre
        .jar simple. #>
    param($Version)
    if (-not $Version) { return $null }
    $archivos = @($Version.files)
    $f = @($archivos | Where-Object { $_.primary }) | Select-Object -First 1
    if (-not $f) { $f = @($archivos | Where-Object { [string]$_.filename -like '*.jar' }) | Select-Object -First 1 }
    if (-not $f) { return $null }
    if ([string]$f.url -notmatch '^https://cdn\.modrinth\.com/') { return $null }
    if ([string]$f.filename -notmatch '^[^\\/:*?"<>|]+\.jar$') { return $null }
    @{
        Archivo = [string]$f.filename; Url = [string]$f.url; Sha1 = ([string]$f.hashes.sha1).ToLower(); Tamano = [long]$f.size
        Proyecto = [string]$Version.project_id; Version = [string]$Version.id; Numero = [string]$Version.version_number
        Reemplaza = $null; Motivo = 'version'; Ruta = $null; Cumple = $true; Fecha = (Fecha-DeVersion $Version)
        # sha1 de los mods del pack por los que se agrega (el que lo pide, o
        # el que reemplaza): si el dueno los cambia, deja de hacer falta.
        Depende = @()
    }
}

function Fecha-DeVersion {
    <#  Cuando se publico una version de Modrinth ($null si no se sabe). #>
    param($Version)
    if (-not $Version -or -not $Version.PSObject.Properties['date_published']) { return $null }
    $d = $Version.date_published
    if ($d -is [datetime]) { return $d.ToUniversalTime() }
    try { [datetime]::Parse([string]$d, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AdjustToUniversal) } catch { $null }
}

function Convertir-AVersion {
    <#  "15.0.140+neoforge" -> 15.0.140; "mc1.21.1-0.6.13-neoforge" -> 0.6.13
        (se saca la version de Minecraft, que muchos ponen adelante). #>
    param([string]$Texto, [string]$Minecraft = '')
    $t = [string]$Texto
    if ($Minecraft) { $t = $t.Replace($Minecraft, '') }
    if ($t -notmatch '(\d+(?:\.\d+){0,3})') { return $null }
    $n = $Matches[1]
    if ($n -notmatch '\.') { $n = "$n.0" }
    try { [version]$n } catch { $null }
}

function Cumple-Rango {
    <#  Si una version cumple lo que pide FML ("15.0.0 or above", "between
        1.0 and 2.0", "1.2 or below"). Si no se entiende el rango, $true:
        decide la prueba de verdad. #>
    param([string]$Numero, [string]$Rango, [string]$Minecraft = '')
    if (-not $Rango) { return $true }
    $v = Convertir-AVersion -Texto $Numero -Minecraft $Minecraft
    if (-not $v) { return $true }
    $limites = @([regex]::Matches($Rango, '\d+(?:\.\d+){0,3}') | ForEach-Object { Convertir-AVersion -Texto $_.Value } | Where-Object { $_ })
    if (-not $limites.Count) { return $true }
    if ($Rango -match 'between' -and $limites.Count -ge 2) { return ($v -ge $limites[0] -and $v -le $limites[1]) }
    if ($Rango -match 'or (above|newer)') { return $v -ge $limites[0] }
    if ($Rango -match 'or (below|older)') { return $v -le $limites[0] }
    if ($Rango -match 'above') { return $v -gt $limites[0] }
    if ($Rango -match 'below') { return $v -lt $limites[0] }
    $true
}

function Bajar-Candidato {
    <#  Baja un .jar de Modrinth a la carpeta de candidatos (verificado por
        sha1 y tamano). Devuelve la ruta, o $null si no se pudo. #>
    param([Parameter(Mandatory = $true)]$Ctx, [Parameter(Mandatory = $true)]$Archivo)
    $ruta = Join-Path $Ctx.CarpetaCandidatos $Archivo.Archivo
    try {
        Get-ArchivoHttp -Url $Archivo.Url -Destino $ruta -Hash $Archivo.Sha1 -Tamano $Archivo.Tamano
        return $ruta
    } catch {
        Escribir-Log "No pude bajar $($Archivo.Archivo) de Modrinth: $($_.Exception.Message)"
        return $null
    }
}

function Buscar-ProyectoDeModId {
    <#  Que proyecto de Modrinth es un modId (cloth_config -> cloth-config).
        Primero las dependencias que declara en Modrinth el mod que lo pide,
        despues el modId como slug, y por ultimo el buscador. Se confirma
        por el slug o, si no coincide, bajando el .jar y mirando que modId
        declara adentro. #>
    param([Parameter(Mandatory = $true)]$Ctx, [Parameter(Mandatory = $true)][string]$ModId, [AllowEmptyCollection()][string[]]$Pistas = @())
    if ($Ctx.ProyectoPorModId.ContainsKey($ModId)) { return $Ctx.ProyectoPorModId[$ModId] }
    $normal = ($ModId.ToLower() -replace '[^a-z0-9]', '')
    # $bajar: si el slug no coincide, bajar el .jar y mirar adentro (se deja
    # para el final: cuesta una descarga por candidato).
    $probar = {
        param($candidato, [bool]$bajar)
        try {
            $p = Invoke-ApiJson -Url "$ApiModrinth/project/$([System.Uri]::EscapeDataString($candidato))"
        } catch { return $null }
        $esElMismo = (([string]$p.slug).ToLower() -replace '[^a-z0-9]', '') -eq $normal
        if (-not $esElMismo -and -not $bajar) { return $null }
        $versiones = @(Obtener-VersionesCompatibles -Ctx $Ctx -Proyecto ([string]$p.id))
        if (-not $versiones.Count) { return $null }
        if ($esElMismo) { return [string]$p.id }
        $a = Archivo-DeVersion $versiones[0]
        if (-not $a) { return $null }
        $ruta = Bajar-Candidato -Ctx $Ctx -Archivo $a
        if ($ruta -and (@(Leer-ModIdsCacheados -RutaJar $ruta) -contains $ModId)) { return [string]$p.id }
        $null
    }
    $candidatos = @(@($Pistas) + @($ModId, ($ModId -replace '_', '-')) | Where-Object { $_ } | Select-Object -Unique)
    $vistos = New-Object System.Collections.Generic.List[string]
    foreach ($c in $candidatos) {
        $vistos.Add($c)
        $id = & $probar $c $false
        if ($id) { $Ctx.ProyectoPorModId[$ModId] = $id; return $id }
    }
    foreach ($c in @($Pistas | Where-Object { $_ } | Select-Object -Unique)) {
        $id = & $probar $c $true
        if ($id) { $Ctx.ProyectoPorModId[$ModId] = $id; return $id }
    }
    try {
        $facetas = [System.Uri]::EscapeDataString("[[`"categories:$($Ctx.Cargador)`"],[`"versions:$($Ctx.Minecraft)`"],[`"project_type:mod`"]]")
        $busqueda = Invoke-ApiJson -Url "$ApiModrinth/search?query=$([System.Uri]::EscapeDataString(($ModId -replace '_', ' ')))&facets=$facetas&limit=5"
        foreach ($h in @($busqueda.hits | Select-Object -First 3)) {
            $c = [string]$h.project_id
            if (-not $c -or $vistos.Contains($c)) { continue }
            $vistos.Add($c)
            $id = & $probar $c $true
            if ($id) { $Ctx.ProyectoPorModId[$ModId] = $id; return $id }
        }
    } catch {}
    $Ctx.ProyectoPorModId[$ModId] = $null
    $null
}

function Buscar-OtrasVersiones {
    <#  Otras versiones del mod de $Jar (para este Minecraft y cargador),
        como archivos que lo reemplazan. Primero las que cumplen $Rango. #>
    <#  $Cerca: si dos mods no se entienden porque uno cambio una clase de
        lugar (Hazen'n Stuff 1.4.0.13 busca una clase de Hazentouvelib que
        en la 1.0.9 se movio, 03/10/2026), sirve la version publicada mas
        cerca (y antes) de la fecha del otro: es con la que se armo. #>
    param([Parameter(Mandatory = $true)]$Ctx, [Parameter(Mandatory = $true)][string]$Jar, [int]$Max = 3, [string]$Rango = '', $Cerca = $null)
    $actual = Version-DeJar -Ctx $Ctx -Jar $Jar
    if (-not $actual) { return @() }
    $shaActual = $Ctx.ShaPorJar[$Jar]
    $lista = @()
    foreach ($v in @(Obtener-VersionesCompatibles -Ctx $Ctx -Proyecto ([string]$actual.project_id))) {
        if ([string]$v.id -eq [string]$actual.id) { continue }
        $a = Archivo-DeVersion $v
        if (-not $a -or $a.Sha1 -eq $shaActual) { continue }
        $a.Reemplaza = $Jar
        $a.Motivo = 'version'
        $a.Cumple = Cumple-Rango -Numero $a.Numero -Rango $Rango -Minecraft $Ctx.Minecraft
        $lista += $a
    }
    if ($Cerca -is [datetime]) {
        $limite = $Cerca.AddDays(1)
        $antes = @($lista | Where-Object { $_.Fecha -and $_.Fecha -le $limite } | Sort-Object { $_.Fecha } -Descending)
        $despues = @($lista | Where-Object { $_.Fecha -and $_.Fecha -gt $limite } | Sort-Object { $_.Fecha })
        $lista = @(@($antes) + @($despues) + @($lista | Where-Object { -not $_.Fecha }))
    }
    @(@($lista | Where-Object { $_.Cumple }) + @($lista | Where-Object { -not $_.Cumple }) | Select-Object -First $Max)
}

function Leer-ProblemasDeDependencias {
    <#  De una causa "modid: Mod X requires Y 15.0.0 or above | ..." (ver
        Extraer-ProblemasCargaMods), la lista de { Tipo; Mod; Otro; Rango }. #>
    param([string]$Causa)
    if (-not $Causa -or $Causa -notmatch '^\S+:\s') { return @() }
    $lista = @()
    foreach ($e in ($Causa -split '\s*\|\s*')) {
        # El nombre del mod puede tener espacios ("Mod More Culling
        # requires cloth_config 15.0.0 or above"); el modId pedido no.
        $e = $e -replace "$([char]0x00A7).", ''
        if ($e -match '^(\S+):\s*Mod\s+(.+?)\s+requires\s+(\S+)\s*(.*)$') {
            $lista += @{ Tipo = 'requiere'; Mod = $Matches[1]; Otro = $Matches[3]; Rango = ($Matches[4] -replace '\s*Currently.*$', '').Trim() }
        } elseif ($e -match '^(\S+):\s*Mod\s+(.+?)\s+is\s+incompatible\s+with\s+(\S+)') {
            $lista += @{ Tipo = 'incompatible'; Mod = $Matches[1]; Otro = $Matches[3]; Rango = '' }
        }
    }
    $lista
}

function Buscar-JarDeModId {
    param([Parameter(Mandatory = $true)]$Ctx, [string]$ModId, [string[]]$Jars)
    foreach ($j in @($Jars)) {
        $r = Ruta-DeJar -Ctx $Ctx -Nombre $j
        if ($r -and (@(Leer-ModIdsCacheados -RutaJar $r) -contains $ModId)) { return $j }
    }
    $null
}

function Buscar-JarsPorClases {
    <#  Para errores de clase/metodo que falta (ClassNotFoundException,
        NoClassDefFoundError, NoSuchMethodError, NoSuchFieldError): que
        .jar del pack tiene el paquete de esa clase. Es el mod "del otro
        lado" del choque (ej.: Iris pide una clase de Sodium que ya no
        existe en esa version de Sodium). #>
    param([Parameter(Mandatory = $true)]$Ctx, [string]$Causa, [string]$RutaCrash, [string[]]$Jars)
    $texto = [string]$Causa
    if ($RutaCrash -and (Test-Path -LiteralPath $RutaCrash)) {
        try { $texto += "`n" + ((Get-Content -LiteralPath $RutaCrash -TotalCount 120 -Encoding UTF8 -ErrorAction Stop) -join "`n") } catch {}
    }
    $prefijos = @()
    foreach ($linea in ($texto -split "`n")) {
        if ($linea -notmatch 'ClassNotFoundException|NoClassDefFoundError|NoSuchMethodError|NoSuchFieldError|le falta la clase') { continue }
        foreach ($m in [regex]::Matches($linea, '([a-z][\w]*(?:[./][A-Za-z_$][\w$]*){3,})')) {
            $partes = @($m.Groups[1].Value -split '[./]')
            $prefijo = ($partes[0..([Math]::Min(3, $partes.Count - 2))] -join '/') + '/'
            if ($prefijo -match '^(net/minecraft|com/mojang|java|javax|sun|jdk|net/neoforged|org/spongepowered|cpw/mods)/') { continue }
            if ($prefijos -notcontains $prefijo) { $prefijos += $prefijo }
        }
    }
    if (-not $prefijos.Count) { return @() }
    Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
    $encontrados = @()
    foreach ($j in @($Jars)) {
        $ruta = Ruta-DeJar -Ctx $Ctx -Nombre $j
        if (-not $ruta) { continue }
        try {
            $zip = [System.IO.Compression.ZipFile]::OpenRead($ruta)
            try {
                foreach ($e in $zip.Entries) {
                    $nombre = $e.FullName
                    if (@($prefijos | Where-Object { $nombre.StartsWith($_) }).Count) { $encontrados += $j; break }
                }
            } finally { $zip.Dispose() }
        } catch {}
    }
    @($encontrados | Select-Object -Unique)
}

function Buscar-DependenciasFaltantes {
    <#  Lo que Modrinth dice que un mod del pack necesita ("required") y NO
        esta en el pack. Hace falta porque no todos los mods lo declaran
        adentro del .jar: Tectonic 3.0.28 necesita Lithostitched, en
        Modrinth figura, pero su neoforge.mods.toml no lo pide, asi que
        NeoForge no avisa "falta tal mod" y el juego revienta despues por
        cualquier lado (03/10/2026). Si ya viene adentro de otro .jar
        (jar-in-jar) o esta en el pack con otro nombre, se reconoce por el
        slug contra los modId del pack y no cuenta. Devuelve
        { Proyecto; Nombre; PedidoPor }, primero lo que piden los de
        $Primero. #>
    param(
        [Parameter(Mandatory = $true)]$Ctx,
        [Parameter(Mandatory = $true)][string[]]$Jars,
        [AllowEmptyCollection()][string[]]$Primero = @()
    )
    Identificar-EnModrinth -Ctx $Ctx -Jars $Jars
    $presentes = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($j in $Jars) { $v = Version-DeJar -Ctx $Ctx -Jar $j; if ($v) { [void]$presentes.Add([string]$v.project_id) } }
    $pedidos = [ordered]@{}
    foreach ($j in @(@($Primero | Where-Object { $Jars -contains $_ }) + @($Jars) | Select-Object -Unique)) {
        $v = Version-DeJar -Ctx $Ctx -Jar $j
        if (-not $v -or -not $v.PSObject.Properties['dependencies']) { continue }
        foreach ($d in @($v.dependencies)) {
            if (-not $d -or [string]$d.dependency_type -ne 'required' -or -not $d.project_id) { continue }
            $proyecto = [string]$d.project_id
            if ($presentes.Contains($proyecto)) { continue }
            if (-not $pedidos.Contains($proyecto)) { $pedidos[$proyecto] = @() }
            $pedidos[$proyecto] = @(@($pedidos[$proyecto]) + $j)
        }
    }
    if (-not $pedidos.Count) { return @() }

    $normalizados = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($j in $Jars) {
        $r = Ruta-DeJar -Ctx $Ctx -Nombre $j
        if ($r) { foreach ($id in @(Leer-ModIdsCacheados -RutaJar $r)) { [void]$normalizados.Add(($id.ToLower() -replace '[^a-z0-9]', '')) } }
    }
    $indice = Obtener-IndiceDeClases -Jars $Jars -Carpetas @($Ctx.CarpetaMods, $Ctx.CarpetaCuarentena)
    foreach ($k in @($indice.Keys | Where-Object { $_ -like 'modid:*' })) { [void]$normalizados.Add(($k.Substring(6).ToLower() -replace '[^a-z0-9]', '')) }

    $info = @{}
    try {
        $ids = [System.Uri]::EscapeDataString((ConvertTo-Json -Compress -InputObject @($pedidos.Keys | ForEach-Object { [string]$_ })))
        foreach ($pr in @(Invoke-ApiJson -Url "$ApiModrinth/projects?ids=$ids")) { if ($pr -and $pr.PSObject.Properties['id']) { $info[[string]$pr.id] = $pr } }
    } catch { Escribir-Log "Modrinth no contesto (projects): $($_.Exception.Message)" }

    $faltan = @()
    foreach ($proyecto in @($pedidos.Keys)) {
        $pr = if ($info.ContainsKey($proyecto)) { $info[$proyecto] } else { $null }
        if ($pr -and $pr.PSObject.Properties['project_type'] -and [string]$pr.project_type -ne 'mod') { continue }
        $slug = if ($pr) { [string]$pr.slug } else { '' }
        if ($slug -and $normalizados.Contains(($slug.ToLower() -replace '[^a-z0-9]', ''))) { continue }
        $faltan += @{ Proyecto = $proyecto; Nombre = $(if ($pr -and $pr.title) { [string]$pr.title } else { $proyecto }); PedidoPor = @($pedidos[$proyecto]) }
    }
    $faltan
}

function Jars-NombradosEnCausa {
    <#  Los .jar de los mods a los que les falta una clase segun la causa
        (y el del Mixin, si fue un Mixin). #>
    param([Parameter(Mandatory = $true)]$Ctx, [string]$Causa, [Parameter(Mandatory = $true)][string[]]$Jars)
    $encontrados = @()
    foreach ($f in @(Leer-ClasesFaltantesDeCausa -Causa $Causa)) {
        if ($f.Mixin) {
            $indice = Obtener-IndiceDeClases -Jars $Jars -Carpetas @($Ctx.CarpetaMods, $Ctx.CarpetaCuarentena)
            if ($indice.ContainsKey("mixin:$($f.Mixin)") -and $Jars -contains $indice["mixin:$($f.Mixin)"]) { $encontrados += $indice["mixin:$($f.Mixin)"] }
        }
        $j = Buscar-JarDeModId -Ctx $Ctx -ModId $f.ModId -Jars $Jars
        if ($j) { $encontrados += $j }
    }
    @($encontrados | Select-Object -Unique)
}

function Nuevo-Plan {
    param([string]$Descripcion, [AllowEmptyCollection()][string[]]$Sacar = @(), [AllowEmptyCollection()][object[]]$ModsNuevos = @())
    $clave = (@(@($Sacar) + @($ModsNuevos | ForEach-Object { $_.Sha1 })) | Sort-Object) -join '|'
    @{ Descripcion = $Descripcion; Sacar = @($Sacar); Agregar = @($ModsNuevos); Clave = $clave }
}

function Plan-DeReemplazo {
    param([Parameter(Mandatory = $true)]$Ctx, [Parameter(Mandatory = $true)]$Archivo)
    $Archivo.Depende = @($Ctx.ShaPorJar[$Archivo.Reemplaza] | Where-Object { $_ })
    Nuevo-Plan -Descripcion "cambiar $($Archivo.Reemplaza) por $($Archivo.Archivo)" -Sacar @($Archivo.Reemplaza) -ModsNuevos @($Archivo)
}

function Juntar-Planes {
    param($A, $B)
    Nuevo-Plan -Descripcion "$($A.Descripcion) + $($B.Descripcion)" -Sacar @(@($A.Sacar) + @($B.Sacar) | Select-Object -Unique) `
        -ModsNuevos @(@($A.Agregar) + @($B.Agregar))
}

function Armar-PlanesDeReparacion {
    <#  La lista ordenada de cambios a probar (de menos a mas invasivo),
        sin repetir. Cada plan: { Descripcion; Sacar; Agregar; Depende; Clave }. #>
    param(
        [Parameter(Mandatory = $true)]$Ctx,
        [Parameter(Mandatory = $true)]$Base,
        [AllowEmptyCollection()][string[]]$Culpables = @(),
        [Parameter(Mandatory = $true)][string[]]$Jars
    )
    $planes = New-Object System.Collections.Generic.List[object]
    # Los mods a los que les falta una clase tambien son culpables.
    $Culpables = @(@($Culpables) + @(Jars-NombradosEnCausa -Ctx $Ctx -Causa $Base.Causa -Jars $Jars) | Where-Object { $_ } | Select-Object -Unique)

    # 0) Lo que Modrinth dice que hace falta y no esta en el pack: primero
    #    lo que piden los mods del error; lo demas, todo junto, al final.
    $resto = $null
    $faltantes = @(Buscar-DependenciasFaltantes -Ctx $Ctx -Jars $Jars -Primero $Culpables)
    if ($faltantes.Count) {
        $archivos = @()
        foreach ($f in $faltantes) {
            $a = @(Obtener-VersionesCompatibles -Ctx $Ctx -Proyecto $f.Proyecto | ForEach-Object { Archivo-DeVersion $_ } | Where-Object { $_ }) | Select-Object -First 1
            if (-not $a) { continue }
            $a.Motivo = 'dependencia'
            $a.Depende = @($f.PedidoPor | ForEach-Object { $Ctx.ShaPorJar[$_] } | Where-Object { $_ })
            $quien = @($f.PedidoPor | Select-Object -First 2) -join ', '
            $archivos += @{ Archivo = $a; Quien = $quien; DelError = [bool](@($f.PedidoPor | Where-Object { $Culpables -contains $_ }).Count) }
        }
        foreach ($x in @($archivos | Where-Object { $_.DelError } | Select-Object -First 3)) {
            $planes.Add((Nuevo-Plan -Descripcion "agregar $($x.Archivo.Archivo) (lo necesita $($x.Quien), según Modrinth)" -ModsNuevos @($x.Archivo)))
        }
        $todos = @($archivos | Select-Object -First 6)
        if ($todos.Count -gt 1 -or ($todos.Count -eq 1 -and -not $todos[0].DelError)) {
            $resto = Nuevo-Plan -Descripcion "agregar lo que Modrinth dice que falta: $(@($todos | ForEach-Object { $_.Archivo.Archivo }) -join ', ')" -ModsNuevos @($todos | ForEach-Object { $_.Archivo })
        }
    }

    # 1) Lo que dice FML: dependencia que falta o en otra version.
    foreach ($p in @(Leer-ProblemasDeDependencias -Causa $Base.Causa)) {
        $jarMod = Buscar-JarDeModId -Ctx $Ctx -ModId $p.Mod -Jars $Jars
        $jarOtro = if ($p.Otro -in @('minecraft', 'neoforge', 'forge', 'fml', 'java')) { $null } else { Buscar-JarDeModId -Ctx $Ctx -ModId $p.Otro -Jars $Jars }
        if ($p.Tipo -eq 'requiere' -and -not $jarOtro -and $p.Otro -notin @('minecraft', 'neoforge', 'forge', 'fml', 'java')) {
            $pistas = @()
            if ($jarMod) {
                $v = Version-DeJar -Ctx $Ctx -Jar $jarMod
                if ($v) { $pistas = @(@($v.dependencies) | Where-Object { $_ -and $_.dependency_type -eq 'required' -and $_.project_id } | ForEach-Object { [string]$_.project_id }) }
            }
            $proyecto = Buscar-ProyectoDeModId -Ctx $Ctx -ModId $p.Otro -Pistas $pistas
            if ($proyecto) {
                $opciones = @(Obtener-VersionesCompatibles -Ctx $Ctx -Proyecto $proyecto | ForEach-Object { Archivo-DeVersion $_ } | Where-Object { $_ })
                foreach ($a in $opciones) { $a.Cumple = Cumple-Rango -Numero $a.Numero -Rango $p.Rango -Minecraft $Ctx.Minecraft }
                $opciones = @(@($opciones | Where-Object { $_.Cumple }) + @($opciones | Where-Object { -not $_.Cumple }) | Select-Object -First 2)
                if ($jarMod -and -not $Ctx.ShaPorJar.ContainsKey($jarMod)) { Identificar-EnModrinth -Ctx $Ctx -Jars @($jarMod) }
                foreach ($a in $opciones) {
                    $a.Motivo = 'dependencia'
                    # Asignado directo (no con "= if ..."): un if devuelve un
                    # solo elemento suelto, y Depende tiene que quedar lista.
                    $a.Depende = @()
                    if ($jarMod -and $Ctx.ShaPorJar.ContainsKey($jarMod)) { $a.Depende = @($Ctx.ShaPorJar[$jarMod]) }
                    $planes.Add((Nuevo-Plan -Descripcion "agregar $($a.Archivo) (lo necesita $($p.Mod))" -ModsNuevos @($a)))
                }
            }
        } elseif ($jarOtro) {
            foreach ($a in @(Buscar-OtrasVersiones -Ctx $Ctx -Jar $jarOtro -Max 2 -Rango $p.Rango)) { $planes.Add((Plan-DeReemplazo -Ctx $Ctx -Archivo $a)) }
        }
        if ($jarMod) {
            foreach ($a in @(Buscar-OtrasVersiones -Ctx $Ctx -Jar $jarMod -Max 2)) { $planes.Add((Plan-DeReemplazo -Ctx $Ctx -Archivo $a)) }
        }
    }

    # 2) Otras versiones de los culpables. Si el que tiene la clase que
    #    falta esta en el pack, los dos no se entienden por version: primero
    #    las de la epoca del otro.
    $porClase = @(Buscar-JarsPorClases -Ctx $Ctx -Causa $Base.Causa -RutaCrash $Base.RutaCrash -Jars $Jars | Where-Object { $Culpables -notcontains $_ })
    $fechaOtro = $null
    $fechaCulpable = $null
    if (@($Culpables).Count) { $fechaCulpable = Fecha-DeVersion (Version-DeJar -Ctx $Ctx -Jar @($Culpables)[0]) }
    if ($porClase.Count -eq 1 -and @($Culpables).Count) {
        # Uno de cada lado, alternados: no se sabe cual de los dos se
        # adelanto (Hazen'n Stuff vs Hazentouvelib).
        $fechaOtro = Fecha-DeVersion (Version-DeJar -Ctx $Ctx -Jar $porClase[0])
        $deUno = @(Buscar-OtrasVersiones -Ctx $Ctx -Jar @($Culpables)[0] -Max 2 -Cerca $fechaOtro)
        $deOtro = @(Buscar-OtrasVersiones -Ctx $Ctx -Jar $porClase[0] -Max 2 -Cerca $fechaCulpable)
        for ($i = 0; $i -lt 2; $i++) {
            if ($i -lt $deUno.Count) { $planes.Add((Plan-DeReemplazo -Ctx $Ctx -Archivo $deUno[$i])) }
            if ($i -lt $deOtro.Count) { $planes.Add((Plan-DeReemplazo -Ctx $Ctx -Archivo $deOtro[$i])) }
        }
    }
    foreach ($j in @($Culpables)) {
        foreach ($a in @(Buscar-OtrasVersiones -Ctx $Ctx -Jar $j -Max 3 -Cerca $fechaOtro)) { $planes.Add((Plan-DeReemplazo -Ctx $Ctx -Archivo $a)) }
    }

    # 3) Otras versiones de los mods con los que chocan: el que tiene la
    #    clase que falta, y las dependencias de los culpables.
    $contrapartes = @($porClase)
    foreach ($j in @($Culpables)) {
        $v = Version-DeJar -Ctx $Ctx -Jar $j
        if (-not $v) { continue }
        foreach ($d in @($v.dependencies)) {
            if (-not $d -or $d.dependency_type -ne 'required' -or -not $d.project_id) { continue }
            $jd = Jar-DeProyecto -Ctx $Ctx -Proyecto ([string]$d.project_id) -Jars $Jars
            if ($jd) { $contrapartes += $jd }
        }
    }
    foreach ($j in @($contrapartes | Where-Object { $Culpables -notcontains $_ } | Select-Object -Unique -First 3)) {
        $cerca = if ($porClase -contains $j) { $fechaCulpable } else { $null }
        foreach ($a in @(Buscar-OtrasVersiones -Ctx $Ctx -Jar $j -Max 2 -Cerca $cerca)) { $planes.Add((Plan-DeReemplazo -Ctx $Ctx -Archivo $a)) }
    }
    if ($resto) { $planes.Add($resto) }

    $vistos = New-Object 'System.Collections.Generic.HashSet[string]'
    @($planes | Where-Object { $_.Clave -and $vistos.Add($_.Clave) })
}

function Preparar-Plan {
    <#  Baja los .jar que agrega el plan. $false si alguno no se pudo bajar,
        o si su nombre choca con un mod del pack (se pisaria). #>
    param([Parameter(Mandatory = $true)]$Ctx, [Parameter(Mandatory = $true)]$Plan, [string[]]$Jars)
    foreach ($a in @($Plan.Agregar)) {
        if (@($Jars) -contains $a.Archivo) { return $false }
        # Un .jar con ese nombre que no puso la reparacion (esta en mods\ o
        # en la cuarentena): NO se usa, porque despues Quitar-Agregados lo
        # borraria (paso en una prueba el 30/09/2026 con cloth-config).
        if (-not $Ctx.Agregados.Contains($a.Archivo)) {
            foreach ($c in @($Ctx.CarpetaMods, $Ctx.CarpetaCuarentena)) {
                if (Test-Path -LiteralPath (Join-Path $c $a.Archivo)) { return $false }
            }
        }
        if (-not $a.Ruta -or -not (Test-Path -LiteralPath $a.Ruta)) { $a.Ruta = Bajar-Candidato -Ctx $Ctx -Archivo $a }
        if (-not $a.Ruta) { return $false }
    }
    $true
}

function Poner-Agregados {
    <#  Deja los .jar del plan en la cuarentena: Acomodar-Mods los mete en
        mods\ cuando estan entre los activos. #>
    param([Parameter(Mandatory = $true)]$Ctx, [Parameter(Mandatory = $true)]$Plan)
    foreach ($a in @($Plan.Agregar)) {
        $destino = Join-Path $Ctx.CarpetaCuarentena $a.Archivo
        if (-not (Test-Path -LiteralPath $destino) -and -not (Test-Path -LiteralPath (Join-Path $Ctx.CarpetaMods $a.Archivo))) {
            Copy-Item -LiteralPath $a.Ruta -Destination $destino -Force
        }
        [void]$Ctx.Agregados.Add($a.Archivo)
    }
}

function Quitar-Agregados {
    <#  Saca de mods\ y de la cuarentena los .jar de prueba (quedan en la
        carpeta de candidatos), menos los de $Menos. #>
    param([Parameter(Mandatory = $true)]$Ctx, [AllowEmptyCollection()][string[]]$Solo = $null, [AllowEmptyCollection()][string[]]$Menos = @())
    $nombres = if ($null -ne $Solo) { @($Solo) } else { @($Ctx.Agregados) }
    foreach ($n in $nombres) {
        if (@($Menos) -contains $n) { continue }
        if (-not $Ctx.Agregados.Contains($n)) { continue }   # nunca un .jar del pack
        foreach ($c in @($Ctx.CarpetaMods, $Ctx.CarpetaCuarentena)) {
            Remove-Item -LiteralPath (Join-Path $c $n) -Force -ErrorAction SilentlyContinue
        }
    }
}

function Activos-ConPlan {
    param([Parameter(Mandatory = $true)][string[]]$Activos, [Parameter(Mandatory = $true)]$Plan)
    @(@($Activos | Where-Object { @($Plan.Sacar) -notcontains $_ }) + @($Plan.Agregar | ForEach-Object { $_.Archivo }))
}

function Buscar-Reparacion {
    <#  Prueba los planes de Armar-PlanesDeReparacion (hasta agotar el tope
        de pruebas del contexto) y devuelve el primero con el que el juego
        anda, o $null. $Probar recibe un plan y devuelve lo mismo que
        Probar-Combinacion (Crashea/Causa/RutaCrash). Si con un cambio
        aparece una dependencia nueva que falta (tipico al subir de
        version), se agrega y se prueba otra vez. #>
    param(
        [Parameter(Mandatory = $true)]$Ctx,
        [Parameter(Mandatory = $true)]$Base,
        [AllowEmptyCollection()][string[]]$Culpables = @(),
        [Parameter(Mandatory = $true)][string[]]$Jars,
        [Parameter(Mandatory = $true)][scriptblock]$Probar
    )
    if ($Ctx.PruebasRestantes -le 0) { return $null }
    Identificar-EnModrinth -Ctx $Ctx -Jars $Jars
    $planes = @(Armar-PlanesDeReparacion -Ctx $Ctx -Base $Base -Culpables $Culpables -Jars $Jars | Where-Object { -not $Ctx.Probados.Contains($_.Clave) })
    if (-not $planes.Count) { return $null }
    Titulo 'Busco arreglarlo sin sacar mods (otra versión, o lo que le falta)'
    foreach ($plan in $planes) {
        if ($Ctx.PruebasRestantes -le 0) { Info 'Llegué al tope de pruebas para arreglar sin sacar mods.'; break }
        $planQueAnda = Probar-PlanDeReparacion -Ctx $Ctx -Plan $plan -Base $Base -Jars $Jars -Probar $Probar -Nivel 1
        if ($planQueAnda) { return $planQueAnda }
    }
    $null
}

function Es-OtroProblema {
    <#  Si el error que dio un plan es un problema NUEVO que no sale de lo
        que el plan cambio: el pack tenia mas de uno, y el plan arreglo el
        primero (el 03/10/2026: Tectonic sin Lithostitched y, atras,
        Hazen'n Stuff con otra version de Hazentouvelib). Cuenta tambien
        "falta tal mod" (cambiar X por otra version que necesita Y). No
        cuenta si el error nombra a un mod que el plan toco (ej. "moreculling
        is incompatible with sodium below 0.8" al bajar Sodium), ni si no
        nombra a ningun mod. #>
    param([Parameter(Mandatory = $true)]$Ctx, [Parameter(Mandatory = $true)]$Plan, [string]$Causa, [string]$CausaBase)
    if (-not $Causa -or $Causa -notmatch '^[a-z0-9_\-]+:\s') { return $false }
    if (Es-MismaFalla -Causa $Causa -CausaBase $CausaBase) { return $false }
    $problemas = @(Leer-ProblemasDeDependencias -Causa $Causa)
    if (@($problemas | Where-Object { $_.Tipo -eq 'requiere' }).Count) { return $true }
    $tocados = @()
    foreach ($j in @($Plan.Sacar)) { $r = Ruta-DeJar -Ctx $Ctx -Nombre $j; if ($r) { $tocados += @(Leer-ModIdsCacheados -RutaJar $r) } }
    foreach ($a in @($Plan.Agregar)) { if ($a.Ruta -and (Test-Path -LiteralPath $a.Ruta)) { $tocados += @(Leer-ModIdsCacheados -RutaJar $a.Ruta) } }
    $nombrados = @(@($Causa -split '\s*\|\s*' | ForEach-Object { if ($_ -match '^([a-z0-9_\-]+):\s') { $Matches[1] } }) + @($problemas | ForEach-Object { $_.Otro }))
    -not @($nombrados | Where-Object { $tocados -contains $_ }).Count
}

function Probar-PlanDeReparacion {
    <#  Prueba un plan; si el juego anda, lo devuelve. Si aparece OTRO
        problema (ver Es-OtroProblema), busca como arreglar ese tambien
        ENCIMA del mismo plan (hasta 3 por paso y 4 pasos en total). #>
    param(
        [Parameter(Mandatory = $true)]$Ctx,
        [Parameter(Mandatory = $true)]$Plan,
        [Parameter(Mandatory = $true)]$Base,
        [Parameter(Mandatory = $true)][string[]]$Jars,
        [Parameter(Mandatory = $true)][scriptblock]$Probar,
        [int]$Nivel = 1
    )
    if ($Ctx.PruebasRestantes -le 0) { return $null }
    if (-not $Ctx.Probados.Add($Plan.Clave)) { return $null }
    if (-not (Preparar-Plan -Ctx $Ctx -Plan $Plan -Jars $Jars)) { return $null }
    $Ctx.PruebasRestantes--
    Info "Pruebo: $($Plan.Descripcion)..."
    $r = & $Probar $Plan
    if (-not $r.Crashea) { Ok "Anda: $($Plan.Descripcion)."; return $Plan }
    Info "No alcanzó ($($r.Causa))."
    if ($Nivel -ge 4 -or $Ctx.PruebasRestantes -le 0) { return $null }
    if (-not (Es-OtroProblema -Ctx $Ctx -Plan $Plan -Causa $r.Causa -CausaBase $Base.Causa)) { return $null }
    # Lo que cambie sirvio aunque atras haya otro error: se anota, por si ese
    # no tiene arreglo y hay que sacar mods (sin perder este cambio).
    $alEntrar = if ($r -is [System.Collections.IDictionary]) { $r['AlEntrar'] } else { $r.PSObject.Properties['AlEntrar'] -and $r.AlEntrar }
    if (-not $alEntrar -and (-not $Ctx.Parcial -or $Ctx.Parcial.Nivel -lt $Nivel)) { $Ctx.Parcial = @{ Plan = $Plan; R = $r; Nivel = $Nivel } }

    Info 'Eso ya no es lo mismo: lo que cambié sirvió, pero hay otro problema atrás. Busco arreglar ese también.'
    $conPlan = @(Activos-ConPlan -Activos $Jars -Plan $Plan)
    $agregados = @($Plan.Agregar | ForEach-Object { $_.Archivo })
    $siguientes = @(Armar-PlanesDeReparacion -Ctx $Ctx -Base $r -Jars $conPlan |
        Where-Object { -not @(@($_.Sacar) | Where-Object { $agregados -contains $_ }).Count } | Select-Object -First 3)
    foreach ($extra in $siguientes) {
        if ($Ctx.PruebasRestantes -le 0) { break }
        $junto = Juntar-Planes -A $Plan -B $extra
        $planQueAnda = Probar-PlanDeReparacion -Ctx $Ctx -Plan $junto -Base $r -Jars $Jars -Probar $Probar -Nivel ($Nivel + 1)
        if ($planQueAnda) { return $planQueAnda }
    }
    $null
}

# ===================================================== retroalimentacion ===

function Buscar-EntradaManifiesto {
    <#  Encuentra, dentro de entrega.archivos del servidor.json, la entrada
        que corresponde a un .jar por nombre. Sirve para que el informe le
        pueda decir al dueno EXACTAMENTE que sha1/tamano tiene que borrar o
        reemplazar, en vez de que tenga que adivinar cual es cual. #>
    param(
        [Parameter(Mandatory = $true)]$Manifiesto,
        [Parameter(Mandatory = $true)][string]$NombreArchivo
    )
    # Un pack de Treehouse (casa local) no trae "entrega": no hay FTP que corregir.
    if (-not $Manifiesto.PSObject.Properties['entrega'] -or -not $Manifiesto.entrega -or -not $Manifiesto.entrega.PSObject.Properties['archivos']) { return $null }
    foreach ($a in @($Manifiesto.entrega.archivos)) {
        $n = Split-Path -Leaf ([string]$a.archivo)
        if ($n -eq $NombreArchivo) { return $a }
    }
    return $null
}

function Escribir-InformeJson {
    <#  Mismo resultado que Escribir-Informe pero en JSON, al lado del .txt
        (mismo nombre, extension .json), para que el panel del dueno lo
        pueda leer solo y decidir que mod no sumar al pack -sin que nadie
        tenga que copiar nada a mano. Sin BOM: es para que lo lea un programa,
        no para abrirlo en el Bloc de notas. #>
    param(
        [Parameter(Mandatory = $true)][string]$Ruta,
        [Parameter(Mandatory = $true)]$Manifiesto,
        [Parameter(Mandatory = $true)][int]$TotalMods,
        [Parameter(Mandatory = $true)][int]$Intentos,
        [Parameter(Mandatory = $true)][bool]$Crashea,
        [string]$CausaBase,
        [string[]]$Culpables,
        [bool]$Completo = $true,
        [string]$CarpetaFtp = '',
        $Conexion = $null,
        [hashtable]$Momentos = @{},
        [AllowEmptyCollection()][object[]]$ModsNuevos = @(),
        # Si no se pudo aislar: los mods que nombra el error (para el dueno).
        [AllowEmptyCollection()][string[]]$Sospechosos = @()
    )
    if ($null -eq $Culpables) { $Culpables = @() }
    if ($null -eq $ModsNuevos) { $ModsNuevos = @() }
    if ($null -eq $Sospechosos) { $Sospechosos = @() }

    $culpablesInfo = @()
    foreach ($m in @($Culpables)) {
        $entrada = Buscar-EntradaManifiesto -Manifiesto $Manifiesto -NombreArchivo $m
        $nuevo = @($ModsNuevos | Where-Object { $_.Reemplaza -eq $m }) | Select-Object -First 1
        $culpablesInfo += [ordered]@{
            archivo      = $m
            enManifiesto = [bool]$entrada
            sha1         = if ($entrada) { $entrada.sha1 } else { $null }
            tamano       = if ($entrada -and $entrada.PSObject.Properties['tamano']) { $entrada.tamano } else { $null }
            momento      = if ($Momentos.ContainsKey($m)) { $Momentos[$m] } else { 'abrir' }
            # Si no se pierde: el .jar de "agregar" que lo reemplaza.
            reemplazadoPor = if ($nuevo) { $nuevo.Archivo } else { $null }
        }
    }
    # Lo que el panel tiene que bajar de Modrinth y sumar al pack (con su
    # confirmacion): dependencias que faltaban u otras versiones.
    $agregarInfo = @()
    foreach ($a in @($ModsNuevos)) {
        $agregarInfo += [ordered]@{
            archivo   = $a.Archivo
            sha1      = $a.Sha1
            tamano    = $a.Tamano
            url       = $a.Url
            modrinth  = [ordered]@{ proyecto = $a.Proyecto; version = $a.Version }
            reemplaza = if ($a.Reemplaza) { $a.Reemplaza } else { $null }
            motivo    = $a.Motivo
        }
    }
    $reemplazados = @($ModsNuevos | Where-Object { $_.Reemplaza } | ForEach-Object { $_.Reemplaza })
    $sacrificados = @($Culpables | Where-Object { $_ -and $reemplazados -notcontains $_ }).Count

    $objeto = [ordered]@{
        tipo      = 'arreglo-modpack'
        fecha     = Get-Date -Format 'yyyy-MM-ddTHH:mm:ss'
        # Para que el panel sepa a que servidor va: primero mira carpetaFtp
        # (su id), despues carpeta; si ninguno coincide, usa el elegido.
        carpeta    = [string]$Manifiesto.carpeta
        carpetaFtp = $CarpetaFtp
        servidor  = [ordered]@{
            nombre    = $Manifiesto.nombre
            minecraft = $Manifiesto.minecraft
            cargador  = $Manifiesto.cargadorNombre
            version   = $Manifiesto.version
        }
        totalMods = $TotalMods
        intentos  = $Intentos
        crashea   = $Crashea
        causa     = if ($CausaBase) { $CausaBase } else { $null }
        causaIdentificada = [bool]$CausaBase
        culpables = $culpablesInfo
        agregar   = $agregarInfo
        # Cuantos mods se pierden de verdad (los reemplazados no cuentan).
        sacrificados = $sacrificados
        aislamientoCompleto = $Completo
        # Sin culpables ni arreglo: los mods que nombra el error.
        sospechosos = @($Sospechosos)
        # Resultado de probar entrar al servidor sin los culpables: true,
        # false, o null si no se pudo comprobar (servidor apagado).
        entra     = if ($Conexion) { $Conexion.Entra } else { $null }
    }

    $rutaJson = [System.IO.Path]::ChangeExtension($Ruta, 'json')
    $json = $objeto | ConvertTo-Json -Depth 6
    [System.IO.File]::WriteAllText($rutaJson, $json, (New-Object System.Text.UTF8Encoding($false)))
    return $rutaJson
}

function Escribir-Informe {
    <#  Deja por escrito, en un .txt en informes-doctor\, el resultado de la
        corrida: si crasheo o no, por que, y -lo mas importante- que hacer
        (y que NO hacer) en la carpeta que se sube al FTP para arreglarlo de
        forma definitiva. Este archivo es la "retroalimentacion" que le pidio
        el dueno: el launcher de los amigos nunca lo toca ni lo necesita, es
        para que el dueno sepa que cambiar en servidor.json. De paso escribe
        un .json hermano (mismo nombre) con lo mismo en forma de datos, para
        que el panel del dueno lo pueda leer solo. Devuelve la ruta del .txt
        que escribio. #>
    param(
        [Parameter(Mandatory = $true)]$Manifiesto,
        [Parameter(Mandatory = $true)][string]$CarpetaMods,
        [Parameter(Mandatory = $true)][int]$TotalMods,
        [Parameter(Mandatory = $true)][int]$Intentos,
        [Parameter(Mandatory = $true)][bool]$Crashea,
        [string]$CausaBase,
        [string[]]$Culpables,
        [bool]$Completo = $true,
        [string]$CarpetaFtp = '',
        $Conexion = $null,
        [hashtable]$Momentos = @{},
        [AllowEmptyCollection()][object[]]$ModsNuevos = @(),
        [AllowEmptyCollection()][string[]]$Sospechosos = @()
    )
    # Un [object[]] en $null no se arregla con @(): queda $null y .Count revienta.
    if ($null -eq $Culpables) { $Culpables = @() }
    if ($null -eq $ModsNuevos) { $ModsNuevos = @() }
    if ($null -eq $Sospechosos) { $Sospechosos = @() }

    $lineas = New-Object System.Collections.ArrayList
    $agregar = { param([string]$linea) [void]$lineas.Add($linea) }

    & $agregar '=========================================================='
    & $agregar 'INFORME DEL DOCTOR DE MODPACKS'
    & $agregar '=========================================================='
    & $agregar "Fecha: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
    & $agregar "Servidor probado: $($Manifiesto.nombre) - Minecraft $($Manifiesto.minecraft) con $($Manifiesto.cargadorNombre) $($Manifiesto.version)"
    & $agregar "Carpeta de mods probada: $CarpetaMods"
    & $agregar '(se sincronizó con el FTP justo antes de probar, o sea que es EXACTAMENTE lo que bajan tus amigos ahora mismo)'
    & $agregar "Mods totales en el FTP: $TotalMods"
    & $agregar "Intentos de prueba realizados: $Intentos"
    & $agregar ''

    if (-not $Crashea) {
        & $agregar 'RESULTADO: NO CRASHEA'
        & $agregar ''
        & $agregar 'Con el set de mods que tiene el FTP ahora mismo el juego arrancó bien.'
        & $agregar 'No hay ningún cambio que recomendar en servidor.json en este momento.'
    } else {
        & $agregar 'RESULTADO: CRASHEA'
        & $agregar ''
        if ($CausaBase) {
            & $agregar "Motivo del error (tipo de fallo): $CausaBase"
        } else {
            & $agregar 'Motivo del error: NO SE PUDO IDENTIFICAR (el juego se cerró sin dejar crash report'
            & $agregar 'ni una excepción clara en la salida de Java).'
            & $agregar 'OJO, RESULTADO MENOS CONFIABLE: sin saber el tipo de error, cualquier otro crash'
            & $agregar 'sin causa se tomó como "el mismo". Antes de sacar mods del FTP, confirmalo: sacá'
            & $agregar 'SOLO los de abajo en tu PC y fijate si el juego arranca.'
        }
        & $agregar ''
        if (-not @($Culpables).Count -and -not @($ModsNuevos).Count) {
            & $agregar 'NO SE PUDO AISLAR EL MOD CULPABLE: con ninguna parte del pack el error se repetía'
            & $agregar 'igual (no es un mod solo, o es una combinación de muchos).'
            if (@($Sospechosos).Count) {
                & $agregar 'El error nombra a estos mods (mirar primero esos: actualizarlos, o probar sin ellos):'
                foreach ($m in $Sospechosos) { & $agregar "  - $m" }
            }
        } elseif (-not @($Culpables).Count) {
            & $agregar 'No hay que sacar ningún mod: alcanza con lo de "ARREGLO SIN PERDER MODS" de abajo.'
        } else {
        if ($Completo) {
            & $agregar 'Mod(s) responsables (el grupo más chico que sigue provocando el MISMO error):'
        } else {
            & $agregar 'Mod(s) sospechosos (se llegó al límite de intentos sin poder aislar más -puede'
            & $agregar 'haber mods de más en esta lista por la interdependencia entre mods reales del pack.'
            & $agregar 'Confirmalo a mano antes de sacar nada del FTP):'
        }
        foreach ($m in $Culpables) { & $agregar "  - $m" }
        & $agregar ''
        & $agregar 'QUE HACER CON LA CARPETA DEL FTP (servidor.json / entrega.archivos):'
        $paso = 1
        & $agregar "  $paso. Sacá estos archivos de la carpeta que subís al FTP:"
        $paso++
        foreach ($m in $Culpables) { & $agregar "       - $m" }
        & $agregar "  $paso. En servidor.json, dentro de entrega.archivos, borra (o reemplaza si vas"
        & $agregar '     a subir una versión corregida) exactamente esta/estas entrada/s:'
        $paso++
        foreach ($m in $Culpables) {
            $entrada = Buscar-EntradaManifiesto -Manifiesto $Manifiesto -NombreArchivo $m
            & $agregar '       {'
            & $agregar "         ""archivo"": ""$m"","
            if ($entrada -and $entrada.PSObject.Properties['sha1']) {
                & $agregar "         ""sha1"": ""$($entrada.sha1)"","
            }
            if ($entrada -and $entrada.PSObject.Properties['tamano']) {
                & $agregar "         ""tamano"": $($entrada.tamano)"
            }
            & $agregar '       }'
            if (-not $entrada) {
                & $agregar '       (ojo: no encontré esta entrada en servidor.json con este nombre exacto;'
                & $agregar '       revisá que el nombre del archivo no haya cambiado entre la sincronización y ahora)'
            }
        }
        & $agregar "  $paso. Si en vez de sacarlo vas a poner una versión nueva del mismo mod: subí"
        & $agregar '     el .jar nuevo al FTP y cambiá esa entrada de servidor.json para que'
        & $agregar '     "archivo", "sha1" y "tamano" sean los del archivo nuevo (tienen que'
        & $agregar '     coincidir con el archivo real o tus amigos lo van a rechazar solos).'
        $paso++
        & $agregar "  $paso. No toques los demás mods: se probaron y no tienen nada que ver con este error."
        & $agregar ''
        & $agregar 'QUE NO HACER:'
        & $agregar '  - No saques ni cambies mods que no estén en la lista de arriba: no se probaron'
        & $agregar '    sueltos y sacarlos no soluciona este problema puntual (y le rompe el juego a'
        & $agregar '    tus amigos por las dudas).'
        & $agregar '  - No subas de nuevo el archivo viejo tal cual: mientras el nombre/sha1/tamano de'
        & $agregar '    servidor.json sigan apuntando a él, el launcher de tus amigos lo va a seguir bajando.'
        }
    }
    if (@($ModsNuevos).Count) {
        & $agregar ''
        & $agregar 'ARREGLO SIN PERDER MODS (probado: con esto el juego abre):'
        foreach ($a in @($ModsNuevos)) {
            if ($a.Reemplaza) { & $agregar "  - Cambiar $($a.Reemplaza) por $($a.Archivo) (versión $($a.Numero), de Modrinth)" }
            else { & $agregar "  - Agregar $($a.Archivo) (versión $($a.Numero), de Modrinth): faltaba" }
            & $agregar "      $($a.Url)"
            & $agregar "      sha1 $($a.Sha1), $($a.Tamano) bytes"
        }
        & $agregar '  El panel lo hace solo con el bloque del arreglo (pestaña "arreglos"), con tu confirmación.'
    }
    if ($Conexion) {
        & $agregar ''
        if ($Conexion.Entra -eq $true) { & $agregar 'ENTRAR AL SERVIDOR: SÍ, entro sin problemas.' }
        elseif ($Conexion.Entra -eq $false) { & $agregar "ENTRAR AL SERVIDOR: NO. $($Conexion.Motivo)" }
        else { & $agregar "ENTRAR AL SERVIDOR: sin comprobar. $($Conexion.Motivo)" }
    }
    & $agregar '=========================================================='

    $carpetaInformes = Join-Path $RaizScript 'informes-doctor'
    New-Item -ItemType Directory -Path $carpetaInformes -Force | Out-Null
    $marca = Get-Date -Format 'yyyy-MM-dd_HHmmss'
    $ruta = Join-Path $carpetaInformes "informe-$marca.txt"
    $texto = ($lineas -join "`r`n") + "`r`n"
    [System.IO.File]::WriteAllText($ruta, $texto, (New-Object System.Text.UTF8Encoding($true)))

    Escribir-InformeJson -Ruta $ruta -Manifiesto $Manifiesto -TotalMods $TotalMods -Intentos $Intentos `
        -Crashea $Crashea -CausaBase $CausaBase -Culpables $Culpables -Completo $Completo `
        -CarpetaFtp $CarpetaFtp -Conexion $Conexion -Momentos $Momentos -ModsNuevos $ModsNuevos -Sospechosos $Sospechosos | Out-Null

    return $ruta
}

# En Linux (PowerShell 7) una lista vacia llega distinta a las funciones: linux.ps1 lo empareja.
if ($env:OS -ne 'Windows_NT' -and (Test-Path variable:ArreglarListasVacias)) { . $ArreglarListasVacias }

# ======================================================================= main ===

if (-not $SoloFunciones) {
<#  Codigos de salida (los usa jugar.ps1 cuando abre esto con -DesdeLauncher):
      0 = lo arreglo en esta PC (aparto los culpables, o agrego/cambio de
          version lo que hacia falta): ya se puede jugar.
      3 = con el pack actual el juego abre (y entra, si se pudo comprobar):
          no hay nada que apartar.
      1 = no se pudo arreglar desde aca (o fallo algo). #>
$codigoSalida = 1
try {
    Titulo 'Arreglador de modpacks'
    Info 'Esto abre y cierra el juego varias veces para encontrar qué mod (o mods) está rompiendo todo. Puede tardar bastante: no toques el juego mientras tanto.'

    # Treehouse: una casa sin FTP (armada en el taller, traída de un .mrpack) deja al lado un local.json
    # con el mismo formato del servidor.json y los mods ya en la carpeta: no hay dueño ni nada que sincronizar.
    $rutaLocal = Join-Path $RaizScript 'local.json'
    $esLocal = Test-Path -LiteralPath $rutaLocal
    if ($esLocal) {
        $config = Leer-ConfigCruda
        if (-not $config -or -not $config.PSObject.Properties['nombre'] -or -not $config.nombre) { Falla 'A esta casa le falta tu nombre.'; Pausar-Y-Salir 1 }
        $config | Add-Member -NotePropertyName enlace -NotePropertyValue 'local' -Force
        $enlace = 'local'
        $manifiesto = Get-Content -LiteralPath $rutaLocal -Raw -Encoding UTF8 | ConvertFrom-Json
    } else {
    $config = Leer-Config
    if (-not $config) {
        Falla 'No hay una instalación previa (config.json vacío). Corré primero JUGAR.bat, dejalo instalar todo, y después volvé a correr esto.'
        Pausar-Y-Salir 1
    }
    $enlaceLocal = ''
    if ($config.PSObject.Properties['enlaceLocal']) { $enlaceLocal = [string]$config.enlaceLocal }
    $enlace = Resolver-EnlaceFtp -Enlace $config.enlace -EnlaceLocal (Armar-EnlaceEnCasa -Enlace $config.enlace -EnlaceLocal $enlaceLocal)
    if ($enlace -ne $config.enlace) {
        Info 'Contestó la IP de la red de casa: uso esa (más rápido, y evita el problema de NAT hairpin con la IP publica).'
    }

    Titulo 'Consultando el servidor'
    $manifiesto = Get-ManifiestoFtp -Enlace $enlace
    }
    Validar-Manifiesto -Manifiesto $manifiesto
    if (Es-SinCargador -Manifiesto $manifiesto) {
        Advertencia "Este servidor es sin mods ($($manifiesto.cargador)): no hay mods que revisar. Si el juego falla, avisale al dueño y pasale instalar-registro.txt."
        $codigoSalida = 3
        Pausar-Y-Salir 3
    }
    $carpetaJuego = Join-Path $env:APPDATA ".minecraft-$($manifiesto.carpeta)"
    if (-not (Test-Path -LiteralPath $carpetaJuego)) {
        Falla "No encuentro la carpeta de la instalación ($carpetaJuego). Corré JUGAR.bat primero."
        Pausar-Y-Salir 1
    }
    # Con el juego abierto no se pueden mover los .jar, y las pruebas
    # abririan otro juego encima.
    Esperar-JuegoCerrado -CarpetaJuego $carpetaJuego -CodigoSiSale 1
    $carpetaFtp = if ($esLocal) { '' } else { (ConvertFrom-EnlaceFtp -Enlace $config.enlace).Carpeta }
    if (-not $esLocal -and $manifiesto.PSObject.Properties['entrega'] -and $manifiesto.entrega -and $manifiesto.entrega.PSObject.Properties['carpeta'] -and $manifiesto.entrega.carpeta) {
        $carpetaFtp = [string]$manifiesto.entrega.carpeta
    }

    Titulo 'Revisando Java'
    $javaExe = Buscar-Java -Minimo $manifiesto.java
    if (-not $javaExe) { $javaExe = Conseguir-Java -Minimo $manifiesto.java -CarpetaJuego $carpetaJuego }
    Ok "Java: $javaExe"

    # Si cambiaste la version de NeoForge/Forge en servidor.json y todavia
    # no corriste jugar.ps1 con la nueva, sin esto no hay con que abrir el juego.
    Instalar-Cargador -Manifiesto $manifiesto -CarpetaJuego $carpetaJuego -JavaExe $javaExe -Enlace $enlace

    $carpetaMods = Join-Path $carpetaJuego 'mods'
    New-Item -ItemType Directory -Path $carpetaMods -Force | Out-Null
    $carpetaCuarentena = Join-Path $carpetaJuego 'mods-cuarentena-doctor'
    New-Item -ItemType Directory -Path $carpetaCuarentena -Force | Out-Null
    # Por si quedo algo de una corrida anterior que se corto a la mitad. Va
    # ANTES de sincronizar: asi, si alguno de esos mods ya no esta en
    # servidor.json, la sincronizacion lo saca como a cualquier otro sobrante.
    Get-ChildItem -LiteralPath $carpetaCuarentena -Filter '*.jar' -ErrorAction SilentlyContinue | ForEach-Object {
        $destino = Join-Path $carpetaMods $_.Name
        if (-not (Test-Path -LiteralPath $destino)) { Move-Item -LiteralPath $_.FullName -Destination $destino -Force }
        else { Remove-Item -LiteralPath $_.FullName -Force }
    }

    # Sin -Excluir a proposito: se prueba el pack COMPLETO del FTP, tambien
    # los mods que una corrida anterior aparto en esta PC.
    if (-not $esLocal) {
        Titulo 'Sincronizando mods con el FTP (el mismo set que bajan todos ahora mismo)'
        Sync-ModsFtp -Enlace $enlace -Carpeta $carpetaMods -Manifiesto $manifiesto | Out-Null
    }

    $todosLosMods = @(Get-ChildItem -LiteralPath $carpetaMods -Filter '*.jar' | Select-Object -ExpandProperty Name)
    if ($todosLosMods.Count -eq 0) {
        Falla 'La carpeta de mods está vacía. Nada para diagnosticar.'
        Pausar-Y-Salir 1
    }
    Ok "$($todosLosMods.Count) mods para revisar."
    # Quien necesita a quien: cada prueba lleva lo que sus mods necesitan, y
    # al apartar un mod se apartan tambien los que no andan sin el.
    $grafo = $null
    try {
        $grafo = Armar-GrafoDependencias -Jars $todosLosMods -Carpetas @($carpetaMods)
        $conDependencias = @($todosLosMods | Where-Object { @($grafo.Necesita[$_]).Count }).Count
        Escribir-Log "Dependencias: $conDependencias de $($todosLosMods.Count) mods necesitan otro mod del pack."
    } catch { Escribir-Log "No pude leer las dependencias entre mods: $($_.Exception.Message)" }
    [void](Obtener-IndiceDeClases -Jars $todosLosMods -Carpetas @($carpetaMods))

    $jsonPadre = Bajar-JuegoBase -Manifiesto $manifiesto -CarpetaJuego $carpetaJuego
    $ramLocal = 0
    if ($config.PSObject.Properties['ramGB']) { $ramLocal = [int]$config.ramGB }
    $comando = Armar-ComandoJuego -Manifiesto $manifiesto -JsonPadre $jsonPadre -CarpetaJuego $carpetaJuego -NombreJugador $config.nombre -RamOverrideGB $ramLocal

    $intentos = 0
    $causaBase = $null
    $rutaInforme = $null
    $conexion = $null
    $culpablesTotal = @()
    $sinAislar = $false
    $momentos = @{}
    $parametrosConexion = @{
        TodosLosMods = $todosLosMods; CarpetaMods = $carpetaMods; CarpetaCuarentena = $carpetaCuarentena
        JavaExe = $javaExe; Comando = $comando; CarpetaJuego = $carpetaJuego
        Direccion = [string]$manifiesto.direccion; NombreJugador = [string]$config.nombre
    }
    $parametrosInforme = @{
        Manifiesto = $manifiesto; CarpetaMods = $carpetaMods; TotalMods = $todosLosMods.Count
        CarpetaFtp = $carpetaFtp
    }

    function Probar {
        param([string[]]$Subconjunto)
        $script:intentos++
        # Con lo que esos mods necesitan: sin eso NeoForge frena antes por
        # "falta tal mod" y nunca se ve si el error original sigue.
        $conDeps = @(Sumar-Dependencias -Jars $Subconjunto -Grafo $script:grafo)
        $extra = $conDeps.Count - $Subconjunto.Count
        $detalle = if ($extra -gt 0) { " (+$extra que necesitan)" } else { '' }
        Info "Intento $($script:intentos): probando con $($Subconjunto.Count) de $($todosLosMods.Count) mods$detalle..."
        $r = Probar-Combinacion -ModsActivos $conDeps -TodosLosMods $todosLosMods -CarpetaMods $carpetaMods `
            -CarpetaCuarentena $carpetaCuarentena -JavaExe $javaExe -Comando $comando -CarpetaJuego $carpetaJuego -SegundosEspera $SegundosEspera
        # Fallo por OTRA cosa porque a un mod le falta una clase de un mod que
        # quedo afuera (lo necesita y no lo declara): se anota y se repite con
        # ese, hasta 2 veces. Si no, la busqueda se desvia (03/10/2026).
        for ($vuelta = 1; $vuelta -le 2 -and $r.Crashea -and $script:grafo -and -not (Es-MismaFalla -Causa $r.Causa -CausaBase $causaBase); $vuelta++) {
            $indice = Obtener-IndiceDeClases -Jars $todosLosMods -Carpetas @($carpetaMods, $carpetaCuarentena)
            if (-not (Aprender-DependenciasOcultas -Causa $r.Causa -Activos $conDeps -Grafo $script:grafo -Indice $indice)) { break }
            $conDeps = @(Sumar-Dependencias -Jars $Subconjunto -Grafo $script:grafo)
            $script:intentos++
            Info "Intento $($script:intentos): repito con lo que le faltaba ($($conDeps.Count) mods)..."
            $r = Probar-Combinacion -ModsActivos $conDeps -TodosLosMods $todosLosMods -CarpetaMods $carpetaMods `
                -CarpetaCuarentena $carpetaCuarentena -JavaExe $javaExe -Comando $comando -CarpetaJuego $carpetaJuego -SegundosEspera $SegundosEspera
        }
        if (-not $r.Crashea) { return $false }
        Es-MismaFalla -Causa $r.Causa -CausaBase $causaBase
    }

    # Reparar sin sacar mods (ver Buscar-Reparacion). $reparacion es el plan
    # aceptado: se prueba abriendo el juego Y entrando al servidor.
    $reparacion = $null
    $conexionReparacion = $null
    $activosReparacion = @()
    $ctxReparacion = $null
    try {
        $ctxReparacion = Nuevo-ContextoReparacion -Manifiesto $manifiesto -CarpetaMods $carpetaMods -CarpetaCuarentena $carpetaCuarentena -CarpetaJuego $carpetaJuego
    } catch { Escribir-Log "No pude preparar la reparacion sin sacar mods: $($_.Exception.Message)" }

    function Intentar-Reparar {
        param($Base, [AllowEmptyCollection()][string[]]$Culpables = @(), [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Activos)
        if (-not $script:ctxReparacion -or $script:reparacion) { return $null }
        $script:activosReparacion = $Activos
        $plan = $null
        try {
            $plan = Buscar-Reparacion -Ctx $script:ctxReparacion -Base $Base -Culpables $Culpables -Jars $Activos -Probar {
                param($propuesta)
                Poner-Agregados -Ctx $script:ctxReparacion -Plan $propuesta
                $activosPlan = Activos-ConPlan -Activos $script:activosReparacion -Plan $propuesta
                $todos = @(@($script:todosLosMods) + @($script:ctxReparacion.Agregados) | Select-Object -Unique)
                $script:intentos++
                $r = Probar-Combinacion -ModsActivos $activosPlan -TodosLosMods $todos -CarpetaMods $script:carpetaMods `
                    -CarpetaCuarentena $script:carpetaCuarentena -JavaExe $script:javaExe -Comando $script:comando -CarpetaJuego $script:carpetaJuego -SegundosEspera $script:SegundosEspera
                if ($r.Crashea) { return $r }
                # Que abra no alcanza: tiene que dejar entrar al servidor.
                $p = $script:parametrosConexion.Clone()
                $p.TodosLosMods = $todos
                $c = Comprobar-Entrada -ModsActivos $activosPlan @p
                if ($c.Entra -eq $false) {
                    return @{ Crashea = $true; Causa = $(if ($c.Causa) { $c.Causa } else { $c.Motivo }); RutaCrash = $c.RutaCrash; AlEntrar = $true }
                }
                $script:conexionReparacion = $c
                @{ Crashea = $false; Causa = $null; RutaCrash = $null }
            }
        } catch {
            Escribir-Log "La reparacion sin sacar mods fallo: $($_.Exception.Message) $($_.ScriptStackTrace)"
            Advertencia "No pude probar arreglarlo sin sacar mods ($($_.Exception.Message)). Sigo con lo de siempre."
            $plan = $null
        }
        $aceptados = @(if ($plan) { $plan.Agregar | ForEach-Object { $_.Archivo } })
        Quitar-Agregados -Ctx $script:ctxReparacion -Menos $aceptados
        if ($plan) {
            $script:reparacion = $plan
            $script:conexion = $script:conexionReparacion
        }
        $plan
    }

    function Intentar-RepararAlEntrar {
        <#  Si el juego crasheo al ENTRAR (hay crash report), prueba otras
            versiones del mod que senala y de los mods con los que choca. #>
        param([Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Activos)
        $c = $script:conexion
        if (-not $c -or $c.Entra -ne $false -or -not $c.RutaCrash) { return $null }
        $sospechosos = @(Buscar-ModsCulpablesEnCrash -RutaCrash $c.RutaCrash -Candidatos $Activos -CarpetaMods $script:carpetaMods)
        Intentar-Reparar -Base @{ Causa = $c.Causa; RutaCrash = $c.RutaCrash } -Culpables $sospechosos -Activos $Activos
    }

    try {
        Titulo $(if ($esLocal) { 'Prueba inicial (con todos los mods del pack)' } else { 'Prueba inicial (con todos los mods, como los tiene el FTP ahora)' })
        $base = Probar-Combinacion -ModsActivos $todosLosMods -TodosLosMods $todosLosMods -CarpetaMods $carpetaMods `
            -CarpetaCuarentena $carpetaCuarentena -JavaExe $javaExe -Comando $comando -CarpetaJuego $carpetaJuego -SegundosEspera $SegundosEspera
        $intentos++

        if ($base.Crashea -and $base['BaseFalta']) {
            # No se busca culpable: sacando mods "abre" por casualidad y el
            # informe culparia a mods sanos (28/11/2026, zambra).
            Advertencia 'El juego no encontró el Minecraft de base (NeoForge lo ve como "[MISSING]"). Eso no es un mod del pack, así que no busco culpables ni armo informe para el dueño.'
            Info 'Suele quedar algo colgado de la vez anterior: cerrá Treehouse y volvé a abrirlo; si sigue, reiniciá la compu.'
            $codigoSalida = 3
        } elseif (-not $base.Crashea) {
            Ok 'Con el set de mods que tiene el FTP ahora mismo el juego abre bien (no crashea al abrir).'
            $conexion = Comprobar-Entrada -ModsActivos $todosLosMods @parametrosConexion
            $causaAlEntrar = $conexion.Causa
            # Antes de sacar el mod que revienta al entrar, otra version.
            $plan = Intentar-RepararAlEntrar -Activos $todosLosMods
            if ($plan) {
                $culpablesTotal = @($plan.Sacar)
                foreach ($m in $culpablesTotal) { $momentos[$m] = 'entrar' }
                Titulo 'Resultado'
                Ok "El juego abría bien pero crasheaba al entrar al servidor. Se arregla sin perder mods: $($plan.Descripcion)."
                $rutaInforme = Escribir-Informe @parametrosInforme -Intentos $intentos -Crashea $true -CausaBase $causaAlEntrar `
                    -Culpables $culpablesTotal -Completo $true -Conexion $conexion -Momentos $momentos -ModsNuevos $plan.Agregar
            } else {
                $alEntrar = Resolver-CrashAlEntrar -Activos $todosLosMods -Conexion $conexion -Parametros $parametrosConexion
                $conexion = $alEntrar.Conexion
                if ($alEntrar.Culpables.Count) {
                    $culpablesTotal = @($alEntrar.Culpables)
                    foreach ($m in $culpablesTotal) { $momentos[$m] = 'entrar' }
                    Titulo 'Resultado'
                    Ok 'El juego abría bien pero crasheaba al entrar al servidor. Culpable:'
                    foreach ($m in $culpablesTotal) { Write-Host "   - $m" -ForegroundColor Yellow }
                    Ok "Motivo: $($alEntrar.Causa)"
                    $rutaInforme = Escribir-Informe @parametrosInforme -Intentos $intentos -Crashea $true -CausaBase $alEntrar.Causa `
                        -Culpables $culpablesTotal -Completo $true -Conexion $conexion -Momentos $momentos
                } else {
                    $rutaInforme = Escribir-Informe @parametrosInforme -Intentos $intentos -Crashea $false -Conexion $conexion
                }
            }
        } else {
            $causaBase = $base.Causa
            if ($causaBase) {
                Advertencia "Confirmado: crashea. Motivo: $causaBase"
            } else {
                Advertencia 'Confirmado: crashea, pero no deja crash report ni una excepción clara en la salida de Java. Sigo igual, pero el resultado va a ser menos confiable (lo aclaro en el informe).'
            }

            # Primero, arreglarlo sin sacar nada: si el error dice que falta
            # una dependencia o que un mod choca con otro, se prueba agregar
            # lo que falta u otra version (1 a 3 intentos).
            $sospechosos = @(Buscar-SospechososAlAbrir -Causa $base.Causa -RutaCrash $base.RutaCrash -Candidatos $todosLosMods -CarpetaMods $carpetaMods)
            $plan = Intentar-Reparar -Base $base -Culpables $sospechosos -Activos $todosLosMods
            $minimo = @()
            $completo = $true
            $sinAislar = $false

            if (-not $plan) {
                # Si otra version arreglo el primer error pero el de atras no
                # tuvo arreglo, se sigue desde ahi: queda esa version y se sacan
                # solo los mods del error de atras (antes se sacaba tambien el
                # que ya andaba con la otra version, 31/10/2026 con CustomSkinLoader).
                $parcial = if ($ctxReparacion) { $ctxReparacion.Parcial }
                $conParcial = $false
                $atajo = $null
                if ($parcial) {
                    Poner-Agregados -Ctx $ctxReparacion -Plan $parcial.Plan
                    $nuevos = @($parcial.Plan.Agregar | ForEach-Object { $_.Archivo })
                    $todosParcial = @(@($todosLosMods) + $nuevos | Select-Object -Unique)
                    $activosParcial = @(Activos-ConPlan -Activos $todosLosMods -Plan $parcial.Plan)
                    Info "Me quedo con lo que sirvió ($($parcial.Plan.Descripcion)) y sigo con el error de atrás: $($parcial.R.Causa)"
                    $atajo = Buscar-ArregloDirecto -Base $parcial.R -Probar {
                        param($activos)
                        $script:intentos++
                        Probar-Combinacion -ModsActivos $activos -TodosLosMods $todosParcial -CarpetaMods $carpetaMods `
                            -CarpetaCuarentena $carpetaCuarentena -JavaExe $javaExe -Comando $comando -CarpetaJuego $carpetaJuego -SegundosEspera $SegundosEspera
                    } -TodosLosMods $activosParcial -CarpetaMods $carpetaMods -Grafo $grafo
                    if ($atajo) {
                        # Si el atajo saco un .jar que habia puesto el plan, ese
                        # cambio no queda (el original sigue afuera por Sacar).
                        $siguen = @($parcial.Plan.Agregar | Where-Object { $atajo -notcontains $_.Archivo })
                        $reparacion = Nuevo-Plan -Descripcion $parcial.Plan.Descripcion -Sacar $parcial.Plan.Sacar -ModsNuevos $siguen
                        $parametrosConexion.TodosLosMods = $todosParcial
                        $atajo = @(@($parcial.Plan.Sacar) + @($atajo | Where-Object { $nuevos -notcontains $_ }) | Select-Object -Unique)
                        $conParcial = $true
                    } else {
                        Quitar-Agregados -Ctx $ctxReparacion -Solo $nuevos
                    }
                }
                # Atajo: muchas veces el propio error dice que mod es (una
                # dependencia que falta, o un Mixin "from mod X"). Se prueba sin
                # ese primero: 1 o 2 intentos en vez de 10 o mas.
                if (-not $atajo) {
                    $atajo = Buscar-ArregloDirecto -Base $base -Probar {
                        param($activos)
                        $script:intentos++
                        Probar-Combinacion -ModsActivos $activos -TodosLosMods $todosLosMods -CarpetaMods $carpetaMods `
                            -CarpetaCuarentena $carpetaCuarentena -JavaExe $javaExe -Comando $comando -CarpetaJuego $carpetaJuego -SegundosEspera $SegundosEspera
                    } -TodosLosMods $todosLosMods -CarpetaMods $carpetaMods -Grafo $grafo
                }

                if ($atajo) {
                    $minimo = @($atajo)
                    Titulo 'Resultado'
                    Ok "Con $intentos intentos, se encontró que mod(s) provocan el error:"
                } else {
                    Titulo 'Buscando el/los mods responsables (esto va a tardar varios intentos)...'
                    $resultadoDdmin = Encontrar-MinimoQueFalla -Items $todosLosMods -Probar { param($s) Probar -Subconjunto $s }
                    $minimo = @($resultadoDdmin.Minimo)
                    $completo = [bool]$resultadoDdmin.Completo
                    if ($completo) {
                        $minimo = @(Afinar-SiEsLibreria -Minimo $minimo -Grafo $grafo -Probar { param($s) Probar -Subconjunto $s })
                    }
                    Titulo 'Resultado'
                    if ($completo) {
                        Ok "Con $intentos intentos, se encontró el grupo mínimo que provoca el error:"
                    } else {
                        Advertencia "Se probaron $intentos combinaciones (el límite de seguridad para no seguir abriendo Minecraft sin parar) y no se pudo aislar del todo. Esto es lo más chico que se encontró, pero puede tener mods de más que no tienen la culpa:"
                    }
                }

                # Sacar un mod obliga a sacar tambien los que no andan sin el.
                # (el atajo con la otra version ya los aparto, y el cambiado no cuenta)
                $dependientes = @(if (-not $conParcial) { Buscar-Dependientes -Jars $minimo -Universo $todosLosMods -Grafo $grafo })
                $quedan = $todosLosMods.Count - $minimo.Count - $dependientes.Count
                if (-not $minimo.Count -or $quedan -lt [Math]::Ceiling($todosLosMods.Count / 2)) {
                    # No se aislo nada que valga: apartar medio pack no es
                    # un arreglo (y con 0 mods ni siquiera hay que probar).
                    $sinAislar = $true
                    $minimo = @()
                    $completo = $false
                    Titulo 'Resultado'
                    Advertencia "Después de $intentos pruebas no pude encontrar qué mod rompe el juego: no es uno solo, o es una combinación de muchos."
                    $nombrados = @($sospechosos | Select-Object -First 3)
                    if ($nombrados.Count) { Info "El error nombra a: $($nombrados -join ', '). Es lo primero que tiene que mirar el dueño." }
                    if ($causaBase) { Info "Motivo: $causaBase" }
                } else {
                    foreach ($m in $minimo) { Write-Host "   - $m" -ForegroundColor Yellow; $momentos[$m] = 'abrir' }
                    if ($conParcial) { Ok "Y queda lo que sí anduvo: $($reparacion.Descripcion)." }
                    if ($causaBase) { Ok "Motivo: $causaBase" } else { Advertencia 'Motivo: no identificado (resultado menos confiable).' }
                    if ($dependientes.Count) {
                        Info "Sin ese, también hay que apartar lo que no anda sin él: $($dependientes -join ', ')."
                        foreach ($m in $dependientes) { $momentos[$m] = 'abrir' }
                    }

                    # Ya se sabe quienes son: antes de sacarlos, otras versiones
                    # de ellos o de los mods con los que chocan.
                    if ($minimo.Count -le 5) { $plan = Intentar-Reparar -Base $base -Culpables $minimo -Activos $todosLosMods }
                    $minimo = @(@($minimo) + $dependientes | Select-Object -Unique)
                }
            }

            if ($plan) {
                $culpablesTotal = @($plan.Sacar)
                foreach ($m in $culpablesTotal) { $momentos[$m] = 'abrir' }
                Titulo 'Resultado'
                if ($minimo.Count) { Ok 'Pero no hace falta sacarlos.' }
                Ok "Se arregla sin perder mods: $($plan.Descripcion)."
                $completo = $true
            } elseif ($sinAislar) {
                $culpablesTotal = @()
            } else {
                # Que abra sin esos mods no alcanza: si alguno tambien lo tiene
                # el servidor, sacarlo del cliente hace que no deje entrar.
                $sinCulpables = @(@($todosLosMods) + @(if ($reparacion) { $reparacion.Agregar | ForEach-Object { $_.Archivo } }) | Where-Object { $minimo -notcontains $_ })
                $conexion = Comprobar-Entrada -ModsActivos $sinCulpables @parametrosConexion
                $causaAlEntrar = $conexion.Causa
                $plan = Intentar-RepararAlEntrar -Activos $sinCulpables
                if ($plan) {
                    foreach ($m in @($plan.Sacar)) { $momentos[$m] = 'entrar' }
                    $culpablesTotal = @($minimo) + @($plan.Sacar)
                    Ok "Además, sin esos el juego crasheaba al entrar al servidor ($causaAlEntrar). Eso se arregla sin perder mods: $($plan.Descripcion)."
                } else {
                    $alEntrar = Resolver-CrashAlEntrar -Activos $sinCulpables -Conexion $conexion -Parametros $parametrosConexion
                    $conexion = $alEntrar.Conexion
                    $culpablesTotal = @($minimo) + @($alEntrar.Culpables)
                    if ($alEntrar.Culpables.Count) {
                        foreach ($m in $alEntrar.Culpables) { $momentos[$m] = 'entrar' }
                        Ok 'Además, sin esos el juego crasheaba al entrar al servidor por:'
                        foreach ($m in $alEntrar.Culpables) { Write-Host "   - $m" -ForegroundColor Yellow }
                        Ok "Motivo: $($alEntrar.Causa)"
                    }
                }
            }

            $agregarTotal = @(if ($plan) { $plan.Agregar } elseif ($reparacion) { $reparacion.Agregar })
            $nombradosInforme = @(if ($sinAislar) { $sospechosos })
            $rutaInforme = Escribir-Informe @parametrosInforme -Intentos $intentos -Crashea $true -CausaBase $causaBase `
                -Culpables $culpablesTotal -Completo $completo -Conexion $conexion -Momentos $momentos -ModsNuevos $agregarTotal `
                -Sospechosos $nombradosInforme
        }
    } finally {
        # Los .jar de prueba que no se usaron, afuera (solo quedan los del
        # arreglo aceptado, que ya estan en mods\ o en la cuarentena).
        if ($ctxReparacion) {
            $aceptados = @(if ($reparacion) { $reparacion.Agregar | ForEach-Object { $_.Archivo } })
            try { Quitar-Agregados -Ctx $ctxReparacion -Menos $aceptados } catch {}
            Remove-Item -LiteralPath $ctxReparacion.CarpetaCandidatos -Recurse -Force -ErrorAction SilentlyContinue
        }
        Titulo 'Devolviendo todos los mods a su lugar...'
        Get-ChildItem -LiteralPath $carpetaCuarentena -Filter '*.jar' -ErrorAction SilentlyContinue | ForEach-Object {
            $destino = Join-Path $carpetaMods $_.Name
            if (-not (Test-Path -LiteralPath $destino)) { Move-Item -LiteralPath $_.FullName -Destination $destino -Force }
            else { Remove-Item -LiteralPath $_.FullName -Force }
        }
        Ok 'Listo, la carpeta de mods quedó completa de nuevo.'
    }

    if ($rutaInforme) {
        Titulo 'Informe'
        Ok "Guardado en: $rutaInforme"
        $rutaInformeJson = [System.IO.Path]::ChangeExtension($rutaInforme, 'json')
        $agregadosFinal = @(if ($reparacion) { $reparacion.Agregar })
        $hayCulpables = $culpablesTotal.Count -gt 0 -or $agregadosFinal.Count -gt 0
        $noEntra = $conexion -and $conexion.Entra -eq $false

        if ($esLocal) {
            # Sin dueño: el arreglo va al pack mismo. Treehouse saca/agrega en el taller lo que diga acá.
            if ($hayCulpables) {
                foreach ($m in $culpablesTotal) { Remove-Item -LiteralPath (Join-Path $carpetaMods $m) -Force -ErrorAction SilentlyContinue }
                $sacados = @($culpablesTotal | Where-Object { @($agregadosFinal | ForEach-Object { $_.Reemplaza }) -notcontains $_ })
                if ($sacados.Count) { Ok "Saqué de la casa: $($sacados -join ', ')." }
                foreach ($a in $agregadosFinal) { Ok $(if ($a.Reemplaza) { "Cambié $($a.Reemplaza) por $($a.Archivo)." } else { "Agregué $($a.Archivo), que le faltaba." }) }
                $codigoSalida = 0
            } elseif ($sinAislar) {
                Advertencia 'No lo pude reducir a un mod que se pueda sacar. El informe dice qué error da y qué mods nombra.'
            } else {
                Ok 'Con el pack de ahora el juego abre sin problemas.'
                $codigoSalida = 3
            }
            if (Get-Command Enviar-Treehouse -ErrorAction SilentlyContinue) {
                Enviar-Treehouse @{ t = 'arreglo'; sacar = @($culpablesTotal); causa = [string]$causaBase
                    agregar = @($agregadosFinal | ForEach-Object { @{ archivo = $_.Archivo; url = $_.Url; reemplaza = $_.Reemplaza } })
                    nombrados = @(if ($sinAislar) { $sospechosos }); informe = $rutaInforme }
            }
        } elseif ($sinAislar -and -not $hayCulpables) {
            Write-Host ''
            Advertencia 'No lo pude arreglar desde esta PC: el problema está en el pack del dueño y no lo pude reducir a un mod que se pueda apartar.'
            Info "El informe (informes-doctor\$(Split-Path -Leaf $rutaInforme)) dice qué error da y qué mods nombra. No tiene tu clave."
            Copiar-InformeParaElDueno -RutaInforme $rutaInforme
            Olvidar-ArregloPendiente
        } elseif (-not $hayCulpables) {
            if ($noEntra) {
                Advertencia "El juego abre bien, pero el servidor no deja entrar: $($conexion.Motivo)"
                Info 'Eso no se arregla sacando mods de tu lado. Pasale al dueño el informe de arriba (no tiene tu clave).'
            } else {
                if ($conexion -and $conexion.Entra -eq $true) { Ok 'Con el pack de ahora el juego abre y entra al servidor sin problemas.' }
                else { Ok 'Con el pack de ahora el juego abre sin problemas (no pude comprobar entrar: el servidor no contestaba).' }
                $crudo = Leer-ConfigCruda
                if (@(Obtener-ModsExcluidos $crudo).Count -or @(Obtener-ModsAgregados $crudo).Count) {
                    Guardar-Config -Enlace $config.enlace -Nombre $config.nombre -ModsExcluidos @() -ModsAgregados @()
                    Ok 'Los cambios que había hecho el arreglador en esta PC ya no hacen falta: queda el pack tal cual lo tiene el dueño.'
                }
                Olvidar-ArregloPendiente
                $codigoSalida = 3
            }
        } elseif ($noEntra) {
            Write-Host ''
            Advertencia 'Sacando esos mods el juego abre, pero NO deja entrar al servidor: el servidor también los tiene, así que en esta PC no se pueden apartar. Lo tiene que arreglar el dueño en el pack (actualizar o sacar ese mod, para todos).'
            Copiar-InformeParaElDueno -RutaInforme $rutaInforme
        } else {
            Titulo 'Arreglando esta PC'
            Apartar-ModsEnEstaPc -Culpables $culpablesTotal -Manifiesto $manifiesto -CarpetaMods $carpetaMods -Config $config -Agregados $agregadosFinal
            $codigoSalida = 0
            if ($conexion -and $null -eq $conexion.Entra) {
                Advertencia 'Ojo: no pude comprobar que se entre al servidor sin esos mods (no contestaba). Que el juego abre si está comprobado.'
            }

            Write-Host ''
            $respuesta = (Leer-Linea 'Le querés mandar este arreglo al dueño del servidor, así lo arregla para todos? (ENTER = sí, o escribí "n")')
            if ($respuesta.Trim() -notmatch '^(n|no)$') {
                Mostrar-BloqueArreglo -RutaJson $rutaInformeJson
            } else {
                # Si habia uno anotado de antes, este lo reemplaza: no se recuerda mas.
                Olvidar-ArregloPendiente
                Info 'Ok, no se manda nada. El informe sigue guardado en informes-doctor\ por si después cambias de idea.'
            }
        }
    }

    if ($DesdeLauncher) { exit $codigoSalida }
    Pausar-Y-Salir $codigoSalida
} catch {
    Write-Host ''
    Falla "Algo falló: $($_.Exception.Message)"
    Escribir-Log "El arreglador fallo: $($_.Exception.Message) $($_.ScriptStackTrace)"
    Pausar-Y-Salir 1
}
}
