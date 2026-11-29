from __future__ import annotations

import io
import json
import sys
from pathlib import Path

import numpy as np
from fastapi.testclient import TestClient
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))

import main  # noqa: E402
from storage import validate_image_quality  # noqa: E402

client = TestClient(main.app)


def _make_textured_rgb(width: int = 320, height: int = 240, seed: int = 42) -> Image.Image:
    rng = np.random.default_rng(seed)
    arr = rng.integers(40, 220, size=(height, width, 3), dtype=np.uint8)
    return Image.fromarray(arr, mode="RGB")


def _to_jpeg_bytes(img: Image.Image, exif_bytes: bytes | None = None) -> bytes:
    buf = io.BytesIO()
    if exif_bytes is not None:
        img.save(buf, format="JPEG", quality=95, exif=exif_bytes)
    else:
        img.save(buf, format="JPEG", quality=95)
    return buf.getvalue()


def test_health_and_info_endpoints():
    health_resp = client.get("/health")
    assert health_resp.status_code == 200
    assert health_resp.json() == {"status": "ok"}

    info_resp = client.get("/info")
    assert info_resp.status_code == 200
    data = info_resp.json()
    assert data["mode"] in {"demo", "real"}
    assert len(data["species_catalog"]) == 10
    assert "storage_backend" in data


def test_predict_single_image_and_error_cases():
    img_bytes = _to_jpeg_bytes(_make_textured_rgb())
    resp = client.post(
        "/predict",
        files={"file": ("fish.jpg", img_bytes, "image/jpeg")},
        data={"hint_species": "Thunnus albacares"},
    )
    assert resp.status_code == 200
    body = resp.json()
    assert body["scientific_name"] == "Thunnus albacares"
    assert len(body["probabilities"]) == 10
    assert 0.0 <= body["confidence"] <= 1.0

    empty_resp = client.post(
        "/predict",
        files={"file": ("empty.jpg", b"", "image/jpeg")},
    )
    assert empty_resp.status_code == 400


