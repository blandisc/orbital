#!/usr/bin/env python3
"""Revisa que una app de consola abra: cada biblioteca de adentro (el ejecutable, Frameworks/*.framework y *.dylib, y las
extensiones de PlugIns/*.appex) trae consigo las bibliotecas que pide por `@rpath` y encuentra en ellas todo lo que les pide.
Si falta algo, iOS la cierra al abrir antes de enseñar nada («Library not loaded» o «Symbol not found»).

14 dic 2026: iCube 13 se cerraba al abrir porque PVLookup subió solo a la 1.2.2, armada con un SQLite más nuevo que el que
trae la app. Regla en docs/producto/emulacion-iphone/parches/README.md («una app de consola no se entrega si no abre»).

Uso: python3 ios/scripts/revisar-simbolos.py <ruta a la .app>   (sale con 1 si falta algo, con 2 si no se pudo revisar)
"""
import glob
import os
import re
import subprocess
import sys


class NoSePudo(Exception):
    pass


def ejecutable(paquete: str) -> str:
    plist = os.path.join(paquete, "Info.plist")
    salida = subprocess.run(["/usr/libexec/PlistBuddy", "-c", "Print CFBundleExecutable", plist],
                            capture_output=True, text=True).stdout.strip()
    return os.path.join(paquete, salida or os.path.splitext(os.path.basename(paquete))[0])


def bibliotecas(app: str) -> dict[str, str]:
    """Nombre → ruta de lo que se carga: la app, sus extensiones y sus frameworks y dylibs."""
    todas = {os.path.basename(app)[:-4]: ejecutable(app)}
    for appex in glob.glob(os.path.join(app, "PlugIns", "*.appex")):
        todas[os.path.basename(appex)] = ejecutable(appex)
    for carpeta in [app] + glob.glob(os.path.join(app, "PlugIns", "*.appex")):
        for fw in glob.glob(os.path.join(carpeta, "Frameworks", "*.framework")):
            nombre = os.path.basename(fw)[: -len(".framework")]
            todas.setdefault(nombre, os.path.join(fw, nombre))
        for dylib in glob.glob(os.path.join(carpeta, "Frameworks", "*.dylib")):
            todas.setdefault(os.path.basename(dylib), dylib)
    return {n: r for n, r in todas.items() if os.path.isfile(r)}


def dyld_info(opcion: str, ruta: str) -> str:
    r = subprocess.run(["xcrun", "dyld_info", opcion, ruta], capture_output=True, text=True)
    if r.returncode != 0:
        raise NoSePudo(f"dyld_info {opcion} {ruta}: {r.stderr.strip() or r.returncode}")
    return r.stdout


def nombre_de_dependencia(camino: str) -> str:
    """`@rpath/SQLite.framework/SQLite` → `SQLite`; `@rpath/libslirp.0.dylib` → `libslirp.0.dylib`."""
    base = os.path.basename(camino)
    return base


def faltantes(app: str) -> list[str]:
    libs = bibliotecas(app)
    problemas = []
    for nombre, ruta in libs.items():
        seccion = ""
        for linea in dyld_info("-dependents", ruta).splitlines():
            if re.match(r"\s+-\w+:", linea):
                seccion = linea.strip()
                continue
            m = re.match(r"\s+(\S*)\s+(@(?:rpath|executable_path|loader_path)/\S+)\s*$", linea)
            if seccion != "-linked_dylibs:" or not m:
                continue
            atributos, camino = m.group(1), m.group(2)
            dep = nombre_de_dependencia(camino)
            if dep not in libs and "weak" not in atributos:
                problemas.append(f"{nombre} carga {camino}, y la app no lo trae")
    exporta = {n: set(re.findall(r"\s(_\S+)", dyld_info("-exports", r))) for n, r in libs.items()}
    for nombre, ruta in libs.items():
        for linea in dyld_info("-imports", ruta).splitlines():
            m = re.match(r"\s+0x\w+\s+(\S+)\s+(\[weak-import\]\s+)?\(from (\S+)\)", linea)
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
    try:
        malos = faltantes(app)
    except NoSePudo as e:
        print("No se pudo revisar:", e)
        sys.exit(2)
    for m in malos:
        print("FALTA:", m)
    print(f"{os.path.basename(app)}: {len(bibliotecas(app))} bibliotecas, {len(malos)} cosas que faltan")
    sys.exit(1 if malos else 0)
