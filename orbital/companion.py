"""La app del iPhone: cómo se conecta con esta consola (un QR) y qué se lleva de ella.

El QR de «Conectar iPhone» lleva `orbital-ios://pair?v=2&u=<dirección de Tailscale>&c=<código>`: lo escaneas con la
cámara del iPhone y la app cambia el código por su llave propia (devices.py, K1-A), sin escribir nada. Esa dirección es
la del túnel de Alexa (el puerto público). Antes (v1) llevaba el token del túnel: ya no sale de la consola. Con eso la app toma de aquí las claves de «Para ti» y la sesión de Trakt (la renueva la
consola: el iPhone nunca guarda la parte que la renueva, así que las dos no se pisan).
"""

from __future__ import annotations

import threading
import time
import uuid
from urllib.parse import quote, urlencode

from . import alexa_setup
from .qrcodegen import QrCode

SCHEME = "orbital-ios://pair"


# F1 · el contrato con la app compañera. `api` sube solo cuando una ruta cambia de forma que un iPhone viejo ya no
# entendería; lo nuevo que no rompe a nadie se anuncia como capacidad. Los nombres son estables: el iPhone pregunta
# «¿esta TV sabe `resume_sync`?» en vez de adivinar por la versión de Orbital. Cada capacidad dice qué rutas del puerto
# público la hacen posible (tests/test_contract_fixtures.py revisa que existan todas).
API_VERSION = 1
CAPABILITIES: dict[str, tuple[tuple[str, str], ...]] = {
    "foryou": (("GET", "/api/foryou"), ("GET", "/api/foryou/list"), ("GET", "/api/foryou/details"),
               ("POST", "/api/foryou/dismiss")),
    "platforms": (("GET", "/api/foryou/platforms"), ("PUT", "/api/foryou/platforms")),  # FR-5 A: tus plataformas
    "play_on_tv": (("POST", "/api/stremio/play"),),
    "versions": (("GET", "/api/stremio/sources"),),  # IV-A: «Cómo lo ves» del iPhone
    "voice": (("POST", "/api/voice"),),
    "voice_hints": (("GET", "/api/voice/hints"),),
    "now_playing": (("GET", "/api/companion/now"),),
    "island_push": (("POST", "/api/companion/activity"),),  # LA-B: la TV le avisa a la isla del iPhone
    "game_alerts": (("POST", "/api/companion/alerts"),),  # NT-A: «Ya está en tu iPhone» de un juego que tu Mac preparó
    # Switch sin emulador (14 dic 2026): la Mac puede decir «no-convertible» (final, con `detail`: por qué); la TV también
    # pide y cancela (cada pedido trae `asked_by`: «iphone» o «tv»).
    "switch_no_convertible": (("POST", "/api/companion/games/prepare/state"),),
    # Partidas honestas (14 dic 2026): `played_at` y `allow_blank` al subir (409 `reason` «blank»/«conflict»); `updated`
    # es la fecha del contenido, con `origin` («tv», «iphone», «restore») y `orphans` en cada partida.
    "saves_honest": (("GET", "/api/saves/{slot_id}"), ("PUT", "/api/saves/{slot_id}/bundle"),
                     ("POST", "/api/saves/{slot_id}/restore")),
    "remote_input": (("POST", "/api/companion/input"),),
    # CC (13 dic 2026: «el control falla»). Teclas en lote y en orden con `seq` por aparato (una repetida no se aplica dos
    # veces); `ok`/`target` dicen la verdad (otra ventana al frente, la interfaz sin conexión).
    "remote_batch": (("POST", "/api/companion/input"),),
    # `rev` y `at` en /now (y en `ui`): sube con cada cambio de lo que enseña el control.
    "remote_rev": (("GET", "/api/companion/now"),),
    # /now?since=<rev>&wait=<s>: contesta en cuanto algo cambia (pantalla, foco, lo que suena, volumen, controles).
    "remote_wait": (("GET", "/api/companion/now"),),
    # En casa, el control por la red de casa (sin Funnel): la dirección, el saludo y un pase del aparato.
    "remote_lan": (("GET", "/api/companion/lan"),),
    # Con un juego al frente `ui.screen` es "game"; con otra ventana, "other" (y las teclas no van a la interfaz escondida).
    "remote_truth": (("GET", "/api/companion/now"), ("POST", "/api/companion/input")),
    # `players` en /now: los controles conectados con su pila, de dónde salen y si ya mandaron algo (`heard`).
    "players_live": (("GET", "/api/companion/now"),),
    "remote_text": (("POST", "/api/companion/text"),),
    "player_control": (("POST", "/api/companion/player"),),
    # Buscar más subtítulos (28 nov 2026): la lista completa, poner uno, «Este no quedó» y «Ajustar tiempo».
    "subtitle_choices": (("GET", "/api/companion/subtitles"), ("POST", "/api/companion/subtitles")),
    "game_control": (("POST", "/api/companion/game"),),
    "console_state": (("GET", "/api/companion/console"), ("POST", "/api/companion/console")),
    "choices_sync": (("POST", "/api/companion/choices"),),
    "resume_sync": (("POST", "/api/companion/resume"),),
    "inbox": (("POST", "/api/companion/inbox/ack"),),
    "device_keys": (("POST", "/api/devices/pair"), ("GET", "/api/devices"), ("DELETE", "/api/devices/{device_id}")),
    "device_upgrade": (("POST", "/api/devices/upgrade"), ("GET", "/api/devices/upgrade/{ident}")),
    "realdebrid_share": (("GET", "/api/realdebrid"), ("PUT", "/api/realdebrid")),
    "realdebrid_requests": (("GET", "/api/realdebrid/requests"), ("POST", "/api/realdebrid/requests")),
    "opensubtitles_share": (("PUT", "/api/opensubtitles"),),
    "addons": (("GET", "/api/addons"), ("PUT", "/api/addons")),
    "art": (("GET", "/api/art/{item_id:path}"), ("GET", "/api/tv/logo")),
}


