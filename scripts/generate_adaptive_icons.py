#!/usr/bin/env python3
"""Android Adaptive Icon ön plan görsellerini safe-zone (%66) oranıyla üretir."""

from __future__ import annotations

from pathlib import Path
from PIL import Image

ROOT_DIR = Path(__file__).resolve().parent.parent
SRC_LOGO = ROOT_DIR / "mobile_app" / "store_assets" / "logo_master_1024.png"
RES_DIR = ROOT_DIR / "mobile_app" / "android" / "app" / "src" / "main" / "res"

DENSITIES = {
    "drawable-mdpi": 108,
    "drawable-hdpi": 162,
    "drawable-xhdpi": 216,
    "drawable-xxhdpi": 324,
    "drawable-xxxhdpi": 432,
}

BG_COLOR = (6, 8, 20, 255)  # #060814 cosmic_deep_space


def main() -> None:
    src = Image.open(SRC_LOGO).convert("RGBA")
    for folder, size in DENSITIES.items():
        out_dir = RES_DIR / folder
        out_dir.mkdir(parents=True, exist_ok=True)
        canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        # Android Adaptive Icon safe-zone: ortadaki ~%70 alanda logo net görünür
        inner = round(size * 0.72)
        resized = src.resize((inner, inner), Image.Resampling.LANCZOS)

        # Köşelerdeki kare arka plan geçişini yumuşak radyal maske ile erit
        mask = Image.new("L", (inner, inner), 0)
        px = mask.load()
        half = (inner - 1) / 2.0
        for y in range(inner):
            for x in range(inner):
                dx = (x - half) / half
                dy = (y - half) / half
                r = (dx * dx + dy * dy) ** 0.5
                if r <= 0.78:
                    alpha = 255
                elif r >= 0.98:
                    alpha = 0
                else:
                    t = (0.98 - r) / 0.20
                    alpha = int(255 * (t * t * (3 - 2 * t)))
                px[x, y] = alpha

        offset = (size - inner) // 2
        canvas.paste(resized, (offset, offset), mask)
        out_path = out_dir / "ic_launcher_foreground.png"
        canvas.save(out_path, format="PNG")
        print(f"[OK] {out_path} ({size}x{size})")


if __name__ == "__main__":
    main()
