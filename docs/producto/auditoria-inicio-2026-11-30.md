# Inicio del iPhone contra el sistema base (30 nov 2026)

Fernando pidió (30 nov 2026): «dale una auditoría a la pantalla de inicio con las reglas de diseño de interoperabilidad».
Reglas: `interoperabilidad/docs/sistema-base/` (guía UXPeak con códigos y las decisiones D2-B, D3-B, X1-B) y el revisor
SB-1…SB-4. Solo lectura: no se cambió nada.

El revisor automático (`tools/sistema-base/revisar.py`) no encuentra nada en Inicio: cero botones a secas, espacios fuera de
escala, letra de menos de 12 o toques de menos de 44. Lo de abajo es lo que una prueba no ve; cada línea se revisó en el código.

| Código | Regla | Qué nota quien usa la app | Dónde | Peso | Arreglo |
|---|---|---|---|---|---|
| IN-1 | B4 (pocos tamaños, bien distintos) | Unos seis tamaños de letra; 22 y 20, y 13 y 12, casi no se distinguen | `Design/Tokens.swift:263-279` | media | Juntar 12 con 13; 22 contra 20 es la regla de encabezados en dos niveles (decidida) |
| IN-2 | B2 (el borde de una tarjeta lleva al menos su hueco mayor) | iPad y Mac: el panel de la derecha deja 24 entre bloques y solo 16 a su orilla; se ve apretado | `Screens/HomeBoard.swift:51,67` | media | Orilla a 24, o huecos a 16 |
| IN-3 | B1 · D3-B (escala de espacios) | No se nota: «Seguir viendo» se encima 44 sobre la portada, fuera de la escala | `Design/Tokens+Home.swift:44` | baja | 48, o anotarlo como excepción |
| IN-4 | C4 · P2 (el vacío da un primer paso) | Inicio vacío dice «Todavía nada» y qué aparecerá, pero sin botón | `Screens/HomeView.swift:165` | baja | Botón «Explorar títulos» |
| IN-5 | P2 (sin callejones) | Top 10 de un servicio sin ranking: «Hoy no hay ranking de este servicio.» y ahí se queda | `Screens/HomeTopTen.swift:72` | baja | Ofrecer otro servicio que sí tenga |
| IN-6 | B12 (movimiento corto, solo posición y transparencia) | La placa «Hoy» late creciendo; el arte de Canales se acerca despacio (~14 s). Respetan «Reducir movimiento» | `HomeTimeline.swift:99-101`, `HomeChannels.swift:98` | baja | Latido → fundido; el de Canales parece buscado: anotarlo como excepción |
| IN-7 | V2 (lo concreto gana) | El porqué de la portada a veces es vago: «Lo más popular», «Destacado» | `Screens/HomeHeroSlide.swift:65-68` | baja | Decir de dónde («Lo más visto esta semana en Trakt») |
| IN-8 | V1 (verbo y objeto) | «Tus canales» cierra con «Listo» (costumbre de iOS) | `Screens/HomeChannels.swift:193` | duda | Dejarlo |
| IN-9 | P1 (la guía al día) | Solo la guía: describe un Inicio viejo («Continuar · Descargar · Más», pestañas «Ver» y «Descargas») | `docs/ios-interfaz.md:22,32` | baja | Reescribir §2–3 |

## Decidido a propósito (no son hallazgos)

Texto sobre el arte en la portada y en Canales (con velo); «Decide por mí» grande y con brillo turquesa; encabezados en
dos niveles (22 y 20); filtro en la portada (HB1-B); el encabezado en el renglón de la hora en el Duo (LD2-B); el destacado
de la TV solo con el año (11 nov).

## Lo que ya cumple

- Todos los espacios salen de `DS.Space` (escala D3-B); los títulos de sección, 32 arriba y 8 abajo.
- Negrita solo en placas y en el número del Top 10; los títulos van en seminegrita (D2-B).
- Quitar algo se hace al momento con «Deshacer», sin «¿seguro?» (C3).
- Sin internet ofrece «Tus descargas» y «Reintentar»; mientras carga se ve la forma de lo que viene (C5, C9).
- El control y tu foto se tocan en 44 aunque se dibujen más chicos; todo el movimiento se apaga con «Reducir movimiento».

## Una pregunta abierta (sin cambio recomendado)

DI1 · ¿Qué ves primero al abrir Inicio? Hoy, el destacado, con «Seguir viendo» encimado en su borde (en oscuro se ve sin
bajar; en claro queda más abajo). La TV abre con lo tuyo. Recomendación: dejarlo; en claro, revisarlo aparte.
