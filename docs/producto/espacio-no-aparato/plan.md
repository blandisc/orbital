# Espacio, no aparato — plan (1 dic 2026)

Que Orbital en iOS se acomode al espacio que de verdad tiene, no al aparato que es. Solo plan: no cambia código.
Punto de partida: el commit 49fe6ac8 (FoldHalves en Inicio, Ajustes, Aprende, la guía y Descargas; la foto y los ajustes
arriba a la derecha con `visibilityPriority(.high)`; nada que se toque en el pliegue). Juegos (`Screens/Games/`) queda fuera.

## Qué dice Apple

- La guía de diseño del Duo no numera sus puntos. Lo que Fer llama «punto 5» es la frase de «Device poses»: no reinventar la
  app al cambiar de tamaño; dejar que el acomodo crezca con el espacio disponible. También pide size classes en vez de
  orientación o aparato, márgenes y áreas seguras en vez de anchos fijos, cambios suaves al plegar y los componentes
  del sistema, que ya se adaptan solos.
- Herramientas (iOS 27; ninguna existe en iOS 26):
  - **Size classes** (`horizontalSizeClass` / `verticalSizeClass`): la señal gruesa (compacta o regular).
  - **`GeometryProxy.reservedRegions(kind:)`** (`ReservedRegion`): dónde están el pliegue y las cámaras, en coordenadas de la
    vista. El pliegue solo cuenta como «activo» medio abierto. Esto sustituye las medidas a mano (x≈455–495, `foldWidth = 40`).
  - **`ArrangementView`** (estilos `.split` y `.overlay`): reparte una vista principal y una secundaria según size class,
    orientación y regiones reservadas. No se mete dentro de un `List`, un `ScrollView` ni un split de navegación.
  - **`presentationPlacement(_:)`**: dónde sale una hoja (p. ej., a la orilla de la derecha). Sustituye `DuoSideSheet` y `duoHalfPanel`.
  - **`toolbarVerticalBehavior(_:)`**: apaga la barra vertical de una hoja (en la pantalla de afuera sale vertical).
  - **`ToolbarItemPlacement.topBarPinnedTrailing`**: fija «Listo» y lo principal arriba de la barra vertical.
  - **`visibilityPriority(_:)`** y **`axisBehavior(_:)`** en elementos de barra: qué se va al menú «…» primero y qué sale
    en la barra vertical (sin ícono no sale).
  - `onHingeChange` (iOS 27.1) ya se usa en `Platform/DuoHinge.swift`. Ninguna de las dos páginas lo menciona; se conserva.
- No se encontraron en el índice de cupertino (no tiene las páginas del Duo). Se leyeron las versiones JSON de developer.apple.com
  (la HIG y «Preparing your app for iPhone Duo»). Antes de cada fase, confirmar la firma exacta en el SDK de Xcode 27.

### Y en iOS 26

La app pide iOS 26. El Duo sale con iOS 27, así que **en iOS 26 no hay pliegue**: no hay ninguna región reservada que leer.
Regla del plan: todo lo de iOS 27 entra por una sola puerta en `Platform/` (`#if compiler(>=6.4)` + `if #available(iOS 27, *)`,
como ya hace `DuoHinge.swift`). En iOS 26, y en el Xcode 26.3 de la CI, esa puerta devuelve «sin pliegue» y el acomodo sale
solo del ancho y el alto medidos. Lo que en iOS 26 se ve hoy (iPhone, iPad, Mac) no cambia. Ver la decisión EN1.

## Inventario: quién decide por aparato o por postura

Señales base (todas en `Platform/`, como pide `PlatformBoundaryTests`):

