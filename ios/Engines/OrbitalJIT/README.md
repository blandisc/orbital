# OrbitalJIT — el modo rápido sin StikDebug (JT-B)

Orbital Ultra abre DukeX ya con el modo rápido (JIT): la abre en marcha, se le pega como depurador por la VPN local de
StikDebug (LocalDevVPN) y atiende sus pedidos de memoria con `universal.js` hasta que se suelta. Sin pasar por la app
StikDebug. Solo Ultra, solo iPhone (nunca la Mac ni el simulador).

**Prendido para DukeX (3 dic 2026, noche).** La versión 1 abría DukeX en pausa y colgó el iPhone de Fer (pantalla negra,
sin poder reiniciar). La 2 (abre en marcha, con vigilante) y DukeX con 2 pedidos al depurador se probaron esa noche en su
iPhone: Battlefront II abrió en ~5 s sin StikDebug (`rastro.log`: «abierta por Orbital con el modo rápido»;
`latest.log`: `camino=vista-de-escritura pedidos=2`). Otra app entra a `GameEngine.rapidBundleID` solo tras probarla igual.
Regla: un juego nunca deja la pantalla negra esperando (`docs/ios-interfaz.md`).

## Qué hay aquí

| Carpeta | Qué es |
| --- | --- |
| `Contrato/` | El protocolo `@objc OrbitalModoRapido`. Lo compilan la app y el motor; no se renombra. |
| `Sources/` | Lo que habla con el iPhone con la librería idevice de StikDebug: túnel, lanzar, depurador, latido. |
| `Guion/` | Correr `universal.js` en JavaScriptCore y armar los comandos de memoria. Puro: se prueba sin iPhone. |
| `Recursos/universal.js` | El guion de StikJIT (commit a9ccad9, MPL-2.0; el mismo de StikDebug, que es AGPL), con la bitácora detallada. |
| `Tests/` | El guion contra un depurador falso y el vigilante (`VigilanteTests`). La CI lo corre: `swift test --package-path ios/Engines/OrbitalJIT`. |

## Armarlo

```bash
ios/scripts/motor-jit.sh
```

Copia la librería (`libidevice_ffi.a`, revisada por su sha256) de `/var/tmp/orbital-motores/stikdebug` a
`ios/Vendor/idevice`, compila y deja `ios/Vendor/motores/jit/iphoneos/OrbitalJIT.framework` (~35 MB). `ios/Vendor` no va
a git. El paso «Motores de juego dentro» de `ios/App/project.yml` lo copia y firma solo en Ultra y en el iPhone; la app lo
carga con `InsideEngines.principal(of: "OrbitalJIT")` (`RapidLaunch.swift`).

## Cómo va un «Jugar» de Xbox

1. Orbital deja el pedido en el buzón de DukeX y revisa el modo rápido (emparejamiento, wifi, VPN: `RapidModeProbe`).
2. El motor abre DukeX **en marcha, nunca en pausa**, con `ORBITAL_JUGAR=1`, cerrando la que hubiera (tras soltarse, una
   app ya no puede pedir memoria nueva). Desde ahí la cuida el `Vigilante`: con la app detenida, 5 s sin respuesta del
   depurador y la cierra desde su propio túnel. DukeX, por su lado, espera al depurador 5 s como mucho y si no, StikDebug.
3. `universal.js` se pega (`vAttach`) y atiende cada pausa. DukeX, con el parche JT-3, ve la variable, no va a StikDebug,
   toma el pedido del buzón y arranca el juego. Son ~640 pausas y ~20 s.
4. DukeX se suelta (`JIT26Detach`) y sigue sola. Orbital, que estuvo atrás sostenido por una tarea de segundo plano,
   termina.

Si algo falla (sin VPN, emparejamiento, el vigilante la cerró, tiempo), la app no se queda detenida: el motor la cierra y
Orbital dice «No se pudo activar el modo rápido; abriendo como antes», vuelve a dejar el pedido y abre por StikDebug.

## Emparejar con PIN (SD-A, 4 dic 2026)

`Sources/Emparejamiento.swift` empareja el iPhone sin StikDebug ni Mac (iOS 27): anuncia la app como computadora
(`_remotepairing-pairable-host._tcp`), Fer la toca en Ajustes › Privacidad y seguridad › Modo desarrollador y escribe el PIN.
Se pide por el contrato (`emparejar` y `cancelarEmparejamiento`, opcionales) y devuelve el archivo en memoria; quien lo guarda
en el llavero y sostiene la app mientras tanto (tarea continua) es Orbital (`PinPairingRunner`). Versión del motor: 3.

## Reglas

- El archivo de emparejamiento es una credencial: vive en el llavero compartido y el motor lo lee en memoria. Nunca a
  disco, bitácoras ni git.
- Una app entra al modo rápido de Orbital solo con su parche (lee `ORBITAL_JUGAR`); `RapidModeTests` lo cuida.
- Si cambia la librería de StikDebug, se revisa el motor y se actualiza el sha256 de `motor-jit.sh`.
