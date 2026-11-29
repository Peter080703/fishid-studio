import sys
from pathlib import Path

import pandas as pd
import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from rastrear_peixes_auto import (  # noqa: E402
    PALETTE_BGR,
    RESUMO_COLUMNS,
    _color_for_id,
    summarize_trajectories,
)


def test_summarize_trajectories_multi_fish_sorted_descending():
    traj_rows = [
        {
            "frame": 0,
            "tempo_s": 0.0,
            "track_id": 1,
            "largura_px": 100,
            "confianca": 0.80,
            "classe_prompt": "fish",
        },
        {
            "frame": 1,
            "tempo_s": 0.5,
            "track_id": 1,
            "largura_px": 120,
            "confianca": 0.90,
            "classe_prompt": "fish",
        },
        {
            "frame": 0,
            "tempo_s": 0.0,
            "track_id": 2,
            "largura_px": 200,
            "confianca": 0.70,
            "classe_prompt": "tuna",
        },
        {
            "frame": 1,
            "tempo_s": 0.4,
            "track_id": 2,
            "largura_px": 210,
            "confianca": 0.80,
            "classe_prompt": "tuna",
        },
        {
            "frame": 2,
            "tempo_s": 1.2,
            "track_id": 2,
            "largura_px": 220,
            "confianca": 0.90,
            "classe_prompt": "fish",
        },
    ]

    df = summarize_trajectories(traj_rows)

    assert list(df["track_id"]) == [2, 1]
    row_2 = df.iloc[0]
    assert row_2["frames_visiveis"] == 3
    assert row_2["primeiro_segundo"] == pytest.approx(0.0)
    assert row_2["ultimo_segundo"] == pytest.approx(1.2)
    assert row_2["confianca_media"] == pytest.approx(0.80)
    assert row_2["largura_media_px"] == pytest.approx(210.0)
    assert row_2["classe_prevista"] == "tuna"
    assert row_2["duracao_em_cena_s"] == pytest.approx(1.2)

    row_1 = df.iloc[1]
    assert row_1["frames_visiveis"] == 2
    assert row_1["primeiro_segundo"] == pytest.approx(0.0)
    assert row_1["ultimo_segundo"] == pytest.approx(0.5)
    assert row_1["confianca_media"] == pytest.approx(0.85)
    assert row_1["largura_media_px"] == pytest.approx(110.0)
    assert row_1["classe_prevista"] == "fish"
    assert row_1["duracao_em_cena_s"] == pytest.approx(0.5)


def test_summarize_trajectories_empty_returns_expected_columns():
    df = summarize_trajectories([])
    assert isinstance(df, pd.DataFrame)
    assert df.empty
    for col in (
        "track_id",
        "frames_visiveis",
        "primeiro_segundo",
        "ultimo_segundo",
        "confianca_media",
        "largura_media_px",
        "duracao_em_cena_s",
    ):
        assert col in df.columns
    assert list(df.columns) == RESUMO_COLUMNS


def test_color_for_id_returns_valid_bgr_and_wraps_palette():
    palette_len = len(PALETTE_BGR)
    for tid in (0, 1, 2, palette_len - 1, palette_len, palette_len + 3):
        color = _color_for_id(tid)
        assert color == PALETTE_BGR[tid % palette_len]
        assert len(color) == 3
        assert all(isinstance(c, int) and 0 <= c <= 255 for c in color)
