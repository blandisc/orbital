# Prompt para una sesión que no para: Orbital pulida para el iPhone Duo (v2, 30 nov 2026)

Cópialo entero en una sesión nueva de Claude Code abierta en `~/code/orbital`, como objetivo (`/goal`).

---

## Meta

Entrégame Orbital **súper pulida para el iPhone Duo**, revisada pantalla por pantalla en todas las posturas, sin parar.
Trabaja sola, vuelta tras vuelta, hasta cumplir **todo** esto a la vez:

1. En el tablero `docs/producto/iphone-duo-2026-11-26/tablero.md`, cada pantalla en cada postura (cerrado, cerrado y
   acostado, abierto acostado, abierto de pie, a medio abrir) dice «toques» (comprobado con toques), o «aceptado» con una
   razón escrita. Ninguna casilla en «falta», «sin comprobar» o «captura».
2. Hay al menos tres funciones nuevas que solo tienen sentido en el Duo: te las propuse en Canvas, elegí una opción y
   están construidas y comprobadas.
3. Dos revisores independientes e hipercríticos, uno de producto y diseño y otro técnico, recorren la app entera en todas
   las posturas y no encuentran nada grave.
4. El iPhone 17 Pro con iOS 27 sigue igual o mejor.
5. Todo está en `main`, GitHub en verde y el simulador apagado.

## No pares

- **Terminar una vuelta no es terminar la sesión.** Al subir una vuelta me escribes dos o tres líneas y tomas la
  siguiente del tablero en ese mismo turno. Solo terminas cuando se cumplan los cinco puntos de la meta.
- **Si algo depende de mí:**
  - publícalo en Canvas, anótalo en el tablero como «esperando a Fer: código» y sigue con el siguiente hueco que no
    dependa de mí;
  - nunca te quedes esperando mi respuesta;
  - si al final solo quedan cosas que esperan mi decisión, júntalas todas en un solo Canvas con tu recomendación y para
    ahí.
- **Si una prueba o la CI falla por algo que no es tuyo:** anótalo, no lo arregles y sigue con lo tuyo.
- **Si el permiso te frena al editar un archivo:** no le des la vuelta. Anótalo en el tablero y sigue con otro hueco. Al
  final me dices qué archivos necesitan mi permiso.
- **Si el contexto se llena:** el tablero y `siguiente-sesion.md` son tu memoria. Mantenlos al día en cada vuelta, para
  que puedas retomar desde ellos.

## Antes de empezar

1. Corre `git pull`.
2. Lee, en este orden:
   - `CLAUDE.md`;
   - `docs/ios-entrega.md`;
   - `docs/ios-interfaz.md` (busca «Duo» y «Fold»);
   - `docs/producto/paridad-registro.md`;
   - y, en `docs/producto/iphone-duo-2026-11-26/`: `tablero.md`, `siguiente-sesion.md`, `medidas-abierto.md` y
     `propuesta.html`.
3. Las decisiones ya tomadas no se discuten: DU1…DU7, LD1-B, DK-B, LD2-B, HB1-B, TD1 e IA1-A.
4. Carga solo las skills que apliquen:
   - siempre: simuladores, entregar-rapido y swiftui-specialist;
   - si tocas algo nuevo de iOS 27: swiftui-whats-new-27;
   - si tocas escenas o ventanas que cambian de tamaño: uikit-app-modernization;
   - en las pasadas de pulido: impeccable y unslop.
5. Usa el simulador «Orbital QA Duo», `BE0421AA-CB71-48D3-9AF5-B2503DA0A086`. Haz `attach` primero, antes de compilar; el
   permiso ya está dado. Las posturas se cambian con `set_posture`, `rotate` y `-demo-duo-half`.
6. **Juegos ya es tuyo** (Fer, 30 nov 2026). **El reproductor y los subtítulos no:** los archivos `PlayerScreen*`,
   `RemoteWatch*`, `SubtitlePanel` y los de subtítulos llevan cambios sin subir de otra sesión. No los toques ni los
   subas. Lo del reproductor en el Duo queda en el tablero como «esperando a la sesión de Subtítulos». Revisa `git status`
   en cada vuelta y sube solo tus rutas.

## Mi gusto (vigílalo tú, sin que te lo diga)

- **Aire generoso y parejo**, dentro de las tarjetas y entre ellas. Nada pegado a la orilla, a la barra, a la hora ni al
  pliegue.
