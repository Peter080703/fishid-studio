from __future__ import annotations

import base64
import hashlib
import io
import json
import logging
import os
import re
import uuid
import threading
import time
from pathlib import Path
from typing import Any, Literal

import cv2
import numpy as np
from fastapi import FastAPI, File, Form, HTTPException, UploadFile, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import Response
from PIL import Image, ImageOps
from pydantic import BaseModel

from darwin_core import export_darwin_core_csv
from storage import get_storage_config, save_contribution, validate_image_quality

# =============================================================================
# Configurações editáveis do Backend (API Keras - FishID Studio)
# =============================================================================
MODEL_PATH: str = os.getenv("MODEL_PATH", "models/modelo.keras").strip()
MODEL_GCS_URI: str = os.getenv("MODEL_GCS_URI", "").strip()
MODEL_URL: str = os.getenv("MODEL_URL", "").strip()
AZURE_STORAGE_ACCOUNT_URL: str = os.getenv("AZURE_STORAGE_ACCOUNT_URL", "").strip()
AZURE_STORAGE_CONTAINER_NAME: str = os.getenv("AZURE_STORAGE_CONTAINER_NAME", "models").strip()
AZURE_STORAGE_BLOB_NAME: str = os.getenv("AZURE_STORAGE_BLOB_NAME", "modelo.keras").strip()
AZURE_CLIENT_ID: str = os.getenv("AZURE_CLIENT_ID", "").strip()
MODEL_SHA256: str = os.getenv("MODEL_SHA256", "").strip().lower()
MAX_UPLOAD_MB: float = float(os.getenv("FISHID_MAX_UPLOAD_MB", "10"))
MAX_BATCH_FILES: int = 32
MAX_BATCH_FILE_MB: float = 15.0
ALLOWED_IMAGE_FORMATS: set[str] = {"JPEG", "PNG", "WEBP", "BMP", "TIFF"}
NORMALIZE_DIV_255: bool = os.getenv("NORMALIZE_DIV_255", "true").lower() == "true"
PRESERVE_ASPECT_RATIO: bool = os.getenv("PRESERVE_ASPECT_RATIO", "true").lower() == "true"
DEFAULT_INPUT_SIZE: tuple[int, int] = (320, 320)

# Catálogo oficial das 10 espécies em ordem alfabética (mesma ordem do class_indices.json)
SPECIES_CATALOG: list[dict[str, str]] = [
    {"scientific": "Coryphaena hippurus", "common_pt": "Dourado-do-mar", "group": "Pelágico"},
    {"scientific": "Istiophorus platypterus", "common_pt": "Agulhão-vela (Peixe-vela)", "group": "Peixe de bico"},
    {"scientific": "Kajikia albida", "common_pt": "Agulhão-branco (Marlim-branco)", "group": "Peixe de bico"},
    {"scientific": "Katsuwonus pelamis", "common_pt": "Bonito-listrado", "group": "Atum"},
    {"scientific": "Makaira nigricans", "common_pt": "Agulhão-negro (Marlim-azul)", "group": "Peixe de bico"},
    {"scientific": "Tetrapturus pfluegeri", "common_pt": "Agulhão-verde (Bico-longo)", "group": "Peixe de bico"},
    {"scientific": "Thunnus alalunga", "common_pt": "Albacora-branca", "group": "Atum"},
    {"scientific": "Thunnus albacares", "common_pt": "Albacora-laje", "group": "Atum"},
    {"scientific": "Thunnus obesus", "common_pt": "Albacora-bandolim", "group": "Atum"},
    {"scientific": "Xiphias gladius", "common_pt": "Espadarte (Meca)", "group": "Peixe de bico"},
]

CLASS_NAMES: list[str] = [item["scientific"] for item in SPECIES_CATALOG]
SCIENTIFIC_TO_PT: dict[str, str] = {item["scientific"]: item["common_pt"] for item in SPECIES_CATALOG}

app = FastAPI(
    title="FishID Studio API",
    description="Backend FastAPI + Keras para classificação de 10 espécies de grandes peixes migratórios e coleta de dados.",
    version="2.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
    expose_headers=["X-Request-ID"],
)

access_logger = logging.getLogger("fishid.access")
access_logger.setLevel(logging.INFO)
if not access_logger.handlers:
    _access_handler = logging.StreamHandler()
    _access_handler.setFormatter(logging.Formatter("%(message)s"))
    access_logger.addHandler(_access_handler)
    access_logger.propagate = False

