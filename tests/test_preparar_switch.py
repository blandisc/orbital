"""El vigilante de la Mac que arma los juegos de Switch (scripts/preparar_switch/preparar.py; auditoría del 14 dic 2026).

Fer, 14 dic 2026: «vamos a usar puros juegos construidos para iOS… ver que funciona todo». Un pedido nunca se queda
congelado: lo que falla termina en «error» con su porqué en español (qué falta y cómo arreglarlo), lo que mata al proceso
se reintenta con tope, la TV reiniciándose (502) es «la TV no contesta» y el trabajo viejo no le habla al pedido nuevo.
"""

from __future__ import annotations

import importlib.util
import io
import json
import re
import shutil
import subprocess
import sys
import urllib.error
from pathlib import Path

import pytest

RAIZ = Path(__file__).resolve().parents[1]
SCRIPT = RAIZ / "scripts/preparar_switch/preparar.py"
PARTIDAS = RAIZ / "ios/Engines/OrbitalPartidas"


def _cargar():
    spec = importlib.util.spec_from_file_location("preparar_switch", SCRIPT)
    modulo = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(modulo)
    return modulo


@pytest.fixture
def pr(tmp_path, monkeypatch):
    modulo = _cargar()
    monkeypatch.setattr(modulo, "MOTORES", tmp_path / "motores")
    (tmp_path / "motores").mkdir()
    monkeypatch.setattr(modulo, "iphone_al_alcance", lambda iphone: True)
    return modulo


class TeleFalsa:
    """La TV de mentiras, que se porta como la de verdad (`orbital/server/public.py` y `Queue.report` de
    `orbital/switch_prep.py`, b6403247): la Mac le habla con el `Tele` real (avisar, sigue, sabe, pedidos) y esta contesta
    lo que contestaría la TV: guarda `motivo`; con otro `asked`, 409 sin tocar nada; un aviso que no es final sobre un pedido
    ya terminado no lo toca; un estado que no conoce es 422 y un juego que no está, 404. `GET /prepare` trae `now`.
    `apagada`: rutas que contestan como la TV reiniciándose (502 de Funnel)."""

    def __init__(self, pr, pedidos, capacidades=(), now=None):
        self.pr, self.lista, self.dichos, self.bajadas = pr, {p["id"]: dict(p) for p in pedidos}, [], 0
        self.capacidades, self.now, self.apagada, self.reloj = set(capacidades), now, set(), 1000.0

    # El Tele de verdad.
    def avisar(self, *a, **k):
        return self.pr.Tele.avisar(self, *a, **k)

    def sigue(self, pedido):
        return self.pr.Tele.sigue(self, pedido)

    def sabe(self, capacidad):
        return self.pr.Tele.sabe(self, capacidad)

    def pedidos(self):
        return self.pr.Tele.pedidos(self)

    def pedir(self, *a, **k):
        self.bajadas += 1
        raise AssertionError("no debía bajar nada")

    # Lo que contesta la TV.
    def json(self, ruta, cuerpo=None):
        if any(ruta.startswith(r) for r in self.apagada):
            raise self.pr.TeleApagada("la TV no contesta (502)")
        if ruta == "/api/ping":
            return {"ok": True, "capabilities": sorted(self.capacidades)}
        if ruta == "/api/companion/games/prepare":
            return {"games": [dict(p) for p in self.lista.values()], "now": self.now or self.reloj}
        if ruta.startswith("/api/companion/games/files"):
            self.bajadas += 1
            return {"files": []}
        if ruta == "/api/companion/games/prepare/state":
            estados = ("pedido", "bajando", "convirtiendo", "compilando", "instalando", "lista", "error") + (
                ("no-convertible",) if "switch_no_convertible" in self.capacidades else ())
            if cuerpo["state"] not in estados:
                raise urllib.error.HTTPError(ruta, 422, "Falta qué juego o en qué va", None, None)
            entrada = self.lista.get(cuerpo["id"])
            if entrada is None:
                raise urllib.error.HTTPError(ruta, 404, "Ese juego no está en la lista", None, None)
            if cuerpo.get("asked") is not None and cuerpo["asked"] != entrada.get("asked"):
                raise urllib.error.HTTPError(ruta, 409, "Ese pedido ya es otro: lo volvieron a pedir", None, None)
            finales = ("lista", "error", "no-convertible")
            if entrada.get("state") in finales and cuerpo["state"] not in finales:
                return dict(entrada)
            self.reloj += 1
            entrada.update(state=cuerpo["state"], progress=cuerpo.get("progress"), detail=cuerpo.get("detail") or None,
                           motivo=(cuerpo.get("motivo") or None), changed=self.reloj)
            self.dichos.append((cuerpo["state"], cuerpo.get("detail"), cuerpo.get("motivo")))
            return dict(entrada)
        raise AssertionError(ruta)


