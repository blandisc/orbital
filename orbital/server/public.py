"""El puerto público (Alexa, el iPhone, el túnel): qué rutas se abren afuera, con qué clave y con qué tope."""

from __future__ import annotations

import asyncio
import re
import threading
import time
from typing import Any

from fastapi import Depends, FastAPI, HTTPException, Request
from fastapi.concurrency import run_in_threadpool
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse, Response, StreamingResponse

from .. import __version__, companion, devices, home_lan, input_log, phone_games
from ..api import (
    addons,
    foryou,
    library,
    media,
    saves,
)
from ..api.live import VoiceRequest
from ..api.play import humane_error  # noqa: F401 - se importa desde aquí
from ..api.slow import in_lane, remote, slow
from ..api.ui import SETTINGS  # noqa: F401
from ..config import Config
from ..foryou import SERVICE_ERRORS, TV_ONLY_PREFIXES, entries
from ..library import debrid, trakt
from .base import FailedTokens, invalid_request, log, token_ok
from .phone import (
    KEY_REQUIRED,
    MEDIA_ID,
    QUICK_CODE_WRONG,
    REMOTE_HEADERS,
    ChoicesSync,
    CompanionAck,
    CompanionConsole,
    CompanionGame,
    CompanionInput,
    CompanionPlayerAction,
    CompanionSubtitles,
    CompanionText,
    KeyRequired,
    ResumeSync,
    bearer,
    device_of,
    forget_device,
    key_required,
    remote_page,
    resume_for_device,
    resume_from_device,
    with_key,
)

# Trozo con que la TV lee y manda el archivo de un juego al iPhone (1 dic 2026: con 64 KB, ~5 MB/s por la wifi de casa).
GAME_FILE_CHUNK = 4 * 1024 * 1024

MAX_PUBLIC_BODY = 16 * 1024
PENDING_DETAIL = "La tecla anterior aún se está aplicando"  # C5: un reintento mientras la primera sigue en camino
MAX_SAVE_BODY = 64 * 1024 * 1024  # una partida (el disco de Xbox pesa ~5 MB); solo con llave de aparato


def from_phone_event(kind: str, meta_id: str, title: str) -> dict:
    """PA-1: lo que la interfaz de la TV anima cuando el iPhone manda algo (components/phone-arrival.js). El póster, el de
    metahub (el mismo de las filas) cuando el título trae su IMDb."""
    imdb = meta_id if re.fullmatch(r"tt\d{5,10}", meta_id or "") else None
    return {"type": "from-phone", "kind": kind, "id": meta_id, "title": (title or "")[:200],
            "poster": f"https://images.metahub.space/poster/medium/{imdb}/img" if imdb else None}


