# Una casa de Treehouse = un servidor del launcher viejo. Treehouse copia este archivo y la lógica
# vieja (jugar.ps1, mods-por-ftp.ps1, arreglar-modpack.ps1, puente.ps1) a la carpeta de la casa y lo
# corre desde ahí: config.json, servidor-guardado.json, el registro y los informes del arreglador
# quedan en esa carpeta, igual que en el launcher viejo.
#
#   -Accion manifiesto  -Enlace ftp://...  -> lee el servidor.json del dueño (para mostrar qué hay)
#   -Accion instalar                       -> baja e instala todo, sin abrir el juego
#   -Accion jugar                          -> lo mismo y después abre el juego (y lo vigila)
#   -Accion skin -Ruta x.png -Modelo fino  -> manda la skin al receptor del dueño (-Borrar: la de siempre)
#
# Casas sin FTP (IP suelta, mundo propio, pack traído de otro launcher o armado en el taller): Treehouse
# deja al lado un local.json con el mismo formato del servidor.json, y los mods ya están en la carpeta.
#
# Habla con Treehouse con líneas JSON (ver puente.ps1).

param(
    [ValidateSet('manifiesto', 'instalar', 'jugar', 'skin')][string]$Accion = 'jugar',
    [string]$Enlace = '',
    [string]$Ruta = '',
    [string]$Modelo = 'clasico',
    [switch]$Borrar
)

# El enlace (con usuario y clave) llega por variable de entorno: por la línea de comandos lo veía cualquier programa.
if (-not $Enlace -and $env:TREEHOUSE_ENLACE) { $Enlace = $env:TREEHOUSE_ENLACE }
Remove-Item Env:TREEHOUSE_ENLACE -ErrorAction SilentlyContinue

$env:TREEHOUSE_PUENTE = Join-Path $PSScriptRoot 'puente.ps1'
. (Join-Path $PSScriptRoot 'jugar.ps1') -SoloFunciones

trap {
    Escribir-Log "Detalle del error: $(Ocultar-Clave ([string]$_.Exception)) $($_.ScriptStackTrace)"
    $local = $null
    try { $local = Get-ProblemaLocal -Falla $_.Exception } catch { }
    if ($local) { Falla $local } else { Falla (Ocultar-Clave $_.Exception.Message) }
    Pausar-Y-Salir 1
}

if (-not [Environment]::Is64BitOperatingSystem) {
    Falla 'Tu Windows es de 32 bits, y el Minecraft de ahora necesita Windows de 64 bits. En esta compu no se puede jugar a este servidor.'
    Pausar-Y-Salir 1
}

# ------------------------------------------------------------ manifiesto ---
if ($Accion -eq 'manifiesto') {
    $problema = Probar-Enlace $Enlace
    if ($problema) { Falla $problema; Pausar-Y-Salir 2 }
    Titulo 'Consultando el servidor'
    try {
        # una casa ya armada puede tener el link de la red de casa (el router no deja entrar por la IP de afuera)
        $cfgM = Leer-ConfigCruda
        $localM = if ($cfgM -and $cfgM.PSObject.Properties['enlaceLocal']) { [string]$cfgM.enlaceLocal } else { '' }
        $m = Get-ManifiestoFtp -Enlace (Resolver-EnlaceFtp -Enlace $Enlace -EnlaceLocal $localM)
    } catch {
        # igual que al jugar: si por internet no contesta, puede estar en la misma red de casa
        if (-not $_.Exception.Data.Contains('TipoFtp') -or [string]$_.Exception.Data['TipoFtp'] -ne 'red') { throw }
        $primera = $_.Exception
        Info 'Por internet no contesta. Me fijo si está en tu misma red de casa…'
        $enCasa = Buscar-ServidorEnCasa -Enlace $Enlace -OtrasIps @()
        if (-not $enCasa) { throw $primera }
        $m = Get-ManifiestoFtp -Enlace $enCasa
    }
    $mods = 0
    if ($m.PSObject.Properties['mods']) { $mods = @($m.mods).Count }
    Enviar-Treehouse @{ t = 'manifiesto'; nombre = [string]$m.nombre; minecraft = [string]$m.minecraft; cargador = [string]$m.cargadorNombre
        version = [string]$m.version; mods = $mods; direccion = [string]$m.direccion; pirata = [bool]$m.pirata; ram = [int]$m.ram }
    Pausar-Y-Salir 0
}

