"""Lanzador: el juego que sigue en otro proceso, y nada de claves en el registro."""

import subprocess
import threading
import time

import pytest

from orbital import focus as focus_mod
from orbital import launcher as launcher_mod
from orbital import player
from orbital.catalog import bring_game_to_front  # la real (conftest la apaga para el resto)
from orbital.launcher import Launcher, Running, redact
from orbital.library import streams


class FakeProcess:
    def __init__(self, pid):
        self.pid = pid
        self.done = threading.Event()

    def wait(self, timeout=None):
        if not self.done.wait(timeout):
            raise subprocess.TimeoutExpired("x", timeout)
        return 0

    def poll(self):
        return 0 if self.done.is_set() else None


def make(procs, before=None):
    ended = []
    lau = Launcher(on_exit=lambda *args: ended.append(args))
    lau.POLL, lau.HANDOFF_GRACE = .02, .1
    lau.process_list = lambda: dict(procs)
    proc = FakeProcess(100)
    procs[100] = ("xemu.exe", 1)
    procs.update(before or {})
    running = Running("xbox:swbf2", "Battlefront II", proc, runner="xemu")
    lau.current = running
    thread = threading.Thread(target=lau._watch_process, args=(running,), daemon=True)
    thread.start()
    return lau, proc, ended, thread


def wait_for(cond, seconds=2.0):
    end = time.time() + seconds
    while time.time() < end and not cond():
        time.sleep(.01)
    return cond()


def test_relaunched_emulator_keeps_the_session():
    procs = {}
    lau, proc, ended, thread = make(procs, before={50: ("xemu.exe", 1)})  # otro xemu ya abierto: no es nuestro
    procs[200] = ("xemu.exe", 1)  # xemu se relanza…
    del procs[100]
    proc.done.set()  # …y el proceso original termina a los 2 s
    assert wait_for(lambda: lau.current.followers == {200})
    assert not ended and lau.status()["pid"] == 200  # sigue "en curso", con el pid nuevo
    del procs[200]  # ahora sí se cerró
    assert wait_for(lambda: ended)
    thread.join(1)
    assert ended[0][:2] == ("xbox:swbf2", "Battlefront II") and lau.status() is None


def test_launcher_child_keeps_the_session():
    procs = {}
    lau, proc, ended, thread = make(procs)
    procs[300] = ("eden.exe", 100)  # el lanzador abre el juego
    time.sleep(.1)  # el vigilante lo ve mientras el lanzador vive
    del procs[100]
    proc.done.set()
    assert wait_for(lambda: lau.current is not None and lau.current.followers == {300})
    assert not ended
    del procs[300]
    assert wait_for(lambda: ended)


def test_a_normal_exit_still_ends_the_session():
    procs = {}
    lau, proc, ended, thread = make(procs)
    del procs[100]
    proc.done.set()
    assert wait_for(lambda: ended)


def test_unrelated_consoles_never_count_as_the_game():
    procs = {}
    ended = []
    lau = Launcher(on_exit=lambda *args: ended.append(args))
    lau.POLL, lau.HANDOFF_GRACE = .02, .1
    lau.process_list = lambda: dict(procs)
    proc = FakeProcess(100)
    procs[100] = ("cmd.exe", 1)  # launch-eden.cmd
    running = Running("switch:zelda", "Zelda", proc)
    lau.current = running
    threading.Thread(target=lau._watch_process, args=(running,), daemon=True).start()
    procs[400] = ("cmd.exe", 1)  # otro cmd, de cualquier cosa
    del procs[100]
    proc.done.set()
    assert wait_for(lambda: ended)


