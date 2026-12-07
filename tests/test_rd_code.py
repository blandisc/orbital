"""RC1 · Real-Debrid con un código (como el iPhone, `RealDebridDevice.swift`): pedir el código, esperar a que lo apruebes,
cambiarlo por la llave, guardarla como tu clave y renovarla sola antes de que venza. Nada sale a internet."""

import io
import json
import time
import urllib.error
import urllib.parse

import pytest

from orbital.library import rd_device, realdebrid
from orbital.library.trakt.base import DeviceCode


class Res(io.BytesIO):
    status = 200

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        return False


class Opener:
    def __init__(self):
        self.approved = False
        self.tokens = 0
        self.calls = []

    def __call__(self, req, timeout=None):
        url = urllib.parse.urlparse(req.full_url)
        self.calls.append((url.path, dict(urllib.parse.parse_qsl(url.query)), req.data))
        if url.path.endswith("/device/code"):
            return Res(json.dumps({"device_code": "DEV", "user_code": "4IHF KYGV", "interval": 5, "expires_in": 600,
                                   "verification_url": "https://real-debrid.com/device"}).encode())
        if url.path.endswith("/device/credentials"):
            if not self.approved:
                raise urllib.error.HTTPError(req.full_url, 403, "no", {}, None)
            return Res(json.dumps({"client_id": "CID", "client_secret": "SECRET"}).encode())
        if url.path.endswith("/token"):
            self.tokens += 1
            return Res(json.dumps({"access_token": f"ACCESSTOKEN{self.tokens:041d}", "refresh_token": f"REFRESH{self.tokens}",
                                   "expires_in": 3600}).encode())
        raise AssertionError(url.path)


def test_the_code_asks_with_the_open_source_client_and_says_where():
    opener = Opener()
    code = rd_device.device_code(opener)
    assert code.user_code == "4IHF KYGV" and code.public()["url"] == "real-debrid.com/device"
    assert opener.calls[0][1] == {"client_id": rd_device.OPEN_SOURCE_CLIENT_ID, "new_credentials": "yes"}


def test_waiting_is_none_until_approved_then_the_credentials():
    opener = Opener()
    code = rd_device.device_code(opener)
    assert rd_device.credentials(code, opener) is None
    opener.approved = True
    assert rd_device.credentials(code, opener) == ("CID", "SECRET")


class User:
    def __init__(self, token, opener=None):
        self.token = token

    def user(self):
        return {"id": 7, "username": "fer", "type": "premium", "expiration": "2099-11-21T18:00:00.000Z"}


@pytest.fixture
def watch(library, monkeypatch):
    w = library.watch
    w.rd_opener = Opener()
    monkeypatch.setattr(realdebrid, "RealDebrid", User)
    return w


def test_approving_saves_the_key_and_renews_it_alone(watch):
    events = []
    watch.events.publish = events.append
    code = DeviceCode("DEV", "4IHF KYGV", "https://real-debrid.com/device", 1, time.time() + 60)
    watch._rd_link = code
    watch.rd_opener.approved = True
    assert watch._wait_rd_link(code, sleep=lambda s: None) == "linked"
    first = watch.credentials.get("realdebrid_token")
    assert first.startswith("ACCESSTOKEN") and watch.rd_connected_by_code()
    assert {"type": "rd-linked", "name": "fer"} in events
    assert watch.debrid_status(fresh=True)["source"] == "codigo"
    assert "SECRET" not in json.dumps(watch.debrid_status())  # la llave y lo de renovarla nunca salen
    # aún no vence: no se pide otra
    assert watch.debrid_key() == first and watch.rd_opener.tokens == 1
    # a punto de vencer: se renueva sola
    session = json.loads(watch.credentials.get(rd_device.OAUTH_KEY))
    watch.credentials.set(rd_device.OAUTH_KEY, json.dumps({**session, "expires_at": time.time() + 60}))
    renewed = watch.debrid_key()
    assert renewed != first and watch.rd_opener.tokens == 2
    assert watch.rd_opener.calls[-1][2] and b"code=REFRESH1" in watch.rd_opener.calls[-1][2]


def test_pasting_a_key_forgets_the_code_connection(watch):
    watch.credentials.set(rd_device.OAUTH_KEY, json.dumps({"client_id": "C", "client_secret": "S", "refresh": "R",
                                                          "expires_at": time.time() + 9999}))
    watch.set_rd_token("PASTEDKEYPASTEDKEYPASTEDKEYPASTEDKEYPASTEDKEYPASTED", "TV", source="tv", service="realdebrid")
    assert not watch.rd_connected_by_code()


def test_a_cancelled_or_expired_code_stops_waiting(watch):
    events = []
    watch.events.publish = events.append
    code = DeviceCode("DEV", "X", "https://real-debrid.com/device", 1, time.time() + 60)
    watch._rd_link = None
    assert watch._wait_rd_link(code, sleep=lambda s: None) == "cancelled"
    gone = DeviceCode("DEV", "X", "https://real-debrid.com/device", 1, time.time() - 1)
    assert watch._wait_rd_link(gone, sleep=lambda s: None) == "expired"
    assert events[-1]["type"] == "rd-link-failed"
