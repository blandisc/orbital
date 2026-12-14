# Preparar un juego de Switch para el iPhone (sin emulador)

Convierte un juego de Switch en su propia app de iPhone con nxnative y la instala por wifi. Es la fase NS-0 de
`docs/producto/emulacion-iphone/switch-preparado/plan.md` (Fer, 2 dic 2026: IN-A · LL-A).

```bash
python3 -I scripts/preparar_switch/preparar.py --id lm3 --nombre "Luigi's Mansion 3" --partida luigis-mansion-3 --carpeta /ruta/con/los/nsp
```

- `--id`: el id del juego en el iPhone (`PhoneGame.id`); la app queda como `mx.iracheta.orbital.<id>`.
- `--partida`: el lugar de su partida en la TV (`docs/producto/emulacion-iphone/partidas-mecanismo.md`). Va en el
  Info.plist (`OrbitalPartida`) y la app solo junta esa partida con la TV.
- `--sin-instalar`, `--limpiar` (borra la carpeta de trabajo de 8–13 GB al terminar).

Necesita, en la Mac:

- **Las llaves de la Switch en el llavero** (LL-A), servicio `mx.iracheta.orbital.switch`, cuentas `prod.keys` y
  `title.keys`, en base64. Se guardan así (una vez):
  `security add-generic-password -U -s mx.iracheta.orbital.switch -a prod.keys -w "$(base64 -i prod.keys)"`.
  Nunca en git ni fuera de la Mac; el script las escribe en una carpeta temporal solo mientras convierte.
- **nxnative** armado en `/var/tmp/orbital-motores/nxnative` (o `ORBITAL_MOTORES`), con
  `docs/producto/emulacion-iphone/parches/nxnative.patch` aplicado.
- Xcode con la cuenta del equipo B7KRCF776Z, y el iPhone emparejado con la Mac (para instalar por wifi, en la misma red).

## Con la TV (NS-1): sin comandos por juego

```bash
python3 -I scripts/preparar_switch/preparar.py --tv --una-vez --limpiar
```

Toma los pedidos que el iPhone hizo con «Bajar al iPhone» (la lista de la TV, `/api/companion/games/prepare`), baja cada
juego de la TV por partes (sigue donde se cortó y revisa su sha256), lo arma e instala, y le va diciendo a la TV en qué va
(`bajando`, `convirtiendo`, `compilando`, `instalando`, `lista` o `error` con el porqué). Sin `--una-vez` se queda
revisando cada minuto. Si el iPhone cancela, la Mac lo nota en su siguiente aviso (cada 30 s) y deja de armarlo. Si el
iPhone no está al alcance, el juego se queda en «instalando · Esperando a tu iPhone» y se instala en la siguiente vuelta;
si la TV está apagada, espera (ES-A).

Necesita la llave de la Mac en el llavero (servicio `orbital-tv-mac`, cuenta `mac`): sale de emparejar la Mac con la TV
(MC-A, un código de la TV, `POST /api/devices/pair` con `platform: "mac"`) y solo abre bajar juegos y esta lista.

### Sola, sin comandos (NS-2)

`scripts/preparar_switch/agente.sh instalar` deja un agente de launchd que cada 2 minutos corre lo de arriba (launchd no
arranca otro mientras uno sigue armando). `agente.sh estado` dice cómo va; `agente.sh quitar` lo apaga. Bitácora:
`~/Library/Logs/orbital-preparar-switch.log`.

El agente corre con un entorno limpio (`env -i`, solo PATH, HOME, USER, LOGNAME, TMPDIR y LANG): no hereda las llaves de
API que `launchctl setenv` pone en la sesión. Además, `preparar.py` quita del entorno todo lo que se llame `*API_KEY*`,
`*TOKEN*`, `*SECRET*` o `*PASSWORD*` antes de correr nxnative o xcodebuild. **Pendiente**: el agente instalado hoy es de
antes; toma esto (y lo de abajo) la próxima vez que se corra `agente.sh instalar`.

