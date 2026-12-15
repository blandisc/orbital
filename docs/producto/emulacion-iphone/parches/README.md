# Parches de los motores (IN1-A)

Los motores se compilan fuera del repo (`/var/tmp/orbital-motores/<motor>`). Lo que les cambiamos vive aquí para volver a
armarlos.

**Regla: una app de consola no se entrega si no abre.** Se instala con `ios/scripts/instalar-consola.sh <app> <iPhone>`,
que antes corre `ios/scripts/revisar-simbolos.py`: cada biblioteca de adentro (y de sus extensiones) viene en la app y
encuentra lo que pide de las otras; y
las dependencias que llegan ya compiladas van fijas a una versión exacta (14 dic 2026: iCube 13 se cerraba al abrir porque
PVLookup subió solo a la 1.2.2, armada con otro SQLite que el de la app; «GameCube está tronando»). Prueba:
`tests/test_parches_consolas.py`.

**Regla: cada app junta con la TV solo la partida de su propio juego.** El lugar sale de la app que corre (su bundle id o
el Title ID del juego), nunca fijo en un código que comparten varios juegos; un juego sin lugar no se junta. Prueba:
`tests/test_parches_partidas.py`. (2 dic 2026: las apps convertidas de Luigi's Mansion 3 y Mario Kart 8 salieron del mismo
nxnative que Mario Party, con su lugar fijo; LM3 bajó la partida de Mario Party a su carpeta.)

**Regla: cada botón se ve y se toca entero donde está dibujado, con el color de su consola.** En iCube y DukeX la piel crece
entera y por igual, nunca por pedazos. De pie, en cualquier pantalla, el juego va arriba a todo lo ancho (entre las
áreas seguras de los lados; arriba, 24 puntos o el área segura si es mayor) y el control llena lo de abajo, a lo ancho y
sin hueco (el juego va pegado al control; si sobra alto, queda arriba del juego, nunca entre los dos; una piel parada solo «cabe» si deja el juego a todo lo ancho y cada toque en 44, si no va la siguiente más baja): la piel de Orbital trae varias pieles paradas enteras (`franjasParadas` en `piel-transparente.swift`: alta para
un iPhone, media para el SE y el Duo cerrado, ancha para el Duo abierto y, en GameCube, baja para el Duo abierto con la barra
de estado) y la app usa la más alta que quepa (DukeX `ManicSkin.standingFits`, iCube `SkinLayout.standingFits`, y el
revisor igual). Cada una es transparente arriba de sus botones y negra de ahí para abajo; si su franja no mide lo que dice,
no se arma (Fer, 8 dic 2026: «no llena la pantalla»; 13 dic: «no ocupa los extremos de la derecha y la izquierda»; 14 dic:
«que el control de Xbox, cuando está en modo parado, ocupe toda la pantalla»). Lo que se ve puede ser chico; el toque crece
después (`agrandarToques`). Guardar y cargar rápido, invisibles encima del juego, ya no están (van en la pausa de Orbital).
Parada o acostada lo decide la forma de la pantalla, no la postura que dice la escena, que a media vuelta todavía es la de
antes (Fer, 13 dic: «cuando lo rotas y regresas se queda roto»; iCube ya lo hacía así). Nunca se reparten los botones ni se corta el dibujo en pedazos; ningún
botón se sale de la pantalla, la bolita de la palanca cabe en su aro, cada botón se toca en al menos 44 puntos donde haya
espacio (sin meterse en el área de otro: Delta aprieta todos los que tienen el dedo) y «Orbital» guarda aire de lo que se
aprieta sin mirar (8 dic 2026: cuadros negros, X y Y cortadas, palanca al doble, sticks que no respondían; «que funcione,
no que llene»). Los botones llevan el color de la consola de verdad (`colores` en cada piel). Antes de entregar:
`xcrun swift ios/Engines/OrbitalDeltaMotor/Piel/revisar-control.swift <salida> --conocidas=ios/Engines/OrbitalDeltaMotor/Piel/fallas-conocidas.txt gba=… gbc=… nds=… gamecube=… xbox=…`
(con las pieles de `ios/Vendor/motores/delta/iphoneos/OrbitalDeltaMotor.framework`, la de iCube y la de DukeX). En iCube, además, `OrbitalSkinTouchTests`
lo hace con el código de la app; en DukeX, que no corre en el simulador, `pruebas/dukex-piel.sh <udid> -revisar` arma su
piel con su propio código en una app de prueba y la revisa en cada pantalla y al girar (sin `-revisar` la deja abierta para
tocarla y girarla). Sale con 1
si aparece una falla que no está en la lista o si una de la lista ya no pasa (tercera revisión del 14 dic 2026: antes
contaba fallas, y una nueva podía tapar a una arreglada). El área segura de los cuatro lados se revisa en las cinco
consolas y, en los juegos de dentro (Delta aprieta todo lo que queda bajo el dedo), dos botones se enciman si se enciman
sus áreas de toque; en GameCube y Xbox, que escogen uno, lo que se ve. Xbox y GameCube: 0 fallas. Las de Delta que eso
destapó (14 dic 2026) están en la lista con su nombre y las quita el agente de los juegos de dentro al arreglarlas. Las seis que quedaban eran de
los juegos de dentro y ya miden 44: de pie, la piel de 320×240 del GBA y el GBC se mide como de pie
(`minimoDeToque(…, acostado:)`), un toque que ya salía de la piel crece hacia dentro, uno al que le falta toma lo que le
sobra a su vecino sin pasar de su dibujo (Start del DS), y L y R del DS en el Duo cerrado se quedan en la orilla de su
lado, fuera de las pantallas (prueba `PielToquesDeDeltaTests`).

