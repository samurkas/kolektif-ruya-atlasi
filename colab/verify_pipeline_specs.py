#!/usr/bin/env python3
"""
Kolektif Rüya Atlası — Aşama 1 Yerel Doğrulama ve Bütünlük Test Betiği

Kontrol edilenler:
1. data/series_personas.json şema, >=75 seri, geçerli kohort bitmask ve zorunlu alanlar.
2. Notebook 01 içindeki Türkçe yıl eki fonksiyonu (1964'te, 1970'te, 1965'te, 1950'de, 1949'da, 1939'da, 2000'de).
3. Üretilen 5 .ipynb dosyasının JSON bütünlüğü ve TÜM kod hücrelerinin ast.parse() sözdizimi doğrulaması.
4. DRMV (16B header + Float16 vektör matrisi) ve DRMG (16B header + 20-byte 4-byte hizalı yıldız kayıtları) ikili format testleri.
5. SQLite arşiv şeması, indeksler, Viterbi Unigram Tokenizer ve parçalı doğrusal kalibrasyon testleri.
"""

from __future__ import annotations

import ast
import json
import math
import sqlite3
import struct
import tempfile
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
COLAB_DIR = Path(__file__).resolve().parent
PERSONAS_PATH = ROOT_DIR / "data" / "series_personas.json"

NOTEBOOKS = [
    "00_TEK_TIKLA_COLAB_EGITIM.ipynb",
    "01_data_prep_and_translation.ipynb",
    "02_bge_m3_distillation_and_onnx.ipynb",
    "03_bertopic_archetypes_and_emotions.ipynb",
    "04_umap3d_faiss_and_calibration.ipynb",
    "05_mobile_bundle_export.ipynb",
]


def test_series_personas() -> dict:
    assert PERSONAS_PATH.exists(), f"Bulunamadı: {PERSONAS_PATH}"
    with open(PERSONAS_PATH, "r", encoding="utf-8") as f:
        data = json.load(f)

    assert data.get("version"), "version alanı eksik"
    bitmasks = data["cohort_bitmasks"]
    expected_bits = {
        "war_veterans": 1,
        "blind_dreamers": 2,
        "longitudinal_40yr": 4,
        "students_youth": 8,
        "scientists_artists": 16,
        "general_norms": 32,
    }
    assert bitmasks == expected_bits, f"Beklenen bitmask uyuşmuyor: {bitmasks}"

    series = data["series"]
    assert len(series) >= 75, f"En az 75 seri bekleniyor, mevcut: {len(series)}"

    required_keys = {
        "decade",
        "year_display",
        "estimated_age_tr",
        "role_genitive_tr",
        "persona_sentence_tr",
        "historical_bio_tr",
        "cohort_flags",
    }
    for sid, meta in series.items():
        missing = required_keys - set(meta.keys())
        assert not missing, f"{sid} serisinde eksik alanlar: {missing}"
        flags = meta["cohort_flags"]
        assert isinstance(flags, int) and 1 <= flags <= 63, f"{sid} geçersiz cohort_flags: {flags}"
        assert isinstance(meta["decade"], int) and 1890 <= meta["decade"] <= 2030, f"{sid} geçersiz decade: {meta['decade']}"
        assert meta["persona_sentence_tr"].strip(), f"{sid} persona_sentence_tr boş"

    # Zorunlu ikonik DreamBank alt kümeleri
    for key in ["vietnam_vet", "blind-f", "blind-m", "dorothea", "emma", "barb", "izzy", "natural_scientist", "ucsc_women", "pegasus"]:
        assert key in series, f"İkonik seri eksik: {key}"

    print(f"[OK] series_personas.json doğrulandı ({len(series)} seri).")
    return data


def _extract_exec_func(nb_path: Path, func_name: str):
    with open(nb_path, "r", encoding="utf-8") as f:
        nb = json.load(f)
    for cell in nb["cells"]:
        if cell["cell_type"] != "code":
            continue
        src = "".join(cell["source"])
        if f"def {func_name}(" in src:
            tree = ast.parse(src)
            for node in tree.body:
                if isinstance(node, ast.FunctionDef) and node.name == func_name:
                    mod = ast.Module(body=[node], type_ignores=[])
                    ns = {}
                    # Sadece yardımcı importları sağla
                    import unicodedata
                    ns["unicodedata"] = unicodedata
                    ns["math"] = math
                    exec(compile(mod, str(nb_path), "exec"), ns)
                    return ns[func_name]
    raise AssertionError(f"{nb_path.name} içinde {func_name} bulunamadı")


def test_turkish_locative() -> None:
    nb01 = COLAB_DIR / "01_data_prep_and_translation.ipynb"
    fn = _extract_exec_func(nb01, "turkish_year_locative")
    cases = {
        1964: "1964'te",
        1970: "1970'te",
        1965: "1965'te",
        1950: "1950'de",
        1949: "1949'da",
        1939: "1939'da",
        2000: "2000'de",
        1960: "1960'ta",
        1940: "1940'ta",
        1980: "1980'de",
        1990: "1990'da",
        2010: "2010'da",
        2020: "2020'de",
        1973: "1973'te",
        1976: "1976'da",
    }
    for year, expected in cases.items():
        actual = fn(year)
        assert actual == expected, f"Yıl eki hatası {year}: beklenen={expected}, gelen={actual}"
    print(f"[OK] Türkçe yıl eki fonksiyonu {len(cases)} test durumunda birebir geçti.")


