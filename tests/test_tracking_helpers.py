import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from rastrear_peixes_auto import format_tracking_hud_text  # noqa: E402


def test_format_tracking_hud_text_zero_and_positive_counts():
    assert format_tracking_hud_text(0, 0) == "Peixes unicos rastreados: 0 | Frame 0"
    assert format_tracking_hud_text(3, 42) == "Peixes unicos rastreados: 3 | Frame 42"
    assert format_tracking_hud_text(15, 1200) == "Peixes unicos rastreados: 15 | Frame 1200"
