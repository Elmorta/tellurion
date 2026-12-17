# Arma el latest.json que lee el actualizador de Treehouse (Tauri 2).
# Uso: python -I latest-json.py <version> <url del instalador> <archivo .sig> <notas>
import datetime
import json
import os
import sys

version, url, ruta_sig, notas = sys.argv[1:5]
with open(ruta_sig, encoding="utf-8") as f:
    firma = f.read().strip()
plataforma = {"signature": firma, "url": url}
datos = {
    "version": version,
    # Treehouse y Tellurion no se pisan: la app solo instala versiones de su mismo canal
    "canal": os.environ.get("TREEHOUSE_CANAL", "treehouse"),
    "notes": notas,
    "pub_date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    # el instalador NSIS se busca primero como windows-x86_64-nsis y si no como windows-x86_64
    "platforms": {"windows-x86_64-nsis": plataforma, "windows-x86_64": plataforma},
}
# ensure_ascii: los acentos van como ó, así no depende de la codificación de la consola
# (en Windows salía en cp1252 y el actualizador, que pide UTF-8, no lo podía leer)
sys.stdout.write(json.dumps(datos, ensure_ascii=True, indent=2) + "\n")
