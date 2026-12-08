# Índice de relevancia del motor (RS-A, 3 dic 2026)

Fernando: «una cosa es que se vea bonito, otra que el motor recomiende relevante». El índice va de 0 a 100 y responde:
¿lo que Orbital te pone enfrente es lo que terminas viendo? Es aparte del sistema de diseño.

| Pieza | Peso | Cómo se mide |
|---|---|---|
| Examen con tu historial | 50 % | Se esconden tus últimos 30 días de Trakt. Con 8 títulos de antes, «Porque viste» recomienda; cuenta cuántas de sus listas (10 primeros) aciertan algo que viste o guardaste después. |
| Uso real | 30 % | En el aparato, sin mandar nada fuera: toques y plays contra lo mostrado (techo: 1 de cada 10). Desde 30 mostrados. |
| Pocos «No me interesa» | 20 % | 1 − descartes / (toques + descartes). |
| Frescura (aparte) | — | De lo que abre cada fila, cuánto no habías visto antes. |

Lo que falta no cuenta: los pesos se reparten. Código: `OrbitalCore/RelevanceIndex.swift`, `ForYou.relevance()`;
pruebas en `RelevanceIndexTests`. Al cambiar el motor, se compara el número antes y después.

**En la TV (3 dic 2026):** `orbital/foryou/relevance.py` (`score`, `backtest`, `RelevanceLog`, `run_backtest`), en
`GET /api/foryou/relevance` (el examen se recuerda un día) y `POST /api/foryou/relevance/note` («shown», «tapped», «played»,
«dismissed»; cada «No me interesa» ya cuenta solo). Pruebas en `tests/test_foryou_relevance.py`. El uso de la TV se guarda
en su estado (`relevance_log`) y no sale de ella. Para ti avisa lo que el mosaico pone al frente (sus primeras tres películas y series, como «lo que abre» en el iPhone: así los dos índices se comparan), lo que abres y lo que pones, y la banda lo que pones (`foryou.js · note`).

## Motor fresco (Fernando, 6 dic 2026)

Diagnóstico de ese día: el mosaico de la TV era 59 % Tops y tendencias, se armaba igual todos los días (sin puntaje ni
memoria de lo mostrado), la banda ciclaba cuatro ánimos y tomaba siempre los primeros cinco, «Porque viste» repetía semilla
cada cinco días y lo visto solo salía de «Decide por mí». Decisiones: FR-1 B (la memoria la lleva la TV), FR-2 A (uno de
cada cinco es descubrimiento), FR-3 B (el mosaico y la banda se renuevan por turno: mañana 5–12, tarde 12–19, noche 19–5;
lo demás, una vez al día), FR-4 A (Tops ≤ 30 %), FR-6 A (lo visto fuera del mosaico y la banda); FR-5 (tus plataformas) para
después.

**F0 · medir.** La interfaz junta lo que de verdad estuvo en pantalla en cada entrada (`core/impressions.js`: el mosaico cada
5 s como mucho, la banda, la saga y el momento cuando la mitad de su fila se ve, lo que abre «Porque viste» y los tres de
«Decide por mí») y lo manda en una petición cada minuto o al esconderse (`POST /api/foryou/impressions`). La TV lo guarda en
`%LOCALAPPDATA%\orbital\cache\impresiones.json` (nunca en state.json): `{imdb: [primera, última, veces, abierto, previa]}`,
tope 2000 títulos y 30 días, escrito agrupado a los 5 s. `GET /api/foryou/relevance` trae `motor`: por entrada, la
repetición de lo que abrió hoy contra el día anterior (Jaccard), la cobertura a 7 días y la parte de lo popular.

**F1 · arreglos** (`orbital/foryou/motor.py`, funciones puras sobre lo que ya está en caché): el cansancio (lo mostrado en
las 24 h antes de este turno pasa atrás; lo mostrado dentro del turno no reacomoda nada), Tops ≤ 30 % de los videos del
mosaico (un título tuyo que también está en un Top cuenta como Top), descubrimiento en uno de cada cinco lugares (crítica,
nuevo en tus plataformas y joyas ocultas de la reserva de «Decide por mí», lo nunca mostrado primero), ánimo de la banda
por turno sin repetir el anterior y rotación dentro del ánimo, y la semilla de «Porque viste» entre 12 sin repetir la de
los últimos 5 días.