def _pedido(**extra):
    return {"id": "emu:switch:9", "title": "Mario Party Jamboree", "app": "mario-party", "state": "pedido",
            "asked": 100.0, **extra}


def _ultimo(tele):
    return next(iter(tele.lista.values()))


def test_sin_nxnative_falla_de_inmediato_en_espanol_y_sin_bajar_nada(pr):
    tele = TeleFalsa(pr, [_pedido()])
    pr.vuelta(tele, "iphone", True)
    final = _ultimo(tele)
    assert (final["state"], final["motivo"]) == ("error", "sin-convertidor")
    assert final["detail"] == "Falta el convertidor en tu Mac: hay que armar nxnative otra vez"
    assert tele.bajadas == 0
    assert all(estado != "bajando" for estado, _, _ in tele.dichos)


def test_lo_que_antes_era_sys_exit_ahora_marca_el_pedido_como_fallido(pr, monkeypatch):
    """2c: `sys.exit` dentro de un pedido mataba al vigilante; el pedido se quedaba en «convirtiendo» para siempre."""
    codigo = SCRIPT.read_text(encoding="utf-8")
    dentro = codigo[codigo.index("def llaves("):codigo.index("def llave_tv(")]
    dentro += codigo[codigo.index("def bajar("):codigo.index("def main(")]
    assert "sys.exit" not in dentro, "dentro de un pedido, una Falla en español; nunca sys.exit"

    monkeypatch.setattr(pr, "herramientas", lambda nxnative: None)
    monkeypatch.setattr(pr, "bajar", lambda tele, pedido, destino: None)
    monkeypatch.setattr(pr.subprocess, "run", lambda *a, **k: subprocess.CompletedProcess(a, 44, "", ""))
    tele = TeleFalsa(pr, [_pedido()])
    pr.vuelta(tele, "iphone", True)  # no sale del proceso
    final = _ultimo(tele)
    assert (final["state"], final["motivo"]) == ("error", "sin-llaves")
    assert final["detail"] == "Faltan las llaves de la Switch en tu Mac: guárdalas en su llavero"


def test_un_pedido_que_mata_al_proceso_se_reintenta_con_tope(pr, monkeypatch):
    monkeypatch.setattr(pr, "MOTORES", pr.MOTORES)

    def muere(*a, **k):
        raise SystemExit("la Mac se apagó a la mitad")

    monkeypatch.setattr(pr, "atender", muere)
    tele = TeleFalsa(pr, [_pedido(state="convirtiendo")])
    for _ in range(pr.TOPE_INTENTOS):
        with pytest.raises(SystemExit):
            pr.vuelta(tele, "iphone", True)
    pr.vuelta(tele, "iphone", True)
    final = _ultimo(tele)
    assert (final["state"], final["detail"]) == ("error", f"Tu Mac lo intentó {pr.TOPE_INTENTOS} veces y no pudo terminar")
    # Un pedido nuevo del mismo juego (otro `asked`) empieza de cero.
    tele.lista["emu:switch:9"].update(state="pedido", asked=200.0)
    with pytest.raises(SystemExit):
        pr.vuelta(tele, "iphone", True)


def test_esperar_a_la_tv_o_al_iphone_no_gasta_intentos(pr, monkeypatch):
    """La TV se reinicia a media bajada (502): el atender de verdad sale con TeleApagada y la vuelta no gasta intento."""
    monkeypatch.setattr(pr, "herramientas", lambda nxnative: None)
    tele = TeleFalsa(pr, [_pedido(state="bajando")])
    tele.apagada = {"/api/companion/games/files"}
    for _ in range(pr.TOPE_INTENTOS + 2):
        with pytest.raises(pr.TeleApagada):
            pr.vuelta(tele, "iphone", True)
    assert _ultimo(tele)["state"] == "bajando"
    assert tele.bajadas == 0


