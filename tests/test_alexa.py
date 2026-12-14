import importlib.util
import io
import json
import re
import sys
import time
from pathlib import Path

import pytest
import yaml
from fastapi.testclient import TestClient

from orbital import alexa_setup, companion, input_log
from orbital.server import create_app, create_public_app

ROOT = Path(__file__).parent.parent
SPEC = importlib.util.spec_from_file_location("alexa_lambda", ROOT / "alexa" / "lambda_function.py")
MODEL = json.loads((ROOT / "alexa" / "interaction_model.es-MX.json").read_text(encoding="utf-8"))
SKILL = "amzn1.ask.skill.mia"


# --------------------------------------------------------------------- Lambda
@pytest.fixture
def skill(monkeypatch):
    monkeypatch.setenv("ORBITAL_URL", "https://orbital.example/")
    monkeypatch.setenv("ORBITAL_TOKEN", "secreto")
    monkeypatch.setenv("ALEXA_SKILL_ID", SKILL)
    module = importlib.util.module_from_spec(SPEC)
    SPEC.loader.exec_module(module)
    return module


def event(request, skill_id=SKILL):
    return {"session": {"application": {"applicationId": skill_id}}, "request": request}


def intent_event(name, slots=None, **kw):
    return event({"type": "IntentRequest", "intent": {"name": name, "slots": slots or {}}}, **kw)


@pytest.fixture
def orbital(skill, monkeypatch):
    sent = []

    def fake_urlopen(req, timeout):
        body = json.loads(req.data)
        sent.append({"url": req.full_url, "auth": req.headers["Authorization"], "body": body})
        return io.BytesIO(json.dumps({"ok": True, "speech": f"hecho {body['intent']}"}).encode())

    monkeypatch.setattr(skill.urllib.request, "urlopen", fake_urlopen)
    return sent


def test_forwards_intent(skill, orbital):
    out = skill.lambda_handler(intent_event("LaunchGameIntent", {"game": {"name": "game", "value": "hades con eden"}}))
    assert out["response"]["outputSpeech"]["text"] == "hecho LaunchGameIntent"
    assert orbital == [{"url": "https://orbital.example/api/voice", "auth": "Bearer secreto",
                        "body": {"intent": "LaunchGameIntent", "slots": {"game": "hades con eden"}}}]


def test_launch_request_reopens_ui_and_keeps_session(skill, orbital):
    out = skill.lambda_handler(event({"type": "LaunchRequest"}))
    assert orbital[0]["body"]["intent"] == "OpenOrbitalIntent"
    assert out["response"]["shouldEndSession"] is False


def test_navigate_home(skill, orbital):
    skill.lambda_handler(intent_event("AMAZON.NavigateHomeIntent"))
    assert orbital[0]["body"] == {"intent": "NavigateIntent", "slots": {"direction": "home"}}


def test_rejects_other_skills(skill, orbital):
    with pytest.raises(PermissionError):
        skill.lambda_handler(intent_event("LaunchGameIntent", skill_id="amzn1.ask.skill.ajena"))
    assert orbital == []  # nada llegó a la consola


def test_resolves_synonyms(skill):
    slot = {"name": "direction", "value": "derecha", "resolutions": {"resolutionsPerAuthority": [
        {"status": {"code": "ER_SUCCESS_MATCH"}, "values": [{"value": {"name": "right"}}]}]}}
    assert skill.slot_values({"slots": {"direction": slot}}) == {"direction": "right"}


def test_offline_console(skill, monkeypatch):
    def boom(req, timeout):
        raise skill.urllib.error.URLError("down")

    monkeypatch.setattr(skill.urllib.request, "urlopen", boom)
    for ev in (event({"type": "LaunchRequest"}), intent_event("OpenStremioIntent")):
        out = skill.lambda_handler(ev)
        assert "encendida" in out["response"]["outputSpeech"]["text"] and out["response"]["shouldEndSession"]


def test_bad_token_message(skill, monkeypatch):
    def unauthorized(req, timeout):
        raise skill.urllib.error.HTTPError(req.full_url, 401, "x", {}, io.BytesIO(b""))

    monkeypatch.setattr(skill.urllib.request, "urlopen", unauthorized)
    assert "token" in skill.lambda_handler(intent_event("WhatsPlayingIntent"))["response"]["outputSpeech"]["text"]


