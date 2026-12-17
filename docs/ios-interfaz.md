# Interfaz de la app compañera de iPhone (propuesta)

> **Hoy:** el sistema visual vigente es **Proyección** — ver [`ios-proyeccion.md`](ios-proyeccion.md) (papeles con modo claro
> y oscuro, recetas de texto, catálogo de piezas y lo que vigilan las pruebas). Lo de abajo es la propuesta original.

**Arte de Explorar.** En la escena temática y los destacados de los destinos, la obra se identifica con su logo. Preferir el rótulo local. Cuando falta, admitir el logo original sobre el fotograma sin título impreso. Si tampoco hay logo, conservar el póster. VoiceOver y las filas de comparación mantienen el nombre localizado. El rótulo vectorial en español de Interestelar se incluye para que no dependa de la descarga.

**Explorar.** Mostrar una pista solo si hay otra obra accesible con un vínculo comprobado. Al seguirla debe verse la nueva escena completa y al volver debe recuperarse el cartel elegido. El recorrido se comprueba en `JourneyUITests`.

Maqueta: `docs/ios-interfaz/maqueta.html` (se abre en el navegador) y `maqueta.png`. Es una propuesta
visual con la paleta real de Orbital (`orbital/web/styles/palette.json`); los pósteres son marcadores.

## 1. Idea

La app es **Orbital en el bolsillo**: mismo grafito oscuro, el color lo pone el título enfocado, sin
mayúsculas espaciadas, español primero. **Primera versión: solo películas y series** (sin juegos), que funciona por
sí sola; lo que ves aparece en Orbital y al revés porque **la cuenta de Stremio es el eje**. Hace algo que la TV no
hace: **ver en el teléfono** (reproductor propio, descargas sin conexión).

## 2. Navegación

Cuatro pestañas abajo (cinco con Juegos), las secciones multimedia de la TV (al día el 30 nov 2026):

| Pestaña | Contenido | De dónde sale |
|---|---|---|
| Inicio | La portada, «Seguir viendo», «Decide por mí», lo que sale de tus series, sugerencias, Top 10 y Mi lista | Trakt, TMDB y tu Orbital |
| Explorar | Lo que se ve hoy, plataformas, listas y colecciones | TMDB y Trakt |
| Buscar | Buscar y la búsqueda avanzada; sin escribir, lo más popular | Cinemeta, TMDB |
| Biblioteca | Una sola pantalla de filas (BI-A, 9 dic 2026): Descargando (si algo baja), En este iPhone, Mi lista, Viendo, Vistas, Tus listas y Mi media; cada fila abre su lista completa | Local y Trakt |

Ajustes en tu foto, en la esquina derecha de Inicio (siempre a la derecha, en toda postura); el control de la TV, junto a ella.

## 3. Pantallas (ver la maqueta)

1. **Inicio** (trabajo: descubrir algo y retomar lo tuyo sin bajar): la portada con su porqué en turquesa («En tendencia
   esta semana», «Sigues viéndola», «En Mi lista»…), su logo y «Ver»; en oscuro, «Seguir viendo» encimado en su borde
   (`DS.HomeHero.overlap`); debajo, tus juegos recientes, «Decide por mí» y las filas. En el iPad y la Mac, el tablero: la
   portada con un panel a la derecha. Un vacío o un error siempre trae su siguiente paso (Top 10 sin ranking:
   «Reintentar»).
2. **Para ti**, con selector Mosaico · Listas:
   - **Mosaico**: igual al de Orbital (columnas de imágenes, la enfocada crece y enseña etiqueta, título y dato; ícono de serie o película en la esquina). **Sin juegos.**
   - **Listas**: lo más popular en Netflix, Disney+ y HBO Max en tu país (TMDB), y la **zona de Trakt** (watchlist, tus listas, viendo, recomendadas, tendencia, popular), leída a través de tu Orbital.
3. **Ficha**: Continuar, Mi lista, Descargar (serie o episodio), temporadas, episodios con estado
   (visto ✓ del bitfield de Stremio, a medias, descargado). Los episodios de una serie van de arriba abajo en el iPhone, también
   con el Duo abierto; solo el iPad y la Mac los ponen en tarjetas de lado (`testSeriesEpisodesAreAListOnIPhone`). Tocar un título sugerido (saga, «Más como esto») abre su propia ficha y «Atrás» vuelve a la de origen, en iPhone, Duo y iPad (`RelatedTitlesUITests`, con toques; `testRelatedTitlesOpenTheirOwnFicha`). Toda ficha se abre por la pila de la pestaña, nunca con `navigationDestination(item:)`: así abierta, la sugerencia B volvía a poner A encima (Fer, 5 dic 2026; `testNoTitleOpensThroughAnItemDestination`). Lo que dice la ficha (lema, «Más como esto», saga) sale en el idioma de los títulos (`TitleExtrasLanguageTests`).
4. **Fuentes**: hoja inferior con «Ver / Descargar». Solo fuentes `url` de Real-Debrid. La recomendada
   arranca sola al tocar Continuar; esta hoja es para elegir otra.
5. **Descargas**: espacio usado, cola, listas para ver sin conexión, «reponer el siguiente».
7. **Reproductor** (horizontal): toque muestra controles, doble toque ±10 s, arrastre busca, panel único de
   audio y subtítulos (se recuerda por serie), menú ⋯ con «Otra fuente» y **«Abrir en Infuse»**,
   «Siguiente episodio» con cuenta atrás en los créditos.

## 4. Sistema de diseño en Swift (la regla «nada se crea suelto», también aquí)

- Paquete `OrbitalDesign` con **tokens**: `Palette` (los mismos valores de `palette.json`), `Space`,
  `Radius`, `Font` (escala de Orbital sobre Dynamic Type, equivale a «Tamaño del texto»), `Motion`
  (duración y curva; respeta «Reducir movimiento»).
- **Catálogo de piezas** (equivalencia con Orbital): `Chip`, `Badge`, `ProgressBar`, `SectionHead`,
  `PosterCard` (`card`), `FeatureHero` (`tiles`), `EpisodeRow`, `SourceRow` (`sources`), `DownloadRow`,
  `Sheet` (`sheet`), `Toast`, `StatusPill`, `PlayerControls`, `TrackPanel`. Una pantalla solo se arma con
  estas piezas; si falta una, se añade al catálogo.
- **Prueba automática** (`swift test`): los valores de `Palette` coinciden con `palette.json` (misma idea
  que la prueba que ya existe entre `tokens.css` y `player_ui.py`), y ningún archivo de pantalla escribe un
  color, tamaño o duración a mano.
  **Un valor, un nombre** (DS-1 a DS-3, Fernando, 7 dic 2026): al tocar, todo se hunde con la misma escala
  (`DS.Press.soft/base/firm`) y lo elegido crece con `DS.Lift.sm/md`; las animaciones duran lo de `DS.Motion` /
  `DesignTokens.Motion` (una duración igual a un token se escribe con el token; una coreografía con rebote propio va en
  `allowedTimings` con su motivo); las esquinas son por papel: `DS.Radius.card` (8) para pósters, tarjetas y entradas y
  `DS.Radius.sheet` (16) para hojas y arte grande (xs…xxl quedan como alias de `design/tokens.json`, que comparte la TV).
  Antes había ocho «al presionar», duraciones repetidas con otro nombre y pósters con `sm` o `md` al azar.
  `DesignRulesTests+Press`, `+Timing` (`testLasDuracionesSalenDeDesignTokens`, `testUnValorUnNombre`) y `+Radius` lo vigilan.
- El fondo toma el tono del título (como `--art-tint`), calculado del póster.
- **Bordes** (I12, revisión del 10 nov 2026): todo cambio de interfaz se mira en tres condiciones antes de darlo por
  hecho: el iPhone grande normal, el iPhone SE, y el SE con letra de accesibilidad grande en modo claro. Nada cortado
  ni encimado, nada pegado a la orilla (el margen es `DS.Space.gutter`; los botones de arriba nunca quedan pegados a la
  orilla de arriba: sin barra de estado, como en el reproductor y el juego, su aire se cuenta desde la pantalla y no solo
  desde el área segura, `DS.PlayerPanel.topEdge` con `TopBarInset`, Fer, 14 dic 2026, en el Duo abierto de pie; lo vigila
  `testLosBotonesDeArribaNuncaQuedanPegadosALaOrilla`), los íconos dentro de su círculo y el texto en
  AA (4.5:1) también en claro. `ios/scripts/bordes.sh <udid-grande> <udid-se>` toma las pantallas principales en
  las tres y deja las capturas en `/tmp/orbital-bordes`. Lo que no cabe se reacomoda con `ViewThatFits` (de títulos con
  íconos a solo títulos y, al final, solo íconos) o se topa con `dynamicTypeSize` y el visor de contenido grande; nunca
  con un tamaño fijo. Un estado vacío va arriba, donde empezaría la lista, no al centro.
  En el control (14 dic 2026), con letra muy grande una tecla deja solo su ícono si el nombre ya no cabe (VoiceOver y mantener
  el dedo lo dicen) y la pista de «Dile a Orbital» pasa a dos renglones; `DesignRulesTests+RemoteKeys` lo vigila.
- **Capturas con banderas o íconos** (revisión 2 del 11 nov 2026): se toman en un simulador **sin adelgazar** (sin simslim)
  con el sistema más nuevo, que se crea para eso y se borra al terminar. El simulador adelgazado no trae los emojis de color
  ni todas las fuentes de símbolos: las banderas salen como «?» en un cuadro y parecen un error de la app cuando no lo son.
  Los simuladores del proyecto (adelgazados) sirven para todo lo demás.
- **Después de tocar `TitleView*`** (la ficha): correr `ios/scripts/abrir-fichas.sh <Orbital.app> <udid>` en Debug y en
  Release: abre la ficha de una película y la de una serie y dice si la app se cerró (el cierre de `oneColumnLayout` del
  11 nov solo salía al abrir una ficha; las pruebas de lógica no lo ven).
- **Instalar en el iPhone** (revisión del 11 nov 2026): `ios/scripts/instalar-iphone.sh [udid] [ultra|plus|orbital]` compila
  Release para el iPhone conectado con el número `git rev-list --count HEAD`, firma con el equipo del proyecto, instala con
  `xcrun devicectl device install app`, guarda los dSYM con `guardar-dsym.sh` y dice el número de compilación. Sin udid usa
  el primer iPhone conectado. Respeta el tope de 2 compilaciones a la vez y usa `/tmp/dd-orbital-release`.
- **Repintado** (V9, revisión del 10 nov 2026): `ios/scripts/medir-repintado.sh <udid> [Orbital.app]` abre Inicio, una ficha
  de película, una de serie y el reproductor con la demostración y `-perf-bodies` (solo Debug), y dice cuántas veces se
  evaluó el `body` de cada pantalla. Se corre antes y después de tocar cómo avisan los modelos: menos es mejor, y nada
  debe dejar de actualizarse. Los modelos que avisan por propiedad usan `@Tracked` (`OrbitalModels/ObservableModel.swift`).

### Aire parejo (11 nov 2026)

Fernando: «"Guardar / Viendo" como que tiene muy poco espacio abajo… establecer una regla para que ya no vuelva a pasar».

- **Todo contenedor con fondo** (tarjeta, botón, cápsula, hoja) tiene **el mismo aire arriba y abajo** de su contenido, y
  ese aire sale de un token (`DS.Space.*` o el de su pieza), nunca de un número suelto. Se escribe con un solo
  `padding(.vertical, …)` (o `padding(…)`), no con un `.top` y un `.bottom` distintos.
- **Entre secciones y entre listas el aire es siempre el mismo token, sin sumas a mano** (Fernando, 7 dic 2026: las listas de
  Explorar e Inicio «muy juntas»). Todo stack que abre con un rótulo (`DSSectionHead`, `DSChapterHead`) separa con
  `DS.Layout` (8 del rótulo a lo suyo, 24 entre listas, 32 entre secciones); una fila con fondo lo dibuja hacia fuera
  (`DS.Collections.ambientBleed`) en vez de sumar relleno al hueco; una fila que va más cerca de la de arriba (en Inicio,
  «Seguir viendo» bajo la portada) va con ella en un bloque sin aire propio y usa su token directo, nunca restando el del
  stack. Una pieza que puede quedar vacía (la saga, «Retoma tus series», «Llega pronto») vacía no existe: un bloque vacío
  también recibe su aire y el hueco sale doble (Fer, 14 dic 2026: «encima de "Para hoy" hay mucho espacio»), y un `Group`
  vacío no existe, así que su `.task` no corre (el momento de Explorar). Su carga la pide la pantalla, una vez por turno, y
  «Retoma» abre con su copia guardada (15 dic 2026). `DesignRulesTests.testEverySectionStackUsesTheLayoutRhythm`.
- **Si el contenido puede tener un renglón más** (un nombre que parte en dos), el contenedor lo contempla: crece con su aire
  intacto (alto *mínimo*, no fijo).
- **Tarjeta de acción** (ícono + nombre, **en un solo renglón**): una sola pieza, `ActionTileLabel` (`Design/TitleActions.swift`),
  con sus medidas en `DS.ActionTile` (relleno vertical, alto mínimo y caja del ícono, que crece con la letra). La usan la
  ficha (Guardar, Descargar, Vista, Tráiler), «Mi media» y las teclas del control (`style: .key`). Las filas de teclas llevan
  `fixedSize(horizontal: false, vertical: true)` para que sus teclas midan lo mismo.
  El nombre **nunca toca la orilla** de su tarjeta: lleva aire a los lados (`DS.Space.s1`) en todos sus estilos; si con
  letra grande los cuatro ya no caben así, la fila de la ficha pasa a 2×2 (12 nov 2026, «Guardada» y «Descargar» tocaban
  la orilla en el SE con letra XXXL). El nombre no se encoge a medias: en una fila, todas las tarjetas miden lo mismo
  (`ActionTileRow`, el ancho del nombre más largo), nunca un `HStack` que reparte según cada nombre.
- **Sin renglón de estado** (F1, 12 nov 2026; antes «Guardar» llevaba «Viendo» abajo y la fila lo reservaba, y Descargar y
  Tráiler quedaban con un hueco: «descargar y tráiler tiene mucho espacio vacío abajo»): el estado lo dicen el nombre y el
  ícono («Guardada» con el marcador lleno, «Vista» en verde, el anillo de la descarga) y el detalle va al tocar.
- Lo cuidan `DesignRulesTests+Air.swift`: que la ficha, «Mi media» y el control usen la pieza; que sus medidas no se usen
  fuera de ella; que la pieza tenga un solo relleno vertical y un solo renglón; y que ningún contenedor con fondo de
  `ios/App/Sources/Design` tenga distinto relleno arriba que abajo sin `ds-exception: <motivo>`.
- Se comprueba en las capturas, midiendo: del borde de la tarjeta a lo primero que se ve, arriba y abajo (±1 pt), en el
  iPhone grande, el SE y el SE con accessibility-large en claro (`ios/scripts/bordes.sh`, pantalla `ficha-viendo`).

### Sin barrita al deslizar (11 dic 2026)

En el iPhone y el iPad no sale la barrita gris a la derecha al subir y bajar: la app no la necesita. La raíz la apaga para
todas las listas y hojas, y ninguna pantalla la vuelve a prender (en la Mac se queda, ahí sirve con el ratón).
`DesignRulesTests.testNoScrollBar` lo vigila.

### Lo que le queda a la pantalla (11 nov 2026)

