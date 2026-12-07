"""RS-A (Fernando, 3 dic 2026: «una cosa es que se vea bonito y otra que el motor recomiende relevante»): el Índice de
relevancia, de 0 a 100, como `RelevanceIndex.swift` del iPhone (docs/producto/relevancia-del-motor.md). Responde una sola
pregunta: ¿lo que Orbital te pone enfrente es lo que terminas viendo?

  * 50 % examen con tu historial (`backtest`): se esconden tus últimos 30 días de Trakt; con 8 títulos de antes, «Porque
    viste» recomienda y se cuenta cuántas de sus listas (10 primeros) aciertan algo que viste o guardaste después.
  * 30 % uso real (`RelevanceLog`, en la TV, sin mandar nada fuera): toques y plays contra lo mostrado (techo 1 de cada 10),
    desde 30 mostrados.
  * 20 % pocos «No me interesa»: 1 − descartes / (toques + descartes).
  * Aparte, la frescura: de lo que abre cada fila, cuánto no se había mostrado antes.

Lo que falta (sin Trakt, sin uso todavía) no cuenta y los demás pesos se reparten. Al cambiar el motor, se compara el
número antes y después.
"""

from __future__ import annotations

import logging
import time
from dataclasses import asdict, dataclass, field

from .base import SERVICE_ERRORS

log = logging.getLogger("orbital.foryou")

WEIGHTS = {"backtest": .5, "use": .3, "keep": .2}
BACKTEST_DAYS = 30
BACKTEST_SEEDS = 8
TOP = 10
MINIMUM_SHOWN = 30  # con menos, el uso todavía no dice nada
USE_CEILING = .1  # 1 de cada 10 mostrados ya es lo más que se puede pedir
LOG_KEY = "relevance_log"  # en el estado de la TV


def score(backtest: float | None = None, use: float | None = None, keep: float | None = None) -> int | None:
    """0 a 100, o None si todavía no hay nada que medir. Lo que falta no cuenta: los pesos se reparten."""
    parts = [(min(max(v, 0.0), 1.0), WEIGHTS[k]) for k, v in (("backtest", backtest), ("use", use), ("keep", keep)) if v is not None]
    total = sum(w for _, w in parts)
    return round(sum(v * w for v, w in parts) / total * 100) if total else None


def backtest(recommendations: list[list[str]], hits: set[str], top: int = TOP) -> float | None:
    """De las `top` primeras de cada lista, ¿acertó al menos una con lo que pasó después? (por lista: con una sola lista
    larga la proporción sería injustamente baja). Una lista vacía no cuenta."""
    lists = [r[:top] for r in recommendations if r[:top]]
    if not lists or not hits:
        return None
    return sum(1.0 for r in lists if any(i in hits for i in r)) / len(lists)


@dataclass
class RelevanceLog:
    """Lo que pasa con las recomendaciones en la TV: se cuenta aquí y no sale de ella."""

    shown: int = 0
    tapped: int = 0
    played: int = 0
    dismissed: int = 0
    fresh_shown: int = 0
    first_shown: int = 0
    seen: list[str] = field(default_factory=list)

    def show(self, ids: list[str]) -> None:
        """Una fila se abrió con estos títulos al frente."""
        known = set(self.seen)
        self.shown += len(ids)
        self.first_shown += len(ids)
        self.fresh_shown += sum(1 for i in ids if i not in known)
        self.seen = list(dict.fromkeys([*self.seen, *ids]))[-2000:]  # lo visto hace mucho ya puede volver a ser nuevo

    @property
    def use(self) -> float | None:
        """Tocar cuenta la mitad y dar play la otra mitad, cada uno contra lo mostrado, con techo de 1 en 10."""
        if self.shown < MINIMUM_SHOWN:
            return None
        rate = lambda n: min(n / self.shown / USE_CEILING, 1.0)  # noqa: E731
        return (rate(self.tapped) + rate(self.played)) / 2

    @property
    def keep(self) -> float | None:
        acted = self.tapped + self.dismissed
        return None if acted == 0 else 1 - self.dismissed / acted

    @property
    def freshness(self) -> float | None:
        return None if self.first_shown == 0 else self.fresh_shown / self.first_shown


