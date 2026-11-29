import json
import logging
import os
import re
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "backend"))

import pytest
from fastapi.testclient import TestClient

from main import access_logger, app, resolve_request_id

UUID_PATTERN = re.compile(
    r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$"
)


class ListHandler(logging.Handler):
    def __init__(self):
        super().__init__()
        self.messages = []

    def emit(self, record):
        self.messages.append(record.getMessage())


@pytest.fixture
def client():
    return TestClient(app)


@pytest.fixture
def log_lines():
    handler = ListHandler()
    access_logger.addHandler(handler)
    yield handler.messages
    access_logger.removeHandler(handler)


def test_resolve_request_id_reuses_safe_value():
    assert resolve_request_id("abc-123") == "abc-123"


def test_resolve_request_id_generates_uuid_when_missing():
    assert UUID_PATTERN.match(resolve_request_id(None))


@pytest.mark.parametrize("bad", ["bad id with spaces", "x" * 65, "a\nb", ""])
def test_resolve_request_id_replaces_unsafe_value(bad):
    result = resolve_request_id(bad)
    assert result != bad
    assert UUID_PATTERN.match(result)


def test_response_reuses_incoming_request_id(client):
    response = client.get("/health", headers={"X-Request-ID": "abc-123"})
    assert response.headers["X-Request-ID"] == "abc-123"


def test_response_generates_request_id(client):
    response = client.get("/health")
    assert UUID_PATTERN.match(response.headers["X-Request-ID"])


def test_unknown_route_still_gets_request_id(client):
    response = client.get("/does-not-exist")
    assert response.status_code == 404
    assert "X-Request-ID" in response.headers


def test_log_line_is_json_with_expected_fields(client, log_lines):
    client.get("/health", headers={"X-Request-ID": "log-me-1"})
    entry = json.loads(log_lines[-1])
    assert set(entry) == {"request_id", "method", "path", "status_code", "duration_ms"}
    assert entry["request_id"] == "log-me-1"
    assert entry["method"] == "GET"
    assert entry["path"] == "/health"
    assert entry["status_code"] == 200
    assert entry["duration_ms"] >= 0


def test_log_does_not_contain_query_string(client, log_lines):
    client.get("/health?token=secret123")
    assert "secret123" not in log_lines[-1]
    assert json.loads(log_lines[-1])["path"] == "/health"
