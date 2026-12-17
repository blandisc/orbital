# RETOMAR ORBITAL · Explorar · 16 de diciembre de 2026

## Para continuar con Opus, Codex u otro modelo

> Retoma Orbital en ~/code/orbital. Lee primero ~/code/interoperabilidad/AGENTS.md y forma-de-trabajar.md, después AGENTS.md, CLAUDE.md y RETOMAR-ORBITAL.md del proyecto. Verifica el estado real con Git y el iPhone. Continúa desde los pendientes de Explorar, empezando por lo que falte comprobar de botones, logos, plataformas y duplicados. Ejecuta y verifica los cambios. Conserva las funciones y pide permiso explícito antes de quitar alguna. Usa un revisor independiente para motor y diseño. Instala la última versión verificada en mi iPhone sin desinstalar la anterior. Respóndeme en español breve.

## Punto de corte

- Último cambio de la app de esta sesión en main, `55e7a8dc3`, compilación 4055, Release Ultra. Los commits de documentación posteriores no cambian el binario. Consulta `git status -sb` y `git log` antes de modificar. El AGENTS.md local sin seguimiento ya existía y no forma parte de la entrega.
- Instalación verificada el 16 de diciembre de 2026 en el iPhone Duo de Fernando. devicectl confirmó Orbital 1.0 (4055), mx.iracheta.orbital. Se archivaron 12 dSYM. No desinstalar ni borrar sus datos. Consultar docs/ios-entrega.md. Las pruebas de interacción se hicieron en simulador.
- Entrega cerrada y trabajo pausado hasta que Fernando pida continuar.

## Decisiones vigentes

Fernando quiere que el motor haga descubrimientos que no estén ya en portada. Mosaico completo arriba, Decide por mí, las siete entradas y Colecciones con profundidad. Conservar lo existente. Lenguaje Proyección, arte pertinente a cada destino, animación sutil, controles propios, simetría y espacio. En imágenes destacadas usar logos. Para Interestelar hay un rótulo vectorial propio en español. En otras escenas se busca el logo compatible, luego el local de TMDB, el original y finalmente el póster. VoiceOver y los renglones para comparar conservan el nombre accesible. Los diseños que históricamente planteaban reemplazar toda la portada no son la opción elegida.

- `830f29381` y siguientes. Motor+Journey.swift, ParaTiModel+Journey.swift y JourneySignals.swift. En la carga local se recuperan hasta 48 candidatas fuera del mosaico. Temas, géneros, décadas y vínculos de colecciones. Tres a seis propuestas y hasta dos caminos. Volver conserva foco. Hoy no con deshacer, otra selección, hasta tres finalistas y conexión con Decide por mí. Tabla bilingüe design/caminos.json y copia en ios/App/Resources, protegidas por prueba de igualdad. TV en orbital/foryou/journey.py, entries.py, home.py y opciones del mosaico web.
- `bc65603ba`. Reexposición, vistos locales en Decide y descartes de TV. Se corrigieron también años de muestra. Las señales se conservan en memoria del proceso como máximo siete días. Excluyen reproducción privada. No hay evaluación longitudinal completada ni evidencia de que las recomendaciones hayan mejorado en uso real.
- `52b7d37bf` y `55e7a8dc3`. En teléfono, el botón junto a Explorar por alterna portadas y carruseles en un único lugar. El índice abre el destino. Se conservan los carruseles en ancho amplio. Alias de servicio y obras se deduplican en PlatformHub, ShelfPlan y ParaTiModel. El primer resultado de plataforma abre su ficha con su logo y conserva su puesto sin repetirse debajo. Botones de finalista y mezcla dibujados en Discovery, comparación y menú ajustados. SceneMark vive en Screens/JourneyBand.swift para mantener separadas las piezas de diseño del estado de la app.
- Leer docs/orbital-explorar.md, docs/orbital-explorar-recorrido.md, docs/orbital-explorar-mapa.md, docs/orbital-descubrimiento-reporte.md, docs/ios-interfaz.md, docs/ios-proyeccion.md y docs/producto/paridad-registro.md. Las propuestas anteriores son contexto histórico.

## Validación y siguientes pasos

- Pasaron 526 pruebas web, 185 de Python sobre motor y fuentes, Ruff de los módulos cambiados, tres pruebas de humo en Chrome y un recorrido de demostración por opciones del mosaico hasta la ficha y regreso. La TV física no se probó. No operar la consola real desde la demo.
- En simuladores se probaron las interacciones de JourneyUITests en SE, 17 Pro y Duo en sucesivas iteraciones. El recorrido de ExploreDirectoryUITests abre las siete entradas, filtros de Netflix, 1998, San Valentín, Acción, Óscar y regreso. Para repetir, generar el proyecto con XcodeGen en ios/App y usar el esquema Orbital, la ruta /tmp/dd-orbital y un simulador de Orbital a la vez. Máximo dos compilaciones Xcode simultáneas en la Mac. Apagar solo el simulador propio.
- Pasaron 2,820 de 2,820 pruebas Swift. En 17 Pro pasaron el recorrido de las siete entradas y JourneyUITests antes del último ajuste de alineación. En SE pasó JourneyUITests con la geometría final de botones. Duo se probó en una iteración previa. Persisten advertencias de compilación preexistentes, entre ellas Buttons.swift:243.
- Siguiente sesión. Revisar el espacio de Comparar con tres obras y texto grande, logos con red lenta, tarjetas de plataformas, control de vista y saltos del índice, y alias de servicios con el perfil real. Revisar repetición entre primeras posiciones de filas sin alterar rankings oficiales ni confundir pertenencia a varias categorías con duplicación.
- Quedan la evaluación de dos semanas de tiempo hasta reproducir, diez minutos efectivos y guardados reproducidos, la cobertura editorial y la prueba en TV física. Acordar cómo medir a través de reinicios antes de persistir señales personales. No dar por probado un beneficio solo porque pasan las pruebas de software.
