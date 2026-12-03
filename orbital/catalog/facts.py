"""Los datos de la tienda de Steam y de Wikipedia que se ponen en cada juego, y las horas de Steam.

La ficha de un juego sigue el idioma de las fichas (Ajustes › Idiomas, el mismo de películas y series: `title_language`).
Al cambiarlo, la biblioteca se pone en el idioma nuevo al momento con lo guardado (lo que falta, del otro idioma) y lo
que falta se pide por detrás, con la calma de siempre (`relanguage_games`).
"""

from __future__ import annotations

import threading

from ..library import (
    emulators,
    localize,
    steam,
)
from ..library.models import LibraryItem
from .query import _Query

# Lo que dice la ficha de un juego (la TV y el iPhone, `/api/companion/games`).
GAME_FACTS = ("description", "year", "genres", "developer", "players")


class _Facts(_Query):
    STORE_SOURCES = ("steam", "geforcenow")

    def games_language(self) -> str:
        """«es» o «en»: el idioma de las fichas de juegos, el mismo de las de películas y series."""
        return localize.facts_language(self.watch.title_language())

    def _store_facts(self, item: LibraryItem, fresh: bool = False) -> None:
        """Descripción, año, géneros y desarrollador de la tienda de Steam o de Wikipedia, en el idioma de las fichas (sin
        pisar lo que el juego ya trae). `fresh`: recién escaneado (no trae nada de una vuelta anterior)."""
        lang = self.games_language()
        if item.category == "emulators":
            self._emulator_genres(item, lang, fresh)
            return
        if item.source in self.STORE_SOURCES and item.steam_appid:
            facts = self.steam_store.cached(item.steam_appid, lang)
        elif item.source == "geforcenow" and item.category == "geforcenow":  # no está en Steam: Wikidata/Wikipedia
            facts = self.wiki_games.cached(item.title, lang)
        else:
            return
        # Lo que puso la vuelta anterior (otro idioma) se cambia; lo que el juego ya traía, no.
        applied = self._applied_facts.setdefault(item.id, set())
        if not fresh:
            for key in applied & set(facts):
                item.extra.pop(key, None)
        applied.clear()
        for key, value in facts.items():
            if key not in item.extra:
                item.extra[key] = value
                applied.add(key)

    def _genres_in(self, item: LibraryItem, lang: str) -> list[str]:
        """Los géneros de un juego de emulador en ese idioma. Vienen de TheGamesDB en inglés; en español se traducen
        (`emulators.genres_es`, como al escanear). Lo leído se recuerda: la lista del iPhone no relee el disco."""
        key = f"{item.system}/{item.media_key}"
        raw = self._raw_genres.get(key)
        if raw is None:
            own = self.media.meta(item.system, item.media_key) if item.system and item.media_key else None
            raw = [str(g).strip() for g in (own or {}).get("genres") or [] if g and str(g).strip()]
            if raw:
                self._raw_genres[key] = raw
        return emulators.genres_es(raw) if lang == "es" else list(dict.fromkeys(raw))

    def _emulator_genres(self, item: LibraryItem, lang: str, fresh: bool) -> None:
        if fresh and lang == "es":
            return  # el escaneo ya los dejó en español
        if genres := self._genres_in(item, lang):
            item.extra["genres"] = genres

    def game_facts(self, item: LibraryItem, lang: str | None = None) -> dict:
        """La ficha de un juego (de qué trata, año, géneros, estudio, jugadores) en ese idioma; sin idioma, el de la TV.
        Es lo que manda /api/companion/games: el iPhone pide la suya en su idioma de fichas (`?lang=`)."""
        want = localize.facts_language(lang) if lang else self.games_language()
        extra = dict(item.extra)
        if want != self.games_language():
            if item.category == "emulators":
                if genres := self._genres_in(item, want):
                    extra["genres"] = genres
            else:
                facts = self.steam_store.cached(item.steam_appid, want) if item.steam_appid and item.source in \
                    self.STORE_SOURCES else self.wiki_games.cached(item.title, want) if item.category == "geforcenow" else {}
                for key in self._applied_facts.get(item.id, set()) & set(facts):
                    extra[key] = facts[key]
        return {k: extra[k] for k in GAME_FACTS if extra.get(k)}

    def relanguage_games(self, background: bool = True) -> None:
        """Cambiaste el idioma de las fichas: las de los juegos cambian ya con lo guardado y lo que falta se pide por detrás."""
        self.store.update(self._store_facts,
                          where=lambda i: i.source in self.STORE_SOURCES or i.category == "emulators")
        self.notify({"type": "library-changed"})
        if background:
            threading.Thread(target=self.warm_store, name="orbital-fichas-idioma", daemon=True).start()

    def warm_store(self, stop: threading.Event | None = None) -> None:
        """Pide a la tienda de Steam las fichas que faltan (los jugados hace poco primero), en segundo plano, y las
        pone en la biblioteca sin reescanearla. Una vuelta a la vez; si cambias el idioma, la que va se detiene y la
        siguiente pide en el idioma nuevo."""
        with self._warming:
            self._warm_store(stop)

    def _warm_store(self, stop: threading.Event | None) -> None:
        lang = self.games_language()

        def halt() -> bool:
            return (stop is not None and stop.is_set()) or self.games_language() != lang

        games = [i for i in self.store.all() if i.source in self.STORE_SOURCES and i.steam_appid]
        games.sort(key=lambda i: self.last_played(i) or 0, reverse=True)
        unknown = [int(a) for a in self._steam_owned if not self.steam_store.known(a)]  # para saber nombre y si es juego
        no_steam = [i.title for i in self.store.all() if i.category == "geforcenow" and not i.steam_appid]
        wiki = self.wiki_games.warm(no_steam, lang, stop=halt)
        if not self.steam_store.warm([i.steam_appid for i in games if i.steam_appid] + unknown, lang, limit=400, stop=halt):
            if wiki:
                self.store.update(self._store_facts, where=lambda i: i.source in self.STORE_SOURCES)
                self.notify({"type": "library-changed"})
            return
        if any(self.steam_store.known(a) for a in unknown):
            self.refresh()  # llegaron nombres de juegos sin instalar: entran a la biblioteca
        else:
            self.store.update(self._store_facts, where=lambda i: i.source in self.STORE_SOURCES)
        self.notify({"type": "library-changed"})

    def refresh_steam_stats(self) -> None:
        """Relee las horas y la última vez de Steam (barato: no reescanea la biblioteca)."""
        if self.steam_root is None:
            return
        stats = steam.user_stats(self.steam_root)

        def apply(item: LibraryItem) -> None:
            got = stats.get(str(item.steam_appid), {})
            item.extra["steam_last_played"] = got.get("last_played", 0)
            item.extra["steam_playtime"] = got.get("playtime", 0)
        self.store.update(apply, where=lambda i: i.source == "steam" and i.steam_appid is not None)
        self.notify({"type": "library-changed"})
