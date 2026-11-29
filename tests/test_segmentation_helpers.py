import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from rastrear_peixes_auto import FISH_PROMPTS as TRACKING_FISH_PROMPTS  # noqa: E402
from segmentar_peixes_auto import (  # noqa: E402
    FISH_PROMPTS as SEGMENTATION_FISH_PROMPTS,
    compute_mask_area_pct,
)


def test_compute_mask_area_pct_empty_half_full_and_zero_area():
    empty_mask = np.zeros((10, 10), dtype=np.uint8)
    assert compute_mask_area_pct(empty_mask, 100.0) == 0.0

    half_mask = np.zeros((10, 10), dtype=np.uint8)
    half_mask[:5, :] = 255
    assert compute_mask_area_pct(half_mask, 100.0) == 50.0

    full_mask = np.full((10, 10), 255, dtype=np.uint8)
    assert compute_mask_area_pct(full_mask, 100.0) == 100.0

    # Guard against zero or negative inf_area (clamped to 1.0)
    single_px = np.zeros((2, 2), dtype=np.uint8)
    single_px[0, 0] = 255
    assert compute_mask_area_pct(single_px, 0.0) == 100.0
    assert compute_mask_area_pct(empty_mask, 0.0) == 0.0


def test_fish_prompts_are_non_empty_lowercase_stripped_and_unique():
    for prompts in (SEGMENTATION_FISH_PROMPTS, TRACKING_FISH_PROMPTS):
        assert isinstance(prompts, list) and len(prompts) > 0
        assert all(isinstance(p, str) and p and p == p.strip() and p == p.lower() for p in prompts)
        assert len(prompts) == len(set(prompts))
