# iPhone Duo: tablero de pantallas × posturas

Nace el 30 nov 2026 de `siguiente-sesion.md` y `medidas-abierto.md`. Estados: **toques** (comprobado con toques),
**captura** (medido en captura, sin toques), **sin comprobar**, **falta**, **aceptado** (con razón escrita).
Posturas: C = cerrado · CA = cerrado y acostado · A = abierto acostado · P = abierto de pie · M = a medio abrir.

| Pantalla | C | CA | A | P | M |
|---|---|---|---|---|---|
| Inicio | toques | aceptado¹ | toques (IA1-A) | toques | sin comprobar |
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
| Filas que se deslizan | — | — | falta: una tarjeta en reposo en el pliegue (decisión de Fer) | — | — |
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
