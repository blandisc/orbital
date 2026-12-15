"""TV de partidas de mentira para las pruebas del iPhone en el simulador (nunca la TV de verdad).

Contesta lo justo de `orbital/api/saves.py`: GET /api/saves/<id> (info con `history`), GET y PUT .../bundle (zip sin
comprimir) y GET /control, que dice qué recibió (cada subida con su `force`, la huella de ahora y las anteriores). Todo
vive en memoria y solo escucha en 127.0.0.1.

Uso: python3 scripts/tv_partidas_falsa/tv_partidas_falsa.py <puerto> [partida.sav] [nombre-en-la-tv]
Sin partida, empieza con una de 32 KB inventada (siempre la misma).
"""

import hashlib
import io
import json
import random
import sys
import time
import zipfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse


def huella(files):
    """La misma que `PartidaHash.of` en el iPhone: nombre, cero y sha256 de cada archivo, en orden."""
    if not files:
        return ""
    todo = b"".join(n.encode() + b"\0" + hashlib.sha256(files[n]).digest() for n in sorted(files))
    return hashlib.sha256(todo).hexdigest()[:32]


def comprimir(files):
    salida = io.BytesIO()
    with zipfile.ZipFile(salida, "w", zipfile.ZIP_STORED) as z:
        for nombre, datos in files.items():
            z.writestr(nombre, datos)
    return salida.getvalue()


def estado_inicial(argv):
    nombre = argv[3] if len(argv) > 3 else "Pokemon Esmeralda.sav"
    if len(argv) > 2:
        with open(argv[2], "rb") as f:
            datos = f.read()
    else:
        azar = random.Random(7)
        datos = bytes(azar.randrange(256) for _ in range(32 * 1024))
    return {"files": {nombre: datos}, "origin": "tv", "updated": time.time() - 3600, "history": [], "puts": []}


ESTADO = estado_inicial(sys.argv)


class TV(BaseHTTPRequestHandler):
    def contestar(self, codigo, cuerpo, tipo="application/json"):
        datos = cuerpo if isinstance(cuerpo, bytes) else json.dumps(cuerpo).encode()
        self.send_response(codigo)
        self.send_header("Content-Type", tipo)
        self.send_header("Content-Length", str(len(datos)))
        self.end_headers()
        self.wfile.write(datos)

    def do_GET(self):  # noqa: N802 (nombre de http.server)
        ruta = urlparse(self.path).path
        files = ESTADO["files"]
        if ruta == "/control":
            return self.contestar(200, {"hash": huella(files), "puts": ESTADO["puts"],
                                        "history": [x["hash"] for x in ESTADO["history"]]})
        if ruta.endswith("/bundle"):
            return self.contestar(200, comprimir(files), "application/zip")
        if ruta.startswith("/api/saves/"):
            return self.contestar(200, {"id": ruta.split("/")[3], "hash": huella(files), "updated": ESTADO["updated"],
                                        "origin": ESTADO["origin"], "size": sum(len(v) for v in files.values()),
                                        "files": len(files), "blank": False, "orphans": [],
                                        "history": ESTADO["history"]})
        return self.contestar(404, {"detail": "no"})

    def do_PUT(self):  # noqa: N802
        consulta = parse_qs(urlparse(self.path).query)
        cuerpo = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        z = zipfile.ZipFile(io.BytesIO(cuerpo))
        files = {i.filename: z.read(i) for i in z.infolist()}
        vieja = huella(ESTADO["files"])
        ESTADO["history"].insert(0, {"name": f"{time.time()}-{vieja}.zip", "hash": vieja, "saved": time.time(),
                                     "updated": ESTADO["updated"], "origin": ESTADO["origin"]})
        ESTADO["files"] = files
        ESTADO["origin"] = "iphone"
        ESTADO["updated"] = float(consulta.get("played_at", [time.time()])[0])
        ESTADO["puts"].append({"hash": huella(files), "force": consulta.get("force", [None])[0]})
        return self.contestar(200, {"hash": huella(files), "updated": ESTADO["updated"], "origin": "iphone"})

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), TV).serve_forever()
