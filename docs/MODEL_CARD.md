# Model Card — FishID Studio Species Classifier (ConvNeXt-Tiny)

> Template: fields marked `TODO` must be filled with real values from your own runs. Do not publish estimated numbers.

## Model details

- **Architecture:** ConvNeXt-Tiny (ImageNet-pretrained), fine-tuned for marine pelagic species classification.
- **Framework:** TensorFlow / Keras 3 (`mixed_float16`, `CosineDecay`, `MixUp`, TTA at inference).
- **Training notebook:** [`ConvNeXt_Tiny_Otimizado_Mestrado.ipynb`](../ConvNeXt_Tiny_Otimizado_Mestrado.ipynb)
- **Version:** TODO (e.g. v1.0.0)
- **Authors:** José Vinícius da Silva de Souza, Rodrigo Sant'Ana
- **License (code):** MIT. **License (weights):** TODO — must respect the licenses of the training images (see *Training data*).
- **Citation:** see [`CITATION.cff`](../CITATION.cff) · DOI [10.5281/zenodo.24451918](https://doi.org/10.5281/zenodo.24451918)

## Intended use

- Decision support for species identification of large pelagic fish in photos and video frames.
- Research, education and fisheries electronic monitoring (EM) prototypes.

**Out of scope:** official taxonomic certification, regulatory enforcement without human review, species outside the supported list.

## Supported classes

TODO: list the 10 species exactly as returned by the API (`/species` endpoint).

## Training data

- **Sources:** TODO (e.g. iNaturalist research-grade observations, FishBase images). List each source and its license.
- **Number of images per class:** TODO (table).
- **Splits:** TODO (train / val / test counts, split strategy, seed). Publish split files if licenses allow.
- **Preprocessing:** aspect-ratio-preserving `resize_with_pad`, augmentation as in the notebook.

> Some iNaturalist / FishBase images are licensed CC BY-NC. If any NC images were used, the weights should be distributed for non-commercial use only.

## Evaluation

| Metric (test set) | Value |
|---|---|
| Top-1 accuracy | TODO |
| Macro F1 | TODO |
| Per-class F1 | TODO (table or link) |
| Confusion matrix | TODO (image in `docs/`) |

### Baselines (same split)

| Model | Top-1 | Macro F1 |
|---|---|---|
| ConvNeXt-Tiny (ours) | TODO | TODO |
| ResNet-50 | TODO | TODO |
| EfficientNet-B0 | TODO | TODO |
| ViT-S/16 | TODO | TODO |

## Limitations and biases

- Performance drops expected on night scenes, heavy occlusion, partial bodies and species not in the training set.
- Geographic and camera-type bias inherited from the image sources.
- Grad-CAM maps are qualitative explanations, not proof of correct reasoning.

## How to reproduce

1. Open the training notebook and set the dataset path.
2. Run all cells with the fixed seed documented in the notebook.
3. Report the metrics above from the held-out test split.
