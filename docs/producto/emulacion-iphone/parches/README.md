# Parches de los motores (IN1-A)

Los motores se compilan fuera del repo (`/var/tmp/orbital-motores/<motor>`). Lo que les cambiamos vive aquí para volver a
armarlos.

**Regla: cada app junta con la TV solo la partida de su propio juego.** El lugar sale de la app que corre (su bundle id o
el Title ID del juego), nunca fijo en un código que comparten varios juegos; un juego sin lugar no se junta. Prueba:
`tests/test_parches_partidas.py`. (2 dic 2026: las apps convertidas de Luigi's Mansion 3 y Mario Kart 8 salieron del mismo
nxnative que Mario Party, con su lugar fijo; LM3 bajó la partida de Mario Party a su carpeta.)

## DukeX (Xbox original, Battlefront II)

`MaftyManicEMU/DukeX` en `56898d11be3eca4d50961fba4f5e12b27eddb634`, más `dukex.patch` (`git apply`). Luego:

1. Copiar `ios/Engines/OrbitalPartidas/Sources/OrbitalPartidas/*.swift` a `ios/DukeX/DukeX/OrbitalPartidas/` y agregarlos al
   destino DukeX en Xcode (el parche no lleva el `project.pbxproj`).
2. El control de Orbital (CT-A): `cat ios/Engines/OrbitalDeltaMotor/Piel/{vidrio,piel-transparente}.swift | xcrun swift -
   "ios/DukeX/DukeX/Skins/DukeX Default.manicskin" ios/DukeX/DukeX/Skins/Orbital.manicskin xbox` (la carpeta `Skins` va
   entera a la app; un juego que abrió Orbital usa esta piel, parado y acostado).
3. El ícono (UJ-4): `scripts/icono_de_consola/icono_de_consola.py Xbox ios/DukeX/DukeX/Assets.xcassets/AppIconGC.appiconset/dukex_gc_1024.png`.
4. Compilar (2 dic 2026; MoltenVK de `KhronosGroup/MoltenVK`, la xcframework dinámica; el nombre «Orbital Xbox» va en
   `XEMU_IOS_DISPLAY_NAME` porque el parche no lleva el `project.pbxproj`):

   ```bash
   cd ios/DukeX && xcodebuild build -project DukeX.xcodeproj -scheme DukeX -configuration Release \
     -destination generic/platform=iOS -derivedDataPath /var/tmp/dd-dukex -allowProvisioningUpdates \
     DEVELOPMENT_TEAM=B7KRCF776Z CODE_SIGN_STYLE=Automatic PRODUCT_BUNDLE_IDENTIFIER=mx.iracheta.orbital.xbox \
     "XEMU_IOS_DISPLAY_NAME=Orbital Xbox" MOLTENVK_FRAMEWORK=<carpeta>/MoltenVK.xcframework/ios-arm64/MoltenVK.framework
   ```

Qué cambia el parche:

- **Presentador Vulkan** también con nuestro bundle (`EmulatorCoreRuntime`): sin esto tomaba el camino de OpenGL y se cerraba.
- **Lanzar una sola vez**: de regreso de StikDebug, un segundo toque arranca sin volver a StikDebug; con el juego arrancando
  o corriendo (30 s), no hace nada. Antes reiniciaba el viaje o mandaba la app a segundo plano y iOS cerraba el juego.
- **Rastro** en `Documents/DukeXLogs/rastro.log`: cada paso del viaje a StikDebug y cada aviso, para leerlo con `devicectl`.
- **Partidas**: `OrbitalPartidas.start` con el disco de Xbox (`Documents/BIOS/xbox_hdd.qcow2` ↔ `xbox-disco`) y el grupo de
  llavero `B7KRCF776Z.mx.iracheta.orbital.partidas` en los entitlements.
- **«Jugar» desde Orbital** (`App/OrbitalJugar.swift`, nuevo en el parche): `orbital-dukex://jugar` lee el pedido del buzón,
  trae la partida de la TV y abre el juego; «Volver a Orbital» va primero en el menú del juego y, al cerrarse, regresa allá con
  la foto de dónde te quedaste (último cuadro de Metal). Al arrancar dice si tiene JIT (proceso depurado = modo rápido).
- **Se siente Orbital (IJ-A, UJ-2, UJ-3, 3 dic 2026)**: en un juego que abrió Orbital, tocar el menú abre la pausa de
  Orbital: congela la Xbox (`xemu_ios_set_paused` en `ui/xemu.c`: el pedido se aplica en el ciclo de pantalla con el
  candado de QEMU, como el «Pausa» del menú de xemu), «Sonido» la silencia (`xemu_ios_set_volume`), «Más de Xbox» lleva
  al menú de DukeX y «Volver a Orbital» cierra y regresa. El telón de Orbital va desde el pedido hasta que el juego corre.
  De los ajustes de Orbital aplica botones, qué tanto se ven, vibrar, sonido e idioma (en la EEPROM antes de encender:
  `user_section + 0x2C`, 1 inglés y 5 español, con su suma recalculada; `IdiomaDeXbox` en `OrbitalJugar.swift`).
