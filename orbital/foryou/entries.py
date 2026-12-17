"""Las entradas de recomendación que necesitan datos nuevos (plan del motor, 2 dic 2026), como el iPhone:

  * EN5 «Llega pronto»: los estrenos de cine de tu país (TMDB /movie/upcoming), con «Avísame» → «Te aviso ese día».
    El iPhone guarda sus avisos en el teléfono; la TV, en su estado (`coming_soon_reminders`), y ese día lo dice con un
    aviso en pantalla (`remind_due`, una vez por estreno).
  * EN6 «Para terminar la saga»: de lo último que viste (películas), una saga de TMDB a la que le falten 1 o 2
    (`Saga.pick` del iPhone): «N de M vistas», la que sigue en grande y las vistas en chico.

Funciones sobre la fachada `ForYou` (su caché, su TMDB, su región y lo que viste en Trakt), para no crecer la cadena.
"""

from __future__ import annotations

import logging
from datetime import date

from ..decide import SKIP_HOURS
from ..library.localize import logo_fits
from . import journey, moments, motor, rotation, weekly
from .base import METAHUB, SERVICE_ERRORS, SLOW_TTL

log = logging.getLogger("orbital.foryou")

COMING_LIMIT = 10  # los primeros diez, como ComingSoonModel
REMINDERS = "coming_soon_reminders"  # [{tmdb_id, title, release, told}] en el estado de la TV
SAGA_SEEDS = 4  # cuántas películas recientes se revisan (SagaModel)
SAGA_MISSING = (1, 2)  # solo si faltan una o dos
# La saga también se cansa (Fer, 8 dic 2026: «ya van varios días con la entrada de Beetlejuice»): si la que sigue lleva
# `SAGA_PATIENCE` días en pantalla sin que la abras, pasa a la siguiente saga empezada (o la fila no sale) y regresa cuando
# lleva `SAGA_REST` días sin salir.
SAGA_PATIENCE = 3 * 86400
SAGA_REST = 7 * 86400


def _reminders(foryou) -> list[dict]:
    rows = foryou.services.state.settings().get(REMINDERS) or []
    return [r for r in rows if isinstance(r, dict) and isinstance(r.get("tmdb_id"), int)]


def coming_soon(foryou, today: date | None = None) -> dict:
    """Los próximos estrenos (después de hoy), del más cercano al más lejano, con cuántos días faltan y si ya pediste aviso."""
    if not foryou.tmdb.configured:
        return {"items": []}
    today = today or date.today()
    try:
        rows = foryou.cache.get(f"tmdb:upcoming:{foryou.region}", SLOW_TTL, lambda: foryou.tmdb.upcoming(foryou.region), stale=True)
    except SERVICE_ERRORS as exc:
        log.info("Llega pronto: no pude leer los estrenos: %s", exc)
        return {"items": []}
    asked = {r["tmdb_id"] for r in _reminders(foryou)}
    items = []
    for row in sorted(rows, key=lambda r: r["release"]):
        try:
            day = date.fromisoformat(row["release"])
        except ValueError:
            continue
        if day > today:
            items.append({**row, "days": (day - today).days, "reminded": row["tmdb_id"] in asked})
    return {"items": [{**i, "imdb": _imdb_of(foryou, i["tmdb_id"])} for i in items[:COMING_LIMIT]]}


def not_out_yet(foryou, today: date | None = None) -> set[str]:
    """Lo que aún no se estrena (Fer, 8 dic 2026: Endgame, que vuelve a cines, salía en «Para esta noche»): solo sale en
    «Llega pronto». Los IMDb de los próximos estrenos que ya están en memoria (sin red)."""
    day = (today or date.today()).isoformat()
    cache = getattr(foryou, "cache", None)  # las fachadas de prueba de la banda no siempre la traen
    if cache is None:
        return set()
    rows = cache.peek(f"tmdb:upcoming:{foryou.region}") or []
    return {imdb for r in rows if str(r.get("release") or "") > day
            for imdb in [cache.peek(f"tmdb:imdb:movie:{r.get('tmdb_id')}")] if imdb}


def unreleased(item: dict, today: date | None = None) -> bool:
    """Un título con fecha de estreno después de hoy."""
    released = str(item.get("released") or item.get("release") or "")[:10]
    return len(released) == 10 and released > (today or date.today()).isoformat()


