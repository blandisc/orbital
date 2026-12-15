#!/bin/zsh
# Arma el motor de Delta para Orbital Ultra (DL-A): DeltaCore + los núcleos de GBA, GB/GBC y DS + el adaptador
# ios/Engines/OrbitalDeltaMotor, para iPhone y simulador. Se corre a mano, una vez por cambio del motor; Orbital no
# recompila nada de esto (ni la CI). Explicado en ios/Engines/OrbitalDeltaMotor/README.md.
#
#   ios/scripts/motor-delta.sh [carpeta-de-delta]     # por omisión /var/tmp/orbital-motores/delta
#
# Deja ios/Vendor/motores/delta/{iphoneos,iphonesimulator}/*.framework y manifiesto.txt (commits y sha256).
set -euo pipefail
AQUI=${0:A:h}
IOS=${AQUI:h}
DELTA=${1:-/var/tmp/orbital-motores/delta}
CORES=$DELTA/Cores
# Dos sesiones a la vez (cada una en su copia del repo) no comparten carpeta de trabajo: MOTOR_TRABAJO y MOTOR_DD.
TRABAJO=${MOTOR_TRABAJO:-/var/tmp/motor-delta-work}
DD=${MOTOR_DD:-/tmp/dd-motor-delta}
SALIDA=$IOS/Vendor/motores/delta

[ -d "$CORES/DeltaCore" ] || { echo "No encuentro DeltaCore en $CORES" >&2; exit 1; }
mkdir -p "$TRABAJO"

# Lo de Orbital en DeltaCore (docs/producto/emulacion-iphone/parches/deltacore.patch): la luz de un botón se apaga con un
# fundido al soltarlo (14 dic 2026). Se pone una vez; si ya está puesto, no se toca.
PARCHE=${IOS:h}/docs/producto/emulacion-iphone/parches/deltacore.patch
if ! git -C "$CORES/DeltaCore" apply --reverse --check "$PARCHE" 2>/dev/null; then
  git -C "$CORES/DeltaCore" apply "$PARCHE" || { echo "No se pudo poner $PARCHE en DeltaCore" >&2; exit 1; }
fi

# El adaptador, generado fuera del repo (el .xcodeproj no se sube).
rsync -a --delete "$IOS/Engines/OrbitalDeltaMotor/" "$TRABAJO/OrbitalDeltaMotor/"
# La partida y la fila de momentos: el mismo archivo que prueba OrbitalCore (PartidaDelMotorTests).
cp "$IOS/OrbitalCore/Sources/OrbitalCore/PartidaDelMotor.swift" "$TRABAJO/OrbitalDeltaMotor/Sources/"
# Y lo que ese archivo usa para saber si una partida está en blanco (`PartidaDeOtraApp.sinReloj`, 14 dic 2026): sin él el
# motor no compila («cannot find 'PartidaDeOtraApp'», 15 dic 2026).
cp "$IOS/OrbitalCore/Sources/OrbitalCore/PartidaDeOtraApp.swift" "$TRABAJO/OrbitalDeltaMotor/Sources/"
# DL-4: el catálogo de trucos del DS (CheatBase de Delta) en dos tablas, `juegos` (sha1 → romID) y `trucos`, comprimido.
CB=$DELTA/External/CheatBase/cheatbase.sqlite
[ -f "$CB" ] || { echo "No encuentro $CB (submódulo External/CheatBase)" >&2; exit 1; }
REC=$TRABAJO/OrbitalDeltaMotor/Recursos
mkdir -p "$REC"; rm -f "$TRABAJO/trucos-ds.sqlite"
sqlite3 "$TRABAJO/trucos-ds.sqlite" "ATTACH '$CB' AS s;
CREATE TABLE juegos(sha1 TEXT PRIMARY KEY, romID INTEGER, titulo TEXT) WITHOUT ROWID;
INSERT OR IGNORE INTO juegos SELECT lower(r.romHashSHA1), r.romID,
  (SELECT releaseTitleName FROM s.RELEASES e WHERE e.romID = r.romID LIMIT 1)
  FROM s.ROMS r WHERE r.romHashSHA1 IS NOT NULL AND r.romID IN (SELECT romID FROM s.CHEATS);
CREATE TABLE trucos(romID INTEGER, nombre TEXT, codigo TEXT, activar TEXT, descripcion TEXT, categoria TEXT);
INSERT INTO trucos SELECT c.romID, c.cheatName, c.cheatCode, c.cheatActivation, c.cheatDescription, k.cheatCategory
  FROM s.CHEATS c JOIN s.CHEAT_CATEGORIES k ON k.cheatCategoryID = c.cheatCategoryID;
CREATE INDEX trucos_rom ON trucos(romID); VACUUM;"
xcrun swift -e 'import Foundation
let a = CommandLine.arguments
let d = try (Data(contentsOf: URL(fileURLWithPath: a[1])) as NSData).compressed(using: .lzfse) as Data
try d.write(to: URL(fileURLWithPath: a[2]))' "$TRABAJO/trucos-ds.sqlite" "$REC/trucos-ds.lzfse"

