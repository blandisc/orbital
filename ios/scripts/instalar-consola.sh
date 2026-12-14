#!/bin/bash
# instalar-consola.sh — instala una app de consola ya compilada (Orbital GameCube, Orbital Xbox…) en un iPhone, solo si abre:
# antes corre revisar-simbolos.py (cada biblioteca de adentro está y encuentra lo que pide). 14 dic 2026: iCube 13 se cerraba
# al abrir («GameCube está tronando») y nadie lo vio antes de instalarla.
#
# Uso:  ios/scripts/instalar-consola.sh <ruta a la .app> <udid del iPhone>
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
APP=${1:?ruta a la .app}
DEVICE=${2:?udid del iPhone}
python3 "$HERE/revisar-simbolos.py" "$APP" || { echo "No se instala: la app no abriría (arriba, qué falta)." >&2; exit 1; }
xcrun devicectl device install app --device "$DEVICE" "$APP"
