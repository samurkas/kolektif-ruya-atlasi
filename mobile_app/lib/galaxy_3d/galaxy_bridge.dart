import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../data/models/dream_models.dart';

/// Flutter ile yerel `assets/galaxy_viewer/` (Three.js WebGL) arasındaki köprü.
class GalaxyBridge {
  GalaxyBridge({
    required this.onViewerReady,
    required this.onStarTapped,
    this.onGalaxyLoaded,
    this.onError,
  }) {
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF060814))
      ..addJavaScriptChannel(
        'DreamGalaxyChannel',
        onMessageReceived: (JavaScriptMessage msg) {
          _handleMessage(msg.message);
        },
      )
      ..loadFlutterAsset('assets/galaxy_viewer/index.html');
  }

  late final WebViewController controller;
  final void Function() onViewerReady;
  final void Function(int dreamId) onStarTapped;
  final void Function(int count)? onGalaxyLoaded;
  final void Function(String message)? onError;

  bool _isReady = false;
  bool get isReady => _isReady;

  void _handleMessage(String raw) {
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final type = data['type'] as String?;
      if (type == 'viewer_ready') {
        _isReady = true;
        onViewerReady();
      } else if (type == 'star_tapped') {
        final id = (data['dreamId'] as num?)?.toInt();
        if (id != null && id >= 0) {
          onStarTapped(id);
        }
      } else if (type == 'galaxy_loaded') {
        final count = (data['count'] as num?)?.toInt() ?? 0;
        onGalaxyLoaded?.call(count);
      } else if (type == 'js_error') {
        final message = data['message']?.toString() ?? 'WebGL sahne hatası';
        onError?.call(message);
      }
    } catch (e) {
      debugPrint('GalaxyBridge mesaj parse hatası: $e');
    }
  }

  Future<void> loadBinaryGalaxy(
    Uint8List drmgBytes,
    List<TopicArchetype> topics,
  ) async {
    try {
      final b64 = base64Encode(drmgBytes);
      final topicsJson = jsonEncode(topics.map((t) => t.toJson()).toList());

      // 29.937+ yıldızda ~800 KB Base64 tek IPC çağrısında Android Binder
      // sınırını (1 MB) zorlamasın diye 48 KB'lık parçalarla aktarılır.
      const chunkSize = 49152;
      if (b64.length <= chunkSize) {
        await controller.runJavaScript(
          "window.DreamGalaxy && window.DreamGalaxy.loadBinaryBase64('$b64', $topicsJson);",
        );
        return;
      }

      await controller.runJavaScript(
        'window.DreamGalaxy && window.DreamGalaxy.beginBinaryLoad();',
      );
      for (var offset = 0; offset < b64.length; offset += chunkSize) {
        final end = (offset + chunkSize < b64.length)
            ? offset + chunkSize
            : b64.length;
        final chunk = b64.substring(offset, end);
        await controller.runJavaScript(
          "window.DreamGalaxy && window.DreamGalaxy.appendBinaryChunk('$chunk');",
        );
      }
      await controller.runJavaScript(
        'window.DreamGalaxy && window.DreamGalaxy.finishBinaryLoad($topicsJson);',
      );
    } catch (e) {
      debugPrint('GalaxyBridge loadBinaryGalaxy hatası: $e');
      onError?.call('3B galaksi yüklenemedi: $e');
    }
  }

  Future<void> applyFilter(GalaxyFilterState filter) async {
    final jsonStr = jsonEncode(filter.toShaderJson());
    await controller.runJavaScript(
      'window.DreamGalaxy && window.DreamGalaxy.updateFilter($jsonStr);',
    );
  }

  Future<void> focusStar(double x, double y, double z) async {
    await controller.runJavaScript(
      'window.DreamGalaxy && window.DreamGalaxy.focusStar($x, $y, $z);',
    );
  }

  Future<void> showTwinConnection({
    required List<double> userPos,
    required List<double> twinPos,
  }) async {
    final u = jsonEncode(userPos);
    final t = jsonEncode(twinPos);
    await controller.runJavaScript(
      'window.DreamGalaxy && window.DreamGalaxy.showTwinConnection($u, $t);',
    );
  }

  Future<void> setPersonalConstellation(List<JournalEntry> entries) async {
    final payload = jsonEncode(entries.map((e) => e.toGalaxyJson()).toList());
    await controller.runJavaScript(
      'window.DreamGalaxy && window.DreamGalaxy.setPersonalConstellation($payload);',
    );
  }

  Future<void> resetCamera() async {
    await controller.runJavaScript(
      'window.DreamGalaxy && window.DreamGalaxy.resetCamera();',
    );
  }
}
