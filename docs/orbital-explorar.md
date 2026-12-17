# Orbital · Explorar, mosaico y descubrimiento

## Pulido de iOS

Cuadrícula, carruseles e índice comparten el orden Plataformas, Géneros, Estudios, Premios, Años, Temporadas y Colecciones. El control nombra la vista que abre y Colecciones conserva su tarjeta a todo lo ancho, al final de la cuadrícula, con una cinta de pósters de películas. Su destino comparte el encabezado del directorio y conserva la repisa y el avance. Plataformas, Géneros y Estudios muestran su nombre y la flecha en un renglón estable debajo del arte.

El recorrido presenta una obra principal, hasta tres alternativas y un bloque aparte para cambiar de pista. Descubre muestra el motivo y el nombre de cada lista, con un título de tarjeta más pequeño que el de la sección. Al abrir la lista aparecen su fuente y el total. Tus listas pone los accesos frecuentes y Nueva lista arriba de la cuadrícula personal y conserva las proporciones originales de los pósters de portada.

## Implementación del 16 de diciembre de 2026

Esta sección registra la implementación anterior al pulido de iOS, cuando la banda de Explorar reunía de tres a seis obras con un tema común. Para el mosaico local, una segunda pasada recupera hasta 48 candidatas que no entraron al muro. También se usan los estantes, las novedades y las recomendaciones del perfil. Se descartan vistas, en curso, ocultas y estrenos futuros conocidos. La tabla bilingüe de `design/caminos.json` explica conexiones entre obras disponibles. No concede acceso a títulos.

En iPhone se puede recorrer una pista, volver al cartel anterior, cambiar de selección, aplazar durante un día con «Hoy no», deshacer y comparar hasta tres finalistas. «Decide por mí» respeta sus filtros al elegir entre ellos. Sin grupo suficiente se conserva la banda anterior. En TV, las conexiones se consultan en Opciones del mosaico. La comparación se hace en el teléfono.

En ancho compacto, el botón de «Explorar por» alterna las portadas y los carruseles originales en un solo lugar. En ancho amplio se conservan las filas. El índice abre el destino de la sección. Las marcas reconocidas se agrupan por alias exacto. En cada ranking se conserva el mejor puesto oficial de una misma obra, y la primera visible se abre desde su escena sin repetirse en la cuadrícula. Una obra puede pertenecer a varios servicios y a varias categorías.

La medición local distingue exposición, ficha, guardado, inicio, abandono temprano y reproducción sostenida. Diez minutos efectivos o terminar una pieza corta cuentan como señal de interés. Las señales permanecen en memoria hasta siete días como máximo y se pierden al salir del proceso. No equivalen a una evaluación longitudinal. Sigue pendiente comparar durante dos semanas el tiempo hasta reproducir, la reproducción sostenida y los guardados que llegan a verse frente a la selección anterior.

[Informe de investigación y auditoría de UX, 16 de diciembre](orbital-descubrimiento-reporte.md). La escena con seis carteles ya existe. La primera comparación propuesta cambia la selección antes de cambiar el diseño.

Encargo de Fernando del 16 de diciembre de 2026, para retomar desde el celular.

1. Al entrar al mosaico desde Explorar se nota un corte. La portada debe continuar en el muro sin salto. En iOS el cambio 08bb89873 entrega la portada al terminar el resorte y evita que la bienvenida la pliegue otra vez. Comprobar entrada durante la bienvenida, apertura normal, regreso y segunda apertura con `MosaicUITests` y movimiento reducido.
2. La prioridad de producto es encontrar algo nuevo que valga la pena ver cada día. Revisar las filas dinámicas actuales, investigar otras apps con fuentes primarias y presentar una propuesta original en dos partes. Cómo se selecciona y renueva el contenido y cómo se ve cada entrada en el iPhone. Los iconos actuales se sienten crudos. Mantener la identidad de Orbital y presentar opciones interactivas en el chat con códigos breves y recomendación. Fernando aún no eligió un rediseño.
3. Puntos de partida en el proyecto. `ParaTiModel+Motor` ya conoce turnos, fatiga y vistos. `ParaTiModel+Fresh` evita repeticiones entre los tres primeros elementos de las filas sin alterar el orden de Top 10. `ExploreLists` admite rotación, temporadas y motivos editoriales. Verificar qué señales existen en iPhone y TV antes de proponer otras.