REQUEST_ID_HEADER = "X-Request-ID"
_REQUEST_ID_PATTERN = re.compile(r"[A-Za-z0-9._-]{1,64}")


def resolve_request_id(incoming: str | None) -> str:
    """Reuse a safe incoming request id, otherwise generate a new UUID."""
    if incoming and _REQUEST_ID_PATTERN.fullmatch(incoming):
        return incoming
    return str(uuid.uuid4())


@app.middleware("http")
async def request_id_middleware(request: Request, call_next):
    request_id = resolve_request_id(request.headers.get(REQUEST_ID_HEADER))
    started = time.perf_counter()
    status_code = 500
    try:
        response = await call_next(request)
        status_code = response.status_code
        response.headers[REQUEST_ID_HEADER] = request_id
        return response
    finally:
        access_logger.info(
            json.dumps(
                {
                    "request_id": request_id,
                    "method": request.method,
                    "path": request.url.path,
                    "status_code": status_code,
                    "duration_ms": round((time.perf_counter() - started) * 1000, 2),
                }
            )
        )



_MODEL_CACHE: dict[str, Any] | None = None
_MODEL_LOAD_ERROR: str | None = None
_MODEL_CHECKED_MTIME: float | None = None
_MODEL_LOCK = threading.Lock()


def _parse_input_size(input_shape: Any) -> tuple[int, int]:
    if isinstance(input_shape, list) and input_shape:
        input_shape = input_shape[0]
    if isinstance(input_shape, (tuple, list)) and len(input_shape) >= 3:
        h, w = input_shape[1], input_shape[2]
        if isinstance(h, int) and isinstance(w, int) and h > 0 and w > 0:
            return (h, w)
    return DEFAULT_INPUT_SIZE


def _parse_num_classes(output_shape: Any) -> int | None:
    if isinstance(output_shape, list) and output_shape:
        output_shape = output_shape[0]
    if isinstance(output_shape, (tuple, list)) and len(output_shape) >= 2:
        last = output_shape[-1]
        if isinstance(last, int) and last > 0:
            return last
    return None


def _display_name(scientific: str) -> str:
    common = SCIENTIFIC_TO_PT.get(scientific)
    return f"{common} ({scientific})" if common else scientific


def _parse_gcs_uri(uri: str) -> tuple[str, str]:
    raw = uri.strip()
    if not raw.startswith("gs://"):
        raise ValueError(f"MODEL_GCS_URI inválida (esperado gs://bucket/objeto): {uri}")
    rest = raw[5:]
    bucket_name, sep, blob_name = rest.partition("/")
    if not bucket_name or not sep or not blob_name:
        raise ValueError(f"MODEL_GCS_URI incompleta (esperado gs://bucket/objeto): {uri}")
    return bucket_name, blob_name


def _ensure_model_from_gcs(path: Path) -> str | None:
    """Baixa o modelo Keras do Google Cloud Storage se não existir localmente."""
    if path.is_file() or not MODEL_GCS_URI:
        return None
    try:
        from google.cloud import storage as gcs

        bucket_name, blob_name = _parse_gcs_uri(MODEL_GCS_URI)
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp_path = path.with_suffix(path.suffix + ".download")
        project_id = os.getenv("GCS_PROJECT_ID", "").strip() or None
        client = gcs.Client(project=project_id)
        client.bucket(bucket_name).blob(blob_name).download_to_filename(str(tmp_path))
        tmp_path.replace(path)
        return None
    except Exception as exc:
        return f"Falha ao baixar modelo de {MODEL_GCS_URI}: {exc}"


def _verify_file_sha256(path: Path) -> str | None:
    """Valida checksum SHA-256 opcional do modelo baixado."""
    if not MODEL_SHA256:
        return None
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            digest.update(chunk)
    actual = digest.hexdigest().lower()
    if actual != MODEL_SHA256:
        path.unlink(missing_ok=True)
        return f"Checksum SHA-256 divergente para {path.name} (esperado {MODEL_SHA256[:12]}..., obtido {actual[:12]}...)."
    return None


