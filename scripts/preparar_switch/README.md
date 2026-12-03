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

Respeta la regla de compilaciones (máximo 2 `xcodebuild` en la Mac). Cada paso sale como `paso: …` (convirtiendo,
compilando, instalando, lista) para quien lo vigile.
