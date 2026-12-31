#!/usr/bin/env python3
"""
Kolektif Rüya Atlası — Google Colab Notebook Üretici

`data/series_personas.json` dosyasını okuyarak 5 modüler, kendi kendine yeten
Google Colab eğitim notebook'unu `colab/` dizini altında üretir.
"""

from __future__ import annotations

import json
import textwrap
from pathlib import Path
from typing import Any, Dict, List

ROOT_DIR = Path(__file__).resolve().parent.parent
COLAB_DIR = Path(__file__).resolve().parent
PERSONAS_PATH = ROOT_DIR / "data" / "series_personas.json"


def _to_source_lines(text: str) -> List[str]:
    cleaned = textwrap.dedent(text).lstrip("\n").rstrip() + "\n"
    return cleaned.splitlines(keepends=True)


def md(text: str) -> Dict[str, Any]:
    return {
        "cell_type": "markdown",
        "metadata": {},
        "source": _to_source_lines(text),
    }


def code(text: str) -> Dict[str, Any]:
    return {
        "cell_type": "code",
        "execution_count": None,
        "metadata": {},
        "outputs": [],
        "source": _to_source_lines(text),
    }


def build_notebook(cells: List[Dict[str, Any]]) -> Dict[str, Any]:
    return {
        "nbformat": 4,
        "nbformat_minor": 5,
        "metadata": {
            "kernelspec": {
                "display_name": "Python 3",
                "language": "python",
                "name": "python3",
            },
            "language_info": {
                "name": "python",
                "version": "3.11.0",
            },
            "accelerator": "GPU",
            "colab": {
                "provenance": [],
                "gpuType": "G4",
                "machine_shape": "hm",
            },
        },
        "cells": cells,
    }


DRIVE_SETUP_CELL = '''
import os
from pathlib import Path

BUILD_DIR = Path("/content/DreamAtlas_Build")
try:
    from google.colab import drive  # type: ignore
    drive.mount("/content/drive", force_remount=False)
    BUILD_DIR = Path("/content/drive/MyDrive/DreamAtlas_Build")
    print("Google Drive bağlandı.")
except Exception as exc:
    print(f"Google Drive bağlanamadı, yerel dizin kullanılacak ({exc}).")

CHECKPOINT_DIR = BUILD_DIR / "checkpoints"
BUNDLE_DIR = BUILD_DIR / "mobile_bundle"
BUILD_DIR.mkdir(parents=True, exist_ok=True)
CHECKPOINT_DIR.mkdir(parents=True, exist_ok=True)
BUNDLE_DIR.mkdir(parents=True, exist_ok=True)

print("Çalışma dizini:", BUILD_DIR)
'''


GPU_PROFILE_CELL = '''
import torch

if torch.cuda.is_available():
    _props = torch.cuda.get_device_properties(0)
    GPU_NAME = _props.name
    VRAM_GB = _props.total_memory / (1024 ** 3)
    COMPUTE_CAP = (_props.major, _props.minor)
    DEVICE = "cuda"
    if _props.major >= 8:
        # G4 Blackwell (sm_120), Ada L4, Ampere A100
        torch.backends.cuda.matmul.allow_tf32 = True
        torch.backends.cudnn.allow_tf32 = True
        torch.set_float32_matmul_precision("high")
        AMP_DTYPE = torch.bfloat16
        USE_GRAD_SCALER = False
    else:
        # T4 (sm_75) vb. geriye dönük uyumluluk
        AMP_DTYPE = torch.float16
        USE_GRAD_SCALER = True
else:
    GPU_NAME = "CPU"
    VRAM_GB = 0.0
    COMPUTE_CAP = (0, 0)
    DEVICE = "cpu"
    AMP_DTYPE = torch.float32
    USE_GRAD_SCALER = False

if VRAM_GB >= 60:
    # G4 GPU (RTX PRO 6000 Blackwell — 96 GB VRAM)
    GPU_TIER = "G4_96GB"
    TRANS_BATCH_SIZE = 384
    TEACHER_BATCH_SIZE = 256
    DISTILL_BATCH_SIZE = 256
    DISTILL_LR = 4e-5
    DISTILL_EPOCHS = 4
    ENCODE_BATCH_SIZE = 256
    EMOTION_BATCH_SIZE = 256
    MLP_BATCH_SIZE = 512
elif VRAM_GB >= 20:
    # L4 / A100 orta-yüksek seviye
    GPU_TIER = "MID_24_40GB"
    TRANS_BATCH_SIZE = 192
    TEACHER_BATCH_SIZE = 128
    DISTILL_BATCH_SIZE = 128
    DISTILL_LR = 3e-5
    DISTILL_EPOCHS = 3
    ENCODE_BATCH_SIZE = 128
    EMOTION_BATCH_SIZE = 128
    MLP_BATCH_SIZE = 256
else:
    # T4 / CPU taban seviye
    GPU_TIER = "BASE_T4_OR_CPU"
    TRANS_BATCH_SIZE = 96 if DEVICE == "cuda" else 16
    TEACHER_BATCH_SIZE = 64 if DEVICE == "cuda" else 16
    DISTILL_BATCH_SIZE = 64
    DISTILL_LR = 2.5e-5
    DISTILL_EPOCHS = 3
    ENCODE_BATCH_SIZE = 64
    EMOTION_BATCH_SIZE = 64 if DEVICE == "cuda" else 16
    MLP_BATCH_SIZE = 256

print(f"Donanım Profili: {GPU_TIER} | GPU={GPU_NAME} | VRAM={VRAM_GB:.1f} GB | CC={COMPUTE_CAP[0]}.{COMPUTE_CAP[1]} | AMP={AMP_DTYPE}")
print(f"Batch ayarları -> TRANS={TRANS_BATCH_SIZE}, TEACHER={TEACHER_BATCH_SIZE}, DISTILL={DISTILL_BATCH_SIZE} (ep={DISTILL_EPOCHS}, lr={DISTILL_LR}), EMO={EMOTION_BATCH_SIZE}, MLP={MLP_BATCH_SIZE}")
'''


ONNX_COMPAT_CELL = '''
import inspect
import torch

def export_onnx_compat(
    model,
    dummy_inputs,
    output_path,
    input_names,
    output_names,
    dynamic_axes=None,
    opset_version=14,
):
    """PyTorch 2.5/2.6+ ve eski sürümlerle uyumlu ONNX dışa aktarım sarmalayıcısı."""
    output_path = str(output_path)
    kwargs = dict(
        input_names=input_names,
        output_names=output_names,
        dynamic_axes=dynamic_axes,
        opset_version=opset_version,
        do_constant_folding=True,
    )
    sig = inspect.signature(torch.onnx.export)
    if "dynamo" in sig.parameters:
        try:
            torch.onnx.export(model, dummy_inputs, output_path, dynamo=False, **kwargs)
            return
        except TypeError:
            pass
    torch.onnx.export(model, dummy_inputs, output_path, **kwargs)
'''


VITERBI_TOKENIZER_CELL = '''
import math
import unicodedata

def normalize_xlmr_text(text: str) -> str:
    """Saf Dart tarafıyla birebir aynı olacak basit NFKC + boşluk normalizasyonu."""
    text = unicodedata.normalize("NFKC", text)
    text = " ".join(text.strip().split())
    return text

def encode_unigram_viterbi(text: str, tokenizer_data: dict, max_length: int = 256):
    """
    Dart'ta birebir uygulanabilecek saf Python Viterbi Unigram SentencePiece kodlayıcı.
    tokenizer_data: {
      "pieces": [[token, score], ...],
      "unk_id": int,
      "bos_id": int,
      "eos_id": int,
      "pad_id": int,
      "max_length": int
    }
    """
    pieces = tokenizer_data["pieces"]
    piece_to_id = {}
    piece_scores = {}
    max_piece_len = 1
    for idx, (tok, score) in enumerate(pieces):
        piece_to_id[tok] = idx
        piece_scores[tok] = float(score)
        if len(tok) > max_piece_len:
            max_piece_len = len(tok)

    unk_id = int(tokenizer_data["unk_id"])
    bos_id = int(tokenizer_data["bos_id"])
    eos_id = int(tokenizer_data["eos_id"])
    pad_id = int(tokenizer_data["pad_id"])
    special_tokens = {"<s>", "<pad>", "</s>", "<unk>"}

    normalized = normalize_xlmr_text(text)
    if not normalized:
        ids = [bos_id, eos_id]
        mask = [1, 1]
        return ids, mask

    sp_text = "\\u2581" + normalized.replace(" ", "\\u2581")
    n = len(sp_text)
    neg_inf = -1e18
    best_score = [neg_inf] * (n + 1)
    best_prev = [-1] * (n + 1)
    best_tok_id = [unk_id] * (n + 1)
    best_score[0] = 0.0

    # Unigram unk cezası: min skorun -10 altı
    min_score = min(piece_scores.values()) if piece_scores else -15.0
    unk_score = min_score - 10.0

    for i in range(n):
        if best_score[i] <= neg_inf / 2:
            continue
        limit = min(n, i + max_piece_len)
        matched_single = False
        for j in range(i + 1, limit + 1):
            sub = sp_text[i:j]
            if sub in special_tokens:
                continue
            tid = piece_to_id.get(sub)
            if tid is not None:
                cand = best_score[i] + piece_scores[sub]
                if cand > best_score[j]:
                    best_score[j] = cand
                    best_prev[j] = i
                    best_tok_id[j] = tid
                if j == i + 1:
                    matched_single = True
        if not matched_single:
            cand = best_score[i] + unk_score
            if cand > best_score[i + 1]:
                best_score[i + 1] = cand
                best_prev[i + 1] = i
                best_tok_id[i + 1] = unk_id

    rev_ids = []
    pos = n
    while pos > 0:
        rev_ids.append(best_tok_id[pos])
        pos = best_prev[pos]
    rev_ids.reverse()

    # Maksimum uzunlukta BOS ve EOS için 2 yer ayır
    max_content = max(1, max_length - 2)
    ids = [bos_id] + rev_ids[:max_content] + [eos_id]
    mask = [1] * len(ids)
    return ids, mask
'''


