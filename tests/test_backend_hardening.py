"""CPU-only hardening tests for the backend security and reliability helpers.

Covers the helpers requested in the repository issue:
  * ``_read_and_validate_image``  (empty payload 400, oversized 413, unsupported 415, valid images)
  * ``_verify_file_sha256``       (match, mismatch with temp-file cleanup, empty checksum no-op)
  * ``/health/live`` and ``/health/ready`` (200 / 503 semantics)

Only the packages installed by ``.github/workflows/ci.yml`` are used: no TensorFlow,
no network calls, no remote model download.
"""

from __future__ import annotations

import hashlib
import io
import sys
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))

import main  # noqa: E402


def _image_bytes(fmt: str = "PNG", size: tuple[int, int] = (8, 8)) -> bytes:
    """Encode a solid-colour image in ``fmt`` and return the raw bytes."""
    buffer = io.BytesIO()
    Image.new("RGB", size, (10, 20, 30)).save(buffer, format=fmt)
    return buffer.getvalue()


# ---------------------------------------------------------------------------
# _read_and_validate_image
# ---------------------------------------------------------------------------


def test_read_and_validate_image_rejects_empty_payload():
    with pytest.raises(main.HTTPException) as excinfo:
        main._read_and_validate_image(b"")

    assert excinfo.value.status_code == 400
    assert "vazio" in excinfo.value.detail.lower()


def test_read_and_validate_image_rejects_payload_above_the_limit(monkeypatch):
    # The size guard rejects the payload before any decoding happens, so the
    # content does not need to be a decodable image.
    monkeypatch.setattr(main, "MAX_UPLOAD_MB", 1)
    payload = b"\x00" * (1024 * 1024 + 1)
    assert len(payload) > int(main.MAX_UPLOAD_MB * 1024 * 1024)

    with pytest.raises(main.HTTPException) as excinfo:
        main._read_and_validate_image(payload)

    assert excinfo.value.status_code == 413


def test_read_and_validate_image_rejects_unsupported_format():
    payload = _image_bytes("GIF")
    assert Image.open(io.BytesIO(payload)).format == "GIF"

    with pytest.raises(main.HTTPException) as excinfo:
        main._read_and_validate_image(payload)

    assert excinfo.value.status_code == 415
    assert "gif" in excinfo.value.detail.lower()


@pytest.mark.parametrize("fmt", ["PNG", "JPEG"])
def test_read_and_validate_image_accepts_supported_formats(fmt):
    image = main._read_and_validate_image(_image_bytes(fmt, size=(12, 6)))

    assert isinstance(image, Image.Image)
    assert image.mode == "RGB"
    assert image.size == (12, 6)


def test_read_and_validate_image_rejects_corrupted_bytes():
    with pytest.raises(main.HTTPException) as excinfo:
        main._read_and_validate_image(b"not-an-image-at-all")

    assert excinfo.value.status_code == 400


# ---------------------------------------------------------------------------
# _verify_file_sha256
# ---------------------------------------------------------------------------


def _write(path: Path, payload: bytes) -> Path:
    path.write_bytes(payload)
    return path


def test_verify_file_sha256_accepts_matching_checksum(tmp_path, monkeypatch):
    payload = b"keras-model-bytes"
    target = _write(tmp_path / "modelo.keras", payload)
    monkeypatch.setattr(main, "MODEL_SHA256", hashlib.sha256(payload).hexdigest())

    assert main._verify_file_sha256(target) is None
    assert target.exists()


def test_verify_file_sha256_reports_mismatch_and_removes_the_file(tmp_path, monkeypatch):
    target = _write(tmp_path / "modelo.keras", b"tampered-bytes")
    monkeypatch.setattr(main, "MODEL_SHA256", hashlib.sha256(b"expected-bytes").hexdigest())

    error = main._verify_file_sha256(target)

    assert isinstance(error, str)
    assert "divergente" in error.lower()
    assert not target.exists()


def test_verify_file_sha256_is_a_no_op_when_no_checksum_is_configured(tmp_path, monkeypatch):
    target = _write(tmp_path / "modelo.keras", b"any-bytes")
    monkeypatch.setattr(main, "MODEL_SHA256", "")

    assert main._verify_file_sha256(target) is None
    assert target.exists()


# ---------------------------------------------------------------------------
# health probes
# ---------------------------------------------------------------------------


@pytest.fixture()
def client() -> TestClient:
    # Instantiated without a context manager so the model-loading lifespan never runs.
    return TestClient(main.app)


def test_health_live_always_returns_200(client, monkeypatch):
    def _fail():  # pragma: no cover - must never be called by the liveness probe
        raise AssertionError("liveness probe must not touch the model")

    monkeypatch.setattr(main, "get_model_state", _fail)

    response = client.get("/health/live")

    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_health_ready_returns_200_in_local_demo_mode(client, monkeypatch):
    monkeypatch.setattr(main, "AZURE_STORAGE_ACCOUNT_URL", "")
    monkeypatch.setattr(main, "MODEL_GCS_URI", "")
    monkeypatch.setattr(main, "MODEL_URL", "")
    monkeypatch.setattr(main, "get_model_state", lambda: (None, None))

    response = client.get("/health/ready")

    assert response.status_code == 200
    assert response.json() == {"status": "ready", "mode": "demo"}


def test_health_ready_returns_200_with_a_loaded_model(client, monkeypatch):
    monkeypatch.setattr(main, "AZURE_STORAGE_ACCOUNT_URL", "https://example.blob.core.windows.net")
    monkeypatch.setattr(main, "get_model_state", lambda: (object(), None))

    response = client.get("/health/ready")

    assert response.status_code == 200
    assert response.json() == {"status": "ready", "mode": "real"}


def test_health_ready_returns_503_when_the_model_fails_to_load(client, monkeypatch):
    monkeypatch.setattr(main, "get_model_state", lambda: (None, "falha simulada de download"))

    response = client.get("/health/ready")

    assert response.status_code == 503
    assert "indispon" in response.json()["detail"].lower()


def test_health_ready_returns_503_while_a_remote_model_is_still_pending(client, monkeypatch):
    monkeypatch.setattr(main, "AZURE_STORAGE_ACCOUNT_URL", "https://example.blob.core.windows.net")
    monkeypatch.setattr(main, "get_model_state", lambda: (None, None))

    response = client.get("/health/ready")

    assert response.status_code == 503
    assert "remoto" in response.json()["detail"].lower()
