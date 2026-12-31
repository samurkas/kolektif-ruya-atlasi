#!/usr/bin/env python3
"""
Kolektif Rüya Atlası — Yerleşik Demo Kozmos (Seed Bundle) ve Parity Test Üreticisi

Üretilen dosyalar:
  - mobile_app/assets/seed_bundle/dream_vectors_fp16.bin  (DRMV 16B header + 300 x 384 FP16)
  - mobile_app/assets/seed_bundle/galaxy_points.bin       (DRMG 16B header + 300 x 20B hizalı)
  - mobile_app/assets/seed_bundle/dreams_archive.sqlite   (Notebook 05 ile birebir aynı şema)
  - mobile_app/assets/seed_bundle/mobile_tokenizer.json   (Saf Dart Viterbi Unigram sözlüğü)
  - mobile_app/assets/seed_bundle/topics_and_personas.json
  - mobile_app/assets/seed_bundle/similarity_calibration.json
  - mobile_app/test/fixtures/tokenizer_parity.json        (15 Türkçe/emoji Python↔Dart eşleşme testi)
"""

from __future__ import annotations

import ast
import hashlib
import json
import math
import random
import sqlite3
import struct
import unicodedata
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
PERSONAS_PATH = ROOT_DIR / "data" / "series_personas.json"
NB02_PATH = ROOT_DIR / "colab" / "02_bge_m3_distillation_and_onnx.ipynb"
SEED_DIR = ROOT_DIR / "mobile_app" / "assets" / "seed_bundle"
FIXTURE_DIR = ROOT_DIR / "mobile_app" / "test" / "fixtures"

DIM = 384
STRIDE = 20
TARGET_COUNT = 300
EMOTION_KEYS = ["korku_kaygi", "hayret_merak", "huzun_ozlem", "ofke_catisma", "huzur_nese"]

