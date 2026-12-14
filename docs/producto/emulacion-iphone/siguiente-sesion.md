# Juegos en el iPhone: dónde vamos y qué sigue (traspaso del 30 nov 2026, al día el 7 dic)

Lee esto primero. Luego `nativo-2026-11-27.md` (por qué así), `partidas-mecanismo.md` (cómo viajan las partidas) y
`dia-de-prueba-2026-11-28.md` (cómo se armó y se instaló cada app de consola en su iPhone).

## La meta de Fernando

Jugar en su iPhone (hoy un 17 Pro Max, después el Duo) las consolas de la TV, **corriendo en el iPhone, sin transmitir**.
Por etapas (K1-A, 27 nov): 1) una app por consola y se entra solo por Orbital; 2) «Orbital Juegos», una sola app con todo;
3) quizá todo dentro de Orbital. Cada paso integra más: él no quiere sentir que son apps distintas.

Solo en **Orbital Ultra** (la suya). Nunca en la versión de la App Store; iPad y Mac nunca son Ultra.

## Pendiente: nxnative con las partidas de hoy (14 dic 2026, quinta revisión de consolas)

`nxnative.patch` (MK8, Luigi's Mansion 3, Mario Party) trae su propia copia vieja de OrbitalPartidas
(`dm/ios/Sources/OrbitalPartidas.swift`, `OrbitalPartida.swift`, `OrbitalStoredZip.swift`). Ahí el tiempo de segundo plano
se sigue pidiendo dentro de un `Task` al salir (`start`: el aviso de `didEnterBackground` lanza `Task { await alSalir() }`,
y `alSalir` llama `beginBackgroundTask` sin manejador de vencimiento): si iOS vence el tiempo a media salida, la app se
cierra o la partida no sube. El paquete (`ios/Engines/OrbitalPartidas`, 51ec3074f) ya lo pide dentro del aviso y suelta
al vencer. Qué hacer: que nxnative use el paquete (`copiar-a-motor.sh` a `dm/ios/Sources/OrbitalPartidas/` y `project.yml`
que tome la carpeta; `OrbitalPartidasPuente` con `OrbitalPartidas.start([...], juntarAlAbrir:, escucharSalida:)`), quitar
las tres copias del parche y compilar un juego. No se hizo: armar nxnative necesita `prod.keys` y el juego (NSP) de
cada app, y sin compilar no se sube. Avisado al coordinador.

## Lo que ya está (en `main`)

- **La pestaña Juegos** (`ios/App/Sources/Screens/Games/`): lee `/api/companion/games` de la TV con su arte.
  - Portada (2856d86c): arte ancho a sangre de los 3 últimos, «En tu iPhone» con su lista (`GamesPhoneView`), «Tus consolas» con
    foto (`Assets.xcassets/consoles`) y Favoritos. Canvas de lo decidido: https://claude.ai/artifact/4CmXdg18XK2TKsNCKoJmYe
  - Ficha (`GameDetailView`), telón e isla «Jugando» (`GameLaunchView`), «Seguir jugando» en Inicio (`HomeGamesSection`).
  - Qué juego abre qué app: `ios/OrbitalCore/Sources/OrbitalCore/GameEngines.swift` (`GameEngine`, `PhoneGame.known`,
    `matching(tvTitle:)`). Hoy son 5 juegos con app; los demás dicen «Por ahora se juega en la TV».
- **Partidas TV ↔ iPhone sin nadie** (`partidas-mecanismo.md`): `orbital/saves.py` + `orbital/api/saves.py` en la TV;
  paquete `ios/Engines/OrbitalPartidas` en cada app de consola; llavero compartido
  `B7KRCF776Z.mx.iracheta.orbital.partidas` (`EngineLink` → `TVLink`). **Un App Group no sirve** (el perfil automático de
  cada app no lo trae): todo lo compartido entre Orbital y las apps de consola va por ese llavero.
- **En su iPhone (28–30 nov)**: Delta (GBA), Mario Party Superstars (nxnative), Pikmin (iCube con StikDebug + LocalDevVPN),
  God of War III (Olympus, 51 GB), Black Ops II (XeniOS), Battlefront II (DukeX). Copiados a mano desde la Mac; el iPhone se
  llenó. Esperan espacio: Dante's Inferno (`/var/tmp/orbital-motores/juegos/dante.iso`).


## Pasada técnica de Juegos (10 dic 2026)

- **Arranque**: el telón dura 1.4 s desde «Jugar» con la carga incluida (`GameLaunchView.curtainRest`); antes ~3 s.
- **Pausa sola**: Centro de control, llamada, corte de audio o mando que se apaga (`GameInsideView`).
- **Mandos** (`GamePads`): un solo criterio de «mando», número de jugador por orden, vibración al pausar/seguir/guardar,
  `light(_:)` para la luz del DualSense (sin usar todavía).
- **VPN propia**: se instala en «Modo rápido» (nunca en el telón), espera por `NEVPNStatusDidChange`, no choca al volver a
  jugar, detecta Tailscale (`RapidModeProbe.otherVPNUp`). Un reintento automático si falla por VPN, tiempo o imagen.
- **Imagen de desarrollador sin StikDebug**: el motor `OrbitalJIT 4` la monta tras un reinicio (cryptex, iOS ≥ 26.4,
  `Dispositivo.asegurarImagen`); Orbital baja los 5 archivos a `Application Support/DDI` (`DeveloperImage`). Motor armado con
  `ios/scripts/motor-jit.sh` (StikDebug otra vez en `/var/tmp/orbital-motores/stikdebug`, 63713ea). **Sin probar en el
  iPhone**: reiniciarlo, jugar DukeX y leer `modo-rapido.log` (debe decir «imagen» y luego «suelta»).
- `/var/tmp/orbital-motores` y `dd-icube` se borraron (con OK de Fer, disco lleno): iCube, Olympus, DukeX y MeloNX hay que
  volver a clonarlos con sus `parches/` para recompilarlos.

## Una sola experiencia: UP-A, VE-A, VPN propia y pulido (7 dic 2026)

- **UP-A**: todo juego se abre con `GameSession.shared.play(_:inside:)` (`Screens/Games/GameSession.swift`), montado una vez en
  `RootView` con `.gameSessionHost()`: telón, guía de la primera vez, «se cerró» y regreso viven ahí. Prueba
  `testAGameOpensOnlyThroughGameSession`.
- **VE-A**: al salir sin archivo de partida se dice «Este juego no ha guardado; hazlo desde su menú» (`Save.nothingSaved`).
- **VPN dentro de Orbital** (extensión `OrbitalVPN`, solo Ultra en iPhone): reemplaza LocalDevVPN. Plan en
  `vpn-dentro-de-orbital.md`. **Sin probar en el iPhone.**
- **Pulido**: la ficha solo dice «Modo rápido: …» cuando falta algo; con el modo rápido de Orbital listo ya no se pide StikDebug;
  «Revisar el modo rápido» abre la sección ahí mismo; los textos ya no mandan a StikDebug ni a LocalDevVPN (regla y prueba
  `testGamesTextDoesNotSendYouToOtherApps`). Iconos de OneDrive con `externaldrive.*`.
- **DL-2**: dentro de Orbital también se elige partida antes de jugar si la TV y el iPhone avanzaron por separado
  (`GameSaves.insideOrbital`; OrbitalPartidas cumple la elección al abrir).
- **PS4**: `olympus.patch` con JT-3, compilada en `/var/tmp/dd-olympus/…/gow3ios.app`, **sin instalar**; falta prender
  `rapidBundleID: "mx.iracheta.orbital.olympus"` tras probarla. **Xbox 360 no se puede** (XeniOS es solo un .ipa).
- Falta con el iPhone: probar la VPN propia, el modo rápido de PS4 y la elección de partida dentro de Orbital.

## Consolas dentro de Orbital: GC-B, SD-A, PX-A (Fernando, 4 dic 2026)

Canvas: https://claude.ai/artifact/HFzoRFwCCVrYnJ2L1cGdZX. Fer eligió las tres recomendaciones («vamos con tus sugerencias»):

- **GC-B**: primero una prueba chica (3 a 5 días) de que Orbital se da el modo rápido a sí misma, con una extensión que
  hace de depurador (patrón de Henge, ver `jit-dentro-de-orbital.md`, primera prueba). Mientras, GameCube y Xbox siguen
  en sus apps. Si sale, se abre GC-C (el núcleo de iCube dentro de Orbital, 2 a 4 semanas).
- **SD-A**: emparejar con un PIN desde Orbital (iOS 27, Ajustes › Privacidad › Modo desarrollador, como `JITPairing.swift`
  de Henge) y quitar StikDebug; StikDebug se queda guardado de respaldo por si una actualización rompe el PIN. Va junto
  con GC-B.
- **PX-A**: PS4 (Olympus) se rearma cuando haya espacio en la Mac (ver «Olympus, sin carpeta»); Xbox 360 sigue con
  StikDebug.

**Lo que falta (4 dic, tarde; Fer fuera, iPhone bloqueado):**

1. Hecho (4 dic, noche): iCube y DukeX instaladas con el control acostado nuevo (cada botón en su franja, nada encima del
   juego; `revisarAcostado` en piel-transparente.swift). Falta que Fer lo vea en Battlefront y Pikmin.
2. Armar e instalar «Prueba JIT»: `ios/scripts/prueba-jit-propio.sh 00008160-001A0D5626C0000A` (~1 min). Fer: VPN local
   prendida, «Emparejar con PIN» (Ajustes › Privacidad y seguridad › Modo desarrollador › «Orbital», PIN de la
   notificación) y luego «Probar modo rápido». Leer con `… --leer`. **Hecho y SALIÓ BIEN (4 dic, noche)**: emparejada
   con PIN sin StikDebug y modo rápido propio en 1.7 s (resultado en `jit-dentro-de-orbital.md`). iCube, Olympus y
   Orbital 3164 instaladas esa noche.
3. **Olympus (PX-A) rearmada** (4 dic, noche): base 74c2a4b1 + `parches/olympus.patch` (lo de Orbital otra vez: buzón,
   telón, «Volver a Orbital», partida, foto; sin actualizaciones por internet). Firmada, BUILD SUCCEEDED; sin probar en
   aparato. Instalar: `xcrun devicectl device install app --device 00008160-001A0D5626C0000A
   /var/tmp/dd-olympus/Build/Products/Release-iphoneos/gow3ios.app`. Sin la pausa de Orbital ni sus ajustes de juego
   (DukeX e iCube sí los traen).

## Controles de vidrio: CT-B (4 dic 2026)

Pedido de Fer: pulir los controles («liquid glass», áreas de toque; «el L y el R no me encantan») y que sean componentes
reutilizables. Hecho (46e3c0b9): `ios/Engines/OrbitalDeltaMotor/Piel/vidrio.swift` es el único dibujo de botón, cruz,
hombro, cápsula, palanca y «Orbital»; lo usan `hacer-piel.swift` (GBA, GB/GBC, DS) y `piel-transparente.swift` (Xbox,
GameCube). Cada botón trae su versión apretada; L/R son cápsulas compactas en las esquinas. Regla en `docs/ios-interfaz.md`
(lo que se ve de un control se puede tocar y se enciende al tocarlo), cuidada por `ControlDeVidrioTests`. En el iPhone de
Fer desde la 3149; DukeX e iCube recompiladas con la piel de vidrio y el telón TR-A (4 dic).

## Control y pantalla de carga: CT-A y TR-A (Fernando, 3 dic 2026)

Canvas: https://claude.ai/artifact/YDfzgb77Yt5ooVnAUe6J6S. Fer eligió lo minimalista: **CT-A**, los botones sueltos y
transparentes encima del juego, iguales en todas las consolas; y **TR-A**, la pantalla de carga de la TV en el iPhone («ve los
detalles que le pusimos en la tele para que se vea igual de sofisticado»).

- **TR-A, hecho en Orbital**: `Design/LaunchOrbit.swift` (la caja en órbita: estela que pinta la órbita, profundidad atrás y
  adelante, brillo del color del arte, flotar) y `LaunchSweep` (la barra que barre), con los tiempos de
  `launch-overlay.css` en `DS.Games.launch*`. El telón (`GameLaunchView.curtain`) pone fondo difuminado + nítido con velo,
  la fase en el color del arte, «Está tardando más de lo normal» a los 8 s y, al abrir, el fundido a negro con destello.
  El telón de las apps de consola (`TelonOrbital` en OrbitalPartidas/TelonDeJuego.swift) ya trae la misma órbita, la raya
  que barre y el color del arte (4 dic; medidas en `OrbitaOrbital`, `PausaOrbitalTests` las compara con `DS.Games.launch*`).
  Copiado a DukeX e iCube con `copiar-a-motor.sh`; **falta compilarlas e instalarlas** (hecho sin comprobar en las apps:
  visto en una app de prueba del simulador).
- **CT-A en GBA, GB/GBC y DS (4 dic)**: `hacer-piel.swift` dibuja los botones de vidrio de las apps de consola; parado, sobre
  negro con el hueco de cada pantalla; acostado, sin fondo, encima del juego de alto completo. Comprobado en el simulador
  (vertical con toques; acostado, el dibujo de la piel, porque la pantalla del juego no gira en el simulador). Arreglado de
  paso: con un motor nuevo, «Jugar» cerraba Orbital (`ponerBotones` tocaba los controles antes de cargar la vista;
  `EngineEditionTests.testButtonsWaitForTheGameView`). Ojo: en el simulador los botones solo salen con `-demo-skin`.
- **CT-A en las apps de consola, por hacer**: GBA y DS dentro de Orbital ya usan los botones transparentes. Falta llevar ese
  mismo dibujo a DukeX (piel Manic, hoy escondida con `ajustes.botones`) e iCube, con parche, y que con un control
  conectado se escondan y el juego crezca a toda la pantalla.

## Olympus, sin carpeta (3 dic 2026)

(Resuelto el 4 dic en la noche: ver «Lo que falta», punto 3.) `/var/tmp/orbital-motores/olympus` ya no existía y lo de Orbital en Olympus (buzón, «Volver a Orbital», partida, foto)
nunca quedó como parche en `parches/`: se perdió. Para rearmarla hay que clonarla de nuevo y rehacerlo con las notas de
`olympus-fase6.md` (carpeta de notas de la sesión de juegos), y esta vez guardar `olympus.patch`. Necesita espacio en la
Mac (quedaban 14 GB). God of War III sigue en el iPhone con la Olympus que ya tiene.

## DL-A: GB, GBC, GBA y DS dentro de Orbital (2 dic 2026)

Decisiones de Fer: DL-A, TP-A, LIC-A (sin preocuparse por licencias), GX-A (GameCube y Xbox siguen en su app).
Cómo se arma y se prueba: `ios/Engines/OrbitalDeltaMotor/README.md`.

- **Hecho y comprobado con toques** (simulador iPhone 17 Pro, iOS 27, ROM homebrew propio que guarda en SRAM): el motor
  se arma con `ios/scripts/motor-delta.sh` (40 MB) y entra solo en Ultra. «Jugar» en un juego de GBA ya bajado lo abre
  dentro con la piel estándar; A de la piel llega al juego; MENU abre la pausa de Orbital (Seguir, Acelerar ×3, Guardar
  y salir). Al salir se escribe el `.sav` junto al juego (byte 0x42 comprobado), la ficha muestra la foto de la partida y
  el aviso de envío a la TV («se manda al llegar a casa» sin TV); al volver a abrir, el juego arranca con su partida. «Abrir
  en Delta» queda en el menú «…» como salida a la app.
- **DL-3, comprobado con toques** (mismo simulador): en la pausa, «Guardar este momento» deja un guardado rápido con su
  foto en `estados/` junto al juego (no va a la TV: su emulador no lo abre); se quedan los últimos 3 (el cuarto borra el
  más viejo, comprobado en disco); «Volver a este momento» lo carga y sigue el juego. Acostado, la pausa se desliza y
  llega a «Guardar y salir». Al salir, la ficha pone la foto nueva al instante (antes solo al volver de otra app).
- **Arreglado**: girar el iPhone a media partida cerraba Orbital (OpenGL de DeltaCore al cambiar de tamaño). El motor
  ahora dibuja con Metal, como «Metal Renderer» de Delta; girado de ida y vuelta sin cierre.
- **Hecho sin comprobar**: partida que llega a la TV de verdad (OrbitalPartidas, mismo camino que las apps), mando
  Bluetooth (esconde la piel; en el simulador se forzó con `-demo-skin`), audio de vuelta al reproductor, SE y Duo,
  iPhone de verdad, que «Volver a este momento» regrese a un punto distinto (el ROM de prueba siempre se ve igual).
- **DL-4 trucos, comprobado con toques** (2 dic, simulador iPhone 17 Pro iOS 27, ROMs homebrew propios en
  `/var/tmp/motor-delta-work/rom-{trucos,gb,ds}`): fila «Trucos» en la pausa («Ninguno prendido», «Uno prendido», «N
  prendidos»). GBA con Code Breaker, GB con GameShark y DS con Action Replay cambian la pantalla del juego; apagar lo
  deshace; borrar con deslizar; escribir a mano acomoda el código solo (con o sin espacios). Se guardan en `trucos.json`
  junto al ROM (no van a la TV) y se prenden solos al abrir. DS: «Elegir del catálogo» busca por el SHA-1 del ROM en
  CheatBase (`trucos-ds.lzfse` dentro del motor, 3 MB; se abre a 23 MB en Caches); comprobado con un renglón de prueba.
  Ojo: Gambatte (GB/GBC) y melonDS (DS) aplican los trucos en el VBlank; un juego sin esa interrupción no los ve.
- **DL-5 pieles, comprobado con toques**: fila «Piel» en la pausa con el nombre de la elegida; la lista trae «Estándar» y
  las importadas, con «Quitar» al deslizar; la elegida se pone al cerrar la hoja (piel de prueba con su capa de depuración
  visible) y se recuerda por consola (GB y GBC comparten). **Sin comprobar**: el selector de Archivos (en el simulador
  adelgazado no abre carpetas; la piel se puso a mano en `Pieles/gba`), el aviso «Esta piel es de otra consola», acostado
  (la pantalla del juego no gira en el simulador) y las posturas del Duo; el motor cae a la estándar si la piel no trae
  acomodo para la pantalla de ahora.
- **DL-6, en parte**: arreglado que GB y GBC (viven en la carpeta «gba» de Orbital) no se abrían dentro: se busca también
  `.gb`/`.gbc` y la consola sale de la extensión (`InsideGame.console(of:)`, prueba `gameBoyInsideGameBoyAdvance`). GB
  con piel de GBC y DS con sus dos pantallas, comprobados con toques. **No hecho**: texto del micrófono del DS en
  `project.yml` (archivo compartido), BIOS (usa la interna de melonDS), `.dsv` con la TV.
- **Pulido de la pausa y piel de Orbital (2 dic, noche; pedido de Fer al probar)**:
  - Piel propia «Orbital» para GBA, GB/GBC y DS (vertical, horizontal y las posturas del Duo), y es la estándar. La arma
    `ios/Engines/OrbitalDeltaMotor/Piel/hacer-piel.swift` desde la estándar de cada núcleo (mismos lugares de toque) dentro
    de `motor-delta.sh`. El puntito de menú de Delta (17 pt en una esquina, por eso no se encontraba cómo salir) ahora es
    la marca «◉ Orbital», grande, y abre la pausa.
  - Pausa: botón ✕ arriba (cierra y sigue; tocar fuera también) y «Volver a Orbital» en lugar de «Guardar y salir». La
    maqueta del juego de muestra quedó igual.
  - Pausa rápida: al volver a Orbital o mandar la app a segundo plano se guarda el instante (`estados/continuar.state`,
    marcado con la fecha de la partida); al abrir otra vez el juego sigue ahí. Si la TV trajo una partida más nueva, manda
    la partida (`InsideStates.resumes`). Al volver de segundo plano, la pausa espera a que sigas.
- **PM1 y PM5 (2 dic, noche; Fer eligió PM1 y PM5, no PM2 ni PM4)**:
  - PM1: fila «Sonido» en la pausa (`games.inside.sound`); apaga solo el sonido del juego quitando el `audioRenderer`
    del puente del núcleo (`ponerSonido`, opcional en el contrato). Se recuerda al abrir otro juego.
  - PM5: mantener «Orbital» 0.35 s acelera a la velocidad máxima mientras se sostiene; soltar regresa y no abre la
    pausa; un toque corto sí la abre. La primera vez sale el aviso «Mantén «Orbital» para ir más rápido» (4 s).
  - Pulido de la pausa y colección de momentos (PM3): propuesta en `pausa-pulida/propuesta.html` (PX, MO, HB;
    recomendado PX-B · MO-B · HB-B). **No se construye hasta que Fer elija.**
- **Partidas por consola en el iPhone (2 dic, noche; Kirby bajó sin su partida)**: `LibraryGame.partida` lee la de cada
  renglón de `/api/companion/games` y `PhoneGame.forTV(…, partida:)` la usa (manda sobre la tabla, Esmeralda incluida;
  sin ella, como antes). El juego dentro ya traía antes de abrir (`antesDeJugar`) y mandaba al salir (`alSalir`) con ese
  id. Los dos .sav de Kirby en la TV (KB-A/KB-B) los decide Fer: no se tocan.
- **Duo abierto sin franjas negras (7 dic, rama `claude/duo-delta-pantalla`; como iCube/DukeX)**: la estándar de GBA y
  GB/GBC no trae acomodo para la pantalla grande del Duo y caía a la de iPhone (franja al centro, negro a los lados).
  `hacer-piel.swift` ahora arma el `inner`: parado, juego y control a todo el ancho (GBA 669×446); acostado, el juego casi
  a todo el alto (GBA 879×585, GBC 651×585) con los botones en las orillas y «Orbital» en la franja de arriba. En el DS,
  que sí traía `inner`, la pantalla de arriba crece hasta casi todo el ancho (623×466). Además, al girar o cambiar de
  postura el motor vuelve a poner la piel (`acomodarPiel`): dentro de SwiftUI no llega `viewWillTransition` y se quedaba
  el dibujo de la postura anterior. Prueba: `tests/test_parches_pantalla.py`. `motor-delta.sh` acepta `MOTOR_TRABAJO` y
  `MOTOR_DD` para que dos sesiones lo armen a la vez.
  - **Comprobado con toques** (simulador «Orbital QA Duo», iOS 27.2, ROMs propios): GBA abierto parado y acostado; girar
    de ida y vuelta cambia la piel; A y B llegan al juego donde se dibujan; un toque a «Orbital» abre la pausa. DS abierto
    parado (pantalla de arriba a lo ancho) y acostado; «Orbital» abre la pausa; cerrado (piel de la pantalla de afuera) y
    medio abierto.
  - **Hecho sin comprobar**: GBC en el Duo (mismo camino que GBA); que los botones del DS lleguen al juego en el Duo (el
    ROM de prueba del DS no cambia con botones); el iPhone normal (17 Pro) tras el cambio de girar; iPhone de verdad.
  - **Visto de paso, no hecho**: en el Duo abierto acostado, la ficha del juego deja la tira «Jugando en la consola» y la
    barra de pestañas encima de «Jugar».
- **No hecho**: DL-7 (revisión por un agente que no escribió el código, guías). `ios/scripts/catalyst_proyecto.py`
  sigue roto (de antes).
- Motor: hay que volver a armarlo con `ios/scripts/motor-delta.sh` (trae el catálogo y los métodos nuevos, todos
  `optional`: un motor viejo no truena, solo no ofrece Trucos ni Piel).

## JT-B: Orbital enciende el modo rápido (2 dic 2026)

- **JT-0, medido** con `jit-rastro.log` de nuestro StikDebug en el Duo: MeloNX queda listo en **2.7 s con 7 pausas**
  (madrugada: 3.0 s y 7). DukeX tarda **~19 s con 642 pausas**; un intento se cortó a los 15 s al relanzarlo. DukeX espera
  20 s y arrancó el juego 5 s antes de que el modo rápido terminara: con Orbital lanzando ya preparado eso desaparece.
- **MeloNX de respaldo**: iOS lo mataba en segundo plano (`0xdead10cc`) por los candados de .NET a los juegos de la carpeta
  compartida; arreglado (5b7c9db4). Falta saber por qué Luigi's Mansion 3 no pasó de la lista esa vez (sin «startGame»).
- **JT-1 hecho** (c6d2af21): fila «Modo rápido» en Ajustes › Juegos (`RapidModeSection`, `RapidMode` en OrbitalCore,
  `-demo-rapid`). StikDebug deja el emparejamiento en el llavero compartido (cuenta `modo-rapido.emparejamiento`).
  Sin comprobar con toques todavía. Sigue JT-2: motor `OrbitalJIT` colgado de `InsideEngines.principal(of:)`.
- **MeloNX congelado** (Fer, 2 dic): el modo rápido sigue solo para **DukeX (Xbox)**; Switch va por apps nativas.
  **3 dic: MeloNX desinstalado del iPhone de Fer** (lo pidió él). Orbital ya no lo nombra ni lo abre (`SwitchPrepTests`).
- **3 dic, noche: modo rápido PRENDIDO para Xbox**, probado en el iPhone de Fer con su OK («pruébalo en el mío»):
  Battlefront II abrió desde Orbital sin StikDebug, 2 pedidos al depurador, ~5 s. Siguen: quitar StikDebug del todo (que la
  Mac genere el emparejamiento al instalar y se lo pase a Orbital), iCube con el modo rápido (ya trae el parche), y a la
  larga la VPN dentro de Orbital (sin LocalDevVPN).
  **GameCube también** (3 dic, noche): Pikmin abrió directo desde Orbital, sin StikDebug (iCube con su parche JT-3 instalada).
  Faltan PS4 (Olympus) y Xbox 360 (XeniOS): sus apps no leen `ORBITAL_JUGAR` todavía.
  **7 dic: Olympus ya trae JT-3 en `parches/olympus.patch`** (`OrbitalOlympus.swift`): con `ORBITAL_JUGAR=1` toma el pedido
  del buzón al arrancar, espera al depurador de Orbital como mucho 5 s y, si llegó, `activarJit` usa su ayudante sin abrir
  StikDebug; si no, lo dice en el telón y sigue con StikDebug. Firmada, BUILD SUCCEEDED (7 dic) en
  `/var/tmp/dd-olympus/Build/Products/Release-iphoneos/gow3ios.app`, sin instalar. Sin probar en el iPhone: `GameEngine.olympus` sigue sin
  `rapidBundleID` (RapidModeTests). Para prenderla: instalar la Olympus nueva, poner
  `rapidBundleID: "mx.iracheta.orbital.olympus"`, actualizar RapidModeTests y probar God of War III con Fer.
  **XeniOS no se puede**: es solo un .ipa de terceros (`/var/tmp/orbital-motores/xenios-out`), sin código que parchar; sigue
  con StikDebug hasta que haya fuentes.
- **JT-2 y JT-3 construidos, sin probar en el Duo** (2 dic, noche): motor `ios/Engines/OrbitalJIT` (README ahí) armado con
  `ios/scripts/motor-jit.sh` (35 MB, solo iPhone). Al tocar «Jugar» en un juego de Xbox, Orbital Ultra deja el pedido en el
  buzón, abre DukeX en pausa con `ORBITAL_JUGAR=1`, se le pega con `universal.js` y espera a que se suelte (~20 s, sostenido
  por una tarea de segundo plano). DukeX (parche JT-3 en `parches/dukex.patch`) ve la variable, no va a StikDebug y abre el
  juego del buzón. Sin VPN o sin emparejar: como antes, con StikDebug. La CI prueba el guion contra un depurador falso.
  **Falta**: instalar Orbital y DukeX con el parche en el Duo y probar Battlefront II con Fer (ventana suya). Riesgo a medir:
  si iOS suspende a Orbital antes de los ~20 s; si pasa, la salida es una tarea continua (`BGContinuedProcessingTask`).
  Después JT-4 (estados del telón, `-demo-jit ok|sin-vpn|tiempo` ya existe) y JT-5.
- **3 dic: la 3004 colgó el iPhone de Fer** al abrir Battlefront II con el modo rápido: el motor abrió DukeX en pausa, iOS
  suspendió a Orbital (el depurador) y DukeX quedó al frente en negro, sin dejar ni reiniciar. Regla nueva en
  `docs/ios-interfaz.md`: **un juego nunca deja la pantalla negra esperando**. Lo que quedó:
  - Modo rápido de Orbital **apagado** (DukeX sin `rapidBundleID`; `RapidModeTests` exige que ninguna app lo tenga).
    «Jugar» va por StikDebug como antes.
  - Motor 2: abre en marcha, nunca en pausa; `Vigilante` (5 s con la app detenida sin respuesta del depurador → la cierra
    desde su propio túnel); si no la suelta bien, la cierra. Orbital no usa un motor sin vigilante, no lo espera más de 90 s
    y, si falla, dice «No se pudo activar el modo rápido; abriendo como antes», vuelve a dejar el pedido y abre por
    StikDebug.
  - DukeX (parche): abierta por Orbital espera al depurador 5 s como mucho; si no llegó, avisa y sigue con StikDebug.
  - Pruebas: `VigilanteTests` (CI) y `RapidFallbackUITests` (simulador, fuerza vigilante/sin-vpn/tiempo).
  - **Sin probar en un iPhone**: el simulador no tiene depurador ni StikDebug. Para prenderlo hace falta un iPhone de prueba
    (nunca el de Fer): forzar que el depurador no llegue y ver que DukeX se cierra o sigue sola. Lo que queda a medir allá: si
    iOS deja de correr a Orbital con la app detenida, el vigilante tampoco corre; lo que la suelta entonces es que el iPhone
    corta la sesión al faltar el latido. Si eso no basta, el depurador tiene que vivir en StikDebug (que no se suspende).

## Mapa por consola y plan (30 nov, noche)

Canvas `mapa-consolas.html` (https://claude.ai/artifact/69Sqy4zr8KiFzJ4GG1vu5T), revisado por dos agentes (UX y técnica).
Fer decidió (30 nov): JM2-A, JM3-A, JM4-A, JM5-A; JM1 espera (se le explicó otra vez). Switch: lo que convierte nxnative va como app; lo demás con MeloNX (motor ya armado en `/var/tmp/orbital-motores/melonx`). Fer busca esa tarde las actualizaciones de Mario Kart 8 y Luigi's Mansion 3. Hallazgos de la revisión que hay que
arreglar en el código: `GameEngines.swift` dice que Delta es cerrada, pero la del iPhone es nuestro fork
(`mx.iracheta.orbital.portatiles`); MeloNX también necesita su copia en `juegos-iphone/`; la huella usa la fecha y una copia
o un antivirus la cambian (usar quickXorHash o hash por trozos antes de OneDrive); `MAX_FILES` recorta sin avisar; la
revisión de espacio no cuenta el doble de «Abrir con»; OneDrive pide `Files.ReadWrite.AppFolder` y subidas reanudables.

## Plan de integración (`plan-integracion.html`, IN1–IN5 = A): dónde va

**Hecho (30 nov, fases 1 y 3, sin el iPhone):**
- **Por consola, no por juego**: `orbital/phone_games.py` `CONSOLES` (sistema → app + extensiones), espejo de
  `GameEngine.consoles` (`tests/test_phone_games.py` y `GameEnginesTests` fallan si no dicen lo mismo). Todo GBA va a Delta,
  GameCube a iCube, Xbox a DukeX, Xbox 360 a XeniOS, Switch a MeloNX. Los de `PHONE_GAMES` / `PhoneGame.known` mandan
  primero. Un juego que llega por consola tiene id `tv-<id de la TV>` (`PhoneGame.forTV`).
- **Huella**: sha256 de cada archivo, una vez, guardado en `<carpeta de config>/huellas-juegos.json` (se reusa si no
  cambian tamaño ni fecha; si solo cambia la fecha, se recalcula y la versión es la misma). Hasta 256 MB se calcula en la
  petición; lo grande en un hilo y mientras `/files` contesta 202 «preparando» (el iPhone reintenta cada 5 s, hasta 20 min).
- **Demasiados archivos** (`MAX_FILES` = 20 000): 409 con código; la TV lo dice en «Juegos en tu iPhone».
- **iPhone**: `JuegoBajada` revisa `X-Game-Version` («cambió») y el tamaño de cada archivo («incompleto»), reusa los archivos
  con el mismo sha si cambió la versión, y revisa espacio contando la copia doble de «Abrir con…» (`copias`).
- **Abrir directo**: `dukex://launch?titleid=` (Title ID del XBE), `melonx://game?id=` (Title ID del nombre `[01…]`) o
  `?name=`, `dolphinios://play?id=` (id del disco). StikDebug por `needsJIT` de cada app y sus dos esquemas (`stikdebug`,
  legado `stikjit`).
- **Mario Party Superstars** (nxnative) ya no se ofrece para bajar: «Se instala desde la Mac» (`GameEngine.fromMac`).
- **Fase 3**: cada problema con mensaje, botón y regreso: sin red, TV apagada, cambió, incompleto, sin espacio, preparando,
  demasiados, desde la Mac, falta StikDebug. Regla y prueba: `testEveryStopHasANamedProblem` (sistema-de-diseno.md,
  «Un problema siempre trae su arreglo»). UI tests `GameProblemsUITests` con `-demo-game-issue` y `-demo-game-tvproblem`.
- Contrato: `tests/fixtures/contract/companion_game_files.json` (ya está; `ContractFixturesTests` lo lee).

**Hecho (30 nov, noche, fase 8 · OneDrive; probado solo con un OneDrive de mentira):**
- **TV** (`orbital/game_cloud.py`, estado en `<config>/nube-juegos.json`): con el permiso `Files.ReadWrite.AppFolder`
  (`OneDrive.WRITE_SCOPE`, se pide con «Guardar copias en tu OneDrive» en Juegos en tu iPhone) **todo juego listo sube
  solo** (JM1-A, `GameCloud._enroll`); «Quitar de tu OneDrive» lo saca y lo anota en `skip` (no vuelve solo hasta «Llevar
  conmigo»). Sube a `approot:/juegos/<slug>-<sha1[:6]>/`, lo chico de una vez y lo grande por partes de 10 MiB con la sesión
  guardada (un reinicio sigue donde iba); solo lo que cambió de sha256; borra lo que salió del juego. Revisión semanal
  (se apaga en el menú). Cada problema se avisa una vez (`PROBLEMS`); sin red reintenta en 5 min.
- **Puerto del iPhone**: `/api/companion/games` trae `cloud` por juego; `/files` trae `cloud` y el id de OneDrive de cada
  archivo cuando el juego está completo en esa versión; `POST /api/companion/games/carry` y
  `GET /api/companion/games/cloud-url?id&path` (enlace temporal de Microsoft, ~1 h).
- **iPhone**: ⋯ de la ficha «Llevar conmigo» / «Dejar de llevar» (con confirmación) y la línea «Fuera de casa» (En tu
  OneDrive · Subiendo N % · La TV lo prepara · el problema). `JuegoBajada`: con la TV apagada baja de OneDrive con la lista
  guardada (`guardarLista`, la guarda `GameDownloads.rememberCloudLists` al abrir Juegos con la TV prendida), cambia la
  dirección de los datos de reanudar (`cambiarEnlace`, lee las dos formas de archivo de iOS) y renueva un enlace caducado
  hasta 3 veces; sin forma de llegar dice «No llego a tu OneDrive» con «Reintentar». **Con la TV prendida manda la TV**
  (`prefiereNube` en falso hasta que la fase 4 sepa si estás en casa). El catálogo guarda los que llevas
  (`OrbitalJuegos.llevarConmigo`) para verlos con la TV apagada.
- Pruebas: `tests/test_game_cloud.py` (11, OneDrive falso), `JuegoBajadaNubeTests` (7), menú de la TV en
  `phone-games-menu.test.mjs`. Toques en el 17 Pro iOS 27: llevar, dejar de llevar, la línea y «Reintentar» (demo
  `-demo-game mp -demo-game-cloud subiendo|listo|problema -demo-game-issue "sin nube"`).
- Revisión independiente (10 hallazgos) arreglada: reintentar ya no cambia el orden ni se salta archivos; lo que baja de
  OneDrive se compara con su sha256 (si no, «cambió»); la llave de la TV nunca va a Microsoft en los datos de reanudar; la
  sesión de OneDrive del iPhone solo se usa si la TV no contesta (no si dice que no); quitar y volver a marcar a media subida
  no deja un «listo» vacío; las listas no esperan al hilo que sube; el hilo no se muere en silencio; un archivo que OneDrive
  rechaza marca solo ese juego; las listas guardadas se podan; el iPhone no ofrece «Llevar conmigo» sin el permiso de la TV
  (`cloud_ok`). **No hecho**: si la TV deja de contestar a media bajada, se pasa a OneDrive al tocar «Reintentar», no sola.
- **Falta**: Fer da el permiso en la TV (una vez) y conecta OneDrive en el iPhone para bajar con la TV apagada; la prueba
  real con su cuenta (él, no yo); con la TV apagada y la app recién abierta, la lista solo existe si antes se abrió Juegos
  con la TV prendida; Delta/XeniOS bajan de la nube igual, nuestras apps cuando llegue la fase 4.

**Hecho (30 nov, noche, pulido sin el iPhone; Canvas `pulido-juegos.html`):**
- **Bajada que no se atora** (`JuegoBajada`): si la TV deja de contestar a media bajada (`laTVDejoDeContestar`) y todo el
  juego está en OneDrive, sigue sola de ahí (`respaldo`); primero deja «sin red» por si iOS duerme la app. En el archivo
  siguiente vuelve a probar la TV (un corte de wifi en casa no manda el resto por internet). Si la nube tampoco llega: «sin
  red» y regresa a la TV. Pruebas: `testWhenTheTVStopsMidway…`, `testAfterAHiccup…`, `testWithoutInternet…`.
- **Listas guardadas al abrir Orbital** (`GameDownloads.keepAwayFresh`, desde `RootView` al arrancar y al volver; cada
  30 min si salió bien, 5 si no; nunca dos a la vez). Solo se poda lo que la TV dice que ya no llevas, y nada si la TV no
  puede revisar su OneDrive (`cloud_ok`).
- **Fase 7, actualizaciones de Switch** (`phone_games.switch_extras`): junto al juego por Title ID (actualización = base
  …800, la de mayor `[v…]`; extras = base + 0x1000 + n) o lo instalado en Ryujinx (`games/<id>/updates.json` y
  `dlc.json`, la portátil antes que AppData; «sin actualización» elegido allá se respeta). Viajan en `updates/` y `dlc/`.
  `identity.base_title_id` ya usa la misma regla de extras. **Encendida el 1 dic** (`SWITCH_EXTRAS = True`): MeloNX los
  instala (`ExtrasDeSwitch` en OrbitalPartidas: `updates.json` y `dlc.json` de MeloNX apuntan a la carpeta compartida con
  una ruta relativa a Documentos, sin copiar 5 GB; tu actualización elegida y lo que importaste tú mandan; lo de Orbital
  que ya no está sale). Un .nsp sin número en el nombre (LM3: `Luigi's Mansion 3.nsp`) lo lee de su boleto
  (`<rights id>.tik`) en la tabla PFS0, sin llaves (`switch_title_id`); también sirve para abrir directo en MeloNX.
  Encenderla cambia una vez la huella de MK8 y LM3: el iPhone los ve «cambió» y los baja otra vez con su actualización.
- **Datos de la TV**: géneros de juegos en español (`emulators.GENRES_ES`, prueba contra `format.js`) y estudio corto
  (`short_developer`). Battlefront II (Atari 1983) y la descripción de Pikmin se revisan en la Lenovo con los datos reales.
- **UX** (revisión independiente, 15 hallazgos): quitar y cancelar preguntan (regla en `testFinishedIsRemovedNotCancelled`);
  la copia en OneDrive con las mismas palabras en las dos (vocabulario.json); «No se pudo subir» y «La TV no responde» con
  «Reintentar»; «Llevar conmigo» que falla lo dice; sin permiso de avisos no promete avisar
  (`testNoPromiseToNotifyWithoutPermission`); fila de partidas de 44 pt; VoiceOver dice dónde está cada juego; el telón
  con su «Reintentar» blanco y animado. Fer decidió (30 nov, «Vamos con tus sugerencias»): **PJ1-A** «Partidas» solo
  en la demo hasta la fase 6 (`GameSavesView.ready`); **PJ2-A** Ajustes de juegos deja Mando y Espacio
  (`GamesSettingsView.showsUnfinished`); **PJ3-B** «Guardar copia en tu OneDrive» / «Quitar de tu OneDrive» en las dos apps
  (vocabulario.json evita «Llevar conmigo»); **PJ4-A** el destacado ofrece «Bajar de la TV · N GB» (si no cabe, abre la ficha).
- **Segunda revisión independiente (5 hallazgos, arreglados):** fuera de casa, volver a la TV en cada archivo esperaba hasta
  1 min por archivo → ahora se le pregunta antes con 3 s (`JuegoBajada.tvContesta`, `testAwayFromHome…`); «Quitar de tu
  OneDrive» olvida ya lo guardado en el iPhone (`forgetAway`, `olvidarLista`) y «Guardar copia» revisa pronto
  (`keepSoon`, cada 5 min mientras algo sube); «Reintentar» de un problema de subida vuelve a «En fila» (prueba en
  `test_game_cloud.py`); deslizar «Quitar» solo en lo que Orbital bajó (`GamesCatalog.removable`, la misma que la ficha);
  **la actualización y los extras de Switch quedan apagados** (`phone_games.SWITCH_EXTRAS = False`) hasta que MeloNX los
  instale: si no, cambiaría la huella de cada juego de Switch y la fila prometería algo que el iPhone no usa.
- **Ningún nombre dos veces**: sin arte, el destacado y el encabezado de la ficha ya no escriben el nombre debajo del
  título (`PosterStandIn(named:)`, regla `testBleedStandInIsUnnamed`). Las preguntas de quitar y cancelar salen pegadas a su
  botón (iOS 27 esconde la opción de «no» en una burbuja: se cierra tocando fuera). La bajada de la demo dura 10 s.
- Toques en el 17 Pro iOS 27: `GameProblemsUITests` 6/6, la pregunta de cancelar, el destacado sin nombre repetido.
  **Sin comprobar con toques:** «Bajar de la TV» del destacado (la demo no tiene un juego de la TV en el destacado).

**Hecho (1 dic, de madrugada · prueba 0 y fases 4, 2 y 5 con iCube de piloto):**
- **Prueba 0.** (1) Carpeta compartida: **sí**. Con la cuenta de paga, la firma automática le da a cualquier app del
  equipo el grupo `group.mx.iracheta.orbital.juegos` sin pedirlo a mano (app de prueba con el id de iCube: el perfil lo
  trae). Lo de «un App Group no sirve» era de la cuenta gratuita. (2) Velocidad: el internet de casa da ~91 Mbps de bajada y
  ~96 de subida (`networkQuality`), así que por Funnel 1 GB tarda ≥1.5 min y God of War III (51 GB) ≥75 min. **No hay
  camino por la red de casa todavía**: la TV escucha solo en 127.0.0.1 (el iPhone siempre entra por Funnel, aun en casa) y
  la Lenovo no contesta ping ni puertos en la red local (firewall). No se midió 1 GB de verdad por Funnel: hace falta la
  llave de un aparato y no la saqué del llavero.
- **Fase 4 (IN5-A).** Orbital baja todo con `JuegoBajada` a la carpeta compartida (`CarpetaCompartida`), cada juego en la
  de su app (`Juegos/<motor>/<juego>`, `Pedido.motor`, `JuegoBajada.raiz`); «Quitar» borra esa carpeta (y la de antes).
  Ya no hay `orbital-bajar` ni `enginesThatDownload`: `PhoneGame.enginesReadingShared` (hoy `icube`) dice qué apps
  nuestras ya leen la carpeta; las demás nuestras siguen sin «Bajar». Lo que Orbital bajó antes a `Documents/Juegos` se
  muda solo (`GameDownloads.moveOldDownloads`). **Con datos pregunta antes** (`GameProblem.cellular`, «Bajar con wifi» /
  «Bajar con datos»): con wifi, cada petición va sin datos (`JuegoBajada.red`, `soloWifi`) y iOS la deja esperando hasta
  la wifi; la ficha dice «sigue al tener wifi» con «Bajar con datos» (`conDatos`). Demo: `-demo-red datos`.
  **iCube** (fuera de git): `LocalGameRoots` en `GameFileCacheManager.mm` agrega `Juegos/icube` a su lista; si
  `dolphinios://play?id=` no encuentra el juego, vuelve a leer la lista una vez (`TVLibraryView.spotlightLaunchByGameID`).
- **Fase 2.** Buzón (`Buzon.swift`): Orbital deja `Buzon/<motor>.json` y abre `orbital-<motor>://jugar` sin nada más;
  la app lo toma una vez (más de 2 min = viejo, no abre), trae la partida de la TV hasta 5 s (`antesDeJugar`) y abre.
  `GameEngine.withMailbox` (hoy `icube`), `PhoneGame.openURL`/`launchHint`; los esquemas `orbital-*` en
  `LSApplicationQueriesSchemes`. Cada app deja `Motores/<motor>.json` con su versión y cuándo vence su perfil
  (`MotorInfo`); la ficha avisa con 14 días o menos («Su app», demo `-demo-motor-vence 3`). **iCube**: esquema
  `orbital-icube` (Info.plist), `OrbitalJugar` en `URLRouterService.swift`, «Volver a Orbital» primero en «Juego» de la
  pausa (guarda estado, detiene, abre `orbital-ios://`; la partida se junta al pasar a segundo plano).
- **Fase 5.** iCube anota si arrancó con el modo rápido (`MotorInfo.anotarRapido` al `DOLEmulationDidStartNotification`);
  si la última vez (≤12 h) fue sin él, el telón de Orbital avisa «La última vez iCube abrió lento» con «Abrir StikDebug» y
  «Jugar así» (`GameMissing.slow`, demo `-demo-game-missing slow`). **No hecho**: abrir la app ya con JIT en un solo salto
  (StikDebug `enable-jit?bundle-id=`): necesita el iPhone desbloqueado para probarlo.
- Pruebas: `JuegoBajadaHuellaTests` (carpeta por consola, solo wifi), `BuzonTests` (5), `GameEnginesTests`,
  `GameDownloadsWifiUITests` (5, simulador 17 Pro iOS 27).
- **Revisión independiente: 11 defectos, todos corregidos.** iCube ya no busca el juego para siempre (`rescanned`); no
  toca la tarjeta de memoria con un juego abierto ni si la partida de la TV llega tarde (`alAbrir(hasta:)`); «Volver a
  Orbital» se olvida si no se pudo guardar. La bajada respeta un «Quitar»/«Pausa» que llegó mientras terminaba un archivo;
  una tarea cancelada ya no dice «sin red»; «Reintentar» y «Reanudar» nunca usan datos sin preguntar (`soloWifi` por
  omisión `true`; `.bajarConDatos` para el botón del aviso); al irse la wifi o con datos bajos la ficha dice «espera
  wifi» (`Connectivity.onChange` → `JuegoBajada.revisarRed`); lo bajado antes sin app se muda a la carpeta de su app
  (`reusar`); los días se redondean hacia arriba; si el buzón no se escribe, se abre con la dirección de siempre.
- **Estado (1 dic):** *comprobado con toques* en el simulador 17 Pro iOS 27: con datos pregunta, «Bajar con wifi»
  espera, «Bajar con datos» empieza, con wifi no pregunta, «deja de abrir en 3 días», «abrió lento» → «Jugar así», y
  los 6 de `GameProblemsUITests`. *Hecho sin comprobar en el iPhone*: todo lo de iCube (buzón, «Volver a Orbital»,
  carpeta compartida, modo rápido) — iCube 14 ya está instalada, pero el iPhone estuvo bloqueado. *No hecho*: JIT en un
  salto, paquetes de archivos chicos (GoW3), DukeX/Olympus/MeloNX al buzón, fases 6 y 9, la red de casa (LN1) — paquetes y LN1 quedaron hechos más tarde, abajo.

**Hecho (1 dic, tarde · paquetes de la fase 4 y LN1-A):**
- **Paquetes de archivos chicos.** `orbital/phone_games.py`: un juego con ≥64 archivos de ≤16 MB junta los chicos en
  paquetes tar sin comprimir de hasta 128 MB (`orbital-paquetes/001.tar`…), armados al vuelo (nada en disco), siempre con
  los mismos bytes (sin fecha ni dueño); lo grande y lo de nombre muy largo va suelto. `units()` dice qué se baja;
  `game_version(…, True)` mezcla cómo se arman los paquetes. Solo con `?packs=1` (un iPhone de antes baja archivo por
  archivo, como antes). `/file` sirve un paquete con `Range`, `If-Range` solo por `ETag` y 416. La copia de OneDrive
  (`game_cloud.py`) sube los mismos paquetes. iPhone: `Pedido.Archivo.paquete`, `JuegoBajada.conPaquetes`; al llegar,
  `abrirPaquete` revisa cada archivo de adentro (ruta esperada y segura, solo archivos, sha256) y los mueve al final.
- **LN1-A, por la red de casa** (decidido por Fer el 1 dic). `orbital/home_lan.py`: segundo servidor en 0.0.0.0
  (`server.lan_port`, 8712) con solo `GET /hola` y `GET /archivo`; un pase HMAC por archivo y versión, de un día, con un
  secreto en memoria (al reiniciar la TV vencen); nunca la llave del aparato (si llega `Authorization`, 404). Solo la IPv4
  privada de la ruta por defecto. Arranca solo si existe la regla del firewall (sin ella Windows enseñaría su aviso en la
  tele) y, si su puerto está ocupado, se apaga solo él. El iPhone pide los pases por Funnel (`/api/companion/games/lan`),
  saluda a la TV en casa (`/hola` con el número de esa TV) y baja por ahí; si la red de casa no contesta, el resto por
  Funnel. Al cambiar de camino a media bajada, `cambiarEnlace` pasa los datos de reanudar al otro camino (pone o quita
  `Authorization`; si no puede cambiarlos enteros, el archivo empieza de nuevo por donde toca). Antes de seguir por casa un
  archivo a medias se prueba el pase con un byte (`paseSirve`): un 403 ahí borraría lo bajado. `NSLocalNetworkUsageDescription`
  en `project.yml`.
- **Para Fer, una vez en la Lenovo** (terminal como administrador, en la carpeta de Orbital): `orbital tv red` (también lo
  hace `orbital tv setup`). Si Windows tiene la wifi como «Pública», el comando lo dice: hay que pasarla a «Privada».
  Luego reiniciar Orbital.
- **Defecto encontrado y corregido:** los datos de reanudar no se podían cambiar de enlace (iOS los archiva bajo la llave
  literal «NSKeyedArchiveRootObjectKey», la petición solo se lee en modo seguro y hay que volver a archivarla así): pasar
  de la TV a OneDrive empezaba el archivo de cero. Prueba `DatosDeReanudarTests`. Es un solo lugar (`BackgroundDownloadTransport`
  reanuda sin cambiar el enlace), así que no se volvió regla.
- **Revisión independiente: 7 hallazgos, corregidos.** Puerto ocupado ya no tumba a Orbital; un 403 de casa ya no tira lo
  bajado; sin cambio a medias de los datos de reanudar; pases solo para lo que se baja (no ~7,800); `If-Range` solo por
  ETag; `esDeCasa` exige 4 números; un tropiezo de casa se reconoce por la dirección misma; un dígito raro en el pase ya no
  da 500. También (pedido de la sesión de la fase 6): un juego con demasiados archivos entra a OneDrive con su problema
  «demasiados» en vez de quedarse fuera en silencio.
- Pruebas: `tests/test_phone_game_packs.py`, `tests/test_home_lan.py`, `JuegoBajadaPaquetesTests` (incluye un paquete
  cortado a la mitad que sigue con `Range`), `JuegoBajadaCasaTests`, `ContractFixturesTests.testGameFilesWithPacks`. Con el
  servidor Python real (`tests/serve_phone_game.py paquetes`): un juego de 3,001 archivos bajó en 2 peticiones, con pausa
  y reanudar.
- **Estado:** *hecho sin comprobar en casa*: el paso cero (que el router no aísle aparatos y que LocalDevVPN/StikDebug no
  tape la red de casa) y la bajada real por la wifi necesitan la Lenovo con la regla y el iPhone de Fer; en la Mac no se
  abrió un puerto a la red para no disparar el aviso del firewall.


**Hecho (1 dic, tarde · arreglos de la revisión, DukeX/Olympus/MeloNX al buzón y fase 6):**
- **Delta es nuestra** (`mx.iracheta.orbital.portatiles`): `GameEngine.delta.ours`, en `withMailbox` y
  `enginesReadingShared`. «Abrir con…» (`opensWith`) queda solo para XeniOS y para una app nuestra cuya versión instalada
  todavía no anuncia `MotorInfo` (`GameEngine.isInstalledNew`, lo fija `EngineVersions.refresh()` al arrancar y al volver).
  **Delta nueva (1 dic, noche)**: clonada en `/var/tmp/orbital-motores/delta` (fuera de git, con sus submódulos; Roxas
  en el commit que pide el proyecto, no en master), firmada con B7KRCF776Z como `mx.iracheta.orbital.portatiles`, con el
  paquete (`copiar-a-motor.sh Delta/Orbital/OrbitalPartidas`) y `Delta/Orbital/OrbitalDelta.swift`: importa una copia de
  lo que Orbital baja a `Juegos/delta/<juego>/` (Delta guarda `Games/<sha1>`; el original nunca se mueve), buzón
  `orbital-delta://jugar` → `delta://game/<sha1>`, partida `pokemon-esmeralda` (TV: `<nombre del ROM>.sav` junto al ROM;
  aquí `Games/<sha1>.sav`), «Volver a Orbital» en la pausa con foto. Al abrir anuncia `MotorInfo`, así que Esmeralda deja
  «Abrir con…» y abre por el buzón (ya lo cuidaba `GameEnginesTests`). Notas: `delta-fase6.md` en las notas compartidas.
  Revisión independiente (8 hallazgos) aplicada: la partida del juego abierto no se trae encima, una importación a la
  vez, copia fuera del hilo principal, `OrbitalPartidas.start` detiene la anterior (prueba
  `testStartingAgainStopsTheOneBefore`). *No hecho*: instalarla y probarla en el iPhone; que Esmeralda tenga partida en
  la TV (en la Lenovo no hay `.sav` junto al ROM); quitar de Delta lo que Orbital quita (la copia importada se queda).
- **Ningún tope recorta en silencio** (regla en `sistema-de-diseno.md`, prueba `tests/test_limits_say_so.py`): el vigía de
  la biblioteca lo dice en la bitácora una vez por carpeta; la biblioteca de OneDrive lo dice en Ajustes («Solo leí los
  primeros 5 000 videos…»); la copia de OneDrive marca «demasiados» (lo hizo la sesión de paquetes, arriba).
- **DukeX, Olympus y MeloNX** (fuera de git, `/var/tmp/orbital-motores/<app>`; notas de cada una, `<app>-fase6.md`, en la
  carpeta de notas de la sesión): carpeta compartida `Juegos/<motor>`, esquema `orbital-<motor>://jugar` con buzón,
  `MotorInfo`, JIT anotado y «Volver a Orbital» (DukeX: en la capa de salida; MeloNX: menú del botón guía; Olympus: en el
  lanzador, y se cierra sola al irse). MeloNX junta `mario-kart-8` y `luigis-mansion-3` leyendo `imkvdb.arc` (solo
  después de jugarlo una vez en el iPhone). Las cuatro compilan firmadas (Release, con el grupo `group.mx.iracheta.orbital.juegos` en el perfil; para DukeX y
  Olympus, Fer lo asignó en la cuenta de Apple el 1 dic). DukeX se compila con `MOLTENVK_FRAMEWORK=` el MoltenVK de iCube
  (`icube/Externals/MoltenVK-iOS/…/ios-arm64`).
- **Fase 6, «Tu partida te sigue»** (`TuPartida.swift`, `GameSaves.swift`, `GameSavesView`; mecanismo en
  `partidas-mecanismo.md`): cada app deja la foto al salir; si jugaste en los dos lados, al tocar «Jugar» (pregunta a la
  TV hasta 3 s) ves las dos con su foto y eliges; la app lo cumple al abrir y la otra queda guardada. «Partidas» ya no es
  solo demo (PJ1-A cumplido): dónde te quedaste, las 10 anteriores de la TV y «Regresar a esta». Demo:
  `-demo-partida elegir|juntas|tv`, `-demo-partida-quiet`. Pruebas: `TuPartidaTests` (7), `GameSavesUITests` (4).
- **Revisión independiente: 13 hallazgos, corregidos salvo tres detalles** (en «No hecho» al final del punto). Tras mandar, la app anota la
  huella nueva de la TV (antes guardaba la vieja y, al jugar luego sin TV, pedía elegir entre dos que no existían); la
  corrida de al abrir ya no escribe la partida de la TV encima de un juego que arrancó (`plazo` compartido con
  `antesDeJugar`); una foto solo se enseña como «dónde te quedaste» si es de la última vez que jugaste aquí (`photoSlack`,
  5 min) y, si su partida la comparten varios juegos (el disco de Xbox), solo en la ficha de su juego
  (`FotoDePartida.juego`); «Partida al día» solo cuando lo está (nuevos estados «Al abrir llega la de la TV» y «Todavía no
  se junta»); un 404 dice «La TV todavía no guarda esta partida» / «Esa ya no está en la TV»; la TV de antes sin anteriores
  lo dice; la primera vez (sin acordada) no se sugiere «La más reciente»; sin TV no se obliga a elegir antes de jugar;
  Orbital usa la carpeta y el buzón solo si la app dijo `puede: carpeta` (iCube con su versión), revisado al arrancar;
  `isInstalledNew` con candado. Topes: el de OneDrive avisa también cuando una subcarpeta pasa de 5 000 cosas, el aviso
  sobrevive a reiniciar la TV, y el iPhone (Ajustes › OneDrive) dice lo mismo (`OneDrive.cut`). *No hecho*: la lista de
  carpetas al elegir dónde están tus películas (`/api/onedrive/folders`, zona de otra sesión) sigue sin avisar si se corta;
  `Elecciones/` viejas que ya no aplican no se borran (no hacen daño: valen solo para esas dos huellas); una anterior de la TV
  repetida conserva su fecha vieja (`saves.py _backup`, zona de la TV).
- **Estado:** *comprobado con toques* en el 17 Pro iOS 27: elegir antes de jugar, Partidas con foto y anteriores,
  regresar a una, elegir desde Partidas, sin TV lo dice (y siguen en verde `GameDownloadsWifiUITests` y
  `GameProblemsUITests`). *Hecho sin comprobar*: todo lo de las apps de consola (foto real, buzón, Volver a Orbital) y la
  partida con la TV de verdad. *No hecho*: nada instalado en el iPhone, los lugares de partida en la Lenovo (`config.yaml`, ver
  `partidas-mecanismo.md`).

**Sigue (necesita el iPhone de Fer desbloqueado y libre):** probar con toques en el iPhone lo de iCube (Bajar → aparece
en iCube; Jugar → abre directo con la partida de la TV; pausa › «Volver a Orbital»; «abrió lento» tras abrir sin
StikDebug). Luego: `orbital tv red` en la Lenovo y probar en casa paquetes y red de casa (God of War III), JIT en un salto (fase 5), instalar DukeX, MeloNX y Olympus nuevas y probarlas
igual (más la foto y elegir con cuál sigues), instalar y probar la Delta nueva, los lugares de partida de la fase 6 en la Lenovo y la fase 9 (la 7 y la 8 ya están).

**Fase 7 en la Lenovo (desde la Mac no se llega: ni ssh ni el puerto 8710).** Con el código nuevo, una línea comprueba
que LM3 da su número y que las tres viajan:
`.venv\Scripts\python -c "from pathlib import Path; from orbital import phone_games as p; print([p.switch_title_id(f) for f in Path(r'C:\Orbital\ROMs\switch').glob('Luigi*Mansion 3.nsp')])"`
debe decir `['0100dca0064a6000']`; luego Ajustes › Jugar › Juegos en tu iPhone dice «Con su actualización» en MK8 (y «1 extra»)
y en LM3. *No hecho*: esa prueba con los archivos reales, MeloNX nueva instalada en el iPhone y jugar MK8 4.0.1 con el
pase de pistas en MeloNX. Revisión independiente (6 hallazgos) aplicada: «Delete» en las hojas de MeloNX ya no borra el archivo de Orbital (sale de la lista y se anota en `games/<id>/orbital-quitados.json`), apagar la actualización de Orbital se respeta, el extra se lee solo en el hilo principal sin juego corriendo, un boleto de extra da el número del juego (`& ~0x1FFF`) y el Title ID vacío (`0000…`) no se toca.

**Fase 7, segunda vuelta (1 dic, noche).** *Comprobado con toques* (17 Pro, iOS 27, demo): la ficha del juego en el iPhone dice «Incluye: Con su actualización · 1 extra» en MK8, «Con su actualización» en LM3 y nada en un juego sin extras (`GameExtrasUITests`, 3/3); llega en `/api/companion/games` (`update`, `dlc`, de `phone_games.extras_of`, solo si hay algo). La TV dice las mismas palabras («Con su actualización», `design/vocabulario.json`). *Hecho sin comprobar* (compila; sin iPhone): el C# de `getDlcNcaList` (`Ryujinx.Headless.SDL2/Program.cs`) atrapa un .nsp roto y regresa «no se pudo» en vez de cerrar MeloNX (parte de .NET recompilada; la lista se suelta con `free` en `Ryujinx.swift`); un extra que Orbital cambia con el mismo nombre se relee conservando si lo tenías apagado, y si no se puede leer sale de la lista y regresa al releerlo (`ExtrasDeSwitch.Registro` en `games/<id>/orbital-extras.json`: huellas, fallidos y apagados; un .nsp de GB no se abre dos veces); «Jugar» desde Orbital instala lo nuevo antes de abrir. Revisión independiente con 1 hallazgo medio (doble lectura) arreglado y 3 pruebas agregadas. *No hecho*: probarlo en el iPhone con MK8 4.0.1 y el pase (necesita el iPhone de Fer).

iCube vive fuera de git en `/var/tmp/orbital-motores/icube` (como las demás apps: su copia del paquete
se regenera con `ios/Engines/OrbitalPartidas/copiar-a-motor.sh <carpeta>` tras cambiarlo).

## Lo siguiente: NB4, la nube de juegos (decidido por Fernando el 30 nov)

Los juegos pesan (GoW3 51 GB, MK8D 13 GB): en el iPhone solo lo que estás jugando; lo demás en la TV y, lo que marques, en
OneDrive. **El juego y la partida van separados**: quitar un juego nunca borra su partida (vive en la TV).

### Paso 1 · Bajar de la TV en casa (construir primero)

**Hecho (30 nov, tarde):** la parte de la TV y la lectura en Orbital.
- TV: `orbital/phone_games.py` (la tabla espejo de `PhoneGame.known`; `tests/test_phone_games.py` falla si no dicen lo
  mismo). `/api/companion/games` manda `phone`, `size` (bytes) y `file`. Rutas nuevas, solo con la llave del aparato y solo
  para esos juegos: `GET /api/companion/games/files?id=` (lista de archivos con ruta relativa, tamaño y fecha, más `version`,
  la huella de la lista) y `GET /api/companion/games/file?id=&path=` (el archivo por partes con Range, sin comprimir, con
  `X-Game-Version`). Nunca sale la ruta de la TV ni un archivo fuera de la lista.
- Varios archivos: **lista de archivos**, no zip (un zip de 51 GB no se puede bajar por partes ni seguir donde se cortó).
  Carpeta entera para PS3; paquete de Xbox 360 = el archivo más su carpeta `.data`. Un port de PC no tiene archivo.
  Falta: la actualización de Switch, que vive en la carpeta de Ryujinx/Eden y no junto al juego.
- iPhone: `OrbitalRemote.LibraryGame.bytes/file`, `gameFiles(id:)`, `gameFileURL(...)` (pruebas en `GameEnginesTests`);
  la caja ya muestra el tamaño real. `downloadable` sigue en false hasta que la app de cada consola sepa bajar (punto 3):
  si se prende antes, «Bajar» no haría nada de verdad.
- Contrato: `companion_game_files` ya está en `tests/fixtures/contract/` (fase 1, 30 nov).
- Siguen: puntos 2 (la ficha con Bajar / Pausa / Quitar), 3, 4 y 5.

**Hecho (30 nov, noche): puntos 2 y 4, y el motor del 3.**
- **Qué manda la TV** (pregunta de Fer: «¿tienen que venir pre-preparados?»): sí, para algunos. Primero la «versión para
  iPhone» ya preparada en `<carpeta de config.yaml>/juegos-iphone/<id>/` (God of War III con la herramienta de Olympus,
  Mario Party Superstars convertido para nxnative); si no está, el archivo de la TV solo donde la app del iPhone lo lee tal
  cual (`RAW_OK`: Esmeralda, Pikmin, Battlefront II, Black Ops II; falta comprobar el formato de XeniOS). Si no, nada.
  **Falta**: dejar en la Lenovo esas carpetas (GoW3 ya está preparado en el iPhone; se puede copiar de regreso).
- **Motor**: `ios/Engines/OrbitalPartidas/.../JuegoBajada.swift` — sesión de segundo plano de iOS, un archivo tras otro,
  pausa y reanudar con los datos de reanudación, la carpeta la elige quien baja, sin respaldo a iCloud, estado en el
  llavero compartido (`bajada.<juego>`). Comprobado contra la TV de verdad: `tests/serve_phone_game.py 8799 200` y
  `JuegoBajadaTests` (200 MB con pausa y reanudar, sin llave da 401, quitar borra la carpeta). Falta: cortar la red a media
  bajada en un iPhone de verdad.
- **Orbital**: lee `EngineLink.downloadStates()`; la ficha dice dónde está el juego (`PhoneGame.placement`), con Bajar,
  Pausar / Reanudar, Cancelar, Quitar del iPhone y «Abrir con Delta/XeniOS» (`GameDownloads`, que baja a `Juegos/` de
  Orbital). Sin estado, un juego con app se toma como copiado a mano (en el iPhone), como hasta hoy.
- **Punto 3, por app de consola** (fuera de git, en `/var/tmp/orbital-motores`): cada una agrega el paquete, crea
  `JuegoBajada(carpeta: <donde lee su motor>)`, atiende `<esquema>://orbital-bajar?juego=&tv=&hacer=bajar|pausa|seguir|quitar`
  y llama `alTerminarEventos` en `handleEventsForBackgroundURLSession`. Al instalar esa versión, su id entra a
  `PhoneGame.enginesThatDownload` (hoy vacío: así Orbital no muestra botones que abrirían la app sin hacer nada).

1. **TV** (`orbital/server/public.py`, junto a `/api/companion/games` y `/api/saves`):
   - `/api/companion/games` manda por juego `size` (bytes) y `file` (si hay un archivo que el iPhone puede bajar).
   - Ruta nueva para el archivo del juego **por partes (HTTP Range)**, con su huella (sha256 o tamaño + fecha) para saber si
     cambió. Misma llave de aparato que `/api/saves`; solo los juegos de `PhoneGame.known` (no toda la biblioteca).
   - Juegos de varios archivos (Switch con actualización, Xbox 360 en carpeta): decidir si se manda un zip sin comprimir
     como las partidas (`StoredZip`) o una lista de archivos. Preguntar si no es obvio.
   - Pruebas en `tests/` (Python) y un ejemplo en `tests/fixtures/contract/` para el iPhone (`ContractFixturesTests`).
2. **iPhone, Orbital** (`GamesCatalog.items` hoy pone `gigabytes: 0, downloadable: false`): leer `size`/`file`; la ficha con
   **Bajar / Bajando N % / Pausa / Seguir / Quitar del iPhone**, el aviso de espacio antes de empezar (ya existe
   `GameProblemPrompt` `.noSpace`) y la nube con su tamaño en la caja (`GamePlaceGlyph`, ya pintado). Sin texto nuevo sin su
   inglés en `scripts/ios_strings.py`.
3. **Quién guarda el archivo**: Apple no deja que Orbital escriba dentro de otra app, así que **baja la app de cada
   consola** (DukeX, iCube, Olympus, MPS, MeloNX: las nuestras), con la dirección y la llave del llavero compartido, y le
   avisa a Orbital cómo va (también por el llavero o al volver). Orbital le pide «baja este» por su esquema de URL. Reusar la
   descarga en segundo plano de video: `ios/App/Sources/Platform/BackgroundDownloadTransport.swift` (lo mismo debe vivir
   en `OrbitalPartidas` o en un paquete hermano, porque las apps de consola no tienen el código de Orbital).
4. **XeniOS y Delta** (sin código nuestro: XeniOS es solo .ipa): Orbital baja el archivo y ofrece «Abrir con…».
5. Comprobar con el juego real: bajar uno chico (Mario Kart DS, GBA) y uno grande (MK8D), cortar el wifi a medias y que
   siga; medir cuánto tarda y ponerlo en el informe.

### Paso 2 · «Llevar conmigo» con OneDrive (después)

En la ficha, «Guardar copia en tu OneDrive» (antes «Llevar conmigo»): la TV sube una copia de ese juego a OneDrive una vez; fuera de casa, «Bajar» lo trae de ahí
(avisar antes si es pesado y va por datos). Solo los marcados. Orbital ya habla con OneDrive (Mi media:
`ios/OrbitalCore/Sources/OrbitalCore/OneDrive.swift`): reusar esa conexión. **Nunca abrir ni listar el OneDrive de Fernando para probar**: con la
demo o un servidor falso.

## Más adelante: integrar cada vez más

- **UX3-A**: la foto de dónde te quedaste en la ficha (cada app de consola guarda una captura al salir; va por el llavero o
  junto a la partida en la TV, no por App Group).
- **Arranque de cada app de consola** con el arte del juego y «Volver a Orbital» (que no se sienta como otra app).
- **MeloNX** (construido en `/var/tmp/orbital-motores`) y probar Mario Kart 8 / Luigi's Mansion 3 cuando el iPhone se vea
  desde la Mac (hoy `devicectl` no lo encuentra, error 4016). Las llaves y el firmware 22.1.0 se copian de la Lenovo solo
  entonces y se borran al terminar (nunca al repo).
- **Más juegos con app**: agregar a `PhoneGame.known`; cada consola nueva necesita su lugar de partidas (`config.yaml ›
  saves`, tabla en `partidas-mecanismo.md`).
- **Etapa 2, «Orbital Juegos»**: una sola app con los motores dentro. Antes: un Canvas para Fernando con qué cambia para
  él, el costo (tamaño de la app, JIT) y la recomendación.
- **Duo abierto** en la portada: falta el hueco del pliegue en las filas (que nada tocable quede encima del doblez).
- Datos de la TV por arreglar: Battlefront II emparejado con el de Atari de 1983, la descripción de Pikmin, géneros en
  inglés y nombres largos de desarrolladores.

## Reglas de esta zona

- Decisiones de Fernando: en Canvas, opciones lado a lado con códigos y recomendación; antes, dos revisiones por agentes
  (UX y técnica). Lenguaje de PM, sin jerga. Íconos, no cápsulas de texto; turquesa solo para el porqué.
- Probar uno mismo: simulador 17 Pro iOS 27 (C9AE…), SE, mini, Pro Max y Duo. Con demo: `-demo -demo-games -demo-tab 4`.
- No tomar el iPhone de Fernando mientras lo usa. La TV solo con el candado revisado y `running` en null.
- Otras sesiones commitean en `main` a la vez: commitear solo tus rutas (índice temporal leído de HEAD justo antes; el
  `.xcodeproj` lo genera `xcodegen` y no va al repo). Cada commit dice «En la TV: …» y lo pendiente va a
  `docs/producto/paridad-registro.md`.
- Trampas: `/tmp` lo borra alguien (trabajar en `/var/tmp/orbital-motores`); `devicectl copy` con error 54 o 28 = iPhone
  sin espacio; receptor de la Lenovo con `/usr/bin/python3`; la TV escucha solo en 127.0.0.1 (la Mac no llega por la red de
  casa: se prueba con el servidor de demostración `scripts/demo_server.py`).

## Lenovo, fases 6 y 7 y red de casa (1 dic 2026)

**Comprobado**
- Partidas (fase 6): `saves:` de `%APPDATA%\orbital\config.yaml` suma `mario-kart-8`
  (`%APPDATA%\Ryujinx\bis\user\save\000000000000000e`) y `luigis-mansion-3` (`…\0000000000000007`), números sacados de
  `bis/system/save/8000000000000000/0/imkvdb.arc` (partida de cuenta, tipo 1). Los otros cinco `root` existen.
  `GET /api/saves` lista los 7 con huella (MK8 1 archivo, LM3 10). Ninguna partida tocada.
- Fase 7: `switch_title_id` de `Luigi's Mansion 3.nsp` da `0100dca0064a6000`; `/api/phone-games` trae MK8 con
  `update` (4.0.1) y `dlc: 1` (3 archivos) y LM3 con su `update` (1.4.0) (2 archivos).
- Red de casa: con f5cd3e7b, `home_lan.program()` da `…\Python312\pythonw.exe` (el que abre el puerto en la tele).

**No hecho**
- Pokémon Esmeralda fuera de `saves:`: no hay `.sav` junto a `C:\Orbital\ROMs\gba\Pokemon - Emerald Version (USA, Europe).gba`.
- Red de casa sin activar: el wifi `INFINITUM10B4_5` sigue en «Public» y la regla necesita administrador. Le toca a Fer
  (terminal de administrador en `C:\Users\ferna\orbital`): `Set-NetConnectionProfile -Name "INFINITUM10B4_5"
  -NetworkCategory Private`, luego `.venv\Scripts\python -m orbital tv red` y reiniciar Orbital. Hoy el log dice «falta la
  regla del firewall»; tras eso ya no debe decirlo.

**Hecho sin comprobar**
- Que el iPhone baje de verdad las actualizaciones y el extra, o por la red de casa: no se probó desde el iPhone.

## «Aplica a todas» (3 dic 2026): IJ-A y UJ-1…UJ-5

Hecho y en main, todo compila; nada probado en un iPhone:

- **IJ-A, UJ-2, UJ-3** (paquete `OrbitalPartidas`: `PausaOrbital`, `TelonOrbital`, `AjustesDeJuego`): iCube y DukeX
  abren la pausa de Orbital, ponen el telón y aplican Orbital › Ajustes › Juegos › Al jugar. Ver `parches/README.md`.
- **UJ-4**: «Orbital GameCube» y «Orbital Xbox» con el ícono de `scripts/icono_de_consola`.
- **UJ-1**: Xbox pide al depurador 2 veces, no ~642 (commit 03642955). Qué leer en el aparato: `parches/README.md` › DukeX.
- **UJ-5**: el aviso de regreso dice cuánto jugaste.

Falta:

- Instalar Orbital, iCube y DukeX en el iPhone de Fernando y probar (UJ-1 solo en un iPhone de prueba si se usa el modo
  rápido; por StikDebug sí se puede en el suyo).
- Switch (hecho el mismo día para Luigi's Mansion 3 y Mario Kart 8: «Volver a Orbital» en su menú y el idioma de Orbital;
  compilan firmadas). Mario Party no se puede volver a armar: su carpeta y su juego ya no están en la Mac.
- DukeX (hecho el mismo día: la pausa congela la Xbox y «Sonido» la silencia). El idioma y la foto de GameCube, hechos después (3 dic).
- Olympus: rearmarla (clonar, núcleo de RPCS3 para iOS, Expo) pide horas y mucho espacio; God of War III sigue jugándose
  con la Olympus instalada, sin las piezas de Orbital.
- UJ-6 (la app se queda lista) solo si UJ-1 sale bien en el aparato.

## JC2-A · Acomodar botones (aprobado por Fer, 10 dic 2026) — por hacer

Los botones táctiles son la piel de Delta (`.deltaskin`: zip con `info.json`, donde cada `item` lleva su `frame`). Plan:
1. Desde la pausa, fila «Acomodar botones» junto a «Piel» (`GameInsideView.swift` ~l. 220).
2. El editor lee la piel activa (estándar o importada, `InsideSkinsModel`), dibuja sus `items` sobre la captura del juego,
   y deja arrastrar (mover) y pellizcar (agrandar) cada uno; «Restablecer» y «Listo».
3. Al guardar, escribe `Orbital (tuya).deltaskin` en `InsideSkinsModel.folder(console)` con los `frame` nuevos, por
   orientación (`portrait`/`landscape`), y la elige con `choiceKey` (ya se aplica sola al abrir, `applySaved`).
4. Prueba en `GameEnginesTests`: una piel editada conserva el resto del `info.json` y solo cambian los `frame`.
Comprobar en el 17 Pro de pie y acostado con GBA y DS (dos pantallas).

## JC2-A hecho (11 dic 2026)

- **Comprobado con toques** (simulador iPhone 17 Pro, iOS 27, ROM `rom-pausa`): pausa › «Acomodar botones» abre el editor
  con la piel de pie; arrastrar A la mueve, «Tamaño» la agranda; si queda encima de otro botón o del botón Orbital (que se
  ve punteado y no se mueve) lo dice en rojo y «Guardar» no se deja; al guardar, la piel se redibuja con el vidrio y queda
  como «Tuya» («A tu medida» en la fila). «Volver a los de Orbital» la quita.
- El dibujo vive en `Piel/piel-dibujo.swift` + `vidrio.swift`, compartidos por el script de la Mac y el módulo `OrbitalPiel`
  (enlaces). La piel que arma la Mac salió idéntica a la de antes. Prueba: `OrbitalPielTests`.
- Acostado (GBA) y DS (de pie y acostado) guardan bien: prueba `testLandscapeAndDSSave`. Arreglado al probarlo: el DS se dibujaba como GBA, y redibujar la piel ya armada chocaba Start con Orbital; ahora se dibuja desde la estándar del motor, como la Mac.
- **Comprobado con toques**: A en la piel redibujada llega al juego (rom-pausa se pone amarilla).
- **Sin comprobar**: acostado con toques (la pantalla no gira en el simulador).

## JC2-A quitado y pendientes de Fer del 13 dic 2026 (GBA, GB/GBC y DS)

- **«Acomodar botones» ya no existe** (Fer: «quitar la pantalla de personalización de posición de los controles»): fuera la
  fila de la pausa, `GameButtonsEditor`, el módulo `OrbitalPiel` y sus pruebas. Si alguien guardó una piel «Tuya», al abrir
  el juego se borra y vuelve la piel de la que salió (una importada) o la de Orbital (`InsideSkinsModel.retireArranged`).
- **Botones como Delta**: en el Duo abierto, GBA y GB/GBC usan la piel de iPad de Delta (lo que hace Delta); acostados,
  «Orbital» va arriba al centro y el juego baja lo justo (`orbitalArribaAlCentro`). En GB/GBC acostado se queda en su
  esquina, como Delta. La luz de un botón se apaga con un fundido corto (`parches/deltacore.patch`).
- **Guardado**: la pausa dice cuándo se guardó la partida del juego y que va a la TV; «Tus momentos · Solo en este iPhone»;
  al guardar desde el menú del juego sale «Partida guardada». Volver a Orbital ya no espera a la TV más de 1.2 s (la subida
  sigue por detrás). Un momento con la pausa abierta se escribe por detrás.
- **Revisión del 14 dic 2026** (`PartidaDelMotor.swift` en OrbitalCore, que `motor-delta.sh` copia al motor; pruebas
  `PartidaDelMotorTests`): solo una EEPROM de 8 KB escrita como de 512 B se completa (Kirby); cualquier otro encogimiento
  pasa (el `.sav` de mGBA con reloj, 128 KB + 16, ya no se queda pegado; en GB/GBC Gambatte guarda el reloj en su `.rtc`).
  Los momentos se escriben en fila y seguir, salir, cargar y guardar esperan a lo pendiente; la pausa apaga Seguir,
  Guardar y Volver mientras tanto. «Partida guardada» sale solo si cambió el contenido (no en la primera escritura) y la
  hora de la pausa es la del último cambio de verdad (`UltimoGuardado`). Salir y volver a entrar enseguida: la sesión nueva
  espera la subida de la anterior (`OrbitalPartidas.saliendo`). Acostado, el toque de «Orbital» mide 44 puntos también en
  el Duo cerrado y arriba no abre el Centro de notificaciones al primer jalón. El fundido de los botones no corre con
  «Reducir movimiento». Boca arriba, el juego abre como lo tenías la última vez que se supo.
- **Segunda revisión del 14 dic 2026**: regla: **el juego nunca corre debajo de la pausa de Orbital**: DeltaCore no lo
  reanuda solo (al volver de Centro de control, al cambiar el foco del teclado o con un toque) mientras la pausa está
  puesta o un momento se escribe (`ReanudarDelta.puede`, `gameViewControllerShouldResumeEmulation`; prueba
  `PartidaDelMotorTests.testDeltaNoReanudaDebajoDeLaPausa`). El primer guardado de un juego nuevo sí avisa si trae algo (un
  búfer todo 0x00 o 0xFF no cuenta); la partida se vigila desde antes de que arranque el núcleo. Seguir, guardar y salir
  esperan al momento como mucho 4 s (`FilaDeMomentos.tope`): si se pasa, no tocan el núcleo y salir lo para igual. La
  postura se guarda entre aperturas (`InsidePosture.remember`) y la ficha del juego ya escucha al teléfono. «Partida
  guardada» recibe lo escrito (sin volver a leerlo) y la hora se lee fuera del hilo principal. Una «Tuya» de una importada
  de un solo dibujo vuelve a la suya por las posturas que el editor no tocaba y la consola.
- **Tercera revisión del 14 dic 2026**: regla: **solo la tarjeta pausa de verdad y nunca queda un juego congelado sin
  ella** (`PausaDeOrbital`): las pausas en silencio (inactiva, segundo plano, una llamada) usan `congelar()` y DeltaCore
  sigue solo al volver; cerrar la tarjeta por cualquier camino (Seguir, Esc, tocar el juego, bajarla) pasa por la misma
  puerta (`InsideGame.PauseGate`) y, si un momento se escribe, el juego sigue en cuanto termina. Salir con un momento a
  medias encola el cierre detrás de él (`FilaDeMomentos.cerrar`). «Partida guardada» no sale si la partida solo se acortó
  (GB/GBC sin el reloj de la TV) ni, en un juego nuevo, por lo que escribe Orbital o DeltaCore al pausar o salir: solo lo
  que guarda el juego (`saveUpdateHandler`). Lo que el motor sabe de la partida vive en `VigiaDePartida`, con un solo
  candado que nunca se toma dos veces (la primera versión lo pedía otra vez y congelaba el juego en la primera pausa; se vio
  al tocar «Orbital» en el simulador, prueba `testElVigiaDistingueQuienEscribeSinTrabarse`).
  Regla de las pieles de los juegos de dentro: **cada botón se toca con 44 puntos en la pantalla más chica que lo usa (el
  SE, el Duo cerrado)**; el revisor (`revisar-control.swift --tope=0`) no deja pasar ni uno, y `PielToquesDeDeltaTests` arma
  las posturas que fallaban (Select y «Orbital» de GBA/GBC en el SE; L, R y Start del DS en el Duo cerrado).
- **Cuarta revisión del 14 dic 2026**: «Partida guardada» se decide según el núcleo: solo VBA-M (GBA) avisa cuando el juego
  guarda, y lo hace unos 5 s después (`systemSaveUpdateCounter`); Gambatte (GB/GBC) y melonDS (DS) nunca avisan, así que ahí
  cuenta la primera escritura que trae algo (`VigiaDePartida(avisaElNucleo:)`, una prueba por consola). Al crecer, un toque
  solo compara el punto que agrega contra sus vecinos: ya no se mete en uno que ya rozaba (Start y Select del DS). L y R del
  DS van a la orilla solo si caben fuera de lo no seguro (el Duo cerrado deja 84 a la derecha); si no, se quedan entre las
  pantallas y su toque sube sobre la de arriba, que no se toca. **Quinta revisión**: en GB/GBC y DS, un juego nuevo pone su firma al arrancar;
  por eso a los ~12 s de juego se toma una base en silencio (`siguienteSinAviso`) y solo avisa lo que cambie después. Lo
  que el cierre retiene (el juego y su vista) se suelta en el hilo principal. Ningún toque de botón entra en la pantalla
  táctil del DS, y en la de arriba solo L y R. Pendiente de Fer: Pokémon Gen 1/2 usa la memoria de la partida como
  borrador y puede avisar sin que hayas guardado.
- **Sexta revisión del 14 dic 2026**: la base solo cuenta si escribió algo (melonDS no crea el archivo hasta que el juego
  escribe); si no, la base es la siguiente escritura, al pausar o salir. Se toma una vez por apertura, solo con la app activa y
  el juego corriendo (en segundo plano dejaría vieja la pausa rápida), con `pause()`/`resume()` del núcleo (`BaseEnSilencio`).
  La prueba de toques del DS arma la piel con la misma cadena que `hacer-piel.swift` y cubre el Duo abierto.
- **Séptima revisión del 14 dic 2026**: la base pasa por la fila de DeltaCore (`vista.pauseEmulation()`/`resumeEmulation()`).
  «La siguiente es la base» solo vale antes de la primera tarjeta de pausa y en el primer minuto; después, lo que guardes
  avisa. La pausa rápida se marca con la huella de la partida (`continuar.huella`), no con su fecha: la base reescribe los
  mismos bytes y ya no la borra; las de antes, sin huella, siguen por la fecha. `prepararPostura` (en `piel-dibujo.swift`)
  es la misma para `hacer-piel.swift` y la prueba de toques.
- **Octava revisión del 14 dic 2026**: el minuto de «la siguiente es la base» se mide desde el intento de base (que espera a
  la app activa), no desde que se abre. Marcar y decidir la pausa rápida viven en OrbitalCore (`InsideStates.stampResume` y
  `keepsResume`): marcar borra primero la huella vieja; una partida que no se lee decide por la fecha. Al salir, el instante
  se marca cuando el `.sav` ya quedó escrito (`terminar(despues:)`), y un instante que no carga se borra con su huella. Quedan en `fallas-conocidas.txt` las de Delta que no se
  arreglan sin cambiar cómo se ve el juego (área segura de los lados y ABXY que Delta encima a propósito): esperan a Fer.
- **DS en el iPhone de Fer**: el motor (melonDS) sí está. La TV no manda ningún juego de DS (0 de 45 en su catálogo): falta
  melonDS en la TV (Orbital de la TV › emuladores lo instala) y juegos `.nds` (los `.zip` de DS no viajan al iPhone).
- **Orientación**: el juego abre en la orientación en que tienes el iPhone (con el giro bloqueado de lado, se queda así).