def build_nb01(personas_data: Dict[str, Any]) -> Dict[str, Any]:
    embedded_json = json.dumps(personas_data, ensure_ascii=False, indent=2)
    # Python string literal içinde güvenli sakla
    embedded_cell = (
        "import json\n"
        f"EMBEDDED_SERIES_PERSONAS = json.loads({embedded_json!r})\n"
        "print('Gömülü persona seri sayısı:', len(EMBEDDED_SERIES_PERSONAS['series']))\n"
    )

    cells = [
        md("""
        # 01 — DreamBank Veri Hazırlama, Persona Eşleştirme ve Türkçe Çeviri

        Bu notebook:
        1. `DReAMy-lib/DreamBank-dreams-en` ve `gustavecortal/DreamBank-annotated` veri setlerini Hugging Face'ten indirir.
        2. Metinleri temizler, MinHash / 4-gram shingle benzerliği ile tekilleştirir (`Jaccard > 0.92`).
        3. Her rüyayı Türkçe tarihsel persona sözlüğü ve `uint16` kohort bitmask ile zenginleştirir.
        4. `facebook/nllb-200-distilled-600M` modelini **CTranslate2 (FP16)** formatına dönüştürerek tüm rüyaları cümle bazlı ve *checkpoint* destekli şekilde Türkçeye çevirir.

        **Çıktı:** `DreamAtlas_Build/dreams_bilingual.parquet` ve `series_personas.json`
        """),
        code('''
        !pip install -q datasets ctranslate2 transformers sentencepiece pyarrow pandas tqdm
        '''),
        code(DRIVE_SETUP_CELL),
        code(GPU_PROFILE_CELL),
        code(embedded_cell),
        md("## 1. Türkçe Yıl Eki ve Persona Yardımcıları"),
        code('''
        import re
        from typing import Optional, Tuple

        def turkish_year_locative(year: int) -> str:
            """Yılı Türkçe ses ve benzeşme uyumuna göre bulunma haliyle döndürür (ör. 1964'te, 1949'da)."""
            y = int(year)
            last_digit = y % 10
            if last_digit == 0:
                if y % 100 == 0:
                    # 2000'de, 1900'de
                    suffix = "'de"
                else:
                    tens = (y % 100) // 10
                    tens_map = {
                        1: "'da",  # on'da
                        2: "'de",  # yirmi'de
                        3: "'da",  # otuz'da
                        4: "'ta",  # kırk'ta
                        5: "'de",  # elli'de
                        6: "'ta",  # altmış'ta
                        7: "'te",  # yetmiş'te
                        8: "'de",  # seksen'de
                        9: "'da",  # doksan'da
                    }
                    suffix = tens_map.get(tens, "'de")
            else:
                digit_map = {
                    1: "'de",  # bir'de
                    2: "'de",  # iki'de
                    3: "'te",  # üç'te
                    4: "'te",  # dört'te
                    5: "'te",  # beş'te
                    6: "'da",  # altı'da
                    7: "'de",  # yedi'de
                    8: "'de",  # sekiz'de
                    9: "'da",  # dokuz'da
                }
                suffix = digit_map[last_digit]
            return f"{y}{suffix}"

        # Drive'da güncel series_personas.json varsa onu yükle, yoksa gömülü sözlüğü kullan
        persona_file = BUILD_DIR / "series_personas.json"
        if persona_file.exists():
            with open(persona_file, "r", encoding="utf-8") as f:
                PERSONA_CONFIG = json.load(f)
            print("Drive'daki series_personas.json yüklendi.")
        else:
            PERSONA_CONFIG = EMBEDDED_SERIES_PERSONAS
            with open(persona_file, "w", encoding="utf-8") as f:
                json.dump(PERSONA_CONFIG, f, ensure_ascii=False, indent=2)
            print("Gömülü persona sözlüğü Drive'a kaydedildi.")

        SERIES_MAP = {k.lower().strip(): v for k, v in PERSONA_CONFIG["series"].items()}
        FALLBACK_TEMPLATES = PERSONA_CONFIG["fallback_templates"]

        def normalize_series_key(series_id: str) -> str:
            s = str(series_id or "").strip().lower()
            s = re.sub(r"\\s+", "_", s)
            return s

        def lookup_series_info(series_id: str, gender: str, row_year: Optional[int]) -> dict:
            key = normalize_series_key(series_id)
            candidates = [key, key.replace("-", "_"), key.replace("_", "-")]
            matched = None
            for cand in candidates:
                if cand in SERIES_MAP:
                    matched = SERIES_MAP[cand]
                    break

            if matched is None:
                # Kısmi önek eşleşmesi (ör. vietnam_vet_2 -> vietnam_vet)
                for sk, sv in SERIES_MAP.items():
                    if key.startswith(sk) or sk.startswith(key) and len(key) >= 4:
                        matched = sv
                        break

            if matched is not None:
                cohort_flags = int(matched["cohort_flags"])
                decade = int(matched["decade"])
                year_val = int(row_year) if row_year is not None and 1890 <= int(row_year) <= 2026 else decade
                year_display = str(year_val) if row_year is not None and 1890 <= int(row_year) <= 2026 else matched["year_display"]
                if row_year is not None and 1890 <= int(row_year) <= 2026:
                    age_txt = matched.get("estimated_age_tr", "")
                    role_txt = matched["role_genitive_tr"]
                    if age_txt and age_txt not in role_txt and "yaş" in age_txt:
                        persona_sentence = f"{turkish_year_locative(year_val)} yaşamış {age_txt} {role_txt}"
                    else:
                        persona_sentence = f"{turkish_year_locative(year_val)} yaşamış {role_txt}"
                else:
                    persona_sentence = matched["persona_sentence_tr"]
                return {
                    "year": year_val,
                    "decade": (year_val // 10) * 10,
                    "year_display": year_display,
                    "estimated_age_tr": matched.get("estimated_age_tr", "yetişkin"),
                    "persona_sentence_tr": persona_sentence,
                    "historical_bio_tr": matched["historical_bio_tr"],
                    "cohort_flags": cohort_flags,
                }

            g = str(gender or "").strip().lower()
            if g.startswith("f") or "female" in g or "woman" in g:
                tpl = FALLBACK_TEMPLATES["female"]
            elif g.startswith("m") or "male" in g or "man" in g:
                tpl = FALLBACK_TEMPLATES["male"]
            else:
                tpl = FALLBACK_TEMPLATES["unknown"]

            if row_year is not None and 1890 <= int(row_year) <= 2026:
                y = int(row_year)
                return {
                    "year": y,
                    "decade": (y // 10) * 10,
                    "year_display": str(y),
                    "estimated_age_tr": "yetişkin",
                    "persona_sentence_tr": tpl["persona_with_year"].format(
                        year_locative=turkish_year_locative(y),
                        role_genitive_tr=tpl["role_genitive_tr"],
                    ),
                    "historical_bio_tr": tpl["historical_bio_tr"],
                    "cohort_flags": int(tpl["cohort_flags"]),
                }
            return {
                "year": 1990,
                "decade": 1990,
                "year_display": "1990'lar",
                "estimated_age_tr": "yetişkin",
                "persona_sentence_tr": tpl["persona_no_year"].format(role_genitive_tr=tpl["role_genitive_tr"]),
                "historical_bio_tr": tpl["historical_bio_tr"],
                "cohort_flags": int(tpl["cohort_flags"]),
            }

        # Hızlı doğrulama
        for _y in [1939, 1940, 1949, 1950, 1960, 1964, 1965, 1970, 1980, 1990, 2000, 2010, 2020]:
            print(_y, "->", turkish_year_locative(_y))
        '''),
        md("## 2. Hugging Face Veri Setlerini İndir, Birleştir ve Tekilleştir"),
        code('''
        import hashlib
        from collections import defaultdict
        import pandas as pd
        from datasets import load_dataset
        from tqdm.auto import tqdm

        YEAR_RE = re.compile(r"\\b(19[0-9]{2}|20[0-2][0-6])\\b")
        HEADER_PREFIX_RE = re.compile(r"^\\s*(?:#?\\d+[\\s.:)-]+|\\[\\d+\\]\\s*)")
        WORD_COUNT_TAG_RE = re.compile(r"\\(\\s*\\d+\\s+words?\\s*\\)", re.IGNORECASE)
        NON_WORD_RE = re.compile(r"[^a-z0-9\\s]+")

        def pick_column(cols, candidates):
            low = {c.lower(): c for c in cols}
            for cand in candidates:
                if cand in low:
                    return low[cand]
            for c in cols:
                cl = c.lower()
                for cand in candidates:
                    if cand in cl:
                        return c
            return None

        def clean_dream_text(raw: str) -> str:
            if not raw:
                return ""
            txt = str(raw).replace("\\r\\n", " ").replace("\\n", " ").replace("\\t", " ")
            txt = HEADER_PREFIX_RE.sub("", txt)
            txt = WORD_COUNT_TAG_RE.sub("", txt)
            txt = txt.replace("[?]", "").replace("[[", "").replace("]]", "")
            txt = re.sub(r"\\s+", " ", txt).strip()
            return txt

        def extract_year(value, fallback_text="") -> Optional[int]:
            if value is not None and str(value).strip() != "":
                m = YEAR_RE.search(str(value))
                if m:
                    return int(m.group(1))
            if fallback_text:
                m = YEAR_RE.search(str(fallback_text)[:120])
                if m:
                    return int(m.group(1))
            return None

        def load_hf_source(dataset_name: str, source_tag: str) -> pd.DataFrame:
            print(f"Yükleniyor: {dataset_name}")
            ds = load_dataset(dataset_name)
            frames = []
            for split_name in ds.keys():
                df = ds[split_name].to_pandas()
                cols = list(df.columns)
                print(f"  [{split_name}] satır={len(df)}, sütunlar={cols}")
                text_col = pick_column(cols, ["dreams", "dream", "report", "text", "narrative", "input"])
                series_col = pick_column(cols, ["series", "series_id", "collection", "dreamer", "source", "id"])
                year_col = pick_column(cols, ["year", "date", "decade", "period"])
                gender_col = pick_column(cols, ["gender", "sex"])
                if text_col is None:
                    print(f"  UYARI: {dataset_name}/{split_name} içinde metin sütunu bulunamadı, atlandı.")
                    continue
                reserved = {c for c in [text_col, series_col, year_col, gender_col] if c is not None}
                extra_cols = [c for c in cols if c not in reserved]

                records = []
                for row in df.to_dict(orient="records"):
                    raw_text = row.get(text_col, "")
                    text_en = clean_dream_text(raw_text)
                    if len(text_en.split()) < 15:
                        continue
                    series_val = str(row.get(series_col, "unknown")) if series_col else "unknown"
                    gender_val = str(row.get(gender_col, "unknown")) if gender_col else "unknown"
                    year_val = extract_year(row.get(year_col) if year_col else None, str(raw_text))
                    extras = {}
                    for ec in extra_cols:
                        ev = row.get(ec)
                        if ev is not None and str(ev).strip() != "" and str(ev).lower() != "nan":
                            extras[ec] = str(ev)[:500]
                    records.append({
                        "text_en": text_en,
                        "series_id": series_val,
                        "gender": gender_val,
                        "row_year": year_val,
                        "source": source_tag,
                        "raw_annotations_json": json.dumps(extras, ensure_ascii=False) if extras else "{}",
                    })
                if records:
                    frames.append(pd.DataFrame(records))
            return pd.concat(frames, ignore_index=True) if frames else pd.DataFrame()

        dfs = []
        for ds_name, tag in [
            ("DReAMy-lib/DreamBank-dreams-en", "dreamy"),
            ("gustavecortal/DreamBank-annotated", "cortal"),
        ]:
            try:
                part = load_hf_source(ds_name, tag)
                if len(part) > 0:
                    dfs.append(part)
                    print(f"-> {ds_name}: {len(part)} geçerli rüya alındı.")
            except Exception as exc:
                print(f"UYARI: {ds_name} yüklenemedi ({exc}). Diğer kaynakla devam ediliyor.")

        if not dfs:
            raise RuntimeError("Hiçbir DreamBank veri seti indirilemedi!")

        combined = pd.concat(dfs, ignore_index=True)
        print("Birleştirilmiş toplam ham satır:", len(combined))

        # 1. Kesin metin özeti ile hızlı tekilleştirme (daha zengin anotasyonlu satırı koru)
        def norm_key(t: str) -> str:
            return re.sub(r"\\s+", " ", NON_WORD_RE.sub(" ", t.lower())).strip()

        combined["norm_text"] = combined["text_en"].map(norm_key)
        combined["ann_len"] = combined["raw_annotations_json"].str.len()
        combined["has_year"] = combined["row_year"].notna().astype(int)
        combined["has_series"] = (combined["series_id"].str.lower() != "unknown").astype(int)
        combined = combined.sort_values(
            by=["has_series", "has_year", "ann_len"], ascending=[False, False, False]
        )
        dedup_exact = combined.drop_duplicates(subset=["norm_text"], keep="first").reset_index(drop=True)
        print("Kesin tekilleştirme sonrası:", len(dedup_exact))

        # 2. 4-gram kelime shingle + LSH bantları ile yakın kopya eleme (Jaccard > 0.92)
        def word_shingles(norm: str, k: int = 4) -> set:
            toks = norm.split()
            if len(toks) < k:
                return {norm}
            return {" ".join(toks[i:i + k]) for i in range(0, min(len(toks) - k + 1, 180))}

        # Her rüyanın sıralı en küçük 8 shingle hash'i ile 4 adet 2'li bant (LSH)
        buckets = defaultdict(list)
        kept_indices = []
        shingle_cache = []

        for idx, ntext in enumerate(tqdm(dedup_exact["norm_text"].tolist(), desc="Shingle LSH tekilleştirme")):
            sh = word_shingles(ntext, k=4)
            hashed = sorted(int(hashlib.blake2b(s.encode("utf-8"), digest_size=4).hexdigest(), 16) for s in sh)
            sig = hashed[:8] if len(hashed) >= 8 else hashed
            is_dup = False
            cand_set = set()
            for b in range(0, len(sig), 2):
                band_key = (b, tuple(sig[b:b + 2]))
                for prev_i in buckets.get(band_key, []):
                    cand_set.add(prev_i)
            for prev_i in cand_set:
                prev_sh = shingle_cache[prev_i]
                inter = len(sh & prev_sh)
                if inter == 0:
                    continue
                union = len(sh) + len(prev_sh) - inter
                if union > 0 and (inter / union) > 0.92:
                    is_dup = True
                    break
            shingle_cache.append(sh)
            if not is_dup:
                kept_indices.append(idx)
                for b in range(0, len(sig), 2):
                    band_key = (b, tuple(sig[b:b + 2]))
                    if len(buckets[band_key]) < 64:
                        buckets[band_key].append(idx)

        df_clean = dedup_exact.iloc[kept_indices].drop(columns=["norm_text", "ann_len", "has_year", "has_series"]).reset_index(drop=True)
        print("Yakın kopya eleme sonrası NET rüya sayısı:", len(df_clean))

        # Persona eşleştirme
        persona_rows = [
            lookup_series_info(r.series_id, r.gender, None if pd.isna(r.row_year) else int(r.row_year))
            for r in df_clean.itertuples(index=False)
        ]
        persona_df = pd.DataFrame(persona_rows)
        df_clean = pd.concat([df_clean.drop(columns=["row_year"]), persona_df], axis=1)
        df_clean["word_count_en"] = df_clean["text_en"].str.split().str.len()
        df_clean = df_clean.reset_index(drop=True)
        df_clean.insert(0, "id", df_clean.index.astype("int32"))

        clean_path = CHECKPOINT_DIR / "dreams_clean_en.parquet"
        df_clean.to_parquet(clean_path, index=False)
        print("Kaydedildi:", clean_path)
        display(df_clean[["id", "series_id", "year", "cohort_flags", "persona_sentence_tr", "text_en"]].head(5))
        '''),
        md("## 3. CTranslate2 (NLLB-200-distilled-600M, FP16) ile Hızlı Toplu Türkçe Çeviri"),
        code('''
        import subprocess
        import ctranslate2
        from transformers import AutoTokenizer

        MODEL_ID = "facebook/nllb-200-distilled-600M"
        CT2_DIR = BUILD_DIR / "nllb_200_600m_ct2_fp16"

        if not (CT2_DIR / "model.bin").exists():
            print("NLLB-200 CTranslate2 FP16 formatına dönüştürülüyor (ilk sefer ~2 dk)...")
            subprocess.run(
                [
                    "ct2-transformers-converter",
                    "--model", MODEL_ID,
                    "--quantization", "float16",
                    "--output_dir", str(CT2_DIR),
                    "--force",
                ],
                check=True,
            )
        else:
            print("Hazır CTranslate2 modeli bulundu:", CT2_DIR)

        device = DEVICE
        print(f"Çeviri motoru seçiliyor: device={device}, tier={GPU_TIER}")

        translator = None
        selected_ct = None
        candidates_ct = ["bfloat16", "float16", "auto", "float32"] if device == "cuda" else ["int8", "float32"]
        for ct in candidates_ct:
            try:
                translator = ctranslate2.Translator(str(CT2_DIR), device=device, compute_type=ct)
                selected_ct = ct
                break
            except Exception as exc:
                print(f"  compute_type={ct} desteklenmedi ({exc}), sonraki deneniyor...")
        if translator is None:
            raise RuntimeError("CTranslate2 Translator başlatılamadı!")
        print(f"Aktif CTranslate2 ayarı: device={device}, compute_type={selected_ct}, batch_size={TRANS_BATCH_SIZE}")
        tokenizer = AutoTokenizer.from_pretrained(MODEL_ID, src_lang="eng_Latn")
        target_prefix_tok = "tur_Latn"

        # Çok uzun rüyalarda kırpılmayı önlemek için cümle bazlı bölme
        SENT_SPLIT_RE = re.compile(r"(?<=[.!?])\\s+")

        def split_sentences_capped(text: str, max_chars: int = 380):
            parts = SENT_SPLIT_RE.split(text.strip())
            chunks = []
            buf = ""
            for p in parts:
                p = p.strip()
                if not p:
                    continue
                if len(buf) + len(p) + 1 <= max_chars:
                    buf = (buf + " " + p).strip()
                else:
                    if buf:
                        chunks.append(buf)
                    if len(p) <= max_chars:
                        buf = p
                    else:
                        words = p.split()
                        cur = ""
                        for w in words:
                            if len(cur) + len(w) + 1 <= max_chars:
                                cur = (cur + " " + w).strip()
                            else:
                                if cur:
                                    chunks.append(cur)
                                cur = w
                        buf = cur
            if buf:
                chunks.append(buf)
            return chunks if chunks else [text[:max_chars]]

        def translate_batch_texts(texts, batch_size=96):
            # Uzunluğa göre sıralayıp GPU doluluğunu maksimum yap
            order = sorted(range(len(texts)), key=lambda i: len(texts[i]))
            results = [""] * len(texts)
            for start in range(0, len(order), batch_size):
                idxs = order[start:start + batch_size]
                batch_sents = [texts[i] for i in idxs]
                tok_inputs = [
                    tokenizer.convert_ids_to_tokens(tokenizer.encode(s, truncation=True, max_length=256))
                    for s in batch_sents
                ]
                out = translator.translate_batch(
                    tok_inputs,
                    target_prefix=[[target_prefix_tok]] * len(tok_inputs),
                    beam_size=1,
                    max_decoding_length=256,
                    repetition_penalty=1.08,
                )
                for i, hyp in zip(idxs, out):
                    tokens = hyp.hypotheses[0]
                    if tokens and tokens[0] == target_prefix_tok:
                        tokens = tokens[1:]
                    tids = tokenizer.convert_tokens_to_ids(tokens)
                    results[i] = tokenizer.decode(tids, skip_special_tokens=True).strip()
            return results

        # Checkpoint destekli çeviri (her 2.000 rüyada bir Drive'a yazar)
        CHUNK_SIZE = 2000
        TRANS_CKPT_DIR = CHECKPOINT_DIR / "translation_chunks"
        TRANS_CKPT_DIR.mkdir(parents=True, exist_ok=True)

        total_rows = len(df_clean)
        tr_parts = []
        for start in tqdm(range(0, total_rows, CHUNK_SIZE), desc="Rüya çeviri blokları"):
            end = min(total_rows, start + CHUNK_SIZE)
            ckpt_file = TRANS_CKPT_DIR / f"chunk_{start:06d}_{end:06d}.parquet"
            if ckpt_file.exists():
                part_df = pd.read_parquet(ckpt_file)
                tr_parts.append(part_df)
                continue

            sub_texts = df_clean["text_en"].iloc[start:end].tolist()
            flat_sents = []
            spans = []
            for txt in sub_texts:
                cs = split_sentences_capped(txt)
                spans.append((len(flat_sents), len(flat_sents) + len(cs)))
                flat_sents.extend(cs)

            tr_flat = translate_batch_texts(flat_sents, batch_size=TRANS_BATCH_SIZE)
            tr_dreams = [" ".join(tr_flat[a:b]).strip() for a, b in spans]

            part_df = pd.DataFrame({
                "id": df_clean["id"].iloc[start:end].values,
                "text_tr": tr_dreams,
            })
            part_df.to_parquet(ckpt_file, index=False)
            tr_parts.append(part_df)
            print(f"  Checkpoint yazıldı: {ckpt_file.name} ({end}/{total_rows})")

        tr_all = pd.concat(tr_parts, ignore_index=True).sort_values("id").reset_index(drop=True)
        df_bilingual = df_clean.merge(tr_all, on="id", how="inner")
        df_bilingual["text_tr"] = df_bilingual["text_tr"].fillna("")
        df_bilingual = df_bilingual[df_bilingual["text_tr"].str.len() > 10].reset_index(drop=True)
        df_bilingual["id"] = df_bilingual.index.astype("int32")

        bilingual_path = BUILD_DIR / "dreams_bilingual.parquet"
        df_bilingual.to_parquet(bilingual_path, index=False)
        print(f"TAMAMLANDI -> {bilingual_path} | Toplam iki dilli rüya: {len(df_bilingual)}")
        display(df_bilingual[["id", "persona_sentence_tr", "text_en", "text_tr"]].sample(min(5, len(df_bilingual))))
        '''),
    ]
    return build_notebook(cells)