def test_game_orphaned_by_a_quick_launcher_keeps_the_session():
    """launch-xenia.cmd → PowerShell → Xenia: los dos primeros se cierran a los 2–3 s y Xenia queda huérfano (su padre ya no
    existe). Antes eso contaba como «terminó a los 3 s»."""
    procs = {}
    lau, proc, ended, thread = make(procs)
    procs[150] = ("powershell.exe", 100)
    time.sleep(.35)  # el vigilante ve a PowerShell
    procs[300] = ("xenia_canary_netplay.exe", 150)
    del procs[150], procs[100]
    proc.done.set()
    assert wait_for(lambda: lau.current is not None and 300 in lau.current.followers)
    assert not ended
    del procs[300]
    assert wait_for(lambda: ended)


def test_stop_closes_the_process_that_took_over(monkeypatch):
    killed = []
    monkeypatch.setattr(launcher_mod, "_taskkill", lambda pid, force=False: killed.append((pid, force)))
    monkeypatch.setattr(launcher_mod.sys, "platform", "win32")
    lau = Launcher()
    proc = FakeProcess(100)
    proc.done.set()
    lau.current = Running("xbox:swbf2", "Battlefront II", proc, followers={200})
    assert lau.stop(force=True) and killed == [(200, True)]


def test_logs_never_carry_keys():
    url = "https://torrentio.strem.fun/resolve/realdebrid/SECRETKEY123/abc/null/0/movie.mkv"
    assert redact(url) == "https://torrentio.strem.fun/…" and "SECRET" not in redact(url)
    assert redact("stremio:///player/eAEBxyz/abc") == "stremio:///player/…"
    assert redact("--fullscreen") == "--fullscreen" and redact("C:\\x\\eden.exe") == "C:\\x\\eden.exe"


def test_czech_dub_is_not_taken_for_english():
    czech = {"name": "[RD+] Torrentio\n1080p", "title": "Konec Oak Street (2026) CZ dabing\n👤 12 💾 2.1 GB",
             "url": "https://x/1"}
    english = {"name": "[RD+] Torrentio\n1080p", "title": "The.End.of.Oak.Street.2026.1080p.WEB-DL\n👤 40 💾 4 GB",
               "url": "https://x/2"}
    found = [streams.parse(czech, "Torrentio", "t", 0), streams.parse(english, "Torrentio", "t", 1)]
    assert found[0].languages == ["cs"] and found[1].languages == ["en"]
    assert streams.rank(found, streams.Preferences(), "movie")[0].index == 1
    assert found[0].public()["languages"] == ["Checo"]


def test_player_warns_when_audio_is_another_language():
    assert player.wrong_audio([{"type": "audio", "lang": "cze"}], "en")
    assert not player.wrong_audio([{"type": "audio", "lang": "cze"}, {"type": "audio", "lang": "eng"}], "en")
    assert not player.wrong_audio([{"type": "audio"}], "en")  # sin etiqueta no se sabe
    assert not player.wrong_audio([{"type": "audio", "lang": "und"}], "en")


class FocusWindows:
    """Orbital (1) al frente; el emulador (pid 20) abre su lista (2) y luego el juego (3)."""

    def __init__(self, fg_title="Orbital - Microsoft Edge", fg_exe="msedge.exe"):
        self.fg = 1
        self.windows = {1: (fg_title, 10, fg_exe, False)}
        self.focused = []
        self.topmost = []

    def open(self, hwnd, title, fullscreen=False):
        self.windows[hwnd] = (title, 20, "eden.exe", fullscreen)

    def foreground(self): return self.fg
    def title(self, h): return self.windows[h][0]
    def pid_of(self, h): return self.windows[h][1]
    def exe_name(self, pid): return next(w[2] for w in self.windows.values() if w[1] == pid)
    def process_tree(self, pid): return {pid}
    def windows_of(self, pids): return [h for h, w in self.windows.items() if w[1] in pids]
    def main_window(self, pids): return next(iter(self.windows_of(pids)), 0)
    def is_fullscreen(self, h): return self.windows[h][3]
    def set_topmost(self, h, on): self.topmost.append((h, on)); return True

    def focus(self, h):
        self.focused.append(h)
        self.fg = h
        return True


class StatusLauncher:
    def __init__(self, status): self._status = status
    def status(self): return self._status


