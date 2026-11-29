# Model Card — FishID Studio Species Classifier (ConvNeXt-Tiny)

> **Transparency note:** Static metadata and the 10 supported taxa below are verified from the codebase. Held-out test metrics marked `PENDING` must be populated directly from the validation split run (never estimated).

## Model details

- **Architecture:** ConvNeXt-Tiny (ImageNet-pretrained), fine-tuned for marine pelagic species classification (320×320 RGB input, aspect-ratio-preserving `resize_with_pad`).
- **Framework:** TensorFlow / Keras 3 (`mixed_float16`, `CosineDecay`, `MixUp`, TTA at inference).
- **Training notebook:** [`ConvNeXt_Tiny_Otimizado_Mestrado.ipynb`](../ConvNeXt_Tiny_Otimizado_Mestrado.ipynb)
- **Transfer-learning Colab (custom species):** [`notebooks/Train_Your_Own_Species_FishID.ipynb`](../notebooks/Train_Your_Own_Species_FishID.ipynb)
- **Version:** `v1.0.0` (weights: [GitHub Release v1.0.0](https://github.com/viniciusscience/fishid-studio/releases/tag/v1.0.0) · [Hugging Face Model Card](https://huggingface.co/viniciusjose/fishid-convnext-tiny))
- **Live demo:** [Hugging Face Space](https://huggingface.co/spaces/viniciusjose/fishid-studio) · [fishid.tech](https://fishid.tech)
- **Authors:** José Vinícius da Silva de Souza, Prof. Dr. Rodrigo Sant'Ana (UNIVALI · LEMA)
- **License (code):** MIT. **License (weights):** PENDING confirmation against upstream image source licenses (see *Training data*).
- **Citation:** see [`CITATION.cff`](../CITATION.cff) · DOI [10.5281/zenodo.24451918](https://doi.org/10.5281/zenodo.24451918)

## Intended use

- Decision support for species identification of large pelagic fish in photos and video frames.
- Research, education, biodiversity export (Darwin Core / OBIS), and fisheries electronic monitoring (EM) prototypes.

**Out of scope:** official taxonomic certification, regulatory enforcement without human review, and species outside the 10 supported classes below.

## Supported classes (exact `/species` API order)

| Index | Scientific Name | Common Name (PT-BR) | Group | WoRMS AphiaID (`scientificNameID`) |
|---:|---|---|---|---|
| 0 | *Coryphaena hippurus* | Dourado-do-mar | Pelágico | `urn:lsid:marinespecies.org:taxname:126846` |
| 1 | *Istiophorus platypterus* | Agulhão-vela (Peixe-vela) | Peixe de bico | `urn:lsid:marinespecies.org:taxname:217284` |
| 2 | *Kajikia albida* | Agulhão-branco (Marlim-branco) | Peixe de bico | `urn:lsid:marinespecies.org:taxname:126952` |
| 3 | *Katsuwonus pelamis* | Bonito-listrado | Atum | `urn:lsid:marinespecies.org:taxname:127018` |
| 4 | *Makaira nigricans* | Agulhão-negro (Marlim-azul) | Peixe de bico | `urn:lsid:marinespecies.org:taxname:126953` |
| 5 | *Tetrapturus pfluegeri* | Agulhão-verde (Bico-longo) | Peixe de bico | `urn:lsid:marinespecies.org:taxname:126957` |
| 6 | *Thunnus alalunga* | Albacora-branca | Atum | `urn:lsid:marinespecies.org:taxname:127026` |
| 7 | *Thunnus albacares* | Albacora-laje | Atum | `urn:lsid:marinespecies.org:taxname:127027` |
| 8 | *Thunnus obesus* | Albacora-bandolim | Atum | `urn:lsid:marinespecies.org:taxname:127028` |
| 9 | *Xiphias gladius* | Espadarte (Meca) | Peixe de bico | `urn:lsid:marinespecies.org:taxname:127094` |

## Training data

- **Sources:** PENDING exact source breakdown and per-source licenses (e.g., iNaturalist research-grade, FishBase, LEMA onboard deck dataset).
- **Number of images per class:** PENDING held-out split manifest.
- **Splits:** PENDING train / val / test counts, split strategy, and random seed.
- **Preprocessing:** aspect-ratio-preserving `resize_with_pad` to `320×320`, RGB normalization (`/ 255.0`), and augmentation as implemented in [`ConvNeXt_Tiny_Otimizado_Mestrado.ipynb`](../ConvNeXt_Tiny_Otimizado_Mestrado.ipynb).

> Some iNaturalist / FishBase images are licensed CC BY-NC. If any NC images were used, the weights should be distributed for non-commercial use only.

## Evaluation

| Metric (held-out test set) | Value |
|---|---|
| Top-1 accuracy | PENDING (#164) |
| Macro F1 | PENDING (#164) |
| Per-class F1 | PENDING (#164) |
| Confusion matrix | PENDING (`docs/results/confusion_matrix.png`) |

### Baselines (same split)

| Model | Top-1 | Macro F1 |
|---|---|---|
| ConvNeXt-Tiny (ours) | PENDING | PENDING |
| ResNet-50 | PENDING | PENDING |
| EfficientNet-B0 | PENDING | PENDING |
| ViT-S/16 | PENDING | PENDING |

## Limitations and biases

- Performance drops expected on night scenes, heavy occlusion, partial bodies, and species not in the 10-class training set.
- Geographic and camera-type bias inherited from the image sources.
- Grad-CAM maps (`POST /predict/gradcam`) are qualitative visual explanations, not proof of causal reasoning.

## How to reproduce or fine-tune on your own species

1. For the original 10-species training run, open [`ConvNeXt_Tiny_Otimizado_Mestrado.ipynb`](../ConvNeXt_Tiny_Otimizado_Mestrado.ipynb), set the dataset path, run all cells, and record the held-out test metrics above.
2. To train on your own marine species in Google Colab, open [`notebooks/Train_Your_Own_Species_FishID.ipynb`](../notebooks/Train_Your_Own_Species_FishID.ipynb) — it automatically outputs Top-1 accuracy, Macro F1, per-class F1, confusion matrix, and an exportable `modelo.keras`.