def test_sin_espacio_dice_cuanto_liberar(pr, monkeypatch):
    monkeypatch.setattr(pr.shutil, "disk_usage", lambda carpeta: type("U", (), {"free": 5 * pr.GB})())
    with pytest.raises(pr.Falla) as falla:
        pr.espacio(por_bajar=8 * pr.GB, juego=8 * pr.GB, carpeta=pr.MOTORES)
    assert falla.value.motivo == "sin-espacio"
    assert falla.value.texto == "Tu Mac no tiene espacio: libera 21 GB", "el juego cabe 3 veces: bajado, convertido y compilado"
    pr.espacio(por_bajar=0, juego=pr.GB, carpeta=pr.MOTORES)  # cabe: no dice nada


def test_un_502_de_funnel_es_la_tv_que_no_contesta(pr, monkeypatch):
    def cae(req, timeout):
        raise urllib.error.HTTPError(req.full_url, 502, "Bad Gateway", {}, io.BytesIO(b""))

    monkeypatch.setattr(pr.urllib.request, "urlopen", cae)
    with pytest.raises(pr.TeleApagada, match=r"la TV no contesta \(502\)"):
        pr.Tele("https://tv", "llave").pedidos()

    def tiempo(req, timeout):
        raise pr.socket.timeout("timed out")  # Python 3.9: no es TimeoutError

    monkeypatch.setattr(pr.urllib.request, "urlopen", tiempo)
    with pytest.raises(pr.TeleApagada):
        pr.Tele("https://tv", "llave").pedidos()


def test_al_cancelar_se_borra_lo_bajado_y_lo_armado(pr, monkeypatch):
    for carpeta in ("nx-src-mario-party", "nx-work-mario-party"):
        (pr.MOTORES / carpeta).mkdir()
        (pr.MOTORES / carpeta / "juego.nsp").write_bytes(b"x")

    def cancelado(tele, pedido, *a):
        raise pr.Cancelado(pedido["id"])

    monkeypatch.setattr(pr, "atender", cancelado)
    pr.vuelta(TeleFalsa(pr, [_pedido(state="bajando")]), "iphone", True)
    assert not (pr.MOTORES / "nx-src-mario-party").exists()
    assert not (pr.MOTORES / "nx-work-mario-party").exists()


def test_el_trabajo_viejo_no_le_habla_al_pedido_nuevo(pr, monkeypatch):
    """5c: cancelas y lo vuelves a pedir mientras la Mac armaba el viejo: el viejo se detiene y no dice «lista»."""
    tele = TeleFalsa(pr, [_pedido(state="bajando")])
    viejo = dict(tele.lista["emu:switch:9"])
    tele.lista["emu:switch:9"].update(state="pedido", asked=200.0)  # el pedido nuevo
    with pytest.raises(pr.Cancelado):
        tele.avisar(viejo["id"], "convirtiendo", corrida=viejo["asked"])
    assert not tele.sigue(viejo)

    # La Tele de verdad: la TV contesta con el pedido nuevo (otro `asked`) y la Mac lo nota.
    respuesta = {"id": "emu:switch:9", "state": "convirtiendo", "asked": 200.0}

    class Respuesta(io.BytesIO):
        status = 200

    monkeypatch.setattr(pr.urllib.request, "urlopen", lambda req, timeout: Respuesta(json.dumps(respuesta).encode()))
    with pytest.raises(pr.Cancelado):
        pr.Tele("https://tv", "llave").avisar("emu:switch:9", "convirtiendo", corrida=100.0)


def test_el_aviso_viejo_no_pisa_el_pedido_nuevo(pr):
    """Con la TV de b6403247: 409 y el pedido nuevo queda como estaba; la Mac lo toma como cancelado."""
    tele = TeleFalsa(pr, [_pedido(state="bajando")])
    tele.lista["emu:switch:9"].update(state="pedido", asked=200.0)
    with pytest.raises(pr.Cancelado):
        tele.avisar("emu:switch:9", "convirtiendo", corrida=100.0)
    assert tele.lista["emu:switch:9"]["state"] == "pedido"


@pytest.mark.parametrize(("capacidades", "estado", "detalle"), [
    ((), "error", "Este juego no se puede convertir"),
    (("switch_no_convertible",), "no-convertible", "Este juego usa algo que tu Mac aún no sabe convertir")])
