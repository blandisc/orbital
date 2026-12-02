"""Punto de entrada: `python -m orbital` o `orbital`."""

from __future__ import annotations

import argparse
import logging
import os
import sys
import threading
import time
import urllib.request
from pathlib import Path

from .config import default_config_path, load_config

# uvicorn, el servidor (FastAPI y todas sus rutas) y el kiosko se importan solo en el proceso que sirve: el vigilante
# (supervisor) se queda vivo toda la sesión y antes cargaba todo eso sin usarlo (≈40 MB).

log = logging.getLogger("orbital")

def already_running(url: str) -> bool:
    try:
        with urllib.request.urlopen(url + "/api/health", timeout=1):
            return True
    except OSError:
        return False


def show_running(url: str) -> None:
    # Windows solo deja pasar al frente a quien abriste (este proceso): se le cede ese permiso al Orbital que ya corre,
    # si no su ventana solo parpadeaba en la barra de tareas y el ícono «no hacía nada».
    if sys.platform == "win32":
        try:
            import ctypes

            ctypes.windll.user32.AllowSetForegroundWindow(-1)  # type: ignore[attr-defined]  # ASFW_ANY
        except (AttributeError, OSError):
            pass
    req = urllib.request.Request(url + "/api/ui/show", data=b"{}", method="POST",
                                 headers={"Content-Type": "application/json"})
    try:
        urllib.request.urlopen(req, timeout=3).close()
    except OSError as exc:
        log.warning("No pude mostrar la ventana de Orbital: %s", exc)


def quit_orbital(app) -> None:
    """Cerraste la ventana: Orbital se cierra. Antes, que ningún juego quede congelado ni Orbital
    fijado encima."""
    shell = getattr(getattr(app, "state", None), "shell", None)
    try:
        if shell is not None:
            shell.unpause()
            shell.unpin_orbital()
    except Exception:  # noqa: BLE001
        log.exception("Al cerrar Orbital")
    log.info("Orbital cerrado")
    logging.shutdown()
    os._exit(0)


def wait_until_up(url: str, timeout: float = 20) -> bool:
    deadline = time.time() + timeout
    while True:
        try:
            with urllib.request.urlopen(url + "/api/health", timeout=min(2.0, max(.5, deadline - time.time()))):
                return True
        except OSError:
            if time.time() >= deadline:
                return False
            time.sleep(0.3)


def open_window(url: str) -> None:
    import webview  # type: ignore[import-not-found]  # pywebview, opcional: pip install "orbital[window]"

    webview.create_window("Orbital", url, fullscreen=True)
    webview.start()


def print_diagnostics(catalog) -> None:
    from .library import emulators

    ok, bad = "OK ", "!! "
    print("== Diagnóstico")
    print(f"  {ok if catalog.steam_root else bad}Steam: {catalog.steam_root or 'no encontrado'}")
    lib = catalog.esde
    if catalog.config.esde.enabled:
        print(f"  {ok if lib else bad}ES-DE: {lib.home if lib else 'no encontrado (pon esde.path)'}")
        if lib:
            print(f"     ROMs: {lib.rom_root}   portadas: {lib.media_root}")
    counts: dict[str, int] = {}
    for item in catalog.items():
        counts[item.source] = counts.get(item.source, 0) + 1
    if not catalog.emulators:
        print("  !! No hay emuladores: ni en config.yaml ni detectados (revisa detect.dirs)")
    for emu, alternatives in emulators.split_alternatives(catalog.emulators):
        dirs = ", ".join(str(d) for d in emulators.rom_dirs(emu, lib)) or "sin carpeta"
        print(f"  {emu.name}: {counts.get(emu.id, 0)} juegos en {dirs}")
        for each in [emu, *alternatives]:
            exe = emulators.resolve_executable(each)
            role = "principal" if each is emu else "alternativo (ES-DE o menú Y de Orbital)"
            origin = "detectado" if each.id in catalog.detected else "config.yaml"
            name = emulators.runner_name(each, exe)
            print(f"    {ok if exe else bad}{name} [{role}, {origin}]: {exe or 'NO ENCONTRADO -> ' + each.executable}")