# --------------------------------------------------------------------- modelo de voz
def test_interaction_model_is_valid():
    lm = MODEL["interactionModel"]["languageModel"]
    assert lm["invocationName"] == "mi consola"  # Alexa: el nombre con que se invoca va en minúsculas
    types = {t["name"] for t in lm["types"]}
    seen = {}
    slot_types = {}  # Regla de Alexa: un nombre de slot = un solo tipo en todo el modelo
    for intent in lm["intents"]:
        slots = {s["name"]: s["type"] for s in intent.get("slots", [])}
        for name, kind in slots.items():
            assert slot_types.setdefault(name, kind) == kind, f"slot '{name}' con dos tipos ({intent['name']})"
        assert all(t.startswith("AMAZON.") or t in types for t in slots.values())
        for sample in intent["samples"]:
            assert sample not in seen, f"'{sample}' repetido en {intent['name']} y {seen.get(sample)}"
            seen[sample] = intent["name"]
            used = re.findall(r"{(\w+)}", sample)
            assert set(used) <= set(slots), sample
            # Regla de Alexa: una búsqueda libre necesita frase de apoyo y no admite otros slots.
            if any(slots[u] == "AMAZON.SearchQuery" for u in used):
                assert len(used) == 1 and sample.strip() != "{%s}" % used[0], sample


def test_model_intents_exist_in_orbital(library):
    from orbital.voice import VoiceController
    voice = VoiceController(library)
    for intent in MODEL["interactionModel"]["languageModel"]["intents"]:
        name = intent["name"]
        if not name.startswith("AMAZON."):
            handler = "_" + re.sub(r"(?<!^)(?=[A-Z])", "_", name).lower()
            assert hasattr(voice, handler), f"Orbital no maneja {name}"


def test_spanish_conjugations_reach_same_intent():
    from orbital.voice import parse_text
    for phrase in ("abre hades", "abra hades", "abrir hades", "juegue hades"):
        assert parse_text(phrase) == ("LaunchGameIntent", {"game": "hades"})
    for phrase in ("sal al escritorio", "salga al escritorio", "salir al escritorio"):
        assert parse_text(phrase) == ("ExitToDesktopIntent", {})
    assert parse_text("siga viendo") == ("ContinueWatchingIntent", {})


# --------------------------------------------------------------------- asistente
def test_ensure_token_keeps_comments(tmp_path):
    cfg = tmp_path / "config.yaml"
    cfg.write_text('# mi config\nserver:\n  port: 8710\n  token: "CAMBIA-ESTE-TOKEN"   # cámbialo\nui:\n  mode: browser\n', encoding="utf-8")
    token, created = alexa_setup.ensure_token(cfg)
    text = cfg.read_text(encoding="utf-8")
    assert created and len(token) > 30 and text.startswith("# mi config")
    stored = yaml.safe_load(text)["server"]
    assert stored["port"] == 8710 and token not in text  # en Windows se guarda cifrado (dpapi:…)
    assert alexa_setup.read_token(cfg) == token
    assert alexa_setup.ensure_token(cfg) == (token, False)  # idempotente


def test_ensure_token_other_layouts(tmp_path):
    cfg = tmp_path / "a.yaml"
    cfg.write_text("server:\n  port: 1\n")
    token, _ = alexa_setup.ensure_token(cfg)
    assert yaml.safe_load(cfg.read_text())["server"]["port"] == 1 and alexa_setup.read_token(cfg) == token
    missing = tmp_path / "nuevo" / "config.yaml"
    token, _ = alexa_setup.ensure_token(missing)
    assert list(yaml.safe_load(missing.read_text())) == ["server"] and alexa_setup.read_token(missing) == token
    flow = tmp_path / "flow.yaml"
    flow.write_text("server: {port: 1}\n")
    with pytest.raises(ValueError, match="a mano"):
        alexa_setup.ensure_token(flow)
    assert flow.read_text() == "server: {port: 1}\n"  # no lo rompe