def test_game_ready_detection():
    from orbital.catalog import game_ready
    assert not game_ready([("Eden 0.0.3", False)], "Mario Party Superstars", "Eden")  # la lista de juegos
    assert game_ready([("Eden | Mario Party Superstars | v1.1", False)], "Mario Party Superstars", "Eden")
    assert game_ready([("xemu", True)], "Star Wars: Battlefront II", "xemu")  # pantalla completa
    assert not game_ready([("Cargando shaders…", False)], "Zelda", None)


def test_what_waits_for_the_reveal_starts_after_launch_ready_once():
    win = FocusWindows()
    win.open(3, "Eden | Mario Party Superstars")
    order = []
    bring_game_to_front(StatusLauncher({"id": "x", "pid": 20}), "x", "Mario Party Superstars", "Eden",
                        notify=lambda e: order.append(e["type"]), on_reveal=lambda: order.append("empieza"),
                        timeout=5, win=win, sleep=lambda s: None)
    assert order == ["launch-ready", "empieza"]


def test_loading_screen_covers_the_emulator_until_the_game_is_ready():
    win = FocusWindows()
    win.open(2, "Eden 0.0.3")  # la lista de juegos de Eden: fea, tapada
    events, steps = [], []

    def sleep(seconds):
        steps.append(seconds)
        if len(steps) == 2:
            win.open(3, "Eden | Mario Party Superstars")  # ya el juego

    shown = bring_game_to_front(StatusLauncher({"id": "x", "pid": 20}), "x", "Mario Party Superstars", "Eden",
                                notify=events.append, timeout=5, win=win, sleep=sleep)
    assert shown and win.focused == [3]
    assert win.topmost == [(1, True), (1, False)]  # Orbital encima mientras abría, y luego ya no
    assert events == [{"type": "launch-ready", "id": "x"}]


def test_skip_shows_whatever_is_there():
    import threading
    win = FocusWindows()
    win.open(2, "Eden 0.0.3")
    skip = threading.Event()
    skip.set()  # B en la pantalla de carga
    assert bring_game_to_front(StatusLauncher({"id": "x", "pid": 20}), "x", "Zelda", "Eden", skip=skip,
                               timeout=5, win=win, sleep=lambda s: None)
    assert win.focused == [2] and win.topmost[-1] == (1, False)


def test_game_that_dies_while_loading_leaves_orbital_unpinned():
    win = FocusWindows()
    assert not bring_game_to_front(StatusLauncher(None), "x", "Zelda", timeout=5, win=win, sleep=lambda s: None)
    assert win.topmost == [(1, True), (1, False)] and win.focused == []


def test_never_steals_focus_from_another_app():
    win = FocusWindows(fg_title="Discord", fg_exe="discord.exe")
    win.open(2, "Eden | Zelda")
    assert not bring_game_to_front(StatusLauncher({"id": "x", "pid": 20}), "x", "Zelda", timeout=1, win=win,
                                   sleep=lambda s: None)
    assert win.focused == [] and win.topmost == []  # sin pantalla de carga encima de otra app


def test_waits_for_fullscreen_and_goes_from_black_to_the_game_without_a_transparent_window():
    """El juego ya cargó pero sigue en ventana: se espera a la pantalla completa (sin brinco). Del negro de la pantalla
    de carga al juego, sin volver transparente la ventana de Orbital (eso hacía crecer la memoria de DWM)."""
    win = FocusWindows()
    win.alpha = []
    win.set_alpha = lambda h, a: win.alpha.append(a)  # si alguien la vuelve a usar, la prueba lo ve
    win.open(3, "Eden | Mario Party Superstars", fullscreen=False)
    steps = []

    def sleep(seconds):
        steps.append(seconds)
        if len(steps) == 3:
            win.open(3, "Eden | Mario Party Superstars", fullscreen=True)

    assert bring_game_to_front(StatusLauncher({"id": "x", "pid": 20}), "x", "Mario Party Superstars", "Eden",
                               timeout=5, win=win, sleep=sleep, pinned=1)
    assert len(steps) >= 3  # no cortó mientras seguía en ventana
    assert win.focused == [3] and win.topmost == [(1, False)]  # ya venía fijada desde antes de lanzar
    assert win.alpha == []  # nunca transparente


