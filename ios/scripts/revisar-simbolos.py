#!/usr/bin/env python3
"""Revisa que una app de consola abra: cada biblioteca de adentro (el ejecutable, Frameworks/*.framework y *.dylib) encuentra
en las otras todo lo que pide de ellas. Si falta algo, iOS la cierra al abrir antes de enseñar nada («Symbol not found»).

14 dic 2026: iCube 13 se cerraba al abrir porque PVLookup subió solo a la 1.2.2, armada con un SQLite más nuevo que el que
trae la app. Regla en docs/producto/emulacion-iphone/parches/README.md («una app de consola no se entrega si no abre»).

Uso: python3 ios/scripts/revisar-simbolos.py <ruta a la .app>   (sale con 1 si falta algo)
"""
import glob
import os
import re
import subprocess
import sys


def nombre_del_ejecutable(app: str) -> str:
    plist = os.path.join(app, "Info.plist")
    salida = subprocess.run(["/usr/libexec/PlistBuddy", "-c", "Print CFBundleExecutable", plist],
                            capture_output=True, text=True).stdout.strip()
    return salida or os.path.basename(app)[:-4]


def bibliotecas(app: str) -> dict[str, str]:
    todas = {}
    ejecutable = nombre_del_ejecutable(app)
    todas[ejecutable] = os.path.join(app, ejecutable)
    for fw in glob.glob(os.path.join(app, "Frameworks", "*.framework")):
        nombre = os.path.basename(fw)[: -len(".framework")]
        todas[nombre] = os.path.join(fw, nombre)
    for dylib in glob.glob(os.path.join(app, "Frameworks", "*.dylib")):
        todas[os.path.basename(dylib)] = dylib
    return {n: r for n, r in todas.items() if os.path.isfile(r)}


def dyld_info(opcion: str, ruta: str) -> str:
    return subprocess.run(["xcrun", "dyld_info", opcion, ruta], capture_output=True, text=True).stdout


def faltantes(app: str) -> list[str]:
    libs = bibliotecas(app)
    exporta = {n: set(re.findall(r"\s(_\S+)", dyld_info("-exports", r))) for n, r in libs.items()}
    problemas = []
    for nombre, ruta in libs.items():
        for linea in dyld_info("-imports", ruta).splitlines():
            m = re.match(r"\s+0x\w+\s+(\S+)\s+(\[weak\]\s+)?\(from (\S+)\)", linea)
            if not m or m.group(2):
                continue
            simbolo, de = m.group(1), m.group(3)
            clave = de if de in exporta else (de + ".dylib" if de + ".dylib" in exporta else None)
            if clave is not None and simbolo not in exporta[clave]:
                problemas.append(f"{nombre} pide {simbolo} a {de}, y {de} no lo tiene")
    return problemas


if __name__ == "__main__":
    if len(sys.argv) != 2 or not sys.argv[1].rstrip("/").endswith(".app"):
        print(__doc__)
        sys.exit(2)
    app = sys.argv[1].rstrip("/")
    malos = faltantes(app)
    for m in malos:
        print("FALTA:", m)
    print(f"{os.path.basename(app)}: {len(bibliotecas(app))} bibliotecas, {len(malos)} símbolos que faltan")
    sys.exit(1 if malos else 0)