def load_log(state) -> RelevanceLog:
    raw = state.settings().get(LOG_KEY)
    if not isinstance(raw, dict):
        return RelevanceLog()
    fields = RelevanceLog.__dataclass_fields__
    return RelevanceLog(**{k: v for k, v in raw.items() if k in fields})


def note(state, event: str, ids: list[str] | None = None) -> RelevanceLog:
    """«shown» (con los títulos al frente de una fila), «tapped», «played» o «dismissed»."""
    entry = load_log(state)
    if event == "shown":
        entry.show([str(i) for i in (ids or [])][:50])
    elif event in ("tapped", "played", "dismissed"):
        setattr(entry, event, getattr(entry, event) + 1)
    else:
        raise ValueError(f"Evento desconocido: {event}")
    state.set_setting(LOG_KEY, asdict(entry))
    return entry


def run_backtest(foryou, now: float | None = None, info: dict | None = None) -> float | None:
    """El examen con tu historial de Trakt (`ForYou.relevanceBacktest` del iPhone). None sin Trakt o sin historial. En `info`
    deja con cuánto se midió (semillas, listas con algo, títulos que podían acertar): un 0 se puede revisar."""
    trakt = foryou.trakt
    if not trakt.linked:
        return None
    cut = (now or time.time()) - BACKTEST_DAYS * 86400
    entries: list[dict] = []
    try:
        for page in range(1, 4):
            found = trakt.history(page=page, limit=100)
            entries += found
            if len(found) < 100 or (found and found[-1]["at"] < cut and len(entries) > 50):
                break
        saved = {e["imdb"] for e in trakt.watchlist_rows() if (e.get("listed_at") or 0) >= cut}
    except SERVICE_ERRORS as exc:
        log.info("Relevancia: no pude leer tu historial: %s", exc)
        return None
    after = {e["imdb"] for e in entries if e.get("imdb") and e["at"] >= cut}
    before = [e for e in entries if e.get("imdb") and e["at"] < cut]
    watched_before = {e["imdb"] for e in before}
    dismissed = foryou.services.state.dismissed()
    seeds: list[dict] = []
    for e in before:
        if all(s["imdb"] != e["imdb"] for s in seeds):
            seeds.append(e)
            if len(seeds) == BACKTEST_SEEDS:
                break
    lists = []
    for seed in seeds:
        try:
            related = trakt.related(seed["kind"], seed["imdb"])
        except SERVICE_ERRORS:
            related = []
        lists.append([r["imdb"] for r in related if r.get("imdb") and r["imdb"] not in watched_before
                      and f"video:{r['imdb']}" not in dismissed])
    hits = (after | saved) - watched_before
    if info is not None:
        info.update(seeds=len(seeds), lists=sum(1 for r in lists if r), hits=len(hits), history=len(entries))
    return backtest(lists, hits)


def relevance(foryou) -> dict:
    """El índice completo: el examen más lo que pasa en la TV. El examen pide unas 12 consultas a Trakt: se recuerda un día."""
    from .base import SLOW_TTL

    entry = load_log(foryou.services.state)
    def measure() -> dict:
        info: dict = {}
        return {"value": run_backtest(foryou, info=info), "info": info}

    found = foryou.cache.get("relevance:backtest:v2", SLOW_TTL, measure) if foryou.trakt.linked else {"value": None, "info": {}}
    test = found["value"]
    return {"score": score(test, entry.use, entry.keep), "backtest": test, "backtest_info": found.get("info") or {},
            "use": entry.use, "keep": entry.keep, "freshness": entry.freshness, "shown": entry.shown,
            # F0 del motor fresco (6 dic 2026): lo que de verdad se mostró en cada entrada (impresiones.json).
            "motor": foryou.motor_metrics()}
