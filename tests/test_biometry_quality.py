import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from monitoramento_em import classify_biometry_quality  # noqa: E402


@pytest.mark.parametrize(
    ("valid_frames", "rel_error_pct", "touches_border", "expected"),
    [
        (10, 1.0, True, "PARCIAL"),
        (5, 5.0, True, "PARCIAL"),
        (1, 0.0, False, "PARCIAL"),
        (0, 0.0, False, "PARCIAL"),
        (1, 0.0, True, "PARCIAL"),
        (5, 5.0, False, "ALTA"),
        (10, 0.0, False, "ALTA"),
        (5, 4.9, False, "ALTA"),
        (6, 2.5, False, "ALTA"),
        (4, 0.0, False, "MEDIA"),
        (5, 5.1, False, "MEDIA"),
        (3, 10.0, False, "MEDIA"),
        (2, 5.0, False, "MEDIA"),
        (2, 0.0, False, "MEDIA"),
    ],
    ids=[
        "border-touch-is-parcial-even-with-many-frames",
        "border-touch-is-parcial-at-alta-boundary",
        "single-valid-frame-is-parcial",
        "zero-valid-frames-is-parcial",
        "single-frame-and-border-touch-is-parcial",
        "alta-at-exact-frame-and-error-boundaries",
        "alta-with-many-frames-and-zero-error",
        "alta-just-below-error-boundary",
        "alta-above-frame-boundary",
        "media-just-below-frame-boundary",
        "media-just-above-error-boundary",
        "media-few-frames-high-error",
        "media-min-frames-at-error-boundary",
        "media-min-frames-zero-error",
    ],
)
def test_classify_biometry_quality(valid_frames, rel_error_pct, touches_border, expected):
    assert classify_biometry_quality(valid_frames, rel_error_pct, touches_border) == expected


def test_classify_biometry_quality_defaults_to_no_border_touch():
    assert classify_biometry_quality(6, 2.0) == "ALTA"
    assert classify_biometry_quality(3, 2.0) == "MEDIA"