def contract() -> dict:
    """Lo que `/api/ping` y `/api/companion` dicen de esta TV: la versión del contrato y lo que sabe hacer."""
    return {"api": API_VERSION, "capabilities": sorted(CAPABILITIES)}


def pair_link(url: str, code: str) -> str:
    return f"{SCHEME}?{urlencode({'v': 2, 'u': url, 'c': code}, quote_via=quote)}"


DEVICE_KEEP = 6  # aparatos recordados en Cuentas (los más recientes)
DEVICE_SAVE_EVERY = 600  # s: a disco una vez cada 10 min por aparato, como companion_seen


def device_from(headers) -> dict | None:
    """Qué aparato le habla a Orbital (la app manda X-Orbital-Device-Id, -Device y -Device-Kind desde 2026-10-28). None
    sin id (una app vieja): cuenta solo como «el iPhone»."""
    import re
    from urllib.parse import unquote

    device_id = re.sub(r"[^A-Za-z0-9-]", "", str(headers.get("x-orbital-device-id") or ""))[:64]
    if not device_id:
        return None
    kind = str(headers.get("x-orbital-device-kind") or "").lower()
    name = re.sub(r"[\x00-\x1f\x7f]", "", unquote(str(headers.get("x-orbital-device") or ""))).strip()[:60]
    return {"id": device_id, "name": name, "kind": kind if kind in ("iphone", "ipad") else ""}


def remember_device(state, live: dict, device: dict, now: float) -> None:
    """La hora exacta en memoria (`live`: ¿abierto ahora?) y en disco cada 10 min o si es nuevo o cambió de nombre
    («Lo usaste hace 2 h» aunque Orbital se reinicie)."""
    live[device["id"]] = now
    saved = dict(state.settings().get("companion_devices") or {})
    before = saved.get(device["id"]) or {}
    if (before.get("name") == device["name"] and before.get("kind") == device["kind"]
            and now - float(before.get("seen") or 0) < DEVICE_SAVE_EVERY):
        return
    saved[device["id"]] = {"name": device["name"], "kind": device["kind"], "seen": now}
    keep = sorted(saved, key=lambda k: float(saved[k].get("seen") or 0), reverse=True)[:DEVICE_KEEP]
    state.set_setting("companion_devices", {k: saved[k] for k in keep})


def devices(state, live: dict) -> list[dict]:
    """Los aparatos para Cuentas, el más reciente primero: {id, name, kind, seen, live}."""
    saved = state.settings().get("companion_devices") or {}
    out = [{"id": k, "name": v.get("name") or "", "kind": v.get("kind") or "",
            "seen": max(float(v.get("seen") or 0), float(live.get(k) or 0)), "live": live.get(k)} for k, v in saved.items()]
    return sorted(out, key=lambda d: d["seen"], reverse=True)


