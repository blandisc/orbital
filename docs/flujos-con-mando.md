# Flujos de Orbital con el mando

Auditoría de todo lo que una persona puede hacer, y si se puede hacer **solo con el mando**
(GameSir o los controles de la Legion Go) sin soltarlo ni toparse con una ventana que no responde.

✅ con el mando · ⚠️ con el mando, con una salvedad · ❌ necesita teclado, ratón o pantalla táctil

Con prueba de humo en un navegador de verdad (F11, 10 nov 2026, `tests/smoke/test_ui_flows.py`): ☰ llega a cada entrada del
menú y da la vuelta; Inicio → la ficha → B regresa con el foco en la misma tarjeta; Buscar escribe, RT salta a los resultados
y A abre lo elegido; ↑ llega a las pestañas de Películas y series y → cambia de pestaña. Desde el 11 nov (R3) también con comportamiento en vez de buscar texto en el código (`tests/smoke/test_behavior.py`): lo que salió de ☰ se abre con ↑ ▶ A desde los íconos de Películas y series y B vuelve al mismo ícono (y con un clic); X en Explorar abre Decide, ↑ y A en «Desliza y guarda» abren el mazo y B regresa a Decide; Buscar escribe con el mando, filtra en vivo y → / ← entran y salen de los resultados.

**El foco nunca se pierde** (R3-5, 11 nov 2026, `tests/smoke/test_focus.py`): 300 botones al azar con semilla fija desde cada
pantalla, y después de cada uno hay exactamente una cosa enfocada, a la vista y sin nada encima. Cómo decide cada pantalla
adónde va el foco (fila y columna, espacial o su propio `handle`): `docs/sistema-de-diseno.md` § 5.

## Arrancar y navegar

| Flujo | Cómo | Estado |
|---|---|---|
| Encender la Legion Go y llegar a Orbital | Acceso directo de inicio (`pythonw -m orbital`) | ✅ |
| Moverse entre juegos y filas | D-pad / stick; LT/RT saltan de 5 en 5 | ✅ |
| Cambiar de sección (Para ti, Inicio, Juegos, Películas y series, TV en vivo) | LB / RB (también en TV en vivo: las categorías se cambian con LT / RT o con ↑↓ en su lista) | ✅ |
| Buscar juegos, películas y series desde cualquier lugar | Vista (⧉) o la píldora "Buscar". Teclado alfabético de 7 columnas (empieza en la A; los números debajo): A escribe, X borra, Y espacio, **B vuelve**; Borrar todo (se vuelve Deshacer), Dictar y Buscar (RT); sin tecla «Atrás» (desde el 11 nov: repetía B/Esc, que está en el pie y se toca). Con la caja vacía, tus búsquedas recientes, Seguir viendo, Tus juegos y Por género (A en un género abre su lista). → desde la orilla del teclado pasa a los resultados, en la cuadrícula de una lista por grupo: En tu consola (juegos y apps), Películas, Series. Con un teclado físico se escribe directo | ✅ |
| Películas y series | Abre en "Seguir viendo" ("T8 E23 · quedan 10 min"; A pone el episodio en el que ibas, directo; Y → Ver la ficha o Quitar de Seguir viendo); los catálogos debajo abren la ficha | ✅ |
| Inicio | "A continuación": una sola fila con tus juegos, películas y series juntos, por lo último que usaste, una vez cada cosa (P4, 10 nov: ya no hay «Seguir viendo» aparte en Inicio; lo que tienes a medias y no cupo entre lo último va al final); lo que está abierto va primero con la píldora "Abierto"; A sigue donde ibas. Debajo, «Mi lista» (A abre la ficha; Y › Quitar de Mi lista) y «Tus consolas» (A entra; X sigue el último juego). ↑↓ o LT/RT pasan de fila y vuelven a donde ibas en cada una; lo de arriba enseña lo enfocado. Con el dedo, arrastrar sube las filas; con el mouse, la rueda | ✅ (nuevo) |
| Volver al inicio | B | ✅ |
| Cada fila recuerda su último juego | automático | ✅ |
| Llegar al final de una fila | la tarjeta rebota y el mando vibra | ✅ |
| Mantener la cruceta o el stick | Repite y, tras un momento, acelera; el rebote y la vibración del final de la fila solo en la pulsación. El stick usa el eje dominante (nunca fila y columna a la vez) | ✅ |
| Menús dentro de menús (☰ → Apagar, Ajustes…) | B regresa un nivel; la ruta se ve arriba del menú (Orbital › Ajustes) | ✅ |
| Si la ventana de Orbital se cierra sola | se reabre (máx. 3 veces por minuto) | ✅ |

