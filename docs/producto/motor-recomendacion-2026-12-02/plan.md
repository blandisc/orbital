# Motor de recomendación: funciones, universos y hora (2 dic 2026)

Propuesta para construir: https://claude.ai/artifact/7hp1mM2QHMo4prMgqnFMNe (temas, motor y 16 módulos; espera M1–M8, IA y temas) · Entradas de Orbital: https://claude.ai/artifact/8oGpspHrtqiKSacAQFzPdK (espera UX-1, AR-1, SO-2, MV-2, BA-2, además de SO, MV y BA, además de EV y PZ; GR, IA, CN y M1–M8 siguen abiertos)

## Lo que Fer decidió

**MR-A + MR-B + MR-D.**

- **MR-A, funciones con nombre:** Inicio se arma con grupos que cambian cada día. Cada grupo lleva un nombre y una línea con el porqué.
- **MR-B, tus universos:** mosaicos estilo Disney+. Cada uno abre su propia pantalla.
- **MR-D, según la hora:** entra como ingrediente de MR-A, no como pantalla aparte. De noche entre semana van cosas cortas; el fin de semana, maratones.

**El arte.** Cada universo lleva imágenes oficiales bien elegidas y unos pocos gráficos fijos encima. El formato y la receta son siempre los mismos; lo que cambia son las imágenes y el color de cada tema.

Sin decidir todavía: IA-1/IA-0, UV-A/UV-B, TV-1/TV-0.

## Cambio del 2 dic: momentos, no universos

Fer vio Marvel, Ghibli y Nolan como universos fijos y no le gustaron. Tampoco le gustó el degradado del color encima del arte: le pareció «un poquito naco». Lo que quiere es que Orbital proponga algo distinto cada vez, con inteligencia. A eso lo llamamos **momentos**:

- «Llueve en tu ciudad»: una tarde de lluvia con comedia romántica.
- «Te gusta el terror japonés».
- «Domingo en la mañana»: lo que veías de niño.
- «Cumplió años tal director»: una semana con él.
- «Martes, 22:40»: algo que cabe antes de dormir.
- «Hace diez años viste…».

**La receta Momento** es una sola pieza en el lenguaje de Orbital:

- la imagen oficial limpia, sin velo ni degradado;
- debajo o al lado, sobre la superficie de Orbital, el porqué en turquesa (`eyebrow`), el título en blanco y una línea de datos en gris;
- cuatro carteles;
- «Ver la primera» (botón blanco) y «Otro momento» (botón de relleno).

Arriba de Inicio va uno grande; «Otro momento» pasa al siguiente. Un momento visto no se repite en dos semanas.

Los disparadores son el clima, el día y la hora, una fecha (cumpleaños o aniversarios, sacados de TMDB) y tu Trakt (calificaciones, historial, lo que te falta). Las reglas puntúan; el modelo barato solo escribe el título y el porqué. MR-B (universos) queda fuera; MR-A y MR-D viven dentro de los momentos. Lo de abajo sigue valiendo para las piezas, pero sin el degradado de color.

## Cómo presentarlos: investigación y estilos E1–E5 (2 dic)

Revisamos 31 capturas oficiales de la App Store de Disney+, HBO Max y Netflix, en iPhone y Apple TV (Lazyweb no funcionó: la llave está vencida). Ninguna de las tres pinta color sobre el arte. Las cuatro cosas que las hacen verse caras:

1. la imagen es enorme y limpia;
2. el logo del título hace de título;
3. hay muy poco texto;
4. el molde se repite en todos lados.

Además, HBO Max le da a cada categoría su propia atmósfera, una imagen tenue detrás de las filas.

| Código | Estilo | Viene de |
|---|---|---|
| E1 | La página del momento tiene atmósfera: su propia imagen, desenfocada y oscura, de fondo | HBO Max, «Crime» |
| E2 | El primero, grande: el título enfocado crece a horizontal con su logo y su porqué debajo | Netflix en la TV, «Top picks» |
| E3 | La portada rota entre momentos: el destacado de Inicio, alimentado por momentos | Disney+ y HBO Max |
| E4 | Un cartel protagonista en tarjeta, con «Ver» y «Otra» | Netflix en el iPhone |
| E5 | Avances del momento, uno tras otro | Netflix, los clips |