def tunnel_info(config, tailscale_url=None, funnel_on=None) -> dict:
    """¿Llega un celular a esta consola desde fuera? (TEC-3): el puerto público y el túnel de Tailscale abierto a internet
    (Funnel). Ya no pide Alexa: con las llaves por aparato el iPhone no usa su token."""
    port = getattr(config.server, "public_port", 8711)
    if not port:
        # V5 (JT-12): en palabras de quien usa la TV; el nombre del ajuste se queda en el registro y en la guía de instalación.
        return {"ready": False, "reason": "La entrada desde internet de Orbital está apagada en esta computadora, así que un "
                                          "celular no llega a la TV. Enciéndela en la configuración de Orbital y vuelve a intentar."}
    url = (tailscale_url or alexa_setup.tailscale_url)()
    if not url:
        return {"ready": False, "reason": "Sin Tailscale encendido en esta computadora, un celular no llega a la TV. Ábrelo y vuelve a intentar."}
    if (funnel_on or alexa_setup.funnel_on)() is False:
        return {"ready": False, "reason": f"Tailscale está encendido, pero todavía no deja entrar desde internet. Una sola vez, en "
                                          f"esta computadora: «tailscale funnel --bg {port}» (es lo mismo que pide Alexa)."}
    return {"ready": True, "host": url.removeprefix("https://"), "url": url}


def pair_info(config, tailscale_url=None, code: str | None = None, funnel_on=None) -> dict:
    """Si se puede conectar el iPhone y, si no, qué falta (en palabras). Con `code` (el de devices.Devices), el QR."""
    info = tunnel_info(config, tailscale_url, funnel_on)
    if not info["ready"]:
        return info
    url = info.pop("url")
    return {**info, "link": pair_link(url, code)} if code else info


# La TV pregunta seguido si hay iPhone (cada vez que abre un menú); `tailscale status` tarda: se recuerda un rato.
_phone_cache: dict = {"at": 0.0, "ready": False}
_phone_lock = threading.Lock()


def phone_ready(config, tailscale_url=None, now=time.monotonic) -> bool:
    """¿Hay un iPhone al que mandarle cosas? (hay token y Tailscale: lo mismo que pide el QR). Se recuerda un minuto
    si sí y 15 s si no, para que al encender Tailscale la opción aparezca pronto."""
    with _phone_lock:
        age = now() - _phone_cache["at"]
        if _phone_cache["at"] and age < (60 if _phone_cache["ready"] else 15):
            return bool(_phone_cache["ready"])
    # Sin el token de Alexa no hay iPhone de antes (v1) que recoja lo enviado; con llave, el túnel basta.
    token = config.server.token and not config.server.token_is_ephemeral
    ready = bool(token and pair_info(config, tailscale_url, funnel_on=lambda: None)["ready"])
    with _phone_lock:
        _phone_cache.update(at=now(), ready=ready)
    return ready


def forget_phone() -> None:
    with _phone_lock:
        _phone_cache.update(at=0.0, ready=False)


def qr_svg(text: str, *, border: int = 2) -> str:
    """El QR como SVG en negro sobre blanco (como lo leen todas las cámaras); la pantalla lo pone sobre su tarjeta."""
    qr = QrCode.encode_text(text, QrCode.Ecc.MEDIUM)
    size = qr.get_size() + border * 2
    path = "".join(f"M{x + border},{y + border}h1v1h-1z" for y in range(qr.get_size()) for x in range(qr.get_size()) if qr.get_module(x, y))
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {size} {size}" shape-rendering="crispEdges">'
            f'<rect width="100%" height="100%" fill="#fff"/><path d="{path}" fill="#000"/></svg>')


class NothingPlaying(Exception):
    """Nada se está viendo ahora mismo: no hay «Viendo en la TV» que enseñar ni que controlar."""


PLAYER_ACTIONS = {"toggle", "pause", "play", "skip", "seek", "next", "previous", "stop", "mute", "volume", "subtitles", "audio",
                  "channel_up", "channel_down", "guide"}

# El control remoto del iPhone (la hoja «Viendo en la TV» estirada): las mismas acciones que el mando en la interfaz
# (input.js: KEYMAP/PADMAP). Van a lo que está al frente: la interfaz de Orbital o el reproductor.
REMOTE_ACTIONS = {"up", "down", "left", "right", "select", "back", "home", "menu", "search", "options", "pageleft", "pageright",
                  "alt", "prevsection", "nextsection", "refresh"}
REMOTE_TEXT_MAX = 500


# A dónde fue una tecla del control (`target`): "ui" (la interfaz, como el mando), "player" (el reproductor al frente: ← →
# buscan, A pausa, B sale), "game" (un juego al frente: solo Inicio hace algo, como el botón Home del mando), "other" (otra
# ventana de Windows al frente sin nada abierto: la interfaz está escondida y la tecla no va; Inicio trae Orbital) y
# "offline" (la interfaz no está conectada al servidor: la tecla no tiene a quién llegar).
REMOTE_TARGETS = ("ui", "player", "game", "other", "offline")
REMOTE_MISSED = {"game": "Hay un juego al frente: desde el control solo sirve Inicio",
                 "other": "En la TV hay otra ventana al frente: Inicio trae Orbital",
                 "offline": "La interfaz de la TV no está conectada: la tecla no llegó"}


