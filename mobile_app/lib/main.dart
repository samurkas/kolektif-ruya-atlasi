import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/cosmic_theme.dart';
import 'features/atlas_galaxy/atlas_galaxy_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'galaxy_3d/galaxy_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: CosmicTheme.deepSpace,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(
    const ProviderScope(
      child: KolektifRuyaAtlasiApp(),
    ),
  );
}

class KolektifRuyaAtlasiApp extends ConsumerWidget {
  const KolektifRuyaAtlasiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(atlasControllerProvider);

    Widget home;
    if (state.isInitializing && state.bundleStatus == null) {
      final pct = (state.initProgress * 100).round().clamp(0, 100);
      home = Scaffold(
        backgroundColor: CosmicTheme.deepSpace,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.2),
              radius: 1.0,
              colors: [
                Color(0xFF172047),
                CosmicTheme.deepSpace,
              ],
            ),
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 36),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: CosmicTheme.starGold.withValues(alpha: 0.45),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: CosmicTheme.starGold.withValues(alpha: 0.18),
                          blurRadius: 28,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Image.asset(
                        'assets/images/app_logo.png',
                        width: 104,
                        height: 104,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'Dream Bank',
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Rüya İkizini Bul · 29.937 Tarihsel Rüya',
                    style: TextStyle(
                      fontSize: 12,
                      color: CosmicTheme.cosmicCyan,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 22),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: state.initProgress > 0 ? state.initProgress : null,
                      minHeight: 7,
                      backgroundColor: Colors.white12,
                      color: CosmicTheme.starGold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          state.statusMessage ?? 'Kozmos hazırlanıyor...',
                          style: const TextStyle(
                            color: CosmicTheme.mutedText,
                            fontSize: 12,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '%$pct',
                        style: const TextStyle(
                          color: CosmicTheme.starGold,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } else if (!state.hasSeenOnboarding) {
      home = const OnboardingScreen();
    } else {
      home = const AtlasGalaxyScreen();
    }

    return MaterialApp(
      title: 'Dream Bank: Rüya İkizini Bul',
      debugShowCheckedModeBanner: false,
      theme: CosmicTheme.darkTheme(),
      home: home,
    );
  }
}
