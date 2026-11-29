"""Unit tests for Grad-CAM explainability endpoint (#169) and Darwin Core API (#172)."""

from __future__ import annotations

import base64
import csv
import io
import sys
from pathlib import Path

from fastapi.testclient import TestClient
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[1]
BACKEND_DIR = REPO_ROOT / "backend"
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

import main as backend_main  # noqa: E402


def _make_sample_png() -> bytes:
    img = Image.new("RGB", (64, 64), color=(15, 90, 140))
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    return buf.getvalue()


def test_predict_gradcam_endpoint_returns_valid_png_heatmap(monkeypatch):
    monkeypatch.setattr(backend_main, "get_model_state", lambda: (None, None))
    client = TestClient(backend_main.app)
    resp = client.post(
        "/predict/gradcam",
        files={"file": ("fish.png", _make_sample_png(), "image/png")},
        data={"hint_species": "Thunnus albacares"},
    )
    assert resp.status_code == 200
    body = resp.json()
    assert body["scientific_name"] == "Thunnus albacares"
    assert body["gradcam_mime"] == "image/png"
    assert body["gradcam_method"] in {"convnext_gradcam", "demo_saliency"}
    raw_png = base64.b64decode(body["gradcam_base64"])
    decoded = Image.open(io.BytesIO(raw_png))
    assert decoded.size == (64, 64)


def test_export_darwin_core_api_returns_obis_csv():
    client = TestClient(backend_main.app)
    resp = client.post(
        "/export/darwin-core",
        json={
            "records": [
                {"scientific_name": "Katsuwonus pelamis", "length_cm": 58.2, "confidence": 0.91}
            ],
            "event_date": "2026-11-29T12:00:00Z",
            "decimal_latitude": -26.9,
            "decimal_longitude": -48.6,
        },
    )
    assert resp.status_code == 200
    assert "text/csv" in resp.headers["content-type"]
    rows = list(csv.DictReader(io.StringIO(resp.text)))
    assert len(rows) == 1
    assert rows[0]["scientificName"] == "Katsuwonus pelamis"
    assert rows[0]["scientificNameID"] == "urn:lsid:marinespecies.org:taxname:127018"
