import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cosmic_theme.dart';
import '../../../core/utils/tr_format.dart';
import '../../../data/models/dream_models.dart';

/// Sosyal medyada paylaşılmaya hazır 4:5 kozmik "Rüya İkizi Kartı" widget'ı.
class DreamTwinShareCard extends StatelessWidget {
  const DreamTwinShareCard({
    super.key,
    required this.match,
    required this.topicTitle,
    required this.dominantEmotionLabel,
    this.showEnglish = false,
  });

  final TwinMatchResult match;
  final String topicTitle;
  final String dominantEmotionLabel;
  final bool showEnglish;

  @override
  Widget build(BuildContext context) {
    final dream = match.dream;
    final excerpt = (showEnglish ? dream.textEn : dream.textTr).trim();
    final pct = match.matchPercent.toStringAsFixed(0);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF151C3D),
              Color(0xFF0A0F24),
              Color(0xFF060814),
            ],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: CosmicTheme.starGold.withValues(alpha: 0.65),
            width: 1.6,
          ),
          boxShadow: [
            BoxShadow(
              color: CosmicTheme.starGold.withValues(alpha: 0.16),
              blurRadius: 24,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Üst Marka Şeridi
              Row(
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
                  const Expanded(
                    child: Text(
                      'DREAM BANK',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: CosmicTheme.starGold.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: CosmicTheme.starGold.withValues(alpha: 0.65),
                      ),
                    ),
                    child: const Text(
                      'RÜYA İKİZİNİ BUL',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: CosmicTheme.starGold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Altın Yüzde Halkası
              Center(
                child: Container(
                  width: 86,
                  height: 86,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: CosmicTheme.deepSpace.withValues(alpha: 0.85),
                    border: Border.all(
                      color: CosmicTheme.starGold,
                      width: 2.8,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: CosmicTheme.starGold.withValues(alpha: 0.25),
                        blurRadius: 18,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      '%$pct',
                      style: const TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                        color: CosmicTheme.starGold,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Manşet
              Text(
                'Rüyam, ${lowercaseLeadWordTr(dream.personaSentenceTr)} rüyasıyla %$pct örtüştü!',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  height: 1.32,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 12),

              // Alıntı Kutusu
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color:
                                CosmicTheme.cosmicCyan.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            dream.yearDisplay,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: CosmicTheme.cosmicCyan,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            topicTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: CosmicTheme.cosmicCyan,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '"$excerpt"',
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.2,
                        fontStyle: FontStyle.italic,
                        height: 1.42,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Baskın Duygu & Alt Bilgi
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: CosmicTheme.softViolet.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Baskın Duygu: $dominantEmotionLabel',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1, color: Colors.white12),
              const SizedBox(height: 9),
              const Text(
                '29.937 Gerçek İnsan Rüyası · 1900–2016 · %100 Çevrimdışı',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10,
                  color: CosmicTheme.mutedText,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
