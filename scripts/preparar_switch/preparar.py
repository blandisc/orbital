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
import http.client
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import traceback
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
GB = 1_000_000_000
# Lo que pide el armado además del juego: la carpeta de trabajo de nxnative (8–13 GB) y un margen para no llenar el disco.
HOLGURA = 2 * GB
# Un pedido que la Mac empezó y nunca terminó (el proceso murió a la mitad) se intenta a lo más estas veces.
TOPE_INTENTOS = 3
# Con la app ya armada, cuánto espera la Mac a que el iPhone la acepte (bloqueado, lejos o sin espacio) antes de rendirse.
# Mientras, la app se queda armada y cada vuelta lo vuelve a intentar.
TOPE_ESPERA_IPHONE = 48 * 3600
# Lo más que puede tardar `devicectl install` en una vuelta (un iPhone bloqueado puede no contestar nunca).
TOPE_INSTALAR = 15 * 60

# 1 (revisión del 14 dic 2026): «no se puede convertir» es definitivo (no se ofrece pedirlo otra vez y se borra lo bajado),
# así que solo sale con la firma de «no soportado» de nxnative, al principio de una línea de su salida. Sumar aquí las que
# se vean de verdad. Todo lo demás (sin espacio, sin memoria, llaves viejas, la licencia de Xcode) es «general».
NO_SOPORTADO = re.compile(r"(?im)^\s*(error:\s*)?(unsupported|not supported|notsupportederror|no soportado)\b")
SIN_ESPACIO = re.compile(r"(?i)no space left on device|\bENOSPC\b|disk (is )?full|not enough (free )?(disk )?space")
# devicectl con el iPhone lleno.
SIN_ESPACIO_IPHONE = re.compile(r"(?i)\benough\s+(free\s+)?(storage|space)|insufficient\s+(storage|space)|no space left|out of space")
BITACORA = "~/Library/Logs/orbital-preparar-switch.log"
_ultima_linea = ""


def paso(texto: str) -> None:
    """Una línea por paso, con su fecha; la misma línea seguida (la TV apagada toda la noche) no se repite."""
    global _ultima_linea
    if texto == _ultima_linea:
        return
    _ultima_linea = texto
    print(f"{time.strftime('%Y-%m-%d %H:%M:%S')} paso: {texto}", flush=True)


class Falla(Exception):
    """Lo que no deja terminar un pedido, dicho para Fer en español: qué falta y cómo arreglarlo. `motivo` lo lee el
    iPhone; «no-convertible» quiere decir que pedirlo otra vez volvería a fallar (no se ofrece «Pedirlo otra vez»)."""

    def __init__(self, motivo: str, texto: str) -> None:
        super().__init__(texto)
        self.motivo, self.texto = motivo, texto


# Los textos que ve Fer (iPhone y TV). El iPhone los repite en `SwitchPrep.swift`; tests/test_preparar_switch.py los cuida.
TEXTOS = {
    "sin-convertidor": "Falta el convertidor en tu Mac: hay que armar nxnative otra vez",
    "sin-xcode": "Falta Xcode en tu Mac: instálalo y ábrelo una vez",
    "sin-llaves": "Faltan las llaves de la Switch en tu Mac: guárdalas en su llavero",
    "sin-partidas": "Falta OrbitalPartidas junto al vigilante de tu Mac: vuelve a instalarlo",
    "sin-espacio": "Tu Mac no tiene espacio: libera {gb} GB",
    # 5: se llenó a la mitad y no se sabe cuánto falta: sin cifra inventada.
    "sin-espacio-sin-cifra": "Tu Mac se quedó sin espacio: libera espacio y pídelo otra vez",
    "sin-espacio-iphone": "Tu iPhone no tiene espacio: libera espacio en él y se instala solo",
    "no-convertible": "Este juego no se puede convertir",
    # Con una TV que dice «No se puede convertir» (switch_no_convertible) el detail es el porqué, sin repetir el título.
    "no-convertible-porque": "Este juego usa algo que tu Mac aún no sabe convertir",
    "sin-iphone": "Tu iPhone no contestó: desbloquéalo y déjalo cerca de tu Mac",
    "intentos": "Tu Mac lo intentó {n} veces y no pudo terminar",
    "sin-nombre": "Este juego no tiene un nombre de app válido",
    "general": "Algo falló en tu Mac; el detalle está en su bitácora",
}


def falla(motivo: str, **datos) -> Falla:
    return Falla(motivo, TEXTOS[motivo].format(**datos))