def _ensure_model_from_azure_blob(path: Path) -> str | None:
    """Baixa o modelo Keras do Azure Blob Storage usando Managed Identity (Entra ID, sem SAS)."""
    if path.is_file() or not AZURE_STORAGE_ACCOUNT_URL:
        return None
    try:
        from azure.identity import DefaultAzureCredential, ManagedIdentityCredential
        from azure.storage.blob import BlobServiceClient

        credential = (
            ManagedIdentityCredential(client_id=AZURE_CLIENT_ID)
            if AZURE_CLIENT_ID
            else DefaultAzureCredential()
        )
        client = BlobServiceClient(account_url=AZURE_STORAGE_ACCOUNT_URL, credential=credential)
        blob_client = client.get_blob_client(
            container=AZURE_STORAGE_CONTAINER_NAME,
            blob=AZURE_STORAGE_BLOB_NAME,
        )
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp_path = path.with_suffix(path.suffix + ".download")
        with tmp_path.open("wb") as fh:
            stream = blob_client.download_blob(timeout=180)
            stream.readinto(fh)
        checksum_err = _verify_file_sha256(tmp_path)
        if checksum_err:
            return checksum_err
        tmp_path.replace(path)
        return None
    except Exception as exc:
        return f"Falha ao baixar modelo do Azure Blob Storage: {exc}"


def _ensure_model_from_url(path: Path) -> str | None:
    """Baixa o modelo Keras via URL HTTPS (ex.: GitHub Release) se não existir localmente."""
    if path.is_file() or not MODEL_URL:
        return None
    try:
        import urllib.request

        if not MODEL_URL.startswith(("https://", "http://")):
            raise ValueError("MODEL_URL deve começar com https:// ou http://")
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp_path = path.with_suffix(path.suffix + ".download")
        with urllib.request.urlopen(MODEL_URL, timeout=180) as resp, tmp_path.open("wb") as out:
            while True:
                chunk = resp.read(1024 * 1024)
                if not chunk:
                    break
                out.write(chunk)
        checksum_err = _verify_file_sha256(tmp_path)
        if checksum_err:
            return checksum_err
        tmp_path.replace(path)
        return None
    except Exception as exc:
        return f"Falha ao baixar modelo via MODEL_URL: {exc}"


def get_model_state() -> tuple[dict[str, Any] | None, str | None]:
    global _MODEL_CACHE, _MODEL_LOAD_ERROR, _MODEL_CHECKED_MTIME

    with _MODEL_LOCK:
        path = Path(MODEL_PATH)
        if not path.is_file():
            download_error = (
                _ensure_model_from_azure_blob(path)
                or _ensure_model_from_gcs(path)
                or _ensure_model_from_url(path)
            )
            if download_error:
                _MODEL_CACHE = None
                _MODEL_LOAD_ERROR = download_error
                _MODEL_CHECKED_MTIME = None
                return None, _MODEL_LOAD_ERROR

        if not path.is_file():
            _MODEL_CACHE = None
            _MODEL_LOAD_ERROR = None
            _MODEL_CHECKED_MTIME = None
            return None, None

        mtime = path.stat().st_mtime
        if _MODEL_CACHE is not None and _MODEL_CHECKED_MTIME == mtime:
            return _MODEL_CACHE, None

        try:
            import keras

            model = keras.models.load_model(str(path), compile=False)
            input_shape = model.input_shape
            output_shape = model.output_shape
            trainable_params = int(sum(np.prod(w.shape) for w in model.trainable_weights))
            non_trainable_params = int(sum(np.prod(w.shape) for w in model.non_trainable_weights))

            _MODEL_CACHE = {
                "model": model,
                "model_name": getattr(model, "name", path.stem),
                "input_shape": list(input_shape) if isinstance(input_shape, tuple) else input_shape,
                "input_size": _parse_input_size(input_shape),
                "output_shape": list(output_shape) if isinstance(output_shape, tuple) else output_shape,
                "num_classes": _parse_num_classes(output_shape),
                "total_params": int(model.count_params()),
                "trainable_params": trainable_params,
                "non_trainable_params": non_trainable_params,
            }
            _MODEL_LOAD_ERROR = None
            _MODEL_CHECKED_MTIME = mtime
            return _MODEL_CACHE, None
        except Exception as exc:
            _MODEL_CACHE = None
            _MODEL_LOAD_ERROR = str(exc)
            _MODEL_CHECKED_MTIME = mtime
            return None, _MODEL_LOAD_ERROR


