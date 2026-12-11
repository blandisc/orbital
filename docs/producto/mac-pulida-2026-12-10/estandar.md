# «Extremadamente pulida»: el estándar de la app de Mac (10 dic 2026)

Fernando pidió una app de Mac «extremadamente pulida» en UX/UI y rendimiento, y que el estándar lo fijara yo antes de empezar.
Esto es contra lo que se compara cada pantalla y cada cambio. Una pantalla cumple solo si pasa **todos** los puntos que le tocan.

## A. Rendimiento (se mide; no a ojo)

Medido en Release con `-DMAC_DRIVE` (`MacDrive`), la Mac tranquila (carga < 6), tres rondas, mediana.

| # | Qué nota quien la usa | Medida | Meta |
|---|---|---|---|
| A1 | Nunca se congela | Trabas: el hilo de la pantalla parado más de 100 ms (vigía en `MacDrive`) en el recorrido completo | 0 de más de 250 ms; total de trabas **≥ 50 % menos** que la línea base |
| A2 | Deslizar se siente de seda | Tirones (ms atrasados por segundo) al bajar y subir cada pantalla larga | < 5 en todas, también la primera bajada |
| A3 | Cambiar de pestaña es instantáneo | Traba más larga al cambiar de pestaña | < 100 ms |
| A4 | Abrir una ficha es instantáneo | Traba más larga al abrir y cerrar una ficha | < 100 ms |
| A5 | No se come la Mac | CPU en reposo (app quieta 10 s) | < 2 % |
| A6 | No se come la memoria | Memoria tras el recorrido | sin crecer más de 15 % en una segunda vuelta |
| A7 | Las imágenes no estorban | Ninguna imagen se decodifica en el hilo de la pantalla; cada una se pide del tamaño en que se ve | 0 decodificaciones en el hilo principal |

La meta global de Fernando: **≥ 50 % mejor** en la suma de trabas + tirones del recorrido, contra la línea base de hoy.

## B. UX/UI (cada pantalla y cada pieza)

| # | Qué se revisa |
|---|---|
| B1 | **Aire:** márgenes iguales a izquierda y derecha; nada pegado a un borde ni a otra pieza; espacios de la misma familia (`DS.Space`), sin saltos raros. |
| B2 | **Alineación:** títulos, filas y pósters sobre las mismas líneas verticales; nada «casi» alineado. |
| B3 | **Jerarquía:** se sabe en un segundo qué es lo principal de la pantalla; un solo botón protagonista. |
| B4 | **Texto:** nada cortado, nada encimado, ninguna palabra sola en un renglón cuando cabe; español claro, sin mayúsculas gritadas. |
| B5 | **Ventana:** se ve bien de 1024 a 3440 de ancho; en una ventana ancha no quedan huecos tontos ni filas estiradas. |
| B6 | **Ratón y teclado:** todo lo que se puede tocar responde al puntero (realce), tiene atajo o camino en el menú, y Esc cierra lo de encima. |
| B7 | **Estados:** cargando (esqueleto, no vacío), vacío (dice qué hacer) y error (dice qué pasó y cómo seguir). |
| B8 | **Imágenes:** nítidas, sin aparecer de golpe ni parpadear; mientras cargan, un lugar del mismo tamaño (nada brinca). |
| B9 | **Coherencia:** la misma pieza se ve y se llama igual en toda la app y que en el iPhone (salvo lo que es distinto a propósito). |
| B10 | **Movimiento:** corto, con propósito y sin tirones; nada se anima solo para adornar. |

## Cómo se usa

1. Línea base: medir A antes de tocar nada.
2. Crítica: un agente revisa cada pantalla contra B y devuelve fallas con su pantalla, pieza y punto (B1…B10).
3. Arreglo: primero lo que traba (A1–A4), luego lo de B por pantalla.
4. Cierre: se vuelve a medir A y se vuelve a pasar la crítica; el informe dice qué puntos pasan y cuáles no, sin redondear.
