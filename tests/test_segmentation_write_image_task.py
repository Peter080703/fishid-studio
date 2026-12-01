from pathlib import Path

import cv2
import numpy as np
from PIL import Image

from segmentar_peixes_auto import _write_image_task


def test_write_image_task_writes_jpeg_crop(tmp_path: Path):
    path = tmp_path / "fish.jpg"
    crop = np.full((12, 16, 3), (30, 100, 180), dtype=np.uint8)

    _write_image_task((path, crop, [cv2.IMWRITE_JPEG_QUALITY, 95]))

    with Image.open(path) as image:
        assert image.format == "JPEG"
        assert image.mode == "RGB"
        assert image.size == (16, 12)
        np.testing.assert_allclose(np.asarray(image), crop[:, :, ::-1], atol=2, rtol=0)


def test_write_image_task_preserves_binary_png_mask(tmp_path: Path):
    path = tmp_path / "fish.png"
    mask = np.array([[0, 255, 0], [255, 255, 0]], dtype=np.uint8)

    _write_image_task((path, mask, []))

    with Image.open(path) as image:
        assert image.format == "PNG"
        assert image.mode == "L"
        np.testing.assert_array_equal(np.asarray(image), mask)
