# Jugar las consolas con modo rápido dentro de Orbital (investigación, 3 dic 2026)

Pedido de Fer: que Xbox y GameCube se jueguen dentro de Orbital, sin brincar a otra app («investiga el número 3»).

## Veredicto: se puede, con condiciones

Ya hay apps que lo hacen en iOS 26 y 27: StikJIT «Built-in», usado por DolphiniOS (fork de CelloSerenity), Manic EMU,
Henge, Husk y Utsuro. Un proceso no puede depurarse a sí mismo. Por eso la app trae **una extensión suya** que hace de
depurador, y la app principal le pasa su número de proceso (PID). En ese esquema la app que se depura es Orbital, que está
al frente, así que ya no se suspende al depurador como pasó con DukeX en la 3004.

Siguen haciendo falta LocalDevVPN (o una VPN propia, sin probar), el archivo de emparejamiento y `get-task-allow` (la firma
de desarrollo de paga ya lo trae).

## Comprobado

- StikDebug documenta el JIT integrado en `SUPPORTED_APPS.md` § Built-in JIT y en el `INTEGRATION.md` de StikJIT
  (licencia MPL-2). La app habla `JIT26PrepareRegion` y `JIT26Detach`, el mismo protocolo que ya usan DukeX e iCube.
- Henge (`ios/HengeJITHelper/`, `ios/Henge/JIT/JITBuiltIn.swift`):
  - la extensión es `com.apple.ar.viewer` con `XPCService` de tipo `Application`;
  - se arranca con la API privada de `NSExtension` (`beginExtensionRequest`), como el LiveProcess de LiveContainer.
- En iOS 27, Henge empareja sin Mac: se anuncia como computadora en la red local (`_remotepairing-pairable-host._tcp`) y el
  usuario pone un PIN en Ajustes › Privacidad › Modo desarrollador (`JITPairing.swift`). Así se quitaría también StikDebug
  del emparejamiento.
- Dentro de LiveContainer el JIT integrado no funciona.

## Supuestos (sin comprobar)

- Que la VPN propia de Orbital (packet tunnel) pueda reemplazar a LocalDevVPN.
- Que Orbital necesite `increased-memory-limit` con Dolphin o Xbox adentro.
- Licencia: iCube y DukeX son GPL. Meterlos dentro de Orbital rompe la regla de «ningún núcleo GPL enlazado a Orbital»;
  para Ultra, que es de uso personal, hay que decidirlo.

## Camino y tamaño

| Paso | Qué es | Tamaño |
| --- | --- | --- |
| 1 | Extensión auxiliar en Orbital Ultra, con el patrón de Henge y el idevice que ya usa `ios/Engines/OrbitalJIT` | 3–5 días (pasos 1 y 2, con una prueba de humo) |
| 2 | Orbital pide el modo rápido para sí misma | (va con el paso 1) |
| 3 | El núcleo de iCube como motor dentro de Orbital (`InsideEngines.principal(of:)`) | 2–4 semanas hasta jugable |
| 4 | Xbox igual | otro tanto o más |
| 5 | Emparejamiento dentro de la app (iOS 27) y, más tarde, la VPN propia | — |

**Primera prueba:** una app mínima con la extensión que se prenda el modo rápido a sí misma y ejecute una página recién
escrita. Se mide que la extensión aguante y que la API privada de `NSExtension` funcione con la firma de la cuenta de Fer.

## Riesgos

- La 26.4 ya rompió el JIT una vez.
- La API privada de `NSExtension` y el puente `com.apple.ar.viewer` se pueden cerrar en cualquier versión.
- Que Henge tenga JIT en iOS 27 es una deducción, no un reporte.

## Fuentes

- https://github.com/StikDebug/StikJIT y su `INTEGRATION.md`
- https://github.com/StikDebug/StikDebug/blob/main/SUPPORTED_APPS.md
- https://github.com/Leviidev/Henge
- https://livecontainer.github.io/docs/guides/jit-support
