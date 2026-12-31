import 'dart:convert';

/// Ham kosinüs benzerliklerini kullanıcı dostu `% örtüşme` değerine çeviren
/// monotonik parçalı doğrusal kalibratör (`similarity_calibration.json`).
class SimilarityCalibrator {
  SimilarityCalibrator({
    required this.knotsCosine,
    required this.knotsPercent,
  }) : assert(
          knotsCosine.length == knotsPercent.length && knotsCosine.length >= 2,
        );

  final List<double> knotsCosine;
  final List<double> knotsPercent;

  factory SimilarityCalibrator.fromJsonString(String jsonStr) {
    final map = jsonDecode(jsonStr) as Map<String, dynamic>;
    return SimilarityCalibrator.fromJson(map);
  }

  factory SimilarityCalibrator.fromJson(Map<String, dynamic> map) {
    final cos = (map['knots_cosine'] as List<dynamic>)
        .map((e) => (e as num).toDouble())
        .toList(growable: false);
    final pct = (map['knots_percent'] as List<dynamic>)
        .map((e) => (e as num).toDouble())
        .toList(growable: false);
    return SimilarityCalibrator(knotsCosine: cos, knotsPercent: pct);
  }

  double calibrate(double rawCosine) {
    if (rawCosine <= knotsCosine.first) return knotsPercent.first;
    if (rawCosine >= knotsCosine.last) return knotsPercent.last;

    for (var i = 0; i < knotsCosine.length - 1; i++) {
      final x0 = knotsCosine[i];
      final x1 = knotsCosine[i + 1];
      if (rawCosine >= x0 && rawCosine <= x1) {
        final span = x1 - x0;
        final t = span > 1e-9 ? (rawCosine - x0) / span : 0.0;
        return knotsPercent[i] + t * (knotsPercent[i + 1] - knotsPercent[i]);
      }
    }
    return knotsPercent.last;
  }
}
