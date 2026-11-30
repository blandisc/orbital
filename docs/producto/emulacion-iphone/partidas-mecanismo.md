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
| `pikmin` | `%APPDATA%\Dolphin Emulator\GC\USA\Card A`, `01-GPIE-*.gci` | iCube `Documents/GC/USA/Card A`, solo `01-GPIE-` |
| `xbox360-perfiles` | `C:\Orbital\Emuladores\xenia_canary_netplay\content`, `E00092D252B59BB0/**` y `E000A29452B59BB0/**` | XeniOS `Documents/content/<XUID>` |
| `mario-party-superstars` | `%APPDATA%\Ryujinx\bis\user\save\0000000000000002`, `0/**`, espejo `1` ← `0` | nxnative `Documents/save` (+ `save.work`) |
| `god-of-war-3` | `%USERPROFILE%\Games\GoW3-PC\gow3-windows\user\savedata\1\CUSA01623` | Olympus `Documents/gow3/user/savedata/1/CUSA01623` |
| `xbox-disco` | `C:\Orbital\Emuladores\xemu\XEMU FILES\Xbox Hard Disk Image`, `xbox_hdd.qcow2` (SV2-A) | DukeX `Documents/BIOS/xbox_hdd.qcow2` |

```yaml
saves:
  - id: pikmin
    name: Pikmin
    root: '%APPDATA%\Dolphin Emulator\GC\USA\Card A'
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
```

Pruebas: `tests/test_saves.py` (TV), `swift test` en `ios/Engines/OrbitalPartidas` (con `ORBITAL_PARTIDAS_TV` apunta a una TV
de prueba y hace ida, vuelta y conflicto de verdad) y `EngineLinkTests`.