def _imdb_of(foryou, tmdb_id: int) -> str | None:
    """EN5: su IMDb, para que A, el clic o el toque abran su ficha (como `ComingSoonEntry` del iPhone). TMDB no siempre lo
    tiene todavía: sin él, el póster no abre nada y queda la campana."""
    try:
        return foryou.cache.get(f"tmdb:imdb:movie:{tmdb_id}", SLOW_TTL, lambda: foryou.tmdb.imdb_of("movie", tmdb_id) or "") or None
    except SERVICE_ERRORS as exc:
        log.info("Llega pronto: sin IMDb de %s: %s", tmdb_id, exc)
        return None


def remind(foryou, tmdb_id: int, title: str, release: str, on: bool) -> dict:
    """«Avísame» (on) o quitar el aviso: queda en el estado de la TV hasta que pasa el día."""
    rows = [r for r in _reminders(foryou) if r["tmdb_id"] != tmdb_id]
    if on:
        rows.append({"tmdb_id": int(tmdb_id), "title": str(title)[:200], "release": str(release)[:10], "told": False})
    foryou.services.state.set_setting(REMINDERS, rows or None)
    return {"tmdb_id": tmdb_id, "reminded": on}


def remind_due(foryou, today: date | None = None) -> list[dict]:
    """Los avisos de hoy que aún no se han dicho (se marcan dichos) y se olvidan los que ya pasaron."""
    day = (today or date.today()).isoformat()
    due, keep = [], []
    for r in _reminders(foryou):
        if r["release"] < day:
            continue
        if r["release"] == day and not r.get("told"):
            due.append(r)
            r = {**r, "told": True}
        keep.append(r)
    if due or len(keep) != len(_reminders(foryou)):
        foryou.services.state.set_setting(REMINDERS, keep or None)
    return due


def saga_tired(foryou, imdb: str) -> bool:
    """La que sigue de una saga ya cansó: lleva `SAGA_PATIENCE` en pantalla, nunca la abriste y salió hace menos de `SAGA_REST`."""
    found = getattr(foryou, "impressions", None)
    if found is None or not hasattr(found, "record"):
        return False
    record = found.record(imdb)
    if not record or record[3]:
        return False
    first, last = record[0], record[1]
    return last - first >= SAGA_PATIENCE and found.clock() - last < SAGA_REST


def saga(foryou, today: date | None = None, missing: tuple[int, ...] | None = SAGA_MISSING, skip: int | None = None) -> dict | None:
    """«Para terminar la saga»: la primera saga (de tus últimas películas) a la que le falten 1 o 2 de las ya estrenadas.
    None si no hay ninguna (la fila no sale). EN8 (BA-T2, VS-A): la banda de Para ti pide cualquiera empezada
    (`missing=None`: le falte una o varias), de preferencia otra que la del Inicio (`skip`)."""
    if not foryou.tmdb.configured:  # lo último que viste ya viene de Trakt: sin Trakt, no hay semillas
        return None
    # V14 (ronda 3): sin Trakt conectado no se dice cuánto llevas («Solo te falta una» junto a «Conecta Trakt para ver cuánto
    # llevas»): lo que quedara en caché de antes ya no cuenta.
    if not getattr(foryou.trakt, "linked", True):
        return None
    day = (today or date.today()).isoformat()
    recent = [s for s in foryou._recent_seeds() if s.get("kind") == "movie" and s.get("imdb")]
    watched = set(foryou.watched_ids()) | {s["imdb"] for s in recent}
    seen_sagas: set[int] = set()
    for seed in recent[:SAGA_SEEDS]:
        try:
            found = foryou.cache.get(f"saga:of:{seed['imdb']}", SLOW_TTL, lambda s=seed: foryou.tmdb.collection_of(s["imdb"]) or {})
            if not found or found["id"] in seen_sagas or found["id"] == skip:
                continue
            seen_sagas.add(found["id"])
            parts = foryou.cache.get(f"saga:parts:{found['id']}", SLOW_TTL, lambda f=found: foryou.tmdb.collection_parts(f["id"]))
            # Estrenada de verdad (la fecha, no el año): la que sale en unos días va en «Llega pronto», no aquí (PT-A, 11 dic 2026).
            released = [p for p in parts if p.get("release") and p["release"][:10] <= day]
            details = [foryou.cache.get(f"saga:part:{p['id']}", SLOW_TTL, lambda p=p: foryou.tmdb.details("movie", p["id"]))
                       for p in released]
        except SERVICE_ERRORS as exc:
            log.info("Saga: no pude leer la de %s: %s", seed.get("title"), exc)
            continue
        details = [d for d in details if d.get("imdb")]
        seen = [d for d in details if d["imdb"] in watched]
        left = [d for d in details if d["imdb"] not in watched]
        if not seen or not left or (missing is not None and len(left) not in missing):
            continue
        if saga_tired(foryou, left[0]["imdb"]):
            continue
        def part(d: dict) -> dict:
            return {"imdb": d["imdb"], "tmdb_id": d.get("tmdb_id"), "title": d["title"], "year": d.get("year"), "runtime": d.get("runtime"),
                    "poster": d.get("poster"), "backdrop": d.get("backdrop"), "seen": d["imdb"] in watched,
                    # El logo de metahub dice el nombre en inglés; el de TMDB ya viene en español: solo si dicen lo mismo.
                    # Si no, su logo de TMDB en tu idioma (o sin texto); None: el nombre en letra.
                    "logo": METAHUB.format(kind="logo", imdb=d["imdb"]) if d.get("english_title") and logo_fits(d["english_title"], d["title"])
                    else d.get("local_logo")}
        return {"id": found["id"], "name": found["name"], "total": len(details), "seen": len(seen),
                "next": part(left[0]), "parts": [part(d) for d in details]}
    return None


