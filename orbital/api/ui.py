"""La interfaz: qué puede hacer, ajustes, wifi y mandos, y abrir/recargar/cerrar su ventana."""

from __future__ import annotations

import asyncio
import json
import threading

from fastapi import APIRouter, HTTPException
from fastapi.concurrency import run_in_threadpool

from .. import __version__, companion, input_log, system
from ..companion_live import Live
from .deps import Deps

# Ajustes que se pueden cambiar desde la interfaz (y sus valores válidos).
SETTINGS = {
    "audio": {"en", "es", "es-419", "es-ES"},
    "subtitles": {"en", "es", "forced", ""},
    "quality": {"4K", "1080p", "720p"},
    "sub_scale": {.85, 1.0, 1.25, 1.5},
    "text_size": {"normal", "large", "xlarge"},
    "safe_area": {0, 2, 4, 6},
    "reduce_motion": {True, False},
    "display_mode": {"auto", "tv", "handheld"},  # MT-B: con la tele por HDMI, pantalla de tele; sin ella, en la mano
    "sounds": {True, False},
    "voice_tips": {True, False},
    "game_idle_minutes": {0, 30, 60, 120},
    "video_idle_minutes": {0, 15, 30, 60},
    "video_home": {"pip", "pause"},  # Home durante un video: en pequeño en una esquina, o pausa
    "rd_auto_request": {True, False},  # el siguiente episodio que Real-Debrid no tiene se le pide solo (RD-6)
    "internet_subtitles": {True, False},  # OpenSubtitles viene con Orbital, ya no es complemento (Fernando, 3 nov 2026)
    "title_language": {"es", "en"},  # ID-A: títulos y sinopsis en español o en inglés (aparte de la app, como el iPhone)
    "scare_marks": {True, False},  # PA7-B: los sustos de la película marcados en la barra del reproductor (Where's The Jump)
    "close_previous": {True, False},  # la frase de Alexa debajo de los botones del héroe
    "game_mode": {"heavy", "off"},  # modo juego: cerrar la ventana de Orbital mientras juegas Switch, Wii U…
    "game_resolution": {"lower", "native"},
    "eden_build": {"standard", "rog-ally"},  # qué versión de Eden baja el actualizador (emulator_updates.VARIANTS)  # los juegos a ~1080p (las películas siguen a 4K), o a la de la pantalla
    "welcomed": {True, False},
    # F3: los avisos de la primera vez (como el iPhone): cada uno sale una vez; «Saltar avisos» los apaga todos.
    "coach_title_play": {True, False}, "coach_advanced_search": {True, False}, "coach_explore": {True, False},
    "coach_off": {True, False},
    "learn_debrid_flow": {True, False},  # RX3-A: ya viste «Así funciona» (la primera vez que sale «↓ Por pedir»)
    "emulator_updates": {"avisar", "auto", "nunca"},
    "screensaver_minutes": {0, 5, 10, 20, 30},  # protector de pantalla: el mosaico de Para ti tras ese rato sin tocar nada  # versiones nuevas de los emuladores (emulator_updates.py)  # ya vio "Tu consola" (la pantalla de primer uso)
}
BIRTH_YEARS = (1940, 2015)  # los mismos que el iPhone (SettingsView, Tu perfil)
# BR-C, AR-1, AR-2 (15 dic 2026): los atajos que ya aprendiste (web/js/core/learn.js · LEARNABLE): { id: { count, last } }.
LEARN_KEYS = ("section", "back", "rows", "search")
VIEWS = ("buscar", "serie", "seccion", "fuentes")


