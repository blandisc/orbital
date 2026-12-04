# icono_de_consola

Arma el ícono de una app de consola (iCube, DukeX, las de Switch): el de Orbital con el nombre de la consola abajo, para
que en el iPhone se vean de la misma familia (UJ-4, 3 dic 2026).

```bash
/var/tmp/venv-orbital/bin/python scripts/icono_de_consola/icono_de_consola.py GameCube icon.png
```

Necesita Pillow. Lee el ícono de Orbital de `ios/App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png`. La receta
de cada app (dónde va el PNG) está en `docs/producto/emulacion-iphone/parches/README.md`.