def test_un_juego_que_nxnative_no_convierte_dice_que_no_se_puede(pr, monkeypatch, capacidades, estado, detalle):
    """Con una TV que anuncia `switch_no_convertible`, su propio estado final; con una vieja (422), «error» con motivo."""
    monkeypatch.setattr(pr, "herramientas", lambda nxnative: None)
    monkeypatch.setattr(pr, "bajar", lambda tele, pedido, destino: None)
    monkeypatch.setattr(pr, "llaves", lambda destino: destino / "prod.keys")
    monkeypatch.setattr(pr, "copiar_partidas", lambda nxnative: None)

    def correr(cmd, vigilar=None, **kw):
        kw["stdout"].write("Unsupported: this title uses a feature nxnative cannot translate\n")
        raise subprocess.CalledProcessError(1, cmd[:2])

    monkeypatch.setattr(pr, "correr", correr)
    tele = TeleFalsa(pr, [_pedido()], capacidades)
    pr.vuelta(tele, "iphone", True)
    final = _ultimo(tele)
    assert (final["state"], final["motivo"], final["detail"]) == (estado, "no-convertible", detalle)
    assert pr.vuelta(tele, "iphone", True) == 0, "lo que no se puede convertir ya no se vuelve a tomar"


def test_la_mac_pregunta_a_la_tv_si_sabe_decir_no_convertible(pr, monkeypatch):
    contrato = json.loads((RAIZ / "tests/fixtures/contract/companion_switch_prep_no_convertible.json").read_text("utf-8"))
    assert contrato["request"]["body"]["state"] == "no-convertible" and contrato["response"]["detail"]
    assert "no-convertible" in pr.FINALES
    respuestas = {"/api/ping": {"ok": True, "capabilities": ["game_alerts", "switch_no_convertible"]}}

    class Respuesta(io.BytesIO):
        status = 200

    monkeypatch.setattr(pr.urllib.request, "urlopen",
                        lambda req, timeout: Respuesta(json.dumps(respuestas[req.full_url[len("https://tv"):]]).encode()))
    assert pr.Tele("https://tv", "llave").sabe("switch_no_convertible")
    respuestas["/api/ping"] = {"ok": True, "capabilities": ["game_alerts"]}
    assert not pr.Tele("https://tv", "llave").sabe("switch_no_convertible")

    def apagada(req, timeout):
        raise pr.urllib.error.HTTPError(req.full_url, 502, "Bad Gateway", None, None)

    monkeypatch.setattr(pr.urllib.request, "urlopen", apagada)
    assert not pr.Tele("https://tv", "llave").sabe("switch_no_convertible")


def test_ningun_texto_para_fer_sale_en_ingles_ni_con_rutas(pr):
    for motivo, texto in pr.TEXTOS.items():
        assert "/" not in texto and "Errno" not in texto and "Command" not in texto, motivo
        assert not texto.endswith("."), f"{motivo}: sin punto final (el iPhone agrega el suyo)"
    assert pr.detalle_de(FileNotFoundError(2, "No such file or directory", "/Users/x/.venv/bin/python")) == (
        pr.TEXTOS["general"], "general")


def test_el_iphone_dice_lo_mismo_que_la_mac():
    """Los textos de las fallas viven en dos lados (la Mac los manda; el iPhone reconoce «no se puede convertir»)."""
    textos = _cargar().TEXTOS
    swift = (RAIZ / "ios/OrbitalCore/Sources/OrbitalCore/SwitchPrep.swift").read_text(encoding="utf-8")
    assert f'"{textos["no-convertible"]}"' in swift
    assert '"no-convertible"' in swift
    lleno = re.search(r'static let phoneFull = "([^"]+)"', swift).group(1)
    assert textos["sin-espacio-iphone"].startswith(lleno), "la fila del iPhone dice tal cual lo de tu iPhone lleno"


