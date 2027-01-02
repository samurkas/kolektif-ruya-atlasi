import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/cohort_flags.dart';
import '../../core/services/native_share_service.dart';
import '../../core/theme/cosmic_theme.dart';
import '../../core/utils/tr_format.dart';
import '../../data/models/dream_models.dart';
import '../../galaxy_3d/galaxy_controller.dart';
import '../dream_input/dream_input_screen.dart';
import 'widgets/dream_twin_share_card.dart';
import 'widgets/emotion_radar_chart.dart';

/// Ekran 4 — Tarihsel Rüya İkizi & Sembolik Analiz Ekranı.
class TwinResultScreen extends ConsumerStatefulWidget {
  const TwinResultScreen({
    super.key,
    required this.analysis,
    required this.initiallySaved,
    this.entryTitle = '',
  });

  final DreamAnalysisResponse analysis;
  final bool initiallySaved;
  final String entryTitle;

  @override
  ConsumerState<TwinResultScreen> createState() => _TwinResultScreenState();
}

class _TwinResultScreenState extends ConsumerState<TwinResultScreen> {
  int _selectedIdx = 0;
  bool _showEnglish = false;
  late bool _isSaved;

  static const Map<String, String> _characterLabelsTr = {
    'aile_tanidik': 'Aile / Tanıdık',
    'yabanci': 'Yabancı',
    'kalabalik': 'Kalabalık',
    'hayvan_doga': 'Hayvan / Doğa',
  };

  @override
  void initState() {
    super.initState();
    _isSaved = widget.initiallySaved;
  }

  String _buildWhyMatchedSummary(
    DreamRecord dream,
    TopicArchetype? topic,
  ) {
    final userEmo = widget.analysis.inference.emotions;
    final twinEmo = dream.emotions;
    var bestAxis = EmotionAxes.keys.first;
    var bestJoint = -1.0;
    for (final k in EmotionAxes.keys) {
      final joint = (userEmo[k] ?? 0.0) * (twinEmo[k] ?? 0.0);
      if (joint > bestJoint) {
        bestJoint = joint;
        bestAxis = k;
      }
    }
    final axisLabel = EmotionAxes.labelsTr[bestAxis] ?? bestAxis;
    final topicLabel = topic?.titleTr ?? 'kolektif sembol alanı';
    final syms = dream.symbols.take(3).map((s) => '"$s"').join(', ');
    if (syms.isNotEmpty) {
      return 'Her iki rüya da özellikle $axisLabel ekseninde güçlü bir rezonans paylaşıyor ve "$topicLabel" kümesinde ($syms) ortak sembolik motifler etrafında buluşuyor.';
    }
    return 'Her iki rüya da $axisLabel duygusal tonu ve "$topicLabel" arketipi ekseninde yakın semantik bağ kuruyor.';
  }

