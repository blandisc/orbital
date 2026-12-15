# Partidas entre la TV y el iPhone: cómo funciona (30 nov 2026)

Fer pidió un mecanismo que no necesite a nadie. Así queda:

- **La TV** (`orbital/saves.py`, `orbital/api/saves.py`) guarda cada partida como un lugar de `config.yaml › saves`. Da la
  huella, la partida entera (zip sin comprimir) y recibe la del iPhone. Si cambiaron las dos contesta 409 y no pisa nada;
  con un juego abierto en la TV contesta 423. Antes de escribir guarda la suya (las últimas 10) en `%APPDATA%\orbital\partidas`.
  Las rutas están en los dos puertos: el de la consola (8710) y el público (el del iPhone, por Tailscale), donde piden la
  llave del aparato (el token de Alexa no basta) y aceptan hasta 64 MB solo al subir una partida.
- **Orbital en el iPhone** (Ultra) deja la dirección de la TV y la llave de este aparato en el llavero que comparte con las
  apps de cada consola (`B7KRCF776Z.mx.iracheta.orbital.partidas`, `EngineLink` → `TVLink`). Un App Group no sirvió: el
  perfil de cada app de consola tendría que pedirlo a Apple uno por uno; el grupo de llavero del equipo no. Cada app lleva
  `keychain-access-groups` con su grupo de siempre primero y este después.
- **Cada app de consola** incluye `ios/Engines/OrbitalPartidas` y dice dónde guarda. Al abrir trae la de la TV (o manda lo
  pendiente); al salir manda la suya. Si cambiaron las dos pregunta cuál seguir; la otra se guarda (en la TV o en
  `Library/OrbitalPartidas` de la app). Sin TV no pasa nada: se intenta la siguiente vez.

## Los lugares

| id | En la TV (`root`, `include`) | En el iPhone |
|---|---|---|
| `pikmin` | `C:\Orbital\Emuladores\Dolphin-x64\User\GC\USA\Card A`, `01-GPIE-*.gci` (el Dolphin portátil que abre la TV, con `portable.txt`; hasta el 1 dic decía `%APPDATA%\Dolphin Emulator\…`, que la TV no usa) | iCube `Documents/GC/USA/Card A`, solo `01-GPIE-` |
| `xbox360-perfiles` | `C:\Orbital\Emuladores\xenia_canary_netplay\content`, `E00092D252B59BB0/**` y `E000A29452B59BB0/**` | XeniOS `Documents/content/<XUID>` |
| `mario-party-superstars` | `%APPDATA%\Ryujinx\bis\user\save\0000000000000002`, `0/**`, espejo `1` ← `0` | nxnative `Documents/save` (+ `save.work`) |
| `god-of-war-3` | `%USERPROFILE%\Games\GoW3-PC\gow3-windows\user\savedata\1\CUSA01623` | Olympus `Documents/gow3/user/savedata/1/CUSA01623` |
| `xbox-disco` | `C:\Orbital\Emuladores\xemu\XEMU FILES\Xbox Hard Disk Image`, `xbox_hdd.qcow2` (SV2-A) | DukeX `Documents/BIOS/xbox_hdd.qcow2` |
| `pokemon-esmeralda` | la carpeta del ROM en la TV, `<nombre del ROM>.sav` (mGBA lo guarda junto al juego; hoy no hay .sav) | Delta (fork), `Games/<sha1>.sav` (OrbitalDelta, 1 dic 2026); falta su `.sav` en la TV |
| `mario-kart-8` | `%APPDATA%\Ryujinx\bis\user\save\000000000000000e`, `0/**` (el número sale de `imkvdb.arc` en la Lenovo; Ryujinx no es portátil) | MeloNX `bis/user/save/<su número>/0` (lo busca por Title ID al abrir) |
| `luigis-mansion-3` | `%APPDATA%\Ryujinx\bis\user\save\0000000000000007`, `0/**` | igual |

