import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolektif_ruya_atlasi/core/bundle_manager/bundle_manager.dart';
import 'package:kolektif_ruya_atlasi/core/constants/cohort_flags.dart';
import 'package:kolektif_ruya_atlasi/core/theme/cosmic_theme.dart';
import 'package:kolektif_ruya_atlasi/core/utils/dream_engagement.dart';
import 'package:kolektif_ruya_atlasi/data/archive_db.dart';
import 'package:kolektif_ruya_atlasi/data/journal_db.dart';
import 'package:kolektif_ruya_atlasi/data/models/dream_models.dart';
import 'package:kolektif_ruya_atlasi/features/dream_input/dream_input_screen.dart';
import 'package:kolektif_ruya_atlasi/features/onboarding/onboarding_screen.dart';
import 'package:kolektif_ruya_atlasi/features/personal_journal/personal_journal_screen.dart';
import 'package:kolektif_ruya_atlasi/features/twin_result/twin_result_screen.dart';
import 'package:kolektif_ruya_atlasi/features/twin_result/widgets/dream_twin_share_card.dart';
import 'package:kolektif_ruya_atlasi/features/twin_result/widgets/emotion_radar_chart.dart';
import 'package:kolektif_ruya_atlasi/galaxy_3d/galaxy_controller.dart';
import 'package:kolektif_ruya_atlasi/ml/onnx_dream_engine.dart';
import 'package:kolektif_ruya_atlasi/ml/similarity_calibrator.dart';
import 'package:kolektif_ruya_atlasi/ml/tokenizer_dart.dart';
import 'package:kolektif_ruya_atlasi/ml/vector_search_isolate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Python <-> Dart Viterbi Tokenizer Parity (Seed)', () {
    test('15 Türkçe, noktalama ve emoji cümlesinde %100 birebir token ID eşleşmesi', () async {
      final tokFile = File('assets/seed_bundle/mobile_tokenizer.json');
      final parityFile = File('test/fixtures/tokenizer_parity.json');
      expect(await tokFile.exists(), isTrue);
      expect(await parityFile.exists(), isTrue);

      final tokenizer = DartUnigramTokenizer.fromJsonString(
        await tokFile.readAsString(),
      );
      final fixture =
          jsonDecode(await parityFile.readAsString()) as Map<String, dynamic>;
      final cases = fixture['cases'] as List<dynamic>;
      expect(cases.length, 15);

      for (final rawCase in cases) {
        final c = rawCase as Map<String, dynamic>;
        final text = c['text'] as String;
        final expectedIds = (c['token_ids'] as List<dynamic>).cast<int>();
        final expectedMask = (c['attention_mask'] as List<dynamic>).cast<int>();

        final actual = tokenizer.encode(text);
        expect(
          actual.inputIds,
          equals(expectedIds),
          reason: 'Token ID uyuşmazlığı -> "$text"',
        );
        expect(
          actual.attentionMask,
          equals(expectedMask),
          reason: 'Attention mask uyuşmazlığı -> "$text"',
        );
      }
    });
  });

  group('Gerçek 29.937 Rüyalık Colab Paketi Parity Testleri', () {
    test('assets/atlas_bundle/manifest.json içindeki 9 .gz dosyası eksiksiz mevcut', () async {
      final manifestFile = File('assets/atlas_bundle/manifest.json');
      expect(await manifestFile.exists(), isTrue);
      final manifest =
          jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
      expect((manifest['dream_count'] as num).toInt(), 29937);
      final files = manifest['files'] as List<dynamic>;
      expect(files.length, 9);
      for (final raw in files) {
        final entry = raw as Map<String, dynamic>;
        final gzFile = File('assets/atlas_bundle/${entry['compressed_name']}');
        expect(await gzFile.exists(), isTrue, reason: '${gzFile.path} eksik');
      }
    });

    test('20 gerçek Türkçe altın rüyada 45.000 parçalık tokenizer %100 birebir eşleşir', () async {
      final realTokFile = File('../data/extracted_bundle/mobile_tokenizer.json');
      final goldenFile = File('test/fixtures/parity_golden_tests.json');
      if (!await realTokFile.exists() || !await goldenFile.exists()) {
        return;
      }

      final tokenizer = DartUnigramTokenizer.fromJsonString(
        await realTokFile.readAsString(),
      );
      final data =
          jsonDecode(await goldenFile.readAsString()) as Map<String, dynamic>;
      final cases = data['cases'] as List<dynamic>;
      expect(cases.length, 20);

      for (final raw in cases) {
        final c = raw as Map<String, dynamic>;
        final text = c['text_tr'] as String;
        final expected = (c['token_ids'] as List<dynamic>).cast<int>();
        final actual = tokenizer.encode(text);
        expect(
          actual.inputIds,
          equals(expected),
          reason: 'Gerçek Colab tokenizer uyuşmazlığı -> "$text"',
        );
      }
    });

    test('29.937 rüyada kalıcı Isolate SIMD arama, bitmask filtre ve SQLite doğrulaması', () async {
      final drmvFile = File('../data/extracted_bundle/dream_vectors_fp16.bin');
      final drmgFile = File('../data/extracted_bundle/galaxy_points.bin');
      final sqliteFile = File('../data/extracted_bundle/dreams_archive.sqlite');
      final goldenFile = File('test/fixtures/parity_golden_tests.json');
      if (!await drmvFile.exists() ||
          !await drmgFile.exists() ||
          !await sqliteFile.exists()) {
        return;
      }

      final engine = await VectorSearchEngine.createAsync(
        drmvBytes: await drmvFile.readAsBytes(),
        drmgBytes: await drmgFile.readAsBytes(),
      );

      try {
        expect(engine.count, 29937);
        expect(engine.dim, 384);

        final queryVec = Float32List(384);
        queryVec[0] = 1.0;

        final sw = Stopwatch()..start();
        final unfiltered = await engine.searchAsync(
          queryEmbedding: queryVec,
          topK: 5,
        );
        sw.stop();
        expect(unfiltered.length, 5);
        expect(
          unfiltered.first.rawCosine,
          greaterThanOrEqualTo(unfiltered.last.rawCosine),
        );
        expect(sw.elapsedMilliseconds, lessThan(400));

        final warHits = await engine.searchAsync(
          queryEmbedding: queryVec,
          topK: 5,
          minYear: 1965,
          maxYear: 2018,
          cohortMask: CohortFlags.warVeterans,
        );
        expect(warHits, isNotEmpty);
        for (final h in warHits) {
          expect(engine.meta.years[h.dreamId], inInclusiveRange(1965, 2018));
          expect(
            engine.meta.cohortFlags[h.dreamId] & CohortFlags.warVeterans,
            isNonZero,
          );
        }

        final blindHits = await engine.searchAsync(
          queryEmbedding: queryVec,
          topK: 5,
          cohortMask: CohortFlags.blindDreamers,
        );
        expect(blindHits, isNotEmpty);
        for (final h in blindHits) {
          expect(
            engine.meta.cohortFlags[h.dreamId] & CohortFlags.blindDreamers,
            isNonZero,
          );
        }

        final randomId = engine.pickRandomMatchingDreamId(
          minYear: 1950,
          maxYear: 2020,
          cohortMask: CohortFlags.allMask,
        );
        expect(randomId, isNotNull);
        expect(randomId!, inInclusiveRange(0, 29936));
      } finally {
        await engine.dispose();
      }

      final archiveDb = await ArchiveDatabase.open(p.absolute(sqliteFile.path));
      try {
        expect(await archiveDb.countDreams(), 29937);
        if (await goldenFile.exists()) {
          final golden = jsonDecode(await goldenFile.readAsString())
              as Map<String, dynamic>;
          final firstTop1Id =
              ((golden['cases'] as List).first['top5'] as List).first['dream_id']
                  as int;
          final rec = await archiveDb.getDreamById(firstTop1Id);
          expect(rec, isNotNull);
          expect(rec!.textTr, isNotEmpty);
          expect(rec.textEn, isNotEmpty);
        }
      } finally {
        await archiveDb.close();
      }
    });
  });

  group('Seed DRMV + DRMG Vektör Arama ve Bitmask Filtreleme', () {
    test('Filtresiz ve Savaş & Gaziler filtreli arama < 20 ms içinde doğru sonuç döndürür', () async {
      final drmv =
          await File('assets/seed_bundle/dream_vectors_fp16.bin').readAsBytes();
      final drmg =
          await File('assets/seed_bundle/galaxy_points.bin').readAsBytes();
      final tpMap = jsonDecode(
        await File('assets/seed_bundle/topics_and_personas.json').readAsString(),
      ) as Map<String, dynamic>;
      final topics = (tpMap['topics'] as List<dynamic>)
          .map((e) => TopicArchetype.fromJson(e as Map<String, dynamic>))
          .toList();

      final engine =
          VectorSearchEngine.fromBytes(drmvBytes: drmv, drmgBytes: drmg);
      expect(engine.count, 300);
      expect(engine.dim, 384);

      final query = FallbackSeedEmbedder.infer(
        text: 'Rüyamda savaş alanında sirenler çalıyordu ve siperde saklanıyordum.',
        topics: topics,
      );

      final sw = Stopwatch()..start();
      final filteredHits = engine.searchSync(
        queryEmbedding: query.embedding,
        topK: 5,
        minYear: 1965,
        maxYear: 2018,
        cohortMask: CohortFlags.warVeterans,
      );
      sw.stop();

      expect(filteredHits, isNotEmpty);
      expect(sw.elapsedMilliseconds, lessThan(20));

      for (final h in filteredHits) {
        final y = engine.meta.years[h.dreamId];
        final flags = engine.meta.cohortFlags[h.dreamId];
        expect(y, inInclusiveRange(1965, 2018));
        expect(flags & CohortFlags.warVeterans, isNonZero);
      }
    });
  });

  group('Kalibrasyon, Gzip Arşiv ve Çift SQLite Depolama', () {
    test('Parçalı doğrusal % örtüşme kalibratörü monotonik çalışır', () async {
      final calib = SimilarityCalibrator.fromJsonString(
        await File('assets/seed_bundle/similarity_calibration.json')
            .readAsString(),
      );
      var prev = calib.calibrate(0.0);
      for (var step = 1; step <= 100; step++) {
        final cur = calib.calibrate(step / 100.0);
        expect(cur, greaterThanOrEqualTo(prev - 1e-9));
        prev = cur;
      }
      expect(calib.calibrate(0.80), closeTo(91.5, 0.01));
    });

    test('Gzip + Tar arşivi SHA-256 doğrulama mantığı çalışır', () {
      final archive = Archive();
      final payload = utf8.encode('dreambank-sha256-test-payload');
      archive.addFile(ArchiveFile('test.txt', payload.length, payload));
      final tarBytes = TarEncoder().encode(archive);
      final gzBytes = gzip.encode(tarBytes);

      final decodedTar = gzip.decode(gzBytes);
      final decodedArchive = TarDecoder().decodeBytes(decodedTar);
      final extracted = decodedArchive.first.content as List<int>;
      final expectedHash = sha256.convert(payload).toString();
      final actualHash = sha256.convert(extracted).toString();
      expect(actualHash, equals(expectedHash));
      expect(BundleManager.requiredFiles.length, 9);
    });

    test('ArchiveDatabase okuma ve JournalDatabase yazma/silme uçtan uca çalışır', () async {
      final archiveDb = await ArchiveDatabase.open(
        p.absolute('assets/seed_bundle/dreams_archive.sqlite'),
      );
      try {
        final count = await archiveDb.countDreams();
        expect(count, 300);

        final rec = await archiveDb.getDreamById(6);
        expect(rec, isNotNull);
        expect(rec!.textTr, isNotEmpty);
        expect(rec.textEn, isNotEmpty);
      } finally {
        await archiveDb.close();
      }

      final tmpDir =
          await Directory.systemTemp.createTemp('dream_journal_test_');
      final journalPath = p.join(tmpDir.path, 'user_dream_journal.sqlite');
      final journalDb = await JournalDatabase.open(journalPath);
      try {
        final inf = FallbackSeedEmbedder.infer(
          text: 'Gökyüzünde yıldızlara doğru uçuyordum.',
          topics: const [],
        );
        final insertedId = await journalDb.insertEntry(
          JournalEntry(
            createdAt: DateTime.utc(2026, 12, 28, 7, 30),
            title: 'Yıldızlara Uçuş',
            dreamText: 'Gökyüzünde yıldızlara doğru uçuyordum.',
            embedding: inf.embedding,
            x: inf.x,
            y: inf.y,
            z: inf.z,
            topicId: inf.predictedTopicId,
            emotions: inf.emotions,
            bestTwinDreamId: 1,
            matchPercent: 92.4,
            activeFilterNote: 'Tümü',
          ),
        );
        expect(insertedId, greaterThan(0));

        final entries = await journalDb.getAllEntries();
        expect(entries.length, 1);
        expect(entries.first.title, 'Yıldızlara Uçuş');
        expect(entries.first.embedding.length, 384);
        expect(entries.first.matchPercent, closeTo(92.4, 0.01));

        await journalDb.clearAll();
        expect(await journalDb.getAllEntries(), isEmpty);
      } finally {
        await journalDb.close();
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      }
    });
  });

  group('Dream Bank Etkileşim & Keşif Rütbesi Yardımcıları', () {
    test('pickDailyDreamId aynı gün için deterministik ve sınırlar içinde kalır', () {
      const total = 29937;
      final d1 = DateTime(2027, 1, 2, 8, 15);
      final d1Night = DateTime(2027, 1, 2, 23, 50);
      final d2 = DateTime(2027, 1, 3, 9, 0);

      final idA = pickDailyDreamId(dreamCount: total, now: d1);
      final idB = pickDailyDreamId(dreamCount: total, now: d1Night);
      final idNext = pickDailyDreamId(dreamCount: total, now: d2);

      expect(idA, inInclusiveRange(0, total - 1));
      expect(idA, equals(idB));
      expect(idNext, inInclusiveRange(0, total - 1));
      expect(idNext, isNot(equals(idA)));
      expect(pickDailyDreamId(dreamCount: 0, now: d1), equals(0));
    });

    test('computeExplorerRank 5 rütbe kademesini doğru hesaplar', () {
      expect(
        computeExplorerRank(dreamCount: 0, uniqueTopicCount: 0).titleTr,
        'Kozmos Misafiri',
      );
      expect(
        computeExplorerRank(dreamCount: 1, uniqueTopicCount: 1).titleTr,
        'Yıldız Yolcusu',
      );
      expect(
        computeExplorerRank(dreamCount: 3, uniqueTopicCount: 2).titleTr,
        'Zaman Kaşifi',
      );
      expect(
        computeExplorerRank(dreamCount: 7, uniqueTopicCount: 4).titleTr,
        'Rüya Arşivcisi',
      );
      final top = computeExplorerRank(dreamCount: 15, uniqueTopicCount: 8);
      expect(top.titleTr, 'Kozmik Kâhin');
      expect(top.nextThreshold, isNull);
      expect(top.progress, 1.0);
    });
  });

  group('UI Widget Render Testleri', () {
    testWidgets('EmotionRadarChart 5 eksenli karşılaştırmalı grafiği hatasız çizer',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: EmotionRadarChart(
                userEmotions: {
                  'korku_kaygi': 0.72,
                  'hayret_merak': 0.64,
                  'huzun_ozlem': 0.31,
                  'ofke_catisma': 0.18,
                  'huzur_nese': 0.55,
                },
                twinEmotions: {
                  'korku_kaygi': 0.68,
                  'hayret_merak': 0.71,
                  'huzun_ozlem': 0.40,
                  'ofke_catisma': 0.22,
                  'huzur_nese': 0.49,
                },
              ),
            ),
          ),
        ),
      );

      expect(find.text('Senin Rüyan'), findsOneWidget);
      expect(find.text('Tarihsel Rüya İkizin'), findsOneWidget);
      expect(find.text('Korku / Kaygı'), findsOneWidget);
      expect(find.text('Huzur / Neşe'), findsOneWidget);
    });

    test('54 arketip tamamen Türkçe, benzersiz ve sayı eklerinden arındırılmış', () async {
      final tpFile = File('../data/extracted_bundle/topics_and_personas.json');
      if (!await tpFile.exists()) return;
      final tp = jsonDecode(await tpFile.readAsString()) as Map<String, dynamic>;
      final topics = tp['topics'] as List<dynamic>;
      expect(topics.length, 54);
      final titles = <String>{};
      final suffixRe = RegExp(r'#\d+');
      for (final raw in topics) {
        final t = raw as Map<String, dynamic>;
        final titleTr = t['title_tr'] as String;
        expect(titleTr, isNotEmpty);
        expect(suffixRe.hasMatch(titleTr), isFalse, reason: titleTr);
        expect(titleTr.toLowerCase(), isNot(contains('party')));
        expect(titleTr.toLowerCase(), isNot(contains('bathtub')));
        expect(titles.add(titleTr), isTrue, reason: 'Tekrarlayan başlık: $titleTr');
      }
    });

    test('galaxy_shader.js gereken tüm köprü fonksiyonlarını dışa aktarır', () async {
      final js = await File('assets/galaxy_viewer/galaxy_shader.js').readAsString();
      expect(js, contains('beginBinaryLoad'));
      for (final fn in [
        'beginBinaryLoad',
        'appendBinaryChunk',
        'finishBinaryLoad',
        'loadBinaryBase64',
        'updateFilter',
        'focusStar',
        'showTwinConnection',
        'setPersonalConstellation',
        'resetCamera',
      ]) {
        expect(js, contains(fn), reason: '$fn galaxy_shader.js içinde eksik');
      }
      expect(js, contains('ResizeObserver'));
    });

    test('AtlasGalaxyScreen tam ekran StackFit.expand ve Positioned üst bar kullanır', () async {
      final code =
          await File('lib/features/atlas_galaxy/atlas_galaxy_screen.dart')
              .readAsString();
      expect(
        RegExp(r'Stack\(\s*fit:\s*StackFit\.expand,').hasMatch(code),
        isTrue,
      );
      expect(
        RegExp(r'Positioned\(\s*top:\s*0,').hasMatch(code),
        isTrue,
      );
    });

    testWidgets('360x780 telefon ekranında tüm ana ekranlar sıfır taşma ile render olur',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final sampleDream = DreamRecord(
        id: 1,
        seriesId: 'b',
        year: 1994,
        yearDisplay: '1994',
        cohortFlags: 36,
        topicId: 26,
        x: 12.0,
        y: -8.0,
        z: 18.0,
        personaSentenceTr:
            '1994\'te yaşamış 40 yıllık rüya günlüğü tutan bir kadının (Barb Sanders)',
        historicalBioTr: 'Barb Sanders rüya günlüğünden.',
        textTr: 'Gökyüzünde süzülen büyük bir uçağın penceresinden bulutları izliyordum.',
        textEn: 'I was watching clouds from a large airplane flying high in the sky.',
        emotions: const {
          'korku_kaygi': 0.2,
          'hayret_merak': 0.85,
          'huzun_ozlem': 0.15,
          'ofke_catisma': 0.05,
          'huzur_nese': 0.72,
        },
        symbols: const ['uçak', 'uçuş', 'gökyüzü'],
        characters: const ['aile_tanidik'],
      );

      final fakeInference = DreamInferenceOutput(
        embedding: Float32List(384),
        x: 10.0,
        y: -6.0,
        z: 14.0,
        emotions: sampleDream.emotions,
        predictedTopicId: 26,
        usedOnnx: true,
      );

      final sampleAnalysis = DreamAnalysisResponse(
        inputText: 'Bulutların üzerinde uçuyordum.',
        inference: fakeInference,
        matches: [
          TwinMatchResult(
            dream: sampleDream,
            rawCosine: 0.84,
            matchPercent: 92.0,
          ),
        ],
        latencyMs: 140,
        searchMs: 32,
      );

      final sampleJournal = JournalEntry(
        id: 1,
        createdAt: DateTime(2027, 1, 1),
        title: 'Bulutlarda Uçuş',
        dreamText: 'Bulutların üzerinde uçuyordum.',
        embedding: Float32List(384),
        x: 10.0,
        y: -6.0,
        z: 14.0,
        topicId: 26,
        emotions: sampleDream.emotions,
        bestTwinDreamId: 1,
        matchPercent: 92.0,
      );

      final fakeState = AtlasRuntimeState(
        isInitializing: false,
        hasSeenOnboarding: true,
        bundleStatus: const BundleStatus(
          bundleDir: '/tmp',
          dreamCount: 29937,
          isDemoSeed: false,
          hasOnnxModels: true,
          version: '1.1.0',
        ),
        topics: const [
          TopicArchetype(
            topicId: 26,
            titleTr: 'Uçaklar ve Gökyüzü Uçuşları',
            titleEn: 'Airplane / Flight',
            keywordsTr: ['uçak', 'uçuş', 'gökyüzü'],
            keywordsEn: ['airplane', 'flight', 'sky'],
            colorHex: '#f5c451',
            count: 257,
          ),
        ],
        journalEntries: [sampleJournal],
      );

      Widget wrap(Widget child) {
        return ProviderScope(
          overrides: [
            atlasControllerProvider.overrideWith(() => _TestAtlasController(fakeState)),
          ],
          child: MaterialApp(
            theme: CosmicTheme.darkTheme(),
            home: child,
          ),
        );
      }

      await tester.pumpWidget(wrap(const OnboardingScreen()));
      await tester.pump();
      expect(find.text('Dream Bank'), findsOneWidget);
      expect(find.text('RÜYA İKİZİNİ BUL · 3B KOZMOS'), findsOneWidget);
      expect(find.text('29.937 rüya'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(wrap(const DreamInputScreen()));
      await tester.pump();
      expect(find.text('Sabah Rüyası'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        wrap(
          TwinResultScreen(
            analysis: sampleAnalysis,
            initiallySaved: true,
            entryTitle: 'Bulutlarda Uçuş',
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('Galakside Göster'), findsOneWidget);
      expect(find.text('Rüya İkizi Kartını Paylaş'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        wrap(
          Scaffold(
            body: Center(
              child: DreamTwinShareCard(
                match: sampleAnalysis.matches.first,
                topicTitle: 'Uçaklar ve Gökyüzü Uçuşları',
                dominantEmotionLabel: 'Hayret / Merak',
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('DREAM BANK'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(wrap(const PersonalJournalScreen()));
      await tester.pump();
      expect(find.text('Kişisel Rüya Günlüğüm'), findsOneWidget);
      expect(find.text('Yıldız Yolcusu'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Bulutlarda Uçuş'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Bulutlarda Uçuş'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

class _TestAtlasController extends AtlasController {
  _TestAtlasController(this._initial);
  final AtlasRuntimeState _initial;

  @override
  AtlasRuntimeState build() => _initial;
}