def create_public_app(config: Config, main_app: FastAPI, guard: FailedTokens | None = None) -> FastAPI:
    """App mínima para internet (Alexa y el iPhone a través del túnel): voz, ping, «Ver en la TV» y las claves de «Para ti» para la app del iPhone, siempre con token.

    Corre en otro puerto (server.public_port). Aunque el túnel entregue las peticiones desde
    127.0.0.1, aquí no hay excepciones para "local": sin token no se hace nada.
    """
    public = FastAPI(title="Orbital · Alexa", docs_url=None, redoc_url=None, openapi_url=None)
    public.add_exception_handler(RequestValidationError, invalid_request)  # type: ignore[arg-type]
    public.state.main = main_app
    public.add_exception_handler(KeyRequired, key_required)

    guard = guard or FailedTokens()
    measured: set[tuple[bool, bool]] = set()

    protos: set[tuple] = set()

    def proto_of(request: Request) -> str:
        """CC: con qué HTTP llegó la petición a Orbital. Funnel (tailscaled) entrega en HTTP/1.1 por localhost aunque el
        iPhone le hable en HTTP/2: si el túnel lo dice en una cabecera (`Via`, `X-Forwarded-Proto`), se anota una vez."""
        version = str(request.scope.get("http_version") or "?")
        combo = (version, request.headers.get("via", "")[:40], request.headers.get("x-forwarded-proto", "")[:10])
        if combo not in protos and len(protos) < 8:
            protos.add(combo)
            log.info("Túnel: HTTP/%s · Via %s · X-Forwarded-Proto %s", *(c or "no" for c in combo))
        return version

    def seen_headers(request: Request) -> None:
        """CX6: ¿el túnel (Funnel) dice quién llama? Se anota una vez por combinación si trae las cabeceras, nunca su valor."""
        combo = ("x-forwarded-for" in request.headers, "tailscale-funnel-request" in request.headers)
        if combo not in measured and len(measured) < 4:
            measured.add(combo)
            log.info("Túnel: X-Forwarded-For %s · Tailscale-Funnel-Request %s", *("sí" if c else "no" for c in combo))

    one_at_a_time: list[asyncio.Lock] = []  # los intentos fallidos esperan en fila, no en paralelo
    waiting = [0]
    MAX_WAITING = 20  # más que esto en fila: 429 al instante (no se acumulan conexiones abiertas)

    @public.middleware("http")
    async def require_token(request: Request, call_next):
        # Un comando de voz cabe en unos cientos de bytes: 5 MB de texto ocupaban el servidor segundos.
        try:
            size = int(request.headers.get("content-length") or 0)
        except ValueError:
            size = MAX_PUBLIC_BODY + 1
        if not request.headers.get("content-length") and "chunked" in request.headers.get("transfer-encoding", "").lower():
            size = MAX_PUBLIC_BODY + 1  # sin tamaño declarado no se puede medir antes de leerlo todo
        is_save = request.method == "PUT" and request.url.path.startswith("/api/saves/")
        if size > (MAX_SAVE_BODY if is_save and request.headers.get("content-length") else MAX_PUBLIC_BODY):
            return JSONResponse({"detail": "Petición demasiado grande"}, status_code=413)
        key = FailedTokens.key(request)
        seen_headers(request)
        if request.url.path == "/clave":  # el código de acceso rápido: la página que lo pide (no lleva nada)
            return await call_next(request)
        if request.url.path.startswith(("/escribir/", "/clave/")):
            code = request.url.path.split("/", 2)[2].strip("/")
            if guard.blocked(key):
                return JSONResponse({"detail": "Demasiados intentos"}, status_code=429)
            if request.url.path.startswith("/clave/"):
                code = main_app.state.remote_input.resolve(code) or ""
                request.state.remote_code = code
                if not code and request.method == "GET":
                    await asyncio.sleep(guard.failed(key))
                    return HTMLResponse(remote_page({"ask_code": True, "error": QUICK_CODE_WRONG}), status_code=404,
                                        headers=REMOTE_HEADERS)
            if main_app.state.remote_input.form(code) is not None:
                return await call_next(request)
            await asyncio.sleep(guard.failed(key))
            if request.method == "GET":
                return HTMLResponse(remote_page(None), status_code=404, headers=REMOTE_HEADERS)
            return JSONResponse({"detail": "Este código ya no sirve. Vuelve a abrir el formulario en la TV."}, status_code=404)
        if request.url.path == "/api/devices/pair" and request.method == "POST":  # el código del QR, sin token
            if guard.blocked(key):
                return JSONResponse({"detail": "Demasiados intentos"}, status_code=429)
            response = await call_next(request)
            if response.status_code == 404:
                await asyncio.sleep(guard.failed(key))
            return response
        paired = main_app.state.devices
        sent = bearer(request)
        if paired.is_key(sent):  # la llave del aparato (K1-A)
            found, device = paired.check(sent)
            if device is not None:
                guard.succeeded(key)
                if device.get("platform") == "mac" and not devices.mac_may(request.url.path):  # MC-A
                    return JSONResponse({"detail": "La Mac solo prepara juegos"}, status_code=403)
                request.state.device = device
                return await call_next(request)
            if found in ("removed", "unknown") and not guard.blocked(key):
                guard.failed(key)
                said = ("Esta TV te quitó: vuelve a escanear el código de tu TV" if found == "removed"
                        else "Tu TV es nueva: vuelve a escanear su código")
                return JSONResponse({"code": f"device_{found}", "detail": said}, status_code=401)
        # El token correcto pasa siempre: quien falsifica tu dirección no te deja fuera.
        elif token_ok(request, config.server.token):
            guard.succeeded(key)
            upgrading = request.url.path.startswith("/api/devices/upgrade")  # CX8-A: del token a la llave, con el sí en la TV
            if request.url.path not in devices.ALEXA_PATHS and not upgrading and paired.any():  # K1-13: el token ya solo es de Alexa
                return JSONResponse(KEY_REQUIRED, status_code=401)
            return await call_next(request)
        if guard.blocked(key):
            return JSONResponse({"detail": "Demasiados intentos"}, status_code=429)
        if waiting[0] >= MAX_WAITING:
            guard.failed(key)
            return JSONResponse({"detail": "Demasiados intentos"}, status_code=429)
        if not one_at_a_time:
            one_at_a_time.append(asyncio.Lock())
        waiting[0] += 1
        try:
            async with one_at_a_time[0]:  # 600 intentos a la vez ya no esperan 5 s en total, sino uno tras otro
                if guard.blocked(key):  # se bloqueó mientras esperaba en la fila
                    return JSONResponse({"detail": "Demasiados intentos"}, status_code=429)
                await asyncio.sleep(guard.failed(key))
        finally:
            waiting[0] -= 1
        return JSONResponse({"detail": "Token inválido"}, status_code=401)

    # Las partidas de los emuladores del iPhone (orbital/saves.py): solo con la llave del aparato, nunca con el token de Alexa.
    def save_key(request: Request) -> None:
        if device_of(request) is None:
            raise KeyRequired()

    deps = getattr(main_app.state, "deps", None)
    if deps is not None:
        public.include_router(saves.router(deps), dependencies=[Depends(save_key)])

    @public.api_route("/api/ping", methods=["GET", "HEAD"])  # HEAD: los monitores de disponibilidad
    def ping() -> dict:
        return {"ok": True, "service": "orbital", "version": __version__, **companion.contract()}  # F1

    @public.post("/api/voice")
    async def voice_command(body: VoiceRequest) -> dict:
        return await main_app.state.run_voice(body, remote=True)

    @public.get("/api/voice/hints")
    async def voice_hints() -> dict:
        """La pista del iPhone por el túnel: las tres frases de este momento (con token, como todo aquí)."""
        return await run_in_threadpool(main_app.state.voice_hints)

    @public.get("/api/system")
    async def system_players() -> dict:
        """IN2-A por el túnel: solo los controles conectados (uno por jugador, con su batería). El wifi y Alexa se quedan
        en el puerto local: el iPhone no los usa."""
        from ..api.ui import connected_players
        return {"players": await run_in_threadpool(connected_players)}

    def saw_phone(request: Request | None = None) -> None:
        """Para Ajustes › Cuentas: en memoria, la hora exacta (¿está abierta ahora?) y en disco, una escritura cada 10
        min como mucho («Lo usaste hace 2 h»). Con la app nueva, por aparato (iPhone e iPad usan el mismo token, y la
        tele decía «Conectado» por el iPad aunque el iPhone hubiera perdido la conexión)."""
        deps = getattr(main_app.state, "deps", None)
        if deps is not None:
            deps.extra["phone_seen"] = time.time()
        state = getattr(main_app.state.catalog, "state", None)
        keyed = device_of(request) if request is not None else None
        device = ({"id": keyed["device_id"], "name": keyed["name"], "kind": keyed["platform"]} if keyed
                  else companion.device_from(request.headers) if request is not None else None)
        if device is not None and deps is not None and state is not None:
            companion.remember_device(state, deps.extra.setdefault("phones", {}), device, time.time())
        if state is not None and time.time() - float(state.settings().get("companion_seen") or 0) > 600:
            state.set_setting("companion_seen", time.time())

    @public.get("/api/companion")
    def companion_keys(request: Request) -> dict:
        """La app del iPhone toma de aquí lo de «Para ti» para no escribirlo dos veces: la clave de TMDB, la aplicación
        de Trakt (su Client ID, que no es secreto; el secreto no sale de aquí) y el país. La sesión de Trakt de la consola
        ya no se presta: el iPhone conecta la suya con un código (cada app con su sesión)."""
        p = config.para_ti
        saw_phone(request)  # Ajustes › Cuentas: el iPhone está conectado (antes decía siempre «Conectar»)
        # Lo primero que pide la app al escanear el QR: la TV lo celebra si tiene el QR a la vista (antes solo se quedaba
        # el código, sin saber si ya había funcionado). Con el QR cerrado la interfaz no dice nada (la app también lo
        # pide al abrirse).
        bus = getattr(main_app.state, "bus", None)
        if bus is not None:
            bus.publish_threadsafe({"type": "phone-linked"})
        foryou = getattr(main_app.state.catalog, "foryou", None)
        key = foryou.key if foryou else (lambda name: getattr(p, name))  # las escritas en la TV, o las de config.yaml
        return {"tmdb_key": key("tmdb_key"), "trakt_client_id": key("trakt_client_id"), "region": p.region,
                "pairing": 2,  # K1-12: esta TV reparte llaves por aparato
                "tv_id": main_app.state.devices.tv_id(),  # TEC-30: una TV reinstalada tiene otro
                "lan": lan_info(device_of(request)),  # CC · remote_lan: el control por la red de casa (None: por Funnel)
                **companion.contract()}  # F1: versión del contrato y capacidades

    @public.get("/escribir/{code}")
    def remote_form(code: str) -> HTMLResponse:
        """La página del celular para escribir en la tele (correo, contraseña, una clave)."""
        return HTMLResponse(remote_page(main_app.state.remote_input.form(code)), headers=REMOTE_HEADERS)

    # El código de acceso rápido (Fernando, 3 nov): la misma página sin escanear, desde cualquier navegador.
    @public.get("/clave")
    def quick_code_page() -> HTMLResponse:
        return HTMLResponse(remote_page({"ask_code": True}), headers=REMOTE_HEADERS)

    @public.get("/clave/{short}")
    def quick_code_form(short: str, request: Request) -> HTMLResponse:
        return HTMLResponse(remote_page(main_app.state.remote_input.form(request.state.remote_code)), headers=REMOTE_HEADERS)

    @public.post("/clave/{short}")
    async def quick_code_send(short: str, request: Request) -> JSONResponse:
        return await remote_send(request.state.remote_code, request)

    @public.post("/escribir/{code}")
    async def remote_send(code: str, request: Request) -> JSONResponse:
        try:
            body = await request.json()
        except ValueError:
            body = {}
        remote = main_app.state.remote_input
        values = body.get("values") if isinstance(body, dict) else None
        extra = None
        purpose = remote.purpose(code)
        if purpose in debrid.SERVICES:  # CA2-A: la clave se prueba aquí, nunca en la interfaz
            token = values.get("token") if isinstance(values, dict) else None
            try:
                account = await run_in_threadpool(main_app.state.catalog.watch.check_rd_token, str(token or ""), purpose)
            except ValueError as exc:
                return JSONResponse({"detail": remote.fail(code, str(exc))}, status_code=400)
            except ConnectionError as exc:
                return JSONResponse({"detail": str(exc)}, status_code=503)
            extra = {"account": account}
        problem = remote.submit(code, values, extra)
        if problem:
            return JSONResponse({"detail": problem}, status_code=400)
        return JSONResponse({"ok": True, **({"account": extra["account"]} if extra else {})})

    @public.post("/api/stremio/play")
    def play_on_tv(body: media.PlayRequest) -> dict:
        """«Ver en la TV» desde el iPhone: lo mismo que la tarjeta de la TV (la fuente recomendada, donde ibas).
        No da más de lo que ya da la voz («pon The Office»): solo poner un título de Stremio."""
        # PA-1 (11 dic 2026): la TV lo enseña al instante, con su póster y «Desde tu iPhone», antes de buscar la versión
        # (con una fuente lenta eso tardaba 32 s sin que la tele dijera nada).
        main_app.state.catalog.events.publish(from_phone_event(body.kind, body.id, body.title))
        return main_app.state.play_stremio(body)

    @public.get("/api/stremio/sources")
    async def versions_for_phone(kind: str, id: str, video: str | None = None) -> dict:
        """«Cómo lo ves» del iPhone: las versiones de lo que suena en la TV, igual que las ve la TV (sin URLs). Sin esta ruta
        el iPhone decía «No pude traer las versiones de tu TV» con la TV prendida (26 nov 2026)."""
        if not MEDIA_ID.match(id) or (video is not None and not MEDIA_ID.match(video)):
            raise HTTPException(400, "Título inválido")
        return await main_app.state.stream_sources(kind, id, video)

    _foryou_public_routes(public, main_app)

    now_logged = [0.0]  # la última vez que entrada.log anotó un /now rápido (uno por minuto; los lentos, todos)

    def now_payload(request: Request | None) -> tuple[dict, dict]:
        """«Viendo en la TV» del iPhone: qué se ve ahora, con la revisión (`rev`) que lo dice. Sin `request` es la mirada
        de quien espera (no cuenta como visita del iPhone). Devuelve también cuánto tardó cada parte."""
        from ..api.ui import connected_players

        clock = time.perf_counter
        took: dict[str, float] = {}
        mark = [clock()]

        def lap(name: str) -> None:
            now = clock()
            took[name] = round((now - mark[0]) * 1000, 1)
            mark[0] = now

        catalog, shell = main_app.state.catalog, main_app.state.shell
        if request is not None:
            saw_phone(request)  # lo que el iPhone pide abierto (antes solo contaba /api/companion, que pide al emparejarse)
        front = companion._front(catalog, shell)  # noqa: SLF001
        lap("front_ms")
        catalog.launcher.status()
        lap("status_ms")
        playing = companion.now_playing(catalog)  # con un video, le pregunta a mpv
        lap("playing_ms")
        game = companion.game_now(catalog, shell)  # el modo acompañante (None sin juego)
        # qué pantalla y si hay un campo de texto (el iPhone enseña «Escribir»); con el reproductor al frente,
        # "player"/"live" y su leyenda; con un juego, "game"; con otra ventana, "other"
        ui = companion.ui_state(catalog, shell, dict(main_app.state.ui_state), front=front)
        lap("game_ms")
        system = _volume()
        lap("volume_ms")
        players = connected_players()
        lap("players_ms")
        # Lo que la TV le dejó al iPhone («Enviar» / «Descargar en el iPhone») viaja aquí: ni una petición de más.
        payload = {"playing": playing, "inbox": companion.inbox_pending(catalog.state), "game": game, "ui": ui,
                   "volume": companion.volume_state(catalog, system),  # {"level", "muted"} y el Extra
                   "players": players}  # los controles de la TV, al momento (antes solo en /api/system)
        live = main_app.state.companion_live
        payload["rev"] = live.observe(companion.state_key(payload))
        payload["at"] = round(live.at, 3)
        return payload, took

    async def answer_now(request: Request, since: int | None, wait: float, via: str) -> dict:
        """/now al momento o, con `since` y `wait`, en cuanto algo cambie (esperando en el bucle, sin hilo)."""
        live = main_app.state.companion_live
        started = time.perf_counter()
        waited = None
        if since is not None and wait > 0:
            await live.wait(since, wait, lambda: in_lane(now_payload, None), gone=request.is_disconnected)
            waited = round(time.perf_counter() - started, 2)
            if await request.is_disconnected():  # colgó: nadie leerá la respuesta (ni se arma)
                input_log.record([{"from": "iphone-now", "via": via, "since": since, "waited_s": waited, "gone": True}])
                return {"rev": live.rev, "gone": True}
        built = time.perf_counter()
        payload, took = await in_lane(now_payload, request)
        total = round((time.perf_counter() - built) * 1000, 1)
        if total > 40 or waited is not None or time.monotonic() - now_logged[0] > 60:
            now_logged[0] = time.monotonic()
            input_log.record([{"from": "iphone-now", "via": via, "proto": proto_of(request), "ms": total, **took,
                               "since": since, "waited_s": waited, "rev": payload["rev"]}])
        return payload

    @public.get("/api/companion/now")
    async def companion_now(request: Request, since: int | None = None, wait: float = 0) -> dict:
        """«Viendo en la TV» del iPhone (o `null` si no hay nada abierto). CC: con `since` (el `rev` que ya tiene) y `wait`
        (segundos, hasta 25), contesta en cuanto algo cambia: la pantalla, el foco, lo que suena, el volumen, los controles."""
        return await answer_now(request, since, wait, "funnel")

    public.state.control_now = answer_now

    def lan_info(device: dict | None) -> dict | None:
        """CC · remote_lan: cómo llegar al control por la red de casa (la dirección, el saludo y un pase de este aparato).
        None sin llave de aparato o si la TV no sirve en la red de casa."""
        if not device or device.get("platform") == "mac":
            return None
        port = getattr(public.state, "lan_port", None)
        address = home_lan.private_ipv4() if port else None
        if not address:
            return None
        passes: home_lan.Passes = public.state.lan_passes
        return {"base": f"http://{address}:{port}", "orbital": passes.orbital,
                "pass": passes.issue_control(device["device_id"]), "header": "X-Orbital-Pass",
                "expires": int(time.time()) + home_lan.CONTROL_TTL - 60,
                "input": "/control/input", "now": "/control/now"}

    @public.get("/api/companion/lan", dependencies=[Depends(save_key)])
    def companion_lan(request: Request) -> JSONResponse:
        """CC · el control por la red de casa: `GET <base>/hola` dice `orbital` (que es esta TV); luego `POST <base>/control/input`
        y `GET <base>/control/now` con el pase en `X-Orbital-Pass` (nunca la llave). 404 si la TV no sirve en la red de casa:
        el control sigue por Funnel."""
        info = lan_info(device_of(request))
        if info is None:
            return JSONResponse({"detail": "La TV no está en la red de casa", "code": "sin red de casa"}, status_code=404)
        return JSONResponse(info, headers={"Cache-Control": "no-store"})

    @public.post("/api/companion/activity")
    def companion_activity(body: dict) -> dict:
        """LA-B: el buzón de la isla «Viendo en la TV» del iPhone. Con él (y la llave de Apple en la TV) la TV le avisa a la
        isla al cambiar lo que suena, con la app cerrada. `ready`: si la TV tiene la llave."""
        island = getattr(main_app.state, "island", None)
        if island is None:
            raise HTTPException(503, "Esta TV no guarda avisos")
        token, language, sandbox = body.get("token"), body.get("language"), body.get("sandbox")
        if not isinstance(token, str) or not isinstance(language, str) or not isinstance(sandbox, bool):
            raise HTTPException(422, "Falta el buzón")
        try:
            island.register(token.lower(), language, sandbox)
        except ValueError as error:
            raise HTTPException(422, str(error)) from None
        except OSError:
            log.warning("No pude guardar el buzón de avisos", exc_info=True)
            raise HTTPException(503, "La TV no pudo guardar el buzón de avisos. Revisa que tenga espacio en el disco.") from None
        return {"ready": island.key() is not None}

    @public.get("/api/tv/logo")
    def companion_channel_logo(id: str) -> FileResponse:
        """El logo del canal que se ve (el iPhone lo pinta en «Viendo en la TV»)."""
        path = main_app.state.catalog.tv.logo_path(id[:200])
        if path is None:
            raise HTTPException(404, "Ese canal no tiene logo.")
        return FileResponse(path, headers={"Cache-Control": "public, max-age=86400"})

    @public.post("/api/companion/choices")
    def companion_choices(body: ChoicesSync) -> dict:
        """El audio, la variante y los subtítulos que eligió cada título, en la TV y en el iPhone: el iPhone manda lo que
        cambió y recibe lo que cambió aquí desde `since`. Si la TV lo cambió después de lo que el iPhone vio, gana la TV
        (`rejected`; su valor va en `changed`). No da más que eso: ni historial ni lo que se ve."""
        state = main_app.state.catalog.state
        rejected = []
        for meta_id, change in body.changes.items():
            if not MEDIA_ID.match(meta_id):
                continue
            fields = {k: getattr(change, k) for k in ("audio", "spanish", "subtitles") if getattr(change, k) is not None}
            fields.update({k: None for k in change.forget if k in ("audio", "spanish", "subtitles")})
            if not state.apply_choice(meta_id, fields, change.base_rev):
                rejected.append(meta_id)
        rev, changed = state.choices_since(body.since)
        for meta_id in rejected:  # lo que ganó la TV vuelve aunque sea viejo
            prefs = state.prefs(f"stremio:{meta_id}")
            changed[meta_id] = {**{k: prefs[k] for k in ("audio", "spanish", "subtitles") if isinstance(prefs.get(k), str)},
                                "rev": prefs.get("rev") or 0}
        return {"rev": rev, "changed": changed, "rejected": rejected}

    @public.post("/api/companion/resume")
    def companion_resume(body: ResumeSync) -> dict:
        """«Continuar» en cualquier aparato: el iPhone, iPad o Mac manda con qué fuente, audio y subtítulos vio cada video
        (gana lo más reciente, de aquí o de allá) y recibe lo que la TV recuerda de los títulos que pide en `want`."""
        watch = main_app.state.catalog.watch
        for meta_id, change in body.changes.items():
            if MEDIA_ID.match(meta_id) and MEDIA_ID.match(change.video_id):
                watch.apply_resume(meta_id, resume_from_device(change))
        wanted = [m for m in body.want if MEDIA_ID.match(m)]
        return {"resume": {m: resume_for_device(v) for m, v in watch.resumes_for(wanted).items()}}

    @public.post("/api/companion/inbox/ack")
    def companion_inbox_ack(body: CompanionAck) -> dict:
        """El iPhone ya actuó sobre estos pendientes: se quitan de la bandeja."""
        return {"removed": companion.inbox_ack(main_app.state.catalog.state, body.ids)}

    # La libreta de pedidos a Real-Debrid, para el iPhone (contrato «requests»): sin claves ni enlaces. Por ahora con el
    # token del túnel; pasa a la llave de cada aparato cuando existan (AD-3).
    # La lista de complementos, para el iPhone (corte S6, contrato `routes`): direcciones tapadas.
    @public.get("/api/addons")
    def companion_addons(request: Request, full: int = 0) -> JSONResponse:
        if full:  # las direcciones completas: solo con llave de aparato (contrato, secrets)
            with_key(request)
        return JSONResponse(main_app.state.catalog.watch.addon_list.shared(full=bool(full)),
                            headers={"Cache-Control": "no-store"})

    @public.put("/api/addons")
    async def companion_addons_put(request: Request):
        return await addons.addons_put(main_app.state.catalog.watch, request, device_of(request))

    # Las llaves por aparato (K1-A, contrato «devices»).
    @public.post("/api/devices/pair")
    async def pair_device(request: Request) -> JSONResponse:
        try:
            body = await request.json()
        except ValueError:
            body = {}
        body = body if isinstance(body, dict) else {}
        try:
            sent = bearer(request)
            got = main_app.state.devices.pair(body.get("code"), body.get("name"), body.get("platform"),
                                              previous=sent if devices.Devices.is_key(sent) else "")
        except devices.PairError as exc:
            return JSONResponse({"detail": exc.detail}, status_code=exc.status)
        bus = getattr(main_app.state, "bus", None)
        if bus is not None:
            bus.publish_threadsafe({"type": "phone-linked", "name": got["name"], "platform": got["platform"]})
            bus.publish_threadsafe({"type": "settings-changed"})
        log.info("Aparato emparejado: %s (%s)", got["name"], got["platform"])
        return JSONResponse({"device_id": got["device_id"], "key": got["key"], "tv_name": "Orbital",
                             "tv_id": main_app.state.devices.tv_id()},
                            headers={"Cache-Control": "no-store"})

    @public.get("/api/devices")
    def companion_devices(request: Request) -> dict:
        mine = device_of(request)
        if mine is None:
            raise KeyRequired()
        return {"devices": main_app.state.devices.listing(this=mine["device_id"])}

    @public.delete("/api/devices/{device_id}")
    def companion_device_remove(device_id: str, request: Request) -> dict:
        mine = device_of(request)
        if mine is None:
            raise KeyRequired()
        if not devices.may_remove(mine, device_id):  # CX5: un iPad solo se quita a sí mismo
            raise HTTPException(403, "Solo tu iPhone o la TV pueden quitar otro aparato")
        if not forget_device(main_app, device_id):
            raise HTTPException(404, "Ese aparato ya no está")
        return {"devices": main_app.state.devices.listing(this=mine["device_id"])}

    @public.post("/api/devices/upgrade")
    async def companion_device_upgrade(request: Request) -> JSONResponse:
        """CX8-A: un iPhone con el token de antes pide su llave sin volver a escanear; la TV pregunta en pantalla."""
        if device_of(request) is not None:
            raise HTTPException(409, "Este aparato ya tiene su propia conexión.")
        try:
            body = await request.json()
        except ValueError:
            body = {}
        body = body if isinstance(body, dict) else {}
        try:
            ident = main_app.state.devices.ask_upgrade(body.get("name"), body.get("platform"))
        except devices.PairError as exc:
            return JSONResponse({"detail": exc.detail}, status_code=exc.status)
        pending = main_app.state.devices.pending_upgrade()
        bus = getattr(main_app.state, "bus", None)
        if bus is not None and pending:
            bus.publish_threadsafe({"type": "device-upgrade", **pending})
        return JSONResponse({"id": ident, "detail": "Confirma en la TV"}, status_code=202)

    @public.get("/api/devices/upgrade/{ident}")
    def companion_device_upgrade_result(ident: str) -> JSONResponse:
        state, got = main_app.state.devices.upgrade_result(ident)
        if state == "waiting":
            return JSONResponse({"detail": "Confirma en la TV"}, status_code=202)
        if state == "denied":
            return JSONResponse({"detail": "La TV dijo que no"}, status_code=403)
        if state != "ok" or got is None:
            return JSONResponse({"detail": "Ya no sirve: vuelve a pedirlo, o escanea el código de tu TV"}, status_code=404)
        return JSONResponse({"device_id": got["device_id"], "key": got["key"], "tv_name": "Orbital",
                             "tv_id": main_app.state.devices.tv_id()}, headers={"Cache-Control": "no-store"})

    @public.get("/api/realdebrid")
    def companion_debrid(request: Request, full: int = 0) -> JSONResponse:
        """Tu Real-Debrid para el iPhone; con ?full=1 la clave entera («Usar la de la TV»), solo con llave."""
        watch = main_app.state.catalog.watch
        device = with_key(request) if full else device_of(request)
        if device is None:
            raise KeyRequired()
        out = addons.run_debrid_status(watch)
        if full:
            out["token"] = watch.rd_token()
            watch.events.publish({"type": "toast", "message": f"«{device['name']}» tomó la clave de {watch.debrid_name}",
                                  "detail": "Si no fuiste tú, quítalo en Ajustes › Aparatos y voz"})
        return JSONResponse(out, headers={"Cache-Control": "no-store"})

    @public.put("/api/realdebrid")
    async def companion_debrid_put(request: Request) -> JSONResponse:
        """«Pasar a la TV»: la clave fija de tu nube, probada antes de guardarla (contrato, secrets). Con «service»
        (realdebrid, torbox o alldebrid) esa nube queda como la de la TV; sin él, Real-Debrid (el iPhone de antes)."""
        device = with_key(request, "rd_put", inbound=True)
        try:
            body = await request.json()
        except ValueError:
            body = {}
        token = body.get("token") if isinstance(body, dict) else None
        service = body.get("service", "realdebrid") if isinstance(body, dict) else "realdebrid"
        if service not in debrid.SERVICES:
            raise HTTPException(422, "Esa nube no la conozco")
        if not isinstance(token, str) or not debrid.looks_like_key(token.strip()):
            raise HTTPException(422, f"Esa no parece una clave de {debrid.name(service)}")
        try:
            out = await run_in_threadpool(main_app.state.catalog.watch.set_rd_token, token.strip(), device["name"],
                                          "iphone", service)
        except ValueError as exc:
            raise HTTPException(422, str(exc)) from exc
        except ConnectionError as exc:
            raise HTTPException(503, str(exc)) from exc
        return JSONResponse(out, headers={"Cache-Control": "no-store"})

    @public.put("/api/opensubtitles")
    async def companion_opensubtitles_put(request: Request) -> JSONResponse:
        """«Pasar a la TV»: tu cuenta de OpenSubtitles del iPhone (usuario y token, nunca la contraseña)."""
        with_key(request, "rd_put", inbound=True)  # el mismo límite que cambiar una clave (5 por hora)
        try:
            body = await request.json()
        except ValueError:
            body = {}
        token = body.get("token") if isinstance(body, dict) else None
        user = body.get("username") if isinstance(body, dict) else None
        if not isinstance(token, str) or not 10 <= len(token) <= 4096 or not isinstance(user, str) or not user.strip():
            raise HTTPException(422, "Esa no parece una cuenta de OpenSubtitles")
        watch = main_app.state.catalog.watch
        watch.opensubtitles.adopt({**body, "username": user.strip()})
        return JSONResponse(watch.opensubtitles.status(), headers={"Cache-Control": "no-store"})

    @public.get("/api/realdebrid/requests")
    def companion_debrid_requests() -> dict:
        return main_app.state.catalog.watch.rd.listing()

    @public.post("/api/realdebrid/requests")
    async def companion_debrid_request_in(request: Request) -> dict:
        raw = await addons.request_entry(request)
        return await run_in_threadpool(addons.receive_request, main_app.state.catalog.watch, raw)

    remote_bucket = {"tokens": 20.0, "at": time.monotonic()}  # el pad manda ~10 por segundo al mantener
    remote_bucket_lock = threading.Lock()  # el carril del control tiene varios hilos

    def remote_allowed(cost: int = 1) -> bool:
        with remote_bucket_lock:
            now = time.monotonic()
            remote_bucket["tokens"] = min(20.0, remote_bucket["tokens"] + (now - remote_bucket["at"]) * 15)
            remote_bucket["at"] = now
            if remote_bucket["tokens"] < cost:
                return False
            remote_bucket["tokens"] -= cost
            return True

    def device_key(request: Request) -> str:
        """Quién manda la tecla, para su `seq`: la llave del aparato, o el id que manda la app (con el token de antes)."""
        keyed = device_of(request)
        if keyed:
            return keyed["device_id"]
        found = companion.device_from(request.headers)
        return f"h:{found['id']}" if found else "token"

    def ui_ready() -> bool:
        """¿Hay una interfaz escuchando los avisos del servidor? (sin ella, una tecla para la interfaz no llega)."""
        bus = getattr(main_app.state, "bus", None)
        listeners = getattr(bus, "listeners", None)
        return listeners is None or listeners() > 0

    def apply_input(body: CompanionInput, device: str, via: str, proto: str) -> dict:
        """El control remoto del iPhone: una tecla o varias en orden, como si fueran del mando (a la interfaz, al
        reproductor; con un juego al frente, solo Inicio). Con `seq`, una petición repetida no se aplica dos veces."""
        arrived = time.time()
        started = time.perf_counter()
        actions = body.actions if body.actions is not None else [body.action] if body.action else []
        if not actions:
            raise HTTPException(400, "Falta qué botón")
        if any(a not in companion.REMOTE_ACTIONS for a in actions):
            raise HTTPException(400, "Ese botón no existe")
        live = main_app.state.companion_live
        key = f"{device}#{body.session}" if body.session else device
        if not remote_allowed(len(actions)):
            input_log.record([{"from": "iphone", "action": actions[0], "n": len(actions), "seq": body.seq,
                               "refused": "429", "via": via}])
            raise HTTPException(429, "Más despacio")
        if body.seq is not None:
            seen = live.claim(key, body.seq)
            if seen is not None:  # el iPhone reintentó (no le llegó la respuesta) o llegó atrasada: ya se aplicó
                input_log.record([{"from": "iphone", "action": actions[0], "n": len(actions), "seq": body.seq,
                                   "repeated": seen.seq, "via": via}])
                # Lo mismo que la primera vez: si la tecla no llegó (otra ventana, un juego), un reintento no dice «ok».
                # C5: si la primera aún se está aplicando, tampoco (todavía puede fallar): `pending`, y el iPhone no la da
                # por llegada.
                again: dict[str, Any] = {"ok": seen.ok and not seen.pending, "target": seen.target or "ui",
                                         "applied_seq": seen.seq, "ui_rev": live.rev, "applied": 0, "repeated": True}
                if seen.pending:
                    again["pending"] = True
                    again["detail"] = PENDING_DETAIL
                elif seen.detail:
                    again["detail"] = seen.detail
                return again
        try:
            out = deliver_input(body, actions, key, via, proto, arrived, started)
        except BaseException as exc:
            # C5: la tecla falló (un 400, o algo inesperado) antes de decir cómo le fue: un reintento contesta lo mismo, no
            # «ok» (antes quedaba como aplicada bien).
            if body.seq is not None:
                detail = exc.detail if isinstance(exc, HTTPException) and isinstance(exc.detail, str) else "No llegó"
                live.applied(key, body.seq, "", False, detail)
            raise
        if body.seq is not None:
            live.applied(key, body.seq, out["target"], out["ok"], out.get("detail", ""))
        return out

    def deliver_input(body: CompanionInput, actions: list[str], key: str, via: str, proto: str, arrived: float,
                      started: float) -> dict[str, Any]:
        """Entrega las teclas ya reclamadas (`apply_input`) y arma el recibido."""
        live = main_app.state.companion_live
        catalog, shell = main_app.state.catalog, main_app.state.shell
        targets, entries, front = [], [], None
        for n, action in enumerate(actions):
            t0 = time.perf_counter()
            if front is None:
                front = companion._front(catalog, shell)  # noqa: SLF001 - una vez por lote (Inicio la cambia)
            t1 = time.perf_counter()
            try:
                target = companion.remote_input(catalog, shell, action, ui_ready=ui_ready, front=front)
            except ValueError as exc:
                raise HTTPException(400, str(exc))
            t2 = time.perf_counter()
            if action == "home":
                front = None
            targets.append(target)
            # entrada.log: cada tecla del iPhone, cuándo llegó (`arrived`, ms de la TV), a dónde fue, cuánto tardó en saber
            # qué hay al frente (`front_ms`) y en entregarla al reproductor o al bus de la interfaz (`deliver_ms`), y por
            # dónde vino. La interfaz anota cuándo le llegó a ella (from "iphone→interfaz", con su `lag`).
            entries.append({"from": "iphone", "action": action, "target": target, "seq": body.seq, "n": n, "via": via,
                            "proto": proto, "device": key[-6:], "arrived": round(arrived * 1000),
                            "front_ms": round((t1 - t0) * 1000, 1), "deliver_ms": round((t2 - t1) * 1000, 1),
                            "ms": round((t2 - started) * 1000, 1)})
        input_log.record(entries)
        ok = all(companion.remote_ok(a, t) for a, t in zip(actions, targets, strict=True))
        out: dict[str, Any] = {"ok": ok, "target": targets[-1], "applied_seq": body.seq, "ui_rev": live.rev,
                               "applied": len(actions)}
        if len(actions) > 1:
            out["targets"] = targets
        if not ok:
            missed = next(t for a, t in zip(actions, targets, strict=True) if not companion.remote_ok(a, t))
            out["detail"] = companion.REMOTE_MISSED.get(missed, "")
        return out

    @public.post("/api/companion/input")
    async def companion_input(body: CompanionInput, request: Request) -> dict:
        """El control remoto del iPhone (CC: en lote, en orden, sin repetir y diciendo la verdad). Va por su carril."""
        return await in_lane(apply_input, body, device_key(request), "funnel", proto_of(request))

    async def lan_input(raw: bytes, device_id: str, request: Request) -> tuple[int, dict]:
        """La misma tecla por la red de casa (home_lan, `POST /control/input` con el pase del aparato)."""
        import json

        from pydantic import ValidationError

        try:
            body = CompanionInput.model_validate(json.loads(raw or b"{}"))
        except (ValueError, ValidationError):
            return 400, {"detail": "Petición inválida"}
        try:
            return 200, await in_lane(apply_input, body, device_id, "lan", proto_of(request))
        except HTTPException as exc:
            return exc.status_code, {"detail": exc.detail}

    public.state.control_input = lan_input
    public.state.control_device_ok = lambda device_id: any(
        d["device_id"] == device_id for d in main_app.state.devices.listing())

    @public.post("/api/companion/text")
    @remote
    def companion_text(body: CompanionText) -> dict:
        """«Escribir» del control del iPhone: el texto al campo con foco de la tele (sin QR)."""
        if not remote_allowed():
            raise HTTPException(429, "Más despacio")
        companion.remote_text(main_app.state.catalog, body.text, body.submit, body.replace)
        return {"ok": True}

    @public.get("/api/art/{item_id:path}")
    @slow  # puede bajar el arte de internet: que no le quite hilos al control
    def companion_art(item_id: str, kind: str = "cover", w: int | None = None):
        """El arte de un juego para el iPhone (portada, fondo, logo): lo mismo que la tele, con el token del puerto público."""
        return library.art_response(main_app.state.catalog, item_id, kind, w)

    @public.get("/api/companion/games", dependencies=[Depends(save_key)])
    @slow
    def companion_games(lang: str = "") -> dict:
        """Los juegos de emulador de la tele para la pestaña «Juegos» del iPhone (IJ1-A, UX1-B): nombre, consola, cuándo y cuánto
        se jugó y qué arte tiene (se pide por /api/art). Solo con la llave del aparato, como las partidas. `lang`: el idioma
        de fichas del iPhone («es», «en»); sin él (un iPhone de antes), el de la TV."""
        catalog = main_app.state.catalog
        games = []
        for item in catalog.items():
            if item.category != "emulators":
                continue
            history = catalog.state.history(item.id)
            # NB4: los que se juegan en el iPhone (por su consola o por ser conocidos) dicen con qué app, cuánto pesan,
            # si hay archivo que bajar y, si no, por qué (fase 3: cada problema con su nombre).
            m = phone_games.match(item)
            row = {"id": item.id, "title": item.title, "system": item.system or item.subtitle,
                   "last_played": catalog.last_played(item), "playtime": history.get("playtime", 0),
                   "favorite": catalog.is_favorite(item), "hero": bool(item.hero_path), "logo": bool(item.logo_path),
                   "phone": m.phone if m else None, "size": 0, "file": False}
            # La ficha del iPhone con lo mismo que la de la TV: de qué trata, año, géneros, estudio y jugadores.
            row.update(catalog.game_facts(item, lang[:10] or None))
            if m is not None:
                listing = listed(item)
                # Partidas por consola (2 dic): qué lugar de partida usa este juego; el iPhone ya no lo adivina.
                row["partida"] = phone_games.save_slot(item, {slot.id for slot in config.saves})
                row.update({"engine": m.engine, "size": listing["size"], "file": bool(listing["files"]),
                            "launch": phone_games.launch_hint(item, m), "problem": listing["problem"] or None})
                extras = phone_games.extras_of(listing["files"])  # fase 7: la ficha del iPhone lo dice como la TV
                if extras["update"] or extras["dlc"]:
                    row.update(extras)
                nube = cloud()
                carried = nube.status(item.id)  # fase 8: «Llevar conmigo» y cómo va la subida a OneDrive
                if carried["carry"]:
                    row["cloud"] = carried
                row["cloud_ok"] = bool(getattr(nube.client, "can_write", False))  # la TV puede guardar copias
            games.append(row)
        return {"games": games}

    # NB4: las versiones para iPhone ya preparadas viven junto a config.yaml (como las partidas), y la huella de cada
    # archivo (sha256, una vez) también.
    from ..config import default_config_path
    config_dir = (config.source or default_config_path()).parent
    prepared_dir = config_dir / phone_games.PREPARED_DIR
    prints = phone_games.fingerprints(config_dir)
    listings: dict[str, tuple[float, dict]] = {}

    def cloud():
        from .. import game_cloud
        return game_cloud.for_catalog(config_dir, main_app.state.catalog)

    def game_listing(item, fresh: bool = False) -> dict:
        """Los archivos de un juego y su problema si lo hay. Recorrer la carpeta de un juego de PS3 cuesta: un minuto."""
        now = time.monotonic()
        hit = listings.get(item.id)
        if fresh or hit is None or now - hit[0] > 60:
            problem, files = "", []
            try:
                files = phone_games.game_files(item, prepared_dir)
            except phone_games.TooManyFiles:
                problem = "demasiados"
            m = phone_games.match(item)
            if not files and not problem and m is not None:
                problem = "mac" if m.phone in phone_games.FROM_MAC else "preparar"
            hit = listings[item.id] = (now, {"files": files, "problem": problem, "size": sum(f.size for f in files)})
        return hit[1]

    refreshing: set[str] = set()
    refresh_lock = threading.Lock()

    def listed(item) -> dict:
        """Para la lista del iPhone: lo último que se supo de los archivos, al momento, y se pone al día por detrás. La lista
        no espera a recorrer carpetas (con un juego de PS3 tardaba minutos y la ficha del iPhone se veía sin nada). Bajar
        sigue preguntando en fresco (`game_listing(fresh=True)`)."""
        hit = listings.get(item.id)
        if hit is None:
            return game_listing(item)
        if time.monotonic() - hit[0] > 60:
            with refresh_lock:
                if item.id in refreshing:
                    return hit[1]
                refreshing.add(item.id)

            def refresh() -> None:
                try:
                    game_listing(item, fresh=True)
                finally:
                    with refresh_lock:
                        refreshing.discard(item.id)
            threading.Thread(target=refresh, daemon=True, name="orbital-listado").start()
        return hit[1]

    def phone_item(game_id: str):
        item = next((i for i in main_app.state.catalog.items() if i.id == game_id and i.category == "emulators"), None)
        if item is None or phone_games.match(item) is None:  # solo lo que se juega en el iPhone, no la biblioteca
            raise HTTPException(404, "Ese juego no se juega en el iPhone")
        return item

    problems = {"demasiados": f"Este juego tiene más de {phone_games.MAX_FILES} archivos: la TV no lo manda a medias",
                "mac": "Este juego va dentro de su app: se instala desde la Mac",
                "preparar": "Este juego no tiene un archivo que el iPhone pueda bajar"}

    @public.get("/api/companion/games/files", dependencies=[Depends(save_key)])
    def companion_game_files(id: str, packs: bool = False) -> JSONResponse:
        """NB4: lo que hay que bajar de un juego (rutas relativas, tamaños, sha256) y su huella para saber si cambió.
        Mientras la TV calcula la huella de un juego grande contesta 202 con cuánto lleva (el iPhone espera y vuelve).
        `packs=1` (fase 4): los archivos chicos de un juego con muchos viajan juntos en paquetes (`packs`); cada archivo
        sigue en `files` con su sha256, para que el iPhone revise lo que saca de cada paquete."""
        item = phone_item(id[:200])
        listing = game_listing(item, fresh=True)
        files = listing["files"]
        if not files:
            code = listing["problem"] or "preparar"
            return JSONResponse({"detail": problems[code], "code": code}, status_code=409 if code == "demasiados" else 404)
        ready, total = prints.ensure(files)
        if prints.unreadable(files):
            return JSONResponse({"detail": "La TV no pudo leer un archivo de este juego", "code": "ilegible"}, status_code=409)
        version = phone_games.game_version(prints, files, packs)
        if version is None:
            return JSONResponse({"code": "huella", "detail": "La TV está preparando el juego", "done": ready,
                                 "total": total}, status_code=202, headers={"Retry-After": "5", "Cache-Control": "no-store"})
        game_packs = phone_games.packs(files) if packs else []
        units = phone_games.units(files, prints) if packs else []
        # Fase 8: si ya está completo en tu OneDrive en esta versión, cada archivo (o paquete) trae su id ahí (para bajarlo
        # fuera de casa). La copia en OneDrive siempre va con paquetes: un iPhone que no los pide la baja de la TV.
        stored = cloud().items_of(item.id, version) if packs or not phone_games.packs(files) else {}
        sent = [u.path for u in units] if packs else [f.path for f in files]
        in_cloud = bool(stored) and all(path in stored for path in sent)
        packed = {m.path for p in game_packs for m in p.members}
        body: dict = {"id": item.id, "phone": phone_games.phone_id(item.title), "size": total, "version": version,
                      "cloud": in_cloud,
                      "files": [{"path": f.path, "size": f.size, "mtime": f.mtime // 1_000_000_000,
                                 "sha256": prints.sha(f),
                                 **({"onedrive": stored[f.path]} if in_cloud and f.path not in packed else {})}
                                for f in files]}
        if packs:
            body["packs"] = [{"path": p.path, "size": p.size, "sha256": phone_games.pack_digest(p, prints),
                              "files": [m.path for m in p.members],
                              **({"onedrive": stored[p.path]} if in_cloud else {})} for p in game_packs]
        return JSONResponse(body, headers={"Cache-Control": "no-store"})

    # NS-1 (MC-A): los juegos de Switch que la Mac convierte en su propia app. El iPhone pide, la Mac dice cómo va.
    from .. import game_alerts, switch_prep
    prep = switch_prep.queue_for(config_dir)
    alerts = game_alerts.GameAlerts(config_dir)

    @public.post("/api/companion/alerts", dependencies=[Depends(save_key)])
    def companion_alerts(body: dict, request: Request) -> dict:
        """NT-A: el buzón de avisos del iPhone (cuando diste permiso). Con él y la llave de Apple, la TV avisa «Ya está en tu
        iPhone» de un juego que tu Mac preparó, con Orbital cerrada. `ready`: si la TV tiene la llave."""
        if is_mac(request):
            raise HTTPException(403, "La Mac no recibe avisos")
        token, language, sandbox = body.get("token"), body.get("language"), body.get("sandbox")
        if not isinstance(token, str) or not isinstance(language, str) or not isinstance(sandbox, bool):
            raise HTTPException(422, "Falta el buzón")
        try:
            alerts.register(token.lower(), language, sandbox)
        except ValueError as error:
            raise HTTPException(422, str(error)) from None
        except OSError:
            log.warning("No pude guardar el buzón de avisos", exc_info=True)
            raise HTTPException(503, "La TV no pudo guardar el buzón de avisos. Revisa que tenga espacio en el disco.") from None
        return {"ready": alerts.ready()}

    def is_mac(request: Request) -> bool:
        return (device_of(request) or {}).get("platform") == "mac"

    @public.get("/api/companion/games/prepare", dependencies=[Depends(save_key)])
    def companion_prepare_list() -> JSONResponse:
        # `now`: la hora de la TV (segundos), para que el iPhone mida «Tu Mac no contesta» con el reloj de la TV y no con el
        # suyo (`changed` es de la TV).
        return JSONResponse({"games": prep.all(), "now": time.time()}, headers={"Cache-Control": "no-store"})

    @public.post("/api/companion/games/prepare", dependencies=[Depends(save_key)])
    def companion_prepare(body: dict, request: Request) -> dict:
        if is_mac(request):
            raise HTTPException(403, "La Mac no pide juegos: los prepara")
        game_id = body.get("id")
        if not isinstance(game_id, str):
            raise HTTPException(422, "Falta qué juego")
        item = phone_item(game_id[:200])
        m = phone_games.match(item)
        if m is None or m.console != "switch":
            raise HTTPException(409, "Solo los juegos de Switch se preparan en la Mac")
        phone = phone_games.phone_id(item.title)
        partida = phone_games.save_slot(item, {slot.id for slot in config.saves})
        return prep.ask(item.id, item.title, phone, partida=partida)

    @public.post("/api/companion/games/prepare/cancel", dependencies=[Depends(save_key)])
    def companion_prepare_cancel(body: dict, request: Request) -> dict:
        """El iPhone ya no lo quiere: sale de la lista. La Mac lo nota en su siguiente aviso (404) y deja de armarlo."""
        if is_mac(request):
            raise HTTPException(403, "La Mac no cancela pedidos")
        game_id = body.get("id")
        if not isinstance(game_id, str):
            raise HTTPException(422, "Falta qué juego")
        return {"canceled": prep.forget(game_id[:200])}

    @public.post("/api/companion/games/prepare/state", dependencies=[Depends(save_key)])
    def companion_prepare_state(body: dict, request: Request) -> dict:
        if not is_mac(request):
            raise HTTPException(403, "Solo la Mac dice cómo va la preparación")
        game_id, state, progress = body.get("id"), body.get("state"), body.get("progress")
        motivo, asked = body.get("motivo"), body.get("asked")
        if not isinstance(game_id, str) or state not in switch_prep.STATES or (
                progress is not None and not isinstance(progress, int | float)) or (
                motivo is not None and not isinstance(motivo, str)) or (
                asked is not None and (not isinstance(asked, int | float) or isinstance(asked, bool))):
            raise HTTPException(422, "Falta qué juego o en qué va")
        game_id = game_id[:200]
        # Antes, ¿ya estaba terminado? Uno que venció por silencio («Tu Mac no contestó») no cuenta: si la Mac vuelve y
        # termina, sí avisa.
        before = next(((g.get("state"), g.get("motivo")) for g in prep.all() if g.get("id") == game_id), (None, None))
        was_final = before[0] in switch_prep.FINAL and before[1] != switch_prep.SILENT
        try:
            entry = prep.report(game_id, state, progress, body.get("detail"), motivo, asked)
        except switch_prep.Stale:
            # Lo cancelaron y lo volvieron a pedir: este aviso es del trabajo viejo y no toca el pedido nuevo. La Mac lo
            # deja (como con 404).
            raise HTTPException(409, "Ese pedido ya es otro: lo volvieron a pedir") from None
        if entry is None:
            raise HTTPException(404, "Ese juego no está en la lista")
        if entry.get("state") == state and state in switch_prep.FINAL and not was_final:  # NT-A: uno por juego, al terminar
            alerts.game_finished_later(entry)
        return entry

    @public.post("/api/companion/games/carry", dependencies=[Depends(save_key)])
    def companion_game_carry(body: dict) -> dict:
        """Fase 8, «Llevar conmigo»: la TV sube el juego a tu OneDrive (o lo quita de ahí). La copia de la TV no se toca."""
        game_id, carry = body.get("id"), body.get("carry")
        if not isinstance(game_id, str) or not isinstance(carry, bool):
            raise HTTPException(422, "Falta qué juego")
        item = phone_item(game_id[:200])
        if carry and not game_listing(item, fresh=True)["files"]:
            raise HTTPException(409, "Este juego no se puede bajar al iPhone")
        return cloud().carry(item, carry)

    @public.get("/api/companion/games/cloud-url", dependencies=[Depends(save_key)])
    def companion_game_cloud_url(id: str, path: str) -> dict:
        """Fase 8: un enlace temporal de Microsoft (~1 h) para bajar ese archivo de tu OneDrive. Solo de un juego ya subido
        en su versión de hoy; el iPhone pide otro cuando caduca."""
        from .. import game_cloud
        item = phone_item(id[:200])
        files = game_listing(item)["files"]
        version = phone_games.game_version(prints, files, True) if files else None  # la copia en OneDrive va con paquetes
        stored = cloud().items_of(item.id, version) if version else {}
        if path not in stored:
            raise HTTPException(404, "Ese archivo no está en tu OneDrive")
        try:
            return {"url": cloud().download_url(stored[path])}
        except game_cloud.CloudProblem as exc:
            raise HTTPException(409 if exc.code != "red" else 502, {"code": exc.code, "detail": str(exc)}) from exc

    @public.get("/api/companion/games/file", dependencies=[Depends(save_key)])
    def companion_game_file(request: Request, id: str, path: str, packs: bool = False) -> Response:
        """NB4: un archivo del juego, por partes (Range) para seguir donde se cortó. Sin comprimir: los bytes tal cual.
        `X-Game-Version` es la huella del juego: si no es la que el iPhone pidió, el juego cambió en la TV a media bajada.
        Con `packs=1`, `path` también puede ser un paquete (`orbital-paquetes/001.tar`), armado al vuelo."""
        return game_file(request, id, path, packs)

    def game_file(request: Request, id: str, path: str, packs: bool, expected: str | None = None) -> Response:
        """Lo comparten el puerto público y el de la red de casa (LN1-A). `expected`: la versión que dice el pase de la red
        de casa; si el juego cambió desde entonces, 503 como cuando la TV ya no tiene la huella (el iPhone dice «cambió»)."""
        item = phone_item(id[:200])
        files = game_listing(item)["files"]
        found = phone_games.find(files, path)
        pack = phone_games.find_pack(phone_games.packs(files), path) if packs else None
        stale = False
        for f in ([found] if found is not None else list(pack.members) if pack is not None else []):
            # La lista se guarda un minuto: si el archivo cambió en ese rato, la huella vieja no debe salir con bytes nuevos.
            try:
                st = f.source.stat()
                stale = stale or st.st_size != f.size or st.st_mtime_ns != f.mtime
            except OSError:
                stale = True
        if (found is None and pack is None) or stale:
            files = game_listing(item, fresh=True)["files"]
            found = phone_games.find(files, path)
            pack = phone_games.find_pack(phone_games.packs(files), path) if packs else None
        if found is None and pack is None:
            raise HTTPException(404, "Ese archivo no es de este juego")
        version = phone_games.game_version(prints, files, packs)
        if version is None or (expected is not None and version != expected):
            raise HTTPException(503, "La TV está preparando el juego", headers={"Retry-After": "5"})
        if pack is not None:
            return pack_response(request, pack, version)
        assert found is not None
        response = FileResponse(found.source, media_type="application/octet-stream",
                                headers={"Content-Encoding": "identity", "Cache-Control": "no-store",
                                         "X-Game-Version": version, "X-Game-File-Size": str(found.size)})
        response.chunk_size = GAME_FILE_CHUNK  # de 64 KB (lo de Starlette) a 4 MB, como los paquetes: un juego de GB va al ritmo de la red
        return response

    public.state.game_file = game_file

    # LN1-A: los pases de la red de casa y su puerto (lo pone `serve` si el servidor de la red de casa arrancó).
    public.state.lan_passes = home_lan.Passes()
    public.state.lan_port = None

    @public.get("/api/companion/games/lan", dependencies=[Depends(save_key)])
    def companion_game_lan(id: str) -> JSONResponse:
        """LN1-A: cómo bajar este juego por la red de casa. La dirección de la TV en la red de casa, el saludo para saber
        que es esta TV y un pase por cada archivo o paquete (sirve solo para ese archivo de esta versión, un día). 404 si la
        TV no sirve en la red de casa: el iPhone baja por Funnel."""
        address = home_lan.private_ipv4() if public.state.lan_port else None  # cada vez: el router puede cambiarla
        base = f"http://{address}:{public.state.lan_port}" if address else None
        if not base:
            return JSONResponse({"detail": "La TV no comparte juegos en la red de casa", "code": "sin red de casa"},
                                status_code=404)
        item = phone_item(id[:200])
        files = game_listing(item)["files"]
        if files:
            prints.ensure(files)
        version = phone_games.game_version(prints, files, True) if files else None
        if version is None:
            return JSONResponse({"detail": "La TV está preparando el juego", "code": "huella"}, status_code=409)
        passes: home_lan.Passes = public.state.lan_passes
        paths = [u.path for u in phone_games.units(files, prints)]  # lo que el iPhone pide: paquetes y sueltos
        return JSONResponse({"base": base, "orbital": passes.orbital, "version": version,
                             "expires": int(time.time()) + home_lan.PASS_TTL - 60,
                             "passes": {p: passes.issue(item.id, p, version) for p in dict.fromkeys(paths)}},
                            headers={"Cache-Control": "no-store"})

    def pack_response(request: Request, pack: phone_games.Pack, version: str) -> Response:
        """Un paquete por partes, como un archivo: `Range` de un pedazo, y `ETag` para que iOS pueda seguir donde iba."""
        digest = phone_games.pack_digest(pack, prints)
        if digest is None:
            raise HTTPException(503, "La TV está preparando el juego", headers={"Retry-After": "5"})
        etag = f'"{digest[:32]}"'
        headers = {"Content-Encoding": "identity", "Cache-Control": "no-store", "Accept-Ranges": "bytes", "ETag": etag,
                   "X-Game-Version": version, "X-Game-File-Size": str(pack.size)}
        span = byte_range(request.headers.get("range"), pack.size)
        if_range = request.headers.get("if-range")
        if span is not None and if_range and if_range.strip() != etag:  # solo la ETag: una fecha no dice si cambió
            span = None  # pidió seguir otro paquete: va entero
        if span == "fuera":
            return Response(status_code=416, headers={**headers, "Content-Range": f"bytes */{pack.size}"})
        start, end = span if isinstance(span, tuple) else (0, pack.size)
        if isinstance(span, tuple):
            headers["Content-Range"] = f"bytes {start}-{end - 1}/{pack.size}"
        headers["Content-Length"] = str(end - start)
        return StreamingResponse(phone_games.read_pack(pack, start, end), status_code=206 if isinstance(span, tuple) else 200,
                                 media_type="application/octet-stream", headers=headers)

    @public.get("/api/companion/console")
    def companion_console() -> dict:
        """Cómo está la consola mientras juegas (el iPhone lo pide cada ~30 s): batería, energía, wifi, mandos, memoria."""
        return companion.console_state(main_app.state.catalog)

    @public.post("/api/companion/console")
    def companion_console_set(body: CompanionConsole) -> dict:
        """Del iPhone: modo de energía o cerrar un programa (nunca el juego ni Orbital)."""
        try:
            return companion.console_action(main_app.state.catalog, body.power_mode, body.close_app)
        except LookupError as exc:
            raise HTTPException(404, str(exc))
        except (ValueError, PermissionError) as exc:
            raise HTTPException(409, str(exc))

    @public.post("/api/companion/game")  # carril de siempre (C9): cerrar espera al juego hasta 5 s, no ocupa el del control
    def companion_game(body: CompanionGame) -> dict:
        """Volver al juego, ir al Inicio o cerrarlo desde el iPhone."""
        try:
            return {"game": companion.game_action(main_app.state.catalog, main_app.state.shell, body.action)}
        except companion.NothingPlaying as exc:
            raise HTTPException(409, str(exc))
        except ValueError as exc:
            raise HTTPException(400, str(exc))

    @public.post("/api/companion/player")
    @remote
    def companion_player(body: CompanionPlayerAction) -> dict:
        """Un botón de la tarjeta «Viendo en la TV»: pausa, adelantar, siguiente episodio o canal…"""
        try:
            now = companion.control_player(main_app.state.catalog, body.action, body.delta, body.level, body.track)
        except companion.NothingPlaying as exc:
            raise HTTPException(409, str(exc))
        except ValueError as exc:
            raise HTTPException(409, str(exc))
        return {"playing": now}

    @public.get("/api/companion/subtitles")
    def companion_subtitles() -> dict:
        """Buscar más subtítulos: los del video y los de internet para lo que se ve (buscar no gasta cuota)."""
        try:
            return companion.subtitle_choices(main_app.state.catalog)
        except companion.NothingPlaying as exc:
            raise HTTPException(409, str(exc))
        except ValueError as exc:
            raise HTTPException(409, str(exc))

    @public.post("/api/companion/subtitles")
    def companion_subtitles_do(body: CompanionSubtitles) -> dict:
        """Poner uno (ahí se baja), «Este no quedó», «Ajustar tiempo» o buscar otra vez."""
        try:
            return companion.subtitle_action(main_app.state.catalog, body.action, body.id, body.delta)
        except companion.NothingPlaying as exc:
            raise HTTPException(409, str(exc))
        except ValueError as exc:
            raise HTTPException(409, str(exc))

    # El iPhone llega por el túnel (a veces con datos móviles): Para ti y las listas viajan comprimidas (~5 veces menos).
    # Las conexiones en vivo (SSE) quedan fuera solas; la tele no lo necesita (todo es local).
    public.add_middleware(GZipMiddleware, minimum_size=1024)
    return public


