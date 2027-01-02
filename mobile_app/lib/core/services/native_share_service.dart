import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Harici üçüncü taraf eklenti gerektirmeden native Android Share Sheet ile
/// PNG kart paylaşımı yapar.
class NativeShareService {
  static const MethodChannel _channel = MethodChannel('com.dreambank/share');

  static Future<bool> sharePngBytes({
    required Uint8List pngBytes,
    required String caption,
    String fileName = 'dream_bank_twin_card.png',
  }) async {
    try {
      final cacheDir = await getTemporaryDirectory();
      final outFile = File(p.join(cacheDir.path, fileName));
      await outFile.writeAsBytes(pngBytes, flush: true);

      final result = await _channel.invokeMethod<bool>('shareImage', {
        'path': outFile.path,
        'text': caption,
      });
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
