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

Pendiente: correr el examen con el Trakt de Fernando (en la Mac no hay sesión de Trakt ni llave de TMDB) y llevarlo a la TV.