def llaves(destino: Path) -> Path:
    """LL-A: las llaves viven cifradas en el llavero; aquí solo se escriben mientras dura la conversión."""
    for nombre in ("prod.keys", "title.keys"):
        salida = subprocess.run(["security", "find-generic-password", "-s", LLAVERO, "-a", nombre, "-w"],
                                capture_output=True, text=True)
        if salida.returncode != 0:
            if nombre == "prod.keys":
                raise falla("sin-llaves")
            continue
        archivo = destino / nombre
        archivo.write_bytes(base64.b64decode(salida.stdout.strip()))
        archivo.chmod(0o600)
    return destino / "prod.keys"


def esperar_turno(vigilar=None) -> None:
    """Regla 15: máximo 2 compilaciones a la vez en la Mac, sumando todas las sesiones. Mientras espera, sigue diciendo
    que está viva (el latido) y se entera si el iPhone canceló."""
    while True:
        corriendo = subprocess.run(["pgrep", "-x", "xcodebuild"], capture_output=True, text=True).stdout.split()
        if len(corriendo) < 2:
            return
        if vigilar is not None:
            vigilar()
        time.sleep(20)


def esquema(workspace: Path, nombre: str) -> str:
    """El esquema que dejó nxnative. Si `xcodebuild -list` no corre (licencia sin aceptar, Xcode movido), es Xcode; si
    corre y no está el esquema, algo falló en el armado (no el juego): «general», que se puede pedir otra vez."""
    lista = subprocess.run(["xcodebuild", "-list", "-workspace", str(workspace)], capture_output=True, text=True)
    if lista.returncode != 0:
        paso(f"xcodebuild -list no pudo: {(lista.stderr or '').strip()[-300:]}")
        if re.search(r"(?i)license|xcode-select|requires xcode|developer directory", lista.stderr or ""):
            raise falla("sin-xcode")
        raise falla("general")
    for linea in lista.stdout.splitlines():
        linea = linea.strip()
        if linea.startswith(f"{nombre} (") and linea.endswith(")"):
            return linea
    paso(f"nxnative no dejó el esquema «{nombre}»")
    raise falla("general")


def falla_de_salida(texto: str) -> Falla:
    """1: qué quiere decir que nxnative haya fallado, por lo que dijo. Lo definitivo solo con su firma."""
    if SIN_ESPACIO.search(texto):
        return Falla("sin-espacio", TEXTOS["sin-espacio-sin-cifra"])
    if NO_SOPORTADO.search(texto):
        return falla("no-convertible")
    return falla("general")


def correr(cmd: list[str], vigilar=None, limite: float | None = None, **kw) -> None:
    """Corre un paso largo; cada 30 s le pregunta a `vigilar` si sigue (la TV dice si el iPhone lo canceló). Con `limite`
    (segundos), lo detiene si tarda más y avisa con TimeoutExpired."""
    proceso = subprocess.Popen(cmd, **kw)
    inicio = time.monotonic()
    try:
        while True:
            try:
                codigo = proceso.wait(timeout=30 if limite is None else max(1, min(30, limite - (time.monotonic() - inicio))))
                break
            except subprocess.TimeoutExpired:
                if limite is not None and time.monotonic() - inicio >= limite:
                    raise subprocess.TimeoutExpired(cmd[:2], limite) from None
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


def ultima_linea_util(archivo: Path) -> str:
    """Lo último que dijo nxnative o xcodebuild (para la bitácora, no para Fer)."""
    try:
        lineas = [x.strip() for x in archivo.read_text(errors="replace").splitlines() if x.strip()]
    except OSError:
        return ""
    return lineas[-1][:300] if lineas else ""


def partidas_fuente() -> Path | None:
    """OrbitalPartidas: junto al vigilante instalado (agente.sh lo copia) o, desde el repo, en ios/Engines."""
    aqui = Path(__file__).resolve().parent
    for carpeta in (Path(os.environ["ORBITAL_PARTIDAS"]) if os.environ.get("ORBITAL_PARTIDAS") else None,
                    aqui / "OrbitalPartidas", aqui.parents[1] / "ios/Engines/OrbitalPartidas" if len(aqui.parents) > 1 else None):
        if carpeta is not None and (carpeta / "copiar-a-motor.sh").is_file():
            return carpeta
    return None


