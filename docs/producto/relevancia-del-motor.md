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