TOPICS = [
    {
        "topic_id": 0,
        "title_tr": "Derin Sular ve Dalgalar",
        "title_en": "Deep Water & Waves",
        "keywords_tr": ["su", "okyanus", "dalga", "deniz", "yüzme", "göl"],
        "keywords_en": ["water", "ocean", "wave", "sea", "swim", "lake"],
        "color_hex": "#38bdf8",
        "center_3d": [-48.0, 12.0, 32.0],
        "emo_base": [0.46, 0.58, 0.34, 0.14, 0.42],
        "chars": ["yabanci"],
    },
    {
        "topic_id": 1,
        "title_tr": "Gökyüzünde Uçuş",
        "title_en": "Flight & Sky",
        "keywords_tr": ["uçuş", "gökyüzü", "bulut", "kanat", "süzülme", "rüzgar"],
        "keywords_en": ["flight", "sky", "cloud", "wings", "float", "wind"],
        "color_hex": "#818cf8",
        "center_3d": [18.0, 56.0, -28.0],
        "emo_base": [0.18, 0.84, 0.16, 0.08, 0.79],
        "chars": [],
    },
    {
        "topic_id": 2,
        "title_tr": "Yükseklik ve Düşüş",
        "title_en": "Heights & Falling",
        "keywords_tr": ["düşüş", "uçurum", "çatı", "köprü", "asansör", "yükseklik"],
        "keywords_en": ["falling", "cliff", "roof", "bridge", "elevator", "height"],
        "color_hex": "#f97316",
        "center_3d": [52.0, -30.0, 22.0],
        "emo_base": [0.85, 0.48, 0.22, 0.19, 0.09],
        "chars": ["yabanci"],
    },
    {
        "topic_id": 3,
        "title_tr": "Okul ve Sınav Kaygısı",
        "title_en": "Exams & School",
        "keywords_tr": ["sınav", "okul", "sınıf", "öğretmen", "üniversite", "kalem"],
        "keywords_en": ["exam", "school", "class", "teacher", "college", "pencil"],
        "color_hex": "#facc15",
        "center_3d": [-24.0, 42.0, -45.0],
        "emo_base": [0.74, 0.36, 0.29, 0.31, 0.18],
        "chars": ["kalabalik"],
    },
    {
        "topic_id": 4,
        "title_tr": "Kovalanma ve Kaçış",
        "title_en": "Chase & Escape",
        "keywords_tr": ["kovalama", "kaçış", "koşmak", "karanlık", "sokak", "saklanma"],
        "keywords_en": ["chase", "escape", "running", "dark", "street", "hiding"],
        "color_hex": "#ef4444",
        "center_3d": [60.0, 8.0, -24.0],
        "emo_base": [0.89, 0.38, 0.18, 0.56, 0.06],
        "chars": ["yabanci"],
    },
    {
        "topic_id": 5,
        "title_tr": "Gizli Odalar ve Evler",
        "title_en": "Hidden Rooms & Houses",
        "keywords_tr": ["ev", "oda", "kapı", "merdiven", "bodrum", "anahtar"],
        "keywords_en": ["house", "room", "door", "stairs", "basement", "key"],
        "color_hex": "#c084fc",
        "center_3d": [-12.0, -18.0, 56.0],
        "emo_base": [0.35, 0.72, 0.44, 0.12, 0.38],
        "chars": ["aile_tanidik"],
    },
    {
        "topic_id": 6,
        "title_tr": "Savaş ve Çatışma",
        "title_en": "War & Conflict",
        "keywords_tr": ["savaş", "asker", "siren", "siper", "ateş", "çatışma"],
        "keywords_en": ["war", "soldier", "siren", "trench", "fire", "battle"],
        "color_hex": "#fb7185",
        "center_3d": [42.0, -48.0, -34.0],
        "emo_base": [0.84, 0.31, 0.52, 0.76, 0.05],
        "chars": ["kalabalik", "yabanci"],
    },
    {
        "topic_id": 7,
        "title_tr": "Kayıp ve Yas Yankıları",
        "title_en": "Loss & Memory",
        "keywords_tr": ["kayıp", "özlem", "anne", "dede", "veda", "mektup"],
        "keywords_en": ["loss", "longing", "mother", "grandfather", "farewell", "letter"],
        "color_hex": "#94a3b8",
        "center_3d": [-56.0, -26.0, -18.0],
        "emo_base": [0.22, 0.41, 0.88, 0.09, 0.45],
        "chars": ["aile_tanidik"],
    },
    {
        "topic_id": 8,
        "title_tr": "Sadık Hayvanlar ve Orman",
        "title_en": "Animals & Forest",
        "keywords_tr": ["köpek", "kedi", "at", "orman", "ağaç", "kuş"],
        "keywords_en": ["dog", "cat", "horse", "forest", "tree", "bird"],
        "color_hex": "#34d399",
        "center_3d": [-30.0, 26.0, 46.0],
        "emo_base": [0.21, 0.64, 0.19, 0.13, 0.74],
        "chars": ["hayvan_doga"],
    },
    {
        "topic_id": 9,
        "title_tr": "Yolculuk ve Trenler",
        "title_en": "Trains & Journeys",
        "keywords_tr": ["tren", "araba", "yol", "istasyon", "bilet", "köprü"],
        "keywords_en": ["train", "car", "road", "station", "ticket", "bridge"],
        "color_hex": "#2dd4bf",
        "center_3d": [6.0, -40.0, 38.0],
        "emo_base": [0.43, 0.56, 0.37, 0.24, 0.39],
        "chars": ["kalabalik"],
    },
    {
        "topic_id": 10,
        "title_tr": "Sesler ve Karanlık Mekânlar",
        "title_en": "Echoes & Darkness",
        "keywords_tr": ["ses", "yankı", "koridor", "karanlık", "dokunuş", "ayak"],
        "keywords_en": ["sound", "echo", "corridor", "darkness", "touch", "footstep"],
        "color_hex": "#60a5fa",
        "center_3d": [-6.0, 14.0, -60.0],
        "emo_base": [0.54, 0.77, 0.31, 0.16, 0.26],
        "chars": ["yabanci"],
    },
    {
        "topic_id": 11,
        "title_tr": "Sahne, Müzik ve Kozmos",
        "title_en": "Stage, Music & Cosmos",
        "keywords_tr": ["piyano", "müzik", "sahne", "yıldız", "ay", "ışık"],
        "keywords_en": ["piano", "music", "stage", "star", "moon", "light"],
        "color_hex": "#f5c451",
        "center_3d": [28.0, 34.0, 48.0],
        "emo_base": [0.14, 0.86, 0.22, 0.06, 0.85],
        "chars": ["kalabalik"],
    },
]