```yaml
saves:
  - id: pikmin
    name: Pikmin
    root: 'C:\Orbital\Emuladores\Dolphin-x64\User\GC\USA\Card A'
    include: ['01-GPIE-*.gci']
  - id: xbox360-perfiles
    name: Perfiles de Xbox 360 (Black Ops II)
    root: 'C:\Orbital\Emuladores\xenia_canary_netplay\content'
    include: ['E00092D252B59BB0/**', 'E000A29452B59BB0/**']
  - id: mario-party-superstars
    name: Mario Party Superstars
    root: '%APPDATA%\Ryujinx\bis\user\save\0000000000000002'
    include: ['0/**']
    mirror: {'1': '0'}
  - id: god-of-war-3
    name: God of War III
    root: '%USERPROFILE%\Games\GoW3-PC\gow3-windows\user\savedata\1\CUSA01623'
  - id: xbox-disco
    name: Disco de tu Xbox
    root: 'C:\Orbital\Emuladores\xemu\XEMU FILES\Xbox Hard Disk Image'
    include: ['xbox_hdd.qcow2']
  # Fase 6 (1 dic 2026), ya puestos en la Lenovo; los números son los de su Ryujinx (no los del iPhone). Esmeralda entra
  # cuando exista su .sav: root 'C:\Orbital\ROMs\gba', include ['Pokemon - Emerald Version (USA, Europe).sav'].
  - id: pokemon-esmeralda
    name: Pokémon Esmeralda
    root: '<carpeta del ROM de Esmeralda>'
    include: ['<nombre del ROM>.sav']
  - id: mario-kart-8
    name: Mario Kart 8 Deluxe
    root: '%APPDATA%\Ryujinx\bis\user\save\000000000000000e'
    include: ['0/**']
  - id: luigis-mansion-3
    name: Luigi's Mansion 3
    root: '%APPDATA%\Ryujinx\bis\user\save\0000000000000007'
    include: ['0/**']
```

## Fase 6, «Tu partida te sigue» (1 dic 2026)

- **La foto**: cada app de consola, al salir del juego, deja `Fotos/<partida>.jpg` (720 px de ancho) y su fecha en la
  carpeta compartida (`FotoDePartida` en `TuPartida.swift`). Una imagen negra (Metal que no se dejó copiar) no se guarda.
- **Elegir**: si la de aquí y la de la TV cambiaron desde la última vez que estuvieron juntas, Orbital lo ve sin abrir la
  app (la app deja en `PartidaEstado` la huella de la TV, cuándo cambió allá y cuándo se jugó aquí; Orbital además le
  pregunta a la TV hasta 3 s al tocar «Jugar»). Antes de abrir enseña las dos, con la foto de aquí, y lo que elijas va a
  `Elecciones/<partida>.json` con las dos huellas. La app lo cumple al abrir (traer la de la TV solo al abrir; mandar la de
  aquí con `force`) y lo borra. Si cualquiera cambió después, la elección ya no vale y se vuelve a preguntar. La otra queda
  guardada: en la TV entre sus 10 anteriores, aquí en `Library/OrbitalPartidas` de la app.
- **Qué sabe cada app**: `MotorInfo.puede` (`buzon`, `carpeta`, `foto`, `eleccion`). Con una versión de antes, Orbital no
  usa el buzón ni la carpeta (`GameEngine.isInstalledNew`) y no pide elegir (la app pregunta con su propia alerta).
- **Partidas** en Orbital (`GameSavesView`, ya no solo en la demo): dónde te quedaste, si hay que elegir y las anteriores
  de la TV, con «Regresar a esta» (`POST /api/saves/<id>/restore`; la app la trae la próxima vez).
- Si la TV contesta 404 (no tiene ese lugar en `config.yaml`), la app dice «la TV todavía no guarda esta partida».
- La foto dice de qué juego es cuando la partida la comparten varios (`FotoDePartida.juego`; DukeX: el disco `xbox-disco`),
  y Orbital solo la enseña como «dónde te quedaste» si no es más vieja que los archivos de la partida (5 min de margen).
- La corrida de al abrir la app respeta el plazo de `antesDeJugar`: pasado ese momento ya no cambia la partida de aquí.
- **Con el juego abierto nadie escribe la partida** (6 dic 2026, juego de adentro): solo «Jugar» trae la de la TV, con plazo
  (`start(…, juntarAlAbrir: false, escucharSalida: false)`); al ir a segundo plano hay un solo camino (guardar y luego
  `alSalir`, con tiempo pedido a iOS), y `alSalir` espera lo que ya se estaba juntando en vez de irse sin mandar.
  Los instantes se escriben a un temporal y se cambian de un golpe; uno que no carga se borra. `BuzonTests`.

Pruebas: `tests/test_saves.py` (TV), `swift test` en `ios/Engines/OrbitalPartidas` (con `ORBITAL_PARTIDAS_TV` apunta a una TV
de prueba y hace ida, vuelta y conflicto de verdad) y `EngineLinkTests`.

### Qué carpeta usa de verdad cada emulador de la TV (revisado en la Lenovo, 1 dic 2026)

