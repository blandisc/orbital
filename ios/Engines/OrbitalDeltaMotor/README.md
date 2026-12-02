# Motor de Delta dentro de Orbital (DL-A)

Game Boy, Game Boy Color, GBA y DS se juegan **dentro** de Orbital Ultra en el iPhone con DeltaCore y sus núcleos
(VBA-M, Gambatte, melonDS). La app Delta (`mx.iracheta.orbital.portatiles`) queda de respaldo.

## Cómo funciona

- `Contrato/OrbitalMotorJuego.swift`: el contrato. Lo compilan la app y el motor; se unen por el nombre de Objective-C.
- `Sources/OrbitalDeltaMotor.swift`: el adaptador (clase principal del framework).
- `ios/scripts/motor-delta.sh` arma todo una vez (no lo hace la compilación de Orbital ni la CI) y lo deja en
  `ios/Vendor/motores/delta/{iphoneos,iphonesimulator}/` con `manifiesto.txt` (commits y sha256). `ios/Vendor` no va a git.
- El paso «Motores de juego dentro» de `ios/App/project.yml` lo copia a `Orbital.app/Frameworks` **solo** en Ultra, en
  iPhone o su simulador, nunca en la Mac, y solo si existe. `EngineEditionTests` lo cuida.
- La app lo carga al primer «Jugar» (`App/Sources/Platform/InsideEngines.swift`). Sin motor, «Jugar» abre la app Delta.

## Correrlo

```bash
ios/scripts/motor-delta.sh            # usa /var/tmp/orbital-motores/delta (con sus submódulos)
```

Necesita Xcode y `xcodegen`. Tarda ~5 min y pesa ~40 MB por plataforma (30 MB son la piel estándar del DS, que trae
las del Duo). Compila en `/tmp/dd-motor-delta` y espera turno si ya hay dos `xcodebuild` en la Mac.

## Probarlo en el simulador

Un ROM propio de prueba (nunca uno de Fer) en la carpeta compartida del simulador:
`<grupo group.mx.iracheta.orbital.juegos>/Juegos/delta/emerald/<algo>.gba`, y abrir con
`-demo -demo-mute -demo-no-idle -demo-games -demo-tab 4 -demo-game emerald -demo-game-launch -demo-engines -demo-skin`.
La compilación del simulador debe ir firmada (`CODE_SIGN_IDENTITY=-`, no `CODE_SIGNING_ALLOWED=NO`) para tener el grupo.
`-demo-skin` muestra la piel aunque haya mando: el simulador trae uno («Gamepad») y sin la bandera la piel se esconde.
Los botones de la piel piden un toque largo (~1 s) en el simulador; un toque corto dura menos que un cuadro del juego.