# ------------------------------------------------------------------ skin ---
if ($Accion -eq 'skin') {
    $config = Leer-Config
    $m = Get-ManifiestoParaSkins
    $avisar = { param($ok, $texto) Enviar-Treehouse @{ t = 'skin'; ok = [bool]$ok; m = [string]$texto }; Pausar-Y-Salir 0 }
    if (-not $config -or -not (Test-PackConSkins -Manifiesto $m)) { & $avisar $false 'El pack de este servidor no trae CustomSkinLoader: ahí nadie vería la skin.' }
    $jugador = [string]$config.nombre
    $clave = Get-ClaveGuardada -Nombre $jugador
    if (-not $clave) { & $avisar $false "Primero entrá una vez a este servidor como ${jugador}: ahí elegís tu clave." }
    $enlaceLocal = ''
    if ($config.PSObject.Properties['enlaceLocal']) { $enlaceLocal = [string]$config.enlaceLocal }
    $script:PedidoSkin = @{ Jugador = $jugador; Clave = $clave; Manifiesto = $m; Enlace = [string]$config.enlace; EnlaceLocal = $enlaceLocal; CarpetaJuego = (Join-Path $env:APPDATA ".minecraft-$($m.carpeta)") }
    $r = if ($Borrar) { Mandar-SkinPedida -Borrar } else { Mandar-SkinPedida -Ruta $Ruta -Modelo $Modelo }
    $script:PedidoSkin = $null
    & $avisar $r.Ok $r.Error
}

# ------------------------------------------------- instalar y jugar ---
$rutaLocal = Join-Path $PSScriptRoot 'local.json'
$esLocal = Test-Path -LiteralPath $rutaLocal
if ($esLocal) {
    $config = Leer-ConfigCruda
    if (-not $config -or -not $config.PSObject.Properties['nombre'] -or -not $config.nombre) { Falla 'A esta casa le falta tu nombre.'; Pausar-Y-Salir 2 }
    $enlace = 'local'
} else {
    $config = Leer-Config
    if (-not $config) {
        $cruda = Leer-ConfigCruda
        if ($cruda -and $cruda.PSObject.Properties['enlace'] -and $cruda.enlace) { Falla 'A esta casa le falta tu nombre: tocá tu personaje en el bosque y elegilo.' }
        else { Falla 'A esta casa le falta el link del dueño: pedíselo y pegalo en Ajustes de la casa.' }
        Pausar-Y-Salir 2
    }
    $enlace = [string]$config.enlace
}
$nombreJugador = [string]$config.nombre
$enlaceLocal = ''
if ($config.PSObject.Properties['enlaceLocal']) { $enlaceLocal = [string]$config.enlaceLocal }