def valid_setting(key, value) -> bool:
    """¿Ese valor sirve para ese ajuste? Mismo tipo que los permitidos (bool no pasa por número)."""
    if key == "rd_expiry_notice":  # VE1-A: el último aviso de vencimiento que ya salió, «<vence>:<14|3|0>»
        import re
        return isinstance(value, str) and re.fullmatch(r"\d{1,12}:(14|3|0)", value) is not None
    if key == "cloud_row_hidden":  # «Ocultar esta fila» (Fernando, 4 nov): cuándo la ocultaste (segundos), o 0 si se ve
        return isinstance(value, int) and not isinstance(value, bool) and 0 <= value < 10 ** 11
    if key == "birth_year":  # ME-A: «Año en que naciste» (como Tu perfil del iPhone), None = «Sin decir»
        return value is None or (isinstance(value, int) and not isinstance(value, bool) and BIRTH_YEARS[0] <= value <= BIRTH_YEARS[1])
    if key == "learn_keys":  # BR-C/AR: cuántas veces usaste cada atajo y cuándo fue la última (segundos)
        return isinstance(value, dict) and all(
            k in LEARN_KEYS and isinstance(v, dict) and set(v) == {"count", "last"}
            and all(isinstance(v[f], int) and not isinstance(v[f], bool) for f in ("count", "last"))
            and 0 <= v["count"] <= 1000 and 0 <= v["last"] < 10 ** 11
            for k, v in value.items())
    if key == "languages":  # N4-A: tu orden de idiomas (una lista)
        from ..library.streams import valid_languages
        return valid_languages(value)
    allowed = SETTINGS.get(key) if isinstance(key, str) else None
    if allowed is None or isinstance(value, (list, dict)):
        return False
    return any(type(value) is type(option) and value == option for option in allowed) or (
        isinstance(value, int) and not isinstance(value, bool) and any(type(o) is float and value == o for o in allowed))


def connected_players() -> list[dict] | None:
    """Los jugadores para la barra (número y batería). None si nadie lee los mandos (fuera de Windows): la barra no enseña
    focos, en vez de decir «ningún control»."""
    from .. import gamepad
    from ..players import players

    watcher = players.watcher or gamepad._watcher  # noqa: SLF001 - el único que sondea los mandos
    if watcher is None:
        return None
    # Al momento, no de un caché: `watcher.devices` lo pone al día el hilo de los mandos (30 veces por segundo con uno
    # conectado; un lugar vacío, una vez por segundo) y la pila se le pregunta a XInput en cada llamada. Lo que XInput no
    # sabe, se dice (CC, 13 dic 2026: «dice que están conectados y no»):
    # - `heard`: ese control ya mandó algo desde que se conectó. Un receptor USB (GameSir) con su control apagado sigue
    #   «conectado» en XInput, pero nunca manda nada; un control prendido manda en cuanto lo tocas.
    # - `battery`: lo que dice XInput. «wired» es «con cable» para XInput, y también lo dice un receptor que no cuenta la pila
    #   de su control; None: no se sabe.
    # - `source`: "xinput" o "windows" (los que XInput no ve, por Raw Input: PlayStation, Switch Pro; Windows dice que
    #   están, no si están prendidos ni su pila).
    heard = dict(getattr(watcher, "heard", {}) or {})
    found = [{"player": p["player"], "battery": p["battery"], "kind": p.get("kind", "other"), "source": "xinput",
              "heard": p.get("slot") in heard} for p in players.snapshot()]
    # Los que XInput no ve (Fernando, 27 nov 2026): PlayStation, Switch Pro. Windows los ve por Raw Input (gamepad.py); no dicen su batería (su foco
    # va prendido sin color de pila). Se suman después de los de XInput. La central de la Legion Go no cuenta (gamepad.GHOST_HUBS).
    extra = gamepad.counted_others(watcher.others()) if hasattr(watcher, "others") else []
    return found + [{"player": len(found) + i, "battery": None, "kind": "other", "source": "windows", "heard": None}
                    for i in range(1, len(extra) + 1)]


