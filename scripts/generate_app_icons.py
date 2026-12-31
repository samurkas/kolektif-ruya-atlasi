#!/usr/bin/env python3
"""
Kolektif Rüya Atlası — Saf Python Kozmik Uygulama İkonu Üretici

Harici bağımlılık (Pillow vb.) olmadan RGBA PNG dosyalarını üretir:
  - Android mipmap-mdpi/hdpi/xhdpi/xxhdpi/xxxhdpi ic_launcher.png
  - Google Play Console 512x512 play_store_icon_512.png
  - iOS AppIcon 1024x1024 Icon-App-1024x1024@1x.png
"""

from __future__ import annotations

import math
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RES_DIR = ROOT / "mobile_app" / "android" / "app" / "src" / "main" / "res"
STORE_DIR = ROOT / "mobile_app" / "store_assets"
IOS_ICON = (
    ROOT
    / "mobile_app"
    / "ios"
    / "Runner"
    / "Assets.xcassets"
    / "AppIcon.appiconset"
    / "Icon-App-1024x1024@1x.png"
)


def _chunk(chunk_type: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(chunk_type + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + chunk_type + data + struct.pack(">I", crc)


def _write_png(path: Path, size: int, pixels: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    raw = bytearray()
    row_bytes = size * 4
    for y in range(size):
        raw.append(0)  # filter type 0
        start = y * row_bytes
        raw.extend(pixels[start : start + row_bytes])
    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    compressed = zlib.compress(bytes(raw), level=6)
    png = b"\x89PNG\r\n\x1a\n" + _chunk(b"IHDR", ihdr) + _chunk(b"IDAT", compressed) + _chunk(b"IEND", b"")
    path.write_bytes(png)


def _dist_to_segment(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> float:
    dx, dy = bx - ax, by - ay
    denom = dx * dx + dy * dy
    if denom < 1e-9:
        return math.hypot(px - ax, py - ay)
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / denom))
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


def render_cosmic_icon(size: int) -> bytes:
    buf = bytearray(size * size * 4)
    # İki ana rüya ikizi yıldızı ve yardımcı takımyıldızı düğümleri
    s1 = (0.31, 0.61)
    s2 = (0.69, 0.35)
    s3 = (0.50, 0.24)
    s4 = (0.24, 0.34)
    s5 = (0.76, 0.68)

    # Küçük arka plan yıldızları
    tiny_stars = [
        (0.16, 0.20, 0.012), (0.84, 0.18, 0.010), (0.14, 0.78, 0.011),
        (0.86, 0.80, 0.012), (0.54, 0.82, 0.010), (0.40, 0.14, 0.009),
        (0.62, 0.74, 0.009), (0.20, 0.50, 0.008), (0.80, 0.52, 0.008),
    ]

    for y in range(size):
        ny = (y + 0.5) / size
        for x in range(size):
            nx = (x + 0.5) / size
            dx0, dy0 = nx - 0.5, ny - 0.5
            r0 = math.hypot(dx0, dy0)

            # Derin uzay radyal arka plan (#060814 -> #182047)
            bg_glow = math.exp(-r0 * r0 * 5.2)
            r = 6.0 + 22.0 * bg_glow
            g = 8.0 + 28.0 * bg_glow
            b = 20.0 + 58.0 * bg_glow

            # Mor/camgöbeği bulutsu katmanı
            d_neb1 = math.hypot(nx - 0.34, ny - 0.58)
            d_neb2 = math.hypot(nx - 0.68, ny - 0.36)
            neb1 = math.exp(-d_neb1 * d_neb1 * 9.5)
            neb2 = math.exp(-d_neb2 * d_neb2 * 9.5)
            r += 58.0 * neb1 + 26.0 * neb2
            g += 32.0 * neb1 + 115.0 * neb2
            b += 135.0 * neb1 + 140.0 * neb2

            # İnce galaksi yörünge halkası
            ring_d = abs(r0 - 0.345)
            ring = math.exp(-(ring_d * ring_d) / 0.00018) * 0.42
            r += 110.0 * ring
            g += 170.0 * ring
            b += 230.0 * ring

            # Altın rüya ikizi bağı çizgisi
            seg_d = _dist_to_segment(nx, ny, s1[0], s1[1], s2[0], s2[1])
            line_glow = math.exp(-(seg_d * seg_d) / 0.00016)
            r += 245.0 * line_glow * 0.85
            g += 196.0 * line_glow * 0.85
            b += 81.0 * line_glow * 0.72

            # Yardımcı ince takımyıldızı çizgileri
            for ax, ay, bx, by in [
                (s1[0], s1[1], s4[0], s4[1]),
                (s4[0], s4[1], s3[0], s3[1]),
                (s3[0], s3[1], s2[0], s2[1]),
                (s2[0], s2[1], s5[0], s5[1]),
            ]:
                sd = _dist_to_segment(nx, ny, ax, ay, bx, by)
                lg = math.exp(-(sd * sd) / 0.00009) * 0.45
                r += 77.0 * lg
                g += 238.0 * lg
                b += 234.0 * lg

            # Ana iki rüya ikizi yıldızı (altın & camgöbeği-beyaz çekirdek)
            for (sx, sy), (cr, cg, cb), core_s in [
                (s1, (77.0, 238.0, 234.0), 0.0042),
                (s2, (245.0, 196.0, 81.0), 0.0048),
                (s3, (220.0, 235.0, 255.0), 0.0014),
                (s4, (190.0, 210.0, 255.0), 0.0012),
                (s5, (245.0, 215.0, 145.0), 0.0013),
            ]:
                d2 = (nx - sx) ** 2 + (ny - sy) ** 2
                halo = math.exp(-d2 / core_s)
                core = math.exp(-d2 / (core_s * 0.14))
                r += cr * halo * 0.75 + 255.0 * core
                g += cg * halo * 0.75 + 252.0 * core
                b += cb * halo * 0.75 + 240.0 * core

            # Küçük yıldız tozu
            for tx, ty, tr in tiny_stars:
                d2 = (nx - tx) ** 2 + (ny - ty) ** 2
                st = math.exp(-d2 / (tr * tr))
                r += 220.0 * st
                g += 230.0 * st
                b += 255.0 * st

            idx = (y * size + x) * 4
            buf[idx] = max(0, min(255, int(r)))
            buf[idx + 1] = max(0, min(255, int(g)))
            buf[idx + 2] = max(0, min(255, int(b)))
            buf[idx + 3] = 255

    return bytes(buf)


def main() -> None:
    targets = [
        (RES_DIR / "mipmap-mdpi" / "ic_launcher.png", 48),
        (RES_DIR / "mipmap-hdpi" / "ic_launcher.png", 72),
        (RES_DIR / "mipmap-xhdpi" / "ic_launcher.png", 96),
        (RES_DIR / "mipmap-xxhdpi" / "ic_launcher.png", 144),
        (RES_DIR / "mipmap-xxxhdpi" / "ic_launcher.png", 192),
        (STORE_DIR / "play_store_icon_512.png", 512),
        (IOS_ICON, 1024),
    ]
    for path, sz in targets:
        px = render_cosmic_icon(sz)
        _write_png(path, sz, px)
        print(f"[OK] İkon üretildi: {path} ({sz}x{sz})")


if __name__ == "__main__":
    main()
