"""La ficha de un juego en la tienda de Steam, en el idioma de las fichas: de qué trata, año, géneros y quién lo hizo.

Los juegos de consola traen esos datos de ES-DE (gamelist.xml); los de Steam y GeForce NOW no traían nada (solo nombre y
arte). La tienda los da sin cuenta ni clave:

  GET https://store.steampowered.com/api/appdetails?appids=<id>&l=<idioma>   -> {"<id>": {"success", "data": {...}}}

En español («spanish») o en inglés («english»), según Ajustes › Idiomas (`localize.facts_language`): cada idioma se
guarda aparte y lo que falta en uno sale del otro mientras llega. En disco, la de español sigue donde siempre (`info`,
`at`) y las demás van dentro, con su código (`"en": {"info", "at"}`): lo guardado antes no se pierde.

Se guardan en disco (`steam-store.json`) y se piden en segundo plano, de uno en uno y con calma (la tienda limita a
unas 200 consultas cada 5 minutos). Una ficha se vuelve a pedir al mes; un juego que no está en la tienda, a la semana.
"""

from __future__ import annotations

import json
import logging
import re
import threading
import time
from collections.abc import Callable
from pathlib import Path

from ..atomic import atomic_write
from ..net import NET_FAILURES, http_json
from .localize import facts_language, other_facts_language
from .rawg import plain

log = logging.getLogger(__name__)

URL = "https://store.steampowered.com/api/appdetails?appids={appid}&l={lang}"
STORE_LANGS = {"es": "spanish", "en": "english"}
REFRESH = 30 * 86400
RETRY_MISSING = 7 * 86400
PAUSE = 1.5  # s entre consulta y consulta


def parse(body: dict) -> dict:
    """De la respuesta de la tienda, lo que enseña Orbital (las mismas llaves que los juegos de ES-DE)."""
    year = re.search(r"\b(19|20)\d{2}\b", str((body.get("release_date") or {}).get("date") or ""))
    genres = [str(g.get("description")) for g in body.get("genres") or [] if isinstance(g, dict) and g.get("description")]
    developers = [str(d) for d in body.get("developers") or [] if d]
    info = {k: v for k, v in {
        "description": plain(str(body.get("short_description") or "")),
        "year": year.group(0) if year else None,
        "genres": genres[:3],
        "developer": ", ".join(developers[:2]) or None,
    }.items() if v}
    # ¿Se juega con control? «full» (todo) o «partial» (parte); sin el dato, «none» (teclado y ratón).
    info["controller"] = str(body.get("controller_support") or "none")
    return info


def fetch(appid: int, lang: str = "es", timeout: float = 10) -> dict | None:
    """La ficha de la tienda en ese idioma ({} si ese juego no está en la tienda); None si no se pudo preguntar (sin red,
    límite)."""
    try:
        status, data = http_json(URL.format(appid=int(appid), lang=STORE_LANGS[facts_language(lang)]), timeout=timeout)
    except NET_FAILURES:
        return None
    if status != 200 or not isinstance(data, dict):
        return None  # 429: demasiadas consultas; se reintenta en la siguiente vuelta
    entry = data.get(str(appid))
    body = entry.get("data") if isinstance(entry, dict) and entry.get("success") else None
    if not isinstance(body, dict):
        return {}
    # El nombre y qué es (juego, DLC, música…): para los juegos de tu cuenta que no están instalados.
    return {**parse(body), "_name": str(body.get("name") or ""), "_type": str(body.get("type") or "")}