Recomendación: E3 arriba de Inicio, E2 para las filas y E1 al abrir un momento; E4 y E5 después.

## Prototipo en las tres superficies (3 dic)

Nombres que usa Fer:

- **Orbital Consola**: la TV, en la Lenovo;
- **Orbital Móvil**: la app de iPhone;
- **Orbital Escritorio**: la Mac.

Son solo para entendernos; no se renombra nada.

Fer mandó cuatro capturas de Disney+. Lo que le gustó: los carteles grandes con el logo de la película, las bandas de un tema con su propia imagen y la portada que rota. El prototipo navegable junta todo en cinco piezas, iguales en las tres superficies:

| Código | Pieza | Viene de |
|---|---|---|
| C1 | Portada de momentos: rota y, en el Móvil, asoman los vecinos | Disney+ «Para ti» + E3 |
| C2 | Cartel grande con su logo, año y género; lo nuevo lleva la cinta turquesa | «Recomendaciones» y «Maratón» de Disney+ |
| C3 | Banda del momento: su imagen oscurecida, el porqué, el título, «Ver el momento» y sus carteles | Las bandas de La Granja y Avengers de Disney+ |
| C4 | Página del momento con atmósfera | E1 |
| C5 | Seguir viendo: horizontal, botón de reproducir y avance | Disney+ «Continuar viendo» |

Las diferencias por superficie están en la tabla del Canvas:

- **Consola:** foco blanco y flechas.
- **Móvil:** deslizar.
- **Escritorio:** puntero.

## Entradas: una receta, siete marcas (3 dic)

Fer pidió no copiar Disney+, sino tomar la idea, con Orbital en el centro. Le gustan las marcas gráficas que dicen qué pasa con un título:

- de dónde viene;
- «Guardar»;
- «Te aviso cuando llegue»;
- lo muy popular.

**La receta de la entrada:**

1. el póster limpio;
2. una sola marca sobre el arte;
3. la línea 1, con el porqué en turquesa o el estado en blanco;
4. la línea 2, que dice de dónde viene (plataforma, tu biblioteca o el cine) y el año;
5. las acciones, que aparecen al enfocar.

**Las siete marcas:**

| Código | Marca | Qué se ve |
|---|---|---|
| EN1 | Porque te gustó | Sin marca encima; el porqué va en turquesa en la línea 1 |
| EN2 | De dónde viene | El ícono y el lugar en la línea 2 |
| EN3 | Nuevo | La cinta turquesa |
| EN4 | Muy popular | El número del Top grande, al lado del cartel, en gris de adorno |
| EN5 | Llega pronto · Te aviso | El sello de fecha arriba a la izquierda y el arte un poco apagado; «Avísame» se vuelve «Te aviso», en turquesa |
| EN6 | Guardada | Una palomita en vidrio, arriba a la derecha |
| EN7 | A medias | La barra de avance y «Te faltan 40 min» |

Si aplican varias marcas, gana una sola, en este orden: a medias › llega pronto › nuevo › popular › guardada.

## Propuesta para construir (3 dic)

Fer quiere construirlo, empaquetable para que funcione en la Orbital de otra persona. La IA es opcional; el algoritmo es nuestro.

**El motor, en seis pasos:**

1. **Perfil:** sale de Trakt.
2. **Disparadores:** clima (Open-Meteo, sin llave), hora, fecha, historial.
3. **Temas posibles:** las plantillas JSON cuyo disparador se cumple traen sus candidatos.
4. **Puntaje:** con reglas.
5. **Composición:** sin módulos iguales seguidos; un tema no se repite en 14 días.
6. **La pantalla:** una lista de módulos ya llenos.

(Corregido el 3 dic: ver «El motor vive en el Móvil».) Las apps solo pintan los módulos que reciben, y uno que no conocen se lo saltan.

La IA (IA-1) solo reescribiría el título y el porqué, una vez al día; por defecto va IA-0.