def stremio_command(args, config) -> int:
    from .catalog import STREMIO_KEY, Catalog
    from .library.addons import redact
    from .library.stremio_api import StremioError

    catalog = Catalog(config)
    try:
        if args.action == "login":
            import getpass

            email = input("Correo de Stremio: ").strip()
            password = getpass.getpass("Contraseña (no se guarda): ")
            key = catalog.stremio_client.login(email, password)
            count = catalog.watch.link_stremio(key)
            print(f"Listo: cuenta vinculada, {count} títulos en tu biblioteca.")
        elif args.action == "key":
            count = catalog.watch.link_stremio(args.value)
            print(f"Listo: clave guardada, {count} títulos en tu biblioteca.")
        elif args.action == "logout":
            catalog.watch.unlink_stremio()
            print("Cuenta de Stremio desvinculada de Orbital.")
        elif args.action == "add-addon":
            addon = catalog.watch.add_addon(args.value)
            print(f"Listo: {addon.name} ({', '.join(addon.resources)}). Su dirección se guardó cifrada.")
        elif args.action == "remove-addon":
            print(f"Quitado: {catalog.watch.remove_addon(int(args.value))}")
        elif args.action == "addons":
            own = catalog.watch.own_addons()
            if not own:
                print("No tienes complementos propios. Agrega uno con: orbital stremio add-addon <url>")
            # Solo el servidor: el resto de la dirección suele llevar tus claves.
            for number, url in enumerate(own, 1):
                print(f"  {number}. {redact(url)}")
        else:  # status
            if not catalog.credentials.get(STREMIO_KEY):
                print("Stremio no está vinculado. Usa: orbital stremio login")
                return 1
            catalog.watch.refresh_stremio()
            if catalog.stremio_error:
                print(f"!! {catalog.stremio_error}")
                return 1
            watching = [i for i in catalog.stremio_library() if i.category == "continue"]
            print(f"OK Stremio vinculado: {len(catalog.stremio_library())} títulos, {len(watching)} en Seguir viendo")
            for item in sorted(watching, key=lambda i: i.last_watched or 0, reverse=True)[:10]:
                pct = f"{item.progress:.0%}" if item.progress else ""
                print(f"   {item.title:<40} {item.subtitle:<22} {pct}")
    except (StremioError, ValueError) as exc:
        print(f"!! {exc}")
        return 1
    return 0


def alexa_command(args, config) -> int:
    from . import alexa_setup

    path = config.source
    url = args.url or alexa_setup.tailscale_url()
    public_port = config.server.public_port or 8711

    if args.action == "rotate":
        token = alexa_setup.rotate_token(path)
        skill_dir = path.parent / "alexa-skill"
        alexa_setup.write_skill(skill_dir, alexa_setup.skill_files(url, token, args.skill_id or ""))
        print("Token nuevo guardado (cifrado) en " + str(path) + ". El anterior ya no sirve.")
        print("1. Reinicia Orbital para que lo use.")
        print(f"2. En la consola de Alexa, pega {skill_dir / 'orbital.json'} en la carpeta lambda de la skill y")
        print("   pulsa Deploy. Después borra la carpeta alexa-skill: lleva el token y Orbital no la necesita.")
        return 0

    if args.action == "protect-token":
        changed = alexa_setup.protect_token(path)
        print("Token cifrado con tu usuario de Windows en " + str(path) if changed
              else "Nada que cifrar (ya está cifrado, no hay token o este sistema no tiene DPAPI)")
        return 0

    if args.action == "setup":
        token, created = alexa_setup.ensure_token(path)
        skill_dir = path.parent / "alexa-skill"
        alexa_setup.write_skill(skill_dir, alexa_setup.skill_files(url, token, args.skill_id or ""))
        print("== Alexa para Orbital\n")
        print(f"  Token     : {'creado y guardado' if created else 'ya existía'} en {path}")
        if created:
            print("              (reinicia Orbital para que lo use)")
        print(f"  Puerto    : {public_port}  (solo voz y ping, siempre con token; la interfaz NO sale a internet)")
        if url:
            print(f"  Túnel     : {url}  (Tailscale)")
        else:
            print("  Túnel     : no detecté Tailscale. Instálalo desde https://tailscale.com/download e inicia sesión,")
            print("              y vuelve a correr este comando para que la skill lleve la dirección.")
        print(f"  Skill     : {skill_dir}")
        print("              (orbital.json lleva el token: no lo compartas, con él se controla tu consola)")
        print("\nPasos:")
        print(f"  1. Abre el túnel (una sola vez, queda activo tras reiniciar):  tailscale funnel --bg {public_port}")
        print("     La primera vez Tailscale te da un enlace para activar HTTPS y Funnel: ábrelo y acepta.")
        print("  2. Comprueba:  orbital alexa check")
        print("  3. Crea la skill alojada por Amazon (README, sección Alexa) y pega ahí los archivos de la carpeta Skill.")
        return 0

    token = alexa_setup.read_token(path)
    if not token:
        print("!! No hay token en config.yaml. Corre primero: orbital alexa setup")
        return 1
    if not url:
        print("!! No sé la dirección del túnel. Usa --url https://<tu-equipo>.<tu-tailnet>.ts.net")
        return 1
    if args.action == "check":
        print(f"Comprobando {url} ...")
        checks = alexa_setup.check_tunnel(url, token)
        for check in checks:
            print(f"  {'OK' if check.ok else '!!'} {check.label}" + (f"\n     {check.detail}" if check.detail else ""))
        ok = all(c.ok for c in checks)
        print("\nTodo listo: prueba la skill en la pestaña Test de la consola de Alexa." if ok
              else "\nHay problemas: revisa los puntos marcados con !!")
        return 0 if ok else 1
    ok, speech = alexa_setup.say(url, token, args.text)  # action == "say"
    print(f"{'OK' if ok else '!!'} Orbital respondió: {speech}")
    return 0 if ok else 1


