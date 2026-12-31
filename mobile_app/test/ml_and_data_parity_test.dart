import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolektif_ruya_atlasi/core/bundle_manager/bundle_manager.dart';
import 'package:kolektif_ruya_atlasi/core/constants/cohort_flags.dart';
import 'package:kolektif_ruya_atlasi/data/archive_db.dart';
import 'package:kolektif_ruya_atlasi/data/journal_db.dart';
import 'package:kolektif_ruya_atlasi/data/models/dream_models.dart';
import 'package:kolektif_ruya_atlasi/features/twin_result/widgets/emotion_radar_chart.dart';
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

  group('Python <-> Dart Viterbi Tokenizer Parity', () {
    test('15 Türkçe, noktalama ve emoji cümlesinde %100 birebir token ID eşleşmesi (Seed)', () async {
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

    test('Gerçek 45.000 parçalık Colab sözlüğü ile 20 Türkçe rüya %100 token ID eşleşmesi', () async {
      final goldenFile = File('test/fixtures/parity_golden_tests.json');
      final realTokFile = File('../data/extracted_bundle/mobile_tokenizer.json');
      expect(await goldenFile.exists(), isTrue);
      expect(await realTokFile.exists(), isTrue);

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
        expect(
          tokenizer.encode(text).inputIds,
          equals(expected),
          reason: 'Gerçek Colab token ID uyuşmazlığı -> "$text"',
        );
      }
    });
  });

  group('Gömülü 29.937 Rüyalık Seçenek B Paket & Kalıcı Isolate Arama', () {
    test('assets/atlas_bundle içindeki 9 .gz dosyası ve manifest eksiksiz mevcut', () async {
      final manifestFile = File('assets/atlas_bundle/manifest.json');
      expect(await manifestFile.exists(), isTrue);
      final manifest =
          jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
      expect(manifest['dream_count'], 29937);
      final files = manifest['files'] as List<dynamic>;
      expect(files.length, 9);
      for (final raw in files) {
        final f = raw as Map<String, dynamic>;
        final gzPath = 'assets/atlas_bundle/${f['compressed_name']}';
        expect(await File(gzPath).exists(), isTrue, reason: 'Eksik: $gzPath');
      }
    });

    test('Gerçek 29.937 rüyada kalıcı worker Isolate filtresiz & filtreli arama ve SQLite doğrulaması', () async {
      final extractedDir = Directory('../data/extracted_bundle');
      expect(await extractedDir.exists(), isTrue);

      final drmv =
          await File('../data/extracted_bundle/dream_vectors_fp16.bin')
              .readAsBytes();
      final drmg =
          await File('../data/extracted_bundle/galaxy_points.bin').readAsBytes();

      final engine = await VectorSearchEngine.createAsync(
        drmvBytes: drmv,
        drmgBytes: drmg,
      );
      try {
        expect(engine.count, 29937);
        expect(engine.dim, 384);

        final query = FallbackSeedEmbedder.infer(
          text: 'Rüyamda çok yüksek bir binanın çatısından aşağı düştüm.',
          topics: const [],
        );

        final swAll = Stopwatch()..start();
        final allHits = await engine.searchAsync(
          queryEmbedding: query.embedding,
          topK: 5,
        );
        swAll.stop();
        expect(allHits.length, 5);
        expect(swAll.elapsedMilliseconds, lessThan(250));

        final filteredHits = await engine.searchAsync(
          queryEmbedding: query.embedding,
          topK: 5,
          minYear: 1965,
          maxYear: 2018,
          cohortMask: CohortFlags.warVeterans | CohortFlags.blindDreamers,
        );
        expect(filteredHits, isNotEmpty);
        for (final h in filteredHits) {
          final y = engine.meta.years[h.dreamId];
          final flags = engine.meta.cohortFlags[h.dreamId];
          expect(y, inInclusiveRange(1965, 2018));
          expect(
            flags & (CohortFlags.warVeterans | CohortFlags.blindDreamers),
            isNonZero,
          );
        }

        final randomId = engine.pickRandomMatchingDreamId(
          minYear: 1950,
          maxYear: 2000,
          cohortMask: CohortFlags.allMask,
        );
        expect(randomId, isNotNull);
        expect(engine.meta.years[randomId!], inInclusiveRange(1950, 2000));
      } finally {
        await engine.dispose();
      }

      // Gerçek 29.937 rüyalık SQLite + parity_golden_tests Top-1 rüya doğrulaması
      final archiveDb = await ArchiveDatabase.open(
        p.absolute('../data/extracted_bundle/dreams_archive.sqlite'),
      );
      try {
        expect(await archiveDb.countDreams(), 29937);
        final goldenData = jsonDecode(
          await File('test/fixtures/parity_golden_tests.json').readAsString(),
        ) as Map<String, dynamic>;
        final firstCase =
            (goldenData['cases'] as List<dynamic>).first as Map<String, dynamic>;
        final firstTop1Id =
            ((firstCase['top5'] as List<dynamic>).first as Map<String, dynamic>)['dream_id']
                as int;
        final rec = await archiveDb.getDreamById(firstTop1Id);
        expect(rec, isNotNull);
        expect(rec!.textTr, isNotEmpty);
        expect(rec.textEn, isNotEmpty);
      } finally {
        await archiveDb.close();
      }
    });
  });

  group('Kalibrasyon, Gzip Arşiv ve Çift SQLite Depolama', () {
    test('Gerçek kalibrasyon eğrisi monotonik çalışır', () async {
      final calib = SimilarityCalibrator.fromJsonString(
        await File('../data/extracted_bundle/similarity_calibration.json')
            .readAsString(),
      );
      var prev = calib.calibrate(0.0);
      for (var step = 1; step <= 100; step++) {
        final cur = calib.calibrate(step / 100.0);
        expect(cur, greaterThanOrEqualTo(prev - 1e-9));
        prev = cur;
      }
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

    test('JournalDatabase yazma/silme uçtan uca çalışır', () async {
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
  });
}
