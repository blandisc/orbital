"""SA-2 · Subtítulos «tuyos» (Fer, 13 dic 2026: «por qué me pones español con subtítulos en español como default»): el audio
y los subtítulos que pusiste tú (también «sin subtítulos» a mano) viajan con «Continuar» como `chosen`, igual que en el
iPhone (`subtitleChosenByYou` / `audioChosenByYou`). Lo que decidió la regla o el motor vuelve como de la regla; sin la
marca (guardado antes, un aparato de antes), como siempre, y hacia el aparato sale como false."""

from test_player_subs import sids, trial_player
from test_resume_choice import _source

from orbital import companion
from orbital.api.media import PlayRequest
from orbital.server import ResumeIn, resume_for_device, resume_from_device

SPANISH = [{"id": 1, "type": "audio", "lang": "spa", "title": "Latino", "selected": True}, {"id": 2, "type": "audio", "lang": "eng"},
           {"id": 1, "type": "sub", "lang": "spa", "title": "Completos"}, {"id": 2, "type": "sub", "lang": "eng"}]


def _change(audio=None, subtitle=None):
    return ResumeIn(video_id="tt1:1:2", source="Torrentio|abc|0", at=1_700_000_000, audio=audio, subtitle=subtitle)


def test_the_resume_carries_your_tracks_and_old_clients_read_as_false():
    saved = resume_from_device(_change({"lang": "es", "title": "Latino", "chosen": True}, {"off": True, "chosen": True}))
    assert saved["audio"] == {"lang": "es", "title": "Latino", "chosen": True}
    assert saved["sub"] == {"off": True, "chosen": True}  # apagados a mano
    back = resume_for_device(saved)
    assert back["audio"]["chosen"] is True and back["subtitle"] == {"off": True, "chosen": True}
    ruled = resume_from_device(_change(subtitle={"lang": "spa", "chosen": False}))
    assert ruled["sub"]["chosen"] is False and resume_for_device(ruled)["subtitle"]["chosen"] is False
    old = resume_from_device(_change({"lang": "en"}, {"lang": "spa"}))  # un iPhone de antes: no se sabe
    assert "chosen" not in old["sub"] and "chosen" not in old["audio"]
    out = resume_for_device(old)
    assert out["subtitle"]["chosen"] is False and out["audio"]["chosen"] is False
    assert resume_for_device({"video_id": "tt1", "at": 5})["subtitle"] is None  # sin pistas, sin marca


def test_picking_tracks_by_hand_marks_them_yours():
    p, mpv, _ = trial_player(tracks=SPANISH)
    assert p.current_subtitle()["chosen"] is False and p.current_audio()["chosen"] is False  # lo puso el motor
    p._pick_track({"action": ("sid", 2), "label": "Inglés", "lang": "eng"})
    mpv.props["track-list"] = [dict(t, selected=t["id"] == 2) if t["type"] == "sub" else t for t in SPANISH]
    assert p.current_subtitle()["chosen"] is True
    p._pick_track({"action": ("sid", "no"), "label": "Sin subtítulos", "lang": ""})
    mpv.props["track-list"] = [dict(t, selected=False) if t["type"] == "sub" else t for t in SPANISH]
    assert p.current_subtitle() == {"off": True, "chosen": True}  # apagados a mano
    before = len(mpv.sent)
    p._pick_track({"action": ("aid", 2), "label": "Inglés", "lang": "eng"})
    assert p.current_audio()["chosen"] is True
    assert not [c for c in mpv.sent[before:] if c[:2] == ("set_property", "sid") or c[0] == "sub-add"]  # no los enciende
    assert p.current_subtitle() == {"off": True, "chosen": True}


def test_when_the_rule_moves_the_subtitles_they_are_no_longer_yours():
    tracks = [dict(t, selected=t["type"] == "sub" and t["id"] == 2) if t["type"] == "sub" else t for t in SPANISH]
    tracks = [dict(t, selected=t["id"] == 2) if t["type"] == "audio" else t for t in tracks]  # inglés con inglés
    p, mpv, _ = trial_player(tracks=tracks)
    p._subs_lang = "en"
    p._sub_chosen = True
    mpv.props["track-list"] = [dict(t, selected=t["id"] == 1) if t["type"] == "audio" else t for t in tracks]  # a español
    p.follow_audio()
    assert sids(mpv)[-1] == "no" and p._sub_chosen is False  # los quitó la regla (SA-1)


