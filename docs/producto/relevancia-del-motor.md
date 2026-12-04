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
