import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/cohort_flags.dart';
import '../../core/theme/cosmic_theme.dart';
import '../../core/utils/dream_engagement.dart';
import '../../data/models/dream_models.dart';
import '../../galaxy_3d/galaxy_controller.dart';

/// Ekran 5 — Kişisel Rüya Günlüğüm & Takımyıldızı İstatistikleri.
class PersonalJournalScreen extends ConsumerStatefulWidget {
  const PersonalJournalScreen({super.key});

  @override
  ConsumerState<PersonalJournalScreen> createState() =>
      _PersonalJournalScreenState();
}

class _PersonalJournalScreenState extends ConsumerState<PersonalJournalScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(atlasControllerProvider);
    final notifier = ref.read(atlasControllerProvider.notifier);
    final query = _searchCtrl.text.trim().toLowerCase();

    final filtered = state.journalEntries.where((e) {
      if (query.isEmpty) return true;
      return e.title.toLowerCase().contains(query) ||
          e.dreamText.toLowerCase().contains(query);
    }).toList();

    final avgMatch = state.journalEntries.isEmpty
        ? 0.0
        : state.journalEntries
                .map((e) => e.matchPercent)
                .reduce((a, b) => a + b) /
            state.journalEntries.length;

    // Arketip sıklığı
    final topicCounts = <int, int>{};
    for (final e in state.journalEntries) {
      topicCounts[e.topicId] = (topicCounts[e.topicId] ?? 0) + 1;
    }
    final sortedTopics = topicCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topTopicTitle = sortedTopics.isEmpty
        ? '—'
        : (state.topicForId(sortedTopics.first.key)?.titleTr ?? '—');

    // Ortalama duygular
    final emoAvg = <String, double>{};
    if (state.journalEntries.isNotEmpty) {
      for (final k in EmotionAxes.keys) {
        var sum = 0.0;
        for (final e in state.journalEntries) {
          sum += e.emotions[k] ?? 0.0;
        }
        emoAvg[k] = (sum / state.journalEntries.length).clamp(0.0, 1.0);
      }
    }
    String topEmo = '—';
    var topEmoVal = -1.0;
    for (final entry in emoAvg.entries) {
      if (entry.value > topEmoVal) {
        topEmoVal = entry.value;
        topEmo = EmotionAxes.labelsTr[entry.key] ?? entry.key;
      }
    }

    final rank = computeExplorerRank(
      dreamCount: state.journalEntries.length,
      uniqueTopicCount: topicCounts.length,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kişisel Rüya Günlüğüm'),
        actions: [
          if (state.journalEntries.isNotEmpty)
            IconButton(
              tooltip: '3B Galakside Takımyıldızımı Göster',
              icon: const Icon(Icons.auto_graph, color: CosmicTheme.cosmicCyan),
              onPressed: () {
                notifier.updateFilter(
                  state.filter.copyWith(personalConstellationOnly: true),
                );
                Navigator.of(context).pop();
              },
            ),
        ],
      ),
      body: SafeArea(
        child: state.journalEntries.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(
                        Icons.nights_stay_outlined,
                        size: 56,
                        color: CosmicTheme.mutedText,
                      ),
                      SizedBox(height: 12),
                      Text(
                        'Dream Bank Takımyıldızın Boş',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Ana ekrandaki "Rüyamı Haritala" butonundan ilk sabah rüyanı yaz; "Yıldız Yolcusu" rozetini aç ve 3B uzayda kendi takımyıldızını başlat.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: CosmicTheme.mutedText,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  _ExplorerRankCard(rank: rank),
                  const SizedBox(height: 12),
                  // Özet istatistik kartları
                  Row(
                    children: [
                      Expanded(
                        child: _StatCard(
                          label: 'Toplam Rüya',
                          value: '${state.journalEntries.length}',
                          color: CosmicTheme.starGold,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _StatCard(
                          label: 'Ort. Örtüşme',
                          value: '%${avgMatch.toStringAsFixed(0)}',
                          color: CosmicTheme.cosmicCyan,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _StatCard(
                          label: 'Baskın Arketip',
                          value: topTopicTitle,
                          color: CosmicTheme.softViolet,
                          smallText: true,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _StatCard(
                          label: 'Baskın Duygu',
                          value: topEmo,
                          color: Colors.amberAccent,
                          smallText: true,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor:
                          CosmicTheme.cosmicCyan.withValues(alpha: 0.18),
                      foregroundColor: CosmicTheme.cosmicCyan,
                      side: const BorderSide(color: CosmicTheme.cosmicCyan),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    icon: const Icon(Icons.auto_graph),
                    label: const Text(
                      'Galakside Sadece Takımyıldızımı Göster',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    onPressed: () {
                      notifier.updateFilter(
                        state.filter.copyWith(personalConstellationOnly: true),
                      );
                      Navigator.of(context).pop();
                    },
                  ),
                  const SizedBox(height: 14),

                  // Ortalama Duygu Profili
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Ortalama Duygu Dağılımın',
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
                                        '%${((emoAvg[k] ?? 0) * 100).round()}',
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
                                      value: emoAvg[k] ?? 0,
                                      minHeight: 6,
                                      backgroundColor: Colors.white10,
                                      color: CosmicTheme.starGold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // Tekrarlayan Arketipler
                  if (sortedTopics.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Tekrarlayan Arketiplerin',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            for (final item in sortedTopics.take(4))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 7),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            state.topicForId(item.key)?.titleTr ??
                                                'Arketip #${item.key}',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        Text(
                                          '${item.value} rüya',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: CosmicTheme.cosmicCyan,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: item.value /
                                            state.journalEntries.length,
                                        minHeight: 6,
                                        backgroundColor: Colors.white10,
                                        color: CosmicTheme.softViolet,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Günlüğünde ara...',
                      prefixIcon: Icon(Icons.search, size: 19),
                    ),
                  ),
                  const SizedBox(height: 12),

                  for (final entry in filtered)
                    _JournalEntryCard(
                      entry: entry,
                      topicTitle:
                          state.topicForId(entry.topicId)?.titleTr ?? 'Rüya',
                      onTap: () => _openEntryDetailSheet(
                        context,
                        entry,
                        state.topicForId(entry.topicId)?.titleTr ?? 'Rüya',
                      ),
                      onDelete: entry.id == null
                          ? null
                          : () => _confirmDeleteEntry(context, notifier, entry),
                    ),
                ],
              ),
      ),
    );
  }

  Future<void> _confirmDeleteEntry(
    BuildContext context,
    AtlasController notifier,
    JournalEntry entry,
  ) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: CosmicTheme.nebulaSurface,
        title: const Text('Rüya Kaydı Silinsin mi?'),
        content: Text(
          '"${entry.title}" rüyası kişisel günlüğünüzden ve Takımyıldızınızdan kalıcı olarak silinecek.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Vazgeç'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (approved == true && entry.id != null) {
      await notifier.deleteJournalEntry(entry.id!);
    }
  }

  Future<void> _openEntryDetailSheet(
    BuildContext context,
    JournalEntry entry,
    String topicTitle,
  ) async {
    final d = entry.createdAt;
    final dateStr =
        '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

    final goTwin = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CosmicTheme.nebulaSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.82,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '$dateStr · $topicTitle',
                    style: const TextStyle(
                      fontSize: 12,
                      color: CosmicTheme.cosmicCyan,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    entry.title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    entry.dreamText,
                    style: const TextStyle(fontSize: 14, height: 1.5),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: CosmicTheme.starGold.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Tarihsel İkiz Örtüşmesi: %${entry.matchPercent.toStringAsFixed(0)}',
                          style: const TextStyle(
                            color: CosmicTheme.starGold,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CosmicTheme.starGold,
                      foregroundColor: CosmicTheme.deepSpace,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text(
                      'Tarihsel İkiz Yıldızına Git',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    onPressed: () => Navigator.of(ctx).pop(true),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (goTwin == true && context.mounted) {
      Navigator.of(context).pop(entry.bestTwinDreamId);
    }
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
    this.smallText = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool smallText;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: CosmicTheme.mutedText,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: smallText ? 13.5 : 22,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExplorerRankCard extends StatelessWidget {
  const _ExplorerRankCard({required this.rank});

  final ExplorerRank rank;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            CosmicTheme.starGold.withValues(alpha: 0.18),
            CosmicTheme.nebulaPurple.withValues(alpha: 0.90),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: CosmicTheme.starGold.withValues(alpha: 0.55),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.workspace_premium,
                color: CosmicTheme.starGold,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Keşif Rütben',
                      style: TextStyle(
                        fontSize: 11,
                        color: CosmicTheme.mutedText,
                      ),
                    ),
                    Text(
                      rank.titleTr,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: CosmicTheme.starGold.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: CosmicTheme.starGold),
                ),
                child: Text(
                  rank.badgeLabel,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: CosmicTheme.starGold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: rank.progress,
              minHeight: 7,
              backgroundColor: Colors.white12,
              color: CosmicTheme.starGold,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  rank.subtitleTr,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: CosmicTheme.mutedText,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${rank.uniqueTopicCount} arketip',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: CosmicTheme.cosmicCyan,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _JournalEntryCard extends StatelessWidget {
  const _JournalEntryCard({
    required this.entry,
    required this.topicTitle,
    required this.onTap,
    this.onDelete,
  });

  final JournalEntry entry;
  final String topicTitle;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final d = entry.createdAt;
    final dateStr =
        '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: CosmicTheme.starGold.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '%${entry.matchPercent.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: CosmicTheme.starGold,
                      ),
                    ),
                  ),
                  if (onDelete != null)
                    IconButton(
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: CosmicTheme.mutedText,
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: onDelete,
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                entry.dreamText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5, height: 1.38),
              ),
              const SizedBox(height: 8),
              Text(
                '$dateStr · $topicTitle',
                style: const TextStyle(
                  fontSize: 11,
                  color: CosmicTheme.cosmicCyan,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