def test_cada_juego_se_arma_con_el_orbitalpartidas_de_hoy(pr, tmp_path):
    """7e: nxnative.patch se queda atrás (no traía BotonDeInicio ni LatidoDeApp); preparar.py copia el paquete al armar con
    copiar-a-motor.sh. Si una pieza nueva no llega a nxnative, esto falla."""
    nxnative = tmp_path / "nxnative"
    pr.copiar_partidas(nxnative, PARTIDAS)
    fuentes = nxnative / "dm/ios/Sources"
    suma = (fuentes / "OrbitalPartidas.swift").read_text(encoding="utf-8")
    script = (PARTIDAS / "copiar-a-motor.sh").read_text(encoding="utf-8")
    for pieza in sorted((PARTIDAS / "Sources/OrbitalPartidas").glob("*.swift")):
        if pieza.name in ("JuegoBajada.swift",):  # la baja Orbital, no la app del juego
            continue
        if pieza.name in ("Partida.swift", "StoredZip.swift"):
            destino = fuentes / pr.PARTIDAS_EN_NXNATIVE[pieza.name]
            assert destino.read_text(encoding="utf-8") == pieza.read_text(encoding="utf-8"), pieza.name
            continue
        if f"$src/{pieza.name}" not in script:
            continue  # pieza que todavía no se sube a las apps (otra sesión); la prueba de OrbitalPartidas la cuida
        assert pieza.read_text(encoding="utf-8") in suma, f"{pieza.name} no llega a nxnative"


def test_armar_partidas_no_usa_shell_y_sale_igual_que_el_guion(pr, tmp_path, monkeypatch):
    """En Windows no hay /bin/sh (ni ComSpec en la prueba): copiar_partidas copia con Python, sin abrir procesos. Y lo que
    arma es idéntico a lo que deja copiar-a-motor.sh, para que las dos copias no se separen."""
    def sin_procesos(*_a, **_k):
        raise AssertionError("copiar_partidas abrió un proceso")
    monkeypatch.setattr(pr.subprocess, "run", sin_procesos)
    nxnative = tmp_path / "nxnative"
    pr.copiar_partidas(nxnative, PARTIDAS)
    monkeypatch.undo()
    if shutil.which("sh") is None or sys.platform == "win32":
        return
    guion = tmp_path / "guion"
    subprocess.run(["sh", str(PARTIDAS / "copiar-a-motor.sh"), str(guion)], check=True, capture_output=True)
    for origen, nombre in pr.PARTIDAS_EN_NXNATIVE.items():
        assert (nxnative / "dm/ios/Sources" / nombre).read_bytes() == (guion / origen).read_bytes(), origen


def test_el_vigilante_no_hereda_llaves_de_api(pr, monkeypatch):
    monkeypatch.setenv("ANTHROPIC_API_KEY", "x")
    monkeypatch.setenv("OPENROUTER_API_KEY", "y")
    monkeypatch.setenv("PATH", "/usr/bin")
    pr.sin_secretos()
    assert "ANTHROPIC_API_KEY" not in pr.os.environ and "OPENROUTER_API_KEY" not in pr.os.environ
    assert pr.os.environ["PATH"] == "/usr/bin"
    agente = (RAIZ / "scripts/preparar_switch/agente.sh").read_text(encoding="utf-8")
    assert re.search(r"<string>/usr/bin/env</string><string>-i</string>", agente), "launchd: entorno limpio"
    assert "EnvironmentVariables" not in agente


# --- Revisión adversarial del 14 dic 2026 -------------------------------------------------------------------------------


def _armar_hasta_nxnative(pr, monkeypatch, salida, codigo=1):
    """El pedido llega a nxnative de verdad (`preparar`); nxnative dice `salida` y sale con `codigo`."""
    monkeypatch.setattr(pr, "herramientas", lambda nxnative: None)
    monkeypatch.setattr(pr, "bajar", lambda tele, pedido, destino: destino.mkdir(parents=True, exist_ok=True))
    monkeypatch.setattr(pr, "llaves", lambda destino: destino / "prod.keys")
    monkeypatch.setattr(pr, "copiar_partidas", lambda nxnative: None)

    def correr(cmd, vigilar=None, **kw):
        kw["stdout"].write(salida)
        if codigo:
            raise subprocess.CalledProcessError(codigo, cmd[:2])

    monkeypatch.setattr(pr, "correr", correr)


