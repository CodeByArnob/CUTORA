"""Generate a minimalist, text-free CUTORA app icon for all Android mipmap densities."""

from __future__ import annotations

from pathlib import Path
from PIL import Image, ImageDraw

DENSITIES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}


def draw_icon(size: int = 1024) -> Image.Image:
    # 4x supersampling for crisp anti-aliased edges
    s = size * 2
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    # Deep studio obsidian background with subtle top-left to bottom-right depth
    for y in range(s):
        t = y / (s - 1)
        r = int(14 + 10 * t)
        g = int(17 + 14 * t)
        b = int(26 + 24 * t)
        draw.line([(0, y), (s, y)], fill=(r, g, b, 255))

    # Subtle outer border ring
    pad = int(s * 0.08)

    # Back layer: rounded square representing the original frame (translucent slate)
    f_pad = int(s * 0.21)
    f_shift = int(s * 0.05)
    draw.rounded_rectangle(
        [f_pad - f_shift, f_pad - f_shift, s - f_pad - f_shift, s - f_pad - f_shift],
        radius=int(s * 0.14),
        fill=(38, 46, 66, 255),
        outline=(92, 114, 168, 180),
        width=int(s * 0.012),
    )

    # Checkerboard micro-grid inside the back layer (symbolizing transparency)
    cell = int(s * 0.055)
    grid_x0 = f_pad - f_shift + int(s * 0.04)
    grid_y0 = f_pad - f_shift + int(s * 0.04)
    for r_i in range(4):
        for c_i in range(4):
            if (r_i + c_i) % 2 == 0:
                x0 = grid_x0 + c_i * cell
                y0 = grid_y0 + r_i * cell
                draw.rounded_rectangle(
                    [x0, y0, x0 + cell - 4, y0 + cell - 4],
                    radius=6,
                    fill=(60, 72, 102, 255),
                )

    # Front layer: precision electric cobalt-blue cutout emblem (shifted bottom-right)
    c_x0 = f_pad + f_shift
    c_y0 = f_pad + f_shift
    c_x1 = s - f_pad + f_shift
    c_y1 = s - f_pad + f_shift
    draw.rounded_rectangle(
        [c_x0, c_y0, c_x1, c_y1],
        radius=int(s * 0.14),
        fill=(79, 125, 243, 255),
        outline=(180, 206, 255, 230),
        width=int(s * 0.014),
    )

    # Inner crisp white precision aperture / diamond-cutout spark (no text)
    cx = (c_x0 + c_x1) // 2
    cy = (c_y0 + c_y1) // 2
    r_outer = int(s * 0.15)
    r_inner = int(s * 0.042)
    star_pts = [
        (cx, cy - r_outer),
        (cx + r_inner, cy - r_inner),
        (cx + r_outer, cy),
        (cx + r_inner, cy + r_inner),
        (cx, cy + r_outer),
        (cx - r_inner, cy + r_inner),
        (cx - r_outer, cy),
        (cx - r_inner, cy - r_inner),
    ]
    draw.polygon(star_pts, fill=(255, 255, 255, 250))

    # Subtle secondary accent dot
    dot_r = int(s * 0.024)
    dot_cx = cx + int(s * 0.12)
    dot_cy = cy - int(s * 0.12)
    draw.ellipse(
        [dot_cx - dot_r, dot_cy - dot_r, dot_cx + dot_r, dot_cy + dot_r],
        fill=(210, 228, 255, 235),
    )

    # Downsample with Lanczos for ultra-clean edges
    return img.resize((size, size), Image.Resampling.LANCZOS)


def main():
    base_res = Path(__file__).resolve().parents[2] / "android" / "app" / "src" / "main" / "res"
    master = draw_icon(1024)
    master_out = Path(__file__).resolve().parent / "cutora_icon_1024.png"
    master.save(master_out, "PNG")

    for folder, px in DENSITIES.items():
        out_dir = base_res / folder
        out_dir.mkdir(parents=True, exist_ok=True)
        resized = master.resize((px, px), Image.Resampling.LANCZOS)
        resized.save(out_dir / "ic_launcher.png", "PNG")
        print(f"Wrote {out_dir / 'ic_launcher.png'} ({px}x{px})")


if __name__ == "__main__":
    main()
