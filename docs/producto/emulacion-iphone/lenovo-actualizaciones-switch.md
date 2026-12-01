# En la Lenovo: instalar las actualizaciones de Switch (1 dic 2026)

Para una sesión de Claude Code **en la Lenovo** (`C:\Users\ferna\code\orbital`). Fer lo pidió el 1 dic: «pásale las
actualizaciones y todos los archivos a la Lenovo y que los instale de ese lado».

## Qué llegó

Por Taildrop, a la carpeta de Descargas de la Lenovo (si Tailscale pregunta, aceptar):

- `Mario Kart 8 Deluxe [0100152000022800][v1507328](axekin.com).nsp`: la actualización de MK8 Deluxe (4,9 GB).
- `Mario Kart 8 Deluxe [DLC Booster Course Pass] [0100152000023001][v65536][US].nsp`: el pase de pistas (extra).
- `Luigi’s Mansion 3 [0100DCA0064A6800][v327680][US.nsp`: la actualización de LM3 (1 GB). El nombre trae el corchete
  cortado: renómbralo a `… [v327680][US].nsp`.

Fer pidió MK8 4.0.0 o 4.0.1 y LM3 1.4.0. Revisa en Ryujinx (Administrar actualizaciones) qué versión dice cada una, y si
no es esa, díselo a Fer.

## Qué hacer

1. Antes de todo, sigue las reglas de la TV real:
   - el candado `%LOCALAPPDATA%\orbital\tele.lock` está revisado;
   - `GET http://127.0.0.1:8710/api/status` contesta `running: null`; si hay algo abierto, espera;
   - respalda `%APPDATA%\orbital\state.json` y `config.yaml`;
   - no abras ninguna ventana visible.
2. Busca dónde viven MK8 Deluxe y LM3 en la biblioteca de Orbital: la carpeta de Switch de la TV y la ruta de cada runner
   de Ryujinx.
3. Copia cada actualización y el extra **junto a su juego**, con el Title ID en el nombre, así:
   - `… [0100152000022800][v…].nsp` (actualización de MK8);
   - `… [0100152000023001][v…].nsp` (extra de MK8);
   - `… [0100DCA0064A6800][v…].nsp` (actualización de LM3).

   `orbital/phone_games.switch_extras` los encuentra así cuando `SWITCH_EXTRAS` se encienda.
4. Instálalos también en Ryujinx, para que la TV los use al jugar:
   - `%APPDATA%\Ryujinx\games\<titleid>\updates.json`: `{"selected": "<ruta>", "paths": ["<ruta>"]}`;
   - `dlc.json`: el extra habilitado.
   - Usa la carpeta portátil si Ryujinx es portátil (`<exe>\portable`).
5. Comprueba que Ryujinx los ve sin abrir el juego en la tele. Si hace falta abrirlo, que sea solo con el OK de Fer.
6. Al terminar:
   - regresa lo que hayas cambiado de la TV;
   - borra las copias de Descargas de la Lenovo;
   - anota en `docs/producto/emulacion-iphone/siguiente-sesion.md` dónde quedaron y qué versión es cada una;
   - haz commit (solo tus rutas) y push.

Los `.nsp` nunca van al repo.