def get_effective_class_names(model_bundle: dict[str, Any] | None) -> list[str]:
    names = list(CLASS_NAMES)
    if model_bundle and model_bundle.get("num_classes"):
        n_out = int(model_bundle["num_classes"])
        if len(names) > n_out:
            return names[:n_out]
        if len(names) < n_out:
            names.extend([f"Espécie {idx + 1}" for idx in range(len(names), n_out)])
    return names


def _softmax(x: np.ndarray) -> np.ndarray:
    shifted = x - np.max(x)
    exp_vals = np.exp(shifted)
    total = np.sum(exp_vals)
    if total <= 0:
        return np.full_like(x, 1.0 / max(len(x), 1), dtype=np.float64)
    return exp_vals / total


def predict_rgb_array(
    image_rgb: np.ndarray,
    model_bundle: dict[str, Any] | None,
    hint_species: str | None = None,
) -> dict[str, Any]:
    class_names = get_effective_class_names(model_bundle)

    if model_bundle is None:
        thumb = cv2.resize(image_rgb, (16, 16), interpolation=cv2.INTER_AREA)
        digest = hashlib.sha256(thumb.tobytes()).digest()
        seed = int.from_bytes(digest[:4], "big")
        rng = np.random.default_rng(seed)

        logits = rng.normal(loc=0.0, scale=0.72, size=len(class_names))
        if hint_species and hint_species in class_names:
            winner_idx = class_names.index(hint_species)
        else:
            winner_idx = int(seed % len(class_names))
        logits[winner_idx] += float(rng.uniform(2.6, 4.0))
        probs = _softmax(logits)
        latency_ms = float(rng.uniform(18.5, 39.0))

        ordered = sorted(
            [
                {
                    "scientific": sci,
                    "common_pt": SCIENTIFIC_TO_PT.get(sci, sci),
                    "species": _display_name(sci),
                    "probability": float(prob),
                }
                for sci, prob in zip(class_names, probs)
            ],
            key=lambda item: item["probability"],
            reverse=True,
        )
        top = ordered[0]
        return {
            "mode": "demo",
            "top_species": top["common_pt"],
            "scientific_name": top["scientific"],
            "display_name": top["species"],
            "confidence": top["probability"],
            "latency_ms": round(latency_ms, 1),
            "probabilities": ordered,
        }

    model = model_bundle["model"]
    target_h, target_w = model_bundle["input_size"]

    if PRESERVE_ASPECT_RATIO:
        h, w = image_rgb.shape[:2]
        scale = min(target_w / max(w, 1), target_h / max(h, 1))
        new_w = max(1, int(round(w * scale)))
        new_h = max(1, int(round(h * scale)))
        interp = cv2.INTER_AREA if scale < 1.0 else cv2.INTER_LINEAR
        scaled = cv2.resize(image_rgb, (new_w, new_h), interpolation=interp)
        pad_top = (target_h - new_h) // 2
        pad_bot = target_h - new_h - pad_top
        pad_left = (target_w - new_w) // 2
        pad_right = target_w - new_w - pad_left
        resized = cv2.copyMakeBorder(
            scaled, pad_top, pad_bot, pad_left, pad_right, cv2.BORDER_CONSTANT, value=(0, 0, 0)
        )
    else:
        resized = cv2.resize(image_rgb, (target_w, target_h), interpolation=cv2.INTER_LINEAR)

    batch = resized.astype(np.float32)
    if NORMALIZE_DIV_255:
        batch = batch / 255.0
    batch = np.expand_dims(batch, axis=0)

    t0 = time.perf_counter()
    raw_output = model(batch, training=False)
    latency_ms = (time.perf_counter() - t0) * 1000.0

    preds = np.asarray(raw_output, dtype=np.float64).reshape(-1)
    if np.any(preds < 0.0) or not np.isclose(np.sum(preds), 1.0, atol=1e-2):
        probs = _softmax(preds)
    else:
        total = float(np.sum(preds))
        probs = preds / total if total > 0 else np.full_like(preds, 1.0 / len(preds))

    n = min(len(probs), len(class_names))
    ordered = sorted(
        [
            {
                "scientific": sci,
                "common_pt": SCIENTIFIC_TO_PT.get(sci, sci),
                "species": _display_name(sci),
                "probability": float(prob),
            }
            for sci, prob in zip(class_names[:n], probs[:n])
        ],
        key=lambda item: item["probability"],
        reverse=True,
    )
    top = ordered[0]
    return {
        "mode": "real",
        "top_species": top["common_pt"],
        "scientific_name": top["scientific"],
        "display_name": top["species"],
        "confidence": top["probability"],
        "latency_ms": round(latency_ms, 1),
        "probabilities": ordered,
    }


