"""Arma las entradas de la batería compartida del motor fresco (`tests/fixtures/motor/*.json`, M-A) y la de la banda de la TV
(`tests/fixtures/motor-tv/tonight.json`, distinta a propósito). Lo esperado lo llena la prueba:

    python scripts/motor_fixtures.py
    ORBITAL_UPDATE_MOTOR=1 pytest tests/test_motor_fixtures.py tests/test_motor_tonight.py

Cada turno sale de `motor.turn_of` con la zona del caso (nada escrito a mano), así `turn.number` y `turn.start` son del mismo
turno. Regenerar es un cambio a propósito: se avisa a la sesión del iPhone (la copia Swift corre los mismos JSON).
"""

from __future__ import annotations

import json
import sys
from datetime import UTC, datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from orbital.foryou import motor  # noqa: E402

OUT = ROOT / "tests" / "fixtures" / "motor"
OUT_TV = ROOT / "tests" / "fixtures" / "motor-tv"

# ---------------------------------------------------------------- las zonas de los casos (escritas en el JSON)
# {id, changes: [[desde, desfase], …]}: el desfase que rige desde cada instante (el primero, desde siempre). La copia Swift puede
# usar la tabla o `TimeZone(identifier: id)`: dan lo mismo en esos instantes.
MEXICO = {"id": "America/Mexico_City", "changes": [[0, -21600]]}  # sin horario de verano desde 2022
MADRID = {"id": "Europe/Madrid", "changes": [[0, 3600]]}  # en diciembre
LA_SPRING = 1_772_964_000  # 2026-03-08 2:00 PST → 3:00 PDT
LA_FALL = 1_793_523_600  # 2026-11-01 2:00 PDT → 1:00 PST
LOS_ANGELES = {"id": "America/Los_Angeles", "changes": [[0, -28800], [LA_SPRING, -25200], [LA_FALL, -28800]]}


def offset_fn(zone: dict):
    changes = zone["changes"]
    return lambda t: float(next(off for since, off in reversed(changes) if t >= since or since == changes[0][0]))


def at(zone: dict, y: int, mo: int, d: int, h: int, mi: int = 0) -> float:
    """El instante de una hora local en esa zona (con el desfase que rige en ella)."""
    wall = datetime(y, mo, d, h, mi, tzinfo=UTC).timestamp()
    return motor._instant(wall, offset_fn(zone))


def turn(zone: dict, t: float) -> dict:
    found = motor.turn_of(t, offset_fn(zone))
    return {"number": found["number"], "start": found["start"]}


FORMAT = {
    "t": "segundos desde 1970 (Double en Swift); `start` y `ends` también",
    "utc_offset": "el desfase en segundos que rige en ese `t` (no una zona): el número de día es floor((t + utc_offset) / 86400)",
    "zone": "la zona del caso: {id (IANA), changes: [[desde, desfase], …]}; el turno usa el desfase de cada instante (su "
            "principio y su fin, el de su propio instante: la noche del cambio de horario empieza con el de antes)",
    "turn": "{number, start}: number = día del motor × 3 + franja (mañana 0, tarde 1, noche 2), día del motor = "
            "floor((t + desfase − 5 h) / 86400); siempre sale de turn_of real",
    "hash": "fnv_order(n, id) = FNV-1a de 64 bits sobre los bytes UTF-8 de f\"{n}:{id}\" (n en decimal, con «-» si es "
            "negativo) con la mezcla final x ^= x >> 33; x *= 0xff51afd7ed558ccd; x ^= x >> 33: el MatchDeckModel.hash "
            "del iPhone (no ChannelSchedule.fnv)",
    "moods": "ids de la TV (laugh, scare, short, thrill), ordenados por sus bytes antes de usarlos",
    "id": "una sola llave por título: su IMDb (meta_id, imdb o la clave «video:tt…»); sin IMDb, la clave tal cual",
    "ties": "todo orden desempata al último por el lugar original (explícito: Swift no garantiza un orden estable)",
    "top_cap": "en enteros: cabe un Top más si (tops + 1) × 10 <= 3 × (lugar + 1)",
    "size": "cuántas piezas lleva el mosaico; no depende de la pantalla (la TV usa 96; la pantalla solo decide cuántas se ven)",
    "impressions": "{id: [primera, última, veces, abierto, previa]} en segundos",
    "expected": "igualdad exacta: mismas listas en el mismo orden",
}