# ---- consultar el servidor (jugar.ps1, flujo principal: igual, con botones en vez de teclado)
$manifiesto = $null
$enlaceFtp = $enlace
$intentosEnlace = 0
$sinFtp = $false
$yaBusqueEnCasa = $false
$yaProbeUltimaIp = $false
if ($esLocal) {
    $manifiesto = Get-Content -LiteralPath $rutaLocal -Raw -Encoding UTF8 | ConvertFrom-Json
    $sinFtp = $true
} else { Titulo 'Consultando el servidor' }
while (-not $esLocal) {
    try {
        $enlaceFtp = Resolver-EnlaceFtp -Enlace $enlace -EnlaceLocal (Armar-EnlaceEnCasa -Enlace $enlace -EnlaceLocal $enlaceLocal)
        if ($enlaceFtp -ne $enlace) { Info 'Contestó la IP de la red de casa: uso esa para los mods.' }
        $manifiesto = Get-ManifiestoFtp -Enlace $enlaceFtp
        Guardar-ManifiestoLocal -Manifiesto $manifiesto -Enlace $enlace
        if ($enlaceFtp -eq $enlace) { Anotar-UltimaIpFtp -EnlaceUsado $enlace }
        $conNombre = Get-EnlaceConNombreFijo -Enlace $enlace -Manifiesto $manifiesto
        if ($conNombre) {
            $enlace = $conNombre
            Guardar-Config -Enlace $enlace -Nombre $nombreJugador
            Info 'El servidor tiene una dirección fija: la anoto, así aunque cambie la IP del dueño seguís entrando.'
        }
        break
    } catch {
        $intentosEnlace++
        $tipoFalla = 'otro'
        if ($_.Exception.Data.Contains('TipoFtp')) { $tipoFalla = [string]$_.Exception.Data['TipoFtp'] }
        if ($tipoFalla -eq 'red' -and -not $yaProbeUltimaIp) {
            $yaProbeUltimaIp = $true
            $conIp = Get-EnlaceConUltimaIp -Enlace $enlace
            if ($conIp) {
                try {
                    $manifiesto = Get-ManifiestoFtp -Enlace $conIp
                    $enlaceFtp = $conIp
                    Guardar-ManifiestoLocal -Manifiesto $manifiesto -Enlace $enlace
                    Info 'El nombre del servidor no anduvo, pero sí la última dirección conocida: sigo con esa.'
                    break
                } catch { Escribir-Log "Tampoco contesta la ultima IP: $($_.Exception.Message)" }
            }
        }
        if ($tipoFalla -eq 'red' -and -not $yaBusqueEnCasa) {
            $yaBusqueEnCasa = $true
            Info 'El servidor no contesta por internet. Me fijo si está en tu misma red de casa…'
            $enCasa = Buscar-ServidorEnCasa -Enlace $enlace -OtrasIps @(Get-UltimaIpFtp)
            if ($enCasa -and $enCasa -ne (Armar-EnlaceEnCasa -Enlace $enlace -EnlaceLocal $enlaceLocal)) {
                $enlaceLocal = $enCasa
                Guardar-EnlaceLocal -EnlaceLocal $enCasa
                Ok 'Lo encontré: estás en la misma casa que el servidor.'
                $intentosEnlace--
                continue
            }
        }
        Falla $_.Exception.Message
        Escribir-Log "Tipo de falla del FTP: $tipoFalla"
        if ($tipoFalla -eq 'red') {
            $guardado = Leer-ManifiestoGuardado -Enlace $enlace
            if ($guardado -and $Accion -eq 'jugar') {
                $op = Preguntar-Opcion -Texto 'La compu del dueño no contesta. Tenés todo instalado de la vez anterior: ¿abro el juego con eso?' -Botones @('Abrir el juego', 'Reintentar', 'Dejarlo') -PorDefecto 0
                if ($op -eq 0) { $manifiesto = $guardado; $sinFtp = $true; break }
                if ($op -eq 2) { Pausar-Y-Salir 1 }
                continue
            }
        }
        if ($tipoFalla -eq 'clave') {
            Falla 'El link ya no sirve (el dueño lo cambió). Pedile el nuevo y pegalo en los ajustes de la casa.'
            Pausar-Y-Salir 3
        }
        if ($intentosEnlace -ge 3) { Pausar-Y-Salir 1 }
        $op = Preguntar-Opcion -Texto 'No pude conectar con el servidor.' -Botones @('Reintentar', 'Dejarlo') -PorDefecto 0
        if ($op -eq 1) { Pausar-Y-Salir 1 }
    }
}

if ($manifiesto.PSObject.Properties['completo'] -and -not $manifiesto.completo) {
    Falla "El servidor todavía no está listo para instalar: $($manifiesto.porque)"
    Pausar-Y-Salir 1
}
Validar-Manifiesto -Manifiesto $manifiesto
if (-not $manifiesto.pirata -and -not $env:TREEHOUSE_MC_TOKEN) {
    Falla 'Este servidor pide cuenta original de Minecraft: entrá con tu cuenta de Microsoft (tocá tu personaje) y probá de nuevo.'
    Pausar-Y-Salir 4
}
$tipoLocal = ''
if ($esLocal -and $manifiesto.PSObject.Properties['tipo']) { $tipoLocal = [string]$manifiesto.tipo }
$mundoLocal = ''
if ($esLocal -and $manifiesto.PSObject.Properties['mundo']) { $mundoLocal = [string]$manifiesto.mundo }
Enviar-Treehouse @{ t = 'servidor'; nombre = [string]$manifiesto.nombre; minecraft = [string]$manifiesto.minecraft; cargador = [string]$manifiesto.cargadorNombre
    version = [string]$manifiesto.version; direccion = [string]$manifiesto.direccion; mods = $(if ($manifiesto.PSObject.Properties['mods']) { @($manifiesto.mods).Count } else { 0 }) }

$nombreInstancia = ''
if ($config.PSObject.Properties['nombreInstancia']) { $nombreInstancia = [string]$config.nombreInstancia }
if (-not $nombreInstancia) { $nombreInstancia = [string]$manifiesto.nombre }

# Gráficos: Treehouse los elige en los ajustes de la casa; si nunca se tocaron, liviano si la compu es justa
$graficos = Get-ConfigGraficos (Leer-ConfigCruda)
$graficos = Reintentar-ExtrasRetirados -Graficos $graficos -Enlace $enlace -Nombre $nombreJugador
# Una prueba del taller prueba el pack tal cual: sin Distant Horizons ni otros extras del launcher
if ($esLocal -and $manifiesto.PSObject.Properties['prueba'] -and $manifiesto.prueba) { $graficos.Extras = $false }
if ($null -eq $graficos.Rendimiento -or $null -eq $graficos.Shaders) {
    if ($null -eq $graficos.Rendimiento) { $graficos.Rendimiento = [bool](Get-PcFloja) }
    if ($null -eq $graficos.Shaders) { $graficos.Shaders = $false }
    Guardar-Config -Enlace $enlace -Nombre $nombreJugador -Graficos $graficos
}