class HealthResponse(BaseModel):
    status: Literal["ok"]


class CatalogSpecies(BaseModel):
    scientific: str
    common_pt: str
    group: str


class ModelInfoResponse(BaseModel):
    mode: Literal["demo", "real"]
    status: str
    load_error: str | None
    model_path: str
    input_size: list[int]
    total_params: int | None
    trainable_params: int | None
    normalize_div_255: bool
    preserve_aspect_ratio: bool
    species_catalog: list[CatalogSpecies]
    class_names: list[str]
    storage_backend: str
    storage_bucket: str


class SpeciesProbability(BaseModel):
    scientific: str
    common_pt: str
    species: str
    probability: float


class PredictionResponse(BaseModel):
    mode: Literal["demo", "real"]
    top_species: str
    scientific_name: str
    display_name: str
    confidence: float
    latency_ms: float
    probabilities: list[SpeciesProbability]


class BatchPredictionItem(PredictionResponse):
    filename: str


class BatchPredictionResponse(BaseModel):
    count: int
    predictions: list[BatchPredictionItem]


class ContributionResponse(BaseModel):
    saved: bool
    duplicate: bool = False
    backend: str
    sample_id: str
    location: str
    sha256: str | None = None


class ContributionStatsResponse(BaseModel):
    total_samples: int
    confirmed: int
    needs_review: int
    by_species: dict[str, int]


def _read_and_validate_image(raw_bytes: bytes, max_mb: float | None = None) -> Image.Image:
    if not raw_bytes:
        raise HTTPException(status_code=400, detail="Arquivo de imagem vazio.")
    limit_mb = MAX_UPLOAD_MB if max_mb is None else max_mb
    max_bytes = int(limit_mb * 1024 * 1024)
    if len(raw_bytes) > max_bytes:
        raise HTTPException(
            status_code=413,
            detail=f"Imagem excede o limite permitido de {limit_mb:.0f} MB.",
        )
    try:
        img = Image.open(io.BytesIO(raw_bytes))
        fmt = (img.format or "").upper()
        if fmt and fmt not in ALLOWED_IMAGE_FORMATS:
            raise HTTPException(
                status_code=415,
                detail=f"Formato de imagem não suportado ({fmt}). Use JPEG, PNG, WEBP, BMP ou TIFF.",
            )
        img = ImageOps.exif_transpose(img)
        return img.convert("RGB")
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=400, detail=f"Imagem inválida: {exc}") from exc


# Document the success bodies independently of response serialization.
@app.get(
    "/health",
    tags=["System"],
    summary="Check API health",
    description="Checks whether the API is responding.",
    response_model=None,
    responses={200: {"model": HealthResponse}},
)
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.get(
    "/health/live",
    tags=["System"],
    summary="Liveness probe",
    description="Lightweight process liveness probe (never runs inference or external calls).",
    response_model=None,
    responses={200: {"model": HealthResponse}},
)
def health_live() -> dict[str, str]:
    return {"status": "ok"}


@app.get(
    "/health/ready",
    tags=["System"],
    summary="Readiness probe",
    description="Returns 200 when the model is ready (or in local demo mode without remote model configured); returns 503 if remote model loading fails.",
    response_model=None,
)
def health_ready() -> dict[str, Any]:
    expects_remote = bool(AZURE_STORAGE_ACCOUNT_URL or MODEL_GCS_URI or MODEL_URL)
    bundle, err = get_model_state()
    if err:
        raise HTTPException(status_code=503, detail=f"Modelo indisponível: {err}")
    if expects_remote and bundle is None:
        raise HTTPException(status_code=503, detail="Modelo remoto ainda não carregado.")
    return {"status": "ready", "mode": "real" if bundle is not None else "demo"}


@app.get("/species")
def list_species(group: str | None = None, q: str | None = None) -> dict[str, Any]:
    group_filter = group.casefold() if group is not None else None
    query = (q or "").casefold()
    species = []
    for item in SPECIES_CATALOG:
        if group_filter is not None and item["group"].casefold() != group_filter:
            continue
        if query not in item["scientific"].casefold() and query not in item["common_pt"].casefold():
            continue
        species.append({**item, "display_name": _display_name(item["scientific"])})
    return {"count": len(species), "species": species}


