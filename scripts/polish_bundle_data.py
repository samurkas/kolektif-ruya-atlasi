#!/usr/bin/env python3
"""
Kolektif Rüya Atlası — Arşiv Kalite Temizliği (Adım 1).

ONNX modellerine, tokenizer'a, vektörlere (dream_vectors_fp16.bin) ve
kalibrasyona DOKUNMADAN:
  1. topics_and_personas.json içindeki 54 arketipin tamamına benzersiz, doğru
     Türkçe başlık (`title_tr`) ve Türkçe anahtar kelimeler (`keywords_tr`) atar.
  2. dreams_archive.sqlite içindeki `symbols_json` sütununu güncellenmiş Türkçe
     konu anahtar kelimeleriyle yeniler (İngilizce/sayı ekli etiket kalmaz).
  3. 77 DreamBank serisinin tamamı için doğru dilbilgisiyle (ünlü/ünsüz uyumu)
     Türkçe tarihsel persona (`persona_sentence_tr`), `historical_bio_tr` ve
     `cohort_flags` değerlerini uygular; `izzy-all` serisindeki 2 bozuk yıl
     kaydını (1900, 1910 -> 2004) ve genel `year_display` ifadelerini düzeltir.
  4. `text_tr` ve `text_en` metinlerindeki HTML varlıklarını (&amp;, &quot; vb.),
     ham köşeli parantez başlıklarını (`["..."]`) ve fazla boşlukları temizler.
  5. `galaxy_points.bin` içindeki `year` ve `cohort_flags` alanlarını SQLite
     ile birebir senkronize eder (X, Y, Z ve `topic_id` korunur).
  6. `manifest.json` sürümünü `"1.1.0"` yapar ve değişen dosyaların SHA-256
     özetlerini günceller.
"""

from __future__ import annotations

import hashlib
import html
import json
import re
import sqlite3
import struct
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
BUNDLE_DIR = ROOT_DIR / "data" / "extracted_bundle"
SERIES_PERSONAS_PATH = ROOT_DIR / "data" / "series_personas.json"

