# Día de prueba en el iPhone de Fer (IN1-A) — 28 nov 2026

Fer dio IN1-A (probar ya en su iPhone 17 Pro Max, sin esperar al Duo) y OK1, OK2, OK3. Esto es lo que quedó.

## Lo que ya está en su iPhone

| Consola | Motor | Juego | Estado |
| --- | --- | --- | --- |
| Game Boy Advance | Delta (fork, `mx.iracheta.orbital.portatiles`) | Pokémon Esmeralda | Instalado, el juego ya está dentro. Falta abrirlo con el iPhone desbloqueado. |
| Switch | nxnative (`mx.iracheta.orbital.mps`) | Mario Party Superstars 1.1.1 | **Corre: lo probó Fer en su iPhone (29 nov).** Convertido con 82 789 de 82 790 sombras listas. |
| GameCube | iCube (`mx.iracheta.orbital.gamecube`) | Pikmin | **Corre bien: lo probó Fer con JIT de StikDebug (29 nov).** Necesita JIT (StikDebug + LocalDevVPN, los instala Fer). |

Todo firmado con su equipo de Apple (B7KRCF776Z); nada se subió a la App Store ni a terceros.

## Lo que no se pudo y por qué

- **Abrir los juegos en el iPhone:** iOS no deja abrir apps con el iPhone bloqueado. En cuanto Fer lo desbloquee se
  abren, se toman capturas y se anota si arranca, los cuadros por segundo y el calor.
- **DS:** en la Lenovo no hay juegos de DS; se probó solo Game Boy Advance.
- **Otros juegos de Switch:** nxnative pide la versión exacta. Luigi's Mansion 3 pide la 1.4.0 y Mario Kart 8 la
  4.0.x; esas actualizaciones no están en la Lenovo. Mario Wonder 1.0.0 sí coincide, pero convertirlo pide ~25 GB libres.