# FR-5 A: solo en plataformas.json (los otros JSON no cambian).
PLATFORMS_FORMAT = {
    "platforms": "FR-5 A: las marcas de tus plataformas («netflix», «disney», «hbo», «prime», «appletv», «paramount», "
                 "«crunchyroll»); vacía, ninguna (todo como antes). Dónde está un título: la marca de su lista (`brand`, o "
                 "«chart:<marca>» y «jw:<marca>» en `source`) y la `brand` del título; lo de fuera = en alguna lista de "
                 "plataforma y en ninguna tuya, sin contar lo que sale en una lista tuya (`top: false`)",
    "away_every": "platforms_first: en los Tops y el descubrimiento, cada grupo (dentro, fuera) en su orden; el siguiente de "
                  "fuera entra antes que el siguiente de dentro solo si su lugar original es menor y el lugar de salida es "
                  "el 3.º de cada 3 (len(salida) % 3 == 2); sin nada de dentro, sigue lo de fuera",
}


def dump(path: Path, what: str, cases: list[dict], extra: dict | None = None) -> None:
    old = {}
    if path.exists():
        old = {c["name"]: c.get("expected") for c in json.loads(path.read_text(encoding="utf-8"))["cases"]}
    for c in cases:
        c["expected"] = old.get(c["name"])
    path.parent.mkdir(parents=True, exist_ok=True)
    data = {"about": {"what": what, "format": {**FORMAT, **(extra or {})}}, "cases": cases}
    path.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


# ---------------------------------------------------------------- turno
def turn_case(name: str, zone: dict, t: float) -> dict:
    return {"name": name, "input": {"t": t, "utc_offset": offset_fn(zone)(t), "zone": zone}}


cases = [turn_case(label, MEXICO, at(MEXICO, 2026, 12, d, h, mi)) for label, d, h, mi in [
    ("4:59 de la madrugada es la noche de ayer", 6, 4, 59), ("5:00 empieza la mañana", 6, 5, 0),
    ("11:59 sigue la mañana", 6, 11, 59), ("12:00 empieza la tarde", 6, 12, 0), ("18:59 sigue la tarde", 6, 18, 59),
    ("19:00 empieza la noche", 6, 19, 0), ("23:59 noche", 6, 23, 59),
    ("0:30 sigue la noche de ayer; el día del calendario ya cambió", 7, 0, 30)]]
cases += [
    turn_case("Madrid (+1), 13:00", MADRID, at(MADRID, 2026, 12, 6, 13)),
    turn_case("cambio de horario (Los Ángeles, se adelanta): a las 4:00 la noche empezó a las 19:00 de antes del cambio",
              LOS_ANGELES, LA_SPRING + 3600),
    turn_case("cambio de horario (Los Ángeles, se adelanta): la mañana después empieza a las 5:00 nuevas",
              LOS_ANGELES, LA_SPRING + 3 * 3600),
    turn_case("cambio de horario (Los Ángeles, se atrasa): la 1:30 repetida sigue en la noche que empezó antes del cambio",
              LOS_ANGELES, LA_FALL + 1800),
]
dump(OUT / "turno.json", "El número de día de tu calendario (cambia a medianoche) y el turno del motor (desde las 5:00: "
     "mañana 5–12, tarde 12–19, noche 19–5): turn = día del motor × 3 + franja; turn_start y turn_ends en segundos, con el "
     "desfase de cada instante (zone).", cases)