@pytest.mark.skipif(sys.platform != "win32", reason="DPAPI es de Windows")
def test_existing_plain_token_can_be_encrypted(tmp_path):
    from orbital.config import load_config

    cfg = tmp_path / "config.yaml"
    cfg.write_text('server:\n  token: "mi-token-de-alexa"  # fijo\n', encoding="utf-8")
    assert alexa_setup.protect_token(cfg)
    text = cfg.read_text(encoding="utf-8")
    assert "mi-token-de-alexa" not in text and text.startswith("server:")
    assert alexa_setup.read_token(cfg) == "mi-token-de-alexa"
    loaded = load_config(cfg)
    assert loaded.server.token == "mi-token-de-alexa" and not loaded.server.token_is_ephemeral
    assert not alexa_setup.protect_token(cfg)  # ya estaba cifrado


def test_parse_tailscale_status():
    raw = json.dumps({"Self": {"DNSName": "legion-go.tail1234.ts.net.", "HostName": "legion-go"}})
    assert alexa_setup.parse_tailscale_status(raw) == "https://legion-go.tail1234.ts.net"
    assert alexa_setup.parse_tailscale_status("{}") is None
    assert alexa_setup.parse_tailscale_status("no json") is None


def fake_fetch(responses):
    def fetch(url, token=None, data=None, timeout=10):
        return responses[(url.rsplit("/api/", 1)[1], bool(token))]
    return fetch


def test_check_tunnel_ok_and_wrong_port():
    good = {("ping", True): (200, '{"ok":true,"service":"orbital"}'), ("ping", False): (401, ""),
            ("library", True): (401, "")}
    assert all(c.ok for c in alexa_setup.check_tunnel("https://x.ts.net", "t", fake_fetch(good)))
    wrong = {("ping", True): (404, '{"detail":"Not Found"}')}  # túnel apuntando al 8710
    [check] = alexa_setup.check_tunnel("https://x.ts.net", "t", fake_fetch(wrong))
    assert not check.ok and "8711" in check.detail
    bad_token = {("ping", True): (401, "")}
    assert "token" in alexa_setup.check_tunnel("https://x.ts.net", "t", fake_fetch(bad_token))[0].detail


# --------------------------------------------------------------------- puerto público
@pytest.fixture
def public(library):
    main = create_app(library.config, library)
    with TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1)):
        yield TestClient(create_public_app(library.config, main), base_url="https://legion.ts.net",
                         client=("127.0.0.1", 2)), main


def test_public_app_always_requires_token(public):
    client, main = public
    # Aunque el túnel entregue desde 127.0.0.1, sin token no hay nada.
    assert client.get("/api/ping").status_code == 401
    assert client.post("/api/voice", json={"text": "abre hades"}).status_code == 401
    auth = {"Authorization": "Bearer secreto"}
    assert client.get("/api/ping", headers=auth).json()["service"] == "orbital"
    assert client.post("/api/voice", json={"text": "abre hades"}, headers=auth).json()["speech"] == "Abriendo Hades."
    assert main.state.deps.alexa_last is not None
    # Solo existen voz, ping y «Ver en la TV»: ni la interfaz, ni la biblioteca, ni lanzar juegos.
    for path in ("/", "/api/library", "/docs", "/openapi.json"):
        assert client.get(path, headers=auth).status_code == 404
    assert client.post("/api/launch", json={"id": "steam:367520"}, headers=auth).status_code == 404


def test_public_app_plays_a_stremio_title_on_the_tv_only_with_token(public):
    """«Ver en la TV» desde el iPhone: mismo token que Alexa, y lo mismo que pide la tarjeta de la TV."""
    client, main = public
    asked = []
    main.state.play_stremio = lambda body: asked.append(body.model_dump()) or {"ok": True}
    body = {"kind": "series", "id": "tt0386676", "video_id": "tt0386676:2:5", "title": "The Office"}
    assert client.post("/api/stremio/play", json=body).status_code == 401
    assert asked == []
    auth = {"Authorization": "Bearer secreto"}
    assert client.post("/api/stremio/play", json=body, headers=auth).json() == {"ok": True}
    assert asked[0]["video_id"] == "tt0386676:2:5" and asked[0]["source"] is None
    # PA-1 (11 dic 2026): la TV lo enseña al instante con su póster, antes de buscar la versión.
    sent = []
    main.state.catalog.events.publish = sent.append
    client.post("/api/stremio/play", json=body, headers=auth)
    assert sent[0] == {"type": "from-phone", "kind": "series", "id": "tt0386676", "title": "The Office",
                       "poster": "https://images.metahub.space/poster/medium/tt0386676/img"}
    from orbital.server.public import from_phone_event
    assert from_phone_event("movie", "tt1160419", "Dune")["poster"].endswith("/tt1160419/img")
    assert from_phone_event("movie", "local:abc", "Mío")["poster"] is None
    # El resto de la API de Stremio sigue cerrada por el túnel.
    assert client.post("/api/stremio/login", json={}, headers=auth).status_code == 404


