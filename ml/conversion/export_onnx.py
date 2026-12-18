"""Reproducible BEN3 ONNX export and PyTorch-vs-ONNX numerical parity check."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
import onnxruntime as ort
import torch

REPO_SRC = Path(__file__).resolve().parents[1] / "ben3_repo" / "src"
if str(REPO_SRC) not in sys.path:
    sys.path.insert(0, str(REPO_SRC))

from ben3.model import BEN3  # noqa: E402
from ben3.onnx import export_onnx  # noqa: E402
from ben3_compat import apply_transformers_compat  # noqa: E402

apply_transformers_compat()


def verify_parity(pth_path: Path, onnx_path: Path, image_size: int = 1024) -> dict:
    torch.manual_seed(42)
    sample = torch.rand(1, 3, image_size, image_size, dtype=torch.float32)

    pt_model = BEN3(str(pth_path), image_size=image_size, device="cpu", use_fp16=False)
    with torch.inference_mode():
        pt_masks, pt_scores = pt_model.predict_hypotheses(sample)

    session = ort.InferenceSession(str(onnx_path), providers=["CPUExecutionProvider"])
    ort_masks, ort_scores = session.run(
        ["masks", "scores"], {"images": sample.numpy()}
    )

    pt_masks_np = pt_masks.numpy()
    pt_scores_np = pt_scores.numpy()

    mask_abs_diff = np.abs(pt_masks_np - ort_masks)
    score_abs_diff = np.abs(pt_scores_np - ort_scores)

    return {
        "image_size": image_size,
        "masks_max_abs_diff": float(mask_abs_diff.max()),
        "masks_mean_abs_diff": float(mask_abs_diff.mean()),
        "scores_max_abs_diff": float(score_abs_diff.max()),
        "pt_selected_hypothesis": int(pt_scores_np.argmax(axis=1)[0]),
        "ort_selected_hypothesis": int(ort_scores.argmax(axis=1)[0]),
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--checkpoint",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "weights" / "ben3.pth",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "weights" / "ben3_reexported.onnx",
    )
    parser.add_argument("--image-size", type=int, default=1024)
    parser.add_argument("--skip-export", action="store_true")
    args = parser.parse_args()

    if not args.skip_export:
        print(f"Exporting {args.checkpoint} -> {args.output} ...")
        export_onnx(str(args.checkpoint), str(args.output), image_size=args.image_size)

    print(f"Verifying PyTorch vs ONNX parity for {args.output} ...")
    metrics = verify_parity(args.checkpoint, args.output, args.image_size)
    print(metrics)


if __name__ == "__main__":
    main()
