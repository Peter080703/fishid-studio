from pathlib import Path

import cv2
import numpy as np
import pytest

from segmentar_peixes_auto import _read_image_task


@pytest.mark.parametrize(
    ("max_side", "inference_shape", "expected_scale"),
    [(16, (12, 16, 3), 1.0), (8, (6, 8, 3), 0.5)],
)
def test_read_image_task_keeps_original_and_sizes_inference_image(
    tmp_path: Path, max_side: int, inference_shape: tuple[int, int, int], expected_scale: float
):
    path = tmp_path / "fish.png"
    original = np.full((12, 16, 3), (30, 100, 180), dtype=np.uint8)
    assert cv2.imwrite(str(path), original)

    idx, img_bgr, infer_bgr, scale = _read_image_task((7, path, max_side))

    assert idx == 7
    np.testing.assert_array_equal(img_bgr, original)
    assert infer_bgr is not None
    assert infer_bgr.shape == inference_shape
    assert scale == expected_scale


def test_read_image_task_returns_empty_result_for_missing_path(tmp_path: Path):
    assert _read_image_task((9, tmp_path / "missing.png", 8)) == (9, None, None, 1.0)
