import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import '../data/models/dream_models.dart';

/// IEEE-754 Float16 (`<e`) değerlerini tek bir lookup tablosuyla `O(1)` sürede
/// Float32'ye dönüştürür.
Float32List _buildFp16LookupTable() {
  final table = Float32List(65536);
  for (var bits = 0; bits < 65536; bits++) {
    final sign = (bits >> 15) & 0x1;
    final exp = (bits >> 10) & 0x1F;
    final mant = bits & 0x3FF;
    double value;
    if (exp == 0) {
      if (mant == 0) {
        value = sign == 1 ? -0.0 : 0.0;
      } else {
        value = (sign == 1 ? -1.0 : 1.0) * math.pow(2, -14) * (mant / 1024.0);
      }
    } else if (exp == 31) {
      value = mant == 0
          ? (sign == 1 ? double.negativeInfinity : double.infinity)
          : double.nan;
    } else {
      value = (sign == 1 ? -1.0 : 1.0) *
          math.pow(2, exp - 15) *
          (1.0 + mant / 1024.0);
    }
    table[bits] = value;
  }
  return table;
}

class GalaxyMetadataArrays {
  GalaxyMetadataArrays({
    required this.count,
    required this.stride,
    required this.years,
    required this.cohortFlags,
    required this.topicIds,
  });

  final int count;
  final int stride;
  final Uint16List years;
  final Uint16List cohortFlags;
  final Uint16List topicIds;
}

class _WorkerInitPayload {
  _WorkerInitPayload({
    required this.replyPort,
    required this.drmvTransfer,
    required this.drmgTransfer,
  });

  final SendPort replyPort;
  final TransferableTypedData drmvTransfer;
  final TransferableTypedData drmgTransfer;
}

class _WorkerSearchRequest {
  _WorkerSearchRequest({
    required this.requestId,
    required this.replyPort,
    required this.queryTransfer,
    required this.topK,
    required this.minYear,
    required this.maxYear,
    required this.cohortMask,
    required this.selectedTopicId,
  });

  final int requestId;
  final SendPort replyPort;
  final TransferableTypedData queryTransfer;
  final int topK;
  final int minYear;
  final int maxYear;
  final int cohortMask;
  final int? selectedTopicId;
}

class _WorkerSearchResponse {
  _WorkerSearchResponse({
    required this.requestId,
    required this.dreamIds,
    required this.scores,
    this.error,
  });

  final int requestId;
  final List<int> dreamIds;
  final List<double> scores;
  final String? error;
}

void _persistentVectorWorkerEntry(_WorkerInitPayload init) {
  final commandPort = ReceivePort();
  final drmvBytes = init.drmvTransfer.materialize().asUint8List();
  final drmgBytes = init.drmgTransfer.materialize().asUint8List();

  final engine = VectorSearchEngine.fromBytes(
    drmvBytes: drmvBytes,
    drmgBytes: drmgBytes,
  );
  init.replyPort.send(commandPort.sendPort);

  commandPort.listen((message) {
    if (message == null) {
      commandPort.close();
      return;
    }
    if (message is _WorkerSearchRequest) {
      try {
        final q = message.queryTransfer.materialize().asFloat32List();
        final hits = engine.searchSync(
          queryEmbedding: q,
          topK: message.topK,
          minYear: message.minYear,
          maxYear: message.maxYear,
          cohortMask: message.cohortMask,
          selectedTopicId: message.selectedTopicId,
        );
        message.replyPort.send(
          _WorkerSearchResponse(
            requestId: message.requestId,
            dreamIds: hits.map((h) => h.dreamId).toList(growable: false),
            scores: hits.map((h) => h.rawCosine).toList(growable: false),
          ),
        );
      } catch (e) {
        message.replyPort.send(
          _WorkerSearchResponse(
            requestId: message.requestId,
            dreamIds: const [],
            scores: const [],
            error: e.toString(),
          ),
        );
      }
    }
  });
}

