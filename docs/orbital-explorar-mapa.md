# Explorar · Qué se queda, qué se mueve y qué se retira

Propuesta del 16 de diciembre de 2026. Complementa el [reporte](orbital-descubrimiento-reporte.md) y el [recorrido](orbital-explorar-recorrido.md). Las 43 decisiones incluyen componentes, grupos y patrones visuales. Los cambios de pantalla quedan pendientes de decisión.

## Una misma selección, tres formas de usarla

- **X1 · iPhone.** Abrir Explorar en Hoy. Una imagen horizontal, título y una frase que permita decidir si interesa. Debajo, dos destinos con imagen, título y motivo. Desde *La llegada*, seguir **Señales** hacia *The Vast of Night* o **Tiempo** hacia *Dark*. Volver recupera la bifurcación. Si falla la primera propuesta, Mosaico y Decide por mí permanecen arriba.
- **X2 · TV.** Mantener Explorar como muro a pantalla completa. Mostrar el título enfocado y reservar las conexiones para Opciones. Volver debería recuperar cartel y posición. Hoy, categorías y Decide por mí quedan en Películas y series. Evitamos que quien usa el control recorra una portada antes de llegar al muro.
- **X3 · Atajo en ambas.** Cuando ya hay ganas de elegir, comparar hasta tres finalistas. Recuperar primero lo guardado en la sesión que cumpla los filtros. Una restricción explícita tiene prioridad sobre llenar el trío.

En el índice cada fuente conserva su catálogo. Una lista puede aportar una obra a Hoy sin exigir otra fila. Buscar, Continuar y Biblioteca conservan acceso independiente.

## Qué ya hace el código

La mezcla actual elimina copias de la misma obra antes del corte por fuente y cuenta los éxitos aunque entren por otra lista. Se conserva la excepción para catálogos escasos de [F1](producto/relevancia-del-motor.md).

El piloto interno usa [Python](../orbital/foryou/discovery.py) y [Swift](../ios/OrbitalCore/Sources/OrbitalCore/Motor+Discovery.swift). Se puede invocar sobre el mosaico filtrado mediante `discovery_choices` y `discoveryChoices`. No hay una pantalla conectada ni un servicio público nuevo.

1. Aplicar las exclusiones recibidas, incluida la ruta anterior. Con un máximo de minutos se exige duración de película o episodio. Si se solicita un servicio, la fuente debe confirmar disponibilidad regional. Una restricción sin evidencia puede dejar el resultado vacío.
2. Para abrir, favorecer menor exposición reciente y luego afinidad. En empate, favorecer una obra con conexiones elegibles. El turno estabiliza el desempate.
3. Desde una obra, buscar hasta dos temas compartidos distintos hacia títulos diferentes. Comparar los pares por exposición total, afinidad y finalmente variedad de formato. Si solo hay una conexión, mostrar una. Sin ellas, ofrecer volver o abrir el muro.
4. El [piloto de 18 obras](../tests/fixtures/motor/recorrido-piloto.json) usa temas escritos a mano. La demostración fija la primera obra y precalcula hasta cuatro saltos por recorrido. Guardar es local al ejemplo. La propuesta de trío es ilustrativa.

## Qué encontró la revisión independiente

- Al elegir cada camino por separado se perdía variedad en 225 de 1,932 casos donde era posible mezclar formatos. Se conservan dos finalistas por tema y formato para poder resolver conflictos entre ramas. Tras el ajuste, las dos corridas sintéticas de 2,000 casos cada una coincidieron en el criterio comprobado con la búsqueda exhaustiva.
- Una prueba de solapamiento de listas pasó de 47 a 28 títulos de Top en 96 lugares. Dos identificadores de una obra también podían consumir dos lugares antes del corte. Se corrigieron ambos problemas.
- Para repetir las comprobaciones permanentes, usar los [casos compartidos](../tests/fixtures/motor/caminos.json), las [pruebas Python](../tests/test_discovery.py) y las [pruebas Swift](../ios/OrbitalCore/Tests/OrbitalCoreTests/MotorDiscoveryTests.swift). Las simulaciones evalúan reglas de selección. Todavía falta observar si las personas deciden mejor.

## Siguiente prueba con catálogo real

Primero medir cuántas obras tienen cero, una o dos conexiones explicables, desglosadas por formato y disponibilidad. Comparar el catálogo elegible antes y después del corte del mosaico. El iPhone autónomo aún carece de la reserva separada de descubrimiento que usa la TV. Revisar también los estrenos futuros antes del corte y distinguir impresiones reales de carteles precargados.

