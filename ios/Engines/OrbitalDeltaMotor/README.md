# Motor de Delta dentro de Orbital (DL-A)

Game Boy, Game Boy Color, GBA y DS se juegan **dentro** de Orbital Ultra en el iPhone con DeltaCore y sus núcleos
(VBA-M, Gambatte, melonDS). La app Delta (`mx.iracheta.orbital.portatiles`) queda de respaldo.

## Cómo funciona

- `Contrato/OrbitalMotorJuego.swift`: el contrato. Lo compilan la app y el motor; se unen por el nombre de Objective-C.
- `Sources/OrbitalDeltaMotor.swift`: el adaptador (clase principal del framework).
- `Piel/hacer-piel.swift`: la piel de Orbital (la estándar). Toma el `info.json` de la estándar de cada núcleo (mismos
  lugares de toque, todas las posturas y el Duo) y dibuja arte propio; el botón de menú es la marca «◉ Orbital». GBA y
  GB/GBC no traen acomodo para el Duo abierto: se arma aquí (parado, juego y control a todo el ancho; acostado, el juego
  grande con los botones en las orillas); en el DS crece la pantalla de arriba. La corre
  `motor-delta.sh` y deja `Orbital-{gba,gbc,nds}.deltaskin` en `Recursos/` (no va a git).
- `ios/scripts/motor-delta.sh` arma todo una vez (no lo hace la compilación de Orbital ni la CI) y lo deja en
  `ios/Vendor/motores/delta/{iphoneos,iphonesimulator}/` con `manifiesto.txt` (commits y sha256). `ios/Vendor` no va a git.
- El paso «Motores de juego dentro» de `ios/App/project.yml` lo copia a `Orbital.app/Frameworks` **solo** en Ultra, en
  iPhone o su simulador, nunca en la Mac, y solo si existe. `EngineEditionTests` lo cuida.
- La app lo carga al primer «Jugar» (`App/Sources/Platform/InsideEngines.swift`). Sin motor, «Jugar» abre la app Delta.

## Correrlo

```bash
ios/scripts/motor-delta.sh            # usa /var/tmp/orbital-motores/delta (con sus submódulos)
```

Necesita Xcode y `xcodegen`. Tarda ~5 min. La piel estándar del DS (30 MB, trae las del Duo) se cambia por la de
Orbital al copiar el núcleo (L1): queda de respaldo con la misma forma y el motor baja unos 30 MB por plataforma. Compila
en `/tmp/dd-motor-delta` y espera turno si ya hay dos `xcodebuild` en la Mac. Si otra sesión arma el motor a la vez,
usa tus carpetas: `MOTOR_TRABAJO=/var/tmp/motor-delta-work-<algo> MOTOR_DD=/tmp/dd-motor-delta-<algo>`.

## Probarlo en el simulador

Un ROM propio de prueba (nunca uno de Fer) en la carpeta compartida del simulador:
`<grupo group.mx.iracheta.orbital.juegos>/Juegos/delta/emerald/<algo>.gba`, y abrir con
`-demo -demo-mute -demo-no-idle -demo-games -demo-tab 4 -demo-game emerald -demo-game-launch -demo-engines -demo-skin`.
La compilación del simulador debe ir firmada (`CODE_SIGN_IDENTITY=-`, no `CODE_SIGNING_ALLOWED=NO`) para tener el grupo.
`-demo-skin` muestra la piel aunque haya mando: el simulador trae uno («Gamepad») y sin la bandera la piel se esconde.
ROMs de prueba en `/var/tmp/motor-delta-work`: `rom-trucos` (trucos de GBA), `rom-gb`, `rom-ds` y `rom-pausa` (magenta al
arrancar, amarillo al apretar algo, solo en la RAM: si al volver a abrir sale amarillo, siguió en el instante guardado).
Los botones de la piel piden un toque largo (~1 s) en el simulador; un toque corto dura menos que un cuadro del juego.
