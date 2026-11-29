import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from rastrear_peixes_auto import (  # noqa: E402
    compute_box_center_and_size,
    format_tracking_hud_text,
)


def test_format_tracking_hud_text_zero_and_positive_counts():
    assert format_tracking_hud_text(0, 0) == "Peixes unicos rastreados: 0 | Frame 0"
    assert format_tracking_hud_text(3, 42) == "Peixes unicos rastreados: 3 | Frame 42"
    assert format_tracking_hud_text(15, 1200) == "Peixes unicos rastreados: 15 | Frame 1200"


def test_compute_box_center_and_size_rounding_and_center():
    """Verify rounding of box coordinates and integer center/size calculation."""
    box = np.array([10.2, 20.6, 50.4, 80.9])
    assert compute_box_center_and_size(box) == (10, 21, 50, 81, 40, 60, 30, 51)


def test_compute_box_center_and_size_clamps_degenerate_dimensions():
    assert compute_box_center_and_size((15, 25, 15, 25)) == (15, 25, 15, 25, 1, 1, 15, 25)
    assert compute_box_center_and_size((30, 40, 20, 10)) == (30, 40, 20, 10, 1, 1, 30, 40)