DREAM_TEMPLATES = {
    0: [
        ("Berrak bir deniz kıyısında yürürken dev dalgalar yükseldi ama su ılıktı ve nefes alabildiğimi fark ettim.", "Walking along a clear seashore, huge waves rose, yet the water was warm and I realized I could breathe."),
        ("Gece karanlığında bir gölün ortasında yüzüyordum; suyun altından gümüş renkli ışıklar süzülüyordu.", "I was swimming in the middle of a lake at night while silver lights shimmered beneath the water."),
        ("Limanda beklerken okyanus yükseldi ve eski sokakları sessiz bir nehire dönüştürdü.", "While waiting at the harbor, the ocean rose and turned the old streets into a quiet river."),
    ],
    1: [
        ("Kollarımı açıp rüzgara bıraktığımda şehrin çatıları üzerinden sessizce süzülmeye başladım.", "When I spread my arms to the wind, I began gliding silently above the rooftops of the city."),
        ("Bulutların arasından geçerek hiç görmediğim mavi bir adaya doğru uçuyordum.", "I was flying through the clouds toward a blue island I had never seen before."),
        ("Merdivenin son basamağında ayaklarım yerden kesildi ve gökyüzündeki yıldızlara yükseldim.", "On the last step of the stairs my feet left the ground and rose toward the stars in the sky."),
    ],
    2: [
        ("Yüksek bir binanın çatısında dengemi kaybettim; düşerken zaman yavaşlamış gibiydi.", "I lost my balance on the roof of a tall building; as I fell, time seemed to slow down."),
        ("Dar bir köprünün ortasında rüzgar şiddetlendi ve uçurumun kenarında asılı kaldım.", "In the middle of a narrow bridge the wind grew fierce and I hung at the edge of the cliff."),
        ("Asansör aniden frenini kaybetti, katları hızla geçerek aşağı inmeye başladı.", "The elevator suddenly lost its brakes and plunged downward past floor after floor."),
    ],
    3: [
        ("Üniversite sınavına geç kalmıştım; sınıfa girdiğimde kalemim yoktu ve sorular yabancı bir dildeydi.", "I arrived late to the university exam; inside the classroom I had no pencil and the questions were in a foreign language."),
        ("Eski okulumda öğretmen beni tahtaya kaldırdı ama dersin adını bile hatırlayamıyordum.", "In my old school the teacher called me to the board, yet I could not remember the name of the subject."),
        ("Kütüphanede yarınki sınav notlarımı ararken tüm raflar labirente dönüştü.", "Searching the library for tomorrow's exam notes, all the shelves turned into a labyrinth."),
    ],
    4: [
        ("Karanlık bir sokakta gölge gibi biri beni kovalıyordu; koşmaya çalışıyordum ama ayaklarım ağırdı.", "In a dark street a shadowy figure chased me; I tried to run but my feet felt impossibly heavy."),
        ("Eski bir deponun koridorlarında saklanırken ayak sesleri gittikçe yaklaştı.", "Hiding in the corridors of an old warehouse, footsteps echoed closer and closer."),
        ("Kırmızı ışıklı ara sokaktan kaçarken bütün kapılar kilitli görünüyordu.", "Fleeing through a red-lit alley, every single door appeared to be locked."),
    ],
    5: [
        ("Çocukluk evimizin bodrumunda daha önce hiç görmediğim gizli bir oda ve eski bir piyano buldum.", "In the basement of our childhood house I discovered a hidden room and an old piano I had never seen."),
        ("Evimde yeni bir kapı açıldı ve ardında güneş alan geniş bir kütüphane belirdi.", "A new door opened inside my house, revealing a sunlit spacious library beyond it."),
        ("Döne döne çıkan ahşap bir merdiven beni kilitli çatı katındaki eski bavullara götürdü.", "A winding wooden staircase led me to old suitcases in a locked attic."),
    ],
    6: [
        ("Siren sesleri geceyi yırtarken siperde bekliyorduk; uzaktaki tepelerden ışık izleri yükseliyordu.", "Sirens tore through the night as we waited in the trench; streaks of light rose from distant hills."),
        ("Sisli bir ormanda eski asker arkadaşlarımla yürürken aniden çatışma sesleri yankılandı.", "Walking through a foggy forest with old fellow soldiers, sounds of battle suddenly echoed around us."),
        ("Ateş ve duman arasında radyodan gelen kısık sesi duymaya çalışıyordum.", "Amid fire and smoke, I strained to hear the faint voice coming through the radio."),
    ],
    7: [
        ("Yıllar önce kaybettiğim dedem mutfak masasında oturmuş bana gülümseyerek çay uzatıyordu.", "My grandfather who passed away years ago sat at the kitchen table smiling and handed me tea."),
        ("Eski bir mektubu açtığımda annemin sesi odanın içinde yankılandı.", "When I opened an old letter, my mother's voice resonated softly through the room."),
        ("İstasyon peronunda tanıdık birine veda ediyordum; sis inince sadece valizi kaldı.", "On the station platform I said goodbye to someone dear; as fog fell, only their suitcase remained."),
    ],
    8: [
        ("Sonbahar ormanında yürürken beyaz bir köpek yanıma gelip bana gizli bir patika gösterdi.", "Walking in an autumn forest, a white dog approached and led me down a hidden path."),
        ("Yeşil çayırlarda özgürce koşan at sürüsünün arasında duruyordum, içimde derin bir huzur vardı.", "I stood among a herd of horses running freely over green meadows and felt deep peace."),
        ("Pencere pervazına konan mavi kuş benimle kelimeler olmadan konuştu.", "A blue bird perched on the windowsill and spoke to me without words."),
    ],
    9: [
        ("Gece treninin bileti elimdeydi ama istasyona vardığımda tren raylardan ayrılmaya başlamıştı.", "I held the ticket for the night train, yet when I reached the station it was already pulling away."),
        ("Direksiyonu zor tuttuğum eski bir arabayla virajlı dağ yolundan denize doğru iniyordum.", "Steering an old car down a winding mountain road, I headed straight toward the sea."),
        ("Uzun bir köprüden geçen kırmızı otobüste herkes pencereden aynı yıldızı izliyordu.", "Inside a red bus crossing a long bridge, everyone watched the same star through the window."),
    ],
    10: [
        ("Hiçbir şey göremediğim geniş bir koridorda yankılanan ayak sesleri bana yönümü gösterdi.", "In a vast corridor where I could see nothing, echoing footsteps guided my way."),
        ("Rüzgarın pencere camına vuran ritmi ve ahşap kokusu bütün mekânı zihnimde çizdi.", "The rhythm of wind on the glass and the scent of wood sketched the entire room in my mind."),
        ("Soğuk taş duvarlara dokunarak sessiz bir avluya açılan kemerli kapıyı buldum.", "Touching the cold stone walls, I found an arched doorway opening into a quiet courtyard."),
    ],
    11: [
        ("Büyük bir konser salonunda sahneye çıkıp daha önce hiç çalmadığım bir piyanoda yeni bir melodi çaldım.", "I stepped onto the stage of a grand concert hall and played a new melody on a piano I had never touched."),
        ("Gökyüzünde iki ay ve mor bulutlar vardı; yıldızlar elimi uzatsam değecek kadar alçalmıştı.", "Two moons and violet clouds hung in the sky; the stars descended close enough to touch."),
        ("Karanlık meydanda herkes elinde küçük bir ışık tutuyordu ve gökyüzünde altın çizgiler belirdi.", "In the dark plaza everyone held a small light as golden lines shimmered across the sky."),
    ],
}