def remote_input(catalog, shell, action: str, *, ui_ready=None, front: str | None = None) -> str:
    """Un botón del control del iPhone. Devuelve a dónde fue (REMOTE_TARGETS). `ui_ready()`: ¿hay una interfaz escuchando
    los avisos del servidor? (sin ella la tecla se perdía y el iPhone oía «ok»). `front`: lo que ya se leyó al frente."""
    if action not in REMOTE_ACTIONS:
        raise ValueError("Ese botón no existe")
    front = front or _front(catalog, shell)
    if action == "home" and (front != "ui" or _video_in_corner(catalog)):
        # Como el botón Home del mando: Orbital al frente (el juego o el video se pausan o se van a la esquina) y, con el
        # video en pequeño, de vuelta a pantalla completa. Antes, en pequeño, Inicio del iPhone iba a la interfaz y el video
        # se quedaba en la esquina sin salida desde el control (Fernando, 25 nov 2026). Con otra ventana al frente, Orbital
        # vuelve a verse.
        shell.home()
        return "player" if front == "ui" else "ui" if front == "other" else front
    if front == "player":
        catalog.watch.player.phone_button(action)
    elif front == "ui":
        if ui_ready is not None and not ui_ready():
            return "offline"
        # `ms`: cuándo salió de aquí; la interfaz anota cuánto tardó en llegarle (entrada.log, «iphone→interfaz»).
        catalog.events.publish({"type": "input", "action": action, "ms": round(time.time() * 1000)})
    return front


def remote_ok(action: str, target: str) -> bool:
    """¿La tecla hizo algo? Con un juego al frente, solo Inicio (en "other", Inicio ya devuelve "ui")."""
    return target in ("ui", "player") or (action == "home" and target == "game")


def remote_text(catalog, text: str, submit: bool, replace: bool = False) -> None:
    """«Escribir» del control del iPhone: el texto va al campo con foco (la búsqueda, o la cuenta de Stremio); sin
    campo abierto, abre la búsqueda con él. `submit`: como Enter. `replace`: el texto reemplaza todo el campo (el
    iPhone manda el campo entero en cada cambio); si no, se agrega letra por letra."""
    text = str(text or "")[:REMOTE_TEXT_MAX]
    catalog.events.publish({"type": "text", "text": text, "submit": bool(submit), "replace": bool(replace)})


def _video_in_corner(catalog) -> bool:
    """El video sigue en pequeño en una esquina (Home durante un video, «En pequeño») con Orbital al frente."""
    watch = getattr(catalog, "watch", None)
    return bool(getattr(getattr(watch, "player", None), "pip", False))


def _front(catalog, shell) -> str:
    """Qué está al frente: la interfaz de Orbital ("ui"), el reproductor ("player"), un juego ("game") u otra ventana de
    Windows sin nada abierto ("other")."""
    if shell is None:
        return "ui"
    win = shell.win
    fg = win.foreground()
    if not fg or shell.is_orbital(fg):
        # Un video a pantalla completa con el foco de Windows en Orbital (detrás): el mando ya es del video
        # (shell.video_holds_screen) y el iPhone también. Antes sus teclas iban a la interfaz escondida (A le daba «Ver» a la
        # ficha de atrás) y el control enseñaba la leyenda de la interfaz, no la del video (13 dic 2026).
        holds = getattr(shell, "video_holds_screen", None)
        return "player" if holds is not None and holds() else "ui"
    running = catalog.launcher.status()
    if running and running.get("id") == "media:player":
        return "player"
    # Otra ventana (Chrome, el escritorio, Ajustes de Windows) sin nada de Orbital abierto: la interfaz está escondida. Antes
    # contaba como "ui" y la tecla movía una interfaz que no se veía (CC, 13 dic 2026).
    return "game" if running else "other"


def state_key(payload: dict) -> list:
    """Lo que el control enseña de `/api/companion/now`, sin lo que cambia solo (el minuto del video, la cuenta regresiva
    del juego en pausa, la hora del reporte): si esto cambia, `rev` sube (companion_live.Live.observe)."""
    playing = payload.get("playing")
    game = payload.get("game")
    ui = payload.get("ui") or {}
    return [{k: v for k, v in playing.items() if k not in ("position", "duration")} if playing else None,
            {k: v for k, v in game.items() if k != "closes_at"} if game else None,
            {k: v for k, v in ui.items() if k not in ("rev", "at")},
            payload.get("volume"), payload.get("players"), [i.get("id") for i in payload.get("inbox") or []]]


def now_playing(catalog) -> dict | None:
    """Lo que se ve ahora en la TV, para la tarjeta «Viendo en la TV» del iPhone. None si no hay nada abierto."""
    running = catalog.launcher.status()
    if running is None or running.get("id") != "media:player":
        return None
    player = catalog.watch.player
    now = player.now_playing()
    if now is not None:
        now["tracks"] = player.phone_tracks()  # el iPhone elige audio y subtítulos
    return now