## Jugar

| Flujo | Cómo | Estado |
|---|---|---|
| Abrir un juego | A (la portada vuela a "Abriendo", el mando vibra) | ✅ |
| Abrir con el emulador alternativo (Ryujinx/Eden) | X | ✅ |
| Usar siempre otro emulador, favorito, ocultar | Y → menú lateral | ✅ |
| Ir a Orbital sin cerrar el juego | Home (solo, al soltarlo); en los controles de la Legion, un toque de Start + Select (8 nov: Legion L dejó de llegar con Legion Space 1.4) | ✅ |
| Volver al juego desde Orbital | Home, Legion L, o A sobre el juego ("Continuar") | ✅ |
| Juego olvidado en pausa | Aviso 10 min antes de cerrarlo solo | ✅ (nuevo) |
| Cerrar el juego | GameSir: mantener LB + RB + Select 1,5 s (barra encima del juego, cierre inmediato; antes Start + Select + Home, que chocaba con los combos del propio GameSir —Start + Select cambia de modo, Home + Start reinicia sus ajustes— y con la Vista de tareas que Windows abre al mantener Home desde 2026-10-18). Otros mandos: Start + Select + Home. Controles de la Legion Go: mantener Start + Select 1,5 s (no tienen Home ni cambio de modo) o Legion L dos veces seguidas. Ninguno choca con el cambio de modo del GameSir (Start+Select o Home sostenidos) | ✅ |
| Cerrar desde Orbital | ☰ → Cerrar… o Y → Cerrar (pide confirmación) | ✅ |
| El juego se cierra solo | Orbital vuelve al frente con el tiempo jugado | ✅ |
| Juego de Steam | A lo abre; el atajo de cerrar (GameSir: LB + RB + Select) lo cierra si está al frente | ⚠️ Steam puede mostrar sus propios avisos (sincronización en la nube, actualizaciones); se manejan con el mando en Steam, no en Orbital |

## Entrar y salir de un juego: todos los casos

Lo que Orbital hace en cada situación. La regla: **Orbital solo se pone al frente cuando el juego
de verdad terminó**, y nunca le quita el foco a otra cosa que estés usando.

| Situación | Qué pasa | Estado |
|---|---|---|
| Abres un juego de un emulador | Orbital se queda ENCIMA desde antes de abrir el emulador (nunca se asoma). Pantalla de carga: la portada en órbita sobre el arte del juego (difuminado mientras llega el nítido; sin arte, las estrellas de la marca y la inicial del título). Cada imagen entra ya decodificada, nunca a medias; si tarda de más, dice «Está tardando más de lo normal». Cuando el juego está listo **y en pantalla completa** (espera hasta 4 s a que deje de cambiar de tamaño), salto a velocidad luz y Orbital se funde sobre el juego: sin brincos. B la salta | ✅ (nuevo) |
| Abres otra cosa con un juego abierto | Te pregunta "¿Cerrar X?": "Volver a X" (primero) o "Cerrar y abrir". Un video se cierra sin preguntar (su avance queda guardado) | ✅ (nuevo) |
| Dejas un video en pausa | A los 15 min se cierra solo; sigues donde te quedaste (`sessions.video_idle_minutes`) | ✅ (nuevo) |
| Dejas un juego congelado (saliste con Home) | A la hora se cierra solo y te avisa; lo no guardado se pierde (`sessions.game_idle_minutes`, 0 = nunca) | ✅ (nuevo) |
| Abres un juego y su ventana aparece detrás de Orbital (Windows lo hace a veces) | Orbital se la pasa al frente en cuanto existe, solo si Orbital sigue al frente | ✅ (nuevo) |
| El emulador se relanza a sí mismo al arrancar (xemu) | Orbital sigue al proceso nuevo; no sale encima del juego | ✅ (nuevo; antes salía a los 2 s) |
| Un lanzador abre el juego y se cierra (`launch-eden.cmd`, lanzadores propios) | Orbital sigue al juego, no al lanzador | ✅ (nuevo) |
| El juego se cierra normal (menú del juego, el atajo de cerrar, Legion L ×2, "cierra el juego") | Orbital al frente, con el tiempo jugado y la tarjeta enfocada | ✅ |
| El juego truena | Igual que cerrarse: Orbital al frente con "De vuelta de…" | ✅ |
| El juego se cierra solo a los pocos segundos | "X se cerró enseguida" como error (revisa ROM, firmware, claves), no "De vuelta de…" | ✅ (nuevo) |
| El emulador no está (lo moviste o desinstalaste) | Mensaje claro y, si hay otro emulador, "Abrir con …" en el mismo momento | ✅ (nuevo) |
| A sobre un juego que ya se cerró por su cuenta | "No encuentro la ventana de X" (antes A no hacía nada) | ✅ (nuevo) |
| Home en el juego | Orbital al frente; el emulador se congela (un video se pausa) | ✅ |
| Home otra vez, Legion L o A en "Continuar" | De vuelta al juego, descongelado | ✅ |
| Vuelves al juego por tu cuenta (Alt+Tab, toque) | Se descongela solo | ✅ |
| Orbital se cierra de golpe con un juego congelado | Al volver a abrir, lo descongela | ✅ |
| Cerrar un juego que siguió en otro proceso | Cierra ese proceso, no el lanzador que ya no existe | ✅ (nuevo) |
| Abres desde ES-DE o Steam (no desde Orbital) | Home lleva a Orbital y regresa; el atajo de cerrar lo cierra si está al frente | ✅ |
| Un aviso de Windows o de Steam sale encima | Orbital no compite por el foco; Home sigue funcionando | ⚠️ el aviso se maneja con el mando en su app |

