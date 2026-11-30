# El Duo abierto, a medio abrir y de pie: medidas (30 nov 2026)

Simulador «Orbital QA Duo» (iOS 27.2). Pantalla de adentro: 951 × 669 pt acostada, 669 × 951 de pie. El pliegue mide
≈ 40 pt y va siempre al centro (x ≈ 455–495 acostado; y ≈ 455–495 de pie). iOS 27.2 no dice dónde está: se toma del centro
(`WindowMetrics.foldWidth`, `duoHalf`).

Capturas: `capturas/abierto/` (acostado), `capturas/de-pie/` y `capturas/medio-abierto/`. Van en `v/`, en
copias chicas. Se toman con la pantalla de adentro por su identificador
(`simctl io <udid> screenshot --display=<id>`; el id cambia al reiniciar el simulador: se ve con `simctl io <udid> enumerate`,
la de 2007 px de ancho. `--display=1` saca la de afuera, que abierta sale negra).

Con el Duo abierto y acostado, la app se porta como el iPad: ancho regular, la ficha oscura a pantalla completa, la barra
de pestañas flotante abajo al centro.

## Abierto y acostado (951 × 669)

| Pantalla | Qué cae en el pliegue | Qué tapa la barra | Qué sobra o falta |
|---|---|---|---|
| Inicio | Caras de la portada (arte: aceptable). La barra de pestañas cae entre Explorar y Biblioteca | Los puntitos de la portada y el arranque de «Seguir viendo» | La portada ocupa ~60 % del alto: «Seguir viendo» apenas asoma |
| Explorar | Pósters del muro (arte). «Decide por mí» queda a la izquierda | El renglón «Lo que se ve hoy» | Bien |
| Biblioteca | El hueco entre «Descargas» y «Mi media» cae justo en el pliegue | — | El resto de la pantalla vacío (DU3-A: todavía no) |
| Buscar | El ícono de «Época» de Búsqueda avanzada; el tercer póster | Los pósters de «Lo más popular» | — |
| Ficha (película y serie) | **Antes:** el selector «1080p» de «Ver», el mosaico «Vista» y las reseñas | Las reseñas | **Antes:** los episodios no se asomaban. **Hecho DU2-B** |
| Versión (hoja) | La hoja va al centro: el pliegue cae en el hueco entre «Español» y sus íconos | — | Aceptable |
| Reproductor | El centro del video (inevitable a pantalla completa) | — | Bien |
| Control de la TV | **Antes:** hoja al centro, con «Películas y series», «Atajo» y «Menú» en el pliegue | — | **Hecho DU4-A** |
| Ajustes | El hueco entre el nombre y el valor de cada renglón | Un renglón | Bien |
| Decide por mí | El segundo póster y «Ver» | — | Hoja al centro; para después |
| Juegos | La segunda tarjeta de «Recientes» y «Wii»; con cinco pestañas, «Juegos» queda en el pliegue | Una fila de consolas | «Juegos» (título) a 20 pt y las secciones a 48: no alinean |

## Abierto de pie (669 × 951)

Se porta como un iPhone ancho (la ficha de una columna). Lo que se desplaza puede caer en el pliegue en cualquier momento,
así que solo cuenta lo que no se mueve:

- Inicio: la portada llena el alto; «Ver» queda al lado de la barra de pestañas y «Seguir viendo» no se ve.
- Ficha de la serie: «Continuar T2 E5» cae justo en el pliegue (y ≈ 462–518). La de la película deja ahí los datos
  (año, calificaciones).
- Control de la TV: la parte de arriba del pad cae en el pliegue; es superficie para deslizar, se tolera.
- Versión, Decide, Ajustes y Juegos: bien.

## A medio abrir (669 × 951, sobre la mesa)

- Reproductor: **antes** el video iba centrado y cruzaba el pliegue. **DU5-A:** sube al centro de la mitad de arriba.
- Control de la TV: la hoja a todo lo alto; el pad cruza el pliegue. «Control de mesa» queda pendiente (ver abajo).
- Lo demás, igual que de pie.

## Lo que se hizo

- **DU2-B** · ficha acostada en banda a dos columnas: lo que se hace termina antes del pliegue, la sinopsis empieza
  después, el arte baja (`duoHeroShare`) y las pestañas y los episodios se asoman. Comprobado con toques
  (`DuoOpenUITests.testTheTitleSplitsAtTheFold`).
- **DU4-A** · el control de la TV en la mitad derecha, del pliegue a la orilla, y lo de la izquierda se acomoda en su mitad
  y se sigue usando. El inspector del sistema no servía ahí (salía como capa que oscurecía lo de la izquierda, empezaba en
  x ≈ 412 y apartaba una franja para la hora): en el Duo va `duoHalfPanel`. El umbral `DS.Remote.panelWindowWidth` sigue
  en 1,000 y el Duo entra aparte (`duoBook`), para no cambiar la Mac ni el iPad en ventana. Comprobado con toques (`testTheRemoteTakesTheRightHalfAndTheLeftKeepsWorking`:
  abre, cambia de pestaña con el control abierto, cierra).
- **DU6-A** · cerrar mientras ves: el video sigue en la de afuera sin cortarse (2:34 → 2:44, el mismo proceso) y al abrir
  sigue en la de adentro (3:13 → 3:23). No hizo falta código. La de afuera lo enseña de pie (el simulador no la gira).
- **DU5-A, reproductor («cine de mesa»)** · a medio abrir y de pie, el video abre en la mitad de arriba (termina en
  y ≈ 404, antes del pliegue) y el panel de audio queda abajo (`capturas/medio-abierto/v/07-reproductor-despues.jpg`).
  Acostado y abierto, igual que antes. Comprobado con captura, sin prueba automática (la bisagra del simulador no se
  mueve desde XCUITest).

## Para la próxima

- DU5-A «control de mesa»: con el Duo a medio abrir, lo que suena arriba y el pad abajo. `RemoteSheet.swift` está en su tope
  de 600 renglones: hay que partirlo antes.
- Inicio acostado: portada más baja para que «Seguir viendo» se asome (como el cerrado, `aspectShortPhone`).
- De pie: «Continuar» de la serie en el pliegue.
- Juegos: el título y las secciones no alinean (20 contra 48 pt).
- En modo demostración las pestañas no cambian salvo con `-demo-free-tabs` (a propósito; las pruebas que cambian de
  pestaña lo necesitan).