# La piel de Orbital (dice «Orbital», su botón de menú es la marca), armada desde la estándar de cada núcleo. El vidrio de
# los botones (vidrio.swift) es el mismo de las apps de consola, por eso va pegado delante.
PIEL=$IOS/Engines/OrbitalDeltaMotor/Piel
for nucleo consola in GBA gba GBC gbc MelonDS nds; do
  cat "$PIEL/vidrio.swift" "$PIEL/piel-dibujo.swift" "$PIEL/hacer-piel.swift" | xcrun swift - \
    "$CORES/${nucleo}DeltaCore/${nucleo}DeltaCore/Controller Skin/Standard.deltaskin" "$REC/Orbital-$consola.deltaskin" $consola
done

( cd "$TRABAJO/OrbitalDeltaMotor" && xcodegen -q )

commit() { git -C "$1" rev-parse --short HEAD; }
VERSION="Delta $(commit $CORES/DeltaCore) · GBA $(commit $CORES/GBADeltaCore) · GBC $(commit $CORES/GBCDeltaCore) · melonDS $(commit $CORES/MelonDSDeltaCore)"

cat > "$TRABAJO/Motor.xcworkspace.tmp" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<Workspace version = "1.0">
<FileRef location = "absolute:$CORES/DeltaCore/DeltaCore.xcodeproj"></FileRef>
<FileRef location = "absolute:$CORES/GBADeltaCore/GBADeltaCore.xcodeproj"></FileRef>
<FileRef location = "absolute:$CORES/GBCDeltaCore/GBCDeltaCore.xcodeproj"></FileRef>
<FileRef location = "absolute:$CORES/MelonDSDeltaCore/MelonDSDeltaCore.xcodeproj"></FileRef>
<FileRef location = "absolute:$TRABAJO/OrbitalDeltaMotor/OrbitalDeltaMotor.xcodeproj"></FileRef>
</Workspace>
XML
mkdir -p "$TRABAJO/Motor.xcworkspace"
mv "$TRABAJO/Motor.xcworkspace.tmp" "$TRABAJO/Motor.xcworkspace/contents.xcworkspacedata"

# Regla de la casa: máximo 2 compilaciones a la vez en la Mac.
while [ "$(pgrep -x xcodebuild | wc -l)" -ge 2 ]; do echo "Esperando turno de compilación…"; sleep 20; done

for sdk in iphoneos iphonesimulator; do
  for esquema in GBADeltaCore GBCDeltaCore MelonDSDeltaCore OrbitalDeltaMotor; do
    echo "== $esquema ($sdk)"
    xcodebuild -workspace "$TRABAJO/Motor.xcworkspace" -scheme "$esquema" -configuration Release -sdk $sdk \
      -arch arm64 -derivedDataPath "$DD" CODE_SIGNING_ALLOWED=NO ORBITAL_MOTOR_VERSION="$VERSION" \
      IPHONEOS_DEPLOYMENT_TARGET=17.0 build -quiet 2>&1 | grep -E "error:|BUILD FAILED" | grep -v "exit code 0 but produced no" && exit 1 || true
  done
  rm -rf "$SALIDA/$sdk"; mkdir -p "$SALIDA/$sdk"
  for fw in DeltaCore ZIPFoundation GBADeltaCore GBCDeltaCore MelonDSDeltaCore OrbitalDeltaMotor; do
    src="$DD/Build/Products/Release-$sdk/$fw.framework"
    [ -d "$src" ] || { echo "Falta $src" >&2; exit 1; }
    rsync -a --delete "$src" "$SALIDA/$sdk/"
    # Sin módulos ni cabeceras: Orbital no los importa, solo los carga.
    rm -rf "$SALIDA/$sdk/$fw.framework/"{Modules,Headers,PrivateHeaders,_CodeSignature}
    find "$SALIDA/$sdk/$fw.framework" -maxdepth 1 -name "*.inl" -delete   # cabeceras de SFML que el núcleo de GBA copia como recurso
  done
  # L1: la piel estándar del DS pesa 30 MB (trae las del Duo) y casi no se usa: Orbital usa la suya (Orbital-nds). Queda
  # solo de respaldo (`standardControllerSkin`), así que en su lugar va la de Orbital, que tiene los mismos lugares de
  # toque y posturas: el respaldo sigue dando piel y el motor baja ~30 MB.
  find "$SALIDA/$sdk/MelonDSDeltaCore.framework" -name "Standard.deltaskin" | while read -r estandar; do
    cp "$REC/Orbital-nds.deltaskin" "$estandar"
  done
done

{
  echo "$VERSION"
  echo "Armado: $(date '+%Y-%m-%d %H:%M') · Xcode $(xcodebuild -version | head -1 | cut -d' ' -f2)"
  ( cd "$SALIDA" && for b in */*.framework; do shasum -a 256 "$b/$(basename $b .framework)"; done )
} > "$SALIDA/manifiesto.txt"
echo
du -sh "$SALIDA"/iphoneos "$SALIDA"/iphonesimulator   # ~40 MB: 30 son la piel estándar del DS (trae las del Duo)
echo "Listo: $SALIDA"