# ---------------------------------------------------------------- semilla
seeds = [{"imdb": f"tt{100 + n}", "kind": "movie" if n % 2 else "series", "title": f"Semilla {n}"} for n in range(14)]
all_ids = [s["imdb"] for s in seeds]
day = motor.day_number(at(MEXICO, 2026, 12, 6, 20), offset_fn(MEXICO))
cases = [
    {"name": "sin nada usado", "input": {"seeds": seeds, "day": day, "used": {}, "with_related": all_ids}},
    {"name": "lo usado los últimos 5 días no se repite (la primera del día se usó antier)", "input": {"seeds": seeds, "day": day,
     "used": {"tt111": day - 2, "tt100": day - 5}, "with_related": all_ids}},
    {"name": "la de hoy se queda todo el día", "input": {"seeds": seeds, "day": day, "used": {"tt111": day - 2, "tt100": day},
                                                          "with_related": all_ids}},
    {"name": "usada hace 6 días ya puede volver", "input": {"seeds": seeds, "day": day, "used": {"tt111": day - 6}, "with_related": all_ids}},
    {"name": "todas usadas: la que lleva más sin usarse", "input": {"seeds": seeds[:4], "day": day,
     "used": {"tt100": day - 1, "tt101": day - 3, "tt102": day - 2, "tt103": day - 4}, "with_related": all_ids}},
    {"name": "todas usadas el mismo día: desempata el lugar en el revuelto", "input": {"seeds": seeds[:4], "day": day,
     "used": {"tt100": day - 2, "tt101": day - 2, "tt102": day - 2, "tt103": day - 2}, "with_related": all_ids}},
    {"name": "sin relacionados se salta", "input": {"seeds": seeds, "day": day, "used": {}, "with_related": all_ids[5:6]}},
    {"name": "solo cuentan las primeras 12", "input": {"seeds": seeds, "day": day, "used": {}, "with_related": all_ids[12:]}},
]
dump(OUT / "semilla.json", "«Porque viste» (pick_seed): la semilla del día entre tus últimas 12, la primera del revuelto FNV del "
     "día que no se usó los últimos 5 días (`used`: {imdb: día}) y que tenga relacionados; si todas se usaron, la que lleva "
     "más sin usarse (desempate: su lugar en el revuelto).", cases)

# ---------------------------------------------------------------- banda: solo pick_mood + band_items (la parte compartida)
night = at(MEXICO, 2026, 12, 6, 20)
t_night = turn(MEXICO, night)
t_next = turn(MEXICO, at(MEXICO, 2026, 12, 7, 6))
assert t_next["number"] == t_night["number"] + 1


def t(n, genres, kind="movie", runtime=120):
    return {"key": f"video:tt{5000 + n}", "meta_id": f"tt{5000 + n}", "kind": kind, "title": f"T{n}", "hero": f"h{n}",
            "genres": genres, "runtime": runtime}


fits = [t(n, ["comedy"]) for n in range(9)]
yesterday = t_night["start"] - 20 * 3600
cases = [
    {"name": "cuatro ánimos, doce turnos seguidos: nunca el mismo que el anterior",
     "input": {"moods": ["thrill", "laugh", "short", "scare"], "turns": list(range(t_night["number"], t_night["number"] + 12))}},
    {"name": "dos ánimos se alternan", "input": {"moods": ["scare", "laugh"], "turns": list(range(t_night["number"], t_night["number"] + 4))}},
    {"name": "un ánimo", "input": {"moods": ["short"], "turns": [t_night["number"], t_night["number"] + 1]}},
    {"name": "sin ánimos", "input": {"moods": [], "turns": [t_night["number"]]}},
    {"name": "los cinco de un turno: primero lo que no sale en otra fila",
     "input": {"fits": fits, "taken": ["video:tt5000", "tt5001"], "impressions": {}, "turn": t_night, "count": 5}},
    {"name": "el turno siguiente, otros cinco", "input": {"fits": fits, "taken": ["video:tt5000", "tt5001"], "impressions": {},
                                                          "turn": t_next, "count": 5}},
    {"name": "lo mostrado ayer pasa atrás", "input": {"fits": fits, "taken": [], "turn": t_night, "count": 5,
     "impressions": {f"tt{5000 + n}": [yesterday, yesterday, 1, 0, 0] for n in range(5)}}},
    {"name": "lo mostrado en este turno no reacomoda nada", "input": {"fits": fits, "taken": [], "turn": t_night, "count": 5,
     "impressions": {f"tt{5000 + n}": [night - 600, night - 60, 2, 0, 0] for n in range(5)}}},
]
dump(OUT / "banda.json", "«Para esta noche», la parte compartida: el ánimo de cada turno (pick_mood: rondas FNV, nunca el del "
     "turno anterior si hay otro) y los de la banda (band_items: primero lo que no sale en otra fila, `taken`, y cada grupo por "
     "cansancio y revuelto del turno). Qué ánimos alcanzan y el filtro del arte (entries.tonight) son de la TV, distintos a "
     "propósito: tests/fixtures/motor-tv/tonight.json.", cases)

