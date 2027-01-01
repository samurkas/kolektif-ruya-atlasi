import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/models/dream_models.dart';

/// Seçenek B: Uygulamanın içine gömülü gerçek 29.937 rüyalık Colab paketini
/// (`assets/atlas_bundle/`) düşük bellekli akışla (`gzip.decoder`) açıp
/// SHA-256 doğrulaması yapar; isteğe bağlı harici `.tar.gz` veya URL
/// paketlerini de destekler.
class BundleManager {
  BundleManager._();

  static const String embeddedBundleAssetDir = 'assets/atlas_bundle';
  static const String activeBundleFolderName = 'dream_atlas_active';
  static const String journalDbName = 'user_dream_journal.sqlite';

  static const List<String> requiredFiles = [
    'dream_encoder_int8.onnx',
    'mobile_tokenizer.json',
    'umap_3d_projector.onnx',
    'dream_heads.onnx',
    'dream_vectors_fp16.bin',
    'galaxy_points.bin',
    'dreams_archive.sqlite',
    'topics_and_personas.json',
    'similarity_calibration.json',
  ];

  static const Map<String, String> _fileProgressLabelsTr = {
    'dream_encoder_int8.onnx': 'Yapay zeka rüya kodlayıcı (INT8 ONNX) kuruluyor...',
    'mobile_tokenizer.json': 'Türkçe & İngilizce rüya sözlüğü yükleniyor...',
    'umap_3d_projector.onnx': '3B semantik uzay projektörü hazırlanıyor...',
    'dream_heads.onnx': '5 eksenli duygu & arketip başlığı kuruluyor...',
    'dream_vectors_fp16.bin': '29.937 rüya vektör matrisi açılıyor...',
    'galaxy_points.bin': '3B galaksi yıldız koordinatları hazırlanıyor...',
    'dreams_archive.sqlite': '29.937 tarihsel rüya arşivi kuruluyor...',
    'topics_and_personas.json': 'Sembolik arketipler ve personalar yükleniyor...',
    'similarity_calibration.json': 'Benzerlik kalibrasyonu tamamlanıyor...',
  };