**Temas T1–T14:** lluvia, antes de dormir, domingo, cumpleaños, saga incompleta, gusto profundo, porque terminaste, lo que dejaste, llega pronto, lo que ven en tu país, la de hoy, temporada del año, aniversario y música. Se armaron con las señales de sus capturas de Disney+: Simpson, Futurama, Chad Powers, Shyamalan, Shōgun, Modern Family, Mafalda y Taylor Swift.

**Módulos M1–M8**, con dos opciones cada uno:

| Módulo | Opción A | Opción B | Recomiendo |
|---|---|---|---|
| M1 Portada | Pantalla completa que rota | Tarjeta con vecinos | A |
| M2 Banda del momento | Imagen a lo ancho | Panel con lista | B |
| M3 Fila con porqué | Carteles grandes | El primero, grande | A |
| M4 Lo más visto | Números grandes | Tabla de posiciones | A |
| M5 Llega pronto | Fila con sello de fecha | Calendario de la semana | A |
| M6 Seguir viendo | Horizontal con avance | El siguiente capítulo, grande | A |
| M7 La de hoy | Cartel protagonista | Ficha editorial | A |
| M8 Una persona | Portada con su obra | Línea de tiempo | B |

## El motor vive en el Móvil (3 dic)

Fer corrigió: cualquier otra persona solo tendrá Orbital Móvil. Por eso el motor vive completo en OrbitalCore, junto a `ForYou`, que ya habla con Trakt, TMDB y Charts. Se calcula al abrir la app y una vez al día en segundo plano, se guarda en el teléfono y funciona sin internet con lo último que armó. Escritorio lo hereda gratis. Consola, que solo tiene Fer, lleva una copia en Python que usa los mismos ingredientes y pasa la misma batería de casos (CN-1).

**Se arma solo (gramática, GR-1).** Un momento combina cinco ingredientes:

- cuándo: el disparador;
- qué: la semilla (género y país, persona, década, saga, parecido a un título, capítulos cortos);
- cómo: el ajuste (corto, clásico, reciente, tarde larga);
- en qué orden: lo que más va contigo, estreno, de tranquilo a intenso, lo que te falta;
- en qué módulo: lo elige la forma del resultado.

Solo cuentan las combinaciones con al menos tres títulos buenos; con un catálogo de 48 títulos ya salen 284. Los temas T1–T14 quedan como plantillas fijas de respaldo.

**Recetas de entrada R1–R8**, cada una con sus medidas en Consola (300 px de base), Escritorio (200) y Móvil (150), y su estado activo: foco en Consola, puntero en Escritorio y mantener presionado con menú en Móvil.

| Código | Receta | Dónde se usa |
|---|---|---|
| R1 | Póster | casi todas las filas |
| R2 | Paisaje con logo | el primero de M3-B |
| R3 | Capítulo | M6 |
| R4 | Puesto | M4 |
| R5 | Estreno | M5 |
| R6 | Renglón | M2-B |
| R7 | Hito | M8-B |
| R8 | Destacada | M7 |

## Entradas de Orbital, segunda vuelta (3 dic)

Fer pidió ver solo las entradas, inspiradas en Disney+ y con sabor propio de Orbital. Cuatro rasgos las vuelven de Orbital:

- arte limpio, solo con un velo abajo para leer un logo;
- una sola marca;
- el porqué en turquesa;
- al enfocar, la hora a la que terminarías.

Estas ocho reemplazan a R1–R8:

| Código | Entrada | De Disney+ | Sabor Orbital |
|---|---|---|---|
| EN1 | Póster grande | Carteles de «Recomendaciones» | Cinta «Nuevo», «Termina a las…» al enfocar |
| EN2 | Paisaje con logo | Tarjetas horizontales con logo | Al enfocar, el logo sube y aparece el porqué |
| EN3 | Capítulo a medias | «Continuar viendo» | Minutos que faltan y «Acabas a las…» |
| EN4 | Puesto del día | Top 10 | Número gris de adorno, sube o baja |
| EN5 | Llega pronto | Estrenos con fecha | Sello de vidrio, «Avísame» → «Te aviso» |
| EN6 | Saga en órbita | Colecciones | Anillo: palomita en las vistas y anillo turquesa en la que sigue |
| EN7 | Mosaico de momento | Mosaicos de marca | Momentos en vez de marcas; el nombre va sobre la superficie, no sobre el arte |
| EN8 | Banda con atmósfera | Bandas temáticas | La imagen oscura y desenfocada, sin color agregado; una por pantalla |

