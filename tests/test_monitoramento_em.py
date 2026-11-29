from __future__ import annotations

import sys
from pathlib import Path

import cv2
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from monitoramento_em import (  # noqa: E402
    _is_neon_buoy_mask,
    consolidate_tracks,
    measure_mask_length,
)


def test_measure_mask_length_empty_and_elongated_fish_mask():
    tiny_mask = np.zeros((100, 100), dtype=np.uint8)
    tiny_mask[10:14, 10:14] = 255
    tiny_res = measure_mask_length(tiny_mask)
    assert tiny_res["comprimento_curva_px"] == 0.0
    assert tiny_res["comprimento_eixo_px"] == 0.0
    assert tiny_res["area_px2"] < 40

    fish_mask = np.zeros((200, 300), dtype=np.uint8)
    cv2.ellipse(fish_mask, (150, 100), (100, 22), 0, 0, 360, 255, -1)
    fish_res = measure_mask_length(fish_mask)
    assert fish_res["area_px2"] > 1000
    assert fish_res["comprimento_eixo_px"] > 150.0
    assert fish_res["comprimento_curva_px"] >= fish_res["comprimento_eixo_px"]
    assert fish_res["largura_corpo_px"] > 20.0
    assert len(fish_res["centerline_pts"]) >= 2


def test_is_neon_buoy_mask_detects_neon_yellow_and_rejects_gray_fish():
    mask = np.zeros((120, 120), dtype=np.uint8)
    mask[20:60, 20:60] = 255

    # Neon yellow in BGR (high B=0, G=255, R=255 -> HSV H~30, S=255, V=255)
    yellow_frame = np.zeros((120, 120, 3), dtype=np.uint8)
    yellow_frame[20:60, 20:60] = (0, 255, 255)
    is_buoy, frac = _is_neon_buoy_mask(yellow_frame, mask)
    assert is_buoy is True
    assert frac >= 0.42

    # Neutral gray fish in BGR
    gray_frame = np.full((120, 120, 3), 128, dtype=np.uint8)
    is_gray_buoy, gray_frac = _is_neon_buoy_mask(gray_frame, mask)
    assert is_gray_buoy is False
    assert gray_frac < 0.42

    # Tiny mask (< 40 pixels)
    small_mask = np.zeros((120, 120), dtype=np.uint8)
    small_mask[0:3, 0:3] = 255
    assert _is_neon_buoy_mask(yellow_frame, small_mask) == (False, 0.0)


def _obs(frame: int, tempo_s: float, x1: int, y1: int, x2: int, y2: int) -> dict:
    return {
        "frame": frame,
        "tempo_s": tempo_s,
        "x1": x1,
        "y1": y1,
        "x2": x2,
        "y2": y2,
    }


def test_consolidate_tracks_merges_fragmented_keeps_separate_and_filters():
    tracks = {
        # Track 1 and Track 2 are sequential fragments of the same fish
        1: [_obs(1, 0.0, 100, 100, 160, 140), _obs(2, 0.5, 102, 100, 162, 140)],
        2: [_obs(4, 1.5, 108, 102, 168, 142), _obs(5, 2.0, 110, 102, 170, 142)],
        # Track 3 is far away and simultaneous with Track 1/2 -> stays separate
        3: [
            _obs(1, 0.0, 500, 400, 560, 440),
            _obs(2, 0.5, 502, 400, 562, 440),
            _obs(3, 1.0, 504, 400, 564, 440),
            _obs(4, 1.5, 506, 400, 566, 440),
        ],
        # Track 4 has only 1 frame -> filtered out by min_event_frames=3
        4: [_obs(10, 5.0, 300, 300, 340, 330)],
    }
    events = consolidate_tracks(
        tracks,
        merge_gap_s=2.0,
        merge_dist_px=50.0,
        min_event_frames=3,
    )
    assert len(events) == 2
    assert events[0]["track_ids"] == [1, 2]
    assert events[1]["track_ids"] == [3]
    assert [ev["event_id"] for ev in events] == [1, 2]