# ---------------------------------------------------------------- la banda de la TV (entries.tonight): distinta a propósito
trend = [t(n, ["comedy"]) for n in range(8)] + [t(10 + n, ["horror"]) for n in range(8)] + \
    [t(20 + n, ["action"], "series") for n in range(6)] + [t(30 + n, ["drama"], runtime=85) for n in range(6)]
base = {"trend": trend, "elsewhere": [trend[0], trend[10]], "mosaic": [trend[1]], "watched": [], "impressions": {}, "turn": t_night}
shown_before = [x["meta_id"] for x in trend[16:21]]
cases = [
    {"name": "un turno", "input": base},
    {"name": "el turno siguiente, otro ánimo", "input": {**base, "turn": t_next}},
    {"name": "sin lo que ya viste", "input": {**base, "watched": [x["meta_id"] for x in trend[:20:3]]}},
    {"name": "lo mostrado ayer pasa atrás", "input": {**base, "impressions": {i: [yesterday, yesterday, 1, 0, 0] for i in shown_before}}},
    {"name": "sin ánimo que alcance: lo que todos están viendo", "input": {**base, "trend": trend[:2] + trend[10:12] + trend[30:31]}},
]
dump(OUT_TV / "tonight.json", "Solo de la TV (distinto a propósito): entries.tonight completo, con MOODS, MOOD_MINIMUM, "
     "BAND_COUNT, BAND_AVOID y el filtro del arte (hero). La parte compartida con el iPhone es motor/banda.json.", cases)


# ---------------------------------------------------------------- mosaico
def v(n, src, meta=True):
    item = {"key": f"video:tt{n}", "kind": "movie", "title": f"{src} {n}"}
    return {**item, "meta_id": f"tt{n}"} if meta else item


def batches_of(scale: int = 1) -> list[dict]:
    return [{"source": "recs", "top": False, "items": [v(1000 + n, "recs") for n in range(16 * scale)]},
            {"source": "watchlist", "top": False, "items": [v(2000 + n, "watchlist") for n in range(10 * scale)]},
            {"source": "list:1", "top": False, "items": [v(3000 + n, "lista") for n in range(6 * scale)]},
            {"source": "chart:netflix", "top": True, "items": [v(4000 + n, "top") for n in range(10 * scale)]},
            {"source": "jw:hbo", "top": True, "items": [v(4100 + n, "jw") for n in range(10 * scale)]},
            {"source": "jw:disney", "top": True, "items": [v(4200 + n, "jw") for n in range(10 * scale)] + [v(1003, "repetida")]}]


games = [{"key": f"game:{n}", "kind": "game", "title": f"Juego {n}"} for n in range(12)]
# Descubrimiento: dos sin meta_id (solo la clave «video:tt…»): cansan igual (una sola llave por título).
discovery = [v(6000 + n, "descubrimiento", meta=n not in (1, 2)) for n in range(8)]
base = {"batches": batches_of(), "games": games, "discovery": discovery, "watched": [], "hidden": [], "impressions": {},
        "turn": t_night, "size": 40, "per_source": 8}
