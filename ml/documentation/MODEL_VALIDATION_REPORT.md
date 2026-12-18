# BEN3 Model Validation Report

## 1. Model Identity & Integrity
- **Source Repository:** `https://github.com/PramaLLC/BEN3`
- **Model Repository:** `https://huggingface.co/PramaLLC/BEN3`
- **Architecture:** DINOv3 ViT-B/16 (`facebook/dinov3-vitb16-pretrain-lvd1689m`) + DPT-style multi-scale decoder + 3 candidate mask heads + auxiliary ranking classifier head.
- **Input Tensor:** `images`, `float32[batch, 3, 1024, 1024]`, RGB in `[0.0, 1.0]` (ImageNet mean/std normalization is embedded inside the ONNX graph).
- **Output Tensors:**
  - `masks`: `float32[batch, 3, 1024, 1024]` (post-sigmoid probabilities)
  - `scores`: `float32[batch, 3]` (candidate mask ranking logits; `argmax` selects the best hypothesis)
- **PyTorch Checkpoint (`ben3.pth`):**
  - Size: `464,534,494` bytes
  - SHA-256: `9cdac727cb8df75158fc996af8c311b5f61590e638710b6b8af3c6eee4f90e97`
  - Tensors: `371` (`116,106,198` parameters)
- **Official ONNX Graph (`ben3.onnx`):**
  - Size: `431,727,379` bytes
  - SHA-256: `a8aee342cb7742e95cf1a3251201608e0978701c6ddc39598ca1b6fce7ccd4f3`
  - Opset: `ai.onnx` v17, IR v8, `2,215` nodes

## 2. Reproducible Export Verification
Using `ml/conversion/export_onnx.py` (`ben3.pth` -> `ben3_reexported.onnx`) on a `1x3x1024x1024` FP32 tensor:
- `masks_max_abs_diff`: `4.68e-06`
- `masks_mean_abs_diff`: `2.44e-07`
- `scores_max_abs_diff`: `8.11e-06`
- Hypothesis selection agreement: `0 == 0`

## 3. Seven-Category Real-Photo Parity Benchmark (PyTorch CPU vs ONNX Runtime CPU)
Measured via `ml/validation/validate_parity.py`:

| Image | Dimensions | Cold Start | PyTorch (s) | ORT (s) | MAE (0-255) | Max Diff (0-255) | IoU @ 128 |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `01_human_portrait.jpg` | 1280x1837 | Yes | 8.915 | 12.361 | 0.000017 | 1.0 | 1.000000 |
| `02_complex_hair.jpg` | 743x687 | No | 9.319 | 12.519 | 0.000008 | 1.0 | 1.000000 |
| `03_full_body_person.jpg` | 1280x853 | No | 9.346 | 13.179 | 0.000027 | 1.0 | 0.999993 |
| `04_product_photography.jpg` | 1280x720 | No | 9.668 | 12.556 | 0.000053 | 1.0 | 1.000000 |
| `05_animals.jpg` | 652x515 | No | 9.547 | 12.417 | 0.000009 | 1.0 | 1.000000 |
| `06_intricate_edges.jpg` | 1280x1746 | No | 9.461 | 12.806 | 0.000021 | 1.0 | 1.000000 |
| `07_multiple_objects.jpg` | 1280x999 | No | 9.224 | 12.787 | 0.000021 | 1.0 | 1.000000 |

- **Model Load Time:** PyTorch `1.696 s`, ONNX Runtime `0.867 s`
- **Mean Warm Inference (Desktop CPU):** PyTorch `9.428 s`, ONNX Runtime `12.711 s`
- **Mean IoU @ 128:** `0.999999`
- **Conclusion:** ONNX Runtime reproduces the official PyTorch BEN3 model to within 1 LSB on 8-bit alpha masks.
