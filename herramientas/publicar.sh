#!/usr/bin/env bash
# Publica en GitHub Releases la version de Treehouse ya compilada (con compilar.sh), para que
# las Treehouse instaladas se actualicen solas. Sube el instalador, su firma y latest.json.
# Uso: bash herramientas/publicar.sh "Que trae esta version, en una o dos oraciones."
set -e
cd "$(dirname "$0")/.."
NOTAS="${1:?Falta el texto de la version}"
# Tellurion y Treehouse se publican en repos distintos (cada uno se actualiza solo de su canal)
if [ "${TELLURION:-1}" = 1 ]; then
  REPO="${TELLURION_REPO:-Elmorta/tellurion}"
  NOMBRE=Tellurion; export TREEHOUSE_CANAL=tellurion
else
  REPO=Elmorta/treehouse-launcher; NOMBRE=Treehouse; export TREEHOUSE_CANAL=treehouse
fi
V=$(python -I -c "import json;print(json.load(open('src-tauri/tauri.conf.json',encoding='utf-8'))['version'])")
D="${CARGO_TARGET_DIR:-src-tauri/target}/release/bundle/nsis"
EXE="${NOMBRE}_${V}_x64-setup.exe"
if [ ! -f "$D/$EXE" ] || [ ! -f "$D/$EXE.sig" ]; then echo "No esta $D/$EXE (o su .sig): compila primero."; exit 1; fi
if gh release view "v$V" --repo "$REPO" >/dev/null 2>&1; then echo "La v$V ya esta publicada."; exit 1; fi
URL="https://github.com/$REPO/releases/download/v$V/$EXE"
python -I herramientas/latest-json.py "$V" "$URL" "$D/$EXE.sig" "$NOTAS" > "$D/latest.json"
gh release create "v$V" "$D/$EXE" "$D/$EXE.sig" "$D/latest.json" --repo "$REPO" --title "$NOMBRE $V" --notes "$NOTAS" ${PRERELEASE:+--prerelease}
echo "Publicada: https://github.com/$REPO/releases/tag/v$V"