**Regla: ni el juego ni los botones van debajo de la barra de sensores, la isla o las esquinas.** Cada pantalla tiene sus
cuatro áreas seguras, parada y acostada (`OrbitalAreaSeguraTests.tabla` en iCube = `pantallas` del revisor =
`OrbitalSkinTouchTests`): Duo abierto de pie 82 arriba y acostado 84 del lado de la barra; Duo cerrado 84 del lado de la
barra, de pie y acostado; 17 Pro 62 arriba de pie y 62 a cada lado acostado; abajo, la raya de inicio (34, o 21 acostado
en el 17 Pro). En el Duo abierto, los 82 de arriba y los 84 del lado son la barra de estado: DukeX la esconde en el juego
y ahí son 0 (`sinBarra`); iCube no. En el Duo cerrado, los 84 son la cámara y se quedan. Medido en el simulador con
`OrbitalAreaSeguraTests` de iCube en las cuatro posturas, con y sin barra; la prueba falla si cambia.
iCube (`SkinLayout.make(…, safe:)`) y DukeX (`ManicSkin`, `lados`) acomodan la piel y el juego entre las áreas de los
lados, y «a todo lo ancho» es ese ancho; arriba del juego, 24 o el área de arriba. La raya de inicio no se esquiva con los
botones (van a 16 puntos del borde, XA-B); con el juego, sí. Acostada, la piel de Xbox y la de GameCube toman el toque de
44 en la pantalla que les deja menos ancho (`acostadoEntreLados`), y en Xbox LS va junto a su palanca, RS junto a la suya
y Start junto a Back, para que la palanca derecha también llegue a 44. **Acostado en el Duo, la piel alta** (opción B,
cuarta revisión del 14 dic 2026; Fer: más ancho, no menos): si entre sus lados la pantalla mide menos de 1.5 de ancho por
alto, iCube (`SkinOverlayInput.representation(…, canvas:, safe:)`), DukeX (`ManicSkin`, `landscapeAlto`) y el revisor usan
la piel `landscapeAlto` de 594×466. Quinta revisión del 14 dic 2026: la cruz de Xbox medía 66 (unos 22 puntos por
brazo); ahora **cada dirección de la cruz mide 44 de hondo y de ancho** (`brazo` en el revisor, como lo decide cada motor:
DukeX pasado el 28 % del medio lado, iCube fuera del 18 % del centro). La cruz tiene una casilla de 115 que es su toque y
se dibuja más chica al centro (`ponerCruz`); la izquierda (123) lleva LT·LB, la palanca con LS, la cruz, Back·Start y
«Orbital» (GameCube: L, palanca, cruz, Start y «Orbital»), y la derecha (71) una sola columna (Xbox: RB, RT, Y, X, B, A, RS
y la palanca; GameCube: Z, R, Y, X, A, B y la palanca C). El juego mide 400×300 en el Duo cerrado (antes 420×315 con la
cruz chica, y 364×274 antes de la piel alta) y unos 574×431 en el abierto, con cada toque de 44 o más. Acostado en el
17 Pro la cruz también llega; faltan la franja parada y la Xbox acostada en el SE (39): están en `fallas-conocidas.txt`. En el SE, ABXY de Xbox va a 49 de
renglón para que cada toque llegue a 44. El revisor toca todos los botones (también Guardar y Cargar) de cada consola en el iPhone, el Duo cerrado y el Duo abierto, parado y acostado, y deja una imagen de cada
caso; en iCube, además, `OrbitalSkinTouchTests` lo hace con el código de la app. Los juegos de dentro de Orbital (GBA,
GB/GBC y DS con Delta) llevan los botones donde los pone Delta, en cada postura: en el Duo abierto, si la consola no trae
acomodo, el de iPad de Delta (lo mismo que hace Delta); acostados, «Orbital» va arriba al centro y el juego baja lo justo
para que no lo tape, con su toque de 44 puntos también en el Duo cerrado (`hacer-piel.swift`; Fer, 13 dic 2026: «la
distribución de teclas como Delta», en el DS «arriba en medio»; prueba `PielOrbitalAcostadoTests`, que arma la piel con el
mismo código). Prueba: `tests/test_parches_pantalla.py` (7, 8 y 13 dic 2026).