def volume_state(catalog, system: dict | None) -> dict | None:
    """La barra de volumen del control del iPhone: el de Windows ({"level", "muted"}), el tope del Extra (`extra_max`: la
    barra va de 0 a ahí, V4-A) y, con el reproductor abierto, su Extra (`extra`: 100 sin Extra). Sin video no hay `extra`
    y el iPhone pinta esa zona apagada (V6-A, Fernando, 4 nov 2026)."""
    if system is None:
        return None
    from .playback import VOLUME_BOOST_MAX

    state = {**system, "extra_max": VOLUME_BOOST_MAX}
    running = catalog.launcher.status()
    if running is None or running.get("id") != "media:player":
        return state
    return {**state, "extra": int(getattr(catalog.watch.player, "boost", 100))}


def ui_state(catalog, shell, reported: dict, front: str | None = None) -> dict:
    """Qué pantalla tiene la TV para el control del iPhone: la que cuenta la interfaz, salvo con otra cosa al frente: el
    reproductor ("player", o "live" con la TV en vivo, y su leyenda: X = Audio y subtítulos…), un juego ("game") u otra
    ventana de Windows ("other"). Antes, con un juego, repetía la última pantalla de la interfaz (CC, 13 dic 2026)."""
    front = front or _front(catalog, shell)
    if front in ("game", "other"):
        return {**reported, "screen": front, "text_field": False, "legend": {}, "focus": None}
    if front != "player":
        return reported
    player = catalog.watch.player
    segment = player.segment
    return {**reported, "screen": "live" if segment is not None and segment.live else "player", "text_field": False,
            "legend": player.phone_legend(), "focus": None}


def set_volume(delta: float | None = None, level: int | None = None) -> dict | None:
    """El volumen de Windows (el mismo de la TV, el mando y Alexa): `delta` sube o baja (±5), `level` lo fija (0-100).
    Al subir se quita el silencio. Devuelve {"level", "muted"} o None si no hay altavoz."""
    from . import quick

    if level is None and not isinstance(delta, (int, float)):
        raise ValueError("Falta cuánto subir o bajar")
    now = quick.volume() or {"level": 0, "muted": False}
    target = int(level) if level is not None else int(now["level"] + float(delta or 0))
    target = max(0, min(100, target))
    return quick.set_volume(target, muted=False if target > now["level"] or level is not None else None)


def control_player(catalog, action: str, delta: float | None = None, level: int | None = None,
                   track: int | str | None = None) -> dict | None:
    """Un botón de la tarjeta del iPhone. Devuelve lo que quedó viendo (None si se detuvo).

    Lanza `NothingPlaying` si no hay nada abierto, y `ValueError` (en palabras) si la acción no
    aplica a lo que se ve (adelantar la TV en vivo, episodio de una película…)."""
    if action not in PLAYER_ACTIONS:
        raise ValueError("Esa acción no existe")
    if action == "volume":  # sirve con o sin algo en la TV (un juego también suena)
        if level is None and isinstance(delta, (int, float)) and now_playing(catalog) is not None:
            # V5-B: con un video, el + y − del iPhone siguen el orden del mando (pasado el 100, el Extra; al bajar, primero
            # se quita el Extra) y la TV enseña la cápsula (V7-A). Va de 5 en 5 como ▲ ▼; el freno en 100 es del iPhone.
            for _ in range(min(40, round(abs(delta) / 5))):
                catalog.watch.player._change_volume(1 if delta > 0 else -1, phone=True)
            return now_playing(catalog)
        set_volume(delta, level)
        return now_playing(catalog)
    if action == "mute" and now_playing(catalog) is None:  # sin nada en la TV: el silencio de Windows, sin tocar el nivel
        from . import quick

        now = quick.volume()
        if now is not None:
            quick.set_volume(muted=not now["muted"])
        return None
    if now_playing(catalog) is None:
        raise NothingPlaying("No hay nada en la TV ahora mismo")
    player, segment = catalog.watch.player, catalog.watch.player.segment
    live = bool(segment and segment.live)
    if action == "stop":
        player.stop()
        return None
    if action in ("subtitles", "audio"):
        player.phone_track(action, track)
        return now_playing(catalog)
    if action in ("channel_up", "channel_down", "guide"):
        if not live:
            raise ValueError("Esto no es TV en vivo")
        if action == "guide":
            player.open_channels()
        else:
            _zap_channel(catalog, segment.meta, 1 if action == "channel_up" else -1)
        return now_playing(catalog)
    if action == "mute":
        player.toggle_mute()  # el de Windows (el mismo de la TV y de Alexa), no uno aparte del reproductor
        return now_playing(catalog)
    if action in ("toggle", "pause", "play"):
        if live:
            raise ValueError("La TV en vivo no se pausa")
        paused = (not bool(player.mpv.get("pause"))) if action == "toggle" else action == "pause"
        player.set_pause(paused)
        return now_playing(catalog)
    if action == "seek":  # a un punto exacto (la barra del iPhone): `delta` son los segundos desde el principio
        if live:
            raise ValueError("La TV en vivo no se adelanta")
        if not isinstance(delta, (int, float)) or delta < 0:
            raise ValueError("Falta a qué minuto ir")
        player.seek_to(float(delta))
        return now_playing(catalog)
    if action == "skip":
        if live:
            raise ValueError("La TV en vivo no se adelanta")
        if not isinstance(delta, (int, float)):
            raise ValueError("Falta cuánto adelantar")
        player.seek(float(delta))
        return now_playing(catalog)
    # next / previous
    step = 1 if action == "next" else -1
    meta = segment.meta if segment else {}
    if live:
        _zap_channel(catalog, meta, step)
    elif meta.get("kind") == "series" and player.on_episode:
        player.on_episode(meta, step)
    else:
        raise ValueError("Esto no tiene episodios")
    return now_playing(catalog)


