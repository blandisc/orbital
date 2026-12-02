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

## MeloNX (Switch: Luigi's Mansion 3, Mario Kart 8, Mario Party Superstars)

`AzureDominus/melonx` en `55f84af15144e40d7fbe8984747855534d2a8ec1`, más `melonx.patch` (`git apply` desde la raíz del
repo; trae `OrbitalMeloNX.swift` e `IndiceDePartidas.swift`). Luego:

1. Copiar `ios/Engines/OrbitalPartidas/Sources/OrbitalPartidas/*.swift` a `src/MeloNX/MeloNX/App/Orbital/OrbitalPartidas/`.
2. .NET 8 en `/var/tmp/dotnet8` (el parche lo agrega a `get_dotnet.sh`) y compilar con el Duo como destino y
   `-allowProvisioningUpdates` (así el perfil incluye el aparato). Necesita JIT: StikDebug con `universal.js`.

Qué cambia el parche:

- **Escenas (iOS 27)**: sin el ciclo de escenas, iOS 27 la cerraba al abrir (`_UIApplicationEvaluateRuntimeIssueForNoSceneLifecycleAdoption`).
  `Info.plist` declara la escena con `$(PRODUCT_MODULE_NAME).SceneDelegate`; la ventana se crea en `SceneDelegate` y los
  enlaces que abre Orbital entran por `AppDelegate.abrir(_:)`, desde `scene(_:openURLContexts:)` o al arrancar.
- **Juegos y extras de Orbital**: la lista también lee lo que baja Orbital a la carpeta compartida; lo compartido no se
  borra desde MeloNX, solo sale de la lista.
- **Extras que no tumban la app**: un `.nsp` roto da `success = false` en vez de una excepción fuera de
  `[UnmanagedCallersOnly]` (cerraba la app en cada arranque); la lista va en memoria no administrada y Swift la suelta.
- **Siempre emulador**: al abrir se fija `MeloNXAppMode = emulator`. Con «Use this iPhone as Controller» (el botón azul de
  la primera pantalla) Ryujinx nunca arrancaba y un juego desde Orbital se quedaba en negro (1 dic). También fija
  `stikJIT = true`: venía apagado y el juego esperaba el JIT para siempre, en negro, sin ir a StikDebug.
- **Abrir en frío desde Orbital no la cierra**: el pedido del buzón espera (hasta 20 s) a que Ryujinx tenga su carpeta de datos
  antes de leer los juegos; leer uno antes cerraba la app (`VirtualFileSystem` sin `BaseDirPath`, Luigi's Mansion 3, 1 dic).
  Al quedar lista, la lista se vuelve a leer con los juegos de Orbital. Un mismo juego en `roms` y en la carpeta compartida
  se ve una vez (por Title ID).
- **TXM en iOS 27** (1 dic 2026): MeloNX buscaba el archivo de TXM en Preboot y en iOS 27 el sandbox ya no lo deja ver, así
  que creía que el A20 no tenía TXM. Mandaba a StikDebug su guion viejo, que se traga las señales del juego, y Ryujinx
  nunca soltaba al depurador: Luigi's Mansion 3 en negro y congelado. Ahora, como StikDebug, en iOS 27 todo tiene TXM salvo
  los iPad Pro de 2018; así StikDebug usa `universal.js`.
- **Rastro de cada intento** (1 dic 2026) en `Documents/OrbitalLogs/rastro.log`: abrir, pedido de Orbital, JIT, entrada a
  Ryujinx, todo lo que dice Ryujinx y cada 5 s si el hilo principal responde. Escribe directo al archivo: sirve aunque la
  app se trabe (antes la bitácora de Ryujinx salía vacía con el juego en negro).
- **Volver a Orbital**: primero en el menú del juego; toma la foto de dónde te quedaste, cierra el juego y regresa.

## StikDebug (el que da el modo rápido a MeloNX y DukeX)

`stikdebug.patch` sobre `63713ea` (bundle `mx.iracheta.orbital.stikdebug`, equipo B7KRCF776Z).

- **Bitácora que no tumba al juego** (1 dic 2026): el guion `universal.js` escribe varias líneas por cada pausa del
  depurador, y cada línea redibujaba toda la lista en pantalla. Con Luigi's Mansion 3 StikDebug llegó al 98 % del
  procesador, iOS lo cerró («cpu_resource_fatal», más de 80 % en 60 s) y MeloNX se quedó congelado esperándolo. Ahora
  la bitácora se junta, se pinta a lo más dos veces por segundo, guarda las últimas 300 líneas y no se pinta en segundo plano.
- **Rastro** en `Documents/jit-rastro.log`: cada línea del guion (pausas del depurador, regiones de JIT, cuándo suelta a la
  app), para saber en qué paso se queda un juego.
- Lo demás del parche: el bundle y el grupo de apps con nuestro prefijo (`mx.iracheta.orbital`), sin el grupo de StikDebug original.
