"""El motor fresco (Fernando, 6 dic 2026): qué abre cada entrada de recomendación, renovado sin repetir de más.

Funciones puras, O(n), sobre lo que ya está en caché: sin red, sin hilos y sin reloj propio (el momento llega como número).
La batería compartida `tests/fixtures/motor/*.json` las corre (`tests/test_motor_fixtures.py`); la copia Swift del iPhone
debe correr los mismos JSON (M-A, docs/producto/paridad-registro.md).

  * Turno (FR-3 B): el día del motor empieza a las 5:00 (la madrugada es de la noche anterior) y tiene tres franjas: mañana
    (5–12), tarde (12–19) y noche (19–5). El mosaico de Para ti y la banda se renuevan por turno; lo demás, una vez al día
    (el día de tu calendario, `day_number`, el mismo que `local_day` y que `ISODates.dayNumber` del iPhone).
  * Cansancio: lo que ya se te mostró (impresiones) pasa atrás. Nivel 0: nunca, o hace más de 7 días; 1: antes de ayer;
    2: en las 24 horas antes de este turno. Lo que se muestra dentro del turno no cambia nada hasta el siguiente (estable).
  * El mosaico (FR-2 A, FR-4 A, FR-6 A): sin lo que ya viste, Tops y tendencias a lo más el 30 % de sus videos y uno de cada
    cinco lugares es descubrimiento (lo nunca mostrado primero).
  * La banda «Para esta noche»: el ánimo cambia por turno (nunca el mismo que el turno anterior, si hay otro) y dentro del
    ánimo rota con el cansancio, no siempre los primeros cinco.
  * «Porque viste»: la semilla del día entre hasta 12, saltando las usadas los últimos 5 días.
  * Tus plataformas (FR-5 A): si marcaste las tuyas, lo que se sabe que solo está en otras baja, suave y sin subir nunca: en
    los Tops y el descubrimiento, lo de fuera solo se adelanta a lo de dentro si ya iba antes y a lo más en uno de cada tres
    lugares. Lo tuyo (tus listas, tu biblioteca, lo que dejaste a medias) nunca baja. Sin plataformas, todo igual que antes.
    La banda y «Decide por mí» usan la misma regla (`away_in`, `band_items(…, away)`, `platforms_first` sobre el revuelto).
"""

from __future__ import annotations

import re
from collections.abc import Callable, Iterable, Sequence

from ..decide import fnv_order

DAY = 86400
TURN_START = 5  # h: el día del motor empieza a las 5:00
TURNS = (("manana", 12), ("tarde", 19), ("noche", 29))  # (franja, hasta qué hora del día del motor)
TURN_NAMES = {"manana": "mañana", "tarde": "tarde", "noche": "noche"}

FATIGUE_RECENT = DAY  # nivel 2: en las 24 h antes de este turno
FATIGUE_OLD = 7 * DAY  # más de 7 días: como nuevo
TOP_TENTHS = 3  # FR-4 A: Tops y tendencias, a lo más 3 de cada 10 videos del mosaico (en enteros: `tops * 10 <= 3 * n`)
DISCOVERY_EVERY = 5  # FR-2 A: uno de cada cinco lugares
MOSAIC_MIN_VIDEOS = 24  # con poco de lo tuyo (sin Trakt), el tope cede hasta tener esto de videos (un muro de puros juegos no)
RANK_BUCKET = 8  # dentro del mismo cansancio, los mejores puestos de cada lista van primero (de 8 en 8)
SEEDS_MAX = 12  # «Porque viste»: entre hasta 12 semillas
SEED_REST_DAYS = 5  # sin repetir la de los últimos 5 días
AWAY_EVERY = 3  # FR-5 A: lo de fuera de tus plataformas, a lo más uno de cada tres lugares de su cola (mientras haya de lo otro)


# ---------------------------------------------------------------- el día y el turno
# La zona: un desfase fijo (segundos) o, en la TV, una función que da el desfase que rige en cada instante (la zona local, con
# su cambio de horario: `impressions._offset`). El turno es el de la TV cuando hay TV (`/api/foryou` lo manda).
Zone = float | Callable[[float], float]


def offset_at(zone: Zone, t: float) -> float:
    """El desfase (segundos) que rige en el instante `t`."""
    return float(zone(t)) if callable(zone) else float(zone)