SUBTITLE_ACTIONS = {"apply", "reject", "delay", "search"}


def subtitle_choices(catalog, refresh: bool = False) -> dict:
    """Buscar más subtítulos: {language, language_name, offline, notice, selected, delay, delay_label, fallbacks,
    candidates: [{id, origin, lang, language, label, release, exact, badge, downloads, source, sdh, forced, selected,
    bad, more}]}. Lanza `NothingPlaying` sin video y `ValueError` con la TV en vivo."""
    if now_playing(catalog) is None:
        raise NothingPlaying("No hay nada en la TV ahora mismo")
    return catalog.watch.player.subtitle_choices(refresh)


def subtitle_action(catalog, action: str, ident: str | None = None, delta: float | None = None) -> dict:
    """«apply» (id), «reject» («Este no quedó»), «delay» (±0,5 s; 0 a tiempo) o «search» (buscar otra vez). Contesta la
    lista como queda (con «delay», además)."""
    if action not in SUBTITLE_ACTIONS:
        raise ValueError("Esa acción no existe")
    if now_playing(catalog) is None:
        raise NothingPlaying("No hay nada en la TV ahora mismo")
    player = catalog.watch.player
    if action == "apply":
        if not ident:
            raise ValueError("Falta cuál subtítulo")
        return player.apply_subtitle_choice(ident)
    if action == "reject":
        return player.reject_subtitle()
    if action == "delay":
        if not isinstance(delta, (int, float)) or abs(delta) > 30:
            raise ValueError("Falta cuánto mover los subtítulos")
        player.nudge_subtitle_delay(float(delta))
        return player.subtitle_choices()
    return player.subtitle_choices(refresh=True)


def _zap_channel(catalog, meta: dict, step: int) -> None:
    """Cambia de canal (TV en vivo): el siguiente o el anterior en la misma lista."""
    tv = catalog.tv
    guide = tv.guide(meta, meta.get("list"))
    channels = guide.get("channels") or []
    if len(channels) < 2:
        return
    here = next((i for i, c in enumerate(channels) if c.get("current")), -1)
    target = channels[(here + step) % len(channels)] if here >= 0 else channels[0 if step > 0 else -1]
    tv.tune(meta, target["id"], guide.get("category"))


# --- bandeja: lo que la TV le manda al iPhone ------------------------------------------------------
INBOX_LIMIT = 20
INBOX_ACTIONS = {"open", "download"}
# Lo que dice la TV tras mandarlo (honesto: el iPhone lo hace cuando abres Orbital ahí, o antes si iOS lo permite).
SENT_TOAST = {"open": "Enviado al iPhone: se abre cuando tengas Orbital a la mano",
              "download": "Se descargará en el iPhone en cuanto abras Orbital ahí (o en segundo plano si iOS lo permite)"}
NOT_CONNECTED = "Conecta tu iPhone en Ajustes › Aparatos y voz"


class PhoneNotConnected(ValueError):
    """No hay iPhone conectado (sin token o sin Tailscale): no hay a dónde mandar nada."""


