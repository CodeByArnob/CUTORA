<div align="center">

<img src="assets/windows/cutora_win_icon.png" alt="CUTORA Logo" width="128" height="128" />

# CUTORA

**Private, Offline-First AI Background Removal Studio for Windows & Android**

Powered exclusively by the official **BEN3** (`DINOv3 ViT-B/16 + DPT`) neural matting engine — 100% local inference, zero cloud uploads, zero telemetry.

[![Platform](https://img.shields.io/badge/Platform-Windows%20x64%20%7C%20Android%20ARM64-0A84FF?style=for-the-badge)](https://github.com/CodeByArnob/CUTORA/releases/latest)
[![AI Engine](https://img.shields.io/badge/AI%20Engine-BEN3%20ONNX%20Runtime-30D158?style=for-the-badge)](https://huggingface.co/PramaLLC/BEN3)
[![UI](https://img.shields.io/badge/Windows%20UI-iOS%2027%20Liquid%20Glass-38BDF8?style=for-the-badge)](#windows-studio-features)
[![Release](https://img.shields.io/github/v/release/CodeByArnob/CUTORA?style=for-the-badge&color=1D4ED8)](https://github.com/CodeByArnob/CUTORA/releases/latest)

---

### One-Click Downloads

| Platform | Package | Direct Download |
| :--- | :--- | :--- |
| **Windows 10 / 11 (x64)** | Native Desktop Studio Installer (`.exe`) | [**Download CUTORA-Setup-x64-1.0.0.exe**](https://github.com/CodeByArnob/CUTORA/releases/latest/download/CUTORA-Setup-x64-1.0.0.exe) |
| **Android (ARM64-v8a)** | Native Mobile Release (`.apk`) | [**Download CUTORA-Android-v1.0.0.apk**](https://github.com/CodeByArnob/CUTORA/releases/latest/download/CUTORA-Android-v1.0.0.apk) |

</div>

---

## Overview

**CUTORA** is a dual-platform creative studio built with Flutter and native **C++ (Windows)** / **Kotlin (Android)** inference pipelines. It runs the official PramaLLC **BEN3** (`ben3.onnx`, opset 17, `1024×1024` multi-hypothesis matting) model completely offline on your device after a one-time SHA-256-verified model download.

> **Created by Arnobrazz** — Privacy-first local AI background removal & compositing studio.

---

## Windows Studio Features

- **iOS 27-Inspired Dark Liquid Glass Interface**: Exclusive obsidian translucent glass workspace with custom Win32 frameless titlebar, Aero Snap, DPI scaling, and GPU-accelerated animations.
- **Native C++ ONNX Runtime Engine**: Direct Win-x64 C++ `Ort::Session` execution with configurable CPU thread count, atomic cancellation, and immediate memory release post-inference.
- **Surgical Mask & Edge Refinement Studio**:
  - **Interpolated Soft Brush** (`Erase` / `Restore`) with zero-gap strokes, adjustable size (`[ / ]`) & softness.
  - **3 Live Preview Modes**: **Ruby Quick-Mask Overlay** (easily spot faint leftover pixels), **Cutout**, and **Alpha Matte**.
  - **Zoom & Pan While Brushing**: Scroll-wheel zoom up to `800%`, right/middle-click drag to pan, multi-step stroke **Undo / Redo**, **Edge Feather**, and **Reset to AI Mask**.
- **Subject FX Studio** *(100% synced to high-res C++ export)*:
  - **Color & Tone**: Live Brightness, Contrast, and Saturation adjustments.
  - **Studio Drop Shadow**: Soft alpha-derived shadow with blur & opacity controls.
  - **Sticker Outline**: Crisp morphological border around the subject with custom color swatches.
  - **Transform**: Horizontal flip and subject scaling.
- **Background Replacement & Framing**:
  - Transparent alpha, Solid colors, Linear/Radial Gradients, and Custom Image backdrops (`Fit` / `Fill`, scale, and backdrop blur).
  - Interactive **Before / After Split Comparison** and **Aspect-Ratio Crop** (`Free`, `1:1`, `4:5`, `16:9`, `9:16`).
- **Desktop Workflow**: Multi-image batch queue, Windows Explorer drag-and-drop (`WM_DROPFILES`), clipboard copy/paste with full PNG transparency (`Ctrl+C` / `Ctrl+V`), native `IFileOpenDialog` / `IFileSaveDialog`, and Explorer reveal.

### Windows Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `Ctrl + O` | Import Image(s) |
| `Ctrl + V` | Paste Image from Clipboard |
| `Ctrl + C` | Copy Composed Cutout (Transparent PNG) |
| `Ctrl + S` / `Ctrl + E` | Export High-Resolution PNG / JPG |
| `Ctrl + Z` / `Ctrl + Y` | Undo / Redo (Edits or Mask Strokes) |
| `[` / `]` | Decrease / Increase Brush Size (Mask Studio) |
| `Ctrl + 0` / `Ctrl + +` / `Ctrl + -` | Reset / Zoom In / Zoom Out |
| `Esc` | Cancel Processing / Exit Active Tool |

---

## Android Features

- **Native Kotlin + ONNX Runtime Android** (`ARM64-v8a`) with EXIF-aware decoding and `MediaStore` atomic gallery export (`Pictures/CUTORA`).
- **On-Device BEN3 Matting**: Preserves fine hair, fur, and intricate edges offline.
- **Mobile Studio**: Before/after slider, checkerboard transparency, zoom & pan, background replacement, history, and Android Sharesheet.

---

## Architecture

```text
CUTORA/
├── lib/
│   ├── app/                  # Platform-aware entry routing (Windows vs Android)
│   ├── core/                 # Constants, errors, Android theme
│   ├── data/                 # ModelManager (SHA-256), repositories, NativeBridge
│   ├── features/             # Android UI screens (completely isolated)
│   └── windows/              # Isolated Windows Liquid Glass Studio
│       ├── assets/           # WindowsAssets
│       ├── models/           # WindowsSubjectFx
│       ├── screens/          # WindowsStudioShell
│       ├── services/         # WindowsNativeBridge
│       ├── theme/            # WindowsTheme (dark-only Liquid Glass)
│       └── widgets/          # WindowsTitleBar, WindowsCanvas, Motion Cards
├── windows/
│   ├── runner/               # Native C++ BEN3 ORT Engine, WIC/GDI+ Processor, Win32 Channels
│   ├── third_party/          # ONNX Runtime Win-x64 C++ SDK
│   └── installer/            # Inno Setup x64 installer script (cutora_setup.iss)
├── android/                  # Native Kotlin inference, image processor, MediaStore
└── ml/                       # BEN3 validation, parity checks & runtime reports
```

---

## Build from Source

### Prerequisites
- Flutter SDK (`>= 3.44.4`, Dart `>= 3.12`)
- **Windows**: Visual Studio 2022 (`Desktop development with C++` + Windows 10/11 SDK) & Inno Setup 6
- **Android**: Android SDK (API 29+) & JDK 17+

### Commands
```powershell
# 1. Fetch dependencies & run verification
flutter pub get
flutter analyze
flutter test

# 2. Build Windows x64 Release & Installer
flutter build windows --release
ISCC.exe "windows\installer\cutora_setup.iss"

# 3. Build Android ARM64 Release APK
flutter build apk --release --target-platform android-arm64
```

---

## Model Attribution & Documentation

- **Model**: [PramaLLC/BEN3](https://huggingface.co/PramaLLC/BEN3) (`ben3.onnx`, `431,727,379` bytes, SHA-256 `a8aee342cb7742e95cf1a3251201608e0978701c6ddc39598ca1b6fce7ccd4f3`)
- [Model Validation Report](ml/documentation/MODEL_VALIDATION_REPORT.md)
- [Runtime Compatibility Report](ml/documentation/RUNTIME_COMPATIBILITY_REPORT.md)
- [Dependency & License Inventory](ml/documentation/LICENSE_INVENTORY.md)