# EN8 «Para esta noche» (PV-A, Fernando, 3 dic 2026; como `ForYouBand.pick` del iPhone, 0b4cdc36): las tendencias que no
# salen ya en otra fila, elegidas por estado de ánimo: de los que tienen suficientes, uno distinto cada día.
BAND_COUNT = 5  # DS.Entrada.bandCount
BAND_AVOID = 12  # DS.Entrada.bandAvoid: de cada otra fila, los que se ven al abrirla (del mosaico, todo)
MOOD_MINIMUM = 3  # DS.Entrada.moodMinimum
SHORT_MINUTES = 90  # DS.Entrada.shortMinutes
# El orden es el del iPhone (`Mood.allCases`): el mismo día, el mismo ánimo en las dos.
MOODS = (
    ("laugh", "Para reír", lambda i: "comedy" in _genres(i)),
    ("scare", "De miedo", lambda i: "horror" in _genres(i)),
    ("short", "Cortas, de menos de hora y media", lambda i: i.get("kind") == "movie" and (i.get("runtime") or 10**6) <= SHORT_MINUTES),
    ("thrill", "De acción", lambda i: bool({"action", "thriller"} & _genres(i))),
)
# Las otras filas que ya enseñan títulos (Películas y series en la TV es el Inicio del iPhone; Para ti, el mosaico).
BAND_ELSEWHERE = (("recs", "movie"), ("recs", "series"), ("watchlist", None), ("mylist", None),
                  ("chart:netflix", "movie"), ("chart:netflix", "series"))


def _genres(item: dict) -> set[str]:
    return {str(g).lower() for g in item.get("genres") or []}


def _interleave(*lists: list[dict]) -> list[dict]:
    out: list[dict] = []
    for row in zip(*lists, strict=False):
        out += row
    for row in lists:
        out += row[min(len(x) for x in lists):]
    return out


