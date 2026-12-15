#!/bin/bash
# Prueba solo la zona que tocaste, en segundos o un par de minutos (15 dic 2026). La batería completa la corre GitHub en cada
# subida (y, si quieres verla antes, `ios/scripts/pruebas-swift.sh`).
#
#   scripts/pruebas-rapidas.sh                 # lo que cambió contra origin/main (commits sin subir + lo que no has commiteado)
#   scripts/pruebas-rapidas.sh --base HEAD~3   # contra otro punto
#
# Qué corre según lo que cambió:
#   - Siempre: las pruebas de la interfaz de la TV (node, ~3 s; también cuidan que la TV y el iPhone digan lo mismo).
#   - Python de la TV (orbital/, tests/, scripts/ .py): ruff de esos archivos y pytest de sus pruebas, si hay un .venv.
#   - Código del iPhone (ios/App, ios/OrbitalCore, design/, tests/fixtures/): las clases de prueba que nombran lo que
#     tocaste y, si tocaste la app o el diseño, todas las reglas que leen el código de la app (diseño, estabilidad, topes).
#   - ios/Engines/OrbitalPartidas u OrbitalJIT: las pruebas de ese paquete.
set -uo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"
cd "$raiz"
base="origin/main"
[ "${1:-}" = "--base" ] && base="${2:?falta el punto de comparación}"

cambios="$( { git diff --name-only "$(git merge-base "$base" HEAD)" HEAD; git diff --name-only HEAD; git ls-files -o --exclude-standard; } | sort -u)"
if [ -z "$cambios" ]; then echo "No hay cambios contra $base."; exit 0; fi
echo "Cambios contra $base: $(printf '%s\n' "$cambios" | wc -l | tr -d ' ') archivos."
toca() { printf '%s\n' "$cambios" | grep -qE "$1"; }
fallo=0

# Máximo dos compilaciones pesadas a la vez en la Mac, sumando todas las sesiones (regla 15 de la casa).
esperar_turno() {
  while [ "$(pgrep -x xcodebuild | wc -l | tr -d ' ')" -ge 2 ]; do echo "Hay 2 compilaciones en curso; espero mi turno…"; sleep 15; done
}

echo; echo "== Interfaz de la TV (node) =="
node --test tests/web/*.test.mjs 2>&1 | tail -n 9 || fallo=1

py="$(printf '%s\n' "$cambios" | grep -E '^(orbital|tests|scripts)/.*\.py$' | grep -v '^tests/smoke/' || true)"
if [ -n "$py" ]; then
  echo; echo "== Python de la TV =="
  venv=""; for p in .venv/bin/python .venv/Scripts/python; do [ -x "$p" ] && venv="$p" && break; done
  if [ -z "$venv" ]; then
    echo "No hay .venv aquí: ruff, pyright y pytest los corre GitHub (o la Lenovo)."
  else
    existentes="$(for f in $py; do [ -f "$f" ] && echo "$f"; done)"
    [ -n "$existentes" ] && { "$venv" -m ruff check $existentes || fallo=1; }
    # Las pruebas que cambiaste y las que importan los módulos que cambiaste (orbital/foo.py → `foo` en tests/test_*.py).
    pruebas="$(printf '%s\n' $existentes | grep -E '^tests/test_.*\.py$' || true)"
    for m in $(printf '%s\n' $existentes | grep -E '^orbital/' | sed -E 's#\.py$##; s#/__init__$##; s#/#.#g'); do
      pruebas="$pruebas $(grep -lE "(from|import) $m\b" tests/test_*.py 2>/dev/null || true)"
    done
    pruebas="$(printf '%s\n' $pruebas | sort -u | tr '\n' ' ')"
    if [ -n "${pruebas// /}" ]; then "$venv" -m pytest -q $pruebas || fallo=1; else echo "Ninguna prueba de Python nombra lo que cambiaste."; fi
  fi
fi

if toca '^(ios/App/|ios/OrbitalCore/|design/|tests/fixtures/)'; then
  echo; echo "== Paquete del iPhone (ios/OrbitalCore) =="
  pruebas_dir=ios/OrbitalCore/Tests
  clases=""
  # Las clases que viven en los archivos de prueba que cambiaste.
  for f in $(printf '%s\n' "$cambios" | grep -E "^$pruebas_dir/.*\.swift$"); do
    [ -f "$f" ] && clases="$clases $(grep -ohE '^(final )?class [A-Za-z0-9_]+' "$f" | awk '{print $NF}')"
  done
  # Las que nombran un archivo de código que cambiaste (Foo.swift o Foo+Bar.swift → Foo).
  for nombre in $(printf '%s\n' "$cambios" | grep -E '^ios/(App|OrbitalCore/Sources)/.*\.swift$' | sed -E 's#.*/##; s#\+.*##; s#\.swift$##' | sort -u); do
    clases="$clases $(grep -rlw "$nombre" "$pruebas_dir" --include='*.swift' | xargs grep -ohE '^(final )?class [A-Za-z0-9_]+Tests' 2>/dev/null | awk '{print $NF}')"
  done
  # Si tocaste la app o el diseño: todas las reglas que leen su código (viven en clases distintas y la CI las corre todas).
  if toca '^(ios/App/|design/)'; then
    clases="$clases $(grep -rlE 'ios/App|App/Sources|App/Resources|App/Widgets|App/project\.yml|design/' "$pruebas_dir" --include='*.swift' \
      | xargs grep -ohE '^(final )?class [A-Za-z0-9_]+Tests' | awk '{print $NF}')"
  fi
  clases="$(printf '%s\n' $clases | grep -v '^$' | sort -u)"
  if [ -z "$clases" ]; then
    echo "Ninguna clase de prueba nombra lo que cambiaste: corre todo el paquete con ios/scripts/pruebas-swift.sh o deja que lo corra GitHub."
  else
    echo "Clases: $(printf '%s\n' $clases | wc -l | tr -d ' ') ($(printf '%s ' $clases | cut -c1-300)…)"
    esperar_turno
    ios/scripts/pruebas-swift.sh ios/OrbitalCore "\.($(printf '%s\n' $clases | paste -sd'|' -))/" > /tmp/pruebas-rapidas-swift.log 2>&1 \
      && echo "En verde: $(grep -cE '^\[[0-9]+/[0-9]+\] Testing' /tmp/pruebas-rapidas-swift.log) pruebas." \
      || { fallo=1; grep -E "error:|Fallaron|^  [A-Za-z]+Tests\." /tmp/pruebas-rapidas-swift.log | head -n 40; }
    echo "(registro completo: /tmp/pruebas-rapidas-swift.log)"
  fi
fi

for motor in OrbitalPartidas OrbitalJIT; do
  if toca "^ios/Engines/$motor/"; then
    echo; echo "== ios/Engines/$motor =="
    esperar_turno
    ios/scripts/pruebas-swift.sh "ios/Engines/$motor" > "/tmp/pruebas-rapidas-$motor.log" 2>&1 \
      && echo "$motor: en verde." \
      || { fallo=1; grep -E "error:|Fallaron" "/tmp/pruebas-rapidas-$motor.log" | head -n 30; echo "(registro: /tmp/pruebas-rapidas-$motor.log)"; }
  fi
done

echo
if [ "$fallo" -eq 0 ]; then echo "Zona en verde. La batería completa la corre GitHub al subir."; else echo "Algo falló arriba."; fi
exit "$fallo"