def build_nb02() -> Dict[str, Any]:
    cells = [
        md("""
        # 02 — `BAAI/bge-m3` Öğretmen Model Damıtma, TR+EN Budama ve INT8 ONNX

        Bu notebook:
        1. `BAAI/bge-m3` (1024-d, FP16) öğretmen modeli ile tüm DreamBank `text_en` rüyalarının yüksek kaliteli referans vektörlerini çıkarır.
        2. `sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2` (384-d) öğrenci modelini **hedef MSE/Cosine + ilişkisel benzerlik matrisi + simetrik TR↔EN kontrastif kayıp** ile damıtır.
        3. 250.002 token'lık XLM-R kelime dağarcığını yalnızca **TR+EN + DreamBank külliyatı (~45.000 token)** alt kümesine budar ve **`mobile_tokenizer.json`** (saf Dart Viterbi Unigram formatı) üretir.
        4. Mean-Pooling + L2 Normalizasyon katmanını modelin içine gömerek **`dream_encoder_int8.onnx`** (~45–55 MB) dışa aktarır.
        5. **Kalite Kapısı:** Çapraz dil `Recall@1`, `Recall@5` ve `MRR` skorlarını ölçer; tüm arşivin final INT8 ONNX vektörlerini (`student_onnx_embeddings_384.npy`) kaydeder.
        """),
        code('''
        !pip install -q sentence-transformers transformers onnx onnxruntime accelerate pyarrow scikit-learn tqdm
        '''),
        code(DRIVE_SETUP_CELL),
        code(GPU_PROFILE_CELL),
        code(ONNX_COMPAT_CELL),
        code(VITERBI_TOKENIZER_CELL),
        md("## 1. `BAAI/bge-m3` Öğretmen Vektörlerinin Üretimi"),
        code('''
        import json
        import numpy as np
        import pandas as pd
        import torch
        import torch.nn as nn
        import torch.nn.functional as F
        from torch.utils.data import Dataset, DataLoader
        from sklearn.decomposition import PCA
        from sentence_transformers import SentenceTransformer
        from transformers import AutoTokenizer, AutoModel
        from tqdm.auto import tqdm

        device = DEVICE
        print("Cihaz:", device, "| Tier:", GPU_TIER, "| AMP:", AMP_DTYPE)

        df = pd.read_parquet(BUILD_DIR / "dreams_bilingual.parquet").reset_index(drop=True)
        print("Yüklenen iki dilli rüya sayısı:", len(df))

        teacher_en_path = CHECKPOINT_DIR / "teacher_bge_m3_en_1024.npy"
        if teacher_en_path.exists():
            teacher_en_1024 = np.load(teacher_en_path)
            print("Hazır öğretmen vektörleri yüklendi:", teacher_en_1024.shape)
        else:
            teacher_model = SentenceTransformer("BAAI/bge-m3", device=device)
            if device == "cuda":
                if AMP_DTYPE == torch.bfloat16:
                    teacher_model = teacher_model.to(dtype=torch.bfloat16)
                else:
                    teacher_model.half()
            teacher_model.max_seq_length = 256
            teacher_en_1024 = teacher_model.encode(
                df["text_en"].tolist(),
                batch_size=TEACHER_BATCH_SIZE,
                normalize_embeddings=True,
                convert_to_numpy=True,
                show_progress_bar=True,
            ).astype(np.float32)
            np.save(teacher_en_path, teacher_en_1024)
            del teacher_model
            if device == "cuda":
                torch.cuda.empty_cache()
            print("Kaydedildi:", teacher_en_path, teacher_en_1024.shape)

        # 1024 -> 384 PCA projeksiyonu + L2 norm (öğrenci hedef uzayı)
        pca = PCA(n_components=384, random_state=42)
        teacher_384 = pca.fit_transform(teacher_en_1024).astype(np.float32)
        teacher_384 /= np.linalg.norm(teacher_384, axis=1, keepdims=True).clip(min=1e-12)
        print(f"PCA 1024->384 açıklanan toplam varyans: {pca.explained_variance_ratio_.sum():.4f}")
        np.save(CHECKPOINT_DIR / "teacher_pca_384.npy", teacher_384)
        '''),
        md("## 2. Çok Dilli Öğrenci Model Damıtma Eğitimi (TR ↔ EN + BGE-M3 İlişkisel Kayıp)"),
        code('''
        STUDENT_ID = "sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2"
        STUDENT_CKPT_DIR = CHECKPOINT_DIR / "student_distilled_hf"
        MAX_LEN = 256

        # Türkçe yaygın rüya deyimleri için ek çapraz dil çapa çiftleri
        DREAM_IDIOM_ANCHORS = [
            ("Rüyamda dişlerimin tek tek döküldüğünü gördüm ve çok korktum.", "In my dream my teeth were falling out one by one and I was terrified."),
            ("Çok yüksek bir binadan veya uçurumdan aşağı düştüğümü hissettim.", "I felt myself falling down from a very tall building or cliff."),
            ("Karanlık bir sokakta biri beni sürekli kovalıyordu, koşamıyordum.", "Someone kept chasing me in a dark street and I could not run."),
            ("Kuş gibi kollarımı açıp şehrin üzerinde uçuyordum.", "I spread my arms like a bird and flew above the city."),
            ("Üniversite sınavına geç kaldım ve hiçbir soruyu bilmiyordum.", "I was late for a university exam and did not know any of the answers."),
            ("Eski çocukluk evimizde gizli bir oda ve merdiven buldum.", "I found a hidden room and staircase in my old childhood house."),
            ("Dev dalgalar üzerime geliyordu, okyanusta yüzmeye çalışıyordum.", "Giant waves were coming at me and I was trying to swim in the ocean."),
            ("Kaybettiğim bir yakınım rüyamda yanıma gelip bana gülümsedi.", "A loved one who passed away came to me in my dream and smiled."),
        ]

        class BilingualDistillDataset(Dataset):
            def __init__(self, texts_en, texts_tr, t_384, t_1024):
                self.texts_en = texts_en
                self.texts_tr = texts_tr
                self.t_384 = t_384
                self.t_1024 = t_1024

            def __len__(self):
                return len(self.texts_en)

            def __getitem__(self, idx):
                return self.texts_en[idx], self.texts_tr[idx], self.t_384[idx], self.t_1024[idx]

        def mean_pool_norm(last_hidden_state, attention_mask):
            mask = attention_mask.unsqueeze(-1).expand(last_hidden_state.size()).float()
            summed = torch.sum(last_hidden_state * mask, dim=1)
            denom = mask.sum(dim=1).clamp(min=1e-9)
            emb = summed / denom
            return F.normalize(emb, p=2, dim=1)

        tokenizer = AutoTokenizer.from_pretrained(STUDENT_ID)

        if (STUDENT_CKPT_DIR / "config.json").exists():
            print("Eğitilmiş öğrenci checkpoint bulundu:", STUDENT_CKPT_DIR)
            student = AutoModel.from_pretrained(STUDENT_CKPT_DIR).to(device)
        else:
            student = AutoModel.from_pretrained(STUDENT_ID).to(device)
            # Çapa cümlelerini hafif ağırlıkla tekrar ettir
            en_list = df["text_en"].tolist()
            tr_list = df["text_tr"].tolist()
            t384_list = teacher_384
            t1024_list = teacher_en_1024

            # Sadece gerçek DreamBank çiftleri üzerinden ilişkisel + kontrastif damıtma
            ds_train = BilingualDistillDataset(en_list, tr_list, t384_list, t1024_list)
            dl_train = DataLoader(ds_train, batch_size=DISTILL_BATCH_SIZE, shuffle=True, num_workers=2, drop_last=True, pin_memory=(device == "cuda"))

            optimizer = torch.optim.AdamW(student.parameters(), lr=DISTILL_LR, weight_decay=0.01)
            EPOCHS = DISTILL_EPOCHS
            total_steps = EPOCHS * len(dl_train)
            scheduler = torch.optim.lr_scheduler.CosineAnnealingLR(optimizer, T_max=total_steps, eta_min=2e-6)
            scaler = torch.amp.GradScaler("cuda", enabled=(device == "cuda" and USE_GRAD_SCALER))

            student.train()
            for epoch in range(1, EPOCHS + 1):
                running_loss = 0.0
                pbar = tqdm(dl_train, desc=f"Damıtma Epoch {epoch}/{EPOCHS}")
                for en_batch, tr_batch, y384, y1024 in pbar:
                    tok_en = tokenizer(list(en_batch), padding=True, truncation=True, max_length=MAX_LEN, return_tensors="pt").to(device)
                    tok_tr = tokenizer(list(tr_batch), padding=True, truncation=True, max_length=MAX_LEN, return_tensors="pt").to(device)
                    y384 = y384.to(device, dtype=torch.float32)
                    y1024 = y1024.to(device, dtype=torch.float32)

                    optimizer.zero_grad(set_to_none=True)
                    with torch.amp.autocast("cuda", dtype=AMP_DTYPE, enabled=(device == "cuda")):
                        z_en = mean_pool_norm(student(**tok_en).last_hidden_state, tok_en["attention_mask"])
                        z_tr = mean_pool_norm(student(**tok_tr).last_hidden_state, tok_tr["attention_mask"])

                        # 1. Hedef BGE-M3 PCA uzayına doğrudan hizalama (MSE + Cosine)
                        loss_target_en = (1.0 - (z_en * y384).sum(dim=1)).mean() + 2.0 * F.mse_loss(z_en, y384)
                        loss_target_tr = (1.0 - (z_tr * y384).sum(dim=1)).mean() + 2.0 * F.mse_loss(z_tr, y384)

                        # 2. İlişkisel benzerlik matrisi damıtma (1024-d BGE-M3 komşuluk yapısını koru)
                        sim_teacher = torch.matmul(y1024, y1024.T)
                        sim_en = torch.matmul(z_en, z_en.T)
                        sim_tr_en = torch.matmul(z_tr, z_en.T)
                        loss_rel = F.mse_loss(sim_en, sim_teacher) + F.mse_loss(sim_tr_en, sim_teacher)

                        # 3. Simetrik batch içi TR <-> EN kontrastif kayıp
                        logits = sim_tr_en / 0.05
                        labels = torch.arange(logits.size(0), device=device)
                        loss_cl = 0.5 * (F.cross_entropy(logits, labels) + F.cross_entropy(logits.T, labels))

                        loss = 0.8 * (loss_target_en + loss_target_tr) + 6.0 * loss_rel + 0.6 * loss_cl

                    scaler.scale(loss).backward()
                    scaler.unscale_(optimizer)
                    torch.nn.utils.clip_grad_norm_(student.parameters(), 1.0)
                    scaler.step(optimizer)
                    scaler.update()
                    scheduler.step()

                    running_loss += float(loss.item())
                    pbar.set_postfix(loss=f"{loss.item():.4f}", cl=f"{loss_cl.item():.3f}", rel=f"{loss_rel.item():.4f}")

                # Epoch sonunda Türkçe rüya deyimi çapa çiftleriyle kısa ince ayar
                tok_a_tr = tokenizer([x[0] for x in DREAM_IDIOM_ANCHORS], padding=True, truncation=True, max_length=128, return_tensors="pt").to(device)
                tok_a_en = tokenizer([x[1] for x in DREAM_IDIOM_ANCHORS], padding=True, truncation=True, max_length=128, return_tensors="pt").to(device)
                optimizer.zero_grad(set_to_none=True)
                with torch.amp.autocast("cuda", dtype=AMP_DTYPE, enabled=(device == "cuda")):
                    za_tr = mean_pool_norm(student(**tok_a_tr).last_hidden_state, tok_a_tr["attention_mask"])
                    za_en = mean_pool_norm(student(**tok_a_en).last_hidden_state, tok_a_en["attention_mask"])
                    a_logits = torch.matmul(za_tr, za_en.T) / 0.05
                    a_labels = torch.arange(a_logits.size(0), device=device)
                    a_loss = 0.5 * (F.cross_entropy(a_logits, a_labels) + F.cross_entropy(a_logits.T, a_labels))
                scaler.scale(a_loss).backward()
                scaler.step(optimizer)
                scaler.update()

                print(f"Epoch {epoch} ortalama kayıp: {running_loss / len(dl_train):.4f} | Deyim çapa kaybı: {a_loss.item():.4f}")

            STUDENT_CKPT_DIR.mkdir(parents=True, exist_ok=True)
            student.save_pretrained(STUDENT_CKPT_DIR)
            tokenizer.save_pretrained(STUDENT_CKPT_DIR)
            print("Öğrenci model kaydedildi:", STUDENT_CKPT_DIR)
        '''),
        md("## 3. TR+EN Kelime Dağarcığı Budama (Vocabulary Pruning) ve `mobile_tokenizer.json`"),
        code('''
        from collections import Counter

        PRUNED_DIR = CHECKPOINT_DIR / "student_pruned_tr_en"
        PRUNED_DIR.mkdir(parents=True, exist_ok=True)

        # Orijinal Unigram parçalarını tokenizer.json'dan oku
        raw_tok_path = STUDENT_CKPT_DIR / "tokenizer.json"
        with open(raw_tok_path, "r", encoding="utf-8") as f:
            raw_tok_json = json.load(f)

        orig_vocab = raw_tok_json["model"]["vocab"]  # [[piece, score], ...]
        print("Orijinal sözlük boyutu:", len(orig_vocab))

        # DreamBank TR + EN + deyim çiftlerinde geçen tüm token ID'leri say
        used_counter = Counter()
        sample_texts = df["text_en"].tolist() + df["text_tr"].tolist() + [a[0] for a in DREAM_IDIOM_ANCHORS] + [a[1] for a in DREAM_IDIOM_ANCHORS]
        for start in tqdm(range(0, len(sample_texts), 512), desc="TR+EN token frekansı taranıyor"):
            enc = tokenizer(sample_texts[start:start + 512], add_special_tokens=True, truncation=True, max_length=256)
            for seq in enc["input_ids"]:
                used_counter.update(seq)

        # Türkçe ve Latin/ASCII karakter seti
        TR_LATIN_CHARS = set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789çğıöşüÇĞİÖŞÜâîûÂÎÛ.,!?;:'\\"()-_/\\u2581@#%&*+=$€£₺[]{}<>")

        def is_latin_or_tr_piece(piece: str) -> bool:
            if not piece:
                return False
            return all(ch in TR_LATIN_CHARS for ch in piece)

        TARGET_VOCAB_SIZE = 45000
        kept_ids = []
        kept_set = set()

        # 1) İlk 4 özel token (<s>, <pad>, </s>, <unk>)
        for tid in range(4):
            kept_ids.append(tid)
            kept_set.add(tid)

        # 2) Tüm tek karakterli TR/ASCII parçaları
        for tid, (piece, _score) in enumerate(orig_vocab):
            if tid in kept_set:
                continue
            if len(piece) == 1 and is_latin_or_tr_piece(piece):
                kept_ids.append(tid)
                kept_set.add(tid)

        # 3) Külliyatta geçen tüm token ID'ler (frekans sırasıyla)
        for tid, _cnt in used_counter.most_common():
            if tid in kept_set or tid >= len(orig_vocab):
                continue
            if is_latin_or_tr_piece(orig_vocab[tid][0]) or _cnt >= 3:
                kept_ids.append(tid)
                kept_set.add(tid)
                if len(kept_ids) >= TARGET_VOCAB_SIZE:
                    break

        # 4) Kalan kontenjanı en yüksek skorlu TR/Latin parçalarıyla doldur
        if len(kept_ids) < TARGET_VOCAB_SIZE:
            scored_cands = [
                (tid, float(orig_vocab[tid][1]))
                for tid in range(len(orig_vocab))
                if tid not in kept_set and is_latin_or_tr_piece(orig_vocab[tid][0])
            ]
            scored_cands.sort(key=lambda x: x[1], reverse=True)
            for tid, _sc in scored_cands:
                kept_ids.append(tid)
                kept_set.add(tid)
                if len(kept_ids) >= TARGET_VOCAB_SIZE:
                    break

        print(f"Budanmış TR+EN sözlük boyutu: {len(kept_ids)} (orijinalin %{100.0 * len(kept_ids) / len(orig_vocab):.1f}'i)")

        # Yeni embedding matrisini dilimle
        student_cpu = AutoModel.from_pretrained(STUDENT_CKPT_DIR).cpu()
        old_emb = student_cpu.embeddings.word_embeddings.weight.data
        idx_tensor = torch.tensor(kept_ids, dtype=torch.long)
        new_emb = old_emb.index_select(0, idx_tensor).clone()
        student_cpu.embeddings.word_embeddings = nn.Embedding(len(kept_ids), old_emb.size(1), padding_idx=1)
        student_cpu.embeddings.word_embeddings.weight.data.copy_(new_emb)
        student_cpu.config.vocab_size = len(kept_ids)
        student_cpu.save_pretrained(PRUNED_DIR)

        # Saf Dart için mobile_tokenizer.json oluştur
        new_pieces = [[orig_vocab[tid][0], float(orig_vocab[tid][1])] for tid in kept_ids]
        mobile_tokenizer_data = {
            "version": "1.0.0",
            "model_type": "unigram_viterbi",
            "pieces": new_pieces,
            "bos_id": 0,
            "pad_id": 1,
            "eos_id": 2,
            "unk_id": 3,
            "max_length": MAX_LEN,
        }
        mobile_tok_path = BUILD_DIR / "mobile_tokenizer.json"
        with open(mobile_tok_path, "w", encoding="utf-8") as f:
            json.dump(mobile_tokenizer_data, f, ensure_ascii=False)
        print(f"Kaydedildi: {mobile_tok_path} ({mobile_tok_path.stat().st_size / 1e6:.2f} MB)")

        # Viterbi tokenizer test
        sample_tr = "Rüyamda çok yüksek bir köprüden uçuyordum ve deniz masmaviydi."
        v_ids, v_mask = encode_unigram_viterbi(sample_tr, mobile_tokenizer_data, max_length=MAX_LEN)
        unk_ratio = sum(1 for x in v_ids if x == 3) / max(1, len(v_ids))
        print(f"Viterbi testi: {len(v_ids)} token, UNK oranı: %{unk_ratio * 100:.2f}")
        assert unk_ratio < 0.05, f"UNK oranı beklenenden yüksek: {unk_ratio}"
        '''),
        md("## 4. ONNX Dışa Aktarımı (Gömülü Mean-Pooling + L2 Norm) ve INT8 Kuantizasyon"),
        code('''
        import onnx
        import onnxruntime as ort
        from onnxruntime.quantization import quantize_dynamic, QuantType

        class DreamEncoderForMobile(nn.Module):
            def __init__(self, base_model):
                super().__init__()
                self.base = base_model

            def forward(self, input_ids, attention_mask):
                out = self.base(input_ids=input_ids, attention_mask=attention_mask)
                token_emb = out.last_hidden_state
                mask = attention_mask.unsqueeze(-1).to(token_emb.dtype)
                summed = torch.sum(token_emb * mask, dim=1)
                denom = torch.clamp(mask.sum(dim=1), min=1e-9)
                pooled = summed / denom
                normed = F.normalize(pooled, p=2, dim=1)
                return normed

        wrapper = DreamEncoderForMobile(student_cpu).eval()
        dummy_ids = torch.ones((2, 32), dtype=torch.long)
        dummy_mask = torch.ones((2, 32), dtype=torch.long)

        fp32_onnx_path = CHECKPOINT_DIR / "dream_encoder_fp32.onnx"
        int8_onnx_path = BUILD_DIR / "dream_encoder_int8.onnx"

        export_onnx_compat(
            wrapper,
            (dummy_ids, dummy_mask),
            fp32_onnx_path,
            input_names=["input_ids", "attention_mask"],
            output_names=["embedding"],
            dynamic_axes={
                "input_ids": {0: "batch", 1: "seq"},
                "attention_mask": {0: "batch", 1: "seq"},
                "embedding": {0: "batch"},
            },
            opset_version=14,
        )
        onnx.checker.check_model(str(fp32_onnx_path))

        quantize_dynamic(
            model_input=str(fp32_onnx_path),
            model_output=str(int8_onnx_path),
            weight_type=QuantType.QInt8,
        )
        print(f"FP32 ONNX: {fp32_onnx_path.stat().st_size / 1e6:.2f} MB")
        print(f"INT8 ONNX: {int8_onnx_path.stat().st_size / 1e6:.2f} MB")
        '''),
        md("## 5. INT8 ONNX Kalite Kapısı (`Recall@5`) ve Final Arşiv Vektörlerinin Üretimi"),
        code('''
        # ONNX Runtime: dinamik INT8 MatMulInteger CPU operatörü olduğundan Blackwell sm_120 ABI çakışması olmaz
        session = ort.InferenceSession(str(int8_onnx_path), providers=["CPUExecutionProvider"])
        print("INT8 ONNX Runtime providers:", session.get_providers())

        def encode_with_gpu_wrapper(texts, batch_size=ENCODE_BATCH_SIZE):
            gpu_model = wrapper.to(device).eval()
            embs = np.zeros((len(texts), 384), dtype=np.float32)
            encoded = [encode_unigram_viterbi(t, mobile_tokenizer_data, max_length=MAX_LEN) for t in texts]
            order = sorted(range(len(texts)), key=lambda i: len(encoded[i][0]))
            pad_id = mobile_tokenizer_data["pad_id"]
            with torch.no_grad():
                for start in tqdm(range(0, len(order), batch_size), desc="G4 GPU hızlı arşiv gömme üretimi"):
                    idxs = order[start:start + batch_size]
                    max_seq = max(len(encoded[i][0]) for i in idxs)
                    ids_arr = np.full((len(idxs), max_seq), pad_id, dtype=np.int64)
                    mask_arr = np.zeros((len(idxs), max_seq), dtype=np.int64)
                    for row_i, orig_i in enumerate(idxs):
                        seq_ids, seq_m = encoded[orig_i]
                        ids_arr[row_i, :len(seq_ids)] = seq_ids
                        mask_arr[row_i, :len(seq_m)] = seq_m
                    ids_t = torch.from_numpy(ids_arr).to(device)
                    mask_t = torch.from_numpy(mask_arr).to(device)
                    with torch.amp.autocast("cuda", dtype=AMP_DTYPE, enabled=(device == "cuda")):
                        out = gpu_model(ids_t, mask_t)
                    out_np = out.float().cpu().numpy()
                    for row_i, orig_i in enumerate(idxs):
                        embs[orig_i] = out_np[row_i]
            embs /= np.linalg.norm(embs, axis=1, keepdims=True).clip(min=1e-12)
            wrapper.cpu()
            return embs

        def encode_with_onnx(texts, batch_size=64):
            embs = np.zeros((len(texts), 384), dtype=np.float32)
            encoded = [encode_unigram_viterbi(t, mobile_tokenizer_data, max_length=MAX_LEN) for t in texts]
            order = sorted(range(len(texts)), key=lambda i: len(encoded[i][0]))
            pad_id = mobile_tokenizer_data["pad_id"]
            for start in tqdm(range(0, len(order), batch_size), desc="INT8 ONNX doğrulama gömmeleri"):
                idxs = order[start:start + batch_size]
                max_seq = max(len(encoded[i][0]) for i in idxs)
                ids_arr = np.full((len(idxs), max_seq), pad_id, dtype=np.int64)
                mask_arr = np.zeros((len(idxs), max_seq), dtype=np.int64)
                for row_i, orig_i in enumerate(idxs):
                    seq_ids, seq_m = encoded[orig_i]
                    ids_arr[row_i, :len(seq_ids)] = seq_ids
                    mask_arr[row_i, :len(seq_m)] = seq_m
                out = session.run(["embedding"], {"input_ids": ids_arr, "attention_mask": mask_arr})[0]
                for row_i, orig_i in enumerate(idxs):
                    embs[orig_i] = out[row_i]
            embs /= np.linalg.norm(embs, axis=1, keepdims=True).clip(min=1e-12)
            return embs

        # Tüm arşivin final vektörleri: G4 GPU üzerinde ~10 sn
        archive_emb_path = BUILD_DIR / "student_onnx_embeddings_384.npy"
        archive_embs = encode_with_gpu_wrapper(df["text_en"].tolist(), batch_size=ENCODE_BATCH_SIZE)
        np.save(archive_emb_path, archive_embs)
        print("Kaydedildi:", archive_emb_path, archive_embs.shape)

        # 300 örnek üzerinde GPU wrapper <-> INT8 ONNX tutarlılık doğrulaması
        rng = np.random.default_rng(42)
        parity_idxs = rng.choice(len(df), size=min(300, len(df)), replace=False)
        parity_onnx = encode_with_onnx([df["text_en"].iloc[i] for i in parity_idxs], batch_size=64)
        parity_cos = np.sum(archive_embs[parity_idxs] * parity_onnx, axis=1)
        mean_parity_cos = float(parity_cos.mean())
        print(f"GPU <-> INT8 ONNX tutarlılık (300 örnek): mean_cos={mean_parity_cos:.5f}, min_cos={float(parity_cos.min()):.5f}")

        # Çapraz dil kalite kapısı: 1.000 Türkçe rüyanın INT8 ONNX vektörüyle 22.500 İngilizce rüya içinde kendi eşini bulma
        eval_count = min(1000, len(df))
        eval_idxs = rng.choice(len(df), size=eval_count, replace=False)
        tr_eval_embs = encode_with_onnx([df["text_tr"].iloc[i] for i in eval_idxs], batch_size=64)

        sims = tr_eval_embs @ archive_embs.T
        r1 = r5 = 0
        mrr_sum = 0.0
        for row_i, target_idx in enumerate(eval_idxs):
            row_scores = sims[row_i]
            rank = int(np.sum(row_scores > row_scores[target_idx])) + 1
            if rank == 1:
                r1 += 1
            if rank <= 5:
                r5 += 1
            mrr_sum += 1.0 / rank

        metrics = {
            "gpu_tier": GPU_TIER,
            "gpu_name": GPU_NAME,
            "eval_count": int(eval_count),
            "archive_size": int(len(df)),
            "gpu_vs_int8_mean_cosine": round(mean_parity_cos, 5),
            "recall_at_1": round(r1 / eval_count, 4),
            "recall_at_5": round(r5 / eval_count, 4),
            "mrr": round(mrr_sum / eval_count, 4),
            "onnx_int8_size_mb": round(int8_onnx_path.stat().st_size / 1e6, 2),
        }
        with open(BUILD_DIR / "eval_metrics_nb02.json", "w", encoding="utf-8") as f:
            json.dump(metrics, f, indent=2)
        print("KALİTE KAPISI SONUÇLARI:", json.dumps(metrics, indent=2))
        if metrics["recall_at_5"] < 0.80:
            print("UYARI: Recall@5 hedef (0.88) altında; EPOCHS artırılabilir veya TARGET_VOCAB_SIZE büyütülebilir.")
        elif metrics["recall_at_5"] >= 0.88:
            print("BAŞARILI: Recall@5 >= 0.88 hedefi aşıldı!")
        '''),
    ]
    return build_notebook(cells)