- **El control de Orbital (CT-A, 3 dic 2026)**: un juego que abrió Orbital usa `Skins/Orbital.manicskin`
  (`ManicSkin.bundledOrbital`): botones sueltos y transparentes encima del juego, que acostado ocupa todo el alto. Abierto
  desde DukeX, la piel que elegiste. Con un control conectado, DukeX la esconde sola.
- **Juegos que bajó Orbital**: DukeX también lista `Juegos/dukex/<juego>/` del grupo `group.mx.iracheta.orbital.juegos` (solo
  los lee; las bajadas a medias no cuentan). **Sin repetidos:** si el mismo archivo está en ROMs y en esa carpeta, se ve una
  vez, el de Orbital.
- **Pantalla de adentro del Duo**: el Duo tiene dos pantallas propias; la de adentro ya no se toma por tele externa (antes el
  juego se iba a la de afuera y adentro se veía negro).
- **Modo rápido de Orbital (JT-3, 2 dic 2026)**: si la abrió el motor OrbitalJIT de Orbital Ultra (`ORBITAL_JUGAR=1`, ya
  con el depurador pegado), no va a StikDebug: al arrancar toma el pedido del buzón y lanza el juego directo
  (`OrbitalJugar.preparadoPorOrbital`). Sin la variable, todo como antes. Ver `ios/Engines/OrbitalJIT/README.md`.
- **Xbox en un solo paso (UJ-1, 3 dic 2026; compila, sin probar en un iPhone)**: las ~642 pausas del depurador no eran
  pedazos traducidos (DukeX ya escribía por una segunda vista y soltaba al depurador): eran las 640 corrutinas que
  `xemu_ios_main` crea antes de `qemu_init`, cada una con un `SIGUSR2` que detiene al depurador. Ahora la zona de JIT se
  arma antes que ellas (`xemu_ios_universal_jit_early_setup`, tamaño de `tb-size`): un `brk` para prepararla (abajo de
  64 GB, porque StikDebug escribe la dirección con 9 cifras), una prueba por la vista de escritura y otro `brk` para
  soltar. Si la vista no se puede o la prueba falla, respaldo de antes: copiar cada pedazo con el depurador pegado
  (`XEMU_IOS_JIT_FORZAR_COPIA=1` lo fuerza). `latest.log` dice `JIT camino=…` y `pedidos=N`.

Antes del 2 dic 2026 el parche guardado se había quedado atrás de lo instalado (faltaban los tres puntos de arriba). Por eso:
**el parche se regenera desde la carpeta de trabajo cada vez que se instala un emulador cambiado**, y debe aplicar limpio
sobre el commit base (`git apply --check`).

## iCube (GameCube y Wii: Pikmin y cualquier otro)

Reconstruido el 2 dic 2026 (las fuentes de antes se perdieron con `/var/tmp`). `Provenance-Emu/iCube` en
`50d42bca1998772a529569091062a464d39d1e6a` (clon con `--depth 1` y submódulos), más `icube.patch` (`git apply`). Luego:

1. `ios/Engines/OrbitalPartidas/copiar-a-motor.sh <icube>/Source/iOS/App/Common/Orbital/OrbitalPartidas` (tuist toma todo
   `Common/**`, no hay que agregarlo a mano).
2. `cd Source/iOS/App && tuist generate --no-open`.
3. Compilar:

   ```bash
   xcodebuild build -workspace Source/iOS/App/iCube.xcworkspace -scheme "iCube (NJB)" \
     -configuration "Release (Non-Jailbroken)" -destination generic/platform=iOS -derivedDataPath /var/tmp/dd-icube \
     -allowProvisioningUpdates -skipMacroValidation -skipPackagePluginValidation DEVELOPMENT_TEAM=B7KRCF776Z \
     CODE_SIGN_STYLE=Automatic
   ```

Qué cambia el parche:

- **El control de Orbital (CT-A, 3 dic 2026)**: antes de compilar, `cat ios/Engines/OrbitalDeltaMotor/Piel/{vidrio,piel-transparente}.swift | xcrun swift -
  Source/iOS/App/Common/Resources/BundledSkins/gamecubepocket.manicskin
  Source/iOS/App/Common/Resources/BundledSkins/orbital-gamecube.manicskin gamecube`. Al abrir, `OrbitalControllerSkin` (en
  `BundledControllerSkins.swift`, para no regenerar el proyecto) la instala en la biblioteca de pieles (otra vez si cambió
  su huella) y `SkinLibrary.selectedSkin` la devuelve para el control de GameCube cuando el juego lo abrió Orbital.
