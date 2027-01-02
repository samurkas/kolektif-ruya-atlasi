#!/usr/bin/env python3
"""
Dream Bank — Master Logodan Tüm Android/iOS/Store İkon ve Splash Görsellerini Üretir.

Kaynak: mobile_app/store_assets/logo_master_1024.png
"""

from __future__ import annotations

from pathlib import Path
from PIL import Image, ImageDraw

ROOT_DIR = Path(__file__).resolve().parent.parent
SRC_LOGO = ROOT_DIR / "mobile_app" / "store_assets" / "logo_master_1024.png"
RES_DIR = ROOT_DIR / "mobile_app" / "android" / "app" / "src" / "main" / "res"
STORE_DIR = ROOT_DIR / "mobile_app" / "store_assets"
ASSET_LOGO = ROOT_DIR / "mobile_app" / "assets" / "images" / "app_logo.png"
IOS_ICON = (
    ROOT_DIR
    / "mobile_app"
    / "ios"
    / "Runner"
    / "Assets.xcassets"
    / "AppIcon.appiconset"
    / "Icon-App-1024x1024@1x.png"
)

MIPMAP_SIZES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

ADAPTIVE_DENSITIES = {
    "drawable-mdpi": 108,
    "drawable-hdpi": 162,
    "drawable-xhdpi": 216,
    "drawable-xxhdpi": 324,
    "drawable-xxxhdpi": 432,
}


def generate_adaptive_foreground(src: Image.Image, size: int) -> Image.Image:
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    inner = round(size * 0.72)
    resized = src.resize((inner, inner), Image.Resampling.LANCZOS)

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
    return canvas


def generate_rounded_splash(src: Image.Image, size: int = 512, radius: int = 112) -> Image.Image:
    resized = src.resize((size, size), Image.Resampling.LANCZOS).convert("RGBA")
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle([(0, 0), (size - 1, size - 1)], radius=radius, fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(resized, (0, 0), mask)
    return out


def main() -> None:
    if not SRC_LOGO.exists():
        raise FileNotFoundError(f"Master logo bulunamadı: {SRC_LOGO}")

    src = Image.open(SRC_LOGO).convert("RGBA")
    if src.size != (1024, 1024):
        src = src.resize((1024, 1024), Image.Resampling.LANCZOS)
        src.save(SRC_LOGO, format="PNG")
        print(f"[OK] Master logo 1024x1024 olarak güncellendi: {SRC_LOGO}")

    # Play Store 512x512 ve uygulama içi asset
    icon_512 = src.resize((512, 512), Image.Resampling.LANCZOS)
    STORE_DIR.mkdir(parents=True, exist_ok=True)
    play_store_path = STORE_DIR / "play_store_icon_512.png"
    icon_512.save(play_store_path, format="PNG")
    print(f"[OK] {play_store_path} (512x512)")

    ASSET_LOGO.parent.mkdir(parents=True, exist_ok=True)
    icon_512.save(ASSET_LOGO, format="PNG")
    print(f"[OK] {ASSET_LOGO} (512x512)")

    # Android Splash yuvarlatılmış logo (512x512, radius=112)
    splash_dir = RES_DIR / "drawable-nodpi"
    splash_dir.mkdir(parents=True, exist_ok=True)
    splash_path = splash_dir / "splash_logo.png"
    generate_rounded_splash(src, size=512, radius=112).save(splash_path, format="PNG")
    print(f"[OK] {splash_path} (512x512 rounded)")

    # Legacy Android mipmap ikonları
    for folder, sz in MIPMAP_SIZES.items():
        out_path = RES_DIR / folder / "ic_launcher.png"
        out_path.parent.mkdir(parents=True, exist_ok=True)
        src.resize((sz, sz), Image.Resampling.LANCZOS).save(out_path, format="PNG")
        print(f"[OK] {out_path} ({sz}x{sz})")

    # Android Adaptive foreground katmanları
    for folder, sz in ADAPTIVE_DENSITIES.items():
        out_path = RES_DIR / folder / "ic_launcher_foreground.png"
        out_path.parent.mkdir(parents=True, exist_ok=True)
        generate_adaptive_foreground(src, sz).save(out_path, format="PNG")
        print(f"[OK] {out_path} ({sz}x{sz})")

    # iOS 1024x1024 AppIcon
    IOS_ICON.parent.mkdir(parents=True, exist_ok=True)
    src.save(IOS_ICON, format="PNG")
    print(f"[OK] {IOS_ICON} (1024x1024)")


if __name__ == "__main__":
    main()
