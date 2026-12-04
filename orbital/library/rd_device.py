"""Real-Debrid con un código (RC1, Fernando, 4 nov 2026: «vamos con tu recomendación»), lo mismo que el iPhone
(`RealDebridDevice.swift`): en lugar de pegar la clave de 52 letras, la TV pide un código corto que escribes en
real-debrid.com/device.

1. `device_code()` pide el código («4IHF KYGV»).
2. `credentials(code)` se pregunta cada `interval` segundos hasta que lo apruebas (None mientras no).
3. `token(...)` cambia el código por una llave de acceso y otra para renovarla.

La llave de acceso vence (unas horas): `token(..., refresh)` pide otra sin que hagas nada. Solo habla con
api.real-debrid.com; la llave nunca se enseña ni sale en la bitácora.
"""

from __future__ import annotations

import json
import time
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass

from ..net import NET_FAILURES, read_body, urlopen
from .realdebrid import RealDebridError
from .trakt.base import DeviceCode

# El identificador público de Real-Debrid para apps de código abierto (el mismo que el iPhone, Kodi y Stremio).
OPEN_SOURCE_CLIENT_ID = "X245A4XAIBGVM"
OAUTH = "https://api.real-debrid.com/oauth/v2"
DEVICE_GRANT = "http://oauth.net/grant_type/device/1.0"
SITE = "real-debrid.com/device"
TIMEOUT = 12
# La llave se renueva cuando le queda menos de esto (`DebridAccount.renewBefore`).
RENEW_BEFORE = 15 * 60
OAUTH_KEY = "realdebrid_oauth"  # en credentials.json, cifrado como las claves


@dataclass
class OAuthToken:
    access: str
    refresh: str
    expires_in: float


def _call(opener, url: str, form: dict | None = None) -> tuple[int, dict | None]:
    data = urllib.parse.urlencode(form).encode() if form is not None else None
    req = urllib.request.Request(url, data=data, method="POST" if data else "GET", headers={"User-Agent": "Orbital/0.1"})
    try:
        with opener(req, timeout=TIMEOUT) as res:
            body = read_body(res, timeout=TIMEOUT, limit=64 * 1024)
            status = getattr(res, "status", 200)
    except urllib.error.HTTPError as exc:
        return exc.code, None
    except NET_FAILURES as exc:
        raise RealDebridError("No pude hablar con Real-Debrid. Revisa Internet") from exc
    try:
        data_out = json.loads(body) if body.strip() else None
    except ValueError:
        data_out = None
    return status, data_out if isinstance(data_out, dict) else None


def device_code(opener=None) -> DeviceCode:
    query = urllib.parse.urlencode({"client_id": OPEN_SOURCE_CLIENT_ID, "new_credentials": "yes"})
    status, data = _call(opener or urlopen, f"{OAUTH}/device/code?{query}")
    if status != 200 or not data or not data.get("device_code") or not data.get("user_code"):
        raise RealDebridError("Real-Debrid no dio un código", status)
    return DeviceCode(str(data["device_code"]), str(data["user_code"]),
                      str(data.get("verification_url") or f"https://{SITE}"),
                      float(data.get("interval") or 5), time.time() + float(data.get("expires_in") or 600))


def credentials(code: DeviceCode, opener=None) -> tuple[str, str] | None:
    """Las credenciales de esta conexión en cuanto apruebas el código; None mientras no (Real-Debrid contesta 403)."""
    query = urllib.parse.urlencode({"client_id": OPEN_SOURCE_CLIENT_ID, "code": code.device_code})
    status, data = _call(opener or urlopen, f"{OAUTH}/device/credentials?{query}")
    if status != 200 or not data or not data.get("client_id") or not data.get("client_secret"):
        return None
    return str(data["client_id"]), str(data["client_secret"])


def token(client_id: str, client_secret: str, code: str, opener=None) -> OAuthToken:
    """La llave: la primera vez con el código del aparato; después, renovándola con la llave de renovar (`code`)."""
    status, data = _call(opener or urlopen, f"{OAUTH}/token",
                         {"client_id": client_id, "client_secret": client_secret, "code": code, "grant_type": DEVICE_GRANT})
    if status != 200 or not data or not data.get("access_token") or not data.get("refresh_token"):
        raise RealDebridError("Real-Debrid no dio la llave", status)
    return OAuthToken(str(data["access_token"]), str(data["refresh_token"]), float(data.get("expires_in") or 3600))