/// `DRMV` (Float16 vektör matrisi) ve `DRMG` (20-byte hizalı yıldız metadata)
/// dosyaları üzerinde kalıcı arka plan Isolate'inde hızlı, bitmask filtreli
/// arama yapar.
class VectorSearchEngine {
  VectorSearchEngine._({
    required this.count,
    required this.dim,
    required this.meta,
    this._fp16Vectors,
    this._fp16Lut,
    this._workerIsolate,
    this._workerPort,
    this._workerResponsePort,
  }) {
    if (_workerResponsePort != null) {
      _workerSub = _workerResponsePort.listen((msg) {
        if (msg is _WorkerSearchResponse) {
          final completer = _pending.remove(msg.requestId);
          if (completer == null) return;
          if (msg.error != null) {
            completer.completeError(StateError(msg.error!));
          } else {
            final hits = <VectorHit>[
              for (var i = 0; i < msg.dreamIds.length; i++)
                VectorHit(
                  dreamId: msg.dreamIds[i],
                  rawCosine: msg.scores[i],
                ),
            ];
            completer.complete(hits);
          }
        }
      });
    }
  }

  final int count;
  final int dim;
  final GalaxyMetadataArrays meta;
  final Uint16List? _fp16Vectors;
  final Float32List? _fp16Lut;
  final Isolate? _workerIsolate;
  final SendPort? _workerPort;
  final ReceivePort? _workerResponsePort;
  StreamSubscription<dynamic>? _workerSub;
  final Map<int, Completer<List<VectorHit>>> _pending = {};
  int _nextRequestId = 1;
  bool _disposed = false;

  static (int count, int dim) _parseDrmvHeader(Uint8List drmvBytes) {
    if (drmvBytes.length < 16) {
      throw const FormatException('DRMV dosyası geçersiz (16 bayttan kısa).');
    }
    final bd = ByteData.sublistView(drmvBytes);
    final magic = String.fromCharCodes(drmvBytes.sublist(0, 4));
    final version = bd.getUint32(4, Endian.little);
    final count = bd.getUint32(8, Endian.little);
    final dim = bd.getUint32(12, Endian.little);
    if (magic != 'DRMV' || version != 1) {
      throw FormatException('Beklenmeyen DRMV başlığı: magic=$magic, v=$version');
    }
    final expectedLen = 16 + count * dim * 2;
    if (drmvBytes.length < expectedLen) {
      throw const FormatException('DRMV vektör verisi eksik / kesilmiş.');
    }
    return (count, dim);
  }

  static GalaxyMetadataArrays parseDrmg(Uint8List bytes) {
    if (bytes.length < 16) {
      throw const FormatException('DRMG dosyası geçersiz (16 bayttan kısa).');
    }
    final bd = ByteData.sublistView(bytes);
    final magic = String.fromCharCodes(bytes.sublist(0, 4));
    final version = bd.getUint32(4, Endian.little);
    final count = bd.getUint32(8, Endian.little);
    final stride = bd.getUint32(12, Endian.little);
    if (magic != 'DRMG' || version != 1 || stride != 20) {
      throw FormatException(
        'Beklenmeyen DRMG başlığı: magic=$magic, v=$version, stride=$stride',
      );
    }
    if (bytes.length < 16 + count * stride) {
      throw const FormatException('DRMG dosyası eksik / kesilmiş.');
    }

    final years = Uint16List(count);
    final flags = Uint16List(count);
    final topics = Uint16List(count);
    for (var i = 0; i < count; i++) {
      final base = 16 + i * stride;
      topics[i] = bd.getUint16(base + 12, Endian.little);
      flags[i] = bd.getUint16(base + 14, Endian.little);
      years[i] = bd.getUint16(base + 16, Endian.little);
    }
    return GalaxyMetadataArrays(
      count: count,
      stride: stride,
      years: years,
      cohortFlags: flags,
      topicIds: topics,
    );
  }