def test_video_waits_for_the_first_frame_not_the_black_window():
    """mpv abre su ventana negra al instante; Orbital tapa hasta que hay imagen."""
    win = FocusWindows()
    win.open(3, "The Simpsons · T8 E23", fullscreen=True)
    frames = []
    steps = []

    def sleep(seconds):
        steps.append(seconds)
        if len(steps) == 4:
            frames.append(True)  # llegó la primera imagen

    assert bring_game_to_front(StatusLauncher({"id": "media:player", "pid": 20}), "media:player", "The Simpsons · T8 E23",
                               timeout=5, win=win, sleep=sleep, pinned=1, ready_check=lambda: bool(frames))
    assert len(steps) >= 4 and win.focused == [3]


def test_xenia_waits_for_the_game_not_for_fullscreen():
    from orbital.catalog import game_ready
    empty = "Xenia-canary-netplay (netplay_canary_experimental@a8b2a5a8e on Oct 10 2026)"
    assert not game_ready([(empty, True)], "Call of Duty - Black Ops II", "Xenia")
    assert game_ready([(empty + " | COD: Black Ops II <415608C3> v1.0", True)], "Call of Duty - Black Ops II", "Xenia")
    assert game_ready([("xemu", True)], "Star Wars: Battlefront II", "xemu")  # los demás: pantalla completa basta


class _Win:
    """Ventanas falsas: Orbital (1) y el juego (2, luego 3 cuando el emulador recrea su ventana)."""

    def __init__(self):
        self.fg, self.game, self.focused = 1, 3, []

    def foreground(self):
        return self.fg

    def title(self, hwnd):
        return "Orbital - Edge" if hwnd == 1 else "xemu"

    def exe_name(self, pid):
        return "msedge.exe" if pid == 1 else "xemu.exe"

    def pid_of(self, hwnd):
        return hwnd

    def process_tree(self, pid):
        return {pid}

    def main_window(self, pids):
        return self.game

    def focus(self, hwnd):
        self.focused.append(hwnd)
        self.fg = hwnd
        return True


class _Launcher:
    def __init__(self):
        self.current = {"id": "emu:xbox:1", "title": "Battlefront II", "pid": 50}

    def status(self):
        return self.current


def test_game_goes_back_in_front_if_orbital_covers_it():

    win, launcher = _Win(), _Launcher()
    clock = iter(range(1000))
    fixed = focus_mod.keep_game_in_front(launcher, "emu:xbox:1", win, lambda: False, seconds=3,
                                         sleep=lambda s: None, clock=lambda: next(clock) * .3)
    assert fixed == 1 and win.focused == [3]  # una vez: después el juego ya está al frente


def test_guard_sends_orbital_behind_when_it_covers_the_focused_game():
    """El juego tiene el foco pero Orbital se VE encima (Windows la dejó arriba al quitarle el
    "siempre encima"): Orbital va detrás del juego."""

    win, launcher = _Win(), _Launcher()
    win.fg = 3
    win.below = []
    win.window_at_center = lambda: 3 if win.below else 1
    win.place_below = lambda h, above: win.below.append((h, above)) or True
    clock = iter(range(1000))
    fixed = focus_mod.keep_game_in_front(launcher, "emu:xbox:1", win, lambda: False, seconds=3,
                                         sleep=lambda s: None, clock=lambda: next(clock) * .3)
    assert fixed == 1 and win.below == [(1, 3)] and win.focused == []  # ya tenía el foco


