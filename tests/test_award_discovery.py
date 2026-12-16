"""El archivo histórico puede orientar el motor, nunca añadir un destino por su cuenta."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

from orbital.foryou.discovery import collection_topics, discover

path = Path(__file__).resolve().parents[1] / "docs/producto/explorar-recetas/indice.py"
spec = spec_from_file_location("indice", path)
assert spec and spec.loader
index = module_from_spec(spec)
spec.loader.exec_module(index)


def test_real_context():
    memberships = index.load_index()
    assert "tt26315142" in memberships["category:ariel:Película"]
    assert "tt31938062" in memberships["category:emmy:Outstanding Drama Series"]
    assert "tt0019729" in memberships["edition:oscar:1930:2"]
    assert "tt0019729" not in memberships["edition:oscar:1930:3"]
    topics = collection_topics(memberships)
    items = [{"key": k, "kind": "movie"} for k in ("tt0133093", "tt31193180", "tt30144839")]
    for category, expected in (("Fotografía", "tt31193180"), ("Montaje", "tt0133093")):
        context = "category:oscar:" + category
        result = discover(items, topics, turn=2, anchor="tt15398776", context=context, exclude=["tt30144839"])
        assert result[0].imdb == expected and result[0].topic == context
        assert {c.imdb for c in result} == {"tt0133093", "tt31193180"}


def test_no_title_only_or_ambiguous_joins():
    rows = {"ariel": [[2025, "Película", "Sujo", "", "", 67]]}
    one = {"award_year": 2025, "title": "Sujo", "imdb": "tt30320410"}
    for extra in ({"award_year": 2024}, {"title": "Otra"}):
        assert not index.index_awards(rows, [{"id": "ariel", "winners": [{**one, **extra}]}])
    assert not index.index_awards(rows, [{"id": "ariel", "winners": [one, {**one, "imdb": "tt0000001"}]}])