def deterministic_embed_384(text: str, topic_id: int) -> list[float]:
    """Dart tarafındaki FallbackSeedEmbedder ile aynı hash mantığında deterministik 384-d vektör."""
    vec = [0.0] * DIM
    # Arketip çapa bileşeni (ilk 12 slot + sinüzoidal dağılım)
    for d in range(DIM):
        angle = (topic_id + 1) * 0.731 + d * 0.197
        vec[d] += 0.55 * math.sin(angle)

    # Kelime ve 3-gram bileşenleri (TR/EN küçük harf)
    norm = unicodedata.normalize("NFKC", text).lower()
    tokens = [t.strip(".,!?;:'\"()-") for t in norm.split()]
    for tok in tokens:
        if not tok:
            continue
        h = int.from_bytes(hashlib.blake2b(tok.encode("utf-8"), digest_size=4).digest(), "little")
        idx1 = h % DIM
        idx2 = (h >> 11) % DIM
        sign = 1.0 if ((h >> 22) & 1) == 0 else -1.0
        vec[idx1] += 0.45 * sign
        vec[idx2] += 0.25 * (-sign)

    # L2 normalizasyon
    norm_val = math.sqrt(sum(v * v for v in vec))
    if norm_val < 1e-12:
        norm_val = 1.0
    return [v / norm_val for v in vec]