def tv_command(args, config) -> int:
    """La tele: setup la encuentra y la guarda en config.yaml; on la prende en la entrada de Orbital."""
    from . import home_lan, roku

    if args.action in ("red", "setup"):
        # LN1-A: la regla del firewall para bajar juegos al iPhone por la red de casa.
        lan = home_lan.setup_firewall(config.server.lan_port) if config.server.lan_port else None
        for line in (lan.lines if lan else ["La red de casa está apagada (server.lan_port: 0)."]):
            print(line)
        if args.action == "red":
            return 0 if lan is None or lan.ok else 1
    if args.action == "on":
        if not config.tv.host:
            print("!! Todavía no sé cuál es la tele. Corre primero: orbital tv setup")
            return 1
        ok = roku.RokuTv(config.tv).turn_on()
        print(f"Tele prendida en {config.tv.input}" if ok else "!! La tele no respondió (mira orbital.log)")
        return 0 if ok else 1
    print("Buscando teles Roku en la red...")
    found = []
    for each in roku.discover():
        try:
            found.append(roku.describe(each))
        except (OSError, SyntaxError) as exc:  # SyntaxError: lo que lanza ElementTree con XML dañado
            print(f"  !! {each.host}: {exc}")
    for each in found:
        print(f"  {each.name} ({each.host}): {'prendida' if each.power == 'PowerOn' else 'apagada'}"
              + (f", en {each.input}" if each.input else ""))
    # La de Orbital es la que estás viendo: prendida y en una entrada HDMI (no en una app de Roku).
    showing = [f for f in found if f.power == "PowerOn" and f.input]
    if len(showing) != 1:
        print("!! Prende solo la tele donde se ve Orbital, ponla en su entrada y vuelve a correr este comando.")
        return 1
    tv = showing[0]
    roku.save(config.source or default_config_path(), tv)
    print(f"\nListo: {tv.name}, entrada {tv.input}. Reinicia Orbital y di «Alexa, abre mi consola».")
    return 0


def serve(config, app, public_app) -> None:
    """Interfaz/API en server.port y, si está activo, el puerto de Alexa en server.public_port."""
    import asyncio

    import uvicorn

    optional: list = []  # servidores que pueden fallar sin tumbar a Orbital
    servers = [uvicorn.Server(uvicorn.Config(app, host=config.server.host, port=config.server.port, log_level="info"))]
    if public_app is not None:
        servers.append(uvicorn.Server(uvicorn.Config(public_app, host=config.server.host,
                                                     port=config.server.public_port, log_level="warning")))
        # LN1-A: los juegos bajan al iPhone por la red de casa (solo archivos con pase; arranca si está la regla del firewall).
        from . import home_lan

        lan_port = getattr(config.server, "lan_port", 0)
        if home_lan.should_serve(lan_port):
            lan = uvicorn.Server(uvicorn.Config(home_lan.create_lan_app(public_app), host="0.0.0.0",
                                                port=lan_port, log_level="warning"))
            servers.append(lan)
            optional.append(lan)
            public_app.state.lan_port = lan_port

    async def run_one(server):
        if server in optional:
            # El de la red de casa es opcional: si su puerto está ocupado, uvicorn sale con SystemExit y se llevaría
            # la interfaz y la API. Se apaga solo él y los juegos siguen por Funnel.
            try:
                # Su propio puerto, con un búfer de envío grande: una bajada por la wifi va al ritmo de la wifi.
                await server.serve(sockets=[home_lan.listening_socket(server.config.port)])
            except (SystemExit, OSError) as exc:
                public_app.state.lan_port = None
                logging.getLogger(__name__).warning("Red de casa: no se pudo abrir el puerto (%s); juegos por Funnel", exc)
            return
        await server.serve()

    async def run_all():
        await asyncio.gather(*(run_one(s) for s in servers))

    asyncio.run(run_all())