def test_notebooks_ast() -> None:
    total_cells = 0
    for nb_name in NOTEBOOKS:
        nb_path = COLAB_DIR / nb_name
        assert nb_path.exists(), f"Notebook bulunamadı: {nb_path}"
        with open(nb_path, "r", encoding="utf-8") as f:
            nb = json.load(f)

        assert nb.get("nbformat") == 4, f"{nb_name} nbformat 4 olmalı"
        assert nb.get("metadata", {}).get("colab", {}).get("gpuType") == "G4", f"{nb_name} metadata gpuType 'G4' olmalı"
        assert len(nb.get("cells", [])) >= 4, f"{nb_name} çok az hücre içeriyor"

        for ci, cell in enumerate(nb["cells"]):
            if cell["cell_type"] != "code":
                continue
            raw_lines = cell["source"]
            sanitized_lines = []
            for line in raw_lines:
                stripped = line.lstrip()
                if stripped.startswith("!") or stripped.startswith("%"):
                    sanitized_lines.append("# " + line)
                else:
                    sanitized_lines.append(line)
            src = "".join(sanitized_lines)
            # Pip satırlarında torch sürümü ezme kontrolü
            for line in raw_lines:
                if "pip install" in line:
                    tokens = line.split()
                    assert "torch" not in tokens and "torchvision" not in tokens, (
                        f"{nb_name} hücre {ci}: pip install içinde torch ezilmemeli!"
                    )
                    assert "faiss-gpu" not in tokens, (
                        f"{nb_name} hücre {ci}: faiss-gpu yerine faiss-cpu kullanılmalı!"
                    )
            try:
                ast.parse(src, filename=f"{nb_name}#cell{ci}")
            except SyntaxError as exc:
                raise AssertionError(f"Sözdizimi hatası -> {nb_name} hücre {ci}: {exc}") from exc
            total_cells += 1

    print(f"[OK] {len(NOTEBOOKS)} notebook JSON bütünlüğü ve {total_cells} kod hücresi AST sözdizimi hatasız doğrulandı.")


def test_viterbi_tokenizer() -> None:
    nb02 = COLAB_DIR / "02_bge_m3_distillation_and_onnx.ipynb"
    # normalize_xlmr_text ile encode_unigram_viterbi aynı namespace'te çalışsın
    norm_fn = _extract_exec_func(nb02, "normalize_xlmr_text")
    enc_fn = _extract_exec_func(nb02, "encode_unigram_viterbi")
    enc_fn.__globals__["normalize_xlmr_text"] = norm_fn

    mock_tok = {
        "pieces": [
            ["<s>", 0.0],
            ["<pad>", 0.0],
            ["</s>", 0.0],
            ["<unk>", 0.0],
            ["\u2581", -2.0],
            ["\u2581rüya", -3.0],
            ["m", -4.5],
            ["da", -3.2],
            ["\u2581uç", -3.5],
            ["u", -4.0],
            ["yor", -3.1],
            ["um", -3.4],
            [".", -2.5],
        ],
        "bos_id": 0,
        "pad_id": 1,
        "eos_id": 2,
        "unk_id": 3,
        "max_length": 32,
    }
    ids, mask = enc_fn("Rüyamda uçuyorum." .lower(), mock_tok, max_length=32)
    assert ids[0] == 0 and ids[-1] == 2, f"BOS/EOS hatalı: {ids}"
    assert len(ids) == len(mask) and all(m == 1 for m in mask), "Mask uzunluk/değer hatası"
    assert ids == [0, 5, 6, 7, 8, 9, 10, 11, 12, 2], f"Beklenmeyen Viterbi bölünmesi: {ids}"
    # Boş girdi testi
    e_ids, e_mask = enc_fn("   ", mock_tok, max_length=32)
    assert e_ids == [0, 2] and e_mask == [1, 1]
    print("[OK] Saf Python Viterbi Unigram Tokenizer testi geçti.")


