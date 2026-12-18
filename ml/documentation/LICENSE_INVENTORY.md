# CUTORA Dependency & License Inventory

CUTORA is a private, non-commercial personal Android application.

## 1. AI Model & Upstream Components
- **BEN3 Open Model (Hypothesis Generator):** MIT License, Copyright (c) Prama LLC (`https://github.com/PramaLLC/BEN3`). Note: BEN3's MIT license is explicitly subject to applicable third-party licensing terms. The proprietary commercial MHFNet fusion network is NOT included.
- **DINOv3 ViT-B/16 Encoder Architecture:** Meta AI DINOv3 (`https://github.com/facebookresearch/dinov3`), subject to Meta's DINOv3 License. Weights are bundled inside the official `ben3.onnx` / `ben3.pth` checkpoint.
- **S3OD / DPT Foundations:** Referenced by BEN3 upstream acknowledgements (arXiv:2510.21605).

## 2. Android Native & ML Runtime Dependencies
- **ONNX Runtime Android (`com.microsoft.onnxruntime:onnxruntime-android`):** MIT License, Microsoft Corporation.
- **AndroidX (`androidx.core`, `androidx.exifinterface`, `androidx.activity`):** Apache License 2.0.
- **Kotlin Standard Library:** Apache License 2.0.

## 3. Flutter / Dart Dependencies
- **Flutter SDK & Engine:** BSD 3-Clause License.
- **Material 3 / Cupertino Icons:** MIT / BSD 3-Clause.
- **SharedPreferences (`shared_preferences`):** BSD 3-Clause.
- **Path Provider (`path_provider`):** BSD 3-Clause.
- **Share Plus (`share_plus`):** BSD 3-Clause.
- **Crypto (`crypto`):** BSD 3-Clause (used for SHA-256 verification).
- **HTTP (`http`):** BSD 3-Clause (used exclusively for one-time official Hugging Face model download).
- **Image Picker (`image_picker`):** Apache 2.0 / BSD 3-Clause (Android Photo Picker).