## Propuesta para decidir

**M1 · Una idea, tres caminos.** Hoy dos filas pueden cambiar de título y seguir prometiendo lo mismo. Propongo elegir primero la pregunta que hará interesante la fila. Ejemplo para la tarde, «El día que contestaron». ¿Qué pasa cuando recibimos una señal? La llegada ofrece una entrada conocida, Contacto cuenta el dilema desde la ciencia y The Vast of Night lo convierte en una investigación de radio local. Son ejemplos editoriales. No se presupone disponibilidad en México ni que la persona las haya visto.

- Seleccionar dos motivos distintos por turno entre los que tengan al menos tres candidatos pertinentes. Arrancar con pequeñas colecciones editoriales por identificador de IMDb, usando la tabla existente. Validar disponibilidad, tipo de contenido permitido, vistos, descartes, cartel y duplicados. Respetar el orden de los rankings.
- En cada trío buscar un título afín a una preferencia demostrable, uno que no salga en el Top y una sorpresa de otra época, país o estilo que comparta el motivo. A igual afinidad, preferir el que lleva más tiempo sin mostrarse. Una simple impresión no equivale a rechazo.
- Si faltan datos, usar una razón editorial comprobable. Sin historial, empezar por temas distintos. Si faltan tres candidatos o falla el arte, recurrir a una fila compacta del catálogo. No prometer un estreno ni «porque viste» sin la fecha o la reproducción correspondiente.
- Mantener orden y selección mientras la persona navega y al volver de una ficha. Ofrecer «Otra selección» para cambiar la fila sin castigar el género y «Menos de esto» para una preferencia explícita que pueda deshacerse. Separar lo que se guardó de lo que efectivamente se reprodujo.

**E1 · Una escena.** Solo arriba. Una imagen horizontal y tres carteles. El motivo breve sustituye al icono. Elegir un cartel actualiza la escena manteniendo el texto estable y entrar a la ficha permite volver al mismo lugar. Reducir movimiento usa sustitución directa. Evitar video automático y precargar solo la escena elegida.

**E2 · Cartelera.** Debajo. Filas compactas con arte, nombre y año. Jerarquía editorial con Sora e Inter y el acento de Orbital. Con letra grande, colocar el texto debajo del arte. Ante ausencia de una imagen conservar tamaño y etiqueta. Para TV, distinguir el foco del mando de una decisión de reproducción.

### Cómo distinguir una mejora del simple cambio visual

Primero comparar M1 contra el orden vigente con la misma presentación. Después comparar E1 más E2 contra E2 con los mismos títulos. Mantener la variante por perfil durante la prueba, incluyendo los distintos turnos. Medir sesiones de Explorar que llevan a reproducir un título no visto durante al menos diez minutos o hasta terminarlo si es más corto. Medir también tiempo hasta elegir, abandonos tempranos y títulos repetidos en primeras posiciones. Los diez minutos son una hipótesis de prueba. Separar perfiles nuevos de los que tienen historial y evitar inferir éxito a partir de un toque. Comprobar primero qué eventos pueden medirse localmente, sin enviar historial a terceros.

### Qué tomar de otras experiencias