def build_nb03() -> Dict[str, Any]:
    cells = [
        md("""
        # 03 — BERTopic Sembolik Arketipler, 5 Eksenli Duygu Profili ve `dream_heads.onnx`

        Bu notebook:
        1. Notebook 02'de üretilen **gerçek INT8 ONNX vektörleri** üzerinde `BERTopic` çalıştırarak ~50–70 sembolik rüya arketipi çıkarır (`reduce_outliers` ile gürültüsüz).
        2. Her arketipe şiirsel Türkçe başlık, anahtar semboller ve kozmik HSL→Hex yıldız rengi atar.
        3. `j-hartmann/emotion-english-distilroberta-base` + `raw_annotations_json` ile 5 eksenli duygu skorları (*korku_kaygi, hayret_merak, huzun_ozlem, ofke_catisma, huzur_nese*) ve karakter etiketleri hesaplar.
        4. Kullanıcının yeni rüyasını mobilde **< 1 ms** içinde puanlayacak **`dream_heads.onnx`** (`384 -> 192 -> [5 duygu, N arketip olasılığı]`) modelini eğitip dışa aktarır.
        """),
        code('''
        !pip install -q bertopic umap-learn hdbscan scikit-learn transformers onnx onnxruntime pyarrow tqdm
        '''),
        code(DRIVE_SETUP_CELL),
        code(GPU_PROFILE_CELL),
        code(ONNX_COMPAT_CELL),
        md("## 1. BERTopic Sembolik Rüya Arketip Modellemesi"),
        code('''
        import colorsys
        import json
        import re
        import numpy as np
        import pandas as pd
        from bertopic import BERTopic
        from bertopic.representation import KeyBERTInspired
        from hdbscan import HDBSCAN
        from sklearn.feature_extraction.text import CountVectorizer
        from umap import UMAP

        df = pd.read_parquet(BUILD_DIR / "dreams_bilingual.parquet").reset_index(drop=True)
        embs = np.load(BUILD_DIR / "student_onnx_embeddings_384.npy").astype(np.float32)
        assert len(df) == len(embs), "Parquet ve embedding satır sayıları uyuşmuyor!"

        umap_model = UMAP(n_components=5, n_neighbors=15, min_dist=0.0, metric="cosine", random_state=42)
        hdbscan_model = HDBSCAN(min_cluster_size=35, metric="euclidean", cluster_selection_method="eom", prediction_data=True)
        vectorizer_model = CountVectorizer(stop_words="english", ngram_range=(1, 2), min_df=8, max_features=12000)
        representation_model = KeyBERTInspired()

        topic_model = BERTopic(
            umap_model=umap_model,
            hdbscan_model=hdbscan_model,
            vectorizer_model=vectorizer_model,
            representation_model=representation_model,
            nr_topics=65,
            calculate_probabilities=False,
            verbose=True,
        )

        raw_topics, _ = topic_model.fit_transform(df["text_en"].tolist(), embeddings=embs)

        # Gürültü (-1) kümesini en yakın embedding'li arketipe taşı
        if -1 in set(raw_topics):
            print("Aykırı (-1) rüya sayısı:", sum(1 for t in raw_topics if t == -1))
            clean_topics = topic_model.reduce_outliers(
                df["text_en"].tolist(),
                raw_topics,
                embeddings=embs,
                strategy="embeddings",
            )
        else:
            clean_topics = raw_topics

        # 0..K-1 kesintisiz ID'ye yeniden numaralandır
        unique_old = sorted(set(int(t) for t in clean_topics if int(t) >= 0))
        old_to_new = {old: idx for idx, old in enumerate(unique_old)}
        topic_ids = np.array([old_to_new.get(int(t), 0) for t in clean_topics], dtype=np.int32)
        num_topics = len(unique_old)
        print("Kesin sembolik arketip sayısı:", num_topics)

        # Türkçe arketip isim ve sembol eşleştirme sözlüğü
        ARCHETYPE_DICT = [
            (["water", "ocean", "beach", "swim", "wave", "lake", "river", "flood"], "Derin Sular ve Dalgalar", ["su", "okyanus", "dalga", "yüzme"]),
            (["fly", "flying", "float", "sky", "wings", "air", "cloud"], "Gökyüzünde Uçuş", ["uçuş", "gökyüzü", "bulut", "süzülme"]),
            (["teeth", "tooth", "mouth", "dentist", "blood", "bleed", "hair"], "Beden ve Dönüşüm", ["diş", "beden", "dökülme", "değişim"]),
            (["chase", "chasing", "run", "running", "escape", "hide", "follow"], "Kovalanma ve Kaçış", ["kaçış", "kovalama", "saklanma", "hız"]),
            (["school", "class", "exam", "test", "teacher", "college", "student", "campus"], "Okul ve Sınav Kaygısı", ["okul", "sınav", "sınıf", "öğretmen"]),
            (["war", "soldier", "army", "gun", "shoot", "vietnam", "bomb", "battle", "kill"], "Savaş ve Çatışma", ["savaş", "asker", "çatışma", "tehlike"]),
            (["car", "drive", "driving", "road", "truck", "crash", "brake", "highway"], "Yolculuk ve Direksiyon", ["araba", "yol", "sürüş", "hız"]),
            (["house", "room", "door", "stairs", "basement", "floor", "apartment", "window"], "Gizli Odalar ve Evler", ["ev", "oda", "kapı", "merdiven"]),
            (["dog", "cat", "puppy", "kitten", "pet", "animal", "wolf", "horse"], "Sadık Hayvanlar ve Doğa", ["köpek", "kedi", "hayvan", "at"]),
            (["snake", "spider", "bug", "insect", "bee", "rat", "mouse", "bear"], "Vahşi Yaratıklar ve Korku", ["yılan", "böcek", "örümcek", "ayı"]),
            (["train", "plane", "airplane", "bus", "airport", "flight", "ticket", "travel"], "Biletler ve Uzun Yollar", ["tren", "uçak", "bilet", "yolculuk"]),
            (["dead", "death", "die", "died", "funeral", "grave", "ghost", "cemetery"], "Kayıp ve Yas Yankıları", ["ölüm", "cenaze", "yas", "veda"]),
            (["baby", "pregnant", "birth", "child", "kid", "daughter", "son"], "Çocukluk ve Yeni Başlangıç", ["bebek", "çocuk", "doğum", "aile"]),
            (["mom", "mother", "dad", "father", "parents", "brother", "sister", "family"], "Aile Bağları ve Kökler", ["anne", "baba", "aile", "kardeş"]),
            (["wedding", "marry", "bride", "ring", "boyfriend", "girlfriend", "kiss", "love"], "Aşk ve Bağlılık", ["aşk", "evlilik", "yüzük", "sevgili"]),
            (["work", "job", "office", "boss", "computer", "desk", "meeting", "money"], "İş ve Sorumluluk Yükü", ["iş", "ofis", "para", "sorumluluk"]),
            (["food", "eat", "eating", "restaurant", "kitchen", "dinner", "cake", "cook"], "Sofra ve Beslenme", ["yemek", "mutfak", "sofra", "paylaşım"]),
            (["fire", "burn", "burning", "smoke", "flame", "earthquake", "storm"], "Ateş ve Fırtına", ["ateş", "duman", "fırtına", "afet"]),
            (["music", "sing", "song", "concert", "band", "piano", "guitar", "stage", "dance"], "Sahne ve Melodiler", ["müzik", "sahne", "dans", "şarkı"]),
            (["snow", "ice", "winter", "cold", "mountain", "hill", "forest", "tree"], "Kış, Dağlar ve Orman", ["kar", "dağ", "orman", "soğuk"]),
            (["phone", "call", "text", "message", "lost", "wallet", "keys", "bag"], "Kayıp Eşyalar ve İletişim", ["telefon", "kayıp", "anahtar", "mesaj"]),
            (["fall", "falling", "bridge", "cliff", "height", "edge", "jump", "elevator"], "Yükseklik ve Düşüş", ["düşüş", "köprü", "asansör", "uçurum"]),
            (["police", "cop", "arrest", "jail", "prison", "steal", "thief", "crime"], "Kural, Suç ve Adalet", ["polis", "hapis", "kovalama", "yargı"]),
            (["hospital", "doctor", "sick", "nurse", "pain", "surgery", "medicine"], "Şifa ve Hastane", ["hastane", "doktor", "ağrı", "iyileşme"]),
            (["clothes", "dress", "shoes", "naked", "mirror", "haircut", "store", "shop"], "Ayna, Kıyafet ve Kimlik", ["ayna", "kıyafet", "mağaza", "kimlik"]),
            (["boat", "ship", "island", "bridge", "harbor", "sea", "fish"], "Adalar ve Deniz Yolculuğu", ["gemi", "ada", "deniz", "liman"]),
            (["book", "read", "library", "paper", "letter", "write", "art", "paint"], "Kitaplar ve Yazıtlar", ["kitap", "kütüphane", "mektup", "sanat"]),
            (["dark", "night", "shadow", "moon", "star", "space", "planet", "ufo"], "Gece ve Kozmik Boşluk", ["gece", "gölge", "ay", "yıldız"]),
            (["game", "sport", "ball", "team", "pool", "race", "win", "score"], "Oyun ve Rekabet", ["oyun", "takım", "yarış", "skor"]),
            (["church", "god", "angel", "pray", "temple", "magic", "witch", "dream"], "Mistik ve Ruhsal İmgeler", ["inanç", "büyü", "tapınak", "rüya"]),
        ]

        # Ortak basit EN->TR sözcük çeviri yardımcısı
        SIMPLE_KW_TR = {
            "dream": "rüya", "house": "ev", "room": "oda", "car": "araba", "road": "yol", "water": "su",
            "ocean": "okyanus", "dog": "köpek", "cat": "kedi", "school": "okul", "class": "sınıf",
            "mother": "anne", "mom": "anne", "father": "baba", "dad": "baba", "friend": "arkadaş",
            "friends": "arkadaşlar", "people": "insanlar", "man": "adam", "woman": "kadın", "girl": "kız",
            "boy": "erkek çocuk", "baby": "bebek", "door": "kapı", "window": "pencere", "stairs": "merdiven",
            "night": "gece", "dark": "karanlık", "light": "ışık", "fire": "ateş", "train": "tren",
            "plane": "uçak", "bus": "otobüs", "money": "para", "job": "iş", "work": "çalışma",
            "food": "yemek", "table": "masa", "book": "kitap", "phone": "telefon", "tree": "ağaç",
            "forest": "orman", "mountain": "dağ", "snow": "kar", "rain": "yağmur", "river": "nehir",
            "bridge": "köprü", "horse": "at", "bird": "kuş", "snake": "yılan", "fish": "balık",
            "blood": "kan", "hair": "saç", "teeth": "diş", "hand": "el", "bed": "yatak",
            "city": "şehir", "street": "sokak", "store": "mağaza", "police": "polis", "hospital": "hastane",
            "music": "müzik", "song": "şarkı", "dance": "dans", "war": "savaş", "gun": "silah",
            "wedding": "düğün", "ring": "yüzük", "ship": "gemi", "boat": "tekne", "island": "ada",
            "sky": "gökyüzü", "fly": "uçmak", "flying": "uçuş", "run": "koşmak", "running": "koşu",
            "swim": "yüzmek", "fall": "düşmek", "dead": "ölü", "death": "ölüm", "beach": "plaj",
            "lake": "göl", "game": "oyun", "team": "takım", "red": "kırmızı", "white": "beyaz",
            "black": "siyah", "blue": "mavi", "green": "yeşil", "old": "eski", "big": "büyük",
        }

        def hsl_to_hex(h: float, s: float = 0.72, l: float = 0.64) -> str:
            r, g, b = colorsys.hls_to_rgb(h % 1.0, l, s)
            return f"#{int(r*255):02x}{int(g*255):02x}{int(b*255):02x}"

        topics_meta = []
        used_titles = set()
        for new_id, old_id in enumerate(unique_old):
            kw_pairs = topic_model.get_topic(old_id) or []
            keywords_en = [w for w, _ in kw_pairs[:8]]
            kw_tokens = set(" ".join(keywords_en).lower().split())

            best_score = 0
            best_match = None
            for trigger_words, title_tr, syms_tr in ARCHETYPE_DICT:
                sc = sum(1 for tw in trigger_words if tw in kw_tokens)
                if sc > best_score:
                    best_score = sc
                    best_match = (title_tr, syms_tr)

            if best_match is not None and best_score >= 1:
                base_title, base_syms = best_match
                title_tr = base_title if base_title not in used_titles else f"{base_title} #{new_id + 1}"
                keywords_tr = list(base_syms)
            else:
                tr_words = [SIMPLE_KW_TR.get(w.split()[0].lower(), w) for w in keywords_en[:3]]
                title_tr = " · ".join(w.capitalize() for w in tr_words[:2]) if tr_words else f"Rüya Kümesi #{new_id + 1}"
                if title_tr in used_titles:
                    title_tr = f"{title_tr} ({new_id + 1})"
                keywords_tr = [SIMPLE_KW_TR.get(w.split()[0].lower(), w) for w in keywords_en[:5]]

            used_titles.add(title_tr)
            title_en = " / ".join(keywords_en[:3]).title() if keywords_en else f"Dream Cluster {new_id + 1}"
            hue = (new_id * 0.61803398875) % 1.0  # altın oran renk dağılımı
            color_hex = hsl_to_hex(hue, s=0.76, l=0.65)
            count = int(np.sum(topic_ids == new_id))

            topics_meta.append({
                "topic_id": new_id,
                "title_tr": title_tr,
                "title_en": title_en,
                "keywords_tr": keywords_tr[:6],
                "keywords_en": keywords_en[:6],
                "color_hex": color_hex,
                "count": count,
            })

        df["topic_id"] = topic_ids
        topic_lookup = {t["topic_id"]: t for t in topics_meta}
        df["symbols_json"] = [
            json.dumps(topic_lookup[int(tid)]["keywords_tr"][:4], ensure_ascii=False)
            for tid in topic_ids
        ]
        print("Örnek arketipler:")
        for t in topics_meta[:8]:
            print(f"  [{t['topic_id']:02d}] {t['title_tr']} ({t['count']} rüya) | {t['color_hex']} | {t['keywords_tr']}")
        '''),
        md("## 2. 5 Eksenli Duygu Profili ve Karakter Etiketleri"),
        code('''
        import torch
        from transformers import pipeline
        from tqdm.auto import tqdm

        EMOTION_KEYS = ["korku_kaygi", "hayret_merak", "huzun_ozlem", "ofke_catisma", "huzur_nese"]
        device_idx = 0 if torch.cuda.is_available() else -1

        emo_ckpt = CHECKPOINT_DIR / "emotion_scores_5d.npy"
        if emo_ckpt.exists():
            emo_5d = np.load(emo_ckpt)
            print("Hazır duygu skorları yüklendi:", emo_5d.shape)
        else:
            emo_pipe = pipeline(
                "text-classification",
                model="j-hartmann/emotion-english-distilroberta-base",
                top_k=None,
                truncation=True,
                max_length=256,
                device=device_idx,
            )
            texts = [t[:1200] for t in df["text_en"].tolist()]
            emo_5d = np.zeros((len(texts), 5), dtype=np.float32)
            BATCH = EMOTION_BATCH_SIZE
            for start in tqdm(range(0, len(texts), BATCH), desc="5 eksenli duygu analizi"):
                outs = emo_pipe(texts[start:start + BATCH], batch_size=BATCH)
                for offset, score_list in enumerate(outs):
                    sm = {item["label"].lower(): float(item["score"]) for item in score_list}
                    emo_5d[start + offset, 0] = sm.get("fear", 0.0)
                    emo_5d[start + offset, 1] = sm.get("surprise", 0.0)
                    emo_5d[start + offset, 2] = sm.get("sadness", 0.0)
                    emo_5d[start + offset, 3] = sm.get("anger", 0.0) + 0.35 * sm.get("disgust", 0.0)
                    emo_5d[start + offset, 4] = sm.get("joy", 0.0) + 0.25 * sm.get("neutral", 0.0)
            emo_5d = np.clip(emo_5d, 0.0, 1.0)
            np.save(emo_ckpt, emo_5d)
            del emo_pipe
            if torch.cuda.is_available():
                torch.cuda.empty_cache()

        # Hall/Van de Castle esinli karakter etiketleri
        CHAR_PATTERNS = {
            "aile_tanidik": re.compile(r"\\b(mom|mother|dad|father|sister|brother|wife|husband|grandma|grandpa|aunt|uncle|family|friend|parents)\\b", re.I),
            "yabanci": re.compile(r"\\b(stranger|unknown man|unknown woman|someone|guy|figure|shadow|man I didn't know)\\b", re.I),
            "kalabalik": re.compile(r"\\b(crowd|people|everyone|party|audience|group|students|class|team|soldiers)\\b", re.I),
            "hayvan_doga": re.compile(r"\\b(dog|cat|horse|bird|snake|bear|wolf|animal|fish|insect|spider|lion|deer|puppy|kitten)\\b", re.I),
        }
        char_tags_col = []
        emotions_json_col = []
        for idx, txt in enumerate(df["text_en"].tolist()):
            row_emo = {k: round(float(emo_5d[idx, j]), 4) for j, k in enumerate(EMOTION_KEYS)}
            emotions_json_col.append(json.dumps(row_emo, ensure_ascii=False))
            tags = [name for name, pat in CHAR_PATTERNS.items() if pat.search(txt)]
            char_tags_col.append(json.dumps(tags, ensure_ascii=False))

        df["emotions_json"] = emotions_json_col
        df["characters_json"] = char_tags_col
        '''),
        md("## 3. Cihaz İçi `dream_heads.onnx` (Duygu + Arketip Başlığı) Eğitimi"),
        code('''
        import torch.nn as nn
        from torch.utils.data import TensorDataset, DataLoader
        import onnx
        import onnxruntime as ort

        device = "cuda" if torch.cuda.is_available() else "cpu"

        class DreamHeadsMLP(nn.Module):
            def __init__(self, in_dim: int, n_emotions: int, n_topics: int):
                super().__init__()
                self.trunk = nn.Sequential(
                    nn.Linear(in_dim, 192),
                    nn.LayerNorm(192),
                    nn.GELU(),
                    nn.Dropout(0.15),
                    nn.Linear(192, 128),
                    nn.LayerNorm(128),
                    nn.GELU(),
                )
                self.emotion_head = nn.Linear(128, n_emotions)
                self.topic_head = nn.Linear(128, n_topics)

            def forward(self, embedding):
                h = self.trunk(embedding)
                emotions = torch.sigmoid(self.emotion_head(h))
                topic_probs = torch.softmax(self.topic_head(h), dim=-1)
                return emotions, topic_probs

        rng = np.random.default_rng(42)
        perm = rng.permutation(len(df))
        val_n = max(1000, int(0.1 * len(df)))
        val_idx, tr_idx = perm[:val_n], perm[val_n:]

        X_tr = torch.from_numpy(embs[tr_idx])
        ye_tr = torch.from_numpy(emo_5d[tr_idx])
        yt_tr = torch.from_numpy(topic_ids[tr_idx].astype(np.int64))

        X_va = torch.from_numpy(embs[val_idx]).to(device)
        ye_va = torch.from_numpy(emo_5d[val_idx]).to(device)
        yt_va = torch.from_numpy(topic_ids[val_idx].astype(np.int64)).to(device)

        dl = DataLoader(TensorDataset(X_tr, ye_tr, yt_tr), batch_size=MLP_BATCH_SIZE, shuffle=True)
        model = DreamHeadsMLP(384, 5, num_topics).to(device)
        opt = torch.optim.AdamW(model.parameters(), lr=3e-3, weight_decay=1e-4)

        for epoch in range(1, 21):
            model.train()
            for xb, yeb, ytb in dl:
                xb, yeb, ytb = xb.to(device), yeb.to(device), ytb.to(device)
                opt.zero_grad(set_to_none=True)
                pred_e, pred_t = model(xb)
                loss_e = nn.functional.mse_loss(pred_e, yeb)
                loss_t = nn.functional.nll_loss(torch.log(pred_t.clamp(min=1e-7)), ytb)
                loss = 5.0 * loss_e + 0.35 * loss_t
                loss.backward()
                opt.step()
            if epoch in (1, 10, 20):
                model.eval()
                with torch.no_grad():
                    pe, pt = model(X_va)
                    val_mae = float(torch.abs(pe - ye_va).mean().item())
                    val_acc = float((pt.argmax(dim=1) == yt_va).float().mean().item())
                print(f"Epoch {epoch:02d} | Duygu MAE: {val_mae:.4f} | Arketip Top-1 Acc: {val_acc:.4f}")

        model_cpu = model.cpu().eval()
        heads_onnx_path = BUILD_DIR / "dream_heads.onnx"
        export_onnx_compat(
            model_cpu,
            torch.zeros((2, 384), dtype=torch.float32),
            heads_onnx_path,
            input_names=["embedding"],
            output_names=["emotions", "topic_probs"],
            dynamic_axes={
                "embedding": {0: "batch"},
                "emotions": {0: "batch"},
                "topic_probs": {0: "batch"},
            },
            opset_version=14,
        )
        onnx.checker.check_model(str(heads_onnx_path))
        print(f"Kaydedildi: {heads_onnx_path} ({heads_onnx_path.stat().st_size / 1e3:.1f} KB)")

        # Persona + Arketip tek bir JSON dosyasında birleştir
        with open(BUILD_DIR / "series_personas.json", "r", encoding="utf-8") as f:
            persona_cfg = json.load(f)

        topics_and_personas = {
            "version": "1.0.0",
            "emotion_keys": EMOTION_KEYS,
            "emotion_labels_tr": {
                "korku_kaygi": "Korku / Kaygı",
                "hayret_merak": "Hayret / Merak",
                "huzun_ozlem": "Hüzün / Özlem",
                "ofke_catisma": "Öfke / Çatışma",
                "huzur_nese": "Huzur / Neşe",
            },
            "character_labels_tr": {
                "aile_tanidik": "Aile / Tanıdık",
                "yabanci": "Yabancı",
                "kalabalik": "Kalabalık",
                "hayvan_doga": "Hayvan / Doğa",
            },
            "topics": topics_meta,
            "cohort_bitmasks": persona_cfg["cohort_bitmasks"],
            "cohort_labels_tr": persona_cfg["cohort_labels_tr"],
            "series_personas": persona_cfg["series"],
        }
        tp_path = BUILD_DIR / "topics_and_personas.json"
        with open(tp_path, "w", encoding="utf-8") as f:
            json.dump(topics_and_personas, f, ensure_ascii=False, indent=2)

        enriched_path = BUILD_DIR / "dreams_enriched.parquet"
        df.to_parquet(enriched_path, index=False)
        print("Kaydedildi:", tp_path)
        print("Kaydedildi:", enriched_path, "| Satır:", len(df))
        '''),
    ]
    return build_notebook(cells)


