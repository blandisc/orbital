# Parches de los motores (IN1-A)

Los motores se compilan fuera del repo (`/var/tmp/orbital-motores/<motor>`). Lo que les cambiamos vive aquí para volver a
armarlos.

## DukeX (Xbox original, Battlefront II)

`MaftyManicEMU/DukeX` en `56898d11be3eca4d50961fba4f5e12b27eddb634`, más `dukex.patch` (`git apply`). Luego:

1. Copiar `ios/Engines/OrbitalPartidas/Sources/OrbitalPartidas/*.swift` a `ios/DukeX/DukeX/OrbitalPartidas/` y agregarlos al
   destino DukeX en Xcode (el parche no lleva el `project.pbxproj`).
2. Compilar con el comando de `dia-de-prueba-2026-11-28.md` (bundle `mx.iracheta.orbital.xbox`, equipo B7KRCF776Z).

Qué cambia el parche:

- **Presentador Vulkan** también con nuestro bundle (`EmulatorCoreRuntime`): sin esto tomaba el camino de OpenGL y se cerraba.
- **Lanzar una sola vez**: de regreso de StikDebug, un segundo toque arranca sin volver a StikDebug; con el juego arrancando
  o corriendo (30 s), no hace nada. Antes reiniciaba el viaje o mandaba la app a segundo plano y iOS cerraba el juego.
- **Rastro** en `Documents/DukeXLogs/rastro.log`: cada paso del viaje a StikDebug y cada aviso, para leerlo con `devicectl`.
- **Partidas**: `OrbitalPartidas.start` con el disco de Xbox (`Documents/BIOS/xbox_hdd.qcow2` ↔ `xbox-disco`) y el grupo de
  llavero `B7KRCF776Z.mx.iracheta.orbital.partidas` en los entitlements.