- [Netflix](https://help.netflix.com/en/node/100639/). Elegir qué fila se muestra y en qué posición es una decisión distinta de ordenar las películas dentro de ella.
- [MUBI](https://help.mubi.com/article/22-what-makes-mubi-special). Las retrospectivas y funciones dobles justifican unir obras que no comparten popularidad.
- [Spotify daylist](https://newsroom.spotify.com/2023-09-12/ever-changing-playlist-daylist-music-for-all-day/). El turno puede cambiar el propósito de la selección. Conservar una opción guardable para el siguiente turno.
- [Google TV](https://blog.google/products-and-platforms/platforms/google-tv/tailor-your-recommendations/). Una preferencia explícita ayuda a corregir recomendaciones cuando el historial se interpreta mal.

La propuesta pendiente de elección es M1 con E1 arriba y E2 en las demás filas. La maqueta interactiva de esta conversación es ilustrativa.

## Qué se puede probar sin cambiar el catálogo

En iPhone, conservar el mosaico y «Decide por mí». Probar la primera escena en el espacio de descubrimiento que sigue. En TV, conforme a EX-M, Explorar se queda con el mosaico y la prueba editorial corresponde a Películas y series. No se ha aprobado ni activado ninguna variante.

| Señal | Con qué contamos | Límite para la prueba |
| --- | --- | --- |
| Turno | `Motor.swift` y `orbital/foryou/motor.py` coinciden en los cortes locales de las 5, 12 y 19 h. El iPhone puede usar el reloj de la TV. | Preparar el cambio fuera de pantalla. Volver de una ficha conserva la selección. |
| Exposición | `ParaTiModel+Motor` registra los primeros 30 del mosaico al entrar. En TV, `impressions.js` agrupa títulos mostrados y aperturas. `rotation.py` baja listas ignoradas. | No asumir que se miró cada cartel. En el piloto contar solo tríos que llegaron a verse. |
| Catálogo | `ExploreLists.swift` y `weekly.py` leen la misma tabla. Ya hay fechas, títulos por IMDb y una razón editorial. `ParaTiModel+Fresh` retrasa repeticiones entre los tres primeros sin tocar el Top 10. | La presencia en una lista no garantiza reproducción local ni disponibilidad regional. No publicar una promesa de plataforma sin confirmación. |
| Reproducción | `PlayerModel+EngineEvents` acumula tiempo en reproducción y `orbital/player/watching.py` cuenta tiempo visto. | Falta comprobar la atribución desde la fila hasta la reproducción. Un salto al minuto diez no cuenta. Separar «Ver en la TV» si no se puede seguir el traspaso y excluir sesiones privadas. |

### Ensayo editorial M1

Ejemplos para juzgar el tono, sin modificar `listas/explorar.json`. Son semillas de tres títulos. Para ofrecer recambios hacen falta más candidatos validados o un segundo tema completo.

| Turno | Pregunta que une el trío | Tres caminos |
| --- | --- | --- |
| Mañana | ¿Cuánto puede cambiarte un encuentro en otra ciudad? | Antes del amanecer · Perdidos en Tokio · Vacaciones en Roma |
| Tarde | ¿Qué harías si llegara una señal? | La llegada · Contacto · The Vast of Night |
| Noche | ¿Qué harías distinto si el día volviera a empezar? | Al filo del mañana · Palm Springs · El día de la marmota |

En E1, un toque en un cartel distinto cambia la escena y su frase. Tocar la escena o repetir el toque abre la ficha. En E2, el cartel abre la ficha directamente. «Otra selección» cambia solo la primera fila. Al volver, restaurar el título elegido y el desplazamiento. Un guardado se conserva aunque cambie el turno.

## Comprobación del mosaico · 16 de diciembre

En simulador de iPhone 17 Pro con iOS 27, la acción de entrada durante el giro de bienvenida pasó con `testWalkDuringWelcome`. La demo la invoca al empezar el giro porque XCTest espera a que acabe antes de tocar. Con toques, `testWalkTheMosaicTwice` y `testCoverWallAfterWalking` pasaron tanto en modo normal como con Reducir movimiento confirmado por la app. Se verificó que el muro volviera con la misma selección al salir y cambiar de pestaña. La prueba de inercia falló en el primer barrido y pasó aislada. Falta juzgar la fluidez en el iPhone físico.