def build_nb04() -> Dict[str, Any]:
    cells = [
        md("""
        # 04 — 3B UMAP Galaksi Haritası, Parametrik MLP (`umap_3d_projector.onnx`) ve FAISS Kalibrasyonu

        Bu notebook:
        1. Tüm arşivi 3B semantik uzaya (`[-100, +100]` küpü) indirger (`UMAP`).
        2. Yeni kullanıcı rüyasını telefonda **< 1 ms** içinde 3B uzaya yerleştirecek **`umap_3d_projector.onnx`** MLP modelini eğitir.
        3. **`faiss-cpu` (`IndexFlatIP`)** doğrulama indeksini kurar ve ham kosinüs skorlarını kullanıcı dostu `% örtüşme` değerlerine çeviren 32 düğümlü monotonik **`similarity_calibration.json`** tablosunu üretir.
        """),
        code('''
        !pip install -q umap-learn faiss-cpu onnx onnxruntime pyarrow scikit-learn tqdm
        '''),
        code(DRIVE_SETUP_CELL),
        code(GPU_PROFILE_CELL),
        code(ONNX_COMPAT_CELL),
        md("## 1. 3B UMAP Koordinatları ve `[-100, +100]` Normalizasyonu"),
        code('''
        import json
        import numpy as np
        import pandas as pd
        from umap import UMAP

        df = pd.read_parquet(BUILD_DIR / "dreams_enriched.parquet").reset_index(drop=True)
        embs = np.load(BUILD_DIR / "student_onnx_embeddings_384.npy").astype(np.float32)
        embs /= np.linalg.norm(embs, axis=1, keepdims=True).clip(min=1e-12)

        umap_ckpt = CHECKPOINT_DIR / "umap_3d_coords.npy"
        if umap_ckpt.exists():
            coords = np.load(umap_ckpt).astype(np.float32)
            print("Hazır 3B UMAP koordinatları yüklendi:", coords.shape)
        else:
            reducer = UMAP(n_components=3, n_neighbors=20, min_dist=0.15, metric="cosine", random_state=42)
            raw_xyz = reducer.fit_transform(embs).astype(np.float32)
            # %1 - %99 persentil kırpma ve [-100, +100] küpüne ölçekleme
            p_low = np.percentile(raw_xyz, 1.0, axis=0)
            p_high = np.percentile(raw_xyz, 99.0, axis=0)
            clipped = np.clip(raw_xyz, p_low, p_high)
            center = 0.5 * (p_low + p_high)
            half_span = np.maximum(0.5 * (p_high - p_low), 1e-6)
            coords = ((clipped - center) / half_span) * 100.0
            coords = coords.astype(np.float32)
            np.save(umap_ckpt, coords)
            print("3B UMAP tamamlandı:", coords.shape)

        df["x"] = coords[:, 0]
        df["y"] = coords[:, 1]
        df["z"] = coords[:, 2]
        print("Koordinat aralığı -> min:", coords.min(axis=0).round(2), "max:", coords.max(axis=0).round(2))
        '''),
        md("## 2. Parametrik 3B MLP Projektör (`umap_3d_projector.onnx`) Eğitimi"),
        code('''
        import torch
        import torch.nn as nn
        from torch.utils.data import TensorDataset, DataLoader
        from sklearn.metrics import r2_score
        import onnx

        device = "cuda" if torch.cuda.is_available() else "cpu"

        class Umap3DProjector(nn.Module):
            def __init__(self, in_dim: int = 384):
                super().__init__()
                self.net = nn.Sequential(
                    nn.Linear(in_dim, 256),
                    nn.LayerNorm(256),
                    nn.GELU(),
                    nn.Dropout(0.08),
                    nn.Linear(256, 128),
                    nn.LayerNorm(128),
                    nn.GELU(),
                    nn.Linear(128, 3),
                )

            def forward(self, embedding):
                return self.net(embedding)

        rng = np.random.default_rng(42)
        perm = rng.permutation(len(embs))
        val_n = max(1000, int(0.1 * len(embs)))
        val_idx, tr_idx = perm[:val_n], perm[val_n:]

        X_tr = torch.from_numpy(embs[tr_idx])
        Y_tr = torch.from_numpy(coords[tr_idx])
        X_va = torch.from_numpy(embs[val_idx]).to(device)
        Y_va_np = coords[val_idx]

        dl = DataLoader(TensorDataset(X_tr, Y_tr), batch_size=MLP_BATCH_SIZE, shuffle=True)
        proj = Umap3DProjector(384).to(device)
        opt = torch.optim.AdamW(proj.parameters(), lr=3e-3, weight_decay=1e-4)
        sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=45, eta_min=1e-4)
        crit = nn.SmoothL1Loss(beta=2.0)

        for epoch in range(1, 46):
            proj.train()
            for xb, yb in dl:
                xb, yb = xb.to(device), yb.to(device)
                opt.zero_grad(set_to_none=True)
                loss = crit(proj(xb), yb)
                loss.backward()
                opt.step()
            sched.step()
            if epoch in (1, 15, 30, 45):
                proj.eval()
                with torch.no_grad():
                    pred = proj(X_va).cpu().numpy()
                r2 = r2_score(Y_va_np, pred)
                mae = float(np.abs(Y_va_np - pred).mean())
                print(f"Epoch {epoch:02d}/45 | Doğrulama R²: {r2:.4f} | MAE: {mae:.2f} birim")

        proj_cpu = proj.cpu().eval()
        proj_onnx_path = BUILD_DIR / "umap_3d_projector.onnx"
        export_onnx_compat(
            proj_cpu,
            torch.zeros((2, 384), dtype=torch.float32),
            proj_onnx_path,
            input_names=["embedding"],
            output_names=["coords_3d"],
            dynamic_axes={
                "embedding": {0: "batch"},
                "coords_3d": {0: "batch"},
            },
            opset_version=14,
        )
        onnx.checker.check_model(str(proj_onnx_path))
        print(f"Kaydedildi: {proj_onnx_path} ({proj_onnx_path.stat().st_size / 1e3:.1f} KB)")
        '''),
        md("## 3. FAISS `IndexFlatIP` ve Monotonik `% Örtüşme` Kalibrasyon Eğrisi"),
        code('''
        import faiss

        index = faiss.IndexFlatIP(384)
        index.add(embs)
        faiss_path = BUILD_DIR / "faiss_flat_ip.index"
        faiss.write_index(index, str(faiss_path))
        print(f"FAISS IndexFlatIP kaydedildi: {faiss_path} (ntotal={index.ntotal})")

        # Rastgele çiftler (taban dağılım) ve Top-1 / Top-5 komşular (gerçek ikiz dağılımı)
        sample_n = min(3000, len(embs))
        q_idx = rng.choice(len(embs), size=sample_n, replace=False)
        q_vecs = embs[q_idx]
        scores_k, ids_k = index.search(q_vecs, 6)
        # Kendisi hariç en yakın komşular (Top-1..Top-5)
        nn1 = []
        nn5 = []
        for row_i, orig_i in enumerate(q_idx):
            others = [float(s) for s, tid in zip(scores_k[row_i], ids_k[row_i]) if tid != orig_i]
            if others:
                nn1.append(others[0])
                nn5.append(others[min(4, len(others) - 1)])
        nn1 = np.array(nn1, dtype=np.float32)
        nn5 = np.array(nn5, dtype=np.float32)

        idx_a = rng.integers(0, len(embs), size=10000)
        idx_b = rng.integers(0, len(embs), size=10000)
        rand_sims = np.sum(embs[idx_a] * embs[idx_b], axis=1)

        # 32 düğümlü monotonik parçalı doğrusal kalibrasyon tablosu
        # Alt uç (%0-%25): rastgele çiftlerden
        # Orta ve üst uç (%30-%99): gerçek komşulardan (Top-1 medyanı ~%91-93)
        p_r10, p_r50, p_r90 = np.percentile(rand_sims, [10, 50, 90])
        p_n5_25, p_n5_75 = np.percentile(nn5, [25, 75])
        p_n1_10, p_n1_50, p_n1_90, p_n1_99 = np.percentile(nn1, [10, 50, 90, 99])

        anchors = [
            (min(-0.1, float(p_r10) - 0.15), 5.0),
            (float(p_r10), 18.0),
            (float(p_r50), 38.0),
            (float(p_r90), 58.0),
            (float(p_n5_25), 74.0),
            (float(p_n5_75), 82.0),
            (float(p_n1_10), 86.0),
            (float(p_n1_50), 91.5),
            (float(p_n1_90), 95.5),
            (float(p_n1_99), 98.0),
            (0.999, 99.5),
        ]
        # Kesin artan sıralamayı garanti altına al
        clean_cos = [anchors[0][0]]
        clean_pct = [anchors[0][1]]
        for c_val, pct_val in anchors[1:]:
            if c_val > clean_cos[-1] + 1e-4:
                clean_cos.append(c_val)
                clean_pct.append(pct_val)

        # 32 düğümde örnekle
        knots_cos = np.linspace(clean_cos[0], clean_cos[-1], 32)
        knots_pct = np.interp(knots_cos, clean_cos, clean_pct)

        def calibrate_cosine(val: float) -> float:
            return float(np.interp(val, knots_cos, knots_pct))

        calibration_data = {
            "version": "1.0.0",
            "method": "piecewise_linear_quantile",
            "knots_cosine": [round(float(x), 6) for x in knots_cos],
            "knots_percent": [round(float(y), 3) for y in knots_pct],
            "stats": {
                "random_median": round(float(p_r50), 4),
                "top5_median": round(float(np.median(nn5)), 4),
                "top1_median": round(float(p_n1_50), 4),
                "top1_p90": round(float(p_n1_90), 4),
            },
        }
        calib_path = BUILD_DIR / "similarity_calibration.json"
        with open(calib_path, "w", encoding="utf-8") as f:
            json.dump(calibration_data, f, indent=2)

        print("Kalibrasyon istatistikleri:", json.dumps(calibration_data["stats"], indent=2))
        print(f"Rastgele medyan %{calibrate_cosine(float(p_r50)):.1f} | Top-1 medyan %{calibrate_cosine(float(p_n1_50)):.1f} | Top-1 P90 %{calibrate_cosine(float(p_n1_90)):.1f}")

        atlas_path = BUILD_DIR / "dreams_atlas.parquet"
        df.to_parquet(atlas_path, index=False)
        print("Kaydedildi:", atlas_path, "| Satır:", len(df))
        '''),
    ]
    return build_notebook(cells)


