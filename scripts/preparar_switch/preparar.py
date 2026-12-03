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
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

LLAVERO = "mx.iracheta.orbital.switch"
EQUIPO = "B7KRCF776Z"
MOTORES = Path(os.environ.get("ORBITAL_MOTORES", "/var/tmp/orbital-motores"))
IPHONE = os.environ.get("ORBITAL_IPHONE", "00008160-001A0D5626C0000A")
ID = re.compile(r"^[a-z0-9][a-z0-9-]{0,30}$")
TV = os.environ.get("ORBITAL_TV", "https://lenovo-go.taild0bba6.ts.net")
LLAVE_TV = "orbital-tv-mac"  # MC-A: la llave de la Mac en el llavero (servicio orbital-tv-mac, cuenta mac); solo abre juegos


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


def correr(cmd: list[str], vigilar=None, **kw) -> None:
    """Corre un paso largo; cada 30 s le pregunta a `vigilar` si sigue (la TV dice si el iPhone lo canceló)."""
    proceso = subprocess.Popen(cmd, **kw)
    try:
        while True:
            try:
                codigo = proceso.wait(timeout=30)
                break
            except subprocess.TimeoutExpired:
                if vigilar is not None:
                    vigilar()
    except BaseException:
        proceso.terminate()
        try:
            proceso.wait(timeout=20)
        except subprocess.TimeoutExpired:
            proceso.kill()
        raise
    if codigo != 0:
        raise subprocess.CalledProcessError(codigo, cmd[:2])


def preparar(a: argparse.Namespace, avisar=lambda estado: paso(estado), vigilar=None) -> Path:
    bundle = f"mx.iracheta.orbital.{a.id}"
    trabajo = MOTORES / f"nx-work-{a.id}"
    nxnative = MOTORES / "nxnative"
    with tempfile.TemporaryDirectory(prefix="orbital-llaves-") as temporal:
        os.chmod(temporal, 0o700)
        prod = llaves(Path(temporal))
        avisar("convirtiendo")
        env = {**os.environ, "DM_ENTITLEMENTS": str(MOTORES / "mps.entitlements")}
        correr([str(nxnative / ".venv/bin/python"), "-I", "scripts/build_ipa_from_nsp.py", str(a.carpeta),
                        "-k", str(prod), "--prepare-xcode", "--team-id", EQUIPO, "--bundle-id", bundle,
                        "--app-name", a.nombre, "--work-dir", str(trabajo), "--progress", "lines"],
               vigilar, cwd=nxnative, env=env)
    # Las llaves ya se borraron: lo que sigue no las necesita.
    info = trabajo / "xcode/Gen/Info.plist"
    subprocess.run(["/usr/libexec/PlistBuddy", "-c", "Delete :OrbitalPartida", str(info)], capture_output=True)
    if a.partida:
        subprocess.run(["/usr/libexec/PlistBuddy", "-c", f"Add :OrbitalPartida string {a.partida}", str(info)], check=True)
    workspace = MOTORES / "NxNative.xcworkspace"
    nombre_esquema = esquema(workspace, a.nombre)
    paso("esperando turno para compilar")
    esperar_turno()
    avisar("compilando")
    derivados = trabajo / "xcode-derived-data"
    with open(trabajo / "xcode.log", "w") as bitacora:
        correr(["xcodebuild", "build", "-workspace", str(workspace), "-scheme", nombre_esquema,
                        "-configuration", "Release", "-destination", "generic/platform=iOS",
                        "-derivedDataPath", str(derivados), "-allowProvisioningUpdates", f"DEVELOPMENT_TEAM={EQUIPO}"],
               vigilar, stdout=bitacora, stderr=subprocess.STDOUT)
    app = derivados / "Build/Products/Release-iphoneos/DmIOS.app"
    plist = subprocess.run(["/usr/libexec/PlistBuddy", "-c", "Print :OrbitalPartida", str(app / "Info.plist")],
                           capture_output=True, text=True).stdout.strip()
    if a.partida and plist != a.partida:
        sys.exit(f"La app quedó sin su lugar de partida (OrbitalPartida = «{plist}»)")
    return app


def instalar(app: Path, iphone: str) -> None:
    paso("instalando")
    subprocess.run(["xcrun", "devicectl", "device", "install", "app", "--device", iphone, str(app)], check=True)


# --- Con la TV (NS-1, MC-A): la Mac toma los pedidos del iPhone, baja el juego y va diciendo cómo va ----------------------