def tonight(foryou, turn: dict | None = None) -> dict:
    """«Para esta noche»: {mood: {id, label} | None, items: [...]} (hasta `BAND_COUNT`). M1 acepta desde tres obras. Bajo un ánimo van
    solo títulos de ese ánimo (4 dic 2026: «De miedo» traía una comedia navideña de relleno): un ánimo sale solo si tiene
    `MOOD_MINIMUM` nuevos y `BAND_COUNT` en total (primero los nuevos, luego los que ya salen en otra fila). Sin ánimo, «Lo
    que todos están viendo»: lo que no se repite y, al final, lo que sí.

    Motor fresco (Fernando, 6 dic 2026): sin lo que ya viste (FR-6); el ánimo y los cinco cambian por turno (FR-3: mañana,
    tarde y noche, `motor.pick_mood`, nunca el mismo ánimo que el turno anterior si hay otro) y, dentro del ánimo, rotan con el
    cansancio de lo ya mostrado (`motor.band_items`), no siempre los primeros cinco. Tus plataformas (FR-5 A, 7 dic 2026):
    lo que se sabe que solo está fuera de ellas baja (`foryou.platforms_away`, de las listas de Para ti ya juntadas)."""
    def items(list_id: str, kind: str | None) -> list[dict]:
        try:
            return foryou.list_items(list_id, kind)
        except (KeyError, *SERVICE_ERRORS):
            return []

    source = _interleave(items("trend", "movie"), items("trend", "series"))
    if not source:  # sin Trakt: lo popular de Cinemeta, como el segundo estante del iPhone
        source = _interleave(items("cinemeta", "movie"), items("cinemeta", "series"))
    # El mosaico de Para ti se ve entero (va pasando solo): nada de él se repite en la banda.
    # Una sola llave por título (`motor.title_id`: su IMDb; sin él, la clave), la misma del mosaico y de las impresiones.
    taken = {motor.title_id(i) for i in foryou.mosaic() or []}
    other: list[dict] = []
    preferred: set[str] = set()
    for list_id, kind in BAND_ELSEWHERE:
        batch = items(list_id, kind)
        other.extend(batch)
        if list_id in ("recs", "watchlist", "mylist"):
            preferred.update(motor.title_id(i) for i in batch)
        taken |= {motor.title_id(i) for i in batch[:BAND_AVOID]}
    watched = foryou._watched_known()
    soon = not_out_yet(foryou)  # lo que no ha salido solo va en «Llega pronto»
    hidden = foryou.services.state.dismissed() if hasattr(foryou, "services") else set()
    skipped = foryou.services.state.skipped(SKIP_HOURS * 3600) if hasattr(foryou, "services") else set()
    blocked = set(watched) | soon | {motor.title_id(k) for k in hidden} | {motor.title_id(k) for k in skipped}
    all_ = [i for i in source if i.get("hero") and motor.title_id(i) not in blocked
            and not unreleased(i)]
    fresh = [i for i in all_ if motor.title_id(i) not in taken]
    moods = [m for m in MOODS if sum(1 for i in fresh if m[2](i)) >= MOOD_MINIMUM
             and sum(1 for i in all_ if m[2](i)) >= BAND_COUNT]
    turn = turn or foryou.turn()
    fatigue = foryou.impressions.fatigue(turn["start"])
    reserve = foryou._discovery() if hasattr(foryou, "_discovery") else []
    away = foryou.platforms_away()
    candidates = [i for i in source + other + reserve if not unreleased(i)]
    selection = journey.program(candidates, turn=turn["number"], blocked=blocked,
                                preferred=preferred, avoid=taken | away, fatigue=fatigue,
                                ranked={motor.title_id(i) for i in source + other if i.get("rank") or i in source},
                                limit=BAND_COUNT)
    if selection:
        return selection
    mood_id = motor.pick_mood([m[0] for m in moods], turn["number"])
    mood = next((m for m in moods if m[0] == mood_id), None)
    fits = [i for i in all_ if mood[2](i)] if mood else all_
    # FR-5 A (como el iPhone): lo que se sabe que solo está fuera de tus plataformas baja; el ánimo no lo mira.
    picked = motor.band_items(fits, taken, turn["number"], fatigue, BAND_COUNT, away=away)
    return {"mood": {"id": mood[0], "label": mood[1]} if mood else None, "items": picked}


# ME-A (Fernando, 7 dic 2026): los momentos del Inicio se arman solos con lo tuyo y rotan con el motor (`rotation.pick_moment`,
# la misma cuenta que el iPhone): uno por turno, nunca el del turno anterior y sin repetir uno en dos semanas mientras haya
# otro. Disney es un candidato más (sus películas las trae la interfaz, `core/moments.js`).
MOMENT_KEY = "momento:"  # la memoria de cada momento en las impresiones
MOMENT_SHOWN = 10
SIGHT_EYEBROW = "Las que nunca fallan"  # el porqué de Sight & Sound, el mismo de su lista (OE-A: opciones, no conteo)
BIRTH_YEAR = "birth_year"  # en el estado de la TV (opcional): «Lo que veías a los 15»


