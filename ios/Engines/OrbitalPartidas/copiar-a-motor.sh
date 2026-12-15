#!/bin/sh
# Copia el paquete a una app de consola (iCube, DukeX, Olympus, MeloNX, Delta), que viven fuera de git en
# /var/tmp/orbital-motores/<app>. Su `OrbitalPartidas.swift` es la suma de OrbitalPartidas (con +Juntar, TVLink, PartidasTV y Esperas, partidos en la ronda 7) + CarpetaCompartida + Buzon +
# TuPartida + ExtrasDeSwitch (fase 7, solo la usa MeloNX) + TarjetaGameCube (iCube) + AjustesDeJuego, TelonDeJuego, PausaOrbital (IJ-A, UJ-2, UJ-3), AvisoDelMotor (los avisos con «Volver a Orbital», 15 dic 2026), BotonDeInicio (el botón de inicio del mando, 11 dic 2026), BotonOrbitalVista (el botoncito de Orbital, 14 dic 2026), Escena (la ventana al frente), LatidoDeApp (el latido para el modo rápido, 14 dic 2026), PlanDePausa y MandoDePausa (la pausa de un solo plan y B para cerrarla, PU-A y PM-A, 14 dic 2026); Partida y StoredZip van aparte. JuegoBajada no: baja Orbital. Correr tras cambiar cualquiera de ellos.
# Uso: ios/Engines/OrbitalPartidas/copiar-a-motor.sh /var/tmp/orbital-motores/dukex/ios/DukeX/DukeX/OrbitalPartidas
set -e
dest="$1"
[ -n "$dest" ] || { echo "uso: $0 <carpeta de la app>"; exit 2; }
src="$(cd "$(dirname "$0")/Sources/OrbitalPartidas" && pwd)"
mkdir -p "$dest"
cat "$src/OrbitalPartidas.swift" "$src/OrbitalPartidas+Juntar.swift" "$src/TVLink.swift" "$src/PartidasTV.swift" "$src/Esperas.swift" "$src/CarpetaCompartida.swift" "$src/Buzon.swift" "$src/EsperaDeTerminar.swift" "$src/TuPartida.swift" "$src/ExtrasDeSwitch.swift" "$src/TarjetaGameCube.swift" "$src/AjustesDeJuego.swift" "$src/TelonDeJuego.swift" "$src/PausaOrbital.swift" "$src/AvisoDelMotor.swift" "$src/BotonDeInicio.swift" "$src/BotonOrbitalVista.swift" "$src/Escena.swift" "$src/LatidoDeApp.swift" "$src/PlanDePausa.swift" "$src/MandoDePausa.swift" > "$dest/OrbitalPartidas.swift"
cp "$src/Partida.swift" "$src/StoredZip.swift" "$dest/"
echo "listo: $dest"