## Entradas elevadas EV1–EV8 (3 dic, tercera vuelta)

Fer pidió entradas más creativas, personalizables y pulidas, vistas como las revisaría un crítico de diseño. Siete notas del crítico:

1. **Filo de luz:** borde interior de 1 px con una luz arriba y sombra de contacto, para que un póster oscuro no se pierda en el fondo.
2. **Foco con profundidad:** el marco crece 7 % y el arte de adentro un poco más. En la Consola, el resto de la fila baja de brillo.
3. **Una retícula para las marcas:** todas a la misma distancia del borde, con el mismo vidrio.
4. **Jerarquía:** la línea 1 en seminegra y la 2 en gris; números del mismo ancho.
5. **«Termina a las…»:** con luna de noche y sol de día.
6. **Avance que flota:** barra redondeada dentro del arte.
7. **Movimiento:** 240 ms, con una curva que frena suave y sin rebote; en el Móvil, la entrada se hunde al tocarla.

**Lo nuevo de cada entrada:**

| Entrada | Qué cambia |
|---|---|
| EV1 | Escenario y cinta cosida |
| EV2 | El logo sube y aparece un avance en silencio (en el Móvil, solo con wifi) |
| EV3 | Fotograma del capítulo en vez del arte de la serie (Futurama ahora usa su escena de T4 E3) y «Después: T4 E4» |
| EV4 | Número de contorno que se rellena al enfocar |
| EV5 | Sello con el día de la semana, cuenta atrás y una campana turquesa al pedir aviso |
| EV6 | Una órbita punteada une los anillos de la saga |
| EV7 | Dato vivo: clima, hora o día |
| EV8 | Cifras del momento y puntos de avance |

El panel «Personaliza» prende y apaga partes de la receta: tamaño, hora de término, porqué, marcas, esquinas y el foco que se mueve solo. Recomiendo PZ-1: que en Ajustes de cada persona solo aparezcan el tamaño y la hora de término.

## Las tres con mundo propio: SO, MV y BA (3 dic, cuarta vuelta)

Fer quiere más pulidas, y con arte, las tres entradas que no son genéricas. Las demás quedan como están.

**SO · Saga en órbita.** Es una pieza grande arriba de Inicio.

- El fondo es el arte de la película que sigue (Glass), oscurecido solo donde va el texto, con su logo.
- Los tres pósters van sobre una elipse. El tramo ya recorrido va punteado en turquesa.
- La que sigue palpita con un halo lento; las ya vistas se ven apagadas y con palomita.
- Abajo dice cuánto llevas de la saga («3 h 43 de 5 h 52») y a qué hora terminas.
- En el Móvil, el arte va arriba y la órbita debajo.

**MV · Mosaico de momento vivo.**

- Si llueve de verdad, el mosaico llueve.
- Tres pósters en abanico muestran lo que trae adentro.
- Un dato vivo en vidrio, con un punto turquesa cuando «está pasando ahora».

**BA · Banda con atmósfera.**

- La luz de fondo es el fotograma de la película enfocada y cambia al moverte.
- La enfocada se abre a paisaje, con su logo, «Ver» y la hora de término.
- Encabezado editorial con cifras y puntos de avance.

Recomendaciones:

- **SO-1:** solo cuando te falten una o dos películas.
- **MV-1:** la lluvia solo con lluvia real.
- **BA-1:** una banda por pantalla.

## SO, MV y BA con lupa (3 dic, quinta vuelta)

Crítica exigente: no decir dos veces (el logo es el título), nada decorativo sin dato (la órbita mide el largo de cada película), solo se mueve lo enfocado (sin halo que late; lluvia solo en el momento enfocado), una sola señal de «ya lo viste» (línea clara bajo el arte), foco con aro blanco, oscurecido en curva suave, filo de luz de 1 px en cada imagen, números alineados con la unidad más tenue.

