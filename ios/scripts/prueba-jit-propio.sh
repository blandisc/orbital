#!/bin/zsh
# GC-B, la prueba chica (4 dic 2026): arma «Prueba JIT» (ios/Engines/OrbitalJIT/Propio) y la instala en un iPhone.
# La app, al abrirla, intenta darse el modo rápido a sí misma con su extensión auxiliar y anota el resultado.
#
#   ios/scripts/prueba-jit-propio.sh <udid-del-iphone>         # arma e instala
#   ios/scripts/prueba-jit-propio.sh <udid> --leer             # trae Documents/prueba-jit.txt del iPhone
#
# Necesita ios/Vendor/idevice (lo deja ios/scripts/motor-jit.sh), el emparejamiento en el llavero compartido (Ajustes ›
# Juegos › Modo rápido) y la VPN local prendida. Solo iPhone.
set -euo pipefail
AQUI=${0:A:h}
IOS=${AQUI:h}
UDID=${1:?falta el udid del iPhone}
TRABAJO=/var/tmp/prueba-jit-work
DD=/tmp/dd-prueba-jit
ID=mx.iracheta.orbital.jitpropio

if [ "${2:-}" = "--leer" ]; then
  xcrun devicectl device copy from --device "$UDID" --domain-type appDataContainer --domain-identifier "$ID" \
    --source Documents/prueba-jit.txt --destination "$TRABAJO/prueba-jit.txt" >/dev/null
  cat "$TRABAJO/prueba-jit.txt"; exit 0
fi

[ -f "$IOS/Vendor/idevice/libidevice_ffi.a" ] || { echo "Falta ios/Vendor/idevice: corre ios/scripts/motor-jit.sh" >&2; exit 1; }
rm -rf "$TRABAJO"; mkdir -p "$TRABAJO"
rsync -a --exclude .build --exclude Tests --exclude Package.swift "$IOS/Engines/OrbitalJIT/" "$TRABAJO/OrbitalJIT/"
( cd "$TRABAJO/OrbitalJIT/Propio" && xcodegen -q )
while [ "$(pgrep -x xcodebuild | wc -l)" -ge 2 ]; do echo "Esperando turno de compilación…"; sleep 20; done
xcodebuild -project "$TRABAJO/OrbitalJIT/Propio/PruebaJIT.xcodeproj" -scheme PruebaJIT -configuration Debug \
  -destination generic/platform=iOS -derivedDataPath "$DD" -allowProvisioningUpdates IDEVICE="$IOS/Vendor/idevice" \
  build > "$TRABAJO/build.log" 2>&1 || { grep -E "error:|BUILD FAILED" "$TRABAJO/build.log" | sort -u | head -20; exit 1; }
xcrun devicectl device install app --device "$UDID" "$DD/Build/Products/Debug-iphoneos/PruebaJIT.app" | grep -E "installed|bundleID"
echo "Instalada «Prueba JIT». Ábrela en el iPhone; luego: $0 $UDID --leer"
