# Explorar · Recetas de portada y página interior

Prototipo de diseño P12 para iPhone. En TV se propone reutilizar selección, contexto y avance conservando el foco del mando y el mosaico completo de Explorar. Ninguna pantalla instalada cambia. Se requiere el permiso explícito de Fernando antes de retirar funciones, destinos o accesos existentes. Las omisiones del ejemplo no constituyen decisiones de retiro.

## Cómo se usa

[recetas.mjs](recetas.mjs) contiene las familias, las ediciones, los ciclos y la función que dibuja una misma portada en formato breve y extendido. [interior.css](interior.css) contiene los estilos interiores de la maqueta. Ambos se usan en la propuesta interactiva. Los textos y recursos son locales. Para llevarla al producto se deben implementar las piezas en el catálogo compartido, con texto localizado, tipos accesibles y estados de foco.

1. El origen resuelve qué títulos puede mostrar y en qué orden. El ejemplo trabaja con el [catálogo piloto](../../../tests/fixtures/motor/recorrido-piloto.json) más año y posición del recurso de imagen. La posición solo sirve para pintar. El avance se cruza por IMDb.
2. Llamar a `pagina('Años', '1998', obras, vistas)` y pasar su resultado a la función devuelta por `crearPortada`. La variante breve abre el año. La extendida abre la ficha destacada. El resto del catálogo sigue debajo. Si se marca una obra vista, la siguiente pendiente puede ocupar la portada y la anterior sigue en el año.
3. Para un nuevo año basta con que el catálogo incluya una obra de esa fecha. Se heredan década, tipografía, acento y título. Una línea en `ediciones` permite elegir texto y acento propios. Nunca rellenar un año con títulos del siguiente. En una colección, añadir su nombre, motivo e identificadores ordenados en `ciclos`.
4. Sin arte, conservar nombre y año sobre el color de la familia. Sin obras, explicar la causa y ofrecer regresar. Con pocos títulos, distinguir los vínculos a otros años o ciclos de los resultados. Los rankings y los premios conservan la procedencia y el orden de su fuente.

## Una composición por entrada

| Acceso | Primera elección | Interior |
|---|---|---|
| V1 Plataformas | Marcas | Identidad del servicio y destacada. Confirmar región antes de prometer reproducción |
| V2 Géneros | Escenas por tono | Pregunta editorial y otras miradas |
| V3 Estudios | Fotogramas de archivo | Portada de estudio y catálogo |
| V4 Premios | Galardón | Obra, categoría y año de ceremonia cuando hay datos |
| V5 Años | Década y año exacto | Tipografía de época, película pendiente, resto del año y afinidades aparte |
| V6 Temporadas | Postales | Ciclo de la ocasión y títulos afines. Conservar el calendario y la cuenta atrás actuales |
| V7 Colecciones | Repisa con progreso | Siguiente pendiente, todas, pendientes, marcar vista y deshacer |

## Inventario protegido

Mantener los once destinos de `CollectionSection`. Añadir un acceso a Colecciones en el índice y conservar su fila, título y ruta `RepisaRoute` cuando corresponda. `RepisaView` y `RepisaCollectionView` siguen siendo la referencia para premios, listas famosas, filtros, orden, agrupaciones, avance y cruces. Los tres ciclos del ejemplo se añaden como propuesta. Las listas personales de Trakt mantienen su espacio separado. La maqueta no consulta cuentas, plataformas o rankings en vivo.

Conservar la portada inclinada, muro, Decide por mí, banda, saga, momento, Para hoy, Descubre, temporada, novedades, accesos al catálogo, listas, complementos, búsqueda, progreso y acciones de ficha. Ver [mapa de decisiones anteriores](../../orbital-explorar-mapa.md). Cualquier retiro allí sugerido sigue sin autorizar.

## Comprobación

Ejecutar `node --test docs/producto/explorar-recetas/recetas.test.mjs`. Para la siguiente validación en dispositivo probar texto grande, VoiceOver, reducir movimiento, vuelta al mismo cartel, catálogo vacío, perfil sin Trakt y cambio de perfil.