### Lo que nunca debe pasar (auditoría del 14 dic 2026)

Fer, 14 dic 2026: «vamos a usar puros juegos construidos para iOS… ver que funciona todo». Prueba:
`tests/test_preparar_switch.py`.

- **Un pedido nunca se queda congelado.** Lo que falla termina en `error` con su porqué; nada dentro de un pedido usa
  `sys.exit`. Si el proceso muere a la mitad (la Mac se apagó), la siguiente vuelta lo retoma, a lo más 3 veces
  (`preparar-intentos.json` en `/var/tmp/orbital-motores`); esperar a la TV o al iPhone no cuenta.
- **Lo que ve Fer dice qué falta y cómo arreglarlo, en español** (`TEXTOS`): «Falta el convertidor en tu Mac: hay que armar
  nxnative otra vez», «Tu Mac no tiene espacio: libera N GB», «Este juego no se puede convertir»… El error técnico, la ruta
  y el traceback van solo a la bitácora (lo que dijo nxnative, en `nx-convertir-<id>.log`; lo de Xcode, en `nx-xcode-<id>.log`).
  Con cada falla va su `motivo`; con «no-convertible», el iPhone no ofrece «Pedirlo otra vez».
- **«No se puede convertir» solo con la firma de nxnative** (`NO_SOPORTADO`, revisión del 14 dic): es definitivo y borra lo
  bajado, así que sin espacio, sin memoria, llaves viejas, la licencia de Xcode o un esquema que no apareció son «error»
  («general» o «sin-xcode») y lo bajado se queda. Un disco que se llenó a la mitad no inventa cifra.
- **Antes de bajar 8–15 GB se revisa lo que hace falta**: nxnative, Xcode, las llaves, OrbitalPartidas y el espacio en
  disco (lo que falta bajar, más dos veces el juego —convertido y compilado—, más 2 GB). Xcode tiene que contestar
  (`xcode-select -p` y `xcodebuild -version`), no basta con estar en el PATH. Si algo falta, falla ya, sin bajar nada.
- **Si el iPhone no acepta la app, se espera; la app no se borra**: bloqueado, lejos o lleno, el pedido se queda en
  «instalando» con el porqué («Tu iPhone no contestó…» o «Tu iPhone no tiene espacio…») y cada vuelta lo intenta otra vez,
  hasta 48 h desde la primera (`TOPE_ESPERA_IPHONE`); cada intento dura a lo más 15 min y lleva latido.
- **La TV reiniciándose no es un error**: un 5xx de Funnel, un tiempo agotado o una conexión cortada son «la TV no contesta»
  (una línea en la bitácora, sin traceback) y la siguiente vuelta sigue donde iba.
- **El trabajo viejo no le habla al pedido nuevo**: cada aviso lleva el `asked` del pedido; si la TV ya tiene otro (lo
  cancelaron y lo volvieron a pedir), se detiene, y nunca manda «lista» ni «no se pudo» de un pedido que no es el suyo.
- **Al cancelar se borra lo bajado y lo armado** (`nx-src-<id>` y `nx-work-<id>`).
- **El latido**: mientras arma, la Mac avisa cada 30 s (también esperando turno para compilar, instalando o sacando la
  huella) y al empezar cada vuelta toca todos los pedidos que ya tomó. Si la TV no contesta un latido, la conversión sigue;
  solo un pedido cancelado la detiene. El iPhone dice «Tu Mac no contesta» tras 10 min sin nada si la TV manda su hora
  (`now`), o tras 30 min si no (`SwitchPrep.macSilence`).
- **Cada juego se arma con el OrbitalPartidas de hoy**: antes de convertir, `preparar.py` lo copia a nxnative con
  la lista de `copiar-a-motor.sh`, copiando con Python (lo que trae `nxnative.patch` se queda atrás; 7e).

Respeta la regla de compilaciones (máximo 2 `xcodebuild` en la Mac). Cada paso sale como `paso: …` (convirtiendo,
compilando, instalando, lista) para quien lo vigile.
