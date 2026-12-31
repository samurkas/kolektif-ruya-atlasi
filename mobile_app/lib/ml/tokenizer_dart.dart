import 'dart:convert';
import 'dart:math' as math;

/// Python `encode_unigram_viterbi` ile birebir eşleşen saf Dart Unigram Tokenizer.
///
/// Sıfır C++ / NDK bağımlılığı sayesinde Google Play Android 15+ 16KB sayfa
/// hizalama gereksinimi ve iOS derleme uyumluluğu garanti altındadır.
class TokenizerOutput {
  const TokenizerOutput({
    required this.inputIds,
    required this.attentionMask,
  });

  final List<int> inputIds;
  final List<int> attentionMask;
}

class DartUnigramTokenizer {
  DartUnigramTokenizer({
    required this._pieceToId,
    required this._pieceScores,
    required this._maxPieceLen,
    required this.unkId,
    required this.bosId,
    required this.eosId,
    required this.padId,
    required this.maxLength,
    required double minScore,
  }) : _unkScore = minScore - 10.0;

  final Map<String, int> _pieceToId;
  final Map<String, double> _pieceScores;
  final int _maxPieceLen;
  final int unkId;
  final int bosId;
  final int eosId;
  final int padId;
  final int maxLength;
  final double _unkScore;

  static const Set<String> _specialTokens = {'<s>', '<pad>', '</s>', '<unk>'};
  static final RegExp _wsRegex = RegExp(r'\s+');

  factory DartUnigramTokenizer.fromJsonString(String jsonStr) {
    final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
    return DartUnigramTokenizer.fromJson(decoded);
  }

  factory DartUnigramTokenizer.fromJson(Map<String, dynamic> data) {
    final piecesRaw = data['pieces'] as List<dynamic>;
    final pieceToId = <String, int>{};
    final pieceScores = <String, double>{};
    var maxPieceLen = 1;
    var minScore = double.infinity;

    for (var idx = 0; idx < piecesRaw.length; idx++) {
      final pair = piecesRaw[idx] as List<dynamic>;
      final tok = pair[0] as String;
      final score = (pair[1] as num).toDouble();
      pieceToId[tok] = idx;
      pieceScores[tok] = score;
      final runeLen = tok.runes.length;
      if (runeLen > maxPieceLen) {
        maxPieceLen = runeLen;
      }
      if (score < minScore) {
        minScore = score;
      }
    }

    if (!minScore.isFinite) {
      minScore = -15.0;
    }

    return DartUnigramTokenizer(
      pieceToId: pieceToId,
      pieceScores: pieceScores,
      maxPieceLen: maxPieceLen,
      unkId: (data['unk_id'] as num?)?.toInt() ?? 3,
      bosId: (data['bos_id'] as num?)?.toInt() ?? 0,
      eosId: (data['eos_id'] as num?)?.toInt() ?? 2,
      padId: (data['pad_id'] as num?)?.toInt() ?? 1,
      maxLength: (data['max_length'] as num?)?.toInt() ?? 256,
      minScore: minScore,
    );
  }

  /// Python `normalize_xlmr_text` ile uyumlu boşluk normalizasyonu.
  static String normalizeText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.replaceAll(_wsRegex, ' ');
  }

  TokenizerOutput encode(String text, {int? overrideMaxLength}) {
    final limitLen = overrideMaxLength ?? maxLength;
    final normalized = normalizeText(text);
    if (normalized.isEmpty) {
      return TokenizerOutput(
        inputIds: [bosId, eosId],
        attentionMask: [1, 1],
      );
    }

    // Unicode kod noktaları (runes) üzerinden Python str indekslemesiyle %100 aynı çalışır.
    final spText = '\u2581${normalized.replaceAll(' ', '\u2581')}';
    final runes = spText.runes.toList(growable: false);
    final n = runes.length;

    const double negInf = -1e18;
    final bestScore = List<double>.filled(n + 1, negInf);
    final bestPrev = List<int>.filled(n + 1, -1);
    final bestTokId = List<int>.filled(n + 1, unkId);
    bestScore[0] = 0.0;

    for (var i = 0; i < n; i++) {
      if (bestScore[i] <= negInf / 2) continue;
      final limit = math.min(n, i + _maxPieceLen);
      var matchedSingle = false;
      final sb = StringBuffer();

      for (var j = i + 1; j <= limit; j++) {
        sb.writeCharCode(runes[j - 1]);
        final sub = sb.toString();
        if (_specialTokens.contains(sub)) continue;
        final tid = _pieceToId[sub];
        if (tid != null) {
          final cand = bestScore[i] + _pieceScores[sub]!;
          if (cand > bestScore[j]) {
            bestScore[j] = cand;
            bestPrev[j] = i;
            bestTokId[j] = tid;
          }
          if (j == i + 1) {
            matchedSingle = true;
          }
        }
      }

      if (!matchedSingle) {
        final cand = bestScore[i] + _unkScore;
        if (cand > bestScore[i + 1]) {
          bestScore[i + 1] = cand;
          bestPrev[i + 1] = i;
          bestTokId[i + 1] = unkId;
        }
      }
    }

    final revIds = <int>[];
    var pos = n;
    while (pos > 0) {
      revIds.add(bestTokId[pos]);
      pos = bestPrev[pos];
    }
    final contentIds = revIds.reversed.toList(growable: false);

    final maxContent = math.max(1, limitLen - 2);
    final ids = <int>[
      bosId,
      ...contentIds.take(maxContent),
      eosId,
    ];
    final mask = List<int>.filled(ids.length, 1);
    return TokenizerOutput(inputIds: ids, attentionMask: mask);
  }
}
