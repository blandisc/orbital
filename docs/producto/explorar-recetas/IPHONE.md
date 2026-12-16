# Qué falta para llevar Explorar al iPhone

Corte del 16 de diciembre de 2026. Plan de implementación de P12 y V1–V7. No autoriza quitar funciones. Cambiar la ubicación de una entrada no elimina el catálogo, sus controles ni las acciones de ficha.

## Lo comprobable hoy

- La app tiene portada de mosaico, Decide por mí, once destinos del índice y una repisa de Colecciones independiente con avance. La nueva portada híbrida y sus interiores se han probado como maquetas.
- El motor acepta un contexto de entrada. Cuando hay una obra elegible que comparte ese origen, presenta primero una conexión por ese motivo. La segunda usa otro motivo y otra obra. Al agotarse esa vía, se conservan las conexiones válidas. Un filtro explícito de duración, formato, plataforma o tema siempre se respeta.
- En iOS, `ParaTiModel.collectionChoices` toma las colecciones de la repisa cargada y las vistas del perfil. En TV, `collection_choices` combina los premios locales y las listas suministradas. Las claves de la repisa son `award:<id>` y `canon:<id>`. El motor no carga otras listas por red. Estas funciones internas aún no se invocan desde la ficha.
- `python3 docs/producto/explorar-recetas/indice.py` emite los grupos del archivo histórico, identificados por `category:<premio>:<categoría>` y `edition:<premio>:<año>:<número>`. No se incluye automáticamente en la app. La extracción conserva solo identificadores IMDb individuales. Para el Ariel y el Emmy completa una coincidencia única de la misma categoría, año y título de la tabla de la app. No certifica la disponibilidad ni autoriza la reproducción.
- Resultado del corte en 642 grupos con 2,986 identificadores distintos. Óscar 1,396, BAFTA 841, Cannes 904, Globos 858, Emmy 13 y Ariel 24. Hay obras compartidas entre premios. La lista de ganadores puede leerse aunque no haya una ficha verificada.

## Criterios de entrega

1. **Empezar por un recorrido completo.** Conservar la portada inclinada y Decide por mí. Desde Explorar ir a Colecciones, Óscar, categoría, edición y ficha. Ofrecer dos conexiones cuando existan. Al volver se recuperan filtro, cartel y desplazamiento. Al marcar vista o deshacer cambian los pendientes y se respeta el perfil, incluso sin conexión. No iniciar reproducción por enfocar.
2. **Catálogo.** Empaquetar un índice versionado compartido con la TV, validar identidad y metadatos, traducir categorías, distinguir ganadores y nominados y resolver faltantes de imagen y de disponibilidad regional. Generar por perfil el conjunto autorizado antes del recorte del mosaico. Evitar enviar una impresión por una imagen precargada. Separar vista, guardada, «Hoy no» y descarte permanente.
3. **Interfaz nativa.** Llevar las recetas al catálogo de componentes. V1 marcas y abanicos, V2 géneros, V3 emblemas y cronología, V4 palmarés, V5 década y año, V6 temporadas y V7 repisa y avance. Preservar los once accesos, listas personales, fuentes instaladas, opciones de búsqueda, saga, calendario y demás funciones. Verificar navegación desde iPhone independiente y con la TV.
4. **Prueba y distribución.** Aplicar [entrega de iOS](../../ios-entrega.md) antes de declarar listo. Comprobar gestos, retorno, estados vacíos, tamaños de letra, contraste, movimiento reducido, rendimiento y revisión independiente. Probar el iPhone 17 Pro de 402 puntos con iOS 27, el SE y el tamaño mayor. Verificar firma y número de compilación, instalar y comprobar con el perfil real sin modificar el historial durante las pruebas.

Para el primer recorrido medir tiempo hasta encontrar una obra nueva, abandono temprano y repeticiones. Si un mismo título aparece por dos entradas, cada una debe explicar por qué lo sugiere. Las simulaciones no prueban satisfacción.