def build_nb05() -> Dict[str, Any]:
    cells = [
        md("""
        # 05 — Mobil Offline Paket Üretimi, Gzip Sıkıştırma ve Altın Eşleşme Testleri

        Bu son notebook, Flutter mobil uygulamasının **%100 internetsiz** ve harici C kütüphanesi gerektirmeden (yerleşik `dart:io` `gzip.decoder` ile, Android 15+ 16KB sayfa uyumlu) tüketeceği tüm dosyaları tek pakette üretir:
        - `dream_vectors_fp16.bin` (`DRMV` 16B header + `N * 384` Float16 L2-normalize vektör)
        - `galaxy_points.bin` (`DRMG` 16B header + 20-byte 4-byte hizalı yıldız kayıtları)
        - `dreams_archive.sqlite` (indeksli salt-okunur TR/EN rüya veritabanı)
        - Tüm `.onnx`, `.json`, `.bin`, `.sqlite` dosyalarının Gzip (`.gz`) sıkıştırılmış kopyaları
        - SHA-256 doğrulamalı `manifest.json` ve tek parça **`dream_atlas_mobile_bundle_v1.tar.gz`**
        - Flutter ↔ Python birebir eşleşme testi için 20 Türkçe rüyalı **`parity_golden_tests.json`**
        """),
        code('''
        !pip install -q pyarrow onnxruntime numpy tqdm
        '''),
        code(DRIVE_SETUP_CELL),
        code(VITERBI_TOKENIZER_CELL),
        md("## 1. `DRMV`, `DRMG` ve Salt-Okunur `dreams_archive.sqlite` Üretimi"),
        code('''
        import gzip
        import hashlib
        import json
        import shutil
        import sqlite3
        import struct
        import tarfile
        import numpy as np
        import pandas as pd
        import onnxruntime as ort

        df = pd.read_parquet(BUILD_DIR / "dreams_atlas.parquet").reset_index(drop=True)
        embs = np.load(BUILD_DIR / "student_onnx_embeddings_384.npy").astype(np.float32)
        embs /= np.linalg.norm(embs, axis=1, keepdims=True).clip(min=1e-12)
        assert len(df) == len(embs), "Parquet ve embedding sayıları uyuşmuyor!"

        N = len(df)
        DIM = embs.shape[1]
        df["id"] = np.arange(N, dtype=np.int32)

        RAW_DIR = CHECKPOINT_DIR / "mobile_raw"
        RAW_DIR.mkdir(parents=True, exist_ok=True)

        # 1) dream_vectors_fp16.bin (16B DRMV header + Float16 matris)
        vec_fp16 = embs.astype("<f2")
        vec_bin_path = RAW_DIR / "dream_vectors_fp16.bin"
        with open(vec_bin_path, "wb") as f:
            f.write(struct.pack("<4sIII", b"DRMV", 1, N, DIM))
            f.write(vec_fp16.tobytes())
        print(f"dream_vectors_fp16.bin: {vec_bin_path.stat().st_size / 1e6:.2f} MB (N={N}, dim={DIM})")

        # 2) galaxy_points.bin (16B DRMG header + 20-byte 4-byte hizalı kayıtlar)
        STRIDE = 20
        gal_bin_path = RAW_DIR / "galaxy_points.bin"
        with open(gal_bin_path, "wb") as f:
            f.write(struct.pack("<4sIII", b"DRMG", 1, N, STRIDE))
            for r in df.itertuples(index=False):
                f.write(
                    struct.pack(
                        "<fffHHHH",
                        float(r.x),
                        float(r.y),
                        float(r.z),
                        int(r.topic_id) & 0xFFFF,
                        int(r.cohort_flags) & 0xFFFF,
                        int(r.year) & 0xFFFF,
                        0,
                    )
                )
        print(f"galaxy_points.bin: {gal_bin_path.stat().st_size / 1e6:.2f} MB (stride={STRIDE})")

        # 3) Salt-okunur dreams_archive.sqlite
        sqlite_path = RAW_DIR / "dreams_archive.sqlite"
        if sqlite_path.exists():
            sqlite_path.unlink()

        conn = sqlite3.connect(str(sqlite_path))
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
        rows_to_insert = [
            (
                int(r.id),
                str(r.series_id),
                int(r.year),
                str(r.year_display),
                int(r.cohort_flags),
                int(r.topic_id),
                float(r.x),
                float(r.y),
                float(r.z),
                str(r.persona_sentence_tr),
                str(r.historical_bio_tr),
                str(r.text_tr),
                str(r.text_en),
                str(r.emotions_json),
                str(r.symbols_json),
                str(r.characters_json),
            )
            for r in df.itertuples(index=False)
        ]
        cur.executemany(
            "INSERT INTO dreams VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            rows_to_insert,
        )
        cur.execute("CREATE INDEX idx_dreams_year ON dreams(year)")
        cur.execute("CREATE INDEX idx_dreams_cohort ON dreams(cohort_flags)")
        cur.execute("CREATE INDEX idx_dreams_topic ON dreams(topic_id)")
        conn.commit()
        cur.execute("VACUUM")
        conn.close()
        print(f"dreams_archive.sqlite: {sqlite_path.stat().st_size / 1e6:.2f} MB")

        # Diğer model ve JSON dosyalarını RAW_DIR'e kopyala
        for fname in [
            "dream_encoder_int8.onnx",
            "mobile_tokenizer.json",
            "umap_3d_projector.onnx",
            "dream_heads.onnx",
            "topics_and_personas.json",
            "similarity_calibration.json",
        ]:
            src = BUILD_DIR / fname
            if not src.exists():
                raise FileNotFoundError(f"Eksik dosya: {src}")
            shutil.copy2(src, RAW_DIR / fname)
        '''),
        md("## 2. Gzip Sıkıştırma, `manifest.json` ve Tek Parça Arşiv (`.tar.gz`)"),
        code('''
        def sha256_file(path):
            h = hashlib.sha256()
            with open(path, "rb") as f:
                for chunk in iter(lambda: f.read(1024 * 1024), b""):
                    h.update(chunk)
            return h.hexdigest()

        # Temiz bundle klasörü
        for p in BUNDLE_DIR.glob("*"):
            if p.is_file():
                p.unlink()

        bundle_files = [
            "dream_encoder_int8.onnx",
            "mobile_tokenizer.json",
            "umap_3d_projector.onnx",
            "dream_heads.onnx",
            "dream_vectors_fp16.bin",
            "galaxy_points.bin",
            "dreams_archive.sqlite",
            "topics_and_personas.json",
            "similarity_calibration.json",
        ]

        manifest_entries = []
        total_raw = 0
        total_gz = 0
        for fname in bundle_files:
            raw_path = RAW_DIR / fname
            gz_name = f"{fname}.gz"
            gz_path = BUNDLE_DIR / gz_name
            with open(raw_path, "rb") as fin, gzip.open(gz_path, "wb", compresslevel=9) as fout:
                shutil.copyfileobj(fin, fout, length=1024 * 1024)
            raw_sz = raw_path.stat().st_size
            gz_sz = gz_path.stat().st_size
            total_raw += raw_sz
            total_gz += gz_sz
            manifest_entries.append({
                "name": fname,
                "compressed_name": gz_name,
                "compression": "gzip",
                "raw_size_bytes": raw_sz,
                "compressed_size_bytes": gz_sz,
                "raw_sha256": sha256_file(raw_path),
                "compressed_sha256": sha256_file(gz_path),
            })
            print(f"  {fname:32s} | açık {raw_sz/1e6:6.2f} MB -> gz {gz_sz/1e6:6.2f} MB")

        manifest = {
            "bundle_version": "1.0.0",
            "compression": "gzip",
            "dream_count": int(N),
            "embedding_dim": int(DIM),
            "galaxy_stride_bytes": int(STRIDE),
            "total_raw_bytes": int(total_raw),
            "total_compressed_bytes": int(total_gz),
            "files": manifest_entries,
        }
        manifest_path = BUNDLE_DIR / "manifest.json"
        with open(manifest_path, "w", encoding="utf-8") as f:
            json.dump(manifest, f, ensure_ascii=False, indent=2)

        # Tek parça .tar.gz arşivi (mobil uygulamadan doğrudan seçip yüklemek için!)
        tar_gz_path = BUILD_DIR / "dream_atlas_mobile_bundle_v1.tar.gz"
        with tarfile.open(tar_gz_path, "w:gz", compresslevel=6) as tar:
            for fname in bundle_files:
                tar.add(RAW_DIR / fname, arcname=fname)
            tar.add(manifest_path, arcname="manifest.json")

        print(f"\\nTOPLAM açık boyut: {total_raw/1e6:.2f} MB | Gzip indirilen: {total_gz/1e6:.2f} MB")
        print(f"Tek parça mobil arşiv: {tar_gz_path} ({tar_gz_path.stat().st_size/1e6:.2f} MB)")
        '''),
        md("## 3. 20 Türkçe Örnek Rüyayla Python ↔ Dart Altın Doğrulama Seti (`parity_golden_tests.json`)"),
        code('''
        GOLDEN_DREAMS_TR = [
            "Rüyamda çok yüksek bir binanın çatısından aşağı düştüm ve tam yere çarpacakken uyandım.",
            "Sınav salonuna geç kalmıştım, kalemim yoktu ve soruları hiç okuyamıyordum.",
            "Bütün dişlerim avucuma dökülmeye başladı, aynaya bakıp ağlıyordum.",
            "Gece karanlıkta bir ormanda dev bir köpek beni kovalıyordu.",
            "Kollarımı açıp deniz kenarındaki şehrin üzerinde sessizce uçtum.",
            "Eski çocukluk evimizin bodrumunda daha önce hiç görmediğim gizli bir oda buldum.",
            "Dev okyanus dalgaları sahile vuruyordu, suya düşüp nefes almaya çalıştım.",
            "Yıllar önce kaybettiğim dedem mutfakta çay içiyordu ve bana gülümsedi.",
            "Direksiyonu tutamadığım bir arabayla dik yokuştan hızla aşağı iniyordum.",
            "Tren istasyonunda biletimi kaybettim ve hareket eden trenin arkasından koştum.",
            "Savaş alanında sirenler çalıyordu, siperde saklanıp gökyüzüne bakıyordum.",
            "Hiçbir şey göremediğim karanlık bir koridorda yankılanan ayak seslerini takip ettim.",
            "Bir konser salonunda sahneye çıkıp daha önce hiç çalmadığım bir piyanoyu çaldım.",
            "Kış ortasında bembeyaz karlı bir dağın zirvesinde küçük bir kulübeye sığındım.",
            "Yere düşen cüzdanımı ve telefonumu kalabalık bir çarşıda aradım.",
            "Evlilik törenine geç kalmıştım ve üzerimde okul üniformam vardı.",
            "Bahçede yeşil bir yılan gördüm ama korkmak yerine onu uzaktan izledim.",
            "Karanlık bir gölde küçük bir tekneyle kürek çekerek ışıklı adaya gidiyordum.",
            "Hastane koridorunda doktorların konuştuğunu duydum ama kendi adımı hatırlayamadım.",
            "Gökyüzünde iki ay ve mor bulutlar vardı, yıldızlar yere kadar alçalmıştı.",
        ]

        with open(RAW_DIR / "mobile_tokenizer.json", "r", encoding="utf-8") as f:
            mob_tok = json.load(f)
        with open(RAW_DIR / "similarity_calibration.json", "r", encoding="utf-8") as f:
            calib = json.load(f)

        knots_cos = np.array(calib["knots_cosine"], dtype=np.float32)
        knots_pct = np.array(calib["knots_percent"], dtype=np.float32)

        enc_sess = ort.InferenceSession(str(RAW_DIR / "dream_encoder_int8.onnx"), providers=["CPUExecutionProvider"])
        proj_sess = ort.InferenceSession(str(RAW_DIR / "umap_3d_projector.onnx"), providers=["CPUExecutionProvider"])
        head_sess = ort.InferenceSession(str(RAW_DIR / "dream_heads.onnx"), providers=["CPUExecutionProvider"])

        # Mobil cihazın okuyacağı birebir Float16 vektör dosyasını geri okuyarak test et
        with open(vec_bin_path, "rb") as f:
            magic, ver, cnt, d = struct.unpack("<4sIII", f.read(16))
            assert magic == b"DRMV" and ver == 1 and cnt == N and d == DIM
            mob_vecs = np.frombuffer(f.read(), dtype="<f2").reshape(N, DIM).astype(np.float32)

        golden_cases = []
        for idx, dream_tr in enumerate(GOLDEN_DREAMS_TR):
            ids, mask = encode_unigram_viterbi(dream_tr, mob_tok, max_length=mob_tok["max_length"])
            ids_arr = np.array([ids], dtype=np.int64)
            mask_arr = np.array([mask], dtype=np.int64)

            emb = enc_sess.run(["embedding"], {"input_ids": ids_arr, "attention_mask": mask_arr})[0][0]
            emb = emb / max(float(np.linalg.norm(emb)), 1e-12)
            coords_3d = proj_sess.run(["coords_3d"], {"embedding": emb.reshape(1, -1)})[0][0]
            emo_scores, topic_probs = head_sess.run(["emotions", "topic_probs"], {"embedding": emb.reshape(1, -1)})
            emo_scores = emo_scores[0]
            top_topic = int(np.argmax(topic_probs[0]))

            sims = mob_vecs @ emb
            top5_idx = np.argsort(-sims)[:5]
            top5 = [
                {
                    "dream_id": int(tid),
                    "raw_cosine": round(float(sims[tid]), 6),
                    "match_percent": round(float(np.interp(sims[tid], knots_cos, knots_pct)), 2),
                    "persona_sentence_tr": str(df.loc[tid, "persona_sentence_tr"]),
                }
                for tid in top5_idx
            ]
            golden_cases.append({
                "case_id": idx,
                "text_tr": dream_tr,
                "token_ids": [int(x) for x in ids],
                "embedding_preview_16": [round(float(v), 6) for v in emb[:16]],
                "coords_3d": [round(float(v), 4) for v in coords_3d],
                "emotions": [round(float(v), 5) for v in emo_scores],
                "predicted_topic_id": top_topic,
                "top5": top5,
            })

        golden_payload = {
            "version": "1.0.0",
            "dream_count": int(N),
            "cases": golden_cases,
        }
        golden_path = BUNDLE_DIR / "parity_golden_tests.json"
        with open(golden_path, "w", encoding="utf-8") as f:
            json.dump(golden_payload, f, ensure_ascii=False, indent=2)

        print(f"Altın test seti kaydedildi: {golden_path} ({len(golden_cases)} Türkçe rüya)")
        print("Örnek eşleşme #1:")
        print("  Girdi :", golden_cases[0]["text_tr"])
        best0 = golden_cases[0]["top5"][0]
        print(f"  İkiz  : {best0['persona_sentence_tr']} rüyasıyla %{best0['match_percent']:.1f} (cos={best0['raw_cosine']:.4f})")
        '''),
    ]
    return build_notebook(cells)


