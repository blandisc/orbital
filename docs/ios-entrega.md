# Antes de decir «listo» en la app de Apple

Lista corta, nacida de errores reales (13 nov 2026). Es ligera a propósito: ocho comprobaciones, no un trámite.
Aplica a cualquier pantalla o pieza que se toque en `ios/App`.

1. **Se mide, no se ve a ojo.** Márgenes, alineación y espacios se comprueban con números: los marcos de los elementos
   en una prueba de interfaz, o midiendo la captura. Lo mínimo: márgenes izquierdo y derecho iguales, lo que comparte
   renglón comparte centro, nada se encima ni se corta, y el aire de abajo es el de los lados.
   *Por qué:* los botones del mazo de «Decide por mí» salieron cortados por la carta y nadie lo midió.
2. **Se toca, no solo se fotografía.** Cada control nuevo o movido se toca de ida y vuelta en una prueba de interfaz con
   tiempo límite (abrir, cambiar, regresar). Una captura no demuestra que algo funcione.
   *Por qué:* «Desliza y guarda» congelaba la app y no dejaba regresar; la pasada anterior solo tenía capturas.
3. **Se prueba en el tamaño del iPhone de Fernando.** iPhone 17 Pro (402 pt de ancho) con iOS 27, además del más chico
   (SE) y el más grande. Lo que solo se probó en Pro Max y SE no está probado.
   *Por qué:* el congelamiento dependía del ancho real y no salió en los otros dos.
4. **Si la app truena o se congela, primero el registro.** Antes de suponer la causa se lee el registro del iPhone
   (cierres en `systemCrashLogs`; la bitácora del reproductor). La copia se borra al terminar.
   *Por qué:* el latino que no aparecía y el «truene» de los filtros se resolvieron al leer el registro, no antes.
5. **El informe dice la verdad en tres palabras.** Cada punto va como «comprobado con toques», «hecho sin comprobar» o
   «no hecho». Lo que no se vio en pantalla no se anuncia como listo, y se instala solo si el número de compilación
   coincide con el esperado.

6. **Compila sin advertencias.** Una compilación completa de la app no deja ni una advertencia de Xcode. La más común:
   unir `Text` con `+` (obsoleto en iOS 26); se escribe `Text("\(a)\(b)")`. Prueba: `NoTextConcatenationTests`.
   *Por qué:* el 16 nov había 18 escondidas (la CI compila en silencio y una compilación a medias no las muestra).
   **Y compila con el Xcode de GitHub**, que va una versión atrás: lo nuevo de iOS 27 va tras `#if compiler(>=6.4)`, con
   lo de antes en el `#else`. Prueba: `testIOS27APIsCompileWithTheCIXcode`.
   *Por qué:* el 1 dic la app dejó de compilar en GitHub por una sola línea de iOS 27 en la barra de Inicio.
   Vale también para las pruebas: una línea con un cierre largo, `$0` y cuentas se parte en pasos con sus tipos a la vista
   (el 8 dic la CI llevaba tres subidas colgada por una sola línea de `PlayerModelTests+AutoSync`).

7. **Un barrido de tamaños y un revisor que no hizo el cambio.** Todo cambio de acomodo se fotografía en todos los
   tamaños, no solo en el que se estaba viendo. En la Mac, `fichas` y `tour` (seis tamaños, de alta a ultrawide). En el
   iPad, vertical y horizontal. En el iPhone, SE y 17 Pro. Luego un agente que no escribió el código revisa esas fotos con
   esta lista: ¿algo clavado a una orilla o descentrado?, ¿caras tapadas o cortadas?, ¿orillas duras o costuras?,
   ¿filas que no alinean con lo de arriba?, ¿texto o botones que sobran (un «más» que no abre nada)?, ¿algo cortado o
   diminuto?, ¿se ve igual de cuidado que la pantalla de al lado? Se corrige lo que encuentre antes de enseñarle nada a
   Fernando.
   **También al solo instalar o abrir la app en la Mac:** se recorre Inicio de arriba abajo con la ventana ancha (el
   tablero sale desde 1200 pt), se juzga con esta lista y se mide el CPU con Inicio quieto (`top -pid`; menos de 5 %).
   *Por qué:* el 22 nov se instaló en la Mac y solo se comprobó que abría; Fernando encontró una fila que se salía del
   panel, el «+» repetido en Canales e Inicio quieto gastando un núcleo entero.
   *Por qué:* el 17 nov Fernando encontró la ficha clavada a la izquierda, un primer arreglo «descentrado feo» y un «más»
   que no abría nada. Todo estaba en capturas que ya se habían tomado, pero en un solo tamaño y sin nadie que las juzgara.

