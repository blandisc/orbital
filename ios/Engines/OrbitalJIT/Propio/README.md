# GC-B: Orbital se da el modo rápido a sí misma (prueba chica, 4 dic 2026)

Fer eligió GC-B: antes de meter GameCube o Xbox dentro de Orbital, probar que una app nuestra puede prenderse el modo rápido
(JIT) sola, sin StikDebug. Plan y riesgos en `docs/producto/emulacion-iphone/jit-dentro-de-orbital.md`.

| Carpeta | Qué es |
| --- | --- |
| `Ayudante/` | La extensión auxiliar (`com.apple.ar.viewer`, `XPC!`): recibe el PID y el emparejamiento, se pega con `Dispositivo` (con `pid:`, sin abrir nada) y corre el guion hasta que la app se suelta. |
| `Prueba/` | La app «Prueba JIT»: la arranca por la API privada de `NSExtension` (`Lanzador.m`), espera `CS_DEBUGGED`, pide una región abajo de 64 GB, escribe `mov w0,#42; ret` por una vista de escritura y la corre antes y después de soltarse (`jitpropio.c`). |

Armar, instalar y leer el resultado: `ios/scripts/prueba-jit-propio.sh <udid>` y luego `… <udid> --leer`.

Escrito de cero con el `INTEGRATION.md` de StikJIT (MPL-2.0); nada de Henge ni de Husk (GPL). Pendiente: tomar
`universal.js` de StikJIT (MPL-2.0) en vez del de StikDebug (AGPL).
