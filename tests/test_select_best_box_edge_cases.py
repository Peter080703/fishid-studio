import numpy as np
import pytest

from segmentar_peixes_auto import _select_best_box


def test_select_best_box_returns_the_only_detection():
    boxes = np.array([[5, 10, 45, 60]], dtype=float)

    selected, confidence, area = _select_best_box(boxes, np.array([0.8]), 10000.0)

    np.testing.assert_array_equal(selected, boxes[0])
    assert confidence == 0.8
    assert area == pytest.approx(0.2)


def test_select_best_box_respects_a_custom_minimum_area():
    boxes = np.array([[0, 0, 40, 25], [0, 0, 50, 50]], dtype=float)
    confidences = np.array([0.99, 0.55])

    default, _, _ = _select_best_box(boxes, confidences, 10000.0)
    filtered, confidence, area = _select_best_box(
        boxes, confidences, 10000.0, min_primary_area_frac=0.15
    )

    np.testing.assert_array_equal(default, boxes[0])
    np.testing.assert_array_equal(filtered, boxes[1])
    assert confidence == 0.55
    assert area == pytest.approx(0.25)


@pytest.mark.parametrize(("confidences", "winner"), [([0.9, 0.62], 1), ([0.9, 0.55], 0)])
def test_select_best_box_balances_confidence_and_square_root_of_area(confidences, winner):
    boxes = np.array([[0, 0, 25, 25], [5, 5, 85, 85]], dtype=float)

    selected, confidence, _ = _select_best_box(boxes, np.array(confidences), 10000.0)

    np.testing.assert_array_equal(selected, boxes[winner])
    assert confidence == confidences[winner]


def test_select_best_box_keeps_the_first_detection_on_a_score_tie():
    boxes = np.array([[0, 0, 40, 30], [50, 50, 90, 80]], dtype=float)

    selected, _, _ = _select_best_box(boxes, np.array([0.75, 0.75]), 10000.0)

    np.testing.assert_array_equal(selected, boxes[0])