def _unseen(items: list[dict], watched: set[str]) -> list[list]:
    return [[e["imdb"], e.get("title") or "", e.get("year") or 0] for e in items
            if str(e.get("imdb") or "").startswith("tt") and e["imdb"] not in watched]


def moment(foryou, turn: dict | None = None, taken: set[str] | None = None) -> dict:
    """El momento del turno: {id, eyebrow?, heading?, titles?, progress?}. Disney va solo con su id. Con `taken` (Explorar: lo
    que ya enseñan las entradas de arriba), cada momento quita eso antes de recortar a `MOMENT_SHOWN`, y uno al que no le queda
    nada cede su lugar al siguiente (regla de Explorar, Fer, 8 dic 2026)."""
    turn = turn or weekly.turn_now()
    watched = set(foryou.watched_ids()) if foryou.trakt.linked else set()
    if taken:
        watched = watched | {motor.title_id(t) for t in taken}

    def items(list_id: str) -> list[dict]:
        try:
            return foryou._canon(list_id)
        except (*SERVICE_ERRORS, KeyError) as exc:
            log.info("Momento: no pude leer %s: %s", list_id, exc)
            return []

    found: dict[str, dict] = {"disney-childhood": {"id": "disney-childhood"}}
    sight = items("sight-sound")
    left = _unseen(sight, watched)
    if left:
        # OE-A (8 dic 2026): opciones, no conteo (lo que falta y el avance viven solo en Colecciones).
        found["sight-sound"] = {"id": "sight-sound", "eyebrow": SIGHT_EYEBROW, "heading": "Las mejores de la historia",
                                "titles": left[:MOMENT_SHOWN]}
    decade = rotation.decade_of(foryou.services.state.settings().get(BIRTH_YEAR))
    if decade is not None:
        pool = [t for t in _unseen(items("1001-peliculas"), watched) if decade <= int(t[2] or 0) < decade + 10]
        if pool:
            found["decade"] = {"id": "decade", "eyebrow": "Lo que veías a los 15", "heading": rotation.decade_label(decade),
                               "titles": pool[:MOMENT_SHOWN]}
    if rotation.sunday_afternoon(turn):
        cahiers = _unseen(items("cahiers"), watched)
        if cahiers:
            found["cahiers-sunday"] = {"id": "cahiers-sunday", "eyebrow": "Domingo de clásico", "heading": "Una de Cahiers",
                                       "titles": cahiers[:MOMENT_SHOWN]}
    # MO-A dinámico (7 dic 2026): los que la TV ya armó con TMDB y tu Trakt (`moments.py`, en el calentamiento) y alcanzan
    # (6 sin ver con póster y fondo, no más de la mitad vistos), con sus títulos por `band_items` y por año. De la caché.
    moments.refresh_later(foryou, foryou._busy)  # vencidos: se renuevan detrás, en un hilo que se acaba
    built = moments.turn_moments(foryou, turn, watched)
    found.update(built)
    candidates = rotation.eligible_moments(director="director" in found, sight_sound_left=len(left), decade="decade" in found,
                                           cahiers="cahiers-sunday" in found, turn=turn,
                                           extra=[i for i in built if i != "director"])
    ids = foryou.impressions.snapshot().get("ids") or {}
    records = {k.removeprefix(MOMENT_KEY): v for k, v in ids.items() if k.startswith(MOMENT_KEY)}
    # Disney va sin títulos (los pone la interfaz de Inicio); Explorar (`taken`) solo pinta momentos con títulos: ahí Disney
    # no cuenta como lleno, o el turno de Disney dejaba Explorar sin momento y, sin salir, nunca descansaba (11 dic 2026).
    filled = [k for k, m in found.items() if m.get("titles") or (m.get("titles") is None and taken is None)]
    pick = rotation.pick_moment(candidates, turn["number"], turn["start"], turn["previous_start"], records, filled)
    return {**found.get(pick or "", found["disney-childhood"]), "turn": {"number": turn["number"], "ends": turn["ends"]}}