# Lo que copiar-a-motor.sh deja y dónde lo espera nxnative (dm/ios/Sources, como en nxnative.patch).
PARTIDAS_EN_NXNATIVE = {"OrbitalPartidas.swift": "OrbitalPartidas.swift", "Partida.swift": "OrbitalPartida.swift",
                        "StoredZip.swift": "OrbitalStoredZip.swift"}


def piezas_de_partidas(guion: Path) -> tuple[list[str], list[str]]:
    """Lee de copiar-a-motor.sh qué piezas se suman en OrbitalPartidas.swift (su `cat`) y cuáles van aparte (su `cp`).
    Una sola lista: si alguien agrega una pieza al guion, cada juego de Switch la lleva también."""
    suma: list[str] = []
    aparte: list[str] = []
    for linea in guion.read_text(encoding="utf-8").splitlines():
        linea = linea.strip()
        piezas = re.findall(r'"\$src/([^"]+\.swift)"', linea)
        if linea.startswith("cat "):
            suma = piezas
        elif linea.startswith("cp "):
            aparte = piezas
    if not suma or not aparte:
        raise falla("sin-partidas")
    return suma, aparte


def copiar_partidas(nxnative: Path, fuente: Path | None = None) -> None:
    """7e (14 dic 2026): cada juego se arma con el OrbitalPartidas de hoy (la pausa, el botón de inicio, el latido), no con
    el que traía nxnative.patch cuando se aplicó. Sigue la lista de copiar-a-motor.sh, la misma que las otras apps de
    consola, pero copia con Python: sin shell, para que también corra (y se pruebe) en Windows."""
    fuente = fuente or partidas_fuente()
    if fuente is None:
        raise falla("sin-partidas")
    src = fuente / "Sources/OrbitalPartidas"
    suma, aparte = piezas_de_partidas(fuente / "copiar-a-motor.sh")
    faltan = [n for n in suma + aparte if not (src / n).is_file()]
    if faltan:
        raise falla("sin-partidas")
    with tempfile.TemporaryDirectory(prefix="orbital-partidas-") as temporal:
        armado = Path(temporal)
        with open(armado / "OrbitalPartidas.swift", "wb") as salida:
            for nombre in suma:
                with open(src / nombre, "rb") as pieza:
                    shutil.copyfileobj(pieza, salida)
        for nombre in aparte:
            shutil.copyfile(src / nombre, armado / nombre)
        destino = nxnative / "dm/ios/Sources"
        destino.mkdir(parents=True, exist_ok=True)
        for origen, nombre in PARTIDAS_EN_NXNATIVE.items():
            shutil.copyfile(armado / origen, destino / nombre)


def herramientas(nxnative: Path) -> None:
    """2b: lo que hace falta antes de bajar 8–15 GB. Si algo falta, falla ya, sin bajar nada."""
    if not (nxnative / ".venv/bin/python").is_file() or not (MOTORES / "NxNative.xcworkspace").exists():
        raise falla("sin-convertidor")
    # 7: `which` no basta (un Xcode movido o con la licencia sin aceptar sigue en el PATH): que conteste de verdad.
    try:
        xcode = subprocess.run(["xcode-select", "-p"], capture_output=True, text=True).returncode == 0 and \
            subprocess.run(["xcodebuild", "-version"], capture_output=True, text=True).returncode == 0
    except OSError:
        xcode = False
    if not xcode:
        raise falla("sin-xcode")
    if subprocess.run(["security", "find-generic-password", "-s", LLAVERO, "-a", "prod.keys"],
                      capture_output=True).returncode != 0:
        raise falla("sin-llaves")
    if partidas_fuente() is None:
        raise falla("sin-partidas")


