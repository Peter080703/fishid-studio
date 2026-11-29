"""Unit tests for the installable `fishid` CLI package."""

from __future__ import annotations

import csv
import io
from pathlib import Path

from fishid import __version__
from fishid.cli import main as fishid_main


def test_fishid_cli_version_and_obis_export(tmp_path: Path):
    assert __version__ == "1.1.0"

    in_csv = tmp_path / "resumo_peixes.csv"
    in_csv.write_text(
        "peixe_id,classe_estimada,tamanho_cm,tamanho_px,qualidade_medicao\n"
        "1,Thunnus albacares,104.5,610.2,alta\n",
        encoding="utf-8",
    )
    out_csv = tmp_path / "occurrence.csv"

    rc = fishid_main(
        [
            "export-obis",
            str(in_csv),
            "-o",
            str(out_csv),
            "--lat",
            "-26.9078",
            "--lon",
            "-48.6619",
            "--event-date",
            "2026-11-29T12:00:00Z",
        ]
    )
    assert rc == 0
    assert out_csv.is_file()

    rows = list(csv.DictReader(io.StringIO(out_csv.read_text(encoding="utf-8"))))
    assert len(rows) == 1
    assert rows[0]["scientificName"] == "Thunnus albacares"
    assert rows[0]["scientificNameID"] == "urn:lsid:marinespecies.org:taxname:127027"
    assert rows[0]["basisOfRecord"] == "MachineObservation"
