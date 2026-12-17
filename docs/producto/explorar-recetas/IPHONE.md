# Qué falta para llevar Explorar al iPhone

Corte del 16 de diciembre de 2026. Plan de implementación de P12 y V1–V7. No autoriza quitar funciones. Cambiar la ubicación de una entrada no elimina el catálogo, sus controles ni las acciones de ficha.

## Lo comprobable hoy

- La app tiene portada de mosaico, Decide por mí, once destinos del índice y una repisa de Colecciones independiente con avance. El iPhone añade «Explorar por» bajo Decide por mí. Según las fuentes del perfil, abre plataformas, géneros, estudios, premios, años por década, temporadas y la repisa de Colecciones. Las fichas y los catálogos mantienen sus rutas actuales. El archivo histórico por categoría y edición sigue en la maqueta.
- El motor acepta un contexto de entrada. Cuando hay una obra elegible que comparte ese origen, presenta primero una conexión por ese motivo. La segunda usa otro motivo y otra obra. Al agotarse esa vía, se conservan las conexiones válidas. Un filtro explícito de duración, formato, plataforma o tema siempre se respeta.
- En iOS, `ParaTiModel.collectionChoices` toma las colecciones de la repisa cargada y las vistas del perfil. En TV, `collection_choices` combina los premios locales y las listas suministradas. Las claves de la repisa son `award:<id>` y `canon:<id>`. El motor no carga otras listas por red. Estas funciones internas aún no se invocan desde la ficha.
- `python3 docs/producto/explorar-recetas/indice.py` emite los grupos del archivo histórico, identificados por `category:<premio>:<categoría>` y `edition:<premio>:<año>:<número>`. No se incluye automáticamente en la app. La extracción conserva solo identificadores IMDb individuales. Para el Ariel y el Emmy completa una coincidencia única de la misma categoría, año y título de la tabla de la app. No certifica la disponibilidad ni autoriza la reproducción.
- Resultado del corte en 642 grupos con 2,986 identificadores distintos. Óscar 1,396, BAFTA 841, Cannes 904, Globos 858, Emmy 13 y Ariel 24. Hay obras compartidas entre premios. La lista de ganadores puede leerse aunque no haya una ficha verificada.

## Recetas nativas en ventana compacta

En la portada se mantiene el mosaico, seguido de Decide por mí y Explorar por. Las entradas anteriores siguen debajo. Las siete rutas están cubiertas por `ExploreDirectoryUITests` con un perfil de demostración.

Las cabeceras se componen con `DSPageHeader` y `exploreHeader`. Tres recetas comparten el margen de la cuadrícula. El emblema y el texto siempre se pueden leer sin conexión.

- **Marca** deja el logo a la izquierda y funde a la derecha una escena del estudio o del ranking seleccionado. Cambiar entre series y películas cambia también la imagen.
- **Panorámica** presenta una escena de la temporada, del premio o de la colección. Para un año se usa la misma composición con menos altura y sin emblema. En la repisa, la imagen proviene de un título que ya viste.
- **Clasificación** concentra el icono y el criterio arriba. La primera ficha visible ocupa la franja panorámica y se puede abrir. Usa el mismo número de contorno que el resto de la clasificación. Muestra el logo de la película o serie cuando coincide con su nombre en pantalla. Se conserva el título accesible y la alternativa en texto si falta el logo. El resto de la clasificación conserva sus puestos al filtrar.


- Plataformas conserva los rankings. Premios separa la estatuilla y el nombre de categoría de la lista de ganadores. Colecciones lleva a la repisa con avance. Se pueden abrir tanto las pendientes como las vistas. Las vistas llevan una marca y las pendientes conservan el color.
- Géneros y Temporadas comparten las insignias vectoriales `Discovery/cine-*` con Colecciones. Las 20 usan una retícula de 64 puntos, perfiles de metal cálido y rellenos de color. Los originales se conservan. La primera postal usa la temporada activa o la próxima según el calendario del perfil. Los demás destinos mantienen su frase. El arte anterior de `Collections` sigue disponible. Cada entrada de portada anticipa su fuente con hasta ocho carteles. Dentro de cada sección, las tiras recorren la selección completa sin repetir títulos. El gesto horizontal toma el control y tocar abre la lista. El avance se pausa fuera de pantalla, con Reducir movimiento, VoiceOver o bajo consumo. Al abrir un género, la primera película visible conserva su puesto y abre su ficha. La muestra editorial de géneros de la demo mezcla años y se presenta sin atribuirla a una clasificación anual.
- Estudios coloca la marca de TMDB sobre películas del estudio. En Premios, cada trofeo lleva detrás sus propias ganadoras. `StudioLogoPaths` recoge las ocho rutas de primera carga, verificadas en las páginas de compañía de TMDB. La respuesta de la API prevalece. Sin conexión ni caché queda el nombre.
- Años conserva la década al volver. La tira toma películas de la misma consulta del año que usa la página de destino. La demo de Trakt filtra las consultas de un año con ganadores y una muestra local de películas desde 1980. La demo no certifica disponibilidad, rankings ni la composición del catálogo real.

## Criterios de entrega

1. **Empezar por un recorrido completo.** Conservar la portada inclinada y Decide por mí. Desde Explorar ir a Colecciones, Óscar, categoría, edición y ficha. Ofrecer dos conexiones cuando existan. Al volver se recuperan filtro, cartel y desplazamiento. Al marcar vista o deshacer cambian los pendientes y se respeta el perfil, incluso sin conexión. No iniciar reproducción por enfocar.
2. **Catálogo.** Empaquetar un índice versionado compartido con la TV, validar identidad y metadatos, traducir categorías, distinguir ganadores y nominados y resolver faltantes de imagen y de disponibilidad regional. Generar por perfil el conjunto autorizado antes del recorte del mosaico. Evitar enviar una impresión por una imagen precargada. Separar vista, guardada, «Hoy no» y descarte permanente.
3. **Interfaz nativa.** Llevar las recetas al catálogo de componentes. V1 marcas y abanicos, V2 géneros, V3 emblemas y cronología, V4 palmarés, V5 década y año, V6 temporadas y V7 repisa y avance. Preservar los once accesos, listas personales, fuentes instaladas, opciones de búsqueda, saga, calendario y demás funciones. Verificar navegación desde iPhone independiente y con la TV.
4. **Prueba y distribución.** Aplicar [entrega de iOS](../../ios-entrega.md) antes de declarar listo. Comprobar gestos, retorno, estados vacíos, tamaños de letra, contraste, movimiento reducido, rendimiento y revisión independiente. Probar el iPhone 17 Pro de 402 puntos con iOS 27, el SE y el tamaño mayor. Verificar firma y número de compilación, instalar y comprobar con el perfil real sin modificar el historial durante las pruebas.

Para el primer recorrido medir tiempo hasta encontrar una obra nueva, abandono temprano y repeticiones. Si un mismo título aparece por dos entradas, cada una debe explicar por qué lo sugiere. Las simulaciones no prueban satisfacción.
