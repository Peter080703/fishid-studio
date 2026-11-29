import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from rastrear_peixes_auto import FISH_PROMPTS as TRACKING_FISH_PROMPTS  # noqa: E402
from segmentar_peixes_auto import FISH_PROMPTS as SEGMENTATION_FISH_PROMPTS  # noqa: E402


def _assert_valid_prompt_vocabulary(prompts: list[str]) -> None:
    assert isinstance(prompts, list)
    assert len(prompts) > 0
    for prompt in prompts:
        assert isinstance(prompt, str)
        assert len(prompt) > 0
        assert prompt == prompt.strip()
        assert prompt == prompt.lower()
    assert len(prompts) == len(set(prompts))


def test_segmentation_fish_prompts_vocabulary_completeness_and_uniqueness():
    _assert_valid_prompt_vocabulary(SEGMENTATION_FISH_PROMPTS)
    for core_prompt in ("fish", "tuna", "marlin", "swordfish", "billfish", "shark"):
        assert core_prompt in SEGMENTATION_FISH_PROMPTS


def test_tracking_fish_prompts_vocabulary_completeness_and_uniqueness():
    _assert_valid_prompt_vocabulary(TRACKING_FISH_PROMPTS)
    for core_prompt in ("fish", "tuna", "marlin", "swordfish", "billfish", "shark"):
        assert core_prompt in TRACKING_FISH_PROMPTS