Después probar el mismo catálogo con la portada actual y X1 en iPhone, manteniendo X2 en TV. Medir tiempo hasta elegir una obra nueva, sesiones que terminan sin elegir y abandonos al empezar a reproducir. Registrar por separado guardar y reproducir. Si el tiempo baja a costa de más abandonos, revisar los motivos y la selección antes de ampliar la prueba.

## Mapa por componente

### Hoy

| Código | Componente | Acción | Destino | Motivo |
|---|---|---|---|---|
| H1 | Para esta noche | Integrar | Escena de Hoy | Elijo una obra con un motivo concreto. Aprovecho la banda que ya existe. Los otros cinco carteles pasan al mosaico para que la escena tenga espacio. |
| H2 | Lo que se ve hoy | Integrar | Selección del turno | El encabezado genérico desaparece de la portada. La señal de actualidad compite con afinidad y novedad. Su catálogo completo sigue en el índice. |
| H3 | Para hoy | Integrar | Motivo de la sesión | Aprovecho ánimo y tiempo al seleccionar. No interrogo a la persona antes de mostrarle una primera opción. |
| H4 | Descubre | Integrar | Una alternativa inesperada | Uso las listas editoriales para salir de los éxitos habituales. El ciclo completo conserva acceso en Colecciones. |
| H5 | Porque viste | Integrar | Razón de la sugerencia | Solo menciono una reproducción comprobada. En pantalla compartida uso una característica de la obra para evitar exponer el historial. |
| H6 | Recomendadas para ti | Integrar | Afinidad de la primera obra | Aporta candidatas, junto con catálogo y listas. Una reproducción aislada no decide toda la sesión. |
| H7 | El momento | Integrar | Pregunta del día | Uso su contexto cuando cambia lo que elegirías. Si no hay motivo oportuno, queda libre el espacio. |
| H8 | Temporada editorial | Integrar | Especial de Hoy | Un especial vigente puede protagonizar la escena. La portada propia se conserva dentro de su colección. |

### Mosaico

| Código | Componente | Acción | Destino | Motivo |
|---|---|---|---|---|
| V1 | Muro de carteles | Conservar | Mosaico completo | La exploración libre sigue a un toque. Al enfocar aparece un motivo breve y dos caminos. Los carteles se quedan donde estaban al volver. |
| V2 | Portada inclinada | Mover | Entrada al mosaico | La conservaría como transición al abrir el muro. Pierde protagonismo en el iPhone para evitar dos portadas grandes seguidas. En TV se mantiene la entrada directa. |
| V3 | Movimiento en reposo | Conservar | Muro sin selección | La deriva se detiene al explorar. Con movimiento reducido el muro permanece quieto y la selección se distingue sin animación. |
| V4 | Pie de la obra elegida | Conservar | Debajo del foco | Mantengo título, ficha y opciones. Los caminos indican a dónde llevan y se abren a petición. Evito cubrir siempre la mitad del muro. |

### Decide por mí

| Código | Componente | Acción | Destino | Motivo |
|---|---|---|---|---|
| D1 | Decide por mí | Conservar | Acceso directo | Siempre accesible desde Explorar en el iPhone y Películas y series en TV. Conservo la función y retiro la tarjeta grande cuando ya hay un acceso visible. |
| D2 | Trío y Barajar | Conservar | Comparar finalistas | Primero rescato candidatas de la sesión. Barajar cambia propuestas sin perder las guardadas. Si solo queda una, abro su ficha. |
| D3 | Desliza y guarda | Mover | Dentro de Decide por mí | Para quien prefiere decidir una obra a la vez. Mantiene botones equivalentes al gesto y la posibilidad de deshacer. |
| D4 | Tiempo y ánimo | Conservar | Filtros rápidos | Mostraría los minutos reales de película o episodio. Si la persona marca un máximo estricto, una duración desconocida no cumple. |
| D5 | Calificación y popularidad | Mover | Más filtros | Dejo las fuentes de calificación, el mínimo y qué tan conocida es la obra a un nivel de profundidad. Así no hacen falta cinco decisiones para empezar. |
| D6 | Más filtros y fuentes | Conservar | Afinar la selección | Género, época, premios, listas e incluir vistas siguen disponibles. Cuando nada cabe indico qué condición conviene quitar. |
| D7 | Todo, Películas y Series | Conservar | Filtro compartido | Mantengo la elección al cambiar de vista. Un filtro de solo películas nunca se relaja para llenar un hueco con una serie. |

### Índice