def load_viterbi_funcs():
    with open(NB02_PATH, "r", encoding="utf-8") as f:
        nb = json.load(f)
    ns = {"unicodedata": unicodedata, "math": math}
    for cell in nb["cells"]:
        if cell["cell_type"] != "code":
            continue
        src = "".join(cell["source"])
        if "def encode_unigram_viterbi(" in src:
            tree = ast.parse(src)
            for node in tree.body:
                if isinstance(node, ast.FunctionDef):
                    mod = ast.Module(body=[node], type_ignores=[])
                    exec(compile(mod, str(NB02_PATH), "exec"), ns)
    return ns["encode_unigram_viterbi"]


def build_compact_tokenizer() -> dict:
    base_pieces = [
        ["<s>", 0.0],
        ["<pad>", 0.0],
        ["</s>", 0.0],
        ["<unk>", 0.0],
        ["\u2581", -2.2],
    ]
    # Türkçe + ASCII tüm tek karakterler
    chars = (
        "abcçdefgğhıijklmnoöprsştuüvyzqwx"
        "ABCÇDEFGĞHIİJKLMNOÖPRSŞTUÜVYZQWX"
        "0123456789.,!?;:'\"()-_/âîûÂÎÛ"
    )
    seen = {p[0] for p in base_pieces}
    for ch in chars:
        if ch not in seen:
            base_pieces.append([ch, -4.8])
            seen.add(ch)

    # Sık geçen Türkçe / İngilizce rüya alt kelimeleri
    subwords = [
        "\u2581rüyamda", "\u2581rüya", "\u2581çok", "\u2581bir", "\u2581ve", "\u2581ama",
        "\u2581yüksek", "\u2581düştüm", "\u2581düş", "\u2581uç", "\u2581uçuyordum", "\u2581gökyüzü",
        "\u2581deniz", "\u2581okyanus", "\u2581dalga", "\u2581sınav", "\u2581okul", "\u2581sınıf",
        "\u2581kovala", "\u2581kaç", "\u2581karanlık", "\u2581sokak", "\u2581ev", "\u2581oda",
        "\u2581kapı", "\u2581merdiven", "\u2581savaş", "\u2581asker", "\u2581köpek", "\u2581kedi",
        "\u2581orman", "\u2581tren", "\u2581araba", "\u2581köprü", "\u2581ses", "\u2581yankı",
        "\u2581piyano", "\u2581müzik", "\u2581yıldız", "\u2581ay", "\u2581diş", "\u2581anne",
        "\u2581baba", "\u2581dede", "\u2581kayıp", "\u2581gece", "\u2581ışık", "\u2581su",
        "lar", "ler", "ım", "im", "um", "üm", "da", "de", "ta", "te", "yor", "du", "dü",
        "tu", "tü", "dı", "di", "tı", "ti", "ın", "in", "un", "ün", "mı", "mi", "mu", "mü",
        "dream", "water", "sky", "fall", "falling", "school", "exam", "house", "room", "door",
        "war", "dark", "night", "train", "car", "dog", "forest", "light", "star", "music",
    ]
    for sw in subwords:
        if sw not in seen:
            score = -2.4 if len(sw) >= 5 else -3.0
            base_pieces.append([sw, score])
            seen.add(sw)

    return {
        "version": "1.0.0-seed",
        "model_type": "unigram_viterbi",
        "pieces": base_pieces,
        "bos_id": 0,
        "pad_id": 1,
        "eos_id": 2,
        "unk_id": 3,
        "max_length": 256,
    }


def pick_series_for_topic(topic_id: int, series_items: list[tuple[str, dict]], rng: random.Random):
    # Savaş ve görme engelli kümelerini doğrudan ilgili DreamBank serilerine bağla
    if topic_id == 6:
        preferred = [x for x in series_items if x[1]["cohort_flags"] & 1]
    elif topic_id == 10:
        preferred = [x for x in series_items if x[1]["cohort_flags"] & 2]
    elif topic_id in (3, 1):
        preferred = [x for x in series_items if x[1]["cohort_flags"] & 8]
    elif topic_id in (5, 7):
        preferred = [x for x in series_items if x[1]["cohort_flags"] & 4]
    elif topic_id == 11:
        preferred = [x for x in series_items if x[1]["cohort_flags"] & 16]
    else:
        preferred = series_items
    if not preferred:
        preferred = series_items
    return rng.choice(preferred)


