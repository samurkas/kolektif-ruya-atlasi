import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../core/bundle_manager/bundle_manager.dart';
import '../core/constants/cohort_flags.dart';
import '../core/utils/dream_engagement.dart';
import '../data/archive_db.dart';
import '../data/journal_db.dart';
import '../data/models/dream_models.dart';
import '../ml/onnx_dream_engine.dart';
import '../ml/similarity_calibrator.dart';
import '../ml/tokenizer_dart.dart';
import '../ml/vector_search_isolate.dart';

class AtlasRuntimeState {
  const AtlasRuntimeState({
    this.isInitializing = true,
    this.isBusy = false,
    this.hasSeenOnboarding = false,
    this.initProgress = 0.0,
    this.statusMessage,
    this.errorMessage,
    this.bundleStatus,
    this.topics = const [],
    this.filter = const GalaxyFilterState(),
    this.selectedDream,
    this.lastAnalysis,
    this.journalEntries = const [],
  });

  final bool isInitializing;
  final bool isBusy;
  final bool hasSeenOnboarding;
  final double initProgress;
  final String? statusMessage;
  final String? errorMessage;
  final BundleStatus? bundleStatus;
  final List<TopicArchetype> topics;
  final GalaxyFilterState filter;
  final DreamRecord? selectedDream;
  final DreamAnalysisResponse? lastAnalysis;
  final List<JournalEntry> journalEntries;

  TopicArchetype? topicForId(int id) {
    for (final t in topics) {
      if (t.topicId == id) return t;
    }
    return null;
  }

  AtlasRuntimeState copyWith({
    bool? isInitializing,
    bool? isBusy,
    bool? hasSeenOnboarding,
    double? initProgress,
    String? statusMessage,
    String? errorMessage,
    bool clearError = false,
    bool clearStatus = false,
    BundleStatus? bundleStatus,
    List<TopicArchetype>? topics,
    GalaxyFilterState? filter,
    DreamRecord? selectedDream,
    bool clearSelectedDream = false,
    DreamAnalysisResponse? lastAnalysis,
    bool clearLastAnalysis = false,
    List<JournalEntry>? journalEntries,
  }) {
    return AtlasRuntimeState(
      isInitializing: isInitializing ?? this.isInitializing,
      isBusy: isBusy ?? this.isBusy,
      hasSeenOnboarding: hasSeenOnboarding ?? this.hasSeenOnboarding,
      initProgress: initProgress ?? this.initProgress,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      bundleStatus: bundleStatus ?? this.bundleStatus,
      topics: topics ?? this.topics,
      filter: filter ?? this.filter,
      selectedDream:
          clearSelectedDream ? null : (selectedDream ?? this.selectedDream),
      lastAnalysis:
          clearLastAnalysis ? null : (lastAnalysis ?? this.lastAnalysis),
      journalEntries: journalEntries ?? this.journalEntries,
    );
  }
}

class AtlasController extends Notifier<AtlasRuntimeState> {
  ArchiveDatabase? _archiveDb;
  JournalDatabase? _journalDb;
  OnnxDreamEngine? _dreamEngine;
  VectorSearchEngine? _searchEngine;
  SimilarityCalibrator? _calibrator;
  Uint8List? _drmgBytes;

  Uint8List? get drmgBytes => _drmgBytes;

  @override
  AtlasRuntimeState build() {
    ref.onDispose(() {
      _archiveDb?.close();
      _journalDb?.close();
      _dreamEngine?.dispose();
      _searchEngine?.dispose();
    });
    Future.microtask(initialize);
    return const AtlasRuntimeState();
  }

  Future<void> initialize() async {
    state = state.copyWith(
      isInitializing: true,
      initProgress: 0.0,
      clearError: true,
      statusMessage: 'Kozmos hazırlanıyor...',
    );
    try {
      final status = await BundleManager.ensureInitialized(
        onProgress: (prog, label) {
          state = state.copyWith(
            initProgress: prog,
            statusMessage: label,
          );
        },
      );
      await _loadActiveBundle(status);
    } catch (e) {
      state = state.copyWith(
        isInitializing: false,
        errorMessage: 'Kozmos yüklenirken hata oluştu: $e',
      );
    }
  }

