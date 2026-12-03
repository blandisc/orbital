# Switch ya preparado para el iPhone (2 dic 2026)

Fer decidió **IN-A · LL-A** (Canvas https://claude.ai/artifact/6sF7bJWbJptcUiU56idZrE, copia en `canvas.html`):
«Bajar al iPhone» de un juego de Switch ya no baja el archivo para un emulador: la Mac lo convierte en su propia app
(nxnative, como Luigi's Mansion 3 y Mario Kart 8) y la instala sola por wifi en el iPhone. MeloNX queda congelado de
respaldo; para Switch ya no se usa emulador. Juegos que nxnative no convierte (Smash): «Solo en la TV».

- **IN-A:** la app se instala sola por wifi en cuanto está lista (`devicectl` por red; el iPhone emparejado con la Mac).
- **LL-A:** las llaves y el firmware de la Switch viven en el llavero de la Mac, cifrados; nunca en git ni fuera de la Mac.

## Cómo funciona

1. El iPhone pide «Preparar» (hoy «Bajar») un juego de Switch → la TV lo anota en su cola (`/api/phone-games/prepare`).
2. El preparador de la Mac (`scripts/preparar_switch/`, agente de launchd) ve la cola, baja los archivos de la TV con la
   misma API por partes que usa el iPhone, saca las llaves del llavero, convierte con nxnative, firma con el equipo
   B7KRCF776Z (bundle `mx.iracheta.orbital.<id>`, esquema propio, lugar de partida por app) y la instala por wifi.
3. Cada paso se le informa a la TV (`preparando`, `instalando`, `lista`, `no se puede`), y el iPhone lo enseña con el
   círculo de estado de Juegos («Preparando en la Mac · 6 min»).
4. «Jugar» abre la app propia (`PhoneGame.ownApps` / `GameEngine.hasApp`, ya en main desde e7b45f98).

## Fases

| Fase | Qué notas | Dónde |
|---|---|---|
| NS-0 ✓ | Un comando en la Mac prepara e instala un juego de Switch de principio a fin (probado con LM3 el 2 dic: convertir, compilar, firmar, instalar; llaves solo del llavero) | Mac (`scripts/preparar_switch/`) |
| NS-1 | El iPhone dice «Preparar» y enseña «Preparando en la Mac» / «Instalando» / «Solo en la TV» | TV (cola y estado) + iPhone |
| NS-2 | Sin comandos: el agente de la Mac toma la cola solo | Mac (launchd) |
| NS-3 | Switch deja de mandar a MeloNX; las apps propias se registran solas (sin tabla a mano) | TV + iPhone |

Medidas de hoy: convertir LM3 8 min, MK8 21 min; apps de 7.6 y 13 GB.