cases = [
    {"name": "con Trakt: lo tuyo, Tops a lo más 30 % y descubrimiento", "input": base},
    {"name": "el turno siguiente, con lo de antes ya mostrado", "input": {**base, "turn": t_next,
     "impressions": {f"tt{n}": [yesterday, yesterday, 1, 0, 0] for n in [*range(1000, 1008), 6001, 6002]}}},
    {"name": "sin lo visto ni lo descartado", "input": {**base, "watched": ["tt1000", "tt2001", "tt4000", "tt6001"],
                                                         "hidden": ["video:tt1001", "game:0", "tt6002"]}},
    {"name": "sin Trakt: pocas tuyas, el tope cede hasta 24 videos", "input": {**base, "batches": [
        {"source": "continue", "top": False, "items": [v(7000 + n, "continuar") for n in range(3)]}, *batches_of()[3:]], "discovery": []}},
    {"name": "sin juegos (el mosaico del iPhone: solo películas y series)", "input": {**base, "games": []}},
    {"name": "tamaño 120 (no depende de la pantalla)", "input": {**base, "batches": batches_of(3), "size": 120, "per_source": 16,
                                                                  "games": [{"key": f"game:{n}", "kind": "game", "title": f"Juego {n}"}
                                                                            for n in range(48)]}},
]
dump(OUT / "mosaico.json", "El mosaico de Para ti de un turno (arrange_mosaic): lo tuyo y los Tops (`top`), sin lo visto ni lo "
     "descartado, Tops a lo más 3 de cada 10 videos (en enteros), uno de cada cinco de descubrimiento (lo nunca mostrado "
     "primero) y tres videos por cada dos juegos (`games` puede venir vacío). Cada lista rota por cansancio, puestos de 8 en 8, "
     "revuelto FNV del turno y, al último, su lugar.", cases)

# ---------------------------------------------------------------- tus plataformas (FR-5 A)
def fresh(n, brand=None):
    item = v(8000 + n, "nuevo")
    return {**item, "brand": brand} if brand else item


plat_discovery = [fresh(0, "netflix"), fresh(1, "disney"), fresh(2), fresh(3, "hbo"), fresh(4, "netflix"), fresh(5, "disney"),
                  fresh(6), fresh(7, "netflix")]
plat_base = {**base, "discovery": plat_discovery, "platforms": []}
# Lo tuyo que también está en un Top de fuera: tu watchlist trae el N.º 1 de Netflix.
mine_in_top = batches_of()
mine_in_top[1] = {**mine_in_top[1], "items": [v(4000, "watchlist"), *mine_in_top[1]["items"]]}
cases = [
    {"name": "sin plataformas: idéntico a hoy", "input": plat_base},
    {"name": "con Disney+: lo de Netflix y HBO baja; lo de Disney+ y lo que no se sabe, no", "input": {**plat_base, "platforms": ["disney"]}},
    {"name": "con Netflix y HBO Max", "input": {**plat_base, "platforms": ["netflix", "hbo"]}},
    {"name": "con una que no trae listas (Prime Video): todo lo de plataforma es de fuera y baja suave, sin desaparecer",
     "input": {**plat_base, "platforms": ["prime"]}},
    {"name": "lo tuyo nunca baja (tu watchlist trae el N.º 1 de Netflix)", "input": {**plat_base, "batches": mine_in_top,
                                                                                    "platforms": ["disney"]}},
    {"name": "sin Trakt: el tope cede igual, con lo de tus plataformas primero", "input": {**plat_base, "batches": [
        {"source": "continue", "top": False, "items": [v(7000 + n, "continuar") for n in range(3)]}, *batches_of()[3:]],
        "platforms": ["hbo"]}},
    {"name": "la marca de la lista en `brand` (lo popular de una plataforma en TMDB)", "input": {**plat_base, "batches": [
        *batches_of()[:3], {"source": "netflix", "brand": "netflix", "top": True, "items": [v(4300 + n, "tmdb") for n in range(10)]},
        *batches_of()[4:]], "platforms": ["netflix"]}},
]
dump(OUT / "plataformas.json", "Tus plataformas (FR-5 A) en el mosaico de Para ti: arrange_mosaic con `platforms`. Sin "
     "plataformas, lo mismo que hoy (el primer caso es el de mosaico.json con otro descubrimiento). Con plataformas, lo que se "
     "sabe que solo está en otras (`away`: known_platforms + away_from) baja en los Tops y el descubrimiento (platforms_first: "
     "de cada tres lugares, uno de fuera); lo tuyo nunca baja. Lo esperado trae `keys` (el mosaico) y `away` (ordenadas).", cases,
     PLATFORMS_FORMAT)