def main() -> None:
    rng = random.Random(20261228)
    SEED_DIR.mkdir(parents=True, exist_ok=True)
    FIXTURE_DIR.mkdir(parents=True, exist_ok=True)

    with open(PERSONAS_PATH, "r", encoding="utf-8") as f:
        persona_cfg = json.load(f)

    series_items = list(persona_cfg["series"].items())
    rows = []
    vectors = []

    for i in range(TARGET_COUNT):
        topic_id = i % len(TOPICS)
        topic = TOPICS[topic_id]
        text_tr, text_en = DREAM_TEMPLATES[topic_id][(i // len(TOPICS)) % len(DREAM_TEMPLATES[topic_id])]
        sid, meta = pick_series_for_topic(topic_id, series_items, rng)

        decade = int(meta["decade"])
        year = max(1912, min(2020, decade + rng.randint(0, 9)))
        year_display = str(year) if year != decade else meta["year_display"]

        # 3B sarmal küme konumu (arketip merkezi + gauss bulutsu dağılımı)
        cx, cy, cz = topic["center_3d"]
        x = max(-98.0, min(98.0, cx + rng.gauss(0.0, 12.5)))
        y = max(-98.0, min(98.0, cy + rng.gauss(0.0, 12.5)))
        z = max(-98.0, min(98.0, cz + rng.gauss(0.0, 12.5)))

        # 5 eksenli duygu skorları (hafif varyasyonla)
        emo = {
            EMOTION_KEYS[j]: round(max(0.02, min(0.99, topic["emo_base"][j] + rng.uniform(-0.11, 0.11))), 4)
            for j in range(5)
        }

        vec = deterministic_embed_384(text_tr + " " + " ".join(topic["keywords_tr"]), topic_id)
        vectors.append(vec)

        rows.append({
            "id": i,
            "series_id": sid,
            "year": year,
            "year_display": year_display,
            "cohort_flags": int(meta["cohort_flags"]),
            "topic_id": topic_id,
            "x": round(x, 4),
            "y": round(y, 4),
            "z": round(z, 4),
            "persona_sentence_tr": meta["persona_sentence_tr"],
            "historical_bio_tr": meta["historical_bio_tr"],
            "text_tr": text_tr,
            "text_en": text_en,
            "emotions_json": json.dumps(emo, ensure_ascii=False),
            "symbols_json": json.dumps(topic["keywords_tr"][:4], ensure_ascii=False),
            "characters_json": json.dumps(topic["chars"], ensure_ascii=False),
        })

    # 1) dream_vectors_fp16.bin (DRMV)
    vec_path = SEED_DIR / "dream_vectors_fp16.bin"
    with open(vec_path, "wb") as f:
        f.write(struct.pack("<4sIII", b"DRMV", 1, TARGET_COUNT, DIM))
        for v in vectors:
            f.write(struct.pack(f"<{DIM}e", *v))

    # 2) galaxy_points.bin (DRMG, 20-byte 4-byte hizalı)
    gal_path = SEED_DIR / "galaxy_points.bin"
    with open(gal_path, "wb") as f:
        f.write(struct.pack("<4sIII", b"DRMG", 1, TARGET_COUNT, STRIDE))
        for r in rows:
            f.write(
                struct.pack(
                    "<fffHHHH",
                    float(r["x"]),
                    float(r["y"]),
                    float(r["z"]),
                    int(r["topic_id"]) & 0xFFFF,
                    int(r["cohort_flags"]) & 0xFFFF,
                    int(r["year"]) & 0xFFFF,
                    0,
                )
            )

    # 3) dreams_archive.sqlite (Notebook 05 ile birebir aynı şema)
    db_path = SEED_DIR / "dreams_archive.sqlite"
    if db_path.exists():
        db_path.unlink()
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
    cur.executemany(
        "INSERT INTO dreams VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        [
            (
                r["id"], r["series_id"], r["year"], r["year_display"],
                r["cohort_flags"], r["topic_id"], r["x"], r["y"], r["z"],
                r["persona_sentence_tr"], r["historical_bio_tr"],
                r["text_tr"], r["text_en"], r["emotions_json"],
                r["symbols_json"], r["characters_json"],
            )
            for r in rows
        ],
    )
    cur.execute("CREATE INDEX idx_dreams_year ON dreams(year)")
    cur.execute("CREATE INDEX idx_dreams_cohort ON dreams(cohort_flags)")
    cur.execute("CREATE INDEX idx_dreams_topic ON dreams(topic_id)")
    conn.commit()
    cur.execute("VACUUM")
    conn.close()

    # 4) mobile_tokenizer.json
    mob_tok = build_compact_tokenizer()
    with open(SEED_DIR / "mobile_tokenizer.json", "w", encoding="utf-8") as f:
        json.dump(mob_tok, f, ensure_ascii=False)

    # 5) topics_and_personas.json
    topics_clean = [
        {k: v for k, v in t.items() if k not in ("center_3d", "emo_base", "chars")}
        | {"count": sum(1 for r in rows if r["topic_id"] == t["topic_id"])}
        for t in TOPICS
    ]
    tp = {
        "version": "1.0.0-seed",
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
        "topics": topics_clean,
        "cohort_bitmasks": persona_cfg["cohort_bitmasks"],
        "cohort_labels_tr": persona_cfg["cohort_labels_tr"],
        "series_personas": persona_cfg["series"],
    }
    with open(SEED_DIR / "topics_and_personas.json", "w", encoding="utf-8") as f:
        json.dump(tp, f, ensure_ascii=False, indent=2)

    # 6) similarity_calibration.json
    calib = {
        "version": "1.0.0-seed",
        "method": "piecewise_linear_quantile",
        "knots_cosine": [0.0, 0.15, 0.30, 0.45, 0.55, 0.65, 0.72, 0.80, 0.88, 0.94, 0.99],
        "knots_percent": [8.0, 22.0, 38.0, 56.0, 68.0, 79.0, 86.0, 91.5, 95.5, 98.0, 99.5],
        "stats": {"random_median": 0.28, "top5_median": 0.72, "top1_median": 0.80, "top1_p90": 0.88},
    }
    with open(SEED_DIR / "similarity_calibration.json", "w", encoding="utf-8") as f:
        json.dump(calib, f, indent=2)

    # 7) Python ↔ Dart Tokenizer Parity Fikstürü (15 Türkçe + noktalama + emoji cümlesi)
    encode_viterbi = load_viterbi_funcs()
    test_sentences = [
        "Rüyamda çok yüksek bir köprüden düştüm!",
        "Gökyüzünde bulutların arasından uçuyordum.",
        "Üniversite sınavına geç kaldım; kalemim yoktu.",
        "Çocukluk evimizin bodrumunda gizli bir oda buldum.",
        "Karanlık sokakta biri beni kovalıyordu — kaçamadım...",
        "Okyanus dalgaları ılık, nefes alabiliyordum.",
        "Savaş alanında sirenler çalıyordu!",
        "Şehir, ışık, yağmur, ğ, ş, ı, ö, ü, ç, İ!",
        "Köpek ve kedi ormanda birlikte koşuyordu.",
        "Gece trenini kaçırdım (2026).",
        "Piyano çalarken gökyüzünde iki ay vardı 🌙✨",
        "Aynı rüya...   çok   fazla   boşluk!",
        "Hiçbir şey göremediğim karanlık koridorda sesler yankılandı.",
        "   ",
        "In my dream I was flying above the ocean!",
    ]
    parity_cases = []
    for idx, sent in enumerate(test_sentences):
        ids, mask = encode_viterbi(sent, mob_tok, max_length=mob_tok["max_length"])
        parity_cases.append({
            "case_id": idx,
            "text": sent,
            "token_ids": [int(x) for x in ids],
            "attention_mask": [int(m) for m in mask],
        })
    parity_path = FIXTURE_DIR / "tokenizer_parity.json"
    with open(parity_path, "w", encoding="utf-8") as f:
        json.dump({"version": "1.0.0", "cases": parity_cases}, f, ensure_ascii=False, indent=2)

    print(f"[OK] Demo Kozmos paketi üretildi -> {SEED_DIR} ({TARGET_COUNT} rüya)")
    print(f"[OK] Tokenizer parity fikstürü üretildi -> {parity_path} ({len(parity_cases)} test cümlesi)")


if __name__ == "__main__":
    main()
