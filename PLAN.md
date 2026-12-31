# Kolektif Rüya Atlası — Detaylı Proje Planı

> **Kaynak Arşiv:** DreamBank (UC Santa Cruz — 1930'lardan günümüze 22.000+ gerçek insan rüyası)  
> **Hedef Platform:** Öncelikli Çıkış: **Google Play (Android v1.0)** → İkinci Faz: **App Store (iOS v1.1)** — **Flutter** tek kod tabanı  
> **Çalışma Modeli:** **%100 Cihaz İçi (İnternetsiz / Tam Offline)** — Sıfır ücretli API, sıfır sunucu maliyeti, tam gizlilik  
> **3B Görselleştirme:** Yerel paketlenmiş **Three.js (WebGL2) + Özel GLSL Shader**

---

## 1. Proje Vizyonu ve Ürün Özeti

**Kolektif Rüya Atlası**, UC Santa Cruz tarafından derlenen ve 1930'lardan günümüze savaş dönemi gazileri, görme engelli bireyler, üniversite öğrencileri, bilim insanları ve 40–50 yıllık tek kişi günlükleri gibi eşsiz alt kümeleri içeren **DreamBank** arşivini cep telefonunda yaşanabilir bir 3B semantik evrene dönüştüren mobil uygulamadır.

Kullanıcı sabah uyandığında gördüğü rüyayı Türkçe (veya İngilizce) olarak yazar. Uygulama, rüyayı milisaniyeler içinde cihazın kendi işlemcisinde vektörleştirir, 3B uzaya yerleştirir ve şu tarz bir eşleşme sunar:

> *"Senin rüyan, 1964'te yaşamış 22 yaşındaki bir üniversite öğrencisinin rüyasıyla **%91 örtüşüyor**."*

### Temel Tasarım İlkeleri
- **%100 Offline & Gizlilik Öncelikli:** Rüyalar en mahrem kişisel verilerdir. İlk açılışta tek seferlik indirilen şifresiz açık veri/model paketi dışında hiçbir ağ çağrısı yapılmaz; yazılan hiçbir rüya cihazdan dışarı çıkmaz.
- **Sıfır Çeviri Gecikmesi:** İngilizce DreamBank rüyalarının tamamı Google Colab'da açık kaynak çeviri modeliyle önceden Türkçeye çevrilir; telefonda 300 MB'lık bir çeviri modeli çalıştırmaya gerek kalmaz.
- **Tek Kod Tabanı, Yüksek Performans:** Flutter + `flutter_onnxruntime` + arka plan Dart `Isolate` üzerinde `Float32x4` SIMD vektör araması + tek *draw call* ile 22.500+ yıldız çizen özel GLSL shader.
- **Kademeli Mağaza Çıkışı (Android-First):** Geliştirme, cihaz testleri (`XNNPACK` / Android System WebView WebGL2) ve ilk mağaza yayını **Google Play (Android v1.0)** odaklı yapılır. Flutter tek kod tabanı ve iOS uyumlu bellek bütçesi (`< 260 MB` RAM) baştan korunduğu için, Google Play yayını ve saha doğrulaması sonrasında ek mimari değişiklik olmadan **App Store (iOS v1.1)** çıkışına geçilir.

### İlk Sürüm (v1) Özellik Kapsamı
1. **3B Semantik Rüya Galaksisi & Tarihsel Rüya İkizi:** 22.500+ gerçek rüya yıldızı arasında gezinme ve yüzdesel örtüşme kartı.
2. **Dönem ve Kohort Filtreleri:** Savaş dönemi / gaziler, görme engelli bireyler, 1930–2020 yılları, 40+ yıllık günlükler, üniversite öğrencileri ve bilim insanları / sanatçılar.
3. **Sembolik Arketip ve Duygu Profili:** BERTopic sembol kümeleri, 5 eksenli karşılaştırmalı duygu radarı ve karakter etiketleri.
4. **Kişisel Rüya Günlüğü & Takımyıldızı:** Kullanıcının kendi sabah rüyalarını yerel SQLite'a kaydetmesi ve 3B galakside yalnızca kendisine ait kronolojik yıldız kümesini / takımyıldızını görmesi.

---

## 2. Uçtan Uca Sistem Mimarisi

```mermaid
flowchart TD
    subgraph COLAB["Aşama A: Google Colab G4 GPU (Blackwell 96 GB) Eğitim Fabrikası"]
        DS1["DReAMy-lib/DreamBank-dreams-en<br/>(~22.400 rüya)"]
        DS2["gustavecortal/DreamBank-annotated<br/>(~28.000 etiketli kayıt)"]
        CLEAN["Birleştirme, MinHash Tekilleştirme<br/>& series_personas.json Eşleştirme"]
        TRANS["CTranslate2 Toplu Çeviri (EN -> TR)<br/>NLLB-200 / opus-mt-tc-big-en-tr"]
        TEACHER["Öğretmen Model: BAAI/bge-m3<br/>(1024-d, FP16 Referans Vektörler)"]
        STUDENT["Öğrenci Damıtma (MSE + MNRL)<br/>TR+EN Vocab Budama + INT8 ONNX"]
        BERTOPIC["BERTopic (50-75 Arketip)<br/>+ 5 Eksenli Duygu Başlığı (dream_heads.onnx)"]
        UMAP3D["3B UMAP + Parametrik MLP<br/>(umap_3d_projector.onnx)"]
        FAISS["FAISS IndexFlatIP Doğrulama<br/>& % Örtüşme Kantil Kalibrasyonu"]
        PACK["Parquet -> SQLite, FP16 Vektör,<br/>galaxy_points.bin & Altın Testler"]

        DS1 --> CLEAN
        DS2 --> CLEAN
        CLEAN --> TRANS
        TRANS --> TEACHER
        TEACHER --> STUDENT
        STUDENT --> BERTOPIC
        STUDENT --> UMAP3D
        STUDENT --> FAISS
        BERTOPIC --> PACK
        UMAP3D --> PACK
        FAISS --> PACK
    end

    subgraph DIST["Aşama B: Ücretsiz Statik Dağıtım (CDN)"]
        HF["Hugging Face Dataset Repo / GitHub Releases<br/>Zstd Sıkıştırılmış Paket + manifest.json + SHA-256"]
        PACK --> HF
    end

    subgraph MOBILE["Aşama C: Flutter Mobil Uygulama (iOS & Android — %100 Offline)"]
        INPUT["Kullanıcı Sabah Rüyası (TR/EN)"]
        TOK["Saf Dart Tokenizer<br/>(tokenizer.json)"]
        ORT["flutter_onnxruntime<br/>(Encoder + 3B MLP + Heads)"]
        ISO["Dart Isolate: Float32x4 SIMD Arama<br/>(dream_vectors_fp16.bin + Bitmask)"]
        SDB["Salt-Okunur dreams_archive.sqlite<br/>(TR/EN Metin, Persona, Semboller)"]
        JDB["Yazılabilir user_dream_journal.sqlite<br/>(Kişisel Günlük & Takımyıldızı)"]
        GL["Yerel Three.js WebGL2<br/>(Özel GLSL Shader — 60/120 FPS)"]

        HF -. "Tek Seferlik İndirme" .-> ORT
        HF -. "Tek Seferlik İndirme" .-> ISO
        HF -. "Tek Seferlik İndirme" .-> SDB
        INPUT --> TOK --> ORT
        ORT --> ISO
        ORT --> GL
        ISO --> SDB
        ISO --> JDB
        SDB --> GL
        JDB --> GL
    end
```

---

## 3. Faz 1: Veri Seti Kaynakları ve Tarihsel Persona Mühendisliği

### 3.1 Açık Veri Setleri (Hugging Face)
Proje, doğrudan doğrulanabilir iki açık DreamBank kaynağını birleştirerek hem zengin metin kapsamı hem de yapılandırılmış psikolojik etiketler elde eder:

| Veri Seti | Yaklaşık Boyut | Temel Sütunlar | Kullanım Amacı |
| :--- | :---: | :--- | :--- |
| `DReAMy-lib/DreamBank-dreams-en` | ~22.400 satır | `series`, `dreams`, `gender`, `year` | Ana İngilizce rüya metinleri, yıl ve seri bilgisi |
| `gustavecortal/DreamBank-annotated` | ~28.000 satır | Rüya metni, `series`, karakter & duygu anotasyonları | Hall/Van de Castle karakter ve duygu sinyalleri |

### 3.2 Birleştirme, Tekilleştirme ve Kalite Filtresi
- **Normalizasyon:** Küçük harf dönüşümü, fazla boşluk/satır sonu ve DreamBank özel kodlarının (`[?]`, satır başı tarih başlıkları vb.) temizlenmesi.
- **Tekilleştirme:** Normalize metin özeti + **MinHash (Jaccard > 0.95)** eşiğiyle iki veri seti arasındaki birebir ve neredeyse aynı kayıtların tekilleştirilmesi.
- **Kalite Eşiği:** 15 kelimeden kısa, bozuk veya anlam bütünlüğü olmayan parçalı kayıtların elenmesi.
- **Hedef Net Arşiv:** **~22.500 – 25.000** benzersiz, metadata ile zenginleştirilmiş insan rüyası.

### 3.3 Tarihsel Persona Sözlüğü (`data/series_personas.json`)
DreamBank'teki **~75+ `series_id`** (ör. `vietnam_vet`, `blind-f`, `blind-m`, `dorothea` [53 yıllık günlük], `emma` [48 yıllık günlük], `barb`, `izzy`, `alta`, `hall_male`, `hall_female`, `ucsc_women`, `natural_scientist` vb.) için elle doğrulanmış bir Türkçe persona sözlüğü oluşturulur.

Her kayıt şu yapılandırılmış şemayı izler:

```json
{
  "series_id": "ucsc_women_1964",
  "decade": 1960,
  "year_display": "1964",
  "estimated_age_tr": "22 yaşında",
  "persona_sentence_tr": "1964'te yaşamış 22 yaşındaki bir üniversite öğrencisinin",
  "historical_bio_tr": "1960'ların ortasında Kaliforniya'daki üniversite kampüsünde tutulan genç kadın rüya raporları koleksiyonundan.",
  "cohort_flags": 40
}
```

> **Dil Bilgisi Uyumu:** `persona_sentence_tr` alanı doğrudan cümle şablonuna tamlanan ekiyle oturacak şekilde tasarlanır:  
> *"Senin rüyan, `{persona_sentence_tr}` rüyasıyla **%{match_percent}** örtüşüyor."*

### 3.4 Kohort Bitmask Bayrakları (`uint16`)
Mobil cihazda ve shader içinde anlık (`O(1)`) filtreleme için her rüya tek bir `uint16` bitmask taşır:

| Bit | Maske Değeri | Kod | Kullanıcı Dostu Filtre Adı | Örnek Seriler |
| :---: | :---: | :--- | :--- | :--- |
| `1 << 0` | `1` | `war_veterans` | Savaş Dönemi & Gaziler | `vietnam_vet`, `vietnam_vet2`, `vietnam_vet3` |
| `1 << 1` | `2` | `blind_dreamers` | Görme Engelli Bireyler | `blind-f`, `blind-m` |
| `1 << 2` | `4` | `longitudinal_40yr` | 40+ Yıllık Kişisel Günlükler | `dorothea`, `emma`, `barb`, `alta`, `izzy` |
| `1 << 3` | `8` | `students_youth` | Üniversite Öğrencileri & Gençler | `ucsc_women`, `hall_male`, `hall_female`, genç serileri |
| `1 << 4` | `16` | `scientists_artists` | Bilim İnsanları, Sanatçılar & Özel Meslekler | `natural_scientist`, sanat/meslek odaklı seriler |
| `1 << 5` | `32` | `general_norms` | Genel Tarihsel Koleksiyonlar | Norm grupları ve diğer genel seriler |

---

## 4. Faz 2: Google Colab Eğitim ve Üretim Hattı (5 Modüler Notebook)

Ücretsiz/kesintili GPU oturumlarına karşı tüm ara çıktılar **Google Drive (`/content/drive/MyDrive/DreamAtlas_Build/`)** altında parçalı *checkpoint* olarak saklanır. Notebook'lar **Google Colab G4 GPU (NVIDIA RTX PRO 6000 Blackwell — 96 GB VRAM)** için `bfloat16`/`TF32` ve yüksek `batch_size` (`256–512`) ile otomatik ölçeklenir; L4/A100/T4 kartlarla geriye dönük uyumludur.

### Notebook 1 — `colab/01_data_prep_and_translation.ipynb`
**Amaç:** Veri birleştirme, temizleme, persona eşleştirme ve önceden Türkçe çeviri.
- `DReAMy-lib/DreamBank-dreams-en` ve `gustavecortal/DreamBank-annotated` indirilir, MinHash ile birleştirilir.
- `data/series_personas.json` ile her rüyaya `decade`, `year_display`, `cohort_flags`, `persona_sentence_tr` eklenir.
- **Sıfır Gecikmeli Çeviri Stratejisi:** Sabit ~22.500 DreamBank rüyasının tamamı Colab G4 GPU üzerinde `facebook/nllb-200-distilled-600M` + **`CTranslate2` (`bfloat16`/`float16` otomatik, `batch_size=384`)** ile ~3–6 dakikada Türkçeye çevrilir (`text_tr`).
- Her 2.000 rüyada bir Drive'a *checkpoint* alınır.
- **Çıktı:** `dreams_bilingual.parquet`.

### Notebook 2 — `colab/02_bge_m3_distillation_and_onnx.ipynb`
**Amaç:** `BAAI/bge-m3` öğretmen modelden mobil dostu çapraz dilli öğrenci ONNX modeli damıtma.
- **Öğretmen Model (Teacher):** `BAAI/bge-m3` (1024 boyut, FP16) ile tüm `(text_en, text_tr)` rüya çiftlerinin yüksek kaliteli referans vektörleri çıkarılır.
- **Öğrenci Model (Student) Damıtma:** Tam `BGE-M3` (~570 MB INT8) mobil cihazlarda yüksek RAM ve gecikmeye yol açacağından, **`sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2`** (alternatif aday: `intfloat/multilingual-e5-small`, 384 boyut) öğrenci modeli şu bileşik kayıpla eğitilir:
  - **MSE Knowledge Distillation:** Öğrenci benzerlik yapısının / projekte vektörlerinin `BGE-M3` öğretmenine yakınsaması.
  - **MultipleNegativesRankingLoss (MNRL):** `(text_tr, text_en)` çiftleri ve Türkçe rüya deyimleri (*"diş dökülmesi"*, *"yüksekten düşmek"*, *"kovalanmak"*, *"uçmak"*, *"sınavı kaçırmak"*) İngilizce arşivle aynı semantik uzaya kilitlenir.
- **TR+EN Kelime Dağarcığı Budama (Vocabulary Pruning) & INT8 Kuantizasyon:**
  - 250.000 token'lık 100 dil embedding matrisinden yalnızca **Türkçe + İngilizce (~45.000 token)** alt kümesi kesilip `tokenizer.json` yeniden indekslenir.
  - `onnxruntime.quantization.quantize_dynamic` (INT8) uygulanarak **`dream_encoder_int8.onnx` (~45–60 MB)** üretilir (budamasız yedek modda ~115 MB).
- **Kalite Kapısı (Quality Gate):** Çapraz dil **`Recall@5 >= 0.88`** (Türkçe bir rüyanın 22.500 İngilizce rüya içinden kendi orijinal eşini ilk 5 sonuçta bulma oranı). Eşik geçilmeden Notebook 3'e ilerlenmez.
- **Çıktılar:** `dream_encoder_int8.onnx`, `tokenizer.json`, `student_embeddings_384.npy`.

### Notebook 3 — `colab/03_bertopic_archetypes_and_emotions.ipynb`
**Amaç:** Sembolik rüya arketipleri, duygu profili ve cihaz içi hafif tahmin başlığı.
- **BERTopic Konu Modelleme:**
  - `UMAP(n_components=5, metric='cosine')` + `HDBSCAN` + `c-TF-IDF` + `KeyBERTInspired` hattıyla **50–75 sembolik rüya arketipi** çıkarılır.
  - `reduce_outliers(strategy="embeddings")` uygulanarak hiçbir rüya `-1` (gürültü) kümesinde bırakılmaz.
  - Her arketip için Türkçe/İngilizce başlık, öne çıkan sembol kelimeleri ve galaksi yıldız rengi (HSL/Hex) üretilir.
- **5 Eksenli Duygu Profili & Karakter Etiketleri:**
  - `DreamBank-annotated` duygu/karakter etiketleri + çok dilli duygu sınıflandırıcı birleştirilerek her rüyaya 5 eksenli duygu skoru hesaplanır:
    1. *Korku / Kaygı*
    2. *Hayret / Merak*
    3. *Hüzün / Özlem*
    4. *Öfke / Çatışma*
    5. *Huzur / Neşe*
  - Karakter etiketleri: *Aile / Tanıdık*, *Yabancı*, *Kalabalık*, *Hayvan / Doğa*.
- **Hafif Çok-Başlı Model (`dream_heads.onnx`, ~600 KB):** Kullanıcının yeni rüyasını internetsiz puanlamak için `384 -> 128 -> [5 duygu skoru + arketip olasılıkları]` mimarisinde PyTorch MLP eğitilip ONNX'e aktarılır.
- **Çıktılar:** `dream_heads.onnx`, `topics_and_personas.json`, `dreams_enriched.parquet`.

### Notebook 4 — `colab/04_umap3d_faiss_and_calibration.ipynb`
**Amaç:** 3B semantik galaksi koordinatları, parametrik MLP projeksiyonu, FAISS doğrulama ve `% Örtüşme` kalibrasyonu.
- **3B UMAP Haritalama:** `UMAP(n_components=3, metric='cosine', min_dist=0.15)` ile tüm arşivin `(x, y, z)` koordinatları `[-100, +100]` küpüne ölçeklenir.
- **Parametrik 3B Projektör (`umap_3d_projector.onnx`, ~500 KB):** Flutter'da Python `umap-learn` çalışamayacağı için `(384-d vektör -> x, y, z)` dönüşümünü öğrenen 3 katmanlı PyTorch MLP (`384 -> 256 -> 128 -> 3`, hedef **`R² >= 0.97`**) eğitilip ONNX'e aktarılır (telefonda **< 1 ms**).
- **FAISS Doğrulama & `% Örtüşme` Kalibrasyon Eğrisi:**
  - L2-normalize edilmiş vektörlerle `faiss.IndexFlatIP` indeksi kurulur ve sorgu tutarlılığı test edilir.
  - Ham kosinüs benzerlikleri pratikte `[0.35, 0.85]` bandında yoğunlaştığından, rastgele rüya çiftleri ile en yakın komşu çiftlerinin dağılımından **parçalı kantil / monotonik sigmoid kalibrasyon tablosu (`similarity_calibration.json`)** üretilir.
  - Böylece gerçek anlamda en yakın `%0.1` dilimindeki ikizler kullanıcıya sezgisel biçimde **`%88 – %97 örtüşme`** aralığında sunulur; alakasız rüyalar ise düşük yüzdelerde kalır.
- **Çıktılar:** `umap_3d_projector.onnx`, `similarity_calibration.json`, `faiss_index.bin`, `dreams_atlas.parquet`.

### Notebook 5 — `colab/05_mobile_bundle_export.ipynb`
**Amaç:** Mobil offline paketin üretilmesi, Zstd sıkıştırması ve altın doğrulama seti.
- `dreams_atlas.parquet` dosyasından indeksli salt-okunur **`dreams_archive.sqlite`** üretilir.
- FAISS `IndexFlatIP` ile **birebir aynı L2-normalize matristen** Float16 **`dream_vectors_fp16.bin`** (`22500 x 384 x 2 byte`) oluşturulur.
- 3B WebGL shader için kompakt ikili yıldız dizisi **`galaxy_points.bin`** (`22500 x [float32 x, y, z + uint16 topic_id + uint16 cohort_flags + uint16 year]`, kayıt başı 18 byte) üretilir.
- Tüm dosyalar **Zstd** ile sıkıştırılır, her dosya için sürüm, byte boyutu ve **SHA-256** özetini içeren **`manifest.json`** oluşturulur.
- Colab Python/FAISS ile Flutter Dart/ONNX sonuçlarının birebir tuttuğunu kanıtlamak için 20 örnek Türkçe rüyayı (ve beklenen token ID'lerini, gömme vektörünü, Top-5 komşu ID'sini ve ham skorlarını) içeren **`parity_golden_tests.json`** üretilir.

---

## 5. Mobil Offline Paket Boyut, Bellek ve Hız Bütçesi

| Paket Bileşeni | Açıklama | İndirilen Boyut (Zstd) | Cihazda Açılmış Boyut | Çalışma Anı RAM | Hedef Gecikme |
| :--- | :--- | :---: | :---: | :---: | :---: |
| `dream_encoder_int8.onnx` | TR+EN budanmış, INT8 damıtılmış encoder | ~35–55 MB | ~45–60 MB | ~90–120 MB | ~55–90 ms |
| `tokenizer.json` | TR+EN yeniden indekslenmiş sözlük | ~1–2 MB | ~2–4 MB | ~6 MB | < 3 ms |
| `umap_3d_projector.onnx` | 384-d -> 3B `(x, y, z)` MLP | ~0.3 MB | ~0.5 MB | ~2 MB | < 1 ms |
| `dream_heads.onnx` | 5 eksenli duygu + arketip olasılık başlığı | ~0.4 MB | ~0.6 MB | ~2 MB | < 1 ms |
| `dream_vectors_fp16.bin` | 22.500 × 384 Float16 L2-normalize vektör | ~12–15 MB | ~17.3 MB | ~17.3 MB (Isolate) | < 12 ms (SIMD) |
| `galaxy_points.bin` | 22.500 yıldız `(x, y, z, topic, flags, year)` | ~0.3 MB | ~0.4 MB | ~0.4 MB (GPU VBO) | 60/120 FPS |
| `dreams_archive.sqlite` | Salt-okunur TR/EN rüyalar, sembol ve duygular | ~18–38 MB | ~45–85 MB | ~10 MB (sayfa önbellek) | < 5 ms |
| `topics_and_personas.json` + kalibrasyon | 50–75 arketip, 75+ persona, kantil tablosu | ~0.2 MB | ~0.5 MB | ~1 MB | < 1 ms |
| **TOPLAM** | **Tek seferlik indirilen Atlas Paketi** | **~70–130 MB** | **~115–180 MB** | **< 260 MB tavan** | **< 120 ms uçtan uca** |

> **Bellek Güvenliği:** Uygulama ikilisi (~25–35 MB) mağazadan hızlı iner. İlk açılışta indirilen paket `ApplicationSupportDirectory` altına açılır. iOS Jetsam limitlerini aşmamak için çalışma anı toplam RAM tavanı **260 MB** olarak hedeflenir.

---

## 6. Faz 3: Flutter Mobil Uygulama Mimarisi (Google Play & App Store)

### 6.1 Klasör Yapısı (`mobile_app/`)

```text
mobile_app/
├── assets/
│   └── galaxy_viewer/
│       ├── index.html            # %100 yerel WebGL2 taşıyıcı sayfa
│       ├── three.min.js          # Pakete gömülü Three.js (CDN yok)
│       └── galaxy_shader.js      # Özel GLSL nokta bulutu, bağ & takımyıldızı shader'ı
└── lib/
    ├── core/
    │   ├── theme/                # Kozmik şafak / gece teması ve tipografi
    │   ├── constants/            # Bitmask bayrakları, dosya yolları, sürüm sabitleri
    │   └── bundle_manager/       # Devam ettirilebilir indirme, Zstd açma, SHA-256 doğrulama
    ├── ml/
    │   ├── tokenizer_dart.dart       # Sıfır C++ bağımlılıklı saf Dart tokenizer
    │   ├── onnx_dream_engine.dart    # flutter_onnxruntime oturum yöneticisi
    │   ├── vector_search_isolate.dart# Arka plan Isolate + Float32x4 SIMD arama
    │   └── similarity_calibrator.dart# Parçalı kantil % örtüşme dönüşümü
    ├── data/
    │   ├── models/               # DreamRecord, TwinMatch, JournalEntry, TopicArchetype
    │   ├── archive_db.dart       # Salt-okunur dreams_archive.sqlite erişimi
    │   └── journal_db.dart       # Yazılabilir user_dream_journal.sqlite erişimi
    ├── galaxy_3d/
    │   ├── galaxy_bridge.dart    # Flutter <-> WebView JSON/binary mesaj köprüsü
    │   └── galaxy_controller.dart# Kamera uçuşu, aktif filtreler ve seçim yönetimi
    └── features/
        ├── onboarding/           # Kozmos Kurulum Ekranı
        ├── atlas_galaxy/         # 3B Kolektif Rüya Atlası Ana Ekranı
        ├── dream_input/          # Sabah Rüyası Yazma Ekranı
        ├── twin_result/          # Tarihsel Rüya İkizi & Sembolik Analiz Ekranı
        └── personal_journal/     # Kişisel Rüya Günlüğüm & Takımyıldızı İstatistikleri
```

### 6.2 Cihaz İçi Vektör Arama Motoru (`vector_search_isolate.dart`)
- Mobil cihazlarda C++ FAISS / SentencePiece derleme kırılganlığını tamamen ortadan kaldırmak için **saf Dart + `Float32x4` SIMD** kullanılır.
- `dream_vectors_fp16.bin` dosyası uygulama açılışında tek bir arka plan `Isolate` içinde açılır ve bellek dostu olarak taranır (gerekirse satır bazında Float16->Float32 açılımı veya cihaz RAM bütçesine göre önbellekli `Float32List`).
- Sorgu sırasında önce aktif **yıl aralığı (`minYear <= year <= maxYear`)** ve **kohort bitmask (`(flags & activeMask) != 0`)** kontrol edilir; yalnızca filtreyi geçen kayıtlar üzerinde `Float32x4` nokta çarpımı çalıştırılır.
- **Hedef Süre:** 22.500 × 384 vektörde **< 12 ms** içinde Top-5 tarihsel rüya ikizi döndürülür.

### 6.3 3B Galaksi Motoru (Three.js WebGL2 + Özel GLSL Shader)
- **Tek Draw Call:** Tüm 22.500+ rüya tek bir `THREE.BufferGeometry` + `THREE.Points` içinde çizilir; orta segment telefonlarda dahi **60/120 FPS**.
- **Özel Shader Yetenekleri:**
  - `aCohortFlags`, `aYear`, `aTopicId` vertex attribute'ları ile filtre değişimleri CPU döngüsüne girmeden GPU uniform güncellemesiyle anında uygulanır (eşleşmeyen yıldızlar `alpha = 0.05` olarak sönümlenir).
  - Arketip rengine göre veya döneme göre (1930'lardan 2020'lere sıcaklık gradyanı) yumuşak renk geçiş modu.
  - **Rüya İkizi Işını:** Kullanıcının yeni rüyası ile bulunan Tarihsel Rüya İkizi arasında parlayan altın bağ (`THREE.Line` + akış animasyonu) çizilir ve kamera yumuşak bir kavisle iki yıldıza odaklanır.
  - **Kişisel Rüya Takımyıldızı:** Kullanıcının yerel günlüğündeki tüm rüyaları kronolojik olarak birbirine bağlayan parlayan özel çizgiler ve yıldız haleleri.
- **Hızlı Yıldız Seçimi:** 22.500 nokta için ağır CPU raycasting yerine, kameradan ekran-uzayı (screen-space) izdüşümü veya uzamsal ızgara/octree tabanlı anlık dokunma algılaması kullanılır.

### 6.4 Yerel Veritabanı Şemaları

#### Salt-Okunur Arşiv (`dreams_archive.sqlite`)
```sql
CREATE TABLE dreams (
  id INTEGER PRIMARY KEY,
  series_id TEXT NOT NULL,
  year INTEGER NOT NULL,
  cohort_flags INTEGER NOT NULL,
  topic_id INTEGER NOT NULL,
  x REAL NOT NULL,
  y REAL NOT NULL,
  z REAL NOT NULL,
  text_tr TEXT NOT NULL,
  text_en TEXT NOT NULL,
  emotions_json TEXT NOT NULL,   -- {"korku": 0.72, "hayret": 0.41, ...}
  symbols_json TEXT NOT NULL     -- ["düşme", "merdiven", "karanlık"]
);

CREATE INDEX idx_dreams_year ON dreams(year);
CREATE INDEX idx_dreams_cohort ON dreams(cohort_flags);
CREATE INDEX idx_dreams_topic ON dreams(topic_id);
```

#### Kişisel Günlük (`user_dream_journal.sqlite`)
```sql
CREATE TABLE journal_entries (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  created_at TEXT NOT NULL,      -- ISO-8601
  title TEXT NOT NULL,
  dream_text TEXT NOT NULL,
  embedding_blob BLOB NOT NULL,  -- 384 x float32 (1.5 KB)
  x REAL NOT NULL,
  y REAL NOT NULL,
  z REAL NOT NULL,
  topic_id INTEGER NOT NULL,
  emotions_json TEXT NOT NULL,
  best_twin_dream_id INTEGER NOT NULL,
  match_percent REAL NOT NULL,
  active_filter_note TEXT
);
```

### 6.5 Beş Ana Ekran ve Kullanıcı Akışı (UX)

1. **Kozmos Kurulum Ekranı (Onboarding):**
   - Uygulamanın %100 cihaz içi ve gizli çalıştığının anlatımı.
   - Tek seferlik Atlas Paketi (~70–130 MB) indirme: kesintide kaldığı yerden devam edebilme, ilerleme çubuğu ve SHA-256 bütünlük doğrulaması.
2. **3B Kolektif Rüya Atlası Ana Ekranı:**
   - Tam ekran interaktif 3B galaksi.
   - Alt panelde **Dönem Zaman Sürgüsü** (1930–2020) ve **Kohort Çipleri** (*Tümü, Savaş & Gaziler, Görme Engelliler, 40+ Yıllık Günlükler, Öğrenciler, Bilim & Sanat*).
   - Serbestçe herhangi bir yıldıza dokunup o tarihsel rüyanın önizlemesini açma ve *"Rüyamı Yaz"* ana eylem butonu.
3. **Sabah Rüyası Yazma Ekranı:**
   - Uyanır uyanmaz gözü yormayan odaklanmış şafak/gece editörü.
   - İsteğe bağlı kısa başlık, arama kapsamı seçimi (tüm arşiv veya belirli bir dönem/kohort) ve tek dokunuşla *"Tarihsel İkizimi Bul"*.
4. **Tarihsel Rüya İkizi & Sembolik Analiz Ekranı:**
   - **Ana Manşet:** *"Senin rüyan, 1964'te yaşamış 22 yaşındaki bir üniversite öğrencisinin rüyasıyla **%91 örtüşüyor**."*
   - Tek dokunuşla **TR / EN metin geçişi** ve rüya sahibinin tarihsel bağlam kartı.
   - **BERTopic Ortak Semboller** çipleri ve **5 Eksenli Karşılaştırmalı Duygu Radar Grafiği** (kullanıcı rüyası vs. tarihsel ikiz).
   - Alternatif yakın dönem yankıları (Top 2–5 eşleşmeler) ve *"3B Galakside Işını Göster"* aksiyonu.
5. **Kişisel Rüya Günlüğüm & Takımyıldızı İstatistikleri:**
   - Kronolojik geçmiş rüya listesi ve arama.
   - En sık tekrarlayan sembolik arketipler ve aylık duygu eğilimi.
   - **Yalnızca Kendi Takımyıldızım Modu:** Galaksideki 22.500 yıldızı sönümleyip yalnızca kullanıcının zaman içindeki kendi rüya yörüngesini gösterme.

---

## 7. Faz 4: Doğrulama, Test ve Mağaza Yayınlama Planı

### 7.1 Python ↔ Dart Birebir Eşleşme Testi (Parity Gate)
`parity_golden_tests.json` içindeki **20 Türkçe örnek rüya** ile Colab (Python/PyTorch/FAISS) ve Flutter (Dart/ONNX/SIMD) çıktıları otomatik birim testle karşılaştırılır:
- **Token ID Eşleşmesi:** `%100` birebir aynı
- **Kosinüs Benzerliği Toleransı:** `±1e-3`
- **Top-1 Tarihsel Rüya İkizi ID Eşleşmesi:** `%100` birebir aynı

### 7.2 Performans, Bellek ve Çevrimdışı Test Kriterleri
- **RAM Tavanı:** iOS ve Android gerçek cihazlarda toplam bellek kullanımının **300 MB altında** kalması (iOS Jetsam koruması).
- **Kare Hızı:** 22.500 yıldız + aktif filtre + altın bağ çizgisi açıkken **>= 60 FPS**.
- **Tam Çevrimdışı Doğrulama:** Cihaz uçak modundayken soğuk başlangıçtan rüya yazma, ikiz bulma, duygu radarı ve günlüğe kaydetme akışının sıfır hatayla çalışması.

### 7.3 Mağaza Yayınlama Gereksinimleri (Önce Google Play, Sonra App Store)

#### 7.3.1 Birinci Faz Yayını — Google Play Store (Android v1.0 — Öncelikli Çıkış)
- **`arm64-v8a` App Bundle (`.aab`):** Minimum SDK ve 64-bit gereksinimleri karşılanmış release derleme, uygulama imzalama (Play App Signing) ve ikon/açılış ekranı hazırlığı.
- **Android Çalışma Doğrulaması:** Android System WebView üzerinde WebGL2 shader performansı (`>= 60 FPS`) ve `flutter_onnxruntime` XNNPACK hızlandırma testleri.
- **Play Console *Data Safety* & Gizlilik Beyanı:** *"Veri Toplanmıyor"* beyanı — tüm metin analizi, embedding üretimi ve rüya günlüğü yalnızca cihaz içinde saklanır; uygulama içi yerel veri sıfırlama/silme seçeneği sunulur.
- **Yayın Akışı:** Google Play Console *Internal Testing* → *Closed Testing* (gerçek cihaz ve kullanıcı geri bildirimi) → ilk prodüksiyon çıkışı (**v1.0**).

#### 7.3.2 İkinci Faz Yayını — Apple App Store (iOS v1.1 — Sonraki Aşama)
- **Başlangıç Koşulu:** Google Play v1.0 yayını, kullanıcı geri bildirimleri ve saha performans/doğruluk testleri tamamlandıktan sonra geçilir.
- **Xcode Derleme & `.ipa` Paketi:** `MinimumOSVersion 14.0`, release imzalama, App Store ikon ve ekran görüntüleri.
- **iOS Çalışma Doğrulaması:** `WKWebView` WebGL2 donanım hızlandırma testleri ve iOS Jetsam bellek baskısı (`didReceiveMemoryWarning`) altında güvenli temizlik doğrulaması (`< 260 MB` RAM tavanı).
- **Yayın Akışı:** App Store Connect *App Privacy* (*"Veri Toplanmıyor"*) → **TestFlight** doğrulaması → App Store inceleme ve yayın (**v1.1**).

---

## 8. Teknik Riskler ve Önleyici Mühendislik Çözümleri

| Risk | Etki | Önleyici Çözüm |
| :--- | :--- | :--- |
| Colab ücretsiz GPU oturumunun yarıda kesilmesi | Çeviri veya eğitim ilerlemesinin kaybolması | Tüm notebook'ların Google Drive üzerinde parçalı (*chunked*) Parquet checkpoint ile kaldığı yerden devam etmesi |
| Ham kosinüs skorlarının `0.50–0.78` bandına sıkışması | Kullanıcıya *"en yakın ikizim %68 çıktı"* gibi düşük his veren sonuçlar | Gerçek veri dağılımından çıkarılan monotonik kantil kalibrasyon eğrisi (`similarity_calibration.json`) |
| iOS'ta büyük ONNX modellerin bellekten atılması (Jetsam) | Uygulamanın analiz sırasında kapanması | TR+EN kelime dağarcığı budaması (~45–60 MB INT8 model) + oturum bazlı bellek yönetimi (< 260 MB toplam tavan) |
| Mobilde C++ FAISS / SentencePiece derleme hataları | iOS/Android CI ve yerel derlemelerde kırılganlık | Sıfır C++ bağımlılıklı saf Dart Tokenizer + arka plan `Isolate` üzerinde Float16 `Float32x4` SIMD arama |
| WebView içinde 22.500 nokta tıklama (raycasting) yavaşlığı | Dokunmada takılma veya yanlış yıldız seçimi | Ağır CPU raycasting yerine ekran-uzayı (screen-space) veya uzamsal ızgara/octree tabanlı hızlı yıldız seçici |

---

## 9. Uygulama Yol Haritası

| Aşama | İçerik | Çıktı / Tamamlanma Ölçütü |
| :--- | :--- | :--- |
| **Aşama 1 (Sıradaki Adım)** | Google Colab notebook'larının (`01`–`05`) ve `data/series_personas.json` sözlüğünün hazırlanması | Kullanıcının Colab'da çalıştırıp `DreamAtlas_Build` paketini ve `parity_golden_tests.json` dosyasını üretmesi |
| **Aşama 2** | Flutter projesinin kurulması; saf Dart Tokenizer, `flutter_onnxruntime`, SIMD vektör arama ve SQLite katmanları | 20 altın test rüyasında Python ↔ Dart **%100 Top-1 eşleşme** |
| **Aşama 3** | Yerel Three.js WebGL2 3B Galaksi sahnesi, GLSL shader, kohort/dönem filtreleri ve kamera uçuş animasyonları | Uçak modunda 22.500 yıldızda >= 60 FPS akıcı keşif |
| **Aşama 4** | Sabah Rüyası Girişi, Tarihsel Rüya İkizi Kartı, Duygu Radar Grafiği ve Kişisel Rüya Günlüğü / Takımyıldızı ekranları | Uçtan uca 5 ekranlı tam kullanıcı deneyimi |
| **Aşama 5 (İlk Yayın)** | Google Play (Android v1.0) derleme, performans/WebGL2 doğrulama, `.aab` paketleme, Play Console testleri ve ilk mağaza çıkışı | Google Play Store'da yayında olan v1.0 sürümü |
| **Aşama 6 (İkinci Faz Yayın)** | Google Play çıkışı sonrası iOS uyarlama kontrolleri, `.ipa` derleme, TestFlight ve Apple App Store (v1.1) inceleme/yayın süreci | Apple App Store'da yayında olan v1.1 sürümü |