**Batería compartida (M-A).** `tests/fixtures/motor/{turno,semilla,banda,mosaico}.json`: entrada (pool, historial,
impresiones, turno) y lo que abre cada entrada; `tests/test_motor_fixtures.py` la corre y comprueba las reglas en cada caso.
La copia Swift del iPhone debe correr los mismos JSON.

**Simulación de 14 días** con las listas reales de la TV (7 dic 2026, fijas los 14 días), antes → después: la banda, 2 → 14
conjuntos distintos (10 → 26 títulos); lo que abre el mosaico, 100 % → 4 % de repetición contra el día anterior; Tops, 62 %
→ 30 % del mosaico (54 % → 29 % de lo que abre); lo visto que aparecía, 14 → 0; títulos distintos en 7 días, 34 → 147;
semillas de «Porque viste», 5 → 10 distintas y ninguna repetida en 5 días (antes, 9 veces).

**Segunda vuelta (7 dic 2026, comentarios de la sesión del iPhone).** Para que la copia Swift dé lo mismo bit por bit:

* Desempates explícitos: `rotated` y el orden de las semillas cansadas en `pick_seed` terminan en el lugar original (Python
  ordena estable; Swift no lo garantiza).
* El tope de Tops en enteros: cabe uno más si `(tops + 1) × 10 ≤ 3 × (lugar + 1)` (`TOP_TENTHS = 3`; nada de 0.3).
* El turno con la zona, no con un desfase fijo: `turn_of(t, zona)` usa el desfase de `t` para saber la hora y el de su propio
  instante para el principio y el fin (`start`, `ends`). La noche del cambio de horario empieza a las 19:00 de antes del cambio
  y acaba a las 5:00 de después. Cuando hay TV, el turno es el de la TV: `GET /api/foryou` lo manda en `motor.turn`.
* Una sola llave por título: `motor.title_id` (Python) y `titleId` (`core/impressions.js`): el IMDb («tt…») de `meta_id`,
  `imdb` o de la clave («video:tt…»); sin IMDb, el respaldo es la clave tal cual («game:12»), igual en lo visto, lo
  descartado, `fits`, el cansancio y las impresiones. Un descubrimiento sin `meta_id` cansa igual.
* El tamaño del mosaico (`size`) no depende de la pantalla: la TV usa 96 y la pantalla solo decide cuántas se ven a la vez.
  El mosaico del iPhone solo trae películas y series (`games: []`).
* La batería: `scripts/motor_fixtures.py` arma las entradas (cada turno sale de `turn_of` real; las zonas van escritas en el
  JSON como `{id, changes: [[desde, desfase], …]}`) y cada JSON trae `about.format`. `banda.json` prueba solo `pick_mood` y
  `band_items`; lo de `entries.tonight` es de la TV (distinto a propósito, `tests/fixtures/motor-tv/tonight.json`).
* `GET /api/foryou` trae `motor`: `turn` {number, start, ends, day, slot}, `day_number` y `because` {seed, seeds_used} (la
  semilla de «Porque viste» elegida hoy y la memoria de semillas), para que el iPhone conectado use los mismos.
* FR-1 B sin conexión: `POST /api/foryou/impressions` acepta `lots` [{id, at, shown, opens, opened}]; cada lote entra una
  sola vez (la TV recuerda sus ids 30 días, a lo más 500) y contesta `merged` y `known`. Un lote viejo solo puede mover la vez
  de antes del turno (`previa`), nunca la de este: nada se reacomoda a media franja.
* El mosaico guardado no cambia bajo el dedo: al cambiar de turno se renueva al salir de Para ti o la próxima vez que vuelves
  (`motor.turn.ends`), en la TV y en el iPhone.

## Tus plataformas (FR-5 A, Fernando, 6 dic 2026)

Se marcan en Ajustes › Cuentas › Tus plataformas (la TV) y viajan por `GET/PUT /api/foryou/platforms` (el iPhone, también por
el túnel). Sin ninguna marcada, todo es igual que antes (`plataformas.json`, primer caso, y las otras cuatro baterías sin cambios).

**Dónde está un título** sale de lo que ya trae el mosaico, sin pedir nada: la marca de la lista (`brand`, o «chart:netflix»,
«jw:hbo» en `source`) y la `brand` de lo nuevo de una plataforma (`known_platforms`). Lo que no sale en ninguna lista de
plataforma no se sabe dónde está y no se toca.

