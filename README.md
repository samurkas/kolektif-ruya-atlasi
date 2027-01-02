<p align="center">
  <img src="mobile_app/store_assets/play_store_icon_512.png" width="140" alt="Dream Bank Logo" />
</p>

<h1 align="center">Dream Bank — Rüya İkizini Bul</h1>

<p align="center">
  <strong>UC Santa Cruz DreamBank (29.937 gerçek insan rüyası) · %100 Cihaz İçi Yapay Zeka · 3B Semantik Galaksi</strong>
</p>

---

## Nedir?

**Dream Bank (Kolektif Rüya Atlası)**, 1900'den günümüze farklı yaş, meslek ve dönemlerden insanların uyandıkları anda kaleme aldığı **29.937 gerçek rüyayı** cep telefonunda **3B interaktif bir uzaya** haritalayan çevrimdışı Flutter mobil uygulamasıdır.

Kullanıcı sabah uyandığında gördüğü rüyayı Türkçe yazar. Telefonun kendi işlemcisi (INT8 ONNX + arka plan Isolate SIMD vektör arama) milisaniyeler içinde rüyayı 3B semantik uzaya yerleştirir ve tarihsel rüya ikizini bulur:

> *"Senin rüyan, 1947–1950'de yaşamış 20'li yaşlarında bir üniversite öğrencisi erkeğinin rüyasıyla **%87 örtüşüyor**."*

### Öne Çıkan Özellikler
- **%100 Çevrimdışı & Sıfır API Maliyeti:** Tüm yapay zeka modelleri ve 29.937 rüya arşivi (`71 MB` gzip sıkıştırılmış gömülü paket) doğrudan uygulamanın içindedir. Rüyalar asla telefonda dışarı çıkmaz.
- **3B Three.js WebGL Galaksi:** Özel GLSL shader ile 29.937 yıldızı tek *draw call*'da 60/120 FPS çizer; altın Bezier bağ ışını, akan enerji parçacıkları, seçili yıldız halkası ve kamera uçuşu içerir.
- **Tarihsel Dönem & Kohort Filtreleri:** 1910–2020 yıl sürgüsü ve 6 kohort filtresi (*Savaş & Gaziler, Görme Engelliler, 40+ Yıllık Günlükler, Öğrenciler & Gençler, Bilim & Sanat, Tümü*).
- **Sembolik Arketip & 5 Eksenli Duygu Radarı:** BERTopic ile çıkarılmış sembol kümeleri, TR/EN orijinal metin geçişi, *"Neden Örtüşüyor?"* özeti ve 5 eksenli karşılaştırmalı duygu radar grafiği.
- **Kişisel Rüya Günlüğü & Takımyıldızı:** Kullanıcının kendi sabah rüyaları yerel SQLite veritabanında tutulur ve 3B galakside kişisel takımyıldızı olarak izlenir.

---

## Proje Mimarisi

```text
DreamBank/
├── colab/                               # Google Colab eğitim fabrikası (G4 / A100 uyumlu)
│   ├── 00_TEK_TIKLA_COLAB_EGITIM.ipynb  # Tek tıkla tüm eğitim + paketleme
│   ├── 01_data_prep_and_translation.ipynb
│   ├── 02_bge_m3_distillation_and_onnx.ipynb
│   ├── 03_bertopic_archetypes_and_emotions.ipynb
│   ├── 04_umap3d_faiss_and_calibration.ipynb
│   ├── 05_mobile_bundle_export.ipynb
│   ├── build_notebooks.py
│   └── verify_pipeline_specs.py
├── data/
│   └── series_personas.json             # 89 DreamBank serisi için Türkçe persona sözlüğü
├── scripts/
│   ├── package_embedded_bundle.py       # 29.937 rüyalık .gz gömülü paket hazırlayıcı
│   ├── generate_seed_bundle.py          # Birim test fikstürü üreticisi
│   └── generate_app_icons.py
└── mobile_app/                          # Flutter (Öncelik: Google Play Android v1.0)
    ├── assets/atlas_bundle/             # Gömülü 29.937 rüyalık sıkıştırılmış paket (71 MB)
    ├── assets/galaxy_viewer/            # Çevrimdışı Three.js + GLSL shader
    ├── lib/
    │   ├── core/                        # Tema, kohort sabitleri, akışlı BundleManager
    │   ├── data/                        # Modeller + salt-okunur arşiv & kişisel günlük SQLite
    │   ├── galaxy_3d/                   # WebView köprüsü & Riverpod durum kontrolcüsü
    │   ├── ml/                          # Saf Dart Viterbi Tokenizer, ONNX, kalıcı Isolate arama
    │   └── features/                    # Onboarding, 3B Galaksi, Rüya Girişi, İkiz & Radar, Günlük
    └── test/                            # Python <-> Dart %100 parity & SQLite & widget testleri
```

---

## Geliştirme ve Derleme

### 1. Test ve Statik Analiz
```powershell
cd mobile_app
flutter --no-version-check analyze
flutter --no-version-check test
```

### 2. Android APK / Google Play App Bundle (`.aab`) Derleme
```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
cd mobile_app
flutter --no-version-check build apk --release
flutter --no-version-check build appbundle --release
```

Ayrıntılı mağaza yayın adımları için [GOOGLE_PLAY_RELEASE_GUIDE.md](mobile_app/GOOGLE_PLAY_RELEASE_GUIDE.md), [GOOGLE_PLAY_ASO_LISTING.md](mobile_app/GOOGLE_PLAY_ASO_LISTING.md) ve [PRIVACY_POLICY_TR.md](mobile_app/PRIVACY_POLICY_TR.md) dosyalarına bakın.