$carpetaJuego = Join-Path $env:APPDATA ".minecraft-$($manifiesto.carpeta)"
# Tellurion deja elegir otra carpeta para el juego (Opciones avanzadas del mundo); nunca una de red
$cfgAvanzado = Leer-ConfigCruda
if ($cfgAvanzado -and $cfgAvanzado.PSObject.Properties['carpetaJuego'] -and [string]$cfgAvanzado.carpetaJuego -and -not ([string]$cfgAvanzado.carpetaJuego).StartsWith('\\')) {
    $carpetaJuego = [string]$cfgAvanzado.carpetaJuego
}
New-Item -ItemType Directory -Path $carpetaJuego -Force | Out-Null
Enviar-Treehouse @{ t = 'carpeta'; ruta = $carpetaJuego }
# si el juego de este mundo ya está abierto no se abre otro: se pregunta con botones (en la app no hay consola)
$abiertos = @(Buscar-JuegoAbierto -CarpetaJuego $carpetaJuego)
if ($abiertos.Count) {
    Advertencia 'El juego ya está abierto.'
    $op = Preguntar-Opcion -Texto 'El juego de este mundo ya está abierto. Si está colgado o no lo ves, lo cierro y lo abro de nuevo.' -Botones @('Seguir en el que está abierto', 'Cerrarlo y abrir de nuevo') -PorDefecto 0
    if ($op -ne 1) { Ok 'Listo, no toco nada: seguí jugando en el que ya está abierto.'; Pausar-Y-Salir 0 }
    foreach ($p in $abiertos) { Matar-ArbolProceso -Id $p.ProcessId }
    $n = 0
    while (@(Buscar-JuegoAbierto -CarpetaJuego $carpetaJuego).Count -and $n -lt 15) { Start-Sleep -Seconds 1; $n++ }
    Escribir-Log "Cerré $($abiertos.Count) proceso(s) del juego que habían quedado abiertos."
    Ok 'Cerré el juego que había quedado abierto.'
}
if (-not $sinFtp) { Revisar-EspacioLibre -Manifiesto $manifiesto -CarpetaJuego $carpetaJuego }

Titulo 'Revisando Java'
$javaMinimo = Get-JavaMinimo -Manifiesto $manifiesto -CarpetaJuego $carpetaJuego
$javaExe = Buscar-Java -Minimo $javaMinimo
if (-not $javaExe) { $javaExe = Conseguir-Java -Minimo $javaMinimo -CarpetaJuego $carpetaJuego }
else { Ok "Uso el Java que ya tenías: $javaExe" }

Instalar-Cargador -Manifiesto $manifiesto -CarpetaJuego $carpetaJuego -JavaExe $javaExe -Enlace $enlaceFtp

$excluidos = Depurar-ModsExcluidos -Excluidos (Obtener-ModsExcluidos (Leer-ConfigCruda)) -Manifiesto $manifiesto
# los que apartó el arreglador y los que apartó Treehouse porque el servidor no los tenía
$apartadosArreglador = @($excluidos.Vigentes | Where-Object { -not (Es-ApartadoPorServidor $_) })
$apartadosServidor = @($excluidos.Vigentes | Where-Object { Es-ApartadoPorServidor $_ })
foreach ($r in @($excluidos.Resueltos | Where-Object { Es-ApartadoPorServidor $_ })) {
    Remove-Item -LiteralPath (Join-Path (Join-Path $carpetaJuego 'mods-apartados-servidor') ([string]$r.archivo)) -Force -ErrorAction SilentlyContinue
}
if (-not $sinFtp -and @($excluidos.Resueltos).Count) {
    Guardar-Config -Enlace $enlace -Nombre $nombreJugador -ModsExcluidos $excluidos.Vigentes
    Ok "El dueño ya actualizó el pack: dejo de apartar $(@($excluidos.Resueltos | ForEach-Object { $_.archivo }) -join ', ')."
}
if ($apartadosServidor.Count) {
    Info "Hay $($apartadosServidor.Count) mod(s) apartados porque el servidor no los tiene: $(@($apartadosServidor | ForEach-Object { $_.archivo }) -join ', '). Cuando el servidor los tenga, vuelven solos."
}
if ($apartadosArreglador.Count) {
    Advertencia "En esta compu hay $($apartadosArreglador.Count) mod(s) apartados por el arreglador hasta que el dueño actualice el pack: $(@($apartadosArreglador | ForEach-Object { $_.archivo }) -join ', ')"
}
$agregados = Depurar-ModsAgregados -Agregados (Obtener-ModsAgregados (Leer-ConfigCruda)) -Manifiesto $manifiesto
if (-not $sinFtp -and @($agregados.Resueltos).Count) {
    Guardar-Config -Enlace $enlace -Nombre $nombreJugador -ModsAgregados $agregados.Vigentes
}
[void](Revisar-ArregloPendiente -SinFtp ([bool]$sinFtp) -Apartados $apartadosArreglador.Count -Agregados @($agregados.Vigentes).Count -Seguir $true)