def test_public_app_shares_para_ti_keys_with_the_iphone_but_never_the_secret_nor_the_session(public):
    client, main = public
    cfg = main.state.deps.config
    cfg.para_ti.tmdb_key, cfg.para_ti.trakt_client_id, cfg.para_ti.trakt_client_secret = "tmdb123", "cid456", "secreto-de-trakt"
    assert client.get("/api/companion").status_code == 401
    got = client.get("/api/companion", headers={"Authorization": "Bearer secreto"}).json()
    assert {k: got[k] for k in ("tmdb_key", "trakt_client_id", "region")} == {"tmdb_key": "tmdb123", "trakt_client_id": "cid456", "region": cfg.para_ti.region}
    # El iPhone conecta su propia sesión de Trakt con un código (solo con el Client ID): ni el secreto ni la sesión salen.
    assert "secreto-de-trakt" not in str(got)
    assert "trakt_session" not in got


def test_scanning_the_qr_tells_the_tv_the_iphone_is_connected(public):
    """Al escanear el QR, lo primero que pide la app es /api/companion: la TV recibe «phone-linked» y, con el QR a la vista,
    dice «iPhone conectado» (antes solo se quedaba el código, sin éxito a la vista)."""
    client, main = public
    sent = []
    main.state.bus = type("Bus", (), {"publish_threadsafe": lambda self, event: sent.append(event)})()
    assert client.get("/api/companion").status_code == 401
    assert sent == []  # sin token no avisa nada
    client.get("/api/companion", headers={"Authorization": "Bearer secreto"})
    assert sent == [{"type": "phone-linked"}]


def test_main_app_rejects_tunnel_host_without_token(library):
    # Un túnel que apunte por error al puerto principal llega desde 127.0.0.1 con Host público.
    with TestClient(create_app(library.config, library), base_url="https://legion.ts.net", client=("127.0.0.1", 1)) as c:
        assert c.get("/api/library").status_code == 401
        assert c.post("/api/launch", json={"id": "steam:367520"}).status_code == 401
    with TestClient(create_app(library.config, library), base_url="http://localhost:8710", client=("127.0.0.1", 1)) as c:
        assert c.get("/api/library").status_code == 200


def test_failed_tokens_slow_down_then_block():
    from orbital.server import FailedTokens

    now = [0.0]
    guard = FailedTokens(clock=lambda: now[0])
    delays = [guard.failed("x") for _ in range(8)]
    assert delays[:4] == [0, 0, 0, 0] and delays[-1] > 0  # los primeros (un error de dedo) sin espera
    for _ in range(FailedTokens.BLOCK_AFTER):
        guard.failed("x")
    assert guard.blocked("x") and not guard.blocked("otro")
    now[0] += FailedTokens.BLOCK_FOR + 1
    assert not guard.blocked("x")


def test_public_app_answers_429_when_blocked(library):
    from orbital.server import FailedTokens

    guard = FailedTokens()
    guard._blocked["127.0.0.1"] = guard.clock() + 60
    main = create_app(library.config, library)
    with TestClient(create_public_app(library.config, main, guard), client=("127.0.0.1", 5000)) as c:
        bad = c.get("/api/ping", headers={"Authorization": "Bearer otro"})
        # Con tu token entras aunque alguien haya falsificado tu dirección hasta bloquearla.
        good = c.get("/api/ping", headers={"Authorization": f"Bearer {library.config.server.token}"})
        spoofed = c.get("/api/ping", headers={"Authorization": "Bearer otro", "X-Forwarded-For": "127.0.0.1, 9.9.9.9"})
    assert bad.status_code == 429 and good.status_code == 200
    assert spoofed.status_code == 401  # cuenta el último valor (el que puso el túnel), no el que escribe quien llama


