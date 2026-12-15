from __future__ import annotations

import pytest

from orbital.catalog import Catalog
from orbital.config import parse_config


@pytest.fixture(autouse=True)
def _no_network_art(monkeypatch, tmp_path):
    """Las pruebas nunca salen a internet a buscar portadas ni tocan el arte real del usuario."""
    monkeypatch.setattr("orbital.library.media.default_root", lambda: tmp_path / "media")
    monkeypatch.setattr(Catalog, "scrape_art", lambda self, background=False: 0)


@pytest.fixture(autouse=True)
def _no_real_nds_cache(monkeypatch, tmp_path):
    """El .nds de un zip para el iPhone (DS-Z, C6) se saca a la caché de la prueba, nunca a la de verdad (LOCALAPPDATA)."""
    monkeypatch.setattr("orbital.phone_games.NDS_CACHE_ROOT", tmp_path / "cache")


@pytest.fixture(autouse=True)
def _no_real_ryujinx(monkeypatch, tmp_path):
    """Ninguna prueba lee el Ryujinx de verdad del equipo (`%APPDATA%/Ryujinx`): desde que un juego sin número en el
    nombre lo busca en sus fichas (14 dic 2026), las de esta TV le daban actualizaciones a los juegos de mentira."""
    monkeypatch.setenv("APPDATA", str(tmp_path / "appdata"))


@pytest.fixture(autouse=True)
def _no_real_hardware(monkeypatch):
    """Ninguna prueba cambia el volumen, el brillo o el modo de energía de la consola de verdad
    (un comando de voz «pon el volumen en 9999» en una prueba lo hacía)."""
    from orbital import quick

    fake = {"level": 50, "muted": False, "brightness": 50, "mode": "balanced"}

    def set_volume(level=None, muted=None):
        if level is not None:
            fake["level"] = max(0, min(100, int(level)))
        if muted is not None:
            fake["muted"] = bool(muted)
        return {"level": fake["level"], "muted": fake["muted"]}

    def set_brightness(level):
        fake["brightness"] = max(0, min(100, int(level)))
        return fake["brightness"]

    monkeypatch.setattr(quick, "volume", lambda: {"level": fake["level"], "muted": fake["muted"]})
    monkeypatch.setattr(quick, "set_volume", set_volume)
    monkeypatch.setattr(quick, "brightness", lambda: fake["brightness"])
    monkeypatch.setattr(quick, "set_brightness", set_brightness)
    monkeypatch.setattr(quick, "power_mode", lambda: fake["mode"])
    monkeypatch.setattr(quick, "set_power_mode", lambda mode: fake.update(mode=mode) or mode)


@pytest.fixture(autouse=True)
def _no_real_foreground(monkeypatch):
    """Ninguna prueba mira qué ventana tiene al frente el equipo de verdad: en la máquina Windows de GitHub siempre había
    otra (no Orbital), la TV le contaba al iPhone «otra ventana» y tres pruebas del control fallaron ahí por días, solo en
    Windows (15 dic 2026). Las que necesitan otra ventana al frente la fingen con su propio `win`."""
    monkeypatch.setattr("orbital.windows.foreground", lambda: 0)


@pytest.fixture(autouse=True)
def _no_real_tailscale(monkeypatch):
    """Ninguna prueba le pregunta al Tailscale de verdad del equipo: en la Mac de pruebas, con el túnel cerrado, el QR del
    iPhone no salía y seis pruebas de llaves fallaban solo ahí (1 dic 2026)."""
    from orbital import alexa_setup

    monkeypatch.setattr(alexa_setup, "tailscale_exe", lambda: None)


@pytest.fixture(autouse=True)
def _no_real_machine_actions(monkeypatch):
    """Ninguna prueba apaga el equipo ni toca la música de verdad (cerrar programas y actualizar se
    prueban con sus propios dobles: test_memory, test_updater)."""
    from orbital import music, system

    monkeypatch.setattr(system, "power", lambda action: None)
    monkeypatch.setattr(system, "online", lambda: True)  # sin salir a Internet a preguntar
    monkeypatch.setattr(music, "command", lambda action: False)


@pytest.fixture(autouse=True)
def _no_real_taskbar(monkeypatch):
    """Ninguna prueba esconde la barra de tareas de verdad (las ventanas de Orbital de mentiras la esconderían) ni mueve el
    puntero de la tele."""
    from orbital import sessions, windows

    calls: list[bool] = []
    monkeypatch.setattr(windows, "set_taskbar_visible", lambda visible: calls.append(visible) or 1)
    monkeypatch.setattr(windows, "park_cursor", lambda: None)
    monkeypatch.setattr(sessions, "_taskbar_hidden", False)
    return calls


