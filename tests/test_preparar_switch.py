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
    """La TV de mentiras: una lista de pedidos y lo que la Mac le fue diciendo."""

    def __init__(self, pr, pedidos, capacidades=()):
        self.pr, self.lista, self.dichos, self.bajadas = pr, {p["id"]: dict(p) for p in pedidos}, [], 0
        self.capacidades = set(capacidades)

    def sabe(self, capacidad):
        return capacidad in self.capacidades

    def pedidos(self):
        return [dict(p) for p in self.lista.values()]

    def json(self, ruta, cuerpo=None):
        if ruta.startswith("/api/companion/games/files"):
            self.bajadas += 1
            return {"files": []}
        raise AssertionError(ruta)

    def pedir(self, *a, **k):
        self.bajadas += 1
        raise AssertionError("no debía bajar nada")

    def avisar(self, juego, estado, avance=None, detalle=None, motivo=None, corrida=None):
        entrada = self.lista.get(juego)
        if entrada is None:
            raise self.pr.Cancelado(juego)
        if corrida is not None and entrada.get("asked") not in (None, corrida):
            raise self.pr.Cancelado(juego)
        if estado not in self.pr.FINALES + ("pedido", "bajando", "convirtiendo", "compilando", "instalando") or (
                estado == "no-convertible" and "switch_no_convertible" not in self.capacidades):
            raise urllib.error.HTTPError("/state", 422, "estado desconocido", None, None)  # una TV vieja
        entrada.update(state=estado, progress=avance, detail=detalle, motivo=motivo)
        self.dichos.append((estado, detalle, motivo))

    def sigue(self, pedido):
        return self.pr.Tele.sigue(self, pedido)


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
    def tv_apagada(*a, **k):
        raise pr.TeleApagada("la TV no contesta (502)")

    monkeypatch.setattr(pr, "atender", tv_apagada)
    tele = TeleFalsa(pr, [_pedido(state="bajando")])
    for _ in range(pr.TOPE_INTENTOS + 2):
        with pytest.raises(pr.TeleApagada):
            pr.vuelta(tele, "iphone", True)
    assert _ultimo(tele)["state"] == "bajando"


def test_sin_espacio_dice_cuanto_liberar(pr, monkeypatch):
    monkeypatch.setattr(pr.shutil, "disk_usage", lambda carpeta: type("U", (), {"free": 5 * pr.GB})())
    with pytest.raises(pr.Falla) as falla:
        pr.espacio(por_bajar=8 * pr.GB, juego=8 * pr.GB, carpeta=pr.MOTORES)
    assert falla.value.motivo == "sin-espacio"
    assert falla.value.texto == "Tu Mac no tiene espacio: libera 13 GB"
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
    assert tele.lista["emu:switch:9"]["state"] == "pedido"

    # La Tele de verdad: la TV contesta con el pedido nuevo (otro `asked`) y la Mac lo nota.
    respuesta = {"id": "emu:switch:9", "state": "convirtiendo", "asked": 200.0}

    class Respuesta(io.BytesIO):
        status = 200

    monkeypatch.setattr(pr.urllib.request, "urlopen", lambda req, timeout: Respuesta(json.dumps(respuesta).encode()))
    with pytest.raises(pr.Cancelado):
        pr.Tele("https://tv", "llave").avisar("emu:switch:9", "convirtiendo", corrida=100.0)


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
