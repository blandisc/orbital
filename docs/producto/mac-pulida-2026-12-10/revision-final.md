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
| B5 Ventana | **Cumple** (tras RF-3) | Revisado a 1024×700 y 2560×1200 (orden `size` de MacDrive): Inicio, Explorar, Buscar, Biblioteca, ficha y Ajustes sin encimados ni cortes. En ventana ancha, Ajustes dejaba un hueco de ~600 pt entre la lista y la página: corregido. |
| B6 Ratón y teclado | **Cumple** (por lo visto) | Pestañas con su atajo, realce al pasar el puntero, Esc cierra la ficha. No se repasó cada botón uno por uno. |
| B7 Estados | **Cumple a medias** | Biblioteca de una cuenta nueva quedaba sin filas y sin decir nada: ahora trae el aviso de Guardado con «Explorar» (RF-4, sin comprobar en captura). Sin red: **OF-B** (Fernando, 11 dic 2026): arriba, bajo el renglón del logo, «Sin conexión · ves lo que guardaste» con el wifi tachado; se va solo al volver la red (`DSOfflineBanner`, `-demo-offline`; comprobado en captura). |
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

- **RF-3 · Ajustes en ventana ancha**: la página iba al centro del panel y, a 2560 de ancho, quedaba un hueco grande entre
  la lista de la izquierda y la página. Ahora la página y su título van junto a la lista y lo que sobra queda a la derecha.
  Comprobado en captura a 2560 y a 1024. Solo la Mac (iPhone y iPad no usan ese ancho de página).
- **RF-4 · Biblioteca vacía**: con Trakt conectado y sin Mi lista, Viendo ni Vistas, ahora dice «Aquí vive lo que guardas» con
  «Explorar». Hecho sin comprobar: la bandera `-demo-empty` no vació la biblioteca de forma pareja entre corridas.
- **Medición**: MacDrive gana `size <ancho> <alto>` y la compilación de medición abre en demo (antes, en Release, ignoraba las
  banderas `-demo` y abría con la cuenta de verdad).

## Defectos abiertos

- En la lista de episodios de la ficha, la miniatura va arriba y el bloque de texto (con estrellas) es más alto, así que
  cada fila tiene un hueco bajo la miniatura. Es de diseño de la fila (¿centrar o no?), no un error objetivo: queda para
  la próxima crítica.
- En Inicio, la columna «Hoy» de «Lo nuevo de lo tuyo» asoma cortada en el borde de la tarjeta; es el desplazamiento
  horizontal a propósito, pero conviene confirmar que se entiende.
- B7: resuelto con OF-B (11 dic 2026): el aviso de «Sin conexión» arriba
  «Sin conexión». `-demo-empty` no vacía parejo entre corridas (revisar si el demo guarda algo entre aperturas).
- B5 · **corregido (11 dic 2026):** el hueco bajo «Lo más popular» antes de «Para esta noche» no era carga (seguía igual a los
  15 s y deslizando): la banda usaba el margen de la ventana también arriba y abajo, y ese margen crece con el ancho (72 a
  1440, 128 a 2560). Ahora arriba y abajo topa en 72: a 2560 el hueco mide lo mismo que a 1440 (~120 pt), comprobado en
  captura. A 1440 y en el iPhone no cambia. A 3440 no se midió (la pantalla de prueba llega a 2560 de ventana útil).

## Pasada con la letra y la portada nuevas (LT-B, PO-B, AR-B · 11 dic 2026)

Capturas de la compilación de medición (demo, 1440×900): Inicio, Explorar, Buscar, Biblioteca, ficha de Breaking Bad y de Dune, Ajustes.

- **Corregido · Buscar y toda rejilla con nombre:** cuando el nombre cabía en un renglón, quedaba un renglón vacío entre el nombre y «2026 · Película». Ahora el año va pegado al nombre y la fila sigue alineada (pieza compartida `TitleLink`, así que se arregla en todas las rejillas y en el iPhone).
- **Sin defectos objetivos nuevos** en Inicio (portada PO-B: logo, año, «Ver»; puntos abajo a la derecha dentro de la imagen), Explorar, Biblioteca, fichas y Ajustes con la letra del sistema: nada cortado ni encimado.
- **AR-B medido** (`summary`, demo, dos rondas): tramo «arranque» 124 y 278 ms de trabas (peor 124 / 142 ms; antes ~0.9 s congelada); abrir Explorar la primera vez: una traba de 503 y 617 ms. Explorar se ve completo.
- **iPhone 17 Pro, iOS 27 (simulador):** Inicio (portada PO-B), ficha de La Oficina y Ajustes revisados con toques: letra correcta, nada cortado ni bajo la isla o la barra.