def test_reveal_leaves_orbital_behind_the_game():
    win = FocusWindows()
    win.below = []
    win.place_below = lambda h, above: win.below.append((h, above)) or True
    win.open(3, "Eden | Zelda", fullscreen=True)
    assert bring_game_to_front(StatusLauncher({"id": "x", "pid": 20}), "x", "Zelda", "Eden",
                               timeout=5, win=win, sleep=lambda s: None, pinned=1)
    assert win.below == [(1, 3)]  # sin "siempre encima", detrás del juego (no encima de él)


def test_instant_ready_still_lets_the_loading_screen_finish_its_entrance():
    """xemu abre a pantalla completa al instante: la salida esperaba 0 s y cortaba la entrada a medias."""
    win = FocusWindows()
    win.open(3, "xemu | v0.8.137", fullscreen=True)
    now, steps, events = [100.0], [], []

    def sleep(seconds):
        steps.append(seconds)
        now[0] += seconds

    def notify(event):
        events.append((event, now[0] - 100))

    assert bring_game_to_front(StatusLauncher({"id": "x", "pid": 20}), "x", "Star Wars: Battlefront II", "xemu",
                               notify=notify, timeout=5, win=win, sleep=sleep, pinned=1, clock=lambda: now[0])
    assert events == [({"type": "launch-ready", "id": "x"}, focus_mod.MIN_LOADING)]


def _reveal_with_art(art_wait):
    """Un juego listo al instante; devuelve a qué segundo llegó launch-ready."""
    win = FocusWindows()
    win.open(3, "xemu | v0.8.137", fullscreen=True)
    now, events = [100.0], []

    def sleep(seconds):
        now[0] += seconds

    bring_game_to_front(StatusLauncher({"id": "x", "pid": 20}), "x", "Dune", "xemu", notify=lambda e: events.append(now[0] - 100),
                        timeout=5, win=win, sleep=sleep, pinned=1, clock=lambda: now[0], art_wait=lambda: art_wait(now[0] - 100))
    return events[0]


def test_loading_screen_waits_until_its_art_has_been_seen():
    """Una película en caché abría en 2 s y el fondo llegaba después: la pantalla se iba sin que se viera."""
    shown_at = 2.6  # el fondo se pintó a los 2.6 s: se queda ART_DWELL más
    ready = _reveal_with_art(lambda t: .2 if t < shown_at else max(0.0, shown_at + focus_mod.ART_DWELL - t))
    assert shown_at + focus_mod.ART_DWELL <= ready < shown_at + focus_mod.ART_DWELL + .3


def test_art_that_never_arrives_does_not_hold_the_loading_screen_forever():
    ready = _reveal_with_art(lambda t: .2)
    assert ready == pytest.approx(focus_mod.MIN_LOADING + focus_mod.ART_WAIT, abs=.3)


def test_no_art_notice_means_no_extra_wait():
    assert _reveal_with_art(lambda t: 0.0) == focus_mod.MIN_LOADING


def test_sessions_art_wait():
    from orbital.sessions import Sessions
    s = Sessions.__new__(Sessions)
    s._art_pending_at = s._art_shown_at = None
    assert s.art_wait(now=10) == 0  # sin aviso de la interfaz (iPhone, voz): no espera
    s.art(False)
    s._art_pending_at = 10.0
    assert s.art_wait(now=11) > 0 and s.art_wait(now=200) == 0  # un aviso viejo no cuenta
    s.art(True)
    s._art_shown_at = 11.0
    assert s.art_wait(now=11.5) == pytest.approx(focus_mod.ART_DWELL - .5) and s.art_wait(now=13) == 0


def test_guard_respects_home_and_closed_games():

    win, launcher = _Win(), _Launcher()
    clock = iter(range(1000))
    assert focus_mod.keep_game_in_front(launcher, "emu:xbox:1", win, lambda: True, seconds=3,
                                        sleep=lambda s: None, clock=lambda: next(clock) * .3) == 0  # pediste Orbital
    launcher.current = None
    clock = iter(range(1000))
    assert focus_mod.keep_game_in_front(launcher, "emu:xbox:1", win, lambda: False, seconds=3,
                                        sleep=lambda s: None, clock=lambda: next(clock) * .3) == 0  # se cerró


