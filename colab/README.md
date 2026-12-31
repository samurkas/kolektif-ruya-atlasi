# Kolektif Rüya Atlası — Google Colab Eğitim Fabrikası Rehberi

## Yeni Başlayanlar İçin Tek Dosyayla Çalıştırma (En Kolay Yol)

5 ayrı dosya yüklemekle uğraşmadan tek seferde eğitimi başlatmak için **`00_TEK_TIKLA_COLAB_EGITIM.ipynb`** dosyasını kullanın:

1. [colab.research.google.com](https://colab.research.google.com/) adresini açın.
2. **Dosya → Not defteri yükle** deyip `colab/00_TEK_TIKLA_COLAB_EGITIM.ipynb` dosyasını yükleyin.
3. Üst menüden **Çalışma zamanı → Çalışma zamanı türünü değiştir → G4 GPU** seçin.
4. **Çalışma zamanı → Tümünü çalıştır** tıklayın ve açılan Google Drive izin penceresini onaylayın.
5. Bittiğinde (~12–24 dk) Google Drive'ınızdaki **`DreamAtlas_Build/dream_atlas_mobile_bundle_v1.tar.gz`** dosyasını indirip Flutter uygulamasındaki **"Colab Paketi Yükle"** butonundan seçin.
6. Kredi/Compute Unit tasarrufu için **Çalışma zamanı → Çalışma zamanını kes ve sil** yapın.

---

Bu klasördeki 5 modüler notebook ise aynı hattı adım adım çalıştırmak isteyenler içindir: UC Santa Cruz **DreamBank** arşivini (22.000+ gerçek insan rüyası) indirir, önceden Türkçeye çevirir, `BAAI/bge-m3` öğretmen modelden mobil dostu INT8 ONNX öğrenci modele damıtır, `BERTopic` sembolik arketipleri ile 5 eksenli duygu analizini çıkarır, 3B UMAP galaksi uzayını kurar ve **Flutter mobil uygulamasının %100 internetsiz çalışacağı** tek parça `.tar.gz` offline paketi üretir.

---

## 1. Colab Donanım Hazırlığı

1. [Google Colab](https://colab.research.google.com/) adresini açın.
2. Notebook'ları sırayla **Dosya → Not defteri yükle** ile açın.
3. Her notebook'u çalıştırmadan önce:  
   **Çalışma zamanı → Çalışma zamanı türünü değiştir → G4 GPU** (NVIDIA RTX PRO 6000 Blackwell — 96 GB VRAM) seçeneğini işaretleyin.
   *(Kod içindeki otomatik donanım profilleyici L4/A100/T4 kartlarıyla da geriye dönük uyumludur; G4 algılandığında `bfloat16`, `TF32` ve yüksek `batch_size` otomatik açılır.)*
4. İlk hücre Google Drive'ınızı `/content/drive/MyDrive/DreamAtlas_Build` klasörüne bağlar. Tüm ara çıktılar ve *checkpoint* dosyaları otomatik olarak burada saklanır; oturum kopsa bile tekrar çalıştırdığınızda kaldığı yerden devam eder.

> **İsteğe Bağlı:** `data/series_personas.json` dosyasını Drive'da `/content/drive/MyDrive/DreamAtlas_Build/series_personas.json` yoluna yükleyebilirsiniz. Yüklemezseniz bile Notebook 01 kendi içine gömülü persona sözlüğünü otomatik kullanır.

---

## 2. Çalıştırma Sırası ve Tahmini Süreler (G4 GPU — 96 GB VRAM)

| Sıra | Notebook | Yaptığı İş | Tahmini Süre (G4) | Ana Çıktılar (`DreamAtlas_Build/`) |
| :---: | :--- | :--- | :---: | :--- |
| **1** | `01_data_prep_and_translation.ipynb` | 2 Hugging Face veri setini birleştirme, MinHash tekilleştirme, persona eşleştirme ve `CTranslate2` (NLLB-200, `batch=384`) ile tüm rüyaları Türkçeye çevirme | ~3–6 dk | `dreams_bilingual.parquet`, `series_personas.json` |
| **2** | `02_bge_m3_distillation_and_onnx.ipynb` | `BAAI/bge-m3` öğretmen vektörler (`BF16`, `batch=256`), `MiniLM-L12` damıtma (`batch=256`, 4 epoch), TR+EN vocab budama, INT8 ONNX + `Recall@5` kalite kapısı | ~5–9 dk | `dream_encoder_int8.onnx`, `mobile_tokenizer.json`, `student_onnx_embeddings_384.npy` |
| **3** | `03_bertopic_archetypes_and_emotions.ipynb` | `BERTopic` (50–70 sembolik arketip), 5 eksenli duygu profili (`batch=256`), karakter etiketleri ve `dream_heads.onnx` (`batch=512`) | ~2–4 dk | `dream_heads.onnx`, `topics_and_personas.json`, `dreams_enriched.parquet` |
| **4** | `04_umap3d_faiss_and_calibration.ipynb` | 3B `UMAP`, parametrik `umap_3d_projector.onnx` MLP (`batch=512`), `FAISS IndexFlatIP` doğrulama ve `% Örtüşme` kantil kalibrasyonu | ~2–3 dk | `umap_3d_projector.onnx`, `faiss_flat_ip.index`, `similarity_calibration.json`, `dreams_atlas.parquet` |
| **5** | `05_mobile_bundle_export.ipynb` | `dream_vectors_fp16.bin` (`DRMV`), `galaxy_points.bin` (`DRMG`), `dreams_archive.sqlite`, Gzip sıkıştırma, SHA-256 `manifest.json` ve 20 Türkçe altın test | ~1–2 dk | `mobile_bundle/*`, `dream_atlas_mobile_bundle_v1.tar.gz`, `parity_golden_tests.json` |

> **Toplam tahmini süre (G4 GPU):** ~12–24 dakika. İş bittiğinde Compute Unit tasarrufu için Colab'dan **Çalışma zamanı → Çalışma zamanını kes ve sil** yapmayı unutmayın.

---

## 3. Üretilen Mobil Offline Paket (`DreamAtlas_Build/mobile_bundle/`)

Notebook 05 bittiğinde şu dosyalar hazır olur:

- `dream_encoder_int8.onnx.gz` (~35–55 MB) — TR+EN budanmış, INT8 damıtılmış embedding modeli
- `mobile_tokenizer.json.gz` (~1–2 MB) — Saf Dart Viterbi Unigram tokenizer sözlüğü
- `umap_3d_projector.onnx.gz` (~0.3 MB) — 384-d → 3B `(x, y, z)` MLP projektörü
- `dream_heads.onnx.gz` (~0.4 MB) — 5 eksenli duygu + arketip olasılık başlığı
- `dream_vectors_fp16.bin.gz` (~12–15 MB) — `DRMV` başlıklı Float16 L2-normalize vektör matrisi
- `galaxy_points.bin.gz` (~0.3 MB) — `DRMG` başlıklı 20-byte hizalı 3B yıldız dizisi
- `dreams_archive.sqlite.gz` (~18–38 MB) — İndeksli salt-okunur TR/EN DreamBank arşivi
- `topics_and_personas.json.gz` — Arketip başlıkları, renkleri, semboller ve tarihsel personalar
- `similarity_calibration.json.gz` — Monotonik `% örtüşme` kantil kalibrasyon düğümleri
- `manifest.json` — Tüm dosyaların sürüm, açık/sıkışık boyut ve SHA-256 özetleri
- `parity_golden_tests.json` — Flutter ↔ Python birebir eşleşme testi için 20 Türkçe örnek rüya

---

## 4. Paketi Uygulamaya Bağlama & Ücretsiz Yayınlama

1. **Ücretsiz CDN Dağıtımı (Önerilen):**  
   `mobile_bundle/` klasöründeki dosyaları ücretsiz bir **Hugging Face Dataset** deposuna veya **GitHub Releases** sürümüne yükleyin. Flutter uygulaması ilk açılışta `manifest.json` üzerinden tek seferlik indirip SHA-256 doğrulaması yaparak cihazda açar.
2. **Yerel Geliştirme / Test:**  
   İndirdiğiniz `mobile_bundle/` klasörünü (ve `parity_golden_tests.json` dosyasını) bilgisayarınızda bir sonraki aşamada kurulacak Flutter projesindeki test klasörüne kopyalayarak uçak modunda doğrulama yapabilirsiniz.

---

## 5. Yerel Doğrulama (Bilgisayarınızda)

Notebook'ları yeniden üretmek veya sözdizimi/ikili format doğrulaması yapmak için:

```powershell
python colab/build_notebooks.py
python colab/verify_pipeline_specs.py
```
