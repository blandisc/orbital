"""LN1-A (Fer, 1 dic 2026): en casa, los juegos bajan al iPhone por la red de casa y no por internet (Funnel).

Por Funnel la TV sube por el internet de la casa (~91 Mbps): God of War III (51 GB) tarda más de una hora. Por la wifi de
casa, 20–45 min. Cómo, según la revisión técnica de `docs/producto/emulacion-iphone/siguiente-sesion.md`:

- Un **segundo servidor mínimo** en 0.0.0.0 (`server.lan_port`, 8712): solo `GET` de archivos de juegos y un saludo. Nada
  de la interfaz, ni de la API, ni de partidas.
- **Un pase por archivo**: el iPhone lo pide por Funnel con la llave del aparato (`/api/companion/games/lan`); el pase
  sirve solo para ese archivo de esa versión del juego y vence en un día. La llave del aparato nunca viaja por la red de
  casa (va en claro: HTTP).
- La dirección es **solo la IPv4 privada de la ruta por defecto** (10/8, 172.16/12, 192.168/16): nada de 100.64/10
  (Tailscale) ni de los adaptadores virtuales.
- La **regla del firewall** la pone `orbital tv red` (también `orbital tv setup`): su puerto, perfil Privado y
  `remoteip=localsubnet`, para el programa de Orbital. Sin esa regla el servidor no arranca: Windows enseñaría su aviso
  «¿Permitir acceso?» en la tele.
- Si la red de casa no contesta, el iPhone baja por Funnel como siempre.

CC (13 dic 2026: «el control falla»): el control de la TV también va por aquí en casa. El iPhone pide por Funnel, con su
llave, un **pase de control** (`/api/companion/lan`): sirve solo para `POST /control/input` y `GET /control/now` (las
mismas teclas y el mismo «qué hay en la TV» que por Funnel), es de ese aparato, vence en `CONTROL_TTL` y deja de servir si
la TV quita el aparato. Nada de escribir texto, ni de abrir títulos, ni de la llave: viaja en claro por la wifi, como los
pases de archivo.
"""

from __future__ import annotations

import base64
import hashlib
import hmac
import ipaddress
import logging
import secrets
import socket
import subprocess
import sys
import time
from dataclasses import dataclass
from pathlib import Path

log = logging.getLogger(__name__)

