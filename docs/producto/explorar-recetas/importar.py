"""Importador de la muestra local. Ver PREMIOS.md para archivos de origen y alcance."""

import csv
import gzip
import io
import json
import zipfile
from pathlib import Path

import bs4


def rows(z, i=0):
    f = zipfile.ZipFile(z + ".zip")
    return list(
        csv.DictReader(io.TextIOWrapper(f.open(f.namelist()[i]), encoding="utf-8-sig"), delimiter="\t" if z == "osc" else ",")
    )


labels = {
    "ACTOR IN A LEADING ROLE": "Actor principal",
    "ACTOR IN A SUPPORTING ROLE": "Actor de reparto",
    "ACTRESS IN A LEADING ROLE": "Actriz principal",
    "ACTRESS IN A SUPPORTING ROLE": "Actriz de reparto",
    "ANIMATED FEATURE FILM": "Película animada",
    "ART DIRECTION": "Diseño de producción",
    "ART DIRECTION (Black-and-White)": "Dirección de arte en blanco y negro",
    "ART DIRECTION (Color)": "Dirección de arte en color",
    "ASSISTANT DIRECTOR": "Asistencia de dirección",
    "AWARD OF COMMENDATION": "Reconocimiento especial",
    "BEST PICTURE": "Mejor película",
    "CASTING": "Casting",
    "CINEMATOGRAPHY": "Fotografía",
    "CINEMATOGRAPHY (Black-and-White)": "Fotografía en blanco y negro",
    "CINEMATOGRAPHY (Color)": "Fotografía en color",
    "COSTUME DESIGN": "Vestuario",
    "COSTUME DESIGN (Black-and-White)": "Vestuario en blanco y negro",
    "COSTUME DESIGN (Color)": "Vestuario en color",
    "DANCE DIRECTION": "Coreografía",
    "DIRECTING": "Dirección",
    "DIRECTING (Comedy Picture)": "Dirección de comedia",
    "DIRECTING (Dramatic Picture)": "Dirección de drama",
    "DOCUMENTARY (Feature)": "Documental",
    "DOCUMENTARY (Short Subject)": "Cortometraje documental",
    "FILM EDITING": "Montaje",
    "GORDON E. SAWYER AWARD": "Premio Gordon E. Sawyer",
    "HONORARY AWARD": "Honorífico",
    "INTERNATIONAL FEATURE FILM": "Película internacional",
    "IRVING G. THALBERG MEMORIAL AWARD": "Memorial Irving G. Thalberg",
    "JEAN HERSHOLT HUMANITARIAN AWARD": "Premio humanitario Jean Hersholt",
    "JOHN A. BONNER MEDAL OF COMMENDATION": "Medalla John A. Bonner",
    "MAKEUP AND HAIRSTYLING": "Maquillaje y peinado",
    "MEDAL OF COMMENDATION": "Medalla de reconocimiento",
    "MUSIC (Original Score)": "Música original",
    "MUSIC (Original Song Score or Adaptation Score)": "Música adaptada o canciones",
    "MUSIC (Original Song)": "Canción original",
    "SCIENTIFIC AND TECHNICAL AWARD (Academy Award of Merit)": "Ciencia y técnica · Mérito",
    "SCIENTIFIC AND TECHNICAL AWARD (Scientific and Engineering Award)": "Ciencia e ingeniería",
    "SCIENTIFIC AND TECHNICAL AWARD (Special Award)": "Ciencia y técnica · Especial",
    "SCIENTIFIC AND TECHNICAL AWARD (Technical Achievement Award)": "Logro técnico",
    "SCIENTIFIC OR TECHNICAL AWARD (Class I)": "Ciencia y técnica · I",
    "SCIENTIFIC OR TECHNICAL AWARD (Class II)": "Ciencia y técnica · II",
    "SCIENTIFIC OR TECHNICAL AWARD (Class III)": "Ciencia y técnica · III",
    "SHORT FILM (Animated)": "Cortometraje animado",
    "SHORT FILM (Live Action)": "Cortometraje de ficción",
    "SHORT SUBJECT (Color)": "Corto en color",
    "SHORT SUBJECT (Comedy)": "Corto de comedia",
    "SHORT SUBJECT (Novelty)": "Corto de novedad",
    "SHORT SUBJECT (One-reel)": "Corto de un rollo",
    "SHORT SUBJECT (Two-reel)": "Corto de dos rollos",
    "SOUND EDITING": "Edición de sonido",
    "SOUND MIXING": "Sonido y mezcla",
    "SOUND RECORDING": "Grabación de sonido",
    "SPECIAL ACHIEVEMENT AWARD": "Logro especial",
    "SPECIAL ACHIEVEMENT AWARD (Sound Editing)": "Logro especial en edición de sonido",
    "SPECIAL ACHIEVEMENT AWARD (Sound Effects Editing)": "Logro especial en edición de efectos sonoros",
    "SPECIAL ACHIEVEMENT AWARD (Sound Effects)": "Logro especial en efectos sonoros",
    "SPECIAL ACHIEVEMENT AWARD (Visual Effects)": "Logro especial en efectos visuales",
    "SPECIAL AWARD": "Premio especial",
    "SPECIAL FOREIGN LANGUAGE FILM AWARD": "Especial de película extranjera",
    "UNIQUE AND ARTISTIC PICTURE": "Película artística y única",
    "VISUAL EFFECTS": "Efectos visuales",
    "WRITING (Adapted Screenplay)": "Guion adaptado",
    "WRITING (Original Screenplay)": "Guion original",
    "WRITING (Original Story)": "Historia original",
    "WRITING (Title Writing)": "Intertítulos",
}
data = {k: [] for k in ["oscar", "emmy", "globe", "palm", "bafta", "ariel"]}