## Multimedia y apps

| Flujo | Cómo | Estado |
|---|---|---|
| Abrir Stremio / YouTube / ES-DE / Big Picture | A | ✅ |
| Guardado, Colecciones y Filtro avanzado (D5-A, 10 nov: ya no están en ☰) | En Películas y series, junto a «Todo · Películas · Series»: ↑ desde la primera fila, ▶ hasta el ícono (marcador, trofeo, deslizadores; al enfocarlo dice su nombre y el pie «A Guardado») y A. Al cerrar (B), el foco vuelve a ese mismo ícono (R2-9). Con el mouse, clic en el ícono (al pasar el puntero dice su nombre); con el dedo, tocarlo. Guardado: En Mi lista · Viendo · Vistas · Las dejé; las que no ves hace seis meses van al final de Viendo y ☰ pregunta «¿Las dejaste?»; tus listas, en ☰ («Tus 3 listas están en Menú»); «Editar» a la derecha del encabezado | ✅ (nuevo) |
| Decide por mí y su mazo «Desliza y guarda» (D5-A: una sola entrada) | En Explorar, X (también con el mosaico quieto; el pie dice «X Decide por mí» y se pica). Adentro, arriba, «Elige entre tres · Desliza y guarda» (R2-7: el mazo es la segunda pestaña, con el mismo encabezado «Decide por mí»): ↑ y A en «Desliza y guarda», o E / RB, abre el mazo; en el mazo, B, Q / LB o tocar «Elige entre tres» regresa a la primera pestaña como la dejaste (no a Explorar). Las teclas ← ↑ → van centradas bajo ✕ ★ ♥, con su nombre; en el mazo las flechas deciden, no mueven: lo enfocado es la carta de arriba (R3-5). Con el dedo, el botón «Decide por mí» abajo a la izquierda de Explorar | ✅ (nuevo) |
| Ver una película o episodio | La ficha: "Continuar T3 E5 · quedan 22 min" o "Ver" con el foco, "Desde el principio", reparto y dirección; en series, la ficha abre en el «Continuar T1 E3» (o «Ver T1 E3») blanco, con su versión al lado, y ↓ baja a los episodios (y más abajo a Reparto, Más como esto, Reseñas y «Detalles», que enfocada se marca entera con una placa de vidrio, R3-5), que abren en el que ibas (vistos con ✓, el que sigue con ▶, a medias con su barra, por estrenar con su fecha; R2, 11 nov). A arranca directo con la fuente recomendada (pantalla de carga con fases: Buscando dónde verlo → Conectando · 1080p · Al instante) | ✅ |
| Qué hay disponible | La ficha busca las fuentes al abrirse y lo dice antes de elegir: "4K · Dolby Vision · Atmos · Inglés, Español · Al instante" (y Ver arranca casi al instante) | ✅ (nuevo) |
| Episodios vistos | Los ✓ salen de tu cuenta de Stremio; terminar un episodio en Orbital lo marca también allá | ✅ (nuevo) |
| Cambiar de temporada | En la ficha: LB/RB (desde los botones baja a los episodios para que se vea el cambio); LT/RT saltan de 5 en 5 en series largas | ✅ (nuevo) |
| Mi lista y tráiler | En la ficha, o desde la tarjeta con Y → Añadir/Quitar de Mi lista: ★ añade o quita de Mi lista (tu biblioteca de Stremio, fila propia en Películas y series); el tráiler se ve dentro de Orbital, en su reproductor (pantalla de carga, A pausa, ◀ ▶ adelanta, B mantenido sale y vuelve a la ficha; doblado a tu idioma si YouTube lo trae). Los botones secundarios son ícono hasta que los enfocas | ✅ (nuevo) |
| Enviar al iPhone | Y en el reproductor (Más › iPhone), en la ficha (un solo botón «Al iPhone» con el ícono del teléfono, que abre «Enviar al iPhone» y «Descargar en el iPhone»; R2) o con Y sobre un video de Seguir viendo: «Enviar al iPhone» lo deja para abrir allá (tarjeta «Desde la TV» en Inicio). Solo aparece con un iPhone conectado; avisa «Enviado al iPhone: se abre cuando tengas Orbital a la mano» | ✅ (nuevo) |
| Descargar en el iPhone | Mismo lugar: «Descargar en el iPhone» baja el episodio en curso (o el que sigue) en el iPhone: «Se descargará en el iPhone en cuanto abras Orbital ahí (o en segundo plano si iOS lo permite)» | ✅ (nuevo) |
| Al terminar un video | "Terminaste Interstellar" (si lo viste casi completo); si no, "Guardé dónde ibas en…" | ✅ (nuevo) |
| Elegir la fuente a mano | Y en la ficha: panel lateral con cada fuente en palabras de persona (Al instante / Tarda en empezar, idioma, HDR, sonido); A ve con esa, B vuelve a la ficha | ✅ |
| Una fuente no arranca o se corta | Prueba sola la siguiente en el mismo punto ("Esa fuente falló · probando otra"); si ninguna sirve, lo dice y vuelve a Orbital | ✅ (nuevo) |
| En el reproductor | Barra de Orbital con título, progreso (con marcas de capítulos), audio, subtítulos, la fuente y la leyenda. A pausa · ←/→ adelantar (mantener: 10 s → 30 s → 1 min) · LB/RB capítulo (o ±1 min) · LT/RT episodio anterior/siguiente con un toque (tarjeta con cuenta atrás de 3 s y «B Cancelar»; en pausa, «RT Siguiente episodio» y la píldora «⏭ Siguiente · E3» con el dedo o el mouse) · Y › Episodios: LB/RB cambian de temporada · ↑/↓ volumen · **B oculta la barra; con la barra oculta, sale** | ✅ |
| Cambiar audio, subtítulos o fuente | X o Y abren un menú con pestañas Audio / Subtítulos / Fuente (LB/RB cambian de pestaña); en Subtítulos también el tamaño. ↑/↓ y A eligen, B cierra. Cambiar de fuente sigue en el mismo punto | ✅ |
| Home en el reproductor | Pausa el video y va a Orbital; Home otra vez vuelve con la barra de progreso (A sigue) | ✅ |
| Saltar intro / resumen | Si el archivo marca la intro con capítulos, aparece "Saltar intro" unos segundos: A salta, B sigue viendo | ✅ (nuevo) |
| Al terminar un episodio | Tarjeta "Siguiente episodio en 8" en los créditos (A ya, B me quedo); el siguiente se carga en el mismo reproductor. Tras 3 seguidos sin tocar el mando: "¿Sigues viendo?" | ✅ (nuevo) |
| Seguir viendo | El avance se guarda en tu cuenta de Stremio cada minuto, al pausar y al salir (Orbital, Stremio y otros dispositivos); al terminar un episodio, queda el siguiente | ✅ |
| Navegar dentro de Stremio | depende de Stremio | ⚠️ Stremio no se maneja del todo con mando (con `player: stremio` se usa su reproductor) |
| Volver a Orbital desde una app | Home o un toque de Legion L | ✅ |
| Cambiar entre apps abiertas | ☰ → Ventanas abiertas | ✅ |