def send_to_phone(watch, config, action: str, kind: str, meta_id: str, video_id: str | None = None, *, connected=None,
                  position: float | None = None, choice: dict | None = None) -> dict:
    """Deja un pendiente para el iPhone («Enviar al iPhone» abre el título allá; «Descargar en el iPhone» lo baja).

    El iPhone lo recoge en su próximo sondeo de `/api/companion/now` (o en segundo plano, si iOS lo deja) y lo quita
    con `inbox/ack` cuando actúa. Lanza `PhoneNotConnected` sin iPhone y `ValueError` (en palabras) si no hay qué mandar."""
    if action not in INBOX_ACTIONS:
        raise ValueError("Esa acción no existe")
    if kind not in ("movie", "series") or not meta_id:
        raise ValueError("Solo se mandan películas y series")
    if not (connected or phone_ready)(config):
        raise PhoneNotConnected(NOT_CONNECTED)
    try:
        details = watch.title_details(kind, meta_id)
    except Exception as exc:  # noqa: BLE001 - sin internet o Cinemeta caído: se dice en palabras
        raise ValueError("No pude leer ese título; intenta en un momento") from exc
    label = ""
    if kind == "series":
        video_id = video_id or (details.get("resume") or {}).get("video_id") or _first_episode(details)
        label = _episode_label(details, video_id)
    else:
        video_id = video_id or meta_id
    item = {"id": uuid.uuid4().hex[:12], "kind": kind, "meta_id": meta_id, "video_id": video_id,
            "title": details.get("title") or "", "episode_label": label, "poster": details.get("poster"),
            "action": action, "at": int(time.time()), **episode_numbers(video_id if kind == "series" else None)}
    if isinstance(position, (int, float)) and position > 0:
        item["position"] = round(float(position), 1)  # «Seguir en el iPhone»: el iPhone abre en ese segundo
        # …con la misma fuente (su huella, la misma en los dos: streams.Source.key), el mismo audio y los mismos
        # subtítulos ({"off": True} si los tenías quitados). Lo que el iPhone no encuentre, con su regla de siempre.
        item.update({k: v for k, v in (choice or {}).items() if k in ("source", "audio", "subtitle") and v})
        # …y si esa versión la elegiste tú (no la app): el iPhone la deja como tuya y no la cambia sola por lenta.
        item["source_chosen"] = bool(item.get("source") and (choice or {}).get("source_chosen") is True)
    return watch.state.inbox_add(item, INBOX_LIMIT)


def episode_numbers(video_id: str | None) -> dict:
    """`season` y `episode` como números (0 = especiales) para que el iPhone arme «T2 E5» en su idioma sin leer la
    etiqueta; de un video de Cinemeta («tt0386676:2:5»). Sin episodio: los dos en None."""
    parts = (video_id or "").split(":")
    if len(parts) >= 3 and parts[-2].isdigit() and parts[-1].isdigit():
        return {"season": int(parts[-2]), "episode": int(parts[-1])}
    return {"season": None, "episode": None}


def _first_episode(details: dict) -> str | None:
    season = next((s for s in details.get("seasons") or [] if s.get("season") != 0 and s.get("episodes")), None)
    return season["episodes"][0]["id"] if season else None


def _episode_label(details: dict, video_id: str | None) -> str:
    """«T2 · E5» (como la tarjeta «Viendo en la TV»)."""
    for season in details.get("seasons") or []:
        for episode in season.get("episodes") or []:
            if episode.get("id") == video_id:
                return f"{'Especial' if season['season'] == 0 else 'T' + str(season['season'])} · E{episode.get('episode')}"
    return ""


def inbox_pending(state) -> list[dict]:
    return state.inbox()


def inbox_ack(state, ids: list[str]) -> int:
    return state.inbox_ack([i for i in ids if isinstance(i, str)][:INBOX_LIMIT * 2])


# --- modo acompañante de juegos (el iPhone mientras juegas) -----------------------------------------------------------
GAME_ACTIONS = {"resume", "home", "close"}
POWER_MODES = ("efficiency", "balanced", "performance")
BATTERY_LEVELS = {0: "empty", 1: "low", 2: "medium", 3: "full"}


def _system(item) -> str:
    """De dónde es el juego, en una palabra: steam, geforcenow, o el sistema del emulador (switch, gba, ps2…)."""
    if item is None:
        return "other"
    if item.source == "geforcenow" or item.id.startswith("gfn:"):
        return "geforcenow"
    if item.category == "steam" or item.source == "steam":
        return "steam"
    return str(getattr(item, "system", None) or item.source or "other")


def game_now(catalog, shell) -> dict | None:
    """El juego abierto para el iPhone (None si no hay, o si es un video: ese va en «playing»)."""
    running = catalog.launcher.status()
    if not running or str(running.get("id", "")).startswith("media:"):
        return None
    item_id = running["id"]
    item = catalog.get(item_id)
    art = {}
    for kind, attr in (("cover", "art_path"), ("hero", "hero_path"), ("logo", "logo_path")):
        if item is not None and getattr(item, attr, None):
            art[kind] = f"/api/art/{quote(item_id, safe=':')}?kind={kind}"
    paused = bool(getattr(shell, "paused", None))
    closes_at = None
    since = getattr(shell, "paused_since", None)
    limit = getattr(getattr(shell, "sessions", None), "game_idle_minutes", 0) * 60
    if paused and since is not None and limit:
        closes_at = int(time.time() + max(0.0, limit - (time.monotonic() - since)))
    return {"id": item_id, "title": running.get("title") or (item.title if item else ""), "system": _system(item),
            "runner": running.get("runner") or "", "art": art, "started": int(running.get("started") or 0),
            "paused": paused, "closes_at": closes_at}


