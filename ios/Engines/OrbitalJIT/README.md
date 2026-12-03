# OrbitalJIT — el modo rápido sin StikDebug (JT-B)

Orbital Ultra abre DukeX ya con el modo rápido (JIT): la abre en pausa, se le pega como depurador por la VPN local de
StikDebug (LocalDevVPN), atiende sus pedidos de memoria con `universal.js` hasta que se suelta y la deja al frente. Sin
pasar por la app StikDebug. Solo Ultra, solo iPhone (nunca la Mac ni el simulador).

## Qué hay aquí

| Carpeta | Qué es |
| --- | --- |
| `Contrato/` | El protocolo `@objc OrbitalModoRapido`. Lo compilan la app y el motor; no se renombra. |
| `Sources/` | Lo que habla con el iPhone con la librería idevice de StikDebug: túnel, lanzar, depurador, latido. |
| `Guion/` | Correr `universal.js` en JavaScriptCore y armar los comandos de memoria. Puro: se prueba sin iPhone. |
| `Recursos/universal.js` | El guion de StikDebug (commit 63713ea), tal cual. |
| `Tests/` | El guion contra un depurador falso. La CI lo corre: `swift test --package-path ios/Engines/OrbitalJIT`. |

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
2. El motor abre DukeX en pausa con `ORBITAL_JUGAR=1`, cerrando la que hubiera (tras soltarse, una app ya no puede pedir
   memoria nueva), y la trae al frente.
3. `universal.js` se pega (`vAttach`) y atiende cada pausa. DukeX, con el parche JT-3, ve la variable, no va a StikDebug,
   toma el pedido del buzón y arranca el juego. Son ~640 pausas y ~20 s.
4. DukeX se suelta (`JIT26Detach`) y sigue sola. Orbital, que estuvo atrás sostenido por una tarea de segundo plano,
   termina.

Si no llega a abrir DukeX (sin VPN, emparejamiento rechazado), Orbital sigue como antes, con StikDebug. Si la abrió y no
terminó (tiempo, se cerró), el telón lo dice al volver.

## Reglas

- El archivo de emparejamiento es una credencial: vive en el llavero compartido y el motor lo lee en memoria. Nunca a
  disco, bitácoras ni git.
- Una app entra al modo rápido de Orbital solo con su parche (lee `ORBITAL_JUGAR`); `RapidModeTests` lo cuida.
- Si cambia la librería de StikDebug, se revisa el motor y se actualiza el sha256 de `motor-jit.sh`.
