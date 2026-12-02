import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from rastrear_peixes_auto import (  # noqa: E402
    compute_box_center_and_size,
    format_tracking_hud_text,
    should_save_autolabel_frame,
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


def test_should_save_autolabel_frame_uses_the_default_sampling_interval():
    assert should_save_autolabel_frame(True, ["0 0.5 0.5 0.2 0.3"], 10)
    assert not should_save_autolabel_frame(True, ["0 0.5 0.5 0.2 0.3"], 11)


def test_should_save_autolabel_frame_requires_enabled_labels_and_detections():
    assert not should_save_autolabel_frame(False, ["0 0.5 0.5 0.2 0.3"], 10)
    assert not should_save_autolabel_frame(True, [], 10)


def test_should_save_autolabel_frame_uses_a_custom_sampling_interval():
    assert should_save_autolabel_frame(True, ["0 0.5 0.5 0.2 0.3"], 6, step=3)
    assert not should_save_autolabel_frame(True, ["0 0.5 0.5 0.2 0.3"], 5, step=3)