En el iPad (acostado, o el de 13" de pie) y en la Mac el control de la TV se abre como panel a la derecha y las pestañas se
angostan. Inicio medía su página con `containerRelativeFrame` y su portada con la ventana: con el panel abierto la página
salía ~20 pt más ancha, recorrida a la izquierda y cortada de los dos lados.

- **Regla:** todo lo que va dentro de las pestañas toma su ancho de la columna (`WindowMetrics.column`, sin el panel), nunca de
  la ventana (`WindowMetrics.size`) ni de `containerRelativeFrame` (al ScrollView de una pestaña el panel le llega como margen
  seguro y lo cuenta). Medir el ScrollView tampoco sirve: con el panel crece con lo que tiene adentro.
- La columna la miden las pestañas (`.tracksColumnSize()` en `RootView`, antes del `.inspector`): su ancho sin los márgenes de
  los lados (el panel), su alto con los de arriba y abajo.
- Lo que de verdad depende de la ventana (decidir si hay panel, una hoja que flota encima, el reproductor a pantalla completa)
  o un `containerRelativeFrame` que mide su propia fila (un carrusel, la barra de arriba) lleva `ds-exception: <motivo>`.
- Lo cuida `DesignRulesTests+Column.swift`. Se comprueba con capturas con el control abierto y cerrado: `-demo-open
  remote-idle` en «Orbital QA iPad 13» de pie (ventana de 1032: ya sale el panel) y en «Orbital QA iPad» acostado;
  `-demo-sidebar` (solo Debug) abre la barra lateral.
- En el iPhone Duo, la barra de pestañas va abajo y la hora arriba, como en cualquier iPhone, en vez de la franja al costado
  que pone iOS (LD1-B, 27 nov 2026, `Platform/DuoBars.swift`). `-demo-duo-bars-side` (solo Debug) deja la franja para comparar.
- En el Duo, Inicio va en el renglón de la hora: el logo completo a la izquierda; el control y tu foto (los ajustes), a la
  derecha, junto a la hora. Con el Duo abierto, de pie y acostado, las pestañas mantienen ambos botones juntos al extremo del sistema
  (Fernando, 16 dic 2026), en la misma línea del logo y la hora incluso cuando se reproduce algo en la TV. El grupo recupera parte del margen nativo junto al reloj para quedar más cerca del extremo derecho (`duoHeaderEdge`). En otras posturas se conserva el margen normal (antes LD2-B los
  ponía a la izquierda porque iOS los escondía en «…»; ahora van con prioridad alta, `keepsVisible`). El filtro de Inicio va recogido en la esquina de arriba de la portada, a la distancia del texto de la portada (HB1-B); desde el 27 nov así en todo iPhone, no solo en el Duo («que sea lo más posible la misma aplicación»). En el iPad y la Mac sigue en el renglón de arriba. La portada es más baja (`aspectShortPhone`) y va al centro (`artCentered`). Con el Duo abierto la portada se recorta por abajo, nunca las cabezas, y llega entera arriba, sin bajarse ni desvanecerse: empieza bajo la barra, no detrás, y eso dejaba un hueco (13 dic 2026); los puntos y ‹ › van dentro de la portada, a la derecha y a la altura de «Ver», sin renglón propio ni huecos (en la Mac siguen abajo, donde el clic no se lo queda la portada). La ficha sigue al centro (11 dic 2026; lo cuida `testWideHomeCarouselIsCentered`). Solo cuando
  `WindowMetrics.shortPhone`: en el 17 Pro no cambia nada. En la ficha, el arte cede hasta `heroAspectMaxShortPhone` para que los
  mosaicos (Guardar, Descargar, Vista, Tráiler) queden sobre las pestañas y sobre «¿Qué tal…?», que también se resta del lugar libre.
  Una hoja no tapa la hora: con una hoja abierta, la hora baja junto a la cámara, así que toda hoja a la medida topa en
  `DS.Sheet.maxShare` (más bajo en el Duo) y lo que no cabe abre completa, con su renglón junto a la hora. El tope se pide
  con `DS.Sheet.maxHeight`, que ya resta lo que iOS suma abajo, y toda hoja a la medida lo respeta y se desliza si no cabe
  (29 nov 2026: «Versión» subía 40 pt de más; «Guardar en…» con muchas listas se cortaba). En una pantalla así de bajita
  el dibujo de cada página de la guía se achica (`guideArt`): el título y lo que se lee no quedan bajo los botones.
  Lo cuidan `DuoHomeBarUITests` y `DesignRulesTests+DuoHome`.
- **El pliegue solo se aparta a medio abrir** (Fernando, 1 dic 2026: «no metas el espacio del pliegue»; la guía de Apple del
  Duo dice lo mismo). Abierto del todo, acostado o de pie, la pantalla de adentro se usa entera, como un iPad: sin mitades, sin
  portada que termina antes del pliegue, sin «Seguir viendo» bajado y sin hojas en la mitad derecha. El pliegue lo da el
  sistema (`WindowMetrics.fold`, solo el activo, iOS 27.1) y se pregunta por `foldActive`, `foldAcross` (sobre la mesa) o
  `foldSideways` (de lado); nunca «Duo abierto de pie». Todo lo de abajo sobre mitades y pliegue vale **solo a medio abrir**.
  Lo que no es aire para el pliegue sigue con el Duo abierto (el encabezado en el renglón de la hora, el control y la ficha en
  la mitad derecha). Juegos también (4 dic 2026: «una sola columna que se hace ancha y no dos»): en el Duo la portada y la ficha de un juego son una columna, como Inicio y las películas. Lo cuida `DesignRulesTests.testTheFoldOnlyGetsRoomWhenHalfOpen`.
- Una sola ficha (4 dic 2026): la de un juego se arma como la de una película: arte en tarjeta (de orilla a orilla en oscuro), el botón principal a lo ancho, de qué trata justo debajo, la tarjeta «Tu partida» (la única puerta a tus partidas, también en un juego que sigue en la TV) y una fila de mosaicos (Favorito, Ajustes para jugar, Más con «Abrir en …» y OneDrive, En el iPhone o Bajar; JL-B, 15 dic 2026) antes de los detalles; sin botones redondos sueltos. «Juegos en tu iPhone» vive en el cuerpo de la portada, no arriba junto a los ajustes. Lo cuida `testTheFoldOnlyGetsRoomWhenHalfOpen`.
  Y el botón principal de una ficha («Jugar», «Ver») se ve al abrirla, arriba de la barra y de la tira de lo que se juega, también en el Duo abierto y acostado (7 dic 2026: ahí la portada se come el alto); en el Duo abierto, de pie y acostado, la ficha de un juego va al centro en la columna de la ficha ancha: el nombre, los datos, el botón principal y lo de abajo (8 dic 2026; acostado a la izquierda dejaba media pantalla vacía). Lo cuidan `DuoOpenUITests.testThePlayButtonOfAGameSitsAboveTheBar`, `testTheGameHeadIsCenteredLikeAMovieStanding` y `testTheGameHeadIsCenteredLyingDown`.
- Controles de vidrio (4 dic 2026; JC-B, 15 dic 2026): los controles de los juegos (GBA, GB/GBC, DS, Xbox y GameCube) son un solo vidrio; todo lo que se ve de un control se puede tocar y se enciende al tocarlo. De pie se sienten como la consola en la mano: la zona de los botones toma el color del cuerpo de cada consola (en el Duo abierto, una franja más baja; las pantallas del juego nunca se tapan) y encima van los mismos botones de vidrio con relieve (sombra suave abajo, la cruceta de una pieza sin flechas, Start y Select redondos con su nombre abajo). Acostado no hay cuerpo: el vidrio flota sobre el juego, y solo ahí cuenta «Qué tanto se ven». Los lugares de toque no cambian. Lo cuida `ControlDeVidrioTests` (arma la piel y mide su color), y el armador de la piel se niega si un botón se ve fuera de su toque.
- A medio abrir, ningún texto ni botón cruza el pliegue (≈ 40 pt en medio; `WindowMetrics.foldWidth`, `duoHalf`); el arte
  sí, sin franja vacía (FD1-B, Fernando, 30 nov 2026: las filas y cuadrículas corren como en el iPad, `DS.Fold.seam`).
  Por eso el nombre bajo un póster que toca el pliegue se recorre hasta salir de él (`DS.Fold.textInsets`, lo mide la
  portada misma), las filas de pósters y de listas llenan cada mitad (`DS.Fold.cardWidth`) y el título de una pestaña, al
  deslizar, se queda a la izquierda (`dsTabTitle`): centrado caía en la bisagra. El selector (Mi lista · Viendo · Vistas ·
  Listas) cabe en la mitad izquierda (`DS.Fold.half`): «Listas» caía en el pliegue.
  Acostado, la ficha se parte en dos columnas: lo que se hace termina antes del pliegue y la sinopsis empieza después
  (DU2-B); el control de la TV ocupa la mitad derecha y lo de la izquierda se sigue usando (DU4-A, `duoHalfPanel`; el
  inspector del sistema ahí oscurece la otra mitad). A medio abrir, el video sube a la mitad de arriba (DU5-A,
  `duoTableCenter`). De pie, la mitad de arriba es para ver y la de abajo para hacer: en Inicio la portada termina antes del
  pliegue y «Seguir viendo» empieza después; en la ficha (la de una columna), el arte arriba y los datos y «Continuar» abajo
  (`duoStand`, `duoFoldTop`). Acostado, Inicio es la portada de siempre a todo lo ancho, con su texto y «Ver» en la mitad
  izquierda y los puntos al centro, y «Seguir viendo» en pares, uno por mitad (IA1-A, `HomeBoard.duo`; ya no es tablero). Acostado, tocar un póster abre su ficha a pantalla completa, como de pie
  (Fernando, 1 dic 2026: en la mitad derecha «se abre como si fuera otra aplicación»; quita DX1); el control sí va en la mitad derecha. De pie o sobre la mesa, «Decide por mí» enseña
  los tres carteles arriba del pliegue y sus datos y botones abajo, junto al pulgar (DX3, `duoTable`). Abierto y acostado, la pantalla es baja: una hoja
  achica su arte antes de dejar un botón fuera de la pantalla (`bookTrioWidth`). Con el control abierto a la derecha, un cartel se arrastra
  hasta él y empieza en la TV (DX2); el botón «Ver en la TV» de la ficha sigue igual. La bienvenida y los pasos de la guía, acostados, van en
  dos mitades: lo que se ve a la izquierda y los botones a la derecha (antes los botones tapaban el texto); toda pantalla que
  se parte así usa la pieza común `FoldHalves`, nunca su propio `HStack`. Acostado, toda hoja (Versión, Filtros, Guardar…) se
  abre en la mitad derecha, como el control, y no centrada encima del pliegue (`appSheet`, `DuoSideSheet`); desde iOS 27 la pone ahí el sistema (`sheetAside`), en iOS 26 nuestro panel; tocar la
  izquierda la cierra. «Listo» y «Guardar» van en `.confirm`: fijos arriba a la derecha, nunca al «…». Lo que «empieza después del pliegue» se mide con la hoja
  ya asentada, no mientras sube.
  Toda cuadrícula a lo ancho (Buscar, Biblioteca, tus listas, los canales, los resultados) va en columnas pares, la mitad en
  cada pantalla y el pliegue en el espacio normal entre las dos de en medio (`DS.Fold`, sin hueco de más); dos tarjetas lado a lado, una por pantalla. Las filas que
  se deslizan también: en reposo, el pliegue cae entre dos tarjetas (dos por mitad, `DS.Fold.cardWidth` y `DS.Fold.pause`), y
  una tarjeta a lo ancho deja lo suyo en una mitad y lo que acompaña en la otra («Decide por mí»: el abanico y el nombre a la
  izquierda, la tira después del pliegue; nunca una mitad vacía). De pie, la mitad de arriba nunca queda vacía: el control de
  la TV enseña ahí lo que suena (`DuoNowArt`). Abierto, el
  logo, el control y tu foto van en el renglón de la hora, como cerrado (Fernando, 30 nov 2026: «si no siento que se
  desperdicia espacio»). Solo en el Duo: el 17 Pro y el iPad no cambian. Lo cuidan `DuoOpenUITests` y
  `DesignRulesTests+Fold` (30 nov 2026).

### Lo que se desplaza a lo ancho (13 nov 2026)

Fernando, de «Día por día» en «Lo que ves»: «aparece como rota, o sea, no se ve completa, tienes que darle a la derecha cuando
la abres». El mapa abría en el extremo equivocado (`defaultScrollAnchor(.trailing)` con una lista perezosa y con el historial
que llega después de abrir) y cortaba una semana a la mitad en la orilla.

**El mapa de «Día por día» pinta por niveles y solo con fechas de verdad** (Fernando, 14 nov 2026: «se traba… no te está poniendo más fuerte los días que ves más»). Lo marcado «No sé cuándo» Trakt lo guarda en 1970: no entra al mapa, que llega a lo más tres años atrás. El tono va en tres niveles por tercios de tus días (`WatchingHeat.levels`), nunca contra el día más grande: un maratón no apaga el resto. Lo cuida `WatchingHeatTests`.

- **Regla: lo que se desplaza a lo ancho abre mostrando lo importante completo, y dice que hay más.** Lo importante es lo de
  hoy (o lo elegido); «completo» es sin una columna o tarjeta a medias en la orilla de la columna; «dice que hay más» es un
  desvanecido en la orilla de lo que queda atrás (o la tarjeta que se asoma en un carrusel de orilla a orilla).
  **El desvanecido solo avisa que hay más** (7 dic 2026, el marco de los momentos desvanecía la última película aunque todas
  cabían): aparece en una orilla solo si de ese lado queda algo por deslizar; nunca va fijo. Al llegar al último, la orilla
  derecha queda limpia y la flecha › se apaga: el final se mide con lo que se ve (`ScrollGeometry.across`), no con
  `containerSize` ni con `visibleRect.maxX` contra `contentSize`, que no cuentan los márgenes (11 dic 2026, el Top 10 con el Duo abierto; luego el reparto y las temporadas). Lo vigilan
  `testHorizontalFadesOnlyWhenThereIsMore` y `testRowsKnowWhereTheyEnd`; en la TV, `home__viewport--more`.
  **Lo mismo con el arte: se desvanece solo donde sigue detrás de algo, una vez por orilla y sin llegar a las caras** (11 dic
  2026, Fer en Duna: «el fade out empieza muy abajo»; 13 dic: «se queda un espacio vacío entre el póster y la parte de
  arriba»). Si arriba no hay nada detrás (una tarjeta, la portada del Duo que empieza bajo la barra), el arte llega entero a
  su orilla; donde sí pasa detrás, la orilla la pone el marco, una vez; la imagen nunca suma la suya. Lo vigila
  `testArtEdgesFadeOnceFromTheirFrame`.
- En las entradas horizontales de Explorar, el emblema, el nombre y la flecha quedan centrados entre los botones flotantes al desplazar la página.
- **Regla: ninguna tarjeta de Explorar va en gris** (23 nov 2026, «Esta semana»: «se ven todos grises en comparación a los demás»). Toda tarjeta de colección lleva el color y el ícono de su tema, como Temporadas y Géneros; una lista de «Esta semana» lo dice en la tabla («art») y, si falta, toma uno fijo según su id. Lo vigila `testCadaListaTieneSuIconoYExiste`; en la TV, `tests/web/curation.test.mjs` («ninguna lista de «Esta semana» va en gris»).
- **Regla: en la Mac, un botón se lee aunque la ventana esté atrás** (10 dic 2026: «Ver» y «Empezar» casi desaparecían). El botón principal (`dsPrimaryButton`) y la temporada elegida ponen su letra del color del texto cuando la ventana no está al frente. Lo vigila `testPrimaryButtonsReadInABackWindow`.
- **Regla: lo que va dentro de una tarjeta no se sale de ella** (22 nov 2026, en la Mac: «Lo nuevo de lo tuyo» se salía del
  panel por los dos lados y los pósters de «Por lo que viste» pasaban la orilla de su tarjeta). Cada fila dice hasta dónde
  llega: `.rowEdge(.bleeds)` la suelta, que en el iPhone llega a la orilla de la pantalla y en ventana ancha (iPad, Mac) termina en
  el mismo margen que todo lo demás, con un desvanecido ancho (`DS.Size.rowFade`) que dice que hay más; `.rowEdge(.inCard)` la
  que va en una tarjeta o un panel. El margen de cada fila va por dentro del desplazamiento (`contentMargins`), nunca como
  relleno de afuera (con los dos, Colecciones empezaba más adentro que todo lo demás). El corte solo esconde lo que ya pasó: al inicio de una fila no hay corte a la izquierda (se comía el «1» de «Lo que más
  viste»), y una fila que lleva su margen como relleno de adentro también termina en el margen de la ventana. Lo mismo en
  una cuadrícula: un puesto cabe con su número (`DS.Poster.rankedWideMin`; en el Top de un género el póster tapaba la cifra
  de al lado), lo vigila `testRankedGridsMakeRoomForTheirNumber`. Lo vigilan `testRowsSayWhereTheyEnd` y `testHorizontalRowsDoNotClipWhatGrows`.
- **Una acción, un botón:** una fila que termina con su tarjeta de añadir («Añadir canal») no repite el «+» en su
  encabezado (`testRowsDoNotRepeatTheirAddButton`).
- Los mapas de semanas son una pieza, `DSWeekStrip` (`Design/WeekStrip.swift`, medidas en `DS.WeekStrip`): las casillas salen
  del ancho que le queda (`WindowMetrics.column`), caben semanas enteras, abre en la de hoy por su id (también cuando llega
  más historial), se detiene por semanas, desvanece lo de atrás y, si todo cabe (iPad, Mac), no se desliza. Arriba, el mes
  abreviado («oct», el año en enero); a la izquierda, L, X, V y D (14 nov 2026); hoy con borde; debajo, «Hoy» y «Menos ▢▢▢▢ Más».
- **Gráficas: una gráfica, un color; el nombre y el valor en el mismo renglón.** Para comparar pocas categorías, barras de
  mayor a menor (no dona ni pastel); se ven cinco y el resto va en «Otros», en gris. El color es el azul del mapa
  (`DS.orbitalBlue`); el largo dice cuánto. VoiceOver lee «Comedia, 34 %».
- Lo cuida `DesignRulesTests+Strips.swift`. En la TV: el registro de paridad dice qué pasa allá.

### Una parte que rota nunca se queda vacía si alguna candidata trae algo (8 dic 2026)

Fer, el 8 dic: en Explorar no salía ninguna lista de Navidad. Lo que rota por turno (Temporada, «Para hoy», Descubre y el
momento) elige en el orden del motor entre las candidatas que traen algo sin ver: la que no cargó (sin red, sin Trakt), la que
ya viste toda o la que se quedó sin nada porque una de arriba ya enseña lo suyo, cede su lugar a la siguiente. Se quita lo que
no va antes de recortar, nunca después. Igual en la TV. Lo cuidan los casos con `filled` de
`tests/fixtures/motor/explorar-sin-repetir.json` (pytest, swift test y node) y
`test_explore_season_falls_to_the_next_when_the_turns_one_is_empty`.

Al tocar el mosaico en Explorar, la portada entrega sus pósters una sola vez al terminar de enderezarse. Si la bienvenida ya la está enderezando, el toque deja que termine ese mismo giro sin cortarlo ni replegar la portada (testMosaicWaitsForTheWallToSettleAndHintCannotFoldIt).

### Un panel alto no deja el fondo vacío (11 nov 2026)

Fernando, sobre el control de la TV abierto como columna a la derecha del iPad: «no tiene caso tener todo ese espacio vacío
abajo». Decidió «Vamos con CT2»: **arriba lo que suena, abajo el control**. Solo el iPad: la Mac no tiene control de la TV, el
iPhone conserva su hoja de dos alturas y en la TV no aplica.

- **Lo fijo se ancla abajo y lo de arriba informa.** En el panel (`RemoteSheet+Panel.swift`), el control va junto al borde de
  abajo en el orden de siempre: voz, volumen, secciones, el pad, Atrás · Más, −5 · Inicio · Menú · Buscar · +5 y
  «Escribir en la TV». Arriba, lo que hay en la tele: lo que suena (`RemoteNowHeader`: póster, nombre, «T1 E3 · quedan 27 min»
  y «Seguir aquí»; debajo la barra, ±10, pausa, subtítulos y audio de `playerDeck`) o, en reposo, tus «Seguir viendo» (los de
  Inicio, `RemoteSendRow`) para mandarlos a la tele con un toque («Ver en la TV»). Sin nada a medias, las frases de la voz del
  momento (`RemoteHintRow`).
- **Lo que sobra lo absorbe una pieza que sirve** (el pad, `navigation(growing: true)`), nunca un `Spacer` ni un hueco: el
  contenido mide al menos el alto del panel. Si no cabe (iPad chico acostado, letra grande), el panel se desliza.
- **Abajo, el mismo margen que a los lados**, también en la hoja completa del Duo abierto: el lugar de la barrita de inicio es
  del control (Fer, 11 dic 2026: «el espacio abajo en la tarjeta del control»; quedaban ~41–50 pt abajo contra 16 a los lados).
- De reposo a sonando solo cambia lo de arriba con un fundido (`DS.Motion.smooth`); el control de abajo no se mueve.
- No es desprendible ni flotante (Fernando lo descartó).
- Lo cuida `DesignRulesTests+Panel.swift`.

### El control dice qué tan al día está (CT-C, 14 dic 2026)

Fer eligió CT-C «Según la tele» («Vamos a hacer de acuerdo a tu recomendación»), tras «a veces no refleja la pantalla y a
veces se traba» y «los controles aparecen los dos como conectados cuando no lo están».

- **Lo que el iPhone enseña de la TV nunca se ve más vivo de lo que es.** Arriba del control (hoja y panel) va siempre la
  línea `RemoteLinkLine`, armada de `TVNowModel.link`, con el estado primero:
  - Al día dice solo lo que hay («Reproduciendo en la TV»), sin «Al día» (15 dic 2026: «no se entiende eso del día, mejor
    quítalo»): solo con una respuesta de /now (o de una orden del reproductor) pedida después de activar. Al volver a la
    app o abrir el control, el mismo texto se recorre con una luz mientras se pone al día (`dsLoadingSheen`; con «Reducir
    movimiento», tenue), sin «Poniéndose al día…» ni ruedita; el «recibido» de una tecla no cuenta.
  - «Sin noticias de la TV hace 9 s»: no se quita con una respuesta suelta, y saca el pad básico abajo.
  - Caída: qué tramo falló, con «Intentar ya».
  - Una tecla que la TV no tomó: a dónde fue, en palabras.
  - Mientras se pone al día la hoja no cambia de alto (15 dic 2026, «le dan ahí ataques de crecimiento»): al
    quedar al día toma su alto una sola vez (`RemoteSheet.holdsHeight`). Desde el dock abre a su altura medida
    y, si eliges el pad, al volver de un menú de la TV sigues con el pad hasta que tú vuelvas a los botones.
  - Sin puntito cuando todo va bien (15 dic 2026, «no me encanta el puntito»): el punto ámbar o rojo sale solo cuando hay algo
    que avisar, después del texto, para que el texto no se mueva.
- Un control de juego que la TV no oye va atenuado, y «wired» no se pinta como cable (puede ser el receptor USB).
- El control cambia solo según `TVNowModel.mode`. Con un juego abierto, aunque esté en pausa, siempre está «Cerrar».
- Lo que no llegó no se amontona (`maxQueuedKeys`).
- Lo que la TV anuncia (lotes con `seq`, espera larga, `rev`, red de casa) se usa solo si lo anuncia (`TVNowModel+Wire`).
- Con la TV en reposo, la hoja del control del iPhone no repite «Seguir viendo»: ya está en Inicio (Fer, 14 dic 2026: «quítalo
  del control, ya está en Inicio»). El panel del iPad lo conserva arriba (CT2). `testRemoteKeepsTheKeyboardAndCanCloseAGame`.
- Una tecla del control se llama como la nombra la TV en esa pantalla (las de saltar: «Grupo», «Otra consola»…; sin leyenda,
  «5 títulos», CF-A), y VoiceOver y el aviso de «no llegó» dicen ese mismo nombre (viendo una serie, «Episodio anterior»).
  Todo lo que la TV pone en su pie tiene su inglés en el catálogo (`TV_LEGENDS`, `tests/test_leyendas_tv_catalogo.py`).
  Quitar la pausa siempre es «Seguir viendo», en el control, la tarjeta y la Actividad en vivo de la TV y el reproductor
  del iPhone; nunca «Continuar». `testTheRowJumpKeysSayWhatTheTVSays`, `testResumeAlwaysSaysKeepWatching` y
  `TVNowRefusalLineTests`.
- El control pregunta al ritmo de lo que contesta la TV: sin la espera larga (o si la TV contesta de inmediato), al ritmo
  normal; nunca en ráfaga. Otra conexión olvida el `rev` y la red de casa de la anterior.
- Una tecla vieja tira la fila entera: no llega una parte, ni tarde.
- El pase de casa sale solo hacia una dirección que contestó `/hola` de esta TV, sin seguir redirecciones; se vuelve a
  probar al activar y al cambiar de red.
- Lo cuidan `DesignRulesTests.testTheRemoteSaysHowFreshItIs`, `TVNowLinkTests`, `TVNowWireTests` y `RemoteSegunLaTeleUITests`.

### La versión vive en el botón (11 nov 2026)

Fernando, al ver tres opciones construidas en real: «Vamos L3». Antes el renglón «🇲🇽 Español · 1080p ›» iba suelto a la
izquierda, entre el avance y las tarjetas, y «rompe simetría».

- **En la ficha, el idioma y la calidad se eligen desde la zona derecha del botón principal** («Ver», «Continuar T2 E5»):
  el botón va partido (`SplitPlayButton`, `Design/SplitPlayButton.swift`, medidas en `DS.SplitPlay`). La izquierda, la
  mayor, reproduce; la derecha, más angosta, dice «🇲🇽 1080p ⌄» y abre «Versión». Cada lado se hunde por su cuenta.
- **Cada acción se centra en su zona** (16 dic 2026). El triángulo y «Ver T1 E1» se centran juntos entre el borde y la división.
  La versión conserva su propio centro. Si falta espacio, se compacta la versión.
- **Idioma y calidad**. Reservar la calidad para el dato publicado, sin convertir un dato ausente en SD. Distinguir idioma
  desconocido, sugerido y comprobado. Mantener el mismo orden y tipografía en la ficha y en el reproductor.
- **Elegir una versión no la reproduce** (26 nov 2026): queda elegida, el botón la dice y «Ver» o «En la TV» la usan.
  Solo el «⋯» de otro episodio arranca al elegir (`DesignRulesTests.testChoosingAVersionDoesNotPlay`).
- **No existe un renglón de versión aparte.** Lo que queda bajo el botón: la línea del avance (barra, «quedan 20 min» y ↺,
  R1) y un aviso que solo informa («Sin versiones por ahora», «Sin conexión», lo de un pedido a la nube).
- **El botón va entero** cuando no hay versión que elegir: sin versiones, sin red, Real-Debrid con su propio botón
  («Pedir a la nube», un pedido en camino) o la versión Orbital, que no trae «Versión» (`instantStreams`).
- **Mientras se busca**, la zona derecha va en gris con la forma y el ancho que tendrá: el botón no cambia de ancho cuando
  llega. Si el nombre del botón no cabe en un renglón (SE, letra grande), la derecha se queda con la bandera y la flechita;
  el nombre nunca se corta.
- VoiceOver: «Versión: Español, 1080p. Cambiar». La ficha ancha del iPad y la Mac usa el mismo botón.
- Lo cuidan `DesignRulesTests+Version.swift`: `title-sources` solo en la pieza, `ContinueAction` sin otro selector, la
  ficha abre «Versión» solo por puertas conocidas (cada una con su porqué), y la pieza con su token y aire parejo.

### La dirección de un complemento se arma con `addonURL` (13 nov 2026)

Fernando: «sigue sin aparecer» el latino de Los Simpson. La causa de fondo: desde iOS 17, `URL(string:)` vuelve a codificar
los «%» de una cadena que trae algún carácter inválido. La dirección de Torrentio lleva «|» entre sus opciones, así que el
episodio `tt0096697%3A11%3A2` salía `%253A` y Torrentio contestaba vacío para TODA serie (las películas no llevan «:» y la de
Comet no lleva «|»: por eso funcionaban). Regla: toda dirección que sale de la de un complemento (versiones, subtítulos,
catálogos, lo que existe sin Real-Debrid, la de reproducir) se arma con `addonURL` (`Net.swift`), nunca con `URL(string:)`
directo. `AddonURLTests` lo cuida. En la TV no aplica (Python no hace eso).

### El canal no desordena tu serie, pero lo que dejaste a medias siempre se puede retomar (13 nov 2026)

Fernando: «cuando veo un episodio de Simpson no aparece en seguir viendo»; eligió V2 («vamos con B2»). Un canal de Inicio y
la ruleta de Los Simpson (`PlayRequest.offTheRecord`) ya no se ven «sin dejar rastro»:

- Un episodio que cortas a la mitad sale en «Seguir viendo» («T15 E12 · quedan 12 min») y el «Continuar» de la ficha lo
  ofrece. Tu orden de la serie queda apartado (`LibraryEntry.detour`), no se pierde.
- Al terminarlo (en el canal o desde la ficha) queda visto, aquí y en Trakt, y la serie vuelve a donde ibas en tu orden: nunca
  deja un «siguiente: T15 E13». Quitarlo de «Seguir viendo» también regresa tu orden y saca la serie de la fila.
- Si el canal puso justo el episodio que te tocaba, cuenta como verlo en orden. Zapear (menos de 20 s) no cambia nada. Lo que
  Trakt devuelva de ese episodio (el eco) no mueve tu orden (`channelAt`).
- Lo que sigue al terminar en el canal hereda lo mismo; «¿Sigues viendo?», el widget y el Centro de control no cambian.
- Una serie escondida (SS1-A) no deja «siguiente episodio», pero lo que dejaste a medias (por un canal o desde la ficha) sí
  sale en «Seguir viendo» y en el widget hasta que lo termines o lo quites (`HomeItem.shownInContinue`,
  `FollowHideTests.testLoQueDejasteAMediasDeUnaEscondidaSiSale`).

`ChannelProgressTests` (OrbitalCoreTests) y `PlayerModelTests.testChannelPlaybackHalfway…` lo cuidan. En la TV: distinto,
pendiente (registro de paridad): sus canales de Orbital no guardan nada, ni a medias.

### El reproductor no ofrece ni promete lo que no hay (12 nov 2026)

Fernando: «que no salga saltar intro hasta que ya esté cargada la serie» y, del aviso al probar otra versión, «no es como que
falle y que luego busques otra para que continúe. Es que esa no estaba disponible».

- «Saltar intro» y «Saltar resumen» solo salen con el video corriendo: nunca mientras carga, se llena o espera a arrancar.
- Al probar otra versión, «Sigue en el mismo punto» solo se dice si la anterior ya había sonado; si nunca arrancó, «La
  anterior no estaba disponible».
- Lo que ya suena no se cambia solo por otra versión salvo que de verdad falle: una duración corta de un momento (el motor
  abriendo el archivo) no es el aviso de Real-Debrid, «otra versión» nunca vuelve a cargar el mismo archivo (aunque venga
  de otro torrent) y toda versión que se da por fallida queda en la bitácora con su motivo (`markFailed`).
- **Lo que eliges dentro del reproductor no lo recarga** (5 dic 2026): subtítulos (los de internet también), audio y velocidad
  cambian al instante y el video sigue donde iba, y volver a la app a los pocos segundos retoma en el mismo cuadro; solo
  «Versión», o un video que de verdad falló, lo piden otra vez (`PlayerModelTests+NoReload`, `testAddingSubtitlesNeverReloadsTheEngine`).
- **Si no está seguro, la sincronía automática no toca el subtítulo** (1A, 7 dic 2026): un desfase de más de 30 s, un empate
  en la orilla de lo buscado o un empate flojo lo dejan como venía y ofrecen «Acomodar solo» y el ajuste a mano; nunca un
  ajuste a medias. Igual en la TV (casos «40 s» y «29 s» de `tests/fixtures/subsync/casos.json`, `testSharedCasesMatchTheTV`).

- **Nunca suenan dos** (5 dic 2026, compilación 3191: «se escuchaba el audio doble»): al cerrar o abrir otro video, toda carga,
  «otra versión» o reconexión del anterior queda sin efecto y su motor se detiene, y en segundo plano no se recarga ni se cambia
  de versión (se hace al volver, en el mismo punto, sin contar el tiempo fuera contra la versión). Una salida corta no pide el
  video otra vez: ni la carga a medio abrir ni el 4K por varias conexiones, si su servidor sigue contestando (5 dic 2026,
  compilación 3201: la 4K pasó sola a una 1080p). Salir y volver, aunque sean minutos, sigue el video donde iba sin pedir la
  película otra vez: si iOS congeló la app, el video se rearma ahí mismo con lo ya bajado (5 dic 2026, compilación 3202: «me
  salgo, un minuto, regreso y me pide y carga de nuevo la película»). Y nunca tacha una versión ni la cambia sola por otra:
  si de plano no abre, se dice que se cortó y tú decides (`PlayerModelTests+NuncaDos`, `ParallelStreamTests`).

`PlayerModelTests+Avisos.swift` y `RetryOnlyWhenItFailsTests.swift` lo cuidan. En la TV: pendiente de revisar si su aviso dice lo mismo (registro de paridad).
- **Si el video no arranca, nada del reproductor tapa el aviso**: ni los controles, ni ±10, ni el iPod, ni «Audio y
  subtítulos» fijo del iPad de pie. El aviso trae sus propios botones («Pedir a la nube», «Cerrar») y es la única salida.
  Nació en el recorrido de la Mac (16 nov 2026): en el iPad de pie, «Todavía no está en la nube» quedaba bajo el panel fijo,
  sin ✕ ni «Cerrar» a la vista. `DesignRulesTests+Quitar.swift` (`testNothingCoversThePlayerFailure`) lo cuida.
### Una serie dice lo que dura un episodio, nunca toda (7 dic 2026)

- Donde una serie dice cuánto dura («42 min por episodio» en «Decide por mí», «terminas a las…» en la ficha) es un episodio:
  si el dato es de toda la serie (la miniserie «Orgullo y prejuicio» trae «327 min»), se reparte entre sus episodios o no
  se dice. Lo cuida `CinemetaParsing.episodeMinutes`; `InfuseTests.testSeriesRuntimeIsPerEpisode` falla si se rompe.

### Las acciones de un título (12 nov 2026)

Fernando, al ver la ficha del iPhone: «integrar los dos botones que están abajo, los de descargar y vista, a estos tres de ahí
arriba… porque no es muy consistente»; decidió «Me gusta la F1».

- **Las acciones de un título viven en una sola fila de mosaicos de un renglón; no hay botones de acción sueltos en otra parte
  de la ficha.** La fila es **Guardar · Descargar · Vista · Tráiler** (`TitleView.actionTiles`), cada uno con `ActionTileLabel`,
  mismo alto y estilo. «Vista» solo si hay qué marcar (una película siempre; una serie con episodios) y «Tráiler» solo si lo
  hay: la fila se reparte sin hueco (tres o cuatro). Si los nombres no caben enteros en un renglón (SE con letra grande, letra
  de accesibilidad), pasan a 2×2; la letra no se achica para que quepan.
- **Guardar** dice «Guardar» o, ya en alguna parte, «Guardada» (la palabra de la TV) con el marcador lleno y el color del arte.
  Desde el 5 dic 2026 dice **dónde** está, con las palabras del menú «¿Cómo vas con…?»: «En Mi lista», «Viendo», «La dejé» (una
  vista que sigue en Mi lista dice «En Mi lista»; si no, «Guardada»), igual en series y en películas. La campana de ese menú
  («Avisarme de episodios nuevos») es un renglón con palomita como los demás, no un interruptor: apagarla quita la palomita al
  momento y sale «Sin avisos…» con «Deshacer».
  En qué lista está («Viendo», «En Mi lista»…) se ve al tocarlo. «Vista» ya no va en ese menú cuando está su mosaico.
- **Descargar** en una serie pregunta qué con el menú del sistema: este episodio, los siguientes, «Temporada N» con lo que
  pesa lo que falta (y si no cabe) y toda la serie; «Elegir versión…» aparte. Bajando o lista, el mismo menú suma la temporada y
  la serie. En una película, un toque baja la recomendada. Reemplaza la hoja «¿Qué descargo?» y el círculo de la temporada.
- **Vista** en una película abre «¿Cuándo la viste?»; en una serie pregunta: este episodio, «Temporada N» (con cuántos llevas)
  o toda la serie, y «Calificar la temporada» (con Trakt y algo visto). Toda vista: el ícono lleno y en verde.
- **Una sola fila de estrellas a la vista**: «Tu calificación» (la película o la serie). La de la temporada se pone desde
  «Vista» (hoja `SeasonRatingSheet`); cada capítulo conserva las suyas en su fila.
- La TV no cambia (registro de paridad, «Distinto a propósito»). Lo cuida `DesignRulesTests+Actions.swift`.

### Las preguntas son tarjetas de la app (13 nov 2026)

Fernando: «Cuando le picas un episodio ya visto, que créate una tarjeta, que no aparezca esta notificación como del sistema,
toda fea». Cambia EV1 (9 nov, «la del sistema»). La regla: **las preguntas y elecciones de la app son tarjetas de la app, no
diálogos del sistema.**

- Una elección («¿qué hago con esto?») es una `ChoiceSheet` (`Design/ChoiceSheet.swift`), presentada con `choiceSheet(item:)`:
  hoja a la medida de lo que trae (`fittedSheet`, con `dsSheetContent`), arriba qué es (la imagen, el nombre y una línea gris),
  la acción principal grande (`dsSolidPrimaryButton`, opcional) y las demás como renglones con ícono (`WatchedOption`, los de
  «¿Cuándo la viste?»). Sin «Cancelar»: se cierra deslizándola, tocando fuera o con Esc. Lo que toques corre cuando la hoja ya
  se cerró (el reproductor o «Versión» no chocan con ella).
- **«Ya lo viste»** (tocar un episodio visto): la miniatura, «T2 E5 · nombre» y «Ya lo viste» en gris; «Ver otra vez» con la
  versión que va a sonar («🇲🇽 Español»); «Otra versión o idioma» (`DS.Symbol.switchVersion`) y «Marcar como no visto»
  (`DS.Symbol.watched`; no va en rojo: se puede volver a marcar). En el iPad es la misma tarjeta, centrada y a la medida.
- **Confirmar un cambio que no borra ni desconecta también es tarjeta** (21 nov 2026, Fernando: «sale un anuncio de sistema
  muy feo. Mejor que salga una card de abajo»): «Pasar a la TV» y «Usar la de la TV» de Cuentas, y «Esta lista es «Solo tú»»
  al compartir una lista. Arriba qué queda y qué pasa si falla; la acción grande; dejarlo como está es cerrarla.
- Se quedan como pregunta del sistema, cada una con `ds-exception: <motivo>` en su renglón: las confirmaciones cortas de algo
  destructivo o de desconectar («¿Quitar…?», «¿Desconectar Trakt?»), las que piden un nombre (el campo de texto del sistema) y
  «¿Terminaste de verlo?» (llega al volver de Infuse sobre lo que esté abierto). Los `Menu` que se despliegan del propio botón
  («Descargar», «Vista») no son diálogos y se quedan.
- Las confirmaciones y los nombres usan las recetas `dsConfirm` y `dsNamePrompt` (`Design/Confirm.swift`, la única con su
  excepción), y la ruedita dentro de un botón o en el lugar de su ícono es `DSSpinner` (`Design/Surfaces.swift`).
- **«Versión»** (13 nov, Fernando: «Sí, también conviértelos en la tarjeta, los otros tres diálogos»): «¿Para el resto de la
  serie también?» con «Los siguientes episodios, en 🇲🇽 latino.» en gris, «Sí, desde aquí» grande (`DS.Symbol.fromHereOn`) y
  «Solo este episodio» (`DS.Symbol.onlyThisOne`); cerrarla no abre nada, como antes. El pedido que baja en la nube («Ver cómo
  va»): arriba cómo va y cuánto falta y, si hay, «Ver Inglés · 1080p, ya arranca» grande; ya no lleva «Esperar a que llegue»
  (era el «Cancelar»: esperar es cerrarla, el pedido sigue igual). «Ver Inglés…» puede traer luego la de la serie: corre cuando
  la tarjeta ya se cerró.
- **En el reproductor** es la misma tarjeta, pero flotando sobre el video (`ChoiceSheet(floating: true)`, de vidrio como sus
  paneles) y no una hoja: en horizontal la hoja de iOS sube a todo el alto y tapa el video. La pone `PlayerScreen+Preguntas.swift`
  encima de todo (también del candado), con el video oscurecido detrás: abajo en vertical (donde van los controles), al centro
  en horizontal, dentro del área segura y, si no cabe (SE acostado, letra grande), se desplaza por dentro. No pausa nada que
  antes no se pausara y no vibra.
  - «¿Sigues viendo?» («Llevas tres episodios seguidos.»): «Seguir viendo» grande y «Salir» (`DS.Symbol.leavePlayer`). Llega tras
    tres episodios seguidos sin tocar la pantalla, con el video en pausa; no tiene cuenta atrás y no se cierra sin contestar
    (tocar fuera no hace nada; Esc es «Salir», como en la del sistema).
  - «Real-Debrid aún no tiene esta versión» (al elegir en «Versión» una que hay que bajar): «Abrirla de todos modos» grande
    (`DS.Symbol.cloud`); tocar fuera, Esc o el escape de VoiceOver es «Mejor no» y sigue la que ves.
  - Mientras está «¿Sigues viendo?», la tarjeta de «Siguiente episodio» no se dibuja (se encimaba debajo).
  - Banderas de demostración: `-demo-player-state still-watching` y `-demo-player-state slow-pick`; en «Versión»,
    `-demo-open sources-series` (con `-demo-title series:…`).
- **Las pruebas del reproductor en el simulador van en silencio: `-demo-mute`** (Fernando, 13 nov 2026: el video de prueba
  sonaba por las bocinas de la Mac). Pone en 0 el volumen del motor (AetherEngine y AVPlayer), sin tocar el del sistema; todo
  lanzamiento de demostración de `ios/App/UITests` la lleva y `DesignRulesTests+DemoMute` lo revisa.
- Lo cuida `DesignRulesTests+Dialogs.swift`: un `confirmationDialog`, `alert` o `actionSheet` nuevo falla si no lleva su porqué;
  ya no quedan pendientes, y también revisa que las de «Versión» y el reproductor sigan siendo tarjetas.
  En la TV: igual (sus elecciones ya son hojas propias).

### Lo que acompaña a un control va en su misma línea (12 nov 2026)

Fernando: «donde dice la temporada de la serie y donde dice X de tantos X vistos, ayúdame a centrarlo más porque está como ahí
volando»; «tu nota… ocupa mucho espacio innecesario»; y de «Desde el principio», «una forma tal vez un poquito más estética»
(decidió R1).

- **Lo que acompaña a un control va en su misma línea, centrado con él**, no debajo ni flotando a un lado:
  - la temporada: la cápsula «Temporada N ⌄» a la izquierda y «3 de 22 vistos» a la derecha; abajo, la barra de la temporada;
  - «Tu calificación»: las estrellas y, al final, el botón redondo de «Tu nota» (con el más si no has escrito; resaltado si ya);
  - bajo «Continuar» (R1): la barra (ocupa lo que sobra), «quedan 20 min» y ↺ «Desde el principio», botón redondo
    (`DSIconButton`, 44 pt, con su nombre para VoiceOver), sin texto en color. Si no ibas a medias, la línea no existe.
- El aviso que solo informa («Sin versiones por ahora») va en su propio renglón debajo, en gris, y la otra salida de
  Real-Debrid («Verlo en inglés al instante», «Cancelar pedido») a su derecha, con su nombre (dice qué hace).
- Con letra de accesibilidad, lo que no quepa baja de renglón entero («quedan…» bajo la barra), nunca cortado.
- **Lo que marca algo va pegado a lo que marca** (7 dic 2026, la saga en el Duo abierto: el ✓ caía a media película y el ▶
  fuera de su póster): un punto de una línea de avance vive en la columna de su póster y queda centrado bajo él en cualquier
  ancho y con cualquier número de partes; la línea une los centros y mide lo que la fila. Nunca se dibuja aparte con anchos
  calculados (`SagaStep`, `DesignRulesTests+StepUnderItsItem.swift`).
- Lo cuida `DesignRulesTests+Actions.swift`.

### Tu idioma, aunque haya que pedirlo (12 nov 2026)

Fernando, con Los Simpson T11E2 y latino primero en «Tus idiomas»: «me salen puros episodios en inglés. Y me tengo que meter a
checar cada uno… Me salieron todas de Comet». Decidió: «Sí, vamos a hacer la 2 y la 3». La regla: **si tu idioma existe, la
app te lo dice aunque no arranque al instante; y si un complemento no contestó, también.**

- **Un complemento lento no se pierde.** «Versión» sale con lo que llegó a tiempo (el plazo de siempre) y lo del lento se
  suma en cuanto llega, sin volver a preguntar. Si de plano no contesta: «No contestó a tiempo: Torrentio · Reintentar»
  (`AddonQuietLine`); «Reintentar» le pregunta otra vez a todos, también al que se saltaba por fallar.
- **Tu idioma que hay que pedir se dice arriba**: si ninguna versión de tu idioma arranca al instante pero alguna existe (en
  la lista o en tu Torrentio sin Real-Debrid), «Hay latino, pero hay que pedirlo a la nube» con «Pedir a la nube»
  (`VersionYoursAside`, la misma acción de R4). No sale si ya la pediste: su renglón dice cómo va.
- **Tu idioma rechazado también se dice** (LN2, 18 nov 2026, Los Simpson T37E3): si la única de tu idioma la rechazó
  Real-Debrid, en su lugar «Hay latino, pero Real-Debrid no lo dejó bajar · Prueba otra versión», con el triángulo y sin
  «Pedir a la nube», porque pedirla otra vez falla igual (`VersionYoursRefused`, en «Versión» de la ficha y del reproductor).
  Nunca el inglés sin explicación. La TV lo dice en la nota de la ficha. Lo cuidan `LatinoRechazadoTests` y
  `testVersionSaysWhenRealDebridRefusedYourLanguage`.
- **Revisar por dentro**: de las que arrancan al instante con idioma dudoso (MKV que solo dice su idioma original o nada,
  o «Multi»/«Dual»), se leen las pistas de audio de su encabezado (un pedazo del principio, nunca el archivo), hasta 3, una
  a la vez, nunca con el reproductor abierto ni la que estás viendo, y cada una una sola vez. Lo leído queda «Comprobado» y
  se guarda; los demás episodios del mismo paquete salen «Lo trajo otro episodio». Solo las que arrancan al instante: pedir
  el enlace de una «por bajar» le pide a Real-Debrid que la baje.
- La bitácora dice por complemento cuántas trajo y en cuánto («complemento Torrentio: 50 versiones en 4,2 s (llegó tarde: se
  suman)»), sin direcciones; y qué mandó: entradas, con enlace, solo torrent, avisos por tipo, el «HTTP 4xx» si lo hubo, las
  opciones de Torrentio sin claves y si la dirección lleva tu clave (`AddonAnswerReport`). Al elegir versión, en qué idioma
  quedó y si había alguna en tu idioma al instante («sin es-419 al instante: 30 en, 5 fr»).
- **Suena el idioma del renglón que tocaste** (29 nov 2026, Fernando): elegir en «Inglés» una versión que trae dos idiomas, o
  «Solo este episodio», hace que suene ese idioma esa vez y que el botón «Ver» lo diga con su bandera; la serie no cambia
  (`Source.pickedLanguage` → `PlayRequest.audioLanguage`, y a la TV en «Ver en la TV»; `PickedLanguageTests`,
  `testEveryWayToPlayAChosenVersionCarriesItsLanguage`). Antes sonaba el de la serie y decía 🇲🇽.
- **El reproductor directo también lo dice** (13 nov, Fernando: «Sobre todo pasa cuando le doy a la ruleta esta de los
  Simpsons, ya sea que entre por widget o por control panel»): la ruleta, el widget, el Centro de control y «Continuar»
  siguen abriendo la mejor que hay (la regla de elección no cambia), pero si ninguna de tu idioma arranca al instante
  (`YourLanguageNow`: solo evidencia sólida; un «español» sin variante, un «Multi» o un «tal vez» no cuentan) y existe para
  pedir, avisa una vez «No está en latino al instante · Versión», y «Versión» del reproductor la ofrece arriba con «Pedir a
  la nube», como la de la ficha.
- **Puros torrents no son «no hay»**: si un complemento con Real-Debrid (lo dice su dirección o su nombre, «Torrentio RD»)
  manda entradas y ninguna con enlace, la dirección va sin tu clave: se dice en la bitácora, se rearman tus complementos y se
  le pregunta otra vez; si sigue igual, sale como «No contestó a tiempo», nunca como lista vacía guardada.

Lo cuidan `LatinoNubeFinderTests`, `LatinoNubeModelTests`, `LatinoRuletaTests`, `TorrentioSinClaveTests`, `AudioProbeTests` y
`DesignRulesTests+YourLanguage`. En la TV: pendiente (registro de paridad, LN1).

### Un botón, un estado (11 nov 2026)

Fernando: «cuando abres una ficha aparece la parte blanca y la otra aparece la parte gris, en lo que se carga el botón de
reproducir». El botón partido de la ficha (`SplitPlayButton`) se ve y se comporta como un solo botón: sus dos lados se apagan
juntos, y cuando el botón está apagado («Cargando», «Aún sin episodios», «Sale el…») va entero, sin zona de versión. La zona
derecha en gris solo aparece mientras de verdad se busca la versión de un episodio que ya se puede ver.
`DesignRulesTests.testSplitPlayButtonHasOneState` lo cuida. En la TV no aplica (no tiene botón partido).

### El volumen no se mueve solo (11 nov 2026)

Fernando: «cuando abro Orbital como que aparece la barra de volumen, como si hubiera cambiado el volumen». Con el control de
la TV abierto, los botones de volumen del iPhone son del control (`Platform/HardwareVolumeButtons.swift`) y la app regresa el
volumen del iPhone a donde estaba. La regla:

- La app solo mueve el volumen del iPhone con su tapa del aviso (`MPVolumeView`) ya puesta **en la ventana**, nunca al montar
  ni al desmontar una vista: movido antes o después, sale la barra del sistema.
- Al volver a la app, el volumen que se encuentre es el nuevo punto de partida: no cuenta como botón (no mueve la TV) ni se
  regresa.
- `MPVolumeView` y `outputVolume` solo se usan en `Platform/` (los botones del control y el volumen del reproductor) y en el
  gesto del reproductor. `DesignRulesTests+Volume.swift` lo cuida. En la TV no aplica.
- **Tu música manda** (20 nov 2026, Fernando: «cuando entras reproduciendo música… le sube el volumen y no te deja
  bajar»): si suena audio de otra app (`isOtherAudioPlaying`), los botones de volumen son del iPhone, no del control, y la
  app no acerca el volumen al centro. Al salir de la app, el volumen regresa al que tenías.

### Opciones que se eligen: renglones con palomita (S1, 11 nov 2026)

Fernando: «Me gusta tu propuesta S1». En «Audio y subtítulos» del reproductor antes había cápsulas y acordeones que se partían
en dos filas desalineadas, medían distinto y los «−» «+» no eran del mismo tamaño. La regla:

- Lo que se elige de una lista (un idioma, una pista, una versión) es un **renglón con palomita** (`DSListRow`,
  `SubtitleVersionRow`): ícono o bandera en una columna fija (`DS.PlayerPanel.rowLead`), el nombre y su segunda línea gris, y la
  palomita en otra columna fija (`DS.PlayerPanel.rowMark`). Con o sin bandera, elegido o no, todos miden y se alinean igual, y
  nunca menos de `DS.Size.touchTarget`. Nada de cápsulas (`PanelChip`, `FlowChips`), acordeones (`DisclosureGroup`) ni
  `Capsule()` para elegir en el panel.
- La bandera de un renglón se pinta de una sola forma: `Text.flagMark(código)` en la columna del ícono (o `Text.flag`, que es lo
  mismo dentro de un texto). Nunca la bandera pegada al nombre en un renglón y suelta en otro.
- Todo está a la vista: tocar un idioma lo pone; tocar el puesto abre sus versiones (no recarga); solo ‹ › cambian de versión.
  En horizontal, en el SE o con letra grande, la lista se desplaza por dentro y «Listo» se queda fijo arriba a la derecha.
- **Audio y subtítulos, una sola superficie** (SI-A, Fer, 14 dic 2026: «Implementa la nueva tarjeta de acuerdo a tus
  recomendaciones»; con el estilo OL-A, Fer, 14 dic 2026: «se ve cruda»). Arriba, las pestañas «Audio» y «Subtítulos»
  (`DockTabs`) con lo que tienes puesto debajo, en gris y en una línea («🇲🇽 Latino», «Solo carteles»); la elegida lleva la
  raya turquesa, y a la derecha van «Aa», «?» y «Listo» (con letra muy grande, arriba; la fila crece solo hasta el tope de
  las barras, `dsChromeType`; `DockTopBar`, la misma fila en la página «Versión» acostada). Acostado, una sola barra «Audio | Subtítulos | Versión», sin pestañas dentro de pestañas: «Versión» va
  solo si hay otra a la cual cambiar o la de tu idioma por pedir (y siempre con su página abierta; si ya no queda nada, se
  vuelve a «Audio y subtítulos»), y entonces sin el renglón «Versión» de la lista. Tocar una pestaña cambia la lista de abajo: «Subtítulos» (Apagados, Solo
  carteles, los idiomas, Otro idioma y, en gris al final, por qué no hay completos: «Tu audio ya va en español») o «Audio» (las
  pistas y «En otra versión», sin hoja encima; si el video no dice sus pistas propias, un renglón «Del video ✓», aunque haya idiomas en otra versión). Todo va sobre la misma tarjeta de vidrio: sin fichas ni cajas por dentro
  (`VersionGroup(boxed: false)`, renglones divididos por una raya fina), sin anillo blanco, y turquesa solo la palomita, la
  raya de la pestaña y el relleno de lo elegido (CL-C, abajo). Las banderas y los íconos van del mismo tamaño en una columna. **Sin circulitos al pie** (PF-B, Fer,
  14 dic 2026): «Aa», junto al «?», abre «Cómo se ven» en la misma tarjeta, en el lugar de la lista y con «‹» para volver:
  Tamaño y Tiempo en renglones con sus «−» «+», «Acomodar solo» mientras oye y Una línea. La tarjeta queda para elegir
  idioma; de pie, «Versión» es el último renglón de la lista. Sin pie, no hay nada fijo bajo la lista que le quite sitio: cabe en el SE
  acostado y con letra grande (`DesignRulesTests.testSubtitleDockSaysWhatYouHearAndRead` y
  `testSubtitleDockIsOneSurface`, que lee todas las piezas de la tarjeta y falla si vuelve una caja, un fondo, un contorno, un
  fondo o una capa (con paréntesis o con llaves), un segundo vidrio o un turquesa de más, con su autoprueba
  `testSubtitleDockOneSurfaceCheckSeesABox`; `SubtitleContinueUITests.testHearAndReadCard`). Los forzados se llaman «Solo carteles», nunca
  «Español · forzados · 2 de 4», y tocar un idioma pone sus subtítulos completos.
  Si no cabe bajo el video (SI-D1 + SI-D3, Fer, 14 dic 2026: el Duo cerrado, el SE), es la misma tarjeta más bajita: sin el
  porqué al final y «Solo carteles» sin su explicación (VoiceOver sigue diciendo lo puesto en la pestaña). Se decide con la
  banda 16:9 y tu letra, no con el video puesto, y no cambia con la tarjeta abierta (`PlayerLayout.compactSubtitleDock`,
  `PlayerLayoutTests`); con letra de accesibilidad también. Elegir «Solo carteles» se recuerda como carteles para el siguiente
  episodio, pero solo con el mismo audio (`SubtitlePick.signs`, `SubtitleFilter.signsFit`); si el audio de ahora no dice su idioma
  («und»), se conservan; si el que no lo decía era el de cuando los elegiste, solo vuelven si ahora suena el idioma de los
  carteles (carteles en español elegidos sobre un latino «und» no salen sobre un episodio en inglés, ni unos en inglés
  sobre el doblaje en español); tocar un idioma sin completos lo
  dice y no toca nada; la lista de versiones y «Probar otra» solo cuentan los completos (`SubtitleFilter.full`,
  `PlayerModelTests+SoloCarteles`). «Cómo se ven» se abre solo mientras oye, no cada vez que abres la tarjeta, y si lo cierras
  se queda cerrado.
- **U1 · Elegir versión, Audio y Subtítulos** (16 dic 2026). En estas hojas se aplica la variante suave de CL-C.
  Un solo vidrio regular lleva un matiz del arte mezclado con el fondo de Orbital. La selección se ilumina con un toque
  de turquesa y una palomita. La fila cede al dedo y vuelve con resorte. Con Reducir movimiento conserva la respuesta
  de opacidad. La ficha y el reproductor usan las mismas filas y la ficha conserva la bandera siempre que conoce el idioma.
  Si hay otra versión, las tres pestañas se ven también en vertical. Elegir otro idioma del mismo archivo cambia la pista.
- **Las hojas del reproductor llevan el color de lo que ves** (CL-C, Fer, 14 dic 2026: «un poco más de color, de diferentes
  colores… con tu sensibilidad artística»). «Episodios», el «⋯» con la
  velocidad, «Una línea» y las preguntas sobre el video tiñen su vidrio del color del arte (`ArtTint` → `ArtColors.sheet`):
  cada serie se siente distinta, sin miedo al color, y un arte gris deja el vidrio de siempre. El tono sale de `ArtPalette`
  bien saturado (0.8–0.95) y pesa 85 % en el vidrio, con la luz tan alta como lo deje el AA del nombre, del gris de la
  segunda línea y del ámbar de los avisos («Grabada en el cine»), y 3:1 los gráficos (la palomita turquesa, el rayo verde
  de «Al instante», los íconos ámbar). Se mide con una escena negra y una blanca de verdad detrás y con lo que hace el
  vidrio de iOS 27, medido en el 17 Pro: deja ver la escena al 40 % sobre su gris y aclara lo que tiñe hasta 1.5 veces
  (lo elegido, hasta 1.9) (`PlayerSheetTint`, `PlayerSheetTintTests`; `-demo-sheet-hue <grados>` y `-demo-sheet-white` lo
  enseñan en la demo). Se lee de color, no como un gris cálido: los rojos, morados y azules quedan vivos; los amarillos y
  verdes, más hondos (oliva, bosque). Lo elegido va en turquesa sobre cualquier tinte: un turquesa hondo casi opaco y la
  palomita, que siempre se distingue de la hoja (1.3 veces más claro u oscuro), y un arte turquesa o cian corre su hoja
  25° (petróleo o bosque) para no confundirse con él; encima, el nombre, el gris, el ámbar y «Viendo» en AA. En «Versión»,
  la que ves lleva el mismo relleno. Fuera de las hojas del reproductor (Ajustes, el control remoto), lo elegido no se
  rellena. «Aa» sale solo con subtítulos elegidos (con «Apagados» no hay tamaño ni tiempo que ajustar), sin parpadear
  mientras llega la versión y con su lugar guardado, para que la fila de arriba no cambie de alto. Con VoiceOver, al abrir
  «Cómo se ven» el foco pasa a «‹» y al volver a «Aa»; frotar con dos dedos vuelve a la lista (y en la lista cierra la
  tarjeta, no el reproductor). Pendiente: «Reducir transparencia» (que la hoja sea sólida con el mismo color), el tinte
  que cambia con animación al pasar de episodio y las descargas sin arte (hoy quedan sin tinte). El color tiñe el vidrio mismo (`.regular.tint`), nunca un relleno
  debajo, así llega hasta la orilla (la regla del vidrio teñido). Es una pieza del sistema (`playerSheetGlass`,
  `playerSheetSelected`, en `PlayerSheetGlass.swift`) que la pausa de los juegos usará igual
  (`DesignRulesTests.testPlayerSheetsWearTheColorOfWhatYouWatch`).
- **Las hojas del reproductor toman su alto y enseñan renglones enteros** (revisión de capturas, 15 dic 2026). «Cómo se
  ven» encoge la tarjeta a su propio alto, pegada arriba, y el video no se mueve (antes guardaba el alto de la lista y
  dejaba unos 300 pt vacíos dentro). «Episodios» enseña solo los renglones que caben enteros y al soltar se acomoda en uno
  entero (antes, en el Duo cerrado, un episodio con pedacitos arriba y abajo). «Probando otra versión» dice «La anterior aún
  no está en la nube» cuando el cambio fue por el aviso de «descargando» de Real-Debrid, y «se cortó» solo si se cortó de
  verdad (`retriedForNotice`); en la demo, los videos de prueba de pocos segundos cuentan como ese aviso, y por eso las
  cuentas de subtítulos cambiaban entre corridas. En el control, las teclas de saltar dicen su sentido («5 atrás» y
  «5 adelante», o la leyenda común de la TV con «‹» o «›»), y con la app en otro idioma la pista de voz dice que la TV
  entiende español («Try in Spanish: …»).
- Al tocar un renglón, su palomita cambia en ese instante. En una lista de Ajustes (`Form`), si la palomita sale un toque
  atrasada es que la fila la leía del modelo: va en los datos de la lista (`DesignRulesTests.testMarkedListsUseOneCheck`, 7 dic 2026).
- Los botones que van en pareja («−» «+», ‹ ›) usan `DSIconButton(…, steady: true)`: el símbolo va en un marco fijo
  (`DS.IconButton.steadyGlyph`) y los dos miden lo mismo aunque «−» sea más angosto que «+». Mantener presionado repite
  (`repeats: true`) y sin vibrar: el reproductor no vibra mientras ves. Vale para toda la app: las flechas de «Colecciones» y de «Tu año» también van con marco fijo. Y los íconos de un mismo renglón de una lista (ordenar, filtrar, seleccionar en Guardado) van del mismo tamaño, el de `ListBarIcon` (`DesignRulesTests.testListRowIconsShareOneSize`).
- Los pasos ‹ › y − + del panel van un poco más chicos que un botón suelto, para que no le ganen al renglón que cambian, y se tocan igual en 44 pt (`size: .regular`, SP-A, 8 dic 2026; `DesignRulesTests.testSubtitleStepsAreNotLarge`).
- Donde sí quedan cápsulas (filtros, temporadas «T1, T2…»), las de una misma fila miden lo mismo: `FlowChips` da a cada una el
  alto de su línea y `PanelChip` lo llena; el selector de temporada usa el mismo tamaño y forma para la elegida y las demás.
- Abierto el panel, el video no se tapa: en vertical se acomoda justo arriba del panel (`PlayerLayout.portraitRect(abovePanel:)`,
  sin franja negra) y en horizontal el panel y el video se reparten la pantalla (`PlayerLayout.sideDock`), dentro del área segura.

`DesignRulesTests+Subtitles.swift` y `PlayerLayoutTests` lo cuidan. La TV ya usa renglones con ✓: sin cambio. En el iPad el panel
es el mismo (al lado del video).

### Toda lista ofrece los mismos órdenes; uno que no aplica no aparece (13 nov 2026)

Fernando: «Que en mis listas también pueda ordenar por agregadas más recientemente o menos recientemente a la lista». Los
órdenes de «Ordenar y filtrar» salen de un solo lugar, `OrbitalModels.ListSort.offered`, con los datos de la lista: «Agregadas:
más recientes» y «Agregadas: más viejas» solo donde hay cuándo lo agregaste (`Suggestion.addedAt`: Mi lista y tus listas, no
Viendo, Vistas, Las dejé ni las listas de otros), IMDb si se puede pedir, Trakt si trae su calificación. Nunca una opción muerta.
Cada lista recuerda su orden con `ListSort.saved`/`remember`; ninguna pantalla arma su propia lista de órdenes ni guarda el orden
por su lado. Lo que no trae fecha va al final en el orden en que venía, y elegir un orden no toca tu orden a mano de Trakt.
`ListSortTests` y `DesignRulesTests+ListSort.swift` lo cuidan.
### Volver a la app nunca te hace esperar para seguir (12 nov 2026)

Fernando: «si dejo pausado un elemento y salgo de la aplicación y regreso y le doy play, que se reproduzca inmediatamente»;
y luego: «que no cargue de nuevo». La regla: **volver a la app nunca te hace esperar para seguir: play responde al instante
y un solo toque basta.**

- Salida corta (menos de ~30 s, lo que iOS presta antes de suspender la app): el motor no suelta el video ni su búfer; play
  va directo al motor, sin volver a pedirlo ni enseñar carga.
- Salida larga: AetherEngine suelta el video al vencer ese plazo (lo exige iOS al suspender la app; no hay forma de
  conservarlo en pausa). Se rearma en cuanto vuelves, en pausa (no arranca solo ni le quita el sonido a otra app), con el
  cuadro donde ibas y el play a la vista. Si tocas play a media carga, ese toque llega al motor en ese momento y suena en
  cuanto abre: nunca se pierde ni se toma como pausa; la carga solo se asoma si tarda (`PlayerPresentation`, `.soon`).
  La prueba `PlayerReturnUITests.testALongPauseAwayReopensQuietlyAndStaysPaused` lo mide con toques (8 dic 2026): 45 s
  fuera en pausa, sin carga a la vista ni arranque solo, y play avanza en 0.2 s.
- Si el motor no puede rearmar (el enlace caducó), se pide otra vez donde ibas, se ve la carga y, si ya tocaste play, suena
  solo al abrir.
- El tiempo fuera no cuenta contra nada (8 dic 2026, compilación 3368): ni contra la versión ni contra el play que tocaste
  justo antes de salir otra vez. Antes ese plazo se cumplía estando fuera y, al regresar, se pedía la película entera con la
  pantalla de carga (`testAPlayTappedJustBeforeLeavingNeverReloadsTheVideoOnReturn`). Cuánto tardó el motor en rearmar
  queda en la bitácora («al volver: rearmar el video tomó…»).
- Lo que está sonando es lo mismo al volver (8 dic 2026, Fer en el iPhone Duo: «cada vez que salgo de la app y regreso,
  cambia de episodio»): lo que abre un video se abre desde la raíz de la app, no desde una pestaña (iOS 27.2 arma de nuevo lo
  que abre una pestaña al ir a segundo plano), y lo que se eligió al azar lo guarda el modelo, no la pantalla
  (`SimpsonsModel.tune`). `DesignRulesTests.testTheSimpsonsRouletteIsOpenedByTheRootAndRollsOnce`,
  `SimpsonsModelTests.testTheChosenEpisodeStaysOnAirUntilYouCloseOrAskForAnother` y `PlayerReturnUITests` lo cuidan.
- `PlayerModelTests` («volver a la app nunca te hace esperar») lo cuida. En la TV no aplica (no hay segundo plano).
- Juegos que se juegan dentro (2 dic 2026, Fer: «que se quede congelado hasta que vuelves a entrar en el instante en el que
  estás jugando»): al salir o ir a segundo plano el juego guarda ese instante y al volver sigue ahí, salvo que la TV haya
  traído una partida más nueva. `InsideStatesQuickPauseTests` lo cuida. Al abrir, primero trae de la TV la partida que
  dice su renglón (`partida`, en todo GB, GBC, GBA y DS, y manda sobre la tabla de conocidos) y al salir la manda: Kirby se
  abrió sin la suya (2 dic 2026). `GameEnginesTests.testConsoleGamesUseTheTVSave` y
  `DesignRulesTests.testInsideGamesBringTheirSaveFirst` fallan si un juego de GBA dentro se junta con otra o abre sin traerla.
- Una partida nunca se abre en silencio más vieja que la de la TV ni viaja en blanco encima de una con datos (14 dic 2026,
  Kirby otra vez); la que traes de otra app gana y la de antes queda como anterior. `TraerATiempoTests`, `EnBlancoTests`,
  `ImportarTests` y `PartidaDeOtraAppTests` lo cuidan; el porqué, en `docs/producto/emulacion-iphone/partidas-mecanismo.md`.

### Un juego nunca deja la pantalla negra esperando (3 dic 2026)

Fer, tras la 3004 (el modo rápido de Orbital abrió DukeX y el iPhone se quedó en negro): «ni siquiera me dejaba reiniciar…
no puede volver a pasar». La regla: **un juego nunca deja la pantalla negra esperando; si el modo rápido no llega en 5 s, el
juego se cierra y Orbital dice «No se pudo activar el modo rápido; abriendo como antes» y abre por StikDebug.**

- Ninguna app se abre detenida esperando al depurador: una app abierta así no corre ni una línea y, si Orbital deja de
  correr, nadie la suelta.
- Desde que abre, la cuida el vigilante del motor: 5 s sin respuesta del depurador y la cierra desde una conexión aparte.
  Orbital no usa un motor sin vigilante ni lo espera más de su tope.
- El modo rápido de Orbital sigue apagado (ninguna app en `GameEngine.rapidBundleID`) hasta probarlo en un iPhone de
  prueba, nunca en el de Fer. Mientras, «Jugar» va por StikDebug como siempre.
- `VigilanteTests` (paquete `ios/Engines/OrbitalJIT`, en la CI) falla si alguien quita el vigilante, vuelve a abrir en
  pausa o deja que Orbital use un motor sin él; `RapidModeTests` falla si se prende el modo rápido para una app.
- Si el juego no puede abrir, la pantalla de carga dice **qué falta y ofrece ahí mismo cómo arreglarlo**, con el texto
  entero; nunca manda a un botón de otra pantalla (11 dic 2026, Fer: «no reconoce el Mario Party… mejora el mensaje»). A un
  Switch le falta su app: «Pedírselo a tu Mac», con el avance a la vista, y al quedar se abre solo. Todo Switch tiene ese
  camino; lo cuida `testEverySwitchGameHasAWayToGetItsApp` y, en la TV, `test_the_app_id_is_the_mirror_of_the_iphone`.
- Lo mismo dentro de la app de la consola (15 dic 2026, Fer: «bulletproof y seamless»): todo aviso de error que ves allá
  está en español, sin palabras de técnico, y su primer botón es «Volver a Orbital». Nunca te quedas en una lista en inglés
  sin camino de regreso. Lo cuida `AvisoDelMotorTests` (paquete `ios/Engines/OrbitalPartidas`).

### Una sola pausa de juego, oscura y con la salida a la vista (2 y 3 dic 2026)

Fer, al probar el juego dentro: «del menú no hay forma de echarte para atrás». La salida de una pausa, «Volver» (VoiceOver:
«Volver a Orbital»), siempre está a la vista junto a «Seguir»; tocar el juego, Esc y B o el botón de inicio del mando
también cierran, pero nunca son el único camino. Todas las pausas de juego son la misma pieza (`GamePause`, y en las apps de
GameCube y Xbox `PausaOrbital`, del mismo plan `PlanDePausa`; PU-A). Desde PZ-C (Fer, 14 dic 2026: «Vamos con tu sugerencia,
solamente pule el que es acostado») el juego queda a la vista, sin tarjeta ni ✕: arriba una franja con el nombre y la línea de
tu partida; abajo una barra con tus momentos, las teclas como íconos con su nombre (lo de vez en cuando en «Más» si no caben)
y «Volver» y «Seguir» en el rincón del pulgar; en el Duo abierto, el iPad y la Mac, con ancho máximo y al centro. Acostado
(PZH-1), una barra angosta del lado contrario a la isla y el juego grande del otro, con aire. La línea de la partida es corta y
con cuándo (PZM-A). Los avisos del juego se acomodan para no quedar bajo el vidrio. Siempre de vidrio oscuro, porque el claro
no se leía sobre un juego claro. Lo mismo cada aviso sobre un juego (`DSToastPill`
con `dark: true`): el claro tomaba el color del juego («×3» verde sobre verde, crítica del 3 dic). Las dos pausas entran
igual (`gamePauseTransition`). `DesignRulesTests.testGamePausesAreTheSamePause` falla si una pantalla arma su propia pausa,
si falta la salida o el cierre con Esc, si el vidrio o un aviso dejan de ser oscuros, o si una pausa entra distinto;
`testThePauseLeavesTheGameInView` y `PausaOrbitalTests.testLasDosPausasSonDelMismoPlan`, si vuelve la tarjeta, la ✕ o las
frases de cada vez, o si las dos pausas dejan de seguir el mismo plan.
La pausa dice solo el nombre del juego, sin «en pausa», en las cinco consolas (PP-1), y «Guardar» un momento vive en el
encabezado de «Tus momentos», a la vista aunque todavía no haya ninguno; arriba quedan solo Sonido y Acelerar (PP-2B, Fer,
14 dic 2026). `DesignRulesTests.testThePauseSaysJustTheGameAndSavesWithTheMoments` lo cuida.
**La pausa de un juego se ve como los controles del reproductor: controles sueltos en vidrio oscuro, sin paneles** (PV-A,
Fer, 14 dic 2026: «Como el reproductor»). Sin franja ni barra ni brillos: el nombre y la línea de tu partida arriba sobre el
velo del reproductor (`ArtVeil`), pegado a lo que deja leer (de pie, firme desde un poco antes de los controles; acostado, del
ancho de la columna), así el juego no queda apagado; cada tecla en el círculo de los botones del reproductor
(`PlayerCircleGlyph`) con su nombre debajo, en columnas iguales y prendida en turquesa; «Todos» es una tecla más; tus
momentos, una cápsula con la última foto (redonda como ella; sin ninguno, solo el ícono) y la cuenta, que se abre en los tres
últimos, con «Guardar» en su círculo en la orilla; «Volver» y «Seguir» con la misma letra y del mismo alto («Seguir» ancho,
de vidrio teñido de turquesa hasta su orilla, la regla del ×2); los demás vidrios toman el color del juego con la pieza de las
hojas del reproductor (CL-C, Fer, 14 dic 2026; `playerSheetGlass`, el color de la portada; la de las consolas recibe ese color ya
resuelto en el pedido del buzón, `PedidoDeJuego.tinte`). Acostado, el juego respeta la isla y no se encima con la
columna (el velo se apaga en el hueco entre los dos), y al girar el iPhone de un lado al otro la columna se pasa al lado
contrario de la isla; ahí tus momentos se abren en el último a todo el ancho de la columna, con cuándo fue y «Todos» debajo
(MD1-B, Fer, 14 dic 2026), y con letra muy grande «Volver» sigue en su círculo junto a «Seguir», en un renglón (AX1-B;
de pie, uno encima del otro): el círculo y su ícono no crecen y «Seguir» toma el resto y se achica, siempre entero. Con letra
así, **todo aviso que flota se lee entero**: deja su ícono y su detalle, y el título va en dos renglones que se achican antes de
cortarse (el de la app, `Toast`, el ámbar al volver de un juego, y el del juego, `DSToastPill`;
`testToastsReadWholeWithVeryLargeText`). Un aviso de varios renglones nunca va en cápsula: con letra muy grande es un
rectángulo redondeado (`DS.Toast.shape`), hasta cuatro renglones de pie y dos acostado, para no tapar media pantalla
(`testPlayerNoticesNeverCoverTheLoadingButton`). Con letra muy grande, el nombre del juego y el de cada tecla se achican
hasta la mitad (`PlanDePausa.achicarNombre`: nunca más chicos que con la letra normal) y los íconos tienen tope en su círculo, también
«Todos» y la cápsula de momentos sin fotos. La de las consolas toma el color solo si el juego abierto es el del pedido
(`Buzon.tinteEnCurso`; al cerrarlo o sin pedido, el vidrio de siempre). Los pies de foto de «Tus momentos» («hace 3 s», «Guardar ahora»)
van en dos renglones que se achican con letra muy grande; el accesorio de la barra de pestañas («Jugando en la consola», lo
que suena en la TV) es una barra fija con tope de letra, y con letra de accesibilidad el arte de la ficha del juego cede como el
de una película para que «Jugar» quede a la vista. **La pausa no se encima con nada**: los botones de la pantalla se van
todos por igual mientras está abierta, con el DS de pie va del ancho de sus pantallas y acostada el juego va junto a la
columna, nunca debajo (`testThePauseNeverOverlapsTheGameOrItsButtons`). Lo que en reposo se acomoda arriba de las barras de
abajo cuenta también con la tira «Jugando en la consola» cuando está (`tabAccessoryRoom`, que pone `bottomAccessory`; `GameHeroFit`): el
arte de la ficha del juego cede hasta que la fila Favorito · Más · Bajar quede arriba de ellas. Con pocos juegos las cajas de una consola toman lo ancho, y un juego sin arte va
sobre el color de su consola. Las fotos de los momentos llevan su orilla fina. La de las consolas (`PausaOrbital`) es igual, del mismo
`PlanDePausa` (un solo turquesa, el mismo velo, «Más» acostada). `DesignRulesTests.testThePauseLooksLikeThePlayerControls`
cuenta los vidrios y sus formas y falla si vuelve un panel (`testThePauseGlassCheckSeesAPanel` prueba que lo ve).

Lo que se juega dentro de Orbital es de Orbital: ni la piel, ni la ficha, ni la cortina, ni la lista dicen «con Delta»
(Fer, 2 dic 2026: «que diga Orbital en vez de Delta»). La piel estándar se llama «Orbital». La misma prueba falla si alguien
escribe «con <app>» fuera de `GameItem.playedWith`.

### Una sola escala de clasificación por idioma (12 nov 2026)

Fernando: «Si pides metadatos en español, que lo hagas siempre mexicana […]. Si lo pides en inglés o cualquier otra que no
sea en español latino, que te dé [la de EE. UU.]». La regla: **una sola escala de clasificación por idioma: en español, la
mexicana; en cualquier otro, la de EE. UU.; nunca se muestra el dato crudo de otro país.**

- Toda clasificación pasa por `Certification.resolve(mx:us:kind:language:)` con el idioma de las fichas (`uiLanguage`); sin
  la de su escala, se convierte la otra (R → B15, TV-MA → C; B15 → R o TV-14). Sin ninguna de las dos, no se enseña nada.
- La tabla y los casos son `design/clasificaciones.json` (los mismos de la TV); `CertificationTests` falla si el iPhone
  copia otra cosa o un caso sale distinto.

### Íconos: uno por idea (revisión 2 del 11 nov 2026)

VR-A (9 dic 2026): una acción dice siempre el mismo verbo con el mismo ícono: «Guardar en…» con el marcador, «Ver» (nunca «Ver ahora»), «Quitar de…» con el menos y la basura solo para borrar de verdad; `DesignRulesTests.testOneVerbAndIconPerAction` lo vigila.

Un renglón se ve igual en toda la app porque todos salen del mismo esqueleto (`DSRowShape`): `DSRow`, `DSListRow`, `PlayerMenuRow` y `LessonRow` solo eligen sus medidas, y lo que carga es siempre `DSLoadingState`; `DesignTests` y `DesignRulesTests+ExceptionBudget` impiden un renglón, una ruedita o un aire con número fuera del catálogo, y una pieza del catálogo que nadie usa.

Cada idea tiene un solo símbolo del sistema y vive en `DS.Symbol` (`ios/App/Sources/Design/Icons.swift`). Nunca un carácter
de texto como ícono («✓», «↻», «☰», «✕», «△», «▲»), en ningún archivo de la app: se usa el símbolo. Las estrellas «★» y «½» de Letterboxd no son íconos: son su forma de
escribir la calificación. `DesignTests.testOneIconPerIdea` revisa que cada símbolo de `DS.Symbol` esté en esta tabla y que no
haya caracteres de texto usados como ícono.

**Un ícono no dice dos cosas** (JP-1A y JL-B, 15 dic 2026): la palomita en círculo es «Vista» y nada más. Tu partida al día
con la TV es la TV con palomita (símbolo propio, `Image(ds:)`), un juego en tu iPhone es el iPhone con palomita, y cada
estado de tu partida lleva el suyo, el mismo en la ficha, la hoja «Partidas» y el telón (antes un puntito de color); alerta
el ámbar junto con la forma, nunca el color solo. La misma `testOneIconPerIdea` lo cuida.

| Idea | Símbolo | Dónde |
|---|---|---|
| Guardar en una lista | `bookmark` (`DS.Symbol.save`) | Botón «Guardar» de la ficha, Mi lista |
| Nueva lista (solo eso) | `plus` (`DS.Symbol.newList`) | «Lista nueva…» al guardar o mover |
| Quitar de una lista (no borra) | `minus.circle` (`DS.Symbol.removeFromList`) | «Quitar de Mi lista», «Quitar de esta lista» |
| Guardar el momento de un juego | `square.and.arrow.down` (`DS.Symbol.saveState`) | Pausa del juego: «Guardar momento», «Guardado rápido» |
| Ya está guardado | `bookmark.fill` (`DS.Symbol.saved`) | El mismo botón, relleno |
| Favoritos | `heart` / `heart.fill` (`DS.Favorites`) | «Guardar en…» |
| Descargar a este aparato | `arrow.down.circle` (`DS.Symbol.download`) | Ficha, episodios |
| Seguir una descarga en pausa | `arrow.down` (`DS.Symbol.resumeDownload`) | Anillo de descarga |
| La nube (Real-Debrid) | `icloud.and.arrow.down` (`DS.Symbol.cloud`, `cloudFill`) | Versiones, pedidos |
| Cancelar o quitar un pedido | `DS.Symbol.cancelRequest`, `removeRequest` | Pedidos a la nube |
| Lo que la app hace sola | `arrow.triangle.2.circlepath` (`DS.Symbol.automatic`) | Descarga inteligente |
| Más detalle (ⓘ) | `info.circle` (`DS.Symbol.info`) | Versiones, complementos, reproductor |
| Saltar segundos | `gobackward.10` / `goforward.10` (`DS.Symbol.skipBack`, `skipForward`) | Reproductor, control |
| Mostrar u ocultar el teclado del control | `keyboard` / `keyboard.chevron.compact.down` (`DS.Symbol.keyboardShow`, `keyboardHide`) | Control |
| Saltar 5 en la fila de la TV | `arrow.left.square` / `arrow.right.square` (`DS.Symbol.rowBack`, `rowForward`) | Control |
| Hecho | `checkmark` (`DS.Symbol.done`) | «En la TV» de la voz |
| Ordenar | `arrow.up.arrow.down` (`DS.Symbol.sort`) | El orden de cada lista (`DSSortMenu`, `ListSortMenu`) |
| Ordenar y filtrar, o «nada con estos filtros» | `line.3.horizontal.decrease.circle` / `.fill` puesto (`DS.Symbol.sortFilter`, `sortFilterOn`) | La barra de arriba (`ListFilterGlyph`) y los vacíos por filtro |
| Aprende | `graduationcap` (`DS.Symbol.learn`) | Ajustes › Aprende y la portada de Aprende; antes el destello, que es de Explorar (AJ-A, 20 nov 2026; `testSparklesOnlyMeansDiscover`) |
| La versión recomendada | `sparkles` (`DS.Symbol.recommended`) | «Versión»; la leyenda de la primera vez lo explica |
| Acomodar los subtítulos escuchando la voz | `waveform` (`DS.Symbol.autoSync`) | Panel de subtítulos: «Acomodar solo» |
| Lista al instante (ya en la nube) | `bolt.fill` (`DS.Symbol.instant`) | «Versión», reproductor; la leyenda lo explica |
| ¿Otro título? (el nombre dice otro año) | `questionmark.circle` (`DS.Symbol.otherTitle`) | «Ver todas las versiones»: explicado una vez arriba |
| Cambiar de versión para oír ese idioma | `arrow.triangle.swap` (`DS.Symbol.switchVersion`) | Reproductor › Audio, los idiomas de otra versión |
| La que estás viendo | `checkmark` (`DS.Symbol.current`) | «Ir a una sección» de las listas |
| Subtítulos apagados | `character.bubble` (`DS.Symbol.subtitlesOff`) | «Audio y subtítulos» › Apagados |
| Buscar otro idioma | `magnifyingglass` (`DS.Symbol.otherLanguage`) | «Audio y subtítulos» › Otro idioma |
| Sin conexión | `wifi.slash` (`DS.Symbol.offline`) | «Audio y subtítulos», sin red |
| Sincronía de los subtítulos | `timer` (`DS.Symbol.subtitleSync`) | «Audio y subtítulos» › Sincronía |
| Sincronizar con una línea | `text.line.first.and.arrowtriangle.forward` (`DS.Symbol.syncWithLine`) | «Audio y subtítulos» |
| Regresar el ajuste a cero | `0.circle` (`DS.Symbol.resetDelay`) | Sincronía, «Volver a cero» |
| Tamaño de los subtítulos | `textformat.size` (`DS.Symbol.subtitleSize`) | «Audio y subtítulos» › Tamaño |
| Pista de audio | `speaker.wave.2` (`DS.Symbol.audioTrack`) | «Audio y subtítulos» › Audio |
| Versión del video | `square.stack` (`DS.Symbol.videoVersion`) | «Audio y subtítulos» › Versión |
| Subtítulos para sordos | `ear` (`DS.Symbol.hearingImpaired`) | Versiones de subtítulos, con la palabra |
| Subtítulos forzados | `quote.bubble` (`DS.Symbol.forcedSubtitles`) | Versiones de subtítulos, con la palabra |
| Una versión de subtítulos | `captions.bubble` (`DS.Symbol.subtitleVersion`) | Versiones de subtítulos |
| Marcar como visto | `checkmark.circle` / `checkmark.circle.fill` (`DS.Symbol.watched`, `watchedFill`) | Mosaico «Vista» de la ficha (lleno y en verde: ya la viste) |
| Volver a empezar | `arrow.left.to.line` (`DS.Symbol.restart`) | «Desde el principio», junto al avance (R1) |
| Tu nota | `note.text.badge.plus` / `note.text` (`DS.Symbol.addNote`, `note`) | Al final de «Tu calificación» |
| Calificar | `star` (`DS.Symbol.rate`) | «Calificar la temporada», en el menú de «Vista» |
| De este episodio en adelante | `arrow.right.circle` (`DS.Symbol.fromHereOn`) | «¿Para el resto de la serie también?» › «Sí, desde aquí» |
| Solo este episodio | `1.circle` (`DS.Symbol.onlyThisOne`) | «¿Para el resto de la serie también?» |
| Salir del reproductor | `rectangle.portrait.and.arrow.right` (`DS.Symbol.leavePlayer`, igual a `leave`) | «¿Sigues viendo?» › «Salir» (la ✕ de la barra del reproductor) |
| Decide por mí (el sorteo), y nada más | `dice` (`DS.Symbol.decide`) | La entrada de «Decide por mí» y su vacío por filtros |
| Un título sin arte | `film` (`DS.Symbol.missingTitle`) | Póster o portada que no llegó |
| Un juego sin arte | `gamecontroller` (`DS.Symbol.missingGame`) | Caja o destacado de Juegos sin portada (no la cinta de cine) |
| Las temporadas de la dona (de cuáles sale el episodio) | `rectangle.stack.badge.play` (`DS.Symbol.channelSeasons`) | Inicio › Canales › la dona › Temporadas |
| Un Simpson al azar (la dona) | `simpsons.donut`, símbolo propio (`DS.Symbol.simpsonsDonut`) | Ajustes › Un Simpson al azar; su página |
| Repartido por décadas (una de cada época) | `calendar.day.timeline.left` (`DS.Symbol.spreadDecades`) | Filtro avanzado › Época |
| Elige entre tres (tres carteles lado a lado) | `rectangle.split.3x1` (`DS.Symbol.decideTrio`) | «Decide por mí», su primera pestaña |
| Desliza y guarda (el mazo) | `rectangle.portrait.on.rectangle.portrait.angled` (`DS.Symbol.decideDeck`) | «Decide por mí», su segunda pestaña |
| Limpiar filtros | `eraser` (`DS.Symbol.clearFilters`) | Quita los filtros activos |
| Filtros (abre la hoja de filtros) | `slider.horizontal.3` (`DS.Symbol.refine`) | «Decide por mí», el botón «Filtros» de las dos pestañas y lo de afinar en la línea de lo puesto |
| Duración | `clock` (`DS.Symbol.filterTime`) | «Decide por mí» › Filtros › Duración, y en la línea de lo puesto |
| Ánimo (sin elegir) | `face.smiling` (`DS.Symbol.filterMood`) | Lo mismo; elegido, el ícono de su ánimo |
| Calificación | la estrella de calificar (`DS.Symbol.filterRating`, igual a `rate`) | «Decide por mí» › Filtros › Calificación y Letterboxd |
| Barajar | `shuffle` (`DS.Symbol.shuffle`) | «Elige entre tres» y «Elegir por mí» en Juegos |
| Un juego que ya se juega en este iPhone | `iphone.badge.checkmark`, el iPhone con palomita (`DS.Symbol.onPhone`) | La caja de cada juego, la puerta de su consola, «En tu iPhone» y la tarjeta «En el iPhone» de su ficha (JL-B) |
| Tu partida al día con la TV | `tv.checkmark`, la TV con palomita, símbolo propio (`DS.Symbol.syncedWithTV`, `Image(ds:)`) | La línea de tu partida en la ficha, la hoja «Partidas» y lo que dice el telón (JP-1A); nunca la palomita en círculo de «Vista» |
| Tu partida va a la TV al volver a casa | `house` (`DS.Symbol.saveGoesHome`) | Línea de tu partida (gris: no hay nada que hacer) |
| Tu partida no se pudo mandar | `exclamationmark.triangle` (`DS.Symbol.saveNotSent`) | Línea de tu partida, en ámbar |
| Esta consola no comparte partidas | `tv.slash` (`DS.Symbol.saveNotShared`) | Línea de tu partida; también «La TV no responde» |
| Hay que elegir con cuál partida sigues | `arrow.left.arrow.right.circle` (`DS.Symbol.saveChoose`) | Línea de tu partida, en ámbar |
| Al abrir llega la partida de la TV | `arrow.down.to.line` (`DS.Symbol.saveFromTV`) | Línea de tu partida |
| Tu partida aún no se junta con la TV | `circle.dashed` (`DS.Symbol.saveNotYet`) | Línea de tu partida |
| El juego todavía no guarda | `exclamationmark.circle` (`DS.Symbol.saveNothing`) | Línea de tu partida, en ámbar |
| La otra partida no se borra | `checkmark.shield` (`DS.Symbol.keptApart`) | «¿Con cuál sigues?» |
| Paso · Guardar · Para hoy | `hand.thumbsdown.fill`, `bookmark.fill` (= `saved`), `pin.fill` (`DS.Symbol.matchPass`, `matchKeep`, `matchTonight`) | «Desliza y guarda»: los botones y el sello de la carta |
| Botones de otras consolas | `xmark`, `circle`, `square`, `triangle`, `line.3.horizontal`, `rectangle.on.rectangle` (`DS.Symbol.padCross`, `padCircle`, `padSquare`, `padTriangle`, `padMenu`, `padView`) | El acompañante del juego (cómo quedan los botones) |
| El mosaico | `square.grid.3x3` (`DS.Symbol.mosaic`) | La chapa de la portada de Explorar, el mosaico vacío. Solo él usa la cuadrícula de 3×3 (MO1) |
| «Lo que ves» | `chart.bar.xaxis` (`DS.Symbol.whatYouWatch`) | El índice de Explorar (antes la cuadrícula rellena, que se confundía con el mosaico) |
| Toda la serie (descargar) | `square.stack.3d.up` (`DS.Symbol.wholeSeries`) | «Descargar» de una serie (antes la cuadrícula del mosaico) |
| Cerrar y regresar | `xmark` (`DS.Symbol.close`) | Salir del mosaico en el iPad y la Mac (F1); «Cerrar» del panel de una ficha |
| Quitar (de una lista, un filtro, la búsqueda, el recordatorio de calificar) | `minus` (`DS.Symbol.remove`) | «Quitar de Seguir viendo», «Quitar de vistas», «Quitar filtros», la ficha de un filtro, «No calificar esta» (OI-8, 20 nov 2026: la ✕ es solo cerrar) |
| Salir (del video en la TV, del reproductor) | `rectangle.portrait.and.arrow.right` (`DS.Symbol.leave`) | «Salir del video», la tecla «Salir» del control, «¿Sigues viendo?» › «Salir» (OI-8) |

«Todo» del selector de tipo se queda con su 2×2 (`KindGlyph.all`): ninguna cuadrícula significa dos cosas.

### Lo que crece no choca (13 nov 2026)

Fernando, del selector de Inicio: «como que lo tocas y como que rebota de inmediato en los botones que están arriba a la
derecha». Era un resorte con rebote (`morph`, 0.22) y un renglón que, abierto, no cabía: el logo brincaba a la izquierda y la
cápsula se salía de su margen. La regla, para todo lo que se abre junto a otra cosa:

- **Lo de al lado cede primero.** Lo que crece usa `DS.Motion.grow` (resorte que se asienta casi sin pasarse) y lo que le
  deja el lugar `DS.Motion.fold` (sin rebote y más rápido). Nunca dos resortes con rebote que se acercan al mismo tiempo.
- **Abierto cabe.** El estado abierto se mide en el iPhone grande y en el SE: si no cabe, lo de al lado se va (en el SE la
  cápsula entera) o se quita aire, nunca se ensancha el renglón.
- **Abrir es más lento que cerrar.** Abrir con `grow`; cerrar con `fold`. Lo que sobra al cerrar se apaga rápido
  (`DS.Motion.fadeQuick`) antes de que lo demás se recoja: no se encima.
- **Nada nace de la nada.** Lo que llega entra desde un tamaño cercano al suyo (`DS.KindPill.enterScale`, 0.8) del lado de
  donde sale, uno tras otro (`DS.KindPill.stagger`); lo elegido viaja (un solo círculo, no dos que se cruzan).
- **Lo elegido se ve antes de recogerse, y cabe.** Tras elegir, la pastilla se queda abierta un momento
  (`DS.KindPill.settle`, 900 ms; nunca menos de medio segundo) y entonces se recoge. En ese momento las otras opciones se van
  y en su lugar se lee el nombre de lo elegido («Películas»): un ícono solo no dice qué escogiste. El círculo de lo elegido es más chico
  que su lugar (`DS.KindPill.markInset`) y la pastilla recorta: nunca se asoma por la orilla (Fernando, 13 nov 2026).
- **Todo se interrumpe.** Los resortes retoman desde donde van y un cierre que espera (`Task.sleep`) se cancela con el
  siguiente toque. Al apretar responde ya (`DS.Motion.press`). Con «Reducir movimiento», solo fundidos.

- **El subtítulo nunca se encima con los controles ni con el nombre del título** (7 dic 2026: una vez quedó sobre el
  nombre, arriba). Los controles miden en pantalla dónde termina lo de arriba y dónde empieza lo de abajo (y la tarjeta de
  «Siguiente episodio»), y el subtítulo, de texto o de imagen, arriba o abajo, baja o sube lo justo para quedar a
  `DS.Subtitle.controlsGap` de ellos (`SubtitleClearance`); nunca con un número supuesto. `SubtitleClearanceTests`.

`DesignRulesTests+Motion.swift` lo cuida: `grow` con rebote ≤ 0.1 y más lento que `fold`, `enterScale` ≥ 0.75, y el selector
de tipo (`KindPill`, la misma pieza en Inicio, Explorar y las listas) y la cápsula de Inicio sin resortes con rebote.

### Un filtro que se ve puesto, filtra (13 nov 2026)

Fernando, al pedir el pulido de «Decide por mí» (DE1): «Construye DE1 y DE2 para ver cómo se ven. Antes de decidir». La
auditoría (F3) encontró que la cápsula del tiempo decía «⏱ 1 h» y el menú lo marcaba, pero salían películas de tres horas: el
tiempo de la hora solo ordenaba.

- **Lo que se ve puesto es lo que filtra.** Un filtro que la app propone sola (el tiempo según la hora) ordena, pero no se
  enseña puesto: el ícono del tiempo no se llena ni sale en la línea de lo puesto hasta que eliges uno, y el menú trae
  «Cualquier duración» para volver.
  «Nada con…» nombra solo lo que tú pusiste (antes culpaba al «1 h» que no elegiste).
- **Agregar un filtro nunca agranda lo que sale, y ordenar no cambia cuántos salen.** Varios géneros piden los que los tengan
  todos, no cualquiera, y un género que no existe en series apaga las series. **Salvo que tú digas «Cualquiera»** (BA-G, Fer,
  14 dic 2026, como la TV): con dos o más géneros marcados, debajo «Todos · Cualquiera» y su línea («Que tenga todos a la
  vez» o «Que tenga al menos uno»); con «Cualquiera» basta uno (cada uno que agregas suma), y en series se piden solo los que
  existen ahí (sin series solo si ninguno existe). Lo puesto se dice con «y» o con «o» («Terror, Comedia o Drama»). Con cero,
  la salida que se ofrece sigue el orden de la TV: «Cambiar a «Cualquiera»», quitar cada género y luego lo demás
  (`AdvancedFilterGenreMatchTests`, `ListInsideUITests`). El piso de votos no baja por elegir un país,
  «Estrenos» o «De nicho»: lo reciente y los países donde se vota poco van en su propia búsqueda, con su piso, sin tocar el
  de los demás; y el orden no cambia el número. Con «Mejor calificadas», las filas salen solo de lo que mucha gente calificó
  (300 votos en películas, 200 en series) y el número dice «hasta», en el cajón y arriba de los resultados; al llegar al
  final, dice cuántas salieron de verdad; si alguna búsqueda no contesta, no hay número hasta que conteste, y los pósters nunca esperan al número (las
  filas se piden primero). Las páginas
  siguen el orden de punta a punta (salvo que una búsqueda no conteste: las demás siguen y la que falló vuelve en la página
  siguiente, un poco fuera de orden), ninguna se pierde al cambiar el filtro y volver, y si en
  series el cajón no puede quitar algo (Acción y Aventura son un solo género), lo dice en una línea (Fer, 13 dic 2026: «pones
  un filtro más… y te dan más resultados»; `AdvancedFilterRuleTests`, que agrega cada filtro y cada orden, y
  `FilterCursorTests`).
- **Una opción que no deja nada no se toca** («Documental · 0», «Óscar · 0»): va gris y apagada; si ya estaba puesta, sí se
  puede quitar (`DecideModel.offered`).
- **Las opciones de un filtro llevan ícono o arte**, no cápsulas de solo texto: géneros y épocas son mosaicos con su imagen
  (las épocas en la misma cuadrícula de tres: «2020s» y «90s» miden lo mismo), «Fama» es el cuadro del filtro avanzado
  (`FameQuadrant`, con cuántas quedan en cada esquina) y «Premios» las estatuillas (`FilterLogoChoice`). De qué listas usa las
  pestañas de texto (`DSTextTabs`).
- **Sin huecos ni botones que no hacen nada**: con una o dos opciones los carteles miden lo mismo y van centrados
  (`DecideTrioLayout`); «Barajar» se apaga si no hay más (`canShuffle`).
- **Sin red no se culpa a los filtros**: «Sin conexión · Reintentar» (`DecideModel.empty`: sin conexión, sin sugerencias o por
  los filtros; solo el último ofrece qué quitar). El mazo y su tarjeta de Explorar dicen lo mismo, y la tarjeta no desaparece.
- «Mi lista», Favoritos, «Tus series» y tus listas van bajo «Tus listas» en «De qué listas», no bajo «Sugerencias».
- La hoja lleva ✕; con letra de accesibilidad la cuenta baja bajo el título y la hoja se abre completa si no cabe.


- **Con los dos puntajes, tú dices si deben pasar los dos o basta uno** (Fer, 15 dic 2026: «en los dos servicios o en
  cualquiera de los dos»). Con el público y los cinéfilos puestos sale «Las dos · Cualquiera» y su línea, como en los
  géneros; lo puesto se dice con «y» o con «o» («7+ o ★3.8+»). Con «Cualquiera» se piden también las series (entran por el
  público) (`AdvancedFilterRatingMatchTests`).
- **En el filtro avanzado, los selectores van de orilla a orilla y «Limpiar» es un ícono** (FS-A y LF-A, Fer, 15 dic 2026:
  en el Duo abierto «están pegados a un lado»). «Quiero · No quiero», «Todos · Cualquiera» y el estado de las series van del
  ancho de la cuadrícula y del botón de abajo (`DSSelector.filling()`); quitar todos los filtros es un botón de ícono (la goma de borrar) junto a
  «Ver resultados», que se queda con el resto del ancho. `DesignRulesTests.testFilterSelectorsFillTheWidth` lo cuida.
### Un aviso que se va solo te deja tocarlo (14 dic 2026)

Fer, de «¿Qué tal…?» al terminar una película: «desaparece muy rápido y abruptamente».

- **Un aviso que se va solo no se va mientras lo usas**: su tiempo no corre con el dedo encima (o el puntero, en el iPad y la
  Mac; `noticeInUse`), mientras otro aviso lo tapa, ni con VoiceOver (ahí se queda hasta que lo cierres; si VoiceOver se
  apaga, vuelve a correr). Vale para `Toast` (la raíz, «Sigue en tu Orbital», el reproductor), para toda píldora con un botón
  («Orbital ajustó la imagen · ↺», «Volviste a ese momento · Deshacer») y para la pastilla de calificar,
  que dura 12 s (`DS.Rating.reminderHold`), más que los 8 s de su aviso en la TV.
- **Llega y se va con un fundido** (`DS.Motion.notice`, nunca `.move`; al irse, `DS.Motion.leave`), nunca de golpe, tampoco con
  «Reducir movimiento» (ahí `enter` y `base` no animan). Si otro aviso toma el lugar de la pastilla, ella se quita al instante
  para no encimarse y vuelve con su fundido. La cola de avisos del reproductor espera a que el de ahora se cierre de verdad.
  Lo cuida `testAutoHidingNoticesLetYouReachThem`, que revisa cada `Toast(`, cada píldora con botón y cada `withAnimation`
  que pone o quita un aviso.

### Lo que quitas se puede deshacer (13 nov 2026)

Mismo pedido (F5): «No me interesa» era para siempre (quita la sugerencia de Para ti y de la TV) y no tenía vuelta; en el mazo
solo «Guardar» tenía «Deshacer».

- **Todo lo que aparta algo de lo que te proponen avisa con «Deshacer»**: «No me interesa» («Ya no te la sugiero · Deshacer») y
  «Hoy no» en Decide; «Paso» y «Para hoy» («Para hoy · Ver ya · ↩︎») en el mazo, como «Guardar». Deshacer lo regresa a su
  lugar y vuelve a sugerirse. «No me interesa» aparta **sugerencias**, nunca lo que guardaste: un título descartado y luego
  guardado sale en Mi lista, tus listas y favoritas (`ForYou.isYours`, `ForYouTests.testDismissedStillShowsInYourOwnLists`).
- **Lo que sale del aparato espera a que ya no se pueda deshacer**: a la TV se le avisa «No me interesa» al quitar otra o al
  cerrar la hoja (`DecideModel.commitDismissals`), nunca en el momento.
- Los avisos de una hoja o pantalla completa van dentro de ella (`BannerView` con `coverShowsNotices`), no detrás, y **nunca
  tapan el botón principal**: en Decide van sobre los carteles, encima del nombre y de «Ver» (7 dic 2026: «Hoy no · Deshacer»
  tapaba «Ver», que se leía a través). Lo cuida `testNoticeNeverCoversTheMainButton`.
- Una hoja a la medida no cambia de alto al pasar de una propuesta a otra: un renglón reservado nunca queda vacío (7 dic
  2026, «Otras tres» la subía y bajaba). Lo cuida `testDecideSheetKeepsItsHeight`.
- El dado es solo «Decide por mí» (tabla de íconos).
- **Dos «Deshacer» seguidos no se pisan** (30 nov 2026): quitas dos títulos y los dos avisos «Quitada de Mi lista» se pueden
  deshacer; el segundo espera detrás del primero (`NoticeCenterTests`). «Deshacer» de «La dejé» con varias series regresa
  la campana de las que seguías (`FollowHideTests`), y borrar una descarga la pausa al momento: no sigue bajando mientras
  se puede deshacer, y «Deshacer» la reanuda (`DownloadsReviewTests`).
- **Todo lo que quita o borra se ve rojo**: el botón que sale al deslizar una fila («Quitar», «Borrar», «Olvidar», «Esconder»)
  lleva `role: .destructive` y `.tint(DS.danger)`; el tinte de la app lo dejaba blanco (Ajustes › Juegos, 4 dic 2026).
  `DesignRulesTests+Destructive.swift` lo cuida.
- **Todo «Quitar de …» de un título avisa con «Deshacer»** (Mi lista, una lista, favoritos y Seguir viendo). Si quitarlo borra
  algo que no se recupera al volver a agregarlo (tu avance en Trakt), sale de la pantalla al instante y del aparato hasta que
  el aviso ya se fue (`HomeModel.dismiss(_:undoWindow:)`, `DS.Timing.undoCommit`). Nació en el recorrido de la Mac del 16 nov
  2026: «Quitar de Seguir viendo» no tenía vuelta. Lo cuidan `DesignRulesTests+Quitar.swift` y
  `ScreenModelsTests.testRemovingFromContinueWaitsForUndoBeforeLeavingThePhone`.
- **«Borrar» una descarga también avisa con «Deshacer»** (una descarga, un título o una temporada): sale de la lista al
  instante y el archivo se borra hasta que el aviso ya se fue (`DownloadsModel.deleteWithUndo`, D1-A, Fernando, 16 nov 2026:
  volver a bajarla tarda y gasta datos). Ningún «Borrar» de Descargas llama a `delete(` directo. Lo cuidan
  `DesignRulesTests+Quitar.swift` (`testDeletingADownloadOffersUndo`) y
  `ScreenModelsTests.testDeletingADownloadCanBeUndoneUntilTheNoticeIsGone`.
- **Una descarga empieza solo si cabe entera** (30 nov 2026): cuenta lo que le falta, lo que todavía les falta a las otras
  que bajan al mismo tiempo y, en una grande que baja en partes, el lugar para juntarlas al final (`Downloads.reserve`). Antes
  dos descargas cabían cada una por su lado y la segunda se quedaba sin lugar a medio camino.
  `DownloadsTests.testResumingCountsWhatTheOthersStillNeedAndTheAssemblyFits`.
- **Lo descargado funciona igual sin red** (30 nov 2026): la ficha de la serie se guarda al descargar, así sin conexión el
  reproductor sabe el nombre del episodio y cuál sigue (`ScreenModelsTests.testAnOfflineSeriesStillKnowsItsNextEpisode`);
  y si terminas uno sin red con «Bajar el siguiente» prendido, el siguiente queda apartado y se pide al volver a la app con
  conexión (`DownloadsModel.retryPendingNext`, `testTheNextEpisodeWaitsForTheNetworkInsteadOfBeingLost`).
- **«Deshacer» regresa todo lo que el toque cambió** (30 nov 2026): «Marcar como vista» desde un póster de Mi lista y luego
  «Deshacer» regresa la película a su lugar en la fila y a «Seguir viendo» donde ibas; «Quitar de vistas» de un episodio
  marcado por error regresa «Sigue» a ese episodio, no al siguiente (`WatchService.beforeMark`). «Quitar de vistas» de una
  temporada o de toda la serie regresa «Sigue» al primero que quitaste (sin nada visto, al principio y fuera de Seguir
  viendo); marcar con una fecha pasada pasa al siguiente igual, y un especial no mueve dónde vas (`SigueEdgeTests`). Lo cuidan
  `ViewingsTests` (`testDeshacerRegresaDondeIbas`, `testQuitarDeVistasRegresaElEpisodio`) y `DesignRulesTests+Quitar.swift`.
- **Lo que haces con varios elegidos toca solo lo que ves** (28 nov 2026): si un filtro esconde algo que habías elegido, deja
  de estar elegido y la cuenta lo dice; la barra de abajo nunca actúa sobre lo que no tienes enfrente (`ListSelection.keepOnly`
  desde `SelectionHeader`). Lo cuida `DesignRulesTests+Quitar.swift` (`testTheSelectionBarOnlyActsOnWhatYouSee`).

Lo cuidan `DecidePolishTests` (OrbitalModelsTests) y `DesignRulesTests+Decide.swift`. En la TV: «No me interesa» de su Decide
tampoco tiene «Deshacer» (pendiente en el registro de paridad); lo demás de la TV no cambia.

### Deshacer lo recuperable, confirmar solo lo que no vuelve (9 dic 2026)

Lo que se puede regresar (quitar de una lista, borrar una descarga, «Hoy no») se hace al momento y avisa con «Deshacer»;
nunca pregunta antes. Solo lo que no vuelve con un toque pide confirmación antes: quitar tu clave de TMDB (habría que pegarla
otra vez), «Volver a lo recomendado» de Torrentio, desvincular una cuenta. Ninguna acción pregunta y además ofrece
«Deshacer». Lo cuida `DesignRulesTests+Destructive.swift` (`testIrrecoverableRemovalsAskFirst`).

### Lo que se consulta va por la pila; lo que se decide en un momento va en hoja (RU-B, 9 dic 2026)

Una pantalla que se lee, se recorre o se vuelve a visitar (Lo que ves, Wrapped, Premios, una lista completa, Ajustes) entra
empujada en la pila de su pestaña, con «atrás». Lo que se decide en un momento y se cierra (Decide por mí, la ruleta, elegir
versión, una confirmación) va en hoja. Lo que ya existe se queda donde está (Fernando, 9 dic 2026); lo nuevo sigue la regla.

### Biblioteca: una pantalla de filas (BI-A, 9 dic 2026)

Sin pestañas de texto arriba ni pestañas dentro de pestañas: una sola pantalla con Descargando (primero, solo si algo baja),
En este iPhone, Mi lista, Viendo, Vistas, Tus listas y Mi media, la misma `LibraryHome` del iPad y la Mac. Cada fila abre su
lista completa encima. Los nombres son siempre esos: ni «Guardado» ni «Lo tuyo» como nombre de una parte. La marca de la
pestaña cuenta solo lo que baja a este aparato (lo de la nube se ve en su fila). Lo cuida
`ScreensUITests.testBibliotecaEsUnaPantallaDeFilas`.

### Una lista por dentro (LI-A, 14 dic 2026)

Toda lista abierta (un premio, una temporada, un género, un estudio, un año, una de «Descubre», un estante de Para ti, los
rankings de una plataforma, tus listas y los resultados de la búsqueda avanzada) se ve igual, como en la TV (Fer, 11 dic 2026: «Navidad… muy chico, no había un
fondo… una nueva receta para corregir todos a la vez»): **detrás, su arte borroso y teñido con su color; adelante, su emblema
grande y el nombre en letra de título. Bajo cada póster, el dato se mantiene en un renglón y a la misma altura en toda la fila**.
En las cuadrículas de Estudios, Premios, Temporadas y Años se reservan dos renglones para el título.
Premios identifica la fecha de la ceremonia con «Premio · 2023». Las otras listas muestran el estreno cuando se conoce
y Años evita repetir la fecha de la cabecera. El nombre pasa a la barra de arriba cuando el grande sale de la pantalla. Una sola receta:
`.listInside(title:art:tint:)` (`Design/ListInside.swift`) con el encabezado de siempre en su estilo de lista
(`DSPageHeader(style: .inside…)`) y sus medidas en `DS.ListInside`. Los resultados de la búsqueda
avanzada son una lista más (RS-B, Fer, 14 dic 2026: «como la TV»): «Con tu filtro», sin emblema, con la cifra debajo («24
títulos», y «antes de quitar lo que ya viste» pegado a ella); lo filtrado lo dicen sus cuadritos, y los géneros, en el
orden en que los marcaste (GO-B), nunca en el del catálogo ni en el revuelto de un conjunto (recorrerlo, unirlo o filtrarlo). Lo cuidan `DesignRulesTests+ListInside`, `DesignRulesTests+GenreOrder` y `ListInsideUITests`.

### Una pregunta, una puerta (13 nov 2026)

DE2 (Fernando: «Construye DE1 y DE2 para ver cómo se ven»): «¿Qué vemos?» tenía dos puertas en Explorar (el dado de la barra y
la tarjeta «¿Qué vemos hoy?») que llevaban a dos pantallas con filtros distintos.

- **Una pregunta tiene una sola puerta y un solo nombre**: «Decide por mí» (tarjeta `DecideDoor`, arriba de todo en Explorar y solo
  ahí: QV-A, Fernando, 9 dic 2026, como la TV; Inicio es lo tuyo; el abanico sale de lo mismo que alimenta la hoja,
  `ParaTiModel.decideFan`). **La puerta abre la hoja donde estás** (`DecideSheet`), con lo mismo que en Explorar (`decidePool`: «Porque viste», el mosaico y cada estante que se
  ve); si aún no carga, la hoja dice que carga en vez de abrirse vacía. Adentro, las maneras de contestarla son pestañas (`DSTextTabs`): «Elige entre tres» y «Una por
  una», con los nombres de la TV.
- **Las pestañas de una misma pregunta comparten sus filtros**: lo que pones en «Filtros» filtra las dos
  (`DecideModel.deckPool`); el tiempo y el ánimo son solo de «Elige entre tres» (son de esta noche).
- No se agrega otra puerta (otro botón en la barra, otra tarjeta) a algo que ya tiene la suya.

Lo cuida `DesignRulesTests+Decide.swift` (`testOneQuestionOneDoor`) y `DecideDeckTests`.

### Una hoja, un renglón de controles; lo puesto se dice en una línea (13 nov 2026)

Fernando, al quedarse con DE2: «Solamente ayúdame a pulir dentro de las tres que caben y una por una. Porque las veo un poco
crudas». Arriba había cuatro renglones (la cuenta, las pestañas, el tipo y una rejilla de cápsulas «⏱ Cualquier duración ⌄»)
y las dos pestañas tenían filtros distintos y en otro lugar.

- **Un renglón de controles por hoja**, debajo de sus pestañas y **idéntico en todas ellas**: el tipo (`DSKindFilter`) a la
  izquierda y **un solo botón «Filtros»** a la derecha (`DSFiltersButton`, el mismo círculo de vidrio que la pastilla del
  tipo; Fernando, 13 nov 2026: en lugar de cuatro íconos), con el mismo ícono, lugar y numerito en las dos pestañas. Siempre
  en un renglón: los dos son de tamaño fijo (hasta xxxLarge) y caben juntos aun en un SE.
- **Una sola hoja de filtros** (`DecideFilters`), por secciones con los encabezados de dos niveles: «Esta noche» (duración y
  ánimo), «Qué tan buena» (calificación, según quién, Letterboxd, fama, premios), «Qué tipo» (géneros, época) y «De dónde»
  (listas, lo ya visto). En una pestaña donde una sección no aplica (el mazo: «Esta noche») se ve apagada y lo dice; nunca
  desaparece lo que cuenta en el numerito. Las opciones son baldosas con ícono **y nombre** (`DecideChoice`) o con su arte
  (`DecideTile`), con cuántas quedan; arriba, cuántas opciones quedan mientras eliges; abajo «Ver N»; arriba a la derecha
  «Quitar filtros» (todo menos el tipo). Se aplica al regresar, y solo si cambió algo.
  Las baldosas de una fila miden lo mismo y todas las filas cuelgan de las mismas orillas (ver «Un número dice lo de
  ahora»).
- **Puesto se ve**: el botón se llena de su tinte y lleva cuántos hay; cada sección tiene el suyo (`DS.DecideLive`). Sin
  cápsulas de texto.
- **Lo puesto se dice en una línea** debajo del renglón («1 h · Ligero · 7+ · Comedia», cada parte con el color de su
  sección), y tocarla ofrece «Cambiar filtros», quitar cada uno o todos. Sin nada puesto, la línea no existe (no queda «Sin
  filtros» ni un hueco).
- **La cuenta va junto al título** («128 opciones»), no en su propio renglón.

### Un número dice lo de ahora; las filas de opciones son parejas (13 nov 2026)

Fernando, la hoja de filtros: en «Calificación» las baldosas decían «0» mientras arriba decía «33 opciones». Causa: los
números se calculaban dentro de una rejilla perezosa (`LazyVGrid`), que guarda sus celdas de la primera vez; los datos de
Cinemeta llegaban después (y avisaban), la cuenta de arriba subía y las baldosas no. Además, lo que llegaba antes de
TMDB o Letterboxd creaba un detalle vacío y la calificación de IMDb ya no se pedía.

- **Qué dice cada número** (`DecideModel.tally`): arriba y «Ver N», cuántas quedan con lo puesto; cada baldosa, cuántas
  quedarían **si eliges esa**, con todo lo demás puesto (en los grupos de varias —géneros, épocas, premios— con esa sola en
  su grupo). La baldosa elegida dice lo mismo que arriba. En «Desliza y guarda» todo cuenta como el mazo (sin tiempo ni ánimo).
- **Un número dice todo y en singular cuando es uno** (30 nov 2026): «1 h 59 min», no «1 h» (`WatchingStats.hoursAndMinutes`,
  `WatchingTimeWordsTests`); «1 estrella», «Te queda 1 día», «Venció ayer»; una colección cargada cuenta lo que trae, no un
  número fijo, para poder llegar a completa (`RepisaModelTests`); los estrenos de un día van por temporada y dos episodios
  sueltos dicen «E1, E3», no «E1–E3» (`AiringLabelTests`). Con la app en inglés vale igual: cada conteo con su forma de
  uno («1 day», «1 movie», «Trying 1 source…»), los géneros, países y décadas en el idioma de la app y los errores que
  arma `humanize` traducidos (`HumanizedInEnglishTests`; el escáner de `scripts/ios_strings.py` ya ve los textos que empiezan
  con número).
  VoiceOver también: «1 puesto», «1 susto por delante», «1 opción», «1 día con algo visto», y el conteo que se lee es el que
  se ve (`DesignRulesTests.testSpokenCountsSaySingularForOne`). Y lo escrito igual: «1 descarga», «1 semilla», «1 temporada»
  (`testWrittenCountsSaySingularForOne`; en «Más opciones» del control decía «1 descargas», 30 nov 2026).
- **Un número que aún no se sabe no se enseña**: nunca un «0» que luego resulta 12 (`Tally.shown` es nil mientras falta
  saber) y la baldosa no se apaga. Arriba dice «Buscando opciones…».
- **Los números se calculan en el `body` de la hoja**, no dentro de una celda perezosa: una lista de opciones con números
  va en `DecideChoiceGrid` (un `Grid`). Lo que llega en segundo plano avisa **una vez por tanda** (`describe`, cada tanda de
  12), no una por título; elegir una propuesta junta sus tres campos en un aviso (`coalescing`).
- **Las baldosas de una fila miden lo mismo** (ancho y alto, aunque una parta su nombre en dos renglones o aún no tenga
  número: el renglón del número siempre se aparta) y **todas las filas usan las mismas columnas**: tres (el ánimo, dos por
  dos); con letra de accesibilidad, dos.
- «Quitar filtros» es texto discreto arriba a la derecha y solo aparece cuando hay algo que quitar.
- Los logos de «Según» caben en el mismo ancho (`DS.Filter.ratingLogo`): IMDb y TMDB ya no se ven más grandes que Trakt.

Lo cuidan `DecideCountsTests` (OrbitalModelsTests), `testFilterNumbersAreFreshAndRowsEven` y `DecidePolishUITests`
(mide filas, márgenes y que arriba = «Ver N» = la baldosa elegida).

### Un botón fijo abajo deja ver lo que pasa debajo (13 nov 2026)

«Ver 33» tapaba a medias los logos de «Según». **Un botón o barra fija al pie de algo que se desliza va en
`safeAreaBar(edge: .bottom)`**: lo que pasa por debajo se funde y el último renglón se puede subir por encima. Nunca
`safeAreaInset(edge: .bottom)`, salvo sobre algo que no se desliza (la cámara del lector QR, con `ds-exception`). En una
lista va con `dsBottomBar`: lo que se desliza se desvanece justo arriba del botón (`DS.Size.bottomBarFade`) y nada queda
cortado a la mitad detrás de él (7 dic 2026: «Ver 29» tapaba IMDb, Rotten y TMDB; el borde suave de iOS no salía en las hojas). Arreglados
también la guía, el filtro avanzado, «De qué listas», la barra de elegir varios de Mi lista y la de «Lo que sigue» de la
repisa. Lo que se desliza nunca se lleva los botones fijos: si no cabe (letra muy grande), solo lo de arriba se desliza y
el botón se queda abajo, a la vista (14 dic 2026: en la pausa de los juegos, «Volver | Seguir» quedaban al fondo de lo que
se deslizaba; igual en la de las consolas), ni aunque vayan dentro de otra pieza con nombre. Y es un solo `ScrollView` que
se desliza solo si no cabe, no dos copias que se turnan: cada copia guarda lo suyo y, al crecer algo, saltaba a la otra (en
la pausa, «Tus momentos» se cerraba solo). Lo cuida `testFixedBottomButtonLetsContentShowThrough`.

### Los datos son de la carta que se ve (13 nov 2026)

En «Desliza y guarda», al tocar «Paso» la carta salía volando pero debajo seguía escrito su nombre un segundo, ya con la siguiente
arriba. **Lo que describe una pieza que se va cambia en cuanto se va, no cuando el modelo la quita**: el mazo marca la que
va volando (`leaving`) y los datos son de la primera que no se está yendo. Lo cuida `testCardInfoFollowsTheVisibleCard`.

### VoiceOver y el logo dicen el nombre que se lee (13 nov 2026; el logo, 26 nov 2026)

El cartel elegido de «Elige entre tres» se anunciaba «The Office» y debajo se leía «La Oficina». **La etiqueta de accesibilidad
de un título usa `titleName`, igual que el texto que se ve**, nunca `.title` crudo. Lo cuida `testSpokenTitleIsTheShownTitle`.
**El letrero (logo) de un título también dice el nombre que se lee** (PU2-A): el logo llega con el nombre de la fuente, casi
siempre en inglés («MOBLAND» sobre «Tierra de Mafia»); si no coincide, va el nombre en letra (`titleName.logo(…)`; en la ficha `model.logo(shown:)`, que compara con `originalTitle`;
`DisplayTitle.logoFits`). Ficha, portada, mosaico, tarjetas y canales. Lo cuida `testLogosSayTheShownName`.
**Inicio usa la entrada para preparar lo primero que se ve.** La portada muestra el nombre mientras llega el logo y se apoya en una imagen ligera mientras prepara la definitiva. Sigue cargando las vecinas y las primeras tarjetas de las filas mientras ya se puede usar Inicio. La preparación de Buscar espera a que termine la entrada y abre de inmediato si se toca su pestaña. El destacado y sus sugerencias excluyen futuros estrenos. Si una obra es de este año, deben conocer cuándo salió antes de ofrecerla. El ranking conserva el arte de su fuente aunque falte una ficha. Lo cuidan `testSearchWarmupWaitsForTheEntrance`, `testHomeCacheKeepsReleasedTitlesAndDropsUpcomingAndUnverifiedPremieres` y `testNetflixKeepsTheOfficialImageAtAnUnidentifiedRank`.

**Cada cosa se lee una vez** (30 nov 2026): un póster junto a su nombre se esconde a VoiceOver (`.accessibilityHidden`),
si no se oía «The Office, La Oficina». `testAPosterNextToItsNameIsNotReadTwice`. Las barras fijas que no crecen con la letra
(el control de la tele, las pestañas de filtros, la portada) enseñan su nombre en grande al mantener el dedo
(`.accessibilityShowsLargeContentViewer`, `DesignTests.testFixedBarsStopGrowingWithTheText`).

### «Todas» elige solo lo que se ve (27 nov 2026)

Con un filtro puesto, «Todas» tomaba también los títulos escondidos y «Quitar» se los llevaba. Toda lista que ofrece elegir
varios saca «Todas» de `ListBarParts.visible`; lo cuida `DesignRulesTests+Selection`.

### El título de una pantalla va junto a «‹» (TD1, 27 nov 2026)

En el iPhone el título de toda pantalla que se abre encima va a la izquierda, justo después de «‹», siempre: iOS lo centraba si
cabía y si no lo mandaba a la izquierda, y dos páginas de Ajustes seguidas se veían distintas (Fernando: «siempre a la izquierda
en todos iPhones… más fácil mantener»). Se pide con `dsInlineTitle`; en el iPad y la Mac queda el del sistema. Las hojas con
«Cancelar» a la izquierda lo dejan al centro. Lo cuida `DesignRulesTests+InlineTitle`.
**Y dice su título y nada más (1 dic 2026, pulido de Juegos):** la página de una consola salía con su nombre y «12 juegos»
debajo en otra letra, sin alinear con «‹» (Fernando, en el Duo: «la barra de arriba no está centrada y tiene tamaños de letra
distintos»). Sin subtítulo en la barra: un dato de la página va en la página. Solo las pestañas y las pantallas con su
encabezado grande (Lo que ves, Colecciones) usan el título del sistema. Prueba: `testPushedScreensSayOnlyTheirTitle`.
**La portada de Juegos nunca sale de la pantalla (5 dic 2026, JH-B):** al bajar, se vuelve una barra fija arriba con su arte, su nombre y «Jugar»; al volver arriba, regresa la grande. Prueba: `testGamesHeroNeverLeavesTheScreen` y `testHeroTurnsIntoABarWhenScrollingAndBack`.

**Toda pestaña enseña su título grande en reposo (4 dic 2026):** en Juegos el título «Juegos» solo salía al deslizar, porque la portada subía hasta arriba y lo escondía; en las demás pestañas se ve siempre. El título de una pestaña no depende de lo desplazado ni de que haya portada: la portada empieza debajo. Prueba: `testEveryTabShowsItsBigTitleAtRest`.

### La ficha de un juego dice lo mismo que la de la TV (1 dic 2026)

Fernando vio las fichas de los juegos «sin metadata»: la TV tenía de qué trata, el año, los géneros, el estudio y los
jugadores, pero no los mandaba. Ahora van en la lista de juegos (`/api/companion/games`) y la ficha los pone como la de una
película: el nombre con su línea de datos (`DataLine`), la acción, de qué trata con «más» (`FoldingText`) y «Detalles». Y la
lista **nunca espera a recorrer carpetas**: contesta con lo último que se supo y lo pone al día por detrás (con un juego de PS3
tardaba minutos y la ficha se quedaba vacía); la portada y el fondo se piden a su tamaño, no el original. Pruebas:
`tests/test_companion_games_fast.py` y `GameFactsTests`.

**Sin la TV, un juego ya bajado conserva su ficha y su arte (4 dic 2026):** la app guarda la última respuesta de la TV entera (sinopsis, año, géneros, estudio, jugadores y el arte) y, de lo que ya está en el iPhone, las imágenes mismas (`GamesMemory`); antes, sin la TV la pestaña salía sin catálogo y el juego sin arte ni datos. Prueba: `GamesMemoryTests`.

### La caja de un juego tiene la forma de la de su consola (1 dic 2026)

Fernando, en su Duo: «las cajas del Game Boy Advance son cuadradas» y las carátulas «se ven como que un poquito cortadas».
Toda caja iba en 3:4 y la portada llenaba recortándose. Ahora cada consola dice la forma de su estuche (`GameConsole.boxAspect`:
GBA cuadrada, PSP alta, Switch, DVD, Blu-ray) y la portada va completa (`GameArt(whole: true)`, sobre su copia difuminada si
no tiene la forma exacta); sin fondo ancho, la ficha y «Recientes» ponen la portada completa en vez de recortarla. Las
portátiles son cada una su consola, como en la TV (Game Boy Advance, Nintendo DS, PSP; ya no «Portátiles»).
**Cada caja va pegada a su nombre, y los nombres de una fila empiezan a la misma altura** (2 dic 2026, Fernando: «solamente
con el título alineado abajo»): la caja más baja se para abajo de su hueco y el aire queda arriba, nunca entre la portada y
el título. Prueba: `DesignRulesTests.testGameBoxesKeepTheirConsoleShapeAndWholeCover`.

### Descargas de juegos, en un solo lugar (1 dic 2026)

Fernando: «un solo lugar con todo lo que se baja». En la portada de Juegos, la fila «Descargas» trae primero lo que va
bajando (cuánto va, en la esquina de su caja) y luego lo que ya está en tu iPhone; su encabezado abre la página con
«Bajando» (avance, velocidad y cuánto falta; pausar y reanudar ahí mismo), «En tu iPhone» (con sus extras, como la TV) y
«Para bajar». La velocidad sale de lo que avanzó entre lecturas (`GamesCatalog.trackSpeeds`) y la ficha la dice con las
mismas palabras (`GameItem.downloadLine`). Prueba: `GamesPolishUITests.testDownloadsInOnePlace`.
Una fila recortada de Juegos se abre entera con la flecha de su encabezado: «En tu iPhone» abre tus juegos aquí y «En la TV»
abre todos los de la TV, separados por consola (Fer, 15 dic 2026). «Para bajar» trae todo lo que corre aquí, los de Switch
también, aunque los arme tu Mac. Prueba: `DesignRulesTests.testCutGameRowsOpenTheirWholeList`.
Al terminar se celebra donde estés (CD-B, Fernando: «vamos con tu recomendación»; `Platform/GameReady.swift`): en su ficha, la
palomita de «listo» sobre el arte con su vibración (sin aviso); en otra pantalla, el aviso de arriba con la caja del juego y
«Jugar» (varios a la vez, un solo aviso; nunca encima del reproductor: espera a que salgas); con la app cerrada, la
notificación del iPhone. VoiceOver lo dice. Pruebas: `testDownloadsInOnePlace`, `testTheCardCelebratesWithoutANotice`.

### Portada, ficha y horizontal de Juegos (1 dic 2026)

JP-A, JF-A y JH-A (Fernando: «vamos con sus recomendaciones», https://claude.ai/artifact/3AT54TQeaSUSzAgvzed2gS). La
portada es un escaparate: tu juego al frente con su fondo, «Jugar» y «Ficha» (`games-hero-info`), y debajo filas por
estado: «Seguir jugando», «En tu iPhone» (lo que baja va al frente; su encabezado abre «Juegos en tu iPhone»), «En la TV»
(DS-A, 2 dic 2026: antes «Bajando» era otra fila que abría la misma página). **Cada juego sale una sola vez** (PJ-A, 2 dic
2026, https://claude.ai/artifact/9tv4HjKMr9KTMten1XGyTm): lo que ya está al frente o en «Seguir jugando» no se repite abajo; el
frente dice «Jugar aquí» o «Se juega en la TV»; las consolas van al final en una tira de puertas chicas (`GameDoor(compact:)`)
con «Favoritos» al frente, que abre tus juegos con ese filtro (ya no es fila). Prueba: `testEachGameOnceAndFavoritesIsADoor`. Sin nada jugado, el frente es un juego de tu TV («De tu TV»). La ficha
lleva el fondo grande con la caja encima y lo que se sabe en piezas con ícono (`GameFactTiles`: jugadores, género, estudio,
tamaño, dónde se juega, cómo corre, año y tu partida); lo que no se sabe es una pieza menos, nunca un hueco. Acostado
en un iPhone (más ancho que alto), portada y ficha van en dos lados: el arte a la izquierda y lo tuyo a la
derecha, con su propio desplazamiento; en el Duo, una columna que se hace ancha (el arte arriba de orilla a orilla, «Jugar»
del ancho de la columna de una película). Pruebas:
`GamesPolishUITests.testHomeIsAShowcaseWithRowsByState`, `testFichaHasIconPiecesAndTwoSidesLyingDown`.
**Las piezas de una ficha miden lo mismo** (3 dic 2026; Fernando, de la ficha de un juego: la de «En tu iPhone» «está más
grande que las demás»): un dato corto no deja su pieza más chica que la de al lado; en películas y series, los mosaicos de
acciones ya tenían el mismo alto. Prueba: `DesignRulesTests.testFichaPiecesAreAllTheSameSize`.

**Cada caja dice cómo está su juego, y dos estados distintos nunca se ven igual (EJ-A, 2 dic 2026).** Fernando eligió el
círculo en la esquina (https://claude.ai/artifact/CngfiVNZ8MKCngPQDk8JTu). Antes, en pausa, esperando wifi y sin red se
veían igual («‖ 42 %») y la portada decía «Bajando» con la bajada parada; la que falló se veía como una nunca bajada; lo
que solo vive en la TV no decía nada. El estado sale de un solo lugar (`GameShelfState`) y lo usan la caja, la portada y
VoiceOver con las mismas palabras. Turquesa baja, ámbar está quieto o tu partida pide verla, rojo falló, ✓ ya está. Las
puertas a «Juegos en tu iPhone» están siempre a un toque (el botón de arriba en Juegos, DJ-A). Pruebas:
`GameShelfStateTests`, `GamesPolishUITests.testEachBoxSaysItsState` y `testOneRowForYourPhoneAndADoorAlwaysThere`.

**Los nombres de una fila empiezan a la misma altura (1 dic 2026).** Fernando: «el top alineado del póster, pero también el
título». En una fila o rejilla de cajas de juego, cada caja reserva el hueco de la más alta (`GameBox.slot(_:)`): la caja
va arriba y el nombre debajo del hueco, aunque las cajas sean de consolas distintas. Prueba:
`DesignRulesTests.testGameBoxesKeepTheirConsoleShapeAndWholeCover`. Igual con lo de la orilla: en los capítulos de una serie,
«Descargado», el anillo de la descarga y «⋯» van al centro de un mismo espacio de 44 pt, así quedan en una sola columna (15 dic
2026: «Descargado» se pegaba a la orilla y el «⋯» iba más adentro). Prueba: `testEpisodeRowIconsShareOneColumn`.

### Un brillo no es un segundo fondo (27 nov 2026)

Fernando, de «Decide por mí»: «tiene como que doble fondo». El resplandor del color del cartel elegido se cortaba en cuadro
dentro de la hoja. Un resplandor que flota detrás de algo es `DSGlow` (se desvanece antes de su orilla), en todas las pantallas;
lo cuida `DesignRulesTests+Glow`.

### La entrada posa entera y aterriza sobre un Inicio quieto (EN-A, 14 dic 2026)

Fer: «quiero que me ayudes a pulir la animación de entrada». Medido cuadro a cuadro el 14 dic: Inicio se armaba a la par y
se comía la primera mitad (el logotipo salía ya volando, con las letras a medias y la luna suelta), aterrizaba ~40 pt abajo
del de Inicio y saltaba, Inicio se veía a medio cargar y se reacomodaba después, y el logotipo de Inicio repetía su luna
justo al aparecer. La regla: **el logotipo se ve quieto y completo antes de volar, cae exacto encima del de Inicio y, al
abrirse el fondo, Inicio ya no se mueve.**

- `LaunchSplash` (`Design/BrandSplash.swift`) arranca su reloj cuando se midió el destino (`AppUI.homeLogoFrame`)
  y la app está desocupada (tres cuadros seguidos a tiempo), con tope de 1.2 s (`DS.Splash.waitMax`). Durante la animación
  se prepara Inicio. Antes de volar da hasta `contentWait` a la primera portada, lee el destino en ese momento y, si Inicio se mueve en el vuelo, lo sigue
  con el mismo resorte. El vuelo dura 0.8 s (`leaveSeconds`: con 0.62 el resorte aún iba ~6 pt antes de llegar) y al llegar el de
  Inicio aparece debajo y el que voló se desvanece encima (`handoff`, 120 ms).
- La luna cae a los 250 ms con resorte 0.5 s y rebote 0.3: se asienta antes del vuelo (850 ms).
- **Lo que está tapado no se pinta** (15 dic 2026). Mientras el fondo opaco de la entrada cubre Inicio, Inicio no se pinta
  (`AppUI.splashCovers`, `MainTabs().opacity`): pintarlo ahí, sin que se viera, dejaba la pose sin cuadros ~400 ms (3 de 3
  en el 17 Pro, en Release; ni el hilo principal ni la app se trababan: era el dibujo). Se destapa al despegar, todavía bajo el
  fondo que se empieza a abrir, y lo que llega tapado no hace su entrada escalonada (`Entrance`): al abrirse, ya está.
- `AppMark` no repite su entrada si ya hubo una en este arranque (`AppUI.brandEntered`).
- En un iPhone angosto (< 400 pt, sin el planeta en Inicio) aterriza la palabra y el planeta se desvanece en el vuelo
  (`AppUI.homeLogoParts`); con algo en la TV junto a la hora (solo el planeta), aterriza el planeta.
- Con «Reducir movimiento»: el logotipo quieto desde el primer cuadro, 500 ms y un fundido de 300 ms a Inicio ya cargado.
- Prueba: `DesignRulesTests+Entrada` (el orden de los tiempos, las compuertas y su tope, el destino al despegar, Inicio
  tapado sin pintarse, `AppMark` sin repetir la entrada). Para medir los ms reales en Release: `-perf` deja `splash.pose`, `splash.leave` y `splash.done`.

### Lo que cambia se ve al momento (27 nov 2026)

Una vista que recibe un modelo suelto (`let model: SavedModel`) lo sigue con `let _ = model.track()` al empezar `body`, o
recibe su `ModelObserver`; si no, no se vuelve a pintar cuando el modelo cambia (el «···» de tus listas nunca salía). Los
modelos que se siguen por propiedad (Inicio, la ficha) no lo necesitan. Y lo que hiciste no se pierde al repintarse: el modelo
de una pantalla se arma dentro de su `State(wrappedValue:)`, no antes (28 nov 2026: «¿Qué vemos?» y la guía lo tiraban en cada
repintado). Y una pieza que envuelve contenido (una hoja, una tarjeta, una fila) lo recibe ya armado, no como función que llama
después: así SwiftUI no la volvía a pintar y «Cómo lo ves» se quedaba con la palomita de antes al cambiar el idioma (30 nov
2026). Solo lo que se abre después (el destino de un enlace, una hoja) sigue como función. Lo cuida `DesignRulesTests+Repaint`.

### Lo que depende del turno se acomoda al cambiar el turno (7 dic 2026)

Lo que depende del turno del motor (mañana 5–12, tarde 12–19, noche 19–5) se vuelve a acomodar al cambiar el turno, también
con la app abierta: Para ti espera hasta el fin del turno (`secondsToTurnEnd`, `turnOver`, como `turnOver` de la TV) y lo
guardado de otro turno no se enseña al abrir. Un solo reloj (`services.now()`) y, con TV, su turno, su zona y su semilla de
«Porque viste», también en Inicio. Lo cuida `MotorTurnTests`; `-demo-turn-ends-in 20` adelanta el reloj para verlo.

### Ninguna tarea sobrevive a su vista (13 nov 2026)

Tras el congelamiento de «Desliza y guarda» el registro traía un segundo cierre (`swift::AsyncTask::completeFuture` →
`__cxa_pure_virtual`): tareas que seguían vivas después de cerrar la hoja. **Una tarea que lanza una vista se guarda y se
cancela al desaparecer** (Barajar, la carta que sale volando) y revisa `Task.isCancelled` después de cada espera; **un
modelo cerrado no empieza nada nuevo** (`DecideModel.stopped`: la hoja de filtros aplicaba al desaparecer aunque la hoja ya
se hubiera cerrado). Lo cuida `testNoTaskOutlivesItsView`.

### Los datos no se enciman con el arte; lo elegido crece (13 nov 2026)

Mismo pulido. En «Desliza y guarda» el nombre, los datos y las cápsulas de géneros iban sobre el póster con un velo, el ▶ flotaba
encima y la carta dejaba franjas oscuras a los lados; en «Elige entre tres» la elegida llevaba un marco blanco y las otras se
encogían y apagaban.

- **El arte llena su carta**: la carta mide lo que su póster (`DS.Poster.aspect`), con las esquinas y la sombra de la carta,
  y en el iPad no pasa de `DS.Match.cardMax`. Encima solo va lo que dice qué pasa al arrastrarla (el tinte y el sello).
- **Los datos van debajo, alineados a la orilla de la carta** (`MatchCardInfo`): el porqué en turquesa, el nombre y una sola
  línea «2026 · Película · Acción, Aventura, Comedia» (géneros en texto, no en cápsulas). Cada renglón aparta su lugar
  (`reservesSpace`): al pasar de carta el texto se funde y nada brinca.
- **Lo que sigue asoma**: las de atrás, un poco más chicas desde su orilla de abajo, se asoman `DS.Match.behindPeek` cada una.
  Soltada antes del umbral, la carta regresa sin rebote (`DS.Motion.snap`).
- **Las acciones son una sola familia**: Paso · Para hoy · Guardar · Ver, cuatro círculos iguales con su nombre debajo, de
  margen a margen; el color solo en las tres que mandan la carta a un lado (el de su sello). Nada flota sobre el arte.
- **Un juego de carteles**: los tres miden lo mismo y van sobre la misma base (`DecideTrioLayout`); la elegida crece un poco
  desde abajo con su sombra (`DS.Motion.grow`, la otra se recoge con `fold`). Sin marco ni las otras apagadas o más chicas.
  Sus datos van al margen con el alto apartado; Ver se estira y Barajar y «⋯» son círculos del mismo alto.

Lo cuida `DesignRulesTests+Decide.swift` (`testOneControlRowPerSheet`, `testDataDoesNotSitOnTheArt`). En la TV no cambia: su
carta ya lleva el nombre debajo del póster; revisar que sus filtros vayan en un solo renglón queda en el registro de paridad.

### Decide se siente vivo (13 nov 2026)

Fernando: «Pon un toque de color, hazlos más bonitos… poner una animación, una interacción». Lo que se toca en «Decide por
mí» responde, sin adornos que distraigan:

- **Cada filtro con su color** (`DS.DecideLive`: duración, ánimo, calificación y lo demás), sacado de los tintes de las listas;
  nunca el turquesa, que es de la voz y del porqué. Elegir llena la baldosa creciendo con un resorte corto
  (`DS.Motion.grow`), el ícono da un saltito (`symbolEffect(.bounce)`, una vez) y el teléfono marca la selección.
- **Barajar**: los tres salen encogiéndose uno tras otro y los nuevos entran subiendo en cascada; el ícono salta. Detrás de los
  tres, un resplandor suave del color del cartel elegido (`ArtTint`, el mismo de la ficha).
- **El mazo**: la carta se inclina al arrastrarla, su sello crece con el avance, las de atrás van subiendo, el teléfono da un
  toque al cruzar el umbral y la carta sale con la velocidad del dedo; los botones de abajo se encienden del color de su lado.
  Un botón manda la carta igual que el dedo.
- **Las pestañas**: la rayita viaja a la elegida y el contenido entra de su lado (`tabTransition`) con un fundido; el
  encabezado se queda quieto.
- Todo con `DS.Motion`, solo propiedades baratas (escala, opacidad, desplazamiento), interrumpible, sin animaciones sin fin;
  con «Reducir movimiento», fundidos.

### Cambiar de tipo no vuelve a barajar (13 nov 2026)

Fernando: al pasar de Todo a Películas y regresar salían otros tres. **Lo que ves con cada tipo se recuerda mientras la hoja
está abierta** (`DecideModel.switchKind`): volver a un tipo regresa los mismos tres y la misma elegida, también al ir y venir de
pestaña. Solo «Barajar» o cambiar otro filtro barajan. El mazo no necesita memoria: su orden es fijo por día y lo que pasaste
o guardaste no vuelve. Lo cuida `DecideKindMemoryTests`.

**Del cartel a la carta, de verdad** (13 nov 2026): al pasar a «Desliza y guarda» el mazo empieza por el cartel que estaba
elegido (si pasa los filtros del mazo; `MatchDeckModel.lead`, el resto conserva su orden del día) y ese cartel crece hasta
volverse la carta (`matchedGeometryEffect`, `DecideView.heroKey`); de regreso, la carta de arriba vuelve a ser la elegida si
está entre los tres. El mazo vive en la hoja (no en su pestaña): ir y volver no lo recarga. Con «Reducir movimiento», solo la
transición de lado. Lo cuidan `DecidePolishUITests` y `MatchDeckLeadTests`.

### ViewThatFits no se anida ni vive bajo alineación por línea base (13 nov 2026)

La 2291–2293 se colgaba al abrir «Desliza y guarda» (registro 0x8BADF00D: el hilo principal atorado en `explicitAlignment` de
`ViewThatFits` dentro de pilas por línea base, varios niveles). `ViewThatFits` mide cada rama; si adentro hay otro, una pila
por línea base o una guía de alineación, o si vive dentro de una pila alineada por línea base o por `.sectionTitle`, cada
pregunta de alineación vuelve a medirlo todo, y en una hoja que cambia de alto eso pasa en cada cuadro.

- **Un `ViewThatFits` por rama, nunca uno dentro de otro, sin pilas por línea base ni guías de alineación adentro y nunca
  dentro de una pila alineada por línea base.** Para elegir forma, decide por el tamaño de letra (`dynamicTypeSize`) o con una
  pieza de `Layout`.
- En un encabezado que se mide muy seguido (la hoja de Decide), ningún `ViewThatFits`: las pestañas usan `adapts: false`.
- **Si elige entre una lista (`ForEach`), se rearma cuando la lista cambia** (`.id(opciones)`). En la Mac la 2458 tronó cuatro
  veces seguidas en Explorar cuando la tira de pósters cambiaba cuántas opciones tenía mientras llegaban
  (`DesignRulesTests+Sheets`, `testListChoicesRebuildWhenTheyChange`).
- Arreglados también el encabezado de sección (`DSSectionHead` con sello), las fuentes («Recomendada») y los sustos del control.

Lo cuida `DesignRulesTests+Layout.swift` (`testViewThatFitsIsNotNestedNorUnderBaseline`) en todo `ios/App/Sources`.

### Un gesto de contenido nunca tapa los controles de la hoja (13 nov 2026)

Fernando, la 2291: «de "Desliza y guarda" ya no deja regresar a "Elige entre tres"». **Los controles de una hoja (título, pestañas,
filtros) son uno solo, se quedan quietos y van encima del contenido**: lo que se arrastra o sale volando (la carta del mazo)
nunca les quita los toques. En Decide el encabezado es el mismo para las dos pestañas, con `zIndex` sobre el contenido, y
cambia solo lo de abajo. Lo cuidan `testContentGestureNeverCoversSheetControls` y `DecideTabsUITests` (ida y vuelta, después
de arrastrar una carta y abriendo «Filtros» en las dos pestañas, con tiempos límite).

Lo mismo con el arte: **una imagen solo recibe toques dentro de su marco**. El arte que llena se recorta a la vista, pero
seguía tomando toques fuera; el «Mejor resultado» de Buscar, ancho en el Duo, se llevaba el toque de «Todo · Películas ·
Series» (Fer, 15 dic 2026: «toca el póster»). `PosterView` y `CoverCard` llevan su `contentShape`
(`testArtOnlyTakesTouchesInsideItsFrame`).

### En una hoja, lo que crece cede ante los controles (13 nov 2026)

Fernando, en su 17 Pro: «hay que pulir el tamaño de los botones debajo porque se comen, se cortan con la tarjeta». **Los
controles y sus nombres apartan su alto primero; lo que crece (la carta, un cartel) toma lo que sobra** y se achica guardando
su forma. En el mazo los cuatro botones y los datos de la carta se acomodan antes y la carta toma el resto
(`MatchDeckLayout`, en una pasada, sin estados que se persigan), con cualquier letra (ya no se desliza a un alto fijo), y el
mazo se queda sobre el área segura. Nada se encima ni se recorta. Lo cuidan `testGrowingContentYieldsToControls` y
`DecideTabsUITests` (los datos terminan antes que los botones y los botones caben en la pantalla, también con letra grande).

Lo mismo al pie (26 nov 2026, «Cómo lo ves»: «se come el contenido hasta abajo»): **en una hoja que se desplaza, lo último
se ve entero al llegar abajo**, arriba de la esquina redonda y de la barra de inicio. Todas las `fittedScrollSheet` dejan ese
aire (`DS.Space.sheetBottom`); lo cuida `RemoteWatchUITests.testHoldingLanguageOpensHowYouWatchAndItsChoicesWork`.

### La puerta de algo grande es grande y tiene nombre (13 nov 2026)

Fernando, del mosaico: «lo saquemos de la barra de menú que está arriba y lo pongamos de manera creativa abajo… mejorar el
discoverability de que hay un mosaico». Decidió MO1 («Vamos con MO1»): **la portada es la puerta**.

- **Regla: nada importante vive solo como un ícono en una barra.** Una función grande (un modo, una pantalla entera) tiene una
  puerta grande en el contenido, con su ícono y su nombre, que se toca entera y se hunde al tocarla (`DS.Motion.press`). La
  barra de arriba es para herramientas de la pantalla (ir a una sección, el perfil), no para puertas.
- **Solo el botón, sin jalar** (Fer, 14 dic 2026: «lo que quiero que dejes apagado es que le das hacia abajo y que
  transiciona al mosaico, pero quiero que dejes el botón»): el 11 dic la puerta se apagó entera («deja de explorar, mejor
  apaga esa feature»); el 14 dic volvió la chapa y el toque, y jalar hacia abajo solo actualiza (`MosaicCover.pullOpens =
  false`; lo cuida `testTheMosaicOpensWithItsButtonNotByPulling`). El 11 dic, además, Explorar dejó de atorarse al bajar:
  «arriba de todo» vive en su caja (`ScrollTop`) y lo que señala un aviso, en `CoachTarget`, en lugar de recalcular la
  pantalla entera en cada fila nueva.
- **El mosaico:** su puerta es la portada inclinada de Explorar (`MosaicCover`). Lleva su botón anclado abajo a la derecha,
  dentro de la portada (`MosaicDoorBadge`): un círculo de vidrio oscuro con la cuadrícula rellena y sombra, que se lee como
  botón sobre los pósters que se mueven, y VoiceOver lo nombra «Abrir el mosaico» (BM-1, Fer, 15 dic 2026: «hay un botón y
  ese botón no lo veo»: el vidrio claro se confundía con el muro). Al tocarla el muro se endereza y crece (`DS.Motion.grow`) y el mosaico
  entra creciendo desde arriba (`MosaicCover.mosaicTransition`); al salir, el mosaico se encoge hacia arriba y la portada
  vuelve derecha y se inclina (`DS.Motion.fold`). Con «Reducir movimiento», solo fundidos.
- **El cambio al mosaico no se nota** (Fer, 11 dic 2026): en el iPhone el mosaico es pantalla completa, sin barra de pestañas
  y con solo ‹ para regresar, y el muro abierto termina igual que él: los mismos pósters en el mismo lugar, con las mismas
  orillas y sin la sombra de arriba de Explorar. Mientras se jala, las barras, «Decide por mí» y lo de abajo se apagan con la
  puerta; al soltar no cambia ni un punto (cada póster del muro es ya la pieza del mosaico). Vale igual en el Duo
  abierto y el iPad: el muro usa las columnas del mosaico en cualquier ventana. Lo cuida `testTheOpenWallIsTheFullScreenMosaic`.
- **La primera vez** (una sola, `mosaic-door-hint-seen` en los ajustes locales; nunca con «Reducir movimiento» ni fuera de
  pantalla) la portada se endereza sola un momento (`DS.ParaTiB.doorHintHold`) y regresa: enseña que se abre. No mueve el
  contenido: solo gira y crece el arte dentro de su marco.
- **Jalar (apagado desde el 14 dic 2026; se prende con `pullOpens`):** «jalar para actualizar» se queda como está y la puerta va **más allá**: jalar poco (hasta `DS.Refresh.threshold`)
  actualiza con la luna; seguir jalando (hasta `DS.ParaTiB.doorPull`) apaga la luna y endereza la portada siguiendo al dedo;
  soltar ahí entra al mosaico y no actualiza; soltar antes regresa (o actualiza, si pasaste la luna). Solo cuenta con el dedo
  puesto (`RefreshPull.door`, `orbitalRefreshable(beyond:)`): la inercia no abre nada.
- **Sin piezas** (sin red, sin sugerencias): la portada no promete un muro vacío: sin chapa, no se toca y no hay puerta al
  jalar (F8).
- **Siempre una salida visible** del mosaico (F1), además de deslizar de lado: en el iPhone la flecha ‹ a la izquierda; en el
  iPad y la Mac la barra de pestañas va en ese renglón y manda lo de la izquierda a «⋯», así que ahí es ✕ «Regresar a
  Explorar» al final de la derecha, en el lugar del perfil (el perfil sigue en Explorar, Inicio y Buscar).
- Lo cuida `DesignRulesTests+Doors.swift`. En la TV: distinto a propósito (allá Explorar **es** el mosaico; registro de
  paridad).

### El control de una sección va en el renglón de su rótulo (13 nov 2026)

Fernando, del selector Todo · Películas · Series de Explorar: «está ahí como volando». Decidió X1.

- El control que filtra una sección (el selector de tipo de «Lo que se ve hoy») va **en el renglón de su rótulo, a la
  derecha**, alineado al margen y centrado con el rótulo, en lugar de la línea fina: `DSChapterHead(label:symbol:) { control }`.
  Es la regla «Lo que acompaña a un control va en su misma línea» aplicada a los encabezados.
- Si no cabe (SE, letra grande), baja **entero** a su renglón bajo el rótulo con su línea (`ViewThatFits`); nunca cortado ni
  achicado. Su comportamiento y su animación no cambian.
- Lo cuida `DesignRulesTests+Doors.swift`.

### Lo guardado se ve al entrar: pestañas, no un índice (13 nov 2026)

Fernando, GD2: «Pestañas, como la tele». El tablero de Guardado (G2-A, 9 nov) era un índice: cuatro tarjetas con cifras que
había que tocar para ver algo, y cada una abría una pantalla distinta. La regla:

- **Al entrar se ven los pósters.** Guardado abre en «Mi lista» con su cuadrícula. Arriba, sus cuatro partes con ícono, cifra
  y nombre (Mi lista · Viendo · Vistas · Listas) en el selector de Orbital completo (SG1, `DSSelector`), para que no se
  confunda con las pestañas subrayadas de la Biblioteca. Se recuerda la última.
- **Abajo del selector, un renglón (R1).** A la izquierda el orden elegido (una sola vez: no se repite dentro de ⊜); a la
  derecha Todo · Películas · Series, ⊜, ＋ y elegir varios, todos con ícono y siempre en ese orden. Lo que no aplica no
  aparece: ＋ solo donde agrega algo (Mi lista, Listas, Historial), y Listas no lleva tipo ni filtro.
- **Lo de una parte vive dentro de ella, sin otro renglón de pestañas (VS2).** En «Vistas», ⊜ elige Terminadas o Las dejé y el
  reloj abre el Historial (cada vez que viste algo, con su día y su hora) en su propia pantalla.
- **Una lista abierta es la misma pantalla de lista** y lleva el mismo cielo que el resto de Guardado. **Toda pantalla lleva el
  cielo** (30 nov 2026): con título, en una pestaña o abierta encima, pone `Backdrop` detrás; solo las de dentro de una hoja usan el
  vidrio de la hoja. Juegos salía liso y en claro sus tarjetas no se distinguían (`DesignRulesTests+Sky.swift`).

### Un segundo toque no manda otra vez (30 nov 2026)

Mientras va «Conectar», «Guardar en…» o un código, otro toque (o la tecla «Ir») no manda otra petición ni da por hecho lo
que aún no llega; y si Trakt no guardó algo, se regresa a como estaba, sin quedarse a medias en el iPhone. Lo que ya llegó
directo a Trakt borra lo pendiente de lo mismo: un «agregar» de cuando no había red no regresa lo que luego quitaste. Lo
cuidan `OpenSubtitlesModelTests`, `OneDriveModelTests`, `SavedListsTests`, `OnboardingModelTests` y `FavoritesModelTests`.
El corazón de favoritos tampoco: dos toques seguidos no mandan «agregar» y «quitar» a la vez. Lo que se guardó en el iPhone
para después no se pinta en rojo (no es un error) y el aviso de antes se quita al volver a tocar. «En la TV» del widget,
mientras dice «Mandando…», no lo manda otra vez.

### Lo que llega tarde no pisa lo que ves (30 nov 2026)

Si cambias de mes, la TV pasa al siguiente capítulo o marcas algo mientras otra respuesta sigue en camino, la que llega al
último pero salió antes no se pinta: cada pedido lleva su turno y solo el más nuevo escribe (el calendario, las versiones de
«Ver» en el control, «Cerrar el juego», el modo de energía de la consola, «Seguir viendo» de Inicio, tus calificaciones al
terminar algo, la oferta de «Pedirlo» del capítulo anterior, el Simpson que se preparaba con otras temporadas y tu diario de
Letterboxd después de desconectarlo, un pedido a la nube que cancelaste mientras se revisaba, lo que estaba en la TV hace
horas cuando Siri pregunta, los pedidos de la nube anterior al cambiar de cuenta, una recarga de Guardado que salió antes de
quitar o agregar un título y la revisión de OneDrive de la carpeta que ya cambiaste). Lo que pides mientras otra carga (Deshacer en el Historial) se hace al terminar, no se
pierde. Un pedido cancelado
tampoco deja la pantalla en error. Lo mismo al escribir: «Deshacer» justo después de «Guardar» espera a que el guardado
llegue antes de quitarlo, para que no se quede guardado. Lo cuidan `ReleaseCalendarModelTests.testUnMesViejoNoPisaElQueVes`,
`TVVersionsTests`, `MatchDeckUndoTests`, `RatingsModelTests`, `SimpsonsModelTests`, `HistoryModelTests`,
`LetterboxdModelTests`, `DebridRequestsTests`, `DebridRequestsModelTests`, `SavedModelTests` y `OneDriveModelTests`.
Lo mismo con el reloj: una fecha guardada nunca queda «en el futuro». Con el reloj del aparato adelantado (y luego
corregido), lo de la TV u otro aparato no entraba a Seguir viendo y los cachés con vencimiento no vencían; lo de aquí manda
hasta ahora como mucho y una fecha futura cuenta como vencida (`ClockAheadMergeTests`, `FutureStampCacheTests`).

### Un aviso que ya no aplica no suena (30 nov 2026)

Apagar «Cuando sale un estreno» o desconectar Trakt quita los avisos que esperaban a las 8 de la mañana; renovar, dejar de
ser Premium o desconectar tu nube quita los de «Tu Real-Debrid vence». Los de vencimiento no comparten prefijo con los de
Descargas (verla los borraba). Cerrar el juego (o cambiar a otro) quita su temporizador. Cancelar o borrar un pedido a la
nube quita su «Ya está…» que esperaba la mañana (`DebridRequestsModelTests`). Lo cuidan `DesignRulesTests+Quitar.swift` (`testNotificationsThatNoLongerApplyAreRemoved`) y
`RealDebridTests.testRemindersThatNoLongerApplyAreRemoved`.

Revisión del 30 nov 2026: **dejar de seguir una serie por cualquier camino** (la campana de su ficha, «Series que sigues»,
esconderla, «La dejé») quita sus avisos; lo avisa el modelo (`FollowModel.stoppedFollowing`), no cada pantalla
(`StoppedFollowingTests`). Un pedido que se va se lleva **todos** sus avisos, también «Volví a pedir» y los ya entregados, y
tocar el aviso de un pedido que ya no está abre la ficha, nunca una hoja vacía (`DebridNoticeIDTests`). El temporizador del
juego se quita solo cuando **la TV dice** que el juego se cerró o cambió; que no conteste un rato no cuenta
(`GameEndedTests`).

**Lo que abre algo desde fuera cierra primero lo que estorba.** Un aviso, un widget, el Centro de control o un enlace que
abre el reproductor, el control, Ajustes, la ruleta o una pestaña cierra antes la hoja que hubiera encima (`afterCovers` en
`MainTabs`, `LinkCovers` en `AppEnvironment.open`): con una hoja abierta no salía nada. La guía y el reproductor se quedan.
Un enlace de conexión con la TV que falla deja la conexión como estaba (`OrbitalSetupModelTests.testAFailedPairingLinkKeepsTheConnectionYouHad`).

**Un aviso dice lo de ahora** (revisión del 30 nov 2026): cambiar el idioma de la app vuelve a poner en el idioma nuevo lo que
esperaba (`testChangingTheLanguageReschedulesTheReminders`, `ReleaseAlerts.unmarkSent`); «se cierra solo en 10 minutos» no
sale si ya faltan menos (`GameCloseWarningTests`); un especial (temporada 0) es «Episodio nuevo», no «Estreno de la serie». Los
widgets se vuelven a publicar cuando cambia lo que muestran, no solo cuántos: el idioma, los títulos de la lista y si hay
una TV a qué mandar (`DesignRulesTests+WidgetFresh.swift`). Lo que entra o sale de Mi lista en cualquier pantalla lo avisa
`WatchService.myListChanged`, y Explorar y el mosaico lo reflejan al momento (`testMiListaCambiadaEnOtraPantallaSeVeAlMomento`).

### Cada aparato se nombra a sí mismo (9 dic 2026)

Un texto que dice «este iPhone» o «tu iPhone» lleva en el catálogo su versión de iPad y de Mac («esta Mac»); en la Mac el
reproductor decía «No cabe en tu iPhone». Solo los de juegos y de la TV se quedan de iPhone (la Mac y el iPad no se conectan a
la TV). La cuida `DeviceWordsOnMacTests.testEveryIPhoneSentenceHasItsMacVersion`.

### En la Mac nada se ve apretado ni pegado (10 dic 2026)

En la Mac, lo que en el iPhone va en dos renglones por falta de ancho cabe en uno, y toda lista deja aire entre sus grupos
(el rótulo de uno nunca se pega a la explicación del anterior). La cuida `MacScreensTests`.

### La pista de un campo se lee (30 nov 2026)

Un campo sobre una tarjeta de Orbital lleva su pista («Tu usuario», «Pega tu clave») en el gris de los textos secundarios, no
en el del sistema, que sobre el vidrio claro casi no se ve (`DesignRulesTests+FieldHint.swift`).

### Sin TV: solo se avisa si ya tenías una (TV1-B, 30 nov 2026)

Si ya conectaste tu TV y hoy no contesta, Inicio lo dice arriba con el mismo aviso de «Sin internet»: «Tu Orbital no
contesta · Reintentar». Quien nunca conectó una TV no ve nada, ni invitaciones a conectarla; sin internet basta el aviso de
«Sin internet» (`DesignRulesTests+NoTV.swift`).

### Juegos: se ven sin la TV y con las piezas de siempre (4 dic 2026, prueba de Fer en el iPhone)

Un juego que ya está en el iPhone no pierde su arte ni sus datos porque la TV no conteste: el arte se guarda en archivos al
abrir la app o Juegos (y, sin TV, con lo que el caché aún tenga), y el arte guardado manda sobre el de la TV. Juegos avisa de
la TV con el mismo aviso que Inicio (`DegradedNotice`, «Reintentar» y «Descartar»), solo a quien ya tenía una y con internet.
Toda lista de juegos lleva la línea de datos de la ficha (consola · año · género · tamaño · con qué app), la barra de espacio
dice qué consolas son las «Otras», y no se arman barras de avance a mano (`DSProgress`). El pie de la ficha no repite lo de
otra parte (JF-B): el modo rápido se avisa junto a «Jugar», OneDrive lo dice su tarjeta solo si sube o falló, y el mando vive
en Ajustes y en la pausa. Las cuida `DesignRulesTests+GamesPolish.swift`.

Siempre hay un botón de Orbital a la vista en un juego, y uno solo (13 dic 2026, Fer: «el atajo del control a Orbital no
funciona»; 14 dic: «que siempre aparezca … un botón muy pequeño, elegante, minimalista, transparente … para quitarle acceso
directo en el control»): con la piel, su «Orbital»; si la piel no se ve (con mando o con «Botones» apagado), el botón de
Orbital, la marca en un círculo de vidrio de 30 pt que se toca en 44, abajo a la derecha, en las cinco consolas (el DS
también). Es una sola pieza (`BotonOrbitalVista` de OrbitalPartidas; dentro de Orbital, `GameOrbitalButton`) con una sola
regla (`ReglaDelBotonOrbital`); el botón de inicio del mando es de respaldo. En las apps de consola, `BotonOrbital` vuelve a
Orbital con la pausa abierta (`orbital-ios://pausa`) y `BotonDeInicio.terminar()` lo quita al salir. Lo cuidan
`DesignRulesTests.testOneOrbitalButtonInEveryGame` y `BotonOrbitalTests`. Si Delta ya usa el botón de inicio
como su menú (Xbox, PlayStation, Switch Pro), Orbital no lo vigila, mando por mando (con uno de Xbox y uno MFi a la vez,
solo el MFi); con los demás lo mira `VigiaDeInicio`, que encadena el manejador que hubiera, nunca lo reemplaza, se suelta al
salir aunque el mando ya no esté y solo regresa el manejador de antes si nadie puso otro encima. Lo que se pone encima de un
juego (la pregunta de qué partida, un aviso, el telón) va en la ventana de la app que está al frente (`Escena.actual`), y una
pregunta sin respuesta se quita de la pantalla al vencerse o cuando ya no hace falta (revisión del 14 dic 2026). La pausa de
una app de consola es siempre la del juego que tienes abierto allá: la app lo dice (`orbital-ios://pausa?juego=…`), sale
aunque iOS haya cerrado Orbital (espera al catálogo hasta unos segundos después de que conteste la TV, 10 s como mucho,
sin dar la vuelta por hecha; nunca encima de otro juego ni de lo que ya empezaste: cualquier toque en Orbital mientras
espera la quita (un toque o un desplazamiento; lo que empieza en la franja de abajo, la del gesto de iOS, no cuenta) y da la vuelta por hecha, igual que una pausa nueva o «Seguir»), sin un juego
que se haya ido hace poco no hay pausa y de una visita de horas no se dice «Jugaste…». Lo que llega de la TV toca solo los
archivos de ese juego, nunca la tarjeta entera, y un pedido que se vuelve a dejar en el buzón es de ahora (tercera
revisión). Al irte a segundo plano, el tiempo de iOS se pide en ese instante, y si iOS lo quita antes de terminar, se suelta
ahí mismo, una vez, y lo que faltaba de mandar a la TV queda para la próxima; la siguiente salida, con tiempo, manda
(quinta y sexta revisión). Lo cuidan
`HomeButtonRuleTests`, `GameAwayTests`, `RevisionCatorceDicTests`, `RevisionTerceraTests` y `RevisionQuintaTests`.

OneDrive en la ficha (OD-B, 4 dic 2026): la TV guarda sola cada juego, así que la ficha no lo menciona cuando todo está bien y no hay
tarjeta «OneDrive» en la fila de acciones (parecía un paso por hacer). Su ajuste vive en «Más» («No guardar en OneDrive» / «Guardar en
OneDrive»). Solo habla, junto a «Jugar» y «Bajar», cuando fuera de casa no se podrá bajar: aún no termina, falló (con su razón y
«Reintentar») o lo apagaste. La portada de Juegos de pie es más alta que la de Inicio y se desplaza con la página, sin desvanecerse.

### Sin conexión nunca se ve como vacío (13 nov 2026)

Los gatillos L y R de pie van donde los busca el dedo: justo arriba de la cruceta y de la A, como Delta, sin encimarse con
ellos (Fer, 14 dic 2026: «Debería estar arriba de la cruceta y arriba de la A»). Lo hace `hombrosSobreSusBotones`
(`Piel/piel-dibujo.swift`); `PielHombrosGBATests` arma la piel y lo mide.

Si eliges con cuál partida sigues, el juego abre con esa: con la de la TV elegida, abrir espera a traerla
(`InsideGame.saveWait`, hasta 8 s) en vez de abrir con la del iPhone y dejar la elección para la próxima (14 dic 2026, Kirby).
`InsideGameTests.choosingTheTVSaveWaitsForIt` lo cuida.

Un juego se queda del lado en que lo tienes: abre en esa orientación, solo permite esa y gira únicamente cuando el teléfono
avisa que lo giraste, aviso que no llega con el candado de giro puesto (Fer, 14 dic 2026: «cuando está en modo acostado y le
pico que no se pueda mover de orientación, se quede en modo acostado»). `DesignRulesTests.testTheGameKeepsItsSide` lo cuida.

«Partida guardada» solo se dice cuando de verdad guardaste: en Game Boy y GBC no se avisa al momento (el núcleo reescribe la
partida solo y Pokémon avisaba sin guardar), solo al salir con «Partida en el iPhone»; GBA y DS avisan como siempre (GS-A,
Fer, 14 dic 2026: «Vamos con tus sugerencias»). `InsideGameTests.gameBoyOnlyTellsTheSaveOnExit` lo cuida.

Sin internet (o con Trakt sin contestar) una pantalla no dice «no tienes nada»: dice «Sin conexión» con «Reintentar»
(`DSErrorState`). Se revisa **antes** de decidir que algo está vacío: en el modelo, «no llegó» (`failed`, `unreachable`) es
distinto de «llegó vacío». Lo que ya se tenía se sigue viendo; el aviso sale solo cuando no hay nada que enseñar. «Tu año»
sin internet no dice «Conecta Trakt» (`YearReviewModelTests`), y «Guardar en…» abierto sin red se vuelve a pedir al abrirlo
con red. Un ranking de plataforma que no llega deja de decir «cargando» (`PlatformRankingFailTests`), y una página de
Explorar que Letterboxd no contestó ofrece «Reintentar» en vez de perderse (`AdvancedFilterModelTests`). Buscar con Cinemeta
caído no dice «Revisa cómo se escribe» (`ScreenModelsTests.testSearchWithCinemetaDownIsAFailureNotNothing`), y «Agregar a…»
sin red no dice «Sin resultados». Lo que no llegó tampoco se cuenta como hecho: Siri no dice «En pausa» ni «Listo» si la TV
no contestó (`VoiceRouterTests`), y el widget no ofrece «En la TV» donde no hay TV a qué mandarlo (`WidgetTVOfferTests`). Terminar
un episodio sin red no saca la serie de Seguir viendo: al volver la red regresa con el que sigue, sin «Nuevo»
(`SigueOfflineFinishTests`). Un tropiezo de Cinemeta al revisar tu carpeta no manda los archivos nuevos a «Sin ficha»: la
revisión falla y se queda la de antes (`OneDriveTests.testACinemetaBlipDoesNotMarkFilesUnmatched`), y un canal que agregas
sin red, o que aún no estrena, dice por qué no sale (`ChannelsModelTests`). Tampoco se toma por otra cuenta lo que no sabe quién eres: tu
biblioteca y lo pendiente de Trakt solo se borran si cambia la cuenta (`ids.slug`), no tu nombre visible ni una respuesta
rara de un portal de Wi‑Fi (`TraktAccountChangeTests.testChangingYourDisplayNameKeepsYourLibrary`).
Siri tampoco: «descarga Dune» sin red dice que no hay conexión, no «No encontré dune», y nunca baja otro título en su lugar
(`VoiceRouterTests.testDownloadingByNameNeverTakesAnotherTitle`). Si de dos búsquedas (películas y series) falla una, lo de la
otra se ve.

### Un vacío enseña qué hacer (13 nov 2026)

Un vacío trae su ícono, qué pasa y **un botón a dónde ir** («Explorar», «Agregar», «Buscar qué ver», «Conectar Trakt»), no solo
un letrero. **Un filtro nunca deja la pantalla en blanco** (29 nov 2026): si el tipo elegido o «Sin ver» deja todo fuera, sale
«Nada de ese tipo» con «Ver todo» (`DSEmptyState.filteredOut`, el mismo en Buscar, Mi media y Guardado), y lo que falla al
cargar trae «Reintentar» (`DesignRulesTests+FilteredOut.swift`). Al refrescar, lo que ya se veía se queda a la vista (una
carpeta de Mi media no se vacía ni vuelve arriba al regresar, 30 nov 2026). Una cuenta nueva ve una sola guía para todo Guardado, no cuatro pestañas vacías; una pestaña en cero que no aplica
(«Las dejé») no aparece. El aviso flotante «¿Qué tal…?» deja su alto libre abajo en todas las pestañas (`ratingReminderRoom`, 27 nov 2026); con las barras al costado (el Duo cerrado) baja a la orilla, sin el hueco de la barra de pestañas que ya no está abajo (`WindowMetrics.sideBars`) para no tapar lo
último de la pantalla.

`DesignRulesTests+Saved.swift` lo cuida: Guardado usa `DSSelector` completo con sus cuatro partes en orden y sin el tablero ni sus
pantallas por estado, revisa «sin conexión» antes que «vacío» (también en una lista abierta), cada `DSEmptyState` de Guardado
lleva símbolo y botón, deja lugar a «¿Qué tal…?» y las listas abiertas llevan el cielo (`Backdrop`).

### Lo escrito sobre arte se lee en claro (3 dic 2026)

En la franja «Para esta noche» de Explorar y en las tarjetas sin logo, el nombre salía oscuro sobre el arte oscuro en modo claro.
Todo nombre o texto que va encima de arte usa `.onArt()` (o `TitleLogo(dark:)`). `DesignRulesTests.testTitleOverArtIsLight`
lo vigila en las entradas.

Las cifras del Top 10 son un neón (`.neon(color, lit:)`): el contorno del color de la plataforma con su brillo, del mismo
grosor en todas, el póster tapa la misma parte de cada una y ninguna enseña las uniones de su letra
(`testOutlinedDigitsHaveNoSeams`).

### El arte nunca enseña su orilla (13 nov 2026)

Fernando, de la ficha: «cuando le das para abajo… sale como un color sólido que corta el póster». Decidió AR1 · «Se funde».
El arte nunca enseña su orilla: se funde con el fondo que de verdad tiene detrás; nada de un color pintado encima.

- **Sin velo de color encima.** Al bajar, el arte de la ficha (`BleedArt(collapses:)`) se desenfoca y se desvanece y deja
  ver el `Backdrop` que ya estaba detrás: el mismo color a los dos lados de la frontera. No hay velo ni degradado del tono
  del arte que lo cubra (eso era el «bloque» café, rojo vino u ocre con el borde recto).
- **Nada lo recorta mientras se mueve.** El arte se va con el contenido (sin parallax ni encogido, que lo sacaban de su
  marco o dejaban costuras a los lados). El origen del zoom hacia el reproductor (`playerZoomSource`) es un marco quieto
  detrás del arte, no el arte: su esquina recortaba lo que se movía.
- **Arriba, una transición larga.** Lo que sube bajo la barra se desvanece en `DS.TitleAction.topFade` (~96 pt, antes 36):
  no queda una franja de color con orilla ni texto cortado a la mitad (el SE). En el iPad, detrás de la ficha va el mismo
  fondo de la sala (`DS.backdropDeep`) que hay debajo del arte, sin la franja del tono.
- **En claro** el arte es una tarjeta: sube nítida con el contenido, sin velo ni desenfoque (desenfocada se lavaba a un
  rectángulo gris). El logo chico de la barra va en el color del texto sobre el papel (uno blanco no se leía).
- Con «Reducir movimiento» o «Reducir transparencia», solo el desvanecido, sin desenfoque.

`DesignRulesTests+ArtEdge.swift` lo cuida (sin velo ni `Backdrop.tone` sobre el arte, sin parallax ni encogido en
`HeroCollapse`, el zoom desde un marco quieto, `topFade` ≥ 90 y el iPad sin el fondo teñido). Los otros artes grandes (el
destacado de Inicio, la portada de una colección, «Lo que ves», una persona) no se recogen: se van con el contenido y se
funden con máscara o velo hacia el fondo, sin recorte que se mueva. En la TV el arte ya nunca enseña su orilla.

### «Mejor resultado» es la más conocida de las exactas (16 nov 2026)

- **Ni se asoma el fondo entre la barra y el arte quieto** (14 dic 2026, Fer: «rebota el carrusel principal, pero deja un
  leve espacio entre el carrusel y la barra»). El arte de orilla a orilla que abre una lista llega a la barra quieto
  (`BleedArt(stretch:)`, `reachesBar`; la ficha, con `collapses`). Su carrusel recorta solo a los lados (`heroClip`).
  `testArtThatOpensAListReachesTheBar`.
- **Jalar para actualizar abre un hueco vacío con la marca de Orbital, en todas las pantallas** (14 dic 2026; BM-2, Fer,
  15 dic 2026: «que salga el símbolo de Orbital… un espacio vacío donde salga y que luego la imagen regrese»). Al jalar, el
  contenido baja con todo y su arte (no se estira) y arriba queda el fondo vacío con la marca, que se mueve como la luna de
  la entrada (pulida el 15 dic 2026, Fer: «pule ese ícono»): mientras jalas todo sigue al dedo (el anillo se dibuja y la luna
  entra por detrás del planeta hasta su lugar); en el umbral la marca da un saltito con un toque suave; mientras carga, la
  luna da vueltas calmadas con fondo (detrás del planeta, más chica y tenue), nunca una ruedita; al terminar frena, se asienta
  con el resorte de la entrada y solo entonces regresa el contenido, mientras la marca se desvanece. Con «Reducir
  movimiento», sin giro: el planeta late despacio. Solo la marca se repinta cuadro a cuadro, nunca la pantalla; todo valor es
  `DS.Refresh`. VoiceOver dice «Actualizando». Una sola pieza: `orbitalRefreshable` (o `orbitalRefreshableList`) y su
  `refreshOrbitHost`, con la marca siempre al frente; lo que sube detrás de la barra (el muro de Explorar) se apaga mientras
  jalas (`pullClearsAbove`). Nunca `.refreshable` del sistema. `testPullToRefreshIsAlwaysTheOrbit`.
Al buscar «matrix», lo grande arriba era la serie Matrix de 1993 y The Matrix quedaba abajo: con una película y una serie
que se llaman igual a lo que escribes, la serie ganaba solo por ir primero (S1-A, Fernando, 16 nov 2026: «también aplica
para el iPhone»). Cuando hay coincidencias exactas de los dos tipos, la búsqueda pide su ficha a Cinemeta (`popularity`) y
la más vista va primero; si tarda más de `SearchModel.tieLimit`, se queda el orden de antes. Con una sola exacta («office»)
no se pregunta nada. Pruebas: `CinemetaTests.testTheBestKnownExactMatchWinsTheTopSpot` y
`ScreenModelsTests.testSearchPutsTheBestKnownOfTwoExactMatchesFirst`.
Exacta es sin acentos, mayúsculas ni signos: «amelie» es Amélie y «wall-e» es WALL·E, en el iPhone (`CinemetaParsing.plain`)
y en la TV (`_plain`), y «Buscaste hace poco» no repite «Amélie» y «amelie» (30 nov 2026). «Agregar a…» ordena igual que
Buscar (`ScreenModelsTests.testAddToSearchRanksLikeSearchAndKeepsOneKind`), y lo que ya se ve sale en tu idioma aunque el
reloj gane a Trakt (`SearchRecentAndAlertsTests.testWhatIsShownIsTranslatedEvenIfTheClockWins`).

### Un buscador que flota tapa lo que pasa por debajo (13 nov 2026)

En Buscar, al subir a media página, el campo regresaba con la barra y los filtros y mosaicos se veían a través de él, como
si estuviera encima de ellos (Fernando, 13 nov 2026). Toda pantalla con `.searchable` lleva
`.scrollEdgeEffectStyle(.hard, for: .top)`: lo que pasa bajo la barra y el campo se tapa, como en Inicio. Prueba:
`DesignRulesTests+SystemCallbacks` (`testSearchFieldsHideWhatPassesUnder`) y `SearchBarOverlapUITests`.

### Un listón no recorta lo que crece (13 nov 2026)

Un póster de un listón que crece al picarlo, al dejarlo apretado o con el puntero se cortaba en la orilla de la fila: la caja
se quedaba fija y el póster crecía adentro (Fernando, 13 nov 2026). Todo `ScrollView(.horizontal …)` lleva
`.scrollClipDisabled()`. La única excepción es un carrusel de página completa, donde la página de al lado no debe asomar,
y lleva `// recorta: <motivo>` en la línea del `ScrollView`. Prueba: `DesignRulesTests+SystemCallbacks`
(`testHorizontalRowsDoNotClipWhatGrows`).

### Las respuestas del sistema se arman fuera de la pantalla (13 nov 2026)

Un permiso (dictado, micrófono, notificaciones), el audio que entrega el micrófono, el resultado del reconocimiento de voz o
el «terminé» de la vibración del mando (la 3934, 15 dic 2026: tronaba al tocar Orbital con el mando conectado) llegan por un hilo que no es el de la pantalla. Escritos como cierre dentro de una clase `@MainActor`, Swift 6 los declara
de la pantalla y la app truena en cuanto llegan por otro hilo (la 2296: «truena al dar un comando de voz»). Se piden
desde una función `nonisolated` (o con la versión `async` del sistema) y solo vuelven a la pantalla con
`Task { @MainActor … }`. Prueba: `DesignRulesTests+SystemCallbacks`.

**Un solo selector (SL1, 13 nov 2026).** Para elegir qué ves aquí, `DSSelector` (completo en Guardado, normal en lo demás) y,
para el tipo, su tamaño compacto `DSKindFilter`, que dice el nombre de lo elegido («Todo», «Películas», «Series») adentro de la pastilla, a la izquierda de los íconos, y la pastilla mide justo lo que necesita: sin hueco apartado para el nombre más largo (KT2, 14 nov; antes KT1 lo ponía afuera). Entre el nombre y el primer ícono va una rayita delgada y gris, para que «Series» no se lea como el nombre de la película; sin nombre no hay raya, la raya no cambia al cambiar la palabra y VoiceOver no la lee (KT-B, Fernando, 15 dic 2026: «la pastilla cámbiala en todos lados que se vea así»). Vive en la pieza: ninguna pantalla arma su propia pastilla de tipo (`testKindPillSeparatesNameFromIcons`). Donde va a la derecha (Guardado) los íconos no se mueven al elegir. Con un tipo elegido en Inicio, «Por lo que viste» arma su mazo solo con títulos de ese tipo (Trakt relaciona película con película y serie con serie; si no, salía «Trakt aún no relaciona nada»): `testBecauseDeckFollowsTheKind`. En Inicio, recién elegido, el nombre ocupa el lugar de lo que había a la izquierda: el círculo se queda donde lo tocaste y luego la pastilla se recoge, todo un poco más pausado (`DS.KindPill.pace`). Las pestañas subrayadas
(`DSTextTabs`) son solo para moverte entre partes: Biblioteca, la ficha y el reproductor. Sin `Picker` segmentado ni pestañas
armadas a mano. `testOneSelectorEverywhere` lo cuida. Los nombres de un selector se leen todos del mismo tamaño: si no caben en
partes iguales, el selector se desliza con cada nombre entero, nunca achica uno (2 dic 2026, «En tu iPhone» en una consola del
Duo); `testSelectorNamesKeepTheirSize`.

**Las pastillas de una portada miden lo mismo (2 dic 2026).** «Jugar», «Ver» y el círculo de al lado (ⓘ, «Ver en la TV»)
tienen la misma altura y el mismo centro en cualquier destacado, en el iPhone, el Duo y la Mac. `testHeroPillsAreTheSameHeight`
(Juegos) y `testHomeHeroPillsAreTheSameHeight` (Inicio) lo cuidan.

**Un renglón de controles nunca empuja la página.** El renglón de una lista (orden, pastilla de tipo, ⊜, ＋, elegir varios)
va en `ListControlsRow`: decide con el ancho que le dan y, si no cabe (un SE, letra grande, el nombre «Series» en la
pastilla), la pastilla baja a su renglón. Nada de `HStack` a mano con piezas de ancho fijo: crecían más que la pantalla y los
pósters se salían por los lados. `testListControlsUseTheMeasuredRow` lo cuida; `OneSelectorUITests` mide que nada salga.

**Lo que eliges arriba se queda al cambiar de pestaña, y no se mueve.** En una pantalla con pestañas (Guardado), Todo · Películas
· Series es uno para todas: vive en la pantalla, no en cada pestaña, y cambiar de pestaña no lo regresa a «Todo». El renglón
aparta el lugar de sus íconos más anchos (`ListControlsRow(reservedIcons:)`), así la pastilla queda en el mismo sitio en cada
pestaña aunque una traiga más íconos que otra (Fernando, 13 nov 2026). `testSavedTabsShareTheKindFilter` y
`testListControlsUseTheMeasuredRow` lo cuidan.

**Las estrellas que se tocan se atinan.** `RatingStars` aparta un lugar táctil de 44 pt de alto (y un poco a cada lado) aunque
la estrella sea chica, y al arrastrar una burbuja arriba del dedo dice cuánto llevas («3½»). Donde calificas sin abrir nada
(la pastilla «¿Qué tal…?» y «Por calificar»), las estrellas van en `DS.Rating.starTouch` con más aire; `starInline` es solo
para las que se leen. La pastilla no se va sola mientras tienes el dedo encima (Fernando, 13 nov 2026: «es bien difícil
atinarle»). `testRatingStarsAreEasyToHit` lo cuida.

**La pastilla «¿Qué tal…?» es un solo renglón.** Sus letreros («Guardada», «y 2 más») llevan `.lineLimit(1)` y nunca se parten letra por letra; ya calificada, «y 2 más» se quita para dejarle su lugar a «Guardada» (14 nov 2026). Lo cuida `testRatingReminderLabelsStayOnOneLine`.

**Lo que suena en la tele siempre trae su póster.** El accesorio de la barra, la tarjeta del control y la Live Activity
pintan el arte de la TV y, si no llega o no carga, el póster de metahub del título (`NowPlaying.artFallback`); la Live
Activity vuelve a intentarlo en el siguiente sondeo y, mientras, enseña el ícono de la tele (nunca la flecha de descarga).
`testNowPlayingArtFallsBackToThePoster` y `testNowPlayingAlwaysHasAPoster` lo cuidan.

**Una imagen que falta busca otra antes de enseñar el nombre.** Ningún póster se queda en el nombre sobre color si el título
tiene imagen en algún lado: se prueba TMDB, luego metahub y al final IMDb (`ImdbPoster`); una portada hecha del fondo que no
carga pasa al póster. Mientras se decide qué imagen va, el marco espera quieto: nunca el nombre que luego brinca a la imagen
(23 nov 2026: 13 % de los resultados de Buscar no tenían nada en metahub ni en TMDB, e IMDb tenía 8 de cada 10; el destacado
de Inicio enseñaba el nombre hasta 1.5 s). `testPosterTriesEverySourceBeforeTheName`, `testWideArtFallsBackToThePoster` y
`testArtWaitsQuietlyWhileDeciding` lo cuidan. En una caja ancha (un episodio, «Seguir viendo», un tráiler) el nombre sobre color es solo la película, centrada: su nombre ya va al lado o abajo (`testAWideStandInIsCentered`).

**La marca es una sola en toda la app.** El Centro de control y la Live Activity usan el símbolo `orbital.mark`, que sale
del mismo dibujo que `OrbitalMark` y el ícono (`scripts/orbital_symbol.py`, que llama a `scripts/orbital_mark_path.swift`). Si
cambia la marca (`DS.Brand`), se corre el script. `testBrandSymbolMatchesTheMark` compara su firma con `Tokens.swift`.

### iPad y Mac: su propio tamaño (MAC-A, 16 nov 2026)

La Mac corre la app del iPad («Diseñada para iPad») y macOS la dibuja al 77 % en ventana. Por eso la Mac tiene un mini
sistema propio, en `DS.Mac` y `DS.HomeHero` (Fernando, 16 nov 2026: «crea otro mini sistema de diseño para iPad y Mac con
nuevos tamaños»):

- **Letra:** la Mac ignora Dynamic Type. Toda receta pasa por `DS.styled(_:)`, que en la Mac da el tamaño de iOS por
  `DS.Mac.typeScale` (1.25). Nada de `.system(.estilo)` suelto en los tokens.
- **La escala de la Mac: una vez y para todo** (Fernando, 16 nov 2026: «haz esa misma revisión en cuanto a tamaños de fuente
  y todos los botones… que queden registradas una vez y se apliquen siempre»). El tamaño de la Mac se decide en un solo
  lugar, `DS.Mac`, y se pone una sola vez, con `macDefaults()` en `RootView`:
  - **La letra chica se aprieta, no baja:** en `DS.Mac.styleSizes` lo más chico es 13 pt (×1.25): en el iPhone una nota de
    11 pt se lee a palmo; en la Mac, al 77 % y a medio metro, salía de 10 px.
  - **La letra del sistema crece igual** (formularios, menús, botones nativos, lo que no pasa por `DS.styled`):
    `DS.Mac.systemType` (`.xxLarge`). Ninguna pantalla le pone un tope menor.
  - **Los controles suben un tamaño:** toda la app pide su tamaño con `.dsControlSize(…)`, nunca `.controlSize(…)` directo;
    en la Mac pasa por `DS.Mac.control` (chico → normal → grande → extragrande). Los que no piden ninguno toman
    `DS.Mac.controlDefault`.
  - Lo vigila `DesignRulesTests+MacScale`. Un tamaño nuevo de la Mac se agrega en `DS.Mac`, no en la pantalla.
- **El acomodo lo decide el ancho, no el aparato** (30 nov 2026): un iPad angosto (Split View, Slide Over) se ve como el
  iPhone y una Mac a 560 pt no mete seis colecciones por repisa. Se pregunta por `horizontalSizeClass`,
  `TopRow.tabsInLogoRow` o `WindowMetrics.column`, nunca `ThisDevice.platform == "iphone"` (`DesignRulesTests+ByWidth`).
- **Esc cierra cualquier pantalla completa**, como las hojas (`escapeCloses`): el Wrapped, la ruleta, el lector de QR, el
  lanzador de juegos y las lecciones (`DesignRulesTests+Escape`).
- **Una sola barra:** en la Mac no hay barra de pestañas del sistema ni barra lateral (la lateral salía vacía, tapaba el
  contenido y ahí tronaba). Inicio · Explorar · Biblioteca · Buscar van en el renglón del logo (`MacTabStrip`). En Inicio
  van en su encabezado; en las otras, por `.macTopBar()`, sin título del sistema (con título, las pestañas se iban a «More»).
  En la Mac las pestañas siempre llevan nombre: la barra le ofrece poco ancho a lo de la izquierda y los nombres se recortaban hasta desaparecer, así que la tira lleva `.fixedSize()`.
- **Un solo logo reporta su lugar:** el de la barra de la Mac va con `AppMark(reportsFrame: false)`. Dos logos escribiendo
  el mismo dato se peleaban y la app se trababa redibujando.
- **Una imagen nunca se ve borrosa:** se baja al menos al tamaño en que se ve (un póster mide su marco y pide su lado más
  largo, si es mayor que lo que pidió la pieza). La grande de «Para esta noche» se pedía como un póster chico y se veía borrosa
  (Fer, 15 dic 2026). En la Mac, además, `DS.Image.bleed` y `DS.Image.wide` se piden al ancho de la columna y `ImagePipeline`
  pide al menos 2×; si no, la portada se ve pixeleada.
- **Inicio como el escritorio de la tele** (RI2, 16 nov): en la Mac la portada va a todo lo ancho, como el Inicio de la tele, y «Seguir viendo» se monta sobre su borde. Si no hay nada a medias, en su lugar va «Lo que sigue» (`upNextRail`, tarjetas anchas; tocar una la pasa al frente). Ya no hay portada partida ni renglones a la derecha.
- **Pósters:** en la Mac, las filas usan `DS.Mac.railWidth` (188 pt).
- **Controles de tamaño fijo con ícono** (el selector Todo · Películas · Series, `DS.KindPill`): en la Mac crecen como la
  letra (`DS.Mac.sized`); si no, el ícono, que sí crece, llenaba su círculo.
- **Las filas llenan la ventana** (segunda pasada, 16 nov: «en plataformas no se extiende completamente a la derecha»):
  - Plataformas, Premios y Estudios crecen con `DS.PlatformFan.scale` hasta que seis llenan el renglón (tope 2×); en ventana más ancha caben más. Si la tele no trae un ranking (Prime Video llegaba vacío), la app lo pide ella misma a JustWatch.
  - Canales reparte el renglón (`DS.HomeChannels.width(count:)`).
  - La puerta de «Decide por mí» asoma una tira de pósters (`DecideStrip`; `DS.ParaTiB.doorFan`, la misma en Inicio y Explorar).
  - Buscar vacío muestra un muro de «Lo más popular hoy» que llena lo ancho y lo alto (los renglones que caben bajo la búsqueda avanzada, al menos `DS.Mac.searchRowsMin`).
  - Inicio también lleva la sombra bajo la barra (`macTopShade`): al bajar, las pestañas se perdían sobre la portada.
- **La Mac con su propio acomodo** (Fernando, 16 nov 2026: «vamos con tus recomendaciones», MB1 · MA1 · MS1 · MT1 · MC1):
  - Biblioteca (BI-A, 22 nov 2026; reemplaza la columna de la izquierda de MB1, que se comía un cuarto de la ventana): filas como Inicio (`LibraryHome`): arriba Descargas y Mi media en dos tarjetas (Fernando, 22 nov 2026: «subo lo de descargas y mi media hasta arriba»); luego Viendo, Mi lista, Vistas y Tus listas, cada una con cuántos hay y su pantalla completa en el encabezado. También en el iPad ancho (`DownloadsView.rows`); en el iPhone y el iPad angosto siguen sus pestañas arriba.
  - Inicio en ventana ancha (22 nov 2026): el panel del tablero: «Seguir viendo» en renglones de 176 (los que quepan), debajo «Lo nuevo de lo tuyo» y «Decide por mí» al pie, sin hueco muerto.
  - En la Mac nada se mueve solo (22 nov 2026, «está inusable»): el cielo, el muro de Explorar y los canales quedan quietos (`ThisDevice.ambientMotion`); con ellos el compositor de la Mac se iba a 60–95 % en reposo. Se mueve lo que tocas. `DesignRulesTests+Ambient` lo cuida. Y nada que espere sin soltar el hilo (Vision) corre en los hilos de Swift: los ocupaba todos y la ficha y las imágenes se quedaban esperando (`DesignRulesTests+Threads`). La portada se vuelve a acomodar al cambiar el tamaño de la ventana.
  - La ficha en la Mac (FI-B, Fernando, 22 nov 2026): al tocar un póster entra por la derecha, cerca de 40 % de la ventana (`DS.TitleAction.sidePanelWidth`), sobre la pantalla oscurecida, que no se reacomoda. Clic afuera, ✕ o Esc la cierran; otro póster la cambia. Adentro, la ficha de una columna. Con ventana angosta y en el iPad, la ficha completa (FE1).
  - Revisión pantalla por pantalla en la Mac (22 nov 2026). Cinco reglas, cada una con su prueba:
    - El título de cada pantalla crece con la Mac, como el resto de la letra: lo dibuja la barra del sistema y salía del tamaño del iPhone («en Mi media el título se me hace muy pequeño»). `testMacScreenTitlesUseTheMacScale`.
    - Con un título arriba, lo que pasa por debajo se tapa: en una pantalla de pósters (una lista, una colección), el título y «Editar» no quedan encima de los pósters. `testPosterScreensWithATitleCoverWhatScrollsUnder`.
    - Los botones de vidrio se leen: su letra va del color del texto (en la Mac salía oscura sobre fondo oscuro), y un aviso de «vacío» dentro de una lista no se estira a toda la pantalla (se cortaba y escondía su botón). `testGlassButtonsGoThroughTheCatalog`, `testEmptyStatesInAListDoNotFillTheScreen`.
    - Una fila de tarjetas no repite los pósters de la de al lado (Acción, Aventura y Animación enseñaban los mismos). `CoverSpreadTests`.
    - Cambiar de pestaña no traba: lo que tiene imágenes o renglones cuenta cuántos caben con el espacio medido, no arma varias versiones para ver cuál cabe (el panel de Inicio armaba doce y la Mac se trababa al ir de Inicio a Explorar). `testOnlyTextTriesManyVersionsToFit`.
    - Cambiar de pantalla no relee nada ni repinta lo que no cambió: el idioma de Orbital es el preferido de la app (con otro `Locale`, cada texto releía `Localizable.strings` del disco: 16 % del cambio de pestaña) y lo que va por el entorno para toda la app lleva solo datos, no acciones (`PosterQuick`, `TallArtLookup`). Desplazarse tampoco: lo que se anota al pasar (qué sección ves) va a una caja que lee solo quien lo enseña (`SectionTracker`), nunca al estado de la pantalla. Y nada que se pinta le pregunta al disco ni al llavero, ni carga un motor (el espacio libre lo sabe `DiskSpace`, medido por detrás: abrir una serie tardaba 125 ms por esa pregunta; en Juegos, partidas, bajadas y ROM los lee `GameStates` por detrás y las fotos llegan como miniatura con `ImagePipeline.thumbnail`: la ficha de un juego cargaba los 40 MB del motor al pintarse, 6 dic 2026). Lo que llega de a poco (estantes, estudios, temporadas) no compara todo lo que ya llegó: cada llave se guarda con `put`, y lo que señala un aviso de la guía viaja solo, no en un diccionario de toda la pantalla (las dos cosas costaban 0.5 s de la primera visita a Explorar). Cambiar de pestaña tampoco cambia el entorno de toda la app: la pestaña en que estás va en una caja (`MacTabs`) que leen solo la tira y «Buscar» (como valor, cada clic revisaba las cuatro pestañas: Explorar pasó de 1.2 s a menos de 0.1 s). Y volver a una pestaña no relee lo que leyó hace menos de un minuto (`loadIfStale`, `seriesStale`). En Ajustes, un ajuste de pocas opciones va en un renglón con su nombre a la izquierda y el selector a la derecha (`SettingsChoiceRow`), nunca solo en su tarjeta; `testSettingsChoicesSitInARowWithTheirName`. Un título sin póster lleva su nombre sobre un resplandor de color (`PosterStandIn`), no un cuadro gris. `testSwitchingScreensRereadsNothingAndRepaintsOnlyWhatChanged`. Tampoco al desplazarse o al cambiar la portada (9 dic 2026): cada renglón de una lista se reconoce por lo que es, no por su lugar, y ninguna pantalla arma un formateador de fechas o números cada vez que se pinta. `testRowsKeepTheirIdentityAndFormattersAreBuiltOnce`.
    - Una fila que muestra «Ver todas» cuenta antes cuántas caben: si caben todas, no sale; si no, el último lugar es «Ver todas» y las demás se esconden al achicar la ventana, sin deslizarse ni cortar una a la mitad (la repisa de Colecciones). Y el «+» de crear algo es uno solo en toda la app (`DSAddTile`: círculo con el + turquesa y su nombre debajo, sin caja). `testMacRowsFillTheWindow`.
    - Una imagen que falla se vuelve a pedir sola mientras siga en pantalla (antes se quedaba vacía hasta salir y volver a entrar). `testRemoteImageLoadsEvenWhenItsContentIsEmpty`.
  - Explorar en ventana ancha (22 nov 2026): «Tus listas» en mosaicos que se deslizan con «Nueva lista» como el primero; «Lo que ves» como puerta grande (`ListRow(large:)`); el mosaico con columnas de 210 y su entrada animada; el muro de la portada cubre también la cuña de la izquierda (`coverTiltSlack`).
  - Ajustes: lista y detalle, como Ajustes del Sistema. Cada renglón es un `SettingsLink`: en la Mac abre su página a la derecha (`SettingsView.destination`); en iPhone y iPad la empuja.
  - Buscar: el campo grande al centro (`MacSearchField`, 88 pt de alto y letra de título) en vez del de la barra, y los seis mosaicos de la búsqueda avanzada en una fila, de 150 pt de alto con su dibujo grande (`DS.Mac.doorTileHeight`): con el tamaño del iPhone eran franjas que se leían como botones de formulario.
  - Al cambiar de pestaña, el cambio es al momento (sin el fundido del sistema, `DS.Mac.tabSwitchQuiet`).
- **El replanteamiento de la Mac** (Fernando, 16 nov 2026: «hazlo de acuerdo a tus sugerencias», RF2 · RI2 · RN2 · RP2 · RB2):
  - Ficha (RF2): en la Mac no lleva pestañas; todo en una sola página que se baja: episodios, tráiler y reparto, tus créditos, tu calificación y tus vistas, reseñas en tres columnas de igual alto (`DS.Mac.reviewColumns`, con `Grid`), saga y parecidas, y detalles. En iPad siguen las pestañas.
  - Inicio (RI2): la portada a lo ancho con «Seguir viendo» (o «Lo que sigue») montado en su borde.
  - Pestañas (RN2): una cápsula al centro de la barra (`MacTabStrip`), en el orden del menú «Ir» (⌘1 Inicio, ⌘2 Explorar, ⌘3 Biblioteca), con la elegida llena del color del texto (crema en oscuro, oscura en claro). «Buscar» es una cápsula junto al logo (`MacSearchChip`) que abre Buscar con el cursor listo. En una ventana de menos de `DS.Mac.centeredTabsFrom` las dos van junto al logo, solo con íconos: al centro se encimaban.
  - Pósters (RP2): al pasar el puntero, la tarjeta crece y su póster lleva el marco crema del foco de la tele; si el póster mide al menos `DS.Mac.quickMinWidth`, en su esquina salen ▶ y ＋. El marco y los botones se ponen sobre el póster (`macPosterBounds`), no sobre toda la tarjeta. ▶ y ＋ también son acciones de VoiceOver. La acción la pone la raíz (`posterQuick`, comparable: no repinta los pósters); ＋ sobre algo que ya está en Mi lista solo lo avisa, sin «Deshacer». **Lo que responde al puntero solo se prende si el puntero se mueve** (25 nov 2026): al deslizar con la rueda el puntero se queda quieto y lo que pasa debajo (pósters, las ‹ › de las filas) no crece ni saca nada, uno tras otro; en cuanto lo mueves, se marca lo que tienes debajo (`MacPointer`, `macPointerWatch` en `MacTabDeck`). `DesignRulesTests.testHoverOnlyWhenPointerMoves` lo vigila.
  - Pantallas vacías (RB2): `DSEmptyState` ocupa casi todo el alto de lo que lo contiene (`DS.Mac.emptyShare`, con `containerRelativeFrame`), no de la ventana: en una hoja chica no se sale.
- **En la Mac se habla de la Mac** (26 nov 2026; antes, «la variante de iPad dice “dispositivo”»): la Mac lee la variante «mac» de cada texto del catálogo (`MacStrings`, que solo se instala en la Mac: la app del iPad en la Mac recibía la del iPad y decía «Como el iPad» o «Toca uno»). Todo texto por aparato trae su versión de Mac, con «haz clic» y no «toca»; y la Mac no ofrece lo que no tiene: sin «Con datos móviles», «Solo con Wi‑Fi» ni «Ícono de la app». `DeviceWordsOnMacTests.testTheMacReadsItsOwnVariant` y `testTheMacOffersNoCellular`. Al compilar, Xcode reescribe `Localizable.xcstrings`: se restaura y solo se cambia el texto a propósito.
- **Lo que te manda a Ajustes nombra una página que existe** (26 nov 2026: quedaban «Ajustes › Avanzado», «› Tus idiomas» y «› Reproductor»): al cambiar el nombre de una página, cambian también los textos que llevan a ella. `DesignRulesTests.testSettingsPathsNameRealPages`.
- **Una sola pestaña no se dibuja** (`DSTextTabs` con menos de dos opciones): en la ficha de una película sin reparto ni parecidas, «Detalles» sola parecía rota. Vale en iPhone, iPad y Mac.
- **Lo que se lee va a ancho de lectura** (`DS.TitleAction.wideReading`): en la ficha ancha, créditos, tu calificación y las reseñas ya no van de orilla a orilla. Igual toda página de lista o formulario (las de Ajustes también): `.readableListWidth()` (`testListPagesKeepTheirColumn`; 26 nov 2026, «Un Simpson al azar» iba a todo lo ancho). Y un póster de cuadrícula mide lo mismo que uno de fila (`testGridPostersMatchTheRows`; en Buscar los resultados salían más chicos que «Lo más popular hoy»).
- **Una plataforma nunca queda vacía:** si su tarjeta llega sin pósters, pide su ranking (Prime Video salía en blanco).
- **Un ranking filtrado se numera dentro de lo que ves:** el Top 10 de Inicio dice 1, 2, 3… en Series o Películas. Con el
  puesto del ranking mezclado brincaba del 4 al 6. Los rankings de una sola lista sí llevan su puesto.
- **La barra de la Mac lleva sombra** (`DS.Mac.topScrim`, con `ArtVeil`): sobre el mosaico de Explorar las pestañas se perdían.
- **La ficha y los tutoriales crecen con la letra:** la columna y el logo de la ficha ancha, el ancho de lectura de la guía, la
  burbuja de los avisos y la escena de las historias van por `DS.Mac.sized`.
- **El vidrio lleva base en la Mac:** el selector Todo · Películas · Series, «Filtros» y la cápsula de arriba de Inicio van
  sobre `macPillBase` (el color de las tarjetas y su filo). Sobre el fondo oscuro de la Mac el vidrio solo no se veía y el
  selector parecía íconos sueltos. En la Mac los íconos del tipo van de línea (`KindGlyph.variant`): el rollo de película
  relleno se veía como un bloque. El vidrio del reproductor no lleva base: va sobre el video. El renglón de arriba (las
  pestañas, «Buscar», tu foto y el campo de Buscar) va de vidrio con un tinte leve en vez de base (`macTopGlass`, 24 nov
  2026: «un look más liquid glass a los 3 elementos de arriba y a buscar»): ahí el tinte basta para que se lea.
- **El reproductor en la Mac** (revisión del 16 nov 2026, «revisa muy bien el reproductor»):
  - **Toda pantalla completa y toda hoja recibe la app a mano:** cada `fullScreenCover` lleva `.environment(env)` en lo que
    muestra y toda hoja se abre con `.appSheet(` (nunca `.sheet(` suelto), que se la pone. En la Mac la cubierta o la hoja lee
    sus preferencias (el zoom de entrada, `interactiveDismissDisabled`) antes de heredar `AppEnvironment` y la app tronaba al
    abrir el reproductor desde cualquier lado y, en la 2491 (23 nov), al abrir una hoja con una película puesta.
    `DesignRulesTests+Covers` y `DesignRulesTests+Sheets` lo vigilan.
  - **Sus controles crecen en la Mac y en el iPad** (Fernando: «más grandes los iconos para tanto pantalla de Mac como
    para pantalla de iPad»): play, ±10, los círculos de arriba (`DS.PlayerPanel.circle`), la barra de avance y el ancho del
    panel van por `DS.PlayerPanel.big`: en la Mac como su letra (×1.25), en el iPad ×1.2 (`padScale`), en el iPhone igual.
    Con el tamaño del iPhone se veían chicos en pantallas grandes.
  - **El puntero muestra los controles:** moverlo sobre el video los saca (antes había que hacer clic). El puntero no se
    esconde: `pointerVisibility` no existe en una app de iPad.

### Pasada de la Mac del 17 nov 2026

Fernando: «Está lentísimo… cuando intento cambiar de Inicio a Explorar», «Decide por mí, hazlo más vistoso», «quítale la
cajita gris» a «Añadir canal», «el top 10 de Netflix sigue sin seguir el top 10», «pulir el elemento Navidad» y «da una muy
buena pulida a los landing pages». Las reglas que quedan:

- **El muro de Explorar tiene tope de columnas** (`DS.ParaTiB.coverMaxColumns`, 9): en ventana ancha las columnas se
  ensanchan y llevan menos renglones en vez de sumar columnas. En la Mac eran 13 columnas de 26 pósters (~340 a la vez,
  cada uno con sus tareas) y el cambio de pestaña se trababa.
- **Lo mismo no vuelve a pintar la página:** toda propiedad de un modelo que avisa (`changed()`) compara con `oldValue`.
  En `CollectionsModel` cada estudio, temporada o género que llegaba igual redibujaba Explorar entero.
- **Un ranking que ves no hace fila:** buscar el IMDb de un título del Top 10 pide sus detalles con `urgent: true`; detrás
  de los ~260 detalles de fondo de Explorar, las series de Netflix tardaban más de un minuto en salir.
- **Tu país sale de donde estás:** sin elegirlo en Ajustes, el país (Top 10 de Netflix, JustWatch, «dónde verla») sale de
  la zona horaria y luego del idioma y región del aparato (`AppSettings.phoneRegion`, `zoneRegion`). Una Mac en inglés de
  EE. UU. en Monterrey pedía el Top 10 de Estados Unidos. Sin elegir, el guardado sigue al aparato en cada arranque.
- **Una página que terminó sin nada lo dice:** el ranking de una plataforma sin resultados enseña «Hoy no hay ranking de
  este servicio.» en vez de quedarse en blanco.
- **«Decide por mí»** (Inicio y Explorar, la misma puerta): nombre en tamaño de título con el dado en turquesa, abanico más
  grande (`deckPoster` 104) y un brillo del color de acento desde el abanico (`doorGlow`; el turquesa es voz: solo el dado).
- **«Añadir canal» sin caja:** un círculo neutro con el + en turquesa y su nombre debajo (`DS.HomeChannels.addCircle`); el turquesa no pinta el fondo ni la orilla.
- **«La temporada»** (la de ahora en Explorar): su ícono, el nombre en tamaño `display`, más color y un anillo de su color,
  más alta y, en la Mac, una tira de sus títulos que se desvanece hacia el texto.
- **La bienvenida y la guía:** en ventana ancha la marca crece hasta ×1.5 (`DS.Welcome.wideScale`, con la clase de tamaño ancha), la frase va un escalón
  arriba del cuerpo (`DS.Welcome.lead`), el texto de la bienvenida va al centro y los botones van al centro de la ventana
  con ancho tope (`DS.Welcome.buttonWidth`); antes quedaban pegados a la izquierda en la Mac.

`DesignRulesTests+Wide.testWidePassOfNov17` lo vigila; `SettingsTests.testRegionFollowsTimeZone` el país.

### Las pestañas de la Mac no dependen de la barra del sistema (17 nov 2026)

En la Mac, Explorar, Biblioteca y Buscar dibujan su propio renglón de arriba (`.macOwnTopRow { … }`, `MacTabStrip.swift`), con
las mismas medidas que el de Inicio (`HomeHeader`): logo y «Buscar» a la izquierda, la cápsula de pestañas al centro y los
botones de la pantalla con tu perfil a la derecha. Antes iban en la barra del sistema (`.toolbar`, `.principal`) y UIKit los
soltaba: al entrar a Buscar, al regresar de una ficha o al volver a Explorar la pantalla se quedaba sin pestañas o sin logo.
Dos caminos probados que no sirven: la cápsula encima del contenido (la barra del sistema se queda con los clics) y corrida
dentro de la pieza del logo midiéndose (la app se traba redibujando). `DesignRulesTests.testMacTabsLiveInTheLogoRow` revisa que
ni la cápsula ni «Buscar» vuelvan a un `.toolbar { … }`.

### Ajustes y conectar cuentas en la Mac (MA2, 17 nov 2026)

- **Lo que se abre desde Ajustes se queda a la derecha.** En la Mac, un enlace dentro de una página de Ajustes es `PaneLink`
  (`SettingsParts.swift`): abre la página junto a la lista, con su nombre arriba y «‹» para volver (`SettingsPaneHeader`). Con
  `NavigationLink` se empujaba a toda la ventana y quedaba una columna angosta sola. En iPhone y iPad, `PaneLink` es un
  `NavigationLink` de siempre. No va dentro de una hoja (la hoja hereda el entorno y abriría la página detrás).
- **Una sola pantalla de código.** Trakt, Real-Debrid y OneDrive se conectan con `DeviceCodeCard` (`Guide.swift`): dónde
  escribirlo, el código grande, «Copiar y abrir …» y «Esperando a que lo apruebes…», en Ajustes y en la guía. «Cancelar», o
  cerrar la hoja o salir de la página, deja de esperarlo; desplazarte no (en la hoja de Trakt solo se cerraba, y en Real-Debrid
  bajar por la página lo cancelaba, 30 nov 2026).
- **Nada de sensores de movimiento en la Mac.** Soltar un `CMMotionManager` en la Mac (el cielo de Ajustes al salir) trababa la
  app para siempre; `SkyTilt` ni lo crea ahí.
- **Inicio de escritorio.** En la Mac el margen de las pantallas es de 40 pt (`DS.Space.gutter`), la portada toma a lo más
  ~la mitad de la ventana (`DS.Mac.heroHeightShare`) y su logo y «Ver» crecen (`DS.Mac.heroScale`, `macHeroButtons`); el logo
  de Orbital, las pestañas, «Buscar» y tu foto crecen con la letra.

`DesignRulesTests.testSettingsPagesOpenBesideTheList` y `testNoMotionSensorOnTheMac` lo cuidan.

### Del Mac al iPad ancho (17 nov 2026)

Fernando: «tráete de Mac a iPad lo que haga sentido y dale una muy buena pulida». La regla: **lo que crece con la ventana
sigue a la ventana, no a la Mac.** `WindowMetrics.roomy` es la Mac o una columna desde 900 pt (iPad de 13" de pie, cualquier
iPad acostado). Con espacio, en el iPad también: los canales llenan el renglón, la tira de «Decide por mí» y la de «La
temporada», los logos de plataforma más grandes, el muro de lo popular en Buscar vacío y «A continuación» en Inicio cuando no
hay «Seguir viendo». Se quedan solo en la Mac: el arte a sangre pedido al ancho de la ventana (en el iPad, 800 por memoria),
las pestañas en el renglón del logo, el campo de búsqueda propio, el puntero y los íconos de línea. La ficha del iPad sigue
con pestañas (FE2-B).

**Una tira de carteles junto a un texto nunca le quita el ancho al texto:** el texto lleva `layoutPriority(1)` y la tira
(`DecideStrip`) enseña solo los carteles que caben (`ViewThatFits`). En el iPad la tira de ocho dejaba «Decide por mí» a
una letra por renglón. `DesignRulesTests+Wide.testWideRoomFollowsTheWindowNotTheMac` lo vigila.

`DesignRulesTests+Wide` lo cuida (`testMacHasItsOwnSizes`, `testMacTabsLiveInTheLogoRow`, `testMacRowsFillTheWindow`, `testMacGlassControlsHaveABase`) y `DesignRulesTests+MacLayout` el replanteamiento (`testMacLooksLikeTheDesktop`).

### Rendimiento de la Mac y el ultrawide (17 nov 2026)

Fernando: «muchos problemas de performance en la Mac… un monitor ultrawide y no funciona». Reglas:

- **Nada de fondo deja corriendo el reloj de pantalla.** Una animación larga (`withAnimation` de 16 s, `repeatForever`) o un
  `TimelineView` con calendario propio mantienen el reloj de SwiftUI a 165 Hz aunque ya terminaron: Inicio quieto gastaba
  ~48 % de CPU. Lo largo va a pasos con una tarea que se detiene sola (`Breathing`: 20 por segundo, 16 s y fin). El cielo de
  la Mac va a 2 cuadros por segundo (`DS.Sky.calmFrame`).
- **Ultrawide:** la portada de Inicio no se topa a lo ancho en la Mac (56 % del alto); cuando la caja es mucho más ancha que
  la imagen, el arte va a la derecha y se funde a la izquierda sobre su copia desenfocada (`PosterView`, `.whole`). Las
  tarjetas a lo ancho («Decide por mí», «Porque viste…») llenan la fila como las demás (con tope, unas seguían y otras
  no); «Porque viste…» pone su encabezado al lado desde 1300 pt.
- **Abrir pantallas rápido:** los estantes de Explorar son perezosos (`ShelfStack`), el muro y la tira de Explorar usan
  pósters de adorno (`PosterView(decorative:)`) y se arman columna por columna, y el destino de Ajustes va borrado de tipo
  (`AnyView`): en el iPad Explorar abría en ~0.8 s en vez de ~1.1 s y Ajustes en ~1.1 s en vez de ~1.4 s.
- **La ventana más chica de la Mac es 560 pt**; abajo de 760 la barra lleva solo el planeta, sin «orbital».

**Cómo medir (solo Debug, sin manos):** escribe en
`~/Library/Containers/<contenedor>/Data/tmp/mac-check-request` una orden por renglón (`wait 10`, `perf <nombre>`, `tour`,
`size full|W H`, `cpu <nombre>`, `off sky|breath|drift`) y corre la app desde Xcode. A los 10 s `MacSelfCheck` (en
`Perf.swift`) la lee y deja `mac-perf-<nombre>.txt` con las cinco medidas en grande (1440×900) y ultrawide (la pantalla
entera): CPU en reposo (10 s), cuadros perdidos y peor cuadro al desplazar Inicio, peor cuadro al abrir una ficha, peor
cuadro al cambiar el tamaño y memoria. `tour` deja capturas de cada pantalla en cinco tamaños en `mac-tour/`. No midas
mientras corre `sample`: detiene la app y ensucia el desplazamiento.

`load <nombre>` mide cuánto se traba la pantalla al abrir cada una (Explorar, Buscar, Biblioteca, fichas, Ajustes) con
`MainPing` (sirve aunque la ventana esté tapada) y `fichas` deja la ficha en seis tamaños, de alta a ultrawide, en
`mac-fichas/`; en el simulador del iPad se piden igual (el contenedor de la app en el simulador).

`DesignRulesTests+MacLayout.testMacPerformanceAndWideWindows` lo vigila.

### Cambiar de pestaña en la Mac (23 nov 2026)

Fernando: «le pico explorar y se tarda como 2 segundos en cambiar. Debería ser instantáneo… primero quiero evidencia».

- **Regla: cambiar de pestaña muestra lo que ya estaba armado.** En la Mac las pestañas son una baraja (`MacTabDeck`): cada
  pantalla se arma la primera vez y después solo se esconde, siempre debajo de la que ves (en la 2534, sin eso, las
  escondidas quedaban encima: la rueda del mouse les llegaba a ellas, Inicio se trababa al bajar y Biblioteca no cargaba,
  24 nov 2026). Lo escondido no cambia ningún valor del entorno (SwiftUI volvería
  a resolver cada texto y color: la primera versión lo hacía y seguía costando ~0.4 s); se pregunta con `@TabHidden` o
  `.onTabHidden`, y sus atajos de teclado van con `shownKeyboardShortcut`. Lo que antes se apagaba en `onDisappear` (cielo,
  vaivén, «a la vista» de Descargas, cursor de Buscar) se apaga también al esconderse. «Esta semana» no se relee si se armó
  hace menos de diez minutos (`RepisaModel.weeklyMaxAge`). `DesignRulesTests.testMacTabsStayBuilt` y
  `RepisaWeeklyTests.testVolverAExplorarAlRatoNoVuelveACargar` lo vigilan. Con una ficha abierta, el renglón de las
  pestañas sigue tomando clics y cambiar de pestaña la cierra (antes el velo de la ficha se comía el primer clic: «le pico
  a Inicio y no cambia»).
- **Cambiar de pestaña no toca la raíz (24 nov 2026).** En la Mac la pestaña vive en `macTabs` y solo la baraja la lee
  (`RootView.setTab`); antes cada clic pasaba por el estado de la raíz, que se recalculaba y con ella las letras y colores
  de las cuatro pantallas: ~0.5 s congelada en cada cambio, aunque la pestaña ya estuviera armada. Además Biblioteca y
  Explorar se arman solas, escondidas y una a la vez, unos segundos después de abrir la app (`DS.Mac.tabPrepareDelay`): el
  primer clic ya no paga armarlas (también Buscar, sin quitarle el cursor a nadie). Lo que se arma escondido no actúa sobre
  otra pestaña ni le habla a quien la usa: lee `@TabHidden` en sus acciones, y los consejos de Aprende esperan a que su
  pestaña esté a la vista (antes uno podía salir en Biblioteca mientras se veía Inicio). Lo que vuela hacia una pestaña (el
  póster de una descarga) llega a donde está el botón de verdad (`AppUI.libraryTabCenter`, arriba en la Mac), no a un lugar
  calculado.
  Medido (2516 → 2518): cambiar entre pestañas ya vistas, 450–550 ms congelada → nada (150–350 ms de trabajo); primera vez
  a Explorar, 2.4 s con 0.8 s congelada → 1.2 s sin congelarse; Biblioteca, 1 s → 0.6 s.
- **Cómo se mide (y cómo no).** La velocidad se mide en la app instalada (Release, la cuenta de Fernando, su ventana) con
  `ios/scripts/medir-clics-mac.sh`, antes y después, la misma secuencia con la app recién abierta. No vale medir solo en Debug ni
  con la demostración (allí se «mejoraba» y en la Mac de Fernando se sentía igual). Tres números por clic: trabajo del hilo
  de la pantalla, cuándo quedó quieta y el congelamiento más largo (Apple: >250 ms se siente, >500 ms es «Hang»).
- **Resultado (2495 → 2497, dos rondas cada una):** primera vez a Explorar, congelada 1.1–1.6 s → 0.6 s; cada cambio
  después, congelada 0.5–0.8 s → nada (10 de 10 sin congelarse) y quieta en 0.65–1.8 s → 0.35–0.7 s. Abrir una ficha no
  cambió (1.2–1.7 s de trabajo): sigue pendiente (el acomodo de los botones de la ficha, `SpreadRow`, y dibujarla entera).
- **Lo que no sirvió (segunda vuelta, 23 nov 2026, medido igual, 2498 → 2500).** Sacar la pestaña, las pilas y la ficha
  del estado de la raíz a cajas, medir la ficha redondeado y sin animación, acotar la animación del panel y no dejar armadas
  las pestañas escondidas: ninguna bajó el trabajo por clic (abrir la ficha siguió en 0.9–1.1 s y ~45 acomodos de la raíz).
  No se quedaron. Sí sirvió: el arte que respira a 4 pasos por segundo en vez de 20 (Inicio quieto: 15 % → 9 % del hilo
  principal). Ojo al medir: los clics por accesibilidad (computer use) suman 10–20 % de trabajo que el mouse no.
- **VD-A (Fernando, 25 nov 2026): un solo renglón de vidrio para las cuatro pestañas no se sube.** La V3 (el logo, «Buscar»
  y las pestañas dibujados una vez encima de la baraja) se veía idéntica, pero medida no es más rápida: volver a una pestaña
  ya vista, 63–99 ms hoy contra 92–114 ms con la V3 (2544 → 2545, siete rondas alternadas). Queda en la rama local
  `v3-renglon-comun` por si un día se quiere.

### La ficha de la Mac va en su propia capa (24 nov 2026)

Fernando: «picarle a una película es lento… tuve que hacer un force quit». Medido con Instruments en la app instalada: con
la ficha vacía (solo el título) abrirla o cerrarla congelaba la pantalla igual (~200 ms; 1 s la primera vez). El costo no
era la ficha: ponerla como `overlay` de la raíz hacía que SwiftUI volviera a acomodar y pintar todo lo de atrás (las
cuatro pestañas armadas). La versión del 21 nov (antes de la ficha a la derecha y de la baraja) era más lenta en todo:
abrir 3.4 s de trabajo con 1 s congelada, Explorar 2 s con 1 s congelada.

- **Regla: lo que flota encima de toda la pantalla de la Mac no se mete en la pantalla de SwiftUI.** La ficha vive en su
  propia capa de UIKit (`MacTitleHost`), una por ventana: la pantalla de atrás no se entera de que se abrió. Hereda lo que
  la raíz le pone a todo uno por uno (`SideTitle`); el entorno entero (`\.self`) no, porque escondía la ficha a VoiceOver.
  Lo de atrás se esconde a VoiceOver solo si VoiceOver está prendido (esconderlo rearma la accesibilidad de todas las
  pestañas: ~250 ms con un cliente de accesibilidad). `DesignRulesTests.testMacTabsStayBuilt` lo vigila.
- **Resultado (2504 → 2514, la misma secuencia, Mac con poca carga):** cerrar, 200 ms congelada → nada; abrir otra
  película, 450–550 ms congelada → 250–400 ms. Lo que queda es armar la ficha nueva (textos, dibujarla): siguiente paso.
- **Ojo al medir:** otras sesiones compilando suben la carga de la Mac a 20–80 y los números se inflan al doble; medir
  con carga < 6. Los clics de computer use pasan por accesibilidad y suman su propio trabajo.
- **Primero lo que se ve (24 nov 2026).** Los episodios, el reparto y los detalles de la ficha se arman un instante
  después de que llegó (`TitleView.belowFold`), no en el mismo cuadro del clic: abrir otra película, 808 → 760 ms de
  trabajo y el congelamiento más largo de ~400 a ~300 ms.
- **El arte del panel no se recorta hacia una orilla (24 nov 2026).** Fernando: «se ve como descentrado el póster de
  fondo». El marco del panel es casi cuadrado: un fondo 16:9 se recortaba a menos de la mitad y se corría hacia el sujeto
  (si estaba en la orilla, quedaba pegado al borde y cortado), y un póster alto se corría hacia un cuchillo y cortaba la
  cabeza. En el panel (`keepsWide`), el fondo ancho va completo arriba y se funde en su copia difuminada
  (`ArtFit.wholeTop`) y el póster alto se ancla arriba y al centro (`ArtFit.fillTop`). En el panel esto se decide antes
  que nada: con el marco casi cuadrado un póster 2:3 pasaba el límite de «completo» y se iba pegado a la derecha, como el
  destacado de Inicio (Fernando, otra vez el mismo día: «no está bien centrado»). `ArtFitTests.testWideArtStaysWholeInTallPanel`.

### Lo que no se ve no se arma (24 nov 2026)

Pedido: bajar al menos 30 % abrir la app, cambiar de pestaña y abrir una ficha en la Mac. Medido con Instruments en la app
instalada, sin clics (`ios/scripts/medir-mac-sin-manos.sh`: la app sigue unas órdenes en una compilación de medición y
marca cada una), tres rondas antes (2531) y cuatro después (2533).

- **Regla: lo que no está a la vista no se arma ni avisa.** Un panel cerrado no arma lo de adentro (el `.inspector` de la
  raíz armaba el panel lateral al abrir la app y lo repintaba con cada sondeo de la TV); lo de abajo de la ficha se
  arma hasta que llegó la ficha (`belowFold`), en una pila normal: perezosa adivinaba su alto y la ficha se «soltaba» al
  final (26 nov; «Una pantalla no se suelta al final» en `docs/sistema-de-diseno.md`); un valor que se calcula de un modelo en cada pasada se guarda hasta que el modelo cambie
  (`ObservableModel.revision`, el abanico de «Decide por mí»), y una propiedad publicada que se compara no avisa con el
  mismo valor (`@Tracked` sin `always`). `DesignRulesTests.testWhatIsNotSeenIsNotBuilt` y
  `testTrackedValuesCompareBeforeNotifying` lo vigilan.
- **Lo que llega tarde se pinta en su propia pieza** (24 nov, segunda pasada). En la ficha las versiones llegan al final
  (~0.4–1 s): «Ver», sus acciones y los detalles las leen dentro de su propia vista (`TitleLayoutHost`), y el pedido a la
  nube se sigue en `TitleDebridFollow`. Leídas en el cuerpo de la ficha, cada llegada volvía a armar la ficha entera. Un
  estado que una forma de la ficha no usa no se prende en ella (`belowFold` solo en la de una columna).
  `DesignRulesTests.testLateDataRedrawsOnlyItsPiece` lo vigila.
- **Resultado (2531 → 2533):** abrir la app, congelada 720–800 ms → 380–640 ms (mediana 750 → 470, −37 %), trabajo de la
  pantalla en los primeros 5 s 1.8–2.1 s → 1.51–1.70 s (−18 %), lista en 3.45–3.6 s → 3.05–3.45 s (−10 %). Cambiar de pestaña: 50–190 ms
  de trabajo, igual que antes, pero quieta en 100 ms en vez de 150 ms y sin congelarse nunca. Abrir una ficha: 475–690 ms
  → 430–650 ms (la serie bajó en dos de tres rondas; las películas, igual).
- **Por qué la ficha no bajó 30 %.** Lo que cuesta ya no es código de la app (~10 % de las muestras) sino que SwiftUI acomode
  y dibuje una ficha nueva: ~250 ms el primer acomodo (textos, la barra con sus botones, los íconos, el renglón de acciones)
  y otros ~250 ms repartidos en cuatro o cinco reacomodos conforme llega cada dato (Cinemeta, lo de abajo, TMDB, Letterboxd,
  las fuentes). Cambiar de pestaña ya no se congela: lo que queda es dibujar la pantalla que aparece. Para bajar más hay
  que juntar esas llegadas en un solo acomodo o armar menos ficha de entrada: es un cambio de cómo carga la ficha, no un
  ajuste.

### Deslizar sin tirones en la Mac (26 nov 2026)

Fernando: «que mejores la experiencia de scroll, que se sienta snappy… una aplicación rápida, instantánea». Medido cuadro por
cuadro en la app instalada (`scroll` de `MacDrive` deja «tirones»: ms atrasados por segundo a 120 Hz; Apple: menos de 5 se
siente fluido, más de 10 se nota), con `ios/scripts/medir-mac-sin-manos.sh` y `ios/scripts/mac-deslizar.txt`, alternando antes
y después.

- **Regla: al deslizar nada lee su lugar en la ventana en cada cuadro.** Cada póster anotaba su marco en la ventana
  (`TitleNavigationLink`, para un zoom que la ficha ya no usa) y cada fila su orilla (`RowEdgeClip`): a 120 cuadros por
  segundo y decenas a la vez, el costo crecía con cada vista armada. Lo que necesita saber dónde está lo mide una vez por
  ancho (al deslizar la página no se mueve a lo ancho). `DesignRulesTests.testNothingTracksTheWindowWhileScrolling`.
- **Lo que llega deslizando ya está.** La entrada escalonada (`entrance`) es para lo primero que ves al abrir una pantalla;
  lo que aparece después de `DS.Motion.entranceWindow` no espera ni se funde mientras deslizas.
- **Inicio entero en la Mac.** La baraja de pestañas lo tiene armado y escondido; perezoso armaba cada fila al entrar
  deslizando. En el iPhone y el iPad sigue perezoso. Explorar sigue perezoso: entero bajaba mejor pero subía peor.
- Lo que se midió y no bajó los tirones: quitar la entrada de las filas, o el realce, el marco del puntero y el origen del
  zoom de cada póster.

### La ficha a la derecha usa su propio margen (26 nov 2026)

Fernando: «debería ser más ancho el contenido. No la columna, pero sí el contenido dentro de ella». **Regla: lo que va
dentro de un panel toma el margen del panel, no el de la ventana.** La ficha a la derecha mide 460–680 pt, como un teléfono
grande; con el margen de la ventana (5 %, ~78 pt por lado) se quedaba con un tercio vacío. Todo margen de la ficha pasa por
`side`, que en el panel es `DS.TitleAction.sidePanelSide`. `DesignRulesTests.testTitlePanelUsesItsOwnSide`.

### La receta de la ficha ancha (17 nov 2026)

Fernando: «replantea con una receta el cómo se debe de armar… que la imagen que está atrás de manera inteligente se
centre». La ficha del iPad y la Mac se arma así (`WideStage`, en OrbitalModels, con sus pruebas):

1. **Escenario.** Arte y columna viven en un escenario centrado de 2.4:1 como mucho (`DS.TitleAction.stageAspect`). En una
   ventana más ancha (el ultrawide) queda al centro y a los lados sigue el mismo arte, difuminado y oscuro
   (`StageSides`); las orillas del escenario se funden en él (`StageEdges`). Nada se clava a la izquierda ni flota en un
   hueco negro.
2. **Margen.** La columna («Ver», acciones, sinopsis) y las filas de abajo empiezan en la orilla del escenario más el 5 %
   de su ancho (mínimo 40 pt, el de la TV). Las filas salen por la orilla de la ventana.
3. **Vertical.** Si la ventana es más alta que ancha (iPad parado), la columna va al centro con el texto centrado, sin el
   velo de la izquierda, y el arte se centra en el sujeto (`FocalPoint`).

4. **Banda a dos columnas (M2, 18 nov 2026).** En una ventana acostada de 1100 pt o más (la Mac, el iPad acostado sin la
   barra lateral), bajo el arte va una banda: a la izquierda lo que se hace (logo, datos, «Ver» o «Continuar», acciones), a
   la derecha la sinopsis a un ancho de lectura (hasta cuatro renglones). El arte baja al 72 % para que la primera fila
   (tráilers o episodios) se asome sin desplazar. Con letra de accesibilidad o una ventana más angosta, la columna de
   siempre. «Dirección · Con» se queda abajo (no se repite).
5. **Acciones de la Mac (A1).** Guardar · Descargar · Vista · Tráiler son círculos con su nombre chico debajo, siempre
   visible (el nombre dice el estado: «Guardada», «45 %»); en iPhone e iPad, mosaicos para el dedo
   (`\.roundActionTiles`, `ActionTileLabel.roundBody`).
6. **Vertical (I1).** Con el iPad parado, la columna (logo, «Ver», acciones, sinopsis) va al centro. Reabre los botones al
   centro (FE2-A, descartado el 4 nov) solo para esa posición; acostado sigue a la izquierda.
7. **Lo de abajo usa todo el ancho (23 nov 2026).** Con el iPad parado, las pestañas, los episodios, el reparto y las
   filas arrancan en el margen de la pantalla, no en la orilla de la columna centrada: así dejaban un hueco a la
   izquierda (Fernando: «estás desperdiciando ahí espacio»). `WideStageTests.testPortraitRowsUseTheWholeWidth`.

No se arregla la ficha moviendo márgenes sueltos: se cambia la receta y sus números. Canvas de la decisión:
`docs/producto/ficha-ancha-2026-11-18/propuesta.html`.

### «más» solo si el texto se corta (17 nov 2026)

Fernando: «un texto corto… que si le picas más, no sale más, que no aparezca… que sea inteligente». Ningún «más» se decide
por número de letras: todo texto plegable usa `FoldingText`, que mide el texto completo contra el que se ve y solo pone
«más» si de verdad se corta (la sinopsis en iPhone, iPad y Mac; la biografía de una persona ya medía así). El botón de la sinopsis de un episodio queda a la derecha, separado de las estrellas, y abre el texto en el mismo renglón sin animar el desplazamiento de la lista ni iniciar la reproducción (`testEpisodeSynopsisOpensWithoutPlaying`). La TV corta la
sinopsis a tres renglones sin «más».

### Pantalla ancha: la orilla crece y las filas tienen flechas (18 nov 2026)

Inicio replanteado para Mac e iPad (MI2 · II1 · C1–C6, `docs/producto/inicio-ancho-2026-11-18/`). Reglas para toda la app:

- **La orilla crece con la ventana (C2).** Con espacio (`WindowMetrics.roomy`) `DS.Space.gutter` es el 5 % de la columna, de 40 a
  160 pt (`DS.Space.wideGutter`), como la orilla de la ficha ancha; en el iPhone y el iPad angosto, 16. Nunca un margen fijo nuevo.
  También la lista de Ajustes en la Mac (PU3-A), que iba pegada a la orilla.
- **Lo elegido se nota de un vistazo.** La sección abierta, el filtro puesto: el relleno de lo elegido (`DS.Opacity.selectedFill`
  sobre el texto) y su nombre en seminegrita, nunca una superficie apenas distinta (`surfaceRaised`). La sección abierta de
  Ajustes en la Mac casi no se veía (PU3-A, 26 nov 2026). `testSettingsSidebarKeepsTheGutterAndShowsWhereYouAre`.
- **Las tiras cuentan columnas (C5).** Con espacio, pósters y tarjetas anchas llenan el renglón (`DS.Poster.filling`: de 5 a 10
  pósters, de 3 a 6 tarjetas anchas) con un pedazo de la siguiente asomando. «Lo nuevo de lo tuyo» toma el ancho de un póster.
- **Toda fila horizontal lleva ‹ › con el puntero (C4).** `.pagingArrows()` en su `ScrollView`, en toda la app (Inicio,
  Explorar, Biblioteca, la ficha, Lo que ves): salen al pasar el mouse o el trackpad y avanzan casi una pantalla; con el dedo
  no salen. Las que no llevan (cápsulas, selectores, carruseles de página completa) lo dicen en su renglón: «sin flechas:
  <motivo>». `testEveryRowHasPointerArrows` revisa todos los archivos (antes solo los de Inicio, y Explorar y Biblioteca se
  quedaron sin flechas hasta el 26 nov 2026).
- **Una sola barra arriba en el iPad con espacio (C1).** Como la Mac: el logo, «Buscar», las pestañas y tu foto en el renglón de
  la pantalla (`TopRow.tabsInLogoRow`, `macOwnTopRow`); la barra de pestañas del sistema se esconde. Angosto, la de siempre.
- **Inicio: tablero o cine (MI2 · II1).** Ventana acostada y ancha (1100 pt en el iPad, 1200 en la Mac; `HomeBoard.isOn`):
  la portada como tarjeta en dos tercios y a la derecha lo tuyo («Seguir viendo» en renglones, «Lo nuevo de lo tuyo» y «Decide
  por mí», `HomeBoardPanel`). De pie, angosta o con letra de accesibilidad: la portada de orilla a orilla de siempre. El control
  abierto a la derecha angosta la columna y puede volver el cine.
- **«Decide por mí» es tarjeta con espacio (C6).** Al final de «Seguir viendo» (cine) o en el panel (tablero), sin la tira.

### Tu nube: nunca Real-Debrid a secas (18 nov 2026)

DN1: Orbital funciona con Real-Debrid, TorBox o AllDebrid, una a la vez (Ajustes › Cuentas › Tu nube; la guía abre la misma
página en su hoja, `DebridCloudSheet`).

- **Los textos dicen tu nube.** Usa `service.name`, `service.site` y `service.keyPlace`, o `Text(_:cloud:locale:)` para un texto
  del catálogo. «Real-Debrid» a secas solo vale si el texto nombra las tres, o si es algo que solo tiene Real-Debrid (el código de
  real-debrid.com/device, canjear puntos) y se marca `// solo Real-Debrid`.
- **Antes de elegir no se nombra ninguna sola.** Primero «Ya tengo cuenta» y «Todavía no tengo», y no se recomienda ninguna.
- `DesignRulesTests+Cloud.swift` lo vigila.

### Mantener no es tocar (18 nov 2026)

Un botón que además se mantiene presionado (para explicar, para la segunda acción del control) no hace también lo del toque
al soltar. Cada `LongPressGesture` simultáneo lleva en su renglón `// soltar-no-toca: <cómo>` (una marca `held` que el
botón revisa). Se vio en «¿Qué ya tienes?»: mantener para leer qué es marcaba la tarjeta como «la tengo».
`DesignRulesTests.testHoldingIsNotAlsoTapping` lo vigila.

### La guía no se reacomoda (18 nov 2026)

El paso donde estás sigue en el plan de la guía aunque ahí mismo conectes la pieza (tu nube, Trakt, la TV): la luna del arco
no regresa al principio. `OnboardingModel.plan` incluye los pasos visitados (`reached`).
`OnboardingModelTests.testConnectingOnItsStepKeepsThePlace` lo vigila.

### En las escenas de la guía nada se corta (18 nov 2026)

Las miniaturas de la guía son angostas: un nombre junto a un ícono no cabe y salía «i…», «iP» en el dibujo de Trakt. Si un
texto puede no caber, va dentro de `ViewThatFits` con una versión sin texto (solo el ícono, y el nombre para VoiceOver); nunca
se trunca. `DesignRulesTests.testSceneDeviceNeverCutsItsName` vigila `SceneDevice`.

### Esperas que se cancelan (19 nov 2026)

En un `.task(id:)`, cuando cambia el `id` SwiftUI cancela la tarea vieja, pero `try? await Task.sleep` se traga la
cancelación y lo de abajo corre igual, tarde, sobre lo nuevo. Pasó en la primera pantalla de una lección (la escena se
congelaba antes de aparecer) y estaba igual en «¿Seguro?», el póster que se rinde, el salto pendiente del reproductor y el
mosaico. Se escribe `guard (try? await Task.sleep(…)) != nil else { return }` (o `break` en un ciclo).
`DesignRulesTests.testTaskIDWaitsStopWhenCancelled` lo vigila.
Un tope de tiempo («espera a lo más N segundos») corta de verdad: un grupo de tareas no termina hasta que todas sus
tareas terminan, así que si lo esperado no hace caso a la cancelación (la red sin contestar, una bajada de carteles) la
pantalla se queda esperando aunque el tope ya pasó (14 dic 2026: «Decide por mí», abrir una descarga sin red, la ruleta de
Los Simpson). Se escribe `Deadline.within(segundos, or: respaldo) { … }`. `DesignRulesTests.testUnTopeDeTiempoNoEsUnGrupoQueEspera`
lo vigila.

### Los días son de tu calendario (28 nov 2026)

Una fecha que solo dice el día («Vista el 1 nov», «El día que salió») es ese día donde estás, al enseñarla y al mandarla a
Trakt. Leída como medianoche UTC, en México salía el día anterior (Letterboxd y la ficha) y una del 1 de enero caía en el año
pasado. Se lee con `ISODates.localDay`. `DesignRulesTests.testCalendarDaysAreReadInYourTimeZone` lo vigila. Y se escribe igual en toda la app: «7 ene», «17 dic» («Jan 7» en inglés), nunca «7.ene» junto a «17 dic» en la misma fila (15 dic 2026); el día y el mes salen de `Strings.date(…, .dayMonthShort, …)` (`Vocabulary.dayMonthShort`). `DesignDecisionsTests.testOneDayMonthFormat` y `VocabularyTests.testDayMonthShortIsOneFormat`.
Lo que cambia cada día o cada semana (el mazo de «Deslizar», las recetas y «Esta semana» de Explorar) también cambia a tu medianoche, en el iPhone
y en la TV (DIA-A, 29 nov 2026; antes, a las 18:00 en México): `ISODates.dayNumber` aquí, `local_day` en la TV
(`test_the_deck_day_changes_at_your_midnight`).

### Los botones de los avisos van juntos (28 nov 2026)

Los botones de un aviso («Ver», «Ver en la TV», «Reintentar», «Ver ahora») siempre salen, en el idioma de la app. Se
registran todos de una vez (`NotificationButtons.register`) al abrir la app, al cambiar el idioma y al prender o apagar tu
Orbital; registrados cada uno por su lado, el último borraba a los demás. `DesignRulesTests.testNoticeButtonsAreRegisteredTogether`.

### Escenas de lección: escala y giro antes del lugar (19 nov 2026)

En una escena de Aprende, una pieza puesta con `sceneAt` crece o gira con `.scaleEffect`/`.rotationEffect` **antes** de
`sceneAt`; después, crece alrededor de la esquina del lienzo y se sale de su lugar (los tres pósters de «Junta filtros» se
salían de la cuadrícula). `scenePut` con escala o giro, solo en piezas que vuelan con `dx`/`dy`.
`DesignRulesTests.testScaledScenePiecesScaleBeforeTheirPlace` lo vigila.

### Idiomas en un solo lugar (22 nov 2026, ID-A)

Todo lo de idioma vive en un renglón de Ajustes, «Idiomas», igual en iPhone, iPad y Mac: la app (menús), los títulos y
sinopsis (aparte; si nunca lo elegiste, el mismo de la app), lo que ves (el audio, en orden), los subtítulos y el país. Dos o
tres opciones cortas se eligen a la vista con `DSSelector`, nunca con una lista que abre otra pantalla.
`testLanguagesLiveInOnePlace` y `testOneSelectorEverywhere`.

### La isla abierta se ve entera

El icono de TV deja aire antes de la curva derecha, tanto en pausa como al reproducir.
Lo que muestra una actividad en vivo en la isla abierta cabe completo, sin cortarse por abajo: iOS le da un alto fijo, así
que cada actividad usa en la isla sus propias medidas, más chicas que las de la pantalla bloqueada (26 nov 2026: la pausa de
«Viendo en la TV» salía a la mitad). Lo vigila `DesignRulesTests.testTheOpenIslandFitsWhole`.

### Jalar para actualizar, solo donde hay algo que traer

Jalar hacia abajo actualiza solo donde lo de la pantalla viene de internet y cambia sin que hagas nada: Inicio, Explorar, Juegos
y lo tuyo de Trakt (Mi lista, Viendo, Vistas, Historial, Series que sigues, listas). Lo que vive en el aparato (En este iPhone,
tus colecciones) no se jala, y Biblioteca solo con Trakt (Fer, 15 dic 2026: «aparece en En este iPhone… no tiene sentido»).
La marca de Orbital mide 52 con su luna de 10, en un hueco de 84. `testPullToRefreshOnlyWhereSomethingComesFromTheInternet`
lleva la lista.

### Una descarga no se traba al final

Un pedazo que se queda sin datos se nota pronto (antes de que iOS dé por atorada la tarea y avise «error») y se vuelve a pedir
ya, solo, desde lo que ya trae; uno que gotea (a menos de 1/8 de sus compañeros que bajan en ese momento, o de lo mejor que
dio esa descarga cuando va solo) también; si todos van lentos a la vez (saliste de la app, la red), no se toca ninguno: al
salir iOS los frena juntos y volver a pedirlos todos dejaba la descarga a la mitad (Fer, 15 dic 2026: «se trabó la mitad»).
Fuera de la app, con la tarea de iOS, las conexiones no bajan a prioridad de fondo (caían a ~1 MB/s y el aviso de iOS parecía
trabado). Al terminar, el aviso de iOS dice 100 % antes de cerrarse (se quedaba en «340 MB / 342 MB»). Cuando iOS vence su tarea se le contesta en ese momento (Fer, 15 dic 2026: «siempre aparece un error descargando… se traba en
los últimos segundos»). `testADownloadDoesNotStallAtTheEndNorLeaveAnError`.

### Lo que baja se ve al momento en la pantalla donde estás

Toda pantalla de Descargas sigue la cola mientras está a la vista: el avance corre y lo que termina pasa a «Listas» sin salir
y volver a entrar. Antes solo la portada de la Biblioteca la seguía y, al entrar a «Descargas», se quedaba detrás y dejaba de
seguirla: lo terminado se quedaba en 99 % (Fer, 15 dic 2026). `testEveryDownloadsScreenFollowsTheQueue`.

### Una descarga, un aviso

Una descarga tiene un solo aviso en la pantalla bloqueada y nunca dice «En espera» mientras baja (15 dic 2026: salían dos y
uno decía «en espera» con la película bajando). Desde que se pide la tarea continua de iOS, que enseña el suyo, el de Orbital
se quita, también si iOS empieza la suya mientras la de Orbital se arma (`testOrbitalsDownloadActivityNeverJoinsIOSOne`); con la app en segundo plano, donde ya no se puede corregir, «En espera» es solo la pausa. Lo vigila
`DesignRulesTests.testOneDownloadNoticeThatNeverSaysWaitingWhileItDownloads`.

## 4b. Bilingüe

Textos en `Localizable.xcstrings` (es base, en); fichas según el idioma de la app; lo guardado en Stremio
lleva el título original. Audio y subtítulos tienen su propio idioma, separado.

## 5. Decisiones que quedan abiertas

- Si «Ver» y «Para ti» deben fundirse en una sola pestaña (hoy son dos para igualar la TV).
- Estilo del destacado: póster fijo (maqueta) o carrusel.

## 6. Trakt

**Propuesta de ubicación:** Trakt es una fuente más de Para ti → Listas (selector Todo · Trakt · Netflix · Disney+ · HBO Max;
dentro de Trakt: Watchlist · Tus listas · Viendo · …, con «Tuyo» antes que «Descubrir»), y la watchlist se asoma en Inicio.

**Scrobble: obligatorio.** La app lo hace por sí sola; Orbital también (hoy `trakt.py` solo lee). Stremio sigue siendo la fuente
de verdad de qué viste y cuánto. Cada reproductor avisa de lo que reproduce él mismo (en línea: `/scrobble/stop`, que responde
409 si ya está registrado; sin conexión: `/sync/history` con la fecha real, comprobando antes que no exista).

**Obstáculo a resolver antes de escribir código** (investigación del 2026-10-12, ver el artefacto de la propuesta):
- Cuentas gratuitas: una sola «app comunitaria» conectada (anuncio del 22-jul-2026); Stremio casi seguro ya la ocupa.
- Crear una app de API exige VIP desde agosto de 2026; la aplicación de Trakt de Orbital puede haber desaparecido.
- Sin confirmar: si una app propia cuenta como conectada y si un mismo `client_id` en dos dispositivos cuenta como una sola.
- Sin confirmar: si lo que se escribe en Stremio llega a Trakt (no hay evidencia): la app no depende de eso.
- Los términos de Trakt no se pudieron leer.

**Lo que debe comprobar el usuario:** en trakt.tv → Ajustes → Apps, cuántas apps hay conectadas y si la de Orbital sigue existiendo.

### Las fechas ISO se leen con `ISODates` (21 nov 2026)

Nunca un `ISO8601DateFormatter()` nuevo por llamada: se usa `ISODates.parse`, `ISODates.string` o `ISODates.day`
(`OrbitalAddons/ISODates.swift`), creados una sola vez. *Por qué:* crear uno arranca ICU y gasta mucha pila; la ficha de una
serie armaba dos en cada dibujo y, al girar el iPhone (también con el reproductor encima), la 2436 se cerró por pila agotada.
`ISODatesRuleTests` falla si vuelve a aparecer fuera de `ISODates.swift` y de la demostración.
Y la ficha no se traba con series largas (2 dic 2026): `ISODates.parse` lee la forma de siempre
(«2026-10-23T02:00:00.000Z») a mano, sin ICU. *Por qué:* cada lectura con el formateador clona uno de ICU, la ficha lee la
fecha de cada episodio en cada dibujo y, al abrir o cerrar el Duo, la 2959 tardó más de 5 s y el sistema la cerró.
`ISODatesRuleTests.testUsualShapeIsReadWithoutICUAndMatchesTheFormatter` y `testThousandsOfEpisodeDatesAreCheap` lo vigilan.
Una fecha con solo el día (Cinemeta) cuenta desde que empieza ese día **en tu calendario**, en todas partes: «ya salió» y
«salió después de que terminaste» usan la misma cuenta (`CinemetaParsing.airsAt`). Antes, terminar un episodio la noche
antes del estreno dejaba la serie fuera de Seguir viendo para siempre (`ContinueReturnTests.testFinishingTheNightBeforeTheReleaseStillBringsItBack`).

**Cada renglón de Ajustes lleva su ícono (23 nov 2026).** También los interruptores y selectores de las subpáginas
(Subtítulos, Letra, Reproducción, Descargas, Avisos, País): `DSToggleRow`, `SettingsMenuRow` (menú), `SettingsChoiceRow` (dos o
tres opciones a la vista) y `SettingsRow`, cada uno con `symbol:` y `tint:`. Un `Toggle`/`Picker` suelto se veía crudo y su
texto empezaba más a la izquierda. `testEverySettingsRowHasItsIcon` lo cuida.

**Lo que llega de iCloud se lee también al arrancar (23 nov 2026).** En la Mac la app nace activa y `onChange(of: scenePhase)`
no corre al abrir: lo que depende de «al volver a la app» se pide además en un `.task` del arranque (tu nube compartida:
el TorBox del iPhone no llegaba a la Mac hasta abrir su página). `testSharedCloudIsReadAtLaunch` lo cuida.

**Girar el iPhone no cierra la ficha (23 nov 2026).** La 2480 se volvió a cerrar al girar con el reproductor encima: la ficha de
abajo se rearmaba dentro de la pila del giro y SwiftUI se acababa la pila resolviendo el tipo enorme de su cuerpo. Cada forma de
la ficha (ancha y de una columna) va en su propia vista con el tipo borrado (`TitleLayoutHost { AnyView(...) }`), así se arma en
su turno y no dentro del cuerpo de `TitleView`. `testTitleLayoutsBuildInTheirOwnView` falla si se vuelve a llamar directo.

### El video, del tamaño de su imagen (21 nov 2026)

Parado, el recuadro del video toma la forma de la imagen de verdad: si el archivo trae rayas negras pintadas a los lados (un 4:3
rellenado a 16:9), `PictureBars` las encuentra en tres cuadros y el motor llena ese recuadro, así que las rayas quedan fuera.
Parado no hay zoom: ni «Imagen» en el «⋯» ni pellizco. Acostado sí, y el video sigue a los dedos mientras pellizcas. *Por qué:*
*It's Always Sunny* T4 salía parado con dos rayas a los lados, y llenar parado recortaba tres cuartas partes de la imagen.
Acostado con «Completa» también: el recuadro toma la forma de la imagen dentro de la pantalla y las rayas quedan fuera. En el
iPhone se ve igual, pero en una pantalla más angosta que 16:9 (el Duo cerrado, el iPad) la imagen crece en vez de quedar entre
rayas por los cuatro lados (Fernando, 1 dic 2026, *Los Simpson* T8 E3 en el Duo cerrado). Parado en una pantalla bajita (el
Duo cerrado), un 4:3 bajo ✕ no crecía nada: ahí usa también la franja de ✕ (esa barra pasa abajo, como al subir el video) y
las columnas negras se achican; nunca tapa los controles (`PlayerLayoutTests`). Acostado, el video solo se mete bajo las
orillas cuando ocupa la pantalla entera: un recuadro más chico que se estiraba salía cortado a los lados. En el modo iPod la
rueda aparta como mucho un tope fijo, no la mitad de una pantalla ancha, para que el 4:3 crezca en el Duo abierto.
`DesignRulesTests+VideoFrame` falla si el motor recibe otro zoom que `engineZoom` o si vuelve un zoom en vertical.

### Un aviso arriba a la vez (23 nov 2026)

En el reproductor nunca se ven dos avisos de texto arriba al mismo tiempo. Comparten un solo lugar y `topNotice` elige cuál:
primero la guía del pellizco mientras tienes los dedos puestos, luego el aviso con botones, luego el resultado de lo que
acabas de hacer (el zoom) y al final lo que solo informa (subtítulos, «Orbital ajustó la imagen»). Cada uno conserva su
forma. *Por qué:* al pellizcar, «Suelta para llenar la pantalla» salía encima de otro aviso y chocaban.
`DesignRulesTests+TopNotice` falla si un aviso de arriba vuelve a pintarse por su cuenta o con otra píldora.
Acostado con el panel «Audio y subtítulos» abierto, el aviso sale sobre el video, nunca debajo del panel, y su título baja
a un segundo renglón en vez de cortarse (7 dic 2026:
«Subtítulos ajustados a tu copia» se leía cortado). `testPlayerNoticesNeverCoverTheLoadingButton` lo vigila.
Los segundos de la sincronía de subtítulos se escriben igual en todo el panel, con coma en español («+4,9 s»), como la TV:
antes «ajustado solo» decía «+4,9 s» y al reabrir «recordado para esta versión» «+4.9 s». `testSubtitleSyncSecondsUseOneFormat`.

El aviso del ×2 también cuenta (VX-C · PO-A, 3 dic 2026; lugar PO-B, 6 dic 2026): **va siempre centrado sobre lo que se ve
del video, a la misma distancia de su borde de arriba (`DS.Gesture.speedPillInset`), y si ahí tocaría un botón de la hilera de
✕ baja justo debajo de ella**: la misma regla en el iPhone, el Duo cerrado y abierto, el iPad y la Mac, de pie y acostado, con
o sin controles y con «Recortar» (`SpeedPillPlacement`, sin casos por aparato). Acostado en el iPhone cae en el hueco de la
hilera de ✕; en el Duo abierto y acostado, bajo sus botones. Lejos de los subtítulos y de la barra, que van abajo. **De pie,
si bajo el video hay negro donde cabe, va ahí, fuera de la imagen** (X2-D, 15 dic 2026), centrado bajo el video y a
`DS.Gesture.speedPillBelowVideo` de su orilla de abajo y de lo que sigue; si no cabe o ahí hay algo (los controles a la vista, el panel de
«Audio y subtítulos» o «Episodios» abierto, que lo tapaba, «Saltar intro» o «Siguiente episodio» bajo el video, un video que
llena la pantalla) va adentro como siempre (`SpeedPillPlacement.under`). Con el dedo puesto no cambia de lugar: cambiar
rehacía el aviso y repetía el «1×→2×». Si los controles salen o se van con el aviso a la vista, **no viaja por encima de la imagen**: se
desvanece en un lugar y aparece en el otro ya como estaba (sin repetir el «1×→2×» ni dejar caer el candado), con fundido
también con «Reducir movimiento». «Saltar intro» y «Siguiente episodio» solos usan una sola condición para dibujarse y para
el aviso (`skipIntroFloats`, `upNextFloats`), y lo mismo los controles y el panel (`controlsOn`, `dockOpen`). Acostado no cambia. *Por qué:* de pie el video es una franja bajita y adentro tapaba la imagen; arriba del video no
hay negro (va la hilera de ✕). La hilera de ✕ cuenta si se midió en la misma postura (la medida guarda la suya): antes, en el Duo cerrado, el aviso se le encimaba. Dice con
ícono y número, sin instrucciones; al soltar fijo se queda menos de 1 s (0,7) y se va solo; quitarlo con el dedo tarda 0,4 s,
y vuelve con los controles. Mientras sale, no sale otro aviso. *Por qué:* «que solamente dure un par de segundos y que no tape
mucho tiempo»; en el Duo abierto de pie quedaba muy arriba, lejos de la imagen (6 dic). `testSpeedNoticeIsShortIconOnlyAndAlone`,
`testSpeedPillSwapsPlacesWithoutTravelling` y `SpeedPillPlacementTests` lo vigilan.

### Lo que Orbital ajusta solo se puede deshacer (6 dic 2026)

Cuando Orbital quita sola las franjas negras pintadas a los lados, el aviso «Orbital ajustó la imagen» trae ↺ «Deshacer»
(DH-B): regresan las franjas, el aviso dice «Imagen original» y en ese video ya no se ajusta sola. El ajuste se apaga con
«Quitar franjas negras» en Ajustes › Reproducción y en el «⋯» del reproductor, el mismo interruptor (AJ-A). Acostado no hay
aviso. *Por qué:* un cambio automático sin camino de vuelta se siente como una falla. `DesignRulesTests+FramedUndo` y
`PlayerFramedUndoUITests` lo vigilan.

### Un solo play/pausa (6 dic 2026)

El reproductor tiene un solo botón de play/pausa, el grande al centro del video: con los controles, y también el momento en
que se ve tras pausar o seguir con dos dedos o con doble toque. Nunca se ven dos. *Por qué:* el del gesto era otra pieza, en
otro lugar, y a veces chocaba con el de los controles. `DesignRulesTests+PlayPause` falla si vuelve otro.

El ×2 es vidrio nativo (5 dic 2026): una cápsula «2×», sin flechitas (15 dic 2026), que se llena de un líquido turquesa de izquierda a
derecha, pegado al dedo (de 0 donde lo tienes al empezar; cuenta lo mismo moverlo hacia arriba, abajo o a los lados), y llega a su orilla al 90 % del recorrido, justo donde cae el candado; fija, el candado cae
junto al «2×», y es solo el símbolo turquesa dentro de la misma cápsula (sin insignia, aro ni círculo aparte), y al quitarlo el
líquido y el tinte se vacían juntos desde ese mismo punto, con el tiempo o con el dedo, lo que vaya más rápido (mover el dedo
poco no lo vuelve a llenar ni detiene el tiempo); el candado ocupa siempre lo del abierto, así la cápsula no cambia de ancho al
abrirse. Dura exactamente lo que
el dedo siga puesto: lo vigila un reconocedor de iOS (`FastForwardHold`) que solo avisa «terminó» al levantarlo (con la pulsación
larga de SwiftUI se quitaba solo a la mitad de un segundo). Sale con un resorte corto, se va rápido y, con «Reducir movimiento», solo
se desvanece. Vibra una vez por cosa que haces (empezar, fijar, quitar con el dedo), nunca al soltar ni cuando se quita solo.
`FastForwardRingTests` y `PlayerSpeedPillUITests` lo vigilan.

**El color de un vidrio llega a su borde** (14 dic 2026): lo que se llena de color (el líquido del ×2) va encima del vidrio con
su misma forma y sin margen, o es el vidrio mismo el que se tiñe; nunca recortado ni pintado por dentro, que deja un anillo oscuro
entre el color y la orilla, y sin un aro encima para taparlo. El color termina en una sola orilla, la del vidrio. Excepción a
propósito: la columna de brillo y volumen lleva una orilla gris fina para que no se pierda sobre una escena blanca (11 dic).
*Por qué:* Fer, sobre el ×2: «hay un margen que queda del color del vidrio, como negro». Una marca con su margen dentro del
vidrio (el círculo de lo elegido en la pastilla de tipo) no es un relleno y no cuenta; un texto recortado o un material tampoco
pintan. Lo que se ve lleno queda fijo: el líquido del ×2 llega a la orilla en el mismo punto en que cae el candado. `DesignRulesTests+VidrioTenido` lo
vigila, también en la pausa de los juegos (`PausaOrbital`, `BotonOrbitalVista`).

### Lo que eliges en el reproductor se ve al tocar (23 nov 2026)

Cambiar de versión, de audio, de subtítulo o de episodio se ve elegido al momento (la palomita, la carga) aunque el motor o la
red tarden, y el último toque gana: lo que llega tarde de un toque anterior no se pone encima ni te regresa al principio. Lo que
no se ve (guardar en Stremio y Trakt, la bitácora) corre aparte y nunca hace esperar al cambio. *Por qué:* tocar dos versiones
seguidas empezaba la película desde el principio, el audio nuevo no se marcaba hasta 2 s después, un subtítulo de internet que
llegaba tarde tapaba el que elegiste y otro episodio esperaba a que se guardara el anterior. `InstantSwitchingTests` lo vigila.

### Pegar es el botón del sistema (22 nov 2026)

Para pegar se usa `PasteButton`, nunca `UIPasteboard.general.string` leído por código; al pegar se quitan los espacios y los
saltos de las orillas. *Por qué:* leerlo por código hace que iOS pregunte «Permitir pegar» cada vez, y así pasaba al pegar la
clave de una nube. Copiar (escribir en el portapapeles) sí se vale. `DesignRulesTests+Paste` falla si vuelve una lectura.

### Lo que va a la TV no suena también en el iPhone (26 nov 2026)

Fernando: «la puse en la tele y estaba reproduciendo el audio del iPhone». **Al mandar algo a la TV, el iPhone se queda en
silencio**: el reproductor de aquí se cierra y su motor se detiene, aunque ya no esté en pantalla (en segundo plano o en
imagen en imagen), también desde el botón «En la TV» del widget. Lo cuida `DesignRulesTests.testSendingToTheTVSilencesThePhone`. Lo mismo si sales **mientras carga**: la carga a medias se suelta y nunca se pone a sonar sin pantalla (`testALoadYouLeftNeverStartsPlaying`).

### El control de la TV: el teclado y los juegos (26 nov 2026)

**El teclado del control solo se va cuando buscas, cuando lo bajas tú o cuando la TV deja la búsqueda**; el ícono del teclado, al inicio del campo, es el único botón para subirlo o bajarlo: dice cómo está (teclado / teclado con ⌄) y VoiceOver dice «Mostrar teclado» u «Ocultar teclado» (Fer, 14 dic 2026): moverte por los resultados no lo esconde, y el control nunca se queda en «escribir» con la TV en otra pantalla (Fer, 11 dic 2026). **Un juego que se
abre o está abierto en la TV siempre se puede cerrar desde el control** (con confirmación), y un «Buscar» repetido al instante
no sale dos veces. Lo cuida `DesignRulesTests.testRemoteKeepsTheKeyboardAndCanCloseAGame`. **Arrastrar la línea de tiempo del control no mueve la tarjeta**: el minuto ya ocupa su lugar, la barra gana sobre la hoja y, al soltar, el punto espera a la TV (`testScrubbingTheRemoteDoesNotMoveTheCard`). **La tarjeta corta de «Viendo en la TV» y la isla usan las teclas del control completo** (anchas, mate, pegadas; TC-B e IS-B): `testShortCardAndIslandUseTheRemoteKeys`.

- Duo abierto y acostado: los avisos de vacío, de error y de «Sin internet» van en la mitad izquierda, nunca centrados sobre el pliegue (30 nov 2026).
- «Decide por mí» en el Duo: de pie, arriba solo los carteles (grandes) y abajo, centrados en su mitad, las maneras, los filtros, el nombre y «Ver»; acostado, los carteles a todo lo que quepa y debajo el nombre a la izquierda y los botones a la derecha (30 nov 2026).
- Una pantalla que se parte en el pliegue usa la pieza común `FoldHalves`; nadie arma a mano sus dos mitades (30 nov 2026); Aprende, la guía, la bienvenida, Ajustes y Descargas ya la usan (Descargas: arriba, a todo lo ancho, «Orbital usa…» a la orilla de las tarjetas de abajo; debajo, a la izquierda lo que baja y la descarga inteligente y a la derecha lo listo para ver o, con la nube, «Lo que pediste», con «Descargando» y «Series» a la misma altura; 1 dic 2026).
- Todo lo que una pantalla enseña se abre al tocarlo: lo que se abre encima se apila en el camino de la pestaña, y una pantalla con cosas que abrir adentro nunca se abre con `navigationDestination(item:)` (en el Duo abierto, el iPad y la Mac, las series descargadas y las carpetas de Mi media no abrían). Una pantalla metida dentro de otra no pone su propio título (salía «La Oficina. La Oficina»). Lo cuida `DesignRulesTests.testDownloadsSplitsAtTheFoldAndOpensWhatItLists` (1 dic 2026).
- «Audio y subtítulos» se abre solo y fijo únicamente en el iPad de pie; en el iPhone Duo abierto se abre cuando lo pides (Fernando, 1 dic 2026: «siempre se abre la tarjeta de audio y subtítulos»).
- Una versión que falló (el aviso de 30 s de Real-Debrid, un enlace muerto) no se escoge sola otra vez en ese episodio o película durante 12 horas, aunque cierres el reproductor y vuelvas con «Seguir viendo» (Fernando, 1 dic 2026, *Los Simpson*). Lo cuida `RetryOnlyWhenItFailsTests.testAVersionThatFailedIsNotPickedAgainWhenYouComeBack`.
- Una hoja, tarjeta o panel no deja un hueco abajo: el aire de abajo (y el de arriba) es el de los lados, más un respiro. La
  hoja mide lo que trae, y donde no hay asa ni barra de inicio (el panel del Duo) su aire es el de los lados. Se mide en los
  pixeles, no a ojo: `EvenAir` en las pruebas de interfaz (Fernando, 30 nov 2026: «en la tarjeta de versión hay un espacio vacío abajo»). Una hoja pegada a la orilla (pantalla grande, el Duo abierto) no suma el aire que la hoja flotante del iPhone se come (`DS.Remote.sheetAllowance`, `compactFoot`; 11 dic 2026, el control con algo puesto). La hoja completa del control usa también el lugar de la barrita de inicio en el iPhone: termina con el aire de los lados más `sheetFloatFoot` bajo lo último, con el teclado cerrado y después de abrirlo y cerrarlo (14 dic 2026: quedaban ~68 pt abajo contra 16 a los lados; `RemoteSegunLaTeleUITests.testTheSheetEndsWithoutDeadSpaceBelow`). Desde la Live Activity de TV, si ya se sabe qué está sonando, la hoja sube con la altura ya medida y la conserva durante la puesta al día. El estado queda junto al título (`testActivitiesKeepTheirOwnDestinations`). Desde el aviso «En la TV», Control prepara la hoja para el título enviado, sin volver a levantarla cuando llega su estado (`testTheTVConfirmationOpensControlAtOneHeight`). Y al revés, lo de abajo nunca queda fuera:
  si no cabe (el control en el Duo cerrado), lo de arriba y abajo se aprieta un poco —teclas de 44 pt con el nombre al lado,
  la fila de cinco en íconos, pad y voz más bajos, el campo de escribir solo cuando la TV lo pide— y abrir o cerrar el Duo
  pasa de una forma a la otra con una animación (Fer, 11 dic 2026: «que todo quepa»). Lo cuida
  `DesignRulesTests.testRemoteFitsTheClosedDuoAndAnimatesBetweenShapes`.
- Los avisos flotantes (avisos, calificar) toman su ancho de `noticeWidth()`: angostos en el iPad y la Mac y, con el Duo abierto y acostado, en la mitad derecha (30 nov 2026).
- Lo que no tiene arte enseña su clase: la cinta en películas y series, el control en los juegos (`missingSymbol`, 30 nov 2026).

## Lo que sueltas se queda donde lo dejaste

Al terminar un gesto (pellizcar el video, aventar una carta) nada se reacomoda solo: la imagen no se encoge y vuelve a crecer, y
el final del gesto no cuenta como otro gesto. Tocar una carta abre lo que muestra; cambiarla es aventarla o ‹ ›. Lo vigilan
`DesignRulesTests.testVideoModeChangesDoNotAnimateOnTheirOwn`, `PlayerPinchUITests` y `testBecauseCardOpensItsTitle`
(Fernando, 1 dic 2026).

## Explorar: una entrada por lista, sin repetir (OE-A y NS-A, 8 dic 2026)

- **Regla (regla 16):** una película nunca sale dos veces en la misma pantalla de Explorar; la entrada de más arriba se la
  queda y las de abajo eligen otra de su lista. Lo prueban `MotorRotationFixtureTests.testExplorarSinRepetir`,
  `tests/test_rotation.py::test_explore_fixture` y `tests/web/explorar.test.mjs` con la batería común
  `tests/fixtures/motor/explorar-sin-repetir.json`.
- El orden, igual en la TV: Temporada (una por turno entre las de fechas que tocan: Navidad en Springfield con su portada
  `SeasonCover`, Las 100 de Navidad y la que se arma sola con Temporadas de TMDB), Para hoy (dos recetas de ánimo por turno),
  Descubre (dos famosas por turno), el momento y Colecciones (el único lugar con avance). «Ver todas las listas» salió del
  iPhone (Fer, 14 dic 2026) y de la TV (15 dic 2026, «Quítalo también»). Desde el 15 dic 2026 (EX-1, EX-2) la Temporada lleva
  su rótulo «Temporada» y «Para hoy» se llama «Según tu ánimo» en el iPhone.
- Cada lista entra con `ListEntry`: porqué, qué es con la flecha de «Ver todo» (el encabezado abre la lista), fuente con cuántas tiene (si no cabe, la cuenta baja a su renglón) y ~6 sin ver (EX-5, 15 dic 2026).

## Una sola manera de armar una fila (3 dic 2026)

Fernando eligió EC-A, NM-A, DT-A, TM-A y FR-A («vamos con tus recomendaciones»). Una fila nueva no se diseña: se llena.

- **Un solo encabezado** en Inicio y Explorar: el capítulo («Lo que se ve hoy», «Descubre», «Plataformas»…) se escribe como
  cualquier fila (`DSChapterHead` con la receta `section`), sin mayúsculas chicas ni línea hasta la orilla.
- **El nombre una vez**: si va sobre el arte, abajo va un dato («T2 E6 · Episodio nuevo»), no el nombre otra vez.
- **Con el dedo no hay «enfocada»** (Fernando, 3 dic 2026, deshace AR-1 y DT-A): ninguna tarjeta lleva aro blanco ni cambia al
  deslizar, y ninguna dice «termina a las…». Bajo «Seguir viendo», un renglón: «T2 E5 · quedan 20 min».
- **Tres tamaños de tarjeta**: póster (`DS.Poster.railWidth`), paisaje (`stillWidth`) y destacado (`featuredWidth`).
- **Una franja oscura se desvanece** arriba y abajo (`.verticalFade`); no parte la página.
- **«Llega pronto» va en pósters**, con la campana en la esquina y «12 dic · en 9 días» abajo.

Lo vigilan `DesignRulesTests+OnArt` (`testTheNameIsSaidOnce`, `testCardsHaveNoFocusRingNorEndTime`, `testComingSoonIsPosters`,
`testCardsComeInThreeSizes`, `testDarkBandsFadeIntoThePage`)
y `testSelectorsShareOneSize`. La TV: en `docs/producto/paridad-registro.md`.

## La vibración es de tu toque

**Una vibración nunca sale de lo que llega al abrir la pantalla** (5 dic 2026, Fernando: abrir una serie ya guardada vibraba «como
si la estuvieras guardando»). Lo guardado, lo visto, los favoritos y lo marcado en una lista cargan después de abrir y cambian de
valor; si la vibración mira ese valor, suena sola. Por eso `dsFeedback` se dispara con un contador que sube en el toque de la
persona (`saveBuzz` en el botón de estado, `taps` en `DSRow`, `marked` en el episodio), jamás con el estado. La palomita de «Visto»
no vibra por sí misma. (Reemplaza la espera de 0,8 s tras cargar, que fallaba si el dato llegaba después.) Lo vigila
`DesignRulesTests.testHapticsFireOnTapsNotOnLoadedState`; la campana y el mosaico de estado, `testTurningOffTheBellChangesItsRow` y
`testStatusTileSaysWhereItIs`.

- **El logo dice el nombre que se lee, también cuando el nombre llegó traducido** (7 dic 2026): el logo de metahub está en
  inglés; junto a un nombre que ya vino en tu idioma (TMDB, el Top 10 de tu país, la saga) solo va si su nombre en inglés
  es el mismo; si no, va su logo de TMDB en tu idioma (o uno sin texto), y si tampoco hay, el nombre en letra
  (`Artwork.logoURL(metaID:says:shown:local:)`, `Tmdb.localLogo`; `TranslatedTitleLogoTests`).
- **Un logo redondo no toca su aro** (15 dic 2026, Fer: «el símbolo de Disney Plus… choca con el aro»): el que trae su dibujo
  pegado a la orilla lleva aire dentro del círculo, sobre su papel (Prime) o sobre su mismo fondo difuminado (Disney+)
  (`DS.PlatformFan.roundInset` y `roundScale`; `testSelectorsShareOneSize`).

## Lo que bajas o guardas nunca queda a medias (10 dic 2026)

Un juego, un video o un archivo bajado se pone en su lugar de un solo golpe: si ya había uno, se reemplaza
(`replaceItemAt`, `JuegoBajada.ponerEnSuLugar`), nunca «borrar el de antes y luego mover el nuevo». Si iOS cerraba la app
entre los dos pasos, el juego se quedaba sin su archivo. Lo cuida `DesignRulesTests.testAFileIsReplacedWithoutAGap`.

### Pantalla bloqueada y estrenos · 16 dic 2026

- En las actividades de TV y descargas, identificar primero la actividad, destacar el título y reservar el turquesa para la luna y el avance activo. La pausa conserva el tiempo, el directo oculta la barra y la descarga terminada omite el porcentaje.
- En un aviso de contenido, título de la obra primero, episodio cuando existe y estado o acción en el cuerpo. Conservar las acciones nativas y la entrega silenciosa donde corresponda.
- En Inicio, una serie puede ocupar dos posiciones, la última emisión a la izquierda de Hoy y la siguiente a la derecha. Respetar el desplazamiento manual.
- Con dos actividades, TV usa una pantalla y Descargas una flecha dentro del avance. En bloqueo, las teclas tienen 36 pt visibles y 44 pt táctiles. El póster de TV mide 68 × 102 pt y comparte borde inferior con las teclas.
- El enlace explícito gana al volver desde segundo plano. Solo la tarea continua de iOS carece de enlace y tiene un regreso diferido. Cancelarlo al pedir otra ruta y mientras se ve el control remoto. No cerrar la hoja si ya se estaba en Descargas.
- Una sola posición gobierna «Hoy» y las flechas de la fila, también con el ratón. Al entrar queda a la vista el último episodio emitido y el siguiente.
- Desde la actividad de TV el control completo abre a la altura final de la pantalla. Una medición anterior no debe cambiarlo al modo corto. La vista compacta sigue disponible al arrastrar.
- En segundo plano, para una sola descarga de vídeo por rangos, tras tres ventanas lentas consecutivas con una caída de más de ocho veces respecto a la app visible, pasar a la sesión de iOS si quedan más de dos tramos. Conservar los avances parciales al formar rangos. Evitar reintentos simultáneos por falta de mediciones.

En «Elegir versión», dentro y fuera del reproductor, se distinguen las pistas comprobadas de los idiomas anunciados. «Dual» por sí solo no identifica el segundo idioma. El nombre y la bandera de una pista adicional solo aparecen con evidencia explícita. VoiceOver enumera los idiomas por nombre. Lo comprueba `VersionRowsTests.testOnlyExplicitExtraTracksAreListedOnce`.

En el Duo cerrado, Inicio usa el símbolo de Orbital para conservar una sola fila con la hora, Control y Ajustes, también con una actividad en curso. El iPhone cerrado conserva su orientación vertical en Inicio. En el Duo abierto y acostado, Control sigue arriba aunque también esté accesible desde la tarjeta de reproducción. Lo comprueban las pruebas de posturas de `DuoHomeBarUITests`.

En la tarjeta de reproducción y en el control lateral del Duo abierto y acostado, un título largo se desliza en su propio espacio. El póster y las acciones conservan su sitio. Con Reducir movimiento se usa una línea con puntos suspensivos y VoiceOver recibe el título completo. Lo comprueban `testTVTitleScrollsWithinItsOwnSpace` y `testLongTitleKeepsTheDockActionsInPlace`.