| Emulador | ¿Portátil? | Dónde guarda |
|---|---|---|
| Dolphin (`C:\Orbital\Emuladores\Dolphin-x64`) | sí, `portable.txt` | `Dolphin-x64\User\GC\…` (carpeta GCI por defecto, sin SlotA en `Dolphin.ini`). `%APPDATA%\Dolphin Emulator` es otra instalación: ahí quedó el Pikmin del 29 ago, ahora copiado también a la portátil. |
| Ryujinx (`C:\Orbital\Emuladores\ryujinx`) | no (sin `portable\`) | `%APPDATA%\Ryujinx` |
| Xenia Canary Netplay | sí, `portable.txt`, `content_root` vacío | `xenia_canary_netplay\content` |
| xemu | config en `%APPDATA%\xemu\xemu\xemu.toml` | `hdd_path` = `XEMU FILES\Xbox Hard Disk Image\xbox_hdd.qcow2` |
| Port de GoW3 | sin carpeta de partidas propia | `gow3-windows\user\savedata\1\CUSA01623` |

## Partidas por consola (2 dic 2026)

Fer no encontró en su iPhone nuevo la partida de Kirby: solo viajaban los 8 lugares anotados en `saves:`. Ahora, como las
descargas (IN3-A), cada juego de **GB, GBC, GBA y DS** trae su partida sin anotarla: la TV arma un lugar por juego
(`phone_games.auto_saves`) con la carpeta del ROM y `<nombre del ROM>.sav` (donde mGBA la guarda). Su id es
`<consola>-<nombre del ROM en minúsculas con guiones>` (Kirby: `gba-kirby-the-amazing-mirror-usa`). Lo anotado en `saves:`
gana. Cada fila de `GET /api/companion/games` trae `partida`: el lugar que usa ese juego; el iPhone lo toma de ahí en vez
de adivinarlo. La TV anota en su bitácora cada partida que un aparato se lleva, deja o regresa (`partida <id>: …`), porque
el 2 dic no hubo forma de saber quién hizo qué. Lo mismo para **GameCube** y **Switch** (Fer: «que si mañana agregamos otros juegos
funcione de manera automática, que no esté hecho a la medida»):

- GameCube: la TV lee el código del disco (6 letras al principio del .iso/.gcm, en 0x8000 del .ciso y en 0x58 del
  .rvz/.wia; .gcz no se sabe) y el lugar `gc-<código>` es la tarjeta A de Dolphin de su región (`GC/USA|EUR|JAP/Card A`,
  del Dolphin portátil que lo abre o el de AppData) con `*-<4 letras>-*.gci`.
- Switch: la TV toma el Title ID del juego (`switch_title_id`) y busca en el índice de Ryujinx
  (`bis/system/save/8000000000000000/0/imkvdb.arc`) qué número de partida le tocó en esa instalación (de la cuenta; si no,
  la del aparato). Un .xci sin número en el nombre no se puede leer sin llaves (su tabla va cifrada): ahí el número sale de
  la ficha que Ryujinx guarda de cada juego que abrió (`games/<Title ID>/gui/metadata.json`, «title», comparando sin
  signos). El lugar `switch-<Title ID>` es `bis/user/save/<número>` con `0/**` y «1» como espejo.

- Wii (3 dic 2026, WarioWare Smooth Moves): el mismo código del disco (también en 0x200 del .wbfs) y el lugar
  `wii-<código>` es la carpeta de datos del juego en la NAND de Dolphin, `Wii/title/00010000/<4 letras en hex>/data`, con
  todo lo de adentro. En el iPhone, iCube lo lleva a la misma carpeta (`TarjetaGameCube.partida`, rearmada el 3 dic).

Lo anotado (`pikmin`, `mario-kart-8`, `luigis-mansion-3`, `mario-party-superstars`) sigue ganando para no cambiarle el
lugar a lo que ya viaja. Falta del lado del iPhone que iCube (al reconstruirlo, JT-B) y las apps de Switch preparadas
(`preparar.py`, desde la fila de la TV) tomen el lugar de la fila en vez de uno fijo. Revisión y decisiones: `partidas-revision-2026-12-02/canvas.html`.

## Reglas que no se rompen (14 dic 2026, Kirby)

- Nunca se abre en silencio una partida más vieja que la de la TV: si la TV contesta, el juego espera su partida (hasta 8 s, con «No abrir») y, si llega tarde, lo dice. `TraerATiempoTests`.
- Una partida en blanco (solo 0x00 y 0xFF, sin contar el reloj del cartucho, igual que la TV) nunca viaja encima de una con datos, ni hacia la TV ni hacia el iPhone; y si abres sin partida y la de la TV no llega, lo que juegues no se manda callado: se pregunta. `EnBlancoTests`, `TraerATiempoTests`.
- Traer una partida de otra app nunca pierde la que tenías: queda como anterior aquí y en la TV. `ImportarTests`.

Qué pasó con Kirby (2–12 dic): la ficha gastaba hasta 3 s preguntándole a la TV, al telón le quedaban 0.3 s, la bajada se
quedaba «pendiente» y el núcleo de Delta creaba una partida en blanco; al salir, como la de la TV no había cambiado, el
iPhone subía la en blanco y la daba por acordada (`db8e429e…` en el iPhone de Fer el 14 dic). Su Kirby más reciente quedó en
Delta de la App Store, que no comparte carpeta: se trae con «Mantén presionado el juego › Exportar archivo de guardado ›
Archivos» y luego Partidas › «Traer de Archivos» (o Compartir › Orbital).

