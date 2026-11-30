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
| Ficha película | toques | aceptado¹ | toques (DU2-B) | captura: datos en el pliegue | sin comprobar |
| Ficha serie | toques | aceptado¹ | falta: hueco a la derecha bajo la sinopsis | toques | sin comprobar |
| Reproductor | toques | aceptado¹ | falta: pausa y subtítulos en el pliegue² | captura (DU5-A) | captura (DU5-A) |
| Control de la TV | toques | aceptado¹ | toques (DU4-A) | aceptado: el pad se desliza | toques (DU5-A) |
| Ajustes | toques | aceptado¹ | captura | sin comprobar | sin comprobar |
| Hojas (Versión, Decide) | toques | aceptado¹ | captura | sin comprobar | sin comprobar |
| Juegos (portada) | toques | aceptado¹ | captura (30 nov, consolas 3 y 3) | sin comprobar | sin comprobar |
| Juegos (consola) | toques | aceptado¹ | hecho sin comprobar | sin comprobar | sin comprobar |
| Juegos (ficha) | sin comprobar | aceptado¹ | falta: «Jugar» cruza el pliegue; botones flotantes tapan «Dónde» | sin comprobar | sin comprobar |
| Filas que se deslizan | — | — | falta: una tarjeta en reposo en el pliegue (decisión de Fer) | — | — |
| Barra de pestañas | toques (LD1-B) | aceptado¹ | aceptado: es del sistema, «Juegos» al centro | — | — |

¹ El simulador no gira la pantalla de afuera; la app pide girar (ver `siguiente-sesion.md`).
² Zona de la sesión de Subtítulos (`PlayerScreen*` sin subir); no se toca sin ella.

## Funciones solo del Duo (meta: tres, decididas en Canvas y construidas)

- Construidas por decisiones previas: DU4-A (control en la mitad derecha), DU5-A (cine y control de mesa), DU6-A (cerrar
  y seguir viendo). Faltan ideas nuevas propias en Canvas.

## Bitácora de vueltas

- **Vuelta 1 (30 nov):** Juegos con `DS.Fold` en «Tus consolas» y en la cuadrícula de cada consola; se quita la excepción
  de Juegos en `DesignRulesTests+Fold`. Práctica: las guías de Android para plegables piden no poner contenido
  interactivo sobre la bisagra y partir el diseño en dos paneles; es la misma regla que ya sigue `DS.Fold`.
  Medido: hueco de x ≈ 439–512 pt entre columnas, el pliegue (455–495) cae entero ahí.
