#!/bin/zsh
# medir-pulido.sh — una ronda del recorrido de mac-recorrido-pulido.txt en una app de Mac compilada con -DMAC_DRIVE (10 dic 2026).
# Uso: ios/scripts/medir-pulido.sh <ruta a Orbital.app> [banderas extra]
# Escribe por tramo: trabas (>100 ms), su suma, la peor, las grandes (>250 ms) y la memoria; y por cada scroll los tirones.
set -euo pipefail
APP=${1:?app}; shift
here=${0:A:h}
script=$(grep -v '^\s*$' "$here/mac-recorrido-pulido.txt" | paste -sd'|' -)
pkill -f "$APP/Contents/MacOS/Orbital" 2>/dev/null || true; sleep 2
t0=$(date '+%Y-%m-%d %H:%M:%S')
open -n "$APP" --args -demo -demo-trakt -demo-no-idle -demo-mute -macDrive "$script" "$@"
secs=$(python3 -c "import sys;L=[l.split() for l in open(sys.argv[1])];print(int(sum(float(l[1]) for l in L if l[:1]==['wait'])+sum(float(l[2]) for l in L if l[:1]==['scroll'] and len(l)>2)+25))" "$here/mac-recorrido-pulido.txt")
for _ in {1..$((secs+60))}; do
  /usr/bin/log show --style compact --start "$t0" --predicate 'subsystem == "mx.iracheta.orbital" AND category == "drive"' 2>/dev/null | grep -q "mark listo" && break
  sleep 1
done
/usr/bin/log show --style compact --start "$t0" --predicate 'subsystem == "mx.iracheta.orbital" AND category == "drive"' 2>/dev/null \
  | grep -E "resumen|frames|scroll " | sed -E 's/.*\] //'
pkill -f "$APP/Contents/MacOS/Orbital" 2>/dev/null || true