| Señal | Archivo | Qué decide hoy | Tipo |
|---|---|---|---|
| `ThisDevice.isMac / isPhone / isPad / platform` | `Platform/DeviceInfo.swift` | Mac/iPhone/iPad por idioma de interfaz | aparato |
| `WindowMetrics.duoInner` | `Platform/WindowMetrics.swift` | lado corto ≥ 600 **y** idioma `.phone` | aparato + tamaño |
| `WindowMetrics.duoBook` | idem | `duoInner` y más ancho que alto | postura |
| `WindowMetrics.duoOuter` | `Platform/DuoHinge.swift` | lado corto ≥ 440 y largo ≤ 700 | huella de aparato |
| `WindowMetrics.shortPhone` | `WindowMetrics.swift` | iPhone de pie con proporción > 0,6 (Duo cerrado) | aparato + proporción |
| `WindowMetrics.foldWidth = 40`, `duoHalf`, `duoFoldTop` | idem | pliegue «siempre al centro», medido a mano | coordenada fija |
| `WindowMetrics.sideBars` | idem | margen del costado ≥ 70 de pie (barras al costado) | espacio ✔ |
| `WindowMetrics.halfOpen` + `tracksDuoHalfOpen` | `DuoHinge.swift` | bisagra medio abierta (`onHingeChange`) | postura ✔ (API) |
| `WindowMetrics.roomy` | `WindowMetrics.swift` | Mac **o** columna ≥ 900 | mezcla |
| `WindowMetrics.column`, `large` | idem | columna medida, lado corto ≥ 600 | espacio ✔ |
| `TopRow.tabsInLogoRow` | `Platform/TopRow.swift` | Mac **o** (iPad y ventana ≥ `wideFrom`) | aparato + ancho |
| `DS.Fold.splits` (+ `half`, `seam`, `cardHalf`, `cardWidth`, `columns`, `grid`, `textInsets`, `gap`) | `Design/Tokens+Imagery.swift`, `Tokens+Screens.swift` | `duoBook` y columna > 1,5 mitades | postura |
| `FoldHalves`, `clearsFold`, `startsAfterFold`, `duoHalfPanel` | `Platform/DuoHinge.swift` | parte en dos / recorre / baja según `duoInner`/`duoBook` y `duoFoldTop` | postura + coordenada |
| `DS.PlayerPanel.duoTableCenter` | `Design/Tokens+Player.swift` | centro de la mitad de arriba con `foldWidth` | coordenada fija |

Por pantalla:

- **Raíz** (`RootView`): `duoBook` (5) decide control y ficha en la mitad derecha (`duoHalfPanel`, DX1/DU4-A); `isMac` (2) y
  `horizontalSizeClass` deciden inspector o hoja; `tabsInLogoRow` la barra.
- **Inicio** (`HomeView`, `+BarHeader`, `HomeHeader`, `HomeBoard`, `HomeMark`, `HomeChannels`, `HomeTopTen`, `HomeHeroSlide`,
  `HomeTimeline`): `headerInBar = shortPhone || duoInner` (encabezado en el renglón de la hora); `kindOnHero = headerInBar || isPhone`
  (filtro sobre la portada); `duoStandHome` + `duoStandAspect` (portada que termina antes del pliegue, con `duoFoldTop`);
  `roomy` (9) para el ancho de tiras; `DS.Fold.*` para dos tarjetas por mitad; `HomeMark` con `isMac`.
- **Ficha** (`TitleView`, `+WideTab`, `+Detalles`): `duoStand` (arte arriba del pliegue con `duoFoldTop`), `duoBand`
  (dos columnas acostado con `duoHalf`), `shortPhone` (portada baja), `isMac` (3), `horizontalSizeClass`.
- **Decide por mí** (`DecideView`, `DecideDoor`): `duoInner`/`duoBook`/`duoFoldTop`/`foldWidth` para DX3; `FoldHalves`; `DS.Fold.half`.
- **Explorar / Buscar** (`BrowseView`, `ParaTiView`, `ParaTiB`, `Mosaic`): `tabsInLogoRow` (11), `duoInner`, `roomy`,
  `DS.Fold.columns`/`cardHalf`, `horizontalSizeClass` (13 en `Mosaic` + `ParaTiB`) — aquí ya se decide en parte por espacio.
- **Control de la TV** (`RemoteSheet`, `+Panel`): `startsAfterFold` (lo que se toca abajo del pliegue de pie), `duoBook` panel.
- **Reproductor** (`PlayerScreen`, `+CicloDeVida`, `+Gestos`, `PlayerControls`): `duoInner` + `halfOpen` (cine de mesa DU5-A,
  `duoTableCenter`), `sideBars`, `isMac`, `horizontalSizeClass`, `large` (controles grandes).