  /// Senkron bellek içi arama motoru (birim testler ve worker içi için).
  factory VectorSearchEngine.fromBytes({
    required Uint8List drmvBytes,
    required Uint8List drmgBytes,
  }) {
    final (count, dim) = _parseDrmvHeader(drmvBytes);
    final expectedLen = 16 + count * dim * 2;

    final meta = parseDrmg(drmgBytes);
    if (meta.count != count) {
      throw FormatException(
        'DRMV ($count) ve DRMG (${meta.count}) kayıt sayıları uyuşmuyor.',
      );
    }

    final vecSlice = Uint8List.sublistView(drmvBytes, 16, expectedLen);
    final aligned = Uint8List.fromList(vecSlice);
    final fp16Vectors = aligned.buffer.asUint16List();

    return VectorSearchEngine._(
      count: count,
      dim: dim,
      fp16Vectors: fp16Vectors,
      meta: meta,
      fp16Lut: _buildFp16LookupTable(),
    );
  }

  /// 29.937 × 384 Float16 matrisini tek seferde kalıcı worker `Isolate`
  /// belleğine aktarır; böylece her aramada sıfır kopyalama maliyeti oluşur.
  static Future<VectorSearchEngine> createAsync({
    required Uint8List drmvBytes,
    required Uint8List drmgBytes,
  }) async {
    final (count, dim) = _parseDrmvHeader(drmvBytes);
    final meta = parseDrmg(drmgBytes);
    if (meta.count != count) {
      throw FormatException(
        'DRMV ($count) ve DRMG (${meta.count}) kayıt sayıları uyuşmuyor.',
      );
    }

    final initPort = ReceivePort();
    final responsePort = ReceivePort();
    final isolate = await Isolate.spawn(
      _persistentVectorWorkerEntry,
      _WorkerInitPayload(
        replyPort: initPort.sendPort,
        drmvTransfer: TransferableTypedData.fromList([drmvBytes]),
        drmgTransfer: TransferableTypedData.fromList([drmgBytes]),
      ),
      debugName: 'DreamVectorSearchWorker',
    );
    final workerSendPort = await initPort.first as SendPort;
    initPort.close();

    return VectorSearchEngine._(
      count: count,
      dim: dim,
      meta: meta,
      workerIsolate: isolate,
      workerPort: workerSendPort,
      workerResponsePort: responsePort,
    );
  }

  /// Aktif yıl, kohort ve arketip filtresine uyan rastgele bir rüya ID'si seçer.
  int? pickRandomMatchingDreamId({
    required int minYear,
    required int maxYear,
    required int cohortMask,
    int? selectedTopicId,
    math.Random? random,
  }) {
    final rng = random ?? math.Random();
    var chosen = -1;
    var seen = 0;
    for (var i = 0; i < count; i++) {
      final y = meta.years[i];
      if (y < minYear || y > maxYear) continue;
      if ((meta.cohortFlags[i] & cohortMask) == 0) continue;
      if (selectedTopicId != null && meta.topicIds[i] != selectedTopicId) continue;
      seen++;
      if (rng.nextInt(seen) == 0) {
        chosen = i;
      }
    }
    return chosen >= 0 ? chosen : null;
  }

  /// Doğrudan senkron arama (testler ve worker içi için).
  List<VectorHit> searchSync({
    required Float32List queryEmbedding,
    int topK = 5,
    int minYear = 1900,
    int maxYear = 2030,
    int cohortMask = 63,
    int? selectedTopicId,
  }) {
    final vecs = _fp16Vectors;
    final lut = _fp16Lut;
    if (vecs == null || lut == null) {
      throw StateError('Bu örnek yalnızca asenkron worker aramasını destekler.');
    }
    if (queryEmbedding.length != dim) {
      throw ArgumentError('Beklenen boyut $dim, gelen ${queryEmbedding.length}');
    }
    return _dotSearchKernel(
      count: count,
      dim: dim,
      vectors: vecs,
      lut: lut,
      years: meta.years,
      flags: meta.cohortFlags,
      topics: meta.topicIds,
      query: queryEmbedding,
      topK: topK,
      minYear: minYear,
      maxYear: maxYear,
      cohortMask: cohortMask,
      selectedTopicId: selectedTopicId,
    );
  }

