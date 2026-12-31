from regexes import parse_anon_intention, parse_named_intention


def test_named_intention_dash_format():
    assert parse_named_intention("Fulano - Pela saúde de Sicrano.") == {
        "name": "Fulano",
        "intention": "Pela saúde de Sicrano.",
    }


def test_named_intention_labeled_format():
    assert parse_named_intention("Nome: Fulano\n\nIntenção: Pela saúde de Sicrano.") == {
        "name": "Fulano",
        "intention": "Pela saúde de Sicrano.",
    }


def test_named_intention_labeled_takes_precedence():
    text = "Nome: Fulano\n\nIntenção: Pela saúde - de Sicrano."
    assert parse_named_intention(text) == {
        "name": "Fulano",
        "intention": "Pela saúde - de Sicrano.",
    }


def test_anon_intention_strips_prefix_case_insensitively():
    assert (
        parse_anon_intention("  Intenção Anônima:   Pela saúde do meu pai.  ")
        == "Pela saúde do meu pai."
    )


def test_anon_intention_fallback_strips_plain_text():
    assert parse_anon_intention("  Pela saúde do meu pai.  ") == "Pela saúde do meu pai."


def test_named_intention_returns_none_for_plain_text():
    assert parse_named_intention("Pela saúde do meu pai.") is None
