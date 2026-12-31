import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import '../core/constants/cohort_flags.dart';
import '../data/models/dream_models.dart';
import 'tokenizer_dart.dart';

/// Tam Colab paketi yüklendiğinde `flutter_onnxruntime` ile 3 ONNX modelini
/// (`dream_encoder_int8.onnx`, `umap_3d_projector.onnx`, `dream_heads.onnx`)
/// cihaz içinde çalıştırır.
///
/// Demo Kozmos (ONNX dosyaları henüz yüklenmemişken) modunda ise
/// `scripts/generate_seed_bundle.py` ile aynı deterministik 384-d uzayı üreten
/// güvenli `FallbackSeedEmbedder` devreye girer.
class OnnxDreamEngine {
  OnnxDreamEngine._({
    required this.tokenizer,
    required this.topics,
    this._encoderSession,
    this._projectorSession,
    this._headsSession,
  });

  final DartUnigramTokenizer tokenizer;
  final List<TopicArchetype> topics;
  final OrtSession? _encoderSession;
  final OrtSession? _projectorSession;
  final OrtSession? _headsSession;

  bool get isOnnxActive => _encoderSession != null;

  static Future<OnnxDreamEngine> create({
    required DartUnigramTokenizer tokenizer,
    required List<TopicArchetype> topics,
    String? encoderPath,
    String? projectorPath,
    String? headsPath,
  }) async {
    OrtSession? encoder;
    OrtSession? projector;
    OrtSession? heads;

    if (encoderPath != null) {
      final ort = OnnxRuntime();
      final opts = OrtSessionOptions(intraOpNumThreads: 2);
      encoder = await ort.createSession(encoderPath, options: opts);
      if (projectorPath != null) {
        projector = await ort.createSession(projectorPath, options: opts);
      }
      if (headsPath != null) {
        heads = await ort.createSession(headsPath, options: opts);
      }
    }

    return OnnxDreamEngine._(
      tokenizer: tokenizer,
      topics: topics,
      encoderSession: encoder,
      projectorSession: projector,
      headsSession: heads,
    );
  }

  Future<DreamInferenceOutput> infer(String text) async {
    final encoder = _encoderSession;
    if (encoder == null) {
      return FallbackSeedEmbedder.infer(text: text, topics: topics);
    }

    final tok = tokenizer.encode(text);
    final seqLen = tok.inputIds.length;
    final idsTensor = await OrtValue.fromList(
      Int64List.fromList(tok.inputIds),
      [1, seqLen],
    );
    final maskTensor = await OrtValue.fromList(
      Int64List.fromList(tok.attentionMask),
      [1, seqLen],
    );

    Map<String, OrtValue> encOutputs = const {};
    OrtValue? embInput;
    Map<String, OrtValue> projOutputs = const {};
    Map<String, OrtValue> headOutputs = const {};

    try {
      encOutputs = await encoder.run({
        'input_ids': idsTensor,
        'attention_mask': maskTensor,
      });
      final embVal = encOutputs['embedding'] ?? encOutputs.values.first;
      final embFlat = await embVal.asFlattenedList();
      final embedding = Float32List(embFlat.length);
      var normSq = 0.0;
      for (var i = 0; i < embFlat.length; i++) {
        final v = (embFlat[i] as num).toDouble();
        embedding[i] = v;
        normSq += v * v;
      }
      final norm = math.sqrt(normSq);
      if (norm > 1e-12) {
        for (var i = 0; i < embedding.length; i++) {
          embedding[i] = embedding[i] / norm;
        }
      }

      var x = 0.0;
      var y = 0.0;
      var z = 0.0;
      final emotions = <String, double>{};
      var predictedTopicId = 0;

      if (_projectorSession != null || _headsSession != null) {
        embInput = await OrtValue.fromList(embedding, [1, embedding.length]);
      }

      final proj = _projectorSession;
      if (proj != null && embInput != null) {
        projOutputs = await proj.run({'embedding': embInput});
        final cVal = projOutputs['coords_3d'] ?? projOutputs.values.first;
        final cFlat = await cVal.asFlattenedList();
        if (cFlat.length >= 3) {
          x = (cFlat[0] as num).toDouble();
          y = (cFlat[1] as num).toDouble();
          z = (cFlat[2] as num).toDouble();
        }
      }

      final heads = _headsSession;
      if (heads != null && embInput != null) {
        headOutputs = await heads.run({'embedding': embInput});
        final emoVal = headOutputs['emotions'];
        if (emoVal != null) {
          final eFlat = await emoVal.asFlattenedList();
          for (var i = 0; i < EmotionAxes.keys.length && i < eFlat.length; i++) {
            emotions[EmotionAxes.keys[i]] =
                (eFlat[i] as num).toDouble().clamp(0.0, 1.0);
          }
        }
        final tVal = headOutputs['topic_probs'];
        if (tVal != null) {
          final tFlat = await tVal.asFlattenedList();
          var bestIdx = 0;
          var bestProb = -1.0;
          for (var i = 0; i < tFlat.length; i++) {
            final p = (tFlat[i] as num).toDouble();
            if (p > bestProb) {
              bestProb = p;
              bestIdx = i;
            }
          }
          predictedTopicId = bestIdx;
        }
      }

      if (emotions.isEmpty) {
        for (final k in EmotionAxes.keys) {
          emotions[k] = 0.25;
        }
      }

      return DreamInferenceOutput(
        embedding: embedding,
        x: x,
        y: y,
        z: z,
        emotions: emotions,
        predictedTopicId: predictedTopicId,
        usedOnnx: true,
      );
    } finally {
      await idsTensor.dispose();
      await maskTensor.dispose();
      await embInput?.dispose();
      for (final v in encOutputs.values) {
        await v.dispose();
      }
      for (final v in projOutputs.values) {
        await v.dispose();
      }
      for (final v in headOutputs.values) {
        await v.dispose();
      }
    }
  }