## TV en vivo

Los canales de México (lista pública de iptv-org), en el mismo mpv que las películas pero **sin película**: no
hay a dónde adelantar, no se guarda avance y no entra en «Seguir viendo». Ver `docs/tv-en-vivo.md` (cómo funciona
y qué se midió).

| Flujo | Cómo | Estado |
|---|---|---|
| Llegar a la sección | LB / RB hasta «TV en vivo» (la última de la barra, después de Películas y series). Muestra los canales, con su logo y su número, por categorías | ✅ (nuevo) |
| Cambiar de categoría | Las categorías están siempre a la vista a la izquierda: **↑↓** en la lista (o **LT / RT**, o deslizar de lado) pasan de una a otra (Todos · General · Noticias · Deportes…) y → entra a sus canales; **LB / RB** cambian de sección, así nunca te quedas atrapado. Las categorías con menos de 3 canales se juntan en «Otros» | ✅ (nuevo) |
| Moverse por los canales | D-pad / stick; LT/RT saltan una pantalla (3 filas). Con cientos de canales solo se arman los cercanos (`.tv__tile--slot`, R3-2): la rueda del mouse y el dedo recorren la lista igual, la vista previa sigue al enfocado. La barra de arriba dice en qué canal vas («5 de 40»). ← desde la primera columna llega a las categorías | ✅ (nuevo) |
| Logos | Cada canal con su logo, **parejo**: Orbital lo baja una vez, lo recorta y, si es oscuro, lo pone sobre una placa clara para que se lea sobre el fondo oscuro; queda guardado (funciona sin Internet y la TV no le pide imágenes a internet). Sin logo, las letras del nombre | ✅ (nuevo) |
| Canales que fallaron una vez | Salen **al final** de su categoría, atenuados y con «Sin señal reciente»; el encabezado los cuenta («174 canales · 51 sin señal reciente»). Con un segundo fallo se ocultan | ✅ (nuevo) |
| Ver un canal | **A**. Pantalla de carga («Sintonizando») y, con la primera imagen, el canal a pantalla completa (~2 s). Si había un juego abierto, antes pregunta «¿Cerrar X?» | ✅ (nuevo) |
| Volver al canal que ya ves | Su casilla dice **«Al aire»**; **A** (o Home) vuelve a él, sin sintonizarlo otra vez. El pie lo dice («A Volver al canal», «Home Volver a …»). **A en otro canal** lo sintoniza en el mismo reproductor y trae su ventana: sin pantalla de carga ni cerrar nada | ✅ (nuevo) |
| Cambiar de canal viendo la tele | **↑ ↓ o LT/RT**: ↑ y RT, el siguiente; ↓ y LT, el anterior (la lista da la vuelta). La barra enseña a dónde vas al instante («Sintonizando…») y solo se sintoniza el último si pulsas varias veces. Los canales que ya fallaron una vez se saltan al cambiar (siguen en la guía, atenuados). Cambiar es `loadfile … replace` en el mismo mpv: no se cierra nada | ✅ (nuevo) |
| Elegir de una lista | **Y**: guía «Categoría \| Canales» encima del video (que sigue). ◀ ▶ cambian de columna, **LT/RT saltan una página**, A elige, B cierra. Los canales que fallaron dicen «Sin señal reciente». Elegir otra categoría también cambia la lista por la que saltan ↑ ↓ | ✅ (nuevo) |
| Volumen y silencio | ◀ ▶ volumen · **A** sin sonido (no pausa: una tele en vivo pausada vuelve atrasada). Una **píldora fija «Sin sonido»** arriba a la izquierda se queda mientras dure (la barra del canal se va sola). Home no deshace un silencio que pusiste tú | ✅ (nuevo) |
| Audio | X (si el canal trae más de una pista) | ✅ |
| Barra del canal | Número, nombre, estado (● En vivo · Sintonizando… · Sin señal), categoría, calidad y hora. Sale al sintonizar y al tocar un botón; se va sola | ✅ (nuevo) |
| Salir | **B (mantener)**, como en todo el reproductor. Orbital avisa «De vuelta de la TV en vivo» (no «Guardé dónde ibas») | ✅ |
| Home en un canal | Orbital al frente y el canal **sigue al aire sin sonido** (no se pausa). Home otra vez vuelve con sonido y la barra. Olvidado en Orbital más de 15 min (`sessions.video_idle_minutes`), se cierra solo | ✅ (nuevo) |
| Un canal no abre | Se marca y salta solo al siguiente de la lista («X no abre · pasando a Y»), hasta 3 seguidos. Si siguen sin abrir, se queda en «Sin señal» para que decidas (↑ ↓) | ✅ (nuevo) |
| Un canal se corta a media vista | mpv reconecta solo; si no puede, primero se reintenta el mismo canal una vez y luego se marca y se salta | ✅ (nuevo) |
| Canales que ya no sirven | Se revisan al arrancar y cada ~6 h (manifiesto, calidad y un trozo de video real). Un canal se oculta tras **dos** fallos seguidos y vuelve solo cuando abre otra vez. Los que nunca se han revisado se muestran; los que ya fallaron una vez, atenuados | ✅ (nuevo) |
| Sin Internet | Se usa la última lista guardada; ningún canal se oculta por una caída del Wi-Fi. Sin lista guardada, la sección lo dice («Aún no hay canales») | ✅ (nuevo) |
| Volver a buscar canales | **X**: baja la lista otra vez y revisa cuáles abren (avisa al terminar) | ✅ (nuevo) |
| Volver al Inicio | **B**: primero a la lista de categorías (en la que estabas); otra vez, a Inicio | ✅ |