**DeltaCore (`deltacore.patch`, lo aplica `ios/scripts/motor-delta.sh`)**: al soltar un botón, su luz se apaga con un
fundido corto (`ButtonsInputView.apagarLuz`) en vez de desaparecer de golpe; al apretar, se prende al instante (Fer, 13 dic
2026: «el botón de puntear desaparece muy rápido y de manera muy abrupta»). Con «Reducir movimiento», sin fundido.

**Regla: con mando, el juego es todo de la pantalla y el botón de inicio del mando regresa a Orbital.** En un juego que abrió
Orbital no se dibuja nada alrededor (iCube ponía sola su tele de adorno en cuanto conectabas un mando y el juego quedaba con
dos barras a los lados, sin crecer). El botón de inicio (el del logotipo) se le pide a iOS y vuelve a Orbital, y al conectar
el mando, o al abrir con él ya conectado, un aviso dice «Para volver a Orbital, pica ⌂» con el dibujo de ese botón: lo hace
`BotonDeInicio` de OrbitalPartidas (entra con `copiar-a-motor.sh`), igual que en los juegos de dentro de Orbital
(`GamePads.onHome`). Fer, 11 dic 2026: «dos barras a los lados que impiden que crezca cuando tienes control»; «un botón que
sea como el regresar a Orbital y que salga una notificación». Prueba: `tests/test_parches_pantalla.py`.

## DukeX (Xbox original, Battlefront II)

`MaftyManicEMU/DukeX` en `56898d11be3eca4d50961fba4f5e12b27eddb634`, más `dukex.patch` (`git apply`). Luego:

1. `ios/Engines/OrbitalPartidas/copiar-a-motor.sh <dukex>/ios/DukeX/DukeX/OrbitalPartidas` y agregar sus tres archivos al
   destino DukeX, y también `App/OrbitalJugar.swift` y `App/OrbitalReglas.swift` (el parche no lleva el `project.pbxproj`; con la gema `xcodeproj`: `new_file` en un grupo
   `OrbitalPartidas` y `source_build_phase.add_file_reference`).