$carpetaModsJuego = Join-Path $carpetaJuego 'mods'
$juegoSinMods = Es-SinCargador -Manifiesto $manifiesto
if ($juegoSinMods) {
    Info $(if ($esLocal) { 'Minecraft sin mods.' } else { 'Este servidor es sin mods.' })
} elseif ($esLocal) {
    Info "Mods: $(@(Get-ChildItem -LiteralPath $carpetaModsJuego -Filter '*.jar' -File -ErrorAction SilentlyContinue).Count) en la casa."
} elseif ($sinFtp) {
    Advertencia 'Sin conexión con la compu del dueño: uso los mods que ya tenías.'
} else {
    Titulo 'Bajando los mods'
    $conservar = @($agregados.Vigentes) + @(Get-ModsShadersVigentes -CarpetaJuego $carpetaJuego -Manifiesto $manifiesto -Elegido $graficos)
    $resultadoMods = Sync-ModsFtp -Enlace $enlaceFtp -Carpeta $carpetaModsJuego -Manifiesto $manifiesto -Excluir $excluidos.Vigentes -Conservar $conservar -Progreso {
        param($info)
        Mostrar-Progreso -Etiqueta $info.Archivo -Numero $info.Numero -Total $info.Total -Bytes $info.Bytes -BytesTotal $info.BytesTotal
    }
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

if (-not $juegoSinMods -and (Test-PackConSkins -Manifiesto $manifiesto)) {
    Escribir-ConfigCsl -CarpetaJuego $carpetaJuego
    if (-not $sinFtp) {
        try {
            $resultadoSkins = Sync-SkinsFtp -Enlace $enlaceFtp -Manifiesto $manifiesto -CarpetaJuego $carpetaJuego -Jugador $nombreJugador
            if ($resultadoSkins.Bajadas) { Ok "Skins: bajé $($resultadoSkins.Bajadas) nueva(s) de los demás." }
        } catch { Advertencia "No pude bajar las skins de los demás (se juega igual): $($_.Exception.Message)" }
    }
}

$jsonPadre = Bajar-JuegoBase -Manifiesto $manifiesto -CarpetaJuego $carpetaJuego

Titulo 'Configurando'
$estadoGraficos = Aplicar-Graficos -CarpetaJuego $carpetaJuego -Manifiesto $manifiesto -Elegido $graficos
try {
    Agregar-PerfilLauncher -RutaPerfiles (Join-Path $carpetaJuego 'launcher_profiles.json') -CarpetaJuego $carpetaJuego `
        -VersionId (Get-VersionIdJuego -Manifiesto $manifiesto) -NombreServidor $nombreInstancia -PuedeCoincidirPorVersion
} catch { Escribir-Log "No pude anotar el perfil propio: $($_.Exception.Message)" }

$direccionLocal = ''
if ($manifiesto.PSObject.Properties['direccionLocal']) { $direccionLocal = [string]$manifiesto.direccionLocal }
$direccionCasa = ''
if (-not $direccionLocal -and -not $sinFtp) { $direccionCasa = Get-DireccionJuegoEnCasa -EnlaceFtp $enlaceFtp }
if ($direccionCasa) { $direccionJuego = $direccionCasa }
elseif ($esLocal -and $tipoLocal -ne 'ip') { $direccionJuego = '' }
else { $direccionJuego = Resolver-DireccionJuego -Direccion $manifiesto.direccion -DireccionLocal $direccionLocal }
if ($direccionJuego) { Escribir-ServersDat -Ruta (Join-Path $carpetaJuego 'servers.dat') -Direccion $direccionJuego -Nombre $manifiesto.nombre }
Enviar-Treehouse @{ t = 'instalado'; direccion = [string]$direccionJuego }

if ($Accion -eq 'instalar') {
    Ok 'Listo: la casa está construida.'
    Pausar-Y-Salir 0
}

# ---- abrir el juego y vigilarlo (jugar.ps1, mismo bucle)
Titulo 'Abriendo el juego'
$carpetaMods = Join-Path $carpetaJuego 'mods'
$ramOverrideGB = 0
if ($config.PSObject.Properties['ramGB']) { $ramOverrideGB = [int]$config.ramGB }
$yaOfrecioRam = $false
$yaOfrecioShaders = $false
$yaProboSinExtras = $false
$relanzadosPorCaida = 0
$conArreglador = $env:TREEHOUSE_ARREGLADOR -eq '1'
$yaCorrioArreglador = $false
$reintentosBase = 0
$terminoBien = $false
$firmaPack = Get-FirmaPack -Manifiesto $manifiesto
$modsApartados = @($apartadosArreglador | ForEach-Object { [string]$_.archivo })
$reconexiones = 0
$arreglosMods = 0
while ($true) {
    $entrarA = ''
    $desperto = $false
    # si el panel lo apagó porque la compu se recalentó, no se despierta: se espera
    if ($direccionJuego -and -not (Esperar-QueSeEnfrie -Direccion $direccionJuego)) { Pausar-Y-Salir 1 }
    if ($direccionJuego -and (Despertar-SiDuerme -Direccion $direccionJuego -Nombre $nombreJugador)) {
        $desperto = $true
        # Desde el 29/11/2026 el server tiene el procesador limitado (apagones)
        # y tarda 6-7 min en prender; el juego carga en ~4. Si se abre ya, el
        # juego intenta entrar antes de tiempo y queda en "no se pudo conectar".
        # Se espera hasta 3 min (o hasta que conteste) y recién ahí se abre.
        Esperar-ServidorPrendiendo -Direccion $direccionJuego -CarpetaJuego $carpetaJuego
    }
    if (-not $direccionJuego) {
        if ($mundoLocal) { Ok "Entro directo a tu mundo." }
    } elseif ($desperto) {
        $entrarA = $direccionJuego
    } elseif (Consultar-EstadoServidor -Direccion $direccionJuego) {
        $entrarA = $direccionJuego
        Ok 'El servidor está prendido: el juego entra directo.'
    } elseif ($direccionCasa -and (Consultar-EstadoServidor -Direccion $manifiesto.direccion)) {
        $direccionCasa = ''
        $direccionJuego = [string]$manifiesto.direccion
        Escribir-ServersDat -Ruta (Join-Path $carpetaJuego 'servers.dat') -Direccion $direccionJuego -Nombre $manifiesto.nombre
        $entrarA = $direccionJuego
        Ok 'El servidor está prendido: el juego entra directo.'
    } else {
        Advertencia 'El servidor no contesta ahora. Abro el juego igual: cuando el dueño lo prenda, entrás desde Multijugador.'
    }

    $comando = Armar-ComandoJuego -Manifiesto $manifiesto -JsonPadre $jsonPadre -CarpetaJuego $carpetaJuego -NombreJugador $nombreJugador -RamOverrideGB $ramOverrideGB -Rendimiento:([bool]$graficos.Rendimiento)
    # argumentos propios del mundo (Opciones avanzadas): se suman al final, así pisan a los de Tellurion
    if ($cfgAvanzado) {
        $partir = { param($t) @([regex]::Matches([string]$t, '"([^"]*)"|(\S+)') | ForEach-Object { if ($_.Groups[1].Success) { $_.Groups[1].Value } else { $_.Groups[2].Value } }) }
        if ($cfgAvanzado.PSObject.Properties['jvmArgs'] -and [string]$cfgAvanzado.jvmArgs) { $comando.JvmArgs = @($comando.JvmArgs) + @(& $partir $cfgAvanzado.jvmArgs) }
        if ($cfgAvanzado.PSObject.Properties['gameArgs'] -and [string]$cfgAvanzado.gameArgs) { $comando.GameArgs = @($comando.GameArgs) + @(& $partir $cfgAvanzado.gameArgs) }
        if ($cfgAvanzado.PSObject.Properties['ancho'] -and [int]$cfgAvanzado.ancho -gt 0 -and [int]$cfgAvanzado.alto -gt 0) {
            $comando.GameArgs = @($comando.GameArgs) + @('--width', [string][int]$cfgAvanzado.ancho, '--height', [string][int]$cfgAvanzado.alto)
        }
    }
    $resultado = Abrir-Juego -JavaExe $javaExe -Comando $comando -CarpetaJuego $carpetaJuego -EntrarA $entrarA `
        -EnlaceFtp $(if ($esLocal) { '' } else { $enlaceFtp }) -FirmaPack $firmaPack -ModsApartados $modsApartados -ArreglarModsSolo:(-not $esLocal) -Reconectar `
        -ApartadosPorServidor @(Obtener-ModsExcluidos (Leer-ConfigCruda) | Where-Object { Es-ApartadoPorServidor $_ }) `
        -NombreLogin $(if ($esLocal -or $env:TREEHOUSE_MC_TOKEN) { '' } else { $nombreJugador }) -MundoA $mundoLocal
    Completar-ConfigDh -CarpetaJuego $carpetaJuego -Elegido $graficos
    Enviar-Treehouse @{ t = 'cerrado'; crasheo = [bool]$resultado.Crasheo }
    if ($resultado.PSObject.Properties['Reconectar'] -and $resultado.Reconectar) {
        $reconexiones++
        if ($reconexiones -le 5) { Titulo 'Volviendo a entrar al servidor'; continue }
    }
    if ($resultado.PSObject.Properties['Apartar'] -and (@($resultado.Apartar).Count -or @($resultado.Devolver).Count)) {
        $arreglosMods++
        $movidos = Aplicar-ArregloModsDistintos -CarpetaJuego $carpetaJuego -Apartar @($resultado.Apartar) -Devolver @($resultado.Devolver) -Enlace $enlace -Nombre $nombreJugador
        if ($movidos -gt 0 -and $arreglosMods -le 3) { Titulo 'Abriendo el juego de nuevo, con los mods del servidor'; continue }
    }
    if ($resultado.PSObject.Properties['PackNuevo'] -and $resultado.PackNuevo) { Reabrir-Launcher }
    if (-not $resultado.Crasheo) {
        if ($resultado.PSObject.Properties['ModsDistintos'] -and $resultado.ModsDistintos) {
            if (Esperar-PackNuevo -Enlace $enlaceFtp -Firma $firmaPack) { Reabrir-Launcher }
        }
        $terminoBien = $true; break
    }

    $ramActual = if ($ramOverrideGB -gt 0) { $ramOverrideGB } else { Ajustar-RamAEstaPc -RamPedidaGB ([int]$manifiesto.ram) }
    $analisis = Explicar-Crash -Causa $resultado.Causa -RutaCrash $resultado.RutaCrash -CarpetaMods $carpetaMods
    $cuando = switch ($resultado.Momento) { 'abrir' { 'mientras abría' } 'entrar' { 'al entrar al servidor' } default { 'mientras jugabas' } }
    Falla "El juego se cerró por un error $cuando. $($analisis.Mensaje)"
    Escribir-Log "Tipo de problema: $($analisis.Tipo). Causa: $($resultado.Causa)"
    # Tellurion trae su propio arreglador (en la app): en un mundo propio el
    # motor no reabre el juego en loop. A lo sumo un reintento solo, y ninguno
    # si el error ya nombra a un mod (reabrir no lo arregla); después termina y
    # la app abre el arreglador con el culpable.
    if ($conArreglador -and $esLocal) {
        $esDeMods = $analisis.Tipo -in @('FALTA_MOD', 'CARGA_MODS', 'MODS_INCOMPATIBLES', 'MOD_IDENTIFICADO', 'VERSION_INCOMPATIBLE')
        if ($relanzadosPorCaida -ge 1 -or $esDeMods -or $resultado.Momento -eq 'jugando' -or $analisis.Tipo -in @('RAM', 'JVM')) {
            Info 'Abro el arreglador para ver qué mod falla.'
            break
        }
        $relanzadosPorCaida++
    }

    if (-not $yaProboSinExtras -and $estadoGraficos.ModsExtra -gt 0 -and $analisis.Tipo -ne 'RAM' -and
        ($resultado.Momento -ne 'jugando' -or [string]$resultado.Causa -match '(?i)distant ?horizons|customskinloader|\bdh\b')) {
        $yaProboSinExtras = $true
        Advertencia 'Pruebo abrir sin Distant Horizons (el dueño nunca lo probó con su pack).'
        $graficos.Extras = $false
        Guardar-Config -Enlace $enlace -Nombre $nombreJugador -Graficos $graficos
        Guardar-CampoConfig -Nombre 'extrasRetiradosEn' -Valor ([string]$script:VersionLauncher)
        $estadoGraficos = Aplicar-Graficos -CarpetaJuego $carpetaJuego -Manifiesto $manifiesto -Elegido $graficos
        Titulo 'Abriendo el juego de nuevo, sin esos extras'
        continue
    }
    if ($graficos.Shaders -and -not $yaOfrecioShaders -and (Sospechar-Shaders -Tipo $analisis.Tipo -Causa ([string]$resultado.Causa) -ModsPropios $estadoGraficos.ModsPropios)) {
        $yaOfrecioShaders = $true
        if (Preguntar-SiNo -Pregunta 'Tenés los shaders prendidos y a veces la placa de video no se lleva con el pack. ¿Los apago y pruebo de nuevo?' -PorDefecto $true) {
            $graficos.Shaders = $false
            Guardar-Config -Enlace $enlace -Nombre $nombreJugador -Graficos $graficos
            $estadoGraficos = Aplicar-Graficos -CarpetaJuego $carpetaJuego -Manifiesto $manifiesto -Elegido $graficos
            Titulo 'Abriendo el juego de nuevo, sin shaders'
            continue
        }
    }
    # El juego base no apareció (minecraft/neoforge "[MISSING]", caída en
    # DisplayWindow.updateModuleReads): no es un mod, y el arreglador culparía
    # a mods sanos. Pasó el 28/11 y el 29/11/2026: se iba solo a los pocos
    # minutos sin tocar nada. Se cierra lo de Java colgado y se reintenta
    # esperando cada vez más.
    if ($resultado.PSObject.Properties['BaseFalta'] -and $resultado.BaseFalta) {
        if ($reintentosBase -lt 3) {
            $reintentosBase++
            if ($reintentosBase -eq 1) { try { Instalar-Cargador -Manifiesto $manifiesto -CarpetaJuego $carpetaJuego -JavaExe $javaExe -Enlace $enlaceFtp } catch { Escribir-Log "Revisar cargador fallo: $_" } }
            $espera = @(15, 45, 90)[$reintentosBase - 1]
            Advertencia "No es un problema de los mods: el juego no encontró el Minecraft de base. Suele ser algo trabado de un rato antes. Reintento $reintentosBase de 3 en $espera segundos."
            $n = Cerrar-JavaColgado -CarpetaJuego $carpetaJuego
            if ($n) { Info "Cerré $n proceso(s) de Java que habían quedado abiertos." }
            Escribir-Log "Base faltante, reintento $reintentosBase. Memoria libre: $([math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB, 1)) GB."
            Start-Sleep -Seconds $espera
            Titulo 'Abriendo el juego de nuevo'
            continue
        }
        Info 'Sigue sin encontrar el Minecraft de base y no es un mod del pack: no hace falta avisarle al dueño. Cerrá Treehouse, esperá un par de minutos y volvé a abrirlo; si sigue, reiniciá la compu.'
        break
    }
    if ($analisis.Tipo -eq 'RAM') {
        if ($yaOfrecioRam) { break }
        $yaOfrecioRam = $true
        $nuevaRam = Ofrecer-AumentarRam -RamActualGB $ramActual -Enlace $enlace -Nombre $nombreJugador
        if ($nuevaRam -gt $ramActual) { $ramOverrideGB = $nuevaRam; continue }
        break
    }
    if ($analisis.Tipo -eq 'JVM') { break }
    if ($resultado.Momento -eq 'jugando') {
        if (Preguntar-SiNo -Pregunta '¿Volvés a abrir el juego?' -PorDefecto $true) { continue }
        break
    }
    if ($juegoSinMods -or $yaCorrioArreglador -or ($sinFtp -and -not $esLocal)) {
        if ($esLocal) { Info 'Si vuelve a pasar, mirá el registro de la casa: dice qué mod nombra el error.' }
        else { Info 'Si vuelve a pasar, avisale al dueño y pasale el registro de la casa (no tiene tu clave).' }
        break
    }
    if ($conArreglador -and $esLocal) { break }   # lo arregla la app, sin abrir y cerrar el juego
    $yaCorrioArreglador = $true
    if ($esLocal) {
        # sin dueño: el arreglador saca el culpable de la casa y le avisa al taller
        Info 'Casi siempre es un mod que choca con otro. El arreglador abre y cierra el juego varias veces hasta dar con el culpable y lo saca.'
        if (-not (Preguntar-SiNo -Pregunta '¿Lo buscamos ahora? Tarda entre 5 y 30 minutos.' -PorDefecto $true)) { break }
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $RaizScript 'arreglar-modpack.ps1') -DesdeLauncher
        $arreglo = switch ($LASTEXITCODE) { 0 { 'arreglado' } 3 { 'sin-problema' } default { 'fallo' } }
    } else { $arreglo = Ofrecer-Arreglador }
    if ($arreglo -eq 'arreglado') { if (-not $esLocal) { [void](Recordar-ArregloParaElDueno -Cuando 'reabrir') }; Titulo 'Abriendo el juego de nuevo, con el arreglo'; continue }
    if ($arreglo -eq 'sin-problema') { Titulo 'Abriendo el juego de nuevo'; continue }
    break
}
if ($yaCorrioArreglador -and -not $esLocal) { [void](Recordar-ArregloParaElDueno -Cuando 'cerrar') }
if ($terminoBien) { Pausar-Y-Salir 0 }
Pausar-Y-Salir 1