def test_batch_launcher_quotes_cmd_specials():
    """Eden/Xenia van por un .cmd: «A&B.xci» sin comillas partía el comando en el «&»."""
    from orbital.launcher import batch_cmdline

    sep = "\\"
    line = batch_cmdline([f"C:{sep}e{sep}launch-eden.cmd", "-f", "-g", f"C:{sep}r{sep}A&B.xci", f"C:{sep}x y{sep}a^b.xci"])
    assert line == f'C:{sep}e{sep}launch-eden.cmd -f -g "C:{sep}r{sep}A&B.xci" "C:{sep}x y{sep}a^b.xci"'
    assert batch_cmdline([f"C:{sep}d d{sep}"]) == f'"C:{sep}d d{sep}{sep}"'


def test_double_launch_does_not_open_a_second_copy(library):
    """A dos veces mientras el emulador carga (aún sin ventana): una sola copia."""
    rom = next(i for i in library.items() if i.runners)
    library.sessions.launch(rom.id)
    library.launcher.current["pid"] = 1234
    library.sessions.launch(rom.id)
    assert len(library.launcher.ran) == 1


def _resolution_rig(library, monkeypatch):
    """La tele a 4K de mentiras: anota cada cambio (y "emulador" al abrirlo), sin tocar nada real."""
    import sys

    from orbital import display, sessions

    order = []
    fake = display.GameResolution(read=lambda: (3840, 2160, 60), modes=lambda: {(1920, 1080, 60)},
                                  apply=lambda mode: order.append(mode or "4K") or True)
    monkeypatch.setattr(sessions.display, "resolution", fake)
    monkeypatch.setattr(sys, "platform", "win32")
    monkeypatch.setattr(library.sessions, "to_front", lambda *args, **kwargs: False)
    # Con win32 de mentiras, ni la ventana real de Orbital al frente ni los contadores reales de Windows.
    monkeypatch.setattr(sessions.system, "bring_to_front", lambda *args, **kwargs: False)
    monkeypatch.setattr(sessions.health, "note_dwm", lambda moment: None)
    monkeypatch.setattr(library.sessions, "_guard_resolution", lambda: None)  # el vigilante tiene su prueba
    run = library.launcher.run
    monkeypatch.setattr(library.launcher, "run", lambda argv, cwd=None: order.append("emulador") or run(argv, cwd))
    rom = next(i for i in library.items() if i.runners)
    return order, fake, rom


def test_resolution_drops_before_the_emulator_opens(library, monkeypatch):
    """La tele baja a 1080p ANTES de abrir el emulador: crea su imagen del tamaño de la pantalla y no la rehace. Bajarla
    en el negro tras la pantalla de carga (con el juego ya a 4K) dejaba solo su cuarto de arriba a la izquierda en la
    tele, como con zoom (visto el 2026-10-27 con Ryujinx, Eden, xemu, Dolphin y Xenia)."""
    import pytest

    order, fake, rom = _resolution_rig(library, monkeypatch)
    rom.system = "switch"
    library.sessions.launch(rom.id)
    assert order == [(1920, 1080, 60), "emulador"]

    library.launcher.finish(600)  # al terminar, de vuelta a 4K
    assert order[-1] == "4K"

    def broken(argv, cwd=None):
        raise OSError("no abre")

    monkeypatch.setattr(library.launcher, "run", broken)
    with pytest.raises(OSError):
        library.sessions.launch(rom.id)
    assert order[-2:] == [(1920, 1080, 60), "4K"] and fake.lowered is None  # si no abre, la tele no se queda en 1080p