  Future<void> _loadActiveBundle(BundleStatus status) async {
    await _archiveDb?.close();
    await _dreamEngine?.dispose();
    await _searchEngine?.dispose();

    final dir = status.bundleDir;
    final tokJson =
        await File(p.join(dir, 'mobile_tokenizer.json')).readAsString();
    final tokenizer = DartUnigramTokenizer.fromJsonString(tokJson);

    final tpJson = jsonDecode(
      await File(p.join(dir, 'topics_and_personas.json')).readAsString(),
    ) as Map<String, dynamic>;
    final topics = (tpJson['topics'] as List<dynamic>? ?? const [])
        .map((e) => TopicArchetype.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);

    final calibJson =
        await File(p.join(dir, 'similarity_calibration.json')).readAsString();
    _calibrator = SimilarityCalibrator.fromJsonString(calibJson);

    final drmvBytes =
        await File(p.join(dir, 'dream_vectors_fp16.bin')).readAsBytes();
    final drmgBytes =
        await File(p.join(dir, 'galaxy_points.bin')).readAsBytes();
    _drmgBytes = drmgBytes;
    _searchEngine = await VectorSearchEngine.createAsync(
      drmvBytes: drmvBytes,
      drmgBytes: drmgBytes,
    );

    final encFile = File(p.join(dir, 'dream_encoder_int8.onnx'));
    final projFile = File(p.join(dir, 'umap_3d_projector.onnx'));
    final headFile = File(p.join(dir, 'dream_heads.onnx'));

    _dreamEngine = await OnnxDreamEngine.create(
      tokenizer: tokenizer,
      topics: topics,
      encoderPath: await encFile.exists() ? encFile.path : null,
      projectorPath: await projFile.exists() ? projFile.path : null,
      headsPath: await headFile.exists() ? headFile.path : null,
    );

    _archiveDb =
        await ArchiveDatabase.open(p.join(dir, 'dreams_archive.sqlite'));
    _journalDb ??=
        await JournalDatabase.open(await BundleManager.getJournalDbPath());
    final journalEntries = await _journalDb!.getAllEntries();
    final onboardingFlag = File(p.join(dir, 'onboarding_done.flag'));
    final seenOnboarding = await onboardingFlag.exists();

    state = state.copyWith(
      isInitializing: false,
      isBusy: false,
      hasSeenOnboarding: seenOnboarding,
      clearStatus: true,
      clearError: true,
      bundleStatus: status,
      topics: topics,
      journalEntries: journalEntries,
    );
  }

  Future<void> markOnboardingComplete() async {
    final activeDir = state.bundleStatus?.bundleDir;
    if (activeDir != null) {
      final flag = File(p.join(activeDir, 'onboarding_done.flag'));
      await flag.writeAsString(DateTime.now().toIso8601String(), flush: true);
    }
    state = state.copyWith(hasSeenOnboarding: true);
  }

  void updateFilter(GalaxyFilterState nextFilter) {
    state = state.copyWith(filter: nextFilter);
  }

  Future<DreamRecord?> selectDreamById(int dreamId) async {
    final db = _archiveDb;
    if (db == null) return null;
    final rec = await db.getDreamById(dreamId);
    if (rec != null) {
      state = state.copyWith(selectedDream: rec);
    }
    return rec;
  }

  int? get dailyDreamId {
    final count = _searchEngine?.count ?? state.bundleStatus?.dreamCount ?? 0;
    if (count <= 0) return null;
    return pickDailyDreamId(dreamCount: count);
  }

  Future<DreamRecord?> pickDailyDream({DateTime? now}) async {
    final search = _searchEngine;
    final db = _archiveDb;
    if (search == null || db == null || search.count <= 0) return null;
    final dreamId = pickDailyDreamId(dreamCount: search.count, now: now);
    return selectDreamById(dreamId);
  }

  Future<DreamRecord?> pickRandomDream() async {
    final search = _searchEngine;
    final db = _archiveDb;
    if (search == null || db == null) return null;
    final dreamId = search.pickRandomMatchingDreamId(
      minYear: state.filter.minYear,
      maxYear: state.filter.maxYear,
      cohortMask: state.filter.cohortMask,
      selectedTopicId: state.filter.selectedTopicId,
    );
    if (dreamId == null) return null;
    return selectDreamById(dreamId);
  }

  void clearSelectedDream() {
    state = state.copyWith(clearSelectedDream: true);
  }