def game_action(catalog, shell, action: str) -> dict | None:
    """«Volver al juego», «Ir al Inicio» o «Cerrar» desde el iPhone. Devuelve el juego como queda."""
    if action not in GAME_ACTIONS:
        raise ValueError("Acción desconocida")
    if game_now(catalog, shell) is None:
        raise NothingPlaying("No hay ningún juego abierto")
    if action == "resume":
        shell.resume()
    elif action == "home":
        if not getattr(shell, "paused", None):
            shell.home()  # al frente el juego: se congela y Orbital sale (como Home en el mando)
    else:
        shell.stop_game()
    return game_now(catalog, shell)


def _battery_level(value) -> str | None:
    """La pila como la dice XInput. None si no se sabe: antes un control sin dato salía como «wired» (con cable) y el
    iPhone le pintaba el enchufe (CC, 13 dic 2026)."""
    if value in ("wired", "full", "medium", "low", "empty"):
        return value
    return BATTERY_LEVELS.get(value) if isinstance(value, int) else None


def console_state(catalog) -> dict:
    """Cómo está la consola (el iPhone lo pide cada ~30 s mientras juegas): batería, energía, brillo, wifi, mandos y
    memoria (con los programas que se pueden cerrar; nunca el juego ni Orbital)."""
    from . import gamepad, health, memory, quick, system

    snap = quick.snapshot()
    wifi = system.wifi() or {}
    running = catalog.launcher.status() or {}
    protect = {running["pid"]} if running.get("pid") else set()
    apps = memory.usage(limit=6, protect_pids=protect)
    free = health.free_ram_mb()
    return {
        "battery": snap.get("battery"), "power_mode": snap.get("power_mode"), "brightness": snap.get("brightness"),
        "wifi": {"ssid": wifi.get("ssid"), "signal": wifi.get("signal")} if wifi else None,
        "controllers": [{"kind": c.get("kind", "other"), "battery": _battery_level(c.get("battery")),
                         "heard": c.get("heard")} for c in gamepad.connected_controllers()],
        "memory": {"free_gb": round(free / 1024, 1) if free is not None else None,
                   "apps": [{"name": a.name, "gb": round(a.mb / 1024, 1), "closable": a.closable} for a in apps]},
    }


def console_action(catalog, power_mode: str | None = None, close_app: str | None = None) -> dict:
    """Del iPhone: cambiar el modo de energía o cerrar un programa que se come la memoria (nunca el juego ni Orbital)."""
    from . import memory, quick

    if power_mode is not None:
        if power_mode not in POWER_MODES:
            raise ValueError("Modo de energía desconocido")
        quick.set_power_mode(power_mode)
    if close_app is not None:
        running = catalog.launcher.status() or {}
        protect = {running["pid"]} if running.get("pid") else set()
        found = next((a for a in memory.usage(limit=200, protect_pids=protect) if a.name.lower() == close_app.lower()
                      or a.exe == close_app.lower()), None)
        if found is None:
            raise LookupError("Ese programa ya no está abierto")
        memory.close(found.exe, protect_pids=protect)
    return console_state(catalog)


def captures_since(started: float) -> int:
    """Cuántas capturas se tomaron desde que empezó el juego (para la tarjeta de resumen del iPhone)."""
    from . import capture

    try:
        return sum(1 for c in capture.gallery(limit=200) if c.get("time", 0) >= started)
    except OSError:
        return 0


def note_played(state, item_id: str, title: str, seconds: float, *, total_seconds: float = 0, crashed: bool = False,
                low_memory: bool = False, captures: int = 0) -> dict | None:
    """Al cerrarse un juego, un pendiente en la bandeja del iPhone (la tarjeta de resumen). Solo con iPhone conectado."""
    if not state.settings().get("companion_seen"):
        return None
    item = {"id": uuid.uuid4().hex[:12], "action": "played", "meta_id": item_id, "video_id": str(int(time.time())),
            "title": title, "seconds": int(seconds), "total_seconds": int(total_seconds), "crashed": bool(crashed),
            "low_memory": bool(low_memory), "captures": int(captures), "at": int(time.time())}
    return state.inbox_add(item, INBOX_LIMIT)
