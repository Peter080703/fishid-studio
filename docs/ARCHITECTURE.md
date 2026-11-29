# FishID Studio Architecture

This page shows how the main parts of FishID Studio fit together. It is based on the code in this repository: `backend/`, `frontend/`, `monitoramento_em.py`, `docker-compose.yml`, `.github/workflows/` and `infra/`. For setup steps see the [README](../README.en.md) ([Português](../README.md)).

## 1. Runtime overview

The web app has two services. The **frontend** (Streamlit, with a PixiJS WebGL aquarium) has no TensorFlow. It sends images, and video frames, to the **backend** (FastAPI + Keras), which runs the ConvNeXt-Tiny model.

```mermaid
flowchart LR
    User["User (mobile or browser)"] --> Front["frontend/app.py<br/>Streamlit + PixiJS v8"]
    Front -->|"GET /info"| Back["backend/main.py<br/>FastAPI + Keras ConvNeXt-Tiny"]
    Front -->|"POST /predict<br/>(photo, or video frames)"| Back
    Front -->|"POST /contribute"| Back

    Model["Model file<br/>MODEL_PATH (modelo.keras)"] --> Back
    Remote["Optional model download<br/>Azure Blob, GCS or MODEL_URL"] -.->|"if file is missing"| Model

    Back -->|"quality gate in storage.py"| Store["Storage backend<br/>STORAGE_BACKEND:<br/>local, gdrive, s3 or gcs"]
    Store --> Confirmed["confirmed/ (user confirmed species)"]
    Store --> Review["needs_review/ (not confirmed)"]

    Front -.->|"if backend is offline"| Demo["Local demo mode<br/>(demo prediction)"]
```

- **Backend endpoints** (`backend/main.py`): `/health`, `/health/live`, `/health/ready`, `/info`, `/species`, `/predict` and `/contribute`.
- **Model loading:** `get_model_state()` looks for the file at `MODEL_PATH`. If it is missing, it tries Azure Blob, then Google Cloud Storage (`MODEL_GCS_URI`), then `MODEL_URL`. An optional `MODEL_SHA256` check verifies the file.
- **Contributions:** `/contribute` runs `validate_image_quality()` (sharpness, brightness, contrast, resolution). Accepted images are saved under `confirmed/` if the user confirmed the species, otherwise `needs_review/`.
- **Video tab:** the frontend reads the video with OpenCV, calls `/predict` on sampled frames, draws annotations and converts the result with `ffmpeg`.
- **Local run:** `docker-compose.yml` starts both services. The frontend uses `BACKEND_URL=http://backend:8080`.

## 2. Electronic Monitoring (EM) pipeline

`monitoramento_em.py` is a command-line script, separate from the web services. It analyses long fishing-vessel videos in two phases and writes its results to an experiment folder (`experimentos_em/`). The Streamlit EM tab reads those results; it does not run the pipeline.

```mermaid
flowchart TD
    Video["Input video<br/>--video"] --> P1

    subgraph P1["Phase 1: detection and tracking"]
        YOLO["YOLOv8l-Worldv2<br/>(agnostic NMS)"] --> BT["ByteTrack"]
    end

    P1 --> Det["deteccoes_frames.csv"]
    P1 --> Cons["consolidate_tracks()<br/>merge tracks into fish events<br/>(anti-occlusion)"]

    Cons --> P2

    subgraph P2["Phase 2: measurement"]
        SAM["SAM 2.1 segmentation"] --> Filters["Filters: buoy color,<br/>shape, short length"]
        Filters --> Len["Curved body length<br/>and error estimate"]
    end

    Len -.->|"optional --fishid-api"| API["Backend POST /predict<br/>(species of fish crop)"]
    API -.-> Len

    P2 --> Out["Run folder outputs:<br/>resumo_peixes.csv<br/>audit cards (images)<br/>video_anotado_hud.mp4<br/>indice_experimentos.csv"]

    Out --> EMTab["Streamlit EM tab<br/>(EM_EXPERIMENTS_DIR)"]
```

`rodar_suite_benchmark.py` runs this pipeline for a set of controlled experiments. The results are described in [BENCHMARK.md](BENCHMARK.md).

## 3. Build and deployment

Pushes to `main` that touch `backend/` or `frontend/` trigger the `publish-containers.yml` workflow. It builds both images and pushes them to GitHub Container Registry (GHCR), tagged `latest` and with the commit SHA. `ci.yml` runs on pushes and pull requests (syntax check, required files, pytest, API smoke test).

The `infra/` folder has two separate Terraform stacks. Each takes the backend and frontend image addresses as variables and has a budget kill-switch.

```mermaid
flowchart TD
    Dev["Push to main<br/>(backend/ or frontend/)"] --> GHA["GitHub Actions<br/>publish-containers.yml"]
    GHA --> GHCR["GHCR images<br/>fishid-studio-backend<br/>fishid-studio-frontend"]

    GHCR -.->|"image variables"| GCP
    GHCR -.->|"image variables"| AZ

    subgraph GCP["infra/terraform (Google Cloud)"]
        CRF["Cloud Run: frontend"] --> CRB["Cloud Run: backend"]
        CRB --> GCS["Cloud Storage bucket<br/>(collected data, model)"]
        Bud1["Billing budget"] --> PS["Pub/Sub"] --> CF["Cloud Function<br/>kill-switch"]
    end

    subgraph AZ["infra/terraform-azure (Azure)"]
        CAF["Container App: frontend (public)"] --> CAB["Container App: backend (private)"]
        CAB -->|"Managed Identity"| Blob["Blob Storage<br/>(model container)"]
        Bud2["Consumption budget"] --> AG["Action group"] --> LA["Logic App<br/>kill-switch (stops apps)"]
    end
```

- **Google Cloud:** Cloud Run services for frontend and backend, a Cloud Storage bucket, and a billing budget that triggers a Cloud Function through Pub/Sub.
- **Azure:** Container Apps with a private backend, Blob Storage read through a Managed Identity, and a budget that triggers a Logic App to stop the apps.
- Details for each stack are in `infra/terraform/README.md` and `infra/terraform-azure/README.md`.