def add(k, y, c, title, credit="", imdb="", n=0):
    t = lambda v: " ".join((v or "").split()).replace("|", " · ")
    if not t(title) and not t(credit):
        return
    data[k].append([int(y), t(c), t(title) or t(credit), t(credit) if t(title) and t(title) != t(credit) else "", imdb, n])


oscar = [i for i in rows("osc") if i["Winner"] == "True"]
cats = sorted(set(i["CanonicalCategory"] for i in oscar))
if set(cats) != set(labels):
    raise ValueError("Revisar las categorías canónicas")

for i in oscar:
    n = int(i["Ceremony"])
    y = [0, 1929, 1930, 1930, 1931, 1932][n] if n < 6 else n + 1928
    add("oscar", y, labels[i["CanonicalCategory"]], i["Film"], i["Name"] or i["Nominees"] or i["Detail"], i["FilmId"], n)
for i in rows("cannes"):
    k = {"BAFTA": "bafta", "Cannes": "palm", "Golden Globes": "globe"}.get(i["award"])
    if k and i["result"] == "won" and int(i["ceremony_year"]) <= 2026:
        add(k, i["ceremony_year"], i["category"], i["film"], i["nominees"], i["imdb"])
s = Path("arieljsonp").read_text()
a = json.loads(s[s.index("{") : s.rindex("}") + 1])["data"]
for i in a:
    if i["Ganador"] == "SI":
        n = int(i["Ceremonia"])
        add("ariel", n + (1945 if n <= 13 else 1958), i["Categorías"], i["Película"], i["Nombre"], "", n)
for i in rows("emmy", 1):
    if i["win"] == "True":
        add("emmy", i["year"], i["category"].strip().title(), i["nominee"], "" if i["staff"].startswith("n/a") else i["staff"])
for n in range(72, 79):
    for prefix in "pc":
        soup = bs4.BeautifulSoup(Path(prefix + str(n)).read_text(), "html.parser")
        for td in soup.select("table.wikitable td"):
            if not td.select_one("div"):
                continue
            cat = td.select_one("div").get_text(" ", strip=True)
            if not cat.startswith(("Outstanding ", "Exceptional ")):
                continue
            for b in td.select("li b"):
                v = b.get_text(" ", strip=True).strip("‡ ").split(" (")[0]
                if v:
                    add("emmy", 1948 + n, cat.title(), v)


def dump(x):
    return json.dumps(x, ensure_ascii=False, separators=(",", ":"))


for k, d in data.items():
    d.sort(key=lambda x: (-x[0], -x[5], x[1]))
    print(k, len(d), d[0][0], d[-1][0], len(set(i[1] for i in d)), d[0][:3])
Path("premios.json.gz").write_bytes(gzip.compress(dump(data).encode(), mtime=0))