def log_file_path(name: str = "orbital.log") -> Path:
    base = os.environ.get("LOCALAPPDATA") or os.environ.get("XDG_STATE_HOME") or str(Path.home() / ".local" / "state")
    return Path(base) / "orbital" / name


def ensure_streams(name: str = "orbital.log") -> Path | None:
    """Con pythonw.exe (acceso directo de inicio) no hay consola: sys.stdout/stderr son None y
    uvicorn no arranca. En ese caso todo va a orbital.log, que se rota solo (runtime.RotatingStream)."""
    if sys.stdout is not None and sys.stderr is not None:
        return None
    from .runtime import RotatingStream

    path = log_file_path(name)
    stream = RotatingStream(path)
    sys.stdout = sys.stdout or stream
    sys.stderr = sys.stderr or stream
    return path


def main(argv: list[str] | None = None) -> None:
    from . import supervisor

    raw_argv = list(sys.argv[1:] if argv is None else argv)
    serving = not any(a in raw_argv for a in ("stremio", "alexa", "tv", "--list", "-h", "--help"))
    supervising = serving and not supervisor.is_child() and os.environ.get("ORBITAL_NO_SUPERVISOR") != "1"
    # El vigilante escribe en su propio archivo: el Orbital de verdad rota orbital.log al arrancar.
    log_path = ensure_streams("vigilante.log" if supervising else "orbital.log")
    parser = argparse.ArgumentParser(prog="orbital", description="Interfaz de consola para Legion Go")
    parser.add_argument("-c", "--config", type=Path, help=f"Ruta del config.yaml (por defecto {default_config_path()})")
    parser.add_argument("--ui", choices=["browser", "window", "none"], help="Sobrescribe ui.mode")
    parser.add_argument("--list", action="store_true", help="Muestra la biblioteca detectada y sale")
    parser.add_argument("-v", "--verbose", action="store_true")
    sub = parser.add_subparsers(dest="command")
    st = sub.add_parser("stremio", help="Vincular tu cuenta de Stremio (fila Seguir viendo)")
    st.add_argument("action", choices=["login", "key", "status", "logout", "addons", "add-addon", "remove-addon"],
                    help="login: correo y contraseña · key: pegar la clave de sesión · status · logout · "
                         "addons: tus complementos · add-addon <url> · remove-addon <número>")
    st.add_argument("value", nargs="?", help="la clave de sesión (key), la URL (add-addon) o el número (remove-addon)")
    al = sub.add_parser("alexa", help="Configurar y comprobar Alexa")
    al.add_argument("action", choices=["setup", "check", "say", "protect-token", "rotate"],
                    help="setup: token y pasos · check: prueba el túnel · say: envía un comando de prueba · "
                         "protect-token: cifra el token de config.yaml con tu usuario de Windows · "
                         "rotate: token nuevo (el anterior deja de servir)")
    al.add_argument("text", nargs="?", default="qué está abierto", help="el comando para 'say'")
    al.add_argument("--url", help="dirección pública del túnel (si no se detecta Tailscale)")
    al.add_argument("--skill-id", help="ID de tu skill (amzn1.ask.skill…): la skill rechaza peticiones de otras")
    tv = sub.add_parser("tv", help="La tele (Roku TV) que prende «Alexa, abre mi consola»")
    tv.add_argument("action", choices=["setup", "on", "red"],
                    help="setup: busca la tele donde se ve Orbital y la guarda (y pone la regla de «red») · on: la prende en "
                         "la entrada de Orbital · red: deja que el iPhone baje juegos por la red de casa (regla del firewall)")
    args = parser.parse_args(argv)
    if args.command == "stremio" and args.action == "key" and not args.value:
        parser.error("falta la clave: orbital stremio key <clave>")
    if args.command == "stremio" and args.action == "add-addon" and not args.value:
        parser.error("falta la URL: orbital stremio add-addon https://…/manifest.json")
    if args.command == "stremio" and args.action == "remove-addon" and not str(args.value or "").isdigit():
        parser.error("falta el número: orbital stremio remove-addon <número> (míralo con: orbital stremio addons)")

    logging.basicConfig(level=logging.DEBUG if args.verbose else logging.INFO,
                        format="%(asctime)s %(levelname)s %(name)s: %(message)s")
    # Un hilo que truena queda en el registro con su hora y su nombre (sin esto, un traceback suelto en orbital.log).
    threading.excepthook = lambda a: log.error("El hilo «%s» tronó", a.thread.name if a.thread else "?",
                                               exc_info=(a.exc_type, a.exc_value, a.exc_traceback))
    config = load_config(args.config)
    log.info("Configuración: %s", config.source)
    from .runtime import log_paths, single_instance
    log_paths(config.source, log_path)

    if args.command == "stremio":
        raise SystemExit(stremio_command(args, config))
    if args.command == "alexa":
        try:
            raise SystemExit(alexa_command(args, config))
        except (ValueError, OSError) as exc:  # config.yaml dañado o sin permiso: un mensaje, no un traceback
            print(f"!! {exc}")
            raise SystemExit(1) from exc
    if args.command == "tv":
        raise SystemExit(tv_command(args, config))
    if config.server.token_is_ephemeral:
        log.warning("No hay token en config.yaml: Alexa no podrá conectarse. Ejecuta: orbital alexa setup")

    if args.list:
        from .catalog import Catalog

        catalog = Catalog(config)
        catalog.refresh()
        print_diagnostics(catalog)
        for row in catalog.grouped():
            print(f"\n== {row['title']} ({len(row['items'])})")
            for item in row["items"]:
                print(f"  {item['title']:<50} {item['id']}")
        return

    url = f"http://127.0.0.1:{config.server.port}"
    mode = args.ui or config.ui.mode
    if not supervisor.is_child():
        # El clic en el ícono: si ya está abierta (o arrancando), su ventana; si se colgó, se cierra y se abre otra.
        from . import launch_click, windows

        outcome = launch_click.resolve(
            answers=lambda seconds: wait_until_up(url, timeout=seconds),
            take_lock=lambda seconds: single_instance(wait=seconds),
            show=lambda: show_running(url),
            stuck=lambda: launch_click.stuck_orbital(os.getpid(), windows.processes, windows.command_line),
            kill=launch_click.kill)
        if outcome != "start":
            log.info("Orbital ya estaba abierta: traigo su ventana" if outcome == "shown" else "No abrí Orbital (ver lanzador.log)")
            return
    if supervising:  # el candado es del vigilante; el Orbital de verdad corre como su hijo
        raise SystemExit(supervisor.run(raw_argv, port=config.server.port))  # con latido a /api/health (A7)
    from .kiosk import KioskWindow
    from .server import create_app, create_public_app

    holder: dict = {}
    kiosk = KioskWindow(url, config.ui.browser, keep_open=False,
                        on_closed=lambda: quit_orbital(holder.get("app"))) if mode == "browser" else None
    if kiosk is not None and sys.platform == "win32":
        import atexit

        from . import windows
        atexit.register(windows.set_taskbar_visible, True)  # al cerrar Orbital (de cualquier forma limpia), la barra vuelve
    from . import net, startup_profile
    net.share_tls()  # un contexto TLS para todas las conexiones (armarlo cuesta ≈100 ms de CPU cada vez)
    startup_profile.start()  # qué ocupa al servidor los primeros 90 s (arranque.log)
    app = create_app(config, kiosk=kiosk, shortcuts=True, log_path=log_path)
    holder["app"] = app
    public_app = create_public_app(config, app) if config.server.public_port else None
    if mode == "window":
        # pywebview necesita el hilo principal, así que el servidor va en segundo plano.
        server = threading.Thread(target=serve, args=(config, app, public_app), daemon=True)
        server.start()
        wait_until_up(url)
        open_window(url)
        return
    if kiosk:
        threading.Thread(target=lambda: wait_until_up(url) and kiosk.open(), daemon=True).start()
    serve(config, app, public_app)

if __name__ == "__main__":
    main()