2. El control de Orbital (CT-A): `cat ios/Engines/OrbitalDeltaMotor/Piel/{vidrio,piel-transparente}.swift | xcrun swift -
   "ios/DukeX/DukeX/Skins/DukeX Default.manicskin" ios/DukeX/DukeX/Skins/Orbital.manicskin xbox` (la carpeta `Skins` va
   entera a la app; un juego que abrió Orbital usa esta piel, parado y acostado). Regla (4 dic 2026, «no sirve el control
   cuando lo acuestas»): acostado, cada botón va en la franja de su lado y ninguno tapa el juego, se sale de la pantalla
   ni se encima con otro; si alguien lo rompe, el script no arma la piel (`revisarAcostado`). Vale igual para GameCube.
   Desde el 14 dic 2026 cada franja se reparte en renglones y cada botón tiene su casilla, que es su toque: mide 44 puntos
   en la pantalla donde la piel queda más chica (el Duo cerrado), no se encima con otra ni se mete al juego; lo que se ve
   es más chico, al centro. Si una casilla no cabe, la piel no se arma («Toques acostados de…»).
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
- **Los pulgares primero y «Orbital» donde no se aprieta sin querer** (15 dic 2026, CX-B · CG-A · CL-A). De pie, en Game
  Boy y Game Boy Advance, Select y Start más grandes con «Orbital» en medio; acostados, el juego a todo lo alto con los
  botones encima. En Xbox de pie, la cruz arriba y la palanca de moverse abajo, la de la cámara arriba y A B X Y abajo, y
  Back · Orbital · Start al pie (en la franja baja del SE y el Duo abierto se queda el acomodo de antes: no cabe sin que la
  cruz baje de 44); acostado, Back, Start y «Orbital» un poco más grandes. Lo vigila
  `test_select_orbital_start_al_centro_y_el_juego_a_todo_lo_alto`, y el revisor mide toques y encimados.
- **De pie, Back · «Orbital» · Start hasta abajo en las tres pieles** (15 dic 2026; Fer: «Start, Back y Orbital… hasta abajo
  en modo parado»): también en la franja baja del Duo abierto, con la cruz sobre la palanca de moverse, la de la cámara al centro
  y A B X Y a la derecha. Lo cuida `test_xbox_de_pie_back_orbital_y_start_hasta_abajo_en_todas` y el revisor de los controles.
- **Un dedo que se levanta suelta lo que apretaba, y tu control es el jugador 1** (15 dic 2026; Fer: «se pega el stick» y
  «no reconoce el control externo»). El soltar de un toque pasa siempre, aunque el otro pulgar acabe de tocar; lo que el
  control cree apretado con un dedo que ya no está se suelta; el stick cuenta desde donde pusiste el dedo y crece su zona
  (CS-B); doble toque en un stick es LS o RS (CX-B). Un control que se conecta a media partida pasa al puerto 1 en cuanto
  se quitan los botones de pantalla. Lo vigilan `test_xbox_un_dedo_que_se_levanta_suelta_lo_que_apretaba` y
  `test_xbox_el_control_de_verdad_es_el_jugador_uno` (`tests/test_parches_consolas.py`). **Abierto:** el cierre al jugar
  con el Duo abierto o parado (`pgraph_vk_end_single_time_commands`, dos partes del motor de Vulkan a la vez).
- **El control de Orbital (CT-A, 3 dic 2026)**: un juego que abrió Orbital usa `Skins/Orbital.manicskin`
  (`ManicSkin.bundledOrbital`): botones sueltos y transparentes encima del juego, que acostado ocupa todo el alto. Abierto
  desde DukeX, la piel que elegiste. Con un control conectado, DukeX la esconde sola.
