"""Un juego que sigue abierto pero sin ventana (escondida o perdida): Orbital ya no contesta «ok» sin que pase nada."""
import time

from fastapi.testclient import TestClient

from orbital.api import play
from orbital.launcher import Launcher, Running
from orbital.server import create_app


def app(library):
    return TestClient(create_app(library.config, library), base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1))


def hidden_game(library, monkeypatch, started):
    """Hades abierto desde `started` (time.time) y Volver no encuentra su ventana."""
    hades = library.get("steam:1145360")
    running = {"id": hades.id, "title": hades.title, "managed": True, "started": started, "runner": None, "pid": 4242}
    state = {"running": running, "stopped": 0, "launched": 0}
    monkeypatch.setattr(library.launcher, "status", lambda: state["running"])

    def stop(force=False):
        state["stopped"] += 1
        state["running"] = None
        return True

    monkeypatch.setattr(library.launcher, "stop", stop)
    monkeypatch.setattr(library.sessions, "launch",
                        lambda *a, **k: state.__setitem__("launched", state["launched"] + 1) or hades)
    return hades, state


def test_volver_a_un_juego_sin_ventana_dice_no_window_en_vez_de_ok(library, monkeypatch):
    hades, state = hidden_game(library, monkeypatch, started=time.time() - 600)
    with app(library) as c:
        monkeypatch.setattr(c.app.state.shell, "resume", lambda: False)
        res = c.post("/api/launch", json={"id": hades.id})
        assert res.status_code == 409
        detail = res.json()["detail"]
        assert detail["code"] == "no_window" and detail["id"] == hades.id
        assert detail["message"] == f"No encuentro la ventana de {hades.title}"
        assert state["launched"] == 0 and state["stopped"] == 0  # ni otra copia ni cerrarlo sin preguntar
        # /api/ui/resume (A en «Volver al juego») dice lo mismo
        assert c.post("/api/ui/resume").json() == {"ok": False, "reason": "no_window"}


def test_recien_abierto_sin_ventana_sigue_abriendose(library, monkeypatch):
    """Los primeros segundos aún no hay ventana: eso no es «perdida» (la pantalla de carga lo cubre)."""
    hades, state = hidden_game(library, monkeypatch, started=time.time() - 2)
    with app(library) as c:
        monkeypatch.setattr(c.app.state.shell, "resume", lambda: False)
        assert c.post("/api/launch", json={"id": hades.id}).status_code == 200
    assert state["launched"] == 1


def test_abrir_otra_vez_cierra_la_copia_sin_ventana_y_abre_una_nueva(library, monkeypatch):
    hades, state = hidden_game(library, monkeypatch, started=time.time() - 600)
    with app(library) as c:
        monkeypatch.setattr(c.app.state.shell, "resume", lambda: (_ for _ in ()).throw(AssertionError("no se vuelve")))
        res = c.post("/api/launch", json={"id": hades.id, "again": True})
    assert res.status_code == 200 and state["stopped"] == 1 and state["launched"] == 1


def test_volver_a_algo_que_ya_se_cerro_dice_gone(library, monkeypatch):
    monkeypatch.setattr(library.launcher, "status", lambda: None)
    with app(library) as c:
        monkeypatch.setattr(c.app.state.shell, "resume", lambda: False)
        assert c.post("/api/ui/resume").json() == {"ok": False, "reason": "gone"}


def test_con_ventana_se_vuelve_como_siempre(library, monkeypatch):
    hades, state = hidden_game(library, monkeypatch, started=time.time() - 600)
    with app(library) as c:
        monkeypatch.setattr(c.app.state.shell, "resume", lambda: True)
        assert c.post("/api/launch", json={"id": hades.id}).json() == {"ok": True, "resumed": True}
    assert state["launched"] == 0


class Gone:
    pid = 77

    def poll(self):
        return 0


def test_status_suelta_un_proceso_que_ya_termino_sin_relevo():
    lau = Launcher()
    lau.GONE_AFTER = .05
    lau.current = Running("xbox:swbf2", "Battlefront II", Gone())  # type: ignore[arg-type]
    assert lau.status() is not None  # dentro del margen del relevo: aún puede seguir en otro proceso
    time.sleep(.08)
    assert lau.status() is None


def test_status_no_suelta_un_juego_que_siguio_en_otro_proceso_ni_uno_que_se_relanza():
    lau = Launcher()
    lau.GONE_AFTER = 0
    followed = Running("xbox:swbf2", "Battlefront II", Gone(), followers={200})  # type: ignore[arg-type]
    lau.current = followed
    time.sleep(.01)
    assert (lau.status() or {}).get("pid") == 200
    switching = Running("xbox:swbf2", "Battlefront II", Gone(), switching=True)  # type: ignore[arg-type]
    lau.current = switching
    time.sleep(.01)
    assert lau.status() is not None


def test_el_margen_de_arranque_es_mayor_que_el_de_la_pantalla_de_carga():
    assert play.STILL_OPENING >= 15