TOPIC_FIXES: dict[int, tuple[str, list[str]]] = {
    0: ("Kart Oyunları ve Şans", ["iskambil", "poker", "oyun", "şans"]),
    1: ("Basketbol ve Takım Ruhu", ["basketbol", "takım", "saha", "maç"]),
    2: ("Beyzbol ve Açık Saha", ["beyzbol", "oyun", "saha", "oyuncu"]),
    3: ("İnanç, Kilise ve Mistik İmgeler", ["kilise", "inanç", "tören", "ruhsal"]),
    4: ("Stadyum ve Futbol Mücadelesi", ["futbol", "stadyum", "maç", "rekabet"]),
    5: ("Kutlama ve Doğum Günü Partileri", ["parti", "doğum günü", "kutlama", "davet"]),
    6: ("Düğün, Evlilik ve Bağlılık", ["evlilik", "düğün", "yüzük", "bağlılık"]),
    7: ("Rüya İçinde Rüya", ["rüya", "uyanış", "farkındalık", "zihin"]),
    8: ("Gözyaşı ve Duygusal Boşalım", ["ağlama", "duygu", "keder", "rahatlama"]),
    9: ("Tekne, Kano ve Derin Sular", ["tekne", "kano", "su", "göl"]),
    10: ("Cenaze, Kayıp ve Yas", ["cenaze", "yas", "kayıp", "veda"]),
    11: ("Alışveriş ve Arayış", ["alışveriş", "seçim", "arayış", "karar"]),
    12: ("Köpekler ve Sadık Dostlar", ["köpek", "hayvan", "sadakat", "koruma"]),
    13: ("Yüksek Tavanlar ve Bodrumlar", ["bodrum", "çatı", "tavan", "gizli oda"]),
    14: ("Seyahat ve Yol Hazırlığı", ["seyahat", "yolculuk", "bavul", "keşif"]),
    15: ("Romantik İlişkiler ve Çekim", ["sevgili", "yakınlık", "aşk", "duygu"]),
    16: ("Çekim, Özlem ve Romantizm", ["romantizm", "çekim", "öpücük", "yakınlık"]),
    17: ("Daireler ve Tanıdık Odalar", ["daire", "oda", "mobilya", "ev"]),
    18: ("Araba Sürme ve Park Arayışı", ["araba", "direksiyon", "park", "yol"]),
    19: ("Trafik, Hız ve Araçlar", ["araç", "sürüş", "trafik", "hız"]),
    20: ("Saç, Kesim ve Dış Görünüş", ["saç", "tarak", "görünüş", "değişim"]),
    21: ("Banyo, Su ve Arınma", ["banyo", "duş", "su", "arınma"]),
    22: ("Balo Salonu ve Dans", ["dans", "salon", "ritim", "zarafet"]),
    23: ("Sofra, Yemek ve Paylaşım", ["yemek", "sofra", "tabak", "davet"]),
    24: ("Oturma Odası ve Mutfak", ["oturma odası", "mutfak", "ev", "sıcaklık"]),
    25: ("Dişler ve Beden Kaygısı", ["diş", "ağız", "beden", "dönüşüm"]),
    26: ("Uçaklar ve Gökyüzü Uçuşları", ["uçak", "uçuş", "gökyüzü", "iniş"]),
    27: ("Av, Ateş ve Vahşi Doğa", ["av", "orman", "geyik", "tehlike"]),
    28: ("Açılan Kapılar ve Beklenmedik Ziyaretçi", ["kapı", "eşik", "yabancı", "gerilim"]),
    29: ("Doktor, Muayene ve Şifa", ["doktor", "muayene", "hastane", "şifa"]),
    30: ("Hastane Koridorları ve İyileşme", ["hastane", "koğuş", "tedavi", "sağlık"]),
    31: ("Uzun Yolda Direksiyon", ["otoyol", "sürüş", "yolculuk", "yön"]),
    32: ("Kaybedilen Sevdikler ve Özlem", ["özlem", "anı", "kayıp", "hüzün"]),
    33: ("Dükkânlar ve Müşteriler", ["dükkân", "mağaza", "vitrin", "tezgâh"]),
    34: ("Kediler ve Evcil Hayvanlar", ["kedi", "yavru", "evcil", "şefkat"]),
    35: ("Oteller, Havalimanları ve Konaklama", ["otel", "havalimanı", "bilet", "konaklama"]),
    36: ("Gece Melodileri ve Uyanış", ["müzik", "gece", "melodi", "uyanış"]),
    37: ("Üniversite ve Kampüs Anıları", ["üniversite", "kampüs", "gece", "öğrenci"]),
    38: ("Sınav Kaygısı ve Sınıf Arkadaşları", ["sınav", "sınıf", "arkadaş", "kaygı"]),
    39: ("Yarış, Atlar ve Zafer", ["yarış", "at", "birincilik", "hedef"]),
    40: ("Market ve Alışveriş Koridorları", ["market", "reyon", "alışveriş", "sepet"]),
    41: ("Lise Sınıfları ve Dersler", ["lise", "sınıf", "ders", "gençlik"]),
    42: ("Okula Dönüş ve Öğretmenler", ["okul", "öğretmen", "koridor", "ders"]),
    43: ("Emek, Meslek ve Çalışma Hayatı", ["iş", "meslek", "emek", "sorumluluk"]),
    44: ("İlkokul Anıları ve Çocukluk Arkadaşları", ["ilkokul", "çocukluk", "arkadaş", "anı"]),
    45: ("Ofis, Toplantı ve İş Ortamı", ["ofis", "toplantı", "kariyer", "ekip"]),
    46: ("Bilgisayar, Ekran ve Problem Çözme", ["bilgisayar", "çalışma", "odak", "çözüm"]),
    47: ("Bebek, Çocuk ve Yeni Başlangıç", ["bebek", "çocuk", "bakım", "başlangıç"]),
    48: ("Kâbus, Kilitli Kapılar ve Kaçış", ["kaçış", "kilit", "kâbus", "tehlike"]),
    49: ("Anne, Aile Sohbetleri ve Kökler", ["anne", "aile", "sohbet", "kökler"]),
    50: ("Tutku, Yakınlık ve Aşk", ["tutku", "aşk", "yakınlık", "bağ"]),
    51: ("Eski Sevgili ve Duygusal İzler", ["sevgili", "geçmiş", "özlem", "ilişki"]),
    52: ("Derslik, Öğretmen ve Öğrenme", ["öğretmen", "derslik", "öğrenme", "sıra"]),
    53: ("Konser, Sahne ve Seyirciler", ["konser", "sahne", "şarkı", "seyirci"]),
}