def test_only_switch_and_xbox_360_play_lowered(library, monkeypatch):
    """Cada cambio es un parpadeo de la tele: solo los que más exigen. Xbox, GameCube, Steam… a la de la pantalla."""
    order, fake, rom = _resolution_rig(library, monkeypatch)
    for system in ("snes", "xbox", "gc", "gamecube", "ps2"):
        rom.system = system
        library.sessions.launch(rom.id)
        library.launcher.finish(600)
    library.sessions.launch("steam:367520")
    assert "4K" not in order and (1920, 1080, 60) not in order

    rom.system = "xbox360"
    library.sessions.launch(rom.id)
    assert order[-2:] == [(1920, 1080, 60), "emulador"]


def test_lowered_tv_comes_back_before_opening_anything_else(library, monkeypatch):
    """Con la tele en 1080p por un juego de Switch, abrir otra cosa sin cerrarlo (o perderse el aviso de cierre) la
    regresa ANTES de abrirla: nada más se abre en 1080p."""
    order, fake, rom = _resolution_rig(library, monkeypatch)
    rom.system = "switch"
    library.sessions.launch(rom.id)
    library.sessions.launch("steam:367520", keep=True)
    assert order[-1] == "4K" and fake.lowered is None


def test_setting_off_never_lowers(library, monkeypatch):
    order, fake, rom = _resolution_rig(library, monkeypatch)
    rom.system = "switch"
    library.sessions.state.set_setting("game_resolution", "native")
    library.sessions.launch(rom.id)
    assert order == ["emulador"]


def test_resolution_guard_restores_when_the_game_is_gone(library, monkeypatch):
    """Si el aviso de cierre se pierde, el vigilante regresa la tele: dos revisiones seguidas sin el juego (una sola
    no, para no cortar un reintento o un reinicio con jugadores)."""
    from orbital import display, sessions

    order = []
    fake = display.GameResolution(read=lambda: (3840, 2160, 60), modes=lambda: {(1920, 1080, 60)},
                                  apply=lambda mode: order.append(mode or "4K") or True)
    monkeypatch.setattr(sessions.display, "resolution", fake)
    fake.for_game()
    library.sessions._resolution_for = "switch:x"
    statuses = iter([{"id": "switch:x"}, None, {"id": "switch:x"}, None, {"id": "media:player"}])
    monkeypatch.setattr(library.launcher, "status", lambda: next(statuses))
    library.sessions._guard_resolution(sleep=lambda s: None)
    assert fake.lowered is None and order == [(1920, 1080, 60), "4K"]  # a la quinta: dos seguidas sin el juego


def test_missing_emulator_keeps_the_running_game(library, tmp_path):
    """Si el emulador ya no está, lo que estaba abierto no se cierra antes de avisar."""
    import pytest

    rom = next(i for i in library.items() if i.runners)
    rom.runners[0].argv[0] = str(tmp_path / "borrado" / "retroarch.exe")
    library.sessions.launch("steam:367520")
    closed = []
    library.sessions.before_launch = closed.append
    with pytest.raises(FileNotFoundError):
        library.sessions.launch(rom.id)
    assert closed == [] and library.launcher.current["id"] == "steam:367520"


@pytest.mark.reloj  # mide segundos de reloj: fuera de la pasada antes de actualizar, sí en la CI
def test_measuring_windows_memory_never_holds_the_launch(monkeypatch):
    """Los contadores de DWM tardan hasta medio minuto: medir va en su hilo (antes la pantalla de carga se quedaba)."""
    from orbital import health

    started = threading.Event()
    monkeypatch.setattr(health, "dwm_gpu_mb", lambda: started.wait(5) and None)
    t0 = time.monotonic()
    health.note_dwm("antes de abrir algo")
    assert time.monotonic() - t0 < .5
    started.set()