8. **Antes de subir, todas las pruebas del paquete.** Se corre el paquete entero con `ios/scripts/pruebas-swift.sh` (varias a la
   vez, como la CI; mientras trabajas, `scripts/pruebas-rapidas.sh` prueba solo la zona), no solo la suite
   del cambio: las guardias de diseño (valores a mano, hojas sin `dsSheetContent`, `Text` con `+`, `UIDevice` en pantallas,
   tope de 600 renglones por archivo) viven en suites distintas y la CI las corre todas.
   *Por qué:* el 18 nov la guía nueva subió con solo `DesignRulesTests` y la CI quedó en rojo cuatro veces seguidas.

9. **Las pruebas de diseño estrictas, las mismas de la TV** (7 dic 2026). Las estáticas corren en la CI con `swift test`:
   un texto de un renglón se achica (`minimumScaleFactor`) o dice por qué se corta (`.dsClamp("motivo")`), con un tope de
   lo heredado que solo baja (`testOneLineTextsShrinkOrSayWhyTheyCut`), y en Inicio nunca van dos entradas especiales
   seguidas (`testHomeNeverTwoSpecialEntriesInARow`). Las de interfaz (la CI solo las compila) se corren en la Mac antes de
   decir «listo», con tiempo límite:
   - A1 `ContrasteSobreArteUITests`: texto sobre arte ≥ 4,5:1 contra el 5 % más claro del arte (`-ds-sin-texto`).
   - A2 `TextoCortadoUITests`: ningún texto cortado (medidor `-ds-medir-cortes`, con su autoprueba de tres cortes).
   - B1 `TeclasCentradasUITests`: la tinta de cada glifo al centro de su placa ±0,5 pt (galería `-ds-galeria-glifos`).
   - B3/B7 `RitmoUITests`: del título de la fila (`row-head`) a lo primero (`row-body`) lo mismo en todas (≤ 1 pt), y lo
     primero en el margen del título (±0,5 pt).
   - B4 `CentradoUITests`: lo casi centrado va al centro ±1 pt. B6 `EncimadosUITests`: nada que se toca, encimado a medias.
   Variantes: 17 Pro iOS 27, SE y «Orbital QA Duo» cerrado (`-destination`); en el SE, letra L, XXXL y AX-XL
   (`TEST_RUNNER_DS_LETRA=L|XXXL|AX-XL`); claro y oscuro (`TEST_RUNNER_DS_MODO=light|dark`); siempre con `-demo`. Si una
   prueba encuentra un defecto, se arregla o queda en su lista de heredados que solo baja; nunca se sube un tope.

Lo que se corrige y puede repetirse se vuelve regla del repo con su prueba (regla 16 de la casa); las reglas de diseño
viven en `docs/ios-interfaz.md`. Para quien dirige agentes: todo en primer plano con tiempo límite y, a lo más, tres
agentes con simulador a la vez.

