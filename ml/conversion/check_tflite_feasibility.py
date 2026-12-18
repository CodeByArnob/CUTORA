"""Test TFLite / LiteRT conversion feasibility for BEN3 (Priority A).

Tests available conversion paths (ai_edge_torch, onnx2tf) on the official BEN3
DPTSegmentation architecture and records exact unsupported ops or blockers.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import torch

REPO_SRC = Path(__file__).resolve().parents[1] / "ben3_repo" / "src"
if str(REPO_SRC) not in sys.path:
    sys.path.insert(0, str(REPO_SRC))


def test_ai_edge_torch(pth_path: Path) -> dict:
    try:
        import ai_edge_torch  # type: ignore
    except Exception as exc:
        return {
            "tool": "ai_edge_torch",
            "available": False,
            "error": f"{type(exc).__name__}: {exc}",
        }

    try:
        from ben3.model import BEN3

        ben3 = BEN3(str(pth_path), image_size=1024, device="cpu", use_fp16=False)
        sample = (torch.rand(1, 3, 1024, 1024, dtype=torch.float32),)
        edge_model = ai_edge_torch.convert(ben3.model, sample)
        out = Path(__file__).resolve().parents[1] / "weights" / "ben3.tflite"
        edge_model.export(str(out))
        return {"tool": "ai_edge_torch", "available": True, "success": True}
    except Exception as exc:
        return {
            "tool": "ai_edge_torch",
            "available": True,
            "success": False,
            "error": f"{type(exc).__name__}: {exc}",
        }


def test_onnx2tf(onnx_path: Path) -> dict:
    try:
        import onnx2tf  # type: ignore
    except Exception as exc:
        return {
            "tool": "onnx2tf",
            "available": False,
            "error": f"{type(exc).__name__}: {exc}",
        }

    try:
        out_dir = Path(__file__).resolve().parents[1] / "weights" / "tflite_out"
        onnx2tf.convert(
            input_onnx_file_path=str(onnx_path),
            output_folder_path=str(out_dir),
            non_verbose=True,
        )
        return {"tool": "onnx2tf", "available": True, "success": True}
    except Exception as exc:
        return {
            "tool": "onnx2tf",
            "available": True,
            "success": False,
            "error": f"{type(exc).__name__}: {exc}",
        }


def main():
    weights_dir = Path(__file__).resolve().parents[1] / "weights"
    pth_path = weights_dir / "ben3.pth"
    onnx_path = weights_dir / "ben3.onnx"

    results = {
        "ai_edge_torch": test_ai_edge_torch(pth_path),
        "onnx2tf": test_onnx2tf(onnx_path),
    }
    out_path = Path(__file__).resolve().parents[1] / "documentation" / "tflite_feasibility.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(results, indent=2), encoding="utf-8")
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