  static Future<Directory> getActiveBundleDir() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, activeBundleFolderName));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<String> getJournalDbPath() async {
    final support = await getApplicationSupportDirectory();
    return p.join(support.path, journalDbName);
  }

  /// İlk açılışta (veya önceki sürümden yükseltmede) gömülü 29.937 rüyalık
  /// gerçek Colab paketini tek seferlik düşük bellekli akışla diske açar.
  /// Sürüm yükseltmelerinde yalnızca değişen/eksik dosyaları artımlı günceller.
  static Future<BundleStatus> ensureInitialized({
    void Function(double progress, String label)? onProgress,
  }) async {
    final dir = await getActiveBundleDir();
    onProgress?.call(0.02, 'Kozmos paketi kontrol ediliyor...');

    final manifestStr = await rootBundle.loadString(
      '$embeddedBundleAssetDir/manifest.json',
    );
    final embeddedManifest = jsonDecode(manifestStr) as Map<String, dynamic>;
    final embeddedVersion =
        embeddedManifest['bundle_version'] as String? ?? '1.0.0';
    final files = embeddedManifest['files'] as List<dynamic>? ?? const [];
    final total = files.isEmpty ? 1 : files.length;

    if (await _isCompleteBundle(dir, embeddedVersion, files)) {
      onProgress?.call(1.0, 'Kozmos hazır!');
      return readStatus(dir);
    }

    final installedHashes = await _readInstalledHashes(dir);
    final support = await getApplicationSupportDirectory();
    final stagingDir =
        Directory(p.join(support.path, 'dream_atlas_embedded_staging'));
    if (await stagingDir.exists()) {
      await stagingDir.delete(recursive: true);
    }
    await stagingDir.create(recursive: true);

    try {
      for (var i = 0; i < files.length; i++) {
        final entry = files[i] as Map<String, dynamic>;
        final name = entry['name'] as String;
        final gzName = entry['compressed_name'] as String;
        final expectedSha = entry['raw_sha256'] as String? ?? '';
        final expectedSize = (entry['raw_size_bytes'] as num?)?.toInt();

        final existingFile = File(p.join(dir.path, name));
        final canReuseExisting = await existingFile.exists() &&
            installedHashes[name]?.toLowerCase() == expectedSha.toLowerCase() &&
            (expectedSize == null || await existingFile.length() == expectedSize);

        if (canReuseExisting) {
          onProgress?.call((i + 1) / total, 'Mevcut $name korunuyor...');
          continue;
        }

        final label = _fileProgressLabelsTr[name] ?? '$name kuruluyor...';
        onProgress?.call(i / total, label);

        final byteData = await rootBundle.load('$embeddedBundleAssetDir/$gzName');
        final gzBytes = byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        );

        final outFile = File(p.join(stagingDir.path, name));
        final sink = outFile.openWrite();
        try {
          await sink.addStream(
            Stream<List<int>>.value(gzBytes).transform(gzip.decoder),
          );
        } finally {
          await sink.close();
        }

        if (expectedSha.isNotEmpty) {
          final digest = await sha256.bind(outFile.openRead()).first;
          if (digest.toString().toLowerCase() != expectedSha.toLowerCase()) {
            throw FormatException('SHA-256 doğrulama hatası: $name');
          }
        }
      }

      onProgress?.call(0.96, 'Kozmos etkinleştiriliyor...');
      for (final entity in stagingDir.listSync()) {
        if (entity is File) {
          final destPath = p.join(dir.path, p.basename(entity.path));
          await entity.copy(destPath);
        }
      }
      await File(p.join(dir.path, 'manifest.json'))
          .writeAsString(manifestStr, flush: true);

      onProgress?.call(1.0, 'Kozmos hazır!');
    } finally {
      if (await stagingDir.exists()) {
        await stagingDir.delete(recursive: true);
      }
    }

    return readStatus(dir);
  }

  static Future<Map<String, String>> _readInstalledHashes(Directory dir) async {
    final result = <String, String>{};
    final manifestFile = File(p.join(dir.path, 'manifest.json'));
    if (!await manifestFile.exists()) return result;
    try {
      final manifest =
          jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
      final entries = manifest['files'] as List<dynamic>? ?? const [];
      for (final raw in entries) {
        final entry = raw as Map<String, dynamic>;
        final fname = entry['name'] as String?;
        final sha = entry['raw_sha256'] as String?;
        if (fname != null && sha != null) {
          result[fname] = sha;
        }
      }
    } catch (_) {}
    return result;
  }

  static Future<bool> _isCompleteBundle(
    Directory dir,
    String expectedVersion,
    List<dynamic> expectedFiles,
  ) async {
    final manifestFile = File(p.join(dir.path, 'manifest.json'));
    if (!await manifestFile.exists()) return false;
    try {
      final manifest =
          jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
      final installedVersion = manifest['bundle_version'] as String? ?? '';
      if (installedVersion != expectedVersion) return false;
      if (expectedFiles.isEmpty) return false;
      for (final raw in expectedFiles) {
        final entry = raw as Map<String, dynamic>;
        final fname = entry['name'] as String;
        final expectedSize = (entry['raw_size_bytes'] as num?)?.toInt();
        final f = File(p.join(dir.path, fname));
        if (!await f.exists()) return false;
        if (expectedSize != null && await f.length() != expectedSize) {
          return false;
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<BundleStatus> readStatus(Directory dir) async {
    final hasEnc =
        await File(p.join(dir.path, 'dream_encoder_int8.onnx')).exists();
    final hasProj =
        await File(p.join(dir.path, 'umap_3d_projector.onnx')).exists();
    final hasHeads = await File(p.join(dir.path, 'dream_heads.onnx')).exists();
    final hasOnnx = hasEnc && hasProj && hasHeads;

    var dreamCount = 0;
    var version = '1.0.0';

    final manifestFile = File(p.join(dir.path, 'manifest.json'));
    if (await manifestFile.exists()) {
      final map =
          jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
      dreamCount = (map['dream_count'] as num?)?.toInt() ?? 0;
      version = map['bundle_version'] as String? ?? '1.0.0';
    } else {
      final galFile = File(p.join(dir.path, 'galaxy_points.bin'));
      if (await galFile.exists()) {
        final bytes = await galFile.readAsBytes();
        if (bytes.length >= 16) {
          final bd = ByteData.sublistView(bytes);
          dreamCount = bd.getUint32(8, Endian.little);
        }
      }
    }

    return BundleStatus(
      bundleDir: dir.path,
      dreamCount: dreamCount,
      isDemoSeed: !hasOnnx,
      hasOnnxModels: hasOnnx,
      version: version,
    );
  }

  /// Kullanıcının telefondan seçtiği harici `.tar.gz` paketini düşük bellekli
  /// akışla geçici `.tar` dosyasına açıp doğrular ve etkinleştirir.
  static Future<BundleStatus> importFromLocalTarGz(
    String tarGzPath, {
    void Function(String message)? onProgress,
  }) async {
    final sourceFile = File(tarGzPath);
    if (!await sourceFile.exists()) {
      throw const FileSystemException('Seçilen paket dosyası bulunamadı.');
    }

    onProgress?.call('Arşiv akışlı olarak açılıyor (gzip)...');
    final support = await getApplicationSupportDirectory();
    final stagingDir = Directory(p.join(support.path, 'dream_atlas_staging'));
    if (await stagingDir.exists()) {
      await stagingDir.delete(recursive: true);
    }
    await stagingDir.create(recursive: true);

    final tmpTarPath = p.join(stagingDir.path, '_bundle_tmp.tar');
    final tmpTarFile = File(tmpTarPath);

    try {
      final tarSink = tmpTarFile.openWrite();
      try {
        await tarSink.addStream(sourceFile.openRead().transform(gzip.decoder));
      } finally {
        await tarSink.close();
      }

      onProgress?.call('Dosyalar ayıklanıyor...');
      final input = InputFileStream(tmpTarPath);
      try {
        final tarArchive = TarDecoder().decodeStream(input);
        for (final file in tarArchive) {
          if (!file.isFile) continue;
          final baseName = p.basename(file.name);
          final outPath = p.join(stagingDir.path, baseName);
          final outStream = OutputFileStream(outPath);
          try {
            file.writeContent(outStream);
          } finally {
            await outStream.close();
          }
        }
      } finally {
        await input.close();
      }
      if (await tmpTarFile.exists()) {
        await tmpTarFile.delete();
      }

      onProgress?.call('Dosya bütünlüğü doğrulanıyor (SHA-256)...');
      await _verifyStagingIntegrity(stagingDir);

      final activeDir = await getActiveBundleDir();
      onProgress?.call('Kozmos dosyaları etkinleştiriliyor...');
      for (final entity in stagingDir.listSync()) {
        if (entity is File) {
          final destPath = p.join(activeDir.path, p.basename(entity.path));
          await entity.copy(destPath);
        }
      }
      return await readStatus(activeDir);
    } finally {
      if (await stagingDir.exists()) {
        await stagingDir.delete(recursive: true);
      }
    }
  }

  /// Verilen bir HTTP/HTTPS URL'den `.tar.gz` arşivini indirip kurar.
  static Future<BundleStatus> downloadBundleFromUrl(
    String url, {
    void Function(String message)? onProgress,
  }) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) {
      throw const FormatException('Geçerli bir http/https bağlantı adresi girin.');
    }

    onProgress?.call('Paket indiriliyor...');
    final support = await getApplicationSupportDirectory();
    final tmpPath = p.join(support.path, 'downloaded_bundle.tar.gz');
    final client = http.Client();
    try {
      final request = http.Request('GET', uri);
      final response = await client.send(request);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('İndirme hatası: HTTP ${response.statusCode}');
      }
      final sink = File(tmpPath).openWrite();
      var received = 0;
      final total = response.contentLength ?? 0;
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          final pct = (received / total * 100).toStringAsFixed(0);
          onProgress?.call('İndiriliyor... %$pct');
        } else {
          final mb = (received / (1024 * 1024)).toStringAsFixed(1);
          onProgress?.call('İndiriliyor... $mb MB');
        }
      }
      await sink.close();
    } finally {
      client.close();
    }

    try {
      return await importFromLocalTarGz(tmpPath, onProgress: onProgress);
    } finally {
      final tmpFile = File(tmpPath);
      if (await tmpFile.exists()) {
        await tmpFile.delete();
      }
    }
  }

  static Future<void> _verifyStagingIntegrity(Directory stagingDir) async {
    for (final req in requiredFiles) {
      final f = File(p.join(stagingDir.path, req));
      if (!await f.exists()) {
        throw FormatException('Paket içinde zorunlu dosya eksik: $req');
      }
    }
    final manifestFile = File(p.join(stagingDir.path, 'manifest.json'));
    if (await manifestFile.exists()) {
      final manifest =
          jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
      final entries = manifest['files'] as List<dynamic>? ?? const [];
      for (final raw in entries) {
        final entry = raw as Map<String, dynamic>;
        final fname = entry['name'] as String;
        final expectedHash = entry['raw_sha256'] as String?;
        if (expectedHash == null || expectedHash.isEmpty) continue;
        final target = File(p.join(stagingDir.path, fname));
        if (!await target.exists()) {
          throw FormatException('Manifestte listelenen dosya eksik: $fname');
        }
        final digest = await sha256.bind(target.openRead()).first;
        if (digest.toString().toLowerCase() != expectedHash.toLowerCase()) {
          throw FormatException('SHA-256 doğrulama hatası: $fname');
        }
      }
    }
  }
}