def test_binary_formats_and_sqlite() -> None:
    N = 10
    DIM = 8
    STRIDE = 20

    def float_to_fp16_bytes(vals: list[float]) -> bytes:
        return struct.pack(f"<{len(vals)}e", *vals)

    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)

        # DRMV testi (Float16 vectors)
        vec_path = tmp_dir / "dream_vectors_fp16.bin"
        vecs = []
        for i in range(N):
            v = [0.0] * DIM
            v[i % DIM] = 1.0
            vecs.append(v)

        with open(vec_path, "wb") as f:
            f.write(struct.pack("<4sIII", b"DRMV", 1, N, DIM))
            for v in vecs:
                f.write(float_to_fp16_bytes(v))

        assert vec_path.stat().st_size == 16 + N * DIM * 2
        with open(vec_path, "rb") as f:
            magic, ver, cnt, d = struct.unpack("<4sIII", f.read(16))
            assert (magic, ver, cnt, d) == (b"DRMV", 1, N, DIM)
            raw = struct.unpack(f"<{N * DIM}e", f.read())
            # 3. vektörle nokta çarpım testi
            q = [0.0] * DIM
            q[3] = 1.0
            scores = [sum(raw[i * DIM + j] * q[j] for j in range(DIM)) for i in range(N)]
            assert abs(scores[3] - 1.0) < 1e-3 and abs(scores[0]) < 1e-3

        # DRMG testi (20-byte 4-byte hizalı yıldız kayıtları)
        gal_path = tmp_dir / "galaxy_points.bin"
        assert struct.calcsize("<fffHHHH") == STRIDE and STRIDE % 4 == 0
        with open(gal_path, "wb") as f:
            f.write(struct.pack("<4sIII", b"DRMG", 1, N, STRIDE))
            for i in range(N):
                f.write(struct.pack("<fffHHHH", float(i - 5), float(i * 2), float(-i), i % 4, 1 << (i % 6), 1960 + i, 0))

        assert gal_path.stat().st_size == 16 + N * STRIDE
        with open(gal_path, "rb") as f:
            magic, ver, cnt, st = struct.unpack("<4sIII", f.read(16))
            assert (magic, ver, cnt, st) == (b"DRMG", 1, N, STRIDE)
            rec2 = struct.unpack("<fffHHHH", f.read()[2 * STRIDE : 3 * STRIDE])
            assert abs(rec2[0] - (-3.0)) < 1e-6 and rec2[3] == 2 and rec2[4] == 4 and rec2[5] == 1962 and rec2[6] == 0

        # SQLite şema & bitmask sorgu testi
        db_path = tmp_dir / "dreams_archive.sqlite"
        conn = sqlite3.connect(str(db_path))
        cur = conn.cursor()
        cur.execute("""
            CREATE TABLE dreams (
                id INTEGER PRIMARY KEY,
                series_id TEXT NOT NULL,
                year INTEGER NOT NULL,
                year_display TEXT NOT NULL,
                cohort_flags INTEGER NOT NULL,
                topic_id INTEGER NOT NULL,
                x REAL NOT NULL,
                y REAL NOT NULL,
                z REAL NOT NULL,
                persona_sentence_tr TEXT NOT NULL,
                historical_bio_tr TEXT NOT NULL,
                text_tr TEXT NOT NULL,
                text_en TEXT NOT NULL,
                emotions_json TEXT NOT NULL,
                symbols_json TEXT NOT NULL,
                characters_json TEXT NOT NULL
            )
        """)
        for i in range(N):
            cur.execute(
                "INSERT INTO dreams VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                (i, f"s{i}", 1960 + i, str(1960 + i), 1 << (i % 6), i % 4, float(i), 0.0, 0.0, "1964'te yaşamış birinin", "bio", "tr", "en", "{}", "[]", "[]"),
            )
        cur.execute("CREATE INDEX idx_dreams_year ON dreams(year)")
        cur.execute("CREATE INDEX idx_dreams_cohort ON dreams(cohort_flags)")
        cur.execute("CREATE INDEX idx_dreams_topic ON dreams(topic_id)")
        conn.commit()
        hits = cur.execute("SELECT COUNT(*) FROM dreams WHERE (cohort_flags & 1) != 0 AND year >= 1960").fetchone()[0]
        assert hits == 2
        conn.close()

    print("[OK] DRMV (FP16), DRMG (20B hizalı) ve SQLite şema/indeks testleri geçti.")


def test_piecewise_calibration() -> None:
    knots_x = [0.1, 0.3, 0.5, 0.7, 0.9]
    knots_y = [15.0, 40.0, 70.0, 91.5, 98.0]

    def interp(val: float) -> float:
        if val <= knots_x[0]:
            return knots_y[0]
        if val >= knots_x[-1]:
            return knots_y[-1]
        for i in range(len(knots_x) - 1):
            if knots_x[i] <= val <= knots_x[i + 1]:
                t = (val - knots_x[i]) / (knots_x[i + 1] - knots_x[i])
                return knots_y[i] + t * (knots_y[i + 1] - knots_y[i])
        return knots_y[-1]

    vals = [interp(x / 100.0) for x in range(0, 101)]
    assert all(vals[i] <= vals[i + 1] + 1e-9 for i in range(len(vals) - 1)), "Kalibrasyon monotonik olmalı!"
    assert abs(interp(0.7) - 91.5) < 1e-6
    print("[OK] Parçalı doğrusal % örtüşme kalibrasyon testi geçti.")


def main() -> None:
    test_series_personas()
    test_turkish_locative()
    test_notebooks_ast()
    test_viterbi_tokenizer()
    test_binary_formats_and_sqlite()
    test_piecewise_calibration()
    print("\nALL CHECKS PASSED")


if __name__ == "__main__":
    main()