  Future<void> dispose() async {
    await _encoderSession?.close();
    await _projectorSession?.close();
    await _headsSession?.close();
  }
}

/// Demo Kozmos (ONNX modelleri henüz yüklenmemişken) için deterministik
/// 384-d semantik tohum gömücü.
///
/// `scripts/generate_seed_bundle.py` içindeki `deterministic_embed_384`
/// algoritmasıyla birebir uyumludur.
class FallbackSeedEmbedder {
  FallbackSeedEmbedder._();

  static const int dim = 384;

  static const List<List<double>> _topicCenters = [
    [-48.0, 12.0, 32.0],
    [18.0, 56.0, -28.0],
    [52.0, -30.0, 22.0],
    [-24.0, 42.0, -45.0],
    [60.0, 8.0, -24.0],
    [-12.0, -18.0, 56.0],
    [42.0, -48.0, -34.0],
    [-56.0, -26.0, -18.0],
    [-30.0, 26.0, 46.0],
    [6.0, -40.0, 38.0],
    [-6.0, 14.0, -60.0],
    [28.0, 34.0, 48.0],
  ];

  static const Map<int, List<String>> _keywordHints = {
    0: ['su', 'deniz', 'okyanus', 'dalga', 'göl', 'nehir', 'yüz', 'water', 'ocean', 'wave', 'sea'],
    1: ['uç', 'gök', 'bulut', 'kanat', 'süzül', 'fly', 'flying', 'sky', 'cloud'],
    2: ['düş', 'uçurum', 'çatı', 'asansör', 'yüksek', 'köprü', 'fall', 'cliff', 'roof'],
    3: ['sınav', 'okul', 'sınıf', 'öğretmen', 'üniversite', 'ders', 'kalem', 'exam', 'school'],
    4: ['kovala', 'kaç', 'koş', 'gölge', 'saklan', 'chase', 'escape', 'run'],
    5: ['ev', 'oda', 'kapı', 'merdiven', 'bodrum', 'anahtar', 'house', 'room', 'door'],
    6: ['savaş', 'asker', 'siren', 'siper', 'ateş', 'çatış', 'silah', 'war', 'soldier', 'battle'],
    7: ['kayıp', 'özlem', 'anne', 'dede', 'baba', 'veda', 'mektup', 'ölüm', 'mother', 'loss'],
    8: ['köpek', 'kedi', 'at', 'orman', 'ağaç', 'kuş', 'yılan', 'hayvan', 'dog', 'cat', 'forest'],
    9: ['tren', 'araba', 'yol', 'istasyon', 'bilet', 'otobüs', 'direksiyon', 'train', 'car', 'road'],
    10: ['ses', 'yankı', 'koridor', 'karanlık', 'dokun', 'ayak', 'echo', 'sound', 'dark'],
    11: ['piyano', 'müzik', 'sahne', 'yıldız', 'ay', 'ışık', 'konser', 'piano', 'music', 'star'],
  };

