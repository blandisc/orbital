# iPhone Duo: tablero de pantallas × posturas

Nace el 30 nov 2026 de `siguiente-sesion.md` y `medidas-abierto.md`. Estados: **toques** (comprobado con toques),
**captura** (medido en captura, sin toques), **sin comprobar**, **falta**, **aceptado** (con razón escrita).
Posturas: C = cerrado · CA = cerrado y acostado · A = abierto acostado · P = abierto de pie · M = a medio abrir.

| Pantalla | C | CA | A | P | M |
|---|---|---|---|---|---|
| Inicio | toques | aceptado¹ | toques (IA1-A; vuelta 3: Decide a lo ancho, Canales y Top 10 en pares) | toques | sin comprobar |
| Explorar | toques | aceptado¹ | toques | sin comprobar | sin comprobar |
| Buscar | toques | aceptado¹ | toques | falta: mitad de abajo vacía | sin comprobar |
| Biblioteca | toques | aceptado¹ | toques | sin comprobar | sin comprobar |
| Ficha película | toques | aceptado¹ | toques (DU2-B) | captura (barrido 30 nov: título arriba, datos después del pliegue) | captura |
| Ficha serie | toques | aceptado¹ | falta: hueco a la derecha bajo la sinopsis | toques | sin comprobar |
| Reproductor | toques | aceptado¹ | falta: pausa y subtítulos en el pliegue² | captura (DU5-A) | captura (DU5-A) |
| Control de la TV | toques | aceptado¹ | toques (DU4-A) | toques (vuelta 2: lo que suena arriba) | toques (DU5-A, vuelta 2) |
| Ajustes | toques | aceptado¹ | captura | sin comprobar | sin comprobar |
| Hojas (Versión, Decide) | toques | aceptado¹ | captura | sin comprobar | sin comprobar |
| Juegos (portada) | toques | aceptado¹ | captura (30 nov, consolas 3 y 3) | sin comprobar | sin comprobar |
| Juegos (consola) | toques | aceptado¹ | hecho sin comprobar | sin comprobar | sin comprobar |
| Juegos (ficha) | sin comprobar | aceptado¹ | falta: «Jugar» cruza el pliegue; botones flotantes tapan «Dónde» | falta: «Switch · 2019» en el pliegue³ | falta³ |
| Filas que se deslizan | — | — | Inicio: toques (vuelta 3). Explorar, la ficha y Juegos: falta (vuelta 4) | — | — |
| Barra de pestañas | toques (LD1-B) | aceptado¹ | aceptado: es del sistema, «Juegos» al centro | — | — |

¹ El simulador no gira la pantalla de afuera; la app pide girar (ver `siguiente-sesion.md`).
² Zona de la sesión de Subtítulos (`PlayerScreen*` sin subir); no se toca sin ella: **esperando a la sesión de Subtítulos**.
³ `GameDetailView.swift` tiene cambios sin subir de otra sesión (descargas de juegos, 30 nov 14:03): **esperando a la sesión de
descargas de juegos**. El arreglo ya existe como pieza común: `startsAfterFold()` en el bloque del título.

## Barrido del 30 nov (tarde): hallazgos por importancia

Capturas de 22 pantallas × C, A, P y M en `capturas/barrido/<postura>/` (guion en `siguiente-sesion.md`).

1. **Pliegue · Juegos (ficha) de pie y a medio abrir:** el renglón «Switch · 2019 · 7.1 GB» cae en y ≈ 455–480 (³).
2. **Pliegue · Reproductor acostado:** pausa y subtítulos en el pliegue (²).
3. **Raro · Control de la TV de pie:** la mitad de arriba vacía bajo un renglón. **Arreglado en la vuelta 2.**
4. **Raro · Buscar de pie:** la mitad de abajo vacía (ya anotado); llenarla cambia lo que se ve → Canvas.
5. **Raro · Ficha de serie acostada:** hueco a la derecha bajo la sinopsis (con la sinopsis corta de la demo se nota más).
6. **Raro · Cerrado con una hoja abierta (Versión, control):** la hora y el wifi bajan de renglón y caen sobre el arte. Por
   investigar si es del sistema.
7. **Por investigar · Cerrado:** un círculo negro a la derecha del wifi en Aprende, la bienvenida, Explorar y el reproductor.
8. **Raro · Juegos (consola) de pie:** una sola fila de cinco y el resto vacío (la consola trae 5 juegos en la demo: aceptable).

## Funciones solo del Duo (meta: tres, decididas en Canvas y construidas)

- Construidas por decisiones previas: DU4-A (control en la mitad derecha), DU5-A (cine y control de mesa), DU6-A (cerrar
  y seguir viendo). Faltan ideas nuevas propias en Canvas.

## Bitácora de vueltas

- **Vuelta 1 (30 nov):** Juegos con `DS.Fold` en «Tus consolas» y en la cuadrícula de cada consola; se quita la excepción
  de Juegos en `DesignRulesTests+Fold`. Práctica: las guías de Android para plegables piden no poner contenido
  interactivo sobre la bisagra y partir el diseño en dos paneles; es la misma regla que ya sigue `DS.Fold`.
  Medido: hueco de x ≈ 439–512 pt entre columnas, el pliegue (455–495) cae entero ahí.