def test_predict_batch_happy_path_and_limits(monkeypatch):
    img_a = _to_jpeg_bytes(_make_textured_rgb(seed=1))
    img_b = _to_jpeg_bytes(_make_textured_rgb(seed=2))
    resp = client.post(
        "/predict/batch",
        files=[
            ("files", ("a.jpg", img_a, "image/jpeg")),
            ("files", ("b.jpg", img_b, "image/jpeg")),
        ],
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["count"] == 2
    assert [item["filename"] for item in data["predictions"]] == ["a.jpg", "b.jpg"]
    assert all(len(item["probabilities"]) == 10 for item in data["predictions"])

    too_many = [("files", (f"f{i}.jpg", img_a, "image/jpeg")) for i in range(33)]
    too_many_resp = client.post("/predict/batch", files=too_many)
    assert too_many_resp.status_code == 400

    monkeypatch.setattr(main, "MAX_BATCH_FILE_MB", 0.001)
    oversize_resp = client.post(
        "/predict/batch",
        files=[("files", ("big.jpg", img_a, "image/jpeg"))],
    )
    assert oversize_resp.status_code == 413


def test_contribute_exif_transpose_privacy_stripping_and_dedup(monkeypatch, tmp_path):
    monkeypatch.setenv("STORAGE_BACKEND", "local")
    monkeypatch.setenv("LOCAL_STORAGE_DIR", str(tmp_path))
    monkeypatch.setenv("STORAGE_PREFIX", "fishid_test")

    img = _make_textured_rgb(width=320, height=240, seed=7)
    exif = Image.Exif()
    exif[0x0112] = 6  # Orientation: Rotate 90 CW (320x240 -> 240x320)
    exif[0x010F] = "SecretPhoneMaker"
    exif[0x0110] = "SecretPhoneModel"
    exif[0x8825] = {1: "N", 3: "W"}  # GPSInfo IFD

    raw_bytes = _to_jpeg_bytes(img, exif_bytes=exif.tobytes())

    first = client.post(
        "/contribute",
        files={"file": ("exif_fish.jpg", raw_bytes, "image/jpeg")},
        data={
            "predicted_scientific": "Coryphaena hippurus",
            "confidence": "0.91",
            "user_confirmed": "true",
        },
    )
    assert first.status_code == 200
    first_json = first.json()
    assert first_json["saved"] is True
    assert first_json["duplicate"] is False
    assert first_json["sha256"]

    saved_path = Path(first_json["location"])
    assert saved_path.is_file()
    with Image.open(saved_path) as saved_img:
        assert saved_img.size == (240, 320)
        assert dict(saved_img.getexif()) == {}

    second = client.post(
        "/contribute",
        files={"file": ("exif_fish_again.jpg", raw_bytes, "image/jpeg")},
        data={
            "predicted_scientific": "Coryphaena hippurus",
            "confidence": "0.91",
            "user_confirmed": "true",
        },
    )
    assert second.status_code == 200
    second_json = second.json()
    assert second_json["saved"] is False
    assert second_json["duplicate"] is True
    assert second_json["sample_id"] == first_json["sample_id"]
    assert second_json["sha256"] == first_json["sha256"]

    manifest_path = tmp_path / "fishid_test" / "manifest.jsonl"
    lines = [ln for ln in manifest_path.read_text(encoding="utf-8").splitlines() if ln.strip()]
    assert len(lines) == 1


def test_contributions_stats_empty_and_populated(monkeypatch, tmp_path):
    monkeypatch.setenv("STORAGE_BACKEND", "local")
    monkeypatch.setenv("LOCAL_STORAGE_DIR", str(tmp_path))
    monkeypatch.setenv("STORAGE_PREFIX", "fishid_stats")

    empty_resp = client.get("/contributions/stats")
    assert empty_resp.status_code == 200
    assert empty_resp.json() == {
        "total_samples": 0,
        "confirmed": 0,
        "needs_review": 0,
        "by_species": {},
    }

    manifest_path = tmp_path / "fishid_stats" / "manifest.jsonl"
    manifest_path.parent.mkdir(parents=True, exist_ok=True)
    entries = [
        {"sample_id": "1", "user_confirmed": True, "predicted_scientific": "Xiphias gladius"},
        {
            "sample_id": "2",
            "user_confirmed": False,
            "predicted_scientific": "Xiphias gladius",
            "user_suggested_species": "Thunnus obesus",
        },
        {"sample_id": "3", "user_confirmed": True, "predicted_scientific": "Xiphias gladius"},
    ]
    manifest_path.write_text("\n".join(json.dumps(e) for e in entries) + "\n", encoding="utf-8")

    pop_resp = client.get("/contributions/stats")
    assert pop_resp.status_code == 200
    assert pop_resp.json() == {
        "total_samples": 3,
        "confirmed": 2,
        "needs_review": 1,
        "by_species": {"Xiphias gladius": 2, "Thunnus obesus": 1},
    }


def test_validate_image_quality_cases():
    ok, reason, _ = validate_image_quality(_make_textured_rgb(320, 320))
    assert ok is True
    assert reason == "ok"

    low_res_ok, _, _ = validate_image_quality(_make_textured_rgb(120, 120))
    assert low_res_ok is False

    blurry = Image.fromarray(np.full((250, 250, 3), 120, dtype=np.uint8), mode="RGB")
    blur_ok, _, _ = validate_image_quality(blurry)
    assert blur_ok is False

    rng = np.random.default_rng(9)
    dark_arr = rng.integers(0, 12, size=(250, 250, 3), dtype=np.uint8)
    dark_ok, _, _ = validate_image_quality(Image.fromarray(dark_arr, mode="RGB"))
    assert dark_ok is False

    bright_arr = rng.integers(245, 256, size=(250, 250, 3), dtype=np.uint8)
    bright_ok, _, _ = validate_image_quality(Image.fromarray(bright_arr, mode="RGB"))
    assert bright_ok is False