- **Ajustes** (`SettingsView`, `+Mac`): `isMac` (4), `shortPhone`, `FoldHalves`, `tabsInLogoRow`.
- **Aprende, guía, bienvenida** (`LessonView`, `Design/Guide`, `OnboardingWelcome`, `OnboardingTrakt`): `FoldHalves`, `DS.Fold.splits`,
  `shortPhone`, `horizontalSizeClass`, `platform` (textos).
- **Descargas** (`DownloadsView`): `isMac` (4), `platform`, `large` (2), `roomy`.
- **Hojas** (`AppSheet`, `NavigationTitle`, `Feedback`, `RatingReminderHost`): `DS.Fold.splits/half` (hoja a la mitad derecha),
  `isPhone` en el título, `sideBars`, `roomy`.
- **Listas y Biblioteca** (`ListsView`, `SavedListsContent`, `LibraryHome`, `MiMediaView`, `ListControls`, `SavedTabs`, `Rail`,
  `AdvancedFilterResults`, `WatchingView`, `YearView`, `RepisaView`, `WeekStrip`): casi todo por `column` (espacio ✔) y `DS.Fold.grid/columns/seam`.
- **Solo Mac a propósito** (no se tocan: es puntero y ventana, no espacio): `MacPosterHover`, `MacTabStrip`, `MacTabDeck`, `Filters`,
  `Art`, `Projection`, `PlayerScreen+Gestos`, `ThisDevice.ambientMotion`. Los textos por aparato (`platform` en
  `AppComposition`, `DebridRequests`, `DebridSharedSection`, `OnboardingTrakt`, `DeviceWordsOnMac`) tampoco: dicen «Mac»/«iPhone», no acomodan.
- **OrbitalCore**: sin decisiones de acomodo (`AwardsData` solo nombra aparatos). Ahí viven las pruebas.

Lo sano que ya existe: `column`, `large`, `sideBars`, `halfOpen` y `horizontalSizeClass` ya son «espacio». El problema son las
banderas que mezclan el idioma `.phone` con medidas (`duoInner`, `shortPhone`, `duoOuter`), `isMac`/`isPad` usados para acomodar
(`roomy`, `tabsInLogoRow`, `kindOnHero`) y el pliegue a mano (`foldWidth`, `duoHalf`, `duoFoldTop`, `duoTableCenter`).

## La idea

Una sola descripción del espacio en `Platform/`, **`Room`** (nombre provisional):

- `size` y `column` (como hoy);
- `width` y `height` en clases propias: angosto / medio / ancho, y bajo / alto (umbrales con nombre en tokens, no aparatos);
- `fold: CGRect?` — de `reservedRegions(kind: .fold)` en iOS 27; `nil` en iOS 26, en la Mac y en todo aparato sin pliegue;
- `halves`: si hay pliegue, las dos mitades como rectángulos (izquierda/derecha o arriba/abajo), de la medida real.

Todo lo de pantalla pregunta a `Room`: «¿hay pliegue y dónde?», «¿cuánto ancho tengo?», no «¿soy un Duo?». `ThisDevice` se queda
solo para puntero, textos y lo que de verdad es de la Mac.

## Fases (de menor a mayor riesgo)

### Fase 0 — Red de seguridad (sin cambio visible)
- **Qué cambia para ti:** nada. Se guarda cómo se ve hoy cada postura para comparar después.
- **Archivos:** pruebas nuevas en `OrbitalCore/Tests` (`DesignRulesTests+Room`: lista de banderas permitidas y conteo que solo
  puede bajar); `DuoOpenUITests`/`DuoHomeBarUITests` con capturas de referencia en C, A, P y M; iPhone 17 Pro, iPad, Mac.