@pytest.mark.parametrize(("salida", "estado", "detalle", "se_queda"), [
    ("Unsupported: this title uses a feature nxnative cannot translate\n", "no-convertible",
     "Este juego usa algo que tu Mac aún no sabe convertir", False),
    ("OSError: [Errno 28] No space left on device\n", "error", "Tu Mac se quedó sin espacio: libera espacio y pídelo otra vez",
     True),
    ("MemoryError\n", "error", "Algo falló en tu Mac; el detalle está en su bitácora", True),
    ("KeyError: missing key area_application_key_00 (prod.keys viejas)\n", "error",
     "Algo falló en tu Mac; el detalle está en su bitácora", True),
    ("warning: unsupported option --foo, ignored\nTraceback (most recent call last):\nRuntimeError: boom\n", "error",
     "Algo falló en tu Mac; el detalle está en su bitácora", True),
])
def test_solo_la_firma_de_nxnative_dice_que_no_se_puede_convertir(pr, monkeypatch, salida, estado, detalle, se_queda):
    """1: «no se puede convertir» es definitivo y borra lo bajado (15 GB). Sin espacio, sin memoria o con llaves viejas se
    puede pedir otra vez: «error», y lo bajado se queda para no volver a bajarlo."""
    _armar_hasta_nxnative(pr, monkeypatch, salida)
    tele = TeleFalsa(pr, [_pedido()], ("switch_no_convertible",))
    pr.vuelta(tele, "iphone", True)
    final = _ultimo(tele)
    assert (final["state"], final["detail"]) == (estado, detalle)
    assert (pr.MOTORES / "nx-src-mario-party").exists() is se_queda


def test_si_xcodebuild_list_falla_no_es_el_juego(pr, monkeypatch):
    def lista(codigo, err="", out=""):
        monkeypatch.setattr(pr.subprocess, "run", lambda *a, **k: subprocess.CompletedProcess(a, codigo, out, err))

    lista(69, err="You have not agreed to the Xcode license agreements.")
    with pytest.raises(pr.Falla) as falla:
        pr.esquema(pr.MOTORES / "NxNative.xcworkspace", "Mario Party")
    assert falla.value.motivo == "sin-xcode"
    lista(1, err="xcodebuild: error: something odd")
    with pytest.raises(pr.Falla) as falla:
        pr.esquema(pr.MOTORES / "NxNative.xcworkspace", "Mario Party")
    assert falla.value.motivo == "general"
    lista(0, out="Schemes:\n    Otro (Otro)\n")
    with pytest.raises(pr.Falla) as falla:
        pr.esquema(pr.MOTORES / "NxNative.xcworkspace", "Mario Party")
    assert falla.value.motivo == "general", "sin el esquema: falló el armado, no «no se puede convertir»"
    lista(0, out="Schemes:\n    Mario Party (DmIOS)\n")
    assert pr.esquema(pr.MOTORES / "NxNative.xcworkspace", "Mario Party") == "Mario Party (DmIOS)"


def _app_armada(pr, monkeypatch):
    app = pr.MOTORES / "nx-work-mario-party/xcode-derived-data/Build/Products/Release-iphoneos/DmIOS.app"
    app.mkdir(parents=True)
    monkeypatch.setattr(pr, "herramientas", lambda nxnative: None)
    monkeypatch.setattr(pr, "bajar", lambda tele, pedido, destino: None)
    monkeypatch.setattr(pr, "preparar", lambda a, decir, vigilar: app)
    return app


@pytest.mark.parametrize(("dijo", "detalle"), [
    ("ERROR: The device is locked. (com.apple.dt.CoreDeviceError error 4000)\n",
     "Tu iPhone no contestó: desbloquéalo y déjalo cerca de tu Mac"),
    ("ERROR: The device does not have enough storage space to install the app.\n",
     "Tu iPhone no tiene espacio: libera espacio en él y se instala solo"),
])
def test_si_el_iphone_no_acepta_la_app_se_espera_y_la_app_se_guarda(pr, monkeypatch, dijo, detalle):
    """2: con el iPhone bloqueado (o lleno) el pedido no termina en error ni se borra la app ya armada: «instalando» con el
    porqué, y la siguiente vuelta lo intenta otra vez, hasta TOPE_ESPERA_IPHONE."""
    app = _app_armada(pr, monkeypatch)
    vigilado = []

    def devicectl(cmd, vigilar=None, limite=None, **kw):
        vigilado.append((vigilar is not None, limite))
        kw["stdout"].write(dijo)
        raise subprocess.CalledProcessError(1, cmd[:2])

    monkeypatch.setattr(pr, "correr", devicectl)
    tele = TeleFalsa(pr, [_pedido()])
    pr.vuelta(tele, "iphone", True)
    final = _ultimo(tele)
    assert (final["state"], final["detail"]) == ("instalando", detalle)
    assert app.is_dir(), "la app armada se guarda para el siguiente intento"
    assert vigilado == [(True, pr.TOPE_INSTALAR)], "4: instalar lleva latido y su tope"
    pr.vuelta(tele, "iphone", True)  # la siguiente vuelta: no vuelve a convertir, solo reintenta
    assert len(vigilado) == 2 and _ultimo(tele)["state"] == "instalando"
    monkeypatch.setattr(pr, "TOPE_ESPERA_IPHONE", -1)
    pr.vuelta(tele, "iphone", True)
    assert _ultimo(tele)["state"] == "error"


