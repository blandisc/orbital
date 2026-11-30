# Juegos en el iPhone: dónde vamos y qué sigue (traspaso del 30 nov 2026)

Lee esto primero. Luego `nativo-2026-11-27.md` (por qué así), `partidas-mecanismo.md` (cómo viajan las partidas) y
`dia-de-prueba-2026-11-28.md` (cómo se armó y se instaló cada app de consola en su iPhone).

## La meta de Fernando

Jugar en su iPhone (hoy un 17 Pro Max, después el Duo) las consolas de la TV, **corriendo en el iPhone, sin transmitir**.
Por etapas (K1-A, 27 nov): 1) una app por consola y se entra solo por Orbital; 2) «Orbital Juegos», una sola app con todo;
3) quizá todo dentro de Orbital. Cada paso integra más: él no quiere sentir que son apps distintas.

Solo en **Orbital Ultra** (la suya). Nunca en la versión de la App Store; iPad y Mac nunca son Ultra.

## Lo que ya está (en `main`)

- **La pestaña Juegos** (`ios/App/Sources/Screens/Games/`): lee `/api/companion/games` de la TV con su arte.
  - Portada (2856d86c): arte ancho a sangre de los 3 últimos, «En tu iPhone» con su lista (`GamesPhoneView`), «Tus consolas» con
    foto (`Assets.xcassets/consoles`) y Favoritos. Canvas de lo decidido: https://claude.ai/artifact/4CmXdg18XK2TKsNCKoJmYe
  - Ficha (`GameDetailView`), telón e isla «Jugando» (`GameLaunchView`), «Seguir jugando» en Inicio (`HomeGamesSection`).
  - Qué juego abre qué app: `ios/OrbitalCore/Sources/OrbitalCore/GameEngines.swift` (`GameEngine`, `PhoneGame.known`,
    `matching(tvTitle:)`). Hoy son 5 juegos con app; los demás dicen «Por ahora se juega en la TV».
- **Partidas TV ↔ iPhone sin nadie** (`partidas-mecanismo.md`): `orbital/saves.py` + `orbital/api/saves.py` en la TV;
  paquete `ios/Engines/OrbitalPartidas` en cada app de consola; llavero compartido
  `B7KRCF776Z.mx.iracheta.orbital.partidas` (`EngineLink` → `TVLink`). **Un App Group no sirve** (el perfil automático de
  cada app no lo trae): todo lo compartido entre Orbital y las apps de consola va por ese llavero.
- **En su iPhone (28–30 nov)**: Delta (GBA), Mario Party Superstars (nxnative), Pikmin (iCube con StikDebug + LocalDevVPN),
  God of War III (Olympus, 51 GB), Black Ops II (XeniOS), Battlefront II (DukeX). Copiados a mano desde la Mac; el iPhone se
  llenó. Esperan espacio: Dante's Inferno (`/var/tmp/orbital-motores/juegos/dante.iso`).

## Lo siguiente: NB4, la nube de juegos (decidido por Fernando el 30 nov)

Los juegos pesan (GoW3 51 GB, MK8D 13 GB): en el iPhone solo lo que estás jugando; lo demás en la TV y, lo que marques, en
OneDrive. **El juego y la partida van separados**: quitar un juego nunca borra su partida (vive en la TV).

### Paso 1 · Bajar de la TV en casa (construir primero)

1. **TV** (`orbital/server/public.py`, junto a `/api/companion/games` y `/api/saves`):
   - `/api/companion/games` manda por juego `size` (bytes) y `file` (si hay un archivo que el iPhone puede bajar).
   - Ruta nueva para el archivo del juego **por partes (HTTP Range)**, con su huella (sha256 o tamaño + fecha) para saber si
     cambió. Misma llave de aparato que `/api/saves`; solo los juegos de `PhoneGame.known` (no toda la biblioteca).
   - Juegos de varios archivos (Switch con actualización, Xbox 360 en carpeta): decidir si se manda un zip sin comprimir
     como las partidas (`StoredZip`) o una lista de archivos. Preguntar si no es obvio.
   - Pruebas en `tests/` (Python) y un ejemplo en `tests/fixtures/contract/` para el iPhone (`ContractFixturesTests`).
2. **iPhone, Orbital** (`GamesCatalog.items` hoy pone `gigabytes: 0, downloadable: false`): leer `size`/`file`; la ficha con
   **Bajar / Bajando N % / Pausa / Seguir / Quitar del iPhone**, el aviso de espacio antes de empezar (ya existe
   `GameProblemPrompt` `.noSpace`) y la nube con su tamaño en la caja (`GamePlaceGlyph`, ya pintado). Sin texto nuevo sin su
   inglés en `scripts/ios_strings.py`.