@pytest.mark.skipif(sys.platform != "win32", reason="DPAPI es de Windows")
def test_rotate_gives_a_new_encrypted_token(tmp_path):
    cfg = tmp_path / "config.yaml"
    cfg.write_text('server:\n  token: "viejo"\n', encoding="utf-8")
    new = alexa_setup.rotate_token(cfg)
    assert new != "viejo" and alexa_setup.read_token(cfg) == new and "viejo" not in cfg.read_text(encoding="utf-8")


def test_settings_know_when_the_iphone_last_connected(public):
    """Ajustes › Cuentas enseña «iPhone · Conectado · lo usaste hace 2 h»: cuando la app pide sus claves, se anota."""
    client, main = public
    state = main.state.catalog.state
    assert "companion_seen" not in state.settings()
    assert client.get("/api/companion", headers={"Authorization": "Bearer secreto"}).status_code == 200
    first = state.settings()["companion_seen"]
    client.get("/api/companion", headers={"Authorization": "Bearer secreto"})
    assert state.settings()["companion_seen"] == first  # una escritura cada 10 min, no en cada petición


def test_settings_know_the_iphone_is_open_right_now(public):
    """«✓ Conectado» en Cuentas solo con la app hablando hace un momento: la hora exacta va en memoria (companion_live)."""
    import time as _t
    client, main = public
    main.state.deps.extra.pop("phone_seen", None)
    client.get("/api/companion/now", headers={"Authorization": "Bearer secreto"})
    assert _t.time() - main.state.deps.extra["phone_seen"] < 5


def test_each_device_is_known_by_name_so_the_ipad_does_not_pass_for_the_iphone(public):
    """iPhone e iPad usan el mismo token: con la app nueva cada uno dice quién es y Cuentas los enseña por separado."""
    client, main = public
    auth = {"Authorization": "Bearer secreto"}
    client.get("/api/companion/now", headers={**auth, "X-Orbital-Device-Id": "AAA-1", "X-Orbital-Device": "iPhone%20de%20Fer",
                                              "X-Orbital-Device-Kind": "iphone"})
    client.get("/api/companion/now", headers={**auth, "X-Orbital-Device-Id": "BBB-2", "X-Orbital-Device": "iPad",
                                              "X-Orbital-Device-Kind": "ipad"})
    client.get("/api/companion/now", headers=auth)  # una app vieja: sin aparato, no inventa uno
    from orbital import companion
    found = {d["id"]: d for d in companion.devices(main.state.catalog.state, main.state.deps.extra["phones"])}
    assert set(found) == {"AAA-1", "BBB-2"}
    assert found["AAA-1"]["name"] == "iPhone de Fer" and found["AAA-1"]["kind"] == "iphone" and found["AAA-1"]["live"]
    assert found["BBB-2"]["kind"] == "ipad"


def test_the_iphone_open_counts_as_a_visit_too(public):
    """El iPhone abierto pide /api/companion/now cada 5 s: eso también es «lo usaste» (antes solo contaba al emparejarse)."""
    client, main = public
    state = main.state.catalog.state
    assert client.get("/api/companion/now", headers={"Authorization": "Bearer secreto"}).status_code == 200
    assert state.settings()["companion_seen"]


@pytest.mark.reloj  # el tope de ~15 por segundo se mide con el reloj real
def test_iphone_remote_buttons_go_to_whatever_is_in_front(public, monkeypatch):
    """El control del iPhone: un botón llega a la interfaz como el mando (o al reproductor si está al frente), con token
    y sin pasarse de ~15 por segundo."""
    from orbital import companion

    client, main = public
    auth = {"Authorization": "Bearer secreto"}
    assert client.post("/api/companion/input", json={"action": "down"}).status_code == 401
    events = []
    main.state.catalog.events.subscribe(events.append)
    main.state.bus.subscribe()  # la interfaz de la TV, conectada a los avisos (sin ella, la tecla no llega: "offline")
    monkeypatch.setattr(companion, "_front", lambda catalog, shell: "ui")
    r = client.post("/api/companion/input", json={"action": "down"}, headers=auth)
    assert r.status_code == 200 and r.json()["ok"] is True and r.json()["target"] == "ui"
    sent = [e for e in events if e.get("type") == "input"]
    assert [e["action"] for e in sent] == ["down"] and abs(sent[0]["ms"] / 1000 - time.time()) < 60  # con la hora: entrada.log
    assert client.post("/api/companion/input", json={"action": "borrar-todo"}, headers=auth).status_code == 400
    pressed = []
    monkeypatch.setattr(companion, "_front", lambda catalog, shell: "player")
    monkeypatch.setattr(main.state.catalog.watch.player, "phone_button", pressed.append)
    assert client.post("/api/companion/input", json={"action": "select"}, headers=auth).json()["target"] == "player"
    assert pressed == ["select"]
    codes = [client.post("/api/companion/input", json={"action": "left"}, headers=auth).status_code for _ in range(40)]
    assert 429 in codes  # mantener el pad no satura la tele


