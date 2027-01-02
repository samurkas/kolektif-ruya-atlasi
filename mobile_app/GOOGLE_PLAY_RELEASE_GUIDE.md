# Google Play (Android) Yayınlama Rehberi

Bu rehber, **Dream Bank: Rüya İkizini Bul** (`com.dreambank.kolektif_ruya_atlasi`) uygulamasını Google Play Console'a yüklemek için gereken tüm adımları sırasıyla özetler. Mağaza başlık, açıklama ve ASO metinleri için ayrıca [GOOGLE_PLAY_ASO_LISTING.md](GOOGLE_PLAY_ASO_LISTING.md) dosyasına bakın.

---

## 1. Colab Eğitim Paketini Yayınlama (Ücretsiz CDN)

Colab eğitimi bittiğinde Google Drive > `DreamAtlas_Build/` içinde oluşan **`dream_atlas_mobile_bundle_v1.tar.gz`** dosyasını:
1. İsterseniz doğrudan telefonunuza indirip uygulama içindeki **"Dosya Seç (.tar.gz)"** ile yükleyebilirsiniz.
2. Tüm mağaza kullanıcılarının indirebilmesi için ücretsiz bir **Hugging Face Dataset** deposuna veya **GitHub Releases** sürümüne yükleyip doğrudan indirme bağlantısını (`https://...`) uygulama içine tanımlayabilirsiniz.

---

## 2. İmzalama Anahtarı (Upload Keystore) Oluşturma

Bilgisayarınızda PowerShell açıp Android Studio içindeki `keytool` ile tek seferlik yükleme anahtarınızı oluşturun *(parolayı güvenli bir yerde saklayın!)*:

```powershell
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkey -v -keystore "$HOME\upload-keystore.jks" -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Ardından `mobile_app/android/key.properties` dosyasını oluşturun *(bu dosyayı **asla** Git'e göndermeyin!)*:

```properties
storePassword=PAROLANIZ
keyPassword=PAROLANIZ
keyAlias=upload
storeFile=C:/Users/KULLANICI/upload-keystore.jks
```

*(Not: `key.properties` yokken `build.gradle.kts` yerel test derlemeleri için otomatik olarak debug imzasını kullanır; `key.properties` oluşturulduğu anda otomatik olarak gerçek release imzanızı kullanır.)*

---

## 3. Google Play App Bundle (`.aab`) Derleme

```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
cd mobile_app
flutter --no-version-check build appbundle --release
```

Çıktı dosyası:
```text
mobile_app/build/app/outputs/bundle/release/app-release.aab
```

---

## 4. Google Play Console *Data Safety* (Veri Güvenliği) Formu

- **Uygulamanız gerekli kullanıcı verilerini topluyor veya paylaşıyor mu?** → **Hayır**
- **Tüm veriler cihaz içinde mi işleniyor?** → **Evet**
- **Gizlilik Politikası URL'si:** `mobile_app/PRIVACY_POLICY_TR.md` dosyasının herkese açık bağlantısını (ör. GitHub Pages / Hugging Face / web siteniz) ekleyin.
- **Mağaza İkonu (512×512):** `mobile_app/store_assets/play_store_icon_512.png`

---

## 5. Yayın Sırası (Önce Google Play, Sonra App Store)

1. **Internal Testing (Dahili Test):** `.aab` yükleyip kendi Android telefonunuzda uçak modunda test edin (3B galaksi, rüya yazma, 5 eksenli duygu radarı, günlüğe kaydetme, `.tar.gz` paket yükleme).
2. **Closed Testing (Kapalı Test):** Play Console gereksinimine göre test kullanıcılarıyla onaylayın.
3. **Production v1.0:** Google Play Store'da yayınlayın.
4. **İkinci Faz (App Store v1.1):** Google Play saha geri bildirimleri tamamlandıktan sonra macOS / Xcode üzerinden `.ipa` derleyip TestFlight ve Apple App Store'a gönderin.