# ---------------------------------------------------------------- Descubre y los momentos (LR-A, ME-A)
WHEEL = ["sight-sound", "sight-sound-directores", "tspdt-1000", "tspdt-siglo-xxi", "letterboxd-250", "cahiers",
         "1001-peliculas", "afi-100"]


def turn_full(zone: dict, t: float) -> dict:
    found = motor.turn_of(t, offset_fn(zone))
    prev = motor.turn_of(found["start"] - 1, offset_fn(zone))
    return {"number": found["number"], "start": found["start"], "previous_start": prev["start"], "day": found["day"],
            "slot": found["slot"]}


base_t = at(MEXICO, 2026, 12, 7, 9)
cases = [{"name": f"sin memoria, turno {k}: la rueda", "input": {"ids": WHEEL, "turn": turn_full(MEXICO, base_t + k * 8 * 3600)}}
         for k in range(14)]
tf = turn_full(MEXICO, at(MEXICO, 2026, 12, 7, 13))
s0 = tf["start"]
cases += [
    {"name": "la que se mostró el turno anterior y no abriste no vuelve", "input": {"ids": WHEEL, "turn": tf, "records": {
        "cahiers": [s0 - 9000, s0 - 9000, 1, 0, 0], "afi-100": [s0 - 9000, s0 - 9000, 1, 0, 0]}}},
    {"name": "cansadas: las mostradas ayer sin abrir bajan", "input": {"ids": WHEEL, "turn": tf, "records": {
        i: [s0 - 80000, s0 - 80000, 1, 0, 0] for i in WHEEL[:5]}}},
    {"name": "la que abriste no se cansa", "input": {"ids": WHEEL, "turn": tf, "records": {
        **{i: [s0 - 80000, s0 - 80000, 1, 0, 0] for i in WHEEL[:5]}, "sight-sound": [s0 - 80000, s0 - 80000, 1, 1, 0]}}},
    {"name": "lo mostrado en este turno cuenta con su vez anterior", "input": {"ids": WHEEL, "turn": tf, "records": {
        "tspdt-1000": [s0 + 600, s0 + 600, 1, 0, 0]}}},
    {"name": "dos listas: las dos", "input": {"ids": WHEEL[:2], "turn": tf}},
]
dump(OUT / "descubre.json", "Descubre (LR-A, rotation.pick_lists): de las listas que rotan, 2 por turno. Sin memoria, la rueda "
     "(turn_slice: rondas de len//2 turnos, cada una un revuelto fnv_order(ronda, id), cortado en tajadas de 2; la primera "
     "tajada cambia las de la última tajada de la ronda anterior por las primeras libres de la segunda). Con memoria "
     "(`records`: {id: [primera, última, veces, abierto, previa]}), nunca una del turno anterior (la de la rueda ni la que se "
     "mostró entre previous_start y start), la cansada y no abierta baja (list_fatigue) y luego el lugar en la rueda.", cases,
     {"previous_start": "el principio del turno anterior (turn_of(start − 1))",
      "list_fatigue": "motor.fatigue_level, salvo si `abierto` (cuántas veces) es mayor que 0: entonces 0"})


def moment_title(n, art=True):
    """Un título de un momento de la TV: {imdb, title, year, image, hero} (sin arte: `image` y `hero` nulos)."""
    return {"imdb": f"tt{9000 + n}", "title": f"Película {n}", "year": 1990 + (n * 7) % 10,
            "image": f"https://img/p{n}.jpg" if art else None, "hero": f"https://img/b{n}.jpg" if art else None}


def moment_of(start, count, art=None):
    return [moment_title(start + i, art=(art is None or i < art)) for i in range(count)]

MOMENT_IDS = ["disney-childhood", "director", "sight-sound", "decade", "cahiers-sunday"]
mt = turn_full(MEXICO, at(MEXICO, 2026, 12, 6, 15))  # domingo en la tarde
m0 = mt["start"]
cases = [{"name": f"sin memoria, turno {k}", "input": {"candidates": MOMENT_IDS[:4], "turn": turn_full(MEXICO, base_t + k * 8 * 3600)}}
         for k in range(9)]