@pytest.mark.reloj
def test_iphone_remote_answers_with_every_ordinary_thread_busy(public, monkeypatch):
    """13 dic 2026 («me está fallando mucho el control»): las rutas normales usan 40 hilos; con listas lentas ocupándolos,
    una tecla del iPhone esperaba más de un segundo y el iPhone la tiraba. El control va por su propio carril."""
    from orbital import companion

    plain, main = public
    auth = {"Authorization": "Bearer secreto"}
    monkeypatch.setattr(companion, "_front", lambda catalog, shell: "ui")
    main.state.bus.subscribe()  # la interfaz de la TV, conectada
    with plain as client:
        _remote_with_one_busy_thread(client, auth, monkeypatch)
    logged = [json.loads(line) for line in input_log.default_path().read_text(encoding="utf-8").splitlines()]
    assert any(e.get("from") == "iphone" and e["action"] == "down" and e["target"] == "ui" for e in logged)


def _remote_with_one_busy_thread(client, auth, monkeypatch):
    import threading

    import anyio.to_thread

    from orbital import companion

    release, busy = threading.Event(), threading.Event()

    def stuck(catalog):
        busy.set()
        release.wait(10)
        return {}
    monkeypatch.setattr(companion, "console_state", stuck)
    limiter = client.portal.call(anyio.to_thread.current_default_thread_limiter)
    before = limiter.total_tokens
    client.portal.call(lambda: setattr(limiter, "total_tokens", 1))  # un solo hilo de siempre, y ocupado
    try:
        waiting = threading.Thread(target=lambda: client.get("/api/companion/console", headers=auth))
        waiting.start()
        assert busy.wait(5)
        started = time.monotonic()
        assert client.post("/api/companion/input", json={"action": "down"}, headers=auth).status_code == 200
        assert client.get("/api/companion/now", headers=auth).status_code == 200
        assert time.monotonic() - started < 2 and not release.is_set()
    finally:
        release.set()
        waiting.join(10)
        client.portal.call(lambda: setattr(limiter, "total_tokens", before))


def test_iphone_remote_text_and_what_the_tv_shows(public, monkeypatch):
    # Orbital al frente: en la CI de Windows la ventana de enfrente es otra y contaría como "other" (CC, f51c956).
    monkeypatch.setattr(companion, "_front", lambda catalog, shell: "ui")
    client, main = public
    auth = {"Authorization": "Bearer secreto"}
    events = []
    main.state.catalog.events.subscribe(events.append)
    assert client.post("/api/companion/text", json={"text": "dune", "submit": True}, headers=auth).status_code == 200
    assert {"type": "text", "text": "dune", "submit": True, "replace": False} in events
    assert client.get("/api/companion/now", headers=auth).json()["ui"] == {"screen": "home", "text_field": False}


