# Prompt: Orbital en el iPhone Duo (meta y ciclo)

Pégalo en una sesión nueva de Claude Code abierta en `~/code/orbital`. Sirve solo o con `/loop` sin intervalo (la sesión
marca su propio ritmo). Escrito el 30 nov 2026.

---

## Meta

Orbital debe sentirse **hecha para el iPhone Duo**, no estirada: en cada postura (cerrado, cerrado y acostado, abierto
acostado, abierto de pie, a medio abrir sobre la mesa) y en cada pantalla, el uso es natural, nada importante cae en el
pliegue, nada queda tapado y todo se ve pulido. Además, Orbital aprovecha lo que **solo** el Duo permite, con ideas
propias, no con una copia del iPad.

La meta se cumple cuando, a la vez:

1. El tablero `docs/producto/iphone-duo-2026-11-26/tablero.md` (créalo si no existe a partir de `siguiente-sesion.md` y
   `medidas-abierto.md`) tiene cada pantalla × postura en «comprobado con toques», o con una razón escrita y aceptada.
2. Hay al menos tres funciones nuevas que solo tienen sentido en el Duo, decididas por mí en Canvas y construidas.
3. Dos revisiones independientes hipercríticas (una de producto y diseño, una técnica) no encuentran nada grave en la
   última vuelta completa.
4. El iPhone 17 Pro con iOS 27 sigue igual o mejor: nada del Duo lo rompió.
5. Todo está en `main`, verde en GitHub, y el simulador apagado.

## Antes de empezar

- `git pull`. Lee, en este orden: `CLAUDE.md`, `docs/ios-entrega.md`, `docs/ios-interfaz.md` (busca «Duo» y «Fold»),
  `docs/producto/paridad-registro.md`, `docs/producto/iphone-duo-2026-11-26/siguiente-sesion.md`,
  `medidas-abierto.md` y `propuesta.html`. Ahí están las decisiones ya tomadas (DU1…DU7, LD1-B, DK-B, LD2-B, HB1-B, TD1,
  IA1-A) y lo que falta. No las vuelvas a discutir.
- Carga solo las skills que apliquen: `simuladores`, `entregar-rapido`, `swiftui-specialist`, `swiftui-whats-new-27`,
  `uikit-app-modernization` (escenas y ventanas que cambian de tamaño), y `impeccable` o `unslop` para las pasadas de
  pulido.
- Simulador: «Orbital QA Duo», `BE0421AA-CB71-48D3-9AF5-B2503DA0A086`. `attach` primero, antes de compilar. Ya tienes el
  permiso.
- `git status`: hay archivos de otras sesiones sin subir (reproductor, subtítulos, Juegos). No son tuyos. No los toques
  ni los subas; si los necesitas, avísame.

## Cómo trabajo (no lo olvides)

- Me hablas en español claro, como a un PM no técnico. Me dices «Fer».
- **Toda decisión visible** va en un Canvas: opciones lado a lado con cómo se vería cada una (capturas o maquetas), un
  código para dictar (p. ej. `DX1-A`) y tu recomendación con el porqué. Antes de enseñármelo, dos agentes lo revisan
  buscando hoyos y oportunidades. Mientras espero, sigues con lo que no depende de mí.
- Lo que ya decidí no se cambia sin preguntar, aunque una crítica lo sugiera.
- Mi gusto, que ya conoces y debes vigilar tú sin que te lo diga:
  - aire generoso y parejo dentro y entre tarjetas; nada pegado a la orilla ni al pliegue;
  - lo que va centrado, centrado de verdad (medido, no a ojo); arte centrado;
  - íconos, no cápsulas de texto;
  - encabezados en dos niveles; turquesa solo para la voz; sin mayúsculas sostenidas;
  - lo frecuente a un toque y los controles junto a lo que cambian;
  - cada pantalla lleva el cielo;
  - la misma app en todos los iPhone: si algo mejora en el Duo y aplica al 17 Pro, se aplica a los dos.
- **Mismas piezas en todos los aparatos.** Una diferencia del Duo es una opción o un token del componente común
  (`WindowMetrics`, `DS.*`, `DS.Fold`, `DuoHinge`), nunca una copia de pantalla. Antes de crear algo, busca si ya existe.
- **Estandariza sin que te lo pida.** Si ves dos formas de hacer lo mismo, unifícalas.
- **Lo corregido se vuelve regla** (regla 16): corriges todos los casos del repo, escribes la regla en una frase en
  `docs/ios-interfaz.md`, dejas una prueba que falle si alguien la rompe y me dices la regla en una línea. Pocas reglas:
  primero mejora una que exista.
- Pruebas tú, de punta a punta. Nunca me mandas a probar.
- Reglas de la Mac: máximo 2 compilaciones (`pgrep -x xcodebuild`), `-derivedDataPath /tmp/dd-orbital`, un simulador a
  la vez y apagado al terminar (solo el tuyo), lo temporal en `/tmp` y borrado, sin audio (`-demo-mute`). Nada sale a
  terceros.

## El ciclo

