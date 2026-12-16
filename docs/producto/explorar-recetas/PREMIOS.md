# V4 · Colecciones de premios

Prototipo, corte del 16 de diciembre de 2026. No sustituye la selección actual de `design/awards.json` ni modifica las aplicaciones. Se entra desde Premios o Colecciones. Las dos rutas comparten un mismo archivo y conservan las listas y el avance actuales.

**Año y categoría** son los únicos filtros. Desde un resultado, «Más de esta categoría» abre la historia de la rama. «Ver esta edición» recupera la ceremonia. Un año sin esa categoría conserva la selección y ofrece quitarla. Para listas largas la maqueta ofrece búsqueda. El título y los créditos se leen incluso sin póster. La interfaz conserva la distinción entre entrega y estreno.

## Qué contiene la muestra

| Premio | Primera y última edición en el archivo | Etiquetas de categoría |
|---|---|---:|
| Óscar | 1929–2026 | 66 |
| Emmy | 1949–2026 | 1279 |
| Globos de Oro | 1944–2026 | 32 |
| Cannes | 1946–2026 | 135 |
| BAFTA | 1949–2026 | 52 |
| Ariel | 1946–2026 | 45 |

Son etiquetas del archivo de ganadores. Los Emmy incluyen variantes históricas de nombre. Una etiqueta no equivale a una categoría vigente. Los intervalos no implican que se haya celebrado cada año ni que el archivo sea exhaustivo. Las candidaturas quedan fuera de esta muestra. No asociar una persona o un reconocimiento técnico a una película ficticia.

## Datos y reproducción

El motor de consulta de `premios.mjs` trabaja con el contenido descomprimido de `premios.json.gz`. Cada fila conserva año de entrega, categoría, título o persona, crédito, IMDb si existe y número de ceremonia si está disponible. Para regenerar la muestra ejecutar `importar.py` desde una carpeta de trabajo aparte con Python y Beautiful Soup 4. El script lee los siguientes archivos locales y escribe en esa carpeta. Revisar cambios de cobertura antes de actualizar el archivo compartido.

- `osc.zip` de [The Oscar Award, Unanimad, CC0](https://www.kaggle.com/datasets/unanimad/the-oscar-award). Se utiliza full_data.csv, categoría canónica y marca de ganador. Las 98 ceremonias se identifican por número. Hubo dos en 1930 y la sexta se celebró en 1934. Ver [archivo de la Academia](https://www.oscars.org/oscars/ceremonies/2026).
- `cannes.zip` de [Film Awards, Piripak, CC0](https://www.kaggle.com/datasets/piripak/golden-globes-and-cannes-awards-with-imdbtmdb-ids). Se filtran ganadores de Cannes, Globos y BAFTA hasta 2026. No cubre todos los apartados televisivos.
- `arieljsonp` del [archivo de la AMACC](https://www.amacc.org.mx/historico-ariel), respuesta pública JSONP de la tabla. Se toma la ceremonia como referencia por las discrepancias de algunas filas de las ediciones 66 a 68. Respetar la pausa entre 1958 y 1972.
- `emmy.zip` de [Emmy Awards, Unanimad, CC0](https://www.kaggle.com/datasets/unanimad/emmy-awards) hasta 2019. Se complementa con los hechos de las tablas de Wikipedia en inglés de las ediciones 72 a 78 de [Primetime](https://en.wikipedia.org/wiki/77th_Primetime_Emmy_Awards) y [Creative Arts](https://en.wikipedia.org/wiki/77th_Primetime_Creative_Arts_Emmy_Awards). Guardar las páginas HTML como p72…p78 y c72…c78 respectivamente. La extracción de estos años depende del marcado. Validar los créditos y empates con la [Television Academy](https://www.televisionacademy.com/awards/nominees-winners) antes de publicar.
- Para probar las recetas y el archivo ejecutar `node --test docs/producto/explorar-recetas/*.test.mjs`. Las pruebas no requieren red.

## V1 y V3

`catalogo.mjs` contiene la muestra de 11 sellos de producción o distribución y siete servicios. Conserva los ocho estudios de Orbital y las tres entradas del primer boceto. La receta recibe nombre, identificador de arte, tono, motivo y títulos de ejemplo. Se usa abanico para servicios y un recorrido por estreno para estudios. En la maqueta se usaron los iconos de JustWatch definidos en `orbital/library/charts.py`, emblemas de Wikimedia y TMDB, y carteles de MetaHub. No son prueba de disponibilidad regional. En producción usar las fuentes de la app, verificar identidad de catálogo, mostrar alternativa sin arte y respetar la configuración de cada perfil.

La revisión pendiente incluye nombres localizados, completar IMDb, resolver créditos y enlaces ambiguos, confirmar derechos de uso de datos y arte, probar en dispositivos y mantener el orden original de las listas. Un cruce por título sin IMDb solo sirve como pista en el prototipo y no puede actualizar el historial.
