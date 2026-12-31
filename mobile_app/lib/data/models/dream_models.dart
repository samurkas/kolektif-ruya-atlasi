import 'dart:convert';
import 'dart:typed_data';

import '../../core/constants/cohort_flags.dart';

class TopicArchetype {
  const TopicArchetype({
    required this.topicId,
    required this.titleTr,
    required this.titleEn,
    required this.keywordsTr,
    required this.keywordsEn,
    required this.colorHex,
    required this.count,
  });

  final int topicId;
  final String titleTr;
  final String titleEn;
  final List<String> keywordsTr;
  final List<String> keywordsEn;
  final String colorHex;
  final int count;

  factory TopicArchetype.fromJson(Map<String, dynamic> json) {
    return TopicArchetype(
      topicId: (json['topic_id'] as num).toInt(),
      titleTr: json['title_tr'] as String? ?? 'Rüya Kümesi',
      titleEn: json['title_en'] as String? ?? 'Dream Cluster',
      keywordsTr: (json['keywords_tr'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      keywordsEn: (json['keywords_en'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      colorHex: json['color_hex'] as String? ?? '#f5c451',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'topic_id': topicId,
        'title_tr': titleTr,
        'title_en': titleEn,
        'keywords_tr': keywordsTr,
        'keywords_en': keywordsEn,
        'color_hex': colorHex,
        'count': count,
      };
}

class DreamRecord {
  const DreamRecord({
    required this.id,
    required this.seriesId,
    required this.year,
    required this.yearDisplay,
    required this.cohortFlags,
    required this.topicId,
    required this.x,
    required this.y,
    required this.z,
    required this.personaSentenceTr,
    required this.historicalBioTr,
    required this.textTr,
    required this.textEn,
    required this.emotions,
    required this.symbols,
    required this.characters,
  });

  final int id;
  final String seriesId;
  final int year;
  final String yearDisplay;
  final int cohortFlags;
  final int topicId;
  final double x;
  final double y;
  final double z;
  final String personaSentenceTr;
  final String historicalBioTr;
  final String textTr;
  final String textEn;
  final Map<String, double> emotions;
  final List<String> symbols;
  final List<String> characters;

  factory DreamRecord.fromMap(Map<String, Object?> row) {
    final emoRaw = jsonDecode(row['emotions_json'] as String? ?? '{}');
    final emo = <String, double>{};
    if (emoRaw is Map) {
      for (final entry in emoRaw.entries) {
        emo[entry.key.toString()] = (entry.value as num).toDouble();
      }
    }
    final symRaw = jsonDecode(row['symbols_json'] as String? ?? '[]');
    final charRaw = jsonDecode(row['characters_json'] as String? ?? '[]');

    return DreamRecord(
      id: (row['id'] as num).toInt(),
      seriesId: row['series_id'] as String? ?? 'unknown',
      year: (row['year'] as num).toInt(),
      yearDisplay: row['year_display'] as String? ?? '',
      cohortFlags: (row['cohort_flags'] as num).toInt(),
      topicId: (row['topic_id'] as num).toInt(),
      x: (row['x'] as num).toDouble(),
      y: (row['y'] as num).toDouble(),
      z: (row['z'] as num).toDouble(),
      personaSentenceTr: row['persona_sentence_tr'] as String? ?? '',
      historicalBioTr: row['historical_bio_tr'] as String? ?? '',
      textTr: row['text_tr'] as String? ?? '',
      textEn: row['text_en'] as String? ?? '',
      emotions: emo,
      symbols: (symRaw is List) ? symRaw.map((e) => e.toString()).toList() : [],
      characters:
          (charRaw is List) ? charRaw.map((e) => e.toString()).toList() : [],
    );
  }
}

class VectorHit {
  const VectorHit({
    required this.dreamId,
    required this.rawCosine,
  });

  final int dreamId;
  final double rawCosine;
}

class TwinMatchResult {
  const TwinMatchResult({
    required this.dream,
    required this.rawCosine,
    required this.matchPercent,
  });

  final DreamRecord dream;
  final double rawCosine;
  final double matchPercent;
}

class DreamInferenceOutput {
  const DreamInferenceOutput({
    required this.embedding,
    required this.x,
    required this.y,
    required this.z,
    required this.emotions,
    required this.predictedTopicId,
    required this.usedOnnx,
  });

  final Float32List embedding;
  final double x;
  final double y;
  final double z;
  final Map<String, double> emotions;
  final int predictedTopicId;
  final bool usedOnnx;
}

class DreamAnalysisResponse {
  const DreamAnalysisResponse({
    required this.inputText,
    required this.inference,
    required this.matches,
    required this.latencyMs,
    required this.searchMs,
  });

  final String inputText;
  final DreamInferenceOutput inference;
  final List<TwinMatchResult> matches;
  final int latencyMs;
  final int searchMs;

  TwinMatchResult? get bestMatch => matches.isNotEmpty ? matches.first : null;
}

class JournalEntry {
  const JournalEntry({
    this.id,
    required this.createdAt,
    required this.title,
    required this.dreamText,
    required this.embedding,
    required this.x,
    required this.y,
    required this.z,
    required this.topicId,
    required this.emotions,
    required this.bestTwinDreamId,
    required this.matchPercent,
    this.activeFilterNote,
  });

  final int? id;
  final DateTime createdAt;
  final String title;
  final String dreamText;
  final Float32List embedding;
  final double x;
  final double y;
  final double z;
  final int topicId;
  final Map<String, double> emotions;
  final int bestTwinDreamId;
  final double matchPercent;
  final String? activeFilterNote;

  Map<String, Object?> toDbMap() {
    final byteData = embedding.buffer.asUint8List(
      embedding.offsetInBytes,
      embedding.lengthInBytes,
    );
    return {
      if (id != null) 'id': id,
      'created_at': createdAt.toIso8601String(),
      'title': title,
      'dream_text': dreamText,
      'embedding_blob': byteData,
      'x': x,
      'y': y,
      'z': z,
      'topic_id': topicId,
      'emotions_json': jsonEncode(emotions),
      'best_twin_dream_id': bestTwinDreamId,
      'match_percent': matchPercent,
      'active_filter_note': activeFilterNote ?? '',
    };
  }

  factory JournalEntry.fromDbMap(Map<String, Object?> row) {
    final rawBlob = row['embedding_blob'] as Uint8List;
    final copied = Uint8List.fromList(rawBlob);
    final emb = copied.buffer.asFloat32List();
    final emoRaw = jsonDecode(row['emotions_json'] as String? ?? '{}');
    final emo = <String, double>{};
    if (emoRaw is Map) {
      for (final entry in emoRaw.entries) {
        emo[entry.key.toString()] = (entry.value as num).toDouble();
      }
    }
    return JournalEntry(
      id: (row['id'] as num?)?.toInt(),
      createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ??
          DateTime.now(),
      title: row['title'] as String? ?? '',
      dreamText: row['dream_text'] as String? ?? '',
      embedding: emb,
      x: (row['x'] as num).toDouble(),
      y: (row['y'] as num).toDouble(),
      z: (row['z'] as num).toDouble(),
      topicId: (row['topic_id'] as num).toInt(),
      emotions: emo,
      bestTwinDreamId: (row['best_twin_dream_id'] as num).toInt(),
      matchPercent: (row['match_percent'] as num).toDouble(),
      activeFilterNote: row['active_filter_note'] as String?,
    );
  }

  Map<String, dynamic> toGalaxyJson() => {
        'id': id ?? 0,
        'title': title,
        'x': x,
        'y': y,
        'z': z,
        'bestTwinId': bestTwinDreamId,
        'matchPercent': matchPercent,
        'createdAt': createdAt.toIso8601String(),
      };
}

class GalaxyFilterState {
  const GalaxyFilterState({
    this.minYear = 1900,
    this.maxYear = 2020,
    this.cohortMask = CohortFlags.allMask,
    this.colorByEra = false,
    this.personalConstellationOnly = false,
    this.selectedTopicId,
  });

  final int minYear;
  final int maxYear;
  final int cohortMask;
  final bool colorByEra;
  final bool personalConstellationOnly;
  final int? selectedTopicId;

  GalaxyFilterState copyWith({
    int? minYear,
    int? maxYear,
    int? cohortMask,
    bool? colorByEra,
    bool? personalConstellationOnly,
    int? selectedTopicId,
    bool clearTopic = false,
  }) {
    return GalaxyFilterState(
      minYear: minYear ?? this.minYear,
      maxYear: maxYear ?? this.maxYear,
      cohortMask: cohortMask ?? this.cohortMask,
      colorByEra: colorByEra ?? this.colorByEra,
      personalConstellationOnly:
          personalConstellationOnly ?? this.personalConstellationOnly,
      selectedTopicId:
          clearTopic ? null : (selectedTopicId ?? this.selectedTopicId),
    );
  }

  Map<String, dynamic> toShaderJson() => {
        'minYear': minYear,
        'maxYear': maxYear,
        'cohortMask': cohortMask,
        'colorByEra': colorByEra ? 1.0 : 0.0,
        'personalOnly': personalConstellationOnly ? 1.0 : 0.0,
        'selectedTopicId': selectedTopicId ?? -1,
      };

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is GalaxyFilterState &&
            other.minYear == minYear &&
            other.maxYear == maxYear &&
            other.cohortMask == cohortMask &&
            other.colorByEra == colorByEra &&
            other.personalConstellationOnly == personalConstellationOnly &&
            other.selectedTopicId == selectedTopicId);
  }

  @override
  int get hashCode => Object.hash(
        minYear,
        maxYear,
        cohortMask,
        colorByEra,
        personalConstellationOnly,
        selectedTopicId,
      );
}

class BundleStatus {
  const BundleStatus({
    required this.bundleDir,
    required this.dreamCount,
    required this.isDemoSeed,
    required this.hasOnnxModels,
    required this.version,
  });

  final String bundleDir;
  final int dreamCount;
  final bool isDemoSeed;
  final bool hasOnnxModels;
  final String version;
}