def test_the_tv_reports_its_screen_for_the_iphone(public, monkeypatch):
    # Orbital al frente: en la CI de Windows la ventana de enfrente es otra y contaría como "other" (CC, f51c956).
    monkeypatch.setattr(companion, "_front", lambda catalog, shell: "ui")
    client, main = public
    local = TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1))
    legend = {"select": "Ver", "back": "Atrás", "alt": "Mi lista", "section": "Sección"}
    assert local.post("/api/ui/state", json={"screen": "search", "text_field": True, "section": "Inicio", "legend": legend}).status_code == 200
    ui = client.get("/api/companion/now", headers={"Authorization": "Bearer secreto"}).json()["ui"]
    # CC: cada reporte es otra revisión, con su hora (`rev`, `at`).
    assert ui.pop("rev") >= 1 and ui.pop("at") > 0
    assert ui == {"screen": "search", "text_field": True, "section": "Inicio", "legend": legend, "focus": None}
    # CT-A: lo enfocado llega al control del iPhone; solo un IMDb de verdad y textos cortos.
    focus = {"title": "Dune: Parte dos", "image": "https://x/p.jpg", "kind": "movie", "id": "tt15239678", "detail": "2024", "watchable": True}
    assert local.post("/api/ui/state", json={"screen": "home", "legend": legend, "focus": {**focus, "extra": 1}}).status_code == 200
    assert client.get("/api/companion/now", headers={"Authorization": "Bearer secreto"}).json()["ui"]["focus"] == focus
    local.post("/api/ui/state", json={"screen": "home", "focus": {"title": "Steam", "id": "steam:123"}})
    got = client.get("/api/companion/now", headers={"Authorization": "Bearer secreto"}).json()["ui"]["focus"]
    assert got["title"] == "Steam" and got["id"] is None and got["watchable"] is False


def test_iphone_voice_does_not_count_as_alexa(public):
    """Siri y el micrófono del control mandan source=iphone: Ajustes no dice que se usó Alexa."""
    client, main = public
    auth = {"Authorization": "Bearer secreto"}
    deps = main.state.deps
    deps.alexa_last = None
    assert client.post("/api/voice", json={"text": "pausa", "source": "iphone"}, headers=auth).status_code == 200
    assert deps.alexa_last is None
    client.post("/api/voice", json={"text": "pausa"}, headers=auth)
    assert deps.alexa_last is not None


def test_iphone_choosing_a_series_opens_its_page_on_the_tv(public, monkeypatch):
    """La lista de «choices» del iPhone: una serie (sin episodio) abre su ficha en la tele, como la voz."""
    client, main = public
    catalog = main.state.catalog
    monkeypatch.setattr(type(catalog), "native_player", property(lambda self: True))
    events = []
    catalog.events.subscribe(events.append)
    r = client.post("/api/stremio/play", json={"kind": "series", "id": "tt0386676", "title": "The Office"},
                    headers={"Authorization": "Bearer secreto"})
    assert r.status_code == 200 and r.json()["opened"] == "title"
    assert {"type": "open-view", "view": {"serie": "tt0386676"}, "message": "Abriendo The Office"} in events


def test_every_voice_request_is_written_down_to_find_what_fails(public, tmp_path):
    """voz.log: qué se dijo, qué entendió Orbital y si salió bien (antes no quedaba rastro de lo que fallaba)."""
    from orbital import voice_log

    client, _ = public
    auth = {"Authorization": "Bearer secreto"}
    client.post("/api/voice", json={"text": "abre hades"}, headers=auth)
    client.post("/api/voice", json={"text": "blablá sin sentido"}, headers=auth)
    entries = voice_log.read()
    assert [e["text"] for e in entries] == ["abre hades", "blablá sin sentido"]
    assert entries[0]["ok"] is True and entries[0]["source"] == "alexa" and entries[0]["ms"] >= 0
    assert entries[1]["ok"] is False


def test_a_lone_surrogate_in_a_voice_request_does_not_break_it(public, tmp_path):
    """Un «\\ud800» suelto en el JSON no es UTF-8 válido: voz.log reventaba al escribirlo y /api/voice daba 500."""
    from orbital import voice_log

    client, _ = public
    r = client.post("/api/voice", content='{"intent": "LaunchGameIntent", "slots": {"game": "\\ud800"}}',
                    headers={"Authorization": "Bearer secreto", "Content-Type": "application/json"})
    assert r.status_code == 200
    assert voice_log.read()[-1]["slots"] == {"game": "?"}  # se anota saneado
    path = tmp_path / "otra" / "voz.log"
    voice_log.record({"text": "abre \ud800 hades"}, path=path)  # nunca lanza
    assert voice_log.read(path)[0]["text"] == "abre ? hades"