- **Ningún texto vuelve al español.** Regenerar el catálogo de textos (`scripts/ios_strings.py`) conserva lo ya traducido; `tests/test_ios_strings.py` falla si algo se pierde (26 nov 2026).
- **La app no dice «en tu iPhone» sin saberlo, y lo dice cuando sí lo sabe.** Un juego sale listo para jugar solo si Orbital lo bajó, si tu Mac lo dejó instalado (un Switch en «lista» cuenta igual que lm3, mk8 y mps: «Jugar», «Seguir jugando» y «Juegos en tu iPhone», nunca «Bajar al iPhone» otra vez) o, con la app de consola de antes, si se copió a mano; un iPhone recién estrenado no hereda «Jugar» con la app vacía. `testWithoutADownloadAGameWithTheNewAppIsNotHere`, `testASwitchYourMacLeftReadyIsOnThisPhone` (1 dic 2026; 14 dic 2026, auditoría de Switch sin emulador).
- **Una bajada de juego va al ritmo de la wifi de casa.** Un archivo grande baja en trozos a la vez y la TV manda sin esperar al iPhone cada 64 KB (una sola conexión no pasaba de ~5,7 MB/s con una wifi de ~30); si la TV se reinicia o la wifi tropieza, el iPhone pide pases nuevos y sigue en casa donde iba, y solo si la red de casa de verdad no contesta sigue por Funnel. Lo bajado nunca regresa: ni al pausar (la barra se queda donde iba), ni por una copia vieja del pedido, ni por un trozo atrasado de otro archivo; dos juegos a la vez se reparten las conexiones, la pantalla bloqueada los enseña todos y lo que se quedó sin nada en camino sigue solo al abrir la app. `testABigFileComesInSlicesAndArrivesWhole`, `testWhenTheTVRestartsMidwayItStaysAtHome`, `test_the_home_port_sends_a_lot_without_waiting_for_the_iphone`, `testPausingKeepsTheSlicesThatArrived`, `testAnOldCopyDoesNotUndoWhatArrived`, `testASecondGameDoesNotWaitBehindTheFirst`, `testOpeningTheAppResumesADownloadWithNothingRunning` (1 dic 2026).