class Cancelado(Exception):
    """El iPhone lo canceló (la TV ya no tiene el pedido): se deja de armar."""


class TeleApagada(Exception):
    """La TV no contesta: el pedido sigue anotado allá y se retoma en la siguiente vuelta (ES-A)."""


def llave_tv() -> str:
    salida = subprocess.run(["security", "find-generic-password", "-s", LLAVE_TV, "-a", "mac", "-w"],
                            capture_output=True, text=True)
    if salida.returncode != 0:
        sys.exit("Esta Mac no está emparejada con la TV (falta la llave orbital-tv-mac en el llavero). Ver README.")
    return salida.stdout.strip()


class Tele:
    def __init__(self, base: str, llave: str) -> None:
        self.base, self.llave = base.rstrip("/"), llave

    def pedir(self, ruta: str, cuerpo: dict | None = None, rango: int = 0, tiempo: int = 30):
        req = urllib.request.Request(self.base + ruta, method="POST" if cuerpo is not None else "GET",
                                     data=None if cuerpo is None else json.dumps(cuerpo).encode(),
                                     headers={"Authorization": f"Bearer {self.llave}", "Content-Type": "application/json",
                                              **({"Range": f"bytes={rango}-"} if rango else {})})
        try:
            return urllib.request.urlopen(req, timeout=tiempo)
        except urllib.error.HTTPError:
            raise
        except (urllib.error.URLError, TimeoutError, ConnectionError) as exc:
            raise TeleApagada(str(exc)) from exc

    def json(self, ruta: str, cuerpo: dict | None = None) -> dict:
        with self.pedir(ruta, cuerpo) as r:
            return json.loads(r.read() or b"{}")

    def pedidos(self) -> list[dict]:
        return self.json("/api/companion/games/prepare").get("games", [])

    def avisar(self, juego: str, estado: str, avance: float | None = None, detalle: str | None = None) -> None:
        try:
            self.json("/api/companion/games/prepare/state", {"id": juego, "state": estado, "progress": avance,
                                                              "detail": detalle})
        except urllib.error.HTTPError as exc:
            if exc.code == 404:
                raise Cancelado(juego) from exc
            raise
        paso(estado if avance is None else f"{estado} {avance:.0%}")


def bajar(tele: Tele, pedido: dict, destino: Path) -> None:
    """Baja de la TV los archivos del juego (el .nsp y su actualización) a `destino`, por partes: si se corta, sigue donde iba.
    Cada archivo se revisa con su sha256 antes de convertir."""
    juego = urllib.parse.quote(pedido["id"])
    while True:
        try:
            lista = tele.json(f"/api/companion/games/files?id={juego}")
        except urllib.error.HTTPError as exc:
            raise RuntimeError(json.loads(exc.read() or b"{}").get("detail") or f"La TV no da este juego ({exc.code})") from exc
        if "files" in lista:
            break
        tele.avisar(pedido["id"], "bajando", 0, "La TV está preparando el juego")  # 202: la TV calcula la huella
        time.sleep(5)
    total = sum(f["size"] for f in lista["files"]) or 1
    hechos, ultimo = 0, 0.0
    for f in lista["files"]:
        archivo = destino / f["path"]
        if ".." in Path(f["path"]).parts:
            raise RuntimeError("La TV mandó una ruta rara")
        archivo.parent.mkdir(parents=True, exist_ok=True)
        tiene = archivo.stat().st_size if archivo.exists() else 0
        if tiene > f["size"]:
            archivo.unlink()
            tiene = 0
        if tiene < f["size"]:
            ruta = f"/api/companion/games/file?id={juego}&path={urllib.parse.quote(f['path'])}"
            with tele.pedir(ruta, rango=tiene, tiempo=120) as r, open(archivo, "ab" if tiene else "wb") as salida:
                if tiene and r.status != 206:  # la TV no siguió desde donde iba: empezar el archivo de nuevo
                    salida.seek(0)
                    salida.truncate()
                    tiene = 0
                while bloque := r.read(4 << 20):
                    salida.write(bloque)
                    tiene += len(bloque)
                    if time.monotonic() - ultimo > 10:
                        ultimo = time.monotonic()
                        tele.avisar(pedido["id"], "bajando", (hechos + tiene) / total)
        sha = hashlib.sha256()
        with open(archivo, "rb") as entrada:
            while bloque := entrada.read(8 << 20):
                sha.update(bloque)
        if f.get("sha256") and sha.hexdigest() != f["sha256"]:
            archivo.unlink()
            raise RuntimeError(f"{f['path']} llegó dañado; se vuelve a bajar en la siguiente vuelta")
        hechos += f["size"]
    tele.avisar(pedido["id"], "bajando", 1.0)


