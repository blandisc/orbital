#!/bin/zsh
# agente.sh — NS-2: la Mac atiende sola los pedidos de Switch del iPhone (sin comandos). Instala un agente de launchd que
# cada 2 minutos corre `preparar.py --tv --una-vez --limpiar`; launchd no arranca otro mientras uno sigue armando.
#
# Uso:  scripts/preparar_switch/agente.sh instalar | quitar | estado
#   instalar: copia preparar.py a ~/Library/Application Support/Orbital/ (así no depende de una copia del repo que otra
#             sesión cambie) y carga el agente. Correrlo otra vez actualiza la copia.
#   Bitácora: ~/Library/Logs/orbital-preparar-switch.log
set -euo pipefail
ETIQUETA=mx.iracheta.orbital.preparar-switch
CASA="$HOME/Library/Application Support/Orbital"
PLIST="$HOME/Library/LaunchAgents/$ETIQUETA.plist"
BITACORA="$HOME/Library/Logs/orbital-preparar-switch.log"
AQUI=${0:A:h}

case "${1:-}" in
instalar)
  security find-generic-password -s orbital-tv-mac -a mac >/dev/null 2>&1 \
    || { echo "Falta emparejar esta Mac con la TV (llave orbital-tv-mac). Ver README." >&2; exit 1; }
  mkdir -p "$CASA" "${PLIST:h}"
  cp "$AQUI/preparar.py" "$CASA/preparar-switch.py"
  cat > "$PLIST" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$ETIQUETA</string>
  <key>ProgramArguments</key><array>
    <string>/usr/bin/python3</string><string>-I</string><string>$CASA/preparar-switch.py</string>
    <string>--tv</string><string>--una-vez</string><string>--limpiar</string>
  </array>
  <key>EnvironmentVariables</key><dict><key>PATH</key><string>/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin</string></dict>
  <key>StartInterval</key><integer>120</integer>
  <key>RunAtLoad</key><true/>
  <key>ProcessType</key><string>Background</string>
  <key>LowPriorityIO</key><true/>
  <key>StandardOutPath</key><string>$BITACORA</string>
  <key>StandardErrorPath</key><string>$BITACORA</string>
</dict></plist>
PL
  launchctl bootout "gui/$(id -u)/$ETIQUETA" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$PLIST"
  echo "Agente cargado: cada 2 min revisa los pedidos de la TV. Bitácora: $BITACORA" ;;
quitar)
  launchctl bootout "gui/$(id -u)/$ETIQUETA" 2>/dev/null || true
  rm -f "$PLIST" "$CASA/preparar-switch.py"
  echo "Agente quitado." ;;
estado)
  launchctl print "gui/$(id -u)/$ETIQUETA" 2>/dev/null | grep -E "state|last exit" || echo "No está cargado."
  tail -5 "$BITACORA" 2>/dev/null || true ;;
*) echo "Uso: $0 instalar | quitar | estado" >&2; exit 1 ;;
esac
