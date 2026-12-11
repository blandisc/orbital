# Revisión final de la app de Mac contra el estándar (11 dic 2026)

Recorrido en Release con `-DMAC_DRIVE`, modo demo con Trakt, ventana de 1440 de ancho: Inicio (arriba y abajo), Explorar
(arriba y abajo), Buscar, Biblioteca, ficha de serie (Breaking Bad, arriba y episodios), ficha de película (Dune) y
Ajustes › Idiomas. Esta pasada solo revisa la parte B (UX/UI); la parte A (rendimiento) se mide aparte y aquí no se repite.

## Veredicto por punto

| # | Veredicto | Notas |
|---|---|---|
| B1 Aire | **Cumple** (tras RF-2) | Margen igual a los dos lados en todas las pantallas. En Ajustes › Idiomas, «Títulos y sinopsis» quedaba pegado a la barra de muestra: corregido. |
| B2 Alineación | **Cumple** | Títulos, filas y pósters sobre la misma orilla en las siete pantallas; los botones de fila (calendario, Canales, saga) a la altura del bloque de título. |
| B3 Jerarquía | **Cumple** | Un botón protagonista por ficha («Ver …»); en Inicio, la portada. |
| B4 Texto | **Cumple** (tras RF-1) | En la saga de Explorar «Beetlejuice, el Sup…» se cortaba: corregido. Sin mayúsculas gritadas. |
| B5 Ventana | **Pendiente de medir** | Esta pasada fue solo a 1440; falta revisar 1024 y 3440. |
| B6 Ratón y teclado | **Cumple** (por lo visto) | Pestañas con su atajo, realce al pasar el puntero, Esc cierra la ficha. No se repasó cada botón uno por uno. |
| B7 Estados | **Pendiente** | Demo siempre tiene datos; no se vieron vacío ni error en esta pasada. |
| B8 Imágenes | **Cumple** (por lo visto) | Pósters nítidos y con su lugar reservado. |
| B9 Coherencia | **Cumple** | Encabezado de sección (porqué turquesa + título) igual en todas las pantallas. |
| B10 Movimiento | **Cumple** (por lo visto) | Sin animaciones de adorno en las pantallas revisadas. |

Pendientes de decisión de Fer (no se tocan aquí): la letra y la portada de Inicio (Canvas LT y PO), colores, estilos de
botón y la forma de abrir Ajustes.

## Defectos corregidos

- **RF-1 · Explorar › saga («Te quedaste en la primera»)**: el nombre de cada parte se cortaba a un renglón. Ahora usa
  hasta 2 renglones reservados, así los nombres de la saga quedan a la misma altura. Comprobado en captura. Es la misma
  pieza en el iPhone, que también lo gana. La prueba de cortes heredados baja su tope de 159 a 158.
- **RF-2 · Ajustes › Idiomas**: la barra «Así se ve» no tenía aire abajo y el grupo siguiente quedaba pegado. Ahora deja
  `DS.Space.s4`. Comprobado en captura.

## Defectos abiertos

- En la lista de episodios de la ficha, la miniatura va arriba y el bloque de texto (con estrellas) es más alto, así que
  cada fila tiene un hueco bajo la miniatura. Es de diseño de la fila (¿centrar o no?), no un error objetivo: queda para
  la próxima crítica.
- En Inicio, la columna «Hoy» de «Lo nuevo de lo tuyo» asoma cortada en el borde de la tarjeta; es el desplazamiento
  horizontal a propósito, pero conviene confirmar que se entiende.
- B5 (anchos 1024 y 3440) y B7 (vacío y error) sin revisar.
