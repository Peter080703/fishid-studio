import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from monitoramento_em import sanitize_experiment_tag  # noqa: E402


def test_sanitize_normal_tags():
    assert sanitize_experiment_tag("exp04_12h") == "exp04_12h"
    assert sanitize_experiment_tag("v5-baseline") == "v5-baseline"


def test_sanitize_special_chars_and_collapses_underscores():
    assert sanitize_experiment_tag("exp 04/test@v1") == "exp_04_test_v1"
    assert sanitize_experiment_tag("  foo///bar   baz  ") == "foo_bar_baz"
    assert sanitize_experiment_tag("__my__tag__") == "my_tag"


def test_sanitize_empty_or_punctuation_falls_back_to_run():
    assert sanitize_experiment_tag("") == "run"
    assert sanitize_experiment_tag("   ") == "run"
    assert sanitize_experiment_tag("///@@@") == "run"
    assert sanitize_experiment_tag("___") == "run"
