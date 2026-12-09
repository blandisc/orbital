"""Real-Debrid y tus complementos: la clave, el estado de la cuenta, traer y cambiar complementos."""

from __future__ import annotations

import json
import logging
import math
import re
import threading
import time
from dataclasses import asdict

from ..library import addons, debrid, rd_device, torrentio
from ..net import NET_FAILURES
from .base import ADDONS_KEY, DEBRID_SERVICE, RD_STATUS_TTL, account_pref
from .items import addon_gives
from .library import _Library

log = logging.getLogger("orbital.watch")  # el mismo nombre de siempre: los avisos y la bitácora no cambian


class _Accounts(_Library):
    """Real-Debrid y tus complementos: la clave, el estado de la cuenta, traer y cambiar complementos."""

    # --- Tu nube propia: Real-Debrid, TorBox o AllDebrid («La TV sin Stremio», corte S2; 18 nov: las tres) --------
    @property
    def debrid_service(self) -> str:
        """Tu nube: la que elegiste en Ajustes › Cuentas; sin elegir, Real-Debrid (era la única)."""
        return debrid.valid(self.setting(DEBRID_SERVICE, debrid.DEFAULT))

    @property
    def debrid_name(self) -> str:
        return debrid.name(self.debrid_service)

    def set_debrid_service(self, service: str) -> dict:
        """Ajustes › Cuentas › Tu nube: cambia cuál se usa. La clave de cada una se queda guardada (volver es un toque).
        ValueError si no es una de las tres."""
        if service not in debrid.SERVICES:
            raise ValueError("Esa nube no la conozco")
        if service != self.debrid_service:
            self.state.set_setting(DEBRID_SERVICE, service)
            self._rd_status = (0.0, None, {})
            self.addons.forget()
            self.streams.forget_all()
            self.events.publish({"type": "settings-changed"})
        return self.debrid_status(fresh=True)

    def debrid_key(self, service: str | None = None) -> str | None:
        """La clave guardada de esa nube (o de la tuya), sin mirar Torrentio. Si es la de Real-Debrid conectada con un
        código y está por vencer, antes la renueva (RC1)."""
        service = debrid.valid(service or self.debrid_service)
        if service == "realdebrid" and self.credentials.get(rd_device.OAUTH_KEY):
            renewed = self._renew_rd_code()
            if renewed:
                return renewed
        return self.credentials.get(debrid.KEYS[service])

    def rd_token(self) -> str | None:
        """La clave de tu nube. La consola guarda la suya; la primera vez la toma de tu Torrentio y lo avisa (AD-2).
        Si la tomó de ahí y tu Torrentio trae otra, cambia a esa: nunca se queda con una vieja. Solo la de tu nube: un
        Torrentio con otra no cuenta."""
        service = self.debrid_service
        own = self.debrid_key(service)
        source = self.state.prefs(account_pref(service)).get("source")
        if own and source not in (None, "torrentio"):  # te la mandó el iPhone: no se cambia sola
            return own
        torrentio = self.rd._torrentio_token() if hasattr(self, "rd") else None  # solo si es de tu nube
        if not torrentio or torrentio == own:
            return own or torrentio
        self.credentials.set(debrid.KEYS[service], torrentio)
        self.state.set_pref(account_pref(service), "source", "torrentio")
        self._rd_status = (0.0, None, {})
        name = debrid.name(service)
        self.events.publish({"type": "toast", "ok": True,
                             "message": f"Tu Torrentio trae otra clave de {name}: ahora uso esa" if own
                             else f"Tomé tu clave de {name} de tu Torrentio",
                             "detail": f"La ves en Ajustes › Cuentas › {name}"})
        return torrentio

    def debrid_status(self, fresh: bool = False) -> dict:
        """Tu nube para Ajustes › Cuentas y para la ficha: {"linked", "service", "name", "source", "user", "premium",
        "expires", "days", "problem", "ends_with"}. `problem`: "expired" | "no_premium" | "bad_key" | "offline" | None. Le
        pregunta a tu nube como mucho cada media hora (o al ver un «RD error»)."""
        service = self.debrid_service
        base = {"service": service, "name": debrid.name(service)}
        token = self.rd_token()
        if not token:
            return {"linked": False, **base}
        when, cached_token, cached = self._rd_status
        if not fresh and cached_token == token and cached.get("service") == service and time.time() - when < RD_STATUS_TTL:
            return cached
        out = {"linked": True, **base, "source": self.state.prefs(account_pref(service)).get("source") or "torrentio",
               "user": None, "premium": False, "expires": None, "days": None, "problem": None,
               "ends_with": token[-4:].upper()}
        try:
            account = debrid.account(debrid.client(service, token))
        except debrid.DebridError as exc:
            out["problem"] = "bad_key" if exc.bad_key else "no_premium" if exc.no_premium else "offline"
            if out["problem"] == "offline" and cached and cached.get("service") == service:  # sin internet: lo de antes
                return cached
        else:
            out["user"] = account.get("username")
            expires = account.get("expires")
            out["expires"] = expires
            out["premium"] = bool(account.get("premium"))
            if expires:
                out["days"] = max(0, math.ceil((expires - time.time()) / 86400))
            if not out["premium"]:
                out["problem"] = "expired" if expires and expires < time.time() else "no_premium"
        self._rd_status = (time.time(), token, out)
        return out

    def debrid_summary(self) -> dict:
        """Para Ajustes (sin esperar a Real-Debrid): lo último que se supo, y si ya es viejo se pregunta por detrás; al
        tenerlo llega «settings-changed». Con «Tus pedidos» (la libreta, sin enlaces)."""
        when, token, cached = self._rd_status
        service = self.debrid_service
        current = self.debrid_key(service) or (self.rd._torrentio_token() if not token else token)
        base = {"service": service, "name": debrid.name(service), "services": self.debrid_services()}
        if not current:
            return {"linked": False, **base, "account": None, "requests": self.rd.listing()["requests"]}
        if not cached or token != current or cached.get("service") != service or time.time() - when >= RD_STATUS_TTL:
            def ask() -> None:
                self.debrid_status()
                self.events.publish({"type": "settings-changed"})
            threading.Thread(target=ask, daemon=True, name="rd-status").start()
        listed = self.rd.listing()
        known = cached if cached and cached.get("service") == service else {"linked": True, "loading": True}
        return {**known, **base, "account": listed["account"], "requests": listed["requests"]}

    def debrid_services(self) -> list[dict]:
        """Las tres nubes para «Tu nube»: cuál es, si ya tiene clave guardada y dónde se saca."""
        return [{"service": s, "name": debrid.NAMES[s], "linked": bool(self.debrid_key(s)), "key_url": debrid.KEY_URLS[s],
                 "site": debrid.SITES[s], "signup_url": debrid.SIGNUP_URLS[s]} for s in debrid.SERVICES]

    # --- Ajustes › Complementos («La TV sin Stremio», S1) ---------------------
    def addon_status(self) -> dict:
        """Lo que enseña Ajustes › Complementos: de dónde salen, cada uno con qué aporta y si contesta."""
        known = {a.url: a for a in self.addons.known()}
        entries = []
        for entry in self.addon_list.entries():
            found = known.get(entry.address or "")
            row = {
                "id": entry.id, "name": entry.name, "origin": entry.origin, "on": entry.on(),
                "only_on": entry.only_on, "gives": addon_gives(found),
                "health": self.addons.health.status(entry.address) if entry.on() and entry.address else {"state": "off"},
            }
            if entry.template:  # TV-1: la interfaz distingue OpenSubtitles (solo subtítulos) de lo que da versiones
                row["template"] = entry.template
            if entry.template == "torrentio":  # se configura aquí (corte S3); sin tu clave no se puede armar
                row.update(options=entry.options, needs_key=entry.address is None)
            entries.append(row)
        raw = self.addon_list._raw()
        return {"source": self.addon_list.source, "imported_at": self.addon_list.imported_at,
                "entries": entries,
                "changed_by": raw.get("changed_by_name") or raw.get("changed_by"), "changed_at": raw.get("changed_at")}

    def change_addon(self, ident: str, action: str) -> dict:
        """Prender, apagar, subir, bajar o quitar uno de tu lista. Quitar devuelve lo quitado para «Deshacer»."""
        if action in ("on", "off"):
            self.addon_list.set_enabled(ident, action == "on")
            gone = None
        elif action in ("up", "down"):
            self.addon_list.move(ident, -1 if action == "up" else 1)
            gone = None
        elif action == "remove":
            gone = asdict(self.addon_list.remove(ident))
            self._removed_addons[ident] = gone  # para «Deshacer»: solo regresa lo que quitaste aquí
        else:
            raise ValueError(action)
        self.addons.forget()
        return {**self.addon_status(), "removed": gone}

    def restore_addon(self, ident: str) -> dict:
        self.addon_list.restore(self._removed_addons.pop(ident))
        self.addons.forget()
        return self.addon_status()

    def receive_addons(self, body: dict, device: str, keyed: dict | None = None) -> dict:
        """PUT /api/addons (corte S6): la lista que cambiaste en el iPhone; la TV la junta y deja de leer la de Stremio.
        `keyed`: el aparato de la llave (K1-A), que solo cambia su propio prendido y puede traer direcciones con clave."""
        saved = self.addon_list.receive(body, device, keyed)
        self.addons.forget()
        self.streams.forget_all()
        self.events.publish({"type": "settings-changed"})
        return saved

    def set_torrentio(self, options: dict) -> dict:
        """Ajustes › Complementos › Torrentio (corte S3): tus opciones, revisadas contra las de Torrentio
        (design/addons-contract.json). Se guarda al cambiar; lo que la TV no conoce de tu Torrentio se queda."""
        clean: dict = {}
        known = lambda values, allowed: [v for v in dict.fromkeys(values or []) if v in allowed] if isinstance(values, list) else []  # noqa: E731
        clean["language"] = known(options.get("language"), torrentio.LANGUAGES)
        clean["qualityfilter"] = known(options.get("qualityfilter"), torrentio.QUALITIES)
        clean["providers"] = known(options.get("providers"), torrentio.PROVIDERS)
        clean["debridoptions"] = known(options.get("debridoptions"), ("nodownloadlinks", "nocatalog"))
        if options.get("sort") in torrentio.SORTS[1:]:
            clean["sort"] = options["sort"]
        limit = options.get("limit")
        if isinstance(limit, int) and not isinstance(limit, bool) and 1 <= limit <= 999:
            clean["limit"] = limit
        size = options.get("sizefilter")
        if isinstance(size, str) and re.fullmatch(r"\d+(\.\d+)?(GB|MB)(,\d+(\.\d+)?(GB|MB))?", size.upper()):
            clean["sizefilter"] = size.upper()
        before = self.addon_list.torrentio().options or {}
        if before.get("verbatim"):
            clean["verbatim"] = before["verbatim"]
        self.addon_list.set_options(clean)
        self.addons.forget()
        self.streams.forget_all()
        return {**self.addon_status(), "previous": before}

    @staticmethod
    def check_rd_token(token: str, service: str = "realdebrid") -> str:
        """El usuario de esa clave en esa nube (para «¿Usar la cuenta fernando?»). ValueError si no la reconoce y
        ConnectionError si no contesta. Una cuenta sin Premium sí cuenta: la clave sirve."""
        token, service = token.strip(), debrid.valid(service)
        name = debrid.name(service)
        if not debrid.looks_like_key(token):
            raise ValueError(f"Esa no parece una clave de {name}")
        try:
            try:
                account = debrid.account(debrid.client(service, token))
            except debrid.DebridError as exc:
                if not (exc.bad_key and service == "realdebrid" and token != token.upper()):
                    raise
                account = debrid.account(debrid.client(service, token.upper()))  # escrita en minúsculas con el teclado de la TV
        except debrid.DebridError as exc:
            if exc.bad_key:
                raise ValueError(f"{name} no reconoce esa clave") from exc
            if exc.no_premium:
                return ""
            raise ConnectionError(f"{name} no contestó. Inténtalo en un momento.") from exc
        return str(account.get("username") or "")

    def set_rd_token(self, token: str, by: str, source: str = "iphone", service: str | None = None) -> dict:
        """La clave fija de tu nube: «Pasar a la TV» desde el iPhone (K1-A), desde cualquier celular (CA2-A) o pegada en
        la TV (TEC-4). Se prueba antes de guardarla; si no sirve, la de antes se queda. Con `service`, esa nube queda
        como la tuya. ValueError si no la reconoce y ConnectionError si no contesta. Nunca se reemplaza sola (solo la de
        Torrentio)."""
        token = token.strip()
        service = debrid.valid(service or self.debrid_service)
        self.check_rd_token(token, service)
        changed = self.debrid_key(service) != token or service != self.debrid_service
        self.credentials.set(debrid.KEYS[service], token)
        if service == "realdebrid" and source != "codigo":  # pegada a mano o del celular: la conexión con código se olvida
            self.credentials.set(rd_device.OAUTH_KEY, None)
        self.state.set_pref(account_pref(service), "source", source)
        self.state.set_setting(DEBRID_SERVICE, service)
        self._rd_status = (0.0, None, {})
        self.addons.forget()
        self.streams.forget_all()
        if changed and source == "iphone":  # lo de la TV y el celular lo confirmaste en la TV: ahí se dice
            self.events.publish({"type": "toast", "ok": True, "message": f"«{by}» cambió la clave de {debrid.name(service)}",
                                 "detail": "Si no fuiste tú, quítalo en Ajustes › Aparatos y voz"})
        self.events.publish({"type": "settings-changed"})
        status = self.debrid_status(fresh=True)
        return {k: v for k, v in status.items() if k != "token"}

    # --- RC1 · Real-Debrid con un código, como Trakt (lo mismo que el iPhone, `RealDebridDevice.swift`) ----------------
    def start_rd_link(self) -> dict:
        """Pide un código a Real-Debrid y espera (en segundo plano) a que lo apruebes en real-debrid.com/device. Avisa con
        «rd-linked» o «rd-link-failed». Dos pedidos seguidos o cancelar mientras llega: solo cuenta el último."""
        lock = self._rd_link_lock()
        with lock:
            self._rd_link_gen = gen = getattr(self, "_rd_link_gen", 0) + 1
        code = rd_device.device_code(getattr(self, "rd_opener", None))
        with lock:
            if self._rd_link_gen != gen:
                return code.public()
            self._rd_link = code
        threading.Thread(target=self._wait_rd_link, args=(code,), daemon=True, name="rd-link").start()
        return code.public()

    def cancel_rd_link(self) -> None:
        with self._rd_link_lock():
            self._rd_link_gen = getattr(self, "_rd_link_gen", 0) + 1
            self._rd_link = None

    def _rd_link_lock(self) -> threading.Lock:
        if not hasattr(self, "_rd_link_mutex"):
            self._rd_link_mutex = threading.Lock()
        return self._rd_link_mutex

    def _wait_rd_link(self, code, sleep=time.sleep) -> str:
        opener = getattr(self, "rd_opener", None)
        interval = max(1.0, code.interval)
        while time.time() < code.expires_at:
            sleep(interval)
            with self._rd_link_lock():
                if getattr(self, "_rd_link", None) is not code:  # cancelaste (B) o pediste otro código
                    return "cancelled"
            try:
                creds = rd_device.credentials(code, opener)
            except debrid.DebridError:
                continue  # la red parpadeó: se sigue esperando
            if creds is None:
                continue
            with self._rd_link_lock():
                self._rd_link = None
            try:
                status = self.connect_rd_code(code.device_code, *creds)
            except (debrid.DebridError, ValueError, ConnectionError):
                self.events.publish({"type": "rd-link-failed", "message": "Real-Debrid no terminó de conectar. Pide otro código."})
                return "failed"
            if not status.get("premium"):
                self.events.publish({"type": "rd-link-failed", "message": "Tu cuenta es gratuita: necesitas Premium para ver."})
                return "free"
            self.events.publish({"type": "rd-linked", "name": status.get("user") or ""})
            return "linked"
        with self._rd_link_lock():
            if getattr(self, "_rd_link", None) is code:
                self._rd_link = None
        self.events.publish({"type": "rd-link-failed", "message": "El código caducó. Pide otro para conectar Real-Debrid."})
        return "expired"

    def connect_rd_code(self, device_code: str, client_id: str, client_secret: str) -> dict:
        """Aprobaste el código: se cambia por la llave, se comprueba y se guarda como si la hubieras pegado (Torrentio se
        arma con ella), con lo necesario para renovarla sola."""
        fresh = rd_device.token(client_id, client_secret, device_code, getattr(self, "rd_opener", None))
        self._store_rd_oauth(client_id, client_secret, fresh)
        return self.set_rd_token(fresh.access, "TV", source="codigo", service="realdebrid")

    def _store_rd_oauth(self, client_id: str, client_secret: str, fresh) -> None:
        self.credentials.set(rd_device.OAUTH_KEY, json.dumps({"client_id": client_id, "client_secret": client_secret,
                                                              "refresh": fresh.refresh, "expires_at": time.time() + fresh.expires_in}))

    def rd_connected_by_code(self) -> bool:
        return bool(self.credentials.get(rd_device.OAUTH_KEY))

    def _renew_rd_code(self) -> str | None:
        """Si la llave está por vencer (o ya venció), pide otra y pone al día Torrentio. La nueva, o None si no hizo falta
        o no se pudo (se queda la de antes)."""
        raw = self.credentials.get(rd_device.OAUTH_KEY)
        try:
            session = json.loads(raw) if isinstance(raw, str) else None
        except ValueError:
            session = None
        if not isinstance(session, dict) or float(session.get("expires_at") or 0) - time.time() >= rd_device.RENEW_BEFORE:
            return None
        with self._rd_link_lock():
            try:
                fresh = rd_device.token(session["client_id"], session["client_secret"], session["refresh"],
                                        getattr(self, "rd_opener", None))
            except (debrid.DebridError, KeyError):
                return None
            self.credentials.set(debrid.KEYS["realdebrid"], fresh.access)
            self._store_rd_oauth(session["client_id"], session["client_secret"], fresh)
        self.addons.forget()  # Torrentio lleva la llave en su dirección: se arma con la nueva
        self.streams.forget_all()
        return fresh.access

    def _rd_key_brought(self, key: str, service: str = "realdebrid") -> None:
        """La clave que venía en el Torrentio que trajiste de Stremio: la consola la guarda como suya y lo dice. Si todavía
        no tenías nube con clave, esa queda como tu nube."""
        service = debrid.valid(service)
        if self.debrid_key(service):
            return
        self.credentials.set(debrid.KEYS[service], key)
        self.state.set_pref(account_pref(service), "source", "torrentio")
        if not self.debrid_key(self.debrid_service):
            self.state.set_setting(DEBRID_SERVICE, service)
        name = debrid.name(service)
        self.events.publish({"type": "toast", "ok": True, "message": f"Tomé tu clave de {name} de tu Torrentio",
                             "detail": f"La ves en Ajustes › Cuentas › {name}"})

    def set_addon_source(self, source: str) -> dict:
        """Solo «own» (las fuentes siempre salen de tu lista). ValueError con otra cosa."""
        self.addon_list.set_source(source)
        self.addons.forget()
        return self.addon_status()

    def own_addons(self) -> list[str]:  # los de `orbital addons add`, de antes de tu lista (S1)
        return addons.clean_urls(self.credentials.get(ADDONS_KEY))

    def add_addon(self, url: str) -> addons.Addon:
        """Agrega un complemento tuyo (comprueba antes que responde y que da algo que Orbital usa)."""
        clean = addons.manifest_url(url)
        if not clean:
            raise ValueError("Eso no es la dirección de un complemento (https://…/manifest.json)")
        try:
            found = addons.parse_manifest(addons.fetch_json(clean), clean)
        except NET_FAILURES as exc:
            raise ValueError(f"El complemento no respondió ({addons.redact(clean)}): {exc}") from exc
        if not found:
            raise ValueError("Ese complemento no da fuentes, subtítulos, fichas ni catálogos")
        self.credentials.set(ADDONS_KEY, [*self.own_addons(), clean])
        self.addon_list.add_own([(found.name, clean, None)])  # 4 nov: las fuentes salen de tu lista
        self.addons.forget()
        return found

    def remove_addon(self, number: int) -> str:
        """Quita el complemento número `number` (1 = el primero de `orbital addons list`)."""
        own = self.own_addons()
        if not 1 <= number <= len(own):
            raise ValueError(f"No hay complemento {number}: tienes {len(own)}")
        gone = own.pop(number - 1)
        self.credentials.set(ADDONS_KEY, own or None)
        entry = next((e for e in self.addon_list.entries() if e.url == gone and e.origin != "orbital"), None)
        if entry is not None:
            self.addon_list.remove(entry.id)
        self.addons.forget()
        return addons.redact(gone)