@app.get(
    "/info",
    tags=["Model"],
    summary="Get model and catalog information",
    description="Returns the current inference mode, model configuration, species catalog, and storage settings.",
    response_model=None,
    responses={200: {"model": ModelInfoResponse}},
)
def model_info() -> dict[str, Any]:
    bundle, err = get_model_state()
    storage_cfg = get_storage_config()
    if bundle is None:
        return {
            "mode": "demo",
            "status": "Modo Demonstração (Simulado)" if not err else "Erro ao carregar (.keras)",
            "load_error": err,
            "model_path": MODEL_PATH,
            "input_size": list(DEFAULT_INPUT_SIZE),
            "total_params": None,
            "trainable_params": None,
            "normalize_div_255": NORMALIZE_DIV_255,
            "preserve_aspect_ratio": PRESERVE_ASPECT_RATIO,
            "species_catalog": SPECIES_CATALOG,
            "class_names": [_display_name(c) for c in CLASS_NAMES],
            "storage_backend": storage_cfg["backend"],
            "storage_bucket": storage_cfg["bucket"] or storage_cfg["local_dir"],
        }

    return {
        "mode": "real",
        "status": f"Modelo ativo ({bundle['model_name']})",
        "load_error": None,
        "model_path": MODEL_PATH,
        "input_size": list(bundle["input_size"]),
        "total_params": bundle["total_params"],
        "trainable_params": bundle["trainable_params"],
        "normalize_div_255": NORMALIZE_DIV_255,
        "preserve_aspect_ratio": PRESERVE_ASPECT_RATIO,
        "species_catalog": SPECIES_CATALOG,
        "class_names": [_display_name(c) for c in get_effective_class_names(bundle)],
        "storage_backend": storage_cfg["backend"],
        "storage_bucket": storage_cfg["bucket"] or storage_cfg["local_dir"],
    }


@app.post(
    "/predict",
    tags=["Inference"],
    summary="Classify a fish image",
    description="Accepts an image upload and returns the top species and ranked probabilities. Without a loaded model, the API returns a demonstration result.",
    response_model=None,
    responses={200: {"model": PredictionResponse}},
)
async def predict_endpoint(
    file: UploadFile = File(...),
    hint_species: str | None = Form(default=None),
) -> dict[str, Any]:
    raw_bytes = await file.read()
    pil_img = _read_and_validate_image(raw_bytes)

    bundle, _ = get_model_state()
    return predict_rgb_array(np.asarray(pil_img), bundle, hint_species=hint_species)


def _encode_rgb_png_base64(rgb_img: np.ndarray) -> str:
    pil_out = Image.fromarray(np.clip(rgb_img, 0, 255).astype(np.uint8))
    buf = io.BytesIO()
    pil_out.save(buf, format="PNG")
    return base64.b64encode(buf.getvalue()).decode("ascii")