- **Vuelta 2 (30 nov):** barrido completo (88 capturas) y el control de la TV de pie: el arte de lo que suena llena la mitad de
  arriba hasta antes del pliegue (`fillsToFold()`, nueva pieza común junto a `startsAfterFold()` en `DuoHinge.swift`) y el
  póster chico del renglón se quita solo ahí. Práctica: las guías de plegables de Android (modo mesa, «tabletop») piden la
  mitad de arriba para ver y la de abajo para controlar, sin dejar una mitad vacía. Comprobado con toques
  (`testStandingRemoteShowsWhatPlaysAboveTheFold`): la pausa arriba del pliegue, la voz después, la pausa de ida y vuelta.
- **Vuelta 3 (30 nov, pedido de Fer: «pulir Inicio»):** «Decide por mí» dejaba vacía la mitad derecha; ahora va a lo ancho
  en la pieza común (`DecideDoor`, también Explorar): el abanico y el nombre en la izquierda y la tira desde la columna de la
  derecha. Canales y el Top 10, dos por mitad con el pliegue entre tarjetas (`DS.Fold.cardWidth`, `DS.Fold.pause`), alineados
  con «Seguir viendo». Regla y prueba: `DesignRulesTests+Fold.testHomeRowsRestWithTheFoldBetweenCards`. Práctica: guía de
  Android para plegables (no poner texto ni botones sobre el doblez; el arte puede pasar). Revisor: alineación corregida.
- **Esperando a Fer: FD1** · ¿la franja libre del pliegue se queda (hoy) o el arte fluye por encima y solo se esquivan texto y
  botones? Preguntó por qué se deja el espacio (30 nov). Canvas pendiente.
- **Esperando a Fer: SV1** · «Seguir viendo» en el Duo abierto: 2 por mitad (hoy, 4 a la vista) o 3 por mitad, más chicas.
- **Esperando a Fer: DX1–DX4** · funciones nuevas solo del Duo (ficha al lado, arrastrar a la TV, decidir en la mesa, vistazo cerrado). Canvas: https://claude.ai/artifact/5739w4GuGBwbofyeNAAXgd (también FD1 y SV1).
- Nota: `DesignRulesTests+Speed` falla por `GamesCatalog.swift` (de la sesión de juegos): anotado, no es mío.

### Vuelta 4 (30 nov)
- Juegos · ficha de pie (P, M): título y subtítulo después del pliegue con `startsAfterFold()` — **toques** (captura medida: título en y≈528, pliegue 455–495). Prueba `testStandingDetailsStartAfterTheFold`.
- Canvas FD1/SV1/DX publicado y corregido con las dos revisiones (costos reales: DX1–DX3 «medio»).
- Sigue: filas deslizables de Explorar, ficha y Juegos; Buscar de pie (Canvas); hueco de la ficha de serie acostada; reloj y círculo en cerrado.

### Decisiones de Fer (30 nov)
- **DX1, DX2 y DX3: sí.** Ficha al lado, arrastrar a la TV (con el botón «Ver en la TV» siempre visible) y «Decide por mí» a medio abrir. Orden: DX1 → DX3 → DX2.
- **FD1:** Fer se inclina por B (el arte cruza el pliegue y solo se esquivan texto y botones). Falta su «sí, B» para aplicarlo.

### Vuelta 5 (30 nov) — FD1-B y barrido completo
- **FD1-B decidido por Fer** («vamos con la B»): `DS.Fold.seam`/`cardHalf`; el arte corre sin franja, texto y botones siguen esquivando el pliegue. Prueba `testArtHasNoStripAtTheFold` y DuoOpenUITests acostado — **toques** (5/5 pasan en su postura).
- Juegos · ficha acostada: portada baja (ya no esconde «Jugar») y botones en la mitad izquierda — **toques** (captura).
- Buscar de pie y a medio abrir: «Lo más popular hoy» llena la mitad de abajo — **toques** (captura). Ya no hace falta Canvas.
- Cerrado: el reloj que baja con una hoja abierta y el círculo negro son del sistema (cámara exterior) — **aceptado**.
- 17 Pro iOS 27: Buscar, Inicio y ficha de juego sin cambios — comprobado con captura.
- Barrido A, P, M, C completo; en revisión por los dos revisores (producto y técnico).
- Sigue: DX1 → DX3 → DX2.

### Revisión completa n.º 1 (30 nov) — qué quedó
Arreglado (34c16004): ficha de juego pegada al deslizar (técnico 1), Juegos de pie con «Jugar» bajo la barra (producto 7), costura medida desde el pliegue (técnico 3), `DS.Fold.pause` muerto (técnico 2).
Abierto, en orden:
1. Aprende acostado: texto y botón centrados cruzan el pliegue → llevarlos a una mitad.
2. Ajustes acostado: una columna que cruza el pliegue → dos columnas (lista | detalle) o una mitad.
3. Carrusel de Inicio acostado: flechas y puntitos centrados en el pliegue → a la mitad izquierda, bajo el texto.
4. Biblioteca acostada: la tarjeta «¿Qué tal Duna?» cruza el pliegue; «Viendo» con 3 deja la mitad derecha vacía.
5. Buscar acostado: revisar si la segunda carátula de «Lo más popular hoy» queda partida (FD1-B).
6. Captura «decide» acostado mal tomada (salió Explorar) → repetir.
Aceptado con razón: el dock al centro (DK-B, decidido); listas que se deslizan de pie (Ajustes, Biblioteca, Explorar) pasan por el pliegue al moverse, en reposo cambian con cada pantalla; la tarjeta de «Jugando en la consola» flota sobre la ficha cerrada como en todo iOS.