  /// Kalıcı arka plan `Isolate` üzerinden UI thread'ini bloke etmeden arar.
  Future<List<VectorHit>> searchAsync({
    required Float32List queryEmbedding,
    int topK = 5,
    int minYear = 1900,
    int maxYear = 2030,
    int cohortMask = 63,
    int? selectedTopicId,
  }) async {
    if (_disposed) {
      throw StateError('VectorSearchEngine kapatılmış.');
    }
    if (queryEmbedding.length != dim) {
      throw ArgumentError('Beklenen boyut $dim, gelen ${queryEmbedding.length}');
    }

    final workerPort = _workerPort;
    final responsePort = _workerResponsePort;
    if (workerPort != null && responsePort != null) {
      final reqId = _nextRequestId++;
      final completer = Completer<List<VectorHit>>();
      _pending[reqId] = completer;
      workerPort.send(
        _WorkerSearchRequest(
          requestId: reqId,
          replyPort: responsePort.sendPort,
          queryTransfer: TransferableTypedData.fromList([queryEmbedding]),
          topK: topK,
          minYear: minYear,
          maxYear: maxYear,
          cohortMask: cohortMask,
          selectedTopicId: selectedTopicId,
        ),
      );
      return completer.future;
    }

    return searchSync(
      queryEmbedding: queryEmbedding,
      topK: topK,
      minYear: minYear,
      maxYear: maxYear,
      cohortMask: cohortMask,
      selectedTopicId: selectedTopicId,
    );
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final c in _pending.values) {
      if (!c.isCompleted) {
        c.completeError(StateError('VectorSearchEngine kapatıldı.'));
      }
    }
    _pending.clear();
    _workerPort?.send(null);
    await _workerSub?.cancel();
    _workerResponsePort?.close();
    _workerIsolate?.kill(priority: Isolate.immediate);
  }

  static List<VectorHit> _dotSearchKernel({
    required int count,
    required int dim,
    required Uint16List vectors,
    required Float32List lut,
    required Uint16List years,
    required Uint16List flags,
    required Uint16List topics,
    required Float32List query,
    required int topK,
    required int minYear,
    required int maxYear,
    required int cohortMask,
    int? selectedTopicId,
  }) {
    final k = math.max(1, topK);
    final topIds = List<int>.filled(k, -1);
    final topScores = List<double>.filled(k, double.negativeInfinity);
    final dim4 = dim - (dim % 4);

    for (var i = 0; i < count; i++) {
      final y = years[i];
      if (y < minYear || y > maxYear) continue;
      if ((flags[i] & cohortMask) == 0) continue;
      if (selectedTopicId != null && topics[i] != selectedTopicId) continue;

      final rowOffset = i * dim;
      var s0 = 0.0;
      var s1 = 0.0;
      var s2 = 0.0;
      var s3 = 0.0;
      var j = 0;
      for (; j < dim4; j += 4) {
        s0 += lut[vectors[rowOffset + j]] * query[j];
        s1 += lut[vectors[rowOffset + j + 1]] * query[j + 1];
        s2 += lut[vectors[rowOffset + j + 2]] * query[j + 2];
        s3 += lut[vectors[rowOffset + j + 3]] * query[j + 3];
      }
      var dot = (s0 + s1) + (s2 + s3);
      for (; j < dim; j++) {
        dot += lut[vectors[rowOffset + j]] * query[j];
      }

      if (dot > topScores[k - 1]) {
        var pos = k - 1;
        while (pos > 0 && dot > topScores[pos - 1]) {
          topScores[pos] = topScores[pos - 1];
          topIds[pos] = topIds[pos - 1];
          pos--;
        }
        topScores[pos] = dot;
        topIds[pos] = i;
      }
    }

    final hits = <VectorHit>[];
    for (var i = 0; i < k; i++) {
      if (topIds[i] >= 0) {
        hits.add(VectorHit(dreamId: topIds[i], rawCosine: topScores[i]));
      }
    }
    return hits;
  }
}