- **Juegos que bajó Orbital**: DukeX también lista `Juegos/dukex/<juego>/` del grupo `group.mx.iracheta.orbital.juegos` (solo
  los lee; las bajadas a medias no cuentan). **Sin repetidos:** si el mismo archivo está en ROMs y en esa carpeta, se ve una
  vez, el de Orbital.
- **Sin logo al abrir** (14 dic 2026): la pantalla de arranque es negra (`UILaunchScreen` con el color `LaunchBlack`), para
  que entre el telón de Orbital y el de DukeX no salga nada. Si solo se cambia Swift, el núcleo (`libxemu-ios-core.dylib`,
  `libslirp.0.dylib`) y MoltenVK pueden salir de la app anterior: `XEMU_IOS_CORE_DYLIB=… XEMU_IOS_SLIRP_DYLIB=…`.
- **La zona de JIT, fuera del hilo principal** (14 dic 2026; Fer, 13 dic: «tronó con el de lanzar»): antes de
  `xemu_ios_main`, `EmulatorCoreRuntime` llama `xemu_ios_universal_jit_early_setup` en un hilo aparte (`Task.detached`),
  con el tamaño de `tb-size`; el núcleo la reusa. **No arregla** el cierre del vigilante (0x8BADF00D): el depurador detiene
  la app entera en cada pedido. Se mide: la bitácora (`DukeXLogs/rastro.log`) dice la hora en que se pidió la zona y
  cuántos milisegundos tardó. `XEMU_IOS_DIRECT_RWX_COPY` se quita antes, como en `invoke`; los manejadores de señales del
  núcleo se ponen después, como antes (solo escriben el rastro de un cierre).
- **Volver a «Jugar» con el juego abierto** no pone el telón encima (antes tapaba el juego 45 s) y lo quita antes de
  esperar nada; iCube igual. Si pides **otro** juego, el abierto no se cierra ni se le cambia el nombre ni la foto: avisa
  «Cierra X para abrir Y». Se compara el Title ID (iCube, el disco); si falta, el juego que pidió Orbital antes o su carpeta
  (`Juegos/dukex/<juego>/`); si no se puede saber, o está el tablero de la Xbox, también avisa (tercera revisión, 14 dic).
  Si el juego no se encuentra o no arranca (`launch` dice si arrancó; iCube espera hasta 20 s a que corra), se quitan el
  telón y el botón de inicio y avisa (en iCube el juego y su lugar en Orbital se quedan, por si arranca después; los 20 s
  no corren con la app atrás ni con una pregunta en pantalla, como «Waiting for JIT»). El candado de 30 s de «Lanzar» ya no vale si ese arranque terminó o falló.
- **Sin JIT no se arranca** (revisiones del 14 dic 2026; quizá era el «tronó con el de lanzar»): `CS_DEBUGGED` se queda
  marcado aunque el depurador ya se haya despegado, y con el JIT universal armar la zona sin depurador cerraba la app. Hay
  JIT si la zona ya está armada (`xemu_ios_universal_jit_ready` del núcleo; con un núcleo de antes,
  `xemu_ios_universal_jit_early_size` > 0) **o** si hay un depurador pegado ahora (`P_TRACED`, `OrbitalReglas.hayJIT`). Al
  armarla el núcleo suelta al depurador a propósito (`jit26_detach`), así que `P_TRACED` se mira solo antes de armar y solo
  si no hay zona (la tercera revisión lo miraba también después, y la Xbox no abría nunca). El segundo juego del mismo
  proceso reusa la zona y no va a StikDebug (`OrbitalReglas.vaAStikDebug`). Sin JIT: «Falta el JIT», se quitan el telón y
  el botón de inicio. Si mientras se esperaba la app se fue a segundo plano, el arranque queda pendiente hasta que vuelvas.
  `xemu_ios_universal_jit_ready` entra con la próxima compilación del núcleo (`build-core-ios.sh`, necesita vcpkg). Cómo armar el núcleo desde cero (vcpkg, MoltenVK y sus trampas): `dukex-nucleo-receta.md` (15 dic 2026).