@pytest.fixture(autouse=True)
def _no_real_screenshots(monkeypatch):
    """Ninguna prueba toma capturas de tu pantalla de verdad («toma una captura» por voz lo hacía)."""
    from orbital import capture

    monkeypatch.setattr(capture, "_game_bar_screenshot", lambda: None)
    monkeypatch.setattr(capture, "_gdi_screenshot", lambda folder, name: None)


@pytest.fixture(autouse=True)
def _no_real_para_ti(monkeypatch):
    """Ninguna prueba habla con Trakt, TMDB, RAWG, JustWatch, el TSV de Netflix o la tienda de Steam
    de verdad (test_foryou y test_charts ponen sus dobles)."""
    from orbital import foryou, net
    from orbital.library import charts, rawg, tmdb, trakt

    net.reset()  # ningún servicio queda «caído» de una prueba a otra

    def offline(url, **kwargs):
        raise net.NetError(f"Sin conexión (pruebas): {url}")

    def offline_open(url, timeout=None):
        raise net.NetError(f"Sin conexión (pruebas): {url}")

    for module in (trakt, tmdb, rawg, charts):
        monkeypatch.setattr(module, "http_json", offline)
    monkeypatch.setattr(charts, "_open", offline_open)
    monkeypatch.setattr(foryou.ForYou, "logo_dark", lambda self, url: None)


@pytest.fixture(autouse=True)
def _no_real_updating_flag(monkeypatch, tmp_path):
    """Ninguna prueba toca la marca de «actualizando» de verdad: el actualizador corre estas pruebas mientras la
    tiene puesta, y si una prueba la borrara el vigilante podría reiniciar a Orbital a media actualización."""
    from orbital import supervisor

    monkeypatch.setattr(supervisor, "updating_flag", lambda: tmp_path / "updating-flag")


@pytest.fixture(autouse=True)
def _no_real_tv(monkeypatch):
    """Ninguna prueba baja la lista de canales ni les pide video de verdad (test_tv pone sus dobles)."""
    from orbital import net
    from orbital.library import iptv, iptv_health, iptv_logos

    def offline(*args, **kwargs):
        raise net.NetError("Sin conexión (pruebas)")

    def unreachable(*args, **kwargs):
        raise iptv_health.Unreachable("Sin conexión (pruebas)")

    monkeypatch.setattr(iptv, "download", offline)
    monkeypatch.setattr(iptv_health, "fetch", unreachable)
    monkeypatch.setattr(iptv_logos, "download_logo", offline)


@pytest.fixture(autouse=True)
def _no_real_web_art(monkeypatch, tmp_path):
    """Ninguna prueba baja arte de internet ni escribe en el caché real (remote_art.py)."""
    from orbital import net, remote_art

    def offline(url, timeout=10):
        raise net.NetError(f"Sin conexión (pruebas): {url}")

    monkeypatch.setattr(remote_art, "fetch", offline)
    monkeypatch.setattr(remote_art, "cache_root", lambda: tmp_path / "art-web")
    remote_art._misses.clear()


@pytest.fixture(autouse=True)
def _no_real_emulator_updates(monkeypatch):
    """Ninguna prueba pregunta a GitHub por versiones ni baja (o instala) un emulador de verdad."""
    from orbital import emulator_updates, net

    def offline(*args, **kwargs):
        raise net.NetError("Sin conexión (pruebas)")

    monkeypatch.setattr(emulator_updates, "http_get_json", offline)
    monkeypatch.setattr(emulator_updates, "download", offline)
    monkeypatch.setattr(emulator_updates, "file_version", lambda exe: None)


@pytest.fixture(autouse=True)
def _no_real_ytdlp(monkeypatch, tmp_path):
    """Ninguna prueba baja yt-dlp de verdad ni usa el que ya tienes instalado (ni escribe en tu carpeta de Orbital)."""
    from orbital import net, ytdlp

    def offline(*args, **kwargs):
        raise net.NetError("Sin conexión (pruebas)")

    monkeypatch.setattr(ytdlp, "tools_dir", lambda: tmp_path / "tools")
    monkeypatch.setattr(ytdlp, "http_get_json", offline)
    monkeypatch.setattr(ytdlp, "http_get_text", offline)
    monkeypatch.setattr(ytdlp, "download", offline)
    monkeypatch.setattr(ytdlp, "which", lambda name: None)


def listed_registry(*entries):
    """Tus complementos con su manifiesto ya leído: [{"transportUrl", "manifest"}] (lo que antes daba la cuenta de
    Stremio). Nunca sale a internet; un manifiesto raro se salta como con uno de verdad."""
    from orbital.library import addons

    found = [e for e in entries if isinstance(e, dict) and isinstance(e.get("transportUrl"), str)]
    manifests = {addons.manifest_url(e["transportUrl"]): e.get("manifest") for e in found}

    class Listed(addons.AddonRegistry):
        def _manifest(self, url):
            return manifests.get(url), True

    return Listed(own=lambda: [e["transportUrl"] for e in found])


