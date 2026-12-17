"""El mosaico, «¿Qué vemos hoy?», el mazo de match y el filtro avanzado.
"""

from __future__ import annotations

import json
import logging
import threading
import time
from collections.abc import Callable
from concurrent.futures import FIRST_COMPLETED, ThreadPoolExecutor, as_completed, wait
from concurrent.futures import TimeoutError as FuturesTimeout
from datetime import date, datetime

from .. import decide as decide_api
from ..library import letterboxd as letterboxd_api
from ..library import tmdb as tmdb_api
from . import discovery, entries, impressions, journey, moments, motor, pools
from .base import (
    DECIDE_POOL_BUDGET,
    DECIDE_POOL_TTL,
    DECIDE_WARM_DELAY,
    JW_LIST_BRANDS,
    MINE_TTL,
    MOSAIC_SIZE,
    PER_SOURCE,
    PREFETCH_DELAY,
    RECS_TTL,
    SERVICE_ERRORS,
    SLOW_TTL,
    TRAKT_ADDON,
    load_awards,
)
from .items import series_only, video_item
from .shelves import _Shelves

DECIDE_POOL_KEY = "decide:pool"
MOSAIC_KEY = "mosaic:v2"  # {batches, games, watched}: lo juntado; el acomodo es de cada turno (antes «mosaic», ya acomodado)


def is_top(source: str) -> bool:
    """FR-4 A: ¿la lista es un Top o una tendencia (lo popular de todos, no lo tuyo)?"""
    return source in ("trend", "popular", "cinemeta") or source.startswith(("chart:", "jw:")) or source in tmdb_api.PLATFORMS

log = logging.getLogger("orbital.foryou")  # el mismo nombre de siempre: la bitácora no cambia



