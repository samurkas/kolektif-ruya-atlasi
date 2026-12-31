import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/constants/cohort_flags.dart';
import '../../core/theme/cosmic_theme.dart';
import '../../data/models/dream_models.dart';
import '../../galaxy_3d/galaxy_bridge.dart';
import '../../galaxy_3d/galaxy_controller.dart';
import '../dream_input/dream_input_screen.dart';
import '../onboarding/onboarding_screen.dart';
import '../personal_journal/personal_journal_screen.dart';

class AtlasGalaxyScreen extends ConsumerStatefulWidget {
  const AtlasGalaxyScreen({super.key});

  @override
  ConsumerState<AtlasGalaxyScreen> createState() => _AtlasGalaxyScreenState();
}

class _AtlasGalaxyScreenState extends ConsumerState<AtlasGalaxyScreen> {
  late final GalaxyBridge _bridge;
  bool _galaxyUploaded = false;
  bool _showEnglish = false;

  @override
  void initState() {
    super.initState();
    _bridge = GalaxyBridge(
      onViewerReady: _tryUploadGalaxyData,
      onStarTapped: (dreamId) {
        ref.read(atlasControllerProvider.notifier).selectDreamById(dreamId);
      },
    );
  }

  Future<void> _tryUploadGalaxyData() async {
    final state = ref.read(atlasControllerProvider);
    final controller = ref.read(atlasControllerProvider.notifier);
    final drmg = controller.drmgBytes;
    if (!_bridge.isReady || drmg == null || state.isInitializing) return;
    _galaxyUploaded = true;
    await _bridge.loadBinaryGalaxy(drmg, state.topics);
    await _bridge.applyFilter(state.filter);
    await _bridge.setPersonalConstellation(state.journalEntries);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(atlasControllerProvider);
    final notifier = ref.read(atlasControllerProvider.notifier);

    ref.listen<AtlasRuntimeState>(atlasControllerProvider, (prev, next) {
      if (prev?.bundleStatus?.bundleDir != next.bundleStatus?.bundleDir ||
          prev?.bundleStatus?.dreamCount != next.bundleStatus?.dreamCount ||
          (!next.isInitializing && !_galaxyUploaded)) {
        _tryUploadGalaxyData();
      }
      if (prev?.filter != next.filter && _bridge.isReady) {
        _bridge.applyFilter(next.filter);
      }
      if (prev?.journalEntries.length != next.journalEntries.length &&
          _bridge.isReady) {
        _bridge.setPersonalConstellation(next.journalEntries);
      }
    });

    final status = state.bundleStatus;

    return Scaffold(
      body: Stack(
        children: [
          // 1. Tam ekran 3B Three.js WebGL Galaksi Sahnesi
          Positioned.fill(
            child: WebViewWidget(controller: _bridge.controller),
          ),

          // 2. Üst Kontrol & Arşiv Durum Barı
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _GlassPanel(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.asset(
                                  'assets/images/app_logo.png',
                                  width: 28,
                                  height: 28,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Kolektif Rüya Atlası',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Text(
                                      status == null
                                          ? 'Kozmos yükleniyor...'
                                          : '${status.dreamCount} Rüya · ${status.hasOnnxModels ? "Cihaz İçi ONNX" : "Demo"}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: CosmicTheme.mutedText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      _IconCircleBtn(
                        tooltip: 'Rastgele Tarihsel Rüya Keşfet',
                        icon: Icons.auto_fix_high,
                        onTap: () => _pickRandomDream(notifier),
                      ),
                      const SizedBox(width: 5),
                      _IconCircleBtn(
                        tooltip: 'Kişisel Rüya Günlüğüm',
                        icon: Icons.auto_stories_outlined,
                        onTap: () => _openJournal(context),
                      ),
                      const SizedBox(width: 5),
                      _IconCircleBtn(
                        tooltip: state.filter.colorByEra
                            ? 'Arketip Rengine Geç'
                            : 'Dönem Rengine Geç',
                        icon: state.filter.colorByEra
                            ? Icons.palette
                            : Icons.timeline,
                        active: state.filter.colorByEra,
                        onTap: () => notifier.updateFilter(
                          state.filter.copyWith(
                            colorByEra: !state.filter.colorByEra,
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      _IconCircleBtn(
                        tooltip: 'Kamerayı Sıfırla',
                        icon: Icons.center_focus_strong,
                        onTap: _bridge.resetCamera,
                      ),
                      const SizedBox(width: 5),
                      _IconCircleBtn(
                        tooltip: 'Kozmos Paketi & Gizlilik',
                        icon: Icons.settings_outlined,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const OnboardingScreen(
                                isModalSettings: true,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // 3. Kohort Filtre Çipleri
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final chip in CohortFlags.filterChips)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(chip.shortTr),
                              selected: !state.filter.personalConstellationOnly &&
                                  state.filter.cohortMask == chip.mask,
                              onSelected: (_) {
                                notifier.updateFilter(
                                  state.filter.copyWith(
                                    cohortMask: chip.mask,
                                    personalConstellationOnly: false,
                                  ),
                                );
                              },
                            ),
                          ),
                        ChoiceChip(
                          avatar: const Icon(
                            Icons.auto_graph,
                            size: 14,
                            color: CosmicTheme.cosmicCyan,
                          ),
                          label: Text(
                            'Takımyıldızım (${state.journalEntries.length})',
                          ),
                          selected: state.filter.personalConstellationOnly,
                          onSelected: (val) {
                            notifier.updateFilter(
                              state.filter.copyWith(
                                personalConstellationOnly: val,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 4. Alt Dönem Sürgüsü + Seçili Yıldız Önizleme Kartı
          Positioned(
            left: 12,
            right: 12,
            bottom: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.selectedDream != null)
                  _buildSelectedDreamCard(context, state, notifier),
                if (state.selectedDream != null) const SizedBox(height: 10),
                _GlassPanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Text(
                        '${state.filter.minYear}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: CosmicTheme.starGold,
                        ),
                      ),
                      Expanded(
                        child: RangeSlider(
                          min: 1910,
                          max: 2020,
                          divisions: 22,
                          values: RangeValues(
                            state.filter.minYear.toDouble().clamp(1910, 2020),
                            state.filter.maxYear.toDouble().clamp(1910, 2020),
                          ),
                          onChanged: (values) {
                            notifier.updateFilter(
                              state.filter.copyWith(
                                minYear: values.start.round(),
                                maxYear: values.end.round(),
                              ),
                            );
                          },
                        ),
                      ),
                      Text(
                        '${state.filter.maxYear}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: CosmicTheme.starGold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FloatingActionButton.extended(
                    backgroundColor: CosmicTheme.starGold,
                    foregroundColor: CosmicTheme.deepSpace,
                    icon: const Icon(Icons.edit_note),
                    label: const Text(
                      'Rüyamı Haritala',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    onPressed: state.isInitializing || state.isBusy
                        ? null
                        : () => _openDreamInput(context),
                  ),
                ),
              ],
            ),
          ),

          // 5. İşlem Göstergesi
          if (state.isInitializing || state.isBusy)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black54,
                child: Center(
                  child: _GlassPanel(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(
                          color: CosmicTheme.starGold,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          state.statusMessage ?? 'Lütfen bekleyin...',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // 6. Hata Şeridi
          if (state.errorMessage != null)
            Positioned(
              left: 16,
              right: 16,
              top: 132,
              child: _GlassPanel(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: Colors.redAccent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.errorMessage!,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSelectedDreamCard(
    BuildContext context,
    AtlasRuntimeState state,
    AtlasController notifier,
  ) {
    final dream = state.selectedDream!;
    final topic = state.topicForId(dream.topicId);
    final matchPct = state.lastAnalysis?.bestMatch?.dream.id == dream.id
        ? state.lastAnalysis!.bestMatch!.matchPercent
        : null;

    return _GlassPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (matchPct != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    color: CosmicTheme.starGold.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: CosmicTheme.starGold),
                  ),
                  child: Text(
                    '%${matchPct.toStringAsFixed(0)} Örtüşme',
                    style: const TextStyle(
                      color: CosmicTheme.starGold,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
              Expanded(
                child: Text(
                  '${dream.yearDisplay} · ${topic?.titleTr ?? "Rüya Arketipi"}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: CosmicTheme.cosmicCyan,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _showEnglish = !_showEnglish),
                child: Text(
                  _showEnglish ? 'TR' : 'EN',
                  style: const TextStyle(
                    color: CosmicTheme.starGold,
                    fontSize: 11,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: notifier.clearSelectedDream,
              ),
            ],
          ),
          Text(
            '${dream.personaSentenceTr} rüyası',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _showEnglish ? dream.textEn : dream.textTr,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, height: 1.38),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: dream.symbols
                      .take(3)
                      .map(
                        (s) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white10,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '#$s',
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: CosmicTheme.mutedText,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: CosmicTheme.starGold,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.open_in_full, size: 14),
                label: const Text(
                  'Tamamını Oku',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
                onPressed: () => _openDreamDetailSheet(context, dream, topic),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickRandomDream(AtlasController notifier) async {
    final dream = await notifier.pickRandomDream();
    if (dream == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Bu filtre aralığında yıldız bulunamadı.'),
          ),
        );
      }
      return;
    }
    if (_bridge.isReady) {
      await _bridge.focusStar(dream.x, dream.y, dream.z);
    }
  }

  Future<void> _openDreamDetailSheet(
    BuildContext context,
    DreamRecord dream,
    TopicArchetype? topic,
  ) async {
    var showEn = _showEnglish;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CosmicTheme.nebulaSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return DraggableScrollableSheet(
              initialChildSize: 0.68,
              maxChildSize: 0.9,
              minChildSize: 0.45,
              expand: false,
              builder: (_, scrollCtrl) {
                return ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${dream.yearDisplay} · ${topic?.titleTr ?? "Arketip"}',
                            style: const TextStyle(
                              color: CosmicTheme.cosmicCyan,
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        ChoiceChip(
                          label: const Text('TR'),
                          selected: !showEn,
                          onSelected: (_) => setModalState(() => showEn = false),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: const Text('EN'),
                          selected: showEn,
                          onSelected: (_) => setModalState(() => showEn = true),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${dream.personaSentenceTr} rüyası',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      showEn ? dream.textEn : dream.textTr,
                      style: const TextStyle(fontSize: 14, height: 1.5),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: CosmicTheme.deepSpace.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        dream.historicalBioTr,
                        style: const TextStyle(
                          fontSize: 12,
                          color: CosmicTheme.mutedText,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      '5 Eksenli Duygu Profili',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final k in EmotionAxes.keys)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    EmotionAxes.labelsTr[k] ?? k,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                ),
                                Text(
                                  '%${((dream.emotions[k] ?? 0) * 100).round()}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: CosmicTheme.starGold,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: (dream.emotions[k] ?? 0).clamp(0.0, 1.0),
                                minHeight: 6,
                                backgroundColor: Colors.white10,
                                color: CosmicTheme.cosmicCyan,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _openDreamInput(BuildContext context) async {
    final focus = await Navigator.of(context).push<TwinFocusPayload>(
      MaterialPageRoute(
        builder: (_) => const DreamInputScreen(),
      ),
    );
    if (focus != null && _bridge.isReady) {
      await ref
          .read(atlasControllerProvider.notifier)
          .selectDreamById(focus.match.dream.id);
      await _bridge.showTwinConnection(
        userPos: [focus.inference.x, focus.inference.y, focus.inference.z],
        twinPos: [focus.match.dream.x, focus.match.dream.y, focus.match.dream.z],
      );
    }
  }

  Future<void> _openJournal(BuildContext context) async {
    final twinDreamId = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => const PersonalJournalScreen(),
      ),
    );
    if (twinDreamId != null) {
      final rec = await ref
          .read(atlasControllerProvider.notifier)
          .selectDreamById(twinDreamId);
      if (rec != null && _bridge.isReady) {
        await _bridge.focusStar(rec.x, rec.y, rec.z);
      }
    }
  }
}

class _GlassPanel extends StatelessWidget {
  const _GlassPanel({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: CosmicTheme.nebulaPurple.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CosmicTheme.borderGlass),
      ),
      child: child,
    );
  }
}

class _IconCircleBtn extends StatelessWidget {
  const _IconCircleBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: active
                ? CosmicTheme.starGold.withValues(alpha: 0.25)
                : CosmicTheme.nebulaPurple.withValues(alpha: 0.78),
            shape: BoxShape.circle,
            border: Border.all(
              color: active ? CosmicTheme.starGold : CosmicTheme.borderGlass,
            ),
          ),
          child: Icon(
            icon,
            size: 17,
            color: active ? CosmicTheme.starGold : Colors.white,
          ),
        ),
      ),
    );
  }
}