- **Prueba:** `swift test` en `ios/OrbitalCore`; las UITests del Duo en el simulador en C/A/P/M; 17 Pro iOS 27.
- **ios-interfaz.md:** se agrega en «El acomodo lo decide el ancho» (línea ~1161) una frase: las banderas de aparato que quedan
  están en una lista con fecha de salida.

### Fase 1 — `Room` en `Platform/`, con el pliegue medido por el sistema
- **Qué cambia:** nada a la vista. Por dentro, el pliegue sale de `reservedRegions` en iOS 27 y deja de suponerse al centro
  con 40 pt. Si un Duo futuro pone el pliegue en otro lado o de otro ancho, la app ya lo sigue.
- **Archivos:** `Platform/WindowMetrics.swift` (`foldWidth`, `duoHalf`, `duoFoldTop` pasan a leer `Room.fold`; se quedan como
  alias para no tocar pantallas aún), `Platform/DuoHinge.swift`, nuevo `Platform/Room.swift`. En iOS 26 / Xcode 26.3:
  `fold = nil` → mismas medidas de hoy por la puerta vieja **solo si** EN1 = A; ver decisión.
- **Prueba:** `swift test` (lógica pura de mitades con rectángulos de prueba: centro, descentrado, sin pliegue); simulador Duo C/A/P/M
  comparando con las capturas de la Fase 0 (pixel a pixel en las zonas de toque); build con Xcode 26.3 (la CI).
- **ios-interfaz.md:** la regla del pliegue (línea ~139) cambia «≈ 40 pt en medio; `foldWidth`» por «donde el sistema dice que está
  (`Room.fold`)».

### Fase 2 — Las banderas de tamaño dejan de preguntar el aparato
- **Qué cambia:** casi nada en iPhone/Duo. Un iPad en ventana chica (Stage Manager, Slide Over) o con tamaño de Duo cerrado
  recibe el mismo acomodo que el Duo cerrado (encabezado en el renglón de la hora, portada baja); la Mac ancha o el iPad ancho
  comparten `roomy` por ancho y no por ser Mac.
- **Archivos:** `WindowMetrics.shortPhone` → `Room.height == .bajo && width == .medio` (sin `.phone`); `duoOuter` → mismo criterio;
  `duoInner` → `Room.fold != nil || (lado corto ≥ 600 y no hay barra lateral de iPad)`; `roomy` sin `ProcessInfo.onMac`;
  `TopRow.tabsInLogoRow` sin `isPad`/`isMac` donde sea acomodo (la Mac se queda por puntero si EN2 = B);
  `HomeView+BarHeader.swift` (`headerInBar`, `kindOnHero` sin `isPhone`), `NavigationTitle.swift` (`isPhone`).
- **Prueba:** `swift test` + `DesignRulesTests+ByWidth` ampliada (ningún `isPhone`/`isPad` en acomodo); Duo C/A/P/M; 17 Pro iOS 27;
  iPad en Split View 1/3, 1/2 y completo; Mac a 560, 900 y pantalla completa.
- **ios-interfaz.md:** línea ~128–130 («En la pantalla de afuera del Duo, Inicio va en el renglón de la hora») pasa a «En una
  ventana baja y media…»; línea ~1161 suma `shortPhone`, `headerInBar` y `kindOnHero` a lo cuidado por `ByWidth`.

### Fase 3 — Hojas y barras con lo del sistema (iOS 27) · hecha el 1 dic 2026
- **Hecho:** a medio abrir la hoja la pone el sistema a la derecha (`sheetAside` en `Platform/SystemPlacement.swift`); «Listo» en
  `.confirm` (`topBarPinnedTrailing`). Las barras abajo ya estaban (`duoBars`). Juegos ya no aparta el pliegue abierto del todo.
  Pendiente: `visibilityPriority`/`axisBehavior` (ninguna barra de la app se llena hoy) y probar en la Mac.
- **Qué cambia:** las hojas en el Duo abierto salen a la derecha porque el sistema las pone ahí, con su barra; «Listo» queda fijo
  arriba en la barra vertical; lo que no cabe se va al «…» en el orden que elegimos y no al azar.
