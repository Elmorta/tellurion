#!/usr/bin/env bash
# Arma Treehouse (exe + instalador NSIS firmado para el actualizador). Uso: bash compilar.sh [jobs]
set -e
cd "$(dirname "$0")/.."
source entorno.sh
# la clave de firma vive en herramientas/firma.local.sh (fuera de git); sin ella el instalador sale sin firma de actualización
# de donde se actualiza Treehouse solo (GitHub Releases, instaladores firmados)
export TREEHOUSE_ACTUALIZACIONES="https://github.com/Elmorta/treehouse-launcher/releases/latest/download/latest.json"
export CARGO_BUILD_JOBS="${1:-2}"
export CARGO_TARGET_DIR="${2:-$PWD/src-tauri/target}"
unset TAURI_CONFIG
# la cara acordada es Tellurion (16/12); TELLURION=0 arma el bosque viejo.
# TELLURION tiene que llegar también a cargo: build.rs pone el nombre de la app (título, accesos directos).
export TELLURION="${TELLURION:-1}"
CONF=()
if [ "$TELLURION" = 1 ]; then
  # Tellurion es otra app: otro nombre, otro identificador y su propio canal de actualizaciones,
  # para que una versión de Treehouse nunca la pise (y al revés)
  export TREEHOUSE_CANAL=tellurion
  export TREEHOUSE_ACTUALIZACIONES="${TELLURION_ACTUALIZACIONES:-https://github.com/Elmorta/tellurion/releases/latest/download/latest.json}"
  # clave propia de Tellurion, fuera del repo (herramientas/firma-tellurion.local.sh exporta TAURI_SIGNING_PRIVATE_KEY*)
  [ -f herramientas/firma-tellurion.local.sh ] && source herramientas/firma-tellurion.local.sh || echo "aviso: sin herramientas/firma-tellurion.local.sh, el instalador sale sin firma de actualización" >&2
  CONF=(--config src-tauri/tauri.tellurion.json)
else
  export TREEHOUSE_CANAL=treehouse
  [ -f herramientas/firma.local.sh ] && source herramientas/firma.local.sh || echo "aviso: sin herramientas/firma.local.sh, el instalador no va a poder actualizarse solo" >&2
fi
# ui/ se arma del prototipo de diseño si está al lado; si no, va la ui/ que ya está en el repo
if [ -f ../prototipo-treehouse/treehouse.html ]; then python -I herramientas/armar-ui.py ../prototipo-treehouse/treehouse.html; else echo "uso ui/ tal cual (no está ../prototipo-treehouse)"; fi
./node_modules/.bin/tauri build "${CONF[@]}" 2>&1 | tail -40
ls -la "$CARGO_TARGET_DIR/release/bundle/nsis/"