def test_what_alexa_could_not_fit_goes_to_the_console_as_free_text(skill, monkeypatch):
    """«Alexa, pídele a mi consola que por favor ponga Interstellar»: antes caía en «No entendí» sin preguntarle a la consola."""
    sent = []

    def fake_urlopen(req, timeout):
        sent.append(json.loads(req.data))
        return io.BytesIO(json.dumps({"ok": True, "speech": "Poniendo Interstellar."}).encode())

    monkeypatch.setattr(skill.urllib.request, "urlopen", fake_urlopen)
    out = skill.lambda_handler(intent_event("FreeTextIntent", {"query": {"name": "query", "value": "ponga Interstellar"}}))
    assert sent == [{"text": "ponga Interstellar"}]
    assert out["response"]["outputSpeech"]["text"] == "Poniendo Interstellar."
    out = skill.lambda_handler(intent_event("FreeTextIntent", {"query": {"name": "query"}}))
    assert "No entendí" in out["response"]["outputSpeech"]["text"] and len(sent) == 1  # vacío: nada que mandar


def test_a_quick_tunnel_hiccup_is_retried_once(skill, monkeypatch):
    calls = []

    def flaky(req, timeout):
        calls.append(1)
        if len(calls) == 1:
            raise skill.urllib.error.URLError("el túnel despertando")
        return io.BytesIO(json.dumps({"ok": True, "speech": "Abriendo Hades."}).encode())

    monkeypatch.setattr(skill.urllib.request, "urlopen", flaky)
    out = skill.lambda_handler(intent_event("LaunchGameIntent", {"game": {"name": "game", "value": "hades"}}))
    assert out["response"]["outputSpeech"]["text"] == "Abriendo Hades." and len(calls) == 2


def test_the_free_text_intent_is_in_the_model_with_carrier_phrases():
    lm = MODEL["interactionModel"]["languageModel"]
    free = next(i for i in lm["intents"] if i["name"] == "FreeTextIntent")
    assert free["slots"] == [{"name": "query", "type": "AMAZON.SearchQuery"}]
    assert "por favor {query}" in free["samples"] and all("{query}" in s and s != "{query}" for s in free["samples"])


def test_the_catch_all_sends_the_whole_phrase_as_heard(skill, monkeypatch):
    """«Alexa, pausa en Orbital»: lo que no cabe en otro intent cae en el comodín y va entero al intérprete de la consola
    (antes era AMAZON.FallbackIntent y la skill decía «No entendí» sola)."""
    sent = []

    def fake_urlopen(req, timeout):
        sent.append(json.loads(req.data))
        return io.BytesIO(json.dumps({"ok": True, "speech": "En pausa."}).encode())

    monkeypatch.setattr(skill.urllib.request, "urlopen", fake_urlopen)
    snapped = {"resolutionsPerAuthority": [{"status": {"code": "ER_SUCCESS_MATCH"}, "values": [{"value": {"name": "pausa"}}]}]}
    out = skill.lambda_handler(intent_event("CommandIntent", {"command": {"name": "command", "value": "pausa norbital",
                                                                            "resolutions": snapped}}))
    assert sent == [{"text": "pausa norbital"}]  # tal cual se oyó, no el valor de la lista
    assert out["response"]["outputSpeech"]["text"] == "En pausa."


def test_what_alexa_did_not_understand_reaches_the_console_log(skill, orbital):
    out = skill.lambda_handler(intent_event("AMAZON.FallbackIntent"))
    assert orbital[0]["body"] == {"intent": "FallbackIntent", "slots": {}}
    assert out["response"]["shouldEndSession"] is False  # sigue escuchando para que lo vuelvas a decir
    assert out["response"]["outputSpeech"]["text"] == skill.FALLBACK  # el de la skill, aunque la consola sea vieja


def test_the_model_sends_anything_it_does_not_place_to_the_console():
    lm = MODEL["interactionModel"]["languageModel"]
    assert lm["modelConfiguration"]["fallbackIntentSensitivity"]["level"] == "LOW"
    catch_all = next(i for i in lm["intents"] if i["name"] == "CommandIntent")
    assert catch_all["slots"] == [{"name": "command", "type": "ORBITAL_COMMAND"}] and "{command}" in catch_all["samples"]
    values = {v["name"]["value"] for t in lm["types"] if t["name"] == "ORBITAL_COMMAND" for v in t["values"]}
    guide = json.loads((ROOT / "alexa" / "commands.json").read_text(encoding="utf-8"))
    missing = [c["say"] for g in guide["groups"] for c in g["commands"] if c["say"].strip().lower() not in values]
    assert not missing, f"agrega a ORBITAL_COMMAND (le enseña a Alexa cómo suenan las órdenes): {missing}"