def test_la_espera_al_iphone_cuenta_desde_la_primera_vez(pr):
    intentos = pr.Intentos(pr.MOTORES / "intentos.json")
    pedido = _pedido()
    assert intentos.esperando(pedido, ahora=1000) == 0
    intentos.otro(pedido)
    assert intentos.esperando(pedido, ahora=1600) == 600, "contar un intento no borra cuándo empezó a esperar"
    assert intentos.esperando({**pedido, "asked": 200.0}, ahora=2000) == 0, "un pedido nuevo empieza de cero"


@pytest.mark.skipif(sys.platform == "win32", reason="usa sleep")
def test_correr_respeta_su_limite(pr):
    with pytest.raises(subprocess.TimeoutExpired):
        pr.correr(["sleep", "5"], limite=1)


def test_el_latido_sobrevive_a_la_tv_reiniciandose(pr, monkeypatch):
    """3: un 502 de la TV a media conversión no mata la conversión; solo un pedido cancelado la detiene."""
    monkeypatch.setattr(pr, "herramientas", lambda nxnative: None)
    monkeypatch.setattr(pr, "bajar", lambda tele, pedido, destino: None)
    tele = TeleFalsa(pr, [_pedido()])
    vio = []

    def preparar(a, decir, vigilar):
        tele.apagada = {"/api/companion/games/prepare/state"}
        vigilar()  # no truena
        tele.apagada = set()
        vio.append("sigue")
        tele.lista.clear()  # lo cancelaron
        vigilar()
        vio.append("no debía seguir")

    monkeypatch.setattr(pr, "preparar", preparar)
    pr.vuelta(tele, "iphone", True)
    assert vio == ["sigue"]


def test_cada_vuelta_le_da_latido_a_todos_los_pedidos_de_la_mac(pr, monkeypatch):
    """4: uno esperando al iPhone mientras otro se convierte no debe salir como «Tu Mac no contesta»."""
    monkeypatch.setattr(pr, "atender", lambda *a, **k: None)
    espera = _pedido(id="emu:switch:1", state="instalando", detail="Esperando a tu iPhone", changed=1.0)
    nuevo = _pedido(id="emu:switch:2", state="pedido", changed=1.0)
    tele = TeleFalsa(pr, [espera, nuevo])
    pr.vuelta(tele, "iphone", True)
    assert tele.lista["emu:switch:1"]["changed"] > 1.0
    assert tele.lista["emu:switch:1"]["detail"] == "Esperando a tu iPhone", "el latido no borra el porqué"
    assert tele.lista["emu:switch:2"]["changed"] == 1.0, "lo que la Mac no ha tomado sigue «Esperando a tu Mac»"


def test_un_disco_que_se_llena_a_la_mitad_no_inventa_cifra(pr):
    texto, motivo = pr.detalle_de(OSError(28, "No space left on device"))
    assert motivo == "sin-espacio" and not re.search(r"\d", texto)


def test_xcode_tiene_que_contestar_no_basta_con_estar_en_el_path(pr, monkeypatch):
    nxnative = pr.MOTORES / "nxnative"
    (nxnative / ".venv/bin").mkdir(parents=True)
    (nxnative / ".venv/bin/python").write_text("")
    (pr.MOTORES / "NxNative.xcworkspace").mkdir()

    def run(cmd, **k):
        return subprocess.CompletedProcess(cmd, 69 if cmd[:2] == ["xcodebuild", "-version"] else 0, "", "")

    monkeypatch.setattr(pr.subprocess, "run", run)
    with pytest.raises(pr.Falla) as falla:
        pr.herramientas(nxnative)
    assert falla.value.motivo == "sin-xcode"
