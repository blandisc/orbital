"""Real-Debrid y tus complementos: la clave, el estado de la cuenta, traer y cambiar complementos."""

from __future__ import annotations

import logging
import math
import re
import threading
import time
from dataclasses import asdict

from ..library import addons, debrid, torrentio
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
        """La clave guardada de esa nube (o de la tuya), sin mirar Torrentio."""
        return self.credentials.get(debrid.KEYS[debrid.valid(service or self.debrid_service)])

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
        self.state.set_pref(account_pref(service), "source", source)
        self.state.set_setting(DEBRID_SERVICE, service)
        self._rd_status = (0.0, None, {})
        self.addons.forget()
        self.streams.forget_all()
        if changed and source == "iphone":  # lo de la TV y el celular lo confirmaste en la TV: ahí se dice
            self.events.publish({"type": "toast", "ok": True, "message": f"«{by}» cambió la clave de {debrid.name(service)}",
                                 "detail": "Si no fuiste tú, quítalo en Ajustes › Cuentas"})
        self.events.publish({"type": "settings-changed"})
        status = self.debrid_status(fresh=True)
        return {k: v for k, v in status.items() if k != "token"}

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
