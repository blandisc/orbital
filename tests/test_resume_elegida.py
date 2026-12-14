"""«Elegida a mano» (`source_chosen`): la versión que elegiste tú (en «Versión» de la ficha o del reproductor, aquí o en el
iPhone, iPad o Mac) viaja con «Continuar», vuelve como tuya y SL-1 nunca la cambia sola por lenta (como el iPhone:
`playingYourPick`). Sin el campo (un aparato de antes), como si la hubiera puesto la app."""

from test_companion import OFFICE, FakeWatch, config
from test_player_subs import trial_player
from test_resume_choice import _source

from orbital import companion, player
from orbital.api.media import PlayRequest
from orbital.server import ResumeIn, resume_for_device, resume_from_device


def _change(**extra):
    return ResumeIn(video_id="tt1:1:2", source="Torrentio|abc|0", at=1_700_000_000, **extra)


def test_the_resume_keeps_a_version_you_chose_and_old_clients_read_as_the_apps():
    assert resume_from_device(_change(source_chosen=True))["source_chosen"] is True
    assert resume_from_device(_change())["source_chosen"] is False  # un iPhone de antes no lo manda
    assert resume_from_device(ResumeIn(video_id="tt1", at=1, source_chosen=True))["source_chosen"] is False  # sin versión
    assert resume_for_device(resume_from_device(_change(source_chosen=True)))["source_chosen"] is True
    assert resume_for_device({"video_id": "tt1:1:2", "source": "x", "at": 5})["source_chosen"] is False  # guardado de antes


def test_a_newer_choice_from_the_iphone_reaches_continue_on_the_tv(library):
    watch = library.watch
    assert watch.apply_resume("tt1", resume_from_device(_change(source_chosen=True)))
    assert watch.resume_choice("tt1", "tt1:1:2")["source_chosen"] is True
    assert resume_for_device(watch.resumes_for(["tt1"])["tt1"])["source_chosen"] is True


def test_saving_progress_remembers_whether_you_chose_the_version(library):
    watch = library.watch
    meta = {"kind": "series", "meta_id": "tt1", "video_id": "tt1:1:2", "title": "Serie", "source_key": "Torrentio|abc|0"}
    watch._save_progress({**meta, "source_chosen": True}, 600, 1500, 60, refresh=False)
    assert watch.resume_choice("tt1", "tt1:1:2")["source_chosen"] is True
    watch._save_progress(meta, 660, 1500, 60, refresh=False)  # la puso la app (SL-1, el respaldo, el siguiente episodio)
    assert watch.resume_choice("tt1", "tt1:1:2")["source_chosen"] is False


def test_continue_with_the_version_you_chose_keeps_it_yours(library, monkeypatch):
    watch = library.watch
    found = [_source(0, "best"), _source(1, "mine")]
    monkeypatch.setattr(watch, "stream_sources", lambda kind, video_id, prefs=None: found)
    monkeypatch.setattr(watch, "best_source", lambda kind, video_id, binge=None, skip=None, prefs=None: found[0])
    played = []
    monkeypatch.setattr(watch, "play_source", lambda kind, meta_id, video_id, index, title, **kw: played.append((index, kw["chosen"])))
    library.state.set_pref("stremio:tt1", "resume", {"video_id": "tt1:1:2", "source": found[1].key, "source_chosen": True})
    watch.play_best("series", "tt1", "tt1:1:2", "Serie")
    assert played[-1] == (1, True)
    watch.play_best("series", "tt1", "tt1:1:3", "Serie")  # otro episodio: la recomendada, de la app
    assert played[-1] == (0, False)
    found[1] = _source(1, "otra")  # la tuya ya no está: la recomendada no es «tuya»
    watch.play_best("series", "tt1", "tt1:1:2", "Serie")
    assert played[-1] == (0, False)
    library.state.set_pref("stremio:tt1", "resume", {"video_id": "tt1:1:2", "source": found[0].key})  # la puso la app
    watch.play_best("series", "tt1", "tt1:1:2", "Serie")
    assert played[-1] == (0, False)
    # «Ver en la TV» desde el iPhone con la que elegiste allá
    watch.play_best("series", "tt1", "tt1:1:2", "Serie", handoff={"position": 60, "source": found[1].key, "source_chosen": True})
    assert played[-1] == (1, True)


def test_the_iphone_handoff_and_the_title_versions_say_it_was_chosen():
    request = PlayRequest(kind="series", id="tt1", source_key="Torrentio|abc|0", position=60, source_chosen=True)
    assert (request.handoff() or {})["source_chosen"] is True
    assert (PlayRequest(kind="series", id="tt1", source_key="k").handoff() or {})["source_chosen"] is False


def test_switching_version_by_hand_marks_it_yours(library, monkeypatch):
    watch = library.watch
    loads = []
    monkeypatch.setattr(watch, "_source_by_index", lambda meta, index, prefs: _source(index, "otra"))
    monkeypatch.setattr(watch, "_load_in_player", lambda *a, **kw: loads.append(kw) or True)
    meta = {"kind": "movie", "meta_id": "tt1", "video_id": "tt1", "title": "Peli", "source": 0}
    watch._switch_source(meta, 4, 120.0)
    assert loads[-1]["chosen"] is True and loads[-1]["back_chosen"] is False
    watch._switch_source({**meta, "source_chosen": True}, 5, 130.0)
    assert loads[-1]["back_chosen"] is True  # si la nueva no abre, la de antes vuelve también como tuya


def test_a_slow_version_you_chose_is_never_swapped():
    """SL-1 no toca la que elegiste: ni busca otra ni avisa «busco otra más rápida» (como el iPhone)."""
    p, _, _ = trial_player()
    seg = player.Segment({"meta_id": "tt1", "video_id": "tt1", "source": 3, "kind": "series", "source_chosen": True}, "Ted", "u")
    asked, toasts = [], []
    p.on_slow = lambda meta, pos: asked.append(pos) or True
    p._in_background = lambda fn, *args, failed: fn(*args)
    p.toast = lambda text, *a, **kw: toasts.append(text)
    for _ in range(5):
        p._maybe_too_slow(seg, 0.4)
    assert asked == [] and not seg.slow_switched and not any("lenta" in t for t in toasts)


def test_the_watch_side_of_sl1_also_leaves_your_version(library, monkeypatch):
    watch = library.watch
    monkeypatch.setattr(watch, "stream_sources", lambda *a, **kw: (_ for _ in ()).throw(AssertionError("no busca")))
    assert watch._source_slow({"kind": "movie", "meta_id": "tt1", "video_id": "tt1", "source": 0, "source_chosen": True}, 60) is False


def test_keep_watching_on_the_iphone_says_whether_you_chose_the_version():
    """«Seguir en el iPhone» (InboxItem.choice): `source_chosen` va junto a la huella; sin versión, false."""
    from orbital.state import State

    def send(choice):  # cada vez en limpio: el mismo pendiente no se repite
        return companion.send_to_phone(FakeWatch(State(), OFFICE), config(),"open", "series", "tt", "tt:2:5", connected=lambda c: True,
                                       position=845.0, choice=choice)

    assert send({"source": "Torrentio|abc|0", "source_chosen": True})["source_chosen"] is True
    assert send({"source": "Torrentio|abc|0"})["source_chosen"] is False
    assert send({"source": None, "source_chosen": True})["source_chosen"] is False
