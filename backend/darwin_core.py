"""Darwin Core / OBIS occurrence exporter for FishID Studio (#172).

Generates TDWG Darwin Core (`Occurrence` core) CSV files compatible with
OBIS (Ocean Biodiversity Information System) and GBIF, including official
WoRMS LSIDs (`scientificNameID`) and curved-body biometric measurements in
`dynamicProperties`.
"""

from __future__ import annotations

import csv
import io
import json
import uuid
from datetime import datetime, timezone
from typing import Any, Iterable

DARWIN_CORE_FIELDS: list[str] = [
    "occurrenceID",
    "eventDate",
    "scientificName",
    "scientificNameID",
    "vernacularName",
    "kingdom",
    "basisOfRecord",
    "occurrenceStatus",
    "organismQuantity",
    "organismQuantityType",
    "decimalLatitude",
    "decimalLongitude",
    "geodeticDatum",
    "identificationVerificationStatus",
    "identificationRemarks",
    "dynamicProperties",
]

# Official WoRMS (World Register of Marine Species) AphiaIDs for the 10 supported species
WORMS_TAXONOMY: dict[str, dict[str, str]] = {
    "coryphaena hippurus": {
        "scientificName": "Coryphaena hippurus",
        "scientificNameID": "urn:lsid:marinespecies.org:taxname:126846",
        "vernacularName": "Dourado-do-mar",
    },
    "istiophorus platypterus": {
        "scientificName": "Istiophorus platypterus",
        "scientificNameID": "urn:lsid:marinespecies.org:taxname:217284",
        "vernacularName": "Agulhão-vela (Peixe-vela)",
    },
    "kajikia albida": {
        "scientificName": "Kajikia albida",
        "scientificNameID": "urn:lsid:marinespecies.org:taxname:126952",
        "vernacularName": "Agulhão-branco (Marlim-branco)",
    },
    "katsuwonus pelamis": {
        "scientificName": "Katsuwonus pelamis",
        "scientificNameID": "urn:lsid:marinespecies.org:taxname:127018",
        "vernacularName": "Bonito-listrado",
    },
    "makaira nigricans": {
        "scientificName": "Makaira nigricans",
        "scientificNameID": "urn:lsid:marinespecies.org:taxname:126953",
        "vernacularName": "Agulhão-negro (Marlim-azul)",
    },
    "tetrapturus pfluegeri": {
        "scientificName": "Tetrapturus pfluegeri",
        "scientificNameID": "urn:lsid:marinespecies.org:taxname:126957",
        "vernacularName": "Agulhão-verde (Bico-longo)",
    },
    "thunnus alalunga": {
        "scientificName": "Thunnus alalunga",
        "scientificNameID": "urn:lsid:marinespecies.org:taxname:127026",
        "vernacularName": "Albacora-branca",
    },
    "thunnus albacares": {
        "scientificName": "Thunnus albacares",
        "scientificNameID": "urn:lsid:marinespecies.org:taxname:127027",
        "vernacularName": "Albacora-laje",
    },
    "thunnus obesus": {
        "scientificName": "Thunnus obesus",
        "scientificNameID": "urn:lsid:marinespecies.org:taxname:127028",
        "vernacularName": "Albacora-bandolim",
    },
    "xiphias gladius": {
        "scientificName": "Xiphias gladius",
        "scientificNameID": "urn:lsid:marinespecies.org:taxname:127094",
        "vernacularName": "Espadarte (Meca)",
    },
}

_COMMON_TO_SCIENTIFIC: dict[str, str] = {
    meta["vernacularName"].lower(): sci for sci, meta in WORMS_TAXONOMY.items()
}


def resolve_worms_taxon(raw_name: str | None) -> dict[str, str]:
    """Resolve a scientific or common name to canonical Darwin Core + WoRMS metadata."""
    cleaned = (raw_name or "").strip()
    if not cleaned:
        return {
            "scientificName": "Teleostei",
            "scientificNameID": "urn:lsid:marinespecies.org:taxname:293496",
            "vernacularName": "Peixe pelágico não identificado",
        }

    low = cleaned.lower()
    if low in WORMS_TAXONOMY:
        return dict(WORMS_TAXONOMY[low])

    # Handle display names like "Thunnus albacares (Albacora-laje)" or common names
    for sci_key, meta in WORMS_TAXONOMY.items():
        if sci_key in low or meta["vernacularName"].lower() in low:
            return dict(meta)

    if low in _COMMON_TO_SCIENTIFIC:
        return dict(WORMS_TAXONOMY[_COMMON_TO_SCIENTIFIC[low]])

    return {
        "scientificName": cleaned,
        "scientificNameID": "",
        "vernacularName": cleaned,
    }


