import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/cohort_flags.dart';
import '../../core/theme/cosmic_theme.dart';
import '../../data/models/dream_models.dart';
import '../../galaxy_3d/galaxy_controller.dart';
import '../twin_result/twin_result_screen.dart';

/// Ekran 3 — Sabah Rüyası Yazma Ekranı.
///
/// Analiz tamamlandığında `TwinResultScreen` açılır; kullanıcı "3B Galakside
/// Işını Göster" dediğinde bu ekran üstteki galaksi ekranına
/// `TwinFocusPayload` döndürür.
class DreamInputScreen extends ConsumerStatefulWidget {
  const DreamInputScreen({super.key});

  @override
  ConsumerState<DreamInputScreen> createState() => _DreamInputScreenState();
}

class _DreamInputScreenState extends ConsumerState<DreamInputScreen> {
  final _titleCtrl = TextEditingController();
  final _textCtrl = TextEditingController();
  bool _useActiveFilter = false;
  bool _autoSave = true;
  bool _isAnalyzing = false;

  static const List<Map<String, String>> _inspirationPrompts = [
    {
      'label': 'Uçuş & Köprü',
      'title': 'Köprüden Gökyüzüne',
      'text':
          'Çok yüksek bir köprünün ortasındaydım, rüzgar esiyordu. Korkmak yerine kollarımı açtım ve bulutların üzerinde uçmaya başladım.',
    },
    {
      'label': 'Üniversite Sınavı',
      'title': 'Geç Kaldığım Sınav',
      'text':
          'Üniversite sınav salonuna geç kalmıştım. Kalemimi bulamıyordum ve kağıttaki sorular sürekli değişiyordu.',
    },
    {
      'label': 'Gizli Oda',
      'title': 'Bodrumdaki Piyano',
      'text':
          'Eski çocukluk evimizin bodrumunda kilitli bir kapı açtım. İçeride güneş alan gizli bir oda ve eski bir piyano vardı.',
    },
    {
      'label': 'Okyanus Dalgaları',
      'title': 'Ilık Deniz',
      'text':
          'Karanlık sahilde yürürken dev okyanus dalgaları yükseldi ama su ılıktı ve suyun altında rahatça nefes alabildim.',
    },
  ];

  @override
  void dispose() {
    _titleCtrl.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  int get _wordCount {
    final t = _textCtrl.text.trim();
    if (t.isEmpty) return 0;
    return t.split(RegExp(r'\s+')).length;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(atlasControllerProvider);
    final filterDesc =
        '${state.filter.minYear}–${state.filter.maxYear} · ${CohortFlags.describeFlags(state.filter.cohortMask)}';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sabah Rüyası'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Uyanır uyanmaz hatırladığın imgeleri, duyguları ve sesleri yaz. Rüyan cihazından dışarı çıkmadan analiz edilir.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: CosmicTheme.mutedText,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Kısa başlık (isteğe bağlı)',
                        prefixIcon: Icon(Icons.title, size: 18),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _textCtrl,
                      maxLines: 8,
                      minLines: 6,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText:
                            'Rüyamda kendimi nerede buldum, kimler vardı, ne hissettim...',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (_textCtrl.text.isNotEmpty)
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              _titleCtrl.clear();
                              _textCtrl.clear();
                              setState(() {});
                            },
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.clear_all,
                                    size: 14,
                                    color: CosmicTheme.mutedText,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Temizle',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: CosmicTheme.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        const Spacer(),
                        Text(
                          '$_wordCount kelime',
                          style: const TextStyle(
                            fontSize: 11,
                            color: CosmicTheme.mutedText,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'İlham için dokun:',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: CosmicTheme.mutedText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final p in _inspirationPrompts)
                          ActionChip(
                            label: Text(p['label']!),
                            onPressed: () {
                              setState(() {
                                _titleCtrl.text = p['title']!;
                                _textCtrl.text = p['text']!;
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Arama Kapsamı',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ChoiceChip(
                                  showCheckmark: false,
                                  label: const Text('Tüm Arşiv (1900–2020)'),
                                  selected: !_useActiveFilter,
                                  onSelected: (_) =>
                                      setState(() => _useActiveFilter = false),
                                ),
                                ChoiceChip(
                                  showCheckmark: false,
                                  label: const Text('Aktif Galaksi Filtresi'),
                                  selected: _useActiveFilter,
                                  onSelected: (_) =>
                                      setState(() => _useActiveFilter = true),
                                ),
                              ],
                            ),
                            if (_useActiveFilter) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Filtre: $filterDesc',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: CosmicTheme.cosmicCyan,
                                ),
                              ),
                            ],
                            const Divider(height: 22, color: Colors.white12),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              activeThumbColor: CosmicTheme.starGold,
                              title: const Text(
                                'Günlüğüme Otomatik Kaydet',
                                style: TextStyle(fontSize: 13.5),
                              ),
                              subtitle: const Text(
                                'Rüyan 3B Kişisel Takımyıldızına eklenir.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: CosmicTheme.mutedText,
                                ),
                              ),
                              value: _autoSave,
                              onChanged: (v) => setState(() => _autoSave = v),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CosmicTheme.starGold,
                    foregroundColor: CosmicTheme.deepSpace,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: _isAnalyzing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: CosmicTheme.deepSpace,
                          ),
                        )
                      : const Icon(Icons.auto_awesome),
                  label: Text(
                    _isAnalyzing
                        ? 'Semantik İkiz Aranıyor...'
                        : 'Tarihsel Rüya İkizimi Bul',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  onPressed: _isAnalyzing || _wordCount == 0
                      ? null
                      : () => _submitDream(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitDream(BuildContext context) async {
    final dreamText = _textCtrl.text.trim();
    if (dreamText.isEmpty) return;

    setState(() => _isAnalyzing = true);
    final notifier = ref.read(atlasControllerProvider.notifier);
    final res = await notifier.analyzeDream(
      dreamText,
      useActiveFilter: _useActiveFilter,
    );

    if (!mounted) return;
    setState(() => _isAnalyzing = false);

    if (res == null || res.bestMatch == null) {
      ScaffoldMessenger.of(this.context).showSnackBar(
        const SnackBar(
          content: Text(
            'Aktif filtrede eşleşen rüya bulunamadı. Tüm Arşiv seçeneğini deneyin.',
          ),
        ),
      );
      return;
    }

    if (_autoSave) {
      await notifier.saveAnalysisToJournal(
        analysis: res,
        title: _titleCtrl.text,
      );
    }

    if (!mounted) return;
    final focus = await Navigator.of(this.context).push<TwinFocusPayload>(
      MaterialPageRoute(
        builder: (_) => TwinResultScreen(
          analysis: res,
          initiallySaved: _autoSave,
          entryTitle: _titleCtrl.text.trim(),
        ),
      ),
    );
    if (focus != null && mounted) {
      Navigator.of(this.context).pop(focus);
    }
  }
}

class TwinFocusPayload {
  const TwinFocusPayload({
    required this.inference,
    required this.match,
  });

  final DreamInferenceOutput inference;
  final TwinMatchResult match;
}