## Con el dedo (Legion Go sin dock)

Todo funciona igual con toques o con el control; Orbital cambia solo según lo que uses.

| Flujo | Cómo | Estado |
|---|---|---|
| Recorrer una fila / cambiar de fila | Deslizar de lado / de arriba abajo (en TV en vivo: de lado cambia de categoría) | ✅ |
| Ver un juego / abrirlo | Tocar la portada / tocarla otra vez | ✅ |
| Cambiar de sección, buscar, menú | Tocar las pestañas, la píldora "Buscar" o la marca "orbital" | ✅ |
| Volver (buscar, ficha, fuentes, menú) | Botón "Atrás" abajo a la izquierda (solo aparece al usar el dedo) | ✅ |
| Saltar la pantalla de carga | Tocarla | ✅ |
| En el reproductor | Tocar el video pausa o reanuda y muestra la barra; el doble toque ya no sale de pantalla completa | ✅ |
| Ir a Orbital desde un juego | Un toque de Start + Select (Legion L dependía de `legionspace.exe`, que la 1.4 de Legion Space ya no trae; 8 nov) | ✅ en pruebas · ⏳ en la Legion |

## Sistema

| Flujo | Cómo | Estado |
|---|---|---|
| Actualizar biblioteca, sonidos, mostrar ocultos | ☰ (desde el 10 nov, D5-A, ☰ es solo para el sistema: Panel rápido, Jugadores, Lo que puedes decir, Ajustes y Apagar (la guía, en Ajustes › Aprende desde el 3 dic 2026); lo de ver vive en su pantalla) | ✅ |
| Salir al escritorio y volver | ☰ → Salir al escritorio; Home para volver | ✅ |
| Suspender, reiniciar, apagar | ☰ → Apagar. Reiniciar y Apagar piden confirmar (Cancelar primero) y avisan si hay un juego abierto | ✅ |
| Tu consola | La primera vez (y en ☰ → Ajustes → Mantenimiento → Tu consola): qué encontró Orbital (Steam, emuladores, ES-DE, Stremio, reproductor, Alexa) y cómo resolver lo que falta | ✅ (nuevo) |
| Conectar Stremio | ☰ → Ajustes → Cuentas → Stremio: correo y contraseña con el teclado en pantalla (Y muestra la contraseña, LT/RT cambian de campo). Ya no hace falta la PC | ✅ (nuevo) |
| Ajustes | ☰ → Ajustes: Reproducción (idioma del audio, subtítulos, calidad, tamaño de subtítulos), Pantalla (tamaño del texto, márgenes de la TV, reducir movimiento), Sonido, Cuentas. A o ◀/▶ cambian el valor sin cerrar el menú | ✅ (nuevo) |
| Encender Orbital | Animación de arranque (planeta y órbitas) mientras se prepara la biblioteca; al volver de un juego, la interfaz "aterriza" | ✅ (nuevo) |
| Vista de tareas de Windows | 3 dedos hacia arriba (panel o pantalla) | ⚠️ funciona con Orbital abierto, pero la Vista de tareas no se maneja con mando: mejor ☰ → Ventanas abiertas |

## Fuera del alcance de Orbital (configuración única)

| Situación | Qué hacer |
|---|---|
| Home abre la Xbox Game Bar | Configuración → Juegos → Xbox Game Bar → desactivar "Abrir Xbox Game Bar con este botón del mando" |
| Eden pedía "¿Seguro?" con Select + Start | Resuelto: se quitaron esos atajos de Eden (`qt-config.ini`, con respaldo) |
| A/B cruzados en el GameSir T4n Lite | M + A durante 2 s intercambia A↔B y X↔Y en el propio control |
| Avisos de Windows (UAC, actualizaciones) | No se manejan con mando; aparecen pocas veces |
| Primer arranque de un emulador (llaves, firmware) | Configurar una vez con teclado o pantalla táctil |
