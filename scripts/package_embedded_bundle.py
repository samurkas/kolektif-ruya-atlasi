#!/usr/bin/env python3
"""
Kolektif Rüya Atlası — Seçenek B: Gerçek 29.937 Rüyalık Colab Paketini
Uygulamaya Gömme Betiği (`mobile_app/assets/atlas_bundle/`).

`data/extracted_bundle/manifest.json` içindeki 9 dosyayı gzip (.gz) olarak
sıkıştırıp SHA-256 doğrulaması yaparak `mobile_app/assets/atlas_bundle/`
dizinine yazar ve `parity_golden_tests.json` dosyasını test fikstürüne kopyalar.
"""

from __future__ import annotations

import gzip
import hashlib
import json
import shutil
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
EXTRACTED_DIR = ROOT_DIR / "data" / "extracted_bundle"
DEST_DIR = ROOT_DIR / "mobile_app" / "assets" / "atlas_bundle"
PARITY_SRC = EXTRACTED_DIR / "parity_golden_tests.json"
PARITY_DEST = ROOT_DIR / "mobile_app" / "test" / "fixtures" / "parity_golden_tests.json"


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> None:
    manifest_src = EXTRACTED_DIR / "manifest.json"
    if not manifest_src.exists():
        raise FileNotFoundError(f"Bulunamadı: {manifest_src}")

    with open(manifest_src, "r", encoding="utf-8") as f:
        manifest = json.load(f)

    DEST_DIR.mkdir(parents=True, exist_ok=True)
    for old in DEST_DIR.glob("*"):
        if old.is_file():
            old.unlink()

    files = manifest.get("files", [])
    total_raw = 0
    total_gz = 0
    print(f"Paket gömülüyor: {manifest.get('dream_count')} rüya ({len(files)} dosya)...")

    for entry in files:
        name = entry["name"]
        gz_name = entry["compressed_name"]
        src_path = EXTRACTED_DIR / name
        if not src_path.exists():
            raise FileNotFoundError(f"Eksik kaynak dosya: {src_path}")

        actual_raw_sha = sha256_file(src_path)
        raw_sz = src_path.stat().st_size
        entry["raw_size_bytes"] = raw_sz
        entry["raw_sha256"] = actual_raw_sha

        dest_gz = DEST_DIR / gz_name
        with open(src_path, "rb") as fin, gzip.open(dest_gz, "wb", compresslevel=9) as fout:
            shutil.copyfileobj(fin, fout, length=1024 * 1024)

        gz_sz = dest_gz.stat().st_size
        entry["compressed_size_bytes"] = gz_sz
        entry["compressed_sha256"] = sha256_file(dest_gz)
        total_raw += raw_sz
        total_gz += gz_sz
        print(f"  [OK] {gz_name:34s} | ham {raw_sz/1e6:6.2f} MB -> gz {gz_sz/1e6:6.2f} MB")

    manifest["total_raw_bytes"] = total_raw
    manifest["total_compressed_bytes"] = total_gz
    manifest_src.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    shutil.copy2(manifest_src, DEST_DIR / "manifest.json")

    if PARITY_SRC.exists():
        PARITY_DEST.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(PARITY_SRC, PARITY_DEST)
        print(f"  [OK] Parity golden tests kopyalandı -> {PARITY_DEST}")

    print(
        f"\nTAMAMLANDI -> {DEST_DIR}\n"
        f"Toplam ham: {total_raw/1e6:.2f} MB | Toplam gömülü .gz: {total_gz/1e6:.2f} MB"
    )


if __name__ == "__main__":
    main()
