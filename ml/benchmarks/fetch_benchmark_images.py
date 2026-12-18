"""Fetch 7 real photographs from Wikipedia/Wikimedia for the BEN3 benchmark suite."""

from __future__ import annotations

import json
import subprocess
import urllib.parse
from pathlib import Path

PAGES = {
    "01_human_portrait.jpg": "Portrait photography",
    "02_complex_hair.jpg": "Afro",
    "03_full_body_person.jpg": "Marathon",
    "04_product_photography.jpg": "Rolex",
    "05_animals.jpg": "Golden Retriever",
    "06_intricate_edges.jpg": "Bicycle wheel",
    "07_multiple_objects.jpg": "Still life",
}


def curl_get(url: str, out_file: Path | None = None) -> bytes:
    cmd = ["curl.exe", "-sSL", "--fail", "-A", "CUTORA-Benchmark/1.0", url]
    if out_file is not None:
        cmd.extend(["-o", str(out_file)])
        subprocess.run(cmd, check=True)
        return b""
    res = subprocess.run(cmd, check=True, stdout=subprocess.PIPE)
    return res.stdout


def fetch_page_image(title: str, out_path: Path) -> bool:
    api_url = (
        "https://en.wikipedia.org/w/api.php?"
        + urllib.parse.urlencode(
            {
                "action": "query",
                "titles": title,
                "prop": "pageimages",
                "pithumbsize": "1200",
                "format": "json",
            }
        )
    )
    data = json.loads(curl_get(api_url).decode("utf-8"))
    pages = list((data.get("query") or {}).get("pages", {}).values())
    for page in pages:
        thumb = page.get("thumbnail") or {}
        url = thumb.get("source")
        if url:
            curl_get(url, out_file=out_path)
            return True
    return False


def main():
    out_dir = Path(__file__).resolve().parent / "images"
    out_dir.mkdir(parents=True, exist_ok=True)
    for filename, title in PAGES.items():
        out_path = out_dir / filename
        if out_path.exists() and out_path.stat().st_size > 10000:
            print(f"Exists: {filename}")
            continue
        ok = fetch_page_image(title, out_path)
        size = out_path.stat().st_size if out_path.exists() else 0
        print(f"{filename}: {'OK' if ok else 'FAILED'} ({size} bytes)")


if __name__ == "__main__":
    main()
