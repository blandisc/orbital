# Motor de recomendación: funciones, universos y hora (2 dic 2026)

Canvas: https://claude.ai/artifact/7hp1mM2QHMo4prMgqnFMNe

## Lo que Fer decidió

**MR-A + MR-B + MR-D.**

- **MR-A, funciones con nombre:** Inicio se arma con grupos que cambian cada día. Cada grupo lleva un nombre y una línea con el porqué.
- **MR-B, tus universos:** mosaicos estilo Disney+. Cada uno abre su propia pantalla.
- **MR-D, según la hora:** entra como ingrediente de MR-A, no como pantalla aparte. De noche entre semana van cosas cortas; el fin de semana, maratones.

**El arte.** Cada universo tiene arte generado de alta calidad que se siente de ese tema y no genérico. Siempre sale con los mismos formatos y las mismas recetas: el formato no cambia, solo lo que lo llena.

Sin decidir todavía: IA-1/IA-0, UV-A/UV-B, TV-1/TV-0.

## Principio: piezas fijas, recetas fijas, solo se llenan datos e imágenes

Seis piezas en el catálogo, ninguna más:

| Pieza | Para qué |
|---|---|
| P1 Portada | Arriba de Inicio y de cada universo |
| P2 Fila de carteles | Las filas con su porqué |
| P3 Fila ancha | Continuar y capítulos nuevos |
| P4 Top 10 | Lo más visto en tus plataformas |
| P5 Mosaico de universo | La entrada a cada universo |
| P6 La de hoy | Una sola recomendación grande |

**Receta.** Cada receta guarda qué pieza usa, de dónde salen los títulos, cuándo aparece y su interruptor. Los interruptores viven en los ajustes de la TV y el iPhone los lee, así que se prenden y apagan sin publicar la app.

## Ficha de universo

```yaml
id: marvel
nombre: Marvel
fuente: tmdb-coleccion | trakt-lista | director | genero+pais
orden: cronologico | estreno | puntaje
motivo: "En orden para ver: te faltan {faltan}"
arte:
  paleta: [#7a0d12, #1a0608]     # sale del arte y se comprueba el contraste
  motivos: "escudos, ciudad de noche, chispas"   # va en la receta de imagen
  logo: tmdb
```

## Recetas de arte (por universo, siempre las mismas tres)

| Formato | Tamaño | Dónde se usa |
|---|---|---|
| Fondo de portada | 16:9, sin texto, con zona oscura abajo a la izquierda para el logo | P1 del universo |
| Mosaico | 4:3, sin texto; el logo se pone encima en la app | P5 |
| Textura de fila | 21:9, suave, para detrás de las filas del universo | P2 dentro del universo |

La instrucción de imagen es una plantilla fija; solo cambian `{tema}`, `{motivos}` y `{paleta}`. Todas las imágenes:

- sin texto ni logos dentro;
- sin personajes reconocibles;
- con la misma luz y el mismo encuadre.

Esa consistencia es lo que hace que se vean como un solo sistema. Se generan con Grok Build (skill `imagenes`), se revisan una vez y se guardan junto a la ficha.

Los universos que salen de tu historial usan las mismas tres recetas, generadas cuando aparece el universo.

## Siguientes pasos

1. Fer decide IA, UV y TV.
2. Maqueta en el Canvas de un universo con las tres recetas, ya con arte de Grok, para aprobar el estilo.
3. Agregar P5 y P6 al catálogo de las dos apps, con su regla y su prueba.
4. Hacer el motor de recetas con interruptores.
