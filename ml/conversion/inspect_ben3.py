"""Inspect BEN3 PyTorch checkpoint and ONNX graph operators, shapes, and hashes."""

from __future__ import annotations

import hashlib
import json
import sys
from collections import Counter
from pathlib import Path

import onnx
import torch

REPO_SRC = Path(__file__).resolve().parents[1] / "ben3_repo" / "src"
if str(REPO_SRC) not in sys.path:
    sys.path.insert(0, str(REPO_SRC))


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def inspect_pth(pth_path: Path) -> dict:
    ckpt = torch.load(pth_path, map_location="cpu", weights_only=True)
    total_params = sum(v.numel() for v in ckpt.values() if isinstance(v, torch.Tensor))
    dtypes = Counter(str(v.dtype) for v in ckpt.values() if isinstance(v, torch.Tensor))
    encoder_keys = [k for k in ckpt if k.startswith("encoder.")]
    decoder_keys = [k for k in ckpt if not k.startswith("encoder.")]
    return {
        "file": str(pth_path),
        "size_bytes": pth_path.stat().st_size,
        "sha256": sha256_file(pth_path),
        "num_tensors": len(ckpt),
        "total_params": total_params,
        "dtypes": dict(dtypes),
        "encoder_tensor_count": len(encoder_keys),
        "decoder_tensor_count": len(decoder_keys),
        "sample_keys": list(ckpt.keys())[:10],
    }


def inspect_onnx(onnx_path: Path) -> dict:
    model = onnx.load(str(onnx_path), load_external_data=False)
    op_counts = Counter(node.op_type for node in model.graph.node)
    inputs = [
        {
            "name": inp.name,
            "dims": [
                d.dim_param if d.dim_param else d.dim_value
                for d in inp.type.tensor_type.shape.dim
            ],
            "elem_type": inp.type.tensor_type.elem_type,
        }
        for inp in model.graph.input
    ]
    outputs = [
        {
            "name": out.name,
            "dims": [
                d.dim_param if d.dim_param else d.dim_value
                for d in out.type.tensor_type.shape.dim
            ],
            "elem_type": out.type.tensor_type.elem_type,
        }
        for out in model.graph.output
    ]
    return {
        "file": str(onnx_path),
        "size_bytes": onnx_path.stat().st_size,
        "sha256": sha256_file(onnx_path),
        "ir_version": model.ir_version,
        "opset_imports": [(o.domain or "ai.onnx", o.version) for o in model.opset_import],
        "inputs": inputs,
        "outputs": outputs,
        "num_nodes": len(model.graph.node),
        "unique_ops": sorted(op_counts.keys()),
        "op_counts": dict(op_counts.most_common()),
    }


def main():
    weights_dir = Path(__file__).resolve().parents[1] / "weights"
    report = {}
    pth_path = weights_dir / "ben3.pth"
    onnx_path = weights_dir / "ben3.onnx"

    if pth_path.exists():
        report["pth"] = inspect_pth(pth_path)
    if onnx_path.exists():
        report["onnx"] = inspect_onnx(onnx_path)

    out_path = Path(__file__).resolve().parents[1] / "documentation" / "ben3_inspection.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