**Qué baja**: lo que se sabe que está en alguna plataforma y en ninguna tuya (`away_from`), menos lo que sale en una lista
tuya (`top: false`: tu watchlist, tus listas, tu Stremio, lo que dejaste a medias).

**Por qué suave**: Orbital Ultra reproduce casi todo con tu nube (Real-Debrid, TorBox, AllDebrid) y tus complementos, así que
«no lo pagas» no es «no lo puedes ver». La señal solo reordena los Tops y el descubrimiento (`platforms_first`): lo de fuera
nunca se adelanta a lo de dentro que iba antes y, donde casi todo es de fuera, sale a lo más en uno de cada tres lugares. Nada
desaparece, el tope de Tops (30 %) y el descubrimiento (uno de cada cinco) siguen igual, y lo tuyo nunca baja.

**«Nuevo en tus plataformas»** (y su parte del descubrimiento) usa las tuyas en vez de las de la región: lo guardado trae las
de la región y se filtra al leerlo (cambiarlas no pide nada a la red). Solo Netflix, Disney+ y HBO Max lo tienen por ahora.

**Ligereza**: nada nuevo al arrancar ni en reposo; todo se calcula al armar el mosaico, sobre lo que ya está en memoria.

**Simulación de 14 días** (las listas reales del 7 dic 2026, dos aperturas al día; lo de fuera en los primeros 58 videos, sin
marcar → marcadas): Netflix + Disney+ 12,6 % → 5,4 % (lo de las tuyas 14,1 % → 20,5 %); solo HBO Max 19,6 % → 7,6 %; solo
Prime Video 20,4 % → 7,0 %; las siete, igual que sin marcar. La repetición noche a noche (4,3 %) y lo visto (0) no cambian;
los títulos distintos en 14 días bajan de 370 a 327–349 (lo de fuera sale menos).

**La banda «Para esta noche» y «Decide por mí»** (7 dic 2026; primero el iPhone, la TV igual): la misma regla suave.
`away = motor.away_in(listas, tus plataformas)` = `away_from(known_platforms(listas), plataformas, keep = lo de las listas que
no son Top)`, con las listas que ya juntó Para ti (`home.platforms_away`, de la caché del mosaico: el Top 10, las tendencias y
lo popular de cada plataforma dicen dónde está; la watchlist, tus series, las recomendadas y tus listas nunca bajan; sin el
descubrimiento). La banda: `platforms_first(fresh + rest, away)` y luego se corta a cinco (`band_items(…, away)`); el ánimo se
elige igual que antes, sin mirar plataformas. «Decide por mí»: cada revuelto (al abrir, «Otras tres» y al cambiar un filtro)
pasa por `platforms_first` antes de elegir (`decide.choose(…, arrange)`); «Desliza y guarda» sigue igual. Sin plataformas,
idéntico. Batería compartida: `tests/fixtures/motor/plataformas-banda.json` (8 casos, la escribió el iPhone; la TV la pasa tal
cual). Sin red, nada al arrancar ni en reposo: se calcula al pedir la banda o una propuesta.

Simulación de 14 días (las mismas listas reales, dos aperturas al día; el mosaico ya con tus plataformas; lo de fuera, hoy →
con la regla): **la banda**, Netflix + Disney+ 21,4 % → 12,9 % de sus cinco (abre con algo de fuera 17,9 % → 0 %); solo HBO Max
27,1 % → 15,7 % (25 % → 0 %); solo Prime Video 20,7 % → 14,3 % (25 % → 0 %); los conjuntos distintos y el ánimo de cada turno,
iguales. **Decide por mí** casi no se mueve: sin filtro, las tres primeras son lo que sigues (series a medias, nunca de fuera:
0 % antes y después); con «Película», la primera propuesta de fuera Netflix + Disney+ 8,3 % → 7,1 %, solo HBO Max 10,7 % → 8,3 %,
solo Prime Video 10,7 % → 9,5 %. Poco, porque el tiempo de la hora se revisa después del revuelto y lo de los Tops de
plataforma no trae duración (siempre «cabe»), mientras mucho de lo tuyo dura más de lo que hay; si se ordenara después de ese
filtro, la primera de fuera bajaría a 0 % (pendiente de decidir con el iPhone, que hace lo mismo).

## Los momentos del Inicio, dinámicos (MO-A, 7 dic 2026)

Antes había uno solo, escrito a mano («Tu infancia · Los clásicos de Disney»). Ahora el motor de la TV arma los posibles con
TMDB y tu Trakt (`orbital/foryou/moments.py`, sin listas escritas a mano) y elige uno por turno (mañana, tarde y noche):