cases += [
    {"name": "solo Disney", "input": {"candidates": MOMENT_IDS[:1], "turn": mt}},
    {"name": "el del turno anterior no repite", "input": {"candidates": MOMENT_IDS, "turn": mt, "records": {
        "sight-sound": [m0 - 3600, m0 - 3600, 1, 0, 0]}}},
    {"name": "sin repetir en dos semanas mientras haya otro", "input": {"candidates": MOMENT_IDS, "turn": mt, "records": {
        "disney-childhood": [m0 - 5 * 86400, m0 - 5 * 86400, 1, 0, 0], "director": [m0 - 3 * 86400, m0 - 3 * 86400, 1, 0, 0],
        "sight-sound": [m0 - 13 * 86400, m0 - 13 * 86400, 1, 0, 0], "decade": [m0 - 15 * 86400, m0 - 15 * 86400, 1, 0, 0]}}},
    {"name": "todos salieron: el que lleva más sin salir", "input": {"candidates": MOMENT_IDS[:3], "turn": mt, "records": {
        "disney-childhood": [m0 - 5 * 86400, m0 - 5 * 86400, 1, 0, 0], "director": [m0 - 9 * 86400, m0 - 9 * 86400, 1, 0, 0],
        "sight-sound": [m0 - 2 * 86400, m0 - 2 * 86400, 1, 0, 0]}}},
    {"name": "director: el que más se repite en lo visto", "input": {"fn": "director_of", "watched": [
        {"title": "Oppenheimer", "directors": ["Christopher Nolan"]}, {"title": "Barbie", "directors": ["Greta Gerwig"]},
        {"title": "Dune: Parte dos", "directors": ["Denis Villeneuve"]}, {"title": "Tenet", "directors": ["Christopher Nolan"]},
        {"title": "La llegada", "directors": ["Denis Villeneuve"]}, {"title": "Interestelar", "directors": ["Christopher Nolan"]}]}},
    {"name": "director: empate, gana el de lo más reciente", "input": {"fn": "director_of", "watched": [
        {"title": "Dune: Parte dos", "directors": ["Denis Villeneuve"]}, {"title": "Tenet", "directors": ["Christopher Nolan"]},
        {"title": "La llegada", "directors": ["Denis Villeneuve"]}, {"title": "Interestelar", "directors": ["Christopher Nolan"]}]}},
    {"name": "director: con una sola de cada uno, no hay", "input": {"fn": "director_of", "watched": [
        {"title": "Barbie", "directors": ["Greta Gerwig"]}, {"title": "Tenet", "directors": ["Christopher Nolan"]},
        {"title": "Sin director", "directors": []}]}},
    {"name": "década: 1985 → los 2000", "input": {"fn": "decade_of", "birth_year": 1985}},
    {"name": "década: 1974 → los 80", "input": {"fn": "decade_of", "birth_year": 1974}},
    {"name": "década: 1996 → los 2010", "input": {"fn": "decade_of", "birth_year": 1996}},
    {"name": "década: sin año, no hay", "input": {"fn": "decade_of", "birth_year": None}},
    {"name": "domingo en la tarde", "input": {"fn": "sunday_afternoon", "turn": mt}},
    {"name": "domingo en la noche, no", "input": {"fn": "sunday_afternoon", "turn": turn_full(MEXICO, at(MEXICO, 2026, 12, 6, 21))}},
    {"name": "sábado en la tarde, no", "input": {"fn": "sunday_afternoon", "turn": turn_full(MEXICO, at(MEXICO, 2026, 12, 5, 15))}},
    {"name": "los que se pueden armar el domingo en la tarde", "input": {"fn": "eligible_moments", "director": True,
        "sight_sound_left": 87, "decade": True, "cahiers": True, "turn": mt}},
    {"name": "los que se pueden armar sin nada", "input": {"fn": "eligible_moments", "director": False, "sight_sound_left": 0,
        "decade": False, "cahiers": True, "turn": turn_full(MEXICO, at(MEXICO, 2026, 12, 7, 15))}},
    # MO-A dinámico (7 dic 2026): los que arma la TV con TMDB y Trakt entran como momentos más (`extra`), y si alcanzan y qué
    # títulos llevan es moment_fits / moment_items de motor.py.
    {"name": "los de la TV van después de los de la tabla, sin repetir", "input": {"fn": "eligible_moments", "director": True,
        "sight_sound_left": 3, "decade": False, "cahiers": False, "turn": mt,
        "extra": ["studio-3-2000", "collection-10", "studio-3-2000", "director", "genre-878-1990", "ago-157336"]}},
    {"name": "con los de la TV: los de la tabla ya salieron esta semana, sale uno de la TV", "input": {"candidates": [
        *MOMENT_IDS[:3], "studio-3-2000", "studio-10342-1990", "collection-10", "genre-878-1990", "ago-157336"], "turn": mt,
        "records": {"studio-10342-1990": [m0 - 3600, m0 - 3600, 1, 0, 0], "disney-childhood": [m0 - 86400, m0 - 86400, 1, 0, 0],
                    "director": [m0 - 2 * 86400, m0 - 2 * 86400, 1, 0, 0], "sight-sound": [m0 - 4 * 86400, m0 - 4 * 86400, 1, 0, 0]}}},
    {"name": "alcanza: 6 con póster y fondo", "input": {"fn": "moment_fits", "titles": moment_of(0, 8, art=6), "watched": []}},
    {"name": "no alcanza: 5 con arte", "input": {"fn": "moment_fits", "titles": moment_of(0, 9, art=5), "watched": []}},
    {"name": "no alcanza: sin IMDb no cuenta", "input": {"fn": "moment_fits", "titles": [
        *moment_of(0, 5), {**moment_title(7), "imdb": None}], "watched": []}},
    {"name": "alcanza: 6 sin ver de 12, la mitad vista", "input": {"fn": "moment_fits", "titles": moment_of(0, 12),
        "watched": [f"tt{9000 + n}" for n in range(6)]}},
    {"name": "no alcanza: más de la mitad vista", "input": {"fn": "moment_fits", "titles": moment_of(0, 13),
        "watched": [f"tt{9000 + n}" for n in range(7)]}},
    {"name": "no alcanza: 10 con arte y 5 vistas (quedan 5)", "input": {"fn": "moment_fits", "titles": moment_of(0, 10),
        "watched": [f"tt{9000 + n}" for n in range(5)]}},
    {"name": "sus títulos: sin lo visto, con cansancio, a lo más 10 y por año", "input": {"fn": "moment_items",
        "titles": moment_of(0, 14), "watched": ["tt9001", "tt9004"], "turn": mt, "impressions": {
            "tt9003": [m0 - 3600, m0 - 3600, 2, 0, 0], "tt9005": [m0 - 3 * 86400, m0 - 3 * 86400, 1, 0, 0]}}},
]
dump(OUT / "momento.json", "Los momentos del Inicio (ME-A, rotation.pick_moment): uno por turno entre los que se pueden armar "
     "(`candidates`, en el orden de la tabla). Nunca el del turno anterior (el de la rueda turn_slice(…, 1) ni el que se mostró "
     "entre previous_start y start); luego el que no salió en 14 días; si todos salieron, el que lleva más sin salir; luego "
     "el lugar en la rueda. `extras`: eligible_moments, director_of, decade_of/decade_label y sunday_afternoon.", cases,
     {"records": "{id: [primera, última, veces, abierto, previa]} en segundos",
      "extra": "eligible_moments: los que arma la TV (estudio × década, colecciones, género × década, «Hace N años») y "
               "alcanzan, después de los de la tabla, sin repetir ni repetir uno de la tabla",
      "moment_fits": "de los títulos con IMDb, `image` y `hero`, al menos 6 sin ver y no más de la mitad vistos "
                     "(vistos × 2 <= con arte)",
      "moment_items": "los que tienen arte y no viste, por band_items (taken vacío, cansancio de `impressions` al empezar el "
                      "turno, revuelto del turno, a lo más 10) y luego por año (desempate: su lugar en la lista con arte sin ver); "
                      "devuelve sus IMDb"})

print("ok")
