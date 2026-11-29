import subprocess
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import monitoramento_em  # noqa: E402
from monitoramento_em import (  # noqa: E402
    ALL_CLASSES,
    DISTRACTOR_CLASSES,
    FISH_CLASS_IDS,
    FISH_CLASSES,
    PERSON_CLASS,
    PERSON_CLASS_ID,
    PROMPT_TO_GROUP_PT,
    _gpu_temp_c,
    should_accept_expanded_sam_mask,
)


@pytest.mark.parametrize(
    ("area_box", "area_pt", "inter_with_box", "frame_area", "expected"),
    [
        (1000, 1500, 800, 10000, True),
        (1000, 900, 800, 10000, False),
        (1000, 1050, 800, 10000, False),
        (1000, 1051, 800, 10000, True),
        (1000, 3800, 800, 20000, True),
        (1000, 3801, 800, 20000, False),
        (1000, 2400, 800, 10000, True),
        (1000, 2401, 800, 10000, False),
        (1000, 1500, 700, 10000, True),
        (1000, 1500, 699, 10000, False),
        (0, 100, 0, 10000, False),
    ],
    ids=[
        "valid-expanded-mask",
        "smaller-expanded-mask",
        "boundary-exact-5pct-expansion-rejected",
        "boundary-just-above-5pct-expansion-accepted",
        "boundary-exact-3-8x-box-area-accepted",
        "boundary-above-3-8x-box-area-rejected",
        "boundary-exact-24pct-frame-area-accepted",
        "boundary-above-24pct-frame-area-rejected",
        "boundary-exact-70pct-overlap-accepted",
        "boundary-below-70pct-overlap-rejected",
        "zero-original-mask-area-safeguard",
    ],
)
def test_should_accept_expanded_sam_mask(area_box, area_pt, inter_with_box, frame_area, expected):
    assert should_accept_expanded_sam_mask(area_box, area_pt, inter_with_box, frame_area) is expected


def test_em_class_constants_and_prompt_group_invariants():
    for prompt in FISH_CLASSES:
        assert prompt in PROMPT_TO_GROUP_PT
        assert PROMPT_TO_GROUP_PT[prompt].strip()
    assert FISH_CLASS_IDS == set(range(len(FISH_CLASSES)))
    assert PERSON_CLASS_ID == len(FISH_CLASSES)
    assert ALL_CLASSES == FISH_CLASSES + [PERSON_CLASS] + DISTRACTOR_CLASSES
    distractor_ids = {ALL_CLASSES.index(c) for c in DISTRACTOR_CLASSES}
    assert FISH_CLASS_IDS.isdisjoint(distractor_ids)


def test_gpu_temp_c_formats_output_and_falls_back_to_nd(monkeypatch):
    monkeypatch.setattr(monitoramento_em.subprocess, "check_output", lambda *a, **kw: "62, 85\n")
    assert _gpu_temp_c() == "62C (uso GPU: 85%)"

    def _raise_fnf(*a, **kw):
        raise FileNotFoundError()

    monkeypatch.setattr(monitoramento_em.subprocess, "check_output", _raise_fnf)
    assert _gpu_temp_c() == "N/D"

    def _raise_timeout(*a, **kw):
        raise subprocess.TimeoutExpired(cmd="nvidia-smi", timeout=5)

    monkeypatch.setattr(monitoramento_em.subprocess, "check_output", _raise_timeout)
    assert _gpu_temp_c() == "N/D"