- **God of War III (PS4, Olympus):** pesa ~35 GB; hoy la Mac tiene ~19 GB libres. Además necesita JIT.
- **Xbox (DukeX):** no identifiqué en la Lenovo un juego de Xbox que DukeX corra (los de 360, Black Ops II y Dante's Inferno, siguen pendientes de X1).

## Cómo se copió (OK1)

La Lenovo no deja entrar conexiones (firewall de Windows; crear la regla pide ser administrador y se le dejó a Fer). Se
hizo al revés: la Mac abrió un receptor temporal con clave y la Lenovo empujó solo los archivos de prueba (Esmeralda,
Pikmin, las dos actualizaciones de Mario Party y las llaves). Se cerró al terminar. Las llaves viven fuera del repo.

## Para abrir cada motor desde Orbital

- Delta ya trae su enlace (`delta://`), así que Orbital puede abrirlo directo.
- nxnative e iCube no traen enlace: en su fork hay que agregar uno (`orbital-mps://`, `orbital-gc://`) para que la
  ficha del juego en Orbital lo abra (K1-A: se entra solo por Orbital).

## Siguiente

1. Fer desbloquea el iPhone → abro los tres, capturas, cuadros y calor.
2. Fer instala StikDebug y LocalDevVPN → iCube con JIT.
3. Enlaces de nxnative e iCube en sus forks, y la ficha de Orbital que los abre.
4. Más espacio (disco externo) → God of War III y Mario Wonder.

## 29 nov

Fer confirmó que Delta y Mario Party Superstars corren. Orden que sigue: StikDebug (lo armo; LocalDevVPN lo baja él de la App Store y acepta la VPN), Pikmin, God of War III con Olympus, Xbox 360 con XeniOS (Call of Duty y Star Wars; XeniOS todavía verde en iPhone). Switch 2: posible con nxnative si la versión coincide; solo un reporte en iPhone (DK Bananza).

Pikmin corre bien en iCube con StikDebug + LocalDevVPN (Fer, 29 nov). Instalados además XeniOS (`mx.iracheta.orbital.xbox360`, re-firmado con un perfil propio) y Olympus (`mx.iracheta.orbital.olympus`, sin actualizaciones remotas de Expo). Battlefront II es de Xbox original: DukeX, después.

God of War III: los datos llegaron enteros desde la Lenovo (50 874 505 151 bytes, 6244 archivos) y la herramienta de Olympus los preparó en la Mac (GW1, OK de Fer). Ahora se están copiando al iPhone, a `Documents/gow3/` de Olympus. Al terminar se borra la copia de la Mac (51 GB). Después: Black Ops II en XeniOS, Dante's Inferno y DukeX para Battlefront II.

Cómo se pasan juegos grandes: la Mac abre un receptor temporal con clave en el puerto 8798. Corre con `/usr/bin/python3`, porque el firewall de la Mac bloquea el Python de Homebrew. La Lenovo empuja el archivo, que se desempaca al vuelo. El trabajo vive en `/var/tmp/orbital-motores`, porque alguien borró `/tmp`.

### 29 nov, noche

- **God of War III (Olympus):** en el iPhone, completo: 6247 archivos, 50 906 151 041 bytes, igual que en la Mac. Ya se borró de la Mac.
- **Black Ops II (XeniOS):** en `Documents/content/0000000000000000/415608C3/` (el formato de contenido de Xbox 360), completo: 844 archivos, 16 340 167 889 bytes. Ya se borró de la Mac.
- **Dante's Inferno (XeniOS):** la copia se cortó porque el iPhone se quedó sin espacio. Se quitó el archivo a medias. Espera a que Fer libere ~8 GB.
- **DukeX (Xbox original):** compilado e instalado (`mx.iracheta.orbital.xbox`), con el BIOS, el MCPX, la EEPROM y el disco duro en `Documents/BIOS`. Battlefront II (XISO, 3,7 GB) espera espacio. Necesita JIT por StikDebug con el script Universal.js asignado a DukeX.
- Para armar DukeX en la Mac: vcpkg `arm64-ios` con un triplet propio que enlaza CoreFoundation, libepoxy sin EGL ni X11, libpcap de tipo `null`, MoltenVK 1.4.2 de Khronos, `cmake` en el archivo cruzado de meson, glslang solo por pkg-config, `--disable-libusb` y pyyaml en el venv de la compilación.
- XeniOS también correría juegos de Xbox original, pero necesita XeFu: archivos de sistema de una Xbox 360 real que no tenemos.

### 30 nov, mañana

- **Battlefront II (DukeX):** Fer liberó espacio. Está en `Documents/ROMs/Star Wars Battlefront II.iso`, completo (3 688 890 368 bytes, igual que en la Mac). Ya se borró de la Mac.
- Dante's Inferno sigue en la Mac, esperando a que Fer diga si hay espacio.
- Plan de partidas entre la TV y el iPhone: `partidas-tv-iphone.html` (Canvas SZQBEmvBTS1Ji7mrUP6vS6), con las decisiones SV1 y SV2 pendientes.

### 30 nov, prueba a mano de partidas (paso 1 del plan, SV1-A y SV2-A)

Fer: God of War III (Olympus) y Black Ops II (XeniOS) corren con tirones. Battlefront II no arrancaba: DukeX solo usa su
presentador de Vulkan/Metal si el bundle empieza con `com.mafty.dukex`; con el nuestro tomaba el camino de OpenGL y
tronaba en `epoxy_gles1_dlsym`. Arreglo en el fork: también `mx.iracheta.orbital`. Reinstalado.

Partidas de la TV copiadas al iPhone (la Lenovo revisó antes que la tele estuviera libre), comprobadas por huella:

| Juego | TV → iPhone | Nota |
|---|---|---|
| Pikmin | Dolphin `GC/USA/Card A/*.gci` → iCube, misma ruta | Mismo formato (GCI). |
| Mario Party Superstars | Ryujinx `bis/user/save/0000000000000002/0/hs_save_data` → nxnative `Documents/save/` y `save.work/` | Distinto motor, mismo archivo. Por probar. |
| God of War III | `gow3-windows/user/savedata/1/CUSA01623` → Olympus `gow3/user/savedata/1/CUSA01623` | Mismo esquema de carpetas (`param.bin`). Por probar. |
| Black Ops II | Perfiles de Xenia (`content/<XUID>/FFFE07D1`) → XeniOS | No hay `00000001`: el avance vive en el perfil. Se cargan los dos perfiles de la TV; arranca con E00092D252B59BB0 (`logged_profile_slot_0_xuid`). |
| Battlefront II | Disco de xemu | Ya era el mismo (misma huella). |
| Pokémon Esmeralda | — | La TV no tiene partida. |

Respaldo de lo que había en el iPhone: se borró el mismo día con el OK de Fer (casi no tenía avance).

### 30 nov, Battlefront II corre en el iPhone

Fer: «Ya funcionó». Faltaban dos cosas, vistas con el rastro nuevo de DukeX (`Documents/DukeXLogs/rastro.log`):

1. De regreso de StikDebug, DukeX espera 6 s sin decir mucho; un segundo toque a «Lanzar» reiniciaba el viaje y StikDebug,
   ocupado, contestaba «Not Opened».
2. Ya arrancando el juego, otro toque abría StikDebug: la app pasaba a segundo plano e iOS cerraba el juego
   (`kIOGPUCommandBufferCallbackErrorBackgroundExecutionNotPermitted`).

Arreglo: «Lanzar» una sola vez (ver `parches/README.md`). DukeX lleva también la sincronización de partidas (`xbox-disco`);
Orbital 2820 deja en el llavero compartido dónde está la TV. Falta comprobar la primera ida a la TV.