RULE_NAME = "Orbital - juegos por la red de casa"
PASS_TTL = 24 * 3600  # un juego grande por la red de casa tarda menos de una hora; se deja un día por las pausas
CONTROL_TTL = 12 * 3600  # el pase del control: el iPhone pide otro por Funnel al abrir el control si le queda poco
CONTROL_HEADER = "x-orbital-pass"  # el pase del control va en esta cabecera (nunca en la dirección: no queda en registros)
MAX_CONTROL_BODY = 4 * 1024
CONTROL_DOMAIN = chr(1) + "control"  # el pase del control nunca vale como pase de un archivo (ni al revés)
_PRIVATE = [ipaddress.ip_network(n) for n in ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")]


def is_private_v4(address: str) -> bool:
    """Una IPv4 de red de casa (no la de Tailscale 100.64/10, ni la propia máquina, ni enlace local)."""
    try:
        ip = ipaddress.ip_address(address)
    except ValueError:
        return False
    return ip.version == 4 and any(ip in net for net in _PRIVATE)


def private_ipv4() -> str | None:
    """La IPv4 privada de la ruta por defecto: la de la tarjeta por la que la TV sale a internet (wifi o cable). Se abre
    un socket UDP «hacia» internet sin mandar nada: el sistema elige la tarjeta de la ruta por defecto, no un adaptador
    virtual (vEthernet, Tailscale)."""
    probe = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        probe.connect(("192.0.2.1", 9))  # TEST-NET-1: no sale ningún paquete
        address = probe.getsockname()[0]
    except OSError:
        return None
    finally:
        probe.close()
    return address if is_private_v4(address) else None


class Passes:
    """Pases por archivo: HMAC de (juego, ruta, versión, vence) con un secreto que vive solo en memoria. Al reiniciar la
    TV se vencen todos y el iPhone sigue por Funnel o pide otros."""

    def __init__(self, secret: bytes | None = None, clock=time.time) -> None:
        self.secret = secret or secrets.token_bytes(32)
        self.clock = clock
        self.orbital = secrets.token_hex(8)  # el saludo: que el iPhone sepa que es esta TV y no otra con la misma IP

    def _mac(self, game_id: str, path: str, version: str, expires: int) -> str:
        msg = f"{game_id}\0{path}\0{version}\0{expires}".encode()
        return base64.urlsafe_b64encode(hmac.new(self.secret, msg, hashlib.sha256).digest()[:24]).decode().rstrip("=")

    def issue(self, game_id: str, path: str, version: str, ttl: int = PASS_TTL) -> str:
        expires = int(self.clock()) + ttl
        return f"{expires}.{self._mac(game_id, path, version, expires)}"

    def issue_control(self, device_id: str, ttl: int = CONTROL_TTL) -> str:
        """El pase del control de un aparato: «<aparato>.<vence>.<firma>»."""
        expires = int(self.clock()) + ttl
        return f"{device_id}.{expires}.{self._mac(CONTROL_DOMAIN, device_id, '', expires)}"

    def control_device(self, token: str) -> str | None:
        """De quién es este pase del control (None si no sirve o ya venció)."""
        device_id, _, rest = (token or "").partition(".")
        expires_text, _, mac = rest.partition(".")
        if not device_id or not (expires_text.isascii() and expires_text.isdigit()) or not mac:
            return None
        expires = int(expires_text)
        if expires < self.clock() or not hmac.compare_digest(mac, self._mac(CONTROL_DOMAIN, device_id, '', expires)):
            return None
        return device_id

    def check(self, game_id: str, path: str, version: str, token: str) -> bool:
        expires_text, _, mac = token.partition(".")
        if not (expires_text.isascii() and expires_text.isdigit()) or not mac:  # «²» también es dígito
            return False
        expires = int(expires_text)
        if expires < self.clock():
            return False
        return hmac.compare_digest(mac, self._mac(game_id, path, version, expires))


# --- El firewall de Windows ---------------------------------------------------------------------------------------------

def _run(cmd: list[str], timeout: float = 15) -> subprocess.CompletedProcess:
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)  # ninguna ventana en la tele
    return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, creationflags=flags)


def rule_command(port: int, program: str) -> list[str]:
    """La regla: entrada TCP a su puerto, solo desde la red local (`localsubnet`), para el programa de Orbital.

    Vale en red Privada y Pública (10 dic 2026): en una wifi nueva Windows la marca Pública y, con la regla solo en
    Privada, las bajadas caían a Funnel sin aviso. Sigue limitada a la subred y cada archivo pide su pase."""
    return ["netsh", "advfirewall", "firewall", "add", "rule", f"name={RULE_NAME}", "dir=in", "action=allow",
            "protocol=TCP", f"localport={port}", "profile=private,public", "remoteip=localsubnet", f"program={program}",
            "enable=yes"]


def program() -> str:
    """El Python que de verdad abre el puerto en la tele: el pythonw.exe del Python base, no el del venv.

    En Windows, `.venv\\Scripts\\pythonw.exe` es un lanzador que abre un hijo con el Python base, y el firewall filtra por
    ese hijo. Y `orbital tv red` se corre desde una terminal (python.exe) pero la tele corre pythonw.exe: la regla va para
    el de la tele (la Lenovo, 1 dic 2026: la regla quedaba para otro programa y la red de casa nunca arrancaba)."""
    base = Path(getattr(sys, "_base_executable", "") or sys.executable)
    windowless = base.with_name("pythonw.exe")
    return str(windowless) if windowless.exists() else str(base)