def build_darwin_core_rows(
    records: Iterable[dict[str, Any]],
    *,
    default_event_date: str | None = None,
    decimal_latitude: float | None = None,
    decimal_longitude: float | None = None,
    dataset_name: str = "FishID Studio",
) -> list[dict[str, str]]:
    """Convert FishID classification or EM summary records into Darwin Core Occurrence rows."""
    event_fallback = default_event_date or datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    rows: list[dict[str, str]] = []

    for idx, rec in enumerate(records, start=1):
        species_raw = (
            rec.get("scientificName")
            or rec.get("scientific_name")
            or rec.get("species")
            or rec.get("classe_estimada")
            or ""
        )
        taxon = resolve_worms_taxon(str(species_raw))

        occ_id = str(rec.get("occurrenceID") or "").strip()
        if not occ_id:
            rec_id = rec.get("id") or rec.get("peixe_id") or rec.get("track_id") or idx
            occ_id = f"urn:fishid:{uuid.uuid5(uuid.NAMESPACE_URL, f'{dataset_name}:{event_fallback}:{rec_id}:{idx}')}"

        event_date = str(rec.get("eventDate") or rec.get("event_date") or event_fallback).strip()
        lat = rec.get("decimalLatitude", rec.get("latitude", decimal_latitude))
        lon = rec.get("decimalLongitude", rec.get("longitude", decimal_longitude))

        confidence = rec.get("confidence", rec.get("confianca"))
        remarks_parts = [f"Automated detection by {dataset_name}"]
        if confidence is not None and str(confidence).strip() != "":
            try:
                remarks_parts.append(f"confidence={float(confidence):.4f}")
            except (TypeError, ValueError):
                remarks_parts.append(f"confidence={confidence}")
        if rec.get("inicio_hms") and rec.get("fim_hms"):
            remarks_parts.append(f"videoWindow={rec['inicio_hms']}..{rec['fim_hms']}")

        dynamic: dict[str, Any] = {}
        for src_key, dst_key in (
            ("tamanho_cm", "curvedBodyLengthCm"),
            ("length_cm", "curvedBodyLengthCm"),
            ("min_cm", "curvedBodyLengthMinCm"),
            ("max_cm", "curvedBodyLengthMaxCm"),
            ("tamanho_px", "curvedBodyLengthPx"),
            ("qualidade_medicao", "measurementQuality"),
        ):
            val = rec.get(src_key)
            if val is not None and str(val).strip() != "":
                try:
                    dynamic[dst_key] = round(float(val), 2) if dst_key.endswith(("Cm", "Px")) else str(val)
                except (TypeError, ValueError):
                    dynamic[dst_key] = str(val)

        rows.append(
            {
                "occurrenceID": occ_id,
                "eventDate": event_date,
                "scientificName": taxon["scientificName"],
                "scientificNameID": taxon["scientificNameID"],
                "vernacularName": str(rec.get("vernacularName") or taxon["vernacularName"]),
                "kingdom": "Animalia",
                "basisOfRecord": "MachineObservation",
                "occurrenceStatus": "present",
                "organismQuantity": str(rec.get("organismQuantity", 1)),
                "organismQuantityType": "individuals",
                "decimalLatitude": "" if lat is None else f"{float(lat):.6f}",
                "decimalLongitude": "" if lon is None else f"{float(lon):.6f}",
                "geodeticDatum": "EPSG:4326" if (lat is not None and lon is not None) else "",
                "identificationVerificationStatus": str(
                    rec.get("identificationVerificationStatus") or "unverified machine prediction"
                ),
                "identificationRemarks": "; ".join(remarks_parts),
                "dynamicProperties": json.dumps(dynamic, ensure_ascii=False) if dynamic else "",
            }
        )

    return rows


def export_darwin_core_csv(
    records: Iterable[dict[str, Any]],
    *,
    default_event_date: str | None = None,
    decimal_latitude: float | None = None,
    decimal_longitude: float | None = None,
    dataset_name: str = "FishID Studio",
) -> str:
    """Serialize records into a UTF-8 Darwin Core / OBIS CSV string."""
    rows = build_darwin_core_rows(
        records,
        default_event_date=default_event_date,
        decimal_latitude=decimal_latitude,
        decimal_longitude=decimal_longitude,
        dataset_name=dataset_name,
    )
    buf = io.StringIO()
    writer = csv.DictWriter(buf, fieldnames=DARWIN_CORE_FIELDS, lineterminator="\n")
    writer.writeheader()
    writer.writerows(rows)
    return buf.getvalue()
