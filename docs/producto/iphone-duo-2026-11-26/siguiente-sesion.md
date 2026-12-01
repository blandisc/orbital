# iPhone Duo: traspaso a una sesión nueva (30 nov 2026)

Fernando pidió (30 nov 2026): «dejes todo listo para que una sesión nueva, fresca, empiece a trabajar en iPhone Duo».
Esta nota es todo lo que la sesión nueva necesita para empezar sin buscar.

## Lo primero

1. Lee `CLAUDE.md`, `docs/ios-entrega.md`, `docs/ios-interfaz.md` (busca «Duo») y `docs/producto/paridad-registro.md`
   (renglón del 26 nov: el Duo).
2. Lee la propuesta y las decisiones: `docs/producto/iphone-duo-2026-11-26/propuesta.html` (Canvas
   https://claude.ai/artifact/5mLzFLSgbPYryL3zyFqmqy).
3. Simulador: **«Orbital QA Duo» (iOS 27.2), `BE0421AA-CB71-48D3-9AF5-B2503DA0A086`**. Fernando **ya dio el permiso**
   del panel del simulador (30 nov 2026). Con la herramienta del simulador de Claude:
   - `attach` primero, antes de compilar;
   - `posture` y `set_posture` (`closed`, `half_open` con ángulo, `open`) mueven la bisagra;
   - `rotate` lo gira.
   Al terminar: `xcrun simctl shutdown BE0421AA-…` (solo ese, nunca `shutdown all`).

## Compilar y abrir

```bash
cd ios/App && xcodebuild build -project Orbital.xcodeproj -scheme Orbital -destination "id=BE0421AA-CB71-48D3-9AF5-B2503DA0A086" -derivedDataPath /tmp/dd-orbital -quiet
```

- Antes de compilar: `pgrep -x xcodebuild` (máximo 2 a la vez en la Mac).
- La app queda en `/tmp/dd-orbital/Build/Products/Debug-iphonesimulator/Orbital.app`. Se instala con `launch` de la herramienta.
- Para abrirla con la biblioteca de demostración:

```bash
xcrun simctl launch --terminate-running-process BE0421AA-CB71-48D3-9AF5-B2503DA0A086 mx.iracheta.orbital -demo -demo-no-idle -demo-mute
```

Banderas útiles:
- `-demo-tab N` y `-demo-games`.
- `-demo-duo-half` finge la bisagra a medio abrir.
- `-demo-duo-bars-side` pone las barras al costado, para comparar con LD1-B.

Capturas: `xcrun simctl io <udid> screenshot --display=1 <archivo>` (el Duo tiene dos pantallas).

## Dónde quedó

- **Cerrado (pantalla de afuera, 466 × 678): terminado.**
  - Decisiones aplicadas: LD1-B, DK-B, LD2-B, HB1-B y TD1.
  - Pasada final de 67 pantallas (claro y oscuro, sin internet, sin TV, vacíos, Juegos): sin defectos.
  - Detalle en la memoria del proyecto (`iphone-duo`) y en `revision-cerrado/`.
- **Cerrado y acostado:** la app pide girar el reproductor, pero el simulador no gira la pantalla de afuera. Es del
  simulador, no de la app (bitácora: `simctl spawn <udid> log stream --predicate 'process == "Orbital" AND eventMessage CONTAINS[c] "orientation"'`).
- **Abierto (951 × 669, acostado): nunca se había medido.** Lo único hecho fue una captura de Inicio el 30 nov
  (`capturas/abierto-inicio-2026-11-30.jpg`). Primeras observaciones, sin comprobar con toques:
  - Inicio sale como el iPad: logo arriba a la izquierda, control y foto a la derecha, barra de pestañas flotante abajo
    al centro.
  - La portada es muy alta. «Seguir viendo» apenas se asoma y la barra de pestañas tapa el principio de esa fila.
  - El pliegue (≈ 40 pt en medio, x ≈ 455–495) cae sobre la portada. El texto («Duna», «Ver») va a la izquierda y no lo
    cruza, pero hay que revisar cada pantalla.
- **Medio abierto y abierto de pie: sin medir.**
- **Reproductor de orilla a orilla en el Duo** (`stageEdges` en `PlayerScreen*`, prueba `DesignRulesTests+SideBars`):
  - Hecho y comprobado el 27 nov, pero **sin subir**: vive en archivos `PlayerScreen*.swift` que otra sesión estaba
    editando.
  - Esos cambios siguen sin commit en la copia de trabajo de `main`, junto con
    `ios/OrbitalCore/Tests/OrbitalCoreTests/DesignRulesTests+SideBars.swift` (sin seguimiento).
  - Antes de subirlos, pregúntale a Fernando y revisa que nadie más los esté tocando. `FileBudgetTests` pide
    `PlayerScreen.swift` en 600 renglones o menos.

## Avance del 30 nov (segunda sesión)

- Medido abierto, de pie y a medio abrir, pantalla por pantalla: `medidas-abierto.md` y `capturas/`.
- Hechos: DU2-B, DU4-A y DU6-A (comprobados con toques: `DuoOpenUITests`), y DU5-A del reproductor (con captura).
- Siguen, en este orden: DU5-A «control de mesa» (partir antes `RemoteSheet.swift`, que está en su tope), Inicio acostado
  con la portada más baja, «Continuar» de pie en el pliegue y el título de Juegos que no alinea. Detalle al final de
  `medidas-abierto.md`.
- El id de la pantalla de adentro para las capturas cambia al reiniciar el simulador: `simctl io <udid> enumerate`.

## Avance del 30 nov (tercera sesión): IA1-A y la pasada a fondo

- **IA1-A hecho** (Canvas `inicio-abierto-propuestas.html`): Inicio acostado ya no es tablero; portada a lo ancho con el
  texto y «Ver» a la izquierda, puntos al centro, «Seguir viendo» en pares y «Decide por mí» en su renglón (izquierda).
- **`DS.Fold`** (`Tokens+Imagery.swift`): toda cuadrícula a lo ancho se parte en el pliegue. Aplicado en Buscar (mosaicos
  de la búsqueda avanzada 3 y 3, «Lo más popular hoy»), Biblioteca (Descargas y Mi media, una por pantalla), tus listas,
  canales, resultados del filtro, Mi media y `DSPosterGrid`. Lo cuida `DesignRulesTests+Fold`.
- Comprobado con toques (`DuoOpenUITests`, acostado y de pie) y con capturas: Inicio (claro y oscuro), la ficha de serie y
  de película, Explorar, Biblioteca, Buscar, Juegos (cerrado y abierto), Inicio y Buscar de pie.
- **Abierto todavía:**
  - Juegos: su sesión rehace la pestaña (`GamesHome.swift`); al terminar, que use `DS.Fold` en «Tus consolas» y en la
    cuadrícula de cada consola (hoy la columna de en medio cae en el pliegue) y quite `/Games/` de la lista de
    `DesignRulesTests+Fold`.
  - Las filas que se deslizan (Canales, Top 10, «Recientes» de Juegos) dejan una tarjeta en el pliegue en reposo; solo
    «Seguir viendo» va en pares. Si se quiere, que cada fila avance por mitades (propuesta para Fernando).
  - La barra de pestañas del sistema va al centro: «Juegos» cae en el pliegue. Es del sistema.
  - De pie, Buscar deja vacía la mitad de abajo (la pared de «Lo más popular hoy» solo sale con ventana ancha).
  - El reproductor (pausa y subtítulos en el pliegue, «Siguiente episodio» sin aire a la derecha) vive en
    `PlayerScreen*`, que edita la sesión de Subtítulos.

## Lo que falta, en orden (nota original)

1. **Medir abierto, medio abierto y abierto de pie** con capturas reales. Por cada pantalla anota qué cae en el pliegue,
   qué queda tapado por la barra y qué sobra.
   Pantallas: Inicio, Explorar, Biblioteca, Buscar, la ficha de una película y de una serie, el reproductor, el control
   de la TV, Ajustes, las hojas (Versión, Decide por mí) y Juegos.
2. **DU2-B** (decidido): la ficha acostada en una banda angosta a dos columnas. Lo que se hace va a la izquierda del
   pliegue y la sinopsis a la derecha; los episodios se asoman sin desplazar. No es la del iPad tal cual. Al terminar,
   revisa en el registro de paridad si al iPad le aplica.
3. **DU4-A** (decidido): el control de la TV en la mitad derecha con el teléfono abierto. Es el panel del iPad (CT2),
   que hoy sale desde 1,000 pt; se baja el umbral `DS.Remote.panelWindowWidth`. Con las barras abajo (LD1-B) ya hay más
   ancho que el que calculaba la propuesta (≈ 372 contra un mínimo de 360).
4. **DU5-A** (decidido): a medio abrir, sobre la mesa, el reproductor va arriba y el control de la TV abajo («cine de
   mesa» y «control de mesa»). La bisagra ya se lee para los juegos en `ios/App/Sources/Platform/DuoHinge.swift`
   (`tracksDuoHalfOpen`). Reutilízala, no hagas otra.
5. **DU6-A** (decidido): si cierras el teléfono mientras ves algo, sigue en la pantalla de afuera, como al apagar la
   pantalla del iPhone. Hay que comprobar que el reproductor aguante el cambio de pantalla (`set_posture` closed con un
   video sonando, con `-demo-mute`).
6. DU3-A (decidido: todavía no): Biblioteca, Ajustes y Tu nube crecen como en el iPad, sin lista y detalle juntos.
7. Pendientes del cerrado que esperan a Fernando (decisiones visibles, no se tocan sin preguntar):
   - C02, contraste de «Explorar»;
   - C42, estilo de «Conectar»;
   - el filtro «Todo ▾», que no está en el Duo;
   - el título del mazo «Match», que se corta en nombres largos;
   - la escena de la bienvenida, muy chica en pantallas bajas.

## Cómo trabajar (lo que Fernando pidió para el Duo)

- «Muy delicado con la implementación»: un agente hipercrítico (Sonnet) revisa cada implementación y cada pantalla
  antes de darla por buena.
- Las mismas piezas en todos los aparatos: una diferencia del Duo va como opción o token (`WindowMetrics`, `DS.*`),
  nunca como copia de una pantalla.
- Toda decisión visible va en un Canvas con códigos, cómo se vería cada opción y la recomendación (regla 12).
- Antes de decir «listo» se cumple `docs/ios-entrega.md`: medir, tocar, el 17 Pro con iOS 27, el registro y el informe
  en tres estados. Lo que se arregla del Duo no debe romper el 17 Pro: compáralo ahí también.
- Lo que se corrige se vuelve regla con prueba en `docs/ios-interfaz.md` (regla 16).
- Commits en `main`, solo con tus propios archivos. El mensaje en español termina con «En la TV: …».

## Otra cosa que quedó apartada (no es del Duo)

La sesión de pulido general se detuvo el 30 nov para enfocarse en el Duo. Un agente dejó hallazgos sin arreglar en
Decidir, Colecciones y la guía: están en `docs/producto/revision-2026-11-30/pendientes-decidir-colecciones.md`. No son
de esta sesión; Fernando decide cuándo seguir.

## Pasada por posturas (30 nov 2026, tarde)

Arreglado: la ficha de serie con el Duo de pie no armaba episodios ni detalles (hueco bajo la sinopsis); la prueba
`testStandingSplitsAtTheFold` lo vigila. Control de mesa (DU5-A) comprobado a medio abrir: lo que pasa en la TV arriba, los
botones desde el pliegue, sin brincos.

Pendiente (no arreglado):
- Inicio abierto acostado: Fernando no quiere que la mitad derecha se llene sola; propuestas IA1-A…D en
  `inicio-abierto-propuestas.html` (recomendada IA1-A). Esperando su elección.
- La barra de pestañas del sistema queda centrada y «Juegos» cae en el pliegue (abierto acostado).
- Reproductor abierto: pausa y subtítulos en el pliegue; «Siguiente episodio» sin margen a la derecha (cerrado y abierto).
  Es zona de la sesión de subtítulos (cambios sin guardar en `PlayerScreen*`), no se tocó.
- Ficha abierta acostada: hueco en la mitad derecha bajo la sinopsis.
- Juegos cerrado: el título no va en el renglón de la hora como Explorar, Buscar y Biblioteca.
- Dudosos de la pasada: control cerrado se corta abajo (acostado sí desplaza, así que probablemente también); «Mi lista» con
  ícono de rayo en el control.

## Avance del 30 nov (cuarta sesión): barrido y vueltas

- **El barrido:** `barrido.sh <C|A|P|M> [pantallas,separadas] [segundos]` toma una captura por pantalla en la postura en que
  esté el simulador (la de afuera si empieza con C; si no, la de adentro). La postura se pone antes con la herramienta del
  simulador (`set_posture`, `rotate`); con M suma `-demo-duo-half`. Las capturas van a `/tmp/duo-barrido/<postura>/`; las copias
  chicas, a `capturas/barrido/`.
- **Compilar sin el trabajo a medias de otras sesiones:** la copia de `main` no compila mientras otra sesión deja archivos
  sin agregar (`GameDownloads`). Se trabaja en una copia limpia: `git worktree add /tmp/orbital-duo HEAD` con su propia carpeta
  de compilación (`/tmp/dd-orbital-duo`), y se sube a `main` desde ahí solo con archivos que nadie más tenga sin subir.
- **Ocupados por otras sesiones (no tocar):** `PlayerScreen*`, `RemoteWatch*`, `SubtitlePanel` (Subtítulos);
  `GameDetailView.swift`, `GamesCatalog.swift` (descargas de juegos); `docs/ios-interfaz.md` y `paridad-registro.md` tienen
  cambios sin subir: las reglas nuevas esperan a que se suban.
- Lo que sigue está en el tablero, en «Barrido del 30 nov», por importancia.

## Lo que sigue (30 nov 2026, tarde)

Hecho y en main: DX1, DX2, DX3; bienvenida y guía en dos mitades; Decide cabe con el Duo abierto; avisos vacíos, de error y
«Sin internet» en la mitad izquierda.

Falta, por orden:
1. Hojas centradas sobre el pliegue en A: Filtros («Ver N resultados» cae en el pliegue) y Versión («Ver todas las versiones»).
   Las hojas del sistema no se pueden correr a un lado: hay que partir su contenido en dos mitades o abrirlas en la mitad derecha.
2. Juegos: título de la consola en el pliegue, arte genérico en el héroe, la mitad de arriba de la ficha vacía.
3. Ficha de película en A: el dock tapa los nombres del reparto.
4. «Mejor resultado» de Buscar: mancha oscura sin nombre.
5. C/control: el reloj encima de la hoja y una fila cortada abajo.
6. P/Explorar: el texto de la puerta «Decide por mí» en el pliegue.
7. Filtro: cápsula fantasma bajo la barra (A, P, M) y C/filtro sin encabezado.
8. Sin TV: falta el aviso; C/buscar sin «Lo más popular hoy»; M/biblioteca con el selector angosto.
9. Reproductor (A, C, P, M): de la otra sesión; no se toca aquí.
10. Recomprobar el iPhone 17 Pro en iOS 27 y una tercera ronda de dos revisores.
Nota: «No se pudo buscar» con una búsqueda sin sentido sale de la red real en el simulador, no del Duo.

## Pasada completa del 30 nov (noche): 27 pantallas × C, A, P, M

Hecho y en main: «Decide por mí» con carteles grandes y sin espacio muerto (de pie y acostado); pieza común `FoldHalves`;
avisos y calificar en la mitad derecha (`noticeWidth`); Juegos sin arte enseña el control.

Sigue abierto:
1. Acostado (A): las hojas de Filtros y Versión siguen centradas y su botón de abajo cae en el pliegue.
2. Reproductor en las cuatro posturas: archivos de la otra sesión (PlayerScreen*).
3. Sin TV: falta un aviso que diga que no hay TV.
4. Consolidar: Aprende, la guía, la bienvenida y Ajustes de la Mac pasan a `FoldHalves` al tocarlas.
5. El barrido no llega a Listas, Historial ni «Lo que ves» (sus banderas abren Explorar/Biblioteca): hay que tocarlas a mano.

## Avance del 30 nov (cuarta sesión): hojas a la derecha, texto fuera del pliegue y la pasada en las cuatro posturas

Commits en `main`: de9cb8e9, a775ed0c, 1626170b.

- **Acostado:** toda hoja que pasa por `appSheet` (Versión, Filtros, Guardar…) se abre como panel en la mitad derecha, a
  la medida de lo que trae; tocar la mitad izquierda la cierra (`DuoSideCover` en `AppSheet.swift`). Comprobado con
  toques: `DuoOpenUITests.testSheetsOpenInTheRightHalf` y `testFiltersOpenInTheRightHalf`, con `EvenAir`.
- **`EvenAir`** (`ios/App/UITests/EvenAir.swift`): mide en píxeles el aire de una hoja o tarjeta; el de abajo no puede
  pasar del de los lados más 12 pt. Regla en `docs/ios-interfaz.md`.
- **Hueco al pie de «Versión»** (Duo cerrado: 58 pt abajo contra 16 a los lados): contaba dos veces la barra de inicio, y
  `fittedScrollSheet` sumaba 32 pt aunque cupiera. Ahora queda en ~25 pt; mejor también en el iPhone 17 Pro.
- **FoldHalves** en Aprende, la guía, la bienvenida, Ajustes y los créditos/reseñas de la ficha.
- **Texto fuera del pliegue (FD1-B):** el nombre bajo un póster de cuadrícula se recorre (`DS.Fold.textInsets`, lo mide
  la portada); filas de Biblioteca 3 por mitad y tus listas 2 por mitad; puestos 2 por mitad; el título de Biblioteca y
  Buscar se queda a la izquierda al deslizar (`dsTabTitle`).
- **Pasada completa** con `barrido.sh` (27 pantallas) en A, P, M y C, revisada en hojas de contacto. Sin defectos graves
  propios fuera de los de abajo.

Lo que queda (no es de esta sesión o falta decidir):

- ~~Título de Juegos y de Explorar en el pliegue~~: ahora a la izquierda (`dsTabTitle`, 1 dic).
- **Juegos** (otra sesión lo está editando, no se tocó): la pastilla «Elden Ring · Jugando en la consola» tapa el renglón «Mando» de la ficha de un juego en P, M y C; en P/M la
  consola muestra una sola fila de cinco juegos con la quinta cortada.
- **Reproductor en el Duo (1 dic, Los Simpson T8 E3):** parado y cerrado, un 4:3 ya no se queda del alto de un 16:9:
  usa también la franja de ✕ (pasa abajo) y crece de 349 a 403 pt de ancho; acostado ya no sale cortado a los lados (la
  superficie se estiraba bajo las orillas); con «Completa» las rayas pintadas quedan fuera. Modo iPod: la rueda aparta
  como mucho 220 pt, y en el Duo abierto de pie el 4:3 llena la pantallita. En el Duo cerrado el iPod no puede crecer sin
  achicar la rueda (ya mide 97 pt): ahí el 4:3 conserva columnas. Se prueba con `-demo-title series:tt0096697 -demo-open
  play -demo-video <MKV 16:9 con rayas>` (una película no sirve: un video de 10 min se toma por el aviso de Real-Debrid).
- ~~TV1, sin TV~~: hecho (TV1-B, 30 nov noche). Inicio avisa «Tu Orbital no contesta · Reintentar» solo si ya había TV;
  se prueba con `-demo-down orbital` (y con `-demo-no-tv` no sale nada).
- ~~Buscar sin conexión repetía el texto~~: ahora «Sin conexión · No pude buscar. Revisa tu conexión.»
- ~~El selector de Guardado cruzaba el pliegue~~ («Listas» caía en él): ahora cabe en la mitad izquierda.
- Guardado › Mi lista, Vistas e Historial revisados con toques en A (Duo abierto). Falta «Lo que ves» y Listas.
- Banderas que no abren su pantalla en el barrido: `historial`, `vistas`, `listas`, `decide` (este a veces) y
  `descargas`; «Lo que ves» no tiene bandera.