class FakeLauncher:
    def __init__(self):
        self.opened: list[str] = []
        self.ran: list[list[str]] = []
        self.current = None
        self.on_exit = None
        self.steam_appids: list[int | None] = []
        self.last_stopped_by_user = False
        self.last_was_already_open = False

    def open_uri(self, uri):
        self.opened.append(uri)

    def run(self, argv, cwd=None):
        self.ran.append(argv)
        return object()  # basta con que no sea None: cuenta como proceso propio

    def track_exe(self, item_id, title, exe, runner=None, alive=None, start_timeout=None, on_end=None):
        self.current = {"id": item_id, "title": title, "managed": True, "runner": runner, "exe": exe}

    def track(self, item_id, title, process, steam_appid=None, runner=None):
        self.steam_appids.append(steam_appid)
        self.current = {"id": item_id, "title": title, "managed": process is not None, "runner": runner}

    def status(self):
        return self.current

    def retitle(self, old, new):
        if self.current is not None and self.current["title"] == old:
            self.current = {**self.current, "title": new}
            return True
        return False

    def finish(self, seconds):
        """Simula que el juego en curso se cerró tras `seconds` segundos."""
        cur, self.current = self.current, None
        self.on_exit(cur["id"], cur["title"], seconds)

    def stop(self, force=False):
        was = self.current is not None and self.current["managed"]
        self.current = None
        return was


def write_steam(root, games):
    apps = root / "steamapps"
    apps.mkdir(parents=True)
    (apps / "libraryfolders.vdf").write_text(
        '"libraryfolders"\n{\n\t"0"\n\t{\n\t\t"path"\t\t"%s"\n\t}\n}\n' % str(root).replace("\\", "\\\\")
    )
    for appid, name in games.items():
        (apps / f"appmanifest_{appid}.acf").write_text(
            f'"AppState"\n{{\n\t"appid"\t\t"{appid}"\n\t"name"\t\t"{name}"\n}}\n'
        )


@pytest.fixture
def library(tmp_path):
    steam_root = tmp_path / "Steam"
    write_steam(steam_root, {
        "367520": "Hollow Knight",
        "1145360": "Hades",
        "1493710": "Proton Experimental",
    })
    roms = tmp_path / "roms"
    (roms / "sub").mkdir(parents=True)
    (roms / "Super Mario World (USA).sfc").write_bytes(b"")
    (roms / "sub" / "Chrono_Trigger [!].smc").write_bytes(b"")
    (roms / "notes.txt").write_text("x")
    cfg = parse_config({
        "server": {"token": "secreto"},
        "steam": {"path": str(steam_root)},
        "stremio": {"executable": "stremio-test"},
        "esde": {"enabled": False},
        "detect": {"enabled": False},
        "emulators": [{
            "id": "snes", "name": "Super Nintendo", "executable": "retroarch",
            "args": ["-L", "snes9x", "{rom}"], "rom_dirs": [str(roms)], "extensions": ["sfc", ".SMC"],
        }],
        "apps": [{"id": "yt", "name": "YouTube", "target": "https://youtube.com/tv", "category": "media"}],
    })
    catalog = Catalog(cfg, FakeLauncher())
    catalog.refresh()
    return catalog


@pytest.fixture(autouse=True)
def offline_cinemeta(monkeypatch):
    """Las pruebas nunca van a internet: el catálogo público de Stremio responde vacío."""
    from orbital.library import cinemeta

    monkeypatch.setattr(cinemeta.Cinemeta, "_get", lambda self, path: {"metas": []})
    from orbital.watch import library as watch_library  # F6: la espera vive en la pieza de la biblioteca

    monkeypatch.setattr(watch_library, "RETRY_SECONDS", 0)


@pytest.fixture(autouse=True)
def no_geforcenow(monkeypatch):
    """Que las pruebas no lean la instalación ni los accesos directos reales de GeForce NOW."""
    from orbital.library import geforcenow

    monkeypatch.setattr(geforcenow, "install_dir", lambda: None)
    monkeypatch.setattr(geforcenow, "read_shortcuts", list)


@pytest.fixture(autouse=True)
def no_installed_mpv(monkeypatch):
    """Que las pruebas no usen el mpv real (puede haber uno instalado en LOCALAPPDATA)."""
    from orbital import player

    monkeypatch.setattr(player, "find_mpv", lambda: None)


