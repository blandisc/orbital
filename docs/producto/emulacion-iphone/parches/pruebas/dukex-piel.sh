#!/bin/zsh
# Arma el arnés de la piel de DukeX (`dukex-piel-arnes.swift`) para el simulador, lo instala y lo abre.
# Uso: dukex-piel.sh <udid> [-revisar] [carpeta de DukeX, por omisión /var/tmp/orbital-motores/dukex]
# Con -revisar espera a que termine y sale con 0 si «REVISAR bien». Sin él, deja el arnés abierto para tocar y capturar.
# El simulador tiene que estar encendido (y con su candado tomado: /tmp/orbital-sim.lock).
set -e
UDID=$1; shift
MODO=""; [ "$1" = "-revisar" ] && { MODO=-revisar; shift; }
DUKEX=${1:-/var/tmp/orbital-motores/dukex}
AQUI=${0:A:h}
T=$(mktemp -d -t arnes-piel-dukex); trap 'rm -rf $T' EXIT
APP=$T/ArnesPiel.app; mkdir -p $APP
xcrun --sdk iphonesimulator swiftc -target arm64-apple-ios17.0-simulator -parse-as-library -O \
  $DUKEX/ios/DukeX/DukeX/Presenter/ManicSkin/*.swift $AQUI/dukex-piel-arnes.swift -o $APP/ArnesPiel
mkdir -p $APP/Frameworks && xcrun --sdk iphonesimulator clang -target arm64-apple-ios17.0-simulator -dynamiclib \
  -install_name @rpath/libxemu-ios-core.dylib $AQUI/dukex-piel-nucleo.c -o $APP/Frameworks/libxemu-ios-core.dylib
mkdir -p $APP/Orbital.manicskin && unzip -q $DUKEX/ios/DukeX/DukeX/Skins/Orbital.manicskin -d $APP/Orbital.manicskin
cat > $APP/Info.plist <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>mx.iracheta.orbital.arnes.piel.xbox</string>
<key>CFBundleExecutable</key><string>ArnesPiel</string>
<key>CFBundleName</key><string>Arnés Xbox</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string><key>CFBundleVersion</key><string>1</string>
<key>MinimumOSVersion</key><string>17.0</string>
<key>UIDeviceFamily</key><array><integer>1</integer></array>
<key>UILaunchScreen</key><dict/>
<key>UIRequiresFullScreen</key><true/>
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
<key>UISupportedInterfaceOrientations</key><array>
<string>UIInterfaceOrientationPortrait</string><string>UIInterfaceOrientationLandscapeLeft</string><string>UIInterfaceOrientationLandscapeRight</string>
</array>
</dict></plist>
EOF
codesign -s - --force $APP >/dev/null 2>&1
xcrun simctl install $UDID $APP
if [ -n "$MODO" ]; then
  xcrun simctl terminate $UDID mx.iracheta.orbital.arnes.piel.xbox >/dev/null 2>&1 || true
  SALIDA=$(xcrun simctl launch --console-pty --terminate-running-process $UDID mx.iracheta.orbital.arnes.piel.xbox -revisar 2>&1 | grep -m1 "^REVISAR" | tr -d "\r")
  echo $SALIDA
  [ "$SALIDA" = "REVISAR bien" ]
else
  xcrun simctl launch --terminate-running-process $UDID mx.iracheta.orbital.arnes.piel.xbox
fi