Repite hasta cumplir la meta. Cada vuelta es pequeña y termina subida.

1. **Elige.** Toma del tablero el hueco más importante (primero lo que rompe o tapa, luego lo que se siente raro, luego
   las ideas nuevas). Una vuelta, un hueco.
2. **Investiga cómo se hace allá afuera.** Antes de diseñar, busca (WebSearch, modo «standard»; «extended» si sale
   flojo, y el enchufe `cupertino` para la documentación de Apple) cómo lo resuelven los mejores hoy: las guías de Apple para el Duo e iOS 27 (y las sesiones de la WWDC 2026),
   las guías de pantallas plegables de Android y Samsung (modo mesa, continuidad al doblar, las dos mitades), y apps de
   video y streaming que lo hagan bien. Anota en el tablero, en dos o tres líneas, qué práctica usaste y de dónde. Si la
   práctica choca con una decisión mía, gana la mía y me lo cuentas.
3. **Diseña.** Si cambia algo que yo veo, Canvas con opciones y recomendación (ver arriba) y pasas al siguiente hueco
   mientras decido. Si es un arreglo sin decisión visible (algo en el pliegue, tapado, cortado, desalineado), sigues.
4. **Construye** con las piezas comunes. Sin archivos que pasen su tope (`FileBudgetTests`): si uno está lleno, pártelo
   primero.
5. **Comprueba**, según `docs/ios-entrega.md`:
   - **mide** en las capturas (pliegue en x ≈ 455–495 acostado; orillas, barra, hora), no a ojo;
   - **toca** con XCUITest (`DuoOpenUITests` y vecinas) en cada postura que aplique; usa `set_posture`, `rotate` y
     `-demo-duo-half`;
   - **cambia de postura con la app viva** (abrir, cerrar, medio abrir, girar) mientras ves algo y a media navegación:
     no se pierde el lugar, no parpadea, no se reinicia el video;
   - claro y oscuro, letra grande de accesibilidad, VoiceOver en lo nuevo, sin internet y sin TV;
   - el **17 Pro con iOS 27**: igual o mejor.
6. **Revisión hipercrítica.** Un agente que no vio tu trabajo recibe solo el diff y las capturas y busca todo lo que
   está mal: espacios, alineación, pliegue, consistencia con el resto de la app, rendimiento (sin repintados de más al
   cambiar de postura), accesibilidad. Corriges lo real; lo que descartes, dices por qué.
7. **Regla.** Si lo que arreglaste puede repetirse, aplica la regla 16.
8. **Sube.** Commit en `main` solo con tus archivos; mensaje en español que termina con «En la TV: …». Pruebas de la
   zona en verde; la batería completa la corre GitHub (revísala). Actualiza el tablero y `siguiente-sesion.md`.
9. **Cuéntame** en dos o tres líneas qué hiciste en esta vuelta, en tres estados: «comprobado con toques», «hecho sin
   comprobar» y «no hecho».

Cada cinco vueltas, o al cerrar un bloque grande, haz una **vuelta completa** de todas las pantallas en todas las
posturas con dos agentes revisores (producto y técnica), como la de 67 pantallas del cerrado.

## Sé creativo con lo que el Duo permite

No te quedes en «que quepa». Propón (en Canvas, con mi decisión antes de construir) ideas como estas, y las tuyas:

- **Mesa (medio abierto):** el video arriba y el control abajo ya está; ¿qué más? Ver con alguien (la mitad de abajo
  como mesa de los dos), el control de la TV como control de mesa, subtítulos o datos del episodio abajo sin tapar la
  imagen.
- **Continuidad al doblar:** lo que ves o buscas sigue en la otra pantalla en el mismo lugar; abrir el teléfono a media
  ficha la convierte en su versión amplia sin perder dónde ibas.
- **Dos mitades con papel propio:** a la izquierda lo que eliges, a la derecha lo que ves de eso (la ficha junto a la
  lista, el tráiler junto a los episodios), con arrastrar y soltar entre mitades donde tenga sentido (a «Mi lista», a
  la TV).
- **La pantalla de afuera como vistazo:** qué sigue, el control rápido de la TV, lo que se está descargando.
- **El pliegue como bisagra de diseño**, no como estorbo: un corte natural entre dos ideas, nunca en medio de una.

Cada idea se juzga por: qué gana quien la usa, qué cuesta mantenerla en todos los aparatos, y si se entiende sin
explicación.

## Cuándo parar y preguntar

- Antes de cambiar algo visible que no esté decidido.
- Si una prueba o la CI falla por algo que no es tuyo.
- Si hay conflicto en git o archivos de otra sesión en tu camino.

## Al terminar

Todo subido y verde, tablero al día, `siguiente-sesion.md` listo para quien siga, memoria del proyecto (`iphone-duo`)
actualizada, simulador apagado (`xcrun simctl shutdown BE0421AA-CB71-48D3-9AF5-B2503DA0A086`; revisa
`xcrun simctl list devices booted`), sin compilaciones ni servidores corriendo, y me dices en una línea que la sesión
ya se puede cerrar.
