#!/bin/zsh
# Arma el motor del modo rápido para Orbital Ultra (JT-B): ios/Engines/OrbitalJIT con la librería idevice de nuestro
# StikDebug. Se corre a mano, una vez por cambio del motor; Orbital no recompila nada de esto (ni la CI). Solo iPhone.
#
#   ios/scripts/motor-jit.sh [carpeta-de-stikdebug]     # por omisión /var/tmp/orbital-motores/stikdebug
#
# Deja ios/Vendor/motores/jit/iphoneos/OrbitalJIT.framework y manifiesto.txt (commit, sha256).
set -euo pipefail
AQUI=${0:A:h}
IOS=${AQUI:h}
STIK=${1:-/var/tmp/orbital-motores/stikdebug}
TRABAJO=/var/tmp/motor-jit-work
DD=/tmp/dd-motor-jit
IDEVICE=$IOS/Vendor/idevice
SALIDA=$IOS/Vendor/motores/jit
# La librería que probamos (StikDebug 63713ea). Si cambia, se revisa el motor y se actualiza aquí.
SHA=4db23fe1d342927b9480bb9a8577f219994365621dc28aa0018e23ea1990ecc8

[ -f "$STIK/StikDebug/idevice/libidevice_ffi.a" ] || { echo "No encuentro idevice en $STIK" >&2; exit 1; }
real=$(shasum -a 256 "$STIK/StikDebug/idevice/libidevice_ffi.a" | cut -d' ' -f1)
[ "$real" = "$SHA" ] || { echo "libidevice_ffi.a cambió ($real); revisa el motor y actualiza SHA" >&2; exit 1; }
mkdir -p "$IDEVICE" "$TRABAJO"
rsync -a "$STIK/StikDebug/idevice/" "$IDEVICE/"

rsync -a --delete --exclude .build --exclude Package.swift --exclude Tests "$IOS/Engines/OrbitalJIT/" "$TRABAJO/OrbitalJIT/"
# El proyecto busca la librería dos carpetas arriba de sí mismo (ios/Vendor/idevice); en la copia de trabajo se le dice dónde.
( cd "$TRABAJO/OrbitalJIT" && xcodegen -q )
VERSION="OrbitalJIT 7 · vigilante 5 s · emparejar con PIN · monta la imagen · latido de esta vez · idevice $(git -C "$STIK" rev-parse --short HEAD)"

# Regla de la casa: máximo 2 compilaciones a la vez en la Mac.
while [ "$(pgrep -x xcodebuild | wc -l)" -ge 2 ]; do echo "Esperando turno de compilación…"; sleep 20; done
xcodebuild -project "$TRABAJO/OrbitalJIT/OrbitalJIT.xcodeproj" -scheme OrbitalJIT -configuration Release -sdk iphoneos \
  -arch arm64 -derivedDataPath "$DD" CODE_SIGNING_ALLOWED=NO ORBITAL_MOTOR_VERSION="$VERSION" IDEVICE="$IDEVICE" \
  build -quiet > "$TRABAJO/build.log" 2>&1 || { grep -E "error:|BUILD FAILED" "$TRABAJO/build.log" | head -20; exit 1; }

src="$DD/Build/Products/Release-iphoneos/OrbitalJIT.framework"
[ -d "$src" ] || { echo "Falta $src" >&2; exit 1; }
rm -rf "$SALIDA/iphoneos"; mkdir -p "$SALIDA/iphoneos"
rsync -a "$src" "$SALIDA/iphoneos/"
# Sin módulos ni cabeceras: Orbital no lo importa, solo lo carga.
rm -rf "$SALIDA/iphoneos/OrbitalJIT.framework/"{Modules,Headers,PrivateHeaders,_CodeSignature}
{
  echo "$VERSION"
  echo "Armado: $(date '+%Y-%m-%d %H:%M') · Xcode $(xcodebuild -version | head -1 | cut -d' ' -f2)"
  ( cd "$SALIDA" && shasum -a 256 iphoneos/OrbitalJIT.framework/OrbitalJIT )
} > "$SALIDA/manifiesto.txt"
du -sh "$SALIDA/iphoneos"
echo "Listo: $SALIDA"
