# Baja el jar de Minecraft 1.21.1 de Mojang, solo para sacarle las texturas que usa el bosque de
# Treehouse (bloques, árboles, pasto). Se usa únicamente si en la compu no hay ningún juego 1.21.1.
param([Parameter(Mandatory = $true)][string]$Destino)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'
$vm = Invoke-RestMethod -Uri 'https://launchermeta.mojang.com/mc/game/version_manifest_v2.json' -UseBasicParsing
$v = $vm.versions | Where-Object { $_.id -eq '1.21.1' } | Select-Object -First 1
$j = Invoke-RestMethod -Uri $v.url -UseBasicParsing
New-Item -ItemType Directory -Path (Split-Path -Parent $Destino) -Force | Out-Null
$tmp = "$Destino.bajando"
Invoke-WebRequest -Uri $j.downloads.client.url -OutFile $tmp -UseBasicParsing
if ((Get-FileHash -LiteralPath $tmp -Algorithm SHA1).Hash -ne $j.downloads.client.sha1.ToUpper()) { Remove-Item $tmp; throw 'El jar bajado vino roto.' }
Move-Item -LiteralPath $tmp -Destination $Destino -Force