- **El disco nunca a medio escribir** (revisiones del 14 dic 2026, `DiscoDeXbox` en `OrbitalReglas.swift`): justo antes
  de encender la Xbox (`invoke`) el disco queda marcado como sucio (también guardado: si iOS cierra la app con el juego
  abierto, al volver sigue sucio) y sucio no se trae ni se manda, ni al ir a segundo plano. Solo un final con estado 0 quita
  la marca y lo manda una vez (si vuelves a Orbital, al irte). Si falla antes de encender, nada cambia. Al abrir la app con
  el disco sucio, cuando la app ya está al frente (`scenePhase == .active`, una vez por proceso; al abrir puede no haber
  ventana) o antes de lanzar un juego que pide Orbital, pregunta «La Xbox se cerró de golpe», con «Usar el de la TV» y
  «Mandar este», en su propia ventana encima del telón. Quinta revisión: cada respuesta se fuerza (`DiscoConLaTV`: la de la
  TV se baja y se pone; la de aquí se manda con `force`), porque `PartidaPaso` mandaba el disco a medias si la TV no había
  cambiado; una sola pregunta a la vez y nunca con la Xbox encendida; con el disco sucio, el pedido de Orbital no junta
  antes (`antesDeJugar`) y el juego espera la respuesta. Sin TV, sigue sucio, se avisa arriba y se pregunta la próxima vez.
  Sexta revisión: forzar pasa por `OrbitalPartidas.forzar(partida, .tv/.aqui)` (respaldo, escribir, fechar y acordar la
  huella), así lo que juegues después de contestar se manda solo al salir; con el modo rápido (`ORBITAL_JUGAR=1`) no se
  pregunta (Orbital no puede esperar: se juega con el de aquí y al salir manda o pregunta `PartidaPaso`); al encender la
  Xbox, la pregunta abierta se corta y no se avisa como falla de la TV.
- **Un juego por proceso** (quinta revisión): un segundo juego en el mismo proceso no está probado; tras encender y apagar
  la Xbox, «Lanzar» y los pedidos de Orbital avisan «Cierra y vuelve a abrir DukeX». La zona de JIT exige el tamaño de este
  arranque (`OrbitalReglas.zona`); sin `xemu_ios_universal_jit_ready`, además que el depurador quedara suelto al armarla. Pausar y vaciar los discos al ir a segundo plano no se hizo: `bdrv_flush_all` del
  núcleo solo se puede llamar con el candado de QEMU, y no hay una entrada para eso sin recompilar el núcleo.
- **Pruebas sin la app**: DukeX no tiene objetivo de pruebas; `parches/pruebas/dukex-reglas.swift` se compila con
  `App/OrbitalReglas.swift` tal como sale del parche y con OrbitalPartidas de verdad (el disco se prueba contra él y una TV
  de mentiras), y lo corre `tests/test_parches_consolas.py` (en una Mac); borra su suite de UserDefaults al terminar.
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

   Con poco disco (11 dic 2026): los paquetes que baja `tuist generate` pesan 6.5 GB (Sentry trae todas las plataformas).
   Para el iPhone basta la parte `ios-arm64` de cada `.xcframework` de `SourcePackages/artifacts`: borrar las demás y su
   `_CodeSignature`, y quitar del `Info.plist` las que ya no están (queda en ~0.5 GB; el simulador ya no compila con eso).
   Si se mueve la carpeta de `DerivedData` a `/var/tmp/dd-icube`, dejar un enlace en el lugar viejo: el proyecto la nombra.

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
  lugar jugado se recuerda para juntarlo al salir, y también el de un juego de GameCube que arrancó sin Orbital
  (`recordarElQueArranco`, al `DOLEmulationDidStart`: `gc-<código>`, sin traer nada encima de la tarjeta que ya usa; si
  su disco ya tenía lugar, como `pikmin`, se queda con ese; Wii no). Al arrancar, antes que nada, se cierra el plazo de la
  traída (`cerrarPlazo`): lo que llegue tarde de la TV ya no pisa la tarjeta a media partida. Nada fijo por juego: `TarjetaGameCubeTests` lee este parche y falla si
  aparece un lugar o un disco escrito a mano.
