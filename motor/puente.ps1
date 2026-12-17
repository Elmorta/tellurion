# Puente entre la logica del launcher viejo y Treehouse.
# jugar.ps1 lo carga (si TREEHOUSE_PUENTE apunta aca) despues de definir sus funciones: las de
# consola y teclado se reemplazan por lineas JSON que lee Treehouse, y las respuestas llegan por
# la entrada estandar, una por linea. Todo lo demas (FTP, Java, NeoForge, mods, arreglador) es el
# codigo de siempre.

[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
[Console]::InputEncoding = New-Object System.Text.UTF8Encoding($false)
$script:UsarVentanas = $false
$script:SinPausaAlSalir = $true
# lo ultimo que se escribio suelto, para explicar la pregunta que viene
$script:TreehouseContexto = New-Object System.Collections.ArrayList

function Enviar-Treehouse {
    param([Parameter(Mandatory = $true)][hashtable]$Dato)
    $linea = ConvertTo-Json -InputObject $Dato -Compress -Depth 6
    [Console]::Out.WriteLine($linea)
    [Console]::Out.Flush()
}

function Leer-Respuesta {
    $r = [Console]::In.ReadLine()
    if ($null -eq $r) { throw 'Treehouse se cerró mientras esperaba una respuesta.' }
    $r
}

function Tomar-Contexto {
    $c = @($script:TreehouseContexto)
    $script:TreehouseContexto.Clear()
    $c
}

function Write-Host {
    param(
        [Parameter(Position = 0, ValueFromRemainingArguments = $true)]$Object,
        $ForegroundColor, $BackgroundColor, $Separator, [switch]$NoNewline
    )
    $t = (@($Object) -join ' ').Trim()
    if (-not $t) { return }
    [void]$script:TreehouseContexto.Add((Ocultar-Clave $t))
    while ($script:TreehouseContexto.Count -gt 6) { $script:TreehouseContexto.RemoveAt(0) }
    Enviar-Treehouse @{ t = 'texto'; m = (Ocultar-Clave $t) }
}

function Titulo {
    param([Parameter(Mandatory = $true)][string]$Texto)
    Escribir-Log "== $(Ocultar-Clave $Texto) =="
    Enviar-Treehouse @{ t = 'titulo'; m = (Ocultar-Clave $Texto) }
}
function Info {
    param([Parameter(Mandatory = $true)][string]$Texto)
    Escribir-Log (Ocultar-Clave $Texto)
    Enviar-Treehouse @{ t = 'info'; m = (Ocultar-Clave $Texto) }
}
function Ok {
    param([Parameter(Mandatory = $true)][string]$Texto)
    Escribir-Log (Ocultar-Clave $Texto)
    Enviar-Treehouse @{ t = 'ok'; m = (Ocultar-Clave $Texto) }
}
function Advertencia {
    param([Parameter(Mandatory = $true)][string]$Texto)
    Escribir-Log "AVISO: $(Ocultar-Clave $Texto)"
    Enviar-Treehouse @{ t = 'aviso'; m = (Ocultar-Clave $Texto) }
}
function Falla {
    param([Parameter(Mandatory = $true)][string]$Texto)
    Escribir-Log "ERROR: $(Ocultar-Clave $Texto)"
    Enviar-Treehouse @{ t = 'falla'; m = (Ocultar-Clave $Texto) }
}

function Mostrar-Progreso {
    param([string]$Etiqueta, [int]$Numero, [int]$Total, [long]$Bytes = 0, [long]$BytesTotal = 0)
    Enviar-Treehouse @{ t = 'progreso'; m = $Etiqueta; n = $Numero; total = $Total; bytes = $Bytes; bytesTotal = $BytesTotal }
}

# Preguntas: Treehouse muestra los botones y contesta con el numero del elegido
function Preguntar-Opcion {
    param([Parameter(Mandatory = $true)][string]$Texto, [Parameter(Mandatory = $true)][string[]]$Botones, [int]$PorDefecto = 0)
    Enviar-Treehouse @{ t = 'pregunta'; m = (Ocultar-Clave $Texto); antes = @(Tomar-Contexto); botones = $Botones; defecto = $PorDefecto }
    $r = Leer-Respuesta
    $n = 0
    if ([int]::TryParse($r, [ref]$n) -and $n -ge 0 -and $n -lt $Botones.Count) { return $n }
    $PorDefecto
}

function Preguntar-SiNo {
    param([Parameter(Mandatory = $true)][string]$Pregunta, [bool]$PorDefecto = $false)
    (Preguntar-Opcion -Texto $Pregunta -Botones @('Si', 'No') -PorDefecto $(if ($PorDefecto) { 0 } else { 1 })) -eq 0
}

# Lo que el launcher viejo pedia escribir (ENTER, un enlace, 's'/'n'): Treehouse muestra un campo
function Read-Host {
    param([Parameter(Position = 0)]$Prompt, [switch]$AsSecureString)
    Enviar-Treehouse @{ t = 'escribir'; m = (Ocultar-Clave ([string]$Prompt)); antes = @(Tomar-Contexto) }
    Leer-Respuesta
}

function Mostrar-Consola { }
function Ocultar-Consola { }
function Iniciar-Ventanas { }
function Terminar-Ventanas { }
function Volver-AConsola { }

function Pasar-AModoJugando {
    Enviar-Treehouse @{ t = 'jugando' }
}

function Pausar-Y-Salir {
    param([int]$Codigo = 0)
    Enviar-Treehouse @{ t = 'fin'; codigo = $Codigo }
    exit $Codigo
}

# El acceso directo del launcher viejo abria JUGAR.bat: en Treehouse se juega desde el bosque.
function Crear-AccesoDirecto { param([string]$RutaBat, [string]$Nombre) }

# Pack nuevo del dueno: Treehouse vuelve a correr la casa de cero.
function Reabrir-Launcher {
    Escribir-Log 'Treehouse vuelve a abrir la casa para bajar el pack nuevo.'
    Enviar-Treehouse @{ t = 'reabrir' }
    exit 10
}

# En Linux, lo que depende de Windows se reemplaza aparte (en Windows esto no hace nada).
if ($env:OS -ne 'Windows_NT') { . (Join-Path $PSScriptRoot 'linux.ps1') }