def router(d: Deps) -> APIRouter:
    r = APIRouter()
    catalog, shell, kiosk = d.catalog, d.shell, d.kiosk

    @r.get("/api/health")
    def health() -> dict:
        return {"ok": True, "version": __version__}

    @r.get("/api/system")
    async def system_info() -> dict:
        return {"wifi": await run_in_threadpool(system.wifi), "online": await run_in_threadpool(system.online),
                "alexa_last": d.alexa_last,
                # IN2-A (Fernando, 26 nov 2026): los focos junto a la hora, uno por jugador y con su batería.
                "players": await run_in_threadpool(connected_players)}

    @r.get("/api/controllers")
    async def controllers() -> dict:
        from ..gamepad import connected_controllers
        return {"controllers": await run_in_threadpool(connected_controllers)}

    @r.get("/api/ui")
    def ui_info() -> dict:
        # `sources`: hay complementos que dan versiones (tu lista de Orbital): decide si la ficha busca versiones.
        # `player`: «orbital» si se puede ver aquí (complementos y reproductor); «none» si no.
        return {"can_exit": kiosk is not None, "sources": catalog.watch.has_addons,
                "player": "orbital" if catalog.native_player else "none",
                # Alexa configurada (token fijo): la interfaz enseña frases que puedes decirle.
                "alexa": d.alexa_ready}

    @r.get("/api/voice/commands")
    def voice_commands() -> dict:
        """«Lo que puedes decir»: la misma guía que el iPhone (alexa/commands.json; una prueba comprueba que cada frase llega a
        un comando de verdad)."""
        from ..alexa_setup import SKILL_SOURCE

        try:
            return json.loads((SKILL_SOURCE / "commands.json").read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return {"how": [], "groups": []}

    @r.get("/api/voice/status")
    async def voice_status() -> dict:
        """Ajustes › Voz › «Qué ha oído la consola»: por dónde llegó la última orden (Alexa, el iPhone y Siri, aquí) y las
        últimas con lo que se dijo, lo que se entendió y si salió bien. Cuando «la voz no funciona», esto dice si la falla
        está antes de Orbital (no llega nada) o en la consola (llega y no se entiende o no se puede hacer)."""
        from .. import voice_log
        from ..alexa_setup import tailscale_url

        entries = await run_in_threadpool(voice_log.read, None, 60)
        seen = voice_log.last_seen(entries)
        seen.update({k: v for k, v in (d.extra.get("voice_seen") or {}).items() if v})
        recent = [{k: e.get(k) for k in ("at", "source", "text", "intent", "understood", "ok", "speech")} for e in entries[-12:]]
        tunnel = await run_in_threadpool(tailscale_url) if d.alexa_ready else None
        return {"sources": {"alexa": seen.get("alexa"), "iphone": seen.get("iphone"), "local": seen.get("local")},
                "alexa": d.alexa_ready, "tunnel": tunnel, "phone_live": d.extra.get("phone_seen"), "recent": recent[::-1]}

    @r.get("/api/settings")
    def get_settings() -> dict:
        prefs = catalog.stream_prefs
        return {"audio": prefs.audio, "quality": prefs.quality, "subtitles": catalog.subtitles_lang,
                "sub_scale": float(catalog.watch.setting("sub_scale", 1.0) or 1.0), "text_size": "normal", "safe_area": 4,
                "reduce_motion": False, "display_mode": "auto", "sounds": True, "voice_tips": True,
                "game_idle_minutes": d.config.sessions.game_idle_minutes,
                "video_idle_minutes": d.config.sessions.video_idle_minutes,
                "close_previous": d.config.sessions.close_previous, "screensaver_minutes": 10, "video_home": "pip", "rd_auto_request": True, "internet_subtitles": True, "scare_marks": True, "game_mode": "heavy",
                "game_resolution": "lower", "title_language": catalog.watch.title_language(),
                **catalog.state.settings(),
                "languages": catalog.watch.languages,  # N4-A: Ajustes › Tus idiomas
                "alexa": d.alexa_ready, "alexa_last": d.alexa_last,
                # Ajustes › Tele y voz: si la tele (Roku) se prende con Orbital y a qué entrada cambia («Probar» solo si está).
                "tv": {"configured": bool(d.config.tv.host), "input": d.config.tv.input},
                # «Para ti»: Ajustes › Cuentas enseña Trakt, TMDB y RAWG (y si su clave ya está).
                "trakt": catalog.foryou.status()["trakt"], "para_ti": catalog.foryou.status(),
                "onedrive": catalog.onedrive.status(),  # tus videos de OneDrive (Ajustes › Cuentas)
                "opensubtitles": catalog.watch.opensubtitles.status(),  # Ajustes › Cuentas › OpenSubtitles (sin el token)
                "addons": catalog.watch.addon_status(),  # Ajustes › Complementos: tu lista y si cada uno contesta
                "realdebrid": catalog.watch.debrid_summary(),  # Ajustes › Cuentas › Real-Debrid y «Tus pedidos» (corte S2)
                # La última vez que la app del iPhone habló con Orbital, al segundo (en memoria; companion_seen va a disco
                # cada 10 min): «✓ Conectado» solo si es de hace un momento.
                "companion_live": d.extra.get("phone_seen"),
                # Cada iPhone o iPad por separado (la app manda quién es): Cuentas los enseña uno por uno.
                "companion_devices": companion.devices(catalog.state, d.extra.get("phones") or {}),
                # Los emparejados con su propia llave (K1-A): Cuentas los enseña con «Quitar». Nunca su huella.
                "paired_devices": [{**x, "live": (d.extra.get("phones") or {}).get(x["device_id"])}
                                   for x in (d.extra["devices"].listing() if d.extra.get("devices") else [])]}

    @r.post("/api/settings")
    def set_settings(body: dict) -> dict:
        # Todo o nada: primero se valida el lote completo, con el tipo exacto (1 no es True, ni
        # False es 0), y después se guarda. Antes un lote a medias quedaba aplicado a medias.
        for key, value in body.items():
            if not valid_setting(key, value):
                raise HTTPException(422, f"Ajuste inválido: {key}")
        for key, value in body.items():
            if key == "languages":
                catalog.watch.set_languages(value)  # también Torrentio y el «Idioma» de antes
            else:
                changed = key == "title_language" and value != catalog.watch.title_language()
                catalog.state.set_setting(key, value)
                if changed:  # ID-A: las filas de «Para ti» se vuelven a pedir en el idioma nuevo
                    catalog.foryou.cache.clear()
                    catalog.relanguage_games()  # y las fichas de los juegos también (lo que falta, por detrás)
        return get_settings()

    ui_state = d.extra.setdefault("ui_state", {"screen": "home", "text_field": False})
    live: Live = d.extra.setdefault("companion_live", Live())  # CC: la revisión que espera el control del iPhone

    def _focus(raw: object) -> dict | None:
        """Lo enfocado en la TV para la tarjeta del control del iPhone (CT-A): solo textos cortos y el IMDb."""
        if not isinstance(raw, dict) or not isinstance(raw.get("title"), str) or not raw["title"].strip():
            return None
        text = lambda k, n: raw[k][:n] if isinstance(raw.get(k), str) and raw[k] else None  # noqa: E731
        meta = text("id", 40)
        return {"title": raw["title"][:80], "image": text("image", 500), "kind": text("kind", 20),
                "id": meta if meta and meta.startswith("tt") else None, "detail": text("detail", 80),
                "watchable": raw.get("watchable") is True}

    @r.post("/api/ui/state")
    async def report_state(body: dict) -> dict:
        """La interfaz cuenta qué pantalla tiene al frente y si hay un campo de texto: el control del iPhone enseña
        «Escribir» solo cuando sirve (/api/companion/now → ui). En el bucle, sin hilo: solo copia unos textos, y con los
        hilos ocupados (listas lentas) el iPhone se quedaba con la pantalla de antes (13 dic 2026)."""
        screen, section, legend = body.get("screen"), body.get("section"), body.get("legend")
        clean = {k: v[:40] for k, v in legend.items() if isinstance(k, str) and len(k) < 20 and isinstance(v, str)} \
            if isinstance(legend, dict) else {}
        ui_state.update(screen=screen if isinstance(screen, str) and len(screen) < 40 else "home",
                        text_field=body.get("text_field") is True,
                        section=section if isinstance(section, str) and len(section) < 40 else None,
                        legend=dict(list(clean.items())[:16]),
                        focus=_focus(body.get("focus")))
        # CC: cada reporte es otra revisión (el iPhone que espera en /api/companion/now?since= se entera al momento) y
        # dice cuándo llegó.
        rev = live.bump()
        ui_state.update(rev=rev, at=live.at)
        return {"ok": True, "rev": rev}

    @r.post("/api/ui/trace")
    def trace_input(body: dict) -> dict:
        """Diagnóstico de la entrada desde la interfaz (entrada.log): lo que reporta el mando, teclas, rueda y acciones."""
        entries = body.get("entries") if isinstance(body, dict) else None
        clean = [{"from": "ui", **e} for e in entries[:400] if isinstance(e, dict)] if isinstance(entries, list) else []
        input_log.record(clean)
        return {"ok": True}

    @r.post("/api/ui/exit")
    async def ui_exit() -> dict:
        if kiosk is None:
            raise HTTPException(409, "Esta ventana no la abrió Orbital: ciérrala tú (Alt+F4)")
        # Se cierra un instante después para que la respuesta llegue a la página.
        asyncio.get_running_loop().call_later(0.4, lambda: threading.Thread(target=kiosk.close, daemon=True).start())
        return {"ok": True}

    @r.post("/api/ui/reload")
    def ui_reload(body: dict | None = None) -> dict:
        """Recarga la interfaz abierta (tras actualizar Orbital no hace falta reiniciarlo).
        `view`: abrir directo una vista — {"buscar": "dune"} o {"serie": "tt0386676"}."""
        raw = (body or {}).get("view") if isinstance(body, dict) else None
        view = {k: str(v)[:200] for k, v in (raw if isinstance(raw, dict) else {}).items() if k in VIEWS}
        d.hub.publish_threadsafe({"type": "reload", "view": view})
        return {"ok": True}

    @r.post("/api/ui/pad")
    def ui_pad(body: dict) -> dict:
        """La interfaz dice si lee el mando ella misma (`listening`). Quieta lo suelta y el primer botón le llega del
        servidor; responde si hay un mando XInput que el servidor vea (si no, la interfaz no lo suelta) y si hay otro que
        el servidor no lee (`others`: PlayStation, Switch Pro; con uno así tampoco lo suelta)."""
        shell.ui_pad = body.get("listening") is not False if isinstance(body, dict) else True
        watcher = getattr(shell, "gamepad", None)
        if watcher is None:
            return {"xinput": False, "others": False}
        watcher.watch_others = not shell.ui_pad
        return {"xinput": bool(getattr(watcher, "connected", False)), "others": bool(watcher.others())}

    @r.post("/api/ui/show")
    def ui_show() -> dict:
        """El ícono del escritorio con Orbital ya abierto: trae (o reabre) la ventana en vez de otra copia."""
        if kiosk is None:
            raise HTTPException(409, "Esta interfaz no la abrió Orbital")
        threading.Thread(target=kiosk.open, daemon=True).start()
        return {"ok": True}

    @r.post("/api/ui/resume")
    def ui_resume() -> dict:
        """Vuelve al juego ("Seguir jugando")."""
        shell.hold = None
        if shell.resume():
            return {"ok": True}
        # Sin ventana a la cual volver: «gone» si ya no está abierto; «no_window» si sigue abierto y su ventana no aparece.
        return {"ok": False, "reason": "no_window" if d.catalog.launcher.status() else "gone"}

    return r