- **Con otro juego abierto, un pedido avisa** «Cierra X para abrir Y» y no toca el abierto; el mismo disco sigue como
  antes. Un pedido sin disco, o un disco que la biblioteca no tiene (la busca 3 s, como ella), avisa y suelta el botón de
  inicio. Al terminar un juego se olvida el de Orbital (`juegoTermino`): el siguiente de la biblioteca no hereda su piel,
  su pausa ni su foto. Prueba: `OrbitalPedidoTests` (14 dic 2026, revisión).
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
- **Gatillos con su clic** (14 dic 2026; Fer: «Luigi's Mansion no detecta cuando dejo presionado el gatillo derecho»): el
  perfil `Data/Sys/Profiles/GCPad/Physical Controller.ini` pone `Triggers/L` y `Triggers/R` (el clic al fondo del gatillo)
  además de su recorrido, y `OrbitalJugar.completarGatillos` se los agrega una sola vez a un mando ya configurado en
  `Config/GCPadNew.ini` (si después se le quita, se respeta). Dolphin ya tiene los mandos en memoria y el siguiente
  `SaveConfig` borraría el clic: después de escribirlo se vuelve a leer (`TVControllerMappingBridge.reloadGCPadConfig`,
  `Pad::LoadConfig()`), y la vez cuenta solo si había un mando físico y el archivo quedó con el clic. Prueba:
  `OrbitalGatillosTests`, con el archivo real y archivos temporales con y sin mando.
- **PVLookup fijo en 1.2.1** (`Project.swift`): la 1.2.2 viene armada con otro SQLite y la app no abría.
- **Sin logo al abrir**: `LaunchScreen.storyboard` es negra, para que entre el telón de Orbital y el de iCube no salga nada.

## Olympus (PS4: God of War III)

**Qué juego corre (14 dic 2026, 76f02dde6):** `Buzon.tomar` ya no lo anota; las cuatro apps de consola (DukeX, iCube,
Olympus y MeloNX) llaman `Buzon.jugando(<juego del pedido>)` donde de verdad arranca el juego del pedido y
`Buzon.jugando(nil)` al cerrarlo, para que Orbital abra la pausa de ese juego. Olympus y MeloNX se cambiaron en el parche
sin compilar (sus carpetas de trabajo no están); MeloNX, congelado, queda distinto de lo instalado hasta la próxima vez.
Sexta revisión: iCube también lo fija si el juego arranca después del tope (`arrancaTarde`), y MeloNX lo borra si
`ryujinx.start` falla.

Reconstruido el 4 dic 2026 (la carpeta de antes se perdió). `MohinShaikh5689/god-of-war-3-ios` en
`74c2a4b1abd0449b9b316290623d8413d361f419` (clon con `--depth 1` y submódulos), más `olympus.patch` (`git apply`). Luego:

1. `ios/Engines/OrbitalPartidas/copiar-a-motor.sh <olympus>/app/modules/gow3-core/ios/Orbital` (el podspec toma
   `Orbital/*.swift`; no hay que agregar nada a mano).
2. Las librerías nativas: `native/scripts/build-ios.sh` (FEX, gow3, MoltenVK, SDL3, FFmpeg →
   `app/modules/gow3-core/ios/lib/libgow3core_all.a`) y `native/scripts/build-rppairing-ios.sh` (necesita `rustup`;
   `libgow3_rppairing.a`, que el podspec también pide).
3. `cd app && npm ci && npx expo prebuild -p ios --clean && cd ios && pod install`. `app/ios` se regenera entero: nada
   nuestro vive ahí (código en el módulo, entitlements y esquemas en `app.json`, arranque con un `appDelegateSubscriber`).
4. Compilar:

   ```bash
   cd app/ios && xcodebuild -workspace gow3ios.xcworkspace -scheme gow3ios -configuration Release -sdk iphoneos \
     -destination generic/platform=iOS -derivedDataPath /var/tmp/dd-olympus -allowProvisioningUpdates \
     DEVELOPMENT_TEAM=B7KRCF776Z CODE_SIGN_STYLE=Automatic build
   ```

Qué cambia el parche:

- **Identidad** (`app/app.json`): `mx.iracheta.orbital.olympus`; esquemas `mx.iracheta.orbital.olympus` y `orbital-olympus`;
  grupo `group.mx.iracheta.orbital.juegos`; llavero con el de Olympus primero (el emparejamiento del JIT se queda ahí) y
  `B7KRCF776Z.mx.iracheta.orbital.partidas` después.
- **Sin actualizaciones por internet** (`updates.enabled: false`): el original baja su JavaScript del servidor de su autor
  (expo-updates); en nuestra firma eso dejaría a un tercero cambiar el lanzador de una app que lee el llavero compartido.
  Tras `expo prebuild`, revisar que `Expo.plist` diga `EXUpdatesEnabled` = false.
- **Partidas**: `OrbitalPartidas.start` con `god-of-war-3` = `Documents/gow3/user/savedata/1/CUSA01623`. El cargador
  escribe siempre en `Documents/gow3/user`, también con el juego en la carpeta compartida, así que la partida es la misma.
  Olympus es una app de un solo juego: el lugar es el suyo.
- **Juegos que bajó Orbital** (`Gow3CoreModule.swift`): `dataRoot` (`Documents/gow3`: partidas, bitácora, `env.txt`…) va
  aparte de `gameRoot` (`Documents/gow3` si el juego está completo ahí; si no, `Juegos/olympus/gow3` del grupo). En la
  carpeta compartida no se escribe nada, ni la marca de respaldo. El lanzador dice «Orbital › olympus › gow3».
- **«Jugar» desde Orbital** (`Orbital/OrbitalOlympus.swift`, nuevo): `orbital-olympus://jugar` toma el pedido del buzón,
  pone el telón de Orbital (TR-A), trae la partida (hasta 5 s), consigue el JIT como «Enable JIT» (el ayudante propio si
  está emparejado, si no StikDebug) y arranca como «Play». El telón se va con el primer cuadro del juego
  (`Gow3GameLayer.nextDrawable`). Si el JIT no se consigue, se queda en el lanzador con el motivo y anota «sin rápido»
  (`MotorInfo`); con el juego ya corriendo, solo lo vuelve a enseñar.
- **«Volver a Orbital»** (`App.tsx`, primero en el lanzador, que es la pausa de Olympus: dos dedos, dos toques): con el
  juego corriendo pide confirmar, toma la foto, abre Orbital y Olympus se cierra sola (`exit(0)`) 1.5 s después de quedar
  en segundo plano, tras juntar la partida (espera su estado en el llavero, hasta 20 s). El cargador no se puede detener y
  no hay «guardar» del emulador: vale lo que el juego guardó en sus puntos de guardado. Si Orbital no abre, no se cierra.
  «Running» pasa a ser «Resume» (vuelve a la misma vista del juego, que se guarda en `Gow3GameViewController.juego`).
- **La foto de dónde te quedaste**: `gow3_request_screenshot()` (nuevo en `native/runtime/gpu/shim/gow3gpu.cpp`, un nombre
  de C en vez del símbolo de C++) pide la captura de F12; se espera el PNG en `Library/Caches/gow3/screenshots` hasta 2 s,
  va a `Fotos/god-of-war-3.jpg` y se borra. Si no llega, la de la vista (descartada si es negra). Se toma al volver a
  Orbital, al esconder el juego y al dejar de estar activa con el juego en pantalla. Se ve un momento «Screenshot saved».
- **Al abrir** dice su versión, su vencimiento y lo que sabe hacer (`MotorInfo.anunciar`), y `onGameState` avisa al
  lanzador cuando el juego arranca, se enseña o se esconde, o cambia el pedido de Orbital.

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
