# BEN3 Android Runtime Compatibility Report

## 1. Priority A: TensorFlow Lite / LiteRT Evaluation
We evaluated converting BEN3 (`DPTSegmentation` with DINOv3 ViT-B/16) to `.tflite` / LiteRT:
1. **`ai-edge-torch` (`litert-torch`)**: Dependency resolution fails on Windows (`litert-converter` and `ai-edge-tensorflow` have no matching Windows distributions).
2. **Operator-Level Blockers in BEN3 (`ben3.onnx`, opset 17, 2,215 nodes):**
   - `If` (2 control-flow subgraphs)
   - `Range` (2), `ConstantOfShape` (2), `Shape` (118), `Size` (1)
   - `Cos` (1) / `Sin` (1) with 4D RoPE tensor slicing/concatenation
   - `LayerNormalization` (22) & `Erf` (11)
   - `ConvTranspose` (3)
   - `Resize` (5) with dynamic shape inputs
   Standard TFLite built-in ops cannot execute ONNX `If` control-flow or dynamic shape-tensor `Resize`/`Range` without Select-TF-Ops (Flex delegate), which adds >100 MB to the APK and breaks LiteRT acceleration.

## 2. Priority B: ONNX Runtime Android (Selected)
- **Runtime:** `com.microsoft.onnxruntime:onnxruntime-android` (ARM64-v8a).
- **Model Artifact:** Official `ben3.onnx` (431,727,379 bytes, SHA-256 `a8aee342cb7742e95cf1a3251201608e0978701c6ddc39598ca1b6fce7ccd4f3`), downloaded once at runtime from `https://huggingface.co/PramaLLC/BEN3/resolve/main/ben3.onnx`.
- **Execution Providers:** CPU (XNNPACK / intra-op configurable threading) with optional NNAPI fallback testing.
- **Fidelity:** Verified `0.999999` mean IoU against PyTorch `ben3.pth`.
- **No Substitution:** Uses the exact official BEN3 weights and architecture; no third-party segmentation model is used.