- **Con el audio en tu idioma no arrancan subtítulos completos, salvo que tú los pusiste con ese audio.** Vale para todo lo que los enciende: «Continuar» y el siguiente episodio (repiten los tuyos solo si los tocaste tú y suena el mismo audio; lo que puso el motor no cuenta como tuyo), la versión que elegiste en el título (se guarda con el audio con que la elegiste), la regla de siempre (solo los carteles) y el motor, que enciende solo los que se le piden al abrir: se le pide lo mismo que diría la regla y, sin subtítulos, se le dice siempre «ninguno». «Apagados» y los carteles también cuentan como tuyos solo si los tocaste; en otro episodio solo viaja lo tuyo. Con audio en otro idioma (japonés, francés…) la regla sabe cuál suena, y hay una sola forma de saber el idioma en todo el reproductor (`SubtitleLanguage.code`: al elegir pista, al recordar el del título y en «Continuar», que en el siguiente episodio deja el audio con que lo dejaste si el archivo lo trae, y si no tu idioma, con un solo cambio de audio; la órbita del panel usa la misma cuenta; el audio que sonó sin que lo tocaras no pasa al siguiente episodio, salvo que sea el idioma del título o el original de la obra (este solo si el título no recuerda otro audio; desde una descarga o tu OneDrive lo trae «Continuar»), y en español manda tu variante; lo guardado sin la marca, de antes o de la TV, pasa como antes); un audio sin idioma («und», «zxx», «mul», «mis») cuenta como el de Ajustes, no como extranjero, también al cambiarlo a mano (aunque antes hayas tocado otro idioma); un idioma sin código de dos letras («yue» cantonés, «fil», «haw») sí es extranjero. Solos se elige el audio de la película, nunca el descriptivo ni el de comentarios. Lo que apagas a mano no se vuelve a encender al cambiar el audio. «Solo este episodio» en un idioma decide con ese audio. Lo que pones a mano en el primer minuto pasa a la otra versión, al siguiente episodio, al volver de segundo plano y al salir y dar «Continuar», y lo que tocas mientras se decide no se pisa. La TV ya lo hacía (`_drop_full_subtitles`). `testContinueDropsSubtitlesSavedForAnotherAudioWhenTheyMatchWhatYouHear`, `testResumeSubtitlesOnlyComeBackWithTheAudioTheyWentWith`, `testSpanishAudioDoesNotStartWithSpanishSubtitles`, `testSubtitlesAskedAtLoadFollowTheSameRule`, `testContinueDoesNotBringBackSubtitlesTheEngineChose`, `testPickedVersionFromAnotherAudioDoesNotComeBackInYourLanguage`, `testYourSubtitlesWithYourAudioFollowToAnotherVersionAndTheNextEpisode`, `testLatTagIsLatinoNotLatin`, `testRuleOffDoesNotTravelToAnotherAudio`, `testOnlyThisEpisodeInSpanishDecidesWithThatAudio`, `testYourSubtitlesSurviveAReloadInTheFirstMinute`, `testSubtitlesYouTouchWhileDecidingStay`, `testForeignAudioGetsSubtitlesInYourLanguage`, `testRuleSignsDoNotTravelToTheNextEpisode`, `testRememberingSkipsChannelsAndKeepsTheVersionYouGoTo`, `testSubtitlesYouTurnedOffStayOffWhenTheAudioChanges`, `testYourSavedSubtitlesThatAreNotHereLetTheRuleDecide`, `testYourSubtitlesSurviveLeavingInTheFirstMinute`, `testAudioWithoutLanguageStartsWithoutFullSubtitles`, `testContinueWithAudioWithoutLanguageDoesNotBringBackTheEngineSubtitles`, `testUndeterminedTagsAreNoLanguage`, `testMainAudioBeforeCommentaryOrDescriptive`, `testCantoneseAudioGetsSubtitlesInYourLanguage`, `testSwitchingToAudioWithoutLanguageDoesNotTurnOnFullSubtitles`, `testContinuePicksTheMainAudioNotTheDescriptiveOne`, `testRealAudioSkipsCommentaryAndDescriptive`, `testContinueInCantoneseComesBackInCantonese`, `testSwitchingToAudioWithoutLanguageAfterEnglishDoesNotTurnOnFullSubtitles`, `testNextEpisodeInCantoneseOrJapaneseKeepsThatAudioWithYourSubtitles`, `testLastAudioInJapaneseDecidesEvenWithYourPickedVersion`, `testNextEpisodeKeepsTheAudioTrackYouLeft`, `testAudioWithoutLanguageAtLoadSoundsLikeYourSettingsNotTheTitle`, `testEveryLanguageCodeMeansTheSameEverywhere`, `testLastAudioThatIsNotInThisFileLetsYourLanguageDecideWithOneSwitch`, `testHeardLanguagesAreTheSameForThePlayerAndThePanel`, `testRememberedAudioIsALanguageTheVersionsKnow`, `testAudioYouDidNotChooseDoesNotTravelToTheNextEpisode`, `testAudioWithoutTheMarkStillTravelsLikeBefore`, `testAudioYouDidNotChooseTravelsOnlyInTheOriginalLanguage`, `testSpanishVariantYouDidNotChooseDoesNotTravel`, `testUnknownAudioForgetsTheTitleAudioOnTheTVToo`, `testOriginalDoesNotBeatTheAudioYouRememberedForTheTitle`, `testOriginalTravelsInContinueForDownloadsAndYourMedia`, `testCnOriginalIsChineseLikeACantoneseTrack`, `testPanelNamesTheAudioLikeTheVersionsAndSkipsCommentary`; con toques, `SubtitleContinueUITests`, que arranca sin nada guardado y exige los carteles (11 dic 2026, Los Simpson en latino con subtítulos en español; 13 dic 2026: «por qué me pones español con subtítulos en español como default»).
- **Lo que iOS avisa desde otro hilo no cierra la app** (4 dic 2026): Orbital se cerraba al salir del reproductor porque iOS 27 manda el aviso del giro fuera del hilo principal. Esos avisos se marcan `@Sendable` y vuelven solos al hilo principal, y también todo cierre que la app deja guardado para que otro lo llame (14 dic 2026: «Usar esta partida» cerraba la demo por `EngineLink.enMemoria`); `SystemCallbackThreadTests` lo vigila.

- **Si al reanudar el video sigue detenido, Orbital lo vuelve a pedir pronto en el mismo punto.** Una pausa posterior cancela el intento y conserva en la bitácora lo ocurrido durante la espera. Lo comprueban `testPlayThatDoesNotMoveShowsLoadingAndReloadsAtTheSamePoint` y `testPauseDuringBufferingKeepsDiagnosticsAndCancelsRecovery`.
