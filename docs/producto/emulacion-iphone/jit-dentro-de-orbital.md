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

## Plan de la prueba GC-B y SD-A (Fernando eligió las dos el 4 dic 2026)

Leído el código real de Henge, Husk, StikJIT e idevice (4 dic). Casi todo ya está en Orbital: la librería
`ios/Vendor/idevice/libidevice_ffi.a` trae el túnel, el depurador y **también el emparejamiento sin Mac**
(`pairable_host_prepare`, `pairable_host_accept_fd`, `rp_pairing_file_to_bytes`).

**Licencias**: Henge y Husk son GPL-2.0: no se copia su código. Se escribe de cero con el `INTEGRATION.md` de StikJIT
(MPL-2.0), que documenta el mismo diseño. `universal.js` se toma de StikJIT (MPL-2.0), no de StikDebug (AGPL).

### GC-B: Orbital se da el modo rápido a sí misma

1. **Extensión auxiliar** `OrbitalJITHelper` (bundle `<ultra>.JITHelper`, iOS 26+, sin entitlements ni grupo):
   `CFBundlePackageType XPC!`, `NSExtensionPointIdentifier com.apple.ar.viewer`, `NSExtensionActivationRule
   FALSEPREDICATE`, `XPCService {ServiceType: Application, _MultipleInstances: true, _ProcessType: App}`,
   `NSBonjourServices [_remotepairing._tcp]`.
2. **Orbital la arranca** con la API privada de `NSExtension` (ExtensionFoundation: `extensionWithIdentifier:error:`,
   `beginExtensionRequestWithInputItems:completion:`, `pidForRequestIdentifier:`), y le pasa en `userInfo` del
   `NSExtensionItem` su PID, el emparejamiento (del llavero compartido) y el puerto. No hace falta grupo.
3. **La extensión** reusa del motor `OrbitalJIT`: túnel (`tunnel_create_rppairing`), `remote_server_connect_rsd`,
   `debug_proxy_connect_rsd`, el guion y `PuertoRemoto`. No reusa lanzar ni el vigilante: la app depurada es Orbital, que
   está al frente. Termina el pedido cuando el guion se suelta (así vive justo lo que dura el depurador).
4. **Orbital, de su lado** (C y ensamblador nuevos): guarda contra `SIGTRAP`, espera `CS_DEBUGGED`, pide una región
   (`brk #0xf00d`, x16=1), hace una vista de escritura (`vm_remap`), escribe `mov w0,#42; ret`, la corre y ve 42, y se
   suelta (x16=0).
5. **Sale bien si**: la extensión arranca con la firma del equipo, Orbital queda depurada, la función devuelve 42 y la
   app sigue viva tras soltarse.

Nuevo además: montar la imagen de desarrollo (DDI) tras un reinicio; hoy lo hace StikDebug. Sigue haciendo falta
LocalDevVPN (Henge y Husk también la piden; una VPN propia queda sin probar).

### SD-A: emparejar con PIN (iOS 27)

`pairable_host_prepare` → anunciar `_remotepairing-pairable-host._tcp` con `DNSServiceRegister` (solo permiso de red
local) → `pairable_host_accept_fd` → `rp_pairing_file_to_bytes` al llavero compartido. Fer toca el host «Orbital» en
Ajustes › Privacidad › Modo desarrollador y escribe el PIN de 6 cifras que Orbital muestra (con
`BGContinuedProcessingTask` y una notificación; 5 min). Ojo: cada emparejamiento nuevo invalida el anterior, incluido el
de StikDebug si usa la misma identidad.

### Riesgos

- La API privada y el punto `com.apple.ar.viewer` se pueden cerrar en cualquier iOS (la 26.4 ya rompió el JIT una vez).
- Sin probar: que iOS 27 arranque esa extensión con nuestro perfil.
- Toda región se pide antes de soltarse: el motor reserva memoria de una vez (Henge, 0.5 a 1.5 GB).

## Resultado de la prueba (4 dic 2026, noche, iPhone de Fer, iOS 27): SALIÓ BIEN

- **SD-A**: «Emparejar con PIN» funcionó (Fer tocó «Orbital» en Modo desarrollador y escribió el PIN de la burbuja). La
  primera vez iOS cortó la tarea continua porque no avisaba avance; arreglado (987901ec): avance cada segundo y el PIN en
  su título. Emparejamiento de 501 bytes en el llavero compartido (`modo-rapido.emparejamiento-pin`), sin StikDebug.
- **GC-B**: con ese emparejamiento, «Prueba JIT» se dio el modo rápido a sí misma en **1.7 s** (2 pausas): depurada a
  los 1.6 s, región preparada, la función escrita al vuelo devolvió 42 con depurador y otra vez tras soltarse
  (`P_TRACED` = 0). La extensión `com.apple.ar.viewer` arrancó con la firma del equipo B7KRCF776Z.

Lo que sigue: SD-A dentro de Orbital (Ajustes › Juegos › Modo rápido: «Emparejar con PIN» en vez de importar el archivo
de StikDebug) y, con el OK de Fer, GC-C (el núcleo de iCube dentro de Orbital, 2 a 4 semanas).

## SD-A en Orbital (4 dic 2026)

«Emparejar con PIN» ya vive dentro de Orbital (Ajustes › Juegos › Modo rápido); importar el archivo de StikDebug queda como
segunda opción. Lo mismo que la prueba, ahora en el motor y en la app:

- **Motor** (`OrbitalJIT 3`): `Emparejamiento.swift` anuncia la app, espera 5 minutos en tramos de 1 s (para poder
  cancelar) y entrega el archivo en memoria por el contrato (`emparejar(nombre:pin:terminado:)` y `cancelarEmparejamiento()`,
  ambos `@objc optional`: un motor viejo carga y la app dice que le falta el motor). Problemas: «tiempo», «cancelado»,
  «red», «fallo: …».
- **App**: `PinPairingRunner` (tarea continua `mx.iracheta.orbital.pairing.pin` con avance cada segundo, el PIN en su título
  y en una notificación; guarda con `RapidMode.savePairingFile`) y `PinPairingSheet` (los pasos, el PIN grande, cancelar y
  reintentar). Los pasos y los textos de la tarea salen de `PinPairing` (OrbitalCore, con pruebas). `Info.plist`:
  `NSBonjourServices` con `_remotepairing-pairable-host._tcp`.
- **Demo**: `-demo-pin ok|tiempo|red` finge el motor en el simulador (con `-demo-rapid sin-emparejar`).
- **TV**: no tiene nada de esto (el emparejamiento es del iPhone).
- **Sin probar en el iPhone** al escribir esto: la hoja y los pasos solo se vieron en el simulador.
