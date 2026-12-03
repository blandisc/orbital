"""RS-A: el Índice de relevancia del motor en la TV (como RelevanceIndexTests del iPhone)."""

from __future__ import annotations

from types import SimpleNamespace

from orbital.foryou import relevance


class State:
    def __init__(self, dismissed=()) -> None:
        self.data: dict = {}
        self._dismissed = set(dismissed)

    def settings(self) -> dict:
        return dict(self.data)

    def set_setting(self, key, value) -> None:
        self.data[key] = value

    def dismissed(self) -> set[str]:
        return self._dismissed


def test_score_weights_and_what_is_missing_does_not_count():
    assert relevance.score(1, 1, 1) == 100
    assert relevance.score(.5, None, None) == 50  # solo el examen: su peso se lleva todo
    assert relevance.score(1, 0, None) == round((1 * .5 + 0 * .3) / .8 * 100)
    assert relevance.score() is None
    assert relevance.score(2, -1, None) == round((1 * .5) / .8 * 100)  # fuera de 0–1 se recorta


def test_backtest_counts_lists_that_hit_at_least_one_of_their_top_ten():
    lists = [["a", "b"], ["c"], [f"x{i}" for i in range(10)] + ["d"], []]
    assert relevance.backtest(lists, {"b", "d"}) == 1 / 3  # «d» está en el lugar 11: no cuenta; la vacía no cuenta
    assert relevance.backtest(lists, set()) is None
    assert relevance.backtest([[]], {"a"}) is None


def test_the_log_measures_use_only_after_thirty_shown_with_a_ceiling():
    state = State()
    relevance.note(state, "shown", [f"tt{i}" for i in range(20)])
    relevance.note(state, "tapped")
    assert relevance.load_log(state).use is None  # 20 mostrados todavía no dicen nada
    relevance.note(state, "shown", [f"tt{i}" for i in range(10, 40)])  # 10 repetidos
    for _ in range(5):
        relevance.note(state, "played")
    entry = relevance.load_log(state)
    assert entry.shown == 50 and entry.freshness == 40 / 50
    assert entry.use == (min(1 / 50 / .1, 1) + min(5 / 50 / .1, 1)) / 2


def test_keep_is_one_minus_the_share_of_dismissals():
    state = State()
    relevance.note(state, "tapped")
    relevance.note(state, "tapped")
    relevance.note(state, "dismissed")
    assert relevance.load_log(state).keep == 1 - 1 / 3


def test_backtest_hides_the_last_thirty_days_and_recommends_from_before():
    now = 1_800_000_000.0
    day = 86400
    history = [  # lo más nuevo primero
        {"at": now - 2 * day, "kind": "movie", "imdb": "tt_new"},  # lo visto después del corte: un acierto si se recomendó
        {"at": now - 40 * day, "kind": "movie", "imdb": "tt_seed1"},
        {"at": now - 50 * day, "kind": "series", "imdb": "tt_seed2"},
    ]
    related = {"tt_seed1": [{"imdb": "tt_seed2"}, {"imdb": "tt_new"}], "tt_seed2": [{"imdb": "tt_other"}, {"imdb": "tt_gone"}]}
    trakt = SimpleNamespace(linked=True, history=lambda page, limit: history if page == 1 else [],
                            watchlist_rows=lambda: [{"imdb": "tt_saved", "listed_at": now - day}],
                            related=lambda kind, imdb: related[imdb])
    foryou = SimpleNamespace(trakt=trakt, services=SimpleNamespace(state=State(dismissed={"video:tt_gone"})))
    # tt_seed1 acierta (tt_new); tt_seed2 no (tt_other, y tt_gone lo descartaste) → 1 de 2.
    assert relevance.run_backtest(foryou, now) == .5
    assert relevance.run_backtest(SimpleNamespace(trakt=SimpleNamespace(linked=False)), now) is None


def test_unknown_event_is_refused():
    try:
        relevance.note(State(), "liked")
    except ValueError:
        return
    raise AssertionError("debió rechazarlo")