def test_xemu_keeps_the_loading_screen_until_its_window_has_a_picture():
    """xemu abre a pantalla completa y arranca la consola en negro 2,5–5 s: la pantalla de carga sigue hasta ver el juego
    (dos lecturas seguidas: el cuadro suelto al pasar a pantalla completa no cuenta)."""
    win = FocusWindows()
    win.open(3, "xemu | v0.8.137", fullscreen=True)
    seen = iter([False, True, False, False, True, True])
    win.has_picture = lambda hwnd: next(seen, True)
    now, events = [100.0], []

    def sleep(seconds):
        now[0] += seconds

    assert bring_game_to_front(StatusLauncher({"id": "x", "pid": 20}), "x", "Star Wars: Battlefront II", "xemu",
                               notify=lambda e: events.append(now[0] - 100), timeout=20, win=win, sleep=sleep, pinned=1,
                               clock=lambda: now[0])
    assert next(seen, "fin") == "fin"  # leyó las seis: no se dio por listo con el destello de la segunda
    assert events  # y al final sí: la pantalla de carga hace su salida


def test_a_game_that_stays_black_is_shown_anyway():
    win = FocusWindows()
    win.open(3, "xemu | v0.8.137", fullscreen=True)
    reads = []
    win.has_picture = lambda hwnd: reads.append(1) or False
    clock = [0.0]
    focus_mod.time, real = type("T", (), {"time": staticmethod(lambda: clock[0])}), focus_mod.time
    try:
        def sleep(seconds):
            clock[0] += seconds
        assert bring_game_to_front(StatusLauncher({"id": "x", "pid": 20}), "x", "Halo", "xemu", timeout=60, win=win,
                                   sleep=sleep, pinned=1, clock=lambda: clock[0])
    finally:
        focus_mod.time = real
    assert len(reads) <= focus_mod.PICTURE_WAIT / .3 + 2  # con tope: no se queda los 60 s


def test_cloud_game_ends_when_its_window_drops_the_name_even_if_the_app_stays():
    """GeForce NOW: al salir del juego la app sigue abierta en su biblioteca. Antes el juego quedaba «en curso» para siempre."""
    ended, playing = [], [False]
    lau = Launcher(on_exit=lambda *args: ended.append(args))
    lau.POLL = .02
    closed = []
    lau.track_exe("gfn:1", "Hogwarts Legacy", "GeForceNOW.exe", runner="GeForce NOW", alive=lambda: playing[0], start_timeout=2,
                  on_end=lambda: closed.append(1))
    time.sleep(.1)
    assert lau.status()["id"] == "gfn:1" and not ended  # abriendo: todavía no cuenta como cerrado
    playing[0] = True  # la ventana ya dice «Hogwarts Legacy on GeForce NOW»
    time.sleep(.1)
    playing[0] = False  # saliste del juego: la app vuelve a su biblioteca
    assert wait_for(lambda: ended)
    assert ended[0][:2] == ("gfn:1", "Hogwarts Legacy") and lau.status() is None
    assert closed == [1]  # y la app se cierra (se quedaba en su biblioteca gastando detrás de Orbital)


def test_retitle_names_what_is_open_and_its_busy_mark(tmp_path):
    """«la película» mientras llegaba la ficha: al llegar, lo abierto y la marca del vigilante dicen el nombre."""
    import json as _json

    from orbital.launcher import Launcher, Running

    mark = tmp_path / "busy.json"
    launcher = Launcher(marker=mark)
    launcher.current = Running("media:stremio", "la película", None, exe="stremio.exe")
    assert launcher.retitle("la película", "Interstellar")
    assert launcher.status()["title"] == "Interstellar"
    assert _json.loads(mark.read_text(encoding="utf-8"))["title"] == "Interstellar"
    assert not launcher.retitle("la película", "Otra")  # ya no se llama así: no se toca
    launcher.current = None


def test_game_open_cuenta_juegos_y_no_el_reproductor():
    lau = Launcher()
    assert lau.game_open() is False  # nada abierto
    lau.current = Running("switch:mk8", "Mario Kart 8 Deluxe", FakeProcess(7), runner="switch-eden")
    assert lau.game_open() is True
    lau.current = Running(launcher_mod.PLAYER_ID, "Los Simpson", FakeProcess(8), runner="Reproductor")
    assert lau.game_open() is False  # una película o la TV no es un juego