def test_continue_only_brings_back_what_you_chose():
    # «Sin subtítulos» que decidió la regla: no se impone; decide la regla otra vez.
    p, mpv, _ = trial_player(tracks=SPANISH)
    p._sub_pick = {"off": True, "chosen": False}
    assert not p._apply_sub_pick(SPANISH) and "no" not in sids(mpv)
    # Apagados a mano: se quedan apagados, y siguen siendo tuyos.
    p._sub_pick = {"off": True, "chosen": True}
    assert p._apply_sub_pick(SPANISH) and sids(mpv)[-1] == "no" and p.current_subtitle()["chosen"] is True
    # Español con español que puso el motor: la regla (sin completos).
    q, qmpv, _ = trial_player(tracks=SPANISH)
    q._sub_pick = {"off": False, "lang": "spa", "title": "Completos", "url": "", "chosen": False,
                   "audio": {"lang": "spa", "title": "Latino"}}
    assert not q._apply_sub_pick(SPANISH) and not sids(qmpv)
    # …y los que pusiste tú con ese mismo audio, sí.
    q._sub_pick = {"off": False, "lang": "spa", "title": "Completos", "url": "", "chosen": True,
                   "audio": {"lang": "spa", "title": "Latino", "chosen": True}}
    assert q._apply_sub_pick(SPANISH) and sids(qmpv)[-1] == 1
    assert q._sub_chosen is True and q._audio_chosen is True


def test_continue_on_the_iphone_says_which_tracks_were_yours(library, monkeypatch):
    watch = library.watch
    monkeypatch.setattr(watch, "title_details", lambda kind, meta_id: {"title": "Dune", "poster": None})
    choice = {"source": "Torrentio|abc|0", "audio": {"lang": "eng", "title": "", "chosen": True},
              "subtitle": {"off": True, "chosen": True}}
    item = companion.send_to_phone(watch, library.config, "open", "movie", "tt1", position=600, connected=lambda c: True,
                                   choice=choice)
    assert item["audio"]["chosen"] is True and item["subtitle"] == {"off": True, "chosen": True}


def test_saving_progress_keeps_the_marks(library, monkeypatch):
    watch = library.watch
    monkeypatch.setattr(watch.player, "current_subtitle", lambda: {"off": True, "chosen": True})
    monkeypatch.setattr(watch.player, "current_audio", lambda: {"lang": "eng", "title": "", "chosen": False})
    meta = {"kind": "movie", "meta_id": "tt1", "video_id": "tt1", "title": "Peli", "source_key": "Torrentio|abc|0"}
    watch._save_progress(meta, 600, 6000, 60, refresh=False)
    saved = watch.resume_choice("tt1", "tt1")
    assert saved["sub"] == {"off": True, "chosen": True} and saved["audio"]["chosen"] is False
    back = resume_for_device(watch.resumes_for(["tt1"])["tt1"])
    assert back["subtitle"]["chosen"] is True and back["audio"]["chosen"] is False


def test_watch_on_tv_from_the_iphone_keeps_the_marks(library, monkeypatch):
    request = PlayRequest(kind="movie", id="tt1", position=60, audio={"lang": "en", "title": "", "chosen": True},
                          subtitle={"off": True, "chosen": False})
    handoff = request.handoff() or {}
    assert handoff["audio"]["chosen"] is True and handoff["subtitle"]["chosen"] is False
    old = PlayRequest(kind="movie", id="tt1", position=60, audio={"lang": "en"}, subtitle={"off": True}).handoff() or {}
    assert "chosen" not in old["audio"] and "chosen" not in old["subtitle"]
    watch = library.watch
    found = [_source(0, "best")]
    monkeypatch.setattr(watch, "stream_sources", lambda kind, video_id, prefs=None: found)
    monkeypatch.setattr(watch, "best_source", lambda kind, video_id, binge=None, skip=None, prefs=None: found[0])
    played = []
    monkeypatch.setattr(watch, "play_source", lambda kind, meta_id, video_id, index, title, **kw: played.append(kw))
    watch.play_best("movie", "tt1", "tt1", "Dune", handoff=handoff)
    assert played[-1]["subtitles"] != ""  # apagados por la regla en el iPhone: aquí decide la regla
    watch.play_best("movie", "tt1", "tt1", "Dune", handoff={**handoff, "subtitle": {"off": True, "chosen": True}})
    assert played[-1]["subtitles"] == ""  # apagados a mano: se quedan apagados
    watch.play_best("movie", "tt1", "tt1", "Dune", handoff=old)
    assert played[-1]["subtitles"] == ""  # un iPhone de antes: como siempre