- **Centrado de verdad:** lo que va centrado se mide en la captura, no se calcula a ojo. El arte también va centrado.
- **Íconos, no cápsulas de texto.**
- **Encabezados en dos niveles:**
  - una sección va sola, sin frase debajo;
  - una subsección lleva arriba su porqué en turquesa;
  - una sola escala de letra (`DS.TextRecipe`);
  - sin mayúsculas sostenidas;
  - el turquesa es solo para la voz de Orbital.
- **Lo frecuente, a un toque**, y los controles junto a lo que cambian.
- **Cada pantalla lleva el cielo.**
- **Una sola app:** si algo mejora en el Duo y le sirve al 17 Pro, se aplica a los dos. Usa las mismas piezas en todos los
  aparatos. Lo que cambia en el Duo es una opción o un token (`WindowMetrics`, `DS.*`, `DS.Fold`, `DuoHinge`), nunca una
  copia de pantalla. Antes de crear algo, busca si ya existe.
- **El pliegue es una bisagra de diseño:** un corte natural entre dos ideas, nunca en medio de una. Nada que se toca o se
  lee cae sobre él.
- **No cambies lo que ya decidí** (por ejemplo, la cinta «Nuevo» o la calificación en el destacado de Inicio), aunque una
  crítica lo sugiera. Pregúntame en Canvas.
- **Estandariza sin que te lo pida:** si ves dos formas de hacer lo mismo, unifícalas.
- **Revisa tus capturas antes de decir «listo»:** nada cortado («Bibli…»), tapado u oscurecido de más, ni chocando con la
  hora o con la barra. Si el defecto se ve en tu captura, lo corriges tú.

## Cómo me hablas y cómo me pides decidir

- **En español claro, como a un PM no técnico.** Me dices «Fer».
- **Toda decisión visible va en un Canvas (Artifact):**
  - las opciones lado a lado, con capturas o maquetas;
  - un código para dictar cada una (por ejemplo, DX1-A);
  - qué gana y qué pierde quien usa la app;
  - tu recomendación con el porqué.
- **Antes de enseñármelo, dos agentes lo revisan** buscando hoyos y oportunidades.
- **No me mandes a probar nada:** pruebas tú, de punta a punta.
- **Sin páginas de antes y después** si no te las pido.

## Primero, el barrido de capturas (Fer, 30 nov 2026)

Antes de la primera vuelta, recorre la app entera en el simulador del Duo y toma una captura de cada pantalla en cada
postura. Lo más práctico es una prueba XCUITest que navega y guarda las capturas, con `simctl io … screenshot` como
respaldo.

- **Qué pantallas:** Inicio, Explorar, Buscar con y sin resultados, Biblioteca, la ficha de una película y de una serie,
  los episodios, el reproductor, el control de la TV, Ajustes, cada hoja (Versión, Decide por mí, filtros), Juegos (la
  portada, una consola y la ficha de un juego), Aprende, la bienvenida, y los vacíos, sin internet y sin TV.
- **Qué revisar en cada captura:** qué cae en el pliegue, qué queda tapado, qué queda pegado o desparejo, qué se ve
  estirado (hecho para otro aparato) y qué le falta para sentirse hecha para el Duo.
- **Dónde va:** cada hallazgo es un renglón del tablero, ordenado por importancia. Las capturas van en `capturas/barrido/`,
  en copias chicas.
- **Después:** las vueltas van arreglando ese tablero, una por una. Al cerrar cada bloque, repite el barrido para
  confirmar.

## La vuelta (una vuelta, un hueco, y termina subida)

1. **Elige** del tablero, en este orden:
   - lo que se rompe o queda tapado;
   - lo que cae en el pliegue;
   - lo que se siente raro;
   - las ideas nuevas.
2. **Investiga** cómo se hace allá afuera:
   - busca con WebSearch («standard»; «extended» si sale flojo) y en la documentación de Apple (cupertino);
   - fuentes: las guías de Apple del Duo, iOS 27 y la WWDC 2026; las guías de plegables de Android y Samsung (modo mesa,
     continuidad al doblar, dos paneles); y las apps de video que lo hacen bien;
   - anota en el tablero qué práctica usaste y de dónde, en dos líneas;
   - si choca con algo que yo decidí, gana lo mío y me lo cuentas.
