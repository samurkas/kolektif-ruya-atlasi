<p align="center">
  <img src="mobile_app/store_assets/play_store_icon_512.png" alt="Kolektif Rüya Atlası Logo" width="140" />
</p>

<h1 align="center">Kolektif Rüya Atlası (DreamBank)</h1>

<p align="center">
  UC Santa Cruz <strong>DreamBank</strong> arşivindeki 1930'lardan günümüze <strong>29.937 gerçek insan rüyasını</strong> cep telefonunda 3B semantik bir galakside haritalayan, <strong>%100 cihaz içi (internetsiz)</strong> çalışan Flutter mobil uygulaması.
</p>

---

## Ne Yapar?

- **Tarihsel Rüya İkizi:** Sabah yazdığınız Türkçe (veya İngilizce) rüyayı telefonun kendi işlemcisinde vektörleştirir ve *"Senin rüyan, 1964'te yaşamış 22 yaşındaki bir üniversite öğrencisinin rüyasıyla %91 örtüşüyor"* şeklinde tarihsel rüya ikizinizi bulur.
- **3B Semantik Galaksi (Three.js + Özel GLSL Shader):** 29.937 rüya yıldızını tek *draw call* ile 60/120 FPS'te 3B uzayda çizer; rüya ikizinizle aranızda akan altın ışık köprüsü kurar.
- **Dönem & Kohort Filtreleri:** 1910–2020 yıl aralığı sürgüsü ve 6 kohort (*Savaş & Gaziler, Görme Engelliler, 40+ Yıllık Günlükler, Öğrenciler & Gençler, Bilim & Sanat, Tümü*).
- **Sembolik Arketipler & 5 Eksenli Duygu Radarı:** `BERTopic` sembol kümeleri, Türkçe/İngilizce arşiv metni geçişi ve 5 eksenli karşılaştırmalı duygu radar grafiği (*Korku/Kaygı, Hayret/Merak, Hüzün/Özlem, Öfke/Çatışma, Huzur/Neşe*).
- **Kişisel Rüya Günlüğü & Takımyıldızı:** Kendi sabah rüyalarınızı cihaz içi SQLite'ta saklar ve 3B uzayda kendi yıldız takımyıldızınızı oluşturur.
- **%100 Gizlilik & Sıfır API Maliyeti:** Tüm 29.937 rüya arşivi ve INT8 ONNX modelleri uygulamanın içine gömülüdür (Seçenek B); hiçbir rüya metni sunucuya çıkmaz.

---

## Mimari ve Dizin Yapısı

```text
DreamBank/
├── PLAN.md                              # Uçtan uca teknik mimari ve yol haritası
├── data/
│   └── series_personas.json             # 89 DreamBank serisi için Türkçe persona & kohort sözlüğü
├── colab/
│   ├── 00_TEK_TIKLA_COLAB_EGITIM.ipynb  # Tek tıkla G4/A100 GPU Colab eğitim defteri
│   ├── 01_..05_*.ipynb                  # Modüler veri, BGE-M3 damıtma, BERTopic, UMAP & paketleme defterleri
│   ├── build_notebooks.py               # Notebook üretici
│   └── verify_pipeline_specs.py         # AST, sözdizimi ve ikili format doğrulayıcı
├── scripts/
│   ├── package_embedded_bundle.py       # 29.937 rüyalık Colab paketini mobile_app/assets/atlas_bundle içine gömer
│   ├── generate_seed_bundle.py          # Test/geliştirme tohum paketi ve parity fikstürü üretici
│   └── generate_app_icons.py            # Yedek vektör/piksel ikon üretici
└── mobile_app/                          # Flutter uygulaması (Öncelikli: Google Play Android v1.0)
    ├── assets/atlas_bundle/             # Gömülü 29.937 rüya (.gz): ONNX, FP16 vektörler, DRMG, SQLite
    ├── assets/galaxy_viewer/            # Çevrimdışı Three.js + GLSL 3B galaksi motoru
    ├── lib/ml/                          # Saf Dart Viterbi Tokenizer, ONNX Runtime, kalıcı Isolate arama
    ├── lib/features/                    # Onboarding, 3B Galaksi, Sabah Rüyası, İkiz Analiz & Günlük
    ├── PRIVACY_POLICY_TR.md             # Google Play gizlilik politikası
    └── GOOGLE_PLAY_RELEASE_GUIDE.md     # Upload keystore ve Play Console çıkış rehberi
```

---

## Yapay Zeka & Veri Hattı

1. **Veri Kaynakları:** `DReAMy-lib/DreamBank-dreams-en` + `gustavecortal/DreamBank-annotated` -> temizleme ve MinHash tekilleştirme sonrası **29.937 benzersiz rüya**.
2. **Önceden Türkçe Çeviri:** `facebook/nllb-200-distilled-600M` (`CTranslate2`) ile tüm arşiv Colab'da önceden Türkçeye çevrilir (mobilde 0 ms çeviri gecikmesi).
3. **Çapraz Dil Damıtma & Budama:** `BAAI/bge-m3` öğretmen modelden damıtılmış, TR+EN 45.000 token'a budanmış INT8 ONNX (`dream_encoder_int8.onnx`, ~39.4 MB açık / ~25.6 MB gzip).
4. **Arketip, Duygu & 3B Uzay:** `BERTopic` sembolik kümeleri, `dream_heads.onnx` (5 duygu + arketip) ve `umap_3d_projector.onnx` (384-d → 3B `(x, y, z)`).
5. **Cihaz İçi Arama:** Kalıcı arka plan Dart `Isolate` üzerinde Float16 lookup tablosu ve `uint16` kohort bitmask ile **< 20 ms** arama.

---

## Yerel Geliştirme ve Derleme

### Testler ve Statik Analiz

```powershell
cd mobile_app
flutter --no-version-check analyze
flutter --no-version-check test
```

### Android Release APK ve Google Play App Bundle (`.aab`) Derleme

```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
cd mobile_app
flutter --no-version-check build appbundle --release
flutter --no-version-check build apk --release
```

Mağaza imzalama (`key.properties`) ve Google Play Console *Data Safety* adımları için [GOOGLE_PLAY_RELEASE_GUIDE.md](mobile_app/GOOGLE_PLAY_RELEASE_GUIDE.md) dosyasına bakın.