def local_day(t: float, utc_offset: float | None = None) -> int:
    """El número de día en tu calendario: cambia a tu medianoche, no a las 18:00 de México como el día UTC (DIA-A, Fernando,
    29 nov 2026). El mismo que el iPhone (`ISODates.dayNumber`): el mazo de «Deslizar» se baraja igual en los dos todo tu día.
    `utc_offset`: los segundos de tu zona (para las pruebas); si no, los de la tele en ese momento."""
    if utc_offset is None:
        delta = datetime.fromtimestamp(t).astimezone().utcoffset()
        utc_offset = delta.total_seconds() if delta else 0.0
    return int((t + utc_offset) // 86400)

class _Home(_Shelves):
    """El mosaico, «¿Qué vemos hoy?», el mazo de match y el filtro avanzado."""

    # --- el mosaico ----------------------------------------------------------------------------
    def mosaic(self, turn: dict | None = None) -> list[dict]:
        """El mosaico de este turno (motor fresco, Fernando, 6 dic 2026): lo que se juntó (de la caché, vencido o no, se renueva
        solo; solo la primera vez se espera a armarlo) acomodado por `motor.arrange_mosaic`, sin lo que ya viste (FR-6), con
        Tops y tendencias a lo más el 30 % (FR-4), uno de cada cinco de descubrimiento (FR-2) y renovado por turno (FR-3).
        Todo sobre lo que ya está en memoria: sin red."""
        raw = self.cache.get(MOSAIC_KEY, MINE_TTL, self._build_mosaic, stale=True)
        turn = turn or self.turn()
        items = motor.arrange_mosaic(self._mosaic_batches(raw), raw.get("games") or [], turn=turn["number"],
                                     fatigue=self.impressions.fatigue(turn["start"]), watched=self._watched_known(raw),
                                     hidden=self.services.state.dismissed(), discovery=self._discovery(),
                                     size=MOSAIC_SIZE, per_source=PER_SOURCE, platforms=self.my_platforms())
        # series_only también aquí: lo guardado antes de la regla no espera a que se vuelva a armar.
        soon = entries.not_out_yet(self)  # lo que no ha salido solo va en «Llega pronto»
        return [self._with_art(series_only(i)) for i in items
                if motor.title_id(i) not in soon and not entries.unreleased(i)]

    @staticmethod
    def _mosaic_batches(raw: dict) -> list[dict]:
        """Las listas de Para ti, con la plataforma de cada una: lo popular de una plataforma en TMDB (sin Trakt) es de esa
        plataforma, su `brand` (FR-5 A, motor.brand_of)."""
        return [{**b, "brand": b["source"]} if b.get("source") in tmdb_api.PLATFORMS else b for b in raw.get("batches") or []]

    def collection_choices(self, anchor: str, context: str, collections: dict[str, list[str]], *,
                           exclude: tuple[str, ...] = (), kind: str | None = None) -> list[discovery.Choice]:
        """Premios locales y listas ya cargadas. La lista no amplía el mosaico autorizado."""
        groups = {**collections, **{f"award:{a['id']}": [w["imdb"] for w in a["winners"]] for a in load_awards()}}
        return self.discovery_choices(discovery.collection_topics(groups), anchor=anchor, context=context,
                                      exclude=exclude, kind=kind)

    def discovery_choices(self, topics: dict[str, list[str]], *, anchor: str | None = None,
                          context: str | None = None, intent: str | None = None, exclude: tuple[str, ...] = (), affinity: tuple[str, ...] = (),
                          kind: str | None = None, max_minutes: int | None = None, provider: str | None = None,
                          confirmed: dict[str, list[str]] | None = None) -> list[discovery.Choice]:
        """Vista previa interna sobre el mosaico ya filtrado. Sin impresiones ni cambios en las filas."""
        turn = self.turn()
        return discovery.discover(self.mosaic(turn), topics, turn=turn["number"], anchor=anchor, context=context,
                                  intent=intent,
                                  exclude=exclude, affinity=affinity, fatigue=self.impressions.fatigue(turn["start"]),
                                  kind=kind, max_minutes=max_minutes, provider=provider, confirmed=confirmed)

    def platforms_away(self) -> set[str]:
        """FR-5 A en la banda y en «Decide por mí» (como `ParaTiModel.platformsAway` del iPhone): lo que se sabe que solo está
        fuera de tus plataformas, según las listas que ya juntó Para ti (el Top 10, las tendencias y lo popular de cada
        plataforma dicen dónde está; tu watchlist, tus series, las recomendadas y tus listas nunca bajan). De lo que ya está en
        memoria: sin red. Sin plataformas marcadas, nada."""
        platforms = self.my_platforms()
        if not platforms:
            return set()
        return motor.away_in(self._mosaic_batches(self.cache.peek(MOSAIC_KEY) or {}), platforms)

    def motor_metrics(self) -> dict:
        """F0: cómo va el motor fresco, de las impresiones (repetición por entrada de hoy contra el día anterior, cobertura a
        7 días y parte de lo popular), más el turno de ahora. De lo que hay en memoria: no arma nada ni pide nada."""
        raw = self.cache.peek(MOSAIC_KEY) or {}
        batches = raw.get("batches") or []
        pool = {i["meta_id"] for b in batches for i in b.get("items") or [] if i.get("meta_id")}
        pool |= {i["meta_id"] for i in self._discovery()}
        popular = {i["meta_id"] for b in batches if b.get("top") for i in b.get("items") or [] if i.get("meta_id")}
        now = self.impressions.clock()
        found = impressions.metrics(self.impressions.snapshot(), now, self.impressions.utc_offset(now), pool=pool, popular=popular)
        turn = self.turn()
        return {**found, "turn": {"day": turn["day"], "slot": motor.TURN_NAMES[turn["slot"]], "number": turn["number"]}}

    def turn(self) -> dict:
        """El turno de ahora (FR-3 B): el día del motor (desde las 5:00) y su franja, mañana, tarde o noche."""
        now = self.impressions.clock()
        return motor.turn_of(now, self.impressions.utc_offset)  # la zona de la TV, con su cambio de horario

    def _watched_known(self, raw: dict | None = None) -> set[str]:
        """Lo que ya viste (FR-6): lo de la última vez que se armó el mosaico y lo que haya en la caché, sin preguntarle a
        Trakt (el mosaico no espera a la red)."""
        return set((raw or {}).get("watched") or ()) | set(self.cache.peek("trakt:watched") or ())

    def _discovery(self) -> list[dict]:
        """FR-2 A: de dónde sale lo nuevo del mosaico, solo de lo que ya está en caché (Películas y series y «Decide por mí» lo
        traen; aquí no se pide nada): «Aprobadas por la crítica», «Nuevo en tus plataformas» y las joyas ocultas (buena
        calificación y pocos votos en TMDB, `fame=gems`) de la reserva de «Decide por mí»."""
        found: list[dict] = []
        this_year, today = date.today().year, date.today().isoformat()
        for kind, (service, name) in self._critics_refs().items():
            why = "Certified Fresh" if kind == "movie" else "Fresh en Rotten Tomatoes"
            for e in self.cache.peek(f"critics:{service}:{name}") or []:
                year = e.get("year") or this_year
                released = str(self.cache.peek(f"released:{e.get('imdb')}") or "")
                if year < this_year or (year == this_year and released and released[:10] <= today):
                    found.append(video_item({**e, "kind": e.get("kind") or kind}, why, in_list=True))
        for kind in ("movie", "series"):  # FR-5 A: lo nuevo, solo de tus plataformas si marcaste alguna
            found += self._only_mine(self.cache.peek(f"tmdb:fresh:{kind}") or [])
        for item in self.cache.peek(DECIDE_POOL_KEY) or []:
            imdb = item.get("meta_id")
            stats = self.cache.peek(f"decide:fame:{imdb}") if imdb else None
            if isinstance(stats, dict) and decide_api.fame_matches("gems", stats.get("average"), stats.get("votes"),
                                                                    series=item.get("kind") != "movie"):
                found.append({**item, "why": "Joya oculta"})
        # Con IMDb (de `meta_id` o de la clave «video:tt…»): un descubrimiento sin `meta_id` cansa igual (motor.title_id).
        return [i for i in found if i.get("key") and motor.title_id(i).startswith("tt")]

    def warm(self, busy: Callable[[], bool] | None = None) -> None:
        """Al arrancar Orbital, arma el mosaico y las listas con puesto en segundo plano: la primera vez que la TV o el
        iPhone abren Para ti ya está (antes esperaban el Top 10 de Netflix, unos 30 s). Y sus primeros pósters y logos,
        ya bajados y reducidos: la primera vez que se veía el mosaico, cada imagen se bajaba en ese momento."""
        self._busy = busy  # los momentos vencidos se renuevan desde /api/foryou/moment, tampoco con un juego abierto

        def run() -> None:
            items = self._safe(self.mosaic) or []
            # «Decide por mí» (4 dic 2026): sus sugerencias, una sola vez y si no hay un juego abierto (`busy`); luego se
            # renuevan solo cuando alguien lo abre. Lo ya guardado y vigente no se vuelve a pedir.
            time.sleep(DECIDE_WARM_DELAY)
            if not (busy and busy()):
                self._safe(lambda: self._decide_pool(None))
                self._safe(lambda: self.watched_ids())
            time.sleep(max(0, PREFETCH_DELAY - DECIDE_WARM_DELAY))
            # Las imágenes, con calma: al arrancar Orbital ya escanea la biblioteca y el arte, y todo junto hacía que la
            # interfaz tardara segundos en contestar.
            self._safe(lambda: self.prefetch_art(items))
            # Los momentos del Inicio (MO-A dinámico): con TMDB y tu Trakt, al último del calentamiento (no en el arranque, que
            # ya trae la biblioteca y el arte), guardados 24 h; nunca con un juego abierto.
            moments.refresh(self, busy)

        threading.Thread(target=run, daemon=True, name="foryou-warm").start()

    def prefetch_art(self, items: list[dict], limit: int = 60) -> int:
        """Baja y reduce los pósters (al ancho del mosaico) y los logos de las primeras piezas. Devuelve cuántas."""
        from .. import remote_art

        def one(item: dict) -> bool:
            ok = False
            url = item.get("image")
            if isinstance(url, str) and remote_art.allowed(url):
                ok = remote_art.sized(self.poster_source(url), 360) is not None  # POSTER_PX del mosaico (foryou-mosaic.js)
            imdb = item.get("meta_id")
            if isinstance(imdb, str) and str(item.get("logo") or "").startswith("https://images.metahub.space/logo/"):
                self.trimmed_logo(imdb)
            return ok

        return sum(pools.WARM.map(one, items[:limit], at_most=2))

    def _build_mosaic(self) -> dict:
        """De dónde sale el mosaico (lo que pide a internet; el acomodo de cada turno es `mosaic`): tus recomendaciones, tu
        watchlist, tus listas, tus series y tus juegos. Sin Trakt conectado: lo que dejaste a medias, más lo que está en
        tendencia (o lo popular en tus plataformas, o en Cinemeta si no hay claves). Cada lista con lo doble de lo que entra
        en un turno (`PER_SOURCE`): de ahí rota. {batches: [{source, top, items}], games, watched}."""
        sources: list[tuple[str, str | None]] = []
        if self.trakt.linked:
            sources = [("recs", "series"), ("recs", "movie"), ("watchlist", None), ("mine", None)]
            try:
                sources += [(f"list:{r['id']}", None) for r in self.cache.get("trakt:lists", MINE_TTL, self.trakt.lists, stale=True)[:3]]
            except SERVICE_ERRORS:
                pass
        else:
            sources = [("continue", None), ("mylist", None)]
            sources += [(a["id"], kind) for a in self.addon_catalogs() if a["addon"].lower() == TRAKT_ADDON
                        and a["title"] in ("Watchlist", "Recommendations") for kind in a["kinds"]]
            if self.trakt.configured:
                sources += [("trend", "series"), ("trend", "movie")]
            elif self.platforms():
                sources += [(brand, kind) for brand in self.platforms() for kind in ("series", "movie")]
            else:
                sources += [("cinemeta", "series"), ("cinemeta", "movie")]
        # El Top 10 de Netflix y lo más visto por plataforma: no dependen de Trakt ni de ninguna clave.
        sources += [("chart:netflix", "movie"), ("chart:netflix", "series")]
        sources += [(f"jw:{brand}", kind) for brand in JW_LIST_BRANDS for kind in ("movie", "series")]

        def fetch(source):
            try:
                return [series_only(i) for i in self.list_items(*source)[:PER_SOURCE * 2]]
            except (KeyError, *SERVICE_ERRORS) as exc:
                log.warning("Para ti: %s no respondió: %s", source[0], exc)
                return []

        batches = pools.SOURCES.map(fetch, sources, at_most=4)
        # El mosaico es de imágenes: sin arte, no entra. Y lleva más «Al azar» que la lista (hay lugar).
        games = [g for g in self.local_games(lucky=24) if not g["placeholder"]]
        return {"batches": [{"source": s[0], "top": is_top(s[0]), "items": b} for s, b in zip(sources, batches, strict=True)],
                "games": games, "watched": self.watched_ids(stale=True)}

    def overview(self) -> dict:
        lists = self.lists()
        turn = self.turn()
        mosaic = self.mosaic(turn)
        skipped = self.services.state.skipped(decide_api.SKIP_HOURS * 3600)
        paths = journey.routes(mosaic, turn["number"], self.impressions.fatigue(turn["start"]), blocked=skipped)
        return {"status": self.status(), "lists": lists, "mosaic": mosaic, "motor": self.motor_now(turn, lists), "paths": paths}

    def motor_now(self, turn: dict, lists: list[dict]) -> dict:
        """Lo que el iPhone conectado usa en vez de calcularlo solo (el turno es el de la TV cuando hay TV): el turno con el
        que se armó este mosaico ({number, start, ends, day, slot}, segundos), el día de tu calendario y la semilla de
        «Porque viste» elegida hoy, con la memoria de semillas (`seeds_used`: {imdb: día}). De lo que ya se armó: no pide nada."""
        now = self.impressions.clock()
        row = next((r for r in lists if r.get("id") == "because"), None)
        seed = ((row or {}).get("seed") or {}).get("meta_id")
        return {"turn": {k: turn[k] for k in ("number", "start", "ends", "day", "slot")},
                "day_number": motor.day_number(now, self.impressions.utc_offset),
                "because": {"seed": seed, "seeds_used": self.impressions.seeds_used()}}

    # --- ¿Qué vemos? (como el iPhone) -------------------------------------------------------------
    def _decide_pool(self, budget: float | None = DECIDE_POOL_BUDGET) -> list[dict]:
        """De dónde salen las propuestas: el mosaico, tus recomendaciones, tu watchlist y lo que es tendencia.

        Se guardan juntas en disco (`DECIDE_POOL_TTL`) y se sirven al instante, vencidas o no (se renuevan detrás): recién
        abierto Orbital, juntarlas tardaba ~8 s (4 dic 2026). Sin nada guardado, las cuatro se piden a la vez y a los
        `budget` s se contesta con las que llegaron; las otras terminan solas y quedan guardadas para la próxima."""
        if self.cache.peek(DECIDE_POOL_KEY) is not None:
            pool = self.cache.get(DECIDE_POOL_KEY, DECIDE_POOL_TTL, lambda: self._build_decide_pool(None), stale=True)
        else:
            pool = self._build_decide_pool(budget)
        hidden = self.services.state.dismissed()
        return [i for i in pool if i.get("key") not in hidden]

    def _build_decide_pool(self, budget: float | None) -> list[dict]:
        """Las cuatro fuentes a la vez. Completas, se guardan; con `budget` y alguna tarde, se contesta con lo que llegó (o,
        si no llegó nada, con la primera que llegue) y se guardan cuando lleguen todas."""
        parts = [self.mosaic, *(lambda list_id=list_id: self.list_items(list_id) for list_id in ("recs", "watchlist", "trend"))]

        def safe(part) -> list[dict]:
            try:
                items = part()
            except (KeyError, *SERVICE_ERRORS):
                return []
            return [i for i in items if i.get("meta_id")]  # sin ficha (juegos, entradas raras) no se puede proponer

        workers = ThreadPoolExecutor(max_workers=len(parts), thread_name_prefix="decide-reserva")
        futures = [workers.submit(safe, part) for part in parts]
        workers.shutdown(wait=False)  # los hilos se acaban solos al terminar su parte: nada se queda corriendo

        def joined(done) -> list[dict]:
            return [i for f in futures if f in done and not f.exception() for i in f.result()]

        done, pending = wait(futures, timeout=budget)
        if not pending:
            pool = joined(done)
            self.cache.put(DECIDE_POOL_KEY, pool)
            return pool

        def finish() -> None:
            wait(futures)
            self.cache.put(DECIDE_POOL_KEY, joined(set(futures)))

        threading.Thread(target=finish, name="decide-reserva-guardar", daemon=True).start()
        while not joined(done) and pending:  # nada todavía: la primera que llegue
            more, pending = wait(pending, return_when=FIRST_COMPLETED)
            done |= more
        log.info("Decide por mí: reserva a medias (%d de %d fuentes a los %.1f s)", len(done), len(futures), budget or 0)
        return joined(done)

    def _decide_details(self, items: list[dict]) -> dict[str, dict]:
        """Género, duración y calificación de lo que no los trae (Cinemeta, varios a la vez; se recuerda un día)."""
        def one(item: dict) -> tuple[str, dict]:
            imdb, kind = item["meta_id"], item["kind"]

            def load() -> dict:
                try:
                    meta = self.services.cinemeta.meta(kind, imdb, localized=False)
                except Exception:  # noqa: BLE001 - sin datos, se decide con lo que hay
                    return {}
                rating = meta.get("imdbRating")
                try:
                    score = float(rating) if rating not in (None, "") else None
                except (TypeError, ValueError):
                    score = None
                return {"genres": list(meta.get("genres") or meta.get("genre") or []),
                        "minutes": decide_api.episode_minutes(meta.get("runtime"), meta.get("videos"), series=kind == "series"),
                        "rating": score}
            return imdb, self.cache.get(f"decide:{imdb}", SLOW_TTL, load) or {}

        return dict(pools.DETAILS.map(one, items[:60], at_most=12))

    def _decide_letterboxd(self, imdb: str) -> float | None:
        """El promedio de Letterboxd de una película (0.5–5), el mismo que enseña su ficha. Se recuerda un mes en disco (el
        promedio de una película casi no se mueve; 3 dic 2026: la primera búsqueda con Letterboxd tardaba ~40 s)."""
        try:
            info = self.cache.get(f"letterboxd:info:{imdb}", decide_api.QUALITY_TTL, lambda: self.letterboxd.info(imdb) or {})
        except (letterboxd_api.LetterboxdError, *SERVICE_ERRORS):
            return None
        average = info.get("average") if isinstance(info, dict) else None
        return float(average) if isinstance(average, (int, float)) else None

    def _decide_tmdb(self, imdb: str, kind: str) -> tuple[float | None, int | None]:
        """La calificación y los votos de TMDB (lo que usan «Fama» y la calificación según TMDB); se recuerdan una semana."""
        if not self.tmdb.configured:
            return None, None
        try:
            stats = self.cache.get(f"decide:fame:{imdb}", decide_api.QUALITY_TTL // 4, lambda: self.tmdb.stats(imdb, kind) or {})
        except SERVICE_ERRORS:
            return None, None
        return stats.get("average"), stats.get("votes")

    def _decide_candidates(self, pool: list[dict], exclude: set[str], kind: str | None, *, letterboxd: float | None,
                           awards: list[str]) -> list[dict]:
        """Las que pueden cumplir sin preguntar nada (tipo, premios, Letterboxd solo películas), sin repetir: como mucho
        `QUALITY_MAX` (en el orden de la reserva: el mosaico primero)."""
        winners = {w["imdb"] for a in load_awards() if a["id"] in awards for w in a["winners"]} if awards else None
        seen: set[str] = set()
        out = []
        for item in pool:
            imdb = item.get("meta_id")
            if not imdb or imdb in exclude or imdb in seen or (kind and item.get("kind") != kind):
                continue
            if letterboxd and item.get("kind") != "movie":
                continue  # Letterboxd califica películas: con un mínimo, las series no salen (como el iPhone)
            if winners is not None and imdb not in winners:
                continue  # cualquiera de los premios elegidos (como el iPhone: `f.awards.contains { … }`)
            seen.add(imdb)
            out.append(item)
        return out[:decide_api.QUALITY_MAX]

    def _decide_check(self, item: dict, *, rating: float | None, sources: frozenset[str], letterboxd: float | None,
                      fame: str | None) -> bool:
        """¿Cumple «Qué tan buena»? Todo lo de un título junto (TMDB, Letterboxd y Cinemeta, solo lo que haga falta)."""
        imdb, series = item["meta_id"], item.get("kind") != "movie"
        tmdb: tuple[float | None, int | None] = (None, None)
        if fame or (rating and "tmdb" in sources):
            tmdb = self._decide_tmdb(imdb, item["kind"])
        if fame and not decide_api.fame_matches(fame, *tmdb, series=series):
            return False
        if letterboxd and (self._decide_letterboxd(imdb) or 0) < letterboxd:
            return False
        if not rating:
            return True
        # Con que cumpla una basta (como el iPhone): Trakt (viene en la lista), TMDB y, si hace falta, IMDb (Cinemeta).
        known = []
        if "trakt" in sources and isinstance(item.get("rating"), (int, float)):
            known.append(float(item["rating"]))
        if "tmdb" in sources and isinstance(tmdb[0], (int, float)):
            known.append(float(tmdb[0]))
        if "imdb" in sources and not any(r >= rating for r in known):
            known.append(self._decide_details([item]).get(imdb, {}).get("rating") or 0)
        return any(r >= rating for r in known)

    def _decide_quality(self, pool: list[dict], exclude: set[str], kind: str | None, *, rating: float | None,
                        letterboxd: float | None, fame: str | None, awards: list[str] | None = None,
                        sources: frozenset[str] = decide_api.DEFAULT_SOURCES, budget: float | None = None) -> list[dict]:
        """«Qué tan buena» (Fernando, 3 dic 2026: como el iPhone): la calificación según IMDb, Trakt o TMDB (con que cumpla
        una basta), Letterboxd (solo películas), «Fama» (TMDB) y los premios (cualquiera de los elegidos).

        Rápido aunque sea la primera vez (3 dic 2026: tardaba ~40 s): se revisan de `QUALITY_CHUNK` en `QUALITY_CHUNK`, todo
        lo de cada título a la vez; al juntar `QUALITY_ENOUGH` que cumplen, o al pasar `budget` segundos, se contesta con lo
        que hay, y lo que faltaba se termina de revisar en segundo plano (para «Otras tres» y la próxima vez)."""
        awards = [a for a in awards or [] if a]
        if not (rating or letterboxd or fame or awards):
            return pool
        candidates = self._decide_candidates(pool, exclude, kind, letterboxd=letterboxd, awards=awards)
        if not (rating or letterboxd or fame):
            return candidates  # solo premios: se sabe sin preguntar
        budget = decide_api.QUALITY_BUDGET if budget is None else budget

        def check(item: dict) -> bool:
            return self._decide_check(item, rating=rating, sources=sources, letterboxd=letterboxd, fame=fame)

        started = time.monotonic()
        # Un grupo propio, de vida corta: `QUALITY_CHUNK` a la vez y, al llegar al tope de tiempo, se contesta con las que ya
        # se saben aunque alguna página siga colgada (Letterboxd a veces tarda segundos; antes se esperaba hasta 15 s por
        # cada una). Las que faltan terminan solas y quedan en el caché para «Otras tres» y la próxima vez.
        workers = ThreadPoolExecutor(max_workers=decide_api.QUALITY_CHUNK, thread_name_prefix="decide-calidad")
        futures = {workers.submit(check, item): n for n, item in enumerate(candidates)}
        workers.shutdown(wait=False)
        passed: set[int] = set()
        checked = 0
        try:
            for future in as_completed(futures, timeout=budget):
                checked += 1
                if not future.exception() and future.result():
                    passed.add(futures[future])
                    if len(passed) >= decide_api.QUALITY_ENOUGH:
                        break
        except FuturesTimeout:
            pass
        out = [item for n, item in enumerate(candidates) if n in passed]
        log.info("Decide por mí · qué tan buena: %d de %d revisadas, %d cumplen, %.1f s", checked, len(candidates), len(out),
                 time.monotonic() - started)
        return out

    def decide_warm(self, *, letterboxd: bool = False, tmdb: bool = False, imdb: bool = False) -> bool:
        """Al elegir Letterboxd, Fama o una calificación en «Filtros» (como el iPhone: `fetchLetterboxdInBackground`) se
        empiezan a pedir en segundo plano, para que al cerrar el panel ya estén. Una sola a la vez y se acaba sola."""
        if not (letterboxd or tmdb or imdb):
            return False
        with self._decide_warm_lock:
            if self._decide_warming:
                return False
            self._decide_warming = True

        def run() -> None:
            try:
                exclude = set(self.services.state.skipped(decide_api.SKIP_HOURS * 3600)) | set(self.watched_ids(stale=True))
                items = self._decide_candidates(self._decide_pool(), exclude, None, letterboxd=None, awards=[])

                def one(item: dict) -> None:
                    if letterboxd and item.get("kind") == "movie":
                        self._decide_letterboxd(item["meta_id"])
                    if tmdb:
                        self._decide_tmdb(item["meta_id"], item["kind"])
                    if imdb:
                        self._decide_details([item])
                pools.DETAILS.map(one, items, at_most=decide_api.QUALITY_CHUNK // 2)
            except Exception:  # noqa: BLE001 - calentar no es indispensable
                log.debug("Decide por mí: no se pudo calentar", exc_info=True)
            finally:
                with self._decide_warm_lock:
                    self._decide_warming = False

        threading.Thread(target=run, name="decide-calentar", daemon=True).start()
        return True

    def decide(self, time_choice: str | None = None, mood: str | None = None, kind: str | None = None,
               genres: list[str] | None = None, include_watched: bool = False, now: datetime | None = None, *,
               rating: float | None = None, letterboxd: float | None = None, fame: str | None = None,
               awards: list[str] | None = None, sources: frozenset[str] = decide_api.DEFAULT_SOURCES) -> dict:
        """Tres propuestas (la primera es la elegida) con su porqué: duración y calificación de IMDb. Con «Qué tan buena»
        (calificación, Letterboxd, fama y premios), solo las que cumplen."""
        now = now or datetime.now().astimezone()
        # «Cualquier duración» (DE1 del iPhone, 13 nov 2026): no filtra; el tiempo de la hora solo ordena (lo que cabe, primero).
        anytime = time_choice == "any"
        # DT-A (Fernando, 7 dic 2026, como el iPhone): si el tiempo lo elegiste tú, no se propone lo que no cabe; si lo puso
        # la hora (o «Cualquier duración»), lo más cercano sí.
        chosen = time_choice in decide_api.TIMES
        time_choice = time_choice if chosen else decide_api.context_time(now)
        mood = mood if mood in decide_api.MOODS else None
        kind = kind if kind in ("movie", "series") else None
        stamp = now.timestamp()
        exclude = self.services.state.skipped(decide_api.SKIP_HOURS * 3600, now=stamp)
        # Lo que ya viste (Trakt) se pide a la par de la reserva: sin nada guardado, cada una tarda ~1-2 s.
        helper = ThreadPoolExecutor(max_workers=1, thread_name_prefix="decide-vistas")
        watched = helper.submit(lambda: [] if include_watched else self.watched_ids(stale=True))
        helper.shutdown(wait=False)
        fame = fame if fame in decide_api.FAMES else None
        awards = [a for a in awards or [] if a]
        sources = frozenset(sources) & decide_api.RATING_SOURCES or decide_api.DEFAULT_SOURCES
        if not self.tmdb.configured:  # sin su clave, TMDB no cuenta (en el iPhone, «TMDB (falta su clave)» va apagada)
            sources = sources - {"tmdb"} or decide_api.DEFAULT_SOURCES
        began = time.monotonic()
        reserve = self._decide_pool()
        away = self.platforms_away()  # FR-5 A: cada revuelto baja lo de fuera de tus plataformas (como el iPhone)
        exclude |= set(watched.result())
        partial = self.cache.peek(DECIDE_POOL_KEY) is None  # sin nada guardado: la reserva pudo llegar a medias
        while True:
            # Si juntar la reserva ya tardó, a «Qué tan buena» le queda menos: el total no pasa de ~8 s.
            budget = min(decide_api.QUALITY_BUDGET, max(2.0, decide_api.QUALITY_TOTAL - (time.monotonic() - began)))
            pool = self._decide_quality(reserve, exclude, kind, rating=rating, letterboxd=letterboxd, fame=fame,
                                        awards=awards, sources=sources, budget=budget)
            details: dict[str, dict] = {}
            if mood or genres or (time_choice != "long" and not anytime):
                missing = [i for i in pool if i.get("meta_id") not in exclude and (not i.get("genres") or not i.get("runtime"))]
                details = self._decide_details(missing)
            picks = decide_api.choose(pool, time=time_choice, mood=mood, kind=kind, genres=set(genres or ()),
                                      exclude=exclude, details=details, arrange=lambda order: motor.platforms_first(order, away),
                                      closest=not chosen)
            if picks or not partial:
                break
            # Con la reserva a medias no salió nada (con filtros, lo que llegó no cumplía): se espera a la completa.
            reserve, partial = self._decide_pool(None), False
        # DF (Fernando, 7 dic 2026, como el iPhone): nada cumple; cuántas abriría quitar cada filtro, con lo que ya hay.
        relax = [] if picks else decide_api.relaxations(pool, time=time_choice, chosen=chosen, mood=mood, genres=set(genres or ()),
                                                        exclude=exclude, details=details)
        details.update(self._decide_details([p for p in picks if p["meta_id"] not in details]))
        out = []
        for p in picks:
            d = details.get(p["meta_id"], {})
            minutes = p.get("runtime") or d.get("minutes")
            out.append({**p, "minutes": minutes, "imdb_rating": d.get("rating"), "genres": p.get("genres") or d.get("genres") or [],
                        "fits": anytime or decide_api.fits(minutes, time_choice)})  # ¿cabe? (si no, es de las más cortas)
        return {"time": "any" if anytime else time_choice, "mood": mood, "kind": kind, "picks": out, "relax": relax,
                "rating": rating, "letterboxd": letterboxd, "fame": fame, "awards": awards,
                "sources": sorted(sources)}

    def match_deck(self, mood: str | None = None, now: float | None = None, utc_offset: float | None = None) -> list[dict]:
        """«¿Qué vemos hoy?» (como el iPhone): tus propuestas sin repetir y sin lo que ya viste, del ánimo elegido, en un orden
        revuelto que cambia cada día (el mismo que el iPhone). Lo que descartas lo recuerda la interfaz (un mes)."""
        mood = mood if mood in decide_api.MOODS else None
        watched = set(self.watched_ids())
        seen: set[str] = set()
        pool = [i for i in self._decide_pool() if i.get("meta_id") and i["meta_id"] not in watched
                and not (i["meta_id"] in seen or seen.add(i["meta_id"]))]
        if mood:
            details = self._decide_details([i for i in pool if not i.get("genres")])
            pool = [{**i, "genres": i.get("genres") or details.get(i["meta_id"], {}).get("genres") or []} for i in pool]
            pool = [i for i in pool if decide_api.matches(i["genres"], mood, set())]
        day = local_day(now if now is not None else time.time(), utc_offset)
        return sorted(pool, key=lambda i: decide_api.fnv_order(day, i["meta_id"]))

    # --- Filtro avanzado (como el del iPhone, ola 3) ------------------------------------------------------------------
    FILTER_COUNTRIES = ("MX", "US", "GB", "KR", "JP", "ES", "FR")

    FILTER_DECADES = ("2020", "2010", "2000", "1990", "1980", "old")

    # Los minutos de cada «Tiempo», como el iPhone (`AdvancedFilter.runtime`): (película, capítulo de serie), cada uno (mín, máx).
    FILTER_LENGTHS = {"short": ((60, 95), (None, 30)), "regular": ((96, 130), (30, 50)), "long": ((131, None), (50, None))}

    @staticmethod
    def filter_genres(f: dict) -> list:
        """Los géneros elegidos (BA-G): la lista nueva `genres` o, de antes, un solo `genre`. Los que no existen, fuera."""
        slugs = f.get("genres") or ([f["genre"]] if f.get("genre") else [])
        out = []
        for slug in slugs:
            genre = tmdb_api.GENRE_BY_SLUG.get(slug)
            if genre and genre not in out:
                out.append(genre)
        return out

    def filter_params(self, kind: str, f: dict) -> dict | None:
        """Lo que pide TMDB para un filtro: {géneros (todos o cualquiera), década, calificación, fama, plataforma, país}. None
        si no puede haber nada (con «Todos», un género que no existe en series; una plataforma que no está en tu país)."""
        params: dict = {"sort_by": "popularity.desc"}
        chosen = self.filter_genres(f)
        if chosen:
            # BA-G (Fernando, 14 dic 2026: «que sea terror y comedia o terror o comedia»): «Todos» pide cada género a la vez
            # («,», como el iPhone) y «Cualquiera» uno u otro («|»). En series hay géneros que no existen (Terror, Romance…):
            # con «Todos» ninguna serie los tiene todos; con «Cualquiera» se piden solo los que sí hay.
            ids = [g.tv if kind == "series" else g.movie for g in chosen]
            if f.get("genres_mode") == "any":
                ids = [i for i in ids if i]
            elif not all(ids):
                return None
            if not ids:
                return None
            params["with_genres"] = ("|" if f.get("genres_mode") == "any" else ",").join(str(i) for i in sorted(set(ids)))
        date_field = "first_air_date" if kind == "series" else "primary_release_date"
        decade = f.get("decade")
        if decade == "old":
            params[f"{date_field}.lte"] = "1979-12-31"
        elif decade in self.FILTER_DECADES:
            params[f"{date_field}.gte"], params[f"{date_field}.lte"] = f"{decade}-01-01", f"{int(decade) + 9}-12-31"
        rating = f.get("rating")
        if rating in ("6", "7", "8"):
            params["vote_average.gte"], params["vote_count.gte"] = int(rating), 50
        fame = f.get("fame")
        if fame == "known":
            params["vote_count.gte"] = max(params.get("vote_count.gte", 0), 1000)
        elif fame == "hidden":
            params["vote_count.gte"], params["vote_count.lte"] = max(params.get("vote_count.gte", 0), 100), 1000
        platform = f.get("platform")
        if platform:
            found = self.platforms().get(platform)
            if not found:
                return None
            params.update(with_watch_providers=found["id"], watch_region=self.region,
                          with_watch_monetization_types="flatrate|free|ads")  # también lo gratis (ViX, Pluto TV), como el iPhone
        # «Tiempo» (PA3-A, como el iPhone): en películas lo filtra TMDB, desde 60 min para que «Cortita» no traiga
        # cortometrajes. En series TMDB casi no sabe cuánto dura el capítulo: se revisa después con su ficha (`filtered`).
        length = self.FILTER_LENGTHS.get(f.get("length") or "")
        if length and kind != "series":
            low, high = length[0]
            if low:
                params["with_runtime.gte"] = low
            if high:
                params["with_runtime.lte"] = high
        country = f.get("country")
        if country in self.FILTER_COUNTRIES:
            params["with_origin_country"] = country
        # Como el iPhone: nunca lo que aún no se estrena, sin relleno de TV (noticieros, realities, telenovelas, entrevistas;
        # lo infantil salvo Familia o Animación) y con un piso de votos para que no salgan rarezas de moda en otro país
        # (más bajo de un país donde se vota poco).
        params.setdefault(f"{date_field}.lte", date.today().isoformat())
        if params[f"{date_field}.lte"] > date.today().isoformat():
            params[f"{date_field}.lte"] = date.today().isoformat()
        if kind == "series":
            kids = any(g.slug in ("familia", "animacion") for g in chosen)
            filler = [10763, 10764, 10766, 10767] + ([] if kids else [10762])
            params["without_genres"] = ",".join(str(g) for g in sorted(filler))
        floor = (50 if kind == "series" else 100) // (5 if country and country not in ("US", "GB") else 1)
        params["vote_count.gte"] = max(params.get("vote_count.gte", 0), floor) if fame != "hidden" else params["vote_count.gte"]
        return params

    def filtered(self, kind: str, f: dict, count_only: bool = False) -> dict:
        """El filtro avanzado: {total, items} (sin items si solo cuenta). Sin clave de TMDB: TmdbError en palabras."""
        if not self.tmdb.configured:
            raise tmdb_api.TmdbError("El filtro avanzado usa TMDB: agrega su clave en Ajustes › Fuentes y claves.")
        kind = "series" if kind == "series" else "movie"
        params = self.filter_params(kind, f)
        if params is None:
            return {"total": 0, "items": []}
        key = "filter:" + kind + ":" + json.dumps(params, sort_keys=True)
        rows, total = self.cache.get(key, RECS_TTL, lambda: self.tmdb.discover_page(kind, **params))
        if count_only:
            return {"total": total}
        seen = set(self.watched_ids()) if f.get("unseen") == "hide" and self.trakt.linked else set()  # «Ocultar lo que ya vi»
        length = self.FILTER_LENGTHS.get(f.get("length") or "")
        low, high = length[1] if length and kind == "series" else (None, None)

        def keep(d: dict) -> bool:
            """Lo que ya viste fuera; en series, el capítulo cabe en el «Tiempo» (sin dato, se queda, como el iPhone)."""
            if d["imdb"] in seen:
                return False
            minutes = d.get("runtime")
            return not isinstance(minutes, int) or ((low is None or minutes >= low) and (high is None or minutes <= high))

        return {"total": total, "items": self._tmdb_items(rows, kind, "Con tu filtro", limit=20, keep=keep)}