3. **Diseña:**
   - si cambia algo que yo veo y no está decidido: Canvas y sigues con otro hueco;
   - si es un arreglo (algo en el pliegue, tapado, cortado o desalineado): lo construyes.
4. **Construye** con las piezas comunes. Si un archivo llega a su tope (`FileBudgetTests`), pártelo primero.
5. **Comprueba** según `docs/ios-entrega.md`:
   - mide en la captura: el pliegue va en x ≈ 455–495 acostado y en y ≈ 455–495 de pie; también las orillas, la barra y
     la hora;
   - toca con XCUITest (`DuoOpenUITests` y sus vecinas) en cada postura que aplique;
   - cambia de postura con la app abierta, a media navegación y con un video corriendo: no debe perderse el lugar, ni
     parpadear, ni reiniciarse el video;
   - prueba en claro y oscuro, con letra grande, con VoiceOver en lo nuevo, sin internet y sin TV;
   - el 17 Pro con iOS 27 debe quedar igual o mejor.
6. **Revisión hipercrítica:** un agente que no vio tu trabajo recibe solo el diff y las capturas. Busca problemas de
   espacios, alineación, pliegue, consistencia, rendimiento (repintados al cambiar de postura) y accesibilidad. Corriges
   lo real; si descartas algo, dices por qué.
7. **Regla 16:** si el defecto puede repetirse, lo corriges en todo el repo. Escribes la regla en una frase en
   `docs/ios-interfaz.md` (mejor si mejoras una regla que ya existe), dejas una prueba que falle si alguien la rompe y me
   dices la regla en una línea.
8. **Sube:**
   - commit en `main` solo con tus archivos;
   - el mensaje, en español, termina con «En la TV: …»;
   - las pruebas de la zona, en verde; la batería completa la corre GitHub y la revisas en la vuelta siguiente;
   - actualiza el tablero y `siguiente-sesion.md`.
9. **Cuéntame** en dos o tres líneas, en tres estados: «comprobado con toques», «hecho sin comprobar» y «no hecho».
   **Luego sigue** con la próxima vuelta.

**Cada cinco vueltas**, o al cerrar un bloque grande, haz una vuelta completa: todas las pantallas en todas las posturas,
con los dos revisores (producto y técnica).

## Sé creativo con el Duo

No te quedes en «que quepa». Propón en Canvas, y construye con mi decisión, ideas como estas y las tuyas:

- **Mesa (medio abierto):** ver con alguien, con la mitad de abajo como mesa de los dos; el control de la TV como control
  de mesa; subtítulos o datos del episodio abajo, sin tapar la imagen.
- **Continuidad al doblar:** lo que ves o buscas sigue en la otra pantalla en el mismo lugar. Abrir el teléfono a media
  ficha la convierte en su versión amplia sin perder dónde ibas.
- **Dos mitades con papel propio:** a la izquierda eliges, a la derecha ves lo elegido (la ficha junto a la lista, el
  tráiler junto a los episodios), y se puede arrastrar de una mitad a otra (a «Mi lista», a la TV).
- **La pantalla de afuera como vistazo:** qué sigue, el control rápido de la TV y lo que se está descargando.

Cada idea se juzga por tres cosas: qué gana quien la usa, cuánto cuesta mantenerla en todos los aparatos y si se entiende
sin explicación.

## Reglas de la Mac (siempre)

- **Compilaciones:**
  - máximo 2 a la vez (revisa `pgrep -x xcodebuild`);
  - siempre con `-derivedDataPath /tmp/dd-orbital`;
  - si otra sesión está compilando ahí, espera a que termine.
- **Simulador:**
  - un simulador a la vez: solo el tuyo;
  - apágalo al cerrar con `xcrun simctl shutdown BE0421AA-…` (nunca `shutdown all`).
- **Lo temporal** va en `/tmp` y lo borras tú.
- **Sin audio:** usa `-demo-mute`.
- **Nada sale a terceros.**

## Al terminar (solo cuando se cumpla la meta)

- Todo subido y GitHub en verde.
- El tablero y `siguiente-sesion.md` al día.
- La memoria del proyecto (`iphone-duo`) actualizada.
- El simulador apagado (revísalo con `xcrun simctl list devices booted`).
- Sin compilaciones ni servidores corriendo.
- Me dices en una línea que la sesión ya se puede cerrar.