def _volume() -> dict | None:
    from .. import quick

    try:
        return quick.volume()
    except OSError:
        return None


def _is_game_list(list_id: str) -> bool:
    return list_id == "mygames" or list_id.startswith("rawg:")


def _foryou_public_routes(public: FastAPI, main_app: FastAPI) -> None:
    """«Para ti» para el iPhone por el túnel: la misma curaduría de la consola (misma caché), sin juegos
    (el iPhone solo enseña películas y series)."""

    def foryou_of() -> Any:
        return main_app.state.catalog.foryou

    @public.get("/api/foryou")
    @slow  # como en la tele (api/foryou.py): las listas esperan a TMDB y Trakt; el control del iPhone no espera detrás
    def overview() -> dict:
        data = foryou_of().overview()
        # Ni juegos ni lo que solo arma la TV (premios, estudios, años…): el iPhone calcula los suyos.
        data["lists"] = [row for row in data["lists"] if not _is_game_list(row["id"]) and not row["id"].startswith(TV_ONLY_PREFIXES)]
        data["mosaic"] = [item for item in data["mosaic"] if item.get("kind") != "game"]
        return data

    @public.get("/api/foryou/moment")
    @slow
    def moment() -> dict:
        """ME-A y MO-A dinámico: el momento del turno que eligió la TV, para el Explorar del iPhone (Fernando, 7 dic 2026, 2A)."""
        try:
            return {"moment": entries.moment(foryou_of())}
        except SERVICE_ERRORS:
            raise HTTPException(502, "No pude armar el momento. Inténtalo de nuevo.")

    @public.get("/api/foryou/list")
    @slow
    def items(id: str, kind: str | None = None) -> dict:
        list_id = id[:120]
        if _is_game_list(list_id) or list_id.startswith(TV_ONLY_PREFIXES):
            raise HTTPException(404, "Esa lista ya no existe.")
        try:
            return foryou_of().list_payload(list_id, kind)
        except KeyError:
            raise HTTPException(404, "Esa lista ya no existe.")
        except trakt.TraktAuthError as exc:
            raise HTTPException(409, str(exc))
        except SERVICE_ERRORS:
            raise HTTPException(502, "No pude cargar esta lista. Revisa tu conexión e inténtalo de nuevo.")

    @public.get("/api/foryou/details")
    @slow
    def details(key: str, kind: str | None = None) -> dict:
        value = key[:320]
        if value.startswith(("rawg:", "game:")):
            raise HTTPException(404, "No encontré esa sugerencia.")
        try:
            return foryou_of().details(value, kind)
        except KeyError:
            raise HTTPException(404, "No encontré esa sugerencia.")
        except SERVICE_ERRORS:
            return {"overview": ""}  # sin sinopsis no pasa nada

    @public.post("/api/foryou/dismiss")
    def dismiss(body: foryou.DismissRequest) -> dict:
        try:
            foryou_of().dismiss(body.key)
        except ValueError as exc:
            raise HTTPException(422, str(exc))
        return {"ok": True}

    @public.get("/api/foryou/platforms")
    def platforms() -> dict:
        """FR-5 A: tus plataformas, las mismas de la TV (Ajustes › Cuentas › Tus plataformas)."""
        return foryou_of().platforms_payload()

    @public.put("/api/foryou/platforms")
    def set_platforms(body: foryou.PlatformsRequest) -> dict:
        try:
            return foryou_of().set_my_platforms(body.platforms)
        except ValueError as exc:
            raise HTTPException(422, str(exc))

    @public.post("/api/foryou/impressions")
    def impressions_lots(body: foryou.ImpressionsNote) -> dict:
        """FR-1 B por el túnel: el iPhone entrega en lote lo que mostró sin conexión. Solo `lots` (lo suelto de la pantalla
        de la TV no viaja por aquí); mezclarlo es idempotente y la respuesta dice qué entró (`merged`) y qué ya estaba
        (`known`), igual que la API local."""
        impressions = foryou_of().impressions
        merged, known = [], []
        for lot in body.lots[:100]:
            shown = {k: v[:200] for k, v in list(lot.shown.items())[:8]}
            opens = {k: v[:40] for k, v in list(lot.opens.items())[:8]}
            (merged if impressions.merge(lot.id[:80], lot.at, shown, opens, lot.opened[:20]) else known).append(lot.id[:80])
        return {"merged": merged, "known": known}


def byte_range(header: str | None, size: int) -> tuple[int, int] | str | None:
    """`Range: bytes=a-b` (un solo pedazo) → (inicio, fin sin incluir). None: entero; «fuera»: no cabe (416)."""
    if not header or not header.strip().lower().startswith("bytes=") or "," in header:
        return None
    first, _, last = header.split("=", 1)[1].strip().partition("-")
    try:
        if not first:  # los últimos N bytes
            n = int(last)
            return (max(0, size - n), size) if n > 0 else "fuera"
        start = int(first)
        end = min(int(last) + 1, size) if last else size
    except ValueError:
        return None
    if start >= size or end <= start:
        return "fuera"
    return start, end