  Future<DreamAnalysisResponse?> analyzeDream(
    String text, {
    bool useActiveFilter = true,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    final engine = _dreamEngine;
    final search = _searchEngine;
    final db = _archiveDb;
    final cal = _calibrator;
    if (engine == null || search == null || db == null || cal == null) {
      return null;
    }

    state = state.copyWith(
      isBusy: true,
      clearError: true,
      statusMessage: 'Rüyanız 3B semantik uzayda aranıyor...',
    );

    try {
      final totalSw = Stopwatch()..start();
      final inference = await engine.infer(trimmed);

      final searchSw = Stopwatch()..start();
      final hits = await search.searchAsync(
        queryEmbedding: inference.embedding,
        topK: 5,
        minYear: useActiveFilter ? state.filter.minYear : 1900,
        maxYear: useActiveFilter ? state.filter.maxYear : 2030,
        cohortMask:
            useActiveFilter ? state.filter.cohortMask : CohortFlags.allMask,
        selectedTopicId: useActiveFilter ? state.filter.selectedTopicId : null,
      );
      searchSw.stop();

      final dreamIds = hits.map((h) => h.dreamId).toList();
      final records = await db.getDreamsByIds(dreamIds);
      final recMap = {for (final r in records) r.id: r};

      final matches = <TwinMatchResult>[];
      for (final h in hits) {
        final rec = recMap[h.dreamId];
        if (rec == null) continue;
        matches.add(
          TwinMatchResult(
            dream: rec,
            rawCosine: h.rawCosine,
            matchPercent: cal.calibrate(h.rawCosine),
          ),
        );
      }

      totalSw.stop();
      final response = DreamAnalysisResponse(
        inputText: trimmed,
        inference: inference,
        matches: matches,
        latencyMs: totalSw.elapsedMilliseconds,
        searchMs: searchSw.elapsedMilliseconds,
      );

      state = state.copyWith(
        isBusy: false,
        clearStatus: true,
        lastAnalysis: response,
        selectedDream: response.bestMatch?.dream,
      );
      return response;
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        clearStatus: true,
        errorMessage: 'Analiz hatası: $e',
      );
      return null;
    }
  }

  Future<void> saveAnalysisToJournal({
    required DreamAnalysisResponse analysis,
    String? title,
  }) async {
    final jdb = _journalDb;
    final best = analysis.bestMatch;
    if (jdb == null || best == null) return;

    final safeTitle = (title != null && title.trim().isNotEmpty)
        ? title.trim()
        : (analysis.inputText.length > 34
            ? '${analysis.inputText.substring(0, 34)}...'
            : analysis.inputText);

    final entry = JournalEntry(
      createdAt: DateTime.now(),
      title: safeTitle,
      dreamText: analysis.inputText,
      embedding: analysis.inference.embedding,
      x: analysis.inference.x,
      y: analysis.inference.y,
      z: analysis.inference.z,
      topicId: analysis.inference.predictedTopicId,
      emotions: analysis.inference.emotions,
      bestTwinDreamId: best.dream.id,
      matchPercent: best.matchPercent,
      activeFilterNote: CohortFlags.describeFlags(state.filter.cohortMask),
    );

    await jdb.insertEntry(entry);
    final updated = await jdb.getAllEntries();
    state = state.copyWith(journalEntries: updated);
  }

  Future<void> deleteJournalEntry(int id) async {
    final jdb = _journalDb;
    if (jdb == null) return;
    await jdb.deleteEntry(id);
    final updated = await jdb.getAllEntries();
    state = state.copyWith(journalEntries: updated);
  }

  Future<void> clearAllLocalData() async {
    final jdb = _journalDb;
    if (jdb != null) {
      await jdb.clearAll();
    }
    state = state.copyWith(
      journalEntries: const [],
      clearLastAnalysis: true,
      clearSelectedDream: true,
    );
  }

  Future<void> importBundleTarGz(String filePath) async {
    state = state.copyWith(
      isBusy: true,
      clearError: true,
      statusMessage: 'Colab paketi hazırlanıyor...',
    );
    try {
      final newStatus = await BundleManager.importFromLocalTarGz(
        filePath,
        onProgress: (msg) {
          state = state.copyWith(statusMessage: msg);
        },
      );
      await _loadActiveBundle(newStatus);
      await markOnboardingComplete();
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        clearStatus: true,
        errorMessage: 'Paket yüklenemedi: $e',
      );
    }
  }

  Future<void> downloadBundleUrl(String url) async {
    state = state.copyWith(
      isBusy: true,
      clearError: true,
      statusMessage: 'Bağlantı kuruluyor...',
    );
    try {
      final newStatus = await BundleManager.downloadBundleFromUrl(
        url,
        onProgress: (msg) {
          state = state.copyWith(statusMessage: msg);
        },
      );
      await _loadActiveBundle(newStatus);
      await markOnboardingComplete();
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        clearStatus: true,
        errorMessage: 'Paket indirilemedi: $e',
      );
    }
  }
}

final atlasControllerProvider =
    NotifierProvider<AtlasController, AtlasRuntimeState>(AtlasController.new);