def year_locative_tr(year: int) -> str:
    """Türkçe ünlü uyumu ve ünsüz benzeşmesine göre '<yıl>'da/de/ta/te' üretir."""
    tens_units = year % 100
    last_digit = year % 10
    if year % 1000 == 0:
        return f"{year}'de"
    if tens_units == 0:
        hundreds = (year // 100) % 10
        return f"{year}'de" if hundreds in (2, 5, 7, 8) else f"{year}'da"
    if last_digit == 0:
        tens = (year // 10) % 10
        if tens in (1, 3, 9):
            return f"{year}'da"
        if tens in (2, 5, 8):
            return f"{year}'de"
        if tens in (4, 6):
            return f"{year}'ta"
        if tens == 7:
            return f"{year}'te"
    if last_digit in (1, 2, 7, 8):
        return f"{year}'de"
    if last_digit in (3, 4, 5):
        return f"{year}'te"
    if last_digit == 6:
        return f"{year}'da"
    return f"{year}'da"


# series_id -> (role_genitive_tr, cohort_flags, historical_bio_tr, default_year_display)
SERIES_RULES: dict[str, tuple[str, int, str, str | None]] = {
    "izzy-all": (
        "12–25 yaşları arasında rüyalarını tutan genç bir kadının (Izzy)",
        12,
        "Ergenlikten genç yetişkinliğe geçişi 4.200'ün üzerinde rüyayla belgeleyen olağanüstü uzunlukta bir büyüme günlüğünden.",
        None,
    ),
    "b": (
        "40 yıllık rüya günlüğü tutan bir kadının (Barb Sanders)",
        36,
        "DreamBank'in en kapsamlı koleksiyonu olan Barb Sanders'ın on yıllara yayılan kişisel rüya günlüğünden.",
        None,
    ),
    "b2": (
        "rüyalarını sürdüren bir kadının (Barb Sanders)",
        36,
        "Barb Sanders'ın 1997–2001 yılları arasındaki devam rüya günlüğünden.",
        None,
    ),
    "barb": (
        "40 yıllık rüya günlüğü tutan bir kadının (Barb Sanders)",
        36,
        "DreamBank'in en kapsamlı koleksiyonu olan Barb Sanders'ın kişisel rüya günlüğünden.",
        None,
    ),
    "barb2": (
        "rüyalarını sürdüren bir kadının (Barb Sanders)",
        36,
        "Barb Sanders'ın 1997–2001 yılları arasındaki devam rüya günlüğünden.",
        None,
    ),
    "emmas_husband": (
        "bir erkeğin (Emma'nın eşi)",
        4,
        "48 yıllık günlük yazarı Emma'nın eşine ait karşılaştırmalı rüya kayıtlarından.",
        None,
    ),
    "emma": (
        "48 yıllık günlük tutan orta yaşlı bir kadının (Emma)",
        4,
        "1949'dan 1997'ye uzanan 1.200'den fazla rüya raporuyla psikoloji literatürünün en kapsamlı boylamsal günlüklerinden.",
        None,
    ),
    "dorothea": (
        "53 yıllık günlük tutan bir kadının (Dorothea)",
        4,
        "1912–1965 yılları arasında yarım yüzyılı aşkın süreyi kapsayan 850'den fazla rüyalık eşsiz yaşam günlüğünden.",
        None,
    ),
    "kenneth": (
        "yetişkin bir erkeğin (Kenneth)",
        32,
        "DreamBank bireysel erkek günlüklerinden Kenneth koleksiyonundan.",
        None,
    ),
    "elizabeth": (
        "rüyalarını uzun yıllar kaydeden bir kadının (Elizabeth)",
        36,
        "1991–2006 arasında rüyalarını düzenli biçimde kaleme alan Elizabeth'in kişisel günlüğünden.",
        None,
    ),
    "sally": (
        "yetişkin bir kadının (Sally)",
        32,
        "1983–2000 yılları arasında Sally'nin kaleme aldığı kişisel rüya günlüğünden.",
        None,
    ),
    "van": (
        "yetişkin bir erkeğin (Van)",
        32,
        "Van takma adlı yetişkin bir erkeğin DreamBank'te arşivlenen kişisel rüya kayıtlarından.",
        "1990'lar",
    ),
    "pregnancy_abortion": (
        "hamilelik dönemindeki bir kadının",
        32,
        "Hamilelik ve yaşam geçişi döneminde rüyalarını paylaşan bir kadının arşiv kayıtlarından.",
        None,
    ),
    "hall_female": (
        "20'li yaşlarında bir üniversite öğrencisi kadının",
        40,
        "Calvin Hall ve Robert Van de Castle'ın klasik rüya normlarını oluştururken derlediği üniversite öğrencisi arşivinden.",
        None,
    ),
    "norms-f": (
        "20'li yaşlarında bir üniversite öğrencisi kadının",
        40,
        "Hall ve Van de Castle kadın norm çalışması kapsamında toplanan 500 temel rüya raporundan.",
        None,
    ),
    "norms-m": (
        "20'li yaşlarında bir üniversite öğrencisi erkeğin",
        40,
        "Hall ve Van de Castle erkek norm çalışması kapsamında toplanan 500 temel rüya raporundan.",
        None,
    ),
    "college-f": (
        "bir üniversite öğrencisi kadının",
        40,
        "1990'larda üniversite öğrencisi kadınlarla yürütülen DreamBank araştırma koleksiyonundan.",
        "1990'lar",
    ),
    "college-m": (
        "bir üniversite öğrencisi erkeğin",
        40,
        "1979–1990 arasında üniversite öğrencisi erkeklerle yürütülen DreamBank araştırma koleksiyonundan.",
        None,
    ),
    "miami-lab": (
        "uyku laboratuvarı çalışmasına katılan bir üniversite öğrencisinin",
        40,
        "Miami'deki uyku laboratuvarı araştırmasında katılımcılardan derlenen rüya kayıtlarından.",
        None,
    ),
    "miami-home": (
        "evde rüya günlüğü tutan bir üniversite öğrencisinin",
        40,
        "Miami uyku çalışması katılımcılarının ev ortamında kaydettiği rüya raporlarından.",
        None,
    ),
    "pegasus": (
        "rüyalarıyla at yarışı tahmin etmeye çalışan bir fabrika işçisinin",
        16,
        "Pensilvanya/Ohio bölgesindeki bir fabrika işçisinin rüyalarından kazanan atları bulmaya çalışırken tuttuğu ilginç koleksiyondan.",
        None,
    ),
    "norman": (
        "yetişkin bir erkeğin (Norman)",
        32,
        "DreamBank klasik bireysel arşivlerinden Norman serisinden.",
        None,
    ),
    "jasmine-all": (
        "genç bir üniversite öğrencisinin (Jasmine)",
        8,
        "1999–2011 arasında öğrenci yaşamı boyunca tutulan Jasmine rüya günlüğünden.",
        None,
    ),
    "jasmine1": (
        "bir üniversite öğrencisinin (Jasmine)",
        8,
        "Jasmine'in üniversite yıllarındaki rüya günlüğünün ilk serisinden.",
        None,
    ),
    "jasmine2": (
        "bir üniversite öğrencisinin (Jasmine)",
        8,
        "Jasmine'in üniversite yıllarındaki rüya günlüğünün ikinci serisinden.",
        None,
    ),
    "jasmine3": (
        "bir üniversite öğrencisinin (Jasmine)",
        8,
        "Jasmine'in üniversite yıllarındaki rüya günlüğünün üçüncü serisinden.",
        None,
    ),
    "jasmine4": (
        "bir üniversite öğrencisinin (Jasmine)",
        8,
        "Jasmine'in mezuniyet sonrası dönemindeki rüya günlüğünden.",
        None,
    ),
    "vietnam_vet": (
        "bir Vietnam Savaşı gazisinin",
        5,
        "Vietnam Savaşı'nın ardından yıllar boyunca çatışma ve anı temalı rüyalarını kaydeden bir gazinin günlüğünden.",
        None,
    ),
    "vietnam_vet2": (
        "60'lı yaşlarında bir Vietnam Savaşı gazisinin",
        1,
        "Vietnam Savaşı gazisinin 2015 yılında kaleme aldığı devam rüya kayıtlarından.",
        None,
    ),
    "vietnam_vet3": (
        "60'lı yaşlarında bir Vietnam Savaşı gazisinin",
        1,
        "Vietnam Savaşı gazisinin 2016–2017 yıllarında kaleme aldığı sonraki dönem rüya serisinden.",
        None,
    ),
    "bay_area_girls_456": (
        "9–12 yaşlarında ilköğretim çağındaki bir kız öğrencinin",
        8,
        "San Francisco Körfez Bölgesi'nde 4, 5 ve 6. sınıfa giden kız çocuklarıyla yürütülen gelişimsel rüya araştırmasından.",
        None,
    ),
    "bay_area_girls_789": (
        "12–15 yaşlarında ortaokul çağındaki bir kız öğrencinin",
        8,
        "San Francisco Körfez Bölgesi'nde 7, 8 ve 9. sınıfa giden kız çocuklarıyla yürütülen gelişimsel rüya araştırmasından.",
        None,
    ),
    "alta": (
        "ayrıntılı rüya günlüğü tutan bir kadının (Alta)",
        4,
        "Çok canlı ve detaylı sahneler içeren Alta kişisel rüya arşivinden.",
        None,
    ),
    "peru-f": (
        "Perulu bir kız öğrencinin",
        8,
        "Peru'da genç öğrencilerle yapılan kültürlerarası rüya araştırmasından.",
        None,
    ),
    "peru-m": (
        "Perulu bir erkek öğrencinin",
        8,
        "Peru'da genç öğrencilerle yapılan kültürlerarası rüya araştırmasından.",
        None,
    ),
    "madeline1-hs": (
        "bir lise öğrencisinin (Madeline)",
        12,
        "Madeline'in ergenlikten genç yetişkinliğe uzanan boylamsal serisinin lise bölümünden.",
        None,
    ),
    "madeline2-dorms": (
        "18–20 yaşında yurtta kalan bir üniversite öğrencisinin (Madeline)",
        12,
        "Madeline serisinin üniversite yurdu yıllarını kapsayan ikinci bölümünden.",
        None,
    ),
    "madeline3-offcampus": (
        "20–22 yaşında bir üniversite öğrencisinin (Madeline)",
        12,
        "Madeline serisinin üniversite son yıllarını kapsayan üçüncü bölümünden.",
        None,
    ),
    "madeline4-postgrad": (
        "22–25 yaşında yeni mezun bir genç yetişkinin (Madeline)",
        12,
        "Madeline serisinin mezuniyet sonrası dönemi kapsayan dördüncü bölümünden.",
        None,
    ),
    "merri": (
        "30'lu yaşlarında bir sanatçının ve annenin (Merri)",
        20,
        "Sanatçı Merri'nin yoğun görsel imgeler barındıran rüya günlüğünden.",
        None,
    ),
    "blind-f": (
        "görme engelli bir kadının",
        2,
        "Görme engelli kadınların işitsel, dokunsal ve mekânsal rüya deneyimleri serisinden.",
        None,
    ),
    "blind-m": (
        "görme engelli bir erkeğin",
        2,
        "Görme engelli erkeklerin işitsel, dokunsal ve mekânsal rüya deneyimleri serisinden.",
        None,
    ),
    "edna": (
        "görme engelli bir kadının (Edna)",
        2,
        "Edna takma adlı görme engelli bir kadının ses ve sezgi ağırlıklı rüya günlüğünden.",
        None,
    ),
    "natural_scientist": (
        "bir doğa bilimcinin",
        16,
        "20. yüzyıl başında doğa gözlemleri yapan bir bilim insanının arşivlenmiş rüya günlüğünden.",
        None,
    ),
    "physiologist": (
        "bir fizyoloji araştırmacısının",
        16,
        "1900'lerin başında sistematik olarak rüyalarını not eden bir fizyoloji bilgininin arşivinden.",
        None,
    ),
    "phil1": (
        "bir beşeri bilimler akademisyeninin (Phil)",
        20,
        "Phil'in yaşamı boyunca üç ayrı dönemde tuttuğu boylamsal rüya arşivinin ilk bölümünden.",
        None,
    ),
    "phil2": (
        "orta yaşlı bir beşeri bilimler profesörünün (Phil)",
        20,
        "Phil serisinin orta yaş dönemine ait rüya kayıtlarından.",
        None,
    ),
    "phil3": (
        "emekli bir beşeri bilimler profesörünün (Phil)",
        20,
        "Phil serisinin ileri yaş ve emeklilik dönemine ait rüya kayıtlarından.",
        None,
    ),
    "bea1": (
        "14 yaşında bir lise öğrencisinin (Bea)",
        8,
        "Lise öğrencisi Bea'nın gençlik rüyalarını belgeleyen kişisel günlüğünden.",
        None,
    ),
    "bea2": (
        "15 yaşında bir lise öğrencisinin (Bea)",
        8,
        "Bea serisinin ertesi yıla ait devam günlüklerinden.",
        None,
    ),
    "melora": (
        "yetişkin bir kadının (Melora)",
        4,
        "Melora kişisel rüya günlüğünden.",
        None,
    ),
    "arlie": (
        "orta yaşlı bir kadının (Arlie)",
        4,
        "Arlie adlı kadının yıllara yayılan rüya kayıtlarından.",
        None,
    ),
    "lawrence": (
        "yetişkin bir erkeğin (Lawrence)",
        32,
        "Lawrence koleksiyonundan yetişkin bir erkeğin rüya raporlarından.",
        None,
    ),
    "david": (
        "genç yetişkin bir erkeğin (David)",
        32,
        "David kişisel rüya günlüğünden.",
        None,
    ),
    "ed": (
        "yetişkin bir erkeğin (Ed)",
        4,
        "1980'den 2002'ye uzanan Ed rüya koleksiyonundan.",
        None,
    ),
    "melvin": (
        "yetişkin bir erkeğin (Melvin)",
        32,
        "DreamBank arşivinde yer alan Melvin koleksiyonundan.",
        None,
    ),
    "midwest_teens-f": (
        "ABD Ortabatı'dan genç bir kız öğrencinin",
        8,
        "ABD Ortabatı eyaletlerinden lise çağındaki kız öğrencilerin rüya kayıtlarından.",
        None,
    ),
    "midwest_teens-m": (
        "ABD Ortabatı'dan genç bir erkek öğrencinin",
        8,
        "ABD Ortabatı eyaletlerinden lise çağındaki erkek öğrencilerin rüya kayıtlarından.",
        None,
    ),
    "esther": (
        "yetişkin bir kadının (Esther)",
        32,
        "DreamBank arşivinde yer alan Esther kişisel rüya günlüğünden.",
        None,
    ),
    "chris": (
        "bir rüyacının (Chris)",
        32,
        "DreamBank arşivindeki Chris kişisel rüya serisinden.",
        None,
    ),
    "west_coast_teens": (
        "ABD Batı Kıyısı'ndan bir lise öğrencisinin",
        8,
        "ABD Batı Kıyısı'ndaki genç öğrencilerle yürütülen rüya araştırması koleksiyonundan.",
        "1990'lar",
    ),
    "seventh_graders": (
        "7. sınıf ortaokul öğrencisinin",
        8,
        "Ortaokul 7. sınıf öğrencilerinin uyku ve rüya dünyasını inceleyen gelişimsel araştırmadan.",
        None,
    ),
    "melissa": (
        "12–21 yaşlarında genç bir kızın (Melissa)",
        8,
        "Melissa'nın ergenlikten gençliğe geçiş yıllarındaki rüya günlüğünden.",
        None,
    ),
    "jeff": (
        "17–18 yaşında lüsid rüya gören bir lise öğrencisinin (Jeff)",
        8,
        "Bilinçli (lüsid) rüya deneyimleri açısından zengin Jeff gençlik günlüğünden.",
        None,
    ),
    "ucsc_women": (
        "20'li yaşlarında bir üniversite öğrencisi kadının",
        8,
        "UC Santa Cruz üniversiteli kadın öğrencilerle yapılan araştırmadan.",
        None,
    ),
    "samantha": (
        "20'li yaşlarında genç bir kadının (Samantha)",
        8,
        "Samantha kişisel genç yetişkinlik günlüğünden.",
        None,
    ),
    "chuck": (
        "yetişkin bir erkeğin (Chuck)",
        32,
        "DreamBank bireysel arşivlerinden Chuck serisinden.",
        None,
    ),
    "wedding": (
        "düğün hazırlığı dönemindeki bir kadının",
        32,
        "Evlilik hazırlığı sürecindeki bir kadının geçiş dönemi rüyalarından.",
        None,
    ),
    "bosnak": (
        "yetişkin bir erkeğin (Bosnak)",
        32,
        "Psikoterapist Robert Bosnak tarafından derlenen vaka rüya serisinden.",
        None,
    ),
    "angie": (
        "genç bir öğrencinin (Angie)",
        8,
        "Üniversite dönemi rüyalarını kaydeden Angie günlüğünden.",
        None,
    ),
    "nancy": (
        "yetişkin bir kadının (Nancy)",
        32,
        "DreamBank arşivindeki Nancy kişisel günlüğünden.",
        None,
    ),
    "joan": (
        "yetişkin bir kadının (Joan)",
        32,
        "1970'lerden Joan kişisel rüya arşivinden.",
        None,
    ),
    "mack": (
        "yetişkin bir erkeğin (Mack)",
        32,
        "DreamBank arşivindeki Mack erkek günlüğünden.",
        None,
    ),
    "vickie": (
        "genç bir kadının (Vickie)",
        32,
        "1990'lardan Vickie genç kadın rüya günlüğünden.",
        None,
    ),
    "toby": (
        "yetişkin bir erkeğin (Toby)",
        32,
        "DreamBank arşivindeki Toby kişisel rüya serisinden.",
        None,
    ),
    "tom": (
        "yetişkin bir erkeğin (Tom)",
        32,
        "DreamBank arşivindeki Tom kişisel rüya günlüğünden.",
        None,
    ),
    "dahlia": (
        "genç bir kadının (Dahlia)",
        8,
        "Genç yetişkinlik döneminde rüyalarını kaleme alan Dahlia günlüğünden.",
        None,
    ),
    "mark": (
        "yetişkin bir erkeğin (Mark)",
        32,
        "DreamBank arşivindeki Mark kişisel rüya günlüğünden.",
        None,
    ),
    "ringo": (
        "müzik tutkunu genç bir erkeğin (Ringo)",
        16,
        "Müzik ve sahne kültürüyle iç içe yaşayan Ringo takma adlı katılımcının rüya arşivinden.",
        None,
    ),
}

BRACKET_HEADER_RE = re.compile(r'^\s*\[["\']?[^\]\n]{1,90}["\']?\]\s*')
MULTI_SPACE_RE = re.compile(r'[ \t]{2,}')


def clean_dream_text(text: str) -> str:
    if not text:
        return ""
    cleaned = html.unescape(text)
    stripped = BRACKET_HEADER_RE.sub("", cleaned, count=1).strip()
    # Metnin tamamını silmemek için sadece geride anlamlı metin kalıyorsa başlığı at.
    if len(stripped) >= 18:
        cleaned = stripped
    cleaned = MULTI_SPACE_RE.sub(" ", cleaned).strip()
    return cleaned


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def format_year_display_and_phrase(
    series_id: str, year: int, existing_display: str | None
) -> tuple[int, str, str]:
    # izzy-all serisindeki 2 bozuk erken tarihli kaydı (1900, 1910) düzelt
    fixed_year = year
    fixed_display = (existing_display or str(year)).strip()
    if series_id == "izzy-all" and year < 1995:
        fixed_year = 2004
        fixed_display = "2004"

    rule = SERIES_RULES.get(series_id)
    if rule and rule[3]:
        fixed_display = rule[3]

    # year_display bir aralık veya "'ler" ise akıcı bulunma eki kur
    disp = fixed_display or str(fixed_year)
    if disp.endswith("ler") or disp.endswith("lar") or "–" in disp or "-" in disp:
        if disp.endswith("'ler"):
            loc = f"{disp}de"
        elif disp.endswith("'lar"):
            loc = f"{disp}da"
        else:
            last_y_m = re.search(r"(\d{4})\s*$", disp)
            if last_y_m:
                tail_loc = year_locative_tr(int(last_y_m.group(1)))
                suffix = tail_loc.split("'")[-1]
                loc = f"{disp}'{suffix}"
            else:
                loc = year_locative_tr(fixed_year)
    elif re.fullmatch(r"\d{4}", disp):
        loc = year_locative_tr(int(disp))
    else:
        loc = year_locative_tr(fixed_year)

    return fixed_year, disp, loc


def main() -> None:
    tp_path = BUNDLE_DIR / "topics_and_personas.json"
    db_path = BUNDLE_DIR / "dreams_archive.sqlite"
    gal_path = BUNDLE_DIR / "galaxy_points.bin"
    manifest_path = BUNDLE_DIR / "manifest.json"

    # 1. topics_and_personas.json güncellemesi
    tp_data = json.loads(tp_path.read_text(encoding="utf-8"))
    topic_kw_map: dict[int, list[str]] = {}
    for topic in tp_data.get("topics", []):
        tid = int(topic["topic_id"])
        if tid in TOPIC_FIXES:
            new_title, new_kws = TOPIC_FIXES[tid]
            topic["title_tr"] = new_title
            topic["keywords_tr"] = new_kws
        topic_kw_map[tid] = list(topic["keywords_tr"])

    # series_personas bölümünü ve data/series_personas.json'ı güncel tut
    sp_data = json.loads(SERIES_PERSONAS_PATH.read_text(encoding="utf-8"))
    for sid, (role_gen, cf, bio, default_yd) in SERIES_RULES.items():
        if sid not in sp_data["series"]:
            sp_data["series"][sid] = {
                "decade": 1990,
                "year_display": default_yd or "1990'lar",
                "estimated_age_tr": "yetişkin",
                "role_genitive_tr": role_gen,
                "persona_sentence_tr": f"1990'larda yaşamış {role_gen}",
                "historical_bio_tr": bio,
                "cohort_flags": cf,
            }
        else:
            sp_data["series"][sid]["role_genitive_tr"] = role_gen
            sp_data["series"][sid]["cohort_flags"] = cf
            sp_data["series"][sid]["historical_bio_tr"] = bio
    SERIES_PERSONAS_PATH.write_text(
        json.dumps(sp_data, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    tp_data["series_personas"] = sp_data.get("series", {})
    tp_path.write_text(
        json.dumps(tp_data, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"[OK] {tp_path.name} güncellendi ({len(topic_kw_map)} arketip).")

    # 2. dreams_archive.sqlite temizliği & güncellemesi
    con = sqlite3.connect(db_path)
    cur = con.cursor()
    rows = cur.execute(
        "SELECT id, series_id, year, year_display, cohort_flags, topic_id, "
        "persona_sentence_tr, historical_bio_tr, text_tr, text_en, symbols_json "
        "FROM dreams ORDER BY id ASC"
    ).fetchall()

    updates = []
    gal_sync: dict[int, tuple[int, int]] = {}  # id -> (year, cohort_flags)
    missing_rules: set[str] = set()

    for row in rows:
        (
            dream_id,
            series_id,
            year,
            year_display,
            cohort_flags,
            topic_id,
            persona_tr,
            bio_tr,
            text_tr,
            text_en,
            symbols_json,
        ) = row

        fixed_year, fixed_display, loc_phrase = format_year_display_and_phrase(
            series_id, int(year), year_display
        )

        rule = SERIES_RULES.get(series_id)
        if rule is None:
            missing_rules.add(series_id)
            new_cf = int(cohort_flags)
            new_persona = f"{loc_phrase} yaşamış bir rüyacının"
            new_bio = bio_tr
        else:
            role_gen, new_cf, new_bio, _ = rule
            new_persona = f"{loc_phrase} yaşamış {role_gen}"

        new_symbols = json.dumps(
            topic_kw_map.get(int(topic_id), ["rüya", "sembol", "zihin", "duygu"]),
            ensure_ascii=False,
        )
        new_text_tr = clean_dream_text(text_tr)
        new_text_en = clean_dream_text(text_en)

        updates.append(
            (
                fixed_year,
                fixed_display,
                new_cf,
                new_persona,
                new_bio,
                new_text_tr,
                new_text_en,
                new_symbols,
                dream_id,
            )
        )
        gal_sync[dream_id] = (fixed_year, new_cf)

    cur.executemany(
        """
        UPDATE dreams
        SET year = ?,
            year_display = ?,
            cohort_flags = ?,
            persona_sentence_tr = ?,
            historical_bio_tr = ?,
            text_tr = ?,
            text_en = ?,
            symbols_json = ?
        WHERE id = ?
        """,
        updates,
    )
    con.commit()
    con.execute("VACUUM")
    con.close()
    if missing_rules:
        print(f"[WARN] Kural tanımlanmayan seriler: {sorted(missing_rules)}")
    print(f"[OK] {db_path.name} güncellendi ({len(updates)} rüya).")

    # 3. galaxy_points.bin senkronizasyonu (X, Y, Z ve topic_id korunur)
    gal_bytes = bytearray(gal_path.read_bytes())
    magic, version, count, stride = struct.unpack_from("<4sIII", gal_bytes, 0)
    assert magic == b"DRMG" and version == 1 and stride == 20
    assert count == len(updates), f"Count mismatch: {count} vs {len(updates)}"

    for i in range(count):
        off = 16 + i * stride
        x, y, z, tid, flg, yr, pad = struct.unpack_from("<fffHHHH", gal_bytes, off)
        new_yr, new_cf = gal_sync[i]
        struct.pack_into("<fffHHHH", gal_bytes, off, x, y, z, tid, new_cf, new_yr, pad)

    gal_path.write_bytes(gal_bytes)
    print(f"[OK] {gal_path.name} senkronize edildi ({count} yıldız).")

    # 4. manifest.json güncellemesi
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    manifest["bundle_version"] = "1.1.0"
    total_raw = 0
    for entry in manifest["files"]:
        fpath = BUNDLE_DIR / entry["name"]
        entry["raw_size_bytes"] = fpath.stat().st_size
        entry["raw_sha256"] = sha256_file(fpath)
        total_raw += entry["raw_size_bytes"]
    manifest["total_raw_bytes"] = total_raw
    manifest_path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"[OK] {manifest_path.name} güncellendi (v{manifest['bundle_version']}).")


if __name__ == "__main__":
    main()