def iphone_al_alcance(iphone: str) -> bool:
    salida = subprocess.run(["xcrun", "devicectl", "list", "devices"], capture_output=True, text=True).stdout
    return any(iphone in linea and "unavailable" not in linea for linea in salida.splitlines())


def atender(tele: Tele, pedido: dict, iphone: str, limpiar: bool) -> None:
    juego, app_id = pedido["id"], pedido.get("app") or pedido.get("phone") or ""  # una TV de antes no manda `app`
    if not ID.match(app_id):
        tele.avisar(juego, "error", None, "Este juego no tiene un nombre de app válido")
        return
    fuente, trabajo = MOTORES / f"nx-src-{app_id}", MOTORES / f"nx-work-{app_id}"
    app = trabajo / "xcode-derived-data/Build/Products/Release-iphoneos/DmIOS.app"
    vigilar = lambda: tele.avisar(juego, pedido["state"])  # noqa: E731  (cada 30 s: ¿sigue pedido?)
    if pedido["state"] != "instalando" or not app.is_dir():  # «instalando» con la app hecha: solo faltaba el iPhone
        pedido["state"] = "bajando"
        tele.avisar(juego, "bajando", 0)
        bajar(tele, pedido, fuente)
        a = argparse.Namespace(id=app_id, nombre=pedido["title"], partida=pedido.get("partida"), carpeta=fuente)

        def avisar(estado: str) -> None:
            pedido["state"] = estado
            tele.avisar(juego, estado)

        app = preparar(a, avisar, vigilar)
    if not iphone_al_alcance(iphone):
        tele.avisar(juego, "instalando", None, "Esperando a tu iPhone")  # ES-A: se instala en cuanto aparezca
        return
    tele.avisar(juego, "instalando")
    instalar(app, iphone)
    tele.avisar(juego, "lista")
    if limpiar:
        shutil.rmtree(fuente, ignore_errors=True)
        shutil.rmtree(trabajo, ignore_errors=True)


def vuelta(tele: Tele, iphone: str, limpiar: bool) -> int:
    """Atiende los pedidos que no han terminado, uno por uno (convertir pesa: 8–21 min y 8–13 GB). Devuelve cuántos vio."""
    pendientes = [p for p in tele.pedidos() if p.get("state") not in ("lista", "error")]
    for pedido in pendientes:
        try:
            atender(tele, pedido, iphone, limpiar)
        except Cancelado:
            paso(f"cancelado: {pedido['title']}")
            shutil.rmtree(MOTORES / f"nx-work-{pedido.get('app')}", ignore_errors=True)
        except TeleApagada:
            raise
        except Exception as exc:  # noqa: BLE001  (un juego que falla no detiene a los demás)
            try:
                tele.avisar(pedido["id"], "error", None, str(exc)[:200] or type(exc).__name__)
            except (Cancelado, TeleApagada, urllib.error.HTTPError):
                pass
    return len(pendientes)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("--tv", nargs="?", const=TV, help="tomar los pedidos del iPhone desde la TV (NS-1); sin URL, la de casa")
    p.add_argument("--una-vez", action="store_true", help="con --tv: atender lo pendiente y salir (para launchd)")
    p.add_argument("--id", help="id del juego en el iPhone (PhoneGame.id), p. ej. lm3")
    p.add_argument("--nombre", help="nombre de la app, p. ej. «Luigi's Mansion 3»")
    p.add_argument("--partida", help="lugar de la partida en la TV (partidas-mecanismo.md)")
    p.add_argument("--carpeta", type=Path, help="carpeta con los NSP/XCI del juego (base y actualización)")
    p.add_argument("--iphone", default=IPHONE, help="UDID del iPhone")
    p.add_argument("--sin-instalar", action="store_true", help="solo preparar y compilar")
    p.add_argument("--limpiar", action="store_true", help="al terminar, borrar la carpeta de trabajo (8–13 GB)")
    a = p.parse_args()
    if a.tv:
        tele = Tele(a.tv, llave_tv())
        while True:
            try:
                vuelta(tele, a.iphone, a.limpiar)
            except TeleApagada as exc:
                paso(f"esperando a la TV ({exc})")
            if a.una_vez:
                return
            time.sleep(60)
    if not (a.id and a.nombre and a.partida and a.carpeta):
        p.error("sin --tv hacen falta --id, --nombre, --partida y --carpeta")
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
