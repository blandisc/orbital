"""VE1-A (4 nov): el aviso de vencimiento de Real-Debrid que ya salió se guarda como «<vence>:<14|3|0>»."""

from orbital.api.ui import valid_setting


def test_rd_expiry_notice_valido():
    assert valid_setting("rd_expiry_notice", "1800000000:14")
    assert valid_setting("rd_expiry_notice", "0:0")
    assert not valid_setting("rd_expiry_notice", "1800000000:7")
    assert not valid_setting("rd_expiry_notice", 14)
    assert not valid_setting("rd_expiry_notice", "x:3")


def test_cloud_row_hidden_valido():
    """«Ocultar esta fila» (Fernando, 4 nov): cuándo la ocultaste, en segundos; 0 = se ve."""
    assert valid_setting("cloud_row_hidden", 1_800_000_000)
    assert valid_setting("cloud_row_hidden", 0)
    assert not valid_setting("cloud_row_hidden", True)
    assert not valid_setting("cloud_row_hidden", -1)
    assert not valid_setting("cloud_row_hidden", "1800000000")


def test_birth_year_valido():
    """ME-A: «Año en que naciste», los mismos años que el iPhone; None lo quita («Sin decir»)."""
    assert valid_setting("birth_year", 1985)
    assert valid_setting("birth_year", None)
    assert valid_setting("birth_year", 1940) and valid_setting("birth_year", 2015)
    assert not valid_setting("birth_year", 1939)
    assert not valid_setting("birth_year", 2016)
    assert not valid_setting("birth_year", True)
    assert not valid_setting("birth_year", "1985")


def test_learn_keys_valido():
    """BR-C/AR (15 dic 2026): los atajos aprendidos, { id: { count, last } }, con ids conocidos y números acotados."""
    assert valid_setting("learn_keys", {})
    assert valid_setting("learn_keys", {"section": {"count": 10, "last": 1_800_000_000}, "search": {"count": 0, "last": 0}})
    assert valid_setting("learn_keys", {"back": {"count": 1000, "last": 1}, "rows": {"count": 3, "last": 5}})
    assert not valid_setting("learn_keys", {"menu": {"count": 1, "last": 1}})  # AR-3: Menú nunca se retira
    assert not valid_setting("learn_keys", {"section": {"count": 1001, "last": 1}})
    assert not valid_setting("learn_keys", {"section": {"count": -1, "last": 1}})
    assert not valid_setting("learn_keys", {"section": {"count": True, "last": 1}})
    assert not valid_setting("learn_keys", {"section": {"count": 1, "last": 1.5}})
    assert not valid_setting("learn_keys", {"section": {"count": 1}})
    assert not valid_setting("learn_keys", {"section": {"count": 1, "last": 1, "x": 2}})
    assert not valid_setting("learn_keys", {"section": [1, 2]})
    assert not valid_setting("learn_keys", [])
    assert not valid_setting("learn_keys", None)