def compute_gradcam_overlay(
    rgb_array: np.ndarray,
    bundle: dict[str, Any] | None,
    target_class_idx: int | None = None,
) -> tuple[str, str]:
    """Compute a Grad-CAM heatmap overlay (or deterministic saliency fallback in demo mode)."""
    h_orig, w_orig = rgb_array.shape[:2]
    heatmap: np.ndarray | None = None
    method = "demo_saliency"

    if bundle is not None and bundle.get("model") is not None:
        try:
            import tensorflow as tf  # type: ignore

            model = bundle["model"]
            input_size = bundle.get("input_size", DEFAULT_INPUT_SIZE)
            last_conv = None
            for layer in reversed(model.layers):
                out_shape = getattr(layer, "output_shape", None)
                if out_shape is None:
                    try:
                        out_shape = tuple(layer.output.shape)
                    except Exception:
                        out_shape = None
                if isinstance(out_shape, (tuple, list)) and len(out_shape) == 4:
                    last_conv = layer
                    break

            if last_conv is not None:
                resized = cv2.resize(rgb_array, (input_size[1], input_size[0]), interpolation=cv2.INTER_AREA)
                x = resized.astype(np.float32)
                if NORMALIZE_DIV_255:
                    x = x / 255.0
                x_tensor = tf.convert_to_tensor(np.expand_dims(x, axis=0), dtype=tf.float32)

                grad_model = tf.keras.models.Model(
                    inputs=model.inputs,
                    outputs=[last_conv.output, model.output],
                )
                with tf.GradientTape() as tape:
                    conv_out, preds = grad_model(x_tensor, training=False)
                    if isinstance(preds, (list, tuple)):
                        preds = preds[0]
                    cls_idx = int(target_class_idx) if target_class_idx is not None else int(tf.argmax(preds[0]))
                    class_score = preds[:, cls_idx]

                grads = tape.gradient(class_score, conv_out)
                if grads is not None:
                    pooled_grads = tf.reduce_mean(grads, axis=(0, 1, 2))
                    cam = tf.reduce_sum(conv_out[0] * pooled_grads, axis=-1).numpy()
                    cam = np.maximum(cam, 0)
                    max_val = float(cam.max())
                    if max_val > 1e-8:
                        heatmap = cam / max_val
                        method = "convnext_gradcam"
        except Exception:
            heatmap = None

    if heatmap is None:
        gray = cv2.cvtColor(rgb_array, cv2.COLOR_RGB2GRAY).astype(np.float32)
        gx = cv2.Sobel(gray, cv2.CV_32F, 1, 0, ksize=3)
        gy = cv2.Sobel(gray, cv2.CV_32F, 0, 1, ksize=3)
        mag = cv2.GaussianBlur(np.hypot(gx, gy), (21, 21), 0)
        max_mag = float(mag.max())
        heatmap = (mag / max_mag) if max_mag > 1e-8 else np.zeros((h_orig, w_orig), dtype=np.float32)

    heatmap_resized = cv2.resize(heatmap.astype(np.float32), (w_orig, h_orig), interpolation=cv2.INTER_CUBIC)
    heatmap_u8 = np.clip(heatmap_resized * 255.0, 0, 255).astype(np.uint8)
    colored_bgr = cv2.applyColorMap(heatmap_u8, cv2.COLORMAP_JET)
    colored_rgb = cv2.cvtColor(colored_bgr, cv2.COLOR_BGR2RGB)
    overlay = cv2.addWeighted(rgb_array.astype(np.uint8), 0.62, colored_rgb, 0.38, 0.0)
    return _encode_rgb_png_base64(overlay), method


@app.post(
    "/predict/gradcam",
    tags=["Inference"],
    summary="Classify a fish image with Grad-CAM explainability heatmap (#169)",
    description="Returns the species prediction alongside a base64-encoded PNG Grad-CAM heatmap overlay.",
)
async def predict_gradcam_endpoint(
    file: UploadFile = File(...),
    hint_species: str | None = Form(default=None),
) -> dict[str, Any]:
    raw_bytes = await file.read()
    pil_img = _read_and_validate_image(raw_bytes)
    rgb_array = np.asarray(pil_img)

    bundle, _ = get_model_state()
    result = predict_rgb_array(rgb_array, bundle, hint_species=hint_species)

    class_names = get_effective_class_names(bundle)
    top_sci = result.get("scientific_name", "")
    target_idx = class_names.index(top_sci) if top_sci in class_names else None
    gradcam_b64, gradcam_method = compute_gradcam_overlay(rgb_array, bundle, target_class_idx=target_idx)

    return {
        **result,
        "gradcam_base64": gradcam_b64,
        "gradcam_mime": "image/png",
        "gradcam_method": gradcam_method,
    }


class DarwinCoreExportRequest(BaseModel):
    records: list[dict[str, Any]]
    event_date: str | None = None
    decimal_latitude: float | None = None
    decimal_longitude: float | None = None
    dataset_name: str = "FishID Studio"


@app.post(
    "/export/darwin-core",
    tags=["Biodiversity Export"],
    summary="Export observations as Darwin Core / OBIS CSV (#172)",
    description="Converts FishID classification or EM biometric records into an OBIS-compatible Darwin Core Occurrence CSV with WoRMS AphiaIDs.",
)
def export_darwin_core_endpoint(payload: DarwinCoreExportRequest) -> Response:
    csv_text = export_darwin_core_csv(
        payload.records,
        default_event_date=payload.event_date,
        decimal_latitude=payload.decimal_latitude,
        decimal_longitude=payload.decimal_longitude,
        dataset_name=payload.dataset_name,
    )
    return Response(
        content=csv_text,
        media_type="text/csv; charset=utf-8",
        headers={"Content-Disposition": 'attachment; filename="fishid_darwin_core_obis.csv"'},
    )


