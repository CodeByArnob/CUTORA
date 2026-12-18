"""Compatibility shim for running upstream BEN3 with transformers >= 5.x.

In transformers 4.56, DINOv3ViTModel exposed `rope_embeddings.inv_freq`.
In transformers 5.x, that attribute was renamed to `rotary_emb.inv_freq`.
"""

from __future__ import annotations

import sys
from pathlib import Path

REPO_SRC = Path(__file__).resolve().parents[1] / "ben3_repo" / "src"
if str(REPO_SRC) not in sys.path:
    sys.path.insert(0, str(REPO_SRC))

from ben3.model import BEN3  # noqa: E402


def apply_transformers_compat() -> None:
    def _compat_move_model(self):
        enc = self.model.encoder
        rope = getattr(enc, "rope_embeddings", None) or getattr(enc, "rotary_emb", None)
        if rope is not None and hasattr(rope, "inv_freq"):
            inv_freq = rope.inv_freq
            self.model.to(device=self.device, dtype=self.fp)
            rope.inv_freq = inv_freq.to(device=self.device)
        else:
            self.model.to(device=self.device, dtype=self.fp)

    BEN3._move_model = _compat_move_model
