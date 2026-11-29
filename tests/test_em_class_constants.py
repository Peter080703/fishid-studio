import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from monitoramento_em import (  # noqa: E402
    ALL_CLASSES,
    DISTRACTOR_CLASSES,
    FISH_CLASS_IDS,
    FISH_CLASSES,
    PERSON_CLASS,
    PERSON_CLASS_ID,
    PROMPT_TO_GROUP_PT,
)


def test_every_fish_class_maps_to_valid_group_in_prompt_to_group_pt():
    assert len(FISH_CLASSES) > 0
    for prompt in FISH_CLASSES:
        assert prompt in PROMPT_TO_GROUP_PT
        group = PROMPT_TO_GROUP_PT[prompt]
        assert isinstance(group, str) and len(group.strip()) > 0
    assert set(PROMPT_TO_GROUP_PT.keys()) == set(FISH_CLASSES)


def test_fish_class_ids_and_person_class_id_invariants():
    assert FISH_CLASS_IDS == set(range(len(FISH_CLASSES)))
    assert PERSON_CLASS_ID == len(FISH_CLASSES)
    assert PERSON_CLASS_ID not in FISH_CLASS_IDS
    assert ALL_CLASSES[PERSON_CLASS_ID] == PERSON_CLASS


def test_distractor_classes_excluded_from_fish_class_ids_and_all_classes_order():
    assert ALL_CLASSES == FISH_CLASSES + [PERSON_CLASS] + DISTRACTOR_CLASSES
    assert len(ALL_CLASSES) == len(set(ALL_CLASSES))
    distractor_ids = {ALL_CLASSES.index(cls) for cls in DISTRACTOR_CLASSES}
    assert FISH_CLASS_IDS.isdisjoint(distractor_ids)
    assert PERSON_CLASS_ID not in distractor_ids
    for cls in DISTRACTOR_CLASSES:
        assert cls not in FISH_CLASSES
        assert cls not in PROMPT_TO_GROUP_PT