def rule_matches(output: str, port: int, prog: str) -> bool:
    """Lee `netsh advfirewall firewall show rule name=… verbose` en cualquier idioma: la regla existe, está prendida y es
    para este puerto y este programa."""
    text = output.lower()
    if RULE_NAME.lower() not in text:
        return False
    return str(port) in text and prog.lower() in text


def rule_ok(port: int) -> bool:
    if sys.platform != "win32":
        return True  # fuera de Windows no hay aviso del firewall (la Mac de pruebas)
    try:
        out = _run(["netsh", "advfirewall", "firewall", "show", "rule", f"name={RULE_NAME}", "verbose"])
    except (OSError, subprocess.SubprocessError):
        return False
    return out.returncode == 0 and rule_matches(out.stdout, port, program())


def network_category() -> str | None:
    """Private, Public o DomainAuthenticated de la red por la que sale la TV (la regla solo vale en Privada)."""
    if sys.platform != "win32":
        return None
    try:
        out = _run(["powershell", "-NoProfile", "-NonInteractive", "-Command",
                    "(Get-NetConnectionProfile | Sort-Object -Property IPv4Connectivity -Descending | "
                    "Select-Object -First 1).NetworkCategory"])
    except (OSError, subprocess.SubprocessError):
        return None
    value = out.stdout.strip()
    return value or None


@dataclass
class Setup:
    ok: bool
    lines: list[str]


def setup_firewall(port: int) -> Setup:
    """`orbital tv red`: pone (o rehace) la regla. Necesita permiso de administrador; sin él, dice qué correr."""
    if sys.platform != "win32":
        return Setup(True, ["Fuera de Windows no hace falta una regla."])
    lines: list[str] = []
    category = network_category()
    if category and category.lower() != "private":
        lines.append(f"!! Windows tiene tu red como «{category}»: márcala como Privada (Configuración › Red › Propiedades) "
                     "o el iPhone no llegará por la red de casa.")
    _run(["netsh", "advfirewall", "firewall", "delete", "rule", f"name={RULE_NAME}"])
    cmd = rule_command(port, program())
    out = _run(cmd)
    if out.returncode != 0:
        quoted = " ".join(f'"{c}"' if " " in c else c for c in cmd)
        lines.append("!! Hace falta permiso de administrador. Abre una terminal como administrador y corre:")
        lines.append(f"   {quoted}")
        return Setup(False, lines)
    lines.append(f"Listo: el iPhone puede bajar juegos por la red de casa (puerto {port}, cualquier wifi, solo tu subred). "
                 "Reinicia Orbital.")
    return Setup(True, lines)


def should_serve(port: int) -> bool:
    """El servidor de la red de casa arranca con su puerto puesto y la regla del firewall.

    Ya no pide una IPv4 de casa al arrancar (10 dic 2026): si la Lenovo prendía antes de tener wifi, o cambiaba de red,
    el servidor no se levantaba hasta reiniciar Orbital. La dirección se calcula en cada pedido (`public.py`)."""
    if not port:
        return False
    if private_ipv4() is None:
        log.info("Red de casa: todavía sin IPv4 privada; el servidor espera y la dirección se pide en cada bajada")
    category = network_category()
    if category and category.lower() not in ("private", "domainauthenticated"):
        log.warning("Red de casa: Windows tiene esta red como «%s». Si la regla es de antes del 10 dic, corre "
                    "`orbital tv red` una vez (como administrador) para que valga también en redes Públicas.", category)
    if not rule_ok(port):
        log.info("Red de casa: falta la regla del firewall (orbital tv red); los juegos bajan por Funnel")
        return False
    return True


# Cuánto puede llevar la TV en camino hacia el iPhone sin esperar su respuesta. Por la wifi cada ida y vuelta tarda
# milisegundos; con lo de Windows (64 KB) una sola bajada no pasaba de ~5,7 MB/s aunque la wifi da ~30 (1 dic 2026).
LAN_SEND_BUFFER = 8 * 1024 * 1024


