"""Validate numerical and visual parity between PyTorch BEN3 and ONNX BEN3."""

from __future__ import annotations

import argparse
import json
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image

REPO_SRC = Path(__file__).resolve().parents[1] / "ben3_repo" / "src"
if str(REPO_SRC) not in sys.path:
    sys.path.insert(0, str(REPO_SRC))

from ben3.model import BEN3  # noqa: E402
from ben3.onnx import BEN3ONNX  # noqa: E402

CONVERSION_DIR = Path(__file__).resolve().parents[1] / "conversion"
if str(CONVERSION_DIR) not in sys.path:
    sys.path.insert(0, str(CONVERSION_DIR))

from ben3_compat import apply_transformers_compat  # noqa: E402

apply_transformers_compat()


def compute_iou(mask_a: np.ndarray, mask_b: np.ndarray, thresh: int = 128) -> float:
    a = mask_a >= thresh
    b = mask_b >= thresh
    union = np.logical_or(a, b).sum()
    if union == 0:
        return 1.0
    inter = np.logical_and(a, b).sum()
    return float(inter / union)


def validate_directory(
    images_dir: Path,
    pth_path: Path,
    onnx_path: Path,
    output_dir: Path,
) -> dict:
    output_dir.mkdir(parents=True, exist_ok=True)

    t0 = time.perf_counter()
    pt_model = BEN3(str(pth_path), device="cpu", use_fp16=False)
    pt_load_s = time.perf_counter() - t0

    t0 = time.perf_counter()
    ort_model = BEN3ONNX(str(onnx_path), device="cpu")
    ort_load_s = time.perf_counter() - t0

    image_paths = sorted(
        p
        for p in images_dir.iterdir()
        if p.suffix.lower() in {".jpg", ".jpeg", ".png", ".webp"}
    )
    if not image_paths:
        raise FileNotFoundError(f"No images found in {images_dir}")

    results = []
    for idx, img_path in enumerate(image_paths):
        img = Image.open(img_path)

        t0 = time.perf_counter()
        pt_fg, pt_mask = pt_model.inference(img)
        pt_time_s = time.perf_counter() - t0

        t0 = time.perf_counter()
        ort_fg, ort_mask = ort_model.inference(img)
        ort_time_s = time.perf_counter() - t0

        pt_arr = np.asarray(pt_mask, dtype=np.float32)
        ort_arr = np.asarray(ort_mask, dtype=np.float32)
        diff = np.abs(pt_arr - ort_arr)

        mae_255 = float(diff.mean())
        mae_norm = mae_255 / 255.0
        max_diff_255 = float(diff.max())
        iou = compute_iou(np.asarray(pt_mask), np.asarray(ort_mask))

        stem = img_path.stem
        pt_mask.save(output_dir / f"{stem}_pt_mask.png")
        ort_mask.save(output_dir / f"{stem}_ort_mask.png")
        ort_fg.save(output_dir / f"{stem}_ort_fg.png")

        entry = {
            "image": img_path.name,
            "width": img.width,
            "height": img.height,
            "is_cold_start": idx == 0,
            "pt_time_s": round(pt_time_s, 3),
            "ort_time_s": round(ort_time_s, 3),
            "mae_0_255": round(mae_255, 6),
            "mae_0_1": round(mae_norm, 6),
            "max_abs_diff_0_255": round(max_diff_255, 3),
            "iou_at_128": round(iou, 6),
        }
        results.append(entry)
        print(entry)

    summary = {
        "pt_load_s": round(pt_load_s, 3),
        "ort_load_s": round(ort_load_s, 3),
        "num_images": len(results),
        "mean_mae_0_1": round(float(np.mean([r["mae_0_1"] for r in results])), 6),
        "mean_iou": round(float(np.mean([r["iou_at_128"] for r in results])), 6),
        "mean_pt_warm_s": round(
            float(np.mean([r["pt_time_s"] for r in results[1:] or results])), 3
        ),
        "mean_ort_warm_s": round(
            float(np.mean([r["ort_time_s"] for r in results[1:] or results])), 3
        ),
        "per_image": results,
    }
    report_path = output_dir / "parity_report.json"
    report_path.write_text(json.dumps(summary, indent=2), encoding="utf-8")
    return summary


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--images-dir",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "benchmarks" / "images",
    )
    parser.add_argument(
        "--checkpoint",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "weights" / "ben3.pth",
    )
    parser.add_argument(
        "--onnx",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "weights" / "ben3.onnx",
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "validation" / "outputs",
    )
    args = parser.parse_args()
    summary = validate_directory(
        args.images_dir, args.checkpoint, args.onnx, args.output_dir
    )
    print("SUMMARY:", json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