- **Identidad**: `mx.iracheta.orbital.gamecube` (Release Non-Jailbroken, en `Project.swift`); sin iCloud del otro equipo;
  grupo `group.mx.iracheta.orbital.juegos` y llavero `B7KRCF776Z.mx.iracheta.orbital.partidas`.
- **«Jugar» desde Orbital** (`Common/Orbital/OrbitalJugar.swift`, nuevo): `orbital-icube://jugar` toma el pedido del
  buzón, trae la partida de la TV (hasta 5 s) y abre el juego por su código de disco (`GameLaunchRequest`).
- **Partidas de cualquier juego**: el lugar viene en el pedido (`gc-<código>` de la fila de la TV, o `pikmin` si la TV lo
  trae anotado) y los archivos son los `.gci` de ese código en `GC/<región>/Card A` (`TarjetaGameCube` del paquete). Cada
  lugar jugado se recuerda para juntarlo al salir. Nada fijo por juego: `TarjetaGameCubeTests` lee este parche y falla si
  aparece un lugar o un disco escrito a mano.
- **Juegos que bajó Orbital**: la lista también lee `Juegos/icube` de la carpeta compartida (`LocalGameRoots` en
  `GameFileCacheManager.mm`), solo para leer.
- **Modo rápido de Orbital (JT-3)**: con `ORBITAL_JUGAR=1` (lo abrió el motor OrbitalJIT) toma el pedido al arrancar.
  iCube ya ve sola el depurador pegado (`JitManager`), así que no pide StikDebug. Dice su versión a Orbital y si el juego
  arrancó con el modo rápido (`MotorInfo`).
- **Se siente Orbital (IJ-A, UJ-2, UJ-3 y UJ-4, 3 dic 2026)**:
  - En un juego que abrió Orbital, la pausa es la de Orbital (`Common/Orbital/PausaDeOrbital.swift`): «Seguir», «Guardar
    este momento», «Sonido», «Más de GameCube» (el menú completo de iCube) y «Volver a Orbital». Los atajos del menú
    rápido que abren una pantalla de iCube van directo a ella.
  - Al tomar el pedido pone el telón de Orbital (arte, nombre y «Preparando…») y lo quita cuando el juego arranca.
  - Aplica los ajustes de Orbital › Ajustes › Juegos › Al jugar: botones (si no hay mando), qué tanto se ven, vibrar y
    sonido, y el idioma (GameCube y Wii, antes de arrancar el juego, solo si ya se eligió en Orbital).
  - Se llama «Orbital GameCube» (`DOL_APP_DISPLAY_NAME` en el preset Release (Non-Jailbroken)) y su ícono sale de
    `scripts/icono_de_consola/icono_de_consola.py GameCube` en `AppIconSideload.appiconset/icon.png`.
- **La foto de dónde te quedaste**: al irte de iCube con un juego de Orbital abierto, la captura de Dolphin
  (`DOLDebugBridge.screenshotPNG`) va a `Fotos/<partida>.jpg`.

## MeloNX (Switch: Luigi's Mansion 3, Mario Kart 8, Mario Party Superstars)