def espacio(por_bajar: int, juego: int, carpeta: Path = MOTORES) -> None:
    """2d y 5: lo que falta bajar, más la carpeta de trabajo de nxnative y la compilación (cada una del tamaño del juego:
    el juego cabe 3 veces) y un margen. Si no cabe, dice cuánto liberar."""
    carpeta.mkdir(parents=True, exist_ok=True)
    falta = por_bajar + 2 * juego + HOLGURA - shutil.disk_usage(carpeta).free
    if falta > 0:
        raise falla("sin-espacio", gb=max(1, -(-falta // GB)))


def preparar(a: argparse.Namespace, avisar=lambda estado: paso(estado), vigilar=None) -> Path:
    bundle = f"mx.iracheta.orbital.{a.id}"
    trabajo = MOTORES / f"nx-work-{a.id}"
    nxnative = MOTORES / "nxnative"
    with tempfile.TemporaryDirectory(prefix="orbital-llaves-") as temporal:
        os.chmod(temporal, 0o700)
        prod = llaves(Path(temporal))
        copiar_partidas(nxnative)
        avisar("convirtiendo")
        env = {**os.environ, "DM_ENTITLEMENTS": str(MOTORES / "mps.entitlements")}
        registro = MOTORES / f"nx-convertir-{a.id}.log"  # lo que dijo nxnative, para la bitácora
        try:
            with open(registro, "w") as salida:
                correr([str(nxnative / ".venv/bin/python"), "-I", "scripts/build_ipa_from_nsp.py", str(a.carpeta),
                        "-k", str(prod), "--prepare-xcode", "--team-id", EQUIPO, "--bundle-id", bundle,
                        "--app-name", a.nombre, "--work-dir", str(trabajo), "--progress", "lines"],
                       vigilar, cwd=nxnative, env=env, stdout=salida, stderr=subprocess.STDOUT)
        except subprocess.CalledProcessError as exc:
            paso(f"nxnative no pudo: {ultima_linea_util(registro)}")
            try:
                dijo = registro.read_text(errors="replace")[-200_000:]
            except OSError:
                dijo = ""
            raise falla_de_salida(dijo) from exc
        except FileNotFoundError as exc:
            raise falla("sin-convertidor") from exc
    # Las llaves ya se borraron: lo que sigue no las necesita.
    info = trabajo / "xcode/Gen/Info.plist"
    subprocess.run(["/usr/libexec/PlistBuddy", "-c", "Delete :OrbitalPartida", str(info)], capture_output=True)
    if a.partida:
        subprocess.run(["/usr/libexec/PlistBuddy", "-c", f"Add :OrbitalPartida string {a.partida}", str(info)], check=True)
    workspace = MOTORES / "NxNative.xcworkspace"
    nombre_esquema = esquema(workspace, a.nombre)
    paso("esperando turno para compilar")
    esperar_turno(vigilar)
    avisar("compilando")
    derivados = trabajo / "xcode-derived-data"
    bitacora_xcode = MOTORES / f"nx-xcode-{a.id}.log"  # fuera de la carpeta de trabajo: se queda si falla
    try:
        with open(bitacora_xcode, "w") as bitacora:
            correr(["xcodebuild", "build", "-workspace", str(workspace), "-scheme", nombre_esquema,
                    "-configuration", "Release", "-destination", "generic/platform=iOS",
                    "-derivedDataPath", str(derivados), "-allowProvisioningUpdates", f"DEVELOPMENT_TEAM={EQUIPO}"],
                   vigilar, stdout=bitacora, stderr=subprocess.STDOUT)
    except subprocess.CalledProcessError as exc:
        paso(f"xcodebuild no pudo ({bitacora_xcode}): {ultima_linea_util(bitacora_xcode)}")
        try:
            dijo = bitacora_xcode.read_text(errors="replace")[-200_000:]
        except OSError:
            dijo = ""
        if SIN_ESPACIO.search(dijo):
            raise Falla("sin-espacio", TEXTOS["sin-espacio-sin-cifra"]) from exc
        raise falla("general") from exc
    app = derivados / "Build/Products/Release-iphoneos/DmIOS.app"
    plist = subprocess.run(["/usr/libexec/PlistBuddy", "-c", "Print :OrbitalPartida", str(app / "Info.plist")],
                           capture_output=True, text=True).stdout.strip()
    if a.partida and plist != a.partida:
        paso(f"la app quedó sin su lugar de partida (OrbitalPartida = «{plist}»)")
        raise falla("general")
    return app


def instalar(app: Path, iphone: str, vigilar=None, bitacora: Path | None = None) -> None:
    """4b: con tiempo límite (un iPhone bloqueado puede no contestar nunca) y con latido mientras (4: si no, el iPhone diría
    «Tu Mac no contesta»). Si no se puede, dicho en español: iPhone sin espacio o iPhone que no contestó."""
    paso("instalando")
    bitacora = bitacora or MOTORES / "nx-instalar.log"
    bitacora.parent.mkdir(parents=True, exist_ok=True)
    try:
        with open(bitacora, "w") as salida:
            correr(["xcrun", "devicectl", "device", "install", "app", "--device", iphone, str(app)], vigilar,
                   limite=TOPE_INSTALAR, stdout=salida, stderr=subprocess.STDOUT)
    except (subprocess.CalledProcessError, subprocess.TimeoutExpired, FileNotFoundError) as exc:
        try:
            dijo = bitacora.read_text(errors="replace")
        except OSError:
            dijo = ""
        paso(f"devicectl no pudo: {dijo.strip()[-300:]}")
        raise falla("sin-espacio-iphone" if SIN_ESPACIO_IPHONE.search(dijo) else "sin-iphone") from exc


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


# 3c: lo que es la red y no el pedido. Con Python 3.9, un tiempo agotado al leer es socket.timeout, no TimeoutError.
RED = (urllib.error.URLError, TimeoutError, socket.timeout, ConnectionError, http.client.IncompleteRead,
       http.client.RemoteDisconnected)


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
        except urllib.error.HTTPError as exc:
            if exc.code >= 500:  # 3b: Funnel da 502 mientras la TV se reinicia (unos 30 s); no es un error del pedido
                raise TeleApagada(f"la TV no contesta ({exc.code})") from exc
            raise
        except RED as exc:
            raise TeleApagada(f"la TV no contesta ({type(exc).__name__})") from exc

    def json(self, ruta: str, cuerpo: dict | None = None) -> dict:
        with self.pedir(ruta, cuerpo) as r:
            return json.loads(r.read() or b"{}")

    def pedidos(self) -> list[dict]:
        return self.json("/api/companion/games/prepare").get("games", [])

    def sabe(self, capacidad: str) -> bool:
        """¿La TV anuncia esta capacidad en /api/ping? Se pregunta cada vez (la TV se actualiza sola); si no contesta, no."""
        try:
            return capacidad in (self.json("/api/ping").get("capabilities") or [])
        except (TeleApagada, urllib.error.HTTPError, ValueError):
            return False

    def avisar(self, juego: str, estado: str, avance: float | None = None, detalle: str | None = None,
               motivo: str | None = None, corrida: float | None = None) -> None:
        """Dice en qué va. `corrida` es el `asked` del pedido que se está armando: si la TV ya tiene otro (lo cancelaron y lo
        volvieron a pedir), el trabajo viejo se detiene (5c). `motivo`: qué tipo de falla (lo lee el iPhone)."""
        try:
            entrada = self.json("/api/companion/games/prepare/state", {
                "id": juego, "state": estado, "progress": avance, "detail": detalle, "motivo": motivo, "asked": corrida})
        except urllib.error.HTTPError as exc:
            if exc.code in (404, 409):  # 409: la TV ya tiene otro pedido de este juego (este trabajo es viejo)
                raise Cancelado(juego) from exc
            raise
        if corrida is not None and entrada.get("asked") not in (None, corrida):
            raise Cancelado(juego)
        paso(estado if avance is None else f"{estado} {avance:.0%}")

    def sigue(self, pedido: dict) -> bool:
        """Antes de un aviso final: ¿el pedido de la TV sigue siendo este (mismo `asked`)? Así un trabajo viejo no le manda a
        Fer «listo» o «no se pudo» de un pedido que ya es otro."""
        for p in self.pedidos():
            if p.get("id") == pedido["id"]:
                return p.get("asked") in (None, pedido.get("asked"))
        return False


def bajar(tele: Tele, pedido: dict, destino: Path) -> None:
    """Baja de la TV los archivos del juego (el .nsp y su actualización) a `destino`, por partes: si se corta, sigue donde iba.
    Cada archivo se revisa con su sha256 antes de convertir."""
    juego = urllib.parse.quote(pedido["id"])
    while True:
        try:
            lista = tele.json(f"/api/companion/games/files?id={juego}")
        except urllib.error.HTTPError as exc:
            raise Falla("tv", json.loads(exc.read() or b"{}").get("detail") or f"La TV no da este juego ({exc.code})") from exc
        if "files" in lista:
            break
        tele.avisar(pedido["id"], "bajando", 0, "La TV está preparando el juego",  # 202: la TV calcula la huella
                    corrida=pedido.get("asked"))
        time.sleep(5)
    total = sum(f["size"] for f in lista["files"]) or 1
    por_bajar = 0
    for f in lista["files"]:
        archivo = destino / f["path"]
        tiene = archivo.stat().st_size if archivo.exists() else 0
        por_bajar += f["size"] - tiene if tiene <= f["size"] else f["size"]
    espacio(por_bajar, total)  # 2d: antes de bajar nada, que quepa el juego y su armado
    hechos, ultimo = 0, 0.0
    for f in lista["files"]:
        archivo = destino / f["path"]
        if ".." in Path(f["path"]).parts:
            raise Falla("tv", "La TV mandó una ruta rara")
        archivo.parent.mkdir(parents=True, exist_ok=True)
        tiene = archivo.stat().st_size if archivo.exists() else 0
        if tiene > f["size"]:
            archivo.unlink()
            tiene = 0
        if tiene < f["size"]:
            ruta = f"/api/companion/games/file?id={juego}&path={urllib.parse.quote(f['path'])}"
            try:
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
                            tele.avisar(pedido["id"], "bajando", (hechos + tiene) / total, corrida=pedido.get("asked"))
            except RED as exc:  # 3c: la red parpadeó a media bajada; la siguiente vuelta sigue donde iba
                raise TeleApagada(f"se cortó la bajada ({type(exc).__name__})") from exc
        sha = hashlib.sha256()
        with open(archivo, "rb") as entrada:
            while bloque := entrada.read(8 << 20):
                sha.update(bloque)
                if time.monotonic() - ultimo > 30:  # la huella de 15 GB tarda minutos: el latido sigue
                    ultimo = time.monotonic()
                    tele.avisar(pedido["id"], "bajando", (hechos + f["size"]) / total, corrida=pedido.get("asked"))
        if f.get("sha256") and sha.hexdigest() != f["sha256"]:
            archivo.unlink()
            raise Falla("tv", "El juego llegó dañado de la TV: pídelo otra vez")
        hechos += f["size"]
    tele.avisar(pedido["id"], "bajando", 1.0, corrida=pedido.get("asked"))


def iphone_al_alcance(iphone: str) -> bool:
    salida = subprocess.run(["xcrun", "devicectl", "list", "devices"], capture_output=True, text=True).stdout
    return any(iphone in linea and "unavailable" not in linea for linea in salida.splitlines())


def atender(tele: Tele, pedido: dict, iphone: str, limpiar: bool, intentos: Intentos | None = None) -> None:
    juego, app_id = pedido["id"], pedido.get("app") or pedido.get("phone") or ""  # una TV de antes no manda `app`
    corrida = pedido.get("asked")
    if not ID.match(app_id):
        raise falla("sin-nombre")
    fuente, trabajo = MOTORES / f"nx-src-{app_id}", MOTORES / f"nx-work-{app_id}"
    app = trabajo / "xcode-derived-data/Build/Products/Release-iphoneos/DmIOS.app"

    def decir(estado: str, avance: float | None = None, detalle: str | None = None) -> None:
        pedido["state"], pedido["progress"], pedido["detail"] = estado, avance, detalle
        tele.avisar(juego, estado, avance, detalle, corrida=corrida)

    # El latido (cada 30 s mientras convierte, compila o espera turno): dice que la Mac sigue viva, con el avance que llevaba,
    # y se entera si el iPhone canceló.
    # 3: si la TV no contesta (se reinicia unos 30 s), la conversión sigue; solo un pedido cancelado la detiene.
    def vigilar() -> None:
        try:
            tele.avisar(juego, pedido["state"], pedido.get("progress"), pedido.get("detail"), corrida=corrida)
        except TeleApagada as exc:
            paso(f"latido sin respuesta: {exc}")

    intentos = intentos or Intentos(MOTORES / "preparar-intentos.json")
    if pedido["state"] != "instalando" or not app.is_dir():  # «instalando» con la app hecha: solo faltaba el iPhone
        herramientas(MOTORES / "nxnative")  # 2b: sin convertidor, sin Xcode o sin llaves no se baja nada
        decir("bajando", 0)
        bajar(tele, pedido, fuente)
        a = argparse.Namespace(id=app_id, nombre=pedido["title"], partida=pedido.get("partida"), carpeta=fuente)
        app = preparar(a, decir, vigilar)
    # 2: la app ya está armada. Si el iPhone no la acepta (bloqueado, lejos, sin espacio), se queda en «instalando» con el
    # porqué, la app se guarda y la siguiente vuelta lo intenta otra vez, hasta TOPE_ESPERA_IPHONE.
    if not iphone_al_alcance(iphone):
        esperar_iphone(pedido, intentos, decir, "Esperando a tu iPhone")
        return
    decir("instalando")
    try:
        instalar(app, iphone, vigilar, MOTORES / f"nx-instalar-{app_id}.log")
    except Falla as exc:
        if exc.motivo not in ("sin-iphone", "sin-espacio-iphone"):
            raise
        esperar_iphone(pedido, intentos, decir, exc.texto, exc)
        return
    if tele.sigue(pedido):
        decir("lista")
    if limpiar:
        shutil.rmtree(fuente, ignore_errors=True)
        shutil.rmtree(trabajo, ignore_errors=True)


def esperar_iphone(pedido: dict, intentos: Intentos, decir, texto: str, exc: Falla | None = None) -> None:
    """2: dice por qué espera al iPhone; pasado TOPE_ESPERA_IPHONE desde la primera vez, se rinde con la falla."""
    if intentos.esperando(pedido) > TOPE_ESPERA_IPHONE:
        raise exc or falla("sin-iphone")
    paso(f"esperando al iPhone: {texto}")
    decir("instalando", None, texto)  # ES-A: se instala en cuanto aparezca


class Intentos:
    """2c: cuántas veces empezó la Mac cada pedido (por su `asked`). Si el proceso muere a la mitad (se apagó, lo mataron),
    el pedido se queda en «convirtiendo» y la siguiente vuelta lo retoma; después de TOPE_INTENTOS, se da por fallido."""

    def __init__(self, archivo: Path) -> None:
        self.archivo = archivo

    def _leer(self) -> dict:
        try:
            datos = json.loads(self.archivo.read_text())
        except (OSError, ValueError):
            return {}
        return datos if isinstance(datos, dict) else {}

    def _escribir(self, datos: dict) -> None:
        self.archivo.parent.mkdir(parents=True, exist_ok=True)
        temporal = self.archivo.with_name(f".{self.archivo.name}.{os.getpid()}.tmp")
        with open(temporal, "w") as salida:
            json.dump(datos, salida)
            salida.flush()
            os.fsync(salida.fileno())
        os.replace(temporal, self.archivo)  # nunca a medias

    def otro(self, pedido: dict) -> int:
        """Anota un intento más de este pedido y dice cuántos lleva. Un pedido nuevo del mismo juego empieza en 1."""
        datos = self._leer()
        clave = str(pedido["id"])
        anterior = datos.get(clave) or {}
        mismo = anterior.get("asked") == pedido.get("asked")
        n = (anterior.get("n", 0) if mismo else 0) + 1
        datos[clave] = {**(anterior if mismo else {}), "asked": pedido.get("asked"), "n": n}
        self._escribir(datos)
        return n

    def esperando(self, pedido: dict, ahora: float | None = None) -> float:
        """Cuántos segundos lleva esperando al iPhone este pedido (la primera vez se anota)."""
        ahora = time.time() if ahora is None else ahora
        datos = self._leer()
        clave = str(pedido["id"])
        anterior = datos.get(clave) or {}
        if anterior.get("asked") != pedido.get("asked"):
            anterior = {"asked": pedido.get("asked"), "n": 0}
        if "espera" not in anterior:
            anterior["espera"] = ahora
            datos[clave] = anterior
            self._escribir(datos)
        return ahora - anterior["espera"]

    def descontar(self, pedido: dict) -> None:
        datos = self._leer()
        anterior = datos.get(str(pedido["id"]))
        if anterior and anterior.get("n", 0) > 0:
            anterior["n"] -= 1
            self._escribir(datos)

    def olvidar(self, pedido: dict) -> None:
        datos = self._leer()
        if datos.pop(str(pedido["id"]), None) is not None:
            self._escribir(datos)


def detalle_de(exc: BaseException) -> tuple[str, str]:
    """El porqué para Fer, en español, y su motivo. Lo técnico (inglés, rutas, traceback) va solo a la bitácora."""
    if isinstance(exc, Falla):
        return exc.texto, exc.motivo
    if isinstance(exc, OSError) and getattr(exc, "errno", None) == 28:  # ENOSPC: se llenó a la mitad; no se sabe cuánto
        return TEXTOS["sin-espacio-sin-cifra"], "sin-espacio"
    return TEXTOS["general"], "general"


# Lo que ya terminó: la Mac no lo vuelve a tomar. «no-convertible» (14 dic 2026) es final, como en orbital/switch_prep.py.
FINALES = ("lista", "error", "no-convertible")
EN_LA_MAC = ("bajando", "convirtiendo", "compilando", "instalando")


def decir_falla(tele: Tele, pedido: dict, texto: str, motivo: str) -> None:
    """Un juego que no se puede convertir se dice con su propio estado final («No se puede convertir» en la TV y el
    iPhone), pero solo si la TV lo entiende (capacidad `switch_no_convertible`): una TV vieja contesta 422. Si no, «error»
    con `motivo`, que el iPhone también reconoce."""
    if motivo == "no-convertible" and tele.sabe("switch_no_convertible"):
        try:
            tele.avisar(pedido["id"], "no-convertible", None, TEXTOS["no-convertible-porque"], motivo=motivo,
                        corrida=pedido.get("asked"))
            return
        except urllib.error.HTTPError as exc:
            if exc.code != 422:
                raise
    tele.avisar(pedido["id"], "error", None, texto, motivo=motivo, corrida=pedido.get("asked"))


def vuelta(tele: Tele, iphone: str, limpiar: bool, intentos: Intentos | None = None) -> int:
    """Atiende los pedidos que no han terminado, uno por uno (convertir pesa: 8–21 min y 8–13 GB). Devuelve cuántos vio."""
    intentos = intentos or Intentos(MOTORES / "preparar-intentos.json")
    pendientes = [p for p in tele.pedidos() if p.get("state") not in FINALES]
    # 4: el latido de todos los que la Mac ya tomó, no solo del que atiende (uno esperando al iPhone mientras otro se
    # convierte 20 min no debe salir como «Tu Mac no contesta»).
    for p in pendientes:
        if p.get("state") in EN_LA_MAC:
            try:
                tele.avisar(p["id"], p["state"], p.get("progress"), p.get("detail"), corrida=p.get("asked"))
            except (Cancelado, TeleApagada, urllib.error.HTTPError):
                pass
    for pedido in pendientes:
        app_id = pedido.get("app") or pedido.get("phone") or ""
        try:
            # 2c: cada vez que la Mac empieza un pedido cuenta; si el proceso murió a la mitad, la siguiente vuelta lo
            # retoma, pero no para siempre. Esperar a la TV o al iPhone no cuenta.
            if intentos.otro(pedido) > TOPE_INTENTOS:
                raise falla("intentos", n=TOPE_INTENTOS)
            atender(tele, pedido, iphone, limpiar, intentos)
            if pedido.get("state") == "lista":
                intentos.olvidar(pedido)
            else:
                intentos.descontar(pedido)  # «instalando · Esperando a tu iPhone»
        except Cancelado:
            paso(f"cancelado: {pedido['title']}")
            intentos.olvidar(pedido)
            if ID.match(app_id):  # 5a: lo que se bajó (7–15 GB) y lo armado se borran
                shutil.rmtree(MOTORES / f"nx-work-{app_id}", ignore_errors=True)
                shutil.rmtree(MOTORES / f"nx-src-{app_id}", ignore_errors=True)
        except TeleApagada:
            intentos.descontar(pedido)
            raise
        except Exception as exc:  # noqa: BLE001  (un juego que falla no detiene a los demás)
            texto, motivo = detalle_de(exc)
            paso(f"falló {pedido.get('title')}: {type(exc).__name__}: {exc}")
            if not isinstance(exc, Falla):
                print(traceback.format_exc(), flush=True)  # a la bitácora, nunca a Fer
            try:
                if tele.sigue(pedido):
                    decir_falla(tele, pedido, texto, motivo)
            except (Cancelado, TeleApagada, urllib.error.HTTPError):
                pass
            intentos.olvidar(pedido)
            if ID.match(app_id):  # 2d: lo armado no se queda ocupando el disco; si no se puede convertir, tampoco lo bajado
                shutil.rmtree(MOTORES / f"nx-work-{app_id}", ignore_errors=True)
                if motivo == "no-convertible":
                    shutil.rmtree(MOTORES / f"nx-src-{app_id}", ignore_errors=True)
    return len(pendientes)


# 12d: lo que no debe heredar nadie de aquí (nxnative, xcodebuild): llaves de API que launchctl setenv puso en la sesión.
SECRETO = re.compile(r"(API_?KEY|TOKEN|SECRET|PASSWORD)", re.I)


def sin_secretos() -> None:
    for nombre in [n for n in os.environ if SECRETO.search(n)]:
        del os.environ[nombre]


def main() -> None:
    sin_secretos()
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
            except urllib.error.HTTPError as exc:  # 401/403: la llave de la Mac ya no abre la lista
                paso(f"la TV no deja pasar a la Mac ({exc.code}); vuelve a emparejarla")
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