@pytest.fixture(autouse=True)
def no_focus_threads(monkeypatch):
    """Que las pruebas no dejen hilos esperando ventanas reales de juegos."""
    from orbital import focus, sessions

    monkeypatch.setattr(focus, "bring_game_to_front", lambda *args, **kwargs: False)
    # Ni fijar "siempre encima" una ventana real de Orbital que esté abierta mientras corren.
    monkeypatch.setattr(sessions.Sessions, "pin", staticmethod(lambda: None))


@pytest.fixture(autouse=True)
def no_real_resolution(monkeypatch):
    """Que ninguna prueba cambie la resolución de la pantalla real: al abrir un emulador se baja a 1080p, y la suite
    sobre la consola de la TV la hacía brincar entre 4K y 1080p (visto el 2026-10-27)."""
    from orbital import display

    monkeypatch.setattr(display, "resolution", display.GameResolution(read=lambda: None, apply=lambda mode: False))
    monkeypatch.setattr(display, "_apply", lambda mode: False)


@pytest.fixture
def make_client(library):
    """Cliente HTTP de la app, como si viniera del propio equipo."""
    from fastapi.testclient import TestClient

    from orbital.server import create_app

    def make(client=("127.0.0.1", 5000)):
        return TestClient(create_app(library.config, library), base_url="http://127.0.0.1:8710", client=client)
    return make


@pytest.fixture(autouse=True)
def _no_real_steam_store(monkeypatch):
    """Ninguna prueba le pregunta a la tienda de Steam (test_steam_store pone su doble)."""
    from orbital.library import steam_store

    monkeypatch.setattr(steam_store, "fetch", lambda appid, lang="es", timeout=10: None)


@pytest.fixture(autouse=True)
def _no_real_gfn_list(monkeypatch):
    """Ninguna prueba baja la lista pública de GeForce NOW."""
    from orbital.library import geforcenow

    monkeypatch.setattr(geforcenow, "fetch_public", lambda: None)


@pytest.fixture(autouse=True)
def _no_real_wikidata(monkeypatch):
    """Ninguna prueba le pregunta a Wikidata ni a Wikipedia."""
    from orbital.library import wiki_games

    monkeypatch.setattr(wiki_games, "lookup", lambda title, lang="es": None)


@pytest.fixture(autouse=True)
def _no_real_subtitle_downloads(monkeypatch):
    """Ningún subtítulo se baja de internet (la «descarga» da la misma URL) y se pone en el mismo hilo."""
    from orbital import player

    monkeypatch.setattr(player, "fetch_subtitle", lambda url: url)
    monkeypatch.setattr(player, "in_background", lambda work: work())


@pytest.fixture(autouse=True)
def _no_real_logo_warming(monkeypatch):
    """Ninguna prueba baja logos de metahub en segundo plano (Para ti los calienta al armar cada lista)."""
    from orbital.foryou import ForYou

    monkeypatch.setattr(ForYou, "_warm_logos", lambda self, items: None)


@pytest.fixture(autouse=True)
def _no_real_studio_logos(monkeypatch):
    """Ninguna prueba pide a TMDB los logos de los estudios en segundo plano."""
    from orbital.foryou import ForYou

    monkeypatch.setattr(ForYou, "_studio_logos", lambda self: {})


@pytest.fixture(autouse=True)
def _voice_log_in_tmp(monkeypatch, tmp_path):
    """El registro de la voz de las pruebas va a una carpeta temporal, nunca al voz.log de verdad."""
    from orbital import voice_log

    monkeypatch.setattr(voice_log, "default_path", lambda: tmp_path / "voz.log")


@pytest.fixture(autouse=True)
def _no_real_app_closing(monkeypatch, request):
    """Ninguna prueba cierra programas de verdad (el modo acompañante del iPhone puede cerrar uno para liberar memoria).
    test_memory prueba el cierre mismo, con taskkill simulado."""
    from orbital import memory

    if request.module.__name__.endswith("test_memory"):
        return

    def refuse(exe, protect_pids=None):
        raise AssertionError(f"una prueba intentó cerrar {exe} de verdad")

    monkeypatch.setattr(memory, "close", refuse)


@pytest.fixture(autouse=True)
def _input_log_in_tmp(monkeypatch, tmp_path):
    """El diagnóstico de la entrada de las pruebas va a una carpeta temporal, nunca al entrada.log de verdad."""
    from orbital import input_log

    monkeypatch.setattr(input_log, "default_path", lambda: tmp_path / "entrada.log")


@pytest.fixture(autouse=True)
def _no_real_global_hotkey(monkeypatch):
    """Ninguna prueba registra Ctrl + Inicio como atajo global de Windows de verdad."""
    from orbital import hotkey

    monkeypatch.setattr(hotkey.KeyboardHome, "start", lambda self: False)
