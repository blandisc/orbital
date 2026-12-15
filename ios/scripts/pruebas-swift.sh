#!/bin/bash
# Todas las pruebas de un paquete de Swift, varias a la vez, como las corre la CI (15 dic 2026).
#
#   ios/scripts/pruebas-swift.sh                          # ios/OrbitalCore (el de siempre)
#   ios/scripts/pruebas-swift.sh ios/Engines/OrbitalPartidas
#   ios/scripts/pruebas-swift.sh ios/OrbitalCore 'DesignRulesTests|StabilityRulesTests'   # solo esas clases
#
# Compila una vez y corre las pruebas en paralelo (`swift test --parallel`). Algunas pruebas miden el tiempo («sale en menos
# de medio segundo»): con la máquina ocupada pueden pasarse en paralelo. Por eso, si fallan pocas (hasta 10), se vuelven a
# correr solas, una tras otra: una falla de verdad vuelve a fallar ahí y el resultado es rojo; una que solo se tardó por la
# carga pasa. Lo que falló en paralelo se dice siempre, aunque al final pase.
set -uo pipefail

raiz="$(cd "$(dirname "$0")/../.." && pwd)"
paquete="${1:-ios/OrbitalCore}"
filtro="${2:-}"
cd "$raiz/$paquete" || { echo "No encuentro el paquete $paquete"; exit 2; }

hilos="$(sysctl -n hw.ncpu 2>/dev/null || nproc 2>/dev/null || echo 4)"
registro="$(mktemp "${TMPDIR:-/tmp}/pruebas-swift.XXXXXX")"
trap 'rm -f "$registro"' EXIT

swift build --build-tests || exit 1

args=(--skip-build --parallel --num-workers "$hilos")
[ -n "$filtro" ] && args+=(--filter "$filtro")
swift test "${args[@]}" 2>&1 | tee "$registro"
estado=${PIPESTATUS[0]}
[ "$estado" -eq 0 ] && exit 0

# Las que fallaron, como `Objetivo.Clase/prueba` (el formato de --filter).
fallas="$(grep -oE 'error: -\[[A-Za-z0-9_]+\.[A-Za-z0-9_]+ [A-Za-z0-9_]+\]' "$registro" \
  | sed -E 's/error: -\[([^ ]+) ([^]]+)\]/\1\/\2/' | sort -u)"
if [ -z "$fallas" ]; then
  echo "::error::Las pruebas fallaron sin una prueba con nombre (algo se cayó o no compiló): revisa arriba."
  exit "$estado"
fi
cuantas="$(printf '%s\n' "$fallas" | wc -l | tr -d ' ')"
echo
echo "Fallaron $cuantas en paralelo:"
printf '  %s\n' $fallas
if [ "$cuantas" -gt 10 ]; then
  echo "::error::Son demasiadas para ser la carga de la máquina: se quedan en rojo."
  exit "$estado"
fi
echo "Se vuelven a correr solas, una tras otra (las que miden tiempo pueden fallar con la máquina ocupada):"
swift test --skip-build --filter "^($(printf '%s\n' $fallas | paste -sd'|' -))\$"