- **Estudio × década** (discover de TMDB, las más votadas): Walt Disney Animation (6125; el 2 de la propuesta es Walt Disney
  Pictures, que también trae las de actores y las de Pixar), Pixar (3), Studio Ghibli (10342), DreamWorks Animation (521),
  Amblin (56) y A24 (41077). «Una década · Los clásicos de Pixar» (la década acabó hace 20 años o más) o «Lo mejor de A24».
- **Tus directores** con 3 o más vistas (de tus últimas 150 películas): «Viste 4 de sus películas · Lo que te falta de
  Christopher Nolan».
- **Tus colecciones** que no son una saga a medias (a la que le faltan 1 o 2 ya es «Para terminar la saga»): «Viste 3 de 25 ·
  La colección de James Bond».
- **El género × década que más ves** (los cinco primeros, con 3 o más vistas): «Lo que más ves · Ciencia ficción».
- **«Hace N años, por estas fechas»** (lo que viste a 7 días de hoy en otro año): «Si te gustó Interstellar», con lo que TMDB
  recomienda para ella.
- **«Tu infancia» no se arma**: necesita tu año de nacimiento y Orbital no lo tiene (ni Trakt ni Ajustes lo guardan). Queda
  solo en el respaldo de siempre, que sale sin red, sin TMDB o sin ninguno que alcance (`moments.FALLBACK`, el mismo de
  `tests/fixtures/momentos/momentos.json`).

El nombre: el porqué en turquesa (`eyebrow`), el título y, al lado, el rango de años de los que van en su fila («1991–1999»);
el título nunca repite la década ni el porqué.

**Filtro** (`motor.moment_fits`): de sus títulos con IMDb, póster y fondo, al menos 6 que no hayas visto y no más de la mitad
vistos. **Rotación** (`motor.pick_moment`): en rondas como el ánimo de la banda (cada ronda, un revuelto FNV; nunca el del
turno anterior) y, desde el lugar del turno, el primero que no se mostró en 14 días (42 turnos). Lo mostrado se sabe por las
impresiones de F0: con los títulos del momento va su llave, `moment:<id>` (entrada «moment»); lo de este turno cuenta con la
vez anterior (`previa`), así el del turno no cambia por haberse visto. Si todos se mostraron, el que lleva más sin salir.
**Sus títulos** (`motor.moment_items`): sin lo visto, por `band_items` (cansancio, revuelto del turno y FR-5 A) y a lo más 10,
puestos por año.

**Ligereza**: armar los posibles pide red, así que va en el calentamiento de Para ti (`warm`, nunca con un juego abierto) y se
guarda 24 h (`moments:v1`), servido aunque esté vencido: GET /api/foryou lo renueva en un hilo que se acaba al terminar
(ninguno en reposo, tampoco con un juego abierto). Cada título lleva su IMDb (una llamada por título, guardada 30 días) y solo
para los 16 más votados con arte de cada momento; el director y la colección de cada película vista, también 30 días. Elegir el
del turno es puro y O(n) sobre lo guardado.

**API**: `motor.moment` de GET /api/foryou = {id, eyebrow, title, span, years, items} (`items`: como los de cualquier fila;
`fallback: true` en el de siempre). El Inicio (`app/home-screen.js`) lo toma de lo de Para ti, nunca lo cambia bajo el dedo (en
su fila, el nuevo espera a la siguiente vez que se pinta el Inicio) y, al acabar el turno (`motor.turn.ends`), lo pide de
nuevo sin verse. Batería compartida: `tests/fixtures/motor/momento.json` (`tests/test_motor_fixtures.py`).

Simulación de 14 días (42 turnos, cada elegido anotado como mostrado): con 42 posibles o más, 42 distintos y ninguno repetido;
con menos, todos salen una vez antes de repetir el primero, y nunca dos turnos seguidos el mismo (6 → se repite en el turno
7; 30 → en el 31). Con lo real de la tele (sondeo por GET, sin TMDB): Miyazaki y Spielberg con 3 vistas, «Hace 5 años · Si te
gustó Spider-Man: No Way Home», 20 colecciones en tu historial (casi todas cortas o a medias) y, solo con lo popular de cada
estudio, Pixar 2000 y 2010, Ghibli 1990, DreamWorks 2010 y 2020 y A24 2020 ya alcanzan.