class SteamStore:
    def __init__(self, path: Path | None, fetch_fn: Callable[[int, str], dict | None] | None = None, clock=time.time,
                 sleep=time.sleep) -> None:
        self.path = path
        # Se busca al llamar (no al definir): las pruebas cambian steam_store.fetch por una que no sale a internet.
        self._fetch = fetch_fn or (lambda appid, lang: fetch(appid, lang))
        self._clock, self._sleep = clock, sleep
        self._lock = threading.Lock()
        self._data: dict[str, dict] = {}
        if path is not None:
            try:
                raw = json.loads(path.read_text(encoding="utf-8"))
                self._data = {k: v for k, v in raw.items() if isinstance(v, dict)} if isinstance(raw, dict) else {}
            except (OSError, ValueError):
                self._data = {}

    def _entry(self, appid: int | str | None, lang: str) -> dict:
        """Lo guardado de ese juego en ese idioma: el español donde siempre; los demás, bajo su código."""
        entry = self._data.get(str(appid)) if appid else None
        if not entry:
            return {}
        if facts_language(lang) == "es":
            return entry if "at" in entry else {}
        found = entry.get(facts_language(lang))
        return found if isinstance(found, dict) else {}

    def cached(self, appid: int | None, lang: str = "es") -> dict:
        """Lo que se sabe de ese juego en ese idioma ({} si nada todavía); lo que falta en él, del otro idioma."""
        def clean(info: dict | None) -> dict:
            return {k: v for k, v in (info or {}).items() if not k.startswith("_")}
        return {**clean(self._entry(appid, other_facts_language(lang)).get("info")), **clean(self._entry(appid, lang).get("info"))}

    def game_name(self, appid: int | str) -> str | None:
        """El nombre en la tienda si es un juego; None si no se sabe todavía o no es juego (DLC, banda sonora…)."""
        for lang in ("es", "en"):
            info = self._entry(appid, lang).get("info") or {}
            if info.get("_type"):
                return info.get("_name") or None if info.get("_type") == "game" else None
        return None

    def known(self, appid: int | str) -> bool:
        return str(appid) in self._data

    def _stale(self, appid: int, lang: str) -> bool:
        entry = self._entry(appid, lang)
        if not entry:
            # Que no está en la tienda no depende del idioma: si el otro lo acaba de saber, no se pregunta otra vez.
            other = self._entry(appid, other_facts_language(lang))
            return not (other and other.get("info") == {} and self._clock() - float(other.get("at") or 0) <= RETRY_MISSING)
        if entry.get("info") and "controller" not in entry["info"]:
            return True  # guardada antes de saber si se juega con control: se vuelve a pedir una vez
        return self._clock() - float(entry.get("at") or 0) > (REFRESH if entry.get("info") else RETRY_MISSING)

    def _put(self, appid: int, lang: str, info: dict) -> None:
        fresh = {"info": info, "at": self._clock()}
        entry = self._data.setdefault(str(appid), {})
        if facts_language(lang) == "es":
            entry.update(fresh)
        else:
            entry[facts_language(lang)] = fresh

    def warm(self, appids: list[int], lang: str = "es", limit: int = 60, stop: Callable[[], bool] | None = None) -> int:
        """Pide las fichas que faltan (o viejas) en ese idioma, de una en una. Cuántas nuevas trajo. `stop()` la detiene
        (Orbital se cierra o cambiaste el idioma)."""
        got = 0
        for appid in dict.fromkeys(a for a in appids if a):
            if got >= limit or (stop is not None and stop()):
                break
            if not self._stale(appid, lang):
                continue
            info = self._fetch(appid, lang)
            if info is None:
                break  # sin red o la tienda pidió calma: se sigue en la siguiente vuelta
            with self._lock:
                self._put(appid, lang, info)
            got += 1
            self._sleep(PAUSE)
        if got:
            self.save()
        return got

    def save(self) -> None:
        if self.path is None:
            return
        with self._lock:
            text = json.dumps(self._data, ensure_ascii=False, separators=(",", ":"))
        try:
            self.path.parent.mkdir(parents=True, exist_ok=True)
            atomic_write(self.path, text, encoding="utf-8")
        except OSError as exc:
            log.info("No pude guardar las fichas de la tienda de Steam: %s", exc)
