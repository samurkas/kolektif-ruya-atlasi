import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/cosmic_theme.dart';
import '../../core/utils/tr_format.dart';
import '../../galaxy_3d/galaxy_controller.dart';

/// Ekran 1 — Kozmos Kurulum, Paket Yönetimi ve %100 Cihaz İçi Gizlilik Ekranı.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({
    super.key,
    this.isModalSettings = false,
  });

  final bool isModalSettings;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _urlCtrl = TextEditingController();

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(atlasControllerProvider);
    final notifier = ref.read(atlasControllerProvider.notifier);
    final status = state.bundleStatus;

    return Scaffold(
      appBar: widget.isModalSettings
          ? AppBar(
              title: const Text('Kozmos Paketi & Gizlilik'),
            )
          : null,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.45),
            radius: 1.15,
            colors: [
              Color(0xFF1A2247),
              CosmicTheme.deepSpace,
            ],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!widget.isModalSettings) ...[
                  const SizedBox(height: 16),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(
                          color: CosmicTheme.starGold.withValues(alpha: 0.65),
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: CosmicTheme.starGold.withValues(alpha: 0.25),
                            blurRadius: 30,
                            spreadRadius: 3,
                          ),
                          BoxShadow(
                            color: CosmicTheme.cosmicCyan.withValues(alpha: 0.16),
                            blurRadius: 42,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(26),
                        child: Image.asset(
                          'assets/images/app_logo.png',
                          width: 108,
                          height: 108,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Dream Bank',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: CosmicTheme.starGold.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: CosmicTheme.starGold.withValues(alpha: 0.65),
                        ),
                      ),
                      child: const Text(
                        'RÜYA İKİZİNİ BUL · 3B KOZMOS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                          color: CosmicTheme.starGold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Sabah gördüğün rüya, 1964\'te yaşamış birinin rüyasıyla %91 örtüşüyor olabilir. 1900\'den günümüze ${formatTrInt(status?.dreamCount ?? 29937)} gerçek insan rüyasını 3B uzayda keşfet.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: CosmicTheme.mutedText,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: const [
                      _CuriosityPill(
                        icon: Icons.auto_awesome,
                        label: 'Tarihsel Rüya İkizi',
                      ),
                      _CuriosityPill(
                        icon: Icons.public,
                        label: '3B Kozmos',
                      ),
                      _CuriosityPill(
                        icon: Icons.lock_outline,
                        label: '%100 Çevrimdışı',
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                ],

                // Gizlilik güvencesi rozeti
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: CosmicTheme.cosmicCyan.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: CosmicTheme.cosmicCyan.withValues(alpha: 0.35),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        color: CosmicTheme.cosmicCyan,
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '%100 Cihaz İçi Yapay Zeka · Rüyalarınız asla telefonunuzdan dışarı çıkmaz. Tüm analiz ve günlük yalnızca cihazınızda saklanır.',
                          style: TextStyle(fontSize: 12, height: 1.38),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Aktif arşiv bilgisi
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              status?.isDemoSeed == false
                                  ? Icons.check_circle
                                  : Icons.blur_on,
                              color: status?.isDemoSeed == false
                                  ? Colors.greenAccent
                                  : CosmicTheme.starGold,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Aktif Kozmos Durumu',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _StatusLine(
                          label: 'Yüklü Gerçek Rüya Sayısı',
                          value: '${formatTrInt(status?.dreamCount ?? 0)} rüya',
                        ),
                        _StatusLine(
                          label: 'Yapay Zeka Motoru',
                          value: status?.hasOnnxModels == true
                              ? 'Çevrimdışı Yapay Zeka'
                              : 'Hazırlanıyor',
                        ),
                        _StatusLine(
                          label: 'Arşiv Sürümü',
                          value: status?.version ?? '-',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Ana başlama butonu
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CosmicTheme.starGold,
                    foregroundColor: CosmicTheme.deepSpace,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.explore),
                  label: Text(
                    widget.isModalSettings
                        ? 'Galaksiye Dön'
                        : 'Rüya İkizini Keşfet',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  onPressed: state.isBusy
                      ? null
                      : () async {
                          await notifier.markOnboardingComplete();
                          if (widget.isModalSettings && context.mounted) {
                            Navigator.of(context).pop();
                          }
                        },
                ),
                const SizedBox(height: 14),

                if (state.statusMessage != null || state.isBusy) ...[
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: CosmicTheme.starGold,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          state.statusMessage ?? 'İşleniyor...',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                if (state.errorMessage != null) ...[
                  Text(
                    state.errorMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                // Gelişmiş harici paket güncelleme (yalnızca Ayarlar içinde gösterilir)
                if (widget.isModalSettings) ...[
                  Card(
                    child: ExpansionTile(
                      initiallyExpanded: false,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      collapsedShape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      title: const Text(
                        'Gelişmiş: Harici Paket Güncelleme',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Özel .tar.gz paketi veya URL yüklemek isterseniz açın',
                        style: TextStyle(
                          fontSize: 11,
                          color: CosmicTheme.mutedText,
                        ),
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      children: [
                        OutlinedButton.icon(
                          icon: const Icon(Icons.folder_open),
                          label: const Text('Telefondan .tar.gz Seç'),
                          onPressed: state.isBusy
                              ? null
                              : () async {
                                  final picked = await FilePicker.pickFile(
                                    dialogTitle:
                                        'dream_atlas_mobile_bundle_v1.tar.gz seçin',
                                    type: FileType.custom,
                                    allowedExtensions: ['gz', 'tgz'],
                                  );
                                  if (picked?.path == null) return;
                                  await notifier.importBundleTarGz(picked!.path!);
                                },
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _urlCtrl,
                          decoration: const InputDecoration(
                            hintText:
                                'https://.../dream_atlas_mobile_bundle_v1.tar.gz',
                          ),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.cloud_download_outlined),
                          label: const Text('URL\'den İndir ve Doğrula'),
                          onPressed: state.isBusy
                              ? null
                              : () async {
                                  final url = _urlCtrl.text.trim();
                                  if (url.isEmpty) return;
                                  await notifier.downloadBundleUrl(url);
                                },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Divider(color: Colors.white12),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                    ),
                    icon: const Icon(Icons.delete_forever_outlined),
                    label: Text(
                      'Kişisel Rüya Günlüğümü Temizle (${state.journalEntries.length} kayıt)',
                    ),
                    onPressed: state.journalEntries.isEmpty
                        ? null
                        : () => _confirmClearJournal(context, notifier),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmClearJournal(
    BuildContext context,
    AtlasController notifier,
  ) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: CosmicTheme.nebulaSurface,
        title: const Text('Tüm Günlük Kayıtları Silinsin mi?'),
        content: const Text(
          'Cihazınızda saklanan tüm kişisel rüya kayıtları ve takımyıldızı noktaları kalıcı olarak silinecek. Bu işlem geri alınamaz.',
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
            child: const Text('Kalıcı Olarak Sil'),
          ),
        ],
      ),
    );
    if (approved == true) {
      await notifier.clearAllLocalData();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Yerel rüya günlüğü temizlendi.')),
        );
      }
    }
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: const TextStyle(
                color: CosmicTheme.mutedText,
                fontSize: 12.5,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 5,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CuriosityPill extends StatelessWidget {
  const _CuriosityPill({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: CosmicTheme.nebulaPurple.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CosmicTheme.borderGlass),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: CosmicTheme.cosmicCyan),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