- **Archivos:** `Screens/AppSheet.swift` (`DuoSideSheet` → `presentationPlacement`), `RemoteSheet+Panel.swift`, `Design/TitlePanel.swift`
  y `RootView` (`duoHalfPanel` → `presentationPlacement` donde se pueda usar a la vez la izquierda; si el sistema sigue oscureciendo la
  izquierda —medido el 30 nov—, `duoHalfPanel` se queda leyendo `Room.halves`), `toolbarVerticalBehavior` en hojas de una acción,
  `topBarPinnedTrailing` para «Listo»/«Guardar», `visibilityPriority` + `axisBehavior` en todas las barras (todo elemento con
  ícono y título). En iOS 26 los modificadores no existen: van detrás de una envoltura en `Platform/` que no hace nada.
- **Prueba:** Duo C (barra vertical) y A/P (hoja a la derecha) tocando cada hoja; 17 Pro iOS 27; iPad; Mac; build Xcode 26.3.
- **ios-interfaz.md:** línea ~157 (`appSheet`, `DuoSideSheet`) y ~1700 (aire de la hoja en el panel); regla nueva solo si
  mejora una existente: «todo botón de barra tiene ícono y título» ya vive en la regla de barras → se le agrega la barra vertical.

### Fase 4–6 · avance del 1 dic 2026
- El aire del pliegue lo da el sistema (`ReservedRegion.margins` → `WindowMetrics.foldAir` → `DS.Fold.air`); la medida nuestra queda
  solo de respaldo. Bienvenida, guía y lección se reparten con `ArrangementView` `.split` cuando iOS da el pliegue (`FoldHalves(system:)`);
  en el simulador no lo da, así que eso está **hecho sin comprobar** en un Duo real. «Actualizar» de Para ti se va primero al «…»
  (`dropsFirst`). El reproductor ya no pregunta si es iPad (crece por ventana grande) y a medio abrir usa `foldAcross`.
- Queda a propósito: el panel derecho del Duo acostado (control y ficha) y el alto de Decide, que son de espacio y no de pliegue.

### Fase 4 — `FoldHalves` y `DS.Fold` sobre `ArrangementView` / mitades reales
- **Qué cambia:** al abrir o girar el Duo, Inicio, Ajustes, Aprende, guía, bienvenida y Descargas se reparten igual, pero con
  la animación del sistema y sin brincos; en el iPad muy ancho las mismas pantallas pueden partirse en dos si EN3 = B.
- **Archivos:** `Platform/DuoHinge.swift` (`FoldHalves` usa `ArrangementView` `.split` cuando no va dentro de un `ScrollView`; si va
  dentro, sigue con `Room.halves`), `Design/Tokens+Imagery.swift` y `Tokens+Screens.swift` (`DS.Fold.splits` = «hay dos mitades»,
  no `duoBook`), `clearsFold`/`DS.Fold.textInsets`, `LessonView`, `Design/Guide`, `OnboardingWelcome`, `SettingsView+Mac`,
  `TitleView+Detalles`, `DecideView`, `LibraryHome`, `HomeBoard`.
- **Prueba:** `DesignRulesTests` («una pantalla que se parte usa `FoldHalves`»); Duo A/P/M con UITests que miden que nada tocable
  cruza `Room.fold`; 17 Pro; iPad; Mac.
- **ios-interfaz.md:** línea ~1698 («usa la pieza común `FoldHalves`») se mantiene, cambia su porqué; líneas ~161–167 (tarjetas por
  mitad) pasan de «solo en el Duo» a «donde haya dos mitades».

### Fase 5 — Pantallas de postura: ficha, Inicio de pie, Decide, control y reproductor
- **Qué cambia:** el arte arriba y lo que se toca abajo (ficha, Inicio, Decide, control) y el «cine de mesa» se acomodan a la
  mitad real; con la pantalla medio abierta en cualquier ángulo (M) el video y los botones no se pisan.