  static int _inferTopicId(String lower) {
    var bestTopic = 0;
    var bestScore = -1;
    for (final entry in _keywordHints.entries) {
      var score = 0;
      for (final kw in entry.value) {
        if (lower.contains(kw)) score += 1;
      }
      if (score > bestScore) {
        bestScore = score;
        bestTopic = entry.key;
      }
    }
    if (bestScore <= 0) {
      final digest = sha256.convert(utf8.encode(lower)).bytes;
      bestTopic = digest[0] % _topicCenters.length;
    }
    return bestTopic;
  }

  static DreamInferenceOutput infer({
    required String text,
    required List<TopicArchetype> topics,
  }) {
    final lower = text.trim().toLowerCase();
    final topicId = _inferTopicId(lower);
    final vec = Float32List(dim);

    for (var d = 0; d < dim; d++) {
      final angle = (topicId + 1) * 0.731 + d * 0.197;
      vec[d] += 0.55 * math.sin(angle);
    }

    final words = lower
        .split(RegExp(r'\s+'))
        .map((w) => w.replaceAll(RegExp(r'''[.,!?;:'"()-]'''), ''))
        .where((w) => w.isNotEmpty);

    for (final w in words) {
      final bytes = sha256.convert(utf8.encode(w)).bytes;
      final h = bytes[0] | (bytes[1] << 8) | (bytes[2] << 16) | (bytes[3] << 24);
      final idx1 = (h & 0x7FFFFFFF) % dim;
      final idx2 = ((h >> 11) & 0x7FFFFFFF) % dim;
      final sign = ((h >> 22) & 1) == 0 ? 1.0 : -1.0;
      vec[idx1] += 0.45 * sign;
      vec[idx2] += 0.25 * (-sign);
    }

    var normSq = 0.0;
    for (var d = 0; d < dim; d++) {
      normSq += vec[d] * vec[d];
    }
    final norm = math.sqrt(normSq);
    if (norm > 1e-12) {
      for (var d = 0; d < dim; d++) {
        vec[d] = vec[d] / norm;
      }
    }

    final center = _topicCenters[topicId % _topicCenters.length];
    final hash = sha256.convert(utf8.encode('$lower:$topicId')).bytes;
    final jx = ((hash[0] / 255.0) - 0.5) * 14.0;
    final jy = ((hash[1] / 255.0) - 0.5) * 14.0;
    final jz = ((hash[2] / 255.0) - 0.5) * 14.0;

    final emotions = <String, double>{
      'korku_kaygi':
          (lower.contains('kork') || lower.contains('düş') || lower.contains('kovala') || lower.contains('savaş') || lower.contains('sınav'))
              ? 0.82
              : 0.26,
      'hayret_merak':
          (lower.contains('yıldız') || lower.contains('uç') || lower.contains('gizli') || lower.contains('ay') || lower.contains('gök'))
              ? 0.84
              : 0.48,
      'huzun_ozlem':
          (lower.contains('kayıp') || lower.contains('dede') || lower.contains('anne') || lower.contains('veda') || lower.contains('özle'))
              ? 0.85
              : 0.28,
      'ofke_catisma':
          (lower.contains('savaş') || lower.contains('kavga') || lower.contains('çatış') || lower.contains('bağır'))
              ? 0.74
              : 0.16,
      'huzur_nese':
          (lower.contains('uç') || lower.contains('huzur') || lower.contains('müzik') || lower.contains('gül') || lower.contains('piyano'))
              ? 0.80
              : 0.34,
    };

    final safeTopicId = topics.isEmpty ? 0 : (topicId % topics.length);
    return DreamInferenceOutput(
      embedding: vec,
      x: (center[0] + jx).clamp(-98.0, 98.0),
      y: (center[1] + jy).clamp(-98.0, 98.0),
      z: (center[2] + jz).clamp(-98.0, 98.0),
      emotions: emotions,
      predictedTopicId: safeTopicId,
      usedOnnx: false,
    );
  }
}