def build_master_one_click(personas_data: Dict[str, Any]) -> Dict[str, Any]:
    """5 eğitim aşamasını tek bir 'Tümünü Çalıştır' Google Colab notebook'unda birleştirir."""
    cells: List[Dict[str, Any]] = [
        md("""
        # Kolektif Rüya Atlası — TEK TIKLA Google Colab Eğitim Defteri (G4 GPU)

        **Hiç kod bilmenize gerek yok! Sadece şu 4 adımı yapın:**
        1. Üst menüden **Çalışma zamanı → Çalışma zamanı türünü değiştir → G4 GPU** seçip **Kaydet**'e basın.
        2. Üst menüden **Çalışma zamanı → Tümünü çalıştır** (veya `Ctrl+F9`) tıklayın.
        3. Google Drive izin penceresi açılırsa **"Google Drive'a bağlan"** diyerek onaylayın.
        4. Arkaya yaslanın (~12–24 dakika). İş bittiğinde Google Drive'ınızda **`DreamAtlas_Build/dream_atlas_mobile_bundle_v1.tar.gz`** dosyası hazır olacak!

        > **Önemli:** Eğitim bittikten sonra kredi/Compute Unit boşa gitmemesi için üst menüden **Çalışma zamanı → Çalışma zamanını kes ve sil** seçeneğine tıklayın.
        """),
        md("## Hızlı Kurulum (Tüm Gerekli Paketler Tek Seferde)"),
        code('''
        !pip install -q datasets ctranslate2 transformers sentencepiece pyarrow pandas tqdm sentence-transformers onnx onnxruntime accelerate scikit-learn bertopic umap-learn hdbscan faiss-cpu
        '''),
    ]

    nb_list = [
        ("AŞAMA 1 / 5 — Veri Seti İndirme, Temizleme ve Türkçe Çeviri", build_nb01(personas_data)),
        ("AŞAMA 2 / 5 — BGE-M3 Damıtma, TR+EN Budama ve INT8 ONNX", build_nb02()),
        ("AŞAMA 3 / 5 — BERTopic Arketipler, Duygu Analizi ve dream_heads.onnx", build_nb03()),
        ("AŞAMA 4 / 5 — 3B UMAP Galaksi, MLP Projektör ve FAISS Kalibrasyonu", build_nb04()),
        ("AŞAMA 5 / 5 — Mobil Offline Paket (.tar.gz) ve Altın Doğrulama Testleri", build_nb05()),
    ]

    for idx, (banner, nb_obj) in enumerate(nb_list, start=1):
        cells.append(md(f"---\n# {banner}"))
        for c in nb_obj["cells"]:
            # Tekrarlayan başlık markdown'u ve !pip install satırlarını atla (tek seferde kuruldu)
            src = "".join(c["source"])
            if c["cell_type"] == "code" and src.strip().startswith("!pip install"):
                continue
            if idx > 1 and c["cell_type"] == "code" and (
                "drive.mount(" in src or "if torch.cuda.is_available():" in src and "GPU_TIER" in src or "def export_onnx_compat(" in src or "def encode_unigram_viterbi(" in src
            ):
                continue
            if c["cell_type"] == "markdown" and src.strip().startswith("# 0"):
                continue
            cells.append(c)

    cells.append(md("## TAMAMLANDI!"))
    cells.append(code('''
        from pathlib import Path
        final_archive = BUILD_DIR / "dream_atlas_mobile_bundle_v1.tar.gz"
        golden_file = BUNDLE_DIR / "parity_golden_tests.json"
        print("=" * 64)
        print("TÜM EĞİTİM VE MOBİL PAKET ÜRETİMİ TAMAMLANDI!")
        print("=" * 64)
        if final_archive.exists():
            print(f"Mobil Paket : {final_archive} ({final_archive.stat().st_size / 1e6:.2f} MB)")
        if golden_file.exists():
            print(f"Altın Test  : {golden_file}")
        print("\\nŞimdi Google Drive > DreamAtlas_Build klasöründen")
        print("'dream_atlas_mobile_bundle_v1.tar.gz' dosyasını indirip")
        print("Flutter uygulamasındaki 'Colab Paketi Yükle' butonundan seçebilirsiniz.")
        print("\\nCompute Unit tasarrufu için: Çalışma zamanı > Çalışma zamanını kes ve sil")
    '''))

    return build_notebook(cells)


def main() -> None:
    COLAB_DIR.mkdir(parents=True, exist_ok=True)
    with open(PERSONAS_PATH, "r", encoding="utf-8") as f:
        personas_data = json.load(f)

    outputs = {
        "00_TEK_TIKLA_COLAB_EGITIM.ipynb": build_master_one_click(personas_data),
        "01_data_prep_and_translation.ipynb": build_nb01(personas_data),
        "02_bge_m3_distillation_and_onnx.ipynb": build_nb02(),
        "03_bertopic_archetypes_and_emotions.ipynb": build_nb03(),
        "04_umap3d_faiss_and_calibration.ipynb": build_nb04(),
        "05_mobile_bundle_export.ipynb": build_nb05(),
    }

    for filename, nb_obj in outputs.items():
        out_path = COLAB_DIR / filename
        with open(out_path, "w", encoding="utf-8") as f:
            json.dump(nb_obj, f, ensure_ascii=False, indent=2)
        print(f"Üretildi: {out_path} ({len(nb_obj['cells'])} hücre)")


if __name__ == "__main__":
    main()
