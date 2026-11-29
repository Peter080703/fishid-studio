"""Unit tests for monitoramento_em._gpu_temp_c graceful fallback behavior."""

import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import monitoramento_em  # noqa: E402
from monitoramento_em import _gpu_temp_c  # noqa: E402


def test_gpu_temp_c_formats_nvidia_smi_output(monkeypatch):
    monkeypatch.setattr(
        monitoramento_em.subprocess,
        "check_output",
        lambda *args, **kwargs: "62, 85\n",
    )
    assert _gpu_temp_c() == "62C (uso GPU: 85%)"


def test_gpu_temp_c_returns_nd_when_nvidia_smi_missing(monkeypatch):
    def _raise_missing(*args, **kwargs):
        raise FileNotFoundError("nvidia-smi not found")

    monkeypatch.setattr(monitoramento_em.subprocess, "check_output", _raise_missing)
    assert _gpu_temp_c() == "N/D"


def test_gpu_temp_c_returns_nd_on_timeout(monkeypatch):
    def _raise_timeout(*args, **kwargs):
        raise subprocess.TimeoutExpired(cmd="nvidia-smi", timeout=5)

    monkeypatch.setattr(monitoramento_em.subprocess, "check_output", _raise_timeout)
    assert _gpu_temp_c() == "N/D"