**Congelado el 2 dic 2026** (Fernando: este fue el último intento; Switch sigue con apps nativas armadas en la Mac). No se
toca más; el parche queda como está instalado.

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
- **La pantalla de adentro del Duo no es una tele** (2 dic 2026): `Air` (AirPlay) tomaba la pantalla de adentro por externa,
  le ponía la vista de tele y el juego, y adentro se veía negro con los controles (Luigi's Mansion 3). Igual que DukeX:
  `Air.isBuiltInScreen` deja fuera las pantallas propias. También hay rastro al elegir un juego y al abrir su pantalla.
- **Ajustes con su tipo** (2 dic 2026): `Setting<T>` de MeloNX adivina el tipo por el contexto; leído suelto en un texto
  (`\(ajuste.value)`) toma otro y la app truena al tocar un juego. Siempre `ajuste.value as Bool` (o el tipo que sea).
- **Sin candados en la carpeta compartida** (2 dic 2026): .NET pone `flock` a cada archivo que abre, y los juegos viven en la
  carpeta del grupo de apps; iOS mataba a MeloNX suspendido con `0xdead10cc` al cambiarse a otra app (JT-0, al pasar a
  DukeX). `AppDelegate` fija `DOTNET_SYSTEM_IO_DISABLEFILELOCKING=1` antes de que Ryujinx abra nada.

## StikDebug (el que da el modo rápido a MeloNX y DukeX)

`stikdebug.patch` sobre `63713ea` (bundle `mx.iracheta.orbital.stikdebug`, equipo B7KRCF776Z).

- **Bitácora que no tumba al juego** (1 dic 2026): el guion `universal.js` escribe varias líneas por cada pausa del
  depurador, y cada línea redibujaba toda la lista en pantalla. Con Luigi's Mansion 3 StikDebug llegó al 98 % del
  procesador, iOS lo cerró («cpu_resource_fatal», más de 80 % en 60 s) y MeloNX se quedó congelado esperándolo. Ahora
  la bitácora se junta, se pinta a lo más dos veces por segundo, guarda las últimas 300 líneas y no se pinta en segundo plano.
- **Rastro** en `Documents/jit-rastro.log`: cada línea del guion (pausas del depurador, regiones de JIT, cuándo suelta a la
  app), para saber en qué paso se queda un juego.
- **Emparejamiento para Orbital** (JT-1, 2 dic 2026): cada vez que StikDebug prepara o cambia `pairingFile.plist`
  lo deja en el llavero compartido (`mx.iracheta.orbital.partidas`, cuenta `modo-rapido.emparejamiento`), para que
  Orbital encienda el modo rápido sin pasar por StikDebug. Por eso sus entitlements piden ese grupo de llavero.
- Lo demás del parche: el bundle y el grupo de apps con nuestro prefijo (`mx.iracheta.orbital`), sin el grupo de StikDebug original.

## nxnative (juegos de Switch convertidos en app: Mario Party Superstars, Luigi's Mansion 3, Mario Kart 8 Deluxe)

`seedds/nxnative` en `e418308`, más `nxnative.patch` (`git apply`; trae su propia copia de las partidas en
`dm/ios/Sources/Orbital*.swift`, más vieja que `ios/Engines/OrbitalPartidas`: sin buzón ni foto). Cada juego se arma con
`scripts/build_ipa_from_nsp.py <carpeta con el juego y su actualización> -k prod.keys --prepare-xcode --team-id B7KRCF776Z
--bundle-id mx.iracheta.orbital.<mps|lm3|mk8>` con `DM_ENTITLEMENTS` apuntando a un archivo con el grupo de llavero
`$(AppIdentifierPrefix)mx.iracheta.orbital.partidas`, el grupo `group.mx.iracheta.orbital.juegos` y `increased-memory-limit`; luego `xcodebuild build` del esquema del juego.

- **Se siente Orbital (IJ-A y UJ-3, 3 dic 2026)**: la copia de las partidas es la de `copiar-a-motor.sh` (con los nombres
  de antes: `OrbitalPartidas.swift`, `OrbitalPartida.swift`, `OrbitalStoredZip.swift`); el menú del juego trae «Volver a
  Orbital» primero (su menú es una lista de UIKit, no la pausa de Orbital: el juego no se congela) y el idioma de los
  juegos de Orbital › Al jugar entra como `DM_LANG` (`es-419` o `en-US`) si ya se eligió. Para leerlo, el archivo de
  `DM_ENTITLEMENTS` lleva también el grupo `group.mx.iracheta.orbital.juegos`. Sin telón (Orbital abre la app directo, sin
  buzón) y con el nombre y el ícono del juego: son una app por juego y así se distinguen.
- **Mario Party Superstars** no se puede volver a armar: su carpeta de trabajo y su juego ya no están en la Mac.
- **Partidas**: `OrbitalPartidasPuente` elige el lugar por bundle id (`lugares`): `mps` → `mario-party-superstars`,
  `lm3` → `luigis-mansion-3`, `mk8` → `mario-kart-8`. Un juego nuevo necesita su fila aquí y su lugar en la TV.
- **Abrir desde Orbital**: cada app registra su bundle id como esquema (`mx.iracheta.orbital.lm3://`…); Orbital la prefiere
  al emulador cuando está instalada (`PhoneGame.ownApps`). La Mario Party instalada es de antes y registra `orbital-mps`: si
  se vuelve a armar, cambia `GameEngine.marioParty.scheme` a `mx.iracheta.orbital.mps` en el mismo commit.
- **Una vez**: si la app trae la marca del lugar de Mario Party sin ser Mario Party (las de antes del arreglo), aparta
  `save/` y `save.work/` a `Documents/save-de-mario-party/` sin borrarlos.
- **Mario Kart 8**: el perfil registrado pide las actualizaciones 4.0.0 y 4.0.1; con solo la 4.0.1 el script arma un perfil
  derivado solo (así se armó el 2 dic).