- **Archivos:** `TitleView`, `TitleView+WideTab` (`duoStand`, `duoBand`), `HomeView+BarHeader` (`duoStandHome/Aspect/RailTop`),
  `DecideView` (DX3), `RemoteSheet+Panel` / `startsAfterFold` (deja de medir en `.global` y lee la mitad de abajo), `PlayerScreen+CicloDeVida`
  y `Tokens+Player` (`duoTableCenter` desde `Room.halves`). Es lo más delicado: posturas con medidas finas y revisiones de 30 nov.
- **Prueba:** Duo C/A/P/M tocando ficha, Inicio, Decide, control y reproductor (con `-demo-mute`); `-demo-duo-half`; 17 Pro iOS 27; iPad; Mac.
- **ios-interfaz.md:** líneas ~144–152 y ~1697 pasan de «En el Duo de pie…» a «Con dos mitades arriba/abajo…».

### Fase 6 — Limpieza
- **Qué cambia:** nada a la vista.
- **Archivos:** borrar `duoInner`, `duoBook`, `duoOuter`, `shortPhone`, `foldWidth`, `duoHalf`, `duoFoldTop` (o dejarlos solo para Juegos
  hasta que Juegos haga su propia pasada; Juegos no se toca en este plan); la lista de la Fase 0 queda en cero.
- **Prueba:** `swift test`; la batería entera de la CI; Duo C/A/P/M.
- **ios-interfaz.md:** la regla «El acomodo lo decide el ancho, no el aparato» (~1161) pasa a «El acomodo lo decide el espacio
  (ancho, alto y pliegue), no el aparato», con la prueba que la cuida.

## Corrección del 1 dic 2026 y estado

Fernando: «no metas el espacio del pliegue». La guía de Apple coincide: abierto del todo, el pliegue no es región reservada
activa; solo a medio abrir. El plan cambia:

- **Hecho (fases 0, 1 y 2):** `WindowMetrics.fold` viene del sistema y es **solo el pliegue activo** (sin `.includeInactive`);
  `foldActive`, `foldAcross`, `foldSideways` deciden el aire. Abierto del todo no hay mitades ni huecos: Inicio, ficha, Decide,
  el control y las cuadrículas se ven como en un iPad; la portada del Duo de pie usa la proporción del iPad. `phoneLayout`
  (lado corto < 600 o Duo) reemplaza a «es iPhone» en el título, el filtro de Inicio, la cápsula de arriba, el reproductor y la
  barra del iPad; `roomy` y `shortPhone` ya no preguntan el aparato. Banderas fuera de Platform/: 40 → 32 renglones.
  Comprobado en el simulador del Duo (cerrado, abierto acostado y de pie, medio abierto) y en el 17 Pro con iOS 27.
- **Fases 4 y 5 cambian de sentido:** ya no se pasan las mitades a `ArrangementView`; se quitan los huecos que quedan, y las
  mitades solo viven a medio abrir. Lo que queda: Juegos (fuera de este trabajo) y la revisión en iPad y Mac.
- **Fase 3 (hojas y barras del sistema)** sigue pendiente.

## Decisiones para Fer

**Decidido el 1 dic 2026: EN1-A, EN2-B, EN3-A.** iOS 26 se queda como hoy (el mínimo sigue en 26); la Mac conserva sus pestañas junto al logo (excepción por puntero, no por tamaño); el iPad ancho no se parte por ahora (la partición solo donde hay pliegue). Las fases usan estas respuestas: en la Fase 1 la puerta de iOS 26 devuelve «sin pliegue»; en la Fase 2 `tabsInLogoRow` conserva la Mac; en la Fase 4 `DS.Fold.splits` solo con `Room.fold`.

Canvas: https://claude.ai/artifact/CuX2nEE5Qwt86CCsn3p9wN (EN1–EN3). Resumen:
- **EN1** — qué pasa en iOS 26: A) se queda igual que hoy (recomendado) · B) subir el mínimo a iOS 27.
- **EN2** — la Mac: A) se acomoda como un iPad del mismo ancho · B) conserva su barra de pestañas propia (recomendado).
- **EN3** — iPad muy ancho: A) no se parte · B) se parte en dos como el Duo abierto (recomendado: A, por ahora).

## En la TV
Nada: es solo iOS. La TV ya decide por el tamaño de su ventana.