| Código | Recomendación |
|---|---|
| UX-1 | Una sola señal de «ya lo viste» en toda la app |
| AR-1 | Foco con aro blanco en las tres apps |
| SO-2 | La órbita mide el largo de cada película |
| MV-2 | Lluvia solo en el momento enfocado y con lluvia real; sin abanico de pósters |
| BA-2 | Conteo con números («2 de 5 vistas») |

## Las ocho entradas con la lupa aplicada (3 dic, sexta vuelta)

Fer pidió no construir la órbita: la saga pasa a mosaico (EN6, Saga en mosaico: la que sigue en grande con su logo, las vistas en chico con su línea, «2 de 3 vistas»). Las ocho entradas EN1–EN8 quedan con las reglas de la vuelta anterior aplicadas: logo como título, una sola señal de «ya lo viste», foco con aro blanco, solo se mueve lo enfocado, oscurecido suave, filo de luz, números alineados. Espera SM-1, UX-1, AR-1, MV-2, BA-2 y EN-8 (recomendadas). SO-2 queda descartada.

## Fer decidió y dónde van (3 dic, séptima vuelta)

Fer: fuera el Mosaico de momento vivo (EN7) y con él la lluvia; las otras siete aprobadas con la lupa (UX-1, AR-1, SM-1, BA-2). «Pon de acuerdo a tu recomendación… vamos a construirlas».

LU-1, por papel:
- **Inicio** (seguir): portada de siempre; EN3 en «Seguir viendo» con fotograma del capítulo; EN6 saga en mosaico solo si faltan 1 o 2; EN2 en «Porque viste…»; canales; EN4 en el Top 10.
- **Para ti** (descubrir, casa del motor): EN1 póster grande, EN8 banda con atmósfera (una por pantalla), más EN2 y EN1 que arma el motor.
- **Explorar** (lo de todos): EN5 Llega pronto con «Avísame»; EN4 en «Lo más popular hoy».
- La Consola, igual en su Inicio, Para ti y búsqueda.

NV-A (Fer, 3 dic): «Nuevo» en EN1 se queda con el listón de la esquina en las dos apps, sin vidrio.

BM-1: en el Móvil la Banda pone la película enfocada grande arriba (16:9, logo, «Ver», termina a las…) y los cinco pósters chicos abajo para pasar con el pulgar.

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
  imagen: auto | <ruta elegida a mano>
  logo: tmdb
```

## Recetas de arte: imágenes elegidas, no generadas (corrección de Fer, 2 dic)

**No se genera arte.** El sistema busca las imágenes oficiales más bonitas: los fondos y logos de TMDB y fanart.tv. Encima van unos pocos gráficos fijos, y siempre son los mismos.

**Cómo elige la imagen, con reglas y sin intervención:**

- fondo sin texto (en TMDB, el idioma vacío);
- al menos 1920 px de ancho;
- el más votado;
- que no sea muy brillante ni tenga mucho detalle donde va el logo;
- una sola imagen por título dentro del mismo universo, para que no se repita.

**Los gráficos de la receta (iguales en todos los universos):**

1. un degradado con el color del universo, sacado de la imagen y con el contraste comprobado;
2. el logo oficial del universo o del título, abajo a la izquierda;
3. en algunas recetas, un número grande o una cifra («6 de 12», el Top 10);
4. grano fino y viñeta suaves.

| Formato | Con qué se llena | Dónde |
|---|---|---|
| Portada | Fondo del título más fuerte del universo + degradado + logo | P1 |
| Mosaico | Fondo recortado + color del universo + logo | P5 |
| Filas del universo | Carteles normales sobre el color del universo | P2 |

Cada universo se siente distinto por su color, sus imágenes y su logo. Lo que se repite es el molde. Los universos fijos pueden tener una imagen elegida a mano en su ficha, que tiene prioridad sobre la automática.

## Siguientes pasos

1. Fer decide IA, UV y TV.
2. Maqueta en el Canvas de Marvel, Ghibli y Nolan con imágenes reales de TMDB y los gráficos, para aprobar el estilo.
3. Agregar P5 y P6 al catálogo de las dos apps, con su regla y su prueba.
4. Hacer el motor de recetas con interruptores.
