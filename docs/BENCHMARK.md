# Benchmark — Electronic Monitoring (EM) Counting and Length

> **Transparency note:** The recorded run metrics below come directly from [`docs/results/em_benchmark_summary.csv`](results/em_benchmark_summary.csv) (18 real onboard deck runs on `30_06_2023.mp4`). Ground-truth manual counts and physical tape-measure length errors (`cm`) remain marked `PENDING` until physical calibration (`cm_por_px`) is finalized.

## How to run

```bash
python rodar_suite_benchmark.py            # runs the controlled EM benchmark suite
# or via the packaged CLI:
fishid monitor video.mp4 --inicio 05:55:48 --duracao 300
```

Full auditable run table: [`docs/results/em_benchmark_summary.csv`](results/em_benchmark_summary.csv).

## Recorded onboard EM runs (`30_06_2023.mp4`, v5 pipeline vs. stress scenes)

| Scene / Stress Test | Window (HMS) | Frames | Pipeline Run | Counted Fish | Median Length (px) | Runtime (s) | Ground-Truth Fish |
|---|---|---:|---|---:|---:|---:|---|
| Empty deck (01h12 stress) | `00:34:35 → 00:37:35` | 360 | `exp13_stress_01h12_vazio` | **0** | 0.0 | 20.2 | **0** (0 FP) |
| Buoys / gear only (09h35, before filter) | `09:33:20 → 09:36:20` | 360 | `exp12_stress_09h35_boias` | 1 | 258.9 | 26.5 | **0** (1 FP) |
| Buoys / gear only (09h35, **v5 buoy filter**) | `09:33:20 → 09:36:20` | 360 | `v5_09h35_boias_zero_fp` | **0** | 0.0 | 25.8 | **0** (**0 FP**) |
| Night scene (02h32, before dedup) | `02:30:30 → 02:33:30` | 360 | `exp10_cena_02h32_madrugada` | 4 | 495.2 | 34.4 | PENDING |
| Night scene (02h32, **v5 dedup**) | `02:30:30 → 02:33:30` | 360 | `v5_02h32_madrugada_dedup` | 3 | 526.5 | 30.0 | PENDING |
| Multi-fish deck (05h04, v4) | `05:02:30 → 05:05:30` | 360 | `exp11_cena_05h04_multipeixes` | 4 | 586.5 | 30.5 | PENDING |
| Multi-fish deck (05h04, **v5 HUD**) | `05:02:30 → 05:05:30` | 360 | `v5_05h04_multipeixes_hud` | 2 | 589.0 | 53.2 | PENDING |
| Daytime deck (12h, **v5 final HUD**) | `05:55:48 → 06:00:48` | 600 | `v5_final_12h_hud_demo` | 3 | 636.6 | 55.4 | PENDING |

## Ablations on identical 5-minute daytime window (`05:55:48 → 06:00:48`)

| Configuration | Run ID | Frames | Counted | Median Length (px) | Runtime (s) |
|---|---|---:|---:|---:|---:|
| Raw YOLOv8l (no spatiotemporal consolidation) | `teste_5min_12h_v2_yolov8l` | 600 | 9 | 533.1 | 38.7 |
| + Spatiotemporal consolidation (v3) | `teste_5min_12h_v3_consolidado` | 600 | 4 | 603.6 | 38.1 |
| + Curved spine `distanceTransform²` ridge (v4) | `exp04_12h_v4_ridge` | 600 | 2 | 917.5 | 35.3 |
| Ablation: simple length baseline | `exp05_12h_ablation_simple` | 600 | 2 | 923.8 | 36.1 |
| Ablation: SAM 2.1-Small refinement | `exp06_12h_sam21_small` | 600 | 2 | 835.8 | 41.9 |
| Ablation: BoT-SORT tracker | `exp07_12h_botsort` | 600 | 2 | 846.4 | 48.1 |
| Ablation: 1 FPS (`step=2`) | `exp08_12h_1fps_step2` | 300 | 2 | 681.8 | 23.3 |
| Ablation: `imgsz=1280` | `exp09_12h_imgsz1280` | 600 | 3 | 596.5 | 52.0 |
| Full v5 pipeline + HUD | `v5_final_12h_hud_demo` | 600 | 3 | 636.6 | 55.4 |

## Length estimation (curved spine vs. straight baseline — physical `cm` validation)

| Method | MAPE (%) | Median abs. error (cm) | N |
|---|---|---|---|
| Curved spine (`distanceTransform²` ridge, ours) | PENDING (#164) | PENDING (#164) | PENDING |
| Straight bounding-box diagonal (baseline) | PENDING (#164) | PENDING (#164) | PENDING |

## Notes

- **Buoy false-positive filter validated:** on the 09h35 buoy-only stress clip (360 frames), v5 reduced false positives from `1` to `0` (`v5_09h35_boias_zero_fp`), and empty-deck stress (`exp13_stress_01h12_vazio`) produced `0` false positives.
- **Physical calibration (`cm_por_px`):** marked `pendente` in the recorded CSV runs; physical tape-measure ground truth is tracked under issue #164.
- Results apply to the recorded onboard scenes and should be re-calibrated for other vessels or camera mount geometries.