def listening_socket(port: int, host: str = "0.0.0.0") -> socket.socket:
    """El puerto de la red de casa, abierto aquí y no por uvicorn, para darle un búfer de envío grande que heredan las
    conexiones. Si el puerto está ocupado, OSError (Orbital sigue y los juegos van por Funnel)."""
    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        try:
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, LAN_SEND_BUFFER)
        except OSError:  # un sistema que no deja tanto (macOS): se queda con el suyo
            log.info("Red de casa: el sistema no dio un búfer de envío de %d bytes", LAN_SEND_BUFFER)
        sock.bind((host, port))
        sock.listen(128)
        sock.set_inheritable(True)
    except OSError:
        sock.close()
        raise
    return sock


def create_lan_app(public_app):
    """El servidor mínimo de la red de casa: `GET /hola` y `GET /archivo` con su pase. Lo demás, 404. Usa lo que dejó el
    puerto público en `public_app.state` (la misma lista de archivos, huellas y paquetes)."""
    from starlette.applications import Starlette
    from starlette.requests import Request
    from starlette.responses import JSONResponse, Response
    from starlette.routing import Route

    passes: Passes = public_app.state.lan_passes
    serve_file = public_app.state.game_file

    def local_only(request: Request) -> bool:
        host = request.client.host if request.client else ""
        return is_private_v4(host) or host in ("127.0.0.1", "testclient")

    async def hola(request: Request) -> Response:
        if not local_only(request):
            return Response(status_code=404)
        return JSONResponse({"orbital": passes.orbital}, headers={"Cache-Control": "no-store"})

    async def archivo(request: Request) -> Response:
        q = request.query_params
        game_id, path, version, token = (q.get("id", "")[:200], q.get("path", ""), q.get("v", ""), q.get("pase", ""))
        if not local_only(request) or "authorization" in request.headers:
            return Response(status_code=404)  # la llave del aparato no viaja por aquí
        if not passes.check(game_id, path, version, token):
            return JSONResponse({"detail": "Ese pase ya no sirve"}, status_code=403)
        from starlette.concurrency import run_in_threadpool

        return await run_in_threadpool(serve_file, request, game_id, path, True, version)

    def control_owner(request: Request) -> str | None:
        """CC: el aparato del pase del control, si es de la red de casa, sin la llave y todavía emparejado."""
        if not local_only(request) or "authorization" in request.headers:
            return None
        device_id = passes.control_device(request.headers.get(CONTROL_HEADER, ""))
        still = public_app.state.control_device_ok
        return device_id if device_id and still(device_id) else None

    async def control_input(request: Request) -> Response:
        device_id = control_owner(request)
        if device_id is None:
            return JSONResponse({"detail": "Ese pase ya no sirve", "code": "pase"}, status_code=403)
        body = await request.body()
        if len(body) > MAX_CONTROL_BODY:
            return JSONResponse({"detail": "Petición demasiado grande"}, status_code=413)
        status, out = await public_app.state.control_input(body, device_id, request)
        return JSONResponse(out, status_code=status, headers={"Cache-Control": "no-store"})

    async def control_now(request: Request) -> Response:
        device_id = control_owner(request)
        if device_id is None:
            return JSONResponse({"detail": "Ese pase ya no sirve", "code": "pase"}, status_code=403)
        q = request.query_params
        try:
            since = int(q["since"]) if q.get("since") not in (None, "") else None
            wait = float(q.get("wait") or 0)
        except ValueError:
            return JSONResponse({"detail": "Petición inválida"}, status_code=400)
        out = await public_app.state.control_now(request, since, wait, "lan")
        return JSONResponse(out, headers={"Cache-Control": "no-store"})

    async def nada(request: Request) -> Response:
        return Response(status_code=404)

    app = Starlette(routes=[Route("/hola", hola, methods=["GET"]), Route("/archivo", archivo, methods=["GET"]),
                            Route("/control/input", control_input, methods=["POST"]),
                            Route("/control/now", control_now, methods=["GET"]),
                            Route("/{rest:path}", nada, methods=["GET", "POST", "PUT", "DELETE", "PATCH"])])
    return app
