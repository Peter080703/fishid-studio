"""Unit tests for Darwin Core / OBIS export (#172)."""

from __future__ import annotations

import csv
import io
import json
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
BACKEND_DIR = REPO_ROOT / "backend"
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from darwin_core import (  # noqa: E402
    DARWIN_CORE_FIELDS,
    WORMS_TAXONOMY,
    build_darwin_core_rows,
    export_darwin_core_csv,
    resolve_worms_taxon,
)


def test_all_10_pelagic_species_have_valid_worms_lsids():
    assert len(WORMS_TAXONOMY) == 10
    for key, meta in WORMS_TAXONOMY.items():
        assert meta["scientificName"].lower() == key
        assert meta["scientificNameID"].startswith("urn:lsid:marinespecies.org:taxname:")
        assert meta["vernacularName"]


def test_resolve_worms_taxon_handles_scientific_common_and_unknown():
    tuna = resolve_worms_taxon("Thunnus albacares")
    assert tuna["scientificNameID"] == "urn:lsid:marinespecies.org:taxname:127027"

    by_common = resolve_worms_taxon("Dourado-do-mar")
    assert by_common["scientificName"] == "Coryphaena hippurus"

    unknown = resolve_worms_taxon("")
    assert unknown["scientificName"] == "Teleostei"


def test_export_darwin_core_csv_structure_and_dynamic_properties():
    sample = [
        {
            "peixe_id": 1,
            "classe_estimada": "Thunnus obesus",
            "tamanho_cm": 112.4,
            "min_cm": 108.8,
            "max_cm": 116.0,
            "tamanho_px": 636.6,
            "inicio_hms": "05:56:10",
            "fim_hms": "05:57:02",
            "qualidade_medicao": "alta",
            "confidence": 0.942,
        }
    ]
    csv_text = export_darwin_core_csv(
        sample,
        default_event_date="2026-11-29T12:00:00Z",
        decimal_latitude=-26.9078,
        decimal_longitude=-48.6619,
    )
    reader = list(csv.DictReader(io.StringIO(csv_text)))
    assert len(reader) == 1
    row = reader[0]
    assert list(row.keys()) == DARWIN_CORE_FIELDS
    assert row["scientificName"] == "Thunnus obesus"
    assert row["scientificNameID"] == "urn:lsid:marinespecies.org:taxname:127028"
    assert row["kingdom"] == "Animalia"
    assert row["basisOfRecord"] == "MachineObservation"
    assert row["occurrenceStatus"] == "present"
    assert row["geodeticDatum"] == "EPSG:4326"
    assert row["decimalLatitude"] == "-26.907800"
    assert row["decimalLongitude"] == "-48.661900"

    dyn = json.loads(row["dynamicProperties"])
    assert dyn["curvedBodyLengthCm"] == 112.4
    assert dyn["curvedBodyLengthPx"] == 636.6
    assert dyn["measurementQuality"] == "alta"


def test_build_darwin_core_rows_generates_unique_occurrence_ids():
    rows = build_darwin_core_rows(
        [{"species": "Xiphias gladius"}, {"species": "Xiphias gladius"}],
        default_event_date="2026-11-29T12:00:00Z",
    )
    assert len(rows) == 2
    assert rows[0]["occurrenceID"] != rows[1]["occurrenceID"]