3. **Quién guarda el archivo**: Apple no deja que Orbital escriba dentro de otra app, así que **baja la app de cada
   consola** (DukeX, iCube, Olympus, MPS, MeloNX: las nuestras), con la dirección y la llave del llavero compartido, y le
   avisa a Orbital cómo va (también por el llavero o al volver). Orbital le pide «baja este» por su esquema de URL. Reusar la
   descarga en segundo plano de video: `ios/App/Sources/Platform/BackgroundDownloadTransport.swift` (lo mismo debe vivir
   en `OrbitalPartidas` o en un paquete hermano, porque las apps de consola no tienen el código de Orbital).
4. **XeniOS y Delta** (sin código nuestro: XeniOS es solo .ipa): Orbital baja el archivo y ofrece «Abrir con…».
5. Comprobar con el juego real: bajar uno chico (Mario Kart DS, GBA) y uno grande (MK8D), cortar el wifi a medias y que
   siga; medir cuánto tarda y ponerlo en el informe.

### Paso 2 · «Llevar conmigo» con OneDrive (después)

En la ficha, «Llevar conmigo»: la TV sube una copia de ese juego a OneDrive una vez; fuera de casa, «Bajar» lo trae de ahí
(avisar antes si es pesado y va por datos). Solo los marcados. Orbital ya habla con OneDrive (Mi media:
`ios/OrbitalCore/Sources/OrbitalCore/OneDrive.swift`): reusar esa conexión. **Nunca abrir ni listar el OneDrive de Fernando para probar**: con la
demo o un servidor falso.

## Más adelante: integrar cada vez más

- **UX3-A**: la foto de dónde te quedaste en la ficha (cada app de consola guarda una captura al salir; va por el llavero o
  junto a la partida en la TV, no por App Group).
- **Arranque de cada app de consola** con el arte del juego y «Volver a Orbital» (que no se sienta como otra app).
- **MeloNX** (construido en `/var/tmp/orbital-motores`) y probar Mario Kart 8 / Luigi's Mansion 3 cuando el iPhone se vea
  desde la Mac (hoy `devicectl` no lo encuentra, error 4016). Las llaves y el firmware 22.1.0 se copian de la Lenovo solo
  entonces y se borran al terminar (nunca al repo).
- **Más juegos con app**: agregar a `PhoneGame.known`; cada consola nueva necesita su lugar de partidas (`config.yaml ›
  saves`, tabla en `partidas-mecanismo.md`).
- **Etapa 2, «Orbital Juegos»**: una sola app con los motores dentro. Antes: un Canvas para Fernando con qué cambia para
  él, el costo (tamaño de la app, JIT) y la recomendación.
- **Duo abierto** en la portada: falta el hueco del pliegue en las filas (que nada tocable quede encima del doblez).
- Datos de la TV por arreglar: Battlefront II emparejado con el de Atari de 1983, la descripción de Pikmin, géneros en
  inglés y nombres largos de desarrolladores.

## Reglas de esta zona

- Decisiones de Fernando: en Canvas, opciones lado a lado con códigos y recomendación; antes, dos revisiones por agentes
  (UX y técnica). Lenguaje de PM, sin jerga. Íconos, no cápsulas de texto; turquesa solo para el porqué.
- Probar uno mismo: simulador 17 Pro iOS 27 (C9AE…), SE, mini, Pro Max y Duo. Con demo: `-demo -demo-games -demo-tab 4`.
- No tomar el iPhone de Fernando mientras lo usa. La TV solo con el candado revisado y `running` en null.
- Otras sesiones commitean en `main` a la vez: commitear solo tus rutas (índice temporal leído de HEAD justo antes; el
  `.xcodeproj` lo genera `xcodegen` y no va al repo). Cada commit dice «En la TV: …» y lo pendiente va a
  `docs/producto/paridad-registro.md`.
- Trampas: `/tmp` lo borra alguien (trabajar en `/var/tmp/orbital-motores`); `devicectl copy` con error 54 o 28 = iPhone
  sin espacio; receptor de la Lenovo con `/usr/bin/python3`; la TV escucha solo en 127.0.0.1 (la Mac no llega por la red de
  casa: se prueba con el servidor de demostración `scripts/demo_server.py`).