| Código | Componente | Acción | Destino | Motivo |
|---|---|---|---|---|
| I1 | Ir a una sección | Conservar | Índice | Convierto el salto a una fila en acceso directo a su catálogo. La persona llega sin atravesar las demás recomendaciones. |
| I2 | Plataformas | Mover | Índice por servicio | Conservo el abanico de marcas y su catálogo. Estar en una lista de Netflix no demuestra disponibilidad regional. |
| I3 | Géneros | Mover | Índice por género | Mantengo navegación visual y selección múltiple en búsqueda avanzada. Desde una obra se llega al género en contexto. |
| I4 | Estudios | Mover | Índice por estudio | Los estudios y sus identidades visuales sirven cuando ya sabes qué universo quieres recorrer. |
| I5 | Años y décadas | Mover | Índice por época | La década es punto de partida. El año exacto sigue como refinamiento y como dato de la obra. |
| I6 | Premios | Mover | Índice por premio | Conservo ganadoras, categorías y años. Un premio solo ocupa la portada cuando aporta una razón pertinente. |
| I7 | Temporadas | Mover | Índice por ocasión | Los catálogos estacionales siguen consultables todo el año. Solo el especial vigente entra en Hoy. |
| I8 | Colecciones | Mover | Catálogo editorial | Mantengo listas completas, procedencia, portadas especiales y avance. Evito repetir el avance en cada recomendación. |
| I9 | Top 10 y tendencias | Mover | Popularidad | Listas completas con orden auténtico. El límite de éxitos se aplica a la mezcla del mosaico, nunca a un ranking abierto expresamente. |
| I10 | Nuevo en tus plataformas | Mover | Novedades | Distingo recién agregado, estreno y episodio nuevo. Una plataforma desconocida queda por confirmar. |
| I11 | Buscar y búsqueda avanzada | Conservar | Búsqueda directa | Buscar conserva acceso propio. Si alguien ya conoce el título, no necesita atravesar la experiencia de recomendaciones. |
| I12 | Complementos | Mover | Fuentes del índice | Cada catálogo sigue disponible cuando está instalado y permitido. Sin complementos se omite esta opción. |

### Ficha, Inicio y Biblioteca

| Código | Componente | Acción | Destino | Motivo |
|---|---|---|---|---|
| F1 | Ficha y versiones | Conservar | Abrir una obra | Conservo datos, reparto, versiones, audio y subtítulos. Añado conexiones solo cuando se puedan explicar y sin iniciar reproducción al enfocar. |
| F2 | Saga y partes pendientes | Mover | Ficha de la saga | Orden y parte siguiente junto a la obra. Si ya se empezó, también se recupera desde Inicio. La saga completa permanece en Colecciones. |
| F3 | Guardar y listas de Trakt | Conservar | Mi lista y Biblioteca | Conservo los destinos de guardado. Guardar expresa intención futura y no equivale a haber visto la obra. |
| F4 | Continuar y Retomar | Mover | Inicio | Dejo aquí lo que la persona ya empezó. Reservo la primera propuesta de descubrimiento para una obra nueva para ese perfil. |
| F5 | Llega pronto y Avísame | Mover | Calendario | Una fecha futura sirve para crear un aviso. No contamina la selección de lo que puedes ver ahora. |
| F6 | Lo que ves y progreso | Mover | Biblioteca | Actividad, año personal y avance viven con el historial. Se siguen encontrando desde el índice. |
| F7 | Descargar y Ver en la TV | Conservar | Opciones de la ficha | Mantengo acciones visibles cuando aplican. Enviar al televisor requiere confirmación de recepción antes de darlo por reproducido. |
| F8 | No me interesa | Conservar | Preferencias de la obra | Mantengo el descarte explícito con deshacer. Añado Hoy no como acción temporal, sin castigar al género. |

### Lo que retiraría

| Código | Componente | Acción | Destino | Motivo |
|---|---|---|---|---|
| R1 | Emblemas repetidos de género | Retirar | Fuera de filas editoriales | Si ya se lee Terror, un símbolo repetido compite con la película. Conservaría iconos de acciones, navegación, identidad y categorías del índice. |
| R2 | Dos encabezados con el mismo propósito | Retirar | Una razón por selección | Para pensar un rato y Para quedarte pensando solo merecen dos lugares si prometen experiencias perceptiblemente distintas. |
| R3 | Promesas sin respaldo | Retirar | Texto verificable | Una serie terminada no necesariamente cabe en un fin de semana. Cambiaría esa promesa por Series terminadas hasta verificar la duración total. |
| R4 | Fila fija por cada fuente | Retirar | Una portada y un índice | La fuente sigue alimentando el motor y conserva acceso directo en el índice. Quitaría la obligación de recorrer todas las filas para llegar a una categoría. |