@app.post(
    "/predict/batch",
    tags=["Inference"],
    summary="Classify a batch of fish images",
    description="Accepts up to 32 image uploads (max 15 MB each) and returns ranked predictions for each image.",
    response_model=None,
    responses={200: {"model": BatchPredictionResponse}},
)
async def predict_batch_endpoint(
    files: list[UploadFile] = File(...),
    hint_species: str | None = Form(default=None),
) -> dict[str, Any]:
    if not files:
        raise HTTPException(status_code=400, detail="Nenhum arquivo enviado.")
    if len(files) > MAX_BATCH_FILES:
        raise HTTPException(
            status_code=400,
            detail=f"Máximo de {MAX_BATCH_FILES} imagens por lote.",
        )

    bundle, _ = get_model_state()
    predictions: list[dict[str, Any]] = []
    for upload in files:
        raw_bytes = await upload.read()
        pil_img = _read_and_validate_image(raw_bytes, max_mb=MAX_BATCH_FILE_MB)
        result = predict_rgb_array(np.asarray(pil_img), bundle, hint_species=hint_species)
        predictions.append({"filename": upload.filename or "", **result})

    return {"count": len(predictions), "predictions": predictions}


@app.post(
    "/contribute",
    tags=["Citizen Science"],
    summary="Submit a research image",
    description="Checks the uploaded image quality and saves the image and submission metadata to the configured storage backend.",
    response_model=None,
    responses={200: {"model": ContributionResponse}},
)
async def contribute_endpoint(
    file: UploadFile = File(...),
    predicted_scientific: str = Form(default=""),
    predicted_common_pt: str = Form(default=""),
    confidence: float = Form(default=0.0),
    user_confirmed: bool = Form(default=False),
    user_suggested_species: str = Form(default=""),
    source: str = Form(default="upload"),
    notes: str = Form(default=""),
) -> dict[str, Any]:
    """Salva foto enviada por usuário + metadados no storage configurado (Local, AWS S3 ou GCS)."""
    raw_bytes = await file.read()
    pil_img = _read_and_validate_image(raw_bytes)
    try:
        ok_quality, reason, quality_metrics = validate_image_quality(pil_img)
        if not ok_quality:
            raise HTTPException(status_code=422, detail=reason)
        buf = io.BytesIO()
        pil_img.save(buf, format="JPEG", quality=92)
        clean_jpeg = buf.getvalue()
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=400, detail=f"Imagem inválida: {exc}") from exc

    metadata = {
        "predicted_scientific": predicted_scientific,
        "predicted_common_pt": predicted_common_pt,
        "confidence": round(float(confidence), 6),
        "user_confirmed": bool(user_confirmed),
        "user_suggested_species": user_suggested_species.strip(),
        "source": source,
        "notes": notes.strip(),
        "image_size": {"width": pil_img.size[0], "height": pil_img.size[1]},
        "quality_metrics": quality_metrics,
        "consent_research": True,
    }
    try:
        return save_contribution(clean_jpeg, metadata)
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Erro ao salvar contribuição: {exc}") from exc


@app.get(
    "/contributions/stats",
    tags=["Citizen Science"],
    summary="Get contribution statistics",
    description="Aggregates counts of submitted citizen-science samples from the local manifest.",
    response_model=None,
    responses={200: {"model": ContributionStatsResponse}},
)
def contribution_stats() -> dict[str, Any]:
    cfg = get_storage_config()
    manifest_path = Path(cfg["local_dir"]) / cfg["prefix"] / "manifest.jsonl"
    total_samples = 0
    confirmed = 0
    needs_review = 0
    by_species: dict[str, int] = {}

    if manifest_path.is_file():
        with manifest_path.open("r", encoding="utf-8") as mf:
            for line in mf:
                raw = line.strip()
                if not raw:
                    continue
                try:
                    entry = json.loads(raw)
                except json.JSONDecodeError:
                    continue
                total_samples += 1
                if entry.get("user_confirmed"):
                    confirmed += 1
                else:
                    needs_review += 1
                species = (
                    entry.get("user_suggested_species")
                    or entry.get("predicted_scientific")
                    or "nova_especie"
                )
                species_key = str(species).strip() or "nova_especie"
                by_species[species_key] = by_species.get(species_key, 0) + 1

    return {
        "total_samples": total_samples,
        "confirmed": confirmed,
        "needs_review": needs_review,
        "by_species": by_species,
    }
