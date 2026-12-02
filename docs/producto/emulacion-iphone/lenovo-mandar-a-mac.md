# En la Lenovo: mandar a la Mac Luigi's Mansion 3 y Mario Kart 8 Deluxe (1 dic 2026)

Para una sesión de Claude Code **en la Lenovo** (`C:\Users\ferna\code\orbital`). Fer decidió (1 dic) convertir LM3 y
MK8 Deluxe en apps nativas del iPhone con nxnative (como Mario Party Superstars). La conversión corre en la Mac y necesita
los `.nsp` del juego y de su actualización exacta. Smash ya no.

## Qué mandar

Por Taildrop a la Mac **`fers-macbook-pro`** (`tailscale file cp <archivo> fers-macbook-pro:`), sin renombrar:

| Juego | Archivos | Versión que pide nxnative |
|---|---|---|
| Luigi's Mansion 3 | el juego base (`… [0100DCA0064A6000] … .nsp`) y su actualización `… [0100DCA0064A6800][v327680] … .nsp` | 1.4.0 (`v327680`) |
| Mario Kart 8 Deluxe | el juego base (`… [0100152000022000] … .nsp`), la actualización 4.0.1 `… [0100152000022800][v1507328] … .nsp` y, si existe, la **4.0.0** `… [0100152000022800][v1441792] … .nsp` | 4.0.0 **y** 4.0.1 (el perfil pide las dos) |

El pase de pistas de MK8 (`0100152000023001`) no se manda: la conversión registrada no lo usa.

## Cómo

1. Reglas de la TV real: candado `%LOCALAPPDATA%\orbital\tele.lock` revisado y `GET http://127.0.0.1:8710/api/status` con
   `running` en null. Solo se **leen** archivos: nada se mueve, renombra ni borra de la biblioteca.
2. Busca los archivos en la carpeta de Switch de la biblioteca (y donde quedaron las actualizaciones según
   `docs/producto/emulacion-iphone/siguiente-sesion.md` y `lenovo-actualizaciones-switch.md`).
3. Revisa la versión de cada actualización por el `[v…]` del nombre. Si la 4.0.0 de MK8 (`v1441792`) no está, dilo: Fer
   tendría que conseguirla.
4. Manda uno por uno con `tailscale file cp` y confirma que cada uno terminó (son 7–20 GB en total; por wifi de casa,
   minutos).
5. Escribe en la Mac lo que mandaste: agrega una línea al final de este archivo (`Mandado: …`), commit (solo esta ruta)
   y push. Los `.nsp` nunca van al repo.

Mandado (2 dic 2026, desde `C:\Orbital\ROMs\switch`, `tailscale file cp` con salida 0 en los cuatro): `Luigi's Mansion 3 [UPD] [0100DCA0064A6800][v327680].nsp` (1.083.924.368 B, 1.4.0), `Mario Kart 8 Deluxe [UPD] [0100152000022800][v1507328].nsp` (4.861.420.107 B, 4.0.1), `Luigi's Mansion 3.nsp` (6.820.191.680 B, base 0100DCA0064A6000 sin Title ID en el nombre) y `Mario Kart 8 Deluxe [0100152000022000][USA][v0].xci` (7.722.785.792 B, base en .xci). La 4.0.0 de MK8 (`v1441792`) no está en la Lenovo. El pase de pistas no se mandó.
