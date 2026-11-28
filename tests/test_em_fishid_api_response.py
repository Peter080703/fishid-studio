import json
import socket
import sys
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import monitoramento_em  # noqa: E402
from monitoramento_em import _classify_crop_via_fishid_api  # noqa: E402


class _PredictHandler(BaseHTTPRequestHandler):
    payload: dict = {}
    status = 200

    def do_POST(self):  # noqa: N802
        self.rfile.read(int(self.headers.get("Content-Length", 0)))
        body = json.dumps(self.payload).encode("utf-8")
        self.send_response(self.status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


@pytest.fixture(autouse=True)
def reset_warning():
    monitoramento_em._fishid_api_warned = False
    yield
    monitoramento_em._fishid_api_warned = False


@pytest.fixture
def crop(tmp_path):
    path = tmp_path / "crop.jpg"
    path.write_bytes(b"\xff\xd8\xff\xd9")
    return path


@pytest.fixture
def api():
    server = HTTPServer(("127.0.0.1", 0), _PredictHandler)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    yield f"http://127.0.0.1:{server.server_port}"
    server.shutdown()
    server.server_close()


def _closed_port() -> int:
    probe = socket.socket()
    probe.bind(("127.0.0.1", 0))
    port = probe.getsockname()[1]
    probe.close()
    return port


def test_predict_response_root_fields_are_used(api, crop, monkeypatch):
    monkeypatch.setattr(
        _PredictHandler,
        "payload",
        {
            "mode": "model",
            "display_name": "Dourado-do-mar (Coryphaena hippurus)",
            "top_species": "Dourado-do-mar",
            "scientific_name": "Coryphaena hippurus",
            "confidence": 0.876543,
        },
    )

    assert _classify_crop_via_fishid_api(api, crop) == (
        "Dourado-do-mar (Coryphaena hippurus)",
        0.8765,
    )


def test_common_name_is_used_when_display_name_is_absent(api, crop, monkeypatch):
    monkeypatch.setattr(
        _PredictHandler, "payload", {"top_species": "Atum", "confidence": 0.5}
    )

    assert _classify_crop_via_fishid_api(api, crop) == ("Atum", 0.5)


def test_missing_confidence_falls_back_to_zero(api, crop, monkeypatch):
    monkeypatch.setattr(
        _PredictHandler, "payload", {"display_name": "Tubarao (Galeocerdo cuvier)"}
    )

    assert _classify_crop_via_fishid_api(api, crop) == (
        "Tubarao (Galeocerdo cuvier)",
        0.0,
    )


def test_offline_api_warns_only_once(crop, capsys):
    offline = f"http://127.0.0.1:{_closed_port()}"

    assert _classify_crop_via_fishid_api(offline, crop, timeout=1.0) is None
    assert _classify_crop_via_fishid_api(offline, crop, timeout=1.0) is None

    warnings = [
        line
        for line in capsys.readouterr().out.splitlines()
        if line.startswith("[WARN]")
    ]
    assert len(warnings) == 1
