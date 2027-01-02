import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/constants/cohort_flags.dart';
import '../../core/theme/cosmic_theme.dart';
import '../../core/utils/tr_format.dart';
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
  bool _isUploading = false;
  bool _galaxyLoaded = false;
  String? _jsError;
  bool _showEnglish = false;

  @override
  void initState() {
    super.initState();
    _bridge = GalaxyBridge(
      onViewerReady: _tryUploadGalaxyData,
      onGalaxyLoaded: (_) {
        if (mounted) {
          setState(() {
            _galaxyLoaded = true;
            _jsError = null;
          });
        }
      },
      onError: (msg) {
        if (mounted) {
          setState(() => _jsError = msg);
        }
      },
      onStarTapped: (dreamId) {
        ref.read(atlasControllerProvider.notifier).selectDreamById(dreamId);
      },
    );
  }

  Future<void> _tryUploadGalaxyData() async {
    final state = ref.read(atlasControllerProvider);
    final controller = ref.read(atlasControllerProvider.notifier);
    final drmg = controller.drmgBytes;
    if (!_bridge.isReady ||
        drmg == null ||
        state.isInitializing ||
        _galaxyUploaded ||
        _isUploading) {
      return;
    }
    _isUploading = true;
    try {
      await _bridge.loadBinaryGalaxy(drmg, state.topics);
      _galaxyUploaded = true;
      await _bridge.applyFilter(state.filter);
      await _bridge.setPersonalConstellation(state.journalEntries);
    } finally {
      _isUploading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(atlasControllerProvider);
    final notifier = ref.read(atlasControllerProvider.notifier);

    ref.listen<AtlasRuntimeState>(atlasControllerProvider, (prev, next) {
      final bundleChanged =
          prev?.bundleStatus?.bundleDir != next.bundleStatus?.bundleDir ||
              prev?.bundleStatus?.dreamCount != next.bundleStatus?.dreamCount ||
              prev?.bundleStatus?.version != next.bundleStatus?.version;
      if (bundleChanged) {
        _galaxyUploaded = false;
      }
      if (bundleChanged || (!next.isInitializing && !_galaxyUploaded)) {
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
        fit: StackFit.expand,
        children: [
          // 1. Tam ekran 3B Three.js WebGL Galaksi Sahnesi
          Positioned.fill(
            child: WebViewWidget(controller: _bridge.controller),
          ),

          // 2. Üst Kontrol & Arşiv Durum Barı
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  Row(
                    children: [
                      Expanded(
                        child: _GlassPanel(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.asset(
                                  'assets/images/app_logo.png',
                                  width: 30,
                                  height: 30,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Dream Bank',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14.5,
                                        letterSpacing: -0.2,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      status == null
                                          ? 'Kozmos yükleniyor...'
                                          : !_galaxyLoaded
                                              ? '${formatTrInt(status.dreamCount)} Yıldız Hazırlanıyor...'
                                              : 'Rüya İkizini Bul · ${formatTrInt(status.dreamCount)} Rüya',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: CosmicTheme.cosmicCyan,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _IconCircleBtn(
                        tooltip: 'Kişisel Rüya Günlüğüm',
                        icon: Icons.auto_stories_outlined,
                        badgeCount: state.journalEntries.length,
                        onTap: () => _openJournal(context),
                      ),
                      const SizedBox(width: 8),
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
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final chip in CohortFlags.filterChips)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              showCheckmark: false,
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
                          showCheckmark: false,
                          avatar: const Icon(
                            Icons.auto_graph,
                            size: 15,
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
                  const SizedBox(height: 6),

                  // 3b. 3B Sahne Kontrol Hapları (Net etiketli, 360dp uyumlu)
                  Align(
                    alignment: Alignment.centerRight,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _MiniActionPill(
                            icon: Icons.wb_twilight,
                            label: 'Günün Rüyası',
                            active: true,
                            onTap: () => _pickDailyAndFly(notifier),
                          ),
                          const SizedBox(width: 6),
                          _MiniActionPill(
                            icon: Icons.shuffle,
                            label: 'Rastgele',
                            onTap: () => _pickRandomAndFly(notifier),
                          ),
                          const SizedBox(width: 6),
                          _MiniActionPill(
                            icon: state.filter.colorByEra
                                ? Icons.palette_outlined
                                : Icons.timeline,
                            label: state.filter.colorByEra
                                ? 'Arketip Rengi'
                                : 'Dönem Rengi',
                            active: state.filter.colorByEra,
                            onTap: () => notifier.updateFilter(
                              state.filter.copyWith(
                                colorByEra: !state.filter.colorByEra,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _MiniActionPill(
                            icon: Icons.center_focus_strong,
                            label: 'Sıfırla',
                            onTap: () {
                              notifier.clearSelectedDream();
                              _bridge.resetCamera();
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                ),
              ),
            ),
          ),

          // 4. Alt Dönem Sürgüsü + Seçili Yıldız Önizleme Kartı
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (state.selectedDream != null)
                    _buildSelectedDreamCard(state, notifier),
                  if (state.selectedDream != null) const SizedBox(height: 10),
                  _GlassPanel(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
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
                            min: 1900,
                            max: 2020,
                            divisions: 24,
                            values: RangeValues(
                              state.filter.minYear.toDouble().clamp(1900, 2020),
                              state.filter.maxYear.toDouble().clamp(1900, 2020),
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
          ),

          // 5. Yükleme / İşlem Göstergesi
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
          if (state.errorMessage != null || _jsError != null)
            Positioned(
              left: 16,
              right: 16,
              top: 158,
              child: _GlassPanel(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: Colors.redAccent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.errorMessage ?? _jsError!,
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
    AtlasRuntimeState state,
    AtlasController notifier,
  ) {
    final dream = state.selectedDream!;
    final topic = state.topicForId(dream.topicId);
    final matchPct = state.lastAnalysis?.bestMatch?.dream.id == dream.id
        ? state.lastAnalysis!.bestMatch!.matchPercent
        : null;
    final isDailyDream =
        matchPct == null && notifier.dailyDreamId == dream.id;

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
                )
              else if (isDailyDream)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    color: CosmicTheme.starGold.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: CosmicTheme.starGold),
                  ),
                  child: const Text(
                    'Günün Rüyası',
                    style: TextStyle(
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
              InkWell(
                onTap: () => setState(() => _showEnglish = !_showEnglish),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: CosmicTheme.starGold.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: CosmicTheme.starGold.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    _showEnglish ? 'TR' : 'EN',
                    style: const TextStyle(
                      color: CosmicTheme.starGold,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(Icons.close, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: notifier.clearSelectedDream,
              ),
            ],
          ),
          Text(
            '${capitalizeTr(dream.personaSentenceTr)} rüyası',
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

  Future<void> _pickDailyAndFly(AtlasController notifier) async {
    final dream = await notifier.pickDailyDream();
    if (dream == null) return;
    if (_bridge.isReady) {
      await _bridge.focusStar(dream.x, dream.y, dream.z);
    }
  }

  Future<void> _pickRandomAndFly(AtlasController notifier) async {
    final dream = await notifier.pickRandomDream();
    if (dream == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Aktif dönem/kohort filtresinde rüya bulunamadı.'),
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
    var sheetEnglish = _showEnglish;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CosmicTheme.nebulaSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return DraggableScrollableSheet(
              initialChildSize: 0.72,
              minChildSize: 0.45,
              maxChildSize: 0.92,
              expand: false,
              builder: (_, scrollCtrl) {
                return SafeArea(
                  top: false,
                  child: ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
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
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${dream.yearDisplay} · ${topic?.titleTr ?? "Arşiv Rüyası"}',
                              style: const TextStyle(
                                color: CosmicTheme.cosmicCyan,
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          ChoiceChip(
                            showCheckmark: false,
                            label: const Text('Türkçe'),
                            selected: !sheetEnglish,
                            onSelected: (_) =>
                                setSheetState(() => sheetEnglish = false),
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            showCheckmark: false,
                            label: const Text('EN'),
                            selected: sheetEnglish,
                            onSelected: (_) =>
                                setSheetState(() => sheetEnglish = true),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${capitalizeTr(dream.personaSentenceTr)} rüyası',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    const SizedBox(height: 12),
                    Text(
                      sheetEnglish ? dream.textEn : dream.textTr,
                      style: const TextStyle(fontSize: 14.5, height: 1.55),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: CosmicTheme.deepSpace.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(14),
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
                    const SizedBox(height: 16),
                    const Text(
                      '5 Eksenli Duygu Profili',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 10),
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
                                  '%${((dream.emotions[k] ?? 0.0) * 100).round()}',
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
                                value:
                                    (dream.emotions[k] ?? 0.0).clamp(0.0, 1.0),
                                minHeight: 6,
                                backgroundColor: Colors.white10,
                                color: CosmicTheme.cosmicCyan,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  ),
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
    this.badgeCount = 0,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: CosmicTheme.nebulaPurple.withValues(alpha: 0.82),
                  shape: BoxShape.circle,
                  border: Border.all(color: CosmicTheme.borderGlass),
                ),
                child: Icon(
                  icon,
                  size: 19,
                  color: Colors.white,
                ),
              ),
              if (badgeCount > 0)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: CosmicTheme.starGold,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      badgeCount > 99 ? '99+' : '$badgeCount',
                      style: const TextStyle(
                        color: CosmicTheme.deepSpace,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniActionPill extends StatelessWidget {
  const _MiniActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: active
                ? CosmicTheme.starGold.withValues(alpha: 0.24)
                : CosmicTheme.nebulaPurple.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: active ? CosmicTheme.starGold : CosmicTheme.borderGlass,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: active ? CosmicTheme.starGold : Colors.white,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: active ? CosmicTheme.starGold : Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
