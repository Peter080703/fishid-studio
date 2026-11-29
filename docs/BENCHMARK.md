# Benchmark — Electronic Monitoring (EM) counting and length

> Template: fill with the output of `rodar_suite_benchmark.py`. Do not publish estimated numbers.

## How to run

```bash
python rodar_suite_benchmark.py            # runs the 10 controlled experiments
# results are written under experimentos_em/
```

Commit the summary CSV (not the videos) to `docs/results/` so readers can audit the numbers.

## Counting

| Scene | Ground-truth fish | Counted | Error |
|---|---|---|---|
| Day, low occlusion | TODO | TODO | TODO |
| Night | TODO | TODO | TODO |
| High occlusion | TODO | TODO | TODO |

## Length estimation (curved spine vs. straight baseline)

| Method | MAPE (%) | Median abs. error (cm) | N |
|---|---|---|---|
| Curved spine (`distanceTransform²` ridge, ours) | TODO | TODO | TODO |
| Straight bounding-box diagonal (baseline) | TODO | TODO | TODO |

## Ablations

| Configuration | Count error | Length MAPE |
|---|---|---|
| Full pipeline | TODO | TODO |
| Without SAM 2.1 refinement | TODO | TODO |
| Without spatiotemporal consolidation | TODO | TODO |
| Without buoy false-positive filter | TODO | TODO |

## Notes

- Ground truth: TODO (manual measurement protocol, who annotated, calibration method).
- Results are valid for the recorded scenes only and should not be generalized to other vessels or cameras without re-evaluation.