  Future<void> _copyShareSummary(TwinMatchResult match) async {
    final text =
        "Dream Bank'te sabah rüyam, ${lowercaseLeadWordTr(match.dream.personaSentenceTr)} rüyasıyla %${match.matchPercent.toStringAsFixed(0)} örtüştü! #DreamBank";
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Paylaşılabilir rüya ikizi özeti panoya kopyalandı.'),
        ),
      );
    }
  }

  String _dominantEmotionLabel(DreamRecord dream) {
    var bestKey = EmotionAxes.keys.first;
    var bestVal = -1.0;
    for (final k in EmotionAxes.keys) {
      final v = dream.emotions[k] ?? 0.0;
      if (v > bestVal) {
        bestVal = v;
        bestKey = k;
      }
    }
    return EmotionAxes.labelsTr[bestKey] ?? bestKey;
  }

  Future<void> _openShareCardSheet(
    BuildContext context,
    TwinMatchResult match,
    String topicTitle,
  ) async {
    final cardKey = GlobalKey();
    final caption =
        "Dream Bank'te sabah rüyam, ${lowercaseLeadWordTr(match.dream.personaSentenceTr)} rüyasıyla %${match.matchPercent.toStringAsFixed(0)} örtüştü! #DreamBank";

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CosmicTheme.nebulaSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        var isExporting = false;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.90,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Rüya İkizi Kartını Paylaş',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Kartını Instagram, WhatsApp veya X\'te paylaşarak arkadaşlarını da şaşırt!',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: CosmicTheme.mutedText,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Center(
                        child: RepaintBoundary(
                          key: cardKey,
                          child: DreamTwinShareCard(
                            match: match,
                            topicTitle: topicTitle,
                            dominantEmotionLabel:
                                _dominantEmotionLabel(match.dream),
                            showEnglish: _showEnglish,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 13,
                                ),
                              ),
                              icon: const Icon(Icons.copy, size: 17),
                              label: const Text(
                                'Metni Kopyala',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: caption),
                                );
                                if (ctx.mounted) {
                                  Navigator.of(ctx).pop();
                                }
                                if (mounted) {
                                  ScaffoldMessenger.of(this.context)
                                      .showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Rüya ikizi metni panoya kopyalandı.',
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 3,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: CosmicTheme.starGold,
                                foregroundColor: CosmicTheme.deepSpace,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 13,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: isExporting
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: CosmicTheme.deepSpace,
                                      ),
                                    )
                                  : const Icon(Icons.share, size: 18),
                              label: Text(
                                isExporting
                                    ? 'Hazırlanıyor...'
                                    : 'Görsel Kartı Paylaş',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              onPressed: isExporting
                                  ? null
                                  : () async {
                                      setSheetState(() => isExporting = true);
                                      var shared = false;
                                      try {
                                        final boundary =
                                            cardKey.currentContext
                                                ?.findRenderObject()
                                            as RenderRepaintBoundary?;
                                        if (boundary != null) {
                                          final img = await boundary.toImage(
                                            pixelRatio: 3.0,
                                          );
                                          final byteData = await img.toByteData(
                                            format: ui.ImageByteFormat.png,
                                          );
                                          if (byteData != null) {
                                            shared = await NativeShareService
                                                .sharePngBytes(
                                              pngBytes: byteData.buffer
                                                  .asUint8List(),
                                              caption: caption,
                                            );
                                          }
                                        }
                                      } finally {
                                        if (ctx.mounted) {
                                          setSheetState(
                                            () => isExporting = false,
                                          );
                                        }
                                      }
                                      if (!shared && mounted) {
                                        ScaffoldMessenger.of(this.context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Paylaşım penceresi açılamadı; "Metni Kopyala"yı kullanabilirsiniz.',
                                            ),
                                          ),
                                        );
                                      }
                                    },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(atlasControllerProvider);
    final match = widget.analysis.matches[_selectedIdx];
    final dream = match.dream;
    final topic = state.topicForId(dream.topicId);
    final userTopic = state.topicForId(widget.analysis.inference.predictedTopicId);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tarihsel Rüya İkizi'),
        actions: [
          IconButton(
            tooltip: 'Kartı Paylaş',
            icon: const Icon(Icons.share_outlined, color: CosmicTheme.starGold),
            onPressed: () => _openShareCardSheet(
              context,
              match,
              topic?.titleTr ?? userTopic?.titleTr ?? 'Kolektif Arketip',
            ),
          ),
          IconButton(
            tooltip: 'Özeti Kopyala',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: () => _copyShareSummary(match),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Manşet Örtüşme Kartı (Animasyonlu Sayaç)
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            CosmicTheme.starGold.withValues(alpha: 0.22),
                            CosmicTheme.nebulaPurple.withValues(alpha: 0.92),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: CosmicTheme.starGold.withValues(alpha: 0.65),
                        ),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 88,
                            height: 88,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: CosmicTheme.deepSpace.withValues(alpha: 0.8),
                              border: Border.all(
                                color: CosmicTheme.starGold,
                                width: 3,
                              ),
                            ),
                            child: Center(
                              child: TweenAnimationBuilder<double>(
                                key: ValueKey(match.dream.id),
                                tween: Tween<double>(
                                  begin: 0,
                                  end: match.matchPercent,
                                ),
                                duration: const Duration(milliseconds: 850),
                                curve: Curves.easeOutCubic,
                                builder: (context, val, _) {
                                  return Text(
                                    '%${val.toStringAsFixed(0)}',
                                    style: const TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                      color: CosmicTheme.starGold,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Senin rüyan, ${lowercaseLeadWordTr(dream.personaSentenceTr)} rüyasıyla %${match.matchPercent.toStringAsFixed(0)} örtüşüyor.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 10),
                            Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            alignment: WrapAlignment.center,
                            children: [
                              _MetaBadge(
                                icon: Icons.calendar_today,
                                text: dream.yearDisplay,
                              ),
                              _MetaBadge(
                                icon: Icons.group_outlined,
                                text: CohortFlags.describeFlags(dream.cohortFlags),
                              ),
                              _MetaBadge(
                                icon: Icons.bolt,
                                text:
                                    '${widget.analysis.latencyMs} ms · Cihaz İçi',
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: CosmicTheme.starGold,
                              side: BorderSide(
                                color:
                                    CosmicTheme.starGold.withValues(alpha: 0.7),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: const Icon(Icons.share_outlined, size: 17),
                            label: const Text(
                              'Rüya İkizi Kartını Paylaş',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                            onPressed: () => _openShareCardSheet(
                              context,
                              match,
                              topic?.titleTr ??
                                  userTopic?.titleTr ??
                                  'Kolektif Arketip',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Neden Örtüşüyor? Cihaz içi semantik özet kartı
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: CosmicTheme.cosmicCyan.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: CosmicTheme.cosmicCyan.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.psychology_alt_outlined,
                            color: CosmicTheme.cosmicCyan,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Neden Örtüşüyor?',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: CosmicTheme.cosmicCyan,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _buildWhyMatchedSummary(dream, topic ?? userTopic),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 2. Tarihsel Rüya Metni & Arka Plan
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Eşleşen Tarihsel Rüya',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                ),
                                ChoiceChip(
                                  showCheckmark: false,
                                  label: const Text('Türkçe'),
                                  selected: !_showEnglish,
                                  onSelected: (_) =>
                                      setState(() => _showEnglish = false),
                                ),
                                const SizedBox(width: 6),
                                ChoiceChip(
                                  showCheckmark: false,
                                  label: const Text('EN'),
                                  selected: _showEnglish,
                                  onSelected: (_) =>
                                      setState(() => _showEnglish = true),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _showEnglish ? dream.textEn : dream.textTr,
                              style: const TextStyle(
                                fontSize: 14,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: CosmicTheme.deepSpace
                                    .withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(
                                    Icons.history_edu,
                                    size: 16,
                                    color: CosmicTheme.cosmicCyan,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      dream.historicalBioTr,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: CosmicTheme.mutedText,
                                        height: 1.38,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 3. Sembolik Arketip & Karakterler
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Sembolik Arketip & Karakterler',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _parseHex(topic?.colorHex),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    topic?.titleTr ??
                                        userTopic?.titleTr ??
                                        'Kolektif Arketip',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (dream.symbols.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final s in dream.symbols)
                                    Chip(
                                      label: Text('#$s'),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                ],
                              ),
                            ],
                            if (dream.characters.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final c in dream.characters)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: CosmicTheme.softViolet
                                            .withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: CosmicTheme.softViolet
                                              .withValues(alpha: 0.45),
                                        ),
                                      ),
                                      child: Text(
                                        _characterLabelsTr[c] ?? c,
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 4. 5 Eksenli Karşılaştırmalı Duygu Radar Grafiği
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              '5 Eksenli Duygu Profili',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            EmotionRadarChart(
                              userEmotions: widget.analysis.inference.emotions,
                              twinEmotions: dream.emotions,
                            ),
                          ],
                        ),
                      ),
                    ),

                    // 5. Alternatif Yakın Tarihsel Yankılar (Top 2-5)
                    if (widget.analysis.matches.length > 1) ...[
                      const SizedBox(height: 14),
                      const Padding(
                        padding: EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          'Diğer Yakın Tarihsel Yankılar',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                      for (var i = 0; i < widget.analysis.matches.length; i++)
                        _EchoListTile(
                          rank: i + 1,
                          match: widget.analysis.matches[i],
                          selected: i == _selectedIdx,
                          onTap: () => setState(() => _selectedIdx = i),
                        ),
                    ],
                  ],
                ),
              ),
            ),

            // Sabit alt aksiyon çubuğu
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              decoration: const BoxDecoration(
                color: CosmicTheme.nebulaSurface,
                border: Border(top: BorderSide(color: Colors.white12)),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 13,
                        ),
                      ),
                      icon: Icon(
                        _isSaved ? Icons.check : Icons.bookmark_add_outlined,
                        size: 18,
                      ),
                      label: Text(
                        _isSaved ? 'Kayıtlı' : 'Kaydet',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: _isSaved
                          ? null
                          : () async {
                              await ref
                                  .read(atlasControllerProvider.notifier)
                                  .saveAnalysisToJournal(
                                    analysis: widget.analysis,
                                    title: widget.entryTitle,
                                  );
                              if (mounted) {
                                setState(() => _isSaved = true);
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Rüya günlüğüne ve Takımyıldızına eklendi.',
                                    ),
                                  ),
                                );
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 3,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CosmicTheme.starGold,
                        foregroundColor: CosmicTheme.deepSpace,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 13,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.auto_awesome, size: 18),
                      label: const Text(
                        'Galakside Göster',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      onPressed: () {
                        Navigator.of(context).pop(
                          TwinFocusPayload(
                            inference: widget.analysis.inference,
                            match: match,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _parseHex(String? hex) {
    final clean = (hex ?? '#f5c451').replaceAll('#', '');
    final numVal = int.tryParse('FF$clean', radix: 16) ?? 0xFFF5C451;
    return Color(numVal);
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: CosmicTheme.deepSpace.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: CosmicTheme.cosmicCyan),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(fontSize: 10.5, color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _EchoListTile extends StatelessWidget {
  const _EchoListTile({
    required this.rank,
    required this.match,
    required this.selected,
    required this.onTap,
  });

  final int rank;
  final TwinMatchResult match;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? CosmicTheme.starGold : CosmicTheme.borderGlass,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: selected
              ? CosmicTheme.starGold
              : CosmicTheme.deepSpace.withValues(alpha: 0.8),
          foregroundColor: selected ? CosmicTheme.deepSpace : Colors.white70,
          radius: 17,
          child: Text(
            '#$rank',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
        title: Text(
          '${match.dream.yearDisplay} · %${match.matchPercent.toStringAsFixed(0)} örtüşme',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
        subtitle: Text(
          match.dream.textTr,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11.5, color: CosmicTheme.mutedText),
        ),
        trailing: const Icon(Icons.chevron_right, size: 18),
      ),
    );
  }
}