def _instant(wall: float, zone: Zone) -> float:
    """El instante de una hora de pared local (segundos «como si fuera UTC»), con el desfase de ese instante: dos pasos
    bastan (5:00, 12:00 y 19:00 nunca caen en el hueco de un cambio de horario)."""
    guess = wall - offset_at(zone, wall)
    return wall - offset_at(zone, wall - offset_at(zone, guess))


def day_number(t: float, utc_offset: Zone) -> int:
    """El número de día de tu calendario (cambia a tu medianoche), con piso: `(t + desfase en t) // 86400`."""
    return int((t + offset_at(utc_offset, t)) // DAY)


def turn_of(t: float, zone: Zone) -> dict:
    """{day, slot, number, start, ends}: el día del motor (desde las 5:00), su franja, un número que sube de uno en uno con
    cada turno (`day * 3 + franja`), cuándo empezó y cuándo acaba (segundos, el mismo reloj que `t`). El desfase no es fijo:
    la hora de ahora usa el de `t` y el principio y el fin, el de su propio instante, así la noche en que cambia el horario
    empieza a las 19:00 de antes del cambio y acaba a las 5:00 de después."""
    local = t + offset_at(zone, t) - TURN_START * 3600
    day = int(local // DAY)
    hour = (local - day * DAY) / 3600 + TURN_START
    index = next(i for i, (_, until) in enumerate(TURNS) if hour < until)
    begins = (TURN_START, *(until for _, until in TURNS[:-1]))[index]
    start = _instant(day * DAY + begins * 3600, zone)
    ends = _instant(day * DAY + TURNS[index][1] * 3600, zone)
    return {"day": day, "slot": TURNS[index][0], "number": day * 3 + index, "start": start, "ends": ends}


# ---------------------------------------------------------------- el cansancio
def fatigue_level(record: list | None, turn_start: float) -> int:
    """El cansancio de un título al empezar el turno, de su registro [primera, última, veces, abierto, previa]: lo que se
    mostró dentro de este turno cuenta con la vez anterior (`previa`), así nada se reacomoda a media franja."""
    if not record:
        return 0
    last = record[1] if record[1] < turn_start else (record[4] if len(record) > 4 else 0)
    if not last:
        return 0
    age = turn_start - last
    return 2 if age <= FATIGUE_RECENT else 1 if age <= FATIGUE_OLD else 0


def fatigue_map(records: dict[str, list], turn_start: float) -> dict[str, int]:
    return {k: level for k, r in records.items() if (level := fatigue_level(r, turn_start))}


# ---------------------------------------------------------------- la llave de un título
_IMDB = re.compile(r"tt[0-9]{1,12}")


def title_id(item: dict | str) -> str:
    """Una sola llave por título en todo el motor (lo visto, lo descartado, `fits`, el cansancio y las impresiones): su IMDb
    («tt…»), de `meta_id`, `imdb` o de la clave («video:tt…», «movie:tt…»). Respaldo, solo si no tiene IMDb: la clave tal cual
    («game:12»). La misma regla en `core/impressions.js` (`titleId`) y en la copia Swift."""
    if isinstance(item, str):
        item = {"key": item}
    for raw in (item.get("meta_id"), item.get("imdb"), str(item.get("key") or "").rpartition(":")[2]):
        if raw and _IMDB.fullmatch(str(raw)):
            return str(raw)
    return str(item.get("key") or "")


def rotated(items: list[dict], turn: int, fatigue: dict[str, int], *, keep_rank: bool = True) -> list[dict]:
    """El orden de un turno: lo menos cansado primero; con el mismo cansancio, los mejores puestos (de 8 en 8), luego un
    revuelto que cambia cada turno (`fnv_order`: el `MatchDeckModel.hash` del iPhone sobre «día:id») y, al último, el lugar
    original (explícito: Swift no garantiza un orden estable)."""
    keyed = [((fatigue.get(title_id(i), 0), n // RANK_BUCKET if keep_rank else 0, fnv_order(turn, title_id(i)), n), i)
             for n, i in enumerate(items)]
    return [i for _, i in sorted(keyed, key=lambda pair: pair[0])]


# ---------------------------------------------------------------- tus plataformas (FR-5 A)
def brand_of(batch: dict) -> str:
    """La plataforma de una lista: su `brand`, o la de su id («chart:netflix», «jw:hbo» → «netflix», «hbo»). "" si no es de
    una plataforma."""
    brand = batch.get("brand")
    if isinstance(brand, str) and brand:
        return brand
    head, _, tail = str(batch.get("source") or "").partition(":")
    return tail if head in ("chart", "jw") and tail else ""


def known_platforms(batches: Iterable[dict], discovery: Iterable[dict] = ()) -> dict[str, set[str]]:
    """Dónde se sabe que está cada título ({title_id: {plataformas}}), de lo que ya está en las listas: el Top 10 o las
    tendencias de una plataforma (`brand_of`) y lo que trae su `brand` (lo nuevo de una plataforma). Lo que no sale en
    ninguna lista de plataforma no está: no se sabe dónde está."""
    where: dict[str, set[str]] = {}
    for b in batches:
        brand = brand_of(b)
        for i in b.get("items") or []:
            for found in (brand, i.get("brand")):
                if isinstance(found, str) and found:
                    where.setdefault(title_id(i), set()).add(found)
    for i in discovery:
        if isinstance(i.get("brand"), str) and i["brand"]:
            where.setdefault(title_id(i), set()).add(i["brand"])
    return where


def away_from(where: dict[str, set[str]], platforms: Iterable[str], keep: Iterable[str] = ()) -> set[str]:
    """Los títulos que se sabe que solo están fuera de tus plataformas (en alguna lista de plataforma, en ninguna tuya),
    menos `keep` (lo tuyo: siempre se puede ver). Sin plataformas marcadas, ninguno."""
    mine = set(platforms)
    if not mine:
        return set()
    keep = {title_id(k) for k in keep}
    return {k for k, brands in where.items() if brands and not brands & mine and k not in keep}


def away_in(batches: list[dict], platforms: Iterable[str]) -> set[str]:
    """Lo de fuera de tus plataformas según las listas que ya hay (`batches`, sin el descubrimiento): lo de las que no son
    Top (lo tuyo) nunca baja. La banda «Para esta noche» y «Decide por mí» lo usan con las listas de Para ti (FR-5 A,
    `plataformas-banda.json`; el `Motor.awayFrom(batches, platforms:)` del iPhone)."""
    return away_from(known_platforms(batches), platforms, keep=[i for b in batches if not b.get("top") for i in b.get("items") or []])


def platforms_first(items: list[dict], away: set[str] | frozenset[str]) -> list[dict]:
    """FR-5 A, suave: lo de fuera de tus plataformas baja sin desaparecer y nunca sube. Cada grupo en su orden; uno de fuera
    entra antes que el siguiente de dentro solo si ya iba antes que él y le toca su lugar (el último de cada `AWAY_EVERY`): así,
    donde casi todo es de fuera, lleva a lo más uno de cada tres, y donde es raro, se queda donde estaba o más atrás. Acabado
    lo de dentro, sigue lo de fuera. Sin `away`, la misma lista."""
    if not away:
        return items
    inside = [(n, i) for n, i in enumerate(items) if title_id(i) not in away]
    outside = [(n, i) for n, i in enumerate(items) if title_id(i) in away]
    out: list[dict] = []
    a = b = 0
    while a < len(inside) or b < len(outside):
        turn = len(out) % AWAY_EVERY == AWAY_EVERY - 1
        if b < len(outside) and (a >= len(inside) or (turn and outside[b][0] < inside[a][0])):
            out.append(outside[b][1])
            b += 1
        else:
            out.append(inside[a][1])
            a += 1
    return out


# ---------------------------------------------------------------- el mosaico
def arrange_mosaic(batches: list[dict], games: list[dict], *, turn: int, fatigue: dict[str, int], watched: Iterable[str] = (),
                   hidden: Iterable[str] = (), discovery: Sequence[dict] = (), size: int = 96, per_source: int = 16,
                   platforms: Iterable[str] = ()) -> list[dict]:
    """El mosaico de un turno. `batches`: [{source, top, items}] (lo tuyo y los Tops, cada una en su orden); `games`: tus
    juegos (ya elegidos); `discovery`: de dónde sale lo nuevo (crítica, joyas ocultas, nuevo en tus plataformas). `size`: cuántas
    piezas (la TV usa 96; no depende de la pantalla: la pantalla solo decide cuántas se ven a la vez). Todo se compara por
    `title_id` (lo visto, lo descartado y lo ya puesto): `watched` son IMDb y `hidden`, claves o IMDb. `platforms`: las tuyas
    (FR-5 A); en los Tops y el descubrimiento, lo que se sabe que solo está en otras baja (`platforms_first`)."""
    away = away_from(known_platforms(batches, discovery), platforms,
                     keep=[i for b in batches if not b.get("top") for i in b["items"]])
    watched = set(watched)
    hidden = {title_id(h) for h in hidden}
    seen: set[str] = set()

    def fits(item: dict) -> bool:
        key = title_id(item)
        return bool(key) and key not in hidden and key not in seen and key not in watched

    def take(items: list[dict]) -> list[dict]:
        return rotated([i for i in items if fits(i)], turn, fatigue)[:per_source]

    # Un título tuyo que también está en un Top (tu watchlist y el N.º 1 de Netflix) cuenta como Top para el 30 %: va primero
    # en esa cola (es de lo tuyo), pero no se cuela por fuera del tope.
    top_keys = {title_id(i) for b in batches if b.get("top") for i in b["items"]}
    mine = _interleave([take(b["items"]) for b in batches if not b.get("top")])
    queues = {"mine": iter([i for i in mine if title_id(i) not in top_keys]),
              "tops": iter(platforms_first([i for i in mine if title_id(i) in top_keys]
                                           + _interleave([take(b["items"]) for b in batches if b.get("top")]), away)),
              "fresh": iter(platforms_first(_fresh_first(rotated([i for i in discovery if fits(i)], turn, fatigue, keep_rank=False),
                                                         fatigue), away))}
    ahead: dict[str, dict | None] = {}

    def peek(name: str) -> dict | None:
        """La siguiente de esa cola que no haya salido ya (una misma película puede venir de dos listas)."""
        item = ahead.get(name)
        while item is None or title_id(item) in seen:
            item = next(queues[name], None)
            if item is None:
                break
        ahead[name] = item
        return item

    def pop(name: str) -> dict | None:
        item = peek(name)
        ahead[name] = None
        return item

    videos: list[dict] = []
    top_count = 0
    while len(videos) < size:
        slot, item, source = len(videos), None, ""
        if slot % DISCOVERY_EVERY == DISCOVERY_EVERY - 1 and peek("fresh") is not None:
            item, source = pop("fresh"), "fresh"
        else:
            # En enteros (sin 0.3 en coma flotante, igual en Swift): cabe un Top más si (tops + 1) * 10 <= 3 * (lugar + 1).
            room = (top_count + 1) * 10 <= TOP_TENTHS * (slot + 1)
            # Los Tops repartidos: entran cuando les toca (su 30 %), no todos al principio.
            if room and peek("tops") is not None and (peek("mine") is None or top_count * 10 < TOP_TENTHS * slot):
                source = "tops"
            else:
                source = next((n for n in ("mine", "fresh") if peek(n) is not None), "tops" if room else "")
            item = pop(source) if source else None
        if item is None:
            break
        top_count += source == "tops"
        seen.add(title_id(item))
        videos.append(item)
    # Con muy poco de lo tuyo (sin Trakt), el tope dejaría el mosaico sin videos: se completa con Tops hasta MOSAIC_MIN_VIDEOS.
    while len(videos) < MOSAIC_MIN_VIDEOS and (item := pop("tops")) is not None:
        seen.add(title_id(item))
        videos.append(item)
    return _mix(videos, [g for g in games if fits(g)], size)


def _fresh_first(items: list[dict], fatigue: dict[str, int]) -> list[dict]:
    """El descubrimiento: lo nunca mostrado antes que lo ya visto en pantalla."""
    return [i for i in items if not fatigue.get(title_id(i))] + [i for i in items if fatigue.get(title_id(i))]


def _mix(videos: list[dict], games: list[dict], size: int) -> list[dict]:
    """Tres videos por cada dos juegos, más o menos (lo que haya de cada uno), sin repetir."""
    out: list[dict] = []
    keys: set[str] = set()
    vi = gi = 0
    while len(out) < size and (vi < len(videos) or gi < len(games)):
        for pick, count in ((videos, 3), (games, 2)):
            for _ in range(count):
                n = vi if pick is videos else gi
                if n < len(pick):
                    if title_id(pick[n]) not in keys:
                        keys.add(title_id(pick[n]))
                        out.append(pick[n])
                    if pick is videos:
                        vi += 1
                    else:
                        gi += 1
    return out[:size]


def _interleave(batches: list[list[dict]]) -> list[dict]:
    out, i = [], 0
    while any(i < len(b) for b in batches):
        out += [b[i] for b in batches if i < len(b)]
        i += 1
    return out


# ---------------------------------------------------------------- la banda «Para esta noche»
def pick_mood(moods: list[str], turn: int) -> str | None:
    """El ánimo del turno, sin repetir el del turno anterior: los ánimos que alcanzan van en rondas (una ronda = uno de cada
    uno) y cada ronda en otro orden (FNV de la ronda); si una ronda empezaría con el último de la anterior, sus dos primeros
    se cambian. Con dos ánimos, se alternan. El mismo resultado en cualquier aparato, sin guardar nada."""
    if not moods:
        return None
    moods = sorted(moods)
    if len(moods) <= 2:
        return moods[turn % len(moods)]

    def round_of(n: int) -> list[str]:
        order = sorted(moods, key=lambda m: fnv_order(n, m))
        before = sorted(moods, key=lambda m: fnv_order(n - 1, m))[-1]  # el último de la anterior (un cambio no lo toca)
        return [order[1], order[0], *order[2:]] if order[0] == before else order

    return round_of(turn // len(moods))[turn % len(moods)]


def band_items(fits: list[dict], taken: Iterable[str], turn: int, fatigue: dict[str, int], count: int,
               away: set[str] | frozenset[str] = frozenset()) -> list[dict]:
    """Los de la banda: primero lo que no sale en otra fila (`taken`, por `title_id`), cada grupo en el orden del turno (con
    el cansancio). `away` (FR-5 A): lo que se sabe que solo está fuera de tus plataformas baja con `platforms_first` antes de
    cortar; vacío, la banda de siempre."""
    taken = {title_id(k) for k in taken}
    fresh = rotated([i for i in fits if title_id(i) not in taken], turn, fatigue, keep_rank=False)
    rest = rotated([i for i in fits if title_id(i) in taken], turn, fatigue, keep_rank=False)
    return platforms_first(fresh + rest, away)[:count]


# ---------------------------------------------------------------- «Porque viste»
def pick_seed(seeds: list[dict], day: int, used: dict[str, int], has_related: Callable[[dict], bool] = lambda s: True) -> dict | None:
    """La semilla del día entre tus últimas `SEEDS_MAX`: la primera del revuelto del día que no se usó los últimos
    `SEED_REST_DAYS` días (`used`: {imdb: día en que se usó}) y que tenga relacionados. Si todas se usaron, la que más tiempo
    lleva sin usarse."""
    pool = [s for s in seeds[:SEEDS_MAX] if s.get("imdb")]
    if not pool:
        return None
    # Desempates explícitos (Swift no garantiza un orden estable): el lugar en tu lista va al último.
    order = [s for _, _, s in sorted(((fnv_order(day, s["imdb"]), n, s) for n, s in enumerate(pool)), key=lambda x: x[:2])]
    rested = [s for s in order if day - used.get(s["imdb"], -10**6) > SEED_REST_DAYS or used.get(s["imdb"]) == day]
    tired = [s for _, _, s in sorted(((used.get(s["imdb"], 0), n, s) for n, s in enumerate(order) if s not in rested),
                                    key=lambda x: x[:2])]
    return next((s for s in rested + tired if has_related(s)), order[0])


# ---------------------------------------------------------------- el momento del Inicio (MO-A dinámico)
MOMENT_MIN = 6  # un momento sale con al menos 6 títulos con póster y fondo que no hayas visto
MOMENT_COUNT = 10  # los que lleva su fila
MOMENT_REST_TURNS = 14 * len(TURNS)  # un momento que se mostró no vuelve en 14 días (42 turnos)
MOMENT_PREFIX = "moment:"  # su llave en las impresiones: «moment:<id>», junto a sus títulos (entrada «moment»)
MOMENT_FALLBACK = "disney-childhood"  # sin candidatos (sin red, sin TMDB): el de siempre, «Tu infancia · Los clásicos de Disney»


def moment_titles(titles: list[dict]) -> list[dict]:
    """Los títulos de un momento que pueden salir: con IMDb, póster y fondo (`image` y `hero`)."""
    return [t for t in titles if title_id(t).startswith("tt") and t.get("image") and t.get("hero")]


def moment_fits(titles: list[dict], watched: Iterable[str]) -> bool:
    """¿Alcanza el momento? Con arte, al menos `MOMENT_MIN` que no hayas visto (lo visto no sale) y, de todos los que tienen
    arte, no más de la mitad ya vistos (si ya viste casi todo, no es un momento para ti)."""
    watched = set(watched)
    art = moment_titles(titles)
    seen = sum(1 for t in art if title_id(t) in watched)
    return len(art) - seen >= MOMENT_MIN and seen * 2 <= len(art)


def moments_used(records: dict[str, list], turn_start: float, zone: Zone) -> dict[str, int]:
    """{id del momento: turno en que se mostró por última vez antes de este}, de las impresiones (`moment:<id>`). Lo que se
    mostró dentro de este turno cuenta con la vez anterior (`previa`, como el cansancio): así el del turno no se cambia solo
    por haberse visto."""
    used: dict[str, int] = {}
    for key, record in records.items():
        if not key.startswith(MOMENT_PREFIX) or not record:
            continue
        last = record[1] if record[1] < turn_start else (record[4] if len(record) > 4 else 0)
        if last:
            used[key[len(MOMENT_PREFIX):]] = turn_of(last, zone)["number"]
    return used


def _round(ids: list[str], n: int) -> list[str]:
    """La ronda `n` de una lista ya ordenada (como `pick_mood`): el revuelto FNV de la ronda; si empezaría con el último de
    la ronda anterior, sus dos primeros se cambian."""
    order = sorted(ids, key=lambda i: fnv_order(n, i))
    before = sorted(ids, key=lambda i: fnv_order(n - 1, i))[-1]
    return [order[1], order[0], *order[2:]] if len(order) > 1 and order[0] == before else order


def pick_moment(ids: list[str], turn: int, used: dict[str, int]) -> str | None:
    """El momento del turno entre los que alcanzan (`ids`), como `pick_mood`: en rondas (una ronda = uno de cada uno, cada
    ronda en otro revuelto FNV), así sin nada guardado tampoco se repite el del turno anterior. Desde el lugar del turno en
    su ronda, el primero que no se mostró los últimos `MOMENT_REST_TURNS` turnos (`used`: {id: turno}; un turno igual o
    posterior a este no cuenta). Si todos se mostraron, el que lleva más sin mostrarse, nunca el del turno anterior si hay
    otro. None sin ninguno (el respaldo, `MOMENT_FALLBACK`)."""
    if not ids:
        return None
    ids = sorted(set(ids))
    before = {k: n for k, n in used.items() if n < turn}
    order = _round(ids, turn // len(ids))
    at = turn % len(ids)
    order = order[at:] + order[:at]
    rested = [i for i in order if i not in before or turn - before[i] > MOMENT_REST_TURNS]
    if rested:
        return rested[0]
    tired = sorted(order, key=lambda i: (before[i], order.index(i)))
    return next((i for i in tired if before[i] != turn - 1), tired[0])

def moment_items(titles: list[dict], watched: Iterable[str], turn: int, fatigue: dict[str, int],
                 away: set[str] | frozenset[str] = frozenset()) -> list[dict]:
    """Los de la fila del momento: los que tienen arte y no viste, elegidos como la banda (`band_items`: el cansancio, el
    revuelto del turno y FR-5 A) y puestos por año (el momento se lee de izquierda a derecha, como su rango de años;
    desempate: su lugar original)."""
    watched = set(watched)
    fits = [t for t in moment_titles(titles) if title_id(t) not in watched]
    picked = band_items(fits, (), turn, fatigue, MOMENT_COUNT, away)
    place = {id(t): n for n, t in enumerate(fits)}
    return sorted(picked, key=lambda t: (t.get("year") or 0, place[id(t)]))
