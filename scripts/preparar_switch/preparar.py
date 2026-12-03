#!/usr/bin/env python3
"""Prepara un juego de Switch como su propia app de iPhone y la instala por wifi (NS-0, IN-A · LL-A, 2 dic 2026).

Uso (en la Mac):

    python3 -I scripts/preparar_switch/preparar.py --id lm3 --nombre "Luigi's Mansion 3" \
        --partida luigis-mansion-3 --carpeta /ruta/con/los/nsp

Qué hace, en orden: saca las llaves de la Switch del llavero de la Mac a una carpeta temporal (se borra al terminar),
convierte con nxnative (`build_ipa_from_nsp.py --prepare-xcode`), pone en el Info.plist el lugar de su partida
(`OrbitalPartida`), compila y firma con el equipo B7KRCF776Z (`mx.iracheta.orbital.<id>`, su URL es su bundle id) e
instala en el iPhone con `devicectl` (por cable o por wifi, si la Mac y el iPhone están emparejados en la misma red).
Imprime una línea por paso (`paso: …`) para quien lo vigile. Ver README.md.
"""

from __future__ import annotations

import argparse
import base64
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

LLAVERO = "mx.iracheta.orbital.switch"
EQUIPO = "B7KRCF776Z"
MOTORES = Path(os.environ.get("ORBITAL_MOTORES", "/var/tmp/orbital-motores"))
IPHONE = os.environ.get("ORBITAL_IPHONE", "00008160-001A0D5626C0000A")
ID = re.compile(r"^[a-z0-9][a-z0-9-]{0,30}$")


def paso(texto: str) -> None:
    print(f"paso: {texto}", flush=True)


def llaves(destino: Path) -> Path:
    """LL-A: las llaves viven cifradas en el llavero; aquí solo se escriben mientras dura la conversión."""
    for nombre in ("prod.keys", "title.keys"):
        salida = subprocess.run(["security", "find-generic-password", "-s", LLAVERO, "-a", nombre, "-w"],
                                capture_output=True, text=True)
        if salida.returncode != 0:
            if nombre == "prod.keys":
                sys.exit("No están las llaves de la Switch en el llavero (servicio mx.iracheta.orbital.switch). Ver README.")
            continue
        archivo = destino / nombre
        archivo.write_bytes(base64.b64decode(salida.stdout.strip()))
        archivo.chmod(0o600)
    return destino / "prod.keys"


def esperar_turno() -> None:
    """Regla 15: máximo 2 compilaciones a la vez en la Mac, sumando todas las sesiones."""
    while True:
        corriendo = subprocess.run(["pgrep", "-x", "xcodebuild"], capture_output=True, text=True).stdout.split()
        if len(corriendo) < 2:
            return
        time.sleep(20)


def esquema(workspace: Path, nombre: str) -> str:
    lista = subprocess.run(["xcodebuild", "-list", "-workspace", str(workspace)], capture_output=True, text=True).stdout
    for linea in lista.splitlines():
        linea = linea.strip()
        if linea.startswith(f"{nombre} (") and linea.endswith(")"):
            return linea
    sys.exit(f"nxnative no dejó un esquema «{nombre} (…)» en {workspace}")


def preparar(a: argparse.Namespace) -> Path:
    bundle = f"mx.iracheta.orbital.{a.id}"
    trabajo = MOTORES / f"nx-work-{a.id}"
    nxnative = MOTORES / "nxnative"
    with tempfile.TemporaryDirectory(prefix="orbital-llaves-") as temporal:
        os.chmod(temporal, 0o700)
        prod = llaves(Path(temporal))
        paso("convirtiendo")
        env = {**os.environ, "DM_ENTITLEMENTS": str(MOTORES / "mps.entitlements")}
        subprocess.run([str(nxnative / ".venv/bin/python"), "-I", "scripts/build_ipa_from_nsp.py", str(a.carpeta),
                        "-k", str(prod), "--prepare-xcode", "--team-id", EQUIPO, "--bundle-id", bundle,
                        "--app-name", a.nombre, "--work-dir", str(trabajo), "--progress", "lines"],
                       cwd=nxnative, env=env, check=True)
    # Las llaves ya se borraron: lo que sigue no las necesita.
    info = trabajo / "xcode/Gen/Info.plist"
    subprocess.run(["/usr/libexec/PlistBuddy", "-c", "Delete :OrbitalPartida", str(info)], capture_output=True)
    subprocess.run(["/usr/libexec/PlistBuddy", "-c", f"Add :OrbitalPartida string {a.partida}", str(info)], check=True)
    workspace = MOTORES / "NxNative.xcworkspace"
    nombre_esquema = esquema(workspace, a.nombre)
    paso("esperando turno para compilar")
    esperar_turno()
    paso("compilando")
    derivados = trabajo / "xcode-derived-data"
    with open(trabajo / "xcode.log", "w") as bitacora:
        subprocess.run(["xcodebuild", "build", "-workspace", str(workspace), "-scheme", nombre_esquema,
                        "-configuration", "Release", "-destination", "generic/platform=iOS",
                        "-derivedDataPath", str(derivados), "-allowProvisioningUpdates", f"DEVELOPMENT_TEAM={EQUIPO}"],
                       stdout=bitacora, stderr=subprocess.STDOUT, check=True)
    app = derivados / "Build/Products/Release-iphoneos/DmIOS.app"
    plist = subprocess.run(["/usr/libexec/PlistBuddy", "-c", "Print :OrbitalPartida", str(app / "Info.plist")],
                           capture_output=True, text=True).stdout.strip()
    if plist != a.partida:
        sys.exit(f"La app quedó sin su lugar de partida (OrbitalPartida = «{plist}»)")
    return app


def instalar(app: Path, iphone: str) -> None:
    paso("instalando")
    subprocess.run(["xcrun", "devicectl", "device", "install", "app", "--device", iphone, str(app)], check=True)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("--id", required=True, help="id del juego en el iPhone (PhoneGame.id), p. ej. lm3")
    p.add_argument("--nombre", required=True, help="nombre de la app, p. ej. «Luigi's Mansion 3»")
    p.add_argument("--partida", required=True, help="lugar de la partida en la TV (partidas-mecanismo.md)")
    p.add_argument("--carpeta", required=True, type=Path, help="carpeta con los NSP/XCI del juego (base y actualización)")
    p.add_argument("--iphone", default=IPHONE, help="UDID del iPhone")
    p.add_argument("--sin-instalar", action="store_true", help="solo preparar y compilar")
    p.add_argument("--limpiar", action="store_true", help="al terminar, borrar la carpeta de trabajo (8–13 GB)")
    a = p.parse_args()
    if not ID.match(a.id) or not ID.match(a.partida):
        sys.exit("--id y --partida: minúsculas, números y guiones")
    if not a.carpeta.is_dir():
        sys.exit(f"No existe la carpeta {a.carpeta}")
    app = preparar(a)
    if not a.sin_instalar:
        instalar(app, a.iphone)
    if a.limpiar:
        shutil.rmtree(MOTORES / f"nx-work-{a.id}", ignore_errors=True)
    paso("lista")


if __name__ == "__main__":
    main()
